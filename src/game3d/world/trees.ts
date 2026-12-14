// Straßenbäume: fünf echte Low-Poly-Modelle (Linde, Pappel, Platane, Ahorn, Birke), modelliert in Blender
// (`tools/build-trees.py`, Ausgabe `data/trees.json`): verzweigter Stamm mit Wurzelanlauf, Krone aus verbeulten
// Ikosphären, eine Farbe je Fläche, flach schattiert. Je Art eine instanzierte Geometrie für Stamm und Laub (wenige
// Draw Calls), Farbton und Größe je Baum fest aus dem Schlüssel. Ein leichter Wind wiegt die Kronen.

import {
  BufferGeometry,
  Color,
  Float32BufferAttribute,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  Quaternion,
  SRGBColorSpace,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import treeData from './data/trees.json';
import { type PropContext, postCollider } from './placement';

export interface TreesResult {
  meshes: InstancedMesh[];
  count: number;
  update(time: number): void;
  dispose(): void;
}

interface TreeModel {
  position: number[];
  color: number[];
}

/** Geometrie aus den Dreiecken des Modells: nicht indiziert (flache Normalen), Farbe je Fläche aus sRGB. */
function geometryOf(model: TreeModel): BufferGeometry {
  const geometry = new BufferGeometry();
  const count = model.position.length / 3;
  const position = new Float32Array(model.position.length);
  for (let i = 0; i < position.length; i++) position[i] = model.position[i] / 1000;
  const color = new Float32Array(count * 3);
  const c = new Color();
  for (let tri = 0; tri < count / 3; tri++) {
    c.setRGB(
      model.color[tri * 3] / 255,
      model.color[tri * 3 + 1] / 255,
      model.color[tri * 3 + 2] / 255,
      SRGBColorSpace,
    );
    for (let k = 0; k < 3; k++) {
      const v = (tri * 3 + k) * 3;
      color[v] = c.r;
      color[v + 1] = c.g;
      color[v + 2] = c.b;
    }
  }
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.computeVertexNormals();
  return geometry;
}

/** Farbstich des Laubs je Art (der Baum selbst variiert noch einmal fest aus dem Schlüssel). */
const LEAF_TINT: Record<string, [number, number, number]> = {
  linde: [0.72, 0.95, 0.5],
  pappel: [0.68, 0.92, 0.46],
  platane: [0.62, 0.86, 0.44],
  ahorn: [0.78, 0.9, 0.46],
  birke: [0.84, 1, 0.56],
};

const VARIANTS = treeData.variants.length;

export function buildTrees(ctx: PropContext): TreesResult {
  const { data } = ctx;
  const spots: { x: number; y: number }[] = [];
  for (let i = 0; i < data.trees.length; i += 2) {
    const x = data.trees[i];
    const y = data.trees[i + 1];
    if (ctx.buildings.find(x, y) >= 0 || ctx.walls.nearest(x, y, 1.2)) continue;
    if (ctx.doorZones.blocked(x, y, 0.6)) continue;
    if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 3)) continue;
    spots.push({ x, y });
  }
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
  const woodMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.95 });
  const leafMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.82, metalness: 0 });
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
    const model = treeData.variants[v];
    const variant = { wood: geometryOf(model.wood), leaves: geometryOf(model.leaves) };
    const woods = new InstancedMesh(variant.wood, woodMaterial, list.length);
    const crowns = new InstancedMesh(variant.leaves, leafMaterial, list.length);
    list.forEach((index, k) => {
      const spot = spots[index];
      const rng = keyedRandom(`tree:${data.id}:${index}`);
      const ground = ctx.groundAt(spot.x, spot.y);
      // Größe des Baums (etwa 6 bis 9 Meter), etwas höher oder breiter.
      const spread = 2.1 + rng() * 0.8;
      const height = spread * (0.92 + rng() * 0.25);
      quaternion.setFromAxisAngle(up, rng() * Math.PI * 2);
      matrix.compose(new Vector3(spot.x, ground, -spot.y), quaternion, new Vector3(spread, height, spread));
      woods.setMatrixAt(k, matrix);
      crowns.setMatrixAt(k, matrix);
      // Grüntöne, gedämpft; ein paar Bäume schon gelblich (Herbst in der Südstadt).
      const autumn = rng() < 0.08 ? 0.35 + rng() * 0.35 : 0;
      const [tr, tg, tb] = LEAF_TINT[model.name] ?? [0.7, 0.9, 0.5];
      const jitter = 0.9 + rng() * 0.2;
      tint.setRGB(
        Math.min(1, (tr + autumn * 0.4) * jitter),
        Math.min(1, (tg - autumn * 0.1) * (0.94 + rng() * 0.12)),
        Math.max(0, (tb - autumn * 0.25) * jitter),
      );
      crowns.setColorAt(k, tint);
      bark.setScalar(0.85 + rng() * 0.3);
      woods.setColorAt(k, bark);
      postCollider(ctx, spot.x, spot.y, 0.25, 'tree');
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
      woodMaterial.dispose();
      leafMaterial.dispose();
      for (const mesh of meshes) mesh.geometry.dispose();
    },
  };
}
