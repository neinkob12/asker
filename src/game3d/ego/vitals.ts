/**
 * Zustand des Spielers im 3D-Labor (reine Rechnung, ohne DOM): Gesundheit, Joints, Geld und der Ablauf, wenn er zu Boden
 * geht. Noch keine Spielregeln, nur das Gefühl; die Regeln stehen hier an einer Stelle, damit sie sich testen lassen.
 *
 * Ablauf bei Gesundheit 0 (`hurt`):
 *  - `down`: Der Spieler liegt, die Kamera sackt zu Boden, das Bild verblasst. Nach `choiceDelay` erscheint das
 *    Auswahlfeld mit zwei Möglichkeiten; nach `downTimeout` Sekunden ohne Entscheidung gibt der Spieler auf.
 *  - Joint (`reviveWithJoint`, nur mit Vorrat): `smoking` (anzünden, ein Zug), dann `rising` (hochrappeln), die Gesundheit
 *    kommt teilweise zurück (`jointHealth`), danach ein paar Sekunden benommen (`dazed`). Ein Joint weniger.
 *  - Aufgeben (`giveUp`, auch nach Ablauf der Frist): `fading` (Schwarzblende), `black` (Zeile „Du wachst … auf“, in
 *    dieser Zeit ziehen Ort, Uhr und Geld um: `respawn`), `waking` (Blende auf). Voll gesund, weniger Schwarzgeld.
 * Tod durch Überfahren, Bahn oder hohen Fall läuft über dasselbe `hurt`.
 */
export const VITALS = {
  /** Sekunden nach dem letzten Treffer, bevor die Erholung beginnt. */
  regenDelay: 6,
  /** Erholung pro Sekunde (Anteil an der vollen Gesundheit). */
  regenPerSecond: 0.04,
  /** So lange hält der rote Rand nach einem Treffer, abhängig vom Schaden (Sekunden je 1.0 Schaden). */
  flashPerDamage: 3,
  /** Sekunden, in denen die Kamera zu Boden sackt, bevor das Auswahlfeld erscheint. */
  choiceDelay: 1.4,
  fallSeconds: 0.9,
  /** Sekunden am Boden, bis der Spieler von selbst aufgibt (zählt ab dem Hinfallen). */
  downTimeout: 20,
  /** Ein Joint: anzünden und ein Zug. */
  smokeSeconds: 4.2,
  /** Hochrappeln über die Knie. */
  riseSeconds: 2.2,
  /** Gesundheit nach einem Joint (Anteil an der vollen). */
  jointHealth: 0.35,
  /** Benommen nach dem Aufstehen: Sekunden und Tempo (Anteil). */
  dazedSeconds: 6,
  dazedSpeed: 0.72,
  /** Schwarzblende: zu, schwarz mit Text, wieder auf. */
  fadeOutSeconds: 1.2,
  blackSeconds: 3.2,
  wakeSeconds: 2.2,
  /** So viel Zeit vergeht bis zum Aufwachen (Minuten Spielzeit). */
  respawnMinutes: 360,
  /** Verlust beim Aufgeben: Anteil am Schwarzgeld, mindestens dieser Betrag (nie mehr, als da ist). */
  loseShare: 0.3,
  loseMin: 100,
  /** Vorrat zu Beginn im Labor. */
  startJoints: 2,
  /** Anfangsgeld im Labor (Euro). */
  startClean: 320,
  startDirty: 1250,
} as const;

export type Phase = 'alive' | 'down' | 'smoking' | 'rising' | 'fading' | 'black' | 'waking';

export interface Vitals {
  health: number;
  sinceHit: number;
  /** Roter Rand, 0 bis 1, klingt ab. */
  flash: number;
  phase: Phase;
  /** Sekunden in der aktuellen Phase. */
  time: number;
  joints: number;
  /** Sauberes Geld und Schwarzgeld in Euro. */
  clean: number;
  dirty: number;
  /** Letzter Verlust durch Aufgeben (Euro), 0 ohne. */
  lost: number;
  /** Restzeit der Benommenheit (Sekunden). */
  dazed: number;
  /** Spielzeit, die durch Aufgeben vergangen ist (Minuten, summiert). */
  awayMinutes: number;
  /** Nur zum Lesen, für ältere Tests: größer als 0, solange der Spieler nicht handlungsfähig ist. */
  readonly down: number;
}

/** Ereignisse eines Schritts: die Umgebung (Ort, Hände, Uhr) reagiert darauf. */
export type VitalsEvent = 'revived' | 'stood' | 'respawn' | 'awake' | 'gave-up';

export const newVitals = (): Vitals => ({
  health: 1,
  sinceHit: 99,
  flash: 0,
  phase: 'alive',
  time: 0,
  joints: VITALS.startJoints,
  clean: VITALS.startClean,
  dirty: VITALS.startDirty,
  lost: 0,
  dazed: 0,
  awayMinutes: 0,
  get down() {
    return this.phase === 'alive' ? 0 : 1;
  },
});

/** Ist der Spieler handlungsfähig (nicht am Boden, nicht in der Blende)? Benommen darf er noch handeln. */
export const isAlive = (v: Vitals): boolean => v.phase === 'alive';

function enter(v: Vitals, phase: Phase): void {
  v.phase = phase;
  v.time = 0;
}

/** Ein Treffer von der Gegenseite. Liefert true, wenn der Spieler dadurch zu Boden geht. */
export function hurt(v: Vitals, damage: number): boolean {
  if (v.phase !== 'alive' || !(damage > 0)) return false;
  v.health = Math.max(0, v.health - damage);
  v.sinceHit = 0;
  v.flash = Math.min(1, Math.max(v.flash, 0.35 + damage * 2));
  if (v.health <= 0) {
    enter(v, 'down');
    return true;
  }
  return false;
}

/** Zeigt das Auswahlfeld? Erst, wenn die Kamera unten ist. */
export function choiceVisible(v: Vitals): boolean {
  return v.phase === 'down' && v.time >= VITALS.choiceDelay;
}

/** Was das Auswahlfeld zeigt: Joints und Restzeit bis zum Aufgeben (Sekunden). */
export function choices(v: Vitals): { visible: boolean; canJoint: boolean; joints: number; remaining: number } {
  return {
    visible: choiceVisible(v),
    canJoint: v.joints > 0,
    joints: v.joints,
    remaining: Math.max(0, VITALS.downTimeout - v.time),
  };
}

/** Joint rauchen: nur am Boden und mit Vorrat. Liefert true, wenn es klappt (ein Joint weniger). */
export function reviveWithJoint(v: Vitals): boolean {
  if (!choiceVisible(v) || v.joints <= 0) return false;
  v.joints -= 1;
  enter(v, 'smoking');
  return true;
}

/** Aufgeben: nur am Boden (nach dem Fallen). Die Schwarzblende folgt. */
export function giveUp(v: Vitals): boolean {
  if (!choiceVisible(v)) return false;
  enter(v, 'fading');
  return true;
}

/** Wie viel Schwarzgeld beim Aufgeben weg ist: Anteil, mindestens `loseMin`, nie mehr als da ist, nie unter 0. */
export function respawnLoss(dirty: number): number {
  if (!(dirty > 0)) return 0;
  return Math.min(dirty, Math.max(VITALS.loseMin, Math.round(dirty * VITALS.loseShare)));
}

/** Wacht am festen Ort auf: voll gesund, weniger Schwarzgeld, Zeit vergangen. Liefert den Verlust. */
export function respawn(v: Vitals): number {
  const loss = respawnLoss(v.dirty);
  v.dirty -= loss;
  v.lost = loss;
  v.health = 1;
  v.sinceHit = 99;
  v.flash = 0;
  v.dazed = 0;
  v.awayMinutes += VITALS.respawnMinutes;
  return loss;
}

/** Ein Schritt; liefert die Ereignisse dieses Schritts. */
export function stepVitals(v: Vitals, dt: number): VitalsEvent[] {
  const events: VitalsEvent[] = [];
  v.sinceHit += dt;
  v.flash = Math.max(0, v.flash - dt / (VITALS.flashPerDamage * 0.35));
  v.time += dt;
  switch (v.phase) {
    case 'alive':
      if (v.dazed > 0) v.dazed = Math.max(0, v.dazed - dt);
      if (v.health < 1 && v.sinceHit > VITALS.regenDelay) v.health = Math.min(1, v.health + VITALS.regenPerSecond * dt);
      break;
    case 'down':
      if (v.time >= VITALS.downTimeout) {
        enter(v, 'fading');
        events.push('gave-up');
      }
      break;
    case 'smoking':
      if (v.time >= VITALS.smokeSeconds) {
        enter(v, 'rising');
        v.health = VITALS.jointHealth;
        v.sinceHit = 0;
        events.push('revived');
      }
      break;
    case 'rising':
      if (v.time >= VITALS.riseSeconds) {
        enter(v, 'alive');
        v.dazed = VITALS.dazedSeconds;
        events.push('stood');
      }
      break;
    case 'fading':
      if (v.time >= VITALS.fadeOutSeconds) {
        enter(v, 'black');
        respawn(v);
        events.push('respawn');
      }
      break;
    case 'black':
      if (v.time >= VITALS.blackSeconds) enter(v, 'waking');
      break;
    case 'waking':
      if (v.time >= VITALS.wakeSeconds) {
        enter(v, 'alive');
        events.push('awake');
      }
      break;
  }
  return events;
}

const smooth = (x: number): number => {
  const t = Math.min(1, Math.max(0, x));
  return t * t * (3 - 2 * t);
};
const mix = (a: number, b: number, t: number): number => a + (b - a) * t;

/** Wie weit die Kamera zu Boden gesunken ist: 0 = steht, 1 = liegt (weich hinein und heraus). */
export function downness(v: Vitals): number {
  switch (v.phase) {
    case 'down':
      return smooth(v.time / VITALS.fallSeconds);
    case 'smoking':
      // Auf den Ellbogen gestützt: etwas höher als flach.
      return mix(1, 0.66, smooth(v.time / 0.8));
    case 'rising': {
      // Erst über die Knie (0,28), dann ganz hoch.
      const t = v.time / VITALS.riseSeconds;
      return t < 0.55 ? mix(0.66, 0.28, smooth(t / 0.55)) : mix(0.28, 0, smooth((t - 0.55) / 0.45));
    }
    case 'fading':
    case 'black':
      return 1;
    case 'waking':
      return mix(0.45, 0, smooth(v.time / (VITALS.wakeSeconds * 0.7)));
    default:
      return 0;
  }
}

/** Entsättigung und Dunkelheit des Bildes: 0 = normal, 1 = grau, dunkel und verschwommen. */
export function vision(v: Vitals): number {
  switch (v.phase) {
    case 'down':
      return smooth(v.time / 1.1);
    case 'smoking':
      return mix(1, 0.2, smooth((v.time - 1.4) / (VITALS.smokeSeconds - 1.4)));
    case 'rising':
      return mix(0.2, 0, smooth(v.time / VITALS.riseSeconds));
    case 'fading':
    case 'black':
      return 1;
    case 'waking':
      return mix(0.6, 0, smooth(v.time / VITALS.wakeSeconds));
    default:
      return 0;
  }
}

/** Schwarzblende: 0 = nichts, 1 = ganz schwarz. */
export function blackout(v: Vitals): number {
  switch (v.phase) {
    case 'fading':
      return smooth(v.time / VITALS.fadeOutSeconds);
    case 'black':
      return 1;
    case 'waking':
      return 1 - smooth(v.time / (VITALS.wakeSeconds * 0.8));
    default:
      return 0;
  }
}

/** Deckkraft der Zeile „Du wachst … auf“ in der Schwarzblende (blendet weich ein und aus). */
export function wakeTextAlpha(v: Vitals): number {
  if (v.phase !== 'black') return 0;
  return Math.min(smooth(v.time / 0.7), 1 - smooth((v.time - (VITALS.blackSeconds - 0.7)) / 0.7));
}

/** Fortschritt des Jointrauchens 0 bis 1 (0 außerhalb). */
export function smokeProgress(v: Vitals): number {
  return v.phase === 'smoking' ? Math.min(1, v.time / VITALS.smokeSeconds) : 0;
}

/** Wie benommen der Spieler noch ist: 1 gleich nach dem Aufstehen, klingt auf 0 ab. */
export function dazedness(v: Vitals): number {
  return v.phase === 'alive' ? smooth(v.dazed / VITALS.dazedSeconds) : 0;
}

/** Tempo-Faktor am Boden: benommen langsamer. */
export function speedFactor(v: Vitals): number {
  return mix(1, VITALS.dazedSpeed, dazedness(v));
}

/** Uhrzeit „23:47“ plus Minuten, rund um 24 Stunden. */
export function clockPlus(time: string, minutes: number): string {
  const [h, m] = time.split(':').map(Number);
  const total = (((h * 60 + m + Math.round(minutes)) % 1440) + 1440) % 1440;
  return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`;
}
