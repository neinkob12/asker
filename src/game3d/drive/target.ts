// Welches Auto kann der Spieler gerade nehmen? Reine Rechnung (getestet): Gesucht wird das nächste Auto in Reichweite;
// wer hinsieht, wird bevorzugt. Ein Auto im Verkehr ist nur frei, wenn es steht oder langsam fährt.

export interface CarCandidate {
  /** Stabile Kennung (geparkt: Nummer im Feld, Verkehr: Nummer des Fahrzeugs). */
  id: string;
  source: 'parked' | 'traffic';
  x: number;
  y: number;
  /** Richtung der Längsachse (Bogenmaß, 0 = Osten). */
  heading: number;
  /** Halbe Länge und halbe Breite. */
  hx: number;
  hz: number;
  /** Tempo (m/s). */
  speed: number;
}

/** So nah muss man am Auto stehen (Abstand zur Karosserie, Meter), und so schnell darf ein Auto im Verkehr höchstens sein. */
export const ENTER_REACH = 2.2;
export const ENTER_MAX_SPEED = 3;

/** Abstand eines Punktes zum Rechteck des Autos (0 innen). */
export function distanceToCar(px: number, py: number, car: CarCandidate): number {
  const cos = Math.cos(car.heading);
  const sin = Math.sin(car.heading);
  const ox = px - car.x;
  const oy = py - car.y;
  const lx = ox * cos + oy * sin;
  const lz = -ox * sin + oy * cos;
  const ex = Math.max(0, Math.abs(lx) - car.hx);
  const ez = Math.max(0, Math.abs(lz) - car.hz);
  return Math.hypot(ex, ez);
}

/**
 * Das Auto, das man nehmen würde: Punktzahl = Abstand, dazu ein Aufschlag für Autos hinter dem Rücken (Blick in Richtung
 * `yaw`, 0 = Norden, links positiv). Autos weiter als `ENTER_REACH`, im Verkehr zu schnelle und solche, die klar hinter
 * dem Rücken liegen (außer ganz nah), zählen nicht.
 */
export function pickCar(
  cars: readonly CarCandidate[],
  px: number,
  py: number,
  yaw: number,
): { car: CarCandidate; distance: number } | null {
  const fx = -Math.sin(yaw);
  const fy = Math.cos(yaw);
  let best: { car: CarCandidate; distance: number; score: number } | null = null;
  for (const car of cars) {
    if (car.source === 'traffic' && car.speed > ENTER_MAX_SPEED) continue;
    const distance = distanceToCar(px, py, car);
    if (distance > ENTER_REACH) continue;
    const dx = car.x - px;
    const dy = car.y - py;
    const len = Math.hypot(dx, dy) || 1;
    const facing = (dx * fx + dy * fy) / len;
    if (facing < -0.35 && distance > 0.8) continue;
    const score = distance + (1 - facing) * 0.9;
    if (!best || score < best.score) best = { car, distance, score };
  }
  return best ? { car: best.car, distance: best.distance } : null;
}

/** Wie das Auto im Hinweis heißt. */
export const CAR_NAMES: Readonly<Record<string, string>> = {
  klein: 'Kleinwagen',
  kombi: 'Kombi',
  limousine: 'Limousine',
  suv: 'SUV',
  van: 'Lieferwagen',
  taxi: 'Taxi',
  bike: 'Fahrrad',
  escooter: 'E-Roller',
};

/** Rad und Roller: man steigt auf und ab, nicht ein und aus. */
export const isRideModel = (model: string): boolean => model === 'bike' || model === 'escooter';
