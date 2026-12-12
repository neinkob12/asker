// Figur aus dem Code: ein kantiger Mensch aus Quadern mit Pixel-Textur, gemalt aus dem Look-System des Spiels (Hautton,
// Gesicht, Frisur, Bart, Brille, Mütze, Oberteil, Schmuck). Dreizehn Knochen (rig.ts), jeder Quader hängt fest an einem;
// Gang, Stand und Gesten rechnet motion.ts von Hand. Ein Netz, ein Material, ein Draw Call pro Figur, etwa 700 Dreiecke.

import {
  CanvasTexture,
  Group,
  LinearMipmapLinearFilter,
  MeshStandardMaterial,
  NearestFilter,
  SkinnedMesh,
  SRGBColorSpace,
} from 'three';
import { keyedRandom, type Look } from '../../core';
import { type Color, shade } from '../textures/pixels';
import { createMotion } from './motion';
import { type Body, paintFigure } from './paint';
import { Parts } from './parts';
import { createPhone } from './props';
import { buildRig, FOOT, type Shape, shapeOf } from './rig';
import { FIGURE_DENSITY, Sheet } from './sheet';
import type { Figure } from './types';

export type { Shape } from './rig';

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

/** Hautton und Farbe des Oberteils eines Looks (auch für die Arme in Ego-Sicht). */
export const skinColor = (look: Look): Color => SKIN[Math.min(SKIN.length - 1, Math.max(0, look.skin))];
export const topColor = (look: Look): Color => TOP[look.topColor % TOP.length];

/** Körpergröße in Pixeln des Bogens (Fußsohle bis Scheitel ohne Mütze). */
const HEIGHT_PX = 115;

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
  // Das Schienbein reicht zwei Pixel in den Schuh hinein, damit beim Abrollen des Fußes keine Lücke am Knöchel aufgeht.
  const shin = parts.box('kneeL', [legX, 16, 0], [shape.legW - 2, 24, 9]);
  // Der Schuh hängt am Fußknochen (Gelenk am Knöchel) und ist einen Pixel breiter als das Bein.
  const shoe = parts.box(
    'footL',
    [legX, (FOOT.sole + 1) / 2, 3.5],
    [shape.legW - 1, FOOT.sole + 1, FOOT.heel + FOOT.toe],
  );
  parts.mirror(upperArm, 'armR');
  parts.mirror(foreArm, 'elbowR');
  parts.mirror(hand, 'elbowR');
  parts.mirror(thigh, 'legR');
  parts.mirror(shin, 'kneeR');
  parts.mirror(shoe, 'footR');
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

  const top = topColor(look);
  const matching = look.top === 'tracksuit' || look.top === 'suit';
  const pants = matching ? shade(top, 0.92) : PANTS[Math.floor(rng() * PANTS.length)];
  const shoe =
    look.top === 'suit' ? SHOES[1] : look.top === 'tracksuit' ? SHOES[0] : SHOES[Math.floor(rng() * SHOES.length)];
  paintFigure({
    look,
    rng,
    parts,
    body,
    skin: skinColor(look),
    hair: HAIR[look.hairColor % HAIR.length],
    top,
    pants,
    shoe,
  });
  liftFace(body);
  sheet.bleed();
  return { parts, sheet, shape, rng };
}

/** Anteil der eigenen Farbe, mit dem Gesicht und Hände im Dunkeln mitleuchten (in der Figur nach Tageszeit skaliert). */
const FACE_LIFT = 0.38;

/** Gesicht (vorn und seitlich) und Hände leuchten ein wenig mit, sonst sind sie bei Nacht nur dunkle Flecken. */
function liftFace(body: Body): void {
  const { front, px, nx } = body.head.faces;
  front.lift(FACE_LIFT);
  px.lift(FACE_LIFT * 0.8);
  nx.lift(FACE_LIFT * 0.8);
  for (const patch of [body.hand.faces.front, body.hand.faces.back, body.hand.faces.px, body.hand.faces.nx]) {
    patch.lift(FACE_LIFT * 0.8);
  }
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

  // Skelett und Netz.
  const rig = buildRig(shape);
  const geometry = parts.geometry();
  const mesh = new SkinnedMesh(geometry, material);
  mesh.add(rig.root);
  mesh.updateMatrixWorld(true);
  mesh.bind(rig.skeleton);
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  // Die Hülle des Netzes kennt die Bewegung der Knochen nicht.
  mesh.frustumCulled = false;
  const root = new Group();
  root.add(mesh);
  root.scale.setScalar(shape.scale);

  const motion = createMotion(rig, rng);
  // Das Handy liegt in der rechten Hand und ist nur bei der Geste „Handy“ zu sehen.
  const phone = createPhone();
  phone.object.position.set(0, -19 / FIGURE_DENSITY, 3.6 / FIGURE_DENSITY);
  phone.object.visible = false;
  rig.bones.elbowR.add(phone.object);

  return {
    kind: 'code',
    object: root,
    height: (HEIGHT_PX / FIGURE_DENSITY) * shape.scale,
    update(dt: number, speed: number): void {
      motion.update(dt, speed);
      phone.object.visible = motion.shown.kind === 'phone' && motion.shown.weight > 0.35;
    },
    gesture(kind, seconds): void {
      motion.gesture(kind, seconds);
    },
    setNightLift(amount: number): void {
      // Die Leuchtschicht trägt das Gesichtslicht und die Glut; am Tag ist beides unsichtbar.
      material.emissiveIntensity = amount;
    },
    dispose(): void {
      phone.dispose();
      geometry.dispose();
      material.dispose();
      texture.dispose();
      glowTexture.dispose();
      mesh.skeleton.dispose();
    },
  };
}
