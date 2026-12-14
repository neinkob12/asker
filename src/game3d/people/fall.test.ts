import { describe, expect, it } from 'vitest';
import { createFall, type Fall } from './fall';
import { BONE_IDS } from './parts';
import { type BodyPose, type FallKind, fk, PARTS, Q_ID, standardDims } from './ragdoll';
import { RISE_SECONDS, risePose } from './rise';

const dims = standardDims();
const stand = (): BodyPose => ({
  hips: [0, 0.844, 0],
  q: Object.fromEntries(BONE_IDS.map((b) => [b, Q_ID])) as BodyPose['q'],
});
const KINDS: FallKind[] = ['back', 'side', 'knees', 'forward', 'limp'];
const DIR: Record<string, [number, number]> = {
  back: [0, -1],
  side: [1, 0],
  knees: [0, 1],
  forward: [0, 1],
  limp: [0, -1],
};
type Pts = Record<string, number[]>;

/** Fällt eine Figur in 1/60-Schritten und liefert je Schritt Punkte und Hüfte. */
function run(
  kind: FallKind,
  force: number,
  options: { ground?: (x: number, z: number) => number; dir?: [number, number]; seed?: string; ko?: boolean } = {},
) {
  const ground = options.ground ?? (() => 0);
  const fall = createFall(
    stand(),
    {
      kind,
      dir: options.dir ?? DIR[kind],
      force,
      ko: options.ko ?? kind === 'limp',
      velocity: [0, 0],
      mirror: 1,
      seed: options.seed ?? `test:${kind}`,
    },
    dims,
    ground,
  );
  const frames: { t: number; points: Pts; hips: number[] }[] = [];
  for (let t = 0; t < 3.5; t += 1 / 60) {
    frames.push({ t, points: fk(fall.pose(), dims) as unknown as Pts, hips: [...fall.hips()] });
    fall.step(1 / 60);
  }
  return { fall, frames, last: frames[frames.length - 1] };
}

const BODY_HEIGHT = 1.65 + 0.105;

describe('Fallen mit Haltungen', () => {
  for (const kind of KINDS) {
    for (const force of [0.3, 0.7, 1.2]) {
      it(`${kind} (Kraft ${force}): ruhig, ohne Sprung und ohne Punkt im Boden`, () => {
        const { fall, frames } = run(kind, force);
        expect(fall.duration).toBeGreaterThan(0.9);
        expect(fall.duration).toBeLessThan(1.8);
        expect(fall.settled).toBe(true);
        let maxHips = 0;
        let maxPoint = 0;
        let late = 0;
        let lowest = Number.POSITIVE_INFINITY;
        for (let i = 1; i < frames.length; i++) {
          const a = frames[i - 1];
          const b = frames[i];
          maxHips = Math.max(maxHips, Math.hypot(b.hips[0] - a.hips[0], b.hips[1] - a.hips[1], b.hips[2] - a.hips[2]));
          for (const n of PARTS) {
            const d = Math.hypot(
              b.points[n][0] - a.points[n][0],
              b.points[n][1] - a.points[n][1],
              b.points[n][2] - a.points[n][2],
            );
            maxPoint = Math.max(maxPoint, d);
            if (b.t >= fall.duration + 1.8) late = Math.max(late, d * 60);
            lowest = Math.min(lowest, b.points[n][1] - (n.startsWith('toe') ? 0 : 0));
          }
        }
        // Keine Sprünge: Hüfte höchstens 0,15 m je Bild; eine Hand im Sturz darf schnell sein (bis 12 m/s), aber nie springen.
        expect(maxHips).toBeLessThan(0.15);
        expect(maxPoint).toBeLessThan(0.2);
        // Spät liegt alles still.
        expect(late).toBeLessThan(0.05);
        expect(lowest).toBeGreaterThan(-0.12);
      });
    }

    it(`${kind}: liegt am Ende flach und gestreckt auf dem Boden`, () => {
      const { last } = run(kind, 0.7);
      const p = last.points;
      // Hüfte, Schultern und Kopf höchstens 0,3 m über dem Boden (auf der Seite liegend ist die obere Schulter höher).
      expect(last.hips[1]).toBeLessThan(0.3);
      expect(p.head[1]).toBeLessThan(0.3);
      const shoulderLimit = kind === 'side' ? 0.5 : 0.3;
      expect(p.shL[1]).toBeLessThan(shoulderLimit);
      expect(p.shR[1]).toBeLessThan(shoulderLimit);
      // Nichts steckt im Boden (Radius der Punkte eingerechnet).
      for (const n of PARTS) expect(p[n][1]).toBeGreaterThan(0.015);
      // Gestreckt: Kopf bis Zehen mindestens drei Viertel der Körpergröße, nicht zusammengekauert.
      const toes = [p.toeL, p.toeR];
      const reach = Math.max(...toes.map((t) => Math.hypot(t[0] - p.head[0], t[1] - p.head[1], t[2] - p.head[2])));
      expect(reach).toBeGreaterThan(BODY_HEIGHT * 0.75);
      // Berührt den Boden: der tiefste Punkt der Hüfte/Schulter/Hand ist in Bodennähe.
      const near = [p.hipL, p.hipR, p.shL, p.shR, p.head].map((q) => q[1]);
      expect(Math.min(...near)).toBeLessThan(0.2);
    });
  }

  it('fällt in Schlagrichtung (von vorn getroffen → nach hinten, in den Rücken → nach vorn, seitlich → zur Seite)', () => {
    const back = run('back', 0.7, { dir: [0, -1] }).last;
    expect(back.points.head[2]).toBeLessThan(back.hips[2] - 0.35);
    const fwd = run('forward', 0.7, { dir: [0, 1] }).last;
    expect(fwd.points.head[2]).toBeGreaterThan(fwd.hips[2] + 0.35);
    const sideR = run('side', 0.7, { dir: [1, 0] }).last;
    const sideL = run('side', 0.7, { dir: [-1, 0] }).last;
    expect(Math.sign(sideR.points.head[0] - sideR.hips[0])).toBe(1);
    expect(Math.sign(sideL.points.head[0] - sideL.hips[0])).toBe(-1);
    // Schräg: die Länge des Körpers liegt entlang der Schlagrichtung.
    const d: [number, number] = [Math.SQRT1_2, -Math.SQRT1_2];
    const diag = run('back', 0.7, { dir: d }).last;
    const along = (diag.points.head[0] - diag.hips[0]) * d[0] + (diag.points.head[2] - diag.hips[2]) * d[1];
    expect(along).toBeGreaterThan(0.35);
  });

  it('der Standfuß rutscht nicht, solange das Gewicht darauf liegt', () => {
    for (const kind of KINDS) {
      const { frames } = run(kind, 0.7);
      const start = frames[0].points;
      const side = start.anL[1] <= start.anR[1] ? 'anL' : 'anR';
      for (const f of frames) {
        if (f.t > 0.26) break;
        const moved = Math.hypot(f.points[side][0] - start[side][0], f.points[side][2] - start[side][2]);
        expect(moved).toBeLessThan(0.05);
      }
    }
  });

  it('Kopf und Arme hängen nach: der Kopf schwingt nach dem Aufprall über seine Endlage', () => {
    const { frames, fall } = run('back', 0.9);
    // Kopfhöhe nach dem Aufprall: nicht sofort stabil, aber nach der Ruhe konstant.
    const after = frames
      .filter((f) => f.t > fall.duration - 0.2 && f.t < fall.duration + 0.5)
      .map((f) => f.points.head[1]);
    expect(Math.max(...after) - Math.min(...after)).toBeGreaterThan(0.005);
  });

  it('kleine Unterschiede je Person (Schlüssel) ändern die Endlage, derselbe Schlüssel nie', () => {
    const a = run('back', 0.7, { seed: 'person:eins' }).last.points;
    const a2 = run('back', 0.7, { seed: 'person:eins' }).last.points;
    const b = run('back', 0.7, { seed: 'person:zwei' }).last.points;
    expect(a2.head).toEqual(a.head);
    const diff = PARTS.reduce((s, n) => s + Math.hypot(a[n][0] - b[n][0], a[n][1] - b[n][1], a[n][2] - b[n][2]), 0);
    expect(diff).toBeGreaterThan(0.05);
  });

  it('liegt auch auf einem Bordstein flach auf (Boden unter dem Körper schräg)', () => {
    const slope = (x: number) => (x > 0.2 ? 0.14 : 0);
    const { last } = run('side', 0.8, { ground: slope });
    let lowest = Number.POSITIVE_INFINITY;
    for (const n of PARTS) lowest = Math.min(lowest, last.points[n][1] - slope(last.points[n][0]));
    expect(lowest).toBeGreaterThan(-0.05);
  });

  it('ein Stoß auf den Liegenden zuckt und beruhigt sich wieder', () => {
    const { fall } = run('back', 0.7);
    const before = (fall as Fall).points().head.slice();
    fall.nudge(1, 0, 0.8);
    expect(fall.settled).toBe(false);
    let moved = 0;
    for (let i = 0; i < 40; i++) {
      fall.step(1 / 60);
      const h = fall.points().head;
      moved = Math.max(moved, Math.hypot(h[0] - before[0], h[1] - before[1], h[2] - before[2]));
    }
    expect(moved).toBeGreaterThan(0.002);
    for (let i = 0; i < 300; i++) fall.step(1 / 60);
    expect(fall.settled).toBe(true);
  });
});

describe('Aufstehen nach dem neuen Sturz', () => {
  for (const kind of KINDS) {
    it(`${kind}: dauert 2 bis 3,5 s, ohne Sprung, nichts im Boden, am Ende aufrecht`, () => {
      expect(RISE_SECONDS).toBeGreaterThanOrEqual(2);
      expect(RISE_SECONDS).toBeLessThanOrEqual(3.5);
      const { fall } = run(kind, 0.7);
      const from = fall.pose();
      let prev = fk(risePose(from, 0, 1, dims, () => 0).pose, dims);
      for (let i = 1; i <= 60 * RISE_SECONDS; i++) {
        const frame = risePose(from, Math.min(1, i / (60 * RISE_SECONDS)), 1, dims, () => 0);
        const pts = fk(frame.pose, dims);
        let lowest = Number.POSITIVE_INFINITY;
        for (const n of PARTS) {
          lowest = Math.min(lowest, pts[n][1] - 0);
          expect(Math.hypot(pts[n][0] - prev[n][0], pts[n][1] - prev[n][1], pts[n][2] - prev[n][2])).toBeLessThan(0.15);
        }
        expect(lowest).toBeGreaterThan(-0.12);
        prev = pts;
      }
      const end = risePose(from, 1, 1, dims, () => 0);
      expect(end.pose.hips[1]).toBeGreaterThan(0.75);
    });
  }
});
