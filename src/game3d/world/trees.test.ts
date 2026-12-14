import { describe, expect, it } from 'vitest';
import treeData from './data/trees.json';

describe('Straßenbäume aus Blender (tools/build-trees.py)', () => {
  it('hat fünf Arten mit Stamm und Laub, je Dreieck eine Farbe', () => {
    expect(treeData.variants.map((v) => v.name)).toEqual(['linde', 'pappel', 'platane', 'ahorn', 'birke']);
    for (const variant of treeData.variants) {
      for (const part of [variant.wood, variant.leaves]) {
        expect(part.position.length % 9, variant.name).toBe(0);
        expect(part.color.length, variant.name).toBe(part.position.length / 3);
        expect(part.position.every(Number.isFinite), variant.name).toBe(true);
      }
    }
  });

  it('bleibt Low Poly und hat die Größe eines Straßenbaums', () => {
    for (const variant of treeData.variants) {
      const triangles = (variant.wood.position.length + variant.leaves.position.length) / 9;
      expect(triangles, variant.name).toBeGreaterThan(300);
      expect(triangles, variant.name).toBeLessThan(1200);
      const ys = variant.leaves.position.filter((_, i) => i % 3 === 1);
      const top = Math.max(...ys) / 1000;
      expect(top, variant.name).toBeGreaterThan(2.4);
      expect(top, variant.name).toBeLessThan(4);
      // Der Stamm steht auf dem Boden (Y = 0); die geneigte Stammspitze ragt höchstens Millimeter darunter.
      const woodYs = variant.wood.position.filter((_, i) => i % 3 === 1);
      expect(Math.min(...woodYs), variant.name).toBeGreaterThanOrEqual(-20);
    }
  });
});
