// Die Kacheln des Fassaden-Atlas, alle im Code gemalt: glatt und fein (Entscheidung vom 13.12.2026, kein Pixel-Look).
// Maße in Metern, gemalt wird mit dem 2D-Canvas auf vier Schichten (Farbe, Leuchten, Höhe, Rauheit, siehe canvas.ts).
//
// Vier Baustile, wie sie in der Kölner Südstadt nebeneinander stehen: Altbau (Gründerzeit, Putz mit Stuck, hohes
// Mansarddach), Fünfziger (schlichter Nachkriegsbau, breite Fenster), Klinker und Neubau (Beton, Fensterband). Jeder
// Stil hat mehrere Farben. Fenster, Türen, Tore und Schaufenster sind Öffnungen (OPENINGS): Die Häuser setzen sie als
// echte Nischen in die Wand (world/buildings.ts), die Kachel liefert dafür Rahmen, Glas und Zimmer dahinter. Läden sind
// eigene Kacheln mit Schild; ihre Namen sind erfunden, ebenso Plakate, Hausnummern und Namen an den Klingeln.

import { keyedRandom } from '../../core';
import type { TileDef } from './atlas';
import {
  blob,
  box,
  type Color,
  crack,
  css,
  gray,
  hshade,
  type Layers,
  line,
  mix,
  noise,
  roundRect,
  SERIF_FONT,
  shade,
  text,
  texture,
  vshade,
} from './canvas';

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

/**
 * Zustand eines Fensters: dunkel, dunkel mit Gardine, warm erleuchtet, Fernseher, Rollladen unten, Rollladen halb.
 * Nachts leuchten lit, tv und half (unter dem halben Rollladen brennt Licht).
 */
export type WindowKind = 'win' | 'winc' | 'lit' | 'tv' | 'blind' | 'half';
export const WINDOW_KINDS: readonly WindowKind[] = ['win', 'winc', 'lit', 'tv', 'blind', 'half'];
export type GroundKind = 'gwall' | 'gdoor' | 'gwin' | 'ggate';

export const tileId = (style: StyleId, variant: string, kind: string) => `${style}:${variant}:${kind}`;

/**
 * Eine Öffnung in einer Kachel (Fenster, Tür, Tor, Schaufenster): Lage in Metern von links oben, und wie tief sie in
 * der Wand sitzt. Die Häuser bauen daraus Laibung, Fensterbank und Sturz.
 */
export interface Opening {
  x: number;
  y: number;
  w: number;
  h: number;
  depth: number;
  kind: 'window' | 'door' | 'gate' | 'shop';
}

/** Fenster der Obergeschosse je Stil (die Mansarde hat ihre Gaube gemalt). */
const UPPER_WINDOW: Record<StyleId, { w: number; h: number; y: number; depth: number }> = {
  altbau: { w: 1.1875, h: 2.125, y: 0.5625, depth: 0.22 },
  fifties: { w: 1.75, h: 1.375, y: 0.625, depth: 0.14 },
  klinker: { w: 1.25, h: 1.625, y: 0.625, depth: 0.18 },
  modern: { w: 3, h: 1.5, y: 0.6875, depth: 0.12 },
};

const GROUND_OPENINGS: Record<Exclude<GroundKind, 'gwall'>, Opening> = {
  gdoor: { x: (GROUND_BAY - 1.3125) / 2, y: GROUND_HEIGHT - 2.625, w: 1.3125, h: 2.625, depth: 0.34, kind: 'door' },
  gwin: { x: (GROUND_BAY - 1.5) / 2, y: 0.875, w: 1.5, h: 1.75, depth: 0.2, kind: 'window' },
  ggate: { x: (GROUND_BAY - 2.5) / 2, y: GROUND_HEIGHT - 2.8125, w: 2.5, h: 2.8125, depth: 0.24, kind: 'gate' },
};

/** Schaufenster einer Ladenkachel (3 m × SHOP_HEIGHT): unten ein Sockel, ringsum ein schmaler Rahmen. */
export const SHOP_OPENING: Opening = {
  x: 0.125,
  y: 0.125,
  w: GROUND_BAY - 0.25,
  h: SHOP_HEIGHT - 0.625,
  depth: 0.14,
  kind: 'shop',
};

/** Wie SHOP_OPENING, aber bis zum Boden: das Tür-Feld eines Ladens mit Innenraum (Seitenteile, Tür, Oberlicht). */
export const SHOP_DOOR_OPENING: Opening = {
  x: 0.125,
  y: 0.125,
  w: GROUND_BAY - 0.25,
  h: SHOP_HEIGHT - 0.125,
  depth: 0.14,
  kind: 'shop',
};

/** Öffnungen einer Kachel des Stils (kind wie in tileId). */
export function openingsFor(style: StyleId, kind: string): Opening[] {
  if ((WINDOW_KINDS as readonly string[]).includes(kind)) {
    const win = UPPER_WINDOW[style];
    const bay = STYLES[style].bay;
    return [{ x: (bay - win.w) / 2, y: win.y, w: win.w, h: win.h, depth: win.depth, kind: 'window' }];
  }
  if (kind === 'gdoor' || kind === 'gwin' || kind === 'ggate') return [GROUND_OPENINGS[kind]];
  return [];
}

// ------------------------------------------------------------------------------------------------ Farben

const GLASS_TOP = 0x5d6d7a;
const GLASS_BOTTOM = 0x161d24;
const LIT_WARM = 0xffc070;
const LIT_TV = 0x6aa0ff;
const SLATE = 0x3a3f46;
const STONE = 0x77736c;
const BASALT = 0x4e4c48;
const GRAFFITI: readonly Color[] = [0xe84a8a, 0x4ac3e8, 0xf2d13a, 0x7be04a, 0xf2f2f2, 0xf27a2a, 0xb070ff, 0x2a2a2a];
const TAGS: readonly string[] = ['SÜD', 'VEEDEL', 'ZAK', 'NYX', 'KOE', 'RHING', 'JECK', 'SEV', 'OSKA', 'BRT', 'KLAAF'];
/** Erfundene Plakate: Konzerte, Partys, Flohmärkte. Keine echten Bands, Clubs oder Firmen. */
const POSTERS: readonly { title: string; sub: string; bg: Color; fg: Color }[] = [
  { title: 'NACHTSCHICHT', sub: 'SA · 23 UHR · HALLE 7', bg: 0x1c1c28, fg: 0xff4fa8 },
  { title: 'FLOHMARKT', sub: 'SO AM TOR · AB 8', bg: 0xf2e6c8, fg: 0xc0281f },
  { title: 'VEEDELSFEST', sub: 'SEVERINSVIERTEL', bg: 0x2a6a3a, fg: 0xfff4c0 },
  { title: 'BASS & BIER', sub: 'FR · KELLER 12', bg: 0xf2d13a, fg: 0x1c1a14 },
  { title: 'LESUNG', sub: 'BUCHLADEN · DO 19 UHR', bg: 0xe8e4da, fg: 0x2a4a8a },
  { title: 'ZIRKUS ROSSO', sub: 'NUR 3 TAGE', bg: 0xc0281f, fg: 0xffe9b8 },
  { title: 'TECHNO AM RHEIN', sub: '12 STUNDEN', bg: 0x101014, fg: 0x58d8ff },
  { title: 'KARNEVAL', sub: 'SITZUNG · SÜDSTADT', bg: 0xf0f0ea, fg: 0xd02a1f },
];
const BELL_NAMES: readonly string[] = [
  'MÜLLER',
  'YILMAZ',
  'SCHMITZ',
  'KOWALSKI',
  'NGUYEN',
  'BECKER',
  'HOFFMANN',
  'ÖZDEMIR',
  'WAGNER',
  'KLEIN',
  'RICHTER',
  'POPOVIC',
];

const pick = <T>(rng: () => number, list: readonly T[]): T => list[Math.floor(rng() * list.length)];

// ------------------------------------------------------------------------------------------------ Wände

type Painter = (t: Layers) => void;

/** Wandfläche über die ganze Kachel: Putz, Klinker oder Beton, mit Körnung, Flecken und Höhe für das Licht. */
function paintWall(t: Layers, style: StyleId, v: StyleVariant, key: string): void {
  const rng = keyedRandom(`wall:${key}`);
  const seed = rng() * 100;
  const { w, h } = t;
  if (style === 'klinker') {
    // Klinker: Schichten von 10 cm, Steine von 30 cm, jede zweite Schicht versetzt (etwas größer als echt).
    const course = 0.1;
    const brick = 0.3;
    const joint = 0.014;
    const mortar = mix(shade(v.wall, 0.55), 0x8a8478, 0.45);
    box(t, 0, 0, w, h, { color: mortar, bump: 0.36, rough: 0.95 });
    for (let y = 0, row = 0; y < h; y += course, row++) {
      const offset = row % 2 === 0 ? 0 : brick / 2;
      for (let x = -offset; x < w; x += brick) {
        const tone = 0.82 + rng() * 0.3;
        const tint = rng() < 0.12 ? mix(v.wall, 0x2a1a14, 0.35) : rng() < 0.1 ? mix(v.wall, 0xd0a070, 0.25) : v.wall;
        box(t, x + joint / 2, y + joint / 2, brick - joint, course - joint, {
          color: shade(tint, tone),
          bump: 0.6 + rng() * 0.06,
          rough: 0.8 + rng() * 0.1,
          radius: 0.008,
        });
      }
    }
    texture(t, 0, 0, w, h, { grain: 0.22, cloud: 0.14, bump: 0.25, scale: 0.5, seed });
    return;
  }
  if (style === 'modern') {
    // Beton: Wolken, feines Korn, Fugen der Platten am Rand der Kachel, Ankerlöcher, Laufspuren.
    box(t, 0, 0, w, h, { color: v.wall, bump: 0.5, rough: 0.88 });
    texture(t, 0, 0, w, h, { grain: 0.2, cloud: 0.2, bump: 0.3, scale: 0.6, seed });
    for (const [x, y] of [
      [0.35, 0.3],
      [w - 0.35, 0.3],
      [0.35, h - 0.3],
      [w - 0.35, h - 0.3],
    ]) {
      t.color.fillStyle = css(shade(v.wall, 0.7));
      t.color.beginPath();
      t.color.arc(x, y, 0.022, 0, Math.PI * 2);
      t.color.fill();
      t.bump.fillStyle = gray(0.3);
      t.bump.beginPath();
      t.bump.arc(x, y, 0.025, 0, Math.PI * 2);
      t.bump.fill();
    }
    box(t, 0, h - 0.015, w, 0.015, { color: shade(v.wall, 0.72), bump: 0.25 });
    box(t, w - 0.015, 0, 0.015, h, { color: shade(v.wall, 0.78), bump: 0.25 });
    for (let i = 0; i < 4; i++) {
      const x = rng() * w;
      vshade(t.color, x, 0, 0.04 + rng() * 0.12, h * (0.3 + rng() * 0.6), 0x1a1a18, 0.16, 0);
    }
    return;
  }
  // Putz: Grundton mit Wolken, feinem Korn und rauer Höhe, ein paar Flecken und Risse.
  box(t, 0, 0, w, h, { color: v.wall, bump: 0.5, rough: 0.93 });
  texture(t, 0, 0, w, h, { grain: 0.16, cloud: 0.22, bump: 0.42, scale: 0.35, seed });
  for (let i = 0; i < 3; i++) {
    blob(t.color, rng() * w, rng() * h, 0.3 + rng() * 0.7, 0.2 + rng() * 0.5, rng() < 0.5 ? 0x3a3428 : 0xffffff, 0.07);
  }
  if (rng() < 0.35) crack(t, rng, rng() * w, rng() * h * 0.6, 0.4 + rng() * 0.6, shade(v.wall, 0.5));
}

/** Weiche Laufspuren unter einer Kante (Fensterbank, Gesims): Regen hat Schmutz heruntergewaschen. */
function drips(t: Layers, rng: () => number, x: number, y: number, w: number, length: number, alpha = 0.12): void {
  const count = 2 + Math.floor(rng() * 4);
  for (let i = 0; i < count; i++) {
    const dx = x + rng() * w;
    vshade(t.color, dx, y, 0.03 + rng() * 0.08, length * (0.4 + rng() * 0.6), 0x201c16, alpha, 0);
  }
}

/** Glas mit Inhalt je nach Zustand. Schreibt auch Leuchten und Rauheit (Glas ist glatt). */
function paintGlass(
  t: Layers,
  x: number,
  y: number,
  w: number,
  h: number,
  kind: WindowKind | 'dormer' | 'dormerlit',
  key: string,
): void {
  const rng = keyedRandom(`glass:${key}`);
  const c = t.color;
  const g = t.glow;
  if (kind === 'blind' || kind === 'half') {
    // Rollladen: Lamellen mit Schatten und Höhe; bei 'half' nur die obere Hälfte, darunter brennt Licht.
    const blindColor = pick(rng, [0xd8d4c8, 0xb4b2a8, 0xe8e4da, 0x8a7a64, 0xc8c0b0]);
    const down = kind === 'blind' ? h : h * (0.4 + rng() * 0.25);
    if (kind === 'half') paintGlass(t, x, y + down, w, h - down, rng() < 0.75 ? 'lit' : 'win', `${key}:under`);
    const slat = 0.045;
    for (let sy = y; sy < y + down; sy += slat) {
      const gradient = c.createLinearGradient(0, sy, 0, sy + slat);
      gradient.addColorStop(0, css(shade(blindColor, 1.08)));
      gradient.addColorStop(0.7, css(blindColor));
      gradient.addColorStop(1, css(shade(blindColor, 0.7)));
      c.fillStyle = gradient;
      c.fillRect(x, sy, w, Math.min(slat, y + down - sy));
      box(t, x, sy + slat - 0.008, w, 0.008, { bump: 0.35 });
    }
    box(t, x, y, w, down, { rough: 0.7, glow: 0x000000 });
    // Unterkante des Rollladens mit Schatten auf dem Glas.
    box(t, x, y + down - 0.03, w, 0.03, { color: shade(blindColor, 0.6) });
    if (kind === 'half') vshade(c, x, y + down, w, 0.12, 0x000000, 0.35, 0);
    return;
  }
  if (kind === 'win' || kind === 'winc' || kind === 'dormer') {
    // Dunkles Glas, oben heller (Himmel spiegelt sich), schräger Glanzstreifen.
    const gradient = c.createLinearGradient(x, y, x + w * 0.3, y + h);
    gradient.addColorStop(0, css(GLASS_TOP));
    gradient.addColorStop(0.45, css(mix(GLASS_TOP, GLASS_BOTTOM, 0.7)));
    gradient.addColorStop(1, css(GLASS_BOTTOM));
    c.fillStyle = gradient;
    c.fillRect(x, y, w, h);
    // Ein Rest Zimmer dahinter: dunkle Formen.
    if (rng() < 0.6) box(t, x + w * rng() * 0.5, y + h * 0.55, w * 0.4, h * 0.45, { color: 0x0c0f12, alpha: 0.5 });
    if (kind === 'winc' || rng() < 0.3) {
      // Gardine: weißer Stoff mit Falten, unten Spitze.
      const cw = kind === 'winc' ? w : w * (0.25 + rng() * 0.15);
      const cx = kind === 'winc' ? x : rng() < 0.5 ? x : x + w - cw;
      const top = kind === 'winc' ? y + h * (0.25 + rng() * 0.2) : y;
      for (let fx = cx; fx < cx + cw; fx += 0.06) {
        hshade(c, fx, top, 0.06, y + h - top, 0xe8e4d8, 0.55, 0.32);
      }
      box(t, cx, y + h - 0.05, cw, 0.05, { color: 0xf0ece0, alpha: 0.5 });
    }
    c.save();
    c.globalAlpha = 0.1;
    c.fillStyle = '#fff';
    c.beginPath();
    c.moveTo(x + w * 0.15, y + h);
    c.lineTo(x + w * 0.45, y + h);
    c.lineTo(x + w, y + h * 0.2);
    c.lineTo(x + w, y - h * 0.1);
    c.closePath();
    c.fill();
    c.restore();
    box(t, x, y, w, h, { rough: 0.05, bump: 0.5 });
    return;
  }
  // Erleuchtete Fenster: Die Farbe zeigt das Fenster am Tag (Glas mit Zimmer dahinter), das Licht steckt im Leuchten.
  const tv = kind === 'tv';
  const room = pick(rng, [0xe8d8b8, 0xd8c8a8, 0xc8d0c8, 0xe0d0c0, 0xb8b0a0]);
  const lamp = tv ? LIT_TV : mix(LIT_WARM, pick(rng, [0xffe0b0, 0xffa850, 0xfff0d8]), 0.5);
  // Tag: dunkles Glas mit dem Zimmer leicht dahinter.
  const day = c.createLinearGradient(0, y, 0, y + h);
  day.addColorStop(0, css(mix(GLASS_TOP, room, 0.25)));
  day.addColorStop(1, css(mix(GLASS_BOTTOM, room, 0.18)));
  c.fillStyle = day;
  c.fillRect(x, y, w, h);
  // Nacht: Raum mit Deckenlicht (oben hell, nach unten wärmer und dunkler).
  const night = g.createRadialGradient(x + w * (0.3 + rng() * 0.4), y + h * 0.05, 0, x + w * 0.5, y + h * 0.3, h * 1.1);
  night.addColorStop(0, css(shade(lamp, tv ? 0.65 : 1)));
  night.addColorStop(0.5, css(shade(mix(lamp, room, 0.3), tv ? 0.45 : 0.72)));
  night.addColorStop(1, css(shade(mix(lamp, 0x402010, 0.5), tv ? 0.22 : 0.35)));
  g.fillStyle = night;
  g.fillRect(x, y, w, h);
  // Dinge im Zimmer: Regal, Bild, Pflanze, Lampenschirm, als dunkle Umrisse im Licht.
  const things = 1 + Math.floor(rng() * 3);
  for (let i = 0; i < things; i++) {
    const roll = rng();
    const tx = x + w * (0.1 + rng() * 0.6);
    if (roll < 0.35) {
      const sw = w * 0.3;
      const sh = h * (0.3 + rng() * 0.3);
      box(t, tx, y + h - sh, sw, sh, { color: 0x1c1610, glow: shade(lamp, 0.12), alpha: 0.9 });
    } else if (roll < 0.6) {
      box(t, tx, y + h * 0.25, w * 0.18, h * 0.16, { color: 0x30281c, glow: shade(lamp, 0.25) });
    } else if (roll < 0.85) {
      // Pflanze auf der Fensterbank.
      for (let k = 0; k < 6; k++) {
        blob(c, tx + (rng() - 0.5) * 0.18, y + h - 0.12 - rng() * 0.25, 0.08, 0.06, 0x1c2a18, 0.95);
        blob(g, tx + (rng() - 0.5) * 0.18, y + h - 0.12 - rng() * 0.25, 0.08, 0.06, 0x000000, 0.9);
      }
      box(t, tx - 0.06, y + h - 0.12, 0.12, 0.12, { color: 0x8a4a2a, glow: 0x000000 });
    } else {
      // Hängelampe.
      line(g, [tx, y, tx, y + h * 0.18], '#000', 0.01);
      blob(g, tx, y + h * 0.2, 0.12, 0.06, shade(lamp, 1.2), 0.9);
    }
  }
  if (tv) {
    // Der Fernseher selbst: ein heller Fleck, der Rest im Zimmer dunkel.
    blob(g, x + w * (0.3 + rng() * 0.4), y + h * 0.7, w * 0.45, h * 0.25, 0x9ac0ff, 0.5);
  }
  // Vorhänge an den Seiten: Stoff in Farbe, nachts durchscheinend.
  const curtain = pick(rng, [0xb8ae98, 0x8a3a30, 0x3a5070, 0xd8c8a0, 0x6a5a40, 0xe8e0d0]);
  const cw = w * (0.14 + rng() * 0.12);
  for (const cx of [x, x + w - cw]) {
    const fold = c.createLinearGradient(cx, 0, cx + cw, 0);
    fold.addColorStop(0, css(shade(curtain, 0.8)));
    fold.addColorStop(0.5, css(shade(curtain, 1.1)));
    fold.addColorStop(1, css(shade(curtain, 0.75)));
    c.fillStyle = fold;
    c.fillRect(cx, y, cw, h);
    box(t, cx, y, cw, h, { glow: shade(mix(curtain, lamp, 0.4), tv ? 0.15 : 0.32) });
  }
  // Glanz auf dem Glas bleibt auch bei Licht.
  c.save();
  c.globalAlpha = 0.07;
  c.fillStyle = '#fff';
  c.fillRect(x + w * 0.6, y, w * 0.12, h);
  c.restore();
  box(t, x, y, w, h, { rough: 0.06, bump: 0.5 });
}

/** Fensterrahmen mit Flügeln und Sprossen über das Glas, ohne Leuchten. style bestimmt die Teilung. */
function paintFrame(
  t: Layers,
  x: number,
  y: number,
  w: number,
  h: number,
  frame: Color,
  style: StyleId | 'shop',
): void {
  const bar = 0.055;
  const c = t.color;
  // Blendrahmen: außen dunkle Fuge, innen heller Rahmen mit leichtem Verlauf.
  const ring = (rx: number, ry: number, rw: number, rh: number, b: number) => {
    box(t, rx, ry, rw, b, { color: shade(frame, 1.04), glow: 0x000000, bump: 0.62, rough: 0.5 });
    box(t, rx, ry + rh - b, rw, b, { color: shade(frame, 0.9), glow: 0x000000, bump: 0.62, rough: 0.5 });
    box(t, rx, ry, b, rh, { color: shade(frame, 0.97), glow: 0x000000, bump: 0.62, rough: 0.5 });
    box(t, rx + rw - b, ry, b, rh, { color: shade(frame, 0.93), glow: 0x000000, bump: 0.62, rough: 0.5 });
  };
  ring(x, y, w, h, bar);
  const mullion = (mx: number) =>
    box(t, mx - bar / 2, y, bar, h, { color: frame, glow: 0x000000, bump: 0.62, rough: 0.5 });
  const transom = (ty: number) =>
    box(t, x, ty - bar / 2, w, bar, { color: frame, glow: 0x000000, bump: 0.62, rough: 0.5 });
  if (style === 'altbau') {
    transom(y + h * 0.28);
    mullion(x + w / 2);
    // Sprossen im Oberlicht.
    for (const f of [0.33, 0.66]) box(t, x + w * f - 0.012, y, 0.024, h * 0.28, { color: frame, glow: 0x000000 });
  } else if (style === 'fifties') {
    mullion(x + w * 0.64);
  } else if (style === 'klinker') {
    mullion(x + w / 2);
    transom(y + h * 0.3);
  } else if (style === 'modern') {
    mullion(x + w / 2);
  } else {
    mullion(x + w / 2);
  }
  // Schatten des Rahmens auf dem Glas (Tiefe).
  vshade(c, x + bar, y + bar, w - 2 * bar, 0.08, 0x000000, 0.35, 0);
  hshade(c, x + bar, y + bar, 0.05, h - 2 * bar, 0x000000, 0.25, 0);
}

function upperPainter(style: StyleId, v: StyleVariant, kind: WindowKind | 'wall'): Painter {
  return (t) => {
    const key = `${style}:${v.id}:${kind}`;
    const rng = keyedRandom(`upper:${key}`);
    paintWall(t, style, v, key);
    const { w, h } = t;
    if (style === 'altbau') {
      // Stockwerksgesims unten: heller Streifen mit Profil, Schatten darunter gehört zur Kachel tiefer.
      box(t, 0, h - 0.22, w, 0.22, { color: v.trim, bump: 0.7, rough: 0.85 });
      box(t, 0, h - 0.22, w, 0.03, { color: shade(v.trim, 1.06), bump: 0.75 });
      box(t, 0, h - 0.12, w, 0.025, { color: shade(v.trim, 0.82), bump: 0.6 });
      vshade(t.color, 0, 0, w, 0.12, 0x000000, 0.22, 0);
      noise(t.color, 0, h - 0.22, w, 0.22, 'grain', 0.3, 0.15);
    }
    if (kind === 'wall') return;
    const [o] = openingsFor(style, kind);
    if (style === 'altbau') {
      // Fasche aus Stuck um das Fenster, oben mit Verdachung, unten Brüstungsfeld.
      const f = 0.16;
      box(t, o.x - f, o.y - f, o.w + 2 * f, o.h + f, { color: v.trim, bump: 0.66, rough: 0.85 });
      box(t, o.x - f, o.y - f, o.w + 2 * f, 0.02, { color: shade(v.trim, 1.05) });
      box(t, o.x - f - 0.04, o.y - f - 0.08, 0.1, 0.18, { color: shade(v.trim, 0.96), bump: 0.7 });
      box(t, o.x + o.w + f - 0.06, o.y - f - 0.08, 0.1, 0.18, { color: shade(v.trim, 0.96), bump: 0.7 });
      const panelY = o.y + o.h + 0.1;
      box(t, o.x, panelY, o.w, 0.5, { color: shade(v.wall, 0.96), bump: 0.44 });
      box(t, o.x + 0.06, panelY + 0.06, o.w - 0.12, 0.38, { color: shade(v.trim, 0.97), bump: 0.58 });
      // Ornament in der Brüstung: zwei weiche Ranken.
      t.color.save();
      t.color.strokeStyle = css(shade(v.trim, 0.82));
      t.color.lineWidth = 0.018;
      t.color.beginPath();
      t.color.ellipse(o.x + o.w / 2, panelY + 0.25, o.w * 0.3, 0.1, 0, 0, Math.PI * 2);
      t.color.stroke();
      t.color.restore();
      noise(t.color, o.x - f, o.y - f, o.w + 2 * f, o.h + f, 'grain', 0.3, 0.12);
      drips(t, rng, o.x, o.y + o.h + 0.6, o.w, 0.6, 0.08);
    } else if (style === 'fifties') {
      box(t, o.x - 0.07, o.y - 0.07, o.w + 0.14, o.h + 0.07, { color: v.trim, bump: 0.6 });
      drips(t, rng, o.x, o.y + o.h + 0.05, o.w, 0.7, 0.1);
    } else if (style === 'klinker') {
      // Rollschicht über dem Fenster: hochkant gestellte Steine.
      for (let sx = o.x - 0.1; sx < o.x + o.w + 0.1; sx += 0.1) {
        box(t, sx + 0.006, o.y - 0.24, 0.088, 0.22, {
          color: shade(v.wall, 0.85 + rng() * 0.3),
          bump: 0.64,
          radius: 0.006,
        });
      }
      drips(t, rng, o.x, o.y + o.h + 0.06, o.w, 0.5, 0.08);
    } else {
      drips(t, rng, o.x, o.y + o.h, o.w, 0.9, 0.12);
    }
    // Im Glas: Rahmen außen, darin der Inhalt.
    box(t, o.x, o.y, o.w, o.h, { color: shade(v.frame, 0.6), bump: 0.5 });
    paintGlass(t, o.x + 0.055, o.y + 0.055, o.w - 0.11, o.h - 0.11, kind, key);
    if (kind !== 'blind') paintFrame(t, o.x, o.y, o.w, o.h, v.frame, style);
    else paintFrame(t, o.x, o.y, o.w, o.h, v.frame, 'shop');
    // Klimagerät oder Blumenkasten zeichnet die Geometrie; hier nur Schmutz in der Laibung.
    vshade(t.color, o.x, o.y, o.w, 0.25, 0x000000, 0.2, 0);
  };
}

/** Abschluss oben: Mansarde aus Schiefer mit Gaube (Altbau) oder ein Dachrand mit Blechabdeckung. */
function topPainter(style: StyleId, v: StyleVariant, lit: boolean): Painter {
  return (t) => {
    const rng = keyedRandom(`top:${style}:${v.id}:${lit}`);
    const { w, h } = t;
    if (STYLES[style].top === 'rim') {
      paintWall(t, style, v, `rim:${v.id}`);
      box(t, 0, 0, w, 0.12, { color: 0x6e7478, bump: 0.7, rough: 0.45 });
      vshade(t.color, 0, 0.12, w, 0.2, 0x000000, 0.35, 0);
      drips(t, rng, 0, 0.12, w, h - 0.12, 0.18);
      return;
    }
    // Schiefer in Schuppen: Reihen von 15 cm, jede zweite versetzt, unten gerundet.
    box(t, 0, 0, w, h, { color: shade(SLATE, 0.6), bump: 0.4, rough: 0.6 });
    const row = 0.15;
    const scale = 0.2;
    for (let y = 0, r = 0; y < h; y += row, r++) {
      for (let x = r % 2 === 0 ? 0 : -scale / 2; x < w; x += scale) {
        const tone = 0.85 + rng() * 0.3;
        box(t, x + 0.008, y, scale - 0.016, row + 0.03, {
          color: shade(mix(SLATE, 0x4a5058, rng() * 0.6), tone),
          bump: 0.55 + rng() * 0.08,
          rough: 0.45 + rng() * 0.2,
          radius: 0.05,
        });
      }
    }
    noise(t.color, 0, 0, w, h, 'cloud', 2, 0.2);
    // Traufgesims unten (Übergang zur Fassade) und Dachrinne.
    box(t, 0, h - 0.3, w, 0.3, { color: v.trim, bump: 0.7, rough: 0.8 });
    box(t, 0, h - 0.3, w, 0.06, { color: 0x6e7478, bump: 0.75, rough: 0.4 });
    // Gaube mit kleinem Giebel.
    const gw = 1.05;
    const gh = 1.375;
    const x = (w - gw) / 2;
    const y = 0.6;
    box(t, x - 0.14, y - 0.12, gw + 0.28, gh + 0.2, { color: v.trim, bump: 0.68, rough: 0.8 });
    t.color.fillStyle = css(shade(v.trim, 0.9));
    t.color.beginPath();
    t.color.moveTo(x - 0.2, y - 0.1);
    t.color.lineTo(x + gw / 2, y - 0.42);
    t.color.lineTo(x + gw + 0.2, y - 0.1);
    t.color.closePath();
    t.color.fill();
    vshade(t.color, x - 0.14, y + gh + 0.08, gw + 0.28, 0.25, 0x000000, 0.4, 0);
    paintGlass(t, x + 0.05, y + 0.05, gw - 0.1, gh - 0.1, lit ? 'lit' : 'dormer', `dormer:${v.id}:${lit}`);
    paintFrame(t, x, y, gw, gh, v.frame, 'klinker');
  };
}

// ------------------------------------------------------------------------------------------------ Straße: Tags, Plakate

/** Ein Tag mit der Dose: Umriss, Sprühnebel, ein paar Laufnasen. */
function tag(t: Layers, rng: () => number, x: number, y: number, size: number, maxWidth: number): void {
  const word = pick(rng, TAGS);
  const color = pick(rng, GRAFFITI);
  const outline = rng() < 0.6 ? shade(color, 0.3) : 0x101010;
  const c = t.color;
  c.save();
  c.translate(x, y);
  c.rotate((rng() - 0.5) * 0.25);
  // Farbe aus der Dose: nicht ganz deckend, mit dunklem Umriss und etwas Sprühnebel.
  c.globalAlpha = 0.82;
  text(t, word, 0, 0, size, mix(color, 0x707070, 0.2), {
    italic: true,
    weight: '900',
    maxWidth,
    stroke: { color: outline, width: size * 0.1 },
  });
  c.globalAlpha = 0.12;
  text(t, word, size * 0.04, size * 0.03, size * 1.04, color, {
    italic: true,
    weight: '900',
    maxWidth: maxWidth * 1.04,
  });
  c.restore();
  for (let i = 0; i < 3; i++) {
    const dx = x + (rng() - 0.5) * Math.min(maxWidth, size * word.length * 0.6);
    line(c, [dx, y, dx, y + size * (0.3 + rng() * 0.8)], css(color, 0.55), size * 0.025);
  }
}

/** Plakate übereinander geklebt, das obere leicht schief und an einer Ecke eingerissen. */
function posters(t: Layers, rng: () => number, x: number, y: number, w: number, h: number): void {
  const count = 1 + Math.floor(rng() * 3);
  for (let i = 0; i < count; i++) {
    const p = pick(rng, POSTERS);
    const px = x + i * w * 0.08 + (rng() - 0.5) * 0.05;
    const py = y + i * 0.05;
    const c = t.color;
    c.save();
    c.translate(px + w / 2, py + h / 2);
    c.rotate((rng() - 0.5) * 0.05);
    c.translate(-w / 2, -h / 2);
    box(t, 0, 0, w, h, { color: p.bg, rough: 0.95, bump: 0.53 });
    box(t, w * 0.08, h * 0.38, w * 0.84, h * 0.3, { color: mix(p.bg, p.fg, 0.25) });
    blob(c, w * 0.5, h * 0.53, w * 0.35, h * 0.12, p.fg, 0.35);
    c.restore();
    t.color.save();
    t.color.translate(px + w / 2, py);
    text(t, p.title, 0, h * 0.24, h * 0.11, p.fg, { maxWidth: w * 0.88, weight: '900' });
    text(t, p.sub, 0, h * 0.86, h * 0.055, p.fg, { maxWidth: w * 0.84 });
    t.color.restore();
    // Eingerissene Ecke: Wand scheint durch.
    if (rng() < 0.5) {
      c.save();
      c.fillStyle = css(mix(p.bg, 0x808070, 0.6), 0.8);
      c.beginPath();
      c.moveTo(px + w, py + h);
      c.lineTo(px + w - w * 0.25, py + h);
      c.lineTo(px + w, py + h - h * 0.18);
      c.closePath();
      c.fill();
      c.restore();
    }
  }
  noise(t.color, x, y, w * 1.2, h * 1.1, 'cloud', 1, 0.2);
}

/** Klingelbrett aus Edelstahl mit Namensschildern, Knöpfe leuchten schwach. */
function bellPanel(t: Layers, rng: () => number, x: number, y: number): void {
  const rows = 4 + Math.floor(rng() * 4);
  const pw = 0.16;
  const rowH = 0.05;
  box(t, x, y, pw, rows * rowH + 0.1, { color: 0xb8bcc0, bump: 0.65, rough: 0.35, radius: 0.01 });
  box(t, x + 0.035, y + 0.02, pw - 0.07, 0.05, { color: 0x30343a, bump: 0.45 });
  for (let i = 0; i < rows; i++) {
    const ry = y + 0.09 + i * rowH;
    box(t, x + 0.015, ry, 0.095, 0.034, { color: 0xf4f2ea, bump: 0.55 });
    text(t, pick(rng, BELL_NAMES), x + 0.062, ry + 0.026, 0.018, 0x202020, { maxWidth: 0.085, weight: 'normal' });
    t.color.fillStyle = css(0xd8d0b0);
    t.color.beginPath();
    t.color.arc(x + 0.132, ry + 0.017, 0.012, 0, Math.PI * 2);
    t.color.fill();
    t.glow.fillStyle = css(0x806020);
    t.glow.beginPath();
    t.glow.arc(x + 0.132, ry + 0.017, 0.012, 0, Math.PI * 2);
    t.glow.fill();
  }
}

/** Hausnummer als blaues Emailleschild mit weißer Ziffer und Rand (Kölner Art). */
function houseNumber(t: Layers, x: number, y: number, number: string): void {
  const w = 0.12 + number.length * 0.05;
  box(t, x, y, w, 0.15, { color: 0xf0f0ea, bump: 0.68, rough: 0.2, radius: 0.02 });
  box(t, x + 0.01, y + 0.01, w - 0.02, 0.13, { color: 0x1e4a8a, radius: 0.016 });
  text(t, number, x + w / 2, y + 0.122, 0.08, 0xffffff, { weight: 'bold' });
}

function groundPainter(style: StyleId, v: StyleVariant, kind: GroundKind): Painter {
  return (t) => {
    const key = `${style}:${v.id}:${kind}`;
    const rng = keyedRandom(`ground:${key}`);
    const { w, h } = t;
    paintWall(t, style, v, key);
    if (style === 'altbau') {
      // Sockelgeschoss: Putzquader mit tiefen waagerechten Fugen, oben ein Gesims.
      t.color.save();
      t.color.globalAlpha = 0.1;
      t.color.fillStyle = '#000';
      t.color.fillRect(0, 0, w, h);
      t.color.restore();
      for (let y = 0.6; y < h - 0.6; y += 0.38) {
        box(t, 0, y, w, 0.035, { color: shade(v.wall, 0.62), bump: 0.3 });
        box(t, 0, y + 0.035, w, 0.02, { color: shade(v.wall, 1.05) });
      }
      box(t, 0, 0, w, 0.25, { color: v.trim, bump: 0.72, rough: 0.85 });
      box(t, 0, 0.18, w, 0.03, { color: shade(v.trim, 0.8), bump: 0.6 });
      vshade(t.color, 0, 0.25, w, 0.2, 0x000000, 0.3, 0);
    }
    // Sockel aus Stein (Basalt beim Altbau), unten Straßendreck und Spritzwasser.
    const plinth = style === 'fifties' ? 0.7 : 0.55;
    const stone = style === 'altbau' ? BASALT : style === 'fifties' ? shade(v.trim, 0.72) : STONE;
    box(t, 0, h - plinth, w, plinth, { color: stone, bump: 0.56, rough: 0.82 });
    for (let x = 0; x < w; x += 0.5 + rng() * 0.3)
      box(t, x, h - plinth, 0.012, plinth, { color: shade(stone, 0.6), bump: 0.35 });
    box(t, 0, h - plinth, w, 0.04, { color: shade(stone, 1.2), bump: 0.66 });
    texture(t, 0, h - plinth, w, plinth, { grain: 0.25, cloud: 0.2, bump: 0.35, scale: 0.3, seed: rng() * 50 });
    vshade(t.color, 0, h - 0.9, w, 0.9, 0x18140e, 0, 0.32);
    noise(t.color, 0, h - 0.4, w, 0.4, 'speck', 0.4, 0.5);

    if (kind === 'gwall') {
      if (rng() < 0.6) posters(t, rng, 0.25 + rng() * 0.8, 0.9 + rng() * 0.3, 0.6, 0.85);
      if (rng() < 0.7) tag(t, rng, 0.6 + rng() * 1.8, h - 0.75 - rng() * 0.5, 0.3 + rng() * 0.2, 1.6);
      return;
    }
    const o = GROUND_OPENINGS[kind];
    if (kind === 'gdoor') {
      // Gewände, Tür mit Füllungen und Oberlicht, Stufe, Klingeln und Hausnummer.
      box(t, o.x - 0.16, o.y - 0.16, o.w + 0.32, o.h + 0.16, { color: v.trim, bump: 0.66, rough: 0.8 });
      noise(t.color, o.x - 0.16, o.y - 0.16, o.w + 0.32, o.h + 0.16, 'grain', 0.3, 0.15);
      const fan = 0.55;
      box(t, o.x, o.y, o.w, o.h, { color: shade(v.door, 0.7), bump: 0.5, rough: 0.6 });
      // Oberlicht mit warmem Licht aus dem Flur.
      paintGlass(t, o.x + 0.06, o.y + 0.06, o.w - 0.12, fan - 0.1, 'lit', `${key}:fan`);
      box(t, o.x + o.w / 2 - 0.02, o.y, 0.04, fan, { color: v.door, glow: 0x000000 });
      box(t, o.x, o.y + fan - 0.05, o.w, 0.06, { color: v.door, glow: 0x000000, bump: 0.62 });
      const leaf = { x: o.x + 0.05, y: o.y + fan, w: o.w - 0.1, h: o.h - fan };
      const doorGradient = t.color.createLinearGradient(leaf.x, 0, leaf.x + leaf.w, 0);
      doorGradient.addColorStop(0, css(shade(v.door, 1.08)));
      doorGradient.addColorStop(1, css(shade(v.door, 0.88)));
      box(t, leaf.x, leaf.y, leaf.w, leaf.h, { color: doorGradient, bump: 0.58, rough: 0.55 });
      if (rng() < 0.55) {
        // Glaseinsatz mit Gitter oben in der Tür.
        const gx = leaf.x + 0.14;
        const gy = leaf.y + 0.12;
        const gw = leaf.w - 0.28;
        const gh = leaf.h * 0.42;
        paintGlass(t, gx, gy, gw, gh, rng() < 0.6 ? 'lit' : 'win', `${key}:door`);
        for (let gx2 = gx + gw / 4; gx2 < gx + gw - 0.01; gx2 += gw / 4) {
          box(t, gx2 - 0.008, gy, 0.016, gh, { color: 0x1a1a1a, glow: 0x000000, bump: 0.62 });
        }
        box(t, gx, gy + gh / 2 - 0.008, gw, 0.016, { color: 0x1a1a1a, glow: 0x000000, bump: 0.62 });
      } else {
        box(t, leaf.x + 0.12, leaf.y + 0.12, leaf.w - 0.24, leaf.h * 0.4, { color: shade(v.door, 1.12), bump: 0.64 });
      }
      box(t, leaf.x + 0.12, leaf.y + leaf.h * 0.58, leaf.w - 0.24, leaf.h * 0.34, {
        color: shade(v.door, 1.1),
        bump: 0.64,
      });
      // Griff und Schloss.
      box(t, leaf.x + leaf.w - 0.14, leaf.y + leaf.h * 0.5, 0.03, 0.16, { color: 0xc8b070, bump: 0.8, rough: 0.3 });
      vshade(t.color, o.x, o.y, o.w, 0.3, 0x000000, 0.3, 0);
      // Stufe.
      box(t, o.x - 0.2, h - 0.06, o.w + 0.4, 0.06, { color: shade(STONE, 1.25), bump: 0.7 });
      bellPanel(t, rng, o.x + o.w + 0.24, o.y + 0.75);
      houseNumber(t, o.x - 0.42, o.y + 0.25, String(2 + Math.floor(rng() * 96)));
      if (rng() < 0.5) tag(t, rng, o.x + o.w + 0.5, h - 0.85, 0.22, 0.6);
      return;
    }
    if (kind === 'gwin') {
      box(t, o.x - 0.1, o.y - 0.1, o.w + 0.2, o.h + 0.1, { color: v.trim, bump: 0.64 });
      box(t, o.x, o.y, o.w, o.h, { color: shade(v.frame, 0.6) });
      paintGlass(
        t,
        o.x + 0.055,
        o.y + 0.055,
        o.w - 0.11,
        o.h - 0.11,
        rng() < 0.45 ? 'blind' : rng() < 0.5 ? 'winc' : 'win',
        key,
      );
      paintFrame(t, o.x, o.y, o.w, o.h, v.frame, style);
      if (rng() < 0.5) {
        // Gitter vor dem Fenster im Erdgeschoss.
        for (let gx = o.x + 0.12; gx < o.x + o.w; gx += 0.14) {
          box(t, gx, o.y + 0.04, 0.018, o.h - 0.08, { color: 0x222222, glow: 0x000000, bump: 0.7, rough: 0.5 });
        }
      }
      // Kellerfenster im Sockel.
      box(t, o.x + o.w * 0.25, h - 0.4, o.w * 0.5, 0.26, { color: 0x0e1012, bump: 0.3 });
      for (let gx = o.x + o.w * 0.28; gx < o.x + o.w * 0.75; gx += 0.06) {
        box(t, gx, h - 0.4, 0.012, 0.26, { color: 0x404040, bump: 0.55 });
      }
      if (rng() < 0.4) tag(t, rng, o.x + o.w / 2, h - 0.7, 0.2, 1);
      return;
    }
    // Tor einer Hofeinfahrt oder Garage: Rolltor oder Holztor, mit Tags.
    box(t, o.x - 0.1, o.y - 0.1, o.w + 0.2, o.h + 0.1, { color: shade(v.wall, 0.72), bump: 0.42 });
    if (rng() < 0.6) {
      for (let y = o.y; y < o.y + o.h; y += 0.08) {
        const gradient = t.color.createLinearGradient(0, y, 0, y + 0.08);
        gradient.addColorStop(0, '#9aa0a4');
        gradient.addColorStop(0.6, '#868c90');
        gradient.addColorStop(1, '#5a5f63');
        t.color.fillStyle = gradient;
        t.color.fillRect(o.x, y, o.w, 0.08);
        box(t, o.x, y + 0.07, o.w, 0.01, { bump: 0.4 });
      }
      box(t, o.x, o.y, o.w, o.h, { rough: 0.55 });
    } else {
      const wood = pick(rng, [0x5a3f2a, 0x3d5a45, 0x6a2a24]);
      box(t, o.x, o.y, o.w, o.h, { color: wood, bump: 0.55, rough: 0.7 });
      for (let x = o.x; x < o.x + o.w; x += 0.12) box(t, x, o.y, 0.012, o.h, { color: shade(wood, 0.6), bump: 0.4 });
      box(t, o.x + o.w / 2 - 0.01, o.y, 0.02, o.h, { color: shade(wood, 0.4), bump: 0.3 });
      noise(t.color, o.x, o.y, o.w, o.h, 'cloud', 1, 0.25);
    }
    noise(t.color, o.x, o.y, o.w, o.h, 'cloud', 1.5, 0.2);
    tag(t, rng, o.x + o.w / 2, o.y + o.h * 0.55, 0.42, o.w * 0.9);
    if (rng() < 0.6) tag(t, rng, o.x + o.w * 0.3, o.y + o.h * 0.85, 0.2, o.w * 0.4);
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
    night: false,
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

/** Flaschen in einem Regal: kleine Körper mit Hals und Glanz, in Farbe und Leuchten. */
function bottles(
  t: Layers,
  rng: () => number,
  x: number,
  y: number,
  w: number,
  open: boolean,
  lightness: number,
): void {
  for (let bx = x; bx < x + w - 0.04; bx += 0.045 + rng() * 0.02) {
    const color = pick(rng, [0x2a6a2a, 0x8a5a20, 0xd8d0c0, 0x2a4a8a, 0xc0281f, 0xf2d13a, 0x3a2a20, 0xe8e8e8]);
    const bh = 0.12 + rng() * 0.12;
    box(t, bx, y - bh, 0.035, bh, { color, radius: 0.008 });
    box(t, bx + 0.01, y - bh - 0.04, 0.015, 0.05, { color: shade(color, 0.8) });
    box(t, bx + 0.006, y - bh + 0.02, 0.006, bh * 0.6, { color: 0xffffff, alpha: 0.35 });
    if (open) box(t, bx, y - bh - 0.04, 0.035, bh + 0.04, { glow: shade(color, lightness) });
  }
}

function shopGlassPainter(shop: ShopDef, door: boolean): Painter {
  return (t) => {
    const rng = keyedRandom(`shop:${shop.id}:${door}`);
    const { w, h } = t;
    const c = t.color;
    const frame = shop.interior === 'pub' ? 0x3a2a1c : 0x2a2c30;
    box(t, 0, 0, w, h, { color: frame, bump: 0.6, rough: 0.45 });
    // Sockel unter der Scheibe.
    const sill = 0.5;
    box(t, 0, h - sill, w, sill, {
      color: shop.interior === 'pub' ? 0x4a3524 : shade(shop.bg, 0.5),
      bump: 0.58,
      rough: 0.6,
    });
    if (shop.interior === 'pub') {
      box(t, 0.1, h - sill + 0.08, w / 2 - 0.15, sill - 0.16, { color: 0x5a4030, bump: 0.64 });
      box(t, w / 2 + 0.05, h - sill + 0.08, w / 2 - 0.15, sill - 0.16, { color: 0x5a4030, bump: 0.64 });
    }
    vshade(c, 0, h - sill, w, sill, 0x000000, 0, 0.35);
    noise(c, 0, h - sill, w, sill, 'cloud', 1, 0.2);
    const o = SHOP_OPENING;
    const gx = o.x;
    const gy = o.y;
    const gw = o.w;
    const gh = o.h;
    const open = shop.night;
    const light = shop.spill;
    // Innenraum: am Tag gedämpft hinter Glas, nachts hell erleuchtet.
    const inside = mix(0x3a3e44, light, open ? 0.5 : 0.25);
    const room = c.createLinearGradient(0, gy, 0, gy + gh);
    room.addColorStop(0, css(shade(inside, 1.1)));
    room.addColorStop(1, css(shade(inside, 0.65)));
    c.fillStyle = room;
    c.fillRect(gx, gy, gw, gh);
    if (open) {
      const glow = t.glow.createLinearGradient(0, gy, 0, gy + gh);
      glow.addColorStop(0, css(shade(light, 0.85)));
      glow.addColorStop(1, css(shade(light, 0.45)));
      t.glow.fillStyle = glow;
      t.glow.fillRect(gx, gy, gw, gh);
    }
    const thing = (x: number, y: number, ww: number, hh: number, color: Color, lit = 0.4) =>
      box(t, x, y, ww, hh, { color, glow: open ? shade(mix(color, light, 0.5), lit) : undefined });
    if (shop.interior === 'kiosk') {
      // Regale voller Flaschen, Tüten und Hefte, vorn ein Tresen mit Süßkram.
      for (let row = 0; row < 4; row++) {
        const y = gy + 0.35 + row * 0.42;
        thing(gx, y, gw, 0.03, 0x5a4a3a, 0.2);
        bottles(t, rng, gx + 0.05, y, gw - 0.1, open, 0.5);
      }
      thing(gx + gw * 0.08, gy + gh - 0.55, gw * 0.5, 0.55, 0x6a5a48, 0.25);
      for (let i = 0; i < 10; i++) {
        thing(gx + gw * 0.1 + i * 0.13, gy + gh - 0.62, 0.1, 0.07, pick(rng, GRAFFITI), 0.6);
      }
    } else if (shop.interior === 'food') {
      // Tresen, Spieß oder Ofen, Preistafel mit Zeilen.
      thing(gx, gy + gh * 0.62, gw, gh * 0.38, 0x8a8e92, 0.35);
      box(t, gx, gy + gh * 0.62, gw, 0.04, { color: 0xd0d4d8, glow: open ? 0x606060 : undefined });
      const spit = gx + gw * 0.15;
      thing(spit, gy + gh * 0.18, 0.32, gh * 0.42, 0x8a4a2a, 0.55);
      blob(c, spit + 0.16, gy + gh * 0.38, 0.2, 0.3, 0xc07a3a, 0.6);
      if (open) blob(t.glow, spit + 0.16, gy + gh * 0.38, 0.3, 0.35, 0xff6a20, 0.7);
      const bx = gx + gw * 0.48;
      thing(bx, gy + 0.08, gw * 0.48, 0.62, 0x1c1c1c, 0.1);
      for (let i = 0; i < 6; i++) {
        box(t, bx + 0.06, gy + 0.16 + i * 0.09, gw * 0.3, 0.025, {
          color: 0xf4f0e0,
          glow: open ? 0xd0c8b0 : undefined,
        });
        box(t, bx + gw * 0.38, gy + 0.16 + i * 0.09, 0.08, 0.025, {
          color: 0xf2d13a,
          glow: open ? 0xd0b040 : undefined,
        });
      }
    } else if (shop.interior === 'pub') {
      // Butzenscheiben: Raster aus dunklem Holz, warmes Licht dahinter, Theke mit Zapfhahn.
      thing(gx, gy + gh * 0.55, gw, gh * 0.45, 0x4a3020, 0.3);
      bottles(t, rng, gx + 0.1, gy + gh * 0.4, gw - 0.2, open, 0.4);
      for (let x = gx; x < gx + gw; x += 0.24) box(t, x, gy, 0.02, gh, { color: 0x3a2a1c, glow: 0x000000, bump: 0.6 });
      for (let y = gy; y < gy + gh; y += 0.24) box(t, gx, y, gw, 0.02, { color: 0x3a2a1c, glow: 0x000000, bump: 0.6 });
      noise(c, gx, gy, gw, gh, 'cloud', 0.5, 0.25);
    } else if (shop.interior === 'neon') {
      // Abgeklebte Scheibe mit Leuchtrahmen und Leuchtschrift.
      box(t, gx, gy, gw, gh, { color: 0x14141a, glow: 0x000000 });
      c.save();
      c.strokeStyle = css(shop.fg);
      c.lineWidth = 0.03;
      roundRect(c, gx + 0.15, gy + 0.15, gw - 0.3, gh - 0.3, 0.08);
      c.stroke();
      c.restore();
      if (open) {
        t.glow.save();
        t.glow.strokeStyle = css(shop.fg);
        t.glow.lineWidth = 0.05;
        t.glow.shadowColor = css(shop.fg);
        t.glow.shadowBlur = 0.1;
        roundRect(t.glow, gx + 0.15, gy + 0.15, gw - 0.3, gh - 0.3, 0.08);
        t.glow.stroke();
        t.glow.restore();
      }
      const word = shop.id === 'wetten' ? 'LIVE' : shop.id === 'shisha' ? 'OPEN' : '24H';
      text(t, word, gx + gw / 2, gy + gh * 0.55, 0.36, shop.fg, { glow: open ? shop.fg : undefined, blur: 0.06 });
    } else {
      // Schlichtes Schaufenster: Auslage auf Podest, ein Plakat, Ware.
      thing(gx, gy + gh * 0.72, gw, gh * 0.28, mix(shop.bg, 0x202020, 0.4), 0.3);
      for (let i = 0; i < 4; i++) {
        const iw = 0.2 + rng() * 0.25;
        thing(gx + 0.15 + i * (gw / 4), gy + gh * 0.72 - iw, iw, iw, mix(shop.fg, pick(rng, GRAFFITI), 0.4), 0.5);
      }
      thing(gx + gw * 0.62, gy + gh * 0.15, 0.6, 0.85, mix(shop.fg, 0xf0f0f0, 0.3), 0.5);
      text(t, '%', gx + gw * 0.62 + 0.3, gy + gh * 0.15 + 0.55, 0.35, shop.bg);
    }
    if (!open) {
      // Geschlossen: Spiegelung der Straße statt Licht.
      c.save();
      c.globalAlpha = 0.18;
      const shine = c.createLinearGradient(gx, gy, gx + gw, gy + gh);
      shine.addColorStop(0, '#ffffff');
      shine.addColorStop(0.4, 'rgba(255,255,255,0)');
      shine.addColorStop(0.6, 'rgba(255,255,255,0.4)');
      shine.addColorStop(1, 'rgba(255,255,255,0)');
      c.fillStyle = shine;
      c.fillRect(gx, gy, gw, gh);
      c.restore();
    }
    box(t, gx, gy, gw, gh, { rough: 0.05, bump: 0.5 });
    // Rahmen und Pfosten.
    const bar = 0.06;
    box(t, gx, gy, gw, bar, { color: frame, glow: 0x000000, bump: 0.62 });
    box(t, gx, gy + gh - bar, gw, bar, { color: frame, glow: 0x000000, bump: 0.62 });
    if (door) {
      // Glastür in der Mitte mit Griffstange und „OFFEN“.
      const dw = 1.1;
      const dx = (w - dw) / 2;
      box(t, dx - bar, gy, bar, h - gy, { color: frame, glow: 0x000000, bump: 0.62 });
      box(t, dx + dw, gy, bar, h - gy, { color: frame, glow: 0x000000, bump: 0.62 });
      const doorRoom = c.createLinearGradient(0, gy, 0, h);
      doorRoom.addColorStop(0, css(shade(inside, 1.05)));
      doorRoom.addColorStop(1, css(shade(inside, 0.55)));
      c.fillStyle = doorRoom;
      c.fillRect(dx, gy + gh, dw, h - gy - gh);
      if (open) box(t, dx, gy + gh, dw, h - gy - gh, { glow: shade(light, 0.4) });
      box(t, dx + dw - 0.14, gy + gh * 0.45, 0.025, 0.6, { color: 0xd0d0d0, glow: 0x000000, bump: 0.8, rough: 0.25 });
      if (open) {
        box(t, dx + 0.2, gy + 0.25, 0.5, 0.17, { color: 0x101010, radius: 0.03 });
        text(t, 'OFFEN', dx + 0.45, gy + 0.385, 0.1, 0xff5040, { glow: 0xff5040, blur: 0.03 });
      }
    } else {
      box(t, w / 2 - bar / 2, gy, bar, gh, { color: frame, glow: 0x000000, bump: 0.62 });
    }
    // Aufkleber und Öffnungszeiten an der Scheibe.
    box(t, gx + 0.12, gy + gh - 0.45, 0.18, 0.24, { color: 0xf0f0ea, glow: 0x000000, alpha: 0.9 });
    for (let i = 0; i < 5; i++) box(t, gx + 0.14, gy + gh - 0.42 + i * 0.04, 0.14, 0.012, { color: 0x404040 });
  };
}

function shopSignPainter(shop: ShopDef): Painter {
  return (t) => {
    const { w, h } = t;
    const c = t.color;
    if (shop.light === 'box') {
      // Leuchtkasten: Kunststoff mit Verlauf, Alurahmen, das ganze Schild leuchtet, die Schrift bleibt kräftig.
      const gradient = c.createLinearGradient(0, 0, 0, h);
      gradient.addColorStop(0, css(shade(shop.bg, 1.12)));
      gradient.addColorStop(1, css(shade(shop.bg, 0.86)));
      box(t, 0, 0, w, h, { color: gradient, bump: 0.6, rough: 0.35 });
      box(t, 0, 0, w, 0.05, { color: 0x9aa0a6, bump: 0.7, rough: 0.3 });
      box(t, 0, h - 0.05, w, 0.05, { color: 0x6a7076, bump: 0.7, rough: 0.3 });
      if (shop.night) box(t, 0.05, 0.05, w - 0.1, h - 0.1, { glow: shade(shop.bg, 0.75) });
      text(t, shop.sign, w / 2, h * 0.7, h * 0.42, shop.fg, {
        maxWidth: w - 0.4,
        glow: shop.night ? shade(shop.fg, 0.95) : undefined,
        bump: 0.65,
      });
      return;
    }
    // Neon: dunkles Brett, die Schrift leuchtet mit weichem Schein.
    box(t, 0, 0, w, h, { color: shop.bg, bump: 0.55, rough: 0.5 });
    noise(c, 0, 0, w, h, 'cloud', 1, 0.15);
    text(t, shop.sign, w / 2, h * 0.7, h * 0.4, mix(shop.fg, 0xffffff, 0.3), {
      maxWidth: w - 0.4,
      font: SERIF_FONT,
      glow: shop.night ? shop.fg : undefined,
      blur: 0.05,
      bump: 0.7,
    });
  };
}

// ------------------------------------------------------------------------------------------------ Liste

/** Alle Kacheln des Fassaden-Atlas. */
export function facadeTiles(): TileDef[] {
  const defs: TileDef[] = [];
  for (const style of Object.values(STYLES)) {
    for (const v of style.variants) {
      for (const kind of ['wall', ...WINDOW_KINDS] as const) {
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
  // Rollgitter vor geschlossenen Läden (Läden mit Innenraum, world/interiors/layer.ts): graue Lamellen mit Schloss.
  defs.push({
    id: 'shutter',
    w: GROUND_BAY,
    h: SHOP_HEIGHT,
    paint: (t) => {
      const slat = 0.075;
      for (let y = 0, i = 0; y < t.h; y += slat, i++) {
        const lit = i % 2 === 0;
        box(t, 0, y, t.w, slat, {
          color: lit ? 0x7c8086 : 0x686c72,
          bump: lit ? 0.6 : 0.4,
          rough: 0.5,
          glow: 0x000000,
        });
        box(t, 0, y + slat - 0.012, t.w, 0.012, { color: 0x3a3c40, bump: 0.2, rough: 0.7, glow: 0x000000 });
      }
      // Schloss und Griff unten, ein Streifen Dreck am Sockel.
      box(t, t.w / 2 - 0.09, t.h - 0.42, 0.18, 0.1, { color: 0x2c2e32, bump: 0.7, rough: 0.4, glow: 0x000000 });
      box(t, 0, t.h - 0.08, t.w, 0.08, { color: 0x56595e, bump: 0.55, rough: 0.6, glow: 0x000000 });
    },
  });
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
  FIREWALL_COLORS.forEach((color, i) => {
    defs.push({ id: `firewall:${i}`, w: FIREWALL_W, h: FIREWALL_H, paint: firewallPainter(color, i) });
  });
  // Einfarbige Flächen für Bauteile ohne Muster (Laibungen, Gesimse, Brandwände, Markisen): ein kleines Feld je Farbe,
  // mit etwas Körnung, damit auch glatte Teile nicht wie Plastik wirken.
  const flat = (id: string, color: Color, glow?: Color, rough = 0.85) => {
    defs.push({
      id,
      w: 0.25,
      h: 0.25,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color, rough, glow: glow ?? 0x000000 });
      },
    });
  };
  for (const [id, color] of Object.entries(FLAT_COLORS))
    flat(`flat:${id}`, color, undefined, id === 'metal' ? 0.4 : 0.85);
  for (const style of Object.values(STYLES)) {
    for (const v of style.variants) {
      flat(tileId(style.id, v.id, 'flatwall'), shade(v.wall, 0.94));
      flat(tileId(style.id, v.id, 'flattrim'), v.trim);
      flat(tileId(style.id, v.id, 'reveal'), style.id === 'altbau' ? shade(v.trim, 0.9) : shade(v.wall, 0.86));
      flat(tileId(style.id, v.id, 'flatdoor'), v.door);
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
  // Markisenstoff: Streifen in Ladenfarbe und Weiß.
  for (const shop of SHOPS) {
    defs.push({
      id: `awning:${shop.id}`,
      w: 1,
      h: 0.5,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: shop.bg, rough: 0.9, bump: 0.5 });
        for (let x = 0.125; x < t.w; x += 0.25) box(t, x, 0, 0.125, t.h, { color: mix(shop.bg, 0xf0ece0, 0.8) });
        noise(t.color, 0, 0, t.w, t.h, 'grain', 0.2, 0.2);
      },
    });
  }
  return defs;
}

/** Dachflächen aus Ziegeln für geneigte Dächer (Fünfziger, Klinker). */
export const ROOF_COLORS = { clay: 0x8f4f3c, dark: 0x3c3e44, brown: 0x62463a } as const;
export const ROOF_TILE_WIDTH = 2;
export const ROOF_TILE_HEIGHT = 3;

function roofPainter(color: Color, id: string): Painter {
  return (t) => {
    const rng = keyedRandom(`roof:${id}`);
    const { w, h } = t;
    box(t, 0, 0, w, h, { color: shade(color, 0.55), bump: 0.35, rough: 0.75 });
    const row = 0.32;
    const pan = 0.22;
    for (let y = 0; y < h; y += row) {
      for (let x = 0; x < w; x += pan) {
        // Jede Pfanne gewölbt: Verlauf quer, unten Schattenkante auf der Reihe darunter.
        const tone = 0.86 + rng() * 0.26;
        const base = rng() < 0.08 ? mix(color, 0x2a2a20, 0.4) : color;
        const g = t.color.createLinearGradient(x, 0, x + pan, 0);
        g.addColorStop(0, css(shade(base, tone * 0.8)));
        g.addColorStop(0.4, css(shade(base, tone * 1.15)));
        g.addColorStop(1, css(shade(base, tone * 0.7)));
        box(t, x + 0.006, y, pan - 0.012, row + 0.02, { color: g, radius: 0.03 });
        const b = t.bump.createLinearGradient(x, 0, x + pan, 0);
        b.addColorStop(0, gray(0.45));
        b.addColorStop(0.45, gray(0.68));
        b.addColorStop(1, gray(0.45));
        t.bump.fillStyle = b;
        t.bump.fillRect(x, y, pan, row);
      }
      vshade(t.color, 0, y, w, 0.06, 0x000000, 0.4, 0);
    }
    noise(t.color, 0, 0, w, h, 'cloud', 2, 0.25);
    // Moos und Flechten am unteren Rand.
    for (let i = 0; i < 6; i++) blob(t.color, rng() * w, h - rng() * 1.2, 0.2, 0.1, 0x4a5a30, 0.25);
    // First oben und Regenrinne unten.
    box(t, 0, 0, w, 0.12, { color: shade(color, 0.6), bump: 0.7 });
    box(t, 0, h - 0.12, w, 0.12, { color: 0x6a7076, bump: 0.7, rough: 0.4 });
  };
}

/**
 * Brandwände: Putz oder Backstein ohne Fenster, mit Geschichte. Vier Farben, jede Kachel 4 × 12 m (Boden unten). Zu
 * sehen sind Wasserstreifen unter Rinnen und Simsen, Risse, abgeplatzter Putz mit blankem Backstein, der Umriss
 * eines abgerissenen Nachbarhauses (Dachschräge und Schornsteinruß), verblasste Werbung ohne Schrift und Flecken
 * vom Efeu. Die Häuser legen sie nach der Höhe über dem Gehweg an (Streifen von 4 m Breite).
 */
export const FIREWALL_COLORS = [0xcfc4a8, 0xbfa57a, 0x9aa0a2, 0x8a5240] as const;
export const FIREWALL_W = 4;
export const FIREWALL_H = 12;

function firewallPainter(color: Color, index: number): Painter {
  return (t) => {
    const rng = keyedRandom(`firewall:${index}`);
    const { w, h } = t;
    const brick = index === 3;
    if (brick) {
      const course = 0.1;
      const stone = 0.3;
      const joint = 0.014;
      box(t, 0, 0, w, h, { color: mix(shade(color, 0.55), 0x8a8478, 0.45), bump: 0.36, rough: 0.95 });
      for (let y = 0, row = 0; y < h; y += course, row++) {
        for (let x = row % 2 === 0 ? 0 : -stone / 2; x < w; x += stone) {
          const tone = 0.82 + rng() * 0.3;
          box(t, x + joint / 2, y + joint / 2, stone - joint, course - joint, {
            color: shade(rng() < 0.12 ? mix(color, 0x2a1a14, 0.35) : color, tone),
            bump: 0.6 + rng() * 0.06,
            rough: 0.8 + rng() * 0.1,
            radius: 0.008,
          });
        }
      }
    } else {
      box(t, 0, 0, w, h, { color, bump: 0.5, rough: 0.93 });
      texture(t, 0, 0, w, h, { grain: 0.18, cloud: 0.3, bump: 0.42, scale: 0.4, seed: index * 7 });
      // Abgeplatzter Putz: unregelmäßige Fenster in den Backstein darunter.
      for (let i = 0; i < 3; i++) {
        const px = rng() * (w - 1);
        const py = rng() * (h - 2.5);
        const pw = 0.5 + rng() * 0.9;
        const ph = 0.4 + rng() * 0.9;
        box(t, px, py, pw, ph, { color: mix(0x8a4a3a, color, 0.25), bump: 0.3, rough: 0.9 });
        for (let by = py; by < py + ph; by += 0.1) {
          for (let bx = px + ((by * 10) % 2 === 0 ? 0 : 0.15); bx < px + pw; bx += 0.3) {
            box(t, bx + 0.01, by + 0.01, Math.min(0.28, px + pw - bx), 0.08, {
              color: shade(mix(0x8a4a3a, 0xb8683f, rng() * 0.4), 0.8 + rng() * 0.3),
              bump: 0.6,
            });
          }
        }
        // Putzkante um die Fehlstelle.
        box(t, px - 0.03, py - 0.03, pw + 0.06, 0.03, { color: shade(color, 0.8), bump: 0.7 });
        box(t, px - 0.03, py + ph, pw + 0.06, 0.03, { color: shade(color, 1.1), bump: 0.7 });
      }
    }
    // Umriss eines abgerissenen Nachbarhauses: Dachschräge, Ruß vom Schornstein.
    const ground = h;
    const roofY = ground - 5.5 - rng() * 2.5;
    t.color.save();
    t.color.fillStyle = css(shade(color, 0.78), 0.28);
    t.color.beginPath();
    t.color.moveTo(0, roofY + 1.4);
    t.color.lineTo(w * 0.5, roofY);
    t.color.lineTo(w, roofY + 1.4);
    t.color.lineTo(w, ground);
    t.color.lineTo(0, ground);
    t.color.closePath();
    t.color.fill();
    t.color.restore();
    vshade(t.color, w * 0.55, roofY, 0.35, 2.6, 0x1c1a18, 0.28, 0);
    // Verblasste Werbung: Rechteck mit Streifen, keine Schrift.
    const ax = 0.6 + rng() * 1.2;
    const ay = ground - 7 - rng() * 2;
    const ad = [0xb8402a, 0x2a5a8a, 0xd8b030][index % 3];
    box(t, ax, ay, 1.9, 1.3, { color: mix(color, ad, 0.4), bump: 0.52, rough: 0.9, alpha: 0.5 });
    for (let k = 0; k < 4; k++)
      box(t, ax + 0.15, ay + 0.15 + k * 0.28, 1.6 - k * 0.2, 0.12, { color: mix(color, 0xf2f2e8, 0.5), alpha: 0.35 });
    // Wasserstreifen und Flecken.
    for (let i = 0; i < 9; i++) {
      const x = rng() * w;
      vshade(
        t.color,
        x,
        rng() * h * 0.8,
        0.06 + rng() * 0.2,
        h * (0.12 + rng() * 0.3),
        0x1c1812,
        0.14 + rng() * 0.16,
        0,
      );
    }
    for (let i = 0; i < 6; i++)
      blob(
        t.color,
        rng() * w,
        rng() * h,
        0.4 + rng() * 0.9,
        0.3 + rng() * 0.8,
        rng() < 0.6 ? 0x3a3428 : 0xf0efe4,
        0.08,
      );
    for (let i = 0; i < 4; i++) crack(t, rng, rng() * w, rng() * h * 0.8, 0.6 + rng() * 1.4, shade(color, 0.4));
    // Efeu unten.
    if (index % 2 === 0)
      for (let i = 0; i < 14; i++) blob(t.color, rng() * w, ground - rng() * 2.2, 0.3, 0.25, 0x3a5a2a, 0.45);
    vshade(t.color, 0, ground - 1.2, w, 1.2, 0x16140e, 0, 0.4);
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
  glass: 0x1c2730,
  zinc: 0x8a9096,
} as const;
