// Autos klauen: einsteigen, fahren, aussteigen (Wunsch des Spielers). Dieses Modul verbindet die reine Rechnung
// (model.ts Fahrphysik, collide.ts Stöße, target.ts Zielsuche, rig.ts Kamera) mit der Welt:
//   - ein geparktes Auto verschwindet aus den Instanzen (world/cars.ts `ParkedCars`) und wird zum fahrbaren Objekt,
//     ein Auto aus dem Verkehr kommt über `life.takeTrafficCar` (der Fahrer steigt aus und rennt weg);
//   - das Auto fährt in festen Schritten (DRIVE_STEP), das Bild interpoliert; die Kamera sitzt am Fahrersitz oder
//     hängt als Verfolger dahinter (V);
//   - beim Aussteigen (E, nur fast im Stand) bleibt es als Hindernis stehen (`ParkedCars.put`).
// Tasten: W Gas, S Bremse und Rückwärts, A D Lenken, Leertaste Handbremse, V Kamera, E ein- und aussteigen.

import {
  BoxGeometry,
  Color,
  CylinderGeometry,
  DirectionalLight,
  Group,
  HemisphereLight,
  Mesh,
  MeshStandardMaterial,
  PerspectiveCamera,
  Scene,
  TorusGeometry,
} from 'three';
import type { HudPrompt } from '../ego/hud';
import type { DynamicColliders } from '../engine/colliders';
import type { Player } from '../engine/player';
import type { Stage } from '../engine/stage';
import { type Life, PLAYER_CAR_ID, type PlayerCar, RUN_OVER_SPEED } from '../life';
import { blend } from '../life/chassis';
import { segmentDistance } from '../world/geo';
import type { Kiez } from '../world/kiez';
import { vehicleSize } from '../world/vehicles';
import { type CarView, createCarView } from './carView';
import { resolveCar } from './collide';
import {
  advanceCar,
  type CarSim,
  type CarSpec,
  carPose,
  carSpecFor,
  createCarSim,
  createCarState,
  type DriveInput,
  KIND_OF_MODEL,
  NO_INPUT,
  type Pose,
  speedOf,
  worldVelocity,
} from './model';
import { chaseDistance, clearDistance, type LookState, relaxLook, seatPoint } from './rig';
import { CAR_NAMES, type CarCandidate, pickCar } from './target';

/** Ab diesem Tempo (m/s) steigt man nicht aus. */
export const EXIT_MAX_SPEED = 2.5;
/** Grundwert der Bildöffnung und wie viel sie bei Höchsttempo weiter wird (Grad). */
const BASE_FOV = 68;
const FOV_BOOST = 7;
/** Neigen und Nicken des Aufbaus (wie beim Verkehr) und wie viel davon die Kamera mitmacht. */
const TILT = { roll: 0.012, rollMax: 0.06, pitch: 0.007, pitchMax: 0.04 };
const CAMERA_ROLL = 0.35;
const CAMERA_PITCH = 0.45;
/** Aufmerksamkeit: Zuwachs beim Klauen (geparkt, aus dem Verkehr) und bei einem harten Stoß. */
export const HEAT_STEAL_PARKED = 0.3;
export const HEAT_STEAL_TRAFFIC = 0.5;
export const HEAT_CRASH = 0.05;
const CRASH_HEAT_SPEED = 6;

const MODEL_OF_KIND: Readonly<Record<string, string>> = {
  hatch: 'klein',
  sedan: 'limousine',
  van: 'van',
  taxi: 'taxi',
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
  /** Der Spieler sitzt jetzt im Auto (Hände weg) oder steigt aus. */
  onMode?(driving: boolean): void;
}

export interface DriveInfo {
  active: boolean;
  camera: 'cockpit' | 'chase';
  model: string | null;
  /** Tempo in m/s und km/h. */
  speed: number;
  kmh: number;
  x: number;
  y: number;
  heading: number;
  steer: number;
  /** Stärkster Stoß seit dem Einsteigen (m/s). */
  worstImpact: number;
}

export interface Driving {
  readonly active: boolean;
  readonly info: DriveInfo;
  /** Hinweis für die Anzeige: „Einsteigen“ in Reichweite eines Autos, im Auto „Aussteigen“ (nur fast im Stand). */
  prompt(): HudPrompt | null;
  /** E gedrückt: einsteigen oder aussteigen. Gibt zurück, ob etwas passiert ist. */
  toggle(): boolean;
  enter(): boolean;
  exit(): boolean;
  /** Steigt in das nächste geparkte Auto im Umkreis ein (setzt den Spieler daneben). Für Bilder und Tests. */
  enterNearest(radius: number): boolean;
  /** Setzt das Auto an eine Stelle (Tests und Bilder): Lage, Kurs und Tempo; nur im Auto. */
  place(x: number, y: number, heading: number, speed?: number): void;
  /** Eingabe von Hand setzen (Tests); `null` gibt die Tasten wieder frei. */
  hold(input: Partial<DriveInput> | null): void;
  setCamera(mode: 'cockpit' | 'chase'): void;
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
  roll: number;
  pitch: number;
  lift: number;
  braking: boolean;
  accelSmooth: number;
}

export function createDriving(env: DrivingEnv): Driving {
  const { stage, kiez, life, player, colliders } = env;
  const parked = kiez.props.parked;
  const view: CarView = createCarView();
  stage.scene.add(view.group);

  // ---------------------------------------------------------------------------------------- Armaturenbrett
  // Ein Lenkrad vor der Kamera (eigene Ebene, damit es nie in Wänden steckt). Lenkwinkel dreht das Rad mit.
  const dash = createDash();
  const dashLayer = stage.addOverlay(dash.scene, dash.camera);

  // ----------------------------------------------------------------------------------------- Zustand
  let car: Car | null = null;
  let camMode: 'cockpit' | 'chase' = 'cockpit';
  let night = 0;
  let override: DriveInput | null = null;
  const keys = new Set<string>();
  const look: LookState = { yaw: 0, pitch: 0, idle: 0 };
  let lastMouseYaw = 0;
  let lastMousePitch = 0;
  let chaseYaw = 0;
  let chaseBack = 6;
  let fov = BASE_FOV;
  let crashCooldown = 0;
  let worstImpact = 0;
  const pose: Pose = { x: 0, y: 0, heading: 0 };
  const playerCar: PlayerCar = { x: 0, y: 0, heading: 0, hx: 2, hz: 0.9, vx: 0, vy: 0 };
  let lastPrompt: string | null = null;

  const speedBox = document.createElement('div');
  speedBox.className = 'drive-speed';
  speedBox.hidden = true;
  env.container.append(speedBox);

  const info: DriveInfo = {
    active: false,
    camera: 'cockpit',
    model: null,
    speed: 0,
    kmh: 0,
    x: 0,
    y: 0,
    heading: 0,
    steer: 0,
    worstImpact: 0,
  };

  // ----------------------------------------------------------------------------------------- Eingabe
  const onKeyDown = (event: KeyboardEvent) => {
    if (event.target instanceof HTMLInputElement) return;
    if (car && event.code === 'Space') event.preventDefault();
    keys.add(event.code);
    if (car && event.code === 'KeyV' && !event.repeat) driving.setCamera(camMode === 'cockpit' ? 'chase' : 'cockpit');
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

  // ----------------------------------------------------------------------------------- Auto finden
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
  const nameOf = (candidate: CarCandidate): string => {
    if (candidate.source === 'traffic') {
      const t = life?.trafficCars(candidate.x, candidate.y, 1).find((c) => String(c.id) === candidate.id);
      return CAR_NAMES[MODEL_OF_KIND[t?.kind ?? 'hatch']] ?? 'Auto';
    }
    const c = parked.near(candidate.x, candidate.y, 0.5).find((p) => String(p.id) === candidate.id);
    return CAR_NAMES[c?.model ?? ''] ?? 'Auto';
  };

  // ------------------------------------------------------------------------------------- Ein- und Aussteigen
  const start = (model: string, paint: number, x: number, y: number, heading: number, speed: number) => {
    const size = vehicleSize(model);
    const kind = KIND_OF_MODEL[model] ?? 'hatch';
    const spec: CarSpec = { ...carSpecFor(kind, size.height), length: size.length, width: size.width };
    const sim = createCarSim(createCarState(x, y, heading, speed));
    car = {
      model,
      paint,
      spec,
      sim,
      hx: size.length / 2,
      hz: size.width / 2,
      roll: 0,
      pitch: 0,
      lift: 0,
      braking: false,
      accelSmooth: 0,
    };
    playerCar.hx = car.hx;
    playerCar.hz = car.hz;
    worstImpact = 0;
    view.show(model, paint);
    player.setDriving(true);
    player.yaw = 0;
    player.pitch = 0;
    lastMouseYaw = 0;
    lastMousePitch = 0;
    look.yaw = 0;
    look.pitch = 0;
    look.idle = 0;
    chaseYaw = heading;
    chaseBack = chaseDistance(size.length).back;
    crashCooldown = 0;
    life?.setPlayerCar(playerCar);
    syncPlayerCar();
    dashLayer.setEnabled(camMode === 'cockpit');
    view.setBodyVisible(camMode !== 'cockpit');
    speedBox.hidden = false;
    env.onMode?.(true);
  };

  const enterCandidate = (candidate: CarCandidate): boolean => {
    if (candidate.source === 'parked') {
      const taken = parked.take(Number(candidate.id));
      if (!taken) return false;
      start(taken.model, taken.paint, taken.x, taken.y, taken.heading, 0);
      env.addHeat(HEAT_STEAL_PARKED);
      return true;
    }
    const taken = life?.takeTrafficCar(Number(candidate.id));
    if (!taken) return false;
    start(MODEL_OF_KIND[taken.kind] ?? 'klein', taken.paint, taken.x, taken.y, taken.heading, taken.speed);
    env.addHeat(HEAT_STEAL_TRAFFIC);
    return true;
  };

  const nearby = (): { car: CarCandidate; distance: number } | null => {
    if (car || kiez.interiors.inside) return null;
    return pickCar(candidates(player.x, player.y), player.x, player.y, player.yaw);
  };

  /** Stelle neben dem Auto, an der der Spieler frei steht: links (Fahrerseite), rechts, hinten. */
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
    if (speedOf(car.sim.state) > EXIT_MAX_SPEED) return false;
    const s = car.sim.state;
    const spot = exitSpot(car, s);
    // Als Hindernis stehen lassen: gleiches Modell, gleicher Lack, dort, wo es steht.
    parked.put({ model: car.model, x: s.x, y: s.y, heading: s.heading, paint: car.paint });
    life?.setPlayerCar(null);
    view.hide();
    dashLayer.setEnabled(false);
    speedBox.hidden = true;
    player.setDriving(false);
    stage.camera.fov = BASE_FOV;
    stage.camera.updateProjectionMatrix();
    fov = BASE_FOV;
    stage.camera.rotation.z = 0;
    // Der Spieler steht neben der Tür und sieht in Fahrtrichtung.
    const ahead: [number, number, number] = [spot.x + Math.cos(s.heading) * 6, spot.y + Math.sin(s.heading) * 6, 1.4];
    player.lookFrom([spot.x, spot.y, 0], ahead);
    car = null;
    info.active = false;
    info.model = null;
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

  // ------------------------------------------------------------------------------------------ Bild
  const groundUnder = (x: number, y: number, heading: number, hx: number, hz: number): number => {
    const c = Math.cos(heading);
    const s = Math.sin(heading);
    let sum = 0;
    for (const [lx, lz] of [
      [hx * 0.7, hz * 0.8],
      [hx * 0.7, -hz * 0.8],
      [-hx * 0.7, hz * 0.8],
      [-hx * 0.7, -hz * 0.8],
    ])
      sum += kiez.groundAt(x + lx * c - lz * s, y + lx * s + lz * c);
    return sum / 4;
  };

  const placeCamera = (camera: PerspectiveCamera, c: Car, dt: number) => {
    const s = c.sim.state;
    const top = c.spec.topSpeed;
    // Tempo weitet den Blick ein wenig.
    const wantFov = BASE_FOV + FOV_BOOST * Math.min(1, Math.abs(s.u) / top) ** 1.5;
    fov += (wantFov - fov) * blend(dt, 0.4);
    if (Math.abs(camera.fov - fov) > 0.05) {
      camera.fov = fov;
      camera.updateProjectionMatrix();
    }
    const kick = player.kickOffset;
    if (camMode === 'cockpit') {
      const seat = seatPoint(pose, c.spec.length);
      const eye = c.lift + 0.44 * c.spec.height + 0.5;
      camera.position.set(seat.x, eye, -seat.y);
      camera.rotation.set(
        look.pitch - c.pitch * CAMERA_PITCH + kick.pitch,
        pose.heading - Math.PI / 2 + look.yaw + kick.yaw,
        c.roll * CAMERA_ROLL,
      );
      dash.update(s.steer, night, fov);
      return;
    }
    // Verfolger: Die Blickrichtung folgt dem Kurs des Autos mit Verzögerung, die Maus kreist darum.
    chaseYaw = followAngle(chaseYaw, pose.heading, blend(dt, 0.35));
    const orbit = chaseYaw + look.yaw;
    const { back, up } = chaseDistance(c.spec.length);
    const rise = up + Math.max(0, look.pitch) * 3;
    const dx = Math.cos(orbit);
    const dy = Math.sin(orbit);
    const target = { x: pose.x - dx * back, y: pose.y - dy * back };
    // Vor einer Wand näher heran (sofort), danach langsam wieder zurück.
    const clear = clearDistance(kiez.collision, { x: pose.x, y: pose.y }, target, 0.45);
    const wanted = Math.min(back, clear);
    chaseBack = wanted < chaseBack ? wanted : chaseBack + (wanted - chaseBack) * blend(dt, 0.8);
    const cx = pose.x - dx * chaseBack;
    const cy = pose.y - dy * chaseBack;
    const height = c.lift + 0.4 + rise * (chaseBack / back);
    camera.position.set(cx, height, -cy);
    // Blick auf einen Punkt etwas über der Mitte des Autos.
    const tx = pose.x;
    const tz = -pose.y;
    const ty = c.lift + 1.0;
    const ddx = tx - cx;
    const ddz = tz + cy;
    camera.rotation.set(
      Math.atan2(ty - height, Math.hypot(ddx, ddz)) + kick.pitch,
      Math.atan2(-ddx, -ddz) + kick.yaw,
      0,
    );
  };

  // ----------------------------------------------------------------------------------------- Öffentlich
  const driving: Driving = {
    get active() {
      return car !== null;
    },
    info,
    prompt() {
      if (car) {
        if (speedOf(car.sim.state) > EXIT_MAX_SPEED) return null;
        return { key: 'E', text: 'Aussteigen', target: CAR_NAMES[car.model] ?? 'Auto' };
      }
      const found = nearby();
      return found ? { key: 'E', text: 'Einsteigen', target: nameOf(found.car) } : null;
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
    enterNearest(radius) {
      let best: ReturnType<typeof parked.near>[number] | null = null;
      let bestD = Number.POSITIVE_INFINITY;
      for (const c of parked.near(player.x, player.y, radius)) {
        const d = Math.hypot(c.x - player.x, c.y - player.y);
        if (d < bestD) {
          bestD = d;
          best = c;
        }
      }
      if (!best) return false;
      return enterCandidate({
        id: String(best.id),
        source: 'parked',
        x: best.x,
        y: best.y,
        heading: best.heading,
        hx: best.hx,
        hz: best.hz,
        speed: 0,
      });
    },
    place(x, y, heading, speed = 0) {
      if (!car) return;
      car.sim.state = createCarState(x, y, heading, speed);
      car.sim.prev = { x, y, heading };
      car.sim.acc = 0;
      car.roll = 0;
      car.pitch = 0;
      worstImpact = 0;
      pose.x = x;
      pose.y = y;
      pose.heading = heading;
      chaseYaw = heading;
      syncPlayerCar();
    },
    hold(input) {
      override = input ? { ...NO_INPUT, ...input } : null;
    },
    setCamera(mode) {
      camMode = mode;
      info.camera = mode;
      dashLayer.setEnabled(car !== null && mode === 'cockpit');
      view.setBodyVisible(mode !== 'cockpit');
      if (car && mode === 'chase') {
        chaseYaw = pose.heading;
        chaseBack = chaseDistance(car.spec.length).back;
        player.yaw = 0;
        player.pitch = 0;
        lastMouseYaw = 0;
        lastMousePitch = 0;
        look.yaw = 0;
        look.pitch = 0;
      }
      if (car && mode === 'cockpit') {
        player.yaw = 0;
        player.pitch = 0;
        lastMouseYaw = 0;
        lastMousePitch = 0;
        look.yaw = 0;
        look.pitch = 0;
      }
    },
    setMood(value) {
      night = value;
      view.setNight(value);
    },
    update(dt, camera) {
      if (!car) return;
      const c = car;
      // Mausblick: `player.yaw/pitch` sind der Versatz zum Auto; er kehrt weich zurück, wenn die Maus ruht.
      const moved = Math.abs(player.yaw - lastMouseYaw) > 1e-4 || Math.abs(player.pitch - lastMousePitch) > 1e-4;
      look.yaw = player.yaw;
      look.pitch = player.pitch;
      relaxLook(look, dt, moved);
      player.yaw = look.yaw;
      player.pitch = look.pitch;
      lastMouseYaw = look.yaw;
      lastMousePitch = look.pitch;

      const input = readInput();
      crashCooldown = Math.max(0, crashCooldown - dt);
      advanceCar(c.sim, c.spec, input, dt, (state) => {
        const crash = resolveCar(state, c.hx, c.hz, {
          walls: kiez.collision,
          dynamic: colliders,
          skipId: PLAYER_CAR_ID,
          solidCircles: speedOf(state) < RUN_OVER_SPEED,
          half: kiez.data.half,
        });
        if (crash.impact > 1.5) {
          worstImpact = Math.max(worstImpact, crash.impact);
          if (crashCooldown <= 0) {
            crashCooldown = 0.35;
            player.kick(
              Math.min(0.07, 0.012 + crash.impact * 0.004),
              (crash.impact > 4 ? 1 : 0.4) * Math.sign(-state.r || 1) * 0.012,
            );
            if (crash.impact > CRASH_HEAT_SPEED) env.addHeat(HEAT_CRASH);
          }
        }
      });
      carPose(c.sim, pose);
      syncPlayerCar();

      // Aufbau neigt sich weich (wie beim Verkehr), Höhe folgt dem Boden.
      const s = c.sim.state;
      const rollGoal = Math.max(-TILT.rollMax, Math.min(TILT.rollMax, s.lateral * TILT.roll));
      c.accelSmooth += (s.accel - c.accelSmooth) * blend(dt, 0.12);
      const pitchGoal = Math.max(-TILT.pitchMax, Math.min(TILT.pitchMax, c.accelSmooth * TILT.pitch));
      c.roll += (rollGoal - c.roll) * blend(dt, 0.18);
      c.pitch += (pitchGoal - c.pitch) * blend(dt, 0.2);
      c.lift += (groundUnder(pose.x, pose.y, pose.heading, c.hx, c.hz) - c.lift) * blend(dt, 0.1);
      c.braking = input.brake > 0 && s.u > 0.3;
      view.place({
        x: pose.x,
        y: pose.y,
        heading: pose.heading,
        lift: c.lift,
        roll: c.roll,
        pitch: c.pitch,
        braking: c.braking || input.handbrake,
        length: c.spec.length,
      });
      placeCamera(camera, c, dt);

      info.active = true;
      info.model = c.model;
      info.speed = speedOf(s);
      info.kmh = Math.round(info.speed * 3.6);
      info.x = s.x;
      info.y = s.y;
      info.heading = s.heading;
      info.steer = s.steer;
      info.worstImpact = worstImpact;
      const text = `${Math.round(info.speed * 3.6)} km/h`;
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
      dash.dispose();
    },
  };
  return driving;
}

/** Winkel zu einem Ziel hin auf dem kurzen Weg, um den Anteil k. */
function followAngle(from: number, to: number, k: number): number {
  return from + angleTo(from, to) * k;
}
function angleTo(from: number, to: number): number {
  let d = (to - from) % (Math.PI * 2);
  if (d > Math.PI) d -= Math.PI * 2;
  if (d < -Math.PI) d += Math.PI * 2;
  return d;
}

// ------------------------------------------------------------------------------------ Lenkrad (Ego-Vordergrund)

interface Dash {
  scene: Scene;
  camera: PerspectiveCamera;
  update(steer: number, night: number, fov: number): void;
  dispose(): void;
}

/** Wie viel das Lenkrad dreht, wenn die Vorderräder voll eingeschlagen sind. */
const WHEEL_RATIO = 5;

function createDash(): Dash {
  const scene = new Scene();
  const camera = new PerspectiveCamera(BASE_FOV, 1, 0.05, 10);
  const hemi = new HemisphereLight(0xffffff, 0x222222, 1);
  const sun = new DirectionalLight(0xffffff, 1);
  sun.position.set(0.3, 1, 0.8);
  scene.add(hemi, sun);
  const dark = new MeshStandardMaterial({ color: 0x3a3d42, roughness: 0.75, metalness: 0.05 });
  const trim = new MeshStandardMaterial({ color: 0x565a60, roughness: 0.55, metalness: 0.1 });
  const geometries: { dispose(): void }[] = [];
  const box = (w: number, h: number, d: number, material: MeshStandardMaterial): Mesh => {
    const geometry = new BoxGeometry(w, h, d);
    geometries.push(geometry);
    return new Mesh(geometry, material);
  };
  // Lenkrad: Kranz, Nabe und drei Speichen; dreht mit dem Lenkwinkel.
  const wheel = new Group();
  const rim = new Mesh(new TorusGeometry(0.19, 0.021, 10, 32), dark);
  const hub = new Mesh(new CylinderGeometry(0.055, 0.055, 0.04, 16), trim);
  hub.rotation.x = Math.PI / 2;
  geometries.push(rim.geometry, hub.geometry);
  wheel.add(rim, hub);
  for (const angle of [Math.PI, 0, -Math.PI / 2]) {
    const spoke = box(0.17, 0.028, 0.02, dark);
    spoke.position.set(Math.cos(angle) * 0.095, Math.sin(angle) * 0.095, 0);
    spoke.rotation.z = angle;
    wheel.add(spoke);
  }
  const tilt = new Group();
  tilt.add(wheel);
  tilt.position.set(0, -0.37, -0.64);
  tilt.rotation.x = -0.5;
  scene.add(tilt);
  // Armaturenbrett, Kombiinstrument vor dem Lenkrad, Dachkante und Säulen: ein Rahmen um die Frontscheibe.
  const dashboard = box(2.6, 0.3, 1.0, dark);
  dashboard.position.set(0, -0.54, -1.05);
  const binnacle = box(0.46, 0.12, 0.26, trim);
  binnacle.position.set(0, -0.37, -0.8);
  binnacle.rotation.x = 0.4;
  const header = box(2.6, 0.3, 0.2, dark);
  header.position.set(0, 0.78, -0.62);
  header.rotation.x = 0.7;
  scene.add(dashboard, binnacle, header);
  for (const side of [-1, 1]) {
    const pillar = box(0.07, 1.0, 0.07, dark);
    pillar.position.set(side * 0.95, 0.15, -0.75);
    pillar.rotation.z = side * 0.35;
    pillar.rotation.y = -side * 0.4;
    scene.add(pillar);
  }
  return {
    scene,
    camera,
    update(steer, night, fov) {
      wheel.rotation.z = steer * WHEEL_RATIO;
      hemi.intensity = 1.25 + (1 - night) * 0.6;
      sun.intensity = (1 - night) * 0.9 + 0.25;
      hemi.color.set(new Color(night > 0.5 ? 0x8fa4c4 : 0xffffff));
      if (Math.abs(camera.fov - fov) > 0.05) {
        camera.fov = fov;
        camera.updateProjectionMatrix();
      }
    },
    dispose() {
      for (const g of geometries) g.dispose();
      dark.dispose();
      trim.dispose();
    },
  };
}
