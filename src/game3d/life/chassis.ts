// Weiche Fahrzeugbewegung für das Bild (reine Mathematik, getestet): Die Simulation rechnet in festen Schritten und
// liefert Punkte auf einem Linienzug mit Knicken. Hier wird daraus (1) eine Lage zwischen zwei Schritten (Interpolation),
// (2) eine Fahrtrichtung wie bei einem Fahrzeug mit Achsabstand (die Hinterachse folgt der Vorderachse, Kurven werden
// zu Bögen statt Knicken) und (3) leichte Neigung beim Bremsen, Anfahren und Kurvenfahren.

export interface Chassis {
  /** Vorderachse (interpolierter Punkt der Simulation) und Hinterachse (folgt). */
  fx: number;
  fy: number;
  rx: number;
  ry: number;
  /** Fahrtrichtung (Einheitsvektor, von hinten nach vorn) und Winkel in Daten-Koordinaten. */
  hx: number;
  hy: number;
  yaw: number;
  /** Gedrehtes Tempo der Richtung (rad/s), geglättet. */
  yawRate: number;
  roll: number;
  pitch: number;
  /** Wie weit die Lage über dem Boden liegt (weich nachgeführt). */
  lift: number;
}

export function createChassis(x: number, y: number, dx: number, dy: number, wheelbase: number): Chassis {
  return {
    fx: x,
    fy: y,
    rx: x - dx * wheelbase,
    ry: y - dy * wheelbase,
    hx: dx,
    hy: dy,
    yaw: Math.atan2(dy, dx),
    yawRate: 0,
    roll: 0,
    pitch: 0,
    lift: 0,
  };
}

/** Lage zwischen zwei Schritten (alpha 0 = vorher, 1 = jetzt).  */
export function lerpStep(prev: number, cur: number, alpha: number): number {
  return prev + (cur - prev) * Math.max(0, Math.min(1, alpha));
}

/** Engster Bogen, den die Karosserie fährt (Meter): begrenzt, wie schnell sich die Richtung pro Meter Fahrt ändert. */
export const MIN_TURN_RADIUS = 1.8;

/**
 * Zieht die Hinterachse hinter die Vorderachse (Abstand bleibt `wheelbase`) und rechnet die Richtung. Die Richtung
 * dreht sich höchstens um (gefahrene Strecke / MIN_TURN_RADIUS): Im Stand dreht sich nichts, an einem Knick im Weg
 * wird ein Bogen. Gibt es einen Sprung (Vorderachse weit weg), steht das Fahrzeug sofort wieder gerade hinter ihr.
 */
export function followRear(c: Chassis, fx: number, fy: number, wheelbase: number, dirX: number, dirY: number): void {
  const moved = Math.hypot(fx - c.fx, fy - c.fy);
  c.fx = fx;
  c.fy = fy;
  if (moved > 4 * wheelbase + 2) {
    c.hx = dirX;
    c.hy = dirY;
  } else {
    let vx = fx - c.rx;
    let vy = fy - c.ry;
    const len = Math.hypot(vx, vy);
    if (len < 1e-4) {
      vx = dirX;
      vy = dirY;
    } else {
      vx /= len;
      vy /= len;
    }
    const delta = turnToward(Math.atan2(c.hy, c.hx), Math.atan2(vy, vx));
    const limit = moved / MIN_TURN_RADIUS + 1e-3;
    const angle = Math.atan2(c.hy, c.hx) + Math.max(-limit, Math.min(limit, delta));
    c.hx = Math.cos(angle);
    c.hy = Math.sin(angle);
  }
  c.rx = fx - c.hx * wheelbase;
  c.ry = fy - c.hy * wheelbase;
}

/** Winkel zu einem Ziel hin, auf dem kurzen Weg (−π..π). */
export function turnToward(from: number, to: number): number {
  let d = (to - from) % (Math.PI * 2);
  if (d > Math.PI) d -= Math.PI * 2;
  if (d < -Math.PI) d += Math.PI * 2;
  return d;
}

/** Weicher Anteil für einen Schritt von dt Sekunden bei Zeitkonstante tau (unabhängig von der Bildrate). */
export const blend = (dt: number, tau: number): number => 1 - Math.exp(-dt / tau);

export interface Tilt {
  /** Neigung pro m/s² Querbeschleunigung (rad) und Höchstwert. */
  roll: number;
  rollMax: number;
  /** Nicken pro m/s² Längsbeschleunigung (rad) und Höchstwert. */
  pitch: number;
  pitchMax: number;
}

/**
 * Richtungswinkel nachführen, Drehrate und Neigung glätten. `accel` ist die Längsbeschleunigung (m/s², bremsen
 * negativ), `speed` das Tempo (m/s). Rollen: positiv nach rechts (nach außen bei Linkskurve).
 */
export function updateTilt(c: Chassis, dt: number, speed: number, accel: number, tilt: Tilt): void {
  const yaw = Math.atan2(c.hy, c.hx);
  if (dt > 1e-4) {
    const rate = turnToward(c.yaw, yaw) / dt;
    c.yawRate += (rate - c.yawRate) * blend(dt, 0.12);
  }
  c.yaw = yaw;
  const lateral = c.yawRate * speed;
  const rollGoal = Math.max(-tilt.rollMax, Math.min(tilt.rollMax, lateral * tilt.roll));
  const pitchGoal = Math.max(-tilt.pitchMax, Math.min(tilt.pitchMax, accel * tilt.pitch));
  c.roll += (rollGoal - c.roll) * blend(dt, 0.18);
  c.pitch += (pitchGoal - c.pitch) * blend(dt, 0.2);
}

/** Achsabstand als Anteil der Fahrzeuglänge. */
export const AXLE_SHARE = 0.6;

/**
 * Führt das Fahrgestell eines Fahrzeugs aus der Simulation nach (Mitte `x, y` und Richtung auf dem Weg mit Krümmung
 * `kappa`): Die Vorderachse liegt einen halben Achsabstand voraus, zur Kurveninnenseite versetzt, die Hinterachse folgt.
 * Gibt die Mitte der Karosserie zurück (zwischen den Achsen). Das Bild (trafficView.ts) und die strenge Probe
 * (strictProbe.ts) rechnen damit gleich.
 */
export function followVehicle(
  c: Chassis,
  x: number,
  y: number,
  dx: number,
  dy: number,
  kappa: number,
  length: number,
  out: { x: number; y: number },
): void {
  const wb = length * AXLE_SHARE;
  const bend = (kappa * wb * wb) / 8;
  followRear(c, x + dx * wb * 0.5 - dy * bend, y + dy * wb * 0.5 + dx * bend, wb, dx, dy);
  out.x = (c.fx + c.rx) / 2;
  out.y = (c.fy + c.ry) / 2;
}
