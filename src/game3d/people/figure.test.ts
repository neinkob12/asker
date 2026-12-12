import { describe, expect, it } from 'vitest';
import { lookFor } from '../../core';
import { buildFigureData } from './figure';
import { BONE_IDS } from './parts';

describe('Figur aus dem Code', () => {
  it('baut und bemalt hunderte verschiedene Looks, ohne dass der Bogen überläuft', () => {
    for (let i = 0; i < 400; i++) {
      const look = lookFor(`test:${i}`, `Person ${i}`);
      const { parts, sheet, shape } = buildFigureData(look, `test:${i}`);
      expect(parts.boxes.length).toBeGreaterThanOrEqual(16);
      expect(sheet.w).toBe(256);
      expect(shape.scale).toBeGreaterThan(0.9);
      expect(shape.scale).toBeLessThan(1.1);
    }
  });

  it('bemalt auch Sonderfälle: Sturmhaube, Polizei, Zoll, Afro mit Mütze, lange Haare', () => {
    const cases = [
      { hat: 'balaclava' as const },
      { hat: 'police' as const, top: 'suit' as const },
      { hat: 'customs' as const, top: 'tracksuit' as const },
      { hat: 'cap' as const, hair: 'afro' as const },
      { hair: 'long' as const, feminine: true, top: 'raincoat' as const },
      { hair: 'dreads' as const, mask: 'ffp' as const, mouthItem: 'joint' as const },
      { hair: 'braids' as const, glasses: 'round' as const, earring: 'hoops' as const },
    ];
    for (const [i, partial] of cases.entries()) {
      const look = lookFor(`sonder:${i}`, `Sonder ${i}`, partial);
      expect(() => buildFigureData(look, `sonder:${i}`)).not.toThrow();
    }
  });

  it('liefert ein gültiges Netz: Dreiecke, Bilder im Bogen, Knochen aus der Liste', () => {
    const look = lookFor('netz', 'Netz', { hair: 'ponytail', hat: 'cap', top: 'hoodie' });
    const { parts } = buildFigureData(look, 'netz');
    const geometry = parts.geometry();
    const index = geometry.getIndex();
    expect(index).not.toBeNull();
    expect((index?.count ?? 0) % 3).toBe(0);
    const uv = geometry.getAttribute('uv');
    for (let i = 0; i < uv.count; i++) {
      expect(uv.getX(i)).toBeGreaterThanOrEqual(0);
      expect(uv.getX(i)).toBeLessThanOrEqual(1);
      expect(uv.getY(i)).toBeGreaterThanOrEqual(0);
      expect(uv.getY(i)).toBeLessThanOrEqual(1);
    }
    const skin = geometry.getAttribute('skinIndex');
    for (let i = 0; i < skin.count; i++) expect(skin.getX(i)).toBeLessThan(BONE_IDS.length);
    // Jeder Quader hat 24 Punkte und 12 Dreiecke.
    expect(geometry.getAttribute('position').count).toBe(parts.boxes.length * 24);
    expect(index?.count).toBe(parts.boxes.length * 36);
  });

  it('ist deterministisch: derselbe Schlüssel malt dasselbe Bild', () => {
    const look = lookFor('gleich', 'Gleich');
    const a = buildFigureData(look, 'x').sheet.color.data;
    const b = buildFigureData(look, 'x').sheet.color.data;
    expect(Buffer.from(a).equals(Buffer.from(b))).toBe(true);
    const c = buildFigureData(look, 'y').sheet.color.data;
    expect(Buffer.from(a).equals(Buffer.from(c))).toBe(false);
  });
});
