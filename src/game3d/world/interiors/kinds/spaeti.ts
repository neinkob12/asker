// Der Späti: Regalgänge mit Chips und Dosen, ein Doppelregal in der Mitte, Getränkekühlschränke, gestapelte Kisten,
// Preistafel und eine Kasse hinten.

import type { RoomBuilder } from '../kit';
import type { InteriorPlan } from '../plan';
import { cashRegister, counter, crate, drinkFridge, Frame, m, tubeLight, wallShelf } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

function build(rb: RoomBuilder, plan: InteriorPlan, rng: () => number): void {
  const { width: W, depth: D } = plan;
  buildShell(rb, plan, {
    floor: { color: 0xf0f2ec, tex: 'floorConcrete' },
    wallLow: { color: 0x7a8a8a, tex: 'wallPanel' },
    lowHeight: 1.0,
    wallHigh: { color: 0xe8e6dc, tex: 'wallPlaster' },
    trim: 0x4a5a5a,
    ceiling: { color: 0xf0eee8, tex: 'ceiling' },
    frame: 0x30363a,
    sockel: { color: 0x5a6a6a },
    ambient: 0x464a4a,
    door: 0x30363a,
    privateAt: 1.2,
  });
  const kinds = ['bags', 'cans', 'boxes', 'bags', 'cans'] as const;
  // Linke Wand: Regal, vorn frei.
  const left = new Frame(rb, 'u+', 0, 1.5);
  wallShelf(left, rng, D - 1.5 - 1.8, 2.0, kinds, { depth: 0.36 });
  // Doppelregal in der Mitte (zwei Seiten Rücken an Rücken).
  const gu = Math.min(W * 0.45, 4.0);
  const gl = D - 2.6 - 1.2;
  const a = new Frame(rb, 'u-', gu, 2.6);
  wallShelf(a, rng, gl, 1.6, ['bags', 'boxes', 'cans', 'bags'], { depth: 0.24 });
  const b = new Frame(rb, 'u+', gu, 2.6);
  wallShelf(b, rng, gl, 1.6, ['cans', 'bags', 'boxes', 'bags'], { depth: 0.24 });
  // Kühlschränke rechts, Kisten davor.
  const fr = new Frame(rb, 'u-', W, 1.6);
  drinkFridge(fr, 0, 4, 2.05, 0.7);
  for (let i = 0; i < 3; i++) crate(rb, W - 1.0, i * 0.22, D - 2.0, [0x2a6a3a, 0xb03a2a, 0x2a4a8a][i], 0.1 * i);
  // Kasse hinten rechts.
  const tl = 1.6;
  const tu = Math.min(Math.max(gu + 1.2, W - 3.6), W - tl - 0.15);
  const till = new Frame(rb, 'v-', tu, D - 1.0);
  counter(till, 0, tl, 0.6, 1.05, m(0x4a5a5a), m(0x2a2a2c), m(0x4a5a5a));
  cashRegister(till, tl - 0.55, 1.05, 0.12);
  const back = new Frame(rb, 'v-', tu, D - 0.04);
  back.box(0, 0, 0, tl, 0.9, 0.3, { color: 0x6a6e72 });
  back.decal(0.1, tl - 0.1, 1.0, 1.9, 0.04, m(0xffffff, 'boxes', 0.3));
  back.block(0, 0, tl, 0.3);
  rb.wallV(D - 0.03, tu + 0.1, tu + tl - 0.1, 2.0, 2.7, m(0xffffff, 'priceSpaeti', 0.6), false, 99);
  rb.wallV(D - 0.03, 0.5, 1.2, 1.6, 2.5, m(0xffffff, 'posterC', 0.1), false, 99);
  for (const [u, v] of [
    [2.0, 2.0],
    [W / 2 + 0.5, 3.6],
    [3.0, D - 1.6],
  ] as const)
    tubeLight(rb, u, v, 1.3, 'u', 0xf4f6ff, 1.2);
  // Gestapelte Kisten vorn links.
  for (let i = 0; i < 3; i++) crate(rb, 0.45, i * 0.22, 0.6, [0x2a6a3a, 0xb03a2a, 0x2a4a8a][i], 0);
  rb.block(0.2, 0.45, 0.7, 0.75);
  rb.spot('cashier', tu + tl / 2, D - 0.45, Math.PI);
}

const people: readonly PersonSpec[] = [
  {
    role: 'cashier',
    name: 'Emre',
    look: {
      age: 28,
      feminine: false,
      skin: 2,
      hair: 'short',
      hairColor: 0,
      beard: 'stubble',
      top: 'tee',
      topColor: 2,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'neutral',
    prompt: 'Hallo sagen',
  },
];

export const spaeti: RoomKind = { build, people };
