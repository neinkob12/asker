// Das Feld des Rasens: Wo ist die Wiese saftig, wo trocken, wo ist Erde, wo läuft ein Trampelpfad? Dieselbe Rechnung
// steht zweimal da, in TypeScript (beim Setzen der Halme: auf kahler Erde wächst nichts) und in GLSL (Farbe des Bodens
// und der Halme): Beide nehmen ganzzahlige Hashes statt `sin`-Tricks, darum stimmen CPU und Grafikkarte überein, und die
// Halme stehen genau dort, wo der Boden grün ist. Alle Längen in Metern, Koordinaten der Szene (X Osten, Z Süden).

import { Vector4 } from 'three';

/** Höchstzahl der Trampelpfade (Strecken) im Shader. */
export const MAX_PATHS = 24;

function hash(x: number, y: number): number {
  let h = (Math.imul(x, 374761393) + Math.imul(y, 668265263)) >>> 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177) >>> 0;
  return (h ^ (h >>> 16)) >>> 0;
}

const rand = (x: number, y: number) => (hash(x, y) & 0xffffff) / 16777216;
const smooth = (a: number, b: number, v: number) => {
  const t = Math.min(1, Math.max(0, (v - a) / (b - a)));
  return t * t * (3 - 2 * t);
};

/** Wertrauschen (0..1), glatt. */
export function lawnValue(x: number, y: number): number {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  let fx = x - ix;
  let fy = y - iy;
  fx = fx * fx * (3 - 2 * fx);
  fy = fy * fy * (3 - 2 * fy);
  const a = rand(ix, iy);
  const b = rand(ix + 1, iy);
  const c = rand(ix, iy + 1);
  const d = rand(ix + 1, iy + 1);
  return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
}

/** Drei Lagen Rauschen übereinander (0..1). */
export function lawnFbm(x: number, y: number): number {
  return (
    lawnValue(x, y) * 0.55 +
    lawnValue(x * 2.03 + 7.1, y * 2.03 + 3.3) * 0.3 +
    lawnValue(x * 4.1 + 1.9, y * 4.1 + 9.7) * 0.15
  );
}

/** Trockene, ausgebleichte Stellen (0 saftig, 1 gelblich-trocken), Flecken von zehn, zwölf Metern. */
export function lawnDry(x: number, y: number): number {
  return smooth(0.4, 0.68, lawnFbm(x * 0.085 + 41, y * 0.085 + 7));
}

/** Kleine dunkle, saftige Flecken (Schatten, feuchte Stellen), drei Meter groß (0..1). */
export function lawnLush(x: number, y: number): number {
  return smooth(0.45, 0.7, lawnFbm(x * 0.33 + 5, y * 0.33 + 19));
}

/** Kahle Erde: Flecken von etwa zwei Metern, vor allem in trockenen Zonen, nie mehr als jede zehnte Stelle. */
export function lawnBare(x: number, y: number): number {
  const spot = smooth(0.66, 0.8, lawnFbm(x * 0.42 + 13, y * 0.42 + 29));
  return spot * (0.35 + 0.65 * lawnDry(x, y));
}

/** Ein Trampelpfad: Strecke von (ax, az) nach (bx, bz) und Breite. */
export interface LawnPath {
  ax: number;
  az: number;
  bx: number;
  bz: number;
  width: number;
}

let paths: LawnPath[] = [];
/** Die Pfade für den Shader: je Strecke ein Vektor (ax, az, bx, bz) und eine Breite. */
export const lawnUniforms = {
  uPaths: { value: Array.from({ length: MAX_PATHS }, () => new Vector4()) },
  uPathWidth: { value: new Array<number>(MAX_PATHS).fill(0) },
  uPathCount: { value: 0 },
};

/** Setzt die Trampelpfade (Szene-Koordinaten); mehr als MAX_PATHS werden abgeschnitten. */
export function setLawnPaths(list: readonly LawnPath[]): void {
  paths = list.slice(0, MAX_PATHS);
  lawnUniforms.uPathCount.value = paths.length;
  paths.forEach((p, i) => {
    lawnUniforms.uPaths.value[i].set(p.ax, p.az, p.bx, p.bz);
    lawnUniforms.uPathWidth.value[i] = p.width;
  });
}

export function getLawnPaths(): readonly LawnPath[] {
  return paths;
}

/** Wie stark ein Trampelpfad an einer Stelle den Rasen wegtritt (0 kein Pfad, 1 Mitte), mit ausgefranstem Rand. */
export function lawnPath(x: number, y: number): number {
  let best = 0;
  const frayed = (lawnValue(x * 3.1 + 2, y * 3.1 + 8) - 0.5) * 0.5;
  for (const p of paths) {
    const dx = p.bx - p.ax;
    const dz = p.bz - p.az;
    const len2 = dx * dx + dz * dz || 1;
    const t = Math.min(1, Math.max(0, ((x - p.ax) * dx + (y - p.az) * dz) / len2));
    const d = Math.hypot(x - (p.ax + dx * t), y - (p.az + dz * t)) + frayed * p.width;
    best = Math.max(best, 1 - smooth(p.width * 0.3, p.width * 0.5, d));
  }
  return best;
}

/** Wie gut Gras hier wächst (1 voller Rasen, 0 Erde oder Pfad): Halme setzen nach dieser Zahl. */
export function lawnVitality(x: number, y: number): number {
  return 1 - Math.max(lawnBare(x, y) * 0.95, lawnPath(x, y));
}

/** Dasselbe Feld in GLSL (Vertex- und Fragment-Shader). Muss mit den Funktionen oben übereinstimmen. */
export const LAWN_GLSL = /* glsl */ `
  uniform vec4 uPaths[${MAX_PATHS}];
  uniform float uPathWidth[${MAX_PATHS}];
  uniform int uPathCount;
  float lawnRand(ivec2 p) {
    uint h = uint(p.x) * 374761393u + uint(p.y) * 668265263u;
    h = (h ^ (h >> 13u)) * 1274126177u;
    h = h ^ (h >> 16u);
    return float(h & 16777215u) / 16777216.0;
  }
  float lawnValue(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    ivec2 ii = ivec2(i);
    float a = lawnRand(ii);
    float b = lawnRand(ii + ivec2(1, 0));
    float c = lawnRand(ii + ivec2(0, 1));
    float d = lawnRand(ii + ivec2(1, 1));
    return a + (b - a) * f.x + (c - a) * f.y + (a - b - c + d) * f.x * f.y;
  }
  float lawnFbm(vec2 p) {
    return lawnValue(p) * 0.55 + lawnValue(p * 2.03 + vec2(7.1, 3.3)) * 0.3 + lawnValue(p * 4.1 + vec2(1.9, 9.7)) * 0.15;
  }
  float lawnDry(vec2 p) { return smoothstep(0.4, 0.68, lawnFbm(p * 0.085 + vec2(41.0, 7.0))); }
  float lawnLush(vec2 p) { return smoothstep(0.45, 0.7, lawnFbm(p * 0.33 + vec2(5.0, 19.0))); }
  float lawnBare(vec2 p) {
    float spot = smoothstep(0.66, 0.8, lawnFbm(p * 0.42 + vec2(13.0, 29.0)));
    return spot * (0.35 + 0.65 * lawnDry(p));
  }
  float lawnPath(vec2 p) {
    float best = 0.0;
    float frayed = (lawnValue(p * 3.1 + vec2(2.0, 8.0)) - 0.5) * 0.5;
    for (int i = 0; i < ${MAX_PATHS}; i++) {
      if (i >= uPathCount) break;
      vec2 a = uPaths[i].xy;
      vec2 ab = uPaths[i].zw - a;
      float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
      float d = length(p - (a + ab * t)) + frayed * uPathWidth[i];
      best = max(best, 1.0 - smoothstep(uPathWidth[i] * 0.3, uPathWidth[i] * 0.5, d));
    }
    return best;
  }
`;
