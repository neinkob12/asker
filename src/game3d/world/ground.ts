// Der Boden des Kiezes: Asphalt als Grundfläche, darauf die Gehweg- und Platzflächen mit Bordstein, Grün mit Einfassung,
// Fußgängerzonen als Pflaster mit Randsteinreihe, Mittelstreifen, Schienen der Stadtbahn mit Rillen, Übergänge für
// Fußgänger (abgesenkter Bordstein mit Rampe, Zebrastreifen oder Furt, Haltelinien). Die Höhen und der Polygon-Versatz
// jeder Schicht stehen in layers.ts: Wo zwei Flächen übereinanderliegen, gewinnt immer die obere (kein Flimmern).

import { Group, Mesh, MeshStandardMaterial } from 'three';
import { keyedRandom } from '../../core';
import { AreaTriangles, insideConvex, miterOffset, type Pt as P2, segmentCut } from './clip';
import {
  type Crossing,
  crossingMarks,
  DROP_REACH,
  type Drop,
  dropsAcross,
  type EdgeRef,
  lineCrossings,
  type Mark,
  planCrossings,
} from './crossings';
import { AreaIndex, lineLength, pointAlong, SegmentGrid, segmentDistance } from './geo';
import { CURB, EDGING, LAYERS } from './layers';
import type { KiezMaterials } from './materials';
import { ChunkedBuilder, MeshBuilder } from './mesh';
import type { Raised } from './raised';
import { RAIL_GAUGE } from './trackbed';
import type { KiezArea, KiezData, KiezRoad } from './types';

export type { Crossing, Drop, Mark };
export { CURB };

const MARKED: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
const DRIVABLE: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary', 'residential', 'living_street']);

/** Schienenkopf (Rillenschiene) und der dunkle Schlitz darum, Meter: ein schmales Stahlband mit je drei Zentimetern Rille. */
const RAIL_HEAD_WIDTH = 0.065;
const RAIL_GROOVE_WIDTH = 0.125;

/** Breite der Bordsteine (oben sichtbar) und der Rinne davor. */
const CURB_WIDTH = 0.24;
const GUTTER_WIDTH = 0.375;
/** Breite der Randsteinreihe um Pflasterbänder und der Einfassung von Rasen. */
const SEAM_WIDTH = 0.18;
const DROP_END = 0.004;
/** Breite der Absenkung an einer Fußgängerzone (höchstens, die Zone kann breiter sein). */
const PEDESTRIAN_DROP_MAX = 6;

type Pt = readonly [number, number, number];

/** Rechteck mit zwei Seiten auf der Kante (Rampen, Beete): immer von oben gegen den Uhrzeigersinn. */
function quadUp(builder: MeshBuilder, [a, b, c, d]: readonly [Pt, Pt, Pt, Pt], normal: Pt = [0, 0, 1]): void {
  const base = builder.vertexCount;
  for (const p of [a, b, c, d]) builder.vertex(p[0], p[1], p[2], normal[0], normal[1], normal[2], p[0], p[1]);
  const cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
  if (cross >= 0) {
    builder.triangle(base, base + 1, base + 2);
    builder.triangle(base, base + 2, base + 3);
  } else {
    builder.triangle(base, base + 2, base + 1);
    builder.triangle(base, base + 3, base + 2);
  }
}

/** Senkrechtes Dreieck (Flanke einer Rampe), die Vorderseite zeigt in Richtung (nx, ny). */
function flank(builder: MeshBuilder, a: Pt, b: Pt, c: Pt, nx: number, ny: number): void {
  const base = builder.vertexCount;
  for (const p of [a, b, c]) builder.vertex(p[0], p[1], p[2], nx, ny, 0, Math.hypot(p[0] - a[0], p[1] - a[1]), p[2]);
  // Kreuzprodukt (x, y, Höhe ist rechtshändig): zeigt es nach (nx, ny), liegen die Ecken gegen den Uhrzeigersinn.
  const ux = b[0] - a[0];
  const uy = b[1] - a[1];
  const uh = b[2] - a[2];
  const vx = c[0] - a[0];
  const vy = c[1] - a[1];
  const vh = c[2] - a[2];
  const facing = (uy * vh - uh * vy) * nx + (uh * vx - ux * vh) * ny;
  if (facing > 0) builder.triangle(base, base + 1, base + 2);
  else builder.triangle(base, base + 2, base + 1);
}

/** Eine Wand (Bordstein) von a nach b, außen gesehen, von h0 bis h1. UV: u längs, v = Höhe. */
function wallPiece(
  builder: MeshBuilder,
  ax: number,
  ay: number,
  bx: number,
  by: number,
  h0: number,
  h1: number,
  run: number,
) {
  const len = Math.hypot(bx - ax, by - ay);
  if (len < 1e-6) return;
  const nx = (by - ay) / len;
  const ny = -(bx - ax) / len;
  const i0 = builder.vertex(ax, ay, h0, nx, ny, 0, run, h0);
  const i1 = builder.vertex(bx, by, h0, nx, ny, 0, run + len, h0);
  const i2 = builder.vertex(bx, by, h1, nx, ny, 0, run + len, h1);
  const i3 = builder.vertex(ax, ay, h1, nx, ny, 0, run, h1);
  builder.triangle(i0, i1, i2);
  builder.triangle(i0, i2, i3);
}

/** Band neben einer Kante: von w0 bis w1 Meter nach innen (negativ = nach außen), auf Höhe h. u längs, v quer. */
function bandPiece(
  builder: MeshBuilder,
  ax: number,
  ay: number,
  bx: number,
  by: number,
  w0: number,
  w1: number,
  h: number,
  run: number,
) {
  const len = Math.hypot(bx - ax, by - ay);
  if (len < 0.02) return;
  const tx = (bx - ax) / len;
  const ty = (by - ay) / len;
  // Links von der Laufrichtung ist innen (Ringe laufen gegen den Uhrzeigersinn).
  const nx = -ty;
  const ny = tx;
  const base = builder.vertexCount;
  const v0 = Math.abs(w0);
  const v1 = Math.abs(w1);
  builder.vertex(ax + nx * w0, ay + ny * w0, h, 0, 0, 1, run, v0);
  builder.vertex(bx + nx * w0, by + ny * w0, h, 0, 0, 1, run + len, v0);
  builder.vertex(bx + nx * w1, by + ny * w1, h, 0, 0, 1, run + len, v1);
  builder.vertex(ax + nx * w1, ay + ny * w1, h, 0, 0, 1, run, v1);
  if (w1 > w0) {
    builder.triangle(base, base + 1, base + 2);
    builder.triangle(base, base + 2, base + 3);
  } else {
    builder.triangle(base, base + 2, base + 1);
    builder.triangle(base, base + 3, base + 2);
  }
}

/** Versatz eines geschlossenen Rings nach innen (negativ: außen) mit Gehrung: ein Punkt je Ringpunkt. */
export function ringOffset(ring: readonly number[], w: number): P2[] {
  const n = ring.length / 2;
  const closed = [ring[n * 2 - 2], ring[n * 2 - 1], ...ring, ring[0], ring[1]];
  return miterOffset(closed, w).slice(1, n + 1);
}

/** Band entlang eines ganzen Rings (Pflasterbänder, Einfassungen), an den Ecken mit Gehrung ohne Lücke. */
export function band(builder: MeshBuilder, ring: readonly number[], w0: number, w1: number, h: number): void {
  const n = ring.length / 2;
  const at = (w: number): P2[] =>
    w === 0 ? Array.from({ length: n }, (_, i): P2 => [ring[i * 2], ring[i * 2 + 1]]) : ringOffset(ring, w);
  const from = at(w0);
  const to = at(w1);
  let run = 0;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const len = Math.hypot(ring[j * 2] - ring[i * 2], ring[j * 2 + 1] - ring[i * 2 + 1]);
    if (len < 0.02) continue;
    const base = builder.vertexCount;
    builder.vertex(from[i][0], from[i][1], h, 0, 0, 1, run, Math.abs(w0));
    builder.vertex(from[j][0], from[j][1], h, 0, 0, 1, run + len, Math.abs(w0));
    builder.vertex(to[j][0], to[j][1], h, 0, 0, 1, run + len, Math.abs(w1));
    builder.vertex(to[i][0], to[i][1], h, 0, 0, 1, run, Math.abs(w1));
    if (w1 > w0) {
      builder.triangle(base, base + 1, base + 2);
      builder.triangle(base, base + 2, base + 3);
    } else {
      builder.triangle(base, base + 2, base + 1);
      builder.triangle(base, base + 3, base + 2);
    }
    run += len;
  }
}

/** Konvexes Vieleck flach auf Höhe h (UV in Metern, Ecken in beliebiger Richtung). */
function emitConvex(builder: MeshBuilder, poly: readonly P2[], h: number): void {
  if (poly.length < 3) return;
  let area = 0;
  for (let i = 0; i < poly.length; i++) {
    const j = (i + 1) % poly.length;
    area += poly[i][0] * poly[j][1] - poly[j][0] * poly[i][1];
  }
  const pts = area >= 0 ? poly : poly.slice().reverse();
  const base = builder.vertexCount;
  for (const p of pts) builder.vertex(p[0], p[1], h, 0, 0, 1, p[0], p[1]);
  for (let k = 1; k + 1 < pts.length; k++) builder.triangle(base, base + k, base + k + 1);
}

/** Band aus Stein entlang einer Linie: u längs, v quer (je Seite eine Hälfte, ohne Überlappung in der Mitte). */
export function stoneBand(builder: MeshBuilder, points: readonly number[], width: number, h: number): void {
  const half = width / 2;
  let run = 0;
  for (let i = 2; i < points.length; i += 2) {
    const ax = points[i - 2];
    const ay = points[i - 1];
    const bx = points[i];
    const by = points[i + 1];
    const len = Math.hypot(bx - ax, by - ay);
    if (len < 0.02) continue;
    const rx = (by - ay) / len;
    const ry = -(bx - ax) / len;
    bandPiece(builder, ax + rx * half, ay + ry * half, bx + rx * half, by + ry * half, 0, half, h, run);
    bandPiece(builder, bx - rx * half, by - ry * half, ax - rx * half, ay - ry * half, 0, half, h, run);
    run += len;
  }
}

/** Umriss eines Bandes um eine Linie (gegen den Uhrzeigersinn), für Pflasterbänder mit Randsteinreihe. */
export function ribbonOutline(line: readonly number[], width: number): number[] {
  const n = line.length / 2;
  const left: number[] = [];
  const right: number[] = [];
  for (let i = 0; i < n; i++) {
    const prev = Math.max(0, i - 1);
    const next = Math.min(n - 1, i + 1);
    let dx = line[next * 2] - line[prev * 2];
    let dy = line[next * 2 + 1] - line[prev * 2 + 1];
    const len = Math.hypot(dx, dy) || 1;
    dx /= len;
    dy /= len;
    left.push(line[i * 2] - (dy * width) / 2, line[i * 2 + 1] + (dx * width) / 2);
    right.push(line[i * 2] + (dy * width) / 2, line[i * 2 + 1] - (dx * width) / 2);
  }
  // Rechte Seite vorwärts, linke Seite zurück: gegen den Uhrzeigersinn.
  const ring: number[] = [];
  for (let i = 0; i < n; i++) ring.push(right[i * 2], right[i * 2 + 1]);
  for (let i = n - 1; i >= 0; i--) ring.push(left[i * 2], left[i * 2 + 1]);
  return ring;
}

function addMeshes(group: Group, builder: ChunkedBuilder, material: Mesh['material'], receive = true): void {
  for (const geometry of builder.build()) {
    const mesh = new Mesh(geometry, material);
    mesh.receiveShadow = receive;
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
}

/** Was unter einem Punkt liegt: Fahrbahn, Gehweg oder Rasen. */
type Level = 'road' | 'block' | 'green';

/** Teilt eine Linie an den Ringkanten (Gehweg und Rasen) in Stücke gleicher Unterlage. */
function splitByLevel(
  line: readonly number[],
  edges: SegmentGrid,
  levelAt: (x: number, y: number) => Level,
): { points: number[]; level: Level }[] {
  const total = lineLength(line);
  const cuts = lineCrossings(line, edges).map((c) => c.s);
  const bounds = [0, ...cuts.filter((s) => s > 0.05 && s < total - 0.05), total];
  const pieces: { points: number[]; level: Level }[] = [];
  for (let k = 0; k + 1 < bounds.length; k++) {
    const s0 = bounds[k];
    const s1 = bounds[k + 1];
    if (s1 - s0 < 0.02) continue;
    const mid = pointAlong(line, (s0 + s1) / 2);
    const level = levelAt(mid.x, mid.y);
    // Alle Knickpunkte zwischen s0 und s1 mitnehmen.
    const points: number[] = [];
    const a = pointAlong(line, s0);
    points.push(a.x, a.y);
    let run = 0;
    for (let i = 2; i < line.length; i += 2) {
      run += Math.hypot(line[i] - line[i - 2], line[i + 1] - line[i - 1]);
      if (run > s0 + 0.02 && run < s1 - 0.02) points.push(line[i], line[i + 1]);
    }
    const b = pointAlong(line, s1);
    points.push(b.x, b.y);
    const last = pieces[pieces.length - 1];
    if (last && last.level === level) last.points.push(...points.slice(2));
    else pieces.push({ points, level });
  }
  return pieces;
}

/** Alles, was der Boden an Plänen mitliefert (für Passanten, Ampeln und die Prüfungen in den Tests). */
export interface GroundResult {
  group: Group;
  /** Die Übergänge, für Haltelinien, Ampeln und die Wegsuche der Passanten. */
  crossings: Crossing[];
  /** Alle Absenkungen der Bordsteine (an Übergängen und an Fußgängerzonen). */
  drops: Drop[];
  /** Alle Markierungen der Übergänge. */
  marks: Mark[];
  /** Erhöhungen, die der Boden baut (Rampen der Absenkungen, Einfassung der Rasenflächen), für das Höhenfeld (raised.ts). */
  raised: Raised[];
}

/** Ein Streifen eines Rings (Bordsteinoberseite, Rinne, Einfassung) auf einem Stück [s0, s1] der Kante i, mit Gehrung. */
function ringStrip(
  builder: MeshBuilder,
  ring: readonly number[],
  off: readonly P2[],
  i: number,
  s0: number,
  s1: number,
  w: number,
  h: number,
  run: number,
): void {
  const n = ring.length / 2;
  const j = (i + 1) % n;
  const ax = ring[i * 2];
  const ay = ring[i * 2 + 1];
  const len = Math.hypot(ring[j * 2] - ax, ring[j * 2 + 1] - ay);
  if (len < 0.05 || s1 - s0 < 0.02) return;
  const tx = (ring[j * 2] - ax) / len;
  const ty = (ring[j * 2 + 1] - ay) / len;
  const nx = -ty;
  const ny = tx;
  const p0: P2 = [ax + tx * s0, ay + ty * s0];
  const p1: P2 = [ax + tx * s1, ay + ty * s1];
  const o0: P2 = s0 <= 1e-6 ? off[i] : [p0[0] + nx * w, p0[1] + ny * w];
  const o1: P2 = s1 >= len - 1e-6 ? off[j] : [p1[0] + nx * w, p1[1] + ny * w];
  const v = Math.abs(w);
  const base = builder.vertexCount;
  builder.vertex(p0[0], p0[1], h, 0, 0, 1, run + s0, 0);
  builder.vertex(p1[0], p1[1], h, 0, 0, 1, run + s1, 0);
  builder.vertex(o1[0], o1[1], h, 0, 0, 1, run + s1, v);
  builder.vertex(o0[0], o0[1], h, 0, 0, 1, run + s0, v);
  if (w > 0) {
    builder.triangle(base, base + 1, base + 2);
    builder.triangle(base, base + 2, base + 3);
  } else {
    builder.triangle(base, base + 2, base + 1);
    builder.triangle(base, base + 3, base + 2);
  }
}

/** Ein Pflasterband (Fußgängerzone): Vierecke je Teilstück der Linie und die Seiten der Randsteinreihe. */
interface PavedBand {
  id: number;
  /** Teilstücke, gegen den Uhrzeigersinn. */
  quads: P2[][];
  left: P2[];
  right: P2[];
  /** Innere Kante der Randsteinreihe links und rechts. */
  innerLeft: P2[];
  innerRight: P2[];
}

const lerp = (a: P2, b: P2, t: number): P2 => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];

function pavedBand(item: KiezRoad, id: number): PavedBand {
  const half = item.width / 2;
  const left = miterOffset(item.line, half);
  const right = miterOffset(item.line, -half);
  const quads: P2[][] = [];
  for (let i = 0; i + 1 < left.length; i++) quads.push([right[i], right[i + 1], left[i + 1], left[i]]);
  return {
    id,
    quads,
    left,
    right,
    innerLeft: miterOffset(item.line, half - SEAM_WIDTH),
    innerRight: miterOffset(item.line, -(half - SEAM_WIDTH)),
  };
}

export function buildGround(data: KiezData, materials: KiezMaterials, blocks: AreaIndex<KiezArea>): GroundResult {
  const group = new Group();
  group.name = 'ground';
  const raised: Raised[] = [];

  // Asphalt: eine große Fläche, etwas über den Ausschnitt hinaus (der Rand verschwindet im Dunst).
  const reach = data.half + 80;
  const asphalt = new MeshBuilder();
  asphalt.flat({ ring: [-reach, -reach, reach, -reach, reach, reach, -reach, reach] }, LAYERS.asphalt.h);
  const road = new Mesh(asphalt.build(), materials.asphalt);
  road.receiveShadow = true;
  road.matrixAutoUpdate = false;
  group.add(road);

  // Alle Kanten der Gehwegflächen in einem Gitter (Kennung: Ring · 65536 + Kante).
  const edges = new SegmentGrid(24);
  const rings: { ring: readonly number[]; id: number }[] = [];
  let ringId = 0;
  for (const block of data.blocks) {
    for (const ring of [block.ring, ...(block.holes ?? [])]) {
      const n = ring.length / 2;
      for (let i = 0; i < n; i++) {
        const j = (i + 1) % n;
        edges.add({
          ax: ring[i * 2],
          ay: ring[i * 2 + 1],
          bx: ring[j * 2],
          by: ring[j * 2 + 1],
          ref: ringId * 65536 + i,
        });
      }
      rings.push({ ring, id: ringId });
      ringId++;
    }
  }
  const edgeRef = (id: number): EdgeRef | null => {
    const ring = rings[Math.floor(id / 65536)]?.ring;
    if (!ring) return null;
    const i = id % 65536;
    const j = (i + 1) % (ring.length / 2);
    return { ax: ring[i * 2], ay: ring[i * 2 + 1], bx: ring[j * 2], by: ring[j * 2 + 1], ref: id };
  };
  // Für Linien (Schienen, Pflasterbänder): Kanten von Gehweg UND Rasen, dazu die Frage nach der Unterlage.
  const levelEdges = new SegmentGrid(24);
  for (const entry of rings) levelEdges.addRing(entry.ring, entry.id);
  const greenIndex = new AreaIndex(data.green, 24);
  data.green.forEach((area, index) => {
    const n = area.ring.length / 2;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      levelEdges.add({
        ax: area.ring[i * 2],
        ay: area.ring[i * 2 + 1],
        bx: area.ring[j * 2],
        by: area.ring[j * 2 + 1],
        ref: -1 - index,
      });
    }
  });
  const levelAt = (x: number, y: number): Level =>
    greenIndex.find(x, y) >= 0 ? 'green' : blocks.find(x, y) >= 0 ? 'block' : 'road';
  const driveGrid = new SegmentGrid(24);
  data.roads.forEach((item, i) => {
    if (DRIVABLE.has(item.class) || item.class === 'service') driveGrid.addLine(item.line, i);
  });
  const isBlock = (x: number, y: number) => blocks.find(x, y) >= 0;
  const triangles = new AreaTriangles(data.blocks, 12);

  // ---------------------------------------------------------------------------- Übergänge für Fußgänger
  const found = planCrossings({ roads: data.roads, edges, blocks, driveGrid });
  /** Lücken im Bordstein (Absenkungen) je Kante. */
  const drops = new Map<number, Drop[]>();
  const allDrops: Drop[] = [];
  const addDrop = (drop: Drop) => {
    const list = drops.get(drop.edge) ?? [];
    list.push(drop);
    drops.set(drop.edge, list);
    allDrops.push(drop);
  };
  for (const crossing of found) for (const drop of crossing.drops) addDrop(drop);
  // Fußgängerzonen münden in die Fahrbahn: dort sinkt der Bordstein über die ganze Breite der Zone.
  for (const item of data.roads) {
    if (item.class !== 'pedestrian') continue;
    const total = lineLength(item.line);
    for (const c of lineCrossings(item.line, edges)) {
      const before = pointAlong(item.line, Math.max(0, c.s - 0.4));
      const after = pointAlong(item.line, Math.min(total, c.s + 0.4));
      const onBlockBefore = levelAt(before.x, before.y) !== 'road';
      const onBlockAfter = levelAt(after.x, after.y) !== 'road';
      if (onBlockBefore === onBlockAfter) continue;
      const len = Math.hypot(after.x - before.x, after.y - before.y) || 1;
      const sign = onBlockBefore ? 1 : -1;
      const result = dropsAcross(
        edges,
        c.x,
        c.y,
        (sign * (after.x - before.x)) / len,
        (sign * (after.y - before.y)) / len,
        Math.min(item.width, PEDESTRIAN_DROP_MAX),
      );
      for (const drop of result.drops) addDrop(drop);
    }
  }

  // ------------------------------------------------------------------ Gehwege und Plätze mit Bordstein
  const pavement = new ChunkedBuilder(140);
  const curbs = new ChunkedBuilder(140);
  const gutters = new ChunkedBuilder(140);
  const ramps = new ChunkedBuilder(140);
  const ringIds = new Map<readonly number[], number>(rings.map((entry) => [entry.ring, entry.id]));
  for (const block of data.blocks) {
    pavement.at(block.ring[0], block.ring[1]).flat(block, LAYERS.pavement.h);
    const edge = curbs.at(block.ring[0], block.ring[1]);
    const gutter = gutters.at(block.ring[0], block.ring[1]);
    for (const ring of [block.ring, ...(block.holes ?? [])]) {
      const id = ringIds.get(ring) ?? 0;
      const n = ring.length / 2;
      const inner = ringOffset(ring, CURB_WIDTH);
      const outer = ringOffset(ring, -GUTTER_WIDTH);
      let run = 0;
      for (let i = 0; i < n; i++) {
        const j = (i + 1) % n;
        const ax = ring[i * 2];
        const ay = ring[i * 2 + 1];
        const bx = ring[j * 2];
        const by = ring[j * 2 + 1];
        const len = Math.hypot(bx - ax, by - ay);
        if (len < 0.05) continue;
        const tx = (bx - ax) / len;
        const ty = (by - ay) / len;
        // Streifen der Kante ohne Bordstein (Absenkungen), zusammengeführt.
        const gaps = (drops.get(id * 65536 + i) ?? [])
          .map((d) => [Math.max(0, d.s0), Math.min(len, d.s1)] as [number, number])
          .filter(([g0, g1]) => g1 - g0 > 0.2)
          .sort((p, q) => p[0] - q[0]);
        const solid: [number, number][] = [];
        let cursor = 0;
        for (const [g0, g1] of gaps) {
          if (g0 > cursor) solid.push([cursor, g0]);
          cursor = Math.max(cursor, g1);
        }
        if (cursor < len) solid.push([cursor, len]);
        for (const [s0, s1] of solid) {
          wallPiece(edge, ax + tx * s0, ay + ty * s0, ax + tx * s1, ay + ty * s1, 0, CURB, run + s0);
          ringStrip(edge, ring, inner, i, s0, s1, CURB_WIDTH, LAYERS.curbTop.h, run);
          ringStrip(gutter, ring, outer, i, s0, s1, -GUTTER_WIDTH, LAYERS.gutter.h, run);
        }
        run += len;
      }
    }
  }
  // Rampen: von Gehweghöhe an der Kante sanft hinab auf die Fahrbahn, mit zwei Flanken. Die Seiten gehen in Richtung des
  // Übergangs (nicht rechtwinklig zur Kante), das Ende liegt parallel zur Kante.
  for (const drop of allDrops) {
    const ref = edgeRef(drop.edge);
    if (!ref) continue;
    const len = Math.hypot(ref.bx - ref.ax, ref.by - ref.ay);
    const tx = (ref.bx - ref.ax) / len;
    const ty = (ref.by - ref.ay) / len;
    const ox = ty;
    const oy = -tx;
    const cosine = drop.fx * ox + drop.fy * oy;
    const run = DROP_REACH / cosine;
    const p0: Pt = [drop.x0, drop.y0, CURB];
    const p1: Pt = [drop.x1, drop.y1, CURB];
    const q0: Pt = [p0[0] + drop.fx * run, p0[1] + drop.fy * run, DROP_END];
    const q1: Pt = [p1[0] + drop.fx * run, p1[1] + drop.fy * run, DROP_END];
    const slope = CURB / DROP_REACH;
    const nl = Math.hypot(slope, 1);
    const ramp = ramps.at(drop.x0, drop.y0);
    quadUp(ramp, [p0, p1, q1, q0], [(ox * slope) / nl, (oy * slope) / nl, 1 / nl]);
    raised.push({
      shape: 'poly',
      kind: 'ramp',
      pts: [p0[0], p0[1], p1[0], p1[1], q1[0], q1[1], q0[0], q0[1]],
      top: CURB,
      heights: [p0[2], p1[2], q1[2], q0[2]],
    });
    // Seitlich nach außen: quer zur Rampe, auf der Seite von p1 in Richtung der Kante.
    let lx = -drop.fy;
    let ly = drop.fx;
    if (lx * tx + ly * ty < 0) {
      lx = -lx;
      ly = -ly;
    }
    const flanks = curbs.at(drop.x0, drop.y0);
    flank(flanks, [p0[0], p0[1], 0], p0, [q0[0], q0[1], 0], -lx, -ly);
    flank(flanks, [p1[0], p1[1], 0], [q1[0], q1[1], 0], p1, lx, ly);
  }
  addMeshes(group, pavement, materials.pavement);
  addMeshes(group, curbs, materials.curb);
  addMeshes(group, gutters, materials.gutter);
  addMeshes(group, ramps, materials.pavement);

  // ------------------------------------------------------------------------------ Grün mit Einfassung
  // Der Rasen liegt zwei Zentimeter über dem Gehweg, ringsum eine Randsteinreihe fünf Zentimeter höher. Grenzt die
  // Kante an die Fahrbahn (nicht an den Gehweg), reicht der Stein bis auf die Straße: ein richtiger Bordstein.
  const green = new ChunkedBuilder(140);
  const edgings = new ChunkedBuilder(140);
  const rails = new MeshBuilder();
  for (const area of data.green) {
    green.at(area.ring[0], area.ring[1]).flat(area, LAYERS.green.h);
    const edge = edgings.at(area.ring[0], area.ring[1]);
    const ring = area.ring;
    const inner = ringOffset(ring, SEAM_WIDTH);
    const n = ring.length / 2;
    let run = 0;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = ring[i * 2];
      const ay = ring[i * 2 + 1];
      const bx = ring[j * 2];
      const by = ring[j * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      if (len < 0.05) continue;
      // Außen liegt rechts von der Laufrichtung.
      const mx = (ax + bx) / 2 + ((by - ay) / len) * 0.5;
      const my = (ay + by) / 2 - ((bx - ax) / len) * 0.5;
      const base = blocks.find(mx, my) >= 0 ? CURB : 0;
      wallPiece(edge, ax, ay, bx, by, base, CURB + EDGING, run);
      ringStrip(edge, ring, inner, i, 0, len, SEAM_WIDTH, CURB + EDGING, run);
      // Die Einfassung ist ein Streifen auf Höhe `CURB + EDGING`; wo sie an die Fahrbahn grenzt, ist sie eine Stufe.
      raised.push({
        shape: 'poly',
        kind: 'edging',
        pts: [ax, ay, bx, by, inner[j][0], inner[j][1], inner[i][0], inner[i][1]],
        top: CURB + EDGING,
        walls: [0],
      });
      run += len;
    }
  }
  addMeshes(group, green, materials.grass);
  addMeshes(group, edgings, materials.curb);

  // Wasser (falls im Ausschnitt): dunkle, glatte Fläche.
  if (data.water.length > 0) {
    const water = new MeshBuilder();
    for (const area of data.water) water.flat(area, 0.03);
    const mesh = new Mesh(
      water.build(),
      new MeshStandardMaterial({ color: 0x1c2a36, roughness: 0.12, metalness: 0.2 }),
    );
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }

  // -------------------------------------------------------------- Fußgängerzonen: Pflaster mit Randsteinreihe
  // Das Pflaster wird an den Gehwegflächen zugeschnitten (es endet genau am Bordstein, nie auf der Fahrbahn); die
  // Randsteinreihe läuft an beiden Seiten innen am Rand und über die freien Enden, nicht über Kreuzungen von Bändern.
  const cobble = new ChunkedBuilder(140);
  const seams = new ChunkedBuilder(140);
  const bands = data.roads.filter((item) => item.class === 'pedestrian').map((item, id) => pavedBand(item, id));
  const insideOther = (x: number, y: number, self: number) =>
    bands.some((other) => other.id !== self && other.quads.some((q) => insideConvex(x, y, q)));
  for (const paved of bands) {
    for (const quad of paved.quads) {
      for (const piece of triangles.clip(quad)) emitConvex(cobble.at(piece[0][0], piece[0][1]), piece, LAYERS.inlay.h);
    }
    // Seiten: das Stück der Randsteinreihe, ohne die Teile, die in einem anderen Band liegen.
    for (const [outerSide, innerSide] of [
      [paved.left, paved.innerLeft],
      [paved.right, paved.innerRight],
    ] as const) {
      for (let i = 0; i + 1 < outerSide.length; i++) {
        const a = outerSide[i];
        const b = outerSide[i + 1];
        const ts = [0, 1];
        for (const other of bands) {
          if (other.id === paved.id) continue;
          for (const q of other.quads) {
            for (let k = 0; k < 4; k++) {
              const hit = segmentCut(a, b, q[k], q[(k + 1) % 4]);
              if (hit) ts.push(hit.t);
            }
          }
        }
        ts.sort((p, q) => p - q);
        for (let k = 0; k + 1 < ts.length; k++) {
          if (ts[k + 1] - ts[k] < 1e-3) continue;
          const mid = lerp(a, b, (ts[k] + ts[k + 1]) / 2);
          if (insideOther(mid[0], mid[1], paved.id)) continue;
          const poly = [
            lerp(a, b, ts[k]),
            lerp(a, b, ts[k + 1]),
            lerp(innerSide[i], innerSide[i + 1], ts[k + 1]),
            lerp(innerSide[i], innerSide[i + 1], ts[k]),
          ];
          for (const piece of triangles.clip(poly)) {
            emitConvex(seams.at(piece[0][0], piece[0][1]), piece, LAYERS.inlayLine.h);
          }
        }
      }
    }
    // Enden: Randsteine quer über das Band, wenn das Ende frei im Gehweg liegt.
    const last = paved.left.length - 1;
    for (const k of [0, last]) {
      const here = paved.left[k];
      const there = paved.right[k];
      const next = paved.left[k === 0 ? 1 : last - 1];
      const dx = next[0] - here[0];
      const dy = next[1] - here[1];
      const length = Math.hypot(dx, dy) || 1;
      const ix = (dx / length) * SEAM_WIDTH;
      const iy = (dy / length) * SEAM_WIDTH;
      const cap: P2[] = [here, there, [there[0] + ix, there[1] + iy], [here[0] + ix, here[1] + iy]];
      const cx = (here[0] + there[0]) / 2 + ix / 2;
      const cy = (here[1] + there[1]) / 2 + iy / 2;
      if (insideOther(cx, cy, paved.id)) continue;
      for (const piece of triangles.clip(cap)) {
        emitConvex(seams.at(piece[0][0], piece[0][1]), piece, LAYERS.inlayLine.h);
      }
    }
  }

  // ----------------------------------------------------------- Schienen und Markierungen auf der Fahrbahn
  const markings = new MeshBuilder();
  const tactile = new ChunkedBuilder(140);
  const grooves = new MeshBuilder();
  const marks: Mark[] = [];
  for (const crossing of found) marks.push(...crossingMarks(crossing, isBlock));
  for (const mark of marks) {
    if (mark.kind === 'tactile') {
      for (const piece of triangles.clip(mark.poly)) {
        emitConvex(tactile.at(piece[0][0], piece[0][1]), piece, LAYERS.inlay.h);
      }
    } else {
      emitConvex(markings, mark.poly, LAYERS.marking.h);
    }
  }
  // Belag im Gleiskörper: Pflaster, wo der Streifen vorher durch Gehweg oder Rasen lief (trackbed.ts); in der Fahrbahn
  // bleibt es Asphalt. Das Pflaster liegt knapp über der Fahrbahn und lässt die Rinne am Bordstein frei.
  const bedFloor = new ChunkedBuilder(140);
  for (const bed of data.trackBeds ?? []) {
    for (const piece of bed.floor) {
      const poly: P2[] = [];
      for (let i = 0; i < piece.length; i += 2) poly.push([piece[i], piece[i + 1]]);
      emitConvex(bedFloor.at(poly[0][0], poly[0][1]), poly, LAYERS.trackFloor.h);
    }
  }
  addMeshes(group, bedFloor, materials.trackFloor);
  const nearCrossing = found.map((c) => ({
    x: (c.a.x + c.b.x) / 2,
    y: (c.a.y + c.b.y) / 2,
    r: Math.hypot(c.b.x - c.a.x, c.b.y - c.a.y) / 2 + 5,
  }));
  /** Liegt ein Punkt auf einer anderen befahrbaren Straße (Einmündung, Kreuzung)? Dort gibt es keinen Mittelstrich. */
  const onOtherRoad = (x: number, y: number, own: number) => {
    let hit = false;
    driveGrid.near(x, y, 12, (segment) => {
      if (hit || segment.ref === own) return;
      const other = data.roads[segment.ref];
      const d = segmentDistance(x, y, segment.ax, segment.ay, segment.bx, segment.by).d;
      if (d < other.width / 2) hit = true;
    });
    return hit;
  };
  data.roads.forEach((item: KiezRoad, index) => {
    const line = item.line;
    if (item.class === 'rail') {
      // Zwei Schienen mit Rillen daneben, Stück für Stück auf der Höhe des Bodens darunter: Fahrbahn oder Gehweg.
      for (const piece of splitByLevel(line, levelEdges, levelAt)) {
        const base = piece.level === 'green' ? LAYERS.green.h : piece.level === 'block' ? CURB : 0;
        for (const side of [-1, 1]) {
          grooves.ribbon(piece.points, RAIL_GROOVE_WIDTH, base + LAYERS.groove.h, (side * RAIL_GAUGE) / 2);
          rails.ribbon(piece.points, RAIL_HEAD_WIDTH, base + LAYERS.rail.h, (side * RAIL_GAUGE) / 2);
        }
      }
      return;
    }
    if (MARKED.has(item.class) && !item.oneway && item.width >= 6.5) {
      // Mittelstreifen: drei Meter Strich, sechs Meter Lücke; nicht an Übergängen und Einmündungen.
      const total = lineLength(line);
      for (let s = 4; s + 3 < total - 4; s += 9) {
        const a = pointAlong(line, s);
        const m = pointAlong(line, s + 1.5);
        const b = pointAlong(line, s + 3);
        if (nearCrossing.some((c) => [a, m, b].some((p) => Math.hypot(p.x - c.x, p.y - c.y) < c.r))) continue;
        if ([a, m, b].some((p) => onOtherRoad(p.x, p.y, index))) continue;
        markings.ribbon([a.x, a.y, b.x, b.y], 0.12, LAYERS.marking.h);
      }
    }
  });

  // Gullys in der Rinne am Bordstein (alle 30 m, nicht an Absenkungen) und Kanaldeckel in den Fahrspuren.
  const grates = new MeshBuilder();
  const rng = keyedRandom(`ground:${data.id}`);
  for (const entry of rings) {
    const ring = entry.ring;
    const n = ring.length / 2;
    let run = 0;
    let next = 6 + rng() * 20;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = ring[i * 2];
      const ay = ring[i * 2 + 1];
      const len = Math.hypot(ring[j * 2] - ax, ring[j * 2 + 1] - ay);
      if (len < 0.05) continue;
      const tx = (ring[j * 2] - ax) / len;
      const ty = (ring[j * 2 + 1] - ay) / len;
      const ox = ty;
      const oy = -tx;
      const mine = drops.get(entry.id * 65536 + i) ?? [];
      while (next < run + len) {
        const s = next - run;
        next += 30;
        if (s < 1.5 || s > len - 1.5 || mine.some((d) => s > d.s0 - 1.6 && s < d.s1 + 1.6)) continue;
        const x = ax + tx * s + ox * (GUTTER_WIDTH / 2);
        const y = ay + ty * s + oy * (GUTTER_WIDTH / 2);
        // Nur an Kanten, die an eine befahrbare Straße grenzen.
        const near = driveGrid.nearest(x + ox * 1.5, y + oy * 1.5, 6);
        if (!near || near.d > data.roads[near.segment.ref].width / 2 + 2.5) continue;
        if (nearCrossing.some((c) => Math.hypot(x - c.x, y - c.y) < c.r - 2)) continue;
        const hl = 0.28;
        const hw = 0.15;
        grates.ribbon([x - tx * hl, y - ty * hl, x + tx * hl, y + ty * hl], hw * 2, LAYERS.groove.h);
      }
      run += len;
    }
  }
  data.roads.forEach((item, index) => {
    if (!MARKED.has(item.class) && item.class !== 'residential') return;
    const total = lineLength(item.line);
    const own = keyedRandom(`manhole:${data.id}:${index}`);
    for (let s = 8 + own() * 30; s < total - 6; s += 38 + own() * 30) {
      const p = pointAlong(item.line, s);
      const lateral = (own() - 0.5) * (item.width - 3);
      const x = p.x - p.dy * lateral;
      const y = p.y + p.dx * lateral;
      if (isBlock(x, y) || onOtherRoad(x, y, index)) continue;
      if (nearCrossing.some((c) => Math.hypot(x - c.x, y - c.y) < c.r + 1)) continue;
      const ring: number[] = [];
      for (let k = 0; k < 14; k++)
        ring.push(x + Math.cos((k / 14) * Math.PI * 2) * 0.33, y + Math.sin((k / 14) * Math.PI * 2) * 0.33);
      emitConvex(
        grates,
        Array.from({ length: 14 }, (_, k): P2 => [ring[k * 2], ring[k * 2 + 1]]),
        LAYERS.groove.h,
      );
      band(rails, ring, 0, 0.035, LAYERS.rail.h);
    }
  });
  if (!grates.empty) {
    const mesh = new Mesh(grates.build(), materials.groove);
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }

  addMeshes(group, cobble, materials.cobble);
  addMeshes(group, seams, materials.stone);
  addMeshes(group, tactile, materials.tactile);
  if (!markings.empty) {
    const mesh = new Mesh(markings.build(), materials.marking);
    mesh.matrixAutoUpdate = false;
    mesh.receiveShadow = true;
    group.add(mesh);
  }
  if (!grooves.empty) {
    const mesh = new Mesh(grooves.build(), materials.groove);
    mesh.matrixAutoUpdate = false;
    mesh.receiveShadow = true;
    group.add(mesh);
  }
  if (!rails.empty) {
    const mesh = new Mesh(rails.build(), materials.rail);
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
  return { group, crossings: found, drops: allDrops, marks, raised };
}
