// Weiche Figur aus dem Code (Entscheidung des Spielers vom 13.12.2026: „nicht viereckig, nicht klobig, realistischer,
// Emotionen müssen stimmen“). Zwei Netze an einem Skelett:
// - Körper: Rumpf, Arme mit Fingern, Beine, Schuhe, Kleidung, Haare, Ohren, Mützen, Brille, Schmuck, Zubehör (Farben pro
//   Punkt, ein Draw Call).
// - Kopf: Gesicht mit gemalter Haut (Textur), Augäpfeln, Lidern, Mundhöhle, Zähnen, Bart und Maske, dazu Morph-Ziele für
//   die Mimik (ein Draw Call).
// Gang und Gesten kommen aus motion.ts wie bei den Quadern, darüber Körpersprache je Stimmung (`MOOD_POSTURE`). Die
// Mimik (expression.ts) bewegt Kiefer, Augen und Lider über Knochen, Mund und Brauen über die Morph-Ziele.

import {
  type BufferGeometry,
  DataTexture,
  Float32BufferAttribute,
  Group,
  LinearFilter,
  LinearMipmapLinearFilter,
  MeshStandardMaterial,
  type Object3D,
  RGBAFormat,
  SkinnedMesh,
  Sphere,
  SRGBColorSpace,
  UnsignedByteType,
  Vector3,
} from 'three';
import { keyedRandom, type Look } from '../../../core';
import { type DetailPlan, type FigureOptions, planDetails, wearsUniform } from '../details';
import { createFightControl } from '../fightControl';
import { gazeAt } from '../gaze';
import { createMotion, type Posture } from '../motion';
import type { Mood } from '../paintFace';
import { HAIR, PANTS, SHOES, skinColor, topColor, UNIFORM_PANTS } from '../palette';
import { createPhone } from '../props';
import { type Shape, shapeOf } from '../rig';
import { FIGURE_DENSITY } from '../sheet';
import type { Condition, Figure } from '../types';
import { buildBody } from './body';
import { createExpression, LID_CLOSED } from './expression';
import { buildHead, HEAD_TEXTURE, type HeadSpec, headSpec, MORPHS } from './head';
import { mixHex, SoftMesh, shadeHex } from './mesh';
import { paintHead } from './paintHead';
import { Raster } from './raster';
import { buildSoftRig, type SoftRig } from './rig';
import {
  buildAccessories,
  buildBeard,
  buildEarrings,
  buildEars,
  buildGlasses,
  buildHair,
  buildHat,
  buildMask,
  buildMouthItem,
  buildTopDetails,
  type WearInput,
} from './wear';

/** Größe des Kopfknochens gegenüber dem gebauten Kopf (der Kopf wächst um den Hals herum). */
const HEAD_SCALE = 1.07;

/** Körpersprache je Stimmung. */
export const MOOD_POSTURE: Record<Mood, Posture> = {
  neutral: { spine: 0, head: 0, armsOut: 0, elbows: 0, bounce: 0 },
  happy: { spine: -0.03, head: -0.06, armsOut: 0.02, elbows: 0.05, bounce: 0.35 },
  angry: { spine: 0.05, head: 0.1, armsOut: 0.12, elbows: 0.35, bounce: 0 },
  scared: { spine: 0.09, head: 0.06, armsOut: -0.04, elbows: 0.7, bounce: 0 },
  sad: { spine: 0.14, head: 0.26, armsOut: -0.03, elbows: 0, bounce: 0 },
};

export interface SoftFigureData {
  shape: Shape;
  plan: DetailPlan;
  spec: HeadSpec;
  body: SoftMesh;
  head: SoftMesh;
  /** Morph-Ziele des Kopfes (Pixel). */
  morphs: Float32Array[];
  /** Gemalte Haut; fehlt in der fernen Stufe (die nimmt die Textur der nahen). */
  skinTexture: Raster | null;
  pivots: { jaw: [number, number, number]; eyeL: [number, number, number]; eyeR: [number, number, number] };
  rng: () => number;
}

/** Was ohne Browser läuft: alle Netze, Gewichte, Morph-Ziele und die gemalte Haut. */
export function buildSoftFigureData(look: Look, key: string, options: FigureOptions = {}, level = 1): SoftFigureData {
  const rng = keyedRandom(`figure:${key}`);
  const detail = keyedRandom(`figure:${key}:details`);
  const faceRng = keyedRandom(`figure:${key}:soft-face`);
  const shape = shapeOf(look, rng, detail, options.build);
  const plan = planDetails(look, detail, options);

  // Farben wie bei den Quadern (gleicher Würfelfluss für Hose und Schuhe).
  const top = topColor(look);
  const matching = look.top === 'tracksuit' || look.top === 'suit';
  const rolledPants = matching ? shadeHex(top, 0.92) : PANTS[Math.floor(rng() * PANTS.length)];
  const uniform = wearsUniform(look);
  const pants = look.hat === 'police' ? UNIFORM_PANTS.police : uniform ? UNIFORM_PANTS.customs : rolledPants;
  const shoe =
    look.top === 'suit' || uniform
      ? SHOES[1]
      : look.top === 'tracksuit'
        ? SHOES[0]
        : SHOES[Math.floor(rng() * SHOES.length)];
  const skin = skinColor(look);
  const hair = HAIR[look.hairColor % HAIR.length];
  const under = look.top === 'suit' ? 0xe8e6e0 : [0xe6e4de, 0x2a2a30, 0x5a6070][Math.floor(faceRng() * 3)];

  const spec = headSpec(look, faceRng);
  const lipTint = look.skin >= 4 ? 0x6a3434 : 0xb4585c;
  const lip = mixHex(skin, lipTint, look.feminine ? 0.5 : 0.38);
  const head = buildHead(
    spec,
    {
      skin,
      lash: mixHex(hair, 0x101010, 0.6),
      teeth: 0xe6e0cc,
      gold: look.teeth,
    },
    level,
  );
  const body = new SoftMesh(level);
  const bodyBuild = buildBody(body, look, shape, { skin, top, pants, shoe, under });
  const wear: WearInput = { look, shape, spec, plan, body: bodyBuild, skin, hair, top, detail: faceRng };
  buildBeard(head.mesh, wear);
  buildMask(head.mesh, wear);
  buildMouthItem(head.mesh, wear);
  buildEars(body, wear);
  buildHair(body, wear);
  buildHat(body, wear);
  buildGlasses(body, wear);
  buildEarrings(body, wear);
  buildTopDetails(body, wear);
  buildAccessories(body, wear);
  const skinTexture = level >= 1 ? paintHead(look, { skin, hair, lip }, faceRng) : null;
  return {
    shape,
    plan,
    spec,
    body,
    head: head.mesh,
    morphs: head.morphs(),
    skinTexture,
    pivots: head.pivots,
    rng,
  };
}

// ---------------------------------------------------------------------------------------------------- Material

/** Rauheit und Nachtlicht pro Punkt (Attribut `surface`): ein Programm für alle Figuren, Werte je Material. */
function softMaterial(map: DataTexture | null): { material: MeshStandardMaterial; lift: { value: number } } {
  const lift = { value: 0 };
  const material = new MeshStandardMaterial({ vertexColors: true, map, roughness: 1, metalness: 0 });
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uLift = lift;
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nattribute vec2 surface;\nvarying vec2 vSurface;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvSurface = surface;');
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', '#include <common>\nvarying vec2 vSurface;\nuniform float uLift;')
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = vSurface.x;')
      .replace(
        '#include <emissivemap_fragment>',
        '#include <emissivemap_fragment>\ntotalEmissiveRadiance += diffuseColor.rgb * vSurface.y * uLift * 0.32;',
      );
  };
  material.customProgramCacheKey = () => 'soft-figure';
  return { material, lift };
}

function skinMap(raster: Raster): DataTexture {
  const texture = new DataTexture(raster.toBytes(), raster.w, raster.h, RGBAFormat, UnsignedByteType);
  texture.colorSpace = SRGBColorSpace;
  texture.magFilter = LinearFilter;
  texture.minFilter = LinearMipmapLinearFilter;
  texture.generateMipmaps = true;
  texture.anisotropy = 4;
  texture.needsUpdate = true;
  return texture;
}

// ------------------------------------------------------------------------------------------------------ Figur

/** Zuletzt gesehene Hauptkamera (für Schattenbilder, die vor dem Hauptbild gezeichnet werden). */
const viewer = new Vector3(0, 1.7, 0);

/** Ab diesem Abstand (Meter) zeichnet die Figur ihre ferne Stufe. */
export const FAR_DISTANCE = 10;
/** Teilungen der fernen Stufe gegenüber der nahen. */
export const FAR_LEVEL = 0.45;

/** Weißes Feld, falls keine Haut gemalt wurde (kommt bei der nahen Stufe nicht vor). */
function paintFallback(): Raster {
  return new Raster(4, 4);
}

export function createSoftFigure(look: Look, key: string, options: FigureOptions = {}): Figure {
  const data = buildSoftFigureData(look, key, options);
  const { shape } = data;
  const rig: SoftRig = buildSoftRig(shape, data.pivots);

  const headGeometryOf = (d: SoftFigureData): BufferGeometry => {
    const g = d.head.geometry();
    g.morphAttributes.position = d.morphs.map(
      (arr) =>
        new Float32BufferAttribute(
          arr.map((v) => v / FIGURE_DENSITY),
          3,
        ),
    );
    g.morphTargetsRelative = true;
    return g;
  };
  // Faust: Morph-Ziel der Finger im Körpernetz (ein Wert für beide Hände).
  const bodyGeometryOf = (d: SoftFigureData): BufferGeometry => {
    const g = d.body.geometry();
    g.morphAttributes.position = [
      new Float32BufferAttribute(
        d.body.fist.map((v) => v / FIGURE_DENSITY),
        3,
      ),
    ];
    g.morphTargetsRelative = true;
    return g;
  };
  const near = { body: bodyGeometryOf(data), head: headGeometryOf(data) };
  // Ferne Stufe: gleiche Figur mit weniger Teilungen, erst gebaut, wenn sie gebraucht wird.
  let far: { body: BufferGeometry; head: BufferGeometry } | null = null;
  let isFar = false;

  const bodyMat = softMaterial(null);
  const texture = skinMap(data.skinTexture ?? paintFallback());
  const headMat = softMaterial(texture);

  const bodyMesh = new SkinnedMesh(near.body, bodyMat.material);
  const headMesh = new SkinnedMesh(near.head, headMat.material);
  bodyMesh.add(rig.root);
  const root = new Group();
  root.add(bodyMesh);
  root.add(headMesh);
  root.updateMatrixWorld(true);
  bodyMesh.bind(rig.skeleton);
  // Der Kopf ist einen Hauch größer als gemessen (Kopf zu Körper etwa 1 : 7,3): Mit kleinem Kopf wirkt der Rumpf klobig.
  rig.bones.head.scale.setScalar(HEAD_SCALE);
  headMesh.bind(rig.skeleton);
  headMesh.updateMorphTargets();
  bodyMesh.updateMorphTargets();
  // Großzügige Hülle (die Knochen bewegen das Netz), damit Figuren außerhalb des Bildes nicht gezeichnet werden.
  const hull = new Sphere(new Vector3(0, 0.95, 0), 1.35);
  for (const mesh of [bodyMesh, headMesh]) {
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.boundingSphere = hull.clone();
  }
  root.scale.setScalar(shape.scale);

  // Stufe nach Abstand zur Kamera (mit Spielraum, damit nichts flackert).
  const selfAt = new Vector3();
  const applyLevel = (): void => {
    selfAt.setFromMatrixPosition(root.matrixWorld);
    const d = viewer.distanceTo(selfAt);
    const wantFar = isFar ? d > FAR_DISTANCE - 2 : d > FAR_DISTANCE;
    if (wantFar === isFar) return;
    if (wantFar && !far) {
      const lean = buildSoftFigureData(look, key, options, FAR_LEVEL);
      far = { body: bodyGeometryOf(lean), head: headGeometryOf(lean) };
    }
    isFar = wantFar;
    const set = isFar && far ? far : near;
    bodyMesh.geometry = set.body;
    headMesh.geometry = set.head;
    // Ferne Figuren werfen keinen Schatten (das Schattenbild zeichnete jede Figur ein zweites Mal).
    bodyMesh.castShadow = !isFar;
    headMesh.castShadow = !isFar;
  };
  // Die Hauptkamera merkt sich jede gezeichnete Figur; entschieden wird in `update` (auch für Figuren außerhalb des
  // Bildes, die das Schattenbild sonst in voller Stufe zeichnen würde).
  bodyMesh.onBeforeRender = (_renderer, _scene, camera) => {
    if ((camera as { isPerspectiveCamera?: boolean }).isPerspectiveCamera)
      viewer.setFromMatrixPosition(camera.matrixWorld);
  };

  const motion = createMotion(rig, data.rng, { stoop: shape.stoop, bodyScale: shape.scale });
  const expression = createExpression(look, keyedRandom(`figure:${key}:mimik`));
  const influences = headMesh.morphTargetInfluences ?? [];

  const phone = createPhone();
  phone.object.position.set(0, -19 / FIGURE_DENSITY, 3.6 / FIGURE_DENSITY);
  phone.object.visible = false;
  rig.bones.elbowR.add(phone.object);

  // Blick: Ziel in Weltkoordinaten; der Kopf dreht sich in Grenzen, die Augen gehen den Rest.
  const target = new Vector3();
  let hasTarget = false;
  let lookYaw = 0;
  let lookPitch = 0;
  let lookWeight = 0;
  const headAt = new Vector3();
  const toTarget = new Vector3();
  const eyeLocal = new Vector3();
  let eyeYaw = 0;
  let eyePitch = 0;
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
      // Die Augen: Ziel im Raum des Kopfes, gemessen von der Augenmitte.
      eyeLocal.copy(target);
      rig.bones.head.worldToLocal(eyeLocal);
      eyeLocal.sub(rig.face.eyeL.position);
      eyeYaw = Math.atan2(eyeLocal.x, eyeLocal.z);
      eyePitch = Math.atan2(-eyeLocal.y, Math.hypot(eyeLocal.x, eyeLocal.z));
    }
    lookWeight += (goalWeight - lookWeight) * (1 - Math.exp(-dt * 5));
    if (lookWeight < 0.002 && goalWeight === 0) lookWeight = 0;
    motion.look(lookYaw, lookPitch, lookWeight);
  };

  // Zustand nach einem Kampf: Augen zu, Schmerz im Gesicht (gleitet weich hinüber).
  const goal: Condition = { shut: 0, pain: 0 };
  const cond: Condition = { shut: 0, pain: 0 };
  // Faust: 0 = Hand locker, 1 = geballt (beide Hände), weich nachgezogen.
  let fistGoal = 0;
  let fistNow = 0;
  const fight = createFightControl(
    rig,
    motion,
    (c) => Object.assign(goal, c),
    (amount) => {
      fistGoal = Math.min(1, Math.max(0, amount));
    },
  );
  const face = rig.face;
  const object: Object3D = root;
  return {
    kind: 'code',
    object,
    fight,
    height: (115 / FIGURE_DENSITY) * shape.scale,
    update(dt: number, speed: number): void {
      const step = Math.min(dt, 0.1);
      applyLevel();
      updateLook(step);
      motion.setHeading(object.rotation.y);
      motion.update(dt, speed);
      phone.object.visible =
        (motion.shown.kind === 'phone' || motion.shown.kind === 'film') && motion.shown.weight > 0.35;
      const talking = motion.shown.kind === 'talk' ? motion.shown.weight : 0;
      const pose = expression.update(step, {
        talking,
        gazeYaw: hasTarget ? eyeYaw : 0,
        gazePitch: hasTarget ? eyePitch : motion.shown.kind === 'phone' ? 0.3 : 0,
        gazeWeight: hasTarget ? lookWeight : motion.shown.kind === 'phone' ? motion.shown.weight : 0,
      });
      const k = 1 - Math.exp(-step * 9);
      cond.shut += (goal.shut - cond.shut) * k;
      cond.pain += (goal.pain - cond.pain) * k;
      if (cond.shut > 0.002 || cond.pain > 0.002) {
        // Bewusstlos: Lider zu, Kiefer locker, Blick nach oben gedreht; Schmerz: Brauen hoch, Mund gepresst, Lider zusammen.
        const { shut, pain } = cond;
        pose.lidUpper += (LID_CLOSED - pose.lidUpper) * shut + 0.3 * pain * (1 - shut);
        pose.lidLower += 0.2 * pain + 0.1 * shut;
        pose.jaw = pose.jaw * (1 - shut) + 0.07 * shut + 0.05 * pain;
        pose.eyePitch -= 0.25 * shut;
        pose.morphs.browInnerUp = Math.max(pose.morphs.browInnerUp, 0.9 * pain);
        pose.morphs.frown = Math.max(pose.morphs.frown, 0.65 * pain);
        pose.morphs.press = Math.max(pose.morphs.press, 0.45 * pain * (1 - shut));
      }
      MORPHS.forEach((id, i) => {
        influences[i] = pose.morphs[id];
      });
      fistNow += (fistGoal - fistNow) * (1 - Math.exp(-step * 22));
      if (Math.abs(fistGoal - fistNow) < 0.004) fistNow = fistGoal;
      const bodyInfluences = bodyMesh.morphTargetInfluences;
      if (bodyInfluences) bodyInfluences[0] = fistNow;
      face.jaw.rotation.x = pose.jaw;
      face.eyeL.rotation.set(pose.eyePitch, pose.eyeYaw, 0);
      face.eyeR.rotation.set(pose.eyePitch, pose.eyeYaw, 0);
      for (const lid of [face.lidUL, face.lidUR]) lid.rotation.set(pose.lidUpper, pose.eyeYaw * 0.35, 0);
      for (const lid of [face.lidLL, face.lidLR]) lid.rotation.set(-pose.lidLower, pose.eyeYaw * 0.25, 0);
    },
    gesture(kind, seconds, immediate): void {
      motion.gesture(kind, seconds, immediate);
    },
    lookAt(point: Vector3 | null): void {
      hasTarget = point !== null;
      if (point) target.copy(point);
    },
    setMood(next: Mood): void {
      expression.setMood(next);
      motion.setPosture(MOOD_POSTURE[next]);
    },
    setNightLift(amount: number): void {
      bodyMat.lift.value = amount;
      headMat.lift.value = amount;
    },
    dispose(): void {
      phone.dispose();
      near.body.dispose();
      near.head.dispose();
      far?.body.dispose();
      far?.head.dispose();
      bodyMat.material.dispose();
      headMat.material.dispose();
      texture.dispose();
      bodyMesh.skeleton.dispose();
    },
  };
}

export { HEAD_TEXTURE };
