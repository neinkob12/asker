// Räder drehen und einschlagen (reine Mathematik, getestet). Die Fahrzeugmodelle haben ihre Räder heute fest in der
// Karosserie; sobald der Lader sie als eigene Teile liefert (eine Liste von Rad-Objekten mit Lage am Fahrzeug), setzt
// `applyWheels` Einschlag und Drehwinkel jedes Rades. Bis dahin ist es abgeschaltet (`CarView.setWheels(null)`).
//
// Achsen im Modell wie bei den Fahrzeugen: +X nach vorn, +Y nach oben, Seitenachse Z (links liegt bei −Z). Ein Rad rollt
// vorwärts, wenn es um −Z dreht.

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

/** Ein Rad im Bild: ein Objekt mit Euler-Drehung (z. B. `Object3D`) und seinem Platz am Fahrzeug. */
export interface WheelHandle {
  object: { rotation: { set(x: number, y: number, z: number, order?: string): unknown } };
  slot: WheelSlot;
}

/** Setzt Einschlag und Drehung auf die Räder (Reihenfolge Y dann Z: erst einschlagen, dann um die Achse drehen). */
export function applyWheels(spec: CarSpec, handles: readonly WheelHandle[], steer: number, spin: number): void {
  const angles = wheelAngles(
    spec,
    handles.map((h) => h.slot),
    steer,
    spin,
  );
  handles.forEach((handle, i) => {
    handle.object.rotation.set(0, angles[i].steer, -angles[i].spin, 'YZX');
  });
}
