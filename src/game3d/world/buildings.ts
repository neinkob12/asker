// Häuser aus den Grundrissen der Kartendaten. Jedes Haus bekommt fest aus seinem Index einen Baustil, eine Farbe und
// eine Höhe. Die Fassade wird Achse für Achse aus Kacheln des Atlas gelegt (Reste werden als glatte Wand aufgefüllt),
// Wände zum Nachbarn bleiben Brandwände, zur Straße hin gibt es Türen, Fenster, Tore und Läden. Fenster, Türen und
// Schaufenster sitzen als echte Nischen in der Wand (Laibung, Fensterbank, beim Altbau eine Verdachung), Gesimse
// laufen als Leisten um das Haus. Dazu Kleinteile an der Fassade: Fallrohre, Satellitenschüsseln, Klimageräte,
// Blumenkästen, Schornsteine. Das Dach weicht an Straßen- und Hofseite zurück (Mansarde oder Ziegeldach), an
// Brandwänden nicht.

import { BoxGeometry, CylinderGeometry, Group, Mesh, SphereGeometry } from 'three';
import { keyedRandom } from '../../core';
import type { AtlasTile } from '../textures/atlas';
import { shade } from '../textures/canvas';
import {
  type FacadeStyle,
  GROUND_BAY,
  GROUND_HEIGHT,
  type Opening,
  openingsFor,
  ROOF_COLORS,
  ROOF_TILE_WIDTH,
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
import { AreaIndex, insetRing, type Ring, ringArea, ringCentroid, ringSize, SegmentGrid } from './geo';
import { CURB } from './ground';
import type { KiezMaterials } from './materials';
import { ChunkedBuilder, type MeshBuilder } from './mesh';
import { PartBin } from './parts';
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
  /** Welches Haus steht an einem Punkt? */
  index: AreaIndex<KiezBuilding>;
  /** Alle Hauswände, für die Kollision. ref = Index des Hauses. */
  walls: SegmentGrid;
  /** Gesamthöhe je Haus (0 für ausgelassene). */
  heights: number[];
  count: number;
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

type RoofKind = 'mansard' | 'pitched' | 'rim' | 'none';

interface Plan {
  index: number;
  building: KiezBuilding;
  style: FacadeStyle;
  variant: StyleVariant;
  shed: boolean;
  upper: number;
  /** Höhe der Traufe und des höchsten Punktes über der Fahrbahn. */
  eave: number;
  top: number;
  roof: RoofKind;
  roofTile: string;
  balconies: boolean;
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
  if (shed) {
    const eave = CURB + 2.5 + Math.floor(rng() * 3) * 0.25;
    return {
      index,
      building,
      style,
      variant,
      shed,
      upper: 0,
      eave,
      top: eave,
      roof: 'none',
      roofTile: '',
      balconies: false,
    };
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
  const eave = CURB + GROUND_HEIGHT + upper * style.floor;
  const roofTiles = Object.keys(ROOF_COLORS);
  return {
    index,
    building,
    style,
    variant,
    shed,
    upper,
    eave,
    top: eave + roofHeight,
    roof,
    roofTile: `roof:${roofTiles[Math.floor(rng() * roofTiles.length)]}`,
    balconies: (styleId === 'fifties' || styleId === 'modern') && rng() < 0.4,
  };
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
  const facade = new ChunkedBuilder(110, false, true);
  const roofs = new ChunkedBuilder(110);
  /** Kleinteile an Fassade und Dach (Fallrohre, Schüsseln, Klimageräte, Schornsteine): Farbe pro Ecke. */
  const details = new PartBin(110);
  const shops: ShopFront[] = [];
  const doors: DoorSpot[] = [];
  const shopUse = new Map<string, number>();
  const stone = atlas.tile('flat:stone');
  const metal = atlas.tile('flat:metal');

  /** Ordnet die Kanten eines Rings ein: Brandwand, Straßenseite oder Hof. */
  const edgesOf = (plan: Plan, ring: Ring, hole: boolean): Edge[] => {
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
      edges.push({ ax, ay, bx, by, len, tx, ty, nx, ny, hole, party, neighborEave, road });
    }
    return edges;
  };

  const point = (e: Edge, s: number, h: number, out = 0): [number, number, number] => [
    e.ax + e.tx * s + e.nx * out,
    e.ay + e.ty * s + e.ny * out,
    h,
  ];
  /** Punkt einer Kante in Szenen-Koordinaten (für die Kleinteile). */
  const scene = (e: Edge, s: number, h: number, out = 0) => {
    const p = point(e, s, h, out);
    return { x: p[0], y: h, z: -p[1] };
  };

  /** Waagerechte Leiste vor der Wand (Gesims, Fensterbank): Vorderseite, Oberseite, Unterseite. */
  const ledge = (
    b: MeshBuilder,
    e: Edge,
    s0: number,
    s1: number,
    h0: number,
    h1: number,
    out: number,
    t: AtlasTile,
  ) => {
    b.flatQuad(point(e, s0, h0, out), point(e, s1, h0, out), point(e, s1, h1, out), point(e, s0, h1, out), t);
    b.flatQuad(point(e, s0, h1, out), point(e, s1, h1, out), point(e, s1, h1), point(e, s0, h1), t);
    b.flatQuad(point(e, s0, h0), point(e, s1, h0), point(e, s1, h0, out), point(e, s0, h0, out), t, 0x8a8a8a);
    // Stirnseiten an den Enden.
    b.flatQuad(point(e, s0, h0), point(e, s0, h0, out), point(e, s0, h1, out), point(e, s0, h1), t, 0xb0b0b0);
    b.flatQuad(point(e, s1, h0, out), point(e, s1, h0), point(e, s1, h1), point(e, s1, h1, out), t, 0xb0b0b0);
  };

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
  }

  /**
   * Ein Feld der Fassade mit seinen Öffnungen: Die Wand wird um jede Öffnung herum gelegt, die Öffnung sitzt depth
   * Meter tief mit Laibung ringsum, darin der Ausschnitt der Kachel (Rahmen, Glas, Tür).
   */
  const cell = (
    b: MeshBuilder,
    e: Edge,
    s0: number,
    s1: number,
    h0: number,
    h1: number,
    tile: AtlasTile,
    openings: readonly Opening[],
    cs: CellStyle | null,
  ) => {
    const p0 = point(e, s0, 0);
    const p1 = point(e, s1, 0);
    if (openings.length === 0 || !cs) {
      b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, tile);
      return;
    }
    const L = s1 - s0;
    const H = h1 - h0;
    const sx = L / tile.w;
    const sy = H / tile.h;
    const o = openings[0];
    const a = o.x * sx;
    const c = (o.x + o.w) * sx;
    const top = h1 - o.y * sy;
    const bottom = h1 - (o.y + o.h) * sy;
    const piece = (from: number, to: number, lo: number, hi: number) => {
      if (to - from < 1e-4 || hi - lo < 1e-4) return;
      const q0 = point(e, s0 + from, 0);
      const q1 = point(e, s0 + to, 0);
      b.wall(q0[0], q0[1], q1[0], q1[1], lo, hi, tile, from / L, to / L, (lo - h0) / H, (hi - h0) / H);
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
    if (o.kind !== 'door' && o.kind !== 'gate') {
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
    const q0 = point(e, sl, 0, -d);
    const q1 = point(e, sr, 0, -d);
    b.wall(q0[0], q0[1], q1[0], q1[1], bottom, top, tile, a / L, c / L, (bottom - h0) / H, (top - h0) / H);
    b.setTint();
    if (o.kind !== 'window') return;
    const angle = Math.atan2(e.ty, e.tx);
    const mid = (sl + sr) / 2;
    if (cs.sill) {
      // Fensterbank: ragt etwas vor und reicht bis an den Rahmen.
      const out = 0.07;
      const at = point(e, mid, 0, (out - d) / 2);
      b.box(at[0], at[1], bottom - 0.055, c - a + 0.14, d + out, 0.055, angle, cs.sill);
    }
    if (cs.hood) {
      const at = point(e, mid, 0, 0.07);
      b.box(at[0], at[1], top + 0.16, c - a + 0.5, 0.14, 0.1, angle, cs.hood);
      const cap = point(e, mid, 0, 0.08);
      b.box(cap[0], cap[1], top + 0.26, c - a + 0.58, 0.16, 0.05, angle, cs.hood);
    }
    if (!cs.street) return;
    const rng = cs.rng;
    const roll = rng();
    if ((cs.style === 'altbau' || cs.style === 'fifties') && roll < 0.07) {
      // Blumenkasten mit Pflanzen.
      const at = scene(e, mid, bottom, 0.16);
      details.add(new BoxGeometry(c - a - 0.1, 0.18, 0.2), materials.props, {
        x: at.x,
        y: bottom + 0.09,
        z: at.z,
        rotY: angle,
        color: rng() < 0.5 ? 0x8a4a2a : 0x3a3c40,
      });
      for (let k = 0; k < 5; k++) {
        const f = scene(e, sl + 0.1 + ((c - a - 0.2) * (k + 0.5)) / 5, bottom, 0.16);
        details.add(new SphereGeometry(0.11 + rng() * 0.05, 7, 5), materials.props, {
          x: f.x,
          y: bottom + 0.24,
          z: f.z,
          color: rng() < 0.3 ? 0xc0283a : rng() < 0.5 ? 0xe8c840 : 0x3a6a2a,
        });
      }
    } else if (cs.style !== 'altbau' && roll < 0.09) {
      // Klimagerät unter dem Fenster, mit Gitter und Rohr.
      const at = scene(e, sr + 0.15, bottom - 0.5, 0.17);
      details.add(new BoxGeometry(0.78, 0.52, 0.3), materials.props, {
        x: at.x,
        y: bottom - 0.5,
        z: at.z,
        rotY: angle,
        color: 0xd8d8d2,
      });
      const fan = scene(e, sr + 0.05, bottom - 0.5, 0.33);
      details.add(new CylinderGeometry(0.18, 0.18, 0.02, 14), materials.props, {
        x: fan.x,
        y: bottom - 0.5,
        z: fan.z,
        rotX: Math.PI / 2,
        rotY: angle,
        color: 0x3a3c40,
      });
    } else if (roll < 0.12) {
      // Satellitenschüssel am Fenster, nach Süden gedreht.
      const at = scene(e, sr + 0.35, top - 0.3, 0.3);
      details.add(new CylinderGeometry(0.03, 0.03, 0.35, 5), materials.metal, {
        x: at.x,
        y: top - 0.3,
        z: at.z,
        rotZ: Math.PI / 2,
        rotY: angle + Math.PI / 2,
        color: 0x9a9a96,
      });
      details.add(new CylinderGeometry(0.34, 0.06, 0.12, 18, 1, true), materials.props, {
        x: at.x,
        y: top - 0.25,
        z: at.z,
        rotX: -1.1,
        rotY: Math.PI * 0.9,
        color: 0xe4e4de,
      });
    }
  };

  /** Legt ein senkrechtes Band aus Kacheln entlang einer Kante. */
  const band = (
    b: MeshBuilder,
    e: Edge,
    h0: number,
    h1: number,
    bay: number,
    filler: AtlasTile,
    pick: (i: number, n: number) => { tile: AtlasTile; openings: readonly Opening[]; cs: CellStyle | null },
  ): { n: number; w: number; pad: number } => {
    const plan = layout(e.len, bay);
    const share = Math.min(1, plan.pad / filler.w);
    if (plan.pad > 0.02) {
      const p0 = point(e, 0, 0);
      const p1 = point(e, plan.pad, 0);
      b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, filler, 0, share);
      const q0 = point(e, e.len - plan.pad, 0);
      const q1 = point(e, e.len, 0);
      b.wall(q0[0], q0[1], q1[0], q1[1], h0, h1, filler, 1 - share, 1);
    }
    for (let i = 0; i < plan.n; i++) {
      const choice = pick(i, plan.n);
      cell(b, e, plan.pad + i * plan.w, plan.pad + (i + 1) * plan.w, h0, h1, choice.tile, choice.openings, choice.cs);
    }
    return plan;
  };

  const pickShop = (rng: () => number, fields: number, forced?: string): ShopDef | null => {
    if (forced) return SHOPS.find((shop) => shop.id === forced) ?? null;
    const fitting = SHOPS.filter((shop) => shop.bays <= fields);
    if (fitting.length === 0) return null;
    // Drei Kandidaten ziehen und den seltensten nehmen: so stehen nicht drei gleiche Läden nebeneinander.
    let best: ShopDef | null = null;
    for (let i = 0; i < 3; i++) {
      const candidate = fitting[Math.floor(rng() * fitting.length)];
      if (!best || (shopUse.get(candidate.id) ?? 0) < (shopUse.get(best.id) ?? 0)) best = candidate;
    }
    return best;
  };

  for (const plan of plans) {
    if (!plan) continue;
    const { building, style, variant } = plan;
    const rng = keyedRandom(`facade:${data.id}:${plan.index}`);
    // Eigener Strom für die neuen Kleinteile, damit Läden und Fenster der Häuser gleich bleiben.
    const detailRng = keyedRandom(`facade:${data.id}:${plan.index}:details`);
    const center = ringCentroid(building.ring);
    const b = facade.at(center.x, center.y);
    const tile = (kind: string) => atlas.tile(tileId(style.id, variant.id, kind));
    const flatWall = tile('flatwall');
    const flatTrim = tile('flattrim');
    const reveal = tile('reveal');
    const sillTile = style.id === 'klinker' ? stone : style.id === 'modern' ? metal : flatTrim;
    const rings: { ring: Ring; hole: boolean; edges: Edge[] }[] = [
      { ring: building.ring, hole: false, edges: edgesOf(plan, building.ring, false) },
      ...(building.holes ?? []).map((hole) => ({ ring: hole, hole: true, edges: edgesOf(plan, hole, true) })),
    ];
    for (const { ring } of rings) walls.addRing(ring, plan.index);

    // Die Haustür kommt an die längste Straßenseite.
    let doorEdge: Edge | null = null;
    for (const { edges } of rings) {
      for (const e of edges) {
        if (e.party || !e.road || e.len < GROUND_BAY * 0.85) continue;
        if (!doorEdge || e.len > doorEdge.len) doorEdge = e;
      }
    }
    let gateUsed = false;
    let pipeUsed = false;

    for (const { edges } of rings) {
      for (const e of edges) {
        if (e.len < 0.05) continue;
        // Sockel bis zur Fahrbahn (falls das Haus nicht auf einem Gehweg steht).
        if (!e.party) b.flatQuad(point(e, 0, 0), point(e, e.len, 0), point(e, e.len, CURB), point(e, 0, CURB), stone);

        if (e.party) {
          // Brandwand: nur das Stück über dem Nachbarn.
          const from = Math.max(CURB, e.neighborEave);
          if (from < plan.eave - 0.2) {
            b.flatQuad(
              point(e, 0, from),
              point(e, e.len, from),
              point(e, e.len, plan.eave),
              point(e, 0, plan.eave),
              flatWall,
            );
          }
          continue;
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
          continue;
        }

        const street = e.road !== null;
        const cellStyle = (tint: CellStyle['tint'] = null): CellStyle => ({
          reveal,
          sill: sillTile,
          hood: style.id === 'altbau' ? flatTrim : null,
          style: style.id,
          street,
          rng: detailRng,
          tint,
        });

        // ---------------------------------------------------------------------------------------- Erdgeschoss
        const fields = layout(e.len, GROUND_BAY);
        const kinds: string[] = [];
        let shop: ShopDef | null = null;
        let shopStart = 0;
        const forced = options.shops?.[plan.index];
        if (e.road && fields.n >= 2 && (forced ? e === doorEdge : rng() < (SHOP_CHANCE[e.road.class] ?? 0))) {
          shop = pickShop(rng, fields.n, forced);
          if (shop && shop.bays > fields.n) shop = null;
          if (shop) {
            shopUse.set(shop.id, (shopUse.get(shop.id) ?? 0) + 1);
            shopStart = Math.floor(rng() * (fields.n - shop.bays + 1));
          }
        }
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
          if (kinds[i] === 'shop' && shop) {
            const door = i === shopStart + Math.floor(shop.bays / 2);
            cell(
              b,
              e,
              f0,
              f1,
              CURB,
              CURB + SHOP_HEIGHT,
              atlas.tile(shopTile(shop.id, door ? 'door' : 'glass')),
              [SHOP_OPENING],
              { ...cellStyle(), sill: null, hood: null, reveal: atlas.tile('flat:dark') },
            );
          } else {
            const kind = kinds[i];
            cell(b, e, f0, f1, CURB, groundTop, tile(kind), openingsFor(style.id, kind), cellStyle());
            if (kind === 'gdoor') {
              const at = point(e, (f0 + f1) / 2, 0, 0.6);
              doors.push({ x: at[0], y: at[1], nx: e.nx, ny: e.ny, building: plan.index });
            }
          }
        }
        if (shop) {
          const s0 = fields.pad + shopStart * fields.w;
          const s1 = s0 + shop.bays * fields.w;
          const p0 = point(e, s0, 0);
          const p1 = point(e, s1, 0);
          addSign(b, e, s0, s1, shop);
          shops.push({ shop, ax: p0[0], ay: p0[1], bx: p1[0], by: p1[1], nx: e.nx, ny: e.ny, building: plan.index });
          addShopExtras(b, e, s0, s1, shop, rng);
        }
        // Gesims über dem Erdgeschoss.
        if (style.id === 'altbau') ledge(b, e, 0, e.len, groundTop - 0.24, groundTop, 0.13, flatTrim);
        else if (style.id !== 'modern') ledge(b, e, 0, e.len, groundTop - 0.12, groundTop, 0.05, flatTrim);

        // -------------------------------------------------------------------------------------- Obergeschosse
        const wallTile = tile('wall');
        let bays = { n: 0, w: style.bay, pad: 0 };
        for (let floor = 0; floor < plan.upper; floor++) {
          const h0 = groundTop + floor * style.floor;
          bays = band(b, e, h0, h0 + style.floor, style.bay, wallTile, () => {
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
            return { tile: tile(curtain), openings: openingsFor(style.id, curtain), cs: cellStyle(tint) };
          });
          // Stockwerksgesims beim Altbau.
          if (style.id === 'altbau' && floor > 0) ledge(b, e, 0, e.len, h0 - 0.18, h0, 0.07, flatTrim);
        }
        if (plan.balconies && e.road && bays.n >= 2) {
          // Balkone: eine Spalte je Haus, ab dem ersten Obergeschoss, mit Brüstung aus Blech.
          const column = Math.floor(rng() * bays.n);
          const angle = Math.atan2(e.ty, e.tx);
          for (let floor = 0; floor < plan.upper; floor++) {
            const h = groundTop + floor * style.floor;
            const mid = point(e, bays.pad + (column + 0.5) * bays.w, 0, 0.6);
            b.box(mid[0], mid[1], h - 0.1, bays.w - 0.4, 1.2, 0.18, angle, flatTrim);
            const front = point(e, bays.pad + (column + 0.5) * bays.w, 0, 1.17);
            b.box(front[0], front[1], h + 0.08, bays.w - 0.4, 0.05, 0.95, angle, metal);
            for (const side of [-1, 1]) {
              const sp = point(e, bays.pad + (column + 0.5) * bays.w + side * (bays.w / 2 - 0.22), 0, 0.6);
              b.box(sp[0], sp[1], h + 0.08, 0.05, 1.15, 0.95, angle, metal);
            }
          }
        }
        if (style.id === 'altbau' || style.id === 'fifties') {
          // Traufgesims: ein Kasten unter dem Dach wirft eine Schattenkante.
          const out = style.id === 'altbau' ? 0.32 : 0.2;
          ledge(b, e, 0, e.len, plan.eave - 0.26, plan.eave + 0.06, out, flatTrim);
          if (style.id === 'altbau') ledge(b, e, 0, e.len, plan.eave - 0.4, plan.eave - 0.26, 0.12, flatTrim);
        }
        if (plan.roof === 'mansard' || plan.roof === 'pitched') {
          // Dachrinne an der Traufe.
          const mid = scene(e, e.len / 2, plan.eave + 0.08, (style.id === 'altbau' ? 0.32 : 0.2) + 0.08);
          details.add(new CylinderGeometry(0.075, 0.075, e.len, 8, 1), materials.metal, {
            x: mid.x,
            y: mid.y,
            z: mid.z,
            rotZ: Math.PI / 2,
            rotY: Math.atan2(e.ty, e.tx),
            color: ZINC,
          });
        }
        if (street && !pipeUsed && e.len > 5) {
          // Fallrohr an einem Ende der Straßenseite, unten mit Knie in den Sockel.
          pipeUsed = true;
          const s = detailRng() < 0.5 ? 0.18 : e.len - 0.18;
          const height = plan.eave - CURB - 0.25;
          const at = scene(e, s, 0, 0.1);
          details.add(new CylinderGeometry(0.055, 0.055, height, 8, 1), materials.metal, {
            x: at.x,
            y: CURB + 0.25 + height / 2,
            z: at.z,
            color: ZINC,
          });
          for (let k = 1; k < plan.upper + 1; k++) {
            details.add(new CylinderGeometry(0.07, 0.07, 0.05, 8, 1), materials.metal, {
              x: at.x,
              y: groundTop + (k - 0.5) * style.floor,
              z: at.z,
              color: shade(ZINC, 0.8),
            });
          }
          details.add(new CylinderGeometry(0.075, 0.075, 0.3, 8, 1), materials.metal, {
            x: at.x,
            y: CURB + 0.15,
            z: at.z,
            color: 0x4a4e52,
          });
        }
      }
    }

    // ------------------------------------------------------------------------------------------------ Dach
    const roofBuilder = roofs.at(center.x, center.y);
    if (plan.roof === 'none') {
      roofBuilder.flat({ ring: building.ring, holes: building.holes }, plan.top);
      continue;
    }
    const outer = rings[0];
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
        const slate = atlas.tile('flat:slate');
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
        }
      });
      // Löcher (Höfe) laufen senkrecht hoch.
      for (const { edges, hole } of rings) {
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
      addChimneys(topRing, plan, detailRng);
      continue;
    }
    // Flaches Dach mit Rand (Neubau) oder ein Haus, das für ein geneigtes Dach zu schmal ist.
    const rimTile = style.top === 'rim' ? tile('top') : null;
    for (const { edges } of rings) {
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
        if (rimTile && Math.abs(plan.top - plan.eave - RIM) < 0.01) {
          band(b, e, plan.eave, plan.top, style.bay, rimTile, () => ({ tile: rimTile, openings: [], cs: null }));
          // Blechabdeckung der Attika.
          ledge(b, e, 0, e.len, plan.top - 0.04, plan.top + 0.03, 0.04, metal);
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
    addRoofUnits(building.ring, plan, detailRng);
  }

  /** Schornsteine aus Klinker auf geneigten Dächern, mit Abdeckung. */
  function addChimneys(ring: Ring, plan: Plan, rng: () => number): void {
    const count = rng() < 0.3 ? 0 : rng() < 0.6 ? 1 : 2;
    const c = ringCentroid(ring);
    const n = ringSize(ring);
    for (let i = 0; i < count; i++) {
      const k = Math.floor(rng() * n);
      const x = ring[k * 2] + (c.x - ring[k * 2]) * (0.25 + rng() * 0.2);
      const y = ring[k * 2 + 1] + (c.y - ring[k * 2 + 1]) * (0.25 + rng() * 0.2);
      if (index.find(x, y) !== plan.index) continue;
      const height = 0.8 + rng() * 0.9;
      const color = rng() < 0.6 ? 0x7a4a3a : 0x8a8478;
      details.add(new BoxGeometry(0.55, height, 0.7), materials.props, {
        x,
        y: plan.top + height / 2 - 0.1,
        z: -y,
        color,
      });
      details.add(new BoxGeometry(0.68, 0.08, 0.83), materials.props, {
        x,
        y: plan.top + height - 0.06,
        z: -y,
        color: 0x5a5a56,
      });
      if (rng() < 0.5) {
        details.add(new CylinderGeometry(0.09, 0.09, 0.4, 8), materials.metal, {
          x: x + 0.12,
          y: plan.top + height + 0.15,
          z: -y,
          color: 0x6a6e72,
        });
      }
    }
  }

  /** Auf Flachdächern: Lüfter, Klimakästen, eine Antenne. */
  function addRoofUnits(ring: Ring, plan: Plan, rng: () => number): void {
    const c = ringCentroid(ring);
    if (index.find(c.x, c.y) !== plan.index || plan.shed) return;
    const count = Math.floor(rng() * 3);
    for (let i = 0; i < count; i++) {
      const x = c.x + (rng() - 0.5) * 4;
      const y = c.y + (rng() - 0.5) * 4;
      if (index.find(x, y) !== plan.index) continue;
      const w = 0.8 + rng() * 1.2;
      details.add(new BoxGeometry(w, 0.7 + rng() * 0.5, 0.8 + rng() * 0.6), materials.props, {
        x,
        y: plan.top + 0.45,
        z: -y,
        rotY: rng() * Math.PI,
        color: rng() < 0.5 ? 0xb8b8b2 : 0x8a8e92,
      });
    }
    if (rng() < 0.5) {
      details.add(new CylinderGeometry(0.025, 0.025, 2.6, 5), materials.metal, {
        x: c.x + 1,
        y: plan.top + 1.3,
        z: -(c.y - 1),
        color: 0x5a5e62,
      });
      details.add(new BoxGeometry(1.2, 0.03, 0.03), materials.metal, {
        x: c.x + 1,
        y: plan.top + 2.3,
        z: -(c.y - 1),
        rotY: rng() * Math.PI,
        color: 0x5a5e62,
      });
    }
  }

  /** Ladenschild als Kasten vor der Wand: vorn die Kachel, Seiten in der Farbe des Ladens. */
  function addSign(b: MeshBuilder, e: Edge, s0: number, s1: number, shop: ShopDef): void {
    const out = shop.light === 'box' ? 0.14 : 0.06;
    const h0 = CURB + SHOP_HEIGHT + 0.02;
    const h1 = CURB + GROUND_HEIGHT - 0.06;
    const front = atlas.tile(shopTile(shop.id, 'sign'));
    const side = atlas.tile(`flat:shop:${shop.id}`);
    const p0 = point(e, s0 + 0.05, 0, out);
    const p1 = point(e, s1 - 0.05, 0, out);
    b.wall(p0[0], p0[1], p1[0], p1[1], h0, h1, front);
    ledge(b, e, s0 + 0.05, s1 - 0.05, h0, h1, out, side);
  }

  /** Markise und Ausleger: echte Bauteile vor der Fassade, damit die Straße Tiefe bekommt. */
  function addShopExtras(b: MeshBuilder, e: Edge, s0: number, s1: number, shop: ShopDef, rng: () => number): void {
    if (
      (shop.interior === 'food' || shop.interior === 'pub' || shop.id === 'cafe' || shop.id === 'eis') &&
      rng() < 0.6
    ) {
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
    }
    if (shop.night && shop.interior !== 'plain') {
      // Ausleger: leuchtender Kasten quer zur Fassade, am Ende des Ladens.
      const mid = point(e, s1 - 0.3, 0, 0.5);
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
  }

  const group = new Group();
  group.name = 'buildings';
  for (const geometry of facade.build()) {
    const mesh = new Mesh(geometry, materials.facade);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
  for (const geometry of roofs.build()) {
    const mesh = new Mesh(geometry, materials.roof);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
  if (!details.empty) group.add(details.build('facade-details'));
  return {
    group,
    shops,
    doors,
    index,
    walls,
    heights: plans.map((plan) => plan?.top ?? 0),
    count: plans.filter(Boolean).length,
  };
}
