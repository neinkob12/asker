// Kennzahlen des Fahrmodells je Modell (Fahr-Bot aus probe.ts): Sie halten das Fahrgefühl fest. Verstellt jemand die Werte
// in `MODELS`, schlagen diese Proben an, bevor es sich im Spiel falsch anfühlt.

import { describe, expect, it } from 'vitest';
import {
  createCarState,
  DRIVE_STEP,
  MODELS,
  NO_INPUT,
  REVERSE_DELAY,
  slipOf,
  specForModel,
  speedOf,
  stepCar,
} from './model';
import {
  accelTime,
  brakeDistance,
  coastTime,
  followPath,
  fullThrottleCorner,
  handbrakeSlide,
  KMH,
  slalomPath,
  turningCircle,
} from './probe';

const CARS = ['klein', 'kombi', 'limousine', 'suv', 'van', 'taxi'] as const;
const NORMAL = ['klein', 'kombi', 'limousine', 'taxi'] as const;

describe('Kennzahlen der Autos', () => {
  it.each(CARS)('%s: Beschleunigung von 0 auf 50 km/h', (model) => {
    const t = accelTime(specForModel(model), 50);
    // Kleinwagen und Limousine spritzig (3 bis 4,5 s), Lieferwagen träge.
    expect(t).toBeGreaterThan(2.8);
    expect(t).toBeLessThan(model === 'van' ? 7 : 4.6);
  });

  it.each(CARS)('%s: Bremsweg aus 50 km/h', (model) => {
    const d = brakeDistance(specForModel(model), 50);
    expect(d).toBeGreaterThan(9.5);
    expect(d).toBeLessThan(16);
  });

  it.each(NORMAL)('%s: Wendekreis 9 bis 12 Meter', (model) => {
    const d = turningCircle(specForModel(model));
    expect(d).toBeGreaterThan(8.8);
    expect(d).toBeLessThan(12);
  });

  it('SUV und Lieferwagen wenden weiter und beschleunigen träger als der Kleinwagen', () => {
    const klein = specForModel('klein');
    const suv = specForModel('suv');
    const van = specForModel('van');
    expect(turningCircle(suv)).toBeGreaterThan(turningCircle(klein));
    expect(turningCircle(van)).toBeGreaterThan(turningCircle(suv));
    expect(turningCircle(van)).toBeLessThan(16.5);
    expect(accelTime(suv, 50)).toBeGreaterThan(accelTime(klein, 50));
    expect(accelTime(van, 50)).toBeGreaterThan(accelTime(suv, 50));
    expect(brakeDistance(van, 50)).toBeGreaterThan(brakeDistance(klein, 50));
  });

  it.each(CARS)('%s: Slalom mit 40 km/h gelingt ohne wegzurutschen', (model) => {
    const result = followPath(specForModel(model), slalomPath(6, 18, 2.5), 40);
    expect(result.reached).toBe(true);
    expect(result.maxOffset).toBeLessThan(2.3);
    expect(result.maxSlip).toBeLessThan(0.3);
    expect(result.meanKmh).toBeGreaterThan(33);
  });

  it.each(CARS)(
    '%s: Vollgas in der Kurve untersteuert (schiebt nach außen, verliert Tempo) und dreht sich nicht weg',
    (model) => {
      const spec = specForModel(model);
      const c = fullThrottleCorner(spec, 70);
      // Die Reifen halten nur ihre Querbeschleunigung; der Lenkwinkel allein ergäbe einen viel engeren Bogen.
      expect(c.lateral).toBeLessThan(spec.lateralGrip * 1.08);
      expect(c.radius).toBeGreaterThan(c.kinematic * 1.5);
      expect(c.lostKmh).toBeGreaterThan(1);
      expect(c.maxSlip).toBeLessThan(0.35);
    },
  );

  it.each(CARS)('%s: Handbremse lässt das Heck ausbrechen, es fängt sich nach dem Loslassen wieder', (model) => {
    const result = handbrakeSlide(specForModel(model), 40);
    expect(result.maxSlip).toBeGreaterThan(0.3);
    expect(result.maxSlip).toBeLessThan(1.3);
    expect(result.recoverSeconds).toBeLessThan(1);
  });

  it.each(CARS)('%s: rollt ohne Gas aus (50 auf 36 km/h in 2,5 bis 6 s)', (model) => {
    const t = coastTime(specForModel(model), 50, 36);
    expect(t).toBeGreaterThan(2.5);
    expect(t).toBeLessThan(6);
  });

  it('erreicht das Höchsttempo (und nicht mehr) und ist je Modell verschieden', () => {
    for (const model of CARS) {
      const spec = specForModel(model);
      const car = createCarState(0, 0, 0);
      for (let t = 0; t < 40; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
      expect(car.u).toBeLessThanOrEqual(spec.topSpeed);
      expect(car.u).toBeGreaterThan(spec.topSpeed * 0.9);
    }
  });
});

describe('Gang und Rückwärts', () => {
  it('rückwärts erst nach Stillstand und kurzem Halten der Bremse', () => {
    const spec = specForModel('klein');
    const car = createCarState(0, 0, 0, 10);
    let reversedAt = -1;
    for (let t = 0; t < 8; t += DRIVE_STEP) {
      stepCar(car, spec, { ...NO_INPUT, brake: 1 }, DRIVE_STEP);
      if (car.u < -0.2 && reversedAt < 0) reversedAt = t;
    }
    // Beim Abbremsen (rund eine Sekunde) rollt es nie rückwärts; danach kommt der Rückwärtsgang mit Verzögerung.
    expect(reversedAt).toBeGreaterThan(10 / spec.brake + REVERSE_DELAY * 0.8);
    expect(car.u).toBeLessThan(-3);
    expect(car.gear).toBe(-1);
  });

  it('im Rückwärtsgang bremst Gas erst und fährt dann vorwärts', () => {
    const spec = specForModel('klein');
    const car = createCarState(0, 0, 0, -4);
    stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u).toBeGreaterThan(-4);
    for (let t = 0; t < 5; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u).toBeGreaterThan(5);
    expect(car.gear).toBe(1);
  });

  it('Bremse im Stand ohne Halten bewegt das Auto nicht', () => {
    const spec = specForModel('klein');
    const car = createCarState(0, 0, 0);
    for (let t = 0; t < REVERSE_DELAY * 0.6; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, brake: 1 }, DRIVE_STEP);
    expect(Math.abs(car.u)).toBeLessThan(0.05);
  });
});

describe('Fahrrad und E-Roller', () => {
  it('Fahrrad: tritt sich weich an, bis etwa 25 km/h', () => {
    const spec = specForModel('bike');
    const car = createCarState(0, 0, 0);
    for (let t = 0; t < 0.15; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u).toBeLessThan(0.25);
    const t20 = accelTime(spec, 20);
    expect(t20).toBeGreaterThan(3);
    expect(t20).toBeLessThan(6.5);
    for (let t = 0; t < 40; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u / KMH).toBeLessThanOrEqual(25.3);
    expect(car.u / KMH).toBeGreaterThan(22);
  });

  it('E-Roller: bis etwa 20 km/h, zieht sofort an', () => {
    const spec = specForModel('escooter');
    const car = createCarState(0, 0, 0);
    for (let t = 0; t < 0.5; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u).toBeGreaterThan(0.5);
    for (let t = 0; t < 40; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
    expect(car.u / KMH).toBeLessThanOrEqual(20.4);
    expect(car.u / KMH).toBeGreaterThan(17.5);
  });

  it.each(['bike', 'escooter'])('%s: sehr wendig, kurzer Bremsweg, kein Ausbrechen mit Handbremse', (model) => {
    const spec = specForModel(model);
    expect(turningCircle(spec)).toBeLessThan(5);
    expect(brakeDistance(spec, 20)).toBeLessThan(5);
    const slide = handbrakeSlide(spec, 18);
    expect(slide.maxSlip).toBeLessThan(0.3);
  });

  it('Slalom mit dem Rad bei 15 km/h gelingt', () => {
    const result = followPath(specForModel('bike'), slalomPath(6, 12, 2), 15);
    expect(result.reached).toBe(true);
    expect(result.maxOffset).toBeLessThan(2);
  });

  it('Zweiräder bleiben beim Wegdrücken in Kurven stabil (Schräglauf klein)', () => {
    const car = createCarState(0, 0, 0, 5);
    const spec = specForModel('bike');
    let slip = 0;
    for (let t = 0; t < 4; t += DRIVE_STEP) {
      stepCar(car, spec, { ...NO_INPUT, throttle: 1, steer: Math.sin(t * 3) }, DRIVE_STEP);
      slip = Math.max(slip, Math.abs(slipOf(car)));
    }
    expect(slip).toBeLessThan(0.4);
    expect(speedOf(car)).toBeLessThan(spec.topSpeed + 0.1);
  });
});

describe('Werte als Daten', () => {
  it('jedes Modell hat vollständige Werte', () => {
    for (const [name, handling] of Object.entries(MODELS)) {
      const spec = specForModel(name);
      for (const key of [
        'wheelbase',
        'topSpeed',
        'accel',
        'brake',
        'maxSteer',
        'lateralGrip',
        'wheelRadius',
        'track',
      ] as const) {
        expect(spec[key], `${name}.${key}`).toBeGreaterThan(0);
      }
      expect(handling.suspension.rollMax).toBeGreaterThan(0);
    }
  });
});
