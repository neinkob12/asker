// Fallen mit Gewicht: Statt die Gelenke frei schwingen zu lassen, läuft der Sturz als Folge von Haltungen (clips.ts):
// Knicken, Kippen, Aufschlag, Ausliegen in 0,9 bis 1,4 Sekunden. Der Körper liegt am Ende flach (auch auf dem
// Bordstein: die Hüfte sitzt immer so hoch, dass der tiefste Punkt den Boden berührt) und rührt sich nicht mehr. Ein
// Stoß auf einen Liegenden zuckt einmal (eine weiche Welle, kein Zittern). Reine Rechnung, getestet in fall.test.ts.

import { clipLength, FALL_CLIPS, placeOnGround, sampleClip } from './clips';
import {
  type BodyDims,
  type BodyPose,
  type FallPlan,
  fk,
  type GroundFn,
  type Points,
  type Quat,
  qEuler,
  qMul,
  type V3,
} from './ragdoll';

export interface Fall {
  /** Rechnet `dt` Sekunden weiter. */
  step(dt: number): void;
  /** Liegt der Körper still (der Sturz ist zu Ende und kein Zucken läuft mehr)? */
  readonly settled: boolean;
  readonly time: number;
  /** Dauer des Sturzes bis zum Liegen (Sekunden). */
  readonly duration: number;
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

/** Eine Zuckwelle: steigt weich an und klingt ohne Schwingen ab. */
const bump = (u: number): number => (u <= 0 || u >= 1 ? 0 : Math.sin(Math.PI * u) ** 2);
const TWITCH_SECONDS = 0.55;
export const FALL_POWER = 1.55;
export const BOUNCE_SECONDS = 0.3;
export const BOUNCE_HEIGHT = 0.05;

export function createFall(start: BodyPose, plan: FallPlan, dims: BodyDims, ground: GroundFn): Fall {
  const clip = FALL_CLIPS[plan.kind];
  const placed = fallTurn(plan.kind, plan.dir, plan.mirror);
  const f = clamp(plan.force, 0, 1.5);
  // Dauer des Falls: leicht 1,0 s, hart 0,85 s (wirklich: 0,7 bis 1,1 s), unabhängig von der Länge des Clips.
  const scale = (1.0 - 0.15 * Math.min(f, 1)) / clipLength(clip);
  const base = clipLength(clip) * scale;
  const origin: [number, number] = [start.hips[0], start.hips[2]];
  const startFrom: BodyPose = start;
  let time = 0;
  let twitch = -1;
  let twitchDir: [number, number] = [0, 0];
  let twitchForce = 0;

  // Zeit nach Schwerkraft: Die Knie geben langsam nach, der Körper fällt mit wachsender Geschwindigkeit (s ~ t^FALL_POWER) und
  // schlägt mit dem größten Tempo auf; danach federt er einmal leicht zurück, bevor er liegt.
  const sample = (t: number): BodyPose => {
    const tn = clamp(t / base, 0, 1);
    const warped = base * tn ** FALL_POWER;
    const pose = sampleClip(clip, warped / scale, {
      mirror: placed.mirror,
      turn: placed.turn,
      dims,
      ground,
      from: startFrom,
      origin,
    });
    const since = t - base;
    if (since > 0 && since < BOUNCE_SECONDS) {
      const u = since / BOUNCE_SECONDS;
      const lift = BOUNCE_HEIGHT * Math.min(1, 0.35 + f) * Math.sin(Math.PI * u) * (1 - u);
      pose.hips = [pose.hips[0], pose.hips[1] + lift, pose.hips[2]];
    }
    return pose;
  };

  const withTwitch = (pose: BodyPose): BodyPose => {
    if (twitch < 0) return pose;
    const u = twitch / TWITCH_SECONDS;
    const b = bump(u) * twitchForce;
    if (b <= 0) return pose;
    const q = { ...pose.q };
    const add = (id: keyof typeof q, x: number, y: number, z: number): void => {
      q[id] = qMul(q[id], qEuler(x, y, z) as Quat);
    };
    add('spine', 0.12 * b, 0.16 * b * twitchDir[0], 0.1 * b);
    add('head', 0.1 * b, 0.25 * b * twitchDir[0], 0);
    add('armL', 0.2 * b, 0, 0.12 * b);
    add('armR', 0.2 * b, 0, -0.12 * b);
    add('legL', 0.06 * b, 0, 0);
    add('legR', -0.05 * b, 0, 0);
    const out: BodyPose = { hips: [...pose.hips] as V3, q };
    placeOnGround(out, dims, ground);
    return out;
  };

  return {
    get settled() {
      return time >= base + BOUNCE_SECONDS && twitch < 0;
    },
    get time() {
      return time;
    },
    get duration() {
      return base;
    },
    step(dt) {
      time += Math.min(dt, 0.1);
      if (twitch >= 0) {
        twitch += Math.min(dt, 0.1);
        if (twitch >= TWITCH_SECONDS) twitch = -1;
      }
    },
    pose: () => withTwitch(sample(Math.min(time, base + BOUNCE_SECONDS))),
    points() {
      return fk(withTwitch(sample(Math.min(time, base + BOUNCE_SECONDS))), dims);
    },
    hips() {
      return withTwitch(sample(Math.min(time, base + BOUNCE_SECONDS))).hips;
    },
    shiftOrigin(dx, dz) {
      origin[0] -= dx;
      origin[1] -= dz;
      startFrom.hips = [startFrom.hips[0] - dx, startFrom.hips[1], startFrom.hips[2] - dz];
    },
    nudge(dirX, dirZ, force) {
      if (time < base + BOUNCE_SECONDS) return;
      twitch = 0;
      twitchDir = [Math.sign(dirX) || 1, Math.sign(dirZ) || 1];
      twitchForce = clamp(force, 0.15, 1);
    },
  };
}
