import { Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { lookFor } from '../../core';
import { buildFigureData } from './figure';
import { createMotion, gesturePose } from './motion';
import { BONE_IDS, type BoneId } from './parts';
import { buildRig, FOOT, type Rig } from './rig';
import { FIGURE_DENSITY } from './sheet';
import { GESTURES } from './types';

const DT = 1 / 60;

function setup(key: string) {
  const look = lookFor(key, key);
  const data = buildFigureData(look, key);
  const rig = buildRig(data.shape);
  const motion = createMotion(rig, data.rng);
  return { ...data, rig, motion };
}

/** Ein Punkt des Netzes (Pixel des Bogens, Ruhehaltung) an seinem Knochen, nach der Bewegung, in Pixeln. */
function skinned(rig: Rig, bone: BoneId, rest: readonly [number, number, number]): Vector3 {
  const index = BONE_IDS.indexOf(bone);
  const point = new Vector3(rest[0], rest[1], rest[2]).multiplyScalar(1 / FIGURE_DENSITY);
  return point
    .applyMatrix4(rig.skeleton.boneInverses[index])
    .applyMatrix4(rig.bones[bone].matrixWorld)
    .multiplyScalar(FIGURE_DENSITY);
}

/** Tiefster Punkt der Schuhsohle in Pixeln über dem Boden. */
function soleY(rig: Rig, parts: ReturnType<typeof setup>['parts'], bone: 'footL' | 'footR'): number {
  rig.root.updateMatrixWorld(true);
  const shoe = parts.boxes.find((box) => box.bone === bone);
  if (!shoe) throw new Error('Schuh fehlt');
  let low = Number.POSITIVE_INFINITY;
  for (const sx of [-1, 1]) {
    for (const sz of [-1, 1]) {
      const rest = [
        shoe.at[0] + (sx * shoe.size[0]) / 2,
        shoe.at[1] - shoe.size[1] / 2,
        shoe.at[2] + (sz * shoe.size[2]) / 2,
      ] as const;
      low = Math.min(low, skinned(rig, bone, rest).y);
    }
  }
  return low;
}

function run(figure: ReturnType<typeof setup>, seconds: number, speed: number, each?: () => void): void {
  for (let i = 0; i < seconds / DT; i++) {
    figure.motion.update(DT, speed);
    each?.();
  }
}

describe('Bewegung der Figur aus dem Code', () => {
  it('hat dreizehn Knochen, und der Schuh hängt am Fußknochen', () => {
    const { parts, rig } = setup('knochen');
    expect(BONE_IDS).toHaveLength(13);
    expect(rig.skeleton.bones).toHaveLength(13);
    // Der Schuh ist der erste Quader am Fußknochen; Knöchelrand und Kappe hängen mit am selben Knochen.
    for (const bone of ['footL', 'footR'] as const) {
      const onFoot = parts.boxes.filter((box) => box.bone === bone);
      expect(onFoot.length).toBeGreaterThanOrEqual(1);
      expect(onFoot[0].size[1]).toBe(FOOT.sole + 1);
    }
  });

  it('steht mit beiden Füßen auf dem Boden, auch beim Verlagern des Gewichts', () => {
    const figure = setup('stand');
    let worst = 0;
    run(figure, 20, 0, () => {
      for (const bone of ['footL', 'footR'] as const) {
        worst = Math.max(worst, Math.abs(soleY(figure.rig, figure.parts, bone)));
      }
    });
    expect(worst).toBeLessThan(0.3);
  });

  it('geht, ohne durch den Boden zu fahren; ein Fuß steht immer fest', () => {
    for (const speed of [0.6, 1.3, 2.2]) {
      const figure = setup(`gehen:${speed}`);
      run(figure, 2, speed);
      let lowest = Number.POSITIVE_INFINITY;
      let airborne = 0;
      let frames = 0;
      let touchingL = 0;
      run(figure, 4, speed, () => {
        const l = soleY(figure.rig, figure.parts, 'footL');
        const r = soleY(figure.rig, figure.parts, 'footR');
        lowest = Math.min(lowest, l, r);
        if (Math.min(l, r) > 0.4) airborne++;
        if (l < 0.4) touchingL++;
        frames++;
      });
      // Keine Sohle unter dem Boden (weniger als ein Viertelpixel), und kaum ein Bild ganz in der Luft.
      expect(lowest).toBeGreaterThan(-0.3);
      expect(airborne / frames).toBeLessThan(0.03);
      // Ein Fuß ist etwa 60 Prozent der Zeit am Boden, nicht dauernd und nicht nie.
      expect(touchingL / frames).toBeGreaterThan(0.5);
      expect(touchingL / frames).toBeLessThan(0.85);
    }
  });

  it('bewegt jeden Knochen stetig: kein Sprung von einem Bild zum nächsten', () => {
    const figure = setup('stetig');
    const last = new Map<BoneId, [number, number, number]>();
    let biggest = 0;
    const sample = (): void => {
      for (const id of BONE_IDS) {
        const r = figure.rig.bones[id].rotation;
        const before = last.get(id);
        if (before)
          biggest = Math.max(biggest, Math.abs(r.x - before[0]), Math.abs(r.y - before[1]), Math.abs(r.z - before[2]));
        last.set(id, [r.x, r.y, r.z]);
      }
    };
    // Anfahren, gehen, abbremsen, stehen, wieder anfahren.
    run(figure, 1, 0, sample);
    run(figure, 4, 1.4, sample);
    run(figure, 2, 0, sample);
    run(figure, 2, 2.4, sample);
    // Bei flottem Gehen (2,4 m/s) beugt sich das Knie am schnellsten: etwa 0,22 Bogenmaß pro Bild bei 60 Bildern.
    expect(biggest).toBeLessThan(0.28);
  });

  it('rechnet nie mit ungültigen Zahlen, auch bei Sprüngen im Tempo und langen Bildzeiten', () => {
    const figure = setup('zahlen');
    const speeds = [0, 5.6, 0.05, 1.3, 0, 8, 0.3];
    for (const speed of speeds) figure.motion.update(0.1, speed);
    figure.motion.update(5, 1.3);
    for (const id of BONE_IDS) {
      const { rotation, position } = figure.rig.bones[id];
      for (const value of [rotation.x, rotation.y, rotation.z, position.x, position.y, position.z]) {
        expect(Number.isFinite(value)).toBe(true);
      }
    }
  });

  it('ist deterministisch: derselbe Schlüssel bewegt sich gleich', () => {
    const a = setup('gleich');
    const b = setup('gleich');
    run(a, 3, 1.2);
    run(b, 3, 1.2);
    for (const id of BONE_IDS) {
      expect(a.rig.bones[id].rotation.x).toBeCloseTo(b.rig.bones[id].rotation.x, 10);
    }
    const c = setup('anders');
    run(c, 3, 1.2);
    expect(c.rig.bones.legL.rotation.x).not.toBeCloseTo(a.rig.bones.legL.rotation.x, 3);
  });

  it('zeigt Gesten: Winken hebt die Hand über die Schulter und sie kommt wieder herunter', () => {
    const figure = setup('winken');
    // Die Handfläche der rechten Hand: das Spiegelbild der linken (gleiche Höhe und Größe, am rechten Ellbogen).
    const palm = figure.body.hand;
    const hand = figure.parts.boxes.find(
      (box) => box.bone === 'elbowR' && box.at[1] === palm.at[1] && box.size[1] === palm.size[1],
    );
    if (!hand) throw new Error('Hand fehlt');
    const handY = (): number => {
      figure.rig.root.updateMatrixWorld(true);
      return skinned(figure.rig, 'elbowR', hand.at).y;
    };
    run(figure, 1, 0);
    const rest = handY();
    figure.motion.gesture('wave', 2);
    run(figure, 1, 0);
    expect(handY()).toBeGreaterThan(100);
    expect(figure.motion.shown.kind).toBe('wave');
    run(figure, 3, 0);
    expect(figure.motion.shown.kind).toBeNull();
    expect(handY()).toBeCloseTo(rest, 0);
  });

  it('wechselt von einer Geste zur nächsten, ohne zu springen', () => {
    const figure = setup('wechsel');
    figure.motion.gesture('wave', 5);
    run(figure, 1, 0);
    figure.motion.gesture('phone', 5);
    // Die alte Geste wird erst ausgeblendet, dann beginnt die neue.
    expect(figure.motion.shown.kind).toBe('wave');
    run(figure, 2, 0);
    expect(figure.motion.shown.kind).toBe('phone');
  });

  it('kennt zu jeder Geste eine Haltung', () => {
    for (const kind of GESTURES) {
      const pose = gesturePose(kind, 0.7);
      expect(Object.keys(pose).length).toBeGreaterThan(0);
      for (const euler of Object.values(pose)) {
        for (const value of euler ?? []) expect(Number.isFinite(value)).toBe(true);
      }
    }
  });
});
