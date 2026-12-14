import { describe, expect, it } from 'vitest';
import { tramAt, tramPlan } from './tramPlan';

describe('Fahrplan der Stadtbahn', () => {
  const plan = tramPlan(440, 180, { period: 160, dwell: 20, train: 30 });

  it('hält genau an der Haltestelle und steht dort so lange wie vorgesehen', () => {
    expect(plan.dwellFrom).toBeGreaterThan(0);
    expect(plan.dwellTo - plan.dwellFrom).toBeCloseTo(20, 0);
    const mid = tramAt(plan, (plan.dwellFrom + plan.dwellTo) / 2);
    expect(mid.dwelling).toBe(true);
    expect(mid.s).toBeCloseTo(180, 0);
    expect(Math.abs(mid.speed)).toBeLessThan(0.05);
  });

  it('fährt nur vorwärts, nie schneller als erlaubt, und verlässt den Ausschnitt', () => {
    let last = -1e9;
    for (let t = 0; t < plan.runTime; t += 0.2) {
      const state = tramAt(plan, t);
      expect(state.active).toBe(true);
      expect(state.s).toBeGreaterThanOrEqual(last - 1e-6);
      expect(state.speed).toBeLessThanOrEqual(11.2);
      last = state.s;
    }
    expect(last).toBeGreaterThan(440);
    expect(plan.runTime).toBeLessThan(160);
  });

  it('kommt im Takt wieder', () => {
    const a = tramAt(plan, 37);
    const b = tramAt(plan, 37 + 160 * 3);
    expect(b.s).toBeCloseTo(a.s, 5);
    // Nach der Fahrt ist bis zum nächsten Zug Ruhe.
    expect(tramAt(plan, plan.runTime + 1).active).toBe(false);
  });

  it('bremst sanft (kein Sprung im Tempo)', () => {
    let lastSpeed = tramAt(plan, 0).speed;
    for (let t = 0.1; t < plan.runTime; t += 0.1) {
      const speed = tramAt(plan, t).speed;
      expect(Math.abs(speed - lastSpeed)).toBeLessThan(0.5);
      lastSpeed = speed;
    }
  });
});
