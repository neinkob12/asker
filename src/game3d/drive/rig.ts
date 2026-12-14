// Kamera im Auto (reine Rechnung, getestet): Sitzpunkt des Fahrers, Blick mit der Maus, der weich zur Fahrtrichtung
// zurückkehrt, und die Verfolgerkamera hinter dem Wagen, die vor Wänden den Abstand verkürzt.

import { blend } from '../life/chassis';
import { type SegmentGrid, segmentDistance } from '../world/geo';
import type { Pose } from './model';

/** Fahrersitz: so weit links der Mitte, so weit vor der Mitte (Anteil der Länge) und Augenhöhe über der Straße. */
export const SEAT = { left: 0.4, forward: 0.06, eye: 1.16 };

/** Augenpunkt des Fahrers in Daten-Koordinaten. */
export function seatPoint(pose: Pose, length: number): { x: number; y: number } {
  const c = Math.cos(pose.heading);
  const s = Math.sin(pose.heading);
  const ahead = length * SEAT.forward;
  return { x: pose.x + c * ahead - s * SEAT.left, y: pose.y + s * ahead + c * SEAT.left };
}

export interface LookState {
  /** Blick relativ zur Fahrtrichtung (Bogenmaß; yaw links positiv, pitch nach oben positiv). */
  yaw: number;
  pitch: number;
  /** Sekunden seit der letzten Mausbewegung. */
  idle: number;
}

export const LOOK_LIMITS = { yaw: 2.6, pitch: [-0.65, 0.85] as const };
/** So lange bleibt der Blick, wo er ist, nach der letzten Mausbewegung (Sekunden), dann kehrt er zurück. */
export const LOOK_HOLD = 0.9;
export const LOOK_RETURN = 0.5;

/** Einen Schritt weiter: bei Bewegung bleibt der Blick, danach kehrt er mit Zeitkonstante LOOK_RETURN zur Mitte zurück. */
export function relaxLook(look: LookState, dt: number, moved: boolean): void {
  look.yaw = Math.max(-LOOK_LIMITS.yaw, Math.min(LOOK_LIMITS.yaw, look.yaw));
  look.pitch = Math.max(LOOK_LIMITS.pitch[0], Math.min(LOOK_LIMITS.pitch[1], look.pitch));
  if (moved) {
    look.idle = 0;
    return;
  }
  look.idle += dt;
  if (look.idle < LOOK_HOLD) return;
  const k = blend(dt, LOOK_RETURN);
  look.yaw -= look.yaw * k;
  look.pitch -= look.pitch * k;
}

/** Wie weit man vom Punkt `from` zum Punkt `to` kommt, ohne eine Wand zu berühren (Meter vom Anfang), mit Abstand `margin`. */
export function clearDistance(
  walls: SegmentGrid,
  from: { x: number; y: number },
  to: { x: number; y: number },
  margin = 0.5,
): number {
  const total = Math.hypot(to.x - from.x, to.y - from.y);
  if (total < 1e-6) return 0;
  const steps = Math.max(2, Math.ceil(total / 0.6));
  for (let i = 1; i <= steps; i++) {
    const t = i / steps;
    const x = from.x + (to.x - from.x) * t;
    const y = from.y + (to.y - from.y) * t;
    let blocked = false;
    // Alle Strecken zählen (auch Laternen und Bäume mit ref −1, die `nearest` überspringt).
    walls.near(x, y, margin, (seg) => {
      if (!blocked && segmentDistance(x, y, seg.ax, seg.ay, seg.bx, seg.by).d <= margin) blocked = true;
    });
    if (blocked) return Math.max(0, total * ((i - 1) / steps) - 0.2);
  }
  return total;
}

/** Abstand der Verfolgerkamera hinter dem Wagen und ihre Höhe (Meter), je größer das Auto, desto weiter. */
export function chaseDistance(length: number): { back: number; up: number } {
  return { back: length * 1.5 + 1.2, up: 2.0 + length * 0.12 };
}
