// Körper der weichen Figur mit Kleidung: runde Röhren für Rumpf, Hals, Arme, Beine, dazu Hände mit fünf Fingern und
// Schuhe. Die Kleidung ist Teil der Röhren (Farbe pro Punkt und etwas mehr Umfang): Ärmel enden, wo das Oberteil es
// sagt (Muskelshirt ohne, T-Shirt kurz, sonst lang mit Bündchen), Daunenjacken haben Steppnähte, Trainingsjacken Streifen.
// An den Gelenken gehen die Gewichte der Knochen weich ineinander über, damit Knie und Ellbogen sich biegen statt zu knicken.

import type { Look, TopStyle } from '../../../core';
import type { Shape } from '../rig';
import { FOOT } from '../rig';
import {
  CLOTH_SURFACE,
  mixHex,
  type Ring,
  SKIN_SURFACE,
  type SoftMesh,
  type Surface,
  shadeHex,
  type Vec3,
  type Weights,
  X,
  Y,
  Z,
} from './mesh';
import { armXOf, B, legXOf } from './rig';

export interface BodyColors {
  skin: number;
  top: number;
  pants: number;
  shoe: { upper: number; sole: number };
  /** Farbe des Shirts unter einer offenen Jacke. */
  under: number;
}

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (e0: number, e1: number, v: number): number => {
  const t = clamp((v - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
};
const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;

/** Vorn-Anteil eines Winkels in einer senkrechten Röhre (u = X, v = −Z): 1 = vorn, −1 = hinten. */
const frontness = (a: number): number => -Math.sin(a);
/** Senkrechte Röhre: u = X, v = −Z (u × v zeigt nach oben). */
const NZ: Vec3 = [0, 0, -1];

/** Weiche Überblendung zweier Knochen über einen Bereich (y von → bis). */
function blend(y: number, from: number, to: number, a: number, b: number): Weights {
  const t = smooth(from, to, y);
  if (t <= 0) return [[a, 1]];
  if (t >= 1) return [[b, 1]];
  return [
    [a, 1 - t],
    [b, t],
  ];
}

/** Schulter: oben hängt der Arm zur Hälfte am Rumpf, damit sich die Schulter beim Heben nicht abreißt. */
function shoulder(y: number, arm: number): Weights {
  const t = smooth(91.5, 95.6, y) * 0.5;
  return t <= 0
    ? [[arm, 1]]
    : [
        [arm, 1 - t],
        [B.spine, t],
      ];
}

/** Wie viel das Oberteil am Rumpf und an den Armen aufträgt (Pixel). */
const TOP_BULK: Record<TopStyle, { torso: number; arm: number }> = {
  tee: { torso: 0.3, arm: 0.3 },
  tank: { torso: 0.15, arm: 0 },
  hoodie: { torso: 0.75, arm: 0.5 },
  jacket: { torso: 0.7, arm: 0.45 },
  leather: { torso: 0.6, arm: 0.4 },
  bomber: { torso: 0.9, arm: 0.6 },
  puffer: { torso: 0.8, arm: 0.55 },
  suit: { torso: 0.5, arm: 0.35 },
  raincoat: { torso: 0.85, arm: 0.55 },
  tracksuit: { torso: 0.5, arm: 0.4 },
  openshirt: { torso: 0.35, arm: 0.3 },
};

/** Oberflächen der Stoffe: Leder und Öljacke glänzen, Daune schimmert, Baumwolle ist matt. */
export function topSurface(top: TopStyle): Surface {
  if (top === 'leather') return { rough: 0.38, glow: 0 };
  if (top === 'raincoat') return { rough: 0.3, glow: 0 };
  if (top === 'puffer') return { rough: 0.5, glow: 0 };
  if (top === 'tracksuit') return { rough: 0.6, glow: 0 };
  return CLOTH_SURFACE;
}

/** Wo das Oberteil unten endet (Saum, y in Pixeln). */
export function hemOf(top: TopStyle): number {
  if (top === 'raincoat') return 52;
  if (top === 'jacket' || top === 'leather' || top === 'suit') return 54.5;
  if (top === 'bomber' || top === 'puffer' || top === 'hoodie' || top === 'tracksuit') return 56.5;
  return 57.5;
}

/** Ärmel: wo er endet (y) und ob er ein Bündchen hat. Ohne Ärmel = 99 (bis zur Schulter nackt). */
function sleeveEnd(top: TopStyle): { end: number; cuff: boolean } {
  if (top === 'tank') return { end: 99, cuff: false };
  if (top === 'tee') return { end: 84, cuff: false };
  if (top === 'openshirt') return { end: 69, cuff: false };
  return { end: 59.6, cuff: top !== 'raincoat' && top !== 'suit' && top !== 'leather' };
}

export interface BodyBuild {
  /** Schulterhöhe und -breite, Hals usw. für Zubehör. */
  neckTop: number;
  chestFront: (y: number) => number;
  torsoHalf: (y: number) => { ru: number; rv: number; z: number };
}

/** Rumpf, Hals, Arme, Hände, Beine und Schuhe. */
export function buildBody(mesh: SoftMesh, look: Look, shape: Shape, colors: BodyColors): BodyBuild {
  const fem = look.feminine;
  const bulk = TOP_BULK[look.top];
  const topSurf = topSurface(look.top);
  const hem = hemOf(look.top);
  const hw = shape.torsoW / 2;
  const hd = shape.torsoD / 2;
  const pw = shape.pelvisW / 2;

  // ------------------------------------------------------------------------------------------------ Rumpf
  // Profil: Höhe → halbe Breite, halbe Tiefe, Versatz nach vorn (Pixel). Dazwischen weich.
  const waist = fem ? 0.72 : 0.8;
  const profile: Array<[number, number, number, number]> = [
    [49, pw * 0.48, hd * 0.62, -0.2],
    [51.5, pw * 0.8, hd * 0.85, -0.3],
    [55, pw * 0.96, hd * 1.02, -0.35],
    [59, pw * 0.94, hd * 0.98, -0.2],
    [63, lerp(pw * 0.9, hw * waist, 0.5), hd * 0.92, 0],
    [67.5, hw * waist, hd * 0.88, 0.05],
    [73, hw * (waist + 0.06), hd * 0.92, 0.1],
    [79, hw * 0.9, hd * 0.98, 0.1],
    [85, hw * 0.97, hd * 1.02, 0.15],
    [90, hw * 1.0, hd * 1.0, 0.05],
    [93.2, hw * 1.07, hd * 0.92, -0.1],
    [95.6, hw * 0.99, hd * 0.84, -0.25],
    [97.6, hw * 0.68, hd * 0.68, -0.35],
    [99.0, hw * 0.46, hd * 0.6, -0.35],
    [100, 3.7, 3.4, -0.3],
  ];
  const sample = (y: number): { ru: number; rv: number; z: number } => {
    for (let i = 1; i < profile.length; i++) {
      if (y <= profile[i][0]) {
        const [y0, a0, b0, z0] = profile[i - 1];
        const [y1, a1, b1, z1] = profile[i];
        // Kubisch weich zwischen den Stützstellen.
        const t = smooth(0, 1, (y - y0) / (y1 - y0));
        return { ru: lerp(a0, a1, t), rv: lerp(b0, b1, t), z: lerp(z0, z1, t) };
      }
    }
    const last = profile[profile.length - 1];
    return { ru: last[1], rv: last[2], z: last[3] };
  };
  const topColor = colors.top;
  const pants = colors.pants;
  const darkerTop = shadeHex(topColor, 0.8);
  /** Farbe des Rumpfes an Höhe y und Winkel a. */
  const torsoColor = (y: number, a: number): number => {
    const f = frontness(a);
    const side = Math.cos(a);
    if (y < hem - 0.01) {
      // Gürtel knapp unter dem Saum bei kurzen Oberteilen.
      if (hem > 56 && y > 56.3 && y < 57.4) return 0x2a2422;
      return pants;
    }
    if (y < hem + 1.1 && (look.top === 'hoodie' || look.top === 'bomber' || look.top === 'tracksuit')) return darkerTop;
    switch (look.top) {
      case 'tank':
        if (y > 89 && Math.abs(side) > 0.5) return colors.skin;
        if (y > 91 && f > 0.55) return colors.skin;
        return topColor;
      case 'openshirt': {
        const open = 0.98 - (y - 82) * 0.03;
        if (y > 82 && f > open) return colors.skin;
        return topColor;
      }
      case 'suit': {
        const v = 0.99 - (y - 72) * 0.024;
        if (y > 72 && f > v) return colors.under;
        return topColor;
      }
      case 'jacket':
      case 'raincoat':
      case 'leather':
        if (f > 0.985) return colors.under;
        if (f > 0.96) return shadeHex(topColor, 0.75);
        return topColor;
      case 'bomber':
      case 'tracksuit':
      case 'hoodie':
        if (f > 0.992 && look.top !== 'hoodie') return shadeHex(topColor, 0.6);
        return topColor;
      case 'puffer': {
        // Steppnähte quer.
        const seam = Math.abs(((y - hem) % 4.2) - 2.1) < 0.35;
        if (f > 0.992) return shadeHex(topColor, 0.6);
        return seam ? shadeHex(topColor, 0.72) : topColor;
      }
      default:
        return topColor;
    }
  };
  const torsoSurface = (y: number): Surface => (y < hem ? CLOTH_SURFACE : topSurf);
  const bust = fem ? 1.6 + (look.age < 40 ? 0.3 : 0) : 0;
  const torsoRings: Ring[] = [];
  const ys: number[] = [];
  for (let y = 49; y < 100; y += y < 56 || y > 92 ? 0.9 : 1.6) ys.push(y);
  ys.push(100);
  for (const y of ys) {
    const s = sample(y);
    const cloth = y >= hem ? bulk.torso : 0.25;
    // Daune: Die Kammern wölben sich zwischen den Nähten, an der Naht liegt der Stoff eng an.
    const puffer = look.top === 'puffer' && y >= hem ? 0.5 * Math.cos(((y - hem) / 4.2) * Math.PI * 2) : 0;
    const chest = bust * Math.exp(-(((y - 84) / 4) ** 2));
    const belly = shape.belly * Math.exp(-(((y - 71) / 6) ** 2));
    const glutes = 1.1 * Math.exp(-(((y - 53) / 3.5) ** 2));
    const ring: Ring = {
      c: [0, y, s.z],
      u: X,
      ru: s.ru + (y < 98.5 ? cloth : cloth * 0.5) + puffer,
      v: NZ,
      rv: s.rv + (y < 98.5 ? cloth : cloth * 0.5) + puffer,
      power: y > 60 && y < 96 ? 2.35 : 2.1,
      weights: blend(y, 59, 69, B.hips, B.spine),
      color: (a) => torsoColor(y, a),
      surface: torsoSurface(y),
      bulge: (a) => {
        const f = frontness(a);
        const side = Math.cos(a);
        let out = 0;
        if (chest > 0) out += chest * Math.max(0, f) ** 2 * Math.exp(-(((Math.abs(side) - 0.45) / 0.35) ** 2)) * 1.2;
        if (belly > 0) out += belly * Math.max(0, f) ** 1.5;
        out += glutes * Math.max(0, -f) ** 2;
        return out;
      },
    };
    torsoRings.push(ring);
  }
  mesh.loft(torsoRings, { segments: 32, capStart: true });

  // Hals.
  const neckR = fem ? 2.85 : 3.3;
  const neckRings: Ring[] = [];
  for (const y of [96, 98, 100, 102, 104]) {
    neckRings.push({
      c: [0, y, y > 100 ? -0.35 : -0.25],
      u: X,
      ru: neckR + (y < 98 ? 0.5 : 0),
      v: NZ,
      rv: neckR * 0.95 + (y < 98 ? 0.4 : 0),
      weights: blend(y, 98.5, 103, B.spine, B.head),
      color: colors.skin,
      surface: SKIN_SURFACE,
    });
  }
  mesh.loft(neckRings, { segments: 16 });

  // ------------------------------------------------------------------------------------------------ Arme
  const sleeve = sleeveEnd(look.top);
  for (const side of [1, -1] as const) buildArm(mesh, look, shape, colors, side, sleeve, bulk.arm, topSurf);

  // ------------------------------------------------------------------------------------------------ Beine
  const baggy = look.top === 'tracksuit' ? 0.7 : fem ? 0.1 : 0.4;
  for (const side of [1, -1] as const) {
    buildLeg(mesh, look, shape, colors, side, baggy);
    buildShoe(mesh, look, shape, colors, side);
  }

  return {
    neckTop: 104,
    chestFront: (y) => {
      const s = sample(y);
      return s.z + s.rv + (y >= hem ? bulk.torso : 0.25) + bust * Math.exp(-(((y - 84) / 4) ** 2)) * 0.9;
    },
    torsoHalf: (y) => {
      const s = sample(y);
      const cloth = y >= hem ? bulk.torso : 0.25;
      return { ru: s.ru + cloth, rv: s.rv + cloth, z: s.z };
    },
  };
}

function buildArm(
  mesh: SoftMesh,
  look: Look,
  shape: Shape,
  colors: BodyColors,
  side: 1 | -1,
  sleeve: { end: number; cuff: boolean },
  clothBulk: number,
  topSurf: Surface,
): void {
  const fem = look.feminine;
  const ax = armXOf(shape) * side;
  const arm = side > 0 ? B.armL : B.armR;
  const elbow = side > 0 ? B.elbowL : B.elbowR;
  const k = (fem ? 0.86 : 1) * (shape.build === 'stocky' ? 1.08 : shape.build === 'slim' ? 0.9 : 1) * 0.95;
  // Höhe → Halbmesser zur Seite, nach vorn, Versatz nach vorn.
  const profile: Array<[number, number, number, number]> = [
    [95.6, 0.6, 0.6, 0],
    [95.2, 1.5, 1.45, 0],
    [94.3, 2.35, 2.25, 0],
    [92.8, 2.9, 2.7, 0.05],
    [90.5, 2.8, 2.7, 0.1],
    [86.5, 2.6, 2.7, 0.15],
    [82, 2.35, 2.4, 0.1],
    [77.5, 2.05, 2.1, -0.05],
    [75, 2.15, 2.05, 0],
    [71, 2.3, 2.1, 0.1],
    [66, 2.05, 1.85, 0.1],
    [61.5, 1.6, 1.35, 0.1],
    [59, 1.4, 1.12, 0.1],
  ];
  const sleeveColor = colors.top;
  const isSleeve = (y: number): boolean => y > sleeve.end;
  const rings: Ring[] = [];
  const ys: number[] = [];
  for (let i = 0; i + 1 < profile.length; i++) {
    const [y0] = profile[i];
    const [y1] = profile[i + 1];
    const steps = Math.max(1, Math.round((y0 - y1) / 1.6));
    for (let s = 0; s < steps; s++) ys.push(y0 + ((y1 - y0) * s) / steps);
  }
  ys.push(59);
  // Ärmelsaum: zwei Ringe fast an derselben Stelle, damit Stoff und Haut eine klare Kante haben.
  if (sleeve.end < 98 && sleeve.end > 59) {
    ys.push(sleeve.end + 0.05, sleeve.end - 0.05);
    ys.sort((a, b) => b - a);
  }
  const at = (y: number): [number, number, number] => {
    for (let i = 1; i < profile.length; i++) {
      if (y >= profile[i][0]) {
        const [y0, a0, b0, z0] = profile[i - 1];
        const [y1, a1, b1, z1] = profile[i];
        const t = (y - y0) / (y1 - y0);
        return [lerp(a0, a1, t), lerp(b0, b1, t), lerp(z0, z1, t)];
      }
    }
    const last = profile[profile.length - 1];
    return [last[1], last[2], last[3]];
  };
  const stripe = look.top === 'tracksuit';
  for (const y of ys) {
    const [ru, rv, z] = at(y);
    const cloth = isSleeve(y) ? clothBulk + (sleeve.cuff && y < 61.2 ? 0.25 : 0) : 0;
    const puff = look.top === 'puffer' && isSleeve(y) ? 0.35 * Math.cos(((y - 60) / 3.6) * Math.PI * 2) : 0;
    const top = y > 94.6 ? 0.3 : 1;
    rings.push({
      c: [ax, y, z],
      u: X,
      ru: ru * k + cloth * top + puff,
      v: Z,
      rv: rv * k + cloth * top + puff,
      weights: y > 93 ? shoulder(y, arm) : blend(y, 79.5, 73, arm, elbow),
      color: (a) => {
        if (!isSleeve(y)) return colors.skin;
        if (sleeve.cuff && y < 61.2) return shadeHex(sleeveColor, 0.8);
        if (stripe && y < 95 && Math.cos(a) * side > 0.93) return 0xe8e6e0;
        if (look.top === 'puffer' && Math.abs(((y - 60) % 3.6) - 1.8) < 0.3) return shadeHex(sleeveColor, 0.72);
        return sleeveColor;
      },
      surface: isSleeve(y) ? topSurf : SKIN_SURFACE,
    });
  }
  mesh.loft(rings, { segments: 16, capStart: true, capEnd: true });
  buildHand(mesh, colors.skin, ax, side, elbow, fem);
}

/** Hand: Handfläche zum Bein, vier Finger leicht gekrümmt, Daumen vorn. */
function buildHand(mesh: SoftMesh, skin: number, ax: number, side: 1 | -1, bone: number, fem: boolean): void {
  const s = fem ? 0.88 : 1;
  const x0 = ax - side * 0.1;
  const w: Weights = [[bone, 1]];
  // Handfläche: Breite entlang Z (vorn–hinten), Dicke entlang X.
  const palm: Ring[] = [
    [59.6, 0.95, 1.25],
    [58.4, 1.0, 1.65],
    [56.8, 0.92, 2.05],
    [55.2, 0.85, 2.2],
    [54, 0.78, 2.1],
    [53.4, 0.55, 1.7],
  ].map(([y, ru, rv]) => ({
    c: [x0, y, 0.2] as Vec3,
    u: X,
    ru: ru * s,
    v: Z,
    rv: rv * s,
    weights: w,
    color: skin,
    surface: SKIN_SURFACE,
    power: 2.4,
  }));
  mesh.loft(palm, { segments: 12, capStart: true, capEnd: true });
  // Finger: Zeigefinger vorn (+Z), kleiner Finger hinten. Gekrümmt zur Handfläche (−side · X) hin. Dazu das Morph-Ziel
  // „Faust“: Jeder Ring hat eine zweite Lage, in der der Finger zuerst quer über die Handfläche, dann an ihr zurück und
  // mit der Kuppe in die Hand läuft (Abstand zur Handfläche `d`, Höhe `y`, je Ring der Länge nach).
  const fingers: Array<[number, number, number]> = [
    [1.45, 4.1, 0.5],
    [0.5, 4.6, 0.52],
    [-0.45, 4.3, 0.5],
    [-1.35, 3.4, 0.43],
  ];
  const FIST_D = [0, 0.95, 1.95, 2.55, 2.45, 1.75, 1.05];
  const FIST_Y = [54.2, 53.5, 53.7, 55.0, 56.6, 57.5, 57.5];
  for (const [fz, len, r] of fingers) {
    const rings: Ring[] = [];
    const steps = 6;
    const k = len / 4.4;
    for (let i = 0; i <= steps; i++) {
      const t = i / steps;
      const curl = 0.9 * t * t;
      const y = 54.2 - len * s * (t - 0.12 * t * t);
      const rr = r * s * (1 - 0.18 * t) * (i === steps ? 0.55 : 1);
      // Kürzere Finger rollen sich weniger weit ein.
      const fy = 54.2 + (FIST_Y[i] - 54.2) * k * s;
      const fd = FIST_D[i] * (0.85 + 0.15 * k) * s;
      rings.push({
        c: [x0 - side * curl * s, y, 0.2 + fz * s],
        u: X,
        ru: rr,
        v: Z,
        rv: rr * 1.05,
        weights: w,
        color: i === steps ? mixHex(skin, 0xe8c8c0, 0.25) : skin,
        surface: SKIN_SURFACE,
        fist: { c: [x0 - side * fd, fy, 0.2 + fz * s] },
      });
    }
    mesh.loft(rings, { segments: 8, capEnd: true });
  }
  // Daumen: vorn innen an der Handfläche, nach vorn unten; in der Faust liegt er quer über den Fingern.
  const THUMB_D = [0.35, 1.45, 2.6, 3.2, 3.3, 3.2];
  const THUMB_Y = [57.0, 58.0, 57.7, 56.6, 55.6, 55.0];
  const THUMB_Z = [1.65, 2.15, 2.1, 1.7, 1.0, 0.3];
  const thumb: Ring[] = [];
  for (let i = 0; i <= 5; i++) {
    const t = i / 5;
    const rr = 0.62 * s * (1 - 0.2 * t) * (i === 5 ? 0.6 : 1);
    thumb.push({
      c: [x0 - side * (0.35 + 0.4 * t) * s, 57 - 3.0 * t * s, 0.2 + (1.65 + 0.9 * t) * s],
      u: X,
      ru: rr,
      v: Z,
      rv: rr,
      weights: w,
      color: skin,
      surface: SKIN_SURFACE,
      fist: { c: [x0 - side * THUMB_D[i] * s, 57 + (THUMB_Y[i] - 57) * s, 0.2 + THUMB_Z[i] * s] },
    });
  }
  mesh.loft(thumb, { segments: 8, capEnd: true });
}

function buildLeg(mesh: SoftMesh, look: Look, shape: Shape, colors: BodyColors, side: 1 | -1, baggy: number): void {
  const lx = legXOf(shape) * side;
  const leg = side > 0 ? B.legL : B.legR;
  const knee = side > 0 ? B.kneeL : B.kneeR;
  const foot = side > 0 ? B.footL : B.footR;
  const k = shape.build === 'stocky' ? 1.08 : shape.build === 'slim' ? 0.92 : 1;
  const fem = look.feminine;
  // Höhe → Halbmesser zur Seite, nach vorn, Versatz nach vorn.
  const profile: Array<[number, number, number, number]> = [
    [59, fem ? 5.1 : 4.9, 5.3, -0.2],
    [53, fem ? 5.0 : 4.8, 5.1, 0],
    [45, 4.4, 4.6, 0.2],
    [37, 3.7, 3.85, 0.25],
    [30.5, 3.15, 3.3, 0.2],
    [27.5, 3.05, 3.2, 0.25],
    [23, 3.2, 3.6, -0.3],
    [17, 2.75, 3.0, -0.15],
    [11, 2.1, 2.25, 0],
    [7.5, 1.8, 1.9, 0],
    [6, 1.75, 1.85, 0],
  ];
  const stripe = look.top === 'tracksuit';
  const rings: Ring[] = [];
  for (let i = 0; i + 1 < profile.length; i++) {
    const [y0, a0, b0, z0] = profile[i];
    const [y1, a1, b1, z1] = profile[i + 1];
    const steps = Math.max(1, Math.round((y0 - y1) / 2));
    for (let s = 0; s < steps; s++) {
      const t = s / steps;
      const y = lerp(y0, y1, t);
      // Hosenbein: weiter als das Bein, unten fällt es auf den Schuh.
      const flare = baggy * (0.6 + 0.4 * smooth(30, 8, y)) + 0.25;
      rings.push({
        c: [lx, y, lerp(z0, z1, t)],
        u: X,
        ru: lerp(a0, a1, t) * k + flare,
        v: Z,
        rv: lerp(b0, b1, t) * k + flare,
        weights:
          y > 56 ? blend(y, 61, 55, B.hips, leg) : y > 20 ? blend(y, 31, 25, leg, knee) : blend(y, 8, 5, knee, foot),
        color: (a) => {
          const outer = Math.cos(a) * side;
          if (stripe && outer > 0.93) return 0xe8e6e0;
          // Innennaht etwas dunkler.
          return outer < -0.96 ? shadeHex(colors.pants, 0.82) : colors.pants;
        },
        surface: CLOTH_SURFACE,
      });
    }
  }
  // Saum auf dem Schuh.
  rings.push({
    c: [lx, 5.4, 0.15],
    u: X,
    ru: 2.45 + baggy * 0.6,
    v: Z,
    rv: 2.6 + baggy * 0.6,
    weights: [
      [knee, 0.6],
      [foot, 0.4],
    ],
    color: shadeHex(colors.pants, 0.85),
    surface: CLOTH_SURFACE,
  });
  mesh.loft(rings, { segments: 16, capEnd: true });
}

function buildShoe(mesh: SoftMesh, look: Look, shape: Shape, colors: BodyColors, side: 1 | -1): void {
  const lx = legXOf(shape) * side;
  const bone = side > 0 ? B.footL : B.footR;
  const fem = look.feminine;
  const s = fem ? 0.9 : 1;
  const { upper, sole } = colors.shoe;
  const sneaker = upper > 0xc0c0c0;
  // Entlang Z von der Ferse zur Spitze: z → halbe Breite, Oberkante.
  const profile: Array<[number, number, number]> = [
    [-FOOT.heel - 0.3, 0.8, 4.2],
    [-FOOT.heel + 0.2, 1.7, 5.6],
    [-2.5, 2.05, 6.4],
    [0.5, 2.0, 6.3],
    [3, 2.15, 4.6],
    [6, 2.3, 3.6],
    [8.6, 2.25, 3.1],
    [10.6, 1.9, 2.7],
    [11.6, 1.3, 2.3],
    [FOOT.toe + 0.2, 0.5, 1.6],
  ];
  const rings: Ring[] = profile.map(([z, half, top]) => ({
    c: [lx, top / 2, z * s] as Vec3,
    u: X,
    ru: half * s,
    v: Y,
    rv: top / 2,
    power: 3,
    weights: [[bone, 1]],
    color: (a: number) => {
      const up = Math.sin(a);
      if (up < -0.6) return sole;
      if (sneaker && up < -0.2) return mixHex(sole, upper, 0.4);
      // Schnürung oben auf dem Rist.
      if (up > 0.85 && z > 1 && z < 7.5) return sneaker ? 0xd8d8d8 : shadeHex(upper, 0.7);
      return upper;
    },
    surface: { rough: sneaker ? 0.7 : 0.4, glow: 0 },
  }));
  mesh.loft(rings, { segments: 16, capStart: true, capEnd: true });
}
