// Gemeinsame Schnittstelle der Figuren im Stil-Labor: Dieselben Befehle gelten für die Figur aus dem Code und die
// Figur aus dem freien Paket, damit man beide nebeneinander stellen und vergleichen kann.

import type { Object3D } from 'three';

export interface Figure {
  /** Aus dem Code gebaut oder aus einem freien Paket geladen. */
  readonly kind: 'code' | 'pack';
  /** Wurzel: Füße auf y = 0, die Figur schaut nach +Z. */
  readonly object: Object3D;
  /** Körpergröße in Metern. */
  readonly height: number;
  /** Ein Bild weiter: dt in Sekunden, speed = Gehtempo in m/s (0 = steht). */
  update(dt: number, speed: number): void;
  dispose(): void;
}
