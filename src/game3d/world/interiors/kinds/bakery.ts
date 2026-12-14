// Die Backstube: Theke mit Vitrine voller Gebäck, Brotregal, Kaffeemaschine, Preistafel und zwei kleine Tische.

import type { RoomBuilder } from '../kit';
import type { InteriorPlan } from '../plan';
import { cashRegister, chair, counter, Frame, m, roundTable, tubeLight } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

function build(rb: RoomBuilder, plan: InteriorPlan, _rng: () => number): void {
  const { width: W, depth: D } = plan;
  buildShell(rb, plan, {
    floor: { color: 0xf0d8b8, tex: 'floorTerra' },
    wallLow: { color: 0xf0e8d8, tex: 'wallTiles' },
    lowHeight: 1.3,
    wallHigh: { color: 0xf4e8cc, tex: 'wallPlaster' },
    trim: 0x8a5a2a,
    ceiling: { color: 0xf6f0e0, tex: 'ceiling' },
    frame: 0x5a3a24,
    sockel: { color: 0x8a5a2a },
    ambient: 0x504436,
    door: 0x5a3a24,
    privateAt: Math.min(W - 0.9, 2.0),
  });
  const cl = D - 2.0 - 1.0;
  const c = new Frame(rb, 'u-', W - 1.1, 2.0);
  counter(c, 0, cl, 0.7, 1.05, m(0x8a5a2a, 'wallPanel'), m(0xe8e4dc), m(0x8a5a2a, 'wallPanel'));
  c.box(0.1, 1.05, 0.05, cl - 1.1, 0.5, 0.55, { color: 0xb0c8d0 }, { color: 0xffffff, tex: 'pastry', glow: 0.55 });
  c.box(0.1, 1.55, 0.05, cl - 1.1, 0.03, 0.55, { color: 0xd8d8d4 });
  cashRegister(c, cl - 0.5, 1.05, 0.2);
  // Regal mit Brot und Kaffeemaschine hinter der Theke.
  const bw = new Frame(rb, 'u-', W, 2.0);
  bw.box(0, 0, 0, cl, 0.95, 0.45, { color: 0x7a5a3a });
  bw.decal(0.1, cl - 0.1, 1.1, 2.3, 0.03, m(0xffffff, 'breadRack', 0.3));
  bw.box(0.3, 0.95, 0.1, 0.4, 0.45, 0.3, { color: 0x2a2a2e }, { color: 0x2a2a2e });
  bw.box(0.36, 1.2, 0.2, 0.28, 0.05, 0.2, { color: 0x3a7a3a, glow: 1.0 });
  bw.block(0, 0, cl, 0.45);
  rb.wallU(W - 0.03, 2.2, Math.min(D - 0.6, 4.0), 2.2, 2.9, m(0xffffff, 'menuBakery', 0.4), false, 99);
  // Zwei kleine Tische mit Stühlen.
  roundTable(rb, 1.4, 4.0, 0.36, 0.74, 0xe8dcc0);
  chair(rb, 0.8, 4.0, Math.PI / 2, 0x6a4a30, 0xc8a060);
  chair(rb, 2.0, 4.0, -Math.PI / 2, 0x6a4a30, 0xc8a060);
  roundTable(rb, 3.2, Math.min(D - 1.4, 5.4), 0.36, 0.74, 0xe8dcc0);
  chair(rb, 2.6, Math.min(D - 1.4, 5.4), Math.PI / 2, 0x6a4a30, 0xc8a060);
  rb.wallV(D - 0.03, 1.6, 2.4, 1.6, 2.5, m(0xffffff, 'posterA', 0.1), false, 99);
  tubeLight(rb, 2.8, 2.5, 1.2, 'u', 0xfff2dc, 1.1);
  tubeLight(rb, 2.8, D - 1.5, 1.2, 'u', 0xfff2dc, 1.0);
  rb.lamp(W - 1.6, 2.0, 3.8, 0xffd8a0, 1.0, 4.0);
  rb.spot('baker', W - 0.7, 2.0 + cl * 0.5 + 0.6, -Math.PI / 2);
}

const people: readonly PersonSpec[] = [
  {
    role: 'baker',
    name: 'Frau Wolter',
    look: {
      age: 52,
      feminine: true,
      skin: 1,
      hair: 'short',
      hairColor: 4,
      beard: 'none',
      top: 'tee',
      topColor: 6,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'happy',
    prompt: 'Hallo sagen',
  },
];

export const bakery: RoomKind = { build, people };
