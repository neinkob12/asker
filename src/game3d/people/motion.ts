// Bewegung der Figur aus dem Code, von Hand gerechnet und ohne Aufnahme:
// - Gehen und Laufen: Jeder Fuß folgt einer Bahn (Fersenaufsatz, Abrollen über Sohle und Ballen, Abheben, Schwung nach
//   vorn); aus Hüfthöhe und Fußziel rechnet eine Zwei-Knochen-Rechnung (IK) Hüfte und Knie. Der Kontaktpunkt des Fußes
//   steht in der Standphase fest in der Welt (die Bahn wird aus Schrittlänge und Abrollen gerechnet, nicht geschätzt), die
//   Schrittfrequenz folgt aus Tempo und Schrittlänge. Ab etwa 2 m/s geht das Gehen in einen Lauf mit Flugphase über.
//   Becken und Schultern drehen gegeneinander, das Becken senkt sich zur Schwungbeinseite und wandert über das Standbein,
//   die Ellbogen laufen den Schultern nach. Jede Figur hat dazu ihren festen Gangstil (Schritt, Armschwung, Hüfte).
// - Drehen auf der Stelle: Aus der Drehung des Körpers (`setHeading`) werden kleine Schritte; der Standfuß dreht gegen.
// - Stehen: Atmen, Gewicht von einem Bein aufs andere, das freie Bein nur auf dem Ballen, Kopf sieht sich um.
// - Gesten: Winken, Handy, Übergabe, Reden; die Arme blenden weich in die Geste und wieder heraus.
// Alles in Pixeln des Bogens (1/64 m) und in Bogenmaß; geschrieben werden nur Drehungen und die Position der Hüfte.

import { keyedRandom } from '../../core';
import { type BodyPose, type Quat, qSlerp } from './ragdoll';
import { hitPose, type Impact, isReaction, REACTION_SECONDS, reactionPose } from './reactions';
import { ankleHeight, FOOT, LEG, type Rig } from './rig';
import { FIGURE_DENSITY } from './sheet';
import type { GestureKind } from './types';

const TAU = Math.PI * 2;
const REACH = LEG.thigh + LEG.shin;
/** Ein Bein ist nie ganz durchgestreckt (ein Hauch weniger als die volle Länge). */
const SLACK = 0.992;
/** Drehung des Beckens und der Schultern gegeneinander beim Gehen (Bogenmaß). */
const PELVIS_YAW = 0.085;
const SHOULDER_YAW = 0.115;
/** Das freie Bein im Stand dreht den Fuß nach außen. */
const TOE_OUT = 0.18;
/** Der Körper legt in der Standphase etwas mehr Weg zurück als der Knöchel: ein Hauch Gleiten ist unsichtbar, ein
 *  kurzer Schritt kostet sonst zu schnelle Schritte (die Beine der Figur sind kurz). */
const SLIP = 1.06;

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;
const smooth = (t: number): number => {
  const x = clamp(t, 0, 1);
  return x * x * (3 - 2 * x);
};
const wrapAngle = (a: number): number => a - TAU * Math.round(a / TAU);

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

/** Kubischer Verlauf von p0 nach p1 mit den Steigungen m0 und m1 an den Enden (Anschluss an die Standphase ohne Knick). */
function hermite(p0: number, p1: number, m0: number, m1: number, u: number): number {
  const u2 = u * u;
  const u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * p0 + (u3 - 2 * u2 + u) * m0 + (-2 * u3 + 3 * u2) * p1 + (u3 - u2) * m1;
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
  [0.12, 0],
  [0.5, 0],
  [1, 0.6],
] as const;
/** … und über den Schwung: Spitze hängt, kommt hoch, die Zehen heben sich vor dem nächsten Aufsatz. */
const SWING_PITCH = [
  [0, 0.6],
  [0.28, 0.42],
  [0.68, 0],
  [1, -0.3],
] as const;

/** Anteil des Zyklus, in dem ein Fuß am Boden bleibt, über dem Tempo (m/s): Gehen ~0,62, Laufen unter 0,5 (Flugphase). */
const STANCE_BY_SPEED = [
  [0.4, 0.66],
  [1.4, 0.62],
  [2.0, 0.57],
  [2.7, 0.46],
  [3.6, 0.4],
  [5.5, 0.35],
] as const;
/** Wie tief die Hüfte im Doppelschritt sinken darf (Pixel); daraus folgt die Schrittlänge. */
const DROP_BY_SPEED = [
  [0.4, 3.4],
  [1.4, 5],
  [2.7, 6.6],
  [3.6, 8],
  [5.5, 9.5],
] as const;
/** Höhe des Fußes im Schwung (Pixel). */
const LIFT_BY_SPEED = [
  [0.4, 3],
  [1.4, 4.4],
  [2.4, 6],
  [3.4, 9.5],
  [5.5, 12],
] as const;

interface Gait {
  /** Zyklen pro Sekunde (ein Zyklus sind zwei Schritte). */
  rate: number;
  /** Anteil des Zyklus, in dem ein Fuß am Boden bleibt. */
  stance: number;
  /** Halber Weg, den der Knöchel in der Standphase relativ zur Hüfte zurücklegt (Pixel). */
  half: number;
  /** Weg des Körpers über dem Boden während einer Standphase (Pixel): Knöchelweg plus Abrollen. */
  travel: number;
  /** Höhe des Fußes im Schwung (Pixel). */
  lift: number;
  /** 0 = Gehen, 1 = Laufen. */
  run: number;
}

/** Wie weit der Knöchel bei dieser Fußneigung von seiner Lage bei flachem Fuß abweicht (Kontaktpunkt fest am Boden). */
function rollOffset(pitch: number): number {
  const s = Math.sin(pitch);
  return pitch < 0
    ? FOOT.heel * (Math.cos(pitch) - 1) + FOOT.sole * s
    : FOOT.toe * (1 - Math.cos(pitch)) + FOOT.sole * s;
}
const ROLL_SPAN = rollOffset(STANCE_PITCH[3][1]) - rollOffset(STANCE_PITCH[0][1]);

/**
 * Gang für ein Tempo (m/s im Raum der Figur). `step` ist der Schrittfaktor der Figur (Persönlichkeit, Alter),
 * `amp` blendet kleine Schritte beim Anfahren und Abbremsen ein.
 */
function gaitFor(speed: number, step: number, amp: number, pxPerMeter: number): Gait {
  const stance = curve(STANCE_BY_SPEED, speed);
  const drop = curve(DROP_BY_SPEED, speed);
  const half = Math.sqrt(REACH * REACH - (REACH - drop) ** 2) * step * amp;
  const travel = 2 * half + ROLL_SPAN;
  // Weg des Körpers pro Zyklus; daraus die Frequenz, damit der Fuß in der Standphase nicht rutscht.
  const stridePx = ((travel / stance) * SLIP) / 1;
  return {
    rate: (speed * pxPerMeter) / stridePx,
    stance,
    half,
    travel,
    lift: curve(LIFT_BY_SPEED, speed) * (0.55 + 0.45 * amp),
    run: smooth((speed - 1.9) / 1.3),
  };
}

/** Dauer eines Gangzyklus (zwei Schritte) in Sekunden bei diesem Tempo (m/s). */
export function cycleSeconds(speed: number): number {
  return 1 / gaitFor(speed, 1, stepAmount(speed), FIGURE_DENSITY).rate;
}

/** Kleine Schritte beim Anfahren: unter 1 m/s schrumpft die Schrittlänge, ab 1,2 m/s ist sie voll. */
function stepAmount(speed: number): number {
  return 0.42 + 0.58 * smooth((speed - 0.2) / 1.0);
}

interface FootPose {
  /** Knöchel nach vorn von der Hüfte aus gesehen. */
  z: number;
  /** Höhe des Knöchels über dem Boden. */
  y: number;
  /** Neigung des Fußes zur Welt, Spitze nach unten positiv. */
  pitch: number;
  /** Phase des Fußes: 0 bis 1 in der Standphase, darüber (bis 2) im Schwung, als Anteil. */
  swing: number;
}

const newFoot = (): FootPose => ({ z: 0, y: LEG.ankle, pitch: 0, swing: 0 });

/** Bahn eines Fußes im Gangzyklus. psi = Phase des Zyklus (0 = Ferse setzt auf), amount = wie sehr gegangen wird. */
function walkFoot(psi: number, gait: Gait, amount: number, out: FootPose): void {
  const { stance, travel } = gait;
  // Standphase: Der Kontaktpunkt (erst Ferse, dann Sohle, dann Ballen) steht fest; der Körper geht darüber hinweg.
  const stanceZ = (s: number): number => {
    const f0 = rollOffset(amount * curve(STANCE_PITCH, 0));
    const f1 = rollOffset(amount * curve(STANCE_PITCH, 1));
    return rollOffset(amount * curve(STANCE_PITCH, s)) - travel * (s - 0.5) - (f0 + f1) / 2;
  };
  let lift = 0;
  if (psi < stance) {
    const s = psi / stance;
    out.z = stanceZ(s);
    out.pitch = amount * curve(STANCE_PITCH, s);
    out.swing = 0;
  } else {
    const u = (psi - stance) / (1 - stance);
    const slope = (-travel / stance) * (1 - stance);
    out.z = hermite(stanceZ(1), stanceZ(0), slope, slope, u);
    out.pitch = amount * curve(SWING_PITCH, u);
    // Der Fuß hebt früh ab (Knie beugt in der ersten Hälfte am stärksten) und setzt weich auf.
    lift = gait.lift * Math.sin(Math.PI * Math.min(1, u ** 0.85)) ** 1.1;
    out.swing = u;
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

/** Knochen des Oberkörpers: Für sie gilt bei einer Haltung von außen ein eigenes Gewicht. */
const UPPER_BONES: ReadonlySet<string> = new Set(['spine', 'head', 'armL', 'armR', 'elbowL', 'elbowR']);

// ---------------------------------------------------------------------------------------------------- Bewegung

export interface MotionOptions {
  /** Haltung: wie weit der Oberkörper nach vorn hängt (Bogenmaß). Wächst mit dem Alter und kürzt auch die Schritte. */
  stoop?: number;
  /** Maßstab der Figur in der Welt (Standard 1): Das Tempo in m/s wird auf die Figur umgerechnet, damit die Füße nicht rutschen. */
  bodyScale?: number;
}

/** Fester Gangstil einer Figur: aus dem Schlüssel gewürfelt, nicht vom Zufall der Laufzeit abhängig. */
export interface GaitStyle {
  /** Schrittlänge (1 = Durchschnitt). */
  step: number;
  /** Armschwung. */
  arms: number;
  /** Hüftschwung und Wanken des Beckens. */
  sway: number;
  /** Zusätzliche Neigung des Oberkörpers (Bogenmaß). */
  lean: number;
  /** Wie viel das Knie im Schwung beugt und der Fuß abhebt. */
  lift: number;
  /** Atem und Zappeln im Stand. */
  idle: number;
}

/** Gangstil aus einem Zufallsstrom; `age` 0 (jung) bis 1 (sehr alt) kürzt die Schritte und dämpft Schwung. */
export function gaitStyleOf(rand: () => number, age: number): GaitStyle {
  const old = clamp(age, 0, 1);
  return {
    step: (0.93 + 0.14 * rand()) * (1 - 0.16 * old),
    arms: (0.7 + 0.6 * rand()) * (1 - 0.35 * old),
    sway: (0.75 + 0.6 * rand()) * (1 + 0.25 * old),
    lean: (rand() - 0.5) * 0.06,
    lift: (0.85 + 0.3 * rand()) * (1 - 0.25 * old),
    idle: 0.8 + 0.5 * rand(),
  };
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
  gesture(kind: GestureKind | null, seconds?: number, immediate?: boolean): void;
  /**
   * Der Kopf folgt einem Ziel: Drehung gegenüber der Blickrichtung des Körpers (Bogenmaß, Yaw positiv = zur linken Seite
   * der Figur, Pitch positiv = nach unten) und wie stark das gilt (0 bis 1). Mit Gewicht 0 sieht die Figur sich um wie sonst.
   */
  look(yaw: number, pitch: number, weight: number): void;
  /** Welche Geste gerade zu sehen ist (auch beim Ausblenden) und wie stark (0 bis 1). */
  readonly shown: { kind: GestureKind | null; weight: number };
  /** Körpersprache (Stimmung); gleitet weich hinüber. */
  setPosture(posture: Posture): void;
  /**
   * Blickrichtung des Körpers in der Welt (Yaw in Bogenmaß), jedes Bild vor `update` zu melden. Aus der Änderung
   * rechnet die Bewegung Drehen auf der Stelle (kleine Schritte); Sprünge über einen Viertelkreis gelten als Umsetzen.
   */
  setHeading(yaw: number): void;
  /** Der Gangstil dieser Figur (nur zum Ansehen). */
  readonly style: GaitStyle;
  /** Wucht und Richtung des letzten Treffers: formt die Geste `hit` (Kopf schnappt, Rumpf dreht, Arme rudern). */
  setImpact(impact: Impact | null): void;
  /** Geht in die Hocke (0 = aufrecht, 1 = tief). */
  setCrouch(amount: number): void;
  /**
   * Eine Haltung von außen (Fall, Liegen, Aufstehen): Drehung jedes Knochens und Ort der Hüfte; `weight` blendet gegen
   * die eigene Bewegung (1 = nur die Haltung). null gibt die Figur wieder frei.
   */
  setOverride(pose: BodyPose | null, weight?: number, upperWeight?: number): void;
  /** Tempo der Beine von außen (m/s, negativ = rückwärts); null = das Tempo, das `update` bekommt. */
  setDrive(speed: number | null): void;
}

export function createMotion(rig: Rig, rng: () => number, options: MotionOptions = {}): Motion {
  const { bones } = rig;
  const stoop = options.stoop ?? 0;
  const bodyScale = options.bodyScale ?? 1;
  const scale = 1 / FIGURE_DENSITY;
  const left = newFoot();
  const right = newFoot();
  const stepL = newFoot();
  const stepR = newFoot();
  const idleL = newFoot();
  const idleR = newFoot();
  const angles: LegAngles = { thigh: 0, flex: 0 };
  // Der Stil kommt aus einem eigenen Strom (ein Wert aus `rng` als Schlüssel), nicht aus dem Lauf des Zufalls danach.
  const style = gaitStyleOf(keyedRandom(`motion:${Math.floor(rng() * 1e9)}`), stoop / 0.14);

  let time = rng() * 30;
  let psi = rng();
  /** Wie sehr die Figur geht (0 = steht, 1 = geht). */
  let walk = 0;
  /** Wie sehr die Figur auf der Stelle dreht (kleine Schritte). */
  let turnStep = 0;
  let speed = 0;
  /** Gewicht auf dem linken (+1) oder rechten (−1) Bein, weich nachgezogen. */
  let lean = rng() < 0.5 ? -1 : 1;
  let leanGoal = lean;
  let untilShift = 2 + rng() * 5;

  // Drehung des Körpers (Blickrichtung in der Welt, ohne Sprünge), gemeldet über `setHeading`.
  let reported: number | null = null;
  let lastReported: number | null = null;
  let heading = 0;
  let turnRate = 0;
  /** Pro Fuß: Blickrichtung beim Aufsetzen (+ Vorhalt) und Fußdrehung beim Abheben, Phase im letzten Bild. */
  const planted = [0, 0];
  const liftYaw = [0, 0];
  const lastSwing = [0, 0];
  const footYaw = [0, 0];

  let lookYaw = 0;
  let lookPitch = 0;
  let lookWeight = 0;
  let impact: Impact | null = null;
  let drive: number | null = null;
  let crouchGoal = 0;
  let crouchNow = 0;
  let override: { pose: BodyPose; weight: number; upper: number } | null = null;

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

  /** Ein Schritt auf der Stelle (beim Drehen): Fuß hebt wenig ab und setzt wieder an derselben Stelle auf. */
  const spinFoot = (phase: number, out: FootPose): void => {
    const hold = 0.58;
    out.z = 1.2;
    if (phase < hold) {
      out.pitch = 0;
      out.y = ankleHeight(0);
      out.swing = 0;
      return;
    }
    const u = (phase - hold) / (1 - hold);
    const arc = Math.sin(Math.PI * u);
    out.pitch = 0.16 * arc;
    out.y = ankleHeight(out.pitch) + 2.8 * arc;
    out.swing = u;
  };

  return {
    shown,
    style,
    setPosture(next): void {
      postureGoal = next;
    },
    setImpact(next): void {
      impact = next;
    },
    setDrive(next): void {
      drive = next;
    },
    setCrouch(amount): void {
      crouchGoal = clamp(amount, 0, 1);
    },
    setOverride(pose, weight = 1, upperWeight = weight): void {
      override = pose ? { pose, weight: clamp(weight, 0, 1), upper: clamp(upperWeight, 0, 1) } : null;
    },
    setHeading(yaw): void {
      reported = yaw;
    },
    look(yaw, pitch, weight): void {
      lookYaw = yaw;
      lookPitch = pitch;
      lookWeight = clamp(weight, 0, 1);
    },
    gesture(kind, seconds, immediate): void {
      queued = null;
      if (kind && shown.kind && shown.kind !== kind && shown.weight > 0.05 && !immediate) {
        queued = { kind, seconds: seconds ?? GESTURE_SECONDS[kind] };
        gestureLeft = 0;
        return;
      }
      gesture = kind;
      gestureTime = 0;
      gestureLeft = kind ? (seconds ?? GESTURE_SECONDS[kind]) : 0;
      if (kind) shown.kind = kind;
    },
    update(dt, vIn): void {
      const v = drive ?? vIn;
      dt = Math.min(dt, 0.1);
      time += dt;
      speed += (v - speed) * Math.min(1, dt * 6);
      crouchNow += (crouchGoal - crouchNow) * Math.min(1, dt * 7);
      walk += ((Math.abs(v) > 0.12 ? 1 : 0) - walk) * Math.min(1, dt * 7);

      // Drehung des Körpers: Änderung der gemeldeten Blickrichtung, große Sprünge sind Umsetzen und zählen nicht.
      let rawRate = 0;
      if (reported !== null) {
        if (lastReported === null) {
          heading = reported;
          planted[0] = reported;
          planted[1] = reported;
        } else if (dt > 0) {
          const d = wrapAngle(reported - lastReported);
          if (Math.abs(d) < Math.PI / 2) {
            heading += d;
            rawRate = d / dt;
          } else {
            // Umgesetzt: die Füße stehen neu zum Körper.
            heading += d;
            planted[0] += d;
            planted[1] += d;
          }
        }
        lastReported = reported;
      }
      turnRate += (clamp(rawRate, -8, 8) - turnRate) * Math.min(1, dt * 9);

      // Negatives Tempo = rückwärts gehen (Taumeln): derselbe Gang, die Phase läuft zurück.
      const dirSign = speed < 0 ? -1 : 1;
      const localSpeed = Math.abs(speed) / bodyScale;
      const gait = gaitFor(Math.max(localSpeed, 0.2), style.step, stepAmount(localSpeed), FIGURE_DENSITY);
      const stepsInPlace = (1 - walk) * smooth((Math.abs(turnRate) - 0.45) / 0.8);
      turnStep += (stepsInPlace - turnStep) * Math.min(1, dt * 6);
      const spinRate = 0.85 + 0.22 * Math.min(Math.abs(turnRate), 4);
      psi =
        (((psi + dt * (Math.abs(speed) > 0.05 ? dirSign * gait.rate : turnStep > 0.05 ? spinRate : 0)) % 1) + 1) % 1;
      const g = smooth(walk);
      const run = gait.run * g;
      const breath = Math.sin(time * 1.7);
      const pk = 1 - Math.exp(-dt * 3);
      for (const key of Object.keys(posture) as (keyof Posture)[])
        posture[key] += (postureGoal[key] - posture[key]) * pk;

      // Gewicht verlagern: alle paar Sekunden aufs andere Bein.
      untilShift -= dt;
      if (untilShift <= 0) {
        leanGoal = -leanGoal;
        untilShift = (3.5 + rng() * 6) / style.idle;
      }
      lean += (leanGoal - lean) * Math.min(1, dt * 1.6);
      const freeL = (1 - lean) / 2;
      const freeR = (1 + lean) / 2;

      // Fußziele: Stehen, Schritte beim Drehen, Gehen; je nach `walk` und `turnStep` überblendet.
      walkFoot(psi, gait, g, left);
      walkFoot((psi + 0.5) % 1, gait, g, right);
      spinFoot(psi, stepL);
      spinFoot((psi + 0.5) % 1, stepR);
      idleL.z = 1.2 + 2.6 * freeL;
      idleL.pitch = 0.13 * freeL * freeL;
      idleL.y = ankleHeight(idleL.pitch);
      idleR.z = 1.2 + 2.6 * freeR;
      idleR.pitch = 0.13 * freeR * freeR;
      idleR.y = ankleHeight(idleR.pitch);
      const mix = (walkF: FootPose, stepF: FootPose, idleF: FootPose, out: FootPose): void => {
        const baseZ = lerp(idleF.z, stepF.z, turnStep);
        const baseY = lerp(idleF.y, stepF.y, turnStep);
        const baseP = lerp(idleF.pitch, stepF.pitch, turnStep);
        out.z = lerp(baseZ, walkF.z, g);
        out.y = lerp(baseY, walkF.y, g);
        out.pitch = lerp(baseP, walkF.pitch, g);
        out.swing = g > 0.5 ? walkF.swing : turnStep > 0.3 ? stepF.swing : 0;
      };
      mix(left, stepL, idleL, left);
      mix(right, stepR, idleR, right);

      // Fußdrehung beim Drehen und Kurven: Der Standfuß dreht gegen den Körper (bleibt in der Welt), im Schwung dreht
      // er mit einem kleinen Vorhalt in die neue Richtung.
      const lead = clamp(turnRate * 0.12, -0.5, 0.5);
      const feet = [left, right];
      for (let i = 0; i < 2; i++) {
        const f = feet[i];
        const stanceYaw = clamp(-(heading - planted[i]), -0.9, 0.9);
        if (f.swing > 0 && lastSwing[i] === 0) liftYaw[i] = footYaw[i];
        if (f.swing === 0 && lastSwing[i] > 0) planted[i] = heading + lead;
        footYaw[i] = f.swing > 0 ? lerp(liftYaw[i], lead, smooth(f.swing)) : stanceYaw;
        lastSwing[i] = f.swing;
      }
      // Die Füße liegen seitlich der Körpermitte: Dreht der Körper über dem Standfuß, wandert der Fuß in dessen Raum nach vorn bzw. hinten.
      const legX = bones.legL.position.x * FIGURE_DENSITY;
      left.z += legX * -footYaw[0];
      right.z += -legX * -footYaw[1];

      // Hüfte: Das Becken kippt zur Seite des Schwungbeins und wandert über das Standbein.
      const cycle = TAU * psi;
      const pace = Math.min(1, localSpeed / 1.4);
      const side = Math.cos(cycle - TAU * 0.3);
      const swing = Math.cos(cycle - 0.2);
      const sway = style.sway;
      const roll = g * (0.052 + 0.01 * run) * sway * side * pace + (1 - g) * 0.03 * lean;
      const hipX = g * 1.5 * sway * side * pace + (1 - g) * 1.0 * lean * style.idle;
      // Der Pivot jedes Beines hebt oder senkt sich mit dem Kippen des Beckens (Pixel).
      const pivotL = legX * Math.sin(roll);
      const pivotR = -legX * Math.sin(roll);

      // Hüfthöhe: so tief, dass beide Füße am Boden ihr Ziel erreichen; nie höher als gestreckt stehen.
      const bound = (f: FootPose, pivot: number): number =>
        f.y + SLACK * Math.sqrt(Math.max(1, REACH * REACH - f.z * f.z)) - pivot;
      const hipY = Math.min(softMin(bound(left, pivotL), bound(right, pivotR), 3), LEG.hip + 1) - crouchNow * 21;
      bones.hips.position.y = (hipY + (1 - walk) * posture.bounce * Math.abs(Math.sin(time * 4.2))) * scale;
      bones.hips.position.x = hipX * scale;

      // Seitlich: Die Beine neigen sich so, dass die Füße unter dem Körper bleiben, auch wenn Becken kippt und wandert.
      const legZ = (f: FootPose, pivot: number): number => -hipX / Math.max(20, hipY + pivot - f.y) - roll;
      const lz = legZ(left, pivotL);
      const rz = legZ(right, pivotR);
      const toeOut = (1 - g) * (1 - turnStep);
      solveLeg(left.z, left.y, hipY + pivotL, angles);
      bones.legL.rotation.set(-angles.thigh, 0, lz);
      bones.kneeL.rotation.set(angles.flex, 0, 0);
      bones.footL.rotation.set(
        left.pitch + angles.thigh - angles.flex,
        footYaw[0] + TOE_OUT * freeL * toeOut,
        -lz - roll,
      );
      solveLeg(right.z, right.y, hipY + pivotR, angles);
      bones.legR.rotation.set(-angles.thigh, 0, rz);
      bones.kneeR.rotation.set(angles.flex, 0, 0);
      bones.footR.rotation.set(
        right.pitch + angles.thigh - angles.flex,
        footYaw[1] - TOE_OUT * freeR * toeOut,
        -rz - roll,
      );

      // Becken und Oberkörper: Das Becken dreht mit dem Schwungbein nach vorn, die Schultern dagegen.
      const pelvisYaw = -g * PELVIS_YAW * sway * swing * pace;
      bones.hips.rotation.set(0, pelvisYaw, roll);
      const spineBase: Euler = [
        0.03 +
          stoop +
          style.lean +
          posture.spine +
          (0.02 * Math.min(localSpeed, 3) + 0.1 * run) * g +
          (1 - g) * breath * 0.007 * style.idle,
        g * (PELVIS_YAW + SHOULDER_YAW) * sway * swing * pace + (1 - g) * Math.sin(time * 0.4) * 0.03,
        -roll * 0.75,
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
      const pose: Pose = shown.kind
        ? shown.kind === 'hit' && impact
          ? hitPose(impact, gestureTime)
          : gesturePose(shown.kind, gestureTime)
        : {};
      const w = smooth(weight);

      // Arme: Der Arm schwingt aus der Schulter gegen das gleichseitige Bein, der Ellbogen läuft nach und beugt am
      // stärksten, wenn der Arm vorn ist; beim Laufen sind die Ellbogen rechtwinklig und der Schwung größer.
      const armAmp =
        (0.3 + 0.07 * Math.min(localSpeed, 3) + 0.3 * run) * g * style.arms * Math.min(1, 0.45 + 0.55 * pace);
      const cosL = Math.cos(cycle - 0.2);
      const cosR = -cosL;
      const idleArm = breath * 0.01 * style.idle;
      const flexBase = 0.3 + 0.9 * run;
      const flexSwing = (0.55 + 0.25 * run) * g * pace * style.arms;
      const lag = 0.75;
      const elbowLeft = flexBase + flexSwing * 0.5 * (1 - Math.cos(cycle - 0.2 - lag));
      const elbowRight = flexBase + 0.04 + flexSwing * 0.5 * (1 - Math.cos(cycle - 0.2 + Math.PI - lag));
      // Beim Gehen schwingen die Arme leicht nach innen (vor dem Körper) und beim Zurückschwingen nach außen.
      const cross = 0.05 * g * pace;
      euler('armL', [armAmp * cosL + idleArm + 0.07, 0, 0.09 + posture.armsOut + cross * cosL], pose, w);
      euler('armR', [armAmp * cosR - idleArm + 0.05, 0, -0.09 - posture.armsOut - cross * cosR], pose, w);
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
            style.lean * 0.5 -
            stoop * 0.55 -
            run * 0.1 +
            posture.head -
            posture.spine * 0.6 +
            (1 - g) * Math.sin(time * 0.29) * 0.06 * glance,
          -bodyYaw * 0.85 + (1 - g) * Math.sin(time * 0.37 + 1) * 0.35 * glance,
          -roll * 0.5 - spineBase[2] * 0.4,
        ],
        pose,
        w,
      );
      if (lookWeight > 0) {
        bones.head.rotation.y += lookYaw * 0.7 * lookWeight;
        bones.head.rotation.x += lookPitch * 0.8 * lookWeight;
        bones.spine.rotation.y += lookYaw * 0.3 * lookWeight;
      }
      if (override) {
        const w = override.weight;
        for (const id of Object.keys(override.pose.q) as (keyof BodyPose['q'])[]) {
          const bone = bones[id];
          const from = bone.quaternion;
          // Arme, Rumpf und Kopf können stärker gelten als Hüfte und Beine (Kampfstand im Gehen).
          const wb = UPPER_BONES.has(id) ? override.upper : w;
          if (wb <= 0) continue;
          const q: Quat = qSlerp([from.x, from.y, from.z, from.w], override.pose.q[id], wb);
          bone.quaternion.set(q[0], q[1], q[2], q[3]);
        }
        if (w <= 0) return;
        const h = override.pose.hips;
        bones.hips.position.set(
          lerp(bones.hips.position.x, h[0], w),
          lerp(bones.hips.position.y, h[1], w),
          lerp(bones.hips.position.z, h[2], w),
        );
      }
    },
  };
}
