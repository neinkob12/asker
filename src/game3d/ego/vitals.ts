/**
 * Lebensanzeige des Spielers (reine Rechnung, ohne DOM): Treffer ziehen ab, nach einer Pause füllt sich die Anzeige
 * langsam wieder. Bei 0 liegt der Spieler am Boden, bleibt ein paar Sekunden dort und steht dann am selben Ort mit
 * halber Gesundheit wieder auf. Noch keine Spielregeln, nur das Gefühl.
 */
export const VITALS = {
  /** Sekunden nach dem letzten Treffer, bevor die Erholung beginnt. */
  regenDelay: 6,
  /** Erholung pro Sekunde (Anteil an der vollen Gesundheit). */
  regenPerSecond: 0.04,
  /** Sekunden am Boden. */
  downSeconds: 4.5,
  /** Gesundheit nach dem Aufstehen. */
  wakeHealth: 0.5,
  /** So lange hält der rote Rand nach einem Treffer, abhängig vom Schaden (Sekunden je 1.0 Schaden). */
  flashPerDamage: 3,
} as const;

export interface Vitals {
  health: number;
  sinceHit: number;
  /** Sekunden, die der Spieler noch am Boden liegt (0 = steht). */
  down: number;
  /** Roter Rand, 0 bis 1, klingt ab. */
  flash: number;
}

export const newVitals = (): Vitals => ({ health: 1, sinceHit: 99, down: 0, flash: 0 });

/** Ein Treffer von der Gegenseite. Liefert true, wenn der Spieler dadurch zu Boden geht. */
export function hurt(v: Vitals, damage: number): boolean {
  if (v.down > 0 || !(damage > 0)) return false;
  v.health = Math.max(0, v.health - damage);
  v.sinceHit = 0;
  v.flash = Math.min(1, Math.max(v.flash, 0.35 + damage * 2));
  if (v.health <= 0) {
    v.down = VITALS.downSeconds;
    return true;
  }
  return false;
}

/** Ein Schritt; liefert true, wenn der Spieler in diesem Schritt wieder aufsteht. */
export function stepVitals(v: Vitals, dt: number): boolean {
  v.sinceHit += dt;
  v.flash = Math.max(0, v.flash - dt / (VITALS.flashPerDamage * 0.35));
  if (v.down > 0) {
    v.down -= dt;
    if (v.down <= 0) {
      v.down = 0;
      v.health = VITALS.wakeHealth;
      return true;
    }
    return false;
  }
  if (v.health < 1 && v.sinceHit > VITALS.regenDelay) v.health = Math.min(1, v.health + VITALS.regenPerSecond * dt);
  return false;
}

/** Wie weit die Kamera gekippt und abgedunkelt ist: 0 = steht, 1 = liegt (weich hinein und heraus). */
export function downness(v: Vitals): number {
  if (v.down <= 0) return 0;
  const into = Math.min(1, (VITALS.downSeconds - v.down) / 0.6);
  const out = Math.min(1, v.down / 1.0);
  return Math.min(into, out);
}
