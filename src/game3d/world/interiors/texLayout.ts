// Lage der Bilder im Atlas der Innenräume: ein Bogen von 1024 × 1024 Pixeln aus Zellen von 128 Pixeln. Reine Daten ohne
// Canvas, damit die Baukasten-Rechnung sie ohne Browser kennt; gemalt wird in atlas.ts.

export const CELL = 128;
export const ATLAS_SIZE = 1024;
/** Höhe des Bogens (zwei Quadrate; die Stücke füllen etwas mehr als 8 Zeilen). */
export const ATLAS_HEIGHT = 2048;
const COLS = ATLAS_SIZE / CELL;

/** Name, Breite und Höhe in Zellen. Muster („tile“) füllen ihre Zelle nahtlos, ein Muster deckt einen Meter. */
export const TEXTURES = [
  ['plain', 1, 1],
  // Muster für Böden, Wände, Decken (1 m je Zelle)
  ['floorLino', 1, 1],
  ['floorWood', 1, 1],
  ['floorCheck', 1, 1],
  ['floorConcrete', 1, 1],
  ['floorTerra', 1, 1],
  ['floorRubber', 1, 1],
  ['wallPlaster', 1, 1],
  ['wallTiles', 1, 1],
  ['wallBrick', 1, 1],
  ['wallPanel', 1, 1],
  ['ceiling', 1, 1],
  ['ceilingBeams', 1, 1],
  // Waren
  ['magazines', 1, 1],
  ['candy', 1, 1],
  ['bagStripes', 1, 1],
  ['canStripes', 1, 1],
  ['boxes', 1, 1],
  ['fridgeDrinks', 1, 1],
  ['shelfGoods', 1, 1],
  ['lotto', 1, 1],
  ['bottlesBack', 2, 1],
  ['breadRack', 1, 1],
  ['pastry', 1, 1],
  ['soapBoxes', 1, 1],
  // Geräte
  ['washerFront', 1, 1],
  ['dryerFront', 1, 1],
  ['arcade', 1, 2],
  ['dartboard', 1, 1],
  ['mirror', 2, 1],
  ['keg', 1, 1],
  ['register', 1, 1],
  // Tafeln und Schilder
  ['menuSnack', 2, 2],
  ['menuBakery', 2, 2],
  ['priceSpaeti', 2, 1],
  ['drinksPub', 2, 2],
  ['signOpen', 2, 1],
  ['signClosed', 2, 1],
  ['signBeer', 2, 1],
  ['signWash', 2, 1],
  ['signPrivate', 1, 1],
  ['signToilet', 1, 1],
  ['posterA', 1, 2],
  ['posterB', 1, 2],
  ['posterC', 1, 2],
  ['washRules', 1, 1],
  ['clock', 1, 1],
  ['sticker', 1, 1],
] as const;

export type TexName = (typeof TEXTURES)[number][0];

export interface TexRect {
  /** Pixel im Bogen. */
  x: number;
  y: number;
  w: number;
  h: number;
  /** UV-Rechteck (v nach unten wie im Canvas, flipY der Textur dreht es später). */
  u0: number;
  v0: number;
  u1: number;
  v1: number;
}

const rects = new Map<TexName, TexRect>();
{
  // Einfaches Regalpacken: in Zeilen von links nach rechts, die Zeilenhöhe ist das höchste Stück der Zeile.
  let col = 0;
  let row = 0;
  let rowHeight = 1;
  for (const [name, cw, ch] of TEXTURES) {
    if (col + cw > COLS) {
      col = 0;
      row += rowHeight;
      rowHeight = 1;
    }
    rowHeight = Math.max(rowHeight, ch);
    const x = col * CELL;
    const y = row * CELL;
    const w = cw * CELL;
    const h = ch * CELL;
    // Einen halben Pixel nach innen, damit der Nachbar nicht durchscheint.
    const e = 1.5;
    rects.set(name, {
      x,
      y,
      w,
      h,
      u0: (x + e) / ATLAS_SIZE,
      v0: 1 - (y + h - e) / ATLAS_HEIGHT,
      u1: (x + w - e) / ATLAS_SIZE,
      v1: 1 - (y + e) / ATLAS_HEIGHT,
    });
    col += cw;
  }
}

export function texRect(name: TexName): TexRect {
  const rect = rects.get(name);
  if (!rect) throw new Error(`Unbekannte Innenraum-Textur: ${name}`);
  return rect;
}

/** Wie viele Zeilen der Bogen belegt (zur Kontrolle, dass alles hineinpasst). */
export function atlasRows(): number {
  let bottom = 0;
  for (const rect of rects.values()) bottom = Math.max(bottom, rect.y + rect.h);
  return bottom / CELL;
}
