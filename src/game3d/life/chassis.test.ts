import { describe, expect, it } from 'vitest';
import { blend, createChassis, followRear, lerpStep, turnToward, updateTilt } from './chassis';

const TILT = { roll: 0.01, rollMax: 0.05, pitch: 0.01, pitchMax: 0.04 };

describe('Fahrzeugbewegung im Bild', () => {
  it('interpoliert zwischen zwei Schritten', () => {
    expect(lerpStep(0, 10, 0.25)).toBeCloseTo(2.5);
    expect(lerpStep(0, 10, 2)).toBe(10);
  });

  it('läuft bei gleichmäßiger Fahrt mit gleichmäßigem Tempo pro Bild (auch bei schwankender Bildzeit)', () => {
    // Simulation: 30 Hz mit Tempo 10 m/s, Bildzeiten schwanken.
    const step = 1 / 30;
    let t = 0;
    let simTime = 0;
    let prev = 0;
    let cur = 0;
    const out: number[] = [];
    for (let i = 0; i < 200; i++) {
      t += 0.006 + (i % 7) * 0.004;
      while (simTime + step <= t) {
        simTime += step;
        prev = cur;
        cur = simTime * 10;
      }
      out.push(lerpStep(prev, cur, (t - simTime) / step));
    }
    for (let i = 1; i < out.length; i++) expect(out[i]).toBeGreaterThanOrEqual(out[i - 1] - 1e-9);
  });

  it('macht aus einem Knick im Weg einen Bogen: die Richtung ändert sich stetig und begrenzt', () => {
    const wheelbase = 2.3;
    const c = createChassis(0, 0, 1, 0, wheelbase);
    let last = c.yaw;
    let maxStep = 0;
    // Auf der x-Achse bis 10, dann rechtwinklig nach oben: Knick von 90 Grad bei einer Fahrt von 0,1 m pro Bild.
    for (let i = 1; i <= 400; i++) {
      const d = i * 0.1;
      const x = Math.min(d, 10);
      const y = Math.max(0, d - 10);
      followRear(c, x, y, wheelbase, d <= 10 ? 1 : 0, d <= 10 ? 0 : 1);
      const yaw = Math.atan2(c.hy, c.hx);
      maxStep = Math.max(maxStep, Math.abs(turnToward(last, yaw)));
      last = yaw;
    }
    // Ohne Glättung wäre es ein Sprung von π/2 in einem Bild.
    expect(maxStep).toBeLessThan(0.1);
    expect(last).toBeCloseTo(Math.PI / 2, 1);
    // Der Achsabstand bleibt.
    expect(Math.hypot(c.fx - c.rx, c.fy - c.ry)).toBeCloseTo(wheelbase, 6);
  });

  it('setzt die Hinterachse nach einem Sprung neu', () => {
    const c = createChassis(0, 0, 1, 0, 2);
    followRear(c, 100, 50, 2, 0, 1);
    expect(c.hy).toBeCloseTo(1);
    expect(c.hx).toBeCloseTo(0);
  });

  it('neigt beim Bremsen nach vorn (negativ) und in Linkskurven nach rechts (positiv)', () => {
    const c = createChassis(0, 0, 1, 0, 2);
    for (let i = 0; i < 60; i++) updateTilt(c, 1 / 60, 10, -5, TILT);
    expect(c.pitch).toBeLessThan(0);
    expect(Math.abs(c.pitch)).toBeLessThanOrEqual(TILT.pitchMax);
    // Linkskurve: Richtung dreht sich gegen den Uhrzeigersinn.
    let angle = 0;
    for (let i = 0; i < 60; i++) {
      angle += 0.02;
      c.hx = Math.cos(angle);
      c.hy = Math.sin(angle);
      updateTilt(c, 1 / 60, 10, 0, TILT);
    }
    expect(c.roll).toBeGreaterThan(0);
    expect(Math.abs(c.roll)).toBeLessThanOrEqual(TILT.rollMax);
  });

  it('blend hängt nicht an der Bildrate', () => {
    let a = 0;
    for (let i = 0; i < 60; i++) a += (1 - a) * blend(1 / 60, 0.2);
    let b = 0;
    for (let i = 0; i < 30; i++) b += (1 - b) * blend(1 / 30, 0.2);
    expect(a).toBeCloseTo(b, 6);
  });
});
