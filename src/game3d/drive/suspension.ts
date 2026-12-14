// Aufbau auf den Federn (reine Mathematik, getestet): Höhe, Rollen und Nicken folgen dem Boden unter den vier Rädern
// (Bordstein hebt erst eine Seite, dann die andere) und den Kräften (Anfahren drückt das Heck, Bremsen die Nase nach unten,
// Kurven rollen den Aufbau nach außen) über gedämpfte Federn: leichtes Nachschwingen statt starrem Kleben. Gerechnet wird in
// den festen Schritten der Fahrsimulation, das Bild interpoliert zwischen zwei Schritten.
//
// Vorzeichen wie im Bild (`carView`): Rollen positiv = rechte Seite tiefer, Nicken positiv = Nase hoch.

export interface BodyMotion {
  /** Höhe des Fahrzeugursprungs über null (Meter), Rollen, Nicken (Bogenmaß) und ihre Geschwindigkeiten. */
  z: number;
  zv: number;
  roll: number;
  rollV: number;
  pitch: number;
  pitchV: number;
}

export interface SuspensionSpec {
  /** Federfrequenz (rad/s) und Dämpfung (0 bis 1; unter 1 schwingt es nach) für Höhe, Rollen und Nicken. */
  heave: { w: number; zeta: number };
  roll: { w: number; zeta: number };
  pitch: { w: number; zeta: number };
  /** Rollen je m/s² Querbeschleunigung und Nicken je m/s² Längsbeschleunigung (Bogenmaß), mit Obergrenzen. */
  rollPerLateral: number;
  rollMax: number;
  pitchPerAccel: number;
  pitchMax: number;
  /** Folgt das Rollen dem Boden (Autos) oder nur der Querkraft (Zweiräder lehnen sich selbst)? */
  terrainRoll: boolean;
  /**
   * Starr: Höhe und Nicken folgen dem Boden unter den Rädern ohne Feder (Zweiräder: beide Räder stehen immer auf dem Boden,
   * kein Einsinken und kein Schweben beim Bordstein).
   */
  rigid?: boolean;
}

/** Die Höhen des Bodens unter den Rädern: vorn links/rechts, hinten links/rechts (Meter). */
export interface WheelGround {
  fl: number;
  fr: number;
  rl: number;
  rr: number;
}

export function createBodyMotion(z = 0): BodyMotion {
  return { z, zv: 0, roll: 0, rollV: 0, pitch: 0, pitchV: 0 };
}

export function copyBodyMotion(from: BodyMotion, to: BodyMotion): void {
  to.z = from.z;
  to.zv = from.zv;
  to.roll = from.roll;
  to.rollV = from.rollV;
  to.pitch = from.pitch;
  to.pitchV = from.pitchV;
}

const clamp = (x: number, lo: number, hi: number): number => Math.max(lo, Math.min(hi, x));

/** Ein Federschritt (halbimplizit: stabil bei den kleinen festen Schritten). */
function spring(x: number, v: number, target: number, w: number, zeta: number, dt: number): [number, number] {
  const a = -w * w * (x - target) - 2 * zeta * w * v;
  const nv = v + a * dt;
  return [x + nv * dt, nv];
}

/**
 * Ein Schritt. `ground` sind die Bodenhöhen unter den Rädern, `track` die Spurweite, `wheelbase` der Radstand,
 * `accel` und `lateral` die Beschleunigungen des Fahrzeugs (m/s², Längsrichtung nach vorn, quer nach links).
 */
export function stepBody(
  body: BodyMotion,
  spec: SuspensionSpec,
  ground: WheelGround,
  track: number,
  wheelbase: number,
  accel: number,
  lateral: number,
  dt: number,
): void {
  const left = (ground.fl + ground.rl) / 2;
  const right = (ground.fr + ground.rr) / 2;
  const front = (ground.fl + ground.fr) / 2;
  const rear = (ground.rl + ground.rr) / 2;
  const mean = (ground.fl + ground.fr + ground.rl + ground.rr) / 4;
  const terrainRoll = spec.terrainRoll ? Math.atan2(left - right, Math.max(0.3, track)) : 0;
  const terrainPitch = Math.atan2(front - rear, Math.max(0.5, wheelbase));
  const rollGoal = terrainRoll + clamp(lateral * spec.rollPerLateral, -spec.rollMax, spec.rollMax);
  const pitchGoal = terrainPitch + clamp(accel * spec.pitchPerAccel, -spec.pitchMax, spec.pitchMax);
  if (spec.rigid) {
    body.z = mean;
    body.zv = 0;
    body.pitch = terrainPitch;
    body.pitchV = 0;
    [body.roll, body.rollV] = spring(body.roll, body.rollV, rollGoal, spec.roll.w, spec.roll.zeta, dt);
    return;
  }
  [body.z, body.zv] = spring(body.z, body.zv, mean, spec.heave.w, spec.heave.zeta, dt);
  [body.roll, body.rollV] = spring(body.roll, body.rollV, rollGoal, spec.roll.w, spec.roll.zeta, dt);
  [body.pitch, body.pitchV] = spring(body.pitch, body.pitchV, pitchGoal, spec.pitch.w, spec.pitch.zeta, dt);
}

/** Ein Stoß (Aufprall, Sprung vom Bordstein): schubst Höhe, Rollen und Nicken an. */
export function kickBody(body: BodyMotion, strength: number, side: number): void {
  body.zv += Math.min(1.2, strength * 0.05);
  body.pitchV += Math.min(1.2, strength * 0.06);
  body.rollV += Math.max(-1.4, Math.min(1.4, side * strength * 0.05));
}
