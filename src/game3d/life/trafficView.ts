// Der Verkehr im Bild: je Fahrzeugart eine nahe und eine ferne Stufe als InstancedMesh, Scheinwerferkegel auf dem Asphalt
// bei Nacht, Figuren auf Rad und E-Roller, Ampelmasten mit Lampen. Liest nur die Simulation (traffic.ts, lanes.ts).
// Nah (unter NEAR_DISTANCE) sind die Räder eigene Instanzen (ein InstancedMesh je Art, dazu bei Rad und Roller die Gabel):
// Sie rollen mit der gefahrenen Strecke, die Vorderräder schlagen nach der Krümmung der Bahn ein (Ackermann), beim Zweirad
// lenkt die Gabel leicht. Auto-Räder hängen an der Achse auf dem Boden, Zweirad-Räder lehnen sich mit dem Rahmen. Fern
// bleibt das Fahrzeug zusammengesetzt und starr.

import {
  AdditiveBlending,
  type BufferGeometry,
  Color,
  Euler,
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
import { LIGHT_STYLE } from '../engine/lightStyle';
import { createRideAnimator, placeRider, type RideAnimator, type RideKind } from '../people/rideAnimator';
import type { Figure } from '../people/types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  HIDE_DISTANCE,
  NEAR_DISTANCE,
  restOffset,
  setVehicleBrake,
  setVehiclePaint,
  type VehicleMesh,
  vehicleBodyWithCranksGeometry,
  vehicleForkGeometry,
  vehicleGeometry,
  vehicleMeshChanged,
  vehicleWheelGeometry,
  vehicleWheels,
  type WheelSpec,
} from '../world/vehicles';
import { ackermann, axleMatrix, bikeMatrices, rollAngle, steerFromCurvature } from '../world/wheelRig';
import { type Cast, type FigureClock, LOD_FAR } from './cast';
import { blend, type Chassis, createChassis, followRear, lerpStep, type Tilt, updateTilt } from './chassis';
import { modelYaw } from './geom';
import { softSpot } from './glow';
import { type LaneNet, lightColor } from './lanes';
import { merge, PAINTS, part, profile, tube } from './models';
import { TRAFFIC_STEP, VEHICLE_KINDS, VEHICLE_SPECS, type Vehicle, type VehicleKind } from './traffic';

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
  /** Nah: Karosserie ohne Räder, wenn das Modell getrennte Räder hat (sonst zusammengesetzt). */
  near: VehicleMesh;
  far: VehicleMesh;
  wheels: VehicleMesh | null;
  fork: VehicleMesh | null;
  specs: readonly WheelSpec[];
  wheelbase: number;
  track: number;
  bike: boolean;
}

/** Wo das Bild zwischen den festen Schritten der Simulation steht. */
export interface TrafficFrame {
  /** Zählt jeden Schritt der Simulation. */
  tick: number;
  /** 0 bis 1: Anteil des nächsten Schritts, der schon vergangen ist. */
  alpha: number;
}

/** Zustand eines Fahrzeugs im Bild: letzter und jetziger Schritt der Simulation und das weich geführte Fahrgestell. */
interface Pose {
  chassis: Chassis;
  tick: number;
  px: number;
  py: number;
  cx: number;
  cy: number;
  /** Gefahrene Strecke der Vorderachse (Meter) und weich geführter Einschlag der Vorderräder (links positiv). */
  travelled: number;
  steer: number;
  /** Tempo und Beschleunigung aus den Schritten. */
  speed: number;
  accel: number;
  seen: number;
  /** Weich geführtes Bremslicht (0..1) und bis wann es mindestens an bleibt (Spielsekunden). */
  brake: number;
  brakeUntil: number;
}

const TILT: Readonly<Record<VehicleKind, Tilt>> = {
  hatch: { roll: 0.012, rollMax: 0.045, pitch: 0.007, pitchMax: 0.035 },
  sedan: { roll: 0.012, rollMax: 0.045, pitch: 0.007, pitchMax: 0.035 },
  van: { roll: 0.016, rollMax: 0.06, pitch: 0.009, pitchMax: 0.045 },
  taxi: { roll: 0.012, rollMax: 0.045, pitch: 0.007, pitchMax: 0.035 },
  bike: { roll: 0.05, rollMax: 0.3, pitch: 0, pitchMax: 0 },
  escooter: { roll: 0.04, rollMax: 0.22, pitch: 0, pitchMax: 0 },
};
/** Fahrräder und Roller legen sich in die Kurve (nach innen), Autos neigen sich leicht nach außen. */
/** Achsabstand als Anteil der Fahrzeuglänge. */
const AXLE_SHARE = 0.6;

const LEANS: ReadonlySet<VehicleKind> = new Set(['bike', 'escooter']);

export interface TrafficView {
  update(dt: number, vehicles: readonly Vehicle[], time: number, camera: Object3D, frame: TrafficFrame): void;
  setNight(night: number): void;
  dispose(): void;
}

export function createTrafficView(
  group: Group,
  net: LaneNet,
  cast: Cast,
  clock: FigureClock,
  groundAt: (x: number, y: number) => number = () => 0,
): TrafficView {
  const material = createVehicleMaterial();
  // Anhebung je Art, damit die Unterseite des Modells auf dem Boden liegt (aus der Geometrie gemessen).
  const rest = new Map<VehicleKind, number>(VEHICLE_KINDS.map((k) => [k, restOffset(MODEL_OF[k])]));
  const meshes = new Map<VehicleKind, KindMeshes>();
  const disposables: { dispose(): void }[] = [material];
  for (const kind of VEHICLE_KINDS) {
    const model = MODEL_OF[kind];
    const specs = vehicleWheels(model);
    const separate = specs.length > 0;
    const make = (geometry: BufferGeometry, capacity: number) => {
      const mesh = createVehicleMesh(geometry, material, capacity);
      mesh.count = 0;
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.frustumCulled = false;
      group.add(mesh);
      disposables.push(mesh.geometry);
      return mesh;
    };
    const front = specs.find((w) => w.steer);
    const rear = specs.find((w) => !w.steer);
    const forkGeometry = vehicleForkGeometry(model);
    meshes.set(kind, {
      near: make(separate ? vehicleBodyWithCranksGeometry(model) : vehicleGeometry(model, 'near'), CAPACITY[kind]),
      far: make(vehicleGeometry(model, 'far'), CAPACITY[kind]),
      // Alle Räder eines Modells sind gleich: eine Geometrie, eine Instanz je Rad.
      wheels: separate ? make(vehicleWheelGeometry(model, specs[0].id), CAPACITY[kind] * specs.length) : null,
      fork: forkGeometry ? make(forkGeometry, CAPACITY[kind]) : null,
      specs,
      wheelbase: front && rear ? front.x - rear.x : 2.5,
      track: front ? Math.abs(front.z) * 2 : 1.5,
      bike: forkGeometry !== null,
    });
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
  // Haltung der Fahrer: dieselbe Rechnung wie beim Spieler (people/ridePose.ts); Fahrräder im Verkehr treten nicht, sie rollen
  // mit waagerechten Pedalen (die Kurbeln sind fest im Modell), und halten ohne Fuß am Boden.
  const animators = new Map<number, RideAnimator>();
  const matrix = new Matrix4();
  const quat = new Quaternion();
  const pos = new Vector3();
  const scale = new Vector3(1, 1, 1);
  const color = new Color();
  const euler = new Euler(0, 0, 0, 'YZX');
  const wheelMat = new Matrix4();
  const bikeOut = { front: new Matrix4(), rear: new Matrix4(), fork: new Matrix4() };
  let groundNow = 0;
  const groundFn = () => groundNow;
  const poses = new Map<number, Pose>();
  let frameNo = 0;
  const LIGHT_COLORS = { red: 0xff2a1a, yellow: 0xffb020, green: 0x2cff7a };
  let night = 0;

  return {
    setNight(value) {
      night = value;
      material.setNight(value);
      beamMaterial.opacity = LIGHT_STYLE.vehicle.beamOpacity * night;
    },
    update(dt, vehicles, time, camera, frame) {
      const counts = new Map<VehicleKind, [number, number, number]>(VEHICLE_KINDS.map((k) => [k, [0, 0, 0]]));
      const camX = camera.position.x;
      const camZ = camera.position.z;
      let beamCount = 0;
      const alive = new Set<number>();
      frameNo++;
      for (const v of vehicles) {
        const kind = v.kind;
        const spec = VEHICLE_SPECS[kind];
        // Lage zwischen den Schritten, Richtung vom Fahrgestell (Hinterachse folgt der Vorderachse).
        let pose = poses.get(v.id);
        if (!pose) {
          pose = {
            chassis: createChassis(v.x, v.y, v.dx, v.dy, spec.length * AXLE_SHARE),
            tick: frame.tick,
            px: v.x,
            py: v.y,
            cx: v.x,
            cy: v.y,
            travelled: 0,
            steer: 0,
            speed: v.speed,
            accel: 0,
            seen: frameNo,
            brake: 0,
            brakeUntil: -1,
          };
          poses.set(v.id, pose);
        }
        pose.seen = frameNo;
        if (pose.tick !== frame.tick) {
          const steps = Math.max(1, frame.tick - pose.tick);
          pose.accel = (v.speed - pose.speed) / (steps * TRAFFIC_STEP);
          pose.speed = v.speed;
          pose.tick = frame.tick;
          pose.px = pose.cx;
          pose.py = pose.cy;
          pose.cx = v.x;
          pose.cy = v.y;
          // Sprung (Fahrzeug neu gesetzt): nicht überblenden.
          if (Math.hypot(pose.cx - pose.px, pose.cy - pose.py) > 6) {
            pose.px = pose.cx;
            pose.py = pose.cy;
          }
        }
        const x = lerpStep(pose.px, pose.cx, frame.alpha);
        const y = lerpStep(pose.py, pose.cy, frame.alpha);
        const dist = Math.hypot(x - camX, -y - camZ);
        const ch = pose.chassis;
        // Auch unsichtbare Fahrzeuge führen das Fahrgestell weiter, damit es beim Auftauchen nicht springt; weit weg
        // reicht der Ort der Simulation.
        if (dist > HIDE_DISTANCE) {
          ch.fx = x;
          ch.fy = y;
          ch.rx = x - v.dx * spec.length * AXLE_SHARE;
          ch.ry = y - v.dy * spec.length * AXLE_SHARE;
          ch.hx = v.dx;
          ch.hy = v.dy;
          continue;
        }
        // Die Simulation liefert die Mitte des Fahrzeugs auf einem Weg mit stetiger Richtung und Krümmung. Daraus die
        // Vorderachse (halber Achsabstand voraus, zur Kurveninnenseite versetzt), die Hinterachse folgt, die Karosserie
        // sitzt in der Mitte zwischen beiden und zeigt von hinten nach vorn.
        const wb = spec.length * AXLE_SHARE;
        const bend = (v.kappa * wb * wb) / 8;
        const lastFx = ch.fx;
        const lastFy = ch.fy;
        followRear(ch, x + v.dx * wb * 0.5 - v.dy * bend, y + v.dy * wb * 0.5 + v.dx * bend, wb, v.dx, v.dy);
        const bx = (ch.fx + ch.rx) / 2;
        const by = (ch.fy + ch.ry) / 2;
        // Räder: gefahrene Strecke (Sprünge zählen nicht) und weich nachgeführter Einschlag aus der Krümmung der Bahn.
        const moved = Math.hypot(ch.fx - lastFx, ch.fy - lastFy);
        if (moved < 3) pose.travelled += moved;
        updateTilt(ch, dt, pose.speed, pose.accel, TILT[kind]);
        // Boden: Räder bleiben auf der Straße, am Bordstein steigen sie weich auf die Kante.
        let ground = 0;
        if (spec.edge) {
          ground = groundAt(bx, by);
          const hl = spec.length / 2;
          ground = Math.max(
            ground,
            groundAt(bx + ch.hx * hl, by + ch.hy * hl),
            groundAt(bx - ch.hx * hl, by - ch.hy * hl),
          );
          ch.lift += (ground - ch.lift) * blend(dt, 0.08);
        }
        const slot = counts.get(kind) as [number, number, number];
        const lod = dist < NEAR_DISTANCE ? 0 : 1;
        const index = slot[lod];
        if (index >= CAPACITY[kind]) continue;
        slot[lod] = index + 1;
        const m = meshes.get(kind) as KindMeshes;
        const mesh = lod === 0 ? m.near : m.far;
        const lean = LEANS.has(kind);
        // Datenachsen (x Osten, y Norden) zur Szene (z = −y): Gier um Y, Nicken um Z (Nase hoch positiv), Rollen um X.
        euler.set(lean ? -ch.roll : ch.roll, ch.yaw, ch.pitch, 'YZX');
        quat.setFromEuler(euler);
        pos.set(bx, ch.lift + (rest.get(kind) ?? 0), -by);
        matrix.compose(pos, quat, scale);
        mesh.setMatrixAt(index, matrix);
        if (lod === 0 && m.wheels) {
          const wheels = m.wheels;
          const spin = rollAngle(pose.travelled, m.specs[0].r);
          const limit = m.bike ? 0.3 : 0.6;
          const goal = steerFromCurvature(v.kappa, m.wheelbase, limit) * (m.bike ? 0.6 : 1);
          pose.steer += (goal - pose.steer) * blend(dt, 0.12);
          if (m.bike) {
            bikeMatrices(MODEL_OF[kind], matrix, spin, pose.steer, bikeOut);
            wheels.setMatrixAt(slot[2]++, bikeOut.front);
            wheels.setMatrixAt(slot[2]++, bikeOut.rear);
            if (m.fork) m.fork.setMatrixAt(index, bikeOut.fork);
          } else {
            // Auto: nur die Gierung, die Räder bleiben an der Achse auf dem Boden unter der geneigten Karosserie.
            euler.set(0, ch.yaw, 0, 'YZX');
            quat.setFromEuler(euler);
            pos.set(bx, 0, -by);
            wheelMat.compose(pos, quat, scale);
            groundNow = ch.lift + (rest.get(kind) ?? 0);
            const [left, right] = ackermann(pose.steer, m.wheelbase, m.track);
            for (const wheel of m.specs) {
              const turn = !wheel.steer ? 0 : wheel.side === 'l' ? left : right;
              axleMatrix(wheel, wheelMat, spin, turn, matrix, groundFn);
              wheels.setMatrixAt(slot[2]++, matrix);
            }
          }
        }
        const paints = PAINTS[kind];
        setVehiclePaint(mesh, index, paints[v.paint % paints.length]);
        // Bremslichter: beim Bremsen heller (die Rücklichter fallen dann auf).
        // (Die Simulation schaltet `braking` bei jeder kleinen Verzögerung um: Das Licht hält mindestens `brakeHold` Sekunden
        // und blendet weich ein und aus, sonst flackert es bei jedem Anrollen im Stau.)
        if (v.braking) pose.brakeUntil = time + LIGHT_STYLE.vehicle.brakeHold;
        const brakeTarget = time < pose.brakeUntil ? 1 : 0;
        const brakeTime = brakeTarget > pose.brake ? LIGHT_STYLE.vehicle.brakeAttack : LIGHT_STYLE.vehicle.brakeRelease;
        pose.brake += (brakeTarget - pose.brake) * Math.min(1, dt / brakeTime);
        setVehicleBrake(mesh, index, pose.brake);
        if (!spec.edge && night > 0.05 && beamCount < 60) {
          const reach = spec.length / 2 + 4.8;
          euler.set(0, ch.yaw, 0, 'YZX');
          quat.setFromEuler(euler);
          pos.set(bx + ch.hx * reach, 0.03, -(by + ch.hy * reach));
          matrix.compose(pos, quat, scale);
          beams.setMatrixAt(beamCount++, matrix);
        }
        // Figur auf Rad und Roller.
        if (spec.edge) {
          alive.add(v.id);
          let rider = riders.get(v.id);
          if (!rider) {
            rider = cast.take('rider', ['casual', 'sporty', 'night']) ?? undefined;
            if (rider) {
              riders.set(v.id, rider);
            }
          }
          if (rider) {
            let anim = animators.get(v.id);
            if (!anim) {
              anim = createRideAnimator(rider, kind as RideKind, { stand: kind !== 'bike' });
              animators.set(v.id, anim);
            }
            const distance = Math.hypot(bx - camera.position.x, -by - camera.position.z);
            // Weit weg und im Verteilertakt nur die Lage; die Haltung rechnet, wenn die Figur gezeichnet wird (nah genug).
            if (distance < LOD_FAR) {
              anim.update({
                dt,
                speed: pose.speed,
                roll: ch.roll,
                steer: Math.atan(v.kappa * (kind === 'bike' ? 1.06 : 0.91)),
                throttle: pose.speed > 0.8 ? 1 : 0,
                brake: v.braking ? 1 : 0,
                lift: ch.lift,
              });
            }
            placeRider(
              rider.object,
              { x: bx, y: ch.lift + (rest.get(kind) ?? 0), z: -by },
              ch.yaw,
              ch.roll,
              ch.pitch,
              anim.offset,
            );
            const shown = clock.tick(rider, dt, 0, distance);
            rider.object.visible = shown;
          }
        }
      }
      for (const [id, pose] of poses) if (pose.seen !== frameNo) poses.delete(id);
      for (const [id, rider] of riders) {
        if (!alive.has(id)) {
          animators.get(id)?.release();
          animators.delete(id);
          cast.release(rider);
          riders.delete(id);
        }
      }
      for (const [kind, m] of meshes) {
        const [nearCount, farCount, wheelCount] = counts.get(kind) as [number, number, number];
        m.near.count = nearCount;
        m.far.count = farCount;
        vehicleMeshChanged(m.near);
        vehicleMeshChanged(m.far);
        if (m.wheels) {
          m.wheels.count = wheelCount;
          m.wheels.visible = wheelCount > 0;
          m.wheels.instanceMatrix.needsUpdate = true;
        }
        if (m.fork) {
          m.fork.count = nearCount;
          m.fork.visible = nearCount > 0;
          m.fork.instanceMatrix.needsUpdate = true;
        }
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
      for (const anim of animators.values()) anim.release();
      animators.clear();
      for (const rider of riders.values()) cast.release(rider);
      riders.clear();
      for (const m of meshes.values()) {
        group.remove(m.near, m.far);
        if (m.wheels) group.remove(m.wheels);
        if (m.fork) group.remove(m.fork);
      }
      for (const d of disposables) d.dispose();
    },
  };
}
