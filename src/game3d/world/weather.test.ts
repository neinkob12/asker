import { describe, expect, it } from 'vitest';
import { DRY_SECONDS, isRaining, RAIN_SECONDS, weatherPlan } from './weather';

describe('Wetterplan', () => {
  const plan = weatherPlan('labor');

  it('beginnt trocken und wechselt dann zwischen Regen und Trockenheit', () => {
    expect(isRaining(plan, 0)).toBe(false);
    for (let i = 1; i < plan.length; i++) {
      expect(plan[i].rain).toBe(!plan[i - 1].rain);
      expect(plan[i].from).toBeCloseTo(plan[i - 1].to, 9);
    }
  });

  it('hält die Zeiten ein und regnet nur einen kleinen Teil der Zeit', () => {
    for (const spell of plan) {
      const [min, max] = spell.rain ? RAIN_SECONDS : DRY_SECONDS;
      expect(spell.to - spell.from).toBeGreaterThanOrEqual(min);
      expect(spell.to - spell.from).toBeLessThanOrEqual(max);
    }
    const total = plan[plan.length - 1].to;
    let rainy = 0;
    for (const spell of plan) if (spell.rain) rainy += spell.to - spell.from;
    expect(rainy / total).toBeGreaterThan(0.12);
    expect(rainy / total).toBeLessThan(0.4);
  });

  it('ist bei gleichem Schlüssel gleich und bei anderem anders', () => {
    expect(weatherPlan('labor')).toEqual(plan);
    expect(weatherPlan('anders')).not.toEqual(plan);
  });

  it('zeigt Regen mitten in einem Regenabschnitt und Trockenheit mitten in einem trockenen', () => {
    const wet = plan[1];
    const dry = plan[2];
    expect(isRaining(plan, (wet.from + wet.to) / 2)).toBe(true);
    expect(isRaining(plan, (dry.from + dry.to) / 2)).toBe(false);
    expect(isRaining(plan, plan[plan.length - 1].to + 1)).toBe(false);
  });
});
