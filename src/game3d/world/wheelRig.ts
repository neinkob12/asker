// Räder und Gabel am Fahrzeug im Bild (reine Mathematik mit three-Matrizen, getestet): Autos haben ihre Räder an der Achse
// auf dem Boden (die Karosserie federt, nickt und rollt darüber), Zweiräder lehnen sich mit dem Rahmen in die Kurve und
// lenken mit Gabel, Lenker und Vorderrad. Modelle: `vehicleWheels`, `vehicleSteer` in vehicles.ts.

import { Matrix4 } from 'three';
import {
  steerMatrix,
  vehicleForkGeometry,
  vehicleSteer,
  vehicleWheelGeometry,
  vehicleWheels,
  type WheelSpec,
  wheelMatrix,
} from './vehicles';

/** Bodenhöhe an einem Ort in Szenenkoordinaten-Daten (x, y wie in den Daten, y = −z der Szene). */
export type WheelGround = (x: number, y: number) => number;

/** Drehwinkel (Bogenmaß, vorwärts rollen = negativ) für eine gefahrene Strecke, in Metern, bei Radradius `radius`. */
export function rollAngle(distance: number, radius: number): number {
  return -distance / Math.max(0.05, radius);
}

/**
 * Einschlag der beiden Vorderräder bei Lenkwinkel `steer` (Bogenmaß, links positiv) nach Ackermann: Das kurveninnere
 * Rad schlägt weiter ein als das äußere. Rückgabe: [links, rechts].
 */
export function ackermann(steer: number, wheelbase: number, track: number): [number, number] {
  if (Math.abs(steer) < 1e-6) return [0, 0];
  const radius = wheelbase / Math.tan(Math.abs(steer));
  const inner = Math.atan(wheelbase / Math.max(1e-3, radius - track / 2));
  const outer = Math.atan(wheelbase / (radius + track / 2));
  return steer > 0 ? [inner, outer] : [-outer, -inner];
}

/** Einschlag der Vorderräder aus der Krümmung der Bahn (1/m, links positiv) und dem Radstand, begrenzt auf `limit`. */
export function steerFromCurvature(kappa: number, wheelbase: number, limit = 0.6): number {
  return Math.max(-limit, Math.min(limit, Math.atan(kappa * wheelbase)));
}

/**
 * Matrix eines Autorads, das an der Achse auf dem Boden hängt: `yaw` ist die Matrix des Fahrzeugs nur mit Gier (ohne Rollen
 * und Nicken), `ground` die Bodenhöhe. Die Radunterkante liegt dann genau auf dem Boden, egal wie die Karosserie geneigt ist.
 */
export function axleMatrix(
  wheel: WheelSpec,
  yaw: Matrix4,
  spin: number,
  steer: number,
  out: Matrix4,
  ground: WheelGround,
): Matrix4 {
  out.multiplyMatrices(yaw, wheelMatrix(wheel, spin, steer, scratch));
  const e = out.elements;
  e[13] = ground(e[12], -e[14]) + wheel.y;
  return out;
}

const scratch = new Matrix4();
const fork = new Matrix4();

/** Matrizen eines Zweirads: Rahmen mit Hinterrad, Vorderrad und Gabel mit Lenker lenken um die Achse des Steuerrohrs. */
export function bikeMatrices(
  model: string,
  body: Matrix4,
  spin: number,
  steer: number,
  out: { front: Matrix4; rear: Matrix4; fork: Matrix4 },
): void {
  const wheels = vehicleWheels(model);
  const spec = vehicleSteer(model);
  const front = wheels.find((w) => w.steer);
  const rear = wheels.find((w) => !w.steer);
  if (spec) steerMatrix(spec, steer, fork);
  else fork.identity();
  out.fork.multiplyMatrices(body, fork);
  if (front) out.front.multiplyMatrices(out.fork, wheelMatrix({ ...front, steer: false }, spin, 0, scratch));
  if (rear) out.rear.multiplyMatrices(body, wheelMatrix(rear, spin, 0, scratch));
}

/** Geometrie eines Rads des Modells (alle Räder eines Modells sind gleich) und der Gabel (nur Zweirad). */
export function wheelGeometries(model: string) {
  const wheels = vehicleWheels(model);
  if (wheels.length === 0) return null;
  return {
    wheel: vehicleWheelGeometry(model, wheels[0].id),
    fork: vehicleForkGeometry(model),
    count: wheels.length,
    radius: wheels[0].r,
    twoWheeled: vehicleSteer(model) !== null,
  };
}
