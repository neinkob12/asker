import { describe, expect, it } from 'vitest';
import { KIEZ_CHLODWIGPLATZ as K } from '../world/data/chlodwigplatz';
import { BUS_ROAD_NAMES } from '../world/data/transitStops';
import { isBusRoad, parkingOf } from '../world/roadSpace';
import { BUS_WIDTH, buildRoute, createBusSim, findLane, routeAt } from './busPlan';
import { buildLanes } from './lanes';
import { CHLODWIGPLATZ_LIFE } from './places';
import { createTraffic, TRAFFIC_STEP } from './traffic';
import { BUS_LINES, BUS_STOPS } from './transit';

const net = buildLanes(K.roads, { half: K.half, lights: CHLODWIGPLATZ_LIFE.lights });

describe('Buslinien', () => {
  it('liegen auf den Spuren, mit allen Haltestellen auf dem Weg', () => {
    for (const line of BUS_LINES) {
      const route = buildRoute(net, line, K.half);
      expect(route, line.id).not.toBeNull();
      if (!route) continue;
      expect(route.length, line.id).toBeGreaterThan(100);
      // Jede Spur schließt an die vorige an.
      for (let i = 1; i < route.lanes.length; i++) {
        expect(net.lanes[route.lanes[i - 1]].next, `${line.id} ${i}`).toContain(route.lanes[i]);
      }
      expect(route.stops.length, line.id).toBe(line.stops.length);
      // Der Weg ist stetig: Ende einer Spur = Anfang der nächsten.
      const p = { x: 0, y: 0, dx: 1, dy: 0 };
      const q = { x: 0, y: 0, dx: 1, dy: 0 };
      for (let i = 1; i < route.lanes.length; i++) {
        routeAt(net, route, route.starts[i] - 0.01, p);
        routeAt(net, route, route.starts[i] + 0.01, q);
        expect(Math.hypot(p.x - q.x, p.y - q.y), `${line.id} ${i}`).toBeLessThan(1.5);
      }
    }
  });

  it('fahren nur über Straßen, auf denen kein Parkstreifen zu schmal für sie ist', () => {
    // Wo ein Bus fährt, parkt höchstens eine Seite (Namen in BUS_ROAD_NAMES), und die freie Fahrbahn jeder Spur ist
    // breiter als der Bus mit Luft.
    for (const line of BUS_LINES) {
      const route = buildRoute(net, line, K.half);
      if (!route) continue;
      for (const id of route.lanes) {
        const lane = net.lanes[id];
        if (lane.road < 0) continue;
        const road = K.roads[lane.road];
        const park = parkingOf(road, isBusRoad(road, BUS_ROAD_NAMES));
        if (park.right || park.left) {
          expect(
            isBusRoad(road, BUS_ROAD_NAMES),
            `${line.id}: ${road.name} hat Parkstreifen, ist aber nicht als Busstraße eingetragen`,
          ).toBe(true);
          expect(park.right && park.left, `${road.name}`).toBe(false);
        }
        expect(lane.strip, `${line.id} ${road.name}`).toBeGreaterThan(BUS_WIDTH + 1);
      }
    }
  });

  it('haben Haltestellen an Spuren in der richtigen Richtung', () => {
    for (const [name, stop] of Object.entries(BUS_STOPS)) {
      expect(findLane(net, stop), name).not.toBeNull();
    }
  });
});

describe('Busse im Verkehr', () => {
  // Busse sind Fahrzeuge des Verkehrs (gleiche Regeln, gleicher fester Schritt).
  const run = (seconds: number) => {
    const traffic = createTraffic(net, 'bus-test');
    const sim = createBusSim(net, K.half, 'bus-test', traffic);
    const mix = { cars: 14, bikes: 2 };
    const player = { x: 400, y: 400 };
    traffic.fill({ player, movers: [], mix, time: 0 });
    sim.fill({ time: 0, night: 0 });
    let time = 0;
    const stops = new Map<number, number>();
    let minGap = Number.POSITIVE_INFINITY;
    for (let i = 0; i < seconds / TRAFFIC_STEP; i++) {
      time += TRAFFIC_STEP;
      traffic.step(TRAFFIC_STEP, { player, movers: [], mix, time });
      sim.step({ time, night: 0 });
      for (const bus of sim.buses) {
        if (bus.dwell > 0) stops.set(bus.id, (stops.get(bus.id) ?? 0) + TRAFFIC_STEP);
        for (const v of traffic.vehicles) {
          const along = (v.x - bus.x) * bus.dx + (v.y - bus.y) * bus.dy;
          const lateral = Math.abs((v.x - bus.x) * bus.dy - (v.y - bus.y) * bus.dx);
          if (along > 0 && along < 6 && lateral < 1.2) minGap = Math.min(minGap, along);
        }
      }
    }
    return { sim, stops, minGap };
  };

  it('fahren, halten an der Haltestelle und fahren wieder los', () => {
    const { sim, stops } = run(240);
    expect(sim.buses.length).toBeGreaterThan(0);
    const longest = Math.max(0, ...stops.values());
    expect(longest).toBeGreaterThanOrEqual(9);
    expect(longest).toBeLessThanOrEqual(30);
    for (const bus of sim.buses) expect(Number.isFinite(bus.s)).toBe(true);
  });

  it('fahren nicht in andere Fahrzeuge', () => {
    const { minGap } = run(240);
    expect(minGap).toBeGreaterThan(0.3);
  });

  it('liefern Rechtecke für Stöße', () => {
    const { sim } = run(30);
    const feet = sim.footprints();
    expect(feet.length).toBeGreaterThanOrEqual(sim.buses.length);
    for (const foot of feet) expect(Math.hypot(foot.dx, foot.dy)).toBeCloseTo(1, 3);
  });
});
