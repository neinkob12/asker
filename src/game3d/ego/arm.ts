// Rechnung für einen Arm in Ego-Sicht: Zwei Knochen (Oberarm, Unterarm) laufen von der Schulter zum Handgelenk. Der
// Ellbogen weicht dabei in Richtung eines Hinweises aus (zum Körper hin unten und außen), so wie ein echter Arm.
// Dazu der Rahmen der Hand aus Fingerrichtung und Handfläche.

import { Vector3 } from 'three';

export interface ArmSolution {
  elbow: Vector3;
  /** Das Handgelenk, falls das Ziel zu weit weg war: auf der Linie zum Ziel, so weit der Arm reicht. */
  wrist: Vector3;
  /** Wie weit der Arm gestreckt ist: 0 = ganz angewinkelt, 1 = gestreckt. */
  stretch: number;
}

const toward = new Vector3();
const side = new Vector3();

/**
 * Löst Schulter → Ellbogen → Handgelenk. `pole` ist die Richtung, in die der Ellbogen ausweichen soll (muss nicht
 * senkrecht zur Linie stehen). Ist das Ziel unerreichbar, streckt sich der Arm in dessen Richtung.
 */
export function solveArm(
  shoulder: Vector3,
  target: Vector3,
  pole: Vector3,
  upper: number,
  lower: number,
  out: ArmSolution = { elbow: new Vector3(), wrist: new Vector3(), stretch: 0 },
): ArmSolution {
  toward.subVectors(target, shoulder);
  const raw = toward.length();
  const longest = upper + lower - 1e-4;
  const shortest = Math.abs(upper - lower) + 1e-3;
  const dist = Math.min(longest, Math.max(shortest, raw));
  if (raw < 1e-6) toward.set(0, 0, -1);
  else toward.divideScalar(raw);
  out.wrist.copy(shoulder).addScaledVector(toward, dist);
  // Ellbogen: auf der Linie um a, seitlich um h.
  const a = (upper * upper - lower * lower + dist * dist) / (2 * dist);
  const h = Math.sqrt(Math.max(0, upper * upper - a * a));
  side.copy(pole).addScaledVector(toward, -pole.dot(toward));
  if (side.lengthSq() < 1e-8) {
    // Hinweis läuft entlang des Arms: irgendeine Senkrechte nehmen.
    side.set(0, 1, 0).addScaledVector(toward, -toward.y);
    if (side.lengthSq() < 1e-8) side.set(1, 0, 0);
  }
  side.normalize();
  out.elbow.copy(shoulder).addScaledVector(toward, a).addScaledVector(side, h);
  out.stretch = (dist - shortest) / (longest - shortest);
  return out;
}

export interface HandFrame {
  /** Quer über die Hand (x der Hand): bei der rechten Hand zeigt es zum kleinen Finger, bei der linken zum Daumen. */
  across: Vector3;
  /** Auf dem Handrücken senkrecht nach außen (y der Hand), gegenüber der Handfläche. */
  dorsal: Vector3;
  /** Vom Fingeransatz zum Handgelenk (z der Hand); die Finger zeigen nach −z. */
  back: Vector3;
}

const UP = new Vector3(0, 1, 0);
const FORWARD = new Vector3(0, 0, -1);

/**
 * Rahmen der Hand: Die Finger zeigen nach `aim`, die Handfläche nach `palm` (muss nicht senkrecht dazu stehen). Das ist
 * ein rechtshändiger Rahmen (across × dorsal = back); der Daumen der rechten Hand liegt auf −across, der der linken auf
 * +across. Zeigt die Handfläche dem Betrachter zu, liegt der Daumen der rechten Hand also rechts.
 */
export function handFrame(
  aim: Vector3,
  palm: Vector3,
  out: HandFrame = { across: new Vector3(), dorsal: new Vector3(), back: new Vector3() },
): HandFrame {
  out.back.copy(aim).negate();
  out.dorsal.copy(palm).negate().addScaledVector(aim, palm.dot(aim));
  // Handfläche und Finger in einer Linie: dann bleibt der Handrücken oben, bei senkrechten Fingern vorn.
  if (out.dorsal.lengthSq() < 1e-6) {
    const reference = Math.abs(aim.y) < 0.85 ? UP : FORWARD;
    out.dorsal.copy(reference).addScaledVector(aim, -reference.dot(aim));
  }
  out.dorsal.normalize();
  out.across.crossVectors(out.dorsal, out.back);
  return out;
}
