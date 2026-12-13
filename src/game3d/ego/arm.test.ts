import { Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { solveArm } from './arm';

const U = 0.29;
const L = 0.27;
const v = (x: number, y: number, z: number) => new Vector3(x, y, z);

describe('Arm in Ego-Sicht', () => {
  it('hält die Länge von Oberarm und Unterarm ein', () => {
    const shoulder = v(0.17, -0.25, 0);
    for (const target of [v(0.1, -0.18, -0.34), v(0.05, -0.1, -0.45), v(0.2, -0.4, -0.2)]) {
      const s = solveArm(shoulder, target, v(0.3, -1, 0.2), U, L);
      expect(s.elbow.distanceTo(shoulder)).toBeCloseTo(U, 6);
      expect(s.elbow.distanceTo(s.wrist)).toBeCloseTo(L, 6);
      expect(s.wrist.distanceTo(target)).toBeLessThan(1e-6);
    }
  });

  it('streckt sich zum Ziel, wenn es zu weit weg ist, statt zu reißen', () => {
    const shoulder = v(0, 0, 0);
    const s = solveArm(shoulder, v(0, 0, -2), v(0, -1, 0), U, L);
    expect(s.wrist.distanceTo(shoulder)).toBeLessThan(U + L);
    expect(s.wrist.distanceTo(shoulder)).toBeGreaterThan(U + L - 0.01);
    expect(s.wrist.x).toBeCloseTo(0, 6);
    expect(s.wrist.z).toBeLessThan(0);
    expect(s.stretch).toBeGreaterThan(0.99);
  });

  it('lässt den Ellbogen zum Hinweis ausweichen', () => {
    const shoulder = v(0.17, -0.25, 0);
    const target = v(0.1, -0.18, -0.34);
    const down = solveArm(shoulder, target, v(0, -1, 0), U, L);
    const up = solveArm(shoulder, target, v(0, 1, 0), U, L);
    expect(down.elbow.y).toBeLessThan(up.elbow.y);
    const out = solveArm(shoulder, target, v(1, 0, 0), U, L);
    expect(out.elbow.x).toBeGreaterThan(solveArm(shoulder, target, v(-1, 0, 0), U, L).elbow.x);
  });

  it('bleibt endlich bei Sonderfällen: Ziel in der Schulter, Hinweis entlang des Arms', () => {
    const shoulder = v(0, 0, 0);
    for (const [target, pole] of [
      [v(0, 0, 0), v(0, -1, 0)],
      [v(0, 0, -0.4), v(0, 0, -1)],
      [v(0, 0, 0.0001), v(0, 0, 0)],
    ] as const) {
      const s = solveArm(shoulder, target, pole, U, L);
      for (const value of [s.elbow.x, s.elbow.y, s.elbow.z, s.wrist.x, s.wrist.y, s.wrist.z, s.stretch]) {
        expect(Number.isFinite(value)).toBe(true);
      }
    }
  });
});
