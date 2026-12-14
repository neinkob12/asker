// Stöße des Spielerautos (reine Mathematik ohne three.js, getestet): Das Auto ist ein gedrehtes Rechteck. Es wird aus
// Wänden (Strecken im SegmentGrid der Welt), aus anderen Fahrzeugen (gedrehte Rechtecke) und aus Leuten (Kreise) heraus-
// geschoben; wer schnell genug auf eine Person trifft, schiebt sie nicht, sondern wirft sie um (das erledigt das Leben,
// siehe life/fights.ts). Der Stoß nimmt dem Auto Tempo, dreht es leicht und meldet seine Stärke fürs Rütteln der Kamera.

import { type Body, type DynamicColliders, pushFromBox } from '../engine/colliders';
import type { SegmentGrid } from '../world/geo';
import { type CarState, setWorldVelocity, worldVelocity } from './model';

export interface BoxShape {
  x: number;
  y: number;
  heading: number;
  /** Halbe Länge (längs heading) und halbe Breite. */
  hx: number;
  hz: number;
}

/** Wie das Rechteck bewegt werden muss, um frei zu stehen; (nx, ny) zeigt vom Hindernis zum Rechteck. */
export interface Hit {
  dx: number;
  dy: number;
  nx: number;
  ny: number;
  depth: number;
}

interface Axis {
  x: number;
  y: number;
}

function boxExtent(box: BoxShape, axis: Axis): { c: number; r: number } {
  const cos = Math.cos(box.heading);
  const sin = Math.sin(box.heading);
  const c = box.x * axis.x + box.y * axis.y;
  const r = box.hx * Math.abs(cos * axis.x + sin * axis.y) + box.hz * Math.abs(-sin * axis.x + cos * axis.y);
  return { c, r };
}

/** Kleinste Überdeckung über alle Achsen; `project(axis)` liefert das Intervall des anderen Körpers. */
function separate(
  box: BoxShape,
  axes: readonly Axis[],
  project: (axis: Axis) => { min: number; max: number },
): Hit | null {
  let best: Hit | null = null;
  for (const axis of axes) {
    const mine = boxExtent(box, axis);
    const other = project(axis);
    // Wie weit das Rechteck zurück (−Achse) oder vor (+Achse) müsste, um frei zu sein.
    const back = mine.c + mine.r - other.min;
    const forth = other.max - (mine.c - mine.r);
    if (back <= 0 || forth <= 0) return null;
    const depth = Math.min(back, forth);
    if (!best || depth < best.depth) {
      const sign = back < forth ? -1 : 1;
      best = { dx: axis.x * sign * depth, dy: axis.y * sign * depth, nx: axis.x * sign, ny: axis.y * sign, depth };
    }
  }
  return best;
}

const boxAxes = (box: BoxShape): Axis[] => {
  const cos = Math.cos(box.heading);
  const sin = Math.sin(box.heading);
  return [
    { x: cos, y: sin },
    { x: -sin, y: cos },
  ];
};

/** Rechteck gegen eine Strecke (Wand, Laterne, Seite eines parkenden Autos). */
export function boxVsSegment(box: BoxShape, ax: number, ay: number, bx: number, by: number): Hit | null {
  const len = Math.hypot(bx - ax, by - ay);
  const axes = boxAxes(box);
  if (len > 1e-6) axes.push({ x: -(by - ay) / len, y: (bx - ax) / len });
  return separate(box, axes, (axis) => {
    const a = ax * axis.x + ay * axis.y;
    const b = bx * axis.x + by * axis.y;
    return { min: Math.min(a, b), max: Math.max(a, b) };
  });
}

/** Rechteck gegen ein anderes Rechteck (Auto, Bus, Bahn). */
export function boxVsBox(box: BoxShape, other: BoxShape): Hit | null {
  const axes = [...boxAxes(box), ...boxAxes(other)];
  return separate(box, axes, (axis) => {
    const e = boxExtent(other, axis);
    return { min: e.c - e.r, max: e.c + e.r };
  });
}

/** Rechteck gegen einen Kreis (Person, Poller). */
export function boxVsCircle(box: BoxShape, cx: number, cy: number, r: number): Hit | null {
  const push = pushFromBox(cx, cy, r, box);
  if (push.dx === 0 && push.dy === 0) return null;
  return { dx: -push.dx, dy: -push.dy, nx: -push.nx, ny: -push.ny, depth: Math.hypot(push.dx, push.dy) };
}

export interface DriveWorld {
  walls: SegmentGrid;
  dynamic?: DynamicColliders;
  /** Das eigene Auto trägt sich in `dynamic` ein; diese Kennung wird übersprungen. */
  skipId?: number;
  /** Sind Leute (Kreise) fest? Ab Stoßtempo nicht: Dort werfen sie sich um (Leben). */
  solidCircles: boolean;
  /** Halbe Kantenlänge des befahrbaren Quadrats. */
  half: number;
}

export interface CrashResult {
  /** Stärke des stärksten Stoßes (Tempo gegen die Fläche, m/s); 0: nichts berührt. */
  impact: number;
  /** Anzahl der Berührungen. */
  hits: number;
  /** Letzter berührter Körper (Fahrzeug, Person), sonst null. */
  body: Body | null;
}

/** So viel vom Tempo gegen die Fläche federt zurück, und so viel Tempo entlang der Fläche geht verloren. */
const BOUNCE = 0.18;
const SCRAPE = 0.06;
/** Wie stark ein Stoß außerhalb der Mitte das Auto dreht (rad/s je m/s Stoßtempo) und der größte Dreh dadurch. */
const SPIN = 0.07;
const SPIN_MAX = 1.1;

const shapeOf = (s: CarState, hx: number, hz: number): BoxShape => ({ x: s.x, y: s.y, heading: s.heading, hx, hz });

/**
 * Holt das Auto aus allen Hindernissen und gibt dem Stoß eine Antwort: Es wird entlang der Fläche herausgeschoben, das
 * Tempo gegen die Fläche federt etwas zurück (Rest geht verloren), ein Stoß neben der Mitte dreht das Auto an.
 */
export function resolveCar(s: CarState, hx: number, hz: number, world: DriveWorld): CrashResult {
  const result: CrashResult = { impact: 0, hits: 0, body: null };
  const reach = Math.hypot(hx, hz) + 0.3;
  for (let pass = 0; pass < 4; pass++) {
    let moved = false;
    const apply = (hit: Hit, body: Body | null) => {
      const box = shapeOf(s, hx, hz);
      s.x += hit.dx;
      s.y += hit.dy;
      moved = true;
      result.hits++;
      if (body) result.body = body;
      // Tempo gegen die Fläche (nx, ny zeigt vom Hindernis weg).
      const w = worldVelocity(s);
      const closing = -(w.vx * hit.nx + w.vy * hit.ny);
      if (closing <= 0) return;
      const vx = w.vx + hit.nx * closing * (1 + BOUNCE);
      const vy = w.vy + hit.ny * closing * (1 + BOUNCE);
      // Entlang der Fläche geht etwas Tempo verloren (Schrammen).
      const along = vx * -hit.ny + vy * hit.nx;
      const keepX = vx - -hit.ny * along * SCRAPE;
      const keepY = vy - hit.nx * along * SCRAPE;
      setWorldVelocity(s, keepX, keepY);
      // Drehen: Der Stoß greift an der Ecke an, die am tiefsten in der Fläche steckt.
      const cos = Math.cos(box.heading);
      const sin = Math.sin(box.heading);
      let qx = 0;
      let qy = 0;
      let deepest = Number.POSITIVE_INFINITY;
      for (const [lx, lz] of [
        [hx, hz],
        [hx, -hz],
        [-hx, hz],
        [-hx, -hz],
      ]) {
        const px = lx * cos - lz * sin;
        const py = lx * sin + lz * cos;
        const d = px * hit.nx + py * hit.ny;
        if (d < deepest) {
          deepest = d;
          qx = px;
          qy = py;
        }
      }
      const lever = qx * hit.ny - qy * hit.nx;
      s.r += Math.max(-SPIN_MAX, Math.min(SPIN_MAX, lever * closing * SPIN));
      result.impact = Math.max(result.impact, closing);
    };

    world.walls.near(s.x, s.y, reach, (segment) => {
      const hit = boxVsSegment(shapeOf(s, hx, hz), segment.ax, segment.ay, segment.bx, segment.by);
      if (hit) apply(hit, null);
    });
    world.dynamic?.near(s.x, s.y, reach + 1, (body) => {
      if (world.skipId !== undefined && body.id === world.skipId) return;
      const hit =
        body.kind === 'box'
          ? boxVsBox(shapeOf(s, hx, hz), body)
          : world.solidCircles
            ? boxVsCircle(shapeOf(s, hx, hz), body.x, body.y, body.r)
            : null;
      if (hit) apply(hit, body);
    });
    if (!moved) break;
  }
  // Rand des Spielfelds.
  const limit = world.half - 3;
  if (Math.abs(s.x) > limit || Math.abs(s.y) > limit) {
    s.x = Math.max(-limit, Math.min(limit, s.x));
    s.y = Math.max(-limit, Math.min(limit, s.y));
    s.u *= 0.5;
    s.v *= 0.5;
  }
  return result;
}
