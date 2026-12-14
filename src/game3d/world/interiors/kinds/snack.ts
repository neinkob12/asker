// Der Imbiss: Theke mit Glasvitrine und Kasse, ein drehender Spieß mit Heizstrahler, Getränkekühlschrank, Menütafel
// mit erfundenen Preisen, Stehtische, warmes Licht.

import type { RoomBuilder } from '../kit';
import type { InteriorPlan } from '../plan';
import { cashRegister, counter, drinkFridge, Frame, m, roundTable, tubeLight } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

function build(rb: RoomBuilder, plan: InteriorPlan, _rng: () => number): void {
  const { width: W, depth: D } = plan;
  buildShell(rb, plan, {
    floor: { color: 0xd8a890, tex: 'floorTerra' },
    wallLow: { color: 0xe8e4d8, tex: 'wallTiles' },
    lowHeight: 1.4,
    wallHigh: { color: 0xe8d0a0, tex: 'wallPlaster' },
    trim: 0x8a2a1a,
    ceiling: { color: 0xf0ece0, tex: 'ceiling' },
    frame: 0x3a3a3c,
    sockel: { color: 0x8a2a1a },
    ambient: 0x4a3a2c,
    door: 0x3a3a3c,
    privateAt: Math.min(W - 0.9, 2.2),
  });
  const cl = D - 2.0 - 1.0;
  // Theke an der rechten Wand: Vitrine mit Gebäck und Salat, Kasse.
  const c = new Frame(rb, 'u-', W - 1.1, 2.0);
  counter(c, 0, cl, 0.7, 1.05, m(0xb8402a), m(0xd8d8d4), m(0x8a2a1a));
  c.box(
    0.1,
    1.05,
    0.05,
    cl * 0.6,
    0.45,
    0.55,
    { color: 0xb0c8d0, glow: 0.2 },
    { color: 0xffffff, tex: 'pastry', glow: 0.5 },
  );
  c.box(0.1, 1.5, 0.05, cl * 0.6, 0.03, 0.55, { color: 0xd8d8d4 });
  cashRegister(c, cl - 0.5, 1.05, 0.2);
  // Spieß hinter der Theke: dreht sich, daneben der Heizstrahler.
  const sv = 2.0 + cl * 0.5;
  const g = rb.beginGroup();
  rb.cyl(W - 0.6, sv, 0.95, 0.9, 0.2, { color: 0xb06a40 }, { segs: 10, r1: 0.14, alt: 0x8a4a2a });
  rb.endGroup(g, 'spin1.2', [W - 0.6, 0.95, sv], 'h');
  rb.cyl(W - 0.6, sv, 0.9, 1.05, 0.015, { color: 0xb4bac0 }, { segs: 4 });
  rb.boxC(W - 0.4, sv, 0.95, 0.08, 0.9, 0.5, { color: 0xff7a20, glow: 1.6 }, { skip: [] });
  rb.lamp(W - 0.8, 1.4, sv, 0xff8a40, 0.9, 3.0);
  const bw = new Frame(rb, 'u-', W, 2.0);
  bw.box(0, 0, 0, cl, 0.9, 0.5, { color: 0x6a6e72 });
  bw.block(0, 0, cl, 0.5);
  rb.wallU(W - 0.03, 2.2, Math.min(D - 0.6, 4.4), 1.6, 2.85, m(0xffffff, 'menuSnack', 0.4), false, 99);
  // Kühlschrank für Getränke an der Rückwand links.
  const fr = new Frame(rb, 'v-', 0.4, D - 0.04);
  drinkFridge(fr, 0, 3, 1.9, 0.66);
  // Stehtische.
  roundTable(rb, 2.4, 3.6, 0.36, 1.05, 0xd8d0c0);
  roundTable(rb, 3.8, 5.0, 0.36, 1.05, 0xd8d0c0);
  rb.wallV(D - 0.03, 2.6, 3.4, 1.6, 2.5, m(0xffffff, 'posterC', 0.1), false, 99);
  tubeLight(rb, 3.0, 2.5, 1.2, 'u', 0xfff0d8, 1.1);
  tubeLight(rb, 3.0, D - 1.5, 1.2, 'u', 0xfff0d8, 1.0);
  rb.lamp(W - 1.6, 1.8, 3.6, 0xffc080, 0.9, 4.0);
  rb.spot('cook', W - 0.8, sv + 0.9, -Math.PI / 2);
}

const people: readonly PersonSpec[] = [
  {
    role: 'cook',
    name: 'Ali',
    look: {
      age: 39,
      feminine: false,
      skin: 2,
      hair: 'short',
      hairColor: 0,
      beard: 'full',
      top: 'tee',
      topColor: 0,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'happy',
    prompt: 'Hallo sagen',
  },
];

export const snack: RoomKind = { build, people };
