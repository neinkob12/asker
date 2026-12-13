// Modelle für das Straßenleben, alle aus dem Code: Autos, Lieferwagen, Taxi, Fahrrad, E-Roller, Kinderwagen, Schirm,
// Hund, Taube, Gitarre, Stadtbahn. Glatte Low-Poly-Formen (Profile mit abgerundeten Kanten, Kugeln, Kapseln) statt
// Quadern, Farben als Eckenfarben, damit ein Modell nur wenige Netze braucht. Jedes Modell ist entlang +X gebaut
// (vorn), Y oben, Z zur Seite; Füße bzw. Räder stehen auf y = 0.

import {
  type BufferGeometry,
  CapsuleGeometry,
  Color,
  ConeGeometry,
  CylinderGeometry,
  Euler,
  ExtrudeGeometry,
  Float32BufferAttribute,
  Matrix4,
  Quaternion,
  Shape,
  SphereGeometry,
  TorusGeometry,
  Vector2,
  Vector3,
} from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import type { VehicleKind } from './traffic';

export interface Xf {
  x?: number;
  y?: number;
  z?: number;
  rx?: number;
  ry?: number;
  rz?: number;
  sx?: number;
  sy?: number;
  sz?: number;
}

const tmpColor = new Color();

/** Bringt ein Teil in Form: verschoben, gedreht, gestreckt, ohne Bildkoordinaten, mit einer Eckenfarbe. */
export function part(geometry: BufferGeometry, color: number, xf: Xf = {}): BufferGeometry {
  let g = geometry.index ? geometry.toNonIndexed() : geometry;
  if (g !== geometry) geometry.dispose();
  g.deleteAttribute('uv');
  g.deleteAttribute('uv1');
  const matrix = new Matrix4().compose(
    new Vector3(xf.x ?? 0, xf.y ?? 0, xf.z ?? 0),
    new Quaternion().setFromEuler(new Euler(xf.rx ?? 0, xf.ry ?? 0, xf.rz ?? 0)),
    new Vector3(xf.sx ?? 1, xf.sy ?? 1, xf.sz ?? 1),
  );
  g.applyMatrix4(matrix);
  // Negative Streckung dreht die Flächen um: dann die Dreiecke umdrehen, damit die Normalen stimmen.
  if ((xf.sx ?? 1) * (xf.sy ?? 1) * (xf.sz ?? 1) < 0) g = flipWinding(g);
  tmpColor.set(color).convertSRGBToLinear();
  const count = g.getAttribute('position').count;
  const colors = new Float32Array(count * 3);
  for (let i = 0; i < count; i++) {
    colors[i * 3] = tmpColor.r;
    colors[i * 3 + 1] = tmpColor.g;
    colors[i * 3 + 2] = tmpColor.b;
  }
  g.setAttribute('color', new Float32BufferAttribute(colors, 3));
  return g;
}

function flipWinding(g: BufferGeometry): BufferGeometry {
  for (const name of ['position', 'normal']) {
    const attr = g.getAttribute(name);
    if (!attr) continue;
    for (let i = 0; i < attr.count; i += 3) {
      for (let k = 0; k < attr.itemSize; k++) {
        const a = attr.array[(i + 1) * attr.itemSize + k];
        (attr.array as Float32Array)[(i + 1) * attr.itemSize + k] = attr.array[(i + 2) * attr.itemSize + k];
        (attr.array as Float32Array)[(i + 2) * attr.itemSize + k] = a;
      }
    }
    attr.needsUpdate = true;
  }
  return g;
}

/** Fügt Teile zu einem Netz zusammen (nur Lage, Normale, Farbe). */
export function merge(parts: BufferGeometry[]): BufferGeometry {
  const merged = mergeGeometries(parts, false);
  for (const p of parts) p.dispose();
  if (!merged) throw new Error('Leben: Teile passen nicht zusammen');
  return merged;
}

/** Seitenprofil (x vorn, y oben) mit runden Kanten, über die Breite (z) gezogen und mittig gestellt. */
export function profile(
  points: readonly (readonly [number, number])[],
  width: number,
  bevel = 0.06,
  bevelSize = bevel,
): BufferGeometry {
  const shape = new Shape();
  shape.moveTo(points[0][0], points[0][1]);
  for (let i = 1; i < points.length; i++) shape.lineTo(points[i][0], points[i][1]);
  shape.closePath();
  const depth = Math.max(0.01, width - bevel * 2);
  const geometry = new ExtrudeGeometry(shape, {
    depth,
    bevelEnabled: bevel > 0,
    bevelThickness: bevel,
    bevelSize,
    bevelSegments: 2,
    curveSegments: 4,
  });
  geometry.translate(0, 0, -depth / 2);
  return geometry;
}

/** Ein Rohr von a nach b (für Rahmen, Stangen, Beine). */
export function tube(a: readonly number[], b: readonly number[], radius: number, color: number, sides = 6) {
  const from = new Vector3(a[0], a[1], a[2] ?? 0);
  const to = new Vector3(b[0], b[1], b[2] ?? 0);
  const dir = to.clone().sub(from);
  const length = dir.length();
  const geometry = new CylinderGeometry(radius, radius, length, sides, 1);
  const q = new Quaternion().setFromUnitVectors(new Vector3(0, 1, 0), dir.normalize());
  const g = part(geometry, color);
  g.applyMatrix4(new Matrix4().compose(from.clone().add(to).multiplyScalar(0.5), q, new Vector3(1, 1, 1)));
  return g;
}

/** Schneidet ein Profil waagrecht: nur der Teil unter (below) bzw. über y. */
export function clipProfile(
  points: readonly (readonly [number, number])[],
  y: number,
  keep: 'below' | 'above',
): [number, number][] {
  const inside = (p: readonly [number, number]) => (keep === 'below' ? p[1] <= y : p[1] >= y);
  const out: [number, number][] = [];
  for (let i = 0; i < points.length; i++) {
    const a = points[i];
    const b = points[(i + 1) % points.length];
    if (inside(a)) out.push([a[0], a[1]]);
    if (inside(a) !== inside(b)) {
      const t = (y - a[1]) / (b[1] - a[1]);
      out.push([a[0] + (b[0] - a[0]) * t, y]);
    }
  }
  return out;
}

// ------------------------------------------------------------------------------------------------ Fahrzeuge

/** Drei Netze je Fahrzeug: Lack (Farbe je Fahrzeug), Rest (Glas, Reifen, Kunststoff) und Lampen (leuchten). */
export interface VehicleModel {
  paint: BufferGeometry;
  trim: BufferGeometry;
  lamps: BufferGeometry;
}

const WHITE = 0xffffff;
const GLASS = 0x1a222b;
const TYRE = 0x18191b;
const RIM = 0x9da3aa;
const PLASTIC = 0x2a2c30;
const HEAD = 0xfff2d8;
const TAIL = 0xff2414;

interface CarShape {
  length: number;
  width: number;
  body: (readonly [number, number])[];
  glass: (readonly [number, number])[];
  roof: (readonly [number, number])[];
  wheel: number;
  base: number;
  light: number;
}

const CARS: Record<'hatch' | 'sedan', CarShape> = {
  hatch: {
    length: 3.9,
    width: 1.74,
    body: [
      [-1.94, 0.3],
      [1.88, 0.3],
      [1.95, 0.55],
      [1.86, 0.76],
      [0.72, 0.9],
      [-1.86, 0.95],
      [-1.95, 0.7],
    ],
    glass: [
      [0.75, 0.86],
      [0.04, 1.38],
      [-1.4, 1.4],
      [-1.85, 0.92],
    ],
    roof: [
      [0.06, 1.35],
      [-1.41, 1.37],
      [-1.43, 1.44],
      [0.0, 1.43],
    ],
    wheel: 0.31,
    base: 2.45,
    light: 0.68,
  },
  sedan: {
    length: 4.7,
    width: 1.8,
    body: [
      [-2.34, 0.3],
      [2.28, 0.3],
      [2.35, 0.55],
      [2.24, 0.75],
      [0.95, 0.87],
      [-1.5, 0.94],
      [-2.28, 0.97],
      [-2.35, 0.72],
    ],
    glass: [
      [0.98, 0.84],
      [0.22, 1.37],
      [-1.0, 1.39],
      [-1.62, 0.91],
    ],
    roof: [
      [0.24, 1.34],
      [-1.02, 1.36],
      [-1.04, 1.43],
      [0.18, 1.42],
    ],
    wheel: 0.32,
    base: 2.8,
    light: 0.66,
  },
};

function wheels(base: number, width: number, r: number, trim: BufferGeometry[]): void {
  for (const x of [base / 2, -base / 2]) {
    for (const side of [1, -1]) {
      const z = side * (width / 2 - 0.13);
      trim.push(part(new CylinderGeometry(r, r, 0.22, 14), TYRE, { x, y: r, z, rx: Math.PI / 2 }));
      trim.push(part(new CylinderGeometry(r * 0.55, r * 0.55, 0.225, 10), RIM, { x, y: r, z, rx: Math.PI / 2 }));
    }
  }
}

function carModel(shape: CarShape, taxi: boolean): VehicleModel {
  const { length: l, width: w } = shape;
  const paint = [part(profile(shape.body, w, 0.08), WHITE), part(profile(shape.roof, w - 0.18, 0.03), WHITE)];
  const trim = [part(profile(shape.glass, w - 0.2, 0.05), GLASS)];
  // Kühlergrill und Stoßfänger hinten als dunkle Leisten.
  trim.push(part(profile(rect(-0.05, 0.36, 0.05, 0.5), w - 0.3, 0.02), PLASTIC, { x: l / 2 + 0.02 }));
  trim.push(part(profile(rect(-0.05, 0.34, 0.05, 0.46), w - 0.2, 0.02), PLASTIC, { x: -l / 2 - 0.01 }));
  // Spiegel.
  for (const side of [1, -1]) {
    trim.push(part(new SphereGeometry(0.07, 6, 4), PLASTIC, { x: 0.6, y: 0.98, z: side * (w / 2 + 0.04), sx: 0.8 }));
  }
  wheels(shape.base, w, shape.wheel, trim);
  const lamps: BufferGeometry[] = [];
  for (const side of [1, -1]) {
    lamps.push(
      part(new SphereGeometry(0.1, 8, 5), HEAD, {
        x: l / 2 - 0.04,
        y: shape.light,
        z: side * (w / 2 - 0.3),
        sx: 0.4,
        sz: 1.5,
      }),
    );
    lamps.push(
      part(new SphereGeometry(0.08, 8, 5), TAIL, {
        x: -l / 2 + 0.02,
        y: shape.light + 0.12,
        z: side * (w / 2 - 0.25),
        sx: 0.35,
        sz: 1.9,
      }),
    );
  }
  if (taxi) {
    lamps.push(
      part(profile(rect(-0.24, 0, 0.24, 0.14), 0.16, 0.03), 0xffe7a0, { y: shape.roof[2][1] - 0.01, x: -0.4 }),
    );
  }
  return { paint: merge(paint), trim: merge(trim), lamps: merge(lamps) };
}

function rect(x0: number, y0: number, x1: number, y1: number): [number, number][] {
  return [
    [x0, y0],
    [x1, y0],
    [x1, y1],
    [x0, y1],
  ];
}

/** Lieferwagen mit hohem Kasten, schräger Frontscheibe und Seitenfenstern am Fahrerhaus. */
function vanModel(): VehicleModel {
  const l = 5.4;
  const w = 2.0;
  const body: [number, number][] = [
    [-2.7, 0.36],
    [2.6, 0.36],
    [2.7, 0.62],
    [2.62, 1.0],
    [1.95, 1.14],
    [1.38, 2.18],
    [1.08, 2.4],
    [-2.7, 2.4],
  ];
  const paint = [part(profile(body, w, 0.1), WHITE)];
  // Frontscheibe: eine dünne Scheibe knapp vor der Schräge.
  const a = [1.95, 1.14];
  const b = [1.38, 2.18];
  const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
  const nx = (b[1] - a[1]) / len;
  const ny = -(b[0] - a[0]) / len;
  const out = (p: number[], d: number, t: number): [number, number] => [
    p[0] + nx * d + ((b[0] - a[0]) / len) * t,
    p[1] + ny * d + ((b[1] - a[1]) / len) * t,
  ];
  const trim = [
    part(
      profile([out(a, 0.02, 0.05), out(b, 0.02, -0.08), out(b, 0.06, -0.08), out(a, 0.06, 0.05)], w - 0.22, 0.02),
      GLASS,
    ),
  ];
  for (const side of [1, -1]) {
    trim.push(
      part(
        profile(
          [
            [1.88, 1.22],
            [1.36, 2.1],
            [0.95, 2.1],
            [0.95, 1.22],
          ],
          0.02,
          0,
        ),
        GLASS,
        { z: side * (w / 2 + 0.105) },
      ),
    );
    trim.push(part(new SphereGeometry(0.09, 6, 4), PLASTIC, { x: 1.85, y: 1.6, z: side * (w / 2 + 0.12), sx: 0.6 }));
  }
  trim.push(part(profile(rect(-0.05, 0.4, 0.05, 0.62), w - 0.2, 0.02), PLASTIC, { x: l / 2 + 0.03 }));
  wheels(3.3, w, 0.34, trim);
  const lamps: BufferGeometry[] = [];
  for (const side of [1, -1]) {
    lamps.push(
      part(new SphereGeometry(0.11, 8, 5), HEAD, {
        x: l / 2 - 0.02,
        y: 0.82,
        z: side * (w / 2 - 0.3),
        sx: 0.4,
        sz: 1.4,
      }),
    );
    lamps.push(
      part(profile(rect(-0.03, 0, 0.03, 0.3), 0.14, 0.01), TAIL, {
        x: -l / 2 - 0.02,
        y: 0.7,
        z: side * (w / 2 - 0.12),
      }),
    );
  }
  return { paint: merge(paint), trim: merge(trim), lamps: merge(lamps) };
}

/** Stadtrad: Rahmen in Lackfarbe, Räder, Sattel, Lenker, kleine Lampen. */
function bikeModel(): VehicleModel {
  const r = 0.34;
  const rear = [-0.53, r];
  const front = [0.53, r];
  const crank = [-0.05, 0.3];
  const seat = [-0.18, 0.84];
  const headTop = [0.38, 0.88];
  const headLow = [0.43, 0.62];
  const frame = 0.022;
  const paint = [
    tube(crank, seat, frame, WHITE),
    tube(seat, headTop, frame, WHITE),
    tube(crank, headLow, frame * 1.2, WHITE),
    tube(crank, rear, frame * 0.8, WHITE),
    tube(seat, rear, frame * 0.8, WHITE),
    tube(headLow, headTop, frame * 1.2, WHITE),
    tube([0.43, 0.62, 0.05], [0.53, r, 0.05], 0.015, WHITE),
    tube([0.43, 0.62, -0.05], [0.53, r, -0.05], 0.015, WHITE),
  ];
  const trim = [
    part(new TorusGeometry(r, 0.03, 6, 18), TYRE, { x: rear[0], y: r }),
    part(new TorusGeometry(r, 0.03, 6, 18), TYRE, { x: front[0], y: r }),
    part(new CylinderGeometry(0.03, 0.03, 0.1, 6), RIM, { x: rear[0], y: r, rx: Math.PI / 2 }),
    part(new CylinderGeometry(0.03, 0.03, 0.1, 6), RIM, { x: front[0], y: r, rx: Math.PI / 2 }),
    part(new CapsuleGeometry(0.05, 0.14, 3, 6), PLASTIC, { x: -0.2, y: 0.9, rz: Math.PI / 2, sz: 0.8 }),
    tube([0.36, 0.98, -0.28], [0.36, 0.98, 0.28], 0.016, PLASTIC),
    tube(headTop, [0.36, 0.98], 0.018, PLASTIC),
    tube(crank, [-0.05, 0.3, 0.12], 0.012, PLASTIC),
  ];
  const lamps = [
    part(new SphereGeometry(0.035, 6, 4), HEAD, { x: 0.47, y: 0.82 }),
    part(new SphereGeometry(0.03, 6, 4), TAIL, { x: -0.6, y: 0.75 }),
  ];
  return { paint: merge(paint), trim: merge(trim), lamps: merge(lamps) };
}

/** E-Roller zum Leihen: Trittbrett, Lenkstange, kleine Räder. Farbe je Anbieter (erfunden). */
function scooterModel(): VehicleModel {
  const r = 0.11;
  const paint = [
    part(profile(rect(-0.42, 0.1, 0.36, 0.16), 0.17, 0.03), WHITE),
    tube([0.4, 0.14], [0.36, 1.05], 0.022, WHITE),
  ];
  const trim = [
    part(new TorusGeometry(r, 0.03, 6, 14), TYRE, { x: -0.45, y: r }),
    part(new TorusGeometry(r, 0.03, 6, 14), TYRE, { x: 0.45, y: r }),
    tube([0.36, 1.05, -0.24], [0.36, 1.05, 0.24], 0.016, PLASTIC),
  ];
  const lamps = [
    part(new SphereGeometry(0.03, 6, 4), HEAD, { x: 0.39, y: 0.95 }),
    part(new SphereGeometry(0.025, 6, 4), TAIL, { x: -0.44, y: 0.2 }),
  ];
  return { paint: merge(paint), trim: merge(trim), lamps: merge(lamps) };
}

export function vehicleModel(kind: VehicleKind): VehicleModel {
  switch (kind) {
    case 'hatch':
      return carModel(CARS.hatch, false);
    case 'sedan':
      return carModel(CARS.sedan, false);
    case 'taxi':
      return carModel(CARS.sedan, true);
    case 'van':
      return vanModel();
    case 'bike':
      return bikeModel();
    case 'escooter':
      return scooterModel();
  }
}

/** Lackfarben je Art (gedeckt, wie in einer echten Straße; Taxis elfenbein, Lieferwagen meist weiß). */
export const PAINTS: Readonly<Record<VehicleKind, readonly number[]>> = {
  hatch: [0xb9bcc0, 0x1d1f23, 0xe6e6e2, 0x24344e, 0x7a1f1f, 0x565a60, 0x2f4a3a, 0x8a8f96, 0x9a3b2a, 0x3f5f7f],
  sedan: [0x1d1f23, 0x2a2d33, 0xb9bcc0, 0x24344e, 0x565a60, 0xe6e6e2, 0x4a4036, 0x6b6f75],
  van: [0xe9e9e6, 0xe9e9e6, 0xdcdcd8, 0x8a8f96, 0x2b3b5a, 0xd9c23a],
  taxi: [0xe9e1c6],
  bike: [0x1d1f23, 0x2f4a3a, 0x7a1f1f, 0xb9bcc0, 0x24344e, 0xc9b27a, 0x6a2a5a],
  escooter: [0x2fa35a, 0x1d1f23, 0xe2603a, 0x1f6fb2],
};

// ------------------------------------------------------------------------------------------------ Zubehör

/** Kinderwagen, geschoben von −X: Wanne und Verdeck in Stoff (Farbe je Wagen), Gestell und Räder dunkel. */
export function strollerModel(): { fabric: BufferGeometry; frame: BufferGeometry } {
  const fabric = [
    part(new SphereGeometry(0.36, 14, 8, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), WHITE, {
      y: 0.74,
      sx: 1.15,
      sy: 0.55,
      sz: 0.72,
    }),
    // Verdeck: Viertelkugel hinten oben.
    part(new SphereGeometry(0.34, 12, 6, Math.PI / 2, Math.PI, 0, Math.PI / 2), 0xdddddd, {
      x: -0.12,
      y: 0.74,
      sx: 0.95,
      sy: 0.8,
      sz: 0.74,
    }),
  ];
  const frame = [part(new TorusGeometry(0.41, 0.03, 5, 18), PLASTIC, { y: 0.74, rx: Math.PI / 2, sz: 0.62, sx: 1.04 })];
  for (const side of [1, -1]) {
    const z = side * 0.24;
    frame.push(tube([0.28, 0.12, z], [-0.05, 0.55, z], 0.016, PLASTIC));
    frame.push(tube([-0.28, 0.13, z], [-0.05, 0.55, z], 0.016, PLASTIC));
    frame.push(tube([-0.05, 0.55, z], [-0.62, 1.0, z], 0.016, PLASTIC));
    for (const x of [0.28, -0.28]) {
      frame.push(part(new TorusGeometry(x > 0 ? 0.1 : 0.13, 0.025, 5, 12), TYRE, { x, y: x > 0 ? 0.1 : 0.13, z }));
    }
  }
  frame.push(tube([-0.62, 1.0, -0.26], [-0.62, 1.0, 0.26], 0.02, PLASTIC));
  return { fabric: merge(fabric), frame: merge(frame) };
}

/** Regenschirm: offenes Dach (Farbe je Schirm) mit Stock; Ursprung am Griff. */
export function umbrellaModel(): BufferGeometry {
  return merge([
    // Kuppel statt Kegel: flache Halbkugel mit offenem Rand.
    part(new SphereGeometry(0.56, 12, 4, 0, Math.PI * 2, 0, Math.PI * 0.4), WHITE, { y: 0.62, sy: 0.75 }),
    part(new SphereGeometry(0.02, 4, 3), PLASTIC, { y: 1.05 }),
    tube([0, 0], [0, 0.9], 0.011, 0x3a3530),
  ]);
}

/** Gitarre (Westerngitarre) für den Straßenmusiker; Ursprung in der Mitte des Korpus, Hals nach +X. */
export function guitarModel(): BufferGeometry {
  const wood = 0x9a6233;
  return merge([
    part(new SphereGeometry(0.2, 12, 8), wood, { x: -0.08, sy: 1, sz: 0.3 }),
    part(new SphereGeometry(0.15, 12, 8), wood, { x: 0.16, sz: 0.3 }),
    part(new CylinderGeometry(0.05, 0.05, 0.02, 10), 0x1a120c, { x: 0.08, z: 0.06, rx: Math.PI / 2 }),
    part(profile(rect(0.25, -0.025, 0.82, 0.025), 0.05, 0.01), 0x3a2516),
    part(profile(rect(0.82, -0.04, 0.98, 0.04), 0.05, 0.01), 0x2a1a10),
  ]);
}

/** Offener Gitarrenkoffer auf dem Boden (für Münzen). */
export function guitarCaseModel(): BufferGeometry {
  const outline: [number, number][] = [
    [-0.55, -0.2],
    [0.25, -0.15],
    [0.55, -0.1],
    [0.55, 0.1],
    [0.25, 0.15],
    [-0.55, 0.2],
  ];
  const base = new ExtrudeGeometry(new Shape(outline.map(([x, y]) => new Vector2(x, y))), {
    depth: 0.1,
    bevelEnabled: true,
    bevelSize: 0.02,
    bevelThickness: 0.02,
    bevelSegments: 1,
  });
  return merge([
    part(base, 0x1d1d20, { rx: -Math.PI / 2 }),
    part(new SphereGeometry(0.1, 8, 4), 0x7a1f2a, { x: -0.1, y: 0.11, sy: 0.15, sx: 3, sz: 1.5 }),
  ]);
}

// ------------------------------------------------------------------------------------------------ Tiere

/** Hund in vier Teilen (je ein Netz für alle Hunde): Rumpf, Kopf (Gelenk am Hals), Schwanz, Bein (Gelenk an der Hüfte). */
export function dogModel(): { body: BufferGeometry; head: BufferGeometry; tail: BufferGeometry; leg: BufferGeometry } {
  const coat = WHITE;
  const body = merge([
    part(new CapsuleGeometry(0.12, 0.36, 4, 10), coat, { y: 0, rz: Math.PI / 2, sz: 0.9 }),
    part(new SphereGeometry(0.13, 10, 8), coat, { x: 0.17, y: 0.02, sz: 0.85 }),
  ]);
  const head = merge([
    part(new SphereGeometry(0.1, 10, 8), coat, { x: 0.07, y: 0.08 }),
    part(new CapsuleGeometry(0.045, 0.09, 3, 8), coat, { x: 0.17, y: 0.05, rz: Math.PI / 2 }),
    part(new SphereGeometry(0.025, 6, 4), 0x141414, { x: 0.245, y: 0.06 }),
    part(new SphereGeometry(0.015, 5, 4), 0x141414, { x: 0.14, y: 0.12, z: 0.06 }),
    part(new SphereGeometry(0.015, 5, 4), 0x141414, { x: 0.14, y: 0.12, z: -0.06 }),
    part(new ConeGeometry(0.04, 0.09, 6), 0x5a4a3a, { x: 0.04, y: 0.17, z: 0.06, rx: 0.3 }),
    part(new ConeGeometry(0.04, 0.09, 6), 0x5a4a3a, { x: 0.04, y: 0.17, z: -0.06, rx: -0.3 }),
  ]);
  const tail = part(new ConeGeometry(0.025, 0.24, 6), coat, { y: 0.12 });
  const leg = merge([
    part(new CapsuleGeometry(0.032, 0.26, 3, 6), coat, { y: -0.16 }),
    part(new SphereGeometry(0.036, 6, 4), 0x3a332c, { y: -0.31, x: 0.015, sx: 1.4, sy: 0.7 }),
  ]);
  return { body, head, tail, leg };
}

/** Taube: Rumpf mit Schwanz und Beinchen, Kopf mit Schnabel und schillerndem Hals (Gelenk am Hals), Flügel (Gelenk an der Schulter, nach +Z). */
export function pigeonModel(): { body: BufferGeometry; head: BufferGeometry; wing: BufferGeometry } {
  const grey = 0xa7abb3;
  const body = merge([
    part(new SphereGeometry(0.075, 10, 7), grey, { y: 0.12, sx: 1.55, sy: 0.95 }),
    part(new ConeGeometry(0.05, 0.14, 6), 0x5d6168, { x: -0.15, y: 0.12, rz: Math.PI / 2, sy: 1, sz: 0.4 }),
    part(new SphereGeometry(0.05, 8, 5), 0x6f7d78, { x: 0.08, y: 0.15, sz: 0.85 }),
    tube([0.01, 0.07, 0.025], [0.015, 0, 0.025], 0.007, 0xc76b6b, 4),
    tube([0.01, 0.07, -0.025], [0.015, 0, -0.025], 0.007, 0xc76b6b, 4),
  ]);
  const head = merge([
    part(new SphereGeometry(0.04, 8, 6), 0x8a8f99, { x: 0.02, y: 0.03 }),
    part(new ConeGeometry(0.012, 0.035, 5), 0x2b2b2b, { x: 0.068, y: 0.025, rz: -Math.PI / 2 }),
    part(new SphereGeometry(0.008, 4, 3), 0xd86a2a, { x: 0.045, y: 0.045, z: 0.025 }),
    part(new SphereGeometry(0.008, 4, 3), 0xd86a2a, { x: 0.045, y: 0.045, z: -0.025 }),
  ]);
  const wing = merge([
    part(new SphereGeometry(0.08, 8, 5), 0x989ca5, { x: -0.04, z: 0.07, sx: 1.5, sy: 0.14, sz: 0.85 }),
    part(new SphereGeometry(0.05, 6, 4), 0x4e5259, { x: -0.13, z: 0.07, sx: 1.4, sy: 0.12, sz: 0.9 }),
  ]);
  return { body, head, wing };
}

// ------------------------------------------------------------------------------------------------ Stadtbahn

export interface TramSectionModel {
  /** Lack, Türen, Dach, Stromabnehmer (Eckenfarben). */
  body: BufferGeometry;
  /** Fensterband (leuchtet nachts von innen). */
  windows: BufferGeometry;
  /** Scheinwerfer und Zielanzeige (leuchten). */
  lamps: BufferGeometry;
}

/** Länge eines Wagenteils der Stadtbahn (Meter) und Abstand der Teile. */
export const TRAM_SECTION = 14.4;
export const TRAM_GAP = 0.7;
export const TRAM_WIDTH = 2.4;

const TRAM_RED = 0xc8202a;
const TRAM_WHITE = 0xeeeeea;

/**
 * Ein Wagenteil, Kopf nach +X (head = Führerstand mit schräger Front). Rot-Weiß ohne Schriftzug oder Zeichen eines
 * echten Unternehmens; die Zielanzeige zeigt nur ein leuchtendes Band.
 */
export function tramSectionModel(head: boolean, tail: 'head' | 'tail'): TramSectionModel {
  const half = TRAM_SECTION / 2;
  const w = TRAM_WIDTH;
  const outline: [number, number][] = head
    ? [
        [-half, 0.38],
        [half - 0.15, 0.38],
        [half + 0.1, 0.8],
        [half + 0.02, 2.3],
        [half - 0.45, 3.12],
        [half - 0.8, 3.25],
        [-half + 0.12, 3.25],
        [-half, 3.12],
      ]
    : [
        [-half, 0.38],
        [half, 0.38],
        [half, 3.12],
        [half - 0.12, 3.25],
        [-half + 0.12, 3.25],
        [-half, 3.12],
      ];
  const body: BufferGeometry[] = [
    part(profile(clipProfile(outline, 1.02, 'below'), w, 0.1), TRAM_RED),
    part(profile(clipProfile(outline, 1.02, 'above'), w, 0.1), TRAM_WHITE),
    // Roter Streifen unter dem Dach.
    part(profile(clipProfile(clipProfile(outline, 2.62, 'above'), 2.78, 'below'), w + 0.02, 0.06), TRAM_RED),
    // Dach mit Aufbauten.
    part(profile(rect(-half + 0.6, 3.2, half - 1.2, 3.42), w - 0.5, 0.08), 0x8d9196),
    part(profile(rect(-2.2, 3.4, 1.6, 3.75), 1.4, 0.1), 0x9da1a6),
  ];
  // Türen: dunkle Felder, etwas vor der Wand.
  for (const x of [-half + 2.2, half - 3.6]) {
    body.push(part(profile(rect(x - 0.65, 0.5, x + 0.65, 2.42), w + 0.05, 0.02), 0x2b3036));
    body.push(part(profile(rect(x - 0.02, 0.5, x + 0.02, 2.42), w + 0.07, 0), 0x8d9196));
  }
  if (head) {
    // Stromabnehmer (Scherenform) auf dem Dach.
    const base = [0.2, 3.75];
    const knee = [-0.45, 4.85];
    const top = [0.1, 5.72];
    for (const z of [-0.3, 0.3]) {
      body.push(tube([base[0], base[1], z], [knee[0], knee[1], z], 0.025, 0x3a3d42));
      body.push(tube([knee[0], knee[1], z], [top[0], top[1], z], 0.02, 0x3a3d42));
    }
    body.push(tube([top[0], top[1], -0.65], [top[0], top[1], 0.65], 0.03, 0x2a2c30));
  } else {
    // Faltenbalg zum nächsten Teil.
    body.push(part(profile(rect(half, 0.6, half + TRAM_GAP, 3.0), w - 0.3, 0.05), 0x2b2d31));
  }
  // Fensterband (inkl. Frontscheibe), etwas breiter als der Wagen.
  const band = clipProfile(clipProfile(outline, 1.32, 'above'), 2.45, 'below').map(([x, y]): [number, number] => [
    Math.max(-half + 0.35, x),
    y,
  ]);
  // Die Rundung der Karosserie reicht 0,1 m über den Umriss hinaus, das Fensterband etwas weiter (Frontscheibe).
  const windows = [part(profile(band, w + 0.03, 0.04, 0.13), WHITE)];
  const lamps: BufferGeometry[] = [];
  if (head) {
    const color = tail === 'tail' ? TAIL : HEAD;
    for (const z of [-0.85, 0.85]) {
      lamps.push(part(new SphereGeometry(0.11, 8, 5), color, { x: half + 0.08, y: 0.95, z, sx: 0.4, sz: 1.3 }));
    }
    // Zielanzeige: leuchtendes Band über der Frontscheibe.
    lamps.push(part(profile(rect(half - 0.42, 2.55, half - 0.18, 2.78), 1.4, 0.02), 0xffa53a, { x: 0.02 }));
  }
  return { body: merge(body), windows: merge(windows), lamps: merge(lamps) };
}
