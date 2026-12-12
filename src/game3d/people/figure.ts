// Figur aus dem Code: ein kantiger Mensch aus Quadern mit Pixel-Textur, gemalt aus dem Look-System des Spiels (Hautton,
// Gesicht, Frisur, Bart, Brille, Mütze, Oberteil, Schmuck). Elf Knochen, jeder Quader hängt fest an einem; Gang und
// Ruhehaltung sind von Hand gerechnet. Ein Netz, ein Material, ein Draw Call pro Figur, etwa 700 Dreiecke.

import {
  Bone,
  CanvasTexture,
  Group,
  LinearMipmapLinearFilter,
  MeshStandardMaterial,
  NearestFilter,
  Skeleton,
  SkinnedMesh,
  SRGBColorSpace,
} from 'three';
import { keyedRandom, type Look } from '../../core';
import { type Color, shade } from '../textures/pixels';
import { type Body, paintFigure } from './paint';
import { BONE_IDS, type BoneId, Parts } from './parts';
import { FIGURE_DENSITY, Sheet } from './sheet';
import type { Figure } from './types';

const hex = (value: string): Color => Number.parseInt(value.slice(1), 16);
// Dieselben Farben wie die Porträts im Handy (src/ui, LOOK_COLORS): Eine Figur hat hier denselben Hautton wie dort.
const SKIN = ['#efcdb0', '#e0b18f', '#c8946c', '#a5704b', '#815034', '#5a3623'].map(hex);
const HAIR = ['#1a1514', '#35241a', '#5f3f28', '#c6a35c', '#9d4327', '#8f8f8f', '#e1ded6'].map(hex);
const TOP = ['#22304c', '#1b1b20', '#565c66', '#4f5a3e', '#672632', '#bf9834', '#e4e0d8', '#1d575c'].map(hex);
const PANTS = [0x2b3a57, 0x1c1c20, 0x4a4d55, 0x6b6249, 0x3d4632, 0x4a3a2c];
const SHOES = [
  { upper: 0xe6e6e6, sole: 0xa8a8a8 },
  { upper: 0x1c1c20, sole: 0x34343a },
  { upper: 0x6a4a2c, sole: 0x1e1a16 },
];

const PARENT: Record<BoneId, BoneId | null> = {
  hips: null,
  spine: 'hips',
  head: 'spine',
  armL: 'spine',
  elbowL: 'armL',
  armR: 'spine',
  elbowR: 'armR',
  legL: 'hips',
  kneeL: 'legL',
  legR: 'hips',
  kneeR: 'legR',
};

export interface Shape {
  torsoW: number;
  torsoD: number;
  pelvisW: number;
  armW: number;
  legW: number;
  headW: number;
  scale: number;
}

function shapeOf(look: Look, rng: () => number): Shape {
  const feminine = look.feminine;
  return {
    torsoW: feminine ? 20 : 23,
    torsoD: feminine ? 13 : 14,
    pelvisW: feminine ? 24 : 23,
    armW: feminine ? 5 : 6,
    legW: feminine ? 9 : 10,
    headW: { narrow: 11, oval: 12, round: 13, square: 13 }[look.face],
    scale: (feminine ? 0.95 : 1) * (0.97 + rng() * 0.07),
  };
}

/** Gelenke in der Grundhaltung, in Pixeln (x links der Figur, y von den Füßen, z nach vorn). */
function pivots(shape: Shape): Record<BoneId, readonly [number, number, number]> {
  const armX = shape.torsoW / 2 + shape.armW / 2 + 0.2;
  const legX = shape.legW / 2 + 0.6;
  return {
    hips: [0, 54, 0],
    spine: [0, 66, 0],
    head: [0, 97, 0],
    armL: [armX, 94, 0],
    elbowL: [armX, 76, 0],
    armR: [-armX, 94, 0],
    elbowR: [-armX, 76, 0],
    legL: [legX, 54, 0],
    kneeL: [legX, 28, 0],
    legR: [-legX, 54, 0],
    kneeR: [-legX, 28, 0],
  };
}

/** Körperteile: links angelegt, rechts als Spiegelbild mit denselben Bildern. */
function buildBody(parts: Parts, shape: Shape): Body {
  const armX = shape.torsoW / 2 + shape.armW / 2 + 0.2;
  const legX = shape.legW / 2 + 0.6;
  const head = parts.box('head', [0, 107, 0.5], [shape.headW, 14, 13]);
  const neck = parts.box('head', [0, 98.5, 0], [6, 4, 6]);
  const torso = parts.box('spine', [0, 82, 0], [shape.torsoW, 30, shape.torsoD]);
  const pelvis = parts.box('hips', [0, 60.5, 0], [shape.pelvisW, 13, 14]);
  const upperArm = parts.box('armL', [armX, 85.5, 0], [shape.armW, 19, 6]);
  const foreArm = parts.box('elbowL', [armX, 67, 0], [shape.armW - 1, 18, 6]);
  const hand = parts.box('elbowL', [armX, 55, 0.5], [shape.armW - 1, 6, 6]);
  const thigh = parts.box('legL', [legX, 41, 0], [shape.legW, 27, 11]);
  const shin = parts.box('kneeL', [legX, 17, 0], [shape.legW - 2, 22, 9]);
  const shoe = parts.box('kneeL', [legX, 3, 3.5], [shape.legW - 2, 6, 17]);
  parts.mirror(upperArm, 'armR');
  parts.mirror(foreArm, 'elbowR');
  parts.mirror(hand, 'elbowR');
  parts.mirror(thigh, 'legR');
  parts.mirror(shin, 'kneeR');
  parts.mirror(shoe, 'kneeR');
  return { head, neck, torso, pelvis, upperArm, foreArm, hand, thigh, shin, shoe };
}

/** Der Teil des Baus, der ohne Browser läuft (und sich testen lässt): Quader, Maße und der bemalte Bogen. */
export function buildFigureData(
  look: Look,
  key: string,
): { parts: Parts; sheet: Sheet; shape: Shape; rng: () => number } {
  const rng = keyedRandom(`figure:${key}`);
  const shape = shapeOf(look, rng);
  const sheet = new Sheet();
  const parts = new Parts(sheet);
  const body = buildBody(parts, shape);

  const top = TOP[look.topColor % TOP.length];
  const matching = look.top === 'tracksuit' || look.top === 'suit';
  const pants = matching ? shade(top, 0.92) : PANTS[Math.floor(rng() * PANTS.length)];
  const shoe =
    look.top === 'suit' ? SHOES[1] : look.top === 'tracksuit' ? SHOES[0] : SHOES[Math.floor(rng() * SHOES.length)];
  paintFigure({
    look,
    rng,
    parts,
    body,
    skin: SKIN[Math.min(SKIN.length - 1, Math.max(0, look.skin))],
    hair: HAIR[look.hairColor % HAIR.length],
    top,
    pants,
    shoe,
  });
  sheet.bleed();
  return { parts, sheet, shape, rng };
}

/** Baut eine Figur nach dem Look. `key` bestimmt alles, was der Look offen lässt (Hose, Schuhe, Körnung, Größe). */
export function createFigure(look: Look, key: string): Figure {
  const { parts, sheet, shape, rng } = buildFigureData(look, key);

  // Bilder: nah und fern sauber (Mip-Stufen), aus der Nähe scharfe Pixel.
  const texture = new CanvasTexture(sheet.color.toCanvas());
  const glowTexture = new CanvasTexture(sheet.glow.toCanvas());
  for (const t of [texture, glowTexture]) {
    t.colorSpace = SRGBColorSpace;
    t.magFilter = NearestFilter;
    t.minFilter = LinearMipmapLinearFilter;
    t.anisotropy = 4;
  }
  const material = new MeshStandardMaterial({
    map: texture,
    emissiveMap: glowTexture,
    emissive: 0xffffff,
    roughness: 0.92,
    metalness: 0,
  });

  // Skelett.
  const scale = 1 / FIGURE_DENSITY;
  const pivot = pivots(shape);
  const bones = new Map<BoneId, Bone>();
  for (const id of BONE_IDS) {
    const bone = new Bone();
    bone.name = id;
    bones.set(id, bone);
  }
  const bone = (id: BoneId): Bone => bones.get(id) as Bone;
  for (const id of BONE_IDS) {
    const p = pivot[id];
    const parent = PARENT[id];
    if (parent) {
      const q = pivot[parent];
      bone(id).position.set((p[0] - q[0]) * scale, (p[1] - q[1]) * scale, (p[2] - q[2]) * scale);
      bone(parent).add(bone(id));
    } else {
      bone(id).position.set(p[0] * scale, p[1] * scale, p[2] * scale);
    }
  }
  const geometry = parts.geometry();
  const mesh = new SkinnedMesh(geometry, material);
  mesh.add(bone('hips'));
  mesh.updateMatrixWorld(true);
  mesh.bind(new Skeleton(BONE_IDS.map(bone)));
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  // Die Hülle des Netzes kennt die Bewegung der Knochen nicht.
  mesh.frustumCulled = false;
  const root = new Group();
  root.add(mesh);
  root.scale.setScalar(shape.scale);

  // Bewegung von Hand: Ruhe (Atmen, Gewicht verlagern, umsehen) und Gehen (Schritt, Armschwung, Wippen).
  const hips = bone('hips');
  const spine = bone('spine');
  const head = bone('head');
  const baseY = pivot.hips[1] * scale;
  let time = rng() * 30;
  let phase = rng() * Math.PI * 2;
  let walk = 0;

  return {
    kind: 'code',
    object: root,
    height: 115 * scale * shape.scale,
    update(dt: number, speed: number): void {
      time += dt;
      walk += (Math.min(1, speed / 1.2) - walk) * Math.min(1, dt * 8);
      phase += dt * speed * 4.2;
      const amp = walk * Math.min(1.5, 0.75 + speed * 0.12);
      const s = Math.sin(phase);
      const c = Math.cos(phase);
      const idle = 1 - walk;
      const breath = Math.sin(time * 1.7);

      hips.position.y = baseY + walk * (Math.abs(c) * 0.026 - 0.013) + idle * breath * 0.0015;
      hips.rotation.z = walk * s * 0.045 + idle * Math.sin(time * 0.55) * 0.018;
      hips.rotation.y = walk * s * 0.08;
      spine.rotation.y = -walk * s * 0.14 + idle * Math.sin(time * 0.4) * 0.03;
      spine.rotation.x = 0.04 + idle * breath * 0.008 + walk * 0.05;
      head.rotation.y = idle * Math.sin(time * 0.37 + 1) * 0.35 + walk * s * 0.05;
      head.rotation.x = -0.02 + idle * Math.sin(time * 0.29) * 0.06 - walk * 0.03;

      bone('legL').rotation.x = -s * 0.6 * amp + idle * 0.02;
      bone('legR').rotation.x = s * 0.6 * amp - idle * 0.02;
      bone('kneeL').rotation.x = 0.04 + Math.max(0, c) * 0.95 * amp;
      bone('kneeR').rotation.x = 0.04 + Math.max(0, -c) * 0.95 * amp;
      bone('armL').rotation.x = s * 0.55 * amp + idle * breath * 0.01;
      bone('armR').rotation.x = -s * 0.55 * amp - idle * breath * 0.01;
      bone('armL').rotation.z = 0.05;
      bone('armR').rotation.z = -0.05;
      bone('elbowL').rotation.x = -(0.16 + 0.5 * Math.max(0, -s) * amp + idle * 0.03 * breath);
      bone('elbowR').rotation.x = -(0.16 + 0.5 * Math.max(0, s) * amp);
    },
    dispose(): void {
      geometry.dispose();
      material.dispose();
      texture.dispose();
      glowTexture.dispose();
      mesh.skeleton.dispose();
    },
  };
}
