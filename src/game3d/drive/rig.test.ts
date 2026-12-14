import { describe, expect, it } from 'vitest';
import { SegmentGrid } from '../world/geo';
import { chaseDistance, clearDistance, type LookState, relaxLook, seatPoint } from './rig';

describe('Kamera im Auto', () => {
  it('der Fahrer sitzt links in Fahrtrichtung', () => {
    // Fährt nach Norden (heading π/2): links ist Westen.
    const p = seatPoint({ x: 10, y: 20, heading: Math.PI / 2 }, 4);
    expect(p.x).toBeLessThan(10);
    expect(p.y).toBeGreaterThan(20);
  });

  it('der Blick bleibt, solange die Maus sich bewegt, und kehrt danach weich zurück', () => {
    const look: LookState = { yaw: 1.2, pitch: 0.3, idle: 0 };
    for (let i = 0; i < 60; i++) relaxLook(look, 1 / 60, true);
    expect(look.yaw).toBeCloseTo(1.2, 6);
    // Kurz nach dem Loslassen noch nichts.
    for (let i = 0; i < 30; i++) relaxLook(look, 1 / 60, false);
    expect(look.yaw).toBeCloseTo(1.2, 6);
    // Dann zurück: stetig und ohne Überschwingen.
    let last = look.yaw;
    for (let i = 0; i < 400; i++) {
      relaxLook(look, 1 / 60, false);
      expect(look.yaw).toBeLessThanOrEqual(last + 1e-12);
      expect(look.yaw).toBeGreaterThanOrEqual(0);
      last = look.yaw;
    }
    expect(look.yaw).toBeLessThan(0.01);
    expect(look.pitch).toBeLessThan(0.01);
  });

  it('der Blick bleibt in den Grenzen', () => {
    const look: LookState = { yaw: 9, pitch: -9, idle: 0 };
    relaxLook(look, 1 / 60, true);
    expect(look.yaw).toBeLessThan(3);
    expect(look.pitch).toBeGreaterThan(-1);
  });

  it('die Verfolgerkamera wird vor einer Wand kürzer', () => {
    const walls = new SegmentGrid(12);
    walls.add({ ax: -4, ay: -20, bx: -4, by: 20, ref: -1 });
    const free = clearDistance(walls, { x: 0, y: 0 }, { x: -3, y: 0 });
    expect(free).toBeCloseTo(3, 6);
    const blocked = clearDistance(walls, { x: 0, y: 0 }, { x: -9, y: 0 });
    expect(blocked).toBeLessThan(4);
    expect(blocked).toBeGreaterThan(1.5);
    expect(chaseDistance(5.4).back).toBeGreaterThan(chaseDistance(3.9).back);
  });
});
