// Gemeinsame Bausteine der Bemalung einer Figur: die benannten Körperteile, der Malkontext und kleine Helfer. Gesicht
// (paintFace.ts), Kleidung und Zubehör (details.ts) und das Übrige (paint.ts) greifen darauf zurück.

import type { Look } from '../../core';
import { type Color, mix, shade } from '../textures/pixels';
import type { DetailPlan } from './details';
import type { Box, Faces, Parts } from './parts';
import type { Shape } from './rig';
import type { Patch } from './sheet';

/** Die benannten Körperteile (links gemalt, rechts gespiegelt aufgelegt). */
export interface Body {
  head: Box;
  neck: Box;
  nose: Box;
  /** Linkes und rechtes Ohr; null, wenn Haare oder Kapuze sie verdecken. */
  ear: Box | null;
  earRight: Box | null;
  torso: Box;
  /** Wölbung vorn am unteren Rumpf (null bei flachem Bauch). */
  belly: Box | null;
  pelvis: Box;
  upperArm: Box;
  foreArm: Box;
  /** Handfläche, dazu Fingerblock und Daumen. */
  hand: Box;
  fingers: Box;
  thumb: Box;
  thigh: Box;
  shin: Box;
  shoe: Box;
}

export interface PaintContext {
  look: Look;
  rng: () => number;
  /** Eigener fester Zufall für Zubehör und Einzelheiten (verschiebt den Würfelfluss der Farben nicht). */
  detail: () => number;
  parts: Parts;
  body: Body;
  shape: Shape;
  /** Was die Figur zusätzlich trägt (Zubehör, Uhr), fest aus dem Schlüssel gewürfelt. */
  plan: DetailPlan;
  skin: Color;
  hair: Color;
  /** Farbe des Oberteils (und der Mütze). */
  top: Color;
  pants: Color;
  shoe: { upper: Color; sole: Color };
}

export const WHITE = 0xe9e6de;
export const GOLD = 0xdab245;
export const DARK = 0x1a1a1e;

/**
 * Sehr dunkle Farben werden ein Stück heller: Echtes Schwarz ist im beleuchteten Bild ein Loch, Falten, Nähte und
 * Steppung gehen darin verloren. Ab einer Helligkeit von 0,2 bleibt eine Farbe, wie sie ist.
 */
export function liftDark(color: Color, toward: Color = 0x40444f): Color {
  const luma = (0.299 * ((color >> 16) & 255) + 0.587 * ((color >> 8) & 255) + 0.114 * (color & 255)) / 255;
  const t = Math.min(1, Math.max(0, (0.2 - luma) / 0.2)) * 0.85;
  return t === 0 ? color : mix(color, toward, t);
}

/**
 * Hell oder dunkel nachziehen: unter 1 dunkler wie `shade`, darüber ein Stück Richtung Weiß. Das trägt auch bei dunklen
 * Farben, wo Multiplizieren (heller = mal 1,2) nichts mehr zeigt.
 */
export function edge(color: Color, factor: number): Color {
  return factor <= 1 ? shade(color, factor) : mix(color, 0xffffff, Math.min(1, (factor - 1) * 0.55));
}

export const faceList = (faces: Faces): Patch[] => [faces.front, faces.back, faces.px, faces.nx, faces.top];
export const sideList = (faces: Faces): Array<[Patch, boolean]> => [
  [faces.px, true],
  [faces.nx, false],
];

/** Alle fünf sichtbaren Seiten eines Quaders in einer Farbe, mit etwas Körnung. */
export function fill(box: Box, color: Color, rng: () => number, grain = 0.05): void {
  for (const patch of faceList(box.faces)) {
    patch.fill(color);
    patch.grain(rng, grain);
  }
}

/** Erste Spalte des vorderen Teils einer Seitenfläche mit `cols` Spalten (links im Bild bei +X, rechts bei −X). */
export function frontCols(patch: Patch, isLeft: boolean, cols: number): number {
  return isLeft ? 0 : patch.w - cols;
}

/** Erste Spalte des hinteren Teils. */
export function backCols(patch: Patch, isLeft: boolean, cols: number): number {
  return isLeft ? patch.w - cols : 0;
}

/** Verdecken lange Haare oder die Kapuze die Ohren? Dann bekommt die Figur keine (sie wären im Haar versteckt). */
export function earsCovered(look: Look): boolean {
  return look.hair === 'long' || look.hat === 'hood' || look.hat === 'balaclava';
}

/** Würfelt einen Wert aus einer Liste nach Gewichten (aus einem festen Zufall). */
export function pickWeighted<T>(next: () => number, entries: ReadonlyArray<readonly [T, number]>): T {
  const total = entries.reduce((sum, [, weight]) => sum + Math.max(0, weight), 0);
  let roll = next() * total;
  for (const [value, weight] of entries) {
    roll -= Math.max(0, weight);
    if (roll < 0) return value;
  }
  return entries[entries.length - 1][0];
}
