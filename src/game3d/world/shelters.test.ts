// Wartehäuschen stehen nicht auf den Gleisen (Rückmeldung des Spielers: „Die Bahnstation ist noch auf den Gleisen“).
// Die echte Welt wird ohne Browser gebaut; jede Rückwand eines Häuschens muss Abstand zu JEDEM Gleis halten.

import { beforeAll, describe, expect, it } from 'vitest';
import { KIEZ_CHLODWIGPLATZ } from './data/chlodwigplatz';
import { type Segment, segmentDistance } from './geo';
import { buildHeadlessWorld, type HeadlessWorld } from './testing/headless';

describe('Wartehäuschen', () => {
  let world: HeadlessWorld;
  beforeAll(() => {
    world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ);
  }, 120000);

  it('halten Abstand zu allen Gleisen', () => {
    const rails = KIEZ_CHLODWIGPLATZ.roads.filter((road) => road.class === 'rail').map((road) => road.line);
    const shelters: Segment[] = [];
    world.collision.near(0, 0, 1e4, (seg) => {
      if (seg.kind === 'shelter') shelters.push(seg);
    });
    expect(shelters.length).toBeGreaterThan(0);
    let closest = Number.POSITIVE_INFINITY;
    for (const seg of shelters) {
      for (const [x, y] of [
        [seg.ax, seg.ay],
        [seg.bx, seg.by],
      ]) {
        for (const line of rails) {
          for (let i = 2; i < line.length; i += 2) {
            closest = Math.min(closest, segmentDistance(x, y, line[i - 2], line[i - 1], line[i], line[i + 1]).d);
          }
        }
      }
    }
    // Halbe Wagenbreite 1,33 m plus Luft.
    expect(closest).toBeGreaterThan(1.9);
  });
});
