import { describe, expect, it } from 'vitest';
import { keyedRandom } from '../../core';
import { Sheet } from './sheet';

describe('Bogen der Figur', () => {
  it('legt Rechtecke so, dass sie sich nie überlappen und rundherum einen Pixel Rand lassen', () => {
    const sheet = new Sheet();
    const rng = keyedRandom('bogen');
    const patches: Array<{ x: number; y: number; w: number; h: number }> = [];
    for (let i = 0; i < 400; i++) {
      try {
        patches.push(sheet.patch(3 + Math.floor(rng() * 26), 3 + Math.floor(rng() * 26)));
      } catch {
        break;
      }
    }
    expect(patches.length).toBeGreaterThan(20);
    for (const a of patches) {
      // Mit Rand liegt jedes Rechteck ganz im Bogen.
      expect(a.x).toBeGreaterThanOrEqual(1);
      expect(a.y).toBeGreaterThanOrEqual(1);
      expect(a.x + a.w + 1).toBeLessThanOrEqual(sheet.w);
      expect(a.y + a.h + 1).toBeLessThanOrEqual(sheet.h);
    }
    for (const [i, a] of patches.entries()) {
      for (const b of patches.slice(i + 1)) {
        // Die belegte Fläche (Rechteck plus Rand) zweier Rechtecke überschneidet sich nicht.
        const apart =
          a.x + a.w + 1 <= b.x - 1 || b.x + b.w + 1 <= a.x - 1 || a.y + a.h + 1 <= b.y - 1 || b.y + b.h + 1 <= a.y - 1;
        expect(apart).toBe(true);
      }
    }
  });

  it('füllt den Bogen dicht: gleich große Rechtecke passen lückenlos nebeneinander', () => {
    const sheet = new Sheet();
    // 30 mal 30 mit Rand 32 mal 32: acht mal acht passen genau in 256 mal 256.
    let count = 0;
    for (;;) {
      try {
        sheet.patch(30, 30);
        count++;
      } catch {
        break;
      }
    }
    expect(count).toBe(64);
    expect(sheet.usage).toBeCloseTo(1, 6);
  });

  it('wirft, wenn ein Rechteck nicht mehr passt, und rechnet die Belegung mit Rand', () => {
    const sheet = new Sheet();
    expect(sheet.usage).toBe(0);
    sheet.patch(10, 10);
    expect(sheet.usage).toBeCloseTo((12 * 12) / (256 * 256), 8);
    sheet.patch(240, 240);
    expect(() => sheet.patch(200, 200)).toThrow('Der Bogen der Figur ist voll.');
  });

  it('rundet krumme Maße auf und legt nie ein Rechteck unter einem Pixel an', () => {
    const sheet = new Sheet();
    const patch = sheet.patch(3.2, 0.2);
    expect(patch.w).toBe(4);
    expect(patch.h).toBe(1);
  });

  it('zieht beim Ausbluten die Ränder um jedes Rechteck ein Pixel nach außen', () => {
    const sheet = new Sheet();
    const patch = sheet.patch(4, 4);
    patch.fill(0xff0000);
    sheet.bleed();
    expect(sheet.color.get(patch.x - 1, patch.y)).toBe(0xff0000);
    expect(sheet.color.get(patch.x + patch.w, patch.y + 2)).toBe(0xff0000);
    expect(sheet.color.get(patch.x + 1, patch.y - 1)).toBe(0xff0000);
    expect(sheet.color.get(patch.x + 1, patch.y + patch.h)).toBe(0xff0000);
  });
});
