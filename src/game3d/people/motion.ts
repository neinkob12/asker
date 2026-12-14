// Bewegung der Figur aus dem Code, von Hand gerechnet und ohne Aufnahme:
// - Gehen: Jeder Fuß folgt einer Bahn (Fersenaufsatz, Abrollen, Abheben, Schwung nach vorn); aus Hüfthöhe und Fußziel
//   rechnet eine Zwei-Knochen-Rechnung (IK) Hüfte und Knie. So steht der Fuß auf dem Boden, statt durch ihn zu fahren
//   oder zu schweben, und die Hüfte sinkt im Doppelschritt von selbst.
// - Stehen: Atmen, Gewicht von einem Bein aufs andere, das freie Bein nur auf dem Ballen, Kopf sieht sich um.
// - Gesten: Winken, Handy, Übergabe, Reden; die Arme blenden weich in die Geste und wieder heraus.
// Alles in Pixeln des Bogens (1/64 m) und in Bogenmaß; geschrieben werden nur Drehungen und die Position der Hüfte.

import { isReaction, REACTION_SECONDS, reactionPose } from './reactions';
import { ankleHeight, LEG, type Rig } from './rig';
import { FIGURE_DENSITY } from './sheet';
import type { GestureKind } from './types';

const TAU = Math.PI * 2;
const REACH = LEG.thigh + LEG.shin;
/** Ein Bein ist nie ganz durchgestreckt (ein Hauch weniger als die volle Länge). */
const SLACK = 0.992;
/** Drehung des Beckens und der Schultern gegeneinander beim Gehen (Bogenmaß). */
const PELVIS_YAW = 0.07;
const SHOULDER_YAW = 0.08;
/** Das freie Bein im Stand dreht den Fuß nach außen. */
const TOE_OUT = 0.18;

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;
const smooth = (t: number): number => {
  const x = clamp(t, 0, 1);
  return x * x * (3 - 2 * x);
};

/** Kurve durch Stützstellen [t, Wert], dazwischen sanft (Ein- und Ausklang an jeder Stelle). */
function curve(keys: ReadonlyArray<readonly [number, number]>, t: number): number {
  if (t <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    if (t <= keys[i][0]) {
      const [t0, v0] = keys[i - 1];
      const [t1, v1] = keys[i];
      return lerp(v0, v1, smooth((t - t0) / (t1 - t0)));
    }
  }
  return keys[keys.length - 1][1];
}

/** Kubischer Verlauf von p0 nach p1 mit gleicher Steigung `m` an beiden Enden (Anschluss an die Standphase ohne Knick). */
function hermite(p0: number, p1: number, m: number, u: number): number {
  const u2 = u * u;
  const u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * p0 + (u3 - 2 * u2 + u) * m + (-2 * u3 + 3 * u2) * p1 + (u3 - u2) * m;
}

/** Weiches Minimum: Ecken im Verlauf der Hüfthöhe werden abgerundet. */
function softMin(a: number, b: number, k: number): number {
  const h = clamp(0.5 + (0.5 * (b - a)) / k, 0, 1);
  return lerp(b, a, h) - k * h * (1 - h);
}

// ---------------------------------------------------------------------------------------------------------- Gehen

/** Neigung des Fußes (Spitze nach unten positiv) über die Standphase: Ferse setzt auf, Sohle flach, Ferse hebt ab. */
const STANCE_PITCH = [
  [0, -0.3],
  [0.14, 0],
  [0.55, 0],
  [1, 0.55],
] as const;
/** … und über den Schwung: Spitze hängt, kommt hoch, die Zehen heben sich vor dem nächsten Aufsatz. */
const SWING_PITCH = [
  [0, 0.55],
  [0.3, 0.38],
  [0.7, 0],
  [1, -0.3],
] as const;

interface Gait {
  /** Zyklen pro Sekunde (ein Zyklus sind zwei Schritte). */
  rate: number;
  /** Anteil des Zyklus, in dem ein Fuß am Boden bleibt. */
  stance: number;
  /** Halber Weg, den der Fuß am Boden relativ zur Hüfte zurücklegt (Pixel). */
  half: number;
  /** Höhe des Fußes im Schwung (Pixel). */
  lift: number;
}

function gaitFor(speed: number): Gait {
  // Schrittlänge wächst mit dem Tempo (Spaziergang etwa 1,2 m, Rennen etwa 3 m pro Zyklus).
  const stride = 0.9 + 0.38 * speed;
  const stance = clamp(0.62 - 0.0476 * (speed - 1.4), 0.42, 0.62);
  // Wie tief die Hüfte im Doppelschritt sinken darf; daraus folgt, wie weit der Fuß vor und hinter dem Körper aufsetzt.
  const drop = clamp(4 + (speed - 1.4), 3.2, 8);
  return {
    rate: speed / stride,
    stance,
    half: Math.sqrt(REACH * REACH - (REACH - drop) ** 2),
    lift: 3.5 + 0.8 * Math.min(speed, 3),
  };
}

/** Dauer eines Gangzyklus (zwei Schritte) in Sekunden bei diesem Tempo (m/s). */
export function cycleSeconds(speed: number): number {
  return 1 / gaitFor(speed).rate;
}

interface FootPose {
  /** Knöchel nach vorn von der Hüfte aus gesehen. */
  z: number;
  /** Höhe des Knöchels über dem Boden. */
  y: number;
  /** Neigung des Fußes zur Welt, Spitze nach unten positiv. */
  pitch: number;
}

const newFoot = (): FootPose => ({ z: 0, y: LEG.ankle, pitch: 0 });

function walkFoot(psi: number, gait: Gait, amount: number, out: FootPose): void {
  const { stance, half } = gait;
  let lift = 0;
  if (psi < stance) {
    const s = psi / stance;
    out.z = half - 2 * half * s;
    out.pitch = amount * curve(STANCE_PITCH, s);
  } else {
    const u = (psi - stance) / (1 - stance);
    out.z = hermite(-half, half, (-2 * half * (1 - stance)) / stance, u);
    out.pitch = amount * curve(SWING_PITCH, u);
    lift = gait.lift * Math.sin(Math.PI * u) ** 1.2;
  }
  out.y = ankleHeight(out.pitch) + lift;
}

interface LegAngles {
  /** Oberschenkel nach vorn (Bogenmaß, gemessen von „senkrecht nach unten“). */
  thigh: number;
  /** Knie gebeugt (Unterschenkel geht nach hinten). */
  flex: number;
}

/** Zwei Knochen, ein Ziel: Hüfte (0, hipY) bis Knöchel (z, y). Das Knie zeigt nach vorn. */
function solveLeg(z: number, y: number, hipY: number, out: LegAngles): void {
  const dy = hipY - y;
  const d = clamp(Math.hypot(z, dy), 6, REACH - 0.05);
  const gamma = Math.acos(clamp((LEG.thigh ** 2 + d * d - LEG.shin ** 2) / (2 * LEG.thigh * d), -1, 1));
  const knee = Math.acos(clamp((LEG.thigh ** 2 + LEG.shin ** 2 - d * d) / (2 * LEG.thigh * LEG.shin), -1, 1));
  out.thigh = Math.atan2(z, dy) + gamma;
  out.flex = Math.PI - knee;
}

// ---------------------------------------------------------------------------------------------------------- Gesten

type Euler = readonly [number, number, number];
type PoseBone = 'armL' | 'elbowL' | 'armR' | 'elbowR' | 'head' | 'spine';
type Pose = Partial<Record<PoseBone, Euler>>;

/** Zielhaltung der Arme (und des Kopfes) für eine Geste, `t` = Sekunden seit dem Beginn. */
export function gesturePose(kind: GestureKind, t: number): Pose {
  // Reaktionen auf Schläge (hit, guard) rechnet reactions.ts.
  if (isReaction(kind)) return reactionPose(kind, t);
  switch (kind) {
    case 'wave':
      // Rechter Arm nach vorn, Unterarm senkrecht, die Hand wedelt zur Seite.
      return {
        armR: [-1.6, 0, -0.5],
        elbowR: [-1.5, 0, 0.45 * Math.sin(t * 11)],
        head: [-0.04, 0.12, 0],
        spine: [0.02, -0.08, 0],
      };
    case 'phone':
      // Beide Hände vor der Brust um das Handy, der Blick geht nach unten.
      return {
        armR: [-0.55, 0, 0.32],
        elbowR: [-1.55, 0, 0.3],
        armL: [-0.5, 0, -0.32],
        elbowL: [-1.5, 0, -0.3],
        head: [0.34 + 0.02 * Math.sin(t * 1.3), 0, 0],
        spine: [0.1, 0, 0],
      };
    case 'give':
      // Rechter Arm gestreckt nach vorn, die offene Hand auf Brusthöhe; der Kopf nickt kurz.
      return {
        armR: [-1.28, 0, -0.14],
        elbowR: [-0.22, 0, 0],
        armL: [0.1, 0, 0.1],
        head: [0.04 + 0.05 * Math.sin(t * 2.2), 0, 0],
        spine: [0.06, 0.1, 0],
      };
    case 'talk': {
      // Beide Hände reden mit, jede in eigenem Takt, der Kopf nickt mit.
      const a = Math.sin(t * 3.1);
      const b = Math.sin(t * 2.6 + 2);
      return {
        armL: [-0.36 + 0.14 * a, 0, 0.14],
        elbowL: [-1.1 + 0.32 * Math.sin(t * 3.1 + 1), 0, 0],
        armR: [-0.42 + 0.14 * b, 0, -0.14],
        elbowR: [-1.2 + 0.32 * Math.sin(t * 2.6 + 3), 0, 0],
        head: [0.03 + 0.06 * Math.sin(t * 2.1), 0.1 * Math.sin(t * 0.9), 0],
      };
    }
  }
}

/** Wie lange eine Geste standardmäßig dauert, wenn nichts anderes gesagt wird. */
const GESTURE_SECONDS: Record<GestureKind, number> = { wave: 3.2, phone: 6, give: 3, talk: 6, ...REACTION_SECONDS };

// ---------------------------------------------------------------------------------------------------- Bewegung

export interface MotionOptions {
  /** Haltung: wie weit der Oberkörper nach vorn hängt (Bogenmaß). */
  stoop?: number;
}

/**
 * Körpersprache über dem Gang: Oberkörper vor (positiv) oder zurück, Kopf gesenkt (positiv), Arme vom Körper weg,
 * Ellbogen gebeugt, Wippen im Stand. Alles in Bogenmaß bzw. Anteilen; 0 überall = ruhige Grundhaltung.
 */
export interface Posture {
  spine: number;
  head: number;
  armsOut: number;
  elbows: number;
  bounce: number;
}

export const NEUTRAL_POSTURE: Posture = { spine: 0, head: 0, armsOut: 0, elbows: 0, bounce: 0 };

export interface Motion {
  /** Ein Bild weiter: dt in Sekunden, speed in m/s. */
  update(dt: number, speed: number): void;
  gesture(kind: GestureKind | null, seconds?: number): void;
  /**
   * Der Kopf folgt einem Ziel: Drehung gegenüber der Blickrichtung des Körpers (Bogenmaß, Yaw positiv = zur linken Seite
   * der Figur, Pitch positiv = nach unten) und wie stark das gilt (0 bis 1). Mit Gewicht 0 sieht die Figur sich um wie sonst.
   */
  look(yaw: number, pitch: number, weight: number): void;
  /** Welche Geste gerade zu sehen ist (auch beim Ausblenden) und wie stark (0 bis 1). */
  readonly shown: { kind: GestureKind | null; weight: number };
  /** Körpersprache (Stimmung); gleitet weich hinüber. */
  setPosture(posture: Posture): void;
}

export function createMotion(rig: Rig, rng: () => number, options: MotionOptions = {}): Motion {
  const { bones } = rig;
  const stoop = options.stoop ?? 0;
  const scale = 1 / FIGURE_DENSITY;
  const left = newFoot();
  const right = newFoot();
  const idleL = newFoot();
  const idleR = newFoot();
  const angles: LegAngles = { thigh: 0, flex: 0 };

  let time = rng() * 30;
  let psi = rng();
  /** Wie sehr die Figur geht (0 = steht, 1 = geht). */
  let walk = 0;
  let speed = 0;
  /** Gewicht auf dem linken (+1) oder rechten (−1) Bein, weich nachgezogen. */
  let lean = rng() < 0.5 ? -1 : 1;
  let leanGoal = lean;
  let untilShift = 2 + rng() * 5;

  let lookYaw = 0;
  let lookPitch = 0;
  let lookWeight = 0;

  let gesture: GestureKind | null = null;
  let gestureTime = 0;
  let gestureLeft = 0;
  /** Eine neue Geste wartet, bis die alte ausgeblendet ist (sonst springt die Haltung). */
  let queued: { kind: GestureKind; seconds: number } | null = null;
  const shown: Motion['shown'] = { kind: null, weight: 0 };
  let postureGoal: Posture = NEUTRAL_POSTURE;
  const posture: Posture = { ...NEUTRAL_POSTURE };

  const euler = (id: PoseBone, base: Euler, pose: Pose, weight: number): void => {
    const target = pose[id];
    const bone = bones[id];
    if (!target || weight <= 0) {
      bone.rotation.set(base[0], base[1], base[2]);
      return;
    }
    bone.rotation.set(
      lerp(base[0], target[0], weight),
      lerp(base[1], target[1], weight),
      lerp(base[2], target[2], weight),
    );
  };

  return {
    shown,
    setPosture(next): void {
      postureGoal = next;
    },
    look(yaw, pitch, weight): void {
      lookYaw = yaw;
      lookPitch = pitch;
      lookWeight = clamp(weight, 0, 1);
    },
    gesture(kind, seconds): void {
      queued = null;
      if (kind && shown.kind && shown.kind !== kind && shown.weight > 0.05) {
        queued = { kind, seconds: seconds ?? GESTURE_SECONDS[kind] };
        gestureLeft = 0;
        return;
      }
      gesture = kind;
      gestureTime = 0;
      gestureLeft = kind ? (seconds ?? GESTURE_SECONDS[kind]) : 0;
      if (kind) shown.kind = kind;
    },
    update(dt, v): void {
      dt = Math.min(dt, 0.1);
      time += dt;
      speed += (v - speed) * Math.min(1, dt * 6);
      walk += ((v > 0.12 ? 1 : 0) - walk) * Math.min(1, dt * 7);
      const moving = Math.max(speed, 0.2);
      const gait = gaitFor(moving);
      psi = (psi + dt * gait.rate * (speed > 0.05 ? 1 : 0)) % 1;
      const g = smooth(walk);
      const breath = Math.sin(time * 1.7);
      const pk = 1 - Math.exp(-dt * 3);
      for (const key of Object.keys(posture) as (keyof Posture)[])
        posture[key] += (postureGoal[key] - posture[key]) * pk;

      // Gewicht verlagern: alle paar Sekunden aufs andere Bein.
      untilShift -= dt;
      if (untilShift <= 0) {
        leanGoal = -leanGoal;
        untilShift = 4 + rng() * 6;
      }
      lean += (leanGoal - lean) * Math.min(1, dt * 1.6);
      const freeL = (1 - lean) / 2;
      const freeR = (1 + lean) / 2;

      // Fußziele: Gehen und Stehen, je nach `walk` überblendet.
      walkFoot(psi, gait, g, left);
      walkFoot((psi + 0.5) % 1, gait, g, right);
      idleL.z = 1.2 + 2.6 * freeL;
      idleL.pitch = 0.16 * freeL;
      idleL.y = ankleHeight(idleL.pitch);
      idleR.z = 1.2 + 2.6 * freeR;
      idleR.pitch = 0.16 * freeR;
      idleR.y = ankleHeight(idleR.pitch);
      left.z = lerp(idleL.z, left.z, g);
      left.y = lerp(idleL.y, left.y, g);
      left.pitch = lerp(idleL.pitch, left.pitch, g);
      right.z = lerp(idleR.z, right.z, g);
      right.y = lerp(idleR.y, right.y, g);
      right.pitch = lerp(idleR.pitch, right.pitch, g);

      // Hüfthöhe: so tief, dass beide Füße am Boden ihr Ziel erreichen; nie höher als gestreckt stehen.
      const bound = (f: FootPose): number => f.y + SLACK * Math.sqrt(Math.max(1, REACH * REACH - f.z * f.z));
      const hipY = Math.min(softMin(bound(left), bound(right), 3), LEG.hip + 1);
      bones.hips.position.y = (hipY + (1 - walk) * posture.bounce * Math.abs(Math.sin(time * 4.2))) * scale;

      solveLeg(left.z, left.y, hipY, angles);
      bones.legL.rotation.set(-angles.thigh, 0, 0);
      bones.kneeL.rotation.set(angles.flex, 0, 0);
      bones.footL.rotation.set(left.pitch + angles.thigh - angles.flex, TOE_OUT * freeL * (1 - g), 0);
      solveLeg(right.z, right.y, hipY, angles);
      bones.legR.rotation.set(-angles.thigh, 0, 0);
      bones.kneeR.rotation.set(angles.flex, 0, 0);
      bones.footR.rotation.set(right.pitch + angles.thigh - angles.flex, -TOE_OUT * freeR * (1 - g), 0);

      // Becken und Oberkörper: Beim Gehen dreht das Becken mit dem Schwungbein nach vorn, die Schultern dagegen.
      const cycle = TAU * psi;
      const swing = Math.cos(cycle - 0.2);
      const side = Math.cos(cycle - TAU * 0.3);
      const pace = Math.min(1, speed / 1.4);
      const roll = g * 0.04 * side * pace + (1 - g) * 0.03 * lean;
      bones.hips.position.x = (g * 1.1 * side * pace + (1 - g) * 0.9 * lean) * scale;
      const pelvisYaw = -g * PELVIS_YAW * swing * pace;
      bones.hips.rotation.set(0, pelvisYaw, roll);
      const spineBase: Euler = [
        0.03 + stoop + posture.spine + 0.025 * Math.min(speed, 3) * g + (1 - g) * breath * 0.007,
        g * (PELVIS_YAW + SHOULDER_YAW) * swing * pace + (1 - g) * Math.sin(time * 0.4) * 0.03,
        -roll * 0.6,
      ];

      // Gesten: Zielhaltung und wie stark sie gerade gilt.
      let weight = shown.weight;
      if (gesture && gestureLeft > 0) {
        gestureTime += dt;
        gestureLeft -= dt;
        weight += (1 - weight) * (1 - Math.exp(-dt * 7));
      } else {
        gesture = null;
        weight += (0 - weight) * (1 - Math.exp(-dt * 6));
        if (weight < 0.004) {
          weight = 0;
          shown.kind = null;
          if (queued) {
            gesture = queued.kind;
            gestureTime = 0;
            gestureLeft = queued.seconds;
            shown.kind = queued.kind;
            queued = null;
          }
        }
      }
      shown.weight = weight;
      const pose: Pose = shown.kind ? gesturePose(shown.kind, gestureTime) : {};
      const w = smooth(weight);

      // Arme und Kopf: Gehen, Stehen, darüber die Geste.
      const armAmp = (0.34 + 0.08 * Math.min(speed, 3)) * g;
      const cosL = Math.cos(cycle - 0.2);
      const cosR = -cosL;
      const idleArm = breath * 0.01;
      const elbowLeft = 0.34 + 0.55 * Math.max(0, -cosL) * g * pace;
      const elbowRight = 0.38 + 0.55 * Math.max(0, -cosR) * g * pace;
      euler('armL', [armAmp * cosL + idleArm + 0.07, 0, 0.09 + posture.armsOut], pose, w);
      euler('armR', [armAmp * cosR - idleArm + 0.05, 0, -0.09 - posture.armsOut], pose, w);
      euler('elbowL', [-elbowLeft - (1 - g) * 0.03 * breath - posture.elbows, 0, 0], pose, w);
      euler('elbowR', [-elbowRight - posture.elbows, 0, 0], pose, w);
      euler('spine', spineBase, pose, w);
      // Der Kopf gleicht die Drehung des Oberkörpers (und die Haltung) aus und sieht im Stehen umher, solange er kein
      // Ziel hat; mit Ziel dreht er sich zu ihm und der Oberkörper ein Stück mit.
      const bodyYaw = pelvisYaw + spineBase[1];
      const glance = 1 - lookWeight;
      euler(
        'head',
        [
          -0.02 -
            g * 0.03 -
            stoop * 0.55 +
            posture.head -
            posture.spine * 0.6 +
            (1 - g) * Math.sin(time * 0.29) * 0.06 * glance,
          -bodyYaw * 0.8 + (1 - g) * Math.sin(time * 0.37 + 1) * 0.35 * glance,
          -roll * 0.3,
        ],
        pose,
        w,
      );
      if (lookWeight > 0) {
        bones.head.rotation.y += lookYaw * 0.7 * lookWeight;
        bones.head.rotation.x += lookPitch * 0.8 * lookWeight;
        bones.spine.rotation.y += lookYaw * 0.3 * lookWeight;
      }
    },
  };
}
