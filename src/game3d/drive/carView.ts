// Das Auto des Spielers im Bild: ein Draw Call mit dem Blender-Modell (gleiches Modell und gleicher Lack wie das geparkte
// oder das aus dem Verkehr genommene), Bremslichter und bei Nacht ein Scheinwerferkegel auf dem Asphalt.

import {
  AdditiveBlending,
  Euler,
  Group,
  Matrix4,
  Mesh,
  MeshBasicMaterial,
  PlaneGeometry,
  Quaternion,
  Vector3,
} from 'three';
import { softSpot } from '../life/glow';
import {
  createVehicleMaterial,
  createVehicleMesh,
  setVehicleBrake,
  setVehiclePaint,
  type VehicleMesh,
  vehicleCrank,
  vehicleCrankGeometry,
  vehicleGeometryWithoutCranks,
  vehicleMeshChanged,
} from '../world/vehicles';
import type { CarSpec } from './model';
import { applyWheels, type WheelHandle } from './wheels';

/** Modelle, die man fahren kann (Namen in `vehicles.json`). */
export const DRIVABLE_MODELS = ['klein', 'kombi', 'limousine', 'suv', 'van', 'taxi', 'bike', 'escooter'] as const;

export interface CarPlacement {
  /** Mitte in Daten-Koordinaten, Kurs (Bogenmaß), Höhe über dem Boden. */
  x: number;
  y: number;
  heading: number;
  lift: number;
  /** Rollen (rechts positiv) und Nicken (Nase hoch positiv). */
  roll: number;
  pitch: number;
  braking: boolean;
  /** Länge des Autos (Scheinwerferkegel liegt davor). */
  length: number;
  /** Rad und Roller: Das Fahrzeug lehnt sich in die Kurve (statt zu rollen) und hat keinen Scheinwerferkegel. */
  twoWheeled?: boolean;
  /** Lenkwinkel und Drehwinkel der Räder (nur wirksam, wenn der Lader eigene Räder liefert: `setWheels`). */
  steer?: number;
  wheelSpin?: number;
  /** Fahrrad: Winkel der rechten Kurbel (0 = waagerecht vorn, wächst gegen den Uhrzeigersinn von rechts gesehen). */
  crank?: number;
}

export interface CarView {
  readonly group: Group;
  show(model: string, paint: number): void;
  hide(): void;
  /**
   * Eigene Räder des Modells (sobald der Lader sie liefert, siehe wheels.ts): Sie schlagen ein und drehen sich mit
   * `place`. `null` schaltet es ab (die Räder sind dann Teil der Karosserie).
   */
  setWheels(spec: CarSpec | null, handles: readonly WheelHandle[] | null): void;
  place(placement: CarPlacement): void;
  setNight(night: number): void;
  dispose(): void;
}

const euler = new Euler(0, 0, 0, 'YZX');
const quaternion = new Quaternion();
const position = new Vector3();
const unit = new Vector3(1, 1, 1);
const matrix = new Matrix4();

export function createCarView(): CarView {
  const group = new Group();
  group.name = 'drive:car';
  const material = createVehicleMaterial();
  const meshes = new Map<string, VehicleMesh>();
  for (const model of DRIVABLE_MODELS) {
    // Die Kurbeln des Fahrrads zeichnet `crankMesh` (sie drehen mit der Fahrt), darum hier ohne die festen.
    const mesh = createVehicleMesh(vehicleGeometryWithoutCranks(model), material, 1);
    mesh.count = 0;
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.frustumCulled = false;
    mesh.visible = false;
    group.add(mesh);
    meshes.set(model, mesh);
  }

  const beamGeometry = new PlaneGeometry(3.6, 11);
  beamGeometry.rotateX(-Math.PI / 2);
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
  const beam = new Mesh(beamGeometry, beamMaterial);
  beam.frustumCulled = false;
  beam.renderOrder = 1;
  beam.visible = false;
  group.add(beam);

  // Kurbeln mit Pedalen um das Tretlager (nur Fahrrad).
  const crankGeometry = vehicleCrankGeometry('bike');
  const crankHub = vehicleCrank('bike');
  const crankMesh = crankGeometry ? createVehicleMesh(crankGeometry, material, 1) : null;
  if (crankMesh) {
    crankMesh.count = 0;
    crankMesh.castShadow = true;
    crankMesh.frustumCulled = false;
    crankMesh.visible = false;
    group.add(crankMesh);
  }
  const crankMatrix = new Matrix4();
  const crankTurn = new Quaternion();
  const crankAxis = new Vector3(0, 0, 1);
  const crankAt = new Vector3();

  let active: VehicleMesh | null = null;
  let activeModel = '';
  let night = 0;
  let wheelSpec: CarSpec | null = null;
  let wheelHandles: readonly WheelHandle[] | null = null;

  return {
    group,
    show(model, paint) {
      active = meshes.get(model) ?? (meshes.get('klein') as VehicleMesh);
      activeModel = meshes.has(model) ? model : 'klein';
      if (crankMesh) {
        crankMesh.visible = activeModel === 'bike';
        crankMesh.count = activeModel === 'bike' ? 1 : 0;
      }
      for (const mesh of meshes.values()) {
        mesh.visible = mesh === active;
        mesh.count = mesh === active ? 1 : 0;
      }
      setVehiclePaint(active, 0, paint);
      beam.visible = night > 0.05 && model !== 'bike' && model !== 'escooter';
    },
    hide() {
      active = null;
      activeModel = '';
      if (crankMesh) {
        crankMesh.visible = false;
        crankMesh.count = 0;
      }
      for (const mesh of meshes.values()) {
        mesh.visible = false;
        mesh.count = 0;
      }
      beam.visible = false;
    },
    setWheels(spec, handles) {
      wheelSpec = spec;
      wheelHandles = handles;
    },
    place(p) {
      if (!active) return;
      // Zweiräder lehnen sich nach innen (wie im Verkehr, trafficView): Rollen zählt hier nach außen.
      euler.set(p.twoWheeled ? -p.roll : p.roll, p.heading, p.pitch, 'YZX');
      quaternion.setFromEuler(euler);
      position.set(p.x, p.lift, -p.y);
      matrix.compose(position, quaternion, unit);
      active.setMatrixAt(0, matrix);
      setVehicleBrake(active, 0, p.braking ? 1 : 0);
      vehicleMeshChanged(active);
      if (crankMesh && crankHub && activeModel === 'bike') {
        crankTurn.setFromAxisAngle(crankAxis, p.crank ?? 0);
        crankMatrix.compose(crankAt.set(crankHub.x, crankHub.y, crankHub.z), crankTurn, unit).premultiply(matrix);
        crankMesh.setMatrixAt(0, crankMatrix);
        vehicleMeshChanged(crankMesh);
      }
      if (wheelSpec && wheelHandles) applyWheels(wheelSpec, wheelHandles, p.steer ?? 0, p.wheelSpin ?? 0);
      // Scheinwerferkegel flach auf der Straße vor dem Auto.
      euler.set(0, p.heading, 0, 'YZX');
      quaternion.setFromEuler(euler);
      const reach = p.length / 2 + 4.8;
      position.set(p.x + Math.cos(p.heading) * reach, 0.03, -(p.y + Math.sin(p.heading) * reach));
      beam.position.copy(position);
      beam.quaternion.copy(quaternion);
      beam.visible = night > 0.05 && !p.twoWheeled;
    },
    setNight(value) {
      night = value;
      material.setNight(value);
      beamMaterial.opacity = 0.32 * night;
      beam.visible = active !== null && night > 0.05 && beam.visible;
    },
    dispose() {
      for (const mesh of meshes.values()) mesh.geometry.dispose();
      crankMesh?.geometry.dispose();
      beamGeometry.dispose();
      beamMaterial.dispose();
      (beamMaterial.map as { dispose(): void } | null)?.dispose();
      material.dispose();
    },
  };
}
