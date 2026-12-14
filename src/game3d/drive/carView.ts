// Das Auto des Spielers im Bild: Karosserie und Räder aus dem Blender-Modell (gleiches Modell und gleicher Lack wie das
// geparkte oder das aus dem Verkehr genommene; Räder als eigene Instanzen, ein Draw Call mehr), Bremslichter und bei Nacht
// ein Scheinwerferkegel auf dem Asphalt. Die Räder rollen mit der gefahrenen Strecke, die vorderen schlagen nach Ackermann
// ein, alle hängen an der Achse auf dem Boden (die Karosserie federt, nickt und rollt darüber); beim Zweirad lenken Gabel,
// Lenker und Vorderrad. Bei blockierender Handbremse stehen die Hinterräder.

import {
  AdditiveBlending,
  type BufferGeometry,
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
  vehicleBodyGeometry,
  vehicleCrank,
  vehicleCrankGeometry,
  vehicleForkGeometry,
  vehicleGeometry,
  vehicleMeshChanged,
  vehicleWheelGeometry,
  vehicleWheels,
  type WheelSpec,
} from '../world/vehicles';
import { axleMatrix, bikeMatrices, type WheelGround } from '../world/wheelRig';
import { wheelBottom } from './contact';
import { ackermann } from './wheels';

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
  /** Lenkwinkel (links positiv) und Drehwinkel der Räder (wächst beim Vorwärtsfahren) beim Radradius `wheelRadius`. */
  steer?: number;
  wheelSpin?: number;
  wheelRadius?: number;
  /** Handbremse blockiert die Hinterräder (Auto). */
  handbrake?: boolean;
  /** Bodenhöhe an einem Ort (Daten-Koordinaten); ohne Angabe ist der Boden flach auf null. */
  groundAt?: WheelGround;
  /** Fahrrad: Winkel der rechten Kurbel (0 = waagerecht vorn, wächst gegen den Uhrzeigersinn von rechts gesehen). */
  crank?: number;
}

export interface CarView {
  readonly group: Group;
  show(model: string, paint: number): void;
  hide(): void;
  place(placement: CarPlacement): void;
  setNight(night: number): void;
  dispose(): void;
}

const euler = new Euler(0, 0, 0, 'YZX');
const quaternion = new Quaternion();
const position = new Vector3();
const unit = new Vector3(1, 1, 1);
const matrix = new Matrix4();
const yawMatrix = new Matrix4();
const wheelOut = new Matrix4();
const bikeOut = { front: new Matrix4(), rear: new Matrix4(), fork: new Matrix4() };
const flat: WheelGround = () => 0;
/** Die Räder eines Autos stehen mit dem Bogen auf dem Boden (drive/contact.ts), nicht mit einem Punkt. */
let contactGround: WheelGround = flat;
let contactHeading = 0;
let contactRadius = 0;
const contact: WheelGround = (x, y) => wheelBottom(contactGround, x, y, contactHeading, contactRadius);

/** Karosserie, Räder und Gabel eines Modells. */
interface Rig {
  model: string;
  body: VehicleMesh;
  wheels: VehicleMesh | null;
  fork: VehicleMesh | null;
  specs: readonly WheelSpec[];
  wheelbase: number;
  track: number;
  bike: boolean;
}

export function createCarView(): CarView {
  const group = new Group();
  group.name = 'drive:car';
  const material = createVehicleMaterial();
  const rigs = new Map<string, Rig>();
  const make = (geometry: BufferGeometry, capacity: number): VehicleMesh => {
    const mesh = createVehicleMesh(geometry, material, capacity);
    mesh.count = 0;
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.frustumCulled = false;
    mesh.visible = false;
    group.add(mesh);
    return mesh;
  };
  for (const model of DRIVABLE_MODELS) {
    const specs = vehicleWheels(model);
    const front = specs.find((w) => w.steer);
    const rear = specs.find((w) => !w.steer);
    const fork = vehicleForkGeometry(model);
    const separate = specs.length > 0;
    rigs.set(model, {
      model,
      body: make(separate ? vehicleBodyGeometry(model, 'near') : vehicleGeometry(model, 'near'), 1),
      // Alle Räder eines Modells haben dieselbe Geometrie (um die Radmitte): eine Instanz je Rad.
      wheels: separate ? make(vehicleWheelGeometry(model, specs[0].id), specs.length) : null,
      fork: fork ? make(fork, 1) : null,
      specs,
      wheelbase: front && rear ? front.x - rear.x : 2.5,
      track: front ? Math.abs(front.z) * 2 : 1.5,
      bike: fork !== null,
    });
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

  let active: Rig | null = null;
  let night = 0;
  /** Drehwinkel der Hinterräder (stehen bei blockierender Handbremse) und letzter Drehwinkel der Fahrsimulation. */
  let rearSpin = 0;
  let lastSpin = 0;
  const each = (fn: (mesh: VehicleMesh) => void) => {
    for (const rig of rigs.values()) {
      fn(rig.body);
      if (rig.wheels) fn(rig.wheels);
      if (rig.fork) fn(rig.fork);
    }
  };

  const placeWheels = (rig: Rig, p: CarPlacement) => {
    const wheels = rig.wheels as VehicleMesh;
    const spin = p.wheelSpin ?? 0;
    // Drehwinkel des Modells (die Simulation rechnet mit ihrem Radradius, das Modell hat seinen eigenen).
    const scale = (p.wheelRadius ?? rig.specs[0].r) / rig.specs[0].r;
    const front = spin * scale;
    if (Number.isNaN(lastSpin)) rearSpin = front;
    else if (!p.handbrake) rearSpin += (spin - lastSpin) * scale;
    lastSpin = spin;
    const steer = p.steer ?? 0;
    if (rig.bike) {
      bikeMatrices(rig.model, matrix, -front, Math.max(-0.6, Math.min(0.6, steer)), bikeOut);
      wheels.setMatrixAt(0, bikeOut.front);
      wheels.setMatrixAt(1, bikeOut.rear);
      vehicleMeshChanged(wheels);
      if (rig.fork) {
        rig.fork.setMatrixAt(0, bikeOut.fork);
        vehicleMeshChanged(rig.fork);
      }
      return;
    }
    // Auto: Gierung allein (ohne Rollen und Nicken), die Räder bleiben an der Achse auf dem Boden.
    euler.set(0, p.heading, 0, 'YZX');
    quaternion.setFromEuler(euler);
    position.set(p.x, 0, -p.y);
    yawMatrix.compose(position, quaternion, unit);
    const [left, right] = ackermann(steer, rig.wheelbase, rig.track);
    contactGround = p.groundAt ?? flat;
    contactHeading = p.heading;
    rig.specs.forEach((wheel, i) => {
      const turn = !wheel.steer ? 0 : wheel.side === 'l' ? left : right;
      // Der Boden unter dem Rad ist die Unterkante des Bogens (an einer Kante stützt sich das Rad schon vor der Achse ab).
      contactRadius = wheel.r;
      axleMatrix(wheel, yawMatrix, wheel.steer ? -front : -rearSpin, turn, wheelOut, p.groundAt ? contact : flat);
      wheels.setMatrixAt(i, wheelOut);
    });
    vehicleMeshChanged(wheels);
  };

  return {
    group,
    show(model, paint) {
      active = rigs.get(model) ?? (rigs.get('klein') as Rig);
      const shown = active;
      each((mesh) => {
        const on = mesh === shown.body || mesh === shown.wheels || mesh === shown.fork;
        mesh.visible = on;
        mesh.count = on ? (mesh === shown.wheels ? shown.specs.length : 1) : 0;
      });
      setVehiclePaint(active.body, 0, paint);
      rearSpin = 0;
      lastSpin = Number.NaN;
      if (crankMesh) {
        crankMesh.visible = shown.model === 'bike';
        crankMesh.count = shown.model === 'bike' ? 1 : 0;
      }
      beam.visible = night > 0.05 && model !== 'bike' && model !== 'escooter';
    },
    hide() {
      active = null;
      if (crankMesh) {
        crankMesh.visible = false;
        crankMesh.count = 0;
      }
      each((mesh) => {
        mesh.visible = false;
        mesh.count = 0;
      });
      beam.visible = false;
    },
    place(p) {
      if (!active) return;
      // Zweiräder lehnen sich nach innen (wie im Verkehr, trafficView): Rollen zählt hier nach außen.
      euler.set(p.twoWheeled ? -p.roll : p.roll, p.heading, p.pitch, 'YZX');
      quaternion.setFromEuler(euler);
      position.set(p.x, p.lift, -p.y);
      matrix.compose(position, quaternion, unit);
      active.body.setMatrixAt(0, matrix);
      setVehicleBrake(active.body, 0, p.braking ? 1 : 0);
      vehicleMeshChanged(active.body);
      if (active.wheels) placeWheels(active, p);
      if (crankMesh && crankHub && active.model === 'bike') {
        crankTurn.setFromAxisAngle(crankAxis, p.crank ?? 0);
        crankMatrix.compose(crankAt.set(crankHub.x, crankHub.y, crankHub.z), crankTurn, unit).premultiply(matrix);
        crankMesh.setMatrixAt(0, crankMatrix);
        vehicleMeshChanged(crankMesh);
      }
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
      each((mesh) => mesh.geometry.dispose());
      crankMesh?.geometry.dispose();
      beamGeometry.dispose();
      beamMaterial.dispose();
      (beamMaterial.map as { dispose(): void } | null)?.dispose();
      material.dispose();
    },
  };
}
