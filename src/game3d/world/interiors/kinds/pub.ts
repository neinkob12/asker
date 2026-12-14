// Die Kneipe: Tresen mit Zapfhahn an der rechten Wand, dahinter Flaschenregal mit Spiegel, Hocker, runde Tische mit
// Stühlen, eine Bank, ein Spielautomat (blinkt, ohne Marke), eine Dartscheibe, eine Garderobe, warmes gedimmtes Licht.

import type { RoomBuilder } from '../kit';
import { INNER, type InteriorPlan } from '../plan';
import { chair, counter, Frame, m, pendant, roundTable, stockRow, stool } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

function build(rb: RoomBuilder, plan: InteriorPlan, rng: () => number): void {
  const { width: W, depth: D } = plan;
  const px = Math.max(1.2, Math.min(W - 1.4, W * 0.5 + 0.3));
  buildShell(rb, plan, {
    floor: { color: 0xf0d8b8, tex: 'floorWood' },
    wallLow: { color: 0x5a3a24, tex: 'wallPanel' },
    lowHeight: 1.2,
    wallHigh: { color: 0xc8a878, tex: 'wallPlaster' },
    trim: 0x2a1a10,
    ceiling: { color: 0xd8b890, tex: 'ceilingBeams' },
    frame: 0x3a2418,
    sockel: { color: 0x4a2e1c },
    ambient: 0x4a3626,
    door: 0x3a2418,
    privateAt: px,
  });
  const barLen = D - 2.3 - 1.0;

  // Hinter dem Tresen: Schrank, Brett mit Flaschen, Spiegel.
  const back = new Frame(rb, 'u-', W, 2.0);
  back.box(0, 0, 0, barLen, 0.95, 0.5, { color: 0x3a2418 });
  back.box(0, 0.95, 0, barLen, 0.04, 0.55, { color: 0x1e1410 }, undefined, false);
  back.decal(0.1, barLen - 0.1, 1.2, 2.5, 0.03, { color: 0xffffff, tex: 'mirror', glow: 0.35 });
  for (const h of [1.3, 1.75]) {
    back.box(0.05, h, 0, barLen - 0.1, 0.03, 0.26, { color: 0x4a2e1c });
    stockRow(
      back,
      rng,
      0.1,
      barLen - 0.1,
      0.14,
      h + 0.03,
      'bottles',
      [0x7a4a20, 0x2a6a3a, 0xd8d0a0, 0x8a2a2a, 0x3a5a8a],
    );
  }
  back.block(0, 0, barLen, 0.5);
  // Der Tresen: Platte, Fußreling, Zapfsäule mit Hähnen, Gläser.
  const bar = new Frame(rb, 'u-', W - 1.25, 2.0);
  counter(bar, 0, barLen, 0.62, 1.1, m(0x5a3a24, 'wallPanel'), m(0x3a2214), m(0x5a3a24, 'wallPanel'));
  bar.box(0.05, 0.12, 0.62, barLen - 0.1, 0.04, 0.06, { color: 0xb4bac0 });
  const mid = barLen / 2;
  bar.box(mid - 0.2, 1.1, 0.2, 0.4, 0.04, 0.22, { color: 0xb4bac0 });
  for (let i = 0; i < 3; i++) {
    bar.cyl(mid - 0.12 + i * 0.12, 0.3, 1.14, 0.3, 0.016, { color: 0xd0d4d8 }, { segs: 6 });
    bar.box(mid - 0.145 + i * 0.12, 1.4, 0.28, 0.05, 0.1, 0.03, { color: 0x2a2a2c });
  }
  for (let i = 0; i < 5; i++) {
    bar.cyl(0.4 + i * 0.3, 0.34, 1.1, 0.14, 0.04, { color: 0xe8d890, glow: 0.2 }, { segs: 8, r1: 0.05 });
  }
  rb.spot('landlord', W - 0.75, 2.0 + barLen / 2 + 0.6, -Math.PI / 2);
  // Hocker am Tresen.
  const stools = Math.max(3, Math.floor(barLen / 0.75));
  const ss = (barLen - (stools - 1) * 0.72) / 2;
  for (let i = 0; i < stools; i++) stool(rb, W - 2.2, 2.0 + ss + i * 0.72, 0.72, 0x7a2a2a);
  rb.spot('guest1', W - 2.55, 2.0 + ss + 0.72, Math.PI / 2);

  // Bank an der linken Wand mit Tisch davor, dazu zwei runde Tische.
  const bench = new Frame(rb, 'u+', 0, 2.2);
  bench.box(0, 0.0, 0, 2.2, 0.45, 0.5, { color: 0x5a2a2a });
  bench.box(0, 0.45, 0, 2.2, 0.5, 0.12, { color: 0x6a3030 });
  bench.block(0, 0, 2.2, 0.5);
  squareTable(rb, 1.05, 3.3, 0.75, 1.5);
  chair(rb, 1.75, 5.4, Math.PI / 2 + 0.3);
  const t1 = Math.min(px - 1.5, W - 4.4);
  roundTable(rb, t1, 4.6, 0.38, 0.76, 0x4a2e1c);
  chair(rb, t1 - 0.6, 4.6, Math.PI / 2);
  chair(rb, t1 + 0.6, 4.3, -Math.PI / 2);
  chair(rb, t1, 5.3, Math.PI);
  roundTable(rb, t1 + 0.4, 6.4, 0.38, 0.76, 0x4a2e1c);
  chair(rb, t1 - 0.2, 6.4, Math.PI / 2);
  chair(rb, t1 + 1.0, 6.5, -Math.PI / 2);
  rb.spot('guest2', t1 + 1.2, 5.4, -Math.PI / 2 - 0.5);

  // Spielautomat in der hinteren linken Ecke, blinkt.
  const arc = new Frame(rb, 'v-', 0.5, D - 0.04);
  arc.box(0, 0, 0, 0.8, 1.75, 0.72, { color: 0x1c2038 }, { color: 0x1c2038 });
  const bl = rb.beginGroup();
  arc.decal(0.06, 0.74, 0.5, 1.7, 0.725, { color: 0xffffff, tex: 'arcade', glow: 1.3 });
  rb.endBlink(bl, 'arcade');
  arc.block(0, 0, 0.8, 0.72);
  rb.lamp(1.0, 1.6, D - 1.0, 0x6a8aff, 0.7, 2.6);

  // Dartscheibe und Garderobe an der Rückwand, Bilder an der Wand.
  rb.wallV(D - 0.03, px + 1.5, px + 2.0, 1.55, 2.05, m(0xffffff, 'dartboard', 0.2), false, 99);
  rb.wallV(D - 0.03, 2.0, 2.7, 1.6, 2.5, m(0xffffff, 'posterA', 0.1), false, 99);
  const coat = new Frame(rb, 'u+', 0, 1.0);
  coat.box(0, 1.65, 0, 1.0, 0.04, 0.08, { color: 0x2a1a10 });
  for (let i = 0; i < 5; i++) coat.box(0.1 + i * 0.2, 1.55, 0.02, 0.04, 0.12, 0.1, { color: 0xb4bac0 });
  for (let i = 0; i < 2; i++) coat.box(0.2 + i * 0.5, 0.75, 0.04, 0.3, 0.8, 0.12, { color: [0x3a3a44, 0x5a4a3a][i] });
  const sign = rb.beginGroup();
  rb.wallV(INNER + 0.1, 0.5, 1.4, 1.9, 2.4, m(0xffffff, 'signBeer', 1.8), false, 99);
  rb.endBlink(sign, 'sign');

  // Warmes, gedimmtes Licht: Hängelampen über Tresen und Tischen.
  pendant(rb, W - 2.0, 3.0, 0.9, 0x2a1a10, 0xffb860, 1.9, 5.2);
  pendant(rb, W - 2.0, D - 2.4, 0.9, 0x2a1a10, 0xffb860, 1.9, 5.2);
  pendant(rb, t1 + 0.2, 4.8, 0.9, 0x2a1a10, 0xffb060, 2.0, 5.2);
  pendant(rb, t1 + 0.4, 6.6, 0.9, 0x2a1a10, 0xffb060, 1.7, 5.2);
  rb.lamp(1.2, 2.0, 2.5, 0xffc080, 1.3, 5.0);
}

function squareTable(rb: RoomBuilder, u: number, v: number, du: number, dv: number): void {
  rb.boxC(u, v, 0.72, du, 0.04, dv, { color: 0x4a2e1c }, { skip: [] });
  rb.boxC(u, v, 0.0, du - 0.3, 0.72, dv - 0.3, { color: 0x2a1a10 }, { skip: ['bottom', 'top'] });
  rb.block(u - du / 2, v - dv / 2, u + du / 2, v + dv / 2);
}

const people: readonly PersonSpec[] = [
  {
    role: 'landlord',
    name: 'Jupp',
    look: {
      age: 58,
      feminine: false,
      skin: 1,
      hair: 'short',
      hairColor: 3,
      beard: 'full',
      top: 'tee',
      topColor: 2,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'neutral',
    prompt: 'Hallo sagen',
  },
  {
    role: 'guest1',
    name: 'Gast am Tresen',
    look: {
      age: 42,
      feminine: false,
      skin: 1,
      hair: 'short',
      hairColor: 1,
      beard: 'stubble',
      top: 'tee',
      topColor: 5,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'happy',
    prompt: 'Zunicken',
  },
  {
    role: 'guest2',
    name: 'Gast am Tisch',
    look: {
      age: 33,
      feminine: true,
      skin: 1,
      hair: 'long',
      hairColor: 2,
      beard: 'none',
      top: 'tee',
      topColor: 1,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'sad',
    prompt: 'Zunicken',
  },
];

export const pub: RoomKind = { build, people };
