// Bushaltestellen am Chlodwigplatz als reine Daten (Ort auf der Fahrspur in Daten-Koordinaten und Fahrtrichtung). Die Linien
// (life/transit.ts) halten hier mit der Front, die Straße (world/street.ts) stellt rechts daneben ein Wartehäuschen und ein
// Haltestellenschild. Eigene Datei, damit `world` nichts aus `life` holen muss.

export type StopPoint = readonly [x: number, y: number, dx: number, dy: number];

export const BUS_STOP_POINTS = {
  /** Karolingerring Richtung Platz. */
  ring: [-89.9, -68.8, 0.82, -0.57],
  /** Bonner Straße Richtung Platz. */
  bonner: [15.1, -160.7, -0.19, 0.98],
  /** Ubierring Richtung Platz, neben der Bahn. */
  ubier: [60.0, -61.2, -0.97, -0.23],
} as const satisfies Record<string, StopPoint>;

/**
 * Straßen mit Buslinie, auf denen geparkt wird (Namen aus den Kiez-Daten; die Ringe und der Platz sind
 * Hauptstraßen ohne Parkstreifen). Dort parkt höchstens eine Seite, und an den Haltestellen (`BUS_STOP_CLEAR`) niemand.
 * `life/busPlan.test.ts` prüft, dass keine Linie über eine andere Straße mit Parkstreifen fährt.
 */
export const BUS_ROAD_NAMES: readonly string[] = ['Bonner Straße'];

/** So weit (Meter) um eine Haltestelle bleibt der Straßenrand frei von parkenden Autos (Halt des Gelenkbusses). */
export const BUS_STOP_CLEAR = 24;
