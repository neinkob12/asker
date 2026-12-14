// Mitfahren in der Stadtbahn, reine Rechnung (ohne three.js): Der Spieler steht auf dem Wagenboden und bewegt sich im
// Bezugssystem des Zuges. Koordinaten: `t` = Abstand hinter der Zugspitze (Meter, nach hinten wachsend), `w` = Abstand von der
// Mittellinie nach links (in Fahrtrichtung gesehen; rechts, w < 0, liegt der Bahnsteig). Ein Wagenteil mit Mitte bei t_c hat
// Modellkoordinaten x = −(t − t_c) (gedreht: +(t − t_c)) und y = w (gedreht: −w). Sitze, Wände und Türen kommen aus den
// Modelldaten (`VEHICLE_MODELS[...].ride`), also aus derselben Quelle wie das Bild. Die Welt-Lage jedes Teils kennt
// tramView.ts (`SectionPose`); hier steht die Umrechnung dazwischen und die Kollision im Wagen. Getestet in tramRideMath.test.ts.

import { VEHICLE_MODELS } from '../world/vehicles';
import type { SectionPose } from './tramView';
import { TRAM_TYPES, type TramKind } from './transit';

/** Radius des Spielers im Wagen (Meter) und halbe Innenbreite. */
export const RIDE_RADIUS = 0.2;
export const HALF_WIDTH = 1.27;
/** Ab dieser Querlage (außerhalb der Tür) gilt der Spieler als ausgestiegen. */
export const EXIT_W = -1.85;
/** Augenhöhe über dem Wagenboden, stehend und sitzend (Meter). */
export const EYE_STAND = 1.62;
export const EYE_SEATED = 1.22;
/** Weite der Rampe an der Tür, über der der Boden vom Bahnsteig zum Wagenboden steigt (Meter). */
const DOOR_RAMP_FROM = 1.0;
const DOOR_RAMP_LENGTH = 0.6;

export interface Rect {
  t0: number;
  t1: number;
  w0: number;
  w1: number;
}

export interface RideSeat {
  /** Nummer im Zug (stabil). */
  id: number;
  section: number;
  t: number;
  w: number;
  /** Blickt in Fahrtrichtung (sonst gegen sie). */
  forward: boolean;
  taken: boolean;
}

export interface RideLayout {
  kind: TramKind;
  length: number;
  floor: number;
  /** Rechtecke, die der Spieler nicht betreten kann (Sitze, Führerstandswand, Pfeiler am Gelenk). */
  solids: Rect[];
  /** Türöffnungen auf der rechten Seite (Bereich in t). */
  gaps: { t0: number; t1: number; section: number }[];
  seats: RideSeat[];
  /** Mitte jedes Wagenteils (t) und Länge. */
  centers: number[];
  lengths: number[];
  rotated: boolean[];
}

const cache = new Map<TramKind, RideLayout>();

/** Wandelt eine Modellstelle (x, y) eines Wagenteils in Zugkoordinaten. */
export function toTrain(layout: Pick<RideLayout, 'centers' | 'rotated'>, section: number, x: number, y: number) {
  const c = layout.centers[section];
  return layout.rotated[section] ? { t: c + x, w: -y } : { t: c - x, w: y };
}

/** Umkehrung von `toTrain`. */
export function toModel(layout: Pick<RideLayout, 'centers' | 'rotated'>, section: number, t: number, w: number) {
  const c = layout.centers[section];
  return layout.rotated[section] ? { x: t - c, y: -w } : { x: c - t, y: w };
}

function rectOf(
  layout: Pick<RideLayout, 'centers' | 'rotated'>,
  section: number,
  x0: number,
  x1: number,
  y0: number,
  y1: number,
): Rect {
  const a = toTrain(layout, section, x0, y0);
  const b = toTrain(layout, section, x1, y1);
  return { t0: Math.min(a.t, b.t), t1: Math.max(a.t, b.t), w0: Math.min(a.w, b.w), w1: Math.max(a.w, b.w) };
}

export function rideLayout(kind: TramKind): RideLayout {
  const cached = cache.get(kind);
  if (cached) return cached;
  const type = TRAM_TYPES[kind];
  const centers = type.parts.map((part, i) => type.offsets[i] + part.length / 2);
  const lengths = type.parts.map((part) => part.length);
  const rotated = type.parts.map((part) => part.rotated);
  const base = { centers, rotated };
  const solids: Rect[] = [];
  const gaps: RideLayout['gaps'] = [];
  const seats: RideSeat[] = [];
  type.parts.forEach((part, k) => {
    const model = VEHICLE_MODELS[part.model];
    const meta = model.ride;
    if (!meta) throw new Error(`Bahnmodell ${part.model} hat keinen Innenraum`);
    for (const [x0, x1, y0, y1] of meta.solids) solids.push(rectOf(base, k, x0, x1, y0, y1));
    if (meta.cabWall !== null) solids.push(rectOf(base, k, meta.cabWall, meta.x1 + 1, -2, 2));
    for (const d of meta.joints) {
      const xe = d < 0 ? meta.x0 : meta.x1;
      const [a, b] = d > 0 ? [xe - 0.1, xe] : [xe, xe + 0.1];
      solids.push(rectOf(base, k, a, b, 0.6, 1.3), rectOf(base, k, a, b, -1.3, -0.6));
    }
    const width = model.doorWidth ?? 1.3;
    for (const x of model.doors ?? []) {
      const t = toTrain(base, k, x, 0).t;
      gaps.push({ t0: t - width / 2, t1: t + width / 2, section: k });
    }
    meta.seats.forEach((seat) => {
      const p = toTrain(base, k, seat.x, seat.y);
      seats.push({
        id: seats.length,
        section: k,
        t: p.t,
        w: p.w,
        forward: seat.dir > 0 !== part.rotated,
        taken: seat.taken,
      });
    });
  });
  const layout: RideLayout = {
    kind,
    length: type.length,
    floor: type.floor,
    solids,
    gaps,
    seats,
    centers,
    lengths,
    rotated,
  };
  cache.set(kind, layout);
  return layout;
}

/** Welches Wagenteil liegt bei t (bei Lücken das nächste)? */
export function sectionAt(layout: RideLayout, t: number): number {
  let best = 0;
  let bestD = Number.POSITIVE_INFINITY;
  layout.centers.forEach((c, k) => {
    const d = Math.max(0, Math.abs(t - c) - layout.lengths[k] / 2);
    if (d < bestD - 1e-9) {
      bestD = d;
      best = k;
    }
  });
  return best;
}

/** Die Tür, in deren Bereich t liegt (mit Rand), sonst null. */
export function gapAt(layout: RideLayout, t: number, margin = 0) {
  return layout.gaps.find((g) => t >= g.t0 + margin && t <= g.t1 - margin) ?? null;
}

export interface RideBody {
  t: number;
  w: number;
}

/** Schiebt den Kreis aus einem Rechteck heraus. */
function pushFromRect(body: RideBody, rect: Rect, r: number): boolean {
  const cx = Math.max(rect.t0, Math.min(rect.t1, body.t));
  const cw = Math.max(rect.w0, Math.min(rect.w1, body.w));
  let dt = body.t - cx;
  let dw = body.w - cw;
  let d = Math.hypot(dt, dw);
  if (d >= r) return false;
  if (d < 1e-6) {
    // Mitte im Rechteck: zur nächsten Seite hinaus.
    const out = [
      { d: body.t - rect.t0, t: -1, w: 0 },
      { d: rect.t1 - body.t, t: 1, w: 0 },
      { d: body.w - rect.w0, t: 0, w: -1 },
      { d: rect.w1 - body.w, t: 0, w: 1 },
    ].sort((a, b) => a.d - b.d)[0];
    dt = out.t;
    dw = out.w;
    d = 1;
    body.t += dt * (out.d + r);
    body.w += dw * (out.d + r);
    return true;
  }
  body.t = cx + (dt / d) * r;
  body.w = cw + (dw / d) * r;
  return true;
}

export interface RideResult {
  /** Steht in der Türöffnung (Wand durchbrochen). */
  inDoor: boolean;
  /** Außerhalb des Wagens (auf dem Bahnsteig). */
  outside: boolean;
}

/**
 * Hält den Spieler im Wagen: Seitenwände (rechts mit Türöffnungen, wenn die Türen offen sind), Sitze, Wand zum Führerstand,
 * Pfeiler am Gelenk, Anfang und Ende des Zuges. Gibt zurück, ob er in einer Tür oder draußen steht.
 */
export function resolveRide(layout: RideLayout, body: RideBody, doorsOpen: boolean, r = RIDE_RADIUS): RideResult {
  const inner = HALF_WIDTH - r;
  const wasOutside = body.w < -(HALF_WIDTH + 0.02);
  for (let pass = 0; pass < 3; pass++) {
    for (const rect of layout.solids) pushFromRect(body, rect, r);
  }
  body.t = Math.max(0.5, Math.min(layout.length - 0.5, body.t));
  if (body.w > inner) body.w = inner;
  const gap = gapAt(layout, body.t, 0);
  if (body.w < -inner) {
    if (doorsOpen && (gap || wasOutside)) {
      // Durch die Tür: in der Öffnung bleiben, solange die Wand im Weg ist.
      const g = gap ?? layout.gaps.find((q) => body.t >= q.t0 - 0.5 && body.t <= q.t1 + 0.5);
      if (g) body.t = Math.max(g.t0 + r, Math.min(g.t1 - r, body.t));
    } else {
      body.w = -inner;
    }
  }
  const inDoor = body.w < -(DOOR_RAMP_FROM - 0.05) && gapAt(layout, body.t, 0.0) !== null;
  return { inDoor, outside: body.w < EXIT_W };
}

/** Höhe des Bodens unter dem Spieler (über Schienenoberkante): im Wagen der Boden, an der Tür eine Rampe zum Bahnsteig. */
export function floorAt(layout: RideLayout, body: RideBody, outsideFloor: number): number {
  if (body.w >= -DOOR_RAMP_FROM || !gapAt(layout, body.t, -0.3)) return layout.floor;
  const s = Math.max(0, Math.min(1, (-body.w - DOOR_RAMP_FROM) / DOOR_RAMP_LENGTH));
  const k = s * s * (3 - 2 * s);
  return layout.floor * (1 - k) + outsideFloor * k;
}

/** Der nächste freie Sitzplatz innerhalb von `reach` Metern (oder null). */
export function nearestSeat(layout: RideLayout, body: RideBody, reach: number): RideSeat | null {
  let best: RideSeat | null = null;
  let bestD = reach;
  for (const seat of layout.seats) {
    if (seat.taken) continue;
    const d = Math.hypot(seat.t - body.t, seat.w - body.w);
    if (d < bestD) {
      bestD = d;
      best = seat;
    }
  }
  return best;
}

/** Zugkoordinaten eines Weltpunkts (Daten-Koordinaten) mit dem nächsten Wagenteil als Bezug. */
export function worldToTrain(
  layout: RideLayout,
  sections: readonly SectionPose[],
  x: number,
  y: number,
): { t: number; w: number; section: number } {
  let best = 0;
  let bestD = Number.POSITIVE_INFINITY;
  sections.forEach((pose, k) => {
    const along = (x - pose.cx) * pose.tx + (y - pose.cy) * pose.ty;
    const d = Math.max(0, Math.abs(along) - layout.lengths[k] / 2);
    if (d < bestD) {
      bestD = d;
      best = k;
    }
  });
  const pose = sections[best];
  const along = (x - pose.cx) * pose.tx + (y - pose.cy) * pose.ty;
  const left = -(x - pose.cx) * pose.ty + (y - pose.cy) * pose.tx;
  return { t: layout.centers[best] - along, w: left, section: best };
}

/** Weltpunkt (Daten-Koordinaten) zu Zugkoordinaten: Mitte des Wagenteils, in dem t liegt, dazu die Fahrtrichtung dort. */
export function trainToWorld(
  layout: RideLayout,
  sections: readonly SectionPose[],
  t: number,
  w: number,
): { x: number; y: number; tx: number; ty: number; g: number; section: number } {
  const k = sectionAt(layout, t);
  const pose = sections[k];
  const along = layout.centers[k] - t;
  return {
    x: pose.cx + pose.tx * along - pose.ty * w,
    y: pose.cy + pose.ty * along + pose.tx * w,
    tx: pose.tx,
    ty: pose.ty,
    g: pose.g,
    section: k,
  };
}

/** Spiegelt einen Ort beim Wenden des Zuges (die Spitze wird zum Ende): t → L − t, w → −w. */
export function mirrorBody(layout: RideLayout, body: RideBody): RideBody {
  return { t: layout.length - body.t, w: -body.w };
}
