// Wo ein Rad den Boden berührt (reine Rechnung, getestet in contact.test.ts): die eine Bodenhöhen-Funktion für alle
// Fahrzeuge des Spielers. Ein Rad ist kein Punkt: Rollt es auf eine Kante zu (Bordstein), stützt es sich schon auf der Kante
// ab, bevor die Achse darüber ist, und die Achse steigt auf dem Bogen des Rades mit. Die Unterkante liegt also immer auf dem
// Boden unter dem jeweiligen Rad, nie darin und nie darüber.

/** Bodenhöhe an einem Ort (Daten-Koordinaten: x nach Osten, y nach Norden). */
export type GroundFn = (x: number, y: number) => number;

/** Wie viele Stellen am Radumfang geprüft werden (je Seite vom Aufstandspunkt). */
const SAMPLES = 4;

/**
 * Höhe der Radunterkante über null, wenn die Radmitte bei (x, y) liegt und das Rad in Richtung `heading` rollt:
 * die größte Höhe, die der untere Bogen des Rades (Radius `radius`) irgendwo vor, unter oder hinter der Achse braucht.
 */
export function wheelBottom(ground: GroundFn, x: number, y: number, heading: number, radius: number): number {
  const c = Math.cos(heading);
  const s = Math.sin(heading);
  let bottom = ground(x, y);
  if (radius <= 0) return bottom;
  for (let i = 1; i <= SAMPLES; i++) {
    const dx = (i / SAMPLES) * radius;
    const lift = Math.sqrt(radius * radius - dx * dx) - radius;
    bottom = Math.max(bottom, ground(x + c * dx, y + s * dx) + lift, ground(x - c * dx, y - s * dx) + lift);
  }
  return bottom;
}
