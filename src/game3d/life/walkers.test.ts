// Dauertest der Passanten am echten Kiez (Messlauf in walkHarness.ts): niemand geht rückwärts oder seitwärts, kein Zappeln,
// keine Wege durch Wände, Fahrbahn nur auf Übergängen, Ampeln werden beachtet, niemand erscheint vor den Augen, und das
// Gehtempo ist natürlich.

import { describe, expect, it } from 'vitest';
import { runWalkProbe, type WalkReport } from './walkHarness';

describe('Passanten im Dauerlauf', () => {
  const reports: WalkReport[] = [];
  for (const key of ['dauer-a', 'dauer-b']) reports.push(runWalkProbe({ seconds: 300, key }));
  const rainy = runWalkProbe({ seconds: 120, key: 'regen', rain: true });
  const sum = (f: (r: WalkReport) => number) => reports.reduce((a, r) => a + f(r), 0);

  it('niemand geht rückwärts oder seitwärts', () => {
    for (const r of reports) {
      expect(r.backwardShare).toBeLessThan(0.005);
      expect(r.backwardLongest).toBeLessThanOrEqual(1);
      expect(r.reverseShare).toBeLessThan(0.001);
    }
  });

  it('kaum Zappeln, niemand steht ohne Grund fest', () => {
    for (const r of reports) {
      expect(r.jitterEvents).toBeLessThan(30);
      expect(r.bodyFlips).toBeLessThan(30);
      expect(r.stallSeconds).toBeLessThan(60);
      expect(r.longJams).toBe(0);
    }
  });

  it('keine Wege durch Häuser, Möbel oder Gleise; Fahrbahn nur auf Übergängen', () => {
    for (const r of reports) {
      expect(r.inBuilding).toBe(0);
      expect(r.inSolid).toBe(0);
      expect(r.onRails).toBe(0);
      expect(r.offCrossingSeconds).toBeLessThan(r.crossingSeconds * 0.05 + 1);
      expect(r.standingBad).toBe(0);
    }
  });

  it('Abstand zueinander und Ampeln', () => {
    for (const r of reports) expect(r.overlapSteps).toBeLessThan((r.steps * 3) / 100);
    expect(sum((r) => r.signalViolations)).toBe(0);
    expect(sum((r) => r.waitSeconds.light + r.waitSeconds.traffic)).toBeGreaterThan(0);
  });

  it('nichts erscheint oder verschwindet vor den Augen des Spielers', () => {
    expect(sum((r) => r.spawnsInView)).toBe(0);
    expect(sum((r) => r.removalsInView)).toBeLessThanOrEqual(1);
  });

  it('Gehtempo gemächlich: Median 0,85 bis 1,2 m/s, nur Jogger schnell', () => {
    for (const r of [...reports, rainy]) {
      expect(r.pace.median).toBeGreaterThan(0.85);
      expect(r.pace.median).toBeLessThan(1.2);
      expect(r.pace.max).toBeLessThan(1.6);
      expect(r.pace.jogger).toBeGreaterThan(2.4);
      expect(r.pace.jogger).toBeLessThan(3.3);
    }
  });
}, 600000);
