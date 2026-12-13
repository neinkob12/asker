// Bühne des 3D-Spiels: Renderer, Kamera, Nachbearbeitung (Bloom für Neon und Fenster) und die Bildschleife.
// Für den PC im Browser gebaut: WebGL 2, Schatten, Kantenglättung. Zählt Bilder pro Sekunde, Draw Calls und Dreiecke
// mit, damit das Budget aus docs/3d/konzept.md prüfbar bleibt.

import {
  ACESFilmicToneMapping,
  HalfFloatType,
  PCFShadowMap,
  PerspectiveCamera,
  Scene,
  SRGBColorSpace,
  Vector2,
  WebGLRenderer,
  WebGLRenderTarget,
} from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';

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

export function createStage(container: HTMLElement, options: StageOptions = {}): Stage {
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
  composer.addPass(bloom);
  composer.addPass(new OutputPass());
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
