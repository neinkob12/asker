import { describe, expect, it } from 'vitest';
import { specForModel } from './model';
import { ackermann, applyWheels, type WheelHandle, wheelAngles, wheelLayout } from './wheels';

describe('Räder', () => {
  it('Auto hat vier Räder, Zweirad zwei', () => {
    expect(wheelLayout(specForModel('klein'))).toHaveLength(4);
    expect(wheelLayout(specForModel('bike'))).toHaveLength(2);
    const layout = wheelLayout(specForModel('klein'));
    expect(layout.filter((w) => w.front)).toHaveLength(2);
    // Vorderräder liegen vorn (x positiv).
    for (const w of layout) expect(w.front ? w.x > 0 : w.x < 0).toBe(true);
  });

  it('Ackermann: das kurveninnere Rad schlägt weiter ein', () => {
    const [left, right] = ackermann(0.4, 2.45, 1.5);
    expect(left).toBeGreaterThan(right);
    expect(right).toBeGreaterThan(0.3);
    const [l2, r2] = ackermann(-0.4, 2.45, 1.5);
    expect(r2).toBeLessThan(l2);
    expect(ackermann(0, 2.45, 1.5)).toEqual([0, 0]);
  });

  it('Hinterräder schlagen nicht ein, alle drehen mit der Strecke', () => {
    const spec = specForModel('klein');
    const angles = wheelAngles(spec, wheelLayout(spec), 0.5, 10);
    const layout = wheelLayout(spec);
    layout.forEach((slot, i) => {
      expect(angles[i].spin).toBeCloseTo(10, 6);
      if (!slot.front) expect(angles[i].steer).toBe(0);
      else expect(Math.abs(angles[i].steer)).toBeGreaterThan(0.3);
    });
  });

  it('setzt Einschlag und Drehung auf eine Liste von Objekten', () => {
    const spec = specForModel('suv');
    const rotations: number[][] = [];
    const handles: WheelHandle[] = wheelLayout(spec).map((slot) => {
      const rec: number[] = [];
      rotations.push(rec);
      return {
        slot,
        object: {
          rotation: {
            set(x: number, y: number, z: number) {
              rec.length = 0;
              rec.push(x, y, z);
            },
          },
        },
      };
    });
    applyWheels(spec, handles, 0.3, 4);
    // Vorwärts rollen: Drehung um −Z.
    for (const rec of rotations) expect(rec[2]).toBeCloseTo(-4, 6);
    expect(rotations[0][1]).not.toBe(0);
    expect(rotations[2][1]).toBe(0);
  });
});
