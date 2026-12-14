// Messlauf für den Verkehr am echten Kiez (Chlodwigplatz), von flow.test.ts benutzt: Die Simulation läuft in festen
// Schritten mit Autos, Rädern und allen Buslinien, und wir messen, was ein Spieler sehen würde: stehen die Fahrzeuge die
// meiste Zeit? Bleibt eines ewig stehen? Schieben sich Körper ineinander? Kommen die Busse voran?

import { KIEZ_CHLODWIGPLATZ as K } from '../world/data/chlodwigplatz';
import { BUS_WIDTH, createBusSim } from './busPlan';
import { buildLanes } from './lanes';
import { CHLODWIGPLATZ_LIFE } from './places';
import { createTraffic, type Mover, TRAFFIC_STEP, type Vehicle } from './traffic';
import { BUS_LINES } from './transit';

export interface Box {
  x: number;
  y: number;
  dx: number;
  dy: number;
  hl: number;
  hw: number;
  /** Gleicher Besitzer (Wagenteile eines Busses) überlappen sich nicht gegenseitig. */
  owner: number;
  tag: string;
}

/** Tiefe, mit der sich zwei gedrehte Rechtecke überlappen (0: keine Überlappung). */
export function overlapDepth(a: Box, b: Box): number {
  let min = Number.POSITIVE_INFINITY;
  for (const [ax, ay] of [
    [a.dx, a.dy],
    [-a.dy, a.dx],
    [b.dx, b.dy],
    [-b.dy, b.dx],
  ]) {
    const span = (o: Box): [number, number] => {
      const c = o.x * ax + o.y * ay;
      const r = o.hl * Math.abs(o.dx * ax + o.dy * ay) + o.hw * Math.abs(-o.dy * ax + o.dx * ay);
      return [c - r, c + r];
    };
    const [a0, a1] = span(a);
    const [b0, b1] = span(b);
    const d = Math.min(a1, b1) - Math.max(a0, b0);
    if (d <= 0) return 0;
    min = Math.min(min, d);
  }
  return min;
}

export interface FlowReport {
  /** Anteil der Fahrzeuge (Stichproben), die stehen. */
  standing: number;
  /** Längste Zeit, die ein Fahrzeug ununterbrochen stand (Sekunden), ohne Halt an der Haltestelle. */
  longestIdle: number;
  /** Wie viele Fahrzeuge länger als 60 s standen. */
  idleOver60: number;
  /** Stichproben mit Überlappung über 0,2 m, nach Paarung, und die größte Tiefe. */
  overlaps: Map<string, number>;
  worstOverlap: number;
  /** Gefahrene Strecke je Linie (größter Wert eines Busses) und Zahl der Halte. */
  busDistance: Map<string, number>;
  busStops: number;
  /** Fahrzeuge, die wegen Dauerstillstand entfernt wurden. */
  removed: number;
  samples: number;
  /** Größte Querbeschleunigung (m/s²) und größte Änderung der Drehrate je Schritt (rad/s) unter Autos. */
  maxLateral: number;
  maxYawJump: number;
}

export interface FlowOptions {
  seconds?: number;
  key?: string;
  player?: { x: number; y: number };
  /** Personen auf der Fahrbahn (zum Beispiel jemand, der mitten auf der Straße steht). */
  movers?: Mover[];
  cars?: number;
  bikes?: number;
  buses?: boolean;
}

export const net = buildLanes(K.roads, { half: K.half, lights: CHLODWIGPLATZ_LIFE.lights });

export function runFlow(
  options: FlowOptions = {},
  watch?: (info: {
    time: number;
    traffic: ReturnType<typeof createTraffic>;
    boxes: Box[];
    pair: [Box, Box];
    depth: number;
  }) => void,
): FlowReport & { traffic: ReturnType<typeof createTraffic> } {
  const key = options.key ?? 'flow';
  const traffic = createTraffic(net, key);
  const buses = createBusSim(net, K.half, key, traffic, options.buses === false ? [] : BUS_LINES);
  const player = options.player ?? { x: 0, y: -60 };
  const movers: Mover[] = options.movers ?? [{ x: player.x, y: player.y, onRoad: false }];
  const mix = { cars: options.cars ?? 18, bikes: options.bikes ?? 6 };
  let time = 0;
  traffic.fill({ player, movers, mix, time });
  buses.fill({ time, night: 0 });
  const steps = Math.round((options.seconds ?? 300) / TRAFFIC_STEP);
  const report: FlowReport = {
    standing: 0,
    longestIdle: 0,
    idleOver60: 0,
    overlaps: new Map(),
    worstOverlap: 0,
    busDistance: new Map(),
    busStops: 0,
    removed: 0,
    samples: 0,
    maxLateral: 0,
    maxYawJump: 0,
  };
  let standing = 0;
  const over60 = new Set<number>();
  const lastFront = new Map<number, number>();
  const travelled = new Map<number, number>();
  const wasDwelling = new Set<number>();
  const lastYaw = new Map<number, number>();
  const lastRate = new Map<number, number>();
  const lastLane = new Map<number, number>();
  const sampleEvery = Math.round(0.5 / TRAFFIC_STEP);
  const tmp = { x: 0, y: 0, dx: 1, dy: 0 };
  for (let i = 0; i < steps; i++) {
    time += TRAFFIC_STEP;
    traffic.step(TRAFFIC_STEP, { player, movers, mix, time });
    buses.step({ time, night: 0 });
    for (const v of traffic.vehicles) {
      if (v.idle > report.longestIdle && !v.excused) report.longestIdle = v.idle;
      if (v.idle > 60) over60.add(v.id);
      // Querbeschleunigung und Drehrate der Bahn (Autos, nicht Räder).
      if (v.kind !== 'bike' && v.kind !== 'escooter') {
        report.maxLateral = Math.max(report.maxLateral, v.speed * v.speed * Math.abs(v.kappa));
        const yaw = Math.atan2(v.dy, v.dx);
        const before = lastYaw.get(v.id);
        // Nur auf Spuren, die keine Wendeschleife sind (Radius unter 3 m an Sackgassen).
        const gentle = net.lanes[v.lane].poly.limitAt(v.s) >= 2.6 && lastLane.get(v.id) === v.lane;
        lastLane.set(v.id, v.lane);
        if (before !== undefined && gentle) {
          let d = yaw - before;
          while (d > Math.PI) d -= Math.PI * 2;
          while (d < -Math.PI) d += Math.PI * 2;
          const rate = d / TRAFFIC_STEP;
          const prev = lastRate.get(v.id);
          if (prev !== undefined) report.maxYawJump = Math.max(report.maxYawJump, Math.abs(rate - prev));
          lastRate.set(v.id, rate);
        }
        lastYaw.set(v.id, yaw);
      }
    }
    for (const b of buses.buses) {
      const before = lastFront.get(b.id);
      if (before !== undefined) {
        const total = (travelled.get(b.id) ?? 0) + Math.max(0, b.s - before);
        travelled.set(b.id, total);
        const line = BUS_LINES[b.line].id;
        report.busDistance.set(line, Math.max(report.busDistance.get(line) ?? 0, total));
      }
      lastFront.set(b.id, b.s);
      if (b.dwell > 0) wasDwelling.add(b.id);
    }
    if (time < 30 || i % sampleEvery !== 0) continue;
    for (const v of [...traffic.vehicles, ...traffic.buses]) {
      report.samples++;
      if (v.speed < 0.3) standing++;
    }
    const boxes = bodiesOf(traffic.vehicles, buses, traffic);
    for (let a = 0; a < boxes.length; a++) {
      for (let b = a + 1; b < boxes.length; b++) {
        if (boxes[a].owner === boxes[b].owner) continue;
        const depth = overlapDepth(boxes[a], boxes[b]);
        if (depth <= 0.2) continue;
        const pair = [boxes[a].tag, boxes[b].tag].sort().join('/');
        report.overlaps.set(pair, (report.overlaps.get(pair) ?? 0) + 1);
        report.worstOverlap = Math.max(report.worstOverlap, depth);
        watch?.({ time, traffic, boxes, pair: [boxes[a], boxes[b]], depth });
      }
    }
  }
  void tmp;
  report.standing = standing / Math.max(1, report.samples);
  report.idleOver60 = over60.size;
  report.busStops = wasDwelling.size;
  report.removed = traffic.removedStuck;
  return { ...report, traffic };
}

/** Körper aller Fahrzeuge als gedrehte Rechtecke; Busse in 3-Meter-Stücken entlang der Route. */
export function bodiesOf(
  vehicles: readonly Vehicle[],
  buses: ReturnType<typeof createBusSim>,
  traffic: ReturnType<typeof createTraffic>,
): Box[] {
  const out: Box[] = [];
  for (const v of vehicles) {
    out.push({ x: v.x, y: v.y, dx: v.dx, dy: v.dy, hl: v.length / 2, hw: v.width / 2, owner: v.id, tag: v.kind });
  }
  const p = { x: 0, y: 0, dx: 1, dy: 0 };
  const q = { x: 0, y: 0, dx: 1, dy: 0 };
  for (const v of traffic.buses) {
    const run = v.bus;
    if (!run) continue;
    const center = run.route.starts[run.index] + v.s;
    const pieces = Math.ceil(v.length / 3);
    const piece = v.length / pieces;
    for (let k = 0; k < pieces; k++) {
      const arc = center + v.length / 2 - piece * (k + 0.5);
      traffic.routePoint(run.route, Math.max(0, arc + piece / 2), p);
      traffic.routePoint(run.route, Math.max(0, arc - piece / 2), q);
      const dx = p.x - q.x;
      const dy = p.y - q.y;
      const len = Math.hypot(dx, dy) || 1;
      out.push({
        x: (p.x + q.x) / 2,
        y: (p.y + q.y) / 2,
        dx: dx / len,
        dy: dy / len,
        hl: piece / 2,
        hw: BUS_WIDTH / 2,
        owner: -v.id,
        tag: 'bus',
      });
    }
  }
  void buses;
  return out;
}
