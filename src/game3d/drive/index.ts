// Fahren (Wunsch des Spielers): Autos klauen und fahren, auf Fahrräder und E-Roller steigen. Dieses Modul verbindet die
// reine Rechnung (model.ts Fahrphysik, suspension.ts Federn, collide.ts Stöße, target.ts Zielsuche, rig.ts Kamera) mit der
// Welt:
//   - ein geparktes Fahrzeug verschwindet aus den Instanzen (world/cars.ts `ParkedCars`) und wird zum fahrbaren Objekt,
//     eines aus dem Verkehr kommt über `life.takeTrafficCar` (der Fahrer steigt aus und rennt weg);
//   - es fährt in festen Schritten (DRIVE_STEP), das Bild interpoliert; die Kamera hängt als Verfolger dahinter (V wechselt
//     zu „weit“ und zur Haubenkamera) und blendet beim Ein- und Aussteigen weich vom Ego-Blick herüber (0,5 s);
//   - beim Aussteigen (E, nur fast im Stand) bleibt das Fahrzeug als Hindernis bzw. abgestelltes Rad stehen
//     (`ParkedCars.put`).
// Tasten: W Gas (Rad: treten), S Bremse und Rückwärts, A D Lenken, Leertaste Handbremse, V Kamera, E ein- und aussteigen,
// Maus: Kamera um das Fahrzeug drehen (kehrt nach 1,5 s Ruhe zurück).

import { Matrix4, type PerspectiveCamera, Quaternion, Vector3 } from 'three';
import type { HudPrompt } from '../ego/hud';
import type { DynamicColliders } from '../engine/colliders';
import type { Player } from '../engine/player';
import type { Stage } from '../engine/stage';
import { type Life, PLAYER_CAR_ID, type PlayerCar } from '../life';
import { segmentDistance } from '../world/geo';
import type { Kiez } from '../world/kiez';
import { vehicleSize } from '../world/vehicles';
import { type CarView, createCarView } from './carView';
import { resolveCar } from './collide';
import {
  advanceCar,
  bodyPose,
  bump,
  type CarSim,
  type CarSpec,
  carPose,
  createCarSim,
  createCarState,
  type DriveInput,
  isTwoWheeler,
  NO_INPUT,
  type Pose,
  specForModel,
  speedOf,
  worldVelocity,
} from './model';
import { createRiderView, type RiderView } from './riderView';
import {
  type CameraMode,
  type CameraPlacement,
  type ChaseState,
  type ChaseTarget,
  type ChaseTuning,
  chaseTuning,
  clearDistance,
  createChase,
  hoodPoint,
  type LookState,
  placeChase,
  relaxLook,
  stepChase,
} from './rig';
import { CAR_NAMES, type CarCandidate, isRideModel, pickCar } from './target';

export type { CameraMode } from './rig';

/** Ab diesem Tempo (m/s) steigt man nicht aus (Rad und Roller dürfen etwas schneller). */
export const EXIT_MAX_SPEED = 2.5;
export const EXIT_MAX_SPEED_RIDE = 4;
/** Bildöffnung des Ego-Blicks (Grad): Ausgangs- und Endwert der Kameraübergänge. */
const EGO_FOV = 68;
/** Dauer der Kamerafahrt beim Einsteigen, Aussteigen und beim Wechsel der Ansicht (Sekunden). */
export const TRANSITION_SECONDS = 0.5;
const SWITCH_SECONDS = 0.35;
/** Aufmerksamkeit: Zuwachs beim Klauen (geparkt, aus dem Verkehr) und bei einem harten Stoß. */
export const HEAT_STEAL_PARKED = 0.3;
export const HEAT_STEAL_TRAFFIC = 0.5;
export const HEAT_CRASH = 0.05;
const CRASH_HEAT_SPEED = 6;
/** Zweiräder halten bei einem Stoß ab dieser Stärke (m/s) an; ein getroffener Passant nimmt so viel Tempo (Anteil). */
const BIKE_STOP_IMPACT = 3;
const PERSON_DRAG = 0.94;

const MODEL_OF_KIND: Readonly<Record<string, string>> = {
  hatch: 'klein',
  sedan: 'limousine',
  van: 'van',
  taxi: 'taxi',
  bike: 'bike',
  escooter: 'escooter',
};

export interface DrivingEnv {
  stage: Stage;
  kiez: Kiez;
  life: Life | null;
  player: Player;
  colliders: DynamicColliders;
  container: HTMLElement;
  /** Die Aufmerksamkeit steigt (0 bis 1 Zuwachs). */
  addHeat(amount: number): void;
  /** Der Spieler sitzt jetzt im Fahrzeug (Hände weg) oder steigt aus. */
  onMode?(driving: boolean): void;
}

export interface DriveInfo {
  active: boolean;
  camera: CameraMode;
  model: string | null;
  twoWheeled: boolean;
  /** Tempo in m/s und km/h. */
  speed: number;
  kmh: number;
  x: number;
  y: number;
  heading: number;
  steer: number;
  /** Eingelegter Gang (1 vorwärts, −1 rückwärts). */
  gear: number;
  /** Stärkster Stoß seit dem Einsteigen (m/s). */
  worstImpact: number;
  /** Läuft gerade eine Kamerafahrt (Einsteigen, Aussteigen, Ansichtswechsel)? */
  transition: boolean;
}

export interface Driving {
  readonly active: boolean;
  readonly info: DriveInfo;
  /** Hinweis für die Anzeige: „Einsteigen“ bzw. „Aufsteigen“ in Reichweite, im Fahrzeug „Aussteigen“ (nur fast im Stand). */
  prompt(): HudPrompt | null;
  /** E gedrückt: einsteigen oder aussteigen. Gibt zurück, ob etwas passiert ist. */
  toggle(): boolean;
  enter(): boolean;
  exit(): boolean;
  /** Steigt in das nächste geparkte Fahrzeug im Umkreis ein (setzt den Spieler daneben), ohne Kamerafahrt. Für Bilder und Tests. */
  enterNearest(radius: number, model?: string): boolean;
  /** Setzt das Fahrzeug an eine Stelle (Tests und Bilder): Lage, Kurs und Tempo; nur im Fahrzeug. */
  place(x: number, y: number, heading: number, speed?: number): void;
  /** Eingabe von Hand setzen (Tests); `null` gibt die Tasten wieder frei. */
  hold(input: Partial<DriveInput> | null): void;
  /** Sofort fertig mit der laufenden Kamerafahrt (Tests und Bilder). */
  skipTransition(): void;
  setCamera(mode: CameraMode): void;
  setMood(night: number): void;
  /** Pro Bild nach `player.update`, vor Leben und Welt. */
  update(dt: number, camera: PerspectiveCamera): void;
  dispose(): void;
}

interface Car {
  model: string;
  paint: number;
  spec: CarSpec;
  sim: CarSim;
  hx: number;
  hz: number;
  braking: boolean;
  chase: ChaseState;
  tuning: ChaseTuning;
}

/** Eine Kameralage: Ort, Blickrichtung (Quaternion) und Bildöffnung. */
interface CamPose {
  pos: Vector3;
  quat: Quaternion;
  fov: number;
}

const newPose = (): CamPose => ({ pos: new Vector3(), quat: new Quaternion(), fov: EGO_FOV });
const clonePose = (p: CamPose): CamPose => ({ pos: p.pos.clone(), quat: p.quat.clone(), fov: p.fov });
const smooth = (x: number): number => {
  const t = Math.max(0, Math.min(1, x));
  return t * t * (3 - 2 * t);
};

const lookMatrix = new Matrix4();
const up = new Vector3(0, 1, 0);
const eyeV = new Vector3();
const aimV = new Vector3();
const rightV = new Vector3();
const kickQ = new Quaternion();

/** Blickrichtung von `eye` nach `aim` als Quaternion einer Kamera. */
function lookQuat(out: Quaternion, eye: Vector3, aim: Vector3): void {
  lookMatrix.lookAt(eye, aim, up);
  out.setFromRotationMatrix(lookMatrix);
}

export function createDriving(env: DrivingEnv): Driving {
  const { stage, kiez, life, player, colliders } = env;
  const parked = kiez.props.parked;
  const view: CarView = createCarView();
  stage.scene.add(view.group);
  const rider: RiderView = createRiderView(stage.scene);

  // ----------------------------------------------------------------------------------------- Zustand
  let car: Car | null = null;
  let camMode: CameraMode = 'chase';
  let override: DriveInput | null = null;
  const keys = new Set<string>();
  const look: LookState = { yaw: 0, pitch: 0, idle: 0 };
  let lastMouseYaw = 0;
  let lastMousePitch = 0;
  let crashCooldown = 0;
  let worstImpact = 0;
  const pose: Pose = { x: 0, y: 0, heading: 0 };
  const body = { lift: 0, roll: 0, pitch: 0, wheelSpin: 0, steer: 0 };
  const playerCar: PlayerCar = { x: 0, y: 0, heading: 0, hx: 2, hz: 0.9, vx: 0, vy: 0, struck: 0 };
  let lastPrompt: string | null = null;
  const placement: CameraPlacement = { x: 0, y: 0, height: 0, aimX: 0, aimY: 0, aimHeight: 0 };
  // Kamerafahrten: von einer festen Lage zur gerechneten (Einsteigen, Ansichtswechsel) oder zur Lage des Ego-Blicks
  // (Aussteigen: dann hat `player.update` die Kamera schon gesetzt).
  let transition: { dir: 'in' | 'out'; t: number; dur: number; from: CamPose } | null = null;
  const last = newPose();
  const target = newPose();
  const mixed = newPose();

  const speedBox = document.createElement('div');
  speedBox.className = 'drive-speed';
  speedBox.hidden = true;
  env.container.append(speedBox);

  const info: DriveInfo = {
    active: false,
    camera: 'chase',
    model: null,
    twoWheeled: false,
    speed: 0,
    kmh: 0,
    x: 0,
    y: 0,
    heading: 0,
    steer: 0,
    gear: 1,
    worstImpact: 0,
    transition: false,
  };

  // ----------------------------------------------------------------------------------------- Eingabe
  const onKeyDown = (event: KeyboardEvent) => {
    if (event.target instanceof HTMLInputElement) return;
    if (car && event.code === 'Space') event.preventDefault();
    keys.add(event.code);
    if (car && event.code === 'KeyV' && !event.repeat) {
      driving.setCamera(camMode === 'chase' ? 'far' : camMode === 'far' ? 'hood' : 'chase');
    }
  };
  const onKeyUp = (event: KeyboardEvent) => keys.delete(event.code);
  const onBlur = () => keys.clear();
  window.addEventListener('keydown', onKeyDown);
  window.addEventListener('keyup', onKeyUp);
  window.addEventListener('blur', onBlur);

  const readInput = (): DriveInput => {
    if (override) return override;
    const down = (...codes: string[]) => codes.some((code) => keys.has(code));
    return {
      throttle: down('KeyW', 'ArrowUp') ? 1 : 0,
      brake: down('KeyS', 'ArrowDown') ? 1 : 0,
      steer: (down('KeyA', 'ArrowLeft') ? 1 : 0) - (down('KeyD', 'ArrowRight') ? 1 : 0),
      handbrake: down('Space'),
    };
  };

  // ----------------------------------------------------------------------------------- Fahrzeug finden
  const candidates = (x: number, y: number): CarCandidate[] => {
    const list: CarCandidate[] = parked.near(x, y, 8).map((c) => ({
      id: String(c.id),
      source: 'parked',
      x: c.x,
      y: c.y,
      heading: c.heading,
      hx: c.hx,
      hz: c.hz,
      speed: 0,
    }));
    for (const t of life?.trafficCars(x, y, 8) ?? []) {
      list.push({
        id: String(t.id),
        source: 'traffic',
        x: t.x,
        y: t.y,
        heading: t.heading,
        hx: t.hx,
        hz: t.hz,
        speed: t.speed,
      });
    }
    return list;
  };
  /** Modell eines Kandidaten (für Namen und Hinweis). */
  const modelOf = (candidate: CarCandidate): string => {
    if (candidate.source === 'traffic') {
      const t = life?.trafficCars(candidate.x, candidate.y, 1).find((c) => String(c.id) === candidate.id);
      return MODEL_OF_KIND[t?.kind ?? 'hatch'] ?? 'klein';
    }
    return parked.near(candidate.x, candidate.y, 0.5).find((p) => String(p.id) === candidate.id)?.model ?? 'klein';
  };

  // ------------------------------------------------------------------------------------- Ein- und Aussteigen
  const start = (
    model: string,
    paint: number,
    x: number,
    y: number,
    heading: number,
    speed: number,
    instant: boolean,
  ) => {
    const size = isTwoWheeler(model) ? undefined : vehicleSize(model);
    const spec = specForModel(model, size);
    const sim = createCarSim(createCarState(x, y, heading, speed), kiez.groundAt(x, y));
    const tuning = chaseTuning(spec.length, spec.twoWheeled, camMode);
    car = {
      model: spec.model,
      paint,
      spec,
      sim,
      hx: spec.length / 2,
      hz: spec.width / 2,
      braking: false,
      chase: createChase(heading, tuning),
      tuning,
    };
    // Kamerafahrt vom Ego-Blick (die Kamera steht noch dort) zur Verfolgerkamera.
    transition = null;
    if (!instant) {
      transition = {
        dir: 'in',
        t: 0,
        dur: TRANSITION_SECONDS,
        from: { pos: stage.camera.position.clone(), quat: stage.camera.quaternion.clone(), fov: stage.camera.fov },
      };
    }
    playerCar.hx = car.hx;
    playerCar.hz = car.hz;
    playerCar.struck = 0;
    worstImpact = 0;
    view.show(spec.model, paint);
    if (spec.twoWheeled) rider.show(spec.model as 'bike' | 'escooter', instant);
    player.setDriving(true);
    player.yaw = 0;
    player.pitch = 0;
    lastMouseYaw = 0;
    lastMousePitch = 0;
    look.yaw = 0;
    look.pitch = 0;
    look.idle = 0;
    crashCooldown = 0;
    life?.setPlayerCar(playerCar);
    syncPlayerCar();
    speedBox.hidden = false;
    info.twoWheeled = spec.twoWheeled;
    env.onMode?.(true);
  };

  const enterCandidate = (candidate: CarCandidate, instant = false): boolean => {
    if (candidate.source === 'parked') {
      const taken = parked.take(Number(candidate.id));
      if (!taken) return false;
      start(taken.model, taken.paint, taken.x, taken.y, taken.heading, 0, instant);
      env.addHeat(isRideModel(taken.model) ? HEAT_STEAL_PARKED * 0.3 : HEAT_STEAL_PARKED);
      return true;
    }
    const taken = life?.takeTrafficCar(Number(candidate.id));
    if (!taken) return false;
    const model = MODEL_OF_KIND[taken.kind] ?? 'klein';
    start(model, taken.paint, taken.x, taken.y, taken.heading, taken.speed, instant);
    env.addHeat(isRideModel(model) ? HEAT_STEAL_TRAFFIC * 0.4 : HEAT_STEAL_TRAFFIC);
    return true;
  };

  const nearby = (): { car: CarCandidate; distance: number } | null => {
    if (car || kiez.interiors.inside) return null;
    return pickCar(candidates(player.x, player.y), player.x, player.y, player.yaw);
  };

  /** Stelle neben dem Fahrzeug, an der der Spieler frei steht: links (Fahrerseite), rechts, hinten. */
  const exitSpot = (c: Car, p: { x: number; y: number; heading: number }): { x: number; y: number } => {
    const cos = Math.cos(p.heading);
    const sin = Math.sin(p.heading);
    const tries: [number, number][] = [
      [0.1, c.hz + 0.75],
      [0.1, -(c.hz + 0.75)],
      [-(c.hx + 0.8), 0],
      [c.hx + 0.8, 0],
      [-(c.hx + 0.8), c.hz + 0.75],
    ];
    const free = (x: number, y: number): boolean => {
      let blocked = false;
      kiez.collision.near(x, y, player.radius + 0.1, (s) => {
        if (!blocked && segmentDistance(x, y, s.ax, s.ay, s.bx, s.by).d < player.radius + 0.05) blocked = true;
      });
      if (blocked) return false;
      colliders.near(x, y, 1.5, (b) => {
        if (b.id === PLAYER_CAR_ID || blocked) return;
        if (
          Math.hypot(b.x - x, b.y - y) <
          (b.kind === 'circle' ? b.r + player.radius : Math.min(b.hx, b.hz) + player.radius)
        )
          blocked = true;
      });
      return !blocked && Math.abs(x) < kiez.data.half - 4 && Math.abs(y) < kiez.data.half - 4;
    };
    for (const [forward, left] of tries) {
      const x = p.x + cos * forward - sin * left;
      const y = p.y + sin * forward + cos * left;
      if (free(x, y)) return { x, y };
    }
    return { x: p.x - sin * (c.hz + 0.75) + cos * 0.1, y: p.y + cos * (c.hz + 0.75) + sin * 0.1 };
  };

  const leave = (): boolean => {
    if (!car) return false;
    const limit = car.spec.twoWheeled ? EXIT_MAX_SPEED_RIDE : EXIT_MAX_SPEED;
    if (speedOf(car.sim.state) > limit) return false;
    const s = car.sim.state;
    const spot = exitSpot(car, s);
    // Als Hindernis (Rad: abgestellt) stehen lassen: gleiches Modell, gleicher Lack, dort, wo es steht.
    parked.put({ model: car.model, x: s.x, y: s.y, heading: s.heading, paint: car.paint });
    life?.setPlayerCar(null);
    view.hide();
    rider.hide();
    speedBox.hidden = true;
    // Kamerafahrt vom Verfolger zurück in den Ego-Blick am Ausstieg: `update` setzt sie, sobald `player.update` gelaufen ist.
    transition = { dir: 'out', t: 0, dur: TRANSITION_SECONDS, from: clonePose(last) };
    player.setDriving(false);
    // Der Spieler steht neben der Tür und sieht in Fahrtrichtung.
    const ahead: [number, number, number] = [spot.x + Math.cos(s.heading) * 6, spot.y + Math.sin(s.heading) * 6, 1.4];
    player.lookFrom([spot.x, spot.y, 0], ahead);
    car = null;
    info.active = false;
    info.model = null;
    info.twoWheeled = false;
    env.onMode?.(false);
    return true;
  };

  const syncPlayerCar = () => {
    if (!car) return;
    const s = car.sim.state;
    const v = worldVelocity(s);
    playerCar.x = s.x;
    playerCar.y = s.y;
    playerCar.heading = s.heading;
    playerCar.vx = v.vx;
    playerCar.vy = v.vy;
  };

  // ------------------------------------------------------------------------------------------------ Kamera
  /** Rechnet die Kameralage des Modus `camMode` in `target` (Szenenkoordinaten). */
  const aimCamera = (c: Car, dt: number): void => {
    const s = c.sim.state;
    const chaseTarget: ChaseTarget = {
      x: pose.x,
      y: pose.y,
      heading: pose.heading,
      u: s.u,
      v: s.v,
      r: s.r,
      topSpeed: c.spec.topSpeed,
    };
    const kick = player.kickOffset;
    if (camMode === 'hood') {
      // Haubenkamera: starr am Fahrzeug, die Maus schaut sich um (kehrt zurück), das Auto nickt leicht mit.
      const p = hoodPoint(pose.x, pose.y, pose.heading, c.spec.length);
      const eyeHeight = body.lift + (c.spec.twoWheeled ? 1.55 : c.spec.height * 0.8);
      eyeV.set(p.x, eyeHeight, -p.y);
      const yaw = pose.heading + look.yaw;
      const pitch = look.pitch - body.pitch * 0.6 + kick.pitch;
      const cp = Math.cos(pitch);
      aimV.set(eyeV.x + Math.cos(yaw) * cp, eyeV.y + Math.sin(pitch), eyeV.z - Math.sin(yaw) * cp);
      target.pos.copy(eyeV);
      lookQuat(target.quat, eyeV, aimV);
      target.fov = EGO_FOV + (c.chase.fov - c.tuning.fov);
      stepChase(c.chase, c.tuning, chaseTarget, dt);
      return;
    }
    // Verfolger: Wand hinter der Kamera prüfen (mit der Blickrichtung des letzten Bildes).
    const share = Math.min(1, Math.abs(s.u) / Math.max(1, c.spec.topSpeed));
    const want = c.tuning.back + c.tuning.pull * share ** 1.3;
    const azimuth = c.chase.yaw + look.yaw;
    const wall = clearDistance(
      kiez.collision,
      { x: pose.x, y: pose.y },
      { x: pose.x - Math.cos(azimuth) * (want + 0.4), y: pose.y - Math.sin(azimuth) * (want + 0.4) },
      0.45,
    );
    stepChase(c.chase, c.tuning, chaseTarget, dt, wall - 0.3);
    placeChase(c.chase, c.tuning, chaseTarget, look, placement);
    // Nicht in den Boden: Höhe über dem Boden an der Stelle der Kamera.
    const ground = kiez.groundAt(placement.x, placement.y);
    const height = Math.max(body.lift + placement.height, ground + 0.55);
    eyeV.set(placement.x, height, -placement.y);
    aimV.set(placement.aimX, body.lift + placement.aimHeight, -placement.aimY);
    target.pos.copy(eyeV);
    lookQuat(target.quat, eyeV, aimV);
    // Kleiner Ruck bei Stößen (klingt ab): zur Seite und nach oben.
    if (kick.pitch !== 0 || kick.yaw !== 0) {
      kickQ.setFromAxisAngle(up, kick.yaw * 0.6);
      target.quat.premultiply(kickQ);
      kickQ.setFromAxisAngle(rightV.set(1, 0, 0).applyQuaternion(target.quat), kick.pitch * 0.6);
      target.quat.premultiply(kickQ);
    }
    target.fov = c.chase.fov;
  };

  /** Setzt die Kamera: gerechnete Lage, bei laufender Kamerafahrt gemischt mit der Ausgangslage. */
  const finish = (camera: PerspectiveCamera, dt: number, toPose: CamPose): void => {
    let result = toPose;
    if (transition) {
      transition.t += dt;
      const k = smooth(transition.t / transition.dur);
      mixed.pos.lerpVectors(transition.from.pos, toPose.pos, k);
      mixed.quat.copy(transition.from.quat).slerp(toPose.quat, k);
      mixed.fov = transition.from.fov + (toPose.fov - transition.from.fov) * k;
      result = mixed;
      if (transition.t >= transition.dur) transition = null;
    }
    camera.position.copy(result.pos);
    camera.quaternion.copy(result.quat);
    if (Math.abs(camera.fov - result.fov) > 0.02) {
      camera.fov = result.fov;
      camera.updateProjectionMatrix();
    }
    // Die Lage, mit der das nächste Bild (oder der Rückweg beim Aussteigen) weitermacht, ist die gesetzte.
    last.pos.copy(camera.position);
    last.quat.copy(camera.quaternion);
    last.fov = camera.fov;
    info.transition = transition !== null;
  };

  // ----------------------------------------------------------------------------------------- Öffentlich
  const driving: Driving = {
    get active() {
      return car !== null;
    },
    info,
    prompt() {
      if (car) {
        const limit = car.spec.twoWheeled ? EXIT_MAX_SPEED_RIDE : EXIT_MAX_SPEED;
        if (speedOf(car.sim.state) > limit) return null;
        return {
          key: 'E',
          text: car.spec.twoWheeled ? 'Absteigen' : 'Aussteigen',
          target: CAR_NAMES[car.model] ?? 'Fahrzeug',
        };
      }
      const found = nearby();
      if (!found) return null;
      const model = modelOf(found.car);
      return { key: 'E', text: isRideModel(model) ? 'Aufsteigen' : 'Einsteigen', target: CAR_NAMES[model] ?? 'Auto' };
    },
    toggle() {
      if (car) return leave();
      return driving.enter();
    },
    enter() {
      const found = nearby();
      return found ? enterCandidate(found.car) : false;
    },
    exit: leave,
    enterNearest(radius, model) {
      let best: ReturnType<typeof parked.near>[number] | null = null;
      let bestD = Number.POSITIVE_INFINITY;
      for (const c of parked.near(player.x, player.y, radius)) {
        // Ohne Modell: nur Autos (Rad und Roller stehen überall herum und würden sonst das Auto verdrängen).
        if (model ? c.model !== model : isRideModel(c.model)) continue;
        const d = Math.hypot(c.x - player.x, c.y - player.y);
        if (d < bestD) {
          bestD = d;
          best = c;
        }
      }
      if (!best) return false;
      return enterCandidate(
        {
          id: String(best.id),
          source: 'parked',
          x: best.x,
          y: best.y,
          heading: best.heading,
          hx: best.hx,
          hz: best.hz,
          speed: 0,
        },
        true,
      );
    },
    place(x, y, heading, speed = 0) {
      if (!car) return;
      car.sim = createCarSim(createCarState(x, y, heading, speed), kiez.groundAt(x, y));
      worstImpact = 0;
      pose.x = x;
      pose.y = y;
      pose.heading = heading;
      car.chase = createChase(heading, car.tuning);
      syncPlayerCar();
    },
    hold(input) {
      override = input ? { ...NO_INPUT, ...input } : null;
    },
    skipTransition() {
      transition = null;
      info.transition = false;
    },
    setCamera(mode) {
      if (mode === camMode) return;
      camMode = mode;
      info.camera = mode;
      look.yaw = 0;
      look.pitch = 0;
      player.yaw = 0;
      player.pitch = 0;
      lastMouseYaw = 0;
      lastMousePitch = 0;
      if (!car) return;
      car.tuning = chaseTuning(car.spec.length, car.spec.twoWheeled, mode);
      // Der Fahrer sitzt in der Haubenkamera im Bild des Fahrers selbst: Er ist dort nicht zu sehen.
      if (car.spec.twoWheeled) {
        if (mode === 'hood') rider.hide(true);
        else rider.show(car.spec.model as 'bike' | 'escooter');
      }
      // Weiche Kamerafahrt von der jetzigen zur neuen Ansicht.
      transition = { dir: 'in', t: 0, dur: SWITCH_SECONDS, from: clonePose(last) };
    },
    setMood(value) {
      view.setNight(value);
      rider.setNight(value);
    },
    update(dt, camera) {
      if (!car) {
        // Der Fahrer steigt noch ab (kurze Bewegung), das Fahrzeug steht schon.
        rider.tick(dt);
        // Aussteigen: Der Ego-Blick steht (von `player.update`), die Kamera fährt von der letzten Lage der Verfolgerkamera hin.
        if (transition?.dir === 'out') {
          target.pos.copy(camera.position);
          target.quat.copy(camera.quaternion);
          target.fov = EGO_FOV;
          finish(camera, dt, target);
        }
        return;
      }
      const c = car;
      // Mausblick: `player.yaw/pitch` sind der Versatz zur Verfolgerkamera; er kehrt nach Ruhe weich zurück.
      const moved = Math.abs(player.yaw - lastMouseYaw) > 1e-4 || Math.abs(player.pitch - lastMousePitch) > 1e-4;
      look.yaw = player.yaw;
      look.pitch = player.pitch;
      relaxLook(look, dt, moved);
      player.yaw = look.yaw;
      player.pitch = look.pitch;
      lastMouseYaw = look.yaw;
      lastMousePitch = look.pitch;

      // Ein getroffener Passant nimmt etwas Tempo (das Leben zählt die Treffer).
      if ((playerCar.struck ?? 0) > 0) {
        const n = playerCar.struck ?? 0;
        playerCar.struck = 0;
        c.sim.state.u *= PERSON_DRAG ** Math.min(3, n);
        bump(c.sim, 3, 0);
      }
      const input = readInput();
      crashCooldown = Math.max(0, crashCooldown - dt);
      advanceCar(
        c.sim,
        c.spec,
        input,
        dt,
        (state) => {
          const crash = resolveCar(state, c.hx, c.hz, {
            walls: kiez.collision,
            dynamic: colliders,
            skipId: PLAYER_CAR_ID,
            // Leute sind keine Wände: Wer im Weg steht, weicht aus oder fällt hin (life/index.ts), nie bleibt man hängen.
            solidCircles: false,
            half: kiez.data.half,
          });
          if (crash.impact > 1.5) {
            worstImpact = Math.max(worstImpact, crash.impact);
            bump(c.sim, crash.impact, Math.sign(-state.r || 1));
            // Zweiräder halten bei einem harten Aufprall an (sie fallen nicht um, man bleibt sitzen).
            if (c.spec.twoWheeled && crash.impact > BIKE_STOP_IMPACT) {
              state.u = 0;
              state.v = 0;
              state.r = 0;
            }
            if (crashCooldown <= 0) {
              crashCooldown = 0.35;
              player.kick(
                Math.min(0.05, 0.008 + crash.impact * 0.003),
                (crash.impact > 4 ? 1 : 0.4) * Math.sign(-state.r || 1) * 0.01,
              );
              if (crash.impact > CRASH_HEAT_SPEED) env.addHeat(HEAT_CRASH);
            }
          }
        },
        kiez.groundAt,
      );
      carPose(c.sim, pose);
      bodyPose(c.sim, body);
      syncPlayerCar();

      const s = c.sim.state;
      c.braking = (input.brake > 0 && s.u > 0.3) || (input.handbrake && !c.spec.twoWheeled);
      // Im Stand neigt sich das Rad zum Standbein, auf dem der Fahrer steht (der Fahrer setzt den Fuß dort auf).
      if (c.spec.twoWheeled) body.roll -= rider.standLean;
      view.place({
        x: pose.x,
        y: pose.y,
        heading: pose.heading,
        lift: body.lift,
        roll: body.roll,
        pitch: body.pitch,
        braking: c.braking,
        length: c.spec.length,
        twoWheeled: c.spec.twoWheeled,
        steer: body.steer,
        wheelSpin: body.wheelSpin,
        wheelRadius: c.spec.wheelRadius,
        handbrake: input.handbrake && !c.spec.twoWheeled,
        groundAt: kiez.groundAt,
        crank: rider.crank,
      });
      if (c.spec.twoWheeled) {
        rider.place(
          {
            x: pose.x,
            y: pose.y,
            heading: pose.heading,
            lift: body.lift,
            roll: body.roll,
            pitch: body.pitch,
            speed: s.u,
            steer: body.steer,
            spin: body.wheelSpin,
            throttle: input.throttle,
            brake: input.brake,
            // Im Stand setzt der Fahrer den rechten Fuß auf den Boden neben dem Rad (an einer Kante liegt er höher oder tiefer).
            footGround:
              kiez.groundAt(pose.x + Math.sin(pose.heading) * 0.35, pose.y - Math.cos(pose.heading) * 0.35) - body.lift,
          },
          dt,
        );
      }
      aimCamera(c, dt);
      finish(camera, dt, target);

      info.active = true;
      info.model = c.model;
      info.speed = speedOf(s);
      info.kmh = Math.round(info.speed * 3.6);
      info.x = s.x;
      info.y = s.y;
      info.heading = s.heading;
      info.steer = s.steer;
      info.gear = s.gear;
      info.worstImpact = worstImpact;
      info.camera = camMode;
      const text = `${info.kmh} km/h`;
      if (text !== lastPrompt) {
        lastPrompt = text;
        speedBox.textContent = text;
      }
    },
    dispose() {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.removeEventListener('blur', onBlur);
      speedBox.remove();
      stage.scene.remove(view.group);
      view.dispose();
      rider.dispose();
    },
  };
  return driving;
}
