// Flächen, die sich wiederholen: Asphalt, Gehwegplatten, Kopfsteinpflaster, Bordstein, Rinne, Rasen, Flachdach und der
// Tuffstein der Torburg. Glatt gemalt mit Fugen in der Höhenschicht (für das Lichtspiel auf nassem Boden) und Rauheit
// (Fugen halten Wasser und bleiben matt, abgefahrene Steine glänzen). Jede Fläche ist nahtlos (siehe wrapped).

import { keyedRandom } from '../../core';
import { blob, box, crack, css, gray, type Layers, line, mix, noise, shade, texture, wrapped } from './canvas';

/** Asphalt: dunkel, feine Körnung aus Splitt, Flickstellen mit Teernaht, Risse, Ölflecken. */
export function paintAsphalt(t: Layers): void {
  const rng = keyedRandom('surface:asphalt');
  const base = 0x3a3c41;
  box(t, 0, 0, t.w, t.h, { color: base, bump: 0.5, rough: 0.9 });
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 4, 0.35);
  noise(t.color, 0, 0, t.w, t.h, 'grain', 0.25, 0.55);
  noise(t.color, 0, 0, t.w, t.h, 'speck', 0.4, 0.6);
  noise(t.bump, 0, 0, t.w, t.h, 'grain', 0.2, 0.7);
  noise(t.rough, 0, 0, t.w, t.h, 'cloud', 3, 0.4);
  // Flickstellen: dunkleres, glatteres Rechteck mit schwarzer Naht.
  for (let i = 0; i < 3; i++) {
    const w = 0.8 + rng() * 1.8;
    const h = 0.6 + rng() * 1.2;
    wrapped(t, rng() * t.w, rng() * t.h, Math.max(w, h), (x, y) => {
      box(t, x, y, w, h, { color: shade(base, 0.82), rough: 0.75 });
      noise(t.color, x, y, w, h, 'grain', 0.2, 0.3);
      t.color.save();
      t.color.strokeStyle = css(0x1c1c1c, 0.45);
      t.color.lineWidth = 0.03;
      t.color.strokeRect(x, y, w, h);
      t.color.restore();
      t.rough.save();
      t.rough.strokeStyle = gray(0.35);
      t.rough.lineWidth = 0.05;
      t.rough.strokeRect(x, y, w, h);
      t.rough.restore();
    });
  }
  for (let i = 0; i < 4; i++) {
    wrapped(t, rng() * t.w, rng() * t.h, 2, (x, y) => crack(t, rng, x, y, 0.8 + rng() * 1.2, 0x101010));
  }
  for (let i = 0; i < 3; i++) {
    wrapped(t, rng() * t.w, rng() * t.h, 1, (x, y) => {
      blob(t.color, x, y, 0.3 + rng() * 0.4, 0.2 + rng() * 0.3, 0x141210, 0.35);
      blob(t.rough, x, y, 0.3, 0.2, 0x404040, 0.6);
    });
  }
}

/** Gehwegplatten 30 × 30 cm aus Beton mit Sandfugen, einzelne fleckig, gesprungen oder mit Kaugummi. */
export function paintPavement(t: Layers): void {
  const rng = keyedRandom('surface:pavement');
  const base = 0x8e8d88;
  const slab = 0.3;
  const joint = 0.012;
  box(t, 0, 0, t.w, t.h, { color: mix(base, 0x5a5448, 0.5), bump: 0.3, rough: 1 });
  for (let y = 0; y < t.h - 1e-6; y += slab) {
    for (let x = 0; x < t.w - 1e-6; x += slab) {
      const tone = 0.88 + rng() * 0.16;
      const color = rng() < 0.06 ? mix(base, 0x6a6458, 0.6) : shade(base, tone);
      box(t, x + joint / 2, y + joint / 2, slab - joint, slab - joint, {
        color,
        bump: 0.55 + (rng() - 0.5) * 0.06,
        rough: 0.8 + rng() * 0.15,
        radius: 0.012,
      });
      // Kante leicht abgerundet: Schatten unten rechts, Licht oben links.
      box(t, x + joint / 2, y + slab - joint * 1.5, slab - joint, joint, { color: shade(color, 0.85) });
      if (rng() < 0.05) crack(t, rng, x + rng() * slab, y, slab, 0x2a2a28);
    }
  }
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 3, 0.25);
  noise(t.color, 0, 0, t.w, t.h, 'grain', 0.2, 0.3);
  noise(t.bump, 0, 0, t.w, t.h, 'grain', 0.15, 0.25);
  // Kaugummi und Flecken.
  for (let i = 0; i < 30; i++) {
    const x = rng() * t.w;
    const y = rng() * t.h;
    t.color.fillStyle = css(rng() < 0.5 ? 0x5a5a56 : 0xb8b6ae, 0.8);
    t.color.beginPath();
    t.color.arc(x, y, 0.008 + rng() * 0.012, 0, Math.PI * 2);
    t.color.fill();
  }
  for (let i = 0; i < 5; i++) {
    wrapped(t, rng() * t.w, rng() * t.h, 0.6, (x, y) => blob(t.color, x, y, 0.3 + rng() * 0.3, 0.2, 0x2a2620, 0.18));
  }
}

/** Kopfsteinpflaster für Plätze: Basalt und Grauwacke in Reihen, jeder Stein gewölbt und abgefahren. */
export function paintCobble(t: Layers): void {
  const rng = keyedRandom('surface:cobble');
  const base = 0x77736c;
  const row = 0.12;
  box(t, 0, 0, t.w, t.h, { color: 0x3a3630, bump: 0.25, rough: 1 });
  noise(t.color, 0, 0, t.w, t.h, 'grain', 0.1, 0.4);
  for (let y = 0; y < t.h - 1e-6; y += row) {
    let x = -rng() * 0.1;
    while (x < t.w) {
      const sw = 0.09 + rng() * 0.07;
      const tone = 0.72 + rng() * 0.42;
      const color = mix(shade(base, tone), rng() < 0.3 ? 0x4a5058 : 0x7a6a58, rng() * 0.35);
      const cx = x + sw / 2;
      const cy = y + row / 2;
      const draw = (px: number, py: number) => {
        // Farbe mit Licht oben links, Höhe als Kuppel.
        const g = t.color.createRadialGradient(px - sw * 0.15, py - row * 0.15, 0, px, py, sw * 0.6);
        g.addColorStop(0, css(shade(color, 1.18)));
        g.addColorStop(1, css(shade(color, 0.8)));
        box(t, px - sw / 2 + 0.008, py - row / 2 + 0.008, sw - 0.016, row - 0.016, { color: g, radius: 0.025 });
        const b = t.bump.createRadialGradient(px, py, 0, px, py, sw * 0.6);
        b.addColorStop(0, gray(0.75));
        b.addColorStop(1, gray(0.45));
        t.bump.fillStyle = b;
        t.bump.beginPath();
        t.bump.ellipse(px, py, sw / 2 - 0.006, row / 2 - 0.006, 0, 0, Math.PI * 2);
        t.bump.fill();
        t.rough.fillStyle = gray(0.55 + rng() * 0.25);
        t.rough.beginPath();
        t.rough.ellipse(px, py, sw / 2 - 0.01, row / 2 - 0.01, 0, 0, Math.PI * 2);
        t.rough.fill();
      };
      wrapped(t, cx, cy, sw, draw);
      x += sw;
    }
  }
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 2, 0.25);
  noise(t.color, 0, 0, t.w, t.h, 'grain', 0.12, 0.25);
}

/** Bordstein aus Granit: lange Steine mit Fase, hell und gesprenkelt (u läuft entlang, v quer). */
export function paintCurb(t: Layers): void {
  const rng = keyedRandom('surface:curb');
  const base = 0xa4a39c;
  box(t, 0, 0, t.w, t.h, { color: base, bump: 0.6, rough: 0.75 });
  noise(t.color, 0, 0, t.w, t.h, 'speck', 0.15, 0.8);
  noise(t.color, 0, 0, t.w, t.h, 'grain', 0.1, 0.4);
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 1, 0.25);
  for (let x = 0; x < t.w; x += 1) {
    box(t, x, 0, 0.012, t.h, { color: 0x3a3a36, bump: 0.3 });
    if (rng() < 0.4) blob(t.color, x + rng(), t.h * 0.5, 0.3, 0.1, 0x2a2a26, 0.15);
  }
  vshade(t, 0, t.h * 0.75);
  noise(t.bump, 0, 0, t.w, t.h, 'grain', 0.1, 0.25);
}

function vshade(t: Layers, x: number, y: number): void {
  const g = t.color.createLinearGradient(0, y, 0, t.h);
  g.addColorStop(0, css(0x000000, 0));
  g.addColorStop(1, css(0x000000, 0.25));
  t.color.fillStyle = g;
  t.color.fillRect(x, y, t.w, t.h - y);
}

/** Rinne am Bordstein: drei Reihen kleiner Steine, dunkel vom Wasser, Laub in den Fugen. */
export function paintGutter(t: Layers): void {
  const rng = keyedRandom('surface:gutter');
  box(t, 0, 0, t.w, t.h, { color: 0x2c2a28, bump: 0.3, rough: 0.9 });
  const rows = 3;
  const rh = t.h / rows;
  for (let r = 0; r < rows; r++) {
    for (let x = r % 2 === 0 ? 0 : -0.05; x < t.w; x += 0.12) {
      const color = shade(0x6a665e, 0.7 + rng() * 0.35);
      wrapped(t, x + 0.06, r * rh + rh / 2, 0.12, (px, py) => {
        box(t, px - 0.054, py - rh / 2 + 0.008, 0.108, rh - 0.016, {
          color,
          bump: 0.62,
          rough: 0.5 + rng() * 0.3,
          radius: 0.02,
        });
      });
    }
  }
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 1.5, 0.35);
  for (let i = 0; i < 6; i++) {
    wrapped(t, rng() * t.w, rng() * t.h, 0.1, (x, y) =>
      blob(t.color, x, y, 0.04 + rng() * 0.04, 0.03, pick(rng, [0x8a5a20, 0x6a4a1a, 0xa0702a]), 0.85),
    );
  }
}

const pick = <T>(rng: () => number, list: readonly T[]): T => list[Math.floor(rng() * list.length)];

/** Rasen: Grüntöne mit Halmen, Kleeflecken und kahlen Stellen. */
export function paintGrass(t: Layers): void {
  const rng = keyedRandom('surface:grass');
  box(t, 0, 0, t.w, t.h, { color: 0x4c6a3c, bump: 0.5, rough: 0.95 });
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 3, 0.45);
  for (let i = 0; i < 2600; i++) {
    const x = rng() * t.w;
    const y = rng() * t.h;
    const color = pick(rng, [0x6a8a4a, 0x3a5230, 0x587a40, 0x7a9a58, 0x44603a]);
    line(t.color, [x, y, x + (rng() - 0.5) * 0.03, y - 0.04 - rng() * 0.05], css(color, 0.8), 0.006);
  }
  for (let i = 0; i < 4; i++) {
    wrapped(t, rng() * t.w, rng() * t.h, 0.6, (x, y) => blob(t.color, x, y, 0.4, 0.3, 0x6a5a3a, 0.3));
  }
  noise(t.bump, 0, 0, t.w, t.h, 'grain', 0.15, 0.6);
}

/** Flachdach: Bitumenbahnen mit Nähten und Kiesschüttung. */
export function paintRoof(t: Layers): void {
  const rng = keyedRandom('surface:roof');
  box(t, 0, 0, t.w, t.h, { color: 0x3a3c40, bump: 0.5, rough: 0.85 });
  noise(t.color, 0, 0, t.w, t.h, 'cloud', 3, 0.3);
  for (let x = 0; x < t.w; x += 1) box(t, x, 0, 0.04, t.h, { color: 0x2a2c30, bump: 0.62 });
  for (let i = 0; i < 1800; i++) {
    const x = rng() * t.w;
    const y = rng() * t.h;
    t.color.fillStyle = css(pick(rng, [0x6a6a66, 0x808078, 0x4a4a48, 0x9a948a]));
    t.color.beginPath();
    t.color.arc(x, y, 0.008 + rng() * 0.01, 0, Math.PI * 2);
    t.color.fill();
  }
  noise(t.bump, 0, 0, t.w, t.h, 'grain', 0.1, 0.6);
}

/** Tuffstein der Torburg: unregelmäßige Quader in Grau und Braun, porös, mit dunklen Fugen und Moos unten. */
export function paintTuff(t: Layers): void {
  const rng = keyedRandom('surface:tuff');
  const base = 0x8a8478;
  const course = 0.34;
  box(t, 0, 0, t.w, t.h, { color: shade(base, 0.5), bump: 0.3, rough: 1 });
  for (let y = 0, row = 0; y < t.h - 1e-6; y += course, row++) {
    let x = row % 2 === 0 ? 0 : -0.3;
    while (x < t.w) {
      const w = 0.45 + rng() * 0.5;
      const tone = 0.78 + rng() * 0.36;
      const color = mix(shade(base, tone), 0x6a5a48, rng() * 0.35);
      wrapped(t, x + w / 2, y + course / 2, w, (px) => {
        box(t, px - w / 2 + 0.015, y + 0.015, w - 0.03, course - 0.03, {
          color,
          bump: 0.6 + rng() * 0.08,
          rough: 0.9,
          radius: 0.03,
        });
      });
      x += w;
    }
  }
  texture(t, 0, 0, t.w, t.h, { grain: 0.35, cloud: 0.3, bump: 0.5, scale: 0.4, seed: 3 });
  noise(t.color, 0, 0, t.w, t.h, 'speck', 0.3, 0.6);
}
