// Figur aus einem freien Paket zum Vergleich mit der Figur aus dem Code: Quaternius „Ultimate Modular Men/Women“, CC0
// (Herkunft in public/game3d/models/LIZENZ.md). Glatt gefärbte Flächen ohne Textur, ein Skelett mit 62 Knochen und fertige
// Bewegungen (Idle, Walk). Farben von Haut, Haar und Oberteil lassen sich nach dem Look umfärben, das Gesicht nicht.

import {
  type AnimationAction,
  AnimationMixer,
  type Group,
  LoopOnce,
  LoopRepeat,
  type Material,
  type Mesh,
  type MeshStandardMaterial,
} from 'three';
import { type GLTF, GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone } from 'three/addons/utils/SkeletonUtils.js';
import { keyedRandom, type Look } from '../../core';
import type { Figure, GestureKind } from './types';

export type PackKind = 'man' | 'woman';

const FILES: Record<PackKind, string> = { man: 'quaternius-hoodie-mann.glb', woman: 'quaternius-casual-frau.glb' };
/** Tempo in m/s, bei dem der Schritt der Bewegung „Walk“ zu den Füßen passt (die Frau läuft im Paket langsamer). */
const CLIP_SPEED: Record<PackKind, number> = { man: 1.3, woman: 1.04 };
/** Größe, auf die die Figuren gebracht werden, damit sie neben denen aus dem Code stehen können. */
const HEIGHT = 1.78;
const PACK_HEIGHT = 1.83;

const SKIN = [0xefcdb0, 0xe0b18f, 0xc8946c, 0xa5704b, 0x815034, 0x5a3623];
const HAIR = [0x1a1514, 0x35241a, 0x5f3f28, 0xc6a35c, 0x9d4327, 0x8f8f8f, 0xe1ded6];
const TOP = [0x22304c, 0x1b1b20, 0x565c66, 0x4f5a3e, 0x672632, 0xbf9834, 0xe4e0d8, 0x1d575c];

/** Welche Bewegung des Pakets zu welcher Geste passt; Handy und Reden gibt es dort nicht. */
const GESTURE_CLIPS: Partial<Record<GestureKind, string>> = { wave: 'Wave', give: 'Interact' };

const loaded = new Map<PackKind, Promise<GLTF>>();

function load(kind: PackKind): Promise<GLTF> {
  let promise = loaded.get(kind);
  if (!promise) {
    // Die Seite liegt unter /3d/, die Modelle unter /game3d/models/ (public).
    const url = new URL(`../game3d/models/${FILES[kind]}`, window.location.href).href;
    promise = new GLTFLoader().loadAsync(url);
    loaded.set(kind, promise);
  }
  return promise;
}

/** Welche Teile des Looks die Paket-Figur übernimmt: Hautton, Haarfarbe, Farbe des Oberteils. */
export type PackLook = Partial<Pick<Look, 'skin' | 'hairColor' | 'topColor'>>;

export async function createPackFigure(kind: PackKind, key: string, look: PackLook = {}): Promise<Figure> {
  const gltf = await load(kind);
  const root = clone(gltf.scene) as Group;
  const materials: MeshStandardMaterial[] = [];
  root.traverse((node) => {
    const mesh = node as Mesh;
    if (!mesh.isMesh) return;
    const own = (Array.isArray(mesh.material) ? mesh.material : [mesh.material]).map((m: Material) => m.clone());
    mesh.material = Array.isArray(mesh.material) ? own : own[0];
    materials.push(...(own as MeshStandardMaterial[]));
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    // Die Hülle des Netzes kennt die Bewegung der Knochen nicht.
    mesh.frustumCulled = false;
  });
  for (const material of materials) {
    material.roughness = 0.92;
    material.metalness = 0;
    if (material.name === 'Skin' && look.skin !== undefined) material.color.set(SKIN[look.skin % SKIN.length]);
    if (material.name.startsWith('Hair') && look.hairColor !== undefined) {
      material.color.set(HAIR[look.hairColor % HAIR.length]);
    }
    if ((material.name === 'Purple' || material.name === 'Orange') && look.topColor !== undefined) {
      material.color.set(TOP[look.topColor % TOP.length]);
    }
  }
  root.scale.setScalar(HEIGHT / PACK_HEIGHT);

  const rng = keyedRandom(`pack:${key}`);
  const mixer = new AnimationMixer(root);
  const find = (name: string) => gltf.animations.find((clip) => clip.name === name);
  const idleClip = find('Idle_Neutral') ?? find('Idle');
  const walkClip = find('Walk');
  const idle = idleClip ? mixer.clipAction(idleClip) : null;
  const walk = walkClip ? mixer.clipAction(walkClip) : null;
  for (const action of [idle, walk]) {
    if (!action) continue;
    action.play();
    action.time = rng() * action.getClip().duration;
  }
  let weight = 0;

  // Gesten: Die Bewegung läuft einmal und blendet über Gehen und Stehen.
  const gestures = new Map<GestureKind, AnimationAction>();
  for (const [name, clipName] of Object.entries(GESTURE_CLIPS) as Array<[GestureKind, string]>) {
    const clip = find(clipName);
    if (!clip) continue;
    const action = mixer.clipAction(clip);
    action.setLoop(LoopOnce, 1);
    action.clampWhenFinished = true;
    action.setEffectiveWeight(0);
    action.play();
    gestures.set(name, action);
  }
  let shown: AnimationAction | null = null;
  let gestureWeight = 0;
  let gestureLeft = 0;

  return {
    kind: 'pack',
    object: root,
    height: HEIGHT,
    update(dt: number, speed: number): void {
      weight += (Math.min(1, speed / 0.8) - weight) * Math.min(1, dt * 8);
      gestureLeft -= dt;
      const goal = shown && gestureLeft > 0 ? 1 : 0;
      gestureWeight += (goal - gestureWeight) * Math.min(1, dt * 7);
      if (goal === 0 && gestureWeight < 0.01) gestureWeight = 0;
      idle?.setEffectiveWeight((1 - weight) * (1 - gestureWeight));
      walk?.setEffectiveWeight(weight * (1 - gestureWeight));
      shown?.setEffectiveWeight(gestureWeight);
      walk?.setEffectiveTimeScale(speed > 0.05 ? speed / CLIP_SPEED[kind] : 1);
      mixer.update(dt);
    },
    gesture(gesture: GestureKind | null, seconds?: number): void {
      const next = gesture ? (gestures.get(gesture) ?? null) : null;
      if (shown && shown !== next) shown.setEffectiveWeight(0);
      shown = next;
      if (!shown) {
        gestureLeft = 0;
        return;
      }
      // Länger gehalten als die Bewegung dauert (etwa im Labor): wiederholen, statt in der Endhaltung stehen zu bleiben.
      const duration = shown.getClip().duration;
      const held = seconds !== undefined && seconds > duration;
      shown.setLoop(held ? LoopRepeat : LoopOnce, held ? Number.POSITIVE_INFINITY : 1);
      shown.reset();
      shown.play();
      gestureLeft = seconds ?? Math.min(3.2, duration);
    },
    // Die Figuren aus dem Paket sehen nicht hin: Ihr Skelett hat keinen Kopfknochen, den wir ansprechen könnten.
    lookAt(): void {},
    setMood(): void {},
    // Nur die Hautfläche (Gesicht, Hände) leuchtet mit einem Bruchteil ihrer Farbe.
    setNightLift(amount: number): void {
      for (const material of materials) {
        if (material.name === 'Skin') material.emissive.copy(material.color).multiplyScalar(0.38 * amount);
      }
    },
    dispose(): void {
      mixer.stopAllAction();
      for (const material of materials) material.dispose();
    },
  };
}
