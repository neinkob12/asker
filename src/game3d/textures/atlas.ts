// Textur-Atlas des 3D-Spiels: alle Fassaden-Kacheln in einem Bild, dazu ein zweites Bild gleicher Aufteilung für das
// Leuchten bei Nacht (Fenster, Schilder). Ein Material für alle Häuser heißt: wenige Draw Calls.
//
// Die Aufteilung wird einmal für 16 Pixel pro Meter gerechnet. Andere Pixelgrößen (32) sind dasselbe Bild in doppelter
// Auflösung: Jede Kachel liegt an derselben Stelle, die UVs der Geometrie bleiben gültig. Jede Kachel bekommt einen
// Rand aus wiederholten Randpixeln, damit in der Ferne (Mipmaps) keine Nachbarkachel hineinblutet.

import {
  CanvasTexture,
  LinearMipmapLinearFilter,
  NearestFilter,
  RepeatWrapping,
  SRGBColorSpace,
  type Texture,
} from 'three';
import { PixelCanvas } from './pixels';

/** Pixel pro Meter der Grundaufteilung. Kachelgrößen müssen Vielfache von 1/16 m sein. */
export const BASE_DENSITY = 16;
/** Rand um jede Kachel in Pixeln der Grundaufteilung. */
const GUTTER = 4;
const ATLAS_WIDTH = 1024;

export interface TileDef {
  id: string;
  /** Größe in Metern (Vielfache von 1/16 m). */
  w: number;
  h: number;
  /**
   * Malt die Kachel: color ist die Farbe, glow das Leuchten bei Nacht (schwarz = leuchtet nicht). d = Pixel pro Meter.
   * Beide Leinwände sind w × d mal h × d Pixel groß.
   */
  paint(color: PixelCanvas, glow: PixelCanvas, d: number): void;
}

export interface AtlasTile {
  u0: number;
  v0: number;
  u1: number;
  v1: number;
  /** Größe in Metern. */
  w: number;
  h: number;
}

interface Slot {
  def: TileDef;
  /** Lage in Pixeln der Grundaufteilung (ohne Rand). */
  x: number;
  y: number;
  pw: number;
  ph: number;
}

export interface Atlas {
  /** Aktuelle Texturen. Nach setDensity sind es neue: Materialien über onChange nachziehen. */
  color: Texture;
  glow: Texture;
  density: number;
  tile(id: string): AtlasTile;
  has(id: string): boolean;
  /** Malt den Atlas mit anderer Pixelgröße neu (16 oder 32). */
  setDensity(density: number): void;
  onChange(listener: () => void): void;
}

function pixelTexture(canvas: HTMLCanvasElement): CanvasTexture {
  const texture = new CanvasTexture(canvas);
  texture.magFilter = NearestFilter;
  texture.minFilter = LinearMipmapLinearFilter;
  texture.colorSpace = SRGBColorSpace;
  texture.anisotropy = 8;
  return texture;
}

/** Kopiert eine Kachel samt Rand aus wiederholten Randpixeln in den Atlas. */
function blitWithGutter(target: PixelCanvas, src: PixelCanvas, x: number, y: number, gutter: number): void {
  for (let dy = -gutter; dy < src.h + gutter; dy++) {
    const sy = Math.min(src.h - 1, Math.max(0, dy));
    for (let dx = -gutter; dx < src.w + gutter; dx++) {
      const sx = Math.min(src.w - 1, Math.max(0, dx));
      const s = (sy * src.w + sx) * 4;
      const tx = x + dx;
      const ty = y + dy;
      if (tx < 0 || ty < 0 || tx >= target.w || ty >= target.h) continue;
      const t = (ty * target.w + tx) * 4;
      target.data[t] = src.data[s];
      target.data[t + 1] = src.data[s + 1];
      target.data[t + 2] = src.data[s + 2];
      target.data[t + 3] = 255;
    }
  }
}

export function buildAtlas(defs: readonly TileDef[], density = BASE_DENSITY): Atlas {
  // Regal-Packung: hohe Kacheln zuerst, Zeile für Zeile.
  const sorted = [...defs].sort((a, b) => b.h - a.h || b.w - a.w);
  const slots = new Map<string, Slot>();
  let x = GUTTER;
  let y = GUTTER;
  let rowHeight = 0;
  for (const def of sorted) {
    const pw = Math.round(def.w * BASE_DENSITY);
    const ph = Math.round(def.h * BASE_DENSITY);
    if (Math.abs(pw - def.w * BASE_DENSITY) > 1e-6 || Math.abs(ph - def.h * BASE_DENSITY) > 1e-6) {
      throw new Error(`Kachel ${def.id}: Größe muss ein Vielfaches von 1/${BASE_DENSITY} m sein.`);
    }
    if (pw + 2 * GUTTER > ATLAS_WIDTH) throw new Error(`Kachel ${def.id} ist breiter als der Atlas.`);
    if (x + pw + GUTTER > ATLAS_WIDTH) {
      x = GUTTER;
      y += rowHeight + 2 * GUTTER;
      rowHeight = 0;
    }
    if (slots.has(def.id)) throw new Error(`Kachel ${def.id} gibt es doppelt.`);
    slots.set(def.id, { def, x, y, pw, ph });
    x += pw + 2 * GUTTER;
    rowHeight = Math.max(rowHeight, ph);
  }
  const used = y + rowHeight + GUTTER;
  let atlasHeight = 64;
  while (atlasHeight < used) atlasHeight *= 2;

  const listeners: Array<() => void> = [];
  const paintAll = (d: number): { color: CanvasTexture; glow: CanvasTexture } => {
    const scale = d / BASE_DENSITY;
    const color = new PixelCanvas(ATLAS_WIDTH * scale, atlasHeight * scale);
    const glow = new PixelCanvas(ATLAS_WIDTH * scale, atlasHeight * scale);
    color.fill(0x808080);
    glow.fill(0x000000);
    for (const slot of slots.values()) {
      const tileColor = new PixelCanvas(slot.pw * scale, slot.ph * scale);
      const tileGlow = new PixelCanvas(slot.pw * scale, slot.ph * scale);
      tileColor.fill(0x808080);
      tileGlow.fill(0x000000);
      slot.def.paint(tileColor, tileGlow, d);
      blitWithGutter(color, tileColor, slot.x * scale, slot.y * scale, GUTTER * scale);
      blitWithGutter(glow, tileGlow, slot.x * scale, slot.y * scale, GUTTER * scale);
    }
    return { color: pixelTexture(color.toCanvas()), glow: pixelTexture(glow.toCanvas()) };
  };

  const first = paintAll(density);
  const atlas: Atlas = {
    color: first.color,
    glow: first.glow,
    density,
    tile(id) {
      const slot = slots.get(id);
      if (!slot) throw new Error(`Kachel ${id} fehlt im Atlas.`);
      return {
        u0: slot.x / ATLAS_WIDTH,
        u1: (slot.x + slot.pw) / ATLAS_WIDTH,
        v1: 1 - slot.y / atlasHeight,
        v0: 1 - (slot.y + slot.ph) / atlasHeight,
        w: slot.def.w,
        h: slot.def.h,
      };
    },
    has: (id) => slots.has(id),
    setDensity(next) {
      if (next === atlas.density) return;
      const old = { color: atlas.color, glow: atlas.glow };
      const painted = paintAll(next);
      atlas.color = painted.color;
      atlas.glow = painted.glow;
      atlas.density = next;
      for (const listener of listeners) listener();
      old.color.dispose();
      old.glow.dispose();
    },
    onChange: (listener) => {
      listeners.push(listener);
    },
  };
  return atlas;
}

/**
 * Textur, die sich wiederholt (Asphalt, Gehweg, Dach): size Meter Kantenlänge, die Geometrie rechnet ihre UVs in
 * Metern geteilt durch size.
 */
export function repeatTexture(
  size: number,
  density: number,
  paint: (canvas: PixelCanvas, d: number) => void,
): CanvasTexture {
  const canvas = new PixelCanvas(Math.round(size * density), Math.round(size * density));
  paint(canvas, density);
  const texture = pixelTexture(canvas.toCanvas());
  texture.wrapS = RepeatWrapping;
  texture.wrapT = RepeatWrapping;
  return texture;
}
