// Tauben im Bild: Rumpf, Kopf und zwei Flügel je Taube als InstancedMeshes (vier Draw Calls für alle). Am Boden nicken
// sie beim Trippeln und picken, in der Luft schlagen die Flügel. Die Bewegung kommt aus flock.ts.

import {
  Color,
  DoubleSide,
  type Group,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  Quaternion,
  Vector3,
} from 'three';
import type { FlockSim } from './flock';
import { pigeonModel } from './models';

export interface PigeonsView {
  update(sim: FlockSim, groundAt: (x: number, y: number) => number, visible: boolean): void;
  dispose(): void;
}

const SHADES = [0xffffff, 0xe6e6e6, 0xcfcfd2, 0xb0b0b4, 0xf4efe8, 0x8c8c90];

export function createPigeonsView(group: Group, capacity: number): PigeonsView {
  const model = pigeonModel();
  const material = new MeshStandardMaterial({ vertexColors: true, roughness: 0.7 });
  const wingMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.75, side: DoubleSide });
  const body = new InstancedMesh(model.body, material, capacity);
  const head = new InstancedMesh(model.head, material, capacity);
  const wings = new InstancedMesh(model.wing, wingMaterial, capacity * 2);
  const meshes = [body, head, wings];
  for (const mesh of meshes) {
    mesh.count = 0;
    mesh.castShadow = true;
    mesh.frustumCulled = false;
    group.add(mesh);
  }
  const matrix = new Matrix4();
  const q = new Quaternion();
  const q2 = new Quaternion();
  const pos = new Vector3();
  const off = new Vector3();
  const scale = new Vector3();
  const up = new Vector3(0, 1, 0);
  const axisX = new Vector3(1, 0, 0);
  const axisZ = new Vector3(0, 0, 1);
  const color = new Color();

  const put = (
    mesh: InstancedMesh,
    index: number,
    x: number,
    h: number,
    y: number,
    lx: number,
    ly: number,
    lz: number,
    joint: Quaternion | null,
    mirror = 1,
  ) => {
    off.set(lx, ly, lz).applyQuaternion(q);
    pos.set(x + off.x, h + off.y, -y + off.z);
    if (joint) q2.copy(q).multiply(joint);
    else q2.copy(q);
    scale.set(1, 1, mirror);
    matrix.compose(pos, q2, scale);
    mesh.setMatrixAt(index, matrix);
  };
  const joint = new Quaternion();

  return {
    update(sim, groundAt, visible) {
      let n = 0;
      if (visible) {
        for (const flock of sim.flocks) {
          for (const bird of flock.birds) {
            if (n >= capacity) break;
            const ground = groundAt(bird.x, bird.y);
            const h = ground + bird.h;
            q.setFromAxisAngle(up, bird.heading);
            // Im Flug leicht nach vorn geneigt.
            if (bird.state === 'fly') q.multiply(q2.setFromAxisAngle(axisZ, -0.15));
            color.set(SHADES[(n * 7) % SHADES.length]);
            put(body, n, bird.x, h, bird.y, 0, 0, 0, null);
            body.setColorAt(n, color);
            // Kopf: nickt beim Laufen, geht zum Picken nach unten.
            const bob = bird.state === 'ground' ? Math.sin(bird.flap * 20) * 0.25 * bird.stepping : 0;
            joint.setFromAxisAngle(axisZ, -bird.peck * 1.1 + bob);
            put(head, n, bird.x, h, bird.y, 0.1, 0.17, 0, joint);
            head.setColorAt(n, color);
            // Flügel: angelegt am Boden, schlagend in der Luft.
            const flap = bird.state === 'fly' ? Math.sin(bird.flap * Math.PI * 2) * 0.95 - 0.05 : 1.4;
            joint.setFromAxisAngle(axisX, flap);
            put(wings, n * 2, bird.x, h, bird.y, 0.01, 0.15, 0.035, joint);
            joint.setFromAxisAngle(axisX, -flap);
            put(wings, n * 2 + 1, bird.x, h, bird.y, 0.01, 0.15, -0.035, joint, -1);
            wings.setColorAt(n * 2, color);
            wings.setColorAt(n * 2 + 1, color);
            n++;
          }
        }
      }
      body.count = n;
      head.count = n;
      wings.count = n * 2;
      for (const mesh of meshes) {
        mesh.instanceMatrix.needsUpdate = true;
        if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      }
    },
    dispose() {
      for (const mesh of meshes) {
        group.remove(mesh);
        mesh.dispose();
      }
      model.body.dispose();
      model.head.dispose();
      model.wing.dispose();
      material.dispose();
      wingMaterial.dispose();
    },
  };
}
