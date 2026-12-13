// Bauteil-Bibliothek der Häuser: Fenster, Faschen, Türen, Balkone, Gauben, Schornsteine … aus Blender
// (`tools/build-facade-parts.py`, Ausgabe `data/facade-parts.json`). Jedes Teil besteht aus Material-Klassen (stone,
// wood, accent, metal, glass, tile, roofing, plant) mit flachen bzw. weichen Normalen und einer Farbe je Ecke. Der
// `PartSink` setzt Teile an eine Stelle (Wandebene: x entlang der Fassade, y oben, z aus der Wand), färbt sie je Haus
// ein (Farbe mal Tönung) und sammelt alles zu wenigen Geometrien: Material `props` (alles Matte, auch das dunkle Glas) und `metal`.
// Dazu Profile (Gesimse, Sockel, Dachrinne, First), die `sweep` entlang einer Strecke zieht, an den Enden auf Gehrung.

import { BufferGeometry, Float32BufferAttribute, Group, type Material, Mesh, ShapeUtils, Vector2 } from 'three';
import partsData from './data/facade-parts.json';

export type PartKind = 'stone' | 'wood' | 'accent' | 'metal' | 'glass' | 'tile' | 'roofing' | 'plant';
export type Bucket = 'props' | 'metal' | 'glass';
/** Tönung je Material-Klasse als sRGB-Farbe (0xRRGGBB); fehlt eine Klasse, bleibt sie in der Farbe des Teils. */
export type Tints = Partial<Record<PartKind, number>>;
export type Vec3 = readonly [number, number, number];

const BUCKET_OF: Record<PartKind, Bucket> = {
  stone: 'props',
  wood: 'props',
  accent: 'props',
  plant: 'props',
  tile: 'props',
  roofing: 'props',
  // Metall und Glas laufen im selben Material wie der Rest: ein Draw Call je Kachel weniger.
  metal: 'props',
  glass: 'props',
};

interface RawMesh {
  v: number[];
  n: number[];
  c: number[];
  i: number[];
}
interface RawPart {
  mats: Record<string, RawMesh>;
  tris: number;
}
interface RawProfile {
  kind: PartKind;
  color: number;
  pts: number[][];
  smooth: boolean;
}
interface RawData {
  colors: number[];
  normals: number[][];
  profiles: Record<string, RawProfile>;
  parts: Record<string, RawPart>;
}
const raw = partsData as unknown as RawData;

export interface PartMesh {
  kind: PartKind;
  bucket: Bucket;
  /** Meter, Szenen-Koordinaten (x entlang der Wand, y oben, z aus der Wand). */
  pos: Float32Array;
  nrm: Float32Array;
  /** Grundfarbe sRGB 0..1 je Ecke. */
  col: Float32Array;
  idx: Uint32Array;
}

export interface PartDef {
  name: string;
  meshes: PartMesh[];
  triangles: number;
}

export interface ProfileDef {
  name: string;
  kind: PartKind;
  bucket: Bucket;
  /** Umriss (z aus der Wand, y nach oben) in Metern, gegen den Uhrzeigersinn. */
  pts: Vec2[];
  /** Außennormale je Strecke (i → i+1). */
  normals: Vec2[];
  smooth: boolean;
  color: [number, number, number];
  /** Dreiecke der Kappen (Indizes in pts). */
  cap: number[];
}
type Vec2 = readonly [number, number];

const colorOf = (packed: number): [number, number, number] => [
  ((packed >> 16) & 255) / 255,
  ((packed >> 8) & 255) / 255,
  (packed & 255) / 255,
];

function decodePart(name: string, source: RawPart): PartDef {
  const meshes: PartMesh[] = [];
  for (const [kind, m] of Object.entries(source.mats)) {
    const count = m.v.length / 3;
    const pos = new Float32Array(count * 3);
    const nrm = new Float32Array(count * 3);
    const col = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      pos[i * 3] = m.v[i * 3] / 1000;
      pos[i * 3 + 1] = m.v[i * 3 + 1] / 1000;
      pos[i * 3 + 2] = m.v[i * 3 + 2] / 1000;
      const n = raw.normals[m.n[i]];
      const len = Math.hypot(n[0], n[1], n[2]) || 1;
      nrm[i * 3] = n[0] / len;
      nrm[i * 3 + 1] = n[1] / len;
      nrm[i * 3 + 2] = n[2] / len;
      const c = colorOf(raw.colors[m.c[i]]);
      col[i * 3] = c[0];
      col[i * 3 + 1] = c[1];
      col[i * 3 + 2] = c[2];
    }
    meshes.push({
      kind: kind as PartKind,
      bucket: BUCKET_OF[kind as PartKind],
      pos,
      nrm,
      col,
      idx: Uint32Array.from(m.i),
    });
  }
  return { name, meshes, triangles: source.tris };
}

function decodeProfile(name: string, source: RawProfile): ProfileDef {
  let pts: Vec2[] = source.pts.map(([z, y]) => [z / 1000, y / 1000] as const);
  let area = 0;
  for (let i = 0; i < pts.length; i++) {
    const j = (i + 1) % pts.length;
    area += pts[i][0] * pts[j][1] - pts[j][0] * pts[i][1];
  }
  if (area < 0) pts = pts.reverse();
  const normals: Vec2[] = pts.map((p, i) => {
    const q = pts[(i + 1) % pts.length];
    const dz = q[0] - p[0];
    const dy = q[1] - p[1];
    const len = Math.hypot(dz, dy) || 1;
    return [dy / len, -dz / len] as const;
  });
  const shape = pts.map((p) => new Vector2(p[0], p[1]));
  const cap: number[] = [];
  for (const [a, b, c] of ShapeUtils.triangulateShape(shape, [])) {
    // Alle Dreiecke gegen den Uhrzeigersinn (von außen gesehen), egal wie der Zerleger sie liefert.
    const cross = (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[a][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[a][0]);
    if (cross >= 0) cap.push(a, b, c);
    else cap.push(a, c, b);
  }
  return {
    name,
    kind: source.kind,
    bucket: BUCKET_OF[source.kind],
    pts,
    normals,
    smooth: source.smooth,
    color: colorOf(raw.colors[source.color]),
    cap,
  };
}

const partCache = new Map<string, PartDef>();
const profileCache = new Map<string, ProfileDef>();

/** Ein Bauteil (fehlt der Name, wirft es: Tippfehler sollen auffallen). */
export function getPart(name: string): PartDef {
  let part = partCache.get(name);
  if (!part) {
    const source = raw.parts[name];
    if (!source) throw new Error(`Bauteil ${name} gibt es nicht (tools/build-facade-parts.py).`);
    part = decodePart(name, source);
    partCache.set(name, part);
  }
  return part;
}

export function getProfile(name: string): ProfileDef {
  let profile = profileCache.get(name);
  if (!profile) {
    const source = raw.profiles[name];
    if (!source) throw new Error(`Profil ${name} gibt es nicht (tools/build-facade-parts.py).`);
    profile = decodeProfile(name, source);
    profileCache.set(name, profile);
  }
  return profile;
}

export const partNames = (): string[] => Object.keys(raw.parts);
export const profileNames = (): string[] => Object.keys(raw.profiles);
export const partTriangles = (name: string): number => raw.parts[name]?.tris ?? 0;

export interface Placement {
  /** Ort in der Szene (x, y oben, z). */
  x: number;
  y: number;
  z: number;
  /** Drehung um die Hochachse (Bogenmaß), wie `atan2(ty, tx)` einer Kante. */
  rotY?: number;
  /** Kippung um die lokale x-Achse vor dem Drehen (Dachfenster auf der Schräge). */
  tilt?: number;
  sx?: number;
  sy?: number;
  sz?: number;
}

class Accumulator {
  readonly pos: number[] = [];
  readonly nrm: number[] = [];
  readonly col: number[] = [];
  readonly idx: number[] = [];
  get vertexCount(): number {
    return this.pos.length / 3;
  }
}

const GAMMA = 2.2;
const colorCache = new Map<string, Float32Array>();
/** Farbe je Ecke (linear): Grundfarbe mal Tönung, einmal je Teil und Tönung gerechnet. */
function tintedColors(part: PartDef, mesh: PartMesh, tint: number | undefined): Float32Array {
  const key = `${part.name}:${mesh.kind}:${tint ?? -1}`;
  let out = colorCache.get(key);
  if (out) return out;
  out = new Float32Array(mesh.col.length);
  const tr = tint === undefined ? 1 : ((tint >> 16) & 255) / 255;
  const tg = tint === undefined ? 1 : ((tint >> 8) & 255) / 255;
  const tb = tint === undefined ? 1 : (tint & 255) / 255;
  for (let i = 0; i < mesh.col.length; i += 3) {
    out[i] = (mesh.col[i] * tr) ** GAMMA;
    out[i + 1] = (mesh.col[i + 1] * tg) ** GAMMA;
    out[i + 2] = (mesh.col[i + 2] * tb) ** GAMMA;
  }
  colorCache.set(key, out);
  return out;
}

export interface SweepOptions {
  /** Tönung der Klasse des Profils. */
  tint?: number;
  /** Tangens des halben Knickwinkels am Anfang und am Ende (Gehrung), 0 = glatt abgeschnitten. */
  miter0?: number;
  miter1?: number;
  /** Verschiebung entlang der Profil-Achsen (z aus der Wand, y nach oben). */
  out?: number;
  lift?: number;
  /** Kappen an den Enden weglassen (wenn ein Nachbar sie verdeckt). */
  noCaps?: boolean;
}

const MITER_LIMIT = 3;

/** Sammelt Bauteile und Profile zu Geometrien je Material (props, metal, glass). */
export class PartSink {
  private readonly buckets: Record<Bucket, Accumulator> = {
    props: new Accumulator(),
    metal: new Accumulator(),
    glass: new Accumulator(),
  };
  triangles = 0;

  get empty(): boolean {
    return this.triangles === 0;
  }

  /** Setzt ein Bauteil. */
  add(name: string, at: Placement, tints?: Tints): void {
    const part = getPart(name);
    const sx = at.sx ?? 1;
    const sy = at.sy ?? 1;
    const sz = at.sz ?? 1;
    const cr = Math.cos(at.rotY ?? 0);
    const sr = Math.sin(at.rotY ?? 0);
    const tilt = at.tilt ?? 0;
    const ct = Math.cos(tilt);
    const st = Math.sin(tilt);
    for (const mesh of part.meshes) {
      const acc = this.buckets[mesh.bucket];
      const colors = tintedColors(part, mesh, tints?.[mesh.kind]);
      const base = acc.vertexCount;
      const n = mesh.pos.length / 3;
      for (let i = 0; i < n; i++) {
        // Maßstab, dann Kippen um x, dann Drehen um y, dann Verschieben.
        const x = mesh.pos[i * 3] * sx;
        let y = mesh.pos[i * 3 + 1] * sy;
        let z = mesh.pos[i * 3 + 2] * sz;
        const nx = mesh.nrm[i * 3] / sx;
        let ny = mesh.nrm[i * 3 + 1] / sy;
        let nz = mesh.nrm[i * 3 + 2] / sz;
        if (tilt !== 0) {
          const y2 = y * ct - z * st;
          z = y * st + z * ct;
          y = y2;
          const ny2 = ny * ct - nz * st;
          nz = ny * st + nz * ct;
          ny = ny2;
        }
        const wx = x * cr + z * sr;
        const wz = -x * sr + z * cr;
        const wnx = nx * cr + nz * sr;
        const wnz = -nx * sr + nz * cr;
        const nl = Math.hypot(wnx, ny, wnz) || 1;
        acc.pos.push(wx + at.x, y + at.y, wz + at.z);
        acc.nrm.push(wnx / nl, ny / nl, wnz / nl);
        acc.col.push(colors[i * 3], colors[i * 3 + 1], colors[i * 3 + 2]);
      }
      for (let i = 0; i < mesh.idx.length; i++) acc.idx.push(base + mesh.idx[i]);
      this.triangles += mesh.idx.length / 3;
    }
  }

  /**
   * Zieht ein Profil von a nach b. Die Profil-Achsen: x entlang der Strecke, z waagerecht senkrecht dazu (bei einer
   * Hauskante: aus der Wand heraus), y senkrecht zu beiden (bei einer waagerechten Strecke: oben).
   */
  sweep(name: string, a: Vec3, b: Vec3, options: SweepOptions = {}): void {
    const profile = getProfile(name);
    let dx = b[0] - a[0];
    let dy = b[1] - a[1];
    let dz = b[2] - a[2];
    const len = Math.hypot(dx, dy, dz);
    if (len < 1e-4) return;
    dx /= len;
    dy /= len;
    dz /= len;
    // z-Achse: waagerecht, senkrecht zur Strecke (aus der Wand heraus), y-Achse: z × x.
    let zx = -dz;
    let zz = dx;
    const zl = Math.hypot(zx, zz) || 1;
    zx /= zl;
    zz /= zl;
    const yx = 0 * dz - zz * dy;
    const yy = zz * dx - zx * dz;
    const yz = zx * dy - 0 * dx;
    const acc = this.buckets[profile.bucket];
    const tint = options.tint;
    const c = profile.color;
    const tr = tint === undefined ? 1 : ((tint >> 16) & 255) / 255;
    const tg = tint === undefined ? 1 : ((tint >> 8) & 255) / 255;
    const tb = tint === undefined ? 1 : (tint & 255) / 255;
    const cr = (c[0] * tr) ** GAMMA;
    const cg = (c[1] * tg) ** GAMMA;
    const cb = (c[2] * tb) ** GAMMA;
    const m0 = Math.max(-MITER_LIMIT, Math.min(MITER_LIMIT, options.miter0 ?? 0));
    const m1 = Math.max(-MITER_LIMIT, Math.min(MITER_LIMIT, options.miter1 ?? 0));
    const outOff = options.out ?? 0;
    const lift = options.lift ?? 0;
    const n = profile.pts.length;
    const point = (i: number, end: boolean): [number, number, number] => {
      const [pz, py] = profile.pts[i];
      const z = pz + outOff;
      const y = py + lift;
      const along = end ? len + pz * m1 : -pz * m0;
      return [a[0] + dx * along + zx * z + yx * y, a[1] + dy * along + yy * y, a[2] + dz * along + zz * z + yz * y];
    };
    const push = (p: [number, number, number], nx: number, ny: number, nz: number) => {
      acc.pos.push(p[0], p[1], p[2]);
      acc.nrm.push(nx, ny, nz);
      acc.col.push(cr, cg, cb);
    };
    const normal3 = (k: number): [number, number, number] => {
      const [nz2, ny2] = profile.normals[k];
      return [zx * nz2 + yx * ny2, yy * ny2, zz * nz2 + yz * ny2];
    };
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const base = acc.vertexCount;
      const nf = normal3(i);
      let n0 = nf;
      let n1 = nf;
      if (profile.smooth) {
        n0 = avg(normal3((i + n - 1) % n), nf);
        n1 = avg(nf, normal3(j));
      }
      push(point(i, false), n0[0], n0[1], n0[2]);
      push(point(j, false), n1[0], n1[1], n1[2]);
      push(point(j, true), n1[0], n1[1], n1[2]);
      push(point(i, true), n0[0], n0[1], n0[2]);
      // Gegen den Uhrzeigersinn von außen: Strecke entlang x, Profil gegen den Uhrzeigersinn → (i0, i3, i2, i1) von außen
      acc.idx.push(base, base + 3, base + 2, base, base + 2, base + 1);
      this.triangles += 2;
    }
    if (!options.noCaps) {
      for (const end of [false, true]) {
        const base = acc.vertexCount;
        const sign = end ? 1 : -1;
        const cn: [number, number, number] = [dx * sign, dy * sign, dz * sign];
        for (let i = 0; i < n; i++) push(point(i, end), cn[0], cn[1], cn[2]);
        for (let k = 0; k < profile.cap.length; k += 3) {
          if (end) acc.idx.push(base + profile.cap[k], base + profile.cap[k + 2], base + profile.cap[k + 1]);
          else acc.idx.push(base + profile.cap[k], base + profile.cap[k + 1], base + profile.cap[k + 2]);
        }
        this.triangles += profile.cap.length / 3;
      }
    }
  }

  /** Fertige Netze: je Material ein Mesh. */
  build(materials: Record<Bucket, Material>, name: string, shadows = true): Group {
    const group = new Group();
    group.name = name;
    for (const bucket of ['props', 'metal', 'glass'] as const) {
      const acc = this.buckets[bucket];
      if (acc.idx.length === 0) continue;
      const geometry = new BufferGeometry();
      geometry.setAttribute('position', new Float32BufferAttribute(acc.pos, 3));
      geometry.setAttribute('normal', new Float32BufferAttribute(acc.nrm, 3));
      geometry.setAttribute('color', new Float32BufferAttribute(acc.col, 3));
      geometry.setIndex(acc.idx);
      geometry.computeBoundingSphere();
      geometry.computeBoundingBox();
      const mesh = new Mesh(geometry, materials[bucket]);
      mesh.name = `${name}:${bucket}`;
      mesh.castShadow = shadows;
      mesh.receiveShadow = shadows;
      mesh.matrixAutoUpdate = false;
      group.add(mesh);
    }
    return group;
  }
}

function avg(a: [number, number, number], b: [number, number, number]): [number, number, number] {
  const x = a[0] + b[0];
  const y = a[1] + b[1];
  const z = a[2] + b[2];
  const l = Math.hypot(x, y, z) || 1;
  return [x / l, y / l, z / l];
}
