import { beforeAll, describe, expect, it } from 'vitest';
import { keyedRandom } from '../../core';
import { LAB_SHOPS } from '../lab/views';
import { type Pt, polyArea } from './clip';
import { KIEZ_CHLODWIGPLATZ } from './data/chlodwigplatz';
import { AreaIndex, lineLength, pointAlong, ringArea } from './geo';
import { LAYERS } from './layers';
import { buildHeadlessWorld, type HeadlessWorld } from './testing/headless';
import { applyTrackBeds, BED_HALF, bedOutline, GREEN_MARGIN, railLines, subtractPolygon } from './trackbed';

const rect = (x0: number, y0: number, x1: number, y1: number): Pt[] => [
  [x0, y0],
  [x1, y0],
  [x1, y1],
  [x0, y1],
];
const flat = (poly: readonly Pt[]): number[] => poly.flatMap((p) => [p[0], p[1]]);
const total = (rings: readonly (readonly number[])[]): number => rings.reduce((sum, ring) => sum + ringArea(ring), 0);

describe('Flächen zuschneiden (subtractPolygon)', () => {
  it('ein Streifen quer durch ein Quadrat teilt es in zwei Ringe, die Fläche stimmt', () => {
    const out = subtractPolygon([flat(rect(0, 0, 10, 10))], rect(4, -1, 6, 11));
    expect(out).not.toBeNull();
    expect(out?.length).toBe(2);
    expect(total(out ?? [])).toBeCloseTo(80, 6);
    for (const ring of out ?? []) expect(ringArea(ring)).toBeGreaterThan(0);
  });

  it('ein Streifen, der von außen nur hineinragt, kerbt die Fläche ein', () => {
    const out = subtractPolygon([flat(rect(0, 0, 10, 10))], rect(4, -1, 6, 5));
    expect(out?.length).toBe(1);
    expect(total(out ?? [])).toBeCloseTo(90, 6);
  });

  it('ein Vieleck mitten in der Fläche wird ein Loch (Uhrzeigersinn)', () => {
    const out = subtractPolygon([flat(rect(0, 0, 10, 10))], rect(4, 4, 6, 6));
    expect(out?.length).toBe(2);
    expect(total(out ?? [])).toBeCloseTo(96, 6);
    expect(out?.some((ring) => ringArea(ring) < 0)).toBe(true);
  });

  it('ohne Berührung bleibt alles, wie es ist; liegt die Fläche ganz im Streifen, bleibt nichts', () => {
    const square = flat(rect(0, 0, 10, 10));
    expect(subtractPolygon([square], rect(20, 20, 22, 22))?.map((r) => ringArea(r))).toEqual([100]);
    expect(subtractPolygon([square], rect(-5, -5, 15, 15))).toEqual([]);
  });

  it('der Streifen um eine Linie hat die doppelte halbe Breite als Fläche', () => {
    const outline = bedOutline([0, 0, 20, 0], BED_HALF);
    expect(polyArea(outline)).toBeCloseTo(20 * 2 * BED_HALF, 6);
  });
});

describe('Gleiskörper am Chlodwigplatz', () => {
  let world: HeadlessWorld;
  const lines = railLines(KIEZ_CHLODWIGPLATZ);

  beforeAll(() => {
    world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS);
  }, 120000);

  /** Punkte im Lichtraum jeder Gleislinie: längs alle 0,5 m, quer an fünf Stellen (Achse, Schienen, Rand). */
  function* bedPoints(): Generator<{ x: number; y: number; line: number; lateral: number; s: number }> {
    for (let i = 0; i < lines.length; i++) {
      const length = lineLength(lines[i]);
      for (let s = 0.3; s <= length - 0.3; s += 0.5) {
        const p = pointAlong(lines[i], s);
        for (const lateral of [-1.4, -0.72, 0, 0.72, 1.4]) {
          yield { x: p.x - p.dy * lateral, y: p.y + p.dx * lateral, line: i, lateral, s };
        }
      }
    }
  }

  it('die Schienenoberkante liegt höchstens zwei Zentimeter über dem Belag', () => {
    expect(LAYERS.rail.h).toBeLessThanOrEqual(0.02);
    expect(LAYERS.rail.h - LAYERS.trackFloor.h).toBeLessThanOrEqual(0.02);
    expect(LAYERS.trackFloor.h).toBeLessThan(LAYERS.groove.h);
  });

  it('der Boden im Lichtraum ist eben auf Fahrbahnhöhe (Abweichung unter 2 cm), ohne Stufe zwischen Nachbarpunkten', () => {
    let count = 0;
    let worst = 0;
    const last = new Map<string, number>();
    for (const q of bedPoints()) {
      const h = world.groundAt(q.x, q.y);
      worst = Math.max(worst, Math.abs(h));
      expect(Math.abs(h), `Linie ${q.line} s=${q.s} quer ${q.lateral}`).toBeLessThan(0.02);
      const key = `${q.line}:${q.lateral}`;
      const before = last.get(key);
      if (before !== undefined) expect(Math.abs(h - before), `Stufe bei Linie ${q.line} s=${q.s}`).toBeLessThan(0.02);
      last.set(key, h);
      count++;
    }
    expect(count).toBeGreaterThan(2000);
    expect(worst).toBeLessThan(0.02);
  });

  it('im Lichtraum liegt kein Bordstein, Gehweg, Rasen, Beet oder Rand', () => {
    const greens = new AreaIndex(world.data.green, 8);
    for (const q of bedPoints()) {
      expect(world.ground.onPavement(q.x, q.y), `Gehweg bei Linie ${q.line} s=${q.s}`).toBe(false);
      expect(greens.find(q.x, q.y), `Rasen bei Linie ${q.line} s=${q.s}`).toBe(-1);
      expect(world.ground.kindsAt(q.x, q.y), `Erhöhung bei Linie ${q.line} s=${q.s}`).toEqual([]);
    }
  });

  it('zwischen den Gleisen eines Doppelgleises bleibt kein Steg stehen', () => {
    const greens = new AreaIndex(world.data.green, 8);
    let between = 0;
    for (let s = 0.3; s <= lineLength(lines[0]) - 0.3; s += 0.5) {
      const p = pointAlong(lines[0], s);
      for (const other of [lines[2]]) {
        let best: { x: number; y: number; d: number } | null = null;
        for (let t = 0; t <= lineLength(other); t += 0.5) {
          const q = pointAlong(other, t);
          const d = Math.hypot(q.x - p.x, q.y - p.y);
          if (!best || d < best.d) best = { x: q.x, y: q.y, d };
        }
        if (!best || best.d < 2 || best.d > 3.6) continue;
        between++;
        for (const f of [0.25, 0.5, 0.75]) {
          const x = p.x + (best.x - p.x) * f;
          const y = p.y + (best.y - p.y) * f;
          expect(world.ground.onPavement(x, y), `Steg bei s=${s}`).toBe(false);
          expect(greens.find(x, y)).toBe(-1);
        }
      }
    }
    expect(between).toBeGreaterThan(100);
  });

  it('der Zuschnitt verändert nur den Streifen: weit weg bleibt jeder Punkt, wo er war', () => {
    const source = KIEZ_CHLODWIGPLATZ;
    const cut = applyTrackBeds(source);
    const blocksBefore = new AreaIndex(source.blocks, 24);
    const blocksAfter = new AreaIndex(cut.blocks, 24);
    const greenBefore = new AreaIndex(source.green, 24);
    const greenAfter = new AreaIndex(cut.green, 24);
    const near = (x: number, y: number): number => {
      let best = Number.POSITIVE_INFINITY;
      for (const line of lines) {
        const n = line.length / 2;
        for (let i = 0; i + 1 < n; i++) {
          const ax = line[i * 2];
          const ay = line[i * 2 + 1];
          const dx = line[i * 2 + 2] - ax;
          const dy = line[i * 2 + 3] - ay;
          const len2 = dx * dx + dy * dy;
          const t = len2 < 1e-9 ? 0 : Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len2));
          best = Math.min(best, Math.hypot(ax + dx * t - x, ay + dy * t - y));
        }
      }
      return best;
    };
    const rng = keyedRandom('trackbed:consistency');
    // Weiter als Streifen, Rasenrand, Greifweite und Zugabe: nichts darf sich ändern.
    const FAR = BED_HALF + GREEN_MARGIN + 1 + 0.4 + 1;
    let far = 0;
    let inside = 0;
    for (let k = 0; k < 40000; k++) {
      const x = (rng() * 2 - 1) * 200;
      const y = (rng() * 2 - 1) * 200;
      const d = near(x, y);
      if (d > FAR) {
        far++;
        expect(blocksAfter.find(x, y) >= 0, `Gehweg bei ${x.toFixed(1)}, ${y.toFixed(1)}`).toBe(
          blocksBefore.find(x, y) >= 0,
        );
        expect(greenAfter.find(x, y) >= 0, `Rasen bei ${x.toFixed(1)}, ${y.toFixed(1)}`).toBe(
          greenBefore.find(x, y) >= 0,
        );
      } else if (d < BED_HALF) {
        inside++;
        expect(blocksAfter.find(x, y)).toBe(-1);
        expect(greenAfter.find(x, y)).toBe(-1);
      }
    }
    expect(far).toBeGreaterThan(10000);
    expect(inside).toBeGreaterThan(300);
  });
});
