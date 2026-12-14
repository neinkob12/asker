// Wie eine Figur auf Schläge reagiert und sich wehrt (Kollision und Schlagen, siehe README). Reine Rechnung ohne three.js:
// - Haltungen für die Gesten `hit` (Treffer mit Wucht und Richtung), `guard`, `punch` und `shove` (Gegenschlag) und
//   `film` (Handy hoch), die motion.ts über `reactionPose` einhängt;
// - ein Ablauf je Figur (`ReactionState`): Taumeln mit echten Schritten, Deckung, Gegenwehr (zugehen, ausholen,
//   schlagen), Sturz, Liegen (bei Bewusstsein oder bewusstlos), Aufstehen, Flucht; Umstehende erschrecken, schauen,
//   filmen oder gehen in die Hocke. Wer flieht, sich stellt oder zurückschlägt, steht fest im Schlüssel der Figur.
// - Gesundheit: Jede Figur hält eine Weile aus (Wesen und Schlüssel), danach geht sie K.o.; wer bewusstlos liegt und
//   weiter getroffen oder überrollt wird, stirbt (liegt reglos, Augen zu). Kein Blut, keine Wunden, keine Waffen.
// Der Sturz selbst läuft in ragdoll.ts; hier steht nur, wann und wie gefallen wird (`chooseFall`).

import { keyedRandom } from '../../core';
import type { PunchKind } from './boxingMoves';
import {
  type Fighter,
  type FighterFrame,
  interrupt,
  newFighter,
  PUNCH_DAMAGE,
  PUNCH_REACH,
  type StyleId,
  shrugsOff,
  stepFighter,
} from './fighter';
import type { Mood } from './paintFace';
import type { FallKind, FallPlan } from './ragdoll';
import type { GestureKind } from './types';

export type ReactionKind = Extract<GestureKind, 'hit' | 'guard' | 'punch' | 'shove' | 'film' | 'stance'>;

export const isReaction = (kind: GestureKind): kind is ReactionKind =>
  kind === 'hit' || kind === 'guard' || kind === 'punch' || kind === 'shove' || kind === 'film' || kind === 'stance';

/** Wie lange die Gesten stehen, wenn nichts anderes gesagt wird (Sekunden). */
export const REACTION_SECONDS: Record<ReactionKind, number> = {
  hit: 1.1,
  guard: 6,
  punch: 1,
  shove: 0.9,
  film: 12,
  stance: 30,
};

type Euler = readonly [number, number, number];
type PoseBone = 'armL' | 'elbowL' | 'armR' | 'elbowR' | 'head' | 'spine';
export type ReactionPose = Partial<Record<PoseBone, Euler>>;

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const ease = (x: number): number => {
  const t = clamp(x, 0, 1);
  return t * t * (3 - 2 * t);
};

// ------------------------------------------------------------------------------------------------------ Treffer

export type Zone = 'head' | 'body';
export type StrikeSource = 'fist' | 'vehicle' | 'shove';

/** Wucht und Richtung eines Treffers, so wie der Körper sie spürt (Raum der Figur: x links, z vorn). */
export interface Impact {
  /** Stärke 0 bis 1,5. */
  force: number;
  /** Richtung, in die der Körper geschoben wird (Einheit): ein Schlag von vorn schiebt nach hinten (z = −1). */
  px: number;
  pz: number;
  zone: Zone;
  /** Welcher Arm hat geschlagen (+1 = linker des Schlagenden)? Bestimmt, wohin der Kopf wegdreht. */
  side: 1 | -1;
}

/**
 * Haltung beim Treffer, t = Sekunden seit dem Schlag: Der Kopf schnappt in Schlagrichtung weg und kommt langsam zurück,
 * der Oberkörper dreht und biegt sich, die Arme rudern nach außen und oben, dann fangen sie das Gleichgewicht.
 */
export function hitPose(impact: Impact, t: number): ReactionPose {
  const f = clamp(impact.force, 0.1, 1.4);
  const snap = Math.exp(-t * 3.4) * ease(t / 0.035);
  const slow = Math.exp(-t * 1.6) * ease(t / 0.06);
  const head = impact.zone === 'head' ? 1 : 0.55;
  // Kopf: nickt in Schubrichtung (nach hinten z < 0), kippt zur Seite, dreht weg.
  const headX = impact.pz * 0.62 * f * head * snap;
  const headZ = -impact.px * 0.5 * f * head * snap;
  const headY = -impact.px * 0.7 * f * head * snap - impact.side * 0.25 * f * head * snap;
  // Oberkörper: geht mit, beim Körpertreffer klappt er nach vorn (Luft weg).
  const bend = impact.zone === 'body' ? 0.45 * f * Math.exp(-t * 2.2) * ease(t / 0.07) : 0;
  const spineX = impact.pz * 0.3 * f * slow + bend;
  const spineZ = -impact.px * 0.25 * f * slow;
  const spineY = -impact.px * 0.4 * f * slow;
  // Arme: rudern kurz nach außen und oben, mit leichtem Flattern.
  const flail = Math.exp(-t * 2.4) * ease(t / 0.08) * clamp(0.5 + f, 0.5, 1.4);
  const wobble = 0.12 * Math.sin(t * 13);
  const bodyHit = impact.zone === 'body' ? 1 : 0;
  return {
    armL: [-0.55 * flail - 0.2 - 0.5 * bodyHit * flail + wobble, 0, 0.35 + 0.85 * flail],
    armR: [-0.55 * flail - 0.2 - 0.5 * bodyHit * flail - wobble, 0, -0.35 - 0.85 * flail],
    elbowL: [-0.5 - 0.7 * flail, 0, 0],
    elbowR: [-0.5 - 0.7 * flail, 0, 0],
    head: [headX, headY, headZ],
    spine: [spineX, spineY, spineZ],
  };
}

/** Zielhaltung der Arme, des Kopfes und des Oberkörpers; t = Sekunden seit dem Beginn. */
export function reactionPose(kind: ReactionKind, t: number): ReactionPose {
  if (kind === 'hit') {
    // Ohne Angaben zum Treffer (Probe in der Galerie): Zusammenzucken, Hand zum Gesicht.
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
  if (kind === 'punch') {
    // Ausholen (0 bis 0,36 s): rechter Arm zurück und angewinkelt, Schulter dreht ein, die linke Hand deckt das Gesicht.
    // Schlag (0,36 bis 0,5 s): Rumpf dreht durch, der Arm schnellt nach vorn. Danach pendelt er zurück.
    const wind = ease(t / 0.34);
    const hit = ease((t - 0.34) / 0.1);
    const back = ease((t - 0.62) / 0.35);
    const w = wind * (1 - hit) + 0.0;
    const reach = hit * (1 - back);
    return {
      armR: [0.45 * w - 1.45 * reach - 0.1 * (1 - w - reach), 0, -0.3 * w - 0.1 * reach],
      elbowR: [-2.1 * w - 0.15 * reach - 0.4 * (1 - w - reach), 0, 0],
      armL: [-1.0 * (wind - 0.5 * back), 0, -0.15],
      elbowL: [-1.9 * (wind - 0.5 * back), 0, 0],
      spine: [0.12 * wind, 0.55 * w - 0.5 * reach, 0],
      head: [0.1 * wind - 0.06 * reach, -0.3 * w + 0.3 * reach, 0],
    };
  }
  if (kind === 'shove') {
    // Beide Hände vor die Brust, dann die Arme gestreckt nach vorn.
    const wind = ease(t / 0.22);
    const hit = ease((t - 0.22) / 0.1);
    const back = ease((t - 0.45) / 0.35);
    const reach = hit * (1 - back);
    return {
      armL: [-0.9 * wind - 0.55 * reach, 0, 0.25 - 0.2 * reach],
      armR: [-0.9 * wind - 0.55 * reach, 0, -0.25 + 0.2 * reach],
      elbowL: [-1.6 * wind + 1.45 * reach, 0, 0],
      elbowR: [-1.6 * wind + 1.45 * reach, 0, 0],
      spine: [0.1 * wind + 0.18 * reach, 0, 0],
      head: [0.05, 0, 0],
    };
  }
  if (kind === 'stance') {
    // Kampfstand im Gehen: Fäuste am Kinn, Kopf unten (die Beine laufen im Gang weiter).
    const sway = 0.02 * Math.sin(t * 4.1);
    return {
      armL: [-1.12 + sway, 0.2, 0.2],
      elbowL: [-1.75, 0, 0],
      armR: [-0.95 - sway, -0.1, -0.22],
      elbowR: [-2.3, 0, 0],
      head: [0.12, 0, 0],
      spine: [0.2, 0.1, 0],
    };
  }
  if (kind === 'film') {
    // Das Handy vor dem Gesicht, Kopf leicht vorgestreckt, die Hand zittert ein wenig.
    const tremble = 0.015 * Math.sin(t * 9);
    return {
      armR: [-1.38 + tremble, 0, -0.18],
      elbowR: [-1.25, 0, 0],
      armL: [-0.45, 0, -0.1],
      elbowL: [-1.2, 0, 0],
      head: [0.04, 0.04 * Math.sin(t * 0.7), 0],
      spine: [0.05, 0, 0],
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

// ----------------------------------------------------------------------------------------------------- Wesen

export type Temper = 'coward' | 'steady' | 'tough';

/** Wer wie reagiert, wenn er geschlagen wird (Anteile): fliehen, sich decken und schubsen, kämpfen. */
export const FIGHT_SHARES = { flee: 0.3, cover: 0.25, fight: 0.45 } as const;
/** Kampfstil je Wesen. */
export const STYLE_OF: Readonly<Record<Temper, StyleId>> = { coward: 'guarder', steady: 'guarder', tough: 'brawler' };

/** Wer flieht, wer sich stellt: fest aus dem Schlüssel der Figur (ängstliche fliehen, die anderen heben die Arme). */
export function temperOf(key: string): Temper {
  const roll = keyedRandom(`fight:temper:${key}`)();
  return roll < FIGHT_SHARES.flee ? 'coward' : roll < FIGHT_SHARES.flee + FIGHT_SHARES.cover ? 'steady' : 'tough';
}

/** Wie viel eine Figur aushält (Gesundheit zu Beginn, Mittel). */
export const TOUGHNESS: Readonly<Record<Temper, number>> = { coward: 0.8, steady: 1, tough: 1.35 };

/** Schaden je Zone (Faktor auf die Wucht). */
export const ZONE_DAMAGE: Readonly<Record<Zone, number>> = { head: 1.25, body: 0.85 };
/**
 * Standfestigkeit (poise, 0 bis 1): Jeder Treffer zieht Wucht × Zonenfaktor ab, sie erholt sich ohne Treffer von selbst.
 * Leichte Treffer lassen taumeln; bei 0 oder nach einem schweren Treffer, der sie unter `HEAVY_FLOOR` drückt, fällt die
 * Figur. Auto und schwere Schläge werfen jeden um.
 */
export const POISE_ZONE: Readonly<Record<Zone, number>> = { head: 1.25, body: 1 };
export const POISE_REGEN = { delay: 0.8, perSecond: 0.4 } as const;
export const POISE_MAX: Readonly<Record<Temper, number>> = { coward: 0.85, steady: 1, tough: 1.3 };
export const KNOCKDOWN_FORCE = 0.5;
/** Anteil der Standfestigkeit, den ein Treffer einem Fliehenden nimmt (leichte Treffer bringen ihn nur ins Stolpern). */
export const RUNNER_POISE = 0.3;
export const HEAVY_FLOOR = 0.55;
/** Wucht, ab der ein Auto sofort tötet, und ab der es bewusstlos schlägt. */
export const KILL_FORCE = 1.1;
export const KNOCKOUT_FORCE = 0.8;
/** Wie viel „Trauma“ ein Mensch am Boden verträgt, bevor er stirbt (Schläge zählen mit 0,7 × Wucht, Autos voll). */
export const DEATH_TRAUMA = 1;

export const TIMING = {
  /** Taumeln: Grundzeit plus Zeit je Wucht. */
  stagger: 0.42,
  staggerPerForce: 0.5,
  /** Wer wegläuft, zuckt nur so lange zusammen (Sekunden). */
  flinch: 0.3,
  /** Liegen bei Bewusstsein, bewusstlos (Grundzeit und Spanne). */
  lieMin: 3,
  lieSpan: 3,
  koMin: 20,
  koSpan: 20,
  /** Aufstehen und Benommenheit danach. */
  rise: 3.2,
  dazed: 1.6,
  /** Wer sich nicht mehr wehren kann: nach so langer Zeit ohne Spieler in der Nähe beruhigt sich der Kampf. */
  fightGiveUp: 12,
  /** Umstehende schauen so lange hin. */
  gawk: 6,
  gawkDead: 16,
  /** Nach der Aufregung bleibt die Miene noch so lange. */
  linger: 7,
};

/** Tempo der Flucht im Verhältnis zum Gehtempo der Figur. */
export const FLEE_TEMPO = 3.7;
/** So lange hebt ein Aufgebender die Hand, und so lange dauert der Blick über die Schulter (Sekunden). */
export const YIELD_HAND = 0.9;
export const GLANCE_SECONDS = 0.9;

export type Phase =
  | 'idle'
  | 'stagger'
  | 'fight'
  | 'fall'
  | 'down'
  | 'ko'
  | 'rise'
  | 'dazed'
  | 'flee'
  | 'gawk'
  | 'calm'
  | 'dead';

export type Bystander = 'flee' | 'gawk' | 'film' | 'kneel' | 'back';
export type AttackKind = PunchKind;

export interface ReactionState {
  phase: Phase;
  /** Sekunden in der aktuellen Phase. */
  t: number;
  hits: number;
  temper: Temper;
  /** Gesundheit (0 = bewusstlos) und wie viel am Anfang da war. */
  health: number;
  maxHealth: number;
  /** Standfestigkeit (0 bis 1). */
  poise: number;
  /** Folgen von Schlägen und Überrollen am Boden (≥ DEATH_TRAUMA = tot). */
  trauma: number;
  /** Wie lange die Figur liegt (Sekunden, aus dem Schlüssel), bewusst und bewusstlos. */
  lie: number;
  koLie: number;
  /** Richtung des letzten Schlags (Daten-Koordinaten, Einheit), Zeit seitdem, Wucht des letzten Treffers. */
  dirX: number;
  dirY: number;
  sinceHit: number;
  lastForce: number;
  /** Hat der letzte Treffer den Kopf getroffen? Auf welcher Seite? */
  zone: Zone;
  side: 1 | -1;
  /** Kann die Figur weglaufen (Passanten ja, Leute in Szenen stehen fest)? */
  canFlee: boolean;
  /** Der Gegner im Faustkampf (nur in der Phase `fight`). */
  fighter: Fighter | null;
  /** Wie sich ein Umstehender verhält (nur mit `gawk`). */
  bystander: Bystander | null;
  /** Wurde die Figur bewusstlos oder tot, ohne dass sie liegt (Fall läuft)? */
  koPending: boolean;
  deadPending: boolean;
  /** Miene, die nach der Aufregung bleibt. */
  lingerMood: Mood;
  key: string;
  /** Der Sturz wurde gemeldet (Rechnung des Falls läuft in fall.ts). */
  fallSent: boolean;
  /** Hat die Figur aufgegeben (zu wenig Gesundheit)? Dann hebt sie beim Weglaufen abwehrend die Hand. */
  yielded: boolean;
  /** Wann (Sekunden nach Fluchtbeginn) sich die Figur einmal über die Schulter umsieht. */
  glanceAt: number;
}

export function newReaction(key: string, canFlee: boolean): ReactionState {
  const temper = temperOf(key);
  const rng = keyedRandom(`fight:lie:${key}`);
  const effective: Temper = !canFlee && temper === 'coward' ? 'steady' : temper;
  const maxHealth = TOUGHNESS[effective] * (0.88 + 0.28 * rng());
  return {
    phase: 'idle',
    t: 0,
    hits: 0,
    // Wer nicht weglaufen kann, stellt sich (statt zu fliehen).
    temper: effective,
    health: maxHealth,
    maxHealth,
    poise: POISE_MAX[effective],
    trauma: 0,
    lie: TIMING.lieMin + rng() * TIMING.lieSpan,
    koLie: TIMING.koMin + rng() * TIMING.koSpan,
    dirX: 0,
    dirY: 1,
    sinceHit: 99,
    lastForce: 0,
    zone: 'body',
    side: 1,
    canFlee,
    fighter: null,
    bystander: null,
    koPending: false,
    deadPending: false,
    lingerMood: 'neutral',
    key,
    fallSent: false,
    yielded: false,
    glanceAt: 2 + 2 * keyedRandom(`fight:glance:${key}`)(),
  };
}

const isLyingPhase = (phase: Phase): boolean => phase === 'down' || phase === 'ko' || phase === 'dead';
/** Liegt die Figur (oder fällt, steht auf)? Dann steht sie nicht und kann nicht gehen. */
export const isDown = (state: ReactionState): boolean =>
  state.phase === 'fall' || isLyingPhase(state.phase) || state.phase === 'rise';
export const isDead = (state: ReactionState): boolean => state.phase === 'dead';
export const isUnconscious = (state: ReactionState): boolean => state.phase === 'ko' || state.phase === 'dead';
/** Schlägt die Figur gerade (Ausholen bis Rückzug)? Zählt für die Grenze von zwei Angreifern. */
export const isAttacking = (state: ReactionState): boolean =>
  state.phase === 'fight' &&
  !!state.fighter &&
  (state.fighter.stage === 'windup' || state.fighter.stage === 'strike' || state.fighter.stage === 'recover');

const enter = (state: ReactionState, phase: Phase): void => {
  state.phase = phase;
  state.t = 0;
};

/** Wer wegläuft, zuckt nur kurz zusammen (0,3 s) und rennt dann; alle anderen taumeln länger, je nach Wucht. */
export const staggerTime = (state: ReactionState): number =>
  state.temper === 'coward' && state.canFlee
    ? TIMING.flinch
    : TIMING.stagger + TIMING.staggerPerForce * state.lastForce;

/** Die Figur nimmt den Kampf auf (Stil nach Wesen). */
const startFight = (state: ReactionState): void => {
  state.fighter = newFighter(state.key, STYLE_OF[state.temper]);
  enter(state, 'fight');
};

export type Outcome = 'none' | 'stagger' | 'fall' | 'ko' | 'dead' | 'twitch';

export interface StrikeSpec {
  /** Richtung des Schlags in Daten-Koordinaten (vom Schlagenden zur Figur). */
  dirX: number;
  dirY: number;
  force: number;
  zone: Zone;
  source: StrikeSource;
  side?: 1 | -1;
}

/** Was ein Schlag bewirkt (rein gerechnet, der Aufrufer setzt es um). */
export interface StrikeResult {
  outcome: Outcome;
  /** Schaden an der Gesundheit. */
  damage: number;
  /** Ging die Figur durch diesen Treffer bewusstlos zu Boden (oder lag sie schon)? */
  ko: boolean;
}

/**
 * Ein Treffer: ändert Gesundheit, Standfestigkeit und Ablauf. Wer steht, taumelt oder fällt; wer liegt, zuckt
 * (bewusstlos kommen Schläge und Überrollen als Trauma zusammen: genug davon und die Figur ist tot).
 */
export function strike(state: ReactionState, spec: StrikeSpec): StrikeResult {
  const none: StrikeResult = { outcome: 'none', damage: 0, ko: false };
  if (state.phase === 'dead' || state.phase === 'fall') return none;
  const len = Math.hypot(spec.dirX, spec.dirY) || 1;
  state.dirX = spec.dirX / len;
  state.dirY = spec.dirY / len;
  state.sinceHit = 0;
  state.hits++;
  state.lastForce = spec.force;
  state.zone = spec.zone;
  state.side = spec.side ?? 1;
  const damage = spec.force * ZONE_DAMAGE[spec.zone] * 0.75;
  const vehicle = spec.source === 'vehicle';

  // Wer am Boden liegt (bewusstlos oder nicht), kann noch mehr abbekommen.
  if (isLyingPhase(state.phase) || state.phase === 'rise') {
    const unconscious = state.phase === 'ko';
    state.health = Math.max(0, state.health - damage * 0.6);
    const weight = vehicle ? 1 : unconscious ? 0.7 : 0.35;
    state.trauma += spec.force >= (vehicle ? 0.2 : 0.3) ? spec.force * weight : 0;
    if (state.trauma >= DEATH_TRAUMA && unconscious) {
      enter(state, 'dead');
      return { outcome: 'dead', damage, ko: true };
    }
    if (state.phase !== 'ko' && state.health <= 0) {
      enter(state, 'ko');
      return { outcome: 'ko', damage, ko: true };
    }
    // Wer wieder aufsteht, wird erneut niedergeschlagen: zurück ins Liegen.
    if (state.phase === 'rise') enter(state, 'down');
    return { outcome: 'twitch', damage, ko: unconscious };
  }

  state.health = Math.max(0, state.health - damage);
  // Auto: tötet ab KILL_FORCE, schlägt ab KNOCKOUT_FORCE bewusstlos.
  if (vehicle && spec.force >= KILL_FORCE) {
    state.deadPending = true;
    enter(state, 'fall');
    return { outcome: 'dead', damage, ko: true };
  }
  if ((vehicle && spec.force >= KNOCKOUT_FORCE) || state.health <= 0) {
    state.koPending = true;
    enter(state, 'fall');
    return { outcome: 'ko', damage, ko: true };
  }
  // Wer wegläuft (oder gleich wegläuft), wird von leichten Treffern nur ins Stolpern gebracht, nicht umgeworfen.
  const runner =
    state.temper === 'coward' &&
    state.canFlee &&
    (state.phase === 'idle' || state.phase === 'stagger' || state.phase === 'flee');
  const poiseCost =
    ((spec.force * POISE_ZONE[spec.zone] * 1.1) / (0.55 + 0.45 * TOUGHNESS[state.temper])) *
    (runner ? RUNNER_POISE : 1);
  state.poise = Math.max(0, state.poise - poiseCost);
  if (
    vehicle ||
    (state.poise <= 0 && !(runner && spec.force < KNOCKDOWN_FORCE)) ||
    (spec.force >= KNOCKDOWN_FORCE && state.poise < HEAVY_FLOOR * POISE_MAX[state.temper])
  ) {
    enter(state, 'fall');
    return { outcome: 'fall', damage, ko: false };
  }
  // Mitten im Schlag wirft ein leichter Treffer den Draufgänger nicht aus der Bahn (Panzerung): kein Taumeln.
  if (state.phase === 'fight' && state.fighter && shrug(state, spec.force))
    return { outcome: 'twitch', damage, ko: false };
  enter(state, 'stagger');
  return { outcome: 'stagger', damage, ko: false };
}

function shrug(state: ReactionState, force: number): boolean {
  return !!state.fighter && shrugsOff(state.fighter, force);
}

/** Fallart, Seite und Richtung aus Schlüssel, Schubrichtung und Zone (fest, keine Zufallswürfe der Laufzeit). */
export function chooseFall(
  key: string,
  hit: { px: number; pz: number; zone: Zone; force: number; source: StrikeSource },
  ko: boolean,
): { kind: FallKind; dir: [number, number]; mirror: 1 | -1 } {
  const rng = keyedRandom(`fight:fall:${key}:${Math.round(hit.force * 10)}`);
  const roll = rng();
  const mirror: 1 | -1 = rng() < 0.5 ? 1 : -1;
  const len = Math.hypot(hit.px, hit.pz) || 1;
  const push: [number, number] = [hit.px / len, hit.pz / len];
  // Von hinten geschubst: nach vorn. Von der Seite: zur Seite.
  const fromBehind = push[1] > 0.55;
  const sideways = Math.abs(push[0]) > 0.75;
  let kind: FallKind;
  if (ko && roll < 0.3) kind = 'limp';
  else if (sideways) kind = 'side';
  else if (fromBehind) kind = roll < 0.45 ? 'knees' : 'forward';
  else if (hit.source === 'vehicle') kind = roll < 0.7 ? 'back' : 'side';
  else if (hit.zone === 'body' && roll < 0.55) kind = roll < 0.3 ? 'knees' : 'forward';
  else kind = roll < 0.62 ? 'back' : 'side';
  // Beim Doppeltklappen geht der Körper nach vorn, sonst in Schubrichtung (seitlich: auf die gewürfelte Seite).
  let dir: [number, number] = push;
  if (kind === 'knees' || kind === 'forward') dir = [push[0] * 0.3, 1];
  else if (kind === 'side')
    dir = Math.abs(push[0]) > 0.5 ? [Math.sign(push[0]), push[1] * 0.3] : [mirror, push[1] * 0.45];
  else if (kind === 'limp') dir = [push[0] * 0.5, push[1] * 0.5 || -0.3];
  const dl = Math.hypot(dir[0], dir[1]) || 1;
  return { kind, dir: [dir[0] / dl, dir[1] / dl], mirror };
}

/** Plan für fall.ts aus den Angaben zum Treffer. */
export function fallPlanOf(
  key: string,
  hit: { px: number; pz: number; zone: Zone; force: number; source: StrikeSource },
  ko: boolean,
  velocity: [number, number],
): FallPlan {
  const c = chooseFall(key, hit, ko);
  return { kind: c.kind, dir: c.dir, force: hit.force, ko, velocity, mirror: c.mirror, seed: key };
}

/**
 * Etwas Schlimmes passiert in der Nähe: Wer sich nicht fürchtet, bleibt stehen und schaut hin, manche rennen weg, einzelne
 * filmen mit dem Handy oder gehen in die Hocke. `near` = Meter zum Geschehen, `friend` = gehört zur Gruppe des Opfers
 * (hilft manchmal mit).
 */
export function alarm(
  state: ReactionState,
  severity: 'fight' | 'ko' | 'dead',
  options: { near?: number; friend?: boolean } = {},
): Bystander | 'help' | null {
  if (state.phase !== 'idle' && state.phase !== 'calm') return null;
  const rng = keyedRandom(`fight:bystander:${state.key}:${severity}`);
  const roll = rng();
  const near = options.near ?? 9;
  if (
    severity === 'fight' &&
    options.friend &&
    state.temper !== 'coward' &&
    roll < (state.temper === 'tough' ? 0.4 : 0.15)
  ) {
    startFight(state);
    return 'help';
  }
  const fleeShare = severity === 'dead' ? 0.5 : severity === 'ko' ? 0.28 : 0.3;
  if (roll < fleeShare && state.canFlee) {
    state.lingerMood = 'scared';
    enter(state, 'flee');
    return 'flee';
  }
  if (!state.canFlee && roll < fleeShare) {
    // Wer nicht weg kann, duckt sich weg und schaut.
    state.bystander = 'gawk';
    state.lingerMood = 'scared';
    enter(state, 'gawk');
    return 'gawk';
  }
  // Schlägerei: einzelne filmen, andere weichen ein, zwei Schritte zurück.
  if (severity === 'fight' && roll > 0.82 && roll < 0.9) {
    state.bystander = 'film';
    state.lingerMood = 'neutral';
    enter(state, 'gawk');
    return 'film';
  }
  if (severity === 'fight' && roll >= 0.3 && roll < 0.45 && near < 7) {
    state.bystander = 'back';
    state.lingerMood = 'scared';
    enter(state, 'gawk');
    return 'gawk';
  }
  if (severity !== 'fight' && near < 7 && roll > 0.9) {
    state.bystander = 'kneel';
    state.lingerMood = 'scared';
    enter(state, 'gawk');
    return 'kneel';
  }
  if (severity !== 'fight' && roll > 0.68) {
    state.bystander = 'film';
    state.lingerMood = 'scared';
    enter(state, 'gawk');
    return 'film';
  }
  if (roll < 0.9) {
    state.bystander = 'gawk';
    state.lingerMood = severity === 'fight' ? 'neutral' : 'scared';
    enter(state, 'gawk');
    return 'gawk';
  }
  return null;
}

/** Die Figur flieht jetzt (das Wegnetz setzt der Aufrufer um). */
export const isFleeing = (state: ReactionState): boolean => state.phase === 'flee';

/** Ereignisse, die ein Schritt auslösen kann; der Aufrufer setzt sie um. */
export type ReactionEvent = 'fall' | 'rise' | 'attack-land';

export interface ReactionFrame {
  gesture: GestureKind | null;
  mood: Mood | null;
  /** Augen zu (0 bis 1) und Schmerz im Gesicht (0 bis 1). */
  shut: number;
  pain: number;
  /** Die Figur wird vom Ablauf gehalten (kein Gehen des Passanten). */
  frozen: boolean;
  fleeing: boolean;
  /** Der Fliehende sieht sich gerade nach dem Verfolger um. */
  glance: boolean;
  /** Mitte der Reaktion zum Hinsehen (Umstehende schauen auf den Ort des Schlags). */
  looks: boolean;
  /** Ist die Reaktion vorbei und die Figur wieder ganz normal? */
  done: boolean;
  /** Tempo des Rückstoßes (m/s) in Richtung des Schlags: Taumeln mit echten Schritten. */
  knockSpeed: number;
  /** Hocke (0 bis 1). */
  crouch: number;
  /** Liegt der Körper am Boden (Fall läuft oder ruht)? */
  ragdoll: boolean;
  /** Das Aufstehen läuft: Fortschritt 0 bis 1 (sonst −1). */
  rise: number;
  /** Benommen nach dem Aufstehen (Schwanken). */
  dazed: boolean;
  /** Der Kampf: Bewegung, Haltung und Schlag (nur in der Phase `fight`). */
  fight: FighterFrame | null;
  /** Der Gegenschlag, der in diesem Schritt trifft. */
  attack: AttackKind | null;
  events: ReactionEvent[];
}

export interface StepInput {
  /** Hat der Körper sich beruhigt (Fall zu Ende)? */
  settled?: boolean;
  /** Abstand zum Spieler (Meter) und Winkel zwischen Blickrichtung und Spieler. */
  playerDist?: number;
  playerAngle?: number;
  /** Wie viele greifen schon an (außer dieser Figur)? Ab zwei hält sie sich zurück. */
  attackers?: number;
}

/** Ein Schritt weiter (dt Sekunden): ändert den Ablauf und liefert, wie die Figur gerade aussieht. */
export function stepReaction(state: ReactionState, dt: number, input: StepInput = {}): ReactionFrame {
  state.t += dt;
  state.sinceHit += dt;
  if (state.sinceHit > POISE_REGEN.delay && state.poise < POISE_MAX[state.temper] && !isLyingPhase(state.phase)) {
    state.poise = Math.min(
      POISE_MAX[state.temper],
      state.poise + POISE_REGEN.perSecond * dt * (state.temper === 'tough' ? 1.3 : 1),
    );
  }
  const events: ReactionEvent[] = [];
  const near = input.playerDist ?? 99;
  let fightFrame: FighterFrame | null = null;
  // Übergänge.
  switch (state.phase) {
    case 'stagger':
      if (state.t >= staggerTime(state)) {
        // Nach dem Taumeln entscheidet das Wesen: fliehen oder kämpfen (auch die, die sich nur decken).
        if (state.temper === 'coward' && state.canFlee) enter(state, 'flee');
        else if (near < 9) startFight(state);
        else {
          state.lingerMood = 'angry';
          enter(state, 'calm');
        }
      }
      break;
    case 'fight': {
      const fighter = state.fighter;
      if (!fighter) {
        enter(state, 'calm');
        break;
      }
      fightFrame = stepFighter(fighter, {
        dt,
        dist: near,
        angle: input.playerAngle ?? 0,
        health: state.health / state.maxHealth,
        canFlee: state.canFlee,
        attackers: input.attackers ?? 0,
      });
      if (fightFrame.land) events.push('attack-land');
      if (fightFrame.yields) {
        state.yielded = true;
        state.lingerMood = 'scared';
        enter(state, 'flee');
        state.fighter = null;
      } else if (near > 9 || (state.temper !== 'tough' && state.t >= TIMING.fightGiveUp && near > 3)) {
        state.lingerMood = state.temper === 'coward' ? 'scared' : 'angry';
        state.fighter = null;
        enter(state, 'calm');
      }
      break;
    }
    case 'fall':
      if (!state.fallSent) {
        state.fallSent = true;
        events.push('fall');
      }
      // Liegen, sobald der Körper ruht (oder nach höchstens ein paar Sekunden).
      if ((input.settled && state.t > 0.5) || state.t > 5) {
        state.fallSent = false;
        enter(state, state.deadPending ? 'dead' : state.koPending ? 'ko' : 'down');
        state.deadPending = false;
        state.koPending = false;
      }
      break;
    case 'down':
      if (state.t >= state.lie) {
        enter(state, 'rise');
        events.push('rise');
      }
      break;
    case 'ko':
      if (state.t >= state.koLie) {
        // Wer bewusstlos war, kommt mit halber Gesundheit zu sich.
        state.health = state.maxHealth * 0.5;
        state.poise = 0.6;
        state.trauma *= 0.5;
        enter(state, 'rise');
        events.push('rise');
      }
      break;
    case 'rise':
      if (state.t >= TIMING.rise) enter(state, 'dazed');
      break;
    case 'dazed':
      if (state.t >= TIMING.dazed) {
        state.lingerMood = state.temper === 'tough' ? 'angry' : 'scared';
        if (state.temper === 'coward' && state.canFlee) enter(state, 'flee');
        else if (state.temper === 'tough' && near < 8) startFight(state);
        else enter(state, 'calm');
      }
      break;
    case 'gawk':
      if (state.t >= (state.bystander === 'gawk' || state.bystander === null ? TIMING.gawk : TIMING.gawkDead))
        enter(state, 'calm');
      break;
    case 'calm':
      if (state.t >= TIMING.linger) {
        state.bystander = null;
        enter(state, 'idle');
      }
      break;
    default:
      break;
  }

  const frame: ReactionFrame = {
    gesture: null,
    mood: null,
    shut: 0,
    pain: 0,
    frozen: false,
    fleeing: false,
    glance: false,
    looks: false,
    done: false,
    knockSpeed: 0,
    crouch: 0,
    ragdoll: false,
    rise: -1,
    dazed: false,
    fight: null,
    attack: fightFrame?.land ?? null,
    events,
  };
  const painNow = clamp(state.lastForce * 2.2, 0, 1) * Math.exp(-state.sinceHit / 6);
  const fightMood: Mood = state.temper === 'coward' ? 'scared' : 'angry';
  switch (state.phase) {
    case 'idle':
      frame.done = true;
      break;
    case 'stagger': {
      // Rückstoß: schnell weg vom Schlag, dann ausklingen (Schritte nach hinten, kein Rutschen).
      const total = staggerTime(state);
      const left = clamp(1 - state.t / total, 0, 1);
      frame.knockSpeed = (0.7 + 2.3 * state.lastForce) * left;
      frame.gesture = 'hit';
      frame.mood = fightMood;
      frame.pain = Math.max(painNow, 0.5);
      frame.frozen = true;
      break;
    }
    case 'fight':
      frame.fight = fightFrame;
      frame.mood = state.temper === 'steady' || state.temper === 'coward' ? 'scared' : 'angry';
      frame.pain = painNow * 0.5;
      frame.frozen = true;
      frame.gesture = fightFrame?.moving ? 'stance' : null;
      break;
    case 'fall':
      frame.mood = 'scared';
      frame.pain = Math.max(painNow, 0.7);
      frame.shut = state.koPending || state.deadPending ? 1 : 0;
      frame.frozen = true;
      frame.ragdoll = true;
      break;
    case 'down':
      frame.mood = 'scared';
      frame.pain = Math.max(painNow, 0.6) * Math.exp(-state.t / 3);
      frame.shut = state.t < 0.7 ? 0.6 : 0;
      frame.frozen = true;
      frame.ragdoll = true;
      break;
    case 'ko':
      frame.mood = 'neutral';
      frame.shut = 1;
      frame.frozen = true;
      frame.ragdoll = true;
      break;
    case 'dead':
      frame.mood = 'neutral';
      frame.shut = 1;
      frame.frozen = true;
      frame.ragdoll = true;
      break;
    case 'rise':
      frame.mood = 'scared';
      frame.pain = 0.5;
      frame.frozen = true;
      frame.rise = clamp(state.t / TIMING.rise, 0, 1);
      frame.ragdoll = state.t < TIMING.rise;
      break;
    case 'dazed':
      frame.mood = 'scared';
      frame.pain = 0.4;
      frame.frozen = true;
      frame.dazed = true;
      frame.gesture = 'stance';
      break;
    case 'flee':
      frame.mood = 'scared';
      frame.fleeing = true;
      // Wer aufgegeben hat, hebt beim Weggehen abwehrend die Hand; alle sehen sich einmal um.
      if (state.yielded && state.t < YIELD_HAND) frame.gesture = 'guard';
      frame.glance = state.t >= state.glanceAt && state.t < state.glanceAt + GLANCE_SECONDS;
      break;
    case 'gawk':
      frame.mood = state.lingerMood === 'neutral' ? null : state.lingerMood;
      frame.frozen = true;
      frame.looks = true;
      if (state.bystander === 'film') frame.gesture = 'film';
      if (state.bystander === 'kneel') frame.crouch = ease(state.t / 0.7);
      break;
    case 'calm':
      // Nach der Aufregung geht es weiter, aber die Miene bleibt (Schreck, Wut), statt gleich ruhig zu sein.
      frame.mood = state.lingerMood === 'neutral' ? null : state.lingerMood;
      break;
  }
  return frame;
}

/** Trifft ein Schlag des Gegners den Spieler? Er muss in Reichweite und im Blickfeld sein (Zurückweichen, Seitwärts oder Blocken entgeht). */
export function attackLands(
  attack: AttackKind,
  geometry: { dist: number; angle: number; blocking: boolean },
): 'hit' | 'blocked' | 'miss' {
  if (geometry.dist > PUNCH_REACH[attack] || Math.abs(geometry.angle) > 0.62) return 'miss';
  return geometry.blocking ? 'blocked' : 'hit';
}

/** Schaden am Spieler je Gegenschlag (Anteil der vollen Gesundheit). */
export const ATTACK_DAMAGE: Readonly<Record<AttackKind, number>> = PUNCH_DAMAGE;

/** Ein Treffer, der den Schlag abbricht, aber nicht umwirft (Stufe der Gegenseite zurücksetzen). */
export const flinchFighter = (state: ReactionState): void => {
  if (state.fighter) interrupt(state.fighter, 'flinch');
};
