// Verkehr als Simulation: Autos, Lieferwagen, Taxis, Radfahrer, E-Roller und die Busse (als Fahrzeuge mit fester Route)
// fahren auf den Spuren (lanes.ts), halten Abstand, bremsen vor Fußgängern, dem Spieler und roten Ampeln, nehmen Kurven mit
// dem Tempo, das die Querbeschleunigung erlaubt, und biegen an Kreuzungen ab. Fahrzeuge leben nur in einem Umkreis um den
// Spieler: Am Rand kommen neue hinzu, weit weg verschwinden sie. Reine Logik ohne three.js; der Zufall kommt fest aus
// einem Schlüssel (keyedRandom).
//
// Wie sich Fahrzeuge nicht ineinander schieben (drei Schichten):
//  1. Reihenfolge entlang der Spuren: Jedes Fahrzeug folgt der Kette seiner nächsten Spuren und hält Abstand zum
//     Vordermann (Mitte zu Mitte, abzüglich halber Längen). Das gilt für Busse und Autos gleich.
//  2. Bögen über Kreuzungen werden reserviert (`held`, `occupied`): Hinein darf nur, wer keinen kreuzenden oder
//     einmündenden Bogen belegt findet und dahinter Platz für die ganze Länge hat. Lange Fahrzeuge belegen alle Bögen,
//     die ihr Körper noch deckt (`trail`).
//  3. Körperprüfung (`bodies`): Egal, was die Reservierung sagt, ein Fahrzeug fährt nie in einen Körper vor sich.
//     Wer lange ohne Grund steht, darf die Reservierung übergehen (löst Knoten), die Körperprüfung nie.

import { keyedRandom } from '../../core';
import type { Box } from './bodies';
import { type LinePoint, segmentDistance, segmentsCross } from './geom';
import { approachSpeed, type LaneNet, lightColor, NARROW_SPARE } from './lanes';
import type { RailCrossing, RailZones } from './railZones';
import { BUS_DWELL } from './transit';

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

/** Weg einer Buslinie über die Spuren (Straßenspuren und Bögen über Kreuzungen). */
export interface RoutePlan {
  lanes: number[];
  /** Bogenlänge am Anfang jeder Spur. */
  starts: number[];
  length: number;
  /** Bogenlänge, bei der ein Bus startet (Anfang der Strecke) und bei der die Front an der Haltestelle steht. */
  begin: number;
  stops: number[];
}

/** Was einen Bus von einem Auto unterscheidet: feste Route und Haltestellen. */
export interface BusRun {
  line: number;
  route: RoutePlan;
  /** Index der aktuellen Spur (`Vehicle.lane`) in `route.lanes`. */
  index: number;
  /** Nächste Haltestelle (Index in route.stops); gleich der Zahl der Halte, wenn keine mehr kommt. */
  stop: number;
  /** Sekunden Halt, die noch bleiben (> 0: steht an der Haltestelle). */
  dwell: number;
}

export interface Vehicle {
  id: number;
  /** Bei Bussen (`bus !== null`) ohne Bedeutung. */
  kind: VehicleKind;
  /** Farbe (Index in die Liste der Lackfarben). */
  paint: number;
  lane: number;
  /** Mitte des Fahrzeugs auf der Spur (Meter ab Spuranfang). */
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
  /** Krümmung der Bahn an der Mitte (1/m, links positiv): Das Bild rechnet damit die Vorderachse. */
  kappa: number;
  /** Maße des Körpers (Meter). */
  length: number;
  width: number;
  /** Bremst gerade (Bremslichter). */
  braking: boolean;
  /** Wie lange schon ohne guten Grund fast stillstehend (Sekunden): löst Knoten an Kreuzungen. */
  stuck: number;
  /** Sekunden, die das Fahrzeug nach langem Warten noch die Reservierung übergehen darf (sonst kriecht es: los, halt, los). */
  freed: number;
  /** Wie lange schon fast stillstehend, gleich aus welchem Grund (Sekunden, zum Prüfen). */
  idle: number;
  /** Steht aus gutem Grund (Ampel, Haltestelle, Person, oder der Vordermann steht aus gutem Grund). */
  excused: boolean;
  /** Wie viele Glieder zwischen dem Fahrzeug und dem guten Grund (Ampel, Haltestelle, Person) liegen; große Zahl: keiner. */
  hops: number;
  /** Was das Fahrzeug gerade bremst (nur zum Prüfen und Suchen von Knoten). */
  why: string;
  /** Wie lange schon vor einer Person oder dem Spielerauto auf der Fahrbahn (Sekunden). */
  blocked: number;
  /** Eigener Spielraum beim Tempo (0,9 bis 1,1). */
  temper: number;
  /** Spuren, die schon gewählt sind (nächste zuerst). */
  path: number[];
  /** Bögen, die frei gegeben sind, aber die Mitte noch nicht erreicht hat. */
  held: number[];
  /** Spuren hinter der Mitte, die der Körper noch deckt (jüngste zuerst): zählen als belegt. */
  trail: number[];
  bus: BusRun | null;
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
  /** Wann ein Zug ein Gleisstück belegt (`TramSim.forecast`): Die Bahn hat Vorrang (siehe `railZones.ts`). */
  railEta?: (
    track: number,
    t0: number,
    t1: number,
    out: { enter: number; leave: number },
  ) => { enter: number; leave: number };
  /** Die Wagenteile der Bahn als Körper: Kein Fahrzeug fährt in sie hinein. */
  tramBodies?: readonly Box[];
  /** Feste Körper auf oder neben der Fahrbahn (Auto des Spielers, abgestellte Räder und Autos): davor wartet der Verkehr und weicht aus. */
  solids?: readonly Box[];
}

export interface TrafficOptions {
  /** Wo die Spuren in den Lichtraum der Bahn ragen (`computeRailZones`). */
  zones?: RailZones;
}

/** Fahrzeuge leben in diesem Umkreis um den Spieler; neue kommen zwischen SPAWN_MIN und SPAWN_MAX hinzu. */
export const TRAFFIC_RADIUS = 170;
const SPAWN_MIN = 60;
const SPAWN_MAX = 150;
const LOOK_AHEAD = 32;
/** Reserve (Sekunden), die ein Fahrzeug über die Zeit zum Räumen eines Gleisbereichs hinaus verlangt. */
const RAIL_MARGIN = 1;
/** So weit (Meter) hinter dem Lichtraum zählt der Platz, in dem ein Fahrzeug stehen kann, und der Abstand je Fahrzeug darin. */
const STORAGE = 35;
const STORAGE_GAP = 1.5;
/** Seitenabstand (Meter) beim Vorbeifahren an festen Körpern auf der Fahrbahn und das Tempo dabei (m/s). */
const PASS_CLEAR = 1.0;
const PASS_SPEED = 4.5;
/** Wer an der Einmündung steht und weiter als so weit (Meter) davor, hält den Ring nicht auf. */
const MERGE_NEAR = 3;
/** Ein Fahrzeug im Gleisbereich wartet nur auf einen Einfädelnden, dessen Nase weniger weit (Meter) vor der Einmündung ist. */
const MERGE_ZONE = 8;
/** Zusätzlicher Abstand (Meter) beim Einfädeln, bis die Wege zweier Bögen zusammenfallen. */
const MERGE_GAP = 3.5;
/** Höchstens so viel vom Kreisel (Anteil der Länge) darf mit Fahrzeugen belegt sein, wenn ein weiteres einfährt; Abstand je Fahrzeug. */
const RING_FILL = 0.35;
const RING_GAP = 1.5;
/** Gewicht, mit dem ein Fahrzeug im Kreisel eine Ausfahrt gegenüber einer weiteren Runde bevorzugt. */
const RING_LEAVE = 3;
/** Ein Rundweg (Kreisel) ist höchstens so lang (Meter). */
const RING_MAX = 160;
const ACCEL = 2.2;
const BRAKE = 5.5;
/** Bequemes Bremsen (m/s²) für Autos und Busse. */
const COMFORT = 3.2;
const BUS_ACCEL = 1.3;
const BUS_COMFORT = 2.4;
/** So weit muss das Heck hinter einem Bogen sein, bis er wieder frei ist (Meter). */
const LEAVE_CLEAR = 2;
/** Wege durch eine Kreuzung, die sich näher kommen, schließen sich aus (Meter). */
const PATH_WIDTH = 2.4;
/** Nach so vielen Sekunden Stillstand ohne Grund darf ein Fahrzeug die Reservierung übergehen. */
const STUCK_RESERVE = 7;
/** So lange (Sekunden) darf es danach die Reservierung weiter übergehen. */
const FREED_FOR = 8;
/** Wer nicht beim Spieler ist und so lange ohne Grund steht, verschwindet (löst seltene Knoten). */
const STUCK_REMOVE_FAR = 14;
const STUCK_REMOVE = 45;
/** Nach so vielen Sekunden vor einer Person auf der Fahrbahn weicht ein Auto aus (Meter nach links). */
/** Bus am Bordstein: ab so viel Metern vor der Haltestelle rückt er nach rechts, bis so viele dahinter wieder zurück. */
const BUS_PULL_IN = 30;
const BUS_PULL_OUT = 14;
const BUS_PULL_MAX = 2;
const BUS_CURB_GAP = 0.4;
const EVADE_AFTER = 4;
const EVADE_SHIFT = 2.1;
/** So viele Fahrzeuge hintereinander dürfen auf einen guten Grund (Ampel, Haltestelle) zurückgehen. */
const EXCUSE_HOPS = 12;

export interface TrafficSim {
  /** Autos, Lieferwagen, Taxis, Räder und Roller. */
  readonly vehicles: Vehicle[];
  /** Busse (Fahrzeuge mit Route), im Verkehr mitgerechnet, aber in einer eigenen Liste. */
  readonly buses: Vehicle[];
  /** Wie oft Fahrzeuge wegen Dauerstillstand entfernt wurden (zur Kontrolle). */
  readonly removedStuck: number;
  /** Wer wegen Dauerstillstand entfernt wurde und wodurch er gebremst wurde (nur zum Suchen von Knoten). */
  readonly removals: readonly string[];
  step(dt: number, input: TrafficStepInput): void;
  /** Füllt den Umkreis sofort auf (beim Start, ohne Mindestabstand zum Spieler). */
  fill(input: TrafficStepInput): void;
  /** Setzt einen Bus mit der Mitte auf Bogenlänge `arc` der Route; null, wenn dort schon etwas steht. */
  spawnBus(route: RoutePlan, line: number, arc: number, length: number, width: number, speed: number): Vehicle | null;
  /** Ist auf der Route ab `arc` über `length` Meter Platz (kein Körper im Weg)? */
  routeClear(route: RoutePlan, arc: number, length: number): boolean;
  /** Entfernt alle Fahrzeuge (Sprung des Spielers). */
  clear(): void;
  /** Mitte und Richtung auf der Route bei Bogenlänge `arc`. */
  routePoint(route: RoutePlan, arc: number, out: LinePoint): LinePoint;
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

/** Index der Spur, auf der Bogenlänge `arc` der Route liegt. */
export function routeIndexOf(route: RoutePlan, arc: number): number {
  let lo = 0;
  let hi = route.starts.length - 1;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    if (route.starts[mid] <= arc) lo = mid;
    else hi = mid - 1;
  }
  return lo;
}

/** Kreise, die einen Körper abdecken: (x, y, Radius) hintereinander. */
interface Bodies {
  data: number[];
  /** Zu welchem Fahrzeug der Kreis gehört; null: fester Körper (Bahn, Auto des Spielers, Abgestelltes). */
  owner: (Vehicle | null)[];
  /** Ob der Kreis zu einem festen Körper gehört, an dem ein Auto nach einer Weile vorbeifährt (Solid), nicht zur Bahn. */
  solid: boolean[];
}

export function createTraffic(net: LaneNet, key: string, options: TrafficOptions = {}): TrafficSim {
  const rng = keyedRandom(`life:traffic:${key}`);
  const vehicles: Vehicle[] = [];
  const buses: Vehicle[] = [];
  let nextId = 1;
  let removedStuck = 0;
  const removals: string[] = [];
  const point: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  const probe: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  // Spuren nach Länge gewichtet (lange Straßen bekommen mehr Autos).
  const weights = net.roadLanes.map((id) => net.lanes[id].poly.length);
  const totalWeight = weights.reduce((a, b) => a + b, 0);
  const conflicts = junctionConflicts(net);
  /** Wie viele Fahrzeuge auf einem Bogen sind oder ihn für sich frei haben. */
  const occupied = new Int32Array(net.lanes.length);
  /** Kreisel: Spuren, die zu einem kurzen Rundweg gehören (Nummer des Kreisels, sonst -1), und die Länge jedes Rundwegs. */
  const { ringOf, ringLength } = findRings(net);
  const ringLoad = new Float64Array(ringLength.length);
  /** Quellspur jedes Bogens (die Spur, von der er abgeht). */
  const sourceOf = new Int32Array(net.lanes.length).fill(-1);
  for (const lane of net.lanes) if (lane.road >= 0) for (const j of lane.next) sourceOf[j] = lane.id;
  /** Bögen, die in dieselbe Spur münden wie ein Bogen (Einfädeln, Reißverschluss): Wer näher an der Einmündung ist, fährt zuerst. */
  const mergers: number[][] = net.lanes.map(() => []);
  for (const a of net.lanes) {
    if (a.road >= 0 || a.next.length === 0) continue;
    for (const b of net.lanes) if (b.road < 0 && b.id !== a.id && b.next[0] === a.next[0]) mergers[a.id].push(b.id);
  }
  // Kette der Spuren vor einem Fahrzeug (wiederverwendet).
  const CHAIN = 14;
  /** Markierung in `chainOf` für Nachbarbögen (Zahl + Index des Bogens in der Kette) und wie weit ihr gemeinsamer Anfang reicht. */
  const SIBLING = 100;
  const SIBLING_ZONE = 9;
  /** Markierung in `chainOf` für Bögen, die in dieselbe Spur münden wie ein Bogen der Kette (Zahl + Index der Zielspur). */
  const MERGE = 1000;
  const chainIds = new Int32Array(CHAIN);
  const chainBase = new Float64Array(CHAIN);
  const chainOf = new Int32Array(net.lanes.length).fill(-1);
  const bodies: Bodies = { data: [], owner: [], solid: [] };
  const zones: RailZones = options.zones ?? [];
  let railEta: TrafficStepInput['railEta'];
  const eta = { enter: 0, leave: 0 };
  let tramBodies: readonly Box[] = [];
  let solids: readonly Box[] = [];

  const pickWeighted = <T>(entries: readonly [T, number][]): T => {
    const sum = entries.reduce((a, [, w]) => a + w, 0);
    let roll = rng() * sum;
    for (const [value, w] of entries) {
      roll -= w;
      if (roll <= 0) return value;
    }
    return entries[entries.length - 1][0];
  };

  const isBike = (v: Vehicle) => v.bus === null && VEHICLE_SPECS[v.kind].edge;
  const keepOf = (v: Vehicle): number => (v.bus ? 2.6 : isBike(v) ? 1.2 : 2.2);

  const place = (v: Vehicle) => {
    const lane = net.lanes[v.lane];
    lane.poly.at(v.s, point);
    const side = v.side + v.shift;
    v.x = point.x + point.dy * side;
    v.y = point.y - point.dx * side;
    v.dx = point.dx;
    v.dy = point.dy;
    v.kappa = lane.poly.curvatureAt(v.s);
  };

  const routePoint = (route: RoutePlan, arc: number, out: LinePoint): LinePoint => {
    const index = routeIndexOf(route, arc);
    return net.lanes[route.lanes[index]].poly.at(Math.max(0, arc - route.starts[index]), out);
  };

  const newVehicle = (kind: VehicleKind, lane: number, s: number, speed: number): Vehicle => {
    const spec = VEHICLE_SPECS[kind];
    const v: Vehicle = {
      id: nextId++,
      kind,
      paint: Math.floor(rng() * 1000),
      lane,
      s,
      speed,
      shift: 0,
      side: spec.edge ? net.lanes[lane].bikeSide : 0,
      x: 0,
      y: 0,
      dx: 1,
      dy: 0,
      kappa: 0,
      length: spec.length,
      width: spec.width,
      braking: false,
      stuck: 0,
      freed: 0,
      idle: 0,
      blocked: 0,
      excused: false,
      hops: 99,
      why: '',
      temper: 0.9 + rng() * 0.2,
      path: [],
      held: [],
      trail: [],
      bus: null,
    };
    place(v);
    return v;
  };

  /** Körper aller Fahrzeuge als Kreise (einmal je Schritt). */
  const buildBodies = () => {
    const data = bodies.data;
    const owner = bodies.owner;
    const solid = bodies.solid;
    data.length = 0;
    owner.length = 0;
    solid.length = 0;
    const circles = (v: Vehicle) => {
      if (v.bus) {
        const route = v.bus.route;
        const center = route.starts[v.bus.index] + v.s;
        const r = v.width / 2;
        const count = Math.max(2, Math.ceil(v.length / (r * 1.7)));
        for (let k = 0; k < count; k++) {
          const arc = center + v.length / 2 - r - ((v.length - 2 * r) * k) / (count - 1);
          routePoint(route, Math.max(0, arc), probe);
          data.push(probe.x, probe.y, r);
          owner.push(v);
          solid.push(false);
        }
        return;
      }
      const r = v.width / 2;
      const reach = Math.max(0, v.length / 2 - r);
      const count = reach < 0.2 ? 1 : 3;
      for (let k = 0; k < count; k++) {
        const along = count === 1 ? 0 : (k - 1) * reach;
        data.push(v.x + v.dx * along, v.y + v.dy * along, r);
        owner.push(v);
        solid.push(false);
      }
    };
    for (const v of vehicles) circles(v);
    for (const v of buses) circles(v);
    // Feste Körper: Kreise entlang der Länge (die Breite bestimmt den Radius).
    const fixed = (box: Box, isSolid: boolean) => {
      const r = Math.max(0.2, box.hw);
      const reach = Math.max(0, box.hl - r);
      const count = reach < 0.2 ? 1 : Math.ceil(reach / (r * 0.8)) + 1;
      for (let k = 0; k < count; k++) {
        const along = count === 1 ? 0 : -reach + (2 * reach * k) / (count - 1);
        data.push(box.x + box.dx * along, box.y + box.dy * along, r);
        owner.push(null);
        solid.push(isSolid);
      }
    };
    for (const box of tramBodies) fixed(box, false);
    for (const box of solids) fixed(box, true);
  };

  /** Reihenfolge der Schritte: Belegung und Körper stehen zu Beginn jedes Schritts; beim Füllen vor dem ersten fehlen sie. */
  let prepared = false;
  const countOccupiedIfNeeded = () => {
    if (prepared) return;
    countOccupied();
    buildBodies();
    prepared = true;
  };

  const trySpawn = (input: TrafficStepInput, bike: boolean, near: boolean): boolean => {
    for (let attempt = 0; attempt < 6; attempt++) {
      let roll = rng() * totalWeight;
      let index = 0;
      while (index < weights.length - 1 && roll > weights[index]) roll -= weights[index++];
      const laneId = net.roadLanes[index];
      const lane = net.lanes[laneId];
      const s = rng() * lane.poly.length;
      lane.poly.at(s, point);
      const d = Math.hypot(point.x - input.player.x, point.y - input.player.y);
      if (d > SPAWN_MAX || d < (near ? 8 : SPAWN_MIN)) continue;
      const kind = pickWeighted(bike ? BIKE_KINDS : CAR_KINDS);
      const spec = VEHICLE_SPECS[kind];
      // In schmalen Gassen fahren keine Transporter.
      if (lane.strip < spec.width + NARROW_SPARE) continue;
      if (!spotFree(point.x, point.y, spec.length / 2 + 6)) continue;
      // Nicht in oder knapp vor den Lichtraum der Bahn setzen.
      if ((zones[laneId] ?? []).some((z) => s > z.s0 - spec.length - 4 && s < z.s1 + spec.length + 2)) continue;
      const v = newVehicle(kind, laneId, s, lane.speed * spec.pace * 0.8);
      // Nicht vor eine Schlange oder rote Ampel setzen, die es mit dem Anfangstempo nicht mehr schafft.
      countOccupiedIfNeeded();
      lookAhead(v, input);
      for (const a of v.held) occupied[a]--;
      v.held.length = 0;
      v.path.length = 0;
      v.speed = Math.min(v.speed, look.curve);
      const stopping = (v.speed * v.speed) / (2 * COMFORT) + keepOf(v) + 3;
      if (look.gap < stopping || look.hard < 4) continue;
      vehicles.push(v);
      return true;
    }
    return false;
  };

  /** Liegt im Umkreis (Meter) von (x, y) kein Fahrzeugkörper? */
  const spotFree = (x: number, y: number, radius: number): boolean => {
    for (const v of vehicles) if (Math.hypot(v.x - x, v.y - y) < radius + v.length / 2) return false;
    for (const b of buses) if (busTouches(b, x, y, radius)) return false;
    for (const box of solids) if (Math.hypot(box.x - x, box.y - y) < radius + box.hl + box.hw) return false;
    for (const box of tramBodies) if (Math.hypot(box.x - x, box.y - y) < radius + box.hl + box.hw) return false;
    return true;
  };
  const busTouches = (b: Vehicle, x: number, y: number, radius: number): boolean => {
    const run = b.bus as BusRun;
    const center = run.route.starts[run.index] + b.s;
    for (let d = -b.length / 2; d <= b.length / 2 + 0.01; d += 3) {
      routePoint(run.route, Math.max(0, center + d), probe);
      if (Math.hypot(probe.x - x, probe.y - y) < radius + b.width / 2) return true;
    }
    return false;
  };

  const counts = () => {
    let bikes = 0;
    for (const v of vehicles) if (isBike(v)) bikes++;
    return { cars: vehicles.length - bikes, bikes };
  };

  /** Nächster Bogen: lieber geradeaus als abbiegen. */
  const chooseNext = (laneId: number, width = 0): number => {
    const lane = net.lanes[laneId];
    const end = lane.poly.at(lane.poly.length);
    const options = lane.next.map((id): [number, number] => {
      const target = net.lanes[net.lanes[id].next[0] ?? id];
      const start = target.poly.at(0);
      // Breite Fahrzeuge meiden Gassen, in die sie nicht mit Luft passen (wenn es eine andere Wahl gibt).
      const fits = target.strip >= width + NARROW_SPARE ? 1 : 0.02;
      // Im Kreisel fährt man nicht gern mehrere Runden: Wer hinauskann, tut es mit gutem Grund öfter.
      const leaves = ringOf[laneId] >= 0 && ringOf[target.id] < 0 ? RING_LEAVE : 1;
      return [id, leaves * fits * (0.4 + 2 * Math.max(0, end.dx * start.dx + end.dy * start.dy) ** 2)];
    });
    return pickWeighted(options);
  };

  /** Die Spur nach `last`, wenn `ahead` Spuren schon gewählt sind: Route beim Bus, sonst Zufall mit Vorliebe geradeaus. */
  const pickNext = (v: Vehicle, last: number): number | undefined => {
    if (v.bus) return v.bus.route.lanes[v.bus.index + 1 + v.path.length];
    const lane = net.lanes[last];
    if (lane.next.length === 0) return undefined;
    return lane.next.length === 1 ? lane.next[0] : chooseNext(last, v.width);
  };

  /** Baut die Kette der nächsten Spuren bis `reach` Meter hinter der Mitte. Gibt die Zahl der Glieder zurück. */
  const buildChain = (v: Vehicle, reach: number): number => {
    let n = 0;
    chainIds[0] = v.lane;
    chainBase[0] = -v.s;
    n = 1;
    let end = chainBase[0] + net.lanes[v.lane].poly.length;
    let last = v.lane;
    let k = 0;
    while (end < reach && n < CHAIN) {
      let next: number | undefined = v.path[k];
      if (next === undefined) {
        next = pickNext(v, last);
        if (next === undefined) break;
        v.path.push(next);
      }
      chainIds[n] = next;
      chainBase[n] = end;
      end += net.lanes[next].poly.length;
      last = next;
      n++;
      k++;
    }
    return n;
  };

  /** Die Spur, in die `laneId` für dieses Fahrzeug übergeht (Route beim Bus, sonst die erste Möglichkeit). */
  const nextOnWay = (v: Vehicle, laneId: number): number | undefined => {
    if (v.bus) {
      const at = v.bus.route.lanes.indexOf(laneId, v.bus.index);
      return at >= 0 ? v.bus.route.lanes[at + 1] : undefined;
    }
    return net.lanes[laneId].next[0];
  };

  const ownsLane = (v: Vehicle, laneId: number): boolean =>
    v.lane === laneId || v.held.includes(laneId) || v.trail.includes(laneId);

  /** Spuren vor `laneId` im Ring (samt Abstand ihres Endes zum Ende von `laneId`, Meter) bis 45 m davor. */
  const upstreamCache = new Map<number, [number, number][]>();
  const upstream = (laneId: number): [number, number][] => {
    const cached = upstreamCache.get(laneId);
    if (cached) return cached;
    const out: [number, number][] = [[laneId, 0]];
    const seen = new Set([laneId]);
    for (let i = 0; i < out.length; i++) {
      const [id, behind] = out[i];
      if (ringOf[id] < 0) continue;
      for (const lane of net.lanes) {
        if (!lane.next.includes(id) || seen.has(lane.id) || ringOf[lane.id] < 0) continue;
        const dist = behind + net.lanes[id].poly.length;
        if (dist > 60) continue;
        seen.add(lane.id);
        out.push([lane.id, dist]);
      }
    }
    upstreamCache.set(laneId, out);
    return out;
  };

  /** Darf `v` in den Bogen (frei von kreuzenden und einmündenden Bögen, dahinter Platz für die ganze Länge)? */
  /** Fährt `o` auf demselben Weg hinter `v` her (dann wartet er auf `v`, nicht umgekehrt)? */
  const isBehind = (o: Vehicle, v: Vehicle): boolean =>
    o.path.includes(v.lane) || o.held.includes(v.lane) || v.trail.includes(o.lane) || (o.lane === v.lane && o.s < v.s);

  /** Ragt das Fahrzeug (Nase bis Heck, auch auf den Spuren hinter der Mitte) in den Lichtraum der Bahn? */
  const inRailZone = (v: Vehicle): boolean => {
    if (zones.length === 0) return false;
    const half = v.length / 2;
    for (const z of zones[v.lane] ?? []) if (v.s + half > z.s0 && v.s - half < z.s1) return true;
    for (const t of v.trail) if ((zones[t] ?? []).length > 0) return true;
    return false;
  };

  let whyNot = '';
  /** Wer den Eintritt verwehrt (für die Frage, ob das Warten einen guten Grund hat). */
  let blocker: Vehicle | null = null;
  const canEnter = (v: Vehicle, arc: number, bypass: boolean): boolean => {
    blocker = null;
    const ringArc = !net.lanes[arc].entry;
    // In den Kreisel fährt nur, wer ihn nicht füllt: Ein voller Ring steht für immer (jeder wartet auf den Nächsten).
    if (!ringArc) {
      const ring = ringOf[net.lanes[arc].next[0] ?? -1];
      if (ring >= 0 && ringLoad[ring] + v.length + RING_GAP > RING_FILL * ringLength[ring]) {
        whyNot = 'ring full';
        blocker = null;
        return false;
      }
    }
    for (const c of conflicts[arc]) {
      if (occupied[c] === 0) continue;
      // Ein Bogen im Ring hat Vorfahrt vor Einfahrenden: Wer in dieselbe Spur mündet, ist für ihn ein Vordermann (siehe
      // `MERGE` in `lookAhead`), kein Grund zu warten.
      if (ringArc && net.lanes[c].next[0] === net.lanes[arc].next[0]) continue;
      for (const list of [vehicles, buses]) {
        for (const o of list) {
          if (o === v || !ownsLane(o, c) || isBehind(o, v)) continue;
          whyNot = `conflict ${c}`;
          blocker = o;
          return false;
        }
      }
    }
    const target = net.lanes[arc].next[0];
    if (target === undefined) return true;
    // Ein Bogen ohne kreuzende oder einmündende Wege (im Ring, geradeaus mit Vorfahrt) hat niemanden, den er blockieren könnte:
    // Dort regelt allein der Abstand zum Vordermann. Ein "Platz dahinter" würde nur zusätzlich Ketten von Wartenden schaffen.
    if (conflicts[arc].length === 0 && !net.lanes[arc].entry) return true;
    // Wer im Gleisbereich ist, bleibt dort nicht stehen, um auf Platz hinter dem Bogen zu warten: Er folgt seinem Vordermann.
    if (inRailZone(v)) return true;
    // Wer lange festsitzt, verlangt nur noch Platz für die Nase (sonst steht ein Knoten für immer). Kreuzende Bögen
    // übergeht niemand: Dort würden sich Körper durchdringen.
    const room = bypass ? 3 : v.length + 1.5;
    // Platz hinter dem Bogen: Der nächste Körper auf der Strecke dahinter muss mehr als die ganze Länge entfernt sein.
    let offset = 0;
    let laneId = target;
    for (let steps = 0; steps < 8 && offset < room; steps++) {
      for (const list of [vehicles, buses]) {
        for (const o of list) {
          if (o === v || o.lane !== laneId || offset + o.s - o.length / 2 >= room) continue;
          whyNot = `room ${o.id}`;
          blocker = o;
          return false;
        }
      }
      const lane = net.lanes[laneId];
      offset += lane.poly.length;
      const next = nextOnWay(v, laneId);
      if (next === undefined) break;
      laneId = next;
    }
    // Wer in einen Kreisel einfädelt, lässt dem Ring den Vortritt: Kommt dort einer an (auf der Spur vor dem Ringbogen oder
    // weiter davor), der die Einmündung in ~3 s erreicht, wartet er.
    if (net.lanes[arc].entry) {
      for (const c of conflicts[arc]) {
        if (net.lanes[c].next[0] !== target) continue;
        const from = sourceOf[c];
        if (from < 0) continue;
        for (const [laneId, behind] of upstream(from)) {
          const reach = net.lanes[laneId].poly.length + behind;
          for (const list of [vehicles, buses]) {
            for (const o of list) {
              if (o === v || o.lane !== laneId || reach - o.s - o.length / 2 >= 12 + o.speed * 3) continue;
              whyNot = `ring ${o.id}`;
              blocker = o;
              return false;
            }
          }
        }
      }
    }
    return true;
  };

  /** Kommt auf einem der Gleise dieser Zone ein Zug, der sie innerhalb von `within` Sekunden erreicht, oder ist einer dort? */
  const railClosed = (crossings: readonly RailCrossing[], within: number): boolean => {
    if (!railEta) return false;
    for (const c of crossings) {
      railEta(c.track, c.t0, c.t1, eta);
      // Der Zug ist noch nicht durch (sonst hätte `railEta` ihn übersprungen) und kommt, bevor wir hinaus sind.
      if (eta.enter < within) return true;
    }
    return false;
  };

  interface Look {
    /** Abstand der Front zum nächsten Hindernis auf der Kette (Meter). */
    gap: number;
    /** Abstand zu einem Körper direkt vor der Front (Meter). */
    hard: number;
    /** Das Hindernis in `gap` ist ein Rad am Rand (Autos rücken nach links). */
    bike: boolean;
    /** Wartet an Ampel, Haltestelle oder vor einer Person: guter Grund zum Stehen. */
    reason: boolean;
    /** Nächste Person (oder das Spielerauto) auf der Fahrbahn vor der Front. */
    person: number;
    /** Tempo, das die Kurven vorn zulassen. */
    curve: number;
    /** Abstand (Glieder) zum guten Grund des Wartens; 99: keiner. */
    hops: number;
    /** Wie weit (Meter, links negativ) das Fahrzeug ausscheren muss, um an einem festen Körper vor ihm vorbeizukommen; 0: nichts im Weg. */
    pass: number;
    /** Ein fester Körper ist vor oder neben dem Fahrzeug nah genug, dass der Seitenabstand gehalten werden muss. */
    hold: boolean;
    /** ... und liegt weniger als 10 m vor der Front (oder daneben): langsam vorbei. */
    near: boolean;
  }
  const look: Look = {
    gap: 0,
    hard: 0,
    bike: false,
    reason: false,
    person: 0,
    curve: 0,
    hops: 99,
    pass: 0,
    hold: false,
    near: false,
  };

  /** Alles, was vor `v` bremst: schreibt in `look`. */
  const lookAhead = (v: Vehicle, input: TrafficStepInput) => {
    const half = v.length / 2;
    const run = v.bus;
    let gap = Number.POSITIVE_INFINITY;
    let bike = false;
    let reason = false;
    let leader: Vehicle | null = null;
    let why = '';
    let redIndex = Number.POSITIVE_INFINITY;
    const accelDecel = run ? BUS_COMFORT : COMFORT;
    const n = buildChain(v, half + LOOK_AHEAD + v.speed * 0.5);
    for (let i = 0; i < n; i++) chainOf[chainIds[i]] = i;
    // Bögen, die von derselben Spur abgehen wie ein Bogen der Kette, teilen sich am Anfang die Fahrbahn.
    for (let i = 1; i < n; i++) {
      if (net.lanes[chainIds[i]].road >= 0) continue;
      for (const sib of net.lanes[chainIds[i - 1]].next) if (chainOf[sib] < 0) chainOf[sib] = SIBLING + i;
    }
    // Bögen, die in dieselbe Spur münden wie ein Bogen der Kette: Der Vordermann ist, wer der Einmündung näher ist.
    for (let i = 1; i < n; i++) {
      if (net.lanes[chainIds[i - 1]].road >= 0 || net.lanes[chainIds[i]].road < 0) continue;
      for (const other of mergers[chainIds[i - 1]]) if (chainOf[other] < 0) chainOf[other] = MERGE + i;
    }
    if (v.stuck > STUCK_RESERVE) v.freed = FREED_FOR;
    const stuckFree = v.freed > 0;

    // 1. Fahrzeuge vor uns auf der Kette.
    const follow = (o: Vehicle) => {
      if (o === v) return;
      let at = chainOf[o.lane];
      if (at < 0) return;
      let ahead: number;
      if (at >= MERGE) {
        // Auf einem Bogen, der in dieselbe Spur mündet: So weit vor uns wäre seine Mitte, wenn sein Bogen unserer Kette folgte.
        at -= MERGE;
        ahead = chainBase[at] - net.lanes[o.lane].poly.length + o.s;
        // Wer mit der Nase zuerst an der Einmündung ist, fährt zuerst (Gleichstand: der mit der kleineren Nummer).
        const lead = ahead + o.length / 2 - half;
        if (lead < 0 || (lead === 0 && o.id > v.id)) return;
        // Wer im Gleisbereich ist, wartet dort auf niemanden; und wer noch weit vor der Einmündung steht, ist keine Spitze.
        const toMerge = net.lanes[o.lane].poly.length - o.s - o.length / 2;
        if (inRailZone(v) && toMerge > MERGE_ZONE) return;
        if (o.speed < 1 && toMerge > MERGE_NEAR) return;
        if (ahead < LOOK_AHEAD + half) {
          // Die Wege laufen schräg zusammen: Bis sie sich ganz decken, ragen die Körper nebeneinander in die Breite.
          const free = ahead - (v.length + o.length) / 2 - MERGE_GAP;
          if (free < gap) {
            gap = free;
            bike = isBike(o) && !isBike(v);
            leader = o;
            why = `merge ${o.id}`;
          }
        }
        return;
      } else if (at >= SIBLING) {
        // Auf einem Nachbarbogen zählt nur, wer noch nah am gemeinsamen Anfang steht.
        if (o.s > SIBLING_ZONE) return;
        at -= SIBLING;
        ahead = chainBase[at] + o.s;
      } else ahead = chainBase[at] + o.s;
      if (ahead < 0 || (ahead === 0 && o.id > v.id) || ahead > LOOK_AHEAD + half) return;
      const free = ahead - (v.length + o.length) / 2;
      if (free < gap) {
        gap = free;
        bike = isBike(o) && !isBike(v);
        leader = o;
        why = `follow ${o.id}`;
      }
    };
    for (const o of vehicles) follow(o);
    for (const o of buses) follow(o);

    // 2. Körper vor der Front (auch quer stehende), kurze Reichweite.
    let hard = Number.POSITIVE_INFINITY;
    let solidAhead = Number.POSITIVE_INFINITY;
    let needLeft = 0;
    let needRight = 0;
    let nearest = Number.POSITIVE_INFINITY;
    let nearestSide = 0;
    let hold = false;
    let near = false;
    const data = bodies.data;
    const owner = bodies.owner;
    const hw = v.width / 2;
    for (let k = 0; k < owner.length; k++) {
      if (owner[k] === v) continue;
      const rx = data[k * 3] - v.x;
      const ry = data[k * 3 + 1] - v.y;
      const a = rx * v.dx + ry * v.dy;
      const r = data[k * 3 + 2];
      const signed = rx * v.dy - ry * v.dx;
      // Feste Körper (Auto des Spielers, abgestellte Räder): Seitenabstand halten, solange die Karosserie auch nur ein Stück
      // daneben liegt (nicht nur davor, sonst schwenkt das Fahrzeug zurück, während es noch neben ihm ist).
      if (bodies.solid[k] && a > -half - r - 0.5 && a < half + 18 + r) {
        const need = hw + r + PASS_CLEAR - Math.abs(signed);
        if (need > -0.3) {
          hold = true;
          if (a < half + 10 + r) near = true;
          if (need > 0) {
            if (signed >= 0) needLeft = Math.max(needLeft, need);
            else needRight = Math.max(needRight, need);
            if (Math.abs(signed) < nearest) {
              nearest = Math.abs(signed);
              nearestSide = signed >= 0 ? -1 : 1;
            }
          }
        }
      }
      if (a <= 0 || a > half + 14 + r) continue;
      const lateral = Math.abs(signed);
      if (lateral >= hw + r + 0.05) continue;
      // Gegenverkehr, der nur streift, zählt nicht; wer schon neben uns steht (a < half) auch nicht.
      const d = a - half - r;
      if (d < -r * 2) continue;
      if (d < hard) hard = d;
      if (bodies.solid[k] && d < solidAhead) solidAhead = d;
    }
    // Wohin ausweichen: wer schon zur Seite gerückt ist, bleibt auf der Seite (links: negativ).
    let pass = 0;
    if (needLeft > 0 || needRight > 0) {
      const side = Math.abs(v.shift) > 0.4 ? Math.sign(v.shift) : nearestSide;
      pass = side < 0 ? -needLeft : needRight;
      if (pass === 0) pass = side < 0 ? needRight : -needLeft;
    }

    // 3. Personen auf der Fahrbahn.
    let person = Number.POSITIVE_INFINITY;
    for (const m of input.movers) {
      if (!m.onRoad) continue;
      const rx = m.x - v.x;
      const ry = m.y - v.y;
      const ahead = rx * v.dx + ry * v.dy;
      if (ahead <= 0 || ahead > LOOK_AHEAD) continue;
      if (Math.abs(rx * v.dy - ry * v.dx) > hw + 0.9) continue;
      person = Math.min(person, ahead - half - 0.6);
    }
    // Ein fester Körper auf der Fahrbahn (Auto des Spielers, abgestelltes Rad) zählt wie ein Mensch: davor halten,
    // nach einer Weile vorbeifahren, wenn die Gegenspur frei ist.
    if (solidAhead < LOOK_AHEAD) person = Math.min(person, solidAhead + 0.4);
    if (person < gap) {
      gap = person;
      bike = false;
      leader = null;
      why = 'person';
    }

    // 4. Ampeln auf den Spuren der Kette.
    let lightHold = false;
    for (let i = 0; i < n; i++) {
      const lane = net.lanes[chainIds[i]];
      if (!lane.light) continue;
      const light = net.lights[lane.light.index];
      const color = lightColor(input.time, light.offset, lane.light.group);
      const toStop = chainBase[i] + lane.poly.length - lane.hold - half;
      if (color !== 'green' && toStop > -1) {
        // Bei Gelb fährt durch, wer nicht mehr bequem halten kann.
        const canStop = toStop > (v.speed * v.speed) / (2 * 4);
        if (color === 'red' || canStop) {
          const g = toStop + keepOf(v);
          if (g < gap) {
            gap = g;
            bike = false;
            leader = null;
            why = `light ${color}`;
          }
          if (toStop < 14) lightHold = true;
          if (i < redIndex) redIndex = i;
        }
      }
    }

    // 4b. Gleise: Die Bahn hat Vorrang, und im Gleis wird nie gewartet. Vor dem Lichtraum hält, wer einen Zug kommen sieht
    // oder wer ihn nicht ganz räumen könnte (kommt ein Zug, bevor er hinaus ist; fehlt dahinter Platz für die ganze Länge).
    // Wer schon drin ist, fährt hinaus. Zonen, die ineinander übergehen (Bogen und Ring, zwei Gleise), sind eine.
    let railHold = false;
    if (zones.length > 0) {
      const found: { from: number; to: number; crossings: RailCrossing[]; lane: number }[] = [];
      let open: (typeof found)[number] | null = null;
      for (let i = 0; i < n; i++) {
        const list = zones[chainIds[i]];
        if (!list || list.length === 0) continue;
        for (const zone of list) {
          const za = chainBase[i] + zone.s0;
          const zb = chainBase[i] + zone.s1;
          if (open && za - open.to < 3) {
            open.to = Math.max(open.to, zb);
            open.crossings = open.crossings.concat(zone.crossings);
            continue;
          }
          open = { from: za, to: zb, crossings: zone.crossings.slice(), lane: i };
          found.push(open);
        }
      }
      for (let zi = 0; zi < found.length; zi++) {
        const zone = found[zi];
        const toZone = zone.from - half;
        const behind = zone.to + half;
        // Schon ganz hindurch (das Heck ist hinter dem Lichtraum) oder mit der Nase schon drin.
        if (behind < 0 || toZone < -0.2 || toZone > LOOK_AHEAD + v.speed * 0.5) continue;
        // Weg, den das Fahrzeug fahren muss, bis sein Heck hinter dem Lichtraum ist (Nase bis zum Ende plus ganze Länge).
        const run = zone.to + v.length - half;
        // Zeit dafür (aus dem Stand beschleunigt es, sonst fährt es mit seinem Tempo) mit etwas Reserve.
        const accel = v.bus ? BUS_ACCEL : ACCEL;
        const need = (Math.sqrt(v.speed * v.speed + 2 * accel * Math.max(0, run)) - v.speed) / accel + RAIL_MARGIN;
        let closed = railClosed(zone.crossings, need);
        let railWhy = 'rail closed';
        // Erst kurz vor dem Lichtraum festlegen (davor bremst nur, was ohnehin bremst) und dann nur einfahren, wenn dahinter
        // Platz für die ganze Länge ist (der Speicher bis zum nächsten Lichtraum oder 35 m).
        if (!closed && !stuckFree && toZone < (v.speed * v.speed) / 5 + 6) {
          let end = zone.to + STORAGE;
          if (found[zi + 1]) end = Math.min(end, found[zi + 1].from - 1);
          const lastLane = net.lanes[chainIds[n - 1]];
          const chainEnd = chainBase[n - 1] + lastLane.poly.length;
          // Am Rand des Ausschnitts fährt das Fahrzeug aus der Welt: Dort braucht es keinen Platz dahinter.
          if (end > chainEnd && (lastLane.exit || lastLane.next.length === 0)) end = zone.to + 1e3;
          else end = Math.min(end, chainEnd);
          let used = v.length + STORAGE_GAP;
          const claim = (o: Vehicle) => {
            if (o === v) return;
            let at = chainOf[o.lane];
            if (at < 0 || (at >= SIBLING && at < MERGE)) return;
            // Wer von einem Bogen in unsere Spur einfädelt, nimmt dort bald Platz weg.
            let pos: number;
            if (at >= MERGE) {
              at -= MERGE;
              pos = chainBase[at] - net.lanes[o.lane].poly.length + o.s;
            } else pos = chainBase[at] + o.s;
            if (pos > 0 && pos <= end) used += o.length + STORAGE_GAP;
          };
          for (const o of vehicles) claim(o);
          for (const o of buses) claim(o);
          // Der Speicher zählt ab dem Ende des Lichtraums.
          if (used > end - zone.to) {
            closed = true;
            railWhy = 'rail storage';
          }
        }
        if (!closed) continue;
        if (toZone < gap) {
          gap = toZone;
          bike = false;
          leader = null;
          why = railWhy;
        }
        if (toZone < 14 && railWhy === 'rail closed') railHold = true;
        // Ein Bogen mit Gleis wird erst reserviert, wenn der Lichtraum frei ist.
        redIndex = Math.min(redIndex, Math.max(0, net.lanes[chainIds[zone.lane]].road < 0 ? zone.lane - 1 : zone.lane));
      }
    }

    // 5. Bögen über Kreuzungen: frei geben lassen, bevor die Front sie erreicht.
    const threshold = (v.speed * v.speed) / 5 + 5;
    for (let i = 1; i < n; i++) {
      const arc = chainIds[i];
      if (net.lanes[arc].road >= 0) continue;
      const toArc = chainBase[i] - half;
      if (toArc > threshold || i > redIndex) break;
      if (v.held.includes(arc)) continue;
      if (canEnter(v, arc, stuckFree)) {
        v.held.push(arc);
        occupied[arc]++;
      } else {
        const g = Math.max(0, toArc) + keepOf(v) * 0.8;
        if (g < gap) {
          gap = g;
          bike = false;
          leader = blocker;
          why = `arc ${arc} ${whyNot}`;
          // Wer dem Ring den Vortritt lässt (oder auf Platz im Ring wartet), hat einen guten Grund zum Stehen.
          if (whyNot.startsWith('ring')) reason = true;
        }
        break;
      }
    }

    // 6. Haltestelle des Busses (die Front steht am Halteort).
    if (run && run.stop < run.route.stops.length) {
      const front = run.route.starts[run.index] + v.s + half;
      const stopGap = run.route.stops[run.stop] - front;
      if (stopGap < -2.5) run.stop++;
      else if (stopGap < gap) {
        gap = stopGap + keepOf(v) - 0.2;
        bike = false;
        leader = null;
        why = 'stop';
        if (stopGap < 8) reason = true;
      }
    }

    // 7. Kurven: Tempo, das die Querbeschleunigung noch erlaubt, mit Bremsweg davor.
    let curve = Number.POSITIVE_INFINITY;
    for (let i = 0; i < n; i++) {
      const lane = net.lanes[chainIds[i]];
      const from = Math.max(0, -chainBase[i] - 1);
      const to = Math.min(lane.poly.length, half + LOOK_AHEAD + v.speed - chainBase[i]);
      for (let s = from; s <= to; s += 1.5) {
        const limit = lane.poly.limitAt(s);
        if (limit >= 50) continue;
        const d = Math.max(0, chainBase[i] + s - half);
        const allowed = Math.sqrt(limit * limit + 2 * (accelDecel - 0.4) * d);
        if (allowed < curve) curve = allowed;
      }
    }
    for (let i = 0; i < n; i++) {
      chainOf[chainIds[i]] = -1;
      if (i > 0) for (const sib of net.lanes[chainIds[i - 1]].next) chainOf[sib] = -1;
      if (i > 0) for (const other of mergers[chainIds[i - 1]]) chainOf[other] = -1;
    }

    if (hard < gap - 2 && hard < 6) why = 'body';
    else if (why === '' && curve < 0.8) why = 'curve';
    v.why = why;
    look.gap = gap;
    look.hard = hard;
    look.bike = bike;
    look.person = person;
    look.pass = pass;
    look.hold = hold;
    look.near = near;
    look.curve = curve;
    const base = reason || lightHold || railHold || (person < 8 && person === gap);
    const lead = leader as Vehicle | null;
    look.hops = base ? 0 : lead && lead.hops < EXCUSE_HOPS ? lead.hops + 1 : 99;
    look.reason = look.hops < 99;
  };

  /** Beim Wechsel auf die nächste Spur. Gibt false zurück, wenn das Fahrzeug den Ausschnitt verlässt. */
  const advanceLane = (v: Vehicle): boolean => {
    let lane = net.lanes[v.lane];
    while (v.s > lane.poly.length) {
      let next = v.path.shift();
      if (next === undefined) next = pickNext(v, v.lane);
      if (next === undefined) return false;
      v.s -= lane.poly.length;
      v.trail.unshift(v.lane);
      const held = v.held.indexOf(next);
      if (held >= 0) v.held.splice(held, 1);
      v.lane = next;
      if (v.bus) v.bus.index++;
      lane = net.lanes[v.lane];
    }
    // Spuren hinter dem Heck, die der Körper nicht mehr deckt, fallen aus der Liste.
    let need = v.length / 2 + LEAVE_CLEAR - v.s;
    let keep = 0;
    while (need > 0 && keep < v.trail.length) {
      need -= net.lanes[v.trail[keep]].poly.length;
      keep++;
    }
    v.trail.length = keep;
    return true;
  };

  const countOccupied = () => {
    occupied.fill(0);
    const add = (v: Vehicle) => {
      occupied[v.lane]++;
      for (const a of v.held) occupied[a]++;
      for (const t of v.trail) occupied[t]++;
    };
    for (const v of vehicles) add(v);
    for (const v of buses) add(v);
    ringLoad.fill(0);
    for (const list of [vehicles, buses])
      for (const v of list) {
        const ring = ringOf[v.lane];
        if (ring >= 0) ringLoad[ring] += v.length + RING_GAP;
      }
  };

  /** Ein Fahrzeug um dt weiter; gibt false zurück, wenn es entfernt werden soll. */
  const advance = (v: Vehicle, dt: number, input: TrafficStepInput): boolean => {
    const run = v.bus;
    const lane = net.lanes[v.lane];
    const edge = isBike(v);
    lookAhead(v, input);
    const spec = run ? null : VEHICLE_SPECS[v.kind];
    let cruise = run
      ? Math.min(lane.speed * 0.92, 11.5)
      : Math.min((spec as VehicleSpec).max, lane.speed * (spec as VehicleSpec).pace * v.temper);
    cruise = Math.min(cruise, look.curve);
    if (look.near && look.hold) cruise = Math.min(cruise, PASS_SPEED);
    const comfort = run ? BUS_COMFORT : COMFORT;
    let want = Math.min(
      approachSpeed(cruise, look.gap, comfort, keepOf(v)),
      approachSpeed(cruise, look.hard, 4.5, 0.45),
    );
    let stopped = false;
    if (run) {
      if (run.dwell > 0) {
        want = 0;
        stopped = true;
        run.dwell -= dt;
        if (run.dwell <= 0) {
          run.dwell = 0;
          run.stop++;
        }
      } else if (run.stop < run.route.stops.length) {
        const front = run.route.starts[run.index] + v.s + v.length / 2;
        if (run.route.stops[run.stop] - front < 0.7 && v.speed < 0.4) {
          const roll = keyedRandom(`life:bus:dwell:${key}:${run.line}:${v.id}:${run.stop}`)();
          run.dwell = BUS_DWELL.min + roll * (BUS_DWELL.max - BUS_DWELL.min);
          want = 0;
          stopped = true;
        }
      }
    }
    v.freed = Math.max(0, v.freed - dt);
    const before = v.speed;
    const accel = run ? BUS_ACCEL : ACCEL;
    const hard = look.gap < 6 && v.speed > 2 ? BRAKE : run ? BUS_COMFORT : BRAKE;
    v.speed = want > v.speed ? Math.min(want, v.speed + accel * dt) : Math.max(want, v.speed - hard * dt);
    v.braking = v.speed < before - 0.5 * dt || (v.speed < 0.3 && (look.gap < 6 || stopped));
    v.excused = look.reason || stopped;
    v.hops = stopped ? 0 : look.hops;
    const still = v.speed < 0.3;
    v.idle = still ? v.idle + dt : 0;
    const waiting = still && (look.gap < 8 || look.hard < 4) && !stopped;
    if (waiting && !look.reason) v.stuck += dt;
    else v.stuck = Math.max(0, v.stuck - dt * 2);
    // Vor einer Person auf der Fahrbahn: nach einer Weile links vorbei, wenn die Gegenspur frei ist.
    v.blocked = still && look.person < 5 ? v.blocked + dt : Math.max(0, v.blocked - dt);
    let shiftGoal = look.bike && look.gap < 14 ? -0.75 : 0;
    if (v.blocked > EVADE_AFTER && !edge && oncomingFree(v)) shiftGoal = -Math.min(EVADE_SHIFT, lane.evade);
    // Ein fester Körper vor oder neben uns (abgestelltes Rad, Spielerauto): mit Abstand vorbeifahren, wenn es der Platz in der
    // eigenen Spur erlaubt oder die Gegenspur frei ist, und den Abstand halten, bis das Heck vorbei ist; sonst davor warten.
    if (look.hold) {
      const slack = Math.max(0, lane.strip / 2 - v.width / 2 - 0.1);
      const goal = v.shift + look.pass;
      const leftOk = look.pass >= 0 || goal >= 0 || -goal <= slack || (oncomingFree(v) && -goal <= lane.evade);
      const rightOk = look.pass <= 0 || goal <= Math.max(v.shift, slack + 0.3);
      if (leftOk && rightOk) shiftGoal = goal;
    }
    // Ein Bus rückt vor und nach der Haltestelle an den Bordstein (die Spur liegt mittig im Streifen, die Haltestelle am Rand).
    if (run && lane.road >= 0) {
      const front = run.route.starts[run.index] + v.s + v.length / 2;
      const next = run.route.stops[run.stop];
      const last = run.stop > 0 ? run.route.stops[run.stop - 1] : Number.NEGATIVE_INFINITY;
      if (run.dwell > 0 || (next !== undefined && next - front < BUS_PULL_IN) || front - last < BUS_PULL_OUT) {
        shiftGoal = Math.max(0, Math.min(BUS_PULL_MAX, lane.strip / 2 - v.width / 2 - BUS_CURB_GAP));
      }
    }
    v.shift += Math.max(-dt, Math.min(dt, shiftGoal - v.shift));
    v.s += v.speed * dt;
    // Räder halten sich auf der Straße am Rand, in Kreuzungsbögen mittig (sonst ragen sie in die Ecke auf den Bordstein).
    if (edge) {
      const goal = lane.road >= 0 ? lane.bikeSide : 0;
      v.side += Math.max(-SIDE_RATE * dt, Math.min(SIDE_RATE * dt, goal - v.side));
    }
    if (!advanceLane(v)) return false;
    if (run && v.lane === run.route.lanes[run.route.lanes.length - 1] && v.s > net.lanes[v.lane].poly.length - 0.5)
      return false;
    place(v);
    return true;
  };

  /** Ist links neben dem Fahrzeug (Gegenspur) auf den nächsten 25 m nichts, das entgegenkommt? */
  const oncomingFree = (v: Vehicle): boolean => {
    for (let k = 0; k < bodies.owner.length; k++) {
      const o = bodies.owner[k];
      if (o === v) continue;
      const rx = bodies.data[k * 3] - v.x;
      const ry = bodies.data[k * 3 + 1] - v.y;
      const a = rx * v.dx + ry * v.dy;
      if (a < -8 || a > 25) continue;
      const left = -(rx * v.dy - ry * v.dx);
      if (left > 0.5 && left < 6) return false;
    }
    return true;
  };

  /** Merkt sich Bahn und feste Körper dieses Schritts (die Körperkreise werden daraus neu gebaut). */
  const take = (input: TrafficStepInput) => {
    railEta = input.railEta;
    tramBodies = input.tramBodies ?? [];
    solids = input.solids ?? [];
  };

  const spawnInput: TrafficStepInput = { player: { x: 0, y: 0 }, movers: [], mix: { cars: 0, bikes: 0 }, time: 0 };

  const sim: TrafficSim = {
    vehicles,
    buses,
    get removedStuck() {
      return removedStuck;
    },
    removals,
    routePoint,
    clear() {
      vehicles.length = 0;
      buses.length = 0;
    },
    routeClear(route, arc, length) {
      const mid = arc + length / 2;
      routePoint(route, Math.max(0, mid), point);
      return spotFree(point.x, point.y, length / 2 + 4);
    },
    spawnBus(route, line, arc, length, width, speed) {
      const index = routeIndexOf(route, arc);
      const lane = route.lanes[index];
      const s = arc - route.starts[index];
      const stop = route.stops.findIndex((at) => at > arc + length / 2);
      const v = newVehicle('van', lane, s, speed);
      v.length = length;
      v.width = width;
      v.side = 0;
      v.temper = 1;
      place(v);
      v.bus = { line, route, index, stop: stop < 0 ? route.stops.length : stop, dwell: 0 };
      buses.push(v);
      return v;
    },
    fill(input) {
      prepared = false;
      take(input);
      const want = input.mix;
      for (let i = 0; i < 80; i++) {
        const now = counts();
        if (now.cars >= want.cars && now.bikes >= want.bikes) break;
        trySpawn(input, now.cars >= want.cars, true);
      }
    },
    step(dt, input) {
      if (dt <= 0) return;
      take(input);
      // Neue Fahrzeuge am Rand des Umkreises, höchstens eines pro Schritt.
      const now = counts();
      if (now.cars < input.mix.cars) trySpawn(input, false, false);
      else if (now.bikes < input.mix.bikes) trySpawn(input, true, false);
      countOccupied();
      buildBodies();
      prepared = true;
      spawnInput.time = input.time;
      spawnInput.movers = input.movers;
      const run = (list: Vehicle[]) => {
        for (let i = list.length - 1; i >= 0; i--) {
          const v = list[i];
          const alive = advance(v, dt, input);
          const distance = Math.hypot(v.x - input.player.x, v.y - input.player.y);
          // Wer weit weg lange festsitzt, verschwindet (löst seltene Knoten, ohne dass es jemand sieht).
          // Busse leben auf ihrer Route, auch weit weg (sie verschwinden am Ende der Strecke).
          const gone =
            (!v.bus && distance > TRAFFIC_RADIUS) ||
            (v.stuck > STUCK_REMOVE_FAR && distance > 45) ||
            v.stuck > STUCK_REMOVE;
          if (!alive || gone) {
            if (alive && gone && v.stuck > STUCK_REMOVE_FAR) {
              removedStuck++;
              if (removals.length < 30)
                removals.push(
                  `${v.bus ? 'bus' : v.kind} ${v.id} lane ${v.lane} s ${v.s.toFixed(1)} (${v.x.toFixed(0)},${v.y.toFixed(0)}) ${v.why}`,
                );
            }
            // Bögen, die er hielt, werden frei.
            for (const a of v.held) occupied[a]--;
            list.splice(i, 1);
          }
        }
      };
      run(vehicles);
      run(buses);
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
  // Weg durch die Kreuzung: ein Stück vor dem Bogen, der Bogen und LEAVE_CLEAR hinter dem Anfang der Zielspur.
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
      // Hintereinander im selben Strom (der Bogen mündet in die Spur, aus der der andere abgeht): kein Konflikt, dort regelt
      // der Abstand zum Vordermann die Reihenfolge (sonst passt nur ein Fahrzeug auf kurze Stücke im Kreisel).
      if (la.next[0] === source.get(lb.id) || lb.next[0] === source.get(la.id)) continue;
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

/** Findet Kreisel: Spuren, die auf einem Rundweg von höchstens `RING_MAX` Metern liegen, der zu sich zurückführt. */
export function findRings(net: LaneNet): { ringOf: Int32Array; ringLength: number[] } {
  const ringOf = new Int32Array(net.lanes.length).fill(-1);
  const ringLength: number[] = [];
  const path: number[] = [];
  const hit = (start: number, ring: number) => {
    const walk = (id: number, length: number): boolean => {
      let found = false;
      for (const next of net.lanes[id].next) {
        if (next === start) {
          for (const p of path) ringOf[p] = ring;
          found = true;
          continue;
        }
        const total = length + net.lanes[next].poly.length;
        if (total > RING_MAX || path.includes(next)) continue;
        path.push(next);
        if (walk(next, total)) found = true;
        path.pop();
      }
      return found;
    };
    path.length = 0;
    path.push(start);
    return walk(start, net.lanes[start].poly.length);
  };
  // Nur Spuren, in die ein Einfädel-Bogen führt, können Teil eines Kreisels sein.
  for (const lane of net.lanes) {
    if (!lane.entry) continue;
    const target = lane.next[0];
    if (target === undefined || ringOf[target] >= 0) continue;
    const ring = ringLength.length;
    if (hit(target, ring)) {
      let total = 0;
      ringOf.forEach((r, id) => {
        if (r === ring) total += net.lanes[id].poly.length;
      });
      ringLength.push(total);
    }
  }
  return { ringOf, ringLength };
}
