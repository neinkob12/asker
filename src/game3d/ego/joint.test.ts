import { Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { JOINT_DRAG, JOINT_KEYS, jointFrame } from './joint';
import { ARM, HIDDEN_BELOW, SHOULDERS } from './poses';

const v = (a: readonly [number, number, number]) => new Vector3(...a);

describe('Joint: Ablauf der Hände', () => {
  it('beginnt und endet unter dem Bildrand', () => {
    for (const p of [0, 1]) {
      const frame = jointFrame(p);
      expect(frame.right.wrist[1]).toBeLessThan(HIDDEN_BELOW);
      expect(frame.left.wrist[1]).toBeLessThan(HIDDEN_BELOW);
      expect(frame.flame).toBe(0);
    }
  });

  it('die Schlüsselbilder sind geordnet und enden bei 0 und 1', () => {
    expect(JOINT_KEYS[0].t).toBe(0);
    expect(JOINT_KEYS.at(-1)?.t).toBe(1);
    for (let i = 1; i < JOINT_KEYS.length; i++) expect(JOINT_KEYS[i].t).toBeGreaterThan(JOINT_KEYS[i - 1].t);
  });

  it('alle Haltungen liegen in Reichweite des Arms', () => {
    for (let p = 0; p <= 1; p += 0.01) {
      const frame = jointFrame(p);
      for (const side of ['left', 'right'] as const) {
        const d = v(frame[side].wrist).distanceTo(v(SHOULDERS[side]));
        expect(d).toBeLessThan(ARM.upper + ARM.lower - 0.03);
        expect(d).toBeGreaterThan(Math.abs(ARM.upper - ARM.lower) + 0.05);
      }
    }
  });

  it('die Hand bewegt sich stetig (höchstens 5 cm pro 1/60 s bei 4,2 s Ablauf)', () => {
    let last = jointFrame(0);
    for (let p = 1 / 252; p <= 1; p += 1 / 252) {
      const frame = jointFrame(p);
      for (const side of ['left', 'right'] as const) {
        expect(v(frame[side].wrist).distanceTo(v(last[side].wrist))).toBeLessThan(0.05);
      }
      expect(Math.abs(frame.ember - last.ember)).toBeLessThan(0.08);
      last = frame;
    }
  });

  it('zuerst Flamme, dann Glut, dann Rauch; Rauch erst nach dem Zug', () => {
    const lit = jointFrame(0.33);
    expect(lit.flame).toBeGreaterThan(0.9);
    expect(lit.smoke).toBe(0);
    const drag = jointFrame(JOINT_DRAG);
    expect(drag.ember).toBeGreaterThan(0.95);
    expect(drag.flame).toBe(0);
    expect(drag.smoke).toBeLessThan(0.1);
    expect(jointFrame(0.82).smoke).toBeGreaterThan(0.9);
  });

  it('ungültiger Fortschritt wird begrenzt', () => {
    expect(jointFrame(-3).flame).toBe(0);
    expect(jointFrame(9).flame).toBe(0);
    expect(Number.isFinite(jointFrame(Number.NaN).right.wrist[0])).toBe(true);
  });
});
