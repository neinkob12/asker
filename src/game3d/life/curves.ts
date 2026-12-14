// Glatte Bahnen für den Verkehr (reine Mathematik, getestet): Ecken in Spurlinien werden zu Bögen gerundet, Bögen über
// Kreuzungen sind quintische Hermite-Kurven (Richtung und Krümmung gehen stetig in die Spuren über, die Krümmung ist an
// den Enden 0), und `LanePath` liefert dazu eine stetige Fahrtrichtung, die Krümmung und das Tempo, das die Kurve erlaubt.

import { angleDelta, type LinePoint, Polyline } from './geom';

/** Größte Querbeschleunigung, die Fahrzeuge in Kurven zulassen (m/s²). */
export const LATERAL_ACCEL = 2.2;
/** Abstand der Stützpunkte auf gerundeten Ecken und Bögen (Meter). */
export const CURVE_STEP = 0.9;
/** Höchsttempo, das die Krümmung noch zulässt (gerade Strecke). */
const NO_LIMIT = 99;

/**
 * Bogen von Punkt a (Richtung ad) nach Punkt b (Richtung bd): quintische Hermite-Kurve ohne Beschleunigung an den
 * Enden. `k` skaliert die Länge der Tangenten (1: rund, kleiner: enger). Gibt Anfang, Stützpunkte und Ende zurück.
 */
export function quinticBend(
  ax: number,
  ay: number,
  adx: number,
  ady: number,
  bx: number,
  by: number,
  bdx: number,
  bdy: number,
  k = 1,
  step = CURVE_STEP,
): number[] {
  const chord = Math.hypot(bx - ax, by - ay);
  if (chord < 0.05) return [ax, ay, bx, by];
  const scale = chord * k;
  const t0x = adx * scale;
  const t0y = ady * scale;
  const t1x = bdx * scale;
  const t1y = bdy * scale;
  const n = Math.max(2, Math.ceil((chord * 1.15) / step));
  const out: number[] = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n;
    const t2 = t * t;
    const t3 = t2 * t;
    const t4 = t3 * t;
    const t5 = t4 * t;
    const h0 = 1 - 10 * t3 + 15 * t4 - 6 * t5;
    const h1 = t - 6 * t3 + 8 * t4 - 3 * t5;
    const h4 = -4 * t3 + 7 * t4 - 3 * t5;
    const h5 = 10 * t3 - 15 * t4 + 6 * t5;
    out.push(h0 * ax + h1 * t0x + h4 * t1x + h5 * bx, h0 * ay + h1 * t0y + h4 * t1y + h5 * by);
  }
  // Anfang und Ende genau treffen.
  out[0] = ax;
  out[1] = ay;
  out[out.length - 2] = bx;
  out[out.length - 1] = by;
  return out;
}

/** Kleinster Kurvenradius (Meter) eines flachen Linienzugs aus der Richtungsänderung je Strecke. */
export function minRadius(line: readonly number[]): number {
  let min = Number.POSITIVE_INFINITY;
  for (let i = 4; i < line.length; i += 2) {
    const a = Math.atan2(line[i - 2] - line[i - 4], line[i - 3] - line[i - 5]);
    const b = Math.atan2(line[i] - line[i - 2], line[i + 1] - line[i - 1]);
    const turn = Math.abs(angleDelta(a, b));
    const len =
      (Math.hypot(line[i] - line[i - 2], line[i + 1] - line[i - 1]) +
        Math.hypot(line[i - 2] - line[i - 4], line[i - 1] - line[i - 3])) /
      2;
    if (turn > 1e-6) min = Math.min(min, len / turn);
  }
  return min;
}

/**
 * Bogen zwischen zwei Spuren: probiert weitere und engere Tangenten, bis der Radius nirgends unter `minimum` fällt
 * (spitze Abzweige würden sonst Schleifen bekommen).
 */
export function smoothBend(
  ax: number,
  ay: number,
  adx: number,
  ady: number,
  bx: number,
  by: number,
  bdx: number,
  bdy: number,
  minimum = 3,
): number[] {
  let best: number[] = [];
  let bestRadius = -1;
  for (const k of [1, 0.85, 0.7, 0.55, 0.4]) {
    const line = quinticBend(ax, ay, adx, ady, bx, by, bdx, bdy, k);
    const radius = minRadius(line);
    if (radius >= minimum) return line;
    if (radius > bestRadius) {
      bestRadius = radius;
      best = line;
    }
  }
  return best;
}

/**
 * Rundet die Ecken eines Linienzugs: An jedem inneren Punkt mit Richtungswechsel ersetzt ein Bogen die Ecke; er beginnt
 * `radius * tan(Winkel/2)` davor (höchstens 45 % der anliegenden Strecken). Anfang und Ende bleiben.
 */
export function filletLine(line: readonly number[], radius: number): number[] {
  const n = line.length / 2;
  if (n < 3) return [...line];
  const out: number[] = [line[0], line[1]];
  // Richtung und Länge jeder Strecke.
  const len: number[] = [];
  const dirs: [number, number][] = [];
  for (let i = 0; i < n - 1; i++) {
    const dx = line[i * 2 + 2] - line[i * 2];
    const dy = line[i * 2 + 3] - line[i * 2 + 1];
    const l = Math.hypot(dx, dy);
    len.push(l);
    dirs.push(l > 1e-9 ? [dx / l, dy / l] : [1, 0]);
  }
  for (let i = 1; i < n - 1; i++) {
    const [ix, iy] = dirs[i - 1];
    const [ox, oy] = dirs[i];
    const turn = Math.abs(angleDelta(Math.atan2(iy, ix), Math.atan2(oy, ox)));
    const px = line[i * 2];
    const py = line[i * 2 + 1];
    if (turn < 0.04 || turn > 2.6) {
      out.push(px, py);
      continue;
    }
    const want = radius * Math.tan(turn / 2);
    const reachIn = len[i - 1] * (i === 1 ? 0.9 : 0.45);
    const reachOut = len[i] * (i === n - 2 ? 0.9 : 0.45);
    const t = Math.min(want, reachIn, reachOut);
    const bend = quinticBend(px - ix * t, py - iy * t, ix, iy, px + ox * t, py + oy * t, ox, oy, 1);
    for (let k = 0; k < bend.length; k++) out.push(bend[k]);
  }
  out.push(line[(n - 1) * 2], line[(n - 1) * 2 + 1]);
  return dedupe(out);
}

/** Entfernt Punkte, die (fast) auf dem Vorgänger liegen. */
function dedupe(line: readonly number[]): number[] {
  const out: number[] = [line[0], line[1]];
  for (let i = 2; i < line.length; i += 2) {
    if (Math.hypot(line[i] - out[out.length - 2], line[i + 1] - out[out.length - 1]) > 1e-3)
      out.push(line[i], line[i + 1]);
  }
  return out;
}

/** Schneidet `from` Meter am Anfang und `to` Meter am Ende ab (Punkte genau auf der Linie). */
export function cutLine(poly: Polyline, from: number, to: number): number[] {
  const total = poly.length;
  let a = Math.max(0, from);
  let b = Math.min(total, total - to);
  if (b - a < 0.5) {
    // Zu kurz: gleichmäßig von beiden Seiten weniger abschneiden.
    const keep = Math.min(total, 0.5);
    const mid = (a + b) / 2;
    a = Math.max(0, Math.min(total - keep, mid - keep / 2));
    b = a + keep;
  }
  const out: number[] = [];
  const p: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  poly.at(a, p);
  out.push(p.x, p.y);
  for (let i = 1; i < poly.cum.length - 1; i++) {
    if (poly.cum[i] > a + 1e-3 && poly.cum[i] < b - 1e-3) out.push(poly.points[i * 2], poly.points[i * 2 + 1]);
  }
  poly.at(b, p);
  out.push(p.x, p.y);
  return out;
}

/**
 * Linienzug einer Fahrspur mit stetiger Fahrtrichtung: Um jeden Knick wird die Richtung über ein kurzes Stück
 * übergeblendet (auf langen Geraden bleibt sie die der Strecke), dazu Krümmung und Kurventempo je Meter.
 */
export class LanePath extends Polyline {
  private readonly sdx: number[] = [];
  private readonly sdy: number[] = [];
  private readonly blendHalf: number[] = [];
  /** Krümmung (1/m, links positiv) und erlaubtes Tempo je Meter Bogenlänge. */
  readonly kappa: Float32Array;
  readonly limit: Float32Array;

  constructor(points: readonly number[]) {
    super(points);
    for (let i = 0; i + 1 < this.cum.length; i++) {
      const l = this.cum[i + 1] - this.cum[i] || 1e-9;
      this.sdx.push((points[i * 2 + 2] - points[i * 2]) / l);
      this.sdy.push((points[i * 2 + 3] - points[i * 2 + 1]) / l);
      this.blendHalf.push(Math.min(0.9, l * 0.5));
    }
    const count = Math.max(2, Math.ceil(this.length) + 1);
    this.kappa = new Float32Array(count);
    this.limit = new Float32Array(count);
    const a: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
    const b: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
    for (let i = 0; i < count; i++) {
      const s = Math.min(this.length, i);
      const h = 0.75;
      const s0 = Math.max(0, s - h);
      const s1 = Math.min(this.length, s + h);
      if (s1 - s0 < 1e-6) continue;
      this.at(s0, a);
      this.at(s1, b);
      this.kappa[i] = angleDelta(Math.atan2(a.dy, a.dx), Math.atan2(b.dy, b.dx)) / (s1 - s0);
    }
    // Tempo aus der größten Krümmung im Umkreis von 2 m (ein Fahrzeug ist keine Linie).
    for (let i = 0; i < count; i++) {
      let worst = 0;
      for (let j = Math.max(0, i - 2); j <= Math.min(count - 1, i + 2); j++)
        worst = Math.max(worst, Math.abs(this.kappa[j]));
      this.limit[i] = worst < 0.004 ? NO_LIMIT : Math.min(NO_LIMIT, Math.sqrt(LATERAL_ACCEL / worst));
    }
  }

  override at(s: number, out: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 }): LinePoint {
    const n = this.cum.length;
    if (n < 2) return super.at(s, out);
    const t = Math.max(0, Math.min(this.length, s));
    let lo = 0;
    let hi = n - 1;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if (this.cum[mid] <= t) lo = mid;
      else hi = mid;
    }
    const p = this.points;
    const len = this.cum[hi] - this.cum[lo] || 1e-9;
    const u = t - this.cum[lo];
    const f = u / len;
    out.x = p[lo * 2] + (p[hi * 2] - p[lo * 2]) * f;
    out.y = p[lo * 2 + 1] + (p[hi * 2 + 1] - p[lo * 2 + 1]) * f;
    let dx = this.sdx[lo];
    let dy = this.sdy[lo];
    const h = this.blendHalf[lo];
    if (lo > 0 && u < h) {
      const w = 0.5 + (0.5 * u) / h;
      dx = dx * w + this.sdx[lo - 1] * (1 - w);
      dy = dy * w + this.sdy[lo - 1] * (1 - w);
    } else if (hi < n - 1 && len - u < h) {
      const w = 0.5 + (0.5 * (len - u)) / h;
      dx = dx * w + this.sdx[hi] * (1 - w);
      dy = dy * w + this.sdy[hi] * (1 - w);
    }
    const l = Math.hypot(dx, dy) || 1;
    out.dx = dx / l;
    out.dy = dy / l;
    return out;
  }

  /** Krümmung bei s (1/m, links positiv). */
  curvatureAt(s: number): number {
    const f = Math.max(0, Math.min(this.kappa.length - 1, s));
    const i = Math.min(this.kappa.length - 2, Math.floor(f));
    return this.kappa[i] + (this.kappa[i + 1] - this.kappa[i]) * (f - i);
  }

  /** Tempo, das die Kurve bei s erlaubt (m/s). */
  limitAt(s: number): number {
    return this.limit[Math.max(0, Math.min(this.limit.length - 1, Math.round(s)))];
  }
}
