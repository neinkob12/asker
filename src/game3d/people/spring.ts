// Gedämpfte Federn auf Drehungen: Ein Glied folgt seiner Zielhaltung mit Verzögerung und schwingt leicht über. Damit
// hängen Kopf, Arme und Unterschenkel beim Sturz der Bewegung des Rumpfes hinterher (Trägheit), statt starr mitzugehen.
// Reine Rechnung, getestet in spring.test.ts.

import { type Quat, qInv, qMul } from './ragdoll';

export type V3 = [number, number, number];

/** Drehung aus Drehvektor (Achse mal Winkel). */
export function qFromRotVec(r: V3): Quat {
  const angle = Math.hypot(r[0], r[1], r[2]);
  if (angle < 1e-9) return [0, 0, 0, 1];
  const s = Math.sin(angle / 2) / angle;
  return [r[0] * s, r[1] * s, r[2] * s, Math.cos(angle / 2)];
}

/** Drehvektor (Achse mal Winkel, kürzester Weg) einer Drehung. */
export function rotVecOf(q: Quat): V3 {
  let [x, y, z, w] = q;
  if (w < 0) {
    x = -x;
    y = -y;
    z = -z;
    w = -w;
  }
  const s = Math.hypot(x, y, z);
  if (s < 1e-9) return [0, 0, 0];
  const angle = 2 * Math.atan2(s, w);
  const k = angle / s;
  return [x * k, y * k, z * k];
}

export interface Spring {
  /** Eigenfrequenz (rad/s): wie schnell das Glied folgt. */
  omega: number;
  /** Dämpfung (1 = kriechend, 0,4 = schwingt etwas über). */
  zeta: number;
}

export interface SpringState {
  q: Quat;
  /** Drehgeschwindigkeit im Raum des Elternknochens (rad/s). */
  w: V3;
}

export const newSpring = (q: Quat): SpringState => ({ q: [...q] as Quat, w: [0, 0, 0] });

/** Ein Schritt: die Drehung folgt `target`, Fehler und Geschwindigkeit werden gedämpft (halbimplizites Euler). */
export function stepSpring(state: SpringState, target: Quat, spring: Spring, dt: number): void {
  const err = rotVecOf(qMul(target, qInv(state.q)));
  const k = spring.omega * spring.omega;
  const c = 2 * spring.zeta * spring.omega;
  for (let i = 0; i < 3; i++) state.w[i] += (k * err[i] - c * state.w[i]) * dt;
  const next = qMul(qFromRotVec([state.w[0] * dt, state.w[1] * dt, state.w[2] * dt]), state.q);
  const l = Math.hypot(next[0], next[1], next[2], next[3]) || 1;
  state.q = [next[0] / l, next[1] / l, next[2] / l, next[3] / l];
}

/** Stößt das Glied an (Drehgeschwindigkeit dazu). */
export function kickSpring(state: SpringState, w: V3): void {
  state.w[0] += w[0];
  state.w[1] += w[1];
  state.w[2] += w[2];
}

/** Bewegungsenergie der Feder (für „ruht schon“). */
export const springEnergy = (state: SpringState, target: Quat): number => {
  const err = rotVecOf(qMul(target, qInv(state.q)));
  return Math.hypot(...state.w) + Math.hypot(...err) * 4;
};
