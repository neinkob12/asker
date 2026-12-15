// Die Schichten des Bodens, von unten nach oben. Jede Schicht hat eine feste Höhe über der Fahrbahn und einen
// Polygon-Versatz (Tiefenpuffer): Wo zwei Flächen übereinanderliegen, gewinnt immer die obere, aus jedem Abstand und
// ohne Flimmern. Wer eine neue Bodenfläche anlegt, sucht sich hier eine Schicht (oder legt eine an) und nimmt Höhe und
// Versatz von dort, nie eine eigene Zahl.
//
//   Fahrbahn (Asphalt) 0
//   Pflaster im Gleiskörper    +0,002   Versatz -1
//   Rinne                      +0,006   Versatz -1
//   Rillen der Schienen        +0,009   Versatz -2
//   Markierungen (Zebra, Linien) +0,012 Versatz -3
//   Schienenkopf               +0,014   Versatz -4
//   Gehweg/Platz               CURB     (Bordstein 14 cm über der Fahrbahn)
//   Bordsteinkopf              CURB+0,004 Versatz -1
//   Pflasterband (Einlage)     CURB+0,010 Versatz -2
//   Steinlinie auf der Einlage CURB+0,013 Versatz -3
//   Rasen                      CURB+0,020 Versatz -3
//   Beet, Baumscheibe, Kante   CURB+0,026 Versatz -4 (Einfassungen stehen höher, siehe EDGING)
//   Flecken (Laub, Öl)         auf dem Boden darunter +0,008, Versatz -5

/** Höhe des Bordsteins: Gehwege liegen so viel über der Fahrbahn. */
export const CURB = 0.14;

export interface Layer {
  /** Höhe über der Fahrbahn (bei Schichten auf dem Gehweg: über dem Gehweg, siehe onPavement). */
  h: number;
  /** Polygon-Versatz im Tiefenpuffer (negativ = näher zur Kamera). */
  offset: number;
}

export const LAYERS = {
  asphalt: { h: 0, offset: 0 },
  trackFloor: { h: 0.002, offset: -1 },
  gutter: { h: 0.006, offset: -1 },
  groove: { h: 0.009, offset: -2 },
  marking: { h: 0.012, offset: -3 },
  rail: { h: 0.014, offset: -4 },
  pavement: { h: CURB, offset: 0 },
  curbTop: { h: CURB + 0.004, offset: -1 },
  inlay: { h: CURB + 0.01, offset: -2 },
  inlayLine: { h: CURB + 0.013, offset: -3 },
  green: { h: CURB + 0.02, offset: -3 },
  bed: { h: CURB + 0.026, offset: -4 },
  decal: { h: 0.008, offset: -5 },
} as const satisfies Record<string, Layer>;

/** Einfassung von Rasen und Beeten: Kante des Steins über dem Gehweg. */
export const EDGING = 0.07;

/** Material-Einstellungen für den Versatz einer Schicht. */
export function layerOffset(layer: Layer): {
  polygonOffset: boolean;
  polygonOffsetFactor: number;
  polygonOffsetUnits: number;
} {
  return { polygonOffset: layer.offset !== 0, polygonOffsetFactor: layer.offset, polygonOffsetUnits: layer.offset };
}
