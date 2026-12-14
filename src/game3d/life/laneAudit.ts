// Prüfung der Spurlage gegen die echte Fahrbahn (Auftrag „Wo die Fahrzeuge fahren“): Wo liegen die Bordsteine
// (Gehweg-Flächen `blocks`), wo stehen die geparkten Autos, wo die Gleise, und passen Spurlinien und Karosserien dazu?
// Reine Rechnung auf den Daten, ohne Browser; benutzt von `laneAudit.test.ts` und vom Labor (`&spuren=1` zeichnet dieselben
// Größen auf den Boden). Alle Maße in Metern.

import { AreaIndex } from '../world/geo';
import type { KiezData } from '../world/types';
import { createRoadway } from './clearance';
import { type Box, overlapDepth } from './flowHarness';
import { Polyline } from './geom';
import { DRIVE_CLASSES, type Lane, type LaneNet, NARROW_SPARE } from './lanes';

/** Ein geparktes Auto für die Prüfung (Mitte, Richtung, halbe Länge und Breite). */
export interface ParkedBox {
  x: number;
  y: number;
  heading: number;
  hx: number;
  hz: number;
}

/** Fahrzeugarten mit halber Länge und halber Breite. */
export const BODY_KINDS = {
  car: { hl: 2.35, hw: 0.91, edge: false },
  van: { hl: 2.7, hw: 1.0, edge: false },
  bike: { hl: 0.9, hw: 0.3, edge: true },
  escooter: { hl: 0.6, hw: 0.28, edge: true },
} as const;
export type BodyKind = keyof typeof BODY_KINDS;

/** Seitlicher Spielraum zu geparkten Autos (Spiegel) und zum Bordstein, den eine Karosserie mindestens braucht. */
export const PARK_CLEARANCE = 0.1;
/** So weit (Meter) darf eine Wagenecke in einem Kreuzungsbogen über den Rand der Fahrbahn streifen. */
export const ARC_GRAZE = 0.25;

export interface AuditOptions {
  /** Seitenversatz von Rädern und Rollern in der Spur (rechts positiv). */
  sideOf?: (lane: Lane, kind: BodyKind) => number;
}

export interface AuditReport {
  /** Spurlinie (Mitte) liegt in einem geparkten Auto (mit 0,3 m Rand). */
  centerInParker: number;
  /** Karosserie je Art schneidet ein geparktes Auto: Paare (Spur, Auto). */
  bodyHitsParker: Record<BodyKind, number>;
  /** Karosserie je Art ragt über den Bordstein (Spuren mit mindestens einer Stelle), Straßenspuren und Bögen getrennt. */
  bodyOverCurb: Record<BodyKind, { lanes: number; arcs: number }>;
  /** Gegenspuren derselben Straße, deren Karosserien (Auto neben Auto) sich überlappen oder keinen Spielraum haben. */
  overlappingLanes: number;
  tightLanes: number;
  /** Straßenspuren, deren Mitte um mehr als 0,3 m von der Mitte ihres freien Streifens abweicht. */
  offCenter: number;
  /** Spuren, die länger als 12 m am Stück im Gleis eines Zuges verlaufen (Kreuzungen sind erlaubt). */
  inRails: number;
  /** Einzelheiten zum Nachlesen: Straße, Spur, Art, Maß. */
  details: string[];
}

interface Road {
  index: number;
  poly: Polyline;
  width: number;
  oneway: boolean;
}

/** Seitliche Lage eines Punktes zur Straßenlinie: rechts positiv, dazu der Abstand zur Linie. */
export function lateralOn(poly: Polyline, x: number, y: number): { lateral: number; s: number } {
  const p = poly.points;
  let best = { d: Number.POSITIVE_INFINITY, lateral: 0, s: 0 };
  for (let i = 0; i + 3 < p.length; i += 2) {
    const ax = p[i];
    const ay = p[i + 1];
    const bx = p[i + 2];
    const by = p[i + 3];
    const dx = bx - ax;
    const dy = by - ay;
    const len2 = dx * dx + dy * dy || 1e-9;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len2));
    const cx = ax + dx * t;
    const cy = ay + dy * t;
    const d = Math.hypot(x - cx, y - cy);
    if (d < best.d) {
      const len = Math.sqrt(len2);
      // Rechts von der Laufrichtung: (dy, -dx).
      const lateral = ((x - cx) * dy - (y - cy) * dx) / len;
      best = { d, lateral, s: poly.cum[i / 2] + t * len };
    }
  }
  return { lateral: best.lateral, s: best.s };
}

/** Rechteck eines geparkten Autos als Box (für `overlapDepth`), ggf. vergrößert. */
export function parkedBox(car: ParkedBox, grow = 0): Box {
  return {
    x: car.x,
    y: car.y,
    dx: Math.cos(car.heading),
    dy: Math.sin(car.heading),
    hl: car.hx + grow,
    hw: car.hz + grow,
    owner: -1,
    tag: 'parked',
  };
}

export function auditLanes(
  data: KiezData,
  net: LaneNet,
  parkedAll: readonly ParkedBox[],
  rails: readonly Polyline[],
  options: AuditOptions = {},
): AuditReport {
  const blocks = new AreaIndex(data.blocks, 24);
  const roadway = createRoadway(data.roads);
  const sideOf = options.sideOf ?? (() => 0);
  // Nur Autos (Zweiräder stehen ohne Kollision und gehören in den Gehweg-Streifen).
  const parked = parkedAll.filter((car) => car.hx > 1.2);
  const parkedBoxes = parked.map((car) => parkedBox(car, PARK_CLEARANCE));
  const roads: (Road | null)[] = data.roads.map((road, index) =>
    DRIVE_CLASSES.has(road.class) && road.line.length >= 4
      ? { index, poly: new Polyline(road.line), width: road.width, oneway: road.oneway === true }
      : null,
  );
  const report: AuditReport = {
    centerInParker: 0,
    bodyHitsParker: { car: 0, van: 0, bike: 0, escooter: 0 },
    bodyOverCurb: {
      car: { lanes: 0, arcs: 0 },
      van: { lanes: 0, arcs: 0 },
      bike: { lanes: 0, arcs: 0 },
      escooter: { lanes: 0, arcs: 0 },
    },
    overlappingLanes: 0,
    tightLanes: 0,
    offCenter: 0,
    inRails: 0,
    details: [],
  };
  const name = (lane: Lane) => (lane.road >= 0 ? `${data.roads[lane.road].name ?? lane.road}#${lane.road}` : 'Bogen');

  // Geparkte Autos je Straße und Seite: so tief ragt das innerste Auto in die Fahrbahn (Abstand der Innenkante zur Linie).
  const intrusion = new Map<string, number>();
  for (const car of parked) {
    let best: { road: Road; d: number; lateral: number } | null = null;
    for (const road of roads) {
      if (!road) continue;
      const hit = road.poly.project(car.x, car.y);
      if (hit.d > road.width / 2 + 1.5) continue;
      if (!best || hit.d < best.d) best = { road, d: hit.d, lateral: lateralOn(road.poly, car.x, car.y).lateral };
    }
    if (!best) continue;
    const box = parkedBox(car);
    // Innerste Ecke zur Straßenlinie.
    let inner = Number.POSITIVE_INFINITY;
    for (const [sx, sy] of [
      [1, 1],
      [1, -1],
      [-1, 1],
      [-1, -1],
    ]) {
      const cx = box.x + box.dx * box.hl * sx - box.dy * box.hw * sy;
      const cy = box.y + box.dy * box.hl * sx + box.dx * box.hw * sy;
      inner = Math.min(inner, Math.abs(lateralOn(best.road.poly, cx, cy).lateral));
    }
    const key = `${best.road.index}:${best.lateral >= 0 ? 'r' : 'l'}`;
    intrusion.set(key, Math.min(intrusion.get(key) ?? Number.POSITIVE_INFINITY, inner));
  }

  const flagged = new Set<string>();
  const pt = { x: 0, y: 0, dx: 1, dy: 0 };
  for (const lane of net.lanes) {
    const length = lane.poly.length;
    const steps = Math.max(1, Math.ceil(length / 0.5));
    const kindsHitCurb = new Set<BodyKind>();
    const kindsHitParker = new Map<BodyKind, Set<number>>();
    const nearCars = (x: number, y: number) => {
      const out: number[] = [];
      for (let i = 0; i < parked.length; i++) {
        if (Math.abs(parked[i].x - x) < 8 && Math.abs(parked[i].y - y) < 8) out.push(i);
      }
      return out;
    };
    let centerHit = false;
    const front = { x: 0, y: 0, dx: 1, dy: 0 };
    const rear = { x: 0, y: 0, dx: 1, dy: 0 };
    for (let k = 0; k <= steps; k++) {
      lane.poly.at((length * k) / steps, pt);
      const near = nearCars(pt.x, pt.y);
      for (const i of near) {
        const c = parkedBox(parked[i], 0.3);
        const lx = pt.x - c.x;
        const ly = pt.y - c.y;
        if (Math.abs(lx * c.dx + ly * c.dy) < c.hl && Math.abs(-lx * c.dy + ly * c.dx) < c.hw) centerHit = true;
      }
      for (const kind of Object.keys(BODY_KINDS) as BodyKind[]) {
        const body = BODY_KINDS[kind];
        // Was nicht in den Streifen passt, fährt dort nicht (siehe NARROW_SPARE).
        if (lane.strip < body.hw * 2 + NARROW_SPARE) continue;
        const side = body.edge ? sideOf(lane, kind) : 0;
        // Wie im Bild: Vorderachse und Hinterachse auf dem Weg, die Karosserie in der Mitte, Richtung von hinten nach vorn.
        const wb = body.hl * 2 * 0.6;
        lane.poly.at(Math.min(length, (length * k) / steps + wb / 2), front);
        lane.poly.at(Math.max(0, (length * k) / steps - wb / 2), rear);
        const chord = Math.hypot(front.x - rear.x, front.y - rear.y) || 1;
        const hx = (front.x - rear.x) / chord;
        const hy = (front.y - rear.y) / chord;
        const cx = (front.x + rear.x) / 2 + hy * side;
        const cy = (front.y + rear.y) / 2 - hx * side;
        const box: Box = { x: cx, y: cy, dx: hx, dy: hy, hl: body.hl, hw: body.hw, owner: -2, tag: kind };
        for (const i of near) {
          if (overlapDepth(box, parkedBoxes[i]) > 0) {
            const set = kindsHitParker.get(kind) ?? new Set<number>();
            kindsHitParker.set(kind, set);
            set.add(i);
          }
        }
        // Ecken und Mitten der Längsseiten in einer Gehweg-Fläche?
        for (const [sx, sy] of [
          [1, 1],
          [1, -1],
          [-1, 1],
          [-1, -1],
          [0, 1],
          [0, -1],
        ]) {
          const x = cx + hx * body.hl * sx + hy * body.hw * sy;
          const y = cy + hy * body.hl * sx - hx * body.hw * sy;
          // Straßenspuren: keine Ecke auf dem Gehweg. Kreuzungsbögen: die Ecke darf den Rand streifen (ARC_GRAZE), weil
          // der Bordstein an Ecken rund und niedrig ist und enge Abbieger sonst nirgends Platz hätten.
          if (lane.road >= 0 ? blocks.find(x, y) >= 0 : roadway.depth(x, y) < -ARC_GRAZE) {
            kindsHitCurb.add(kind);
            break;
          }
        }
      }
    }
    if (centerHit) {
      report.centerInParker++;
      report.details.push(`Spur ${lane.id} (${name(lane)}) liegt in einem geparkten Auto`);
    }
    for (const [kind, set] of kindsHitParker) {
      report.bodyHitsParker[kind] += set.size;
      if (kind === 'car' && !flagged.has(`p${lane.id}`)) {
        flagged.add(`p${lane.id}`);
        const at = lane.poly.at(lane.poly.length / 2);
        report.details.push(
          `Spur ${lane.id} (${name(lane)}) Auto streift ${set.size} Parker bei ${at.x.toFixed(0)},${at.y.toFixed(0)}`,
        );
      }
    }
    for (const kind of kindsHitCurb) report.bodyOverCurb[kind][lane.road >= 0 ? 'lanes' : 'arcs']++;
    if (kindsHitCurb.size > 0) {
      const at = lane.poly.at(lane.poly.length / 2);
      report.details.push(
        `Spur ${lane.id} (${name(lane)}) über Bordstein: ${[...kindsHitCurb].join(',')} bei ${at.x.toFixed(0)},${at.y.toFixed(0)}`,
      );
    }
  }

  // Gegenspuren: Abstand der Mittellinien gegen die Breite zweier Autos.
  const byRoad = new Map<number, Lane[]>();
  for (const lane of net.lanes) if (lane.road >= 0) byRoad.set(lane.road, [...(byRoad.get(lane.road) ?? []), lane]);
  for (const [road, list] of byRoad) {
    if (list.length < 2) continue;
    const [a, b] = list;
    let min = Number.POSITIVE_INFINITY;
    const margin = Math.min(6, a.poly.length / 3);
    for (let s = margin; s <= a.poly.length - margin; s += 1) {
      const p = a.poly.at(s, pt);
      min = Math.min(min, b.poly.project(p.x, p.y).d);
    }
    if (min < 2 * BODY_KINDS.car.hw) {
      report.overlappingLanes++;
      report.details.push(
        `Straße ${data.roads[road].name ?? road}#${road}: Gegenspuren ${min.toFixed(2)} m auseinander`,
      );
    } else if (min < 2 * BODY_KINDS.car.hw + 0.4) {
      report.tightLanes++;
      report.details.push(`Straße ${data.roads[road].name ?? road}#${road}: Gegenspuren eng (${min.toFixed(2)} m)`);
    }
  }

  // Mitte des freien Streifens: freie Fahrbahn zwischen Bordstein bzw. geparkten Autos.
  for (const lane of net.lanes) {
    if (lane.road < 0) continue;
    const road = roads[lane.road];
    if (!road) continue;
    const half = road.width / 2;
    const left = -half + (intrusion.has(`${road.index}:l`) ? half - (intrusion.get(`${road.index}:l`) as number) : 0);
    const right = half - (intrusion.has(`${road.index}:r`) ? half - (intrusion.get(`${road.index}:r`) as number) : 0);
    const twoWay = (byRoad.get(lane.road)?.length ?? 1) >= 2;
    let lo = left;
    let hi = right;
    if (twoWay) {
      const mid = (left + right) / 2;
      // Vorwärtsspur: rechte Hälfte des freien Streifens; Rückspur: die linke (ihr Rechts ist unser Links).
      if (isForward(lane, road)) lo = mid;
      else hi = mid;
    }
    const ideal = (lo + hi) / 2;
    let worst = 0;
    const margin = Math.min(8, lane.poly.length / 3);
    for (let s = margin; s <= lane.poly.length - margin; s += 1) {
      const p = lane.poly.at(s, pt);
      const hit = lateralOn(road.poly, p.x, p.y);
      worst = Math.max(worst, Math.abs(hit.lateral - ideal));
    }
    if (worst > 0.3) {
      report.offCenter++;
      report.details.push(
        `Spur ${lane.id} (${name(lane)}) ${twoWay ? '2-spurig' : 'Einbahn'}: ${worst.toFixed(2)} m neben der Mitte des freien Streifens [${lo.toFixed(1)}…${hi.toFixed(1)}]`,
      );
    }
  }

  // Gleise: Spuren, die länger am Stück im Gleisbereich fahren (Zugbreite 2,65 m plus halbe Autobreite).
  for (const lane of net.lanes) {
    let run = 0;
    let longest = 0;
    for (let s = 0; s <= lane.poly.length; s += 0.5) {
      const p = lane.poly.at(s, pt);
      let inside = false;
      for (const rail of rails) {
        if (rail.project(p.x, p.y).d < 1.33 + 0.6) {
          inside = true;
          break;
        }
      }
      run = inside ? run + 0.5 : 0;
      longest = Math.max(longest, run);
    }
    if (longest > 12) {
      report.inRails++;
      report.details.push(`Spur ${lane.id} (${name(lane)}) ${longest.toFixed(0)} m im Gleisbereich`);
    }
  }
  return report;
}

/** Läuft die Spur in Richtung der Straßenlinie (Vorwärtsspur) oder dagegen? */
function isForward(lane: Lane, road: Road): boolean {
  const a = lane.poly.at(lane.poly.length * 0.4);
  const b = lane.poly.at(lane.poly.length * 0.6);
  const ha = road.poly.project(a.x, a.y);
  const hb = road.poly.project(b.x, b.y);
  return hb.s >= ha.s;
}
