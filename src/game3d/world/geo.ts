// Kleine 2D-Geometrie für den Kiez: Ringe (flache Zahlenfolgen [x0, y0, x1, y1, …] in Metern, x nach Osten, y nach
// Norden), Punkt-in-Fläche, Abstände und Gitter zum schnellen Suchen. Außenringe laufen gegen den Uhrzeigersinn,
// Löcher im Uhrzeigersinn: Rechts von der Laufrichtung ist also immer „draußen“.

export type Ring = readonly number[];

export interface Area {
  ring: Ring;
  holes?: readonly Ring[];
}

export const ringSize = (ring: Ring) => ring.length / 2;

/** Fläche mit Vorzeichen: positiv gegen den Uhrzeigersinn. */
export function ringArea(ring: Ring): number {
  let sum = 0;
  const n = ringSize(ring);
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    sum += ring[i * 2] * ring[j * 2 + 1] - ring[j * 2] * ring[i * 2 + 1];
  }
  return sum / 2;
}

export function ringCentroid(ring: Ring): { x: number; y: number } {
  let sx = 0;
  let sy = 0;
  let a = 0;
  const n = ringSize(ring);
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const cross = ring[i * 2] * ring[j * 2 + 1] - ring[j * 2] * ring[i * 2 + 1];
    sx += (ring[i * 2] + ring[j * 2]) * cross;
    sy += (ring[i * 2 + 1] + ring[j * 2 + 1]) * cross;
    a += cross;
  }
  if (Math.abs(a) < 1e-9) return { x: ring[0], y: ring[1] };
  return { x: sx / (3 * a), y: sy / (3 * a) };
}

export function ringBounds(ring: Ring): { x0: number; y0: number; x1: number; y1: number } {
  let x0 = Number.POSITIVE_INFINITY;
  let y0 = Number.POSITIVE_INFINITY;
  let x1 = Number.NEGATIVE_INFINITY;
  let y1 = Number.NEGATIVE_INFINITY;
  for (let i = 0; i < ring.length; i += 2) {
    x0 = Math.min(x0, ring[i]);
    x1 = Math.max(x1, ring[i]);
    y0 = Math.min(y0, ring[i + 1]);
    y1 = Math.max(y1, ring[i + 1]);
  }
  return { x0, y0, x1, y1 };
}

export function pointInRing(x: number, y: number, ring: Ring): boolean {
  let inside = false;
  const n = ringSize(ring);
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const xi = ring[i * 2];
    const yi = ring[i * 2 + 1];
    const xj = ring[j * 2];
    const yj = ring[j * 2 + 1];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

export function pointInArea(x: number, y: number, area: Area): boolean {
  if (!pointInRing(x, y, area.ring)) return false;
  if (area.holes) for (const hole of area.holes) if (pointInRing(x, y, hole)) return false;
  return true;
}

/** Abstand eines Punktes zur Strecke a–b, dazu der Anteil t (0 bei a, 1 bei b) des nächsten Punktes. */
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
  const t = len2 < 1e-12 ? 0 : Math.min(1, Math.max(0, ((px - ax) * dx + (py - ay) * dy) / len2));
  const cx = ax + dx * t;
  const cy = ay + dy * t;
  return { d: Math.hypot(px - cx, py - cy), t };
}

/** Länge einer Linie. */
export function lineLength(line: Ring): number {
  let sum = 0;
  for (let i = 2; i < line.length; i += 2) sum += Math.hypot(line[i] - line[i - 2], line[i + 1] - line[i - 1]);
  return sum;
}

/** Punkt und Richtung auf einer Linie nach s Metern. */
export function pointAlong(line: Ring, s: number): { x: number; y: number; dx: number; dy: number } {
  let rest = s;
  for (let i = 2; i < line.length; i += 2) {
    const ax = line[i - 2];
    const ay = line[i - 1];
    const dx = line[i] - ax;
    const dy = line[i + 1] - ay;
    const len = Math.hypot(dx, dy);
    if (len < 1e-9) continue;
    if (rest <= len || i === line.length - 2) {
      const t = Math.min(1, rest / len);
      return { x: ax + dx * t, y: ay + dy * t, dx: dx / len, dy: dy / len };
    }
    rest -= len;
  }
  return { x: line[0], y: line[1], dx: 1, dy: 0 };
}

/**
 * Gitter über Flächen: findet schnell die Fläche, in der ein Punkt liegt. Für Gebäude (welches Haus steht hier?) und
 * Gehwege (stehe ich auf dem Bordstein?).
 */
export class AreaIndex<T extends Area> {
  private readonly cells = new Map<number, number[]>();

  constructor(
    readonly items: readonly T[],
    private readonly cell = 16,
  ) {
    items.forEach((item, index) => {
      const b = ringBounds(item.ring);
      for (let cy = Math.floor(b.y0 / cell); cy <= Math.floor(b.y1 / cell); cy++) {
        for (let cx = Math.floor(b.x0 / cell); cx <= Math.floor(b.x1 / cell); cx++) {
          const key = this.key(cx, cy);
          const list = this.cells.get(key);
          if (list) list.push(index);
          else this.cells.set(key, [index]);
        }
      }
    });
  }

  private key(cx: number, cy: number): number {
    return (cx + 4096) * 8192 + (cy + 4096);
  }

  /** Index der ersten Fläche, die den Punkt enthält (ohne skip), sonst -1. */
  find(x: number, y: number, skip = -1): number {
    const list = this.cells.get(this.key(Math.floor(x / this.cell), Math.floor(y / this.cell)));
    if (!list) return -1;
    for (const index of list) {
      if (index !== skip && pointInArea(x, y, this.items[index])) return index;
    }
    return -1;
  }
}

export interface Segment {
  ax: number;
  ay: number;
  bx: number;
  by: number;
  /** Frei belegbar: Index des Gebäudes oder der Straße. */
  ref: number;
  /**
   * Höhe der Oberkante über dem Boden an dieser Stelle (Meter, absolut in der Szene). Ohne Angabe ist die Strecke
   * unendlich hoch (Hauswand): Der Spieler kommt weder darüber noch darauf. Bänke, Kübel und Kisten haben eine Höhe,
   * über die man springen kann (engine/body.ts).
   */
  top?: number;
  /** Art des Hindernisses (Bank, Tonne …), nur zur Auskunft in Tests und Proben. */
  kind?: string;
}

/** Gitter über Strecken: nächste Straße zu einem Punkt, Wände in der Nähe des Spielers. */
export class SegmentGrid {
  private readonly cells = new Map<number, Segment[]>();

  constructor(private readonly cell = 12) {}

  private key(cx: number, cy: number): number {
    return (cx + 4096) * 8192 + (cy + 4096);
  }

  add(segment: Segment): void {
    const x0 = Math.floor(Math.min(segment.ax, segment.bx) / this.cell);
    const x1 = Math.floor(Math.max(segment.ax, segment.bx) / this.cell);
    const y0 = Math.floor(Math.min(segment.ay, segment.by) / this.cell);
    const y1 = Math.floor(Math.max(segment.ay, segment.by) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const key = this.key(cx, cy);
        const list = this.cells.get(key);
        if (list) list.push(segment);
        else this.cells.set(key, [segment]);
      }
    }
  }

  /** Nimmt eine Strecke wieder heraus (dieselbe Instanz, die `add` bekommen hat). */
  remove(segment: Segment): void {
    const x0 = Math.floor(Math.min(segment.ax, segment.bx) / this.cell);
    const x1 = Math.floor(Math.max(segment.ax, segment.bx) / this.cell);
    const y0 = Math.floor(Math.min(segment.ay, segment.by) / this.cell);
    const y1 = Math.floor(Math.max(segment.ay, segment.by) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const list = this.cells.get(this.key(cx, cy));
        const at = list?.indexOf(segment) ?? -1;
        if (list && at >= 0) list.splice(at, 1);
      }
    }
  }

  addRing(ring: Ring, ref: number): void {
    const n = ringSize(ring);
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      this.add({ ax: ring[i * 2], ay: ring[i * 2 + 1], bx: ring[j * 2], by: ring[j * 2 + 1], ref });
    }
  }

  addLine(line: Ring, ref: number): void {
    for (let i = 2; i < line.length; i += 2) {
      this.add({ ax: line[i - 2], ay: line[i - 1], bx: line[i], by: line[i + 1], ref });
    }
  }

  /** Ruft visit für jede Strecke auf, die näher als radius am Punkt liegen könnte (Strecken können doppelt kommen). */
  near(x: number, y: number, radius: number, visit: (segment: Segment) => void): void {
    const x0 = Math.floor((x - radius) / this.cell);
    const x1 = Math.floor((x + radius) / this.cell);
    const y0 = Math.floor((y - radius) / this.cell);
    const y1 = Math.floor((y + radius) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const list = this.cells.get(this.key(cx, cy));
        if (list) for (const segment of list) visit(segment);
      }
    }
  }

  /** Nächste Strecke innerhalb von radius (ohne Strecken mit ref === skip), sonst null. */
  nearest(x: number, y: number, radius: number, skip = -1): { segment: Segment; d: number; t: number } | null {
    let best: { segment: Segment; d: number; t: number } | null = null;
    this.near(x, y, radius, (segment) => {
      if (segment.ref === skip) return;
      const hit = segmentDistance(x, y, segment.ax, segment.ay, segment.bx, segment.by);
      if (hit.d <= radius && (!best || hit.d < best.d)) best = { segment, d: hit.d, t: hit.t };
    });
    return best;
  }
}

/**
 * Rückt die Kanten eines Rings nach innen, jede um ihren eigenen Betrag (offsets[i] gehört zur Kante von Punkt i zu
 * Punkt i + 1). Damit entstehen Dächer: Straßenseiten weichen zurück, Brandwände bleiben stehen. Liefert null, wenn
 * dabei kein brauchbarer Ring übrig bleibt (zu schmales Haus).
 */
export function insetRing(ring: Ring, offsets: readonly number[]): number[] | null {
  const n = ringSize(ring);
  if (n < 3) return null;
  // Normale nach innen je Kante (links von der Laufrichtung).
  const nx: number[] = [];
  const ny: number[] = [];
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const dx = ring[j * 2] - ring[i * 2];
    const dy = ring[j * 2 + 1] - ring[i * 2 + 1];
    const len = Math.hypot(dx, dy) || 1;
    nx.push(-dy / len);
    ny.push(dx / len);
  }
  const out: number[] = [];
  const limit = Math.max(...offsets) * 3 + 0.01;
  for (let i = 0; i < n; i++) {
    const prev = (i + n - 1) % n;
    const px = ring[i * 2];
    const py = ring[i * 2 + 1];
    // Schnittpunkt der beiden verschobenen Kanten: p + a * n_prev + b * n_i mit den Bedingungen
    // (q - p) · n_prev = offsets[prev] und (q - p) · n_i = offsets[i].
    const dot = nx[prev] * nx[i] + ny[prev] * ny[i];
    const det = 1 - dot * dot;
    let qx: number;
    let qy: number;
    if (det < 0.02) {
      // Fast gerade weiter: einfach um das Mittel verschieben.
      const d = (offsets[prev] + offsets[i]) / 2;
      const mx = nx[prev] + nx[i];
      const my = ny[prev] + ny[i];
      const ml = Math.hypot(mx, my) || 1;
      qx = px + (mx / ml) * d;
      qy = py + (my / ml) * d;
    } else {
      const a = (offsets[prev] - offsets[i] * dot) / det;
      const b = (offsets[i] - offsets[prev] * dot) / det;
      qx = px + nx[prev] * a + nx[i] * b;
      qy = py + ny[prev] * a + ny[i] * b;
    }
    const moved = Math.hypot(qx - px, qy - py);
    if (moved > limit) {
      qx = px + ((qx - px) / moved) * limit;
      qy = py + ((qy - py) / moved) * limit;
    }
    out.push(qx, qy);
  }
  // Brauchbar nur, wenn keine Kante umgeklappt ist und genug Fläche bleibt.
  const before = ringArea(ring);
  const after = ringArea(out);
  if (Math.sign(after) !== Math.sign(before) || Math.abs(after) < Math.abs(before) * 0.12) return null;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const dx = ring[j * 2] - ring[i * 2];
    const dy = ring[j * 2 + 1] - ring[i * 2 + 1];
    const ex = out[j * 2] - out[i * 2];
    const ey = out[j * 2 + 1] - out[i * 2 + 1];
    if (dx * ex + dy * ey < 0) return null;
  }
  return out;
}
