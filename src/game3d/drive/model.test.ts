import { describe, expect, it } from 'vitest';
import {
  advanceCar,
  carPose,
  carSpecFor,
  createCarSim,
  createCarState,
  DRIVE_STEP,
  type DriveInput,
  NO_INPUT,
  slipOf,
  speedOf,
  stepCar,
  worldVelocity,
} from './model';

const spec = carSpecFor('hatch');
const GAS: DriveInput = { ...NO_INPUT, throttle: 1 };

function run(state: ReturnType<typeof createCarState>, input: DriveInput, seconds: number, s = spec) {
  for (let t = 0; t < seconds; t += DRIVE_STEP) stepCar(state, s, input, DRIVE_STEP);
}

describe('Fahrmodell', () => {
  it('beschleunigt geradeaus, ohne zur Seite zu wandern, und bleibt unter dem Höchsttempo', () => {
    const car = createCarState(0, 0, 0);
    run(car, GAS, 3);
    expect(car.u).toBeGreaterThan(8);
    expect(car.x).toBeGreaterThan(10);
    expect(Math.abs(car.y)).toBeLessThan(1e-9);
    run(car, GAS, 30);
    expect(car.u).toBeLessThanOrEqual(spec.topSpeed);
    expect(car.u).toBeGreaterThan(spec.topSpeed * 0.9);
  });

  it('fährt in die Richtung seines Kurses (Norden: heading π/2)', () => {
    const car = createCarState(0, 0, Math.PI / 2);
    run(car, GAS, 2);
    expect(car.y).toBeGreaterThan(3);
    expect(Math.abs(car.x)).toBeLessThan(1e-6);
  });

  it('fährt bei langsamer Fahrt einen Kreis mit dem Radius Radstand / tan(Lenkwinkel)', () => {
    const car = createCarState(0, 0, 0, 4);
    const input: DriveInput = { ...NO_INPUT, steer: 1 };
    // Tempo bleibt gleich: Gas genau gegen den Rollwiderstand (kleines Gas), Probe auf die Kreisbahn.
    let minX = 0;
    let maxX = 0;
    let minY = 0;
    let maxY = 0;
    for (let t = 0; t < 8; t += DRIVE_STEP) {
      stepCar(car, spec, { ...input, throttle: 0.12 }, DRIVE_STEP);
      minX = Math.min(minX, car.x);
      maxX = Math.max(maxX, car.x);
      minY = Math.min(minY, car.y);
      maxY = Math.max(maxY, car.y);
    }
    const expected = spec.wheelbase / Math.tan(car.steer);
    // Der Wagen ist mindestens einmal um den halben Kreis gelaufen; Breite ≈ 2 · Radius (Schräglauf macht ihn etwas weiter).
    const width = maxY - minY;
    expect(width).toBeGreaterThan(expected * 1.6);
    expect(width).toBeLessThan(expected * 2.9);
    expect(maxY).toBeGreaterThan(0);
    expect(minX).toBeLessThanOrEqual(0);
  });

  it('lenkt weich ein und weich zurück', () => {
    const car = createCarState(0, 0, 0, 8);
    stepCar(car, spec, { ...NO_INPUT, steer: 1 }, DRIVE_STEP);
    const first = car.steer;
    expect(first).toBeGreaterThan(0);
    expect(first).toBeLessThan(0.15);
    run(car, { ...NO_INPUT, steer: 1 }, 1);
    const full = car.steer;
    expect(full).toBeGreaterThan(0.2);
    run(car, NO_INPUT, 0.05);
    expect(car.steer).toBeLessThan(full);
    expect(car.steer).toBeGreaterThan(0);
    run(car, NO_INPUT, 1);
    expect(Math.abs(car.steer)).toBeLessThan(0.01);
  });

  it('lenkt bei hohem Tempo weniger ein als bei niedrigem', () => {
    const slow = createCarState(0, 0, 0, 3);
    const fast = createCarState(0, 0, 0, 24);
    run(slow, { ...NO_INPUT, steer: 1 }, 1);
    run(fast, { ...NO_INPUT, steer: 1 }, 1);
    expect(fast.steer).toBeLessThan(slow.steer * 0.4);
  });

  it('bremst mit etwa v² / (2 · Bremswert)', () => {
    const car = createCarState(0, 0, 0, 20);
    for (let t = 0; t < 5 && car.u > 0.05; t += DRIVE_STEP) stepCar(car, spec, { ...NO_INPUT, brake: 1 }, DRIVE_STEP);
    expect(car.u).toBeLessThan(0.1);
    const expected = (20 * 20) / (2 * spec.brake);
    expect(car.x).toBeGreaterThan(expected * 0.85);
    expect(car.x).toBeLessThan(expected * 1.15);
  });

  it('fährt rückwärts, wenn man im Stand die Bremse hält, und nicht schneller als erlaubt', () => {
    const car = createCarState(0, 0, 0);
    run(car, { ...NO_INPUT, brake: 1 }, 6);
    expect(car.u).toBeLessThan(-2);
    expect(car.u).toBeGreaterThanOrEqual(-spec.reverseSpeed);
    expect(car.x).toBeLessThan(0);
  });

  it('rollt ohne Gas aus und bleibt stehen', () => {
    const car = createCarState(0, 0, 0, 10);
    run(car, NO_INPUT, 60);
    expect(car.u).toBe(0);
  });

  it('rutscht mit Handbremse: mehr Schräglauf und mehr Drehung als ohne', () => {
    const grip = createCarState(0, 0, 0, 16);
    const slide = createCarState(0, 0, 0, 16);
    let slipGrip = 0;
    let slipSlide = 0;
    for (let t = 0; t < 1.2; t += DRIVE_STEP) {
      stepCar(grip, spec, { ...NO_INPUT, steer: 1, throttle: 0.4 }, DRIVE_STEP);
      stepCar(slide, spec, { ...NO_INPUT, steer: 1, throttle: 0.4, handbrake: true }, DRIVE_STEP);
      slipGrip = Math.max(slipGrip, Math.abs(slipOf(grip)));
      slipSlide = Math.max(slipSlide, Math.abs(slipOf(slide)));
    }
    expect(slipSlide).toBeGreaterThan(slipGrip * 2);
    expect(slipSlide).toBeGreaterThan(0.12);
    // Die Fahrtrichtung bleibt eine Weile bei der alten, die Nase dreht sich weiter: Heck rutscht.
    expect(Math.abs(slide.heading)).toBeGreaterThan(Math.abs(grip.heading));
  });

  it('rechnet nie NaN, auch bei wilden Eingaben', () => {
    const car = createCarState(0, 0, 0);
    let seed = 7;
    const rnd = () => {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    };
    for (let i = 0; i < 20000; i++) {
      stepCar(
        car,
        spec,
        { throttle: rnd() * 1.5 - 0.2, brake: rnd(), steer: rnd() * 3 - 1.5, handbrake: rnd() < 0.3 },
        DRIVE_STEP * (0.2 + rnd() * 3),
      );
      expect(Number.isFinite(car.x + car.y + car.heading + car.u + car.v + car.r + car.steer)).toBe(true);
    }
    expect(speedOf(car)).toBeLessThan(60);
  });

  it('ist im festen Schritt deterministisch und unabhängig von der Bildrate', () => {
    const a = createCarSim(createCarState(0, 0, 0));
    const b = createCarSim(createCarState(0, 0, 0));
    const input: DriveInput = { ...NO_INPUT, throttle: 1, steer: 0.5 };
    // Gleiche Zeit, andere Bildzeiten.
    let ta = 0;
    while (ta < 3) {
      advanceCar(a, spec, input, 1 / 60);
      ta += 1 / 60;
    }
    let tb = 0;
    let k = 0;
    while (tb < 3) {
      const dt = 0.005 + (k++ % 5) * 0.011;
      advanceCar(b, spec, input, dt);
      tb += dt;
    }
    // Die Schritte sind gleich lang; nach gleich viel Zeit unterscheiden sie sich höchstens um einen Schritt.
    const extra = Math.abs(a.state.x - b.state.x);
    expect(extra).toBeLessThan(0.4);
    // Zweimal dasselbe: bitgleich.
    const c = createCarSim(createCarState(0, 0, 0));
    const d = createCarSim(createCarState(0, 0, 0));
    for (let i = 0; i < 500; i++) {
      advanceCar(c, spec, input, 1 / 60);
      advanceCar(d, spec, input, 1 / 60);
    }
    expect(c.state).toEqual(d.state);
  });

  it('interpoliert die Lage zwischen zwei Schritten stetig', () => {
    const sim = createCarSim(createCarState(0, 0, 0));
    const input: DriveInput = { ...NO_INPUT, throttle: 1, steer: 0.6 };
    let last = carPose(sim);
    let maxJump = 0;
    let maxTurn = 0;
    for (let i = 0; i < 400; i++) {
      advanceCar(sim, spec, input, 0.007 + (i % 6) * 0.004);
      const p = carPose(sim);
      maxJump = Math.max(maxJump, Math.hypot(p.x - last.x, p.y - last.y));
      maxTurn = Math.max(maxTurn, Math.abs(p.heading - last.heading));
      last = p;
    }
    // Höchstens etwa 25 m/s · 0,03 s.
    expect(maxJump).toBeLessThan(1);
    expect(maxTurn).toBeLessThan(0.2);
  });

  it('Weltgeschwindigkeit passt zur Fahrtrichtung', () => {
    const car = createCarState(0, 0, Math.PI / 2, 5);
    const w = worldVelocity(car);
    expect(w.vx).toBeCloseTo(0, 6);
    expect(w.vy).toBeCloseTo(5, 6);
  });
});
