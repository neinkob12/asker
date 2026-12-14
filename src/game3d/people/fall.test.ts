import { describe, expect, it } from 'vitest';
import { FALL_CLIPS } from './clips';
import { createFall } from './fall';
import { BONE_IDS } from './parts';
import { type BodyPose, fk, PARTS, Q_ID, standardDims } from './ragdoll';

const dims = standardDims();
const stand = (): BodyPose => ({
  hips: [0, 0.844, 0],
  q: Object.fromEntries(BONE_IDS.map((b) => [b, Q_ID])) as BodyPose['q'],
});
const KINDS = Object.keys(FALL_CLIPS) as (keyof typeof FALL_CLIPS)[];
const DIR: Record<string, [number, number]> = {
  back: [0, -1],
  side: [1, 0],
  knees: [0, 1],
  forward: [0, 1],
  limp: [0, -1],
};

/** Fällt eine Figur in 1/60-Schritten und liefert je Schritt Punkte und Hüfte. */
function run(kind: (typeof KINDS)[number], force: number, ground: (x: number, z: number) => number = () => 0) {
  const fall = createFall(
    stand(),
    { kind, dir: DIR[kind], force, ko: false, velocity: [0, 0], mirror: 1 },
    dims,
    ground,
  );
  const frames: { t: number; points: Record<string, number[]>; hips: number[] }[] = [];
  for (let t = 0; t < 3; t += 1 / 60) {
    frames.push({ t, points: fk(fall.pose(), dims) as unknown as Record<string, number[]>, hips: [...fall.hips()] });
    fall.step(1 / 60);
  }
  return { fall, frames };
}

describe('Fallen mit Haltungen', () => {
  for (const kind of KINDS) {
    for (const force of [0.3, 0.7, 1.2]) {
      it(`${kind} (Kraft ${force}): ruhig, flach und ohne Sprung`, () => {
        const { fall, frames } = run(kind, force);
        expect(fall.duration).toBeGreaterThan(0.7);
        expect(fall.duration).toBeLessThan(1.4);
        let maxStep = 0;
        let late = 0;
        for (let i = 1; i < frames.length; i++) {
          const a = frames[i - 1];
          const b = frames[i];
          maxStep = Math.max(maxStep, Math.hypot(b.hips[0] - a.hips[0], b.hips[1] - a.hips[1], b.hips[2] - a.hips[2]));
          if (b.t >= fall.duration + 0.4) {
            for (const n of PARTS) {
              const v =
                Math.hypot(
                  b.points[n][0] - a.points[n][0],
                  b.points[n][1] - a.points[n][1],
                  b.points[n][2] - a.points[n][2],
                ) * 60;
              late = Math.max(late, v);
            }
          }
        }
        expect(maxStep).toBeLessThan(0.15);
        // Eine Sekunde nach dem Treffer liegt alles still.
        expect(late).toBeLessThan(0.05);
        const last = frames[frames.length - 1];
        // Kein Punkt unter dem Boden, und alles liegt flach.
        for (const n of PARTS) {
          expect(last.points[n][1]).toBeGreaterThan(-0.03);
          // Auf der Seite liegend ist die obere Schulter etwa 0,48 m hoch (Körperbreite).
          expect(last.points[n][1]).toBeLessThan(kind === 'side' ? 0.52 : 0.45);
        }
      });
    }
  }

  it('liegt auch auf einem Bordstein flach auf (Boden unter dem Körper schräg)', () => {
    const slope = (x: number) => (x > 0.2 ? 0.14 : 0);
    const { frames } = run('side', 0.8, slope);
    const last = frames[frames.length - 1];
    let lowest = Number.POSITIVE_INFINITY;
    for (const n of PARTS) lowest = Math.min(lowest, last.points[n][1] - slope(last.points[n][0]));
    expect(lowest).toBeGreaterThan(-0.05);
  });
});
