// Der Straßenverkehr als Ganzes ohne Bild: Autos, Räder, Roller und Busse (traffic.ts, busPlan.ts) und die Stadtbahn
// (tramSim.ts) in einer Simulation, damit sie sich kennen. Das Leben (life/index.ts) und die strenge Probe
// (strictProbe.ts) benutzen genau dieselbe Verbindung:
//  - Die Bahn hat Vorrang: Der Verkehr kennt die Züge (`trams`) und die Stellen, an denen die Spuren in den Lichtraum
//    ragen (railZones.ts), und hält davor.
//  - Was im Lichtraum vor einem Zug steht (Autos, Busse, das Auto des Spielers, Abgestelltes, Menschen), bremst den Zug.
//  - Feste Körper auf der Fahrbahn (`solids`: das Auto des Spielers, abgestellte Räder und Autos) sind für den Verkehr
//    Hindernisse: davor halten, nach einer Weile vorbeifahren, wenn die Gegenspur frei ist.
// Der Verkehr rechnet in festen Schritten (`TRAFFIC_STEP`); die Bahn läuft mit der Zeit des Bildes (geschlossene Formel).

import { type Box, boxAt } from './bodies';
import { BUS_WIDTH, type BusSim, createBusSim } from './busPlan';
import type { Polyline } from './geom';
import type { LaneNet } from './lanes';
import { computeRailZones, type RailZones } from './railZones';
import { createTraffic, type Mover, TRAFFIC_STEP, type TrafficMix, type TrafficSim, type TramTrain } from './traffic';
import { createTramSim, type TramSim } from './tramSim';
import { BUS_LINES, type BusLine, TRAIN_LENGTH } from './transit';

/** Luft (Meter) um Fahrzeuge, die den Zug aufhalten: so weit weicht die gezeichnete Karosserie in Kurven von der Rechnung ab. */
const BODY_SWING = 0.4;

export interface TrafficWorldOptions {
  net: LaneNet;
  half: number;
  key: string;
  /** Gleise des Kiezes (Linienzüge) und die Haltestelle der Bahn. */
  rails: readonly Polyline[];
  stop: { x: number; y: number };
  /** Buslinien (Standard: alle; leer: keine Busse). */
  lines?: readonly BusLine[];
  /** Fahren Bahnen? (false: keine Züge, etwa für die Messung des reinen Autoverkehrs). */
  trams?: boolean;
  /**
   * Kennen sich Verkehr und Bahn (Standard: ja)? `false` schaltet Vorrang der Bahn, feste Körper und den Lichtraum ab und
   * ist nur dazu da, den Stand vor dieser Verbindung zu messen (strictProbe, flow.test.ts).
   */
  coupled?: boolean;
}

export interface WorldInput {
  player: { x: number; y: number };
  /** Menschen (und der Spieler zu Fuß): nur die auf der Fahrbahn zählen. */
  movers: readonly Mover[];
  mix: TrafficMix;
  time: number;
  /** Nacht (0 bis 1) für den Takt der Busse. */
  night: number;
  /** Feste Körper auf oder neben der Fahrbahn, die der Verkehr kennen muss. */
  solids?: readonly Box[];
}

export interface TrafficWorld {
  readonly traffic: TrafficSim;
  readonly buses: BusSim;
  readonly tram: TramSim;
  readonly zones: RailZones;
  /** Zähler der festen Schritte und Anteil des nächsten Schritts, der schon vergangen ist (für das Bild). */
  readonly tick: number;
  readonly alpha: number;
  /** Füllt den Umkreis sofort auf. */
  fill(input: WorldInput): void;
  /** Rechnet `dt` Sekunden (die Bahn mit `dt`, der Verkehr in festen Schritten). */
  update(dt: number, input: WorldInput): void;
  /** Alle Körper im Verkehr als Rechtecke (Autos, Räder, Busse in Stücken, Bahn) für die Rücksicht und die Probe. */
  vehicleBoxes(out: Box[]): Box[];
  /** Setzt alles zurück (Sprung des Spielers). */
  clear(): void;
}

/** Körper eines Fahrzeugs der Simulation. */
export function vehicleBox(v: {
  x: number;
  y: number;
  dx: number;
  dy: number;
  length: number;
  width: number;
  id: number;
  kind: string;
}): Box {
  return { x: v.x, y: v.y, dx: v.dx, dy: v.dy, hl: v.length / 2, hw: v.width / 2, owner: v.id, tag: v.kind };
}

export function createTrafficWorld(options: TrafficWorldOptions): TrafficWorld {
  const { net, key } = options;
  const coupled = options.coupled !== false;
  const tram = createTramSim({ rails: options.trams === false ? [] : options.rails, stop: options.stop, key });
  const zones = coupled
    ? computeRailZones(
        net,
        tram.tracks.map((t) => t.line),
      )
    : [];
  const traffic = createTraffic(net, key, { zones });
  const buses = createBusSim(net, options.half, key, traffic, options.lines ?? BUS_LINES);
  let acc = 0;
  let tick = 0;
  const trains: TramTrain[] = [];
  const solids: Box[] = [];
  const obstacles: Box[] = [];
  const point = { x: 0, y: 0, dx: 1, dy: 0 };
  const rear = { x: 0, y: 0, dx: 1, dy: 0 };

  /** Busse als Körper in Stücken entlang der Route (der Gelenkbus knickt in Kurven). */
  const busPieces = (out: Box[]) => {
    for (const v of traffic.buses) {
      const run = v.bus;
      if (!run) continue;
      const center = run.route.starts[run.index] + v.s;
      const pieces = Math.ceil(v.length / 3);
      const piece = v.length / pieces;
      for (let k = 0; k < pieces; k++) {
        const arc = center + v.length / 2 - piece * (k + 0.5);
        traffic.routePoint(run.route, Math.max(0, arc + piece / 2), point);
        traffic.routePoint(run.route, Math.max(0, arc - piece / 2), rear);
        const dx = point.x - rear.x;
        const dy = point.y - rear.y;
        const len = Math.hypot(dx, dy) || 1;
        out.push({
          x: (point.x + rear.x) / 2,
          y: (point.y + rear.y) / 2,
          dx: dx / len,
          dy: dy / len,
          hl: piece / 2,
          hw: BUS_WIDTH / 2,
          owner: -v.id,
          tag: 'bus',
        });
      }
    }
  };

  const vehicleBoxes = (out: Box[]): Box[] => {
    for (const v of traffic.vehicles) out.push(vehicleBox(v));
    busPieces(out);
    for (const box of tram.bodies()) out.push(box);
    return out;
  };

  const syncTrains = () => {
    trains.length = 0;
    for (const run of tram.runs) {
      if (!run.state.active) continue;
      trains.push({
        track: run.track,
        head: run.state.s,
        tail: run.state.s - TRAIN_LENGTH,
        speed: run.state.speed,
        held: run.held,
      });
    }
  };

  const stepInput = (input: WorldInput) => {
    solids.length = 0;
    if (input.solids) for (const box of input.solids) solids.push(box);
    return {
      player: input.player,
      movers: input.movers,
      mix: input.mix,
      time: input.time,
      trams: coupled ? trains : undefined,
      tramBodies: coupled ? tram.bodies() : undefined,
      solids: coupled ? solids : undefined,
    };
  };

  /** Was im Lichtraum der Bahn stehen kann: alle Fahrzeuge und festen Körper (Menschen meldet der Aufrufer über `solids`). */
  const tramObstacles = (): Box[] => {
    obstacles.length = 0;
    // Das Bild setzt die Karosserie in Kurven zur Seite (Achsen, chassis.ts): etwas Luft, damit der Zug nie in ihr steht.
    for (const v of traffic.vehicles) {
      const box = vehicleBox(v);
      box.hw += BODY_SWING;
      box.hl += BODY_SWING;
      obstacles.push(box);
    }
    busPieces(obstacles);
    // Räder und Roller, die in der Welt stehen (Tag 'parked'), bremsen die Bahn nicht: Manche stehen im Gleis, und der Zug stünde ewig.
    for (const box of solids) if (box.tag !== 'parked') obstacles.push(box);
    return obstacles;
  };

  return {
    traffic,
    buses,
    tram,
    zones,
    get tick() {
      return tick;
    },
    get alpha() {
      return acc / TRAFFIC_STEP;
    },
    vehicleBoxes,
    fill(input) {
      syncTrains();
      traffic.fill(stepInput(input));
      buses.fill({ time: input.time, night: input.night });
    },
    update(dt, input) {
      solids.length = 0;
      if (input.solids) for (const box of input.solids) solids.push(box);
      // Menschen im Gleis: als kleine Körper für den Zug.
      const people = input.movers.filter((m) => m.onRoad).map((m) => boxAt(m.x, m.y, 0, 0.3, 0.3, 'person'));
      tram.update(dt, input.time, {
        player: input.player,
        obstacles: coupled ? [...tramObstacles(), ...people] : undefined,
      });
      syncTrains();
      acc += dt;
      while (acc >= TRAFFIC_STEP) {
        acc -= TRAFFIC_STEP;
        traffic.step(TRAFFIC_STEP, stepInput(input));
        tick++;
        buses.step({ time: input.time, night: input.night });
      }
    },
    clear() {
      traffic.clear();
      buses.clear();
    },
  };
}
