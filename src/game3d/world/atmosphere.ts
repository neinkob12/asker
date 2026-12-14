// Himmel, Licht und Wetter des Kiezes. Drei Stimmungen zum Vergleichen: Nacht („Nachtschicht“: dunkel, Bernstein der
// Laternen, Neon, Dunst), Dämmerung und ein grauer Tag. Der Himmel ist ein weicher Verlauf mit Lichtglocke über der
// Stadt, Sterne sind feine Punkte, Mond und Sonne glatte Scheiben.
//
// Echte Lichter sind teuer: Von allen Laternen und Läden bekommen nur die nächsten an der Kamera eines, die übrigen
// sieht man nur als Leuchten und als Lichtschein am Boden.

import {
  AdditiveBlending,
  BackSide,
  BufferGeometry,
  CanvasTexture,
  Color,
  DirectionalLight,
  Float32BufferAttribute,
  FogExp2,
  Group,
  HemisphereLight,
  LineBasicMaterial,
  LineSegments,
  Mesh,
  type PerspectiveCamera,
  PMREMGenerator,
  PointLight,
  Points,
  PointsMaterial,
  Scene,
  ShaderMaterial,
  SphereGeometry,
  Sprite,
  SpriteMaterial,
  SRGBColorSpace,
  Vector3,
  type WebGLRenderer,
  type WebGLRenderTarget,
} from 'three';
import { keyedRandom } from '../../core';
import { LIGHT_STYLE } from '../engine/lightStyle';
import { makeCanvas } from '../textures/canvas';
import { createLightPicker } from './lightPicker';
import type { LightSource } from './props';

export type MoodId = 'night' | 'dusk' | 'day';

export interface Mood {
  label: string;
  sky: { zenith: number; mid: number; horizon: number; glow: number };
  fog: { color: number; density: number };
  hemi: { sky: number; ground: number; intensity: number };
  /** Sonne bzw. Mond: Richtung als Himmelsrichtung (Grad, 0 = Norden, im Uhrzeigersinn) und Höhe über dem Horizont. */
  sun: { color: number; intensity: number; azimuth: number; elevation: number; disc: 'moon' | 'sun' | 'none' };
  exposure: number;
  /** 0 am Tag, 1 in der Nacht: Fenster, Schilder, Laternen, Lichtschein. */
  night: number;
  stars: number;
  bloom: { strength: number; radius: number; threshold: number };
  /** Stärke der Spiegelung des Himmels (nasse Straße). */
  env: number;
  /** Helligkeit der echten Laternen-Lichter. */
  lamp: number;
  /** Nässe ohne Regen (feuchte Nacht). */
  damp: number;
}

/** Bloom einer Stimmung aus den Stellschrauben in `engine/lightStyle.ts`. */
function bloomOf(id: MoodId): Mood['bloom'] {
  const b = LIGHT_STYLE.bloom;
  return { strength: b.strength[id], radius: b.radius[id], threshold: b.threshold[id] };
}

export const MOODS: Record<MoodId, Mood> = {
  night: {
    label: 'Nacht',
    sky: { zenith: 0x060914, mid: 0x111a30, horizon: 0x33293c, glow: 0x6a7ca8 },
    fog: { color: 0x121a2b, density: 0.0072 },
    hemi: { sky: 0x5266a0, ground: 0x2c2622, intensity: 1.5 },
    sun: { color: 0x9db4e0, intensity: 0.85, azimuth: 150, elevation: 40, disc: 'moon' },
    exposure: 1.1,
    night: 1,
    stars: 1,
    bloom: bloomOf('night'),
    env: 0.9,
    lamp: 52,
    damp: 0.45,
  },
  dusk: {
    label: 'Dämmerung',
    sky: { zenith: 0x1b2448, mid: 0x5d4a7a, horizon: 0xe08a58, glow: 0xffb070 },
    fog: { color: 0x55425c, density: 0.0058 },
    hemi: { sky: 0x7a76a8, ground: 0x3c2e2a, intensity: 1.3 },
    sun: { color: 0xff9a5c, intensity: 1.7, azimuth: 252, elevation: 9, disc: 'sun' },
    exposure: 1.05,
    night: 0.85,
    stars: 0.3,
    bloom: bloomOf('dusk'),
    env: 0.8,
    lamp: 36,
    damp: 0.25,
  },
  day: {
    label: 'Tag',
    sky: { zenith: 0x8d9aa6, mid: 0xa9b3ba, horizon: 0xc6cac9, glow: 0xe8e4da },
    fog: { color: 0xb6bdc2, density: 0.0042 },
    hemi: { sky: 0xdfe7ef, ground: 0x6c6862, intensity: 1.9 },
    sun: { color: 0xfff1de, intensity: 2.0, azimuth: 172, elevation: 50, disc: 'none' },
    exposure: 0.95,
    night: 0,
    stars: 0,
    bloom: bloomOf('day'),
    env: 0.55,
    lamp: 0,
    damp: 0,
  },
};

const REAL_LIGHTS = 12;
const RAIN_DROPS = 2400;
const RAIN_BOX = 30;
const RAIN_HEIGHT = 16;
const SHADOW_REACH = 75;
const UP = new Vector3(0, 1, 0);

export interface Atmosphere {
  group: Group;
  mood: MoodId;
  rain: boolean;
  /** Der Spieler steht in einem Raum: Es regnet dort nicht (die Tropfen werden nicht gezeichnet). */
  indoor: boolean;
  /** Wie stark die Nacht ist (0..1) und die Nässe (0..1): für Materialien und Lichtschein. */
  readonly night: number;
  readonly wetness: number;
  readonly fogDensity: number;
  readonly bloom: Mood['bloom'];
  set(mood: MoodId, rain: boolean): void;
  setSources(sources: readonly LightSource[]): void;
  update(dt: number, camera: PerspectiveCamera): void;
  dispose(): void;
}

function discTexture(kind: 'moon' | 'sun'): CanvasTexture {
  const size = 128;
  const { canvas, ctx } = makeCanvas(size, size);
  ctx.clearRect(0, 0, size, size);
  const r = size / 2 - 2;
  const gradient = ctx.createRadialGradient(size / 2, size / 2, 0, size / 2, size / 2, r);
  const base = kind === 'moon' ? [232, 236, 244] : [255, 217, 160];
  gradient.addColorStop(0, `rgb(${base.join(',')})`);
  gradient.addColorStop(0.85, `rgb(${base.map((v) => Math.round(v * 0.93)).join(',')})`);
  gradient.addColorStop(1, `rgba(${base.join(',')},0)`);
  ctx.fillStyle = gradient;
  ctx.beginPath();
  ctx.arc(size / 2, size / 2, r, 0, Math.PI * 2);
  ctx.fill();
  if (kind === 'moon') {
    // Ein paar weiche Meere.
    for (const [x, y, rr] of [
      [0.36, 0.34, 0.12],
      [0.6, 0.42, 0.09],
      [0.45, 0.64, 0.13],
      [0.7, 0.66, 0.05],
    ]) {
      const spot = ctx.createRadialGradient(x * size, y * size, 0, x * size, y * size, rr * size);
      spot.addColorStop(0, 'rgba(150,160,184,0.55)');
      spot.addColorStop(1, 'rgba(150,160,184,0)');
      ctx.fillStyle = spot;
      ctx.fillRect(0, 0, size, size);
    }
  }
  const texture = new CanvasTexture(canvas);
  texture.colorSpace = SRGBColorSpace;
  return texture;
}

export function createAtmosphere(scene: Scene, renderer: WebGLRenderer): Atmosphere {
  const group = new Group();
  group.name = 'atmosphere';
  scene.add(group);

  // ------------------------------------------------------------------------------------------- Himmel
  const skyUniforms = {
    zenith: { value: new Color() },
    mid: { value: new Color() },
    horizon: { value: new Color() },
    glow: { value: new Color() },
    sunDir: { value: new Vector3(0, 1, 0) },
  };
  const skyMaterial = new ShaderMaterial({
    uniforms: skyUniforms,
    vertexShader: /* glsl */ `
      varying vec3 vDir;
      void main() {
        vDir = position;
        vec4 mv = modelViewMatrix * vec4(position, 0.0);
        gl_Position = projectionMatrix * vec4(mv.xyz, 1.0);
        gl_Position.z = gl_Position.w;
      }
    `,
    fragmentShader: /* glsl */ `
      uniform vec3 zenith;
      uniform vec3 mid;
      uniform vec3 horizon;
      uniform vec3 glow;
      uniform vec3 sunDir;
      varying vec3 vDir;
      void main() {
        vec3 dir = normalize(vDir);
        // Weicher Verlauf vom Horizont zum Zenit.
        float h = clamp(dir.y, -0.1, 1.0);
        vec3 color = mix(horizon, mid, smoothstep(0.0, 0.3, h));
        color = mix(color, zenith, smoothstep(0.25, 0.8, h));
        color = mix(color, horizon * 0.55, smoothstep(0.0, -0.1, h));
        // Schein um Sonne oder Mond: ein enger und ein weiter Hof.
        float near = max(dot(dir, normalize(sunDir)), 0.0);
        float halo = pow(near, 48.0) * 0.8 + pow(near, 6.0) * 0.12;
        color += glow * halo * 0.22;
        // Über der Stadt hellt der Dunst den Horizont ein wenig auf (Lichtglocke).
        color += glow * 0.05 * (1.0 - smoothstep(0.0, 0.25, h));
        gl_FragColor = vec4(color, 1.0);
      }
    `,
    side: BackSide,
    depthTest: false,
    depthWrite: false,
    fog: false,
  });
  const sky = new Mesh(new SphereGeometry(1, 32, 16), skyMaterial);
  sky.renderOrder = -3;
  sky.frustumCulled = false;
  group.add(sky);
  // Derselbe Himmel als Umgebung für Spiegelungen.
  const envScene = new Scene();
  const envSky = new Mesh(new SphereGeometry(1, 32, 16), skyMaterial);
  envSky.scale.setScalar(10);
  envScene.add(envSky);
  const pmrem = new PMREMGenerator(renderer);
  let envTarget: WebGLRenderTarget | null = null;

  // Sterne: einzelne Pixel auf der oberen Halbkugel.
  const starRng = keyedRandom('sky:stars');
  const starPositions: number[] = [];
  for (let i = 0; i < 520; i++) {
    const azimuth = starRng() * Math.PI * 2;
    const elevation = Math.asin(0.06 + starRng() * 0.94);
    starPositions.push(
      Math.cos(elevation) * Math.cos(azimuth),
      Math.sin(elevation),
      Math.cos(elevation) * Math.sin(azimuth),
    );
  }
  const starGeometry = new BufferGeometry();
  starGeometry.setAttribute('position', new Float32BufferAttribute(starPositions, 3));
  const starMaterial = new PointsMaterial({
    color: 0xdfe8ff,
    size: 2,
    sizeAttenuation: false,
    depthTest: false,
    depthWrite: false,
    fog: false,
  });
  const stars = new Points(starGeometry, starMaterial);
  stars.renderOrder = -2;
  stars.frustumCulled = false;
  group.add(stars);

  const discs = { moon: discTexture('moon'), sun: discTexture('sun') };
  const discMaterial = new SpriteMaterial({
    map: discs.moon,
    fog: false,
    depthTest: false,
    depthWrite: false,
    transparent: true,
  });
  const disc = new Sprite(discMaterial);
  disc.renderOrder = -1;
  disc.frustumCulled = false;
  group.add(disc);

  // -------------------------------------------------------------------------------------------- Licht
  const fog = new FogExp2(0x000000, 0.01);
  scene.fog = fog;
  const hemi = new HemisphereLight(0xffffff, 0x000000, 1);
  group.add(hemi);
  const sun = new DirectionalLight(0xffffff, 1);
  sun.castShadow = true;
  sun.shadow.mapSize.set(LIGHT_STYLE.shadow.mapSize, LIGHT_STYLE.shadow.mapSize);
  sun.shadow.camera.left = -SHADOW_REACH;
  sun.shadow.camera.right = SHADOW_REACH;
  sun.shadow.camera.top = SHADOW_REACH;
  sun.shadow.camera.bottom = -SHADOW_REACH;
  sun.shadow.camera.near = 1;
  sun.shadow.camera.far = 420;
  sun.shadow.bias = -0.0005;
  sun.shadow.normalBias = 0.06;
  // Weiche Schattenkanten.
  sun.shadow.radius = 2.5;
  sun.shadow.blurSamples = 12;
  group.add(sun, sun.target);
  const sunDir = new Vector3(0, 1, 0);

  const real: PointLight[] = [];
  for (let i = 0; i < REAL_LIGHTS; i++) {
    const light = new PointLight(0xffffff, 0, 24, 1.6);
    light.visible = true;
    group.add(light);
    real.push(light);
  }
  let sources: readonly LightSource[] = [];
  const picker = createLightPicker({ slots: REAL_LIGHTS, ...LIGHT_STYLE.lights });
  const lightBasisRight = new Vector3();
  const lightBasisUp = new Vector3();
  const lightForward = new Vector3();
  const snapTarget = new Vector3();

  // -------------------------------------------------------------------------------------------- Regen
  const rainRng = keyedRandom('sky:rain');
  const drops = new Float32Array(RAIN_DROPS * 3);
  for (let i = 0; i < RAIN_DROPS; i++) {
    drops[i * 3] = (rainRng() - 0.5) * RAIN_BOX;
    drops[i * 3 + 1] = rainRng() * RAIN_HEIGHT;
    drops[i * 3 + 2] = (rainRng() - 0.5) * RAIN_BOX;
  }
  const rainPositions = new Float32Array(RAIN_DROPS * 6);
  const rainGeometry = new BufferGeometry();
  rainGeometry.setAttribute('position', new Float32BufferAttribute(rainPositions, 3));
  const rainMaterial = new LineBasicMaterial({
    color: 0xa8bcd8,
    transparent: true,
    opacity: 0.17,
    blending: AdditiveBlending,
    depthWrite: false,
  });
  const rainLines = new LineSegments(rainGeometry, rainMaterial);
  rainLines.frustumCulled = false;
  rainLines.visible = false;
  group.add(rainLines);

  let current = MOODS.night;
  let lampStrength = 0;

  const atmosphere: Atmosphere = {
    group,
    mood: 'night',
    rain: false,
    indoor: false,
    get night() {
      return current.night;
    },
    get wetness() {
      return atmosphere.rain ? 1 : current.damp;
    },
    get fogDensity() {
      return fog.density;
    },
    get bloom() {
      return current.bloom;
    },
    set(mood, rain) {
      atmosphere.mood = mood;
      atmosphere.rain = rain;
      current = MOODS[mood];
      skyUniforms.zenith.value.set(current.sky.zenith);
      skyUniforms.mid.value.set(current.sky.mid);
      skyUniforms.horizon.value.set(current.sky.horizon);
      skyUniforms.glow.value.set(current.sky.glow);
      const azimuth = (current.sun.azimuth * Math.PI) / 180;
      const elevation = (current.sun.elevation * Math.PI) / 180;
      // Norden ist -Z, Osten +X.
      sunDir.set(
        Math.sin(azimuth) * Math.cos(elevation),
        Math.sin(elevation),
        -Math.cos(azimuth) * Math.cos(elevation),
      );
      skyUniforms.sunDir.value.copy(sunDir);
      fog.color.set(current.fog.color);
      fog.density = current.fog.density * (rain ? 1.55 : 1);
      // Bei Regen ist der Himmel bedeckt: Verlauf zum Dunst hin, keine Sterne, kein Mond.
      if (rain) {
        skyUniforms.zenith.value.lerp(fog.color, 0.55);
        skyUniforms.mid.value.lerp(fog.color, 0.6);
        skyUniforms.horizon.value.lerp(fog.color, 0.5);
        skyUniforms.glow.value.multiplyScalar(0.25);
      }
      hemi.color.set(current.hemi.sky);
      hemi.groundColor.set(current.hemi.ground);
      hemi.intensity = current.hemi.intensity * (rain ? 0.85 : 1);
      sun.color.set(current.sun.color);
      sun.intensity = current.sun.intensity * (rain ? 0.45 : 1);
      const starlight = rain ? 0 : current.stars;
      starMaterial.color.set(0xdfe8ff).multiplyScalar(starlight);
      stars.visible = starlight > 0.01;
      disc.visible = current.sun.disc !== 'none' && !rain;
      if (current.sun.disc !== 'none') discMaterial.map = discs[current.sun.disc];
      discMaterial.color.set(current.sun.disc === 'sun' ? 0xffc890 : 0xffffff);
      discMaterial.needsUpdate = true;
      rainLines.visible = rain;
      lampStrength = current.lamp;
      renderer.toneMappingExposure = current.exposure;
      // Umgebung für Spiegelungen neu aufnehmen.
      envTarget?.dispose();
      envTarget = pmrem.fromScene(envScene, 0, 0.1, 100);
      scene.environment = envTarget.texture;
      scene.environmentIntensity = current.env;
    },
    setSources(next) {
      sources = next;
      picker.setSources(next);
    },
    update(dt, camera) {
      const eye = camera.position;
      sky.position.copy(eye);
      sky.scale.setScalar(camera.far * 0.9);
      stars.position.copy(eye);
      stars.scale.setScalar(camera.far * 0.85);
      disc.position.copy(eye).addScaledVector(sunDir, camera.far * 0.8);
      disc.scale.setScalar(camera.far * 0.8 * 0.075);

      // Schatten: Die Lichtkamera folgt der Kamera und rastet im Raum der Lichtkamera auf ganze Texel ein. So wandern die
      // Texel der Schattenkarte nie unter den Kanten durch (das war das Flimmern der Schattenränder beim Gehen).
      lightForward.copy(sunDir).negate();
      lightBasisRight.crossVectors(lightForward, UP).normalize();
      lightBasisUp.crossVectors(lightBasisRight, lightForward).normalize();
      const texelSize = ((SHADOW_REACH * 2) / LIGHT_STYLE.shadow.mapSize) * LIGHT_STYLE.shadow.snapTexels;
      const along = Math.round((eye.x * lightBasisRight.x + eye.z * lightBasisRight.z) / texelSize) * texelSize;
      const across = Math.round((eye.x * lightBasisUp.x + eye.z * lightBasisUp.z) / texelSize) * texelSize;
      // Fußpunkt auf dem Boden (y = 0), dessen Anteile in der Lichtebene genau `along` und `across` sind.
      snapTarget
        .set(eye.x, 0, eye.z)
        .addScaledVector(lightBasisRight, along - (eye.x * lightBasisRight.x + eye.z * lightBasisRight.z))
        .addScaledVector(lightBasisUp, across - (eye.x * lightBasisUp.x + eye.z * lightBasisUp.z));
      sun.target.position.copy(snapTarget);
      sun.position.copy(sun.target.position).addScaledVector(sunDir, 200);
      sun.target.updateMatrixWorld();

      // Echte Lichter: gewählte Quellen mit weichem Ein- und Ausblenden (siehe lightPicker.ts).
      picker.update(dt, eye.x, eye.z);
      for (let i = 0; i < REAL_LIGHTS; i++) {
        const light = real[i];
        const slot = picker.slots[i];
        const source = slot.source >= 0 ? sources[slot.source] : undefined;
        if (!source || lampStrength <= 0 || slot.weight <= 0) {
          light.intensity = 0;
          continue;
        }
        // Weiche Kurve statt linear: Der Anfang und das Ende des Blendens sind sanft.
        const w = slot.weight * slot.weight * (3 - 2 * slot.weight);
        light.position.set(source.x, source.y, source.z);
        light.color.set(source.color);
        light.distance = source.distance;
        light.intensity = source.intensity * lampStrength * w;
      }

      rainLines.visible = atmosphere.rain && !atmosphere.indoor;
      if (rainLines.visible) {
        // Tropfen fallen schräg, um die Kamera herum in einer Kiste, die sich wiederholt.
        const fall = 15 * dt;
        const drift = 2.2 * dt;
        for (let i = 0; i < RAIN_DROPS; i++) {
          let y = drops[i * 3 + 1] - fall;
          let x = drops[i * 3] + drift;
          if (y < 0) y += RAIN_HEIGHT;
          if (x > RAIN_BOX / 2) x -= RAIN_BOX;
          drops[i * 3] = x;
          drops[i * 3 + 1] = y;
          // Um die Kamera wickeln: Die Kiste wandert mit, die Tropfen bleiben an ihrem Ort.
          const wx = eye.x + ((((x - eye.x) % RAIN_BOX) + RAIN_BOX * 1.5) % RAIN_BOX) - RAIN_BOX / 2;
          const wz = eye.z + ((((drops[i * 3 + 2] - eye.z) % RAIN_BOX) + RAIN_BOX * 1.5) % RAIN_BOX) - RAIN_BOX / 2;
          const wy = eye.y - 4 + y;
          rainPositions[i * 6] = wx;
          rainPositions[i * 6 + 1] = wy;
          rainPositions[i * 6 + 2] = wz;
          rainPositions[i * 6 + 3] = wx - 0.045;
          rainPositions[i * 6 + 4] = wy + 0.34;
          rainPositions[i * 6 + 5] = wz;
        }
        (rainGeometry.getAttribute('position') as Float32BufferAttribute).set(rainPositions);
        rainGeometry.getAttribute('position').needsUpdate = true;
      }
    },
    dispose() {
      envTarget?.dispose();
      pmrem.dispose();
      discs.moon.dispose();
      discs.sun.dispose();
      scene.fog = null;
      scene.environment = null;
      scene.remove(group);
    },
  };
  return atmosphere;
}
