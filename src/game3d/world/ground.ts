// Der Boden des Kiezes: Asphalt als Grundfläche, darauf die Gehweg- und Platzflächen mit Bordstein, Grün mit Einfassung,
// Fußgängerzonen als Pflaster mit Randsteinreihe, Mittelstreifen, Schienen der Stadtbahn mit Rillen, Übergänge für
// Fußgänger (abgesenkter Bordstein mit Rampe, Zebrastreifen oder Furt, Haltelinien). Die Höhen und der Polygon-Versatz
// jeder Schicht stehen in layers.ts: Wo zwei Flächen übereinanderliegen, gewinnt immer die obere (kein Flimmern).

import { Group, Mesh, MeshStandardMaterial } from 'three';
import { AreaIndex, lineLength, pointAlong, SegmentGrid } from './geo';
import { CURB, EDGING, LAYERS } from './layers';
import type { KiezMaterials } from './materials';
import { ChunkedBuilder, MeshBuilder } from './mesh';
import type { KiezArea, KiezData, KiezRoad } from './types';

export { CURB };

const MARKED: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
/** Straßen mit Ampel an der Furt (Fußgänger bekommen dort keinen Zebrastreifen, sondern eine Furt aus zwei Linien). */
const SIGNALLED: ReadonlySet<string> = new Set(['primary', 'secondary']);
const DRIVABLE: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary', 'residential', 'living_street']);
const RAIL_GAUGE = 1.435;

/** Breite der Bordsteine (oben sichtbar) und der Rinne davor. */
const CURB_WIDTH = 0.24;
const GUTTER_WIDTH = 0.375;
/** Breite der Randsteinreihe um Pflasterbänder und der Einfassung von Rasen. */
const SEAM_WIDTH = 0.18;
/** Abgesenkter Bordstein: Breite der Rampe längs der Kante und wie weit sie in die Fahrbahn ragt. */
const DROP_WIDTH = 2.4;
const DROP_REACH = 0.8;
const DROP_END = 0.004;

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

/** Band entlang eines ganzen Rings (Pflasterbänder, Einfassungen). */
export function band(builder: MeshBuilder, ring: readonly number[], w0: number, w1: number, h: number): void {
  const n = ring.length / 2;
  let run = 0;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    bandPiece(builder, ring[i * 2], ring[i * 2 + 1], ring[j * 2], ring[j * 2 + 1], w0, w1, h, run);
    run += Math.hypot(ring[j * 2] - ring[i * 2], ring[j * 2 + 1] - ring[i * 2 + 1]);
  }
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

/** Schnitt zweier Strecken: Anteil t auf a–b und u auf c–d, sonst null. */
function cut(
  ax: number,
  ay: number,
  bx: number,
  by: number,
  cx: number,
  cy: number,
  dx: number,
  dy: number,
): { t: number; u: number } | null {
  const rx = bx - ax;
  const ry = by - ay;
  const sx = dx - cx;
  const sy = dy - cy;
  const den = rx * sy - ry * sx;
  if (Math.abs(den) < 1e-9) return null;
  const t = ((cx - ax) * sy - (cy - ay) * sx) / den;
  const u = ((cx - ax) * ry - (cy - ay) * rx) / den;
  if (t < 0 || t >= 1 || u < 0 || u >= 1) return null;
  return { t, u };
}

interface Crossed {
  /** Meter vom Anfang der Linie. */
  s: number;
  x: number;
  y: number;
  /** Kennung der Ringkante (Ring · 65536 + Kante) und Lage darauf in Metern. */
  edge: number;
  along: number;
  /** Winkel zwischen Linie und Kante (Betrag des Sinus: 1 = rechtwinklig). */
  sine: number;
}

/** Alle Stellen, an denen eine Linie eine Ringkante der Gehwegflächen schneidet, sortiert nach s. */
function crossings(line: readonly number[], edges: SegmentGrid): Crossed[] {
  const out: Crossed[] = [];
  let s = 0;
  for (let i = 2; i < line.length; i += 2) {
    const ax = line[i - 2];
    const ay = line[i - 1];
    const bx = line[i];
    const by = line[i + 1];
    const len = Math.hypot(bx - ax, by - ay);
    if (len < 1e-6) continue;
    const seen = new Set<unknown>();
    edges.near((ax + bx) / 2, (ay + by) / 2, len / 2 + 0.5, (edge) => {
      if (seen.has(edge)) return;
      seen.add(edge);
      const hit = cut(ax, ay, bx, by, edge.ax, edge.ay, edge.bx, edge.by);
      if (!hit) return;
      const elen = Math.hypot(edge.bx - edge.ax, edge.by - edge.ay);
      const sine = Math.abs((bx - ax) * (edge.by - edge.ay) - (by - ay) * (edge.bx - edge.ax)) / (len * elen);
      out.push({
        s: s + hit.t * len,
        x: ax + (bx - ax) * hit.t,
        y: ay + (by - ay) * hit.t,
        edge: edge.ref,
        along: hit.u * elen,
        sine,
      });
    });
    s += len;
  }
  out.sort((a, b) => a.s - b.s);
  return out;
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
  const cuts = crossings(line, edges).map((c) => c.s);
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

/** Ein Übergang für Fußgänger: von A (Gehweg) über die Fahrbahn nach B (Gehweg). */
export interface Crossing {
  a: { x: number; y: number };
  b: { x: number; y: number };
  road: KiezRoad;
  /** Richtung der Fahrbahn am Übergang. */
  tx: number;
  ty: number;
  /** Mit Ampel (Furt aus zwei Linien) oder ohne (Zebrastreifen). */
  signalled: boolean;
}

export interface GroundResult {
  group: Group;
  /** Die Übergänge, für Haltelinien, Ampeln und die Wegsuche der Passanten. */
  crossings: Crossing[];
}

export function buildGround(data: KiezData, materials: KiezMaterials, blocks: AreaIndex<KiezArea>): GroundResult {
  const group = new Group();
  group.name = 'ground';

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

  // ---------------------------------------------------------------------------- Übergänge für Fußgänger
  const found: Crossing[] = [];
  /** Lücken im Bordstein (Absenkungen): Kante → Streifen [von, bis] in Metern. */
  const drops = new Map<number, [number, number][]>();
  const drop = (edge: number, along: number) => {
    const list = drops.get(edge) ?? [];
    list.push([along - DROP_WIDTH / 2, along + DROP_WIDTH / 2]);
    drops.set(edge, list);
  };
  for (const item of data.roads) {
    if (item.class !== 'footway') continue;
    const hits: Crossed[] = [];
    for (const c of crossings(item.line, edges)) {
      const last = hits[hits.length - 1];
      if (last && c.s - last.s < 0.3) continue;
      hits.push(c);
    }
    for (let k = 0; k + 1 < hits.length; k++) {
      const a = hits[k];
      const b = hits[k + 1];
      const length = b.s - a.s;
      if (length < 3 || length > 28) continue;
      const mid = pointAlong(item.line, (a.s + b.s) / 2);
      if (blocks.find(mid.x, mid.y) >= 0) continue;
      if (a.sine < 0.4 || b.sine < 0.4) continue;
      const near = driveGrid.nearest(mid.x, mid.y, 14);
      if (!near) continue;
      const kind = data.roads[near.segment.ref];
      if (near.d > kind.width / 2 + 1.5 || kind.class === 'service') continue;
      const len = Math.hypot(near.segment.bx - near.segment.ax, near.segment.by - near.segment.ay) || 1;
      found.push({
        a,
        b,
        road: kind,
        tx: (near.segment.bx - near.segment.ax) / len,
        ty: (near.segment.by - near.segment.ay) / len,
        signalled: SIGNALLED.has(kind.class),
      });
      drop(a.edge, a.along);
      drop(b.edge, b.along);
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
    const ramp = ramps.at(block.ring[0], block.ring[1]);
    for (const ring of [block.ring, ...(block.holes ?? [])]) {
      const id = ringIds.get(ring) ?? 0;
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
        const tx = (bx - ax) / len;
        const ty = (by - ay) / len;
        // Streifen der Kante ohne Bordstein (Absenkungen), zusammengeführt.
        const gaps = (drops.get(id * 65536 + i) ?? [])
          .map(([g0, g1]) => [Math.max(0, g0), Math.min(len, g1)] as [number, number])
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
          const px = ax + tx * s0;
          const py = ay + ty * s0;
          const qx = ax + tx * s1;
          const qy = ay + ty * s1;
          wallPiece(edge, px, py, qx, qy, 0, CURB, run + s0);
          bandPiece(edge, px, py, qx, qy, 0, CURB_WIDTH, LAYERS.curbTop.h, run + s0);
          bandPiece(gutter, px, py, qx, qy, 0, -GUTTER_WIDTH, LAYERS.gutter.h, run + s0);
        }
        // Rampe in jeder Lücke: von Gehweghöhe an der Kante sanft hinab auf die Fahrbahn, mit zwei Flanken.
        const ox = ty;
        const oy = -tx;
        for (const [g0, g1] of gaps) {
          const p0: Pt = [ax + tx * g0, ay + ty * g0, CURB];
          const p1: Pt = [ax + tx * g1, ay + ty * g1, CURB];
          const q0: Pt = [p0[0] + ox * DROP_REACH, p0[1] + oy * DROP_REACH, DROP_END];
          const q1: Pt = [p1[0] + ox * DROP_REACH, p1[1] + oy * DROP_REACH, DROP_END];
          const slope = CURB / DROP_REACH;
          const nl = Math.hypot(slope, 1);
          quadUp(ramp, [p0, p1, q1, q0], [(ox * slope) / nl, (oy * slope) / nl, 1 / nl]);
          const f0: Pt = [p0[0], p0[1], 0];
          const f1: Pt = [p1[0], p1[1], 0];
          flank(edge, f0, p0, [q0[0], q0[1], 0], -tx, -ty);
          flank(edge, f1, [q1[0], q1[1], 0], p1, tx, ty);
        }
        run += len;
      }
    }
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
      bandPiece(edge, ax, ay, bx, by, 0, SEAM_WIDTH, CURB + EDGING, run);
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

  // ----------------------------------------- Fußgängerzonen, Schienen und Markierungen auf der Fahrbahn
  const cobble = new ChunkedBuilder(140);
  const seams = new ChunkedBuilder(140);
  const markings = new MeshBuilder();
  const grooves = new MeshBuilder();
  data.roads.forEach((item: KiezRoad) => {
    const line = item.line;
    if (item.class === 'pedestrian') {
      // Pflasterband, in der Fahrbahn niedriger als auf dem Gehweg (jeweils auf Höhe der Schicht); ringsum eine
      // Randsteinreihe, damit der Wechsel der Beläge eine Naht hat statt einer harten Kante.
      for (const piece of splitByLevel(line, levelEdges, levelAt)) {
        if (piece.level === 'green') continue;
        const h = piece.level === 'block' ? LAYERS.inlay.h : LAYERS.marking.h;
        cobble.at(piece.points[0], piece.points[1]).ribbon(piece.points, item.width, h);
        band(
          seams.at(piece.points[0], piece.points[1]),
          ribbonOutline(piece.points, item.width + SEAM_WIDTH * 2),
          0,
          SEAM_WIDTH,
          h,
        );
      }
      return;
    }
    if (item.class === 'rail') {
      // Zwei Schienen mit Rillen daneben, Stück für Stück auf der Höhe des Bodens darunter: Fahrbahn oder Gehweg.
      for (const piece of splitByLevel(line, levelEdges, levelAt)) {
        const base = piece.level === 'green' ? LAYERS.green.h : piece.level === 'block' ? CURB : 0;
        for (const side of [-1, 1]) {
          grooves.ribbon(piece.points, 0.19, base + LAYERS.groove.h, (side * RAIL_GAUGE) / 2);
          rails.ribbon(piece.points, 0.07, base + LAYERS.rail.h, (side * RAIL_GAUGE) / 2);
        }
      }
      return;
    }
    if (MARKED.has(item.class) && !item.oneway && item.width >= 6.5) {
      // Mittelstreifen: drei Meter Strich, sechs Meter Lücke.
      const total = lineLength(line);
      for (let s = 4; s + 3 < total - 4; s += 9) {
        const a = pointAlong(line, s);
        const b = pointAlong(line, s + 3);
        markings.ribbon([a.x, a.y, b.x, b.y], 0.12, LAYERS.marking.h);
      }
    }
  });

  // Zebrastreifen (ohne Ampel) oder Furt aus zwei Linien (mit Ampel), davor Haltelinien.
  for (const c of found) {
    const dx = c.b.x - c.a.x;
    const dy = c.b.y - c.a.y;
    const length = Math.hypot(dx, dy);
    const fx = dx / length;
    const fy = dy / length;
    // Richtung der Fahrbahn so wählen, dass sie quer zum Übergang liegt; nx, ny = quer zur Fahrbahn.
    const rx = c.tx;
    const ry = c.ty;
    const cosine = Math.abs(fx * -ry + fy * rx);
    if (cosine < 0.6) continue;
    const h = LAYERS.marking.h;
    const inner0 = DROP_REACH + 0.15;
    const inner1 = length - DROP_REACH - 0.15;
    if (inner1 - inner0 < 2) continue;
    const crossingWidth = c.signalled ? 3.6 : 3.2;
    if (c.signalled) {
      // Furt: zwei Linien, 15 cm breit, 0,5 m gestrichelt (Strich 0,5 m, Lücke 0,25 m) an den Rändern des Übergangs.
      for (const side of [-1, 1]) {
        for (let s = inner0; s + 0.5 < inner1; s += 0.75) {
          const x0 = c.a.x + fx * s + rx * side * (crossingWidth / 2);
          const y0 = c.a.y + fy * s + ry * side * (crossingWidth / 2);
          markings.ribbon([x0, y0, x0 + fx * 0.5, y0 + fy * 0.5], 0.15, h);
        }
      }
    } else {
      // Zebra: Balken längs der Fahrbahn (4 m lang, 0,5 m breit), alle 1 m quer.
      const step = 1 / Math.max(0.6, cosine);
      for (let s = inner0 + 0.25; s + 0.25 < inner1; s += step) {
        const x0 = c.a.x + fx * s - (rx * crossingWidth) / 2;
        const y0 = c.a.y + fy * s - (ry * crossingWidth) / 2;
        markings.ribbon([x0, y0, x0 + rx * crossingWidth, y0 + ry * crossingWidth], 0.5, h);
      }
    }
    // Haltelinien: je Fahrtrichtung eine Linie vor dem Übergang über die rechte Fahrbahnhälfte.
    const mx = (c.a.x + c.b.x) / 2;
    const my = (c.a.y + c.b.y) / 2;
    const half = c.road.width / 2 - 0.4;
    const gap = crossingWidth / 2 + 0.8;
    const directions = c.road.oneway ? [1] : [1, -1];
    for (const dir of directions) {
      // Fahrt in Richtung dir·(rx, ry): der Verkehr kommt von hinten, die rechte Seite ist (ry, -rx)·dir.
      const sx = mx - rx * dir * gap;
      const sy = my - ry * dir * gap;
      const qx = ry * dir;
      const qy = -rx * dir;
      // Die Linie reicht von der Mitte nach rechts bis zum Rand; die Mitte der Fahrbahn liegt bei der Linie.
      const dist = Math.min(half, c.road.oneway ? half : half);
      const near = c.road.oneway ? -half : 0.2;
      markings.ribbon([sx + qx * near, sy + qy * near, sx + qx * dist, sy + qy * dist], 0.5, h);
    }
  }

  addMeshes(group, cobble, materials.cobble);
  addMeshes(group, seams, materials.curb);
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
  return { group, crossings: found };
}
