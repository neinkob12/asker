import { describe, expect, it } from 'vitest';
import { gableFits, roofGeometry, roofRect, roofRise } from './roofs';

/** Ein Rechteck 16 × 10 m, um 30 Grad gedreht, gegen den Uhrzeigersinn. */
function rotatedRect(w: number, h: number, angle: number): number[] {
  const c = Math.cos(angle);
  const s = Math.sin(angle);
  return [
    [0, 0],
    [w, 0],
    [w, h],
    [0, h],
  ].flatMap(([x, y]) => [x * c - y * s + 100, x * s + y * c - 50]);
}

describe('Dachformen', () => {
  it('findet das Rechteck eines gedrehten Grundrisses mit der langen Seite als Längsachse', () => {
    const rect = roofRect(rotatedRect(16, 10, (30 * Math.PI) / 180));
    expect(rect).not.toBeNull();
    if (!rect) return;
    expect(rect.hl).toBeCloseTo(8, 3);
    expect(rect.hs).toBeCloseTo(5, 3);
    expect(rect.fill).toBeCloseTo(1, 3);
    expect(Math.abs(rect.ux * Math.cos((30 * Math.PI) / 180) + rect.uy * Math.sin((30 * Math.PI) / 180))).toBeCloseTo(
      1,
      3,
    );
    expect(gableFits(rect, 0)).toBe(true);
  });

  it('lässt einen L-förmigen Grundriss nicht als Rechteck gelten', () => {
    const l = [0, 0, 20, 0, 20, 6, 6, 6, 6, 18, 0, 18];
    const rect = roofRect(l);
    expect(rect?.fill ?? 1).toBeLessThan(0.9);
    expect(gableFits(rect, 0)).toBe(false);
  });

  it('setzt Satteldach und Walmdach mit Überstand und stimmiger Höhe', () => {
    const rect = roofRect(rotatedRect(16, 10, 0));
    if (!rect) throw new Error('kein Rechteck');
    const rise = roofRise(rect.hs);
    expect(rise).toBeGreaterThan(1.3);
    expect(rise).toBeLessThan(4.2);
    const gable = roofGeometry(rect, { eave: 12, rise, overhang: 0.4, verge: [0.2, 0.2], hip: [false, false] });
    expect(gable.planes).toHaveLength(2);
    expect(gable.gables).toHaveLength(2);
    expect(gable.ridge.a[2]).toBeCloseTo(12 + rise, 6);
    // Die Traufe hängt um den Überstand tiefer.
    expect(gable.eaves[0].a[2]).toBeLessThan(12);
    const hip = roofGeometry(rect, { eave: 12, rise, overhang: 0.4, verge: [0.2, 0.2], hip: [true, true] });
    expect(hip.planes).toHaveLength(4);
    expect(hip.gables).toHaveLength(0);
    // Der First ist beim Walm um die Spannweite kürzer.
    const gableLen = Math.hypot(gable.ridge.b[0] - gable.ridge.a[0], gable.ridge.b[1] - gable.ridge.a[1]);
    const hipLen = Math.hypot(hip.ridge.b[0] - hip.ridge.a[0], hip.ridge.b[1] - hip.ridge.a[1]);
    expect(hipLen).toBeCloseTo(2 * (rect.hl - rect.hs), 3);
    expect(hipLen).toBeLessThan(gableLen);
  });
});
