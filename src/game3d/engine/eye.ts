// Das Auge des Spielers: Kamerahöhe und -nicken aus dem Körper (engine/body.ts), reine Rechnung ohne three.js.
//
// Früher setzte die Landung die Kamera in einem Bild um bis zu 10 cm nach unten und 0,05 rad nach vorn (Stufe), danach
// kroch sie langsam zurück: das war der Ruck. Jetzt gilt:
//  - Die Landung ist ein Stoß in eine kritisch gedämpfte Feder: Die Zielhöhe sinkt für `HOLD` Sekunden, die Feder
//    folgt weich (kein Sprung, kein Nachschwingen) und erreicht den Tiefpunkt nach gut 0,1 s und kehrt in etwa 0,23 s zurück. Das Nicken nach vorn läuft über
//    dieselbe Feder, kleiner.
//  - Die Tiefe hängt von der Fallgeschwindigkeit ab (`landingDepth`: 3 bis 10 cm).
//  - Stufen am Boden (Bordstein, Bank hinauf) hält das Auge erst und gleitet dann hinterher (`lag`, Feder), die
//    Geschwindigkeit der Kamera bleibt stetig.
//  - Das Kopfwippen blendet sich nach der Landung weich wieder ein (`bobAmp`) statt in der Phase zu springen.
// Gerechnet wird in Teilschritten von höchstens 1/240 s: gleiches Ergebnis bei 60 und bei 144 Bildern pro Sekunde.

/** Eigenfrequenz der Federn (1/s): bestimmt, wie schnell die Landung zurückkehrt. */
export const LAND_W = 20;
/** So lange hält der Stoß die Zielhöhe unten (Sekunden); kürzer wäre schneller, aber härter. */
export const LAND_HOLD = 0.09;
/**
 * Wie viel vom Ziel die Feder bei diesem Halten erreicht (aus der Sprungantwort einer kritisch gedämpften Feder mit
 * `LAND_W` und `LAND_HOLD` gerechnet, im Test geprüft): Das Ziel muss so viel tiefer liegen als die gewollte Tiefe.
 */
export const LAND_GAIN = 0.587;
/** Landungen langsamer als dies (m/s) federn gar nicht (Stufen, kleine Hüpfer). */
export const SOFT_LANDING = 1.6;
/** Tiefe der Landung in Metern: 3 cm bei einem leichten Sprung bis 10 cm bei einem harten Fall. */
export const DIP_MIN = 0.03;
export const DIP_MAX = 0.1;
/** Fallgeschwindigkeit (m/s), ab der die Tiefe ihr Maximum erreicht. */
export const DIP_FULL = 11;
/** Nicken nach vorn je Meter Tiefe (Bogenmaß). */
export const NOD_PER_DIP = 0.38;
/** Einfedern beim Absprung (Meter). */
export const TAKEOFF_DIP = 0.022;
/** Eigenfrequenz des Nachziehens bei Stufen am Boden und in der Luft (1/s). */
export const LAG_W_GROUND = 13;
export const LAG_W_AIR = 30;
/** Das Auge folgt einer Stufe nie weiter als dies (Meter) hinterher. */
const LAG_MAX = 0.4;
/** Größe der Kopfwippen-Bewegung beim Gehen (Meter). */
export const BOB_HEIGHT = 0.028;
/** So schnell blendet sich das Wippen nach der Landung ein bzw. in der Luft aus (1/s). */
const BOB_IN = 5;
const BOB_OUT = 14;
const SUBSTEP = 1 / 240;

export interface EyeRig {
  /** Auge minus Füße minus `EYE` durch Stufen (Meter): positiv = das Auge hängt oben, negativ unten. */
  lag: number;
  lagVel: number;
  /** Einfedern (Meter nach unten) und sein Tempo. */
  dip: number;
  dipVel: number;
  dipTarget: number;
  dipHold: number;
  /** Nicken nach vorn (Bogenmaß). */
  nod: number;
  nodVel: number;
  nodTarget: number;
  nodHold: number;
  /** Phase des Kopfwippens (in halben Schritten) und seine Stärke 0 bis 1. */
  bob: number;
  bobAmp: number;
  /** Höhe der Füße im letzten Aufruf. */
  prevFoot: number;
  prevJumps: number;
}

export interface EyeInput {
  grounded: boolean;
  /** Höhe der Füße (Meter), Tempo am Boden (m/s). */
  foot: number;
  speed: number;
  /** Aufprallgeschwindigkeit der Landung (m/s nach unten), 0 ohne Landung in diesem Bild. */
  landed: number;
  /** Zähler der Sprünge (`BodyState.jumps`): steigt er, war ein Absprung. */
  jumps: number;
}

export function createEye(foot = 0, jumps = 0): EyeRig {
  return {
    lag: 0,
    lagVel: 0,
    dip: 0,
    dipVel: 0,
    dipTarget: 0,
    dipHold: 0,
    nod: 0,
    nodVel: 0,
    nodTarget: 0,
    nodHold: 0,
    bob: 0,
    bobAmp: 0,
    prevFoot: foot,
    prevJumps: jumps,
  };
}

/** Stellt das Auge ohne Übergang auf eine Fußhöhe (Teleport, Aussteigen). */
export function resetEye(rig: EyeRig, foot: number, jumps = rig.prevJumps): void {
  Object.assign(rig, createEye(foot, jumps), { bob: rig.bob });
}

/** Wie tief die Kamera bei einem Aufprall mit dieser Geschwindigkeit (m/s) einfedert (Meter), 0 bei einer Berührung. */
export function landingDepth(impact: number): number {
  if (impact < SOFT_LANDING) return 0;
  const t = Math.min(1, Math.max(0, (impact - SOFT_LANDING) / (DIP_FULL - SOFT_LANDING)));
  return DIP_MIN + (DIP_MAX - DIP_MIN) * t ** 0.8;
}

/** Ein Stoß: Feder zielt für `LAND_HOLD` Sekunden tiefer. */
function pulse(rig: EyeRig, depth: number, nod: number): void {
  if (depth <= 0) return;
  rig.dipTarget = Math.max(rig.dipTarget * (rig.dipHold > 0 ? 1 : 0), depth / LAND_GAIN);
  rig.dipHold = LAND_HOLD;
  rig.nodTarget = Math.max(rig.nodTarget * (rig.nodHold > 0 ? 1 : 0), nod / LAND_GAIN);
  rig.nodHold = LAND_HOLD;
}

/** Kritisch gedämpfte Feder, ein Teilschritt (halbimplizites Euler, bei `w` ≤ 60 und h = 1/240 stabil). */
function spring(x: number, v: number, target: number, w: number, h: number): [number, number] {
  const nv = v + (w * w * (target - x) - 2 * w * v) * h;
  return [x + nv * h, nv];
}

/** Ein Bild (`dt` beliebig, wird in Teilschritte zerlegt). */
export function stepEye(rig: EyeRig, input: EyeInput, dt: number): void {
  const dFoot = input.foot - rig.prevFoot;
  rig.prevFoot = input.foot;
  const landed = input.landed > 0;
  // Am Boden ist ein Höhenwechsel der Füße eine Stufe (Bordstein, Bank): Das Auge bleibt, wo es war, und gleitet nach.
  // In der Luft und beim Aufsetzen ist er Bewegung des Körpers selbst, das Auge fährt mit.
  if (input.grounded && !landed) rig.lag = Math.max(-LAG_MAX, Math.min(LAG_MAX, rig.lag - dFoot));
  if (landed) {
    pulse(rig, landingDepth(input.landed), landingDepth(input.landed) * NOD_PER_DIP);
    // Das Wippen setzt erst wieder ein, wenn die Feder zurück ist.
    rig.bobAmp = 0;
  }
  if (input.jumps !== rig.prevJumps) {
    rig.prevJumps = input.jumps;
    pulse(rig, TAKEOFF_DIP, TAKEOFF_DIP * NOD_PER_DIP);
  }
  if (input.grounded && input.speed > 0.01) rig.bob += input.speed * dt * 2.1;

  const lagW = input.grounded ? LAG_W_GROUND : LAG_W_AIR;
  const steps = Math.max(1, Math.ceil(dt / SUBSTEP));
  const h = dt / steps;
  for (let i = 0; i < steps; i++) {
    if (rig.dipHold > 0) {
      rig.dipHold -= h;
      if (rig.dipHold <= 0) rig.dipTarget = 0;
    }
    if (rig.nodHold > 0) {
      rig.nodHold -= h;
      if (rig.nodHold <= 0) rig.nodTarget = 0;
    }
    [rig.dip, rig.dipVel] = spring(rig.dip, rig.dipVel, rig.dipTarget, LAND_W, h);
    [rig.nod, rig.nodVel] = spring(rig.nod, rig.nodVel, rig.nodTarget, LAND_W, h);
    [rig.lag, rig.lagVel] = spring(rig.lag, rig.lagVel, 0, lagW, h);
  }
  // Wippen: in der Luft aus, am Boden mit dem Tempo und nach der Landung weich wieder ein.
  const wanted = input.grounded ? Math.min(1, input.speed / 2.5) : 0;
  const rate = wanted > rig.bobAmp ? BOB_IN : BOB_OUT;
  rig.bobAmp += (wanted - rig.bobAmp) * (1 - Math.exp(-dt * rate));
}

/** Höhe des Auges über den Füßen, ohne die feste Augenhöhe `EYE`: Nachziehen, Einfedern und Wippen (Meter). */
export function eyeOffset(rig: EyeRig): number {
  return rig.lag - rig.dip + Math.sin(rig.bob * Math.PI) * BOB_HEIGHT * rig.bobAmp;
}

/** Zusätzliches Nicken der Kamera (Bogenmaß, negativ = nach unten). */
export function eyePitch(rig: EyeRig): number {
  return -rig.nod;
}
