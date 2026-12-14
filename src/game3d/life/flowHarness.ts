// Messlauf für den Verkehr am echten Kiez (Chlodwigplatz), von flow.test.ts und strict.test.ts benutzt: Die Simulation läuft
// in festen Schritten mit Autos, Rädern, allen Buslinien und der Stadtbahn (trafficWorld.ts, dieselbe Verbindung wie im
// Spiel), und wir messen, was ein Spieler sehen würde: stehen die Fahrzeuge die meiste Zeit? Bleibt eines ewig stehen?
// Schieben sich Körper ineinander?
//
// **Strenge Probe** (Auftrag „Im Verkehr fährt nichts mehr durch etwas anderes“): Die alte Probe prüfte alle 0,5 s nur
// Autos, Räder und Busse gegeneinander und zählte erst ab 0,2 m Tiefe; Bahn, geparkte Autos, das Auto des Spielers und
// abgestellte Räder fehlten ganz. Jetzt zählt jeder Schritt (30 Hz), jedes Paar, ab 5 cm, mit echten Maßen und der Lage,
// in der das Bild die Karosserie zeichnet (Fahrgestell, `followVehicle`): Autos, Lieferwagen, Taxis, Räder, Roller,
// Busse (in Stücken), die Wagen der Bahn, die geparkten Autos und Räder der Welt, ein Spielerauto als Attrappe, das alle 40 s
// an einen anderen Ort der Fahrbahn springt, und abgestellte Zweiräder auf der Fahrbahn. Gezählt wird nach Paar-Art
// (`FlowReport.overlaps`: Ereignisse, also Berührungen am Stück, und Stichproben).

import { keyedRandom } from '../../core';
import { KIEZ_CHLODWIGPLATZ as K } from '../world/data/chlodwigplatz';
import { buildHeadlessWorld } from '../world/testing/headless';
import { type Box, boxAt, overlapDepth } from './bodies';
import { BUS_WIDTH } from './busPlan';
import { AXLE_SHARE, createChassis, followVehicle } from './chassis';
import { Polyline } from './geom';
import { buildLanes } from './lanes';
import { CHLODWIGPLATZ_LIFE } from './places';
import { type createTraffic, type Mover, TRAFFIC_STEP, VEHICLE_SPECS, type Vehicle } from './traffic';
import { createTrafficWorld, vehicleBox } from './trafficWorld';
import { BUS_LINES } from './transit';

export { type Box, overlapDepth };

/** Bis hierhin (Meter um den Spieler) zählt die Probe Überlappungen. */
const SEE_RADIUS = 130;

export interface FlowReport {
  /** Anteil der Fahrzeuge (Stichproben), die stehen. */
  standing: number;
  /** Längste Zeit, die ein Fahrzeug ununterbrochen stand (Sekunden), ohne Halt an der Haltestelle. */
  longestIdle: number;
  /** Wie viele Fahrzeuge länger als 60 s standen. */
  idleOver60: number;
  /** Berührungen am Stück (über 5 cm tief), nach Paar-Art (zum Beispiel `car/tram`), in der Lage, die das Bild zeichnet. */
  overlaps: Map<string, number>;
  /** Dasselbe in Stichproben (jeder Schritt, in dem sich das Paar überlappt). */
  overlapSamples: Map<string, number>;
  /** Berührungen nach der Lage der Simulation (Mitte der Spur, ohne Fahrgestell), zum Vergleich. */
  simOverlaps: Map<string, number>;
  worstOverlap: number;
  /** Wo und wann die tiefste Überlappung war (zum Nachsehen). */
  worstAt: string;
  /** Gefahrene Strecke je Linie (größter Wert eines Busses) und Zahl der Halte. */
  busDistance: Map<string, number>;
  busStops: number;
  /** Fahrzeuge, die wegen Dauerstillstand entfernt wurden. */
  removed: number;
  /** Züge, die in der Zeit durchgefahren sind, und wie lange (Sekunden) einer wegen eines Hindernisses stand. */
  trains: number;
  tramHeld: number;
  samples: number;
  /** Größte Querbeschleunigung (m/s²) und größte Änderung der Drehrate je Schritt (rad/s) unter Autos. */
  maxLateral: number;
  maxYawJump: number;
  /** Zum Suchen von Knoten: wodurch Fahrzeuge gebremst wurden, als sie 20 s still standen (Art der Bremse ohne Nummern). */
  stuckWhy: Map<string, number>;
  /** Wer die stehenden Fahrzeuge letztlich aufhält (Wurzel der Schlange, alle 3 s gezählt): Art des Grundes und Spur. */
  rootWhy: Map<string, number>;
  /** Was die Bahn hält: Art, Spur und Grund des Fahrzeugs im Gleis (Sekunden). */
  tramWhy: Map<string, number>;
  /** Längste Zeit, die ein Zug am Stück gehalten wurde (Sekunden). */
  tramHeldMax: number;
  /** Mittlere Zahl der Fahrzeuge (Autos, Räder, Busse) in der Welt. */
  meanVehicles: number;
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
  /** Stadtbahn (Standard: ja). */
  trams?: boolean;
  /** Geparkte Autos und Räder der Welt als Körper (Standard: ja; baut die Welt, dauert einige Sekunden). */
  parked?: boolean;
  /** Spielerauto-Attrappe und abgestellte Zweiräder auf der Fahrbahn (Standard: ja). */
  dummies?: boolean;
  /** Verkehr und Bahn kennen sich (Standard: ja); `false` misst den Stand vor der Verbindung. */
  coupled?: boolean;
}

/** Die Welt des laufenden `runFlow` (für Nachforschungen im `watch`-Rückruf). */
export const current: { world: ReturnType<typeof createTrafficWorld> | null } = { world: null };

export const net = buildLanes(K.roads, { half: K.half, lights: CHLODWIGPLATZ_LIFE.lights });
const rails = K.roads.filter((road) => road.class === 'rail').map((road) => new Polyline(road.line));

let parkedCache: Box[] | null = null;
/** Geparkte Autos und Räder der Welt als Körper (einmal gebaut). */
export function parkedBoxes(): Box[] {
  if (parkedCache) return parkedCache;
  const world = buildHeadlessWorld(K);
  parkedCache = world.props.parked.near(0, 0, 1e4).map((c) => ({
    x: c.x,
    y: c.y,
    dx: Math.cos(c.heading),
    dy: Math.sin(c.heading),
    hl: c.hx,
    hw: c.hz,
    owner: 100000 + c.id,
    tag: c.model === 'bike' || c.model === 'escooter' ? 'parkedbike' : 'parked',
  }));
  return parkedCache;
}

/** Gruppe fürs Zählen: Autos, Lieferwagen, Räder, Roller bleiben getrennt. */
const groupOf = (tag: string): string => {
  if (tag === 'hatch' || tag === 'sedan' || tag === 'taxi') return 'car';
  if (tag === 'escooter') return 'scooter';
  return tag;
};

const STATIC_GROUPS = new Set(['parked', 'parkedbike', 'standing']);

interface Dummy {
  box: Box;
  until: number;
}

export function runFlow(
  options: FlowOptions = {},
  watch?: (info: { time: number; boxes: Box[]; pair: [Box, Box]; depth: number; first: boolean }) => void,
): FlowReport & {
  traffic: ReturnType<typeof createTrafficWorld>['traffic'];
  world: ReturnType<typeof createTrafficWorld>;
} {
  const key = options.key ?? 'flow';
  const world = createTrafficWorld({
    net,
    half: K.half,
    key,
    rails,
    stop: { x: CHLODWIGPLATZ_LIFE.stop[0], y: CHLODWIGPLATZ_LIFE.stop[1] },
    lines: options.buses === false ? [] : BUS_LINES,
    trams: options.trams !== false,
    coupled: options.coupled,
  });
  const { traffic, buses } = world;
  current.world = world;
  const player = options.player ?? { x: 0, y: -60 };
  const baseMovers: Mover[] = options.movers ?? [{ x: player.x, y: player.y, onRoad: false }];
  const movers: Mover[] = [...baseMovers];
  const mix = { cars: options.cars ?? 18, bikes: options.bikes ?? 6 };
  const rng = keyedRandom(`strict:${key}`);
  const parked =
    options.parked === false ? [] : parkedBoxes().filter((b) => Math.hypot(b.x - player.x, b.y - player.y) < 190);
  let time = 0;
  const solids: Box[] = [];
  const input = () => ({ player, movers, mix, time, night: 0, solids });
  world.fill(input());
  const steps = Math.round((options.seconds ?? 300) / TRAFFIC_STEP);
  const report: FlowReport = {
    standing: 0,
    longestIdle: 0,
    idleOver60: 0,
    overlaps: new Map(),
    overlapSamples: new Map(),
    simOverlaps: new Map(),
    worstOverlap: 0,
    worstAt: '',
    busDistance: new Map(),
    busStops: 0,
    removed: 0,
    trains: 0,
    tramHeld: 0,
    samples: 0,
    maxLateral: 0,
    maxYawJump: 0,
    stuckWhy: new Map(),
    rootWhy: new Map(),
    tramWhy: new Map(),
    tramHeldMax: 0,
    meanVehicles: 0,
  };
  let vehicleSum = 0;
  let vehicleCount = 0;
  const wasStuck = new Set<number>();
  const heldFor = new Map<number, number>();
  let standing = 0;
  const over60 = new Set<number>();
  const lastFront = new Map<number, number>();
  const travelled = new Map<number, number>();
  const wasDwelling = new Set<number>();
  const lastYaw = new Map<number, number>();
  const lastRate = new Map<number, number>();
  const lastLane = new Map<number, number>();
  const seenTrains = new Set<number>();
  const chassis = new Map<number, ReturnType<typeof createChassis>>();
  const active = new Set<number>();
  const body = { x: 0, y: 0 };
  const touching = new Set<string>();
  const touchingSim = new Set<string>();
  // Attrappen: ein Spielerauto und abgestellte Zweiräder.
  const dummyCar: { current: Dummy | null } = { current: null };
  const dummyBikes: Dummy[] = [];
  let nextDummy = 20;
  const roadLanes = net.roadLanes;
  const dummyEnabled = options.dummies !== false;

  /** Ein Platz auf der Fahrbahn für eine Attrappe, an dem gerade kein Körper steht (Abstand 1 m). */
  const placeDummy = (hl: number, hw: number, kind: 'car' | 'bike', id: number): Box | null => {
    const bodies = world.vehicleBoxes([]);
    for (let attempt = 0; attempt < 30; attempt++) {
      const lane = net.lanes[roadLanes[Math.floor(rng() * roadLanes.length)]];
      const s = rng() * lane.poly.length;
      const p = lane.poly.at(s);
      if (Math.hypot(p.x - player.x, p.y - player.y) > 110) continue;
      // Ein Auto steht mal quer, mal gerade; Zweiräder am rechten Rand.
      const side = kind === 'bike' ? lane.bikeSide : (rng() - 0.5) * 1.6;
      const turn = kind === 'car' ? (rng() < 0.35 ? (rng() - 0.5) * 1.2 : 0) : (rng() - 0.5) * 0.5;
      const heading = Math.atan2(p.dy, p.dx) + turn;
      const box = boxAt(
        p.x + p.dy * side,
        p.y - p.dx * side,
        heading,
        hl + 0.3,
        hw + 0.3,
        kind === 'car' ? 'player' : 'standing',
        id,
      );
      let free = true;
      for (const o of [...bodies, ...parked]) if (overlapDepth(box, o) > 0) free = false;
      if (!free) continue;
      return { ...box, hl, hw };
    }
    return null;
  };

  const sampleEvery = 1;
  for (let i = 0; i < steps; i++) {
    time += TRAFFIC_STEP;
    if (dummyEnabled) {
      if (time >= nextDummy) {
        nextDummy = time + 40;
        const c = placeDummy(2.2, 0.95, 'car', 200001);
        dummyCar.current = c ? { box: c, until: time + 40 } : null;
        dummyBikes.length = 0;
        for (let k = 0; k < 2; k++) {
          const b = placeDummy(k === 0 ? 0.9 : 0.6, k === 0 ? 0.28 : 0.25, 'bike', 200010 + k);
          if (b) dummyBikes.push({ box: b, until: time + 40 });
        }
        solids.length = 0;
        if (dummyCar.current) solids.push(dummyCar.current.box);
        for (const b of dummyBikes) solids.push(b.box);
        // Vor der Verbindung kannte der Verkehr das Auto des Spielers nur als drei Punkte (`movers`), sonst nichts.
        movers.length = 0;
        movers.push(...baseMovers);
        if (options.coupled === false && dummyCar.current) {
          const car = dummyCar.current.box;
          for (const k of [-0.85, 0, 0.85])
            movers.push({ x: car.x + car.dx * car.hl * k, y: car.y + car.dy * car.hl * k, onRoad: true });
        }
      }
    }
    world.update(TRAFFIC_STEP, input());
    for (const run of world.tram.runs) {
      if (run.state.active) seenTrains.add(run.dep.id);
      if (run.held && run.state.active && !run.state.dwelling) {
        report.tramHeld += TRAFFIC_STEP;
        const m = /^(\w+)#(-?\d+)/.exec(run.why);
        const who = m
          ? [...traffic.vehicles, ...traffic.buses].find((v) => v.id === Math.abs(Number(m[2])))
          : undefined;
        const kind = who
          ? `${m?.[1]} lane ${who.lane} ${who.why.replace(/[0-9.]+/g, '#')}`
          : run.why.replace(/[0-9.-]+/g, '#');
        report.tramWhy.set(kind, (report.tramWhy.get(kind) ?? 0) + TRAFFIC_STEP);
      }
      const hold = heldFor.get(run.dep.id) ?? 0;
      heldFor.set(run.dep.id, run.held && !run.state.dwelling ? hold + TRAFFIC_STEP : 0);
      report.tramHeldMax = Math.max(report.tramHeldMax, heldFor.get(run.dep.id) ?? 0);
    }
    for (const v of traffic.vehicles) {
      if (v.idle > report.longestIdle && !v.excused) report.longestIdle = v.idle;
      if (v.idle > 60) over60.add(v.id);
      if (v.idle > 20 && !wasStuck.has(v.id) && !v.excused) {
        wasStuck.add(v.id);
        const kind = `${v.bus ? 'bus' : 'car'} ${v.why.replace(/[0-9.]+/g, '#')} @${v.lane}`;
        report.stuckWhy.set(kind, (report.stuckWhy.get(kind) ?? 0) + 1);
      }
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
    // Fahrgestelle nachführen (jeden Schritt, wie das Bild) und die Körper einsammeln.
    const shown: Box[] = [];
    const sim: Box[] = [];
    active.clear();
    for (const v of traffic.vehicles) {
      active.add(v.id);
      const spec = VEHICLE_SPECS[v.kind];
      let ch = chassis.get(v.id);
      if (!ch) {
        ch = createChassis(v.x, v.y, v.dx, v.dy, spec.length * AXLE_SHARE);
        chassis.set(v.id, ch);
      }
      followVehicle(ch, v.x, v.y, v.dx, v.dy, v.kappa, spec.length, body);
      shown.push({
        x: body.x,
        y: body.y,
        dx: ch.hx,
        dy: ch.hy,
        hl: spec.length / 2,
        hw: spec.width / 2,
        owner: v.id,
        tag: v.kind,
      });
      sim.push(vehicleBox(v));
    }
    for (const id of chassis.keys()) if (!active.has(id)) chassis.delete(id);
    if (time < 30 || i % sampleEvery !== 0) continue;
    if (i % 90 === 0) {
      const all = [...traffic.vehicles, ...traffic.buses];
      const byId = new Map(all.map((v) => [v.id, v]));
      for (const v of all) {
        if (v.speed >= 0.3) continue;
        let root = v;
        for (let hop = 0; hop < 30; hop++) {
          const m = /^(?:follow|merge) (\d+)/.exec(root.why);
          const next = m ? byId.get(Number(m[1])) : undefined;
          if (!next || next === root) break;
          root = next;
        }
        const kind = `${root.why.replace(/[0-9.]+/g, '#') || (root.bus?.dwell ? 'dwell' : 'free')} @${root.lane}`;
        report.rootWhy.set(kind, (report.rootWhy.get(kind) ?? 0) + 1);
      }
    }
    vehicleSum += traffic.vehicles.length + traffic.buses.length;
    vehicleCount++;
    for (const v of [...traffic.vehicles, ...traffic.buses]) {
      report.samples++;
      if (v.speed < 0.3) standing++;
    }
    const others = world.vehicleBoxes([]).filter((b) => b.tag === 'bus' || b.tag === 'tram');
    for (const b of others) {
      shown.push(b);
      sim.push(b);
    }
    for (const b of solids) {
      shown.push(b);
      sim.push(b);
    }
    for (const [set, boxes, store] of [
      [touching, shown, report.overlaps],
      [touchingSim, sim, report.simOverlaps],
    ] as const) {
      const now = new Set<string>();
      const cell = new Map<string, number[]>();
      const all = set === touching ? [...boxes, ...parked] : boxes;
      all.forEach((b, index) => {
        const reach = Math.max(b.hl, b.hw) * 1.5;
        for (let gx = Math.floor((b.x - reach) / 12); gx <= Math.floor((b.x + reach) / 12); gx++)
          for (let gy = Math.floor((b.y - reach) / 12); gy <= Math.floor((b.y + reach) / 12); gy++) {
            const k = `${gx},${gy}`;
            const list = cell.get(k);
            if (list) list.push(index);
            else cell.set(k, [index]);
          }
      });
      const done = new Set<string>();
      for (const list of cell.values()) {
        for (let x = 0; x < list.length; x++) {
          for (let y = x + 1; y < list.length; y++) {
            const a = all[list[x]];
            const b = all[list[y]];
            if (a.owner === b.owner) continue;
            // Nur, was der Spieler sehen kann (am Rand der Karte wenden die Autos auf engstem Raum).
            if (Math.hypot(a.x - player.x, a.y - player.y) > SEE_RADIUS) continue;
            const ga = groupOf(a.tag);
            const gb = groupOf(b.tag);
            if (STATIC_GROUPS.has(ga) && STATIC_GROUPS.has(gb)) continue;
            const id = a.owner < b.owner ? `${a.owner}|${b.owner}` : `${b.owner}|${a.owner}`;
            if (done.has(id)) continue;
            const depth = overlapDepth(a, b);
            if (depth <= 0.05) continue;
            done.add(id);
            now.add(id);
            const pair = [ga, gb].sort().join('/');
            if (set === touching) {
              report.overlapSamples.set(pair, (report.overlapSamples.get(pair) ?? 0) + 1);
              if (depth > report.worstOverlap) {
                report.worstOverlap = depth;
                report.worstAt = `${pair} t=${time.toFixed(1)} (${a.x.toFixed(1)},${a.y.toFixed(1)}) ${depth.toFixed(2)}`;
              }
              watch?.({ time, boxes: all, pair: [a, b], depth, first: !touching.has(id) });
            }
            if (!set.has(id)) store.set(pair, (store.get(pair) ?? 0) + 1);
          }
        }
      }
      set.clear();
      for (const id of now) set.add(id);
    }
  }
  report.standing = standing / Math.max(1, report.samples);
  report.idleOver60 = over60.size;
  report.busStops = wasDwelling.size;
  report.removed = traffic.removedStuck;
  report.trains = seenTrains.size;
  report.meanVehicles = vehicleSum / Math.max(1, vehicleCount);
  return { ...report, traffic, world };
}

/** Körper aller Fahrzeuge als gedrehte Rechtecke; Busse in 3-Meter-Stücken entlang der Route (für laneAudit.test.ts). */
export function bodiesOf(
  vehicles: readonly Vehicle[],
  buses: unknown,
  traffic: ReturnType<typeof createTraffic>,
): Box[] {
  const out: Box[] = [];
  for (const v of vehicles) out.push(vehicleBox(v));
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
