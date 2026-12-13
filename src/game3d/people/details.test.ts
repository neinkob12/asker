import { describe, expect, it } from 'vitest';
import { keyedRandom, lookFor } from '../../core';
import { ACCESSORIES, type Accessory, colorDistance, contrasting, planDetails, wearsUniform } from './details';
import { buildFigureData } from './figure';

const boxCount = (key: string, partial: Parameters<typeof lookFor>[2], options = {}): number =>
  buildFigureData(lookFor(key, key, partial), key, options).parts.boxes.length;

describe('Zubehör und Einzelheiten', () => {
  it('würfelt fest aus dem Schlüssel: derselbe Schlüssel trägt dasselbe', () => {
    const look = lookFor('fest', 'Fest');
    expect(planDetails(look, keyedRandom('x'))).toEqual(planDetails(look, keyedRandom('x')));
  });

  it('gibt Dienstkleidung kein Zubehör, aber meist eine Uhr', () => {
    let watches = 0;
    for (let i = 0; i < 200; i++) {
      const look = lookFor(`dienst:${i}`, 'Dienst', { hat: i % 2 === 0 ? 'police' : 'customs' });
      expect(wearsUniform(look)).toBe(true);
      const plan = planDetails(look, keyedRandom(`dienst:${i}:details`));
      expect(plan.accessory).toBe('none');
      if (plan.watch) watches++;
    }
    expect(watches / 200).toBeGreaterThan(0.75);
  });

  it('setzt niemandem Kopfhörer unter eine Mütze', () => {
    for (let i = 0; i < 600; i++) {
      const look = lookFor(`mütze:${i}`, 'Mütze', { hat: 'cap' });
      expect(planDetails(look, keyedRandom(`mütze:${i}:details`)).accessory).not.toBe('headphones');
    }
  });

  it('würfelt jede Art von Zubehör, und etwa jede dritte Figur trägt keins', () => {
    const counts = new Map<Accessory, number>();
    for (let i = 0; i < 900; i++) {
      const look = lookFor(`vielfalt:${i}`, `Person ${i}`);
      const { accessory } = planDetails(look, keyedRandom(`vielfalt:${i}:details`));
      counts.set(accessory, (counts.get(accessory) ?? 0) + 1);
    }
    for (const accessory of ACCESSORIES) expect(counts.get(accessory) ?? 0).toBeGreaterThan(0);
    const none = (counts.get('none') ?? 0) / 900;
    expect(none).toBeGreaterThan(0.12);
    expect(none).toBeLessThan(0.55);
  });

  it('ein ausdrücklicher Wunsch überschreibt den Wurf, verschiebt aber die übrigen Würfe nicht', () => {
    const look = lookFor('wunsch', 'Wunsch');
    const plain = planDetails(look, keyedRandom('w'));
    const wished = planDetails(look, keyedRandom('w'), { accessory: 'scarf', watch: !plain.watch });
    expect(wished.accessory).toBe('scarf');
    expect(wished.watch).toBe(!plain.watch);
    expect(wished.color).toBe(plain.color);
    expect(wished.side).toBe(plain.side);
  });

  it('jedes Zubehör fügt der Figur Quader hinzu, und ohne bleibt es beim Körper', () => {
    const none = boxCount('zubehör', { hat: 'none', top: 'jacket' }, { accessory: 'none' });
    for (const accessory of ACCESSORIES.filter((entry) => entry !== 'none')) {
      expect(boxCount('zubehör', { hat: 'none', top: 'jacket' }, { accessory }), accessory).toBeGreaterThan(none);
    }
    // Der Rucksack ist das größte Teil: Packung, Tasche, Griff und sechs Träger.
    expect(
      boxCount('zubehör', { hat: 'none', top: 'jacket' }, { accessory: 'backpack' }) - none,
    ).toBeGreaterThanOrEqual(9);
  });

  it('Dienstkleidung bekommt Etuis, Funkgerät und Antenne dazu (zwei Etuis, Funkgerät, Antenne: vier Quader)', () => {
    const uniform = boxCount('dienst', { hat: 'police', top: 'jacket', feminine: false }, { accessory: 'none' });
    const casual = boxCount('dienst', { hat: 'cap', top: 'jacket', feminine: false }, { accessory: 'none' });
    expect(uniform - casual).toBe(4);
  });

  it('die Uhr kostet keinen Quader, sie wird auf das Handgelenk gemalt', () => {
    const look = { hat: 'none', top: 'jacket' } as const;
    expect(boxCount('uhr', look, { watch: true })).toBe(boxCount('uhr', look, { watch: false }));
    const a = buildFigureData(lookFor('uhr', 'uhr', look), 'uhr', { watch: true }).sheet.color.data;
    const b = buildFigureData(lookFor('uhr', 'uhr', look), 'uhr', { watch: false }).sheet.color.data;
    expect(Buffer.from(a).equals(Buffer.from(b))).toBe(false);
  });

  it('ein Wunsch ändert die Farben von Hose und Schuhen nicht', () => {
    const look = lookFor('farben', 'Farben', { hat: 'none' });
    const plain = buildFigureData(look, 'farben', { accessory: 'none' });
    const wished = buildFigureData(look, 'farben', { accessory: 'backpack', watch: true, build: plain.shape.build });
    // Die Hose liegt im Bogen an derselben Stelle (Oberschenkel hinten) und hat dieselbe Farbe.
    const thigh = (data: typeof plain) => data.body.thigh.faces.front;
    const at = (data: typeof plain) => data.sheet.color.get(thigh(data).x + 4, thigh(data).y + 12);
    expect(at(wished)).toBe(at(plain));
  });

  it('wählt Zubehör in einer Farbe, die sich vom Oberteil abhebt', () => {
    const colors = [0x23252b, 0x2b2d34, 0x8a6a2a, 0x2a4a6b];
    for (const against of [0x1b1b20, 0x22304c, 0x8a6a2a]) {
      for (let index = 0; index < colors.length; index++) {
        expect(colorDistance(contrasting(colors, index, against), against)).toBeGreaterThanOrEqual(0.22);
      }
    }
    // Wenn nichts passt, bleibt es bei der gewürfelten Farbe (lieber unauffällig als gar nichts).
    expect(contrasting([0x101010, 0x121212], 1, 0x101010)).toBe(0x121212);
  });

  it('misst den Abstand zweier Farben: gleich ist null, Schwarz zu Weiß etwa 1,7', () => {
    expect(colorDistance(0x336699, 0x336699)).toBe(0);
    expect(colorDistance(0x000000, 0xffffff)).toBeCloseTo(Math.sqrt(3), 6);
  });
});
