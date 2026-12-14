// Wie eine Figur auf einen Schlag reagiert (Kollision und Schlagen, siehe README). Reine Rechnung ohne three.js:
// - Haltungen der Arme für die Gesten `hit` (Hand zum Gesicht, Zusammenzucken) und `guard` (Arme zum Schutz hoch),
//   die motion.ts über `reactionPose` einhängt;
// - ein kleiner Ablauf je Figur (`ReactionState`): Taumeln, Deckung, Sturz, Liegen, Aufstehen, Flucht. Wer nach
//   dem ersten Treffer flieht und wer sich stellt, steht fest im Schlüssel der Figur (`temperOf`, keyedRandom).
// Kein Blut und keine Waffen: Es wird getaumelt, gestürzt und weggelaufen, das Gesicht zeigt Angst oder Wut.

import { keyedRandom } from '../../core';
import type { Mood } from './paintFace';
import type { GestureKind } from './types';

export type ReactionKind = Extract<GestureKind, 'hit' | 'guard'>;

export const isReaction = (kind: GestureKind): kind is ReactionKind => kind === 'hit' || kind === 'guard';

/** Wie lange die Gesten stehen, wenn nichts anderes gesagt wird (Sekunden). */
export const REACTION_SECONDS: Record<ReactionKind, number> = { hit: 1.1, guard: 6 };

type Euler = readonly [number, number, number];
type PoseBone = 'armL' | 'elbowL' | 'armR' | 'elbowR' | 'head' | 'spine';
export type ReactionPose = Partial<Record<PoseBone, Euler>>;

/** Zielhaltung der Arme, des Kopfes und des Oberkörpers; t = Sekunden seit dem Beginn. */
export function reactionPose(kind: ReactionKind, t: number): ReactionPose {
  if (kind === 'hit') {
    // Zusammenzucken: Kopf ruckt weg, eine Hand fährt zum Gesicht, die andere fängt das Gleichgewicht.
    const flinch = Math.exp(-t * 5);
    return {
      armR: [-0.95, 0, 0.5],
      elbowR: [-2.3, 0, 0.1],
      armL: [-0.2, 0, -0.75],
      elbowL: [-0.3, 0, 0],
      head: [0.25 + 0.18 * flinch, 0.5 * flinch, 0.1 * flinch],
      spine: [0.2 + 0.16 * flinch, -0.12 * flinch, 0],
    };
  }
  // Deckung: beide Unterarme senkrecht vor Gesicht und Brust, leicht gebückt, die Hände zittern ein wenig.
  const tremble = 0.03 * Math.sin(t * 17);
  return {
    armR: [-0.95 + tremble, 0, 0.12],
    elbowR: [-2.1, 0, 0.08],
    armL: [-0.95 - tremble, 0, -0.12],
    elbowL: [-2.1, 0, -0.08],
    head: [0.1, 0, 0],
    spine: [0.14, 0, 0],
  };
}

// ----------------------------------------------------------------------------------------------- Ablauf

export type Temper = 'coward' | 'steady' | 'tough';

/** Treffer, bis die Figur zu Boden geht (Feiglinge fliehen schon nach dem ersten). */
export const HITS_TO_FALL: Readonly<Record<Temper, number>> = { coward: 99, steady: 2, tough: 3 };

/** Wer flieht, wer sich stellt: fest aus dem Schlüssel der Figur (ängstliche fliehen, die anderen heben die Arme). */
export function temperOf(key: string): Temper {
  const roll = keyedRandom(`fight:temper:${key}`)();
  return roll < 0.42 ? 'coward' : roll < 0.74 ? 'steady' : 'tough';
}

export type Phase = 'idle' | 'stagger' | 'guard' | 'fall' | 'down' | 'rise' | 'flee' | 'gawk';

export const TIMING = {
  /** Taumeln nach dem Treffer. */
  stagger: 0.5,
  /** Deckung, bis sich die Figur beruhigt (ohne neuen Treffer). */
  guard: 7,
  /** Sturz, Liegen (Spanne), Aufstehen. */
  fall: 0.55,
  lieMin: 3.5,
  lieSpan: 2.5,
  rise: 1.1,
  /** Umstehende schauen so lange hin. */
  gawk: 4,
  /** Weg des Rückstoßes (Meter) und wie schnell er wieder ausgeglichen wird (Sekunden). */
  knock: 0.3,
  knockBack: 0.9,
};

/** Tempo der Flucht im Verhältnis zum Gehtempo der Figur. */
export const FLEE_TEMPO = 2.3;

export interface ReactionState {
  phase: Phase;
  /** Sekunden in der aktuellen Phase. */
  t: number;
  hits: number;
  temper: Temper;
  /** Wie lange die Figur liegt (Sekunden, aus dem Schlüssel). */
  lie: number;
  /** Richtung des letzten Schlags (Daten-Koordinaten, Einheit) und Zeit seitdem. */
  dirX: number;
  dirY: number;
  sinceHit: number;
  /** Kann die Figur weglaufen (Passanten ja, Leute in Szenen stehen fest)? */
  canFlee: boolean;
}

export function newReaction(key: string, canFlee: boolean): ReactionState {
  const temper = temperOf(key);
  const rng = keyedRandom(`fight:lie:${key}`);
  return {
    phase: 'idle',
    t: 0,
    hits: 0,
    // Wer nicht weglaufen kann, stellt sich (statt zu fliehen).
    temper: !canFlee && temper === 'coward' ? 'steady' : temper,
    lie: TIMING.lieMin + rng() * TIMING.lieSpan,
    dirX: 0,
    dirY: 1,
    sinceHit: 99,
    canFlee,
  };
}

/** Nimmt die Figur gerade keinen weiteren Treffer an (am Boden)? */
export const isDown = (state: ReactionState): boolean =>
  state.phase === 'fall' || state.phase === 'down' || state.phase === 'rise';

const enter = (state: ReactionState, phase: Phase): void => {
  state.phase = phase;
  state.t = 0;
};

/**
 * Ein Schlag trifft die Figur (Richtung des Schlags in Daten-Koordinaten). Gibt false zurück, wenn nichts passiert
 * (wer am Boden liegt, wird nicht weiter geschlagen).
 */
export function strike(state: ReactionState, dirX: number, dirY: number): boolean {
  if (isDown(state)) return false;
  const len = Math.hypot(dirX, dirY) || 1;
  state.dirX = dirX / len;
  state.dirY = dirY / len;
  state.sinceHit = 0;
  state.hits++;
  enter(state, state.hits >= HITS_TO_FALL[state.temper] ? 'fall' : 'stagger');
  return true;
}

/**
 * Ein Auto erwischt die Figur: Sie geht sofort zu Boden (ohne die Treffer eines Schlags) und steht nach dem Liegen wieder
 * auf. Gibt false zurück, wenn sie schon am Boden liegt.
 */
export function knockDown(state: ReactionState, dirX: number, dirY: number): boolean {
  if (isDown(state)) return false;
  const len = Math.hypot(dirX, dirY) || 1;
  state.dirX = dirX / len;
  state.dirY = dirY / len;
  state.sinceHit = 0;
  state.hits++;
  enter(state, 'fall');
  return true;
}

/** Etwas Schlimmes passiert in der Nähe: Wer sich nicht fürchtet, bleibt stehen und schaut hin, manche rennen weg. */
export function alarm(state: ReactionState, key: string): void {
  if (state.phase !== 'idle') return;
  const roll = keyedRandom(`fight:bystander:${key}`)();
  if (roll < 0.3 && state.canFlee) enter(state, 'flee');
  else if (roll < 0.85) enter(state, 'gawk');
}

/** Die Figur flieht jetzt (das Wegnetz setzt der Aufrufer um). */
export const isFleeing = (state: ReactionState): boolean => state.phase === 'flee';

export interface ReactionFrame {
  /** Kippwinkel nach hinten (0 = steht, π/2 = liegt). */
  tilt: number;
  /** Rückstoß in Daten-Koordinaten (Meter). */
  knockX: number;
  knockY: number;
  gesture: GestureKind | null;
  mood: Mood | null;
  /** Die Figur bleibt stehen (kein Gehen). */
  frozen: boolean;
  /** Läuft weg. */
  fleeing: boolean;
  /** Mitte der Reaktion zum Hinsehen (Umstehende schauen auf den Ort des Schlags). */
  looks: boolean;
  /** Ist die Reaktion vorbei und die Figur wieder ganz normal? */
  done: boolean;
}

const ease = (x: number): number => {
  const t = Math.max(0, Math.min(1, x));
  return t * t * (3 - 2 * t);
};

/** Stimmung im Gesicht: Feiglinge haben Angst, wer sich stellt, wird wütend (nach dem Sturz hat jeder Angst). */
const moodOf = (state: ReactionState): Mood =>
  state.temper === 'coward' || state.hits >= HITS_TO_FALL[state.temper] ? 'scared' : 'angry';

/** Ein Schritt weiter (dt Sekunden): ändert den Ablauf und liefert, wie die Figur gerade aussieht. */
export function stepReaction(state: ReactionState, dt: number): ReactionFrame {
  state.t += dt;
  state.sinceHit += dt;
  // Übergänge.
  switch (state.phase) {
    case 'stagger':
      if (state.t >= TIMING.stagger) enter(state, state.temper === 'coward' && state.canFlee ? 'flee' : 'guard');
      break;
    case 'guard':
      if (state.t >= TIMING.guard) enter(state, 'idle');
      break;
    case 'fall':
      if (state.t >= TIMING.fall) enter(state, 'down');
      break;
    case 'down':
      if (state.t >= state.lie) enter(state, 'rise');
      break;
    case 'rise':
      if (state.t >= TIMING.rise) enter(state, state.canFlee ? 'flee' : 'guard');
      break;
    case 'gawk':
      if (state.t >= TIMING.gawk) enter(state, 'idle');
      break;
    default:
      break;
  }
  // Rückstoß: schnell weg vom Schlag, dann langsam wieder zurück an den Platz.
  const k = state.sinceHit;
  const kick = k < 0.12 ? ease(k / 0.12) : 1 - ease((k - 0.12) / TIMING.knockBack);
  const knock = state.hits > 0 ? TIMING.knock * kick * (isDown(state) ? 2.4 : 1) : 0;
  const frame: ReactionFrame = {
    tilt: 0,
    knockX: state.dirX * knock,
    knockY: state.dirY * knock,
    gesture: null,
    mood: null,
    frozen: false,
    fleeing: false,
    looks: false,
    done: false,
  };
  switch (state.phase) {
    case 'idle':
      frame.done = true;
      break;
    case 'stagger':
      frame.gesture = 'hit';
      frame.mood = moodOf(state);
      frame.frozen = true;
      break;
    case 'guard':
      frame.gesture = 'guard';
      frame.mood = moodOf(state);
      frame.frozen = true;
      break;
    case 'fall':
      frame.gesture = 'hit';
      frame.mood = 'scared';
      frame.frozen = true;
      frame.tilt = (Math.PI / 2) * ease(state.t / TIMING.fall) ** 1.6;
      break;
    case 'down':
      frame.gesture = 'hit';
      frame.mood = 'scared';
      frame.frozen = true;
      frame.tilt = Math.PI / 2;
      break;
    case 'rise':
      frame.gesture = 'guard';
      frame.mood = 'scared';
      frame.frozen = true;
      frame.tilt = (Math.PI / 2) * (1 - ease(state.t / TIMING.rise));
      break;
    case 'flee':
      frame.mood = 'scared';
      frame.fleeing = true;
      break;
    case 'gawk':
      frame.mood = 'scared';
      frame.frozen = true;
      frame.looks = true;
      break;
  }
  return frame;
}

/**
 * Wohin sich eine gekippte Figur verschieben muss, damit sie um die Hüfte fällt statt um die Füße: Versatz im
 * Körperraum der Figur (x rechts, y oben, z nach vorn) für den Kippwinkel `tilt` (0 bis π/2, nach hinten).
 */
export function fallOffset(tilt: number, height: number): { y: number; z: number } {
  const hip = height * 0.52;
  // Hüfte bleibt über dem Fleck und sinkt auf Liegehöhe.
  const lying = 0.14;
  const f = tilt / (Math.PI / 2);
  const hipY = hip + (lying - hip) * f;
  return { y: hipY - hip * Math.cos(tilt), z: hip * Math.sin(tilt) };
}
