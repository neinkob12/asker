// Ein Fahrer auf Rad oder Roller im Bild: Aus Tempo, Beschleunigung, Lenkwinkel, Neigung und Raddrehung des Fahrzeugs
// entsteht jedes Bild die Eingabe für `solveRide` (ridePose.ts), und die Haltung geht als Überschreibung an die Knochen
// der Figur (`figure.fight.setPose`). Hier liegt alles Zeitliche: Kurbelwinkel (dreht mit der Strecke, im Leerlauf
// waagerecht), Abstoßen auf dem Roller, Fuß auf den Boden im Stand, Auf- und Absteigen (rund 0,5 s), Wiegen im Takt der
// Pedale und die Federung über Unebenheiten. Der Spieler (`drive/riderView.ts`) und die Fahrer im Verkehr
// (`life/trafficView.ts`) nutzen denselben Animator.

import { Euler, type Object3D, Quaternion, Vector3 } from 'three';
import {
  crankFromSpin,
  KICK_RATE,
  KICK_SPEED,
  NEUTRAL_RIDE,
  RIDE_SPECS,
  type RideInput,
  type RideSolution,
  STAND_TILT,
  solveRide,
} from './ridePose';
import type { Figure } from './types';

export type RideKind = 'bike' | 'escooter';

/** Dauer des Aufsteigens und Absteigens (Sekunden). */
export const MOUNT_SECONDS = 0.5;

export interface RideFrame {
  dt: number;
  /** Tempo vorwärts (m/s, rückwärts negativ). */
  speed: number;
  /** Rollen wie bei `carView` (nach außen positiv; das Zweirad lehnt sich mit −roll in die Kurve), Lenkwinkel (links positiv). */
  roll: number;
  steer: number;
  /** Drehwinkel des Hinterrades (wächst vorwärts); fehlt er, rechnet der Animator ihn aus dem Tempo. */
  spin?: number;
  /** Gas (0 bis 1; fehlt es: Gas, sobald das Fahrzeug fährt) und Bremse (0 bis 1). */
  throttle?: number;
  brake?: number;
  /** Höhe des Fahrzeugs über dem Boden (für die Federung des Fahrers). */
  lift?: number;
  /** Höhe des Bodens unter dem Standfuß über der Fläche unter den Rädern (Meter, weich nachgeführt). */
  footGround?: number;
}

export interface RideAnimator {
  readonly kind: RideKind;
  /** Rechnet ein Bild und legt die Haltung an die Figur. */
  update(frame: RideFrame): RideSolution | null;
  /** Aufsteigen (true) oder Absteigen (false); `instant` ohne Bewegung. */
  mount(on: boolean, instant?: boolean): void;
  /** 0 = steht neben dem Fahrzeug, 1 = sitzt. */
  readonly mounted: number;
  /** Wie weit sich das Rad im Stand zum Standbein neigt (Bogenmaß, rechts); der Aufrufer neigt das Fahrzeug damit. */
  readonly standLean: number;
  /** Winkel der rechten Kurbel (Bogenmaß) für das Zeichnen der Kurbeln. */
  readonly crank: number;
  /** Versatz der Figur im Raum des Fahrzeugs (beim Auf- und Absteigen neben dem Fahrzeug, mit Hüpfer). */
  readonly offset: { x: number; y: number; z: number };
  /** Legt die Überschreibung ab; die Figur geht wieder ihre eigenen Wege. */
  release(): void;
}

const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (x: number): number => {
  const t = clamp(x, 0, 1);
  return t * t * (3 - 2 * t);
};
const follow = (dt: number, rate: number): number => 1 - Math.exp(-dt * rate);

export function createRideAnimator(
  figure: Figure,
  kind: RideKind,
  options: { mounted?: boolean; stand?: boolean } = {},
): RideAnimator {
  const spec = RIDE_SPECS[kind];
  const bike = kind === 'bike';
  const fight = figure.fight;
  const dims = fight?.dims();
  let mountedNow = options.mounted === false ? 0 : 1;
  let mountGoal = mountedNow;
  let crank = 0;
  let kick = 0;
  let kickAmount = 0;
  let stand = 0;
  let accel = 0;
  let lastSpeed = Number.NaN;
  let lastSpin = Number.NaN;
  let spinOwn = 0;
  let steerSmooth = 0;
  let look = 0;
  let bob = 0;
  let bobV = 0;
  let lastLift = Number.NaN;
  let liftV = 0;
  let footSmooth = 0;
  const offset = { x: 0, y: 0, z: 0 };
  const input: RideInput = { ...NEUTRAL_RIDE };

  return {
    kind,
    get mounted() {
      return mountedNow;
    },
    get standLean() {
      return STAND_TILT * stand;
    },
    get crank() {
      return crank;
    },
    offset,
    mount(on, instant = false) {
      mountGoal = on ? 1 : 0;
      if (instant) mountedNow = mountGoal;
    },
    release() {
      fight?.setPose(null);
    },
    update(frame) {
      if (!fight || !dims) return null;
      const dt = clamp(frame.dt, 0, 0.1);
      const speed = frame.speed;
      // Auf- und Absteigen.
      if (mountedNow !== mountGoal) {
        const step = dt / MOUNT_SECONDS;
        mountedNow =
          mountGoal > mountedNow ? Math.min(mountGoal, mountedNow + step) : Math.max(mountGoal, mountedNow - step);
      }
      const w = smooth(mountedNow);
      offset.x = 0;
      offset.z = -(1 - w) * 0.55;
      offset.y = Math.sin(w * Math.PI) * 0.1 * (mountedNow > 0 && mountedNow < 1 ? 1 : 0);

      // Beschleunigung aus dem Tempo (geglättet), Bremsen zählt stärker.
      if (Number.isNaN(lastSpeed)) lastSpeed = speed;
      const dv = dt > 1e-4 ? (speed - lastSpeed) / dt : 0;
      lastSpeed = speed;
      const brake = clamp(frame.brake ?? 0, 0, 1);
      const accelGoal = Math.min(clamp(dv / 3.5, -1, 1), brake > 0.1 ? -0.8 * brake : 1);
      accel += (accelGoal - accel) * follow(dt, 6);

      // Gas: ohne Angabe gilt das fahrende Fahrzeug als getreten.
      const throttle = frame.throttle ?? (speed > 0.8 ? 1 : 0);
      const moving = Math.abs(speed) > 0.3;

      // Drehwinkel des Rades.
      let dSpin: number;
      if (frame.spin !== undefined) {
        dSpin = Number.isNaN(lastSpin) ? 0 : frame.spin - lastSpin;
        lastSpin = frame.spin;
      } else {
        dSpin = (speed * dt) / (spec.crank ? 0.34 : 0.11);
        spinOwn += dSpin;
      }

      // Stand: der Fuß geht auf den Boden; das Rad neigt sich dann zum Standbein.
      const standGoal = options.stand !== false && !moving && throttle < 0.05 && w > 0.95 ? 1 : 0;
      stand += (standGoal - stand) * follow(dt, 5);

      if (bike) {
        if (throttle > 0.05 && moving) {
          crank = crank + (crankFromSpin(dSpin) - crankFromSpin(0));
        } else if (moving) {
          // Leerlauf: die Pedale gleiten in die Waagerechte (ein Pedal vorn).
          const goal = Math.round(crank / Math.PI) * Math.PI;
          crank += (goal - crank) * follow(dt, 3);
        } else {
          // Stand: linkes Pedal vorn, der rechte Fuß geht auf den Boden.
          const goal = Math.PI + Math.round((crank - Math.PI) / (Math.PI * 2)) * Math.PI * 2;
          crank += (goal - crank) * follow(dt, 4);
        }
      } else {
        // Roller: bis zum Reisetempo stößt sich der Fahrer ab, danach steht er.
        const wantKick = throttle > 0.05 && speed >= -0.2 && speed < KICK_SPEED && w > 0.95;
        if (wantKick || kick > 0) {
          kick += KICK_RATE * dt * (wantKick ? 1 : 1.3);
          if (kick >= 1) kick = wantKick ? kick - 1 : 0;
        }
        kickAmount += ((wantKick ? 1 : kick > 0 ? 1 : 0) - kickAmount) * follow(dt, 10);
      }

      // Federung des Fahrers: Der Körper sackt, wenn das Fahrzeug nach oben stößt, und schwingt nach.
      const lift = frame.lift ?? 0;
      if (Number.isNaN(lastLift)) lastLift = lift;
      const vY = dt > 1e-4 ? (lift - lastLift) / dt : 0;
      const aY = dt > 1e-4 ? (vY - liftV) / dt : 0;
      lastLift = lift;
      liftV = vY;
      const w2 = 38;
      const drive = clamp(-aY * 0.0035, -0.03, 0.03);
      bobV += (-w2 * bob - 2 * 0.45 * Math.sqrt(w2) * bobV + drive * w2) * dt;
      bob = clamp(bob + bobV * dt, -0.045, 0.045);

      // Kopf und Lenkung: der Blick geht in die Kurve.
      steerSmooth += (frame.steer - steerSmooth) * follow(dt, 10);
      look += (clamp(steerSmooth * 1.3 - frame.roll * 0.3, -0.55, 0.55) - look) * follow(dt, 5);

      input.steer = steerSmooth;
      input.crank = crank;
      input.lean = -frame.roll * 0.35;
      input.accel = accel;
      input.stand = stand;
      footSmooth += ((frame.footGround ?? 0) - footSmooth) * follow(dt, 12);
      input.footGround = footSmooth;
      input.kick = kick;
      input.kickAmount = kickAmount;
      input.look = look;
      input.bob = bob;
      input.sway = bike && throttle > 0.05 ? 0.035 * Math.sin(crank) * clamp(Math.abs(speed) / 3, 0, 1) : 0;
      const solution = solveRide(spec, dims, input);
      fight.setPose(solution.pose, w);
      return solution;
    },
  };
}

// ------------------------------------------------------------------------------------------------------ Lage

const euler = new Euler(0, 0, 0, 'YZX');
const base = new Quaternion();
const quarter = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), Math.PI / 2);
const shift = new Vector3();

/**
 * Stellt die Figur an das Fahrzeug: Ursprung und Drehung wie beim Fahrzeug (Kurs, Nicken, Lehnen), dazu die Vierteldrehung
 * (die Figur schaut nach +z, das Fahrzeug fährt nach +x) und der Versatz im Raum des Fahrzeugs.
 */
export function placeRider(
  object: Object3D,
  at: { x: number; y: number; z: number },
  heading: number,
  roll: number,
  pitch: number,
  offset: { x: number; y: number; z: number },
): void {
  // Wie `carView.place`: Zweiräder lehnen sich nach innen, also mit −roll.
  euler.set(-roll, heading, pitch, 'YZX');
  base.setFromEuler(euler);
  shift.set(offset.x, offset.y, offset.z).applyQuaternion(base);
  object.position.set(at.x + shift.x, at.y + shift.y, at.z + shift.z);
  object.quaternion.copy(base).multiply(quarter);
}
