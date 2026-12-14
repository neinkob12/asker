import { describe, expect, it } from 'vitest';
import { isOpenAt } from './hours';
import {
  INNER,
  INTERIOR_KIND,
  type InteriorRequest,
  inRoom,
  KIND_DEPTH,
  planInterior,
  roomToWorld,
  worldToRoom,
} from './plan';

/** Ein rechteckiges Haus, Fassade unten (Außennormale nach −y), Ring gegen den Uhrzeigersinn. */
function request(shopId: string, houseDepth: number, bays = 3): InteriorRequest {
  const x0 = 0;
  const x1 = 20;
  const y0 = 0;
  const y1 = houseDepth;
  return {
    building: 1,
    slot: 0,
    shopId,
    bays,
    fieldWidth: 3,
    doorField: 1,
    edge: { ax: x0, ay: y0, tx: 1, ty: 0, nx: 0, ny: -1, len: 20 },
    s0: 4,
    ring: [x0, y0, x1, y0, x1, y1, x0, y1],
    inside: (x, y) => x > x0 && x < x1 && y > y0 && y < y1,
  };
}

describe('Innenraum-Plan', () => {
  it('legt den Raum hinter die Front, Tür auf der Front', () => {
    const plan = planInterior(request('kneipe', 20));
    expect(plan).not.toBeNull();
    if (!plan) return;
    expect(plan.kind).toBe('pub');
    const [min, max] = KIND_DEPTH.pub;
    expect(plan.depth).toBeGreaterThanOrEqual(min);
    expect(plan.depth).toBeLessThanOrEqual(max);
    // Alle Ecken liegen im Haus.
    for (const [u, v] of [
      [0, INNER],
      [plan.width, INNER],
      [0, plan.depth],
      [plan.width, plan.depth],
    ]) {
      const [x, y] = roomToWorld(plan, u, v);
      expect(x).toBeGreaterThan(0);
      expect(x).toBeLessThan(20);
      expect(y).toBeGreaterThan(0);
      expect(y).toBeLessThan(20);
    }
    // Die Tür liegt innerhalb der Breite, auf der Fassadenlinie.
    expect(plan.doorU).toBeGreaterThan(0.6);
    expect(plan.doorU).toBeLessThan(plan.width - 0.6);
    const [dx, dy] = roomToWorld(plan, plan.doorU, 0);
    expect(dy).toBeCloseTo(0, 6);
    expect(dx).toBeGreaterThan(4);
  });

  it('gibt null, wenn das Haus zu flach ist oder der Laden keinen Raum hat', () => {
    expect(planInterior(request('kneipe', 4))).toBeNull();
    expect(planInterior(request('friseur', 20))).toBeNull();
  });

  it('rechnet Raum und Welt verlustfrei um', () => {
    const plan = planInterior(request('kiosk', 20, 2) ?? request('buedchen', 20, 2));
    const p = plan ?? planInterior(request('buedchen', 20, 2));
    expect(p).not.toBeNull();
    if (!p) return;
    const [x, y] = roomToWorld(p, 1.7, 2.3);
    const [u, v] = worldToRoom(p, x, y);
    expect(u).toBeCloseTo(1.7, 9);
    expect(v).toBeCloseTo(2.3, 9);
    expect(inRoom(p, x, y)).toBe(true);
    expect(inRoom(p, x, -5)).toBe(false);
  });

  it('kennt zu jeder Art mindestens einen Laden', () => {
    const kinds = new Set(Object.values(INTERIOR_KIND));
    expect([...kinds].sort()).toEqual(['bakery', 'kiosk', 'laundromat', 'pub', 'snack', 'spaeti']);
  });
});

describe('Öffnungszeiten', () => {
  it('Kneipe und Kiosk haben nachts offen, der Waschsalon nicht', () => {
    expect(isOpenAt('pub', 23.5)).toBe(true);
    expect(isOpenAt('pub', 10)).toBe(false);
    expect(isOpenAt('kiosk', 1)).toBe(true);
    expect(isOpenAt('laundromat', 23.8)).toBe(false);
    expect(isOpenAt('laundromat', 13)).toBe(true);
    expect(isOpenAt('bakery', 21)).toBe(false);
  });
});
