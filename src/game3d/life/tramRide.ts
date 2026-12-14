// Mitfahren in der Stadtbahn. Der Spieler geht durch eine offene Tür hinein (oder drückt E an der Tür), steht dann auf dem
// Wagenboden und bewegt sich im Bezugssystem des Zuges: Ort und Blick gehören dem Wagen, die Kamera wird jedes Bild aus der
// Lage des Wagenteils (tramView.ts, `SectionPose`) neu gesetzt, also fährt und dreht der Spieler mit dem Zug mit. Kollision
// gegen Wände, Sitze, Führerstandswand und geschlossene Türen in Zugkoordinaten (tramRideMath.ts); die normale Kollision der
// Welt bleibt unberührt. E setzt ihn auf einen freien Sitz (Kamera frei drehbar), E steht auf, E an einer offenen Tür steigt
// aus (oder einfach hinausgehen). Während der Fahrt bleiben die Türen zu; steht der Spieler in der Tür, fährt der Zug nicht
// los. Am Ende der Strecke (Kartenrand) bremst der Zug, die Sicht blendet ab, er wendet und kommt auf dem Gegengleis wieder
// herein, der Spieler bleibt drin. Wie bei den Autos (drive/) ruht `player` (`setDriving`), solange man fährt; die Maus dreht
// `player.yaw`/`pitch` weiter, hier als Blick relativ zum Wagen. Aufruf: `update` nach `life.update`, damit Kamera und Zug im
// selben Bild stehen.

import type { PerspectiveCamera } from 'three';
import type { HudPrompt } from '../ego/hud';
import type { Player } from '../engine/player';
import type { Life } from './index';
import {
  EYE_SEATED,
  EYE_STAND,
  floorAt,
  gapAt,
  mirrorBody,
  nearestSeat,
  type RideBody,
  type RideLayout,
  type RideSeat,
  resolveRide,
  rideLayout,
  trainToWorld,
  worldToTrain,
} from './tramRideMath';
import type { TrainInfo } from './tramView';
import { TRAM_LINES } from './transit';

export interface TramRideOptions {
  player: Player;
  camera: PerspectiveCamera;
  life: Life | null;
  groundAt(x: number, y: number): number;
  container: HTMLElement;
  /** Darf der Spieler gerade einsteigen (nicht im Auto, nicht im Laden)? */
  canBoard?: () => boolean;
  /** Der Spieler ist ein- oder ausgestiegen (Hände weg, Hinweis weg). */
  onMode?: (on: boolean) => void;
}

export interface TramRide {
  readonly active: boolean;
  readonly seated: boolean;
  /** Zustand zum Prüfen (Bilder, Tests). */
  readonly info: { trainId: number; kind: string; t: number; w: number; seat: number } | null;
  prompt(): HudPrompt | null;
  /** E gedrückt: einsteigen, hinsetzen, aufstehen oder aussteigen. Gibt true zurück, wenn die Taste gebraucht wurde. */
  interact(): boolean;
  /** Setzt den Spieler (für Bilder und Proben) direkt in den nächsten Zug, ohne Tür. */
  boardNow(trainId?: number): boolean;
  update(dt: number): void;
  dispose(): void;
}

const WALK = 1.9;
const RUN = 3.2;
const ENTER_ZONE = { from: -2.9, to: -1.4 };
const TAU = Math.PI * 2;
const wrap = (a: number) => ((((a + Math.PI) % TAU) + TAU) % TAU) - Math.PI;

export function createTramRide(options: TramRideOptions): TramRide {
  const { player, camera, life, groundAt, container } = options;
  const keys = new Set<string>();
  const onKeyDown = (event: KeyboardEvent) => {
    if (event.target instanceof HTMLInputElement) return;
    keys.add(event.code);
  };
  const onKeyUp = (event: KeyboardEvent) => keys.delete(event.code);
  const onBlur = () => keys.clear();
  window.addEventListener('keydown', onKeyDown);
  window.addEventListener('keyup', onKeyUp);
  window.addEventListener('blur', onBlur);

  // Abblendung beim Wenden und beim Einsteigen: schwarze Fläche über dem Bild mit kurzem Text.
  const veil = document.createElement('div');
  veil.style.cssText =
    'position:fixed;inset:0;z-index:7;background:#000;opacity:0;pointer-events:none;display:flex;align-items:flex-end;' +
    'justify-content:center;padding-bottom:12vh;color:#d8d8d0;font:15px/1.4 system-ui,sans-serif;letter-spacing:.04em';
  const veilText = document.createElement('span');
  veil.append(veilText);
  container.append(veil);

  let train: { id: number; layout: RideLayout } | null = null;
  let body: RideBody = { t: 0, w: 0 };
  let seat: RideSeat | null = null;
  let speed = 0;
  let grace = 0;
  let eye = 0;
  let nodSmooth = 0;
  let lastSpeed = 0;
  let lastHeading = 0;
  let travelled = 0;
  let fadeIn = 0;
  let alighting = false;
  let boardTimer = 0;
  let inDoor = false;
  let doorsOpen = false;
  let last: { x: number; y: number; yaw: number } = { x: 0, y: 0, yaw: 0 };

  const trains = (): readonly TrainInfo[] => life?.tram.trains() ?? [];
  const find = (id: number) => trains().find((t) => t.id === id);

  /** Der Zug mit offener Tür, vor dessen Tür der Spieler steht. */
  const candidate = () => {
    for (const info of trains()) {
      if (info.doors < 0.9 || info.speed > 0.05 || info.terminal) continue;
      const layout = rideLayout(info.kind);
      const at = worldToTrain(layout, info.sections, player.x, player.y);
      if (at.w < ENTER_ZONE.from || at.w > ENTER_ZONE.to) continue;
      if (!gapAt(layout, at.t, -0.35)) continue;
      // Auf der Höhe des Gleises: nicht zu weit neben dem Zug.
      return { info, layout, at };
    }
    return null;
  };

  const lineLabel = (info: TrainInfo) => `Stadtbahn ${TRAM_LINES[info.line]?.id ?? ''}`.trim();

  const enter = (info: TrainInfo, layout: RideLayout, at: { t: number; w: number; section: number }) => {
    const pose = info.sections[at.section];
    const heading = Math.atan2(pose.ty, pose.tx);
    train = { id: info.id, layout };
    body = { t: at.t, w: at.w };
    seat = null;
    speed = 0;
    nodSmooth = 0;
    lastSpeed = info.speed;
    lastHeading = heading;
    travelled = 0;
    alighting = false;
    eye = camera.position.y;
    const relative = wrap(player.yaw - (heading - Math.PI / 2));
    player.setDriving(true);
    player.yaw = relative;
    life?.tram.setRide(info.id, true);
    options.onMode?.(true);
  };

  const leave = () => {
    if (!train) return;
    const info = find(train.id);
    let pos = last;
    if (info) {
      const at = trainToWorld(train.layout, info.sections, body.t, body.w);
      const heading = Math.atan2(at.ty, at.tx);
      pos = { x: at.x, y: at.y, yaw: heading - Math.PI / 2 + player.yaw };
    }
    life?.tram.setRide(null, false);
    train = null;
    seat = null;
    player.setDriving(false);
    player.x = pos.x;
    player.y = pos.y;
    player.yaw = pos.yaw;
    options.onMode?.(false);
  };

  if (life) {
    life.tram.onTurn = (from, to) => {
      if (!train || train.id !== from) return;
      body = mirrorBody(train.layout, body);
      player.yaw = wrap(player.yaw + Math.PI);
      train = { id: to, layout: train.layout };
      if (seat) {
        const layout = train.layout;
        let best = layout.seats[0];
        let bestD = Number.POSITIVE_INFINITY;
        for (const s of layout.seats) {
          const d = Math.hypot(s.t - body.t, s.w - body.w);
          if (d < bestD) {
            bestD = d;
            best = s;
          }
        }
        seat = best;
        body = { t: best.t, w: best.w };
      }
      fadeIn = 1;
      lastHeading = Number.NaN;
      // Die neue Abfahrt erscheint erst im nächsten Bild in der Liste der Züge.
      grace = 4;
    };
  }

  const nearestDoor = (layout: RideLayout) => {
    let best: RideLayout['gaps'][number] | null = null;
    let bestD = 1.4;
    for (const gap of layout.gaps) {
      const d = Math.abs((gap.t0 + gap.t1) / 2 - body.t);
      if (d < bestD) {
        bestD = d;
        best = gap;
      }
    }
    return best;
  };

  const stand = () => {
    if (!seat || !train) return;
    // Zum Gang hin aufstehen.
    body = { t: seat.t, w: seat.w * 0.45 };
    seat = null;
  };

  const ride: TramRide = {
    get active() {
      return train !== null;
    },
    get seated() {
      return seat !== null;
    },
    get info() {
      return train ? { trainId: train.id, kind: train.layout.kind, t: body.t, w: body.w, seat: seat?.id ?? -1 } : null;
    },
    prompt() {
      if (!train) {
        if (options.canBoard && !options.canBoard()) return null;
        const c = candidate();
        return c ? { key: 'E', text: 'Einsteigen', target: lineLabel(c.info) } : null;
      }
      const info = find(train.id);
      if (!info) return null;
      if (seat) return { key: 'E', text: 'Aufstehen', target: 'Sitzplatz' };
      if (doorsOpen && info.dwelling && nearestDoor(train.layout) && body.w < -0.5)
        return { key: 'E', text: 'Aussteigen', target: lineLabel(info) };
      const near = nearestSeat(train.layout, body, 1.1);
      if (near && info.speed >= 0) return { key: 'E', text: 'Hinsetzen', target: 'Sitzplatz' };
      return null;
    },
    interact() {
      if (!train) {
        if (options.canBoard && !options.canBoard()) return false;
        const c = candidate();
        if (!c) return false;
        enter(c.info, c.layout, c.at);
        return true;
      }
      const info = find(train.id);
      if (seat) {
        stand();
        return true;
      }
      if (info && doorsOpen && info.dwelling) {
        const door = nearestDoor(train.layout);
        if (door && body.w < -0.5) {
          body.t = Math.max(door.t0 + 0.3, Math.min(door.t1 - 0.3, body.t));
          alighting = true;
          return true;
        }
      }
      const near = nearestSeat(train.layout, body, 1.1);
      if (near) {
        seat = near;
        body = { t: near.t, w: near.w };
        player.yaw = near.forward ? 0 : Math.PI;
        return true;
      }
      return true;
    },
    boardNow(id) {
      const infos = trains();
      const info = id === undefined ? infos[0] : infos.find((t) => t.id === id);
      if (!info) return false;
      const layout = rideLayout(info.kind);
      const section = Math.min(1, info.sections.length - 1);
      const pose = info.sections[section];
      const at = worldToTrain(layout, info.sections, pose.cx, pose.cy);
      enter(info, layout, { t: at.t, w: 0, section });
      return true;
    },
    update(dt) {
      const step = Math.min(dt, 0.1);
      // Abblenden: beim Wenden zum Schwarz, danach wieder auf.
      const wait = life?.tram.terminalWait() ?? 0;
      let veilLevel = 0;
      if (train && wait > 1.8) veilLevel = Math.min(1, (wait - 1.8) / 1.5);
      if (fadeIn > 0) {
        fadeIn = Math.max(0, fadeIn - step / 1.1);
        veilLevel = Math.max(veilLevel, fadeIn);
      }
      veil.style.opacity = String(veilLevel);
      veilText.textContent = train && wait > 0.6 ? 'Endstation. Der Zug wendet.' : '';

      if (!train) {
        boardTimer = candidate() ? boardTimer : 0;
        if (options.canBoard && !options.canBoard()) return;
        const c = candidate();
        if (c) {
          // Hineingehen: Wer auf die offene Tür zugeht, steigt ein.
          const pose = c.info.sections[c.at.section];
          const lx = -pose.ty;
          const ly = pose.tx;
          const fx = -Math.sin(player.yaw);
          const fy = Math.cos(player.yaw);
          // Die Tür liegt rechts vom Zug (w < 0), hinein geht es also nach links (+w).
          const into = fx * lx + fy * ly;
          if (player.speed > 1.1 && into > 0.55) boardTimer += step;
          else boardTimer = Math.max(0, boardTimer - step);
          if (boardTimer > 0.2) {
            boardTimer = 0;
            enter(c.info, c.layout, c.at);
          }
        }
        return;
      }

      const info = find(train.id);
      if (!info) {
        if (grace > 0) {
          grace--;
          return;
        }
        leave();
        return;
      }
      const layout = train.layout;
      doorsOpen = info.doors > 0.9;
      // ---------------------------------------------------------------------------------------- Bewegung im Wagen
      const forward =
        (keys.has('KeyW') || keys.has('ArrowUp') ? 1 : 0) - (keys.has('KeyS') || keys.has('ArrowDown') ? 1 : 0);
      const strafe =
        (keys.has('KeyD') || keys.has('ArrowRight') ? 1 : 0) - (keys.has('KeyA') || keys.has('ArrowLeft') ? 1 : 0);
      const run = keys.has('ShiftLeft') || keys.has('ShiftRight');
      const theta = player.yaw;
      let result = { inDoor: false, outside: false };
      if (!seat) {
        const f = forward;
        const s = strafe;
        const len = Math.hypot(f, s);
        const wish = alighting ? WALK : len > 0 ? (run ? RUN : WALK) : 0;
        speed += (wish - speed) * Math.min(1, step * 9);
        if (speed < 0.01 && wish === 0) speed = 0;
        let dp = 0;
        let dw = 0;
        if (alighting) {
          dw = -1;
        } else if (len > 0) {
          dp = (Math.cos(theta) * f + Math.sin(theta) * s) / len;
          dw = (Math.sin(theta) * f - Math.cos(theta) * s) / len;
        }
        const dist = speed * step;
        const steps = Math.max(1, Math.ceil(dist / 0.08));
        for (let i = 0; i < steps; i++) {
          body.t -= (dp * dist) / steps;
          body.w += (dw * dist) / steps;
          result = resolveRide(layout, body, doorsOpen);
        }
        if (len === 0 && !alighting) result = resolveRide(layout, body, doorsOpen);
        if (result.outside) {
          leave();
          return;
        }
        if (alighting && !doorsOpen) alighting = false;
      } else {
        speed = 0;
        body = { t: seat.t, w: seat.w };
      }
      inDoor = result.inDoor;
      life?.tram.setRide(info.id, inDoor || alighting);

      // ---------------------------------------------------------------------------------------------- Kamera
      const at = trainToWorld(layout, info.sections, body.t, body.w);
      const heading = Math.atan2(at.ty, at.tx);
      const outsideFloor = groundAt(at.x, at.y) - at.g;
      const floor = floorAt(layout, body, outsideFloor);
      const walking = seat ? 0 : Math.min(1, speed / WALK);
      travelled += info.speed * step;
      const bob = Math.sin((performance.now() / 1000) * speed * 3.3 * Math.PI) * 0.018 * walking;
      const target = at.g + floor + (seat ? EYE_SEATED : EYE_STAND) + bob;
      eye += (target - eye) * Math.min(1, step * (seat ? 5 : 14));
      if (Math.abs(target - eye) > 1.2) eye = target;
      // Anfahren und Bremsen nicken, Kurven und Schienenstöße schaukeln.
      const accel = (info.speed - lastSpeed) / Math.max(step, 1e-3);
      lastSpeed = info.speed;
      nodSmooth += (Math.max(-2.5, Math.min(2.5, accel)) - nodSmooth) * Math.min(1, step * 3);
      const yawRate = Number.isFinite(lastHeading) ? wrap(heading - lastHeading) / Math.max(step, 1e-3) : 0;
      lastHeading = heading;
      const sway = Math.sin(travelled * 1.7) * 0.0016 + Math.sin(travelled * 0.43) * 0.0022;
      const roll = Math.max(-0.035, Math.min(0.035, -yawRate * 0.1)) + sway * Math.min(1, info.speed / 6);
      const nod = nodSmooth * 0.011;
      const yaw = heading - Math.PI / 2 + theta;
      camera.position.set(at.x, eye, -at.y);
      camera.rotation.set(player.pitch + nod, yaw, roll);
      player.x = at.x;
      player.y = at.y;
      last = { x: at.x, y: at.y, yaw };
    },
    dispose() {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.removeEventListener('blur', onBlur);
      if (life?.tram.onTurn) life.tram.onTurn = null;
      veil.remove();
    },
  };
  return ride;
}
