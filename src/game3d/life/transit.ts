// Bahn und Bus am Chlodwigplatz als Daten: Linien mit Zielen, Aufbau des Zuges, Takt und die Bushaltestellen. Reine Daten,
// kein three.js. Die Rechnung steht in tramPlan.ts und busPlan.ts, das Bild in tramView.ts und busView.ts.
//
// Quellen und Stand: Die Linien und Fahrzeugtypen stammen aus dem Wissen über das Netz der Kölner Verkehrs-Betriebe; das
// Netz war hier nicht abrufbar (siehe docs/recherche/kvb-chlodwigplatz.md, dort steht, was nicht nachgeprüft ist). Die
// Zielanzeigen nennen nur Orte und Liniennummern, kein Logo und keinen Schriftzug eines Unternehmens.

import { BUS_STOP_POINTS } from '../world/data/transitStops';

/**
 * Aufbau der Stadtbahn in zwei Bauarten (Maße aus `tools/build-transit.py`, dort stehen die Modelle; Vorbilder und Stand
 * in docs/recherche/kvb-chlodwigplatz.md). Ein Zug fährt in Doppeltraktion (zwei Wagen, an den Köpfen gekuppelt); das
 * hintere Kopfteil jedes Wagens ist um 180° gedreht.
 *   nf  Niederflur: Wagen aus Kopfteil, Mittelteil, Kopfteil (zwei Gelenke), Boden 0,46 m
 *   hf  Hochflur: Wagen aus zwei Kopfteilen (ein Gelenk in der Mitte), Boden 1,00 m; das erste Kopfteil trägt den Stromabnehmer
 */
export type TramKind = 'nf' | 'hf';

export interface TramPart {
  model: 'tram_nf_cab' | 'tram_nf_mid' | 'tram_hf_cab' | 'tram_hf_cabb';
  /** Länge des Wagenteils ohne Faltenbalg (Meter). */
  length: number;
  /** Um 180° gedreht (Führerstand zeigt nach hinten). */
  rotated: boolean;
}

export interface TramType {
  kind: TramKind;
  parts: readonly TramPart[];
  /** Abstand der Vorderkante jedes Teils zur Spitze des Zuges (Meter). */
  offsets: readonly number[];
  length: number;
  /** Höhe des Wagenbodens über der Schienenoberkante (Meter). */
  floor: number;
  /** Modell des Türflügels. */
  door: 'tram_nf_door' | 'tram_hf_door';
}

/** Abstand zweier Teile eines Wagens (Faltenbalg) und zweier gekuppelter Wagen (Kupplung). */
export const TRAM_JOINT = 0.55;
export const TRAM_COUPLER = 0.5;
export const TRAM_WIDTH = 2.65;

const isHead = (part: TramPart) => part.model.endsWith('cab') || part.model.endsWith('cabb');

function makeType(kind: TramKind, parts: readonly TramPart[], floor: number, door: TramType['door']): TramType {
  const offsets: number[] = [];
  let at = 0;
  parts.forEach((part, i) => {
    offsets.push(at);
    const next = parts[i + 1];
    at +=
      part.length + (next && isHead(next) && isHead(part) && part.rotated && !next.rotated ? TRAM_COUPLER : TRAM_JOINT);
  });
  return { kind, parts, offsets, length: offsets[parts.length - 1] + parts[parts.length - 1].length, floor, door };
}

const NF_CAB = 9.4;
const NF_MID = 8.6;
const HF_CAB = 13.975;
export const TRAM_TYPES: Record<TramKind, TramType> = {
  nf: makeType(
    'nf',
    [
      { model: 'tram_nf_cab', length: NF_CAB, rotated: false },
      { model: 'tram_nf_mid', length: NF_MID, rotated: false },
      { model: 'tram_nf_cab', length: NF_CAB, rotated: true },
      { model: 'tram_nf_cab', length: NF_CAB, rotated: false },
      { model: 'tram_nf_mid', length: NF_MID, rotated: false },
      { model: 'tram_nf_cab', length: NF_CAB, rotated: true },
    ],
    0.46,
    'tram_nf_door',
  ),
  hf: makeType(
    'hf',
    [
      { model: 'tram_hf_cab', length: HF_CAB, rotated: false },
      { model: 'tram_hf_cabb', length: HF_CAB, rotated: true },
      { model: 'tram_hf_cab', length: HF_CAB, rotated: false },
      { model: 'tram_hf_cabb', length: HF_CAB, rotated: true },
    ],
    1.0,
    'tram_hf_door',
  ),
};
/** Beide Bauarten sind gleich lang, damit der Zug an derselben Stelle hält (Bahnsteig, Fahrplan). */
export const TRAIN_LENGTH = TRAM_TYPES.nf.length;

/** Aufbau der Busse (Meter): Länge der Teile und Faltenbalg des Gelenkbusses (passt zu `tools/build-transit.py`). */
export const BUS_SECTIONS = {
  solo: 12,
  front: 9,
  rear: 8.1,
  bellows: 1,
} as const;

/** Ein Fahrzeug als Rechteck für Stöße (Mitte, Blickrichtung, halbe Länge und Breite in Metern). */
export interface Footprint {
  x: number;
  y: number;
  dx: number;
  dy: number;
  halfLength: number;
  halfWidth: number;
  /** Fährt oder steht (für Bahn und Bus gleich, damit der Spieler nicht gegen ein Fahrzeug läuft). */
  kind: 'tram' | 'bus';
}

export interface TramLine {
  id: string;
  /** Bauart der Wagen auf dieser Linie. */
  kind: TramKind;
  /** Ziel in Richtung Westen (Ring, zur Innenstadt) und Osten (zum Rhein). */
  west: string;
  east: string;
}

/**
 * Stadtbahnlinien an der Haltestelle: Die 15 (Ring, Niederflur) endet im Süden am Ubierring, die 16 (Nord-Süd, Hochflur)
 * fährt weiter nach Bonn. Welche Linie welche Bauart fährt und die Ziele im Westen sind nicht nachgeprüft (siehe Recherche).
 */
export const TRAM_LINES: readonly TramLine[] = [
  { id: '15', kind: 'nf', west: 'Chorweiler', east: 'Ubierring' },
  { id: '16', kind: 'hf', west: 'Niehl', east: 'Bonn-Bad Godesberg' },
];

/** Takt je Richtung (Sekunden zwischen zwei Zügen): tagsüber dichter, nachts seltener. Gerafft gegenüber dem echten Takt. */
export const TRAM_HEADWAY = { day: 105, night: 270, jitter: 0.12, min: 80 } as const;
/** Halt an der Haltestelle (Sekunden): Türen öffnen sich kurz nach dem Stehen und schließen vor der Abfahrt. */
export const TRAM_DWELL = 26;

/** Waypoint auf einer Fahrspur: Ort und ungefähre Fahrtrichtung (wählt die Spur und ihre Richtung). */
export interface Waypoint {
  x: number;
  y: number;
  dx: number;
  dy: number;
}

export interface BusLine {
  id: string;
  dest: string;
  model: 'solo' | 'artic';
  /** Start, Zwischenpunkte und Ende der Strecke (der Weg dazwischen ist der kürzeste über die Spuren). */
  route: readonly Waypoint[];
  /** Haltestellen auf der Strecke (Spurpunkt, an dem die Front steht). */
  stops: readonly Waypoint[];
  /** Takt (Sekunden): tagsüber und nachts. */
  headway: { day: number; night: number };
  /** Versatz des ersten Busses (Sekunden). */
  offset: number;
}

const w = (x: number, y: number, dx: number, dy: number): Waypoint => ({ x, y, dx, dy });

/** Haltestellen der Busse (Fahrbahnhaltestellen), gemeinsam genutzt von den Linien, die dort vorbeifahren. */
export const BUS_STOPS = {
  /** Karolingerring Richtung Platz (Linien 132, 142). */
  ring: w(...BUS_STOP_POINTS.ring),
  /** Bonner Straße Richtung Platz (Linie 133). */
  bonner: w(...BUS_STOP_POINTS.bonner),
  /** Ubierring Richtung Platz, neben der Bahn (Linie 106). */
  ubier: w(...BUS_STOP_POINTS.ubier),
} as const;

/**
 * Buslinien im Ausschnitt. Nicht nachgeprüft sind die genauen Wege; die Nummern und Ziele folgen der Recherche
 * (132 Meschenich, 133 Richtung Innenstadt, 106 Marienburg, 142 Ubierring).
 */
export const BUS_LINES: readonly BusLine[] = [
  {
    id: '132',
    dest: 'Meschenich',
    model: 'artic',
    route: [w(-206.4, 8.4, 0.89, -0.45), w(-32.6, -100.6, 1, 0), w(19.6, -209, 0.19, -0.98)],
    stops: [BUS_STOPS.ring],
    headway: { day: 150, night: 420 },
    offset: 20,
  },
  {
    id: '133',
    dest: 'Neumarkt',
    model: 'artic',
    route: [w(25.7, -211.6, -0.19, 0.98), w(-183.8, 17.9, -0.72, 0.7)],
    stops: [BUS_STOPS.bonner],
    headway: { day: 170, night: 450 },
    offset: 95,
  },
  {
    id: '106',
    dest: 'Marienburg',
    model: 'solo',
    route: [w(142.5, -40.6, -0.97, -0.22), w(19.6, -209, 0.19, -0.98)],
    stops: [BUS_STOPS.ubier],
    headway: { day: 190, night: 480 },
    offset: 60,
  },
  {
    id: '142',
    dest: 'Ubierring',
    model: 'solo',
    route: [w(-206.4, 8.4, 0.89, -0.45), w(-32.6, -100.6, 1, 0), w(128, -65.3, 0.96, 0.28)],
    stops: [BUS_STOPS.ring],
    headway: { day: 200, night: 500 },
    offset: 130,
  },
];

/** Halt an der Bushaltestelle (Sekunden). */
export const BUS_DWELL = { min: 10, max: 18 } as const;
