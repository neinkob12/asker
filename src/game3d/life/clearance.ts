// Platz auf der Fahrbahn für die Kreuzungsbögen: Die Bögen (curves.ts) verbinden Spurenden glatt, schneiden dabei aber die
// Ecken der Kreuzung, und ein Auto mit Länge und Breite ragt dann über den Bordstein. Hier wird ein Bogen so weit nach außen
// geschoben (wie ein Fahrer, der weit ausholt), bis die Ecken der Karosserie auf der Fahrbahn bleiben. Die Fahrbahn ist wie
// in den Daten (tools/build-kiez.py) die Vereinigung der Straßenbänder (Mittellinie ± halbe Breite). Reine Rechnung.

import type { KiezRoad } from '../world/types';
import { minRadius, quinticBend, smoothBend } from './curves';

/** Straßenarten, aus denen die Fahrbahnen der Blöcke geschnitten sind (wie CAR_CLASSES in build-kiez.py). */
const CARRIAGEWAY: ReadonlySet<string> = new Set([
  'primary',
  'secondary',
  'tertiary',
  'residential',
  'living_street',
  'service',
]);

export interface Roadway {
  /** Tiefe im Straßenband: positiv auf der Fahrbahn (Abstand zum Rand), negativ daneben (Abstand zur Fahrbahn). */
  depth(x: number, y: number): number;
}

const CELL = 16;

export function createRoadway(roads: readonly KiezRoad[]): Roadway {
  interface Segment {
    ax: number;
    ay: number;
    bx: number;
    by: number;
    half: number;
  }
  const cells = new Map<number, Segment[]>();
  const key = (cx: number, cy: number) => (cx + 4096) * 8192 + (cy + 4096);
  let reach = 0;
  for (const road of roads) {
    if (!CARRIAGEWAY.has(road.class)) continue;
    const half = road.width / 2;
    reach = Math.max(reach, half);
    for (let i = 0; i + 3 < road.line.length; i += 2) {
      const segment = { ax: road.line[i], ay: road.line[i + 1], bx: road.line[i + 2], by: road.line[i + 3], half };
      const x0 = Math.floor((Math.min(segment.ax, segment.bx) - half) / CELL);
      const x1 = Math.floor((Math.max(segment.ax, segment.bx) + half) / CELL);
      const y0 = Math.floor((Math.min(segment.ay, segment.by) - half) / CELL);
      const y1 = Math.floor((Math.max(segment.ay, segment.by) + half) / CELL);
      for (let cy = y0; cy <= y1; cy++) {
        for (let cx = x0; cx <= x1; cx++) {
          const list = cells.get(key(cx, cy));
          if (list) list.push(segment);
          else cells.set(key(cx, cy), [segment]);
        }
      }
    }
  }
  return {
    depth(x, y) {
      const list = cells.get(key(Math.floor(x / CELL), Math.floor(y / CELL)));
      if (!list) return -reach;
      let best = -reach;
      for (const s of list) {
        const dx = s.bx - s.ax;
        const dy = s.by - s.ay;
        const len2 = dx * dx + dy * dy || 1e-9;
        const t = Math.max(0, Math.min(1, ((x - s.ax) * dx + (y - s.ay) * dy) / len2));
        const d = Math.hypot(x - (s.ax + dx * t), y - (s.ay + dy * t));
        best = Math.max(best, s.half - d);
      }
      return best;
    },
  };
}

/** Halbe Länge und Breite des Autos, nach dem die Bögen geräumt werden, und Abstand der Karosserie zum Bordstein. */
const CAR_HL = 2.35;
const CAR_HW = 0.91;
const CURB_MARGIN = 0.12;
const CORNERS: readonly (readonly [number, number])[] = [
  [1, 1],
  [1, -1],
  [-1, 1],
  [-1, -1],
  [0, 1],
  [0, -1],
];

/**
 * Schiebt die inneren Punkte eines Bogens (flache Zahlenfolge) von der Ecke weg, bis die Karosserie auf der Fahrbahn
 * bleibt. Anfang und Ende (die Spurenden) bleiben, die Verschiebung klingt zu ihnen hin ab; geglättet wird nach jedem Schritt.
 */
export function relaxBend(curve: readonly number[], roadway: Roadway, hl = CAR_HL, hw = CAR_HW): number[] {
  const n = curve.length / 2;
  const p = [...curve];
  if (n < 5) return p;
  const eps = 0.15;
  for (let iteration = 0; iteration < 80; iteration++) {
    let violated = false;
    const push: number[] = new Array(n * 2).fill(0);
    for (let i = 2; i < n - 2; i++) {
      let hx = p[(i + 1) * 2] - p[(i - 1) * 2];
      let hy = p[(i + 1) * 2 + 1] - p[(i - 1) * 2 + 1];
      const len = Math.hypot(hx, hy) || 1;
      hx /= len;
      hy /= len;
      let worst = 0;
      let wx = 0;
      let wy = 0;
      for (const [sx, sy] of CORNERS) {
        const x = p[i * 2] + hx * hl * sx + hy * (hw + CURB_MARGIN) * sy;
        const y = p[i * 2 + 1] + hy * hl * sx - hx * (hw + CURB_MARGIN) * sy;
        const depth = roadway.depth(x, y);
        if (depth < worst) {
          const gx = (roadway.depth(x + eps, y) - roadway.depth(x - eps, y)) / (2 * eps);
          const gy = (roadway.depth(x, y + eps) - roadway.depth(x, y - eps)) / (2 * eps);
          const g = Math.hypot(gx, gy);
          if (g > 1e-6) {
            worst = depth;
            wx = gx / g;
            wy = gy / g;
          }
        }
      }
      if (worst < 0) {
        violated = true;
        push[i * 2] = wx * -worst;
        push[i * 2 + 1] = wy * -worst;
      }
    }
    if (!violated) break;
    // Die Verschiebung verteilt sich auf die Nachbarn (Dreiecksgewicht), damit der Bogen glatt bleibt; zu den Enden
    // hin klingt sie ab.
    const moved: number[] = new Array(n * 2).fill(0);
    for (let i = 2; i < n - 2; i++) {
      if (push[i * 2] === 0 && push[i * 2 + 1] === 0) continue;
      for (let k = -3; k <= 3; k++) {
        const j = i + k;
        if (j < 2 || j > n - 3) continue;
        const w = (4 - Math.abs(k)) / 4;
        // Der größte Schub gewinnt (nicht die Summe), sonst schiebt ein Nachbar doppelt.
        if (Math.abs(push[i * 2] * w) > Math.abs(moved[j * 2])) moved[j * 2] = push[i * 2] * w;
        if (Math.abs(push[i * 2 + 1] * w) > Math.abs(moved[j * 2 + 1])) moved[j * 2 + 1] = push[i * 2 + 1] * w;
      }
    }
    for (let i = 2; i < n - 2; i++) {
      const fade = Math.min(1, Math.min(i - 1, n - 2 - i) / 3);
      p[i * 2] += moved[i * 2] * fade * 1.1;
      p[i * 2 + 1] += moved[i * 2 + 1] * fade * 1.1;
    }
  }
  return p;
}

/** Kleinste Tiefe (negativ: über den Rand) der Karosserie-Punkte eines Autos entlang eines Bogens. */
export function bendRoom(curve: readonly number[], roadway: Roadway, hl = CAR_HL, hw = CAR_HW): number {
  const n = curve.length / 2;
  let room = Number.POSITIVE_INFINITY;
  for (let i = 1; i < n - 1; i++) {
    let hx = curve[(i + 1) * 2] - curve[(i - 1) * 2];
    let hy = curve[(i + 1) * 2 + 1] - curve[(i - 1) * 2 + 1];
    const len = Math.hypot(hx, hy) || 1;
    hx /= len;
    hy /= len;
    for (const [sx, sy] of CORNERS) {
      const x = curve[i * 2] + hx * hl * sx + hy * hw * sy;
      const y = curve[i * 2 + 1] + hy * hl * sx - hx * hw * sy;
      room = Math.min(room, roadway.depth(x, y));
    }
  }
  return room;
}

/**
 * Bogen von einem Spurende zum nächsten Spuranfang, der die Kreuzung möglichst weit ausfährt: Von mehreren Tangentenlängen
 * gilt die erste (runde) mit genug Platz, sonst die mit dem meisten; was dann noch am Rand streift, schiebt `relaxBend` fort.
 */
export function bendWithRoom(
  ax: number,
  ay: number,
  adx: number,
  ady: number,
  bx: number,
  by: number,
  bdx: number,
  bdy: number,
  roadway: Roadway,
  minimum = 3,
): number[] {
  let best = smoothBend(ax, ay, adx, ady, bx, by, bdx, bdy, minimum);
  let bestRoom = bendRoom(best, roadway);
  if (bestRoom >= CURB_MARGIN) return best;
  for (const k of [1.3, 1.6, 0.85, 0.7, 0.55]) {
    const line = quinticBend(ax, ay, adx, ady, bx, by, bdx, bdy, k);
    if (minRadius(line) < minimum) continue;
    const room = bendRoom(line, roadway);
    if (room > bestRoom) {
      best = line;
      bestRoom = room;
      if (room >= CURB_MARGIN) break;
    }
  }
  return relaxBend(best, roadway);
}
