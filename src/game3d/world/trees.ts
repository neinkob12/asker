// Straßenbäume: ein Stamm mit Ästen und eine Krone aus vielen kleinen Blätterbüscheln (Karten mit Durchsicht) um
// einen dunklen Kern, statt der früheren kantigen Ballen. Drei Wuchsformen, je eine instanzierte Geometrie (wenige
// Draw Calls), Farbe und Größe je Baum fest aus dem Schlüssel. Ein leichter Wind wiegt die Kronen.

import {
  type BufferGeometry,
  Color,
  DoubleSide,
  IcosahedronGeometry,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  PlaneGeometry,
  Quaternion,
  Vector3,
} from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { keyedRandom } from '../../core';
import { leafTexture } from '../textures/props';
import { limb, type PropContext, postCollider } from './placement';

export interface TreesResult {
  meshes: InstancedMesh[];
  count: number;
  update(time: number): void;
  dispose(): void;
}

/** Baum der Höhe 1 (Stamm bis zur Krone), Krone um (0, 1 + radius*0.5, 0) mit Radius 1. */
function buildVariant(seed: number): { wood: BufferGeometry; leaves: BufferGeometry } {
  const rng = keyedRandom(`tree-variant:${seed}`);
  const wood: BufferGeometry[] = [];
  const top = new Vector3(0, 1.15, 0);
  wood.push(limb(new Vector3(0, 0, 0), top, 0.055, 0.032).toNonIndexed());
  const crown = new Vector3(0, 1.55, 0);
  // Äste: vom oberen Stamm schräg nach außen in die Krone.
  const tips: Vector3[] = [];
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2 + rng() * 0.8;
    const tip = new Vector3(Math.cos(a) * (0.55 + rng() * 0.3), 1.6 + rng() * 0.5, Math.sin(a) * (0.55 + rng() * 0.3));
    const from = new Vector3(0, 0.95 + rng() * 0.2, 0);
    wood.push(limb(from, tip, 0.03, 0.008).toNonIndexed());
    tips.push(tip);
  }
  // Blätter: viele Büschel aus je drei gekreuzten Karten, dichter außen, um einen dunklen Kern.
  const cards: BufferGeometry[] = [];
  const core = new IcosahedronGeometry(0.62, 1);
  core.scale(1.05, 0.75, 1.05);
  core.translate(crown.x, crown.y + 0.05, crown.z);
  // Kern: dunkler, damit die Krone nicht durchsichtig wirkt (UVs in die Mitte eines Büschels).
  const coreFlat = core.toNonIndexed();
  const coreUv = coreFlat.getAttribute('uv');
  for (let i = 0; i < coreUv.count; i++) coreUv.setXY(i, 0.02 + (i % 3) * 0.01, 0.97);
  cards.push(coreFlat);
  const count = 90;
  for (let i = 0; i < count; i++) {
    // Punkt in einer abgeflachten Kugel, eher an der Oberfläche.
    const u = rng() * 2 - 1;
    const phi = rng() * Math.PI * 2;
    const rr = 0.6 + rng() ** 0.5 * 0.45;
    const s = Math.sqrt(1 - u * u);
    const p = new Vector3(Math.cos(phi) * s * rr, u * rr * 0.78, Math.sin(phi) * s * rr).add(crown);
    // Nah an einem Ast? Dann leicht dorthin ziehen (die Krone folgt den Ästen).
    const tip = tips[i % tips.length];
    p.lerp(tip, 0.18);
    const size = 0.34 + rng() * 0.26;
    for (let k = 0; k < 2; k++) {
      const card = new PlaneGeometry(size, size);
      // Die Ecke links oben der Blätter-Textur gehört dem Kern, die Karten lassen sie aus.
      const uv = card.getAttribute('uv');
      for (let j = 0; j < uv.count; j++) uv.setX(j, 0.1 + uv.getX(j) * 0.9);
      card.rotateY(rng() * Math.PI);
      card.rotateX((rng() - 0.5) * 1.2);
      card.translate(p.x, p.y, p.z);
      cards.push(card.toNonIndexed());
    }
  }
  // Normalen der Blätter zeigen nach außen (weiches Licht wie bei einer Kugel), nicht senkrecht zur Karte.
  const leaves = mergeGeometries(cards, false);
  for (const card of cards) card.dispose();
  const position = leaves.getAttribute('position');
  const normal = leaves.getAttribute('normal');
  const n = new Vector3();
  for (let i = 0; i < position.count; i++) {
    n.set(position.getX(i) - crown.x, (position.getY(i) - crown.y) * 1.4 + 0.3, position.getZ(i) - crown.z).normalize();
    normal.setXYZ(i, n.x, n.y, n.z);
  }
  const woodGeometry = mergeGeometries(wood, false);
  for (const piece of wood) piece.dispose();
  return { wood: woodGeometry, leaves };
}

const VARIANTS = 3;

export function buildTrees(ctx: PropContext): TreesResult {
  const { data } = ctx;
  const spots: { x: number; y: number }[] = [];
  for (let i = 0; i < data.trees.length; i += 2) {
    const x = data.trees[i];
    const y = data.trees[i + 1];
    if (ctx.buildings.find(x, y) >= 0 || ctx.walls.nearest(x, y, 1.2)) continue;
    if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 3)) continue;
    spots.push({ x, y });
  }
  const leafMap = leafTexture();
  const time = { value: 0 };
  const wind = (material: MeshStandardMaterial, amount: number) => {
    material.onBeforeCompile = (shader) => {
      shader.uniforms.uTime = time;
      shader.vertexShader = `uniform float uTime;\n${shader.vertexShader}`.replace(
        '#include <begin_vertex>',
        /* glsl */ `
          #include <begin_vertex>
          #ifdef USE_INSTANCING
            vec3 root = instanceMatrix[3].xyz;
          #else
            vec3 root = vec3(0.0);
          #endif
          float sway = max(0.0, position.y - 1.0) * ${amount.toFixed(3)};
          float phase = root.x * 0.37 + root.z * 0.23;
          transformed.x += sway * (sin(uTime * 1.3 + phase) * 0.6 + sin(uTime * 3.1 + phase * 2.0 + position.z * 3.0) * 0.25);
          transformed.z += sway * cos(uTime * 1.1 + phase * 1.3) * 0.4;
        `,
      );
    };
    material.customProgramCacheKey = () => `tree-wind-${amount}`;
  };
  const woodMaterial = new MeshStandardMaterial({ color: 0x4a3e34, roughness: 0.95 });
  const leafMaterial = new MeshStandardMaterial({
    map: leafMap,
    alphaTest: 0.45,
    side: DoubleSide,
    roughness: 0.82,
    metalness: 0,
  });
  wind(leafMaterial, 0.05);
  wind(woodMaterial, 0.02);

  const meshes: InstancedMesh[] = [];
  const byVariant: number[][] = Array.from({ length: VARIANTS }, () => []);
  spots.forEach((_, i) => {
    byVariant[Math.floor(keyedRandom(`tree:${data.id}:${i}:form`)() * VARIANTS)].push(i);
  });
  const matrix = new Matrix4();
  const quaternion = new Quaternion();
  const up = new Vector3(0, 1, 0);
  const tint = new Color();
  const bark = new Color();
  for (let v = 0; v < VARIANTS; v++) {
    const list = byVariant[v];
    if (list.length === 0) continue;
    const variant = buildVariant(v);
    const woods = new InstancedMesh(variant.wood, woodMaterial, list.length);
    const crowns = new InstancedMesh(variant.leaves, leafMaterial, list.length);
    list.forEach((index, k) => {
      const spot = spots[index];
      const rng = keyedRandom(`tree:${data.id}:${index}`);
      const ground = ctx.groundAt(spot.x, spot.y);
      // Größe des Baums (etwa 6 bis 9 Meter), etwas höher oder breiter.
      const spread = 2.5 + rng() * 0.9;
      const height = spread * (0.92 + rng() * 0.25);
      quaternion.setFromAxisAngle(up, rng() * Math.PI * 2);
      matrix.compose(new Vector3(spot.x, ground, -spot.y), quaternion, new Vector3(spread, height, spread));
      woods.setMatrixAt(k, matrix);
      crowns.setMatrixAt(k, matrix);
      // Grüntöne, gedämpft; ein paar Bäume schon gelblich (Herbst in der Südstadt).
      const autumn = rng() < 0.15 ? 0.5 + rng() * 0.4 : 0;
      tint.setRGB(0.42 + rng() * 0.12 + autumn * 0.35, 0.56 + rng() * 0.14, 0.3 + rng() * 0.08);
      crowns.setColorAt(k, tint);
      bark.setScalar(0.85 + rng() * 0.3);
      woods.setColorAt(k, bark);
      postCollider(ctx, spot.x, spot.y, 0.25);
      ctx.occupied.take(spot.x, spot.y, 0.9);
    });
    for (const mesh of [woods, crowns]) {
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      mesh.computeBoundingSphere();
      meshes.push(mesh);
    }
  }
  return {
    meshes,
    count: spots.length,
    update(t) {
      time.value = t;
    },
    dispose() {
      leafMap.dispose();
      woodMaterial.dispose();
      leafMaterial.dispose();
      for (const mesh of meshes) mesh.geometry.dispose();
    },
  };
}
