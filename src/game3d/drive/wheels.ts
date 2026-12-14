// Einschlag der Räder (reine Mathematik, getestet): Ackermann für die beiden Vorderräder, Drehwinkel je Rad. Die Matrizen
// der Räder im Bild stehen in `world/wheelRig.ts`, das Auto des Spielers setzt sie in `carView.ts`.
//
// Achsen im Modell wie bei den Fahrzeugen: +X nach vorn, +Y nach oben, Seitenachse Z (links liegt bei −Z). Ein Rad rollt
// vorwärts, wenn es um −Z dreht.

import { ackermann } from '../world/wheelRig';
import type { CarSpec } from './model';

export interface WheelSlot {
  /** Lage am Fahrzeug (Meter, Modellkoordinaten: x nach vorn, z zur Seite, links negativ) und Radius. */
  x: number;
  z: number;
  radius: number;
  /** Vorderrad (schlägt ein) und Seite. */
  front: boolean;
  left: boolean;
}

/** Wo die Räder sitzen: vier beim Auto, zwei bei Rad und Roller (Vorder- und Hinterrad in der Mitte). */
export function wheelLayout(spec: CarSpec): WheelSlot[] {
  const a = spec.wheelbase / 2;
  if (spec.twoWheeled) {
    return [
      { x: a, z: 0, radius: spec.wheelRadius, front: true, left: false },
      { x: -a, z: 0, radius: spec.wheelRadius, front: false, left: false },
    ];
  }
  const b = spec.track / 2;
  return [
    { x: a, z: -b, radius: spec.wheelRadius, front: true, left: true },
    { x: a, z: b, radius: spec.wheelRadius, front: true, left: false },
    { x: -a, z: -b, radius: spec.wheelRadius, front: false, left: true },
    { x: -a, z: b, radius: spec.wheelRadius, front: false, left: false },
  ];
}

export { ackermann };

export interface WheelAngles {
  /** Einschlag um die Hochachse (Bogenmaß, links positiv) und Drehwinkel um die Achse (wächst beim Vorwärtsfahren). */
  steer: number;
  spin: number;
}

/** Einschlag und Drehwinkel für jedes Rad des Layouts. `spin` ist der Winkel des Fahrzeugs (zurückgelegte Strecke / Radius). */
export function wheelAngles(spec: CarSpec, layout: readonly WheelSlot[], steer: number, spin: number): WheelAngles[] {
  const [left, right] = ackermann(steer, spec.wheelbase, spec.track);
  return layout.map((slot) => ({
    steer: !slot.front ? 0 : spec.twoWheeled ? steer : slot.left ? left : right,
    // Der Drehwinkel gehört zum Radradius des Modells; ein Rad mit anderem Radius dreht sich entsprechend langsamer oder schneller.
    spin: spin * (spec.wheelRadius / slot.radius),
  }));
}
