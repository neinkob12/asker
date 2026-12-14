// Textur-Atlas des 3D-Spiels: alle Fassaden-Kacheln in einem Bild, dazu Bilder gleicher Aufteilung für das Leuchten
// bei Nacht (Fenster, Schilder), die Normalen (Fugen, Stuck, Klinker) und die Rauheit (Glas glänzt, Putz nicht). Ein
// Material für alle Häuser heißt: wenige Draw Calls.
//
// Die Aufteilung wird einmal in Metern gerechnet (Raster 1/16 m). Die Texturqualität legt nur fest, wie viele Pixel
// ein Meter bekommt (32 oder 64): Jede Kachel liegt an derselben Stelle, die UVs der Geometrie bleiben gültig. Leuchten
// und Rauheit haben die halbe Auflösung (weiche Flächen), Farbe und Normalen die volle. Jede Kachel bekommt einen Rand
// aus gestreckten Randpixeln, damit in der Ferne (Mipmaps) keine Nachbarkachel hineinblutet.

import type { CanvasTexture } from 'three';
import { bumpToNormal, type Ctx, gray, makeCanvas, type SurfacePainter, smoothTexture } from './canvas';

/** Raster der Aufteilung: Kachelgrößen sind Vielfache von 1/16 m. */
export const GRID = 16;
/** Rand um jede Kachel in Metern. */
const GUTTER = 0.25;
/** Breite des Atlas in Metern. */
const ATLAS_METERS = 64;

/** Texturqualität: Pixel pro Meter an den Fassaden. */
export type TextureQuality = 'medium' | 'high';
export const QUALITY_DENSITY: Record<TextureQuality, number> = { medium: 32, high: 64 };

export interface TileDef {
  id: string;
  /** Größe in Metern (Vielfache von 1/16 m). */
  w: number;
  h: number;
  /** Malt die Kachel in Metern (0, 0 = links oben), auf allen vier Schichten. */
  paint: SurfacePainter;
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
  /** Lage in Metern (ohne Rand). */
  x: number;
  y: number;
}

export interface AtlasTextures {
  color: CanvasTexture;
  glow: CanvasTexture;
  normal: CanvasTexture;
  rough: CanvasTexture;
}

export interface Atlas extends AtlasTextures {
  quality: TextureQuality;
  tile(id: string): AtlasTile;
  has(id: string): boolean;
  /** Malt den Atlas in anderer Auflösung neu. Materialien über onChange nachziehen. */
  setQuality(quality: TextureQuality): void;
  onChange(listener: () => void): void;
  dispose(): void;
}

/** Streckt die Randpixel einer Kachel in den Rand hinaus (oben, unten, links, rechts und die Ecken). */
function fillGutter(ctx: Ctx, x: number, y: number, w: number, h: number, g: number): void {
  const c = ctx.canvas;
  ctx.save();
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(c, x, y, w, 1, x, y - g, w, g);
  ctx.drawImage(c, x, y + h - 1, w, 1, x, y + h, w, g);
  ctx.drawImage(c, x, y - g, 1, h + 2 * g, x - g, y - g, g, h + 2 * g);
  ctx.drawImage(c, x + w - 1, y - g, 1, h + 2 * g, x + w, y - g, g, h + 2 * g);
  ctx.restore();
}

export function buildAtlas(defs: readonly TileDef[], quality: TextureQuality = 'high'): Atlas {
  // Regal-Packung: hohe Kacheln zuerst, Zeile für Zeile.
  const sorted = [...defs].sort((a, b) => b.h - a.h || b.w - a.w);
  const slots = new Map<string, Slot>();
  let x = GUTTER;
  let y = GUTTER;
  let rowHeight = 0;
  for (const def of sorted) {
    if (
      Math.abs(def.w * GRID - Math.round(def.w * GRID)) > 1e-6 ||
      Math.abs(def.h * GRID - Math.round(def.h * GRID)) > 1e-6
    ) {
      throw new Error(`Kachel ${def.id}: Größe muss ein Vielfaches von 1/${GRID} m sein.`);
    }
    if (def.w + 2 * GUTTER > ATLAS_METERS) throw new Error(`Kachel ${def.id} ist breiter als der Atlas.`);
    if (x + def.w + GUTTER > ATLAS_METERS) {
      x = GUTTER;
      y += rowHeight + 2 * GUTTER;
      rowHeight = 0;
    }
    if (slots.has(def.id)) throw new Error(`Kachel ${def.id} gibt es doppelt.`);
    slots.set(def.id, { def, x, y });
    x += def.w + 2 * GUTTER;
    rowHeight = Math.max(rowHeight, def.h);
  }
  const used = y + rowHeight + GUTTER;
  let atlasMeters = 4;
  while (atlasMeters < used) atlasMeters *= 2;

  const paintAll = (density: number): AtlasTextures => {
    const full = Math.round(ATLAS_METERS * density);
    const half = full / 2;
    const fullH = Math.round(atlasMeters * density);
    const color = makeCanvas(full, fullH);
    const bump = makeCanvas(full, fullH);
    const glow = makeCanvas(half, fullH / 2);
    const rough = makeCanvas(half, fullH / 2);
    color.ctx.fillStyle = '#808080';
    color.ctx.fillRect(0, 0, full, fullH);
    bump.ctx.fillStyle = gray(0.5);
    bump.ctx.fillRect(0, 0, full, fullH);
    glow.ctx.fillStyle = '#000';
    glow.ctx.fillRect(0, 0, half, fullH / 2);
    rough.ctx.fillStyle = gray(0.9);
    rough.ctx.fillRect(0, 0, half, fullH / 2);
    // Jede Kachel wird erst auf eine kleine Leinwand gemalt (samt Rand) und dann in den Atlas kopiert: Ein Bild, das
    // in sich selbst kopiert wird, kostet den Browser eine Kopie des ganzen Atlas.
    const targets: [Ctx, number][] = [
      [color.ctx, density],
      [bump.ctx, density],
      [glow.ctx, density / 2],
      [rough.ctx, density / 2],
    ];
    const fills = ['#808080', gray(0.5), '#000', gray(0.9)];
    let maxW = 0;
    let maxH = 0;
    for (const slot of slots.values()) {
      maxW = Math.max(maxW, slot.def.w);
      maxH = Math.max(maxH, slot.def.h);
    }
    const scratch = targets.map(([, d]) =>
      makeCanvas(Math.ceil((maxW + 2 * GUTTER) * d) + 2, Math.ceil((maxH + 2 * GUTTER) * d) + 2),
    );
    for (const slot of slots.values()) {
      targets.forEach(([, d], i) => {
        const ctx = scratch[i].ctx;
        ctx.setTransform(1, 0, 0, 1, 0, 0);
        ctx.fillStyle = fills[i];
        ctx.fillRect(0, 0, ctx.canvas.width, ctx.canvas.height);
        const g = Math.round(GUTTER * d);
        ctx.save();
        ctx.setTransform(d, 0, 0, d, g, g);
        ctx.beginPath();
        ctx.rect(0, 0, slot.def.w, slot.def.h);
        ctx.clip();
      });
      slot.def.paint({
        color: scratch[0].ctx,
        bump: scratch[1].ctx,
        glow: scratch[2].ctx,
        rough: scratch[3].ctx,
        w: slot.def.w,
        h: slot.def.h,
        d: density,
      });
      targets.forEach(([target, d], i) => {
        const ctx = scratch[i].ctx;
        ctx.restore();
        const g = Math.round(GUTTER * d);
        const pw = Math.round(slot.def.w * d);
        const ph = Math.round(slot.def.h * d);
        fillGutter(ctx, g, g, pw, ph, g);
        target.drawImage(
          ctx.canvas,
          0,
          0,
          pw + 2 * g,
          ph + 2 * g,
          Math.round(slot.x * d) - g,
          Math.round(slot.y * d) - g,
          pw + 2 * g,
          ph + 2 * g,
        );
      });
    }
    const normal = bumpToNormal(bump.canvas, density / 16, false);
    return {
      color: smoothTexture(color.canvas, true),
      glow: smoothTexture(glow.canvas, true),
      normal: smoothTexture(normal, false),
      rough: smoothTexture(rough.canvas, false),
    };
  };

  const listeners: Array<() => void> = [];
  const first = paintAll(QUALITY_DENSITY[quality]);
  const dispose = (textures: AtlasTextures) => {
    textures.color.dispose();
    textures.glow.dispose();
    textures.normal.dispose();
    textures.rough.dispose();
  };
  const atlas: Atlas = {
    ...first,
    quality,
    tile(id) {
      const slot = slots.get(id);
      if (!slot) throw new Error(`Kachel ${id} fehlt im Atlas.`);
      return {
        u0: slot.x / ATLAS_METERS,
        u1: (slot.x + slot.def.w) / ATLAS_METERS,
        v1: 1 - slot.y / atlasMeters,
        v0: 1 - (slot.y + slot.def.h) / atlasMeters,
        w: slot.def.w,
        h: slot.def.h,
      };
    },
    has: (id) => slots.has(id),
    setQuality(next) {
      if (next === atlas.quality) return;
      const old: AtlasTextures = { color: atlas.color, glow: atlas.glow, normal: atlas.normal, rough: atlas.rough };
      Object.assign(atlas, paintAll(QUALITY_DENSITY[next]));
      atlas.quality = next;
      for (const listener of listeners) listener();
      dispose(old);
    },
    onChange: (listener) => {
      listeners.push(listener);
    },
    dispose: () => dispose(atlas),
  };
  return atlas;
}
