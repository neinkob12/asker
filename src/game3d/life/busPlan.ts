// Busse: Linien (transit.ts) fahren feste Wege über die Fahrspuren (lanes.ts) und halten an ihren Haltestellen. Das
// Fahren selbst übernimmt der Verkehr (traffic.ts): Busse sind dort Fahrzeuge mit Route und langem Körper, also mit
// denselben Regeln wie die Autos (Abstand, Ampeln, Reservierung der Kreuzungsbögen, Körperprüfung). Hier steht, was
// nur Busse brauchen: der Weg einer Linie, der Fahrplan (Takt, Abfahrten) und die Sicht für das Bild (Front auf der
// Route, Rechtecke der Wagenteile). Reine Logik ohne three.js, getestet in busPlan.test.ts. Zufall nur aus Schlüsseln.

import { keyedRandom } from '../../core';
import type { LinePoint } from './geom';
import type { LaneNet } from './lanes';
import type { RoutePlan, TrafficSim } from './traffic';
import { routeIndexOf } from './traffic';
import { BUS_LINES, type BusLine, type Footprint, type Waypoint } from './transit';

/** Länge der Busse (Meter) und Breite. */
export const BUS_LENGTH = { solo: 12, artic: 18.1 } as const;
export const BUS_WIDTH = 2.56;

export type Route = RoutePlan;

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
export const routeIndex = routeIndexOf;

export function routeAt(net: LaneNet, route: Route, arc: number, out: LinePoint): LinePoint {
  const index = routeIndex(route, arc);
  return net.lanes[route.lanes[index]].poly.at(Math.max(0, arc - route.starts[index]), out);
}

// ------------------------------------------------------------------------------------------------ Simulation

/** Ein Bus für das Bild: Front auf der Route und ob er bremst. */
export interface Bus {
  id: number;
  line: number;
  /** Bogenlänge der Front auf dem Weg, jetzt und im Schritt davor (das Bild blendet dazwischen über). */
  s: number;
  prevS: number;
  speed: number;
  /** Nächste Haltestelle (Index in route.stops); gleich der Zahl der Halte, wenn keine mehr kommt. */
  stop: number;
  /** Sekunden Halt, die noch bleiben (> 0: steht an der Haltestelle). */
  dwell: number;
  braking: boolean;
  /** Sekunden Stillstand ohne guten Grund (zum Prüfen). */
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
}

export interface BusSim {
  readonly buses: Bus[];
  readonly routes: readonly (Route | null)[];
  /** Fahrplan (neue Busse) und Sicht auf die Busse des Verkehrs; die Fahrt selbst rechnet `traffic.step`. */
  step(input: BusStepInput): void;
  /** Setzt je Linie einen Bus mitten auf die Strecke (Start des Bildes). */
  fill(input: BusStepInput): void;
  /** Entfernt alle Busse (Sprung des Spielers). */
  clear(): void;
  footprints(): Footprint[];
}

export function createBusSim(
  net: LaneNet,
  half: number,
  key: string,
  traffic: TrafficSim,
  lines: readonly BusLine[] = BUS_LINES,
): BusSim {
  const routes = lines.map((line) => buildRoute(net, line, half));
  const buses: Bus[] = [];
  const views = new Map<number, Bus>();
  const nextSpawn = lines.map((line) => line.offset);
  const spawned = lines.map(() => 0);

  const lengthOf = (line: number) => BUS_LENGTH[lines[line].model];

  const spawnAt = (lineIndex: number, centerArc: number, speed: number): boolean => {
    const route = routes[lineIndex] as Route;
    const length = lengthOf(lineIndex);
    if (!traffic.routeClear(route, centerArc - length / 2, length)) return false;
    traffic.spawnBus(route, lineIndex, centerArc, length, BUS_WIDTH, speed);
    spawned[lineIndex]++;
    return true;
  };

  const headway = (line: BusLine, night: number) => (night >= 0.5 ? line.headway.night : line.headway.day);

  /** Aktualisiert die Sicht auf die Busse aus dem Verkehr. */
  const sync = () => {
    buses.length = 0;
    const seen = new Set<number>();
    for (const v of traffic.buses) {
      const run = v.bus;
      if (!run) continue;
      seen.add(v.id);
      const front = run.route.starts[run.index] + v.s + v.length / 2;
      let view = views.get(v.id);
      if (!view) {
        view = {
          id: v.id,
          line: run.line,
          s: front,
          prevS: front,
          speed: v.speed,
          stop: run.stop,
          dwell: run.dwell,
          braking: v.braking,
          stuck: v.stuck,
          x: v.x,
          y: v.y,
          dx: v.dx,
          dy: v.dy,
        };
        views.set(v.id, view);
      }
      view.prevS = view.s;
      view.s = front;
      view.speed = v.speed;
      view.stop = run.stop;
      view.dwell = run.dwell;
      view.braking = v.braking;
      view.stuck = v.stuck;
      view.x = v.x;
      view.y = v.y;
      view.dx = v.dx;
      view.dy = v.dy;
      buses.push(view);
    }
    for (const id of views.keys()) if (!seen.has(id)) views.delete(id);
  };

  const sim: BusSim = {
    buses,
    routes,
    fill() {
      lines.forEach((line, i) => {
        const route = routes[i];
        if (!route) return;
        // Ein Bus ungefähr ein Drittel der Strecke vor der Haltestelle (fest aus dem Schlüssel).
        const roll = keyedRandom(`life:bus:fill:${key}:${line.id}`)();
        const stopArc = route.stops[0] ?? route.length * 0.5;
        const arc = Math.max(route.begin + 20, stopArc - 40 - roll * 90) - lengthOf(i) / 2;
        spawnAt(i, Math.max(lengthOf(i) / 2 + 1, arc), 4);
      });
      sync();
    },
    step(input) {
      // Abfahrten nach Takt; ist der Anfang der Strecke belegt, wartet der Bus bis zum nächsten Schritt.
      lines.forEach((line, i) => {
        const route = routes[i];
        if (!route || input.time < nextSpawn[i]) return;
        if (!spawnAt(i, route.begin + lengthOf(i) / 2 + 2, 5)) return;
        const roll = keyedRandom(`life:bus:spawn:${key}:${line.id}:${spawned[i]}`)();
        nextSpawn[i] = input.time + headway(line, input.night) * (0.85 + roll * 0.3);
      });
      sync();
    },
    clear() {
      traffic.buses.length = 0;
      buses.length = 0;
      views.clear();
    },
    footprints() {
      const out: Footprint[] = [];
      for (const bus of buses) {
        const route = routes[bus.line] as Route;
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
      }
      return out;
    },
  };
  return sim;
}

/** Sekunden, die ein Bus ab dem Wegbeginn bis zum Ende braucht (grob, nur zum Prüfen). */
export function routeTime(route: Route, cruise = 8): number {
  return route.length / cruise;
}
