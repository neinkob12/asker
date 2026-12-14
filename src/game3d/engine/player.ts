// Der Spieler in Ego-Sicht: Maus zum Umsehen (Zeigersperre nach einem Klick, sonst Ziehen mit gedrückter Taste), WASD
// oder Pfeiltasten zum Laufen, Umschalt zum Rennen. Kollision als Kreis gegen Strecken (Hauswände, Autos, Laternen),
// die Augenhöhe folgt dem Boden (Bordstein). Positionen in Daten-Koordinaten (x Osten, y Norden).

import type { PerspectiveCamera } from 'three';
import { type SegmentGrid, segmentDistance } from '../world/geo';
import { type DynamicColliders, pushOut } from './colliders';

export interface PlayerWorld {
  collision: SegmentGrid;
  /**
   * Bewegliche Hindernisse (Autos, Leute, Bahn), die das Leben auf der Straße jedes Bild neu einträgt
   * (engine/colliders.ts). Sie schieben den Spieler auch weg, wenn er still steht.
   */
  dynamic?: DynamicColliders;
  groundAt(x: number, y: number): number;
  /** Halbe Kantenlänge des begehbaren Quadrats. */
  half: number;
}

export interface Player {
  x: number;
  y: number;
  /** Blickrichtung: 0 = Norden, positiv nach links (gegen den Uhrzeigersinn). */
  yaw: number;
  pitch: number;
  /** Läuft der Spieler gerade selbst (Zeigersperre oder Tasten)? */
  readonly locked: boolean;
  /** Aktuelles Lauftempo in m/s (weich gemittelt). */
  readonly speed: number;
  /** Radius des Körpers für die Kollision (Meter). */
  readonly radius: number;
  /** Stellt Ort und Blick: Auge auf (x, y, eye), Blick zum Ziel. free = Kamera schwebt (Überblick), keine Schwerkraft. */
  lookFrom(eye: readonly [number, number, number], target: readonly [number, number, number], free?: boolean): void;
  /** Kurzer Ruck der Kamera (Treffer, Rempler): Bogenmaß nach oben und zur Seite, klingt in etwa einer Drittelsekunde ab. */
  kick(pitch: number, yaw?: number): void;
  /**
   * Der Spieler sitzt im Auto (drive/): Tasten und Kamera gehören dann dem Fahren. Die Maus dreht weiter `yaw` und
   * `pitch`; das Fahren liest sie als Blick relativ zum Auto. Der Ruck klingt weiter ab (`kickOffset`).
   */
  setDriving(on: boolean): void;
  readonly driving: boolean;
  readonly kickOffset: { pitch: number; yaw: number };
  update(dt: number): void;
  dispose(): void;
}

const EYE = 1.68;
/** Radius des Spielerkörpers (Meter); auch für Kollision mit Leuten und Autos. */
export const PLAYER_RADIUS = 0.38;
const RADIUS = PLAYER_RADIUS;
const WALK = 2.5;
const RUN = 5.6;
/** Längster Schritt zwischen zwei Kollisionsprüfungen (kleiner als der Radius, sonst läuft man bei Ruckeln durch Wände). */
const MAX_STEP = 0.2;

export function createPlayer(
  camera: PerspectiveCamera,
  dom: HTMLElement,
  world: PlayerWorld,
  onLock?: (locked: boolean) => void,
): Player {
  const keys = new Set<string>();
  let locked = false;
  let dragging = false;
  let free = false;
  let height = EYE;
  let ground = 0;
  let bob = 0;
  let speed = 0;
  let kickPitch = 0;
  let kickYaw = 0;
  let driving = false;
  const kickOffset = { pitch: 0, yaw: 0 };

  const turn = (dx: number, dy: number) => {
    player.yaw -= dx * 0.0022;
    player.pitch = Math.max(-1.45, Math.min(1.45, player.pitch - dy * 0.0022));
  };
  const onMouseMove = (event: MouseEvent) => {
    if (locked || dragging) turn(event.movementX, event.movementY);
  };
  const onMouseDown = (event: MouseEvent) => {
    if (event.button !== 0) return;
    dragging = true;
    // Zeigersperre versuchen; wo sie nicht erlaubt ist (eingebettete Seite), bleibt das Ziehen.
    const request = dom.requestPointerLock?.() as Promise<void> | undefined;
    request?.catch?.(() => {});
  };
  const onMouseUp = () => {
    dragging = false;
  };
  const onLockChange = () => {
    locked = document.pointerLockElement === dom;
    if (locked) free = false;
    onLock?.(locked);
  };
  const onKeyDown = (event: KeyboardEvent) => {
    if (event.target instanceof HTMLInputElement) return;
    keys.add(event.code);
    if (['KeyW', 'KeyA', 'KeyS', 'KeyD', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(event.code))
      free = false;
  };
  const onKeyUp = (event: KeyboardEvent) => {
    keys.delete(event.code);
  };
  const onBlur = () => keys.clear();
  dom.addEventListener('mousedown', onMouseDown);
  window.addEventListener('mouseup', onMouseUp);
  window.addEventListener('mousemove', onMouseMove);
  document.addEventListener('pointerlockchange', onLockChange);
  window.addEventListener('keydown', onKeyDown);
  window.addEventListener('keyup', onKeyUp);
  window.addEventListener('blur', onBlur);

  /** Schiebt den Kreis des Spielers aus allen Strecken in der Nähe heraus. */
  const resolve = () => {
    for (let pass = 0; pass < 3; pass++) {
      let moved = false;
      // Erst das Bewegliche (Autos, Leute, Bahn), dann die festen Strecken: Wer von einem Auto an die Wand geschoben
      // wird, bleibt trotzdem draußen. Der Körper gleitet an den Flächen entlang, weil nur der Teil quer dazu wegfällt.
      if (world.dynamic) {
        const out = pushOut(player.x, player.y, RADIUS, world.dynamic);
        if (out.moved) {
          player.x = out.x;
          player.y = out.y;
          moved = true;
        }
      }
      world.collision.near(player.x, player.y, RADIUS + 0.1, (segment) => {
        const hit = segmentDistance(player.x, player.y, segment.ax, segment.ay, segment.bx, segment.by);
        if (hit.d >= RADIUS) return;
        const cx = segment.ax + (segment.bx - segment.ax) * hit.t;
        const cy = segment.ay + (segment.by - segment.ay) * hit.t;
        let nx = player.x - cx;
        let ny = player.y - cy;
        const len = Math.hypot(nx, ny);
        if (len < 1e-6) {
          // Genau auf der Strecke: quer zur Strecke hinaus.
          const sl = Math.hypot(segment.bx - segment.ax, segment.by - segment.ay) || 1;
          nx = (segment.by - segment.ay) / sl;
          ny = -(segment.bx - segment.ax) / sl;
        } else {
          nx /= len;
          ny /= len;
        }
        player.x = cx + nx * RADIUS;
        player.y = cy + ny * RADIUS;
        moved = true;
      });
      if (!moved) break;
    }
  };

  const player: Player = {
    x: 0,
    y: 0,
    yaw: 0,
    pitch: 0,
    get locked() {
      return locked;
    },
    get speed() {
      return speed;
    },
    radius: RADIUS,
    lookFrom(eye, target, floating = false) {
      player.x = eye[0];
      player.y = eye[1];
      free = floating;
      ground = world.groundAt(player.x, player.y);
      height = floating ? eye[2] : ground + EYE;
      // Blickrichtung in der Szene: X = x, Z = -y.
      const dx = target[0] - eye[0];
      const dz = -(target[1] - eye[1]);
      const dh = target[2] - (floating ? eye[2] : ground + EYE);
      player.yaw = Math.atan2(-dx, -dz);
      player.pitch = Math.atan2(dh, Math.hypot(dx, dz));
      bob = 0;
    },
    setDriving(on) {
      driving = on;
      speed = 0;
      keys.clear();
    },
    get driving() {
      return driving;
    },
    kickOffset,
    kick(pitch, yaw = 0) {
      kickPitch += pitch;
      kickYaw += yaw;
    },
    update(dt) {
      if (driving) {
        const decayDriving = Math.exp(-dt * 11);
        kickPitch *= decayDriving;
        kickYaw *= decayDriving;
        kickOffset.pitch = kickPitch;
        kickOffset.yaw = kickYaw;
        return;
      }
      const forward =
        (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0);
      const strafe =
        (keys.has('KeyD') || keys.has('ArrowRight') ? 1 : 0) - (keys.has('KeyA') || keys.has('ArrowLeft') ? 1 : 0);
      const wanted = forward !== 0 || strafe !== 0 ? (keys.has('ShiftLeft') || keys.has('ShiftRight') ? RUN : WALK) : 0;
      speed += (wanted - speed) * Math.min(1, dt * 10);
      if (!free && speed > 0.01) {
        const len = Math.hypot(forward, strafe) || 1;
        // Vorwärts in Daten-Koordinaten: (-sin yaw, cos yaw); rechts davon: (cos yaw, sin yaw).
        const fx = -Math.sin(player.yaw);
        const fy = Math.cos(player.yaw);
        const rx = Math.cos(player.yaw);
        const ry = Math.sin(player.yaw);
        const distance = speed * dt;
        const steps = Math.max(1, Math.ceil(distance / MAX_STEP));
        for (let i = 0; i < steps; i++) {
          player.x += ((fx * forward + rx * strafe) / len) * (distance / steps);
          player.y += ((fy * forward + ry * strafe) / len) * (distance / steps);
          resolve();
        }
        const limit = world.half - 3;
        player.x = Math.max(-limit, Math.min(limit, player.x));
        player.y = Math.max(-limit, Math.min(limit, player.y));
        bob += speed * dt * 2.1;
      }
      // Auch im Stand: Ein fahrendes Auto oder ein Passant schiebt den Spieler weg.
      if (!free && world.dynamic && !(speed > 0.01)) resolve();
      if (!free) {
        ground += (world.groundAt(player.x, player.y) - ground) * Math.min(1, dt * 14);
        height = ground + EYE + Math.sin(bob * Math.PI) * 0.028 * Math.min(1, speed / WALK);
      }
      camera.position.set(player.x, height, -player.y);
      const decay = Math.exp(-dt * 11);
      kickPitch *= decay;
      kickYaw *= decay;
      camera.rotation.set(player.pitch + kickPitch, player.yaw + kickYaw, 0);
    },
    dispose() {
      dom.removeEventListener('mousedown', onMouseDown);
      window.removeEventListener('mouseup', onMouseUp);
      window.removeEventListener('mousemove', onMouseMove);
      document.removeEventListener('pointerlockchange', onLockChange);
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.removeEventListener('blur', onBlur);
      if (document.pointerLockElement === dom) document.exitPointerLock();
    },
  };
  return player;
}
