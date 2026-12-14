// Körper als gedrehte Rechtecke (Mitte, Richtung, halbe Länge und Breite) und die Prüfung, ob sich zwei überlappen.
// Reine Mathematik in Daten-Koordinaten; benutzt vom Verkehr (Hindernisse), von der Bahn (Lichtraum) und von der
// strengen Probe (`strictProbe.ts`).

export interface Box {
  x: number;
  y: number;
  /** Einheitsvektor der Längsachse. */
  dx: number;
  dy: number;
  hl: number;
  hw: number;
  /** Gleicher Besitzer (Teile eines Busses oder Zuges) überlappen sich nicht gegenseitig. */
  owner: number;
  tag: string;
}

/** Tiefe, mit der sich zwei gedrehte Rechtecke überlappen (0: keine Überlappung). */
export function overlapDepth(a: Box, b: Box): number {
  let min = Number.POSITIVE_INFINITY;
  for (let k = 0; k < 4; k++) {
    const o = k < 2 ? a : b;
    const ax = k % 2 === 0 ? o.dx : -o.dy;
    const ay = k % 2 === 0 ? o.dy : o.dx;
    const ca = a.x * ax + a.y * ay;
    const ra = a.hl * Math.abs(a.dx * ax + a.dy * ay) + a.hw * Math.abs(-a.dy * ax + a.dx * ay);
    const cb = b.x * ax + b.y * ay;
    const rb = b.hl * Math.abs(b.dx * ax + b.dy * ay) + b.hw * Math.abs(-b.dy * ax + b.dx * ay);
    const d = Math.min(ca + ra, cb + rb) - Math.max(ca - ra, cb - rb);
    if (d <= 0) return 0;
    if (d < min) min = d;
  }
  return min;
}

/** Ein Rechteck aus Mitte, Winkel und Maßen. */
export function boxAt(x: number, y: number, heading: number, hl: number, hw: number, tag = '', owner = 0): Box {
  return { x, y, dx: Math.cos(heading), dy: Math.sin(heading), hl, hw, owner, tag };
}
