import { describe, expect, it } from 'vitest';
import { lookFor } from '../../core';
import { ACCESSORIES } from './details';
import { buildFigureData } from './figure';
import { BONE_IDS } from './parts';

describe('Figur aus dem Code', () => {
  it('baut und bemalt hunderte verschiedene Looks, ohne dass der Bogen überläuft', () => {
    for (let i = 0; i < 400; i++) {
      const look = lookFor(`test:${i}`, `Person ${i}`);
      const { parts, sheet, shape } = buildFigureData(look, `test:${i}`);
      expect(parts.boxes.length).toBeGreaterThanOrEqual(16);
      expect(sheet.w).toBe(256);
      // Mit Nase, Ohren, Händen und Zubehör bleibt reichlich Platz im Bogen (gemessen: höchstens gut ein Drittel belegt).
      expect(sheet.usage).toBeLessThan(0.5);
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

  it('findet für die vollsten Figuren noch Platz: jedes Zubehör an Looks mit viel Haar, Kapuze und Dienstkleidung', () => {
    const crowded = [
      { hair: 'dreads' as const, hat: 'hood' as const, top: 'hoodie' as const, mouthItem: 'joint' as const },
      {
        hair: 'afro' as const,
        glasses: 'round' as const,
        earring: 'hoops' as const,
        tattoo: 'face' as const,
        teeth: 'grill' as const,
      },
      { hair: 'long' as const, mask: 'ffp' as const, top: 'puffer' as const, chain: 'pendant' as const },
      { hat: 'police' as const, top: 'jacket' as const },
      { hat: 'balaclava' as const, top: 'tracksuit' as const },
    ];
    for (const [i, partial] of crowded.entries()) {
      for (const accessory of ACCESSORIES) {
        const look = lookFor(`voll:${i}`, 'Voll', partial);
        const { sheet } = buildFigureData(look, `voll:${i}`, { accessory, watch: true, build: 'stocky' });
        expect(sheet.usage).toBeLessThan(0.6);
      }
    }
  });

  it('malt Nase und Ohren als eigene Quader am Kopf, und zwar nur, wo sie nicht verdeckt sind', () => {
    const bare = buildFigureData(lookFor('nase', 'Nase', { hair: 'short', hat: 'none', mask: 'none' }), 'nase');
    expect(bare.body.nose.bone).toBe('head');
    expect(bare.body.ear?.bone).toBe('head');
    expect(bare.body.earRight?.bone).toBe('head');
    // Die Nase steht vor dem Gesicht, die Ohren seitlich.
    expect(bare.body.nose.at[2]).toBeGreaterThan(bare.body.head.at[2] + bare.body.head.size[2] / 2 - 1);
    expect(bare.body.ear?.at[0]).toBeGreaterThan(bare.body.head.size[0] / 2 - 1);
    expect(bare.body.earRight?.at[0]).toBeLessThan(-(bare.body.head.size[0] / 2) + 1);
    // Lange Haare, Kapuze und Sturmhaube verdecken die Ohren: Dann gibt es keine.
    for (const partial of [{ hair: 'long' as const }, { hat: 'hood' as const }, { hat: 'balaclava' as const }]) {
      const covered = buildFigureData(lookFor('verdeckt', 'Verdeckt', partial), 'verdeckt');
      expect(covered.body.ear).toBeNull();
      expect(covered.body.earRight).toBeNull();
    }
  });

  it('gibt kräftigen Männern ab Mitte dreißig einen Bauch als eigenen Quader und anderen keinen', () => {
    const stocky = buildFigureData(lookFor('bauch', 'Bauch', { age: 55, feminine: false }), 'bauch', {
      build: 'stocky',
    });
    expect(stocky.body.belly).not.toBeNull();
    expect(stocky.shape.belly).toBeGreaterThanOrEqual(1.5);
    const young = buildFigureData(lookFor('jung', 'Jung', { age: 25, feminine: false }), 'jung', { build: 'slim' });
    expect(young.body.belly).toBeNull();
  });

  it('hellt sehr dunkle Kleidung auf, damit Nähte und Steppung nicht im Schwarz verschwinden', () => {
    const look = lookFor('schwarz', 'Schwarz', { top: 'tee', topColor: 1, hat: 'none' });
    const { sheet, body } = buildFigureData(look, 'schwarz');
    const t = body.torso.faces.front;
    let sum = 0;
    for (let i = 0; i < 8; i++) {
      const color = sheet.color.get(t.x + 4 + i, t.y + 14);
      sum += ((color >> 16) & 255) + ((color >> 8) & 255) + (color & 255);
    }
    // Das Schwarz der Palette (0x1b1b20) liegt bei etwa 29; gehoben sind es über 34.
    expect(sum / 24).toBeGreaterThan(34);
  });

  it('gibt Polizei und Zoll feste Hosen und schwarze Schuhe, egal wie gewürfelt wird', () => {
    const colorOf = (hat: 'police' | 'customs', key: string): number => {
      const { sheet, body } = buildFigureData(lookFor(key, key, { hat, top: 'jacket' }), key, { accessory: 'none' });
      const t = body.thigh.faces.front;
      // Mitte des Oberschenkels, unterhalb der aufgehellten Stellen.
      return sheet.color.get(t.x + 3, t.y + t.h - 3);
    };
    // Mehrere Schlüssel: Die Hose bleibt dieselbe, nur die Körnung wackelt.
    const police = [0, 1, 2, 3].map((i) => colorOf('police', `pol:${i}`));
    for (const color of police) expect(((color >> 16) & 255) + ((color >> 8) & 255)).toBeLessThan(0x80);
    const blueish = police.every((color) => (color & 255) > ((color >> 16) & 255));
    expect(blueish).toBe(true);
    const customs = [0, 1, 2, 3].map((i) => colorOf('customs', `zoll:${i}`));
    for (const color of customs) expect((color >> 8) & 255).toBeGreaterThanOrEqual(color & 255);
  });
});
