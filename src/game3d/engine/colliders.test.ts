import { describe, expect, it } from 'vitest';
import { DynamicColliders, pushFromBox, pushFromCircle, pushOut } from './colliders';

describe('Kreis gegen Kreis', () => {
  it('berührt nicht: keine Verschiebung', () => {
    const push = pushFromCircle(2, 0, 0.38, { x: 0, y: 0, r: 0.3 });
    expect(push.dx).toBe(0);
    expect(push.dy).toBe(0);
  });
  it('schiebt genau auf die Summe der Radien heraus', () => {
    const push = pushFromCircle(0.5, 0, 0.38, { x: 0, y: 0, r: 0.3 });
    expect(0.5 + push.dx).toBeCloseTo(0.68, 6);
    expect(push.nx).toBeCloseTo(1, 6);
  });
  it('liegt genau aufeinander: irgendwohin, nicht NaN', () => {
    const push = pushFromCircle(1, 1, 0.38, { x: 1, y: 1, r: 0.3 });
    expect(Number.isFinite(push.dx)).toBe(true);
    expect(Math.hypot(push.dx, push.dy)).toBeCloseTo(0.68, 6);
  });
});

describe('Kreis gegen gedrehtes Rechteck', () => {
  // Auto 4 m lang, 1,8 m breit, mit der Länge nach Norden (heading = 90°).
  const car = { x: 10, y: 20, heading: Math.PI / 2, hx: 2, hz: 0.9 };
  it('seitlich am Auto: schiebt quer zur Seite heraus, ohne Verschiebung längs', () => {
    // Auto längs y; die Seite zeigt nach +x oder -x. Spieler 0,2 m neben der Außenkante.
    const px = 10 + 0.9 + 0.2;
    const push = pushFromBox(px, 21, 0.38, car);
    expect(push.dx).toBeGreaterThan(0.17);
    expect(push.dx).toBeLessThan(0.19);
    expect(Math.abs(push.dy)).toBeLessThan(1e-9);
    expect(Math.abs(push.nx)).toBeCloseTo(1, 6);
  });
  it('vor der Front: schiebt längs heraus', () => {
    const push = pushFromBox(10, 22 + 0.2, 0.38, car);
    expect(push.dy).toBeGreaterThan(0.17);
    expect(Math.abs(push.dx)).toBeLessThan(1e-9);
  });
  it('an der Ecke: rutscht rund herum (Richtung diagonal)', () => {
    const push = pushFromBox(10.9 + 0.1, 22 + 0.1, 0.38, car);
    expect(push.dx).toBeGreaterThan(0);
    expect(push.dy).toBeGreaterThan(0);
    // Danach steht der Kreis genau einen Radius von der Ecke weg.
    const d = Math.hypot(11 + push.dx - 10.9, 22.1 + push.dy - 22);
    expect(d).toBeCloseTo(0.38, 6);
  });
  it('gedreht um 45°: der Abstand zur schrägen Seite stimmt', () => {
    const turned = { x: 0, y: 0, heading: Math.PI / 4, hx: 2, hz: 0.9 };
    // Punkt senkrecht zur Längsachse, 1,0 m von der Mitte: 0,1 m außerhalb der Seite.
    const a = Math.PI / 4;
    const px = Math.sin(a) * 1.0;
    const py = -Math.cos(a) * 1.0;
    const push = pushFromBox(px, py, 0.38, turned);
    expect(Math.hypot(push.dx, push.dy)).toBeCloseTo(0.38 - 0.1, 6);
    expect(push.nx).toBeCloseTo(Math.sin(a), 6);
    expect(push.ny).toBeCloseTo(-Math.cos(a), 6);
  });
  it('Mitte im Auto: geht durch die nächste Seite heraus', () => {
    const push = pushFromBox(10.3, 20, 0.38, car);
    expect(push.dx).toBeGreaterThan(0);
    // Danach steht der Kreis außerhalb.
    const after = pushFromBox(10.3 + push.dx, 20 + push.dy, 0.38, car);
    expect(Math.hypot(after.dx, after.dy)).toBeLessThan(1e-9);
  });
  it('weit weg: keine Berührung', () => {
    expect(pushFromBox(30, 30, 0.38, car).nx).toBe(0);
  });
});

describe('Gleiten und mehrere Körper', () => {
  it('Gleiten: Wer schräg gegen die Wand eines Autos läuft, behält die Bewegung längs', () => {
    const world = new DynamicColliders();
    world.addBox(0, 0, 0, 2, 0.9);
    // Auto längs x; der Spieler kommt von Süden (y = −3) schräg nach Nordosten gelaufen.
    let x = -1;
    let y = -1.5;
    for (let i = 0; i < 40; i++) {
      x += 0.07;
      y += 0.07;
      const out = pushOut(x, y, 0.38, world);
      x = out.x;
      y = out.y;
    }
    // Er ist nicht festgeklebt (x ist weitergewandert) und nie im Auto.
    expect(x).toBeGreaterThan(1.5);
    expect(y).toBeLessThan(-0.9 - 0.38 + 1e-6);
    expect(y).toBeGreaterThan(-0.9 - 0.38 - 1e-6);
  });
  it('wird von einem fahrenden Auto weggeschoben statt durchdrungen', () => {
    const world = new DynamicColliders();
    let px = 5;
    const py = 0;
    for (let i = 0; i < 100; i++) {
      world.clear();
      // Auto fährt mit 8 m/s nach Osten (+x) auf den stehenden Spieler zu.
      world.addBox(i * 0.08 - 3, 0, 0, 2, 0.9, { vx: 8 });
      px = pushOut(px, py, 0.38, world).x;
      // Der Spieler wird nie vom Auto überdeckt.
      const frontEdge = i * 0.08 - 3 + 2;
      expect(px - 0.38).toBeGreaterThanOrEqual(frontEdge - 1e-6);
    }
    expect(px).toBeGreaterThan(5);
  });
  it('skip lässt den eigenen Körper aus', () => {
    const world = new DynamicColliders();
    world.addCircle(0, 0, 0.3, { id: 7 });
    expect(pushOut(0.1, 0, 0.38, world, 7).moved).toBe(false);
    expect(pushOut(0.1, 0, 0.38, world).moved).toBe(true);
  });
  it('findet Körper über Rasterkacheln hinweg', () => {
    const world = new DynamicColliders(8);
    world.addBox(7.9, 0, 0, 3, 1);
    expect(pushOut(9, 0.5, 0.38, world).moved).toBe(true);
    expect(pushOut(5.2, 0, 0.38, world).moved).toBe(true);
  });
});
