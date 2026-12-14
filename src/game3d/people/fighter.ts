// Ein echter Gegner im Faustkampf (reine Rechnung, getestet in fighter.test.ts): Wer sich wehrt, geht in den Kampfstand,
// kommt auf den Spieler zu, hält Abstand (umkreist ihn, tritt vor und zurück), schlägt Kombinationen aus Jab, Cross und
// gelegentlich Schwinger mit sichtbarem Ausholen, deckt sich, weicht aus und gibt bei zu wenig Gesundheit auf. Der
// Ablauf ist eine kleine Zustandsmaschine; jede Entscheidung würfelt fest aus dem Schlüssel der Figur und einem Zähler
// (`keyedRandom`), nie mit dem Zufall der Laufzeit. Die Zahlen stehen als Daten oben.

import { keyedRandom } from '../../core';
import { impactTime, PUNCH_TIMING, type PunchKind, punchLength } from './boxingMoves';

/** Wie die Gegenwehr aussieht: Angriffslust, Reichweite, Trefferflächen (Daten je Typ). */
export interface Style {
  /** Wie oft aus der Bereitschaft ein Angriff wird (0 bis 1). */
  aggression: number;
  /** Kombinationen mit Gewicht (Schläge nacheinander). */
  combos: readonly { moves: readonly PunchKind[]; weight: number }[];
  /** Wahrscheinlichkeit, einen Schlag des Spielers abzuwehren (Deckung) und ihm auszuweichen. */
  block: number;
  slip: number;
  /** Tempo des Zugehens (m/s). */
  approach: number;
  /** Hält ein leichter Treffer (unter dieser Wucht) mitten im Schlag den Angriff nicht auf? */
  armor: number;
  /** Gibt auf, wenn die Gesundheit unter diesen Anteil fällt (0 = kämpft bis zum K.o.). */
  yields: number;
  /** Sekunden Ruhe in Bereitschaft vor der nächsten Entscheidung, kürzer = unruhiger. */
  dwell: readonly [number, number];
}

export const STYLES = {
  /** Wer sich stellt und zuschlägt. */
  brawler: {
    aggression: 0.92,
    combos: [
      { moves: ['jab'], weight: 0.22 },
      { moves: ['jab', 'cross'], weight: 0.34 },
      { moves: ['jab', 'cross', 'hook'], weight: 0.2 },
      { moves: ['cross'], weight: 0.12 },
      { moves: ['hook'], weight: 0.12 },
    ],
    block: 0.42,
    slip: 0.14,
    approach: 2.2,
    armor: 0.4,
    yields: 0.18,
    dwell: [0.25, 0.55],
  },
  /** Wer sich eher deckt und schubst, wenn man zu nah kommt. */
  guarder: {
    aggression: 0.42,
    combos: [
      { moves: ['shove'], weight: 0.7 },
      { moves: ['jab'], weight: 0.3 },
    ],
    block: 0.62,
    slip: 0.1,
    approach: 1.5,
    armor: 0,
    yields: 0.3,
    dwell: [0.45, 0.9],
  },
} as const satisfies Record<string, Style>;
export type StyleId = keyof typeof STYLES;

/** Reichweite je Schlag (Meter, von Körpermitte zu Körpermitte). */
export const PUNCH_REACH: Record<PunchKind, number> = { jab: 1.05, cross: 1.08, hook: 0.98, shove: 0.95 };
/** Schaden am Spieler je Schlag (Anteil der vollen Gesundheit) und wie viel davon ein Block durchlässt. */
export const PUNCH_DAMAGE: Record<PunchKind, number> = { jab: 0.085, cross: 0.14, hook: 0.19, shove: 0.035 };
export const BLOCKED_SHARE = 0.15;
/** Der Abstand, den der Gegner im Kampf hält (Meter), und das Zeitfenster der Bereitschaft. */
/** So lange hält eine Abwehr die Deckung oben (Sekunden). */
export const BLOCK_HOLD = 0.75;

export const FIGHT_RANGE = { near: 0.72, far: 1.0 } as const;

export type Stage = 'approach' | 'ready' | 'windup' | 'strike' | 'recover' | 'block' | 'slip' | 'back';

export interface Fighter {
  style: StyleId;
  stage: Stage;
  /** Sekunden in der Stufe. */
  t: number;
  /** Laufende Kombination und Stelle darin. */
  combo: readonly PunchKind[];
  index: number;
  /** Umkreisen: Richtung (±1) und wie lange noch. */
  strafe: 1 | -1;
  strafeLeft: number;
  /** Bereitschaft: bis wann gewartet wird. */
  dwellLeft: number;
  /** Zähler für feste Würfe. */
  rolls: number;
  /** Hat der laufende Schlag schon getroffen (bewertet)? */
  landed: boolean;
  /** Wie lange der Gegner am Stück nicht mehr ans Zuschlagen kam (Sekunden), damit er nicht ewig kreist. */
  idle: number;
  key: string;
}

export function newFighter(key: string, style: StyleId): Fighter {
  return {
    style,
    stage: 'approach',
    t: 0,
    combo: [],
    index: 0,
    strafe: keyedRandom(`fight:strafe:${key}`)() < 0.5 ? 1 : -1,
    strafeLeft: 0.8,
    dwellLeft: 0.3,
    rolls: 0,
    landed: false,
    idle: 0,
    key,
  };
}

export interface FighterInput {
  dt: number;
  /** Abstand zum Spieler (Mitte zu Mitte) und Winkel zwischen Blickrichtung und Spieler (Bogenmaß, ≥ 0). */
  dist: number;
  angle: number;
  /** Anteil der Gesundheit (0 bis 1) und ob die Figur weglaufen kann. */
  health: number;
  canFlee: boolean;
  /** Wie viele andere gerade schlagen (ab zwei hält sich dieser zurück). */
  attackers: number;
}

export interface FighterFrame {
  /** Bewegung (m/s): auf den Spieler zu (negativ = zurück) und seitlich um ihn herum. */
  forward: number;
  side: number;
  /** Wie schnell sich die Figur zum Spieler dreht (rad/s); 0 = Blickrichtung gesperrt. */
  turnRate: number;
  /** Welche Haltung gezeigt wird: Kampfstand oder ein Schlag mit Zeit darin. */
  pose: { kind: 'stance' | 'block' | 'slip' | PunchKind; t: number };
  /** Gegen den Spieler gerichteter Schlag, der in diesem Schritt trifft (Art), sonst null. */
  land: PunchKind | null;
  /** Gerade im Schlag (Ausholen bis Rückzug): zählt für die Grenze von Angreifern. */
  striking: boolean;
  /** Gibt auf (läuft weg oder lässt es sein). */
  yields: boolean;
  /** Gerade in Bewegung (Gang statt Stand)? */
  moving: boolean;
}

const roll = (f: Fighter, purpose: string): number => keyedRandom(`fight:ai:${f.key}:${purpose}:${f.rolls++}`)();
const between = (r: number, [a, b]: readonly [number, number]): number => a + (b - a) * r;

const enter = (f: Fighter, stage: Stage): void => {
  f.stage = stage;
  f.t = 0;
};

/** Eine Kombination wählen (nach Gewicht). */
function pickCombo(f: Fighter): readonly PunchKind[] {
  const combos = STYLES[f.style].combos;
  const total = combos.reduce((a, c) => a + c.weight, 0);
  let r = roll(f, 'combo') * total;
  for (const c of combos) {
    r -= c.weight;
    if (r <= 0) return c.moves;
  }
  return combos[0].moves;
}

/** Der Spieler schlägt zu: Wehrt der Gegner ab, weicht er aus, oder trifft es ihn? */
export function answerPunch(f: Fighter, heavy: boolean): 'block' | 'slip' | 'hit' {
  const s = STYLES[f.style];
  // Mitten im Schlag oder beim Ausholen ist keine Hand frei (Konter), im Rückzug auch nicht.
  if (f.stage === 'windup' || f.stage === 'strike' || f.stage === 'recover' || f.stage === 'back') return 'hit';
  if (f.stage === 'block') return 'block';
  const r = roll(f, 'answer');
  const factor = heavy ? 0.55 : 1;
  if (r < s.block * factor) return 'block';
  if (f.stage === 'ready' && r < (s.block + s.slip) * factor) return 'slip';
  return 'hit';
}

/** Der Gegner wurde getroffen und taumelt nicht: Er muss die Stufe verlassen (Schlag abgebrochen, Block). */
export function interrupt(f: Fighter, kind: 'block' | 'slip' | 'flinch'): void {
  if (kind === 'flinch') {
    f.combo = [];
    enter(f, 'ready');
    f.dwellLeft = 0.2;
    return;
  }
  // Eine laufende Abwehr hält weiter, wird aber nicht verlängert (sonst blockt, wer immer nachschlägt, ewig).
  if (kind === 'block' && f.stage === 'block') return;
  enter(f, kind);
}

/** Hält ein Treffer der Wucht `force` den Schlag nicht auf (Panzerung des Draufgängers)? */
export function shrugsOff(f: Fighter, force: number): boolean {
  const s = STYLES[f.style];
  return (f.stage === 'windup' || f.stage === 'strike') && force < s.armor;
}

/** Ein Schritt weiter. */
export function stepFighter(f: Fighter, input: FighterInput): FighterFrame {
  const s = STYLES[f.style];
  const { dt, dist } = input;
  f.t += dt;
  f.dwellLeft -= dt;
  f.strafeLeft -= dt;
  const frame: FighterFrame = {
    forward: 0,
    side: 0,
    turnRate: 6,
    pose: { kind: 'stance', t: 0 },
    land: null,
    striking: false,
    yields: false,
    moving: false,
  };
  if (input.health <= s.yields && s.yields > 0 && input.canFlee) {
    frame.yields = true;
    return frame;
  }
  const startCombo = (): void => {
    f.combo = pickCombo(f);
    f.index = 0;
    f.landed = false;
    enter(f, 'windup');
  };
  const reach = (kind: PunchKind): number => PUNCH_REACH[kind];

  switch (f.stage) {
    case 'approach': {
      f.idle += dt;
      if (dist > FIGHT_RANGE.far) {
        frame.forward = s.approach;
        frame.moving = true;
        frame.turnRate = 7;
      } else {
        enter(f, 'ready');
        f.dwellLeft = between(roll(f, 'dwell'), s.dwell) * 0.5;
      }
      break;
    }
    case 'ready': {
      f.idle += dt;
      frame.turnRate = 5;
      // Abstand halten: nicht zu weit, nicht zu nah; dazwischen umkreisen.
      if (dist > FIGHT_RANGE.far + 0.25) {
        frame.forward = s.approach * 0.8;
        frame.moving = true;
      } else if (dist < FIGHT_RANGE.near) {
        frame.forward = -1.1;
        frame.moving = true;
      } else if (f.strafeLeft > 0) {
        frame.side = 0.55 * f.strafe;
        // Vor und zurück im Rhythmus (Fußarbeit): Der Abstand pendelt um die Mitte.
        frame.forward = 0.25 * Math.sin(f.t * 5.5);
        frame.moving = true;
      } else if (f.strafeLeft < -0.3) {
        f.strafe = roll(f, 'strafe') < 0.5 ? 1 : -1;
        f.strafeLeft = 0.5 + roll(f, 'strafe-len') * 0.8;
      }
      if (f.dwellLeft <= 0) {
        const want = roll(f, 'attack') < s.aggression;
        const crowded = input.attackers >= 2;
        // Wer zu lange nur kreist, schlägt zu.
        if ((want || f.idle > 2.2) && !crowded && dist <= FIGHT_RANGE.far + 0.15) {
          f.idle = 0;
          startCombo();
        } else if (dist > FIGHT_RANGE.far + 0.15) enter(f, 'approach');
        else f.dwellLeft = between(roll(f, 'dwell'), s.dwell);
      }
      break;
    }
    case 'windup': {
      const kind = f.combo[f.index];
      const timing = PUNCH_TIMING[kind];
      // Verbundene Schläge setzen schneller an.
      const speed = f.index > 0 ? 1.3 : 1;
      const need = timing.windup / speed;
      frame.striking = true;
      frame.pose = { kind: kind, t: Math.min(timing.windup, (f.t / need) * timing.windup) };
      // Auf den Spieler zugehen, wenn er zu weit weg ist (Ausfallschritt); Blick folgt, bis kurz vor dem Schlag.
      if (dist > reach(kind) - 0.2) {
        frame.forward = 1.5;
        frame.moving = true;
      }
      frame.turnRate = f.t < need * 0.55 ? 3.2 : 0;
      if (f.t >= need) enter(f, 'strike');
      break;
    }
    case 'strike': {
      const kind = f.combo[f.index];
      const timing = PUNCH_TIMING[kind];
      frame.striking = true;
      frame.turnRate = 0;
      frame.pose = { kind, t: timing.windup + f.t };
      const hitAt = impactTime(kind) - timing.windup;
      if (!f.landed && f.t >= hitAt) {
        f.landed = true;
        frame.land = kind;
      }
      if (f.t >= timing.strike) enter(f, 'recover');
      break;
    }
    case 'recover': {
      const kind = f.combo[f.index];
      const timing = PUNCH_TIMING[kind];
      const more = f.index + 1 < f.combo.length;
      frame.striking = true;
      frame.turnRate = more ? 5 : 3;
      frame.pose = { kind, t: timing.windup + timing.strike + f.t };
      const need = more ? timing.recover * 0.45 : timing.recover;
      if (f.t >= need) {
        if (more) {
          f.index++;
          f.landed = false;
          enter(f, 'windup');
        } else {
          f.combo = [];
          // Nach der Kombination: kurz zurück oder gleich wieder in Bereitschaft.
          if (roll(f, 'after') < 0.35) enter(f, 'back');
          else {
            enter(f, 'ready');
            f.dwellLeft = between(roll(f, 'dwell'), s.dwell);
          }
        }
      }
      break;
    }
    case 'block': {
      frame.pose = { kind: 'block', t: f.t };
      frame.turnRate = 4;
      if (f.t >= BLOCK_HOLD) {
        // Nach dem Abwehren folgt oft der Gegenschlag.
        enter(f, 'ready');
        f.dwellLeft = roll(f, 'counter') < s.aggression * 0.6 ? 0.05 : between(roll(f, 'dwell'), s.dwell);
      }
      break;
    }
    case 'slip': {
      frame.pose = { kind: 'slip', t: f.t };
      frame.forward = f.t < 0.2 ? -1.4 : 0;
      frame.moving = frame.forward !== 0;
      if (f.t >= 0.4) {
        enter(f, 'ready');
        f.dwellLeft = roll(f, 'counter') < s.aggression * 0.7 ? 0.05 : between(roll(f, 'dwell'), s.dwell);
      }
      break;
    }
    case 'back': {
      frame.forward = -1.5;
      frame.moving = true;
      frame.turnRate = 5;
      if (f.t >= 0.4 || dist > FIGHT_RANGE.far + 0.5) {
        enter(f, 'ready');
        f.dwellLeft = between(roll(f, 'dwell'), s.dwell);
      }
      break;
    }
  }
  return frame;
}

export const COMBO_LENGTH = (moves: readonly PunchKind[]): number => moves.reduce((a, m) => a + punchLength(m), 0);
