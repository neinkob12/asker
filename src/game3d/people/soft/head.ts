// Kopf der weichen Figur: eine Fläche über zwei Winkel (θ rundherum, 0 = vorn, positiv zur linken Seite der Figur;
// φ von unten −π/2 bis oben π/2), geformt aus einem Ellipsoid mit Kiefer, Kinn, Wangenknochen, Brauenbogen, Nase,
// Lippen und Augenhöhlen. Vorn liegen die Punkte dichter als hinten (Gesicht fein, Hinterkopf grob).
//
// Was sich bewegt:
// - Knochen: Kiefer (Mund auf, mit einem echten Spalt zwischen den Lippen), Augäpfel (Blick), vier Lider (Blinzeln,
//   Schlafzimmerblick, weit aufgerissen).
// - Morph-Ziele (`MORPHS`): Mundwinkel hoch (links, rechts), runter, Lippen pressen, spitzen, Brauen innen hoch, außen
//   hoch, zusammengezogen. Die Stimmung (expression.ts) mischt sie.
// Die Haut bekommt ihre Bildkoordinaten aus θ und φ (gemalt in paintHead.ts), Augen, Lider und Zähne haben Farben pro
// Punkt. Alles in Pixeln (1/64 m) im Raum des Netzes.

import type { Look } from '../../../core';
import { mixHex, SoftMesh, type Surface, shadeHex, type Vec3, type Weights } from './mesh';
import { B } from './rig';

export const MORPHS = [
  'smileL',
  'smileR',
  'frown',
  'press',
  'pucker',
  'browInnerUp',
  'browOuterUp',
  'browDown',
] as const;
export type MorphId = (typeof MORPHS)[number];

/** Maße und Form eines Kopfes (Pixel). */
export interface HeadSpec {
  /** Mitte des Ellipsoids. */
  c: Vec3;
  /** Halbachsen: Breite, Höhe, Tiefe. */
  a: number;
  b: number;
  d: number;
  /** Wie stark der Kiefer schmaler wird (0 breit, 0,35 spitz). */
  jaw: number;
  /** Kinn nach vorn (Pixel). */
  chin: number;
  /** Höhe der Nasenspitze über dem Gesicht (Pixel) und Breite (Bogenmaß). */
  nose: number;
  noseW: number;
  /** Fülle der Lippen (1 normal). */
  lips: number;
  /** Brauenbogen (Pixel). */
  brow: number;
  /** Wangenknochen (Pixel). */
  cheek: number;
  /** Halbmesser des Augapfels. */
  eye: number;
  /** Farbe der Iris (sRGB). */
  iris: number;
}

/** Lage der Gesichtsteile in (θ, φ). */
export const FACE = {
  eyeT: 0.34,
  eyeP: 0.1,
  mouthP: -0.39,
  mouthT: 0.25,
  browP: 0.29,
  noseTip: -0.15,
} as const;

const IRIS = [0x5a3a22, 0x3f2a1a, 0x6b4a2a, 0x2f5f7a, 0x4a6a4a, 0x6a7a86, 0x7a5a2a];

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (e0: number, e1: number, v: number): number => {
  const t = clamp((v - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
};
const gauss = (dt: number, dp: number, st: number, sp: number): number => Math.exp(-((dt / st) ** 2) - (dp / sp) ** 2);

/** Kopfmaße aus dem Look und einem festen Wurf. */
export function headSpec(look: Look, rng: () => number): HeadSpec {
  const f = look.feminine;
  const r = () => rng() - 0.5;
  const face = look.face;
  const jaw = { narrow: 0.3, oval: 0.24, round: 0.14, square: 0.08 }[face] + (f ? 0.05 : 0);
  const width = { narrow: 0.93, oval: 1, round: 1.06, square: 1.04 }[face];
  const irisPick = look.skin >= 3 ? [0, 1, 1, 2, 6] : [0, 1, 2, 3, 3, 4, 5, 6];
  return {
    c: [0, 106.6, 0.3],
    a: ((f ? 4.65 : 4.95) * width + r() * 0.2) * 1.07,
    b: (f ? 6.8 : 7.1) * 1.06,
    d: (f ? 5.9 : 6.2) * 1.06,
    jaw,
    chin: (f ? 0.35 : 0.6) + (face === 'square' ? 0.25 : 0) + r() * 0.3,
    nose: (f ? 1.35 : 1.6) + r() * 0.45 + (look.age > 55 ? 0.2 : 0),
    noseW: (f ? 0.075 : 0.085) + r() * 0.02 + (look.skin >= 4 ? 0.02 : 0),
    lips: (f ? 1.15 : 0.95) + r() * 0.3 + (look.skin >= 4 ? 0.2 : 0),
    brow: (f ? 0.3 : 0.5) + (look.brows === 'heavy' ? 0.2 : 0) + r() * 0.15,
    cheek: 0.45 + r() * 0.25,
    eye: 0.78,
    iris: IRIS[irisPick[Math.floor(rng() * irisPick.length)]],
  };
}

/** Grundform ohne Gesichtsteile: Ellipsoid mit Kiefer und Hinterkopf. Liefert Punkt und grobe Richtung nach außen. */
function baseShape(s: HeadSpec, theta: number, phi: number): { p: Vec3; n: Vec3 } {
  const cp = Math.cos(phi);
  const x0 = cp * Math.sin(theta);
  const y0 = Math.sin(phi);
  const z0 = cp * Math.cos(theta);
  let x = x0 * s.a;
  let y = y0 * s.b;
  let z = z0 * s.d;
  // Hinterkopf etwas voller, Schläfen etwas flacher.
  if (z0 < 0) z *= 1 + 0.08 * smooth(0, -0.8, z0) * smooth(-0.6, 0.3, y0);
  x *= 1 - 0.05 * gauss(Math.abs(theta) - 1.25, phi - 0.35, 0.4, 0.3);
  // Untere Hälfte: länger, der Kiefer wird schmaler, hinten zieht er zum Hals ein.
  const low = smooth(0, -0.95, y0);
  if (y0 < 0) y *= 1.07;
  x *= 1 - s.jaw * low ** 1.3;
  if (z0 < 0) z *= 1 - 0.42 * low;
  // Gesicht etwas flacher als eine Kugel (vorn), Stirn steiler.
  if (z0 > 0) z *= 1 - 0.07 * smooth(0.2, 0.9, z0) * (1 - low);
  return { p: [s.c[0] + x, s.c[1] + y, s.c[2] + z], n: [x0, y0, z0] };
}

/** Höhe der Nase über der Grundform. */
function noseBump(s: HeadSpec, theta: number, phi: number): number {
  const top = 0.27;
  const tip = FACE.noseTip;
  const base = tip - 0.09;
  if (phi > top + 0.1 || phi < base - 0.03) return 0;
  const t = clamp((top - phi) / (top - tip), 0, 1);
  let h = s.nose * (0.22 + 0.78 * t ** 1.5);
  let w = s.noseW * (0.75 + 0.55 * t);
  if (phi < tip) {
    const k = smooth(base, tip, phi);
    h *= k ** 0.6;
    w *= 1 + 0.4 * (1 - k);
  }
  if (phi > top) h *= smooth(top + 0.1, top, phi);
  // Nasenflügel.
  const wing = 0.45 * s.nose * gauss(Math.abs(theta) - s.noseW * 1.35, phi - (tip - 0.04), 0.06, 0.045);
  return h * Math.exp(-((theta / w) ** 2)) + wing;
}

/** Augenhöhle: weite, flache Mulde und die Lidspalte, durch die der Augapfel schaut (mandelförmig). */
function eyeDip(theta: number, phi: number): number {
  const dt = Math.abs(theta) - FACE.eyeT;
  const dp = phi - FACE.eyeP;
  const wide = 0.3 * gauss(dt, dp - 0.02, 0.24, 0.15);
  const span = 0.2;
  const open = Math.max(0, 1 - (dt / span) ** 2);
  const almond = open > 0 ? Math.exp(-((dp / (0.085 * Math.sqrt(open) + 0.005)) ** 2)) * open ** 0.4 : 0;
  return wide + 0.8 * almond;
}

/** Alle Gesichtsteile als Erhebung entlang der Richtung nach außen (Pixel). */
function features(s: HeadSpec, theta: number, phi: number, eyes = true): number {
  const at = Math.abs(theta);
  if (at > 1.7) return 0;
  const front = smooth(1.7, 0.9, at);
  let h = 0;
  h += noseBump(s, theta, phi);
  // Brauenbogen und Nasenwurzel.
  h += s.brow * gauss(at - 0.3, phi - FACE.browP + 0.02, 0.3, 0.075);
  h += 0.25 * gauss(theta, phi - 0.3, 0.12, 0.08);
  // Wangenknochen, darunter die Wange etwas eingefallen.
  h += s.cheek * gauss(at - 0.6, phi + 0.02, 0.24, 0.13);
  h -= 0.18 * gauss(at - 0.52, phi + 0.36, 0.18, 0.14);
  // Lippen: Oberlippe mit Rinne, Unterlippe voller; Kerbe am Mundspalt.
  const lipW = 0.22 * (0.9 + 0.1 * s.lips);
  h += 0.5 * s.lips * gauss(theta, phi - (FACE.mouthP + 0.055), lipW, 0.045);
  h -= 0.12 * gauss(theta, phi - (FACE.mouthP + 0.12), 0.035, 0.05);
  h += 0.55 * s.lips * gauss(theta, phi - (FACE.mouthP - 0.06), lipW * 0.88, 0.05);
  h -= 0.25 * gauss(theta, phi - FACE.mouthP, lipW * 1.05, 0.016);
  // Mundwinkel liegen tiefer, die Haut darum herum wölbt sich.
  h -= 0.15 * gauss(at - FACE.mouthT, phi - FACE.mouthP, 0.05, 0.05);
  h += 0.2 * gauss(at - 0.35, phi + 0.33, 0.1, 0.12);
  // Kinn, darüber die Kerbe unter der Unterlippe.
  h += s.chin * gauss(theta, phi + 0.74, 0.24, 0.13);
  h -= 0.22 * gauss(theta, phi + 0.56, 0.18, 0.05);
  // Kieferwinkel bei kantigen Gesichtern.
  h += (0.6 - s.jaw) * 0.45 * gauss(at - 1.05, phi + 0.55, 0.25, 0.2);
  if (eyes) h -= eyeDip(theta, phi);
  return h * front;
}

/** Punkt auf der Haut des Kopfes (Pixel, Raum des Netzes); `lift` hebt ihn entlang der Richtung nach außen an. */
export function headPoint(s: HeadSpec, theta: number, phi: number, lift = 0, eyes = true): Vec3 {
  const { p, n } = baseShape(s, theta, phi);
  const h = features(s, theta, phi, eyes) + lift;
  const len = Math.hypot(n[0], n[1], n[2]) || 1;
  return [p[0] + (n[0] / len) * h, p[1] + (n[1] / len) * h, p[2] + (n[2] / len) * h];
}

/** Mitte der Augäpfel (die Augen schauen geradeaus, +Z). */
export function eyeCenter(s: HeadSpec, side: 1 | -1): Vec3 {
  const p = headPoint(s, side * FACE.eyeT, FACE.eyeP, 0, false);
  return [p[0] - side * 0.05, p[1], p[2] - s.eye - 0.1];
}

/** Gelenk des Kiefers: vor dem Ohr, auf Höhe der Nase. */
export function jawPivot(s: HeadSpec): Vec3 {
  return [0, s.c[1] - 1.2, s.c[2] - 1.4];
}

/** Wie stark ein Punkt der Haut dem Kiefer folgt (0 bis 1). */
export function jawWeight(theta: number, phi: number): number {
  const below = smooth(FACE.mouthP + 0.005, FACE.mouthP - 0.12, phi);
  const lateral = 1 - smooth(0.45, 1.35, Math.abs(theta));
  return below * lateral;
}

/** Verschiebung eines Hautpunktes für ein Morph-Ziel (Pixel, Raum des Netzes; +X = linke Seite der Figur). */
export function morphDelta(id: MorphId, theta: number, phi: number): Vec3 {
  const at = Math.abs(theta);
  const side = theta >= 0 ? 1 : -1;
  const m = FACE.mouthP;
  const mt = FACE.mouthT;
  const corner = gauss(at - mt, phi - m, 0.13, 0.12);
  const lipBand = gauss(0, phi - m, 1, 0.1) * (1 - smooth(mt, mt + 0.15, at));
  switch (id) {
    case 'smileL':
    case 'smileR': {
      if ((id === 'smileL') !== side > 0) return [0, 0, 0];
      const cheek = gauss(at - 0.42, phi + 0.12, 0.17, 0.13);
      const lowLid = gauss(at - FACE.eyeT, phi - (FACE.eyeP - 0.1), 0.15, 0.05);
      const stretch = lipBand * clamp(at / mt, 0, 1);
      return [
        side * (0.3 * corner + 0.18 * stretch),
        0.75 * corner + 0.4 * cheek + 0.18 * lowLid,
        -0.3 * corner + 0.3 * cheek,
      ];
    }
    case 'frown': {
      const lower = phi < m ? lipBand * 0.3 : 0;
      return [side * 0.05 * corner, -0.6 * corner - 0.12 * lower, 0.05 * corner];
    }
    case 'press': {
      const up = phi >= m ? 1 : -1;
      return [0, -up * 0.14 * lipBand, -0.35 * lipBand];
    }
    case 'pucker': {
      const k = gauss(0, phi - m, 1, 0.13) * (1 - smooth(mt + 0.05, mt + 0.22, at));
      return [-side * 0.45 * k * clamp(at / mt, 0, 1), 0, 0.55 * k];
    }
    case 'browInnerUp': {
      const k = gauss(at - 0.12, phi - FACE.browP, 0.15, 0.11);
      const forehead = gauss(at - 0.1, phi - 0.55, 0.3, 0.2);
      return [0, 0.6 * k + 0.15 * forehead, 0.05 * k];
    }
    case 'browOuterUp': {
      const k = gauss(at - 0.48, phi - FACE.browP, 0.18, 0.11);
      return [0, 0.55 * k, 0];
    }
    case 'browDown': {
      const k = gauss(at - 0.28, phi - FACE.browP, 0.3, 0.11);
      const inner = gauss(at - 0.08, phi - FACE.browP, 0.14, 0.11);
      const lid = gauss(at - FACE.eyeT, phi - (FACE.eyeP + 0.08), 0.15, 0.05);
      return [-side * 0.22 * inner, -0.5 * k - 0.15 * lid, 0.22 * k];
    }
  }
}

// ------------------------------------------------------------------------------------------------- Raster des Kopfes

/** Verteilt `count` Werte zwischen lo und hi nach einer Dichte (mehr Punkte, wo sie groß ist). */
function spread(count: number, lo: number, hi: number, density: (v: number) => number): number[] {
  const steps = 2000;
  const cum = [0];
  for (let i = 1; i <= steps; i++) {
    const v = lo + ((hi - lo) * (i - 0.5)) / steps;
    cum.push(cum[i - 1] + density(v));
  }
  const total = cum[steps];
  const out: number[] = [];
  let k = 0;
  for (let j = 0; j <= count; j++) {
    const target = (total * j) / count;
    while (k < steps && cum[k + 1] < target) k++;
    const span = cum[k + 1] - cum[k] || 1;
    out.push(lo + ((hi - lo) * (k + (target - cum[k]) / span)) / steps);
  }
  return out;
}

/** Ersetzt den Wert, der `want` am nächsten liegt (Mundspalt, Mundwinkel liegen genau auf dem Raster). */
function snap(values: number[], want: number): number {
  let best = 0;
  for (let i = 1; i < values.length; i++) if (Math.abs(values[i] - want) < Math.abs(values[best] - want)) best = i;
  values[best] = want;
  return best;
}

export interface HeadBuild {
  mesh: SoftMesh;
  spec: HeadSpec;
  /** Gelenke von Kiefer und Augen. */
  pivots: { jaw: Vec3; eyeL: Vec3; eyeR: Vec3 };
  /** Morph-Ziele (relative Verschiebung je Punkt, in Pixeln) in der Reihenfolge von MORPHS. */
  morphs(): Float32Array[];
}

export const HEAD_TEXTURE = { w: 512, h: 256 } as const;

/** Bildkoordinate eines Hautpunktes (zur Kopf-Textur). */
export const headUv = (theta: number, phi: number): [number, number] => [
  (theta + Math.PI) / (Math.PI * 2),
  (phi + Math.PI / 2) / Math.PI,
];

const SKIN: Surface = { rough: 0.6, glow: 1 };
const LIP: Surface = { rough: 0.45, glow: 1 };
const EYE: Surface = { rough: 0.12, glow: 1 };

export interface HeadColors {
  skin: number;
  /** Farbe der Lidränder und Wimpern. */
  lash: number;
  teeth: number;
  /** Goldzahn oder Grill. */
  gold: 'none' | 'gold' | 'grill';
}

/** Baut den Kopf: Haut mit Mundspalt, Augäpfel, Lider, Mundhöhle und Zähne. */
export function buildHead(spec: HeadSpec, colors: HeadColors, detail = 1): HeadBuild {
  const mesh = new SoftMesh(detail);
  mesh.plainUv = [1 - 1.5 / HEAD_TEXTURE.w, 1 - 1.5 / HEAD_TEXTURE.h];
  const head = B.head;
  const jaw = B.jaw;

  // Haut: θ von −π bis π (Naht hinten), φ von unten nach oben. Vorn und um die Augenhöhe dichter.
  // Dicht vorn im Gesicht, locker am Hinterkopf (dort liegt meist Haar darüber).
  const thetas = spread(
    Math.max(44, Math.round(86 * detail)),
    -Math.PI,
    Math.PI,
    (t) => 1 + 7 * Math.exp(-((t / 0.72) ** 2)),
  );
  const phis = spread(
    Math.max(34, Math.round(64 * detail)),
    -Math.PI / 2,
    Math.PI / 2,
    (p) => 1 + 5 * Math.exp(-(((p + 0.12) / 0.6) ** 2)),
  );
  const mouthRow = snap(phis, FACE.mouthP);
  const cornerL = snap(thetas, FACE.mouthT);
  const cornerR = snap(thetas, -FACE.mouthT);
  const cols = thetas.length;
  const grid: number[][] = [];
  mesh.part();
  for (let j = 0; j < phis.length; j++) {
    const row: number[] = [];
    for (let i = 0; i < cols; i++) {
      const theta = thetas[i];
      const phi = phis[j];
      const p = headPoint(spec, theta, phi);
      const w = j === mouthRow && i > cornerR && i < cornerL ? 0 : jawWeight(theta, phi);
      const weights: Weights =
        w > 0
          ? [
              [jaw, w],
              [head, 1 - w],
            ]
          : [[head, 1]];
      const lip = gauss(theta, phi - FACE.mouthP, 0.26, 0.11);
      row.push(mesh.vertex(p, 0xffffff, weights, lip > 0.5 ? LIP : SKIN, headUv(theta, phi), { theta, phi, skin: 1 }));
    }
    grid.push(row);
  }
  // Der Mundspalt: Die Unterlippe bekommt eigene Punkte auf der Linie, die ganz am Kiefer hängen.
  const lower = new Map<number, number>();
  for (let i = cornerR + 1; i < cornerL; i++) {
    const theta = thetas[i];
    const phi = FACE.mouthP;
    lower.set(
      i,
      mesh.vertex(headPoint(spec, theta, phi), 0xffffff, [[jaw, 1]], LIP, headUv(theta, phi), { theta, phi, skin: 1 }),
    );
  }
  for (let j = 0; j + 1 < phis.length; j++) {
    for (let i = 0; i + 1 < cols; i++) {
      const below = j === mouthRow - 1;
      const pick = (row: number, col: number): number =>
        row === mouthRow && below && lower.has(col) ? (lower.get(col) as number) : grid[row][col];
      mesh.quad(pick(j, i), pick(j, i + 1), pick(j + 1, i + 1), pick(j + 1, i));
    }
  }
  // Naht hinten: beide Spalten bekommen dieselbe Normale.
  mesh.part();
  const n = mesh.normal;
  for (const row of grid) {
    const a = row[0];
    const b = row[cols - 1];
    for (let k = 0; k < 3; k++) {
      const v = (n[a * 3 + k] + n[b * 3 + k]) / 2;
      n[a * 3 + k] = v;
      n[b * 3 + k] = v;
    }
  }

  // Mundhöhle und Zähne (hinter den Lippen).
  const mouth = headPoint(spec, 0, FACE.mouthP);
  mesh.ellipsoid(
    [0, mouth[1] - 0.2, mouth[2] - 1.7],
    [1.5, 1.05, 1.3],
    [
      [head, 0.5],
      [jaw, 0.5],
    ],
    0x2a0d10,
    { rough: 0.5, glow: 0.3 },
    [10, 8],
  );
  const toothColor = (i: number, upper: boolean): number => {
    if (colors.gold === 'grill') return upper ? 0xd9b24a : 0xc8ccd0;
    if (colors.gold === 'gold' && upper && i === 2) return 0xdcb043;
    return colors.teeth;
  };
  // In der Ferne keine Zähne: dort sieht man nur die dunkle Mundhöhle.
  for (const upper of detail >= 1 ? [true, false] : []) {
    for (let i = 0; i < 6; i++) {
      const t = (i - 2.5) * 0.065;
      const base = headPoint(spec, t, FACE.mouthP + (upper ? 0.03 : -0.03), 0, false);
      mesh.roundBox(
        [base[0] * 0.86, base[1] + (upper ? 0.02 : -0.02), base[2] - 0.55 - Math.abs(t) * 1.4],
        [0.36, 0.42, 0.3],
        upper ? [[head, 1]] : [[jaw, 1]],
        toothColor(i, upper),
        { rough: colors.gold === 'none' ? 0.3 : 0.2, glow: 0.5 },
        undefined,
        [8, 6],
      );
    }
  }

  // Augen: Augapfel mit Iris und Pupille, darüber die Lider (Schalen um den Augapfel).
  const eyeL = eyeCenter(spec, 1);
  const eyeR = eyeCenter(spec, -1);
  for (const [center, side] of [
    [eyeL, 1],
    [eyeR, -1],
  ] as const) {
    buildEye(mesh, center, spec, side === 1 ? B.eyeL : B.eyeR);
    buildLids(mesh, center, spec, side, colors, side === 1 ? [B.lidUL, B.lidLL] : [B.lidUR, B.lidLR]);
  }

  return {
    mesh,
    spec,
    pivots: { jaw: jawPivot(spec), eyeL, eyeR },
    morphs(): Float32Array[] {
      return MORPHS.map((id) => {
        const out = new Float32Array(mesh.count * 3);
        mesh.tags.forEach((tag, v) => {
          if (!tag || tag.skin <= 0) return;
          const [dx, dy, dz] = morphDelta(id, tag.theta, tag.phi);
          out[v * 3] = dx * tag.skin;
          out[v * 3 + 1] = dy * tag.skin;
          out[v * 3 + 2] = dz * tag.skin;
        });
        return out;
      });
    },
  };
}

/** Augapfel: Ringe um die Blickrichtung, scharfe Kanten an Pupille und Iris. */
function buildEye(mesh: SoftMesh, c: Vec3, s: HeadSpec, bone: number): void {
  mesh.part();
  const r = s.eye;
  const around = mesh.segs(18, 10);
  // Winkel von der Blickrichtung: Pupille bis 0,17, Iris bis 0,5, dann das Weiße.
  const rings: Array<[number, number]> = [
    [0, 0x0b0b0d],
    [0.16, 0x0b0b0d],
    [0.17, shadeHex(s.iris, 1.1)],
    [0.32, s.iris],
    [0.46, shadeHex(s.iris, 0.7)],
    [0.5, 0x3a3532],
    [0.53, 0xe8e2da],
    [0.9, 0xe6ded6],
    [1.4, 0xd8c4bc],
    [2.2, 0xc8aaa4],
    [Math.PI, 0xb89a94],
  ];
  const ids: number[][] = [];
  for (const [alpha, color] of rings) {
    const row: number[] = [];
    for (let i = 0; i < around; i++) {
      const beta = (i / around) * Math.PI * 2;
      // Die Hornhaut wölbt sich über der Iris ein wenig vor.
      const bulge = alpha < 0.5 ? 0.06 * Math.cos((alpha / 0.5) * (Math.PI / 2)) : 0;
      const rr = r + bulge;
      const p: Vec3 = [
        c[0] + Math.sin(alpha) * Math.cos(beta) * rr,
        c[1] + Math.sin(alpha) * Math.sin(beta) * rr,
        c[2] + Math.cos(alpha) * rr,
      ];
      row.push(mesh.vertex(p, color, [[bone, 1]], EYE));
    }
    ids.push(row);
  }
  for (let j = 0; j + 1 < ids.length; j++) {
    for (let i = 0; i < around; i++) {
      const i1 = (i + 1) % around;
      mesh.quad(ids[j][i], ids[j + 1][i], ids[j + 1][i1], ids[j][i1]);
    }
  }
  mesh.part();
}

/** Lider: Schalen um den Augapfel, oben und unten; die Lid-Knochen drehen sie um die Mitte des Auges. */
function buildLids(
  mesh: SoftMesh,
  c: Vec3,
  s: HeadSpec,
  side: 1 | -1,
  colors: HeadColors,
  bones: readonly [number, number],
): void {
  const r = s.eye + 0.07;
  const lidSkin = mixHex(colors.skin, 0x9a5a50, 0.12);
  const az = 1.3;
  const cols = 16;
  // Oberlid von der Kante (0,4 über der Mitte) bis über den Augapfel; Unterlid von der Kante (−0,48) nach unten.
  const lids: Array<{ from: number; to: number; bone: number; upper: boolean }> = [
    { from: 0.27, to: 1.55, bone: bones[0], upper: true },
    { from: -0.43, to: -1.4, bone: bones[1], upper: false },
  ];
  for (const lid of lids) {
    mesh.part();
    const steps = 7;
    const ids: number[][] = [];
    // Erster Ring: die Kante, nach innen umgeschlagen (Dicke des Lids), dann die Schale.
    for (let k = -1; k <= steps; k++) {
      const e = k < 0 ? lid.from : lid.from + ((lid.to - lid.from) * k) / steps;
      const rr = k < 0 ? s.eye + 0.01 : r;
      const row: number[] = [];
      for (let i = 0; i <= cols; i++) {
        const a = -az + (2 * az * i) / cols;
        // Die Lidkante folgt einer leichten Kurve: in der Mitte am höchsten (oben) bzw. tiefsten (unten).
        const curve = (lid.upper ? -0.12 : 0.1) * (a / az) ** 2;
        const ee = k <= 0 ? e + curve : e;
        const p: Vec3 = [
          c[0] + Math.sin(a) * Math.cos(ee) * rr,
          c[1] + Math.sin(ee) * rr,
          c[2] + Math.cos(a) * Math.cos(ee) * rr,
        ];
        const edge = k <= 0;
        const color = edge ? (lid.upper ? colors.lash : mixHex(lidSkin, 0x7a3a3a, 0.35)) : lidSkin;
        row.push(mesh.vertex(p, color, [[lid.bone, 1]], edge ? { rough: 0.5, glow: 1 } : SKIN));
      }
      ids.push(row);
    }
    for (let k = 0; k + 1 < ids.length; k++) {
      for (let i = 0; i < cols; i++) {
        if (lid.upper) mesh.quad(ids[k][i], ids[k][i + 1], ids[k + 1][i + 1], ids[k + 1][i]);
        else mesh.quad(ids[k][i], ids[k + 1][i], ids[k + 1][i + 1], ids[k][i + 1]);
      }
    }
    mesh.part();
  }
  void side;
}
