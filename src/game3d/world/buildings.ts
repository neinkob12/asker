// Häuser aus den Grundrissen der Kartendaten. Jedes Haus bekommt fest aus seinem Index einen Baustil, eine Farbe und
// eine Höhe. Die Fassade wird Achse für Achse aus Kacheln des Atlas gelegt (Reste werden als glatte Wand aufgefüllt),
// Wände zum Nachbarn bleiben Brandwände, zur Straße hin gibt es Türen, Fenster, Tore und Läden. Dazu kommen echte
// Bauteile aus Blender (`facadeParts.ts`): Fenster mit Rahmen und Flügeln, Faschen, Türen mit Portal, Balkone, Erker,
// Gauben, Schornsteine, Gesimse als Profile entlang der Kanten. Das Dach ist ein Sattel- oder Walmdach mit Überstand
// (`roofs.ts`), eine Mansarde mit Gauben oder ein flaches Dach mit Rand.
//
// Wie viel davon entsteht, hängt vom Abstand ab. Stufe 1 (mittel, bis etwa 70 m) hat Nischen mit einfachen Fensterbänken
// sowie Türen, Balkone, Gesimse, Dachrinnen und Schornsteine als Bauteile, Stufe 2 (fern) glatte Wände mit den gemalten
// Fenstern, Stufe 3 (weit) nur Wandflächen und Dach. In der unmittelbaren Nähe (etwa 20 m) liegt auf der Stufe 1 noch
// eine Auflage (Stufe 0) mit Fenstern samt Faschen, Läden, Gauben, Quadern, Klingeln und Lampen. Die Häuser sind dafür in
// Kacheln von 160, 80 und 40 m geordnet; `update(Kamera)` wählt die Stufen und baut fehlende Kacheln beim ersten Bedarf.

import { type BufferGeometry, Group, Mesh } from 'three';
import { keyedRandom } from '../../core';
import type { AtlasTile } from '../textures/atlas';
import {
  type FacadeStyle,
  FIREWALL_H,
  FIREWALL_W,
  GROUND_BAY,
  GROUND_HEIGHT,
  type Opening,
  openingsFor,
  ROOF_COLORS,
  ROOF_TILE_HEIGHT,
  ROOF_TILE_WIDTH,
  SHOP_DOOR_OPENING,
  SHOP_HEIGHT,
  SHOP_OPENING,
  SHOPS,
  type ShopDef,
  STYLES,
  type StyleId,
  type StyleVariant,
  shopTile,
  tileId,
} from '../textures/tiles';
import { PartSink, type Tints } from './facadeParts';
import { AreaIndex, insetRing, pointInArea, type Ring, ringArea, ringCentroid, ringSize, SegmentGrid } from './geo';
import { CURB } from './ground';
import { type InteriorPlan, planInterior } from './interiors/plan';
import type { KiezMaterials } from './materials';
import { MeshBuilder } from './mesh';
import { gableFits, type Pt, type RoofGeometry, type RoofRect, roofGeometry, roofRect, roofRise } from './roofs';
import type { KiezBuilding, KiezData, KiezRoad } from './types';

/** Ein Laden an einer Fassade: für Lichtschein auf dem Gehweg, Lichter und Figuren davor. */
export interface ShopFront {
  shop: ShopDef;
  /** Spanne an der Fassade, von außen gesehen von links nach rechts. */
  ax: number;
  ay: number;
  bx: number;
  by: number;
  /** Richtung nach außen (zur Straße). */
  nx: number;
  ny: number;
  building: number;
}

/** Eine Haustür an der Straße (für Mülltonnen, Fahrräder und später Figuren). */
export interface DoorSpot {
  x: number;
  y: number;
  nx: number;
  ny: number;
  building: number;
}

export interface BuildingsResult {
  group: Group;
  shops: ShopFront[];
  doors: DoorSpot[];
  /** Läden mit begehbarem Innenraum (Pläne für `world/interiors`); an ihrer Front bleibt in Stufe 0 und 1 ein Loch. */
  interiors: InteriorPlan[];
  /** Welches Haus steht an einem Punkt? */
  index: AreaIndex<KiezBuilding>;
  /** Alle Hauswände, für die Kollision. ref = Index des Hauses. */
  walls: SegmentGrid;
  /** Gesamthöhe je Haus (0 für ausgelassene). */
  heights: number[];
  count: number;
  /**
   * Wählt für die Kamerastelle (Szenen-Koordinaten) die Detailstufe jeder Kachel und baut, was fehlt. Billig, wenn die
   * Kamera still steht; rechnet nur alle halbe Sekunde oder nach ein paar Metern Weg neu. Fehlende Kacheln baut sie
   * nicht auf einmal, sondern über mehrere Bilder (Zeitbudget je Aufruf, Nachbarkacheln im Voraus); bis dahin steht die
   * gröbere Stufe. Mit `force` wird alles sofort fertig (Bildschirmfotos, Tests).
   */
  update(position: { x: number; y?: number; z: number }, force?: boolean): void;
  /** Zählt Kacheln je Stufe (für Messung und Tests). */
  /** Baut die wartenden Kacheln weiter (Zeitbudget je Aufruf); jedes Bild einmal aufrufen. */
  build(): void;
  lodStats(): { tiles: number; level: number[]; built: number };
}

export interface BuildingOptions {
  /** Häuser, die nicht gebaut werden (an ihrer Stelle steht ein Wahrzeichen). */
  skip?: ReadonlySet<number>;
  /** Fester Laden an einem Haus (Index des Hauses → Kennung des Ladens). */
  shops?: Readonly<Record<number, string>>;
}

const STREET_CLASSES: ReadonlySet<string> = new Set([
  'primary',
  'secondary',
  'tertiary',
  'residential',
  'living_street',
  'pedestrian',
  'service',
]);
/** Wie oft ein Haus an so einer Straße einen Laden hat. */
const SHOP_CHANCE: Record<string, number> = {
  primary: 0.8,
  secondary: 0.8,
  tertiary: 0.7,
  pedestrian: 0.75,
  residential: 0.13,
  living_street: 0.1,
  service: 0,
};
const SHED_KINDS: ReadonlySet<string> = new Set(['garage', 'garages', 'shed', 'hut', 'carport', 'roof', 'kiosk']);
const MANSARD_INSET = 0.55;
const PITCH_INSET = 2.1;
const PITCH_RISE = 2.2;
const RIM = 0.5;

/** Detailstufen: 0 nah (alle Bauteile), 1 mittel, 2 fern (Fenster nur gemalt), 3 weit (nur Wandflächen). */
export type Level = 0 | 1 | 2 | 3;
/** Kachelgrößen des Stufenbaums in Metern: Die große Kachel gibt es als Ganzes (Stufe 2 und 3) oder in vier kleinen. */
const TILE_SMALL = 80;
const TILE_BIG = 160;
/** Kacheln der Auflage aus Bauteilen (Stufe 0). */
const OVERLAY_SIZE = 40;
/** Abstand (Rand der Kachel bis Kamera), ab dem die nächste Stufe gilt. */
const BIG_CUTS = [110, 220];
const LEAF_CUTS = [70];
const DETAIL_CUT = 20;
const KEEP_OVERLAYS = 6;
/** Spielraum gegen Hin- und Herspringen an einer Grenze. */
const LOD_MARGIN = 8;
/** So viele nahe und mittlere Kacheln bleiben im Speicher (die zuletzt gebrauchten fliegen zuerst raus). */
const KEEP_NEAR_SETS = 24;
/** Zeit je update()-Aufruf für den Bau von Kacheln (Millisekunden) und wie weit im Voraus gebaut wird (Meter). */
const BUILD_BUDGET_MS = 3.5;
const PRELOAD_AHEAD = 28;
const JUMP_DISTANCE = 60;
/** Alle so viele Aufrufe von update() wird neu gerechnet, sonst nur nach so vielen Metern Weg. */
const UPDATE_EVERY = 30;
const UPDATE_MOVE = 3;

type RoofKind = 'mansard' | 'pitched' | 'rim' | 'none';

interface Plan {
  index: number;
  building: KiezBuilding;
  style: FacadeStyle;
  variant: StyleVariant;
  shed: boolean;
  upper: number;
  /** Höhe eines Obergeschosses dieses Hauses (Häuser nebeneinander sind verschieden hoch). */
  floor: number;
  /** Höhe der Traufe und des höchsten Punktes über der Fahrbahn. */
  eave: number;
  top: number;
  roof: RoofKind;
  roofTile: string;
  roofColor: number;
  balconies: boolean;
  /** Dach mit First über dem Rechteck des Grundrisses (sonst die einfache abgestumpfte Form). */
  rect: RoofRect | null;
  geo: RoofGeometry | null;
  /** Kante und Ring-Nummer der Haustür. */
  rings: RingInfo[];
  center: { x: number; y: number };
  tint: Tints;
}

interface RingInfo {
  ring: Ring;
  hole: boolean;
  edges: Edge[];
}

interface Edge {
  ax: number;
  ay: number;
  bx: number;
  by: number;
  len: number;
  /** Richtung der Kante und nach außen. */
  tx: number;
  ty: number;
  nx: number;
  ny: number;
  hole: boolean;
  /** Grenzt an ein Nachbarhaus, dessen Traufe so hoch liegt. */
  party: boolean;
  neighborEave: number;
  /** Straße vor der Kante, sonst null (Hof). */
  road: KiezRoad | null;
  /** Tangens des halben Knickwinkels am Anfang und am Ende (für Gehrungen der Profile). */
  miter0: number;
  miter1: number;
  /** Nummer in ihrem Ring und Nummer des Rings (für feste Entscheidungen je Feld). */
  slot: number;
}

/** Fest aus Zahlen gewürfelt (0 bis 1): gleiche Eingabe, gleiches Ergebnis, auf jeder Detailstufe. */
function hash01(...values: number[]): number {
  let h = 2166136261;
  for (const v of values) {
    h ^= v | 0;
    h = Math.imul(h, 16777619);
    h ^= h >>> 15;
    h = Math.imul(h, 2246822519);
    h ^= h >>> 13;
  }
  return ((h >>> 0) % 100003) / 100003;
}

function pickWeighted<T>(rng: () => number, entries: readonly (readonly [T, number])[]): T {
  const total = entries.reduce((sum, [, weight]) => sum + weight, 0);
  let roll = rng() * total;
  for (const [value, weight] of entries) {
    roll -= weight;
    if (roll <= 0) return value;
  }
  return entries[entries.length - 1][0];
}

function planBuilding(data: KiezData, building: KiezBuilding, index: number): Plan | null {
  if (ringSize(building.ring) < 3) return null;
  let area = Math.abs(ringArea(building.ring));
  for (const hole of building.holes ?? []) area -= Math.abs(ringArea(hole));
  if (area < 4) return null;
  const rng = keyedRandom(`building:${data.id}:${index}`);
  const kind = building.kind ?? '';
  const shed = SHED_KINDS.has(kind) || area < 42 || (building.height !== undefined && building.height < 4.5);
  const big = area > 650 || ['commercial', 'office', 'retail', 'school', 'university', 'hospital'].includes(kind);
  const styleId = pickWeighted<StyleId>(
    rng,
    big
      ? [
          ['modern', 0.5],
          ['fifties', 0.3],
          ['klinker', 0.2],
        ]
      : [
          ['altbau', 0.44],
          ['fifties', 0.3],
          ['klinker', 0.14],
          ['modern', 0.12],
        ],
  );
  const style = STYLES[styleId];
  const variant = style.variants[Math.floor(rng() * style.variants.length)];
  const center = ringCentroid(building.ring);
  const tint: Tints = { stone: variant.trim, wood: variant.frame, accent: variant.door };
  const base = {
    index,
    building,
    style,
    variant,
    shed,
    rect: null,
    geo: null,
    rings: [] as RingInfo[],
    center,
    tint,
    roofColor: 0x8f4f3c,
  };
  if (shed) {
    const eave = CURB + 2.5 + Math.floor(rng() * 3) * 0.25;
    return { ...base, upper: 0, floor: style.floor, eave, top: eave, roof: 'none', roofTile: '', balconies: false };
  }
  let roof: RoofKind = style.top === 'mansard' ? 'mansard' : styleId === 'modern' ? 'rim' : 'pitched';
  if (roof === 'pitched' && ((building.holes?.length ?? 0) > 0 || building.roof === 'flat')) roof = 'rim';
  const roofHeight = roof === 'mansard' ? style.topHeight : roof === 'pitched' ? PITCH_RISE : RIM;
  let upper: number;
  if (building.floors !== undefined) upper = building.floors - 1;
  else if (building.height !== undefined) {
    upper = Math.round((building.height - GROUND_HEIGHT - roofHeight * 0.6) / style.floor);
  } else upper = (styleId === 'altbau' ? 3 : 2) + Math.floor(rng() * 2.4);
  upper = Math.min(7, Math.max(1, upper));
  // Häuser ohne Höhe in den Daten bekommen etwas andere Geschosshöhen: so stehen die Traufen einer Zeile versetzt.
  const floor =
    building.height === undefined && building.floors === undefined
      ? style.floor * (0.93 + hash01(index, 17) * 0.14)
      : style.floor;
  const eave = CURB + GROUND_HEIGHT + upper * floor;
  const roofTiles = Object.keys(ROOF_COLORS) as (keyof typeof ROOF_COLORS)[];
  const roofKey = roofTiles[Math.floor(rng() * roofTiles.length)];
  const plan: Plan = {
    ...base,
    upper,
    floor,
    eave,
    top: eave + roofHeight,
    roof,
    roofTile: `roof:${roofKey}`,
    roofColor: ROOF_COLORS[roofKey],
    balconies: (styleId === 'fifties' || styleId === 'modern') && rng() < 0.4,
  };
  // Ein Altbau bekommt öfter ein Satteldach statt der Mansarde, wenn der Grundriss ein Rechteck ist.
  const rect = roofRect(building.ring);
  const holes = building.holes?.length ?? 0;
  if (gableFits(rect, holes) && (roof === 'pitched' || (roof === 'mansard' && hash01(index, 5) < 0.3))) {
    plan.roof = 'pitched';
    plan.rect = rect;
    plan.top = eave + roofRise(rect.hs);
  }
  return plan;
}

/** Achsen einer Kante: n Felder der Breite w, links und rechts je pad Meter Rest. */
function layout(len: number, bay: number): { n: number; w: number; pad: number } {
  const n = Math.round(len / bay);
  if (n >= 1 && Math.abs(len / n - bay) <= bay * 0.15) return { n, w: len / n, pad: 0 };
  const full = Math.floor(len / bay);
  return { n: full, w: bay, pad: (len - full * bay) / 2 };
}

/** Lichtfarben der Wohnungen bei Nacht: warm, sehr warm, kühles LED-Weiß, gedimmt (Faktoren auf das Leuchten). */
const ROOM_TINTS: readonly (readonly [number, number, number])[] = [
  [1, 0.94, 0.82],
  [1.08, 0.84, 0.6],
  [0.86, 0.95, 1.12],
  [0.62, 0.5, 0.38],
  [1.12, 0.78, 0.5],
  [0.95, 0.9, 0.86],
];
const ZINC = 0x8a9096;

const point = (e: Edge, s: number, h: number, out = 0): [number, number, number] => [
  e.ax + e.tx * s + e.nx * out,
  e.ay + e.ty * s + e.ny * out,
  h,
];
/** Punkt einer Kante in Szenen-Koordinaten (für die Bauteile). */
const scene = (e: Edge, s: number, h: number, out = 0) => {
  const p = point(e, s, h, out);
  return { x: p[0], y: h, z: -p[1] };
};
const sceneOf = (p: Pt): [number, number, number] => [p[0], p[2], -p[1]];

/** Alles, was ein Satz Häuser (eine Kachel in einer Stufe) sammelt. */
interface Sink {
  /** Fassade und Dachflächen (Atlas). */
  b: MeshBuilder;
  /** Flache Dächer (wiederholte Dachtextur). */
  r: MeshBuilder;
  /** Bauteile aus Blender. */
  p: PartSink;
}

/** Waagerechte Leiste vor der Wand (Gesims): einfach aus Flächen, für die fernen Stufen. */
function ledgeOn(b: MeshBuilder, e: Edge, s0: number, s1: number, h0: number, h1: number, out: number, t: AtlasTile) {
  b.flatQuad(point(e, s0, h0, out), point(e, s1, h0, out), point(e, s1, h1, out), point(e, s0, h1, out), t);
  b.flatQuad(point(e, s0, h1, out), point(e, s1, h1, out), point(e, s1, h1), point(e, s0, h1), t);
  b.flatQuad(point(e, s0, h0), point(e, s1, h0), point(e, s1, h0, out), point(e, s0, h0, out), t, 0x8a8a8a);
}

const newSink = (): Sink => ({ b: new MeshBuilder(false, true), r: new MeshBuilder(false, false), p: new PartSink() });

interface CellStyle {
  reveal: AtlasTile;
  sill: AtlasTile | null;
  /** Verdachung über dem Fenster (Altbau). */
  hood: AtlasTile | null;
  style: StyleId;
  street: boolean;
  rng: () => number;
  /** Lichtfarbe des Fensters (null: neutral). */
  tint: readonly [number, number, number, number] | null;
  /** Feste Zahl für dieses Feld (Würfe der Bauteile), Geschoss und ob es im Erdgeschoss liegt. */
  seed: number;
  floorNo: number;
  ground: boolean;
  window: string;
  /** Die Öffnung bleibt leer: Dahinter steht ein gebauter Innenraum (Läden mit Raum). */
  hollow?: boolean;
}

export function buildBuildings(
  data: KiezData,
  materials: KiezMaterials,
  options: BuildingOptions = {},
): BuildingsResult {
  const atlas = materials.atlas;
  const index = new AreaIndex(data.buildings);
  const walls = new SegmentGrid(12);
  const roadGrid = new SegmentGrid(24);
  data.roads.forEach((road, i) => {
    if (STREET_CLASSES.has(road.class)) roadGrid.addLine(road.line, i);
  });

  const plans: (Plan | null)[] = data.buildings.map((building, i) =>
    options.skip?.has(i) ? null : planBuilding(data, building, i),
  );
  const shops: ShopFront[] = [];
  const doors: DoorSpot[] = [];
  const shopUse = new Map<string, number>();
  /** Welcher Laden an welcher Kante steht, damit jede Stufe dieselben Läden zeigt (Läden würfelt nur der erste Lauf). */
  const shopMemo = new Map<string, ShopDef | null>();
  /** Läden mit Innenraum (Schlüssel Haus:Kante); jede Stufe bekommt dieselbe Antwort. Ein Haus hat höchstens einen. */
  const interiorMemo = new Map<string, InteriorPlan | null>();
  const interiorHouses = new Set<number>();
  const stone = atlas.tile('flat:stone');
  const metal = atlas.tile('flat:metal');

  /** Ordnet die Kanten eines Rings ein: Brandwand, Straßenseite oder Hof. */
  const edgesOf = (plan: Plan, ring: Ring, hole: boolean, ringNo: number): Edge[] => {
    const n = ringSize(ring);
    const edges: Edge[] = [];
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = ring[i * 2];
      const ay = ring[i * 2 + 1];
      const bx = ring[j * 2];
      const by = ring[j * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      const tx = len > 1e-6 ? (bx - ax) / len : 1;
      const ty = len > 1e-6 ? (by - ay) / len : 0;
      const nx = ty;
      const ny = -tx;
      let party = len > 1e-6;
      let neighborEave = Number.POSITIVE_INFINITY;
      for (const t of [0.2, 0.5, 0.8]) {
        const px = ax + (bx - ax) * t + nx * 0.6;
        const py = ay + (by - ay) * t + ny * 0.6;
        const other = index.find(px, py, plan.index);
        const otherPlan = other >= 0 ? plans[other] : null;
        if (!otherPlan) {
          party = false;
          break;
        }
        neighborEave = Math.min(neighborEave, otherPlan.eave);
      }
      let road: KiezRoad | null = null;
      if (!party && len > 1e-6) {
        const mx = (ax + bx) / 2 + nx * 0.6;
        const my = (ay + by) / 2 + ny * 0.6;
        const hit = roadGrid.nearest(mx, my, 34);
        if (hit) {
          const candidate = data.roads[hit.segment.ref];
          const rx = hit.segment.ax + (hit.segment.bx - hit.segment.ax) * hit.t;
          const ry = hit.segment.ay + (hit.segment.by - hit.segment.ay) * hit.t;
          const facing = (rx - mx) * nx + (ry - my) * ny > 0;
          const near = hit.d - candidate.width / 2 <= 11;
          // Freie Sicht bis zur Straße: kein anderes Haus dazwischen.
          let clear = true;
          for (const t of [0.3, 0.6, 0.9]) {
            if (index.find(mx + (rx - mx) * t, my + (ry - my) * t, plan.index) >= 0) clear = false;
          }
          if (facing && near && clear) road = candidate;
        }
      }
      edges.push({
        ax,
        ay,
        bx,
        by,
        len,
        tx,
        ty,
        nx,
        ny,
        hole,
        party,
        neighborEave,
        road,
        miter0: 0,
        miter1: 0,
        slot: ringNo * 1000 + i,
      });
    }
    // Gehrung an den Ecken: Tangens des halben Knickwinkels zwischen zwei Kanten.
    const turn = (a: Edge, c: Edge) =>
      Math.max(-3, Math.min(3, Math.tan(Math.atan2(a.tx * c.ty - a.ty * c.tx, a.tx * c.tx + a.ty * c.ty) / 2)));
    edges.forEach((e, k) => {
      e.miter0 = turn(edges[(k + n - 1) % n], e);
      e.miter1 = turn(e, edges[(k + 1) % n]);
    });
    return edges;
  };

  // Ringe und Kanten aller Häuser (die Nachbarn kennen dafür ihre Traufen schon aus dem Plan).
  const doorEdges = new Map<number, Edge | null>();
  for (const plan of plans) {
    if (!plan) continue;
    const { building } = plan;
    plan.rings = [
      { ring: building.ring, hole: false, edges: edgesOf(plan, building.ring, false, 0) },
      ...(building.holes ?? []).map((hole, k) => ({ ring: hole, hole: true, edges: edgesOf(plan, hole, true, k + 1) })),
    ];
    for (const { ring } of plan.rings) walls.addRing(ring, plan.index);
    // Die Haustür kommt an die längste Straßenseite.
    let doorEdge: Edge | null = null;
    for (const { edges } of plan.rings) {
      for (const e of edges) {
        if (e.party || !e.road || e.len < GROUND_BAY * 0.85) continue;
        if (!doorEdge || e.len > doorEdge.len) doorEdge = e;
      }
    }
    doorEdges.set(plan.index, doorEdge);
    if (plan.rect && plan.roof === 'pitched') plan.geo = pitchedRoof(plan, plan.rect);
  }

  /** Satteldach oder Walmdach über dem Rechteck: Überstand nur, wo kein Nachbar steht; Walm nur an freien Enden. */
  function pitchedRoof(plan: Plan, rect: RoofRect): RoofGeometry {
    const blocked = (u: number, v: number) =>
      index.find(rect.cx + rect.ux * u + rect.vx * v, rect.cy + rect.uy * u + rect.vy * v, plan.index) >= 0;
    const sideBlocked = [1, -1].some((s) => [-0.5, 0, 0.5].some((f) => blocked(f * rect.hl, s * (rect.hs + 0.7))));
    const endBlocked = [-1, 1].map((s) => [-0.5, 0, 0.5].some((f) => blocked(s * (rect.hl + 0.7), f * rect.hs)));
    const hipAt = (end: number) => !endBlocked[end] && rect.hl >= rect.hs + 0.8 && hash01(plan.index, 31, end) < 0.45;
    return roofGeometry(rect, {
      eave: plan.eave,
      rise: plan.top - plan.eave,
      overhang: sideBlocked ? 0.05 : 0.38,
      verge: [endBlocked[0] ? 0 : 0.22, endBlocked[1] ? 0 : 0.22],
      hip: [hipAt(0), hipAt(1)],
    });
  }

  /** Plan des Innenraums für einen Laden an einer Kante (oder null: bleibt gemalt). */
  const interiorOf = (
    plan: Plan,
    e: Edge,
    shop: ShopDef,
    fields: { n: number; w: number; pad: number },
    shopStart: number,
  ): InteriorPlan | null => {
    const key = `${plan.index}:${e.slot}`;
    if (interiorMemo.has(key)) return interiorMemo.get(key) ?? null;
    let result: InteriorPlan | null = null;
    if (!interiorHouses.has(plan.index)) {
      const area = { ring: plan.building.ring, holes: plan.building.holes };
      result = planInterior({
        building: plan.index,
        slot: e.slot,
        shopId: shop.id,
        bays: shop.bays,
        fieldWidth: fields.w,
        doorField: Math.floor(shop.bays / 2),
        edge: { ax: e.ax, ay: e.ay, tx: e.tx, ty: e.ty, nx: e.nx, ny: e.ny, len: e.len },
        s0: fields.pad + shopStart * fields.w,
        ring: plan.building.ring,
        holes: plan.building.holes,
        inside: (x, y) => pointInArea(x, y, area),
      });
      if (result) interiorHouses.add(plan.index);
    }
    interiorMemo.set(key, result);
    return result;
  };

  const pickShop = (
    rng: () => number,
    fields: number,
    forced: string | undefined,
    key: string,
    record: boolean,
  ): ShopDef | null => {
    if (forced) return SHOPS.find((shop) => shop.id === forced) ?? null;
    const fitting = SHOPS.filter((shop) => shop.bays <= fields);
    if (fitting.length === 0) return null;
    // Drei Kandidaten ziehen und den seltensten nehmen: so stehen nicht drei gleiche Läden nebeneinander.
    // Nur der erste Lauf entscheidet; spätere Läufe ziehen dieselben Zahlen (die Würfelfolge bleibt gleich) und
    // nehmen den gemerkten Laden.
    let best: ShopDef | null = null;
    for (let i = 0; i < 3; i++) {
      const candidate = fitting[Math.floor(rng() * fitting.length)];
      if (record && (!best || (shopUse.get(candidate.id) ?? 0) < (shopUse.get(best.id) ?? 0))) best = candidate;
    }
    if (record) shopMemo.set(key, best);
    return shopMemo.get(key) ?? null;
  };

  /** Eine Fassade, ein Dach und ihre Bauteile eines Hauses in der gewünschten Stufe. */
  function emitHouse(plan: Plan, level: Level, sink: Sink, record: boolean): void {
    const { b, p: parts } = sink;
    const { style, variant } = plan;
    const rng = keyedRandom(`facade:${data.id}:${plan.index}`);
    // Eigener Strom für die neuen Kleinteile, damit Läden und Fenster der Häuser gleich bleiben.
    const detailRng = keyedRandom(`facade:${data.id}:${plan.index}:details`);
    const tile = (kind: string) => atlas.tile(tileId(style.id, variant.id, kind));
    const flatWall = tile('flatwall');
    const flatTrim = tile('flattrim');
    const reveal = tile('reveal');
    const sillTile = style.id === 'klinker' ? stone : style.id === 'modern' ? metal : flatTrim;
    // Stufe 0 ist nur die Auflage aus Bauteilen für die Nähe (Fenster, Faschen …), die auf die Kachel in Stufe 1 gelegt wird;
    // `base` sind die Bauteile, die schon in Stufe 1 stehen. Die Wände und Flächen entstehen in Stufe 0 nur zum Wegwerfen.
    const base = level === 1;
    const tints = plan.tint;
    const surround = Math.floor(hash01(plan.index, 9) * 3);
    const firewall = Math.floor(hash01(plan.index, 3) * 4);
    const rotOf = (e: Edge) => Math.atan2(e.ty, e.tx);
    const doorEdge = doorEdges.get(plan.index) ?? null;
    const addSign = (e: Edge, s0: number, s1: number, shop: ShopDef) => addSignOn(b, e, s0, s1, shop, level);
    const addShopExtras = (e: Edge, s0: number, s1: number, shop: ShopDef, r: () => number) =>
      addShopExtrasOn(sink, level, e, s0, s1, shop, r);

    /** Brandwand aus der Kachel mit Flecken und Rissen: Streifen von 4 m, Höhe vom Gehweg gerechnet. */
    const firewallBand = (e: Edge, from: number, to: number) => {
      if (level >= 3) {
        b.flatQuad(point(e, 0, from), point(e, e.len, from), point(e, e.len, to), point(e, 0, to), flatWall);
        return;
      }
      const t = atlas.tile(`firewall:${firewall}`);
      const v0 = Math.min(1, (from - CURB) / FIREWALL_H);
      const v1 = Math.min(1, (to - CURB) / FIREWALL_H);
      const total = e.len;
      // Die Kachel läuft über die ganze Wand; Streifen in Kachelbreite, damit die Flecken nicht gestreckt werden.
      const shift = hash01(plan.index, 11, e.slot) * FIREWALL_W;
      for (let s = 0; s < total - 0.01; s += FIREWALL_W) {
        const s1 = Math.min(total, s + FIREWALL_W);
        const p0 = point(e, s, 0);
        const p1 = point(e, s1, 0);
        const us0 = (shift % FIREWALL_W) / FIREWALL_W;
        const w = (s1 - s) / FIREWALL_W;
        const u0 = us0;
        const u1 = us0 + w;
        if (u1 <= 1) b.wall(p0[0], p0[1], p1[0], p1[1], from, to, t, u0, u1, v0, v1);
        else {
          // Über den Rand der Kachel hinaus: in zwei Stücken, damit nichts sich dehnt.
          const cut = s + (1 - u0) * FIREWALL_W;
          const pc = point(e, cut, 0);
          b.wall(p0[0], p0[1], pc[0], pc[1], from, to, t, u0, 1, v0, v1);
          b.wall(pc[0], pc[1], p1[0], p1[1], from, to, t, 0, u1 - 1, v0, v1);
        }
      }
    };

    const ledge = (e: Edge, s0: number, s1: number, h0: number, h1: number, out: number, t: AtlasTile) =>
      ledgeOn(b, e, s0, s1, h0, h1, out, t);

    /** Profil entlang einer Kante ziehen (nur nah und mittel), mit Gehrung an den Ecken der Kante. */
    const sweep = (name: string, e: Edge, s0: number, s1: number, h: number, tint?: number) => {
      const a = scene(e, s0, h);
      const c = scene(e, s1, h);
      parts.sweep(name, [a.x, a.y, a.z], [c.x, c.y, c.z], {
        tint,
        miter0: s0 <= 0.001 ? e.miter0 : 0,
        miter1: s1 >= e.len - 0.001 ? e.miter1 : 0,
      });
    };

    /**
     * Ein Feld der Fassade mit seinen Öffnungen: Die Wand wird um jede Öffnung herum gelegt, die Öffnung sitzt depth
     * Meter tief mit Laibung ringsum, darin der Ausschnitt der Kachel (Rahmen, Glas, Tür). Nah kommen Rahmen,
     * Fasche und Fensterbank als echte Bauteile davor.
     */
    const cell = (
      e: Edge,
      s0: number,
      s1: number,
      h0: number,
      h1: number,
      t: AtlasTile,
      openings: readonly Opening[],
      cs: CellStyle | null,
    ) => {
      const p0 = point(e, s0, 0);
      const p1 = point(e, s1, 0);
      const o = openings[0];
      // Der Wurf für Kleinteile fällt auf jeder Stufe gleich, damit die Würfelfolge der Häuser gleich bleibt.
      const small = cs && o && o.kind === 'window' && cs.street ? cs.rng() : 1;
      if (!o || !cs || level >= 2) {
        if (cs?.tint && level === 2) b.setTint(cs.tint[0], cs.tint[1], cs.tint[2], cs.tint[3]);
        b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, level >= 3 && cs && o ? flatWall : t);
        b.setTint();
        return;
      }
      const L = s1 - s0;
      const H = h1 - h0;
      const sx = L / t.w;
      const sy = H / t.h;
      const a = o.x * sx;
      const c = (o.x + o.w) * sx;
      const top = h1 - o.y * sy;
      const bottom = h1 - (o.y + o.h) * sy;
      const piece = (from: number, to: number, lo: number, hi: number) => {
        if (to - from < 1e-4 || hi - lo < 1e-4) return;
        const q0 = point(e, s0 + from, 0);
        const q1 = point(e, s0 + to, 0);
        b.wall(q0[0], q0[1], q1[0], q1[1], lo, hi, t, from / L, to / L, (lo - h0) / H, (hi - h0) / H);
      };
      piece(0, a, h0, h1);
      piece(c, L, h0, h1);
      piece(a, c, top, h1);
      piece(a, c, h0, bottom);
      const d = o.depth;
      const sl = s0 + a;
      const sr = s0 + c;
      // Laibung: links, rechts, oben, unten (Normalen zur Öffnung hin).
      b.flatQuad(
        point(e, sl, bottom, 0),
        point(e, sl, bottom, -d),
        point(e, sl, top, -d),
        point(e, sl, top, 0),
        cs.reveal,
        0xc8c8c8,
      );
      b.flatQuad(
        point(e, sr, bottom, -d),
        point(e, sr, bottom, 0),
        point(e, sr, top, 0),
        point(e, sr, top, -d),
        cs.reveal,
        0xc8c8c8,
      );
      b.flatQuad(
        point(e, sl, top, -d),
        point(e, sr, top, -d),
        point(e, sr, top, 0),
        point(e, sl, top, 0),
        cs.reveal,
        0x909090,
      );
      if (o.kind !== 'door' && o.kind !== 'gate' && bottom > h0 + 0.001) {
        b.flatQuad(
          point(e, sl, bottom, 0),
          point(e, sr, bottom, 0),
          point(e, sr, bottom, -d),
          point(e, sl, bottom, -d),
          cs.reveal,
        );
      }
      // Die Öffnung selbst, tief in der Wand, mit eigener Lichtfarbe.
      if (cs.tint) b.setTint(cs.tint[0], cs.tint[1], cs.tint[2], cs.tint[3]);
      if (!cs.hollow) {
        const q0 = point(e, sl, 0, -d);
        const q1 = point(e, sr, 0, -d);
        b.wall(q0[0], q0[1], q1[0], q1[1], bottom, top, t, a / L, c / L, (bottom - h0) / H, (top - h0) / H);
      }
      b.setTint();
      const angle = rotOf(e);
      const mid = (sl + sr) / 2;
      const at = scene(e, mid, bottom, 0);
      const rot = { rotY: angle, sx, sy };
      if (o.kind === 'door') {
        if (base) {
          const name =
            style.id === 'altbau' ? `door_altbau_${hash01(cs.seed, 1) < 0.5 ? 'a' : 'b'}` : `door_${style.id}`;
          parts.add(name, { x: at.x, y: bottom, z: at.z, rotY: angle }, { ...tints, accent: variant.door });
        }
        if (level === 0) {
          const lamp = scene(e, mid + 1.05, bottom + 2.2, 0);
          parts.add('wall_lamp', { x: lamp.x, y: lamp.y, z: lamp.z, rotY: angle });
          const bell = scene(e, mid - 0.95, bottom + 1.15, 0);
          parts.add('bell_plate', { x: bell.x, y: bell.y, z: bell.z, rotY: angle });
        }
        return;
      }
      if (o.kind === 'gate') {
        if (base)
          parts.add('gate_wood', { x: at.x, y: bottom, z: at.z, rotY: angle }, { ...tints, accent: variant.door });
        return;
      }
      if (o.kind === 'shop') return;
      if (o.kind !== 'window') return;
      // Fenster: nah mit Rahmen, Flügeln und Fasche aus Blender, mittel mit einfacher Bank und Verdachung.
      if (level === 0) {
        const v = hash01(cs.seed, 2) < 0.5 ? 'a' : 'b';
        parts.add(`win_${cs.window}_${v}`, { x: at.x, y: bottom, z: at.z, ...rot }, tints);
        const sur = cs.style === 'altbau' ? `sur_altbau_${'abc'[surround]}` : `sur_${cs.style}`;
        parts.add(`${sur}_${cs.ground ? 'gr' : 'up'}`, { x: at.x, y: bottom, z: at.z, ...rot }, tints);
        const style0 = cs.style;
        const shutterRoll = hash01(cs.seed, 3);
        const shutterName = cs.ground ? 'shutters_ground' : `shutters_${style0}`;
        if (shutterRoll < 0.06 && (style0 === 'altbau' || style0 === 'klinker' || cs.ground)) {
          parts.add(shutterName, { x: at.x, y: bottom, z: at.z, ...rot }, tints);
        } else if (style0 !== 'altbau' && !cs.ground && hash01(cs.seed, 4) < 0.16) {
          const box = scene(e, mid, top, 0);
          parts.add(`rollbox_${style0}`, { x: box.x, y: top, z: box.z, ...rot }, tints);
        } else if (!cs.ground && cs.floorNo >= 1 && hash01(cs.seed, 5) < 0.14 && style0 !== 'modern') {
          parts.add(`french_up_${style0 === 'klinker' ? 'altbau' : style0}`, { x: at.x, y: bottom, z: at.z, ...rot });
        }
      } else {
        if (cs.sill) {
          // Fensterbank: ragt etwas vor und reicht bis an den Rahmen.
          const out = 0.07;
          const sillAt = point(e, mid, 0, (out - d) / 2);
          b.box(sillAt[0], sillAt[1], bottom - 0.055, c - a + 0.14, d + out, 0.055, angle, cs.sill);
        }
        if (cs.hood) {
          const hoodAt = point(e, mid, 0, 0.07);
          b.box(hoodAt[0], hoodAt[1], top + 0.16, c - a + 0.5, 0.14, 0.1, angle, cs.hood);
          const cap = point(e, mid, 0, 0.08);
          b.box(cap[0], cap[1], top + 0.26, c - a + 0.58, 0.16, 0.05, angle, cs.hood);
        }
        return;
      }
      if (!cs.street || level !== 0) return;
      const roll = small;
      if ((cs.style === 'altbau' || cs.style === 'fifties') && roll < 0.07) {
        // Blumenkasten mit Pflanzen.
        parts.add(
          'flowerbox',
          { x: at.x, y: bottom + 0.02, z: at.z, rotY: angle, sx: Math.max(1, (c - a) / 1.0) },
          { wood: roll < 0.035 ? 0x8a4a2a : 0x3a3c40 },
        );
      } else if (cs.style !== 'altbau' && roll < 0.09) {
        // Klimagerät unter dem Fenster.
        const ac = scene(e, sr + 0.15, bottom - 0.3, 0);
        parts.add('ac_wall', { x: ac.x, y: ac.y, z: ac.z, rotY: angle });
      } else if (roll < 0.12) {
        // Satellitenschüssel am Fenster.
        const dish = scene(e, sr + 0.35, top - 0.3, 0);
        parts.add(
          'dish',
          { x: dish.x, y: dish.y, z: dish.z, rotY: angle },
          { accent: roll < 0.1 ? 0xe4e4de : 0xb8b8b2 },
        );
      }
    };

    /** Legt ein senkrechtes Band aus Kacheln entlang einer Kante. */
    const band = (
      e: Edge,
      h0: number,
      h1: number,
      bay: number,
      filler: AtlasTile,
      pick: (i: number, n: number) => { tile: AtlasTile; openings: readonly Opening[]; cs: CellStyle | null },
    ): { n: number; w: number; pad: number } => {
      const lay = layout(e.len, bay);
      const share = Math.min(1, lay.pad / filler.w);
      if (lay.pad > 0.02) {
        const p0 = point(e, 0, 0);
        const p1 = point(e, lay.pad, 0);
        b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, filler, 0, share);
        const q0 = point(e, e.len - lay.pad, 0);
        const q1 = point(e, e.len, 0);
        b.wall(q0[0], q0[1], q1[0], q1[1], h0, h1, filler, 1 - share, 1);
      }
      for (let i = 0; i < lay.n; i++) {
        const choice = pick(i, lay.n);
        cell(e, lay.pad + i * lay.w, lay.pad + (i + 1) * lay.w, h0, h1, choice.tile, choice.openings, choice.cs);
      }
      return lay;
    };

    // ------------------------------------------------------------------------------------------ Wände
    let gateUsed = false;
    let pipeUsed = false;
    plan.rings.forEach((ringInfo) => {
      ringInfo.edges.forEach((e, edgeNo) => {
        if (e.len < 0.05) return;
        // Sockel bis zur Fahrbahn (falls das Haus nicht auf einem Gehweg steht).
        if (!e.party) b.flatQuad(point(e, 0, 0), point(e, e.len, 0), point(e, e.len, CURB), point(e, 0, CURB), stone);

        if (e.party) {
          // Brandwand: nur das Stück über dem Nachbarn.
          const from = Math.max(CURB, e.neighborEave);
          if (from < plan.eave - 0.2) firewallBand(e, from, plan.eave);
          return;
        }

        if (level >= 3) {
          b.flatQuad(
            point(e, 0, CURB),
            point(e, e.len, CURB),
            point(e, e.len, plan.eave),
            point(e, 0, plan.eave),
            flatWall,
          );
          return;
        }

        if (plan.shed) {
          // Nebengebäude: glatte Wand, an der Straße ein Tor.
          const share = Math.min(1, (plan.eave - CURB) / GROUND_HEIGHT);
          const gwall = tile('gwall');
          const ggate = tile('ggate');
          const cut = layout(e.len, GROUND_BAY);
          const fill = Math.min(1, cut.pad / GROUND_BAY);
          if (cut.pad > 0.02) {
            const p1 = point(e, cut.pad, 0);
            const q0 = point(e, e.len - cut.pad, 0);
            b.wall(e.ax, e.ay, p1[0], p1[1], CURB, plan.eave, gwall, 0, fill, 0, share);
            b.wall(q0[0], q0[1], e.bx, e.by, CURB, plan.eave, gwall, 1 - fill, 1, 0, share);
          }
          for (let i = 0; i < cut.n; i++) {
            const p0 = point(e, cut.pad + i * cut.w, 0);
            const p1 = point(e, cut.pad + (i + 1) * cut.w, 0);
            const gate = e.road !== null && plan.eave - CURB >= 2.75 && rng() < 0.6;
            b.wall(p0[0], p0[1], p1[0], p1[1], CURB, plan.eave, gate ? ggate : gwall, 0, 1, 0, share);
          }
          return;
        }

        const street = e.road !== null;
        const cellStyle = (
          tint: CellStyle['tint'],
          seed: number,
          floorNo: number,
          ground: boolean,
          window: string,
        ): CellStyle => ({
          reveal,
          sill: sillTile,
          hood: style.id === 'altbau' ? flatTrim : null,
          style: style.id,
          street,
          rng: detailRng,
          tint,
          seed,
          floorNo,
          ground,
          window,
        });

        // ---------------------------------------------------------------------------------- Erdgeschoss
        const fields = layout(e.len, GROUND_BAY);
        const kinds: string[] = [];
        let shop: ShopDef | null = null;
        let shopStart = 0;
        const forced = options.shops?.[plan.index];
        const shopKey = `${plan.index}:${e.slot}`;
        if (e.road && fields.n >= 2 && (forced ? e === doorEdge : rng() < (SHOP_CHANCE[e.road.class] ?? 0))) {
          shop = pickShop(rng, fields.n, forced, shopKey, record);
          if (shop && shop.bays > fields.n) shop = null;
          if (shop) {
            if (record) shopUse.set(shop.id, (shopUse.get(shop.id) ?? 0) + 1);
            shopStart = Math.floor(rng() * (fields.n - shop.bays + 1));
          }
        }
        // Läden mit Innenraum (Auftrag „Läden von innen“): In den nahen Stufen bleibt die Front offen.
        const interior = shop ? interiorOf(plan, e, shop, fields, shopStart) : null;
        const hollow = interior !== null && level <= 1;
        for (let i = 0; i < fields.n; i++) {
          if (shop && i >= shopStart && i < shopStart + shop.bays) kinds.push('shop');
          else if (!e.road) kinds.push(rng() < 0.3 ? 'gwall' : 'gwin');
          else kinds.push(rng() < 0.1 ? 'gwall' : 'gwin');
        }
        if (e === doorEdge) {
          // Tür neben den Laden oder an eine zufällige freie Stelle.
          const free = kinds.map((kind, i) => (kind === 'shop' ? -1 : i)).filter((i) => i >= 0);
          if (free.length > 0) {
            const beside = free.find((i) => kinds[i - 1] === 'shop' || kinds[i + 1] === 'shop');
            kinds[beside ?? free[Math.floor(rng() * free.length)]] = 'gdoor';
          }
        }
        if (e.road && !gateUsed && fields.n >= 4 && rng() < 0.22) {
          const free = kinds.map((kind, i) => (kind === 'gwin' ? i : -1)).filter((i) => i >= 0);
          if (free.length > 0) {
            kinds[free[Math.floor(rng() * free.length)]] = 'ggate';
            gateUsed = true;
          }
        }
        const groundTop = CURB + GROUND_HEIGHT;
        const gwall = tile('gwall');
        const share = Math.min(1, fields.pad / GROUND_BAY);
        if (fields.pad > 0.02) {
          const p1 = point(e, fields.pad, 0);
          const q0 = point(e, e.len - fields.pad, 0);
          b.wall(e.ax, e.ay, p1[0], p1[1], CURB, groundTop, gwall, 0, share);
          b.wall(q0[0], q0[1], e.bx, e.by, CURB, groundTop, gwall, 1 - share, 1);
        }
        for (let i = 0; i < fields.n; i++) {
          const f0 = fields.pad + i * fields.w;
          const f1 = fields.pad + (i + 1) * fields.w;
          const seed = plan.index * 7919 + e.slot * 131 + i;
          if (kinds[i] === 'shop' && shop) {
            const door = i === shopStart + Math.floor(shop.bays / 2);
            cell(
              e,
              f0,
              f1,
              CURB,
              CURB + SHOP_HEIGHT,
              atlas.tile(shopTile(shop.id, door ? 'door' : 'glass')),
              [hollow && door ? SHOP_DOOR_OPENING : SHOP_OPENING],
              {
                ...cellStyle(null, seed, 0, true, 'ground'),
                sill: null,
                hood: null,
                reveal: atlas.tile('flat:dark'),
                hollow,
              },
            );
            if (base && !interior) {
              const sf = scene(e, (f0 + f1) / 2, CURB + SHOP_HEIGHT - 0.125 - SHOP_OPENING.h, 0);
              const alu = hash01(plan.index, 13) < 0.5;
              parts.add(
                alu ? 'shopfront_alu' : 'shopfront_wood',
                { x: sf.x, y: sf.y - 0.12, z: sf.z, rotY: rotOf(e) },
                {
                  accent: shop.bg,
                  wood: variant.frame,
                },
              );
            }
          } else {
            const kind = kinds[i];
            cell(
              e,
              f0,
              f1,
              CURB,
              groundTop,
              tile(kind),
              openingsFor(style.id, kind),
              cellStyle(null, seed, 0, true, 'ground'),
            );
            if (kind === 'gdoor' && record) {
              const at = point(e, (f0 + f1) / 2, 0, 0.6);
              doors.push({ x: at[0], y: at[1], nx: e.nx, ny: e.ny, building: plan.index });
            }
            // Kellerfenster mit Gitter im Sockel unter manchen Erdgeschossfenstern.
            if (level === 0 && kind === 'gwin' && street && hash01(seed, 8) < 0.18) {
              const g = scene(e, (f0 + f1) / 2, CURB, 0);
              parts.add('cellar_grate', { x: g.x, y: CURB, z: g.z, rotY: rotOf(e) });
            }
          }
        }
        if (shop) {
          const s0 = fields.pad + shopStart * fields.w;
          const s1 = s0 + shop.bays * fields.w;
          const p0 = point(e, s0, 0);
          const p1 = point(e, s1, 0);
          addSign(e, s0, s1, shop);
          if (record) {
            shops.push({ shop, ax: p0[0], ay: p0[1], bx: p1[0], by: p1[1], nx: e.nx, ny: e.ny, building: plan.index });
          }
          addShopExtras(e, s0, s1, shop, rng);
        }
        // Gesims über dem Erdgeschoss.
        if (base) {
          if (style.id === 'altbau') sweep('cornice_floor', e, 0, e.len, groundTop - 0.2);
          else if (style.id === 'klinker') sweep('string_course', e, 0, e.len, groundTop - 0.12);
          else if (style.id !== 'modern') sweep('cornice_fifties', e, 0, e.len, groundTop - 0.3);
        } else if (style.id === 'altbau') ledge(e, 0, e.len, groundTop - 0.24, groundTop, 0.13, flatTrim);
        else if (style.id !== 'modern') ledge(e, 0, e.len, groundTop - 0.12, groundTop, 0.05, flatTrim);
        // Sockel aus Beton an Wandstücken ohne Tür und Laden.
        if (base && style.id !== 'modern') {
          for (let i = 0; i < fields.n; i++) {
            if (kinds[i] === 'gwin' || kinds[i] === 'gwall') {
              sweep('plinth', e, fields.pad + i * fields.w, fields.pad + (i + 1) * fields.w, CURB, 0xc8c4bc);
            }
          }
        }

        // ------------------------------------------------------------------------------ Obergeschosse
        const wallTile = tile('wall');
        let bays = { n: 0, w: style.bay, pad: 0 };
        for (let floor = 0; floor < plan.upper; floor++) {
          const h0 = groundTop + floor * plan.floor;
          bays = band(e, h0, h0 + plan.floor, style.bay, wallTile, (cellNo) => {
            const roll = rng();
            // Zum Hof hin brennt seltener Licht.
            const lit = e.road ? 0.24 : 0.14;
            const kind =
              roll < lit
                ? 'lit'
                : roll < lit + 0.07
                  ? 'tv'
                  : roll < lit + 0.2
                    ? 'blind'
                    : roll < lit + 0.3
                      ? 'half'
                      : 'win';
            const curtain = kind === 'win' && detailRng() < 0.4 ? 'winc' : kind;
            let tint: CellStyle['tint'] = null;
            if (curtain === 'lit' || curtain === 'half') {
              const t = ROOM_TINTS[Math.floor(detailRng() * ROOM_TINTS.length)];
              tint = [t[0], t[1], t[2], 0];
            } else if (curtain === 'tv') tint = [0.9, 0.96, 1.1, 0.05 + detailRng() * 0.95];
            const seed = plan.index * 7919 + e.slot * 131 + (floor + 1) * 17 + cellNo * 1013;
            return {
              tile: tile(curtain),
              openings: openingsFor(style.id, curtain),
              cs: cellStyle(tint, seed, floor + 1, false, style.id),
            };
          });
          // Stockwerksgesims beim Altbau.
          if (style.id === 'altbau' && floor > 0) {
            if (base) sweep('cornice_floor', e, 0, e.len, h0 - 0.2);
            else ledge(e, 0, e.len, h0 - 0.18, h0, 0.07, flatTrim);
          }
        }
        if (plan.balconies && e.road && bays.n >= 2) {
          // Balkone: eine Spalte je Haus, ab dem ersten Obergeschoss.
          const column = Math.floor(rng() * bays.n);
          const angle = rotOf(e);
          for (let floor = 0; floor < plan.upper; floor++) {
            const h = groundTop + floor * plan.floor;
            const midS = bays.pad + (column + 0.5) * bays.w;
            if (base) {
              const at = scene(e, midS, h, 0);
              const width = bays.w <= 2.6 ? '20' : bays.w <= 3.3 ? '26' : '32';
              parts.add(`balcony_slab_${width}`, { x: at.x, y: h - 0.1, z: at.z, rotY: angle }, tints);
              continue;
            }
            const mid = point(e, midS, 0, 0.6);
            b.box(mid[0], mid[1], h - 0.1, bays.w - 0.4, 1.2, 0.18, angle, flatTrim);
            const front = point(e, midS, 0, 1.17);
            b.box(front[0], front[1], h + 0.08, bays.w - 0.4, 0.05, 0.95, angle, metal);
            for (const side of [-1, 1]) {
              const sp = point(e, midS + side * (bays.w / 2 - 0.22), 0, 0.6);
              b.box(sp[0], sp[1], h + 0.08, 0.05, 1.15, 0.95, angle, metal);
            }
          }
        } else if (base && style.id === 'altbau' && e.road && bays.n >= 3 && hash01(plan.index, 21, e.slot) < 0.4) {
          // Altbau: ein Balkon aus Gusseisen im ersten Obergeschoss, oder ein Erker über zwei Geschosse.
          const column = Math.floor(hash01(plan.index, 22) * bays.n);
          const midS = bays.pad + (column + 0.5) * bays.w;
          const at = scene(e, midS, groundTop, 0);
          if (plan.upper >= 3 && hash01(plan.index, 23) < 0.35) {
            parts.add('erker_altbau', { x: at.x, y: groundTop + 0.45, z: at.z, rotY: rotOf(e) }, tints);
          } else {
            const width = bays.w <= 2.6 ? '20' : '26';
            parts.add(
              `balcony_iron_${width}`,
              { x: at.x, y: groundTop + plan.floor + 0.55 - 0.55, z: at.z, rotY: rotOf(e) },
              tints,
            );
          }
        }
        // Traufgesims und Quader an den Ecken.
        if (style.id === 'altbau' || style.id === 'fifties') {
          if (base) sweep(style.id === 'altbau' ? 'cornice_altbau' : 'cornice_fifties', e, 0, e.len, plan.eave - 0.4);
          else {
            const out = style.id === 'altbau' ? 0.32 : 0.2;
            ledge(e, 0, e.len, plan.eave - 0.26, plan.eave + 0.06, out, flatTrim);
          }
        } else if (style.id === 'klinker' && base) sweep('string_course', e, 0, e.len, plan.eave - 0.12);
        if (level === 0 && style.id === 'altbau' && e.miter1 > 0.9 && e.miter1 < 1.12) {
          // Eckquader an einer rechtwinkligen Ecke: abwechselnd lange und kurze Seite.
          const next = ringInfo.edges[(edgeNo + 1) % ringInfo.edges.length];
          if (!next.party && next.len > 1 && next.road) {
            let k = 0;
            const corner = scene(e, e.len, 0, 0);
            for (let h = groundTop + 0.2; h + 0.4 < plan.eave - 0.45; h += 0.36, k++) {
              parts.add(k % 2 === 0 ? 'quoin_a' : 'quoin_b', { x: corner.x, y: h, z: corner.z, rotY: rotOf(e) }, tints);
            }
          }
        }
        if (base && (plan.roof === 'mansard' || (plan.roof === 'pitched' && !plan.geo))) {
          // Dachrinne an der Traufe.
          const a = scene(e, 0, plan.eave + 0.04, style.id === 'altbau' ? 0.34 : 0.22);
          const c = scene(e, e.len, plan.eave + 0.04, style.id === 'altbau' ? 0.34 : 0.22);
          parts.sweep('gutter', [a.x, a.y, a.z], [c.x, c.y, c.z], { tint: ZINC, miter0: e.miter0, miter1: e.miter1 });
        }
        if (street && !pipeUsed && e.len > 5) {
          // Fallrohr an einem Ende der Straßenseite.
          pipeUsed = true;
          const s = hash01(plan.index, 41) < 0.5 ? 0.22 : e.len - 0.22;
          const height = plan.eave - CURB - 0.35;
          const at = scene(e, s, 0, 0.06);
          if (base) {
            parts.add('pipe_1m', { x: at.x, y: CURB + 0.2, z: at.z, rotY: rotOf(e), sy: height - 0.1 });
            parts.add('pipe_knee', { x: at.x, y: CURB, z: at.z, rotY: rotOf(e) });
            const head = scene(e, s, plan.eave + 0.05, 0.1);
            parts.add('pipe_head', { x: head.x, y: head.y, z: head.z, rotY: rotOf(e) });
          } else if (level === 0) {
            for (let y = CURB + 1.4; y < plan.eave - 0.4; y += 2.2) {
              parts.add('pipe_clamp', { x: at.x, y, z: at.z, rotY: rotOf(e) });
            }
          } else if (level === 2) {
            b.box(at.x, -at.z, CURB, 0.1, 0.1, height, 0, metal);
          }
        }
      });
    });

    // ------------------------------------------------------------------------------------------ Dach
    emitRoof(plan, level, sink, rng, detailRng, flatWall, flatTrim);
  }

  /** Ladenschild als Kasten vor der Wand: vorn die Kachel, Seiten in der Farbe des Ladens. */
  function addSignOn(b: MeshBuilder, e: Edge, s0: number, s1: number, shop: ShopDef, level: Level): void {
    const out = shop.light === 'box' ? 0.14 : 0.06;
    const h0 = CURB + SHOP_HEIGHT + 0.02;
    const h1 = CURB + GROUND_HEIGHT - 0.06;
    const front = atlas.tile(shopTile(shop.id, 'sign'));
    const side = atlas.tile(`flat:shop:${shop.id}`);
    const p0 = point(e, s0 + 0.05, 0, out);
    const p1 = point(e, s1 - 0.05, 0, out);
    b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, front);
    if (level >= 3) return;
    const s0a = s0 + 0.05;
    const s1a = s1 - 0.05;
    b.flatQuad(point(e, s0a, h1, out), point(e, s1a, h1, out), point(e, s1a, h1), point(e, s0a, h1), side);
    b.flatQuad(point(e, s0a, h0), point(e, s1a, h0), point(e, s1a, h0, out), point(e, s0a, h0, out), side, 0x8a8a8a);
    b.flatQuad(point(e, s0a, h0), point(e, s0a, h0, out), point(e, s0a, h1, out), point(e, s0a, h1), side, 0xb0b0b0);
    b.flatQuad(point(e, s1a, h0, out), point(e, s1a, h0), point(e, s1a, h1), point(e, s1a, h1, out), side, 0xb0b0b0);
  }

  /** Markise und Ausleger: echte Bauteile vor der Fassade, damit die Straße Tiefe bekommt. */
  function addShopExtrasOn(
    sink: Sink,
    level: Level,
    e: Edge,
    s0: number,
    s1: number,
    shop: ShopDef,
    rng: () => number,
  ): void {
    const { b, p: parts } = sink;
    // Die Würfe fallen auf jeder Stufe gleich.
    const awning =
      (shop.interior === 'food' || shop.interior === 'pub' || shop.id === 'cafe' || shop.id === 'eis') && rng() < 0.6;
    if (awning && level <= 2) {
      const cloth = atlas.tile(`awning:${shop.id}`);
      const h0 = CURB + SHOP_HEIGHT - 0.02;
      const h1 = h0 - 0.55;
      const out = 1.5;
      // Stoffbahnen von einem Meter, damit die Streifen gleich breit bleiben.
      for (let s = s0 + 0.1; s < s1 - 0.11; s += 1) {
        const sEnd = Math.min(s1 - 0.1, s + 1);
        const share = sEnd - s;
        const a0 = point(e, s, h0, 0.02);
        const b0 = point(e, sEnd, h0, 0.02);
        const a1 = point(e, s, h1, out);
        const b1 = point(e, sEnd, h1, out);
        b.quad(a1, b1, b0, a0, cloth, 0, share);
        b.quad(b1, a1, a0, b0, cloth, 0, share, 0x909090);
        const a2 = point(e, s, h1 - 0.24, out);
        const b2 = point(e, sEnd, h1 - 0.24, out);
        b.quad(a2, b2, b1, a1, cloth, 0, share);
        b.quad(b2, a2, a1, b1, cloth, 0, share, 0x909090);
      }
      if (level === 0) {
        for (const s of [s0 + 0.1, s1 - 0.1]) {
          const at = scene(e, s, h0, 0);
          parts.add('awning_arm', { x: at.x, y: h0, z: at.z, rotY: Math.atan2(e.ty, e.tx) });
        }
      }
    }
    if (shop.night && shop.interior !== 'plain') {
      // Ausleger: leuchtender Kasten quer zur Fassade, am Ende des Ladens.
      const mid = point(e, s1 - 0.3, 0, 0.5);
      if (level <= 2) {
        b.box(
          mid[0],
          mid[1],
          CURB + SHOP_HEIGHT + 0.1,
          0.12,
          0.8,
          0.55,
          Math.atan2(e.ty, e.tx),
          atlas.tile(`glow:shop:${shop.id}`),
        );
      }
      if (level === 1) {
        const at = scene(e, s1 - 0.3, CURB + SHOP_HEIGHT + 0.25, 0);
        parts.add('sign_bracket', { x: at.x, y: at.y, z: at.z, rotY: Math.atan2(e.ty, e.tx) + Math.PI / 2 });
      }
    }
  }

  /** Ein Dach: Sattel oder Walm mit Überstand, Mansarde mit Gauben, flaches Dach mit Rand, Schornsteine und Aufbauten. */
  function emitRoof(
    plan: Plan,
    level: Level,
    sink: Sink,
    rng: () => number,
    detailRng: () => number,
    flatWall: AtlasTile,
    flatTrim: AtlasTile,
  ): void {
    const { b, r: roofBuilder, p: parts } = sink;
    const { building, style } = plan;
    const near = level <= 1;
    const base = level === 1;
    const tile = (kind: string) => atlas.tile(tileId(style.id, plan.variant.id, kind));
    const outer = plan.rings[0];
    if (plan.roof === 'none') {
      roofBuilder.flat({ ring: building.ring, holes: building.holes }, plan.top);
      return;
    }
    const seedBase = plan.index * 977;

    // ---------------------------------------------------------------------------------- Sattel- und Walmdach
    if (plan.geo) {
      const geo = plan.geo;
      const roofTile = atlas.tile(plan.roofTile);
      /** Dachfläche aus Bahnen: 2 m breit und 3 m lang je Kachel, damit die Ziegel ihre Größe behalten. */
      const patch = (p: [Pt, Pt, Pt, Pt]) => {
        const lenU = Math.hypot(p[1][0] - p[0][0], p[1][1] - p[0][1]);
        const lenV = Math.hypot(p[3][0] - p[0][0], p[3][1] - p[0][1], p[3][2] - p[0][2]);
        const nu = Math.max(1, Math.round(lenU / ROOF_TILE_WIDTH));
        const nv = Math.max(1, Math.round(lenV / ROOF_TILE_HEIGHT));
        const lerp = (a: Pt, c: Pt, f: number): Pt => [
          a[0] + (c[0] - a[0]) * f,
          a[1] + (c[1] - a[1]) * f,
          a[2] + (c[2] - a[2]) * f,
        ];
        for (let j = 0; j < nv; j++) {
          for (let i = 0; i < nu; i++) {
            const at = (iu: number, jv: number): Pt =>
              lerp(lerp(p[0], p[1], iu / nu), lerp(p[3], p[2], iu / nu), jv / nv);
            const q0 = at(i, j);
            const q1 = at(i + 1, j);
            const q2 = at(i + 1, j + 1);
            const q3 = at(i, j + 1);
            if (
              Math.hypot(q2[0] - q3[0], q2[1] - q3[1], q2[2] - q3[2]) < 0.02 &&
              Math.hypot(q1[0] - q0[0], q1[1] - q0[1]) < 0.02
            )
              continue;
            b.quad(q0, q1, q2, q3, roofTile);
          }
        }
      };
      for (const plane of geo.planes) patch(plane.p);
      for (const g of geo.gables) {
        // Giebel: nur zeigen, wenn dort kein höheres Nachbarhaus steht.
        const mx = (g[0][0] + g[1][0]) / 2;
        const my = (g[0][1] + g[1][1]) / 2;
        const out = plan.rect ? (mx - plan.rect.cx) * plan.rect.ux + (my - plan.rect.cy) * plan.rect.uy : 0;
        const sign = out >= 0 ? 1 : -1;
        const other = plan.rect
          ? index.find(mx + plan.rect.ux * sign * 0.8, my + plan.rect.uy * sign * 0.8, plan.index)
          : -1;
        const otherEave = other >= 0 ? (plans[other]?.eave ?? 0) : 0;
        if (other >= 0 && otherEave >= plan.top - 0.2) continue;
        b.flatQuad(g[0], g[1], g[2], g[2], flatWall);
      }
      const rect = plan.rect;
      if (base) {
        // First mit Firstziegeln, Ortgang mit Windbrett, Traufe mit Rinne und Windbrett.
        parts.sweep('ridge', sceneOf(geo.ridge.a), sceneOf(geo.ridge.b), { tint: plan.roofColor });
        for (const v of geo.verges) {
          parts.sweep('verge', sceneOf(v.a), sceneOf(v.b), { tint: 0xe8e4da, out: 0, lift: -0.17 });
        }
        for (const e of geo.eaves) {
          const ea = sceneOf(e.a);
          const eb = sceneOf(e.b);
          parts.sweep('fascia', ea, eb, { tint: 0xe8e4da, lift: -0.17 });
          parts.sweep('gutter', [ea[0], ea[1] + 0.01, ea[2]], [eb[0], eb[1] + 0.01, eb[2]], { tint: ZINC, out: 0.01 });
        }
        // Schornsteine auf dem First.
        const chimneys = hash01(seedBase, 53) < 0.25 ? 0 : hash01(seedBase, 54) < 0.65 ? 1 : 2;
        for (let k = 0; k < chimneys && rect; k++) {
          const f = 0.18 + hash01(seedBase, 55, k) * 0.64;
          const ra = geo.ridge.a;
          const rb = geo.ridge.b;
          const x = ra[0] + (rb[0] - ra[0]) * f;
          const y = ra[1] + (rb[1] - ra[1]) * f;
          const name = `chimney_${'abc'[Math.floor(hash01(seedBase, 56, k) * 3)]}`;
          parts.add(name, { x, y: plan.top - 0.15, z: -y, rotY: Math.atan2(rect.uy, rect.ux) }, plan.tint);
        }
      }
      if (level === 0 && rect) {
        // Giebelgauben und Dachfenster auf den langen Seiten.
        const angle = Math.atan((plan.top - plan.eave) / rect.hs);
        const ridgeLen = Math.hypot(geo.ridge.b[0] - geo.ridge.a[0], geo.ridge.b[1] - geo.ridge.a[1]);
        for (const side of [1, -1] as const) {
          const facesStreet = outer.edges.some(
            (e) => !e.party && e.road && e.nx * rect.vx * side + e.ny * rect.vy * side > 0.8,
          );
          const count = facesStreet ? Math.floor(hash01(seedBase, 51, side) * 2.6) : 0;
          const rot = Math.atan2(rect.uy * side, rect.ux * side);
          for (let k = 0; k < count && ridgeLen > 4; k++) {
            const along = ((k + 1) / (count + 1) - 0.5) * (ridgeLen - 1.2);
            const v = rect.hs * 0.42;
            const x = rect.cx + rect.ux * along + rect.vx * v * side;
            const y = rect.cy + rect.uy * along + rect.vy * v * side;
            const h = plan.top - (v / rect.hs) * (plan.top - plan.eave);
            parts.add('dormer_roof', { x, y: h - 0.02, z: -y, rotY: rot }, { ...plan.tint, tile: plan.roofColor });
          }
          if (!facesStreet && ridgeLen > 3 && hash01(seedBase, 52, side) < 0.6) {
            const v = rect.hs * 0.5;
            const x = rect.cx + rect.vx * v * side;
            const y = rect.cy + rect.vy * v * side;
            const h = plan.top - (v / rect.hs) * (plan.top - plan.eave);
            parts.add('skylight', { x, y: h, z: -y, rotY: rot, tilt: -(Math.PI / 2 - angle) }, {});
          }
        }
      }
      // Traufunterseite: sonst sähe man von der Straße durch den Dachüberstand ins Leere.
      if (near) soffit(plan, geo, b, flatTrim);
      return;
    }

    // ---------------------------------------------------------------------------------- Mansarde, abgestumpftes Dach
    let topRing: Ring | null = null;
    if (plan.roof === 'mansard' || plan.roof === 'pitched') {
      const inset = plan.roof === 'mansard' ? MANSARD_INSET : PITCH_INSET;
      topRing = insetRing(
        building.ring,
        outer.edges.map((e) => (e.party ? 0 : inset)),
      );
    }
    if (topRing) {
      const roofTile = plan.roof === 'mansard' ? null : atlas.tile(plan.roofTile);
      const slate = atlas.tile('flat:slate');
      outer.edges.forEach((e, i) => {
        if (e.len < 0.05) return;
        const j = (i + 1) % outer.edges.length;
        const ta: [number, number, number] = [topRing[i * 2], topRing[i * 2 + 1], plan.top];
        const tb: [number, number, number] = [topRing[j * 2], topRing[j * 2 + 1], plan.top];
        if (e.party) {
          // Giebel an der Brandwand: nur sichtbar, wenn der Nachbar niedriger ist.
          if (e.neighborEave < plan.top - 0.2)
            b.flatQuad(point(e, 0, plan.eave), point(e, e.len, plan.eave), tb, ta, flatWall);
          return;
        }
        const bay = roofTile ? ROOF_TILE_WIDTH : style.bay;
        const cut = layout(e.len, bay);
        const lerp = (s: number, top: boolean): [number, number, number] => {
          const f = s / e.len;
          return top ? [ta[0] + (tb[0] - ta[0]) * f, ta[1] + (tb[1] - ta[1]) * f, plan.top] : point(e, s, plan.eave);
        };
        if (level >= 3 && plan.roof === 'mansard') {
          b.flatQuad(lerp(0, false), lerp(e.len, false), lerp(e.len, true), lerp(0, true), slate);
          return;
        }
        const piece = (s0: number, s1: number, t: AtlasTile, us0 = 0, us1 = 1) =>
          b.quad(lerp(s0, false), lerp(s1, false), lerp(s1, true), lerp(s0, true), t, us0, us1);
        if (roofTile) {
          // Ziegeldach: Bahnen in Kachelbreite, der Rest als angeschnittene Bahn.
          for (let s = 0; s < e.len - 0.01; s += ROOF_TILE_WIDTH) {
            const s1 = Math.min(e.len, s + ROOF_TILE_WIDTH);
            piece(s, s1, roofTile, 0, (s1 - s) / ROOF_TILE_WIDTH);
          }
          return;
        }
        if (cut.pad > 0.02) {
          b.flatQuad(lerp(0, false), lerp(cut.pad, false), lerp(cut.pad, true), lerp(0, true), slate);
          b.flatQuad(
            lerp(e.len - cut.pad, false),
            lerp(e.len, false),
            lerp(e.len, true),
            lerp(e.len - cut.pad, true),
            slate,
          );
        }
        for (let k = 0; k < cut.n; k++) {
          const lit = rng() < 0.16;
          if (lit) {
            const t = ROOM_TINTS[Math.floor(detailRng() * ROOM_TINTS.length)];
            b.setTint(t[0], t[1], t[2], 0);
          }
          piece(cut.pad + k * cut.w, cut.pad + (k + 1) * cut.w, tile(lit ? 'toplit' : 'top'));
          b.setTint();
          if (level === 0 && e.road) {
            // Stuck-Gaube aus Blender über der gemalten: liegt auf der Mansardfläche.
            const sMid = cut.pad + (k + 0.5) * cut.w;
            const f = 0.282;
            const base = lerp(sMid, false);
            const top = lerp(sMid, true);
            const x = base[0] + (top[0] - base[0]) * f;
            const y = base[1] + (top[1] - base[1]) * f;
            const h = plan.eave + (plan.top - plan.eave) * f;
            parts.add(
              'dormer_altbau',
              { x, y: h, z: -y, rotY: Math.atan2(e.ty, e.tx), tilt: -Math.atan(MANSARD_INSET / style.topHeight) },
              plan.tint,
            );
          }
        }
      });
      // Löcher (Höfe) laufen senkrecht hoch.
      for (const { edges, hole } of plan.rings) {
        if (!hole) continue;
        for (const e of edges) {
          if (e.len < 0.05 || e.party) continue;
          b.flatQuad(
            point(e, 0, plan.eave),
            point(e, e.len, plan.eave),
            point(e, e.len, plan.top),
            point(e, 0, plan.top),
            flatWall,
          );
        }
      }
      roofBuilder.flat({ ring: topRing, holes: building.holes }, plan.top);
      if (base) addChimneys(sink, topRing, plan, seedBase);
      return;
    }
    // Flaches Dach mit Rand (Neubau) oder ein Haus, das für ein geneigtes Dach zu schmal ist.
    const rimTile = style.top === 'rim' ? tile('top') : null;
    for (const { edges } of plan.rings) {
      for (const e of edges) {
        if (e.len < 0.05) continue;
        if (e.party) {
          if (e.neighborEave < plan.top - 0.2) {
            b.flatQuad(
              point(e, 0, plan.eave),
              point(e, e.len, plan.eave),
              point(e, e.len, plan.top),
              point(e, 0, plan.top),
              flatWall,
            );
          }
          continue;
        }
        if (level >= 3) {
          b.flatQuad(
            point(e, 0, plan.eave),
            point(e, e.len, plan.eave),
            point(e, e.len, plan.top),
            point(e, 0, plan.top),
            flatWall,
          );
          continue;
        }
        if (rimTile && Math.abs(plan.top - plan.eave - RIM) < 0.01) {
          const lay = layout(e.len, style.bay);
          const share = Math.min(1, lay.pad / rimTile.w);
          if (lay.pad > 0.02) {
            const p1 = point(e, lay.pad, 0);
            const q0 = point(e, e.len - lay.pad, 0);
            b.wall(e.ax, e.ay, p1[0], p1[1], plan.eave, plan.top, rimTile, 0, share);
            b.wall(q0[0], q0[1], e.bx, e.by, plan.eave, plan.top, rimTile, 1 - share, 1);
          }
          for (let i = 0; i < lay.n; i++) {
            const p0 = point(e, lay.pad + i * lay.w, 0);
            const p1 = point(e, lay.pad + (i + 1) * lay.w, 0);
            b.wall(p0[0], p0[1], p1[0], p1[1], plan.eave, plan.top, rimTile);
          }
          // Blechabdeckung der Attika.
          if (base) {
            const a = scene(e, 0, plan.top);
            const c = scene(e, e.len, plan.top);
            parts.sweep('parapet_cap', [a.x, a.y - 0.02, a.z], [c.x, c.y - 0.02, c.z], {
              miter0: e.miter0,
              miter1: e.miter1,
            });
          } else ledgeOn(b, e, 0, e.len, plan.top - 0.04, plan.top + 0.03, 0.04, metal);
        } else {
          b.flatQuad(
            point(e, 0, plan.eave),
            point(e, e.len, plan.eave),
            point(e, e.len, plan.top),
            point(e, 0, plan.top),
            atlas.tile('flat:slate'),
          );
        }
      }
    }
    roofBuilder.flat({ ring: building.ring, holes: building.holes }, plan.top);
    if (base) addRoofUnits(sink, building.ring, plan, seedBase);
  }

  /** Untersicht der Traufe: ohne sie sähe man von der Straße durch den Dachüberstand ins Leere. */
  function soffit(plan: Plan, geo: RoofGeometry, b: MeshBuilder, trim: AtlasTile): void {
    const rect = plan.rect;
    if (!rect) return;
    for (const e of geo.eaves.slice(0, 2)) {
      const dv = (e.a[0] - rect.cx) * rect.vx + (e.a[1] - rect.cy) * rect.vy;
      const sign = dv >= 0 ? 1 : -1;
      const back = Math.abs(dv) - rect.hs;
      if (back < 0.05) continue;
      const wa: Pt = [e.a[0] - rect.vx * sign * back, e.a[1] - rect.vy * sign * back, plan.eave - 0.12];
      const wb: Pt = [e.b[0] - rect.vx * sign * back, e.b[1] - rect.vy * sign * back, plan.eave - 0.12];
      const ea: Pt = [e.a[0], e.a[1], e.a[2] - 0.17];
      const eb: Pt = [e.b[0], e.b[1], e.b[2] - 0.17];
      b.flatQuad(ea, eb, wb, wa, trim, 0xb0b0b0);
    }
  }

  /** Schornsteine auf einem abgestumpften Dach. */
  function addChimneys(sink: Sink, ring: Ring, plan: Plan, seedBase: number): void {
    const count = hash01(seedBase, 61) < 0.3 ? 0 : hash01(seedBase, 62) < 0.6 ? 1 : 2;
    const c = ringCentroid(ring);
    const n = ringSize(ring);
    for (let i = 0; i < count; i++) {
      const k = Math.floor(hash01(seedBase, 63, i) * n);
      const t = 0.25 + hash01(seedBase, 64, i) * 0.2;
      const x = ring[k * 2] + (c.x - ring[k * 2]) * t;
      const y = ring[k * 2 + 1] + (c.y - ring[k * 2 + 1]) * t;
      if (index.find(x, y) !== plan.index) continue;
      sink.p.add(
        `chimney_${'abc'[Math.floor(hash01(seedBase, 65, i) * 3)]}`,
        { x, y: plan.top - 0.1, z: -y, rotY: hash01(seedBase, 66, i) * Math.PI },
        plan.tint,
      );
    }
  }

  /** Auf Flachdächern: Lüftungsgeräte, Rohre, eine Luke, eine Antenne. */
  function addRoofUnits(sink: Sink, ring: Ring, plan: Plan, seedBase: number): void {
    const c = ringCentroid(ring);
    if (index.find(c.x, c.y) !== plan.index || plan.shed) return;
    const count = Math.floor(hash01(seedBase, 71) * 3);
    const names = ['ac_roof', 'vent_pipe', 'roof_hatch'];
    for (let i = 0; i < count; i++) {
      const x = c.x + (hash01(seedBase, 72, i) - 0.5) * 4;
      const y = c.y + (hash01(seedBase, 73, i) - 0.5) * 4;
      if (index.find(x, y) !== plan.index) continue;
      parts(sink).add(
        names[Math.floor(hash01(seedBase, 74, i) * names.length)],
        { x, y: plan.top, z: -y, rotY: hash01(seedBase, 75, i) * Math.PI },
        { accent: 0xb8b8b2 },
      );
    }
    if (hash01(seedBase, 76) < 0.5)
      parts(sink).add('antenna', { x: c.x + 1, y: plan.top, z: -(c.y - 1), rotY: hash01(seedBase, 77) * Math.PI });
  }
  const parts = (sink: Sink) => sink.p;

  // ================================================================================================ Stufenbaum
  /**
   * Kacheln in zwei Größen, ineinander: 160 m (als Ganzes in Stufe 2 oder 3, sonst geteilt) und 80 m (Stufe 1 oder 2).
   * Jedes Haus gehört nach seiner Mitte zu genau einer Kachel je Größe. Dazu kommt für die Nähe eine Auflage in
   * Kacheln von 40 m (Stufe 0): nur die Bauteile, die auf die Stufe 1 gelegt werden. So bleibt die Zahl der
   * Draw Calls klein und trotzdem steht nur in der unmittelbaren Umgebung alles aus Bauteilen.
   */
  interface Tile {
    depth: number;
    key: string;
    x0: number;
    y0: number;
    houses: number[];
    children: Tile[];
    sets: Map<Level, Group>;
    /** Tiefe 0: 0 geteilt, 1 als Ganzes Stufe 2, 2 als Ganzes Stufe 3; Tiefe 1: 0 Stufe 1, 1 Stufe 2. */
    state: number;
    used: number;
  }
  interface Overlay {
    key: string;
    x0: number;
    y0: number;
    houses: number[];
    group: Group | null;
    shown: boolean;
    used: number;
  }

  const group = new Group();
  group.name = 'buildings';
  const SIZES = [TILE_BIG, TILE_SMALL];
  const roots = new Map<string, Tile>();
  const leaves: Tile[] = [];
  const allTiles = new Map<string, Tile>();
  const overlays = new Map<string, Overlay>();
  plans.forEach((plan, i) => {
    if (!plan) return;
    const { x, y } = plan.center;
    let parent: Tile | null = null;
    for (let depth = 0; depth < SIZES.length; depth++) {
      const size = SIZES[depth];
      const key = `${depth}:${Math.floor(x / size)}:${Math.floor(y / size)}`;
      let tile = allTiles.get(key);
      if (!tile) {
        tile = {
          depth,
          key,
          x0: Math.floor(x / size) * size,
          y0: Math.floor(y / size) * size,
          houses: [],
          children: [],
          sets: new Map(),
          state: depth === 0 ? 0 : 1,
          used: 0,
        };
        allTiles.set(key, tile);
        if (parent) parent.children.push(tile);
        else roots.set(key, tile);
        if (depth === SIZES.length - 1) leaves.push(tile);
      }
      tile.houses.push(i);
      parent = tile;
    }
    const ok = `${Math.floor(x / OVERLAY_SIZE)}:${Math.floor(y / OVERLAY_SIZE)}`;
    let overlay = overlays.get(ok);
    if (!overlay) {
      overlay = {
        key: ok,
        x0: Math.floor(x / OVERLAY_SIZE) * OVERLAY_SIZE,
        y0: Math.floor(y / OVERLAY_SIZE) * OVERLAY_SIZE,
        houses: [],
        group: null,
        shown: false,
        used: 0,
      };
      overlays.set(ok, overlay);
    }
    overlay.houses.push(i);
  });

  const finish = (sink: Sink, name: string, level: Level): Group => {
    const g = new Group();
    g.name = name;
    const add = (geometry: BufferGeometry, material: Mesh['material']) => {
      const mesh = new Mesh(geometry, material);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.matrixAutoUpdate = false;
      g.add(mesh);
    };
    if (level !== 0) {
      if (!sink.b.empty) add(sink.b.build(), materials.facade);
      if (!sink.r.empty) add(sink.r.build(), materials.roof);
    }
    if (!sink.p.empty) {
      const parts3 = sink.p.build(
        { props: materials.props, metal: materials.metal, glass: materials.props },
        `${name}:teile`,
        true,
      );
      g.add(parts3);
    }
    g.visible = false;
    group.add(g);
    return g;
  };

  const dispose = (g: Group) => {
    g.traverse((o) => {
      if (o instanceof Mesh) o.geometry.dispose();
    });
    group.remove(g);
  };

  /** Die erste Runde: alle Häuser einmal in Stufe 2, in Reihenfolge der Hausnummern (so entstehen die Läden wie früher). */
  {
    const sinks = new Map<Tile, Sink>();
    for (const plan of plans) {
      if (!plan) continue;
      const { x, y } = plan.center;
      const size = SIZES[SIZES.length - 1];
      const leaf = allTiles.get(`${SIZES.length - 1}:${Math.floor(x / size)}:${Math.floor(y / size)}`);
      if (!leaf) continue;
      let sink = sinks.get(leaf);
      if (!sink) {
        sink = newSink();
        sinks.set(leaf, sink);
      }
      emitHouse(plan, 2, sink, true);
    }
    for (const [leaf, sink] of sinks) leaf.sets.set(2, finish(sink, `haeuser:${leaf.key}:2`, 2));
  }

  /** Bauaufträge: Häuser einer Kachel stückweise in eine Senke legen (mit Zeitbudget), am Ende fertig machen. */
  interface Job {
    key: string;
    houses: readonly number[];
    level: Level;
    sink: Sink;
    at: number;
    done: (sink: Sink) => void;
  }
  const jobs: Job[] = [];
  const queued = new Map<string, Job>();
  const enqueue = (
    key: string,
    houses: readonly number[],
    level: Level,
    done: (sink: Sink) => void,
    urgent: boolean,
  ) => {
    const known = queued.get(key);
    if (known) {
      // Wird es jetzt gebraucht, rückt es nach vorn.
      if (urgent && jobs[0] !== known) {
        jobs.splice(jobs.indexOf(known), 1);
        jobs.unshift(known);
      }
      return;
    }
    const job: Job = { key, houses, level, sink: newSink(), at: 0, done };
    queued.set(key, job);
    if (urgent) jobs.unshift(job);
    else jobs.push(job);
  };
  /** Arbeitet Aufträge ab, solange das Budget reicht (Millisekunden); true, wenn etwas fertig wurde. */
  const work = (budget: number): boolean => {
    const end = performance.now() + budget;
    let finished = false;
    while (jobs.length > 0 && performance.now() < end) {
      const job = jobs[0];
      while (job.at < job.houses.length && performance.now() < end) {
        const plan = plans[job.houses[job.at++]];
        if (plan) emitHouse(plan, job.level, job.sink, false);
      }
      if (job.at < job.houses.length) break;
      jobs.shift();
      queued.delete(job.key);
      job.done(job.sink);
      finished = true;
    }
    return finished;
  };
  const wantSet = (tile: Tile, level: Level, urgent: boolean): Group | undefined => {
    const g = tile.sets.get(level);
    if (g) return g;
    enqueue(
      `${tile.key}:${level}`,
      tile.houses,
      level,
      (sink) => {
        tile.sets.set(level, finish(sink, `haeuser:${tile.key}:${level}`, level));
      },
      urgent,
    );
    return undefined;
  };
  const wantOverlay = (overlay: Overlay): Group | null => {
    if (overlay.group) return overlay.group;
    enqueue(
      `auflage:${overlay.key}`,
      overlay.houses,
      0,
      (sink) => {
        overlay.group = finish(sink, `haeuser:auflage:${overlay.key}`, 0);
      },
      true,
    );
    return null;
  };

  /** Abstand der Kamera zum Quader einer Kachel (die Höhe der Kamera über dem Boden zählt mit). */
  const boxDistance = (x0: number, y0: number, size: number, px: number, py: number, ph: number) => {
    const dx = Math.max(x0 - px, 0, px - (x0 + size));
    const dy = Math.max(y0 - py, 0, py - (y0 + size));
    return Math.hypot(dx, dy, ph);
  };
  /** Stufe aus dem Abstand mit Spielraum: Wer schon in einer Stufe ist, wechselt erst ein Stück hinter der Grenze. */
  const levelFor = (d: number, cuts: readonly number[], prev: number): number => {
    const raw = cuts.filter((c) => d >= c).length;
    if (raw === prev) return raw;
    if (raw > prev) return d >= cuts[prev] + LOD_MARGIN ? raw : prev;
    return d < cuts[prev - 1] - LOD_MARGIN ? raw : prev;
  };

  let calls = 0;
  let lastX = Number.NaN;
  let lastY = Number.NaN;
  let lastH = 0;
  let counter = 0;
  const hide = (tile: Tile) => {
    for (const g of tile.sets.values()) g.visible = false;
    for (const c of tile.children) hide(c);
  };
  const choose = (tile: Tile, px: number, py: number, ph: number) => {
    const d = boxDistance(tile.x0, tile.y0, SIZES[tile.depth], px, py, ph);
    for (const g of tile.sets.values()) g.visible = false;
    tile.used = counter;
    if (tile.depth === 0) {
      tile.state = levelFor(d, BIG_CUTS, tile.state);
      if (tile.state > 0) {
        // Die große Kachel als Ganzes: Solange sie noch gebaut wird, zeigen die kleinen Kacheln weiter ihre Stufe.
        const whole = wantSet(tile, tile.state === 1 ? 2 : 3, true);
        if (whole) {
          for (const c of tile.children) hide(c);
          whole.visible = true;
          return;
        }
      }
      for (const c of tile.children) choose(c, px, py, ph);
      return;
    }
    tile.state = levelFor(d, LEAF_CUTS, tile.state);
    // Stufe 1 (nah) fehlt vielleicht noch: Bis sie fertig ist, bleibt die Stufe 2 stehen (die gibt es von Anfang an).
    const level: Level = tile.state === 0 ? 1 : 2;
    const set = wantSet(tile, level, true) ?? tile.sets.get(2);
    if (set) set.visible = true;
  };
  const refresh = (px: number, py: number, ph: number) => {
    counter++;
    for (const root of roots.values()) choose(root, px, py, ph);
    // Auflagen mit Bauteilen: nur dort, wo darunter die Stufe 1 liegt und die Kamera nah ist.
    for (const overlay of overlays.values()) {
      const d = boxDistance(overlay.x0, overlay.y0, OVERLAY_SIZE, px, py, ph);
      const limit = overlay.shown ? DETAIL_CUT + LOD_MARGIN : DETAIL_CUT;
      const parent = allTiles.get(`1:${Math.floor(overlay.x0 / TILE_SMALL)}:${Math.floor(overlay.y0 / TILE_SMALL)}`);
      const wanted = d < limit && parent !== undefined && parent.state === 0 && parent.sets.get(1)?.visible === true;
      overlay.shown = wanted;
      if (wanted) {
        overlay.used = counter;
        const g = wantOverlay(overlay);
        if (g) g.visible = true;
      } else if (overlay.group) overlay.group.visible = false;
    }
    // Alte, gerade nicht gebrauchte Auflagen und Stufe-1-Kacheln freigeben.
    const idle = [...overlays.values()].filter((o) => o.group && !o.group.visible);
    if (idle.length > KEEP_OVERLAYS) {
      idle.sort((a, c) => a.used - c.used);
      for (const o of idle.slice(0, idle.length - KEEP_OVERLAYS)) {
        if (o.group) dispose(o.group);
        o.group = null;
      }
    }
    // Im Voraus: Nahstufen der Kacheln, auf die man zuläuft, und die großen Kacheln im weiteren Umkreis.
    for (const leaf of leaves) {
      if (leaf.sets.has(1)) continue;
      const d = boxDistance(leaf.x0, leaf.y0, SIZES[1], px, py, ph);
      if (d < LEAF_CUTS[0] + LOD_MARGIN + PRELOAD_AHEAD) wantSet(leaf, 1, false);
    }
    for (const root of roots.values()) {
      const d = boxDistance(root.x0, root.y0, SIZES[0], px, py, ph);
      if (d < BIG_CUTS[0] + LOD_MARGIN + PRELOAD_AHEAD * 2) wantSet(root, 2, false);
      if (d < BIG_CUTS[1] + LOD_MARGIN + PRELOAD_AHEAD * 2) wantSet(root, 3, false);
    }
    const cached = leaves.filter((leaf) => leaf.sets.has(1) && !leaf.sets.get(1)?.visible);
    if (cached.length > KEEP_NEAR_SETS) {
      cached.sort((a, c) => a.used - c.used);
      for (const leaf of cached.slice(0, cached.length - KEEP_NEAR_SETS)) {
        const g = leaf.sets.get(1);
        if (g) dispose(g);
        leaf.sets.delete(1);
      }
    }
  };

  // Ohne Kamera: alles in Stufe 2 zeigen, bis update() aufgerufen wird.
  for (const leaf of leaves) {
    const g = leaf.sets.get(2);
    if (g) g.visible = true;
  }

  return {
    group,
    shops,
    doors,
    interiors: [...interiorMemo.values()].filter((p): p is InteriorPlan => p !== null),
    index,
    walls,
    heights: plans.map((plan) => plan?.top ?? 0),
    count: plans.filter(Boolean).length,
    update(position, force = false) {
      const px = position.x;
      const py = -position.z;
      calls++;
      const moved = Math.hypot(px - lastX, py - lastY);
      // Ein Sprung der Kamera (anderer Blickpunkt) baut sofort fertig, sonst stünde dort kurz die grobe Stufe.
      if (!Number.isFinite(moved) || moved > JUMP_DISTANCE) force = true;
      if (!force && Number.isFinite(moved) && moved < UPDATE_MOVE && calls % UPDATE_EVERY !== 0) return;
      lastX = px;
      lastY = py;
      lastH = Math.max(0, (position.y ?? 0) - 2);
      refresh(px, py, lastH);
      // Fehlende Kacheln: über mehrere Bilder bauen; wurde eine fertig, die Auswahl gleich noch einmal.
      if (force) {
        while (jobs.length > 0) work(1e9);
        refresh(px, py, lastH);
      }
    },
    /** Pro Bild aufrufen: baut mit dem Zeitbudget weiter, auch wenn sich die Kamera nicht bewegt. */
    build() {
      if (jobs.length > 0 && work(BUILD_BUDGET_MS) && Number.isFinite(lastX)) refresh(lastX, lastY, lastH);
    },
    lodStats() {
      const level = [0, 0, 0, 0];
      let built = 0;
      for (const tile of allTiles.values()) {
        built += tile.sets.size;
        for (const [l, g] of tile.sets) if (g.visible) level[l]++;
      }
      for (const o of overlays.values()) {
        if (o.group) built++;
        if (o.group?.visible) level[0]++;
      }
      return { tiles: leaves.length, level, built };
    },
  };
}
