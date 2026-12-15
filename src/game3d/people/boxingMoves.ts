// Die Bewegungen eines Kämpfers als Zeitverläufe über den Zielen von boxing.ts: Kampfstand mit Federn, Jab, Cross, Haken,
// Schubser, Block, Ausweichen, Deckung (Arme über dem Kopf) und Wegducken. Jeder Schlag hat Ausholen, Stoß mit kurzem Halt
// im Treffer und Rückzug in die Deckung; Hüfte, Schulter und Fuß drehen mit, die Faust landet auf dem Zielpunkt (dem Kopf
// des Gegners im Raum der Figur). Reine Rechnung, getestet in boxing.test.ts.

import type { BoxSpec, FootGoal, HandGoal } from './boxing';
import type { V3 } from './ragdoll';

export type PunchKind = 'jab' | 'cross' | 'hook' | 'shove';

export interface PunchTiming {
  windup: number;
  strike: number;
  recover: number;
}

/** Zeiten der Schläge (Sekunden): sichtbares Ausholen, kurzer Stoß, Rückzug. */
export const PUNCH_TIMING: Record<PunchKind, PunchTiming> = {
  jab: { windup: 0.3, strike: 0.1, recover: 0.26 },
  cross: { windup: 0.38, strike: 0.11, recover: 0.34 },
  hook: { windup: 0.44, strike: 0.13, recover: 0.4 },
  shove: { windup: 0.34, strike: 0.12, recover: 0.4 },
};

/** Wann in einem Schlag die Faust trifft (Sekunden seit dem Beginn): kurz nach dem Beginn des Stoßes. */
export const impactTime = (kind: PunchKind): number => PUNCH_TIMING[kind].windup + PUNCH_TIMING[kind].strike * 0.55;
export const punchLength = (kind: PunchKind): number => {
  const p = PUNCH_TIMING[kind];
  return p.windup + p.strike + p.recover;
};

/** Kampfhaltungen ohne Schlag. */
export type StanceKind = 'stance' | 'block' | 'slip' | 'cover' | 'duck';
export type MoveKind = StanceKind | PunchKind;

export interface MoveContext {
  /** Ziel der Faust (Kopf des Gegners vor der Figur, Raum der Figur); ohne Angabe ein Gegner 0,95 m davor. */
  target?: V3 | null;
  /** Laufzeit der Figur (Sekunden) für Federn und Wippen. */
  clock?: number;
  /** Fester Wert 0 bis 1 aus dem Schlüssel der Figur: wie tief sie steht, wie hoch die Fäuste sind. */
  seed?: number;
  /** Erschütterung durch einen Treffer auf die Deckung (0 bis 1, klingt ab). */
  shock?: number;
}

export const DEFAULT_TARGET: V3 = [0, 1.55, 0.78];

const clamp01 = (x: number): number => Math.min(1, Math.max(0, x));
const smooth = (x: number): number => {
  const t = clamp01(x);
  return t * t * (3 - 2 * t);
};
const mix = (a: number, b: number, t: number): number => a + (b - a) * t;
const mix3 = (a: V3, b: V3, t: number): V3 => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];

// ------------------------------------------------------------------------------------------------- Bausteine

const hand = (pos: V3, pole: V3, pronate = 0.1, fist = 1): HandGoal => ({ pos, space: 'chest', pole, pronate, fist });
const foot = (x: number, z: number, yaw: number, heel = 0): FootGoal => ({ x, z, yaw, heel, lift: 0 });

/** Faust vorn (links) und hinten (rechts) in Deckung: Kinnhöhe, Ellbogen am Körper. */
const GUARD_LEAD: V3 = [0.11, 0.47, 0.3];
const GUARD_REAR: V3 = [-0.04, 0.46, 0.2];

/** Der Kampfstand eines Rechtshänders; `ctx.seed` und die Zeit verändern Höhe, Federn und Gewicht ein wenig. */
export function stanceSpec(ctx: MoveContext = {}): BoxSpec {
  const seed = ctx.seed ?? 0.5;
  const clock = ctx.clock ?? 0;
  const bounce = Math.sin(clock * 5.4 + seed * 6) * 0.011;
  const sway = Math.sin(clock * 2.7 + seed * 9) * 0.014;
  const high = (seed - 0.5) * 0.05;
  return {
    crouch: 0.075 + seed * 0.035 + bounce,
    hipShift: [sway, 0],
    pelvis: [-0.45, 0.02, 0.0],
    spine: [0.2, 0.14 + bounce * 2, 0],
    look: [0.02, 0.1],
    headTilt: 0,
    leadFoot: foot(0.14, 0.3, -0.12),
    rearFoot: foot(-0.18, -0.2, -0.78, 0.015),
    leadHand: hand([GUARD_LEAD[0], GUARD_LEAD[1] + high, GUARD_LEAD[2]], [0.35, -1, -0.1]),
    rearHand: hand([GUARD_REAR[0], GUARD_REAR[1] + high, GUARD_REAR[2]], [-0.35, -1, -0.1]),
  };
}

const copyHand = (h: HandGoal): HandGoal => ({
  ...h,
  pos: [...h.pos],
  pole: [...h.pole],
  aim: h.aim ? [...h.aim] : undefined,
});
const copyFoot = (f: FootGoal): FootGoal => ({ ...f });

export const cloneSpec = (s: BoxSpec): BoxSpec => ({
  ...s,
  hipShift: [...s.hipShift],
  pelvis: [...s.pelvis],
  spine: [...s.spine],
  look: [...s.look],
  leadFoot: copyFoot(s.leadFoot),
  rearFoot: copyFoot(s.rearFoot),
  leadHand: copyHand(s.leadHand),
  rearHand: copyHand(s.rearHand),
});

const blendHand = (a: HandGoal, b: HandGoal, k: number): HandGoal => {
  const out: HandGoal = {
    pos: mix3(a.pos, b.pos, k),
    space: 'chest',
    pole: mix3(a.pole, b.pole, k),
    pronate: mix(a.pronate, b.pronate, k),
    fist: mix(a.fist, b.fist, k),
  };
  const wa = a.aimBlend ?? 0;
  const wb = b.aimBlend ?? 0;
  const aim = b.aim ?? a.aim;
  if (aim && (wa > 0 || wb > 0)) {
    out.aim = aim;
    out.aimBlend = mix(wa, wb, k);
    const arcA = a.arc ?? [0, 0, 0];
    const arcB = b.arc ?? [0, 0, 0];
    out.arc = mix3(arcA, arcB, k);
  }
  return out;
};
const blendFoot = (a: FootGoal, b: FootGoal, k: number): FootGoal => ({
  x: mix(a.x, b.x, k),
  z: mix(a.z, b.z, k),
  yaw: mix(a.yaw, b.yaw, k),
  heel: mix(a.heel, b.heel, k),
  lift: mix(a.lift, b.lift, k),
});

/** Zwei Haltungen mischen (k = 0 gibt a, k = 1 gibt b). */
export function blendSpec(a: BoxSpec, b: BoxSpec, k: number): BoxSpec {
  const m2 = (x: readonly [number, number], y: readonly [number, number]): [number, number] => [
    mix(x[0], y[0], k),
    mix(x[1], y[1], k),
  ];
  const m3 = (x: readonly [number, number, number], y: readonly [number, number, number]): [number, number, number] => [
    mix(x[0], y[0], k),
    mix(x[1], y[1], k),
    mix(x[2], y[2], k),
  ];
  return {
    crouch: mix(a.crouch, b.crouch, k),
    hipShift: m2(a.hipShift, b.hipShift),
    pelvis: m3(a.pelvis, b.pelvis),
    spine: m3(a.spine, b.spine),
    look: m2(a.look, b.look),
    headTilt: mix(a.headTilt, b.headTilt, k),
    leadFoot: blendFoot(a.leadFoot, b.leadFoot, k),
    rearFoot: blendFoot(a.rearFoot, b.rearFoot, k),
    leadHand: blendHand(a.leadHand, b.leadHand, k),
    rearHand: blendHand(a.rearHand, b.rearHand, k),
    upperOnly: b.upperOnly ?? a.upperOnly,
  };
}

// ------------------------------------------------------------------------------------------------ Haltungen

/** Hohe Doppeldeckung: Unterarme senkrecht vor dem Gesicht, Ellbogen vorn zusammen, Kinn hinter den Fäusten. */
function blockSpec(ctx: MoveContext): BoxSpec {
  const s = stanceSpec(ctx);
  const shock = clamp01(ctx.shock ?? 0);
  s.crouch += 0.07 + 0.03 * shock;
  s.hipShift = [s.hipShift[0], -0.03 - 0.05 * shock];
  s.pelvis = [-0.55, 0.02, 0];
  s.spine = [0.2, 0.28 + 0.14 * shock, 0];
  s.look = [0.0, 0.34];
  s.leadHand = hand([0.075, 0.585 - 0.02 * shock, 0.2 - 0.05 * shock], [0.1, -0.7, 0.7], 0.25);
  s.rearHand = hand([-0.065, 0.575 - 0.02 * shock, 0.17 - 0.05 * shock], [-0.1, -0.7, 0.7], 0.25);
  return s;
}

/** Zurückgelehnt, die Hände oben (Ausweichen nach hinten und zur Seite). */
function slipSpec(ctx: MoveContext): BoxSpec {
  const s = stanceSpec(ctx);
  s.hipShift = [-0.05, -0.1];
  s.pelvis = [-0.5, -0.1, 0.1];
  s.spine = [0.1, -0.06, 0.26];
  s.look = [0.04, 0.05];
  s.headTilt = -0.15;
  s.leadHand = hand([0.1, 0.5, 0.26], [0.35, -1, -0.1]);
  return s;
}

/** Arme schützend über dem Kopf, geduckt, Kinn auf der Brust (Ängstliche und Getroffene). */
function coverSpec(ctx: MoveContext): BoxSpec {
  const s = stanceSpec(ctx);
  s.crouch += 0.16;
  s.hipShift = [0, -0.05];
  s.pelvis = [-0.25, 0.05, 0];
  s.spine = [0.5, 0.1, 0];
  s.look = [0.0, 0.55];
  s.leadHand = hand([0.12, 0.76, 0.12], [0.9, 0.4, 0.2], -0.2, 0.6);
  s.rearHand = hand([-0.12, 0.76, 0.12], [-0.9, 0.4, 0.2], -0.2, 0.6);
  s.leadFoot = foot(0.15, 0.12, -0.1);
  s.rearFoot = foot(-0.17, -0.12, -0.35);
  return s;
}

function duckSpec(ctx: MoveContext): BoxSpec {
  const s = coverSpec(ctx);
  s.crouch += 0.18;
  s.hipShift = [0, -0.08];
  s.spine = [0.75, 0.1, 0];
  s.look = [0, 0.7];
  s.leadHand = hand([0.12, 0.7, 0.18], [0.9, 0.3, 0.3], -0.2, 0.6);
  s.rearHand = hand([-0.12, 0.7, 0.18], [-0.9, 0.3, 0.3], -0.2, 0.6);
  return s;
}

// -------------------------------------------------------------------------------------------------- Schläge

/** Fortschritt eines Schlags: Ausholen (load), Stoß (ext) und Rückzug (ext fällt), alles 0 bis 1. */
export function punchPhase(kind: PunchKind, t: number): { load: number; ext: number; hold: boolean } {
  const p = PUNCH_TIMING[kind];
  const hit = impactTime(kind);
  const strikeEnd = p.windup + p.strike;
  if (t < p.windup) return { load: smooth(t / p.windup), ext: 0, hold: false };
  if (t < hit) {
    const x = clamp01((t - p.windup) / (hit - p.windup));
    // Der Arm beschleunigt und schnappt aus: schnell am Anfang, am Ziel nicht langsamer.
    const e = 1 - (1 - x) ** 1.8;
    return { load: 1 - e, ext: e, hold: false };
  }
  if (t < strikeEnd) return { load: 0, ext: 1, hold: true };
  const r = clamp01((t - strikeEnd) / p.recover);
  return { load: 0, ext: 1 - smooth(Math.min(1, r * 1.25)), hold: false };
}

/** Ein Schlag zur Zeit t seit dem Beginn des Ausholens. */
export function punchSpec(kind: PunchKind, t: number, ctx: MoveContext = {}): BoxSpec {
  const s = stanceSpec(ctx);
  const target = ctx.target ?? DEFAULT_TARGET;
  const { load, ext } = punchPhase(kind, t);
  const lift = Math.sin(Math.PI * Math.min(1, ext)) * 0.012;
  switch (kind) {
    case 'jab': {
      // Vordere Hand: leicht zurück und nach unten ausholen, dann gerade auf den Kopf, Handfläche dreht nach unten.
      const w: V3 = [0.17, 0.4, 0.13];
      s.leadHand = {
        pos: mix3(GUARD_LEAD, w, load),
        space: 'chest',
        pole: [0.3, -1, -0.15],
        pronate: mix(0.1, 1.45, ext),
        fist: 1,
        aim: target,
        aimBlend: ext,
      };
      s.rearHand.pos = mix3(GUARD_REAR, [-0.02, 0.5, 0.22], ext);
      s.pelvis = [-0.45 - 0.07 * load + 0.2 * ext, 0.02, 0];
      s.spine = [0.2 - 0.03 * load, 0.14 + 0.1 * ext, 0];
      s.hipShift = [s.hipShift[0], -0.035 * load + 0.1 * ext];
      s.leadFoot = { ...s.leadFoot, z: s.leadFoot.z + 0.07 * ext, lift: lift };
      s.crouch += 0.02 * ext;
      break;
    }
    case 'cross': {
      // Hintere Hand: Schulter und Hüfte laden nach hinten, dann dreht alles durch; der hintere Fuß pivotiert.
      const w: V3 = [-0.16, 0.42, 0.0];
      s.rearHand = {
        pos: mix3(GUARD_REAR, w, load),
        space: 'chest',
        pole: [-0.3, -1, -0.2],
        pronate: mix(0.1, 1.5, ext),
        fist: 1,
        aim: target,
        aimBlend: ext,
      };
      s.leadHand.pos = mix3(GUARD_LEAD, [0.07, 0.5, 0.22], ext);
      s.pelvis = [-0.45 - 0.22 * load + 0.75 * ext, 0.02, 0];
      s.spine = [0.2, 0.14 + 0.06 * load + 0.4 * ext, 0];
      s.hipShift = [s.hipShift[0] + 0.04 * ext, -0.04 * load + 0.15 * ext];
      s.rearFoot = {
        ...s.rearFoot,
        yaw: s.rearFoot.yaw + 0.8 * ext,
        heel: s.rearFoot.heel + 0.05 * ext,
        z: s.rearFoot.z + 0.05 * ext,
      };
      s.leadFoot = { ...s.leadFoot, z: s.leadFoot.z + 0.04 * ext };
      s.crouch += 0.02 * ext;
      break;
    }
    case 'hook': {
      // Vordere Hand von der Seite im Bogen, Ellbogen auf Schulterhöhe, Drehung aus der Hüfte.
      const w: V3 = [0.42, 0.45, 0.0];
      s.leadHand = {
        pos: mix3(GUARD_LEAD, w, load),
        space: 'chest',
        pole: [1, 0.5, 0],
        pronate: mix(0.3, 0.95, ext),
        fist: 1,
        aim: [target[0] + 0.07, target[1] - 0.02, target[2]],
        aimBlend: ext,
        arc: [0.14, 0, 0.16],
      };
      s.rearHand.pos = mix3(GUARD_REAR, [-0.02, 0.5, 0.22], ext);
      s.pelvis = [-0.45 - 0.3 * load + 0.85 * ext, 0.02, 0];
      s.spine = [0.2, 0.14 + 0.1 * load + 0.35 * ext, 0];
      s.hipShift = [s.hipShift[0], 0.07 * ext];
      s.leadFoot = { ...s.leadFoot, yaw: s.leadFoot.yaw + 0.55 * ext, heel: 0.04 * ext };
      s.crouch += 0.02 * ext;
      break;
    }
    case 'shove': {
      // Beide Hände vor der Brust, dann mit gestreckten Armen in den Gegner; die Hände bleiben offen.
      const chest: V3 = [target[0], target[1] - 0.32, target[2]];
      const handOf = (side: 1 | -1): HandGoal => ({
        pos: mix3([0.15 * side, 0.34, 0.14], [0.2 * side, 0.36, 0.2], load),
        space: 'chest',
        pole: [0.6 * side, -0.4, -0.3],
        pronate: -0.1,
        fist: 0,
        aim: [chest[0] + 0.13 * side, chest[1], chest[2]],
        aimBlend: ext,
      });
      s.leadHand = handOf(1);
      s.rearHand = handOf(-1);
      s.pelvis = [-0.3 + 0.15 * ext, 0.02, 0];
      s.spine = [0.16 + 0.22 * ext, 0.1, 0];
      s.hipShift = [s.hipShift[0], -0.03 * load + 0.12 * ext];
      s.leadFoot = { ...s.leadFoot, z: s.leadFoot.z + 0.08 * ext };
      s.crouch += 0.02 * ext;
      break;
    }
  }
  return s;
}

/** Die Haltung zu einer Art und Zeit (Schläge laufen über `t`, die übrigen sind Zustände). */
export function moveSpec(kind: MoveKind, t: number, ctx: MoveContext = {}): BoxSpec {
  switch (kind) {
    case 'stance':
      return stanceSpec(ctx);
    case 'block':
      return blockSpec(ctx);
    case 'slip':
      return slipSpec(ctx);
    case 'cover':
      return coverSpec(ctx);
    case 'duck':
      return duckSpec(ctx);
    default:
      return punchSpec(kind, t, ctx);
  }
}

export const isPunch = (kind: MoveKind): kind is PunchKind =>
  kind === 'jab' || kind === 'cross' || kind === 'hook' || kind === 'shove';
