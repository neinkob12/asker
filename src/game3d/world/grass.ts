// Gras zum Anfassen: Büschel aus ein paar geknickten Halmen, instanziert auf allen Rasenflächen, dichter am Rand. Sie
// stehen nur im Nahbereich (bis rund 25 Meter, danach schrumpfen die Halme im Shader auf null und ganze Kacheln
// entfallen), weiter weg trägt die Rasentextur. Platz wird mit `keyedRandom` aus dem Kiez und der Fläche gewürfelt,
// nie mit Math.random.

import {
  BufferGeometry,
  Color,
  DoubleSide,
  Float32BufferAttribute,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  Object3D,
  Quaternion,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import { pointInRing, ringArea, ringBounds } from './geo';
import { LAYERS } from './layers';
import type { PropContext } from './placement';

/** Bis hierher stehen Halme (danach schrumpfen sie weg). */
export const GRASS_NEAR = 26;
/** Kacheln in Metern: Jede ist ein eigener Draw Call, solange sie in Reichweite liegt. */
const TILE = 40;
/** Büschel je Quadratmeter Rasen und je Meter Rand. */
const DENSITY = 1.6;
const EDGE_DENSITY = 2.4;
const MAX_TUFTS = 7000;
const BLADES = 7;

/** Ein Büschel: sieben Halme, jeder ein schmales Dreieck mit Knick, unten dunkel, oben hell. */
function tuftGeometry(): BufferGeometry {
  const rng = keyedRandom('grass:tuft');
  const position: number[] = [];
  const color: number[] = [];
  const base = new Color(0x2c4524);
  const tip = new Color(0x93b04c);
  for (let i = 0; i < BLADES; i++) {
    const angle = (i / BLADES) * Math.PI * 2 + rng() * 0.8;
    const lean = 0.025 + rng() * 0.06;
    const height = 0.15 + rng() * 0.13;
    const wide = 0.011 + rng() * 0.006;
    const cx = Math.cos(angle) * (0.015 + rng() * 0.025);
    const cz = Math.sin(angle) * (0.015 + rng() * 0.025);
    const tx = cx + Math.cos(angle) * lean;
    const tz = cz + Math.sin(angle) * lean;
    const px = -Math.sin(angle) * wide;
    const pz = Math.cos(angle) * wide;
    // Knick: Mittelpunkt auf halber Höhe, etwas weiter außen.
    const mx = cx + Math.cos(angle) * lean * 0.35;
    const mz = cz + Math.sin(angle) * lean * 0.35;
    const my = height * 0.55;
    // Zwei Dreiecke je Halm: Fuß–Mitte (Trapez) und Spitze.
    const verts: [number, number, number, number][] = [
      [cx - px, 0, cz - pz, 0],
      [cx + px, 0, cz + pz, 0],
      [mx + px * 0.6, my, mz + pz * 0.6, 0.5],
      [mx - px * 0.6, my, mz - pz * 0.6, 0.5],
      [tx, height, tz, 1],
    ];
    const tri = (a: number, b: number, c: number) => {
      for (const k of [a, b, c]) {
        const [x, y, z, t] = verts[k];
        position.push(x, y, z);
        const m = base.clone().lerp(tip, t);
        color.push(m.r, m.g, m.b);
      }
    };
    tri(0, 1, 2);
    tri(0, 2, 3);
    tri(3, 2, 4);
  }
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.computeVertexNormals();
  // Normalen nach oben ziehen: Gras wird weich beleuchtet, nicht wie lauter Messer.
  const normal = geometry.getAttribute('normal');
  for (let i = 0; i < normal.count; i++) {
    normal.setXYZ(i, normal.getX(i) * 0.35, 0.94, normal.getZ(i) * 0.35);
  }
  return geometry;
}

export interface GrassResult {
  meshes: InstancedMesh[];
  count: number;
  update(time: number, camera: { position: Vector3 }): void;
  dispose(): void;
}

/** Wird beim Bau aufgerufen: schreibt Büschel in die Kachel der Lage. */
export function buildGrass(ctx: PropContext): GrassResult {
  const { data } = ctx;
  const spots = new Map<string, { x: number; y: number; scale: number; tone: number; angle: number }[]>();
  const keyOf = (x: number, y: number) => `${Math.floor(x / TILE)}:${Math.floor(y / TILE)}`;
  let total = 0;
  const add = (x: number, y: number, scale: number, tone: number, angle: number) => {
    if (total >= MAX_TUFTS) return;
    const key = keyOf(x, y);
    const list = spots.get(key);
    if (list) list.push({ x, y, scale, tone, angle });
    else spots.set(key, [{ x, y, scale, tone, angle }]);
    total++;
  };
  data.green.forEach((area, index) => {
    const rng = keyedRandom(`grass:${data.id}:${index}`);
    const size = ringArea(area.ring);
    const box = ringBounds(area.ring);
    // Verstreut über die Fläche (nicht in den Löchern).
    const inside = (x: number, y: number) =>
      pointInRing(x, y, area.ring) && !(area.holes ?? []).some((hole) => pointInRing(x, y, hole));
    const want = Math.round(Math.abs(size) * DENSITY);
    for (let tries = 0, placed = 0; placed < want && tries < want * 6; tries++) {
      const x = box.x0 + rng() * (box.x1 - box.x0);
      const y = box.y0 + rng() * (box.y1 - box.y0);
      if (!inside(x, y)) continue;
      // Ungleichmäßig: in Flecken dichter, an Bäumen und Wegen (Trampelpfaden) lichter ginge später.
      if (rng() < 0.18) continue;
      add(x, y, 0.7 + rng() * 0.8, rng(), rng() * Math.PI * 2);
      placed++;
    }
    // Am Rand entlang, innen an der Einfassung, dichter und höher.
    const n = area.ring.length / 2;
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n;
      const ax = area.ring[i * 2];
      const ay = area.ring[i * 2 + 1];
      const bx = area.ring[j * 2];
      const by = area.ring[j * 2 + 1];
      const len = Math.hypot(bx - ax, by - ay);
      if (len < 0.3) continue;
      const nx = -(by - ay) / len;
      const ny = (bx - ax) / len;
      const count = Math.round(len * EDGE_DENSITY);
      for (let k = 0; k < count; k++) {
        const f = rng();
        const inset = 0.12 + rng() * 0.4;
        const x = ax + (bx - ax) * f + nx * inset;
        const y = ay + (by - ay) * f + ny * inset;
        if (!inside(x, y)) continue;
        add(x, y, 0.9 + rng() * 0.9, rng(), rng() * Math.PI * 2);
      }
    }
  });

  const material = new MeshStandardMaterial({
    vertexColors: true,
    roughness: 0.9,
    side: DoubleSide,
  });
  const clock = { value: 0 };
  const near = { value: GRASS_NEAR };
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uTime = clock;
    shader.uniforms.uNear = near;
    shader.vertexShader = `uniform float uTime;\nuniform float uNear;\n${shader.vertexShader}`.replace(
      '#include <begin_vertex>',
      /* glsl */ `
        #include <begin_vertex>
        vec3 root = instanceMatrix[3].xyz;
        float far = 1.0 - smoothstep(uNear * 0.7, uNear, distance(cameraPosition, root));
        float sway = position.y * 0.5 * (sin(uTime * 1.7 + root.x * 0.9 + root.z * 0.6) * 0.5 + sin(uTime * 3.3 + root.z * 1.7) * 0.2);
        transformed.x += sway * 0.12;
        transformed.z += sway * 0.08;
        transformed *= far;
      `,
    );
  };
  material.customProgramCacheKey = () => 'kiez-grass';

  const geometry = tuftGeometry();
  const meshes: InstancedMesh[] = [];
  const dummy = new Object3D();
  const up = new Vector3(0, 1, 0);
  const quaternion = new Quaternion();
  const matrix = new Matrix4();
  const tint = new Color();
  const centers: { x: number; z: number; radius: number }[] = [];
  const base = LAYERS.green.h;
  for (const list of spots.values()) {
    const mesh = new InstancedMesh(geometry, material, list.length);
    let minX = Infinity;
    let maxX = -Infinity;
    let minZ = Infinity;
    let maxZ = -Infinity;
    list.forEach((spot, i) => {
      quaternion.setFromAxisAngle(up, spot.angle);
      dummy.position.set(spot.x, base, -spot.y);
      dummy.quaternion.copy(quaternion);
      dummy.scale.set(spot.scale, spot.scale * (0.8 + spot.tone * 0.5), spot.scale);
      dummy.updateMatrix();
      matrix.copy(dummy.matrix);
      mesh.setMatrixAt(i, matrix);
      // Farbton: frisch bis ausgebleicht.
      tint.setRGB(0.8 + spot.tone * 0.3, 0.9 + spot.tone * 0.12, 0.7 + (1 - spot.tone) * 0.3);
      mesh.setColorAt(i, tint);
      minX = Math.min(minX, spot.x);
      maxX = Math.max(maxX, spot.x);
      minZ = Math.min(minZ, -spot.y);
      maxZ = Math.max(maxZ, -spot.y);
    });
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    mesh.receiveShadow = true;
    mesh.castShadow = false;
    mesh.computeBoundingSphere();
    meshes.push(mesh);
    centers.push({ x: (minX + maxX) / 2, z: (minZ + maxZ) / 2, radius: Math.hypot(maxX - minX, maxZ - minZ) / 2 + 1 });
  }
  return {
    meshes,
    count: total,
    update(time, camera) {
      clock.value = time;
      meshes.forEach((mesh, i) => {
        const c = centers[i];
        mesh.visible = Math.hypot(camera.position.x - c.x, camera.position.z - c.z) < GRASS_NEAR + c.radius;
      });
    },
    dispose() {
      geometry.dispose();
      material.dispose();
      for (const mesh of meshes) mesh.dispose();
    },
  };
}
