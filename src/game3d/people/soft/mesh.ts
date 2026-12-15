// Baukasten der weichen Figuren: Punkte mit Farbe, Knochen-Gewichten und Oberfläche (Rauheit, Leuchten bei Nacht),
// daraus runde Röhren (`loft`), Kugeln und Kappen. Jedes Teil bekommt glatte Normalen für sich (`part`), zwischen den
// Teilen bleibt die Kante hart (ein Ärmelsaum, ein Schuh am Bein). Maße in Pixeln des Bogens (1/64 m) wie das Skelett;
// `geometry()` rechnet in Meter um. Ohne Browser baubar (Tests).

import { BufferGeometry, Float32BufferAttribute, Uint16BufferAttribute, Uint32BufferAttribute } from 'three';
import { FIGURE_DENSITY } from '../sheet';

export type Vec3 = [number, number, number];

/** Knochen und ihr Anteil (Summe 1). Höchstens vier. */
export type Weights = ReadonlyArray<readonly [number, number]>;

/** Oberfläche eines Punktes: Rauheit (0 glänzt, 1 matt) und wie stark er nachts mitleuchtet (Haut 1, Stoff 0). */
export interface Surface {
  rough: number;
  glow: number;
}

export const SKIN_SURFACE: Surface = { rough: 0.62, glow: 1 };
export const CLOTH_SURFACE: Surface = { rough: 0.88, glow: 0 };

/** sRGB (0xRRGGBB) nach linear, wie three.js Farben pro Punkt erwartet. */
export function linear(hex: number): Vec3 {
  const ch = (v: number): number => {
    const c = v / 255;
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  };
  return [ch((hex >> 16) & 255), ch((hex >> 8) & 255), ch(hex & 255)];
}

/** Mischt zwei Farben (sRGB), t = 0 gibt a, t = 1 gibt b. */
export function mixHex(a: number, b: number, t: number): number {
  const c = (shift: number): number => {
    const x = (a >> shift) & 255;
    const y = (b >> shift) & 255;
    return Math.round(x + (y - x) * t) & 255;
  };
  return (c(16) << 16) | (c(8) << 8) | c(0);
}

/** Heller (f > 1) oder dunkler (f < 1). */
export function shadeHex(hex: number, f: number): number {
  const c = (shift: number): number => Math.max(0, Math.min(255, Math.round(((hex >> shift) & 255) * f)));
  return (c(16) << 16) | (c(8) << 8) | c(0);
}

/** Ein Ring einer Röhre: Mitte, zwei Achsen quer zur Röhre und ihre Halbmesser. */
export interface Ring {
  c: Vec3;
  /** Erste Querachse (Einheitsvektor) und Halbmesser entlang ihr. */
  u: Vec3;
  ru: number;
  /** Zweite Querachse und Halbmesser. */
  v: Vec3;
  rv: number;
  weights: Weights;
  /** Farbe am Winkel a (0 = Richtung u, π/2 = Richtung v), sRGB. */
  color: number | ((a: number) => number);
  surface?: Surface | ((a: number) => Surface);
  /** Querschnitt: 2 = Ellipse, größer = eckiger (Superellipse). */
  power?: number;
  /** Verschiebt einzelne Punkte nach außen (Pixel) je nach Winkel, z.B. für Falten oder eine Brust. */
  bulge?: (a: number) => number;
  /** Lage dieses Rings in der Faust (Morph-Ziel „Faust“): Mitte und Halbmesser; die Punkte folgen mit dem Unterschied. */
  fist?: { c: Vec3; ru?: number; rv?: number };
}

export interface LoftOptions {
  /** Punkte rund um die Röhre. */
  segments: number;
  /** Enden schließen (ein Punkt in der Mitte). */
  capStart?: boolean;
  capEnd?: boolean;
  /** Teilstück des Umfangs (Winkel von, bis); sonst ganz herum. Offene Röhren sind nicht geschlossen. */
  arc?: readonly [number, number];
}

const sub = (a: Vec3, b: Vec3): Vec3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const cross = (a: Vec3, b: Vec3): Vec3 => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];

/** Vorzeichenbehaftete Potenz für Superellipsen. */
const spow = (v: number, p: number): number => Math.sign(v) * Math.abs(v) ** p;

export const X: Vec3 = [1, 0, 0];
export const Y: Vec3 = [0, 1, 0];
export const Z: Vec3 = [0, 0, 1];

export class SoftMesh {
  readonly position: number[] = [];
  readonly color: number[] = [];
  readonly uv: number[] = [];
  readonly surface: number[] = [];
  readonly skinIndex: number[] = [];
  readonly skinWeight: number[] = [];
  readonly normal: number[] = [];
  /** Morph-Ziel „Faust“ je Punkt (relative Verschiebung in Pixeln); nur die Finger bewegen sich. */
  readonly fist: number[] = [];
  readonly index: number[] = [];
  /** Wo jeder Punkt im Gesicht liegt (für Morph-Ziele); nur im Kopf-Netz benutzt. */
  readonly tags: Array<{ theta: number; phi: number; skin: number } | null> = [];
  private partStart = 0;
  private partIndex = 0;
  /** Bildkoordinate für alle Punkte ohne eigene (zeigt auf ein weißes Feld der Kopf-Textur). */
  plainUv: readonly [number, number] = [0.996, 0.996];

  /** Detailstufe: 1 = nah, kleiner = weniger Teilungen rundherum (für Figuren in der Ferne). */
  constructor(readonly detail = 1) {}

  /** Teilungen rundherum für diese Stufe (gerade, mindestens `min`). */
  segs(n: number, min = 4): number {
    if (this.detail >= 1) return n;
    return Math.max(min, Math.round((n * this.detail) / 2) * 2);
  }

  get count(): number {
    return this.position.length / 3;
  }

  get triangles(): number {
    return this.index.length / 3;
  }

  vertex(
    p: Vec3,
    color: number,
    weights: Weights,
    surface: Surface = CLOTH_SURFACE,
    uv?: readonly [number, number],
    tag: { theta: number; phi: number; skin: number } | null = null,
  ): number {
    this.position.push(p[0], p[1], p[2]);
    const lin = linear(color);
    this.color.push(lin[0], lin[1], lin[2]);
    this.uv.push(uv ? uv[0] : this.plainUv[0], uv ? uv[1] : this.plainUv[1]);
    this.surface.push(surface.rough, surface.glow);
    const ids = [0, 0, 0, 0];
    const ws = [0, 0, 0, 0];
    let total = 0;
    weights.slice(0, 4).forEach(([bone, w], i) => {
      ids[i] = bone;
      ws[i] = w;
      total += w;
    });
    for (let i = 0; i < 4; i++) ws[i] = total > 0 ? ws[i] / total : i === 0 ? 1 : 0;
    this.skinIndex.push(...ids);
    this.skinWeight.push(...ws);
    this.normal.push(0, 0, 0);
    this.fist.push(0, 0, 0);
    this.tags.push(tag);
    return this.count - 1;
  }

  tri(a: number, b: number, c: number): void {
    this.index.push(a, b, c);
  }

  quad(a: number, b: number, c: number, d: number): void {
    this.index.push(a, b, c, a, c, d);
  }

  /** Beginnt ein neues Teil: Normalen werden nur innerhalb eines Teils geglättet. */
  part(): void {
    this.finishPart();
    this.partStart = this.count;
    this.partIndex = this.index.length;
  }

  /** Glatte Normalen für das laufende Teil (Flächen gewichtet). */
  private finishPart(): void {
    const { position: p, normal: n, index } = this;
    for (let t = this.partIndex; t < index.length; t += 3) {
      const [a, b, c] = [index[t], index[t + 1], index[t + 2]];
      if (a < this.partStart) continue;
      const pa: Vec3 = [p[a * 3], p[a * 3 + 1], p[a * 3 + 2]];
      const pb: Vec3 = [p[b * 3], p[b * 3 + 1], p[b * 3 + 2]];
      const pc: Vec3 = [p[c * 3], p[c * 3 + 1], p[c * 3 + 2]];
      const f = cross(sub(pb, pa), sub(pc, pa));
      for (const v of [a, b, c]) {
        n[v * 3] += f[0];
        n[v * 3 + 1] += f[1];
        n[v * 3 + 2] += f[2];
      }
    }
    for (let v = this.partStart; v < this.count; v++) {
      const len = Math.hypot(n[v * 3], n[v * 3 + 1], n[v * 3 + 2]) || 1;
      n[v * 3] /= len;
      n[v * 3 + 1] /= len;
      n[v * 3 + 2] /= len;
    }
    this.partStart = this.count;
    this.partIndex = this.index.length;
  }

  /** Röhre durch Ringe. Liefert die Nummern der Punkte je Ring (für Anschlüsse). */
  loft(allRings: readonly Ring[], options: LoftOptions): number[][] {
    this.part();
    // Ferne Stufe: jeder zweite Ring reicht (Anfang und Ende bleiben).
    const rings =
      this.detail < 0.6 && allRings.length > 4
        ? allRings.filter((_, i) => i % 2 === 0 || i === allRings.length - 1)
        : allRings;
    const segments = this.segs(options.segments);
    const arc = options.arc;
    const closed = !arc;
    const count = closed ? segments : segments + 1;
    const ids: number[][] = [];
    for (const ring of rings) {
      const row: number[] = [];
      const power = ring.power ?? 2;
      const e = 2 / power;
      for (let s = 0; s < count; s++) {
        const a = arc ? arc[0] + ((arc[1] - arc[0]) * s) / segments : (s / segments) * Math.PI * 2;
        const ca = spow(Math.cos(a), e);
        const sa = spow(Math.sin(a), e);
        const extra = ring.bulge ? ring.bulge(a) : 0;
        // Auswölbung entlang der Richtung vom Mittelpunkt (näherungsweise die Normale).
        const dir = Math.hypot(ca, sa) || 1;
        const ru = ring.ru + (extra * ca) / dir;
        const rv = ring.rv + (extra * sa) / dir;
        const p: Vec3 = [
          ring.c[0] + ring.u[0] * ru * ca + ring.v[0] * rv * sa,
          ring.c[1] + ring.u[1] * ru * ca + ring.v[1] * rv * sa,
          ring.c[2] + ring.u[2] * ru * ca + ring.v[2] * rv * sa,
        ];
        const color = typeof ring.color === 'function' ? ring.color(a) : ring.color;
        const surface = typeof ring.surface === 'function' ? ring.surface(a) : ring.surface;
        const id = this.vertex(p, color, ring.weights, surface);
        if (ring.fist) {
          const f = ring.fist;
          const fu = f.ru ?? ring.ru;
          const fv = f.rv ?? ring.rv;
          const fp: Vec3 = [
            f.c[0] + ring.u[0] * fu * ca + ring.v[0] * fv * sa,
            f.c[1] + ring.u[1] * fu * ca + ring.v[1] * fv * sa,
            f.c[2] + ring.u[2] * fu * ca + ring.v[2] * fv * sa,
          ];
          this.fist[id * 3] = fp[0] - p[0];
          this.fist[id * 3 + 1] = fp[1] - p[1];
          this.fist[id * 3 + 2] = fp[2] - p[2];
        }
        row.push(id);
      }
      ids.push(row);
    }
    // Die Ringe laufen so, dass die Flächen nach außen zeigen, wenn u × v in Richtung der Röhre zeigt.
    for (let r = 0; r + 1 < ids.length; r++) {
      for (let s = 0; s < segments; s++) {
        const s1 = closed ? (s + 1) % segments : s + 1;
        this.quad(ids[r][s], ids[r][s1], ids[r + 1][s1], ids[r + 1][s]);
      }
    }
    const cap = (row: number[], ring: Ring, flip: boolean): void => {
      const color = typeof ring.color === 'function' ? ring.color(0) : ring.color;
      const surface = typeof ring.surface === 'function' ? ring.surface(0) : ring.surface;
      const center = this.vertex(ring.c, color, ring.weights, surface);
      if (ring.fist) {
        this.fist[center * 3] = ring.fist.c[0] - ring.c[0];
        this.fist[center * 3 + 1] = ring.fist.c[1] - ring.c[1];
        this.fist[center * 3 + 2] = ring.fist.c[2] - ring.c[2];
      }
      for (let s = 0; s < segments; s++) {
        const s1 = closed ? (s + 1) % segments : s + 1;
        if (flip) this.tri(center, row[s1], row[s]);
        else this.tri(center, row[s], row[s1]);
      }
    };
    // Der Anfang zeigt gegen die Röhre, das Ende mit ihr.
    if (options.capStart && rings.length > 0) cap(ids[0], rings[0], true);
    if (options.capEnd && rings.length > 1) cap(ids[ids.length - 1], rings[rings.length - 1], false);
    this.part();
    return ids;
  }

  /** Ellipsoid um `c` mit Halbachsen entlang X, Y, Z (vor dem Drehen); `rot` dreht die Achsen. */
  ellipsoid(
    c: Vec3,
    r: Vec3,
    weights: Weights,
    color: number | ((p: Vec3, n: Vec3) => number),
    surface: Surface = CLOTH_SURFACE,
    detail: readonly [number, number] = [12, 8],
    axes: readonly [Vec3, Vec3, Vec3] = [X, Y, Z],
    shape?: (n: Vec3) => number,
  ): void {
    this.part();
    const around = this.segs(detail[0], 6);
    const rows = this.segs(detail[1], 4);
    const ids: number[][] = [];
    for (let j = 0; j <= rows; j++) {
      const phi = -Math.PI / 2 + (Math.PI * j) / rows;
      const row: number[] = [];
      for (let i = 0; i < around; i++) {
        const th = (i / around) * Math.PI * 2;
        const n: Vec3 = [Math.cos(phi) * Math.sin(th), Math.sin(phi), Math.cos(phi) * Math.cos(th)];
        const k = shape ? shape(n) : 1;
        const lx = n[0] * r[0] * k;
        const ly = n[1] * r[1] * k;
        const lz = n[2] * r[2] * k;
        const p: Vec3 = [
          c[0] + axes[0][0] * lx + axes[1][0] * ly + axes[2][0] * lz,
          c[1] + axes[0][1] * lx + axes[1][1] * ly + axes[2][1] * lz,
          c[2] + axes[0][2] * lx + axes[1][2] * ly + axes[2][2] * lz,
        ];
        const col = typeof color === 'function' ? color(p, n) : color;
        row.push(this.vertex(p, col, weights, surface));
      }
      ids.push(row);
    }
    for (let j = 0; j < rows; j++) {
      for (let i = 0; i < around; i++) {
        const i1 = (i + 1) % around;
        this.quad(ids[j][i], ids[j][i1], ids[j + 1][i1], ids[j + 1][i]);
      }
    }
    this.part();
  }

  /** Kleiner Quader mit abgeschrägten Kanten (für Knöpfe, Abzeichen, Schnallen): ein Ellipsoid mit eckiger Form. */
  roundBox(
    c: Vec3,
    size: Vec3,
    weights: Weights,
    color: number,
    surface?: Surface,
    axes?: readonly [Vec3, Vec3, Vec3],
    detail: readonly [number, number] = [12, 8],
  ): void {
    const squircle = (n: Vec3): number => {
      // Superellipsoid: Richtung auf eine Form zwischen Kugel und Quader strecken.
      const q = (Math.abs(n[0]) ** 6 + Math.abs(n[1]) ** 6 + Math.abs(n[2]) ** 6) ** (1 / 6);
      return 1 / q;
    };
    this.ellipsoid(c, [size[0] / 2, size[1] / 2, size[2] / 2], weights, color, surface, detail, axes, squircle);
  }

  /** Runde Röhre entlang eines Pfades (Kette, Brillengestell, Riemen, Zigarette); `closed` schließt eine Schleife. */
  tube(
    points: readonly Vec3[],
    radius: number | ((t: number) => number),
    weights: Weights | ((t: number) => Weights),
    color: number | ((t: number) => number),
    surface: Surface = CLOTH_SURFACE,
    segments = 8,
    closed = false,
  ): void {
    const n = points.length;
    // Querachsen mitführen (ohne Sprung), damit sich die Röhre in Kurven nicht verdreht.
    let lastU: Vec3 | null = null;
    const rings: Ring[] = points.map((c, i) => {
      const prev = points[closed ? (i - 1 + n) % n : Math.max(0, i - 1)];
      const next = points[closed ? (i + 1) % n : Math.min(n - 1, i + 1)];
      const d = sub(next, prev);
      const dl = Math.hypot(...d) || 1;
      const dir: Vec3 = [d[0] / dl, d[1] / dl, d[2] / dl];
      let u: Vec3;
      if (lastU) {
        const k = lastU[0] * dir[0] + lastU[1] * dir[1] + lastU[2] * dir[2];
        u = [lastU[0] - dir[0] * k, lastU[1] - dir[1] * k, lastU[2] - dir[2] * k];
        const ul = Math.hypot(...u) || 1;
        u = [u[0] / ul, u[1] / ul, u[2] / ul];
      } else {
        u = frame(dir)[0];
      }
      lastU = u;
      const v = cross(dir, u);
      const t = n > 1 ? i / (n - 1) : 0;
      const r = typeof radius === 'function' ? radius(t) : radius;
      return {
        c,
        u,
        ru: r,
        v,
        rv: r,
        weights: typeof weights === 'function' ? weights(t) : weights,
        color: typeof color === 'function' ? color(t) : color,
        surface,
      };
    });
    if (closed) rings.push(rings[0]);
    this.loft(rings, { segments, capStart: !closed, capEnd: !closed });
  }

  /** Alles als Netz in Metern. */
  geometry(): BufferGeometry {
    this.finishPart();
    const scale = 1 / FIGURE_DENSITY;
    const geometry = new BufferGeometry();
    geometry.setAttribute(
      'position',
      new Float32BufferAttribute(
        this.position.map((v) => v * scale),
        3,
      ),
    );
    geometry.setAttribute('normal', new Float32BufferAttribute(this.normal, 3));
    geometry.setAttribute('color', new Float32BufferAttribute(this.color, 3));
    geometry.setAttribute('uv', new Float32BufferAttribute(this.uv, 2));
    geometry.setAttribute('surface', new Float32BufferAttribute(this.surface, 2));
    geometry.setAttribute('skinIndex', new Uint16BufferAttribute(this.skinIndex, 4));
    geometry.setAttribute('skinWeight', new Float32BufferAttribute(this.skinWeight, 4));
    geometry.setIndex(this.count > 65535 ? new Uint32BufferAttribute(this.index, 1) : this.index);
    return geometry;
  }
}

/** Querachsen für eine Röhre entlang `dir` (normiert): u zeigt möglichst zur Seite (X), v nach vorn/oben. */
export function frame(dir: Vec3): [Vec3, Vec3] {
  const len = Math.hypot(...dir) || 1;
  const d: Vec3 = [dir[0] / len, dir[1] / len, dir[2] / len];
  const ref: Vec3 = Math.abs(d[0]) > 0.9 ? Z : X;
  // v = d × ref, u = v × d: u liegt nahe ref, beide senkrecht zu d.
  let v = cross(d, ref);
  const lv = Math.hypot(...v) || 1;
  v = [v[0] / lv, v[1] / lv, v[2] / lv];
  const u = cross(v, d);
  return [u, v];
}
