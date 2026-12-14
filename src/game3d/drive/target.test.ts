import { describe, expect, it } from 'vitest';
import { type CarCandidate, distanceToCar, ENTER_REACH, pickCar } from './target';

const car = (id: string, x: number, y: number, over: Partial<CarCandidate> = {}): CarCandidate => ({
  id,
  source: 'parked',
  x,
  y,
  heading: 0,
  hx: 2.2,
  hz: 0.9,
  speed: 0,
  ...over,
});

describe('Auto zum Einsteigen finden', () => {
  it('misst den Abstand zur Karosserie, nicht zur Mitte', () => {
    expect(distanceToCar(0, 1.9, car('a', 0, 0))).toBeCloseTo(1.0, 6);
    expect(distanceToCar(3.2, 0, car('a', 0, 0))).toBeCloseTo(1.0, 6);
    expect(distanceToCar(0.5, 0.2, car('a', 0, 0))).toBe(0);
  });

  it('nimmt nichts, wenn nichts in Reichweite ist', () => {
    expect(pickCar([car('a', 0, 6)], 0, 0, 0)).toBeNull();
    expect(pickCar([], 0, 0, 0)).toBeNull();
    expect(pickCar([car('a', 0, ENTER_REACH + 0.9 + 0.3)], 0, 0, 0)).toBeNull();
  });

  it('nimmt das nächste Auto', () => {
    const picked = pickCar([car('weit', 0, 3.8), car('nah', 0, 2.5)], 0, 0, 0);
    expect(picked?.car.id).toBe('nah');
  });

  it('bevorzugt das Auto, das man ansieht', () => {
    // Zwei Autos etwa gleich weit; Blick nach Norden (yaw 0): das im Norden gewinnt.
    const picked = pickCar([car('hinten', 0, -2.6), car('vorn', 0, 2.5)], 0, 0, 0);
    expect(picked?.car.id).toBe('vorn');
    // Dreht man sich um, wechselt die Wahl.
    expect(pickCar([car('hinten', 0, -2.6), car('vorn', 0, 2.5)], 0, 0, Math.PI)?.car.id).toBe('hinten');
  });

  it('ein Auto im Verkehr nur, wenn es steht oder langsam ist', () => {
    expect(pickCar([car('fahrend', 0, 2.5, { source: 'traffic', speed: 9 })], 0, 0, 0)).toBeNull();
    expect(pickCar([car('ampel', 0, 2.5, { source: 'traffic', speed: 0.2 })], 0, 0, 0)?.car.id).toBe('ampel');
  });

  it('ein Auto genau hinter dem Rücken zählt nicht, direkt daneben schon', () => {
    expect(pickCar([car('hinten', 0, -2.6)], 0, 0, 0)).toBeNull();
    expect(pickCar([car('neben', 2.2, 0, { heading: Math.PI / 2 })], 0, 0, 0)?.car.id).toBe('neben');
  });
});
