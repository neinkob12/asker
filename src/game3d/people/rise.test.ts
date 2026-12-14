import { describe, expect, it } from 'vitest';
import {
  createRagdoll,
  deepest,
  FALL_KINDS,
  type FallKind,
  fk,
  groundGap,
  standardDims,
  standingPoints,
} from './ragdoll';
import { risePose } from './rise';

const flat = () => 0;
const dims = standardDims();

function lying(kind: FallKind) {
  const r = createRagdoll(
    standingPoints(),
    { kind, dir: [0, -1], force: 0.7, ko: false, velocity: [0, 0], mirror: 1 },
    flat,
  );
  for (let t = 0; t < 4; t += 1 / 60) r.step(1 / 60);
  return r.pose();
}

describe('Aufstehen', () => {
  for (const kind of FALL_KINDS) {
    it(`${kind}: in jedem Augenblick steckt nichts im Boden und nichts schwebt`, () => {
      const from = lying(kind);
      for (let t = 0; t <= 1.0001; t += 0.02) {
        const frame = risePose(from, Math.min(1, t), 1, dims, flat);
        const points = fk(frame.pose, dims);
        expect(groundGap(points, flat)).toBeCloseTo(0, 5);
        // Tiefster Punkt auf dem Boden: Abstand zur Fläche liegt in der Größe des Punkt-Radius.
        expect(deepest(points, flat)).toBeLessThan(0.2);
      }
    });
    it(`${kind}: am Ende steht die Figur und das Gewicht ist 0`, () => {
      const from = lying(kind);
      const end = risePose(from, 1, 1, dims, flat);
      expect(end.weight).toBeCloseTo(0, 3);
      expect(Math.abs(end.pose.hips[0])).toBeLessThan(1e-6);
      expect(Math.abs(end.pose.hips[2])).toBeLessThan(1e-6);
      const stand = risePose(from, 1, 1, dims, flat).pose.hips[1];
      expect(stand).toBeGreaterThan(0.7);
      expect(stand).toBeLessThan(1.1);
    });
    it(`${kind}: die Hüfte steigt vom Boden aus insgesamt an`, () => {
      const from = lying(kind);
      const start = risePose(from, 0.01, 1, dims, flat).pose.hips[1];
      const end = risePose(from, 1, 1, dims, flat).pose.hips[1];
      expect(end).toBeGreaterThan(start + 0.3);
    });
  }
});
