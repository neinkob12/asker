// Farben der Figuren aus dem Code (Quader und weich): Hautton, Haar, Oberteil, Hose, Schuhe. Dieselben Werte wie die
// Porträts im Handy (src/ui, LOOK_COLORS), damit eine Figur hier denselben Hautton hat wie dort.

import type { Look } from '../../core';
import type { Color } from '../textures/pixels';
import { liftDark } from './paintKit';

const hex = (value: string): Color => Number.parseInt(value.slice(1), 16);
export const SKIN = ['#efcdb0', '#e0b18f', '#c8946c', '#a5704b', '#815034', '#5a3623'].map(hex);
export const HAIR = ['#1a1514', '#35241a', '#5f3f28', '#c6a35c', '#9d4327', '#8f8f8f', '#e1ded6'].map(hex);
export const TOP = ['#22304c', '#1b1b20', '#565c66', '#4f5a3e', '#672632', '#bf9834', '#e4e0d8', '#1d575c'].map(hex);
export const PANTS = [0x2b3a57, 0x1c1c20, 0x4a4d55, 0x6b6249, 0x3d4632, 0x4a3a2c];
/** Dienstkleidung hat feste Hosen: Polizei dunkelblau, Zoll dunkelgrün. */
export const UNIFORM_PANTS = { police: 0x232a42, customs: 0x2b392f };
export const SHOES = [
  { upper: 0xe6e6e6, sole: 0xa8a8a8 },
  { upper: 0x1c1c20, sole: 0x34343a },
  { upper: 0x6a4a2c, sole: 0x1e1a16 },
];

/** Hautton und Farbe des Oberteils eines Looks (auch für die Arme in Ego-Sicht). */
export const skinColor = (look: Look): Color => SKIN[Math.min(SKIN.length - 1, Math.max(0, look.skin))];
export const topColor = (look: Look): Color => liftDark(TOP[look.topColor % TOP.length]);
