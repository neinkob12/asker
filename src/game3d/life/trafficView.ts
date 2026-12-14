// Der Verkehr im Bild: je Fahrzeugart drei InstancedMeshes (Lack, Rest, Lampen), Scheinwerferkegel auf dem Asphalt
// bei Nacht, Figuren auf Rad und E-Roller, Ampelmasten mit Lampen. Liest nur die Simulation (traffic.ts, lanes.ts).

import {
  AdditiveBlending,
  Color,
  type Group,
  InstancedMesh,
  Matrix4,
  Mesh,
  MeshBasicMaterial,
  MeshStandardMaterial,
  type Object3D,
  PlaneGeometry,
  Quaternion,
  SphereGeometry,
  Vector3,
} from 'three';
import type { Figure } from '../people/types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  HIDE_DISTANCE,
  NEAR_DISTANCE,
  setVehicleBrake,
  setVehiclePaint,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
} from '../world/vehicles';
import type { Cast, FigureClock } from './cast';
import { figureYaw, modelYaw } from './geom';
import { softSpot } from './glow';
import { type LaneNet, lightColor } from './lanes';
import { merge, PAINTS, part, profile, tube } from './models';
import { VEHICLE_KINDS, VEHICLE_SPECS, type Vehicle, type VehicleKind } from './traffic';

const CAPACITY: Readonly<Record<VehicleKind, number>> = {
  hatch: 22,
  sedan: 22,
  van: 8,
  taxi: 6,
  bike: 12,
  escooter: 8,
};

/** Modell in `world/data/vehicles.json` je Fahrzeugart. */
const MODEL_OF: Readonly<Record<VehicleKind, string>> = {
  hatch: 'klein',
  sedan: 'limousine',
  van: 'van',
  taxi: 'taxi',
  bike: 'bike',
  escooter: 'escooter',
};

/** Je Art eine Liste für die detaillierte und eine für die einfache Stufe (ein Draw Call je Stufe). */
interface KindMeshes {
  near: VehicleMesh;
  far: VehicleMesh;
}

export interface TrafficView {
  update(dt: number, vehicles: readonly Vehicle[], time: number, camera: Object3D): void;
  setNight(night: number): void;
  dispose(): void;
}

export function createTrafficView(group: Group, net: LaneNet, cast: Cast, clock: FigureClock): TrafficView {
  const material = createVehicleMaterial();
  const meshes = new Map<VehicleKind, KindMeshes>();
  const disposables: { dispose(): void }[] = [material];
  for (const kind of VEHICLE_KINDS) {
    const make = (lod: 'near' | 'far') => {
      const mesh = createVehicleMesh(vehicleGeometry(MODEL_OF[kind], lod), material, CAPACITY[kind]);
      mesh.count = 0;
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.frustumCulled = false;
      group.add(mesh);
      disposables.push(mesh.geometry);
      return mesh;
    };
    meshes.set(kind, { near: make('near'), far: make('far') });
  }

  // Scheinwerferkegel: ein länglicher Lichtfleck vor jedem Auto, nur nachts.
  const beamGeometry = new PlaneGeometry(3.4, 10);
  beamGeometry.rotateX(-Math.PI / 2);
  // Länge entlang +X (vorn): in der Ebene drehen.
  beamGeometry.rotateY(Math.PI / 2);
  const beamMaterial = new MeshBasicMaterial({
    map: softSpot(),
    color: 0xffe2b0,
    blending: AdditiveBlending,
    transparent: true,
    depthWrite: false,
    opacity: 0,
    toneMapped: false,
    polygonOffset: true,
    polygonOffsetFactor: -2,
  });
  const beams = new InstancedMesh(beamGeometry, beamMaterial, 60);
  beams.count = 0;
  beams.frustumCulled = false;
  beams.renderOrder = 1;
  group.add(beams);
  disposables.push(beamGeometry, beamMaterial, beamMaterial.map as { dispose(): void });

  // Ampeln: Mast und Gehäuse als ein Netz, die Lampen (rot, gelb, grün) als InstancedMesh mit Farbe je Lampe.
  const poleParts = [];
  const lampSpots: { x: number; y: number; z: number; light: number; group: 0 | 1 }[] = [];
  for (let li = 0; li < net.lights.length; li++) {
    const light = net.lights[li];
    for (const stop of light.stops) {
      // Rechts neben der Spur auf dem Gehweg, Gesicht zum ankommenden Verkehr.
      const side = stop.width / 4 + 0.9;
      const px = stop.x + stop.dy * side;
      const py = stop.y - stop.dx * side;
      const yaw = modelYaw(-stop.dx, -stop.dy);
      poleParts.push(tube([px, 0.1, -py], [px, 3.15, -py], 0.06, 0x2c2f33, 8));
      const housing = part(
        profile(
          [
            [-0.12, 0],
            [0.12, 0],
            [0.12, 0.84],
            [-0.12, 0.84],
          ],
          0.3,
          0.04,
        ),
        0x1e2023,
        {
          ry: yaw,
        },
      );
      housing.translate(px, 2.3, -py);
      poleParts.push(housing);
      const fx = Math.cos(yaw);
      const fz = -Math.sin(yaw);
      for (let k = 0; k < 3; k++) {
        lampSpots.push({ x: px + fx * 0.17, y: 2.98 - k * 0.27, z: -py + fz * 0.17, light: li, group: stop.group });
      }
    }
  }
  let poles: Mesh | null = null;
  let lamps: InstancedMesh | null = null;
  if (poleParts.length > 0) {
    const poleGeometry = merge(poleParts);
    poles = new Mesh(poleGeometry, new MeshStandardMaterial({ vertexColors: true, roughness: 0.6, metalness: 0.3 }));
    poles.castShadow = true;
    group.add(poles);
    disposables.push(poleGeometry, poles.material as MeshStandardMaterial);
    const lampGeometry = new SphereGeometry(0.1, 10, 6);
    lampGeometry.scale(0.5, 1, 1);
    lamps = new InstancedMesh(lampGeometry, new MeshBasicMaterial({ toneMapped: false }), lampSpots.length);
    const m = new Matrix4();
    lampSpots.forEach((spot, i) => {
      m.makeTranslation(spot.x, spot.y, spot.z);
      lamps?.setMatrixAt(i, m);
      lamps?.setColorAt(i, new Color(0x222222));
    });
    group.add(lamps);
    disposables.push(lampGeometry, lamps.material as MeshBasicMaterial);
  }

  const riders = new Map<number, Figure>();
  const matrix = new Matrix4();
  const quat = new Quaternion();
  const pos = new Vector3();
  const scale = new Vector3(1, 1, 1);
  const up = new Vector3(0, 1, 0);
  const color = new Color();
  const LIGHT_COLORS = { red: 0xff2a1a, yellow: 0xffb020, green: 0x2cff7a };
  let night = 0;

  return {
    setNight(value) {
      night = value;
      material.setNight(value);
      beamMaterial.opacity = 0.32 * night;
    },
    update(dt, vehicles, time, camera) {
      const counts = new Map<VehicleKind, [number, number]>(VEHICLE_KINDS.map((k) => [k, [0, 0]]));
      const camX = camera.position.x;
      const camZ = camera.position.z;
      let beamCount = 0;
      const alive = new Set<number>();
      for (const v of vehicles) {
        const kind = v.kind;
        const dist = Math.hypot(v.x - camX, -v.y - camZ);
        if (dist > HIDE_DISTANCE) continue;
        const slot = counts.get(kind) as [number, number];
        const lod = dist < NEAR_DISTANCE ? 0 : 1;
        const index = slot[lod];
        if (index >= CAPACITY[kind]) continue;
        slot[lod] = index + 1;
        const m = meshes.get(kind) as KindMeshes;
        const mesh = lod === 0 ? m.near : m.far;
        const yaw = modelYaw(v.dx, v.dy);
        quat.setFromAxisAngle(up, yaw);
        pos.set(v.x, 0, -v.y);
        matrix.compose(pos, quat, scale);
        mesh.setMatrixAt(index, matrix);
        const paints = PAINTS[kind];
        setVehiclePaint(mesh, index, paints[v.paint % paints.length]);
        // Bremslichter: beim Bremsen heller (die Rücklichter fallen dann auf).
        setVehicleBrake(mesh, index, v.braking ? 1 : 0);
        if (!VEHICLE_SPECS[kind].edge && night > 0.05 && beamCount < 60) {
          pos.set(
            v.x + v.dx * (VEHICLE_SPECS[kind].length / 2 + 4.8),
            0.03,
            -(v.y + v.dy * (VEHICLE_SPECS[kind].length / 2 + 4.8)),
          );
          matrix.compose(pos, quat, scale);
          beams.setMatrixAt(beamCount++, matrix);
        }
        // Figur auf Rad und Roller.
        if (VEHICLE_SPECS[kind].edge) {
          alive.add(v.id);
          let rider = riders.get(v.id);
          if (!rider) {
            rider = cast.take('rider', ['casual', 'sporty', 'night']) ?? undefined;
            if (rider) {
              riders.set(v.id, rider);
              rider.object.rotation.order = 'YXZ';
            }
          }
          if (rider) {
            const bike = kind === 'bike';
            const back = bike ? -0.12 : -0.05;
            rider.object.position.set(v.x + v.dx * back, bike ? 0.3 : 0.17, -(v.y + v.dy * back));
            rider.object.rotation.set(bike ? 0.28 : 0.06, figureYaw(v.dx, v.dy), 0);
            const distance = rider.object.position.distanceTo(camera.position);
            const shown = clock.tick(rider, dt, bike && v.speed > 0.5 ? 0.95 : 0, distance);
            rider.object.visible = shown;
          }
        }
      }
      for (const [id, rider] of riders) {
        if (!alive.has(id)) {
          rider.object.rotation.order = 'XYZ';
          cast.release(rider);
          riders.delete(id);
        }
      }
      for (const [kind, m] of meshes) {
        const [nearCount, farCount] = counts.get(kind) as [number, number];
        m.near.count = nearCount;
        m.far.count = farCount;
        vehicleMeshChanged(m.near);
        vehicleMeshChanged(m.far);
      }
      beams.count = beamCount;
      beams.instanceMatrix.needsUpdate = true;
      beams.visible = night > 0.05;
      if (lamps) {
        lampSpots.forEach((spot, i) => {
          const light = net.lights[spot.light];
          const state = lightColor(time, light.offset, spot.group);
          const k = i % 3;
          const lit = (k === 0 && state === 'red') || (k === 1 && state === 'yellow') || (k === 2 && state === 'green');
          const base = k === 0 ? LIGHT_COLORS.red : k === 1 ? LIGHT_COLORS.yellow : LIGHT_COLORS.green;
          color.set(base).multiplyScalar(lit ? 1.6 + night * 1.6 : 0.07);
          lamps?.setColorAt(i, color);
        });
        if (lamps.instanceColor) lamps.instanceColor.needsUpdate = true;
      }
    },
    dispose() {
      for (const rider of riders.values()) cast.release(rider);
      riders.clear();
      for (const m of meshes.values()) group.remove(m.near, m.far);
      for (const d of disposables) d.dispose();
    },
  };
}
