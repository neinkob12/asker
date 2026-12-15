// Bühne des 3D-Spiels: Renderer, Kamera, Nachbearbeitung (Bloom für Neon und Fenster, zum Schluss eine leichte
// Farbkorrektur mit Vignette und feinem Korn) und die Bildschleife.
// Für den PC im Browser gebaut: WebGL 2, Schatten, Kantenglättung. Zählt Bilder pro Sekunde, Draw Calls und Dreiecke
// mit, damit das Budget aus docs/3d/konzept.md prüfbar bleibt.

import {
  ACESFilmicToneMapping,
  HalfFloatType,
  PCFShadowMap,
  PerspectiveCamera,
  Scene,
  ShaderChunk,
  SRGBColorSpace,
  Vector2,
  WebGLRenderer,
  WebGLRenderTarget,
} from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { LIGHT_STYLE } from './lightStyle';

export interface StageStats {
  fps: number;
  frameMs: number;
  calls: number;
  triangles: number;
}

/** Eine zweite Szene mit eigener Kamera, die über die Welt gelegt wird (Ego-Hände, später Anzeigen im Raum). */
export interface StageOverlay {
  /** Ausgeschaltet kostet die Ebene nichts. */
  setEnabled(on: boolean): void;
}

export interface Stage {
  renderer: WebGLRenderer;
  scene: Scene;
  camera: PerspectiveCamera;
  stats: StageStats;
  /** Nachbearbeitung (für Messskripte, die Durchgänge einzeln ausschalten). */
  composer: EffectComposer;
  setBloom(strength: number, radius: number, threshold: number): void;
  /**
   * Legt eine Szene über das Bild der Welt: Die Tiefe wird vorher gelöscht (Hände stecken nie in einer Wand), die
   * Farbe bleibt, und der Bloom wirkt noch darüber. Das Seitenverhältnis der Kamera führt die Bühne selbst nach.
   */
  addOverlay(scene: Scene, camera: PerspectiveCamera): StageOverlay;
  /** Wird vor jedem Bild aufgerufen (dt in Sekunden, höchstens 0,1). */
  onFrame(callback: (dt: number, time: number) => void): void;
  start(): void;
  stop(): void;
  /** Zeichnet genau ein Bild (für Bildschirmfotos). */
  renderOnce(dt?: number): void;
  dispose(): void;
}

export interface StageOptions {
  /** Obergrenze für das Pixelverhältnis des Bildschirms (Standard 1,5). */
  maxDpr?: number;
  /** Kantenglättung (Standard an). */
  antialias?: boolean;
}

/**
 * Farbkorrektur nach dem Tonemapping (im fertigen sRGB-Bild): etwas mehr Kontrast in den Mitten, Schatten leicht
 * kühl, Lichter leicht warm (Nachtschicht: Bernstein gegen Blau), eine weiche Vignette und sehr feines Korn, das
 * Farbstufen im dunklen Himmel und im Nebel bricht.
 */
const GRADE_SHADER = {
  name: 'GradeShader',
  uniforms: { tDiffuse: { value: null }, time: { value: 0 } },
  vertexShader: /* glsl */ `
    varying vec2 vUv;
    void main() {
      vUv = uv;
      gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    }
  `,
  fragmentShader: /* glsl */ `
    uniform sampler2D tDiffuse;
    uniform float time;
    varying vec2 vUv;
    float hash(vec2 p) {
      return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
    }
    void main() {
      vec4 texel = texture2D(tDiffuse, vUv);
      vec3 c = texel.rgb;
      float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
      // Sanfte S-Kurve um die Mitte.
      c = mix(c, c * c * (3.0 - 2.0 * c), 0.22);
      // Teiltönung: Schatten Richtung Blaugrün, Lichter Richtung Bernstein.
      vec3 shadowTint = vec3(-0.012, 0.004, 0.02);
      vec3 lightTint = vec3(0.02, 0.008, -0.02);
      c += shadowTint * (1.0 - smoothstep(0.0, 0.45, luma)) + lightTint * smoothstep(0.45, 1.0, luma);
      // Vignette.
      vec2 d = vUv - 0.5;
      c *= 1.0 - smoothstep(0.35, 0.95, length(d * vec2(1.25, 1.0))) * 0.32;
      // Korn: ein halber Farbschritt, gegen Stufen im Dunkeln.
      c += (hash(vUv * 1024.0 + fract(time) * 17.0) - 0.5) * (1.6 / 255.0);
      gl_FragColor = vec4(clamp(c, 0.0, 1.0), texel.a);
    }
  `,
};

/**
 * Vorfilter des Bloom: Statt einer harten Schwelle auf einem einzigen Pixel mittelt er vier Abtastungen (je schon ein
 * 2x2-Mittel), begrenzt jede auf `uClamp` (Karis-Gewicht 1/(1+Helligkeit): ein heller Ausreißer zählt weniger) und setzt
 * über ein weiches Knie ein. So blitzen kleine helle Flächen (Fenster, Glanzlichter auf Lack und nassem Pflaster) nicht
 * von Bild zu Bild, und das Glühen hat eine Mindestgröße.
 */
const BLOOM_PREFILTER = /* glsl */ `
  uniform sampler2D tDiffuse;
  uniform float luminosityThreshold;
  uniform float uKnee;
  uniform float uClamp;
  uniform vec2 uTexel;
  uniform float uTap;
  varying vec2 vUv;
  vec3 tap(vec2 offset) {
    vec3 c = texture2D(tDiffuse, vUv + offset * uTexel * uTap).rgb;
    float l = max(max(c.r, c.g), c.b);
    // Begrenzen, ohne die Farbe zu verändern.
    return c * min(1.0, uClamp / max(l, 1e-4));
  }
  void main() {
    vec3 a = tap(vec2(-1.0, -1.0));
    vec3 b = tap(vec2(1.0, -1.0));
    vec3 c = tap(vec2(-1.0, 1.0));
    vec3 d = tap(vec2(1.0, 1.0));
    float wa = 1.0 / (1.0 + dot(a, vec3(0.2126, 0.7152, 0.0722)));
    float wb = 1.0 / (1.0 + dot(b, vec3(0.2126, 0.7152, 0.0722)));
    float wc = 1.0 / (1.0 + dot(c, vec3(0.2126, 0.7152, 0.0722)));
    float wd = 1.0 / (1.0 + dot(d, vec3(0.2126, 0.7152, 0.0722)));
    vec3 color = (a * wa + b * wb + c * wc + d * wd) / (wa + wb + wc + wd);
    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
    // Weiches Knie: ab (Schwelle - Knie) kommt etwas durch, über der Schwelle der Rest.
    float soft = clamp(luma - luminosityThreshold + uKnee, 0.0, 2.0 * uKnee);
    soft = soft * soft / (4.0 * uKnee + 1e-4);
    float contribution = max(soft, luma - luminosityThreshold) / max(luma, 1e-4);
    gl_FragColor = vec4(color * contribution, 1.0);
  }
`;

let shaderPatched = false;
/**
 * Eingriff in die Standard-Shader von Three.js, einmal beim Start: Begrenzt die Helligkeit jedes gezeichneten Pixels (siehe `LIGHT_STYLE.hdrMax`): Ein Glanzlicht von einem Pixel mit
 * Wert 40 ergäbe nach dem Mehrfachabtasten und dem Bloom einen Blitzer, der von Bild zu Bild wandert. Gilt für alle
 * Standardmaterialien; eigene Shader (Himmel, Höfe) bleiben unberührt.
 */
function installShaderPatches(): void {
  if (shaderPatched) return;
  shaderPatched = true;
  ShaderChunk.opaque_fragment = ShaderChunk.opaque_fragment.replace(
    'gl_FragColor = vec4( outgoingLight, diffuseColor.a );',
    `gl_FragColor = vec4( min( outgoingLight, vec3( ${LIGHT_STYLE.hdrMax.toFixed(2)} ) ), diffuseColor.a );`,
  );
}

export function createStage(container: HTMLElement, options: StageOptions = {}): Stage {
  installShaderPatches();
  const renderer = new WebGLRenderer({ antialias: false, powerPreference: 'high-performance' });
  renderer.outputColorSpace = SRGBColorSpace;
  renderer.toneMapping = ACESFilmicToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = PCFShadowMap;
  renderer.info.autoReset = false;
  renderer.domElement.classList.add('stage__canvas');
  container.append(renderer.domElement);

  const scene = new Scene();
  const camera = new PerspectiveCamera(68, 1, 0.1, 900);
  camera.rotation.order = 'YXZ';

  const dpr = () => Math.min(window.devicePixelRatio || 1, options.maxDpr ?? 1.5);
  const size = new Vector2(1, 1);
  // Eigenes Ziel für die Nachbearbeitung: halbe Fließkommazahlen (helle Lichter überstrahlen) und Kantenglättung.
  const target = new WebGLRenderTarget(1, 1, { type: HalfFloatType, samples: options.antialias === false ? 0 : 4 });
  const composer = new EffectComposer(renderer, target);
  composer.addPass(new RenderPass(scene, camera));
  const bloom = new UnrealBloomPass(new Vector2(1, 1), 0.5, 0.5, 0.8);
  // Eigener Vorfilter (siehe BLOOM_PREFILTER): gemittelt, begrenzt, weiches Knie.
  const texel = new Vector2(1, 1);
  Object.assign(bloom.highPassUniforms, {
    uKnee: { value: LIGHT_STYLE.bloom.knee },
    uClamp: { value: LIGHT_STYLE.bloom.clamp },
    uTap: { value: LIGHT_STYLE.bloom.tapOffset },
    uTexel: { value: texel },
  });
  bloom.materialHighPassFilter.fragmentShader = BLOOM_PREFILTER;
  bloom.materialHighPassFilter.needsUpdate = true;
  const bloomSetSize = bloom.setSize.bind(bloom);
  bloom.setSize = (width: number, height: number) => {
    bloomSetSize(width, height);
    texel.set(1 / Math.max(1, width), 1 / Math.max(1, height));
  };
  composer.addPass(bloom);
  composer.addPass(new OutputPass());
  const grade = new ShaderPass(GRADE_SHADER);
  composer.addPass(grade);
  const overlayCameras: PerspectiveCamera[] = [];

  const resize = () => {
    const width = Math.max(1, container.clientWidth);
    const height = Math.max(1, container.clientHeight);
    size.set(width, height);
    renderer.setPixelRatio(dpr());
    renderer.setSize(width, height);
    composer.setPixelRatio(dpr());
    composer.setSize(width, height);
    camera.aspect = width / height;
    camera.updateProjectionMatrix();
    for (const overlay of overlayCameras) {
      overlay.aspect = width / height;
      overlay.updateProjectionMatrix();
    }
  };
  const observer = new ResizeObserver(resize);
  observer.observe(container);
  resize();

  const stats: StageStats = { fps: 0, frameMs: 0, calls: 0, triangles: 0 };
  const callbacks: Array<(dt: number, time: number) => void> = [];
  let running = false;
  let handle = 0;
  let last = 0;
  let time = 0;
  let smoothed = 16.7;

  const draw = (dt: number) => {
    time += dt;
    for (const callback of callbacks) callback(dt, time);
    grade.uniforms.time.value = time;
    renderer.info.reset();
    const before = performance.now();
    composer.render(dt);
    stats.frameMs = performance.now() - before;
    stats.calls = renderer.info.render.calls;
    stats.triangles = renderer.info.render.triangles;
  };

  const loop = (now: number) => {
    if (!running) return;
    handle = requestAnimationFrame(loop);
    const elapsed = last === 0 ? 16.7 : now - last;
    last = now;
    smoothed += (elapsed - smoothed) * 0.08;
    stats.fps = 1000 / smoothed;
    draw(Math.min(0.1, elapsed / 1000));
  };

  return {
    renderer,
    scene,
    camera,
    stats,
    composer,
    setBloom(strength, radius, threshold) {
      bloom.strength = strength;
      bloom.radius = radius;
      bloom.threshold = threshold;
    },
    addOverlay(overlayScene, overlayCamera) {
      const pass = new RenderPass(overlayScene, overlayCamera);
      pass.clear = false;
      pass.clearDepth = true;
      pass.enabled = false;
      // Vor den Bloom, damit Handy-Schirm und helle Stellen der Hände mitleuchten.
      composer.insertPass(pass, composer.passes.indexOf(bloom));
      overlayCameras.push(overlayCamera);
      overlayCamera.aspect = size.x / size.y;
      overlayCamera.updateProjectionMatrix();
      return {
        setEnabled(on) {
          pass.enabled = on;
        },
      };
    },
    onFrame(callback) {
      callbacks.push(callback);
    },
    start() {
      if (running) return;
      running = true;
      last = 0;
      handle = requestAnimationFrame(loop);
    },
    stop() {
      running = false;
      cancelAnimationFrame(handle);
    },
    renderOnce(dt = 1 / 60) {
      draw(dt);
    },
    dispose() {
      running = false;
      cancelAnimationFrame(handle);
      observer.disconnect();
      composer.dispose();
      target.dispose();
      renderer.dispose();
      renderer.domElement.remove();
    },
  };
}
