// Blick der Figur: wohin der Kopf sich dreht, um ein Ziel anzusehen. Reine Rechnung im Raum der Figur (x zu ihrer linken
// Seite, y nach oben, z nach vorn), damit sie sich ohne Browser prüfen lässt.

export interface Gaze {
  /** Drehung um die Hochachse, positiv zur linken Seite der Figur (Bogenmaß). */
  yaw: number;
  /** Neigung, positiv nach unten (Bogenmaß). */
  pitch: number;
}

type Point = { readonly x: number; readonly y: number; readonly z: number };

/** Wie weit sich der Kopf höchstens zum Ziel dreht (Bogenmaß): Wer weiter seitlich oder hinten steht, wird nicht angesehen. */
export const GAZE_YAW_LIMIT = 1.3;
/** Nach oben und unten sieht man weniger weit als zur Seite. */
export const GAZE_PITCH_UP = 0.45;
export const GAZE_PITCH_DOWN = 0.55;
/** Näher als das (Meter, waagerecht) schaut die Figur nicht mehr hin: Der Winkel wäre unruhig und der Blick sinnlos. */
export const GAZE_MIN_DISTANCE = 0.25;

/** Blickrichtung vom Kopf (`head`) zum Ziel (`target`) oder null, wenn das Ziel zu nah oder zu weit seitlich/hinten liegt. */
export function gazeAt(head: Point, target: Point): Gaze | null {
  const dx = target.x - head.x;
  const dy = target.y - head.y;
  const dz = target.z - head.z;
  const flat = Math.hypot(dx, dz);
  if (flat < GAZE_MIN_DISTANCE) return null;
  const yaw = Math.atan2(dx, dz);
  if (Math.abs(yaw) > GAZE_YAW_LIMIT) return null;
  const pitch = Math.atan2(-dy, flat);
  return { yaw, pitch: Math.min(GAZE_PITCH_DOWN, Math.max(-GAZE_PITCH_UP, pitch)) };
}
