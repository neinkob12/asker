// Die Kacheln des Fassaden-Atlas und die Bodentexturen, alle im Code gemalt. Maße in Metern, die Maler rechnen sie mit
// d (Pixel pro Meter) in Pixel um: Bei 16 Pixeln pro Meter ist ein Fenster 18 Pixel breit, bei 32 doppelt so fein.
//
// Vier Baustile, wie sie in der Kölner Südstadt nebeneinander stehen: Altbau (Gründerzeit, Putz mit Stuck, hohes
// Mansarddach), Fünfziger (schlichter Nachkriegsbau, breite Fenster), Klinker und Neubau (Beton, Fensterband). Jeder
// Stil hat mehrere Farben. Läden sind eigene Kacheln mit Schild; ihre Namen sind erfunden.

import { keyedRandom } from '../../core';
import type { TileDef } from './atlas';
import { type Color, mix, type PixelCanvas, shade, textWidth } from './pixels';

export type StyleId = 'altbau' | 'fifties' | 'klinker' | 'modern';

export interface StyleVariant {
  id: string;
  wall: Color;
  /** Stuck, Faschen, Gesimse. */
  trim: Color;
  frame: Color;
  door: Color;
}

export interface FacadeStyle {
  id: StyleId;
  /** Breite einer Fensterachse und Höhe eines Obergeschosses in Metern. */
  bay: number;
  floor: number;
  /** Abschluss oben: Mansarde (ein ganzes Geschoss aus Schiefer) oder ein schmaler Dachrand. */
  top: 'mansard' | 'rim';
  topHeight: number;
  variants: readonly StyleVariant[];
}

/** Höhe des Erdgeschosses und Breite seiner Felder, für alle Stile gleich (Läden passen so an jedes Haus). */
export const GROUND_HEIGHT = 3.75;
export const GROUND_BAY = 3;
/** Schildband eines Ladens (oben im Erdgeschoss) und die Scheibe darunter. */
export const SIGN_HEIGHT = 0.75;
export const SHOP_HEIGHT = GROUND_HEIGHT - SIGN_HEIGHT;

export const STYLES: Record<StyleId, FacadeStyle> = {
  altbau: {
    id: 'altbau',
    bay: 2.5,
    floor: 3.5,
    top: 'mansard',
    topHeight: 2.75,
    variants: [
      { id: 'creme', wall: 0xd6cbb0, trim: 0xefe8d6, frame: 0xf2efe6, door: 0x3d5a45 },
      { id: 'ocker', wall: 0xc6a268, trim: 0xe9dcc0, frame: 0xf2efe6, door: 0x5a3a26 },
      { id: 'rosa', wall: 0xc29a8c, trim: 0xead9d0, frame: 0xf2efe6, door: 0x2f3e52 },
      { id: 'salbei', wall: 0x98a48e, trim: 0xdfe3d6, frame: 0xf2efe6, door: 0x40342c },
      { id: 'taube', wall: 0x8d98a4, trim: 0xd9dee4, frame: 0xf2efe6, door: 0x23282e },
    ],
  },
  fifties: {
    id: 'fifties',
    bay: 3,
    floor: 2.75,
    top: 'rim',
    topHeight: 0.5,
    variants: [
      { id: 'beige', wall: 0xc9bd9d, trim: 0xb3a888, frame: 0xe6e3da, door: 0x6b4a32 },
      { id: 'gelb', wall: 0xd5c588, trim: 0xbcae76, frame: 0xe6e3da, door: 0x4d5a3c },
      { id: 'gruen', wall: 0xa6b49c, trim: 0x8f9c86, frame: 0xe6e3da, door: 0x5a3a26 },
      { id: 'grau', wall: 0xa5a59e, trim: 0x8c8c86, frame: 0xdcdcd6, door: 0x2f3e52 },
    ],
  },
  klinker: {
    id: 'klinker',
    bay: 2.75,
    floor: 3,
    top: 'rim',
    topHeight: 0.5,
    variants: [
      { id: 'rot', wall: 0x96503d, trim: 0xb9b2a4, frame: 0xecebe4, door: 0x26402f },
      { id: 'dunkel', wall: 0x6a3a2f, trim: 0xa39c8e, frame: 0xecebe4, door: 0x1f2328 },
      { id: 'gelb', wall: 0xb39660, trim: 0xcfc8b6, frame: 0xecebe4, door: 0x4a2f22 },
    ],
  },
  modern: {
    id: 'modern',
    bay: 3.5,
    floor: 3,
    top: 'rim',
    topHeight: 0.5,
    variants: [
      { id: 'beton', wall: 0x8e8e8a, trim: 0x747470, frame: 0x3a3c40, door: 0x2a2c30 },
      { id: 'hell', wall: 0xb8b8b2, trim: 0x9a9a94, frame: 0x45474b, door: 0x33363a },
    ],
  },
};

/** Zustand eines Fensters: dunkel, warm erleuchtet, Fernseher, Rollladen unten. */
export type WindowKind = 'win' | 'lit' | 'tv' | 'blind';
export type GroundKind = 'gwall' | 'gdoor' | 'gwin' | 'ggate';

export const tileId = (style: StyleId, variant: string, kind: string) => `${style}:${variant}:${kind}`;

// ------------------------------------------------------------------------------------------------ Farben

const GLASS = 0x1c2730;
const GLASS_SHINE = 0x3a4d5c;
const LIT_WARM = 0xf4c46e;
const LIT_CURTAIN = 0xd49a4c;
const LIT_TV = 0x7aa9e6;
const BLIND = 0xb4b2a8;
const SLATE = 0x3a3f46;
const STONE = 0x77736c;
const GRAFFITI: readonly Color[] = [0xe84a8a, 0x4ac3e8, 0xf2d13a, 0x7be04a, 0xf2f2f2, 0xf27a2a];
const TAGS: readonly string[] = ['SÜD', 'VEEDEL', 'ZAK', 'NYX', 'KOE', 'RHING', 'JECK'];

// ------------------------------------------------------------------------------------------------ Wände

type Painter = (c: PixelCanvas, g: PixelCanvas, d: number) => void;

function paintWall(c: PixelCanvas, style: StyleId, v: StyleVariant, d: number, key: string): void {
  const rng = keyedRandom(`wall:${key}`);
  const px = (m: number) => Math.max(1, Math.round(m * d));
  c.fill(v.wall);
  if (style === 'klinker') {
    // Klinker: Schichten von 25 cm, Steine von 50 cm, jede zweite Schicht versetzt (bewusst größer als echt).
    const course = px(0.25);
    const brick = px(0.5);
    const joint = px(0.0625);
    const mortar = shade(v.wall, 0.62);
    for (let y = 0, row = 0; y < c.h; y += course, row++) {
      const offset = row % 2 === 0 ? 0 : Math.round(brick / 2);
      for (let x = -offset; x < c.w; x += brick) {
        c.rect(x, y, brick - joint, course - joint, shade(v.wall, 0.86 + rng() * 0.24));
        c.rect(x + brick - joint, y, joint, course, mortar);
      }
      c.rect(0, y + course - joint, c.w, joint, mortar);
    }
    c.grain(rng, 0, 0, c.w, c.h, 0.05);
    return;
  }
  if (style === 'modern') {
    // Betonplatten: Fugen, Körnung, ein paar Laufspuren von oben.
    c.grain(rng, 0, 0, c.w, c.h, 0.035);
    for (let i = 0; i < 3; i++) {
      const x = Math.floor(rng() * c.w);
      c.tone(x, 0, px(0.0625), Math.round(c.h * (0.3 + rng() * 0.5)), 0.93);
    }
    c.rect(0, c.h - px(0.0625), c.w, px(0.0625), shade(v.wall, 0.78));
    c.rect(c.w - px(0.0625), 0, px(0.0625), c.h, shade(v.wall, 0.84));
    return;
  }
  // Putz: feine Körnung, ein paar blasse Flecken.
  c.grain(rng, 0, 0, c.w, c.h, 0.04);
  for (let i = 0; i < 2; i++) {
    const w = px(0.4 + rng() * 0.6);
    c.tone(Math.floor(rng() * c.w), Math.floor(rng() * c.h), w, px(0.25 + rng() * 0.4), 0.965);
  }
}

/** Glas eines Fensters mit Inhalt je nach Zustand. Schreibt auch das Leuchten. */
function paintGlass(
  c: PixelCanvas,
  g: PixelCanvas,
  x: number,
  y: number,
  w: number,
  h: number,
  kind: WindowKind,
  d: number,
  key: string,
): void {
  const rng = keyedRandom(`glass:${key}`);
  const one = Math.max(1, Math.round(d / 16));
  if (kind === 'blind') {
    // Rollladen: helle Lamellen mit Schattenfuge.
    for (let row = 0; row < h; row += 2 * one) {
      c.rect(x, y + row, w, one, BLIND);
      c.rect(x, y + row + one, w, one, shade(BLIND, 0.82));
    }
    return;
  }
  if (kind === 'win') {
    c.rect(x, y, w, h, GLASS);
    // Spiegelung des Himmels: schräger heller Streifen oben links.
    for (let i = 0; i < Math.min(w, h) * 0.6; i++) {
      c.rect(x + i, y + Math.max(0, Math.round(h * 0.35) - i), one, one, GLASS_SHINE);
      c.rect(x + i + 2 * one, y + Math.max(0, Math.round(h * 0.35) - i), one, one, GLASS_SHINE);
    }
    // Manchmal eine Gardine hinter dem Glas.
    if (rng() < 0.4) c.rect(x, y, Math.round(w * 0.3), h, mix(GLASS, 0xdad6c8, 0.35));
    return;
  }
  // Erleuchtete Fenster: Die Farbe zeigt das Fenster am Tag (dunkles Glas, Vorhänge), das Licht steckt nur im
  // Leuchten. So sieht dasselbe Fenster mittags normal aus und strahlt nachts.
  c.rect(x, y, w, h, mix(GLASS, 0x4a4438, 0.35));
  const base = kind === 'tv' ? LIT_TV : LIT_WARM;
  g.rect(x, y, w, h, shade(base, kind === 'tv' ? 0.7 : 0.85));
  if (kind === 'lit') {
    // Vorhänge an den Seiten, dazwischen das warme Zimmer.
    const curtain = Math.max(one, Math.round(w * (0.18 + rng() * 0.14)));
    c.rect(x, y, curtain, h, 0xb8ae98);
    c.rect(x + w - curtain, y, curtain, h, 0xb8ae98);
    g.rect(x, y, curtain, h, shade(LIT_CURTAIN, 0.6));
    g.rect(x + w - curtain, y, curtain, h, shade(LIT_CURTAIN, 0.6));
    // Ab und zu etwas auf der Fensterbank oder ein Schatten im Zimmer.
    if (rng() < 0.5) {
      const pw = Math.max(2 * one, Math.round(w * 0.2));
      const ph = Math.round(h * (0.2 + rng() * 0.25));
      c.rect(x + Math.round(w * 0.4), y + h - ph, pw, ph, 0x2a2622);
      g.rect(x + Math.round(w * 0.4), y + h - ph, pw, ph, 0x000000);
    }
  } else {
    // Fernseher: bläuliches Licht, unten dunkler.
    c.rect(x, y, Math.round(w * 0.3), h, mix(GLASS, 0xdad6c8, 0.35));
    g.tone(x, y + Math.round(h * 0.6), w, Math.round(h * 0.4), 0.55);
  }
}

function upperPainter(style: StyleId, v: StyleVariant, kind: WindowKind | 'wall'): Painter {
  return (c, g, d) => {
    const px = (m: number) => Math.max(1, Math.round(m * d));
    const one = px(0.0625);
    const key = `${style}:${v.id}:${kind}`;
    paintWall(c, style, v, d, key);
    if (style === 'altbau') {
      // Gesims auf Höhe der Decke: heller Streifen unten, Schatten darunter gehört zur Kachel des Geschosses tiefer.
      c.rect(0, c.h - px(0.19), c.w, px(0.19), v.trim);
      c.tone(0, c.h - one, c.w, one, 0.8);
      c.tone(0, 0, c.w, one, 0.84);
    }
    if (kind === 'wall') return;
    if (style === 'altbau') {
      const w = px(1.125);
      const h = px(2.125);
      const x = Math.round((c.w - w) / 2);
      const y = px(0.5);
      // Fasche aus Stuck mit Verdachung und Fensterbank.
      c.rect(x - 2 * one, y - 2 * one, w + 4 * one, h + 3 * one, v.trim);
      c.rect(x - 3 * one, y - 3 * one, w + 6 * one, one, v.trim);
      c.rect(x - 3 * one, y + h + one, w + 6 * one, one, shade(v.trim, 1.04));
      c.tone(x - 3 * one, y + h + 2 * one, w + 6 * one, one, 0.78);
      c.rect(x, y, w, h, v.frame);
      const gx = x + one;
      const gy = y + one;
      paintGlass(c, g, gx, gy, w - 2 * one, h - 2 * one, kind, d, key);
      if (kind !== 'blind') {
        // Zwei Flügel mit Kämpfer (Querholz im oberen Drittel).
        c.rect(x + Math.floor(w / 2) - Math.floor(one / 2), y, one, h, v.frame);
        c.rect(x, y + Math.round(h * 0.3), w, one, v.frame);
        g.rect(x + Math.floor(w / 2) - Math.floor(one / 2), y, one, h, 0x000000);
        g.rect(x, y + Math.round(h * 0.3), w, one, 0x000000);
      }
      return;
    }
    if (style === 'fifties') {
      const w = px(1.75);
      const h = px(1.375);
      const x = Math.round((c.w - w) / 2);
      const y = px(0.625);
      c.rect(x - one, y - one, w + 2 * one, h + 2 * one, v.trim);
      c.rect(x, y, w, h, v.frame);
      paintGlass(c, g, x + one, y + one, w - 2 * one, h - 2 * one, kind, d, key);
      if (kind !== 'blind') {
        // Breites Feld und schmaler Drehflügel.
        c.rect(x + Math.round(w * 0.64), y, one, h, v.frame);
        g.rect(x + Math.round(w * 0.64), y, one, h, 0x000000);
      }
      c.rect(x - 2 * one, y + h + one, w + 4 * one, one, shade(v.wall, 1.12));
      c.tone(x - 2 * one, y + h + 2 * one, w + 4 * one, one, 0.82);
      return;
    }
    if (style === 'klinker') {
      const w = px(1.25);
      const h = px(1.625);
      const x = Math.round((c.w - w) / 2);
      const y = px(0.625);
      // Sturz aus hochkant gestellten Steinen.
      for (let i = -one; i < w + one; i += 2 * one) c.rect(x + i, y - 3 * one, one, 2 * one, shade(v.wall, 1.2));
      c.rect(x, y, w, h, v.frame);
      paintGlass(c, g, x + one, y + one, w - 2 * one, h - 2 * one, kind, d, key);
      if (kind !== 'blind') {
        c.rect(x + Math.floor(w / 2), y, one, h, v.frame);
        g.rect(x + Math.floor(w / 2), y, one, h, 0x000000);
      }
      c.rect(x - one, y + h, w + 2 * one, one, v.trim);
      c.tone(x - one, y + h + one, w + 2 * one, one, 0.8);
      return;
    }
    // Neubau: Fensterband über die ganze Achse, Pfosten am Rand.
    const h = px(1.375);
    const y = px(0.75);
    c.rect(0, y, c.w, h, v.frame);
    paintGlass(c, g, one, y + one, c.w - 2 * one, h - 2 * one, kind, d, key);
    if (kind !== 'blind') {
      c.rect(Math.round(c.w / 2), y, one, h, v.frame);
      g.rect(Math.round(c.w / 2), y, one, h, 0x000000);
    }
    c.rect(0, y + h, c.w, one, shade(v.wall, 1.1));
  };
}

/** Abschluss oben: Mansarde aus Schiefer mit Gaube (Altbau) oder ein Dachrand. */
function topPainter(style: StyleId, v: StyleVariant, lit: boolean): Painter {
  return (c, g, d) => {
    const px = (m: number) => Math.max(1, Math.round(m * d));
    const one = px(0.0625);
    const rng = keyedRandom(`top:${style}:${v.id}:${lit}`);
    if (STYLES[style].top === 'rim') {
      paintWall(c, style, v, d, `rim:${v.id}`);
      c.rect(0, 0, c.w, px(0.19), shade(v.trim, 0.9));
      c.tone(0, px(0.19), c.w, one, 0.75);
      return;
    }
    // Schiefer in Schuppen: Reihen von 25 cm, jede zweite versetzt.
    c.fill(SLATE);
    const row = px(0.25);
    const scale = px(0.3125);
    for (let y = 0, r = 0; y < c.h; y += row, r++) {
      for (let x = r % 2 === 0 ? 0 : -Math.round(scale / 2); x < c.w; x += scale) {
        c.rect(x, y, scale - one, row - one, shade(SLATE, 0.9 + rng() * 0.25));
      }
    }
    // Traufgesims unten (Übergang zur Fassade).
    c.rect(0, c.h - px(0.25), c.w, px(0.25), v.trim);
    c.tone(0, c.h - one, c.w, one, 0.78);
    // Gaube mit kleinem Giebel.
    const w = px(1);
    const h = px(1.375);
    const x = Math.round((c.w - w) / 2);
    const y = px(0.625);
    c.rect(x - 2 * one, y - 2 * one, w + 4 * one, h + 3 * one, v.trim);
    c.rect(x - one, y - 3 * one, w + 2 * one, one, v.trim);
    c.rect(x, y, w, h, v.frame);
    paintGlass(c, g, x + one, y + one, w - 2 * one, h - 2 * one, lit ? 'lit' : 'win', d, `dormer:${v.id}`);
    c.rect(x + Math.floor(w / 2), y, one, h, v.frame);
    g.rect(x + Math.floor(w / 2), y, one, h, 0x000000);
  };
}

function groundPainter(style: StyleId, v: StyleVariant, kind: GroundKind): Painter {
  return (c, g, d) => {
    const px = (m: number) => Math.max(1, Math.round(m * d));
    const one = px(0.0625);
    const key = `${style}:${v.id}:${kind}`;
    const rng = keyedRandom(`ground:${key}`);
    paintWall(c, style, v, d, key);
    if (style === 'altbau') {
      // Sockelgeschoss: dunkler, mit waagerechten Fugen, oben ein Gesims.
      c.tone(0, 0, c.w, c.h, 0.9);
      for (let y = px(0.5); y < c.h; y += px(0.5)) c.tone(0, y, c.w, one, 0.78);
      c.rect(0, 0, c.w, px(0.19), v.trim);
      c.tone(0, px(0.19), c.w, one, 0.8);
    }
    // Sockel aus Stein, unten etwas Straßendreck.
    const plinth = px(style === 'fifties' ? 0.75 : 0.5);
    c.rect(0, c.h - plinth, c.w, plinth, style === 'fifties' ? shade(v.trim, 0.72) : STONE);
    if (style === 'fifties') {
      for (let x = 0; x < c.w; x += px(0.25)) c.tone(x, c.h - plinth, one, plinth, 0.8);
    }
    c.grain(rng, 0, c.h - plinth, c.w, plinth, 0.07);
    c.tone(0, c.h - 2 * one, c.w, 2 * one, 0.78);

    if (kind === 'gdoor') {
      const w = px(1.25);
      const h = px(2.5);
      const x = Math.round((c.w - w) / 2);
      const y = c.h - h - one;
      // Gewände, Tür mit Füllungen und Oberlicht, Stufe, Klingeln und Hausnummer.
      c.rect(x - 2 * one, y - 2 * one, w + 4 * one, h + 2 * one, v.trim);
      c.rect(x, y, w, h, v.door);
      const fan = px(0.5);
      c.rect(x + one, y + one, w - 2 * one, fan - one, 0x2a3138);
      c.rect(x + one, y + one, w - 2 * one, fan - one, mix(0x2a3138, LIT_WARM, 0.5));
      g.rect(x + one, y + one, w - 2 * one, fan - one, shade(LIT_WARM, 0.35));
      c.rect(x + 2 * one, y + fan + 2 * one, w - 4 * one, px(0.75), shade(v.door, 1.25));
      c.rect(x + 2 * one, y + fan + px(0.875) + 2 * one, w - 4 * one, px(0.75), shade(v.door, 1.25));
      c.rect(x + w - 3 * one, y + Math.round(h * 0.55), one, 2 * one, 0xd8c070);
      c.rect(x - 2 * one, c.h - one, w + 4 * one, one, shade(STONE, 1.25));
      // Klingelbrett: ein paar beleuchtete Knöpfe.
      const bx = x + w + 4 * one;
      const by = y + Math.round(h * 0.4);
      c.rect(bx, by, 2 * one, 5 * one, 0xb8b8b4);
      for (let i = 0; i < 4; i++) {
        c.rect(bx + Math.floor(one / 2), by + i * one + Math.floor(one / 2), one, Math.max(1, one / 2), 0xfff0b0);
        g.rect(bx + Math.floor(one / 2), by + i * one + Math.floor(one / 2), one, Math.max(1, one / 2), 0xb0903a);
      }
      // Hausnummer.
      const number = String(2 + Math.floor(rng() * 96));
      const scale = d >= 32 ? 2 : 1;
      c.rect(
        x - 2 * one - textWidth(number, scale) - 3 * one,
        y + 2 * one,
        textWidth(number, scale) + 2 * one,
        9 * scale,
        0x24406e,
      );
      c.text(number, x - 2 * one - textWidth(number, scale) - 2 * one, y + 2 * one + scale, 0xf2f2f2, scale);
      return;
    }
    if (kind === 'gwin') {
      const w = px(1.5);
      const h = px(1.625);
      const x = Math.round((c.w - w) / 2);
      const y = px(0.875);
      c.rect(x - one, y - one, w + 2 * one, h + 2 * one, v.trim);
      c.rect(x, y, w, h, v.frame);
      paintGlass(c, g, x + one, y + one, w - 2 * one, h - 2 * one, rng() < 0.45 ? 'blind' : 'win', d, key);
      c.rect(x - 2 * one, y + h + one, w + 4 * one, one, shade(v.trim, 1.05));
      c.tone(x - 2 * one, y + h + 2 * one, w + 4 * one, one, 0.8);
      // Kellerfenster im Sockel.
      c.rect(x + Math.round(w * 0.25), c.h - px(0.375), Math.round(w * 0.5), px(0.25), 0x16181a);
      return;
    }
    if (kind === 'ggate') {
      // Rolltor einer Garage oder Hofeinfahrt, mit Tag.
      const w = px(2.5);
      const h = px(2.75);
      const x = Math.round((c.w - w) / 2);
      const y = c.h - h;
      c.rect(x - one, y - one, w + 2 * one, h + one, shade(v.wall, 0.7));
      const gate = 0x8a9094;
      for (let row = 0; row < h; row += 2 * one) {
        c.rect(x, y + row, w, one, gate);
        c.rect(x, y + row + one, w, one, shade(gate, 0.8));
      }
      const tag = TAGS[Math.floor(rng() * TAGS.length)];
      const color = GRAFFITI[Math.floor(rng() * GRAFFITI.length)];
      const scale = (d >= 32 ? 2 : 1) * (tag.length <= 3 ? 2 : 1);
      const tx = x + Math.round((w - textWidth(tag, scale)) / 2);
      const ty = y + Math.round(h * 0.35);
      c.text(tag, tx + scale, ty + scale, shade(color, 0.35), scale);
      c.text(tag, tx, ty, color, scale);
      // Unterstrich wie mit der Dose gezogen.
      c.rect(tx - scale, ty + 8 * scale, textWidth(tag, scale) + 2 * scale, scale, color);
    }
  };
}

// ------------------------------------------------------------------------------------------------ Läden

export type ShopInterior = 'kiosk' | 'food' | 'pub' | 'plain' | 'neon';

export interface ShopDef {
  id: string;
  sign: string;
  bg: Color;
  fg: Color;
  /** Leuchtkasten (das ganze Schild leuchtet) oder Neon (nur die Schrift). */
  light: 'box' | 'neon';
  interior: ShopInterior;
  /** Hat nachts offen und leuchtet. */
  night: boolean;
  /** Farbe des Lichts, das vor dem Laden auf den Gehweg fällt. */
  spill: Color;
  /** Breite in Feldern des Erdgeschosses (je 3 m). */
  bays: 2 | 3;
}

/** Läden der Südstadt. Namen und Schilder sind erfunden (keine echten Betriebe, Regel HEIKEL). */
export const SHOPS: readonly ShopDef[] = [
  {
    id: 'buedchen',
    sign: 'BÜDCHEN AM TOR',
    bg: 0xe4b21c,
    fg: 0x1c1a14,
    light: 'box',
    interior: 'kiosk',
    night: true,
    spill: 0xffd27a,
    bays: 2,
  },
  {
    id: 'grill',
    sign: 'SEVERINS GRILL',
    bg: 0xb0281f,
    fg: 0xfff4e0,
    light: 'box',
    interior: 'food',
    night: true,
    spill: 0xffb070,
    bays: 3,
  },
  {
    id: 'kneipe',
    sign: 'ZUM ALTEN TOR',
    bg: 0x1f3a2a,
    fg: 0xe8c860,
    light: 'neon',
    interior: 'pub',
    night: true,
    spill: 0xffb060,
    bays: 3,
  },
  {
    id: 'spielhalle',
    sign: 'SPIELHALLE',
    bg: 0x1a1430,
    fg: 0xff4fa8,
    light: 'neon',
    interior: 'neon',
    night: true,
    spill: 0xd060ff,
    bays: 2,
  },
  {
    id: 'shisha',
    sign: 'SHISHA LOUNGE',
    bg: 0x16161c,
    fg: 0x58d8ff,
    light: 'neon',
    interior: 'neon',
    night: true,
    spill: 0x60b8ff,
    bays: 3,
  },
  {
    id: 'trinkhalle',
    sign: 'TRINKHALLE',
    bg: 0xf0ede2,
    fg: 0xc0281f,
    light: 'box',
    interior: 'kiosk',
    night: true,
    spill: 0xfff0d0,
    bays: 2,
  },
  {
    id: 'pizza',
    sign: 'PIZZA & PASTA',
    bg: 0x2a6a3a,
    fg: 0xfff4e0,
    light: 'box',
    interior: 'food',
    night: true,
    spill: 0xffc080,
    bays: 2,
  },
  {
    id: 'waschsalon',
    sign: 'WASCHSALON',
    bg: 0x2a5aa8,
    fg: 0xffffff,
    light: 'box',
    interior: 'plain',
    night: true,
    spill: 0xcfe4ff,
    bays: 3,
  },
  {
    id: 'backstube',
    sign: 'BACKSTUBE SÜD',
    bg: 0x8a5a2a,
    fg: 0xffe9b8,
    light: 'box',
    interior: 'food',
    night: false,
    spill: 0xffd9a0,
    bays: 2,
  },
  {
    id: 'salon',
    sign: 'SALON LOCKE',
    bg: 0x30303a,
    fg: 0xf0d0e0,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'zweirad',
    sign: 'ZWEIRAD KALLE',
    bg: 0xd8d8d0,
    fg: 0x1c4a8a,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
  {
    id: 'handy',
    sign: 'HANDY & MEHR',
    bg: 0x101014,
    fg: 0x7be04a,
    light: 'neon',
    interior: 'plain',
    night: false,
    spill: 0xa0ffa0,
    bays: 2,
  },
  {
    id: 'blumen',
    sign: 'BLUMEN ROSI',
    bg: 0x5a7a3a,
    fg: 0xfff0f0,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'wetten',
    sign: 'SPORTWETTEN',
    bg: 0x0e2a16,
    fg: 0x58f078,
    light: 'neon',
    interior: 'neon',
    night: true,
    spill: 0x70ff90,
    bays: 2,
  },
  {
    id: 'eckkiosk',
    sign: 'ECK-KIOSK',
    bg: 0xc0281f,
    fg: 0xfff4e0,
    light: 'box',
    interior: 'kiosk',
    night: true,
    spill: 0xffd9a0,
    bays: 2,
  },
  {
    id: 'doener',
    sign: 'DÖNER AM RING',
    bg: 0xf0ede2,
    fg: 0xb0281f,
    light: 'box',
    interior: 'food',
    night: true,
    spill: 0xffc890,
    bays: 3,
  },
  {
    id: 'eck',
    sign: 'KNEIPE ZUM ECK',
    bg: 0x3a2418,
    fg: 0xf0d890,
    light: 'box',
    interior: 'pub',
    night: true,
    spill: 0xffb060,
    bays: 3,
  },
  {
    id: 'imbiss',
    sign: 'IMBISS 24',
    bg: 0x1c1c22,
    fg: 0xffc040,
    light: 'neon',
    interior: 'food',
    night: true,
    spill: 0xffc070,
    bays: 2,
  },
  {
    id: 'bar',
    sign: 'BAR NACHTFALTER',
    bg: 0x14101c,
    fg: 0xc890ff,
    light: 'neon',
    interior: 'pub',
    night: true,
    spill: 0xb080ff,
    bays: 3,
  },
  {
    id: 'spaeti',
    sign: 'SPÄTKAUF',
    bg: 0x1a3a6a,
    fg: 0xffe060,
    light: 'box',
    interior: 'kiosk',
    night: true,
    spill: 0xfff0c0,
    bays: 2,
  },
  {
    id: 'cafe',
    sign: 'CAFE SÜDSTERN',
    bg: 0x6a3a2a,
    fg: 0xffe9c8,
    light: 'box',
    interior: 'food',
    night: false,
    spill: 0xffd9a0,
    bays: 3,
  },
  {
    id: 'apotheke',
    sign: 'VEEDELS-APOTHEKE',
    bg: 0xf0f0ea,
    fg: 0xc0281f,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
  {
    id: 'schluessel',
    sign: 'SCHLÜSSELDIENST',
    bg: 0xe0c020,
    fg: 0x1c1a14,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
  {
    id: 'copy',
    sign: 'COPYSHOP',
    bg: 0x2a2a30,
    fg: 0xf0f0f0,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'obst',
    sign: 'OBST & GEMÜSE',
    bg: 0x3a7a2a,
    fg: 0xfff4c0,
    light: 'box',
    interior: 'kiosk',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
  {
    id: 'friseur',
    sign: 'FRISEUR SCHNITTIG',
    bg: 0x8a2a4a,
    fg: 0xfff0f4,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
  {
    id: 'tattoo',
    sign: 'TATTOO STUDIO',
    bg: 0x101010,
    fg: 0xe04040,
    light: 'neon',
    interior: 'plain',
    night: false,
    spill: 0xff8080,
    bays: 3,
  },
  {
    id: 'buch',
    sign: 'BUCHLADEN',
    bg: 0x2a4a3a,
    fg: 0xf0e8d0,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'second',
    sign: 'SECOND HAND',
    bg: 0xc87a2a,
    fg: 0xfff4e0,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'reise',
    sign: 'REISEBÜRO',
    bg: 0x2a8ab0,
    fg: 0xffffff,
    light: 'box',
    interior: 'plain',
    night: false,
    spill: 0xffffff,
    bays: 2,
  },
  {
    id: 'eis',
    sign: 'EISCAFE ROMA',
    bg: 0xf0d8e0,
    fg: 0x8a2a4a,
    light: 'box',
    interior: 'food',
    night: false,
    spill: 0xffe8f0,
    bays: 2,
  },
  {
    id: 'getraenke',
    sign: 'GETRÄNKEMARKT',
    bg: 0x1c4a8a,
    fg: 0xffffff,
    light: 'box',
    interior: 'kiosk',
    night: false,
    spill: 0xffffff,
    bays: 3,
  },
];

export const shopTile = (shop: string, part: 'glass' | 'door' | 'sign') => `shop:${shop}:${part}`;

function shopGlassPainter(shop: ShopDef, door: boolean): Painter {
  return (c, g, d) => {
    const px = (m: number) => Math.max(1, Math.round(m * d));
    const one = px(0.0625);
    const rng = keyedRandom(`shop:${shop.id}:${door}`);
    const frame = shop.interior === 'pub' ? 0x3a2a1c : 0x2a2c30;
    c.fill(frame);
    // Sockel unter der Scheibe.
    const sill = px(0.5);
    c.rect(0, c.h - sill, c.w, sill, shop.interior === 'pub' ? 0x4a3524 : shade(shop.bg, 0.55));
    c.tone(0, c.h - 2 * one, c.w, 2 * one, 0.75);
    const gx = 2 * one;
    const gy = 2 * one;
    const gw = c.w - 4 * one;
    const gh = c.h - sill - 3 * one;
    const open = shop.night;
    const inside = open ? mix(0x30343a, shop.spill, 0.72) : 0x1c242c;
    c.rect(gx, gy, gw, gh, inside);
    if (open) g.rect(gx, gy, gw, gh, shade(shop.spill, 0.4));
    const dark = (x: number, y: number, w: number, h: number, color: Color) => {
      c.rect(x, y, w, h, color);
      if (open) g.rect(x, y, w, h, shade(color, 0.35));
    };
    if (shop.interior === 'kiosk') {
      // Regale voller Flaschen, Tüten und Hefte.
      for (let row = 0; row < 4; row++) {
        const y = gy + Math.round(gh * (0.12 + row * 0.2));
        dark(gx, y + px(0.375), gw, one, 0x5a4a3a);
        for (let x = gx + one; x < gx + gw - 2 * one; x += 2 * one) {
          const color = GRAFFITI[Math.floor(rng() * GRAFFITI.length)];
          const h = px(0.19 + rng() * 0.19);
          dark(x, y + px(0.375) - h, one, h, mix(color, 0x202020, 0.25));
        }
      }
    } else if (shop.interior === 'food') {
      // Tresen, Spieß oder Ofen, Preistafel.
      dark(gx, gy + Math.round(gh * 0.62), gw, Math.round(gh * 0.38), 0x6a6e72);
      dark(gx + Math.round(gw * 0.12), gy + Math.round(gh * 0.2), px(0.375), Math.round(gh * 0.4), 0x8a4a2a);
      c.rect(gx + Math.round(gw * 0.5), gy + one, Math.round(gw * 0.42), px(0.5), 0xf4f0e0);
      if (open) g.rect(gx + Math.round(gw * 0.5), gy + one, Math.round(gw * 0.42), px(0.5), 0xb0a890);
      for (let i = 0; i < 3; i++) {
        dark(gx + Math.round(gw * 0.54), gy + 2 * one + i * 2 * one, Math.round(gw * 0.3), one, 0x40382c);
      }
    } else if (shop.interior === 'pub') {
      // Butzenscheiben: kleines Raster aus dunklem Holz, warmes Licht dahinter.
      for (let x = gx; x < gx + gw; x += px(0.375)) dark(x, gy, one, gh, 0x3a2a1c);
      for (let y = gy; y < gy + gh; y += px(0.375)) dark(gx, y, gw, one, 0x3a2a1c);
      dark(gx, gy + Math.round(gh * 0.55), gw, 2 * one, 0x3a2a1c);
    } else if (shop.interior === 'neon') {
      // Abgeklebte Scheibe mit Leuchtstreifen.
      c.rect(gx, gy, gw, gh, 0x14141a);
      if (open) g.rect(gx, gy, gw, gh, 0x000000);
      c.frame(gx + 2 * one, gy + 2 * one, gw - 4 * one, gh - 4 * one, shop.fg, one);
      if (open) g.frame(gx + 2 * one, gy + 2 * one, gw - 4 * one, gh - 4 * one, shop.fg, one);
      const word = shop.id === 'wetten' ? 'LIVE' : shop.id === 'shisha' ? 'OPEN' : '24H';
      const scale = d >= 32 ? 4 : 2;
      const tx = gx + Math.round((gw - textWidth(word, scale)) / 2);
      const ty = gy + Math.round(gh * 0.38);
      c.text(word, tx, ty, shop.fg, scale);
      if (open) g.text(word, tx, ty, shop.fg, scale);
    } else {
      // Schlichtes Schaufenster: Auslage unten, ein Plakat.
      dark(gx, gy + Math.round(gh * 0.7), gw, Math.round(gh * 0.3), mix(shop.bg, 0x202020, 0.4));
      dark(gx + Math.round(gw * 0.6), gy + Math.round(gh * 0.2), px(0.625), px(0.875), mix(shop.fg, 0x808080, 0.3));
    }
    if (!open) {
      // Geschlossen: Spiegelung statt Licht.
      for (let i = 0; i < gh * 0.5; i++) c.rect(gx + i, gy + Math.round(gh * 0.5) - i, 2 * one, one, GLASS_SHINE);
    }
    if (door) {
      // Glastür in der Mitte mit Griff und „OFFEN“.
      const w = px(1.125);
      const x = Math.round((c.w - w) / 2);
      c.rect(x - one, gy - one, w + 2 * one, c.h - gy, frame);
      c.rect(x, gy, w, c.h - gy - one, inside);
      if (open) g.rect(x, gy, w, c.h - gy - one, shade(shop.spill, 0.34));
      c.rect(x + w - 3 * one, gy + Math.round(gh * 0.5), one, px(0.375), 0xd0d0d0);
      if (open) {
        const scale = d >= 32 ? 2 : 1;
        const word = 'OFFEN';
        if (textWidth(word, scale) + 2 * one <= w) {
          const tx = x + Math.round((w - textWidth(word, scale)) / 2);
          c.text(word, tx, gy + 3 * one, 0xff5040, scale);
          g.text(word, tx, gy + 3 * one, 0xff5040, scale);
        }
      }
    } else {
      c.rect(Math.round(c.w / 2), gy, one, gh, frame);
      if (open) g.rect(Math.round(c.w / 2), gy, one, gh, 0x000000);
    }
  };
}

function shopSignPainter(shop: ShopDef): Painter {
  return (c, g, d) => {
    const one = Math.max(1, Math.round(d / 16));
    c.fill(shop.bg);
    c.frame(0, 0, c.w, c.h, shade(shop.bg, 0.6), one);
    const scale = d >= 32 ? 2 : 1;
    const tx = Math.round((c.w - textWidth(shop.sign, scale)) / 2);
    const ty = Math.round((c.h - 7 * scale) / 2);
    c.text(shop.sign, tx, ty, shop.fg, scale);
    if (!shop.night) return;
    if (shop.light === 'box') {
      // Leuchtkasten: das ganze Schild leuchtet, die Schrift bleibt dunkler.
      g.rect(one, one, c.w - 2 * one, c.h - 2 * one, shade(shop.bg, 0.62));
      g.text(shop.sign, tx, ty, shade(shop.fg, 0.9), scale);
    } else {
      g.text(shop.sign, tx, ty, shop.fg, scale);
    }
  };
}

// ------------------------------------------------------------------------------------------------ Liste

/** Alle Kacheln des Fassaden-Atlas. */
export function facadeTiles(): TileDef[] {
  const defs: TileDef[] = [];
  for (const style of Object.values(STYLES)) {
    for (const v of style.variants) {
      for (const kind of ['wall', 'win', 'lit', 'tv', 'blind'] as const) {
        defs.push({
          id: tileId(style.id, v.id, kind),
          w: style.bay,
          h: style.floor,
          paint: upperPainter(style.id, v, kind),
        });
      }
      defs.push({
        id: tileId(style.id, v.id, 'top'),
        w: style.bay,
        h: style.topHeight,
        paint: topPainter(style.id, v, false),
      });
      if (style.top === 'mansard') {
        defs.push({
          id: tileId(style.id, v.id, 'toplit'),
          w: style.bay,
          h: style.topHeight,
          paint: topPainter(style.id, v, true),
        });
      }
      for (const kind of ['gwall', 'gdoor', 'gwin', 'ggate'] as const) {
        defs.push({
          id: tileId(style.id, v.id, kind),
          w: GROUND_BAY,
          h: GROUND_HEIGHT,
          paint: groundPainter(style.id, v, kind),
        });
      }
    }
  }
  for (const shop of SHOPS) {
    defs.push({ id: shopTile(shop.id, 'glass'), w: GROUND_BAY, h: SHOP_HEIGHT, paint: shopGlassPainter(shop, false) });
    defs.push({ id: shopTile(shop.id, 'door'), w: GROUND_BAY, h: SHOP_HEIGHT, paint: shopGlassPainter(shop, true) });
    defs.push({
      id: shopTile(shop.id, 'sign'),
      w: shop.bays * GROUND_BAY,
      h: SIGN_HEIGHT,
      paint: shopSignPainter(shop),
    });
  }
  for (const [id, color] of Object.entries(ROOF_COLORS)) {
    defs.push({ id: `roof:${id}`, w: ROOF_TILE_WIDTH, h: ROOF_TILE_HEIGHT, paint: roofPainter(color, id) });
  }
  // Einfarbige Flächen für Bauteile ohne Muster (Brandwände, Gesimse, Schildkästen, Markisen): ein Pixelblock je Farbe.
  const flat = (id: string, color: Color, glow?: Color) => {
    defs.push({
      id,
      w: 0.25,
      h: 0.25,
      paint: (c, g) => {
        c.fill(color);
        if (glow !== undefined) g.fill(glow);
      },
    });
  };
  for (const [id, color] of Object.entries(FLAT_COLORS)) flat(`flat:${id}`, color);
  for (const style of Object.values(STYLES)) {
    for (const v of style.variants) {
      flat(tileId(style.id, v.id, 'flatwall'), shade(v.wall, 0.94));
      flat(tileId(style.id, v.id, 'flattrim'), v.trim);
    }
  }
  for (const shop of SHOPS) {
    flat(`flat:shop:${shop.id}`, shop.bg);
    flat(
      `glow:shop:${shop.id}`,
      shop.light === 'neon' ? shop.fg : shop.bg,
      shop.light === 'neon' ? shop.fg : shade(shop.bg, 0.85),
    );
  }
  flat('glow:lamp', 0xffe2b0, 0xffc880);
  flat('glow:white', 0xf4f6ff, 0xdfe6ff);
  flat('glow:red', 0xff3a2a, 0xff3a2a);
  return defs;
}

/** Dachflächen aus Ziegeln für geneigte Dächer (Fünfziger, Klinker). */
export const ROOF_COLORS = { clay: 0x8f4f3c, dark: 0x3c3e44, brown: 0x62463a } as const;
export const ROOF_TILE_WIDTH = 2;
export const ROOF_TILE_HEIGHT = 3;

function roofPainter(color: Color, id: string): Painter {
  return (c, _g, d) => {
    const rng = keyedRandom(`roof:${id}`);
    const px = (m: number) => Math.max(1, Math.round(m * d));
    const one = px(0.0625);
    const row = px(0.25);
    const pan = px(0.25);
    c.fill(shade(color, 0.7));
    for (let y = 0; y < c.h; y += row) {
      for (let x = 0; x < c.w; x += pan) {
        // Jede Pfanne: heller Rücken, dunkle Rinne, Schattenkante unten.
        const tone = 0.9 + rng() * 0.22;
        c.rect(x, y, pan - one, row - one, shade(color, tone));
        c.rect(x, y, one, row - one, shade(color, tone * 1.18));
      }
      c.tone(0, y + row - one, c.w, one, 0.7);
    }
    // First oben und Regenrinne unten.
    c.rect(0, 0, c.w, px(0.125), shade(color, 0.6));
    c.rect(0, c.h - px(0.125), c.w, px(0.125), 0x55595e);
  };
}

/** Einfarbige Kacheln für Bauteile aus echter Form. */
export const FLAT_COLORS = {
  dark: 0x26282c,
  metal: 0x6e7478,
  stone: STONE,
  white: 0xe8e6de,
  wood: 0x5a3f2a,
  red: 0xa8322a,
  green: 0x2f5a3a,
  yellow: 0xd8a820,
  slate: SLATE,
} as const;

// ------------------------------------------------------------------------------------------------ Boden

/** Asphalt: dunkel, gesprenkelt, ein paar geflickte Stellen. */
export function paintAsphalt(c: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:asphalt');
  const base = 0x3b3d42;
  c.fill(base);
  c.grain(rng, 0, 0, c.w, c.h, 0.09);
  c.speckle(rng, 0, 0, c.w, c.h, shade(base, 1.35), 0.03);
  c.speckle(rng, 0, 0, c.w, c.h, shade(base, 0.7), 0.04);
  for (let i = 0; i < 3; i++) {
    const w = Math.round((0.4 + rng() * 0.8) * d);
    const h = Math.round((0.3 + rng() * 0.5) * d);
    c.tone(Math.floor(rng() * (c.w - w)), Math.floor(rng() * (c.h - h)), w, h, 0.86);
  }
}

/** Gehwegplatten 50 × 50 cm mit Fugen, einzelne dunkler oder gesprungen. */
export function paintPavement(c: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:pavement');
  const base = 0x8b8b86;
  const slab = Math.round(0.5 * d);
  const one = Math.max(1, Math.round(d / 16));
  c.fill(shade(base, 0.72));
  for (let y = 0; y < c.h; y += slab) {
    for (let x = 0; x < c.w; x += slab) {
      c.rect(x, y, slab - one, slab - one, shade(base, 0.9 + rng() * 0.18));
    }
  }
  c.grain(rng, 0, 0, c.w, c.h, 0.05);
  c.speckle(rng, 0, 0, c.w, c.h, 0x2c2c2a, 0.004);
}

/** Kopfsteinpflaster für Plätze: kleine Steine im Verband. */
export function paintCobble(c: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:cobble');
  const base = 0x77726a;
  const stone = Math.round(0.1875 * d);
  const one = Math.max(1, Math.round(d / 16));
  c.fill(shade(base, 0.6));
  for (let y = 0, row = 0; y < c.h; y += stone, row++) {
    for (let x = row % 2 === 0 ? 0 : -Math.round(stone / 2); x < c.w; x += stone) {
      c.rect(x, y, stone - one, stone - one, shade(base, 0.82 + rng() * 0.34));
    }
  }
  c.grain(rng, 0, 0, c.w, c.h, 0.04);
}

/** Rasen: Grüntöne, gesprenkelt. */
export function paintGrass(c: PixelCanvas, _d: number): void {
  const rng = keyedRandom('ground:grass');
  const base = 0x4c6a3c;
  c.fill(base);
  c.grain(rng, 0, 0, c.w, c.h, 0.12);
  c.speckle(rng, 0, 0, c.w, c.h, 0x6a8a4a, 0.08);
  c.speckle(rng, 0, 0, c.w, c.h, 0x3a5230, 0.08);
}

/** Dachpappe mit Kiesschüttung für flache Dächer. */
export function paintRoof(c: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:roof');
  const base = 0x34363a;
  c.fill(base);
  c.grain(rng, 0, 0, c.w, c.h, 0.08);
  const lane = Math.round(1 * d);
  const one = Math.max(1, Math.round(d / 16));
  for (let x = 0; x < c.w; x += lane) c.tone(x, 0, one, c.h, 0.8);
}

/** Tuffstein der Torburg: unregelmäßige Quader in Grau und Braun. */
export function paintTuff(c: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:tuff');
  const base = 0x8a8478;
  const course = Math.round(0.375 * d);
  const one = Math.max(1, Math.round(d / 16));
  c.fill(shade(base, 0.6));
  for (let y = 0, row = 0; y < c.h; y += course, row++) {
    let x = row % 2 === 0 ? 0 : -Math.round(0.3 * d);
    while (x < c.w) {
      const w = Math.round((0.5 + rng() * 0.5) * d);
      const tone = 0.8 + rng() * 0.36;
      c.rect(x, y, w - one, course - one, mix(shade(base, tone), 0x6a5a48, rng() * 0.3));
      x += w;
    }
  }
  c.grain(rng, 0, 0, c.w, c.h, 0.06);
}
