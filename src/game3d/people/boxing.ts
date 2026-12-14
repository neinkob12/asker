// Haltung eines Kämpfers aus Zielen statt aus geratenen Winkeln (reine Rechnung ohne three.js, getestet in boxing.test.ts).
// Die Beine stehen mit den Füßen an festen Orten (Zwei-Knochen-IK, die Hüfte sinkt so tief, dass beide Beine weich
// gebeugt bleiben), Becken und Wirbelsäule drehen sich um ihre Achsen, die Fäuste hängen an Zielpunkten im Raum des
// Brustkorbs (sie drehen also mit dem Rumpf mit) oder in der Welt der Figur (der Schlag trifft dort, wo der Gegner ist),
// der Kopf sieht den Gegner an. Alles ist stetig in den Eingaben; die Zeitverläufe der Schläge stehen in boxingMoves.ts.
//
// Koordinaten: Raum der Figur, x links, y oben, z nach vorn (Füße auf y = 0), Meter. Gerechnet wird für einen
// Rechtshänder (linke Hand und linker Fuß vorn); Linkshänder spiegelt `mirrorPose`.

import type { BoneId } from './parts';
import { type BodyDims, type BodyPose, fk, type Points, type Quat, qInv, qMul, qRotate, type V3 } from './ragdoll';
import { limbQuat, twoBone } from './ridePose';

const add = (a: V3, b: V3): V3 => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a: V3, s: number): V3 => [a[0] * s, a[1] * s, a[2] * s];
const len = (a: V3): number => Math.hypot(a[0], a[1], a[2]);
const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;
const lerp3 = (a: V3, b: V3, t: number): V3 => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
const rx = (a: number): Quat => [Math.sin(a / 2), 0, 0, Math.cos(a / 2)];
const ry = (a: number): Quat => [0, Math.sin(a / 2), 0, Math.cos(a / 2)];
const rz = (a: number): Quat => [0, 0, Math.sin(a / 2), Math.cos(a / 2)];

/** Drehung aus Winkeln: erst um z, dann x, dann y (Reihenfolge der Körperdrehung: Gieren · Nicken · Rollen). */
export const turn = (yaw: number, pitch: number, roll: number): Quat => qMul(ry(yaw), qMul(rx(pitch), rz(roll)));

/** Länge von Faust-Mitte zum Ellbogen (Meter) und wie weit die Knöchel über die Mitte hinausreichen. */
export const FIST_LENGTH = 0.3;
export const KNUCKLE_AHEAD = 0.05;
/** Höhe des Knöchels über der Sohle (Meter). */
const ANKLE = 0.078;

/** Wohin eine Faust soll. */
export interface HandGoal {
  /** Ziel (Mitte der Faust): im Raum des Brustkorbs (`chest`, hängt am Rumpf) oder im Raum der Figur (`figure`). */
  pos: V3;
  space: 'chest' | 'figure';
  /** Wohin der Ellbogen ausbeult (im selben Raum wie `pos`); er sitzt am Körper, wenn er nach unten zeigt. */
  pole: V3;
  /** Handdrehung: 0 = Handfläche zum Körper, π/2 = Handfläche nach unten (Schlag), negativ = nach oben. */
  pronate: number;
  /** Ballung der Hand: 0 offen, 1 Faust. */
  fist: number;
  /** Zielpunkt in der Welt der Figur (die Knöchel landen dort) und wie weit die Faust dorthin gelangt (0 bis 1); `arc` wölbt den Weg. */
  aim?: V3;
  aimBlend?: number;
  arc?: V3;
}

export interface FootGoal {
  x: number;
  z: number;
  yaw: number;
  /** Ferse hoch (Meter am Knöchel) und Fuß ganz abgehoben. */
  heel: number;
  lift: number;
}

export interface BoxSpec {
  /** Wie viel die Beine gebeugt bleiben: 0 = gestreckt, größer = tiefer (Meter, die die Hüfte tiefer sitzt). */
  crouch: number;
  /** Becken: Verschiebung (x links, z vorn) und Drehung; Wirbelsäule: Drehung gegen das Becken. */
  hipShift: readonly [number, number];
  pelvis: readonly [number, number, number];
  spine: readonly [number, number, number];
  /** Blick: Richtung zum Gegner in der Welt der Figur (Gieren, Nicken) und Kopfneigung zur Seite. */
  look: readonly [number, number];
  headTilt: number;
  leadFoot: FootGoal;
  rearFoot: FootGoal;
  leadHand: HandGoal;
  rearHand: HandGoal;
  /** Nur Oberkörper: Becken und Beine werden nicht verwendet (der Gang läuft darunter weiter). */
  upperOnly?: boolean;
}

export interface BoxResult {
  pose: BodyPose;
  points: Points;
  /** Weltlage der Knöchel der beiden Fäuste (Raum der Figur) und wie stark die Hände geballt sind. */
  knuckles: { lead: V3; rear: V3 };
  fist: number;
  /** Wurde ein Ziel nicht erreicht (zu weit weg)? Abstand zum Ziel je Faust. */
  miss: { lead: number; rear: number };
}

const limbLengths = (dims: BodyDims) => ({
  thigh: Math.abs(dims.offset.kneeL[1]),
  shin: Math.abs(dims.offset.footL[1]),
  upper: Math.abs(dims.offset.elbowL[1]),
});

/** Zeigt der Fuß nach `yaw`, steht das Knie ein Stück in dieser Richtung. */
const kneePole = (yaw: number, side: 1 | -1): V3 => [Math.sin(yaw) + side * 0.12, 0.05, Math.cos(yaw)];

/** Ein Fuß: Knöchelort (Raum der Figur) und Drehung. */
function ankleOf(goal: FootGoal): { ankle: V3; q: Quat } {
  const heelPitch = goal.heel / 0.13;
  const q = qMul(ry(goal.yaw), rx(heelPitch));
  const up = goal.lift;
  return { ankle: [goal.x, ANKLE + goal.heel * 0.55 + up, goal.z], q };
}

export function solveBox(dims: BodyDims, spec: BoxSpec): BoxResult {
  const L = limbLengths(dims);
  const o = dims.offset;
  const upperOnly = spec.upperOnly === true;
  const pelvis = upperOnly ? ([0, 0, 0] as const) : spec.pelvis;
  const q0 = turn(pelvis[0], pelvis[1], pelvis[2]);
  const qs = turn(spec.spine[0], spec.spine[1], spec.spine[2]);
  const qsWorld = qMul(q0, qs);

  // ---- Füße und Hüfthöhe.
  const lead = ankleOf(spec.leadFoot);
  const rear = ankleOf(spec.rearFoot);
  const hipX = spec.hipShift[0];
  const hipZ = spec.hipShift[1];
  let hipY = o.hips[1] - spec.crouch;
  if (!upperOnly) {
    const reach = (L.thigh + L.shin) * 0.985;
    let top = Number.POSITIVE_INFINITY;
    for (const [ankle, off] of [
      [lead.ankle, o.legL[0]],
      [rear.ankle, o.legR[0]],
    ] as const) {
      const hip = add([hipX, 0, hipZ], qRotate(q0, [off, 0, 0]));
      const dx = hip[0] - ankle[0];
      const dz = hip[2] - ankle[2];
      const rest = Math.max(0.0001, reach * reach - dx * dx - dz * dz);
      top = Math.min(top, ankle[1] + Math.sqrt(rest));
    }
    // Weiche Beuge: nie höher als die Beine reichen, sonst `crouch` tiefer als aufrecht.
    hipY = Math.min(hipY, top);
  }
  const hips: V3 = [hipX, hipY, hipZ];

  // ---- Rumpf.
  const spineAt = add(hips, qRotate(q0, o.spine));
  const shoulderL = add(spineAt, qRotate(qsWorld, o.armL));
  const shoulderR = add(spineAt, qRotate(qsWorld, o.armR));
  const toWorld = (g: HandGoal, shoulder: V3): { pos: V3; pole: V3 } => {
    let pos: V3 = g.space === 'chest' ? add(spineAt, qRotate(qsWorld, g.pos)) : g.pos;
    const pole: V3 = g.space === 'chest' ? qRotate(qsWorld, g.pole) : g.pole;
    const b = g.aimBlend ?? 0;
    if (g.aim && b > 0) {
      // Die Knöchel landen auf dem Ziel: Die Mitte der Faust liegt eine Handbreit davor, auf der Linie von der Schulter.
      const line = sub(g.aim, shoulder);
      const center = sub(g.aim, mul(line, KNUCKLE_AHEAD / (len(line) || 1)));
      pos = lerp3(pos, center, b);
      if (g.arc) pos = add(pos, mul(g.arc, Math.sin(Math.PI * b)));
    }
    return { pos, pole };
  };

  const q = {} as Record<BoneId, Quat>;
  q.hips = q0;
  q.spine = qs;

  // ---- Kopf: sieht den Gegner an (Weltrichtung), neigt sich ein Stück zur Seite mit.
  const headWorld = qMul(ry(spec.look[0]), qMul(rx(spec.look[1]), rz(spec.headTilt)));
  q.head = qMul(qInv(qsWorld), headWorld);

  // ---- Arme.
  const knuckles = {} as { lead: V3; rear: V3 };
  const miss = { lead: 0, rear: 0 };
  const arm = (id: 'L' | 'R', goal: HandGoal, shoulder: V3): void => {
    const w = toWorld(goal, shoulder);
    const side = id === 'L' ? 1 : -1;
    const solved = twoBone(shoulder, w.pos, L.upper, FIST_LENGTH, w.pole);
    const upper = sub(solved.joint, shoulder);
    const fore = sub(solved.end, solved.joint);
    const hinge = mul(solved.bulge, -1);
    // Drehung des Unterarms (Handfläche nach unten bei einem Schlag): je zur Hälfte im Ober- und Unterarm.
    const roll = -side * goal.pronate;
    const qa = qMul(limbQuat(upper, hinge), ry(roll * 0.4));
    const qe = qMul(limbQuat(fore, hinge), ry(roll));
    q[`arm${id}`] = qMul(qInv(qsWorld), qa);
    q[`elbow${id}`] = qMul(qInv(qa), qe);
    const dir = fore;
    const tip = add(solved.end, mul(dir, KNUCKLE_AHEAD / (len(dir) || 1)));
    knuckles[id === 'L' ? 'lead' : 'rear'] = tip;
    miss[id === 'L' ? 'lead' : 'rear'] = len(sub(solved.end, w.pos));
  };
  arm('L', spec.leadHand, shoulderL);
  arm('R', spec.rearHand, shoulderR);

  // ---- Beine.
  if (upperOnly) {
    // Keine Beine: die Knochen bleiben, wie sie der Gang gesetzt hat (Ruhe).
    q.legL = [0, 0, 0, 1];
    q.kneeL = [0, 0, 0, 1];
    q.footL = [0, 0, 0, 1];
    q.legR = [0, 0, 0, 1];
    q.kneeR = [0, 0, 0, 1];
    q.footR = [0, 0, 0, 1];
  } else {
    const q0Inv = qInv(q0);
    const leg = (id: 'L' | 'R', foot: { ankle: V3; q: Quat }, goal: FootGoal): void => {
      const side = id === 'L' ? 1 : -1;
      const hipAt = add(hips, qRotate(q0, o[`leg${id}`]));
      const solved = twoBone(hipAt, foot.ankle, L.thigh, L.shin, kneePole(goal.yaw, side));
      const ql = limbQuat(sub(solved.joint, hipAt), solved.bulge);
      const qk = limbQuat(sub(solved.end, solved.joint), solved.bulge);
      q[`leg${id}`] = qMul(q0Inv, ql);
      q[`knee${id}`] = qMul(qInv(ql), qk);
      q[`foot${id}`] = qMul(qInv(qk), foot.q);
    };
    leg('L', lead, spec.leadFoot);
    leg('R', rear, spec.rearFoot);
  }

  const pose: BodyPose = { hips, q };
  return { pose, points: fk(pose, dims), knuckles, fist: Math.max(spec.leadHand.fist, spec.rearHand.fist), miss };
}

const MIRROR: Record<string, string> = {
  armL: 'armR',
  armR: 'armL',
  elbowL: 'elbowR',
  elbowR: 'elbowL',
  legL: 'legR',
  legR: 'legL',
  kneeL: 'kneeR',
  kneeR: 'kneeL',
  footL: 'footR',
  footR: 'footL',
};

/** Spiegelt eine Haltung an der Mittelebene der Figur (Linkshänder aus der Rechtshänder-Rechnung). */
export function mirrorPose(pose: BodyPose): BodyPose {
  const q = {} as Record<BoneId, Quat>;
  for (const id of Object.keys(pose.q) as BoneId[]) {
    const to = (MIRROR[id] ?? id) as BoneId;
    const v = pose.q[id];
    q[to] = [v[0], -v[1], -v[2], v[3]];
  }
  return { hips: [-pose.hips[0], pose.hips[1], pose.hips[2]], q };
}

export { lerp, lerp3 };
