// Bausteine der Figur aus dem Code: Quader, die fest an einem Knochen hängen. Jede Seite eines Quaders hat ihr eigenes
// Rechteck im Bogen (sheet.ts), damit jede Fläche für sich bemalt werden kann. Maße in Pixeln des Bogens (1/64 m), die
// Figur steht mit den Füßen auf y = 0 und schaut nach +Z; +X ist ihre linke Seite.

import { BufferGeometry, Float32BufferAttribute, Uint16BufferAttribute } from 'three';
import { FIGURE_DENSITY, type Patch, type Sheet } from './sheet';

export const BONE_IDS = [
  'hips',
  'spine',
  'head',
  'armL',
  'elbowL',
  'armR',
  'elbowR',
  'legL',
  'kneeL',
  'legR',
  'kneeR',
  'footL',
  'footR',
] as const;
export type BoneId = (typeof BONE_IDS)[number];

/** Sechs Seiten bis auf die Unterseite (alle Unterseiten teilen sich ein dunkles Pixel). */
export interface Faces {
  front: Patch;
  back: Patch;
  /** Linke Seite der Figur (+X). */
  px: Patch;
  /** Rechte Seite der Figur (−X). */
  nx: Patch;
  /** Oberseite: oben im Bild ist hinten, rechts im Bild ist +X. */
  top: Patch;
}

export interface Box {
  bone: BoneId;
  /** Mitte in Pixeln (x links, y von den Füßen, z nach vorn). */
  at: readonly [number, number, number];
  /** Breite, Höhe, Tiefe in Pixeln. */
  size: readonly [number, number, number];
  faces: Faces;
}

/** Bildkoordinaten (0 bis 1) der vier Ecken eines Rechtecks im Bogen, in der Reihenfolge der Ecken eines Quaders. */
export function patchUv(sheet: Sheet, patch: Patch): ReadonlyArray<readonly [number, number]> {
  const u0 = patch.x / sheet.w;
  const u1 = (patch.x + patch.w) / sheet.w;
  const v1 = 1 - patch.y / sheet.h;
  const v0 = 1 - (patch.y + patch.h) / sheet.h;
  const [a, b] = patch.flip ? [u1, u0] : [u0, u1];
  return [
    [a, v0],
    [b, v0],
    [b, v1],
    [a, v1],
  ];
}

export class Parts {
  readonly boxes: Box[] = [];
  private readonly underside: Patch;

  constructor(readonly sheet: Sheet) {
    this.underside = sheet.patch(1, 1);
    this.underside.fill(0x202024);
  }

  box(bone: BoneId, at: Box['at'], size: Box['size']): Box {
    const [w, h, d] = size;
    const { sheet } = this;
    const box: Box = {
      bone,
      at,
      size,
      faces: {
        front: sheet.patch(w, h),
        back: sheet.patch(w, h),
        px: sheet.patch(d, h),
        nx: sheet.patch(d, h),
        top: sheet.patch(w, d),
      },
    };
    this.boxes.push(box);
    return box;
  }

  /** Gegenstück auf der anderen Körperseite: dieselben Bilder, gespiegelt aufgelegt (halbiert den Bogen). */
  mirror(box: Box, bone: BoneId): Box {
    const { front, back, px, nx, top } = box.faces;
    const mirrored: Box = {
      bone,
      at: [-box.at[0], box.at[1], box.at[2]],
      size: box.size,
      faces: { front: front.flipped(), back: back.flipped(), px: nx.flipped(), nx: px.flipped(), top: top.flipped() },
    };
    this.boxes.push(mirrored);
    return mirrored;
  }

  /** Alle Quader zu einem Netz mit Knochen-Zuordnung (jeder Punkt hängt zu 100 % an einem Knochen). */
  geometry(): BufferGeometry {
    const scale = 1 / FIGURE_DENSITY;
    const { sheet } = this;
    const position: number[] = [];
    const normal: number[] = [];
    const uv: number[] = [];
    const index: number[] = [];
    const skinIndex: number[] = [];
    const skinWeight: number[] = [];

    type Vec = readonly [number, number, number];
    const quad = (corners: readonly [Vec, Vec, Vec, Vec], n: Vec, patch: Patch, bone: number): void => {
      const base = position.length / 3;
      const corner = patchUv(sheet, patch);
      corners.forEach((c, i) => {
        position.push(c[0], c[1], c[2]);
        normal.push(n[0], n[1], n[2]);
        uv.push(corner[i][0], corner[i][1]);
        skinIndex.push(bone, 0, 0, 0);
        skinWeight.push(1, 0, 0, 0);
      });
      index.push(base, base + 1, base + 2, base, base + 2, base + 3);
    };

    for (const box of this.boxes) {
      const bone = BONE_IDS.indexOf(box.bone);
      const x0 = (box.at[0] - box.size[0] / 2) * scale;
      const x1 = (box.at[0] + box.size[0] / 2) * scale;
      const y0 = (box.at[1] - box.size[1] / 2) * scale;
      const y1 = (box.at[1] + box.size[1] / 2) * scale;
      const z0 = (box.at[2] - box.size[2] / 2) * scale;
      const z1 = (box.at[2] + box.size[2] / 2) * scale;
      const f = box.faces;
      quad(
        [
          [x0, y0, z1],
          [x1, y0, z1],
          [x1, y1, z1],
          [x0, y1, z1],
        ],
        [0, 0, 1],
        f.front,
        bone,
      );
      quad(
        [
          [x1, y0, z0],
          [x0, y0, z0],
          [x0, y1, z0],
          [x1, y1, z0],
        ],
        [0, 0, -1],
        f.back,
        bone,
      );
      quad(
        [
          [x1, y0, z1],
          [x1, y0, z0],
          [x1, y1, z0],
          [x1, y1, z1],
        ],
        [1, 0, 0],
        f.px,
        bone,
      );
      quad(
        [
          [x0, y0, z0],
          [x0, y0, z1],
          [x0, y1, z1],
          [x0, y1, z0],
        ],
        [-1, 0, 0],
        f.nx,
        bone,
      );
      quad(
        [
          [x0, y1, z1],
          [x1, y1, z1],
          [x1, y1, z0],
          [x0, y1, z0],
        ],
        [0, 1, 0],
        f.top,
        bone,
      );
      quad(
        [
          [x1, y0, z1],
          [x0, y0, z1],
          [x0, y0, z0],
          [x1, y0, z0],
        ],
        [0, -1, 0],
        this.underside,
        bone,
      );
    }

    const geometry = new BufferGeometry();
    geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
    geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
    geometry.setAttribute('uv', new Float32BufferAttribute(uv, 2));
    geometry.setAttribute('skinIndex', new Uint16BufferAttribute(skinIndex, 4));
    geometry.setAttribute('skinWeight', new Float32BufferAttribute(skinWeight, 4));
    geometry.setIndex(index);
    return geometry;
  }
}
