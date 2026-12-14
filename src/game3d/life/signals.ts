// Ampeln aus Sicht der Fußgänger: Darf man hier über die Fahrbahn? Die Ampeln sind die des Verkehrs (lanes.ts); für den
// Übergang zählt die Gruppe der Spuren, die parallel zur Fahrbahn verlaufen: Haben die Autos Rot, haben die Fußgänger
// Grün. Reine Rechnung ohne three.js.

import { LIGHT_CYCLE, lightColor, type TrafficLight } from './lanes';

export interface CrossingSignal {
  /** Der Übergang ist frei. */
  go: boolean;
  /** Sekunden bis zur nächsten Freigabe (0, wenn frei). */
  wait: number;
}

/** Wie weit eine Ampel von einem Übergang entfernt stehen darf, um ihn zu regeln (Meter). */
export const SIGNAL_REACH = 30;
/** Rot für die Autos muss so lange schon laufen, und so lange noch bleiben, damit man losgeht (Sekunden). */
export const RED_SETTLE = 1.2;
export const RED_NEEDED = 4.5;

/**
 * Rechnet für einen Übergang bei (x, y), dessen Fahrbahn in Richtung (tx, ty) verläuft, ob man gehen darf. null, wenn
 * dort keine Ampel gilt (Zebrastreifen ohne Ampel: dort schaut man auf den Verkehr).
 */
export function createCrossingSignals(
  lights: readonly TrafficLight[],
): (x: number, y: number, tx: number, ty: number, time: number) => CrossingSignal | null {
  return (x, y, tx, ty, time) => {
    let best: TrafficLight | null = null;
    let bestD = SIGNAL_REACH;
    for (const light of lights) {
      const d = Math.hypot(light.x - x, light.y - y);
      if (d < bestD) {
        bestD = d;
        best = light;
      }
    }
    if (!best) return null;
    const stop = best.stops.find((s) => Math.abs(s.dx * tx + s.dy * ty) > 0.7);
    if (!stop) return null;
    const redAt = (t: number) => lightColor(t, (best as TrafficLight).offset, stop.group) === 'red';
    if (!redAt(time)) {
      // Bis zum nächsten Rot (in halben Sekunden gesucht).
      let wait = 0;
      while (wait < LIGHT_CYCLE && !redAt(time + wait)) wait += 0.5;
      return { go: false, wait: wait + RED_SETTLE };
    }
    let elapsed = 0;
    while (elapsed < LIGHT_CYCLE && redAt(time - elapsed - 0.5)) elapsed += 0.5;
    let left = 0;
    while (left < LIGHT_CYCLE && redAt(time + left + 0.5)) left += 0.5;
    if (elapsed >= RED_SETTLE && left >= RED_NEEDED) return { go: true, wait: 0 };
    // Rot hat gerade erst begonnen: kurz warten; ist es fast vorbei: auf das nächste Rot.
    if (elapsed < RED_SETTLE) return { go: false, wait: RED_SETTLE - elapsed };
    return { go: false, wait: left + LIGHT_CYCLE / 2 };
  };
}
