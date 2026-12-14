// Stellschrauben für ruhiges, dezentes Licht (Auftrag „Licht flackert“). Alles, womit man Glühen, Höfe und Zeitverhalten
// des Lichts einstellt, steht hier an einer Stelle; Bühne, Atmosphäre, Fassadenmaterial und Fahrzeugmaterial lesen es.
//
// Grundsatz: Helle Pixel werden VOR dem Bloom begrenzt und gemittelt (kleine, sehr helle Flächen blitzen sonst von Bild
// zu Bild), Lichter blenden weich ein und aus, und alles, was zeitlich schwankt, bewegt sich langsam und klein.

export const LIGHT_STYLE = {
  /** Obergrenze der Helligkeit eines Pixels im HDR-Bild (linear). Darüber ist es ohnehin weiß; Glanzlichter von wenigen Pixeln wären sonst Fireflies. */
  hdrMax: 5,
  bloom: {
    /** Weiches Knie unter der Schwelle (linear): Der Bloom setzt allmählich ein statt an einer harten Kante. */
    knee: 0.55,
    /** Mehr als dieser Wert (Helligkeit je Abtastung) fließt nicht in den Bloom: ein Fenster glüht dann nicht stärker als eine Laterne. */
    clamp: 2.4,
    /** Abstand der vier Abtastungen des Vorfilters in Pixeln (vergrößert die Mindestgröße eines Glühens, ruhiger Bloom). */
    tapOffset: 1.5,
    /** Strahlungsstärke je Stimmung (Nacht, Dämmerung, Tag). */
    strength: { night: 0.2, dusk: 0.18, day: 0.05 },
    radius: { night: 0.55, dusk: 0.5, day: 0.4 },
    threshold: { night: 0.95, dusk: 0.98, day: 1.05 },
  },
  /** Echte Lichter an den nächsten Quellen. */
  lights: {
    /** Zeit in Sekunden, in der ein Licht ein- oder ausblendet, wenn die Auswahl wechselt. */
    fadeSeconds: 0.45,
    /** Wie oft die Auswahl neu berechnet wird (Sekunden). */
    pickEvery: 0.25,
    /** Ein Licht bleibt ausgewählt, solange sein Rang kleiner ist als Anzahl + diese Reserve (Hysterese). */
    stayMargin: 3,
  },
  /** Schatten: Die Lichtkamera rastet auf ganze Texel ein (Texelgröße aus Kartenbreite und Reichweite). */
  shadow: { mapSize: 2048, snapTexels: 16 },
  /** Fernseher hinter Fenstern: langsam, wenig, ohne harte Sprünge. */
  tv: {
    base: 0.82,
    swing: 0.07,
    /** Schnellste Schwingung (rad/s); darunter ist es ein Wabern, kein Flimmern. */
    rate: 1.3,
    /** Wechsel der Szene alle so viele Sekunden, weich überblendet. */
    sceneSeconds: 5,
    sceneSwing: 0.12,
  },
  /**
   * Kleinste Rauheit glatter Flächen. Ein fast perfekter Spiegel (Rauheit 0,05) gibt von einer Punktlichtquelle nur einen
   * winzigen, extrem hellen Fleck zurück; der springt mit jeder Kopfbewegung an und aus. Etwas mehr Rauheit macht den
   * Fleck größer und weicher, die Spiegelung des Himmels bleibt glänzend.
   */
  smooth: { glass: 0.18, vehicleGlass: 0.34, chrome: 0.3 },
  /** Autos nachts. */
  vehicle: {
    headBase: 0.25,
    headNight: 1.1,
    tailBase: 0.3,
    tailNight: 1.2,
    brake: 1.6,
    /** Bremslicht: Mindestdauer an, Zeit zum Aufblenden und zum Ausblenden (Sekunden). */
    brakeHold: 0.45,
    brakeAttack: 0.08,
    brakeRelease: 0.25,
    beamOpacity: 0.13,
    clearcoatRoughness: 0.4,
  },
  /** Höfe, Schein am Boden und Sprites. */
  halo: {
    base: 0.14,
    fog: 11,
    wet: 0.12,
    maxFog: 0.3,
    /** Form des Hofs um Lampen: weiter Schein (Abfall, Stärke) und enger Kern (Abfall, Stärke). */
    soft: 5,
    broad: 0.6,
    tight: 26,
    core: 0.3,
  },
  pool: { strength: 0.36 },
} as const;
