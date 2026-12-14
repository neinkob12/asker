// Wo am Chlodwigplatz was los ist: Plätze für das Wegnetz, Haltestelle, Ampeln, Taubenplätze und die Orte der Szenen.
// Daten-Koordinaten (x Osten, y Norden). Orte an Läden hängen an der Art des Ladens (nächster Laden zu einem Hinweis);
// freie Orte werden beim Start auf eine freie Stelle in der Nähe gerückt.

import type { MoodId } from '../world/atmosphere';
import type { LaneOptions } from './lanes';
import type { SceneKind } from './scenes';

export interface ScenePlan {
  kind: SceneKind;
  key: string;
  when: readonly MoodId[];
  size?: number;
  /** An einem Laden dieser Art (nächster zum Hinweis), sonst an einem freien Ort beim Hinweis. */
  shop?: string;
  /** Hinweis auf den Ort. */
  near: readonly [number, number];
  /** Blickrichtung, wenn nicht an einem Laden (Daten). */
  facing?: readonly [number, number];
  /** Wie weit vor der Ladenfront (Meter). */
  out?: number;
  /** Haltestelle: Index der Gleislinie. */
  line?: number;
}

export interface LifePlaces {
  /** Plätze mit Raster im Wegnetz. */
  plazas: readonly { x: number; y: number; r: number }[];
  /** Haltestelle der Stadtbahn (der Zug hält mit seiner Mitte hier). */
  stop: readonly [number, number];
  /** Ampeln an Kreuzungen in diesem Umkreis. */
  lights: NonNullable<LaneOptions['lights']>;
  /** Wo Tauben sitzen (Plätze, zwischen denen sie hin und her fliegen), Größe der Schwärme. */
  pigeons: readonly (readonly [number, number])[];
  flocks: readonly number[];
  scenes: readonly ScenePlan[];
  /** Runde Hindernisse für Passanten (Brunnen): Dort steht niemand, und kein Weg führt hindurch. */
  obstacles?: readonly { x: number; y: number; r: number }[];
}

const ALL: readonly MoodId[] = ['day', 'dusk', 'night'];
const DAYTIME: readonly MoodId[] = ['day', 'dusk'];
const EVENING: readonly MoodId[] = ['dusk', 'night'];

export const CHLODWIGPLATZ_LIFE: LifePlaces = {
  // Der Brunnen (world/data/chlodwigplatz-plaza.ts): Mitte aus dem Plan, Radius des Beckens 2,95 m plus Rand.
  obstacles: [{ x: -11.05, y: -22.84, r: 3.5 }],
  plazas: [
    { x: -8, y: -38, r: 30 },
    { x: -6, y: -8, r: 12 },
  ],
  stop: [62, -73],
  lights: { x: 4, y: -92, r: 150, count: 7, spacing: 14, avoid: { x: 4, y: -93, r: 23 } },
  pigeons: [
    [-6, -30],
    [2, -46],
    [-17, -48],
    [-3, -14],
    [-12, -62],
    [6, -36],
  ],
  flocks: [9, 7, 6],
  scenes: [
    { kind: 'queue', key: 'buedchen-tag', when: DAYTIME, size: 3, shop: 'buedchen', near: [15, -26], out: 1.0 },
    { kind: 'queue', key: 'buedchen-nacht', when: ['night'], size: 4, shop: 'buedchen', near: [15, -26], out: 1.0 },
    { kind: 'smokers', key: 'kneipe', when: EVENING, size: 3, shop: 'kneipe', near: [-5, -60], out: 1.7 },
    { kind: 'smokers', key: 'kneipe-tag', when: ['day'], size: 2, shop: 'kneipe', near: [-5, -60], out: 1.5 },
    { kind: 'chat', key: 'platz-runde', when: DAYTIME, size: 3, near: [3, -50], facing: [1, 0] },
    { kind: 'chat', key: 'platz-nacht', when: ['night'], size: 3, near: [5, -62], facing: [1, 0] },
    { kind: 'musician', key: 'musiker', when: DAYTIME, near: [-15, -33], facing: [0.45, -0.9] },
    { kind: 'phoner', key: 'telefon', when: ALL, near: [-22, -58], facing: [0, 1] },
    { kind: 'argument', key: 'streit', when: EVENING, shop: 'spielhalle', near: [-5, -60], out: 2.2 },
    { kind: 'youths', key: 'ecke', when: EVENING, size: 4, near: [-24, -20], facing: [0.3, -1] },
    { kind: 'window', key: 'schaufenster', when: ['day'], shop: 'backstube', near: [10, -45], out: 0.9 },
    { kind: 'queue', key: 'grill', when: EVENING, size: 2, shop: 'grill', near: [0, -60], out: 1.0 },
    { kind: 'stop', key: 'bahnsteig-0', when: ALL, size: 3, near: [0, 0], line: 0 },
    { kind: 'stop', key: 'bahnsteig-1', when: ALL, size: 3, near: [0, 0], line: 1 },
  ],
};
