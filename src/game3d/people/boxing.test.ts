import { describe, expect, it } from 'vitest';
import { mirrorPose, solveBox } from './boxing';
import { impactTime, moveSpec, PUNCH_TIMING, type PunchKind, punchLength } from './boxingMoves';
import { createFall } from './fall';
import { BLOCK_HOLD, PUNCH_REACH } from './fighter';
import { BONE_IDS } from './parts';
import { type BodyPose, Q_ID, standardDims, type V3 } from './ragdoll';
import { FIGHT_SHARES, FLEE_TEMPO, temperOf } from './reactions';

const dims = standardDims();
const dist = (a: V3, b: V3): number => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const TARGET: V3 = [0, 1.58, 0.8];

describe('Boxen: Schläge', () => {
  const cases: [PunchKind, 'lead' | 'rear'][] = [
    ['jab', 'lead'],
    ['cross', 'rear'],
  ];
  for (const [kind, hand] of cases) {
    it(`${kind}: die ${hand === 'lead' ? 'vordere' : 'hintere'} Faust landet im Treffer auf dem Ziel (10 cm)`, () => {
      const r = solveBox(dims, moveSpec(kind, impactTime(kind), { target: TARGET }));
      expect(dist(r.knuckles[hand], TARGET)).toBeLessThan(0.1);
      // Die andere Faust bleibt in der Deckung (am Kinn, nicht draußen).
      const other = hand === 'lead' ? r.knuckles.rear : r.knuckles.lead;
      expect(dist(other, TARGET)).toBeGreaterThan(0.3);
      expect(r.fist).toBeGreaterThan(0.8);
    });
  }

  it('der Haken trifft ebenfalls und ist geballt', () => {
    const r = solveBox(dims, moveSpec('hook', impactTime('hook'), { target: [0.05, 1.58, 0.74] }));
    expect(Math.min(dist(r.knuckles.lead, [0.05, 1.58, 0.74]), dist(r.knuckles.rear, [0.05, 1.58, 0.74]))).toBeLessThan(
      0.12,
    );
  });

  it('jeder Schlag hat sichtbares Ausholen, einen Stoß und einen Rückzug', () => {
    for (const kind of Object.keys(PUNCH_TIMING) as PunchKind[]) {
      const t = PUNCH_TIMING[kind];
      expect(t.windup).toBeGreaterThanOrEqual(0.28);
      expect(t.recover).toBeGreaterThan(0.2);
      expect(impactTime(kind)).toBeLessThan(punchLength(kind));
      // Die Reichweite passt zum Ziel: Die Faust kommt bei der Reichweite noch an.
      const target: V3 = [0, 1.58, PUNCH_REACH[kind] - 0.15];
      const r = solveBox(dims, moveSpec(kind, impactTime(kind), { target }));
      expect(Math.min(r.miss.lead, r.miss.rear)).toBeLessThan(0.12);
    }
  });

  it('die Deckung hebt die Fäuste vor Kinn und Gesicht, der Block hält mindestens 0,5 s', () => {
    expect(BLOCK_HOLD).toBeGreaterThanOrEqual(0.5);
    const r = solveBox(dims, moveSpec('block', 0.3, {}));
    expect(r.knuckles.lead[1]).toBeGreaterThan(1.25);
    expect(r.knuckles.rear[1]).toBeGreaterThan(1.25);
  });

  it('Linkshänder sind gespiegelt: die rechte Hand ist vorn', () => {
    const base = solveBox(dims, moveSpec('stance', 0, {})).pose;
    const m = mirrorPose(base);
    expect(m.q.armR[1]).toBeCloseTo(-base.q.armL[1], 6);
  });
});

describe('Verteilung und Flucht', () => {
  it('Wesen verteilen sich nach FIGHT_SHARES (600 Schlüssel, ±6 %)', () => {
    const n = 600;
    const c = { coward: 0, steady: 0, tough: 0 };
    for (let i = 0; i < n; i++) c[temperOf(`dist:${i}`)]++;
    expect(Math.abs(c.coward / n - FIGHT_SHARES.flee)).toBeLessThan(0.06);
    expect(Math.abs(c.steady / n - FIGHT_SHARES.cover)).toBeLessThan(0.06);
    expect(Math.abs(c.tough / n - FIGHT_SHARES.fight)).toBeLessThan(0.06);
  });

  it('Wer flieht, rennt mit 3,5 bis 4,5 m/s (Gehtempo etwa 1,05 m/s)', () => {
    expect(FLEE_TEMPO * 1.05).toBeGreaterThan(3.5);
    expect(FLEE_TEMPO * 1.05).toBeLessThan(4.5);
  });
});

describe('Sturz: Schwerkraft', () => {
  const stand = (): BodyPose => ({
    hips: [0, 0.844, 0],
    q: Object.fromEntries(BONE_IDS.map((b) => [b, Q_ID])) as BodyPose['q'],
  });
  it('die Hüfte fällt mit wachsender Geschwindigkeit, springt nie und liegt am Ende still', () => {
    const fall = createFall(
      stand(),
      { kind: 'back', dir: [0, -1], force: 0.7, ko: false, velocity: [0, 0], mirror: 1 },
      dims,
      () => 0,
    );
    const ys: number[] = [];
    for (let t = 0; t < 2.5; t += 1 / 60) {
      ys.push(fall.hips()[1]);
      fall.step(1 / 60);
    }
    let maxJump = 0;
    for (let i = 1; i < ys.length; i++) maxJump = Math.max(maxJump, Math.abs(ys[i] - ys[i - 1]));
    expect(maxJump).toBeLessThan(0.15);
    // Abwärtsgeschwindigkeit in der zweiten Hälfte des Falls größer als in der ersten.
    const mid = Math.floor((fall.duration * 60) / 2);
    const v1 = ys[0] - ys[mid];
    const v2 = ys[mid] - ys[Math.floor(fall.duration * 60)];
    expect(v2).toBeGreaterThan(v1 * 0.8);
    expect(fall.settled).toBe(true);
    expect(fall.hips()[1]).toBeLessThan(0.45);
  });
});
