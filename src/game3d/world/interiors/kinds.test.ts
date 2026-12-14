import { describe, expect, it } from 'vitest';
import { keyedRandom } from '../../../core';
import { bakery } from './kinds/bakery';
import { kiosk } from './kinds/kiosk';
import { laundromat } from './kinds/laundromat';
import { pub } from './kinds/pub';
import { snack } from './kinds/snack';
import { spaeti } from './kinds/spaeti';
import type { RoomKind } from './kinds/types';
import { RoomBuilder } from './kit';
import { type InteriorKind, type InteriorPlan, KIND_DEPTH, ROOM_HEIGHT } from './plan';
import { texRect } from './texLayout';

const KINDS: Record<InteriorKind, RoomKind> = { kiosk, pub, laundromat, snack, bakery, spaeti };

function plan(kind: InteriorKind, bays: number): InteriorPlan {
  const depth = KIND_DEPTH[kind][0];
  return {
    key: `test:${kind}`,
    building: 1,
    slot: 0,
    shopId: 'x',
    kind,
    ox: 0,
    oy: 0,
    tx: 1,
    ty: 0,
    nx: 0,
    ny: -1,
    width: bays * 3,
    depth,
    height: ROOM_HEIGHT,
    bays,
    fieldWidth: 3,
    doorField: 1,
    doorU: 4.5,
    doorWidth: 1.2,
    edgeA: [0, 0],
    edgeB: [20, 0],
    s0: 0,
  };
}

describe('Raumarten', () => {
  for (const [name, kind] of Object.entries(KINDS) as [InteriorKind, RoomKind][]) {
    for (const bays of [2, 3]) {
      it(`${name} (${bays} Felder) baut ein stimmiges Modell`, () => {
        const p = plan(name, bays);
        const rb = new RoomBuilder(p.width, p.depth, p.height);
        kind.build(rb, p, keyedRandom('test'));
        expect(rb.triangles()).toBeGreaterThan(200);
        // Dreiecksbudget je Raum: deutlich unter 100k.
        expect(rb.triangles()).toBeLessThan(100_000);
        // Hindernisse liegen im Raum und lassen die Tür frei.
        for (const c of rb.colliders) {
          expect(c.u0).toBeLessThan(c.u1);
          expect(c.v0).toBeLessThan(c.v1);
          expect(c.u0).toBeGreaterThanOrEqual(-0.01);
          expect(c.v0).toBeGreaterThanOrEqual(-0.01);
          expect(c.u1).toBeLessThanOrEqual(p.width + 0.01);
          expect(c.v1).toBeLessThanOrEqual(p.depth + 0.01);
          const blocksDoor = c.u0 < p.doorU + 0.5 && c.u1 > p.doorU - 0.5 && c.v0 < 1.2;
          expect(blocksDoor).toBe(false);
        }
        // Jede Person hat ihren Platz, kein Platz liegt in einem Hindernis.
        for (const person of kind.people) {
          const spot = rb.spots.find((s) => s.role === person.role);
          expect(spot, person.role).toBeDefined();
          if (!spot) continue;
          for (const c of rb.colliders) {
            const inside = spot.u > c.u0 && spot.u < c.u1 && spot.v > c.v0 && spot.v < c.v1;
            expect(inside, `${person.role} steht in einem Hindernis`).toBe(false);
          }
        }
        // Alle Lampen liegen im Raum.
        for (const lamp of rb.lamps) {
          expect(lamp.at[0]).toBeGreaterThan(0);
          expect(lamp.at[0]).toBeLessThan(p.width);
          expect(lamp.at[2]).toBeGreaterThan(0);
          expect(lamp.at[2]).toBeLessThan(p.depth);
        }
        // Alle Texturen sind bekannt.
        for (const t of ['plain', 'floorLino', 'mirror', 'menuSnack']) expect(() => texRect(t as never)).not.toThrow();
      });
    }
  }
});
