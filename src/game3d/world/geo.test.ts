import { describe, expect, it } from 'vitest';
import { insetRing, lineLength, pointAlong, pointInRing, ringArea, ringBounds, ringCentroid, SegmentGrid } from './geo';

// Ein Quadrat 10 × 10 m, gegen den Uhrzeigersinn (wie in den Kiez-Daten).
const SQUARE: number[] = [0, 0, 10, 0, 10, 10, 0, 10];

describe('geo', () => {
  it('Fläche, Schwerpunkt und Rahmen', () => {
    expect(ringArea(SQUARE)).toBeCloseTo(100);
    expect(ringArea([...SQUARE].reverse().flatMap((_, i, a) => (i % 2 === 0 ? [a[i + 1], a[i]] : [])))).toBeCloseTo(
      -100,
    );
    const c = ringCentroid(SQUARE);
    expect(c.x).toBeCloseTo(5);
    expect(c.y).toBeCloseTo(5);
    expect(ringBounds(SQUARE)).toEqual({ x0: 0, y0: 0, x1: 10, y1: 10 });
  });

  it('Punkt im Ring', () => {
    expect(pointInRing(5, 5, SQUARE)).toBe(true);
    expect(pointInRing(11, 5, SQUARE)).toBe(false);
    expect(pointInRing(-0.1, 5, SQUARE)).toBe(false);
  });

  it('Länge und Punkt entlang einer Linie', () => {
    const line = [0, 0, 3, 4, 3, 10];
    expect(lineLength(line)).toBeCloseTo(11);
    const mid = pointAlong(line, 5);
    expect(mid.x).toBeCloseTo(3);
    expect(mid.y).toBeCloseTo(4 + 0);
    const end = pointAlong(line, 100);
    expect(end.y).toBeCloseTo(10);
  });

  it('Ring nach innen schieben: gleichmäßig und je Kante verschieden', () => {
    const inner = insetRing(SQUARE, [1, 1, 1, 1]);
    expect(inner).not.toBeNull();
    expect(ringArea(inner as number[])).toBeCloseTo(64, 0);
    // Nur die untere Kante (Punkt 0 → 1) rückt ein: 10 × 9 bleibt.
    const one = insetRing(SQUARE, [1, 0, 0, 0]);
    expect(ringArea(one as number[])).toBeCloseTo(90, 0);
    // Zu schmal: kein Ring.
    expect(insetRing(SQUARE, [6, 6, 6, 6])).toBeNull();
  });

  it('Liniengitter findet die nächste Strecke und kennt den Radius', () => {
    const grid = new SegmentGrid(10);
    grid.addLine([0, 0, 100, 0], 1);
    grid.addLine([0, 50, 100, 50], 2);
    const hit = grid.nearest(40, 4, 20);
    expect(hit?.segment.ref).toBe(1);
    expect(hit?.d).toBeCloseTo(4);
    expect(grid.nearest(40, 25, 5)).toBeNull();
    expect(grid.nearest(40, 4, 20, 1)).toBeNull();
  });
});
