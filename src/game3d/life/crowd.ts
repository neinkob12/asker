// Passanten als Simulation: Jeder hat eine Art (bummeln, einkaufen, Hund ausführen, joggen, Kinderwagen, telefonieren,
// Pärchen, ältere Leute), ein Ziel im Wegnetz (paths.ts) und läuft dorthin, hält rechts, weicht anderen und dem
// Spieler aus, bleibt mal stehen (Schaufenster, Hund schnüffelt, Anruf). Am Ziel sucht er sich ein neues. Passanten
// leben nur in einem Umkreis um den Spieler. Reine Logik ohne three.js, Zufall fest aus einem Schlüssel.

import { keyedRandom } from '../../core';
import { type LinePoint, Polyline, reverseLine } from './geom';
import { findWalkPath, smoothWalkPath, type WalkEnv, type WalkGraph } from './paths';

export const WALKER_KINDS = ['stroll', 'shopper', 'dog', 'jogger', 'stroller', 'phone', 'couple', 'elder'] as const;
export type WalkerKind = (typeof WALKER_KINDS)[number];

export interface WalkerSpec {
  /** Gehtempo (m/s). */
  speed: number;
  /** Alle wie viele Sekunden bleibt er stehen, und wie lange (jeweils von bis). */
  pauseEvery: readonly [number, number];
  pauseFor: readonly [number, number];
  /** Breite für das Ausweichen (Meter). */
  width: number;
}

export const WALKER_SPECS: Readonly<Record<WalkerKind, WalkerSpec>> = {
  stroll: { speed: 1.3, pauseEvery: [40, 90], pauseFor: [2, 5], width: 0.6 },
  shopper: { speed: 1.15, pauseEvery: [25, 45], pauseFor: [3, 7], width: 0.8 },
  dog: { speed: 1.05, pauseEvery: [12, 22], pauseFor: [2, 5], width: 0.9 },
  jogger: { speed: 2.9, pauseEvery: [400, 600], pauseFor: [0, 0], width: 0.6 },
  stroller: { speed: 1.0, pauseEvery: [50, 90], pauseFor: [3, 6], width: 0.9 },
  phone: { speed: 1.0, pauseEvery: [14, 26], pauseFor: [4, 9], width: 0.6 },
  couple: { speed: 1.1, pauseEvery: [35, 70], pauseFor: [3, 6], width: 1.3 },
  elder: { speed: 0.85, pauseEvery: [30, 60], pauseFor: [3, 6], width: 0.7 },
};

/** Mischung der Arten (Gewichte) und gewünschte Zahl im Umkreis. */
export interface CrowdMix {
  count: number;
  kinds: Partial<Record<WalkerKind, number>>;
}

export interface Walker {
  id: number;
  kind: WalkerKind;
  /** Fester Schlüssel für Aussehen und Kleinigkeiten (Hund, Tüten …). */
  seed: number;
  path: Polyline;
  s: number;
  /** Ort (Mitte, mit seitlichem Versatz) und Blickrichtung. */
  x: number;
  y: number;
  dx: number;
  dy: number;
  speed: number;
  /** Seitlicher Versatz zum Weg (rechts positiv). */
  lateral: number;
  /** Steht gerade (Sekunden übrig) und nächster Halt in Sekunden. */
  pause: number;
  untilPause: number;
  /** Letzter Knoten des Weges (für das nächste Ziel). */
  goal: number;
  /** Auf der Fahrbahn (Überweg)? */
  onRoad: boolean;
  /** Faktor auf das Gehtempo (1 = normal; auf der Flucht höher, siehe `startFlee`). */
  tempo: number;
  /** Rennt weg: bleibt nicht stehen und verschwindet am Ende des Weges. */
  fleeing: boolean;
  /** Steht fest (getroffen, am Boden): weicht auch dem Spieler nicht seitlich aus. */
  rooted: boolean;
}

/**
 * Der Passant rennt von (fromX, fromY) weg (nach einem Schlag, einem Streit in der Nähe): Kommt die Gefahr von
 * vorn, kehrt er auf seinem Weg um; am Ende des Weges verschwindet er.
 */
/** Wer wegrennt, verschwindet erst, wenn er so weit vom Spieler weg ist (Meter). */
const FLEE_VANISH_DISTANCE = 20;

export function startFlee(w: Walker, fromX: number, fromY: number, tempo: number): void {
  w.fleeing = true;
  w.tempo = tempo;
  w.pause = 0;
  const ahead = (fromX - w.x) * w.dx + (fromY - w.y) * w.dy;
  if (ahead > 0) {
    w.path = new Polyline(reverseLine(w.path.points));
    w.s = Math.max(0, w.path.length - w.s);
  }
}

export interface CrowdInput {
  player: { x: number; y: number };
  mix: CrowdMix;
  /** Feste Hindernisse (stehende Leute, Musiker …). */
  obstacles: readonly { x: number; y: number; r: number }[];
}

export interface CrowdOptions {
  /** Liegt der Punkt auf der Fahrbahn? */
  onRoad(x: number, y: number): boolean;
  /** Umkreis um den Spieler, in dem Passanten leben, und wo neue auftauchen. */
  radius?: number;
  spawnMin?: number;
  /** Plätze, die öfter Ziel sind (dort trifft man sich, dort ist was los). */
  hotspots?: readonly { x: number; y: number; r: number }[];
}

export interface Crowd {
  readonly walkers: Walker[];
  /**
   * Ein Passant erscheint bei (x, y) und rennt von dort auf dem Wegnetz weg (der Fahrer, den der Spieler aus dem Auto
   * geholt hat). Gibt ihn zurück, oder null, wenn kein Weg in der Nähe liegt.
   */
  spawnRunner(x: number, y: number, tempo: number): Walker | null;
  step(dt: number, input: CrowdInput): void;
  fill(input: CrowdInput): void;
}

const KEEP_RIGHT = 0.4;
/** Anteil der Wege mit einem Platz als Ziel. */
const HOT_SHARE = 0.35;
/** Persönlicher Raum um den Spieler: so weit vorn und seitlich weicht man aus (Meter). */
const PLAYER_AHEAD = 5;
const PLAYER_REACH = 1.4;

export function createCrowd(graph: WalkGraph, env: WalkEnv, key: string, options: CrowdOptions): Crowd {
  const rng = keyedRandom(`life:crowd:${key}`);
  const radius = options.radius ?? 95;
  const spawnMin = options.spawnMin ?? 55;
  const walkers: Walker[] = [];
  let nextId = 1;
  // Nur Knoten in großen zusammenhängenden Teilen taugen als Start und Ziel.
  const usable: number[] = [];
  for (let i = 0; i < graph.x.length; i++) if (graph.componentSize[graph.component[i]] >= 40) usable.push(i);
  const hot = usable.filter((i) =>
    (options.hotspots ?? []).some((h) => Math.hypot(graph.x[i] - h.x, graph.y[i] - h.y) <= h.r),
  );
  const point: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  const between = (range: readonly [number, number]) => range[0] + rng() * (range[1] - range[0]);

  const pickKind = (mix: CrowdMix): WalkerKind => {
    const entries = Object.entries(mix.kinds) as [WalkerKind, number][];
    const sum = entries.reduce((a, [, w]) => a + w, 0);
    let roll = rng() * sum;
    for (const [kind, w] of entries) {
      roll -= w;
      if (roll <= 0) return kind;
    }
    return 'stroll';
  };

  /** Neuer Weg ab Knoten from: Ziel 40 bis 150 m entfernt im selben Teil des Netzes. */
  const route = (from: number): { path: Polyline; goal: number } | null => {
    for (let attempt = 0; attempt < 8; attempt++) {
      // Gut ein Drittel der Wege führt über einen der Plätze.
      const toHot = hot.length > 0 && rng() < HOT_SHARE;
      const pool = toHot ? hot : usable;
      const to = pool[Math.floor(rng() * pool.length)];
      if (graph.component[to] !== graph.component[from]) continue;
      const d = Math.hypot(graph.x[to] - graph.x[from], graph.y[to] - graph.y[from]);
      if (d < (toHot ? 20 : 40) || d > 150) continue;
      const nodes = findWalkPath(graph, from, to);
      if (nodes.length < 2) continue;
      const path = new Polyline(smoothWalkPath(graph, nodes, env));
      if (path.length < 15) continue;
      return { path, goal: to };
    }
    return null;
  };

  const trySpawn = (input: CrowdInput, near: boolean): boolean => {
    if (usable.length === 0) return false;
    for (let attempt = 0; attempt < 10; attempt++) {
      const start = usable[Math.floor(rng() * usable.length)];
      const d = Math.hypot(graph.x[start] - input.player.x, graph.y[start] - input.player.y);
      if (d > radius - 8 || d < (near ? 4 : spawnMin)) continue;
      const way = route(start);
      if (!way) continue;
      const kind = pickKind(input.mix);
      const spec = WALKER_SPECS[kind];
      // Beim Füllen am Start irgendwo auf dem Weg, sonst am Anfang (am Rand des Umkreises).
      const s = near ? rng() * way.path.length * 0.8 : 0;
      way.path.at(s, point);
      const walker: Walker = {
        id: nextId++,
        kind,
        seed: Math.floor(rng() * 1e9),
        path: way.path,
        s,
        x: point.x,
        y: point.y,
        dx: point.dx,
        dy: point.dy,
        speed: spec.speed,
        lateral: KEEP_RIGHT,
        pause: 0,
        untilPause: between(spec.pauseEvery) * (0.3 + rng() * 0.7),
        goal: way.goal,
        onRoad: false,
        tempo: 1,
        fleeing: false,
        rooted: false,
      };
      walkers.push(walker);
      return true;
    }
    return false;
  };

  const crowd: Crowd = {
    walkers,
    spawnRunner(x, y, tempo) {
      // Nächster Knoten des Wegnetzes im Umkreis, dann irgendein Weg von dort.
      let start = -1;
      let best = 18;
      for (const i of usable) {
        const d = Math.hypot(graph.x[i] - x, graph.y[i] - y);
        if (d < best) {
          best = d;
          start = i;
        }
      }
      if (start < 0) return null;
      let way = route(start);
      for (let attempt = 0; attempt < 5 && !way; attempt++) way = route(start);
      // Erst zum Knoten, dann den Weg entlang (findet sich keiner, endet er am Knoten und ist dort weg).
      const path = new Polyline([x, y, graph.x[start], graph.y[start], ...(way ? way.path.points.slice(2) : [])]);
      path.at(0, point);
      const kind: WalkerKind = 'stroll';
      const walker: Walker = {
        id: nextId++,
        kind,
        seed: Math.floor(rng() * 1e9),
        path,
        s: 0,
        x,
        y,
        dx: point.dx,
        dy: point.dy,
        speed: WALKER_SPECS[kind].speed,
        lateral: 0,
        pause: 0,
        untilPause: 1e9,
        goal: way?.goal ?? start,
        onRoad: options.onRoad(x, y),
        tempo,
        fleeing: true,
        rooted: false,
      };
      walkers.push(walker);
      return walker;
    },
    fill(input) {
      for (let i = 0; i < input.mix.count * 3 && walkers.length < input.mix.count; i++) trySpawn(input, true);
    },
    step(dt, input) {
      if (dt <= 0) return;
      if (walkers.length < input.mix.count) trySpawn(input, false);
      // Zu viele (es ist Nacht geworden): die am weitesten entfernten gehen zuerst.
      if (walkers.length > input.mix.count + 2) {
        let far = -1;
        let farD = 60;
        walkers.forEach((w, i) => {
          const d = Math.hypot(w.x - input.player.x, w.y - input.player.y);
          if (d > farD) {
            farD = d;
            far = i;
          }
        });
        if (far >= 0) walkers.splice(far, 1);
      }

      for (let i = walkers.length - 1; i >= 0; i--) {
        const w = walkers[i];
        const spec = WALKER_SPECS[w.kind];
        if (Math.hypot(w.x - input.player.x, w.y - input.player.y) > radius) {
          walkers.splice(i, 1);
          continue;
        }
        // Halten: stehen bleiben, dann weiter.
        if (w.pause > 0) {
          w.pause -= dt;
          w.speed = Math.max(0, w.speed - dt * 3);
        } else {
          w.untilPause -= dt;
          if (w.untilPause <= 0 && !w.onRoad && !w.fleeing) {
            w.pause = between(spec.pauseFor);
            w.untilPause = between(spec.pauseEvery);
          }
        }
        w.path.at(w.s, point);
        const fx = point.dx;
        const fy = point.dy;
        // Ausweichen: andere vor einem (Korridor), der Spieler, feste Hindernisse.
        let lateralGoal = KEEP_RIGHT;
        let slow = 1;
        const consider = (ox: number, oy: number, width: number, oncoming: boolean, player: boolean) => {
          const rx = ox - w.x;
          const ry = oy - w.y;
          const ahead = rx * fx + ry * fy;
          if (ahead <= 0 || ahead > (player ? PLAYER_AHEAD : 3.2)) return;
          const side = rx * fy - ry * fx;
          const reach = player ? PLAYER_REACH : (spec.width + width) / 2 + 0.15;
          if (Math.abs(side) > reach) return;
          // Weg vom anderen: Er ist rechts (side > 0), also nach links ausweichen, und umgekehrt.
          const away = side > 0 ? -1 : 1;
          lateralGoal = KEEP_RIGHT + away * (player ? 1.5 : oncoming ? 0.55 : 0.8);
          // Vor dem Spieler: langsamer, bis man vorbei ist, und nie näher als gut einen Meter.
          if (player) slow = Math.min(slow, Math.max(0, (ahead - 1.2) / 2.5), 0.75);
          else if (!oncoming) slow = Math.min(slow, Math.max(0, (ahead - 0.9) / 1.2));
        };
        for (const o of walkers) {
          if (o === w) continue;
          const oncoming = o.dx * fx + o.dy * fy < -0.3;
          // Langsamere vor einem bremsen, schnellere nicht.
          if (!oncoming && o.speed >= w.speed && o.pause <= 0) continue;
          consider(o.x, o.y, WALKER_SPECS[o.kind].width, oncoming, false);
        }
        for (const o of input.obstacles) consider(o.x, o.y, o.r * 2, false, false);
        consider(input.player.x, input.player.y, 0.6, false, true);
        lateralGoal = w.rooted ? w.lateral : Math.max(-1.4, Math.min(1.9, lateralGoal));
        const want = w.pause > 0 || w.rooted ? 0 : spec.speed * slow * w.tempo;
        w.speed += Math.max(-dt * 4, Math.min(dt * (w.fleeing ? 5 : 2), want - w.speed));
        w.s += w.speed * dt;
        // Seitlich nur, wo man stehen kann (nicht in die Hauswand, nicht auf die Fahrbahn).
        const onRoad = options.onRoad(point.x, point.y);
        let target = lateralGoal;
        if (!onRoad) {
          const tx = point.x + fy * target;
          const ty = point.y - fx * target;
          if (!env.standable(tx, ty)) target = Math.abs(target) > 0.5 ? target * 0.4 : 0;
        }
        w.lateral += Math.max(-dt * 0.9, Math.min(dt * 0.9, target - w.lateral));
        if (w.s >= w.path.length) {
          // Wer weggerannt ist, ist weg, aber erst, wenn er ein Stück vom Spieler entfernt ist: Sonst verschwände ein
          // Getroffener nach ein paar Metern vor den Augen (kurzer Rest des Weges).
          const away = Math.hypot(w.x - input.player.x, w.y - input.player.y);
          const next = w.fleeing && away > FLEE_VANISH_DISTANCE ? null : route(w.goal);
          if (!next) {
            walkers.splice(i, 1);
            continue;
          }
          w.path = next.path;
          w.goal = next.goal;
          w.s = 0;
        }
        w.path.at(w.s, point);
        // Blickrichtung weich nachziehen.
        const k = 1 - Math.exp(-dt * 6);
        const ndx = w.dx + (point.dx - w.dx) * k;
        const ndy = w.dy + (point.dy - w.dy) * k;
        const len = Math.hypot(ndx, ndy) || 1;
        w.dx = ndx / len;
        w.dy = ndy / len;
        w.x = point.x + point.dy * w.lateral;
        w.y = point.y - point.dx * w.lateral;
        w.onRoad = options.onRoad(w.x, w.y);
      }
    },
  };
  return crowd;
}
