// Die Passanten im Bild: Jeder Passant der Simulation (crowd.ts) leiht sich eine Figur aus der Besetzung (cast.ts) und
// bekommt, was zu seiner Art gehört: Hund an der Leine, Kinderwagen, Handy, Partner beim Pärchen, Schirm bei Regen.
// Hunde, Kinderwagen und Schirme sind InstancedMeshes (ein Draw Call je Teil für alle), Leinen eine Linienliste.

import {
  BufferAttribute,
  BufferGeometry,
  Color,
  DoubleSide,
  type Group,
  InstancedMesh,
  LineBasicMaterial,
  LineSegments,
  Matrix4,
  MeshStandardMaterial,
  type Object3D,
  Quaternion,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import type { Figure } from '../people/types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  setVehiclePaint,
  vehicleGeometry,
  vehicleMeshChanged,
} from '../world/vehicles';
import type { Cast, CastGroup, FigureClock } from './cast';
import type { Walker, WalkerKind } from './crowd';
import { figureYaw } from './geom';
import type { GlowPoints } from './glow';
import { dogModel, umbrellaModel } from './models';

/** Welche Figuren ein Passant braucht: Gruppe und Ersatzgruppen; Pärchen brauchen zwei. */
const CASTING: Readonly<Record<WalkerKind, { group: CastGroup; fallback: CastGroup[]; night?: CastGroup }>> = {
  stroll: { group: 'casual', fallback: ['shopper', 'night'], night: 'night' },
  shopper: { group: 'shopper', fallback: ['casual'] },
  dog: { group: 'casual', fallback: ['elder', 'night'] },
  jogger: { group: 'sporty', fallback: ['casual'] },
  stroller: { group: 'parent', fallback: ['casual'] },
  phone: { group: 'casual', fallback: ['night', 'shopper'], night: 'night' },
  couple: { group: 'casual', fallback: ['night', 'shopper'], night: 'night' },
  elder: { group: 'elder', fallback: ['casual'] },
};

const DOG_COATS = [0x6b4a2e, 0x1d1b19, 0xd9cdb8, 0x9b6a3a, 0x4a4440, 0xc0a070, 0xf0ece4];
const FABRICS = [0x2b3a57, 0x3d4632, 0x672632, 0x1c1c20, 0x7d8a96, 0x5a4a6a];
const UMBRELLAS = [0x1c1c20, 0x1c1c20, 0x2b3a57, 0x7a1f1f, 0x3d4632, 0xd9c23a, 0x5a6670];

interface Dressed {
  figures: Figure[];
  dog: { x: number; y: number; heading: number; phase: number; coat: number; size: number } | null;
  stroller: number;
  umbrella: number;
  /** Fester Zufall des Passanten (Gesten, Blicke). */
  rng: () => number;
  nextGesture: number;
  glance: boolean;
  /** Sieht gerade zum Spieler (Sekunden übrig) und Wartezeit bis zum nächsten Blick. */
  glanceLeft: number;
  glanceCool: number;
}

export interface WalkersView {
  update(dt: number, walkers: readonly Walker[], camera: Object3D, glows: GlowPoints): void;
  setMood(night: number, rain: boolean): void;
  /** Wo Hunde gerade sind (Tauben fliegen auf, wenn einer kommt). */
  dogs(): { x: number; y: number }[];
  /** Die Figuren eines Passanten (Pärchen: zwei); leer, solange er keine hat. */
  figuresOf(id: number): readonly Figure[];
  dispose(): void;
}

const MAX_DOGS = 10;
const MAX_STROLLERS = 8;
const MAX_UMBRELLAS = 40;

export function createWalkersView(
  group: Group,
  cast: Cast,
  clock: FigureClock,
  groundAt: (x: number, y: number) => number,
): WalkersView {
  const dressed = new Map<number, Dressed>();
  let night = 0;
  let rain = false;

  // Hunde: Rumpf, Kopf, Schwanz, vier Beine je Hund.
  const dog = dogModel();
  const coatMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.85 });
  const dogBody = new InstancedMesh(dog.body, coatMaterial, MAX_DOGS);
  const dogHead = new InstancedMesh(dog.head, coatMaterial, MAX_DOGS);
  const dogTail = new InstancedMesh(dog.tail, coatMaterial, MAX_DOGS);
  const dogLegs = new InstancedMesh(dog.leg, coatMaterial, MAX_DOGS * 4);
  // Kinderwagen aus Blender (nur die nahe Stufe: sie sind immer in Spielernähe), Stoff in Farbe je Wagen.
  const strollerGeometry = vehicleGeometry('stroller', 'near');
  const strollerMaterial = createVehicleMaterial();
  const strollers3d = createVehicleMesh(strollerGeometry, strollerMaterial, MAX_STROLLERS);
  const umbrellaGeometry = umbrellaModel();
  const umbrellaMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.45, side: DoubleSide });
  const umbrellas = new InstancedMesh(umbrellaGeometry, umbrellaMaterial, MAX_UMBRELLAS);
  const instanced = [dogBody, dogHead, dogTail, dogLegs, umbrellas];
  for (const mesh of instanced) {
    mesh.count = 0;
    mesh.castShadow = true;
    mesh.frustumCulled = false;
    group.add(mesh);
  }
  strollers3d.count = 0;
  strollers3d.castShadow = true;
  strollers3d.frustumCulled = false;
  group.add(strollers3d);
  // Leinen: eine Linie je Hund.
  const leashPositions = new Float32Array(MAX_DOGS * 6);
  const leashGeometry = new BufferGeometry();
  leashGeometry.setAttribute('position', new BufferAttribute(leashPositions, 3));
  const leashMaterial = new LineBasicMaterial({ color: 0x1a1a1a });
  const leashes = new LineSegments(leashGeometry, leashMaterial);
  leashes.frustumCulled = false;
  group.add(leashes);

  const matrix = new Matrix4();
  const quat = new Quaternion();
  const quat2 = new Quaternion();
  const pos = new Vector3();
  const scale = new Vector3(1, 1, 1);
  const up = new Vector3(0, 1, 0);
  const side = new Vector3(0, 0, 1);
  const color = new Color();
  const offset = new Vector3();
  const look = new Vector3();
  let dogPositions: { x: number; y: number }[] = [];

  /** Setzt ein Teil eines Tieres: Ort des Tieres, Gelenk im Tier (lokal), Drehung des Gelenks um Z (Nicken/Schwingen). */
  const setPart = (
    mesh: InstancedMesh,
    index: number,
    x: number,
    h: number,
    y: number,
    heading: number,
    size: number,
    lx: number,
    ly: number,
    lz: number,
    swing: number,
  ) => {
    quat.setFromAxisAngle(up, heading);
    offset.set(lx * size, ly * size, lz * size).applyQuaternion(quat);
    pos.set(x + offset.x, h + offset.y, -y + offset.z);
    quat2.setFromAxisAngle(side, swing);
    quat2.premultiply(quat);
    scale.setScalar(size);
    matrix.compose(pos, quat2, scale);
    mesh.setMatrixAt(index, matrix);
  };

  const dress = (w: Walker): Dressed => {
    const rng = keyedRandom(`life:walker:${w.seed}`);
    const cast0 = CASTING[w.kind];
    const groupWanted = night > 0.6 && cast0.night ? cast0.night : cast0.group;
    const figures: Figure[] = [];
    const count = w.kind === 'couple' ? 2 : 1;
    for (let i = 0; i < count; i++) {
      const figure = cast.take(groupWanted, cast0.fallback);
      if (figure) figures.push(figure);
    }
    return {
      figures,
      dog:
        w.kind === 'dog'
          ? {
              x: w.x + w.dx * 1.5,
              y: w.y + w.dy * 1.5,
              heading: Math.atan2(w.dy, w.dx),
              phase: rng(),
              coat: DOG_COATS[Math.floor(rng() * DOG_COATS.length)],
              size: 0.75 + rng() * 0.55,
            }
          : null,
      stroller: FABRICS[Math.floor(rng() * FABRICS.length)],
      umbrella: rng() < 0.65 ? UMBRELLAS[Math.floor(rng() * UMBRELLAS.length)] : -1,
      rng,
      nextGesture: 1 + rng() * 4,
      glance: rng() < 0.45,
      glanceLeft: 0,
      glanceCool: 0,
    };
  };

  return {
    setMood(n, r) {
      night = n;
      rain = r;
    },
    dogs: () => dogPositions,
    figuresOf: (id) => dressed.get(id)?.figures ?? [],
    update(dt, walkers, camera, glows) {
      const alive = new Set<number>();
      let dogs = 0;
      let strollers = 0;
      let umbrellaCount = 0;
      dogPositions = [];
      const camX = camera.position.x;
      const camZ = camera.position.z;
      for (const w of walkers) {
        alive.add(w.id);
        let d = dressed.get(w.id);
        if (!d) {
          d = dress(w);
          if (d.figures.length === 0) continue;
          dressed.set(w.id, d);
        }
        const distance = Math.hypot(w.x - camX, -w.y - camZ);
        const yaw = figureYaw(w.dx, w.dy);
        const ground = groundAt(w.x, w.y);
        // Rechts von der Blickrichtung (Daten): (dy, −dx).
        const rx = w.dy;
        const ry = -w.dx;
        const moving = w.speed;
        d.nextGesture -= dt;
        // Blick zum Spieler: nur kurz, wenn er nah vorbeigeht, danach eine Weile nicht mehr.
        d.glanceLeft -= dt;
        d.glanceCool -= dt;
        if (d.glance && distance < 3.8 && d.glanceCool <= 0 && d.glanceLeft <= 0) {
          d.glanceLeft = 1 + d.rng() * 1.2;
          d.glanceCool = 10 + d.rng() * 10;
        }
        d.figures.forEach((figure, i) => {
          const lateral = d.figures.length === 2 ? (i === 0 ? -0.34 : 0.34) : 0;
          const fx = w.x + rx * lateral;
          const fy = w.y + ry * lateral;
          figure.object.position.set(fx, groundAt(fx, fy), -fy);
          figure.object.rotation.y = yaw + (d.figures.length === 2 && w.speed < 0.2 ? (i === 0 ? 0.7 : -0.7) : 0);
          const shown = clock.tick(figure, dt, moving, distance);
          figure.object.visible = shown;
          if (!shown) return;
          // Blick: Wer nah am Spieler vorbeigeht, sieht manchmal kurz hin; Pärchen sehen sich beim Reden an.
          if (d.glanceLeft > 0) figure.lookAt(camera.position);
          else if (d.figures.length === 2) {
            const other = d.figures[1 - i].object.position;
            look.set(other.x, other.y + 1.55, other.z);
            figure.lookAt(w.speed < 0.2 || d.nextGesture < 1.5 ? look : null);
          } else figure.lookAt(null);
        });
        const lead = d.figures[0];
        if (!lead.object.visible) continue;
        // Gesten je Art.
        if (d.nextGesture <= 0) {
          d.nextGesture = 2 + d.rng() * 5;
          if (w.kind === 'phone') lead.gesture('phone', 3);
          else if (w.kind === 'couple') d.figures[Math.floor(d.rng() * d.figures.length)].gesture('talk', 2.5);
          else if (w.kind === 'stroller') lead.gesture('give', 3);
          else if (w.kind === 'shopper' && w.speed < 0.2 && d.rng() < 0.3) lead.gesture('phone', 3);
        }
        if (w.kind === 'stroller') lead.gesture('give', 3);
        // Handy leuchtet nachts bläulich in der Hand.
        if (w.kind === 'phone' && night > 0.3) {
          const h = lead.height;
          glows.add(
            w.x + w.dx * 0.32 + rx * 0.08,
            ground + h * 0.62,
            -(w.y + w.dy * 0.32 + ry * 0.08),
            0x9ec8ff,
            0.5 * night,
          );
        }
        // Hund an der Leine: läuft etwas voraus und seitlich, schnüffelt beim Halten.
        if (d.dog && dogs < MAX_DOGS) {
          const dg = d.dog;
          const sniff = w.pause > 0;
          dg.phase += dt;
          const ahead = sniff ? 1.1 : 1.5;
          const wander = Math.sin(dg.phase * 0.7) * 0.5;
          const tx = w.x + w.dx * ahead + rx * (0.55 + wander);
          const ty = w.y + w.dy * ahead + ry * (0.55 + wander);
          const ddx = tx - dg.x;
          const ddy = ty - dg.y;
          const dd = Math.hypot(ddx, ddy);
          const dogSpeed = Math.min(dd * 3, 3.5);
          if (dd > 0.05) {
            dg.x += (ddx / dd) * Math.min(dd, dogSpeed * dt);
            dg.y += (ddy / dd) * Math.min(dd, dogSpeed * dt);
            const want = Math.atan2(ddy, ddx);
            let delta = want - dg.heading;
            delta = Math.atan2(Math.sin(delta), Math.cos(delta));
            if (dd > 0.15) dg.heading += delta * Math.min(1, dt * 6);
          }
          const trot = Math.min(1, dogSpeed / 1.5);
          const t = dg.phase * 9;
          const h = groundAt(dg.x, dg.y) + 0.37 * dg.size + Math.abs(Math.sin(t)) * 0.025 * trot;
          const heading = dg.heading;
          const i = dogs++;
          dogPositions.push({ x: dg.x, y: dg.y });
          color.set(dg.coat);
          setPart(dogBody, i, dg.x, h, dg.y, heading, dg.size, 0, 0, 0, 0);
          dogBody.setColorAt(i, color);
          setPart(dogHead, i, dg.x, h, dg.y, heading, dg.size, 0.26, 0.06, 0, sniff ? -0.7 : Math.sin(t * 0.5) * 0.08);
          dogHead.setColorAt(i, color);
          setPart(dogTail, i, dg.x, h, dg.y, heading, dg.size, -0.3, 0.04, 0, 0.9 + Math.sin(dg.phase * 14) * 0.35);
          dogTail.setColorAt(i, color);
          for (let k = 0; k < 4; k++) {
            const front = k < 2;
            const leftSide = k % 2 === 0;
            const swing = Math.sin(t + (front === leftSide ? 0 : Math.PI)) * 0.55 * trot;
            setPart(
              dogLegs,
              i * 4 + k,
              dg.x,
              h,
              dg.y,
              heading,
              dg.size,
              front ? 0.2 : -0.2,
              -0.02,
              leftSide ? 0.07 : -0.07,
              swing,
            );
            dogLegs.setColorAt(i * 4 + k, color);
          }
          // Leine von der Hand zum Halsband.
          const handH = ground + lead.height * 0.5;
          leashPositions.set([w.x + rx * 0.25 + w.dx * 0.15, handH, -(w.y + ry * 0.25 + w.dy * 0.15)], i * 6);
          const neck = Math.cos(dg.heading) * 0.24 * dg.size;
          const neckY = Math.sin(dg.heading) * 0.24 * dg.size;
          leashPositions.set([dg.x + neck, h + 0.1 * dg.size, -(dg.y + neckY)], i * 6 + 3);
        }
        // Kinderwagen vor der Figur.
        if (w.kind === 'stroller' && strollers < MAX_STROLLERS) {
          const i = strollers++;
          const sx = w.x + w.dx * 0.95;
          const sy = w.y + w.dy * 0.95;
          quat.setFromAxisAngle(up, Math.atan2(w.dy, w.dx));
          pos.set(sx, groundAt(sx, sy), -sy);
          scale.setScalar(1);
          matrix.compose(pos, quat, scale);
          strollers3d.setMatrixAt(i, matrix);
          setVehiclePaint(strollers3d, i, d.stroller);
        }
        // Schirm bei Regen (nicht beim Joggen und nicht mit Kinderwagen oder Hund an der Hand).
        // (Wer getroffen wurde und liegt, lässt den Schirm fallen: sonst schwebt er an der alten Stelle.)
        if (rain && d.umbrella >= 0 && !w.rooted && w.kind !== 'jogger' && w.kind !== 'stroller') {
          for (const figure of d.figures) {
            if (umbrellaCount >= MAX_UMBRELLAS || !figure.object.visible) break;
            const p = figure.object.position;
            pos.set(p.x - rx * 0.05 + w.dx * 0.12, p.y + figure.height * 0.6, p.z + ry * 0.05 - w.dy * 0.12);
            quat.setFromAxisAngle(up, 0);
            scale.setScalar(1);
            matrix.compose(pos, quat, scale);
            umbrellas.setMatrixAt(umbrellaCount, matrix);
            color.set(d.umbrella);
            umbrellas.setColorAt(umbrellaCount++, color);
            if (d.figures.length === 2) break;
          }
        }
      }
      for (const [id, d] of dressed) {
        if (alive.has(id)) continue;
        for (const figure of d.figures) cast.release(figure);
        dressed.delete(id);
      }
      dogBody.count = dogs;
      dogHead.count = dogs;
      dogTail.count = dogs;
      dogLegs.count = dogs * 4;
      strollers3d.count = strollers;
      vehicleMeshChanged(strollers3d);
      umbrellas.count = umbrellaCount;
      for (const mesh of instanced) {
        mesh.instanceMatrix.needsUpdate = true;
        if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      }
      leashGeometry.setDrawRange(0, dogs * 2);
      (leashGeometry.getAttribute('position') as BufferAttribute).needsUpdate = true;
    },
    dispose() {
      for (const d of dressed.values()) for (const figure of d.figures) cast.release(figure);
      dressed.clear();
      for (const mesh of instanced) {
        group.remove(mesh);
        mesh.dispose();
      }
      group.remove(strollers3d, leashes);
      strollers3d.dispose();
      for (const g of [dog.body, dog.head, dog.tail, dog.leg, strollerGeometry, umbrellaGeometry, leashGeometry])
        g.dispose();
      for (const m of [coatMaterial, strollerMaterial, umbrellaMaterial, leashMaterial]) m.dispose();
    },
  };
}
