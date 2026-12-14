// Dachformen der Häuser: Satteldach und Walmdach über dem kleinsten Rechteck um den Grundriss, mit Dachüberstand an
// Traufe und Ortgang. Reine Rechnung ohne three.js, damit sie sich testen lässt. Koordinaten: x Osten, y Norden, Höhe h.

import { type Ring, ringArea, ringSize } from './geo';

/** Kleinstes Rechteck um einen Grundriss: Mitte, Längsachse u (die längere Seite), Querachse v, halbe Maße. */
export interface RoofRect {
  cx: number;
  cy: number;
  ux: number;
  uy: number;
  vx: number;
  vy: number;
  /** Halbe Länge (entlang u) und halbe Breite (entlang v, die Spannweite des Daches). */
  hl: number;
  hs: number;
  /** Anteil der Rechteckfläche, den der Grundriss ausfüllt (1 = ein Rechteck). */
  fill: number;
}

/** Findet das flächenkleinste umschließende Rechteck (eine Seite liegt immer auf einer Kante des Grundrisses). */
export function roofRect(ring: Ring): RoofRect | null {
  const n = ringSize(ring);
  if (n < 3) return null;
  let best: RoofRect | null = null;
  let bestArea = Number.POSITIVE_INFINITY;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const dx = ring[j * 2] - ring[i * 2];
    const dy = ring[j * 2 + 1] - ring[i * 2 + 1];
    const len = Math.hypot(dx, dy);
    if (len < 0.5) continue;
    const ux = dx / len;
    const uy = dy / len;
    let u0 = Number.POSITIVE_INFINITY;
    let u1 = Number.NEGATIVE_INFINITY;
    let v0 = Number.POSITIVE_INFINITY;
    let v1 = Number.NEGATIVE_INFINITY;
    for (let k = 0; k < n; k++) {
      const px = ring[k * 2];
      const py = ring[k * 2 + 1];
      const u = px * ux + py * uy;
      const v = -px * uy + py * ux;
      u0 = Math.min(u0, u);
      u1 = Math.max(u1, u);
      v0 = Math.min(v0, v);
      v1 = Math.max(v1, v);
    }
    const area = (u1 - u0) * (v1 - v0);
    if (area >= bestArea) continue;
    bestArea = area;
    const cu = (u0 + u1) / 2;
    const cv = (v0 + v1) / 2;
    const longU = u1 - u0 >= v1 - v0;
    // Längsachse u: die längere Seite; die Querachse steht links davon (rechtshändig).
    const ax = longU ? ux : -uy;
    const ay = longU ? uy : ux;
    best = {
      cx: cu * ux - cv * uy,
      cy: cu * uy + cv * ux,
      ux: ax,
      uy: ay,
      vx: -ay,
      vy: ax,
      hl: Math.max(u1 - u0, v1 - v0) / 2,
      hs: Math.min(u1 - u0, v1 - v0) / 2,
      fill: 0,
    };
  }
  if (!best) return null;
  best.fill = Math.abs(ringArea(ring)) / (4 * best.hl * best.hs);
  return best;
}

export type Pt = [number, number, number];

/** Eine Dachfläche: p0, p1 an der Traufe (von außen gesehen links, rechts), p2, p3 oben; bei einem Dreieck p2 == p3. */
export interface RoofPlane {
  p: [Pt, Pt, Pt, Pt];
}

export interface RoofOptions {
  eave: number;
  rise: number;
  /** Überstand an der Traufe (beide Langseiten), am Ortgang je Ende (−u, +u). */
  overhang: number;
  verge: [number, number];
  /** Walm an den Enden (−u, +u). */
  hip: [boolean, boolean];
}

export interface RoofGeometry {
  rise: number;
  /** Tangens der Dachneigung. */
  slope: number;
  planes: RoofPlane[];
  /** Senkrechte Giebeldreiecke über dem Grundriss: [links unten, rechts unten, Spitze]. */
  gables: Pt[][];
  /** First von a nach b auf der Höhe top. */
  ridge: { a: Pt; b: Pt };
  /** Traufkanten von links nach rechts, von außen gesehen: für Rinne und Windbrett. */
  eaves: { a: Pt; b: Pt }[];
  /** Ortgänge (Giebelkante) als Strecke von der Traufe zum First. */
  verges: { a: Pt; b: Pt }[];
  /** Punkte der Traufe am Rand des Daches (für den Untersicht-Streifen). */
  corners: { x: number; y: number }[];
}

/** Dach über dem Rechteck. Die Spannweite ist 2·hs, die Neigung ergibt sich aus der Steighöhe. */
export function roofGeometry(rect: RoofRect, o: RoofOptions): RoofGeometry {
  const { hl, hs } = rect;
  const slope = o.rise / hs;
  const at = (u: number, v: number, h: number): Pt => [
    rect.cx + rect.ux * u + rect.vx * v,
    rect.cy + rect.uy * u + rect.vy * v,
    h,
  ];
  const top = o.eave + o.rise;
  const oe = o.overhang;
  const eaveH = o.eave - oe * slope;
  const planes: RoofPlane[] = [];
  const gables: Pt[][] = [];
  const eaves: RoofGeometry['eaves'] = [];
  const verges: RoofGeometry['verges'] = [];
  // Enden der Traufe und des Firstes entlang u.
  const eaveStart = -hl - (o.hip[0] ? oe : o.verge[0]);
  const eaveEnd = hl + (o.hip[1] ? oe : o.verge[1]);
  const ridgeStart = o.hip[0] ? -hl + hs : -hl - o.verge[0];
  const ridgeEnd = o.hip[1] ? hl - hs : hl + o.verge[1];
  // Seite +v: von außen gesehen von −u nach +u.
  planes.push({
    p: [at(eaveStart, hs + oe, eaveH), at(eaveEnd, hs + oe, eaveH), at(ridgeEnd, 0, top), at(ridgeStart, 0, top)],
  });
  eaves.push({ a: at(eaveStart, hs + oe, eaveH), b: at(eaveEnd, hs + oe, eaveH) });
  // Seite −v: von +u nach −u.
  planes.push({
    p: [at(eaveEnd, -hs - oe, eaveH), at(eaveStart, -hs - oe, eaveH), at(ridgeStart, 0, top), at(ridgeEnd, 0, top)],
  });
  eaves.push({ a: at(eaveEnd, -hs - oe, eaveH), b: at(eaveStart, -hs - oe, eaveH) });
  // Enden.
  for (const end of [0, 1] as const) {
    const sign = end === 0 ? -1 : 1;
    const wall = sign * hl;
    if (o.hip[end]) {
      const ue = sign * (hl + oe);
      const apex = at(ridgeEnd * (end === 1 ? 1 : 0) + ridgeStart * (end === 0 ? 1 : 0), 0, top);
      // Von außen gesehen: bei +u von −v nach +v, bei −u von +v nach −v.
      const a = at(ue, sign * -(hs + oe), eaveH);
      const b = at(ue, sign * (hs + oe), eaveH);
      planes.push({ p: [a, b, apex, apex] });
      eaves.push({ a, b });
    } else {
      // Giebel: senkrechtes Dreieck in der Wandebene; Ortgang läuft von der Traufecke zum Firstende.
      const l = at(wall, sign * -hs, o.eave);
      const r = at(wall, sign * hs, o.eave);
      gables.push([l, r, at(wall, 0, top)]);
      const vo = o.verge[end];
      const ridgeEndU = end === 0 ? ridgeStart : ridgeEnd;
      verges.push({ a: at(sign * (hl + vo), hs + oe, eaveH), b: at(ridgeEndU, 0, top) });
      verges.push({ a: at(sign * (hl + vo), -hs - oe, eaveH), b: at(ridgeEndU, 0, top) });
    }
  }
  return {
    rise: o.rise,
    slope,
    planes,
    gables,
    ridge: { a: at(ridgeStart, 0, top), b: at(ridgeEnd, 0, top) },
    eaves,
    verges,
    corners: [
      { x: at(eaveStart, hs + oe, 0)[0], y: at(eaveStart, hs + oe, 0)[1] },
      { x: at(eaveEnd, hs + oe, 0)[0], y: at(eaveEnd, hs + oe, 0)[1] },
      { x: at(eaveEnd, -hs - oe, 0)[0], y: at(eaveEnd, -hs - oe, 0)[1] },
      { x: at(eaveStart, -hs - oe, 0)[0], y: at(eaveStart, -hs - oe, 0)[1] },
    ],
  };
}

/** Steighöhe des Daches: 34 Grad Neigung, begrenzt auf ein Maß, das zu Häusern in Köln passt. */
export function roofRise(hs: number): number {
  return Math.min(4.2, Math.max(1.3, hs * Math.tan((34 * Math.PI) / 180)));
}

/** Taugt der Grundriss für ein Dach mit First (nahezu ein Rechteck, nicht zu schmal und nicht zu weit)? */
export function gableFits(rect: RoofRect | null, holes: number): rect is RoofRect {
  return rect !== null && holes === 0 && rect.fill >= 0.9 && rect.hs >= 2.2 && rect.hs <= 9 && rect.hl >= rect.hs;
}
