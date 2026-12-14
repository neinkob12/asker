// Fahrphysik des Spielerautos (reine Mathematik ohne three.js, getestet). Ein Fahrradmodell mit Schräglauf: Das Auto
// hat Längstempo `u` und Quertempo `v` im eigenen Bezugssystem und eine Drehrate `r`. Gas und Bremse wirken längs, die
// Lenkung bestimmt die Sollrate (u · tan(Lenkwinkel) / Radstand), und der Reifengriff zieht das Quertempo gegen null.
// Mit angezogener Handbremse lässt der Griff hinten nach: Das Heck rutscht, ohne dass das Auto wegdreht wie ein Kreisel.
//
// Daten-Koordinaten wie überall: x Osten, y Norden, `heading` in Bogenmaß (0 = Osten, gegen den Uhrzeigersinn). Lenken:
// positiv = nach links. Gerechnet wird in festen Schritten (DRIVE_STEP); das Bild interpoliert dazwischen (`carPose`),
// so läuft die Bewegung bei jeder Bildrate gleichmäßig.

import { turnToward } from '../life/chassis';
import { VEHICLE_SPECS, type VehicleKind } from '../life/traffic';

/** Fester Schritt der Fahrsimulation (Sekunden). */
export const DRIVE_STEP = 1 / 60;
/** Höchsttempo des Spielerautos im Verhältnis zum Höchsttempo des Verkehrs (der fährt Stadttempo). */
export const TOP_SPEED_FACTOR = 1.9;
/** Rollwiderstand (m/s²) und Luftwiderstand (1/m): bremsen, wenn niemand Gas gibt. */
const ROLLING = 0.45;
const DRAG = 0.0016;
/** Verzögerung durch die Handbremse (m/s²) und Griff der Reifen mit Handbremse (1/s; sonst `lateralGrip`). */
const HANDBRAKE_DECEL = 4.2;
const GRIP_HANDBRAKE = 1.5;
/** Mit Handbremse dreht das Heck stärker herum (Anteil mehr an der Sollrate). */
const HANDBRAKE_YAW = 0.5;
/** Zeitkonstanten (Sekunden): Einlenken, Zurückstellen, Drehrate. */
const STEER_IN = 0.11;
const STEER_OUT = 0.07;
const YAW_FOLLOW = 0.07;

export interface CarSpec {
  kind: VehicleKind;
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
  /** Größter Lenkwinkel bei langsamer Fahrt (Bogenmaß) und größte Querbeschleunigung, die die Reifen halten (m/s²). */
  maxSteer: number;
  lateralGrip: number;
}

/** Fahreigenschaften je Art; Höchsttempo und Maße kommen aus dem Verkehr (`VEHICLE_SPECS`). */
const HANDLING: Readonly<
  Record<
    'hatch' | 'sedan' | 'van' | 'taxi',
    { accel: number; brake: number; maxSteer: number; grip: number; wheelbase: number }
  >
> = {
  hatch: { accel: 4.6, brake: 9.5, maxSteer: 0.62, grip: 9.5, wheelbase: 2.45 },
  sedan: { accel: 4.2, brake: 9, maxSteer: 0.58, grip: 9, wheelbase: 2.8 },
  van: { accel: 2.9, brake: 7.5, maxSteer: 0.55, grip: 7.2, wheelbase: 3.3 },
  taxi: { accel: 4.0, brake: 9, maxSteer: 0.58, grip: 9, wheelbase: 2.8 },
};

/** Welches Verkehrsfahrzeug zu welchem Modell der geparkten Autos gehört (für Maße und Fahreigenschaften). */
export const KIND_OF_MODEL: Readonly<Record<string, VehicleKind>> = {
  klein: 'hatch',
  kombi: 'sedan',
  limousine: 'sedan',
  suv: 'sedan',
  van: 'van',
  taxi: 'taxi',
};

/** Fahreigenschaften eines Autos der Art `kind` (Räder und Roller fährt der Spieler nicht). */
export function carSpecFor(kind: VehicleKind, height = 1.5): CarSpec {
  const base = VEHICLE_SPECS[kind];
  const h = HANDLING[kind === 'bike' || kind === 'escooter' ? 'hatch' : kind];
  return {
    kind,
    length: base.length,
    width: base.width,
    height,
    wheelbase: h.wheelbase,
    topSpeed: base.max * TOP_SPEED_FACTOR,
    reverseSpeed: 5.5,
    accel: h.accel,
    brake: h.brake,
    maxSteer: h.maxSteer,
    lateralGrip: h.grip,
  };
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
  /** Tempo längs (vorwärts positiv) und quer (links positiv) im Bezugssystem des Autos, m/s. */
  u: number;
  v: number;
  /** Drehrate (rad/s, links herum positiv) und Lenkwinkel der Vorderräder (rad, links positiv). */
  r: number;
  steer: number;
  /** Längsbeschleunigung des letzten Schritts (m/s², Bremsen negativ) und Querbeschleunigung (m/s²), fürs Neigen. */
  accel: number;
  lateral: number;
}

export function createCarState(x: number, y: number, heading: number, speed = 0): CarState {
  return { x, y, heading, u: speed, v: 0, r: 0, steer: 0, accel: 0, lateral: 0 };
}

/** Weicher Anteil für dt bei Zeitkonstante tau. */
const blend = (dt: number, tau: number): number => 1 - Math.exp(-dt / tau);
const clamp = (x: number, lo: number, hi: number): number => Math.max(lo, Math.min(hi, x));

/** Größter Lenkwinkel bei Tempo `speed`: was die Reifen an Querbeschleunigung halten, nie mehr als der Anschlag. */
export function steerLimit(spec: CarSpec, speed: number, handbrake = false): number {
  const grip = handbrake ? spec.lateralGrip * 1.7 : spec.lateralGrip;
  const byGrip = Math.atan((grip * spec.wheelbase) / Math.max(1, speed * speed));
  return Math.min(spec.maxSteer, byGrip);
}

/** Ein Schritt von `dt` Sekunden (nur der feste Schritt ist getestet; kleiner oder größer geht auch). */
export function stepCar(s: CarState, spec: CarSpec, input: DriveInput, dt: number): void {
  if (!(dt > 0)) return;
  const throttle = clamp(Number.isFinite(input.throttle) ? input.throttle : 0, 0, 1);
  const brake = clamp(Number.isFinite(input.brake) ? input.brake : 0, 0, 1);
  const steerIn = clamp(Number.isFinite(input.steer) ? input.steer : 0, -1, 1);
  const uBefore = s.u;

  // ---- Längs: Antrieb, Bremse, Rückwärts, Widerstand.
  let a = 0;
  if (throttle > 0) {
    // Vorwärts läuft die Kraft in den letzten 15 % zum Höchsttempo aus; wer rückwärts rollt, bremst erst.
    a +=
      s.u >= -0.3
        ? spec.accel * throttle * clamp((spec.topSpeed - s.u) / (0.15 * spec.topSpeed), 0, 1)
        : spec.brake * throttle;
  }
  if (brake > 0) {
    if (s.u > 0.3) a -= spec.brake * brake;
    else a -= spec.accel * 0.65 * brake * Math.max(0, 1 + s.u / spec.reverseSpeed);
  }
  if (input.handbrake) a -= Math.sign(s.u) * HANDBRAKE_DECEL * Math.min(1, Math.abs(s.u));
  s.u += a * dt;
  // Widerstand zieht gegen null, ohne darüber hinaus zu schieben.
  const resist = (ROLLING + DRAG * s.u * s.u) * dt;
  if (throttle === 0 && brake === 0) {
    if (Math.abs(s.u) <= resist) s.u = 0;
    else s.u -= Math.sign(s.u) * resist;
  } else {
    s.u -= Math.sign(s.u) * Math.min(Math.abs(s.u), DRAG * s.u * s.u * dt);
  }
  s.u = clamp(s.u, -spec.reverseSpeed, spec.topSpeed);

  // ---- Lenkung: weich ein, weich zurück, nie mehr, als die Reifen bei dem Tempo halten.
  const limit = steerLimit(spec, Math.abs(s.u), input.handbrake);
  const target = steerIn * limit;
  const rate = steerIn === 0 || Math.sign(steerIn) !== Math.sign(s.steer) ? STEER_OUT : STEER_IN;
  s.steer += (target - s.steer) * blend(dt, rate);
  s.steer = clamp(s.steer, -limit, limit);

  // ---- Drehen und Rutschen.
  let wanted = (s.u * Math.tan(s.steer)) / spec.wheelbase;
  if (input.handbrake && Math.abs(s.u) > 3) wanted *= 1 + HANDBRAKE_YAW;
  s.r += (wanted - s.r) * blend(dt, YAW_FOLLOW);
  // Bezugssystem dreht sich: Längstempo wird zu Quertempo (und zurück); der Griff zieht das Quertempo gegen null.
  s.v -= s.u * s.r * dt;
  s.u += s.v * s.r * dt;
  s.v *= Math.exp(-(input.handbrake ? GRIP_HANDBRAKE : spec.lateralGrip) * dt);

  // ---- Bewegen (Mitte des Schritts für die Richtung, das hält Kurven rund).
  const mid = s.heading + (s.r * dt) / 2;
  const c = Math.cos(mid);
  const sn = Math.sin(mid);
  s.x += (s.u * c - s.v * sn) * dt;
  s.y += (s.u * sn + s.v * c) * dt;
  s.heading += s.r * dt;
  s.accel = (s.u - uBefore) / dt;
  s.lateral = s.u * s.r;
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

/** Schräglauf: Winkel zwischen Fahrtrichtung und Blickrichtung des Autos (rad). */
export const slipOf = (s: CarState): number => (Math.abs(s.u) < 1 ? 0 : Math.atan2(s.v, Math.abs(s.u)));

// ------------------------------------------------------------------------------------ fester Schritt und Bild

export interface Pose {
  x: number;
  y: number;
  heading: number;
}

export interface CarSim {
  state: CarState;
  /** Lage vor dem letzten Schritt (für die Interpolation). */
  prev: Pose;
  /** Zeit, die seit dem letzten Schritt vergangen ist (0 bis DRIVE_STEP). */
  acc: number;
}

export function createCarSim(state: CarState): CarSim {
  return { state, prev: { x: state.x, y: state.y, heading: state.heading }, acc: 0 };
}

/**
 * Rechnet `dt` Sekunden in festen Schritten. `afterStep` läuft nach jedem Schritt (Kollision) und darf den Zustand
 * ändern. Gibt zurück, wie viele Schritte es waren.
 */
export function advanceCar(
  sim: CarSim,
  spec: CarSpec,
  input: DriveInput,
  dt: number,
  afterStep?: (state: CarState) => void,
): number {
  sim.acc += Math.min(dt, 0.1);
  let steps = 0;
  while (sim.acc >= DRIVE_STEP) {
    sim.acc -= DRIVE_STEP;
    sim.prev.x = sim.state.x;
    sim.prev.y = sim.state.y;
    sim.prev.heading = sim.state.heading;
    stepCar(sim.state, spec, input, DRIVE_STEP);
    afterStep?.(sim.state);
    steps++;
  }
  return steps;
}

/** Lage fürs Bild: zwischen dem letzten und dem jetzigen Schritt. */
export function carPose(sim: CarSim, out: Pose = { x: 0, y: 0, heading: 0 }): Pose {
  const k = clamp(sim.acc / DRIVE_STEP, 0, 1);
  out.x = sim.prev.x + (sim.state.x - sim.prev.x) * k;
  out.y = sim.prev.y + (sim.state.y - sim.prev.y) * k;
  out.heading = sim.prev.heading + turnToward(sim.prev.heading, sim.state.heading) * k;
  return out;
}
