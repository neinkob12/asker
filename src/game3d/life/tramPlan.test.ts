import { describe, expect, it } from 'vitest';
import { createTimetable, minutesLabel, sectionSpans, tramAt, tramProfile } from './tramPlan';
import { TRAIN_LENGTH, TRAM_DWELL, TRAM_HEADWAY } from './transit';

const LENGTH = 460;
const STOP = 250;

describe('Bewegung der Stadtbahn', () => {
  const profile = tramProfile(LENGTH, STOP);

  it('hält genau an der Haltestelle und steht dort so lange wie vorgesehen', () => {
    expect(profile.dwellTo - profile.dwellFrom).toBeCloseTo(TRAM_DWELL, 5);
    const mid = tramAt(profile, (profile.dwellFrom + profile.dwellTo) / 2);
    expect(mid.dwelling).toBe(true);
    expect(mid.s).toBeCloseTo(STOP, 3);
    expect(mid.speed).toBeLessThan(0.01);
  });

  it('öffnet die Türen im Stand und schließt sie vor der Abfahrt', () => {
    expect(tramAt(profile, profile.dwellFrom - 1).doors).toBe(0);
    expect(tramAt(profile, profile.doorsOpenFrom + 3).doors).toBe(1);
    expect(tramAt(profile, profile.dwellTo + 0.5).doors).toBe(0);
  });

  it('fährt nur vorwärts, ohne Sprünge in Ort und Tempo', () => {
    let last = tramAt(profile, 0);
    let maxAccel = 0;
    const dt = 0.05;
    for (let t = dt; t < profile.runTime; t += dt) {
      const state = tramAt(profile, t);
      expect(state.s).toBeGreaterThanOrEqual(last.s - 1e-9);
      expect(state.speed).toBeLessThanOrEqual(profile.vmax + 1e-6);
      maxAccel = Math.max(maxAccel, Math.abs(state.speed - last.speed) / dt);
      // Der Ort folgt dem Tempo.
      expect(state.s - last.s).toBeCloseTo(((state.speed + last.speed) / 2) * dt, 1);
      last = state;
    }
    expect(maxAccel).toBeLessThan(1.3);
    expect(last.s).toBeGreaterThan(LENGTH);
  });

  it('besteht aus sechs Teilen hintereinander (zwei Wagen zu je drei)', () => {
    const spans = sectionSpans(100);
    expect(spans).toHaveLength(6);
    for (let i = 1; i < spans.length; i++) expect(spans[i].front).toBeLessThan(spans[i - 1].back + 1e-9);
    expect(spans[0].front - spans[5].back).toBeCloseTo(TRAIN_LENGTH, 0);
  });
});

describe('Fahrplan der Stadtbahn', () => {
  const profile = tramProfile(LENGTH, STOP);
  const make = () =>
    createTimetable({
      lines: 2,
      key: 'test',
      tracks: [0, 1].map(() => ({ runTime: profile.runTime, arrive: profile.dwellFrom, leave: profile.dwellTo })),
    });

  it('fährt im Takt, tags dichter als nachts, und wechselt die Linien', () => {
    const table = make();
    table.extend(3000);
    for (const track of [0, 1]) {
      const spawns = table.all(track).map((d) => d.spawn);
      for (let i = 1; i < spawns.length; i++) {
        const gap = spawns[i] - spawns[i - 1];
        expect(gap).toBeGreaterThanOrEqual(TRAM_HEADWAY.min);
        expect(gap).toBeLessThanOrEqual(TRAM_HEADWAY.day * (1 + TRAM_HEADWAY.jitter) + 1e-6);
      }
      const lines = new Set(
        table
          .all(track)
          .slice(0, 6)
          .map((d) => d.line),
      );
      expect(lines.size).toBe(2);
    }
    const night = make();
    night.setNight(1, 0);
    night.extend(3000);
    expect(night.all(0).length).toBeLessThan(table.all(0).length * 0.6);
  });

  it('lässt nie zwei Züge am selben Halt stehen und hält den Abstand', () => {
    const table = make();
    table.extend(4000);
    for (const track of [0, 1]) {
      for (let t = 0; t < 3500; t += 1) {
        const trains = table.trainsOn(track, t).map((d) => tramAt(profile, t - d.spawn));
        const standing = trains.filter((s) => s.dwelling);
        expect(standing.length).toBeLessThanOrEqual(1);
        const fronts = trains
          .filter((s) => s.active)
          .map((s) => s.s)
          .sort((a, b) => b - a);
        for (let i = 1; i < fronts.length; i++) expect(fronts[i - 1] - fronts[i]).toBeGreaterThan(TRAIN_LENGTH);
      }
    }
  });

  it('ist bei gleichem Schlüssel gleich', () => {
    const a = make();
    const b = make();
    a.extend(1000);
    b.extend(1000);
    expect(a.all(0)).toEqual(b.all(0));
  });

  it('zeigt die nächsten Halte für die Tafel', () => {
    const table = make();
    table.extend(1000);
    const next = table.upcoming(0, 100, 3);
    expect(next.length).toBeGreaterThan(0);
    expect(next[0].arrival).toBeLessThan(next[next.length - 1].arrival + 1);
  });

  it('nimmt einen gewendeten Zug auf das andere Gleis und wieder heraus', () => {
    const table = make();
    table.extend(600);
    const before = table.all(1).length;
    const moved = table.insert(1, 123, 0);
    expect(table.all(1).length).toBe(before + 1);
    const spawns = table.all(1).map((d) => d.spawn);
    expect([...spawns].sort((a, b) => a - b)).toEqual(spawns);
    expect(moved.track).toBe(1);
    table.remove(moved.id);
    expect(table.all(1).length).toBe(before);
    expect(table.all(1).some((d) => d.id === moved.id)).toBe(false);
  });

  it('beschriftet Wartezeiten', () => {
    expect(minutesLabel(10)).toBe('sofort');
    expect(minutesLabel(95)).toBe('2 min');
  });
});
