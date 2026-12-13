import { statSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { FURNITURE_IDS, furnitureModel } from './furniture';

/** Die Wanderung der Modelle: alle wichtigen Möbel müssen in der Datei sein. */
const REQUIRED = [
  'bin240',
  'litter',
  'glasscont',
  'bike',
  'bike2',
  'bikewreck',
  'scooter',
  'bollard',
  'column',
  'table',
  'chair',
  'parasol',
  'bench',
  'bikestand',
  'shelter',
  'stopsign',
  'sign_round',
  'signal',
  'crates1',
  'news',
  'aframe',
  'planter',
  'mast',
  'lantern',
  'hydrant',
  'mailbox',
  'litterstation',
  'fence',
  'barricade',
  'ticket',
  'parcel',
  'cabinet',
  'manhole',
];

describe('Straßenmöbel aus Blender (tools/build-furniture.py)', () => {
  it('enthält alle geforderten Modelle', () => {
    for (const id of REQUIRED) expect(FURNITURE_IDS, id).toContain(id);
  });

  it('bleibt klein (Datei unter 1,5 MB)', () => {
    const size = statSync(new URL('./data/furniture.json', import.meta.url)).size;
    expect(size).toBeLessThan(1_500_000);
  });

  it('hat in jeder Stufe endliche, passende Daten und wird mit der Entfernung einfacher', () => {
    for (const id of FURNITURE_IDS) {
      const model = furnitureModel(id);
      expect(model.lods[0], id).not.toBeNull();
      let last = Number.POSITIVE_INFINITY;
      model.lods.forEach((parts, level) => {
        if (!parts) return;
        let tris = 0;
        for (const part of parts) {
          const v = part.position.length / 3;
          expect(part.normal.length, id).toBe(v * 3);
          expect(part.color.length, id).toBe(v);
          if (part.uv) expect(part.uv.length, id).toBe(v * 2);
          expect(part.index.length % 3, id).toBe(0);
          for (const i of part.index) expect(i, id).toBeLessThan(v);
          for (const c of part.color) expect(c * 3, id).toBeLessThan(model.palette.length);
          tris += part.index.length / 3;
        }
        expect(tris, `${id} Stufe ${level}`).toBe(model.triangles[level]);
        expect(tris, `${id} Stufe ${level}`).toBeLessThanOrEqual(last);
        last = tris;
      });
    }
  });

  it('hat Größen wie in der Wirklichkeit', () => {
    const height = (id: string) => {
      let top = 0;
      for (const part of furnitureModel(id).lods[0] ?? []) {
        for (let i = 1; i < part.position.length; i += 3) top = Math.max(top, part.position[i]);
      }
      return top / 1000;
    };
    expect(height('bin240')).toBeGreaterThan(1.0);
    expect(height('bin240')).toBeLessThan(1.2);
    expect(height('bollard')).toBeGreaterThan(0.7);
    expect(height('bollard')).toBeLessThan(1.2);
    expect(height('mast')).toBeGreaterThan(7);
    expect(height('mast')).toBeLessThan(8);
    expect(height('lantern')).toBeGreaterThan(4);
    expect(height('lantern')).toBeLessThan(5.5);
    expect(height('manhole')).toBeLessThan(0.05);
  });

  it('lässt die Lichter der Ampel an den Stellen, die das Spiel schaltet', () => {
    // Linsenmitten bei y = 3,03 / 2,75 / 2,47, z = 0,285 (Stufe 0: Teile aus Licht und Glas)
    const parts = furnitureModel('signal').lods[0] ?? [];
    const lens = parts.filter((p) => p.material === 'light' || p.material === 'glass');
    expect(lens.length).toBeGreaterThan(0);
    for (const y of [3.03, 2.75, 2.47]) {
      let found = false;
      for (const part of lens) {
        let lo = Number.POSITIVE_INFINITY;
        let hi = Number.NEGATIVE_INFINITY;
        for (let i = 1; i < part.position.length; i += 3) {
          lo = Math.min(lo, part.position[i] / 1000);
          hi = Math.max(hi, part.position[i] / 1000);
        }
        if (lo < y && hi > y) found = true;
      }
      expect(found, `Linse bei ${y}`).toBe(true);
    }
  });

  it('kennt Druckflächen mit UVs', () => {
    const slots = new Set<string>();
    for (const id of FURNITURE_IDS) {
      for (const part of furnitureModel(id).lods[0] ?? []) if (part.slot) slots.add(part.slot);
    }
    for (const slot of ['litfass', 'face', 'ad', 'papers']) expect(slots.has(slot), slot).toBe(true);
  });
});
