// Straßenmöbel aus Blender (`tools/build-furniture.py`, Ausgabe `data/furniture.json`): Mülltonnen, Bänke, Stühle,
// Fahrräder, Laternen, Ampeln, Schilder, Wartehäuschen … mit Fasen, Schrauben und Rippen. Jedes Modell liegt in vier
// Detailstufen vor (0 nah, 1 ab ca. 25 m ohne Kleinteile, 2 ab ca. 60 m grobe Form, 3 ab ca. 120 m Silhouette) und
// getrennt nach Material. Hier werden die aufgestellten Möbel je 40-m-Kachel, Stufe und Sammler (Material) zu je einem
// Netz verschmolzen. Welche Stufe einer Kachel gezeichnet wird, hängt vom Abstand der Kamera zur Kachel ab und wird nur
// alle halbe Sekunde oder nach 3 m Bewegung neu entschieden. Alles Zufällige geschieht in den Aufrufern (fest gewürfelt).

import {
  BufferGeometry,
  type Camera,
  Euler,
  Float32BufferAttribute,
  Group,
  type Material,
  Matrix4,
  Mesh,
  Quaternion,
  Uint16BufferAttribute,
  Uint32BufferAttribute,
  Vector3,
} from 'three';
import { unzlibSync } from 'three/addons/libs/fflate.module.js';
import type { PrintTile } from '../textures/props';
import raw from './data/furniture.json';

/** Sammler, in die ein Material des Modells wandert (die Materialien selbst stellt der Aufrufer). */
export type Bucket = 'solid' | 'paint' | 'metal' | 'glass' | 'glow' | 'print';

const BUCKET_OF: Record<string, Bucket> = {
  metal: 'metal',
  paint: 'paint',
  glass: 'glass',
  light: 'glow',
  print: 'print',
  wood: 'solid',
  plastic: 'solid',
  rubber: 'solid',
  fabric: 'solid',
  stone: 'solid',
};

/**
 * Je weiter weg, desto weniger Sammler (Zeichenaufrufe): ab Stufe 1 fallen Metall und Glas ins Feste, ab Stufe 2 alles
 * (auch Lack, Druck und das Leuchtende; die Höfe der Lampen zeichnet props.ts). Die Unterschiede sieht man dort nicht.
 */
function bucketAt(bucket: Bucket, level: number): Bucket {
  if (level >= 3) return 'solid';
  if (level === 2) return 'solid';
  if (level === 1) return bucket === 'metal' || bucket === 'glass' ? 'solid' : bucket;
  return bucket;
}

/** Kantenlänge der Kacheln, nach denen Möbel gesammelt und in der Stufe gewählt werden (Meter). */
export const FURNITURE_TILE = 40;
/**
 * Für die Ferne gibt es dieselben Möbel zusätzlich in größeren Kacheln (weniger Zeichenaufrufe): ab Stufe 2 in
 * Kacheln von 2 × 40 m, ab Stufe 3 in Kacheln von 4 × 40 m. Eine große Kachel wird nur gezeichnet, wenn sie ganz in der
 * Entfernung ihrer Stufen liegt; dann schweigen die feineren Kacheln darin.
 */
const GRIDS = [
  { factor: 1, from: 0 },
  { factor: 2, from: 2 },
  { factor: 4, from: 3 },
] as const;
/** Bis zu diesem Abstand zur Kachel (Meter) gilt Stufe 0, 1, 2, 3; weiter weg wird nichts gezeichnet. */
export const LOD_DISTANCES: readonly number[] = [25, 60, 120, 260];
/** Die Wahl der Stufen wird nach so vielen Sekunden oder Metern Kamerabewegung neu getroffen. */
const RESORT_SECONDS = 0.5;
const RESORT_METERS = 3;

interface RawPart {
  /** Material. */
  m: string;
  /** Anzahl Ecken und Indizes. */
  v: number;
  i: number;
  /** Packblock (zlib, Base64): Positionen int16, bei Druck UVs uint16, Indizes uint16, Normalen int8, Palettenindizes uint8. */
  d: string;
  t?: number;
  slot?: string;
}

interface RawModel {
  lods: { parts: RawPart[]; tris: number; verts: number }[];
  palette: string[];
}

interface Part {
  bucket: Bucket;
  material: string;
  tint: boolean;
  slot: string | null;
  position: Int16Array;
  normal: Int8Array;
  color: Uint8Array;
  uv: Uint16Array | null;
  index: Uint16Array;
}

export interface FurnitureModel {
  id: string;
  /** Teile je Stufe; fehlt die Stufe (kleine Dinge in der Ferne), ist der Eintrag null. */
  lods: (Part[] | null)[];
  /** Palette als lineare Farben [r, g, b, …]. */
  palette: Float32Array;
  triangles: number[];
}

function bytesOf(text: string): Uint8Array {
  const binary = atob(text);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

/** Entpackt den Block eines Teils (Aufbau siehe RawPart.d und tools/furniture_geo.py). */
function decodePart(raw: RawPart): Part {
  const packed = unzlibSync(bytesOf(raw.d));
  const buffer = packed.buffer.slice(packed.byteOffset, packed.byteOffset + packed.byteLength) as ArrayBuffer;
  let at = 0;
  const position = new Int16Array(buffer, at, raw.v * 3);
  at += raw.v * 6;
  let uv: Uint16Array | null = null;
  if (raw.slot) {
    uv = new Uint16Array(buffer, at, raw.v * 2);
    at += raw.v * 4;
  }
  const index = new Uint16Array(buffer, at, raw.i);
  at += raw.i * 2;
  const normal = new Int8Array(buffer, at, raw.v * 3);
  at += raw.v * 3;
  const color = new Uint8Array(buffer, at, raw.v);
  return {
    bucket: BUCKET_OF[raw.m],
    material: raw.m,
    tint: raw.t === 1,
    slot: raw.slot ?? null,
    position,
    normal,
    color,
    uv,
    index,
  };
}

const cache = new Map<string, FurnitureModel>();

/** Alle Modelle der Datei (Namen). */
export const FURNITURE_IDS: readonly string[] = Object.keys((raw as unknown as { models: object }).models);

/** Ein Modell aus der Datei, entpackt (einmal; danach aus dem Zwischenspeicher). */
export function furnitureModel(id: string): FurnitureModel {
  const hit = cache.get(id);
  if (hit) return hit;
  const source = (raw as unknown as { models: Record<string, RawModel> }).models[id];
  if (!source) throw new Error(`Straßenmöbel "${id}" gibt es nicht`);
  const palette = new Float32Array(source.palette.length * 3);
  source.palette.forEach((hex, i) => {
    const value = Number.parseInt(hex, 16);
    // sRGB-Farben, wie bei den übrigen Teilen der Straße mit der Näherung 2,2 in linear gebracht
    palette[i * 3] = ((value >> 16) & 255) / 255;
    palette[i * 3 + 1] = ((value >> 8) & 255) / 255;
    palette[i * 3 + 2] = (value & 255) / 255;
  });
  for (let i = 0; i < palette.length; i++) palette[i] = palette[i] ** 2.2;
  const lods: (Part[] | null)[] = [null, null, null, null];
  const triangles = [0, 0, 0, 0];
  source.lods.forEach((lod, level) => {
    if (lod.parts.length === 0) return;
    triangles[level] = lod.tris;
    lods[level] = lod.parts.map(decodePart);
  });
  const model: FurnitureModel = { id, lods, palette, triangles };
  cache.set(id, model);
  return model;
}

export interface FurnitureOptions {
  /** Farbe (sRGB, 0xrrggbb) für die Teile, die das Modell als tönbar kennzeichnet (Lack der Tonne, Stoff des Schirms). */
  tint?: number;
  rotX?: number;
  rotZ?: number;
  scale?: number;
  /** Bedruckte Flächen: Platz im Modell → Kennung im Druck-Atlas (sonst gilt der Name des Platzes als Kennung). */
  prints?: Record<string, string>;
}

interface Item {
  model: FurnitureModel;
  matrix: Matrix4;
  quaternion: Quaternion;
  scale: number;
  tint: [number, number, number] | null;
  prints?: Record<string, string>;
  tileX: number;
  tileZ: number;
}

interface TileEntry {
  x0: number;
  x1: number;
  z0: number;
  z1: number;
  /** Netze je Stufe. */
  levels: Mesh[][];
  /** Schlüssel der größeren Kacheln, die diese in der Ferne ersetzen (mittlere, grobe). */
  parents: string[];
  /** Ab welcher Stufe die Kachel Netze hat (0 fein, 2 mittel, 3 grob). */
  from: number;
}

export interface FurnitureView {
  group: Group;
  /** Wählt je Kachel die Stufe nach dem Abstand der Kamera (nur alle halbe Sekunde oder 3 m). */
  update(camera: Camera, time: number): void;
  /** Wie viele Kacheln gerade in welcher Stufe gezeichnet werden (Index 4 = nicht gezeichnet). */
  levelCounts(): number[];
  /** Dreiecke und Netze der gerade sichtbaren Stufen. */
  drawn(): { triangles: number; meshes: number };
  dispose(): void;
}

/** Schattierung wie in Blender gedacht: unten und auf der Unterseite dunkler (billige Verdeckung). */
function shadeOf(ny: number, y: number): number {
  return (0.74 + 0.26 * (0.5 + 0.5 * ny)) * (0.8 + 0.2 * Math.max(0, Math.min(1, y / 0.45)));
}

export class FurnitureLayer {
  private readonly items: Item[] = [];
  /**
   * Haken: Wer ein Möbel übernimmt (zum Beispiel ein Fahrrad, das der Spieler nehmen kann), gibt true zurück; es kommt
   * dann nicht in die verschmolzenen Kacheln.
   */
  intercept: ((id: string, x: number, y: number, heading: number, options: FurnitureOptions) => boolean) | null = null;

  constructor(
    private readonly materialOf: (bucket: Bucket) => Material,
    private readonly tileOf: (id: string) => PrintTile,
  ) {}

  get count(): number {
    return this.items.length;
  }

  /**
   * Stellt ein Möbel auf: Lage in Daten-Koordinaten (x Osten, y Norden), h = Höhe des Bodens, heading = Drehung um die
   * Hochachse (wie bei `place`).
   */
  add(id: string, x: number, y: number, h: number, heading: number, options: FurnitureOptions = {}): void {
    if (this.intercept?.(id, x, y, heading, options)) return;
    const model = furnitureModel(id);
    const scale = options.scale ?? 1;
    const quaternion = new Quaternion().setFromEuler(new Euler(options.rotX ?? 0, heading, options.rotZ ?? 0, 'YXZ'));
    const matrix = new Matrix4().compose(new Vector3(x, h, -y), quaternion, new Vector3(scale, scale, scale));
    let tint: Item['tint'] = null;
    if (options.tint !== undefined) {
      tint = [
        (((options.tint >> 16) & 255) / 255) ** 2.2,
        (((options.tint >> 8) & 255) / 255) ** 2.2,
        ((options.tint & 255) / 255) ** 2.2,
      ];
    }
    this.items.push({
      model,
      matrix,
      quaternion,
      scale,
      tint,
      prints: options.prints,
      tileX: Math.floor(x / FURNITURE_TILE),
      tileZ: Math.floor(-y / FURNITURE_TILE),
    });
  }

  build(): FurnitureView {
    const group = new Group();
    group.name = 'furniture';
    // Sammeln: (Kachel, Stufe, Sammler) → Einträge
    const buckets = new Map<string, { item: Item; part: Part }[]>();
    const tiles = new Map<string, TileEntry>();
    const keyOf = (grid: number, item: Item) =>
      `g${grid}:${Math.floor(item.tileX / GRIDS[grid].factor)}:${Math.floor(item.tileZ / GRIDS[grid].factor)}`;
    for (const item of this.items) {
      for (let grid = 0; grid < GRIDS.length; grid++) {
        const key = keyOf(grid, item);
        if (tiles.has(key)) continue;
        const size = FURNITURE_TILE * GRIDS[grid].factor;
        const cx = Math.floor(item.tileX / GRIDS[grid].factor);
        const cz = Math.floor(item.tileZ / GRIDS[grid].factor);
        tiles.set(key, {
          x0: cx * size,
          x1: (cx + 1) * size,
          z0: cz * size,
          z1: (cz + 1) * size,
          levels: [[], [], [], []],
          parents: Array.from({ length: GRIDS.length - grid - 1 }, (_, k) => keyOf(grid + 1 + k, item)),
          from: GRIDS[grid].from,
        });
      }
      item.model.lods.forEach((parts, level) => {
        if (!parts) return;
        for (const part of parts) {
          for (let grid = 0; grid < GRIDS.length; grid++) {
            if (level < GRIDS[grid].from) continue;
            // Die größeren Kacheln tragen nur die Stufen ab ihrem Beginn, bis Stufe 2 getrennt, ab 2 alles als Festes
            const key = `${keyOf(grid, item)}|${level}|${bucketAt(part.bucket, level)}`;
            const list = buckets.get(key);
            if (list) list.push({ item, part });
            else buckets.set(key, [{ item, part }]);
          }
        }
      });
    }
    const pos = new Vector3();
    const nrm = new Vector3();
    for (const [key, list] of buckets) {
      const [tkey, levelText, bucket] = key.split('|');
      const level = Number(levelText);
      let vertexTotal = 0;
      let indexTotal = 0;
      for (const { part } of list) {
        vertexTotal += part.color.length;
        indexTotal += part.index.length;
      }
      const position = new Float32Array(vertexTotal * 3);
      const normal = new Float32Array(vertexTotal * 3);
      const color = new Float32Array(vertexTotal * 3);
      const isPrint = bucket === 'print';
      const uv = isPrint ? new Float32Array(vertexTotal * 2) : null;
      const index = vertexTotal > 65535 ? new Uint32Array(indexTotal) : new Uint16Array(indexTotal);
      let v = 0;
      let ix = 0;
      for (const { item, part } of list) {
        const e = item.matrix.elements;
        const palette = item.model.palette;
        const lit = part.material !== 'light' && part.material !== 'print';
        const tile = part.slot ? this.tileOf(item.prints?.[part.slot] ?? part.slot) : null;
        const count = part.color.length;
        for (let k = 0; k < count; k++) {
          const px = part.position[k * 3] / 1000;
          const py = part.position[k * 3 + 1] / 1000;
          const pz = part.position[k * 3 + 2] / 1000;
          pos.set(
            e[0] * px + e[4] * py + e[8] * pz + e[12],
            e[1] * px + e[5] * py + e[9] * pz + e[13],
            e[2] * px + e[6] * py + e[10] * pz + e[14],
          );
          const o = (v + k) * 3;
          position[o] = pos.x;
          position[o + 1] = pos.y;
          position[o + 2] = pos.z;
          const nx = part.normal[k * 3] / 127;
          const ny = part.normal[k * 3 + 1] / 127;
          const nz = part.normal[k * 3 + 2] / 127;
          nrm.set(nx, ny, nz).applyQuaternion(item.quaternion);
          normal[o] = nrm.x;
          normal[o + 1] = nrm.y;
          normal[o + 2] = nrm.z;
          const shade = lit ? shadeOf(ny, py) : 1;
          const pi = part.color[k] * 3;
          let r = palette[pi] * shade;
          let g = palette[pi + 1] * shade;
          let b = palette[pi + 2] * shade;
          if (part.tint && item.tint) {
            r *= item.tint[0];
            g *= item.tint[1];
            b *= item.tint[2];
          }
          color[o] = r;
          color[o + 1] = g;
          color[o + 2] = b;
          if (uv && part.uv && tile) {
            uv[(v + k) * 2] = tile.u0 + (part.uv[k * 2] / 65535) * (tile.u1 - tile.u0);
            uv[(v + k) * 2 + 1] = tile.v0 + (part.uv[k * 2 + 1] / 65535) * (tile.v1 - tile.v0);
          }
        }
        for (let k = 0; k < part.index.length; k++) index[ix++] = part.index[k] + v;
        v += count;
      }
      const geometry = new BufferGeometry();
      geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
      geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
      geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
      if (uv) geometry.setAttribute('uv', new Float32BufferAttribute(uv, 2));
      geometry.setIndex(
        index instanceof Uint32Array ? new Uint32BufferAttribute(index, 1) : new Uint16BufferAttribute(index, 1),
      );
      geometry.computeBoundingSphere();
      const mesh = new Mesh(geometry, this.materialOf(bucket as Bucket));
      mesh.matrixAutoUpdate = false;
      mesh.castShadow = level <= 1 && bucket !== 'glow';
      mesh.receiveShadow = bucket !== 'glow';
      mesh.visible = false;
      mesh.name = `furniture-${tkey}-L${level}-${bucket}`;
      mesh.userData.triangles = indexTotal / 3;
      group.add(mesh);
      tiles.get(tkey)?.levels[level].push(mesh);
    }
    const entries = [...tiles.values()];
    const tmp = new Vector3();
    let last: { x: number; z: number; time: number } | null = null;
    const counts = [0, 0, 0, 0, 0];
    const distanceTo = (tile: TileEntry) =>
      Math.hypot(Math.max(tile.x0 - tmp.x, 0, tmp.x - tile.x1), Math.max(tile.z0 - tmp.z, 0, tmp.z - tile.z1));
    const choose = (camera: Camera) => {
      camera.getWorldPosition(tmp);
      counts.fill(0);
      // Größere Kacheln gelten, wenn sie ganz in ihren Stufen liegen (Abstand zur nächsten Ecke); dann ruhen die darin.
      const taken = new Set<string>();
      for (const from of [3, 2]) {
        for (const [key, tile] of tiles) {
          if (tile.from !== from) continue;
          const d = distanceTo(tile);
          const own = d >= LOD_DISTANCES[from - 1] && !tile.parents.some((parent) => taken.has(parent));
          if (d >= LOD_DISTANCES[from - 1]) taken.add(key);
          let level = LOD_DISTANCES.findIndex((limit) => d < limit);
          if (level < 0) level = 4;
          tile.levels.forEach((meshes, l) => {
            for (const mesh of meshes) mesh.visible = own && l === level;
          });
        }
      }
      for (const tile of entries) {
        if (tile.from !== 0) continue;
        const d = distanceTo(tile);
        let level = LOD_DISTANCES.findIndex((limit) => d < limit);
        if (level < 0) level = 4;
        if (tile.parents.some((key) => taken.has(key))) level = 4;
        counts[level]++;
        tile.levels.forEach((meshes, l) => {
          for (const mesh of meshes) mesh.visible = l === level;
        });
      }
    };
    return {
      group,
      update(camera, time) {
        camera.getWorldPosition(tmp);
        if (
          last &&
          Math.hypot(tmp.x - last.x, tmp.z - last.z) < RESORT_METERS &&
          Math.abs(time - last.time) < RESORT_SECONDS
        )
          return;
        last = { x: tmp.x, z: tmp.z, time };
        choose(camera);
      },
      levelCounts: () => [...counts],
      drawn() {
        let triangles = 0;
        let meshes = 0;
        for (const tile of entries) {
          for (const list of tile.levels) {
            for (const mesh of list) {
              if (!mesh.visible) continue;
              meshes++;
              triangles += mesh.userData.triangles as number;
            }
          }
        }
        return { triangles, meshes };
      },
      dispose() {
        group.traverse((object) => {
          if ((object as Mesh).isMesh) (object as Mesh).geometry.dispose();
        });
      },
    };
  }
}
