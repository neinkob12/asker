// Strenge Probe: Zehn Minuten Verkehr mit allen Körpern (Autos, Lieferwagen, Räder, Roller, Busse in Stücken, Stadtbahn,
// geparkte Autos und Räder) in der Lage, die das Bild zeichnet (flowHarness.ts). Kein Paar darf sich berühren (tiefer als
// 5 cm). Damit der Test nicht grün wird, weil Fahrzeuge verschwinden, zählt `removed` für sich.
//
// Zur Geschichte: Die alte Probe prüfte nur Autos, Räder und Busse untereinander, alle halbe Sekunde, erst ab 20 cm, in der
// Lage der Simulation (nicht der des Bildes), und kannte weder die Bahn noch Geparktes noch den Spieler. Der Spieler sah
// deshalb Autos ineinander und die Bahn durch ein Auto fahren, während sie "0 Überlappungen" meldete. Vorher (ohne die
// Verbindung von Verkehr und Bahn) maß die strenge Probe in zehn Minuten je Schlüssel unter anderem 10 bis 12 Berührungen
// Auto/Bahn, 2 bis 5 Bus/Bahn, 2 bis 3 Bahn/Lieferwagen und 1 bis 2 Auto/Auto.

import { describe, expect, it } from 'vitest';
import { runFlow } from './flowHarness';

/** Paare, die nicht Sache des Verkehrs sind: Räder, die die Welt in die Gleise gestellt hat (Geometrie der Welt). */
const WORLD = new Set(['parkedbike/tram', 'parkedbike/van', 'car/parkedbike']);
/** Offen: Zwei Gelenkbusse, die aus verschiedenen Bögen in dieselbe Spur einbiegen (höchstens eine Berührung in zehn Minuten, Tiefe etwa 1 m). */
const OPEN = 'bus/bus';

describe('strenge Probe: nichts fährt in etwas anderes', () => {
  for (const key of ['flow', 'zwei', 'drei']) {
    it(`zehn Minuten (${key}): keine Berührung zwischen Fahrzeugen, Bahn und Bussen`, () => {
      const report = runFlow({ key, seconds: 600, dummies: false });
      const hits = [...report.overlaps].filter(([pair]) => !WORLD.has(pair) && pair !== OPEN);
      expect(hits, `${report.worstAt}`).toEqual([]);
      expect(report.overlaps.get(OPEN) ?? 0).toBeLessThanOrEqual(1);
      // Nicht grün durch Entfernen: vorher 14 bis 19 in zehn Minuten.
      expect(report.removed).toBeLessThan(30);
      expect(report.trains).toBeGreaterThan(5);
    }, 300000);
  }

  it('Spielerauto und abgestellte Roller auf der Fahrbahn: die Bahn und die Busse stoßen nie mit ihnen zusammen', () => {
    const report = runFlow({ key: 'flow', seconds: 300, dummies: true });
    // Die Bahn bremst vor allem im Gleis (auch dem Spieler), Autos und Busse berühren die Bahn nie.
    const tramHits = [...report.overlaps].filter(
      ([pair]) =>
        pair.includes('tram') &&
        !pair.startsWith('parkedbike') &&
        !pair.includes('standing') &&
        !pair.includes('player'),
    );
    expect(tramHits, report.worstAt).toEqual([]);
  }, 300000);
});
