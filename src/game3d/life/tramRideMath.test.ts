import { describe, expect, it } from 'vitest';
import {
  EXIT_W,
  floorAt,
  gapAt,
  HALF_WIDTH,
  mirrorBody,
  nearestSeat,
  RIDE_RADIUS,
  resolveRide,
  rideLayout,
  sectionAt,
  toModel,
  toTrain,
  trainToWorld,
  worldToTrain,
} from './tramRideMath';
import type { SectionPose } from './tramView';
import { TRAM_TYPES, type TramKind } from './transit';

const KINDS: TramKind[] = ['nf', 'hf'];

describe('Mitfahren: Zugkoordinaten', () => {
  for (const kind of KINDS) {
    it(`rechnet Modell und Zug ineinander um (${kind})`, () => {
      const layout = rideLayout(kind);
      layout.centers.forEach((_, k) => {
        const p = toTrain(layout, k, 1.3, -0.4);
        const q = toModel(layout, k, p.t, p.w);
        expect(q.x).toBeCloseTo(1.3, 9);
        expect(q.y).toBeCloseTo(-0.4, 9);
      });
    });

    it(`hat Türen, Sitze und Sperren in jedem Wagenteil (${kind})`, () => {
      const layout = rideLayout(kind);
      expect(layout.gaps.length).toBe(8);
      expect(layout.seats.length).toBeGreaterThan(20);
      expect(layout.solids.length).toBeGreaterThan(10);
      // Die Türen liegen im Zug und auf der rechten Seite gibt es nur sie als Öffnung.
      for (const gap of layout.gaps) {
        expect(gap.t0).toBeGreaterThan(0);
        expect(gap.t1).toBeLessThan(layout.length);
      }
    });

    it(`kommt auf der Mittellinie durch den ganzen Wagen und durch die Gelenke (${kind})`, () => {
      const layout = rideLayout(kind);
      const type = TRAM_TYPES[kind];
      const carEnd = kind === 'nf' ? type.offsets[2] + type.parts[2].length : type.offsets[1] + type.parts[1].length;
      const body = { t: 3, w: 0 };
      // Vom ersten Führerstand bis ans Ende des ersten Wagens, immer nach hinten, nie festhängen.
      for (let i = 0; i < 800; i++) {
        body.t += 0.05;
        resolveRide(layout, body, false);
        if (body.t > carEnd - 4) break;
      }
      expect(body.t).toBeGreaterThan(carEnd - 5);
      expect(Math.abs(body.w)).toBeLessThan(0.05);
    });

    it(`stößt an die Wand zum Führerstand und an die Sitze (${kind})`, () => {
      const layout = rideLayout(kind);
      const body = { t: 6, w: 0 };
      for (let i = 0; i < 300; i++) {
        body.t -= 0.05;
        resolveRide(layout, body, false);
      }
      // Nach vorn geht es nicht über die Führerstandswand: weit genug hinter der Zugspitze.
      expect(body.t).toBeGreaterThan(1.9);
      expect(body.t).toBeLessThan(4);
      // Ein Sitz schiebt den Kreis hinaus.
      const seat = layout.seats[0];
      const near = { t: seat.t, w: seat.w };
      resolveRide(layout, near, false);
      const solid = layout.solids.find((s) => seat.t >= s.t0 && seat.t <= s.t1 && seat.w >= s.w0 && seat.w <= s.w1);
      expect(solid).toBeDefined();
      if (solid) {
        const inside = near.t > solid.t0 && near.t < solid.t1 && near.w > solid.w0 && near.w < solid.w1;
        expect(inside).toBe(false);
      }
    });

    it(`hält die Wand zu, solange die Türen zu sind, und lässt ihn bei offenen Türen hinaus (${kind})`, () => {
      const layout = rideLayout(kind);
      const gap = layout.gaps[1];
      const t = (gap.t0 + gap.t1) / 2;
      const closed = { t, w: -1.0 };
      for (let i = 0; i < 40; i++) {
        closed.w -= 0.05;
        resolveRide(layout, closed, false);
      }
      expect(closed.w).toBeGreaterThanOrEqual(-HALF_WIDTH);
      const open = { t, w: -1.0 };
      let result = resolveRide(layout, open, true);
      for (let i = 0; i < 40; i++) {
        open.w -= 0.05;
        result = resolveRide(layout, open, true);
      }
      expect(open.w).toBeLessThan(EXIT_W + 0.1);
      expect(result.outside).toBe(true);
      // Neben der Tür bleibt die Wand auch bei offenen Türen zu.
      const beside = { t: gap.t1 + 0.6, w: -1.0 };
      for (let i = 0; i < 20; i++) {
        beside.w -= 0.05;
        resolveRide(layout, beside, true);
      }
      expect(beside.w).toBeGreaterThanOrEqual(-HALF_WIDTH);
      expect(gapAt(layout, t)).not.toBeNull();
    });

    it(`steigt der Boden an der Tür vom Bahnsteig zum Wagenboden (${kind})`, () => {
      const layout = rideLayout(kind);
      const t = (layout.gaps[0].t0 + layout.gaps[0].t1) / 2;
      expect(floorAt(layout, { t, w: 0 }, 0)).toBeCloseTo(layout.floor, 9);
      expect(floorAt(layout, { t, w: -1.9 }, 0)).toBeCloseTo(0, 9);
      const mid = floorAt(layout, { t, w: -1.3 }, 0);
      expect(mid).toBeGreaterThan(0);
      expect(mid).toBeLessThan(layout.floor);
    });

    it(`findet einen freien Sitz in der Nähe (${kind})`, () => {
      const layout = rideLayout(kind);
      const free = layout.seats.find((s) => !s.taken);
      expect(free).toBeDefined();
      if (!free) return;
      expect(nearestSeat(layout, { t: free.t, w: free.w * 0.5 }, 1.2)?.taken).toBe(false);
      expect(nearestSeat(layout, { t: -50, w: 0 }, 1.2)).toBeNull();
    });

    it(`spiegelt beim Wenden Ort und Sitzplatz (${kind})`, () => {
      const layout = rideLayout(kind);
      const body = { t: 21.3, w: -0.4 };
      const twice = mirrorBody(layout, mirrorBody(layout, body));
      expect(twice.t).toBeCloseTo(body.t, 9);
      expect(twice.w).toBeCloseTo(body.w, 9);
      expect(sectionAt(layout, layout.length - body.t)).toBe(layout.centers.length - 1 - sectionAt(layout, body.t));
    });
  }

  it('rechnet Weltpunkte und Zugpunkte ineinander um (gerade und in der Kurve)', () => {
    const layout = rideLayout('nf');
    // Gerader Zug nach Osten, Teile aneinander; die Köpfe zeigen nach vorn.
    const sections: SectionPose[] = layout.centers.map((c) => ({
      cx: 100 - c,
      cy: 5,
      tx: 1,
      ty: 0,
      g: 0,
      visible: true,
    }));
    const p = trainToWorld(layout, sections, 20, 0.5);
    expect(p.x).toBeCloseTo(80, 6);
    expect(p.y).toBeCloseTo(5.5, 6);
    const back = worldToTrain(layout, sections, p.x, p.y);
    expect(back.t).toBeCloseTo(20, 6);
    expect(back.w).toBeCloseTo(0.5, 6);
    // Teil 1 steht schräg (Kurve): Der Punkt bleibt im Zug und kommt zurück.
    const bent = sections.map((s, k) => (k >= 1 ? { ...s, tx: Math.cos(0.3), ty: Math.sin(0.3) } : s));
    const q = trainToWorld(layout, bent, layout.centers[1] + 1, -0.6);
    const r = worldToTrain(layout, bent, q.x, q.y);
    expect(r.t).toBeCloseTo(layout.centers[1] + 1, 6);
    expect(r.w).toBeCloseTo(-0.6, 6);
  });

  it('hat einen Kreis, der in den Gang passt', () => {
    expect(RIDE_RADIUS * 2).toBeLessThan(0.7);
  });
});
