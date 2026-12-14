// Schlagen in Ego-Sicht: Wen trifft ein Schlag? Reine Auswahl ohne three.js. Der Spieler trifft, wen er vor sich hat:
// in Reichweite (ca. 1,1 m bis zur Körperkante) und im Kegel (gut 50° Öffnung); bei mehreren gewinnt, wer näher an
// der Blickrichtung steht. Positionen in Daten-Koordinaten (x Osten, y Norden), Blickrichtung `yaw` wie in
// engine/player.ts (0 = Norden, positiv nach links).

export const MELEE = {
  /** Reichweite von der Mitte des Spielers bis zur Körperkante des Ziels (Meter). */
  reach: 1.15,
  /** Halber Öffnungswinkel des Kegels (Bogenmaß), 25° → ca. 50° insgesamt. */
  halfCone: (25 * Math.PI) / 180,
  /** Wann in der Schlagbewegung der Treffer gilt (Sekunden nach dem Klick): Die Faust ist dann vorn. */
  impactAt: 0.11,
  /** Mindestabstand zwischen zwei Schlägen (Sekunden). */
  cooldown: 0.3,
} as const;

export interface MeleeCandidate {
  /** Beliebige Kennung (die Figur, ein Schlüssel). */
  id: string | number;
  x: number;
  y: number;
  /** Radius des Körpers (Meter, ca. 0,3). */
  r: number;
}

export interface MeleeHit {
  candidate: MeleeCandidate;
  /** Abstand von der Mitte des Spielers zur Mitte des Ziels. */
  distance: number;
  /** Winkel zwischen Blickrichtung und Ziel (Bogenmaß, ≥ 0). */
  angle: number;
}

/** Wen trifft ein Schlag von (px, py) mit Blick yaw? null, wenn niemand in Reichweite und Kegel steht. */
export function pickTarget(
  px: number,
  py: number,
  yaw: number,
  candidates: readonly MeleeCandidate[],
  options: { reach?: number; halfCone?: number } = {},
): MeleeHit | null {
  const reach = options.reach ?? MELEE.reach;
  const halfCone = options.halfCone ?? MELEE.halfCone;
  const fx = -Math.sin(yaw);
  const fy = Math.cos(yaw);
  let best: MeleeHit | null = null;
  let bestScore = Number.POSITIVE_INFINITY;
  for (const candidate of candidates) {
    const dx = candidate.x - px;
    const dy = candidate.y - py;
    const distance = Math.hypot(dx, dy);
    if (distance - candidate.r > reach) continue;
    // Direkt am Körper (innerhalb des Ziels) zählt als genau vor einem.
    const angle = distance < 1e-6 ? 0 : Math.acos(Math.max(-1, Math.min(1, (dx * fx + dy * fy) / distance)));
    // Nah dran füllt der Körper einen größeren Winkel: Der Kegel wächst um die halbe Breite des Ziels.
    const widen = distance > candidate.r ? Math.asin(Math.min(1, candidate.r / distance)) : Math.PI / 2;
    if (angle > halfCone + widen) continue;
    const score = angle + distance * 0.12;
    if (score < bestScore) {
      bestScore = score;
      best = { candidate, distance, angle };
    }
  }
  return best;
}
