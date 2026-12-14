import { describe, expect, it } from 'vitest';
import type { KiezRoad } from '../world/types';
import { createCrowd } from './crowd';
import { createFlocks } from './flock';
import { buildWalkGraph, type WalkEnv } from './paths';

// Ein Gitter aus Straßen alle 60 m, Gehwege dazwischen (Blöcke ohne Häuser).
const roads: KiezRoad[] = [];
for (let k = -120; k <= 120; k += 60) {
  roads.push({ class: 'residential', line: [-150, k, 150, k], width: 7 });
  roads.push({ class: 'residential', line: [k, -150, k, 150], width: 7 });
}
const onRoad = (x: number, y: number) => {
  const near = (v: number) => Math.abs(v - Math.round(v / 60) * 60) < 3.5;
  return near(x) || near(y);
};
const env: WalkEnv = {
  standable: (x, y) => !onRoad(x, y) && Math.abs(x) < 148 && Math.abs(y) < 148,
  open: () => true,
};

describe('Passanten', () => {
  const graph = buildWalkGraph(roads, env, { half: 150 });

  it('ein Fahrer, der aus dem Auto steigt, rennt auf dem Wegnetz weg und verschwindet am Ende', () => {
    const crowd = createCrowd(graph, env, 'fahrer', { onRoad });
    const runner = crowd.spawnRunner(1, 1, 2.2);
    expect(runner).not.toBeNull();
    expect(runner?.fleeing).toBe(true);
    expect(runner?.tempo).toBe(2.2);
    const input = { player: { x: 0, y: 0 }, mix: { count: 0, kinds: {} }, obstacles: [] };
    for (let i = 0; i < 4000 && crowd.walkers.includes(runner as never); i++) crowd.step(0.05, input);
    expect(crowd.walkers.includes(runner as never)).toBe(false);
  });

  it('füllen den Umkreis, gehen auf dem Gehweg und halten Abstand zum Spieler', () => {
    const crowd = createCrowd(graph, env, 'test', { onRoad });
    const player = { x: 30, y: 30 };
    const input = { player, mix: { count: 30, kinds: { stroll: 1, dog: 1, jogger: 1, phone: 1 } }, obstacles: [] };
    crowd.fill(input);
    expect(crowd.walkers.length).toBeGreaterThan(20);
    let onRoadSteps = 0;
    let total = 0;
    let tooClose = 0;
    for (let i = 0; i < 1200; i++) {
      crowd.step(0.05, input);
      for (const w of crowd.walkers) {
        total++;
        if (w.onRoad) onRoadSteps++;
        if (Math.hypot(w.x - player.x, w.y - player.y) < 0.5) tooClose++;
        expect(Number.isFinite(w.x) && Number.isFinite(w.y)).toBe(true);
      }
    }
    // Auf der Fahrbahn nur beim Überqueren (wenig Zeit).
    expect(onRoadSteps / total).toBeLessThan(0.15);
    expect(tooClose).toBe(0);
    expect(crowd.walkers.length).toBeGreaterThan(20);
  });

  it('sind gleich bei gleichem Schlüssel', () => {
    const run = () => {
      const crowd = createCrowd(graph, env, 'gleich', { onRoad });
      const input = { player: { x: 0, y: 0 }, mix: { count: 12, kinds: { stroll: 1, couple: 1 } }, obstacles: [] };
      crowd.fill(input);
      for (let i = 0; i < 300; i++) crowd.step(0.05, input);
      return crowd.walkers.map((w) => [w.kind, Math.round(w.x * 10), Math.round(w.y * 10)]);
    };
    expect(run()).toEqual(run());
  });
});

describe('Tauben', () => {
  const spots = [
    { x: 0, y: 0 },
    { x: 30, y: 0 },
    { x: 0, y: 30 },
  ];

  it('flattern auf, wenn jemand kommt, und landen an einem anderen Platz', () => {
    const sim = createFlocks(spots, [8], 'test');
    const flock = sim.flocks[0];
    const start = flock.spot;
    // Eine Weile Ruhe: Sie bleiben am Boden.
    for (let i = 0; i < 100; i++) sim.step(0.05, []);
    expect(flock.birds.every((bird) => bird.state === 'ground')).toBe(true);
    const at = spots[start];
    sim.step(0.05, [{ x: at.x, y: at.y, r: 4 }]);
    expect(flock.flying).toBe(true);
    let maxHeight = 0;
    for (let i = 0; i < 200; i++) {
      sim.step(0.05, []);
      for (const bird of flock.birds) maxHeight = Math.max(maxHeight, bird.h);
    }
    expect(maxHeight).toBeGreaterThan(2);
    expect(flock.flying).toBe(false);
    expect(flock.spot).not.toBe(start);
    const there = spots[flock.spot];
    for (const bird of flock.birds) expect(Math.hypot(bird.x - there.x, bird.y - there.y)).toBeLessThan(4);
  });
});
