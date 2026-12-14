// Pläne der begehbaren Läden (Auftrag „Läden von innen“): Welche Läden haben einen Innenraum, wo liegt er im Haus und
// wo ist die Tür? Reine Rechnung ohne three.js, damit sie sich testen lässt. Die Fassade fragt beim Bauen
// `planInterior`; der Plan entscheidet, ob an der Front ein Loch bleibt (der Raum ist dahinter gebaut) oder der Laden
// wie bisher nur gemalt wird.
//
// Raumkoordinaten (u, h, v): u läuft an der Fassade von außen gesehen nach rechts, h steht nach oben (0 = Fußboden), v
// zeigt von der Fassade ins Haus hinein. Die Fassadenebene ist v = 0, die Scheiben sitzen v = `INNER` dahinter.

import type { Ring } from '../geo';

export type InteriorKind = 'kiosk' | 'pub' | 'laundromat' | 'snack' | 'bakery' | 'spaeti';

/** Welche Läden (Kennung aus `SHOPS`) einen Innenraum haben und von welcher Art. */
export const INTERIOR_KIND: Readonly<Record<string, InteriorKind>> = {
  buedchen: 'kiosk',
  eckkiosk: 'kiosk',
  kneipe: 'pub',
  eck: 'pub',
  bar: 'pub',
  waschsalon: 'laundromat',
  doener: 'snack',
  grill: 'snack',
  imbiss: 'snack',
  pizza: 'snack',
  backstube: 'bakery',
  cafe: 'bakery',
  eis: 'bakery',
  spielhalle: 'pub',
  shisha: 'pub',
  trinkhalle: 'spaeti',
  spaeti: 'spaeti',
  getraenke: 'spaeti',
};

/** Raumhöhe: bis zur Unterkante des Schildbands (SHOP_HEIGHT). */
export const ROOM_HEIGHT = 3;
/** Tiefe der Scheiben hinter der Fassadenebene (wie die Laibung des gemalten Schaufensters). */
export const INNER = 0.14;
/** Zulässige Raumtiefe in Metern je Art: (kleinste, größte). Ein Büdchen ist klein, eine Kneipe tief. */
export const KIND_DEPTH: Readonly<Record<InteriorKind, readonly [number, number]>> = {
  kiosk: [5, 6.5],
  pub: [7, 9.5],
  laundromat: [6.5, 9],
  snack: [5.5, 7.5],
  bakery: [5.5, 7],
  spaeti: [6, 9],
};
/** Lichte Breite der Tür. */
export const DOOR_CLEAR = 1.2;
/** Rand zwischen Raum und Hausumriss (Wanddicke). */
const WALL_MARGIN = 0.25;

export interface InteriorRequest {
  /** Index des Hauses und Nummer der Kante (Schlüssel für feste Entscheidungen). */
  building: number;
  slot: number;
  shopId: string;
  /** Felder des Ladens und ihre Breite in Metern. */
  bays: number;
  fieldWidth: number;
  /** Welches der Felder die Tür trägt (0-basiert im Laden). */
  doorField: number;
  /** Fassadenkante: Anfang, Richtung, nach außen und Länge. */
  edge: { ax: number; ay: number; tx: number; ty: number; nx: number; ny: number; len: number };
  /** Spanne des Ladens an der Kante (Meter ab Anfang). */
  s0: number;
  ring: Ring;
  holes?: readonly Ring[];
  /** Prüft, ob ein Punkt (Daten-Koordinaten) im Haus liegt. */
  inside(x: number, y: number): boolean;
}

export interface InteriorPlan {
  key: string;
  building: number;
  slot: number;
  shopId: string;
  kind: InteriorKind;
  /** Ursprung (links an der Fassade, von außen gesehen) und Richtungen in Daten-Koordinaten. */
  ox: number;
  oy: number;
  tx: number;
  ty: number;
  nx: number;
  ny: number;
  width: number;
  depth: number;
  height: number;
  bays: number;
  fieldWidth: number;
  doorField: number;
  /** Tür: Mitte und lichte Breite in u. */
  doorU: number;
  doorWidth: number;
  /** Enden der Fassadenkante (Daten-Koordinaten), für die Kollision. */
  edgeA: [number, number];
  edgeB: [number, number];
  /** Spanne des Ladens an der Kante. */
  s0: number;
}

/** Raumkoordinaten in Daten-Koordinaten. */
export function roomToWorld(plan: InteriorPlan, u: number, v: number): [number, number] {
  return [plan.ox + plan.tx * u - plan.nx * v, plan.oy + plan.ty * u - plan.ny * v];
}

/** Daten-Koordinaten in Raumkoordinaten (u, v). */
export function worldToRoom(plan: InteriorPlan, x: number, y: number): [number, number] {
  const dx = x - plan.ox;
  const dy = y - plan.oy;
  return [dx * plan.tx + dy * plan.ty, -(dx * plan.nx + dy * plan.ny)];
}

/** Liegt der Punkt im Raum (mit Rand)? */
export function inRoom(plan: InteriorPlan, x: number, y: number, margin = 0): boolean {
  const [u, v] = worldToRoom(plan, x, y);
  return u > -margin && u < plan.width + margin && v > -margin && v < plan.depth + margin;
}

/** Passt ein Rechteck der Tiefe `depth` hinter die Front ins Haus (ohne Löcher, mit Rand)? */
function fits(request: InteriorRequest, width: number, depth: number): boolean {
  const { edge, s0 } = request;
  const ox = edge.ax + edge.tx * s0;
  const oy = edge.ay + edge.ty * s0;
  const steps = Math.max(2, Math.ceil(width / 1.5));
  const rows = Math.max(2, Math.ceil(depth / 1.5));
  for (let i = 0; i <= steps; i++) {
    for (let k = 0; k <= rows; k++) {
      const u = (i / steps) * width;
      // Vorn ein Stück hinter der Fassade, hinten der volle Rand.
      const v = INNER + 0.05 + (k / rows) * (depth - INNER - 0.05 + WALL_MARGIN);
      const x = ox + edge.tx * u - edge.nx * v;
      const y = oy + edge.ty * u - edge.ny * v;
      if (!request.inside(x, y)) return false;
    }
  }
  return true;
}

/**
 * Plant den Innenraum eines Ladens oder liefert null (Art ohne Raum, Haus zu flach, Haus hat schon einen Laden mit
 * Raum). Dieselbe Eingabe gibt dieselbe Antwort.
 */
export function planInterior(request: InteriorRequest): InteriorPlan | null {
  const kind = INTERIOR_KIND[request.shopId];
  if (!kind) return null;
  const width = request.bays * request.fieldWidth;
  const [minDepth, maxDepth] = KIND_DEPTH[kind];
  let depth = maxDepth;
  while (depth >= minDepth && !fits(request, width, depth)) depth -= 0.5;
  if (depth < minDepth) return null;
  const { edge, s0 } = request;
  return {
    key: `${request.building}:${request.slot}`,
    building: request.building,
    slot: request.slot,
    shopId: request.shopId,
    kind,
    ox: edge.ax + edge.tx * s0,
    oy: edge.ay + edge.ty * s0,
    tx: edge.tx,
    ty: edge.ty,
    nx: edge.nx,
    ny: edge.ny,
    width,
    depth,
    height: ROOM_HEIGHT,
    bays: request.bays,
    fieldWidth: request.fieldWidth,
    doorField: request.doorField,
    doorU: (request.doorField + 0.5) * request.fieldWidth,
    doorWidth: DOOR_CLEAR,
    edgeA: [edge.ax, edge.ay],
    edgeB: [edge.ax + edge.tx * edge.len, edge.ay + edge.ty * edge.len],
    s0,
  };
}
