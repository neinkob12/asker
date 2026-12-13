// Sammelt Dreiecke für eine einzige Geometrie. Der Kiez besteht aus wenigen großen Geometrien (eine je Material und
// Kachel der Karte) statt aus tausenden kleinen: wenige Draw Calls.
//
// Koordinaten: Die Daten liegen in x (Osten) und y (Norden), die Szene in X (Osten), Y (oben), Z (Süden). Alle
// Funktionen hier nehmen Daten-Koordinaten und eine Höhe, die Umrechnung (Z = -y) passiert an einer Stelle.

import { BufferGeometry, Float32BufferAttribute, ShapeUtils, Vector2 } from 'three';
import type { AtlasTile } from '../textures/atlas';
import type { Area, Ring } from './geo';

export class MeshBuilder {
  readonly positions: number[] = [];
  readonly normals: number[] = [];
  readonly uvs: number[] = [];
  readonly colors: number[] = [];
  readonly indices: number[] = [];
  /** Lichtfarbe der Fenster je Ecke (r, g, b, Flackern), nur mit withTint. */
  readonly tints: number[] = [];
  private tint: [number, number, number, number] = [1, 1, 1, 0];

  constructor(
    readonly withColors = false,
    readonly withTint = false,
  ) {}

  /** Lichtfarbe für die folgenden Ecken (Fenster nachts warm, kühl oder flackernd); ohne Angabe wieder neutral. */
  setTint(r = 1, g = 1, b = 1, flicker = 0): void {
    this.tint = [r, g, b, flicker];
  }

  get vertexCount(): number {
    return this.positions.length / 3;
  }

  get empty(): boolean {
    return this.indices.length === 0;
  }

  /** Ein Punkt in Daten-Koordinaten (x, y) auf Höhe h. Liefert seinen Index. */
  vertex(x: number, y: number, h: number, nx: number, ny: number, nh: number, u: number, v: number, color = 0xffffff) {
    this.positions.push(x, h, -y);
    this.normals.push(nx, nh, -ny);
    this.uvs.push(u, v);
    if (this.withTint) this.tints.push(...this.tint);
    if (this.withColors) {
      // Farben stehen in sRGB, die Grafikkarte rechnet linear.
      this.colors.push(
        (((color >> 16) & 255) / 255) ** 2.2,
        (((color >> 8) & 255) / 255) ** 2.2,
        ((color & 255) / 255) ** 2.2,
      );
    }
    return this.vertexCount - 1;
  }

  triangle(a: number, b: number, c: number): void {
    this.indices.push(a, b, c);
  }

  /**
   * Senkrechtes Wandstück von a nach b (von außen gesehen von links nach rechts), von Höhe h0 bis h1, mit einem
   * Ausschnitt der Kachel: us0..us1 und vs0..vs1 sind Anteile der Kachel (0..1), so bleiben Reststücke im Pixelmaß.
   */
  wall(
    ax: number,
    ay: number,
    bx: number,
    by: number,
    h0: number,
    h1: number,
    tile: AtlasTile,
    us0 = 0,
    us1 = 1,
    vs0 = 0,
    vs1 = 1,
  ): void {
    const dx = bx - ax;
    const dy = by - ay;
    const len = Math.hypot(dx, dy) || 1;
    const nx = dy / len;
    const ny = -dx / len;
    const u0 = tile.u0 + (tile.u1 - tile.u0) * us0;
    const u1 = tile.u0 + (tile.u1 - tile.u0) * us1;
    const v0 = tile.v0 + (tile.v1 - tile.v0) * vs0;
    const v1 = tile.v0 + (tile.v1 - tile.v0) * vs1;
    const i0 = this.vertex(ax, ay, h0, nx, ny, 0, u0, v0);
    const i1 = this.vertex(bx, by, h0, nx, ny, 0, u1, v0);
    const i2 = this.vertex(bx, by, h1, nx, ny, 0, u1, v1);
    const i3 = this.vertex(ax, ay, h1, nx, ny, 0, u0, v1);
    this.indices.push(i0, i1, i2, i0, i2, i3);
  }

  /**
   * Beliebiges Viereck aus vier Punkten [x, y, h], gegen den Uhrzeigersinn von vorn gesehen (unten links, unten rechts,
   * oben rechts, oben links), mit einer ganzen Kachel.
   */
  quad(
    p0: readonly [number, number, number],
    p1: readonly [number, number, number],
    p2: readonly [number, number, number],
    p3: readonly [number, number, number],
    tile: AtlasTile,
    us0 = 0,
    us1 = 1,
    color = 0xffffff,
  ): void {
    // Normale aus zwei Kanten (in Szenen-Koordinaten gerechnet, dann zurück).
    const ux = p1[0] - p0[0];
    const uy = p1[1] - p0[1];
    const uh = p1[2] - p0[2];
    const vx = p3[0] - p0[0];
    const vy = p3[1] - p0[1];
    const vh = p3[2] - p0[2];
    // Kreuzprodukt in Daten-Koordinaten (x, y, h) ist rechtshändig mit h nach oben.
    let nx = uy * vh - uh * vy;
    let ny = uh * vx - ux * vh;
    let nh = ux * vy - uy * vx;
    const nl = Math.hypot(nx, ny, nh) || 1;
    nx /= nl;
    ny /= nl;
    nh /= nl;
    const u0 = tile.u0 + (tile.u1 - tile.u0) * us0;
    const u1 = tile.u0 + (tile.u1 - tile.u0) * us1;
    const i0 = this.vertex(p0[0], p0[1], p0[2], nx, ny, nh, u0, tile.v0, color);
    const i1 = this.vertex(p1[0], p1[1], p1[2], nx, ny, nh, u1, tile.v0, color);
    const i2 = this.vertex(p2[0], p2[1], p2[2], nx, ny, nh, u1, tile.v1, color);
    const i3 = this.vertex(p3[0], p3[1], p3[2], nx, ny, nh, u0, tile.v1, color);
    this.indices.push(i0, i1, i2, i0, i2, i3);
  }

  /** Einfarbiges Viereck (alle Ecken auf die Mitte der Kachel): für Bauteile ohne Muster. */
  flatQuad(
    p0: readonly [number, number, number],
    p1: readonly [number, number, number],
    p2: readonly [number, number, number],
    p3: readonly [number, number, number],
    tile: AtlasTile,
    color = 0xffffff,
  ): void {
    this.quad(p0, p1, p2, p3, tile, 0.5, 0.5, color);
    // Auch v auf die Mitte legen.
    const mid = (tile.v0 + tile.v1) / 2;
    const count = this.uvs.length;
    for (let i = 1; i <= 4; i++) this.uvs[count - i * 2 + 1] = mid;
  }

  /**
   * Quader aus sechs einfarbigen Seiten: Mitte (x, y), Boden auf h0, Größe sx × sy × sh, gedreht um angle (Bogenmaß,
   * gegen den Uhrzeigersinn in der Karte).
   */
  box(
    x: number,
    y: number,
    h0: number,
    sx: number,
    sy: number,
    sh: number,
    angle: number,
    tile: AtlasTile,
    color = 0xffffff,
  ): void {
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const corner = (lx: number, ly: number, h: number): [number, number, number] => [
      x + lx * cos - ly * sin,
      y + lx * sin + ly * cos,
      h,
    ];
    const hx = sx / 2;
    const hy = sy / 2;
    const h1 = h0 + sh;
    const a = corner(-hx, -hy, h0);
    const b = corner(hx, -hy, h0);
    const c = corner(hx, hy, h0);
    const d = corner(-hx, hy, h0);
    const a1 = corner(-hx, -hy, h1);
    const b1 = corner(hx, -hy, h1);
    const c1 = corner(hx, hy, h1);
    const d1 = corner(-hx, hy, h1);
    this.flatQuad(a, b, b1, a1, tile, color);
    this.flatQuad(b, c, c1, b1, tile, color);
    this.flatQuad(c, d, d1, c1, tile, color);
    this.flatQuad(d, a, a1, d1, tile, color);
    this.flatQuad(a1, b1, c1, d1, tile, color);
    this.flatQuad(d, c, b, a, tile, color);
  }

  /**
   * Waagerechte Fläche (Boden, Dach) auf Höhe h. UVs sind die Lage in Metern: Das Material legt mit repeat fest, wie
   * groß das Muster ist. up = false dreht die Fläche nach unten (Decke).
   */
  flat(area: Area, h: number, color = 0xffffff): void {
    const contour = toVectors(area.ring);
    const holes = (area.holes ?? []).map(toVectors);
    const faces = ShapeUtils.triangulateShape(contour, holes);
    const all = [...contour, ...holes.flat()];
    const base = this.vertexCount;
    for (const p of all) this.vertex(p.x, p.y, h, 0, 0, 1, p.x, p.y, color);
    for (const [a, b, c] of faces) {
      // Von oben gesehen gegen den Uhrzeigersinn, damit die Fläche nach oben zeigt.
      const pa = all[a];
      const pb = all[b];
      const pc = all[c];
      const cross = (pb.x - pa.x) * (pc.y - pa.y) - (pb.y - pa.y) * (pc.x - pa.x);
      if (cross >= 0) this.indices.push(base + a, base + b, base + c);
      else this.indices.push(base + a, base + c, base + b);
    }
  }

  /** Senkrechte Kante entlang eines Rings (Bordstein): nach außen gerichtet, von h0 bis h1, UV in Metern. */
  skirt(ring: Ring, h0: number, h1: number, color = 0xffffff): void {
    const n = ring.length / 2;
    let run = 0;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = ring[i * 2];
      const ay = ring[i * 2 + 1];
      const bx = ring[j * 2];
      const by = ring[j * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      if (len < 1e-6) continue;
      const nx = (by - ay) / len;
      const ny = -(bx - ax) / len;
      const i0 = this.vertex(ax, ay, h0, nx, ny, 0, run, h0, color);
      const i1 = this.vertex(bx, by, h0, nx, ny, 0, run + len, h0, color);
      const i2 = this.vertex(bx, by, h1, nx, ny, 0, run + len, h1, color);
      const i3 = this.vertex(ax, ay, h1, nx, ny, 0, run, h1, color);
      this.indices.push(i0, i1, i2, i0, i2, i3);
      run += len;
    }
  }

  /** Band entlang einer Linie (Markierung, Schiene, Weg): width breit, auf Höhe h, UV in Metern. */
  ribbon(line: Ring, width: number, h: number, offset = 0, color = 0xffffff): void {
    const n = line.length / 2;
    if (n < 2) return;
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
      // Links von der Laufrichtung: (-dy, dx).
      const cx = line[i * 2] - dy * offset;
      const cy = line[i * 2 + 1] + dx * offset;
      left.push(cx - (dy * width) / 2, cy + (dx * width) / 2);
      right.push(cx + (dy * width) / 2, cy - (dx * width) / 2);
    }
    const base = this.vertexCount;
    for (let i = 0; i < n; i++) {
      this.vertex(left[i * 2], left[i * 2 + 1], h, 0, 0, 1, left[i * 2], left[i * 2 + 1], color);
      this.vertex(right[i * 2], right[i * 2 + 1], h, 0, 0, 1, right[i * 2], right[i * 2 + 1], color);
    }
    for (let i = 0; i < n - 1; i++) {
      const a = base + i * 2;
      // links(i), rechts(i), rechts(i+1), links(i+1): von oben gegen den Uhrzeigersinn ist rechts → vorn → links.
      this.indices.push(a + 1, a + 3, a + 2, a + 1, a + 2, a);
    }
  }

  build(): BufferGeometry {
    const geometry = new BufferGeometry();
    geometry.setAttribute('position', new Float32BufferAttribute(this.positions, 3));
    geometry.setAttribute('normal', new Float32BufferAttribute(this.normals, 3));
    geometry.setAttribute('uv', new Float32BufferAttribute(this.uvs, 2));
    if (this.withColors) geometry.setAttribute('color', new Float32BufferAttribute(this.colors, 3));
    if (this.withTint) geometry.setAttribute('glowTint', new Float32BufferAttribute(this.tints, 4));
    geometry.setIndex(this.indices);
    geometry.computeBoundingSphere();
    geometry.computeBoundingBox();
    return geometry;
  }
}

function toVectors(ring: Ring): Vector2[] {
  const out: Vector2[] = [];
  for (let i = 0; i < ring.length; i += 2) out.push(new Vector2(ring[i], ring[i + 1]));
  return out;
}

/** Verteilt Geometrie auf Kacheln der Karte, damit die Grafikkarte ganze Kacheln außerhalb des Blicks weglässt. */
export class ChunkedBuilder {
  private readonly chunks = new Map<string, MeshBuilder>();

  constructor(
    private readonly size = 110,
    private readonly withColors = false,
    private readonly withTint = false,
  ) {}

  at(x: number, y: number): MeshBuilder {
    const key = `${Math.floor(x / this.size)}:${Math.floor(y / this.size)}`;
    let builder = this.chunks.get(key);
    if (!builder) {
      builder = new MeshBuilder(this.withColors, this.withTint);
      this.chunks.set(key, builder);
    }
    return builder;
  }

  build(): BufferGeometry[] {
    return [...this.chunks.values()].filter((chunk) => !chunk.empty).map((chunk) => chunk.build());
  }
}
