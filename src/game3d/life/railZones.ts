// Wo die Fahrspuren in den Lichtraum der Stadtbahn ragen (Auftrag „Im Verkehr fährt nichts durch etwas anderes“): Je Spur
// die Abschnitte, in denen ein Fahrzeug, das dort steht, den Zug träfe, und je Abschnitt die Stücke der Gleise, auf
// denen der Zug dort entlangkommt. Der Verkehr hält davor, solange ein Zug kommt oder dort ist (traffic.ts, `railClosed`),
// wie an einem echten Bahnübergang: Die Bahn hat Vorrang, und wer einfährt, muss ihn auch räumen können.
// Reine Rechnung auf den Spuren und den Gleisen, ohne three.js.

import type { Polyline } from './geom';
import type { LaneNet } from './lanes';

/** Eine Stelle, an der eine Spur den Lichtraum eines Gleises berührt. */
export interface RailCrossing {
  /** Index des Gleises (wie in `TramSim.tracks`) und das Stück darauf, das der Zug überfahren muss (Meter ab Gleisanfang). */
  track: number;
  t0: number;
  t1: number;
}

export interface RailZone {
  /** Bogenlänge auf der Spur, ab der die Mitte eines Fahrzeugs in den Lichtraum ragt, und bis wohin. */
  s0: number;
  s1: number;
  crossings: RailCrossing[];
}

/** Zonen je Spur (Index = Spur-ID); die meisten Spuren haben keine. */
export type RailZones = readonly (readonly RailZone[])[];

/** Abstand der Spurmitte zur Gleismitte, ab dem ein Fahrzeug den Zug streift (Halbbreite Zug 1,325 + Rand + Halbbreite Auto). */
export const ZONE_REACH = 2.55;
/** Abtastschritt entlang der Spuren (Meter). */
const STEP = 0.5;
/** Zugriff auf den Weg des Zuges: so viel mehr als der Rand der Spur zählt als Gleisstück (Meter). */
const TRACK_PAD = 4;

export function computeRailZones(net: LaneNet, tracks: readonly Polyline[]): RailZones {
  const out: RailZone[][] = net.lanes.map(() => []);
  if (tracks.length === 0) return out;
  for (const lane of net.lanes) {
    const arc = lane.road < 0;
    let open: { s0: number; s1: number; spans: [number, number][] } | null = null;
    const close = () => {
      if (!open) return;
      const crossings: RailCrossing[] = [];
      open.spans.forEach((span, track) => {
        if (span[0] <= span[1]) crossings.push({ track, t0: span[0] - TRACK_PAD, t1: span[1] + TRACK_PAD });
      });
      out[lane.id].push({ s0: open.s0, s1: open.s1, crossings });
      open = null;
    };
    for (let s = 0; s <= lane.poly.length + 1e-6; s += STEP) {
      const p = lane.poly.at(s);
      let hit = false;
      const spans: [number, number][] = tracks.map(() => [Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY]);
      tracks.forEach((line, i) => {
        const near = line.project(p.x, p.y);
        if (near.d >= ZONE_REACH) return;
        hit = true;
        spans[i] = [near.s, near.s];
      });
      if (!hit) {
        close();
        continue;
      }
      if (!open)
        open = {
          s0: Math.max(0, s - STEP),
          s1: s,
          spans: tracks.map(() => [Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY]),
        };
      open.s1 = Math.min(lane.poly.length, s + STEP);
      spans.forEach((span, i) => {
        if (span[0] > span[1]) return;
        const into = (open as NonNullable<typeof open>).spans[i];
        into[0] = Math.min(into[0], span[0]);
        into[1] = Math.max(into[1], span[1]);
      });
    }
    close();
    // Ein Kreuzungsbogen ist ein Ganzes: Wer hineinfährt, hält vorher (nicht mitten in der Kreuzung). Die Zone beginnt
    // darum am Anfang des Bogens und endet dort, wo der Lichtraum zu Ende ist.
    if (arc && out[lane.id].length > 0) {
      const all = out[lane.id];
      const merged: RailZone = { s0: 0, s1: all[all.length - 1].s1, crossings: [] };
      for (const zone of all) {
        for (const c of zone.crossings) {
          const found = merged.crossings.find((m) => m.track === c.track);
          if (found) {
            found.t0 = Math.min(found.t0, c.t0);
            found.t1 = Math.max(found.t1, c.t1);
          } else merged.crossings.push({ ...c });
        }
      }
      out[lane.id] = [merged];
    }
  }
  return out;
}
