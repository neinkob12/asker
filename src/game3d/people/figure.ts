// Figur aus dem Code: ein kantiger Mensch aus Quadern mit Pixel-Textur, gemalt aus dem Look-System des Spiels (Hautton,
// Gesicht, Frisur, Bart, Brille, Mütze, Oberteil, Schmuck). Dreizehn Knochen (rig.ts), jeder Quader hängt fest an einem;
// Gang, Stand und Gesten rechnet motion.ts von Hand. Ein Netz, ein Material, ein Draw Call pro Figur, rund tausend Dreiecke.
//
// Details: echte Nase und Ohren, Finger, Körperbau (schmal bis kräftig, Bauch, Haltung), Kragen, Schuhkappen, Zubehör
// (details.ts). Das Gesicht lebt: Es blinzelt und bewegt beim Reden den Mund (face.ts), der Kopf folgt einem Ziel (lookAt).

import {
  type BufferAttribute,
  CanvasTexture,
  Group,
  LinearMipmapLinearFilter,
  MeshStandardMaterial,
  NearestFilter,
  SkinnedMesh,
  SRGBColorSpace,
  Vector3,
} from 'three';
import { keyedRandom, type Look } from '../../core';
import { type Color, shade } from '../textures/pixels';
import { type DetailPlan, type FigureOptions, planDetails, wearsUniform } from './details';
import { createFaceDriver } from './face';
import { gazeAt } from './gaze';
import { createMotion } from './motion';
import { paintFigure } from './paint';
import type { FaceFrame, FrameName, Mood } from './paintFace';
import { type Body, earsCovered, liftDark } from './paintKit';
import { Parts, patchUv } from './parts';
import { createPhone } from './props';
import { buildRig, FOOT, type Shape, shapeOf } from './rig';
import { FIGURE_DENSITY, Sheet } from './sheet';
import type { Figure } from './types';

export type { FigureOptions } from './details';
export type { Shape } from './rig';

const hex = (value: string): Color => Number.parseInt(value.slice(1), 16);
// Dieselben Farben wie die Porträts im Handy (src/ui, LOOK_COLORS): Eine Figur hat hier denselben Hautton wie dort.
const SKIN = ['#efcdb0', '#e0b18f', '#c8946c', '#a5704b', '#815034', '#5a3623'].map(hex);
const HAIR = ['#1a1514', '#35241a', '#5f3f28', '#c6a35c', '#9d4327', '#8f8f8f', '#e1ded6'].map(hex);
const TOP = ['#22304c', '#1b1b20', '#565c66', '#4f5a3e', '#672632', '#bf9834', '#e4e0d8', '#1d575c'].map(hex);
const PANTS = [0x2b3a57, 0x1c1c20, 0x4a4d55, 0x6b6249, 0x3d4632, 0x4a3a2c];
/** Dienstkleidung hat feste Hosen: Polizei dunkelblau, Zoll dunkelgrün. */
const UNIFORM_PANTS = { police: 0x232a42, customs: 0x2b392f };
const SHOES = [
  { upper: 0xe6e6e6, sole: 0xa8a8a8 },
  { upper: 0x1c1c20, sole: 0x34343a },
  { upper: 0x6a4a2c, sole: 0x1e1a16 },
];

/** Hautton und Farbe des Oberteils eines Looks (auch für die Arme in Ego-Sicht). */
export const skinColor = (look: Look): Color => SKIN[Math.min(SKIN.length - 1, Math.max(0, look.skin))];
export const topColor = (look: Look): Color => liftDark(TOP[look.topColor % TOP.length]);

/** Körpergröße in Pixeln des Bogens (Fußsohle bis Scheitel ohne Mütze). */
const HEIGHT_PX = 115;

/** Körperteile: links angelegt, rechts als Spiegelbild mit denselben Bildern. Der Kopf muss der erste Quader sein. */
function buildBody(parts: Parts, shape: Shape, look: Look): Body {
  const armX = shape.torsoW / 2 + shape.armW / 2 + 0.2;
  const legX = shape.legW / 2 + 0.6;
  const hw = shape.headW;
  const head = parts.box('head', [0, 107, 0.5], [hw, 14, 13]);
  const neck = parts.box('head', [0, 98.5, 0], [6, 4, 6]);
  // Die Nase steht gut anderthalb Pixel vor dem Gesicht; breiter bei runden und kantigen Gesichtern.
  const noseW = { narrow: 2, oval: 2.4, round: 2.8, square: 2.6 }[look.face];
  const nose = parts.box('head', [0, 105.5, 7.7], [noseW, 3, 1.8]);
  // Ohren: etwas hinter der Mitte, auf Höhe von Nase und Mund. Haare und Kapuze können sie verdecken.
  const ears = earsCovered(look);
  const earX = hw / 2 + 0.4;
  const ear = ears ? null : parts.box('head', [earX, 106, 0], [2, 3.6, 2.6]);
  const earRight = ears ? null : parts.box('head', [-earX, 106, 0], [2, 3.6, 2.6]);
  const torso = parts.box('spine', [0, 82, 0], [shape.torsoW, 30, shape.torsoD]);
  const belly =
    shape.belly > 0
      ? parts.box(
          'spine',
          [0, 72.5, shape.torsoD / 2 + shape.belly / 2 - 0.4],
          [shape.torsoW - 1, 11, shape.belly + 0.8],
        )
      : null;
  const pelvis = parts.box('hips', [0, 60.5, 0], [shape.pelvisW, 13, Math.max(14, shape.torsoD)]);
  // Arme sind in der Tiefe nie schmaler als sechs Pixel; in dicker Kleidung auch nicht schmaler als breit.
  const armD = Math.max(6, shape.armW);
  const upperArm = parts.box('armL', [armX, 85.5, 0], [shape.armW, 19, armD]);
  const foreArm = parts.box('elbowL', [armX, 67, 0], [shape.armW - 1, 18, armD]);
  // Hand: Handfläche, Fingerblock leicht nach vorn gekrümmt und der Daumen vorn innen. Die Handfläche zeigt zum Bein.
  const hand = parts.box('elbowL', [armX - 0.2, 56.2, 0.3], [3.8, 3.6, 5.4]);
  const fingers = parts.box('elbowL', [armX - 0.5, 52.6, 0.7], [3.4, 4.2, 4.8]);
  const thumb = parts.box('elbowL', [armX - 1.6, 55.2, 3.6], [1.7, 3.4, 1.8]);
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
  parts.mirror(fingers, 'elbowR');
  parts.mirror(thumb, 'elbowR');
  parts.mirror(thigh, 'legR');
  parts.mirror(shin, 'kneeR');
  parts.mirror(shoe, 'footR');
  return {
    head,
    neck,
    nose,
    ear,
    earRight,
    torso,
    belly,
    pelvis,
    upperArm,
    foreArm,
    hand,
    fingers,
    thumb,
    thigh,
    shin,
    shoe,
  };
}

/** Was ohne Browser läuft (und sich testen lässt): Quader, Maße, Plan des Zubehörs, der bemalte Bogen und die Gesichtsbilder. */
export function buildFigureData(
  look: Look,
  key: string,
  options: FigureOptions = {},
): {
  parts: Parts;
  sheet: Sheet;
  shape: Shape;
  rng: () => number;
  frames: FaceFrame[];
  plan: DetailPlan;
  body: Body;
} {
  const rng = keyedRandom(`figure:${key}`);
  // Zubehör und Einzelheiten haben ihren eigenen Strom: Ein neues Teil verschiebt nie die Farben von Hose und Schuhen.
  const detail = keyedRandom(`figure:${key}:details`);
  const shape = shapeOf(look, rng, detail, options.build);
  const plan = planDetails(look, detail, options);
  const sheet = new Sheet();
  const parts = new Parts(sheet);
  const body = buildBody(parts, shape, look);

  const top = topColor(look);
  const matching = look.top === 'tracksuit' || look.top === 'suit';
  const rolledPants = matching ? shade(top, 0.92) : liftDark(PANTS[Math.floor(rng() * PANTS.length)]);
  const uniform = wearsUniform(look);
  const pants = look.hat === 'police' ? UNIFORM_PANTS.police : uniform ? UNIFORM_PANTS.customs : rolledPants;
  const shoe =
    look.top === 'suit' || uniform
      ? SHOES[1]
      : look.top === 'tracksuit'
        ? SHOES[0]
        : SHOES[Math.floor(rng() * SHOES.length)];
  const frames = paintFigure({
    look,
    rng,
    detail,
    parts,
    body,
    shape,
    plan,
    skin: skinColor(look),
    hair: liftDark(HAIR[look.hairColor % HAIR.length], 0x4a4036),
    top,
    pants,
    shoe: { upper: liftDark(shoe.upper), sole: shoe.sole },
  });
  liftFace(body, frames);
  sheet.bleed();
  return { parts, sheet, shape, rng, frames, plan, body };
}

/** Anteil der eigenen Farbe, mit dem Gesicht und Hände im Dunkeln mitleuchten (in der Figur nach Tageszeit skaliert). */
const FACE_LIFT = 0.38;

/** Gesicht (alle Bilder, die Seiten, Nase, Ohren) und Hände leuchten ein wenig mit, sonst sind sie bei Nacht dunkle Flecken. */
function liftFace(body: Body, frames: readonly FaceFrame[]): void {
  for (const frame of frames) frame.patch.lift(FACE_LIFT);
  const dim = FACE_LIFT * 0.8;
  const { px, nx } = body.head.faces;
  px.lift(dim);
  nx.lift(dim);
  for (const box of [body.nose, body.ear, body.earRight, body.hand, body.fingers, body.thumb]) {
    if (!box) continue;
    for (const patch of [box.faces.front, box.faces.back, box.faces.px, box.faces.nx]) patch.lift(dim);
  }
}

/** Baut eine Figur nach dem Look. `key` bestimmt alles, was der Look offen lässt (Hose, Schuhe, Körnung, Größe, Zubehör). */
export function createFigure(look: Look, key: string, options: FigureOptions = {}): Figure {
  const { parts, sheet, shape, rng, frames } = buildFigureData(look, key, options);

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

  // Das Gesicht: Die Vorderseite des Kopfes ist der erste Quader, seine vier ersten Punkte die Vorderfläche. Zum Blinzeln
  // und Reden wechseln wir nur deren Bildkoordinaten auf eines der vier Bilder.
  const uv = geometry.getAttribute('uv') as BufferAttribute;
  const corners = new Map<string, ReturnType<typeof patchUv>>(
    frames.map((frame) => [`${frame.mood}:${frame.name}`, patchUv(sheet, frame.patch)] as const),
  );
  let mood: Mood = 'neutral';
  let phase: FrameName = 'rest';
  let shownKey = 'neutral:rest';
  const showFrame = (name: FrameName): void => {
    phase = name;
    const key = `${mood}:${name}`;
    if (key === shownKey) return;
    const at = corners.get(key);
    if (!at) return;
    shownKey = key;
    for (let i = 0; i < 4; i++) uv.setXY(i, at[i][0], at[i][1]);
    uv.needsUpdate = true;
  };

  const motion = createMotion(rig, rng, { stoop: shape.stoop });
  const face = createFaceDriver(rng);
  // Das Handy liegt in der rechten Hand und ist nur bei der Geste „Handy“ zu sehen.
  const phone = createPhone();
  phone.object.position.set(0, -19 / FIGURE_DENSITY, 3.6 / FIGURE_DENSITY);
  phone.object.visible = false;
  rig.bones.elbowR.add(phone.object);

  // Blick: Ziel in Weltkoordinaten, daraus Drehung und Neigung des Kopfes, weich nachgezogen.
  const target = new Vector3();
  let hasTarget = false;
  let lookYaw = 0;
  let lookPitch = 0;
  let lookWeight = 0;
  const headAt = new Vector3();
  const toTarget = new Vector3();
  const updateLook = (dt: number): void => {
    let goalWeight = 0;
    if (hasTarget) {
      rig.bones.head.getWorldPosition(headAt);
      root.worldToLocal(headAt);
      toTarget.copy(target);
      root.worldToLocal(toTarget);
      const gaze = gazeAt(headAt, toTarget);
      if (gaze) {
        goalWeight = 1;
        const k = 1 - Math.exp(-dt * 7);
        lookYaw += (gaze.yaw - lookYaw) * k;
        lookPitch += (gaze.pitch - lookPitch) * k;
      }
    }
    lookWeight += (goalWeight - lookWeight) * (1 - Math.exp(-dt * 5));
    if (lookWeight < 0.002 && goalWeight === 0) lookWeight = 0;
    motion.look(lookYaw, lookPitch, lookWeight);
  };

  return {
    kind: 'code',
    object: root,
    height: (HEIGHT_PX / FIGURE_DENSITY) * shape.scale,
    update(dt: number, speed: number): void {
      updateLook(Math.min(dt, 0.1));
      motion.update(dt, speed);
      phone.object.visible = motion.shown.kind === 'phone' && motion.shown.weight > 0.35;
      showFrame(face.update(dt, motion.shown.kind === 'talk' ? motion.shown.weight : 0));
    },
    gesture(kind, seconds): void {
      motion.gesture(kind, seconds);
    },
    lookAt(point: Vector3 | null): void {
      hasTarget = point !== null;
      if (point) target.copy(point);
    },
    setMood(next: Mood): void {
      mood = next;
      showFrame(phase);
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
