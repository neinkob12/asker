// Gemeinsame Bausteine der Läden: ein Rahmen (`Frame`) für Möbel an einer Wand in jeder Richtung, dazu Waren, Regale,
// Kühlschränke, Theken, Tische, Stühle, Hocker und Lampen. Alles aus Quadern und Zylindern, Farben ohne Marken.

import type { Mat, RoomBuilder } from './kit';
import type { TexName } from './texLayout';

export type Orient = 'u+' | 'u-' | 'v+' | 'v-';

/** Zeigt die Vorderseite nach `orient`: Der Rahmen rechnet (entlang, quer, Höhe) in Raumkoordinaten um. */
export class Frame {
  constructor(
    readonly rb: RoomBuilder,
    readonly orient: Orient,
    /** Ursprung: bei `u+`/`u-` ist (ou, ov) der Fußpunkt an der Wand, bei `v+`/`v-` ebenso. */
    readonly ou: number,
    readonly ov: number,
  ) {}

  /** Raumkoordinaten (u, v) zu (entlang a, quer c). */
  at(a: number, c: number): [number, number] {
    switch (this.orient) {
      case 'u+':
        return [this.ou + c, this.ov + a];
      case 'u-':
        return [this.ou - c, this.ov + a];
      case 'v+':
        return [this.ou + a, this.ov + c];
      default:
        return [this.ou + a, this.ov - c];
    }
  }

  /** Quader: entlang a0 … a0 + da, quer c0 … c0 + dc (von der Wand weg), Höhe h0 … h0 + dh. */
  box(
    a0: number,
    h0: number,
    c0: number,
    da: number,
    dh: number,
    dc: number,
    mat: Mat,
    front?: Mat,
    skipBottom = true,
  ): void {
    const [p, q] = this.at(a0, c0);
    const [r, s] = this.at(a0 + da, c0 + dc);
    const u0 = Math.min(p, r);
    const v0 = Math.min(q, s);
    const faces: Record<string, Mat> = {};
    if (front) faces[this.frontFace()] = front;
    this.rb.box(u0, h0, v0, Math.abs(r - p), dh, Math.abs(s - q), mat, {
      faces,
      skip: skipBottom ? ['bottom'] : [],
    });
  }

  frontFace(): 'u0' | 'u1' | 'v0' | 'v1' {
    return this.orient === 'u+' ? 'u1' : this.orient === 'u-' ? 'u0' : this.orient === 'v+' ? 'v1' : 'v0';
  }

  /** Senkrechter Zylinder bei (a, c). */
  cyl(
    a: number,
    c: number,
    h0: number,
    dh: number,
    r: number,
    mat: Mat,
    options: { r1?: number; segs?: number; alt?: number } = {},
  ): void {
    const [u, v] = this.at(a, c);
    this.rb.cyl(u, v, h0, dh, r, mat, options);
  }

  /** Fläche an der Vorderseite (Plakat, Tafel, Bildschirm): davor um `lift` Meter, von a0 bis a1, h0 bis h1. */
  decal(a0: number, a1: number, h0: number, h1: number, c: number, mat: Mat): void {
    const [p, q] = this.at(a0, c);
    const [r, s] = this.at(a1, c);
    if (this.orient === 'v+' || this.orient === 'v-') {
      const positive = this.orient === 'v+';
      this.rb.wallV(q, Math.min(p, r), Math.max(p, r), h0, h1, mat, positive, 99);
    } else {
      const positive = this.orient === 'u+';
      this.rb.wallU(p, Math.min(q, s), Math.max(q, s), h0, h1, mat, positive, 99);
    }
  }

  /** Rechteck zum Anstoßen. */
  block(a0: number, c0: number, da: number, dc: number): void {
    const [p, q] = this.at(a0, c0);
    const [r, s] = this.at(a0 + da, c0 + dc);
    this.rb.block(Math.min(p, r), Math.min(q, s), Math.max(p, r), Math.max(q, s));
  }

  /** Blickrichtung, wenn jemand zur Vorderseite sieht (Winkel wie in RoomBuilder.spot). */
  facing(): number {
    switch (this.orient) {
      case 'u+':
        return Math.PI / 2;
      case 'u-':
        return -Math.PI / 2;
      case 'v+':
        return 0;
      default:
        return Math.PI;
    }
  }
}

export const m = (color: number, tex?: TexName, glow?: number): Mat => ({ color, tex, glow });

/** Farben ohne Marken. */
export const COLORS = {
  steel: 0xb4bac0,
  darkSteel: 0x4a4f55,
  black: 0x1a1a1c,
  white: 0xf0f0ee,
  wood: 0x7a5434,
  darkWood: 0x4a3222,
  lightWood: 0xb08858,
  cream: 0xe8dcc0,
  glass: 0xa8c0d0,
};

export const PRODUCT_COLORS = [
  0xd8382a, 0x2a8ad0, 0xe8b820, 0x38a850, 0xe86a2a, 0x8a4ac0, 0x28a8a0, 0xf0e0c8, 0xc03a6a, 0x4a5aa0,
];

// ------------------------------------------------------------------------------------------------- Waren

/** Flasche: Körper, Hals, Kappe. Höhe ca. 0,26 m. */
export function bottle(
  rb: RoomBuilder,
  u: number,
  h: number,
  v: number,
  color: number,
  scale = 1,
  cap = 0xd8d8d0,
): void {
  const r = 0.034 * scale;
  rb.cyl(u, v, h, 0.15 * scale, r, { color }, { segs: 6, r1: r, caps: false });
  rb.cyl(u, v, h + 0.15 * scale, 0.08 * scale, r, { color }, { segs: 6, r1: r * 0.38, caps: false });
  rb.cyl(u, v, h + 0.23 * scale, 0.025 * scale, r * 0.42, { color: cap }, { segs: 6 });
}

export function can(rb: RoomBuilder, u: number, h: number, v: number, color: number): void {
  rb.cyl(u, v, h, 0.12, 0.033, { color }, { segs: 6 });
  rb.cyl(u, v, h + 0.1, 0.02, 0.031, { color: 0xc8ccd0 }, { segs: 6, r1: 0.028 });
}

/** Getränkekiste mit Flaschenhälsen obenauf. */
export function crate(rb: RoomBuilder, u: number, h: number, v: number, color: number, yaw = 0, full = true): void {
  rb.boxC(u, v, h, 0.4, 0.22, 0.3, { color }, { yaw, skip: ['top'] });
  // Ränder der Kiste, innen dunkel, Flaschenhälse hinein.
  rb.boxC(u, v, h + 0.2, 0.36, 0.02, 0.26, { color: 0x20201e }, { yaw, skip: ['bottom'] });
  if (!full) return;
  const cos = Math.cos(yaw);
  const sin = Math.sin(yaw);
  for (let i = 0; i < 5; i++) {
    for (let k = 0; k < 4; k++) {
      const lu = (i - 2) * 0.075;
      const lv = (k - 1.5) * 0.075;
      const pu = u + lu * cos - lv * sin;
      const pv = v + lu * sin + lv * cos;
      rb.cyl(
        pu,
        pv,
        h + 0.2,
        0.06,
        0.026,
        { color: [0x3a8a3a, 0x8a5a20, 0xd8d0b0][(i + k) % 3] },
        { segs: 5, r1: 0.016 },
      );
      rb.cyl(pu, pv, h + 0.255, 0.012, 0.018, { color: 0xd0c8b8 }, { segs: 5 });
    }
  }
}

/** Reihe von Flaschen oder Dosen entlang eines Regalbretts (`a0` bis `a1` entlang, quer c). */
export function stockRow(
  f: Frame,
  rng: () => number,
  a0: number,
  a1: number,
  c: number,
  h: number,
  kind: 'bottles' | 'cans' | 'boxes' | 'bags',
  colors: readonly number[] = PRODUCT_COLORS,
): void {
  const step = kind === 'bottles' ? 0.085 : kind === 'cans' ? 0.075 : kind === 'boxes' ? 0.16 : 0.2;
  let current = colors[Math.floor(rng() * colors.length)];
  for (let a = a0 + step / 2; a < a1 - step / 2; a += step) {
    if (rng() < 0.22) current = colors[Math.floor(rng() * colors.length)];
    const [u, v] = f.at(a, c);
    if (kind === 'bottles') bottle(f.rb, u, h, v, current, 0.95 + rng() * 0.12);
    else if (kind === 'cans') can(f.rb, u, h, v, current);
    else if (kind === 'boxes') {
      const hh = 0.14 + rng() * 0.08;
      f.box(a - 0.07, h, c - 0.06, 0.14, hh, 0.12, { color: current }, { color: current, tex: 'boxes' });
    } else {
      const hh = 0.24 + rng() * 0.05;
      f.box(a - 0.085, h, c - 0.04, 0.17, hh, 0.07, { color: 0xffffff, tex: 'bagStripes' });
    }
  }
}

// ------------------------------------------------------------------------------------------------- Möbel

/** Regal an der Wand (Rückwand dran), Bretter in `rows` Höhen, Ware nach `kinds` je Brett. */
export function wallShelf(
  f: Frame,
  rng: () => number,
  length: number,
  height: number,
  kinds: readonly ('bottles' | 'cans' | 'boxes' | 'bags')[],
  options: { depth?: number; start?: number; board?: Mat; back?: Mat } = {},
): void {
  const depth = options.depth ?? 0.34;
  const a0 = options.start ?? 0;
  const board = options.board ?? { color: 0xc8ccd0 };
  const back = options.back ?? { color: 0x8a8e92 };
  // Rückwand und Seiten.
  f.box(a0, 0.0, 0, length, height, 0.03, back);
  f.box(a0, 0, 0, 0.04, height, depth, board);
  f.box(a0 + length - 0.04, 0, 0, 0.04, height, depth, board);
  const rows = kinds.length;
  const gap = (height - 0.2) / rows;
  for (let r = 0; r < rows; r++) {
    const y = 0.2 + r * gap;
    f.box(a0, y, 0, length, 0.035, depth, board);
    stockRow(f, rng, a0 + 0.05, a0 + length - 0.05, depth * 0.5, y + 0.035, kinds[r]);
    // zweite Reihe dahinter bei Flaschen und Dosen
    if (kinds[r] === 'bottles' || kinds[r] === 'cans')
      stockRow(f, rng, a0 + 0.05, a0 + length - 0.05, depth * 0.78, y + 0.035, kinds[r]);
  }
  // Sockel.
  f.box(a0, 0, 0, length, 0.2, depth, { color: 0x6a6e72 });
  f.block(a0, 0, length, depth);
}

/** Kühlschrank mit Glastüren (Getränke), Vorderseite leuchtet. `n` Türen je 0,62 m. */
export function drinkFridge(f: Frame, a0: number, n: number, height = 2.0, depth = 0.7): number {
  const w = 0.64;
  const body = { color: 0x2a2e32 };
  const total = n * w;
  f.box(a0, 0, 0, total, height, depth, body);
  for (let i = 0; i < n; i++) {
    const a = a0 + i * w;
    f.decal(a + 0.04, a + w - 0.04, 0.22, height - 0.18, depth + 0.004, {
      color: 0xffffff,
      tex: 'fridgeDrinks',
      glow: 0.95,
    });
    // Türrahmen und Griff.
    f.box(a + 0.02, 0.2, depth, 0.02, height - 0.36, 0.015, { color: 0xc8ccd0 });
    f.box(a + w - 0.04, 0.2, depth, 0.02, height - 0.36, 0.015, { color: 0xc8ccd0 });
    f.box(a + w - 0.1, 0.8, depth + 0.01, 0.02, 0.5, 0.03, { color: 0xc8ccd0 });
  }
  // Leuchtkasten oben und Lüftungsgitter unten.
  f.box(a0, height - 0.16, 0, total, 0.16, depth + 0.02, { color: 0xf4f0e0, glow: 1.3 });
  f.box(a0 + 0.04, 0.02, depth + 0.002, total - 0.08, 0.16, 0.01, { color: 0x101214 });
  f.block(a0, 0, total, depth);
  return total;
}

/** Theke mit Platte, Front und Fußleiste. */
export function counter(
  f: Frame,
  a0: number,
  length: number,
  depth: number,
  height: number,
  body: Mat,
  top: Mat,
  front?: Mat,
): void {
  f.box(a0, 0.08, 0, length, height - 0.08, depth, body, front);
  f.box(a0 - 0.03, height - 0.04, -0.03, length + 0.06, 0.04, depth + 0.07, top, undefined, false);
  f.box(a0 + 0.03, 0, 0.03, length - 0.06, 0.08, depth - 0.06, { color: 0x1a1a1c });
  f.block(a0, 0, length, depth);
}

export function stool(rb: RoomBuilder, u: number, v: number, h = 0.66, seat = 0x6a2a2a): void {
  rb.cyl(u, v, 0, 0.02, 0.17, { color: 0x2a2a2c }, { segs: 8 });
  rb.cyl(u, v, 0.02, h - 0.1, 0.025, { color: 0xb4bac0 }, { segs: 6 });
  rb.cyl(u, v, h - 0.1, 0.1, 0.17, { color: seat }, { segs: 8, r1: 0.16 });
  rb.cyl(u, v, h - 0.12, 0.02, 0.05, { color: 0x2a2a2c }, { segs: 6 });
  rb.block(u - 0.17, v - 0.17, u + 0.17, v + 0.17);
}

/** Stuhl: Sitz, Lehne, vier Beine, Lehne zeigt entgegen `facing` (dorthin schaut, wer sitzt). */
export function chair(rb: RoomBuilder, u: number, v: number, facing: number, wood = 0x5a3a24, seat = 0x7a2a2a): void {
  const c = Math.cos(facing);
  const s = Math.sin(facing);
  // Lokale Achsen: vorn = (sin φ, cos φ) in (u, v), rechts senkrecht dazu.
  const at = (fw: number, rt: number): [number, number] => [u + fw * s + rt * c, v + fw * c - rt * s];
  const legs: [number, number][] = [
    [-0.18, -0.18],
    [-0.18, 0.18],
    [0.18, -0.18],
    [0.18, 0.18],
  ];
  for (const [fw, rt] of legs) {
    const [lu, lv] = at(fw, rt);
    rb.cyl(lu, lv, 0, 0.44, 0.017, { color: wood }, { segs: 4 });
  }
  rb.boxC(u, v, 0.43, 0.42, 0.04, 0.42, { color: seat }, { yaw: -facing });
  const [bu, bv] = at(-0.19, 0);
  rb.boxC(bu, bv, 0.46, 0.4, 0.4, 0.035, { color: wood }, { yaw: -facing });
  rb.block(u - 0.22, v - 0.22, u + 0.22, v + 0.22);
}

export function roundTable(
  rb: RoomBuilder,
  u: number,
  v: number,
  r: number,
  h: number,
  top: number,
  leg = 0x2a2a2c,
): void {
  rb.cyl(u, v, h - 0.04, 0.04, r, { color: top }, { segs: 12 });
  rb.cyl(u, v, 0.02, h - 0.06, 0.035, { color: leg }, { segs: 6 });
  rb.cyl(u, v, 0, 0.02, r * 0.45, { color: leg }, { segs: 10 });
  rb.block(u - r, v - r, u + r, v + r);
}

export function squareTable(
  rb: RoomBuilder,
  u: number,
  v: number,
  du: number,
  dv: number,
  h: number,
  top: number,
  leg = 0x2a2a2c,
): void {
  rb.boxC(u, v, h - 0.04, du, 0.04, dv, { color: top }, { skip: [] });
  for (const [a, b] of [
    [-1, -1],
    [-1, 1],
    [1, -1],
    [1, 1],
  ]) {
    rb.cyl(u + (a * (du - 0.1)) / 2, v + (b * (dv - 0.1)) / 2, 0, h - 0.04, 0.025, { color: leg }, { segs: 4 });
  }
  rb.block(u - du / 2, v - dv / 2, u + du / 2, v + dv / 2);
}

/** Leuchtstoffröhre unter der Decke (Kasten mit hellem Streifen) und eine Lampe, die das Licht einbrennt. */
export function tubeLight(
  rb: RoomBuilder,
  u: number,
  v: number,
  len: number,
  along: 'u' | 'v',
  color: number,
  intensity: number,
  range = 5.5,
): void {
  const H = rb.height;
  const du = along === 'u' ? len : 0.16;
  const dv = along === 'u' ? 0.16 : len;
  rb.boxC(u, v, H - 0.07, du, 0.06, dv, { color: 0xdcdcd8 }, { skip: ['top'] });
  rb.boxC(
    u,
    v,
    H - 0.075,
    du - 0.06,
    0.012,
    dv - 0.06,
    { color, glow: 2.2 },
    { skip: ['top', 'v0', 'v1', 'u0', 'u1'] },
  );
  rb.lamp(u, H - 0.4, v, color, intensity, range);
}

/** Hängelampe mit Schirm. */
export function pendant(
  rb: RoomBuilder,
  u: number,
  v: number,
  drop: number,
  shade: number,
  color: number,
  intensity: number,
  range = 4.5,
): void {
  const H = rb.height;
  rb.cyl(u, v, H - drop, drop, 0.008, { color: 0x1a1a1c }, { segs: 4 });
  rb.cyl(u, v, H - drop - 0.17, 0.17, 0.05, { color: shade }, { segs: 10, r1: 0.19 });
  rb.cyl(u, v, H - drop - 0.19, 0.03, 0.05, { color, glow: 2.4 }, { segs: 6 });
  rb.lamp(u, H - drop - 0.3, v, color, intensity, range);
}

/** Kasse: Gerät mit Anzeige auf einer Theke. */
export function cashRegister(f: Frame, a: number, h: number, c: number): void {
  f.box(a, h, c, 0.36, 0.1, 0.34, { color: 0x2a2e34 });
  f.box(
    a + 0.04,
    h + 0.1,
    c + 0.04,
    0.26,
    0.1,
    0.2,
    { color: 0x2a2e34 },
    { color: 0xffffff, tex: 'register', glow: 0.9 },
  );
}
