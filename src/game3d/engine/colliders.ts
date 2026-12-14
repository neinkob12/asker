// Bewegliche Hindernisse für den Spieler: Kreise (Leute, Hunde, Poller) und gedrehte Rechtecke (Autos, Räder, Bahn).
// Die festen Hindernisse (Hauswände, Laternen, Bäume, parkende Autos) stehen als Strecken im SegmentGrid der Welt
// (world/kiez.ts); was sich bewegt, trägt das Leben auf der Straße (life/) jedes Bild neu hier ein. Reine Mathematik
// ohne three.js, Daten-Koordinaten (x Osten, y Norden).
//
// Schnittstelle für alles, was den Spieler aufhalten soll (auch ein Auto, das der Spieler selbst fährt):
//   const dynamic = new DynamicColliders();          // einmal anlegen, dem Spieler (PlayerWorld.dynamic) geben
//   dynamic.clear();                                  // jedes Bild: alles Bewegliche neu eintragen
//   dynamic.addCircle(x, y, r, { id, vx, vy });
//   dynamic.addBox(x, y, heading, halfLength, halfWidth, { id, vx, vy });
//   pushOut(x, y, radius, dynamic) → Ort, an dem ein Kreis (Spieler oder Auto als Kreis) frei steht
// `heading` ist die Richtung der Längsachse (Bogenmaß, 0 = Osten, gegen den Uhrzeigersinn), wie bei boxCollider
// (world/placement.ts) und den Fahrzeugen der Welt.

export interface CircleBody {
  kind: 'circle';
  x: number;
  y: number;
  r: number;
  /** Wer ist das (Passant, Auto …)? Zum Auslassen des eigenen Körpers und für Treffer. */
  id: number;
  /** Eigene Geschwindigkeit (m/s), nur zur Auskunft. */
  vx: number;
  vy: number;
  /**
   * Höhe der Oberkante (absolut in der Szene). Ohne Angabe ist der Körper unendlich hoch: Wer höher als `top` steht
   * (springend, auf einer Bank), wird nicht weggeschoben und kann darauf landen (`supportAt`).
   */
  top?: number;
}

export interface BoxBody {
  kind: 'box';
  x: number;
  y: number;
  heading: number;
  /** Halbe Länge (längs heading) und halbe Breite (quer). */
  hx: number;
  hz: number;
  id: number;
  vx: number;
  vy: number;
  top?: number;
}

export type Body = CircleBody | BoxBody;

export interface BodyOptions {
  id?: number;
  vx?: number;
  vy?: number;
  /** Höhe der Oberkante (absolut in der Szene), sonst unendlich hoch. */
  top?: number;
}

/** Sammlung der beweglichen Hindernisse eines Bildes. Hält die Körper in einem Raster (schnelles Nachschlagen). */
export class DynamicColliders {
  readonly bodies: Body[] = [];
  private readonly cells = new Map<number, Body[]>();
  constructor(private readonly cell = 8) {}

  clear(): void {
    this.bodies.length = 0;
    this.cells.clear();
  }

  addCircle(x: number, y: number, r: number, options: BodyOptions = {}): void {
    this.insert(
      { kind: 'circle', x, y, r, id: options.id ?? -1, vx: options.vx ?? 0, vy: options.vy ?? 0, top: options.top },
      r,
    );
  }

  addBox(x: number, y: number, heading: number, hx: number, hz: number, options: BodyOptions = {}): void {
    this.insert(
      {
        kind: 'box',
        x,
        y,
        heading,
        hx,
        hz,
        id: options.id ?? -1,
        vx: options.vx ?? 0,
        vy: options.vy ?? 0,
        top: options.top,
      },
      Math.hypot(hx, hz),
    );
  }

  /** Besucht alle Körper, deren Raster-Kacheln im Umkreis liegen (können auch etwas weiter weg sein). */
  near(x: number, y: number, radius: number, visit: (body: Body) => void): void {
    const x0 = Math.floor((x - radius) / this.cell);
    const x1 = Math.floor((x + radius) / this.cell);
    const y0 = Math.floor((y - radius) / this.cell);
    const y1 = Math.floor((y + radius) / this.cell);
    const seen = new Set<Body>();
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const list = this.cells.get(this.key(cx, cy));
        if (!list) continue;
        for (const body of list) {
          if (seen.has(body)) continue;
          seen.add(body);
          visit(body);
        }
      }
    }
  }

  private key(cx: number, cy: number): number {
    return (cx + 4096) * 8192 + (cy + 4096);
  }

  private insert(body: Body, reach: number): void {
    this.bodies.push(body);
    const x0 = Math.floor((body.x - reach) / this.cell);
    const x1 = Math.floor((body.x + reach) / this.cell);
    const y0 = Math.floor((body.y - reach) / this.cell);
    const y1 = Math.floor((body.y + reach) / this.cell);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        const key = this.key(cx, cy);
        const list = this.cells.get(key);
        if (list) list.push(body);
        else this.cells.set(key, [body]);
      }
    }
  }
}

export interface Push {
  /** Verschiebung, die den Kreis aus dem Körper holt (Länge 0: berührt nicht). */
  dx: number;
  dy: number;
  /** Einheitsrichtung der Fläche, gegen die man stößt (vom Körper weg); (0, 0), wenn keine Berührung. */
  nx: number;
  ny: number;
}

const NONE: Push = { dx: 0, dy: 0, nx: 0, ny: 0 };

/** Schiebt einen Kreis (Mitte px, py, Radius pr) aus einem Kreis heraus. */
export function pushFromCircle(px: number, py: number, pr: number, c: { x: number; y: number; r: number }): Push {
  const ox = px - c.x;
  const oy = py - c.y;
  const d = Math.hypot(ox, oy);
  const reach = pr + c.r;
  if (d >= reach) return NONE;
  // Genau aufeinander: irgendeine feste Richtung.
  const nx = d > 1e-6 ? ox / d : 1;
  const ny = d > 1e-6 ? oy / d : 0;
  const depth = reach - d;
  return { dx: nx * depth, dy: ny * depth, nx, ny };
}

/**
 * Schiebt einen Kreis aus einem gedrehten Rechteck heraus (kürzester Weg). Außen am Rand gleitet der Kreis an der
 * Seite entlang, an einer Ecke rutscht er rund herum; steckt die Mitte schon im Rechteck, geht es durch die nächste Seite.
 */
export function pushFromBox(
  px: number,
  py: number,
  pr: number,
  box: { x: number; y: number; heading: number; hx: number; hz: number },
): Push {
  const cos = Math.cos(box.heading);
  const sin = Math.sin(box.heading);
  const ox = px - box.x;
  const oy = py - box.y;
  // Lokale Achsen wie in boxCollider: u = (cos, sin) längs, v = (sin, -cos) quer.
  const lx = ox * cos + oy * sin;
  const lz = ox * sin - oy * cos;
  const cx = Math.max(-box.hx, Math.min(box.hx, lx));
  const cz = Math.max(-box.hz, Math.min(box.hz, lz));
  const ex = lx - cx;
  const ez = lz - cz;
  const d = Math.hypot(ex, ez);
  let nlx: number;
  let nlz: number;
  let depth: number;
  if (d > 1e-6) {
    if (d >= pr) return NONE;
    nlx = ex / d;
    nlz = ez / d;
    depth = pr - d;
  } else {
    // Mitte im Rechteck: durch die nächste Seite hinaus.
    const toX = box.hx - Math.abs(lx);
    const toZ = box.hz - Math.abs(lz);
    if (toX < toZ) {
      nlx = lx >= 0 ? 1 : -1;
      nlz = 0;
      depth = toX + pr;
    } else {
      nlx = 0;
      nlz = lz >= 0 ? 1 : -1;
      depth = toZ + pr;
    }
  }
  // Zurück in Daten-Koordinaten: x = lx·cos + lz·sin, y = lx·sin − lz·cos.
  const nx = nlx * cos + nlz * sin;
  const ny = nlx * sin - nlz * cos;
  return { dx: nx * depth, dy: ny * depth, nx, ny };
}

export interface PushOutResult {
  x: number;
  y: number;
  /** Wurde der Kreis verschoben? */
  moved: boolean;
  /** Letzter berührter Körper (zum Auskunft geben, z. B. „vom Auto angefahren“). */
  hit: Body | null;
}

/**
 * Holt einen Kreis aus allen beweglichen Körpern heraus (bis zu drei Durchgänge, damit zwei Körper nebeneinander
 * nicht gegeneinander schieben). `skip` lässt einen Körper aus (der eigene); `feet` ist die Höhe der Füße (Szene), damit
 * niedrige Körper mit `top` Springende nicht aufhalten.
 */
export function pushOut(
  x: number,
  y: number,
  radius: number,
  dynamic: DynamicColliders,
  skip: number | null = null,
  feet = Number.NEGATIVE_INFINITY,
): PushOutResult {
  let px = x;
  let py = y;
  let hit: Body | null = null;
  for (let pass = 0; pass < 3; pass++) {
    let moved = false;
    dynamic.near(px, py, radius + 0.2, (body) => {
      if (skip !== null && body.id === skip) return;
      // Wer mit den Füßen schon über der Oberkante ist (springend oder auf einer Bank), stößt nicht an.
      if (body.top !== undefined && feet >= body.top - STEP_TOLERANCE) return;
      const push = body.kind === 'circle' ? pushFromCircle(px, py, radius, body) : pushFromBox(px, py, radius, body);
      if (push.dx === 0 && push.dy === 0) return;
      px += push.dx;
      py += push.dy;
      hit = body;
      moved = true;
    });
    if (!moved) break;
  }
  return { x: px, y: py, moved: px !== x || py !== y, hit };
}

/** Wie weit unter der Oberkante die Füße noch sein dürfen, damit ein Körper nicht aufhält (Kante nimmt man mit). */
export const STEP_TOLERANCE = 0.08;

/** Liegt der Punkt im Körper (Kreis oder Rechteck)? */
export function bodyContains(body: Body, x: number, y: number): boolean {
  if (body.kind === 'circle') return Math.hypot(x - body.x, y - body.y) < body.r;
  const cos = Math.cos(body.heading);
  const sin = Math.sin(body.heading);
  const ox = x - body.x;
  const oy = y - body.y;
  return Math.abs(ox * cos + oy * sin) < body.hx && Math.abs(ox * sin - oy * cos) < body.hz;
}

/**
 * Höhe der obersten Standfläche unter dem Punkt, auf die man von `feet` aus kommt (Oberkante höchstens `reach` über den
 * Füßen); `null`, wenn keine da ist. Körper ohne `top` tragen nicht.
 */
export function supportAt(dynamic: DynamicColliders, x: number, y: number, feet: number, reach: number): number | null {
  let best: number | null = null;
  dynamic.near(x, y, 0.1, (body) => {
    if (body.top === undefined || body.top > feet + reach) return;
    if (!bodyContains(body, x, y)) return;
    if (best === null || body.top > best) best = body.top;
  });
  return best;
}
