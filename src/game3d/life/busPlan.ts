// Busse als Simulation: Linien (transit.ts) fahren feste Wege über die Fahrspuren (lanes.ts), halten an ihren
// Haltestellen, bremsen vor Vordermann, Fußgängern auf der Fahrbahn und roten Ampeln und fahren nur in eine Kreuzung,
// wenn dort kein anderes Fahrzeug im Weg ist. Sie lesen den Verkehr (traffic.ts), ohne ihn zu ändern; der Verkehr sieht
// sie als Hindernis (`busMovers`). Reine Logik ohne three.js, getestet in busPlan.test.ts. Zufall nur aus Schlüsseln.

import { keyedRandom } from '../../core';
import { type LinePoint, Polyline } from './geom';
import { approachSpeed, type LaneNet, lightColor } from './lanes';
import type { Mover, Vehicle } from './traffic';
import { VEHICLE_SPECS } from './traffic';
import { BUS_DWELL, BUS_LINES, type BusLine, type Footprint, type Waypoint } from './transit';

/** Länge der Busse (Meter) und Breite. */
export const BUS_LENGTH = { solo: 12, artic: 18.1 } as const;
export const BUS_WIDTH = 2.56;

export interface Route {
  /** Spuren in Fahrtreihenfolge (Straßenspuren und Bögen über Kreuzungen). */
  lanes: number[];
  /** Bogenlänge am Anfang jeder Spur. */
  starts: number[];
  length: number;
  /** Bogenlänge, bei der ein Bus startet (Anfang der Strecke) und bei der die Front an der Haltestelle steht. */
  begin: number;
  stops: number[];
}

/** Spur und Stelle darauf für einen Waypoint (nächste Straßenspur in der gemeinten Richtung). */
export function findLane(net: LaneNet, wp: Waypoint): { lane: number; s: number } | null {
  let best: { lane: number; s: number; d: number } | null = null;
  const dir: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  for (const lane of net.lanes) {
    if (lane.road < 0) continue;
    const hit = lane.poly.project(wp.x, wp.y);
    if (hit.d > 4.5) continue;
    lane.poly.at(hit.s, dir);
    if (dir.dx * wp.dx + dir.dy * wp.dy < 0.3) continue;
    if (!best || hit.d < best.d) best = { lane: lane.id, s: hit.s, d: hit.d };
  }
  return best && { lane: best.lane, s: best.s };
}

/** Kürzester Weg (Spuren samt Bögen) von einer Straßenspur zu einer anderen, ohne die erste einzuschließen. */
function shortest(net: LaneNet, from: number, to: number): number[] | null {
  if (from === to) return [];
  const cost = new Map<number, number>([[from, 0]]);
  const via = new Map<number, number>();
  const open: number[] = [from];
  while (open.length > 0) {
    open.sort((a, b) => (cost.get(a) ?? 0) - (cost.get(b) ?? 0));
    const id = open.shift() as number;
    if (id === to) break;
    const base = cost.get(id) ?? 0;
    for (const junction of net.lanes[id].next) {
      for (const target of net.lanes[junction].next) {
        if (net.lanes[target].road < 0) continue;
        const next = base + net.lanes[junction].poly.length + net.lanes[target].poly.length;
        if (next < (cost.get(target) ?? Number.POSITIVE_INFINITY)) {
          cost.set(target, next);
          via.set(target, id);
          // Den Bogen merken wir über (von, nach).
          open.push(target);
        }
      }
    }
  }
  if (!via.has(to)) return null;
  const chain: number[] = [to];
  while (chain[0] !== from) chain.unshift(via.get(chain[0]) as number);
  // Zwischen je zwei Straßenspuren den Bogen einsetzen.
  const out: number[] = [];
  for (let i = 1; i < chain.length; i++) {
    const a = chain[i - 1];
    const b = chain[i];
    const junction = net.lanes[a].next.find((j) => net.lanes[j].next.includes(b));
    if (junction === undefined) return null;
    out.push(junction, b);
  }
  return out;
}

/** Baut den Weg einer Linie über die Spuren oder null, wenn ein Waypoint nicht auf einer Spur liegt. */
export function buildRoute(net: LaneNet, line: BusLine, half: number): Route | null {
  const found = line.route.map((wp) => findLane(net, wp));
  if (found.some((f) => f === null)) return null;
  const points = found as { lane: number; s: number }[];
  const lanes: number[] = [points[0].lane];
  for (let i = 1; i < points.length; i++) {
    const leg = shortest(net, lanes[lanes.length - 1], points[i].lane);
    if (!leg) return null;
    lanes.push(...leg);
  }
  // Am Ende bis zum Rand des Ausschnitts weiterfahren, damit der Bus nicht mitten auf der Straße verschwindet.
  for (let guard = 0; guard < 4; guard++) {
    const last = net.lanes[lanes[lanes.length - 1]];
    const end = last.poly.at(last.poly.length);
    if (last.exit || last.next.length === 0 || Math.abs(end.x) > half - 10 || Math.abs(end.y) > half - 10) break;
    const junction = last.next[0];
    const target = net.lanes[junction].next[0];
    if (target === undefined || lanes.includes(target)) break;
    lanes.push(junction, target);
  }
  const starts: number[] = [];
  let length = 0;
  for (const id of lanes) {
    starts.push(length);
    length += net.lanes[id].poly.length;
  }
  const stops: number[] = [];
  for (const stop of line.stops) {
    const hit = findLane(net, stop);
    if (!hit) continue;
    const index = lanes.indexOf(hit.lane);
    if (index >= 0) stops.push(starts[index] + hit.s);
  }
  return { lanes, starts, length, begin: points[0].s, stops: stops.sort((a, b) => a - b) };
}

/** Index der Spur, auf der Bogenlänge `arc` liegt. */
export function routeIndex(route: Route, arc: number): number {
  let lo = 0;
  let hi = route.starts.length - 1;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    if (route.starts[mid] <= arc) lo = mid;
    else hi = mid - 1;
  }
  return lo;
}

export function routeAt(net: LaneNet, route: Route, arc: number, out: LinePoint): LinePoint {
  const index = routeIndex(route, arc);
  return net.lanes[route.lanes[index]].poly.at(Math.max(0, arc - route.starts[index]), out);
}

// ------------------------------------------------------------------------------------------------ Simulation

export interface Bus {
  id: number;
  line: number;
  /** Bogenlänge der Front auf dem Weg. */
  s: number;
  speed: number;
  /** Nächste Haltestelle (Index in route.stops); gleich der Zahl der Halte, wenn keine mehr kommt. */
  stop: number;
  /** Sekunden Halt, die noch bleiben (> 0: steht an der Haltestelle). */
  dwell: number;
  braking: boolean;
  stuck: number;
  /** Front: Ort und Richtung (Daten-Koordinaten). */
  x: number;
  y: number;
  dx: number;
  dy: number;
}

export interface BusStepInput {
  time: number;
  night: number;
  player: { x: number; y: number };
  /** Fußgänger und Spieler: nur die auf der Fahrbahn zählen. */
  movers: readonly Mover[];
  vehicles: readonly Vehicle[];
}

export interface BusSim {
  readonly buses: Bus[];
  readonly routes: readonly (Route | null)[];
  step(dt: number, input: BusStepInput): void;
  /** Setzt je Linie einen Bus mitten auf die Strecke (Start des Bildes). */
  fill(input: BusStepInput): void;
  /** Punkte entlang der Busse als Hindernisse für den Verkehr. */
  movers(): Mover[];
  footprints(): Footprint[];
}

const LOOK_AHEAD = 40;
const ACCEL = 1.3;
const COMFORT = 2.4;
const BRAKE = 5.5;
const KEEP = 2.4;

export function createBusSim(net: LaneNet, half: number, key: string, lines: readonly BusLine[] = BUS_LINES): BusSim {
  const routes = lines.map((line) => buildRoute(net, line, half));
  const buses: Bus[] = [];
  const nextSpawn = lines.map((line) => line.offset);
  let nextId = 1;
  let spawned = lines.map(() => 0);
  const point: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  const probe: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };

  const lengthOf = (bus: Bus) => BUS_LENGTH[lines[bus.line].model];

  const place = (bus: Bus) => {
    const route = routes[bus.line] as Route;
    routeAt(net, route, bus.s, point);
    bus.x = point.x;
    bus.y = point.y;
    bus.dx = point.dx;
    bus.dy = point.dy;
  };

  const clearAt = (route: Route, arc: number, vehicles: readonly Vehicle[]): boolean => {
    routeAt(net, route, arc, probe);
    for (const v of vehicles) if (Math.hypot(v.x - probe.x, v.y - probe.y) < 16) return false;
    for (const b of buses) if (Math.hypot(b.x - probe.x, b.y - probe.y) < lengthOf(b) + 6) return false;
    return true;
  };

  const spawnAt = (lineIndex: number, arc: number, speed: number): Bus => {
    const route = routes[lineIndex] as Route;
    const bus: Bus = {
      id: nextId++,
      line: lineIndex,
      s: arc,
      speed,
      stop: route.stops.findIndex((s) => s > arc),
      dwell: 0,
      braking: false,
      stuck: 0,
      x: 0,
      y: 0,
      dx: 1,
      dy: 0,
    };
    if (bus.stop < 0) bus.stop = route.stops.length;
    place(bus);
    buses.push(bus);
    spawned[lineIndex]++;
    return bus;
  };

  /** Abstand der Front zum nächsten Hindernis voraus (Meter, ab der Front) und ob ein Hindernis den Weg kreuzt. */
  const gapAhead = (bus: Bus, input: BusStepInput): number => {
    const route = routes[bus.line] as Route;
    const length = lengthOf(bus);
    let gap = Number.POSITIVE_INFINITY;
    const ignoreCross = bus.stuck > 12;
    const index = routeIndex(route, bus.s);
    const lane = net.lanes[route.lanes[index]];
    // Fahrzeuge auf den nächsten Spuren des Weges (Abstand entlang des Weges) und quer davor (Abstand im Blickfeld).
    const onRoute = new Map<number, number>();
    for (let i = index; i < route.lanes.length && route.starts[i] - bus.s < LOOK_AHEAD; i++)
      onRoute.set(route.lanes[i], i);
    for (const v of input.vehicles) {
      const link = onRoute.get(v.lane);
      const spec = VEHICLE_SPECS[v.kind];
      if (link !== undefined) {
        const ahead = route.starts[link] + v.s - bus.s;
        if (ahead < 0 || ahead > LOOK_AHEAD) continue;
        gap = Math.min(gap, ahead - spec.length / 2);
        continue;
      }
      const rx = v.x - bus.x;
      const ry = v.y - bus.y;
      const ahead = rx * bus.dx + ry * bus.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD) continue;
      if (Math.abs(rx * bus.dy - ry * bus.dx) > (BUS_WIDTH + spec.width) / 2 + 0.2) continue;
      const along = v.dx * bus.dx + v.dy * bus.dy;
      if (along < -0.5) continue;
      if (along < 0.6 && ignoreCross) continue;
      gap = Math.min(gap, ahead - spec.length / 2);
    }
    for (const other of buses) {
      if (other === bus) continue;
      const rx = other.x - bus.x;
      const ry = other.y - bus.y;
      const ahead = rx * bus.dx + ry * bus.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD + 20) continue;
      if (Math.abs(rx * bus.dy - ry * bus.dx) > BUS_WIDTH + 0.4) continue;
      // Das Heck des Busses davor liegt eine Buslänge hinter seiner Front.
      gap = Math.min(gap, ahead - lengthOf(other));
    }
    for (const m of input.movers) {
      if (!m.onRoad) continue;
      const rx = m.x - bus.x;
      const ry = m.y - bus.y;
      const ahead = rx * bus.dx + ry * bus.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD) continue;
      if (Math.abs(rx * bus.dy - ry * bus.dx) > BUS_WIDTH / 2 + 0.9) continue;
      gap = Math.min(gap, ahead - 0.6);
    }
    // Rote Ampel am Ende der Spur: Die Front hält an der Haltelinie.
    if (lane.light) {
      const light = net.lights[lane.light.index];
      const color = lightColor(input.time, light.offset, lane.light.group);
      const toStop = route.starts[index] + lane.poly.length - lane.hold - bus.s;
      if (color !== 'green' && toStop > -1) {
        const canStop = toStop > (bus.speed * bus.speed) / 8;
        if (color === 'red' || canStop) gap = Math.min(gap, toStop);
      }
    }
    // Vor einer Kreuzung: nur hinein, wenn auf dem Bogen und kurz dahinter kein anderes Fahrzeug fährt oder steht.
    const next = route.lanes[index + 1] !== undefined ? net.lanes[route.lanes[index + 1]] : null;
    if (next && next.road < 0 && !ignoreCross) {
      const toEnd = route.starts[index] + lane.poly.length - lane.hold - bus.s;
      if (toEnd < (bus.speed * bus.speed) / 4 + 6 && toEnd > -lane.hold && junctionBusy(index + 1, bus, input)) {
        gap = Math.min(gap, Math.max(0, toEnd));
      }
    }
    return gap - length * 0; // Die Front ist der Bezugspunkt.
  };

  /** Ist der Bogen (Index im Weg) belegt: ein fremdes Fahrzeug auf oder nahe am Bogen? */
  const junctionBusy = (index: number, bus: Bus, input: BusStepInput): boolean => {
    const route = routes[bus.line] as Route;
    const arcLane = net.lanes[route.lanes[index]];
    const target = route.lanes[index + 1];
    const p: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
    const samples = Math.max(2, Math.ceil(arcLane.poly.length / 3));
    for (const v of input.vehicles) {
      if (v.lane === route.lanes[index - 1]) continue;
      if (v.lane === target && v.s - VEHICLE_SPECS[v.kind].length / 2 > 3) continue;
      for (let k = 0; k <= samples; k++) {
        arcLane.poly.at((arcLane.poly.length * k) / samples, p);
        const reach = (BUS_WIDTH + VEHICLE_SPECS[v.kind].width) / 2 + 0.3 + (v.speed > 0.5 ? 1.4 : 0);
        if (Math.hypot(v.x - p.x, v.y - p.y) < reach) return true;
      }
    }
    for (const other of buses) {
      if (other === bus || other.line === bus.line) continue;
      for (let k = 0; k <= samples; k++) {
        arcLane.poly.at((arcLane.poly.length * k) / samples, p);
        if (Math.hypot(other.x - p.x, other.y - p.y) < BUS_WIDTH + 1) return true;
      }
    }
    return false;
  };

  const headway = (line: BusLine, night: number) => (night >= 0.5 ? line.headway.night : line.headway.day);

  const sim: BusSim = {
    buses,
    routes,
    fill(input) {
      lines.forEach((line, i) => {
        const route = routes[i];
        if (!route) return;
        // Ein Bus ungefähr ein Drittel der Strecke vor der Haltestelle (fest aus dem Schlüssel).
        const roll = keyedRandom(`life:bus:fill:${key}:${line.id}`)();
        const stopArc = route.stops[0] ?? route.length * 0.5;
        const arc = Math.max(route.begin + 20, stopArc - 40 - roll * 90);
        if (clearAt(route, arc, input.vehicles)) spawnAt(i, arc, 4);
      });
    },
    step(dt, input) {
      if (dt <= 0) return;
      // Abfahrten nach Takt; ist der Anfang der Strecke belegt, wartet der Bus bis zum nächsten Schritt.
      lines.forEach((line, i) => {
        const route = routes[i];
        if (!route || input.time < nextSpawn[i]) return;
        if (!clearAt(route, route.begin + 2, input.vehicles)) return;
        spawnAt(i, route.begin + 2, 5);
        const roll = keyedRandom(`life:bus:spawn:${key}:${line.id}:${spawned[i]}`)();
        nextSpawn[i] = input.time + headway(line, input.night) * (0.85 + roll * 0.3);
      });
      for (let i = buses.length - 1; i >= 0; i--) {
        const bus = buses[i];
        const route = routes[bus.line] as Route;
        const lineDef = lines[bus.line];
        const index = routeIndex(route, bus.s);
        const lane = net.lanes[route.lanes[index]];
        let gap = gapAhead(bus, input);
        // Haltestelle: die Front steht am Halteort.
        let stopGap = Number.POSITIVE_INFINITY;
        if (bus.stop < route.stops.length) stopGap = route.stops[bus.stop] - bus.s;
        let want: number;
        const cruise = Math.min(lane.speed * 0.92, 11.5);
        if (bus.dwell > 0) {
          want = 0;
          bus.dwell -= dt;
          if (bus.dwell <= 0) {
            bus.dwell = 0;
            bus.stop++;
          }
        } else {
          if (stopGap < gap) gap = stopGap;
          want = approachSpeed(cruise, gap, COMFORT, stopGap <= gap ? 0.2 : KEEP);
          if (bus.stop < route.stops.length && stopGap < 0.6 && bus.speed < 0.4) {
            const roll = keyedRandom(`life:bus:dwell:${key}:${lineDef.id}:${bus.id}`)();
            bus.dwell = BUS_DWELL.min + roll * (BUS_DWELL.max - BUS_DWELL.min);
            want = 0;
          }
        }
        const before = bus.speed;
        const hard = gap < 6 && bus.speed > 2 ? BRAKE : COMFORT;
        bus.speed = want > bus.speed ? Math.min(want, bus.speed + ACCEL * dt) : Math.max(want, bus.speed - hard * dt);
        bus.braking = bus.speed < before - 0.4 * dt || (bus.speed < 0.3 && (gap < 8 || bus.dwell > 0));
        bus.stuck = bus.speed < 0.3 && gap < 8 && bus.dwell === 0 ? bus.stuck + dt : Math.max(0, bus.stuck - dt * 2);
        if (bus.stuck > 40) bus.stuck = 0;
        bus.s += bus.speed * dt;
        // Das Ende des Weges: die ganze Länge des Busses muss draußen sein, dann verschwindet er.
        if (bus.s - lengthOf(bus) > route.length - 0.5) {
          buses.splice(i, 1);
          continue;
        }
        place(bus);
      }
    },
    movers() {
      const out: Mover[] = [];
      for (const bus of buses) {
        const route = routes[bus.line] as Route;
        const length = lengthOf(bus);
        for (let d = 0.8; d < length; d += 3) {
          routeAt(net, route, Math.max(0, bus.s - d), point);
          out.push({ x: point.x, y: point.y, onRoad: true });
        }
      }
      return out;
    },
    footprints() {
      const out: Footprint[] = [];
      for (const bus of buses) {
        const route = routes[bus.line] as Route;
        const length = lengthOf(bus);
        const sections =
          lines[bus.line].model === 'artic'
            ? [
                [0, 9.5],
                [10.5, 18.1],
              ]
            : [[0, 12]];
        for (const [from, to] of sections) {
          const a = routeAt(net, route, Math.max(0, bus.s - from), { x: 0, y: 0, dx: 1, dy: 0 });
          const b = routeAt(net, route, Math.max(0, bus.s - to), { x: 0, y: 0, dx: 1, dy: 0 });
          const dx = a.x - b.x;
          const dy = a.y - b.y;
          const len = Math.hypot(dx, dy) || 1;
          out.push({
            x: (a.x + b.x) / 2,
            y: (a.y + b.y) / 2,
            dx: dx / len,
            dy: dy / len,
            halfLength: (to - from) / 2,
            halfWidth: BUS_WIDTH / 2,
            kind: 'bus',
          });
        }
        void length;
      }
      return out;
    },
  };
  void Polyline;
  spawned = spawned.map(() => 0);
  return sim;
}

/** Sekunden, die ein Bus ab dem Wegbeginn bis zum Ende braucht (grob, nur zum Prüfen). */
export function routeTime(route: Route, cruise = 8): number {
  return route.length / cruise;
}
