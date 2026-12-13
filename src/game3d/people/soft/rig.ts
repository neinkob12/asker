// Skelett der weichen Figur: die dreizehn Knochen der Figur aus dem Code (Gang und Gesten aus motion.ts gelten
// unverändert), dazu sieben im Gesicht: Kiefer, beide Augäpfel und vier Lider. Die Schultern sitzen schmaler als bei den
// Quadern, weil Kopf und Rumpf jetzt echte Maße haben (Schulterbreite etwa 46 cm statt 55 cm).

import { Bone, Skeleton } from 'three';
import { BONE_IDS } from '../parts';
import { LEG, PARENT, type Rig, type Shape } from '../rig';
import { FIGURE_DENSITY } from '../sheet';
import type { Vec3 } from './mesh';

export const FACE_BONES = ['jaw', 'eyeL', 'eyeR', 'lidUL', 'lidUR', 'lidLL', 'lidLR'] as const;
export type FaceBoneId = (typeof FACE_BONES)[number];
export const SOFT_BONES = [...BONE_IDS, ...FACE_BONES] as const;
export type SoftBoneId = (typeof SOFT_BONES)[number];

/** Nummer eines Knochens im Skelett (für die Gewichte der Punkte). */
export const B = Object.fromEntries(SOFT_BONES.map((id, i) => [id, i])) as Record<SoftBoneId, number>;

/** Wo die Arme hängen (Pixel von der Mitte): an der Schulter, knapp außerhalb des Rumpfes. */
export const armXOf = (shape: Shape): number => shape.torsoW / 2 + 1.1;
export const legXOf = (shape: Shape): number => shape.legW / 2 + 0.6;

/** Gelenke der Gesichtsknochen in Pixeln (Mesh-Raum), vom Kopf vorgegeben. */
export interface FacePivots {
  jaw: Vec3;
  eyeL: Vec3;
  eyeR: Vec3;
}

export function softPivots(shape: Shape, face: FacePivots): Record<SoftBoneId, Vec3> {
  const armX = armXOf(shape);
  const legX = legXOf(shape);
  const knee = LEG.hip - LEG.thigh;
  return {
    hips: [0, LEG.hip, 0],
    spine: [0, 66, 0],
    head: [0, 98, 0],
    armL: [armX, 93.5, 0],
    elbowL: [armX, 76, 0],
    armR: [-armX, 93.5, 0],
    elbowR: [-armX, 76, 0],
    legL: [legX, LEG.hip, 0],
    kneeL: [legX, knee, 0],
    footL: [legX, LEG.ankle, 0],
    legR: [-legX, LEG.hip, 0],
    kneeR: [-legX, knee, 0],
    footR: [-legX, LEG.ankle, 0],
    jaw: face.jaw,
    eyeL: face.eyeL,
    eyeR: face.eyeR,
    lidUL: face.eyeL,
    lidLL: face.eyeL,
    lidUR: face.eyeR,
    lidLR: face.eyeR,
  };
}

const FACE_PARENT: Record<FaceBoneId, SoftBoneId> = {
  jaw: 'head',
  eyeL: 'head',
  eyeR: 'head',
  lidUL: 'head',
  lidUR: 'head',
  lidLL: 'head',
  lidLR: 'head',
};

export interface SoftRig extends Rig {
  readonly face: Readonly<Record<FaceBoneId, Bone>>;
}

export function buildSoftRig(shape: Shape, facePivots: FacePivots): SoftRig {
  const scale = 1 / FIGURE_DENSITY;
  const pivot = softPivots(shape, facePivots);
  const all = {} as Record<SoftBoneId, Bone>;
  for (const id of SOFT_BONES) {
    const bone = new Bone();
    bone.name = id;
    all[id] = bone;
  }
  const parentOf = (id: SoftBoneId): SoftBoneId | null =>
    (PARENT as Record<string, SoftBoneId | null>)[id] ?? FACE_PARENT[id as FaceBoneId] ?? null;
  for (const id of SOFT_BONES) {
    const p = pivot[id];
    const parent = parentOf(id);
    if (parent) {
      const q = pivot[parent];
      all[id].position.set((p[0] - q[0]) * scale, (p[1] - q[1]) * scale, (p[2] - q[2]) * scale);
      all[parent].add(all[id]);
    } else {
      all[id].position.set(p[0] * scale, p[1] * scale, p[2] * scale);
    }
  }
  all.hips.updateMatrixWorld(true);
  const skeleton = new Skeleton(SOFT_BONES.map((id) => all[id]));
  const bones = Object.fromEntries(BONE_IDS.map((id) => [id, all[id]])) as Rig['bones'];
  const face = Object.fromEntries(FACE_BONES.map((id) => [id, all[id]])) as SoftRig['face'];
  return { bones, skeleton, root: all.hips, pivot, face };
}
