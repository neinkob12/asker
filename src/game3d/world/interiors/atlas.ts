// Der Bilderbogen der Innenräume: Muster für Böden, Wände und Decken, Waren, Geräte, Tafeln und Schilder, im Code gemalt
// (Canvas 2D, alle Inhalte erfunden, keine Marken). Ein Bogen für alle Läden, also eine Textur und ein Material je Laden.

import { CanvasTexture, LinearFilter, LinearMipmapLinearFilter, SRGBColorSpace } from 'three';
import { keyedRandom } from '../../../core';
import { makeCanvas } from '../../textures/canvas';
import { ATLAS_HEIGHT, ATLAS_SIZE, TEXTURES, type TexName, texRect } from './texLayout';

type Ctx = CanvasRenderingContext2D;
type Rng = () => number;
type Paint = (c: Ctx, w: number, h: number, rng: Rng) => void;

const css = (hex: number) => `#${hex.toString(16).padStart(6, '0')}`;
const pick = <T>(rng: Rng, list: readonly T[]): T => list[Math.floor(rng() * list.length)];

function speckle(c: Ctx, w: number, h: number, rng: Rng, count: number, alpha: number, dark = true): void {
  for (let i = 0; i < count; i++) {
    c.fillStyle = dark ? `rgba(0,0,0,${rng() * alpha})` : `rgba(255,255,255,${rng() * alpha})`;
    c.fillRect(rng() * w, rng() * h, 1 + rng() * 2, 1 + rng() * 2);
  }
}

function text(
  c: Ctx,
  s: string,
  x: number,
  y: number,
  size: number,
  color: string,
  align: CanvasTextAlign = 'left',
  bold = true,
): void {
  c.font = `${bold ? '700 ' : ''}${size}px "Arial Narrow", Arial, Helvetica, sans-serif`;
  c.textAlign = align;
  c.textBaseline = 'middle';
  c.fillStyle = color;
  c.fillText(s, x, y);
}

/** Leuchtschrift: erst weicher Schein, dann die Röhre. */
function neon(c: Ctx, s: string, x: number, y: number, size: number, color: number): void {
  c.save();
  c.shadowColor = css(color);
  c.shadowBlur = size * 0.45;
  text(c, s, x, y, size, css(color), 'center');
  text(c, s, x, y, size, css(color), 'center');
  c.shadowBlur = 0;
  text(c, s, x, y, size, '#fff4f0', 'center');
  c.restore();
}

const PAINTERS: Record<TexName, Paint> = {
  plain: (c, w, h) => {
    c.fillStyle = '#ffffff';
    c.fillRect(0, 0, w, h);
  },
  floorLino: (c, w, h, rng) => {
    c.fillStyle = '#d2d4d2';
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 2; i++)
      for (let k = 0; k < 2; k++) {
        c.fillStyle = (i + k) % 2 ? '#c8cac8' : '#dadcda';
        c.fillRect(i * 64, k * 64, 64, 64);
      }
    c.strokeStyle = 'rgba(70,70,70,0.55)';
    c.lineWidth = 2;
    for (const p of [0, 64, 128]) {
      c.beginPath();
      c.moveTo(p, 0);
      c.lineTo(p, h);
      c.moveTo(0, p);
      c.lineTo(w, p);
      c.stroke();
    }
    speckle(c, w, h, rng, 260, 0.18);
  },
  floorWood: (c, w, h, rng) => {
    const rows = 5;
    const ph = h / rows;
    for (let r = 0; r < rows; r++) {
      const split = 20 + rng() * 90;
      for (const [x0, x1] of [
        [0, split],
        [split, w],
      ]) {
        const t = 0.8 + rng() * 0.35;
        c.fillStyle = `rgb(${Math.round(104 * t)},${Math.round(70 * t)},${Math.round(44 * t)})`;
        c.fillRect(x0, r * ph, x1 - x0, ph);
        c.strokeStyle = 'rgba(40,22,10,0.35)';
        c.lineWidth = 1;
        for (let g = 0; g < 4; g++) {
          const gy = r * ph + 3 + rng() * (ph - 6);
          c.beginPath();
          c.moveTo(x0, gy);
          c.lineTo(x1, gy + (rng() - 0.5) * 3);
          c.stroke();
        }
        c.strokeStyle = 'rgba(20,10,5,0.7)';
        c.lineWidth = 2;
        c.strokeRect(x0, r * ph, x1 - x0, ph);
      }
    }
  },
  floorCheck: (c, w, h, rng) => {
    const n = 4;
    for (let i = 0; i < n; i++)
      for (let k = 0; k < n; k++) {
        c.fillStyle = (i + k) % 2 ? '#2c2a28' : '#e6dcc8';
        c.fillRect((i * w) / n, (k * h) / n, w / n, h / n);
      }
    speckle(c, w, h, rng, 200, 0.2);
  },
  floorConcrete: (c, w, h, rng) => {
    c.fillStyle = '#8c8e90';
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 40; i++) {
      c.fillStyle = `rgba(${rng() < 0.5 ? '0,0,0' : '255,255,255'},${rng() * 0.08})`;
      c.beginPath();
      c.arc(rng() * w, rng() * h, 6 + rng() * 22, 0, Math.PI * 2);
      c.fill();
    }
    speckle(c, w, h, rng, 500, 0.25);
    c.strokeStyle = 'rgba(30,30,30,0.5)';
    c.lineWidth = 2;
    c.strokeRect(0, 0, w, h);
  },
  floorTerra: (c, w, h, rng) => {
    for (let i = 0; i < 2; i++)
      for (let k = 0; k < 2; k++) {
        const t = 0.9 + rng() * 0.2;
        c.fillStyle = `rgb(${Math.round(176 * t)},${Math.round(98 * t)},${Math.round(64 * t)})`;
        c.fillRect(i * 64, k * 64, 64, 64);
      }
    c.strokeStyle = 'rgba(60,40,30,0.7)';
    c.lineWidth = 3;
    for (const p of [0, 64, 128]) {
      c.beginPath();
      c.moveTo(p, 0);
      c.lineTo(p, h);
      c.moveTo(0, p);
      c.lineTo(w, p);
      c.stroke();
    }
    speckle(c, w, h, rng, 300, 0.25);
  },
  floorRubber: (c, w, h, rng) => {
    c.fillStyle = '#3a3c3e';
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 8; i++)
      for (let k = 0; k < 8; k++) {
        c.fillStyle = 'rgba(255,255,255,0.1)';
        c.beginPath();
        c.arc(8 + i * 16, 8 + k * 16, 3.2, 0, Math.PI * 2);
        c.fill();
        c.fillStyle = 'rgba(0,0,0,0.3)';
        c.beginPath();
        c.arc(9 + i * 16, 9 + k * 16, 3, 0, Math.PI * 2);
        c.fill();
      }
    speckle(c, w, h, rng, 120, 0.2);
  },
  wallPlaster: (c, w, h, rng) => {
    c.fillStyle = '#e8e6e0';
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 60; i++) {
      c.fillStyle = `rgba(${rng() < 0.5 ? '0,0,0' : '255,255,255'},${rng() * 0.05})`;
      c.beginPath();
      c.arc(rng() * w, rng() * h, 8 + rng() * 26, 0, Math.PI * 2);
      c.fill();
    }
    speckle(c, w, h, rng, 220, 0.08);
  },
  wallTiles: (c, w, h, rng) => {
    c.fillStyle = '#f0f2f0';
    c.fillRect(0, 0, w, h);
    const tw = 16;
    const th = 8;
    for (let r = 0; r < h / th; r++) {
      const off = r % 2 ? tw / 2 : 0;
      for (let i = -1; i < w / tw + 1; i++) {
        const t = 0.96 + rng() * 0.05;
        c.fillStyle = `rgb(${Math.round(240 * t)},${Math.round(243 * t)},${Math.round(241 * t)})`;
        c.fillRect(i * tw + off + 0.5, r * th + 0.5, tw - 1, th - 1);
      }
    }
    c.strokeStyle = 'rgba(120,125,125,0.55)';
    c.lineWidth = 1;
    for (let r = 0; r <= h / th; r++) {
      c.beginPath();
      c.moveTo(0, r * th);
      c.lineTo(w, r * th);
      c.stroke();
    }
  },
  wallBrick: (c, w, h, rng) => {
    c.fillStyle = '#6a5a52';
    c.fillRect(0, 0, w, h);
    const bw = 32;
    const bh = 16;
    for (let r = 0; r < h / bh; r++) {
      const off = r % 2 ? bw / 2 : 0;
      for (let i = -1; i < w / bw + 1; i++) {
        const t = 0.8 + rng() * 0.4;
        c.fillStyle = `rgb(${Math.round(150 * t)},${Math.round(72 * t)},${Math.round(56 * t)})`;
        c.fillRect(i * bw + off + 1.5, r * bh + 1.5, bw - 3, bh - 3);
      }
    }
    speckle(c, w, h, rng, 250, 0.2);
  },
  wallPanel: (c, w, h, rng) => {
    const n = 4;
    for (let i = 0; i < n; i++) {
      const t = 0.85 + rng() * 0.3;
      c.fillStyle = `rgb(${Math.round(98 * t)},${Math.round(66 * t)},${Math.round(40 * t)})`;
      c.fillRect((i * w) / n, 0, w / n, h);
      c.strokeStyle = 'rgba(30,16,8,0.4)';
      for (let g = 0; g < 6; g++) {
        const gx = (i * w) / n + 4 + rng() * (w / n - 8);
        c.beginPath();
        c.moveTo(gx, 0);
        c.lineTo(gx + (rng() - 0.5) * 4, h);
        c.stroke();
      }
      c.strokeStyle = 'rgba(15,8,4,0.8)';
      c.lineWidth = 2;
      c.strokeRect((i * w) / n, 0, w / n, h);
    }
  },
  ceiling: (c, w, h, rng) => {
    c.fillStyle = '#e4e4e0';
    c.fillRect(0, 0, w, h);
    speckle(c, w, h, rng, 700, 0.22);
    c.strokeStyle = 'rgba(110,110,106,0.8)';
    c.lineWidth = 2;
    for (const p of [0, 64, 128]) {
      c.beginPath();
      c.moveTo(p, 0);
      c.lineTo(p, h);
      c.moveTo(0, p);
      c.lineTo(w, p);
      c.stroke();
    }
  },
  ceilingBeams: (c, w, h, rng) => {
    c.fillStyle = '#4a3626';
    c.fillRect(0, 0, w, h);
    speckle(c, w, h, rng, 200, 0.3);
    c.fillStyle = '#2e2016';
    c.fillRect(0, 54, w, 20);
    c.fillStyle = 'rgba(255,255,255,0.06)';
    c.fillRect(0, 54, w, 3);
    c.strokeStyle = 'rgba(20,10,5,0.6)';
    c.lineWidth = 2;
    for (let i = 0; i < 4; i++) {
      c.beginPath();
      c.moveTo(0, i * 32);
      c.lineTo(w, i * 32);
      c.stroke();
    }
  },
  magazines: (c, w, h, rng) => {
    c.fillStyle = '#d8d6d0';
    c.fillRect(0, 0, w, h);
    const cols = [0xd0382c, 0x2a68b8, 0xe8b020, 0x2a9a64, 0x8a3aa0, 0x20a8c0, 0xe86a2a, 0xc8c8c0];
    for (let i = 0; i < 2; i++)
      for (let k = 0; k < 2; k++) {
        const x = i * 64 + 4;
        const y = k * 64 + 3;
        c.fillStyle = css(pick(rng, cols));
        c.fillRect(x, y, 56, 58);
        c.fillStyle = 'rgba(255,255,255,0.9)';
        c.fillRect(x + 4, y + 4, 48, 9);
        c.fillStyle = css(pick(rng, cols));
        c.beginPath();
        c.arc(x + 28, y + 34, 13, 0, Math.PI * 2);
        c.fill();
        c.fillStyle = 'rgba(255,255,255,0.75)';
        for (let l = 0; l < 3; l++) c.fillRect(x + 4, y + 49 + l * 3, 20 + rng() * 26, 1.6);
      }
  },
  candy: (c, w, h, rng) => {
    c.fillStyle = '#26202a';
    c.fillRect(0, 0, w, h);
    const cols = [0xff4a6a, 0xffc22a, 0x4ad06a, 0x4aa8ff, 0xff8a2a, 0xc86aff, 0xffffff];
    for (let i = 0; i < 140; i++) {
      c.fillStyle = css(pick(rng, cols));
      c.beginPath();
      c.arc(4 + rng() * (w - 8), 4 + rng() * (h - 8), 3 + rng() * 5, 0, Math.PI * 2);
      c.fill();
      c.fillStyle = 'rgba(255,255,255,0.35)';
      c.fillRect(2 + rng() * (w - 6), 2 + rng() * (h - 6), 2, 2);
    }
  },
  bagStripes: (c, w, h, rng) => {
    const cols = [0xd8382a, 0x2a8ad0, 0xe8b820, 0x38a850, 0xe86a2a, 0x8a4ac0, 0x28a8a0, 0xf0e0c8];
    const n = 4;
    for (let i = 0; i < n; i++) {
      const base = pick(rng, cols);
      const x = (i * w) / n;
      c.fillStyle = css(base);
      c.fillRect(x, 0, w / n, h);
      c.fillStyle = 'rgba(0,0,0,0.25)';
      c.fillRect(x, 0, 2, h);
      c.fillStyle = 'rgba(255,255,255,0.88)';
      c.beginPath();
      c.ellipse(x + w / n / 2, h * 0.5, w / n / 2 - 4, h * 0.2, 0, 0, Math.PI * 2);
      c.fill();
      c.fillStyle = css(pick(rng, cols));
      c.fillRect(x + 4, h * 0.46, w / n - 8, 6);
      c.fillStyle = 'rgba(255,255,255,0.4)';
      c.fillRect(x, 0, w / n, 7);
      c.fillRect(x, h - 7, w / n, 7);
    }
  },
  canStripes: (c, w, h, rng) => {
    const cols = [0xd02a2a, 0x2a6ad0, 0x2aa04a, 0xe8c020, 0xc0c0c8, 0x202020, 0xe85a20, 0x8a2ab0];
    const n = 8;
    for (let i = 0; i < n; i++) {
      const base = pick(rng, cols);
      c.fillStyle = css(base);
      c.fillRect((i * w) / n, 0, w / n, h);
      c.fillStyle = 'rgba(255,255,255,0.8)';
      c.fillRect((i * w) / n, h * 0.42, w / n, h * 0.12);
      c.fillStyle = 'rgba(0,0,0,0.28)';
      c.fillRect((i * w) / n, 0, 1.5, h);
      c.fillStyle = 'rgba(255,255,255,0.35)';
      c.fillRect((i * w) / n + 3, 0, 2, h);
      c.fillStyle = 'rgba(210,210,215,0.9)';
      c.fillRect((i * w) / n, 0, w / n, 6);
    }
  },
  boxes: (c, _w, _h, rng) => {
    // Neutrale Schachteln: weiß, grau, sand, mit einem farbigen Streifen, ohne Schrift oder Zeichen.
    const cols = [0xe8e6e0, 0xc8c6c0, 0xd8c8a0, 0x9aa4b0, 0xf0f0ee, 0x8a9098];
    for (let r = 0; r < 4; r++)
      for (let i = 0; i < 4; i++) {
        c.fillStyle = css(pick(rng, cols));
        c.fillRect(i * 32 + 1, r * 32 + 1, 30, 30);
        c.fillStyle = css(pick(rng, [0xb03030, 0x30609a, 0x2a8a50, 0xc89020, 0x404040]));
        c.fillRect(i * 32 + 1, r * 32 + 18, 30, 7);
        c.fillStyle = 'rgba(0,0,0,0.25)';
        c.fillRect(i * 32 + 1, r * 32 + 28, 30, 3);
      }
  },
  fridgeDrinks: (c, w, h, rng) => {
    c.fillStyle = '#e8f0f4';
    c.fillRect(0, 0, w, h);
    const cols = [0xd02a2a, 0x2a6ad0, 0x2aa04a, 0xe8c020, 0x7a3a20, 0xe85a20, 0xf0f0f0, 0x20a8c0, 0x8a2ab0];
    const rows = 4;
    for (let r = 0; r < rows; r++) {
      const y = (r * h) / rows;
      c.fillStyle = '#b8c6cc';
      c.fillRect(0, y + h / rows - 5, w, 4);
      let x = 3;
      while (x < w - 8) {
        const bottle = rng() < 0.55;
        const bw = bottle ? 9 : 11;
        const bh = bottle ? 26 : 19;
        const col = pick(rng, cols);
        const by = y + h / rows - 5 - bh;
        c.fillStyle = css(col);
        c.fillRect(x, by + (bottle ? 8 : 0), bw, bh - (bottle ? 8 : 0));
        if (bottle) c.fillRect(x + 2.5, by, bw - 5, 9);
        c.fillStyle = 'rgba(255,255,255,0.85)';
        c.fillRect(x + 1, by + bh * 0.45, bw - 2, 5);
        c.fillStyle = 'rgba(255,255,255,0.35)';
        c.fillRect(x + 1.5, by + (bottle ? 8 : 1), 1.5, bh - 10);
        x += bw + 1.5;
      }
    }
  },
  shelfGoods: (c, w, h, rng) => {
    c.fillStyle = '#c4beb2';
    c.fillRect(0, 0, w, h);
    const cols = [0xd8382a, 0x2a8ad0, 0xe8b820, 0x38a850, 0xe86a2a, 0xf0e0c8, 0x8a4ac0, 0x4a4a52];
    const rows = 4;
    for (let r = 0; r < rows; r++) {
      const y = (r * h) / rows;
      c.fillStyle = '#7a756c';
      c.fillRect(0, y + h / rows - 4, w, 4);
      let x = 2;
      while (x < w - 8) {
        const bw = 8 + Math.floor(rng() * 9);
        const bh = 14 + Math.floor(rng() * 14);
        c.fillStyle = css(pick(rng, cols));
        c.fillRect(x, y + h / rows - 4 - bh, bw, bh);
        c.fillStyle = 'rgba(255,255,255,0.75)';
        c.fillRect(x + 1, y + h / rows - 4 - bh * 0.55, bw - 2, 5);
        x += bw + 1;
      }
    }
  },
  lotto: (c, w, h, rng) => {
    c.fillStyle = '#1c2a4a';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#ffd23a';
    c.fillRect(0, 0, w, 22);
    text(c, 'TIPPEN & GEWINNEN', w / 2, 11, 12, '#1c2a4a', 'center');
    for (let i = 0; i < 7; i++)
      for (let k = 0; k < 6; k++) {
        c.fillStyle = k === 5 ? '#ffd23a' : '#ffffff';
        c.beginPath();
        c.arc(12 + i * 17, 38 + k * 14, 5.5, 0, Math.PI * 2);
        c.fill();
        text(c, String(1 + Math.floor(rng() * 49)), 12 + i * 17, 38 + k * 14, 6, '#1c2a4a', 'center');
      }
  },
  bottlesBack: (c, w, h, rng) => {
    c.fillStyle = '#1a1210';
    c.fillRect(0, 0, w, h);
    const cols = [0x8a5a20, 0x2a6a3a, 0xd8d0b0, 0x7a2020, 0xc8a030, 0x3a5a8a, 0xb0b0a8, 0x502a14];
    const rows = 3;
    for (let r = 0; r < rows; r++) {
      const y = ((r + 1) * h) / rows - 6;
      c.fillStyle = '#6a5038';
      c.fillRect(0, y, w, 5);
      let x = 4;
      while (x < w - 12) {
        const bh = 22 + Math.floor(rng() * 14);
        const bw = 9 + Math.floor(rng() * 4);
        const col = pick(rng, cols);
        c.fillStyle = css(col);
        c.fillRect(x, y - bh, bw, bh);
        c.fillRect(x + bw * 0.3, y - bh - 10, bw * 0.4, 11);
        c.fillStyle = 'rgba(255,255,255,0.35)';
        c.fillRect(x + 1.5, y - bh + 4, 2, bh - 8);
        c.fillStyle = 'rgba(240,230,200,0.9)';
        c.fillRect(x + 1, y - bh * 0.55, bw - 2, 8);
        x += bw + 3;
      }
    }
  },
  breadRack: (c, w, h, rng) => {
    c.fillStyle = '#6a4a30';
    c.fillRect(0, 0, w, h);
    const rows = 4;
    for (let r = 0; r < rows; r++) {
      const y = (r * h) / rows;
      c.fillStyle = '#3a2818';
      c.fillRect(0, y + h / rows - 4, w, 4);
      let x = 4;
      while (x < w - 20) {
        const bw = 18 + rng() * 14;
        const bh = 14 + rng() * 7;
        const t = 0.8 + rng() * 0.35;
        c.fillStyle = `rgb(${Math.round(190 * t)},${Math.round(130 * t)},${Math.round(70 * t)})`;
        c.beginPath();
        c.ellipse(x + bw / 2, y + h / rows - 4 - bh / 2, bw / 2, bh / 2, 0, 0, Math.PI * 2);
        c.fill();
        c.strokeStyle = 'rgba(120,70,30,0.9)';
        c.lineWidth = 1.5;
        for (let s = 0; s < 3; s++) {
          c.beginPath();
          c.moveTo(x + bw * (0.25 + s * 0.2), y + h / rows - 4 - bh * 0.8);
          c.lineTo(x + bw * (0.32 + s * 0.2), y + h / rows - 4 - bh * 0.2);
          c.stroke();
        }
        x += bw + 3;
      }
    }
  },
  pastry: (c, w, h, rng) => {
    c.fillStyle = '#f0eadc';
    c.fillRect(0, 0, w, h);
    for (let i = 0; i < 4; i++)
      for (let k = 0; k < 3; k++) {
        const x = 16 + i * 32;
        const y = 22 + k * 36;
        const t = 0.85 + rng() * 0.3;
        c.fillStyle = `rgb(${Math.round(214 * t)},${Math.round(160 * t)},${Math.round(92 * t)})`;
        c.beginPath();
        c.ellipse(x, y, 12, 9, 0, 0, Math.PI * 2);
        c.fill();
        if (rng() < 0.6) {
          c.fillStyle = css(pick(rng, [0xf4ece0, 0x6a3a20, 0xd04a5a, 0xf0c050]));
          c.beginPath();
          c.ellipse(x, y - 1, 8, 5, 0, 0, Math.PI * 2);
          c.fill();
        }
        c.fillStyle = 'rgba(255,255,255,0.35)';
        c.fillRect(x - 6, y - 5, 4, 2);
      }
  },
  soapBoxes: (c, _w, _h, rng) => {
    const cols = [0x2a78d0, 0xe8a020, 0x28a860, 0xd83a58, 0x8a50c8];
    for (let i = 0; i < 4; i++) {
      const col = pick(rng, cols);
      c.fillStyle = css(col);
      c.fillRect(i * 32 + 1, 4, 30, 120);
      c.fillStyle = 'rgba(255,255,255,0.9)';
      c.fillRect(i * 32 + 4, 40, 24, 30);
      c.fillStyle = css(col);
      c.beginPath();
      c.arc(i * 32 + 16, 55, 7, 0, Math.PI * 2);
      c.fill();
      c.fillStyle = 'rgba(0,0,0,0.25)';
      c.fillRect(i * 32 + 1, 4, 2, 120);
    }
  },
  washerFront: (c, w, h) => {
    c.fillStyle = '#e4e8ec';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#c4cad0';
    c.fillRect(0, 0, w, 26);
    c.fillStyle = '#10241a';
    c.fillRect(8, 6, 34, 14);
    text(c, '40°', 25, 13, 11, '#7dff9a', 'center');
    c.fillStyle = '#7a8088';
    c.beginPath();
    c.arc(w - 26, 13, 8, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = '#2a2e32';
    c.fillRect(w - 62, 8, 14, 3);
    const g = c.createRadialGradient(w / 2 - 6, h / 2 + 12 - 6, 4, w / 2, h / 2 + 12, 42);
    g.addColorStop(0, '#6a8aa0');
    g.addColorStop(0.55, '#1c2a36');
    g.addColorStop(1, '#0c1218');
    c.fillStyle = g;
    c.beginPath();
    c.arc(w / 2, h / 2 + 12, 40, 0, Math.PI * 2);
    c.fill();
    c.strokeStyle = '#9aa2aa';
    c.lineWidth = 6;
    c.stroke();
    c.fillStyle = 'rgba(255,255,255,0.35)';
    c.beginPath();
    c.ellipse(w / 2 - 14, h / 2 - 2, 9, 5, -0.7, 0, Math.PI * 2);
    c.fill();
  },
  dryerFront: (c, w, h) => {
    c.fillStyle = '#d4d8dc';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#2a3a58';
    c.fillRect(0, 0, w, 26);
    c.fillStyle = '#10241a';
    c.fillRect(8, 6, 34, 14);
    text(c, '45', 25, 13, 11, '#ffc45a', 'center');
    c.fillStyle = '#c8ccd0';
    c.beginPath();
    c.arc(w - 24, 13, 8, 0, Math.PI * 2);
    c.fill();
    const g = c.createRadialGradient(w / 2 - 6, h / 2 + 12 - 6, 4, w / 2, h / 2 + 12, 42);
    g.addColorStop(0, '#7a98ac');
    g.addColorStop(0.6, '#26323c');
    g.addColorStop(1, '#10181e');
    c.fillStyle = g;
    c.beginPath();
    c.arc(w / 2, h / 2 + 12, 40, 0, Math.PI * 2);
    c.fill();
    c.strokeStyle = '#8a9298';
    c.lineWidth = 7;
    c.stroke();
    c.fillStyle = 'rgba(255,255,255,0.3)';
    c.beginPath();
    c.ellipse(w / 2 - 14, h / 2 - 2, 9, 5, -0.7, 0, Math.PI * 2);
    c.fill();
  },
  arcade: (c, w, h, rng) => {
    c.fillStyle = '#16102a';
    c.fillRect(0, 0, w, h);
    const g = c.createLinearGradient(0, 0, w, 0);
    g.addColorStop(0, '#ff3a8a');
    g.addColorStop(0.5, '#ffd23a');
    g.addColorStop(1, '#3ac8ff');
    c.fillStyle = g;
    c.fillRect(8, 8, w - 16, 28);
    text(c, 'SPIELE', w / 2, 22, 18, '#16102a', 'center');
    c.fillStyle = '#04060c';
    c.fillRect(12, 46, w - 24, 100);
    for (let i = 0; i < 40; i++) {
      c.fillStyle = css(pick(rng, [0x3aff7a, 0xff3a5a, 0x3ac8ff, 0xffd23a, 0xffffff]));
      const s = 3 + rng() * 7;
      c.fillRect(16 + rng() * (w - 40), 50 + rng() * 90, s, s);
    }
    c.fillStyle = '#2a2250';
    c.fillRect(8, 160, w - 16, 60);
    c.fillStyle = '#d02a2a';
    c.beginPath();
    c.arc(32, 190, 9, 0, Math.PI * 2);
    c.fill();
    for (let i = 0; i < 3; i++) {
      c.fillStyle = css([0x3aff7a, 0xffd23a, 0x3ac8ff][i]);
      c.beginPath();
      c.arc(70 + i * 16, 185 + (i % 2) * 8, 6, 0, Math.PI * 2);
      c.fill();
    }
    c.fillStyle = '#10101a';
    c.fillRect(8, 230, w - 16, 20);
  },
  dartboard: (c, w, h) => {
    c.fillStyle = '#2a1c14';
    c.fillRect(0, 0, w, h);
    const cx = w / 2;
    const cy = h / 2;
    c.fillStyle = '#14100e';
    c.beginPath();
    c.arc(cx, cy, 62, 0, Math.PI * 2);
    c.fill();
    for (let i = 0; i < 20; i++) {
      const a0 = (i / 20) * Math.PI * 2 - Math.PI / 2 - Math.PI / 20;
      const a1 = a0 + Math.PI / 10;
      const light = i % 2 === 0;
      for (const [r0, r1, ring] of [
        [10, 52, 0],
        [52, 56, 1],
        [34, 38, 1],
      ] as const) {
        const red = ring === 1;
        c.fillStyle = red ? (light ? '#d02a2a' : '#1f9a50') : light ? '#e8d8a8' : '#1a1614';
        c.beginPath();
        c.arc(cx, cy, r1, a0, a1);
        c.arc(cx, cy, r0, a1, a0, true);
        c.closePath();
        c.fill();
      }
    }
    c.fillStyle = '#1f9a50';
    c.beginPath();
    c.arc(cx, cy, 10, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = '#d02a2a';
    c.beginPath();
    c.arc(cx, cy, 4.5, 0, Math.PI * 2);
    c.fill();
  },
  mirror: (c, w, h) => {
    const g = c.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, '#6a5a48');
    g.addColorStop(0.35, '#a89a82');
    g.addColorStop(0.5, '#d8cdb4');
    g.addColorStop(0.65, '#a89a82');
    g.addColorStop(1, '#54483a');
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    c.strokeStyle = 'rgba(255,255,255,0.14)';
    c.lineWidth = 14;
    for (let i = -2; i < 8; i++) {
      c.beginPath();
      c.moveTo(i * 60, h);
      c.lineTo(i * 60 + 90, 0);
      c.stroke();
    }
  },
  keg: (c, w, h) => {
    c.fillStyle = '#b4bac0';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#8a9096';
    for (const y of [10, 52, 76, 118]) c.fillRect(0, y, w, 7);
    c.fillStyle = 'rgba(255,255,255,0.5)';
    c.fillRect(20, 0, 12, h);
  },
  register: (c, w, h) => {
    c.fillStyle = '#2a2e34';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#10241a';
    c.fillRect(14, 14, 100, 28);
    text(c, '3,40', 106, 28, 20, '#7dff9a', 'right');
    for (let i = 0; i < 4; i++)
      for (let k = 0; k < 3; k++) {
        c.fillStyle = '#8a9098';
        c.fillRect(18 + i * 26, 56 + k * 22, 20, 16);
      }
  },
  menuSnack: (c, w, h, rng) => {
    c.fillStyle = '#1a1614';
    c.fillRect(0, 0, w, h);
    c.strokeStyle = '#d8a030';
    c.lineWidth = 6;
    c.strokeRect(6, 6, w - 12, h - 12);
    text(c, 'SPEISEN', w / 2, 30, 26, '#ffd23a', 'center');
    const rows: [string, string][] = [
      ['Döner im Brot', '6,50'],
      ['Dürüm', '7,00'],
      ['Döner-Teller', '9,50'],
      ['Falafel-Tasche', '6,00'],
      ['Pommes', '3,00'],
      ['Currywurst', '4,50'],
      ['Ayran', '1,50'],
      ['Cola 0,33', '2,00'],
    ];
    rows.forEach(([name, price], i) => {
      const y = 62 + i * 23;
      text(c, name, 22, y, 15, '#f4ecd8');
      text(c, price, w - 22, y, 15, '#ffd23a', 'right');
      c.fillStyle = 'rgba(244,236,216,0.25)';
      c.fillRect(22, y + 10, w - 44, 1);
    });
    speckle(c, w, h, rng, 120, 0.1, false);
  },
  menuBakery: (c, w, h, rng) => {
    c.fillStyle = '#243a2c';
    c.fillRect(0, 0, w, h);
    c.strokeStyle = '#f0e6c8';
    c.lineWidth = 4;
    c.strokeRect(8, 8, w - 16, h - 16);
    text(c, 'HEUTE FRISCH', w / 2, 32, 22, '#f8f0d8', 'center');
    const rows: [string, string][] = [
      ['Brötchen', '0,45'],
      ['Mehrkorn', '0,60'],
      ['Roggenbrot 750 g', '3,90'],
      ['Laugenbrezel', '1,20'],
      ['Puddingteilchen', '1,80'],
      ['Apfeltasche', '2,20'],
      ['Kaffee', '2,40'],
    ];
    rows.forEach(([name, price], i) => {
      const y = 66 + i * 26;
      text(c, name, 24, y, 15, '#f8f0d8');
      text(c, price, w - 24, y, 15, '#ffd890', 'right');
    });
    speckle(c, w, h, rng, 150, 0.12, false);
  },
  priceSpaeti: (c, w, h) => {
    c.fillStyle = '#f4f0e0';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#c0281f';
    c.fillRect(0, 0, w, 28);
    text(c, 'HEUTE IM ANGEBOT', w / 2, 14, 17, '#fff4e0', 'center');
    const rows: [string, string][] = [
      ['Pils 0,5 l', '1,19'],
      ['Kölsch 0,33', '0,99'],
      ['Mate 0,5 l', '1,69'],
      ['Wasser 1,5 l', '0,79'],
      ['Chips groß', '1,99'],
    ];
    rows.forEach(([name, price], i) => {
      const y = 46 + i * 15;
      text(c, name, 14, y, 11, '#2a2420', 'left');
      text(c, price, w - 14, y, 12, '#c0281f', 'right');
    });
  },
  drinksPub: (c, w, h, rng) => {
    c.fillStyle = '#20241f';
    c.fillRect(0, 0, w, h);
    c.strokeStyle = '#b89a60';
    c.lineWidth = 8;
    c.strokeRect(4, 4, w - 8, h - 8);
    text(c, 'GETRÄNKE', w / 2, 30, 24, '#f4ecd8', 'center');
    const rows: [string, string][] = [
      ['Kölsch 0,2', '1,90'],
      ['Pils 0,3', '2,80'],
      ['Alt 0,3', '2,80'],
      ['Weizen 0,5', '4,20'],
      ['Korn 2 cl', '1,80'],
      ['Cola / Spezi', '2,60'],
      ['Wasser', '2,20'],
      ['Frikadelle', '1,50'],
    ];
    rows.forEach(([name, price], i) => {
      const y = 62 + i * 23;
      text(c, name, 24, y, 16, '#f4ecd8');
      text(c, price, w - 24, y, 16, '#ffd890', 'right');
    });
    speckle(c, w, h, rng, 180, 0.16, false);
  },
  signOpen: (c, w, h) => {
    c.fillStyle = '#05050a';
    c.fillRect(0, 0, w, h);
    neon(c, 'GEÖFFNET', w / 2, h / 2, 44, 0xff4a5a);
  },
  signClosed: (c, w, h) => {
    // Pappschild an der Tür: weiß mit roter Schrift, ein Loch zum Aufhängen.
    c.fillStyle = '#e8e4da';
    c.fillRect(0, 0, w, h);
    c.strokeStyle = '#b02a22';
    c.lineWidth = 6;
    c.strokeRect(5, 5, w - 10, h - 10);
    c.fillStyle = '#8a8a86';
    c.beginPath();
    c.arc(w / 2, 14, 5, 0, Math.PI * 2);
    c.fill();
    text(c, 'GESCHLOSSEN', w / 2, h * 0.58, 30, '#b02a22', 'center');
  },
  signBeer: (c, w, h) => {
    c.fillStyle = '#05050a';
    c.fillRect(0, 0, w, h);
    neon(c, 'KÖLSCH', w / 2, h * 0.38, 44, 0xffb02a);
    neon(c, 'vom Fass', w / 2, h * 0.76, 26, 0x58d8ff);
  },
  signWash: (c, w, h) => {
    c.fillStyle = '#2a5aa8';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#ffffff';
    c.fillRect(6, 6, w - 12, h - 12);
    c.fillStyle = '#2a5aa8';
    c.fillRect(10, 10, w - 20, h - 20);
    text(c, 'SELBSTBEDIENUNG', w / 2, h * 0.34, 24, '#ffffff', 'center');
    text(c, 'täglich 7 – 22 Uhr', w / 2, h * 0.7, 20, '#cfe4ff', 'center');
  },
  signPrivate: (c, w, h) => {
    c.fillStyle = '#c4c8cc';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#b02a22';
    c.fillRect(10, 40, w - 20, 48);
    text(c, 'PRIVAT', w / 2, 64, 26, '#ffffff', 'center');
  },
  signToilet: (c, w, h) => {
    c.fillStyle = '#2a4a8a';
    c.fillRect(0, 0, w, h);
    text(c, 'WC', w / 2, h / 2, 56, '#ffffff', 'center');
  },
  posterA: (c, w, h, rng) => {
    c.fillStyle = '#e8d0a0';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#c8302a';
    c.beginPath();
    c.arc(w / 2, 90, 50, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = '#1a1614';
    c.fillRect(10, 160, w - 20, 8);
    text(c, 'NACHTSCHICHT', w / 2, 188, 17, '#1a1614', 'center');
    text(c, 'live · Sa 22 Uhr', w / 2, 212, 12, '#5a2a1a', 'center');
    speckle(c, w, h, rng, 120, 0.15);
  },
  posterB: (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, '#2a1a5a');
    g.addColorStop(1, '#d83a8a');
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#ffd23a';
    c.beginPath();
    c.moveTo(20, 150);
    c.lineTo(w / 2, 40);
    c.lineTo(w - 20, 150);
    c.closePath();
    c.fill();
    text(c, 'KAIKONZERT', w / 2, 188, 20, '#ffffff', 'center');
    text(c, 'Freitag · Eintritt frei', w / 2, 214, 11, '#ffe0f0', 'center');
  },
  posterC: (c, w, h) => {
    c.fillStyle = '#14202a';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#58d8ff';
    for (let i = 0; i < 6; i++) c.fillRect(14 + i * 18, 150 - i * 20, 12, 40 + i * 20);
    text(c, 'DOMBLICK', w / 2, 30, 20, '#f0f0f0', 'center');
    text(c, 'Straßenfest Südstadt', w / 2, 214, 11, '#cfe4f0', 'center');
  },
  washRules: (c, w, h) => {
    c.fillStyle = '#f4f4f0';
    c.fillRect(0, 0, w, h);
    c.fillStyle = '#2a5aa8';
    c.fillRect(0, 0, w, 24);
    text(c, 'SO GEHT’S', w / 2, 12, 15, '#ffffff', 'center');
    ['Wäsche einfüllen', 'Münzen einwerfen', 'Programm wählen', 'Trockner nach 20 Min.'].forEach((s, i) => {
      text(c, `${i + 1}  ${s}`, 10, 44 + i * 20, 11, '#2a2a30', 'left', false);
    });
  },
  clock: (c, w, h) => {
    c.fillStyle = '#2a2a2a';
    c.beginPath();
    c.arc(w / 2, h / 2, 60, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = '#f4f2ea';
    c.beginPath();
    c.arc(w / 2, h / 2, 54, 0, Math.PI * 2);
    c.fill();
    c.strokeStyle = '#1a1a1a';
    c.lineWidth = 3;
    for (let i = 0; i < 12; i++) {
      const a = (i / 12) * Math.PI * 2;
      c.beginPath();
      c.moveTo(w / 2 + Math.sin(a) * 44, h / 2 - Math.cos(a) * 44);
      c.lineTo(w / 2 + Math.sin(a) * 52, h / 2 - Math.cos(a) * 52);
      c.stroke();
    }
    c.lineWidth = 4;
    c.beginPath();
    c.moveTo(w / 2, h / 2);
    c.lineTo(w / 2 + 22, h / 2 - 22);
    c.moveTo(w / 2, h / 2);
    c.lineTo(w / 2 - 6, h / 2 - 40);
    c.stroke();
  },
  sticker: (c, w, h) => {
    c.fillStyle = '#f8f4e8';
    c.beginPath();
    c.arc(w / 2, h / 2, 56, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = '#c0281f';
    c.beginPath();
    c.arc(w / 2, h / 2, 46, 0, Math.PI * 2);
    c.fill();
    text(c, 'KARTE', w / 2, h / 2 - 8, 18, '#ffffff', 'center');
    text(c, 'möglich', w / 2, h / 2 + 12, 14, '#fff4e0', 'center', false);
  },
};

/** Malt den Bogen (einmal, im Browser) und gibt die Textur zurück. */
export function paintInteriorAtlas(): CanvasTexture {
  const { canvas, ctx } = makeCanvas(ATLAS_SIZE, ATLAS_HEIGHT);
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, ATLAS_SIZE, ATLAS_HEIGHT);
  for (const [name] of TEXTURES) {
    const rect = texRect(name);
    ctx.save();
    ctx.beginPath();
    ctx.rect(rect.x, rect.y, rect.w, rect.h);
    ctx.clip();
    ctx.translate(rect.x, rect.y);
    PAINTERS[name](ctx, rect.w, rect.h, keyedRandom(`interior:atlas:${name}`));
    ctx.restore();
  }
  const texture = new CanvasTexture(canvas);
  texture.colorSpace = SRGBColorSpace;
  texture.minFilter = LinearMipmapLinearFilter;
  texture.magFilter = LinearFilter;
  texture.anisotropy = 4;
  texture.generateMipmaps = true;
  return texture;
}
