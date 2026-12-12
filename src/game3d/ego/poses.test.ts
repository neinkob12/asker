import { Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { handFrame, solveArm } from './arm';
import { ARM, HAND_STATES, HANDS_CAMERA, type HandPose, HIDDEN, HIDDEN_BELOW, POSES, PUNCH, SHOULDERS } from './poses';

const v = (a: readonly [number, number, number]) => new Vector3(...a);
const SIDES = ['left', 'right'] as const;

/** Alle gezeigten Haltungen: Zustand, Seite, Haltung. */
const shown = HAND_STATES.flatMap((state) =>
  SIDES.flatMap((side) => {
    const pose = POSES[state][side];
    return pose ? [{ state, side, pose }] : [];
  }),
);

/** Bildschirmort (−1 bis 1) eines Punktes im Raum der Hände-Kamera. */
function ndc(point: Vector3, aspect: number): { x: number; y: number } {
  const halfHeight = -point.z * Math.tan((HANDS_CAMERA.fov / 2) * (Math.PI / 180));
  return { x: point.x / (halfHeight * aspect), y: point.y / halfHeight };
}

describe('Haltungen der Hände in Ego-Sicht', () => {
  it('hat Haltungen für alle Zustände außer „keine“', () => {
    expect(shown.length).toBeGreaterThanOrEqual(5);
    for (const state of HAND_STATES) {
      const pose = POSES[state];
      if (state === 'none') expect(pose.left ?? pose.right).toBeNull();
      else expect(pose.left ?? pose.right).not.toBeNull();
    }
  });

  it('besteht nur aus endlichen Werten, Richtungen sind nicht null', () => {
    const all: HandPose[] = [...shown.map((entry) => entry.pose), HIDDEN.left, HIDDEN.right];
    for (const pose of all) {
      for (const vec of [pose.wrist, pose.aim, pose.palm, pose.pole]) {
        for (const value of vec) expect(Number.isFinite(value)).toBe(true);
      }
      expect(v(pose.aim).length()).toBeGreaterThan(0.1);
      expect(v(pose.palm).length()).toBeGreaterThan(0.1);
      expect(pose.curl).toBeGreaterThanOrEqual(0);
      expect(pose.curl).toBeLessThanOrEqual(1);
    }
  });

  it('liegt in Reichweite des Arms, mit etwas Luft zum Strecken', () => {
    for (const { side, pose } of shown) {
      const distance = v(pose.wrist).distanceTo(v(SHOULDERS[side]));
      expect(distance).toBeLessThan(ARM.upper + ARM.lower - 0.08);
      expect(distance).toBeGreaterThan(Math.abs(ARM.upper - ARM.lower) + 0.1);
    }
  });

  it('streckt den Arm beim Schlag fast ganz, ohne dass das Handgelenk wegspringt', () => {
    const fist = POSES.fists.right;
    expect(fist).not.toBeNull();
    if (!fist) return;
    const target = v(fist.wrist).add(new Vector3(-0.04, 0.03, -PUNCH.reach));
    const solved = solveArm(v(SHOULDERS.right), target, v(fist.pole), ARM.upper, ARM.lower);
    // Das Ziel ist höchstens eine Handbreit zu weit: Der Arm streckt sich und folgt der Linie dorthin.
    expect(target.distanceTo(v(SHOULDERS.right))).toBeLessThan(ARM.upper + ARM.lower + 0.1);
    expect(solved.wrist.z).toBeLessThan(fist.wrist[2] - 0.1);
    expect(solved.stretch).toBeGreaterThan(0.9);
  });

  it('zeigt die Hände im Bild: Handfläche und Fingerspitzen liegen vor der Kamera und im Ausschnitt', () => {
    for (const aspect of [16 / 9, 4 / 3]) {
      for (const { state, side, pose } of shown) {
        const wrist = v(pose.wrist);
        const aim = v(pose.aim).normalize();
        const palmCenter = wrist.clone().addScaledVector(aim, 0.05);
        const fingertips = wrist.clone().addScaledVector(aim, state === 'phone' ? 0.1 : 0.15);
        for (const point of [palmCenter, fingertips]) {
          expect(point.z, `${state}/${side}`).toBeLessThan(-0.15);
          const screen = ndc(point, aspect);
          expect(Math.abs(screen.x), `${state}/${side} x bei ${aspect.toFixed(2)}`).toBeLessThan(0.9);
          expect(screen.y, `${state}/${side} y`).toBeGreaterThan(-1);
          expect(screen.y, `${state}/${side} y`).toBeLessThan(0.5);
        }
      }
    }
  });

  it('hält die linke Hand links und die rechte rechts', () => {
    for (const { side, pose } of shown) {
      if (side === 'left') expect(pose.wrist[0]).toBeLessThan(0);
      else expect(pose.wrist[0]).toBeGreaterThan(0);
    }
  });

  it('lässt versteckte Hände unter dem Bildrand warten', () => {
    for (const side of SIDES) {
      expect(HIDDEN[side].wrist[1]).toBeLessThan(HIDDEN_BELOW);
      // Auch ganz unten noch in Reichweite, sonst würde die Hand beim Einblenden springen.
      const distance = v(HIDDEN[side].wrist).distanceTo(v(SHOULDERS[side]));
      expect(distance).toBeLessThan(ARM.upper + ARM.lower);
    }
  });
});

describe('Rahmen der Hand', () => {
  it('ist rechtshändig und senkrecht', () => {
    const frame = handFrame(v([0.05, 0.94, -0.34]).normalize(), v([-0.2, 0.33, 0.92]).normalize());
    for (const axis of [frame.across, frame.dorsal, frame.back]) expect(axis.length()).toBeCloseTo(1, 6);
    expect(frame.across.dot(frame.dorsal)).toBeCloseTo(0, 6);
    expect(frame.dorsal.dot(frame.back)).toBeCloseTo(0, 6);
    expect(frame.across.dot(frame.back)).toBeCloseTo(0, 6);
    expect(new Vector3().crossVectors(frame.across, frame.dorsal).dot(frame.back)).toBeCloseTo(1, 6);
  });

  it('dreht die Handfläche dorthin, wo sie hinzeigen soll', () => {
    const aim = v([0, 0, -1]);
    const palm = v([0, 1, 0]);
    const frame = handFrame(aim, palm);
    // Handfläche nach oben: der Handrücken zeigt nach unten.
    expect(frame.dorsal.y).toBeCloseTo(-1, 6);
    expect(frame.back.z).toBeCloseTo(1, 6);
  });

  it('legt den Daumen der rechten Hand nach rechts, wenn die Handfläche dem Betrachter zugewandt ist', () => {
    // Finger nach oben, Handfläche zum Auge (+z): Daumen der rechten Hand rechts (−across), der der linken links.
    const frame = handFrame(v([0, 1, 0]), v([0, 0, 1]));
    expect(-frame.across.x).toBeGreaterThan(0.99);
  });

  it('fängt Finger und Handfläche in einer Linie ab', () => {
    for (const aim of [v([0, 1, 0]), v([0, 0, -1]), v([1, 0, 0])]) {
      const frame = handFrame(aim, aim.clone());
      for (const axis of [frame.across, frame.dorsal, frame.back]) expect(axis.length()).toBeCloseTo(1, 6);
      expect(frame.dorsal.dot(aim)).toBeCloseTo(0, 6);
    }
  });
});
