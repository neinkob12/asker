// Glatte Leinwand für die Texturen der Welt (Entscheidung des Spielers vom 13.12.2026: alles glatt und detailreich,
// kein Pixel-Look). Gemalt wird mit dem 2D-Canvas des Browsers: weiche Kanten, Verläufe, Schrift, Rauschen als Muster.
// Jede Fläche hat vier Schichten im selben Aufbau:
//
//   color  Farbe (sRGB)
//   glow   Leuchten bei Nacht (schwarz = leuchtet nicht)
//   bump   Höhe als Grauwert (50 % = Oberfläche, dunkler = tiefer): daraus wird die Normalenkarte (Fugen, Pflaster)
//   rough  Rauheit als Grauwert (hell = matt, dunkel = glatt, glänzt bei Nässe und in Scheiben)
//
// Die Maler rechnen in Metern: Alle vier Leinwände sind schon so verschoben und skaliert, dass (0, 0) die linke obere
// Ecke der Fläche ist und eine Einheit ein Meter. Zufall nur fest aus einem Schlüssel (keyedRandom), nie Math.random().

import {
  CanvasTexture,
  LinearFilter,
  LinearMipmapLinearFilter,
  NoColorSpace,
  RepeatWrapping,
  SRGBColorSpace,
} from 'three';
import { keyedRandom } from '../../core';

export type Ctx = CanvasRenderingContext2D;
/** Farbe als Zahl 0xRRGGBB. */
export type Color = number;

export interface Layers {
  color: Ctx;
  glow: Ctx;
  bump: Ctx;
  rough: Ctx;
  /** Größe der Fläche in Metern. */
  w: number;
  h: number;
  /** Pixel pro Meter der Farbschicht (für Linien, die mindestens ein Pixel breit sein sollen). */
  d: number;
}

export type SurfacePainter = (t: Layers) => void;

// ------------------------------------------------------------------------------------------------ Farben

const clamp255 = (v: number) => (v < 0 ? 0 : v > 255 ? 255 : Math.round(v));

/** Mischt zwei Farben (t = 0: a, t = 1: b). */
export function mix(a: Color, b: Color, t: number): Color {
  const r = ((a >> 16) & 255) + (((b >> 16) & 255) - ((a >> 16) & 255)) * t;
  const g = ((a >> 8) & 255) + (((b >> 8) & 255) - ((a >> 8) & 255)) * t;
  const bl = (a & 255) + ((b & 255) - (a & 255)) * t;
  return (clamp255(r) << 16) | (clamp255(g) << 8) | clamp255(bl);
}

/** Heller (factor > 1) oder dunkler (factor < 1). */
export function shade(color: Color, factor: number): Color {
  return (
    (clamp255(((color >> 16) & 255) * factor) << 16) |
    (clamp255(((color >> 8) & 255) * factor) << 8) |
    clamp255((color & 255) * factor)
  );
}

/** Farbe als CSS. */
export function css(color: Color, alpha = 1): string {
  if (alpha >= 1) return `#${color.toString(16).padStart(6, '0')}`;
  return `rgba(${(color >> 16) & 255},${(color >> 8) & 255},${color & 255},${Math.max(0, alpha).toFixed(3)})`;
}

/** Grauwert 0..1 als CSS (für Höhe und Rauheit). */
export function gray(value: number, alpha = 1): string {
  const v = clamp255(value * 255);
  return alpha >= 1 ? `rgb(${v},${v},${v})` : `rgba(${v},${v},${v},${alpha.toFixed(3)})`;
}

// ------------------------------------------------------------------------------------------------ Formen

/** Rechteck mit runden Ecken als Pfad. */
export function roundRect(ctx: Ctx, x: number, y: number, w: number, h: number, r: number): void {
  const rr = Math.max(0, Math.min(r, w / 2, h / 2));
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.lineTo(x + w - rr, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
  ctx.lineTo(x + w, y + h - rr);
  ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
  ctx.lineTo(x + rr, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
  ctx.lineTo(x, y + rr);
  ctx.quadraticCurveTo(x, y, x + rr, y);
  ctx.closePath();
}

export interface BoxStyle {
  color?: Color | string | CanvasGradient;
  /** Leuchten (Farbe) bei Nacht. */
  glow?: Color | string;
  /** Höhe 0..1 (0,5 = Oberfläche). */
  bump?: number;
  /** Rauheit 0..1. */
  rough?: number;
  /** Rundung der Ecken in Metern. */
  radius?: number;
  alpha?: number;
}

const fillStyle = (value: Color | string | CanvasGradient) => (typeof value === 'number' ? css(value) : value);

/** Füllt ein Rechteck auf allen Schichten, für die ein Wert angegeben ist. */
export function box(t: Layers, x: number, y: number, w: number, h: number, style: BoxStyle): void {
  const draw = (ctx: Ctx, fill: string | CanvasGradient) => {
    ctx.save();
    if (style.alpha !== undefined) ctx.globalAlpha = style.alpha;
    ctx.fillStyle = fill;
    if (style.radius) {
      roundRect(ctx, x, y, w, h, style.radius);
      ctx.fill();
    } else ctx.fillRect(x, y, w, h);
    ctx.restore();
  };
  if (style.color !== undefined) draw(t.color, fillStyle(style.color));
  if (style.glow !== undefined) draw(t.glow, fillStyle(style.glow));
  if (style.bump !== undefined) draw(t.bump, gray(style.bump));
  if (style.rough !== undefined) draw(t.rough, gray(style.rough));
}

/** Senkrechter Verlauf einer Farbe von alpha a0 (oben) nach a1 (unten), etwa Schmutz am Sockel oder Schatten. */
export function vshade(
  ctx: Ctx,
  x: number,
  y: number,
  w: number,
  h: number,
  color: Color,
  a0: number,
  a1: number,
): void {
  const gradient = ctx.createLinearGradient(0, y, 0, y + h);
  gradient.addColorStop(0, css(color, a0));
  gradient.addColorStop(1, css(color, a1));
  ctx.fillStyle = gradient;
  ctx.fillRect(x, y, w, h);
}

/** Waagerechter Verlauf (links a0, rechts a1). */
export function hshade(
  ctx: Ctx,
  x: number,
  y: number,
  w: number,
  h: number,
  color: Color,
  a0: number,
  a1: number,
): void {
  const gradient = ctx.createLinearGradient(x, 0, x + w, 0);
  gradient.addColorStop(0, css(color, a0));
  gradient.addColorStop(1, css(color, a1));
  ctx.fillStyle = gradient;
  ctx.fillRect(x, y, w, h);
}

/** Weicher Fleck (radialer Verlauf), z.B. Feuchtigkeit, Ölfleck, Lichtkegel. */
export function blob(ctx: Ctx, x: number, y: number, rx: number, ry: number, color: Color, alpha: number): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(1, ry / Math.max(rx, 1e-6));
  const gradient = ctx.createRadialGradient(0, 0, 0, 0, 0, rx);
  gradient.addColorStop(0, css(color, alpha));
  gradient.addColorStop(0.5, css(color, alpha * 0.6));
  gradient.addColorStop(1, css(color, 0));
  ctx.fillStyle = gradient;
  ctx.fillRect(-rx, -rx, rx * 2, rx * 2);
  ctx.restore();
}

/** Linie in Metern. */
export function line(ctx: Ctx, points: readonly number[], color: string, width: number): void {
  ctx.save();
  ctx.strokeStyle = color;
  ctx.lineWidth = width;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(points[0], points[1]);
  for (let i = 2; i < points.length; i += 2) ctx.lineTo(points[i], points[i + 1]);
  ctx.stroke();
  ctx.restore();
}

/** Ein feiner Riss: zufälliger Zickzack nach unten, in Farbe und Höhe. */
export function crack(t: Layers, rng: () => number, x: number, y: number, length: number, color: Color): void {
  const points = [x, y];
  let cx = x;
  let cy = y;
  const steps = 6 + Math.floor(rng() * 6);
  for (let i = 0; i < steps; i++) {
    cx += (rng() - 0.5) * length * 0.35;
    cy += (length / steps) * (0.6 + rng() * 0.8);
    points.push(cx, cy);
  }
  const width = Math.max(1.2 / t.d, 0.006);
  line(t.color, points, css(color, 0.55), width);
  line(t.bump, points, gray(0.2), width * 1.5);
}

export interface TextStyle {
  font?: string;
  weight?: string;
  align?: CanvasTextAlign;
  /** Breite höchstens so viel (Meter): die Schrift wird schmaler gezogen. */
  maxWidth?: number;
  /** Leuchtet bei Nacht in dieser Farbe (auf der Leucht-Schicht). */
  glow?: Color;
  /** Weicher Schein um die Schrift (Neon), in Metern. */
  blur?: number;
  /** Umriss (Farbe und Breite in Metern). */
  stroke?: { color: Color; width: number };
  italic?: boolean;
  /** Erhabene Schrift (Höhe auf der Höhenschicht). */
  bump?: number;
}

export const SIGN_FONT = '"Arial Narrow", "Liberation Sans Narrow", "Roboto Condensed", Arial, sans-serif';
export const SERIF_FONT = 'Georgia, "DejaVu Serif", "Liberation Serif", serif';
export const HAND_FONT = '"Comic Sans MS", "URW Chancery L", "DejaVu Sans", cursive';

/**
 * Schrift in Metern: size ist die Höhe der Großbuchstaben etwa, x und y die Mitte der Grundlinie bzw. je nach align.
 * Gezeichnet wird in hundertfacher Größe und herunterskaliert, damit der Browser keine winzigen Schriftgrößen sieht.
 */
export function text(
  t: Layers,
  value: string,
  x: number,
  y: number,
  size: number,
  color: Color,
  style: TextStyle = {},
) {
  const draw = (ctx: Ctx, fill: Color, blur: number) => {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(0.01, 0.01);
    ctx.font = `${style.italic ? 'italic ' : ''}${style.weight ?? 'bold'} ${size * 100 * 1.36}px ${style.font ?? SIGN_FONT}`;
    ctx.textAlign = style.align ?? 'center';
    ctx.textBaseline = 'alphabetic';
    const max = style.maxWidth !== undefined ? style.maxWidth * 100 : undefined;
    if (blur > 0) {
      ctx.shadowColor = css(fill);
      ctx.shadowBlur = blur * 100;
    }
    if (style.stroke) {
      ctx.lineWidth = style.stroke.width * 100;
      ctx.lineJoin = 'round';
      ctx.strokeStyle = css(style.stroke.color);
      ctx.strokeText(value, 0, 0, max);
    }
    ctx.fillStyle = css(fill);
    ctx.fillText(value, 0, 0, max);
    ctx.restore();
  };
  draw(t.color, color, style.blur ?? 0);
  if (style.glow !== undefined) {
    draw(t.glow, style.glow, style.blur ?? 0);
    if (style.blur) draw(t.glow, style.glow, 0);
  }
  if (style.bump !== undefined) {
    const ctx = t.bump;
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(0.01, 0.01);
    ctx.font = `${style.weight ?? 'bold'} ${size * 100 * 1.36}px ${style.font ?? SIGN_FONT}`;
    ctx.textAlign = style.align ?? 'center';
    ctx.fillStyle = gray(style.bump);
    ctx.fillText(value, 0, 0, style.maxWidth !== undefined ? style.maxWidth * 100 : undefined);
    ctx.restore();
  }
}

// ------------------------------------------------------------------------------------------------ Rauschen

const NOISE_SIZE = 256;
let noiseCache: { grain: HTMLCanvasElement; cloud: HTMLCanvasElement; speck: HTMLCanvasElement } | null = null;

/** Wertrauschen, das sich nahtlos wiederholt (period Zellen). */
function valueNoise(rng: () => number, period: number): (x: number, y: number) => number {
  const grid = new Float32Array(period * period);
  for (let i = 0; i < grid.length; i++) grid[i] = rng();
  const at = (x: number, y: number) =>
    grid[(((y % period) + period) % period) * period + (((x % period) + period) % period)];
  return (x, y) => {
    const x0 = Math.floor(x);
    const y0 = Math.floor(y);
    const fx = x - x0;
    const fy = y - y0;
    const sx = fx * fx * (3 - 2 * fx);
    const sy = fy * fy * (3 - 2 * fy);
    const a = at(x0, y0) + (at(x0 + 1, y0) - at(x0, y0)) * sx;
    const b = at(x0, y0 + 1) + (at(x0 + 1, y0 + 1) - at(x0, y0 + 1)) * sx;
    return a + (b - a) * sy;
  };
}

function noiseCanvas(fill: (x: number, y: number) => number): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  canvas.width = NOISE_SIZE;
  canvas.height = NOISE_SIZE;
  const ctx = canvas.getContext('2d');
  if (!ctx) return canvas;
  const image = ctx.createImageData(NOISE_SIZE, NOISE_SIZE);
  for (let y = 0; y < NOISE_SIZE; y++) {
    for (let x = 0; x < NOISE_SIZE; x++) {
      const v = clamp255(fill(x, y) * 255);
      const i = (y * NOISE_SIZE + x) * 4;
      image.data[i] = v;
      image.data[i + 1] = v;
      image.data[i + 2] = v;
      image.data[i + 3] = 255;
    }
  }
  ctx.putImageData(image, 0, 0);
  return canvas;
}

/** Drei Rauschbilder, einmal erzeugt: feines Korn, Wolken (mehrere Oktaven), einzelne Sprenkel. */
function noises() {
  if (noiseCache) return noiseCache;
  const rng = keyedRandom('texture:noise');
  const fine = valueNoise(rng, NOISE_SIZE / 2);
  const octaves = [8, 16, 32, 64].map((period) => ({ period, noise: valueNoise(rng, period) }));
  const grainRng = keyedRandom('texture:grain');
  const grain = noiseCanvas((x, y) => 0.5 + (grainRng() - 0.5) * 0.7 + (fine(x / 2, y / 2) - 0.5) * 0.5);
  const cloud = noiseCanvas((x, y) => {
    let sum = 0;
    let weight = 0;
    let amp = 1;
    for (const { period, noise } of octaves) {
      sum += noise((x / NOISE_SIZE) * period, (y / NOISE_SIZE) * period) * amp;
      weight += amp;
      amp *= 0.55;
    }
    return sum / weight;
  });
  const speckRng = keyedRandom('texture:speck');
  const speck = noiseCanvas(() => (speckRng() < 0.05 ? speckRng() : 0.5));
  noiseCache = { grain, cloud, speck };
  return noiseCache;
}

export type NoiseKind = 'grain' | 'cloud' | 'speck';

/**
 * Legt Rauschen über eine Fläche: scale = Meter je Wiederholung des Rauschbildes, amount = Stärke (0..1). Grau in der
 * Mitte ändert nichts (Mischung „overlay“), hell hellt auf, dunkel dunkelt ab.
 */
export function noise(
  ctx: Ctx,
  x: number,
  y: number,
  w: number,
  h: number,
  kind: NoiseKind,
  scale: number,
  amount: number,
  seed = 0,
  mode: GlobalCompositeOperation = 'overlay',
): void {
  const pattern = ctx.createPattern(noises()[kind], 'repeat');
  if (!pattern) return;
  const s = scale / NOISE_SIZE;
  // Versatz aus dem Samen: dieselbe Wand sieht nicht überall gleich aus.
  const ox = ((seed * 0.6180339) % 1) * scale;
  const oy = ((seed * 0.7548776) % 1) * scale;
  pattern.setTransform(new DOMMatrix([s, 0, 0, s, ox, oy]));
  ctx.save();
  ctx.globalCompositeOperation = mode;
  ctx.globalAlpha = amount;
  ctx.fillStyle = pattern;
  ctx.fillRect(x, y, w, h);
  ctx.restore();
}

/** Rauschen auf Farbe und Höhe zugleich (Putz, Beton, Asphalt). */
export function texture(
  t: Layers,
  x: number,
  y: number,
  w: number,
  h: number,
  options: { grain?: number; cloud?: number; bump?: number; scale?: number; seed?: number },
): void {
  const scale = options.scale ?? 1;
  const seed = options.seed ?? 0;
  if (options.cloud) noise(t.color, x, y, w, h, 'cloud', scale * 6, options.cloud, seed);
  if (options.grain) noise(t.color, x, y, w, h, 'grain', scale, options.grain, seed + 1);
  if (options.bump) noise(t.bump, x, y, w, h, 'grain', scale, options.bump, seed + 2);
}

// ------------------------------------------------------------------------------------------------ Leinwände

export function makeCanvas(width: number, height: number): { canvas: HTMLCanvasElement; ctx: Ctx } {
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(width));
  canvas.height = Math.max(1, Math.round(height));
  const ctx = canvas.getContext('2d', { willReadFrequently: true }) as Ctx;
  return { canvas, ctx };
}

/**
 * Rechnet aus der Höhenschicht eine Normalenkarte (Tangentenraum, wie three.js sie erwartet). strength: wie steil
 * Fugen und Kanten wirken. wrap: Ränder laufen herum (für Texturen, die sich wiederholen).
 */
export function bumpToNormal(source: HTMLCanvasElement, strength: number, wrap: boolean): HTMLCanvasElement {
  const width = source.width;
  const height = source.height;
  const ctx = source.getContext('2d') as Ctx;
  const heights = ctx.getImageData(0, 0, width, height).data;
  const { canvas, ctx: out } = makeCanvas(width, height);
  const image = out.createImageData(width, height);
  const data = image.data;
  const at = (x: number, y: number) => {
    let px = x;
    let py = y;
    if (wrap) {
      px = (px + width) % width;
      py = (py + height) % height;
    } else {
      px = px < 0 ? 0 : px >= width ? width - 1 : px;
      py = py < 0 ? 0 : py >= height ? height - 1 : py;
    }
    return heights[(py * width + px) * 4] / 255;
  };
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      // Kanten aus dem Höhenunterschied der Nachbarn; Bildzeilen laufen nach unten, die Textur nach oben.
      const nx = -(at(x + 1, y) - at(x - 1, y)) * strength;
      const ny = (at(x, y + 1) - at(x, y - 1)) * strength;
      const len = Math.hypot(nx, ny, 1);
      const i = (y * width + x) * 4;
      data[i] = clamp255((nx / len) * 127.5 + 127.5);
      data[i + 1] = clamp255((ny / len) * 127.5 + 127.5);
      data[i + 2] = clamp255((1 / len) * 127.5 + 127.5);
      data[i + 3] = 255;
    }
  }
  out.putImageData(image, 0, 0);
  return canvas;
}

/** Glatte Textur: lineare Filter, Mipmaps, Anisotropie. color = sRGB (Farbe, Leuchten), sonst lineare Daten. */
export function smoothTexture(canvas: HTMLCanvasElement, color: boolean, repeat = false): CanvasTexture {
  const texture = new CanvasTexture(canvas);
  texture.magFilter = LinearFilter;
  texture.minFilter = LinearMipmapLinearFilter;
  texture.generateMipmaps = true;
  texture.anisotropy = 16;
  texture.colorSpace = color ? SRGBColorSpace : NoColorSpace;
  if (repeat) {
    texture.wrapS = RepeatWrapping;
    texture.wrapT = RepeatWrapping;
  }
  return texture;
}

export interface SurfaceTextures {
  map: CanvasTexture;
  normalMap: CanvasTexture;
  roughnessMap: CanvasTexture;
  glowMap: CanvasTexture | null;
  dispose(): void;
}

/**
 * Eine Fläche, die sich wiederholt (Asphalt, Pflaster, Dach): size Meter Kantenlänge bei density Pixeln pro Meter.
 * Der Maler muss nahtlos malen (Formen am Rand auch auf der anderen Seite: siehe wrapped).
 */
export function repeatSurface(
  size: number,
  density: number,
  paint: SurfacePainter,
  options: { normal?: number; glow?: boolean; height?: number } = {},
): SurfaceTextures {
  const w = size;
  const h = options.height ?? size;
  const px = Math.round(w * density);
  const py = Math.round(h * density);
  const color = makeCanvas(px, py);
  const bump = makeCanvas(px, py);
  const rough = makeCanvas(px / 2, py / 2);
  const glow = makeCanvas(options.glow ? px / 2 : 1, options.glow ? py / 2 : 1);
  color.ctx.scale(density, density);
  bump.ctx.scale(density, density);
  rough.ctx.scale(density / 2, density / 2);
  glow.ctx.scale(density / 2, density / 2);
  bump.ctx.fillStyle = gray(0.5);
  bump.ctx.fillRect(0, 0, w, h);
  rough.ctx.fillStyle = gray(0.9);
  rough.ctx.fillRect(0, 0, w, h);
  glow.ctx.fillStyle = '#000';
  glow.ctx.fillRect(0, 0, w, h);
  paint({ color: color.ctx, glow: glow.ctx, bump: bump.ctx, rough: rough.ctx, w, h, d: density });
  const normal = bumpToNormal(bump.canvas, options.normal ?? 3, true);
  const map = smoothTexture(color.canvas, true, true);
  const normalMap = smoothTexture(normal, false, true);
  const roughnessMap = smoothTexture(rough.canvas, false, true);
  const glowMap = options.glow ? smoothTexture(glow.canvas, true, true) : null;
  return {
    map,
    normalMap,
    roughnessMap,
    glowMap,
    dispose() {
      map.dispose();
      normalMap.dispose();
      roughnessMap.dispose();
      glowMap?.dispose();
    },
  };
}

/** Ruft draw für (0, 0) und die versetzten Kopien auf, damit eine Form über den Rand nahtlos weiterläuft. */
export function wrapped(t: Layers, x: number, y: number, reach: number, draw: (x: number, y: number) => void): void {
  for (const dy of [-t.h, 0, t.h]) {
    for (const dx of [-t.w, 0, t.w]) {
      const cx = x + dx;
      const cy = y + dy;
      if (cx + reach < 0 || cy + reach < 0 || cx - reach > t.w || cy - reach > t.h) continue;
      draw(cx, cy);
    }
  }
}
