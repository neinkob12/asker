import { describe, expect, it } from 'vitest';
import { createLightPicker, type PickSource } from './lightPicker';

const lamps = (n: number, spacing = 20): PickSource[] =>
  Array.from({ length: n }, (_, i) => ({ x: i * spacing, y: 5, z: 0, distance: 26 }));

const OPTIONS = { slots: 4, fadeSeconds: 0.4, pickEvery: 0.25, stayMargin: 2 };

describe('Lichtauswahl', () => {
  it('beginnt mit voller Helligkeit an den nächsten Quellen', () => {
    const picker = createLightPicker(OPTIONS);
    picker.setSources(lamps(20));
    picker.update(1 / 60, 0, 0);
    const lit = picker.slots.filter((slot) => slot.source >= 0 && slot.weight === 1);
    expect(lit.length).toBeGreaterThan(0);
    expect(lit.some((slot) => slot.source === 0)).toBe(true);
  });

  it('Helligkeit ändert sich beim Gehen nie um mehr als ein Bildschritt der Blendzeit', () => {
    const picker = createLightPicker(OPTIONS);
    picker.setSources(lamps(40, 9));
    const dt = 1 / 60;
    picker.update(dt, 0, 0);
    // Gesamthelligkeit je Quelle über 20 Sekunden beim Gehen mit 5 m/s.
    const last = new Map<number, number>();
    for (const slot of picker.slots) if (slot.source >= 0) last.set(slot.source, slot.weight);
    let worst = 0;
    for (let i = 0; i < 20 * 60; i++) {
      picker.update(dt, i * dt * 5, 0);
      const now = new Map<number, number>();
      for (const slot of picker.slots) if (slot.source >= 0) now.set(slot.source, slot.weight);
      for (const [source, weight] of now) worst = Math.max(worst, Math.abs(weight - (last.get(source) ?? 0)));
      for (const [source, weight] of last) if (!now.has(source)) worst = Math.max(worst, weight);
      last.clear();
      for (const [source, weight] of now) last.set(source, weight);
    }
    // Ein Bild = 1/60 s bei 0,4 s Blendzeit = 0,042; nie ein Sprung.
    expect(worst).toBeLessThan(0.05);
  });

  it('wechselt den Platz einer Quelle erst nach dem Ausblenden', () => {
    const picker = createLightPicker({ ...OPTIONS, slots: 2 });
    picker.setSources(lamps(10, 6));
    picker.update(1 / 60, 0, 0);
    const first = picker.slots.map((slot) => slot.source);
    // Plötzlich weit weg: alte Quellen blenden aus, neue warten auf einen freien Platz.
    for (let i = 0; i < 20; i++) picker.update(1 / 60, 40, 0);
    for (const slot of picker.slots) if (first.includes(slot.source)) expect(slot.target).toBe(0);
    for (let i = 0; i < 60; i++) picker.update(1 / 60, 40, 0);
    expect(picker.slots.every((slot) => !first.includes(slot.source))).toBe(true);
    expect(picker.slots.some((slot) => slot.source >= 0 && slot.weight > 0.9)).toBe(true);
  });
});
