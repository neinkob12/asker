import { describe, expect, it } from 'vitest';
import {
  createRagdoll,
  deepest,
  FALL_KINDS,
  type FallPlan,
  type GroundFn,
  type PARTS,
  poseOf,
  qRotate,
  standingPoints,
  torsoFrame,
} from './ragdoll';

const flat: GroundFn = () => 0;
const plan = (kind: FallPlan['kind'], extra: Partial<FallPlan> = {}): FallPlan => ({
  kind,
  dir: [0, -1],
  force: 0.7,
  ko: false,
  velocity: [0, 0],
  mirror: 1,
  ...extra,
});

function run(p: FallPlan, ground: GroundFn = flat, seconds = 4) {
  const r = createRagdoll(standingPoints(), p, ground);
  let worst = 0;
  for (let t = 0; t < seconds; t += 1 / 60) {
    r.step(1 / 60);
    worst = Math.max(worst, deepest(r.points, ground));
  }
  return { r, worst };
}

describe('Ragdoll', () => {
  it('die Ausgangshaltung ergibt die Nullpose', () => {
    const pose = poseOf(standingPoints());
    for (const id of Object.keys(pose.q) as (keyof typeof pose.q)[]) {
      const [x, y, z, w] = pose.q[id];
      expect(Math.abs(w) > 0.9999 || Math.hypot(x, y, z) < 0.15, `${id} ${[x, y, z, w].map((n) => n.toFixed(3))}`).toBe(
        true,
      );
    }
  });
  for (const kind of FALL_KINDS) {
    it(`${kind}: kein Körperteil unter dem Boden, kommt zur Ruhe, liegt flach`, () => {
      const { r, worst } = run(plan(kind));
      expect(worst).toBeLessThan(0.02);
      expect(r.settled).toBe(true);
      expect(r.energy).toBeLessThan(0.1);
      // Die Hüfte liegt tief, der Kopf auch (kein Schweben).
      expect(r.hips()[1]).toBeLessThan(0.3);
      expect(r.points.head[1]).toBeLessThan(0.45);
      // Abstände halten (kein Zerreißen).
      const d = (a: (typeof PARTS)[number], b: (typeof PARTS)[number]) =>
        Math.hypot(...(r.points[a].map((v, i) => v - r.points[b][i]) as [number, number, number]));
      const s = standingPoints();
      const d0 = Math.hypot(...(s.shL.map((v, i) => v - s.hipL[i]) as [number, number, number]));
      expect(Math.abs(d('shL', 'hipL') - d0)).toBeLessThan(0.03);
    });
  }
  it('Bordstein: die Figur liegt auf dem hohen Teil, nicht darin', () => {
    const curb: GroundFn = (_x, z) => (z < -0.3 ? 0.15 : 0);
    const { worst } = run(plan('back'), curb);
    expect(worst).toBeLessThan(0.02);
  });
  it('bewusstlos: die Arme hängen, es wird nicht gefangen', () => {
    const { r } = run(plan('forward', { ko: true }));
    expect(r.points.haL[1]).toBeLessThan(0.25);
  });
  it('Rückwärtsfall landet hinter dem Start (in Fallrichtung)', () => {
    const { r } = run(plan('back'));
    expect(r.hips()[2]).toBeLessThan(-0.1);
  });
  it('torsoFrame ist rechtshändig', () => {
    const t = torsoFrame(standingPoints());
    expect(qRotate([0, 0, 0, 1], t.z)[2]).toBeCloseTo(1);
    expect(t.x[0]).toBeCloseTo(1);
  });
  it('stoßen weckt einen ruhenden Körper kurz auf', () => {
    const { r } = run(plan('back'));
    r.nudge(0, -1, 1);
    expect(r.settled).toBe(false);
  });
});
