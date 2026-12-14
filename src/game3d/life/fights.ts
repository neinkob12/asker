// Schlägereien auf der Straße: Wer vom Spieler getroffen wird, taumelt mit echten Schritten, deckt sich, schlägt zurück,
// geht zu Boden (Ragdoll, siehe people/ragdoll.ts), bleibt benommen oder bewusstlos liegen oder steht wieder auf; wer
// zu viel abbekommt, stirbt. Umstehende erschrecken, schauen hin, filmen mit dem Handy, gehen in die Hocke oder rennen
// davon; Freunde des Opfers helfen manchmal mit (höchstens zwei Angreifer gleichzeitig). Der Ablauf einer Figur steht
// in people/reactions.ts (rein gerechnet, getestet); hier wird er an die Figuren der Straße gehängt: Passanten
// (crowd.ts, walkersView.ts) und Leute in Szenen (scenes.ts). Die Figuren gehören dem Ablauf, solange er läuft: Gesten
// und Blicke der Straße werden in dieser Zeit ignoriert (sonst würden Kinderwagen-Mütter mitten im Sturz winken).
// Kein Blut, keine Waffen: taumeln, stürzen, aufstehen, weglaufen, reglos liegen.

import { type Object3D, Vector3 } from 'three';
import { MELEE, type MeleeCandidate, pickTarget } from '../ego/melee';
import { pushFromBox } from '../engine/colliders';
import { type BodyPose, createRagdoll, type FallPlan, type Ragdoll } from '../people/ragdoll';
import {
  ATTACK_DAMAGE,
  type AttackKind,
  alarm,
  attackLands,
  CLOSE_SPEED,
  FLEE_TEMPO,
  fallPlanOf,
  isAttacking,
  isDead,
  isFleeing,
  isUnconscious,
  newReaction,
  type ReactionFrame,
  type ReactionState,
  type StrikeSource,
  stepReaction,
  strike,
  TIMING,
  type Zone,
} from '../people/reactions';
import { risePose } from '../people/rise';
import type { Figure, GestureKind } from '../people/types';
import { type Crowd, startFlee, type Walker } from './crowd';
import { angleDelta, figureYaw, Polyline } from './geom';
import type { Scenes } from './scenes';
import type { WalkersView } from './walkersView';

/** Wer in diesem Umkreis um einen Schlag steht, bekommt ihn mit (Meter). */
export const WITNESS_RADIUS = 9;
/** Körperradius einer Figur für die Trefferwahl (Meter). */
export const BODY_RADIUS = 0.3;
/** Wucht der Schläge des Spielers: Jab, schwerer Schlag. */
export const FORCE = { jab: 0.3, heavy: 0.62 } as const;
/** Ab diesem Tempo (m/s) eines Autos zählt ein Treffer; Wucht wächst mit dem Tempo. */
export const VEHICLE_FORCE = (speed: number): number => Math.min(1.6, 0.2 + 0.07 * speed);

export interface PunchResult {
  /** Wurde jemand getroffen? */
  hit: boolean;
  /** Abstand zum Getroffenen (Meter). */
  distance: number;
  /** Ging die Figur zu Boden (oder lag sie schon)? */
  down: boolean;
  /** Läuft sie weg? */
  flees: boolean;
  /** Ist die Figur durch diesen Treffer bewusstlos? Tot? */
  ko: boolean;
  dead: boolean;
  /** Was der Treffer bewirkt hat. */
  outcome: 'none' | 'stagger' | 'fall' | 'ko' | 'dead' | 'twitch';
}

export interface PunchOptions {
  /** Welche Hand schlägt (die linke Faust dreht den Kopf des Gegners zur anderen Seite). */
  hand?: 'L' | 'R';
  /** Schwerer Schlag (nach dem Aufziehen). */
  heavy?: boolean;
}

export interface StrikeSpec {
  /** Ort des Treffers und Richtung der Wucht (Daten-Koordinaten). */
  x: number;
  y: number;
  dirX: number;
  dirY: number;
  /** Wucht: ein Jab ist 0,3, ein schwerer Schlag 0,6, ein Auto mit 10 m/s etwa 0,9 (siehe VEHICLE_FORCE). */
  force: number;
  source: 'fist' | 'vehicle';
  /** Wer in diesem Umkreis um (x, y) steht, wird getroffen (nur der nächste). Standard 0,6 m. */
  radius?: number;
  zone?: Zone;
}

/** Was die Gegenwehr dem Spieler antut. */
export interface PlayerHit {
  kind: AttackKind;
  result: 'hit' | 'blocked' | 'miss';
  damage: number;
  /** Woher der Schlag kam (Daten-Koordinaten). */
  fromX: number;
  fromY: number;
}

export interface PlayerRef {
  x: number;
  y: number;
  yaw: number;
  pitch?: number;
}

export interface Fights {
  /** Ein Schlag von (x, y) mit Blick yaw (Daten-Koordinaten, siehe engine/player.ts). */
  punch(player: PlayerRef, options?: PunchOptions): PunchResult;
  /** Ein Treffer von außen (zum Beispiel ein Auto) mit Ort, Richtung und Wucht. */
  strike(spec: StrikeSpec): PunchResult;
  /**
   * Ein Auto (gedrehtes Rechteck) fährt mit `speed` in Richtung (dirX, dirY): Wer darin steht, geht zu Boden (bei hohem
   * Tempo bewusstlos oder tot). Gibt zurück, wie viele Figuren es erwischt hat.
   */
  runOver(car: { x: number; y: number; heading: number; hx: number; hz: number }, dirX: number, dirY: number): number;
  /** Ein Schritt der Simulation: Abläufe weiterschalten, Passanten anhalten oder wegschicken. */
  update(dt: number, player?: PlayerRef): void;
  /** Nach dem Zeichnen der Figuren: Rückstoß und Drehung auf die Figuren legen. */
  apply(camera: Object3D): void;
  /** Der Spieler deckt sich (rechte Maustaste): Schläge der Gegner werden abgefangen. */
  setBlocking(on: boolean): void;
  /** Schläge der Gegner auf den Spieler seit dem letzten Aufruf (leert die Liste). */
  takePlayerHits(): PlayerHit[];
  /** Alle Figuren, die man schlagen kann (Ort in Daten-Koordinaten und Phase der Reaktion); zum Ausprobieren und Prüfen. */
  people(): { x: number; y: number; phase: string; key: string; heading: number }[];
  /** Wie viele Figuren sind gerade in einer Reaktion? Wie viele davon liegen reglos (bewusstlos oder tot)? */
  readonly active: number;
  readonly lying: number;
  /** Wie viele greifen gerade den Spieler an? */
  readonly attackers: number;
  dispose(): void;
}

interface Entry {
  figure: Figure;
  key: string;
  walker: Walker | null;
  /** Kennung in der Szene (zum Entfernen) und Gruppe (Freunde). */
  sceneKey: string | null;
  group: string;
  state: ReactionState;
  frame: ReactionFrame | null;
  /** Wovor die Figur flieht (Ort des Schlags). */
  threat: { x: number; y: number };
  /** Zu wem sie hinsieht: null = zum Spieler. */
  watch: Figure | null;
  gesture: GestureKind | null;
  mood: string | null;
  /** Ausgangsort (Daten-Koordinaten, vor dem Rückstoß), vom letzten `apply`. */
  baseX: number;
  baseY: number;
  /** Versatz durch Rückstoß und Zugehen (Daten-Koordinaten, Meter), Richtung (Einheit) und Tempo (m/s) des Rückstoßes. */
  sx: number;
  sy: number;
  dirX: number;
  dirY: number;
  speed: number;
  /** Blickrichtung der Figur (Yaw) und wie sie sich ausrichtet: halten, zum Spieler drehen oder der Straße folgen. */
  yaw: number;
  mode: 'hold' | 'face' | 'free';
  free: number;
  /** Letzter Treffer (zum Formen von Sturz und Haltung). */
  lastHit: { px: number; pz: number; zone: Zone; force: number; source: StrikeSource; side: 1 | -1 } | null;
  ragdoll: Ragdoll | null;
  lyingPose: BodyPose | null;
  rise: { from: BodyPose; mirror: 1 | -1 } | null;
  /** Zeit am Boden (Sekunden) für das stille Verschwinden. */
  lyingFor: number;
  /** Fortschritt des Gegenschlags: Wurde schon gewertet? */
  attackDone: boolean;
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
    figure.gesture = (kind, seconds, immediate) => {
      if (!made.locked) made.gesture(kind, seconds, immediate);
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

/** Raum der Figur (x links, z vorn) zu Daten-Koordinaten bei Blickrichtung yaw. */
const toData = (yaw: number, lx: number, lz: number): [number, number] => {
  const wx = lx * Math.cos(yaw) + lz * Math.sin(yaw);
  const wz = -lx * Math.sin(yaw) + lz * Math.cos(yaw);
  return [wx, -wz];
};
/** Daten-Koordinaten (Richtung) zum Raum der Figur. */
const toLocal = (yaw: number, dx: number, dy: number): [number, number] => {
  const wx = dx;
  const wz = -dy;
  return [wx * Math.cos(yaw) - wz * Math.sin(yaw), wx * Math.sin(yaw) + wz * Math.cos(yaw)];
};

export function createFights(env: {
  crowd: Crowd;
  walkersView: WalkersView;
  scenes: Scenes;
  groundAt?: (x: number, y: number) => number;
}): Fights {
  const entries = new Map<Figure, Entry>();
  const look = new Vector3();
  const playerHits: PlayerHit[] = [];
  let blocking = false;
  let playerAt: PlayerRef = { x: 0, y: 0, yaw: 0 };

  const release = (entry: Entry) => {
    const control = controls.get(entry.figure);
    if (control) {
      control.locked = false;
      control.gesture(null);
      control.lookAt(null);
    }
    const fight = entry.figure.fight;
    if (fight) {
      fight.setPose(null);
      fight.setImpact(null);
      fight.setCondition({ shut: 0, pain: 0 });
      fight.setCrouch(0);
      fight.setDrive(null);
    }
    if (entry.mood) entry.figure.setMood('neutral');
    entry.figure.object.rotation.x = 0;
    if (entry.walker) entry.walker.rooted = false;
    entries.delete(entry.figure);
  };

  /** Der Passant geht von dem Ort weiter, an den ihn der Rückstoß gebracht hat (kein Zurückspringen). */
  const rebase = (entry: Entry) => {
    const w = entry.walker;
    if (!w || (Math.abs(entry.sx) < 0.01 && Math.abs(entry.sy) < 0.01)) return;
    // Rest des Weges ab der aktuellen Stelle.
    const points = w.path.points;
    const rest: number[] = [];
    for (let i = 1; i < w.path.cum.length; i++) if (w.path.cum[i] > w.s) rest.push(points[i * 2], points[i * 2 + 1]);
    if (rest.length === 0) rest.push(w.x + w.dx * 2, w.y + w.dy * 2);
    w.path = new Polyline([w.x + entry.sx, w.y + entry.sy, ...rest]);
    w.s = 0;
    w.lateral = 0;
    entry.sx = 0;
    entry.sy = 0;
  };

  /** Ort des Körpers (Daten-Koordinaten): bei Liegenden dort, wohin die Hüfte gefallen ist. */
  const centerOf = (entry: Entry | undefined, figure: Figure, baseX: number, baseY: number) => {
    if (!entry) return { x: baseX, y: baseY };
    let x = baseX + entry.sx;
    let y = baseY + entry.sy;
    const pose = entry.lyingPose ?? entry.ragdoll?.pose();
    if (pose && entry.frame?.ragdoll) {
      const scale = figure.object.scale.x;
      const [dx, dy] = toData(entry.yaw, pose.hips[0] * scale, pose.hips[2] * scale);
      x += dx;
      y += dy;
    }
    return { x, y };
  };

  type Candidate = MeleeCandidate & {
    figure: Figure;
    walker: Walker | null;
    key: string;
    sceneKey: string | null;
    group: string;
  };

  /** Alle Figuren, die man schlagen kann: Passanten und Leute in Szenen. */
  const candidates = () => {
    const list: Candidate[] = [];
    const push = (figure: Figure, walker: Walker | null, key: string, sceneKey: string | null, group: string) => {
      if (!figure.object.visible) return;
      const p = figure.object.position;
      const entry = entries.get(figure);
      const baseX = entry ? entry.baseX : p.x;
      const baseY = entry ? entry.baseY : -p.z;
      const c = centerOf(entry, figure, baseX, baseY);
      list.push({
        id: list.length,
        x: c.x,
        y: c.y,
        // Wer liegt, ist länglich: größerer Radius, damit man ihn trifft.
        r: entry?.frame?.ragdoll ? 0.5 : BODY_RADIUS,
        figure,
        walker,
        key,
        sceneKey,
        group,
      });
    };
    for (const walker of env.crowd.walkers) {
      env.walkersView.figuresOf(walker.id).forEach((figure, i) => {
        push(figure, walker, `walker:${walker.seed}:${i}`, null, `walker:${walker.id}`);
      });
    }
    for (const member of env.scenes.members())
      push(member.figure, null, `scene:${member.key}`, member.key, `scene:${member.group}`);
    return list;
  };

  const entryFor = (
    figure: Figure,
    key: string,
    walker: Walker | null,
    sceneKey: string | null,
    group: string,
  ): Entry => {
    let entry = entries.get(figure);
    if (!entry) {
      entry = {
        figure,
        key,
        walker,
        sceneKey,
        group,
        state: newReaction(key, walker !== null),
        frame: null,
        threat: { x: 0, y: 0 },
        watch: null,
        gesture: null,
        mood: null,
        baseX: figure.object.position.x,
        baseY: -figure.object.position.z,
        sx: 0,
        sy: 0,
        dirX: 0,
        dirY: 1,
        speed: 0,
        yaw: figure.object.rotation.y,
        mode: 'free',
        free: 1,
        lastHit: null,
        ragdoll: null,
        lyingPose: null,
        rise: null,
        lyingFor: 0,
        attackDone: false,
      };
      entries.set(figure, entry);
      figure.object.rotation.order = 'YXZ';
      take(figure);
    }
    return entry;
  };

  const groundFor = (entry: Entry) => {
    const at = env.groundAt;
    const scale = entry.figure.object.scale.x || 1;
    const baseGround = at ? at(entry.baseX, entry.baseY) : 0;
    return (lx: number, lz: number): number => {
      if (!at) return 0;
      const [dx, dy] = toData(entry.yaw, lx * scale, lz * scale);
      return (at(entry.baseX + entry.sx + dx, entry.baseY + entry.sy + dy) - baseGround) / scale;
    };
  };

  /** Fällt die Figur jetzt: Gerüst aus den Knochen im letzten Bild aufbauen, Schwung vom Taumeln mitnehmen. */
  const startFall = (entry: Entry) => {
    const fight = entry.figure.fight;
    const hit = entry.lastHit;
    if (!fight || !hit) return;
    const scale = entry.figure.object.scale.x || 1;
    const points = fight.points();
    // Der Rückstoß des Taumelns steckt jetzt im Körper (Raum der Figur).
    const [lx, lz] = toLocal(entry.yaw, entry.sx / scale, entry.sy / scale);
    for (const part of Object.keys(points) as (keyof typeof points)[]) {
      points[part][0] += lx;
      points[part][2] += lz;
    }
    const [vx, vz] = toLocal(entry.yaw, (entry.dirX * entry.speed) / scale, (entry.dirY * entry.speed) / scale);
    const ko = entry.state.koPending || entry.state.deadPending;
    const plan: FallPlan = fallPlanOf(entry.key, hit, ko, [vx, vz]);
    // Autos schleudern nach oben.
    entry.ragdoll = createRagdoll(points, plan, groundFor(entry));
    entry.sx = 0;
    entry.sy = 0;
    entry.speed = 0;
    entry.lyingPose = null;
    entry.rise = null;
  };

  /** Der Spieler wird angegriffen: trifft der Schlag, schiebt oder verfehlt er? */
  const landAttack = (entry: Entry) => {
    const c = centerOf(entry, entry.figure, entry.baseX, entry.baseY);
    const dx = playerAt.x - c.x;
    const dy = playerAt.y - c.y;
    const dist = Math.hypot(dx, dy);
    // Winkel zwischen Blickrichtung der Figur und dem Spieler.
    const fx = Math.sin(entry.yaw);
    const fy = -Math.cos(entry.yaw);
    const angle = dist < 1e-6 ? 0 : Math.acos(Math.max(-1, Math.min(1, (dx * fx + dy * fy) / dist)));
    const kind = entry.state.attack;
    const result = attackLands(kind, { dist, angle, blocking });
    playerHits.push({
      kind,
      result,
      damage: result === 'hit' ? ATTACK_DAMAGE[kind] : result === 'blocked' ? ATTACK_DAMAGE[kind] * 0.15 : 0,
      fromX: c.x,
      fromY: c.y,
    });
    entry.attackDone = true;
  };

  /** Den Treffer auf eine Figur anwenden: Zustand, Haltung, Umstehende. */
  const hitEntry = (
    target: Candidate,
    spec: {
      dirX: number;
      dirY: number;
      force: number;
      zone: Zone;
      source: StrikeSource;
      side: 1 | -1;
      from: { x: number; y: number };
    },
    list: Candidate[],
  ): PunchResult => {
    const entry = entryFor(target.figure, target.key, target.walker, target.sceneKey, target.group);
    const wasIdle = entry.state.phase === 'idle' || entry.state.phase === 'calm';
    const result = strike(entry.state, {
      dirX: spec.dirX,
      dirY: spec.dirY,
      force: spec.force,
      zone: spec.zone,
      source: spec.source,
      side: spec.side,
    });
    const distance = Math.hypot(target.x - spec.from.x, target.y - spec.from.y);
    if (result.outcome === 'none')
      return { hit: false, distance, down: true, flees: false, ko: false, dead: false, outcome: 'none' };
    // Der Körper spürt den Schub im Raum der Figur (Blickrichtung steht fest, solange sie getroffen wird).
    if (entry.mode === 'free') entry.yaw = entry.figure.object.rotation.y;
    entry.mode = 'hold';
    entry.free = 0;
    const [px, pz] = toLocal(entry.yaw, spec.dirX, spec.dirY);
    const len = Math.hypot(px, pz) || 1;
    const hit = {
      px: px / len,
      pz: pz / len,
      zone: spec.zone,
      force: spec.force,
      source: spec.source,
      side: spec.side,
    };
    entry.lastHit = hit;
    entry.threat = { x: spec.from.x, y: spec.from.y };
    entry.watch = null;
    entry.attackDone = false;
    const control = controls.get(entry.figure);
    const fight = entry.figure.fight;
    if (result.outcome === 'twitch') {
      // Wer schon liegt, zuckt (und der Körper rollt ein Stück).
      entry.ragdoll?.nudge(hit.px, hit.pz, Math.min(1, spec.force));
      entry.lyingPose = null;
    } else {
      fight?.setImpact({ force: spec.force, px: hit.px, pz: hit.pz, zone: spec.zone, side: spec.side });
      if (control) {
        control.gesture('hit', 60, true);
        entry.gesture = 'hit';
      }
      // Rückstoß in Schlagrichtung (Daten-Koordinaten).
      const l = Math.hypot(spec.dirX, spec.dirY) || 1;
      entry.dirX = spec.dirX / l;
      entry.dirY = spec.dirY / l;
    }
    // Die Umstehenden bekommen es mit.
    const severity = result.outcome === 'dead' ? 'dead' : result.outcome === 'ko' ? 'ko' : 'fight';
    if (result.outcome !== 'twitch' || wasIdle) {
      for (const other of list) {
        if (other.figure === target.figure) continue;
        const distanceTo = Math.hypot(other.x - target.x, other.y - target.y);
        if (distanceTo > WITNESS_RADIUS * (severity === 'fight' ? 1 : 1.5)) continue;
        const existing = entries.get(other.figure);
        if (existing && existing.state.phase !== 'idle' && existing.state.phase !== 'calm') continue;
        const witness = existing ?? entryFor(other.figure, other.key, other.walker, other.sceneKey, other.group);
        const reaction = alarm(witness.state, severity, { near: distanceTo, friend: other.group === target.group });
        if (reaction === null) {
          if (!existing) release(witness);
          continue;
        }
        witness.threat = { x: spec.from.x, y: spec.from.y };
        witness.watch = target.figure;
        witness.attackDone = false;
      }
    }
    return {
      hit: true,
      distance,
      down:
        result.outcome === 'fall' ||
        result.outcome === 'ko' ||
        result.outcome === 'dead' ||
        result.outcome === 'twitch',
      flees: entry.state.temper === 'coward' && entry.walker !== null,
      ko: result.ko && result.outcome !== 'dead',
      dead: result.outcome === 'dead',
      outcome: result.outcome,
    };
  };

  const missed: PunchResult = {
    hit: false,
    distance: 0,
    down: false,
    flees: false,
    ko: false,
    dead: false,
    outcome: 'none',
  };

  /** Der Spieler trifft Kopf oder Körper: aus Blickhöhe und Neigung. */
  const zoneOf = (player: PlayerRef, distance: number, lying: boolean): Zone => {
    if (lying) return 'body';
    const pitch = player.pitch ?? 0;
    const y = 1.7 + Math.tan(pitch) * distance;
    return y > 1.42 ? 'head' : 'body';
  };

  let nowAttackers = 0;

  return {
    get active() {
      return entries.size;
    },
    get lying() {
      let n = 0;
      for (const entry of entries.values()) if (isUnconscious(entry.state)) n++;
      return n;
    },
    get attackers() {
      return nowAttackers;
    },
    setBlocking(on) {
      blocking = on;
    },
    takePlayerHits() {
      return playerHits.splice(0, playerHits.length);
    },
    people() {
      return candidates().map((c) => ({
        x: c.x,
        y: c.y,
        key: c.key,
        phase: entries.get(c.figure)?.state.phase ?? 'idle',
        heading: c.figure.object.rotation.y,
      }));
    },
    punch(player, options = {}) {
      playerAt = player;
      const list = candidates();
      const found = pickTarget(player.x, player.y, player.yaw, list, {
        // Ein Schlag mit Anlauf reicht eine Handbreit weiter.
        reach: options.heavy ? MELEE.reach + 0.1 : MELEE.reach,
      });
      if (!found) return missed;
      const target = list[found.candidate.id as number];
      const dx = target.x - player.x;
      const dy = target.y - player.y;
      const entry = entries.get(target.figure);
      const lying =
        !!entry && (entry.state.phase === 'down' || entry.state.phase === 'ko' || entry.state.phase === 'dead');
      return hitEntry(
        target,
        {
          dirX: dx,
          dirY: dy,
          force: options.heavy ? FORCE.heavy : FORCE.jab,
          zone: zoneOf(player, found.distance, lying),
          source: 'fist',
          side: options.hand === 'L' ? 1 : -1,
          from: { x: player.x, y: player.y },
        },
        list,
      );
    },
    strike(spec) {
      const list = candidates();
      let best: Candidate | null = null;
      let bestDistance = spec.radius ?? 0.6;
      for (const c of list) {
        const d = Math.hypot(c.x - spec.x, c.y - spec.y) - c.r;
        if (d < bestDistance) {
          bestDistance = d;
          best = c;
        }
      }
      if (!best) return missed;
      return hitEntry(
        best,
        {
          dirX: spec.dirX,
          dirY: spec.dirY,
          force: spec.force,
          zone: spec.zone ?? 'body',
          source: spec.source,
          side: 1,
          from: { x: spec.x, y: spec.y },
        },
        list,
      );
    },
    runOver(car, dirX, dirY) {
      let count = 0;
      const speed = Math.hypot(dirX, dirY);
      const list = candidates();
      for (const target of list) {
        const push = pushFromBox(target.x, target.y, target.r + 0.1, car);
        if (push.dx === 0 && push.dy === 0) continue;
        // Weg vom Auto: in Fahrtrichtung, im Stand von der Mitte des Autos weg.
        const moving = speed > 0.5;
        const entry = entries.get(target.figure);
        // Wer schon liegt, wird nur bei Tempo überrollt (und nicht jedes Bild).
        if (entry && isDead(entry.state)) continue;
        if (entry && entry.state.phase === 'fall') continue;
        const force = VEHICLE_FORCE(speed);
        const result = hitEntry(
          target,
          {
            dirX: moving ? dirX : target.x - car.x,
            dirY: moving ? dirY : target.y - car.y,
            force,
            zone: 'body',
            source: 'vehicle',
            side: 1,
            from: { x: car.x, y: car.y },
          },
          list,
        );
        if (result.hit) count++;
      }
      return count;
    },
    update(dt, player) {
      if (player) playerAt = player;
      // Wie viele greifen gerade an?
      let attacking = 0;
      for (const entry of entries.values()) if (isAttacking(entry.state)) attacking++;
      nowAttackers = attacking;
      for (const entry of [...entries.values()]) {
        const { walker } = entry;
        // Der Passant ist weg (am Ende seines Weges, zu weit weg): Figur zurückgeben, Reaktion beenden.
        if (walker && !env.crowd.walkers.includes(walker)) {
          release(entry);
          continue;
        }
        const center = centerOf(entry, entry.figure, entry.baseX, entry.baseY);
        const dist = Math.hypot(playerAt.x - center.x, playerAt.y - center.y);
        const selfAttacking = isAttacking(entry.state) ? 1 : 0;
        const frame = stepReaction(entry.state, dt, {
          settled: entry.ragdoll ? entry.ragdoll.settled : true,
          playerDist: dist,
          attackers: attacking - selfAttacking,
        });
        entry.frame = frame;
        const control = controls.get(entry.figure);
        const fight = entry.figure.fight;
        // Ereignisse.
        for (const event of frame.events) {
          if (event === 'fall') startFall(entry);
          else if (event === 'rise' && entry.ragdoll) {
            entry.rise = { from: entry.ragdoll.pose(), mirror: entry.lastHit && entry.lastHit.px < 0 ? -1 : 1 };
            entry.lyingPose = null;
          } else if (event === 'attack-start') {
            entry.attackDone = false;
            control?.gesture(entry.state.attack, 1, true);
          } else if (event === 'attack-land' && !entry.attackDone) landAttack(entry);
        }
        if (frame.done) {
          rebase(entry);
          release(entry);
          continue;
        }
        if (walker) walker.rooted = frame.frozen;
        // Wer weg ist und tot bleibt, verschwindet unauffällig (nicht im Blick, weit weg oder lange her).
        if (isDead(entry.state)) {
          entry.lyingFor += dt;
          const dx = center.x - playerAt.x;
          const dy = center.y - playerAt.y;
          const distance = Math.hypot(dx, dy);
          const ahead = (-Math.sin(playerAt.yaw) * dx + Math.cos(playerAt.yaw) * dy) / (distance || 1);
          const unseen = distance > 14 && ahead < 0.2;
          if ((entry.lyingFor > 50 && unseen) || distance > 70) {
            if (entry.walker) {
              const index = env.crowd.walkers.indexOf(entry.walker);
              release(entry);
              if (index >= 0) env.crowd.walkers.splice(index, 1);
            } else {
              const key = entry.sceneKey;
              release(entry);
              if (key) env.scenes.remove(key);
            }
            continue;
          }
        } else entry.lyingFor = 0;

        // Flucht: vom Ort weitergehen, an den der Rückstoß die Figur gebracht hat.
        if (walker && isFleeing(entry.state) && !walker.fleeing) {
          rebase(entry);
          startFlee(walker, entry.threat.x, entry.threat.y, FLEE_TEMPO);
        }
        // Gesten und Gesicht.
        if (control && frame.gesture !== entry.gesture) {
          entry.gesture = frame.gesture;
          control.gesture(frame.gesture, frame.gesture === 'film' ? 30 : 60);
        }
        if (frame.mood) {
          if (frame.mood !== entry.mood) {
            entry.figure.setMood(frame.mood);
            entry.mood = frame.mood;
          }
        }
        fight?.setCondition({ shut: frame.shut, pain: frame.pain });
        fight?.setCrouch(frame.crouch);

        // Bewegung: Rückstoß mit Schritten, Zugehen auf den Gegner, Heimweg.
        let drive: number | null = null;
        const speedNow = frame.knockSpeed;
        const phase = entry.state.phase;
        const facing: [number, number] = [Math.sin(entry.yaw), -Math.cos(entry.yaw)];
        if (phase === 'stagger') {
          entry.sx += entry.dirX * speedNow * dt;
          entry.sy += entry.dirY * speedNow * dt;
          entry.speed = speedNow;
          drive = (entry.dirX * facing[0] + entry.dirY * facing[1]) * speedNow;
        } else if (frame.advance) {
          const dx = playerAt.x - center.x;
          const dy = playerAt.y - center.y;
          const d = Math.hypot(dx, dy) || 1;
          if (d > 0.95) {
            entry.sx += (dx / d) * CLOSE_SPEED * dt;
            entry.sy += (dy / d) * CLOSE_SPEED * dt;
            drive = CLOSE_SPEED;
          }
        } else if (!entry.ragdoll || !frame.ragdoll) {
          // Scene-Leute gehen nach der Aufregung auf ihren Platz zurück; Passanten übernimmt der Weg (rebase).
          const left = Math.hypot(entry.sx, entry.sy);
          if (left > 0.02 && !entry.walker && phase !== 'idle') {
            const step = Math.min(left, 1.1 * dt);
            entry.sx -= (entry.sx / left) * step;
            entry.sy -= (entry.sy / left) * step;
            drive = step / dt;
          }
        }
        fight?.setDrive(drive);
        if (!frame.ragdoll && entry.ragdoll && phase !== 'rise') {
          entry.ragdoll = null;
          entry.rise = null;
          fight?.setPose(null);
        }

        // Liegen und Aufstehen.
        if (frame.ragdoll && entry.ragdoll && fight) {
          if (phase === 'rise' && entry.rise) {
            const frameRise = risePose(entry.rise.from, frame.rise, entry.rise.mirror, fight.dims(), groundFor(entry));
            fight.setPose(frameRise.pose, frameRise.weight);
            entry.lyingPose = frameRise.pose;
          } else {
            const r = entry.ragdoll;
            if (!r.settled || !entry.lyingPose) {
              r.step(dt);
              entry.lyingPose = r.pose();
              fight.setPose(entry.lyingPose, 1);
            }
          }
        } else if (frame.ragdoll && !entry.ragdoll && !fight) {
          // Figuren ohne Gerüst (andere Bauart) kippen einfach um.
          entry.figure.object.rotation.x = -(Math.PI / 2) * ease(entry.state.t / TIMING.rise);
        }
        if (phase === 'dazed' && fight) fight.setPose(null);
        // Drehsteuerung: im Kampf zum Spieler, beim Fallen und Taumeln gehalten, sonst folgt die Figur der Straße.
        const facePlayer =
          phase === 'guard' ||
          phase === 'close' ||
          phase === 'windup' ||
          phase === 'swing' ||
          phase === 'recover' ||
          phase === 'dazed';
        const hold = phase === 'stagger' || frame.ragdoll;
        const nextMode = facePlayer ? 'face' : hold ? 'hold' : 'free';
        if (nextMode === 'free' && entry.mode !== 'free') entry.free = 0;
        entry.mode = nextMode;
        if (nextMode === 'free') entry.free = Math.min(1, entry.free + dt * 2.2);
        if (nextMode === 'face') {
          const target = figureYaw(playerAt.x - center.x, playerAt.y - center.y);
          entry.yaw += angleDelta(entry.yaw, target) * (1 - Math.exp(-dt * (phase === 'close' ? 9 : 7)));
        }
      }
    },
    apply(camera) {
      for (const entry of entries.values()) {
        const frame = entry.frame;
        if (!frame) continue;
        const object = entry.figure.object;
        const control = controls.get(entry.figure);
        // Ausgangsort merken (vor dem Versatz), Blickrichtung der Straße merken.
        entry.baseX = object.position.x;
        entry.baseY = -object.position.z;
        const streetYaw = object.rotation.y;
        // Blick: Wer getroffen wurde, sieht zum Spieler; Umstehende zum Getroffenen.
        if (control) {
          if (entry.watch) {
            const p = entry.watch.object.position;
            look.set(p.x, p.y + entry.watch.height * 0.9, p.z);
            control.lookAt(look);
          } else if (frame.frozen || frame.fleeing) {
            control.lookAt(frame.fleeing || frame.ragdoll ? null : camera.position);
          }
        }
        // Blickrichtung: gehalten oder zum Spieler gedreht; wer wieder der Straße folgt, dreht weich zurück.
        if (entry.mode === 'free') entry.yaw += angleDelta(entry.yaw, streetYaw) * Math.max(0.05, entry.free);
        object.rotation.y = entry.yaw;
        object.position.x += entry.sx;
        object.position.z += -entry.sy;
        if (env.groundAt && (entry.sx !== 0 || entry.sy !== 0)) {
          object.position.y = env.groundAt(entry.baseX + entry.sx, entry.baseY + entry.sy);
        }
      }
    },
    dispose() {
      for (const entry of [...entries.values()]) release(entry);
    },
  };
}
