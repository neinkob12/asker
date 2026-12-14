// Stürze als Daten: je Fallart eine Folge von Schlüsselhaltungen in Phasen (Treffer → Gleichgewicht verloren → Beine geben
// nach → Abfangen und Aufprall → Ausliegen). Die Zeiten sind „wie von der Schwerkraft“ gesetzt: Segmente mit `ease: 'in'`
// beschleunigen, der Aufprall bremst hart. Dazu je Fallart der Zeitpunkt, ab dem die Füße den Boden verlassen (`lift`), der
// Aufprall (`contact`) mit Stößen für die Federn (Kopf schnappt, Arme klatschen) und der Beginn der Ruhe (`rest`).
// Kleine Unterschiede je Person kommen aus `FallVariant` (fest aus einem Schlüssel). Reine Daten, getestet in fall.test.ts.

import type { Key, Keys } from './clips';
import type { FallKind, V3 } from './ragdoll';

export type SpringBone =
  | 'head'
  | 'spine'
  | 'armL'
  | 'armR'
  | 'elbowL'
  | 'elbowR'
  | 'kneeL'
  | 'kneeR'
  | 'footL'
  | 'footR';

export interface FallDef {
  keys: Key[];
  /** Ab dieser Zeit stehen die Füße nicht mehr auf dem Boden (die Hüfte wandert nicht mehr nach den Füßen). */
  lift: number;
  /** Zeit des Hauptaufpralls: Stöße für die Federn. */
  contact: number;
  /** Stöße (Drehgeschwindigkeit rad/s, im Raum des Elternknochens) bei Aufprall, mit Kraft 1. */
  kicks: Partial<Record<SpringBone, V3>>;
  /** Ab hier liegt der Körper (Dauer des Falls). */
  rest: number;
}

/** Zufallswerte von −1 bis 1 einer Person, damit nicht alle gleich fallen. */
export interface FallVariant {
  r: readonly number[];
}

export const variantFrom = (rng: () => number): FallVariant => ({ r: Array.from({ length: 10 }, () => rng() * 2 - 1) });

const LIE_BACK: V3 = [-Math.PI / 2 + 0.02, 0, 0];
const LIE_FRONT: V3 = [Math.PI / 2 - 0.02, 0, 0];
const LIE_SIDE: V3 = [0, 0, Math.PI / 2 - 0.02];

const key = (t: number, keys: Keys, extra: Partial<Key> = {}): Key => ({ t, keys, ...extra });

/** Rückwärts: Treffer von vorn, ein Stolpern, Gesäß zuerst, dann Rücken und Kopf; die Hände fangen hinter dem Körper ab. */
function back(v: FallVariant, ko: boolean): FallDef {
  const [a, b, c, d] = v.r;
  const side = a >= 0 ? 1 : -1;
  // Beim Ausliegen: ein Bein angewinkelt, die Arme locker.
  const legUp = 0.15 + 0.2 * Math.abs(b);
  const catchArm = ko ? 0 : 1;
  return {
    lift: 0.52,
    contact: 1.05,
    rest: 1.3,
    kicks: { head: [-2.6, 0, 0.8 * side], armL: [1.8, 0, 0.8], armR: [1.4, 0, -0.8], spine: [-0.8, 0, 0] },
    keys: [
      key(
        0.1,
        {
          hips: [-0.04, 0, 0],
          spine: [-0.16, 0, 0],
          head: [-0.3, 0, 0],
          armL: [-0.5, 0, 0.5],
          armR: [-0.4, 0, -0.5],
          elbowL: [-0.5, 0, 0],
          elbowR: [-0.5, 0, 0],
          kneeL: [0.12, 0, 0],
          kneeR: [0.1, 0, 0],
          legL: [-0.1, 0, 0],
          legR: [-0.08, 0, 0],
        },
        { ease: 'out', plant: true },
      ),
      // Die Beine geben nach: Hocke, der Rumpf lehnt zurück, die Arme rudern.
      key(
        0.32,
        {
          hips: [-0.12, 0, 0],
          spine: [-0.1, 0, 0],
          head: [-0.12, 0, 0],
          armL: [-1.15, 0, 1.25],
          elbowL: [-0.35, 0, 0],
          armR: [-0.9, 0, -1.3],
          elbowR: [-0.4, 0, 0],
          legL: [-0.5, 0, 0.08],
          kneeL: [0.85, 0, 0],
          legR: [-0.4, 0, -0.08],
          kneeR: [0.75, 0, 0],
        },
        { plant: true },
      ),
      key(
        0.52,
        {
          hips: [-0.4, 0, 0],
          spine: [-0.15, 0, 0],
          head: [-0.05, 0, 0],
          armL: [-0.6, 0, 1.2],
          elbowL: [-0.4, 0, 0],
          armR: [-0.5, 0, -1.25],
          elbowR: [-0.4, 0, 0],
          legL: [-0.95, 0, 0.1],
          kneeL: [1.35, 0, 0],
          legR: [-0.85, 0, -0.1],
          kneeR: [1.25, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        0.7,
        {
          hips: [-0.85, 0, 0],
          spine: [-0.32, 0, 0],
          head: [0.1, 0, 0],
          armL: [0.35 * catchArm, 0, 0.75],
          elbowL: [-0.15, 0, 0],
          armR: [0.5 * catchArm, 0, -0.7],
          elbowR: [-0.2, 0, 0],
          legL: [-1.25, 0, 0.15],
          kneeL: [0.95, 0, 0],
          legR: [-1.1, 0, -0.12],
          kneeR: [1.0, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        0.9,
        {
          hips: [-1.4, 0, 0],
          spine: [-0.12, 0, 0],
          head: [0.42, 0, 0],
          armL: [0.15, 0, 0.95],
          elbowL: [-0.05, 0, 0],
          armR: [0.25, 0, -0.9],
          elbowR: [-0.05, 0, 0],
          legL: [-0.8, 0, 0.2],
          kneeL: [0.6, 0, 0],
          legR: [-0.6, 0, -0.15],
          kneeR: [0.7, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.05,
        {
          hips: LIE_BACK,
          spine: [0.02, 0, 0],
          head: [0.38, 0, 0],
          armL: [-0.1, 0, 0.85],
          armR: [-0.05, 0, -0.8],
          legL: [-0.3, 0, 0.2],
          kneeL: [0.35, 0, 0],
          legR: [-0.2, 0, -0.15],
          kneeR: [0.4, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.3,
        {
          hips: LIE_BACK,
          spine: [0.02, 0, 0],
          head: [0.08, 0.35 * side, 0],
          armL: [-0.05, 0, 0.65 + 0.2 * c],
          armR: [-0.05, 0, -0.7 - 0.2 * d],
          legL: [-0.06, 0, 0.2],
          kneeL: [0.1 + legUp * (side > 0 ? 1 : 0), 0, 0],
          legR: [-0.02, 0, -0.18],
          kneeR: [0.1 + legUp * (side > 0 ? 0 : 1), 0, 0],
        },
        { ease: 'settle' },
      ),
    ],
  };
}

/** Seitlich: über Hüfte und Schulter, der untere Arm stützt kurz, der obere schwingt über. */
function side(v: FallVariant, ko: boolean): FallDef {
  const [a, b, c] = v.r;
  const catchArm = ko ? 0 : 1;
  return {
    lift: 0.45,
    contact: 1.0,
    rest: 1.3,
    kicks: { head: [-0.5, 0, -2.2], armL: [0.6, 0, -1.2], armR: [0.6, 0, 1.0], spine: [0, 0, -0.9] },
    keys: [
      key(
        0.1,
        {
          hips: [0, 0, 0.08],
          spine: [0.05, 0, 0.2],
          head: [0, 0, 0.3],
          armL: [-0.4, 0, 0.7],
          armR: [-0.3, 0, -0.8],
          elbowL: [-0.4, 0, 0],
          elbowR: [-0.4, 0, 0],
          kneeL: [0.1, 0, 0],
          kneeR: [0.1, 0, 0],
        },
        { ease: 'out', plant: true },
      ),
      // Ausfallschritt zur Seite, die Knie federn, der Oberkörper neigt sich.
      key(
        0.3,
        {
          hips: [-0.05, 0, 0.22],
          spine: [0.1, 0, 0.2],
          head: [0, 0, 0.15],
          armL: [-0.5, 0, 0.9],
          elbowL: [-0.5, 0, 0],
          armR: [-0.4, 0, -1.0],
          elbowR: [-0.4, 0, 0],
          legL: [-0.45, 0, 0.45],
          kneeL: [0.95, 0, 0],
          legR: [-0.3, 0, -0.1],
          kneeR: [0.85, 0, 0],
        },
        { plant: true },
      ),
      key(
        0.52,
        {
          hips: [-0.1, 0, 0.6],
          spine: [0.15, 0, 0.3],
          head: [0, 0, 0.2],
          armL: [-0.3 * catchArm, 0, 0.45],
          elbowL: [-0.3, 0, 0],
          armR: [-0.7, 0, -1.1],
          elbowR: [-0.4, 0, 0],
          legL: [-0.8, 0, 0.3],
          kneeL: [1.3, 0, 0],
          legR: [-0.5, 0, -0.1],
          kneeR: [1.15, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        0.74,
        {
          hips: [0, 0, 1.15],
          spine: [0.1, 0, 0.15],
          head: [0, 0, 0.2],
          armL: [-0.1 * catchArm, 0, 0.5],
          elbowL: [-0.5, 0, 0],
          armR: [-0.9, 0, -0.9],
          elbowR: [-0.5, 0, 0],
          legL: [-0.7, 0, 0.3],
          kneeL: [1.1, 0, 0],
          legR: [-0.4, 0, -0.1],
          kneeR: [0.9, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.0,
        {
          hips: LIE_SIDE,
          spine: [0.15, 0, 0],
          head: [0.06, 0, 0],
          armL: [-0.7, 0, -0.5],
          elbowL: [-0.9, 0, 0],
          armR: [-1.4, 0, 0],
          elbowR: [-0.5, 0, 0],
          legL: [-0.7, 0, -0.18],
          kneeL: [0.8, 0, 0],
          legR: [-0.2, 0, -0.06],
          kneeR: [0.5, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.3,
        {
          hips: LIE_SIDE,
          spine: [0.15 + 0.1 * a, 0, 0],
          head: [0.1, 0, 0.1],
          armL: [-0.75, 0, -0.55],
          elbowL: [-0.9, 0, 0],
          armR: [-1.5 - 0.2 * b, 0, 0],
          elbowR: [-0.6, 0, 0],
          legL: [-0.5 - 0.2 * c, 0, -0.22],
          kneeL: [0.6, 0, 0],
          legR: [-0.2, 0, -0.05],
          kneeR: [0.4, 0, 0],
        },
        { ease: 'settle' },
      ),
    ],
  };
}

/** Nach vorn: die Hände fangen ab, die Ellbogen geben nach, Brust und Gesicht zur Seite. */
function forward(v: FallVariant, ko: boolean): FallDef {
  const [a, b, c] = v.r;
  const catchArm = ko ? 0.3 : 1;
  const turnHead = a >= 0 ? 0.7 : -0.7;
  return {
    lift: 0.42,
    contact: 1.05,
    rest: 1.35,
    kicks: { head: [1.8, 0.6, 0], armL: [-1.2, 0, 0.8], armR: [-1.2, 0, -0.8], spine: [0.6, 0, 0] },
    keys: [
      key(
        0.1,
        {
          hips: [0.08, 0, 0],
          spine: [0.2, 0, 0],
          head: [0.3, 0, 0],
          armL: [-0.7, 0, 0.5],
          armR: [-0.7, 0, -0.5],
          elbowL: [-0.5, 0, 0],
          elbowR: [-0.5, 0, 0],
          kneeL: [0.12, 0, 0],
          kneeR: [0.1, 0, 0],
        },
        { ease: 'out', plant: true },
      ),
      // Stolpern: Oberkörper voraus, die Beine hinken hinterher, die Arme greifen nach vorn.
      key(
        0.32,
        {
          hips: [0.28, 0, 0],
          spine: [0.4, 0, 0],
          head: [0.0, 0, 0],
          armL: [-1.4 * catchArm, 0, 0.4],
          elbowL: [-0.4, 0, 0],
          armR: [-1.4 * catchArm, 0, -0.4],
          elbowR: [-0.4, 0, 0],
          legL: [-0.55, 0, 0.1],
          kneeL: [0.8, 0, 0],
          legR: [0.1, 0, -0.1],
          kneeR: [0.6, 0, 0],
        },
        { plant: true },
      ),
      key(
        0.52,
        {
          hips: [0.55, 0, 0],
          spine: [0.3, 0, 0],
          head: [-0.35, 0, 0],
          armL: [-1.85 * catchArm, 0, 0.25],
          elbowL: [-0.2, 0, 0],
          armR: [-1.8 * catchArm, 0, -0.25],
          elbowR: [-0.2, 0, 0],
          legL: [-0.6, 0, 0.1],
          kneeL: [1.2, 0, 0],
          legR: [0.35, 0, -0.1],
          kneeR: [1.1, 0, 0],
          footL: [0.4, 0, 0],
          footR: [0.9, 0, 0],
        },
        { ease: 'in' },
      ),
      // Die Hände landen, die Ellbogen geben nach, die Knie berühren den Boden.
      key(
        0.74,
        {
          hips: [1.0, 0, 0],
          spine: [0.05, 0, 0],
          head: [-0.45, 0, 0],
          armL: [-1.7 * catchArm, 0, 0.35],
          elbowL: [-1.0, 0, 0],
          armR: [-1.7 * catchArm, 0, -0.35],
          elbowR: [-1.0, 0, 0],
          legL: [0.0, 0, 0.1],
          kneeL: [0.9, 0, 0],
          legR: [0.2, 0, -0.1],
          kneeR: [0.7, 0, 0],
          footL: [0.9, 0, 0],
          footR: [0.9, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.05,
        {
          hips: LIE_FRONT,
          spine: [-0.03, 0, 0],
          head: [-0.3, turnHead, 0],
          armL: [-2.2, 0, 0.5],
          elbowL: [-1.4, 0, 0],
          armR: [-1.9, 0, -0.6],
          elbowR: [-1.2, 0, 0],
          legL: [0.0, 0, 0.12],
          kneeL: [0.2, 0, 0],
          legR: [-0.04, 0, -0.1],
          kneeR: [0.15, 0, 0],
          footL: [1.0, 0, 0],
          footR: [1.0, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.35,
        {
          hips: LIE_FRONT,
          spine: [-0.03, 0, 0],
          head: [0.1, turnHead, 0],
          armL: [-0.4 - 0.2 * b, 0, 1.4],
          elbowL: [-0.55, 0, 0],
          armR: [-0.5 - 0.3 * c, 0, -1.3],
          elbowR: [-0.5, 0, 0],
          legL: [-0.03, 0, 0.16],
          kneeL: [0.03, 0, 0],
          legR: [-0.02, 0, -0.14],
          kneeR: [0.05, 0, 0],
          footL: [1.1, 0, 0],
          footR: [1.0, 0, 0],
        },
        { ease: 'settle' },
      ),
    ],
  };
}

/** Auf die Knie: die Beine geben nach, der Oberkörper hängt, dann kippt er nach vorn auf die Hände und die Brust. */
function knees(v: FallVariant, ko: boolean): FallDef {
  const f = forward(v, ko);
  const [a] = v.r;
  return {
    lift: 0.55,
    contact: 1.15,
    rest: 1.5,
    kicks: f.kicks,
    keys: [
      key(
        0.12,
        {
          hips: [0.05, 0, 0],
          spine: [0.2, 0, 0],
          head: [0.25, 0, 0],
          armL: [-0.45, 0, 0.45],
          armR: [-0.45, 0, -0.45],
          elbowL: [-0.6, 0, 0],
          elbowR: [-0.6, 0, 0],
          kneeL: [0.25, 0, 0],
          kneeR: [0.25, 0, 0],
          legL: [-0.15, 0, 0.05],
          legR: [-0.15, 0, -0.05],
        },
        { ease: 'out', plant: true },
      ),
      key(
        0.36,
        {
          hips: [0.12, 0, 0],
          spine: [0.35, 0, 0],
          head: [0.2, 0, 0],
          armL: [-0.45, 0, 0.35],
          elbowL: [-0.7, 0, 0],
          armR: [-0.45, 0, -0.35],
          elbowR: [-0.7, 0, 0],
          legL: [-1.0, 0, 0.1],
          kneeL: [1.35, 0, 0],
          legR: [-0.9, 0, -0.1],
          kneeR: [1.25, 0, 0],
        },
        { ease: 'in', plant: true },
      ),
      key(
        0.6,
        {
          hips: [0.05, 0, 0],
          spine: [0.55, 0, 0],
          head: [0.3, 0, 0],
          armL: [-0.55, 0, 0.2],
          elbowL: [-0.5, 0, 0],
          armR: [-0.55, 0, -0.2],
          elbowR: [-0.5, 0, 0],
          legL: [-0.12, 0, 0.1],
          kneeL: [1.5, 0, 0],
          legR: [-0.12, 0, -0.1],
          kneeR: [1.5, 0, 0],
          footL: [0.7, 0, 0],
          footR: [0.7, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        0.82,
        {
          hips: [0.55, 0, 0],
          spine: [0.3, 0, 0],
          head: [-0.1, 0, 0],
          armL: [-1.7, 0, 0.3],
          elbowL: [-0.4, 0, 0],
          armR: [-1.6, 0, -0.3],
          elbowR: [-0.4, 0, 0],
          legL: [0.05, 0, 0.1],
          kneeL: [1.2, 0, 0],
          legR: [0.05, 0, -0.1],
          kneeR: [1.2, 0, 0],
          footL: [0.9, 0, 0],
          footR: [0.9, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.15,
        {
          hips: LIE_FRONT,
          spine: [-0.05, 0, 0],
          head: [-0.25, a >= 0 ? 0.7 : -0.7, 0],
          armL: [-2.0, 0, 0.5],
          elbowL: [-1.3, 0, 0],
          armR: [-1.8, 0, -0.6],
          elbowR: [-1.2, 0, 0],
          legL: [-0.02, 0, 0.12],
          kneeL: [0.1, 0, 0],
          legR: [-0.04, 0, -0.1],
          kneeR: [0.1, 0, 0],
          footL: [1.1, 0, 0],
          footR: [1.0, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.5,
        {
          hips: LIE_FRONT,
          spine: [-0.05, 0, 0],
          head: [-0.2, a >= 0 ? 0.75 : -0.75, 0],
          armL: [-0.1, 0, 1.0],
          elbowL: [-0.4, 0, 0],
          armR: [-0.3, 0, -0.95],
          elbowR: [-0.3, 0, 0],
          legL: [-0.03, 0, 0.14],
          kneeL: [0.06, 0, 0],
          legR: [-0.03, 0, -0.12],
          kneeR: [0.06, 0, 0],
          footL: [1.1, 0, 0],
          footR: [1.0, 0, 0],
        },
        { ease: 'settle' },
      ),
    ],
  };
}

/** Bewusstlos: Die Knie knicken ein, der Körper sackt zusammen und kippt schlaff nach hinten oder zur Seite. */
function limp(v: FallVariant): FallDef {
  const [a, b] = v.r;
  const roll = a >= 0 ? 0.25 : -0.25;
  return {
    lift: 0.5,
    contact: 1.05,
    rest: 1.4,
    kicks: { head: [-1.4, 0.6, 0.6], armL: [0.8, 0, 0.8], armR: [0.8, 0, -0.8], spine: [-0.5, 0, 0] },
    keys: [
      key(
        0.12,
        {
          hips: [-0.05, 0, 0],
          spine: [-0.1, 0, 0],
          head: [-0.35, 0, 0],
          armL: [0.1, 0, 0.1],
          elbowL: [-0.3, 0, 0],
          armR: [0.1, 0, -0.1],
          elbowR: [-0.3, 0, 0],
        },
        { ease: 'out', plant: true },
      ),
      key(
        0.3,
        {
          hips: [0.05, 0, 0.05],
          spine: [0.2, 0, 0.08],
          head: [0.35, 0, 0.2],
          armL: [0.1, 0, 0.15],
          elbowL: [-0.3, 0, 0],
          armR: [0.1, 0, -0.15],
          elbowR: [-0.3, 0, 0],
          legL: [-0.4, 0, 0.1],
          kneeL: [0.9, 0, 0],
          legR: [-0.2, 0, -0.1],
          kneeR: [0.8, 0, 0],
        },
        { ease: 'in', plant: true },
      ),
      key(
        0.55,
        {
          hips: [0.15, 0, 0.1],
          spine: [0.45, 0, 0.1],
          head: [0.5, 0, 0.25],
          armL: [0.15, 0, 0.25],
          elbowL: [-0.25, 0, 0],
          armR: [0.05, 0, -0.2],
          elbowR: [-0.3, 0, 0],
          legL: [-0.3, 0, 0.15],
          kneeL: [2.1, 0, 0],
          legR: [-0.25, 0, -0.1],
          kneeR: [2.0, 0, 0],
          footL: [0.8, 0, 0],
          footR: [0.8, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        0.78,
        {
          hips: [-1.0, 0, roll],
          spine: [0.1, 0, 0.05],
          head: [0.35, 0.25, 0.15],
          armL: [0.1, 0, 0.4],
          elbowL: [-0.3, 0, 0],
          armR: [0.05, 0, -0.35],
          elbowR: [-0.45, 0, 0],
          legL: [0.1, 0, 0.35],
          kneeL: [2.4, 0, 0],
          legR: [0.15, 0, -0.3],
          kneeR: [2.3, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.05,
        {
          hips: [LIE_BACK[0], 0, roll],
          spine: [0.04, 0, 0.1],
          head: [0.15, 0.55, 0.15],
          armL: [0.05, 0, 0.5],
          elbowL: [-0.2, 0, 0],
          armR: [-0.1, 0, -0.45],
          elbowR: [-0.5, 0, 0],
          legL: [-0.5, 0, 0.5],
          kneeL: [1.0, 0, 0],
          legR: [-0.25, 0, -0.3],
          kneeR: [0.7, 0, 0],
        },
        { ease: 'in' },
      ),
      key(
        1.4,
        {
          hips: [LIE_BACK[0], 0, roll],
          spine: [0.04, 0, 0.1],
          head: [0.05, 0.7, 0.15 + 0.1 * b],
          armL: [0.05, 0, 0.6],
          elbowL: [-0.15, 0, 0],
          armR: [-0.1, 0, -0.5],
          elbowR: [-0.7, 0, 0],
          legL: [-0.05, 0, 0.22],
          kneeL: [0.14, 0, 0],
          legR: [0, 0, -0.16],
          kneeR: [0.06, 0, 0],
        },
        { ease: 'settle' },
      ),
    ],
  };
}

export function fallDef(kind: FallKind, variant: FallVariant, ko: boolean): FallDef {
  switch (kind) {
    case 'back':
      return back(variant, ko);
    case 'side':
      return side(variant, ko);
    case 'forward':
      return forward(variant, ko);
    case 'knees':
      return knees(variant, ko);
    default:
      return limp(variant);
  }
}
