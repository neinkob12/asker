// Der Platz vor der Severinstorburg, von Hand gestaltet. Alle Orte in Achsenkoordinaten: s läuft vom Torbogen in den
// Platz hinein (rund 12,4° gegen Süden gedreht, wie das Tor), t quer dazu (positiv nach Osten). Die Baumreihen stehen
// bei t = -10 (Westen) und t = +9,5 (Osten), der Mittelweg liegt auf der Achse. Zonen von Norden nach Süden:
//   s  2 bis 14   Torvorplatz: Granitpflaster mit Strahlen, die auf das Tor zulaufen, Beete und Hecken zu beiden Seiten
//   s 17 bis 31   Brunnen: Rund aus Pflaster mit Stern, Bänke ringsum mit Blick auf das Wasser
//   s 30 bis 62   Allee: Läufer auf der Achse, Fugenbänder quer, Baumscheiben, Sitzinseln und Bänke unter den Bäumen
//   s 56 bis 66   Südende: Fahrradbügel in Reihen
// Koordinaten fest aus der Karte (Plan: docs-Skizze in src/game3d/README.md, „Platz und Boden“).

import type { PlazaPlan } from '../plaza';

export const CHLODWIGPLATZ_PLAZA: PlazaPlan = {
  axis: { x: -16.2, y: 0.6, angle: (12.4 * Math.PI) / 180 },
  inlays: [
    // Torvorplatz und Verbindung zum Brunnen.
    { shape: 'rect', s: [2, 14], t: [-9, 9] },
    { shape: 'rect', s: [14, 18.5], t: [-1.6, 1.6] },
    // Brunnen-Rund.
    { shape: 'disc', at: [24, 0], radius: 5.8 },
    // Läufer auf dem Mittelweg bis zum Südende.
    { shape: 'rect', s: [29.5, 63], t: [-1.6, 1.6] },
  ],
  lines: [
    // Strahlen auf das Tor zu: neun Linien aus hellem Stein, vom Tor fächerförmig bis zum Rand des Vorplatzes.
    ...[-4, -3, -2, -1, 0, 1, 2, 3, 4].map((k) => ({
      from: [2.6, k * 0.5] as const,
      to: [13.6, k * 2.0] as const,
      width: 0.16,
      material: 'stone' as const,
    })),
    // Fugenbänder quer über die Allee (dunkles Pflaster auf hellen Platten).
    { from: [38, -9.2], to: [38, 9.2], width: 0.7, material: 'cobble' },
    { from: [54, -9.2], to: [54, 9.2], width: 0.7, material: 'cobble' },
    // Randlinien des Läufers, hell.
    { from: [29.5, -1.15], to: [63, -1.15], width: 0.12, material: 'stone' },
    { from: [29.5, 1.15], to: [63, 1.15], width: 0.12, material: 'stone' },
  ],
  fountain: { at: [24, 0], radius: 2.95 },
  // Bänke ringsum, mit Blick auf das Wasser (face = Ziel in Achsenkoordinaten).
  benches: [
    { at: [24, -4.7], face: [24, 0] },
    { at: [24, 4.7], face: [24, 0] },
    { at: [19.9, -3.2], face: [24, 0] },
    { at: [19.9, 3.2], face: [24, 0] },
    { at: [28.1, -3.2], face: [24, 0] },
    { at: [28.1, 3.2], face: [24, 0] },
    // Sitzinseln: zwei Bänke einander gegenüber, daneben Papierkorb und Kübel.
    { at: [44, -15.1], face: [44, -13.9] },
    { at: [44, -12.7], face: [44, -13.9] },
    { at: [50, 15.4], face: [50, 16.6] },
    { at: [50, 17.8], face: [50, 16.6] },
    { at: [18, -13.2], face: [18, -12] },
    { at: [18, -10.8], face: [18, -12] },
  ],
  bins: [{ at: [22.2, -5.6] }, { at: [25.8, 5.6] }, { at: [45.9, -13.9] }, { at: [51.9, 16.6] }, { at: [19.9, -11.9] }],
  planters: [
    { at: [42.4, -13.9], model: 'planter2' },
    { at: [48.1, 16.6], model: 'planter2' },
    { at: [16.1, -12], model: 'planter' },
    { at: [3.4, -5.4], model: 'planter2' },
    { at: [3.4, 5.4], model: 'planter2' },
    { at: [60.5, -5.5], model: 'planterbox' },
    { at: [60.5, 5.5], model: 'planterbox' },
  ],
  bikeRows: [
    { from: [57, -17.4], to: [65, -17.4], step: 1.0 },
    { from: [57, 15.2], to: [64, 15.2], step: 1.0 },
  ],
  bollards: [
    // Vor dem Tor: eine Reihe quer zur Achse, in der Mitte offen.
    { from: [14.8, -8.5], to: [14.8, -3.5], step: 1.7 },
    { from: [14.8, 3.5], to: [14.8, 8.5], step: 1.7 },
  ],
  lamps: [
    [8, -6.4],
    [8, 6.4],
    [24, -11.8],
    [24, 11.8],
    [40, -13],
    [40, 13],
    [56, -13],
    [56, 13],
    [46.5, -3.4],
    [46.5, 3.4],
    [64.5, -9.5],
  ],
  beds: [
    // Beete beiderseits des Vorplatzes, innen eine Hecke, dahinter Sträucher und Stauden.
    { s: [3, 13.5], t: [-12.6, -9.9], hedge: 'inner' },
    { s: [3, 13.5], t: [9.9, 12.6], hedge: 'inner' },
  ],
  drinking: [[40.2, -11.3]],
  stringLights: { s: [26, 70], t: [-16, 16] },
};
