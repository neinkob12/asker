// Fahrphysik des Spielerfahrzeugs (reine Mathematik ohne three.js, getestet): Autos, Fahrrad und E-Roller. Ein Fahrrad-
// modell mit Schräglauf: Das Fahrzeug hat Längstempo `u` und Quertempo `v` im eigenen Bezugssystem und eine Drehrate `r`.
// Gas, Bremse und Rückwärtsgang wirken längs, die Lenkung bestimmt die Sollrate (u · tan(Lenkwinkel) / Radstand), der
// Reifengriff zieht das Quertempo gegen null. Arcadig und griffig wie ein gutes Stadtauto:
//   - kräftige Beschleunigung aus dem Stand (läuft zum Höchsttempo hin aus), klare Bremse, Rollen ohne Gas;
//   - Lenkung nach Tempo: im Stand voller Einschlag, bei Tempo ruhiger; was die Reifen nicht halten, schiebt über die
//     Vorderräder nach außen (Untersteuern) und kostet Tempo;
//   - Handbremse (Leertaste): der Griff hinten fällt weich ab, das Heck bricht kontrolliert aus und fängt sich nach dem
//     Loslassen wieder;
//   - Rückwärtsgang erst, wenn man steht und die Bremse einen Augenblick hält;
//   - Unterschiede je Modell (Kleinwagen wendig, SUV und Lieferwagen träge); Rad und Roller mit eigenen Werten.
// Alle Stellschrauben stehen als Daten in `MODELS`. Daten-Koordinaten wie überall: x Osten, y Norden, `heading` in
// Bogenmaß (0 = Osten, gegen den Uhrzeigersinn). Lenken: positiv = nach links. Gerechnet wird in festen Schritten
// (DRIVE_STEP); das Bild interpoliert dazwischen (`carPose`, `bodyPose`).

import { turnToward } from '../life/chassis';
import type { VehicleKind } from '../life/traffic';
import { isTwoWheelerModel, TWO_WHEELER_SIZE } from '../world/twoWheelers';
import { type GroundFn, wheelBottom } from './contact';
import {
  type BodyMotion,
  copyBodyMotion,
  createBodyMotion,
  kickBody,
  type SuspensionSpec,
  stepBody,
  type WheelGround,
} from './suspension';

/** Fester Schritt der Fahrsimulation (Sekunden). */
export const DRIVE_STEP = 1 / 60;
/** Zeit, die man im Stand die Bremse halten muss, bis der Rückwärtsgang greift (Sekunden), und umgekehrt. */
export const REVERSE_DELAY = 0.28;
const FORWARD_DELAY = 0.12;
/** Unter diesem Tempo (m/s) gilt das Fahrzeug als stehend (für den Gangwechsel). */
const STILL = 0.6;
/** Rollwiderstand (m/s²) und Luftwiderstand (1/m): bremsen immer; dazu die Motorbremse ohne Gas. */
const ROLLING = 0.4;
const DRAG = 0.0008;
/** Zeitkonstanten (Sekunden): Einlenken, Zurückstellen, Drehrate. */
const STEER_IN = 0.1;
const STEER_OUT = 0.065;
/** Griff mit Handbremse: Zeit zum Verlieren und zum Wiedergewinnen (Sekunden). */
const GRIP_LOSE = 0.09;
const GRIP_REGAIN = 0.32;
/** So viel mehr dreht das Heck mit Handbremse (Anteil an der Sollrate) und so viel mehr Rate halten die Vorderreifen dann aus. */
const HANDBRAKE_YAW = 0.35;
const HANDBRAKE_YAW_LIMIT = 0.7;
/** Tempoverlust (m/s²), wenn die Lenkung mehr will, als die Reifen halten (Untersteuern). */
const UNDERSTEER_SCRUB = 3.4;
/** Ab diesem Tempo (m/s) wirkt die Handbremse voll. */
const HANDBRAKE_FULL_SPEED = 3;

export interface CarSpec {
  kind: VehicleKind;
  /** Name des Modells in den Fahrzeugdaten (klein, suv, bike …). */
  model: string;
  length: number;
  width: number;
  height: number;
  /** Abstand der Achsen (Meter). */
  wheelbase: number;
  /** Höchsttempo vorwärts und rückwärts (m/s). */
  topSpeed: number;
  reverseSpeed: number;
  /** Beschleunigung aus dem Stand (m/s²) und Bremsverzögerung (m/s²). */
  accel: number;
  brake: number;
  /** Wie schnell das Gas voll wirkt (Sekunden): Auto kurz, Fahrrad „tritt“ sich an. */
  throttleRise: number;
  /** Wie die Kraft zum Höchsttempo hin ausläuft: Exponent (2 = quadratisch). */
  powerExp: number;
  /** Größter Lenkwinkel bei Schritttempo (Bogenmaß) und das Tempo, bei dem er auf die Hälfte schrumpft (m/s). */
  maxSteer: number;
  steerSpeed: number;
  /** Größte Querbeschleunigung, die die Reifen halten (m/s²). */
  lateralGrip: number;
  /** Wie schnell das Quertempo abklingt (1/s). */
  sideDamp: number;
  /** Anteil des Quergriffs mit Handbremse (1 = die Handbremse lässt nicht rutschen: Rad, Roller) und Bremswirkung davon (m/s²). */
  slideGrip: number;
  handbrakeDecel: number;
  /** Zeitkonstante, mit der die Drehrate der Sollrate folgt (Sekunden). */
  yawFollow: number;
  /** Rad und Roller: lehnen sich in die Kurve statt zu rollen. */
  twoWheeled: boolean;
  /** Radradius (Meter) für das Drehen der Räder und Spurweite. */
  wheelRadius: number;
  track: number;
  /** Feder des Aufbaus. */
  suspension: SuspensionSpec;
}

const CAR_SPRINGS: SuspensionSpec = {
  heave: { w: 15, zeta: 0.72 },
  roll: { w: 9.5, zeta: 0.42 },
  pitch: { w: 9, zeta: 0.4 },
  rollPerLateral: 0.0085,
  rollMax: 0.085,
  pitchPerAccel: 0.0065,
  pitchMax: 0.065,
  terrainRoll: true,
};
const TWO_WHEEL_SPRINGS: SuspensionSpec = {
  heave: { w: 18, zeta: 0.8 },
  roll: { w: 11, zeta: 0.8 },
  pitch: { w: 12, zeta: 0.7 },
  // Das Zweirad lehnt sich in die Kurve: atan(Querbeschleunigung / g), hier näherungsweise linear.
  rollPerLateral: 0.07,
  rollMax: 0.42,
  pitchPerAccel: 0.004,
  pitchMax: 0.05,
  terrainRoll: false,
  rigid: true,
};

type Handling = Pick<
  CarSpec,
  | 'kind'
  | 'wheelbase'
  | 'topSpeed'
  | 'reverseSpeed'
  | 'accel'
  | 'brake'
  | 'throttleRise'
  | 'powerExp'
  | 'maxSteer'
  | 'steerSpeed'
  | 'lateralGrip'
  | 'sideDamp'
  | 'slideGrip'
  | 'handbrakeDecel'
  | 'yawFollow'
  | 'twoWheeled'
  | 'wheelRadius'
  | 'track'
  | 'suspension'
>;

/**
 * Fahreigenschaften je Modell (Namen wie in `vehicles.json`). Kleinwagen: wendig und spritzig; Kombi und Limousine:
 * ausgewogen; SUV: höher, schwerer, mehr Rollen; Lieferwagen: träge, großer Wendekreis, wenig Beschleunigung.
 */
export const MODELS: Readonly<Record<string, Handling>> = {
  klein: {
    kind: 'hatch',
    wheelbase: 2.45,
    topSpeed: 27,
    reverseSpeed: 8,
    accel: 5.1,
    brake: 8.6,
    throttleRise: 0.13,
    powerExp: 3,
    maxSteer: 0.68,
    steerSpeed: 13,
    lateralGrip: 13,
    sideDamp: 11,
    slideGrip: 0.13,
    handbrakeDecel: 4.6,
    yawFollow: 0.07,
    twoWheeled: false,
    wheelRadius: 0.29,
    track: 1.5,
    suspension: CAR_SPRINGS,
  },
  kombi: {
    kind: 'sedan',
    wheelbase: 2.75,
    topSpeed: 28,
    reverseSpeed: 8,
    accel: 4.5,
    brake: 8.4,
    throttleRise: 0.15,
    powerExp: 3,
    maxSteer: 0.64,
    steerSpeed: 13,
    lateralGrip: 12,
    sideDamp: 10,
    slideGrip: 0.14,
    handbrakeDecel: 4.4,
    yawFollow: 0.08,
    twoWheeled: false,
    wheelRadius: 0.32,
    track: 1.55,
    suspension: CAR_SPRINGS,
  },
  limousine: {
    kind: 'sedan',
    wheelbase: 2.8,
    topSpeed: 29,
    reverseSpeed: 8,
    accel: 4.7,
    brake: 8.4,
    throttleRise: 0.15,
    powerExp: 3,
    maxSteer: 0.64,
    steerSpeed: 13,
    lateralGrip: 12,
    sideDamp: 10,
    slideGrip: 0.14,
    handbrakeDecel: 4.4,
    yawFollow: 0.08,
    twoWheeled: false,
    wheelRadius: 0.32,
    track: 1.56,
    suspension: CAR_SPRINGS,
  },
  suv: {
    kind: 'sedan',
    wheelbase: 2.85,
    topSpeed: 27,
    reverseSpeed: 7,
    accel: 4.0,
    brake: 7.9,
    throttleRise: 0.18,
    powerExp: 3,
    maxSteer: 0.6,
    steerSpeed: 12,
    lateralGrip: 10.5,
    sideDamp: 9,
    slideGrip: 0.17,
    handbrakeDecel: 4.0,
    yawFollow: 0.1,
    twoWheeled: false,
    wheelRadius: 0.37,
    track: 1.62,
    suspension: { ...CAR_SPRINGS, rollPerLateral: 0.0115, rollMax: 0.1, pitchPerAccel: 0.0075 },
  },
  van: {
    kind: 'van',
    wheelbase: 3.4,
    topSpeed: 23,
    reverseSpeed: 6,
    accel: 3.1,
    brake: 7.0,
    throttleRise: 0.22,
    powerExp: 3,
    maxSteer: 0.56,
    steerSpeed: 11,
    lateralGrip: 8.5,
    sideDamp: 8,
    slideGrip: 0.2,
    handbrakeDecel: 3.6,
    yawFollow: 0.12,
    twoWheeled: false,
    wheelRadius: 0.34,
    track: 1.7,
    suspension: {
      ...CAR_SPRINGS,
      rollPerLateral: 0.0125,
      rollMax: 0.11,
      pitchPerAccel: 0.009,
      heave: { w: 13, zeta: 0.65 },
    },
  },
  taxi: {
    kind: 'taxi',
    wheelbase: 2.8,
    topSpeed: 29,
    reverseSpeed: 8,
    accel: 4.6,
    brake: 8.4,
    throttleRise: 0.15,
    powerExp: 3,
    maxSteer: 0.64,
    steerSpeed: 13,
    lateralGrip: 12,
    sideDamp: 10,
    slideGrip: 0.14,
    handbrakeDecel: 4.4,
    yawFollow: 0.08,
    twoWheeled: false,
    wheelRadius: 0.32,
    track: 1.56,
    suspension: CAR_SPRINGS,
  },
  // Fahrrad: tritt sich weich an (Gas steigt über eine halbe Sekunde), bis etwa 25 km/h, sehr wendig, Bremse mäßig.
  bike: {
    kind: 'bike',
    wheelbase: 1.05,
    topSpeed: 7,
    reverseSpeed: 1.3,
    accel: 2.1,
    brake: 4.8,
    throttleRise: 0.5,
    powerExp: 3,
    maxSteer: 0.8,
    steerSpeed: 4.5,
    lateralGrip: 6,
    sideDamp: 9,
    slideGrip: 1,
    handbrakeDecel: 3,
    yawFollow: 0.08,
    twoWheeled: true,
    wheelRadius: 0.34,
    track: 0.3,
    suspension: TWO_WHEEL_SPRINGS,
  },
  // E-Roller: sofort Zug vom Motor, bis etwa 20 km/h, kleine Räder, noch wendiger.
  escooter: {
    kind: 'escooter',
    wheelbase: 0.95,
    topSpeed: 5.6,
    reverseSpeed: 1,
    accel: 2.5,
    brake: 4.5,
    throttleRise: 0.22,
    powerExp: 3,
    maxSteer: 0.85,
    steerSpeed: 4,
    lateralGrip: 5.5,
    sideDamp: 9,
    slideGrip: 1,
    handbrakeDecel: 2.6,
    yawFollow: 0.07,
    twoWheeled: true,
    wheelRadius: 0.13,
    track: 0.25,
    suspension: TWO_WHEEL_SPRINGS,
  },
};

/** Welches Verkehrsfahrzeug zu welchem Modell der geparkten Autos gehört (für den Verkehr). */
export const KIND_OF_MODEL: Readonly<Record<string, VehicleKind>> = {
  klein: 'hatch',
  kombi: 'sedan',
  limousine: 'sedan',
  suv: 'sedan',
  van: 'van',
  taxi: 'taxi',
  bike: 'bike',
  escooter: 'escooter',
};

/** Ist das ein Zweirad? */
export const isTwoWheeler = isTwoWheelerModel;

/** Standardmodell je Verkehrsart (für Tests und Aufrufer, die nur die Art kennen). */
const DEFAULT_MODEL: Readonly<Record<VehicleKind, string>> = {
  hatch: 'klein',
  sedan: 'limousine',
  van: 'van',
  taxi: 'taxi',
  bike: 'bike',
  escooter: 'escooter',
};

const CAR_SIZE: Readonly<Record<string, { length: number; width: number; height: number }>> = {
  klein: { length: 3.9, width: 1.74, height: 1.47 },
  kombi: { length: 4.65, width: 1.8, height: 1.47 },
  limousine: { length: 4.7, width: 1.82, height: 1.44 },
  suv: { length: 4.5, width: 1.86, height: 1.66 },
  van: { length: 5.4, width: 2.0, height: 2.38 },
  taxi: { length: 4.7, width: 1.82, height: 1.44 },
};

/** Fahreigenschaften eines Modells; `size` überschreibt die Maße (sonst die Standardmaße des Modells). */
export function specForModel(model: string, size?: { length: number; width: number; height: number }): CarSpec {
  const handling = MODELS[model] ?? MODELS.klein;
  const base = size ?? TWO_WHEELER_SIZE[model] ?? CAR_SIZE[model] ?? CAR_SIZE.klein;
  return {
    ...handling,
    model: MODELS[model] ? model : 'klein',
    length: base.length,
    width: base.width,
    height: base.height,
  };
}

/** Fahreigenschaften eines Fahrzeugs der Art `kind` (Standardmodell der Art). */
export function carSpecFor(kind: VehicleKind, height?: number): CarSpec {
  const spec = specForModel(DEFAULT_MODEL[kind]);
  return height === undefined ? spec : { ...spec, height };
}

export interface DriveInput {
  /** Gas (0 bis 1), Bremse und Rückwärts (0 bis 1), Lenken (−1 rechts bis 1 links), Handbremse. */
  throttle: number;
  brake: number;
  steer: number;
  handbrake: boolean;
}

export const NO_INPUT: DriveInput = { throttle: 0, brake: 0, steer: 0, handbrake: false };

export interface CarState {
  x: number;
  y: number;
  heading: number;
  /** Tempo längs (vorwärts positiv) und quer (links positiv) im Bezugssystem des Fahrzeugs, m/s. */
  u: number;
  v: number;
  /** Drehrate (rad/s, links herum positiv) und Lenkwinkel der Vorderräder (rad, links positiv). */
  r: number;
  steer: number;
  /** Längsbeschleunigung des letzten Schritts (m/s², Bremsen negativ) und Querbeschleunigung (m/s²), fürs Neigen. */
  accel: number;
  lateral: number;
  /** Eingelegter Gang: 1 vorwärts, −1 rückwärts, und wie lange der Wechsel schon gehalten wird (Sekunden). */
  gear: 1 | -1;
  shiftWait: number;
  /** Gas und Bremse nach dem Glätten (0 bis 1) und Griff der Hinterreifen (1 voll, 0 rutscht). */
  thr: number;
  brk: number;
  grip: number;
  /** Drehwinkel der Räder (rad, wächst beim Vorwärtsfahren). */
  wheelSpin: number;
}

export function createCarState(x: number, y: number, heading: number, speed = 0): CarState {
  return {
    x,
    y,
    heading,
    u: speed,
    v: 0,
    r: 0,
    steer: 0,
    accel: 0,
    lateral: 0,
    gear: speed < -STILL ? -1 : 1,
    shiftWait: 0,
    thr: 0,
    brk: 0,
    grip: 1,
    wheelSpin: 0,
  };
}

/** Weicher Anteil für dt bei Zeitkonstante tau. */
const blend = (dt: number, tau: number): number => 1 - Math.exp(-dt / tau);
const clamp = (x: number, lo: number, hi: number): number => Math.max(lo, Math.min(hi, x));
const finite = (x: number): number => (Number.isFinite(x) ? x : 0);

/** Zieht `amount` vom Betrag ab, ohne über null hinauszuschießen. */
const towardZero = (value: number, amount: number): number =>
  Math.abs(value) <= amount ? 0 : value - Math.sign(value) * amount;

/** Größter Lenkwinkel bei Tempo `speed`: voller Anschlag im Schritttempo, bei Tempo schrumpft er. */
export function steerLimit(spec: CarSpec, speed: number): number {
  return spec.maxSteer / (1 + (speed / spec.steerSpeed) ** 2);
}

/** Ein Schritt von `dt` Sekunden (nur der feste Schritt ist getestet; kleiner oder größer geht auch). */
export function stepCar(s: CarState, spec: CarSpec, input: DriveInput, dt: number): void {
  if (!(dt > 0)) return;
  const throttle = clamp(finite(input.throttle), 0, 1);
  const brake = clamp(finite(input.brake), 0, 1);
  const steerIn = clamp(finite(input.steer), -1, 1);
  const uBefore = s.u;

  // ---- Gang: Rückwärts erst im Stand und nach kurzem Halten der Bremse (und zurück mit Gas).
  const still = Math.abs(s.u) < STILL;
  if (s.gear > 0) {
    if (still && brake > 0 && throttle === 0) {
      s.shiftWait += dt;
      if (s.shiftWait >= REVERSE_DELAY) {
        s.gear = -1;
        s.shiftWait = 0;
      }
    } else s.shiftWait = 0;
    if (s.u < -1.5) s.gear = -1;
  } else {
    if (still && throttle > 0 && brake === 0) {
      s.shiftWait += dt;
      if (s.shiftWait >= FORWARD_DELAY) {
        s.gear = 1;
        s.shiftWait = 0;
      }
    } else s.shiftWait = 0;
    if (s.u > 1.5) s.gear = 1;
  }
  // Was treibt an, was bremst: Im Rückwärtsgang tauschen Gas und Bremse die Rolle.
  const drive = s.gear > 0 ? throttle : brake;
  const against = s.gear > 0 ? brake : throttle;
  s.thr += (drive - s.thr) * blend(dt, drive > s.thr ? spec.throttleRise : 0.07);
  s.brk += (against - s.brk) * blend(dt, 0.06);

  // ---- Längs: Antrieb (läuft zum Höchsttempo aus), Bremse, Handbremse, Widerstand.
  const along = s.u * s.gear;
  if (s.thr > 0.001) {
    if (along >= -0.3) {
      const top = s.gear > 0 ? spec.topSpeed : spec.reverseSpeed;
      const fade = clamp(1 - (Math.max(along, 0) / top) ** spec.powerExp, 0, 1);
      s.u += s.gear * spec.accel * (s.gear > 0 ? 1 : 0.6) * s.thr * fade * dt;
    } else {
      // Der Antrieb will gegen die Fahrt: bremsen.
      s.u = towardZero(s.u, spec.brake * s.thr * dt);
    }
  }
  let slow = DRAG * s.u * s.u;
  if (s.brk > 0.001 && Math.abs(s.u) > 0.05) slow += spec.brake * s.brk;
  if (input.handbrake) slow += spec.handbrakeDecel * Math.min(1, Math.abs(s.u) / HANDBRAKE_FULL_SPEED);
  // Ohne Gas rollt es mit Motorbremse aus; mit Gas bleibt nur der Rollwiderstand.
  slow += drive < 0.05 ? ROLLING + (Math.abs(s.u) > 2 ? 0.55 : 0.2) : ROLLING * 0.4;
  s.u = towardZero(s.u, slow * dt);
  s.u = clamp(s.u, -spec.reverseSpeed, spec.topSpeed);

  // ---- Lenkung: weich ein, weich zurück; der Anschlag schrumpft mit dem Tempo.
  const speed = Math.abs(s.u);
  const limit = steerLimit(spec, speed);
  const target = steerIn * limit;
  const rate = steerIn === 0 || Math.sign(steerIn) !== Math.sign(s.steer) ? STEER_OUT : STEER_IN;
  s.steer += (target - s.steer) * blend(dt, rate);
  s.steer = clamp(s.steer, -spec.maxSteer, spec.maxSteer);

  // ---- Griff hinten: Handbremse lässt ihn weich fallen, danach kommt er weich zurück.
  const gripGoal = input.handbrake && !spec.twoWheeled ? 0 : 1;
  s.grip += (gripGoal - s.grip) * blend(dt, gripGoal < s.grip ? GRIP_LOSE : GRIP_REGAIN);
  const loose = (1 - s.grip) * Math.min(1, speed / HANDBRAKE_FULL_SPEED);

  // ---- Drehen: Sollrate aus Lenkwinkel, begrenzt durch das, was die Reifen halten (Untersteuern).
  let wanted = (s.u * Math.tan(s.steer)) / spec.wheelbase;
  wanted *= 1 + HANDBRAKE_YAW * loose;
  const rLimit = (spec.lateralGrip * (1 + HANDBRAKE_YAW_LIMIT * loose)) / Math.max(2, speed);
  const ratio = Math.abs(wanted) / rLimit;
  if (ratio > 1) {
    wanted = Math.sign(wanted) * rLimit;
    // Die Vorderräder schieben: Tempo geht verloren, je mehr die Lenkung über der Grenze liegt.
    s.u = towardZero(s.u, Math.min(1, ratio - 1) * UNDERSTEER_SCRUB * dt);
  }
  s.r += (wanted - s.r) * blend(dt, spec.yawFollow);
  // Bezugssystem dreht sich: Längstempo wird zu Quertempo (und zurück); der Griff zieht das Quertempo gegen null.
  s.v -= s.u * s.r * dt;
  s.u += s.v * s.r * dt;
  const damp = spec.sideDamp * (spec.slideGrip + (1 - spec.slideGrip) * s.grip);
  s.v *= Math.exp(-damp * dt);

  // ---- Bewegen (Mitte des Schritts für die Richtung, das hält Kurven rund).
  const mid = s.heading + (s.r * dt) / 2;
  const c = Math.cos(mid);
  const sn = Math.sin(mid);
  s.x += (s.u * c - s.v * sn) * dt;
  s.y += (s.u * sn + s.v * c) * dt;
  s.heading += s.r * dt;
  s.accel = (s.u - uBefore) / dt;
  s.lateral = s.u * s.r;
  s.wheelSpin += (s.u / spec.wheelRadius) * dt;
}

/** Tempo in Weltkoordinaten (m/s). */
export function worldVelocity(s: CarState): { vx: number; vy: number } {
  const c = Math.cos(s.heading);
  const sn = Math.sin(s.heading);
  return { vx: s.u * c - s.v * sn, vy: s.u * sn + s.v * c };
}

/** Setzt das Tempo aus Weltkoordinaten (nach einem Stoß). */
export function setWorldVelocity(s: CarState, vx: number, vy: number): void {
  const c = Math.cos(s.heading);
  const sn = Math.sin(s.heading);
  s.u = vx * c + vy * sn;
  s.v = -vx * sn + vy * c;
}

/** Gesamttempo (m/s). */
export const speedOf = (s: CarState): number => Math.hypot(s.u, s.v);

/** Schräglauf: Winkel zwischen Fahrtrichtung und Blickrichtung des Fahrzeugs (rad). */
export const slipOf = (s: CarState): number => (Math.abs(s.u) < 1 ? 0 : Math.atan2(s.v, Math.abs(s.u)));

// ------------------------------------------------------------------------------------ fester Schritt und Bild

export interface Pose {
  x: number;
  y: number;
  heading: number;
}

/** Aufbau fürs Bild: Höhe, Rollen, Nicken und Drehwinkel der Räder (interpoliert). */
export interface BodyPose {
  lift: number;
  roll: number;
  pitch: number;
  wheelSpin: number;
  steer: number;
}

export interface CarSim {
  state: CarState;
  /** Lage vor dem letzten Schritt (für die Interpolation). */
  prev: Pose;
  /** Aufbau auf den Federn und sein Stand vor dem letzten Schritt. */
  body: BodyMotion;
  prevBody: BodyMotion;
  prevSpin: number;
  prevSteer: number;
  /** Zeit, die seit dem letzten Schritt vergangen ist (0 bis DRIVE_STEP). */
  acc: number;
}

export function createCarSim(state: CarState, ground = 0): CarSim {
  return {
    state,
    prev: { x: state.x, y: state.y, heading: state.heading },
    body: createBodyMotion(ground),
    prevBody: createBodyMotion(ground),
    prevSpin: state.wheelSpin,
    prevSteer: state.steer,
    acc: 0,
  };
}

export type { GroundFn };

const wheelGround = (s: CarState, spec: CarSpec, ground: GroundFn, out: WheelGround): WheelGround => {
  const c = Math.cos(s.heading);
  const sn = Math.sin(s.heading);
  const a = spec.wheelbase / 2;
  // Zweiräder rollen auf einer Linie; ihre „Spur“ ist nur das Maß der Gabel.
  const b = spec.suspension.rigid ? 0 : spec.track / 2;
  const r = spec.wheelRadius;
  // Vorn/hinten entlang der Fahrtrichtung, links = 90° gegen den Uhrzeigersinn; Höhe der Radunterkante (siehe contact.ts).
  const at = (f: number, l: number) => wheelBottom(ground, s.x + c * f - sn * l, s.y + sn * f + c * l, s.heading, r);
  out.fl = at(a, b);
  out.fr = at(a, -b);
  out.rl = at(-a, b);
  out.rr = at(-a, -b);
  return out;
};

const wheels: WheelGround = { fl: 0, fr: 0, rl: 0, rr: 0 };

/**
 * Rechnet `dt` Sekunden in festen Schritten. `afterStep` läuft nach jedem Schritt (Kollision) und darf den Zustand
 * ändern. `ground` gibt die Bodenhöhe (für den Aufbau auf den Federn). Gibt zurück, wie viele Schritte es waren.
 */
export function advanceCar(
  sim: CarSim,
  spec: CarSpec,
  input: DriveInput,
  dt: number,
  afterStep?: (state: CarState) => void,
  ground?: GroundFn,
): number {
  sim.acc += Math.min(dt, 0.1);
  let steps = 0;
  while (sim.acc >= DRIVE_STEP) {
    sim.acc -= DRIVE_STEP;
    sim.prev.x = sim.state.x;
    sim.prev.y = sim.state.y;
    sim.prev.heading = sim.state.heading;
    sim.prevSpin = sim.state.wheelSpin;
    sim.prevSteer = sim.state.steer;
    copyBodyMotion(sim.body, sim.prevBody);
    stepCar(sim.state, spec, input, DRIVE_STEP);
    afterStep?.(sim.state);
    if (ground) wheelGround(sim.state, spec, ground, wheels);
    else wheels.fl = wheels.fr = wheels.rl = wheels.rr = 0;
    stepBody(
      sim.body,
      spec.suspension,
      wheels,
      spec.track,
      spec.wheelbase,
      sim.state.accel,
      sim.state.lateral,
      DRIVE_STEP,
    );
    steps++;
  }
  return steps;
}

/** Ein Stoß (Aufprall): lässt den Aufbau nachfedern. */
export function bump(sim: CarSim, strength: number, side: number): void {
  kickBody(sim.body, strength, side);
}

/** Lage fürs Bild: zwischen dem letzten und dem jetzigen Schritt. */
export function carPose(sim: CarSim, out: Pose = { x: 0, y: 0, heading: 0 }): Pose {
  const k = clamp(sim.acc / DRIVE_STEP, 0, 1);
  out.x = sim.prev.x + (sim.state.x - sim.prev.x) * k;
  out.y = sim.prev.y + (sim.state.y - sim.prev.y) * k;
  out.heading = sim.prev.heading + turnToward(sim.prev.heading, sim.state.heading) * k;
  return out;
}

/** Aufbau fürs Bild, ebenso interpoliert. */
export function bodyPose(
  sim: CarSim,
  out: BodyPose = { lift: 0, roll: 0, pitch: 0, wheelSpin: 0, steer: 0 },
): BodyPose {
  const k = clamp(sim.acc / DRIVE_STEP, 0, 1);
  out.lift = sim.prevBody.z + (sim.body.z - sim.prevBody.z) * k;
  out.roll = sim.prevBody.roll + (sim.body.roll - sim.prevBody.roll) * k;
  out.pitch = sim.prevBody.pitch + (sim.body.pitch - sim.prevBody.pitch) * k;
  out.wheelSpin = sim.prevSpin + (sim.state.wheelSpin - sim.prevSpin) * k;
  out.steer = sim.prevSteer + (sim.state.steer - sim.prevSteer) * k;
  return out;
}
