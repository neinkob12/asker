import { describe, expect, it } from 'vitest';
import { downness, hurt, newVitals, stepVitals, VITALS } from './vitals';

describe('Lebensanzeige', () => {
  it('Treffer ziehen ab, danach erholt sie sich erst nach der Pause', () => {
    const v = newVitals();
    expect(hurt(v, 0.2)).toBe(false);
    expect(v.health).toBeCloseTo(0.8);
    for (let t = 0; t < VITALS.regenDelay - 0.5; t += 0.1) stepVitals(v, 0.1);
    expect(v.health).toBeCloseTo(0.8);
    for (let t = 0; t < 10; t += 0.1) stepVitals(v, 0.1);
    expect(v.health).toBeGreaterThan(0.8);
    for (let t = 0; t < 100; t += 0.1) stepVitals(v, 0.1);
    expect(v.health).toBe(1);
  });
  it('bei 0 geht der Spieler zu Boden und steht am selben Ort wieder auf', () => {
    const v = newVitals();
    expect(hurt(v, 0.6)).toBe(false);
    expect(hurt(v, 0.6)).toBe(true);
    expect(v.down).toBeGreaterThan(0);
    expect(hurt(v, 0.5)).toBe(false);
    let woke = false;
    let peak = 0;
    for (let t = 0; t < 10 && !woke; t += 0.05) {
      woke = stepVitals(v, 0.05);
      peak = Math.max(peak, downness(v));
    }
    expect(woke).toBe(true);
    expect(peak).toBe(1);
    expect(downness(v)).toBe(0);
    expect(v.health).toBe(VITALS.wakeHealth);
  });
  it('der rote Rand klingt ab', () => {
    const v = newVitals();
    hurt(v, 0.2);
    expect(v.flash).toBeGreaterThan(0.5);
    for (let t = 0; t < 3; t += 0.1) stepVitals(v, 0.1);
    expect(v.flash).toBe(0);
  });
});
