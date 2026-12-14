// Spurlage gegen die echte Fahrbahn (siehe laneAudit.ts): Parker, Bordstein, Gegenspuren, Mitte, Gleise; dazu fünf Minuten
// Verkehr mit Bussen gegen die geparkten Autos. LANE_LOG=1 gibt die Zahlen und Einzelheiten aus.

import { describe, expect, it } from 'vitest';
import { KIEZ_CHLODWIGPLATZ as K } from '../world/data/chlodwigplatz';
import { AreaIndex } from '../world/geo';
import { buildHeadlessWorld } from '../world/testing/headless';
import { createBusSim } from './busPlan';
import { bodiesOf, net, overlapDepth } from './flowHarness';
import { Polyline } from './geom';
import { type AuditReport, auditLanes, type ParkedBox, parkedBox } from './laneAudit';
import { createTraffic, TRAFFIC_STEP } from './traffic';
import { BUS_LINES } from './transit';

const world = buildHeadlessWorld(K);
const parked: ParkedBox[] = world.props.parked
  .near(0, 0, 1e4)
  .map((c) => ({ x: c.x, y: c.y, heading: c.heading, hx: c.hx, hz: c.hz }));
const rails = K.roads.filter((r) => r.class === 'rail').map((r) => new Polyline(r.line));

const summary = (r: AuditReport) =>
  `parker: Mitte ${r.centerInParker} | Auto ${r.bodyHitsParker.car} Van ${r.bodyHitsParker.van} Rad ${r.bodyHitsParker.bike} Roller ${r.bodyHitsParker.escooter}` +
  ` | Bordstein (Spuren/Bögen): Auto ${r.bodyOverCurb.car.lanes}/${r.bodyOverCurb.car.arcs} Van ${r.bodyOverCurb.van.lanes}/${r.bodyOverCurb.van.arcs} Rad ${r.bodyOverCurb.bike.lanes}/${r.bodyOverCurb.bike.arcs} Roller ${r.bodyOverCurb.escooter.lanes}/${r.bodyOverCurb.escooter.arcs}` +
  ` | Gegenspuren überlappen ${r.overlappingLanes} eng ${r.tightLanes} | nicht mittig ${r.offCenter} | im Gleis ${r.inRails}`;

describe('Spurlage', () => {
  it('Messung', () => {
    const report = auditLanes(K, net, parked, rails, {
      sideOf: (lane) => lane.bikeSide,
    });
    if (process.env.LANE_LOG)
      console.log(`${parked.length} geparkte Autos\n${summary(report)}\n${report.details.join('\n')}`);
    expect(parked.length).toBeGreaterThan(50);
    // Keine Spur liegt in einem Parker, keine Karosserie streift einen, die Gegenspuren überlappen nicht, alle Spuren
    // liegen mittig (±0,3 m) in ihrem freien Streifen, keine fährt im Gleis.
    expect(report.centerInParker).toBe(0);
    expect(report.bodyHitsParker).toEqual({ car: 0, van: 0, bike: 0, escooter: 0 });
    expect(report.overlappingLanes).toBe(0);
    expect(report.tightLanes).toBe(0);
    expect(report.offCenter).toBe(0);
    expect(report.inRails).toBe(0);
    // Bordstein: Straßenspuren ohne Treffer (Transporter dürfen an zwei Stellen am Platz streifen), Räder und Roller nie;
    // in den Kreuzungsbögen streift die Ecke eines Autos höchstens an wenigen engen Abbiegern über den Rand (Kartenrand,
    // Alteburger Platz), ein Transporter an acht.
    expect(report.bodyOverCurb.car.lanes).toBe(0);
    expect(report.bodyOverCurb.van.lanes).toBeLessThanOrEqual(2);
    expect(report.bodyOverCurb.bike).toEqual({ lanes: 0, arcs: 0 });
    expect(report.bodyOverCurb.escooter).toEqual({ lanes: 0, arcs: 0 });
    expect(report.bodyOverCurb.car.arcs).toBeLessThanOrEqual(3);
    expect(report.bodyOverCurb.van.arcs).toBeLessThanOrEqual(10);
  }, 120000);

  it('Verkehr fünf Minuten: Karosserien gegen Parker und Bordstein', () => {
    const blocks = new AreaIndex(world.data.blocks, 24);
    const boxes = parked.filter((c) => c.hx > 1.2).map((c) => parkedBox(c, 0.05));
    const traffic = createTraffic(net, 'spur');
    const buses = createBusSim(net, K.half, 'spur', traffic, BUS_LINES);
    const player = { x: 0, y: -60 };
    const movers = [{ x: player.x, y: player.y, onRoad: false }];
    const mix = { cars: 22, bikes: 8 };
    let time = 0;
    traffic.fill({ player, movers, mix, time });
    buses.fill({ time, night: 0 });
    const hits = new Map<string, number>();
    const where = new Map<string, string>();
    let samples = 0;
    const steps = Math.round(300 / TRAFFIC_STEP);
    const every = Math.round(0.25 / TRAFFIC_STEP);
    for (let i = 0; i < steps; i++) {
      time += TRAFFIC_STEP;
      traffic.step(TRAFFIC_STEP, { player, movers, mix, time });
      buses.step({ time, night: 0 });
      if (i % every !== 0) continue;
      for (const body of bodiesOf(traffic.vehicles, buses, traffic)) {
        samples++;
        for (const parkedBox of boxes) {
          if (Math.abs(parkedBox.x - body.x) > 12 || Math.abs(parkedBox.y - body.y) > 12) continue;
          if (overlapDepth(body, parkedBox) > 0.02) {
            const key = `${body.tag}/Parker`;
            hits.set(key, (hits.get(key) ?? 0) + 1);
            where.set(key, `${body.x.toFixed(0)},${body.y.toFixed(0)}`);
          }
        }
        // Ecken und Mitten der Längsseiten auf dem Gehweg?
        for (const [sx, sy] of [
          [1, 1],
          [1, -1],
          [-1, 1],
          [-1, -1],
          [0, 1],
          [0, -1],
        ]) {
          const x = body.x + body.dx * body.hl * sx + body.dy * body.hw * sy;
          const y = body.y + body.dy * body.hl * sx - body.dx * body.hw * sy;
          if (blocks.find(x, y) >= 0) {
            const key = `${body.tag}/Bordstein`;
            hits.set(key, (hits.get(key) ?? 0) + 1);
            where.set(key, `${body.x.toFixed(0)},${body.y.toFixed(0)}`);
            break;
          }
        }
      }
    }
    if (process.env.LANE_LOG)
      console.log(
        `Verkehr: ${samples} Körper-Proben; Treffer ${[...hits].map(([k, n]) => `${k}:${n} (zuletzt ${where.get(k)})`).join(' ') || '0'}`,
      );
    // Kein Fahrzeug (auch kein Bus) rollt durch ein geparktes Auto, kein Bus über den Bordstein, Autos nur ganz selten
    // (Ecken enger Abbieger), Räder und Roller nie.
    expect(samples).toBeGreaterThan(20000);
    const total = (suffix: string) => [...hits].filter(([k]) => k.endsWith(suffix)).reduce((sum, [, n]) => sum + n, 0);
    expect(total('/Parker')).toBe(0);
    expect(hits.get('bus/Bordstein') ?? 0).toBe(0);
    expect(hits.get('bike/Bordstein') ?? 0).toBe(0);
    expect(hits.get('escooter/Bordstein') ?? 0).toBe(0);
    expect(total('/Bordstein') / samples).toBeLessThan(0.002);
  }, 180000);
});
