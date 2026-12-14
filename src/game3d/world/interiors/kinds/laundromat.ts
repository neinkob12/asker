// Der Waschsalon: Waschmaschinen an der linken Wand (Trommeln drehen sich), Trockner übereinander rechts, in der Mitte
// ein Falttisch mit Körben, eine Bank, der Münzautomat, die Hinweistafel, kaltes Neonlicht.

import type { RoomBuilder } from '../kit';
import { INNER, type InteriorPlan } from '../plan';
import { chair, Frame, m, squareTable, tubeLight } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

const LAUNDRY = [0xd8d0c0, 0x4a7ac0, 0xc04a4a, 0xe8c040, 0x58a070, 0xf0f0f0];

function build(rb: RoomBuilder, plan: InteriorPlan, _rng: () => number): void {
  const { width: W, depth: D } = plan;
  buildShell(rb, plan, {
    floor: { color: 0xc8ccc8, tex: 'floorCheck' },
    wallLow: { color: 0xdce4e4, tex: 'wallTiles' },
    lowHeight: 1.5,
    wallHigh: { color: 0xe4ece8, tex: 'wallPlaster' },
    trim: 0x5a7a8a,
    ceiling: { color: 0xf0f2f2, tex: 'ceiling' },
    frame: 0x4a5a64,
    sockel: { color: 0x7a8a94 },
    ambient: 0x505860,
    door: 0x4a5a64,
    privateAt: 1.0,
  });
  const v0 = 2.0;
  const n = Math.max(3, Math.floor((D - v0 - 0.7) / 0.66));
  // Waschmaschinen links, Bullauge zur Raummitte.
  const wl = new Frame(rb, 'u+', 0, v0);
  for (let i = 0; i < n; i++) {
    const a = i * 0.66;
    wl.box(a + 0.02, 0, 0, 0.62, 0.9, 0.62, { color: 0xe8eaea }, { color: 0xffffff, tex: 'washerFront' });
    const g = rb.beginGroup();
    rb.fan(
      'u',
      0.625,
      0.48,
      v0 + a + 0.33,
      0.19,
      1,
      LAUNDRY.slice(i % 3, (i % 3) + 3).concat(LAUNDRY[(i + 4) % 6]),
      0.1,
    );
    rb.endGroup(g, i % 2 === 0 ? 'spin2.2' : 'spin-1.6', [0.625, 0.48, v0 + a + 0.33], 'u');
  }
  wl.block(0, 0, n * 0.66, 0.62);
  // Trockner rechts, zwei übereinander.
  const dr = new Frame(rb, 'u-', W, v0);
  const m2 = Math.max(2, Math.floor((D - v0 - 1.4) / 0.72));
  for (let i = 0; i < m2; i++) {
    const a = i * 0.72;
    dr.box(a + 0.02, 0, 0, 0.68, 1.8, 0.7, { color: 0xdfe2e4 }, { color: 0xffffff, tex: 'dryerFront' });
    for (const [row, base] of [
      [0, 0.45],
      [1, 1.35],
    ] as const) {
      const g = rb.beginGroup();
      rb.fan(
        'u',
        W - 0.705,
        base,
        v0 + a + 0.36,
        0.2,
        -1,
        [LAUNDRY[(i + row) % 6], 0xf0f0f0, LAUNDRY[(i + row + 2) % 6], 0xe0d8c8],
        0.1,
      );
      rb.endGroup(g, row ? 'spin1.4' : 'spin-1.8', [W - 0.705, base, v0 + a + 0.36], 'u');
    }
  }
  dr.block(0, 0, m2 * 0.72, 0.7);
  // Falttisch mit Wäsche, Körbe auf dem Boden.
  const tu = W / 2 - 0.2;
  const tv = Math.min(D - 2.6, 4.2);
  squareTable(rb, tu, tv, 1.9, 0.9, 0.9, 0xd8d8d4);
  rb.boxC(tu - 0.4, tv, 0.94, 0.5, 0.06, 0.4, { color: 0xc04a4a }, { skip: ['bottom'] });
  rb.boxC(tu + 0.4, tv + 0.1, 0.94, 0.45, 0.1, 0.35, { color: 0x4a7ac0 }, { skip: ['bottom'] });
  for (const [u, v, c] of [
    [tu - 1.4, tv + 0.9, 0x4a9ac0],
    [tu + 1.3, tv - 0.9, 0xe8c040],
  ] as const) {
    rb.boxC(u, v, 0, 0.55, 0.38, 0.4, { color: c }, { skip: ['top'] });
    rb.boxC(u, v, 0.33, 0.45, 0.1, 0.32, { color: 0xf0ece4 }, { skip: ['bottom'] });
    rb.block(u - 0.28, v - 0.2, u + 0.28, v + 0.2);
  }
  // Bank an der Rückwand.
  const bench = new Frame(rb, 'v-', 2.2, D - 0.04);
  bench.box(0, 0.0, 0, 2.2, 0.45, 0.42, { color: 0x6a7a84 });
  bench.box(0, 0.45, 0.3, 2.2, 0.4, 0.1, { color: 0x6a7a84 });
  bench.block(0, 0, 2.2, 0.42);
  chair(rb, W - 3.6, D - 1.2, Math.PI, 0x4a4a4c, 0x4a7ac0);
  // Münzautomat und Hinweise.
  const coin = new Frame(rb, 'v-', W - 1.6, D - 0.04);
  coin.box(0, 0, 0, 0.55, 1.4, 0.4, { color: 0x4a5a64 }, { color: 0x4a5a64 });
  coin.decal(0.08, 0.47, 0.8, 1.3, 0.405, m(0xffffff, 'register', 1.0));
  coin.block(0, 0, 0.55, 0.4);
  rb.wallV(D - 0.03, W - 3.3, W - 2.3, 1.6, 2.2, m(0xffffff, 'washRules'), false, 99);
  rb.wallV(D - 0.03, 3.4, 4.2, 1.7, 2.5, m(0xffffff, 'posterB'), false, 99);
  rb.wallV(D - 0.03, 4.8, 5.2, 2.2, 2.6, m(0xffffff, 'clock'), false, 99);
  const sign = rb.beginGroup();
  rb.wallV(INNER + 0.1, 0.5, 1.4, 1.95, 2.4, m(0xffffff, 'signWash', 1.8), false, 99);
  rb.endBlink(sign, 'sign');
  // Kaltes Neonlicht.
  for (const [u, v] of [
    [W / 2, 1.8],
    [W / 2, 4.0],
    [W / 2, Math.min(D - 1.2, 6.2)],
  ] as const)
    tubeLight(rb, u, v, 1.3, 'u', 0xe6f2ff, 1.3, 5.5);
  rb.spot('customer', W / 2 - 0.9, tv + 0.9, 0);
}

const people: readonly PersonSpec[] = [
  {
    role: 'customer',
    name: 'Frau mit Wäsche',
    look: {
      age: 37,
      feminine: true,
      skin: 2,
      hair: 'long',
      hairColor: 1,
      beard: 'none',
      top: 'tee',
      topColor: 3,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'neutral',
    prompt: 'Hallo sagen',
  },
];

export const laundromat: RoomKind = { build, people };
