// Die Materialien des Kiezes: ein Fassaden-Material für alle Häuser (Atlas mit Farbe, Leuchten, Normalen, Rauheit),
// dazu Böden mit sich wiederholenden Texturen. Wenige Materialien heißt wenige Draw Calls. Die Texturqualität (Pixel
// pro Meter) lässt sich im Stil-Labor umschalten: Dann werden alle Texturen neu gemalt.
//
// Zwei kleine Zusätze im Shader (onBeforeCompile):
//   - Fassade: Jedes Fenster trägt eine eigene Lichtfarbe (Attribut glowTint: warm, kühl, gedimmt) und Fernseher
//     flackern bläulich (Kanal w > 0), im Takt der Uhr uTime.
//   - Böden: Nässe dunkelt ab und macht glatt, Pfützen entstehen aus einem Rauschen in Weltkoordinaten (nie sichtbar
//     gekachelt), dazu großflächige Helligkeitsflecken gegen das Wiederholen der Textur.

import {
  Color,
  DoubleSide,
  type Material,
  MeshBasicMaterial,
  MeshStandardMaterial,
  type WebGLProgramParametersWithUniforms,
} from 'three';
import { LIGHT_STYLE } from '../engine/lightStyle';
import { type Atlas, buildAtlas, QUALITY_DENSITY, type TextureQuality } from '../textures/atlas';
import { repeatSurface, type SurfacePainter, type SurfaceTextures } from '../textures/canvas';
import {
  paintAsphalt,
  paintCobble,
  paintCurb,
  paintGrass,
  paintGutter,
  paintPavement,
  paintRoof,
  paintTactile,
  paintTuff,
} from '../textures/surfaces';
import { facadeTiles } from '../textures/tiles';
import { LAWN_GLSL, lawnUniforms } from './lawn';
import { LAYERS, layerOffset } from './layers';

export interface KiezMaterials {
  atlas: Atlas;
  facade: MeshStandardMaterial;
  asphalt: MeshStandardMaterial;
  pavement: MeshStandardMaterial;
  cobble: MeshStandardMaterial;
  /** Pflaster im Gleiskörper (liegt knapp über der Fahrbahn, unter den Rillen der Schienen). */
  trackFloor: MeshStandardMaterial;
  grass: MeshStandardMaterial;
  roof: MeshStandardMaterial;
  tuff: MeshStandardMaterial;
  curb: MeshStandardMaterial;
  /** Dasselbe Granit für Linien auf Pflasterbändern (liegt eine Schicht höher als curb). */
  stone: MeshStandardMaterial;
  gutter: MeshStandardMaterial;
  /** Blindenleitfeld hinter den abgesenkten Bordsteinen. */
  tactile: MeshStandardMaterial;
  /** Kleinteile (Laternen, Möbel, Autos) mit Farbe pro Ecke: matt. */
  props: MeshStandardMaterial;
  /** Dasselbe glänzend und metallisch (Masten, Fahrräder, Chrom). */
  metal: MeshStandardMaterial;
  /** Dunkles, glattes Glas (Autoscheiben, Schaukästen). */
  glass: MeshStandardMaterial;
  /** Leuchtende Kleinteile (Lampenköpfe, Lichterketten, Rücklichter): Farbe pro Ecke, ohne Schatten und Licht. */
  glowProps: MeshBasicMaterial;
  /** Markierungen auf der Fahrbahn. */
  marking: MeshStandardMaterial;
  rail: MeshStandardMaterial;
  /** Rillen neben den Schienen. */
  groove: MeshStandardMaterial;
  quality: TextureQuality;
  /** Die Nässe als Uniform (0 trocken, 1 Regen), für Halme und andere Teile, die mit dem Boden nass werden. */
  wetUniform: { value: number };
  /** Malt alle Texturen in anderer Qualität neu. */
  setQuality(quality: TextureQuality): void;
  /** Nässe von 0 (trocken) bis 1 (Regen): macht Böden dunkel und glatt, ab etwa 0,3 stehen Pfützen. */
  setWetness(wet: number): void;
  /** Wie stark Fenster und Schilder leuchten (0 am Tag). */
  setGlow(strength: number): void;
  /** Zeit für flackernde Fernseher (Sekunden). */
  update(time: number): void;
  dispose(): void;
}

/** Bodenflächen: Kantenlänge in Metern, Pixel pro Meter bei hoher Qualität, Stärke der Normalen. */
const SURFACES = {
  asphalt: { painter: paintAsphalt, size: 8, density: 128, normal: 1.2, rough: 1, puddles: 1, macro: 0.6, wet: 0.6 },
  pavement: {
    painter: paintPavement,
    size: 6,
    density: 128,
    normal: 2.6,
    rough: 1,
    puddles: 0.45,
    macro: 0.5,
    wet: 0.7,
  },
  cobble: { painter: paintCobble, size: 4, density: 192, normal: 3.6, rough: 1, puddles: 0.8, macro: 0.5, wet: 0.65 },
  trackFloor: {
    painter: paintCobble,
    size: 4,
    density: 192,
    normal: 3.2,
    rough: 1,
    puddles: 0.8,
    macro: 0.5,
    wet: 0.65,
  },
  grass: { painter: paintGrass, size: 8, density: 96, normal: 2.2, rough: 1, puddles: 0, macro: 0.55, wet: 0.85 },
  roof: { painter: paintRoof, size: 4, density: 96, normal: 2, rough: 1, puddles: 0, macro: 0.5, wet: 0.8 },
  tuff: { painter: paintTuff, size: 4, density: 128, normal: 5, rough: 1, puddles: 0, macro: 0.4, wet: 0.85 },
  stone: { painter: paintCurb, size: 4, density: 128, normal: 3, rough: 1, puddles: 0, macro: 0.2, wet: 0.7 },
  curb: { painter: paintCurb, size: 4, density: 128, normal: 3, rough: 1, puddles: 0, macro: 0.2, wet: 0.7 },
  tactile: { painter: paintTactile, size: 0.6, density: 512, normal: 5, rough: 1, puddles: 0, macro: 0.1, wet: 0.7 },
  gutter: { painter: paintGutter, size: 2, density: 192, normal: 5, rough: 1, puddles: 0.9, macro: 0.3, wet: 0.6 },
} satisfies Record<
  string,
  {
    painter: SurfacePainter;
    size: number;
    density: number;
    normal: number;
    rough: number;
    puddles: number;
    macro: number;
    wet: number;
  }
>;
type SurfaceId = keyof typeof SURFACES;
/** Schicht (Polygon-Versatz) der Bodenmaterialien, siehe layers.ts. */
const SURFACE_LAYER: Partial<Record<SurfaceId, (typeof LAYERS)[keyof typeof LAYERS]>> = {
  cobble: LAYERS.inlay,
  trackFloor: LAYERS.trackFloor,
  grass: LAYERS.green,
  curb: LAYERS.curbTop,
  stone: LAYERS.inlayLine,
  gutter: LAYERS.gutter,
  tactile: LAYERS.inlay,
};
/** Rinne und Bordstein sind schmaler als die Textur: Die Bodenteile legen ihre UVs selbst (siehe ground.ts). */
const SURFACE_HEIGHT: Partial<Record<SurfaceId, number>> = { curb: 0.5, stone: 0.5, gutter: 0.375 };

const NOISE_GLSL = /* glsl */ `
  varying vec3 vWorldG;
  float hashG(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
  float noiseG(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hashG(i), hashG(i + vec2(1.0, 0.0)), u.x), mix(hashG(i + vec2(0.0, 1.0)), hashG(i + vec2(1.0, 1.0)), u.x), u.y);
  }
  float fbmG(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) { s += a * noiseG(p); p *= 2.03; a *= 0.5; }
    return s;
  }
`;

/**
 * Rasen: Die Textur wird ein zweites Mal gedreht und in anderer Größe gelesen und nach Weltposition mit dem ersten Mal
 * gemischt (die Kachel wiederholt sich nirgends sichtbar). Darüber legt das Rasenfeld (`world/lawn.ts`, dieselbe Rechnung
 * setzt die Halme): saftig, trocken-gelblich, kahle Erde und Trampelpfade. Die Halme tragen dieselbe Farbe, darum gibt es
 * keinen Ring, wo sie enden.
 */
const GRASS_MAP_GLSL = /* glsl */ `
  vec2 grassUvA = vMapUv;
  vec2 grassUvB = mat2(0.80, -0.60, 0.60, 0.80) * vMapUv * 0.43 + vec2(0.37, 0.61);
  float grassMix = smoothstep(0.35, 0.65, fbmG(vWorldG.xz * 0.045 + vec2(3.0, 9.0)));
  vec4 grassSample = mix(texture2D(map, grassUvA), texture2D(map, grassUvB), grassMix);
  vec2 lawnP = vWorldG.xz;
  float lawnDryV = lawnDry(lawnP);
  float lawnLushV = lawnLush(lawnP);
  float lawnSoil = max(lawnBare(lawnP) * 0.95, lawnPath(lawnP));
  grassSample.rgb *= mix(vec3(0.94, 1.03, 0.84), vec3(1.34, 1.14, 0.7), lawnDryV) * (1.0 - 0.18 * lawnLushV);
  float lawnLum = dot(grassSample.rgb, vec3(0.3, 0.55, 0.15)) / 0.16;
  vec3 lawnSoilColor = vec3(0.2, 0.135, 0.075) * (0.55 + 0.7 * clamp(lawnLum, 0.3, 1.6));
  grassSample.rgb = mix(grassSample.rgb, lawnSoilColor, lawnSoil);
  diffuseColor *= grassSample;
`;

function worldVarying(shader: WebGLProgramParametersWithUniforms): void {
  shader.vertexShader = shader.vertexShader
    .replace('#include <common>', '#include <common>\nvarying vec3 vWorldG;')
    .replace(
      '#include <fog_vertex>',
      `#include <fog_vertex>
      vec4 worldG = vec4(transformed, 1.0);
      #ifdef USE_INSTANCING
        worldG = instanceMatrix * worldG;
      #endif
      vWorldG = (modelMatrix * worldG).xyz;`,
    );
}

/** Nässe, Pfützen und große Flecken für einen Boden. */
function groundShader(
  material: MeshStandardMaterial,
  wet: { value: number },
  options: { puddles: number; macro: number; darken: number; grass?: boolean },
): void {
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uWet = wet;
    shader.uniforms.uPuddles = { value: options.puddles };
    shader.uniforms.uMacro = { value: options.macro };
    shader.uniforms.uDarken = { value: options.darken };
    if (options.grass) Object.assign(shader.uniforms, lawnUniforms);
    worldVarying(shader);
    shader.fragmentShader = shader.fragmentShader
      .replace(
        '#include <common>',
        `#include <common>
        uniform float uWet;
        uniform float uPuddles;
        uniform float uMacro;
        uniform float uDarken;
        ${NOISE_GLSL}
        ${options.grass ? LAWN_GLSL : ''}`,
      )
      .replace(
        '#include <map_fragment>',
        `${options.grass ? GRASS_MAP_GLSL : '#include <map_fragment>'}
        float macroG = fbmG(vWorldG.xz * 0.07);
        diffuseColor.rgb *= mix(1.0, 0.78 + 0.44 * macroG, uMacro);
        float puddleG = 0.0;
        if (uPuddles > 0.0 && uWet > 0.2) {
          float n = fbmG(vWorldG.xz * 0.21 + vec2(17.0, 3.0)) + 0.18 * noiseG(vWorldG.xz * 1.7);
          float threshold = mix(0.86, 0.7, smoothstep(0.2, 1.0, uWet));
          puddleG = smoothstep(threshold, threshold + 0.035, n) * uPuddles;
        }
        diffuseColor.rgb *= mix(1.0, uDarken, uWet);
        diffuseColor.rgb = mix(diffuseColor.rgb, diffuseColor.rgb * 0.55, puddleG);`,
      )
      .replace(
        '#include <roughnessmap_fragment>',
        `#include <roughnessmap_fragment>
        roughnessFactor = mix(roughnessFactor, roughnessFactor * 0.42 + 0.06, uWet);
        roughnessFactor = mix(roughnessFactor, 0.035, puddleG);`,
      )
      .replace(
        '#include <normal_fragment_maps>',
        `#include <normal_fragment_maps>
        normal = normalize(mix(normal, nonPerturbedNormal, clamp(puddleG + uWet * 0.25, 0.0, 1.0)));`,
      );
  };
  // Der Rasen hat einen eigenen Shadertext: eigener Schlüssel, sonst teilt er das Programm der anderen Böden.
  material.customProgramCacheKey = () => (options.grass ? 'kiez-ground-grass' : 'kiez-ground');
}

/** Fenster mit eigener Lichtfarbe, Fernseher flackern. */
function facadeShader(material: MeshStandardMaterial, time: { value: number }): void {
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uTime = time;
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nattribute vec4 glowTint;\nvarying vec4 vGlowTint;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvGlowTint = glowTint;');
    shader.fragmentShader = shader.fragmentShader
      .replace(
        '#include <common>',
        `#include <common>
        uniform float uTime;
        varying vec4 vGlowTint;
        const float TV_BASE = ${LIGHT_STYLE.tv.base.toFixed(3)};
        const float TV_SWING = ${LIGHT_STYLE.tv.swing.toFixed(3)};
        const float TV_RATE = ${LIGHT_STYLE.tv.rate.toFixed(3)};
        const float TV_SCENE_SWING = ${LIGHT_STYLE.tv.sceneSwing.toFixed(3)};
        const float TV_SCENE_SECONDS = ${LIGHT_STYLE.tv.sceneSeconds.toFixed(3)};`,
      )
      .replace(
        '#include <emissivemap_fragment>',
        `#include <emissivemap_fragment>
        float flickG = 1.0;
        if (vGlowTint.a > 0.0) {
          // Fernseher: langsames Wabern und alle paar Sekunden eine neue Szene, weich überblendet (kein harter Sprung).
          float s = vGlowTint.a * 97.0;
          float phase = uTime / TV_SCENE_SECONDS + s;
          float k = floor(phase);
          float f = smoothstep(0.7, 1.0, fract(phase));
          float h0 = fract(sin(k * 12.9898) * 43758.5453);
          float h1 = fract(sin((k + 1.0) * 12.9898) * 43758.5453);
          float scene = (mix(h0, h1, f) - 0.5) * 2.0;
          flickG = TV_BASE + TV_SWING * sin(uTime * TV_RATE + s) + TV_SCENE_SWING * scene;
        }
        totalEmissiveRadiance *= vGlowTint.rgb * flickG;`,
      );
  };
  material.customProgramCacheKey = () => 'kiez-facade';
}

export function createMaterials(quality: TextureQuality): KiezMaterials {
  const atlas = buildAtlas(facadeTiles(), quality);
  const time = { value: 0 };
  const wet = { value: 0 };

  const facade = new MeshStandardMaterial({
    map: atlas.color,
    emissiveMap: atlas.glow,
    normalMap: atlas.normal,
    roughnessMap: atlas.rough,
    emissive: new Color(0xffffff),
    emissiveIntensity: 1,
    roughness: 1,
    metalness: 0,
  });
  facadeShader(facade, time);
  atlas.onChange(() => {
    facade.map = atlas.color;
    facade.emissiveMap = atlas.glow;
    facade.normalMap = atlas.normal;
    facade.roughnessMap = atlas.rough;
    facade.needsUpdate = true;
  });

  const densityFactor = (q: TextureQuality) => QUALITY_DENSITY[q] / QUALITY_DENSITY.high;
  const paintSurface = (id: SurfaceId, q: TextureQuality): SurfaceTextures => {
    const spec = SURFACES[id];
    const height = SURFACE_HEIGHT[id];
    const textures = repeatSurface(spec.size, Math.round(spec.density * densityFactor(q)), spec.painter, {
      normal: spec.normal * densityFactor(q),
      height,
    });
    // UVs sind Meter: das Muster wiederholt sich nach size Metern.
    for (const texture of [textures.map, textures.normalMap, textures.roughnessMap]) {
      texture.repeat.set(1 / spec.size, 1 / (height ?? spec.size));
    }
    return textures;
  };
  const surfaces = {} as Record<SurfaceId, { material: MeshStandardMaterial; textures: SurfaceTextures }>;
  for (const id of Object.keys(SURFACES) as SurfaceId[]) {
    const spec = SURFACES[id];
    const textures = paintSurface(id, quality);
    const material = new MeshStandardMaterial({
      map: textures.map,
      normalMap: textures.normalMap,
      roughnessMap: textures.roughnessMap,
      roughness: spec.rough,
      metalness: 0,
      ...layerOffset(SURFACE_LAYER[id] ?? LAYERS.asphalt),
    });
    groundShader(material, wet, { puddles: spec.puddles, macro: spec.macro, darken: spec.wet, grass: id === 'grass' });
    surfaces[id] = { material, textures };
  }

  const props = new MeshStandardMaterial({ vertexColors: true, roughness: 0.72, metalness: 0.02 });
  const metal = new MeshStandardMaterial({ vertexColors: true, roughness: 0.38, metalness: 0.65 });
  const glass = new MeshStandardMaterial({
    vertexColors: true,
    roughness: LIGHT_STYLE.smooth.glass,
    metalness: 0.1,
    // Glas liegt in den Möbelmodellen bündig an Rahmen und Streifen (Wartehäuschen: Sichtstreifen auf der Scheibe). Ein
    // kleiner Versatz nach hinten gibt dem Aufgesetzten Vorrang, sonst flimmert es als Z-Fighting.
    polygonOffset: true,
    polygonOffsetFactor: 2,
    polygonOffsetUnits: 2,
  });
  const glowProps = new MeshBasicMaterial({ vertexColors: true, side: DoubleSide, fog: true });
  const marking = new MeshStandardMaterial({
    color: 0xd8d6cc,
    roughness: 0.55,
    ...layerOffset(LAYERS.marking),
  });
  const rail = new MeshStandardMaterial({
    color: 0x9aa0a8,
    roughness: 0.25,
    metalness: 0.9,
    ...layerOffset(LAYERS.rail),
  });
  // Rillen neben den Schienenköpfen (Rillenschiene in der Fahrbahn): dunkler Schlitz.
  const groove = new MeshStandardMaterial({ color: 0x1b1c1f, roughness: 0.85, ...layerOffset(LAYERS.groove) });

  const materials: KiezMaterials = {
    atlas,
    facade,
    asphalt: surfaces.asphalt.material,
    pavement: surfaces.pavement.material,
    cobble: surfaces.cobble.material,
    trackFloor: surfaces.trackFloor.material,
    grass: surfaces.grass.material,
    roof: surfaces.roof.material,
    tuff: surfaces.tuff.material,
    curb: surfaces.curb.material,
    stone: surfaces.stone.material,
    gutter: surfaces.gutter.material,
    tactile: surfaces.tactile.material,
    props,
    metal,
    glass,
    glowProps,
    marking,
    rail,
    groove,
    quality,
    wetUniform: wet,
    setQuality(next) {
      if (next === materials.quality) return;
      materials.quality = next;
      atlas.setQuality(next);
      for (const id of Object.keys(surfaces) as SurfaceId[]) {
        const entry = surfaces[id];
        const old = entry.textures;
        entry.textures = paintSurface(id, next);
        entry.material.map = entry.textures.map;
        entry.material.normalMap = entry.textures.normalMap;
        entry.material.roughnessMap = entry.textures.roughnessMap;
        entry.material.needsUpdate = true;
        old.dispose();
      }
    },
    setWetness(value) {
      wet.value = value;
      // Nasse Markierungen und Schienen glänzen mit.
      marking.roughness = 0.55 - value * 0.35;
      rail.roughness = 0.25 - value * 0.15;
    },
    setGlow(strength) {
      facade.emissiveIntensity = strength;
    },
    update(seconds) {
      time.value = seconds;
    },
    dispose() {
      atlas.dispose();
      for (const entry of Object.values(surfaces)) {
        entry.textures.dispose();
        entry.material.dispose();
      }
      const all: Material[] = [facade, props, metal, glass, glowProps, marking, rail, groove];
      for (const material of all) material.dispose();
    },
  };
  return materials;
}
