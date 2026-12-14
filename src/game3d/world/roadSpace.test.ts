// Regel für Fahrbahn, Parkstreifen und Spuren (roadSpace.ts): Die Spuren liegen mittig in der freien Fahrbahn, der Parkstreifen
// wird nie befahren, und was nicht nebeneinander passt, wird zur Einbahnspur.

import { describe, expect, it } from 'vitest';
import { KIEZ_CHLODWIGPLATZ as K } from './data/chlodwigplatz';
import { bikeSide, LANE_STRIP_MIN, ONEWAY_STRIP_MIN, PARK_DEPTH, parkingOf, roadSpace } from './roadSpace';
import type { KiezRoad } from './types';

const road = (width: number, oneway = false, cls: KiezRoad['class'] = 'residential'): KiezRoad => ({
  class: cls,
  width,
  oneway,
  line: [0, 0, 60, 0],
});

describe('roadSpace', () => {
  it('Einbahnspur ohne Parkstreifen liegt in der Mitte der Fahrbahn', () => {
    const space = roadSpace(road(6.5, true, 'primary'));
    expect(space.forward.center).toBeCloseTo(0, 6);
    expect(space.forward.strip).toBeCloseTo(6.5, 6);
    expect(space.backward).toBeNull();
  });

  it('Einbahnspur neben einem Parkstreifen rückt in die Mitte des Rests', () => {
    const space = roadSpace(road(6.5, true));
    expect(space.parkRight).toBe(true);
    expect(space.parkLeft).toBe(false);
    // Frei sind −3,25 … 3,25 − PARK_DEPTH.
    expect(space.forward.center).toBeCloseTo((-3.25 + 3.25 - PARK_DEPTH) / 2, 6);
    expect(space.forward.strip).toBeCloseTo(6.5 - PARK_DEPTH, 6);
  });

  it('zwei Richtungen: je eine Spur in der Mitte ihrer Hälfte, die Gegenspur links der Linie', () => {
    const space = roadSpace(road(6.5));
    expect(space.parkRight || space.parkLeft).toBe(false);
    expect(space.forward.center).toBeCloseTo(1.625, 6);
    expect(space.backward?.center).toBeCloseTo(-1.625, 6);
    expect(space.forward.strip).toBeCloseTo(3.25, 6);
  });

  it('zu schmal für zwei Richtungen: nur eine Spur, kein Parkstreifen', () => {
    const space = roadSpace(road(3.9));
    expect(space.squeezed).toBe(true);
    expect(space.backward).toBeNull();
    expect(space.forward.center).toBeCloseTo(0, 6);
  });

  it('Parkstreifen nur, wo die Spuren daneben noch ihre Mindestbreite behalten', () => {
    for (const width of [5.5, 6, 6.5, 7, 7.5, 8, 9, 10, 11, 13]) {
      for (const oneway of [false, true]) {
        const r = road(width, oneway);
        const space = roadSpace(r);
        const need = oneway ? ONEWAY_STRIP_MIN : 2 * LANE_STRIP_MIN;
        if (space.parkLeft || space.parkRight)
          expect(space.hi - space.lo, `${width} ${oneway}`).toBeGreaterThanOrEqual(need);
        // Spur und Parkstreifen überschneiden sich nie: Die Spur liegt ganz in der freien Fahrbahn.
        for (const lane of [space.forward, space.backward]) {
          if (!lane) continue;
          expect(lane.center - lane.strip / 2).toBeGreaterThanOrEqual(-width / 2 - 1e-9);
          expect(lane.center + lane.strip / 2).toBeLessThanOrEqual(width / 2 + 1e-9);
          if (space.parkRight) expect(lane.center + lane.strip / 2).toBeLessThanOrEqual(width / 2 - PARK_DEPTH + 1e-9);
        }
        expect(parkingOf(r)).toEqual({ right: space.parkRight, left: space.parkLeft });
      }
    }
  });

  it('Buslinie: höchstens eine Parkseite', () => {
    const two = parkingOf(road(11), false);
    const bus = parkingOf(road(11), true);
    expect(two).toEqual({ right: true, left: true });
    expect(bus.right && bus.left).toBe(false);
  });

  it('Räder halten sich rechts im Streifen und weiter weg von parkenden Autos', () => {
    const free = bikeSide({ strip: 3.25, parkedRight: false });
    const parked = bikeSide({ strip: 3.25, parkedRight: true });
    expect(free).toBeGreaterThan(parked);
    expect(parked).toBeGreaterThanOrEqual(0);
  });

  it('jede Straße der Daten bekommt Spuren, die in ihre Fahrbahn passen', () => {
    for (const r of K.roads) {
      if (!['primary', 'secondary', 'tertiary', 'residential'].includes(r.class)) continue;
      const space = roadSpace(r);
      expect(space.hi).toBeGreaterThan(space.lo);
      for (const lane of [space.forward, space.backward]) {
        if (!lane) continue;
        expect(Math.abs(lane.center) + lane.strip / 2).toBeLessThanOrEqual(r.width / 2 + 1e-9);
      }
    }
  });
});
