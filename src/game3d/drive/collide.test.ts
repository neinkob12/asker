import { describe, expect, it } from 'vitest';
import { DynamicColliders } from '../engine/colliders';
import { SegmentGrid } from '../world/geo';
import { boxVsBox, boxVsCircle, boxVsSegment, resolveCar } from './collide';
import { carSpecFor, createCarState, DRIVE_STEP, NO_INPUT, stepCar } from './model';

const box = (x: number, y: number, heading = 0) => ({ x, y, heading, hx: 2.2, hz: 0.9 });

describe('Auto-Stöße', () => {
  it('Rechteck gegen Wand: schiebt es heraus, nur quer zur Wand', () => {
    // Wand bei x = 5 (senkrecht), das Auto schaut nach Osten und steckt 0,5 m tief drin.
    const hit = boxVsSegment(box(3.3, 0), 5, -10, 5, 10);
    expect(hit).not.toBeNull();
    expect(hit?.depth).toBeCloseTo(0.5, 6);
    expect(hit?.dx).toBeCloseTo(-0.5, 6);
    expect(hit?.dy).toBeCloseTo(0, 6);
    expect(hit?.nx).toBeCloseTo(-1, 6);
  });

  it('kein Treffer, wenn Platz ist', () => {
    expect(boxVsSegment(box(0, 0), 5, -10, 5, 10)).toBeNull();
    expect(boxVsBox(box(0, 0), box(6, 0))).toBeNull();
    expect(boxVsCircle(box(0, 0), 5, 0, 0.3)).toBeNull();
  });

  it('gedrehtes Rechteck: die Ecke trifft zuerst', () => {
    // Um 45° gedreht ragt die Ecke weiter als die halbe Länge nach vorn.
    const turned = { x: 0, y: 0, heading: Math.PI / 4, hx: 2.2, hz: 0.9 };
    const reach = (2.2 + 0.9) * Math.SQRT1_2;
    expect(boxVsSegment(turned, reach + 0.1, -10, reach + 0.1, 10)).toBeNull();
    const hit = boxVsSegment(turned, reach - 0.1, -10, reach - 0.1, 10);
    expect(hit?.depth).toBeCloseTo(0.1, 6);
  });

  it('Rechteck gegen Rechteck und Kreis', () => {
    const a = boxVsBox(box(0, 0), box(4, 0.2));
    expect(a?.depth).toBeGreaterThan(0.3);
    expect(a?.nx).toBeLessThan(0);
    const c = boxVsCircle(box(0, 0), 2.4, 0, 0.5);
    expect(c?.depth).toBeCloseTo(0.3, 6);
    expect(c?.dx).toBeLessThan(0);
  });

  it('Auto fährt gegen eine Wand: bleibt davor, verliert Tempo, meldet den Stoß', () => {
    const walls = new SegmentGrid(12);
    walls.add({ ax: 30, ay: -20, bx: 30, by: 20, ref: -1 });
    const spec = carSpecFor('hatch');
    const car = createCarState(0, 0, 0, 14);
    let impact = 0;
    for (let t = 0; t < 4; t += DRIVE_STEP) {
      stepCar(car, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP);
      const result = resolveCar(car, spec.length / 2, spec.width / 2, { walls, solidCircles: true, half: 200 });
      impact = Math.max(impact, result.impact);
      expect(car.x + spec.length / 2).toBeLessThanOrEqual(30 + 1e-6);
    }
    expect(impact).toBeGreaterThan(8);
    // Gegen die Wand gedrückt kommt kein Tempo mehr zustande.
    expect(Math.abs(car.u)).toBeLessThan(3);
  });

  it('streift eine schräge Wand und gleitet daran entlang', () => {
    const walls = new SegmentGrid(12);
    walls.add({ ax: 0, ay: 3, bx: 100, by: 3, ref: -1 });
    const spec = carSpecFor('hatch');
    const car = createCarState(0, 0, 0.15, 12);
    for (let t = 0; t < 3; t += DRIVE_STEP) {
      stepCar(car, spec, { ...NO_INPUT, throttle: 0.5 }, DRIVE_STEP);
      resolveCar(car, spec.length / 2, spec.width / 2, { walls, solidCircles: true, half: 400 });
    }
    expect(car.x).toBeGreaterThan(15);
    expect(car.y).toBeLessThan(3);
  });

  it('andere Fahrzeuge halten das Auto auf, das eigene (skipId) nicht; Leute nur bei langsamer Fahrt', () => {
    const walls = new SegmentGrid(12);
    const dynamic = new DynamicColliders();
    dynamic.addBox(0, 0, 0, 2.2, 0.9, { id: -9 });
    dynamic.addBox(6, 0, 0, 2.2, 0.9, { id: -3 });
    dynamic.addCircle(0, 5, 0.3, { id: 12 });
    const car = createCarState(2, 0, 0, 0);
    const world = { walls, dynamic, skipId: -9, solidCircles: true, half: 100 };
    const a = resolveCar(car, 2.2, 0.9, world);
    expect(a.hits).toBeGreaterThan(0);
    expect(car.x).toBeLessThanOrEqual(6 - 4.4 + 1e-6);
    const free = createCarState(0, 5.1, 0, 0);
    const b = resolveCar(free, 2.2, 0.9, { ...world, solidCircles: false });
    expect(b.hits).toBe(0);
    const solid = createCarState(0, 5.1, 0, 0);
    expect(resolveCar(solid, 2.2, 0.9, world).hits).toBeGreaterThan(0);
  });

  it('ein Stoß neben der Mitte dreht das Auto an', () => {
    const walls = new SegmentGrid(12);
    // Wand trifft nur die linke Ecke.
    walls.add({ ax: 2.0, ay: 0.2, bx: 2.0, by: 3, ref: -1 });
    const car = createCarState(0, 0, 0, 10);
    resolveCar(car, 2.2, 0.9, { walls, solidCircles: true, half: 100 });
    expect(car.r).not.toBe(0);
    expect(Number.isFinite(car.r)).toBe(true);
  });
});
