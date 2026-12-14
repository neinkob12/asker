// Verkehr als Simulation: Autos, Lieferwagen, Taxis, Radfahrer und E-Roller fahren auf den Spuren (lanes.ts), halten
// Abstand, bremsen vor Fußgängern, dem Spieler und roten Ampeln und biegen an Kreuzungen ab. Fahrzeuge leben nur in
// einem Umkreis um den Spieler: Am Rand kommen neue hinzu, weit weg verschwinden sie. Reine Logik ohne three.js; der
// Zufall kommt fest aus einem Schlüssel (keyedRandom).

import { keyedRandom } from '../../core';
import { type LinePoint, segmentDistance, segmentsCross } from './geom';
import { approachSpeed, type LaneNet, lightColor } from './lanes';

export const VEHICLE_KINDS = ['hatch', 'sedan', 'van', 'taxi', 'bike', 'escooter'] as const;
export type VehicleKind = (typeof VEHICLE_KINDS)[number];

export interface VehicleSpec {
  length: number;
  width: number;
  /** Anteil am Wunschtempo der Straße, Höchsttempo (m/s). */
  pace: number;
  max: number;
  /** Fährt am rechten Rand (Rad, Roller). */
  edge: boolean;
}

export const VEHICLE_SPECS: Readonly<Record<VehicleKind, VehicleSpec>> = {
  hatch: { length: 3.9, width: 1.75, pace: 1, max: 14, edge: false },
  sedan: { length: 4.7, width: 1.82, pace: 1, max: 14, edge: false },
  van: { length: 5.4, width: 2.0, pace: 0.9, max: 12, edge: false },
  taxi: { length: 4.8, width: 1.82, pace: 1.05, max: 14, edge: false },
  bike: { length: 1.8, width: 0.6, pace: 0.55, max: 5.2, edge: true },
  escooter: { length: 1.2, width: 0.55, pace: 0.6, max: 5.6, edge: true },
};

export interface Vehicle {
  id: number;
  kind: VehicleKind;
  /** Farbe (Index in die Liste der Lackfarben). */
  paint: number;
  lane: number;
  s: number;
  speed: number;
  /** Seitlicher Versatz (Meter, rechts positiv): Radfahrer am Rand, Autos weichen Radfahrern aus. */
  shift: number;
  /** Seitlicher Versatz zum Spurrand (Rad, Roller): wächst und schrumpft stetig, auf Kreuzungen 0. */
  side: number;
  x: number;
  y: number;
  dx: number;
  dy: number;
  /** Bremst gerade (Bremslichter). */
  braking: boolean;
  /** Wie lange schon fast stillstehend (Sekunden): löst Knoten an Kreuzungen. */
  stuck: number;
  /** Eigener Spielraum beim Tempo (0,9 bis 1,1). */
  temper: number;
  /** Gewählter Bogen über die nächste Kreuzung (-1: noch keiner) und ob er frei gegeben ist. */
  plan: number;
  granted: boolean;
  /** Bogen, den das Heck noch nicht ganz verlassen hat (-1: keiner); zählt weiter als belegt. */
  leaving: number;
}

/** Fester Schritt der Verkehrssimulation (Sekunden); das Bild interpoliert dazwischen (trafficView.ts). */
export const TRAFFIC_STEP = 1 / 30;
/** Wie schnell der Versatz zum Spurrand wechselt (m/s). */
const SIDE_RATE = 1.2;

export interface TrafficMix {
  /** Gewünschte Zahl an Fahrzeugen im Umkreis. */
  cars: number;
  bikes: number;
}

export interface Mover {
  x: number;
  y: number;
  /** Steht auf der Fahrbahn (nur dann bremsen Fahrzeuge). */
  onRoad: boolean;
}

export interface TrafficStepInput {
  player: { x: number; y: number };
  /** Fußgänger und Spieler: nur die auf der Fahrbahn zählen. */
  movers: readonly Mover[];
  mix: TrafficMix;
  /** Zeit der Ampeln (Sekunden). */
  time: number;
}

/** Fahrzeuge leben in diesem Umkreis um den Spieler; neue kommen zwischen SPAWN_MIN und SPAWN_MAX hinzu. */
export const TRAFFIC_RADIUS = 170;
const SPAWN_MIN = 60;
const SPAWN_MAX = 150;
const LOOK_AHEAD = 32;
const ACCEL = 2.2;
const BRAKE = 5.5;
/** So weit muss das Heck hinter einem Bogen sein, bis er wieder frei ist (Meter). */
const LEAVE_CLEAR = 3;
/** Wege durch eine Kreuzung, die sich näher kommen, schließen sich aus (Meter). */
const PATH_WIDTH = 1.9;

export interface TrafficSim {
  readonly vehicles: Vehicle[];
  step(dt: number, input: TrafficStepInput): void;
  /** Füllt den Umkreis sofort auf (beim Start, ohne Mindestabstand zum Spieler). */
  fill(input: TrafficStepInput): void;
}

const CAR_KINDS: readonly [VehicleKind, number][] = [
  ['hatch', 4],
  ['sedan', 4],
  ['van', 1.6],
  ['taxi', 0.9],
];
const BIKE_KINDS: readonly [VehicleKind, number][] = [
  ['bike', 3],
  ['escooter', 1.2],
];

export function createTraffic(net: LaneNet, key: string): TrafficSim {
  const rng = keyedRandom(`life:traffic:${key}`);
  const vehicles: Vehicle[] = [];
  let nextId = 1;
  const point: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  // Spuren nach Länge gewichtet (lange Straßen bekommen mehr Autos).
  const weights = net.roadLanes.map((id) => net.lanes[id].poly.length);
  const totalWeight = weights.reduce((a, b) => a + b, 0);
  const conflicts = junctionConflicts(net);
  /** Wie viele Fahrzeuge auf einem Bogen sind oder ihn für sich frei haben. */
  const occupied = new Int32Array(net.lanes.length);

  const pickWeighted = <T>(entries: readonly [T, number][]): T => {
    const sum = entries.reduce((a, [, w]) => a + w, 0);
    let roll = rng() * sum;
    for (const [value, w] of entries) {
      roll -= w;
      if (roll <= 0) return value;
    }
    return entries[entries.length - 1][0];
  };

  const place = (vehicle: Vehicle) => {
    const lane = net.lanes[vehicle.lane];
    lane.poly.at(vehicle.s, point);
    const side = vehicle.side + vehicle.shift;
    vehicle.x = point.x + point.dy * side;
    vehicle.y = point.y - point.dx * side;
    vehicle.dx = point.dx;
    vehicle.dy = point.dy;
  };

  const trySpawn = (input: TrafficStepInput, bike: boolean, near: boolean): boolean => {
    for (let attempt = 0; attempt < 6; attempt++) {
      let roll = rng() * totalWeight;
      let index = 0;
      while (index < weights.length - 1 && roll > weights[index]) roll -= weights[index++];
      const laneId = net.roadLanes[index];
      const lane = net.lanes[laneId];
      // Radfahrer meiden den Ring nicht, aber fahren lieber in Wohnstraßen.
      const s = rng() * lane.poly.length;
      lane.poly.at(s, point);
      const d = Math.hypot(point.x - input.player.x, point.y - input.player.y);
      if (d > SPAWN_MAX || d < (near ? 8 : SPAWN_MIN)) continue;
      if (vehicles.some((v) => Math.hypot(v.x - point.x, v.y - point.y) < 11)) continue;
      const kind = pickWeighted(bike ? BIKE_KINDS : CAR_KINDS);
      const vehicle: Vehicle = {
        id: nextId++,
        kind,
        paint: Math.floor(rng() * 1000),
        lane: laneId,
        s,
        speed: lane.speed * VEHICLE_SPECS[kind].pace * 0.8,
        shift: 0,
        side: VEHICLE_SPECS[kind].edge ? Math.max(0, lane.width / 4 - 0.55) : 0,
        x: point.x,
        y: point.y,
        dx: point.dx,
        dy: point.dy,
        braking: false,
        stuck: 0,
        temper: 0.9 + rng() * 0.2,
        plan: -1,
        granted: false,
        leaving: -1,
      };
      place(vehicle);
      vehicles.push(vehicle);
      return true;
    }
    return false;
  };

  const counts = () => {
    let bikes = 0;
    for (const v of vehicles) if (VEHICLE_SPECS[v.kind].edge) bikes++;
    return { cars: vehicles.length - bikes, bikes };
  };

  /** Abstand zum nächsten Hindernis vor dem Fahrzeug (Fahrzeuge, Fußgänger auf der Fahrbahn, Ampel). */
  const gapAhead = (v: Vehicle, input: TrafficStepInput): { gap: number; bike: boolean } => {
    const spec = VEHICLE_SPECS[v.kind];
    let gap = Number.POSITIVE_INFINITY;
    let bike = false;
    const ignoreCross = v.stuck > 12;
    // Vorne auf der eigenen Spur und den nächsten zwei: Abstand entlang der Spur (in Kurven zuverlässiger als quer).
    const lane = net.lanes[v.lane];
    const chain: [number, number][] = [[v.lane, -v.s]];
    const first = v.plan >= 0 ? v.plan : lane.next.length === 1 ? lane.next[0] : -1;
    if (first >= 0) {
      chain.push([first, lane.poly.length - v.s]);
      const second = net.lanes[first].next;
      if (second.length === 1) chain.push([second[0], lane.poly.length - v.s + net.lanes[first].poly.length]);
    }
    for (const o of vehicles) {
      if (o === v) continue;
      const link = chain.find(([id]) => id === o.lane);
      if (link) {
        const ahead = link[1] + o.s;
        if (ahead < 0 || (ahead === 0 && o.id > v.id) || ahead > LOOK_AHEAD) continue;
        const other = VEHICLE_SPECS[o.kind];
        // Ein Rad am Rand lässt Platz zum Vorbeifahren, wenn das Auto nach links rückt.
        const free = ahead - (spec.length + other.length) / 2;
        if (free < gap) {
          gap = free;
          bike = other.edge && !spec.edge;
        }
        continue;
      }
      const rx = o.x - v.x;
      const ry = o.y - v.y;
      const ahead = rx * v.dx + ry * v.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD) continue;
      const lateral = Math.abs(rx * v.dy - ry * v.dx);
      const other = VEHICLE_SPECS[o.kind];
      if (lateral > (spec.width + other.width) / 2 + 0.25) continue;
      const along = o.dx * v.dx + o.dy * v.dy;
      // Gegenverkehr stört nicht; Querverkehr nur, solange man nicht schon lange steht.
      if (along < -0.5) continue;
      if (along < 0.6 && ignoreCross) continue;
      const free = ahead - (spec.length + other.length) / 2;
      if (free < gap) {
        gap = free;
        bike = other.edge && !spec.edge;
      }
    }
    for (const m of input.movers) {
      if (!m.onRoad) continue;
      const rx = m.x - v.x;
      const ry = m.y - v.y;
      const ahead = rx * v.dx + ry * v.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD) continue;
      if (Math.abs(rx * v.dy - ry * v.dx) > spec.width / 2 + 0.9) continue;
      gap = Math.min(gap, ahead - spec.length / 2 - 0.6);
    }
    // Ampel am Ende der Spur.
    if (lane.light) {
      const light = net.lights[lane.light.index];
      const color = lightColor(input.time, light.offset, lane.light.group);
      const toStop = lane.poly.length - lane.hold - v.s - spec.length / 2;
      if (color !== 'green' && toStop > -1) {
        // Bei Gelb fährt durch, wer nicht mehr bequem halten kann.
        const canStop = toStop > (v.speed * v.speed) / (2 * 4);
        if (color === 'red' || canStop) gap = Math.min(gap, toStop + keepOf(spec));
      }
    }
    // Vor der Kreuzung: Bogen wählen und nur hinein, wenn kein kreuzender oder einmündender Bogen belegt ist und am
    // Ziel Platz ist. So fädeln Autos nacheinander ein, statt sich zu überlappen.
    if (lane.road >= 0 && lane.next.length > 0 && !v.granted) {
      const toEnd = lane.poly.length - lane.hold - v.s - spec.length / 2;
      if (toEnd < (v.speed * v.speed) / 5 + 5 && gap > toEnd && toEnd > -lane.hold) {
        if (v.plan < 0) v.plan = chooseNext(v.lane);
        if (canEnter(v, v.plan)) {
          v.granted = true;
          occupied[v.plan]++;
        } else gap = Math.min(gap, Math.max(0, toEnd) + keepOf(spec) * 0.8);
      }
    }
    return { gap, bike };
  };

  const canEnter = (v: Vehicle, junction: number): boolean => {
    for (const c of conflicts[junction]) if (occupied[c] > 0) return false;
    const target = net.lanes[junction].next[0];
    if (target === undefined) return true;
    const room = VEHICLE_SPECS[v.kind].length + 2.5;
    // Wer in einen Kreisel einfädelt, lässt ihn halb leer (sonst steht der Ring im Kreis fest).
    let used = 0;
    for (const o of vehicles) {
      if (o === v || o.lane !== target) continue;
      if (o.s - VEHICLE_SPECS[o.kind].length / 2 < room) return false;
      used += VEHICLE_SPECS[o.kind].length + 2;
    }
    return !net.lanes[junction].entry || used + room < net.lanes[target].poly.length * 0.5;
  };

  /** Nächster Bogen: lieber geradeaus als abbiegen. */
  const chooseNext = (laneId: number): number => {
    const lane = net.lanes[laneId];
    const end = lane.poly.at(lane.poly.length);
    const options = lane.next.map((id): [number, number] => {
      const target = net.lanes[net.lanes[id].next[0] ?? id];
      const start = target.poly.at(0);
      return [id, 0.4 + 2 * Math.max(0, end.dx * start.dx + end.dy * start.dy) ** 2];
    });
    return pickWeighted(options);
  };

  const advanceLane = (v: Vehicle): boolean => {
    let lane = net.lanes[v.lane];
    while (v.s > lane.poly.length) {
      if (lane.next.length === 0) return false;
      v.s -= lane.poly.length;
      const next = v.plan >= 0 && lane.next.includes(v.plan) ? v.plan : chooseNext(v.lane);
      if (v.granted) occupied[v.plan]--;
      v.plan = -1;
      v.granted = false;
      occupied[v.lane]--;
      if (lane.road < 0) {
        if (v.leaving >= 0) occupied[v.leaving]--;
        v.leaving = v.lane;
        occupied[v.leaving]++;
      }
      v.lane = next;
      occupied[v.lane]++;
      lane = net.lanes[v.lane];
    }
    return true;
  };

  const sim: TrafficSim = {
    vehicles,
    fill(input) {
      const want = input.mix;
      for (let i = 0; i < 80; i++) {
        const now = counts();
        if (now.cars >= want.cars && now.bikes >= want.bikes) break;
        trySpawn(input, now.cars >= want.cars, true);
      }
    },
    step(dt, input) {
      if (dt <= 0) return;
      // Neue Fahrzeuge am Rand des Umkreises, höchstens eines pro Schritt.
      const now = counts();
      if (now.cars < input.mix.cars) trySpawn(input, false, false);
      else if (now.bikes < input.mix.bikes) trySpawn(input, true, false);
      occupied.fill(0);
      for (const v of vehicles) {
        occupied[v.lane]++;
        if (v.granted) occupied[v.plan]++;
        if (v.leaving >= 0) occupied[v.leaving]++;
      }

      for (let i = vehicles.length - 1; i >= 0; i--) {
        const v = vehicles[i];
        const spec = VEHICLE_SPECS[v.kind];
        const lane = net.lanes[v.lane];
        const { gap, bike } = gapAhead(v, input);
        const cruise = Math.min(spec.max, lane.speed * spec.pace * v.temper);
        const want = approachSpeed(cruise, gap, 3.2, keepOf(spec));
        const before = v.speed;
        v.speed = want > v.speed ? Math.min(want, v.speed + ACCEL * dt) : Math.max(want, v.speed - BRAKE * dt);
        v.braking = v.speed < before - 0.5 * dt || (v.speed < 0.3 && gap < 6);
        v.stuck = v.speed < 0.3 && gap < 8 ? v.stuck + dt : Math.max(0, v.stuck - dt * 2);
        if (v.stuck > 20) v.stuck = 0;
        // Autos rücken nach links, wenn vor ihnen ein Rad fährt; sonst zurück in die Spur.
        const shiftGoal = bike && gap < 14 ? -0.75 : 0;
        v.shift += Math.max(-dt, Math.min(dt, shiftGoal - v.shift));
        v.s += v.speed * dt;
        // Räder halten sich auf der Straße am Rand, in Kreuzungsbögen mittig (sonst ragen sie in die Ecke auf den Bordstein).
        if (spec.edge) {
          const goal = lane.road >= 0 ? Math.max(0, lane.width / 4 - 0.55) : 0;
          v.side += Math.max(-SIDE_RATE * dt, Math.min(SIDE_RATE * dt, goal - v.side));
        }
        const distance = Math.hypot(v.x - input.player.x, v.y - input.player.y);
        // Wer weit weg lange festsitzt, verschwindet (löst seltene Knoten, ohne dass es jemand sieht).
        const far = distance > TRAFFIC_RADIUS || (v.stuck > 10 && distance > 45);
        if (!advanceLane(v) || far) {
          vehicles.splice(i, 1);
          continue;
        }
        if (v.leaving >= 0 && v.s - spec.length / 2 > LEAVE_CLEAR) {
          occupied[v.leaving]--;
          v.leaving = -1;
        }
        place(v);
      }
    },
  };
  return sim;
}

/**
 * Bögen, die sich ins Gehege kommen: gleiches Ziel (Einfädeln) oder kreuzende Linien. Bögen aus derselben Spur
 * zählen nicht, dort regelt der Abstand die Reihenfolge.
 */
export function junctionConflicts(net: LaneNet): number[][] {
  const conflicts: number[][] = net.lanes.map(() => []);
  const source = new Map<number, number>();
  for (const lane of net.lanes) if (lane.road >= 0) for (const j of lane.next) source.set(j, lane.id);
  const junctions = net.lanes.filter((lane) => lane.road < 0);
  // Weg durch die Kreuzung: von der Haltelinie über den Bogen bis LEAVE_CLEAR hinter den Anfang der Zielspur.
  const paths = junctions.map((lane) => {
    const points: number[] = [];
    const from = net.lanes[source.get(lane.id) ?? lane.id];
    const target = net.lanes[lane.next[0] ?? lane.id];
    const p = { x: 0, y: 0, dx: 1, dy: 0 };
    for (let s = Math.max(0, from.poly.length - from.hold - 0.5); s < from.poly.length; s += 1) {
      from.poly.at(s, p);
      points.push(p.x, p.y);
    }
    points.push(...lane.poly.points);
    for (let s = 1; s <= LEAVE_CLEAR + 1 && s < target.poly.length; s += 1) {
      target.poly.at(s, p);
      points.push(p.x, p.y);
    }
    return points;
  });
  const centers = junctions.map((lane) => lane.poly.at(lane.poly.length / 2));
  for (let a = 0; a < junctions.length; a++) {
    for (let b = a + 1; b < junctions.length; b++) {
      const la = junctions[a];
      const lb = junctions[b];
      if (Math.hypot(centers[a].x - centers[b].x, centers[a].y - centers[b].y) > 45) continue;
      if (source.get(la.id) === source.get(lb.id)) continue;
      if (la.next[0] === lb.next[0] || pathsTouch(paths[a], paths[b])) {
        conflicts[la.id].push(lb.id);
        conflicts[lb.id].push(la.id);
      }
    }
  }
  return conflicts;
}

/** Kreuzen sich zwei Wege oder kommen sie sich näher als eine Wagenbreite? */
function pathsTouch(a: readonly number[], b: readonly number[]): boolean {
  for (let i = 2; i < a.length; i += 2) {
    for (let j = 2; j < b.length; j += 2) {
      if (segmentsCross(a[i - 2], a[i - 1], a[i], a[i + 1], b[j - 2], b[j - 1], b[j], b[j + 1])) return true;
    }
  }
  for (let i = 0; i < a.length; i += 2) {
    for (let j = 2; j < b.length; j += 2) {
      if (segmentDistance(a[i], a[i + 1], b[j - 2], b[j - 1], b[j], b[j + 1]).d < PATH_WIDTH) return true;
    }
  }
  return false;
}

/** Abstand, den ein Fahrzeug zum Vordermann hält (Meter). */
const keepOf = (spec: VehicleSpec): number => (spec.edge ? 1.2 : 2.2);
