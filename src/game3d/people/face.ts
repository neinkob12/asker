// Leben im Gesicht der Figur aus dem Code: Blinzeln und Mundbewegung beim Reden. Reine Rechnung ohne Browser; die Figur
// wählt danach nur eines der vier Bilder der Kopfvorderseite (paintFace.ts) und tauscht dessen Bildkoordinaten.

import type { FrameName } from './paintFace';

export interface FaceDriver {
  /**
   * Ein Bild weiter. `talking` (0 bis 1) sagt, wie sehr die Figur gerade redet; ab 0,5 bewegt sich der Mund.
   * Liefert das Bild der Kopfvorderseite, das jetzt zu sehen ist.
   */
  update(dt: number, talking: number): FrameName;
}

/** Wie lange ein Lidschlag dauert (Sekunden). */
export const BLINK_SECONDS = 0.13;

/** Mundstellung beim Reden zur Zeit `t` (Sekunden): grob fünf Silben pro Sekunde, jede ein anderes Maß, mit Pausen. */
export function mouthFrame(t: number): FrameName {
  // Zwei Schwingungen übereinander, damit es nicht wie ein Takt klingt; die langsame macht Atempausen.
  const syllable = Math.sin(t * 11.3) * 0.8 + Math.sin(t * 4.7 + 1.3) * 0.55;
  const breath = Math.sin(t * 1.1 + 0.4);
  if (breath < -0.7) return 'rest';
  if (syllable > 0.55) return 'wide';
  if (syllable > -0.15) return 'half';
  return 'rest';
}

export function createFaceDriver(rng: () => number): FaceDriver {
  let untilBlink = 0.8 + rng() * 3.2;
  let closedFor = 0;
  let speech = rng() * 10;
  return {
    update(dt, talking): FrameName {
      dt = Math.min(dt, 0.1);
      if (closedFor > 0) closedFor -= dt;
      untilBlink -= dt;
      if (untilBlink <= 0) {
        closedFor = BLINK_SECONDS;
        // Manchmal blinzelt man zweimal kurz hintereinander.
        untilBlink = rng() < 0.18 ? 0.25 : 2.2 + rng() * 4.5;
      }
      if (closedFor > 0) return 'blink';
      if (talking > 0.5) {
        speech += dt;
        return mouthFrame(speech);
      }
      return 'rest';
    },
  };
}
