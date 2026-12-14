// Das Trafohäuschen: ein freistehendes Gebäude von knapp zehn Quadratmetern in den Kartendaten, das als gewöhnliches Haus
// (Fassade, Fenster, Plakate) wie eine grüne Kiste mitten auf dem Platz stand. Hier wird es zu dem, was es ist: ein
// Betonhäuschen mit Sockel, flachem Dach mit Überstand, zweiflügiger Blechtür mit Lüftungsschlitzen, Lüftungsgittern an
// den Seiten und einem Warnschild. Lokale Achsen: X quer zur Tür, Z zur Tür hin (+Z), Y nach oben, Ursprung am Boden.

import { BoxGeometry, type Group } from 'three';
import type { KiezMaterials } from './materials';
import { PartBin } from './parts';
import type { KiezBuilding } from './types';

export interface Substation {
  group: Group;
  /** Wände für die Kollision in lokalen Koordinaten [x0, z0, x1, z1]. */
  colliders: number[][];
}

/** Ein freistehendes Kleingebäude ohne Angaben: so klein, dass es nur ein Trafo oder ein Schaltkasten sein kann. */
export const SUBSTATION_MAX_AREA = 12;
export const SUBSTATION_ISOLATION = 1.5;

export function isSubstation(building: KiezBuilding, area: number, neighbourDistance: number): boolean {
  return (
    area > 0 &&
    area < SUBSTATION_MAX_AREA &&
    neighbourDistance > SUBSTATION_ISOLATION &&
    !building.kind &&
    !building.name &&
    building.floors === undefined &&
    building.height === undefined
  );
}

export function buildSubstation(materials: KiezMaterials, width: number, depth: number): Substation {
  const bin = new PartBin();
  const props = materials.props;
  const box = (w: number, h: number, d: number, x: number, y: number, z: number, color: number) =>
    bin.add(new BoxGeometry(w, h, d), props, { x, y: y + h / 2, z, color });
  const body = 2.9;
  const plinth = 0.45;
  // Sockel, Körper, Dach mit Überstand und eine Aufkantung obenauf.
  box(width + 0.12, plinth, depth + 0.12, 0, 0, 0, 0x5d5c58);
  box(width, body, depth, 0, plinth, 0, 0xb2b0a6);
  box(width + 0.36, 0.14, depth + 0.36, 0, plinth + body, 0, 0x45484d);
  box(width + 0.36, 0.06, 0.06, 0, plinth + body + 0.14, depth / 2 + 0.15, 0x3a3d41);
  box(width + 0.36, 0.06, 0.06, 0, plinth + body + 0.14, -depth / 2 - 0.15, 0x3a3d41);
  // Tür in der Vorderseite: zwei Flügel, Schlitze, Griff, darüber das Warnschild.
  const front = depth / 2;
  const doorW = Math.min(1.7, width - 0.7);
  box(doorW + 0.1, 2.25, 0.05, 0, plinth, front + 0.02, 0x3a3f3b);
  box(doorW / 2 - 0.02, 2.15, 0.06, -doorW / 4, plinth + 0.05, front + 0.04, 0x56625a);
  box(doorW / 2 - 0.02, 2.15, 0.06, doorW / 4, plinth + 0.05, front + 0.04, 0x56625a);
  for (let k = 0; k < 7; k++) {
    for (const side of [-1, 1]) {
      box(doorW / 2 - 0.3, 0.025, 0.03, (side * doorW) / 4, plinth + 1.2 + k * 0.1, front + 0.08, 0x2f342f);
    }
  }
  box(0.04, 0.3, 0.06, -0.12, plinth + 1.0, front + 0.1, 0x9a9a94);
  box(0.04, 0.3, 0.06, 0.12, plinth + 1.0, front + 0.1, 0x9a9a94);
  box(0.34, 0.34, 0.02, doorW / 2 + 0.35, plinth + 1.6, front + 0.01, 0xd9b620);
  box(0.06, 0.22, 0.025, doorW / 2 + 0.35, plinth + 1.6, front + 0.02, 0x1b1b1b);
  // Lüftungsgitter an beiden Seiten.
  for (const side of [-1, 1]) {
    box(0.04, 0.55, Math.min(1.2, depth - 0.8), side * (width / 2 + 0.01), plinth + 2.0, 0, 0x3c403d);
    for (let k = 0; k < 5; k++) {
      box(0.05, 0.02, Math.min(1.2, depth - 0.8) - 0.1, side * (width / 2 + 0.02), plinth + 1.8 + k * 0.1, 0, 0x6c716b);
    }
  }
  // Schmutzstreifen unter dem Dach.
  box(width + 0.01, 0.4, depth + 0.01, 0, plinth + body - 0.4, 0, 0x9d9b92);
  const group = bin.build('substation');
  const hx = width / 2 + 0.06;
  const hz = depth / 2 + 0.06;
  return {
    group,
    colliders: [
      [-hx, -hz, hx, -hz],
      [hx, -hz, hx, hz],
      [hx, hz, -hx, hz],
      [-hx, hz, -hx, -hz],
    ],
  };
}
