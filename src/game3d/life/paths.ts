// Wegnetz der Fußgänger: Gehweglinien neben den Fahrbahnen (Mittellinie um halbe Breite plus Abstand versetzt), Fuß-
// und Spielstraßen in der Mitte, ein Raster auf Plätzen, Überwege an den Enden der Straßen. Was auf einem Haus, den
// Gleisen oder zu nah an einem Hindernis liegt, fällt weg; Verbindungen durch eine Wand auch. Reine Logik ohne three.js:
// Was „begehbar“ ist, sagt die Umgebung (WalkEnv), damit Tests mit einfachen Flächen auskommen.

import type { Crossing } from '../world/ground';
import type { KiezRoad } from '../world/types';
import { offsetLine, PointGrid, Polyline } from './geom';

export interface WalkEnv {
  /** Darf hier jemand stehen? (Gehweg oder Platz, kein Haus, keine Gleise, Abstand zu Hindernissen.) */
  standable(x: number, y: number): boolean;
  /** Ist die Strecke frei, ohne Wand dazwischen? */
  open(ax: number, ay: number, bx: number, by: number): boolean;
  /** Liegt hier etwas Festes (Haus, Wand, Möbel, Baum, Brunnen) im Umkreis r? Ohne Angabe: nein. */
  solid?(x: number, y: number, r: number): boolean;
}

export interface WalkGraph {
  x: number[];
  y: number[];
  links: number[][];
  /** Zusammenhängende Teile des Netzes: Nummer je Knoten. */
  component: number[];
  /** Größe je Teil. */
  componentSize: number[];
  grid: PointGrid;
  /** Die Übergänge im Netz (nur, wenn sie aus der Welt kamen): zwischen zwei Knoten, die Strecke quert die Fahrbahn. */
  crossings: WalkCrossing[];
}

/** Ein Übergang als Kante des Wegnetzes. */
export interface WalkCrossing {
  /** Knoten auf den beiden Gehwegen. */
  a: number;
  b: number;
  /** Mitte, Richtung der Fahrbahn (Einheitsvektor), Länge zwischen den Knoten. */
  x: number;
  y: number;
  tx: number;
  ty: number;
  length: number;
  /** Mit Ampel (Furt) oder ohne (Zebrastreifen). */
  signalled: boolean;
}

export interface WalkGraphOptions {
  /** Abstand der Punkte entlang einer Linie (Meter). */
  step?: number;
  /** Abstand des Gehwegs von der Bordsteinkante (Meter). */
  margin?: number;
  /** Plätze, auf denen ein Raster aus Punkten liegt. */
  plazas?: readonly { x: number; y: number; r: number }[];
  /** Halbe Kantenlänge des Ausschnitts: Punkte am Rand fallen weg. */
  half?: number;
  /**
   * Die Übergänge der Welt (Zebrastreifen und Furten, nur wenige: die Daten kennen nicht alle). Dazu entstehen immer
   * Überwege an den Enden der Straßen (an Kreuzungen quert man auch ohne Streifen).
   */
  crossings?: readonly Crossing[];
}

/** Fahrbahnen mit Gehweg auf beiden Seiten. */
export const SIDEWALK_CLASSES: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary', 'residential']);
/** Wege, auf denen man in der Mitte geht. */
const CENTER_CLASSES: ReadonlySet<string> = new Set(['pedestrian', 'footway', 'living_street']);

const MERGE = 1.1;
const LINK = 4.3;

export function buildWalkGraph(roads: readonly KiezRoad[], env: WalkEnv, options: WalkGraphOptions = {}): WalkGraph {
  const step = options.step ?? 3;
  const margin = options.margin ?? 2;
  const half = options.half ?? Number.POSITIVE_INFINITY;
  const x: number[] = [];
  const y: number[] = [];
  const links: number[][] = [];
  const grid = new PointGrid(6);

  /** Strecke frei und überall Gehweg (auch zwischen den Punkten: dünne Pfosten liegen oft genau dazwischen). */
  const edgeOk = (ax: number, ay: number, bx: number, by: number): boolean => {
    if (!env.open(ax, ay, bx, by)) return false;
    const len = Math.hypot(bx - ax, by - ay);
    const samples = Math.floor(len / 0.8);
    for (let k = 1; k <= samples; k++) {
      const t = k / (samples + 1);
      if (!env.standable(ax + (bx - ax) * t, ay + (by - ay) * t)) return false;
    }
    return true;
  };
  const link = (a: number, b: number) => {
    if (a === b || links[a].includes(b)) return;
    links[a].push(b);
    links[b].push(a);
  };
  /** Legt einen Punkt an oder nimmt einen vorhandenen ganz in der Nähe. -1, wenn man dort nicht stehen kann. */
  const node = (px: number, py: number): number => {
    if (Math.abs(px) > half - 2 || Math.abs(py) > half - 2) return -1;
    let found = -1;
    let best = MERGE;
    grid.near(px, py, MERGE, (i) => {
      const d = Math.hypot(x[i] - px, y[i] - py);
      if (d < best) {
        best = d;
        found = i;
      }
    });
    if (found >= 0) return found;
    if (!env.standable(px, py)) return -1;
    x.push(px);
    y.push(py);
    links.push([]);
    grid.add(x.length - 1, px, py);
    return x.length - 1;
  };
  /** Punkte entlang eines Linienzugs, Nachbarn verbunden, wenn nichts dazwischen ist. */
  const walkLine = (line: readonly number[]) => {
    const poly = new Polyline(line);
    if (poly.length < 1) return;
    const count = Math.max(1, Math.round(poly.length / step));
    let prev = -1;
    for (let i = 0; i <= count; i++) {
      const p = poly.at((i / count) * poly.length);
      const index = node(p.x, p.y);
      if (index >= 0 && prev >= 0 && edgeOk(x[prev], y[prev], x[index], y[index])) link(prev, index);
      prev = index;
    }
  };

  for (const road of roads) {
    if (SIDEWALK_CLASSES.has(road.class)) {
      const offset = road.width / 2 + margin;
      walkLine(offsetLine(road.line, offset));
      walkLine(offsetLine(road.line, -offset));
    } else if (CENTER_CLASSES.has(road.class)) {
      walkLine(road.line);
    }
  }
  for (const plaza of options.plazas ?? []) {
    const spacing = 4;
    for (let gy = -plaza.r; gy <= plaza.r; gy += spacing) {
      for (let gx = -plaza.r; gx <= plaza.r; gx += spacing) {
        if (gx * gx + gy * gy <= plaza.r * plaza.r) node(plaza.x + gx, plaza.y + gy);
      }
    }
  }
  // Nachbarn in der Nähe verbinden: Ecken, Einmündungen, das Raster der Plätze.
  for (let i = 0; i < x.length; i++) {
    grid.near(x[i], y[i], LINK, (j) => {
      if (j <= i || Math.hypot(x[j] - x[i], y[j] - y[i]) > LINK) return;
      if (edgeOk(x[i], y[i], x[j], y[j])) link(i, j);
    });
  }
  const nearestNode = (px: number, py: number, radius: number): number => {
    let found = -1;
    let best = radius;
    grid.near(px, py, radius, (i) => {
      const d = Math.hypot(x[i] - px, y[i] - py);
      if (d < best) {
        best = d;
        found = i;
      }
    });
    return found;
  };
  const crossingEdges: WalkCrossing[] = [];
  const crossingKeys = new Set<number>();
  const addCrossing = (a: number, b: number, tx: number, ty: number, signalled: boolean) => {
    const key = Math.min(a, b) * 100000 + Math.max(a, b);
    if (crossingKeys.has(key)) return;
    crossingKeys.add(key);
    link(a, b);
    crossingEdges.push({
      a,
      b,
      x: (x[a] + x[b]) / 2,
      y: (y[a] + y[b]) / 2,
      tx,
      ty,
      length: Math.hypot(x[a] - x[b], y[a] - y[b]),
      signalled,
    });
  };
  // Überwege: die Übergänge der Welt (Knoten kurz hinter dem Bordstein, Anschluss an die Gehwege daneben) ...
  for (const c of options.crossings ?? []) {
    const ends: number[] = [];
    for (const [from, to] of [
      [c.a, c.b],
      [c.b, c.a],
    ] as const) {
      const len = Math.hypot(from.x - to.x, from.y - to.y) || 1;
      const ux = (from.x - to.x) / len;
      const uy = (from.y - to.y) / len;
      let found = -1;
      for (const inward of [0.9, 1.4, 2.0]) {
        found = node(from.x + ux * inward, from.y + uy * inward);
        if (found >= 0) break;
      }
      if (found < 0) break;
      // Anschluss an die Gehwege: die nächsten Knoten (links und rechts) in der Nähe.
      grid.near(x[found], y[found], 5.5, (j) => {
        if (j !== found && env.open(x[found], y[found], x[j], y[j])) link(found, j);
      });
      ends.push(found);
    }
    if (ends.length === 2 && ends[0] !== ends[1]) addCrossing(ends[0], ends[1], c.tx, c.ty, c.signalled);
  }
  // ... und kurz hinter dem Anfang und vor dem Ende jeder Straße mit Gehwegen, auf langen Straßen auch dazwischen.
  for (const road of roads) {
    if (!SIDEWALK_CLASSES.has(road.class)) continue;
    const poly = new Polyline(road.line);
    if (poly.length < 14) continue;
    const spots = [7, poly.length - 7];
    for (let s = 70; s < poly.length - 35; s += 70) spots.push(s);
    const offset = road.width / 2 + margin;
    for (const s of spots) {
      const p = poly.at(s);
      // Rechts von der Laufrichtung: (dy, −dx).
      const a = nearestNode(p.x + p.dy * offset, p.y - p.dx * offset, 2.6);
      const b = nearestNode(p.x - p.dy * offset, p.y + p.dx * offset, 2.6);
      if (a < 0 || b < 0) continue;
      if (Math.hypot(x[a] - x[b], y[a] - y[b]) > road.width + margin * 2 + 3) continue;
      if (env.open(x[a], y[a], x[b], y[b])) {
        const tx = -(y[b] - y[a]);
        const ty = x[b] - x[a];
        const len = Math.hypot(tx, ty) || 1;
        addCrossing(a, b, tx / len, ty / len, false);
      }
    }
  }

  // Zusammenhängende Teile.
  const component = new Array<number>(x.length).fill(-1);
  const componentSize: number[] = [];
  for (let start = 0; start < x.length; start++) {
    if (component[start] >= 0) continue;
    const id = componentSize.length;
    let size = 0;
    const stack = [start];
    component[start] = id;
    while (stack.length > 0) {
      const i = stack.pop() as number;
      size++;
      for (const j of links[i]) {
        if (component[j] < 0) {
          component[j] = id;
          stack.push(j);
        }
      }
    }
    componentSize.push(size);
  }
  return { x, y, links, component, componentSize, grid, crossings: crossingEdges };
}

/** Nächster Knoten zu einem Punkt (innerhalb von radius), sonst -1. */
export function nearestWalkNode(graph: WalkGraph, px: number, py: number, radius: number): number {
  let found = -1;
  let best = radius;
  graph.grid.near(px, py, radius, (i) => {
    const d = Math.hypot(graph.x[i] - px, graph.y[i] - py);
    if (d < best) {
      best = d;
      found = i;
    }
  });
  return found;
}

/** Kürzester Weg (A*) von a nach b als Liste von Knoten; leer, wenn es keinen gibt. */
export function findWalkPath(graph: WalkGraph, a: number, b: number): number[] {
  if (a === b) return [a];
  if (graph.component[a] !== graph.component[b]) return [];
  const { x, y, links } = graph;
  const g = new Map<number, number>([[a, 0]]);
  const from = new Map<number, number>();
  const heap = new MinHeap();
  heap.push(a, Math.hypot(x[a] - x[b], y[a] - y[b]));
  const closed = new Set<number>();
  while (heap.size > 0) {
    const current = heap.pop();
    if (current === b) break;
    if (closed.has(current)) continue;
    closed.add(current);
    const base = g.get(current) as number;
    for (const next of links[current]) {
      if (closed.has(next)) continue;
      const cost = base + Math.hypot(x[next] - x[current], y[next] - y[current]);
      if (cost < (g.get(next) ?? Number.POSITIVE_INFINITY)) {
        g.set(next, cost);
        from.set(next, current);
        heap.push(next, cost + Math.hypot(x[next] - x[b], y[next] - y[b]));
      }
    }
  }
  if (!from.has(b)) return [];
  const path = [b];
  let at = b;
  while (at !== a) {
    at = from.get(at) as number;
    path.push(at);
  }
  return path.reverse();
}

/**
 * Glättet einen Weg: Zwischenpunkte fallen weg, solange die Abkürzung frei ist und überall Gehweg bleibt (auf Plätzen
 * wird aus dem Zickzack des Rasters eine Gerade). Überwege bleiben, weil die Fahrbahn nicht „standable“ ist.
 */
export function smoothWalkPath(graph: WalkGraph, nodes: readonly number[], env: WalkEnv): number[] {
  const { x, y } = graph;
  const out: number[] = [];
  if (nodes.length === 0) return out;
  let i = 0;
  out.push(x[nodes[0]], y[nodes[0]]);
  while (i < nodes.length - 1) {
    let j = Math.min(nodes.length - 1, i + 10);
    for (; j > i + 1; j--) {
      if (shortcutOk(x[nodes[i]], y[nodes[i]], x[nodes[j]], y[nodes[j]], env)) break;
    }
    out.push(x[nodes[j]], y[nodes[j]]);
    i = j;
  }
  return out;
}

function shortcutOk(ax: number, ay: number, bx: number, by: number, env: WalkEnv): boolean {
  const len = Math.hypot(bx - ax, by - ay);
  if (!env.open(ax, ay, bx, by)) return false;
  const samples = Math.ceil(len / 1.0);
  for (let k = 1; k < samples; k++) {
    const t = k / samples;
    if (!env.standable(ax + (bx - ax) * t, ay + (by - ay) * t)) return false;
  }
  return true;
}

/** Kleiner Binärheap für A* (Knoten mit Priorität). */
class MinHeap {
  private readonly items: number[] = [];
  private readonly keys: number[] = [];
  get size(): number {
    return this.items.length;
  }
  push(item: number, key: number): void {
    const { items, keys } = this;
    items.push(item);
    keys.push(key);
    let i = items.length - 1;
    while (i > 0) {
      const parent = (i - 1) >> 1;
      if (keys[parent] <= keys[i]) break;
      [items[parent], items[i]] = [items[i], items[parent]];
      [keys[parent], keys[i]] = [keys[i], keys[parent]];
      i = parent;
    }
  }
  pop(): number {
    const { items, keys } = this;
    const top = items[0];
    const lastItem = items.pop() as number;
    const lastKey = keys.pop() as number;
    if (items.length > 0) {
      items[0] = lastItem;
      keys[0] = lastKey;
      let i = 0;
      for (;;) {
        const l = i * 2 + 1;
        const r = l + 1;
        let m = i;
        if (l < items.length && keys[l] < keys[m]) m = l;
        if (r < items.length && keys[r] < keys[m]) m = r;
        if (m === i) break;
        [items[m], items[i]] = [items[i], items[m]];
        [keys[m], keys[i]] = [keys[i], keys[m]];
        i = m;
      }
    }
    return top;
  }
}
