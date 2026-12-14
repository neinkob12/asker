// Die Anschlüsse einer Figur für den Kampf: Haltung von außen (Fall, Liegen, Aufstehen) anlegen und auslesen. Die Rechnung
// selbst steht in ragdoll.ts (Gerüst aus Punkten) und rise.ts (Aufstehen); hier werden die Maße der Knochen gemessen und
// die Drehungen an die Bewegung (motion.ts) weitergegeben.

import type { Motion } from './motion';
import { BONE_IDS, type BoneId } from './parts';
import { type BodyDims, type BodyPose, fk, type Points, type Quat, standardDims, type V3 } from './ragdoll';
import type { Rig } from './rig';
import type { Condition, FightControl } from './types';

/** Maße der Knochen dieser Figur (Abstand zum Elternknochen, wie beim Bau gesetzt). */
export function dimsOf(rig: Rig): BodyDims {
  const dims = standardDims();
  for (const id of BONE_IDS) {
    const p = rig.bones[id].position;
    // Die Hüfte sitzt in der Ruhe auf dieser Höhe (die Bewegung ändert ihre Lage jedes Bild, die Maße bleiben).
    if (id === 'hips') dims.offset.hips = [0, rig.pivot.hips[1] / 64, 0];
    else dims.offset[id] = [p.x, p.y, p.z] as V3;
  }
  return dims;
}

export function createFightControl(
  rig: Rig,
  motion: Motion,
  onCondition: (condition: Partial<Condition>) => void,
  onFist: (amount: number) => void = () => {},
): FightControl {
  const dims = dimsOf(rig);
  const readPose = (): BodyPose => {
    const q = {} as Record<BoneId, Quat>;
    for (const id of BONE_IDS) {
      const b = rig.bones[id].quaternion;
      q[id] = [b.x, b.y, b.z, b.w];
    }
    const h = rig.bones.hips.position;
    return { hips: [h.x, h.y, h.z], q };
  };
  return {
    points: (): Points => fk(readPose(), dims),
    readPose,
    dims: () => dims,
    setPose: (pose, weight, upper) => motion.setOverride(pose, weight, upper),
    setImpact: (impact) => motion.setImpact(impact),
    setCrouch: (amount) => motion.setCrouch(amount),
    setCondition: onCondition,
    setFist: onFist,
    setDrive: (speed) => motion.setDrive(speed),
  };
}
