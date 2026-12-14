// Texturen für Bäume und Straßenmöbel, im Code gemalt: Blätter (mit Durchsicht), ein Druck-Atlas für alles, was
// bedruckt ist (Plakate der Litfaßsäule, Leuchtwerbung im Wartehäuschen, Verkehrsschilder, Haltestellenschild,
// Zeitungen, Getränkekisten, Kreidetafel) und ein Atlas für Flecken auf dem Boden (Gullydeckel, Kanaldeckel, Laub,
// Müll). Alle Inhalte sind erfunden: keine echten Marken, Bands oder Firmen.

import type { CanvasTexture } from 'three';
import { keyedRandom } from '../../core';
import {
  blob,
  box,
  bumpToNormal,
  type Color,
  css,
  gray,
  HAND_FONT,
  type Layers,
  line,
  makeCanvas,
  mix,
  noise,
  SERIF_FONT,
  shade,
  smoothTexture,
  text,
} from './canvas';

export interface PrintTile {
  u0: number;
  v0: number;
  u1: number;
  v1: number;
}

export interface PrintAtlas {
  map: CanvasTexture;
  glow: CanvasTexture;
  normal: CanvasTexture | null;
  tile(id: string): PrintTile;
  dispose(): void;
}

interface Cell {
  id: string;
  /** Größe in Metern. */
  w: number;
  h: number;
  paint(t: Layers): void;
}

/** Packt Zellen in Reihen und malt sie in ein Bild (density Pixel pro Meter). */
function buildPrintAtlas(cells: readonly Cell[], density: number, size: number, withNormal = false): PrintAtlas {
  const color = makeCanvas(size, size);
  const glow = makeCanvas(size, size);
  const bump = makeCanvas(withNormal ? size : 1, withNormal ? size : 1);
  const rough = makeCanvas(1, 1);
  color.ctx.clearRect(0, 0, size, size);
  glow.ctx.fillStyle = '#000';
  glow.ctx.fillRect(0, 0, size, size);
  bump.ctx.fillStyle = gray(0.5);
  bump.ctx.fillRect(0, 0, size, size);
  const tiles = new Map<string, PrintTile>();
  const pad = 4;
  let x = pad;
  let y = pad;
  let row = 0;
  for (const cell of [...cells].sort((a, b) => b.h - a.h)) {
    const pw = Math.round(cell.w * density);
    const ph = Math.round(cell.h * density);
    if (x + pw + pad > size) {
      x = pad;
      y += row + pad * 2;
      row = 0;
    }
    if (y + ph > size) throw new Error(`Druck-Atlas zu klein für ${cell.id}`);
    for (const ctx of [color.ctx, glow.ctx, bump.ctx, rough.ctx]) {
      ctx.save();
      ctx.setTransform(density, 0, 0, density, x, y);
      ctx.beginPath();
      ctx.rect(0, 0, cell.w, cell.h);
      ctx.clip();
    }
    cell.paint({
      color: color.ctx,
      glow: glow.ctx,
      bump: bump.ctx,
      rough: rough.ctx,
      w: cell.w,
      h: cell.h,
      d: density,
    });
    for (const ctx of [color.ctx, glow.ctx, bump.ctx, rough.ctx]) ctx.restore();
    // Ein halbes Pixel nach innen, damit die Nachbarzelle nicht hineinblutet.
    tiles.set(cell.id, {
      u0: (x + 0.5) / size,
      u1: (x + pw - 0.5) / size,
      v1: 1 - (y + 0.5) / size,
      v0: 1 - (y + ph - 0.5) / size,
    });
    x += pw + pad * 2;
    row = Math.max(row, ph);
  }
  const map = smoothTexture(color.canvas, true);
  const glowMap = smoothTexture(glow.canvas, true);
  const normal = withNormal ? smoothTexture(bumpToNormal(bump.canvas, 3, false), false) : null;
  return {
    map,
    glow: glowMap,
    normal,
    tile(id) {
      const tile = tiles.get(id);
      if (!tile) throw new Error(`Druck ${id} fehlt.`);
      return tile;
    },
    dispose() {
      map.dispose();
      glowMap.dispose();
      normal?.dispose();
    },
  };
}

const pick = <T>(rng: () => number, list: readonly T[]): T => list[Math.floor(rng() * list.length)];

/** Erfundene Plakate (wie an den Häusern, hier groß für Litfaßsäule und Wartehäuschen). */
const ADS: readonly { title: string; sub: string; bg: Color; fg: Color; accent: Color }[] = [
  { title: 'SÜDSTADT JAZZ', sub: 'FESTIVAL · 3 TAGE', bg: 0x1a2a4a, fg: 0xf2d13a, accent: 0xe84a8a },
  { title: 'KÖLSCH DES MONATS', sub: 'BRAUHAUS AM RING', bg: 0xf2e6c8, fg: 0x8a2a1a, accent: 0xd8a820 },
  { title: 'STADTLAUF', sub: 'RUND UMS TOR', bg: 0x2a8ab0, fg: 0xffffff, accent: 0xf27a2a },
  { title: 'MOONLIGHT KINO', sub: 'OPEN AIR AM RHEIN', bg: 0x101014, fg: 0xc890ff, accent: 0x58d8ff },
  { title: 'TRÖDEL & KRAM', sub: 'JEDEN SONNTAG', bg: 0xe8d0a0, fg: 0x3a2a1c, accent: 0xc0281f },
  { title: 'DIE NACHTEULEN', sub: 'LIVE IM KELLER 12', bg: 0x2a1430, fg: 0xff9a3a, accent: 0xffffff },
  { title: 'NEU: EISTEE', sub: 'KALT. SÜSS. KÖLSCH.', bg: 0xf0d8e0, fg: 0x8a2a4a, accent: 0x2a6a3a },
  { title: 'THEATER IM BAHNHOF', sub: 'PREMIERE', bg: 0xc0281f, fg: 0xfff4e0, accent: 0x101010 },
];

function poster(t: Layers, x: number, y: number, w: number, h: number, ad: (typeof ADS)[number], glow = 0): void {
  box(t, x, y, w, h, { color: ad.bg });
  const c = t.color;
  // Großes Motiv: Kreise und Streifen.
  blob(c, x + w * 0.5, y + h * 0.42, w * 0.5, w * 0.5, ad.accent, 0.7);
  for (let i = 0; i < 3; i++) box(t, x, y + h * (0.62 + i * 0.05), w, h * 0.02, { color: mix(ad.bg, ad.accent, 0.5) });
  text(t, ad.title, x + w / 2, y + h * 0.2, h * 0.07, ad.fg, { maxWidth: w * 0.9, weight: '900' });
  text(t, ad.sub, x + w / 2, y + h * 0.88, h * 0.035, ad.fg, { maxWidth: w * 0.85 });
  noise(c, x, y, w, h, 'cloud', 1, 0.12);
  if (glow > 0) {
    // Hinterleuchtet: dasselbe Plakat noch einmal auf die Leucht-Schicht, etwas gedämpft.
    poster({ ...t, color: t.glow }, x, y, w, h, ad);
    t.glow.fillStyle = css(0x000000, 1 - glow);
    t.glow.fillRect(x, y, w, h);
  }
}

function signCircle(t: Layers, ring: Color, fill: Color, draw: () => void): void {
  const c = t.color;
  const r = t.w / 2;
  c.fillStyle = '#ffffff';
  c.beginPath();
  c.arc(r, r, r * 0.98, 0, Math.PI * 2);
  c.fill();
  c.fillStyle = css(ring);
  c.beginPath();
  c.arc(r, r, r * 0.92, 0, Math.PI * 2);
  c.fill();
  c.fillStyle = css(fill);
  c.beginPath();
  c.arc(r, r, r * 0.72, 0, Math.PI * 2);
  c.fill();
  draw();
}

/** Bedruckte Flächen der Straßenmöbel. */
export function buildPrints(): PrintAtlas {
  const rng = keyedRandom('prints');
  const cells: Cell[] = [
    { id: 'white', w: 0.1, h: 0.1, paint: (t) => box(t, 0, 0, t.w, t.h, { color: 0xffffff }) },
    {
      // Litfaßsäule: rundum Plakate nebeneinander, oben und unten ein Rand.
      id: 'litfass',
      w: 3.8,
      h: 2.4,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x2a3a2a });
        const n = 5;
        for (let i = 0; i < n; i++) {
          const ad = ADS[(i * 3 + 1) % ADS.length];
          poster(t, 0.04 + (i * t.w) / n, 0.08, t.w / n - 0.08, t.h - 0.16, ad);
        }
        noise(t.color, 0, 0, t.w, t.h, 'cloud', 2, 0.18);
      },
    },
    ...ADS.slice(0, 4).map((ad, i) => ({
      id: `ad:${i}`,
      w: 1.2,
      h: 1.75,
      paint: (t: Layers) => poster(t, 0, 0, t.w, t.h, ad, 0.85),
    })),
    {
      id: 'sign:30',
      w: 0.6,
      h: 0.6,
      paint: (t) =>
        signCircle(t, 0xd02a1f, 0xffffff, () => text(t, '30', t.w / 2, t.h * 0.66, 0.2, 0x101010, { weight: 'bold' })),
    },
    {
      id: 'sign:noparking',
      w: 0.6,
      h: 0.6,
      paint: (t) =>
        signCircle(t, 0xd02a1f, 0x1e4a9a, () => {
          line(t.color, [0.14, 0.14, 0.46, 0.46], '#d02a1f', 0.06);
          line(t.color, [0.46, 0.14, 0.14, 0.46], '#d02a1f', 0.06);
        }),
    },
    {
      id: 'sign:yield',
      w: 0.6,
      h: 0.6,
      paint: (t) => {
        const c = t.color;
        c.fillStyle = '#ffffff';
        c.beginPath();
        c.moveTo(0.01, 0.06);
        c.lineTo(0.59, 0.06);
        c.lineTo(0.3, 0.57);
        c.closePath();
        c.fill();
        c.strokeStyle = '#d02a1f';
        c.lineWidth = 0.06;
        c.lineJoin = 'round';
        c.stroke();
      },
    },
    {
      id: 'sign:oneway',
      w: 0.8,
      h: 0.3,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x1e4a9a, radius: 0.03 });
        const c = t.color;
        c.fillStyle = '#ffffff';
        c.beginPath();
        c.moveTo(0.1, 0.12);
        c.lineTo(0.55, 0.12);
        c.lineTo(0.55, 0.06);
        c.lineTo(0.72, 0.15);
        c.lineTo(0.55, 0.24);
        c.lineTo(0.55, 0.18);
        c.lineTo(0.1, 0.18);
        c.closePath();
        c.fill();
      },
    },
    {
      id: 'sign:crossing',
      w: 0.6,
      h: 0.6,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x1e4a9a, radius: 0.04 });
        const c = t.color;
        c.fillStyle = '#ffffff';
        c.beginPath();
        c.moveTo(0.3, 0.06);
        c.lineTo(0.54, 0.5);
        c.lineTo(0.06, 0.5);
        c.closePath();
        c.fill();
        box(t, 0.18, 0.42, 0.24, 0.04, { color: 0x101010 });
        blob(t.color, 0.3, 0.24, 0.04, 0.04, 0x101010, 1);
        line(t.color, [0.3, 0.27, 0.28, 0.4], '#101010', 0.03);
      },
    },
    {
      // Haltestellenschild: grüner Kreis, gelbes Feld, schwarzes H.
      id: 'sign:stop',
      w: 0.5,
      h: 0.5,
      paint: (t) =>
        signCircle(t, 0x2a8a3a, 0xf2d13a, () => text(t, 'H', t.w / 2, t.h * 0.67, 0.2, 0x1a5a2a, { weight: 'bold' })),
    },
    {
      // Fahrplan im Wartehäuschen.
      id: 'timetable',
      w: 0.5,
      h: 0.7,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0xf4f2ea });
        box(t, 0, 0, t.w, 0.08, { color: 0xd02a1f });
        text(t, 'CHLODWIGPLATZ', t.w / 2, 0.06, 0.03, 0xffffff, { maxWidth: 0.45 });
        for (let i = 0; i < 14; i++) box(t, 0.04, 0.12 + i * 0.04, 0.3 + rng() * 0.12, 0.012, { color: 0x404040 });
        t.glow.fillStyle = css(0x606058);
        t.glow.fillRect(0, 0, t.w, t.h);
      },
    },
    {
      // Zeitungsständer: bunte Titelseiten nebeneinander.
      id: 'papers',
      w: 0.9,
      h: 0.5,
      paint: (t) => {
        const names = ['EXPRESS DES TAGES', 'STADT-ANZEIGER', 'SPORT HEUTE', 'KÖLNER RUNDSCHAU', 'WOCHE'];
        for (let i = 0; i < 5; i++) {
          const x = i * 0.18;
          box(t, x + 0.005, 0, 0.17, t.h, { color: 0xf0eee6 });
          box(t, x + 0.005, 0, 0.17, 0.07, { color: pick(rng, [0xd02a1f, 0x1e4a9a, 0x101010, 0x2a6a3a]) });
          text(t, names[i], x + 0.09, 0.055, 0.025, 0xffffff, { maxWidth: 0.15 });
          blob(t.color, x + 0.09, 0.2, 0.06, 0.05, pick(rng, [0x8a6a4a, 0x4a6a8a, 0x6a8a4a]), 0.9);
          for (let k = 0; k < 6; k++) box(t, x + 0.02, 0.3 + k * 0.03, 0.13, 0.008, { color: 0x505050 });
        }
      },
    },
    {
      // Getränkekisten von oben: Flaschenhälse mit Kronkorken.
      id: 'crate',
      w: 0.4,
      h: 0.3,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x202020 });
        const cap = pick(rng, [0xd8b030, 0xc0281f, 0x2a6aa0, 0xe0e0e0]);
        for (let y = 0; y < 4; y++) {
          for (let x = 0; x < 5; x++) {
            blob(t.color, 0.045 + x * 0.078, 0.045 + y * 0.07, 0.028, 0.028, 0x3a5a2a, 1);
            blob(t.color, 0.045 + x * 0.078, 0.045 + y * 0.07, 0.018, 0.018, cap, 1);
          }
        }
      },
    },
    {
      // Kreidetafel vor der Kneipe (erfundene Preise).
      id: 'chalk',
      w: 0.6,
      h: 0.8,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x6a4a2a });
        box(t, 0.04, 0.04, t.w - 0.08, t.h - 0.08, { color: 0x1e2422 });
        noise(t.color, 0.04, 0.04, t.w - 0.08, t.h - 0.08, 'cloud', 0.6, 0.3);
        const lines = ['HEUTE', 'KÖLSCH 2,20', 'HALVER HAHN', 'FRIKADELLE', 'FUSSBALL LIVE'];
        lines.forEach((value, i) => {
          text(t, value, t.w / 2, 0.16 + i * 0.13, i === 0 ? 0.07 : 0.045, i === 0 ? 0xf2d13a : 0xf0f0e8, {
            font: HAND_FONT,
            weight: 'normal',
            maxWidth: t.w - 0.12,
          });
        });
      },
    },
    {
      // Kiosk-Aufsteller: Eis und Lotto, erfunden.
      id: 'standee',
      w: 0.6,
      h: 0.8,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0xf2f0e8 });
        box(t, 0, 0, t.w, 0.22, { color: 0x1e4a9a });
        text(t, 'EIS', t.w / 2, 0.17, 0.12, 0xffffff, { weight: '900' });
        blob(t.color, 0.3, 0.45, 0.16, 0.13, 0xf0a0c0, 1);
        blob(t.color, 0.3, 0.38, 0.12, 0.1, 0xfff0b0, 1);
        text(t, 'KALT & LECKER', t.w / 2, 0.72, 0.05, 0x1e4a9a, { maxWidth: 0.5 });
      },
    },
    {
      // Speisekarte im Schaukasten.
      id: 'menu',
      w: 0.4,
      h: 0.55,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0xf4ecd8 });
        text(t, 'Speisekarte', t.w / 2, 0.08, 0.05, 0x3a2a1c, { font: SERIF_FONT, weight: 'normal' });
        for (let i = 0; i < 10; i++) box(t, 0.04, 0.13 + i * 0.038, 0.24, 0.01, { color: 0x605040 });
      },
    },
  ];
  return buildPrintAtlas(cells, 256, 2048);
}

/** Flecken auf dem Boden: Kanaldeckel, Gully, Laub, Müll. Durchsichtig außerhalb der Form. */
export function buildDecals(): PrintAtlas {
  const rng = keyedRandom('decals');
  const cells: Cell[] = [
    {
      id: 'manhole',
      w: 0.8,
      h: 0.8,
      paint: (t) => {
        const c = t.color;
        const r = 0.36;
        c.fillStyle = css(0x2a2a2c);
        c.beginPath();
        c.arc(0.4, 0.4, r + 0.03, 0, Math.PI * 2);
        c.fill();
        c.fillStyle = css(0x4a4a4c);
        c.beginPath();
        c.arc(0.4, 0.4, r, 0, Math.PI * 2);
        c.fill();
        for (let a = 0; a < 12; a++) {
          const angle = (a / 12) * Math.PI;
          line(
            c,
            [
              0.4 + Math.cos(angle) * r * 0.9,
              0.4 + Math.sin(angle) * r * 0.9,
              0.4 - Math.cos(angle) * r * 0.9,
              0.4 - Math.sin(angle) * r * 0.9,
            ],
            css(0x5e5e60),
            0.012,
          );
        }
        c.strokeStyle = css(0x2e2e30);
        c.lineWidth = 0.02;
        c.beginPath();
        c.arc(0.4, 0.4, r * 0.55, 0, Math.PI * 2);
        c.stroke();
        text(t, 'KANAL', 0.4, 0.43, 0.04, 0x2a2a2a, { maxWidth: 0.2 });
        line(t.bump, [0.1, 0.4, 0.7, 0.4], gray(0.6), 0.01);
        noise(c, 0, 0, t.w, t.h, 'cloud', 0.5, 0.3, 0, 'source-atop');
      },
    },
    {
      id: 'gully',
      w: 0.6,
      h: 0.4,
      paint: (t) => {
        box(t, 0, 0, t.w, t.h, { color: 0x3a3a3a, radius: 0.02 });
        box(t, 0.03, 0.03, t.w - 0.06, t.h - 0.06, { color: 0x0a0a0a });
        for (let x = 0.05; x < t.w - 0.05; x += 0.045) box(t, x, 0.03, 0.022, t.h - 0.06, { color: 0x4a4a48 });
      },
    },
    ...[0, 1, 2].map((k) => ({
      id: `leaves:${k}`,
      w: 1.2,
      h: 0.6,
      paint: (t: Layers) => {
        const c = t.color;
        for (let i = 0; i < 70; i++) {
          const x = 0.1 + rng() * 1.0;
          const spread = 0.5 + 0.5 * Math.sin((x / 1.2) * Math.PI);
          const y = 0.3 + (rng() - 0.5) * 0.44 * spread;
          // Nasses, braunes Laub, nicht zu bunt.
          const color = pick(rng, [0x6a4c24, 0x5a3e1c, 0x7a5a2a, 0x4a3a1a, 0x6a3418, 0x55502a]);
          c.save();
          c.translate(x, y);
          c.rotate(rng() * Math.PI);
          c.fillStyle = css(color, 0.75 + rng() * 0.2);
          c.beginPath();
          c.ellipse(0, 0, 0.035 + rng() * 0.02, 0.018, 0, 0, Math.PI * 2);
          c.fill();
          c.restore();
        }
      },
    })),
    {
      id: 'litter',
      w: 0.8,
      h: 0.4,
      paint: (t) => {
        const c = t.color;
        // Kippen, ein Becher, ein Papier, Kronkorken.
        for (let i = 0; i < 12; i++) {
          const x = rng() * 0.75 + 0.02;
          const y = rng() * 0.35 + 0.02;
          c.save();
          c.translate(x, y);
          c.rotate(rng() * Math.PI);
          box(t, 0, 0, 0.03, 0.008, { color: 0xe8e0c8 });
          box(t, 0.02, 0, 0.012, 0.008, { color: 0xc08040 });
          c.restore();
        }
        box(t, 0.5, 0.1, 0.12, 0.08, { color: 0xf0f0f0, radius: 0.02 });
        box(t, 0.5, 0.1, 0.12, 0.02, { color: 0xd02a1f });
        c.save();
        c.translate(0.2, 0.25);
        c.rotate(0.4);
        box(t, 0, 0, 0.14, 0.1, { color: 0xe8e4d8 });
        c.restore();
        for (let i = 0; i < 4; i++) blob(c, rng() * 0.8, rng() * 0.4, 0.01, 0.01, 0xd8b030, 1);
      },
    },
    {
      id: 'stain',
      w: 1,
      h: 1,
      paint: (t) => {
        blob(t.color, 0.5, 0.5, 0.45, 0.35, 0x0a0806, 0.5);
        blob(t.color, 0.42, 0.55, 0.25, 0.2, 0x0a0806, 0.4);
      },
    },
  ];
  // Flecken liegen auf Asphalt: Farbe mit Durchsicht, kein Leuchten.
  return buildPrintAtlas(cells, 256, 1024, true);
}

/** Blätterbüschel mit Durchsicht für die Baumkronen (eine Karte, auf viele Flächen verteilt). */
export function leafTexture(): CanvasTexture {
  const rng = keyedRandom('leaves');
  const size = 512;
  const { canvas, ctx } = makeCanvas(size, size);
  ctx.clearRect(0, 0, size, size);
  ctx.scale(size, size);
  const cluster = (cx: number, cy: number, r: number) => {
    for (let i = 0; i < 110; i++) {
      const a = rng() * Math.PI * 2;
      const d = Math.sqrt(rng()) * r;
      const x = cx + Math.cos(a) * d;
      const y = cy + Math.sin(a) * d;
      const tone = 0.7 + rng() * 0.5 - (d / r) * 0.15;
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(rng() * Math.PI * 2);
      ctx.fillStyle = css(shade(mix(0xb8c8a8, 0xe0e4c0, rng()), tone));
      ctx.beginPath();
      ctx.ellipse(0, 0, 0.018 + rng() * 0.01, 0.009 + rng() * 0.005, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
  };
  // Dichte Ecke oben links: Dort liegt der dunkle Kern der Krone (siehe trees.ts).
  ctx.fillStyle = css(0x56664a);
  ctx.fillRect(0, 0, 0.07, 0.07);
  for (let i = 0; i < 22; i++) cluster(0.16 + rng() * 0.68, 0.16 + rng() * 0.68, 0.1 + rng() * 0.05);
  const texture = smoothTexture(canvas, true);
  return texture;
}
