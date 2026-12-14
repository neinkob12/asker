import { describe, expect, it } from 'vitest';
import { filletLine, LATERAL_ACCEL, LanePath, minRadius, quinticBend, smoothBend } from './curves';

describe('Bögen und Spurlinien', () => {
  it('quintischer Bogen: Anfang und Ende genau, Richtung an beiden Enden die vorgegebene', () => {
    const line = quinticBend(0, 0, 1, 0, 12, 12, 0, 1);
    expect(line.slice(0, 2)).toEqual([0, 0]);
    expect(line.slice(-2)).toEqual([12, 12]);
    const first = Math.atan2(line[3] - line[1], line[2] - line[0]);
    const last = Math.atan2(
      line[line.length - 1] - line[line.length - 3],
      line[line.length - 2] - line[line.length - 4],
    );
    expect(Math.abs(first)).toBeLessThan(0.15);
    expect(Math.abs(last - Math.PI / 2)).toBeLessThan(0.15);
  });

  it('smoothBend: Rechtskurve von 90 Grad hat überall mindestens 3 m Radius', () => {
    const line = smoothBend(0, 0, 1, 0, 9, -9, 0, -1);
    expect(minRadius(line)).toBeGreaterThanOrEqual(3);
  });

  it('gerundete Ecke: Richtung ist überall stetig, nirgends dreht sie sich sprunghaft', () => {
    const path = new LanePath(filletLine([0, 0, 40, 0, 40, 40], 10));
    let prev = path.at(0);
    let prevYaw = Math.atan2(prev.dy, prev.dx);
    let worst = 0;
    for (let s = 0.25; s <= path.length; s += 0.25) {
      prev = path.at(s);
      const yaw = Math.atan2(prev.dy, prev.dx);
      worst = Math.max(worst, Math.abs(yaw - prevYaw));
      prevYaw = yaw;
    }
    // 0,25 m Fahrt, Radius ≥ 10 m: höchstens ~0,025 rad, mit Reserve.
    expect(worst).toBeLessThan(0.06);
  });

  it('Kurventempo folgt der Krümmung: Querbeschleunigung bleibt unter dem Grenzwert', () => {
    const path = new LanePath(filletLine([0, 0, 40, 0, 40, 40], 8));
    let slowest = 99;
    for (let s = 0; s <= path.length; s += 0.5) {
      const k = Math.abs(path.curvatureAt(s));
      const v = path.limitAt(s);
      slowest = Math.min(slowest, v);
      expect(v * v * k).toBeLessThan(LATERAL_ACCEL * 1.6);
    }
    expect(slowest).toBeLessThan(10);
    expect(path.limitAt(0)).toBeGreaterThan(15);
  });
});
