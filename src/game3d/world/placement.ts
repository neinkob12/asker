// Gemeinsames Werkzeug für alles, was auf der Straße steht (props.ts, cars.ts, trees.ts, street.ts): wo ist Gehweg, wo
// ist schon etwas, wie kommt ein Bauteil in die Sammler. Koordinaten wie in den Daten (x Osten, y Norden), die Szene
// hat Z = -y.

import {
  type BufferGeometry,
  CylinderGeometry,
  ExtrudeGeometry,
  Float32BufferAttribute,
  type Material,
  Quaternion,
  Shape,
  Vector3,
} from 'three';
import { mergeGeometries, toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';
import type { PrintTile } from '../textures/props';
import type { DoorZones } from './doorZones';
import type { FurnitureLayer } from './furniture';
import type { AreaIndex, SegmentGrid } from './geo';
import type { KiezMaterials } from './materials';
import type { PartBin } from './parts';
import type { Raised } from './raised';
import type { KiezArea, KiezBuilding, KiezData } from './types';

/** Merkt sich belegte Stellen (Punkt mit Radius) und sagt, ob ein neuer Gegenstand noch Platz hat. */
export class Occupancy {
  private readonly cells = new Map<string, number[]>();
  constructor(private readonly cell = 4) {}

  private key(cx: number, cy: number): string {
    return `${cx}:${cy}`;
  }

  free(x: number, y: number, radius: number): boolean {
    const reach = radius + 3;
    const x0 = Math.floor((x - reach) / this.cell);
    const x1 = Math.floor((x + reach) / this.cell);
    const y0 = Math.floor((y - reach) / this.cell);
    const y1 = Math.floor((y + reach) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const list = this.cells.get(this.key(cx, cy));
        if (!list) continue;
        for (let i = 0; i < list.length; i += 3) {
          if (Math.hypot(list[i] - x, list[i + 1] - y) < list[i + 2] + radius) return false;
        }
      }
    }
    return true;
  }

  take(x: number, y: number, radius: number): void {
    const key = this.key(Math.floor(x / this.cell), Math.floor(y / this.cell));
    const list = this.cells.get(key);
    if (list) list.push(x, y, radius);
    else this.cells.set(key, [x, y, radius]);
  }
}

export interface PropBins {
  /** Matte Teile mit Eckfarben (Kunststoff, Holz, Stoff). */
  solid: PartBin;
  /** Autolack: glänzend mit Klarlack. */
  paint: PartBin;
  /** Metall (Masten, Fahrräder, Felgen). */
  metal: PartBin;
  /** Glas (Autoscheiben, Lampen, Wartehäuschen). */
  glass: PartBin;
  /** Leuchtet bei Nacht (Lampenschirme, Lichterketten). */
  glow: PartBin;
  /** Bedruckte Flächen (Plakate, Schilder): UVs zeigen in den Druck-Atlas. */
  print: PartBin;
}

export interface PropContext {
  data: KiezData;
  materials: KiezMaterials;
  buildings: AreaIndex<KiezBuilding>;
  blocks: AreaIndex<KiezArea>;
  /** Grünflächen (Rasen): Hier stehen keine Bänke, Wartehäuschen oder Schilder. */
  greens: AreaIndex<KiezArea>;
  /** Hauswände. */
  walls: SegmentGrid;
  /** Mittellinien der Fahrbahnen (ref = Index der Straße). */
  roadGrid: SegmentGrid;
  occupied: Occupancy;
  /** Freie Streifen vor den Türen der begehbaren Läden: Hier steht nichts (world/doorZones.ts). */
  doorZones: DoorZones;
  bins: PropBins;
  /** Straßenmöbel aus Blender (furniture.ts): je Kachel und Detailstufe verschmolzen, Stufe nach Abstand der Kamera. */
  furniture: FurnitureLayer;
  /** Hindernisse für die Kollision [ax, ay, bx, by] und, wenn man darüber springen kann, die Höhe der Oberkante. */
  colliders: number[][];
  /** Art jedes Hindernisses (gleicher Index wie `colliders`; leer, wenn ohne Art). */
  colliderKinds: string[];
  /** Standflächen niedriger Hindernisse (Bänke, Kübel, Tische): Auf ihnen kann der Spieler landen. */
  solids: SolidSpec[];
  /** Bodenflächen mit eigener Höhe (Beete mit Randsteinen, Baumscheiben): gehen ins Höhenfeld (raised.ts). */
  raised: Raised[];
  /** Material der bedruckten Teile (Druck-Atlas). */
  print: Material;
  /** Material des Autolacks. */
  paint: Material;
  groundAt(x: number, y: number): number;
}

/** Standfläche eines niedrigen Hindernisses (Kreis oder gedrehtes Rechteck), Oberkante absolut in der Szene. */
export type SolidSpec =
  | { shape: 'circle'; x: number; y: number; r: number; top: number; kind: string }
  | { shape: 'box'; x: number; y: number; heading: number; hx: number; hz: number; top: number; kind: string };

/** Abstand (Meter) neben dem Türstreifen, in dem Straßenmöbel nicht stehen (Stühle, Schirme und Kübel ragen hinein). */
export const DOOR_MARGIN = 0.9;

/** Liegt der Punkt auf freiem Gehweg (nicht im Haus, nicht an der Wand, nicht auf der Fahrbahn)? */
export function onSidewalk(ctx: PropContext, x: number, y: number, wall = 0.5, road = 0.6): boolean {
  const { data } = ctx;
  if (Math.abs(x) > data.half - 2 || Math.abs(y) > data.half - 2) return false;
  // Vor Ladentüren bleibt ein Streifen frei; der Rand ist so breit, dass auch Stühle und Schirme daneben nicht hineinragen.
  if (ctx.doorZones.blocked(x, y, DOOR_MARGIN)) return false;
  if (ctx.blocks.find(x, y) < 0 || ctx.buildings.find(x, y) >= 0 || ctx.greens.find(x, y) >= 0) return false;
  if (wall > 0 && ctx.walls.nearest(x, y, wall)) return false;
  const near = ctx.roadGrid.nearest(x, y, 14);
  if (near && near.d < ctx.data.roads[near.segment.ref].width / 2 + road) return false;
  return true;
}

/**
 * Höhe der Oberkante (Meter über dem Boden) für Hindernisse, die niedrig genug sind, um darüber zu springen. Alles, was
 * hier fehlt, ist für den Spieler unendlich hoch (Tonnen, Kästen, Bäume, Autos, Wände). Der Sprung des Spielers reicht
 * etwa 0,95 m hoch (`JUMP_HEIGHT` in engine/body.ts): bis 1,0 m kommt er auf Kisten, Kübel, Bänke und Tische.
 */
export const COLLIDER_TOP: Readonly<Record<string, number>> = {
  /** Ausgelegte Kisten vor dem Büdchen. */
  crates: 0.5,
  /** Blumenkübel und Pflanzkasten. */
  planter: 0.6,
  /** Bank: die Sitzfläche (die Lehne zählt nicht). */
  bench: 0.45,
  /** Bistrotisch. */
  table: 0.75,
  /** Fahrradbügel. */
  bikestand: 0.8,
  /** Poller. */
  bollard: 0.9,
  /** Hydrant. */
  hydrant: 0.75,
  /** Beetrand und Brunnenrand. */
  rim: 0.45,
};

/** Ab dieser halben Kantenlänge (Meter) kann man auf einem niedrigen Hindernis stehen (kleinere überspringt man nur). */
const PLATFORM_MIN_HALF = 0.25;

/** Trägt eine Strecke mit Art und Höhe in die Hindernisse ein. */
export function pushCollider(ctx: PropContext, line: readonly [number, number, number, number], kind?: string): void {
  const top = kind ? COLLIDER_TOP[kind] : undefined;
  const entry: number[] = [line[0], line[1], line[2], line[3]];
  if (top !== undefined) entry.push(ctx.groundAt((line[0] + line[2]) / 2, (line[1] + line[3]) / 2) + top);
  ctx.colliders.push(entry);
  ctx.colliderKinds.push(kind ?? '');
}

/** Ein Pfosten als Hindernis (Kreuz aus zwei Strecken). Mit Art: niedrige Dinge haben eine Höhe, runde auch eine Standfläche. */
export function postCollider(ctx: PropContext, x: number, y: number, r: number, kind?: string): void {
  pushCollider(ctx, [x - r, y, x + r, y], kind);
  pushCollider(ctx, [x, y - r, x, y + r], kind);
  const top = kind ? COLLIDER_TOP[kind] : undefined;
  if (top !== undefined && r >= PLATFORM_MIN_HALF)
    ctx.solids.push({ shape: 'circle', x, y, r, top: ctx.groundAt(x, y) + top, kind: kind ?? '' });
}

/** Ein gedrehtes Rechteck als Hindernis (Mitte, halbe Länge längs heading, halbe Breite quer). */
export function boxCollider(
  ctx: PropContext,
  x: number,
  y: number,
  heading: number,
  hx: number,
  hz: number,
  kind?: string,
): void {
  const cos = Math.cos(heading);
  const sin = Math.sin(heading);
  const corner = (lx: number, lz: number): [number, number] => [x + lx * cos + lz * sin, y + lx * sin - lz * cos];
  const c = [corner(-hx, -hz), corner(hx, -hz), corner(hx, hz), corner(-hx, hz)];
  for (let i = 0; i < 4; i++) pushCollider(ctx, [c[i][0], c[i][1], c[(i + 1) % 4][0], c[(i + 1) % 4][1]], kind);
  const top = kind ? COLLIDER_TOP[kind] : undefined;
  if (top !== undefined && Math.min(hx, hz) >= PLATFORM_MIN_HALF)
    ctx.solids.push({ shape: 'box', x, y, heading, hx, hz, top: ctx.groundAt(x, y) + top, kind: kind ?? '' });
}

/**
 * Ein Bauteil aus mehreren Grundformen, im eigenen Raum vorbereitet (einmal pro Modell) und dann beliebig oft
 * gesetzt: Teile je Material und Farbe schon verschmolzen.
 */
export interface Template {
  parts: { bin: keyof PropBins; geometry: BufferGeometry; color?: number; paint?: boolean }[];
}

export class TemplateBuilder {
  private readonly lists = new Map<
    string,
    { bin: keyof PropBins; color?: number; paint?: boolean; list: BufferGeometry[] }
  >();

  /** paint: Farbe kommt beim Setzen (Lack eines Autos). crease: Winkel für weiche Kanten (Normalen glätten). */
  add(
    bin: keyof PropBins,
    geometry: BufferGeometry,
    color?: number,
    options: { paint?: boolean; crease?: number } = {},
  ): void {
    let geo = options.crease !== undefined ? toCreasedNormals(geometry, options.crease) : geometry;
    if (geo.index) geo = geo.toNonIndexed();
    if (!geo.getAttribute('uv')) {
      geo.setAttribute('uv', new Float32BufferAttribute(new Float32Array(geo.getAttribute('position').count * 2), 2));
    }
    for (const name of Object.keys(geo.attributes)) {
      if (name !== 'position' && name !== 'normal' && name !== 'uv') geo.deleteAttribute(name);
    }
    const key = `${bin}:${color ?? ''}:${options.paint ? 'p' : ''}`;
    const entry = this.lists.get(key);
    if (entry) entry.list.push(geo);
    else this.lists.set(key, { bin, color, paint: options.paint, list: [geo] });
  }

  build(): Template {
    const parts: Template['parts'] = [];
    for (const entry of this.lists.values()) {
      const merged = mergeGeometries(entry.list, false);
      for (const geometry of entry.list) geometry.dispose();
      if (merged) parts.push({ bin: entry.bin, geometry: merged, color: entry.color, paint: entry.paint });
    }
    return { parts };
  }
}

/** Setzt eine Vorlage in die Sammler: Lage in Daten-Koordinaten, Drehung um die Hochachse, Lackfarbe. */
export function place(
  ctx: PropContext,
  template: Template,
  x: number,
  y: number,
  h: number,
  heading: number,
  paint = 0xffffff,
  tilt?: { rotX?: number; rotZ?: number; scale?: number },
): void {
  for (const part of template.parts) {
    const bin = ctx.bins[part.bin];
    bin.add(part.geometry.clone(), materialOf(ctx, part.bin), {
      x,
      y: h,
      z: -y,
      rotY: heading,
      rotX: tilt?.rotX,
      rotZ: tilt?.rotZ,
      sx: tilt?.scale,
      sy: tilt?.scale,
      sz: tilt?.scale,
      color: part.paint ? paint : (part.color ?? 0xffffff),
    });
  }
}

/** Das Material eines Sammlers. */
export function materialOf(ctx: PropContext, bin: keyof PropBins): Material {
  switch (bin) {
    case 'solid':
      return ctx.materials.props;
    case 'metal':
      return ctx.materials.metal;
    case 'glass':
      return ctx.materials.glass;
    case 'glow':
      return ctx.materials.glowProps;
    case 'print':
      return ctx.print;
    case 'paint':
      return ctx.paint;
  }
}

// ------------------------------------------------------------------------------------------------ Grundformen

/** Ein Rohr oder Ast als sich verjüngender Zylinder von a nach b (Punkte im eigenen Raum, Y oben). */
export function limb(a: Vector3, b: Vector3, r0: number, r1: number, segments = 7, caps = false): BufferGeometry {
  const dir = b.clone().sub(a);
  const length = dir.length();
  const geometry = new CylinderGeometry(r1, r0, length, segments, 1, !caps);
  geometry.translate(0, length / 2, 0);
  geometry.applyQuaternion(new Quaternion().setFromUnitVectors(new Vector3(0, 1, 0), dir.normalize()));
  geometry.translate(a.x, a.y, a.z);
  return geometry;
}

/** Quader mit runden Kanten (Breite x, Höhe y, Tiefe z), Mitte im Ursprung. */
export function roundedBox(w: number, h: number, d: number, radius: number, segments = 2, curve = 4): BufferGeometry {
  const r = Math.min(radius, w / 2 - 0.001, h / 2 - 0.001);
  const bevel = Math.min(radius, d / 2 - 0.001);
  const shape = new Shape();
  const x0 = -w / 2 + bevel;
  const x1 = w / 2 - bevel;
  const y0 = -h / 2 + bevel;
  const y1 = h / 2 - bevel;
  const rr = Math.max(0.001, r - bevel);
  shape.moveTo(x0 + rr, y0);
  shape.lineTo(x1 - rr, y0);
  shape.quadraticCurveTo(x1, y0, x1, y0 + rr);
  shape.lineTo(x1, y1 - rr);
  shape.quadraticCurveTo(x1, y1, x1 - rr, y1);
  shape.lineTo(x0 + rr, y1);
  shape.quadraticCurveTo(x0, y1, x0, y1 - rr);
  shape.lineTo(x0, y0 + rr);
  shape.quadraticCurveTo(x0, y0, x0 + rr, y0);
  const geometry = new ExtrudeGeometry(shape, {
    depth: Math.max(0.001, d - bevel * 2),
    bevelEnabled: bevel > 0.001,
    bevelThickness: bevel,
    bevelSize: bevel,
    bevelSegments: segments,
    curveSegments: curve,
  });
  geometry.translate(0, 0, -(d - bevel * 2) / 2);
  return geometry;
}

/** Schiebt die UVs (0 bis 1) einer Geometrie in eine Kachel des Druck-Atlas. */
export function printUv(geometry: BufferGeometry, tile: PrintTile): BufferGeometry {
  const uv = geometry.getAttribute('uv');
  for (let i = 0; i < uv.count; i++) {
    uv.setXY(i, tile.u0 + uv.getX(i) * (tile.u1 - tile.u0), tile.v0 + uv.getY(i) * (tile.v1 - tile.v0));
  }
  return geometry;
}

/**
 * Die Stellen, an denen Bäume stehen (dieselbe Auswahl wie in trees.ts: nicht im Haus, nicht an der Wand, höchstens
 * einer je drei Meter). Wer etwas um die Bäume baut (Baumscheiben, Bänke), geht von diesen Stellen aus.
 */
export function treeSpots(ctx: PropContext): { x: number; y: number }[] {
  const { data } = ctx;
  const spots: { x: number; y: number }[] = [];
  for (let i = 0; i < data.trees.length; i += 2) {
    const x = data.trees[i];
    const y = data.trees[i + 1];
    if (ctx.buildings.find(x, y) >= 0 || ctx.walls.nearest(x, y, 1.2)) continue;
    if (ctx.doorZones.blocked(x, y, 0.6)) continue;
    if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 3)) continue;
    spots.push({ x, y });
  }
  return spots;
}
