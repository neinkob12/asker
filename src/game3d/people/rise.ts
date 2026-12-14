// Aufstehen nach dem Fall: aus der Lage am Boden über Aufstützen (Sitzen auf einem Arm) und Knien zum Stehen. Die
// Haltungen sind Winkel je Knochen (Schlüsselhaltungen), dazwischen blenden die Drehungen weich; die Hüfte sitzt
// immer genau so hoch, dass der tiefste Punkt des Körpers auf dem Boden liegt (Vorwärtskinematik, ragdoll.ts):
// Nichts steckt im Boden, nichts schwebt. Reine Rechnung, getestet in rise.test.ts.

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
  qSlerp,
  type V3,
} from './ragdoll';

type Euler = readonly [number, number, number];
type Keys = Partial<Record<BoneId, Euler>>;

/** Aufstützen: Sitzen, auf den rechten Arm gestützt, der Oberkörper zurückgelehnt, Beine vorn. */
const PROP: Keys = {
  hips: [-0.12, 0.3, 0.05],
  spine: [-0.2, 0.15, 0],
  head: [0.18, -0.2, 0],
  armR: [0.5, 0, -0.5],
  elbowR: [-0.12, 0, 0],
  armL: [-0.75, 0, -0.1],
  elbowL: [-0.9, 0, 0],
  legL: [-1.38, 0, 0.18],
  legR: [-1.2, 0, -0.22],
  kneeL: [0.35, 0, 0],
  kneeR: [0.75, 0, 0],
  footL: [-0.1, 0.1, 0],
  footR: [-0.1, -0.1, 0],
};

/** Knien: Oberschenkel senkrecht, Schienbeine am Boden, Rücken gerade, eine Hand auf dem Knie. */
const KNEEL: Keys = {
  hips: [0.0, 0.1, 0],
  spine: [0.1, 0, 0],
  head: [-0.05, 0, 0],
  armR: [-0.35, 0, -0.1],
  elbowR: [-0.7, 0, 0],
  armL: [-0.5, 0, 0.05],
  elbowL: [-0.5, 0, 0],
  legL: [-0.08, 0, 0.05],
  legR: [-0.08, 0, -0.05],
  kneeL: [1.5, 0, 0],
  kneeR: [1.5, 0, 0],
  footL: [0.7, 0, 0],
  footR: [0.7, 0, 0],
};

/** Hocke vor dem Aufrichten: ein Fuß vorn, tief, die Hände am Knie. */
const CROUCH: Keys = {
  hips: [0.32, 0.05, 0],
  spine: [0.3, 0, 0],
  head: [-0.25, 0, 0],
  armR: [-0.5, 0, -0.1],
  elbowR: [-0.5, 0, 0],
  armL: [-0.5, 0, 0.1],
  elbowL: [-0.5, 0, 0],
  legL: [-1.35, 0, 0.1],
  legR: [-1.15, 0, -0.1],
  kneeL: [1.6, 0, 0],
  kneeR: [1.5, 0, 0],
  footL: [-0.15, 0, 0],
  footR: [-0.15, 0, 0],
};

/** Vierfüßler: auf Bauch und Händen, wenn die Figur auf dem Gesicht lag; aus dieser Haltung kommt das Knien. */
const ALL_FOURS: Keys = {
  hips: [1.3, 0, 0],
  spine: [-0.15, 0, 0],
  head: [-0.7, 0, 0],
  armL: [-1.3, 0, 0.15],
  elbowL: [-0.2, 0, 0],
  armR: [-1.3, 0, -0.15],
  elbowR: [-0.2, 0, 0],
  legL: [-1.2, 0, 0.06],
  legR: [-1.2, 0, -0.06],
  kneeL: [1.35, 0, 0],
  kneeR: [1.35, 0, 0],
  footL: [1.0, 0, 0],
  footR: [1.0, 0, 0],
};

const BONES: readonly BoneId[] = [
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

const mirrorId = (id: BoneId): BoneId =>
  id.endsWith('L') ? (`${id.slice(0, -1)}R` as BoneId) : id.endsWith('R') ? (`${id.slice(0, -1)}L` as BoneId) : id;

function keysToPose(keys: Keys, mirror: 1 | -1): Record<BoneId, Quat> {
  const q = {} as Record<BoneId, Quat>;
  for (const id of BONES) {
    const src = mirror === -1 ? mirrorId(id) : id;
    const e = keys[src];
    if (!e) {
      q[id] = Q_ID;
      continue;
    }
    // Spiegelung an der Mittelebene: Drehung um x bleibt, um y und z kehrt sich um.
    q[id] = mirror === -1 ? qEuler(e[0], -e[1], -e[2]) : qEuler(e[0], e[1], e[2]);
  }
  return q;
}

const ease = (x: number): number => {
  const t = Math.min(1, Math.max(0, x));
  return t * t * (3 - 2 * t);
};

/** Wo der Körper beim Aufstehen steht (Anteil 0 bis 1 der Gesamtzeit). */
export const RISE_AT = { prop: 0.36, kneel: 0.62, crouch: 0.8, stand: 1 } as const;

/** Liegt die Figur auf dem Gesicht (der Bauch zeigt nach unten)? Dann geht es über den Vierfüßler statt über das Aufstützen. */
export function isFaceDown(pose: BodyPose): boolean {
  const q = pose.q.hips;
  // Wohin zeigt die Vorderseite (z) der Hüfte?
  const y = 2 * (q[1] * q[2] - q[0] * q[3]);
  return y < -0.45;
}

export interface RiseFrame {
  pose: BodyPose;
  /** Gewicht gegen die eigene Bewegung (1 am Boden, 0 am Ende, dann übernimmt der Gang). */
  weight: number;
}

const blend = (a: Record<BoneId, Quat>, b: Record<BoneId, Quat>, t: number): Record<BoneId, Quat> => {
  const out = {} as Record<BoneId, Quat>;
  for (const id of BONES) out[id] = qSlerp(a[id], b[id], t);
  return out;
};

/**
 * Haltung beim Aufstehen. `from` ist die Lage am Boden, `t` der Fortschritt (0 bis 1). Die Hüfte wandert zum Ursprung
 * der Figur (dort steht sie am Ende), und ihre Höhe folgt aus dem Bodenkontakt.
 */
export function risePose(from: BodyPose, t: number, mirror: 1 | -1, dims: BodyDims, ground: GroundFn): RiseFrame {
  const prop = keysToPose(PROP, mirror);
  const kneel = keysToPose(KNEEL, mirror);
  const crouch = keysToPose(CROUCH, mirror);
  const stand = keysToPose({}, mirror);
  const down = isFaceDown(from);
  let q: Record<BoneId, Quat>;
  if (down) {
    // Gesicht nach unten: Vierfüßler, Knien, Hocke, Stehen.
    const four = keysToPose(ALL_FOURS, mirror);
    if (t < RISE_AT.prop) q = blend(from.q, four, ease(t / RISE_AT.prop));
    else if (t < RISE_AT.kneel) q = blend(four, kneel, ease((t - RISE_AT.prop) / (RISE_AT.kneel - RISE_AT.prop)));
    else if (t < RISE_AT.crouch) q = blend(kneel, crouch, ease((t - RISE_AT.kneel) / (RISE_AT.crouch - RISE_AT.kneel)));
    else q = blend(crouch, stand, ease((t - RISE_AT.crouch) / (RISE_AT.stand - RISE_AT.crouch)));
  } else if (t < RISE_AT.prop) q = blend(from.q, prop, ease(t / RISE_AT.prop));
  else if (t < RISE_AT.kneel) q = blend(prop, kneel, ease((t - RISE_AT.prop) / (RISE_AT.kneel - RISE_AT.prop)));
  else if (t < RISE_AT.crouch) q = blend(kneel, crouch, ease((t - RISE_AT.kneel) / (RISE_AT.crouch - RISE_AT.kneel)));
  else q = blend(crouch, stand, ease((t - RISE_AT.crouch) / (RISE_AT.stand - RISE_AT.crouch)));
  // Die Hüfte bleibt, wo die Figur liegt (der Aufrufer hat die Wurzel dorthin gesetzt): nichts rutscht über den Boden.
  const slide = ease(t / 0.8);
  const x = from.hips[0] * (1 - slide);
  const z = from.hips[2] * (1 - slide);
  const pose: BodyPose = { hips: [x, from.hips[1], z] as V3, q };
  const gap = groundGap(fk(pose, dims), ground);
  pose.hips = [x, from.hips[1] - gap, z];
  // Am Ende gleitet die Haltung in den Gang über.
  const weight = 1 - ease((t - 0.9) / 0.1);
  return { pose, weight };
}
