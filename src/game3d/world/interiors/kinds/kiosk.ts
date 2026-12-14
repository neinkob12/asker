// Das Büdchen: Theke quer im Raum mit Kasse, Süßigkeitengläsern und Tippscheinen, dahinter die Wand mit neutralen
// Schachteln, Regale mit Chips und Dosen an der Seite, Kühlschränke mit Getränken, ein Zeitschriftenständer, Kisten.

import type { RoomBuilder } from '../kit';
import { INNER, type InteriorPlan } from '../plan';
import { bottle, can, cashRegister, counter, crate, drinkFridge, Frame, m, tubeLight, wallShelf } from '../props';
import { buildShell } from '../shell';
import type { PersonSpec, RoomKind } from './types';

function build(rb: RoomBuilder, plan: InteriorPlan, rng: () => number): void {
  const { width: W, depth: D } = plan;
  buildShell(rb, plan, {
    floor: { color: 0xe0e2de, tex: 'floorLino' },
    wallLow: { color: 0xb89a6a, tex: 'wallPanel' },
    lowHeight: 1.1,
    wallHigh: { color: 0xeee2c4, tex: 'wallPlaster' },
    trim: 0x6a4a2a,
    ceiling: { color: 0xf0eee8, tex: 'ceiling' },
    frame: 0x40454a,
    sockel: { color: 0x8a6a40 },
    ambient: 0x4a4034,
    door: 0x40454a,
    privateAt: W - 0.9,
  });
  const keeperV = D - 0.95;

  // Linke Wand: Regal mit Chips, Süßem und Dosen (Vorderseite nach +u), vorn ein Stück frei.
  const left = new Frame(rb, 'u+', 0, 1.3);
  const shelfLen = D - 1.3 - 1.9;
  wallShelf(left, rng, shelfLen, 2.0, ['bags', 'bags', 'boxes', 'cans', 'bags'], { depth: 0.36 });

  // Rechte Wand: drei Kühlschränke mit Getränken (Vorderseite nach −u).
  const right = new Frame(rb, 'u-', W, 1.9);
  drinkFridge(right, 0, 3, 2.0, 0.68);
  // Kisten neben den Kühlschränken.
  for (let i = 0; i < 3; i++) crate(rb, W - 0.4, i * 0.22, 1.2, [0x2a6a3a, 0xb03a2a, 0x2a4a8a][i], 0.05 * i);

  // Theke quer, Vorderseite zur Tür (nach −v), vom linken Regal bis kurz vor die rechte Wand.
  const cu0 = 0.7;
  const cLen = W - 1.3 - cu0;
  const cf = new Frame(rb, 'v-', cu0, D - 1.45);
  counter(cf, 0, cLen, 0.68, 1.08, m(0x7a5a3a, 'wallPanel'), m(0x3a3430), m(0x7a5a3a, 'wallPanel'));
  // Auf der Theke: Kasse rechts, Gläser mit Süßem, Tippscheinständer links.
  const top = 1.08;
  cashRegister(cf, cLen - 0.55, top, 0.15);
  for (let i = 0; i < 4; i++) {
    const a = 0.7 + i * 0.36;
    cf.cyl(a, 0.34, top, 0.22, 0.12, { color: 0xffffff, tex: 'candy' }, { segs: 8 });
    cf.cyl(a, 0.34, top + 0.22, 0.03, 0.125, { color: 0xc8ccd0 }, { segs: 8 });
  }
  cf.box(0.1, top, 0.2, 0.5, 0.62, 0.12, { color: 0x20284a }, { color: 0xffffff, tex: 'lotto', glow: 0.5 });
  // Zeitschriftenständer unter dem linken Fenster und eine Auslage.
  const rack = new Frame(rb, 'v+', 0.5, INNER + 0.05);
  rack.box(0, 0, 0, 1.7, 1.3, 0.1, { color: 0x5a5e62 });
  rack.decal(0.05, 1.65, 0.25, 1.25, 0.102, m(0xffffff, 'magazines', 0.25));
  rack.block(0, 0, 1.7, 0.2);
  // Stand mit Tüten mitten im Raum.
  const stand = new Frame(rb, 'v+', 1.7, 2.0);
  stand.box(0, 0, 0, 0.6, 1.2, 0.5, { color: 0x6a6e72 }, { color: 0xffffff, tex: 'bagStripes' });
  rb.boxC(1.7 + 0.3, 2.0 + 0.25, 0, 0.6, 1.2, 0.5, { color: 0x6a6e72, tex: 'bagStripes' }, { skip: ['bottom', 'v1'] });
  stand.block(0, 0, 0.6, 0.5);

  // Rückwand hinter der Theke: Schachteln ohne Zeichen, Kaffeemaschine, Preisschild, Uhr.
  const back = new Frame(rb, 'v-', cu0, D - 0.04);
  back.box(0, 0.0, 0, cLen, 0.9, 0.4, { color: 0x9a8a6a });
  back.box(0, 0.9, 0.05, cLen, 0.04, 0.4, { color: 0x4a3a28 });
  back.decal(0.2, cLen - 0.2, 1.2, 2.1, 0.04, m(0xffffff, 'boxes', 0.35));
  back.box(0.1, 0.9, 0.05, 0.36, 0.46, 0.3, { color: 0x2a2a2e }, { color: 0x2a2a2e });
  back.box(0.14, 1.3, 0.1, 0.28, 0.06, 0.22, { color: 0xb02a22, glow: 1.2 });
  back.block(0, 0, cLen, 0.4);
  rb.wallV(D - 0.03, W - 1.5, W - 0.5, 1.5, 2.0, m(0xffffff, 'priceSpaeti', 0.6), false, 99);
  rb.wallV(D - 0.03, cu0 + cLen / 2 - 0.2, cu0 + cLen / 2 + 0.2, 2.3, 2.7, m(0xffffff, 'clock'), false, 99);
  // Flaschen und Dosen auf dem Brett der Rückwand.
  for (let i = 0; i < 6; i++) bottle(rb, cu0 + 1.2 + i * 0.1, 0.94, D - 0.25, [0x7a3a20, 0x2a6a3a, 0xd8d0b0][i % 3]);
  for (let i = 0; i < 4; i++) can(rb, cu0 + 2.2 + i * 0.09, 0.94, D - 0.25, [0xd02a2a, 0x2a6ad0][i % 2]);

  // Schild „geöffnet“ im Fenster, nach außen gerichtet, flackert leicht.
  const blink = rb.beginGroup();
  rb.wallV(INNER + 0.1, 0.55, 1.45, 1.95, 2.4, m(0xffffff, 'signOpen', 1.8), false, 99);
  rb.endBlink(blink, 'sign');
  rb.wallV(INNER + 0.012, 3.4, 3.9, 1.35, 1.85, m(0xffffff, 'sticker', 0), true, 99);

  // Licht: zwei Röhren, dazu wärmeres Licht über der Theke.
  tubeLight(rb, 2.1, 2.2, 1.2, 'u', 0xfff2dc, 1.1);
  tubeLight(rb, 4.4, 2.2, 1.2, 'u', 0xfff2dc, 1.1);
  tubeLight(rb, W / 2, keeperV - 0.2, 1.3, 'u', 0xffe6bc, 1.2, 4.5);
  rb.spot('keeper', cu0 + cLen / 2 + 0.4, keeperV, Math.PI);
}

const people: readonly PersonSpec[] = [
  {
    role: 'keeper',
    name: 'Hasan',
    look: {
      age: 46,
      feminine: false,
      skin: 2,
      hair: 'short',
      hairColor: 0,
      beard: 'stubble',
      top: 'tee',
      topColor: 4,
      glasses: 'none',
      hat: 'none',
    },
    mood: 'happy',
    prompt: 'Hallo sagen',
  },
];

export const kiosk: RoomKind = { build, people };
