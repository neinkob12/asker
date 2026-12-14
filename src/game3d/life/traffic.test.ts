import { describe, expect, it } from 'vitest';
import type { KiezRoad } from '../world/types';
import { approachSpeed, buildLanes, LIGHT_CYCLE, lightColor } from './lanes';
import { createTraffic, junctionConflicts, VEHICLE_SPECS } from './traffic';

// Ein Kreuz aus zwei Straßen, die sich in (0, 0) treffen, und eine Einbahnstraße nach Osten.
const roads: KiezRoad[] = [
  { class: 'residential', line: [-100, 0, 0, 0], width: 7 },
  { class: 'residential', line: [0, 0, 100, 0], width: 7 },
  { class: 'primary', line: [0, -100, 0, 0], width: 7 },
  { class: 'primary', line: [0, 0, 0, 100], width: 7 },
  { class: 'residential', line: [-100, 40, -30, 40], width: 6.5, oneway: true },
];

describe('Fahrspuren', () => {
  const net = buildLanes(roads, { half: 100, lights: { x: 0, y: 0, r: 10, count: 1, spacing: 10 } });

  it('fährt rechts: Spur nach Osten liegt südlich der Mitte, nach Westen nördlich', () => {
    const east = net.lanes.find((lane) => lane.road === 1 && lane.poly.at(0).x < lane.poly.at(lane.poly.length).x);
    const west = net.lanes.find((lane) => lane.road === 1 && lane.poly.at(0).x > lane.poly.at(lane.poly.length).x);
    expect(east?.poly.at(10).y).toBeLessThan(0);
    expect(west?.poly.at(10).y).toBeGreaterThan(0);
    // Einbahnstraße: nur eine Spur, in Richtung der Linie.
    const oneway = net.lanes.filter((lane) => lane.road === 4);
    expect(oneway).toHaveLength(1);
    expect(oneway[0].poly.at(1).dx).toBeCloseTo(1);
  });

  it('verbindet an der Kreuzung ohne zu wenden und stellt eine Ampel auf', () => {
    const incoming = net.lanes.filter((lane) => {
      const end = lane.poly.at(lane.poly.length);
      return lane.road >= 0 && lane.road < 4 && Math.hypot(end.x, end.y) < 12;
    });
    expect(incoming.length).toBe(4);
    for (const lane of incoming) {
      expect(lane.next.length).toBe(3);
      for (const id of lane.next) {
        const target = net.lanes[net.lanes[id].next[0]];
        expect(target.road).not.toBe(lane.road);
      }
    }
    expect(net.lights).toHaveLength(1);
    expect(net.lights[0].stops).toHaveLength(4);
    // Längs und quer in verschiedenen Gruppen.
    const groups = new Set(net.lights[0].stops.map((stop) => stop.group));
    expect(groups.size).toBe(2);
  });

  it('Ampel: nie beide Gruppen zugleich grün, jede Gruppe kommt dran', () => {
    let both = 0;
    const seen = { 0: false, 1: false };
    for (let t = 0; t < LIGHT_CYCLE * 2; t += 0.25) {
      const a = lightColor(t, 3, 0);
      const b = lightColor(t, 3, 1);
      if (a === 'green' && b === 'green') both++;
      if (a === 'green') seen[0] = true;
      if (b === 'green') seen[1] = true;
    }
    expect(both).toBe(0);
    expect(seen[0] && seen[1]).toBe(true);
  });

  it('bremst sanft vor einem Hindernis', () => {
    expect(approachSpeed(12, Number.POSITIVE_INFINITY)).toBe(12);
    expect(approachSpeed(12, 2)).toBe(0);
    expect(approachSpeed(12, 10)).toBeLessThan(12);
    expect(approachSpeed(12, 10)).toBeGreaterThan(0);
  });
});

describe('Verkehr', () => {
  const net = buildLanes(roads, { half: 100, lights: { x: 0, y: 0, r: 10, count: 1, spacing: 10 } });

  it('füllt den Umkreis, fährt ohne Zusammenstöße und hält vor Rot', () => {
    const sim = createTraffic(net, 'test');
    const input = { player: { x: 0, y: 20 }, movers: [], mix: { cars: 10, bikes: 3 }, time: 0 };
    sim.fill(input);
    expect(sim.vehicles.length).toBeGreaterThan(5);
    let redRunners = 0;
    const waiting = new Set<number>();
    for (let i = 0; i < 1200; i++) {
      input.time = i * 0.05;
      sim.step(0.05, input);
      // Zwei Autos in derselben Richtung liegen nie aufeinander.
      for (const a of sim.vehicles) {
        for (const b of sim.vehicles) {
          if (a === b || a.lane !== b.lane) continue;
          expect(Math.abs(a.s - b.s)).toBeGreaterThan(1.0);
        }
        // Wer bei Rot vor der Haltelinie stand und sie bei Rot überfährt, zählt als Rotsünder.
        const lane = net.lanes[a.lane];
        const front = a.s + VEHICLE_SPECS[a.kind].length / 2;
        if (lane.light && lightColor(input.time, net.lights[0].offset, lane.light.group) === 'red') {
          if (front < lane.poly.length - lane.hold - 0.5) waiting.add(a.id);
          else if (waiting.has(a.id) && front > lane.poly.length - lane.hold + 0.5) redRunners++;
        } else waiting.delete(a.id);
      }
    }
    expect(redRunners).toBe(0);
    expect(sim.vehicles.length).toBeGreaterThan(0);
  });

  it('hält vor einem Fußgänger auf der Fahrbahn', () => {
    const sim = createTraffic(net, 'fussgaenger');
    // Zwei Fußgänger stehen mitten auf der Ost-West-Straße bei x = −30 (beide Spuren).
    const movers = [
      { x: -30, y: -1.75, onRoad: true },
      { x: -30, y: 1.75, onRoad: true },
    ];
    const input = { player: { x: -40, y: 10 }, movers, mix: { cars: 12, bikes: 0 }, time: 0 };
    sim.fill(input);
    for (let i = 0; i < 600; i++) {
      sim.step(0.05, { ...input, movers, time: i * 0.05 });
      for (const v of sim.vehicles) {
        if (Math.abs(v.y) < 3 && Math.abs(v.x + 30) < 1.5) throw new Error(`Fahrzeug ${v.id} fährt den Fußgänger um`);
      }
    }
  });

  it('ist gleich bei gleichem Schlüssel', () => {
    const run = () => {
      const sim = createTraffic(net, 'gleich');
      const input = { player: { x: 0, y: 0 }, movers: [], mix: { cars: 8, bikes: 2 }, time: 0 };
      sim.fill(input);
      for (let i = 0; i < 200; i++) sim.step(0.05, { ...input, time: i * 0.05 });
      return sim.vehicles.map((v) => [v.kind, v.lane, Math.round(v.s * 100)]);
    };
    expect(run()).toEqual(run());
  });

  it('Kreuzung ohne Ampel: Bögen mit gleichem Ziel oder kreuzend schließen sich aus, niemand überlappt', () => {
    const plain = buildLanes(roads, { half: 100 });
    const conflicts = junctionConflicts(plain);
    const junctions = plain.lanes.filter((lane) => lane.road < 0);
    for (const a of junctions) {
      for (const b of junctions) {
        if (a !== b && a.next[0] === b.next[0]) expect(conflicts[a.id]).toContain(b.id);
      }
    }
    const sim = createTraffic(plain, 'kreuzung');
    const input = { player: { x: 0, y: 0 }, movers: [], mix: { cars: 16, bikes: 0 }, time: 0 };
    sim.fill(input);
    for (let i = 0; i < 2400; i++) {
      sim.step(0.05, { ...input, time: i * 0.05 });
      for (const a of sim.vehicles) {
        for (const b of sim.vehicles) {
          if (a.id < b.id) expect(Math.hypot(a.x - b.x, a.y - b.y)).toBeGreaterThan(1.0);
        }
      }
    }
    expect(sim.vehicles.some((v) => v.speed > 2)).toBe(true);
  });
});
