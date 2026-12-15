// Fallen mit Gewicht und Trägheit: Der Sturz läuft als Folge von Schlüsselhaltungen in Phasen (fallClips.ts: Treffer,
// Gleichgewicht verloren, Beine geben nach, Abfangen und Aufprall, Ausliegen). Darüber liegen
// - ein Standfuß, der am Boden bleibt, bis das Gewicht weg ist (die Hüfte wandert nach dem Fuß, nichts rutscht),
// - gedämpfte Federn auf Kopf, Arme, Ellbogen und Unterschenkel: Sie hängen der Bewegung hinterher, schwingen beim
//   Aufprall über und kommen zur Ruhe (Stöße beim Aufschlag und bei einem Tritt auf den Liegenden),
// - der Bodenkontakt: Die Hüfte sitzt immer so hoch, dass der tiefste Punkt den Boden berührt (auch am Bordstein);
//   schwingt ein Glied dabei in den Boden, wird sein Nachschwingen gedämpft statt den Körper anzuheben.
// Reine Rechnung, getestet in fall.test.ts.

import { keyedRandom } from '../../core';
import { type Clip, placeOnGround, sampleClipQuats } from './clips';
import { type FallDef, fallDef, type SpringBone, variantFrom } from './fallClips';
import type { BoneId } from './parts';
import {
  type BodyDims,
  type BodyPose,
  type FallPlan,
  fk,
  type GroundFn,
  type Points,
  type Quat,
  qSlerp,
  type V3,
} from './ragdoll';
import { kickSpring, newSpring, type Spring, type SpringState, springEnergy, stepSpring } from './spring';

export interface Fall {
  /** Rechnet `dt` Sekunden weiter. */
  step(dt: number): void;
  /** Liegt der Körper still (der Sturz ist zu Ende und nichts schwingt mehr)? */
  readonly settled: boolean;
  readonly time: number;
  /** Dauer des Sturzes bis zum Liegen (Sekunden). */
  readonly duration: number;
  readonly kind: FallPlan['kind'];
  pose(): BodyPose;
  points(): Points;
  hips(): V3;
  /** Verschiebt den Bezugspunkt der Hüfte (die Wurzel der Figur ist dorthin gewandert). */
  shiftOrigin(dx: number, dz: number): void;
  /** Ein Stoß auf den Liegenden (Richtung im Raum der Figur und Wucht): einmal zucken. */
  nudge(dirX: number, dirZ: number, force: number): void;
}

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));

/** Wie weit der Körper um die Senkrechte gedreht liegt, damit der Kopf (hinten, seitlich) bzw. die Füße in Fallrichtung zeigen. */
export function fallTurn(
  kind: FallPlan['kind'],
  dir: readonly [number, number],
  mirror: 1 | -1,
): { turn: number; mirror: 1 | -1 } {
  const [dx, dz] = dir;
  switch (kind) {
    case 'forward':
    case 'knees':
      return { turn: Math.atan2(dx, dz), mirror };
    case 'side': {
      const m: 1 | -1 = Math.abs(dx) > 0.15 ? (dx > 0 ? -1 : 1) : mirror;
      // Kopf zeigt bei m = 1 nach −x, bei m = −1 nach +x; eine schräge Richtung dreht den Körper ein Stück mit.
      const turn = Math.abs(dx) > 0.15 ? (m === 1 ? Math.atan2(dz, -dx) : Math.atan2(-dz, dx)) : 0;
      return { turn: clamp(turn, -0.8, 0.8), mirror: m };
    }
    default:
      return { turn: Math.atan2(-dx, -dz), mirror };
  }
}

/** Federn je Knochen: Kopf und Arme schwingen nach, der Rumpf kaum. */
export const SPRINGS: Record<SpringBone, Spring> = {
  head: { omega: 15, zeta: 0.36 },
  spine: { omega: 22, zeta: 0.6 },
  armL: { omega: 11, zeta: 0.45 },
  armR: { omega: 11, zeta: 0.45 },
  elbowL: { omega: 17, zeta: 0.5 },
  elbowR: { omega: 17, zeta: 0.5 },
  kneeL: { omega: 16, zeta: 0.55 },
  kneeR: { omega: 16, zeta: 0.55 },
  footL: { omega: 18, zeta: 0.6 },
  footR: { omega: 18, zeta: 0.6 },
};
const SPRING_BONES = Object.keys(SPRINGS) as SpringBone[];
const SUBSTEP = 1 / 120;
/** So viel Sekunden nach dem Fall nimmt die Rutschbewegung aus dem Schwung ab. */
const SLIDE_TAU = 0.3;
/** Höchstens so viel hebt das Nachschwingen eines Gliedes die Hüfte an (Meter). */
const MAX_LIFT = 0.03;
/** Wie schnell der Nachlauf je Bild abnehmen darf bzw. zurückkommt. */
const LAG_STEP_DOWN = 0.12;
const LAG_STEP_UP = 0.03;
export const SETTLE_MAX = 1.6;
export const FALL_POWER = 1.55;

const mirrorKick = (bone: SpringBone, k: V3, m: 1 | -1): V3 => {
  // Gespiegelt: Drehung um y und z kehrt sich um, und links/rechts tauschen.
  void bone;
  return m === -1 ? [k[0], -k[1], -k[2]] : k;
};
const swapSide = (b: SpringBone, m: 1 | -1): SpringBone =>
  m === -1 && /[LR]$/.test(b) ? ((b.slice(0, -1) + (b.endsWith('L') ? 'R' : 'L')) as SpringBone) : b;

export function createFall(start: BodyPose, plan: FallPlan, dims: BodyDims, ground: GroundFn): Fall {
  const rng = keyedRandom(`fall:${plan.seed ?? plan.kind}:${plan.kind}`);
  const def: FallDef = fallDef(plan.kind, variantFrom(rng), plan.ko);
  const placed = fallTurn(plan.kind, plan.dir, plan.mirror);
  const f = clamp(plan.force, 0, 1.5);
  // Härtere Treffer: schneller zu Boden (0,82 bis 1,0 der Zeit), Bewusstlose etwas langsamer.
  const speed = (1.12 - 0.14 * Math.min(f, 1.3)) * (plan.ko ? 1.06 : 1);
  const keys = def.keys.map((k) => ({ ...k, t: k.t * speed }));
  const clip: Clip = { name: `fall-${plan.kind}`, keys, plant: false };
  const base = def.rest * speed;
  const lift = def.lift * speed;
  const contact = def.contact * speed;
  const origin: [number, number] = [start.hips[0], start.hips[2]];
  const startFrom: BodyPose = { hips: [...start.hips] as V3, q: { ...start.q } };
  const sample = { mirror: placed.mirror, turn: placed.turn, dims, ground, from: startFrom, origin } as const;

  // Standfuß: der tiefere Knöchel zu Beginn.
  const startPts = fk(start, dims);
  const plantedSide: 'L' | 'R' = startPts.anL[1] <= startPts.anR[1] ? 'L' : 'R';
  const anchor: [number, number] = [startPts[`an${plantedSide}`][0], startPts[`an${plantedSide}`][2]];
  let lockXZ: [number, number] = [start.hips[0], start.hips[2]];
  const slideV: [number, number] = [plan.velocity[0] * 0.6, plan.velocity[1] * 0.6];

  const springs = {} as Record<SpringBone, SpringState>;
  const targetQ = (t: number) => sampleClipQuats(clip, t, sample);
  const q0 = targetQ(0).q;
  for (const b of SPRING_BONES) springs[b] = newSpring(q0[b]);
  let time = 0;
  let kicked = false;
  let quiet = 0;
  let nudged = 0;
  let current: BodyPose = start;
  // Hüftort der Haltung zum Lösen des Abhebens (Ruhelage der Schlüssel).
  const liftShift = (() => {
    const s = sampleClipQuats(clip, lift, sample);
    return [s.sx, s.sz] as [number, number];
  })();

  const compose = (q: Record<BoneId, Quat>, atXZ: [number, number]): BodyPose => ({ hips: [atXZ[0], 0.9, atXZ[1]], q });
  const ankleXZ = (pose: BodyPose): [number, number] => {
    const p = fk(pose, dims)[`an${plantedSide}`];
    return [p[0], p[2]];
  };

  let lagNow = 1;
  const evaluate = (adapt = false): BodyPose => {
    const prim = targetQ(time);
    // Hüftort: bis zum Abheben bleibt der Standfuß, danach läuft die Haltung ihren Weg plus Rutschen aus dem Schwung.
    const locked = time <= lift;
    const poseWith = (lag: number): BodyPose => {
      const q = { ...prim.q } as Record<BoneId, Quat>;
      for (const b of SPRING_BONES) q[b] = lag >= 0.999 ? springs[b].q : qSlerp(prim.q[b], springs[b].q, lag);
      let xz: [number, number];
      if (locked) {
        const a = ankleXZ(compose(q, [0, 0]));
        xz = [anchor[0] - a[0], anchor[1] - a[1]];
      } else {
        const tt = time - lift;
        const slide = SLIDE_TAU * (1 - Math.exp(-tt / SLIDE_TAU));
        xz = [
          lockXZ[0] + (prim.sx - liftShift[0]) + slideV[0] * slide,
          lockXZ[1] + (prim.sz - liftShift[1]) + slideV[1] * slide,
        ];
      }
      const pose = compose(q, xz);
      placeOnGround(pose, dims, ground);
      return pose;
    };
    const flat = poseWith(0);
    // Läge die Feder-Haltung die Hüfte zu hoch, nimmt die Nachlauf-Stärke stetig ab (je Bild nur ein Stück) und kommt
    // langsam zurück; ein Umschalten in Stufen ließ Hände springen.
    const lifts = (lag: number): boolean => poseWith(lag).hips[1] - flat.hips[1] <= MAX_LIFT;
    if (adapt) {
      if (!lifts(lagNow)) {
        lagNow = Math.max(0, lagNow - LAG_STEP_DOWN);
      } else if (lagNow < 1 && lifts(Math.min(1, lagNow + LAG_STEP_UP))) lagNow = Math.min(1, lagNow + LAG_STEP_UP);
    }
    const pose = poseWith(lagNow);
    if (locked) lockXZ = [pose.hips[0], pose.hips[2]];
    return pose;
  };
  current = evaluate();

  const kick = (bone: SpringBone, k: V3, scale: number): void => {
    const b = swapSide(bone, placed.mirror);
    const v = mirrorKick(bone, k, placed.mirror);
    kickSpring(springs[b], [v[0] * scale, v[1] * scale, v[2] * scale]);
  };

  const energy = (): number => {
    const t = targetQ(time).q;
    let e = 0;
    for (const b of SPRING_BONES) e += springEnergy(springs[b], t[b]);
    return e;
  };

  return {
    kind: plan.kind,
    get settled() {
      return time >= base + 0.25 && nudged <= 0 && (quiet > 0.35 || time >= base + SETTLE_MAX);
    },
    get time() {
      return time;
    },
    get duration() {
      return base;
    },
    step(dt) {
      let left = Math.min(dt, 0.1);
      while (left > 1e-9) {
        const h = Math.min(SUBSTEP, left);
        left -= h;
        time += h;
        if (!kicked && time >= contact) {
          kicked = true;
          const scale = 0.55 + 0.6 * Math.min(f, 1);
          for (const b of Object.keys(def.kicks) as SpringBone[]) kick(b, def.kicks[b] as V3, scale);
        }
        const t = targetQ(time).q;
        for (const b of SPRING_BONES) stepSpring(springs[b], t[b], SPRINGS[b], h);
      }
      current = evaluate(true);
      nudged = Math.max(0, nudged - dt);
      if (time >= base) quiet = energy() < 0.5 ? quiet + Math.min(dt, 0.1) : 0;
    },
    pose: () => current,
    points: () => fk(current, dims),
    hips: () => current.hips,
    shiftOrigin(dx, dz) {
      origin[0] -= dx;
      origin[1] -= dz;
      startFrom.hips = [startFrom.hips[0] - dx, startFrom.hips[1], startFrom.hips[2] - dz];
      anchor[0] -= dx;
      anchor[1] -= dz;
      lockXZ = [lockXZ[0] - dx, lockXZ[1] - dz];
      liftShift[0] -= dx;
      liftShift[1] -= dz;
      current = evaluate();
    },
    nudge(dirX, _dirZ, force) {
      if (time < base) return;
      const k = clamp(force, 0.15, 1);
      const sx = Math.sign(dirX) || 1;
      kickSpring(springs.head, [-1.2 * k, 0.9 * k * sx, 0.5 * k * sx]);
      kickSpring(springs.armL, [0.9 * k, 0, 0.5 * k]);
      kickSpring(springs.armR, [0.9 * k, 0, -0.5 * k]);
      kickSpring(springs.spine, [-0.4 * k, 0, 0.3 * k * sx]);
      quiet = 0;
      nudged = 0.8;
    },
  };
}
