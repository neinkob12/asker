import { describe, expect, it } from 'vitest';
import {
  alarm,
  fallOffset,
  HITS_TO_FALL,
  isDown,
  knockDown,
  newReaction,
  stepReaction,
  strike,
  TIMING,
  temperOf,
} from './reactions';

/** Findet einen Schlüssel mit dem gewünschten Wesen (die Würfel sind fest). */
function keyWith(temper: 'coward' | 'steady' | 'tough'): string {
  for (let i = 0; i < 500; i++) if (temperOf(`probe:${i}`) === temper) return `probe:${i}`;
  throw new Error('kein Schlüssel');
}
const run = (state: ReturnType<typeof newReaction>, seconds: number, dt = 0.05) => {
  let frame = stepReaction(state, 0);
  for (let t = 0; t < seconds; t += dt) frame = stepReaction(state, dt);
  return frame;
};

describe('Wesen aus dem Schlüssel', () => {
  it('ist fest und verteilt sich auf alle drei', () => {
    expect(temperOf('a')).toBe(temperOf('a'));
    const seen = new Set(Array.from({ length: 80 }, (_, i) => temperOf(`k${i}`)));
    expect(seen.size).toBe(3);
  });
});

describe('Ablauf nach einem Schlag', () => {
  it('Feigling: taumelt, flieht nach dem ersten Treffer und fällt nie', () => {
    const state = newReaction(keyWith('coward'), true);
    expect(strike(state, 0, 1)).toBe(true);
    expect(state.phase).toBe('stagger');
    const frame = stepReaction(state, 0.05);
    expect(frame.gesture).toBe('hit');
    expect(frame.mood).toBe('scared');
    expect(frame.frozen).toBe(true);
    run(state, TIMING.stagger + 0.1);
    expect(state.phase).toBe('flee');
    expect(stepReaction(state, 0.05).fleeing).toBe(true);
  });
  it('wer sich stellt: Deckung mit den Armen, wütend, fällt erst beim zweiten oder dritten Treffer', () => {
    for (const temper of ['steady', 'tough'] as const) {
      const state = newReaction(keyWith(temper), true);
      strike(state, 1, 0);
      run(state, TIMING.stagger + 0.1);
      expect(state.phase).toBe('guard');
      const guard = stepReaction(state, 0.05);
      expect(guard.gesture).toBe('guard');
      expect(guard.mood).toBe('angry');
      for (let hit = 2; hit < HITS_TO_FALL[temper]; hit++) {
        strike(state, 1, 0);
        expect(isDown(state)).toBe(false);
      }
      strike(state, 1, 0);
      expect(state.phase).toBe('fall');
    }
  });
  it('Sturz: kippt bis liegend, bleibt liegen, steht wieder auf und rennt dann weg', () => {
    const state = newReaction(keyWith('steady'), true);
    strike(state, 0, 1);
    strike(state, 0, 1);
    expect(state.phase).toBe('fall');
    let frame = run(state, TIMING.fall / 2);
    expect(frame.tilt).toBeGreaterThan(0);
    expect(frame.tilt).toBeLessThan(Math.PI / 2);
    frame = run(state, TIMING.fall);
    expect(state.phase).toBe('down');
    expect(frame.tilt).toBeCloseTo(Math.PI / 2, 6);
    expect(frame.frozen).toBe(true);
    // Liegen: mehrere Sekunden.
    frame = run(state, state.lie - 0.5);
    expect(frame.tilt).toBeCloseTo(Math.PI / 2, 6);
    run(state, 0.6);
    expect(state.phase).toBe('rise');
    frame = run(state, TIMING.rise / 2);
    expect(frame.tilt).toBeLessThan(Math.PI / 2);
    expect(frame.tilt).toBeGreaterThan(0);
    run(state, TIMING.rise);
    expect(state.phase).toBe('flee');
  });
  it('wer am Boden liegt, wird nicht weiter geschlagen', () => {
    const state = newReaction(keyWith('steady'), true);
    strike(state, 0, 1);
    strike(state, 0, 1);
    expect(strike(state, 0, 1)).toBe(false);
    expect(state.hits).toBe(2);
  });
  it('wer nicht weglaufen kann, stellt sich auch als Feigling', () => {
    const state = newReaction(keyWith('coward'), false);
    expect(state.temper).toBe('steady');
  });
  it('beruhigt sich ohne neuen Treffer und ist dann fertig', () => {
    const state = newReaction(keyWith('tough'), true);
    strike(state, 0, 1);
    const frame = run(state, TIMING.stagger + TIMING.guard + 0.5);
    expect(frame.done).toBe(true);
  });
  it('Rückstoß zeigt in Schlagrichtung und klingt ab', () => {
    const state = newReaction(keyWith('tough'), true);
    strike(state, 3, 0);
    const early = run(state, 0.12);
    expect(early.knockX).toBeGreaterThan(0.2);
    expect(Math.abs(early.knockY)).toBeLessThan(1e-9);
    const late = run(state, 2);
    expect(late.knockX).toBeLessThan(0.01);
  });
});

describe('Umstehende', () => {
  it('bleiben stehen und schauen hin oder rennen weg, fest aus dem Schlüssel', () => {
    const phases = new Set<string>();
    for (let i = 0; i < 60; i++) {
      const state = newReaction(`zeuge:${i}`, true);
      alarm(state, `zeuge:${i}`);
      phases.add(state.phase);
      const again = newReaction(`zeuge:${i}`, true);
      alarm(again, `zeuge:${i}`);
      expect(again.phase).toBe(state.phase);
    }
    expect(phases.has('flee')).toBe(true);
    expect(phases.has('gawk')).toBe(true);
    expect(phases.has('idle')).toBe(true);
  });
  it('Leute in Szenen rennen nie weg', () => {
    for (let i = 0; i < 60; i++) {
      const state = newReaction(`szene:${i}`, false);
      alarm(state, `szene:${i}`);
      expect(state.phase).not.toBe('flee');
    }
  });
});

describe('Sturz um die Hüfte', () => {
  it('steht: kein Versatz; liegt: Hüfte tief und nach vorn verschoben', () => {
    const up = fallOffset(0, 1.75);
    expect(up.y).toBeCloseTo(0, 9);
    expect(up.z).toBeCloseTo(0, 9);
    const down = fallOffset(Math.PI / 2, 1.75);
    expect(down.z).toBeCloseTo(1.75 * 0.52, 6);
    expect(down.y).toBeCloseTo(0.14, 6);
  });
});

describe('Vom Auto erwischt', () => {
  it('fällt sofort hin (auch wer sich sonst stellt), liegt, steht wieder auf und rennt oder deckt sich', () => {
    for (const temper of ['coward', 'steady', 'tough'] as const) {
      const state = newReaction(keyWith(temper), true);
      expect(knockDown(state, 1, 0)).toBe(true);
      expect(state.phase).toBe('fall');
      expect(stepReaction(state, TIMING.fall + 0.01).tilt).toBeGreaterThan(1.5);
      // Liegt, steht wieder auf, ist am Ende nicht mehr am Boden.
      for (let t = 0; t < 20; t += 0.05) stepReaction(state, 0.05);
      expect(isDown(state)).toBe(false);
    }
  });

  it('wer schon am Boden liegt, wird nicht noch einmal erwischt', () => {
    const state = newReaction(keyWith('steady'), true);
    knockDown(state, 1, 0);
    expect(knockDown(state, 0, 1)).toBe(false);
  });
});
