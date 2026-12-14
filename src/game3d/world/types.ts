// Daten eines Kiezes für das 3D-Spiel: Gebäude-Grundrisse, Fahrbahnen und Flächen in lokalen Metern.
// Erzeugt von src/game3d/tools/build-kiez.py aus Overture Maps (abgeleitet von OpenStreetMap, ODbL).
//
// Koordinaten: x nach Osten, y nach Norden, Ursprung = origin. Ringe sind geschlossen gedacht (der erste Punkt wird am
// Ende nicht wiederholt), außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn. Alles als flache Zahlenfolgen
// [x0, y0, x1, y1, …], auf Dezimeter gerundet.

export interface KiezBuilding {
  /** Außenring. */
  ring: readonly number[];
  /** Innenhöfe. */
  holes?: readonly (readonly number[])[];
  /** Höhe in Metern aus den Kartendaten, falls bekannt. */
  height?: number;
  /** Zahl der Geschosse aus den Kartendaten, falls bekannt. */
  floors?: number;
  /** Art laut Kartendaten, z.B. 'residential', 'commercial', 'church', 'garage'. */
  kind?: string;
  /** Dachform laut Kartendaten, z.B. 'flat', 'gabled', 'hipped', 'mansard'. */
  roof?: string;
  /** Name laut Kartendaten. Nur zur Orientierung beim Bauen, erscheint nicht im Spiel. */
  name?: string;
}

export type KiezRoadClass =
  | 'primary'
  | 'secondary'
  | 'tertiary'
  | 'residential'
  | 'living_street'
  | 'service'
  | 'pedestrian'
  | 'footway'
  | 'cycleway'
  | 'steps'
  | 'rail';

export interface KiezRoad {
  class: KiezRoadClass;
  /** Mittellinie. */
  line: readonly number[];
  /** Breite in Metern (aus der Straßenart geschätzt). */
  width: number;
  name?: string;
  /** Einbahnstraße in Richtung der Linie. */
  oneway?: boolean;
}

export interface KiezArea {
  ring: readonly number[];
  holes?: readonly (readonly number[])[];
}

/** Gleiskörper einer Gleislinie (siehe trackbed.ts): ein Streifen auf Fahrbahnhöhe mit Pflaster, wo vorher Gehweg lag. */
export interface KiezTrackBed {
  line: readonly number[];
  /** Halbe Breite des Streifens. */
  half: number;
  /** Pflaster als konvexe Vielecke (flache Zahlenfolgen). */
  floor: readonly (readonly number[])[];
}

export interface KiezData {
  id: string;
  name: string;
  /** Ursprung der lokalen Koordinaten. */
  origin: { lng: number; lat: number };
  /** Halbe Kantenlänge des Ausschnitts in Metern (ein Quadrat um den Ursprung). */
  half: number;
  /** Overture-Release der Daten. */
  release: string;
  buildings: readonly KiezBuilding[];
  /** Fahrbahnen (Mittellinien mit Breite), dazu Wege und Schienen. */
  roads: readonly KiezRoad[];
  /** Gehweg- und Platzflächen: der Ausschnitt ohne die Fahrbahnen. Gebäude stehen darauf. */
  blocks: readonly KiezArea[];
  /** Grünflächen (Parks, Rasen). */
  green: readonly KiezArea[];
  /** Wasserflächen. */
  water: readonly KiezArea[];
  /** Einzelne Bäume aus den Kartendaten [x0, y0, x1, y1, …]. */
  trees: readonly number[];
  /** Gleiskörper (nur nach `applyTrackBeds`): die Flächen oben sind dann dort ausgeschnitten. */
  trackBeds?: readonly KiezTrackBed[];
}
