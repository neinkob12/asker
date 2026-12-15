// Passanten als Simulation: Jeder hat eine Art (bummeln, einkaufen, Hund ausführen, joggen, Kinderwagen, telefonieren,
// Pärchen, ältere Leute), ein Ziel im Wegnetz (paths.ts) und läuft dorthin, hält rechts, weicht anderen und dem
// Spieler aus, bleibt mal stehen (Schaufenster, Hund schnüffelt, Anruf), wartet an roten Ampeln und geht in Türen
// hinein. Am Ziel sucht er sich ein neues. Passanten leben nur in einem Umkreis um den Spieler. Reine Logik ohne
// three.js, Zufall fest aus einem Schlüssel.
//
// Der Körper ist die Wahrheit: Jeder Passant hat eine Blickrichtung (`heading`), dreht sie mit begrenzter Rate auf das
// Ziel zu (Weg mit Vorausblick, nicht Punkt zu Punkt) und geht immer in Richtung seines Körpers; je größer der Winkel
// zum Ziel, desto langsamer, bei einer Kehrtwende bleibt er stehen und dreht sich. So geht nie jemand rückwärts.

import { keyedRandom } from '../../core';
import { angleDelta, type LinePoint, Polyline, reverseLine } from './geom';
import { findWalkPath, nearestWalkNode, smoothWalkPath, type WalkEnv, type WalkGraph } from './paths';
import type { CrossingSignal } from './signals';

export const WALKER_KINDS = ['stroll', 'shopper', 'dog', 'jogger', 'stroller', 'phone', 'couple', 'elder'] as const;
export type WalkerKind = (typeof WALKER_KINDS)[number];

export interface WalkerSpec {
  /** Gehtempo (m/s) in Ruhe, ohne persönlichen Faktor (0,93 bis 1,07, Eilige 1,15 bis 1,27). */
  speed: number;
  /** Alle wie viele Sekunden bleibt er stehen, und wie lange (jeweils von bis). */
  pauseEvery: readonly [number, number];
  pauseFor: readonly [number, number];
  /** Breite für das Ausweichen (Meter). */
  width: number;
}

export const WALKER_SPECS: Readonly<Record<WalkerKind, WalkerSpec>> = {
  stroll: { speed: 1.1, pauseEvery: [40, 90], pauseFor: [2, 5], width: 0.6 },
  shopper: { speed: 1.0, pauseEvery: [25, 45], pauseFor: [3, 7], width: 0.8 },
  dog: { speed: 0.95, pauseEvery: [12, 22], pauseFor: [2, 5], width: 0.9 },
  jogger: { speed: 2.6, pauseEvery: [400, 600], pauseFor: [0, 0], width: 0.6 },
  stroller: { speed: 0.9, pauseEvery: [50, 90], pauseFor: [3, 6], width: 0.9 },
  phone: { speed: 0.85, pauseEvery: [14, 26], pauseFor: [4, 9], width: 0.6 },
  couple: { speed: 0.95, pauseEvery: [35, 70], pauseFor: [3, 6], width: 1.3 },
  elder: { speed: 0.75, pauseEvery: [30, 60], pauseFor: [3, 6], width: 0.7 },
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
  /** Ort (Mitte, mit seitlichem Versatz) und Blickrichtung (Einheitsvektor aus `heading`). */
  x: number;
  y: number;
  dx: number;
  dy: number;
  /** Richtung des Körpers (Winkel in Daten-Koordinaten). Er geht immer dorthin, wohin der Körper zeigt. */
  heading: number;
  /** Tempo in Blickrichtung (m/s, nie negativ). */
  speed: number;
  /** Persönlicher Faktor auf das Gehtempo (Eilige, Gemütliche). */
  pace: number;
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
  /** Wartet gerade (Ampel, Verkehr, Gedränge); null, wenn er geht oder aus eigenem Grund steht (`pause`). */
  wait: 'light' | 'traffic' | 'queue' | 'jam' | null;
  /** Ausweichen mit Gedächtnis: Seite (−1 links, 1 rechts, 0 keine) und wie lange sie noch gilt. */
  dodge: -1 | 0 | 1;
  dodgeLeft: number;
  /** Wie lange er schon wartet (Ampel, Verkehr), wie lange er ohne Grund nicht vorankommt, wie lange er andere nicht beachtet. */
  patience: number;
  stuck: number;
  ghost: number;
  /** Wie lange er gegen etwas Festes läuft. */
  blocked: number;
  /** Beim Stehen: Richtung, in die er sieht (Schaufenster, umschauen); null: so lassen. */
  facing: number | null;
  /** Das Ziel ist eine Tür: Er geht hinein und ist weg. */
  door: { x: number; y: number } | null;
  /** Bleibt noch so lange eng am Weg (nach einem Hindernis am Rand: kein Abkürzen, kein seitlicher Versatz). */
  hug: number;
  /** Zwischenspeicher für den seitlichen Versatz (Wunsch, Ergebnis der Prüfung, Sekunden bis zur nächsten Prüfung). */
  latGoal: number;
  latTarget: number;
  latCheck: number;
  /** Der Weg, mit dem die Steuerung zuletzt gerechnet hat (wird er von außen getauscht, setzt sie neu auf). */
  tracked: Polyline | null;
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
  /** Blickrichtung des Spielers (Daten-Winkel in rad): Wer neu erscheint, tut es nicht in seinem Blickfeld. */
  yaw?: number;
  /** Zeit (Sekunden) für Ampeln. */
  time?: number;
  /** Fahrzeuge im Verkehr (Zebrastreifen ohne Ampel: nicht vor ein schnelles Auto laufen). */
  vehicles?: readonly { x: number; y: number; dx: number; dy: number; speed: number }[];
  /** Regen: etwas schneller gehen. */
  rain?: boolean;
}

export interface CrowdOptions {
  /** Liegt der Punkt auf der Fahrbahn? */
  onRoad(x: number, y: number): boolean;
  /** Umkreis um den Spieler, in dem Passanten leben, und wo neue auftauchen. */
  radius?: number;
  spawnMin?: number;
  /** Plätze, die öfter Ziel sind (dort trifft man sich, dort ist was los). */
  hotspots?: readonly { x: number; y: number; r: number }[];
  /** Haustüren (Ort, Richtung nach außen): Dort erscheinen Leute, und manche gehen hinein. */
  doors?: readonly { x: number; y: number; nx: number; ny: number }[];
  /** Ladenfronten (Mitte, Richtung nach außen): Davor bleibt man mal stehen und sieht ins Fenster. */
  fronts?: readonly { x: number; y: number; nx: number; ny: number }[];
  /** Ampeln: Darf man hier über die Fahrbahn? null: keine Ampel (dann zählt der Verkehr). */
  signal?(x: number, y: number, tx: number, ty: number, time: number): CrossingSignal | null;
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
/** Anteil der Wege mit einem Platz bzw. einer Haustür als Ziel. */
const HOT_SHARE = 0.35;
const DOOR_SHARE = 0.22;
/** Persönlicher Raum um den Spieler: so weit vorn und seitlich weicht man aus (Meter). */
const PLAYER_AHEAD = 5;
const PLAYER_REACH = 1.4;
/** Drehrate des Körpers (rad/s) beim Gehen und auf der Flucht, und wie scharf er dem Winkelfehler folgt (1/s). */
const TURN_RATE = 5.2;
const FLEE_TURN_RATE = 9;
const TURN_GAIN = 7;
/** Beim Stehen: langsam umschauen (rad/s). */
const LOOK_RATE = 1.6;
/** Beschleunigen, bremsen (m/s²). */
const ACCEL = 1.8;
const DECEL = 3.6;
/** Winkel zum Ziel, bis zu dem er mit vollem Tempo geht, und ab dem er steht (rad). */
const ALIGN_FULL = 0.5;
const ALIGN_ZERO = 1.4;
/** Blickfeld des Spielers: halber Winkel (rad), in dem nichts erscheinen oder verschwinden soll. */
const SEEN_ANGLE = 1.05;
/** So nah an einem Hindernis (Meter) darf der Körper noch gehen. */
const BODY_CLEAR = 0.3;
/** Mindestabstand zweier Passanten (Meter): Näher schiebt man sich auseinander. */
const MIN_SEPARATION = 0.5;
/** Länger als so viele Sekunden wartet niemand an einer Ampel oder vor einem Auto. */
const PATIENCE = 26;

const clamp = (v: number, lo: number, hi: number) => (v < lo ? lo : v > hi ? hi : v);

/** Eine Stelle, an der ein Weg die Fahrbahn betritt (Meter ab Anfang), mit Ort und Richtung der Fahrbahn. */
interface Span {
  s0: number;
  s1: number;
  x: number;
  y: number;
  tx: number;
  ty: number;
}
/** Die Fahrbahnstellen eines Weges, nach und nach gesucht (nur, wo jemand hinsieht). */
interface SpanScan {
  scanned: number;
  inside: boolean;
  spans: Span[];
}

interface Portal {
  x: number;
  y: number;
  node: number;
}

interface Route {
  path: Polyline;
  goal: number;
  door: Portal | null;
}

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
  // Türen mit einem Weg dorthin.
  const portals: Portal[] = [];
  for (const door of options.doors ?? []) {
    // Der Ort vor der Tür (nicht in der Wand): Dort erscheinen sie, dorthin gehen sie und sind weg.
    const px = door.x + door.nx * 0.8;
    const py = door.y + door.ny * 0.8;
    if (env.solid?.(px, py, 0.3) || options.onRoad(px, py)) continue;
    const node = nearestWalkNode(graph, px, py, 6);
    if (node < 0 || graph.componentSize[graph.component[node]] < 40) continue;
    if (!env.open(px, py, graph.x[node], graph.y[node])) continue;
    // Der Weg von der Tür zum Gehweg liegt ganz auf dem Gehweg.
    const legLength = Math.hypot(graph.x[node] - px, graph.y[node] - py);
    let leg = true;
    for (let k = 1; k <= Math.ceil(legLength / 0.8); k++) {
      const t = k / (Math.ceil(legLength / 0.8) + 1);
      if (options.onRoad(px + (graph.x[node] - px) * t, py + (graph.y[node] - py) * t)) leg = false;
    }
    if (leg) portals.push({ x: px, y: py, node });
  }
  const point: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  const probe: LinePoint = { x: 0, y: 0, dx: 1, dy: 0 };
  const between = (range: readonly [number, number]) => range[0] + rng() * (range[1] - range[0]);
  const scans = new WeakMap<Polyline, SpanScan>();
  /** Wie viele Wege in diesem Schritt noch berechnet werden dürfen (Wegsuche ist teuer: höchstens einer je Schritt). */
  let routeBudget = Number.POSITIVE_INFINITY;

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

  /** Richtung (Winkel) des Anfangs eines Weges. */
  const startAngle = (path: Polyline): number => {
    path.at(0, point);
    const x0 = point.x;
    const y0 = point.y;
    path.at(Math.min(2.5, path.length), point);
    return Math.atan2(point.y - y0, point.x - x0);
  };

  /**
   * Neuer Weg ab Knoten from: Ziel 40 bis 150 m entfernt im selben Teil des Netzes, oder eine Haustür. Von mehreren
   * Möglichkeiten nimmt er die, die am wenigsten Kehrtwende verlangt (bei `heading`).
   */
  const route = (from: number, heading: number | null): Route | null => {
    let best: Route | null = null;
    let bestScore = Number.NEGATIVE_INFINITY;
    let found = 0;
    routeBudget--;
    for (let attempt = 0; attempt < 8 && found < 2; attempt++) {
      const toDoor = portals.length > 0 && rng() < DOOR_SHARE;
      const toHot = !toDoor && hot.length > 0 && rng() < HOT_SHARE;
      const door = toDoor ? portals[Math.floor(rng() * portals.length)] : null;
      const pool = toHot ? hot : usable;
      const to = door ? door.node : pool[Math.floor(rng() * pool.length)];
      if (graph.component[to] !== graph.component[from]) continue;
      const d = Math.hypot(graph.x[to] - graph.x[from], graph.y[to] - graph.y[from]);
      if (d < (toHot || door ? 20 : 40) || d > 150) continue;
      const nodes = findWalkPath(graph, from, to);
      if (nodes.length < 2) continue;
      const points = smoothWalkPath(graph, nodes, env);
      if (door) points.push(door.x, door.y);
      const path = new Polyline(points);
      if (path.length < 15) continue;
      found++;
      const score = (heading === null ? 0 : Math.cos(startAngle(path) - heading)) + 0.2 * rng();
      if (score > bestScore) {
        bestScore = score;
        best = { path, goal: to, door };
      }
    }
    return best;
  };

  /** Ist der Punkt (x, y) im Blickfeld des Spielers (im Winkel, ohne Wand dazwischen)? */
  const visible = (x: number, y: number, input: CrowdInput): boolean => {
    const dx = x - input.player.x;
    const dy = y - input.player.y;
    if (Math.hypot(dx, dy) < 2) return true;
    if (input.yaw !== undefined && Math.abs(angleDelta(input.yaw, Math.atan2(dy, dx))) > SEEN_ANGLE) return false;
    return env.open(input.player.x, input.player.y, x, y);
  };

  const makeWalker = (kind: WalkerKind, path: Polyline, s: number, goal: number, door: Portal | null): Walker => {
    const spec = WALKER_SPECS[kind];
    path.at(s, point);
    const seed = Math.floor(rng() * 1e9);
    // Eilige und Gemütliche: das Tempo streut, einige hetzen.
    const hurry = (kind === 'stroll' || kind === 'phone' || kind === 'shopper') && rng() < 0.14;
    const walker: Walker = {
      id: nextId++,
      kind,
      seed,
      path,
      s,
      x: point.x,
      y: point.y,
      dx: Math.cos(startAngle(path)),
      dy: Math.sin(startAngle(path)),
      heading: startAngle(path),
      speed: spec.speed,
      pace: hurry ? 1.15 + rng() * 0.12 : 0.93 + rng() * 0.14,
      lateral: KEEP_RIGHT,
      pause: 0,
      untilPause: between(spec.pauseEvery) * (0.3 + rng() * 0.7),
      goal,
      onRoad: false,
      tempo: 1,
      fleeing: false,
      rooted: false,
      wait: null,
      dodge: 0,
      dodgeLeft: 0,
      patience: 0,
      stuck: 0,
      ghost: 0,
      blocked: 0,
      facing: null,
      door: door ? { x: door.x, y: door.y } : null,
      hug: 0,
      latGoal: KEEP_RIGHT,
      latTarget: KEEP_RIGHT,
      latCheck: 0,
      tracked: path,
    };
    // Mitten auf dem Weg (beim Füllen): Blick wie der Weg dort.
    path.at(s, point);
    walker.dx = point.dx;
    walker.dy = point.dy;
    walker.heading = Math.atan2(point.dy, point.dx);
    walker.dx = Math.cos(walker.heading);
    walker.dy = Math.sin(walker.heading);
    return walker;
  };

  const trySpawn = (input: CrowdInput, near: boolean): boolean => {
    if (usable.length === 0) return false;
    for (let attempt = 0; attempt < 10 && routeBudget > 0; attempt++) {
      // Manche kommen aus einer Haustür (nur, wo der Spieler nicht hinsieht oder eine Wand dazwischen ist).
      const fromDoor = !near && portals.length > 0 && rng() < 0.3;
      const portal = fromDoor ? portals[Math.floor(rng() * portals.length)] : null;
      const start = portal ? portal.node : usable[Math.floor(rng() * usable.length)];
      const sx = portal ? portal.x : graph.x[start];
      const sy = portal ? portal.y : graph.y[start];
      const d = Math.hypot(sx - input.player.x, sy - input.player.y);
      if (d > radius - 8 || d < (near ? 4 : portal ? 14 : spawnMin)) continue;
      if (!near && visible(sx, sy, input)) continue;
      const way = route(start, null);
      if (!way) continue;
      const kind = pickKind(input.mix);
      if (portal) {
        // Von der Tür auf den Gehweg.
        const path = new Polyline([portal.x, portal.y, ...way.path.points]);
        walkers.push(makeWalker(kind, path, 0, way.goal, way.door));
        return true;
      }
      // Beim Füllen am Start irgendwo auf dem Weg, sonst am Anfang (am Rand des Umkreises).
      const s = near ? rng() * way.path.length * 0.8 : 0;
      walkers.push(makeWalker(kind, way.path, s, way.goal, way.door));
      return true;
    }
    return false;
  };

  /** Fahrbahnstellen eines Weges bis `upTo` Meter (nach und nach, jede Stelle einmal geprüft). */
  const spansUpTo = (path: Polyline, upTo: number): Span[] => {
    let scan = scans.get(path);
    if (!scan) {
      scan = { scanned: 0, inside: false, spans: [] };
      scans.set(path, scan);
    }
    const stop = Math.min(path.length, upTo);
    while (scan.scanned <= stop) {
      path.at(scan.scanned, probe);
      const on = options.onRoad(probe.x, probe.y);
      if (on && !scan.inside) {
        scan.inside = true;
        scan.spans.push({ s0: scan.scanned, s1: path.length, x: probe.x, y: probe.y, tx: -probe.dy, ty: probe.dx });
      } else if (!on && scan.inside) {
        scan.inside = false;
        scan.spans[scan.spans.length - 1].s1 = scan.scanned;
      }
      scan.scanned += 0.5;
    }
    return scan.spans;
  };

  /** Darf er jetzt auf die Fahrbahn? Mit Ampel zählt sie, sonst der Verkehr. */
  const mayCross = (span: Span, input: CrowdInput): { go: boolean; why: 'light' | 'traffic' } => {
    const signal = options.signal?.(span.x, span.y, span.tx, span.ty, input.time ?? 0);
    if (signal) return { go: signal.go, why: 'light' };
    for (const v of input.vehicles ?? []) {
      if (v.speed < 1.2) continue;
      const rx = span.x - v.x;
      const ry = span.y - v.y;
      const ahead = rx * v.dx + ry * v.dy;
      if (ahead < 0 || ahead > v.speed * 3) continue;
      if (Math.abs(rx * -v.dy + ry * v.dx) > 5) continue;
      return { go: false, why: 'traffic' };
    }
    return { go: true, why: 'traffic' };
  };

  /** Setzt die Steuerung neu auf, wenn jemand von außen den Weg getauscht hat (Flucht, Rückstoß nach einem Schlag). */
  const resync = (w: Walker) => {
    w.tracked = w.path;
    w.path.at(w.s, point);
    const tx = point.x + point.dy * w.lateral;
    const ty = point.y - point.dx * w.lateral;
    if (Math.hypot(tx - w.x, ty - w.y) > 0.05) {
      w.x = tx;
      w.y = ty;
    }
  };

  /** Vorwärts auf dem Weg: Meter ab Anfang des Punktes in der Nähe, nie zurück. */
  const progress = (w: Walker): number => {
    const p = w.path.points;
    const cum = w.path.cum;
    let lo = 0;
    let hi = cum.length - 1;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if (cum[mid] <= w.s) lo = mid;
      else hi = mid;
    }
    let best = w.s;
    for (let k = lo; k < Math.min(cum.length - 1, lo + 4); k++) {
      const ax = p[k * 2];
      const ay = p[k * 2 + 1];
      const bx = p[k * 2 + 2];
      const by = p[k * 2 + 3];
      const len = cum[k + 1] - cum[k];
      if (len < 1e-6) continue;
      const t = clamp(((w.x - ax) * (bx - ax) + (w.y - ay) * (by - ay)) / (len * len), 0, 1);
      const px = ax + (bx - ax) * t;
      const py = ay + (by - ay) * t;
      if (Math.hypot(w.x - px, w.y - py) > 3) continue;
      best = Math.max(best, cum[k] + t * len);
    }
    return best;
  };

  /** Eine Ladenfront in der Nähe, vor der er steht (Blickrichtung zum Fenster), sonst null. */
  const windowFacing = (w: Walker): number | null => {
    let best: number | null = null;
    let bestD = 3.2;
    for (const f of options.fronts ?? []) {
      const rx = w.x - f.x;
      const ry = w.y - f.y;
      const d = Math.hypot(rx, ry);
      if (d >= bestD || rx * f.nx + ry * f.ny <= 0) continue;
      bestD = d;
      best = Math.atan2(-f.ny, -f.nx);
    }
    return best;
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
      let way = route(start, null);
      for (let attempt = 0; attempt < 5 && !way; attempt++) way = route(start, null);
      // Erst zum Knoten, dann den Weg entlang (findet sich keiner, endet er am Knoten und ist dort weg).
      const path = new Polyline([x, y, graph.x[start], graph.y[start], ...(way ? way.path.points.slice(2) : [])]);
      const walker = makeWalker('stroll', path, 0, way?.goal ?? start, null);
      walker.lateral = 0;
      walker.pause = 0;
      walker.untilPause = 1e9;
      walker.tempo = tempo;
      walker.fleeing = true;
      walker.speed = 0;
      walker.onRoad = options.onRoad(x, y);
      walkers.push(walker);
      return walker;
    },
    fill(input) {
      for (let i = 0; i < input.mix.count * 3 && walkers.length < input.mix.count; i++) trySpawn(input, true);
    },
    step(dt, input) {
      if (dt <= 0) return;
      dt = Math.min(dt, 0.1);
      routeBudget = 1;
      if (walkers.length < input.mix.count) trySpawn(input, false);
      // Zu viele (es ist Nacht geworden): die am weitesten entfernten gehen zuerst, aber nicht vor den Augen des Spielers.
      if (walkers.length > input.mix.count + 2) {
        let far = -1;
        let farD = 60;
        walkers.forEach((w, i) => {
          const d = Math.hypot(w.x - input.player.x, w.y - input.player.y);
          if (d > farD && !w.rooted && !visible(w.x, w.y, input)) {
            farD = d;
            far = i;
          }
        });
        if (far >= 0) walkers.splice(far, 1);
      }
      const px = input.player.x;
      const py = input.player.y;
      const rainFactor = input.rain ? 1.1 : 1;

      for (let i = walkers.length - 1; i >= 0; i--) {
        const w = walkers[i];
        const spec = WALKER_SPECS[w.kind];
        const away = Math.hypot(w.x - px, w.y - py);
        if (away > radius && (away > radius + 30 || !visible(w.x, w.y, input))) {
          walkers.splice(i, 1);
          continue;
        }
        if (w.path !== w.tracked) resync(w);
        if (w.rooted) {
          // Getroffen oder am Boden: steht, die Figur gehört dem Kampf.
          w.speed = Math.max(0, w.speed - dt * 6);
          w.wait = null;
          w.onRoad = options.onRoad(w.x, w.y);
          continue;
        }

        // Halten: stehen bleiben, dann weiter (nicht auf der Fahrbahn, nicht kurz vor einem Übergang).
        const spans = spansUpTo(w.path, w.s + 9);
        let span: Span | null = null;
        for (const sp of spans) {
          if (sp.s1 > w.s) {
            span = sp;
            break;
          }
        }
        const beforeSpan = span !== null && span.s0 > w.s && !w.onRoad;
        if (w.pause > 0) {
          w.pause -= dt;
        } else {
          w.untilPause -= dt;
          if (w.untilPause <= 0 && !w.onRoad && !w.fleeing && !(beforeSpan && (span as Span).s0 - w.s < 9)) {
            w.pause = between(spec.pauseFor);
            w.untilPause = between(spec.pauseEvery);
            const shop = w.kind === 'stroll' || w.kind === 'shopper' || w.kind === 'couple' ? windowFacing(w) : null;
            // Sonst schaut er sich um (nicht beim Telefonieren: dort bleibt der Blick).
            w.facing = shop ?? (w.kind === 'phone' ? null : w.heading + (rng() - 0.5) * 1.6);
          }
        }
        const standing = w.pause > 0;

        // Wegpunkt mit Vorausblick, mit seitlichem Versatz (rechts halten, ausweichen).
        if (w.hug > 0) w.hug -= dt;
        const look = w.hug > 0 ? 0.5 : clamp(0.7 + w.speed * 0.6, 0.7, 2.4);
        w.path.at(Math.min(w.path.length, w.s + look), point);
        const fx = Math.cos(w.heading);
        const fy = Math.sin(w.heading);
        w.dx = fx;
        w.dy = fy;
        const tdx = point.dx;
        const tdy = point.dy;

        // Ausweichen: andere vor einem (Korridor), der Spieler, feste Hindernisse.
        let lateralGoal = KEEP_RIGHT;
        let slow = 1;
        let blockedBy: 'walker' | 'player' | null = null;
        let hit = false;
        const consider = (
          ox: number,
          oy: number,
          width: number,
          oncoming: boolean,
          who: 'walker' | 'player' | 'fixed',
          closing = 0,
        ) => {
          const rx = ox - w.x;
          const ry = oy - w.y;
          const ahead = rx * fx + ry * fy;
          const player = who === 'player';
          // Schnelle Begegnung (Jogger): früher ausweichen.
          if (ahead <= 0 || ahead > (player ? PLAYER_AHEAD : 3.2 + closing * 0.9)) return;
          const side = rx * fy - ry * fx;
          const reach = player ? PLAYER_REACH : (spec.width + width) / 2 + 0.15;
          if (Math.abs(side) > reach) return;
          hit = true;
          // Auf welche Seite? Wer schon ausweicht, bleibt dabei; sonst weg vom anderen, genau davor nach rechts.
          if (w.dodge === 0) w.dodge = side > 0.22 ? -1 : side < -0.22 ? 1 : 1;
          w.dodgeLeft = 1.4;
          lateralGoal = KEEP_RIGHT + w.dodge * (player ? 1.5 : oncoming ? 0.55 : 0.8);
          // Vor dem Spieler: langsamer, bis man vorbei ist, und nie näher als gut einen Meter.
          if (player) {
            slow = Math.min(slow, Math.max(0, (ahead - 1.2) / 2.5), 0.75);
            if (ahead < 2.4) blockedBy = 'player';
          } else if (!oncoming) {
            slow = Math.min(slow, Math.max(0, (ahead - 0.9) / 1.2));
            if (ahead < 1.6) blockedBy = blockedBy ?? 'walker';
          }
        };
        const avoiding = w.ghost <= 0;
        if (!avoiding) w.ghost -= dt;
        for (const o of walkers) {
          if (o === w) continue;
          const rx = o.x - w.x;
          if (rx > 6 || rx < -6) continue;
          const ry = o.y - w.y;
          if (ry > 6 || ry < -6) continue;
          const d = Math.hypot(rx, ry);
          if (d < MIN_SEPARATION && d > 1e-4 && !w.fleeing && !standing) {
            // Zu nah: der Gehende macht Platz (wer steht, wird nicht geschoben); sind beide unterwegs, jeder zur Hälfte.
            const share = o.pause > 0 || o.rooted || o.speed < 0.2 ? 1 : 0.5;
            const push = Math.min((MIN_SEPARATION - d) * share, dt * 0.7) / d;
            const nx = w.x - rx * push;
            const ny = w.y - ry * push;
            if (!env.solid?.(nx, ny, BODY_CLEAR) && (w.onRoad || !options.onRoad(nx, ny))) {
              w.x = nx;
              w.y = ny;
            }
          }
          if (!avoiding) continue;
          const oncoming = o.dx * fx + o.dy * fy < -0.3;
          // Langsamere vor einem bremsen, schnellere nicht.
          if (!oncoming && o.speed >= w.speed && o.pause <= 0) continue;
          consider(o.x, o.y, WALKER_SPECS[o.kind].width, oncoming, 'walker', oncoming ? w.speed + o.speed : 0);
        }
        if (avoiding) {
          for (const o of input.obstacles) consider(o.x, o.y, o.r * 2, false, 'fixed');
          consider(px, py, 0.6, false, 'player');
        }
        // Wer um sein Leben rennt, bremst nicht hinter anderen und wartet nicht im Stau: Er weicht aus und drängt durch.
        if (w.fleeing) {
          slow = 1;
          blockedBy = null;
        }
        if (!hit) {
          w.dodgeLeft -= dt;
          if (w.dodgeLeft <= 0) w.dodge = 0;
          // Noch auf der Seite bleiben, bis man vorbei ist (nicht gleich zurückschwenken).
          else lateralGoal = KEEP_RIGHT + w.dodge * 0.55;
        }

        // Ampel und Verkehr an der Fahrbahn vor ihm.
        let waitReason: 'light' | 'traffic' | null = null;
        if (beforeSpan && !w.fleeing) {
          const sp = span as Span;
          const gap = sp.s0 - w.s;
          if (gap < 7) {
            const cross = mayCross(sp, input);
            if (!cross.go && w.patience < PATIENCE) {
              // Bis kurz vor die Bordsteinkante gehen und dort stehen.
              const room = gap - 0.7;
              slow = Math.min(slow, clamp(room / 2.2, 0, 1));
              if (room < 0.35) {
                waitReason = cross.why;
                w.patience += dt;
              }
            } else if (cross.go) w.patience = 0;
          }
        } else if (!beforeSpan) w.patience = 0;

        // Seitlich nur, wo man stehen kann (nicht in die Hauswand, nicht auf die Fahrbahn).
        lateralGoal = clamp(lateralGoal, -1.4, 1.9);
        w.latCheck -= dt;
        if (w.latCheck <= 0 || Math.abs(lateralGoal - w.latGoal) > 0.05) {
          w.latCheck = 0.25;
          w.latGoal = lateralGoal;
          w.latTarget = lateralGoal;
          if (!options.onRoad(point.x, point.y)) {
            const tx = point.x + tdy * lateralGoal;
            const ty = point.y - tdx * lateralGoal;
            if (!env.standable(tx, ty)) w.latTarget = Math.abs(lateralGoal) > 0.5 ? lateralGoal * 0.4 : 0;
          }
        }
        const target = w.hug > 0 ? 0 : w.latTarget;
        w.lateral += clamp(target - w.lateral, -dt * 1.3, dt * 1.3);
        const gx = point.x + tdy * w.lateral;
        const gy = point.y - tdx * w.lateral;

        // Lenken: Der Körper dreht sich mit begrenzter Rate zum Ziel, das Tempo folgt dem Winkel.
        const gdx = gx - w.x;
        const gdy = gy - w.y;
        const gdist = Math.hypot(gdx, gdy);
        const wanted = gdist > 0.05 ? Math.atan2(gdy, gdx) : w.heading;
        const error = angleDelta(w.heading, wanted);
        let rate: number;
        // Erst zum Stehen kommen, dann umschauen (nicht im Gleiten drehen).
        if (standing && w.facing !== null)
          rate = w.speed < 0.25 ? clamp(angleDelta(w.heading, w.facing) * 3, -LOOK_RATE, LOOK_RATE) : 0;
        else if (standing || waitReason || slow < 0.05) rate = 0;
        else {
          // Im Gehen dreht man weiter, je schneller man ist, desto weiter ist der Bogen (Radius mindestens ein halber Meter);
          // auf der Stelle dreht man am schnellsten.
          const top = w.fleeing ? FLEE_TURN_RATE : TURN_RATE;
          const limit = w.speed < 0.3 ? top : Math.max(1.2, w.speed * (w.fleeing ? 3 : 1.6));
          rate = clamp(error * TURN_GAIN, -Math.min(limit, top), Math.min(limit, top));
        }
        w.heading += rate * dt;
        if (w.heading > Math.PI) w.heading -= Math.PI * 2;
        else if (w.heading < -Math.PI) w.heading += Math.PI * 2;
        w.dx = Math.cos(w.heading);
        w.dy = Math.sin(w.heading);

        const align = clamp((ALIGN_ZERO - Math.abs(error)) / (ALIGN_ZERO - ALIGN_FULL), 0, 1);
        const base = spec.speed * w.pace * w.tempo * (w.fleeing || w.kind === 'jogger' ? 1 : rainFactor);
        const want = standing || waitReason ? 0 : base * slow * align;
        const brake = standing ? DECEL * 0.85 : waitReason ? DECEL * 1.3 : DECEL;
        w.speed += clamp(want - w.speed, -brake * dt, (w.fleeing ? 5 : ACCEL) * dt);
        if (w.speed < 0.01) w.speed = 0;

        // Wer gerade wartet, sagt es: nicht „steht ohne Grund“.
        if (waitReason) w.wait = waitReason;
        else if (!standing && blockedBy && w.speed < 0.25 && want < 0.3)
          w.wait = blockedBy === 'walker' && w.stuck < 5 ? 'queue' : 'jam';
        else w.wait = null;
        if (!standing && !waitReason && want > 0.3 && w.speed < 0.1 && !w.wait) {
          w.stuck += dt;
        } else if (w.wait === 'queue' || w.wait === 'jam') w.stuck += dt;
        else w.stuck = 0;
        if (w.stuck > 3.5) {
          // Festgefahren: kurz durch die anderen hindurch und auf die andere Seite.
          w.ghost = 2.5;
          w.dodge = w.dodge === 1 ? -1 : 1;
          w.dodgeLeft = 2.5;
          w.stuck = 0;
        }

        // Gehen, immer in Blickrichtung; nicht in Feste hinein.
        const step = w.speed * dt;
        let roadX = Number.NaN;
        let roadY = Number.NaN;
        let roadHere = false;
        if (step > 0) {
          // Streift schon der Weg etwas Festes (Laterne am Rand), darf er weiter, solange er nicht hineingeht.
          const grazing = env.solid?.(w.x, w.y, BODY_CLEAR) ?? false;
          const clear = grazing ? 0.12 : BODY_CLEAR;
          // Auf die Fahrbahn nur, wo der Weg sie quert (sonst bleibt er auf dem Gehweg).
          const mayEnterRoad = w.fleeing || w.onRoad || (span !== null && span.s0 - w.s < 2.4);
          const free = (nx: number, ny: number) => {
            if (env.solid?.(nx, ny, clear)) return false;
            if (mayEnterRoad) return true;
            roadX = nx;
            roadY = ny;
            roadHere = options.onRoad(nx, ny);
            return !roadHere;
          };
          let moved = w.onRoad || free(w.x + w.dx * step, w.y + w.dy * step);
          if (moved) {
            w.x += w.dx * step;
            w.y += w.dy * step;
            w.blocked = Math.max(0, w.blocked - dt);
          } else {
            // Etwas Festes davor: am Hindernis vorbei schleifen (seitlich versetzt weiter), sonst stehen bleiben.
            w.lateral *= 0.5;
            for (const turn of [0.5, -0.5]) {
              const nx = w.x + Math.cos(w.heading + turn) * step;
              const ny = w.y + Math.sin(w.heading + turn) * step;
              if (free(nx, ny)) {
                w.x = nx;
                w.y = ny;
                // Der Körper dreht ein Stück mit (er geht nicht seitwärts am Hindernis vorbei).
                w.heading += turn * 0.5;
                w.dx = Math.cos(w.heading);
                w.dy = Math.sin(w.heading);
                moved = true;
                break;
              }
            }
            w.hug = 1.5;
            if (moved) w.blocked = Math.max(0, w.blocked - dt * 0.5);
            else {
              w.blocked += dt;
              w.speed = Math.max(0, w.speed - dt * 6);
              if (w.blocked > 1.2) {
                // Festgefahren (ein Pfosten genau auf dem Weg): ein Stück weiter vorn auf dem Weg weitermachen.
                w.s = Math.min(w.path.length, w.s + 2);
                w.path.at(w.s, probe);
                w.x = probe.x;
                w.y = probe.y;
                w.lateral = 0;
                w.blocked = 0;
              }
            }
          }
        }
        w.s = progress(w);
        w.onRoad = w.x === roadX && w.y === roadY ? roadHere : options.onRoad(w.x, w.y);
        // Weit vom Weg (zum Beispiel nach einem Stoß): zurück auf den Weg.
        if (!w.fleeing && !w.onRoad) {
          w.path.at(w.s, probe);
          if (Math.hypot(w.x - probe.x, w.y - probe.y) > 4) {
            w.x = probe.x;
            w.y = probe.y;
          }
        }

        // Am Ende des Weges.
        if (w.s >= w.path.length - 0.5 - w.speed * 0.1) {
          const dPlayer = Math.hypot(w.x - px, w.y - py);
          // Wer weggerannt ist, ist weg, aber erst ein Stück vom Spieler entfernt (sonst verschwände ein Getroffener
          // nach ein paar Metern vor den Augen); vorher rennt er auf einem neuen Weg weiter.
          if (w.fleeing && dPlayer > FLEE_VANISH_DISTANCE) {
            walkers.splice(i, 1);
            continue;
          }
          if (w.door) {
            // Er geht hinein (nicht vor den Augen aus der Nähe: dann bleibt er kurz stehen).
            if (dPlayer > 6 || !visible(w.x, w.y, input)) {
              walkers.splice(i, 1);
              continue;
            }
            w.pause = Math.max(w.pause, 0.8);
            continue;
          }
          // Wegsuche ist teuer: höchstens eine je Schritt, die anderen warten kurz am Ende ihres Weges.
          if (routeBudget <= 0) continue;
          const next = route(w.goal, w.heading);
          if (!next) {
            // Kein Weg gefunden: kurz stehen bleiben und noch einmal suchen (verschwinden nur außer Sicht).
            w.pause = Math.max(w.pause, 0.3);
            w.patience += 1;
            if (w.patience > 6 && !visible(w.x, w.y, input)) walkers.splice(i, 1);
            continue;
          }
          w.patience = 0;
          w.path = next.path;
          w.tracked = next.path;
          w.goal = next.goal;
          w.door = next.door ? { x: next.door.x, y: next.door.y } : null;
          w.s = 0;
        }
      }
      routeBudget = Number.POSITIVE_INFINITY;
    },
  };
  return crowd;
}
