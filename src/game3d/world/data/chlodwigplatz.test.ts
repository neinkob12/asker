import { describe, expect, it } from 'vitest';
import { pointInRing, ringArea } from '../geo';
import { KIEZ_CHLODWIGPLATZ as KIEZ } from './chlodwigplatz';

// Die Daten sind erzeugt (src/game3d/tools/build-kiez.py). Dieser Test hält fest, was die Welt von ihnen erwartet.
describe('Kiez Chlodwigplatz', () => {
  it('hat Gebäude, Straßen, Blöcke, Grün und Bäume in Maßen', () => {
    expect(KIEZ.half).toBe(220);
    expect(KIEZ.buildings.length).toBeGreaterThan(700);
    expect(KIEZ.roads.length).toBeGreaterThan(150);
    expect(KIEZ.blocks.length).toBeGreaterThan(20);
    expect(KIEZ.green.length).toBeGreaterThan(5);
    expect(KIEZ.trees.length).toBeGreaterThan(80 * 2);
  });

  it('Ringe: außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn, endliche Zahlen', () => {
    const rings = [...KIEZ.buildings, ...KIEZ.blocks, ...KIEZ.green, ...KIEZ.water];
    for (const area of rings) {
      expect(area.ring.length).toBeGreaterThanOrEqual(6);
      expect(ringArea(area.ring)).toBeGreaterThan(0);
      for (const hole of area.holes ?? []) expect(ringArea(hole)).toBeLessThan(0);
      for (const v of [...area.ring, ...(area.holes ?? []).flat()]) expect(Number.isFinite(v)).toBe(true);
    }
  });

  it('Regel HEIKEL: nur Wahrzeichen tragen einen echten Namen', () => {
    const named = KIEZ.buildings.filter((b) => b.name).map((b) => b.name);
    expect(named.sort()).toEqual(['Severinstorburg', 'St. Severin']);
  });

  it('die Severinstorburg steht am Platz, die Straßen haben Breite und Linie', () => {
    const gate = KIEZ.buildings.find((b) => b.name === 'Severinstorburg');
    expect(gate).toBeDefined();
    expect(pointInRing(-21, 6, gate?.ring ?? [])).toBe(true);
    for (const road of KIEZ.roads) {
      expect(road.width).toBeGreaterThan(0);
      expect(road.line.length).toBeGreaterThanOrEqual(4);
      expect(road.line.length % 2).toBe(0);
    }
  });

  it('alle Bäume liegen im Quadrat', () => {
    for (let i = 0; i < KIEZ.trees.length; i += 2) {
      expect(Math.abs(KIEZ.trees[i])).toBeLessThanOrEqual(KIEZ.half + 1);
      expect(Math.abs(KIEZ.trees[i + 1])).toBeLessThanOrEqual(KIEZ.half + 1);
    }
  });
});
