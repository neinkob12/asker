// Gemeinsame Schnittstelle der Figuren im Stil-Labor: Dieselben Befehle gelten für die Figur aus dem Code und die
// Figur aus dem freien Paket, damit man beide nebeneinander stellen und vergleichen kann.

import type { Object3D, Vector3 } from 'three';
import type { Mood } from './paintFace';
import type { BodyPose, Points } from './ragdoll';
import type { Impact } from './reactions';

/** Kleine Gesten, die ein Gegenüber im Gespräch oder bei einem Abcheck zeigt. */
export const GESTURES = ['wave', 'phone', 'give', 'talk', 'hit', 'guard', 'punch', 'shove', 'film', 'stance'] as const;
export type GestureKind = (typeof GESTURES)[number];

export const GESTURE_LABELS: Record<GestureKind, string> = {
  wave: 'Winken',
  phone: 'Handy',
  give: 'Übergabe',
  talk: 'Reden',
  hit: 'Getroffen',
  guard: 'Deckung',
  punch: 'Gegenschlag',
  shove: 'Schubsen',
  film: 'Filmen',
  stance: 'Kampfstand',
};

/** Gesicht und Körper nach einem Kampf: Augen zu (bewusstlos, tot) und Schmerz (Brauen, Lider, Mund). */
export interface Condition {
  shut: number;
  pain: number;
}

/**
 * Was ein Kampf von einer Figur braucht (nur die Figuren aus dem Code haben es): Haltung von außen (Fall, Liegen,
 * Aufstehen), Wucht des Treffers, Rückwärtsgehen beim Taumeln, Hocke und Gesicht.
 */
export interface FightControl {
  /** Alle Körperpunkte in der Haltung des letzten Bildes (Raum der Figur, Meter). */
  points(): Points;
  /** Die Haltung der Knochen im letzten Bild. */
  readPose(): BodyPose;
  /** Maße der Knochen (für die Vorwärtskinematik). */
  dims(): import('./ragdoll').BodyDims;
  /** Haltung von außen übernehmen (null = die eigene Bewegung gilt wieder); weight blendet gegen die Bewegung. */
  setPose(pose: BodyPose | null, weight?: number, upperWeight?: number): void;
  setImpact(impact: Impact | null): void;
  setCrouch(amount: number): void;
  setCondition(condition: Partial<Condition>): void;
  /** Hände zur Faust ballen (0 locker bis 1 geballt, beide Hände; wird weich erreicht). */
  setFist(amount: number): void;
  /** Tempo der Beine (m/s, negativ = rückwärts), unabhängig vom Passanten; null = wie das Passanten-Tempo. */
  setDrive(speed: number | null): void;
}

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
  gesture(kind: GestureKind | null, seconds?: number, immediate?: boolean): void;
  /**
   * Der Blick folgt einem Punkt (Weltkoordinaten); null = Blick ins Leere, die Figur sieht sich wieder von selbst um.
   * Der Kopf dreht sich nur in Grenzen, wer hinter der Figur steht, wird nicht angesehen.
   */
  lookAt(point: Vector3 | null): void;
  /** Stimmung im Gesicht (Brauen, Augen, Mund); das Blinzeln und Reden läuft darüber weiter. */
  setMood(mood: Mood): void;
  /** Hebt Gesicht und Hände im Dunkeln an, damit man sie lesen kann: 0 = aus (Tag), 1 = voll (Nacht). */
  setNightLift(amount: number): void;
  /** Nur Figuren aus dem Code: Kampf (Fall, Treffer, Gesicht). */
  readonly fight?: FightControl;
  dispose(): void;
}
