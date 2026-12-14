// Zugang zu den Läden (Rückmeldung des Spielers: „Ich weiß nicht, ob ich überhaupt einen Laden betreten kann … da kann
// ich nicht rein, weil irgendwas davor steht“). Die echte Welt wird ohne Browser gebaut (world/testing/headless.ts); vor
// jeder Ladentür muss ein Streifen von 1,2 m Breite und 2,5 m Tiefe frei sein, und ein Körper mit Spielerradius muss
// vom Gehweg durch die Tür bis einen Meter in den Raum kommen und wieder hinaus.

import { PerspectiveCamera } from 'three';
import { beforeAll, describe, expect, it } from 'vitest';
import { advance, createBody, PLAYER_RADIUS } from '../../engine/body';
import { LAB_SHOPS } from '../../lab/views';
import { KIEZ_CHLODWIGPLATZ } from '../data/chlodwigplatz';
import { DOOR_APPROACH } from '../doorZones';
import { buildHeadlessWorld, type HeadlessWorld } from '../testing/headless';
import { OPENING_HOURS } from './hours';
import { type InteriorKind, type InteriorPlan, roomToWorld, worldToRoom } from './plan';

/** Eine Stunde, zu der alle Läden offen haben. */
const OPEN_HOUR = 16;

/** Baut die Räume aller Läden (sie tragen ihre Möbel erst beim Bauen in die Kollision ein). */
function openAll(world: HeadlessWorld): void {
  const camera = new PerspectiveCamera();
  world.interiors.setHour(OPEN_HOUR);
  for (const plan of world.buildings.interiors) {
    const [x, y] = roomToWorld(plan, plan.doorU, 0);
    camera.position.set(x, 1.7, -y);
    camera.rotation.set(0, 0, 0);
    world.interiors.update(0.05, camera);
    world.interiors.warm(camera);
  }
}

/** Streckenarten, die im Streifen vor der Tür bis einen Meter in den Raum liegen (Raumkoordinaten u, v). */
function blockersInCorridor(
  world: HeadlessWorld,
  plan: InteriorPlan,
  depthOut = DOOR_APPROACH,
  depthIn = 1.6,
): string[] {
  const [dx, dy] = roomToWorld(plan, plan.doorU, 0);
  const found = new Set<string>();
  world.collision.near(dx, dy, 5, (segment) => {
    const a = worldToRoom(plan, segment.ax, segment.ay);
    const b = worldToRoom(plan, segment.bx, segment.by);
    const u0 = plan.doorU - 0.6;
    const u1 = plan.doorU + 0.6;
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const steps = Math.max(1, Math.ceil(length / 0.05));
    for (let i = 0; i <= steps; i++) {
      const u = a[0] + ((b[0] - a[0]) * i) / steps;
      const v = a[1] + ((b[1] - a[1]) * i) / steps;
      if (u > u0 && u < u1 && v > -depthOut && v < depthIn) {
        found.add(segment.kind ?? (segment.ref >= 0 ? `haus${segment.ref}` : 'raum'));
        return;
      }
    }
  });
  return [...found];
}

/** Läuft vom Gehweg 2,5 m vor der Tür geradeaus hinein; liefert die erreichte Tiefe v (Meter hinter der Fassade). */
function walkIn(world: HeadlessWorld, plan: InteriorPlan): { depth: number; ground: number } {
  const [sx, sy] = roomToWorld(plan, plan.doorU, -DOOR_APPROACH);
  const body = createBody(sx, sy, world.groundAt(sx, sy));
  const yaw = Math.atan2(plan.nx, -plan.ny);
  const walls = { collision: world.collision, solids: world.solids, groundAt: world.groundAt, half: 220 };
  for (let i = 0; i < 60 * 5; i++) {
    advance(body, { forward: 1, strafe: 0, yaw, run: false, jumpPressed: false, jumpHeld: false }, walls, 1 / 60);
    const [, v] = worldToRoom(plan, body.x, body.y);
    if (v > 1.4) break;
  }
  const [, v] = worldToRoom(plan, body.x, body.y);
  return { depth: v, ground: body.foot };
}

/** Und wieder hinaus: von einem Meter im Raum bis 2,5 m vor die Tür. */
function walkOut(world: HeadlessWorld, plan: InteriorPlan): number {
  const [sx, sy] = roomToWorld(plan, plan.doorU, 1.2);
  const body = createBody(sx, sy, world.groundAt(sx, sy));
  const yaw = Math.atan2(-plan.nx, plan.ny);
  const walls = { collision: world.collision, solids: world.solids, groundAt: world.groundAt, half: 220 };
  for (let i = 0; i < 60 * 5; i++) {
    advance(body, { forward: 1, strafe: 0, yaw, run: false, jumpPressed: false, jumpHeld: false }, walls, 1 / 60);
    if (worldToRoom(plan, body.x, body.y)[1] < -2) break;
  }
  return worldToRoom(plan, body.x, body.y)[1];
}

describe('Zugang zu den Läden (Chlodwigplatz)', () => {
  let world: HeadlessWorld;
  beforeAll(() => {
    world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS);
    openAll(world);
  }, 120_000);

  it('es gibt Läden mit Innenraum, von jeder Art mindestens einen', () => {
    const plans = world.buildings.interiors;
    expect(plans.length).toBeGreaterThanOrEqual(20);
    const kinds = new Set(plans.map((plan) => plan.kind));
    expect([...kinds].sort()).toEqual(Object.keys(OPENING_HOURS).sort());
  });

  it('jede Tür liegt an einem begehbaren Gehweg', () => {
    for (const plan of world.buildings.interiors) {
      for (const d of [0.4, 1.0]) {
        const [x, y] = roomToWorld(plan, plan.doorU, -d);
        expect(world.groundAt(x, y), `${plan.key} ${plan.shopId} ${d} m vor der Tür`).toBeGreaterThan(0);
      }
    }
  });

  it('vor jeder Ladentür ist der Streifen frei (1,2 m breit, 2,5 m tief, bis 1,6 m in den Raum)', () => {
    const blocked: string[] = [];
    for (const plan of world.buildings.interiors) {
      const found = blockersInCorridor(world, plan);
      if (found.length > 0) blocked.push(`${plan.key} ${plan.shopId}: ${found.join(', ')}`);
    }
    expect(blocked).toEqual([]);
  });

  it('ein Körper mit Spielerradius kommt vom Gehweg durch die Tür bis einen Meter in den Raum', () => {
    const failed: string[] = [];
    for (const plan of world.buildings.interiors) {
      const { depth } = walkIn(world, plan);
      if (depth < 1.0) failed.push(`${plan.key} ${plan.shopId} (${plan.kind}) kam nur bis ${depth.toFixed(2)} m`);
    }
    expect(failed).toEqual([]);
  });

  it('und wieder hinaus', () => {
    const failed: string[] = [];
    for (const plan of world.buildings.interiors) {
      const v = walkOut(world, plan);
      if (v > -2) failed.push(`${plan.key} ${plan.shopId} kam nur bis v = ${v.toFixed(2)}`);
    }
    expect(failed).toEqual([]);
  });

  it('die Öffnung ist breiter als der Körper des Spielers', () => {
    for (const plan of world.buildings.interiors) expect(plan.doorWidth).toBeGreaterThan(PLAYER_RADIUS * 2 + 0.3);
  });

  it('jede Ladenart hat einen Laden, in den man wirklich hineingeht', () => {
    const byKind = new Map<InteriorKind, InteriorPlan>();
    for (const plan of world.buildings.interiors) if (!byKind.has(plan.kind)) byKind.set(plan.kind, plan);
    for (const [kind, plan] of byKind) {
      const { depth } = walkIn(world, plan);
      expect(depth, `${kind} (${plan.key})`).toBeGreaterThanOrEqual(1.0);
    }
  });
});

describe('ohne die Regel für Türzonen wäre der Test scharf', () => {
  it('ohne Türzonen sind mehrere Läden zugestellt', () => {
    const before = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS, { doorZones: false });
    openAll(before);
    const blocked = before.buildings.interiors.filter((plan) => blockersInCorridor(before, plan).length > 0);
    expect(blocked.length).toBeGreaterThanOrEqual(5);
  }, 120_000);
});
