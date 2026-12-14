// Wo auf einer Fahrbahn gefahren und wo geparkt wird. Eine Regel für die ganze Welt: Die Parkplätze (`cars.ts`) und die
// Fahrspuren (`life/lanes.ts`) fragen beide hier, damit keine Spur in einem Parkstreifen liegt und keine Spur am Rand
// einer Fahrbahn klebt. Reine Rechnung auf der Straßenbreite, ohne three.js.
//
// Lagen sind seitliche Maße zur Straßenlinie (Mittellinie der Daten), in Linienrichtung gesehen rechts positiv.
// Die Fahrbahn reicht von −Breite/2 bis +Breite/2 (Bordstein). Ein Parkstreifen nimmt `PARK_DEPTH` vom Bordstein weg, der
// Rest ist die freie Fahrbahn [lo, hi]. Darin liegen die Fahrstreifen mittig: eine Einbahnspur in der Mitte der freien
// Fahrbahn, bei zwei Richtungen je eine Spur in der Mitte ihrer Hälfte (Rechtsverkehr).

import { lineLength } from './geo';
import type { KiezRoad } from './types';

/** Straßenarten, auf denen Autos fahren (die Spuren in `life/lanes.ts`). */
export const DRIVE_ROAD_CLASSES: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary', 'residential']);
/** Straßenarten, an denen geparkt wird. */
export const PARKING_ROAD_CLASSES: ReadonlySet<string> = new Set([
  'secondary',
  'tertiary',
  'residential',
  'living_street',
]);

/** Abstand der Autos zum Bordstein (Meter). */
export const PARK_CURB_GAP = 0.22;
/** Breite des breitesten parkenden Autos (Transporter), nicht ganz. */
export const PARK_CAR_WIDTH = 2.0;
/** So tief reicht der Parkstreifen vom Bordstein in die Fahrbahn: Lücke zum Bordstein und das breiteste Auto. */
export const PARK_DEPTH = PARK_CURB_GAP + PARK_CAR_WIDTH;
/** Mindestbreite des Streifens einer Spur, wenn zwei Richtungen sich eine Fahrbahn teilen (Auto 1,82 m plus Luft). */
export const LANE_STRIP_MIN = 2.6;
/** Mindestbreite einer Einbahnspur (neben Parkern, damit ein Transporter mit Spiegeln passt). */
export const ONEWAY_STRIP_MIN = 3.1;
/** Kürzere Straßenstücke haben keinen Parkstreifen (das erste Auto steht 9 m hinter dem Anfang, das letzte 9 m davor). */
export const PARK_MIN_LENGTH = 24;
/** Abstand der Radfahrer zum Bordstein bzw. zu parkenden Autos (Türen). */
export const BIKE_CURB_GAP = 0.55;
export const BIKE_DOOR_GAP = 0.9;

export interface LaneSpace {
  /** Mitte der Spur, seitlich zur Straßenlinie (rechts der Linie positiv). */
  center: number;
  /** Breite des freien Streifens dieser Spur. */
  strip: number;
  /** Steht rechts der Spur (in ihrer Fahrtrichtung) ein Parkstreifen? */
  parkedRight: boolean;
  /** So weit (Meter) darf ein Auto zum Ausweichen nach links rücken. */
  evade: number;
}

export interface RoadSpace {
  /** Parkstreifen rechts und links der Linie. */
  parkRight: boolean;
  parkLeft: boolean;
  /** Freie Fahrbahn zwischen Bordstein bzw. Parkstreifen. */
  lo: number;
  hi: number;
  /** Spur in Richtung der Linie; die Gegenspur (gegen die Linie) gibt es nur bei zwei Richtungen. */
  forward: LaneSpace;
  backward: LaneSpace | null;
  /** Zwei Richtungen waren in den Daten, passen aber nicht nebeneinander: nur eine Spur (wie eine Einbahnstraße). */
  squeezed: boolean;
}

/** Ob die Straße eine Buslinie trägt (Namen aus den Daten der Haltestellen): dort parkt höchstens eine Seite. */
export function isBusRoad(road: KiezRoad, busRoads: readonly string[]): boolean {
  return road.name !== undefined && busRoads.includes(road.name);
}

/**
 * Parkstreifen einer Straße: so viele Seiten, wie neben den Spuren noch Platz haben (zwei Richtungen brauchen
 * `LANE_STRIP_MIN` je Spur, eine Einbahnspur `ONEWAY_STRIP_MIN`). Eine Seite ist immer die rechte der Linie. Buslinien
 * bekommen höchstens eine Seite.
 */
export function parkingOf(road: KiezRoad, bus = false): { right: boolean; left: boolean } {
  const none = { right: false, left: false };
  if (!PARKING_ROAD_CLASSES.has(road.class) || road.width < 5.5 || lineLength(road.line) < PARK_MIN_LENGTH) return none;
  const need = !DRIVE_ROAD_CLASSES.has(road.class) ? 0 : road.oneway ? ONEWAY_STRIP_MIN : 2 * LANE_STRIP_MIN;
  const both = !bus && road.width - 2 * PARK_DEPTH >= need;
  if (both) return { right: true, left: true };
  if (road.width - PARK_DEPTH >= need) return { right: true, left: false };
  return none;
}

export function roadSpace(road: KiezRoad, bus = false): RoadSpace {
  const half = road.width / 2;
  const park = parkingOf(road, bus);
  const lo = -half + (park.left ? PARK_DEPTH : 0);
  const hi = half - (park.right ? PARK_DEPTH : 0);
  const free = hi - lo;
  const mid = (lo + hi) / 2;
  const twoWay = road.oneway !== true && free >= 2 * LANE_STRIP_MIN;
  if (!twoWay) {
    return {
      parkRight: park.right,
      parkLeft: park.left,
      lo,
      hi,
      forward: { center: mid, strip: free, parkedRight: park.right, evade: Math.max(0, free / 2 - 1.1) },
      backward: null,
      squeezed: road.oneway !== true,
    };
  }
  const strip = free / 2;
  return {
    parkRight: park.right,
    parkLeft: park.left,
    lo,
    hi,
    forward: { center: (mid + hi) / 2, strip, parkedRight: park.right, evade: 2.1 },
    backward: { center: (lo + mid) / 2, strip, parkedRight: park.left, evade: 2.1 },
    squeezed: false,
  };
}

/** Seitenversatz von Rädern und Rollern nach rechts in ihrer Spur: sie halten sich am rechten Rand des Streifens. */
export function bikeSide(lane: Pick<LaneSpace, 'strip' | 'parkedRight'>, halfWidth = 0.3): number {
  const gap = lane.parkedRight ? BIKE_DOOR_GAP : BIKE_CURB_GAP;
  return Math.max(0, lane.strip / 2 - halfWidth - gap);
}
