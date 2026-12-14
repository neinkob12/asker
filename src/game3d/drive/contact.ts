// Wo ein Rad den Boden berührt (reine Rechnung, getestet in contact.test.ts): die eine Bodenhöhen-Funktion für alle
// Fahrzeuge des Spielers. Ein Rad ist kein Punkt: Rollt es auf eine Kante zu (Bordstein), stützt es sich schon auf der Kante
// ab, bevor die Achse darüber ist, und die Achse steigt auf dem Bogen des Rades mit. Die Unterkante liegt also immer auf dem
// Boden unter dem jeweiligen Rad, nie darin und nie darüber.

/** Bodenhöhe an einem Ort (Daten-Koordinaten: x nach Osten, y nach Norden). */
export type GroundFn = (x: number, y: number) => number;

/** Wie viele Stellen am Radumfang geprüft werden (je Seite vom Aufstandspunkt). */
const SAMPLES = 6;
/** Ab diesem Sprung (Meter) zwischen zwei Proben liegt eine Kante dazwischen, die genauer gesucht wird. */
const JUMP = 0.012;
/** Schritte der Suche nach der Kante (Halbieren): so fein wie ein halber Millimeter. */
const REFINE = 7;

/**
 * Höhe der Radunterkante über null, wenn die Radmitte bei (x, y) liegt und das Rad in Richtung `heading` rollt:
 * die größte Höhe, die der untere Bogen des Rades (Radius `radius`) irgendwo vor, unter oder hinter der Achse braucht.
 * An einer senkrechten Kante (Bordstein, Bahnsteig) liegt der höchste Punkt genau an der Kante, nicht an einer Probe:
 * Springt der Boden zwischen zwei Proben nach oben, wird die Kante durch Halbieren gesucht (sonst sank das Rad an einer
 * Kante um bis zu 5 cm ein).
 */
export function wheelBottom(ground: GroundFn, x: number, y: number, heading: number, radius: number): number {
  const c = Math.cos(heading);
  const s = Math.sin(heading);
  let bottom = ground(x, y);
  if (radius <= 0) return bottom;
  const lift = (dx: number) => Math.sqrt(Math.max(0, radius * radius - dx * dx)) - radius;
  for (const side of [1, -1]) {
    const at = (dx: number) => ground(x + side * c * dx, y + side * s * dx);
    let before = ground(x, y);
    let beforeDx = 0;
    for (let i = 1; i <= SAMPLES; i++) {
      const dx = (i / SAMPLES) * radius;
      const here = at(dx);
      bottom = Math.max(bottom, here + lift(dx));
      if (here - before > JUMP) {
        // Die höhere Fläche beginnt irgendwo zwischen den beiden Proben: ihre innerste Stelle trägt das Rad.
        let lo = beforeDx;
        let hi = dx;
        const mid = (before + here) / 2;
        for (let k = 0; k < REFINE; k++) {
          const m = (lo + hi) / 2;
          if (at(m) > mid) hi = m;
          else lo = m;
        }
        bottom = Math.max(bottom, at(hi) + lift(hi));
      }
      before = here;
      beforeDx = dx;
    }
  }
  return bottom;
}
