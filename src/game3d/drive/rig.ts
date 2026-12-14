// Kamera beim Fahren (reine Rechnung ohne three.js, getestet): die Verfolgerkamera hinter dem Fahrzeug.
//   - Sie hängt gefedert hinter und über dem Fahrzeug: Die Blickrichtung folgt dem Kurs mit Verzug (Kurven schwingen sie
//     mit herum), schaut ein Stück voraus in die Kurve und auf einen Punkt vor dem Fahrzeug, zieht bei Tempo zurück und
//     weitet die Bildöffnung.
//   - Die Maus dreht frei um das Fahrzeug; ruht sie etwa 1,5 s, kehrt die Kamera weich hinter das Fahrzeug zurück.
//   - Rückwärts: erst bei längerer Rückwärtsfahrt schwingt sie nach vorn und blickt in Fahrtrichtung (nach hinten).
//   - Vor Wänden wird der Abstand sofort kürzer und danach langsam wieder länger (`clearDistance`).
// Alles rechnet aus dem interpolierten Zustand des Fahrzeugs mit Zeitkonstanten (bildratenunabhängig); die Kamera sitzt
// starr am Fahrzeug, nur Blickwinkel, Abstand und Öffnung werden geglättet, darum gibt es kein Zittern.

import { blend, turnToward } from '../life/chassis';
import { type SegmentGrid, segmentDistance } from '../world/geo';

export type CameraMode = 'chase' | 'far' | 'hood';

/** Maus: Blick relativ zur Verfolgerkamera (Bogenmaß; yaw links positiv, pitch nach oben positiv). */
export interface LookState {
  yaw: number;
  pitch: number;
  /** Sekunden seit der letzten Mausbewegung. */
  idle: number;
}

export const LOOK_LIMITS = { yaw: Math.PI, pitch: [-0.55, 0.7] as const };
/** So lange bleibt der Blick, wo er ist, nach der letzten Mausbewegung (Sekunden), dann kehrt er zurück. */
export const LOOK_HOLD = 1.5;
export const LOOK_RETURN = 0.45;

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
    // Alle hohen Strecken zählen (auch Laternen und Bäume mit ref −1, die `nearest` überspringt). Niedriges, über das
    // die Kamera hinwegsieht (geparkte Autos, Bänke, Kübel mit `top`), zählt nicht: Sonst rutschte die Kamera ins eigene
    // Auto, sobald direkt dahinter eines parkt.
    walls.near(x, y, margin, (seg) => {
      if (seg.kind === 'car' || seg.top !== undefined) return;
      if (!blocked && segmentDistance(x, y, seg.ax, seg.ay, seg.bx, seg.by).d <= margin) blocked = true;
    });
    if (blocked) return Math.max(0, total * ((i - 1) / steps) - 0.2);
  }
  return total;
}

// ------------------------------------------------------------------------------------------ Verfolgerkamera

export interface ChaseTuning {
  /** Abstand hinter dem Fahrzeug und Höhe der Kamera darüber (Meter) bei Stand. */
  back: number;
  up: number;
  /** Wie weit die Kamera bei Höchsttempo zusätzlich zurückzieht (Meter). */
  pull: number;
  /** Höhe des Blickpunkts über dem Fahrzeug (Meter) und wie weit der Blick bei Höchsttempo vorausgeht (Meter). */
  aimHeight: number;
  aimLead: number;
  /** Bildöffnung (Grad) im Stand und der Zuschlag bei Höchsttempo. */
  fov: number;
  fovBoost: number;
  /** Kleinster Abstand zum Fahrzeug, wenn eine Wand die Kamera nach vorn zwingt (Meter). */
  minBack: number;
}

/** Abstände nach Fahrzeug: je größer das Auto, desto weiter weg; Zweiräder näher und tiefer. */
export function chaseTuning(length: number, twoWheeled: boolean, mode: CameraMode = 'chase'): ChaseTuning {
  const base: ChaseTuning = twoWheeled
    ? { back: 3.3, up: 1.55, pull: 0.9, aimHeight: 1.0, aimLead: 1.8, fov: 66, fovBoost: 6, minBack: 1.4 }
    : {
        back: length * 1.45 + 1.7,
        up: 1.9 + length * 0.12,
        pull: 2.2,
        aimHeight: 1.0,
        aimLead: 3.6,
        fov: 64,
        fovBoost: 11,
        minBack: 2.4,
      };
  if (mode === 'far') {
    return { ...base, back: base.back * 1.55, up: base.up * 1.9, aimLead: base.aimLead * 1.3, pull: base.pull * 1.4 };
  }
  return base;
}

export interface ChaseState {
  /** Richtung, in die die Kamera blickt (Daten-Koordinaten, Bogenmaß), geglättet. */
  yaw: number;
  /** Abstand hinter dem Fahrzeug, geglättet (Meter) und Bildöffnung (Grad). */
  dist: number;
  fov: number;
  /** Seit wie vielen Sekunden fährt das Fahrzeug rückwärts, und wie weit die Kamera schon nach vorn geschwenkt ist (0 bis 1). */
  reverseTime: number;
  reverseSwing: number;
  /** Seitlicher Versatz zum Blick aus der Fahrtrichtung (Anteil der Kurvenvorausschau, geglättet). */
  lead: number;
}

export function createChase(heading: number, tuning: ChaseTuning): ChaseState {
  return { yaw: heading, dist: tuning.back, fov: tuning.fov, reverseTime: 0, reverseSwing: 0, lead: 0 };
}

/** Wie das Fahrzeug fährt (aus dem interpolierten Zustand), für die Kamera. */
export interface ChaseTarget {
  x: number;
  y: number;
  heading: number;
  /** Tempo längs (m/s, rückwärts negativ), quer, Drehrate (rad/s) und Höchsttempo. */
  u: number;
  v: number;
  r: number;
  topSpeed: number;
}

const clamp = (x: number, lo: number, hi: number): number => Math.max(lo, Math.min(hi, x));

/** Ab wie langer Rückwärtsfahrt (Sekunden) die Kamera nach vorn schwenkt. */
export const REVERSE_VIEW_AFTER = 1.4;

/** Ein Bild weiter: Blickrichtung, Rückwärtsschwenk, Öffnung. `wall` ist der freie Abstand nach hinten (Wand), sonst Unendlich. */
export function stepChase(
  state: ChaseState,
  tuning: ChaseTuning,
  target: ChaseTarget,
  dt: number,
  wall = Number.POSITIVE_INFINITY,
): void {
  const speed = Math.abs(target.u);
  const share = clamp(speed / Math.max(1, target.topSpeed), 0, 1);
  // Rückwärtsfahrt zählen: kurzes Zurücksetzen lässt die Kamera, wo sie ist.
  if (target.u < -1.2) state.reverseTime += dt;
  else if (target.u > -0.3) state.reverseTime = 0;
  else state.reverseTime = Math.max(0, state.reverseTime - dt * 0.5);
  const wantSwing = state.reverseTime > REVERSE_VIEW_AFTER ? 1 : 0;
  state.reverseSwing += (wantSwing - state.reverseSwing) * blend(dt, wantSwing > state.reverseSwing ? 0.5 : 0.3);
  // Schräglauf (Drift): Die Kamera schaut etwas mehr in die tatsächliche Fahrtrichtung, nicht nur auf die Nase.
  const slip = speed > 2 ? Math.atan2(target.v, Math.abs(target.u)) : 0;
  // Vorausschau in die Kurve: aus der Drehrate, nur wenn man vorwärts fährt.
  const leadGoal = target.u > 1 ? clamp(target.r * 0.16, -0.3, 0.3) : 0;
  state.lead += (leadGoal - state.lead) * blend(dt, 0.25);
  const goal = target.heading + slip * 0.55 + state.lead + Math.PI * state.reverseSwing;
  // Im Schritttempo bleibt die Kamera ruhiger (kein Kreiseln beim Rangieren), bei Tempo folgt sie flotter.
  const tau = 0.55 - 0.3 * Math.min(1, speed / 6);
  state.yaw += turnToward(state.yaw, goal) * blend(dt, tau);
  // Abstand: bei Tempo weiter, vor Wänden sofort kürzer, danach langsam wieder länger.
  const wanted = Math.max(tuning.minBack, Math.min(tuning.back + tuning.pull * share ** 1.3, wall));
  state.dist = wanted < state.dist ? wanted : state.dist + (wanted - state.dist) * blend(dt, 0.8);
  const fovGoal = tuning.fov + tuning.fovBoost * share ** 1.5;
  state.fov += (fovGoal - state.fov) * blend(dt, 0.4);
}

export interface CameraPlacement {
  /** Ort der Kamera (Daten-Koordinaten x, y; Höhe über dem Fahrzeugursprung) und der Blickpunkt. */
  x: number;
  y: number;
  height: number;
  aimX: number;
  aimY: number;
  aimHeight: number;
}

/**
 * Ort und Blickpunkt der Verfolgerkamera. Die Maus (`look`) dreht die Kamera um das Fahrzeug (yaw) und hebt oder senkt
 * sie (pitch: nach oben schauen = Kamera tiefer). `pivot` ist der Punkt am Fahrzeug, um den sie kreist.
 */
export function placeChase(
  state: ChaseState,
  tuning: ChaseTuning,
  target: ChaseTarget,
  look: LookState,
  out: CameraPlacement = { x: 0, y: 0, height: 0, aimX: 0, aimY: 0, aimHeight: 0 },
): CameraPlacement {
  const share = clamp(Math.abs(target.u) / Math.max(1, target.topSpeed), 0, 1);
  const lead = (clamp(target.u, -3, target.topSpeed) / Math.max(1, target.topSpeed)) * tuning.aimLead;
  const hc = Math.cos(target.heading);
  const hs = Math.sin(target.heading);
  // Blickpunkt: vor dem Fahrzeug, je schneller, desto weiter.
  out.aimX = target.x + hc * lead * (0.4 + share);
  out.aimY = target.y + hs * lead * (0.4 + share);
  out.aimHeight = tuning.aimHeight;
  // Kamera: Winkel aus der geglätteten Richtung und der Maus; die Höhe folgt aus dem Winkel über dem Fahrzeug.
  const azimuth = state.yaw + look.yaw;
  const elevation = clamp(Math.atan2(tuning.up, tuning.back) - look.pitch, 0.04, 1.35);
  const reach = state.dist / Math.cos(Math.atan2(tuning.up, tuning.back));
  out.x = target.x - Math.cos(azimuth) * Math.cos(elevation) * reach;
  out.y = target.y - Math.sin(azimuth) * Math.cos(elevation) * reach;
  out.height = Math.sin(elevation) * reach;
  return out;
}

/** Sitzpunkt für die Haubenkamera (Mitte des Fahrzeugs, nach vorn versetzt) in Daten-Koordinaten. */
export function hoodPoint(x: number, y: number, heading: number, length: number): { x: number; y: number } {
  const ahead = length * 0.32;
  return { x: x + Math.cos(heading) * ahead, y: y + Math.sin(heading) * ahead };
}
