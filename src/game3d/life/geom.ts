// Kleine Rechenhilfen für das Leben auf der Straße: Linienzüge mit Längenmaß, Versatz zur Seite, Schnitt von Strecken.
// Reine Mathematik in Daten-Koordinaten (x Osten, y Norden), ohne three.js.

/** Ein Linienzug mit vorgerechneten Längen: Punkt und Richtung an jeder Stelle s (Meter ab Anfang). */
export class Polyline {
  readonly points: readonly number[];
  readonly cum: number[];
  readonly length: number;

  constructor(points: readonly number[]) {
    this.points = points;
    this.cum = [0];
    let total = 0;
    for (let i = 2; i < points.length; i += 2) {
      total += Math.hypot(points[i] - points[i - 2], points[i + 1] - points[i - 1]);
      this.cum.push(total);
    }
    this.length = total;
  }

  /** Punkt und Einheitsrichtung bei s (begrenzt auf den Linienzug). */
  at(s: number, out: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 }): LinePoint {
    const p = this.points;
    const n = this.cum.length;
    if (n < 2) {
      out.x = p[0] ?? 0;
      out.y = p[1] ?? 0;
      return out;
    }
    const t = Math.max(0, Math.min(this.length, s));
    // Binäre Suche nach dem Abschnitt.
    let lo = 0;
    let hi = n - 1;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if (this.cum[mid] <= t) lo = mid;
      else hi = mid;
    }
    const len = this.cum[hi] - this.cum[lo] || 1e-9;
    const f = (t - this.cum[lo]) / len;
    const ax = p[lo * 2];
    const ay = p[lo * 2 + 1];
    const bx = p[hi * 2];
    const by = p[hi * 2 + 1];
    out.x = ax + (bx - ax) * f;
    out.y = ay + (by - ay) * f;
    out.dx = (bx - ax) / len;
    out.dy = (by - ay) / len;
    return out;
  }

  /** Stelle s des Punktes auf dem Linienzug, der (x, y) am nächsten liegt. */
  project(x: number, y: number): { s: number; d: number } {
    const p = this.points;
    let best = { s: 0, d: Number.POSITIVE_INFINITY };
    for (let i = 0; i + 3 < p.length; i += 2) {
      const hit = segmentDistance(x, y, p[i], p[i + 1], p[i + 2], p[i + 3]);
      if (hit.d < best.d) best = { s: this.cum[i / 2] + hit.t * (this.cum[i / 2 + 1] - this.cum[i / 2]), d: hit.d };
    }
    return best;
  }
}

export interface LinePoint {
  x: number;
  y: number;
  dx: number;
  dy: number;
}

/** Abstand eines Punktes zu einer Strecke und die Stelle t (0..1) des nächsten Punktes. */
export function segmentDistance(
  px: number,
  py: number,
  ax: number,
  ay: number,
  bx: number,
  by: number,
): { d: number; t: number } {
  const dx = bx - ax;
  const dy = by - ay;
  const len2 = dx * dx + dy * dy;
  const t = len2 > 0 ? Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) : 0;
  return { d: Math.hypot(px - (ax + dx * t), py - (ay + dy * t)), t };
}

/** Schneiden sich die Strecken a–b und c–d (echt, Berührung an den Enden zählt mit)? */
export function segmentsCross(
  ax: number,
  ay: number,
  bx: number,
  by: number,
  cx: number,
  cy: number,
  dx: number,
  dy: number,
): boolean {
  const d1 = cross(cx, cy, dx, dy, ax, ay);
  const d2 = cross(cx, cy, dx, dy, bx, by);
  const d3 = cross(ax, ay, bx, by, cx, cy);
  const d4 = cross(ax, ay, bx, by, dx, dy);
  return d1 * d2 <= 0 && d3 * d4 <= 0 && !(d1 === 0 && d2 === 0);
}

const cross = (ax: number, ay: number, bx: number, by: number, px: number, py: number) =>
  (bx - ax) * (py - ay) - (by - ay) * (px - ax);

/**
 * Versetzt einen Linienzug zur Seite: offset > 0 nach rechts (in Laufrichtung gesehen), < 0 nach links. Die Ecken
 * bekommen die gemittelte Normale, begrenzt, damit spitze Winkel nicht weit hinausschießen.
 */
export function offsetLine(line: readonly number[], offset: number): number[] {
  const n = line.length / 2;
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    const prev = Math.max(0, i - 1);
    const next = Math.min(n - 1, i + 1);
    // Normale der Abschnitte davor und danach (rechts von der Laufrichtung: (dy, -dx)).
    const normal = (a: number, b: number): [number, number] => {
      const dx = line[b * 2] - line[a * 2];
      const dy = line[b * 2 + 1] - line[a * 2 + 1];
      const len = Math.hypot(dx, dy) || 1;
      return [dy / len, -dx / len];
    };
    const n0 = i > 0 ? normal(prev, i) : normal(i, next);
    const n1 = i < n - 1 ? normal(i, next) : n0;
    let mx = n0[0] + n1[0];
    let my = n0[1] + n1[1];
    const ml = Math.hypot(mx, my);
    if (ml < 1e-6) {
      mx = n1[0];
      my = n1[1];
    } else {
      mx /= ml;
      my /= ml;
    }
    // Gehrung: 1 / cos(halber Winkel), höchstens doppelt so weit.
    const cosHalf = mx * n1[0] + my * n1[1];
    const scale = Math.min(2, 1 / Math.max(0.5, cosHalf));
    out.push(line[i * 2] + mx * offset * scale, line[i * 2 + 1] + my * offset * scale);
  }
  return out;
}

/** Kehrt die Richtung eines flachen Linienzugs um. */
export function reverseLine(line: readonly number[]): number[] {
  const out: number[] = [];
  for (let i = line.length - 2; i >= 0; i -= 2) out.push(line[i], line[i + 1]);
  return out;
}

/** Winkel einer Richtung in der Szene für eine Figur, die nach +Z schaut (Daten: x Osten, y Norden; Szene Z = −y). */
export const figureYaw = (dx: number, dy: number): number => Math.atan2(dx, -dy);

/** Winkel einer Richtung für ein Modell, das entlang +X gebaut ist (Szene, Drehung um Y). */
export const modelYaw = (dx: number, dy: number): number => Math.atan2(dy, dx);

/** Kleinster Unterschied zweier Winkel (−π..π). */
export function angleDelta(a: number, b: number): number {
  let d = (b - a) % (Math.PI * 2);
  if (d > Math.PI) d -= Math.PI * 2;
  if (d < -Math.PI) d += Math.PI * 2;
  return d;
}

/** Einfaches Raster für Punkte: Nachbarn in einem Umkreis schnell finden. */
export class PointGrid {
  private readonly cells = new Map<number, number[]>();
  constructor(private readonly cell: number) {}
  private key(cx: number, cy: number): number {
    return (cx + 4096) * 8192 + (cy + 4096);
  }
  add(index: number, x: number, y: number): void {
    const key = this.key(Math.floor(x / this.cell), Math.floor(y / this.cell));
    const list = this.cells.get(key);
    if (list) list.push(index);
    else this.cells.set(key, [index]);
  }
  near(x: number, y: number, radius: number, visit: (index: number) => void): void {
    const x0 = Math.floor((x - radius) / this.cell);
    const x1 = Math.floor((x + radius) / this.cell);
    const y0 = Math.floor((y - radius) / this.cell);
    const y1 = Math.floor((y + radius) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const list = this.cells.get(this.key(cx, cy));
        if (list) for (const index of list) visit(index);
      }
    }
  }
}
