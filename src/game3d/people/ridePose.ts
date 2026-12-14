// Haltung eines Fahrers auf Fahrrad oder E-Roller (reine Rechnung ohne three.js, getestet in ridePose.test.ts).
// Aus den Kontaktpunkten des Fahrzeugs (Sattel, Lenkergriffe, Pedale oder Trittbrett) und den Maßen der Figur entsteht die
// Drehung jedes Knochens: Das Becken sitzt auf dem Sattel (Rad) oder die Hüfte hängt mit leicht gebeugten Knien über dem
// Brett (Roller), der Oberkörper neigt sich so weit nach vorn, dass die Arme die Griffe erreichen (Zwei-Knochen-IK mit
// leicht gebeugtem Ellbogen), die Füße stehen auf den Pedalen bzw. dem Brett (Zwei-Knochen-IK für die Beine, Knie zeigen nach
// vorn und etwas nach außen). Dazu die Bewegung: Kurbel und Pedale drehen, der Lenker dreht mit dem Lenkwinkel und die
// Hände folgen, der Fahrer lehnt sich in die Kurve, geht beim Beschleunigen nach vorn und beim Bremsen nach hinten, stellt
// im Stand einen Fuß auf den Boden und stößt sich auf dem Roller ab.
//
// Koordinaten: Das Fahrzeug hat x nach vorn, y nach oben, z nach rechts (Szenenkoordinaten der Modelle, Ursprung auf dem
// Boden in der Mitte); die Figur hat x nach links, y oben, z nach vorn (Füße auf y = 0). `vehicleToFigure` übersetzt: Die Figur
// steht im Bild mit einer Vierteldrehung um die Hochachse am Fahrzeug.

import type { BoneId } from './parts';
import {
  type BodyDims,
  type BodyPose,
  fk,
  type Points,
  Q_ID,
  type Quat,
  qFromBasis,
  qInv,
  qMul,
  qRotate,
  type V3,
} from './ragdoll';

// ------------------------------------------------------------------------------------------------------ Vektoren

const add = (a: V3, b: V3): V3 => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a: V3, s: number): V3 => [a[0] * s, a[1] * s, a[2] * s];
const dot = (a: V3, b: V3): number => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a: V3, b: V3): V3 => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = (a: V3): number => Math.hypot(a[0], a[1], a[2]);
const norm = (a: V3, fallback: V3 = [0, 1, 0]): V3 => {
  const l = len(a);
  return l < 1e-9 ? fallback : [a[0] / l, a[1] / l, a[2] / l];
};
const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;
const lerp3 = (a: V3, b: V3, t: number): V3 => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (x: number): number => {
  const t = clamp(x, 0, 1);
  return t * t * (3 - 2 * t);
};

/** Drehungen um die Achsen der Figur (rechtshändig). */
const rx = (a: number): Quat => [Math.sin(a / 2), 0, 0, Math.cos(a / 2)];
const ry = (a: number): Quat => [0, Math.sin(a / 2), 0, Math.cos(a / 2)];
const rz = (a: number): Quat => [0, 0, Math.sin(a / 2), Math.cos(a / 2)];

/** Drehung um eine beliebige Achse. */
export function rotateAbout(v: V3, axis: V3, angle: number): V3 {
  const a = norm(axis);
  const s = Math.sin(angle / 2);
  return qRotate([a[0] * s, a[1] * s, a[2] * s, Math.cos(angle / 2)], v);
}

/** Vom Fahrzeug (x vorn, y oben, z rechts) in die Figur (x links, y oben, z vorn). */
export const vehicleToFigure = (v: V3): V3 => [-v[2], v[1], v[0]];
/** Und zurück. */
export const figureToVehicle = (v: V3): V3 => [v[2], v[1], -v[0]];

// ------------------------------------------------------------------------------------------------------ Daten

/** Maße des Fußes (Meter): Knöchel über der Sohle und Ballen vor dem Knöchel. */
export const ANKLE_HEIGHT = 0.078;
export const BALL_AHEAD = 0.12;
/** Hüftgelenk über der Sitzfläche des Sattels. */
export const SIT_HEIGHT = 0.095;
/** Wie weit der Arm gebeugt bleibt (Anteil der Armlänge) und wie weit das Bein höchstens gestreckt wird. */
export const ARM_REACH = 0.9;
export const LEG_STRETCH = 0.985;
/** Im Stand neigt sich das Rad um diesen Winkel (Bogenmaß) zum Standbein (rechts). */
export const STAND_TILT = 0.2;

export interface RideSpec {
  kind: 'bike' | 'scooter';
  /** Fahrrad: Mitte der Sattelfläche. */
  saddle?: V3;
  /** Griffe in Ruhelage (Mitte des Griffs). */
  grips: { l: V3; r: V3 };
  /** Lenkachse: Drehpunkt und Richtung (die Griffe drehen darum). */
  steer: { pivot: V3; axis: V3 };
  /** Fahrrad: Tretlager, Kurbellänge, Abstand der Pedalmitte zur Mittelebene und Oberkante des Pedals über der Pedalmitte. */
  crank?: { hub: V3; length: number; pedalZ: number; pedalTop: number };
  /** Roller: Oberkante des Brettes und Lage des Ballens (x) von vorderem und hinterem Fuß samt Drehung der Füße (Bogenmaß). */
  deck?: { top: number; frontBall: number; rearBall: number; frontYaw: number; rearYaw: number };
  /** Höhe der Sohle über dem Boden bei Stand (Fahrzeug-y des Bodens). */
  ground: number;
}

/**
 * Kontaktpunkte der Modelle `bike` und `escooter` (aus `tools/road_vehicles.py`: Sattel 0,85 m, Griffe an Lenker, Tretlager,
 * Brett 0,165 m). `ride-specs.test` prüft sie gegen die Geometrie.
 */
export const RIDE_SPECS: Record<'bike' | 'escooter', RideSpec> = {
  bike: {
    kind: 'bike',
    saddle: [-0.22, 0.8475, 0],
    grips: { l: [0.2975, 0.969, -0.25], r: [0.2975, 0.969, 0.25] },
    steer: { pivot: [0.45, 0.64, 0], axis: [-0.05, 0.22, 0] },
    crank: { hub: [-0.06, 0.3, 0], length: 0.17, pedalZ: 0.13, pedalTop: 0.01 },
    ground: 0,
  },
  escooter: {
    kind: 'scooter',
    grips: { l: [0.36, 1.05, -0.23], r: [0.36, 1.05, 0.23] },
    steer: { pivot: [0.4, 0.14, 0], axis: [-0.04, 0.9, 0] },
    deck: { top: 0.164, frontBall: 0.1, rearBall: -0.17, frontYaw: 0.15, rearYaw: -0.95 },
    ground: 0,
  },
};

export interface RideInput {
  /** Lenkwinkel (Bogenmaß, links positiv wie bei den Rädern). */
  steer: number;
  /** Winkel der rechten Kurbel in der Seitenansicht: 0 = waagerecht vorn, wächst gegen den Uhrzeigersinn (von rechts gesehen);
   *  vorwärts treten heißt, er nimmt ab. */
  crank: number;
  /** Neigung des Fahrers zusätzlich zum Fahrzeug (Bogenmaß, rechts positiv). */
  lean: number;
  /** Beschleunigung normiert: −1 Bremsen bis 1 Anfahren. */
  accel: number;
  /** Im Stand: 0 = beide Füße auf Pedalen/Brett, 1 = rechter Fuß steht auf dem Boden. */
  stand: number;
  /** Höhe des Bodens unter dem Standfuß über der Fläche unter den Rädern (Meter; an einer Bahnsteigkante steht der Fuß tiefer). */
  footGround?: number;
  /** Roller: Phase des Abstoßens (0 und 1 = Fuß auf dem Brett) und wie sehr er sich abstößt (0 bis 1). */
  kick: number;
  kickAmount: number;
  /** Kopfdrehung zur Seite (Bogenmaß, links positiv). */
  look: number;
  /** Auf und ab des Körpers über Unebenheiten (Meter) und Wiegen im Takt der Pedale (Bogenmaß, rechts positiv). */
  bob: number;
  sway: number;
}

export const NEUTRAL_RIDE: RideInput = {
  steer: 0,
  crank: 0,
  lean: 0,
  accel: 0,
  stand: 0,
  kick: 0,
  kickAmount: 0,
  look: 0,
  bob: 0,
  sway: 0,
};

export interface RideSolution {
  pose: BodyPose;
  /** Alle Punkte der Haltung (Raum der Figur), gerechnet aus den Knochen (`fk`). */
  points: Points;
  /** Wohin Hände und Knöchel sollten (Raum der Figur) und wo der Ballen des Fußes steht. */
  targets: { handL: V3; handR: V3; ankleL: V3; ankleR: V3; ballL: V3; ballR: V3; hips: V3; seat: V3 | null };
  /** Neigung des Oberkörpers nach vorn (Bogenmaß). */
  lean: number;
}

// ------------------------------------------------------------------------------------------------------ Zwei Knochen

/** Gelenk eines Gliedes aus Wurzel, Ziel und Längen; `pole` zeigt, wohin es ausbeult. Liefert das Gelenk und die Beuge. */
export function twoBone(root: V3, target: V3, a: number, b: number, pole: V3): { joint: V3; end: V3; bulge: V3 } {
  const toward = sub(target, root);
  const raw = len(toward);
  const longest = (a + b) * 0.9995;
  const shortest = Math.abs(a - b) + 1e-3;
  const dist = clamp(raw, shortest, longest);
  const dir = raw < 1e-9 ? ([0, -1, 0] as V3) : mul(toward, 1 / raw);
  const end = add(root, mul(dir, dist));
  const along = (a * a - b * b + dist * dist) / (2 * dist);
  const h = Math.sqrt(Math.max(0, a * a - along * along));
  let side = sub(pole, mul(dir, dot(pole, dir)));
  if (len(side) < 1e-6) side = sub([1, 0, 0], mul(dir, dir[0]));
  const bulge = norm(side);
  return { joint: add(add(root, mul(dir, along)), mul(bulge, h)), end, bulge };
}

/**
 * Knochenrahmen eines Gliedes (x = Gelenkachse, −y zeigt zum Kind, z = Vorderseite) aus dem oberen Stück `down`
 * (Richtung zum Kind) und der Ausbeulung. Beine beulen nach vorn aus (Knie), Arme nach hinten (Ellbogen).
 */
export function limbQuat(down: V3, hinge: V3): Quat {
  const y = mul(norm(down, [0, -1, 0]), -1);
  const x = norm(cross(y, hinge), [1, 0, 0]);
  return qFromBasis(x, y, cross(x, y));
}

/** Rahmen eines Fußes: Zehen in Richtung `yaw` (links positiv) und Spitze um `pitch` angehoben. */
function footQuat(yaw: number, pitch: number): Quat {
  return qMul(ry(yaw), qMul(rx(-pitch), Q_ID));
}

// ------------------------------------------------------------------------------------------------------ Rechnung

interface Chain {
  hips: V3;
  q0: Quat;
  qs: Quat;
  qsWorld: Quat;
  spine: V3;
  shoulderL: V3;
  shoulderR: V3;
  headPivot: V3;
}

const bodyChain = (dims: BodyDims, hips: V3, pitch: number, roll: number, hipYaw: number, spineYaw: number): Chain => {
  const o = dims.offset;
  // Das Becken nimmt knapp die Hälfte der Neigung mit, die Wirbelsäule den Rest (runder Rücken statt Brett).
  const q0 = qMul(ry(hipYaw), qMul(rx(pitch * 0.42), rz(roll * 0.35)));
  const qs = qMul(ry(spineYaw), qMul(rx(pitch * 0.58), rz(roll * 0.65)));
  const spine = add(hips, qRotate(q0, o.spine));
  const qsWorld = qMul(q0, qs);
  return {
    hips,
    q0,
    qs,
    qsWorld,
    spine,
    shoulderL: add(spine, qRotate(qsWorld, o.armL)),
    shoulderR: add(spine, qRotate(qsWorld, o.armR)),
    headPivot: add(spine, qRotate(qsWorld, o.head)),
  };
};

/** Zwei Knochen von der Wurzel bis zum Ziel; die Länge des oberen und unteren Stücks kommt aus den Maßen. */
const limbs = (dims: BodyDims) => ({
  thigh: Math.abs(dims.offset.kneeL[1]),
  shin: Math.abs(dims.offset.footL[1]),
  upper: Math.abs(dims.offset.elbowL[1]),
  fore: Math.abs(dims.hand[1]),
});

/** Ein Fuß: Ballen-Punkt (Sohle unter dem Ballen), Drehung und Neigung → Knöchel. */
function ankleFor(ball: V3, yaw: number, pitch: number): { ankle: V3; q: Quat } {
  const q = footQuat(yaw, pitch);
  const forward = qRotate(q, [0, 0, 1]);
  const up = qRotate(q, [0, 1, 0]);
  return { ankle: add(sub(ball, mul(forward, BALL_AHEAD)), mul(up, ANKLE_HEIGHT)), q };
}

export function solveRide(spec: RideSpec, dims: BodyDims, input: RideInput): RideSolution {
  const L = limbs(dims);
  const bike = spec.kind === 'bike';
  const standing = clamp(input.stand, 0, 1);

  // ---- Griffe: drehen mit dem Lenker um die Lenkachse.
  const grip = (v: V3): V3 => {
    const turned = add(spec.steer.pivot, rotateAbout(sub(v, spec.steer.pivot), spec.steer.axis, input.steer));
    return vehicleToFigure(turned);
  };
  const handL = grip(spec.grips.l);
  const handR = grip(spec.grips.r);

  // ---- Füße.
  let ballL: V3;
  let ballR: V3;
  let yawL = 0;
  let yawR = 0;
  let pitchL = 0;
  let pitchR = 0;
  let hipYaw = 0;
  let spineYaw = 0;
  let seat: V3 | null = null;
  let hipsAt: V3;
  let bendLimit = 1;

  if (bike && spec.crank && spec.saddle) {
    const c = spec.crank;
    const pedal = (angle: number): V3 => [
      c.hub[0] + Math.cos(angle) * c.length,
      c.hub[1] + Math.sin(angle) * c.length + c.pedalTop,
      0,
    ];
    const pr = pedal(input.crank);
    const pl = pedal(input.crank + Math.PI);
    // Ballen auf der Pedaloberseite; die Füße bleiben fast waagerecht, vorn leicht Spitze oben.
    ballR = vehicleToFigure([pr[0], pr[1], c.pedalZ]);
    ballL = vehicleToFigure([pl[0], pl[1], -c.pedalZ]);
    pitchR = 0.1 + 0.12 * Math.sin(input.crank + 0.5);
    pitchL = 0.1 + 0.12 * Math.sin(input.crank + Math.PI + 0.5);
    // Stand: der rechte Fuß steht neben dem Rad auf dem Boden.
    if (standing > 0) {
      // Das Rad neigt sich dabei um STAND_TILT zum Standbein: In seinem Raum liegt der Boden dort höher.
      const down = vehicleToFigure([
        c.hub[0] + 0.04,
        spec.ground + 0.012 + 0.33 * Math.sin(STAND_TILT) + clamp(input.footGround ?? 0, -0.3, 0.3),
        0.33,
      ]);
      ballR = lerp3(ballR, down, smooth(standing));
      pitchR = lerp(pitchR, 0.02, standing);
    }
    seat = vehicleToFigure(spec.saddle);
    hipsAt = add(seat, [0, SIT_HEIGHT, 0]);
    // Bremsen schiebt das Becken nach hinten, im Stand verlagert es sich zum Standbein.
    hipsAt = add(hipsAt, [-0.1 * standing, -0.045 * standing, 0.05 * standing - 0.05 * Math.min(0, input.accel)]);
  } else if (spec.deck) {
    const d = spec.deck;
    const top = d.top;
    const frontBall: V3 = vehicleToFigure([d.frontBall, top, 0.0]);
    let rear: V3 = vehicleToFigure([d.rearBall, top, 0.0]);
    let rearPitch = 0;
    // Abstoßen: der hintere Fuß hebt ab, schwingt nach hinten, schiebt auf dem Boden und kommt zurück aufs Brett.
    const k = clamp(input.kick, 0, 1) * clamp(input.kickAmount, 0, 1);
    if (input.kickAmount > 0 && input.kick > 0 && input.kick < 1) {
      const p = input.kick;
      const away = d.rearBall - 0.15;
      const far = d.rearBall - 0.38;
      const groundBall = spec.ground + 0.01;
      let x: number;
      let y: number;
      if (p < 0.2) {
        const t = smooth(p / 0.2);
        x = lerp(d.rearBall, away, t);
        y = lerp(top, top + 0.02, t) + Math.sin(t * Math.PI) * 0.03;
      } else if (p < 0.5) {
        const t = smooth((p - 0.2) / 0.3);
        x = lerp(away, far, t);
        y = lerp(top + 0.02, groundBall, smooth(Math.min(1, (p - 0.2) / 0.08)));
      } else if (p < 0.75) {
        const t = smooth((p - 0.5) / 0.25);
        x = lerp(far, away, t);
        y = lerp(groundBall, top + 0.1, Math.sin(t * Math.PI * 0.5)) + Math.sin(t * Math.PI) * 0.06;
      } else {
        const t = smooth((p - 0.75) / 0.25);
        x = lerp(away, d.rearBall, t);
        y = lerp(top + 0.1, top, t);
      }
      const free = smooth(input.kickAmount);
      rear = lerp3(rear, vehicleToFigure([x, y, 0]), free);
      rearPitch = (p >= 0.2 && p < 0.55 ? 0.55 : 0.2) * free * k;
    }
    ballL = frontBall;
    ballR = rear;
    yawL = d.frontYaw;
    yawR = d.rearYaw;
    pitchR = rearPitch;
    hipYaw = -0.55;
    spineYaw = 0.4;
    // Stand: der rechte Fuß geht seitlich auf den Boden (Roller im Stand: man stützt sich nicht auf, nur bei Bedarf).
    if (standing > 0) {
      ballR = lerp3(
        ballR,
        vehicleToFigure([d.rearBall - 0.05, spec.ground + 0.01 + clamp(input.footGround ?? 0, -0.3, 0.3), 0.3]),
        smooth(standing),
      );
      yawR = lerp(yawR, -0.2, standing);
    }
    // Hüfte über der Mitte zwischen den Füßen, in den Knien leicht gebeugt; beim Abstoßen tiefer.
    hipsAt = [0, 0, (d.frontBall + d.rearBall) / 2 - 0.02 + 0.05 * k];
    bendLimit = 0.9 - 0.1 * k;
  } else {
    throw new Error('RideSpec ohne Sattel und Brett');
  }

  const feetL = ankleFor(ballL, yawL, pitchL);
  const feetR = ankleFor(ballR, yawR, pitchR);

  // Roller: Hüfthöhe aus der Beugung der Beine (das tiefere Standbein bestimmt, wie weit sie sich beugen).
  if (!bike) {
    const reach = (L.thigh + L.shin) * bendLimit;
    let y = Number.POSITIVE_INFINITY;
    for (const ankle of [feetL.ankle, feetR.ankle]) {
      const horizontal = Math.hypot(hipsAt[0] - ankle[0], hipsAt[2] - ankle[2]);
      y = Math.min(y, ankle[1] + Math.sqrt(Math.max(0.04, reach * reach - horizontal * horizontal)));
    }
    // Auch beim tiefen Abstoßen bleibt die Hüfte über dem Brett (der Fuß tippt den Boden dann nur an).
    hipsAt = [hipsAt[0], Math.max(y, (spec.deck?.top ?? 0) + 0.68), hipsAt[2]];
  }
  hipsAt = add(hipsAt, [0, input.bob, 0]);

  // ---- Oberkörper: so weit nach vorn, dass die Arme gebeugt bleiben (ARM_REACH), plus Bewegung.
  const armLong = L.upper + L.fore;
  const roll = input.lean + input.sway;
  const shoulderGap = (pitch: number): number => {
    const chain = bodyChain(dims, hipsAt, pitch, roll, hipYaw, spineYaw);
    return Math.max(len(sub(chain.shoulderL, handL)), len(sub(chain.shoulderR, handR)));
  };
  // Der Abstand nimmt mit der Neigung ab (bei Griffen vorn unten); Suche zwischen aufrecht und stark vorgebeugt.
  let lo = bike ? 0.1 : -0.1;
  let hi = 1.2;
  const goal = armLong * ARM_REACH;
  for (let i = 0; i < 24; i++) {
    const mid = (lo + hi) / 2;
    if (shoulderGap(mid) > goal) lo = mid;
    else hi = mid;
  }
  const base = (lo + hi) / 2;
  let pitch = base + 0.11 * Math.max(0, input.accel) - 0.17 * Math.max(0, -input.accel);
  // Nach hinten nur so weit, dass der Arm nicht überstreckt.
  const farthest = armLong * 0.985;
  let back = pitch;
  if (shoulderGap(back) > farthest) {
    let a = back;
    let b = 1.2;
    for (let i = 0; i < 24; i++) {
      const mid = (a + b) / 2;
      if (shoulderGap(mid) > farthest) a = mid;
      else b = mid;
    }
    back = b;
  }
  pitch = Math.max(pitch, back);
  const chain = bodyChain(dims, hipsAt, pitch, roll, hipYaw, spineYaw);

  // ---- Arme (Ellbogen außen und unten).
  const armPoleL: V3 = [0.7, -0.6, -0.4];
  const armPoleR: V3 = [-0.7, -0.6, -0.4];
  const armL = twoBone(chain.shoulderL, handL, L.upper, L.fore, rotateAbout(armPoleL, [0, 1, 0], hipYaw));
  const armR = twoBone(chain.shoulderR, handR, L.upper, L.fore, rotateAbout(armPoleR, [0, 1, 0], hipYaw));

  // ---- Beine (Knie nach vorn und etwas nach außen).
  const hipL = add(hipsAt, qRotate(chain.q0, dims.offset.legL));
  const hipR = add(hipsAt, qRotate(chain.q0, dims.offset.legR));
  const legPoleL: V3 = [0.25, 0.1, 1];
  const legPoleR: V3 = [-0.25, 0.1, 1];
  const rotPole = (p: V3): V3 => (bike ? p : rotateAbout(p, [0, 1, 0], hipYaw * 0.6));
  const legL = twoBone(hipL, feetL.ankle, L.thigh, L.shin, rotPole(legPoleL));
  const legR = twoBone(hipR, feetR.ankle, L.thigh, L.shin, rotPole(legPoleR));

  // ---- Knochen.
  const q = {} as Record<BoneId, Quat>;
  q.hips = chain.q0;
  q.spine = chain.qs;
  const qsInv = qInv(chain.qsWorld);
  const q0Inv = qInv(chain.q0);
  // Kopf: schaut in die Fahrtrichtung (zur Kurve gedreht) und bleibt ein Stück aufrecht gegen die Neigung des Oberkörpers.
  const headWorld = qMul(
    ry(input.look + hipYaw * 0.2),
    qMul(rx(pitch * 0.4 - 0.1 + 0.05 * input.accel), rz(-roll * 0.5)),
  );
  q.head = qMul(qsInv, headWorld);

  const arm = (side: 'L' | 'R', solved: ReturnType<typeof twoBone>, shoulder: V3): void => {
    // Ellbogen beulen nach hinten aus: der Rahmen wird mit der umgekehrten Beule gebaut.
    const hinge = mul(solved.bulge, -1);
    const qa = limbQuat(sub(solved.joint, shoulder), hinge);
    const qe = limbQuat(sub(solved.end, solved.joint), hinge);
    q[`arm${side}`] = qMul(qsInv, qa);
    q[`elbow${side}`] = qMul(qInv(qa), qe);
  };
  arm('L', armL, chain.shoulderL);
  arm('R', armR, chain.shoulderR);

  const leg = (side: 'L' | 'R', solved: ReturnType<typeof twoBone>, hip: V3, foot: { q: Quat }): void => {
    const ql = limbQuat(sub(solved.joint, hip), solved.bulge);
    const qk = limbQuat(sub(solved.end, solved.joint), solved.bulge);
    q[`leg${side}`] = qMul(q0Inv, ql);
    q[`knee${side}`] = qMul(qInv(ql), qk);
    q[`foot${side}`] = qMul(qInv(qk), foot.q);
  };
  leg('L', legL, hipL, feetL);
  leg('R', legR, hipR, feetR);

  const pose: BodyPose = { hips: hipsAt, q };
  return {
    pose,
    points: fk(pose, dims),
    targets: {
      handL,
      handR,
      ankleL: feetL.ankle,
      ankleR: feetR.ankle,
      ballL,
      ballR,
      hips: hipsAt,
      seat,
    },
    lean: pitch,
  };
}

// ------------------------------------------------------------------------------------------------------ Tempo

/** Übersetzung der Kurbel: Umdrehungen des Hinterrades je Kurbelumdrehung (Kettenblatt / Ritzel). */
export const GEAR_RATIO = 2.4;

/** Winkel der rechten Kurbel nach `spin` Bogenmaß Raddrehung (vorwärts wächst `spin`, die Kurbel dreht dagegen). */
export const crankFromSpin = (spin: number, phase = 0): number => phase - spin / GEAR_RATIO;

/** Phase des Abstoßens in Umläufen pro Sekunde (rund 1,6 Tritte je Sekunde), solange Gas gegeben wird und das Tempo klein ist. */
export const KICK_RATE = 1.5;
/** Bis zu diesem Tempo (m/s) stößt sich der Fahrer auf dem Roller ab. */
export const KICK_SPEED = 3.2;

/** Dient Tests: wie weit ein Punkt der Haltung von einem Ziel entfernt ist. */
export const distance = (a: V3, b: V3): number => len(sub(a, b));
