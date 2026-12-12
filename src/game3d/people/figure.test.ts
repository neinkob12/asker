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

  it('lässt das Gesicht im Dunkeln mitleuchten, aber schwächer als es selbst, und lässt die Glut in Ruhe', () => {
    const look = lookFor('licht', 'Licht', { mouthItem: 'cigarette', skin: 2 });
    const { sheet, parts } = buildFigureData(look, 'licht');
    const head = parts.boxes.find((box) => box.bone === 'head' && box.size[1] === 14);
    if (!head) throw new Error('Kopf fehlt');
    const { x, y, w, h } = head.faces.front;
    let lit = 0;
    for (let py = y; py < y + h; py++) {
      for (let px = x; px < x + w; px++) {
        const glow = sheet.glow.get(px, py);
        const color = sheet.color.get(px, py);
        if (glow === 0) continue;
        lit++;
        for (const shift of [16, 8, 0]) expect((glow >> shift) & 255).toBeLessThan((color >> shift) & 255);
      }
    }
    // Fast jedes Pixel des Gesichts leuchtet ein wenig mit (nur reines Schwarz nicht).
    expect(lit).toBeGreaterThan(w * h * 0.9);
    // Die Zigarettenglut behält ihre volle Farbe.
    let embers = 0;
    for (let py = 0; py < sheet.h; py++)
      for (let px = 0; px < sheet.w; px++) if (sheet.glow.get(px, py) === 0xff8a30) embers++;
    expect(embers).toBeGreaterThan(0);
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
