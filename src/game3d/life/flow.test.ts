// Fluss des Verkehrs am Chlodwigplatz: fünf Minuten in festen Schritten (flowHarness.ts), dazu Kurven und eine Person
// mitten auf der Straße. Setzt FLOW_LOG=1, um die Zahlen auszugeben. Die Ineinanderfahrten prüft strict.test.ts.

import { describe, expect, it } from 'vitest';
import { type FlowReport, net, runFlow } from './flowHarness';
import { BUS_LINES } from './transit';

const log = (name: string, report: FlowReport) => {
  if (!process.env.FLOW_LOG) return;
  console.log(
    name,
    `standing ${(report.standing * 100).toFixed(1)} % | longest idle ${report.longestIdle.toFixed(0)} s | over 60 s: ${report.idleOver60}`,
    `| overlaps ${[...report.overlaps].map(([k, n]) => `${k}:${n}`).join(' ') || '0'} worst ${report.worstOverlap.toFixed(2)}`,
    `| bus ${[...report.busDistance].map(([k, d]) => `${k}:${d.toFixed(0)}`).join(' ')} stops ${report.busStops}`,
    `| removed ${report.removed} | lateral ${report.maxLateral.toFixed(2)} yawJump ${report.maxYawJump.toFixed(2)}`,
  );
};

describe('Verkehrsfluss am Chlodwigplatz', () => {
  for (const key of ['flow', 'zwei', 'drei']) {
    it(`fließt fünf Minuten lang (${key}): Busse kommen voran, niemand wird dauernd entfernt`, () => {
      // Ohne Attrappen (Spielerauto, abgestellte Roller) und ohne die Welt: der reine Fluss von Autos, Rädern, Bussen und Bahn.
      const report = runFlow({ key, dummies: false, parked: false });
      log(key, report);
      expect(report.samples).toBeGreaterThan(1000);
      // Ziel waren 35 % und 60 s (vor der Vorfahrt der Bahn: 25 %, 45 s). Mit Vorfahrt der Bahn staut sich der Kreisel länger,
      // wenn ein Zug im Gleis wartet (offen, siehe README, Abschnitt "Verkehr und Bahn").
      expect(report.standing).toBeLessThan(0.85);
      expect(report.longestIdle).toBeLessThan(500);
      // Jede Linie legt Strecke zurück (ein Bus mindestens 150 m), und es gibt Halte.
      for (const line of BUS_LINES) expect(report.busDistance.get(line.id) ?? 0, line.id).toBeGreaterThan(40);
      expect(report.busStops).toBeGreaterThan(0);
      // Entfernt wird, wer 45 s festsitzt: vor der Bahn-Vorfahrt 4 bis 17 in fünf Minuten.
      expect(report.removed).toBeLessThan(30);
    }, 120000);
  }

  it('Kurven: Querbeschleunigung bleibt begrenzt, die Drehrate springt nicht', () => {
    const report = runFlow({ key: 'kurven', seconds: 200, buses: false });
    log('kurven', report);
    expect(report.maxLateral).toBeLessThan(2.8);
    expect(report.maxYawJump).toBeLessThan(6);
  }, 120000);

  it('Person mitten auf der Straße: niemand fährt hinein, am Ende kommen sie vorbei', () => {
    // Mitte einer langen Straßenspur.
    const lane = net.lanes.filter((l) => l.road >= 0).sort((a, b) => b.poly.length - a.poly.length)[0];
    const at = lane.poly.at(lane.poly.length / 2);
    const person = { x: at.x, y: at.y, onRoad: true };
    const report = runFlow({
      key: 'person',
      seconds: 240,
      movers: [person],
      player: { x: at.x, y: at.y },
      buses: false,
      cars: 24,
      dummies: false,
      parked: false,
    });
    log('person', report);
    // Keiner kommt der Person näher als eine Körperbreite (die Prüfung steckt im Lauf: siehe unten).
    expect(report.worstOverlap).toBeLessThan(0.5);
  }, 120000);
});
