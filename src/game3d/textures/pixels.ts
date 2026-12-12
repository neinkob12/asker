// Pixel-Leinwand für die Texturen des 3D-Spiels: kleine Bilder, die Pixel für Pixel im Code gemalt werden (nichts wird
// geladen). Der Look „Pixel-Texturen“ lebt davon, dass jedes Pixel bewusst gesetzt ist: keine Verläufe aus dem
// 2D-Canvas, keine Kantenglättung. Farben sind Zahlen (0xRRGGBB). Koordinaten: x nach rechts, y nach unten.

export type Color = number;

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

/** 5 × 7-Pixelschrift für Schilder: je Zeichen sieben Zeilen, je Zeile fünf Bits (links = höchstes Bit). */
const FONT: Record<string, readonly number[]> = {
  A: [0x0e, 0x11, 0x11, 0x1f, 0x11, 0x11, 0x11],
  B: [0x1e, 0x11, 0x11, 0x1e, 0x11, 0x11, 0x1e],
  C: [0x0e, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0e],
  D: [0x1e, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1e],
  E: [0x1f, 0x10, 0x10, 0x1e, 0x10, 0x10, 0x1f],
  F: [0x1f, 0x10, 0x10, 0x1e, 0x10, 0x10, 0x10],
  G: [0x0e, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0f],
  H: [0x11, 0x11, 0x11, 0x1f, 0x11, 0x11, 0x11],
  I: [0x0e, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0e],
  J: [0x07, 0x02, 0x02, 0x02, 0x02, 0x12, 0x0c],
  K: [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
  L: [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1f],
  M: [0x11, 0x1b, 0x15, 0x15, 0x11, 0x11, 0x11],
  N: [0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11],
  O: [0x0e, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0e],
  P: [0x1e, 0x11, 0x11, 0x1e, 0x10, 0x10, 0x10],
  Q: [0x0e, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0d],
  R: [0x1e, 0x11, 0x11, 0x1e, 0x14, 0x12, 0x11],
  S: [0x0f, 0x10, 0x10, 0x0e, 0x01, 0x01, 0x1e],
  T: [0x1f, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
  U: [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0e],
  V: [0x11, 0x11, 0x11, 0x11, 0x11, 0x0a, 0x04],
  W: [0x11, 0x11, 0x11, 0x15, 0x15, 0x15, 0x0a],
  X: [0x11, 0x11, 0x0a, 0x04, 0x0a, 0x11, 0x11],
  Y: [0x11, 0x11, 0x0a, 0x04, 0x04, 0x04, 0x04],
  Z: [0x1f, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1f],
  Ä: [0x0a, 0x00, 0x0e, 0x11, 0x1f, 0x11, 0x11],
  Ö: [0x0a, 0x00, 0x0e, 0x11, 0x11, 0x11, 0x0e],
  Ü: [0x0a, 0x00, 0x11, 0x11, 0x11, 0x11, 0x0e],
  ß: [0x0c, 0x12, 0x12, 0x16, 0x11, 0x11, 0x16],
  '0': [0x0e, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0e],
  '1': [0x04, 0x0c, 0x04, 0x04, 0x04, 0x04, 0x0e],
  '2': [0x0e, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1f],
  '3': [0x1f, 0x02, 0x04, 0x02, 0x01, 0x11, 0x0e],
  '4': [0x02, 0x06, 0x0a, 0x12, 0x1f, 0x02, 0x02],
  '5': [0x1f, 0x10, 0x1e, 0x01, 0x01, 0x11, 0x0e],
  '6': [0x06, 0x08, 0x10, 0x1e, 0x11, 0x11, 0x0e],
  '7': [0x1f, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08],
  '8': [0x0e, 0x11, 0x11, 0x0e, 0x11, 0x11, 0x0e],
  '9': [0x0e, 0x11, 0x11, 0x0f, 0x01, 0x02, 0x0c],
  '-': [0x00, 0x00, 0x00, 0x1f, 0x00, 0x00, 0x00],
  '.': [0x00, 0x00, 0x00, 0x00, 0x00, 0x0c, 0x0c],
  ',': [0x00, 0x00, 0x00, 0x00, 0x0c, 0x04, 0x08],
  '!': [0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04],
  '?': [0x0e, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04],
  '&': [0x0c, 0x12, 0x14, 0x08, 0x15, 0x12, 0x0d],
  "'": [0x04, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00],
  ':': [0x00, 0x0c, 0x0c, 0x00, 0x0c, 0x0c, 0x00],
  '/': [0x01, 0x01, 0x02, 0x04, 0x08, 0x10, 0x10],
  '+': [0x00, 0x04, 0x04, 0x1f, 0x04, 0x04, 0x00],
  '*': [0x00, 0x04, 0x15, 0x0e, 0x15, 0x04, 0x00],
  '€': [0x06, 0x09, 0x1c, 0x08, 0x1c, 0x09, 0x06],
};

export const FONT_W = 5;
export const FONT_H = 7;

/** Breite eines Textes in Pixeln bei Größe scale (ein Pixel Abstand zwischen den Zeichen). */
export function textWidth(text: string, scale = 1): number {
  return text.length === 0 ? 0 : (text.length * (FONT_W + 1) - 1) * scale;
}

export class PixelCanvas {
  /** RGBA, zeilenweise von oben links. */
  readonly data: Uint8ClampedArray;

  constructor(
    readonly w: number,
    readonly h: number,
  ) {
    this.data = new Uint8ClampedArray(w * h * 4);
  }

  set(x: number, y: number, color: Color, alpha = 255): void {
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return;
    const i = (Math.floor(y) * this.w + Math.floor(x)) * 4;
    this.data[i] = (color >> 16) & 255;
    this.data[i + 1] = (color >> 8) & 255;
    this.data[i + 2] = color & 255;
    this.data[i + 3] = alpha;
  }

  get(x: number, y: number): Color {
    const cx = Math.min(this.w - 1, Math.max(0, Math.floor(x)));
    const cy = Math.min(this.h - 1, Math.max(0, Math.floor(y)));
    const i = (cy * this.w + cx) * 4;
    return (this.data[i] << 16) | (this.data[i + 1] << 8) | this.data[i + 2];
  }

  alphaAt(x: number, y: number): number {
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return 0;
    return this.data[(Math.floor(y) * this.w + Math.floor(x)) * 4 + 3];
  }

  fill(color: Color, alpha = 255): void {
    this.rect(0, 0, this.w, this.h, color, alpha);
  }

  rect(x: number, y: number, w: number, h: number, color: Color, alpha = 255): void {
    const x0 = Math.max(0, Math.round(x));
    const y0 = Math.max(0, Math.round(y));
    const x1 = Math.min(this.w, Math.round(x + w));
    const y1 = Math.min(this.h, Math.round(y + h));
    for (let py = y0; py < y1; py++) for (let px = x0; px < x1; px++) this.set(px, py, color, alpha);
  }

  /** Rahmen aus einem Pixel Stärke (thickness Pixel). */
  frame(x: number, y: number, w: number, h: number, color: Color, thickness = 1): void {
    this.rect(x, y, w, thickness, color);
    this.rect(x, y + h - thickness, w, thickness, color);
    this.rect(x, y, thickness, h, color);
    this.rect(x + w - thickness, y, thickness, h, color);
  }

  /** Körnung: jedes Pixel der Fläche zufällig etwas heller oder dunkler (amount = größter Ausschlag, z.B. 0.08). */
  grain(rng: () => number, x: number, y: number, w: number, h: number, amount: number): void {
    const x0 = Math.max(0, Math.round(x));
    const y0 = Math.max(0, Math.round(y));
    const x1 = Math.min(this.w, Math.round(x + w));
    const y1 = Math.min(this.h, Math.round(y + h));
    for (let py = y0; py < y1; py++) {
      for (let px = x0; px < x1; px++) {
        const f = 1 + (rng() * 2 - 1) * amount;
        const i = (py * this.w + px) * 4;
        this.data[i] = clamp255(this.data[i] * f);
        this.data[i + 1] = clamp255(this.data[i + 1] * f);
        this.data[i + 2] = clamp255(this.data[i + 2] * f);
      }
    }
  }

  /** Sprenkel: Anteil share der Pixel in der Fläche bekommt die Farbe. */
  speckle(rng: () => number, x: number, y: number, w: number, h: number, color: Color, share: number): void {
    const x0 = Math.max(0, Math.round(x));
    const y0 = Math.max(0, Math.round(y));
    const x1 = Math.min(this.w, Math.round(x + w));
    const y1 = Math.min(this.h, Math.round(y + h));
    for (let py = y0; py < y1; py++) for (let px = x0; px < x1; px++) if (rng() < share) this.set(px, py, color);
  }

  /** Helligkeit einer Fläche mal factor (Schatten unter einem Sims, Schmutz am Sockel). */
  tone(x: number, y: number, w: number, h: number, factor: number): void {
    const x0 = Math.max(0, Math.round(x));
    const y0 = Math.max(0, Math.round(y));
    const x1 = Math.min(this.w, Math.round(x + w));
    const y1 = Math.min(this.h, Math.round(y + h));
    for (let py = y0; py < y1; py++) {
      for (let px = x0; px < x1; px++) {
        const i = (py * this.w + px) * 4;
        this.data[i] = clamp255(this.data[i] * factor);
        this.data[i + 1] = clamp255(this.data[i + 1] * factor);
        this.data[i + 2] = clamp255(this.data[i + 2] * factor);
      }
    }
  }

  /** Text in der Pixelschrift (nur Großbuchstaben, Ziffern und ein paar Zeichen). x, y = linke obere Ecke. */
  text(text: string, x: number, y: number, color: Color, scale = 1): void {
    let cx = Math.round(x);
    for (const ch of text.toUpperCase()) {
      const glyph = FONT[ch];
      if (glyph) {
        for (let row = 0; row < FONT_H; row++) {
          for (let col = 0; col < FONT_W; col++) {
            if (glyph[row] & (1 << (FONT_W - 1 - col))) {
              this.rect(cx + col * scale, Math.round(y) + row * scale, scale, scale, color);
            }
          }
        }
      }
      cx += (FONT_W + 1) * scale;
    }
  }

  /** Kopiert src an die Stelle dx, dy (deckend, auch durchsichtige Pixel). */
  blit(src: PixelCanvas, dx: number, dy: number): void {
    for (let y = 0; y < src.h; y++) {
      const ty = dy + y;
      if (ty < 0 || ty >= this.h) continue;
      for (let x = 0; x < src.w; x++) {
        const tx = dx + x;
        if (tx < 0 || tx >= this.w) continue;
        const s = (y * src.w + x) * 4;
        const t = (ty * this.w + tx) * 4;
        this.data[t] = src.data[s];
        this.data[t + 1] = src.data[s + 1];
        this.data[t + 2] = src.data[s + 2];
        this.data[t + 3] = src.data[s + 3];
      }
    }
  }

  /** Als <canvas> für eine three.js-Textur. */
  toCanvas(): HTMLCanvasElement {
    const canvas = document.createElement('canvas');
    canvas.width = this.w;
    canvas.height = this.h;
    const g = canvas.getContext('2d');
    if (g) g.putImageData(new ImageData(this.data as Uint8ClampedArray<ArrayBuffer>, this.w, this.h), 0, 0);
    return canvas;
  }
}
