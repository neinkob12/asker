// Ein kleines Malbrett ohne Browser: Farben als Zahlen (sRGB 0 bis 255), weiche Flecken, Linien mit weichem Rand und
// Rauschen. Daraus wird eine Textur (DataTexture), im Test lässt sich jedes Pixel nachlesen.

export class Raster {
  readonly data: Float32Array;

  constructor(
    readonly w: number,
    readonly h: number,
    fill = 0xffffff,
  ) {
    this.data = new Float32Array(w * h * 3);
    const r = (fill >> 16) & 255;
    const g = (fill >> 8) & 255;
    const b = fill & 255;
    for (let i = 0; i < w * h; i++) {
      this.data[i * 3] = r;
      this.data[i * 3 + 1] = g;
      this.data[i * 3 + 2] = b;
    }
  }

  /** Mischt Farbe `color` mit Deckkraft `alpha` in ein Pixel (x läuft rundherum, y wird abgeschnitten). */
  blend(x: number, y: number, color: number, alpha: number): void {
    if (alpha <= 0 || y < 0 || y >= this.h) return;
    const xi = ((x % this.w) + this.w) % this.w;
    const i = (y * this.w + xi) * 3;
    const a = Math.min(1, alpha);
    this.data[i] += (((color >> 16) & 255) - this.data[i]) * a;
    this.data[i + 1] += (((color >> 8) & 255) - this.data[i + 1]) * a;
    this.data[i + 2] += ((color & 255) - this.data[i + 2]) * a;
  }

  /** Multipliziert ein Pixel (f < 1 dunkler). */
  scale(x: number, y: number, f: number): void {
    if (y < 0 || y >= this.h) return;
    const xi = ((x % this.w) + this.w) % this.w;
    const i = (y * this.w + xi) * 3;
    for (let k = 0; k < 3; k++) this.data[i + k] = Math.min(255, this.data[i + k] * f);
  }

  get(x: number, y: number): number {
    const xi = ((Math.round(x) % this.w) + this.w) % this.w;
    const yi = Math.min(this.h - 1, Math.max(0, Math.round(y)));
    const i = (yi * this.w + xi) * 3;
    return (Math.round(this.data[i]) << 16) | (Math.round(this.data[i + 1]) << 8) | Math.round(this.data[i + 2]);
  }

  /** Weicher, elliptischer Fleck: volle Deckkraft innen, weicher Rand (`soft` = Anteil des Halbmessers). */
  blot(cx: number, cy: number, rx: number, ry: number, color: number, alpha: number, soft = 0.6): void {
    const x0 = Math.floor(cx - rx - 1);
    const x1 = Math.ceil(cx + rx + 1);
    const y0 = Math.max(0, Math.floor(cy - ry - 1));
    const y1 = Math.min(this.h - 1, Math.ceil(cy + ry + 1));
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const d = Math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry);
        if (d >= 1) continue;
        const inner = 1 - soft;
        const k = d <= inner ? 1 : 1 - (d - inner) / soft;
        this.blend(x, y, color, alpha * k * k * (3 - 2 * k));
      }
    }
  }

  /** Linie durch Punkte mit Breite (Pixel) und weichem Rand; `taper` lässt sie an den Enden dünn auslaufen. */
  stroke(
    points: ReadonlyArray<readonly [number, number]>,
    width: number,
    color: number,
    alpha: number,
    taper = false,
  ): void {
    if (points.length < 2) return;
    let minX = Number.POSITIVE_INFINITY;
    let minY = Number.POSITIVE_INFINITY;
    let maxX = Number.NEGATIVE_INFINITY;
    let maxY = Number.NEGATIVE_INFINITY;
    for (const [x, y] of points) {
      minX = Math.min(minX, x);
      minY = Math.min(minY, y);
      maxX = Math.max(maxX, x);
      maxY = Math.max(maxY, y);
    }
    const lengths = [0];
    for (let i = 1; i < points.length; i++) {
      lengths.push(lengths[i - 1] + Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]));
    }
    const total = lengths[lengths.length - 1] || 1;
    const half = width / 2 + 1;
    for (let y = Math.max(0, Math.floor(minY - half)); y <= Math.min(this.h - 1, Math.ceil(maxY + half)); y++) {
      for (let x = Math.floor(minX - half); x <= Math.ceil(maxX + half); x++) {
        let best = Number.POSITIVE_INFINITY;
        let along = 0;
        for (let i = 1; i < points.length; i++) {
          const [ax, ay] = points[i - 1];
          const [bx, by] = points[i];
          const dx = bx - ax;
          const dy = by - ay;
          const len2 = dx * dx + dy * dy || 1;
          const t = Math.max(0, Math.min(1, ((x + 0.5 - ax) * dx + (y + 0.5 - ay) * dy) / len2));
          const d = Math.hypot(x + 0.5 - (ax + dx * t), y + 0.5 - (ay + dy * t));
          if (d < best) {
            best = d;
            along = (lengths[i - 1] + Math.sqrt(len2) * t) / total;
          }
        }
        const w = taper ? (width / 2) * Math.sin(Math.PI * Math.max(0.05, Math.min(0.95, along))) ** 0.6 : width / 2;
        const k = Math.max(0, Math.min(1, w + 0.5 - best));
        this.blend(x, y, color, alpha * k);
      }
    }
  }

  /** Feines Rauschen über ein Rechteck (Hautporen, Bartstoppeln, Stoff); `next` liefert feste Zufallszahlen. */
  speckle(
    x0: number,
    y0: number,
    x1: number,
    y1: number,
    amount: number,
    next: () => number,
    mask: (x: number, y: number) => number = () => 1,
  ): void {
    for (let y = Math.max(0, Math.floor(y0)); y <= Math.min(this.h - 1, Math.ceil(y1)); y++) {
      for (let x = Math.floor(x0); x <= Math.ceil(x1); x++) {
        const m = mask(x, y);
        if (m <= 0) {
          next();
          continue;
        }
        this.scale(x, y, 1 + (next() - 0.5) * amount * m);
      }
    }
  }

  /** Als RGBA-Bytes (für eine Textur). */
  toBytes(): Uint8Array {
    const out = new Uint8Array(this.w * this.h * 4);
    for (let i = 0; i < this.w * this.h; i++) {
      out[i * 4] = Math.max(0, Math.min(255, Math.round(this.data[i * 3])));
      out[i * 4 + 1] = Math.max(0, Math.min(255, Math.round(this.data[i * 3 + 1])));
      out[i * 4 + 2] = Math.max(0, Math.min(255, Math.round(this.data[i * 3 + 2])));
      out[i * 4 + 3] = 255;
    }
    return out;
  }
}
