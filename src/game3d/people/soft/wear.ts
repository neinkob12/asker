// Was an der weichen Figur hängt: Ohren, Haare mit Volumen, Mützen und Kapuzen, Brillen, Ohrringe, Ketten, Kragen,
// Kapuze im Nacken, Krawatte, Reißverschluss, Zubehör (Rucksack, Bauchtasche, Kopfhörer, Schal, Tüte, Uhr) und die Teile
// einer Dienstkleidung (Polizei, Zoll; ohne Waffen). Im Kopf-Netz liegen nur Bart, Maske und Zigarette (sie bewegen sich
// mit dem Kiefer und der Mimik), alles andere im Körper-Netz am Kopfknochen.

import type { Look } from '../../../core';
import type { DetailPlan } from '../details';
import { earsCovered } from '../paintKit';
import type { Shape } from '../rig';
import type { BodyBuild } from './body';
import { FACE, type HeadSpec, headPoint, jawWeight } from './head';
import { mixHex, type Ring, type SoftMesh, type Surface, shadeHex, type Vec3, type Weights, X, Z } from './mesh';
import { beardMask, hairline } from './paintHead';
import { armXOf, B } from './rig';

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (e0: number, e1: number, v: number): number => {
  const t = clamp((v - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
};

const HEAD: Weights = [[B.head, 1]];
const HAIR_SURFACE: Surface = { rough: 0.55, glow: 0 };
const METAL: Surface = { rough: 0.22, glow: 0 };

/** Schwarzes Haar ist nie ganz schwarz, sonst sieht man keine Form. */
const liftHair = (hair: number): number => mixHex(hair, 0x5a4a40, hair < 0x202020 ? 0.18 : 0.04);

/** Feste, weiche Unebenheit über den Kopfwinkeln (für Locken, Strähnen). */
function bumps(theta: number, phi: number, seed: number, freq: number): number {
  return (
    Math.sin(theta * freq + seed) * Math.sin(phi * freq * 1.3 + seed * 1.7) * 0.5 +
    Math.sin(theta * freq * 2.1 + seed * 2.3) * Math.sin(phi * freq * 2.4 + seed) * 0.3 +
    Math.sin((theta + phi) * freq * 3.7 + seed * 0.7) * 0.2
  );
}

/**
 * Schale über dem Kopf: ein Raster über (θ, φ) mit einer Höhe über der Haut. Wo die Höhe ≤ 0 ist, liegt die Schale unter
 * der Haut (unsichtbar), so gibt es keine harte Kante, sondern einen weichen Ansatz.
 */
function shell(
  mesh: SoftMesh,
  spec: HeadSpec,
  opts: {
    phiMin: number;
    phiMax?: number;
    thetaMin?: number;
    thetaMax?: number;
    cols?: number;
    rows?: number;
    lift: (theta: number, phi: number) => number;
    color: (theta: number, phi: number) => number;
    surface: Surface;
    weights?: (theta: number, phi: number) => Weights;
    /** Für das Kopf-Netz: Punkte tragen ihre Lage, damit die Mimik sie mitnimmt. */
    tagged?: boolean;
    /** Lässt Vierecke aus (z.B. den Mundspalt eines Bartes). */
    skip?: (theta: number, phi: number) => boolean;
  },
): void {
  mesh.part();
  const t0 = opts.thetaMin ?? -Math.PI;
  const t1 = opts.thetaMax ?? Math.PI;
  const p0 = opts.phiMin;
  const p1 = opts.phiMax ?? Math.PI / 2;
  const cols = mesh.segs(opts.cols ?? 56, 12);
  const rows = mesh.segs(opts.rows ?? 26, 8);
  const ids: number[][] = [];
  const thetaAt = (i: number): number => t0 + ((t1 - t0) * i) / cols;
  const phiAt = (j: number): number => p0 + ((p1 - p0) * j) / rows;
  for (let j = 0; j <= rows; j++) {
    const row: number[] = [];
    for (let i = 0; i <= cols; i++) {
      const theta = thetaAt(i);
      const phi = phiAt(j);
      const lift = opts.lift(theta, phi);
      const p = headPoint(spec, theta, phi, lift > 0 ? lift : lift - 0.4, false);
      const w = opts.weights ? opts.weights(theta, phi) : HEAD;
      row.push(
        mesh.vertex(
          p,
          opts.color(theta, phi),
          w,
          opts.surface,
          undefined,
          opts.tagged ? { theta, phi, skin: 1 } : null,
        ),
      );
    }
    ids.push(row);
  }
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      if (opts.skip?.((thetaAt(i) + thetaAt(i + 1)) / 2, (phiAt(j) + phiAt(j + 1)) / 2)) continue;
      mesh.quad(ids[j][i], ids[j][i + 1], ids[j + 1][i + 1], ids[j + 1][i]);
    }
  }
  mesh.part();
}

// ---------------------------------------------------------------------------------------------------------- Kopf

export interface WearInput {
  look: Look;
  shape: Shape;
  spec: HeadSpec;
  plan: DetailPlan;
  body: BodyBuild;
  skin: number;
  hair: number;
  top: number;
  /** Fester Zufall für Farben und Formen des Zubehörs. */
  detail: () => number;
}

const CAP_COLORS = [0x1c1c22, 0x2a3550, 0x6a1e26, 0xd8d4c8, 0x3a4a32, 0xb8862a];
const BEANIE_COLORS = [0x1c1c22, 0x6a1e26, 0x3a4a62, 0x8a8478, 0xc87a2a, 0x2a4a3a];
const TIE_COLORS = [0x6a1e26, 0x1e2a4a, 0x2a2a30, 0x4a3a62];

export function buildEars(mesh: SoftMesh, input: WearInput): void {
  if (earsCovered(input.look)) return;
  const { spec, skin } = input;
  for (const side of [1, -1] as const) {
    const base = headPoint(spec, side * 1.5, 0.02, -0.1, false);
    const inner = mixHex(skin, 0x8a4038, 0.25);
    mesh.ellipsoid(
      [base[0] + side * 0.25, base[1] - 0.1, base[2] - 0.35],
      [0.42, 1.75, 1.05],
      HEAD,
      (_p, n) => (n[0] * side > 0.35 && Math.abs(n[1]) < 0.55 && n[2] > -0.3 ? inner : skin),
      { rough: 0.6, glow: 1 },
      [12, 10],
      [
        [Math.cos(0.25), 0, side * -Math.sin(0.25)],
        [0, Math.cos(0.2), Math.sin(0.2)],
        [side * Math.sin(0.25), -Math.sin(0.2), Math.cos(0.25)],
      ],
    );
  }
}

/** Haare mit Volumen (alles außer Glatze und ganz kurzen Frisuren, die nur gemalt sind). */
export function buildHair(mesh: SoftMesh, input: WearInput): void {
  const { look, spec, hair, detail } = input;
  const style = look.hair;
  const hat = look.hat;
  if (style === 'bald' || style === 'buzz' || style === 'cornrows') return;
  if (hat === 'balaclava' || hat === 'hood') {
    if (style !== 'long' && style !== 'braids' && style !== 'dreads') return;
  }
  const seed = detail() * 10;
  const hatCovers = hat !== 'none';
  const color = (theta: number, phi: number): number => {
    const v = bumps(theta, phi, seed, 9) * 0.16 + bumps(theta, phi, seed + 3, 31) * 0.1 + 1 + (phi > 1 ? 0.08 : 0);
    return shadeHex(liftHair(hair), v);
  };
  const surface: Surface = style === 'slick' || style === 'tight' ? { rough: 0.32, glow: 0 } : HAIR_SURFACE;
  const thickness: Partial<Record<Look['hair'], number>> = {
    short: 0.5,
    side: 0.8,
    slick: 0.4,
    curly: 1.0,
    afro: 2.8,
    fade: 0.42,
    undercut: 1.0,
    long: 0.6,
    bun: 0.5,
    ponytail: 0.45,
    tight: 0.3,
    braids: 0.45,
    dreads: 0.8,
    mullet: 0.7,
  };
  const base = thickness[style] ?? 0.5;
  shell(mesh, spec, {
    phiMin: style === 'afro' ? -0.7 : -0.55,
    cols: 64,
    rows: 28,
    surface,
    color,
    lift: (theta, phi) => {
      const at = Math.abs(theta);
      const line = hairline(look, theta);
      let m = smooth(line + 0.02, line + 0.13, phi);
      // Unter einer Mütze nur, was herausschaut (Nacken, Schläfen).
      if (hatCovers && phi > 0.25) m *= 0;
      let t = base;
      if (style === 'fade' || style === 'undercut')
        m *= smooth(0.62, 0.82, phi) + (at < 0.8 ? 0.3 * smooth(0.5, 0.7, phi) : 0);
      if (style === 'undercut' && at < 0.5 && phi > 0.5) t += 0.6 * smooth(0.9, 0.6, phi);
      if (style === 'side') t += (theta > 0.2 ? 0.4 : 0) * smooth(0.4, 1.1, phi);
      if (style === 'curly') t += 0.45 * bumps(theta, phi, seed, 14);
      if (style === 'afro') t += 0.5 * bumps(theta, phi, seed, 11) + 0.6 * smooth(0.5, 1.4, phi);
      if (style === 'dreads') t += 0.3 * bumps(theta, phi, seed, 16);
      if (style === 'mullet' && at > 2) t += 0.4 * smooth(0.2, -0.4, phi);
      // Vorn am Ansatz dünner, oben voller.
      t *= 0.55 + 0.45 * smooth(line, line + 0.4, phi);
      return m * t;
    },
  });

  const back = (phi: number, lift: number): Vec3 => headPoint(spec, Math.PI, phi, lift, false);
  const hairW: Weights = HEAD;
  if (style === 'bun' && !hatCovers) {
    const p = headPoint(spec, Math.PI, 1.0, 1.2, false);
    mesh.ellipsoid(p, [1.7, 1.5, 1.6], hairW, (pp) => color(pp[0], pp[1]), surface, [14, 10]);
  }
  if (style === 'tight') {
    const p = back(-0.15, 0.9);
    mesh.ellipsoid(p, [1.2, 1.1, 1.0], hairW, hair, surface, [12, 8]);
  }
  if (style === 'ponytail') {
    const start = back(0.15, 0.4);
    const pts: Vec3[] = [];
    for (let i = 0; i <= 10; i++) {
      const t = i / 10;
      pts.push([start[0], start[1] - t * 11, start[2] - 0.8 - 1.6 * Math.sin(t * 1.6)]);
    }
    mesh.tube(
      pts,
      (t) => 1.15 * (1 - 0.6 * t) + 0.15,
      (t) =>
        t < 0.3
          ? HEAD
          : [
              [B.head, 0.6],
              [B.spine, 0.4],
            ],
      hair,
      surface,
      10,
    );
  }
  if (style === 'braids') {
    for (const side of [1, -1] as const) {
      const start = headPoint(spec, side * 1.6, -0.35, 0.3, false);
      const pts: Vec3[] = [];
      for (let i = 0; i <= 10; i++) {
        const t = i / 10;
        pts.push([start[0] + side * (0.6 + t * 0.8), start[1] - t * 12, start[2] + 1.2 * t]);
      }
      mesh.tube(
        pts,
        (t) => 0.75 * (1 - 0.4 * t) * (1 + 0.15 * Math.sin(t * 40)),
        (t) =>
          t < 0.3
            ? HEAD
            : [
                [B.head, 0.5],
                [B.spine, 0.5],
              ],
        hair,
        surface,
        8,
      );
    }
  }
  if (style === 'long') {
    // Vorhang aus Haar hinten und an den Seiten bis auf die Schultern.
    const rows = 9;
    const cols = 22;
    mesh.part();
    const ids: number[][] = [];
    for (let j = 0; j <= rows; j++) {
      const t = j / rows;
      const row: number[] = [];
      for (let i = 0; i <= cols; i++) {
        const theta = Math.PI * 0.42 + (Math.PI * 1.16 * i) / cols;
        const top = headPoint(spec, theta, -0.1, base + 0.15, false);
        const out = 1 + t * 1.5;
        const dx = (top[0] - spec.c[0]) * (out - 1) * 0.35;
        const dz = (top[2] - spec.c[2]) * (out - 1) * 0.3;
        const p: Vec3 = [top[0] + dx, top[1] - t * 12, top[2] + dz - t * 0.8];
        row.push(
          mesh.vertex(
            p,
            color(theta, -t),
            t < 0.25
              ? HEAD
              : [
                  [B.head, 1 - t * 0.6],
                  [B.spine, t * 0.6],
                ],
            surface,
          ),
        );
      }
      ids.push(row);
    }
    for (let j = 0; j < rows; j++) {
      for (let i = 0; i < cols; i++) mesh.quad(ids[j][i], ids[j + 1][i], ids[j + 1][i + 1], ids[j][i + 1]);
    }
    mesh.part();
  }
  if (style === 'dreads') {
    for (let k = 0; k < 14; k++) {
      const theta = Math.PI * 0.45 + (Math.PI * 1.1 * k) / 13;
      const start = headPoint(spec, theta, -0.05 + 0.15 * Math.sin(k * 2.1), 0.6, false);
      const len = 8 + 3 * Math.sin(k * 1.7 + seed);
      const out: Vec3 = [start[0] - spec.c[0], 0, start[2] - spec.c[2]];
      const pts: Vec3[] = [];
      for (let i = 0; i <= 6; i++) {
        const t = i / 6;
        pts.push([start[0] + out[0] * 0.12 * t, start[1] - len * t, start[2] + out[2] * 0.12 * t]);
      }
      mesh.tube(
        pts,
        0.42,
        (t) =>
          t < 0.3
            ? HEAD
            : [
                [B.head, 0.5],
                [B.spine, 0.5],
              ],
        shadeHex(hair, 0.9 + 0.2 * Math.sin(k)),
        surface,
        6,
      );
    }
  }
}

/** Mützen, Kapuze, Sturmhaube, Dienstmützen. */
export function buildHat(mesh: SoftMesh, input: WearInput): void {
  const { look, spec, detail, top } = input;
  const hat = look.hat;
  if (hat === 'none') return;
  const roll = detail();
  const capColor = CAP_COLORS[Math.floor(roll * CAP_COLORS.length)];
  const beanie = BEANIE_COLORS[Math.floor(roll * BEANIE_COLORS.length)];
  const cloth: Surface = { rough: 0.85, glow: 0 };
  const front = (phi: number, lift: number): Vec3 => headPoint(spec, 0, phi, lift, false);

  const dome = (edge: (theta: number) => number, lift: number, color: number, surface = cloth, crown = 0): void =>
    shell(mesh, spec, {
      phiMin: -0.6,
      cols: 56,
      rows: 22,
      surface,
      color: (theta, phi) => (phi < edge(theta) + 0.12 ? shadeHex(color, 0.82) : color),
      lift: (theta, phi) => {
        const e = edge(theta);
        if (phi < e) return -0.2;
        return lift + crown * smooth(0.8, 1.5, phi) + 0.1 * smooth(e + 0.12, e, phi);
      },
    });

  const visor = (backwards: boolean, color: number, length = 2.9, phi = 0.6): void => {
    const theta = backwards ? Math.PI : 0;
    const base = headPoint(spec, theta, phi, 0.6, false);
    const dir = backwards ? -1 : 1;
    mesh.ellipsoid(
      [base[0], base[1] - 0.25, base[2] + dir * length * 0.55],
      [spec.a * 0.95, 0.22, length * 0.75],
      HEAD,
      color,
      cloth,
      [16, 6],
      [
        [1, 0, 0],
        [0, Math.cos(0.18), dir * Math.sin(0.18)],
        [0, -dir * Math.sin(0.18), Math.cos(0.18)],
      ],
      (n) => (n[2] * dir < -0.2 ? 0.6 : 1),
    );
  };

  switch (hat) {
    case 'cap':
    case 'backcap':
      dome((t) => (Math.abs(t) < 1.2 ? 0.52 : 0.32 - 0.25 * smooth(1.2, 2.6, Math.abs(t))), 0.45, capColor);
      visor(hat === 'backcap', shadeHex(capColor, 0.9));
      break;
    case 'beanie':
      dome((t) => (Math.abs(t) < 1.3 ? 0.42 : 0.2 - 0.3 * smooth(1.3, 2.8, Math.abs(t))), 0.75, beanie, cloth, 0.5);
      break;
    case 'skipper':
      dome((t) => 0.5 - 0.15 * smooth(1.2, 2.8, Math.abs(t)), 0.55, 0x1c2238, cloth, 0.4);
      visor(false, 0x101014, 2.2, 0.55);
      break;
    case 'bucket': {
      const color = mixHex(capColor, 0xb0a890, 0.4);
      dome(() => 0.48, 0.55, color, cloth, 0.3);
      // Krempe rundherum, leicht nach unten.
      const pts: Vec3[][] = [];
      for (const [lift, drop] of [
        [0.55, 0],
        [2.4, 1.0],
      ] as const) {
        const ring: Vec3[] = [];
        for (let i = 0; i < 28; i++) {
          const theta = -Math.PI + (Math.PI * 2 * i) / 28;
          const p = headPoint(spec, theta, 0.48, lift, false);
          ring.push([p[0], p[1] - drop, p[2]]);
        }
        pts.push(ring);
      }
      mesh.part();
      const ids = pts.map((ring) => ring.map((p) => mesh.vertex(p, color, HEAD, cloth)));
      for (let i = 0; i < 28; i++) {
        const i1 = (i + 1) % 28;
        mesh.quad(ids[0][i], ids[1][i], ids[1][i1], ids[0][i1]);
        mesh.quad(ids[0][i1], ids[1][i1], ids[1][i], ids[0][i]);
      }
      mesh.part();
      break;
    }
    case 'durag':
    case 'bandana': {
      const color =
        hat === 'durag' ? mixHex(capColor, 0x202028, 0.3) : [0x8a1e22, 0x1e3a6a, 0x1c1c22][Math.floor(roll * 3)];
      dome((t) => (Math.abs(t) < 1.2 ? 0.5 : 0.25 - 0.4 * smooth(1.2, 2.7, Math.abs(t))), 0.3, color, {
        rough: hat === 'durag' ? 0.45 : 0.8,
        glow: 0,
      });
      const knot = headPoint(spec, Math.PI, 0.05, 0.6, false);
      mesh.ellipsoid(knot, [0.9, 0.7, 0.6], HEAD, shadeHex(color, 0.85), cloth, [10, 6]);
      const tail: Vec3[] = [];
      for (let i = 0; i <= 5; i++)
        tail.push([knot[0] + Math.sin(i) * 0.3, knot[1] - i * 1.3, knot[2] - 0.4 - i * 0.15]);
      mesh.tube(tail, 0.45, HEAD, shadeHex(color, 0.9), cloth, 6);
      break;
    }
    case 'hood': {
      // Kapuze: weite Schale um den Kopf, vorn offen, hinten bis in den Nacken.
      shell(mesh, spec, {
        phiMin: -1.2,
        cols: 56,
        rows: 26,
        surface: cloth,
        color: (theta, phi) => (Math.abs(theta) < 1.05 && phi > -0.9 ? shadeHex(top, 0.78) : top),
        lift: (theta, phi) => {
          const at = Math.abs(theta);
          const open = at < 0.95 && phi < 0.62 && phi > -0.95;
          if (open) return -0.5;
          return 1.3 + 0.35 * smooth(0.6, 1.4, phi) + 0.6 * smooth(-0.3, -1.1, phi) * smooth(0.8, 2.2, at);
        },
        weights: (_theta, phi) =>
          phi < -0.7
            ? [
                [B.head, 0.5],
                [B.spine, 0.5],
              ]
            : HEAD,
      });
      break;
    }
    case 'balaclava': {
      const color = 0x18181c;
      shell(mesh, spec, {
        phiMin: -1.45,
        cols: 64,
        rows: 30,
        surface: { rough: 0.9, glow: 0 },
        color: () => color,
        lift: (theta, phi) => {
          const eye = Math.abs(Math.abs(theta) - FACE.eyeT) < 0.3 && Math.abs(phi - FACE.eyeP) < 0.11;
          const bridge = Math.abs(theta) < 0.1 && Math.abs(phi - FACE.eyeP) < 0.08;
          return eye || bridge ? -0.5 : 0.35;
        },
        weights: (theta, phi) => {
          const w = jawWeight(theta, phi);
          return w > 0
            ? [
                [B.jaw, w],
                [B.head, 1 - w],
              ]
            : phi < -1.1
              ? [
                  [B.head, 0.6],
                  [B.spine, 0.4],
                ]
              : HEAD;
        },
      });
      break;
    }
    case 'police':
    case 'customs': {
      const color = hat === 'police' ? 0x1e2640 : 0x2a3a2c;
      dome(() => 0.5, 0.55, color, cloth, 1.2);
      // Band und Abzeichen.
      const band: Vec3[] = [];
      for (let i = 0; i <= 28; i++) {
        const theta = -Math.PI + (Math.PI * 2 * i) / 28;
        band.push(headPoint(spec, theta, 0.6, 0.75, false));
      }
      mesh.tube(band, 0.45, HEAD, 0x101014, cloth, 6, true);
      visor(false, 0x0c0c10, 2.4, 0.56);
      const badge = front(0.78, 1.05);
      mesh.ellipsoid(badge, [0.55, 0.6, 0.18], HEAD, hat === 'police' ? 0xd8c070 : 0xc8c8c0, METAL, [10, 6]);
      break;
    }
  }
}

/** Brille: Gestell um beide Augen, Steg, Bügel zu den Ohren; Sonnenbrillen mit dunklen Gläsern. */
export function buildGlasses(mesh: SoftMesh, input: WearInput): void {
  const { look, spec } = input;
  if (look.glasses === 'none' || look.hat === 'balaclava') return;
  const sun = look.glasses === 'sun';
  const square = look.glasses === 'square';
  const frameColor = sun ? 0x141416 : square ? 0x1c1c20 : 0x8a6a3a;
  const frameSurface: Surface = { rough: sun || square ? 0.35 : 0.25, glow: 0 };
  const lift = 0.95;
  const centers: Vec3[] = [];
  for (const side of [1, -1] as const) {
    const c = headPoint(spec, side * FACE.eyeT, FACE.eyeP - 0.01, lift, false);
    centers.push(c);
    const pts: Vec3[] = [];
    const rx = sun ? 1.35 : square ? 1.25 : 1.05;
    const ry = sun ? 1.0 : square ? 0.85 : 1.0;
    for (let i = 0; i < 24; i++) {
      const a = (i / 24) * Math.PI * 2;
      const ca = Math.cos(a);
      const sa = Math.sin(a);
      const k = square ? 1 / (Math.abs(ca) ** 4 + Math.abs(sa) ** 4) ** 0.25 : 1;
      pts.push([c[0] + ca * rx * k, c[1] + sa * ry * k, c[2] - 0.15 * (ca * side) ** 2]);
    }
    mesh.tube(pts, sun ? 0.2 : 0.14, HEAD, frameColor, frameSurface, 6, true);
    if (sun) {
      // Glas: flache Scheibe in der Fassung.
      mesh.ellipsoid(
        [c[0], c[1], c[2] - 0.05],
        [rx * 0.98, ry * 0.98, 0.12],
        HEAD,
        0x0c0e14,
        { rough: 0.08, glow: 0 },
        [16, 6],
      );
    }
    // Bügel zum Ohr.
    const ear = headPoint(spec, side * 1.45, 0.12, 0.35, false);
    const hinge: Vec3 = [c[0] + side * (sun ? 1.35 : 1.15), c[1] + 0.1, c[2] - 0.3];
    mesh.tube([hinge, [hinge[0] + side * 0.3, hinge[1], hinge[2] - 1.2], ear], 0.12, HEAD, frameColor, frameSurface, 5);
  }
  // Steg.
  const mid: Vec3 = [(centers[0][0] + centers[1][0]) / 2, centers[0][1] + 0.25, centers[0][2] + 0.25];
  mesh.tube(
    [
      [centers[0][0] - 1.0, centers[0][1] + 0.2, centers[0][2]],
      mid,
      [centers[1][0] + 1.0, centers[1][1] + 0.2, centers[1][2]],
    ],
    0.12,
    HEAD,
    frameColor,
    frameSurface,
    5,
  );
}

export function buildEarrings(mesh: SoftMesh, input: WearInput): void {
  const { look, spec } = input;
  if (look.earring === 'none' || earsCovered(look)) return;
  const gold = 0xdab245;
  const sides: Array<1 | -1> = look.earring === 'hoops' ? [1, -1] : [1];
  for (const side of sides) {
    const lobe = headPoint(spec, side * 1.53, -0.2, 0.15, false);
    if (look.earring === 'stud') {
      mesh.ellipsoid([lobe[0] + side * 0.35, lobe[1], lobe[2]], [0.22, 0.22, 0.22], HEAD, 0xe8e8f0, METAL, [8, 6]);
      continue;
    }
    const r = look.feminine ? 0.9 : 0.6;
    const pts: Vec3[] = [];
    for (let i = 0; i < 16; i++) {
      const a = (i / 16) * Math.PI * 2;
      pts.push([lobe[0] + side * 0.4, lobe[1] - r + Math.cos(a) * r, lobe[2] + Math.sin(a) * r]);
    }
    mesh.tube(pts, 0.1, HEAD, gold, METAL, 5, true);
  }
}

// ------------------------------------------------------------------------------------------------- Kopf-Netz

/** Bart als Schale im Kopf-Netz (bewegt sich mit Kiefer und Mimik). Stoppeln sind nur gemalt. */
export function buildBeard(mesh: SoftMesh, input: WearInput): void {
  const { look, spec, hair, detail } = input;
  const thickness = { none: 0, stubble: 0, moustache: 0.5, goatee: 0.6, full: 0.85, chinstrap: 0.45 }[look.beard];
  if (thickness <= 0 || look.mask !== 'none' || look.hat === 'balaclava') return;
  const seed = detail() * 10;
  shell(mesh, spec, {
    phiMin: -1.3,
    phiMax: 0.05,
    thetaMin: -1.6,
    thetaMax: 1.6,
    cols: 60,
    rows: 34,
    tagged: true,
    surface: HAIR_SURFACE,
    color: (theta, phi) => shadeHex(hair, 0.95 + 0.15 * bumps(theta, phi, seed, 18)),
    lift: (theta, phi) => {
      const m = beardMask(look, theta, phi);
      if (m < 0.2) return -0.2;
      return thickness * smooth(0.2, 0.6, m) * (0.85 + 0.3 * bumps(theta, phi, seed, 22)) + (phi < -0.6 ? 0.2 : 0);
    },
    weights: (theta, phi) => {
      const w = jawWeight(theta, phi);
      return w > 0
        ? [
            [B.jaw, w],
            [B.head, 1 - w],
          ]
        : HEAD;
    },
    skip: (theta, phi) => Math.abs(theta) < FACE.mouthT + 0.04 && Math.abs(phi - FACE.mouthP) < 0.03,
  });
}

/** Maske (FFP oder Schlauchschal) im Kopf-Netz. */
export function buildMask(mesh: SoftMesh, input: WearInput): void {
  const { look, spec, detail } = input;
  if (look.mask === 'none' || look.hat === 'balaclava') return;
  const ffp = look.mask === 'ffp';
  const color = ffp ? 0xe8e8e2 : [0x1c1c22, 0x3a3a42, 0x4a2a2a][Math.floor(detail() * 3)];
  shell(mesh, spec, {
    phiMin: -1.35,
    phiMax: 0.05,
    thetaMin: ffp ? -1.45 : -Math.PI,
    thetaMax: ffp ? 1.45 : Math.PI,
    cols: ffp ? 40 : 56,
    rows: 22,
    tagged: true,
    surface: { rough: 0.9, glow: 0 },
    color: () => color,
    lift: (theta, phi) => {
      const top = ffp ? -0.02 : -0.08;
      if (phi > top) return -0.3;
      if (ffp && Math.abs(theta) > 1.25) return -0.3;
      if (ffp && phi < -1.0) return -0.3;
      return (ffp ? 0.55 : 0.5) + 0.25 * smooth(-0.2, -0.05, phi) * (ffp ? 1 : 0);
    },
    weights: (theta, phi) => {
      const w = jawWeight(theta, phi) * 0.6;
      return w > 0
        ? [
            [B.jaw, w],
            [B.head, 1 - w],
          ]
        : phi < -1.1
          ? [
              [B.head, 0.6],
              [B.spine, 0.4],
            ]
          : HEAD;
    },
  });
  if (ffp) {
    for (const side of [1, -1] as const) {
      const a = headPoint(spec, side * 1.2, -0.05, 0.45, false);
      const b = headPoint(spec, side * 1.55, 0.05, 0.3, false);
      mesh.tube([a, b], 0.08, HEAD, 0xe0e0dc, { rough: 0.9, glow: 0 }, 4);
    }
  }
}

/** Zigarette, Joint oder Zahnstocher im Mundwinkel (am Kiefer, die Glut leuchtet nachts). */
export function buildMouthItem(mesh: SoftMesh, input: WearInput): void {
  const { look, spec } = input;
  if (look.mouthItem === 'none' || look.mask !== 'none' || look.hat === 'balaclava') return;
  const start = headPoint(spec, 0.15, FACE.mouthP - 0.01, 0.1);
  const dir: Vec3 = [0.35, -0.3, 0.88];
  const len = look.mouthItem === 'toothpick' ? 2.6 : look.mouthItem === 'joint' ? 4.6 : 4.2;
  const r = look.mouthItem === 'toothpick' ? 0.07 : look.mouthItem === 'joint' ? 0.2 : 0.17;
  const pts: Vec3[] = [];
  for (let i = 0; i <= 4; i++) {
    const t = i / 4;
    pts.push([start[0] + dir[0] * len * t, start[1] + dir[1] * len * t, start[2] + dir[2] * len * t - 0.6]);
  }
  const jaw: Weights = [
    [B.jaw, 0.7],
    [B.head, 0.3],
  ];
  if (look.mouthItem === 'toothpick') {
    mesh.tube(pts, r, jaw, 0xd8c090, { rough: 0.8, glow: 0 }, 5);
    return;
  }
  mesh.tube(
    pts,
    (t) => (look.mouthItem === 'joint' ? r * (0.7 + 0.5 * t) : r),
    jaw,
    (t) => (t < 0.25 && look.mouthItem === 'cigarette' ? 0xc8803a : 0xeeeae2),
    { rough: 0.85, glow: 0.2 },
    6,
  );
  const tip = pts[pts.length - 1];
  mesh.ellipsoid(tip, [r * 1.05, r * 1.05, r * 0.6], jaw, 0xff6a20, { rough: 0.6, glow: 1 }, [8, 5]);
}

// ---------------------------------------------------------------------------------------------- Oberkörper

/** Kragen, Kapuze im Nacken, Taschen, Reißverschluss, Krawatte, Knöpfe, Ketten. */
export function buildTopDetails(mesh: SoftMesh, input: WearInput): void {
  const { look, body, top, detail } = input;
  const spine: Weights = [[B.spine, 1]];
  const neckRing = (
    y: number,
    lift: number,
    from: number,
    to: number,
    height: number,
    color: number,
    surface: Surface,
  ): void => {
    const rings: Vec3[][] = [];
    for (const [dy, extra] of [
      [0, 0],
      [height, 0.35],
    ] as const) {
      const ring: Vec3[] = [];
      for (let i = 0; i <= 20; i++) {
        const a = from + ((to - from) * i) / 20;
        const h = body.torsoHalf(y + dy);
        const r = Math.min(h.ru, h.rv) * 0.62 + lift + extra;
        ring.push([Math.sin(a) * r, y + dy, h.z - 0.3 + Math.cos(a) * r * 0.95]);
      }
      rings.push(ring);
    }
    mesh.part();
    const ids = rings.map((ring) => ring.map((p) => mesh.vertex(p, color, spine, surface)));
    for (let i = 0; i < 20; i++) {
      mesh.quad(ids[0][i], ids[0][i + 1], ids[1][i + 1], ids[1][i]);
      mesh.quad(ids[0][i + 1], ids[0][i], ids[1][i], ids[1][i + 1]);
    }
    mesh.part();
  };
  const darker = shadeHex(top, 0.78);
  switch (look.top) {
    case 'hoodie': {
      // Kapuze liegt gebauscht im Nacken.
      if (look.hat !== 'hood') {
        const pts: Vec3[] = [];
        for (let i = 0; i <= 12; i++) {
          const a = Math.PI * 0.45 + (Math.PI * 1.1 * i) / 12;
          const h = body.torsoHalf(96);
          pts.push([
            Math.sin(a) * (h.ru * 0.55),
            96.6 + 0.6 * Math.sin((i / 12) * Math.PI),
            h.z + Math.cos(a) * (h.rv * 0.75) - 0.3,
          ]);
        }
        mesh.tube(
          pts,
          (t) => 1.3 * Math.sin(Math.PI * (0.15 + 0.7 * t)) + 0.3,
          spine,
          darker,
          { rough: 0.9, glow: 0 },
          10,
        );
      }
      // Bauchtasche und Kordeln.
      const z = body.chestFront(66);
      mesh.roundBox([0, 66, z - 0.2], [9.5, 5, 0.9], spine, shadeHex(top, 0.92), { rough: 0.9, glow: 0 });
      for (const side of [1, -1] as const) {
        const f = body.chestFront(94);
        mesh.tube(
          [
            [side * 1.3, 96.5, f - 0.1],
            [side * 1.4, 92, body.chestFront(92) + 0.15],
            [side * 1.5, 88.5, body.chestFront(88.5) + 0.2],
          ],
          0.17,
          spine,
          0xe8e4dc,
          { rough: 0.8, glow: 0 },
          5,
        );
      }
      break;
    }
    case 'jacket':
    case 'leather':
    case 'raincoat':
    case 'bomber':
    case 'puffer':
    case 'tracksuit': {
      const surface: Surface = look.top === 'leather' ? { rough: 0.38, glow: 0 } : { rough: 0.85, glow: 0 };
      const open = look.top === 'jacket' || look.top === 'leather' || look.top === 'raincoat';
      neckRing(
        96.6,
        0.9,
        open ? -2.6 : -Math.PI,
        open ? 2.6 : Math.PI,
        look.top === 'puffer' ? 2.6 : 1.8,
        look.top === 'bomber' ? darker : top,
        surface,
      );
      if (!open) {
        // Reißverschluss mit Zipper oben.
        const zTop = body.chestFront(93);
        mesh.roundBox([0, 92.6, zTop + 0.1], [0.5, 1.1, 0.3], spine, 0xb8b8c0, METAL);
      }
      break;
    }
    case 'suit': {
      const roll = detail();
      const tie = TIE_COLORS[Math.floor(roll * TIE_COLORS.length)];
      const pts: Vec3[] = [];
      for (let i = 0; i <= 8; i++) {
        const y = 96.5 - i * 2.2;
        pts.push([0, y, body.chestFront(y) + 0.08]);
      }
      mesh.tube(pts, (t) => (t < 0.08 ? 0.6 : 0.45 + 0.45 * t), spine, tie, { rough: 0.5, glow: 0 }, 6);
      for (const y of [72, 66])
        mesh.ellipsoid([0, y, body.chestFront(y) + 0.1], [0.35, 0.35, 0.15], spine, 0x101014, METAL, [8, 6]);
      neckRing(96.4, 0.9, -2.2, 2.2, 1.2, 0xe6e4de, { rough: 0.8, glow: 0 });
      break;
    }
    case 'openshirt':
      neckRing(96.4, 1.0, -2.4, 2.4, 1.6, top, { rough: 0.85, glow: 0 });
      break;
    default:
      break;
  }

  // Kette um den Hals.
  if (look.chain !== 'none') {
    const thick = look.chain === 'thick';
    const low = look.chain === 'pendant' ? 86 : thick ? 89 : 90.5;
    const pts: Vec3[] = [];
    for (let i = 0; i < 28; i++) {
      const a = (i / 28) * Math.PI * 2;
      const f = Math.cos(a);
      const y = 97.6 - (low < 97 ? (97.6 - low) * Math.max(0, f) ** 1.6 : 0);
      const h = body.torsoHalf(y);
      const rx = y > 96 ? 3.8 : h.ru * 0.62;
      const zFront = y > 96 ? 3.6 : body.chestFront(y) - h.z + 0.15;
      pts.push([Math.sin(a) * rx, y, h.z + (f >= 0 ? f * zFront : f * 3.4)]);
    }
    mesh.tube(pts, thick ? 0.28 : 0.13, [[B.spine, 1]], 0xdab245, METAL, 6, true);
    if (look.chain === 'pendant') {
      mesh.ellipsoid(
        [0, low - 0.9, body.chestFront(low - 0.9) + 0.3],
        [0.7, 0.8, 0.2],
        [[B.spine, 1]],
        0xdab245,
        METAL,
        [10, 6],
      );
    }
  }
}

/** Zubehör aus dem Plan und Dienstkleidung. */
export function buildAccessories(mesh: SoftMesh, input: WearInput): void {
  const { look, plan, body, shape, spec } = input;
  const spine: Weights = [[B.spine, 1]];
  const strapColor = 0x1c1c20;
  const colorFor = (list: readonly number[]): number => list[plan.color % list.length];
  const BAG = [0x23252b, 0x3a3f4c, 0x6b2a2a, 0x2a4a6b, 0x4a5a3a, 0x8a6a2a, 0x5a5f68];
  switch (plan.accessory) {
    case 'backpack': {
      const color = colorFor(BAG);
      const back = body.torsoHalf(82);
      const z = back.z - back.rv - 2.4;
      mesh.roundBox([0, 82, z], [shape.torsoW * 0.62, 15, 4.6], spine, color, { rough: 0.75, glow: 0 });
      mesh.roundBox([0, 77.5, z - 2.2], [shape.torsoW * 0.45, 5.5, 1.4], spine, shadeHex(color, 0.85), {
        rough: 0.75,
        glow: 0,
      });
      for (const side of [1, -1] as const) {
        const x = side * shape.torsoW * 0.22;
        const pts: Vec3[] = [
          [x, 88, z + 1.5],
          [x, 95.2, body.torsoHalf(95).z - 1],
          [x * 1.05, 95.6, body.torsoHalf(95).z + 1.5],
          [x * 1.1, 90, body.chestFront(90) + 0.15],
          [x * 1.2, 80, body.chestFront(80) + 0.1],
        ];
        mesh.tube(pts, 0.55, spine, strapColor, { rough: 0.8, glow: 0 }, 6);
      }
      break;
    }
    case 'waistbag': {
      const color = colorFor(BAG);
      const z = body.chestFront(84);
      mesh.roundBox([plan.side * 3, 84, z + 1.3], [8, 3.8, 2.8], spine, color, { rough: 0.6, glow: 0 }, [
        [Math.cos(0.35), plan.side * Math.sin(0.35), 0],
        [-plan.side * Math.sin(0.35), Math.cos(0.35), 0],
        [0, 0, 1],
      ]);
      mesh.tube(
        [
          [-plan.side * 7, 95.5, body.chestFront(95) - 0.5],
          [0, 89, body.chestFront(89) + 0.2],
          [plan.side * 5, 83, body.chestFront(83) + 0.3],
          [plan.side * 9, 78, body.torsoHalf(78).z],
        ],
        0.3,
        spine,
        strapColor,
        { rough: 0.8, glow: 0 },
        5,
      );
      break;
    }
    case 'headphones': {
      const color = [0x1c1c20, 0xe6e4de, 0x8a2a34][plan.color % 3];
      const band: Vec3[] = [];
      for (let i = 0; i <= 12; i++) {
        const theta = -1.55 + (3.1 * i) / 12;
        const phi = 0.2 + 1.2 * Math.sin((i / 12) * Math.PI);
        const p = headPoint(spec, theta, phi, 0.9 + (look.hair === 'afro' ? 2.6 : 0), false);
        band.push(p);
      }
      mesh.tube(band, 0.32, HEAD, color, { rough: 0.4, glow: 0 }, 6);
      for (const side of [1, -1] as const) {
        const p = headPoint(spec, side * 1.5, 0.08, 1.1, false);
        mesh.ellipsoid(p, [0.9, 1.5, 1.5], HEAD, color, { rough: 0.4, glow: 0 }, [14, 8]);
      }
      break;
    }
    case 'scarf': {
      const color = colorFor([0x8a2a34, 0xc79a2a, 0x59606b, 0x1c1c20, 0xe0dcd0, 0x2a5a5c]);
      const loop: Vec3[] = [];
      const collar = body.torsoHalf(97.4);
      // Hohe Kragen (Daune, Trainingsjacke …) liegen unter dem Schal: Schlinge weiter.
      const high = look.top === 'puffer' ? 2.2 : look.top === 'bomber' || look.top === 'tracksuit' ? 1.2 : 0;
      const rx = Math.max(4.3, Math.min(5.6, collar.ru * 0.62 + 0.9)) + high * 0.7;
      const rz = Math.max(4.0, Math.min(5.2, collar.rv * 0.62 + 0.9)) + high * 0.7;
      for (let i = 0; i < 20; i++) {
        const a = (i / 20) * Math.PI * 2;
        loop.push([Math.sin(a) * rx, 97.5 - 0.6 * Math.cos(a), collar.z - 0.2 + Math.cos(a) * rz]);
      }
      mesh.tube(
        loop,
        (t) => 1.35 + 0.25 * Math.sin(t * Math.PI * 10),
        spine,
        color,
        { rough: 0.95, glow: 0 },
        10,
        true,
      );
      // Ende flach wie Stoff, nach unten etwas breiter, mit Fransen-Kante.
      const endRings: Ring[] = [];
      const front = body.chestFront(96) + high;
      for (let i = 0; i <= 6; i++) {
        const y = 96.4 - i * 2.0;
        const z = Math.max(body.chestFront(y) + high * 0.6, front - i * 0.25) + 0.75;
        endRings.push({
          c: [plan.side * (2.4 + i * 0.12), y, z],
          u: X,
          ru: 1.45 + i * 0.05,
          v: Z,
          rv: 0.38,
          weights: spine,
          color: i === 6 ? shadeHex(color, 0.8) : shadeHex(color, 0.92),
          surface: { rough: 0.95, glow: 0 },
          power: 3,
        });
      }
      mesh.loft(endRings, { segments: 12, capStart: true, capEnd: true });
      break;
    }
    case 'bag': {
      const side = plan.side;
      const bone = side > 0 ? B.elbowL : B.elbowR;
      const ax = armXOf(shape) * side;
      const film = colorFor([0xe6e6e0, 0x3a6fb0, 0xd8782a, 0xc8d0d4]);
      mesh.roundBox([ax + side * 0.6, 46.5, 0.4], [2.2, 9, 6.5], [[bone, 1]], film, { rough: 0.55, glow: 0 });
      mesh.tube(
        [
          [ax + side * 0.5, 51, -1.5],
          [ax + side * 0.2, 54.5, 0.2],
          [ax + side * 0.5, 51, 2.2],
        ],
        0.15,
        [[bone, 1]],
        film,
        { rough: 0.55, glow: 0 },
        4,
      );
      break;
    }
    default:
      break;
  }

  // Armbanduhr links.
  if (plan.watch) {
    const ax = armXOf(shape);
    const pts: Vec3[] = [];
    for (let i = 0; i < 14; i++) {
      const a = (i / 14) * Math.PI * 2;
      pts.push([ax + Math.cos(a) * 1.35, 60.4, Math.sin(a) * 1.15]);
    }
    const strap = look.top === 'suit' ? 0x3a2a1c : 0x18181c;
    mesh.tube(pts, 0.32, [[B.elbowL, 1]], strap, { rough: 0.6, glow: 0 }, 5, true);
    mesh.ellipsoid(
      [ax + 1.45, 60.4, 0],
      [0.3, 0.75, 0.75],
      [[B.elbowL, 1]],
      look.top === 'suit' ? 0xd8c070 : 0xb8bcc4,
      METAL,
      [10, 6],
    );
  }

  // Dienstkleidung: Gürtel mit Taschen, Funkgerät, Abzeichen, Schulterklappen. Ohne Waffen.
  if (look.hat === 'police' || look.hat === 'customs') {
    const beltY = 57.5;
    const h = body.torsoHalf(beltY);
    const belt: Vec3[] = [];
    for (let i = 0; i < 28; i++) {
      const a = (i / 28) * Math.PI * 2;
      belt.push([Math.sin(a) * (h.ru + 0.35), beltY, h.z + Math.cos(a) * (h.rv + 0.35)]);
    }
    mesh.tube(belt, 0.7, [[B.hips, 1]], 0x141416, { rough: 0.5, glow: 0 }, 6, true);
    mesh.roundBox([0, beltY, h.z + h.rv + 0.6], [2.2, 1.6, 0.5], [[B.hips, 1]], 0xb8b8c0, METAL);
    for (const x of [-6, 6])
      mesh.roundBox([x, beltY, h.z + h.rv * 0.75 + 0.8], [2.2, 2.4, 1.4], [[B.hips, 1]], 0x18181a, {
        rough: 0.5,
        glow: 0,
      });
    // Funkgerät an der linken Brust, Abzeichen rechts.
    const zr = body.chestFront(87);
    mesh.roundBox([3.8, 87, zr + 0.6], [1.6, 3.2, 1.1], spine, 0x141416, { rough: 0.5, glow: 0 });
    mesh.tube(
      [
        [3.8, 88.6, zr + 0.6],
        [3.6, 92, zr + 0.3],
        [2.6, 95.5, body.chestFront(95)],
      ],
      0.12,
      spine,
      0x141416,
      { rough: 0.5, glow: 0 },
      4,
    );
    mesh.ellipsoid(
      [-3.8, 88, zr + 0.15],
      [1.0, 1.2, 0.2],
      spine,
      look.hat === 'police' ? 0xd8c070 : 0xc8c8c0,
      METAL,
      [10, 6],
    );
    for (const side of [1, -1] as const) {
      mesh.roundBox([side * (armXOf(shape) - 1.2), 94.6, 0], [4.2, 0.5, 2.6], spine, shadeHex(input.top, 0.7), {
        rough: 0.8,
        glow: 0,
      });
    }
  }
}
