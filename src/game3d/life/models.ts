// Kleine Modelle für das Straßenleben, aus dem Code: Schirm, Hund, Taube, Gitarre, dazu die Bausteine (`part`, `merge`,
// `profile`, `tube`) für Masten und Bahnsteige. Fahrzeuge (Autos, Taxi, Lieferwagen, Fahrrad, E-Roller, Stadtbahn,
// Kinderwagen) sind echte Modelle aus Blender: `world/vehicles.ts`, erzeugt von `tools/build-vehicles.py`. Jedes Modell
// ist entlang +X gebaut (vorn), Y oben, Z zur Seite; Füße bzw. Räder stehen auf y = 0.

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

// ------------------------------------------------------------------------------------------------ Farben

const WHITE = 0xffffff;
const PLASTIC = 0x2a2c30;

function rect(x0: number, y0: number, x1: number, y1: number): [number, number][] {
  return [
    [x0, y0],
    [x1, y0],
    [x1, y1],
    [x0, y1],
  ];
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

// ------------------------------------------------------------------------------------------------ Stadtbahn

/** Länge eines Wagenteils der Stadtbahn (Meter) und Abstand der Teile (passt zu `tools/build-vehicles.py`). */
export const TRAM_SECTION = 14.4;
export const TRAM_GAP = 0.7;
export const TRAM_WIDTH = 2.4;
