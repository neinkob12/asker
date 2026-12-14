// Die eine Wahrheit für die Höhe des Bodens (Rückmeldung des Spielers: „Das Fahrrad buggt oft im Boden bei Erhöhungen“).
// Der Boden hat zwei Grundhöhen: Fahrbahn 0 und Gehweg `CURB`. Alles andere, was man sehen und betreten oder befahren kann
// und eine eigene Höhe hat (Bahnsteige, Rampen der Bordsteinabsenkung, Rasen mit Einfassung, Beete mit Randsteinen,
// Baumscheiben), meldet seine Fläche und Höhe hier an: als Vieleck (flach oder geneigt) oder Kreis(ring). Die Stellen, die
// die Geometrie bauen, rechnen aus denselben Zahlen, die sie hier anmelden; `heightAt` liefert danach überall die sichtbare
// Oberkante. Spieler zu Fuß, Fahrzeuge des Spielers, Kamera, Passanten und Verkehr benutzen alle `Kiez.groundAt`, und das
// ist `heightAt`.
//
// Stufen: Kanten, die höher sind als `RIDE_STEP`, kann ein Fahrzeug nicht hinauffahren (Rad, Roller und Auto steigen
// Bordstein und Rampe hinauf, aber keine Bahnsteigkante). Eine angemeldete Fläche bekommt dort auf Wunsch eine Wand
// (`walls`): eine Strecke mit Oberkante `top` in der Kollision. Der Spieler zu Fuß steigt bis `STEP_UP` hinauf (engine/body.ts);
// für Fahrzeuge zählt jede Strecke als Wand. Ob eine Kante eine Stufe ist, entscheidet sich an der Höhe DAVOR (die Fläche
// daneben, wie sie zu diesem Zeitpunkt bekannt ist): Dieselbe Bahnsteigkante ist zur Gehwegseite hin niedrig genug zum Hinauffahren
// und zur Fahrbahnseite hin eine Wand.

import { AreaIndex, type Segment, type SegmentGrid } from './geo';
import { CURB, LAYERS } from './layers';
import type { KiezArea } from './types';

/** Höchste Stufe, die Rad, Roller und Auto noch hinaufrollen (Meter); der Bordstein hat 0,14. */
export const RIDE_STEP = 0.18;

/** Art der Erhöhung (für Proben, Tests und die Bilder). */
export type RaisedKind = 'platform' | 'ramp' | 'edging' | 'bed' | 'bedKerb' | 'pit' | 'pitRim';

/** Ein Vieleck (konvex, beliebige Richtung), flach oder geneigt. */
export interface RaisedPoly {
  shape: 'poly';
  kind: RaisedKind;
  /** x, y je Ecke (Daten-Koordinaten). */
  pts: readonly number[];
  /** Oberkante an der ersten Ecke (absolut in der Szene) … */
  top: number;
  /** … oder die Höhe je Ecke (die Fläche muss eben sein, ein Parallelogramm genügt): dann gilt diese Angabe. */
  heights?: readonly number[];
  /** Kanten (Index i = von Ecke i zu Ecke i + 1), die eine Wand bekommen, wo sie eine Stufe sind. */
  walls?: readonly number[];
}

/** Eine Kreisscheibe oder ein Ring (mit `r0` ein Loch in der Mitte), flach. */
export interface RaisedDisc {
  shape: 'disc';
  kind: RaisedKind;
  x: number;
  y: number;
  r: number;
  r0?: number;
  top: number;
}

export type Raised = RaisedPoly | RaisedDisc;

/** Rechteck um (x, y), gedreht: `heading` ist die Richtung der langen Seite (hx) in Daten-Koordinaten. Gegen den Uhrzeigersinn. */
export function rectPts(x: number, y: number, heading: number, hx: number, hz: number): number[] {
  const c = Math.cos(heading);
  const s = Math.sin(heading);
  const corner = (lx: number, lz: number): [number, number] => [x + lx * c - lz * s, y + lx * s + lz * c];
  return [...corner(-hx, -hz), ...corner(hx, -hz), ...corner(hx, hz), ...corner(-hx, hz)];
}

interface Compiled {
  raised: Raised;
  x0: number;
  y0: number;
  x1: number;
  y1: number;
  /** Höhe an der ersten Ecke und Gefälle (poly). */
  h0: number;
  gx: number;
  gy: number;
}

const CELL = 4;
const cellKey = (cx: number, cy: number): number => (cx + 4096) * 8192 + (cy + 4096);

/** Liegt der Punkt in einem konvexen Vieleck (beide Umlaufrichtungen)? */
function insideConvex(x: number, y: number, pts: readonly number[]): boolean {
  const n = pts.length / 2;
  let sign = 0;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const cross =
      (pts[j * 2] - pts[i * 2]) * (y - pts[i * 2 + 1]) - (pts[j * 2 + 1] - pts[i * 2 + 1]) * (x - pts[i * 2]);
    if (cross > 1e-9) {
      if (sign < 0) return false;
      sign = 1;
    } else if (cross < -1e-9) {
      if (sign > 0) return false;
      sign = -1;
    }
  }
  return true;
}

function compile(raised: Raised): Compiled {
  if (raised.shape === 'disc') {
    return {
      raised,
      x0: raised.x - raised.r,
      y0: raised.y - raised.r,
      x1: raised.x + raised.r,
      y1: raised.y + raised.r,
      h0: raised.top,
      gx: 0,
      gy: 0,
    };
  }
  const { pts } = raised;
  let x0 = Number.POSITIVE_INFINITY;
  let y0 = Number.POSITIVE_INFINITY;
  let x1 = Number.NEGATIVE_INFINITY;
  let y1 = Number.NEGATIVE_INFINITY;
  for (let i = 0; i < pts.length; i += 2) {
    x0 = Math.min(x0, pts[i]);
    x1 = Math.max(x1, pts[i]);
    y0 = Math.min(y0, pts[i + 1]);
    y1 = Math.max(y1, pts[i + 1]);
  }
  let h0 = raised.top;
  let gx = 0;
  let gy = 0;
  const z = raised.heights;
  if (z && pts.length >= 8) {
    h0 = z[0];
    // Ebene durch die Ecken 0, 1 und 3 (Parallelogramm): e1 = p1 − p0, e2 = p3 − p0.
    const e1x = pts[2] - pts[0];
    const e1y = pts[3] - pts[1];
    const e2x = pts[6] - pts[0];
    const e2y = pts[7] - pts[1];
    const det = e1x * e2y - e1y * e2x;
    if (Math.abs(det) > 1e-9) {
      const d1 = z[1] - z[0];
      const d2 = z[3] - z[0];
      gx = (d1 * e2y - d2 * e1y) / det;
      gy = (e1x * d2 - e2x * d1) / det;
    }
  }
  return { raised, x0, y0, x1, y1, h0, gx, gy };
}

function topOf(c: Compiled, x: number, y: number): number {
  if (c.raised.shape === 'disc') return c.h0;
  return c.h0 + c.gx * (x - c.raised.pts[0]) + c.gy * (y - c.raised.pts[1]);
}

function covers(c: Compiled, x: number, y: number): boolean {
  if (x < c.x0 || x > c.x1 || y < c.y0 || y > c.y1) return false;
  const r = c.raised;
  if (r.shape === 'disc') {
    const d = Math.hypot(x - r.x, y - r.y);
    return d <= r.r && d >= (r.r0 ?? 0);
  }
  return insideConvex(x, y, r.pts);
}

/**
 * Das Höhenfeld des Bodens: Grundhöhe (Fahrbahn, Gehweg), Rasen und alle angemeldeten Erhöhungen. Wer die Höhe an einem
 * Ort braucht, ruft `heightAt`; wer wissen will, wie die Welt OHNE ein neu angemeldetes Teil aussieht (Bahnsteige legen ihre
 * Oberkante über den Boden darunter), ruft `baseAt`.
 */
export class GroundField {
  private readonly cells = new Map<number, Compiled[]>();
  private readonly all: Compiled[] = [];
  private readonly greens: AreaIndex<KiezArea>;
  private collision: SegmentGrid | null = null;
  /** Wände, die zu Erhöhungen angelegt wurden (für Proben und Tests). */
  readonly walls: Segment[] = [];

  constructor(
    private readonly blocks: AreaIndex<KiezArea>,
    greens: readonly KiezArea[] = [],
  ) {
    this.greens = new AreaIndex(greens, 8);
  }

  /** Hier landen die Wände der Stufen (die Kollision der Welt). Nachträglich: schon vorhandene Wände kommen mit. */
  attachCollision(grid: SegmentGrid): void {
    this.collision = grid;
    for (const wall of this.walls) grid.add(wall);
  }

  /** Alle angemeldeten Flächen. */
  get shapes(): readonly Raised[] {
    return this.all.map((c) => c.raised);
  }

  /** Gehwegfläche (Block) im Gegensatz zu Fahrbahn: die Frage der Wegsuche und der Masten, unabhängig von Rasen und Erhöhungen. */
  onPavement(x: number, y: number): boolean {
    return this.blocks.find(x, y) >= 0;
  }

  /** Grundhöhe: Gehweg `CURB`, sonst Fahrbahn 0; Rasen darüber. Ohne die angemeldeten Erhöhungen. */
  baseAt(x: number, y: number): number {
    const base = this.onPavement(x, y) ? CURB : 0;
    return this.greens.items.length > 0 && this.greens.find(x, y) >= 0 ? Math.max(base, LAYERS.green.h) : base;
  }

  /** Sichtbare Oberkante des begehbaren und befahrbaren Bodens an einem Ort. */
  heightAt(x: number, y: number): number {
    let h = this.baseAt(x, y);
    const list = this.cells.get(cellKey(Math.floor(x / CELL), Math.floor(y / CELL)));
    if (list) {
      for (const c of list) {
        if (covers(c, x, y)) {
          const top = topOf(c, x, y);
          if (top > h) h = top;
        }
      }
    }
    return h;
  }

  /** Welche angemeldeten Flächen decken den Punkt ab (für Proben und Tests)? */
  kindsAt(x: number, y: number): RaisedKind[] {
    const out: RaisedKind[] = [];
    const list = this.cells.get(cellKey(Math.floor(x / CELL), Math.floor(y / CELL)));
    if (list) for (const c of list) if (covers(c, x, y)) out.push(c.raised.kind);
    return out;
  }

  /**
   * Meldet eine Erhöhung an. Gibt die Wände zurück, die dazu angelegt wurden (Kanten aus `walls`, an denen die Höhe über der
   * Fläche daneben mehr als `RIDE_STEP` beträgt); sie sind in der Kollision, sobald `attachCollision` gerufen wurde.
   */
  add(raised: Raised): Segment[] {
    const c = compile(raised);
    this.all.push(c);
    for (let cy = Math.floor(c.y0 / CELL); cy <= Math.floor(c.y1 / CELL); cy++) {
      for (let cx = Math.floor(c.x0 / CELL); cx <= Math.floor(c.x1 / CELL); cx++) {
        const key = cellKey(cx, cy);
        const list = this.cells.get(key);
        if (list) list.push(c);
        else this.cells.set(key, [c]);
      }
    }
    const made = raised.shape === 'poly' ? this.stepWalls(c, raised) : [];
    for (const wall of made) {
      this.walls.push(wall);
      this.collision?.add(wall);
    }
    return made;
  }

  /** Wandstücke (höchstens ein Meter lang) an den gewünschten Kanten, wo die Fläche daneben eine Stufe tiefer liegt. */
  private stepWalls(c: Compiled, raised: RaisedPoly): Segment[] {
    const out: Segment[] = [];
    if (!raised.walls || raised.walls.length === 0) return out;
    const pts = raised.pts;
    const n = pts.length / 2;
    let cx = 0;
    let cy = 0;
    for (let i = 0; i < n; i++) {
      cx += pts[i * 2] / n;
      cy += pts[i * 2 + 1] / n;
    }
    for (const edge of raised.walls) {
      const ax = pts[edge * 2];
      const ay = pts[edge * 2 + 1];
      const bx = pts[((edge + 1) % n) * 2];
      const by = pts[((edge + 1) % n) * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      if (len < 1e-6) continue;
      let nx = (by - ay) / len;
      let ny = -(bx - ax) / len;
      // Nach außen: weg von der Mitte.
      if (nx * ((ax + bx) / 2 - cx) + ny * ((ay + by) / 2 - cy) < 0) {
        nx = -nx;
        ny = -ny;
      }
      const pieces = Math.max(1, Math.ceil(len / 1));
      for (let k = 0; k < pieces; k++) {
        const t0 = k / pieces;
        const t1 = (k + 1) / pieces;
        const mx = ax + (bx - ax) * ((t0 + t1) / 2);
        const my = ay + (by - ay) * ((t0 + t1) / 2);
        const here = topOf(c, mx, my);
        // Die Fläche daneben, an drei Stellen des Stücks (an einem Ort, wo die Fahrbahn in den Gehweg übergeht, zählt die höchste).
        let outside = Number.NEGATIVE_INFINITY;
        for (const t of [t0, (t0 + t1) / 2, t1]) {
          const px = ax + (bx - ax) * t + nx * 0.12;
          const py = ay + (by - ay) * t + ny * 0.12;
          outside = Math.max(outside, this.heightAt(px, py));
        }
        if (here - outside > RIDE_STEP + 1e-6) {
          out.push({
            ax: ax + (bx - ax) * t0,
            ay: ay + (by - ay) * t0,
            bx: ax + (bx - ax) * t1,
            by: ay + (by - ay) * t1,
            ref: -1,
            top: here,
            kind: 'step',
          });
        }
      }
    }
    return out;
  }
}
