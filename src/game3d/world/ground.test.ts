import type { Mesh } from 'three';
import { describe, expect, it } from 'vitest';
import { clipConvex, type Pt, polyArea } from './clip';
import { crossingMarks } from './crossings';
import { KIEZ_CHLODWIGPLATZ } from './data/chlodwigplatz';
import { AreaIndex, SegmentGrid, segmentDistance } from './geo';
import { buildGround, CURB } from './ground';
import { LAYERS } from './layers';
import { applyTrackBeds } from './trackbed';

// Der Boden wird ohne Grafik gebaut (Materialien sind nur Namen) und dann als Dreiecke geprüft: Liegen die Übergänge quer
// und von Bordstein zu Bordstein, bleibt alles Markierte auf der Fahrbahn, endet das Pflaster am Bordstein, gibt es
// Löcher oder flimmernde Flächen im Boden?

interface Tri {
  tag: string;
  /** Daten-Koordinaten (x, y) und Höhe. */
  p: [number, number, number][];
}

const data = applyTrackBeds(KIEZ_CHLODWIGPLATZ);
const blocks = new AreaIndex(data.blocks, 24);
const materials = new Proxy({}, { get: (_target, name) => ({ tag: String(name) }) });
const ground = buildGround(data, materials as never, blocks);

const triangles: Tri[] = [];
ground.group.traverse((object) => {
  const mesh = object as Mesh;
  if (!mesh.isMesh) return;
  const tag = (mesh.material as { tag?: string }).tag ?? 'water';
  const position = mesh.geometry.getAttribute('position');
  const index = mesh.geometry.index;
  if (!index) return;
  for (let i = 0; i < index.count; i += 3) {
    const p = [0, 1, 2].map((k) => {
      const v = index.getX(i + k);
      return [position.getX(v), -position.getZ(v), position.getY(v)] as [number, number, number];
    });
    triangles.push({ tag, p });
  }
});

const edges = new SegmentGrid(24);
for (const block of data.blocks) {
  for (const ring of [block.ring, ...(block.holes ?? [])]) {
    const n = ring.length / 2;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      edges.add({ ax: ring[i * 2], ay: ring[i * 2 + 1], bx: ring[j * 2], by: ring[j * 2 + 1], ref: 0 });
    }
  }
}
/** Abstand zur nächsten Kante einer Gehwegfläche. */
function edgeDistance(x: number, y: number): number {
  let best = Number.POSITIVE_INFINITY;
  edges.near(x, y, 3, (s) => {
    best = Math.min(best, segmentDistance(x, y, s.ax, s.ay, s.bx, s.by).d);
  });
  return best;
}

const flat = (t: Tri) => Math.abs(t.p[0][2] - t.p[1][2]) < 1e-6 && Math.abs(t.p[0][2] - t.p[2][2]) < 1e-6;
const asPoly = (t: Tri): Pt[] => {
  const poly: Pt[] = t.p.map((q) => [q[0], q[1]] as Pt);
  return polyArea(poly) >= 0 ? poly : poly.reverse();
};

describe('Übergänge', () => {
  it('gibt es, jeder senkrecht zur Fahrbahn und von Bordstein zu Bordstein', () => {
    expect(ground.crossings.length).toBeGreaterThanOrEqual(8);
    for (const c of ground.crossings) {
      const dx = c.b.x - c.a.x;
      const dy = c.b.y - c.a.y;
      const length = Math.hypot(dx, dy);
      // Winkel zwischen Übergang und Fahrbahnrichtung: 90° ± 5°.
      expect(Math.abs((dx * c.tx + dy * c.ty) / length)).toBeLessThan(Math.sin((5 * Math.PI) / 180));
      // Beide Enden liegen auf einer Kante der Gehwegflächen (±15 cm).
      expect(edgeDistance(c.a.x, c.a.y)).toBeLessThan(0.15);
      expect(edgeDistance(c.b.x, c.b.y)).toBeLessThan(0.15);
      // Dazwischen nur Fahrbahn.
      for (let k = 1; k < 20; k++) {
        const f = k / 20;
        expect(blocks.find(c.a.x + dx * f, c.a.y + dy * f)).toBe(-1);
      }
      expect(length).toBeGreaterThan(3);
      expect(length).toBeLessThan(c.road.width + 8.5);
    }
  });

  it('haben an beiden Enden eine Absenkung, zusammen so breit wie der Streifen', () => {
    for (const c of ground.crossings) {
      const dx = c.b.x - c.a.x;
      const dy = c.b.y - c.a.y;
      const length = Math.hypot(dx, dy);
      for (const [end, sign] of [
        [c.a, 1],
        [c.b, -1],
      ] as const) {
        // Die Lücken eines Endes: ihre Mitte liegt höchstens 2,5 m von der Stelle des Übergangs.
        const mine = c.drops.filter((d) => Math.hypot((d.x0 + d.x1) / 2 - end.x, (d.y0 + d.y1) / 2 - end.y) < 4);
        expect(mine.length).toBeGreaterThan(0);
        const sum = mine.reduce((total, d) => total + Math.hypot(d.x1 - d.x0, d.y1 - d.y0), 0);
        expect(sum).toBeGreaterThanOrEqual(c.width * 0.9);
        expect(sum).toBeLessThan(c.width * 1.8);
        for (const d of mine) {
          expect(ground.drops).toContain(d);
          // Die Rampe geht von der Kante in die Fahrbahn, in Richtung des Übergangs, nicht in den Gehweg.
          expect(d.fx * (dx / length) * sign + d.fy * (dy / length) * sign).toBeGreaterThan(0.99);
          const mx = (d.x0 + d.x1) / 2 + d.fx * 0.4;
          const my = (d.y0 + d.y1) / 2 + d.fy * 0.4;
          expect(blocks.find(mx, my)).toBe(-1);
          expect(edgeDistance(d.x0, d.y0)).toBeLessThan(0.02);
          expect(edgeDistance(d.x1, d.y1)).toBeLessThan(0.02);
        }
      }
    }
  });

  it('Markierungen liegen ganz auf der Fahrbahn, das Blindenleitfeld auf dem Gehweg', () => {
    const isBlock = (x: number, y: number) => blocks.find(x, y) >= 0;
    for (const c of ground.crossings) {
      for (const mark of crossingMarks(c, isBlock)) {
        if (mark.kind === 'tactile') continue;
        for (const [x, y] of mark.poly) {
          expect(isBlock(x, y), `${mark.kind} bei ${x.toFixed(1)}, ${y.toFixed(1)}`).toBe(false);
        }
      }
    }
    // Das Leitfeld ist an den Gehweg zugeschnitten: Jede Ecke liegt auf dem Gehweg oder an seiner Kante.
    const tactile = triangles.filter((t) => t.tag === 'tactile');
    expect(tactile.length).toBeGreaterThanOrEqual(ground.crossings.length * 2);
    for (const t of tactile) {
      for (const [x, y] of t.p) expect(blocks.find(x, y) >= 0 || edgeDistance(x, y) < 0.03).toBe(true);
    }
  });

  it('die Zebrabalken stehen längs der Fahrbahn und reichen von Bordstein zu Bordstein', () => {
    const isBlock = (x: number, y: number) => blocks.find(x, y) >= 0;
    let zebras = 0;
    for (const c of ground.crossings) {
      const marks = crossingMarks(c, isBlock).filter((m) => m.kind === 'zebra');
      if (c.signalled) {
        expect(marks.length).toBe(0);
        continue;
      }
      zebras++;
      expect(marks.length).toBeGreaterThan(2);
      const dx = c.b.x - c.a.x;
      const dy = c.b.y - c.a.y;
      const length = Math.hypot(dx, dy);
      let first = Number.POSITIVE_INFINITY;
      let last = Number.NEGATIVE_INFINITY;
      for (const m of marks) {
        // Lange Seite des Balkens: parallel zur Fahrbahn.
        const long = [m.poly[1][0] - m.poly[0][0], m.poly[1][1] - m.poly[0][1]];
        const longLength = Math.hypot(long[0], long[1]);
        expect(Math.abs(long[0] * c.ty - long[1] * c.tx) / longLength).toBeLessThan(Math.sin((5 * Math.PI) / 180));
        for (const [x, y] of m.poly) {
          const s = ((x - c.a.x) * dx + (y - c.a.y) * dy) / length;
          first = Math.min(first, s);
          last = Math.max(last, s);
        }
      }
      // Vom ersten bis zum letzten Balken fehlen an jedem Ende höchstens Rampe (0,8 m) und ein Spalt.
      expect(first).toBeLessThan(1.1);
      expect(last).toBeGreaterThan(length - 1.1);
    }
    expect(zebras).toBeGreaterThan(0);
  });
});

describe('Boden', () => {
  it('Markierungen der Fahrbahn liegen nie auf Gehwegflächen', () => {
    const marking = triangles.filter((t) => t.tag === 'marking');
    expect(marking.length).toBeGreaterThan(20);
    for (const t of marking) {
      for (const [x, y] of t.p) expect(blocks.find(x, y), `${x.toFixed(1)}, ${y.toFixed(1)}`).toBe(-1);
    }
  });

  it('das Pflaster der Fußgängerzonen liegt nur auf Gehwegflächen und endet am Bordstein', () => {
    const cobble = triangles.filter((t) => t.tag === 'cobble');
    expect(cobble.length).toBeGreaterThan(10);
    for (const t of cobble) {
      for (const [x, y] of t.p) {
        expect(blocks.find(x, y) >= 0 || edgeDistance(x, y) < 0.03, `${x.toFixed(2)}, ${y.toFixed(2)}`).toBe(true);
      }
    }
    // Dasselbe für die Randsteinreihe auf dem Pflaster.
    for (const t of triangles.filter((q) => q.tag === 'stone')) {
      for (const [x, y] of t.p) expect(blocks.find(x, y) >= 0 || edgeDistance(x, y) < 0.03).toBe(true);
    }
  });

  it('Fußgängerzonen münden mit abgesenktem Bordstein in die Fahrbahn', () => {
    const forPedestrians = ground.drops.length - ground.crossings.length * 2;
    expect(forPedestrians).toBeGreaterThanOrEqual(2);
  });

  it('jeder Punkt eines Gehwegs ist von einer Fläche in Gehweghöhe bedeckt, jeder Punkt der Fahrbahn nicht', () => {
    const slabs = triangles.filter((t) => t.tag === 'pavement' && flat(t));
    const cell = 8;
    const grid = new Map<string, Tri[]>();
    for (const t of slabs) {
      const xs = t.p.map((q) => q[0]);
      const ys = t.p.map((q) => q[1]);
      for (let cy = Math.floor(Math.min(...ys) / cell); cy <= Math.floor(Math.max(...ys) / cell); cy++) {
        for (let cx = Math.floor(Math.min(...xs) / cell); cx <= Math.floor(Math.max(...xs) / cell); cx++) {
          const key = `${cx}:${cy}`;
          grid.set(key, [...(grid.get(key) ?? []), t]);
        }
      }
    }
    const covered = (x: number, y: number) =>
      (grid.get(`${Math.floor(x / cell)}:${Math.floor(y / cell)}`) ?? []).some((t) => {
        const poly = asPoly(t);
        return poly.every((a, i) => {
          const b = poly[(i + 1) % 3];
          return (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) >= -1e-9;
        });
      });
    let wrong = 0;
    let checked = 0;
    for (let x = -219.5; x < 220; x += 1.7) {
      for (let y = -219.5; y < 220; y += 1.7) {
        // Nicht in der Nähe einer Kante prüfen (dort entscheidet die Rundung).
        if (edgeDistance(x, y) < 0.05) continue;
        checked++;
        if (covered(x, y) !== blocks.find(x, y) >= 0) wrong++;
      }
    }
    expect(checked).toBeGreaterThan(10000);
    expect(wrong).toBe(0);
  });

  it('der Bordstein läuft an allen Kanten durch, außer in den Absenkungen', () => {
    // Untere Kanten der Bordsteinwände (Höhe 0, Dreieck reicht bis CURB).
    const walls: [number, number, number, number][] = [];
    for (const t of triangles.filter((q) => q.tag === 'curb')) {
      const low = t.p.filter((q) => q[2] < 1e-6);
      const high = t.p.filter((q) => Math.abs(q[2] - CURB) < 1e-6);
      if (low.length === 2 && high.length === 1) walls.push([low[0][0], low[0][1], low[1][0], low[1][1]]);
    }
    expect(walls.length).toBeGreaterThan(100);
    let missing = 0;
    let checked = 0;
    for (const block of data.blocks) {
      for (const ring of [block.ring, ...(block.holes ?? [])]) {
        const n = ring.length / 2;
        for (let i = 0; i < n; i++) {
          const j = (i + 1) % n;
          const len = Math.hypot(ring[j * 2] - ring[i * 2], ring[j * 2 + 1] - ring[i * 2 + 1]);
          for (let s = 0.1; s < len; s += 0.4) {
            const x = ring[i * 2] + ((ring[j * 2] - ring[i * 2]) * s) / len;
            const y = ring[i * 2 + 1] + ((ring[j * 2 + 1] - ring[i * 2 + 1]) * s) / len;
            const inDrop = ground.drops.some((d) => segmentDistance(x, y, d.x0, d.y0, d.x1, d.y1).d < 0.05);
            if (inDrop) continue;
            checked++;
            if (!walls.some((w) => segmentDistance(x, y, w[0], w[1], w[2], w[3]).d < 0.03)) missing++;
          }
        }
      }
    }
    expect(checked).toBeGreaterThan(1000);
    expect(missing).toBe(0);
  });

  it('Flächen verschiedener Art liegen nirgends in gleicher Höhe und gleicher Schicht übereinander', () => {
    // Schicht (Versatz) je Material; waagerechte Dreiecke mit gleicher Höhe und Schicht dürfen nur gleiches Material
    // überlappen (sonst entscheidet der Zufall, was man sieht).
    const layerOf: Record<string, number> = {
      asphalt: LAYERS.asphalt.offset,
      pavement: LAYERS.pavement.offset,
      curb: LAYERS.curbTop.offset,
      gutter: LAYERS.gutter.offset,
      cobble: LAYERS.inlay.offset,
      tactile: LAYERS.inlay.offset,
      stone: LAYERS.inlayLine.offset,
      marking: LAYERS.marking.offset,
      groove: LAYERS.groove.offset,
      rail: LAYERS.rail.offset,
      grass: LAYERS.green.offset,
    };
    const items = triangles
      .filter((t) => flat(t) && t.tag in layerOf && t.tag !== 'asphalt')
      .map((t) => ({ t, h: t.p[0][2], layer: layerOf[t.tag], poly: asPoly(t) }));
    const cell = 6;
    const grid = new Map<string, typeof items>();
    for (const item of items) {
      const xs = item.poly.map((q) => q[0]);
      const ys = item.poly.map((q) => q[1]);
      for (let cy = Math.floor(Math.min(...ys) / cell); cy <= Math.floor(Math.max(...ys) / cell); cy++) {
        for (let cx = Math.floor(Math.min(...xs) / cell); cx <= Math.floor(Math.max(...xs) / cell); cx++) {
          const key = `${cx}:${cy}`;
          const list = grid.get(key);
          if (list) list.push(item);
          else grid.set(key, [item]);
        }
      }
    }
    const clashes = new Set<string>();
    for (const list of grid.values()) {
      for (let a = 0; a < list.length; a++) {
        for (let b = a + 1; b < list.length; b++) {
          const p = list[a];
          const q = list[b];
          if (p.t.tag === q.t.tag || p.layer !== q.layer || Math.abs(p.h - q.h) > 1e-3) continue;
          const overlap = clipConvex(p.poly, q.poly);
          if (overlap.length >= 3 && Math.abs(polyArea(overlap)) > 1e-3) {
            clashes.add(`${p.t.tag}/${q.t.tag} bei ${overlap[0][0].toFixed(1)}, ${overlap[0][1].toFixed(1)}`);
          }
        }
      }
    }
    expect([...clashes]).toEqual([]);
  });
});
