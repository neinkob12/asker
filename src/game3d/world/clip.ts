// Kleine Flächenrechnung für den Boden: Vielecke an Flächen (Gehwege) zuschneiden, damit Pflasterbänder und Randsteine
// genau an der Kante der Fläche enden statt in die Fahrbahn zu ragen. Eine Fläche wird in Dreiecke zerlegt (jedes
// Dreieck ist konvex), ein Vieleck gegen jedes Dreieck zugeschnitten (Sutherland-Hodgman); die Stücke ergeben zusammen
// genau den Schnitt. Außerdem: Versatz einer Linie mit Gehrung (Miter), damit Bänder an Knicken ohne Lücke und ohne
// Überlappung aneinanderstoßen.

import { ShapeUtils, Vector2 } from 'three';
import { type Area, ringBounds } from './geo';

export type Pt = readonly [number, number];

/** Fläche eines Vielecks mit Vorzeichen (positiv gegen den Uhrzeigersinn). */
export function polyArea(poly: readonly Pt[]): number {
  let sum = 0;
  for (let i = 0; i < poly.length; i++) {
    const j = (i + 1) % poly.length;
    sum += poly[i][0] * poly[j][1] - poly[j][0] * poly[i][1];
  }
  return sum / 2;
}

/** Schneidet ein Vieleck an einem konvexen Vieleck (gegen den Uhrzeigersinn). Leer, wenn nichts übrig bleibt. */
export function clipConvex(subject: readonly Pt[], clip: readonly Pt[]): Pt[] {
  let out: Pt[] = subject.slice();
  for (let i = 0; i < clip.length && out.length > 0; i++) {
    const a = clip[i];
    const b = clip[(i + 1) % clip.length];
    const ex = b[0] - a[0];
    const ey = b[1] - a[1];
    const side = (p: Pt) => ex * (p[1] - a[1]) - ey * (p[0] - a[0]);
    const input = out;
    out = [];
    for (let k = 0; k < input.length; k++) {
      const cur = input[k];
      const prev = input[(k + input.length - 1) % input.length];
      const sc = side(cur);
      const sp = side(prev);
      if (sc >= 0) {
        if (sp < 0) out.push(cross(prev, cur, sp, sc));
        out.push(cur);
      } else if (sp >= 0) {
        out.push(cross(prev, cur, sp, sc));
      }
    }
  }
  return out;
}

function cross(p: Pt, q: Pt, sp: number, sq: number): Pt {
  const t = sp / (sp - sq);
  return [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t];
}

/** Die Dreiecke mehrerer Flächen in einem Gitter: schnell alle Dreiecke in der Nähe eines Vielecks. */
export class AreaTriangles {
  private readonly triangles: Pt[][] = [];
  private readonly cells = new Map<number, number[]>();

  constructor(
    areas: readonly Area[],
    private readonly cell = 12,
  ) {
    for (const area of areas) this.add(area);
  }

  private key(cx: number, cy: number): number {
    return (cx + 4096) * 8192 + (cy + 4096);
  }

  private add(area: Area): void {
    const contour = toVectors(area.ring);
    const holes = (area.holes ?? []).map(toVectors);
    const all = [...contour, ...holes.flat()];
    for (const [a, b, c] of ShapeUtils.triangulateShape(contour, holes)) {
      let tri: Pt[] = [
        [all[a].x, all[a].y],
        [all[b].x, all[b].y],
        [all[c].x, all[c].y],
      ];
      const d = polyArea(tri);
      if (Math.abs(d) < 1e-9) continue;
      if (d < 0) tri = [tri[0], tri[2], tri[1]];
      const index = this.triangles.length;
      this.triangles.push(tri);
      const x0 = Math.min(tri[0][0], tri[1][0], tri[2][0]);
      const x1 = Math.max(tri[0][0], tri[1][0], tri[2][0]);
      const y0 = Math.min(tri[0][1], tri[1][1], tri[2][1]);
      const y1 = Math.max(tri[0][1], tri[1][1], tri[2][1]);
      for (let cy = Math.floor(y0 / this.cell); cy <= Math.floor(y1 / this.cell); cy++) {
        for (let cx = Math.floor(x0 / this.cell); cx <= Math.floor(x1 / this.cell); cx++) {
          const key = this.key(cx, cy);
          const list = this.cells.get(key);
          if (list) list.push(index);
          else this.cells.set(key, [index]);
        }
      }
    }
  }

  /** Alle Dreiecke, deren Gitterzellen das Rechteck berühren (ohne Doppelte). */
  private near(x0: number, y0: number, x1: number, y1: number): Pt[][] {
    const seen = new Set<number>();
    const out: Pt[][] = [];
    for (let cy = Math.floor(y0 / this.cell); cy <= Math.floor(y1 / this.cell); cy++) {
      for (let cx = Math.floor(x0 / this.cell); cx <= Math.floor(x1 / this.cell); cx++) {
        for (const index of this.cells.get(this.key(cx, cy)) ?? []) {
          if (seen.has(index)) continue;
          seen.add(index);
          out.push(this.triangles[index]);
        }
      }
    }
    return out;
  }

  /** Das Vieleck (konvex) zugeschnitten auf die Flächen: Liste konvexer Stücke. */
  clip(poly: readonly Pt[]): Pt[][] {
    let x0 = Number.POSITIVE_INFINITY;
    let y0 = Number.POSITIVE_INFINITY;
    let x1 = Number.NEGATIVE_INFINITY;
    let y1 = Number.NEGATIVE_INFINITY;
    for (const p of poly) {
      x0 = Math.min(x0, p[0]);
      x1 = Math.max(x1, p[0]);
      y0 = Math.min(y0, p[1]);
      y1 = Math.max(y1, p[1]);
    }
    const pieces: Pt[][] = [];
    for (const tri of this.near(x0, y0, x1, y1)) {
      const piece = clipConvex(poly, tri);
      if (piece.length >= 3 && Math.abs(polyArea(piece)) > 1e-5) pieces.push(piece);
    }
    return pieces;
  }
}

function toVectors(ring: readonly number[]): Vector2[] {
  const out: Vector2[] = [];
  for (let i = 0; i < ring.length; i += 2) out.push(new Vector2(ring[i], ring[i + 1]));
  return out;
}

/**
 * Versatz einer Linie nach links (negativ: rechts) um w Meter, mit Gehrung an den Knicken: ein Punkt je Punkt der Linie.
 * An sehr spitzen Knicken wird die Gehrung auf das Doppelte von w begrenzt.
 */
export function miterOffset(line: readonly number[], w: number): Pt[] {
  const n = line.length / 2;
  const out: Pt[] = [];
  const dir = (i: number, j: number): [number, number] | null => {
    const dx = line[j * 2] - line[i * 2];
    const dy = line[j * 2 + 1] - line[i * 2 + 1];
    const len = Math.hypot(dx, dy);
    return len < 1e-6 ? null : [dx / len, dy / len];
  };
  for (let i = 0; i < n; i++) {
    // Nächste echte Nachbarn (doppelte Punkte überspringen).
    let p = i - 1;
    while (p >= 0 && !dir(p, i)) p--;
    let q = i + 1;
    while (q < n && !dir(i, q)) q++;
    const din = p >= 0 ? dir(p, i) : null;
    const dout = q < n ? dir(i, q) : null;
    const d0 = din ?? dout ?? [1, 0];
    const d1 = dout ?? din ?? [1, 0];
    // Normalen nach links.
    const n0: [number, number] = [-d0[1], d0[0]];
    const n1: [number, number] = [-d1[1], d1[0]];
    let mx = n0[0] + n1[0];
    let my = n0[1] + n1[1];
    const ml = Math.hypot(mx, my);
    if (ml < 1e-6) {
      mx = n0[0];
      my = n0[1];
    } else {
      mx /= ml;
      my /= ml;
    }
    // Länge der Gehrung: w / cos(halber Winkel).
    const cosHalf = Math.max(0.5, mx * n0[0] + my * n0[1]);
    out.push([line[i * 2] + (mx * w) / cosHalf, line[i * 2 + 1] + (my * w) / cosHalf]);
  }
  return out;
}

/** Rechteckrahmen eines Rings (zum schnellen Aussortieren). */
export function boundsOf(ring: readonly number[]): { x0: number; y0: number; x1: number; y1: number } {
  return ringBounds(ring);
}

/** Schnitt zweier Strecken: Anteile t auf a–b und u auf c–d (jeweils 0..1), sonst null. */
export function segmentCut(a: Pt, b: Pt, c: Pt, d: Pt): { t: number; u: number } | null {
  const rx = b[0] - a[0];
  const ry = b[1] - a[1];
  const sx = d[0] - c[0];
  const sy = d[1] - c[1];
  const den = rx * sy - ry * sx;
  if (Math.abs(den) < 1e-12) return null;
  const t = ((c[0] - a[0]) * sy - (c[1] - a[1]) * sx) / den;
  const u = ((c[0] - a[0]) * ry - (c[1] - a[1]) * rx) / den;
  if (t < 0 || t > 1 || u < 0 || u > 1) return null;
  return { t, u };
}

/** Liegt der Punkt in einem konvexen Vieleck (gegen den Uhrzeigersinn)? */
export function insideConvex(x: number, y: number, poly: readonly Pt[]): boolean {
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i];
    const b = poly[(i + 1) % poly.length];
    if ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) < 0) return false;
  }
  return true;
}
