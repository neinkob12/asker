import { describe, expect, it } from 'vitest';
import { type Layer, RoomBuilder } from './kit';

const WHITE = { color: 0xffffff };

/** Zeigt jedes Dreieck in die Richtung seiner gespeicherten Normale (sonst würde es von vorn weggeschnitten)? */
function windingErrors(layer: Layer): number {
  let wrong = 0;
  for (let t = 0; t < layer.index.length; t += 3) {
    const [a, b, c] = [layer.index[t], layer.index[t + 1], layer.index[t + 2]];
    const p = (i: number) => [layer.pos[i * 3], layer.pos[i * 3 + 1], layer.pos[i * 3 + 2]];
    const [pa, pb, pc] = [p(a), p(b), p(c)];
    const u = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]];
    const v = [pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]];
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const stored = [layer.nrm[a * 3], layer.nrm[a * 3 + 1], layer.nrm[a * 3 + 2]];
    const len = Math.hypot(...n);
    if (len < 1e-9) continue;
    // Bei Zylindern gilt die Normale nur ungefähr; das Vorzeichen muss stimmen.
    if (n[0] * stored[0] + n[1] * stored[1] + n[2] * stored[2] <= 0) wrong++;
  }
  return wrong;
}

describe('Baukasten der Innenräume', () => {
  it('Quader, Flächen und Wände zeigen nach außen', () => {
    const rb = new RoomBuilder(6, 8, 3);
    rb.box(1, 0, 1, 2, 1, 1, WHITE);
    rb.box(1, 0, 4, 2, 1, 1, WHITE, { yaw: 0.6 });
    rb.floor(0, 0, 6, 8, 0, WHITE);
    rb.floor(0, 0, 6, 8, 3, WHITE, 1, false);
    rb.wallV(0.14, 0, 6, 0, 3, WHITE, true);
    rb.wallV(8, 0, 6, 0, 3, WHITE, false);
    rb.wallU(0, 0, 8, 0, 3, WHITE, true);
    rb.wallU(6, 0, 8, 0, 3, WHITE, false);
    expect(windingErrors(rb.solid)).toBe(0);
  });
  it('Zylinder und liegende Zylinder zeigen nach außen', () => {
    const rb = new RoomBuilder(6, 8, 3);
    rb.cyl(2, 2, 0, 1, 0.3, WHITE, { r1: 0.1 });
    rb.cylH('u', 3, 1, 3, 0.3, 0.6, WHITE);
    rb.cylH('v', 3, 1, 5, 0.3, 0.6, WHITE);
    rb.cyl(4, 4, 0, 1, 0.3, WHITE, { r1: 0.2, alt: 0x888888, segs: 8 });
    rb.fan('u', 1, 1, 1, 0.3, 1, [0xff0000, 0x00ff00, 0x0000ff, 0xffff00]);
    rb.fan('u', 1, 1, 2, 0.3, -1, [0xff0000, 0x00ff00, 0x0000ff, 0xffff00]);
    rb.fan('v', 1, 1, 1, 0.3, 1, [0xff0000, 0x00ff00, 0x0000ff, 0xffff00]);
    rb.fan('v', 1, 1, 2, 0.3, -1, [0xff0000, 0x00ff00, 0x0000ff, 0xffff00]);
    expect(windingErrors(rb.solid)).toBe(0);
  });
  it('bäckt Licht ein: nah an der Lampe heller als fern', () => {
    const rb = new RoomBuilder(6, 8, 3);
    rb.ambient = 0x101010;
    rb.floor(0, 0, 6, 8, 0, WHITE);
    rb.lamp(1, 2.8, 1, 0xffffff, 1.2, 6);
    const colors = rb.bake(rb.solid);
    // erste Zelle (nahe der Lampe) gegen die letzte
    const near = colors[0];
    const far = colors[(rb.solid.count - 1) * 3];
    expect(near).toBeGreaterThan(far);
  });
});
