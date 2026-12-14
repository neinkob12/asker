// Schlüsselhaltungen für den Kampf als Daten (Stand, Schläge, Deckung, Fallen, Liegen): Winkel je Knochen, dazwischen
// blenden die Drehungen weich. Die Hüfte sitzt in jedem Augenblick genau so hoch, dass der tiefste Körperpunkt auf dem
// Boden liegt (Vorwärtskinematik aus ragdoll.ts): Nichts steckt im Boden, nichts schwebt, und weil alles aus Zeit und
// Daten folgt, zittert nichts. Die Füße stehen auf Wunsch von selbst flach (`plant`). Reine Rechnung, getestet in
// clips.test.ts.
//
// Quelle der Haltungen: von Hand gesetzt (die Suche nach frei nutzbaren Bewegungsdaten im Netz brachte nichts, siehe
// README, Abschnitt "Kampf: Haltungen von Hand").

import type { BoneId } from './parts';
import {
  type BodyDims,
  type BodyPose,
  fk,
  type GroundFn,
  groundGap,
  Q_ID,
  type Quat,
  qEuler,
  qInv,
  qMul,
  qRotate,
  qSlerp,
  type V3,
} from './ragdoll';

export type Euler = readonly [number, number, number];
export type Keys = Partial<Record<BoneId, Euler>>;

export const CLIP_BONES: readonly BoneId[] = [
  'hips',
  'spine',
  'head',
  'armL',
  'elbowL',
  'armR',
  'elbowR',
  'legL',
  'kneeL',
  'legR',
  'kneeR',
  'footL',
  'footR',
];

export type KeyEase = 'smooth' | 'in' | 'out' | 'linear' | 'settle';

export interface Key {
  /** Zeit seit dem Beginn (Sekunden). */
  t: number;
  keys: Keys;
  /** Verschiebung der Hüfte aus der Ruhelage (Raum der Figur: x links, z vorn), Meter. */
  shift?: readonly [number, number];
  /** Wie von der vorigen Haltung zu dieser übergeblendet wird (Standard weich; `in` = beschleunigt wie ein Fall). */
  ease?: KeyEase;
}

export interface Clip {
  name: string;
  /** Die Haltungen in zeitlicher Reihenfolge; die erste liegt bei t = 0 (oder Beginn aus `from`). */
  keys: readonly Key[];
  /** Füße flach auf den Boden stellen (Stehen), sonst gelten die Winkel der Füße wie angegeben (Liegen). */
  plant: boolean;
}

const mirrorId = (id: BoneId): BoneId =>
  id.endsWith('L') ? (`${id.slice(0, -1)}R` as BoneId) : id.endsWith('R') ? (`${id.slice(0, -1)}L` as BoneId) : id;

const clamp01 = (x: number): number => Math.min(1, Math.max(0, x));
const smooth = (x: number): number => {
  const t = clamp01(x);
  return t * t * (3 - 2 * t);
};
const shape = (kind: KeyEase | undefined, x: number): number => {
  const t = clamp01(x);
  switch (kind) {
    case 'in':
      return t * t * (1.6 - 0.6 * t);
    case 'out':
      return 1 - (1 - t) * (1 - t);
    case 'settle':
      return 1 - (1 - t) * (1 - t) * (1 - t);
    case 'linear':
      return t;
    default:
      return smooth(t);
  }
};

/** Drehungen aus Winkeln; spiegeln = linke und rechte Seite tauschen (Drehung um y und z kehrt sich um). */
export function keyQuats(keys: Keys, mirror: 1 | -1): Record<BoneId, Quat> {
  const q = {} as Record<BoneId, Quat>;
  for (const id of CLIP_BONES) {
    const e = keys[mirror === -1 ? mirrorId(id) : id];
    q[id] = !e ? Q_ID : mirror === -1 ? qEuler(e[0], -e[1], -e[2]) : qEuler(e[0], e[1], e[2]);
  }
  return q;
}

/** Fußdrehung (Welt), die den Fuß flach und in Blickrichtung der Hüfte hält. */
function flatFoot(qh: Quat, qLeg: Quat, qKnee: Quat, extra: Quat): Quat {
  const fwd = qRotate(qh, [0, 0, 1]);
  const yaw = Math.atan2(fwd[0], fwd[2]);
  const flat: Quat = [0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2)];
  return qMul(qInv(qMul(qMul(qh, qLeg), qKnee)), qMul(flat, extra));
}

/** Haltung der Knochen aus Winkeln (mit flachen Füßen, wenn `plant`). */
export function posedQuats(keys: Keys, mirror: 1 | -1, plant: boolean): Record<BoneId, Quat> {
  const q = keyQuats(keys, mirror);
  if (plant) {
    q.footL = flatFoot(q.hips, q.legL, q.kneeL, q.footL);
    q.footR = flatFoot(q.hips, q.legR, q.kneeR, q.footR);
  }
  return q;
}

export interface SampleOptions {
  mirror?: 1 | -1;
  /** Zusätzliche Drehung des ganzen Körpers um die Senkrechte (Bogenmaß), z. B. die Fallrichtung. */
  turn?: number;
  dims: BodyDims;
  ground: GroundFn;
  /** Haltung davor: Die Zeit bis zur ersten Haltung blendet von hier aus (sonst Beginn bei der ersten Haltung). */
  from?: BodyPose;
  /** Ort der Hüfte (x, z), auf den sich die Verschiebungen der Haltungen beziehen (Standard: 0, 0). */
  origin?: readonly [number, number];
}

const turnQuat = (turn: number): Quat => [0, Math.sin(turn / 2), 0, Math.cos(turn / 2)];

/** Dauer eines Clips (Zeit der letzten Haltung). */
export const clipLength = (clip: Clip): number => clip.keys[clip.keys.length - 1].t;

/** Die Haltung eines Clips zur Zeit t (Hüfte nach Bodenkontakt gesetzt). */
export function sampleClip(clip: Clip, t: number, options: SampleOptions): BodyPose {
  const mirror = options.mirror ?? 1;
  const keys = clip.keys;
  const turn = options.turn ?? 0;
  const origin = options.origin ?? [0, 0];
  const at = (i: number) => {
    const q = posedQuats(keys[i].keys, mirror, clip.plant);
    const s = keys[i].shift ?? [0, 0];
    const rot = qRotate(turnQuat(turn), [s[0] * mirror, 0, s[1]]);
    return { q, shift: [rot[0] + origin[0], rot[2] + origin[1]] as [number, number] };
  };
  let q: Record<BoneId, Quat>;
  let sx: number;
  let sz: number;
  const first = keys[0];
  if (t <= first.t) {
    const a = options.from;
    const b = at(0);
    if (a && first.t > 0) {
      const k = shape(first.ease, t / first.t);
      q = blendQuats(a.q, b.q, k);
      sx = a.hips[0] + (b.shift[0] - a.hips[0]) * k;
      sz = a.hips[2] + (b.shift[1] - a.hips[2]) * k;
    } else {
      q = b.q;
      sx = b.shift[0];
      sz = b.shift[1];
    }
  } else if (t >= keys[keys.length - 1].t) {
    const b = at(keys.length - 1);
    q = b.q;
    sx = b.shift[0];
    sz = b.shift[1];
  } else {
    let i = 1;
    while (i < keys.length - 1 && keys[i].t < t) i++;
    const a = at(i - 1);
    const b = at(i);
    const k = shape(keys[i].ease, (t - keys[i - 1].t) / (keys[i].t - keys[i - 1].t));
    q = blendQuats(a.q, b.q, k);
    sx = a.shift[0] + (b.shift[0] - a.shift[0]) * k;
    sz = a.shift[1] + (b.shift[1] - a.shift[1]) * k;
  }
  if (turn !== 0) q = { ...q, hips: qMul(turnQuat(turn), q.hips) };
  const pose: BodyPose = { hips: [sx, 0.9, sz] as V3, q };
  placeOnGround(pose, options.dims, options.ground);
  return pose;
}

const blendQuats = (a: Record<BoneId, Quat>, b: Record<BoneId, Quat>, k: number): Record<BoneId, Quat> => {
  const out = {} as Record<BoneId, Quat>;
  for (const id of CLIP_BONES) out[id] = qSlerp(a[id], b[id], k);
  return out;
};

/** Hüfte so hoch, dass der tiefste Punkt den Boden berührt. */
export function placeOnGround(pose: BodyPose, dims: BodyDims, ground: GroundFn): void {
  pose.hips = [pose.hips[0], 0.9, pose.hips[2]];
  const gap = groundGap(fk(pose, dims), ground);
  pose.hips = [pose.hips[0], 0.9 - gap, pose.hips[2]];
}

/** Zwei Haltungen mischen (Drehungen weich, Hüfte linear). */
export function blendPoses(a: BodyPose, b: BodyPose, k: number): BodyPose {
  return {
    hips: [
      a.hips[0] + (b.hips[0] - a.hips[0]) * k,
      a.hips[1] + (b.hips[1] - a.hips[1]) * k,
      a.hips[2] + (b.hips[2] - a.hips[2]) * k,
    ],
    q: blendQuats(a.q, b.q, k),
  };
}

// ----------------------------------------------------------------------------------------------------- Haltungen
// Winkel in Bogenmaß, Reihenfolge XYZ wie bei three.js. Hilfe zum Lesen: Bei Armen und Beinen dreht x negativ nach vorn,
// beim Ellbogen und Knie knickt x negativ bzw. positiv ein; y dreht den Körperteil um seine Längsachse, bei der Hüfte
// um die Senkrechte (negativ = linke Seite nach vorn, Rechtsausleger umgekehrt, Spiegeln tauscht), z spreizt.

/** Kampfstand (Rechtshänder): linke Seite vorn, Fäuste am Kinn, Knie weich, Gewicht auf den Fußballen. */
export const STANCE: Keys = {
  hips: [0.02, -0.5, 0],
  spine: [0.2, 0.32, 0],
  head: [0.12, 0.2, 0],
  armL: [-1.12, 0.2, 0.2],
  elbowL: [-1.75, 0, 0],
  armR: [-0.95, -0.1, -0.22],
  elbowR: [-2.3, 0, 0],
  legL: [-0.34, 0.05, 0.1],
  kneeL: [0.5, 0, 0],
  legR: [0.2, 0, -0.14],
  kneeR: [0.42, 0, 0],
};

/** Bauen wir eine Haltung aus dem Stand mit Änderungen. */
const from = (base: Keys, change: Keys): Keys => ({ ...base, ...change });

const JAB_WIND: Keys = from(STANCE, {
  armL: [-0.9, 0.1, 0.32],
  elbowL: [-2.2, 0, 0],
  spine: [0.22, 0.46, 0],
  hips: [0.02, -0.38, 0],
  head: [0.14, 0.12, 0],
});
const JAB_HIT: Keys = from(STANCE, {
  armL: [-1.5, 0.1, 0.06],
  elbowL: [-0.12, 0, 0],
  spine: [0.28, 0.0, 0],
  hips: [0.06, -0.66, 0],
  head: [0.1, 0.0, 0],
  legL: [-0.5, 0.05, 0.1],
  kneeL: [0.62, 0, 0],
});
const CROSS_WIND: Keys = from(STANCE, {
  armR: [-0.4, -0.1, -0.5],
  elbowR: [-2.3, 0, 0],
  spine: [0.16, 0.55, 0],
  hips: [0.02, -0.7, 0],
  head: [0.14, 0.25, 0],
  legR: [0.3, 0, -0.16],
  kneeR: [0.55, 0, 0],
});
const CROSS_HIT: Keys = from(STANCE, {
  armR: [-1.52, -0.05, -0.08],
  elbowR: [-0.1, 0, 0],
  armL: [-0.95, 0.2, 0.2],
  elbowL: [-2.2, 0, 0],
  spine: [0.3, -0.42, 0],
  hips: [0.05, 0.12, 0],
  head: [0.08, -0.25, 0],
  legR: [0.02, -0.1, -0.14],
  kneeR: [0.5, 0, 0],
  legL: [-0.45, 0, 0.1],
  kneeL: [0.7, 0, 0],
});
const HOOK_WIND: Keys = from(STANCE, {
  armR: [-0.7, 0, -1.55],
  elbowR: [-1.55, 0, 0],
  spine: [0.2, 0.7, 0],
  hips: [0.02, -0.78, 0],
  head: [0.14, 0.35, 0],
  legR: [0.3, 0, -0.16],
  kneeR: [0.6, 0, 0],
});
const HOOK_HIT: Keys = from(STANCE, {
  armR: [-1.28, 0.2, -0.5],
  elbowR: [-1.42, 0, 0],
  armL: [-1.0, 0.2, 0.2],
  elbowL: [-2.1, 0, 0],
  spine: [0.26, -0.55, 0],
  hips: [0.04, 0.3, 0],
  head: [0.1, -0.35, 0],
  legR: [0.0, -0.1, -0.14],
  kneeR: [0.5, 0, 0],
  legL: [-0.45, 0, 0.1],
  kneeL: [0.7, 0, 0],
});
const SHOVE_WIND: Keys = from(STANCE, {
  hips: [0.02, 0, 0],
  spine: [0.1, 0, 0],
  head: [0.04, 0, 0],
  armL: [-0.95, 0, 0.3],
  elbowL: [-1.7, 0, 0],
  armR: [-0.95, 0, -0.3],
  elbowR: [-1.7, 0, 0],
  legL: [-0.2, 0, 0.1],
  kneeL: [0.4, 0, 0],
  legR: [0.15, 0, -0.1],
  kneeR: [0.4, 0, 0],
});
const SHOVE_HIT: Keys = from(SHOVE_WIND, {
  armL: [-1.4, 0, 0.12],
  elbowL: [-0.18, 0, 0],
  armR: [-1.4, 0, -0.12],
  elbowR: [-0.18, 0, 0],
  spine: [0.34, 0, 0],
  legL: [-0.5, 0, 0.1],
  kneeL: [0.7, 0, 0],
});
/** Deckung hoch: Unterarme vor Kopf und Rumpf, Kinn unten, leicht eingeknickt. */
const BLOCK: Keys = from(STANCE, {
  armL: [-1.25, 0.3, 0.1],
  elbowL: [-2.25, 0, 0],
  armR: [-1.15, -0.2, -0.12],
  elbowR: [-2.4, 0, 0],
  spine: [0.34, 0.2, 0],
  head: [0.28, 0.1, 0],
  kneeL: [0.62, 0, 0],
  kneeR: [0.52, 0, 0],
});
/** Zurückgelehnt (Ausweichen nach hinten). */
const SLIP: Keys = from(STANCE, {
  spine: [-0.08, 0.3, 0],
  head: [-0.12, 0.2, 0],
  hips: [-0.06, -0.5, 0],
  armL: [-1.0, 0.2, 0.2],
  armR: [-0.85, -0.1, -0.22],
});

const clip = (name: string, keys: readonly Key[], plant = true): Clip => ({ name, keys, plant });

/** Ein Schlag: Ausholen, Treffer (die Faust ist am weitesten vorn), Zurück in den Stand. t = Sekunden seit dem Beginn. */
export interface PunchTiming {
  windup: number;
  strike: number;
  recover: number;
}

/** Zeiten der Schläge (Sekunden): sichtbares Ausholen, kurzer Stoß, Rückzug. */
export const PUNCH_TIMING = {
  jab: { windup: 0.3, strike: 0.1, recover: 0.26 },
  cross: { windup: 0.38, strike: 0.11, recover: 0.34 },
  hook: { windup: 0.44, strike: 0.13, recover: 0.4 },
  shove: { windup: 0.34, strike: 0.12, recover: 0.4 },
} as const satisfies Record<string, PunchTiming>;
export type PunchKind = keyof typeof PUNCH_TIMING;

const punchClip = (kind: PunchKind, wind: Keys, hit: Keys): Clip => {
  const p = PUNCH_TIMING[kind];
  return clip(kind, [
    { t: 0, keys: STANCE },
    { t: p.windup, keys: wind },
    { t: p.windup + p.strike, keys: hit, ease: 'out' },
    { t: p.windup + p.strike + p.recover, keys: STANCE },
  ]);
};

export const PUNCH_CLIPS: Record<PunchKind, Clip> = {
  jab: punchClip('jab', JAB_WIND, JAB_HIT),
  cross: punchClip('cross', CROSS_WIND, CROSS_HIT),
  hook: punchClip('hook', HOOK_WIND, HOOK_HIT),
  shove: punchClip('shove', SHOVE_WIND, SHOVE_HIT),
};

/** Wann in einem Schlag die Faust trifft (Sekunden seit dem Beginn): kurz nach dem Beginn des Stoßes. */
export const impactTime = (kind: PunchKind): number => PUNCH_TIMING[kind].windup + PUNCH_TIMING[kind].strike * 0.55;
export const punchLength = (kind: PunchKind): number => clipLength(PUNCH_CLIPS[kind]);

export const STANCE_CLIP: Clip = clip('stance', [{ t: 0, keys: STANCE }]);
export const BLOCK_CLIP: Clip = clip('block', [
  { t: 0, keys: STANCE },
  { t: 0.14, keys: BLOCK },
]);
export const SLIP_CLIP: Clip = clip('slip', [
  { t: 0, keys: STANCE },
  { t: 0.18, keys: SLIP, ease: 'out' },
  { t: 0.5, keys: STANCE },
]);

// ------------------------------------------------------------------------------------------------- Treffer im Stand

/** Wohin der Körper beim Treffer schwingt; Taumeln selbst läuft über den Gang (Schritte rückwärts). */
export const FLINCH_SECONDS = 0.5;

// ------------------------------------------------------------------------------------------------------ Fallen
// Alle Stürze enden flach am Boden. Dauer 0,9 bis 1,25 Sekunden: Knicken (die Kraft geht aus den Beinen), Kippen (der
// Schwerpunkt verlässt die Füße, die Arme rudern), Aufschlag (Rumpf, dann Kopf), Ausliegen. Die Richtung des Falls
// legt `turn` fest (Kopf zeigt in Fallrichtung beim Rückwärtsfallen).

const LIE_BACK_HIPS: Euler = [-Math.PI / 2 + 0.02, 0, 0];
const LIE_FRONT_HIPS: Euler = [Math.PI / 2 - 0.02, 0, 0];
const LIE_SIDE_HIPS: Euler = [0, 0, Math.PI / 2 - 0.02];

const ARMS_OUT_LYING: Keys = {
  armL: [-0.1, 0, 0.75],
  elbowL: [-0.25, 0, 0],
  armR: [0.05, 0, -0.6],
  elbowR: [-0.45, 0, 0],
};

export const FALL_CLIPS: Record<'back' | 'side' | 'knees' | 'forward' | 'limp', Clip> = {
  back: clip(
    'fall-back',
    [
      // Die Knie geben nach, der Oberkörper kippt zurück, die Arme fliegen hoch.
      {
        t: 0.3,
        keys: {
          hips: [-0.16, 0, 0],
          spine: [-0.12, 0, 0],
          head: [-0.2, 0, 0],
          armL: [-0.7, 0, 1.0],
          elbowL: [-0.5, 0, 0],
          armR: [-0.7, 0, -1.0],
          elbowR: [-0.5, 0, 0],
          legL: [-0.5, 0, 0.1],
          kneeL: [0.75, 0, 0],
          legR: [-0.25, 0, -0.1],
          kneeR: [0.6, 0, 0],
        },
        shift: [0, -0.12],
      },
      // Das Gesäß sackt durch, die Beine kommen nach vorn, der Rücken geht zu Boden.
      {
        t: 0.66,
        keys: {
          hips: [-0.85, 0, 0],
          spine: [-0.3, 0, 0],
          head: [0.1, 0, 0],
          armL: [-0.4, 0, 1.15],
          elbowL: [-0.3, 0, 0],
          armR: [-0.4, 0, -1.15],
          elbowR: [-0.3, 0, 0],
          legL: [-1.1, 0, 0.16],
          kneeL: [1.0, 0, 0],
          legR: [-0.8, 0, -0.14],
          kneeR: [0.8, 0, 0],
        },
        shift: [0, -0.35],
        ease: 'in',
      },
      // Aufschlag: Rücken, dann der Kopf (Kinn an die Brust), die Beine fallen nach.
      {
        t: 0.94,
        keys: {
          hips: LIE_BACK_HIPS,
          spine: [0.02, 0, 0],
          head: [0.35, 0, 0],
          ...ARMS_OUT_LYING,
          armL: [-0.3, 0, 0.95],
          armR: [-0.2, 0, -0.9],
          legL: [-0.18, 0, 0.18],
          kneeL: [0.36, 0, 0],
          legR: [-0.05, 0, -0.16],
          kneeR: [0.2, 0, 0],
        },
        shift: [0, -0.5],
        ease: 'in',
      },
      // Ausliegen: Kopf sinkt zur Seite, Arme legen sich ab.
      {
        t: 1.25,
        keys: {
          hips: LIE_BACK_HIPS,
          spine: [0.02, 0, 0],
          head: [0.08, 0.35, 0],
          ...ARMS_OUT_LYING,
          legL: [-0.06, 0, 0.2],
          kneeL: [0.16, 0, 0],
          legR: [0, 0, -0.18],
          kneeR: [0.08, 0, 0],
        },
        shift: [0, -0.52],
        ease: 'settle',
      },
    ],
    false,
  ),
  side: clip(
    'fall-side',
    [
      {
        t: 0.32,
        keys: {
          hips: [-0.05, 0, 0.3],
          spine: [0.1, 0, 0.2],
          head: [0, 0, 0.25],
          armL: [-0.5, 0, 0.9],
          elbowL: [-0.6, 0, 0],
          armR: [-0.4, 0, -1.0],
          elbowR: [-0.5, 0, 0],
          legL: [-0.3, 0, 0.35],
          kneeL: [0.7, 0, 0],
          legR: [-0.1, 0, -0.1],
          kneeR: [0.6, 0, 0],
        },
        shift: [0.1, 0],
      },
      {
        t: 0.7,
        keys: {
          hips: [0, 0, 0.95],
          spine: [0.1, 0, 0.3],
          head: [0, 0, 0.3],
          armL: [-0.6, 0, 1.2],
          elbowL: [-0.3, 0, 0],
          armR: [-0.35, 0, -1.2],
          elbowR: [-0.4, 0, 0],
          legL: [-0.5, 0, 0.3],
          kneeL: [0.9, 0, 0],
          legR: [-0.25, 0, -0.1],
          kneeR: [0.7, 0, 0],
        },
        shift: [0.3, 0],
        ease: 'in',
      },
      {
        t: 0.98,
        keys: {
          hips: LIE_SIDE_HIPS,
          spine: [0.15, 0, 0.0],
          head: [0.06, 0, 0],
          armL: [-0.7, 0, -0.5],
          elbowL: [-0.9, 0, 0],
          armR: [-1.7, 0, 0.0],
          elbowR: [-0.5, 0, 0],
          legL: [-0.7, 0, -0.18],
          kneeL: [0.9, 0, 0],
          legR: [-0.2, 0, -0.06],
          kneeR: [0.5, 0, 0],
        },
        shift: [0.5, 0],
        ease: 'in',
      },
      {
        t: 1.3,
        keys: {
          hips: LIE_SIDE_HIPS,
          spine: [0.2, 0, 0],
          head: [0.1, 0, 0.1],
          armL: [-0.75, 0, -0.55],
          elbowL: [-0.9, 0, 0],
          armR: [-1.8, 0, 0.0],
          elbowR: [-0.6, 0, 0],
          legL: [-0.8, 0, -0.22],
          kneeL: [1.0, 0, 0],
          legR: [-0.25, 0, -0.05],
          kneeR: [0.6, 0, 0],
        },
        shift: [0.52, 0],
        ease: 'settle',
      },
    ],
    false,
  ),
  knees: clip(
    'fall-knees',
    [
      // Auf die Knie sacken: Hocke, dann Knien, der Oberkörper hängt nach vorn.
      {
        t: 0.38,
        keys: {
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
        shift: [0, 0.05],
        ease: 'in',
      },
      {
        t: 0.7,
        keys: {
          hips: [0.05, 0, 0],
          spine: [0.55, 0, 0],
          head: [0.3, 0, 0],
          armL: [-0.7, 0, 0.2],
          elbowL: [-0.5, 0, 0],
          armR: [-0.7, 0, -0.2],
          elbowR: [-0.5, 0, 0],
          legL: [-0.12, 0, 0.1],
          kneeL: [1.5, 0, 0],
          legR: [-0.12, 0, -0.1],
          kneeR: [1.5, 0, 0],
          footL: [0.7, 0, 0],
          footR: [0.7, 0, 0],
        },
        shift: [0, 0.12],
        ease: 'in',
      },
      // Nach vorn auf Brust und Gesicht zur Seite.
      {
        t: 1.1,
        keys: {
          hips: LIE_FRONT_HIPS,
          spine: [-0.05, 0, 0],
          head: [-0.25, 0.7, 0],
          armL: [-0.1, 0, 1.0],
          elbowL: [-0.2, 0, 0],
          armR: [-0.3, 0, -0.9],
          elbowR: [-0.2, 0, 0],
          legL: [0.04, 0, 0.12],
          kneeL: [0.1, 0, 0],
          legR: [0.1, 0, -0.1],
          kneeR: [0.1, 0, 0],
          footL: [1.3, 0, 0],
          footR: [1.2, 0, 0],
        },
        shift: [0, 0.35],
        ease: 'in',
      },
      {
        t: 1.4,
        keys: {
          hips: LIE_FRONT_HIPS,
          spine: [-0.05, 0, 0],
          head: [-0.2, 0.75, 0],
          armL: [-0.1, 0, 1.0],
          elbowL: [-0.2, 0, 0],
          armR: [-0.3, 0, -0.95],
          elbowR: [-0.2, 0, 0],
          legL: [0.02, 0, 0.14],
          kneeL: [0.06, 0, 0],
          legR: [0.06, 0, -0.12],
          kneeR: [0.06, 0, 0],
          footL: [1.3, 0, 0],
          footR: [1.2, 0, 0],
        },
        shift: [0, 0.37],
        ease: 'settle',
      },
    ],
    false,
  ),
  forward: clip(
    'fall-forward',
    [
      {
        t: 0.3,
        keys: {
          hips: [0.2, 0, 0],
          spine: [0.5, 0, 0],
          head: [0.2, 0, 0],
          armL: [-0.9, 0, 0.5],
          elbowL: [-0.6, 0, 0],
          armR: [-0.9, 0, -0.5],
          elbowR: [-0.6, 0, 0],
          legL: [-0.45, 0, 0.1],
          kneeL: [0.7, 0, 0],
          legR: [0.15, 0, -0.1],
          kneeR: [0.4, 0, 0],
        },
        shift: [0, 0.18],
      },
      // Die Hände fangen ab, der Körper senkt sich in ein Brett.
      {
        t: 0.68,
        keys: {
          hips: [1.1, 0, 0],
          spine: [0.15, 0, 0],
          head: [-0.35, 0, 0],
          armL: [-1.7, 0, 0.3],
          elbowL: [-0.45, 0, 0],
          armR: [-1.7, 0, -0.3],
          elbowR: [-0.45, 0, 0],
          legL: [0.1, 0, 0.1],
          kneeL: [0.35, 0, 0],
          legR: [0.2, 0, -0.1],
          kneeR: [0.3, 0, 0],
          footL: [0.8, 0, 0],
          footR: [0.8, 0, 0],
        },
        shift: [0, 0.4],
        ease: 'in',
      },
      {
        t: 1.0,
        keys: {
          hips: LIE_FRONT_HIPS,
          spine: [-0.03, 0, 0],
          head: [-0.3, 0.6, 0],
          armL: [-0.3, 0, 1.0],
          elbowL: [-0.2, 0, 0],
          armR: [-0.4, 0, -0.95],
          elbowR: [-0.2, 0, 0],
          legL: [0.04, 0, 0.12],
          kneeL: [0.1, 0, 0],
          legR: [0.06, 0, -0.1],
          kneeR: [0.1, 0, 0],
          footL: [1.2, 0, 0],
          footR: [1.1, 0, 0],
        },
        shift: [0, 0.55],
        ease: 'in',
      },
      {
        t: 1.3,
        keys: {
          hips: LIE_FRONT_HIPS,
          spine: [-0.03, 0, 0],
          head: [-0.22, 0.7, 0],
          armL: [-0.1, 0, 1.0],
          elbowL: [-0.2, 0, 0],
          armR: [-0.3, 0, -0.95],
          elbowR: [-0.2, 0, 0],
          legL: [0.03, 0, 0.14],
          kneeL: [0.06, 0, 0],
          legR: [0.04, 0, -0.12],
          kneeR: [0.06, 0, 0],
          footL: [1.3, 0, 0],
          footR: [1.2, 0, 0],
        },
        shift: [0, 0.57],
        ease: 'settle',
      },
    ],
    false,
  ),
  // Bewusstlos: alles auf einmal weg, schlaff zur Seite und nach hinten wie ein Sack.
  limp: clip(
    'fall-limp',
    [
      {
        t: 0.3,
        keys: {
          hips: [-0.1, 0, 0.12],
          spine: [0.25, 0, 0.1],
          head: [0.25, 0, 0.2],
          armL: [0.1, 0, 0.1],
          elbowL: [-0.3, 0, 0],
          armR: [0.1, 0, -0.1],
          elbowR: [-0.3, 0, 0],
          legL: [-0.4, 0, 0.1],
          kneeL: [0.9, 0, 0],
          legR: [-0.2, 0, -0.1],
          kneeR: [0.8, 0, 0],
        },
        shift: [0, -0.06],
        ease: 'in',
      },
      {
        t: 0.72,
        keys: {
          hips: [-0.9, 0, 0.1],
          spine: [-0.2, 0, 0],
          head: [0.3, 0.2, 0.2],
          armL: [-0.2, 0, 0.5],
          elbowL: [-0.4, 0, 0],
          armR: [0.05, 0, -0.5],
          elbowR: [-0.5, 0, 0],
          legL: [-1.05, 0, 0.12],
          kneeL: [1.2, 0, 0],
          legR: [-0.6, 0, -0.1],
          kneeR: [1.0, 0, 0],
        },
        shift: [0, -0.28],
        ease: 'in',
      },
      {
        t: 1.05,
        keys: {
          hips: [-Math.PI / 2 + 0.03, 0, 0.22],
          spine: [0.04, 0, 0.1],
          head: [0.1, 0.6, 0.2],
          armL: [0.05, 0, 0.55],
          elbowL: [-0.2, 0, 0],
          armR: [-0.1, 0, -0.45],
          elbowR: [-0.7, 0, 0],
          legL: [-0.1, 0, 0.2],
          kneeL: [0.3, 0, 0],
          legR: [-0.02, 0, -0.14],
          kneeR: [0.12, 0, 0],
        },
        shift: [0, -0.44],
        ease: 'in',
      },
      {
        t: 1.4,
        keys: {
          hips: [-Math.PI / 2 + 0.03, 0, 0.22],
          spine: [0.04, 0, 0.1],
          head: [0.05, 0.7, 0.2],
          armL: [0.05, 0, 0.6],
          elbowL: [-0.15, 0, 0],
          armR: [-0.1, 0, -0.5],
          elbowR: [-0.75, 0, 0],
          legL: [-0.04, 0, 0.22],
          kneeL: [0.14, 0, 0],
          legR: [0, 0, -0.16],
          kneeR: [0.06, 0, 0],
        },
        shift: [0, -0.46],
        ease: 'settle',
      },
    ],
    false,
  ),
};
