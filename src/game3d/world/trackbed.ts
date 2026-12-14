// Der Gleiskörper: Rückmeldung des Spielers („Die Schienen liegen falsch im Boden“): Die Gleislinien laufen durch die Insel
// des Platzes, über Bordstein, Gehweg und Rasen. Die Schienen waren flache Bänder in der Höhe der Unterlage und stiegen am
// Bordstein als Stufe auf. Die Regel jetzt: Entlang jeder Gleislinie liegt ein Streifen (`BED_HALF` je Seite) auf Höhe der
// Fahrbahn (0). Wo die Linie durch Gehweg oder Rasen läuft, wird der Streifen aus diesen Flächen herausgeschnitten (der
// Rasen mit einem schmalen Gehwegrand mehr). Die Schnittkante ist ein ganz gewöhnlicher Bordstein, denn die Flächen bleiben
// einfache Ringe: Bordstein, Einfassung, Höhenfeld, Wegsuche, Möbel, Rasenfeld und Halme lesen alle dieselben Daten und
// kennen den Streifen dadurch von selbst (eine Wahrheit). Das Zuschneiden ist reine Geometrie (keine Zufälle, kein Browser).

import { AreaTriangles, miterOffset, type Pt, polyArea, segmentCut } from './clip';
import { type Area, pointInArea, pointInRing, ringArea, ringBounds } from './geo';
import type { KiezArea, KiezData } from './types';

/**
 * Halbe Breite des Gleiskörpers: Lichtraum der Bahn (Fahrzeug 2,4 m, Lichtraum 2,9 m bis 3,0 m). Das ist zugleich die Kante der
 * Bahnsteige (`PLATFORM_FROM` in life/tramView.ts: 1,45 m von der Achse): Der Bordstein des Gleiskörpers ist die Bahnsteigkante.
 * Doppelgleise (Abstand 2,9 bis 3,5 m) werden zu einem Streifen zusammengefasst (`gapPolygons`).
 */
export const BED_HALF = 1.45;
/** Der Rasen weicht mehr: ein Gehwegrand zwischen Bordstein des Gleiskörpers und Einfassung der Wiese (kein doppelter Stein). */
export const GREEN_MARGIN = 0.6;
/** Spurweite der Normalspur (Meter) und Abstand der beiden Schienen von der Gleisachse. */
export const RAIL_GAUGE = 1.435;
/**
 * Liegt hinter dem Streifen nur ein schmaler Rest der Fläche (die Kante der Fläche verläuft fast parallel zum Gleis), wird er
 * mit abgeschnitten, sonst bliebe eine lange dünne Spitze mit Bordstein. So weit (Meter) reicht der Griff über den Streifen
 * hinaus, und so viel mehr (Meter) wird abgeschnitten, damit die Kante ganz im Schnitt liegt.
 */
const SNAP_REACH = 1;
const SNAP_PAD = 0.4;
/** Abstand der Stützpunkte des Streifens in Längsrichtung (Meter). */
const STATION = 2;

/** Bäume halten diesen Abstand zur Gleisachse (Baumscheibe mit Rost bis 1,3 m vom Stamm); nähere rücken seitlich weg. */
const TREE_MIN = BED_HALF + 1.35;

/** Zwei Gleise gehören zusammen, wenn ihr Abstand höchstens so groß ist (Meter), über mindestens `GAP_MIN_RUN` Meter. */
const GAP_MAX = 4.2;
const GAP_MIN_RUN = 8;
/** Beim Zuschneiden übrig bleibende Splitter entfallen: unter dieser Fläche (m²) oder mit weniger als dieser mittleren Breite (m). */
const SLIVER_AREA = 0.6;
const SLIVER_WIDTH = 1;
/** Das Pflaster im Gleiskörper hält Abstand zum Rand (die Rinne am Bordstein ist 0,375 m breit). */
const FLOOR_INSET = 0.42;

/** Umriss des Streifens um eine Linie, gegen den Uhrzeigersinn (rechte Seite vor, linke zurück). */
export function bedOutline(line: readonly number[], half: number = BED_HALF): Pt[] {
  const left = miterOffset(line, half);
  const right = miterOffset(line, -half);
  return [...right, ...left.slice().reverse()];
}

/**
 * Umriss des Streifens mit Stützpunkten alle `STATION` Meter. Wo hinter der Kante des Streifens nur ein schmaler Rest einer
 * Fläche bleiben würde (Kante der Fläche innerhalb von `SNAP_REACH`), rückt die Kante über diese Fläche hinaus.
 */
export function bedOutlineSnapped(line: readonly number[], half: number, areas: readonly Area[]): Pt[] {
  const edges: { a: Pt; b: Pt }[] = [];
  const box = ringBounds(line);
  const reach = half + SNAP_REACH + 1;
  for (const area of areas) {
    for (const ring of [area.ring, ...(area.holes ?? [])]) {
      const b = ringBounds(ring);
      if (b.x1 < box.x0 - reach || b.x0 > box.x1 + reach || b.y1 < box.y0 - reach || b.y0 > box.y1 + reach) continue;
      const n = ring.length / 2;
      for (let i = 0; i < n; i++) {
        const j = (i + 1) % n;
        edges.push({ a: [ring[i * 2], ring[i * 2 + 1]], b: [ring[j * 2], ring[j * 2 + 1]] });
      }
    }
  }
  const widthAt = (x: number, y: number, nx: number, ny: number): number => {
    const from: Pt = [x + nx * half, y + ny * half];
    const to: Pt = [x + nx * (half + SNAP_REACH), y + ny * (half + SNAP_REACH)];
    let best = Number.POSITIVE_INFINITY;
    for (const e of edges) {
      if (
        Math.max(from[0], to[0]) < Math.min(e.a[0], e.b[0]) ||
        Math.min(from[0], to[0]) > Math.max(e.a[0], e.b[0]) ||
        Math.max(from[1], to[1]) < Math.min(e.a[1], e.b[1]) ||
        Math.min(from[1], to[1]) > Math.max(e.a[1], e.b[1])
      )
        continue;
      const hit = segmentCut(from, to, e.a, e.b);
      if (hit) best = Math.min(best, hit.t * SNAP_REACH);
    }
    if (!Number.isFinite(best) || best < 0.02) return half;
    // Liegt vor der Kante der Fläche noch Fläche (Rest), schneiden wir sie ganz ab; sonst beginnt dort erst eine Fläche.
    const mx = x + nx * (half + best / 2);
    const my = y + ny * (half + best / 2);
    return areas.some((area) => pointInArea(mx, my, area)) ? half + best + SNAP_PAD : half;
  };
  // Stützpunkte: alle Knickpunkte der Linie (mit Gehrung wie `miterOffset`) und dazwischen Punkte im Abstand von `STATION`
  // (Versatz senkrecht zur Strecke). So liegt die Kante nie innerhalb des Versatzes `half` (kein Knick in der Kante).
  const stations: { x: number; y: number; nx: number; ny: number; scale: number }[] = [];
  const n = line.length / 2;
  const unit = (i: number): [number, number] | null => {
    const dx = line[i * 2 + 2] - line[i * 2];
    const dy = line[i * 2 + 3] - line[i * 2 + 1];
    const len = Math.hypot(dx, dy);
    return len < 1e-6 ? null : [dx / len, dy / len];
  };
  let before: [number, number] | null = null;
  for (let i = 0; i + 1 < n; i++) {
    const d = unit(i);
    if (!d) continue;
    const len = Math.hypot(line[i * 2 + 2] - line[i * 2], line[i * 2 + 3] - line[i * 2 + 1]);
    const normal: [number, number] = [-d[1], d[0]];
    if (before) {
      const prev: [number, number] = [-before[1], before[0]];
      let mx = prev[0] + normal[0];
      let my = prev[1] + normal[1];
      const ml = Math.hypot(mx, my) || 1;
      mx /= ml;
      my /= ml;
      stations.push({
        x: line[i * 2],
        y: line[i * 2 + 1],
        nx: mx,
        ny: my,
        scale: 1 / Math.max(0.5, mx * normal[0] + my * normal[1]),
      });
    } else {
      stations.push({ x: line[i * 2], y: line[i * 2 + 1], nx: normal[0], ny: normal[1], scale: 1 });
    }
    const m = Math.max(1, Math.ceil(len / STATION));
    for (let j = 1; j < m; j++) {
      const t = (j * len) / m;
      stations.push({
        x: line[i * 2] + d[0] * t,
        y: line[i * 2 + 1] + d[1] * t,
        nx: normal[0],
        ny: normal[1],
        scale: 1,
      });
    }
    before = d;
    if (i + 2 >= n || !unit(i + 1)) {
      stations.push({ x: line[i * 2 + 2], y: line[i * 2 + 3], nx: normal[0], ny: normal[1], scale: 1 });
    }
  }
  const left: Pt[] = [];
  const right: Pt[] = [];
  for (const st of stations) {
    const wl = widthAt(st.x, st.y, st.nx, st.ny) * st.scale;
    const wr = widthAt(st.x, st.y, -st.nx, -st.ny) * st.scale;
    left.push([st.x + st.nx * wl, st.y + st.ny * wl]);
    right.push([st.x - st.nx * wr, st.y - st.ny * wr]);
  }
  return [...right, ...left.reverse()];
}

/** Alle Gleislinien der Daten. */
export function railLines(data: Pick<KiezData, 'roads'>): (readonly number[])[] {
  return data.roads.filter((road) => road.class === 'rail').map((road) => road.line);
}

type Edge = { a: Pt; b: Pt };

const flat = (ring: readonly Pt[]): number[] => ring.flatMap((p) => [p[0], p[1]]);
const pairs = (ring: readonly number[]): Pt[] => {
  const out: Pt[] = [];
  for (let i = 0; i < ring.length; i += 2) out.push([ring[i], ring[i + 1]]);
  return out;
};

function bounds(poly: readonly Pt[]): { x0: number; y0: number; x1: number; y1: number } {
  return ringBounds(flat(poly));
}

/** Schnittpunkt zweier Strecken (Anteile t auf a–b und u auf c–d), ohne die Enden von c–d doppelt zu zählen. */
function cut(a: Pt, b: Pt, c: Pt, d: Pt): { t: number; u: number } | null {
  const rx = b[0] - a[0];
  const ry = b[1] - a[1];
  const sx = d[0] - c[0];
  const sy = d[1] - c[1];
  const den = rx * sy - ry * sx;
  if (Math.abs(den) < 1e-12) return null;
  const t = ((c[0] - a[0]) * sy - (c[1] - a[1]) * sx) / den;
  const u = ((c[0] - a[0]) * ry - (c[1] - a[1]) * rx) / den;
  if (t < 0 || t >= 1 || u < 0 || u >= 1) return null;
  return { t, u };
}

const keyOf = (p: Pt): string => `${p[0].toFixed(5)},${p[1].toFixed(5)}`;

/** Gerade-ungerade-Regel über alle Ringe (Außenring und Löcher). */
function insideRings(rings: readonly (readonly number[])[], x: number, y: number): boolean {
  let inside = false;
  for (const ring of rings) if (pointInRing(x, y, ring)) inside = !inside;
  return inside;
}

/**
 * Zieht ein einfaches Vieleck `q` (gegen den Uhrzeigersinn) von einer Fläche ab (Außenringe gegen, Löcher mit dem
 * Uhrzeigersinn). Gibt die übrigen Ringe zurück, `null`, wenn sich die Ränder nicht sauber verketten lassen (dann bleibt die
 * Fläche, wie sie ist). Ohne Berührung kommt die Fläche unverändert zurück.
 */
export function subtractPolygon(rings: readonly (readonly number[])[], q: readonly Pt[]): number[][] | null {
  const qb = bounds(q);
  const touches = rings.some((ring) => {
    const b = ringBounds(ring);
    return !(b.x1 < qb.x0 || b.x0 > qb.x1 || b.y1 < qb.y0 || b.y0 > qb.y1);
  });
  if (!touches) return rings.map((r) => r.slice());
  const rEdges: Edge[] = [];
  for (const ring of rings) {
    const pts = pairs(ring);
    for (let i = 0; i < pts.length; i++) rEdges.push({ a: pts[i], b: pts[(i + 1) % pts.length] });
  }
  const qEdges: Edge[] = q.map((p, i) => ({ a: p, b: q[(i + 1) % q.length] }));
  const qRing = flat(q);

  // Beide Seiten an denselben Punkten zerlegen: erst R gegen Q, dann Q gegen R mit den gleichen Schnittpunkten.
  const rHits = new Map<number, { t: number; p: Pt }[]>();
  const qHits = new Map<number, { t: number; p: Pt }[]>();
  for (let i = 0; i < rEdges.length; i++) {
    const e = rEdges[i];
    for (let j = 0; j < qEdges.length; j++) {
      const f = qEdges[j];
      const x = cut(e.a, e.b, f.a, f.b);
      if (!x) continue;
      const p: Pt = [e.a[0] + (e.b[0] - e.a[0]) * x.t, e.a[1] + (e.b[1] - e.a[1]) * x.t];
      (rHits.get(i) ?? rHits.set(i, []).get(i))?.push({ t: x.t, p });
      (qHits.get(j) ?? qHits.set(j, []).get(j))?.push({ t: x.u, p });
    }
  }
  const subEdges = (edges: Edge[], map: Map<number, { t: number; p: Pt }[]>): Edge[] => {
    const out: Edge[] = [];
    edges.forEach((e, i) => {
      const list = (map.get(i) ?? []).sort((m, n) => m.t - n.t);
      let from = e.a;
      for (const h of list) {
        if (Math.hypot(h.p[0] - from[0], h.p[1] - from[1]) < 1e-7) continue;
        out.push({ a: from, b: h.p });
        from = h.p;
      }
      if (Math.hypot(e.b[0] - from[0], e.b[1] - from[1]) >= 1e-7) out.push({ a: from, b: e.b });
    });
    return out;
  };
  const rSub = subEdges(rEdges, rHits);
  const qSub = subEdges(qEdges, qHits);
  const kept: Edge[] = [];
  for (const e of rSub) {
    const mx = (e.a[0] + e.b[0]) / 2;
    const my = (e.a[1] + e.b[1]) / 2;
    if (!pointInRing(mx, my, qRing)) kept.push(e);
  }
  for (const e of qSub) {
    const mx = (e.a[0] + e.b[0]) / 2;
    const my = (e.a[1] + e.b[1]) / 2;
    if (insideRings(rings, mx, my)) kept.push({ a: e.b, b: e.a });
  }
  // Verketten.
  const starts = new Map<string, number[]>();
  kept.forEach((e, i) => {
    const k = keyOf(e.a);
    const list = starts.get(k);
    if (list) list.push(i);
    else starts.set(k, [i]);
  });
  const used = new Array<boolean>(kept.length).fill(false);
  const out: number[][] = [];
  for (let s = 0; s < kept.length; s++) {
    if (used[s]) continue;
    const ring: Pt[] = [];
    let cur = s;
    let guard = 0;
    for (;;) {
      used[cur] = true;
      ring.push(kept[cur].a);
      const end = kept[cur].b;
      if (keyOf(end) === keyOf(kept[s].a)) break;
      const options = (starts.get(keyOf(end)) ?? []).filter((i) => !used[i]);
      if (options.length === 0 || ++guard > kept.length + 2) return null;
      if (options.length === 1) cur = options[0];
      else {
        // Mehrere Wege: der am weitesten rechts abbiegende hält die Flächen getrennt.
        const din = Math.atan2(end[1] - kept[cur].a[1], end[0] - kept[cur].a[0]);
        let best = options[0];
        let bestTurn = Number.POSITIVE_INFINITY;
        for (const i of options) {
          const dout = Math.atan2(kept[i].b[1] - kept[i].a[1], kept[i].b[0] - kept[i].a[0]);
          let turn = dout - din;
          while (turn > Math.PI) turn -= Math.PI * 2;
          while (turn <= -Math.PI) turn += Math.PI * 2;
          if (turn < bestTurn) {
            bestTurn = turn;
            best = i;
          }
        }
        cur = best;
      }
    }
    if (ring.length >= 3) out.push(flat(ring));
  }
  return out;
}

function ringLength(ring: readonly number[]): number {
  let sum = 0;
  const n = ring.length / 2;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    sum += Math.hypot(ring[j * 2] - ring[i * 2], ring[j * 2 + 1] - ring[i * 2 + 1]);
  }
  return sum;
}

/** Fügt Ringe wieder zu Flächen zusammen: Löcher (Uhrzeigersinn) gehören zum kleinsten Außenring, der sie enthält. */
function assemble(rings: readonly (readonly number[])[]): KiezArea[] {
  const outers: { ring: readonly number[]; area: number; holes: (readonly number[])[] }[] = [];
  const holeList: (readonly number[])[] = [];
  for (const ring of rings) {
    const area = ringArea(ring);
    if (area > 0) outers.push({ ring, area, holes: [] });
    else if (area < 0) holeList.push(ring);
  }
  for (const hole of holeList) {
    let best: (typeof outers)[number] | null = null;
    for (const outer of outers) {
      if (!pointInRing(hole[0], hole[1], outer.ring)) continue;
      if (!best || outer.area < best.area) best = outer;
    }
    best?.holes.push(hole);
  }
  return outers
    .filter((outer) => outer.area >= SLIVER_AREA && (2 * outer.area) / ringLength(outer.ring) >= SLIVER_WIDTH)
    .map((outer) => (outer.holes.length > 0 ? { ring: outer.ring, holes: outer.holes } : { ring: outer.ring }));
}

/** Zieht Streifen von einer Fläche ab; ergibt null Flächen, wenn nichts übrig bleibt. */
export function cutArea(area: KiezArea, outlines: readonly (readonly Pt[])[]): KiezArea[] {
  const turn = (ring: readonly number[]): number[] => {
    const out: number[] = [];
    for (let i = ring.length - 2; i >= 0; i -= 2) out.push(ring[i], ring[i + 1]);
    return out;
  };
  // Außen gegen den Uhrzeigersinn, Löcher mit dem Uhrzeigersinn (wie `normalize` im Kiez).
  let rings: number[][] = [
    ringArea(area.ring) < 0 ? turn(area.ring) : area.ring.slice(),
    ...(area.holes ?? []).map((h) => (ringArea(h) > 0 ? turn(h) : h.slice())),
  ];
  let changed = false;
  for (const outline of outlines) {
    const next = subtractPolygon(rings, outline);
    if (!next) continue;
    if (next.length !== rings.length || next.some((r, i) => r.length !== rings[i]?.length)) changed = true;
    rings = next;
  }
  if (!changed) return [area];
  return assemble(rings);
}

function nearestOn(line: readonly number[], x: number, y: number): { p: Pt; d: number } {
  let best: { p: Pt; d: number } = { p: [line[0], line[1]], d: Number.POSITIVE_INFINITY };
  for (let i = 0; i + 3 < line.length; i += 2) {
    const ax = line[i];
    const ay = line[i + 1];
    const dx = line[i + 2] - ax;
    const dy = line[i + 3] - ay;
    const len2 = dx * dx + dy * dy;
    const t = len2 < 1e-12 ? 0 : Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len2));
    const px = ax + dx * t;
    const py = ay + dy * t;
    const d = Math.hypot(px - x, py - y);
    if (d < best.d) best = { p: [px, py], d };
  }
  return best;
}

/** Ein Stück zwischen zwei Gleisen: die Punkte auf der Achse des einen (`a`) und die nächsten auf der Achse des anderen (`b`). */
export interface GapRun {
  a: Pt[];
  b: Pt[];
}

/**
 * Streifen zwischen zwei nebeneinanderliegenden Gleisen (Doppelgleis): sonst bliebe zwischen den beiden Gleiskörpern ein
 * schmaler Steg Gehweg mit zwei Bordsteinen. Jedes Stück läuft von der Achse des einen zur Achse des anderen Gleises und
 * liegt damit ganz in den Streifen der Gleise (keine Kante fällt mit einer anderen zusammen).
 */
export function gapRuns(lines: readonly (readonly number[])[]): GapRun[] {
  const runs: GapRun[] = [];
  for (let i = 0; i < lines.length; i++) {
    for (let j = i + 1; j < lines.length; j++) {
      const a = lines[i];
      const b = lines[j];
      // Punkte von a in Schritten von höchstens 3 m, dazu der nächste Punkt auf b.
      const samples: { p: Pt; q: Pt; near: boolean }[] = [];
      const add = (x: number, y: number) => {
        const hit = nearestOn(b, x, y);
        samples.push({ p: [x, y], q: hit.p, near: hit.d <= GAP_MAX && hit.d >= 1 });
      };
      for (let k = 0; k + 3 < a.length; k += 2) {
        const len = Math.hypot(a[k + 2] - a[k], a[k + 3] - a[k + 1]);
        const steps = Math.max(1, Math.ceil(len / 3));
        for (let s = 0; s < steps; s++) {
          const t = s / steps;
          add(a[k] + (a[k + 2] - a[k]) * t, a[k + 1] + (a[k + 3] - a[k + 1]) * t);
        }
      }
      add(a[a.length - 2], a[a.length - 1]);
      let start = -1;
      for (let k = 0; k <= samples.length; k++) {
        const near = k < samples.length && samples[k].near;
        if (near && start < 0) start = k;
        if (near || start < 0) continue;
        const run = samples.slice(start, k);
        start = -1;
        let length = 0;
        for (let m = 1; m < run.length; m++)
          length += Math.hypot(run[m].p[0] - run[m - 1].p[0], run[m].p[1] - run[m - 1].p[1]);
        if (run.length < 2 || length < GAP_MIN_RUN) continue;
        runs.push({ a: run.map((r) => r.p), b: run.map((r) => r.q) });
      }
    }
  }
  return runs;
}

/** Umriss eines Stücks als ein Vieleck, gegen den Uhrzeigersinn. */
export function gapOutline(run: GapRun): Pt[] {
  const clean = (pts: Pt[]) =>
    pts.filter((p, i) => i === 0 || Math.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1]) > 1e-6);
  const poly = [...clean(run.a), ...clean(run.b).reverse()];
  return polyArea(poly) < 0 ? poly.reverse() : poly;
}

/** Pflaster im Streifen: konvexe Stücke je Teilstrecke der Linie, nur wo vorher Gehweg oder Rasen lag (ohne die Rinne am Rand). */
function floorPieces(line: readonly number[], runs: readonly GapRun[], blocks: readonly KiezArea[]): number[][] {
  const index = new AreaTriangles(blocks, 12);
  const half = BED_HALF - FLOOR_INSET;
  const left = miterOffset(line, half);
  const right = miterOffset(line, -half);
  const out: number[][] = [];
  const take = (quad: Pt[]) => {
    if (Math.abs(polyArea(quad)) < 1e-4) return;
    for (const piece of index.clip(quad)) out.push(flat(piece));
  };
  for (let i = 0; i + 1 < left.length; i++) take([right[i], right[i + 1], left[i + 1], left[i]]);
  for (const run of runs)
    for (let i = 0; i + 1 < run.a.length; i++) take([run.a[i], run.a[i + 1], run.b[i + 1], run.b[i]]);
  return out;
}

/** Rückt Bäume, die zu nah an einem Gleis stehen (Baumscheibe im Lichtraum), seitlich von der Achse weg. */
function clearTrees(trees: readonly number[], lines: readonly (readonly number[])[]): number[] {
  const out = trees.slice();
  for (let i = 0; i < out.length; i += 2) {
    for (const line of lines) {
      const hit = nearestOn(line, out[i], out[i + 1]);
      if (hit.d >= TREE_MIN || hit.d < 1e-6) continue;
      const k = TREE_MIN / hit.d;
      out[i] = hit.p[0] + (out[i] - hit.p[0]) * k;
      out[i + 1] = hit.p[1] + (out[i + 1] - hit.p[1]) * k;
    }
  }
  return out;
}

/**
 * Daten mit Gleiskörpern: Gehweg- und Rasenflächen werden entlang jeder Gleislinie ausgeschnitten. Die Daten selbst bleiben
 * unberührt (neue Flächen). `trackBeds` hält Linie, Breite und den Belag (Pflaster, wo vorher Gehweg war) für den Boden fest;
 * die Stücke zwischen Doppelgleisen stehen beim ersten Gleis.
 */
export function applyTrackBeds(data: KiezData): KiezData {
  const lines = railLines(data);
  if (lines.length === 0) return data;
  const runs = gapRuns(lines);
  const bed = [...lines.map((line) => bedOutlineSnapped(line, BED_HALF, data.blocks)), ...runs.map(gapOutline)];
  const wide = lines.map((line) => bedOutlineSnapped(line, BED_HALF + GREEN_MARGIN, data.green));
  const cutAll = (areas: readonly KiezArea[], outlines: Pt[][]): KiezArea[] =>
    areas.flatMap((area) => cutArea(area, outlines));
  return {
    ...data,
    blocks: cutAll(data.blocks, bed),
    green: cutAll(data.green, wide),
    trees: clearTrees(data.trees, lines),
    trackBeds: lines.map((line, i) => ({
      line,
      half: BED_HALF,
      floor: floorPieces(line, i === 0 ? runs : [], data.blocks),
    })),
  };
}

export type { Area };
