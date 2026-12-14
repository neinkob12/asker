// Fahrspuren und Ampeln aus den Kiez-Daten: Rechtsverkehr, je Richtung eine Spur, rechts von der Mittellinie
// (Einbahnstraßen auf der rechten Hälfte). Wo Straßen sich treffen, verbinden kurze Bögen das Ende einer Spur mit dem
// Anfang der nächsten. An einigen Kreuzungen stehen Ampeln mit zwei Gruppen (längs und quer). Reine Logik ohne three.js.

import { BUS_ROAD_NAMES } from '../world/data/transitStops';
import { bikeSide, DRIVE_ROAD_CLASSES, isBusRoad, type LaneSpace, roadSpace } from '../world/roadSpace';
import type { KiezRoad } from '../world/types';
import { bendWithRoom, createRoadway } from './clearance';
import { cutLine, filletLine, LanePath } from './curves';
import { offsetLine, reverseLine } from './geom';

/** Straßen, auf denen Autos fahren. */
export const DRIVE_CLASSES: ReadonlySet<string> = DRIVE_ROAD_CLASSES;
/** Wunschtempo je Straßenart in m/s (Stadt: 50 auf dem Ring, 30 in den Wohnstraßen). */
export const CRUISE: Readonly<Record<string, number>> = {
  primary: 12.5,
  secondary: 11,
  tertiary: 10,
  residential: 7.5,
};

export interface Lane {
  id: number;
  poly: LanePath;
  /** Index der Straße in den Daten; -1 bei einem Bogen über die Kreuzung. */
  road: number;
  /** Knoten am Anfang und Ende (nur bei Spuren auf Straßen, sonst -1). */
  from: number;
  to: number;
  next: number[];
  /** Wunschtempo (m/s). */
  speed: number;
  /** Breite der Fahrbahn (Bordstein zu Bordstein). */
  width: number;
  /** Breite des freien Streifens dieser Spur (ohne Parkstreifen, bei zwei Richtungen die halbe freie Fahrbahn). */
  strip: number;
  /** So weit rücken Räder und Roller in ihrer Spur nach rechts (Rand des freien Streifens, Abstand zu Türen). */
  bikeSide: number;
  /** So weit (Meter) darf ein Auto zum Ausweichen nach links rücken, ohne Bordstein oder Parker zu treffen. */
  evade: number;
  /** Ampel am Ende der Spur. */
  light: { index: number; group: 0 | 1 } | null;
  /** Führt aus dem Ausschnitt hinaus. */
  exit: boolean;
  /** Bogen, der in eine fremde Einbahnstraße einfädelt (Kreisel): nur hinein, wenn dort viel Platz ist. */
  entry: boolean;
  /** Haltelinie: so weit vor dem Ende wartet die Front (Ampel, Vorfahrt), ohne in andere Spuren zu ragen. */
  hold: number;
}

export interface TrafficLight {
  x: number;
  y: number;
  /** Versatz im Umlauf (Sekunden), damit nicht alle Ampeln gleich schalten. */
  offset: number;
  /** Haltelinien der Spuren, die hier ankommen: Ort, Fahrtrichtung, Gruppe. */
  stops: { lane: number; x: number; y: number; dx: number; dy: number; group: 0 | 1; width: number }[];
}

export interface LaneNet {
  lanes: Lane[];
  /** Nur die Spuren auf Straßen (zum Einsetzen neuer Fahrzeuge). */
  roadLanes: number[];
  lights: TrafficLight[];
}

export interface LaneOptions {
  /** Halbe Kantenlänge des Ausschnitts. */
  half: number;
  /** Ampeln: an Kreuzungen mit mindestens drei Straßen in diesem Umkreis, höchstens count, Abstand min. spacing. */
  lights?: {
    x: number;
    y: number;
    r: number;
    count: number;
    spacing: number;
    /** Ohne Ampeln (Kreisel). */
    avoid?: { x: number; y: number; r: number };
  };
}

const SNAP = 2.5;
/** Umlauf einer Ampel (Sekunden) und die Zeiten darin. */
export const LIGHT_CYCLE = 38;
const GREEN = 15;
const YELLOW = 3;

export type LightColor = 'green' | 'yellow' | 'red';

/** Farbe einer Ampelgruppe zur Zeit t: Gruppe 0 hat die erste Hälfte des Umlaufs, Gruppe 1 die zweite. */
export function lightColor(t: number, offset: number, group: 0 | 1): LightColor {
  const half = LIGHT_CYCLE / 2;
  let local = (((t + offset) % LIGHT_CYCLE) + LIGHT_CYCLE) % LIGHT_CYCLE;
  if (group === 1) local = (local - half + LIGHT_CYCLE) % LIGHT_CYCLE;
  if (local < GREEN) return 'green';
  if (local < GREEN + YELLOW) return 'yellow';
  return 'red';
}

export function buildLanes(roads: readonly KiezRoad[], options: LaneOptions): LaneNet {
  // Knoten: Enden der Fahrbahnen, die nah beieinander liegen, sind derselbe Knoten.
  const nodes: { x: number; y: number; roads: Set<number> }[] = [];
  const nodeAt = (x: number, y: number, road: number): number => {
    for (let i = 0; i < nodes.length; i++) {
      if (Math.hypot(nodes[i].x - x, nodes[i].y - y) < SNAP) {
        nodes[i].roads.add(road);
        return i;
      }
    }
    nodes.push({ x, y, roads: new Set([road]) });
    return nodes.length - 1;
  };

  const lanes: Lane[] = [];
  const roadLanes: number[] = [];
  roads.forEach((road, index) => {
    if (!DRIVE_CLASSES.has(road.class) || road.line.length < 4) return;
    const n = road.line.length;
    const a = nodeAt(road.line[0], road.line[1], index);
    const b = nodeAt(road.line[n - 2], road.line[n - 1], index);
    const speed = CRUISE[road.class] ?? 8;
    const add = (line: number[], from: number, to: number, space: LaneSpace) => {
      const lane: Lane = {
        id: lanes.length,
        poly: new LanePath(filletLine(line, CORNER_RADIUS)),
        road: index,
        from,
        to,
        next: [],
        speed,
        width: road.width,
        strip: space.strip,
        bikeSide: bikeSide(space),
        evade: space.evade,
        light: null,
        exit: false,
        entry: false,
        hold: STOP_BACK,
      };
      lanes.push(lane);
      roadLanes.push(lane.id);
    };
    // Die Spuren liegen mittig in der freien Fahrbahn (siehe world/roadSpace.ts): Einbahnstraße in der Mitte der freien
    // Breite, zwei Richtungen je in der Mitte ihrer Hälfte (rechts der Mitte); der Parkstreifen bleibt frei.
    const space = roadSpace(road, isBusRoad(road, BUS_ROAD_NAMES));
    add(offsetLine(road.line, space.forward.center), a, b, space.forward);
    if (space.backward) {
      // Die Gegenspur läuft gegen die Linie: Ihr Rechts ist das Links der Linie.
      add(offsetLine(reverseLine(road.line), -space.backward.center), b, a, space.backward);
    }
  });

  // Ampeln an Kreuzungen im gewünschten Umkreis.
  const lightNodes = new Map<number, number>();
  const lights: TrafficLight[] = [];
  if (options.lights) {
    const area = options.lights;
    const candidates = nodes
      .map((node, i) => ({ node, i, d: Math.hypot(node.x - area.x, node.y - area.y) }))
      .filter((entry) => entry.node.roads.size >= 3 && entry.d <= area.r)
      // Keine Ampeln im Kreisel: dort regelt das Einfädeln.
      .filter(
        (entry) => !area.avoid || Math.hypot(entry.node.x - area.avoid.x, entry.node.y - area.avoid.y) > area.avoid.r,
      )
      .sort((p, q) => p.d - q.d);
    for (const entry of candidates) {
      if (lights.length >= area.count) break;
      if (lights.some((light) => Math.hypot(light.x - entry.node.x, light.y - entry.node.y) < area.spacing)) continue;
      lightNodes.set(entry.i, lights.length);
      lights.push({ x: entry.node.x, y: entry.node.y, offset: (lights.length * 11) % LIGHT_CYCLE, stops: [] });
    }
  }

  // Haltelinien: so weit zurück, dass ein wartendes Fahrzeug nicht in die Spuren der anderen Straßen am Knoten ragt
  // (an Kreiseln reicht das Ende einer Straße sonst bis in den Ring).
  const roadCount = lanes.length;
  for (let i = 0; i < roadCount; i++) {
    const lane = lanes[i];
    const others = lanes.filter(
      (o, j) => j < roadCount && o.road !== lane.road && (o.from === lane.to || o.to === lane.to),
    );
    if (others.length === 0) continue;
    const length = lane.poly.length;
    let hold = STOP_BACK;
    while (hold < Math.min(HOLD_MAX, length - 1)) {
      const p = lane.poly.at(length - hold);
      if (others.every((o) => o.poly.project(p.x, p.y).d >= HOLD_CLEAR)) break;
      hold += 0.5;
    }
    lane.hold = hold;
  }

  // Welche Spuren haben Nachfolger? Nur dort wird das Ende gekürzt (sonst bleibt es am Rand des Ausschnitts stehen).
  const targetsOf = (lane: Lane): number[] => {
    const all = roadLanesFrom(lanes, roadCount, lane.to);
    const others = all.filter((j) => lanes[j].road !== lane.road);
    return others.length > 0 ? others : all;
  };
  const hasPredecessor = new Set<number>();
  const targets: number[][] = [];
  for (let i = 0; i < roadCount; i++) {
    targets.push(targetsOf(lanes[i]));
    for (const j of targets[i]) hasPredecessor.add(j);
  }
  // Die Bögen sollen die ganze Kreuzung ausfüllen: Die Spuren enden und beginnen ein Stück vor dem Knoten.
  const cutEnd: number[] = [];
  const cutStart: number[] = [];
  for (let i = 0; i < roadCount; i++) {
    const lane = lanes[i];
    const room = lane.poly.length * TRIM_SHARE;
    cutEnd.push(targets[i].length > 0 ? Math.min(room, nodes[lane.to].roads.size >= 3 ? TRIM : TRIM_SMALL) : 0);
    cutStart.push(hasPredecessor.has(i) ? Math.min(room, nodes[lane.from].roads.size >= 3 ? TRIM : TRIM_SMALL) : 0);
  }
  for (let i = 0; i < roadCount; i++) {
    const lane = lanes[i];
    if (cutStart[i] + cutEnd[i] > 0) lane.poly = new LanePath(cutLine(lane.poly, cutStart[i], cutEnd[i]));
    lane.hold = Math.max(MIN_HOLD, lane.hold - cutEnd[i]);
  }

  const roadway = createRoadway(roads);
  // Bögen über die Kreuzungen: vom Ende jeder Spur zum Anfang der Spuren, die dort beginnen (ohne Wenden).
  for (let i = 0; i < roadCount; i++) {
    const lane = lanes[i];
    const end = lane.poly.at(lane.poly.length);
    const ex = end.x;
    const ey = end.y;
    if (targets[i].length === 0) {
      lane.exit = Math.abs(ex) > options.half - 8 || Math.abs(ey) > options.half - 8;
      continue;
    }
    for (const j of targets[i]) {
      const target = lanes[j];
      const start = target.poly.at(0);
      // Der Bogen holt aus, bis die Karosserie auf der Fahrbahn bleibt (kein Schneiden der Ecken über den Bordstein).
      const curve = bendWithRoom(ex, ey, end.dx, end.dy, start.x, start.y, start.dx, start.dy, roadway);
      const junction: Lane = {
        id: lanes.length,
        poly: new LanePath(curve),
        road: -1,
        from: -1,
        to: -1,
        next: [j],
        speed: Math.min(lane.speed, target.speed),
        width: Math.min(lane.width, target.width),
        strip: Math.min(lane.strip, target.strip),
        bikeSide: 0,
        evade: 0,
        light: null,
        exit: false,
        entry:
          roads[target.road].oneway === true &&
          (roads[target.road].name ?? target.road) !== (roads[lane.road].name ?? lane.road),
        hold: 0,
      };
      lanes.push(junction);
      lane.next.push(junction.id);
    }
    const lightIndex = lightNodes.get(lane.to);
    if (lightIndex !== undefined) {
      const light = lights[lightIndex];
      // Gruppe aus der Fahrtrichtung: längs der ersten ankommenden Spur Gruppe 0, quer dazu Gruppe 1.
      const axis = light.stops[0] ? Math.atan2(light.stops[0].dy, light.stops[0].dx) : Math.atan2(end.dy, end.dx);
      const group: 0 | 1 = Math.abs(Math.cos(Math.atan2(end.dy, end.dx) - axis)) >= Math.SQRT1_2 ? 0 : 1;
      lane.light = { index: lightIndex, group };
      const stop = lane.poly.at(lane.poly.length - lane.hold);
      light.stops.push({ lane: lane.id, x: stop.x, y: stop.y, dx: stop.dx, dy: stop.dy, group, width: lane.width });
    }
  }
  return { lanes, roadLanes, lights };
}

/** So viel Luft (Meter, beide Seiten zusammen) braucht ein Fahrzeug im Streifen seiner Spur; schmalere Gassen meidet es. */
export const NARROW_SPARE = 1.1;

/** So weit vor dem Ende einer Spur liegt die Haltelinie (Meter), bevor die Spuren gekürzt werden. */
export const STOP_BACK = 2;
/** Radius, mit dem die Ecken der Spurlinien gerundet werden (Meter). */
const CORNER_RADIUS = 10;
/** So viel Spur (Meter) überlassen Knoten mit mindestens drei Straßen bzw. einfache Übergänge den Bögen, höchstens dieser Anteil der Spur. */
const TRIM = 7;
const TRIM_SMALL = 3.5;
const TRIM_SHARE = 0.4;
/** Kleinster Abstand der Haltelinie zum (gekürzten) Spurende. */
const MIN_HOLD = 0.6;
/** Abstand der wartenden Front zu fremden Spuren und die größte Haltelinie (Meter). */
const HOLD_CLEAR = 3;
const HOLD_MAX = 12;

function roadLanesFrom(lanes: readonly Lane[], count: number, node: number): number[] {
  const out: number[] = [];
  for (let j = 0; j < count; j++) if (lanes[j].from === node) out.push(j);
  return out;
}

/** Tempo, mit dem man vor einem Hindernis im Abstand gap noch sanft zum Stehen kommt (Bremsen mit decel m/s²). */
export function approachSpeed(cruise: number, gap: number, decel = 3.2, keep = 2.2): number {
  if (gap === Number.POSITIVE_INFINITY) return cruise;
  return Math.min(cruise, Math.sqrt(2 * decel * Math.max(0, gap - keep)));
}
