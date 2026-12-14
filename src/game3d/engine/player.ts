// Der Spieler in Ego-Sicht: Maus zum Umsehen (Zeigersperre nach einem Klick, sonst Ziehen mit gedrückter Taste), WASD
// oder Pfeiltasten zum Laufen, Umschalt zum Rennen, Leertaste zum Springen. Kollision als Kreis gegen Strecken
// (Hauswände, Autos, Laternen) mit Höhe: niedrige Hindernisse überspringt man, auf Bänken und Kübeln landet man, kleine
// Stufen geht man hinauf (Rechnung in engine/body.ts, getestet). Die Augenhöhe folgt dem Boden weich. Positionen in
// Daten-Koordinaten (x Osten, y Norden).

import type { PerspectiveCamera } from 'three';
import type { SegmentGrid } from '../world/geo';
import { advance, type BodyWorld, createBody, EYE, HARD_LANDING, PLAYER_RADIUS, WALK } from './body';
import type { DynamicColliders } from './colliders';

export { PLAYER_RADIUS };

export interface PlayerWorld extends BodyWorld {
  collision: SegmentGrid;
  /**
   * Bewegliche Hindernisse (Autos, Leute, Bahn), die das Leben auf der Straße jedes Bild neu einträgt
   * (engine/colliders.ts). Sie schieben den Spieler auch weg, wenn er still steht.
   */
  dynamic?: DynamicColliders;
  /** Niedrige feste Körper mit Oberkante (Bänke, Kübel, Tische), auf denen man landen kann. */
  solids?: DynamicColliders;
}

export interface Player {
  x: number;
  y: number;
  /** Blickrichtung: 0 = Norden, positiv nach links (gegen den Uhrzeigersinn). */
  yaw: number;
  pitch: number;
  /** Läuft der Spieler gerade selbst (Zeigersperre oder Tasten)? */
  readonly locked: boolean;
  /** Aktuelles Lauftempo in m/s (weich gemittelt; in der Luft das waagerechte Tempo). */
  readonly speed: number;
  /** Senkrechte Geschwindigkeit in m/s (oben positiv), 0 am Boden. */
  readonly verticalSpeed: number;
  /** Steht der Spieler auf dem Boden oder einer Fläche (nicht in der Luft)? */
  readonly grounded: boolean;
  /** Höhe der Füße in der Szene (Meter). */
  readonly foot: number;
  /** Ein Sprung per Leertaste (auch für Tests und Haken); gilt wie ein Tastendruck. */
  jump(): void;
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

const RADIUS = PLAYER_RADIUS;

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
  let bob = 0;
  let speed = 0;
  const body = createBody();
  /** Augenhöhe der Füße: folgt `body.foot` weich (Stufen, Bordstein), in der Luft ohne Verzögerung. */
  let eyeFoot = 0;
  /** Einmaliger Druck auf die Leertaste, bis der nächste Schritt ihn verbraucht. */
  let jumpPressed = false;
  /** Wie tief die Kamera nach einer Landung eingefedert ist (Meter), klingt ab. */
  let landDip = 0;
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
    // Im Auto gehört die Leertaste der Handbremse (drive/), zu Fuß dem Sprung.
    if (event.code === 'Space' && !driving) {
      if (!event.repeat) jumpPressed = true;
      event.preventDefault();
    }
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
    get verticalSpeed() {
      return body.vz;
    },
    get grounded() {
      return body.grounded;
    },
    get foot() {
      return body.foot;
    },
    jump() {
      jumpPressed = true;
    },
    radius: RADIUS,
    lookFrom(eye, target, floating = false) {
      player.x = eye[0];
      player.y = eye[1];
      free = floating;
      const ground = world.groundAt(player.x, player.y);
      body.foot = ground;
      body.vz = 0;
      body.vx = 0;
      body.vy = 0;
      body.speed = 0;
      body.grounded = true;
      body.sinceGround = 0;
      body.buffer = 0;
      jumpPressed = false;
      eyeFoot = ground;
      landDip = 0;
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
      body.speed = 0;
      body.vx = 0;
      body.vy = 0;
      jumpPressed = false;
      keys.clear();
      if (!on) {
        // Aus dem Auto: wieder zu Fuß auf dem Boden.
        body.foot = world.groundAt(player.x, player.y);
        body.vz = 0;
        body.grounded = true;
        eyeFoot = body.foot;
      }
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
      const run = keys.has('ShiftLeft') || keys.has('ShiftRight');
      if (!free) {
        // Der Körper rechnet in festen Teilschritten (engine/body.ts); andere dürfen player.x/y verschoben haben.
        body.x = player.x;
        body.y = player.y;
        advance(
          body,
          { forward, strafe, yaw: player.yaw, run, jumpPressed, jumpHeld: keys.has('Space') },
          world,
          Math.min(dt, 0.1),
        );
        jumpPressed = false;
        player.x = body.x;
        player.y = body.y;
        speed = body.speed;
        if (body.landed > 0) {
          // Landung: Kamera federt ein und nickt kurz nach unten, stärker bei hartem Aufprall.
          const hard = Math.min(1, Math.max(0, body.landed - 1) / (HARD_LANDING + 3));
          landDip = Math.min(0.16, landDip + 0.02 + hard * 0.12);
          kickPitch -= 0.012 + hard * 0.05;
        }
        if (speed > 0.01 && body.grounded) bob += speed * dt * 2.1;
        const rate = body.grounded ? 14 : 60;
        eyeFoot += (body.foot - eyeFoot) * Math.min(1, dt * rate);
        const walking = body.grounded ? Math.min(1, speed / WALK) : 0;
        height = eyeFoot + EYE - landDip + Math.sin(bob * Math.PI) * 0.028 * walking;
      } else {
        jumpPressed = false;
        speed += (0 - speed) * Math.min(1, dt * 10);
      }
      landDip *= Math.exp(-dt * 9);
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
