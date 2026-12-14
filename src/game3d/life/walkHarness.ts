// Messlauf für die Passanten am echten Kiez (Chlodwigplatz), ohne Browser: Die Welt wird wie in den Zutrittstests gebaut
// (world/testing/headless.ts), das Wegnetz mit den echten Übergängen, dazu Verkehr mit Ampeln, ein Spieler, der durch die
// Menge geht. Je Schritt wird je Passant aufgezeichnet, wo er ist, wohin er sich bewegt und wohin sein Körper zeigt, und
// gezählt, was nicht sein soll: rückwärts oder seitwärts gehen, Zappeln, Wege über die Fahrbahn abseits der Übergänge,
// durch Wände und Möbel, durch andere, Auftauchen im Blickfeld. Benutzt von walkers.test.ts und für die Zahlen im README.

import { keyedRandom } from '../../core';
import { LAB_SHOPS } from '../lab/views';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { AreaIndex } from '../world/geo';
import { buildGround } from '../world/ground';
import { buildHeadlessWorld, type HeadlessWorld } from '../world/testing/headless';
import { type CrowdMix, createCrowd, type Walker } from './crowd';
import { angleDelta, segmentDistance } from './geom';
import { buildLanes, lightColor } from './lanes';
import { findWalkPath, smoothWalkPath } from './paths';
import { CHLODWIGPLATZ_LIFE } from './places';
import { createCrossingSignals } from './signals';
import { createTraffic, TRAFFIC_STEP } from './traffic';
import { createWalkSetup, type WalkSetup } from './walkEnv';

/** Die Mischung am Tag (wie in index.ts). */
export const DAY_MIX: CrowdMix = {
  count: 36,
  kinds: { stroll: 4, shopper: 3, dog: 1.5, jogger: 1, stroller: 1.1, phone: 2, couple: 1.7, elder: 1.6 },
};

export interface WalkWorld3 {
  world: HeadlessWorld;
  setup: WalkSetup;
  crossings: ReturnType<typeof buildGround>['crossings'];
}

let cached: WalkWorld3 | null = null;

/** Die Welt (einmal gebaut, das dauert ein paar Sekunden). */
export function walkWorld(): WalkWorld3 {
  if (cached) return cached;
  const world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS);
  const blocks = new AreaIndex(world.data.blocks, 24);
  const ground = buildGround(world.data, world.materials, blocks);
  const setup = createWalkSetup({ ...world, crossings: ground.crossings }, CHLODWIGPLATZ_LIFE);
  cached = { world, setup, crossings: ground.crossings };
  return cached;
}

export interface WalkProbeOptions {
  /** Spielzeit in Sekunden. */
  seconds?: number;
  /** Schritt (Sekunden). */
  dt?: number;
  key?: string;
  mix?: CrowdMix;
  rain?: boolean;
  /** Mit Verkehr (Ampeln, Fahrzeuge). */
  traffic?: boolean;
  /** Der Spieler bleibt stehen (sonst geht er durch die Menge). */
  stillPlayer?: boolean;
}

export interface WalkReport {
  /** Gesamte Gehzeit aller Passanten (Sekunden mit Tempo über 0,3 m/s), Zahl der Passanten, Schritte. */
  walkSeconds: number;
  walkers: number;
  steps: number;
  /** Körper zeigt mehr als 60° von der Bewegung weg (Anteil der Gehzeit) und längste zusammenhängende Dauer. */
  backwardShare: number;
  backwardLongest: number;
  /** Mehr als 120° (richtig rückwärts). */
  reverseShare: number;
  /** Richtungswechsel der Bewegung über 90° innerhalb 0,5 s (Ereignisse) und Körper über 90° in 0,5 s. */
  jitterEvents: number;
  bodyFlips: number;
  /** Mehr als 2 s auf der Stelle (Tempo unter 0,1) ohne Grund: Ereignisse und Sekunden. */
  stallEvents: number;
  stallSeconds: number;
  /** Wartezeit aus gutem Grund (Ampel, Verkehr, Gedränge). */
  waitSeconds: { light: number; traffic: number; queue: number; jam: number };
  /** Gedränge länger als 8 s am Stück. */
  longJams: number;
  /** Auf der Fahrbahn außerhalb eines Übergangs: Sekunden und Ereignisse (Eintritte). */
  offCrossingSeconds: number;
  offCrossingEvents: number;
  /** Sekunden auf Übergängen. */
  crossingSeconds: number;
  /** Schritte in Häusern, nah an festen Teilen (unter 0,3 m), auf den Gleisen, durch den Brunnen. */
  inBuilding: number;
  inSolid: number;
  onRails: number;
  /** Schritte, in denen zwei Passanten näher als 0,35 m beieinander sind, und der kleinste Abstand. */
  overlapSteps: number;
  minPairDistance: number;
  /** Umkehren nach wenigen Metern (Ereignisse), je Gehstunde. */
  reversals: number;
  /** Stehen auf der Fahrbahn außerhalb von Übergängen oder auf den Gleisen (Sekunden). */
  standingBad: number;
  /** Eintritte auf Übergänge mit Ampel: wie viele insgesamt, bei Grün oder Gelb für die Autos (falsch). */
  signalEntries: number;
  signalViolations: number;
  /** Neue Passanten im Blickfeld des Spielers (näher als 35 m, im Winkel, ohne Wand dazwischen) und Entfernte. */
  spawnsInView: number;
  spawns: number;
  removalsInView: number;
  removals: number;
  /** Rückwärts-Sekunden je Art. */
  backwardByKind: Record<string, number>;
  /** Gehtempo über Grund (m/s, nur Gehende, ohne Flucht): Median, 95. Perzentil, Maximum ohne Jogger, Median der Jogger. */
  pace: { median: number; p95: number; max: number; jogger: number; byKind: Record<string, number> };
  /** Rechenzeit von crowd.step je Schritt (Millisekunden): Mittel und 99. Perzentil. */
  stepMs: number;
  stepMsP99: number;
}

interface Track {
  x: number;
  y: number;
  /** Bewegungsrichtung der letzten Schritte (Winkel) und Körper. */
  hist: { t: number; move: number; body: number }[];
  backwardRun: number;
  stall: number;
  stalled: boolean;
  jam: number;
  jamCounted: boolean;
  wasOnRoad: boolean;
  offRoad: boolean;
  cooldown: number;
  bodyCooldown: number;
  bin: { x: number; y: number; angle: number | null; travelled: number; sinceReversal: number };
  lastWait: string | null;
}

export function runWalkProbe(options: WalkProbeOptions = {}): WalkReport {
  const { world, setup } = walkWorld();
  const dt = options.dt ?? 0.05;
  const seconds = options.seconds ?? 300;
  const key = options.key ?? 'walkprobe';
  const mix = options.mix ?? DAY_MIX;
  const graph = setup.graph;
  const lights = CHLODWIGPLATZ_LIFE.lights;
  const net = buildLanes(world.data.roads, { half: world.data.half, lights });
  const traffic = options.traffic === false ? null : createTraffic(net, key);
  const crowd = createCrowd(graph, setup.env, key, {
    onRoad: (x, y) => !setup.onBlock(x, y),
    hotspots: CHLODWIGPLATZ_LIFE.plazas,
    signal: createCrossingSignals(net.lights),
    doors: world.buildings.doors,
    fronts: world.buildings.shops.map((f) => ({
      x: (f.ax + f.bx) / 2,
      y: (f.ay + f.by) / 2,
      nx: f.nx,
      ny: f.ny,
    })),
  });
  const rng = keyedRandom(`walkprobe:player:${key}`);

  // Der Spieler geht auf dem Wegnetz von Platz zu Platz.
  const player = { x: -6, y: -30, yaw: 0 };
  const usable: number[] = [];
  for (let i = 0; i < graph.x.length; i++) {
    if (graph.componentSize[graph.component[i]] >= 40 && Math.hypot(graph.x[i] + 6, graph.y[i] + 30) < 60)
      usable.push(i);
  }
  let route: { x: number; y: number }[] = [];
  let routeAt = 0;
  let playerWait = 0;
  const newRoute = () => {
    const from = usable[Math.floor(rng() * usable.length)];
    const to = usable[Math.floor(rng() * usable.length)];
    const nodes = findWalkPath(graph, from, to);
    const pts = smoothWalkPath(graph, nodes, setup.env);
    route = [];
    for (let i = 0; i < pts.length; i += 2) route.push({ x: pts[i], y: pts[i + 1] });
    routeAt = 0;
    if (route.length > 0) {
      player.x = route[0].x;
      player.y = route[0].y;
    }
  };
  if (!options.stillPlayer) newRoute();
  const movePlayer = () => {
    if (options.stillPlayer || route.length === 0) return;
    if (playerWait > 0) {
      playerWait -= dt;
      return;
    }
    const target = route[Math.min(routeAt + 1, route.length - 1)];
    const dx = target.x - player.x;
    const dy = target.y - player.y;
    const d = Math.hypot(dx, dy);
    if (d < 0.4) {
      routeAt++;
      if (routeAt >= route.length - 1) {
        playerWait = 2 + rng() * 4;
        newRoute();
      }
      return;
    }
    // Der Blick folgt weich.
    player.yaw += angleDelta(player.yaw, Math.atan2(dy, dx)) * Math.min(1, dt * 6);
    const speed = 1.5;
    player.x += (dx / d) * Math.min(d, speed * dt);
    player.y += (dy / d) * Math.min(d, speed * dt);
  };

  const input = {
    player,
    mix,
    obstacles: [] as { x: number; y: number; r: number }[],
    yaw: 0,
    time: 0,
    rain: options.rain,
    vehicles: [] as never[],
  };
  crowd.fill(input);
  let time = 0;
  let trafficAcc = 0;
  if (traffic) traffic.fill({ player, movers: [], mix: { cars: 18, bikes: 6 }, time });
  const steps = Math.round(seconds / dt);

  const tracks = new Map<number, Track>();
  const report: WalkReport = {
    walkSeconds: 0,
    walkers: 0,
    steps,
    backwardShare: 0,
    backwardLongest: 0,
    reverseShare: 0,
    jitterEvents: 0,
    bodyFlips: 0,
    stallEvents: 0,
    stallSeconds: 0,
    waitSeconds: { light: 0, traffic: 0, queue: 0, jam: 0 },
    longJams: 0,
    offCrossingSeconds: 0,
    offCrossingEvents: 0,
    crossingSeconds: 0,
    inBuilding: 0,
    inSolid: 0,
    onRails: 0,
    overlapSteps: 0,
    minPairDistance: Number.POSITIVE_INFINITY,
    reversals: 0,
    standingBad: 0,
    signalEntries: 0,
    signalViolations: 0,
    spawnsInView: 0,
    spawns: 0,
    removalsInView: 0,
    removals: 0,
    backwardByKind: {},
    pace: { median: 0, p95: 0, max: 0, jogger: 0, byKind: {} },
    stepMs: 0,
    stepMsP99: 0,
  };
  const speeds: Record<string, number[]> = {};
  let backward = 0;
  let reverse = 0;
  const times: number[] = [];
  const seen = new Set<number>();
  const lastPos = new Map<number, { x: number; y: number }>();
  const doors = world.buildings.doors;
  const inView = (x: number, y: number): boolean => {
    const d = Math.hypot(x - player.x, y - player.y);
    if (d > 35) return false;
    if (d < 1) return true;
    if (Math.abs(angleDelta(Math.atan2(y - player.y, x - player.x), player.yaw)) > 0.96) return false;
    return setup.env.open(player.x, player.y, x, y);
  };
  const crossingNear = (x: number, y: number): number => {
    let best = Number.POSITIVE_INFINITY;
    for (const c of graph.crossings) {
      const d = segmentDistance(x, y, graph.x[c.a], graph.y[c.a], graph.x[c.b], graph.y[c.b]).d;
      if (d < best) best = d;
    }
    return best;
  };
  /** Ampelfarbe der Autos, die die Fahrbahn an dieser Stelle befahren (Richtung t): grün, gelb oder rot. */
  const carColor = (x: number, y: number, tx: number, ty: number): 'green' | 'yellow' | 'red' | null => {
    let best: (typeof net.lights)[number] | null = null;
    let bestD = 28;
    for (const l of net.lights) {
      const d = Math.hypot(l.x - x, l.y - y);
      if (d < bestD) {
        bestD = d;
        best = l;
      }
    }
    if (!best) return null;
    let color: 'green' | 'yellow' | 'red' | null = null;
    for (const stop of best.stops) {
      if (Math.abs(stop.dx * tx + stop.dy * ty) < 0.7) continue;
      const c = lightColor(time, best.offset, stop.group);
      if (c === 'green' || (c === 'yellow' && color !== 'green')) color = c;
      else if (color === null) color = c;
    }
    return color;
  };

  for (let step = 0; step < steps; step++) {
    time += dt;
    movePlayer();
    input.time = time;
    input.yaw = player.yaw;
    input.vehicles = (traffic?.vehicles ?? []) as never[];
    const t0 = performance.now();
    crowd.step(dt, input);
    times.push(performance.now() - t0);
    if (traffic) {
      const movers = crowd.walkers.map((w) => ({ x: w.x, y: w.y, onRoad: w.onRoad }));
      movers.push({ x: player.x, y: player.y, onRoad: !setup.onBlock(player.x, player.y) });
      trafficAcc += dt;
      while (trafficAcc >= TRAFFIC_STEP) {
        trafficAcc -= TRAFFIC_STEP;
        traffic.step(TRAFFIC_STEP, { player, movers, mix: { cars: 18, bikes: 6 }, time });
      }
    }

    // Neue und entfernte.
    const now = new Set<number>();
    for (const w of crowd.walkers) {
      now.add(w.id);
      if (!seen.has(w.id)) {
        seen.add(w.id);
        report.walkers++;
        if (step > 0) {
          report.spawns++;
          if (inView(w.x, w.y)) report.spawnsInView++;
        }
      }
    }
    for (const [id, p] of lastPos) {
      if (now.has(id)) continue;
      report.removals++;
      const atDoor = doors.some((d) => Math.hypot(d.x - p.x, d.y - p.y) < 2.5);
      if (inView(p.x, p.y) && !atDoor) {
        report.removalsInView++;
      }
      lastPos.delete(id);
      tracks.delete(id);
    }

    for (const w of crowd.walkers) {
      let tr = tracks.get(w.id);
      if (!tr) {
        tr = {
          x: w.x,
          y: w.y,
          hist: [],
          backwardRun: 0,
          stall: 0,
          stalled: false,
          jam: 0,
          jamCounted: false,
          wasOnRoad: w.onRoad,
          offRoad: false,
          cooldown: 0,
          bodyCooldown: 0,
          bin: { x: w.x, y: w.y, angle: null, travelled: 0, sinceReversal: 99 },
          lastWait: null,
        };
        tracks.set(w.id, tr);
        lastPos.set(w.id, { x: w.x, y: w.y });
        continue;
      }
      const mx = w.x - tr.x;
      const my = w.y - tr.y;
      const v = Math.hypot(mx, my) / dt;
      const move = Math.atan2(my, mx);
      const body = Math.atan2(w.dy, w.dx);
      tr.x = w.x;
      tr.y = w.y;
      lastPos.set(w.id, { x: w.x, y: w.y });
      const free = !w.rooted && !w.fleeing;
      if (v > 0.3 && free) {
        report.walkSeconds += dt;
        if (!speeds[w.kind]) speeds[w.kind] = [];
        speeds[w.kind].push(v);
        const off = Math.abs(angleDelta(body, move));
        if (off > 1.05) {
          backward += dt;
          report.backwardByKind[w.kind] = (report.backwardByKind[w.kind] ?? 0) + dt;
          tr.backwardRun += dt;
          report.backwardLongest = Math.max(report.backwardLongest, tr.backwardRun);
        } else tr.backwardRun = 0;
        if (off > 2.09) reverse += dt;
        // Zappeln: Bewegungsrichtung oder Körper wechseln um über 90° innerhalb 0,5 s.
        tr.hist.push({ t: time, move, body });
        while (tr.hist.length > 0 && time - tr.hist[0].t > 0.5) tr.hist.shift();
        tr.cooldown -= dt;
        tr.bodyCooldown -= dt;
        if (tr.cooldown <= 0 && tr.hist.some((h) => Math.abs(angleDelta(move, h.move)) > 1.57)) {
          report.jitterEvents++;
          tr.cooldown = 1.5;
        }
        if (tr.bodyCooldown <= 0 && tr.hist.some((h) => Math.abs(angleDelta(body, h.body)) > 1.57)) {
          report.bodyFlips++;
          tr.bodyCooldown = 1.5;
        }
        // Umkehren nach wenigen Metern: Richtungen je 1,5 m Weg.
        tr.bin.travelled += v * dt;
        tr.bin.sinceReversal += v * dt;
        if (tr.bin.travelled >= 1.5) {
          const angle = Math.atan2(w.y - tr.bin.y, w.x - tr.bin.x);
          if (tr.bin.angle !== null && Math.abs(angleDelta(angle, tr.bin.angle)) > 2.6 && tr.bin.sinceReversal < 9) {
            report.reversals++;
            tr.bin.sinceReversal = 0;
          } else if (tr.bin.angle !== null && Math.abs(angleDelta(angle, tr.bin.angle)) > 2.6) tr.bin.sinceReversal = 0;
          tr.bin.angle = angle;
          tr.bin.x = w.x;
          tr.bin.y = w.y;
          tr.bin.travelled = 0;
        }
      } else if (v <= 0.3) tr.hist.length = 0;
      // Stehen.
      const standing = v < 0.1 && free && w.pause <= 0;
      if (w.wait) {
        report.waitSeconds[w.wait] += dt;
        if (w.wait === 'jam') {
          tr.jam += dt;
          if (tr.jam > 8 && !tr.jamCounted) {
            tr.jamCounted = true;
            report.longJams++;
          }
        }
      } else {
        tr.jam = 0;
        tr.jamCounted = false;
      }
      if (standing && !w.wait) {
        tr.stall += dt;
        if (tr.stall > 2) {
          report.stallSeconds += dt;
          if (!tr.stalled) {
            tr.stalled = true;
            report.stallEvents++;
          }
        }
      } else {
        tr.stall = 0;
        tr.stalled = false;
      }
      // Wo steht er?
      const onRoad = !setup.onBlock(w.x, w.y);
      const near = onRoad ? crossingNear(w.x, w.y) : 99;
      const onCrossing = onRoad && near < 2.8;
      if (onRoad) {
        if (onCrossing) report.crossingSeconds += dt;
        else {
          report.offCrossingSeconds += dt;
          if (!tr.offRoad) {
            report.offCrossingEvents++;
          }
          if (standing) report.standingBad += dt;
        }
      }
      tr.offRoad = onRoad && !onCrossing;
      if (onRoad && !tr.wasOnRoad && onCrossing) {
        // Eintritt auf einen Übergang: Für Ampelstraßen zählt die Farbe der Autos.
        let c: (typeof graph.crossings)[number] | null = null;
        let bestD = 3;
        for (const cr of graph.crossings) {
          const d = segmentDistance(w.x, w.y, graph.x[cr.a], graph.y[cr.a], graph.x[cr.b], graph.y[cr.b]).d;
          if (d < bestD) {
            bestD = d;
            c = cr;
          }
        }
        if (c) {
          const color = carColor(c.x, c.y, c.tx, c.ty);
          if (color) {
            report.signalEntries++;
            if (color !== 'red') report.signalViolations++;
          }
        }
      }
      tr.wasOnRoad = onRoad;
      if (world.buildings.index.find(w.x, w.y) >= 0) report.inBuilding++;
      else if (world.collision.nearest(w.x, w.y, 0.15)) report.inSolid++;
      if (setup.rails.nearest(w.x, w.y, 1.0)) {
        report.onRails++;
        if (standing) report.standingBad += dt;
      }
      for (const o of CHLODWIGPLATZ_LIFE.obstacles ?? [])
        if (Math.hypot(w.x - o.x, w.y - o.y) < o.r - 0.6) report.inSolid++;
    }
    // Paare.
    const list = crowd.walkers;
    let tooClose = false;
    for (let i = 0; i < list.length; i++) {
      for (let j = i + 1; j < list.length; j++) {
        const a = list[i];
        const b = list[j];
        if (a.rooted || b.rooted) continue;
        const d = Math.hypot(a.x - b.x, a.y - b.y);
        if (d < report.minPairDistance) report.minPairDistance = d;
        if (d < 0.35) {
          tooClose = true;
        }
      }
    }
    if (tooClose) report.overlapSteps++;
  }
  report.backwardShare = report.walkSeconds > 0 ? backward / report.walkSeconds : 0;
  report.reverseShare = report.walkSeconds > 0 ? reverse / report.walkSeconds : 0;
  report.reversals = report.walkSeconds > 0 ? report.reversals / (report.walkSeconds / 3600) : 0;
  const q = (a: number[], f: number) =>
    a.length ? [...a].sort((x, y) => x - y)[Math.min(a.length - 1, Math.floor(a.length * f))] : 0;
  const normal = Object.entries(speeds)
    .filter(([k]) => k !== 'jogger')
    .flatMap(([, a]) => a);
  report.pace = {
    median: q(normal, 0.5),
    p95: q(normal, 0.95),
    max: q(normal, 0.9995),
    jogger: q(speeds.jogger ?? [], 0.5),
    byKind: Object.fromEntries(Object.entries(speeds).map(([k, a]) => [k, +q(a, 0.5).toFixed(2)])),
  };
  report.stepMs = times.reduce((a, b) => a + b, 0) / Math.max(1, times.length);
  times.sort((a, b) => a - b);
  report.stepMsP99 = times[Math.floor(times.length * 0.99)] ?? 0;
  return report;
}

/** Hilfe für die Tests: ein Passant (Typ) für Einzelversuche. */
export type { Walker };
