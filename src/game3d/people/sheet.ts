// Bogen einer Figur: ein kleines Pixelbild, auf dem jede Fläche jedes Körperteils ihr eigenes Rechteck hat (Gesicht,
// Brust, Ärmel, Hosenbein …). Dazu eine zweite Schicht für alles, was leuchtet (Handy-Bildschirm, Glut der Zigarette).
// Figuren haben feinere Pixel als die Häuser (64 statt 16 pro Meter), sonst hätte ein Gesicht nur drei Pixel Breite.

import { type Color, mix, PixelCanvas, shade } from '../textures/pixels';

/** Pixel pro Meter auf einer Figur. Ein Pixel ist gut anderthalb Zentimeter. */
export const FIGURE_DENSITY = 64;

/** Rechteck im Bogen mit eigenen Koordinaten (0, 0 = oben links). Was daneben geht, wird abgeschnitten. */
export class Patch {
  constructor(
    private readonly sheet: Sheet,
    readonly x: number,
    readonly y: number,
    readonly w: number,
    readonly h: number,
    /** Gespiegelt auflegen (links und rechts vertauscht). */
    readonly flip = false,
  ) {}

  private inside(px: number, py: number): boolean {
    return px >= 0 && py >= 0 && px < this.w && py < this.h;
  }

  set(px: number, py: number, color: Color): void {
    if (this.inside(px, py)) this.sheet.color.set(this.x + px, this.y + py, color);
  }

  get(px: number, py: number): Color {
    return this.sheet.color.get(
      this.x + Math.min(this.w - 1, Math.max(0, px)),
      this.y + Math.min(this.h - 1, Math.max(0, py)),
    );
  }

  rect(px: number, py: number, pw: number, ph: number, color: Color): void {
    const x0 = Math.max(0, Math.round(px));
    const y0 = Math.max(0, Math.round(py));
    const x1 = Math.min(this.w, Math.round(px + pw));
    const y1 = Math.min(this.h, Math.round(py + ph));
    if (x1 > x0 && y1 > y0) this.sheet.color.rect(this.x + x0, this.y + y0, x1 - x0, y1 - y0, color);
  }

  fill(color: Color): void {
    this.rect(0, 0, this.w, this.h, color);
  }

  /** Rahmen aus einem Pixel Stärke. */
  frame(px: number, py: number, pw: number, ph: number, color: Color): void {
    this.rect(px, py, pw, 1, color);
    this.rect(px, py + ph - 1, pw, 1, color);
    this.rect(px, py, 1, ph, color);
    this.rect(px + pw - 1, py, 1, ph, color);
  }

  /** Mischt ein Pixel mit einer Farbe (t = 1: ganz die Farbe). */
  blend(px: number, py: number, color: Color, t: number): void {
    if (this.inside(px, py)) this.set(px, py, mix(this.get(px, py), color, t));
  }

  blendRect(px: number, py: number, pw: number, ph: number, color: Color, t: number): void {
    for (let y = Math.round(py); y < Math.round(py + ph); y++) {
      for (let x = Math.round(px); x < Math.round(px + pw); x++) this.blend(x, y, color, t);
    }
  }

  /** Heller (factor > 1) oder dunkler. */
  tone(px: number, py: number, pw: number, ph: number, factor: number): void {
    const x0 = Math.max(0, Math.round(px));
    const y0 = Math.max(0, Math.round(py));
    const x1 = Math.min(this.w, Math.round(px + pw));
    const y1 = Math.min(this.h, Math.round(py + ph));
    if (x1 > x0 && y1 > y0) this.sheet.color.tone(this.x + x0, this.y + y0, x1 - x0, y1 - y0, factor);
  }

  toneAll(factor: number): void {
    this.tone(0, 0, this.w, this.h, factor);
  }

  grain(rng: () => number, amount: number): void {
    this.sheet.color.grain(rng, this.x, this.y, this.w, this.h, amount);
  }

  speckle(rng: () => number, color: Color, share: number): void {
    this.sheet.color.speckle(rng, this.x, this.y, this.w, this.h, color, share);
  }

  /** Leuchtet im Dunkeln in dieser Farbe. */
  glow(px: number, py: number, color: Color): void {
    if (this.inside(px, py)) this.sheet.glow.set(this.x + px, this.y + py, color);
  }

  /**
   * Lässt die Fläche im Dunkeln mit einem Bruchteil ihrer eigenen Farbe mitleuchten (Gesichter und Hände, damit man sie
   * bei Nacht lesen kann). Was schon leuchtet (Glut), bleibt unberührt.
   */
  lift(factor: number): void {
    const { glow } = this.sheet;
    for (let py = 0; py < this.h; py++) {
      for (let px = 0; px < this.w; px++) {
        if (glow.get(this.x + px, this.y + py) === 0)
          glow.set(this.x + px, this.y + py, shade(this.get(px, py), factor));
      }
    }
  }

  /** Ausschnitt mit eigenen Koordinaten. */
  sub(px: number, py: number, pw: number, ph: number): Patch {
    const x0 = Math.min(this.w - 1, Math.max(0, Math.round(px)));
    const y0 = Math.min(this.h - 1, Math.max(0, Math.round(py)));
    const w = Math.max(1, Math.min(this.w - x0, Math.round(pw)));
    const h = Math.max(1, Math.min(this.h - y0, Math.round(ph)));
    return new Patch(this.sheet, this.x + x0, this.y + y0, w, h, this.flip);
  }

  /** Dasselbe Rechteck, gespiegelt aufgelegt. */
  flipped(): Patch {
    return new Patch(this.sheet, this.x, this.y, this.w, this.h, !this.flip);
  }
}

export class Sheet {
  readonly color: PixelCanvas;
  readonly glow: PixelCanvas;
  private readonly patches: Patch[] = [];
  private cursorX = 1;
  private cursorY = 1;
  private shelf = 0;

  constructor(
    readonly w = 256,
    readonly h = 256,
  ) {
    this.color = new PixelCanvas(w, h);
    this.glow = new PixelCanvas(w, h);
    this.color.fill(0x808080);
    this.glow.fill(0x000000);
  }

  /** Neues Rechteck (Maße werden aufgerundet). Zwischen den Rechtecken bleiben zwei Pixel Rand. */
  patch(width: number, height: number): Patch {
    const w = Math.max(1, Math.ceil(width - 0.01));
    const h = Math.max(1, Math.ceil(height - 0.01));
    if (this.cursorX + w + 1 > this.w) {
      this.cursorX = 1;
      this.cursorY += this.shelf + 2;
      this.shelf = 0;
    }
    if (this.cursorY + h + 1 > this.h) throw new Error('Der Bogen der Figur ist voll.');
    const patch = new Patch(this, this.cursorX, this.cursorY, w, h);
    this.cursorX += w + 2;
    this.shelf = Math.max(this.shelf, h);
    this.patches.push(patch);
    return patch;
  }

  /** Zieht die Ränder aller Rechtecke ein Pixel nach außen: So mischt sich in der Ferne nichts vom Nachbarn hinein. */
  bleed(): void {
    for (const layer of [this.color, this.glow]) {
      for (const { x, y, w, h } of this.patches) {
        for (let px = x; px < x + w; px++) {
          layer.set(px, y - 1, layer.get(px, y));
          layer.set(px, y + h, layer.get(px, y + h - 1));
        }
        for (let py = y - 1; py <= y + h; py++) {
          layer.set(x - 1, py, layer.get(x, py));
          layer.set(x + w, py, layer.get(x + w - 1, py));
        }
      }
    }
  }
}
