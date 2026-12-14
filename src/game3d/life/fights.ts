// Schlägereien auf der Straße: Wer vom Spieler getroffen wird, taumelt, hebt die Arme, geht zu Boden oder rennt weg;
// Umstehende bleiben stehen und schauen hin, manche rennen davon. Der Ablauf einer Figur steht in people/reactions.ts
// (rein gerechnet, getestet); hier wird er an die Figuren der Straße gehängt: Passanten (crowd.ts, walkersView.ts)
// und Leute in Szenen (scenes.ts). Die Figuren gehören dem Ablauf, solange er läuft: Gesten und Blicke der Straße
// werden in dieser Zeit ignoriert (sonst würden Kinderwagen-Mütter mitten im Sturz wieder winken).
// Kein Blut, keine Waffen: taumeln, stürzen, aufstehen, weglaufen.

import { type Object3D, Vector3 } from 'three';
import { type MeleeCandidate, pickTarget } from '../ego/melee';
import { pushFromBox } from '../engine/colliders';
import {
  alarm,
  FLEE_TEMPO,
  fallOffset,
  isFleeing,
  knockDown,
  newReaction,
  type ReactionFrame,
  type ReactionState,
  stepReaction,
  strike,
} from '../people/reactions';
import type { Figure, GestureKind } from '../people/types';
import { type Crowd, startFlee, type Walker } from './crowd';
import { angleDelta, figureYaw } from './geom';
import type { Scenes } from './scenes';
import type { WalkersView } from './walkersView';

/** Wer in diesem Umkreis um einen Schlag steht, bekommt ihn mit (Meter). */
export const WITNESS_RADIUS = 9;
/** Körperradius einer Figur für die Trefferwahl (Meter). */
export const BODY_RADIUS = 0.3;

export interface PunchResult {
  /** Wurde jemand getroffen? */
  hit: boolean;
  /** Abstand zum Getroffenen (Meter). */
  distance: number;
  /** Ging die Figur zu Boden? */
  down: boolean;
  /** Läuft sie weg? */
  flees: boolean;
}

export interface Fights {
  /** Ein Schlag von (x, y) mit Blick yaw (Daten-Koordinaten, siehe engine/player.ts). */
  punch(player: { x: number; y: number; yaw: number }): PunchResult;
  /**
   * Ein Auto (gedrehtes Rechteck) fährt mit `speed` in Richtung (dirX, dirY): Wer darin steht, fällt hin und steht nach
   * einer Weile wieder auf (kein Blut, keine Toten). Gibt zurück, wie viele Figuren es erwischt hat.
   */
  runOver(car: { x: number; y: number; heading: number; hx: number; hz: number }, dirX: number, dirY: number): number;
  /** Ein Schritt der Simulation: Abläufe weiterschalten, Passanten anhalten oder wegschicken. */
  update(dt: number): void;
  /** Nach dem Zeichnen der Figuren: Rückstoß, Sturz und Drehung auf die Figuren legen. */
  apply(camera: Object3D): void;
  /** Wie viele Figuren sind gerade in einer Reaktion? */
  readonly active: number;
  dispose(): void;
}

interface Entry {
  figure: Figure;
  key: string;
  walker: Walker | null;
  state: ReactionState;
  frame: ReactionFrame | null;
  /** Wovor die Figur flieht (Ort des Schlags). */
  threat: { x: number; y: number };
  /** Zu wem sie hinsieht: null = zum Spieler. */
  watch: Figure | null;
  gesture: GestureKind | null;
  moodSet: boolean;
  /** Was `apply` zuletzt auf die Position gelegt hat (Rückstoß, Sturz): ohne das zählt für Treffer der Ort der Figur. */
  shiftX: number;
  shiftZ: number;
}

/** Die ursprünglichen Methoden einer Figur, solange die Straße sie nicht mehr steuern darf. */
interface Control {
  gesture: Figure['gesture'];
  lookAt: Figure['lookAt'];
  locked: boolean;
}

const controls = new WeakMap<Figure, Control>();

/** Übernimmt die Figur: Aufrufe der Straße (gesture, lookAt) werden ignoriert, solange sie gesperrt ist. */
function take(figure: Figure): Control {
  let control = controls.get(figure);
  if (!control) {
    const made: Control = {
      gesture: figure.gesture.bind(figure),
      lookAt: figure.lookAt.bind(figure),
      locked: false,
    };
    figure.gesture = (kind, seconds) => {
      if (!made.locked) made.gesture(kind, seconds);
    };
    figure.lookAt = (point) => {
      if (!made.locked) made.lookAt(point);
    };
    controls.set(figure, made);
    control = made;
  }
  control.locked = true;
  return control;
}

const ease = (x: number): number => {
  const t = Math.max(0, Math.min(1, x));
  return t * t * (3 - 2 * t);
};

export function createFights(env: { crowd: Crowd; walkersView: WalkersView; scenes: Scenes }): Fights {
  const entries = new Map<Figure, Entry>();
  const look = new Vector3();

  const release = (entry: Entry) => {
    const control = controls.get(entry.figure);
    if (control) {
      control.locked = false;
      control.gesture(null);
      control.lookAt(null);
    }
    if (entry.moodSet) entry.figure.setMood('neutral');
    entry.figure.object.rotation.x = 0;
    if (entry.walker) entry.walker.rooted = false;
    entries.delete(entry.figure);
  };

  /** Alle Figuren, die man schlagen kann: Passanten und Leute in Szenen. */
  const candidates = () => {
    const list: (MeleeCandidate & { figure: Figure; walker: Walker | null; key: string })[] = [];
    for (const walker of env.crowd.walkers) {
      env.walkersView.figuresOf(walker.id).forEach((figure, i) => {
        if (!figure.object.visible) return;
        const p = figure.object.position;
        const shift = entries.get(figure);
        list.push({
          id: list.length,
          x: p.x - (shift?.shiftX ?? 0),
          y: -(p.z - (shift?.shiftZ ?? 0)),
          r: BODY_RADIUS,
          figure,
          walker,
          key: `walker:${walker.seed}:${i}`,
        });
      });
    }
    for (const member of env.scenes.members()) {
      const p = member.figure.object.position;
      const shift = entries.get(member.figure);
      list.push({
        id: list.length,
        x: p.x - (shift?.shiftX ?? 0),
        y: -(p.z - (shift?.shiftZ ?? 0)),
        r: BODY_RADIUS,
        figure: member.figure,
        walker: null,
        key: `scene:${member.key}`,
      });
    }
    return list;
  };

  const entryFor = (figure: Figure, key: string, walker: Walker | null): Entry => {
    let entry = entries.get(figure);
    if (!entry) {
      entry = {
        figure,
        key,
        walker,
        state: newReaction(key, walker !== null),
        frame: null,
        threat: { x: 0, y: 0 },
        watch: null,
        gesture: null,
        moodSet: false,
        shiftX: 0,
        shiftZ: 0,
      };
      entries.set(figure, entry);
      figure.object.rotation.order = 'YXZ';
      take(figure);
    }
    return entry;
  };

  return {
    get active() {
      return entries.size;
    },
    punch(player) {
      const list = candidates();
      const found = pickTarget(player.x, player.y, player.yaw, list);
      if (!found) return { hit: false, distance: 0, down: false, flees: false };
      const target = list[found.candidate.id as number];
      const entry = entryFor(target.figure, target.key, target.walker);
      const dx = target.x - player.x;
      const dy = target.y - player.y;
      if (!strike(entry.state, dx, dy)) {
        // Wer schon am Boden liegt, wird nicht weiter geschlagen: der Schlag geht ins Leere.
        return { hit: false, distance: found.distance, down: true, flees: false };
      }
      entry.threat = { x: player.x, y: player.y };
      entry.watch = null;
      // Die Umstehenden bekommen es mit.
      for (const other of list) {
        if (other.figure === target.figure) continue;
        const distance = Math.hypot(other.x - target.x, other.y - target.y);
        if (distance > WITNESS_RADIUS) continue;
        const existing = entries.get(other.figure);
        if (existing && existing.state.phase !== 'idle') continue;
        const witness = existing ?? entryFor(other.figure, other.key, other.walker);
        alarm(witness.state, other.key);
        if (witness.state.phase === 'idle') {
          release(witness);
          continue;
        }
        witness.threat = { x: player.x, y: player.y };
        witness.watch = target.figure;
      }
      return {
        hit: true,
        distance: found.distance,
        down: entry.state.phase === 'fall',
        flees: entry.state.temper === 'coward' && entry.walker !== null,
      };
    },
    runOver(car, dirX, dirY) {
      let count = 0;
      for (const target of candidates()) {
        const push = pushFromBox(target.x, target.y, target.r + 0.1, car);
        if (push.dx === 0 && push.dy === 0) continue;
        const entry = entryFor(target.figure, target.key, target.walker);
        // Weg vom Auto: in Fahrtrichtung, im Stand von der Mitte des Autos weg.
        const moving = Math.hypot(dirX, dirY) > 0.5;
        if (!knockDown(entry.state, moving ? dirX : target.x - car.x, moving ? dirY : target.y - car.y)) continue;
        entry.threat = { x: car.x, y: car.y };
        entry.watch = null;
        count++;
      }
      return count;
    },
    update(dt) {
      for (const entry of [...entries.values()]) {
        const { walker } = entry;
        // Der Passant ist weg (am Ende seines Weges, zu weit weg): Figur zurückgeben, Reaktion beenden.
        if (walker && !env.crowd.walkers.includes(walker)) {
          release(entry);
          continue;
        }
        const frame = stepReaction(entry.state, dt);
        entry.frame = frame;
        if (frame.done) {
          release(entry);
          continue;
        }
        if (walker) {
          walker.rooted = frame.frozen;
          if (isFleeing(entry.state) && !walker.fleeing) startFlee(walker, entry.threat.x, entry.threat.y, FLEE_TEMPO);
        }
        const control = controls.get(entry.figure);
        if (!control) continue;
        if (frame.gesture !== entry.gesture) {
          entry.gesture = frame.gesture;
          control.gesture(frame.gesture, 60);
        }
        if (frame.mood) {
          entry.figure.setMood(frame.mood);
          entry.moodSet = true;
        }
      }
    },
    apply(camera) {
      for (const entry of entries.values()) {
        const frame = entry.frame;
        if (!frame) continue;
        const object = entry.figure.object;
        const control = controls.get(entry.figure);
        // Blick: Wer getroffen wurde, sieht zum Spieler; Umstehende zum Getroffenen.
        if (control) {
          if (entry.watch) {
            const p = entry.watch.object.position;
            look.set(p.x, p.y + entry.watch.height * 0.9, p.z);
            control.lookAt(look);
          } else if (frame.frozen || frame.fleeing) {
            control.lookAt(frame.fleeing ? null : camera.position);
          }
        }
        // Getroffene drehen sich zum Spieler (so fallen sie vom Schlag weg nach hinten).
        if (frame.frozen && entry.state.hits > 0) {
          const target = figureYaw(-entry.state.dirX, -entry.state.dirY);
          object.rotation.y += angleDelta(object.rotation.y, target) * ease(entry.state.sinceHit / 0.2);
        }
        const fall = fallOffset(frame.tilt, entry.figure.height);
        object.rotation.x = -frame.tilt;
        const yaw = object.rotation.y;
        entry.shiftX = frame.knockX + fall.z * Math.sin(yaw);
        entry.shiftZ = -frame.knockY + fall.z * Math.cos(yaw);
        object.position.x += entry.shiftX;
        object.position.z += entry.shiftZ;
        object.position.y += fall.y;
      }
    },
    dispose() {
      for (const entry of [...entries.values()]) release(entry);
    },
  };
}
