// Gras zum Anfassen: dichte, kurze Halmbüschel als Instanzen auf allen Rasenflächen, dazu Gänseblümchen, Löwenzahn und
// Klee, Laub unter den Bäumen und ausgefranste Ränder an den Einfassungen. Alles steht nur im Nahbereich; die
// Entfernung blendet weich aus (jeder Büschel schrumpft, wenn die Dichte an seiner Stelle unter seinen Rang fällt), und
// weil Boden und Halme ihre Farbe aus demselben Rasenfeld (`lawn.ts`) nehmen, gibt es keinen sichtbaren Ring. Wo das
// Feld kahle Erde oder einen Trampelpfad sagt, wächst nichts. Gewürfelt wird fest aus Schlüsseln (`keyedRandom`).
//
// Drei Stufen, jede ein Instanz-Netz je Kachel: nahe Büschel (sechs Halme, 15 je m², bis 12 m), ferne Büschel (drei
// gekreuzte breite Dreiecke, 3 je m², von 6 bis 40 m) und Blumen (bis 10 m). Die Halme werfen keinen Schatten; sie
// empfangen ihn, und ihr Fuß ist dunkel (eingemalter Kontaktschatten).

import {
  BufferGeometry,
  Color,
  DoubleSide,
  Float32BufferAttribute,
  InstancedBufferAttribute,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  Object3D,
  Quaternion,
  Vector3,
  Vector4,
} from 'three';
import { keyedRandom } from '../../core';
import { pointInRing, ringArea, ringBounds } from './geo';
import { LAWN_GLSL, type LawnPath, lawnDry, lawnUniforms, lawnValue, lawnVitality, setLawnPaths } from './lawn';
import { LAYERS } from './layers';
import type { KiezMaterials } from './materials';
import type { PropContext } from './placement';

/** Bis hierher stehen die nahen Büschel ganz, danach schrumpfen sie weg. */
export const GRASS_NEAR = 12;
/** Die fernen Büschel: ab hier dazu, ab hier ausgeblendet. */
const FAR_IN: [number, number] = [5, 9];
const FAR_OUT: [number, number] = [30, 40];
const NEAR_OUT: [number, number] = [5, 12];
const FLOWER_OUT: [number, number] = [4, 10];
/** Abstand der Büschel im Raster (Meter): rund 15 und 3 je Quadratmeter. */
const NEAR_CELL = 0.2;
const FAR_CELL = 0.56;
const FLOWER_DENSITY = 0.5;
/** Kachelgrößen: Jede Kachel mit Büscheln ist ein Draw Call, solange sie in Reichweite liegt. */
const NEAR_TILE = 12;
const FAR_TILE = 32;
const MAX_PER_TILE = 12000;

/** Ein Büschel: sechs Halme, jeder ein schmales Dreieck-Band mit Knick, unten dunkel, oben hell. */
function nearGeometry(): BufferGeometry {
  const rng = keyedRandom('grass:tuft:near');
  const position: number[] = [];
  const color: number[] = [];
  const normal: number[] = [];
  const base = new Color(0x1e3016);
  const mid = new Color(0x4c7a2c);
  const tip = new Color(0x8fb04a);
  const blades = 9;
  for (let i = 0; i < blades; i++) {
    const angle = (i / blades) * Math.PI * 2 + rng() * 0.9;
    const lean = 0.015 + rng() * 0.05;
    const height = 0.07 + rng() * 0.08;
    const wide = 0.013 + rng() * 0.008;
    const reach = 0.01 + rng() * 0.06;
    const cx = Math.cos(angle) * reach;
    const cz = Math.sin(angle) * reach;
    const dx = Math.cos(angle);
    const dz = Math.sin(angle);
    const px = -dz * wide;
    const pz = dx * wide;
    // Knick: Mitte auf halber Höhe, ein Drittel der Neigung; Spitze ganz außen und leicht zur Seite gedreht.
    const mx = cx + dx * lean * 0.3;
    const mz = cz + dz * lean * 0.3;
    const tx = cx + dx * lean + px * 0.2;
    const tz = cz + dz * lean + pz * 0.2;
    const verts: [number, number, number, number][] = [
      [cx - px, 0, cz - pz, 0],
      [cx + px, 0, cz + pz, 0],
      [mx + px * 0.65, height * 0.5, mz + pz * 0.65, 0.5],
      [mx - px * 0.65, height * 0.5, mz - pz * 0.65, 0.5],
      [tx, height, tz, 1],
    ];
    const tri = (a: number, b: number, c: number) => {
      for (const k of [a, b, c]) {
        const [x, y, z, t] = verts[k];
        position.push(x, y, z);
        const m = t < 0.5 ? base.clone().lerp(mid, t * 2) : mid.clone().lerp(tip, (t - 0.5) * 2);
        color.push(m.r, m.g, m.b);
        // Normale nach oben gezogen, ein wenig nach außen: weiches Licht statt lauter Messer.
        normal.push(dx * 0.3, 0.95, dz * 0.3);
      }
    };
    tri(0, 1, 2);
    tri(0, 2, 3);
    tri(3, 2, 4);
  }
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
  return geometry;
}

/** Ferne Büschel: drei gekreuzte, breite Dreiecke. Aus der Ferne reicht die Silhouette. */
function farGeometry(): BufferGeometry {
  const position: number[] = [];
  const color: number[] = [];
  const normal: number[] = [];
  const base = new Color(0x2c4620);
  const tip = new Color(0x93b04d);
  for (let i = 0; i < 3; i++) {
    const angle = (i / 3) * Math.PI + 0.3;
    const dx = Math.cos(angle);
    const dz = Math.sin(angle);
    const wide = 0.045;
    const lean = i % 2 === 0 ? 0.04 : -0.035;
    position.push(-dx * wide, 0, -dz * wide, dx * wide, 0, dz * wide, dz * lean, 0.2, -dx * lean);
    color.push(base.r, base.g, base.b, base.r, base.g, base.b, tip.r, tip.g, tip.b);
    for (let k = 0; k < 3; k++) normal.push(0, 1, 0);
  }
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
  return geometry;
}

/**
 * Eine Blume: Stiel (ein schmales Dreieck), Blüte (Sechseck, leicht geneigt) und Mitte. Die Farbe kommt aus dem Shader:
 * Das Farbattribut trägt nur den Teil (0 Stiel, 0,5 Blütenblätter, 1 Mitte), die Art kommt aus der Instanzfarbe.
 */
function flowerGeometry(): BufferGeometry {
  const position: number[] = [];
  const part: number[] = [];
  const height = 0.13;
  position.push(-0.004, 0, 0, 0.004, 0, 0, 0.0, height, 0.006);
  part.push(0, 0, 0);
  const head = (radius: number, lift: number, id: number) => {
    const cy = height + lift;
    for (let k = 0; k < 6; k++) {
      const a0 = (k / 6) * Math.PI * 2;
      const a1 = ((k + 1) / 6) * Math.PI * 2;
      // Die Blüte neigt sich ein wenig nach vorn (+Z) und nach oben.
      position.push(
        0,
        cy,
        0.006,
        Math.cos(a0) * radius,
        cy + Math.sin(a0) * radius * 0.25,
        0.006 + Math.sin(a0) * radius,
        Math.cos(a1) * radius,
        cy + Math.sin(a1) * radius * 0.25,
        0.006 + Math.sin(a1) * radius,
      );
      part.push(id, id, id);
    }
  };
  head(0.026, 0, 0.5);
  head(0.011, 0.004, 1);
  const color: number[] = [];
  for (const p of part) color.push(p, 0, 0);
  const normal: number[] = [];
  for (let i = 0; i < part.length; i++) normal.push(0, 1, 0);
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
  return geometry;
}

/** Ein Blatt: zwei Dreiecke, flach (Spitze oben/unten). */
function leafGeometry(): BufferGeometry {
  const geometry = new BufferGeometry();
  geometry.setAttribute(
    'position',
    new Float32BufferAttribute([-0.035, 0, 0, 0, 0, 0.06, 0.035, 0, 0, -0.035, 0, 0, 0.035, 0, 0, 0, 0, -0.05], 3),
  );
  const up: number[] = [];
  for (let i = 0; i < 6; i++) up.push(0, 1, 0);
  geometry.setAttribute('normal', new Float32BufferAttribute(up, 3));
  return geometry;
}

export interface GrassResult {
  meshes: InstancedMesh[];
  count: number;
  /** Büschel je Stufe (nah, fern, Blumen, Blätter) für Messungen. */
  counts: { near: number; far: number; flowers: number; leaves: number };
  update(time: number, camera: { position: Vector3 }): void;
  dispose(): void;
}

interface Tile {
  /** Je Eintrag: x, z (Szene), Maßstab, Ton, Winkel, Rang. */
  list: number[];
  cx: number;
  cz: number;
  radius: number;
}

class TileMap {
  readonly tiles = new Map<string, Tile>();
  total = 0;
  constructor(readonly size: number) {}

  add(x: number, z: number, scale: number, tone: number, angle: number, rank: number): void {
    if (this.total >= MAX_PER_TILE * 40) return;
    const key = `${Math.floor(x / this.size)}:${Math.floor(z / this.size)}`;
    let tile = this.tiles.get(key);
    if (!tile) {
      tile = { list: [], cx: 0, cz: 0, radius: 0 };
      this.tiles.set(key, tile);
    }
    tile.list.push(x, z, scale, tone, angle, rank);
    this.total++;
  }
}

/** Die Pfade: Abkürzungen über spitze Ecken der Rasenflächen und ein Mittelweg auf großen Flächen. */
function trampledPaths(ctx: PropContext): LawnPath[] {
  const { data } = ctx;
  const out: LawnPath[] = [];
  data.green.forEach((area, index) => {
    if (ringArea(area.ring) < 70) return;
    const rng = keyedRandom(`lawnpath:${data.id}:${index}`);
    const ring = area.ring;
    const n = ring.length / 2;
    const inside = (x: number, y: number) => pointInRing(x, y, ring);
    for (let i = 0; i < n; i++) {
      const prev = (i + n - 1) % n;
      const next = (i + 1) % n;
      const vx = ring[i * 2];
      const vy = ring[i * 2 + 1];
      const ax = ring[prev * 2] - vx;
      const ay = ring[prev * 2 + 1] - vy;
      const bx = ring[next * 2] - vx;
      const by = ring[next * 2 + 1] - vy;
      const la = Math.hypot(ax, ay);
      const lb = Math.hypot(bx, by);
      if (la < 7 || lb < 7) continue;
      const cos = (ax * bx + ay * by) / (la * lb);
      // Spitze Ecken (unter etwa 130°) und nur nach innen (die Fläche liegt links der Laufrichtung): Man schneidet ab.
      if (cos < -0.64 || cos > 0.9 || rng() < 0.25) continue;
      const reach = 3.2 + rng() * 2.2;
      const p1: [number, number] = [vx + (ax / la) * reach, vy + (ay / la) * reach];
      const p2: [number, number] = [vx + (bx / lb) * reach, vy + (by / lb) * reach];
      if (!inside((p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2)) continue;
      out.push({ ax: p1[0], az: -p1[1], bx: p2[0], bz: -p2[1], width: 0.85 + rng() * 0.4 });
    }
    // Mittelweg auf großen Flächen: zwischen den Mitten der zwei längsten, nicht benachbarten Kanten.
    if (ringArea(ring) > 220 && rng() < 0.8) {
      const edges = Array.from({ length: n }, (_, i) => {
        const j = (i + 1) % n;
        return { i, len: Math.hypot(ring[j * 2] - ring[i * 2], ring[j * 2 + 1] - ring[i * 2 + 1]) };
      }).sort((p, q) => q.len - p.len);
      const first = edges[0];
      const second = edges.find((e) => Math.abs(e.i - first.i) > 1 && Math.abs(e.i - first.i) < n - 1);
      if (second && second.len > 6) {
        const mid = (e: { i: number }): [number, number] => {
          const j = (e.i + 1) % n;
          return [(ring[e.i * 2] + ring[j * 2]) / 2, (ring[e.i * 2 + 1] + ring[j * 2 + 1]) / 2];
        };
        const a = mid(first);
        const b = mid(second);
        if (inside((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)) {
          // Zwei Strecken mit leichtem Knick in der Mitte.
          const kx = (a[0] + b[0]) / 2 + (rng() - 0.5) * 3;
          const ky = (a[1] + b[1]) / 2 + (rng() - 0.5) * 3;
          out.push({ ax: a[0], az: -a[1], bx: kx, bz: -ky, width: 1.0 });
          out.push({ ax: kx, az: -ky, bx: b[0], bz: -b[1], width: 1.0 });
        }
      }
    }
  });
  return out;
}

/** Farbe und Wind für Halme: gemeinsamer Shader-Zusatz der Büschel und Blumen. */
function tuftMaterial(
  materials: KiezMaterials,
  clock: { value: number },
  out: [number, number],
  into: [number, number],
  flower: boolean,
): MeshStandardMaterial {
  const material = new MeshStandardMaterial({ vertexColors: true, roughness: 0.85, side: DoubleSide });
  const fade = { value: new Vector4(into[0], into[1], out[0], out[1]) };
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uTime = clock;
    shader.uniforms.uWet = materials.wetUniform;
    shader.uniforms.uFade = fade;
    Object.assign(shader.uniforms, lawnUniforms);
    shader.vertexShader = shader.vertexShader
      .replace(
        '#include <common>',
        `#include <common>
        uniform float uTime;
        uniform vec4 uFade;
        ${LAWN_GLSL}
        varying float vWetG;`,
      )
      .replace(
        '#include <color_vertex>',
        `#include <color_vertex>
        vec3 rootG = instanceMatrix[3].xyz;
        float toneG = instanceColor.r;
        float rankG = instanceColor.g;
        float dryG = lawnDry(rootG.xz);
        ${
          flower
            ? /* glsl */ `
        // Teil des Gewächses aus dem Farbattribut, Art der Blume aus der Instanzfarbe.
        float partG = color.r;
        float kindG = toneG;
        vec3 stemG = vec3(0.05, 0.16, 0.03);
        vec3 petalG = kindG < 0.5 ? vec3(0.75, 0.72, 0.62) : (kindG < 0.8 ? vec3(0.9, 0.5, 0.0) : vec3(0.62, 0.45, 0.47));
        vec3 coreG = kindG < 0.5 ? vec3(0.85, 0.55, 0.0) : (kindG < 0.8 ? vec3(0.8, 0.36, 0.0) : vec3(0.35, 0.5, 0.15));
        vColor = vec4(partG < 0.25 ? stemG : (partG < 0.75 ? petalG : coreG), 1.0);`
            : /* glsl */ `
        vec3 tintG = mix(vec3(0.9, 1.0, 0.85), vec3(1.3, 1.12, 0.7), dryG) * (0.8 + 0.4 * toneG);
        vColor = vec4(color * tintG, 1.0);`
        }
        vWetG = 0.0;`,
      )
      .replace(
        '#include <begin_vertex>',
        /* glsl */ `
        #include <begin_vertex>
        float distG = distance(cameraPosition, rootG);
        float densG = smoothstep(uFade.x, uFade.y, distG) * (1.0 - smoothstep(uFade.z, uFade.w, distG));
        float keepG = clamp((densG - rankG) * 6.0, 0.0, 1.0);
        float heightG = position.y;
        float gustG = sin(uTime * 1.3 + rootG.x * 0.35 + rootG.z * 0.22) * 0.6 + sin(uTime * 2.9 + rootG.x * 1.7 + rootG.z * 1.1) * 0.25;
        transformed.x += gustG * heightG * heightG * 0.7;
        transformed.z += gustG * heightG * heightG * 0.4;
        transformed *= keepG;`,
      );
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', '#include <common>\nuniform float uWet;')
      .replace('#include <color_fragment>', '#include <color_fragment>\ndiffuseColor.rgb *= mix(1.0, 0.72, uWet);');
  };
  material.customProgramCacheKey = () => (flower ? 'kiez-flower' : 'kiez-tuft');
  return material;
}

/** Wird beim Bau aufgerufen: setzt Büschel, Blumen und Blätter in Kacheln. */
export function buildGrass(ctx: PropContext): GrassResult {
  const { data } = ctx;
  const near = new TileMap(NEAR_TILE);
  const far = new TileMap(FAR_TILE);
  const flowers = new TileMap(NEAR_TILE);
  const leaves = new TileMap(1e6);

  const paths = trampledPaths(ctx);
  setLawnPaths(paths);

  data.green.forEach((area, index) => {
    const rng = keyedRandom(`grass:${data.id}:${index}`);
    const box = ringBounds(area.ring);
    const holes = area.holes ?? [];
    const inside = (x: number, y: number) =>
      pointInRing(x, y, area.ring) && !holes.some((hole) => pointInRing(x, y, hole));
    /** Höhe und Dichte nach Flecken: Hier steht das Gras hoch (ungepflegt), dort kurz. */
    const tall = (x: number, z: number) => 0.8 + 0.9 * smoothTall(lawnValue(x * 0.21 + 3, z * 0.21 + 11));
    // Raster mit Rütteln, damit nirgends Lücken oder Klumpen entstehen.
    const scatter = (cell: number, into: TileMap, minScale: number, maxScale: number, density = 1) => {
      for (let gx = Math.floor(box.x0 / cell); gx <= Math.ceil(box.x1 / cell); gx++) {
        for (let gy = Math.floor(box.y0 / cell); gy <= Math.ceil(box.y1 / cell); gy++) {
          const x = (gx + rng()) * cell;
          const y = (gy + rng()) * cell;
          const rank = rng();
          const tone = rng();
          const angle = rng() * Math.PI * 2;
          const size = minScale + rng() * (maxScale - minScale);
          if (density < 1 && rng() > density) continue;
          if (!inside(x, y)) continue;
          if (rng() > lawnVitality(x, -y) * 1.05) continue;
          // Horste: in Flecken dichter und höher, dazwischen lichter und kürzer (nicht gleichmäßig wie ein Raster).
          const clump = lawnValue(x * 0.9 + 5, -y * 0.9 + 9);
          if (clump < 0.34 && rng() < 0.55) continue;
          into.add(x, -y, size * tall(x, -y) * (0.78 + 0.5 * clump), tone, angle, rank);
        }
      }
    };
    scatter(NEAR_CELL, near, 0.5, 0.95);
    scatter(FAR_CELL, far, 0.6, 1.05);
    // Blumen: Gänseblümchen, Löwenzahn und Klee, in Flecken (dort, wo das Rauschen hoch steht).
    const flowerCell = Math.sqrt(1 / FLOWER_DENSITY);
    for (let gx = Math.floor(box.x0 / flowerCell); gx <= Math.ceil(box.x1 / flowerCell); gx++) {
      for (let gy = Math.floor(box.y0 / flowerCell); gy <= Math.ceil(box.y1 / flowerCell); gy++) {
        const x = (gx + rng()) * flowerCell;
        const y = (gy + rng()) * flowerCell;
        const pick = rng();
        const rank = rng();
        const angle = rng() * Math.PI * 2;
        if (!inside(x, y) || lawnVitality(x, -y) < 0.7) continue;
        // Blumen stehen in Gruppen: nur wo ein langsames Rauschen hoch ist.
        if (lawnValue(x * 0.5 + 31, y * 0.5 + 17) < 0.52 + 0.1 * rng()) continue;
        const kind = pick < 0.5 ? 0.2 : pick < 0.8 ? 0.65 : 0.9;
        flowers.add(x, -y, kind > 0.85 ? 0.7 : 0.8 + rng() * 0.6, kind, angle, rank);
      }
    }
    // Am Rand entlang, innen an der Einfassung: dichter, höher und ein wenig über den Stein hängend (ausgefranst).
    const ring = area.ring;
    const n = ring.length / 2;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = ring[i * 2];
      const ay = ring[i * 2 + 1];
      const bx = ring[j * 2];
      const by = ring[j * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      if (len < 0.3) continue;
      const nx = -(by - ay) / len;
      const ny = (bx - ax) / len;
      const count = Math.round(len * 5);
      for (let k = 0; k < count; k++) {
        const f = rng();
        const inset = -0.03 + rng() * rng() * 0.45;
        const x = ax + (bx - ax) * f + nx * inset;
        const y = ay + (by - ay) * f + ny * inset;
        if (!inside(x, y) && inset > 0) continue;
        if (rng() > lawnVitality(x, -y)) continue;
        near.add(x, -y, 1.0 + rng() * 0.7, rng(), rng() * Math.PI * 2, rng());
      }
    }
  });

  // Laub: unter Bäumen am Rasen, sparsam, im Herbstton.
  const leafRng = keyedRandom(`grass:leaves:${data.id}`);
  for (let i = 0; i < data.trees.length; i += 2) {
    const tx = data.trees[i];
    const ty = data.trees[i + 1];
    let count = 0;
    for (let tries = 0; tries < 40 && count < 14; tries++) {
      const a = leafRng() * Math.PI * 2;
      const r = 0.5 + leafRng() * 3.0;
      const x = tx + Math.cos(a) * r;
      const y = ty + Math.sin(a) * r;
      if (ctx.greens.find(x, y) < 0) continue;
      leaves.add(x, -y, 0.8 + leafRng() * 0.8, leafRng(), leafRng() * Math.PI * 2, 0);
      count++;
    }
  }

  const clock = { value: 0 };
  const nearMaterial = tuftMaterial(ctx.materials, clock, NEAR_OUT, [-10, -1], false);
  const farMaterial = tuftMaterial(ctx.materials, clock, FAR_OUT, FAR_IN, false);
  const flowerMaterial = tuftMaterial(ctx.materials, clock, FLOWER_OUT, [-10, -1], true);
  const leafMaterial = new MeshStandardMaterial({ roughness: 0.9, side: DoubleSide });
  const nearGeo = nearGeometry();
  const farGeo = farGeometry();
  const flowerGeo = flowerGeometry();
  const leafGeo = leafGeometry();
  const meshes: InstancedMesh[] = [];
  const reach: { mesh: InstancedMesh; x: number; z: number; r: number; range: number }[] = [];

  const dummy = new Object3D();
  const up = new Vector3(0, 1, 0);
  const quaternion = new Quaternion();
  const matrix = new Matrix4();
  const base = LAYERS.green.h;
  const make = (
    map: TileMap,
    geometry: BufferGeometry,
    material: MeshStandardMaterial,
    range: number,
    lift: number,
  ) => {
    for (const tile of map.tiles.values()) {
      const count = tile.list.length / 6;
      const mesh = new InstancedMesh(geometry, material, count);
      const color = new Float32Array(count * 3);
      let x0 = Infinity;
      let x1 = -Infinity;
      let z0 = Infinity;
      let z1 = -Infinity;
      for (let i = 0; i < count; i++) {
        const [x, z, scale, tone, angle, rank] = tile.list.slice(i * 6, i * 6 + 6);
        quaternion.setFromAxisAngle(up, angle);
        dummy.position.set(x, base + lift, z);
        dummy.quaternion.copy(quaternion);
        dummy.scale.set(scale, scale, scale);
        dummy.updateMatrix();
        matrix.copy(dummy.matrix);
        mesh.setMatrixAt(i, matrix);
        color[i * 3] = tone;
        color[i * 3 + 1] = rank;
        color[i * 3 + 2] = 0;
        x0 = Math.min(x0, x);
        x1 = Math.max(x1, x);
        z0 = Math.min(z0, z);
        z1 = Math.max(z1, z);
      }
      mesh.instanceColor = new InstancedBufferAttribute(color, 3);
      mesh.instanceMatrix.needsUpdate = true;
      mesh.receiveShadow = true;
      mesh.castShadow = false;
      mesh.computeBoundingSphere();
      meshes.push(mesh);
      reach.push({ mesh, x: (x0 + x1) / 2, z: (z0 + z1) / 2, r: Math.hypot(x1 - x0, z1 - z0) / 2 + 0.5, range });
    }
  };
  make(near, nearGeo, nearMaterial, NEAR_OUT[1], 0);
  make(far, farGeo, farMaterial, FAR_OUT[1], 0);
  make(flowers, flowerGeo, flowerMaterial, FLOWER_OUT[1], 0);

  // Blätter: ein Netz für alle, flach auf dem Rasen, mit Herbstfarben je Blatt.
  const leafList = [...leaves.tiles.values()].flatMap((tile) => tile.list);
  const leafCount = leafList.length / 6;
  if (leafCount > 0) {
    const mesh = new InstancedMesh(leafGeo, leafMaterial, leafCount);
    const colors = [0xb5651d, 0xd9a441, 0x8f3b1b, 0x7a7a2a, 0xc98a2b].map((c) => new Color(c));
    for (let i = 0; i < leafCount; i++) {
      const [x, z, scale, tone, angle] = leafList.slice(i * 6, i * 6 + 6);
      quaternion.setFromAxisAngle(up, angle);
      dummy.position.set(x, base + 0.02 + (i % 7) * 0.0015, z);
      dummy.quaternion.copy(quaternion);
      dummy.scale.set(scale, 1, scale);
      dummy.updateMatrix();
      mesh.setMatrixAt(i, dummy.matrix);
      mesh.setColorAt(i, colors[Math.floor(tone * colors.length) % colors.length]);
    }
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    mesh.receiveShadow = true;
    mesh.computeBoundingSphere();
    meshes.push(mesh);
  }

  const counts = { near: near.total, far: far.total, flowers: flowers.total, leaves: leafCount };
  return {
    meshes,
    count: near.total + far.total + flowers.total + leafCount,
    counts,
    update(time, camera) {
      clock.value = time;
      for (const entry of reach) {
        entry.mesh.visible =
          Math.hypot(camera.position.x - entry.x, camera.position.z - entry.z) < entry.range + entry.r;
      }
    },
    dispose() {
      for (const geometry of [nearGeo, farGeo, flowerGeo, leafGeo]) geometry.dispose();
      for (const material of [nearMaterial, farMaterial, flowerMaterial, leafMaterial]) material.dispose();
      for (const mesh of meshes) mesh.dispose();
      setLawnPaths([]);
    },
  };
}

function smoothTall(v: number): number {
  const t = Math.min(1, Math.max(0, (v - 0.55) / 0.25));
  return t * t * (3 - 2 * t);
}

export { lawnDry as grassDryness };
