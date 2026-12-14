// Busse im Bild: Gelenkbusse (zwei Teile) und Solobusse als Instanzen der Blender-Modelle (Niederflur, weiß mit roter Schürze,
// ohne Logo). An der Haltestelle öffnen sich die Türen (`bus_door`, eigene Instanzen auf der rechten Seite).
// Die Zielanzeigen (Linie und Ziel, orange auf Schwarz) sind Vierecke aus dem gemeinsamen Schildatlas (signs.ts). Die
// Rechnung steht in busPlan.ts; hier wird sie nur gezeichnet.

import { type Group, Matrix4, type Object3D, Quaternion, Vector3 } from 'three';
import {
  createVehicleMaterial,
  createVehicleMesh,
  NEAR_DISTANCE,
  restOffset,
  setVehicleBrake,
  VEHICLE_MODELS,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
} from '../world/vehicles';
import { type BusSim, routeAt } from './busPlan';
import type { LaneNet } from './lanes';
import type { SignBoard } from './signs';
import { BUS_LINES, BUS_SECTIONS } from './transit';

export interface BusView {
  update(camera: Object3D, alpha?: number): void;
  setNight(night: number): void;
  readonly active: number;
  dispose(): void;
}

const UP = new Vector3(0, 1, 0);
const UNIT = new Vector3(1, 1, 1);
const CAPACITY = 8;
/** Halbe Längen der Wagenteile (Modell) und Lücke dazwischen (Faltenbalg). */
const FRONT_HALF = BUS_SECTIONS.front / 2;
const REAR_HALF = BUS_SECTIONS.rear / 2;
const BELLOWS = BUS_SECTIONS.bellows;
const SOLO_HALF = BUS_SECTIONS.solo / 2;
/** Türflügel: Tiefe, mit der sie aus der Wand treten, Weg zur Seite, halbe Breite eines Flügels, Lage zur Mitte (Modell). */
const DOOR_PLUG = 0.12;
const DOOR_SLIDE = 0.58;
const DOOR_HALF = 0.3;
const DOOR_WALL = 1.25;
const LEAVES_PER_BUS = 8;
/** Sekunden nach dem Anhalten, bis die Türen aufgehen, und wie lange sie zum Auf- und Zugehen brauchen. */
const DOOR_DELAY = 0.5;
const DOOR_TIME = 1.1;

const smooth = (t: number): number => {
  const k = Math.max(0, Math.min(1, t));
  return k * k * (3 - 2 * k);
};

type SignDef = { id: string; p: [number, number, number]; n: [number, number, number]; w: number; h: number };

export function createBusView(
  group: Group,
  net: LaneNet,
  sim: BusSim,
  board: SignBoard,
  groundAt: (x: number, y: number) => number,
): BusView {
  const material = createVehicleMaterial({ lights: true });
  // Anhebung je Modell: Die Unterseite der Räder liegt auf dem Boden (aus der Geometrie gemessen).
  const rest = {
    bus_solo: restOffset('bus_solo'),
    bus_front: restOffset('bus_front'),
    bus_rear: restOffset('bus_rear'),
  };
  const disposables: { dispose(): void }[] = [material];
  const makeMesh = (model: string, lod: 'near' | 'far', capacity = CAPACITY): VehicleMesh => {
    const mesh = createVehicleMesh(vehicleGeometry(model, lod), material, capacity);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.frustumCulled = false;
    mesh.visible = false;
    group.add(mesh);
    disposables.push(mesh.geometry);
    return mesh;
  };
  const leafMesh = makeMesh('bus_door', 'near', CAPACITY * LEAVES_PER_BUS);
  const doorXs = {
    bus_solo: VEHICLE_MODELS.bus_solo.doors ?? [],
    bus_front: VEHICLE_MODELS.bus_front.doors ?? [],
    bus_rear: VEHICLE_MODELS.bus_rear.doors ?? [],
  };
  const leafMatrix = new Matrix4();
  const shift = new Matrix4();
  const meshes = {
    bus_solo: { near: makeMesh('bus_solo', 'near'), far: makeMesh('bus_solo', 'far') },
    bus_front: { near: makeMesh('bus_front', 'near'), far: makeMesh('bus_front', 'far') },
    bus_rear: { near: makeMesh('bus_rear', 'near'), far: makeMesh('bus_rear', 'far') },
  };
  const signOf = (model: string, id: string): SignDef | undefined =>
    VEHICLE_MODELS[model].signs?.find((sign) => sign.id === id) as SignDef | undefined;

  interface Shown {
    quads: number[];
    /** Längster Halt, der an dieser Haltestelle gesehen wurde (Sekunden), für den Ablauf der Türen. */
    dwellMax: number;
  }
  const shown = new Map<number, Shown>();
  const free: number[] = [];
  const take = (): number => free.pop() ?? board.quad();
  const cells = BUS_LINES.map((line) => board.ledCell(line.id, line.dest));

  const matrix = new Matrix4();
  const rotation = new Quaternion();
  const position = new Vector3();
  const a = { x: 0, y: 0, dx: 1, dy: 0 };
  const corners = [new Vector3(), new Vector3(), new Vector3(), new Vector3()] as [Vector3, Vector3, Vector3, Vector3];
  let active = 0;

  const placeSign = (quad: number, sign: SignDef, world: Matrix4) => {
    const n = new Vector3(...sign.n).normalize();
    const up = new Vector3(0, 1, 0).addScaledVector(n, -n.y).normalize();
    const right = new Vector3().crossVectors(up, n).normalize();
    // Etwas vor die Vertiefung legen, sonst verdeckt deren Rückwand die Anzeige.
    const c = new Vector3(...sign.p).addScaledVector(n, 0.03);
    const set = (target: Vector3, sx: number, sy: number) =>
      target
        .copy(c)
        .addScaledVector(right, (sx * sign.w) / 2)
        .addScaledVector(up, (sy * sign.h) / 2)
        .applyMatrix4(world);
    set(corners[0], -1, -1);
    set(corners[1], 1, -1);
    set(corners[2], 1, 1);
    set(corners[3], -1, 1);
    board.setCorners(quad, corners);
  };

  /** Wagenteil mit Mitte `back + half` hinter der Front (Bogenlänge) als Matrix. */
  const sectionMatrix = (centerArc: number, half: number, line: number, lift: number): Matrix4 | null => {
    const route = sim.routes[line];
    if (!route) return null;
    const front = routeAt(net, route, Math.max(0, centerArc + half), { ...a });
    const back = routeAt(net, route, Math.max(0, centerArc - half), { x: 0, y: 0, dx: 1, dy: 0 });
    const cx = (front.x + back.x) / 2;
    const cy = (front.y + back.y) / 2;
    const yaw = Math.atan2(front.y - back.y, front.x - back.x);
    rotation.setFromAxisAngle(UP, yaw);
    return matrix
      .compose(
        position.set(cx, Math.max(groundAt(cx, cy), groundAt(front.x, front.y), groundAt(back.x, back.y)) + lift, -cy),
        rotation,
        UNIT,
      )
      .clone();
  };

  return {
    get active() {
      return active;
    },
    update(camera, alpha = 1) {
      active = 0;
      const used = { solo: [0, 0], front: [0, 0], rear: [0, 0] };
      let leaves = 0;
      const live = new Set<number>();
      for (const bus of sim.buses) {
        const route = sim.routes[bus.line];
        if (!route) continue;
        live.add(bus.id);
        active++;
        let entry = shown.get(bus.id);
        if (!entry) {
          entry = { quads: [take(), take()], dwellMax: 0 };
          shown.set(bus.id, entry);
          board.setCell(entry.quads[0], cells[bus.line]);
          board.setCell(entry.quads[1], cells[bus.line]);
        }
        if (bus.dwell > 0) entry.dwellMax = Math.max(entry.dwellMax, bus.dwell);
        else entry.dwellMax = 0;
        // Türen: gehen kurz nach dem Anhalten auf und schon vor der Abfahrt wieder zu.
        const opened =
          bus.dwell > 0
            ? Math.min(
                smooth((entry.dwellMax - bus.dwell - DOOR_DELAY) / DOOR_TIME),
                smooth((bus.dwell - 0.3) / DOOR_TIME),
              )
            : 0;
        // Zwischen zwei festen Schritten des Verkehrs überblenden (Sprünge, etwa nach einem Neusetzen, nicht).
        const jump = Math.abs(bus.s - bus.prevS) > 6;
        const arc = jump ? bus.s : bus.prevS + (bus.s - bus.prevS) * Math.max(0, Math.min(1, alpha));
        const artic = BUS_LINES[bus.line].model === 'artic';
        const parts: { model: 'bus_solo' | 'bus_front' | 'bus_rear'; matrix: Matrix4 | null }[] = artic
          ? [
              { model: 'bus_front', matrix: sectionMatrix(arc - FRONT_HALF, FRONT_HALF, bus.line, rest.bus_front) },
              {
                model: 'bus_rear',
                matrix: sectionMatrix(arc - 2 * FRONT_HALF - BELLOWS - REAR_HALF, REAR_HALF, bus.line, rest.bus_rear),
              },
            ]
          : [{ model: 'bus_solo', matrix: sectionMatrix(arc - SOLO_HALF, SOLO_HALF, bus.line, rest.bus_solo) }];
        parts.forEach((part, k) => {
          if (!part.matrix) return;
          const cx = position.setFromMatrixPosition(part.matrix);
          const close = Math.hypot(cx.x - camera.position.x, cx.z - camera.position.z) < NEAR_DISTANCE + 8;
          const slotKey = part.model === 'bus_solo' ? 'solo' : part.model === 'bus_front' ? 'front' : 'rear';
          const idx = close ? 0 : 1;
          const slot = used[slotKey][idx]++;
          if (slot >= CAPACITY) {
            used[slotKey][idx]--;
            return;
          }
          const mesh = meshes[part.model][close ? 'near' : 'far'];
          mesh.setMatrixAt(slot, part.matrix);
          setVehicleBrake(mesh, slot, bus.braking ? 1 : 0);
          if (close && leaves + doorXs[part.model].length * 2 <= CAPACITY * LEAVES_PER_BUS) {
            const plug = smooth(opened / 0.35) * DOOR_PLUG;
            const slide = smooth((opened - 0.3) / 0.7) * DOOR_SLIDE;
            for (const dx of doorXs[part.model]) {
              for (const leaf of [-1, 1]) {
                leafMatrix
                  .copy(part.matrix)
                  .multiply(shift.makeTranslation(dx + leaf * (DOOR_HALF + slide), 0, DOOR_WALL + plug));
                leafMesh.setMatrixAt(leaves++, leafMatrix);
              }
            }
          }
          if (k === 0) {
            const front = signOf(part.model, 'front');
            if (front) placeSign(entry.quads[0], front, part.matrix);
            const side = signOf(part.model, 'side');
            if (side) placeSign(entry.quads[1], side, part.matrix);
          }
        });
      }
      for (const [id, entry] of shown) {
        if (live.has(id)) continue;
        for (const q of entry.quads) {
          board.hide(q);
          free.push(q);
        }
        shown.delete(id);
      }
      leafMesh.count = leaves;
      leafMesh.visible = leaves > 0;
      if (leaves > 0) vehicleMeshChanged(leafMesh);
      for (const [model, pair] of Object.entries(meshes) as [
        keyof typeof meshes,
        { near: VehicleMesh; far: VehicleMesh },
      ][]) {
        const key = model === 'bus_solo' ? 'solo' : model === 'bus_front' ? 'front' : 'rear';
        for (const [lod, mesh] of [
          [0, pair.near],
          [1, pair.far],
        ] as const) {
          const count = used[key][lod];
          mesh.count = count;
          mesh.visible = count > 0;
          if (count > 0) vehicleMeshChanged(mesh);
        }
      }
    },
    setNight(night) {
      material.setNight(night);
    },
    dispose() {
      for (const pair of Object.values(meshes)) for (const mesh of [pair.near, pair.far]) group.remove(mesh);
      group.remove(leafMesh);
      for (const entry of shown.values()) for (const q of entry.quads) board.hide(q);
      for (const d of disposables) d.dispose();
    },
  };
}
