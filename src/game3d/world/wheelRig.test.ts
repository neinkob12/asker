import { Euler, Matrix4, Quaternion, Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import { vehicleWheels } from './vehicles';
import { axleMatrix, bikeMatrices, rollAngle, steerFromCurvature } from './wheelRig';

const yawMatrix = (x: number, y: number, yaw: number) =>
  new Matrix4().compose(
    new Vector3(x, 0, -y),
    new Quaternion().setFromEuler(new Euler(0, yaw, 0, 'YZX')),
    new Vector3(1, 1, 1),
  );

describe('Räder am Fahrzeug', () => {
  it('Radunterkante liegt auf dem Boden, auch an Steigung und Bordstein', () => {
    const slope = (x: number, y: number) => 0.05 * x + 0.02 * y + (x > 3 ? 0.14 : 0);
    for (const model of ['klein', 'suv', 'van']) {
      for (const wheel of vehicleWheels(model)) {
        const out = new Matrix4();
        axleMatrix(wheel, yawMatrix(1.5, 2, 0.7), 1.3, wheel.steer ? 0.3 : 0, out, slope);
        const e = out.elements;
        // Unterkante = Mitte − Radius; der Boden unter der Mitte.
        expect(e[13] - wheel.r).toBeCloseTo(slope(e[12], -e[14]), 6);
      }
    }
  });

  it('rollen vorwärts ist negativ, einschlagen nach links dreht die Vorderräder nach links', () => {
    expect(rollAngle(2, 0.5)).toBeCloseTo(-4, 6);
    const front = vehicleWheels('klein').find((w) => w.steer && w.side === 'l');
    if (!front) throw new Error('Vorderrad fehlt');
    const out = new Matrix4();
    axleMatrix(front, yawMatrix(0, 0, 0), 0, 0.4, out, () => 0);
    // Die Vorwärtsrichtung (+x) des Rads zeigt nach links = −z der Szene.
    const forward = new Vector3(1, 0, 0).transformDirection(out);
    expect(forward.z).toBeLessThan(-0.3);
    expect(forward.x).toBeGreaterThan(0.8);
  });

  it('Einschlag aus der Krümmung, begrenzt', () => {
    expect(steerFromCurvature(0, 2.5)).toBe(0);
    expect(steerFromCurvature(0.1, 2.5)).toBeCloseTo(Math.atan(0.25), 6);
    expect(steerFromCurvature(5, 2.5)).toBeLessThanOrEqual(0.6);
    expect(steerFromCurvature(-0.1, 2.5)).toBeLessThan(0);
  });

  it('Zweirad: beide Räder berühren den Boden, auch geneigt in die Kurve; Vorderrad lenkt mit der Gabel', () => {
    for (const model of ['bike', 'escooter']) {
      const body = new Matrix4().compose(
        new Vector3(0, 0, 0),
        new Quaternion().setFromEuler(new Euler(0.25, 0.4, 0, 'YZX')),
        new Vector3(1, 1, 1),
      );
      const m = { front: new Matrix4(), rear: new Matrix4(), fork: new Matrix4() };
      bikeMatrices(model, body, 0.7, 0, m);
      const [front, rear] = [vehicleWheels(model).find((w) => w.steer), vehicleWheels(model).find((w) => !w.steer)];
      if (!front || !rear) throw new Error('Räder fehlen');
      // Aufstandspunkt (unterster Punkt im Rahmen) bleibt in der Rollebene auf dem Boden.
      for (const [wheel, matrix] of [
        [front, m.front],
        [rear, m.rear],
      ] as const) {
        const centre = new Vector3(0, 0, 0).applyMatrix4(matrix);
        const down = new Vector3(0, -wheel.r, 0).applyMatrix4(new Matrix4().extractRotation(body));
        expect(centre.y + down.y).toBeCloseTo(0, 1);
      }
      const axle = new Vector3(0, 0, 1).transformDirection(m.front);
      bikeMatrices(model, body, 0.7, 0.3, m);
      // Die Achse des Vorderrads dreht sich mit der Gabel.
      expect(new Vector3(0, 0, 1).transformDirection(m.front).angleTo(axle)).toBeGreaterThan(0.2);
      // Hinterrad bleibt am Rahmen.
      const rearStill = new Vector3(0, 0, 0).applyMatrix4(m.rear);
      bikeMatrices(model, body, 0.7, 0, m);
      expect(new Vector3(0, 0, 0).applyMatrix4(m.rear).distanceTo(rearStill)).toBeLessThan(1e-6);
    }
  });
});
