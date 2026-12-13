// Mimik der weichen Figur, reine Rechnung ohne Browser: Die Stimmung mischt die Morph-Ziele des Gesichts (Mundwinkel,
// Lippen, Brauen) und stellt Lider und Kiefer; darüber laufen Blinzeln, kleine Blicksprünge der Augen (Sakkaden) und die
// Mundbewegung beim Reden. Wechselt die Stimmung, gleitet das Gesicht in einer knappen halben Sekunde hinüber.
// Der Look gibt jedem Gesicht seine Ruhe-Miene (schwere Lider, Grinsen, harter Mund).

import type { Look } from '../../../core';
import type { Mood } from '../paintFace';
import { MORPHS, type MorphId } from './head';

export type MorphWeights = Record<MorphId, number>;

/** Was die Figur pro Bild ins Gesicht schreibt. */
export interface FacePose {
  morphs: MorphWeights;
  /** Kiefer offen (Bogenmaß, positiv = Mund auf). */
  jaw: number;
  /** Oberlid zu (Bogenmaß, 0 = offen, etwa 0,72 = geschlossen, negativ = weit aufgerissen). */
  lidUpper: number;
  /** Unterlid hoch (Bogenmaß, positiv = nach oben). */
  lidLower: number;
  /** Blick der Augen gegenüber dem Kopf (Bogenmaß; Yaw positiv = zur linken Seite der Figur, Pitch positiv = nach unten). */
  eyeYaw: number;
  eyePitch: number;
}

interface MoodShape {
  morphs: Partial<MorphWeights>;
  jaw?: number;
  lidUpper?: number;
  lidLower?: number;
  /** Blick nach unten (traurig) oder Unruhe der Augen (ängstlich: häufigere, größere Sakkaden). */
  gazeDown?: number;
  restless?: number;
}

/** Wie jede Stimmung aussieht. Werte bewusst deutlich: Man soll sie auf fünf Meter lesen. */
export const MOOD_SHAPES: Record<Mood, MoodShape> = {
  neutral: { morphs: {} },
  happy: {
    morphs: { smileL: 0.9, smileR: 0.9, browOuterUp: 0.2, browInnerUp: 0.15 },
    jaw: 0.05,
    lidLower: 0.12,
    lidUpper: 0.05,
  },
  angry: {
    morphs: { browDown: 1, press: 0.65, frown: 0.3 },
    lidUpper: 0.2,
    lidLower: 0.18,
  },
  scared: {
    morphs: { browInnerUp: 1, browOuterUp: 0.7, frown: 0.4 },
    jaw: 0.12,
    lidUpper: -0.22,
    lidLower: -0.04,
    restless: 1,
  },
  sad: {
    morphs: { browInnerUp: 0.9, frown: 0.8, press: 0.15 },
    lidUpper: 0.28,
    gazeDown: 0.18,
  },
};

/** Ruhe-Miene aus dem Look (kommt zur Stimmung dazu). */
export function lookFace(look: Look): MoodShape {
  const morphs: Partial<MorphWeights> = {};
  let lidUpper = 0;
  let lidLower = 0;
  if (look.eyes === 'heavy') lidUpper += 0.18;
  if (look.eyes === 'narrow') {
    lidUpper += 0.12;
    lidLower += 0.12;
  }
  if (look.mouth === 'grin') {
    morphs.smileL = 0.35;
    morphs.smileR = 0.35;
  }
  if (look.mouth === 'smirk') morphs.smileL = 0.5;
  if (look.mouth === 'hard') {
    morphs.press = 0.4;
    morphs.browDown = 0.15;
  }
  if (look.mouth === 'tired') {
    morphs.frown = 0.25;
    lidUpper += 0.14;
  }
  if (look.brows === 'hard') morphs.browDown = (morphs.browDown ?? 0) + 0.18;
  return { morphs, lidUpper, lidLower };
}

const zero = (): MorphWeights => Object.fromEntries(MORPHS.map((id) => [id, 0])) as MorphWeights;

/** Zielwerte aus Ruhe-Miene und Stimmung (gekappt auf 0 bis 1). */
export function moodTarget(
  look: Look,
  mood: Mood,
): { morphs: MorphWeights; jaw: number; lidUpper: number; lidLower: number; gazeDown: number; restless: number } {
  const base = lookFace(look);
  const shape = MOOD_SHAPES[mood];
  const morphs = zero();
  for (const id of MORPHS) {
    // Eine starke Stimmung übertönt die Ruhe-Miene (wer wütend ist, grinst nicht mehr).
    const fromMood = shape.morphs[id] ?? 0;
    const fromLook = (base.morphs[id] ?? 0) * (mood === 'neutral' ? 1 : 0.35);
    morphs[id] = Math.min(1, fromMood + fromLook);
  }
  return {
    morphs,
    jaw: shape.jaw ?? 0,
    lidUpper: (base.lidUpper ?? 0) * (mood === 'scared' ? 0 : 1) + (shape.lidUpper ?? 0),
    lidLower: (base.lidLower ?? 0) + (shape.lidLower ?? 0),
    gazeDown: shape.gazeDown ?? 0,
    restless: shape.restless ?? 0,
  };
}

/** Lidschlag: Wie weit das Oberlid zu ist (0 bis 1) zur Zeit t seit Beginn; schnell zu, langsamer auf. */
export function blinkCurve(t: number): number {
  const close = 0.06;
  const open = 0.14;
  if (t < 0) return 0;
  if (t < close) return t / close;
  if (t < close + open) return 1 - (t - close) / open;
  return 0;
}
export const BLINK_LENGTH = 0.2;
/** Oberlid geschlossen (Bogenmaß). */
export const LID_CLOSED = 0.74;

export interface ExpressionInput {
  /** Wie sehr die Figur redet (0 bis 1). */
  talking: number;
  /** Blickziel gegenüber dem Kopf und wie stark es gilt (0 = keins). */
  gazeYaw: number;
  gazePitch: number;
  gazeWeight: number;
}

export interface Expression {
  setMood(mood: Mood): void;
  readonly mood: Mood;
  update(dt: number, input: ExpressionInput): FacePose;
}

export function createExpression(look: Look, rng: () => number): Expression {
  let mood: Mood = 'neutral';
  let target = moodTarget(look, mood);
  const current = moodTarget(look, mood);
  let blinkAt = 0.5 + rng() * 3;
  let blinkT = -1;
  let saccadeIn = 0.3 + rng();
  let sYaw = 0;
  let sPitch = 0;
  let eyeYaw = 0;
  let eyePitch = 0;
  let speech = rng() * 10;
  const pose: FacePose = { morphs: zero(), jaw: 0, lidUpper: 0, lidLower: 0, eyeYaw: 0, eyePitch: 0 };
  return {
    get mood() {
      return mood;
    },
    setMood(next) {
      mood = next;
      target = moodTarget(look, next);
    },
    update(dt, input) {
      dt = Math.min(dt, 0.1);
      const k = 1 - Math.exp(-dt * 7);
      for (const id of MORPHS) current.morphs[id] += (target.morphs[id] - current.morphs[id]) * k;
      current.jaw += (target.jaw - current.jaw) * k;
      current.lidUpper += (target.lidUpper - current.lidUpper) * k;
      current.lidLower += (target.lidLower - current.lidLower) * k;
      current.gazeDown += (target.gazeDown - current.gazeDown) * k;
      current.restless += (target.restless - current.restless) * k;

      // Blinzeln: alle 2 bis 6 Sekunden, ängstlich öfter, manchmal doppelt.
      blinkAt -= dt;
      if (blinkAt <= 0) {
        blinkT = 0;
        const gap = (2 + rng() * 4) / (1 + current.restless);
        blinkAt = rng() < 0.15 ? 0.3 : gap;
      }
      let blink = 0;
      if (blinkT >= 0) {
        blinkT += dt;
        blink = blinkCurve(blinkT);
        if (blinkT > BLINK_LENGTH) blinkT = -1;
      }

      // Sakkaden: kleine Sprünge des Blicks; mit Ziel kleiner, ängstlich größer und häufiger.
      saccadeIn -= dt;
      if (saccadeIn <= 0) {
        const range = (1 - 0.6 * input.gazeWeight) * (1 + current.restless);
        sYaw = (rng() - 0.5) * 0.3 * range;
        sPitch = (rng() - 0.5) * 0.12 * range;
        saccadeIn = (0.4 + rng() * 1.8) / (1 + current.restless);
      }
      const goalYaw = input.gazeYaw * input.gazeWeight + sYaw;
      const goalPitch = input.gazePitch * input.gazeWeight + sPitch + current.gazeDown;
      // Augen springen schnell (Sakkade), nicht weich wie der Kopf.
      const fast = 1 - Math.exp(-dt * 30);
      eyeYaw += (Math.max(-0.45, Math.min(0.45, goalYaw)) - eyeYaw) * fast;
      eyePitch += (Math.max(-0.3, Math.min(0.35, goalPitch)) - eyePitch) * fast;

      // Reden: Silben öffnen den Kiefer, dazwischen spitzt oder breitet sich der Mund.
      let talkJaw = 0;
      let pucker = 0;
      if (input.talking > 0.05) {
        speech += dt;
        const syllable = Math.max(0, Math.sin(speech * 11.3) * 0.8 + Math.sin(speech * 4.7 + 1.3) * 0.55);
        const pause = Math.sin(speech * 1.1 + 0.4) < -0.7 ? 0.15 : 1;
        talkJaw = 0.2 * syllable * pause * input.talking;
        pucker = Math.max(0, Math.sin(speech * 3.3 + 2)) * 0.45 * input.talking * pause;
      }

      for (const id of MORPHS) pose.morphs[id] = current.morphs[id];
      pose.morphs.pucker = Math.min(1, pose.morphs.pucker + pucker);
      pose.morphs.press = Math.max(0, pose.morphs.press - talkJaw * 3);
      pose.jaw = current.jaw + talkJaw;
      // Das Oberlid folgt dem Blick nach unten ein Stück mit.
      const open = current.lidUpper + Math.max(0, eyePitch) * 0.45;
      pose.lidUpper = open + (LID_CLOSED - open) * blink;
      pose.lidLower = current.lidLower + 0.06 * blink - Math.max(0, -eyePitch) * 0.2;
      pose.eyeYaw = eyeYaw;
      pose.eyePitch = eyePitch;
      return pose;
    },
  };
}
