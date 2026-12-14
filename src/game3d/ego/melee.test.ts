import { describe, expect, it } from 'vitest';
import { MELEE, pickTarget } from './melee';

const at = (id: number, x: number, y: number, r = 0.3) => ({ id, x, y, r });

describe('Trefferwahl', () => {
  // Blick nach Norden: yaw 0 → vorn ist +y.
  it('trifft, wer direkt vor einem steht', () => {
    const hit = pickTarget(0, 0, 0, [at(1, 0, 1)]);
    expect(hit?.candidate.id).toBe(1);
    expect(hit?.angle).toBeCloseTo(0, 6);
  });
  it('trifft nicht, wer zu weit weg ist (Reichweite zur Körperkante)', () => {
    expect(pickTarget(0, 0, 0, [at(1, 0, MELEE.reach + 0.3 + 0.05)])).toBeNull();
    expect(pickTarget(0, 0, 0, [at(1, 0, MELEE.reach + 0.3 - 0.05)])).not.toBeNull();
  });
  it('trifft nicht, wer hinter einem steht', () => {
    expect(pickTarget(0, 0, 0, [at(1, 0, -0.9)])).toBeNull();
  });
  it('trifft nicht, wer seitlich außerhalb des Kegels steht', () => {
    // 60° zur Seite in 1 m Abstand: außerhalb von 25° plus Körperbreite.
    const a = (60 * Math.PI) / 180;
    expect(pickTarget(0, 0, 0, [at(1, -Math.sin(a), Math.cos(a))])).toBeNull();
    const b = (20 * Math.PI) / 180;
    expect(pickTarget(0, 0, 0, [at(1, -Math.sin(b), Math.cos(b))])).not.toBeNull();
  });
  it('folgt der Blickrichtung: yaw positiv dreht nach links (−x)', () => {
    const left = at(1, -1, 0);
    expect(pickTarget(0, 0, Math.PI / 2, [left])?.candidate.id).toBe(1);
    expect(pickTarget(0, 0, 0, [left])).toBeNull();
    expect(pickTarget(0, 0, -Math.PI / 2, [at(2, 1, 0)])?.candidate.id).toBe(2);
  });
  it('bei mehreren gewinnt, wer näher an der Blickrichtung steht', () => {
    const near = at(1, -0.45, 0.9);
    const straight = at(2, 0.02, 1.0);
    expect(pickTarget(0, 0, 0, [near, straight])?.candidate.id).toBe(2);
  });
  it('bei gleicher Richtung gewinnt der Nähere', () => {
    expect(pickTarget(0, 0, 0, [at(1, 0, 1.1), at(2, 0, 0.7)])?.candidate.id).toBe(2);
  });
  it('wer direkt am Körper steht (im Ziel), wird getroffen', () => {
    expect(pickTarget(0, 0, 0, [at(1, 0.1, 0.1)])).not.toBeNull();
  });
  it('niemand da: null', () => {
    expect(pickTarget(0, 0, 0, [])).toBeNull();
  });
});
