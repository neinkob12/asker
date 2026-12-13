// Haut des Kopfes, fein gemalt (kein Pixel-Look): Hautton mit leichter Marmorierung und Poren, Röte auf Wangen, Nase und
// Ohren, Schatten um die Augen, Brauen aus einzelnen Härchen, Lippen mit Amorbogen, Nasenlöcher, Bartschatten, Falten
// nach Alter, Narben, Veilchen, Tattoos und der Haaransatz (kurze Frisuren sind nur gemalt, alles mit Volumen bekommt
// dazu eine Haar-Schale in wear.ts). Gemalt wird in den Winkeln des Kopfes (θ, φ), siehe head.ts.

import type { Look } from '../../../core';
import { FACE, HEAD_TEXTURE } from './head';
import { mixHex, shadeHex } from './mesh';
import { Raster } from './raster';

const W = HEAD_TEXTURE.w;
const H = HEAD_TEXTURE.h;
const px = (theta: number): number => ((theta + Math.PI) / (Math.PI * 2)) * W;
const py = (phi: number): number => ((phi + Math.PI / 2) / Math.PI) * H;
/** Pixel pro Bogenmaß (in beide Richtungen gleich). */
const K = W / (Math.PI * 2);

export interface HeadPaint {
  skin: number;
  hair: number;
  /** Farbe der Lippen. */
  lip: number;
}

/** Haaransatz: oberhalb dieses φ liegt Kopfhaar (abhängig von θ). Ältere Männer haben Geheimratsecken. */
export function hairline(look: Look, theta: number): number {
  const at = Math.abs(theta);
  const recede = !look.feminine && look.age > 38 ? Math.min(0.14, (look.age - 38) / 160) : 0;
  if (at < 0.75) return 0.6 + recede * (0.5 + 0.8 * (at / 0.75) ** 2) + 0.03 * (at / 0.75) ** 2;
  if (at < 1.15) return 0.63 + recede * 1.3 - ((at - 0.75) / 0.4) * (0.25 + recede);
  if (at < 1.4) return 0.38 - ((at - 1.15) / 0.25) * 0.36;
  if (at < 1.75) return 0.02 + ((at - 1.4) / 0.35) * 0.3;
  return 0.32 - Math.min(1, (at - 1.75) / 0.8) * 0.78;
}

/** Bart: Anteil (0 bis 1), mit dem ein Punkt im Bartbereich liegt. */
export function beardMask(look: Look, theta: number, phi: number): number {
  const at = Math.abs(theta);
  const m = FACE.mouthP;
  const lips = Math.exp(-((theta / 0.27) ** 2) - ((phi - m) / 0.075) ** 2);
  const smoothstep = (e0: number, e1: number, v: number): number => {
    const t = Math.max(0, Math.min(1, (v - e0) / (e1 - e0)));
    return t * t * (3 - 2 * t);
  };
  const cheekTop = -0.12 - 0.1 * (1 - Math.min(1, at / 1.2));
  const jaw =
    smoothstep(cheekTop + 0.06, cheekTop - 0.06, phi) * smoothstep(1.5, 1.3, at) * smoothstep(-1.3, -1.0, phi);
  const mustache = Math.exp(-((theta / 0.3) ** 2) - ((phi - (m + 0.12)) / 0.07) ** 2);
  const chin = Math.exp(-((theta / 0.3) ** 2) - ((phi - (m - 0.25)) / 0.2) ** 2);
  const strap =
    smoothstep(1.45, 1.25, at) * smoothstep(0.85, 1.05, at) * smoothstep(0, -0.2, phi) * smoothstep(-1.2, -0.9, phi);
  let k = 0;
  switch (look.beard) {
    case 'none':
      return 0;
    case 'stubble':
    case 'full':
      k = Math.max(jaw, mustache);
      break;
    case 'moustache':
      k = mustache;
      break;
    case 'goatee':
      k = Math.max(chin * smoothstep(0.35, 0.25, at), mustache * 0.9);
      break;
    case 'chinstrap':
      k = Math.max(strap, chin * smoothstep(-0.55, -0.62, phi) * smoothstep(1.3, 1.1, at));
      break;
  }
  return Math.max(0, k * (1 - lips * 1.4));
}

export function paintHead(look: Look, colors: HeadPaint, next: () => number): Raster {
  const r = new Raster(W, H, colors.skin);
  const { skin, hair } = colors;
  const dark = look.skin >= 4;

  // Licht und Schatten, die immer gleich sind: Stirn heller, unter dem Kinn und am Hals dunkler.
  r.blot(px(0), py(0.55), 0.7 * K, 0.35 * K, shadeHex(skin, 1.05), 0.5, 1);
  for (const side of [-1, 1]) r.blot(px(side * 2.6), py(-0.8), 1.2 * K, 0.6 * K, shadeHex(skin, 0.86), 0.5, 1);
  r.blot(px(0), py(-1.35), 1.6 * K, 0.35 * K, shadeHex(skin, 0.82), 0.6, 1);
  // Marmorierung und Poren.
  for (let i = 0; i < 60; i++) {
    const t = (next() - 0.5) * 2 * Math.PI;
    const p = (next() - 0.5) * 2.6;
    const tint = next() < 0.5 ? mixHex(skin, 0xb0605a, 0.25) : shadeHex(skin, 0.93);
    r.blot(px(t), py(p), (0.08 + next() * 0.2) * K, (0.06 + next() * 0.15) * K, tint, 0.12, 1);
  }
  r.speckle(0, 0, W - 1, H - 1, dark ? 0.05 : 0.07, next);

  // Röte: Wangen, Nase, Ohren, Kinn.
  const blush = mixHex(skin, dark ? 0x7a3a34 : 0xd0685e, 0.5);
  for (const side of [-1, 1]) {
    r.blot(px(side * 0.58), py(-0.16), 0.24 * K, 0.17 * K, blush, look.feminine ? 0.3 : 0.2, 1);
    r.blot(px(side * 1.5), py(0.02), 0.18 * K, 0.22 * K, blush, 0.35, 1);
  }
  r.blot(px(0), py(FACE.noseTip), 0.07 * K, 0.06 * K, blush, 0.3, 1);
  r.blot(px(0), py(-0.75), 0.2 * K, 0.12 * K, blush, 0.12, 1);

  // Augen: Mulde unter den Brauen dunkler, Lidfalte, Augenringe.
  const socket = shadeHex(mixHex(skin, 0x6a4048, 0.25), 0.88);
  for (const side of [-1, 1]) {
    const et = side * FACE.eyeT;
    r.blot(px(et), py(FACE.eyeP + 0.05), 0.26 * K, 0.14 * K, socket, 0.35, 1);
    const crease: Array<[number, number]> = [];
    for (let i = 0; i <= 10; i++) {
      const u = (i / 10 - 0.5) * 2;
      crease.push([px(et + side * u * 0.17), py(FACE.eyeP + 0.115 - 0.03 * u * u)]);
    }
    r.stroke(crease, 1.4, shadeHex(skin, 0.75), 0.45, true);
    const rings = look.eyes === 'rings' ? 0.45 : look.age > 45 ? 0.22 : 0.1;
    r.blot(px(et + side * 0.02), py(FACE.eyeP - 0.1), 0.17 * K, 0.06 * K, mixHex(skin, 0x4a3048, 0.45), rings, 1);
    if (look.age > 45) {
      for (let k = 0; k < 3; k++) {
        const a = (k - 1) * 0.35;
        r.stroke(
          [
            [px(et + side * 0.21), py(FACE.eyeP + 0.01)],
            [px(et + side * (0.21 + 0.07 * Math.cos(a))), py(FACE.eyeP + 0.01 + 0.05 * Math.sin(a))],
          ],
          1,
          shadeHex(skin, 0.8),
          0.35,
          true,
        );
      }
    }
  }

  // Nasenlöcher und Nasenflügel.
  for (const side of [-1, 1]) {
    r.blot(px(side * 0.055), py(FACE.noseTip - 0.075), 0.032 * K, 0.017 * K, shadeHex(skin, 0.35), 0.85, 0.5);
    r.stroke(
      [
        [px(side * 0.08), py(FACE.noseTip - 0.02)],
        [px(side * 0.12), py(FACE.noseTip - 0.06)],
        [px(side * 0.1), py(FACE.noseTip - 0.085)],
      ],
      1.2,
      shadeHex(skin, 0.72),
      0.4,
      true,
    );
  }
  // Nasolabialfalten (ab etwa dreißig).
  if (look.age > 28) {
    for (const side of [-1, 1]) {
      r.stroke(
        [
          [px(side * 0.14), py(FACE.noseTip - 0.07)],
          [px(side * 0.24), py(FACE.mouthP + 0.06)],
          [px(side * 0.29), py(FACE.mouthP - 0.04)],
        ],
        1.5,
        shadeHex(skin, 0.78),
        Math.min(0.55, (look.age - 28) / 50),
        true,
      );
    }
  }
  // Stirnfalten.
  if (look.age > 40) {
    for (let k = 0; k < 3; k++) {
      const pts: Array<[number, number]> = [];
      for (let i = 0; i <= 10; i++) {
        const u = (i / 10 - 0.5) * 2;
        pts.push([px(u * 0.4), py(0.42 + k * 0.07 + 0.015 * u * u)]);
      }
      r.stroke(pts, 1.1, shadeHex(skin, 0.82), Math.min(0.5, (look.age - 40) / 60), true);
    }
  }

  // Bart: Stoppeln als dichter Punktschatten in der Haarfarbe (auch unter einem Vollbart).
  if (look.beard !== 'none') {
    const strength = look.beard === 'stubble' ? 0.55 : 0.85;
    const beardColor = mixHex(hair, skin, look.beard === 'stubble' ? 0.35 : 0.1);
    for (let y = Math.floor(py(-1.3)); y <= Math.ceil(py(0.1)); y++) {
      const phi = (y / H) * Math.PI - Math.PI / 2;
      for (let x = Math.floor(px(-1.6)); x <= Math.ceil(px(1.6)); x++) {
        const theta = (x / W) * Math.PI * 2 - Math.PI;
        const m = beardMask(look, theta, phi);
        if (m <= 0) continue;
        r.blend(x, y, beardColor, m * strength * (0.55 + next() * 0.45));
      }
    }
  }

  // Lippen: Oberlippe mit Amorbogen, Unterlippe voller, Lippenspalt dunkel.
  const lip = colors.lip;
  const m = FACE.mouthP;
  const mt = FACE.mouthT * 0.98;
  for (let x = Math.floor(px(-mt)); x <= Math.ceil(px(mt)); x++) {
    const theta = (x / W) * Math.PI * 2 - Math.PI;
    const u = theta / mt;
    const taper = Math.sqrt(Math.max(0, 1 - u * u));
    const bow = 0.085 + 0.012 * Math.cos(u * Math.PI * 3.2) * (1 - Math.abs(u));
    const up = bow * taper ** 0.7;
    const down = 0.1 * taper ** 0.8;
    for (let y = Math.floor(py(m - down)) - 1; y <= Math.ceil(py(m + up)) + 1; y++) {
      const phi = ((y + 0.5) / H) * Math.PI - Math.PI / 2;
      const inside = phi >= m ? 1 - (phi - m) / (up || 1e-3) : 1 - (m - phi) / (down || 1e-3);
      if (inside <= 0) continue;
      const edge = Math.min(1, inside * 3);
      // Unterlippe etwas heller in der Mitte (Glanz).
      const tint = phi < m && inside > 0.5 && Math.abs(u) < 0.5 ? shadeHex(lip, 1.08) : lip;
      r.blend(x, y, tint, 0.85 * edge);
    }
  }
  const line: Array<[number, number]> = [];
  for (let i = 0; i <= 12; i++) {
    const u = (i / 12 - 0.5) * 2;
    line.push([px(u * mt), py(m + 0.004 * (1 - u * u))]);
  }
  r.stroke(line, 1.6, shadeHex(lip, 0.45), 0.85, true);

  // Brauen aus Härchen.
  const browColor = look.hairColor >= 5 ? mixHex(hair, 0x6a6460, 0.3) : shadeHex(hair, 0.85);
  const browThick = look.brows === 'heavy' ? 1.5 : look.feminine ? 0.8 : 1;
  for (const side of [-1, 1]) {
    const pts: Array<[number, number]> = [];
    for (let i = 0; i <= 12; i++) {
      const t = i / 12;
      const theta = side * (0.09 + t * 0.46);
      const arch = (look.feminine ? 0.045 : 0.03) * Math.sin(Math.PI * t ** 0.75);
      const slant = look.brows === 'hard' ? -0.03 * (1 - t) : 0;
      pts.push([px(theta), py(FACE.browP + 0.005 + arch + slant)]);
    }
    r.stroke(pts, 5.5 * browThick, browColor, 0.35, true);
    for (let h = 0; h < 70; h++) {
      const t = next();
      const i = Math.min(11, Math.floor(t * 12));
      const [ax, ay] = pts[i];
      const [bx, by] = pts[i + 1];
      const f = t * 12 - i;
      const x = ax + (bx - ax) * f;
      const y = ay + (by - ay) * f + (next() - 0.5) * 4 * browThick;
      // Innen stehen die Härchen auf, außen liegen sie zur Schläfe.
      const angle = t < 0.25 ? Math.PI / 2 : side > 0 ? 0.35 : Math.PI - 0.35;
      const len = 2 + next() * 2.5;
      r.stroke(
        [
          [x, y],
          [x + Math.cos(angle) * len, y + Math.sin(angle) * len * 0.6],
        ],
        0.8,
        shadeHex(browColor, 0.8),
        0.7 * Math.sin(Math.PI * Math.min(0.97, Math.max(0.03, t))) ** 0.4,
      );
    }
  }

  // Narben, Veilchen, Tattoos.
  const scarColor = mixHex(skin, 0xe8c0b8, 0.5);
  if (look.scar === 'cheek') {
    r.stroke(
      [
        [px(0.42), py(0.0)],
        [px(0.55), py(-0.12)],
        [px(0.62), py(-0.28)],
      ],
      2.2,
      scarColor,
      0.85,
      true,
    );
  } else if (look.scar === 'brow') {
    r.stroke(
      [
        [px(0.3), py(FACE.browP + 0.08)],
        [px(0.33), py(FACE.browP - 0.06)],
      ],
      3,
      skin,
      1,
    );
    r.stroke(
      [
        [px(0.3), py(FACE.browP + 0.09)],
        [px(0.335), py(FACE.browP - 0.08)],
      ],
      1.6,
      scarColor,
      0.9,
      true,
    );
  } else if (look.scar === 'lip') {
    r.stroke(
      [
        [px(0.08), py(m + 0.12)],
        [px(0.06), py(m - 0.05)],
      ],
      1.6,
      scarColor,
      0.8,
      true,
    );
  }
  if (look.bruise) {
    r.blot(px(FACE.eyeT), py(FACE.eyeP - 0.02), 0.2 * K, 0.15 * K, 0x5a3050, 0.55, 0.9);
    r.blot(px(FACE.eyeT + 0.06), py(FACE.eyeP - 0.12), 0.14 * K, 0.08 * K, 0x8a7a40, 0.3, 1);
  }
  const ink = 0x1f2a3a;
  if (look.tattoo === 'tear') {
    r.blot(px(-FACE.eyeT - 0.04), py(FACE.eyeP - 0.18), 0.022 * K, 0.035 * K, ink, 0.9, 0.4);
  } else if (look.tattoo === 'face') {
    for (let k = 0; k < 3; k++) {
      r.blot(px(0.72 + (k === 1 ? 0.04 : 0)), py(0.18 + k * 0.05), 0.018 * K, 0.018 * K, ink, 0.9, 0.4);
    }
  } else if (look.tattoo === 'neck') {
    for (let k = 0; k < 6; k++) {
      r.stroke(
        [
          [px(1.0 + k * 0.08), py(-1.0)],
          [px(1.05 + k * 0.08), py(-1.35)],
        ],
        2,
        ink,
        0.6,
        true,
      );
    }
  }

  // Kopfhaar: gemalt bis zum Haaransatz (kurze Haare, Ansatz unter Mützen und Haar-Schalen).
  if (look.hair !== 'bald') {
    const sides = look.hair === 'fade' || look.hair === 'undercut' || look.hair === 'buzz' || look.hair === 'cornrows';
    for (let x = 0; x < W; x++) {
      const theta = ((x + 0.5) / W) * Math.PI * 2 - Math.PI;
      const limit = hairline(look, theta);
      const at = Math.abs(theta);
      for (let y = Math.floor(py(limit)) - 2; y < H; y++) {
        const phi = ((y + 0.5) / H) * Math.PI - Math.PI / 2;
        const into = (phi - limit) * K;
        if (into < -2) continue;
        let a = Math.min(1, (into + 2) / 5);
        // Ausrasierte Seiten: Haut schimmert durch.
        if (sides && phi < 0.75 && at > 0.6)
          a *= look.hair === 'buzz' ? 0.75 : 0.35 + 0.5 * Math.min(1, (phi - limit) / 0.5);
        if (look.hair === 'buzz') a *= 0.85;
        r.blend(x, y, hair, a * (0.8 + next() * 0.2));
      }
    }
    // Strähnen: kurze Striche vom Ansatz nach hinten.
    for (let s = 0; s < 500; s++) {
      const theta = (next() - 0.5) * 2 * Math.PI;
      const limit = hairline(look, theta);
      const phi = limit + next() * (Math.PI / 2 - limit);
      const len = 3 + next() * 5;
      const dir = theta + (next() - 0.5) * 0.6;
      r.stroke(
        [
          [px(theta), py(phi)],
          [px(theta) + Math.sin(dir) * len * 0.3, py(phi) + len],
        ],
        0.8,
        next() < 0.5 ? shadeHex(hair, 0.75) : shadeHex(hair, 1.25),
        0.35,
      );
    }
    if (look.hair === 'cornrows') {
      // Flechtreihen: vorn vom Ansatz bis zum Scheitel, hinten weiter bis in den Nacken (die Fläche ist oben geteilt).
      for (let k = -4; k <= 4; k++) {
        const front = hairline(look, k * 0.12);
        const back = Math.PI - k * 0.12;
        for (const [theta, from, to] of [
          [k * 0.12, front, 1.5],
          [back > Math.PI ? back - Math.PI * 2 : back, 1.5, -0.4],
        ] as const) {
          r.stroke(
            [
              [px(theta), py(from)],
              [px(theta), py(to)],
            ],
            4,
            shadeHex(hair, 0.55),
            0.7,
          );
        }
      }
    }
  }

  // Weißes Feld in der Ecke: Augen, Lider und Zähne holen sich ihre Farbe pro Punkt, die Textur bleibt dort weiß.
  for (let y = H - 4; y < H; y++) for (let x = W - 4; x < W; x++) r.blend(x, y, 0xffffff, 1);
  return r;
}
