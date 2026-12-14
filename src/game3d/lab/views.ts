// Blickpunkte des Stil-Labors am Chlodwigplatz. Orte in Daten-Koordinaten (x Osten, y Norden, Höhe in Metern).

export interface LabView {
  id: string;
  label: string;
  /** Auge: x, y und Höhe (die Höhe zählt nur bei free, sonst steht man auf dem Boden). */
  eye: readonly [number, number, number];
  target: readonly [number, number, number];
  /** Schwebende Kamera (Überblick). */
  free?: boolean;
  /** Blick in einen begehbaren Laden (Kennung aus SHOPS): Auge und Ziel gibt der Plan des Ladens vor (`roomCamera`). */
  room?: { shop: string };
}

/** Blickpunkte im Raum: hinein (an der Tür), zurück (von hinten zur Tür), Seite, von draußen und durchs Schaufenster. */
export const ROOM_CAMS = ['hinein', 'zurueck', 'seite', 'aussen', 'fenster'] as const;
export type RoomCam = (typeof ROOM_CAMS)[number];

/** Auge und Ziel (u, v, Höhe in Raumkoordinaten) für einen Blick in einen Raum der Breite w und Tiefe d. */
export function roomCamera(
  cam: RoomCam,
  w: number,
  d: number,
  doorU: number,
): { eye: [number, number, number]; target: [number, number, number] } {
  switch (cam) {
    case 'zurueck':
      return { eye: [w / 2, d - 0.9, 1.65], target: [doorU, 0, 1.5] };
    case 'seite':
      return { eye: [0.7, d * 0.55, 1.65], target: [w, d * 0.45, 1.2] };
    case 'aussen':
      return { eye: [doorU + 0.4, -5.5, 1.7], target: [w / 2, d * 0.5, 1.3] };
    case 'fenster':
      return { eye: [doorU - 2.2, -1.1, 1.65], target: [doorU + 1.6, d * 0.5, 1.2] };
    default:
      return { eye: [doorU, 0.9, 1.65], target: [w / 2, d, 1.35] };
  }
}

/** Acht Figuren auf einer Linie von Norden nach Süden, jede in einer anderen Phase des Gangs, alle mit Blick nach Süden. */
export const GAIT_SHEET = { x: 7.2, y: -25, step: 0.95, count: 8, speed: 1.4 };

/** Wo die Figuren zum Vergleich stehen: vor dem Büdchen am Platz, in einer Reihe von Norden nach Süden, Blick nach Westen. */
export const FIGURE_ROW = { x: 7.2, y: -25, step: 1.6, facing: -Math.PI / 2 };

/**
 * Die Vielfalt: Figuren in Gruppen zu fünf, alle Gruppen an derselben Stelle (zu sehen ist immer nur eine). Näher dran
 * als die Vergleichsreihe, damit man Einzelheiten sieht.
 */
export const GALLERY_ROW = { x: FIGURE_ROW.x, y: FIGURE_ROW.y, step: 1.25, count: 5, distance: 3.4 };

/** Querposition (data-y) des Platzes `slot` in einer Gruppe der Galerie. */
export function galleryY(slot: number): number {
  return GALLERY_ROW.y - (slot - (GALLERY_ROW.count - 1) / 2) * GALLERY_ROW.step;
}

export const VIEWS: readonly LabView[] = [
  { id: 'platz', label: 'Platz', eye: [-6.5, -57, 1.7], target: [-17.5, 6, 9] },
  { id: 'torburg', label: 'Torburg', eye: [-4, -15, 1.7], target: [-17.5, 5, 12.5] },
  { id: 'buedchen', label: 'Büdchen', eye: [-7, -39, 1.7], target: [10.5, -25, 2.4] },
  { id: 'figuren', label: 'Figuren', eye: [1.2, -25, 1.7], target: [7.2, -25, 1.15] },
  { id: 'kreisel', label: 'Kreisel', eye: [-14, -112, 1.7], target: [5, -60, 6] },
  { id: 'ring', label: 'Ubierring', eye: [28, -80.5, 1.7], target: [150, -48, 4] },
  { id: 'gasse', label: 'Seitenstraße', eye: [-58, -112.5, 1.7], target: [-140, -137, 4] },
  { id: 'ueberblick', label: 'Überblick', eye: [70, -150, 70], target: [-12, -25, 0], free: true },
  // Die Vielfalt der Figuren, fünf auf einmal (Gruppe und Rückseite im Bedienfeld).
  {
    id: 'vielfalt',
    label: 'Vielfalt',
    eye: [GALLERY_ROW.x - GALLERY_ROW.distance, GALLERY_ROW.y, 1.55],
    target: [GALLERY_ROW.x, GALLERY_ROW.y, 1],
  },
  // Begehbare Läden (Ansichten mit &richtung=hinein|zurueck|seite|aussen|fenster).
  ...[
    ['kiosk', 'Büdchen innen', 'buedchen'],
    ['kneipe', 'Kneipe innen', 'kneipe'],
    ['waschsalon', 'Waschsalon innen', 'waschsalon'],
    ['imbiss', 'Imbiss innen', 'imbiss'],
    ['spaeti', 'Getränkemarkt innen', 'getraenke'],
    ['baecker', 'Bäckerei innen', 'backstube'],
    ['trinkhalle', 'Trinkhalle innen', 'trinkhalle'],
    ['grill', 'Grill innen', 'grill'],
    ['eckkiosk', 'Eck-Kiosk innen', 'eckkiosk'],
  ].map(([id, label, shop]) => ({
    id,
    label,
    eye: [0, 0, 1.7] as const,
    target: [0, 1, 1.5] as const,
    room: { shop },
  })),
  // Der Gang in acht Bildern nebeneinander (Seitenansicht auf Hüfthöhe, schwebende Kamera).
  {
    id: 'gang',
    label: 'Gang',
    eye: [GAIT_SHEET.x - 5.4, GAIT_SHEET.y, 1.05],
    target: [GAIT_SHEET.x, GAIT_SHEET.y, 0.98],
    free: true,
  },
];

/** Feste Läden für die Bilder: ein Punkt im Haus und die Kennung des Ladens. */
export const LAB_SHOPS: readonly { at: readonly [number, number]; shop: string }[] = [
  { at: [15, -26], shop: 'buedchen' },
];
