// Baukasten für Innenräume: Quader, Zylinder, Flächen und Gruppen in Raumkoordinaten (u, h, v, siehe plan.ts), dazu das
// Einbrennen des Lichts in die Ecken (jede Ecke bekommt Farbe × Licht der Lampen, Schatten gibt es nicht). Reine
// Rechnung ohne three.js: Heraus kommen Zahlenfelder, aus denen layer.ts die Netze baut.
//
// Das Raumsystem (u, h, v) ist rechtshändig gerechnet; beim Übertragen in die Welt (X = x, Z = −y) dreht sich die
// Händigkeit, layer.ts kehrt deshalb die Reihenfolge der Dreiecke um.

import { type TexName, texRect } from './texLayout';

export type V3 = readonly [number, number, number];
export type Rgb = readonly [number, number, number];

export interface Mat {
  /** Farbe in sRGB (Zahl 0xRRGGBB), wird mit dem Bild des Atlas multipliziert. */
  color: number;
  tex?: TexName;
  /** Selbstleuchtend: Faktor auf die Farbe, ohne Lampenlicht (über 1 blüht es nach). */
  glow?: number;
  /** Durchsichtig (Scheibe): landet im Glasnetz. */
  glass?: boolean;
}

export interface Lamp {
  at: V3;
  /** Farbe in sRGB. */
  color: number;
  intensity: number;
  range: number;
}

export interface AnimGroup {
  name: string;
  /** Welches Netz und welche Ecken (erste, Anzahl). */
  layer: 'solid' | 'glass';
  first: number;
  count: number;
  /** Drehpunkt in Raumkoordinaten. */
  pivot: V3;
  /** Drehachse: h senkrecht, u oder v waagerecht. */
  axis: 'h' | 'u' | 'v';
}

export interface BlinkGroup {
  name: string;
  first: number;
  count: number;
}

export interface Spot {
  role: string;
  u: number;
  v: number;
  /** Blickrichtung als Winkel in der u-v-Ebene: 0 = nach +v (ins Haus), π = zur Fassade. */
  facing: number;
}

export interface Collider {
  u0: number;
  v0: number;
  u1: number;
  v1: number;
}

/** Eine Ebene Ecken (alles ein Material im Netz). */
export class Layer {
  readonly pos: number[] = [];
  readonly nrm: number[] = [];
  readonly uv: number[] = [];
  /** Albedo (linear) und Leuchten je Ecke. */
  readonly albedo: number[] = [];
  readonly glow: number[] = [];
  readonly index: number[] = [];
  get count(): number {
    return this.pos.length / 3;
  }
}

const srgbToLinear = (hex: number): Rgb => [
  (((hex >> 16) & 255) / 255) ** 2.2,
  (((hex >> 8) & 255) / 255) ** 2.2,
  ((hex & 255) / 255) ** 2.2,
];

export interface BoxOptions {
  /** Drehung um die Senkrechte durch die Mitte des Quaders (Bogenmaß, in der u-v-Ebene). */
  yaw?: number;
  /** Seiten, die fehlen. */
  skip?: readonly ('top' | 'bottom' | 'u0' | 'u1' | 'v0' | 'v1')[];
  /** Eigenes Material für einzelne Seiten (Bild auf der Vorderseite). */
  faces?: Partial<Record<'top' | 'bottom' | 'u0' | 'u1' | 'v0' | 'v1', Mat>>;
}

export class RoomBuilder {
  readonly solid = new Layer();
  readonly glass = new Layer();
  readonly lamps: Lamp[] = [];
  readonly groups: AnimGroup[] = [];
  readonly blinks: BlinkGroup[] = [];
  readonly spots: Spot[] = [];
  readonly colliders: Collider[] = [];
  /** Umgebungslicht (sRGB) für Flächen ohne Lampe. */
  ambient: number = 0x3a3a40;

  constructor(
    readonly width: number,
    readonly depth: number,
    readonly height: number,
  ) {}

  // ------------------------------------------------------------------------------------------------ Grundformen

  private layerOf(mat: Mat): Layer {
    return mat.glass ? this.glass : this.solid;
  }

  /** Viereck gegen den Uhrzeigersinn von vorn gesehen (unten links, unten rechts, oben rechts, oben links). */
  quad(p0: V3, p1: V3, p2: V3, p3: V3, mat: Mat, uv?: readonly [number, number, number, number]): void {
    const layer = this.layerOf(mat);
    const ux = p1[0] - p0[0];
    const uh = p1[1] - p0[1];
    const uv_ = p1[2] - p0[2];
    const vx = p3[0] - p0[0];
    const vh = p3[1] - p0[1];
    const vv = p3[2] - p0[2];
    let nx = uh * vv - uv_ * vh;
    let nh = uv_ * vx - ux * vv;
    let nv = ux * vh - uh * vx;
    const len = Math.hypot(nx, nh, nv) || 1;
    nx /= len;
    nh /= len;
    nv /= len;
    const rect = texRect(mat.tex ?? 'plain');
    const [a0, b0, a1, b1] = uv ?? [rect.u0, rect.v0, rect.u1, rect.v1];
    const rgb = srgbToLinear(mat.color);
    const base = layer.count;
    const corners = [p0, p1, p2, p3];
    // Das Raumsystem spiegelt die Welt (siehe Kopf der Datei): Das Bild wird deshalb seitenverkehrt aufgelegt, damit es
    // von vorn gesehen richtig herum steht.
    const coords: [number, number][] = [
      [a1, b0],
      [a0, b0],
      [a0, b1],
      [a1, b1],
    ];
    for (let i = 0; i < 4; i++) {
      layer.pos.push(...corners[i]);
      layer.nrm.push(nx, nh, nv);
      layer.uv.push(...coords[i]);
      layer.albedo.push(...rgb);
      layer.glow.push(mat.glow ?? 0);
    }
    layer.index.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }

  /** Dreieck (für Dächer, Keile); Normale aus der Reihenfolge gegen den Uhrzeigersinn. */
  tri(p0: V3, p1: V3, p2: V3, mat: Mat): void {
    const layer = this.layerOf(mat);
    const ux = p1[0] - p0[0];
    const uh = p1[1] - p0[1];
    const uv_ = p1[2] - p0[2];
    const vx = p2[0] - p0[0];
    const vh = p2[1] - p0[1];
    const vv = p2[2] - p0[2];
    let nx = uh * vv - uv_ * vh;
    let nh = uv_ * vx - ux * vv;
    let nv = ux * vh - uh * vx;
    const len = Math.hypot(nx, nh, nv) || 1;
    nx /= len;
    nh /= len;
    nv /= len;
    const rect = texRect(mat.tex ?? 'plain');
    const rgb = srgbToLinear(mat.color);
    const base = layer.count;
    for (const p of [p0, p1, p2]) {
      layer.pos.push(...p);
      layer.nrm.push(nx, nh, nv);
      layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
      layer.albedo.push(...rgb);
      layer.glow.push(mat.glow ?? 0);
    }
    layer.index.push(base, base + 1, base + 2);
  }

  /** Quader mit Ecke (u0, h0, v0) und Größe (du, dh, dv). */
  box(
    u0: number,
    h0: number,
    v0: number,
    du: number,
    dh: number,
    dv: number,
    mat: Mat,
    options: BoxOptions = {},
  ): void {
    const yaw = options.yaw ?? 0;
    const cu = u0 + du / 2;
    const cv = v0 + dv / 2;
    const cos = Math.cos(yaw);
    const sin = Math.sin(yaw);
    const rot = (u: number, h: number, v: number): V3 =>
      yaw === 0 ? [u, h, v] : [cu + (u - cu) * cos - (v - cv) * sin, h, cv + (u - cu) * sin + (v - cv) * cos];
    const u1 = u0 + du;
    const h1 = h0 + dh;
    const v1 = v0 + dv;
    const skip = new Set(options.skip ?? []);
    const face = (name: 'top' | 'bottom' | 'u0' | 'u1' | 'v0' | 'v1') => options.faces?.[name] ?? mat;
    // Jede Seite: vier Ecken gegen den Uhrzeigersinn von außen.
    if (!skip.has('v0')) this.quad(rot(u1, h0, v0), rot(u0, h0, v0), rot(u0, h1, v0), rot(u1, h1, v0), face('v0'));
    if (!skip.has('v1')) this.quad(rot(u0, h0, v1), rot(u1, h0, v1), rot(u1, h1, v1), rot(u0, h1, v1), face('v1'));
    if (!skip.has('u0')) this.quad(rot(u0, h0, v0), rot(u0, h0, v1), rot(u0, h1, v1), rot(u0, h1, v0), face('u0'));
    if (!skip.has('u1')) this.quad(rot(u1, h0, v1), rot(u1, h0, v0), rot(u1, h1, v0), rot(u1, h1, v1), face('u1'));
    if (!skip.has('top')) this.quad(rot(u0, h1, v1), rot(u1, h1, v1), rot(u1, h1, v0), rot(u0, h1, v0), face('top'));
    if (!skip.has('bottom'))
      this.quad(rot(u0, h0, v0), rot(u1, h0, v0), rot(u1, h0, v1), rot(u0, h0, v1), face('bottom'));
  }

  /** Quader um seine Mitte (cu, cv) auf dem Boden h0. */
  boxC(
    cu: number,
    cv: number,
    h0: number,
    du: number,
    dh: number,
    dv: number,
    mat: Mat,
    options: BoxOptions = {},
  ): void {
    this.box(cu - du / 2, h0, cv - dv / 2, du, dh, dv, mat, options);
  }

  /** Senkrechter Zylinder oder Kegelstumpf (r1 = oben), Achse bei (cu, cv). */
  cyl(
    cu: number,
    cv: number,
    h0: number,
    dh: number,
    r0: number,
    mat: Mat,
    options: { r1?: number; segs?: number; caps?: boolean; alt?: number; flat?: boolean } = {},
  ): void {
    const segs = options.segs ?? 10;
    const r1 = options.r1 ?? r0;
    const layer = this.layerOf(mat);
    const rect = texRect(mat.tex ?? 'plain');
    const rgb = srgbToLinear(mat.color);
    const slope = (r0 - r1) / (dh || 1);
    // Mit alt abwechselnd zwei Farben und scharfen Kanten (Drehspieß); sonst glatt.
    if (options.alt !== undefined) {
      const rgbAlt = srgbToLinear(options.alt);
      for (let i = 0; i < segs; i++) {
        const a0 = (i / segs) * Math.PI * 2;
        const a1 = ((i + 1) / segs) * Math.PI * 2;
        const am = (a0 + a1) / 2;
        const n = Math.hypot(1, slope);
        const col = i % 2 ? rgbAlt : rgb;
        const base = layer.count;
        const pts: [number, number, number, number][] = [
          [cu + Math.cos(a0) * r0, h0, cv + Math.sin(a0) * r0, 0],
          [cu + Math.cos(a1) * r0, h0, cv + Math.sin(a1) * r0, 0],
          [cu + Math.cos(a1) * r1, h0 + dh, cv + Math.sin(a1) * r1, 1],
          [cu + Math.cos(a0) * r1, h0 + dh, cv + Math.sin(a0) * r1, 1],
        ];
        for (const p of pts) {
          layer.pos.push(p[0], p[1], p[2]);
          layer.nrm.push(Math.cos(am) / n, slope / n, Math.sin(am) / n);
          layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
          layer.albedo.push(...col);
          layer.glow.push(mat.glow ?? 0);
        }
        layer.index.push(base, base + 2, base + 1, base, base + 3, base + 2);
      }
      if (options.caps !== false) {
        for (const [h, r, up] of [
          [h0 + dh, r1, true],
          [h0, r0, false],
        ] as const) {
          const center = layer.count;
          layer.pos.push(cu, h, cv);
          layer.nrm.push(0, up ? 1 : -1, 0);
          layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
          layer.albedo.push(...rgb);
          layer.glow.push(mat.glow ?? 0);
          const first = layer.count;
          for (let i = 0; i <= segs; i++) {
            const a = (i / segs) * Math.PI * 2;
            layer.pos.push(cu + Math.cos(a) * r, h, cv + Math.sin(a) * r);
            layer.nrm.push(0, up ? 1 : -1, 0);
            layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
            layer.albedo.push(...rgb);
            layer.glow.push(mat.glow ?? 0);
          }
          for (let i = 0; i < segs; i++) {
            if (up) layer.index.push(center, first + i + 1, first + i);
            else layer.index.push(center, first + i, first + i + 1);
          }
        }
      }
      return;
    }
    const ring = (h: number, r: number, u: number): number[] => {
      const out: number[] = [];
      for (let i = 0; i <= segs; i++) {
        const a = (i / segs) * Math.PI * 2;
        const nx = Math.cos(a);
        const nv = Math.sin(a);
        const n = Math.hypot(1, slope);
        const base = layer.count;
        layer.pos.push(cu + nx * r, h, cv + nv * r);
        layer.nrm.push(nx / n, slope / n, nv / n);
        layer.uv.push(rect.u0 + (rect.u1 - rect.u0) * (i / segs), u === 0 ? rect.v0 : rect.v1);
        layer.albedo.push(...rgb);
        layer.glow.push(mat.glow ?? 0);
        out.push(base);
      }
      return out;
    };
    const bottom = ring(h0, r0, 0);
    const top = ring(h0 + dh, r1, 1);
    for (let i = 0; i < segs; i++) {
      // Von außen gegen den Uhrzeigersinn: der Winkel läuft von +u nach +v, von außen gesehen also verkehrt herum.
      layer.index.push(bottom[i], top[i + 1], bottom[i + 1], bottom[i], top[i], top[i + 1]);
    }
    if (options.caps !== false) {
      const capRing = (h: number, r: number, up: boolean) => {
        if (r < 1e-4) return;
        const center = layer.count;
        layer.pos.push(cu, h, cv);
        layer.nrm.push(0, up ? 1 : -1, 0);
        layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
        layer.albedo.push(...rgb);
        layer.glow.push(mat.glow ?? 0);
        const first = layer.count;
        for (let i = 0; i <= segs; i++) {
          const a = (i / segs) * Math.PI * 2;
          layer.pos.push(cu + Math.cos(a) * r, h, cv + Math.sin(a) * r);
          layer.nrm.push(0, up ? 1 : -1, 0);
          layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
          layer.albedo.push(...rgb);
          layer.glow.push(mat.glow ?? 0);
        }
        for (let i = 0; i < segs; i++) {
          if (up) layer.index.push(center, first + i + 1, first + i);
          else layer.index.push(center, first + i, first + i + 1);
        }
      };
      capRing(h0 + dh, r1, true);
      capRing(h0, r0, false);
    }
  }

  /**
   * Zylinder mit waagerechter Achse (Trommel, Fass, Rohr): Mitte (cu, ch, cv), Achse entlang u oder v, Länge len.
   * Die Stirnflächen tragen `faceMat` (z. B. das Bullauge der Waschmaschine).
   */
  cylH(
    axis: 'u' | 'v',
    cu: number,
    ch: number,
    cv: number,
    r: number,
    len: number,
    mat: Mat,
    options: { segs?: number; faceMat?: Mat; faceMat1?: Mat } = {},
  ): void {
    const segs = options.segs ?? 12;
    const layer = this.layerOf(mat);
    const rect = texRect(mat.tex ?? 'plain');
    const rgb = srgbToLinear(mat.color);
    const at = (t: number, a: number): V3 => {
      const x = Math.cos(a) * r;
      const y = Math.sin(a) * r;
      return axis === 'u' ? [cu + t, ch + y, cv + x] : [cu + x, ch + y, cv + t];
    };
    const nrm = (a: number): V3 => (axis === 'u' ? [0, Math.sin(a), Math.cos(a)] : [Math.cos(a), Math.sin(a), 0]);
    const rows: number[][] = [];
    for (const t of [-len / 2, len / 2]) {
      const row: number[] = [];
      for (let i = 0; i <= segs; i++) {
        const a = (i / segs) * Math.PI * 2;
        row.push(layer.count);
        layer.pos.push(...at(t, a));
        layer.nrm.push(...nrm(a));
        layer.uv.push(rect.u0 + (rect.u1 - rect.u0) * (i / segs), t < 0 ? rect.v0 : rect.v1);
        layer.albedo.push(...rgb);
        layer.glow.push(mat.glow ?? 0);
      }
      rows.push(row);
    }
    for (let i = 0; i < segs; i++) {
      if (axis === 'u') {
        layer.index.push(rows[0][i], rows[1][i], rows[1][i + 1], rows[0][i], rows[1][i + 1], rows[0][i + 1]);
      } else {
        layer.index.push(rows[0][i], rows[1][i + 1], rows[1][i], rows[0][i], rows[0][i + 1], rows[1][i + 1]);
      }
    }
    // Stirnflächen als Fächer um die Mitte; mit Bild: quadratischer Ausschnitt über die ganze Fläche.
    for (const end of [-1, 1] as const) {
      const m = end === -1 ? (options.faceMat ?? mat) : (options.faceMat1 ?? options.faceMat ?? mat);
      const fl = this.layerOf(m);
      const frect = texRect(m.tex ?? 'plain');
      const frgb = srgbToLinear(m.color);
      const center = fl.count;
      const t = (end * len) / 2;
      const n: V3 = axis === 'u' ? [end, 0, 0] : [0, 0, end];
      const place = (x: number, y: number): V3 => (axis === 'u' ? [cu + t, ch + y, cv + x] : [cu + x, ch + y, cv + t]);
      fl.pos.push(...place(0, 0));
      fl.nrm.push(...n);
      fl.uv.push((frect.u0 + frect.u1) / 2, (frect.v0 + frect.v1) / 2);
      fl.albedo.push(...frgb);
      fl.glow.push(m.glow ?? 0);
      const first = fl.count;
      for (let i = 0; i <= segs; i++) {
        const a = (i / segs) * Math.PI * 2;
        const x = Math.cos(a) * r;
        const y = Math.sin(a) * r;
        fl.pos.push(...place(x, y));
        fl.nrm.push(...n);
        // Bild von links nach rechts über den Durchmesser (x in u-Richtung des Bildes).
        const px = (x / r) * (end === 1 ? 1 : -1);
        fl.uv.push(
          frect.u0 + ((frect.u1 - frect.u0) * (px + 1)) / 2,
          frect.v0 + ((frect.v1 - frect.v0) * (y / r + 1)) / 2,
        );
        fl.albedo.push(...frgb);
        fl.glow.push(m.glow ?? 0);
      }
      for (let i = 0; i < segs; i++) {
        // Die Reihenfolge hängt von Achse und Seite ab; die Umkehr beim Übertragen ist schon eingerechnet.
        const flip = (end === 1) !== (axis === 'u');
        if (flip) fl.index.push(center, first + i, first + i + 1);
        else fl.index.push(center, first + i + 1, first + i);
      }
    }
  }

  /**
   * Waagerechte Fläche (Boden, Decke, Tischplatte) von (u0, v0) bis (u1, v1) auf Höhe h, in Zellen von `cell` Metern
   * geteilt, jede mit dem ganzen Bild des Materials (Muster wiederholen sich so, und das Licht variiert).
   */
  floor(u0: number, v0: number, u1: number, v1: number, h: number, mat: Mat, cell = 1, up = true): void {
    const nu = Math.max(1, Math.round((u1 - u0) / cell));
    const nv = Math.max(1, Math.round((v1 - v0) / cell));
    for (let i = 0; i < nu; i++) {
      for (let k = 0; k < nv; k++) {
        const a0 = u0 + ((u1 - u0) * i) / nu;
        const a1 = u0 + ((u1 - u0) * (i + 1)) / nu;
        const b0 = v0 + ((v1 - v0) * k) / nv;
        const b1 = v0 + ((v1 - v0) * (k + 1)) / nv;
        if (up) this.quad([a0, h, b1], [a1, h, b1], [a1, h, b0], [a0, h, b0], mat);
        else this.quad([a0, h, b0], [a1, h, b0], [a1, h, b1], [a0, h, b1], mat);
      }
    }
  }

  /** Senkrechte Wand in der Ebene v = const (Vorder- und Rückwand) von u0 bis u1, h0 bis h1; faceIn: zeigt nach +v? */
  wallV(v: number, u0: number, u1: number, h0: number, h1: number, mat: Mat, faceIn: boolean, cell = 1): void {
    const nu = Math.max(1, Math.round((u1 - u0) / cell));
    const nh = Math.max(1, Math.round((h1 - h0) / cell));
    for (let i = 0; i < nu; i++) {
      for (let k = 0; k < nh; k++) {
        const a0 = u0 + ((u1 - u0) * i) / nu;
        const a1 = u0 + ((u1 - u0) * (i + 1)) / nu;
        const b0 = h0 + ((h1 - h0) * k) / nh;
        const b1 = h0 + ((h1 - h0) * (k + 1)) / nh;
        if (faceIn) this.quad([a0, b0, v], [a1, b0, v], [a1, b1, v], [a0, b1, v], mat);
        else this.quad([a1, b0, v], [a0, b0, v], [a0, b1, v], [a1, b1, v], mat);
      }
    }
  }

  /** Senkrechte Wand in der Ebene u = const (Seitenwände) von v0 bis v1; faceIn: zeigt nach +u? */
  wallU(u: number, v0: number, v1: number, h0: number, h1: number, mat: Mat, faceIn: boolean, cell = 1): void {
    const nv = Math.max(1, Math.round((v1 - v0) / cell));
    const nh = Math.max(1, Math.round((h1 - h0) / cell));
    for (let i = 0; i < nv; i++) {
      for (let k = 0; k < nh; k++) {
        const a0 = v0 + ((v1 - v0) * i) / nv;
        const a1 = v0 + ((v1 - v0) * (i + 1)) / nv;
        const b0 = h0 + ((h1 - h0) * k) / nh;
        const b1 = h0 + ((h1 - h0) * (k + 1)) / nh;
        if (faceIn) this.quad([u, b0, a1], [u, b0, a0], [u, b1, a0], [u, b1, a1], mat);
        else this.quad([u, b0, a0], [u, b0, a1], [u, b1, a1], [u, b1, a0], mat);
      }
    }
  }

  /**
   * Scheibe aus Tortenstücken in der Ebene senkrecht zu `axis` ('u' oder 'v'), die zur Seite `dir` (+1 oder −1) zeigt:
   * Wäsche in der Trommel. colors: abwechselnde Farben der Stücke.
   */
  fan(
    axis: 'u' | 'v',
    cu: number,
    ch: number,
    cv: number,
    r: number,
    dir: 1 | -1,
    colors: readonly number[],
    glow = 0,
  ): void {
    const n = colors.length;
    const layer = this.solid;
    const rect = texRect('plain');
    const place = (x: number, y: number): V3 => (axis === 'u' ? [cu, ch + y, cv + x] : [cu + x, ch + y, cv]);
    const normal: V3 = axis === 'u' ? [dir, 0, 0] : [0, 0, dir];
    for (let i = 0; i < n; i++) {
      const a0 = (i / n) * Math.PI * 2;
      const a1 = ((i + 1) / n) * Math.PI * 2;
      const rgb = srgbToLinear(colors[i]);
      const base = layer.count;
      for (const p of [
        place(0, 0),
        place(Math.cos(a0) * r, Math.sin(a0) * r),
        place(Math.cos(a1) * r, Math.sin(a1) * r),
      ]) {
        layer.pos.push(...p);
        layer.nrm.push(...normal);
        layer.uv.push((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2);
        layer.albedo.push(...rgb);
        layer.glow.push(glow);
      }
      // Reihenfolge so, dass die Seite zu `dir` zeigt (geprüft im Test).
      const flip = (dir === 1) === (axis === 'u');
      if (flip) layer.index.push(base, base + 2, base + 1);
      else layer.index.push(base, base + 1, base + 2);
    }
  }

  // ------------------------------------------------------------------------------------------------ Gruppen

  /** Alles, was bis `endGroup` gebaut wird, lässt sich um einen Punkt drehen (Tür, Trommel, Spieß). */
  beginGroup(): { solid: number; glass: number } {
    return { solid: this.solid.count, glass: this.glass.count };
  }

  endGroup(start: { solid: number; glass: number }, name: string, pivot: V3, axis: 'h' | 'u' | 'v'): void {
    if (this.solid.count > start.solid) {
      this.groups.push({
        name,
        layer: 'solid',
        first: start.solid,
        count: this.solid.count - start.solid,
        pivot,
        axis,
      });
    }
    if (this.glass.count > start.glass) {
      this.groups.push({
        name,
        layer: 'glass',
        first: start.glass,
        count: this.glass.count - start.glass,
        pivot,
        axis,
      });
    }
  }

  /** Alles bis `endBlink` flackert oder blinkt (Spielautomat, Neonschild). */
  endBlink(start: { solid: number; glass: number }, name: string): void {
    if (this.solid.count > start.solid) {
      this.blinks.push({ name, first: start.solid, count: this.solid.count - start.solid });
    }
  }

  lamp(u: number, h: number, v: number, color: number, intensity: number, range: number): void {
    this.lamps.push({ at: [u, h, v], color, intensity, range });
  }

  spot(role: string, u: number, v: number, facing: number): void {
    this.spots.push({ role, u, v, facing });
  }

  /** Rechteck, gegen das der Spieler stößt (u0 < u1, v0 < v1). */
  block(u0: number, v0: number, u1: number, v1: number): void {
    this.colliders.push({ u0, v0, u1, v1 });
  }

  // ------------------------------------------------------------------------------------------------ Licht

  /** Brennt das Licht der Lampen und das Umgebungslicht in die Farben ein. Ergebnis: Farbe je Ecke (linear). */
  bake(layer: Layer): Float32Array {
    const out = new Float32Array(layer.count * 3);
    const amb = srgbToLinear(this.ambient);
    const lamps = this.lamps.map((lamp) => ({ ...lamp, rgb: srgbToLinear(lamp.color) }));
    for (let i = 0; i < layer.count; i++) {
      const px = layer.pos[i * 3];
      const ph = layer.pos[i * 3 + 1];
      const pv = layer.pos[i * 3 + 2];
      const nx = layer.nrm[i * 3];
      const nh = layer.nrm[i * 3 + 1];
      const nv = layer.nrm[i * 3 + 2];
      const glow = layer.glow[i];
      let r: number;
      let g: number;
      let b: number;
      if (glow > 0) {
        r = glow;
        g = glow;
        b = glow;
      } else {
        // Umgebung: oben heller, unten dunkler, nah am Boden etwas dunkler (Ecken, Unterseiten von Möbeln).
        const sky = 0.62 + 0.38 * (nh * 0.5 + 0.5);
        const floorAo = nh > 0.5 ? 1 : 0.7 + 0.3 * Math.min(1, ph / 0.7);
        r = amb[0] * sky * floorAo;
        g = amb[1] * sky * floorAo;
        b = amb[2] * sky * floorAo;
        for (const lamp of lamps) {
          const dx = lamp.at[0] - px;
          const dh = lamp.at[1] - ph;
          const dv = lamp.at[2] - pv;
          const d = Math.hypot(dx, dh, dv);
          if (d >= lamp.range) continue;
          const falloff = (1 - d / lamp.range) ** 2;
          const ndl = (nx * dx + nh * dh + nv * dv) / (d || 1);
          // Weiches Licht: auch abgewandte Flächen bekommen etwas ab (Streulicht), ohne Schatten.
          const lit = Math.max(0, ndl) * 0.78 + 0.22;
          const k = falloff * lit * lamp.intensity * (nh > 0.5 ? 1 : 0.92) * floorAo;
          r += lamp.rgb[0] * k;
          g += lamp.rgb[1] * k;
          b += lamp.rgb[2] * k;
        }
      }
      out[i * 3] = r * layer.albedo[i * 3];
      out[i * 3 + 1] = g * layer.albedo[i * 3 + 1];
      out[i * 3 + 2] = b * layer.albedo[i * 3 + 2];
    }
    return out;
  }

  /** Anzahl Dreiecke (zur Kontrolle des Budgets). */
  triangles(): number {
    return (this.solid.index.length + this.glass.index.length) / 3;
  }
}
