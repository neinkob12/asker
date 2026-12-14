import { describe, expect, it } from 'vitest';
import treeData from './data/trees.json';

type Part = { position: number[]; color: number[] };

/** Prüft ein Dreiecksnetz: gerichtete Kanten (nach Verschmelzen gleicher Punkte) und das Volumen mit Vorzeichen. */
function inspect(part: Part) {
  const key = (i: number) => `${part.position[i]},${part.position[i + 1]},${part.position[i + 2]}`;
  const edges = new Map<string, number>();
  let volume = 0;
  let degenerate = 0;
  for (let t = 0; t < part.position.length / 9; t++) {
    const ids = [0, 1, 2].map((k) => key(t * 9 + k * 3));
    if (new Set(ids).size < 3) degenerate++;
    for (const [a, b] of [
      [0, 1],
      [1, 2],
      [2, 0],
    ])
      edges.set(`${ids[a]}>${ids[b]}`, (edges.get(`${ids[a]}>${ids[b]}`) ?? 0) + 1);
    const [a, b, c] = [0, 1, 2].map((k) => part.position.slice(t * 9 + k * 3, t * 9 + k * 3 + 3).map((x) => x / 1000));
    volume +=
      (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0]) + a[2] * (b[0] * c[1] - b[1] * c[0])) /
      6;
  }
  // Jede Kante kommt einmal in jede Richtung vor: genau zwei Dreiecke, gleich gewunden.
  let open = 0;
  for (const [edge, n] of edges) {
    const [a, b] = edge.split('>');
    if (n !== 1 || edges.get(`${b}>${a}`) !== 1) open++;
  }
  return { open, volume, degenerate };
}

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
      expect(triangles, variant.name).toBeGreaterThan(500);
      expect(triangles, variant.name).toBeLessThan(950);
      const ys = variant.leaves.position.filter((_, i) => i % 3 === 1);
      const top = Math.max(...ys) / 1000;
      expect(top, variant.name).toBeGreaterThan(2.4);
      expect(top, variant.name).toBeLessThan(4);
      // Der Stamm steht auf dem Boden (Y = 0); die geneigte Stammspitze ragt höchstens Millimeter darunter.
      const woodYs = variant.wood.position.filter((_, i) => i % 3 === 1);
      expect(Math.min(...woodYs), variant.name).toBeGreaterThanOrEqual(-20);
    }
  });

  it('hat wasserdichte Kronen und Stämme ohne Löcher, Normalen nach außen (man sieht nirgends durch)', () => {
    for (const variant of treeData.variants) {
      for (const [tag, part] of [
        ['Laub', variant.leaves],
        ['Stamm', variant.wood],
      ] as const) {
        const { open, volume, degenerate } = inspect(part);
        expect(open, `${variant.name} ${tag}: Kanten ohne genau zwei Dreiecke`).toBe(0);
        expect(degenerate, `${variant.name} ${tag}: entartete Dreiecke`).toBe(0);
        expect(volume, `${variant.name} ${tag}: Volumen (positiv = Normalen außen)`).toBeGreaterThan(0.01);
      }
    }
  });

  it('färbt die Unterseite der Krone dunkler als das Dach', () => {
    for (const variant of treeData.variants) {
      const { position, color } = variant.leaves;
      let up = 0;
      let upN = 0;
      let down = 0;
      let downN = 0;
      for (let t = 0; t < position.length / 9; t++) {
        const p = (k: number) => position.slice(t * 9 + k * 3, t * 9 + k * 3 + 3);
        const [a, b, c] = [p(0), p(1), p(2)];
        const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
        const v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
        const ny = u[2] * v[0] - u[0] * v[2];
        const len = Math.hypot(u[1] * v[2] - u[2] * v[1], ny, u[0] * v[1] - u[1] * v[0]) || 1;
        const lum = color[t * 3 + 1];
        if (ny / len > 0.5) {
          up += lum;
          upN++;
        }
        if (ny / len < -0.5) {
          down += lum;
          downN++;
        }
      }
      expect(upN, variant.name).toBeGreaterThan(0);
      expect(downN, variant.name).toBeGreaterThan(0);
      expect(down / downN, variant.name).toBeLessThan(up / upN);
    }
  });
});
