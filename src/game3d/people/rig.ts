// Skelett der Figur aus dem Code: Maße, Gelenke und die Knochen als Baum. Ohne Browser baubar, damit sich Bewegung und
// Fußkontakt im Test nachrechnen lassen. Dreizehn Knochen: Hüfte, Wirbelsäule, Kopf, je Seite Arm, Ellbogen, Bein, Knie, Fuß.

import { Bone, Skeleton } from 'three';
import type { Look, TopStyle } from '../../core';
import { BONE_IDS, type BoneId } from './parts';
import { FIGURE_DENSITY } from './sheet';

/** Körperbau: schmal, normal oder kräftig. */
export type Build = 'slim' | 'normal' | 'stocky';

export interface Shape {
  torsoW: number;
  torsoD: number;
  pelvisW: number;
  armW: number;
  legW: number;
  headW: number;
  scale: number;
  build: Build;
  /** Wie weit der Bauch vorsteht (Pixel, 0 = flach). */
  belly: number;
  /** Haltung: Oberkörper hängt nach vorn (Bogenmaß, 0 = aufrecht). Wächst mit dem Alter. */
  stoop: number;
}

/** Wie dick die Kleidung aufträgt (Pixel an Rumpf und Armen): Daunenjacken sind prall, Anzüge liegen an. */
const BULK: Partial<Record<TopStyle, number>> = {
  puffer: 1.2,
  raincoat: 1,
  hoodie: 1,
  bomber: 1,
  leather: 0.6,
  tracksuit: 0.6,
};

/** Maße, die der Körperbau gegenüber „normal“ verschiebt: Rumpf breit und tief, Becken, Arm, Bein. */
const BUILD: Record<Build, { torsoW: number; torsoD: number; pelvisW: number; armW: number; legW: number }> = {
  slim: { torsoW: -2, torsoD: -1, pelvisW: -1, armW: -1, legW: -1 },
  normal: { torsoW: 0, torsoD: 0, pelvisW: 0, armW: 0, legW: 0 },
  stocky: { torsoW: 3, torsoD: 2, pelvisW: 2, armW: 1, legW: 1 },
};

/** Körperbau aus Alter und Geschlecht: Junge eher schmal, Ältere eher kräftig. Fester Wurf aus `detail`. */
export function buildOf(look: Look, detail: () => number): Build {
  const roll = detail();
  const slim = look.feminine ? 0.35 : look.age < 25 ? 0.42 : look.age < 45 ? 0.28 : 0.15;
  const stocky = look.feminine ? 0.14 : look.age < 25 ? 0.12 : look.age < 45 ? 0.27 : 0.4;
  return roll < slim ? 'slim' : roll < slim + stocky ? 'stocky' : 'normal';
}

/** `want` erzwingt einen Körperbau (für Vergleiche im Labor); gewürfelt wird trotzdem, damit der Würfelfluss gleich bleibt. */
export function shapeOf(look: Look, rng: () => number, detail: () => number = rng, want?: Build): Shape {
  const feminine = look.feminine;
  const rolled = buildOf(look, detail);
  const build = want ?? rolled;
  const by = BUILD[build];
  const bulk = BULK[look.top] ?? 0;
  const roundTo = (value: number): number => Math.round(value);
  const stocky = build === 'stocky';
  // Bauch: bei kräftigen Männern ab Mitte dreißig, bei älteren auch ohne.
  const bellyRoll = detail();
  const belly =
    !feminine && look.age >= 34 ? (stocky ? 1.5 + bellyRoll * 2 : look.age >= 48 && bellyRoll < 0.45 ? 1.5 : 0) : 0;
  return {
    torsoW: roundTo((feminine ? 20 : 23) + by.torsoW + bulk),
    torsoD: roundTo((feminine ? 13 : 14) + by.torsoD + bulk * 0.6),
    pelvisW: roundTo((feminine ? 24 : 23) + by.pelvisW + bulk * 0.5),
    armW: Math.max(4, roundTo((feminine ? 5 : 6) + by.armW + bulk * 0.5)),
    legW: Math.max(8, roundTo((feminine ? 9 : 10) + by.legW)),
    headW: { narrow: 11, oval: 12, round: 13, square: 13 }[look.face],
    scale: (feminine ? 0.95 : 1) * (0.95 + rng() * 0.1),
    build,
    belly,
    // Ab Mitte vierzig hängt der Rücken, mit achtzig deutlich (höchstens etwa acht Grad).
    stoop: Math.min(0.14, Math.max(0, (look.age - 42) / 260)) + detail() * 0.012,
  };
}

/** Maße des Beins und des Fußes in Pixeln des Bogens (1/64 m), gemessen vom Gelenk. */
export const LEG = {
  /** Höhe der Hüfte über dem Boden in der Grundhaltung. */
  hip: 54,
  /** Hüfte bis Knie. */
  thigh: 26,
  /** Knie bis Knöchel. */
  shin: 23,
  /** Höhe des Knöchels über dem Boden, wenn der Fuß flach steht. */
  ankle: 5,
} as const;

/** Der Schuh um den Knöchel: Sohle unter ihm, Ferse hinter ihm, Spitze vor ihm. */
export const FOOT = { sole: 5, heel: 5, toe: 12 } as const;

/** Wie hoch der Knöchel über dem Boden steht, wenn der Fuß um `pitch` (Spitze nach unten positiv) auf dem Boden aufliegt. */
export function ankleHeight(pitch: number): number {
  const c = Math.cos(pitch);
  const s = Math.sin(pitch);
  return FOOT.sole * c + (pitch >= 0 ? FOOT.toe * s : -FOOT.heel * s);
}

export const PARENT: Record<BoneId, BoneId | null> = {
  hips: null,
  spine: 'hips',
  head: 'spine',
  armL: 'spine',
  elbowL: 'armL',
  armR: 'spine',
  elbowR: 'armR',
  legL: 'hips',
  kneeL: 'legL',
  footL: 'kneeL',
  legR: 'hips',
  kneeR: 'legR',
  footR: 'kneeR',
};

/** Gelenke in der Grundhaltung, in Pixeln (x links der Figur, y von den Füßen, z nach vorn). */
export function pivots(shape: Shape): Record<BoneId, readonly [number, number, number]> {
  const armX = shape.torsoW / 2 + shape.armW / 2 + 0.2;
  const legX = shape.legW / 2 + 0.6;
  const knee = LEG.hip - LEG.thigh;
  return {
    hips: [0, LEG.hip, 0],
    spine: [0, 66, 0],
    head: [0, 97, 0],
    armL: [armX, 94, 0],
    elbowL: [armX, 76, 0],
    armR: [-armX, 94, 0],
    elbowR: [-armX, 76, 0],
    legL: [legX, LEG.hip, 0],
    kneeL: [legX, knee, 0],
    footL: [legX, LEG.ankle, 0],
    legR: [-legX, LEG.hip, 0],
    kneeR: [-legX, knee, 0],
    footR: [-legX, LEG.ankle, 0],
  };
}

export interface Rig {
  readonly bones: Readonly<Record<BoneId, Bone>>;
  readonly skeleton: Skeleton;
  /** Wurzel des Baums (die Hüfte); hängt am Netz bzw. an einer Gruppe. */
  readonly root: Bone;
  /** Gelenke in Pixeln, wie beim Bau. */
  readonly pivot: Readonly<Record<BoneId, readonly [number, number, number]>>;
}

/** Knochen mit ihren Gelenken als Baum und das Skelett dazu (Grundhaltung = Bindehaltung). */
export function buildRig(shape: Shape): Rig {
  const scale = 1 / FIGURE_DENSITY;
  const pivot = pivots(shape);
  const bones = {} as Record<BoneId, Bone>;
  for (const id of BONE_IDS) {
    const bone = new Bone();
    bone.name = id;
    bones[id] = bone;
  }
  for (const id of BONE_IDS) {
    const p = pivot[id];
    const parent = PARENT[id];
    if (parent) {
      const q = pivot[parent];
      bones[id].position.set((p[0] - q[0]) * scale, (p[1] - q[1]) * scale, (p[2] - q[2]) * scale);
      bones[parent].add(bones[id]);
    } else {
      bones[id].position.set(p[0] * scale, p[1] * scale, p[2] * scale);
    }
  }
  bones.hips.updateMatrixWorld(true);
  const skeleton = new Skeleton(BONE_IDS.map((id) => bones[id]));
  return { bones, skeleton, root: bones.hips, pivot };
}
