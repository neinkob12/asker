// Gemeinsame Schnittstelle der Figuren im Stil-Labor: Dieselben Befehle gelten für die Figur aus dem Code und die
// Figur aus dem freien Paket, damit man beide nebeneinander stellen und vergleichen kann.

import type { Object3D, Vector3 } from 'three';
import type { Mood } from './paintFace';

/** Kleine Gesten, die ein Gegenüber im Gespräch oder bei einem Abcheck zeigt. */
export const GESTURES = ['wave', 'phone', 'give', 'talk', 'hit', 'guard'] as const;
export type GestureKind = (typeof GESTURES)[number];

export const GESTURE_LABELS: Record<GestureKind, string> = {
  wave: 'Winken',
  phone: 'Handy',
  give: 'Übergabe',
  talk: 'Reden',
  hit: 'Getroffen',
  guard: 'Deckung',
};

export interface Figure {
  /** Aus dem Code gebaut oder aus einem freien Paket geladen. */
  readonly kind: 'code' | 'pack';
  /** Wurzel: Füße auf y = 0, die Figur schaut nach +Z. */
  readonly object: Object3D;
  /** Körpergröße in Metern. */
  readonly height: number;
  /** Ein Bild weiter: dt in Sekunden, speed = Gehtempo in m/s (0 = steht). */
  update(dt: number, speed: number): void;
  /** Zeigt eine Geste (null = zurück zur Grundhaltung); nach `seconds` löst sie sich von selbst. */
  gesture(kind: GestureKind | null, seconds?: number): void;
  /**
   * Der Blick folgt einem Punkt (Weltkoordinaten); null = Blick ins Leere, die Figur sieht sich wieder von selbst um.
   * Der Kopf dreht sich nur in Grenzen, wer hinter der Figur steht, wird nicht angesehen.
   */
  lookAt(point: Vector3 | null): void;
  /** Stimmung im Gesicht (Brauen, Augen, Mund); das Blinzeln und Reden läuft darüber weiter. */
  setMood(mood: Mood): void;
  /** Hebt Gesicht und Hände im Dunkeln an, damit man sie lesen kann: 0 = aus (Tag), 1 = voll (Nacht). */
  setNightLift(amount: number): void;
  dispose(): void;
}
