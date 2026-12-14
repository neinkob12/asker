// Die Umgebung der Fußgänger: was ist begehbar, wo steht eine Wand dazwischen, wie sieht das Wegnetz aus. Aus
// createLife herausgezogen, damit die Proben (walkHarness.ts) genau dieselbe Welt benutzen wie das Spiel.

import { SegmentGrid } from '../world/geo';
import type { Crossing } from '../world/ground';
import type { KiezData } from '../world/types';
import { segmentDistance, segmentsCross } from './geom';
import { buildWalkGraph, type WalkEnv, type WalkGraph } from './paths';
import type { LifePlaces } from './places';

/** Was die Fußgänger von der Welt brauchen (der Kiez, oder die Welt ohne Browser aus den Proben). */
export interface WalkWorld {
  data: KiezData;
  buildings: { index: { find(x: number, y: number): number } };
  collision: SegmentGrid;
  groundAt(x: number, y: number): number;
  /** Das Höhenfeld: `onPavement` fragt nur nach Gehweg oder Fahrbahn, ohne Rasen und Erhöhungen (Bahnsteig, Rampe). */
  ground?: { onPavement(x: number, y: number): boolean };
  crossings?: readonly Crossing[];
}

export interface WalkSetup {
  env: WalkEnv;
  graph: WalkGraph;
  /** Gehwegfläche (true) oder Fahrbahn und Rasen (false). */
  onBlock(x: number, y: number): boolean;
  /** Gleise: für Proben (Stehen auf den Schienen). */
  rails: SegmentGrid;
  standable(x: number, y: number, clearance?: number): boolean;
}

export function createWalkSetup(
  world: WalkWorld,
  places: LifePlaces,
  keepClearExtra: readonly { x: number; y: number; r: number }[] = [],
): WalkSetup {
  const data = world.data;
  const rails = new SegmentGrid(12);
  data.roads.forEach((road, i) => {
    if (road.class === 'rail') rails.addLine(road.line, i);
  });
  const keepClear = [...keepClearExtra, ...(places.obstacles ?? [])];
  const onBlock = (x: number, y: number) => world.ground?.onPavement(x, y) ?? world.groundAt(x, y) > 0.05;
  /** Eine Wand in der Nähe? Stufen (Bahnsteigkanten, Rasenkanten) zählen nicht: Zu Fuß steigt man hinauf. */
  const nearWall = (x: number, y: number, clearance: number): boolean => {
    let hit = false;
    world.collision.near(x, y, clearance, (s) => {
      if (hit || s.kind === 'step') return;
      if (segmentDistance(x, y, s.ax, s.ay, s.bx, s.by).d <= clearance) hit = true;
    });
    return hit;
  };
  const standable = (x: number, y: number, clearance = 0.55): boolean => {
    if (Math.abs(x) > data.half - 2 || Math.abs(y) > data.half - 2) return false;
    if (!onBlock(x, y)) return false;
    if (world.buildings.index.find(x, y) >= 0) return false;
    if (rails.nearest(x, y, 2.6)) return false;
    if (nearWall(x, y, clearance)) return false;
    for (const c of keepClear) if (Math.hypot(x - c.x, y - c.y) < c.r) return false;
    return true;
  };
  const crossesWall = (ax: number, ay: number, bx: number, by: number): boolean => {
    const mx = (ax + bx) / 2;
    const my = (ay + by) / 2;
    const reach = Math.hypot(bx - ax, by - ay) / 2 + 0.2;
    let hit = false;
    const test = (s: { ax: number; ay: number; bx: number; by: number; kind?: string }) => {
      if (s.kind === 'step') return;
      if (!hit && segmentsCross(ax, ay, bx, by, s.ax, s.ay, s.bx, s.by)) hit = true;
    };
    world.collision.near(mx, my, reach, test);
    if (!hit) rails.near(mx, my, reach, test);
    // Runde Hindernisse (Brunnen): Der Weg darf nicht durch sie führen.
    for (const o of places.obstacles ?? []) {
      if (!hit && segmentDistance(o.x, o.y, ax, ay, bx, by).d < o.r) hit = true;
    }
    return hit;
  };
  const env: WalkEnv = {
    standable: (x, y) => standable(x, y),
    open: (ax, ay, bx, by) => !crossesWall(ax, ay, bx, by),
    solid: (x, y, r) => {
      if (world.buildings.index.find(x, y) >= 0) return true;
      if (world.collision.nearest(x, y, r)) return true;
      for (const c of keepClear) if (Math.hypot(x - c.x, y - c.y) < c.r - 0.5) return true;
      return false;
    },
  };
  const graph = buildWalkGraph(data.roads, env, {
    plazas: places.plazas,
    half: data.half,
    crossings: world.crossings,
  });
  return { env, graph, onBlock, rails, standable };
}
