// Übergänge für Fußgänger und die Absenkungen der Bordsteine, als reine Rechnung ohne Szene (darum gut zu testen).
//
// Ein Übergang geht von Bordstein zu Bordstein, immer senkrecht zur Fahrbahn: Er wird aus einem Fußweg der Daten nur
// gefunden (er sagt, wo), die Geometrie ergibt sich aus der Richtung der Fahrbahn und einem Strahl quer dazu bis zur
// ersten Kante der Gehwegflächen auf jeder Seite. Dort sitzt die Absenkung (Lücke im Bordstein mit Rampe), davor das
// Blindenleitfeld, auf der Fahrbahn Zebrastreifen oder Furt und die Haltelinien.

import type { Pt } from './clip';
import { type AreaIndex, pointAlong, type SegmentGrid } from './geo';
import type { KiezArea, KiezRoad } from './types';

/** Straßen mit Ampel an der Furt (Fußgänger bekommen dort keinen Zebrastreifen, sondern eine Furt aus zwei Linien). */
export const SIGNALLED: ReadonlySet<string> = new Set(['primary', 'secondary']);

/** Wie weit die Rampe eines abgesenkten Bordsteins in die Fahrbahn reicht, gemessen senkrecht zur Kante. */
export const DROP_REACH = 0.8;
/** Tiefe des Blindenleitfelds hinter der Kante. */
export const TACTILE_DEPTH = 0.6;
/** Breite des Streifens eines Übergangs (Länge der Zebrabalken) mit und ohne Ampel. */
export const ZEBRA_WIDTH = 3.2;
export const FURT_WIDTH = 3.6;
/** Ein Übergang darf höchstens so schräg zur Kante stehen (Betrag des Sinus des Winkels zwischen Strahl und Kante). */
const MIN_SINE = 0.9;

export interface Crossed {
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

/** Schnitt zweier Strecken (Anteile t auf a–b und u auf c–d, je 0 ≤ x < 1), sonst null. */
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

/** Alle Stellen, an denen eine Linie eine Ringkante der Gehwegflächen schneidet, sortiert nach s. */
export function lineCrossings(line: readonly number[], edges: SegmentGrid): Crossed[] {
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

/** Eine Lücke im Bordstein mit Rampe: Streifen [s0, s1] der Kante (in Metern) und Richtung der Rampe in die Fahrbahn. */
export interface Drop {
  edge: number;
  s0: number;
  s1: number;
  /** Richtung der Rampe (Einheitsvektor) vom Gehweg in die Fahrbahn. */
  fx: number;
  fy: number;
  /** Enden der Lücke auf der Kante (bei s0 und bei s1). */
  x0: number;
  y0: number;
  x1: number;
  y1: number;
}

export interface EdgeRef {
  ax: number;
  ay: number;
  bx: number;
  by: number;
  ref: number;
}

/** Erster Treffer eines Strahls (Einheitsrichtung) mit den Kanten, sonst null. */
interface RayHit {
  t: number;
  edge: EdgeRef;
  x: number;
  y: number;
  /** Betrag des Sinus des Winkels zwischen Strahl und Kante (1 = rechtwinklig). */
  sine: number;
}

function rayHit(edges: SegmentGrid, x: number, y: number, dx: number, dy: number, reach: number): RayHit | null {
  const hits: RayHit[] = [];
  const seen = new Set<unknown>();
  edges.near(x + (dx * reach) / 2, y + (dy * reach) / 2, reach / 2 + 0.5, (edge) => {
    if (seen.has(edge)) return;
    seen.add(edge);
    const hit = cut(x, y, x + dx * reach, y + dy * reach, edge.ax, edge.ay, edge.bx, edge.by);
    if (!hit) return;
    const elen = Math.hypot(edge.bx - edge.ax, edge.by - edge.ay) || 1;
    const sine = Math.abs(dx * (edge.by - edge.ay) - dy * (edge.bx - edge.ax)) / elen;
    hits.push({ t: hit.t, edge, x: x + dx * reach * hit.t, y: y + dy * reach * hit.t, sine });
  });
  hits.sort((p, q) => p.t - q.t);
  return hits[0] ?? null;
}

/**
 * Die Absenkungen an einer Stelle der Kante: ein Streifen der Breite `width` quer zur Richtung (fx, fy) der Rampe, die vom
 * Gehweg in die Fahrbahn zeigt. Der Streifen wird in schmalen Scheiben abgetastet; jede Scheibe sucht ihre Kante (so
 * läuft eine Absenkung auch um die Rundung einer Ecke), je Kante entsteht eine Lücke. `coverage` ist der Anteil der
 * Scheiben, die eine passende Kante gefunden haben.
 */
export function dropsAcross(
  edges: SegmentGrid,
  x: number,
  y: number,
  fx: number,
  fy: number,
  width: number,
): { drops: Drop[]; coverage: number } {
  const lx = -fy;
  const ly = fx;
  const steps = Math.max(2, Math.ceil(width / 0.4));
  const byEdge = new Map<number, { edge: EdgeRef; lo: number; hi: number }>();
  let found = 0;
  for (let k = 0; k <= steps; k++) {
    const u = -width / 2 + (width * k) / steps;
    // Start einen Meter hinter der Kante (auf dem Gehweg), der erste Treffer nach vorn ist der Bordstein.
    const px = x + lx * u - fx;
    const py = y + ly * u - fy;
    const hit = rayHit(edges, px, py, fx, fy, 3);
    if (!hit) continue;
    const edge = hit.edge;
    const len = Math.hypot(edge.bx - edge.ax, edge.by - edge.ay);
    if (len < 0.05) continue;
    const tx = (edge.bx - edge.ax) / len;
    const ty = (edge.by - edge.ay) / len;
    // Außen (zur Fahrbahn) liegt rechts von der Laufrichtung der Kante.
    if (fx * ty + fy * -tx < 0.5) continue;
    found++;
    const s = (hit.x - edge.ax) * tx + (hit.y - edge.ay) * ty;
    const entry = byEdge.get(edge.ref);
    if (entry) {
      entry.lo = Math.min(entry.lo, s);
      entry.hi = Math.max(entry.hi, s);
    } else {
      byEdge.set(edge.ref, { edge, lo: s, hi: s });
    }
  }
  const drops: Drop[] = [];
  const half = 0.5 * (width / steps) + 0.05;
  for (const { edge, lo, hi } of byEdge.values()) {
    const len = Math.hypot(edge.bx - edge.ax, edge.by - edge.ay);
    const tx = (edge.bx - edge.ax) / len;
    const ty = (edge.by - edge.ay) / len;
    const s0 = Math.max(0, lo - half);
    const s1 = Math.min(len, hi + half);
    if (s1 - s0 < 0.3) continue;
    drops.push({
      edge: edge.ref,
      s0,
      s1,
      fx,
      fy,
      x0: edge.ax + tx * s0,
      y0: edge.ay + ty * s0,
      x1: edge.ax + tx * s1,
      y1: edge.ay + ty * s1,
    });
  }
  return { drops, coverage: found / (steps + 1) };
}

/** Ein Übergang für Fußgänger: von A (Bordstein) quer über die Fahrbahn nach B (Bordstein). */
export interface Crossing {
  a: { x: number; y: number };
  b: { x: number; y: number };
  road: KiezRoad;
  /** Richtung der Fahrbahn am Übergang (Einheitsvektor, senkrecht zu b - a). */
  tx: number;
  ty: number;
  /** Mit Ampel (Furt aus zwei Linien) oder ohne (Zebrastreifen). */
  signalled: boolean;
  /** Breite des Streifens (Länge der Zebrabalken). */
  width: number;
  /** Die Absenkungen an beiden Enden (bei A und bei B; an einer Rundung mehrere je Ende). */
  drops: Drop[];
}

export interface CrossingInput {
  roads: readonly KiezRoad[];
  /** Kanten der Gehwegflächen (Kennung wie in `Crossed.edge`). */
  edges: SegmentGrid;
  blocks: AreaIndex<KiezArea>;
  /** Befahrbare Straßen (Kennung = Index in roads). */
  driveGrid: SegmentGrid;
}

/** Findet die Übergänge: wo ein Fußweg der Daten eine befahrbare Straße quert, entsteht einer, senkrecht zur Straße. */
export function planCrossings(input: CrossingInput): Crossing[] {
  const found: Crossing[] = [];
  for (const item of input.roads) {
    if (item.class !== 'footway') continue;
    const hits: Crossed[] = [];
    for (const c of lineCrossings(item.line, input.edges)) {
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
      if (input.blocks.find(mid.x, mid.y) >= 0) continue;
      const near = input.driveGrid.nearest(mid.x, mid.y, 14);
      if (!near) continue;
      const kind = input.roads[near.segment.ref];
      if (near.d > kind.width / 2 + 1.5 || kind.class === 'service') continue;
      const slen = Math.hypot(near.segment.bx - near.segment.ax, near.segment.by - near.segment.ay) || 1;
      const tx = (near.segment.bx - near.segment.ax) / slen;
      const ty = (near.segment.by - near.segment.ay) / slen;
      const crossing = fit(input, { x: mid.x, y: mid.y }, kind, tx, ty);
      if (!crossing) continue;
      const cx = (crossing.a.x + crossing.b.x) / 2;
      const cy = (crossing.a.y + crossing.b.y) / 2;
      if (found.some((other) => Math.hypot((other.a.x + other.b.x) / 2 - cx, (other.a.y + other.b.y) / 2 - cy) < 6)) {
        continue;
      }
      found.push(crossing);
    }
  }
  return found;
}

/** Legt einen Übergang quer zur Straße durch einen Punkt: Strahl nach beiden Seiten bis zur ersten Gehwegkante. */
function fit(
  input: CrossingInput,
  at: { x: number; y: number },
  road: KiezRoad,
  tx: number,
  ty: number,
): Crossing | null {
  const nx = -ty;
  const ny = tx;
  const reach = Math.max(10, road.width + 8);
  const ha = rayHit(input.edges, at.x, at.y, -nx, -ny, reach);
  const hb = rayHit(input.edges, at.x, at.y, nx, ny, reach);
  if (!ha || !hb || ha.sine < MIN_SINE || hb.sine < MIN_SINE) return null;
  const length = Math.hypot(hb.x - ha.x, hb.y - ha.y);
  if (length < 3 || length > road.width + 8) return null;
  // Dazwischen nur Fahrbahn.
  for (let k = 1; k < 8; k++) {
    const f = k / 8;
    if (input.blocks.find(ha.x + (hb.x - ha.x) * f, ha.y + (hb.y - ha.y) * f) >= 0) return null;
  }
  const signalled = SIGNALLED.has(road.class);
  const width = signalled ? FURT_WIDTH : ZEBRA_WIDTH;
  // Von A nach B zeigt die Richtung (nx, ny); die Rampe bei A geht mit +f in die Fahrbahn, bei B mit -f.
  const fx = (hb.x - ha.x) / length;
  const fy = (hb.y - ha.y) / length;
  const da = dropsAcross(input.edges, ha.x, ha.y, fx, fy, width);
  const db = dropsAcross(input.edges, hb.x, hb.y, -fx, -fy, width);
  if (da.coverage < 0.9 || db.coverage < 0.9) return null;
  return {
    a: { x: ha.x, y: ha.y },
    b: { x: hb.x, y: hb.y },
    road,
    tx,
    ty,
    signalled,
    width,
    drops: [...da.drops, ...db.drops],
  };
}

export interface Mark {
  kind: 'zebra' | 'furt' | 'stop' | 'tactile';
  /** Ecken gegen den Uhrzeigersinn. */
  poly: Pt[];
}

/** Ein Rechteck von p nach q, width breit (Ecken gegen den Uhrzeigersinn). */
export function strip(px: number, py: number, qx: number, qy: number, width: number): Pt[] {
  const dx = qx - px;
  const dy = qy - py;
  const len = Math.hypot(dx, dy) || 1;
  const nx = (-dy / len) * (width / 2);
  const ny = (dx / len) * (width / 2);
  // Rechts → rechts vorn → links vorn → links.
  return [
    [px - nx, py - ny],
    [qx - nx, qy - ny],
    [qx + nx, qy + ny],
    [px + nx, py + ny],
  ];
}

/**
 * Markierungen eines Übergangs: Zebrabalken oder Furt, Haltelinien je Fahrtrichtung und das Blindenleitfeld hinter
 * beiden Absenkungen. `isBlock` sagt, ob ein Punkt auf einer Gehwegfläche liegt (Haltelinien enden vor dem Bordstein).
 */
export function crossingMarks(c: Crossing, isBlock: (x: number, y: number) => boolean): Mark[] {
  const marks: Mark[] = [];
  const dx = c.b.x - c.a.x;
  const dy = c.b.y - c.a.y;
  const length = Math.hypot(dx, dy);
  const fx = dx / length;
  const fy = dy / length;
  // Richtung der Fahrbahn, genau senkrecht zum Übergang, im Sinn der Straße.
  let rx = -fy;
  let ry = fx;
  if (rx * c.tx + ry * c.ty < 0) {
    rx = -rx;
    ry = -ry;
  }
  const inner0 = DROP_REACH + 0.1;
  const inner1 = length - DROP_REACH - 0.1;
  if (inner1 - inner0 > 2) {
    if (c.signalled) {
      // Furt: zwei Linien, 15 cm breit, gestrichelt (Strich 0,5 m, Lücke 0,25 m) an den Rändern des Streifens.
      for (const side of [-1, 1]) {
        for (let s = inner0; s + 0.5 < inner1; s += 0.75) {
          const x0 = c.a.x + fx * s + rx * side * (c.width / 2);
          const y0 = c.a.y + fy * s + ry * side * (c.width / 2);
          marks.push({ kind: 'furt', poly: strip(x0, y0, x0 + fx * 0.5, y0 + fy * 0.5, 0.15) });
        }
      }
    } else {
      // Zebra: Balken längs der Fahrbahn (so lang wie der Streifen breit ist, 0,5 m breit), alle 1 m quer.
      const count = Math.floor(inner1 - inner0 + 0.5);
      const first = inner0 + (inner1 - inner0 - (count - 0.5)) / 2 + 0.25;
      for (let k = 0; k < count; k++) {
        const s = first + k;
        const x0 = c.a.x + fx * s - (rx * c.width) / 2;
        const y0 = c.a.y + fy * s - (ry * c.width) / 2;
        marks.push({ kind: 'zebra', poly: strip(x0, y0, x0 + rx * c.width, y0 + ry * c.width, 0.5) });
      }
    }
  }
  // Haltelinien: je Fahrtrichtung eine Linie vor dem Übergang quer über die rechte Fahrbahnhälfte (Einbahn: ganz).
  const mx = (c.a.x + c.b.x) / 2;
  const my = (c.a.y + c.b.y) / 2;
  const reach = length / 2 - 0.35;
  const gap = c.width / 2 + 0.8;
  for (const dir of c.road.oneway ? [1] : [1, -1]) {
    // Fahrt in Richtung dir·(rx, ry): Der Verkehr kommt von hinten, rechts ist (ry, -rx)·dir.
    const sx = mx - rx * dir * gap;
    const sy = my - ry * dir * gap;
    const qx = ry * dir;
    const qy = -rx * dir;
    const near = c.road.oneway ? -reach : 0.2;
    // Das Ende zieht sich zurück, bis es nicht mehr auf dem Gehweg liegt (der Bordstein kann dort schräg verlaufen).
    let far = reach;
    while (
      far > near + 0.8 &&
      (isBlock(sx + qx * far, sy + qy * far) || isBlock(sx + qx * (far + 0.3), sy + qy * (far + 0.3)))
    ) {
      far -= 0.2;
    }
    if (far - near > 0.8) {
      marks.push({ kind: 'stop', poly: strip(sx + qx * near, sy + qy * near, sx + qx * far, sy + qy * far, 0.5) });
    }
  }
  // Blindenleitfeld: hinter jeder Kante auf dem Gehweg, so breit wie der Streifen, 60 cm tief. Das Viereck beginnt etwas
  // vor der Kante und wird beim Bauen an die Gehwegfläche zugeschnitten, so endet es an jeder Stelle genau am Bordstein.
  for (const [end, sign] of [
    [c.a, 1],
    [c.b, -1],
  ] as const) {
    const ox = fx * sign;
    const oy = fy * sign;
    const lx = -oy;
    const ly = ox;
    const half = c.width / 2;
    const front = 0.8;
    marks.push({
      kind: 'tactile',
      poly: [
        [end.x + lx * half + ox * front, end.y + ly * half + oy * front],
        [end.x - lx * half + ox * front, end.y - ly * half + oy * front],
        [end.x - lx * half - ox * TACTILE_DEPTH, end.y - ly * half - oy * TACTILE_DEPTH],
        [end.x + lx * half - ox * TACTILE_DEPTH, end.y + ly * half - oy * TACTILE_DEPTH],
      ],
    });
  }
  return marks;
}
