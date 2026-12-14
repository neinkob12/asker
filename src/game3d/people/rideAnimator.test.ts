import { Object3D, Quaternion, Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { type BodyPose, standardDims } from './ragdoll';
import { createRideAnimator, MOUNT_SECONDS, placeRider } from './rideAnimator';
import { GEAR_RATIO } from './ridePose';
import type { Figure } from './types';

/** Eine Figur ohne Netz: nur der Kampf-Anschluss, an den der Animator die Haltung legt. */
function fakeFigure(): { figure: Figure; poses: Array<{ pose: BodyPose | null; weight?: number }> } {
  const poses: Array<{ pose: BodyPose | null; weight?: number }> = [];
  const figure = {
    fight: {
      dims: () => standardDims(),
      setPose: (pose: BodyPose | null, weight?: number) => poses.push({ pose, weight }),
    },
  } as unknown as Figure;
  return { figure, poses };
}

const WHEEL = 0.34;

describe('Fahrer-Animator', () => {
  it('dreht die Kurbel mit der Strecke (Übersetzung) und tritt nur mit Gas', () => {
    const { figure } = fakeFigure();
    const a = createRideAnimator(figure, 'bike');
    let spin = 0;
    const speed = 5;
    for (let i = 0; i < 120; i++) {
      spin += (speed / WHEEL) * (1 / 60);
      a.update({ dt: 1 / 60, speed, roll: 0, steer: 0, spin, throttle: 1 });
    }
    // Nach 2 s und 10 m: Kurbelumdrehungen = Raddrehungen / Übersetzung, die Kurbel dreht rückwärts im Winkelsinn.
    const turns = Math.abs(a.crank) / (Math.PI * 2);
    expect(turns).toBeCloseTo(10 / (Math.PI * 2 * WHEEL) / GEAR_RATIO, 1);
    expect(a.crank).toBeLessThan(0);
    // Ohne Gas gleitet sie in die Waagerechte (Vielfaches von π) und bleibt dort.
    for (let i = 0; i < 240; i++) {
      spin += (speed / WHEEL) * (1 / 60);
      a.update({ dt: 1 / 60, speed, roll: 0, steer: 0, spin, throttle: 0 });
    }
    expect(Math.abs(a.crank / Math.PI - Math.round(a.crank / Math.PI))).toBeLessThan(0.02);
  });

  it('steigt in einer halben Sekunde auf und ab', () => {
    const { figure, poses } = fakeFigure();
    const a = createRideAnimator(figure, 'bike', { mounted: false });
    a.update({ dt: 0.1, speed: 0, roll: 0, steer: 0 });
    expect(a.mounted).toBe(0);
    a.mount(true);
    const frames = Math.round(MOUNT_SECONDS / 0.05);
    for (let i = 0; i < frames - 1; i++) a.update({ dt: 0.05, speed: 0, roll: 0, steer: 0 });
    expect(a.mounted).toBeGreaterThan(0.8);
    expect(a.mounted).toBeLessThan(1);
    // Neben dem Rad (links = −z), mit Hüpfer, bis er sitzt.
    expect(a.offset.z).toBeLessThan(0);
    a.update({ dt: 0.05, speed: 0, roll: 0, steer: 0 });
    expect(a.mounted).toBeCloseTo(1, 6);
    expect(a.offset.z).toBeCloseTo(0, 6);
    // Das Gewicht der Haltung steigt mit dem Aufsteigen.
    const weights = poses.map((p) => p.weight ?? 1);
    expect(weights[weights.length - 1]).toBeCloseTo(1, 6);
    expect(Math.min(...weights)).toBeLessThan(0.1);
  });

  it('stößt sich auf dem Roller ab, bis er schnell genug ist', () => {
    const { figure } = fakeFigure();
    const a = createRideAnimator(figure, 'escooter');
    // Anfahren: der Fuß hebt vom Brett ab.
    let lifted = false;
    for (let i = 0; i < 90; i++) {
      const s = a.update({ dt: 1 / 60, speed: 1 + i * 0.01, roll: 0, steer: 0, throttle: 1 });
      if (s && s.targets.ballR[1] > 0.2) lifted = true;
    }
    expect(lifted).toBe(true);
    // Reisetempo: kein Abstoßen mehr, nach dem letzten Tritt steht der Fuß wieder auf dem Brett.
    let last = a.update({ dt: 1 / 60, speed: 6, roll: 0, steer: 0, throttle: 1 });
    for (let i = 0; i < 120; i++) last = a.update({ dt: 1 / 60, speed: 6, roll: 0, steer: 0, throttle: 1 });
    expect(last?.targets.ballR[1]).toBeCloseTo(0.164, 2);
  });

  it('stellt im Stand den Fuß auf den Boden und neigt das Rad dazu', () => {
    const { figure } = fakeFigure();
    const a = createRideAnimator(figure, 'bike');
    for (let i = 0; i < 90; i++) a.update({ dt: 1 / 60, speed: 0, roll: 0, steer: 0, throttle: 0 });
    expect(a.standLean).toBeGreaterThan(0.15);
    for (let i = 0; i < 90; i++) a.update({ dt: 1 / 60, speed: 6, roll: 0, steer: 0, throttle: 1 });
    expect(a.standLean).toBeLessThan(0.01);
  });

  it('stellt die Figur mit einer Vierteldrehung ans Fahrzeug', () => {
    const o = new Object3D();
    placeRider(o, { x: 1, y: 0, z: -2 }, 0, 0, 0, { x: 0, y: 0, z: 0 });
    // Kurs 0 = nach Osten (+x der Szene): die Figur schaut mit +z in diese Richtung.
    const forward = new Vector3(0, 0, 1).applyQuaternion(o.quaternion);
    expect(forward.x).toBeCloseTo(1, 6);
    expect(forward.z).toBeCloseTo(0, 6);
    expect(o.quaternion.angleTo(new Quaternion())).toBeGreaterThan(1);
    // Versatz links vom Fahrzeug (z negativ im Raum des Fahrzeugs = links) liegt bei Kurs 0 auf −z der Szene.
    placeRider(o, { x: 0, y: 0, z: 0 }, 0, 0, 0, { x: 0, y: 0, z: -0.5 });
    expect(o.position.z).toBeCloseTo(-0.5, 6);
  });
});
