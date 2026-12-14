// Fahr-Bot und Proben (reine Mathematik, getestet): Ein einfacher Fahrer, der Linien abfährt, und Messungen mit festen
// Kennzahlen des Fahrmodells (0 bis 50 km/h, Bremsweg, Wendekreis, Slalom, Vollgas-Kurve). Die Tests in `probe.test.ts`
// prüfen, dass jedes Modell in seinem Bereich liegt; so merkt man beim Verstellen der Werte sofort, wenn das Fahrgefühl
// kippt (zu träge, zu giftig, dreht sich weg).

import {
  type CarSpec,
  type CarState,
  createCarState,
  DRIVE_STEP,
  type DriveInput,
  NO_INPUT,
  slipOf,
  speedOf,
  stepCar,
} from './model';

export const KMH = 1 / 3.6;

const run = (state: CarState, spec: CarSpec, input: DriveInput, seconds: number): void => {
  for (let t = 0; t < seconds; t += DRIVE_STEP) stepCar(state, spec, input, DRIVE_STEP);
};

/** Sekunden von 0 bis `kmh` mit vollem Gas (Infinity, wenn das Fahrzeug es nicht schafft). */
export function accelTime(spec: CarSpec, kmh: number): number {
  const car = createCarState(0, 0, 0);
  const goal = kmh * KMH;
  const gas: DriveInput = { ...NO_INPUT, throttle: 1 };
  for (let t = 0; t < 60; t += DRIVE_STEP) {
    stepCar(car, spec, gas, DRIVE_STEP);
    if (car.u >= goal) return t + DRIVE_STEP;
  }
  return Number.POSITIVE_INFINITY;
}

/** Bremsweg (Meter) aus `kmh` bis zum Stand mit voller Bremse. */
export function brakeDistance(spec: CarSpec, kmh: number): number {
  const car = createCarState(0, 0, 0, kmh * KMH);
  // Das Gas war gerade voll: Pedale stehen auf ihrem Stand, die Bremse greift dann in einer sechzigstel Sekunde.
  for (let t = 0; t < 10 && car.u > 0.05; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, brake: 1 }, DRIVE_STEP);
  return car.x;
}

/** Wie weit ein Fahrzeug ohne Gas ausrollt, in Sekunden bis `kmh` Tempo übrig ist, ab `from` km/h. */
export function coastTime(spec: CarSpec, from: number, to: number): number {
  const car = createCarState(0, 0, 0, from * KMH);
  for (let t = 0; t < 120; t += DRIVE_STEP) {
    stepCar(car, spec, NO_INPUT, DRIVE_STEP);
    if (car.u <= to * KMH) return t + DRIVE_STEP;
  }
  return Number.POSITIVE_INFINITY;
}

/**
 * Wendekreis (Meter): Durchmesser des Kreises, den die äußere Ecke des Fahrzeugs bei vollem Einschlag und Schritttempo
 * fährt (Breite der Spur der Karosserie, wie ihn ein Fahrschüler misst).
 */
export function turningCircle(spec: CarSpec): number {
  const car = createCarState(0, 0, 0, 2.5);
  const input: DriveInput = { ...NO_INPUT, steer: 1, throttle: 0.18 };
  let minX = Number.POSITIVE_INFINITY;
  let maxX = Number.NEGATIVE_INFINITY;
  let minY = Number.POSITIVE_INFINITY;
  let maxY = Number.NEGATIVE_INFINITY;
  const hx = spec.length / 2;
  const hz = spec.width / 2;
  const total = 14;
  for (let t = 0; t < total; t += DRIVE_STEP) {
    stepCar(car, spec, input, DRIVE_STEP);
    if (t < 3) continue;
    const c = Math.cos(car.heading);
    const s = Math.sin(car.heading);
    // Äußere vordere Ecke (rechts, wenn man nach links lenkt).
    const px = car.x + c * hx + s * hz;
    const py = car.y + s * hx - c * hz;
    minX = Math.min(minX, px);
    maxX = Math.max(maxX, px);
    minY = Math.min(minY, py);
    maxY = Math.max(maxY, py);
  }
  return Math.max(maxX - minX, maxY - minY);
}

export interface FollowResult {
  /** Größter Abstand zur Linie (Meter) und größter Schräglauf (Bogenmaß). */
  maxOffset: number;
  maxSlip: number;
  /** Mittleres und kleinstes Tempo (km/h) und ob das Ende erreicht wurde. */
  meanKmh: number;
  minKmh: number;
  reached: boolean;
  seconds: number;
}

/** Ein einfacher Fahrer: Lenkt zu einem Punkt etwas voraus auf der Linie und hält das Zieltempo mit Gas und Bremse. */
export function followPath(
  spec: CarSpec,
  path: readonly { x: number; y: number }[],
  kmh: number,
  start?: { x: number; y: number; heading: number },
): FollowResult {
  const first = path[0];
  const car = createCarState(start?.x ?? first.x, start?.y ?? first.y, start?.heading ?? 0, kmh * KMH * 0.9);
  const goal = kmh * KMH;
  let target = 1;
  let maxOffset = 0;
  let maxSlip = 0;
  let sum = 0;
  let count = 0;
  let minKmh = Number.POSITIVE_INFINITY;
  let t = 0;
  for (; t < 90; t += DRIVE_STEP) {
    // Vorausschau wächst mit dem Tempo.
    const look = 4 + Math.abs(car.u) * 0.5;
    while (target < path.length - 1 && Math.hypot(path[target].x - car.x, path[target].y - car.y) < look) target++;
    const p = path[target];
    let diff = Math.atan2(p.y - car.y, p.x - car.x) - car.heading;
    diff = Math.atan2(Math.sin(diff), Math.cos(diff));
    const steer = Math.max(-1, Math.min(1, diff * 2.2));
    const speed = Math.abs(car.u);
    const input: DriveInput = {
      throttle: speed < goal ? 1 : 0,
      brake: speed > goal * 1.08 ? 1 : 0,
      steer,
      handbrake: false,
    };
    stepCar(car, spec, input, DRIVE_STEP);
    // Abstand zur Linie: zum nächsten Abschnitt.
    let best = Number.POSITIVE_INFINITY;
    for (let i = 0; i + 1 < path.length; i++)
      best = Math.min(best, distanceToSegment(car.x, car.y, path[i], path[i + 1]));
    maxOffset = Math.max(maxOffset, best);
    maxSlip = Math.max(maxSlip, Math.abs(slipOf(car)));
    sum += speedOf(car) / KMH;
    minKmh = Math.min(minKmh, speedOf(car) / KMH);
    count++;
    if (Math.hypot(path[path.length - 1].x - car.x, path[path.length - 1].y - car.y) < 3) {
      return { maxOffset, maxSlip, meanKmh: sum / count, minKmh, reached: true, seconds: t };
    }
  }
  return { maxOffset, maxSlip, meanKmh: sum / Math.max(1, count), minKmh, reached: false, seconds: t };
}

function distanceToSegment(px: number, py: number, a: { x: number; y: number }, b: { x: number; y: number }): number {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const len2 = dx * dx + dy * dy || 1;
  const t = Math.max(0, Math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / len2));
  return Math.hypot(px - (a.x + dx * t), py - (a.y + dy * t));
}

/** Slalom: Hütchen im Abstand `gap` Meter, abwechselnd `swing` Meter links und rechts der Mittellinie. */
export function slalomPath(cones: number, gap: number, swing: number): { x: number; y: number }[] {
  const out: { x: number; y: number }[] = [{ x: 0, y: 0 }];
  for (let i = 1; i <= cones; i++) {
    // Linie zwischen den Hütchen, geglättet: ein Punkt pro Hälfte.
    out.push({ x: i * gap - gap / 2, y: (i % 2 === 0 ? -1 : 1) * swing * 0.5 });
    out.push({ x: i * gap, y: (i % 2 === 0 ? -1 : 1) * swing });
  }
  out.push({ x: (cones + 1) * gap, y: 0 });
  return out;
}

/** Vollgas in der Kurve: bei `kmh` voll einschlagen und Gas halten. Gibt Kurvenradius, Tempoverlust und Schräglauf aus. */
export function fullThrottleCorner(
  spec: CarSpec,
  kmh: number,
): { radius: number; kinematic: number; lateral: number; lostKmh: number; maxSlip: number; yawRate: number } {
  const car = createCarState(0, 0, 0, kmh * KMH);
  const input: DriveInput = { ...NO_INPUT, steer: 1, throttle: 1 };
  run(car, spec, input, 0.8);
  let maxSlip = 0;
  let r = 0;
  const u0 = speedOf(car);
  for (let t = 0; t < 1.5; t += DRIVE_STEP) {
    stepCar(car, spec, input, DRIVE_STEP);
    maxSlip = Math.max(maxSlip, Math.abs(slipOf(car)));
    r = car.r;
  }
  return {
    radius: speedOf(car) / Math.max(1e-6, Math.abs(r)),
    // Radius, den der Lenkwinkel allein ergäbe (ohne Grenze der Reifen).
    kinematic: spec.wheelbase / Math.tan(Math.max(1e-3, car.steer)),
    lateral: Math.abs(car.u * r),
    lostKmh: (u0 - speedOf(car)) / KMH,
    maxSlip,
    yawRate: r,
  };
}

/** Handbremsen-Kurve: Wie weit schiebt das Heck (größter Schräglauf) und wie schnell fängt es sich nach dem Loslassen (s). */
export function handbrakeSlide(spec: CarSpec, kmh: number): { maxSlip: number; recoverSeconds: number } {
  const car = createCarState(0, 0, 0, kmh * KMH);
  run(car, spec, { ...NO_INPUT, throttle: 0.6, steer: 1 }, 0.5);
  let maxSlip = 0;
  for (let t = 0; t < 0.8; t += DRIVE_STEP) {
    stepCar(car, spec, { ...NO_INPUT, throttle: 0.4, steer: 1, handbrake: true }, DRIVE_STEP);
    maxSlip = Math.max(maxSlip, Math.abs(slipOf(car)));
  }
  // Loslassen und Lenkung gerade: wie lange, bis der Schräglauf unter 0,05 ist?
  for (let t = 0; t < 5; t += DRIVE_STEP) {
    stepCar(car, spec, { ...NO_INPUT, throttle: 0.4, steer: 0 }, DRIVE_STEP);
    if (Math.abs(slipOf(car)) < 0.05) return { maxSlip, recoverSeconds: t };
  }
  return { maxSlip, recoverSeconds: Number.POSITIVE_INFINITY };
}
