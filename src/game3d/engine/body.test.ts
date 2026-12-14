import { describe, expect, it } from 'vitest';
import { SegmentGrid } from '../world/geo';
import {
  advance,
  type BodyInput,
  type BodyState,
  type BodyWorld,
  COYOTE_TIME,
  createBody,
  GRAVITY,
  JUMP_BUFFER,
  JUMP_HEIGHT,
  JUMP_VELOCITY,
  PLAYER_RADIUS,
  stepBody,
} from './body';
import { DynamicColliders, pushOut, supportAt } from './colliders';

const GROUND = 0.12;

function makeWorld(options: { solids?: DynamicColliders; walls?: [number, number, number, number, number?][] } = {}) {
  const collision = new SegmentGrid(12);
  for (const [ax, ay, bx, by, top] of options.walls ?? []) collision.add({ ax, ay, bx, by, ref: -1, top });
  const world: BodyWorld = { collision, solids: options.solids, groundAt: () => GROUND, half: 200 };
  return world;
}

const IDLE: BodyInput = { forward: 0, strafe: 0, yaw: 0, run: false, jumpPressed: false, jumpHeld: false };

/** Läuft in Richtung Norden (yaw 0) und lässt die Leertaste einmal drücken; liefert den höchsten Fußpunkt. */
function jumpApex(dt: number, holdFor: number): { apex: number; air: number; body: BodyState } {
  const world = makeWorld();
  const body = createBody(0, 0, GROUND);
  let t = 0;
  let apex = 0;
  let air = 0;
  let pressed = true;
  while (t < 1.5) {
    advance(body, { ...IDLE, jumpPressed: pressed, jumpHeld: t < holdFor }, world, dt);
    pressed = false;
    t += dt;
    apex = Math.max(apex, body.foot - GROUND);
    if (!body.grounded) air += dt;
  }
  return { apex, air, body };
}

describe('Sprung', () => {
  it('der volle Sprung ist knapp einen Meter hoch und dauert gut eine halbe Sekunde', () => {
    const { apex, air, body } = jumpApex(1 / 60, 1);
    expect(apex).toBeGreaterThan(JUMP_HEIGHT - 0.04);
    expect(apex).toBeLessThan(JUMP_HEIGHT + 0.04);
    expect(air).toBeGreaterThan(0.45);
    expect(air).toBeLessThan(0.7);
    expect(body.grounded).toBe(true);
    expect(body.foot).toBeCloseTo(GROUND, 6);
    expect(body.jumps).toBe(1);
  });

  it('kurzer Druck gibt einen niedrigen Sprung', () => {
    const tap = jumpApex(1 / 60, 0.03).apex;
    const full = jumpApex(1 / 60, 1).apex;
    expect(tap).toBeGreaterThan(0.15);
    expect(tap).toBeLessThan(full * 0.6);
  });

  it('hängt nicht von der Bildrate ab', () => {
    const heights = [1 / 30, 1 / 60, 1 / 144, 1 / 240].map((dt) => jumpApex(dt, 1).apex);
    for (const h of heights) expect(Math.abs(h - heights[1])).toBeLessThan(0.03);
  });

  it('die Anfangsgeschwindigkeit gehört zur Sprunghöhe', () => {
    expect((JUMP_VELOCITY * JUMP_VELOCITY) / (2 * GRAVITY)).toBeCloseTo(JUMP_HEIGHT, 6);
  });

  it('Sprungpuffer: kurz vor der Landung gedrückt springt beim Aufsetzen gleich wieder', () => {
    const world = makeWorld();
    const body = createBody(0, 0, GROUND);
    advance(body, { ...IDLE, jumpPressed: true, jumpHeld: true }, world, 1 / 60);
    // bis kurz vor die Landung fliegen
    let guard = 0;
    while (!(body.vz < 0 && body.foot - GROUND < JUMP_BUFFER * 4) && guard++ < 500)
      advance(body, { ...IDLE, jumpHeld: true }, world, 1 / 60);
    advance(body, { ...IDLE, jumpPressed: true }, world, 1 / 60);
    for (let i = 0; i < 20; i++) advance(body, IDLE, world, 1 / 60);
    expect(body.jumps).toBe(2);
  });

  it('zu früh gedrückt (lange vor der Landung) zählt nicht', () => {
    const world = makeWorld();
    const body = createBody(0, 0, GROUND);
    advance(body, { ...IDLE, jumpPressed: true, jumpHeld: true }, world, 1 / 60);
    for (let i = 0; i < 10; i++) advance(body, { ...IDLE, jumpHeld: true }, world, 1 / 60);
    advance(body, { ...IDLE, jumpPressed: true }, world, 1 / 60);
    for (let i = 0; i < 120; i++) advance(body, IDLE, world, 1 / 60);
    expect(body.jumps).toBe(1);
  });

  it('Coyote-Zeit: kurz nach dem Verlassen der Kante geht der Sprung noch', () => {
    // Eine Fläche 0,6 m hoch, Kante bei y = 2; der Körper läuft nach Norden hinunter.
    const solids = new DynamicColliders();
    solids.addBox(0, 0, 0, 3, 3, { top: 0.6 });
    const run = (waitSeconds: number) => {
      const world = makeWorld({ solids });
      const body = createBody(0, 0, 0.6);
      body.speed = 2.5;
      // Bis über die Kante gehen.
      let guard = 0;
      while (body.grounded && guard++ < 600) advance(body, { ...IDLE, forward: 1 }, world, 1 / 120);
      expect(body.grounded).toBe(false);
      const before = body.jumps;
      let waited = 0;
      while (waited < waitSeconds) {
        advance(body, IDLE, world, 1 / 120);
        waited += 1 / 120;
      }
      advance(body, { ...IDLE, jumpPressed: true, jumpHeld: true }, world, 1 / 120);
      return body.jumps - before;
    };
    expect(run(0.05)).toBe(1);
    // Noch in der Luft (der Fall dauert etwa 0,17 s), aber über die Coyote-Zeit hinaus.
    expect(run(COYOTE_TIME + 0.04)).toBe(0);
  });
});

describe('Höhenkollision', () => {
  it('Bank (niedrig, mit Standfläche): man springt hinauf, landet und steht', () => {
    const solids = new DynamicColliders();
    solids.addBox(0, 3, 0, 0.9, 0.3, { top: GROUND + 0.45 });
    const world = makeWorld({ solids, walls: boxWalls(0, 3, 0.9, 0.3, GROUND + 0.45) });
    const body = createBody(0, 0, GROUND);
    // Anlauf nach Norden, springen, bis zur Landung weiter geradeaus.
    let t = 0;
    let jumped = false;
    while (t < 3) {
      const dist = 3 - body.y;
      const press = !jumped && dist < 1.55;
      if (press) jumped = true;
      advance(body, { ...IDLE, forward: 1, jumpPressed: press, jumpHeld: body.vz > 0 }, world, 1 / 60);
      t += 1 / 60;
    }
    // Er steht auf der Bank (oder dahinter), nicht davor.
    expect(body.y).toBeGreaterThan(2);
    expect(body.grounded).toBe(true);
  });

  it('Bank: ohne Sprung geht man nicht hinauf (zu hoch zum Gehen)', () => {
    const solids = new DynamicColliders();
    solids.addBox(0, 3, 0, 0.9, 0.3, { top: GROUND + 0.45 });
    const world = makeWorld({ solids, walls: boxWalls(0, 3, 0.9, 0.3, GROUND + 0.45) });
    const body = createBody(0, 0, GROUND);
    for (let i = 0; i < 240; i++) advance(body, { ...IDLE, forward: 1 }, world, 1 / 60);
    expect(body.y).toBeLessThan(3 - 0.3 + 0.001 - PLAYER_RADIUS + 0.01);
    expect(body.foot).toBeCloseTo(GROUND, 6);
  });

  it('kleine Stufe (0,2 m) geht man zu Fuß hinauf', () => {
    const solids = new DynamicColliders();
    solids.addBox(0, 3, 0, 2, 2, { top: GROUND + 0.2 });
    const world = makeWorld({ solids, walls: boxWalls(0, 3, 2, 2, GROUND + 0.2) });
    const body = createBody(0, 0, GROUND);
    for (let i = 0; i < 100; i++) advance(body, { ...IDLE, forward: 1 }, world, 1 / 60);
    expect(body.y).toBeGreaterThan(2);
    expect(body.y).toBeLessThan(4.5);
    expect(body.foot).toBeCloseTo(GROUND + 0.2, 4);
    expect(body.jumps).toBe(0);
  });

  it('niedriger Zaun ohne Standfläche: man springt darüber', () => {
    const world = makeWorld({ walls: [[-3, 3, 3, 3, GROUND + 0.5]] });
    const body = createBody(0, 0, GROUND);
    let jumped = false;
    for (let i = 0; i < 360; i++) {
      const press = !jumped && body.y > 1.4;
      if (press) jumped = true;
      advance(body, { ...IDLE, forward: 1, run: true, jumpPressed: press, jumpHeld: body.vz > 0 }, world, 1 / 60);
    }
    expect(body.y).toBeGreaterThan(4);
  });

  it('niedriger Zaun: ohne Sprung bleibt man davor', () => {
    const world = makeWorld({ walls: [[-3, 3, 3, 3, GROUND + 0.5]] });
    const body = createBody(0, 0, GROUND);
    for (let i = 0; i < 360; i++) advance(body, { ...IDLE, forward: 1, run: true }, world, 1 / 60);
    expect(body.y).toBeLessThan(3 - PLAYER_RADIUS + 0.01);
  });

  it('Hauswand (ohne Oberkante): nie hinüber, auch nicht springend', () => {
    const world = makeWorld({ walls: [[-5, 3, 5, 3]] });
    const body = createBody(0, 0, GROUND);
    let t = 0;
    while (t < 6) {
      // Dauernd springen und rennen.
      advance(body, { ...IDLE, forward: 1, run: true, jumpPressed: body.grounded, jumpHeld: true }, world, 1 / 60);
      t += 1 / 60;
      expect(body.y).toBeLessThan(3 - PLAYER_RADIUS + 0.01);
    }
  });

  it('Springen führt nie aus der Welt', () => {
    const world = makeWorld();
    world.half = 30;
    const body = createBody(0, 0, GROUND);
    for (let i = 0; i < 1200; i++)
      advance(body, { ...IDLE, forward: 1, run: true, jumpPressed: body.grounded, jumpHeld: true }, world, 1 / 60);
    expect(body.y).toBeLessThanOrEqual(27.001);
  });

  it('Bordstein hinunter bleibt man am Boden, von einer Mauer fällt man', () => {
    const solids = new DynamicColliders();
    solids.addBox(0, 0, 0, 3, 3, { top: GROUND + 0.2 });
    const world = makeWorld({ solids });
    const body = createBody(0, 0, GROUND + 0.2);
    let airborne = false;
    for (let i = 0; i < 600; i++) {
      advance(body, { ...IDLE, forward: 1 }, world, 1 / 60);
      if (!body.grounded) airborne = true;
    }
    expect(airborne).toBe(false);
    expect(body.foot).toBeCloseTo(GROUND, 6);
  });

  it('Landen auf einer Fläche meldet die Aufprallgeschwindigkeit', () => {
    const world = makeWorld();
    const body = createBody(0, 0, GROUND);
    let hardest = 0;
    advance(body, { ...IDLE, jumpPressed: true, jumpHeld: true }, world, 1 / 60);
    for (let i = 0; i < 90; i++) {
      advance(body, { ...IDLE, jumpHeld: true }, world, 1 / 60);
      hardest = Math.max(hardest, body.landed);
    }
    expect(hardest).toBeGreaterThan(5);
  });
});

describe('Körper mit Oberkante (bewegliche und feste)', () => {
  it('pushOut schiebt nur Füße unterhalb der Oberkante weg', () => {
    const dynamic = new DynamicColliders();
    dynamic.addCircle(0, 0, 0.5, { top: 1 });
    expect(pushOut(0.5, 0, 0.38, dynamic, null, 0).moved).toBe(true);
    expect(pushOut(0.5, 0, 0.38, dynamic, null, 1.0).moved).toBe(false);
    // Ohne Oberkante immer.
    const wall = new DynamicColliders();
    wall.addCircle(0, 0, 0.5);
    expect(pushOut(0.5, 0, 0.38, wall, null, 50).moved).toBe(true);
  });

  it('supportAt findet die Standfläche nur unter der Mitte und nur in Reichweite', () => {
    const solids = new DynamicColliders();
    solids.addBox(0, 0, 0, 1, 0.5, { top: 0.5 });
    expect(supportAt(solids, 0.5, 0.2, 0.45, 0.08)).toBe(0.5);
    expect(supportAt(solids, 1.5, 0.2, 0.45, 0.08)).toBeNull();
    expect(supportAt(solids, 0.5, 0.2, 0.0, 0.08)).toBeNull();
    expect(supportAt(solids, 0.5, 0.2, 0.0, 0.6)).toBe(0.5);
  });

  it('ein einzelner Teilschritt ist stabil (keine NaN)', () => {
    const world = makeWorld();
    const body = createBody(0, 0, GROUND);
    stepBody(body, { ...IDLE, forward: 1, jumpPressed: true }, world, 0.008);
    for (const v of [body.x, body.y, body.foot, body.vz, body.speed]) expect(Number.isFinite(v)).toBe(true);
  });
});

/** Die vier Seiten eines Rechtecks (nach Norden ausgerichtet) als Strecken mit Oberkante. */
function boxWalls(
  x: number,
  y: number,
  hx: number,
  hz: number,
  top: number,
): [number, number, number, number, number][] {
  // heading 0: längs = x, quer = -y (egal bei Symmetrie)
  return [
    [x - hx, y - hz, x + hx, y - hz, top],
    [x + hx, y - hz, x + hx, y + hz, top],
    [x + hx, y + hz, x - hx, y + hz, top],
    [x - hx, y + hz, x - hx, y - hz, top],
  ];
}
