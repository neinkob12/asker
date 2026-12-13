import { describe, expect, it } from 'vitest';
import type { KiezRoad } from '../world/types';
import { offsetLine, Polyline, segmentsCross } from './geom';
import { buildWalkGraph, findWalkPath, nearestWalkNode, smoothWalkPath, type WalkEnv } from './paths';

// Eine Straße von West nach Ost (y = 0, 7 m breit), Gehwege bis y = ±12; ein Haus nördlich zwischen x = 10 und 20.
const roads: KiezRoad[] = [{ class: 'residential', line: [-50, 0, 50, 0], width: 7 }];
const house = { x0: 10, x1: 20, y0: 6.5, y1: 12 };
const inHouse = (x: number, y: number) => x > house.x0 && x < house.x1 && y > house.y0 && y < house.y1;
const env: WalkEnv = {
  standable: (x, y) => Math.abs(y) > 3.5 && Math.abs(y) < 12 && !inHouse(x, y),
  open: (ax, ay, bx, by) => {
    // Die Hauswände als vier Strecken.
    const walls = [
      [house.x0, house.y0, house.x1, house.y0],
      [house.x1, house.y0, house.x1, house.y1],
      [house.x1, house.y1, house.x0, house.y1],
      [house.x0, house.y1, house.x0, house.y0],
    ];
    return !walls.some(([cx, cy, dx, dy]) => segmentsCross(ax, ay, bx, by, cx, cy, dx, dy));
  },
};

describe('Wegnetz der Fußgänger', () => {
  const graph = buildWalkGraph(roads, env);

  it('legt Gehwege auf beiden Seiten der Fahrbahn an, nie auf der Fahrbahn oder im Haus', () => {
    expect(graph.x.length).toBeGreaterThan(40);
    let north = 0;
    let south = 0;
    for (let i = 0; i < graph.x.length; i++) {
      expect(env.standable(graph.x[i], graph.y[i])).toBe(true);
      if (graph.y[i] > 0) north++;
      else south++;
    }
    expect(north).toBeGreaterThan(10);
    expect(south).toBeGreaterThan(10);
  });

  it('verbindet beide Seiten über Überwege', () => {
    const a = nearestWalkNode(graph, -40, 5.5, 3);
    const b = nearestWalkNode(graph, 40, -5.5, 3);
    expect(a).toBeGreaterThanOrEqual(0);
    expect(b).toBeGreaterThanOrEqual(0);
    expect(graph.component[a]).toBe(graph.component[b]);
    const path = findWalkPath(graph, a, b);
    expect(path[0]).toBe(a);
    expect(path[path.length - 1]).toBe(b);
    // Jeder Schritt folgt einer Verbindung.
    for (let i = 1; i < path.length; i++) expect(graph.links[path[i - 1]]).toContain(path[i]);
  });

  it('keine Verbindung geht durch eine Wand, und der geglättete Weg auch nicht', () => {
    for (let i = 0; i < graph.x.length; i++) {
      for (const j of graph.links[i]) expect(env.open(graph.x[i], graph.y[i], graph.x[j], graph.y[j])).toBe(true);
    }
    const a = nearestWalkNode(graph, 0, 5.5, 3);
    const b = nearestWalkNode(graph, 30, 5.5, 3);
    const smooth = smoothWalkPath(graph, findWalkPath(graph, a, b), env);
    expect(smooth.length).toBeGreaterThanOrEqual(4);
    for (let i = 2; i < smooth.length; i += 2) {
      expect(env.open(smooth[i - 2], smooth[i - 1], smooth[i], smooth[i + 1])).toBe(true);
    }
    // Auf einem geraden Gehweg bleiben nur wenige Punkte übrig.
    expect(smooth.length / 2).toBeLessThan(findWalkPath(graph, a, b).length);
  });

  it('legt auf Plätzen ein Raster an', () => {
    const withPlaza = buildWalkGraph(
      roads,
      { ...env, standable: (x, y) => env.standable(x, y) || (y > 20 && y < 40) },
      {
        plazas: [{ x: 0, y: 30, r: 9 }],
      },
    );
    expect(withPlaza.x.length).toBeGreaterThan(graph.x.length + 10);
  });
});

describe('Linienzüge', () => {
  it('misst Länge und findet Punkte', () => {
    const line = new Polyline([0, 0, 10, 0, 10, 10]);
    expect(line.length).toBeCloseTo(20);
    const p = line.at(15);
    expect(p.x).toBeCloseTo(10);
    expect(p.y).toBeCloseTo(5);
    expect(p.dy).toBeCloseTo(1);
    expect(line.project(12, 4).s).toBeCloseTo(14);
  });

  it('versetzt nach rechts in Laufrichtung', () => {
    // Nach Osten: rechts ist Süden.
    expect(offsetLine([0, 0, 10, 0], 2)).toEqual([0, -2, 10, -2]);
  });
});
