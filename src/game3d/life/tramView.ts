// Die Stadtbahn auf dem Ring: zwei Züge (je Richtung einer) aus zwei Wagenteilen in Rot-Weiß, nach Fahrplan
// (tramPlan.ts) mit Halt an der Haltestelle. Dazu Fahrdraht und Masten über den Gleisen, zwei Bahnsteige mit Wartehäuschen
// und Haltestellenschild. Steht der Spieler im Gleis, bleibt der Zug stehen, bis er weg ist.

import {
  BoxGeometry,
  BufferAttribute,
  BufferGeometry,
  CylinderGeometry,
  type BufferGeometry as Geometry,
  type Group,
  LineBasicMaterial,
  LineSegments,
  Matrix4,
  Mesh,
  MeshBasicMaterial,
  MeshStandardMaterial,
  type Object3D,
  Quaternion,
  Vector3,
} from 'three';
import type { DynamicColliders } from '../engine/colliders';
import type { SegmentGrid } from '../world/geo';
import type { KiezData } from '../world/types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  NEAR_DISTANCE,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
} from '../world/vehicles';
import { Polyline } from './geom';
import { merge, part, TRAM_GAP, TRAM_SECTION, tube } from './models';
import { type TramPlan, tramAt, tramPlan } from './tramPlan';

export interface TramStopSpot {
  x: number;
  y: number;
  /** Blickrichtung zum Gleis (Daten). */
  dx: number;
  dy: number;
  line: number;
}

export interface TramView {
  /** Plätze zum Warten auf den Bahnsteigen. */
  readonly spots: TramStopSpot[];
  update(dt: number, time: number, player: { x: number; y: number }, camera: Object3D): void;
  /** Steht der Zug der Linie gerade an der Haltestelle? */
  dwelling(line: number): boolean;
  /** Seit wann (Sekunden) ist der letzte Zug der Linie abgefahren? */
  sinceDeparture(line: number): number;
  /** Wo die Züge gerade sind (für das Ausweichen anderer). */
  readonly active: number;
  setNight(night: number): void;
  dispose(): void;
}

const UP = new Vector3(0, 1, 0);
const UNIT = new Vector3(1, 1, 1);
const matrix = new Matrix4();
const position = new Vector3();
const TRAIN = TRAM_SECTION * 2 + TRAM_GAP;
const PLATFORM_FROM = 1.45;
const PLATFORM_TO = 3.25;

interface Train {
  line: Polyline;
  plan: TramPlan;
  /** Verzögerung durch den Spieler im Gleis (Sekunden). */
  delay: number;
  sections: { near: VehicleMesh; far: VehicleMesh }[];
  lastDeparture: number;
  wasDwelling: boolean;
}

export function createTramView(
  group: Group,
  data: KiezData,
  options: {
    stop: { x: number; y: number };
    groundAt(x: number, y: number): number;
    collision: SegmentGrid;
    /** Hier trägt jeder sichtbare Wagen sein Rechteck ein (der Spieler läuft nicht durch die Bahn). */
    colliders?: DynamicColliders;
  },
): TramView {
  const rails = data.roads.filter((road) => road.class === 'rail').map((road) => new Polyline(road.line));
  const lines = rails.filter((poly) => poly.length > 200).slice(0, 2);
  const disposables: { dispose(): void }[] = [];
  const material = createVehicleMaterial({ lights: true });
  disposables.push(material);
  // Je Wagenteil (Kopf vorn, Kopf hinten) zwei Stufen; die ferne wird ab NEAR_DISTANCE gezeigt.
  const geometries = (['tram_head', 'tram_tail'] as const).map((name) => ({
    near: vehicleGeometry(name, 'near'),
    far: vehicleGeometry(name, 'far'),
  }));
  for (const g of geometries) disposables.push(g.near, g.far);

  const trains: Train[] = lines.map((line, i) => {
    const stopAt = Math.min(line.length - 5, line.project(options.stop.x, options.stop.y).s + TRAIN / 2);
    const plan = tramPlan(line.length, stopAt, { period: 160, offset: i * 78, dwell: 22, train: TRAIN });
    const sections = geometries.map((model) => {
      const make = (geometry: BufferGeometry) => {
        const mesh = createVehicleMesh(geometry, material, 1);
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.frustumCulled = false;
        mesh.visible = false;
        mesh.count = 1;
        group.add(mesh);
        return mesh;
      };
      return { near: make(model.near), far: make(model.far) };
    });
    return { line, plan, delay: 0, sections, lastDeparture: -1e3, wasDwelling: false };
  });

  // ------------------------------------------------------------------ Fahrdraht, Masten, Bahnsteige, Häuschen
  const wire: number[] = [];
  const statics: Geometry[] = [];
  const glassParts: Geometry[] = [];
  const glowParts: Geometry[] = [];
  const spots: TramStopSpot[] = [];
  const at = { x: 0, y: 0, dx: 1, dy: 0 };
  const onBlock = (x: number, y: number) => options.groundAt(x, y) > 0.05;
  trains.forEach((train, li) => {
    const { line } = train;
    for (let s = 0; s < line.length; s += 6) {
      const a = line.at(s, { ...at });
      const b = line.at(Math.min(line.length, s + 6), { ...at });
      wire.push(a.x, options.groundAt(a.x, a.y) + 5.75, -a.y, b.x, options.groundAt(b.x, b.y) + 5.75, -b.y);
    }
    // Masten rechts neben dem Gleis, mit Ausleger über den Draht.
    for (let s = 12; s < line.length - 6; s += 34) {
      const p = line.at(s, { ...at });
      const mx = p.x + p.dy * 2.2;
      const my = p.y - p.dx * 2.2;
      if (!onBlock(mx, my)) continue;
      const g = options.groundAt(mx, my);
      statics.push(tube([mx, g, -my], [mx, g + 6.3, -my], 0.09, 0x4a4f55, 8));
      statics.push(tube([mx, g + 5.95, -my], [p.x - p.dy * 0.3, g + 5.95, -(p.y - p.dx * 0.3)], 0.035, 0x4a4f55, 5));
      options.collision.add({ ax: mx - 0.15, ay: my, bx: mx + 0.15, by: my, ref: -1 });
      options.collision.add({ ax: mx, ay: my - 0.15, bx: mx, by: my + 0.15, ref: -1 });
    }
    // Bahnsteig: rechts vom Gleis, so lang wie der Zug am Halt.
    const head = train.plan.stopAt;
    const from = Math.max(0, head - TRAIN - 1.5);
    const to = Math.min(line.length, head + 1);
    for (let s = from; s < to; s += 2) {
      const p = line.at(s + 1, { ...at });
      const mid = (PLATFORM_FROM + PLATFORM_TO) / 2;
      const cx = p.x + p.dy * mid;
      const cy = p.y - p.dx * mid;
      const g = options.groundAt(p.x, p.y);
      const yaw = Math.atan2(p.dy, p.dx);
      statics.push(
        part(new BoxGeometry(2.05, 0.24, PLATFORM_TO - PLATFORM_FROM), 0x8f8d88, {
          x: cx,
          y: g + 0.1,
          z: -cy,
          ry: yaw,
        }),
      );
      // Weiße Kante am Gleis.
      const ex = p.x + p.dy * (PLATFORM_FROM + 0.12);
      const ey = p.y - p.dx * (PLATFORM_FROM + 0.12);
      statics.push(part(new BoxGeometry(2.05, 0.02, 0.18), 0xe9e4cf, { x: ex, y: g + 0.23, z: -ey, ry: yaw }));
    }
    // Wartehäuschen in der Mitte des Bahnsteigs, Schild am Kopfende.
    const middle = line.at((from + to) / 2, { ...at });
    const yaw = Math.atan2(middle.dy, middle.dx);
    const g = options.groundAt(middle.x, middle.y) + 0.22;
    const wallOff = PLATFORM_TO - 0.25;
    const wx = middle.x + middle.dy * wallOff;
    const wy = middle.y - middle.dx * wallOff;
    const sx = middle.x + middle.dy * (PLATFORM_FROM + 1.0);
    const sy = middle.y - middle.dx * (PLATFORM_FROM + 1.0);
    const centerX = (wx + sx) / 2;
    const centerY = (wy + sy) / 2;
    statics.push(part(new BoxGeometry(4.2, 0.08, 1.9), 0x55595f, { x: centerX, y: g + 2.45, z: -centerY, ry: yaw }));
    for (const k of [-1.9, 1.9]) {
      statics.push(
        tube(
          [wx + middle.dx * k, g, -(wy + middle.dy * k)],
          [wx + middle.dx * k, g + 2.45, -(wy + middle.dy * k)],
          0.045,
          0x3a3e44,
          6,
        ),
      );
    }
    statics.push(
      part(new BoxGeometry(2.4, 0.06, 0.38), 0x6a5038, {
        x: wx - middle.dy * 0.35,
        y: g + 0.45,
        z: -(wy - middle.dx * 0.35),
        ry: yaw,
      }),
    );
    glassParts.push(part(new BoxGeometry(3.9, 2.1, 0.04), 0xffffff, { x: wx, y: g + 1.2, z: -wy, ry: yaw }));
    options.collision.add({
      ax: wx - middle.dx * 2,
      ay: wy - middle.dy * 2,
      bx: wx + middle.dx * 2,
      by: wy + middle.dy * 2,
      ref: -1,
    });
    // Anzeige unter dem Dach (leuchtendes Band ohne Text).
    glowParts.push(part(new BoxGeometry(0.9, 0.16, 0.03), 0xffa53a, { x: centerX, y: g + 2.2, z: -centerY, ry: yaw }));
    statics.push(
      part(new BoxGeometry(1.0, 0.24, 0.08), 0x1d1f23, { x: centerX, y: g + 2.2, z: -centerY, ry: yaw, sz: 1 }),
    );
    // Haltestellenschild: gelbe Scheibe mit grünem H am Mast (wie überall in Deutschland, kein Zeichen eines Unternehmens).
    const signS = Math.min(line.length, to - 1.5);
    const sp = line.at(signS, { ...at });
    const px = sp.x + sp.dy * (PLATFORM_TO - 0.4);
    const py = sp.y - sp.dx * (PLATFORM_TO - 0.4);
    const pg = options.groundAt(sp.x, sp.y) + 0.22;
    statics.push(tube([px, pg, -py], [px, pg + 2.9, -py], 0.04, 0x8d9196, 6));
    const disc = part(new CylinderGeometry(0.28, 0.28, 0.03, 20), 0xf2c94a, { rx: Math.PI / 2, ry: yaw + Math.PI / 2 });
    disc.translate(px, pg + 2.65, -py);
    statics.push(disc);
    for (const [w, h, ox, oy] of [
      [0.05, 0.3, -0.08, 0],
      [0.05, 0.3, 0.08, 0],
      [0.16, 0.05, 0, 0],
    ] as const) {
      for (const sideSign of [1, -1]) {
        const bar = part(new BoxGeometry(w, h, 0.02), 0x1e7a3a, { ry: yaw + Math.PI / 2 });
        // Auf beiden Seiten der Scheibe.
        bar.translate(
          px + Math.cos(yaw + Math.PI / 2) * ox + middle.dx * 0.02 * sideSign,
          pg + 2.65 + oy,
          -(py + Math.sin(yaw + Math.PI / 2) * ox) - middle.dy * 0.02 * sideSign,
        );
        statics.push(bar);
      }
    }
    // Warteplätze vor dem Häuschen, Blick zum Gleis.
    for (const k of [-1.4, -0.3, 0.9, 2.6, -2.9]) {
      const q = line.at((from + to) / 2 + k, { ...at });
      spots.push({
        x: q.x + q.dy * (PLATFORM_FROM + 0.85),
        y: q.y - q.dx * (PLATFORM_FROM + 0.85),
        dx: -q.dy,
        dy: q.dx,
        line: li,
      });
    }
  });
  const wireGeometry = new BufferGeometry();
  wireGeometry.setAttribute('position', new BufferAttribute(new Float32Array(wire), 3));
  const wireMaterial = new LineBasicMaterial({ color: 0x1b1d20 });
  const wires = new LineSegments(wireGeometry, wireMaterial);
  group.add(wires);
  disposables.push(wireGeometry, wireMaterial);
  const staticMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.7, metalness: 0.15 });
  const glassMaterial = new MeshStandardMaterial({
    vertexColors: true,
    color: 0x9fb4c4,
    roughness: 0.1,
    metalness: 0.2,
    transparent: true,
    opacity: 0.28,
    depthWrite: false,
  });
  const glowMaterial = new MeshBasicMaterial({ vertexColors: true, toneMapped: false });
  for (const [parts, material, shadow] of [
    [statics, staticMaterial, true],
    [glassParts, glassMaterial, false],
    [glowParts, glowMaterial, false],
  ] as const) {
    if (parts.length === 0) continue;
    const geometry = merge(parts as Geometry[]);
    const mesh = new Mesh(geometry, material);
    mesh.castShadow = shadow;
    mesh.receiveShadow = shadow;
    group.add(mesh);
    disposables.push(geometry);
  }
  disposables.push(staticMaterial, glassMaterial, glowMaterial);

  const p0 = { x: 0, y: 0, dx: 1, dy: 0 };
  const p1 = { x: 0, y: 0, dx: 1, dy: 0 };
  let activeCount = 0;
  return {
    spots,
    get active() {
      return activeCount;
    },
    dwelling(line) {
      return trains[line]?.wasDwelling ?? false;
    },
    sinceDeparture(line) {
      const train = trains[line];
      return train ? train.lastDeparture : 1e3;
    },
    setNight(night) {
      material.setNight(night);
      glowMaterial.color.setScalar(0.6 + night * 1.4);
    },
    update(dt, time, player, camera) {
      activeCount = 0;
      for (const train of trains) {
        let state = tramAt(train.plan, time - train.delay);
        // Steht der Spieler vor dem Zug im Gleis, hält der Zug an.
        if (state.active) {
          const headPoint = train.line.at(state.s, p0);
          const rx = player.x - headPoint.x;
          const ry = player.y - headPoint.y;
          const ahead = rx * headPoint.dx + ry * headPoint.dy;
          const lateral = Math.abs(rx * headPoint.dy - ry * headPoint.dx);
          if (ahead > 0 && ahead < 22 && lateral < 1.9 && state.speed > 0) {
            train.delay += dt;
            state = tramAt(train.plan, time - train.delay);
          }
        }
        train.lastDeparture += dt;
        if (train.wasDwelling && !state.dwelling) train.lastDeparture = 0;
        train.wasDwelling = state.dwelling;
        if (!state.active) {
          for (const section of train.sections) {
            section.near.visible = false;
            section.far.visible = false;
          }
          continue;
        }
        activeCount++;
        train.sections.forEach((section, i) => {
          // Teil 0 vorn (Kopf voraus), Teil 1 dahinter (Kopf nach hinten).
          const frontS = state.s - i * (TRAM_SECTION + TRAM_GAP);
          const backS = frontS - TRAM_SECTION;
          const a = train.line.at(frontS, p0);
          const b = train.line.at(backS, p1);
          const cx = (a.x + b.x) / 2;
          const cy = (a.y + b.y) / 2;
          let yaw = Math.atan2(a.y - b.y, a.x - b.x);
          if (i === 1) yaw += Math.PI;
          const g = options.groundAt(cx, cy);
          // Nur Teile ganz auf der Strecke (am Ende gestaucht sähe man sie sonst als Stummel).
          const visible = backS >= 0 && frontS <= train.line.length;
          if (visible && options.colliders)
            options.colliders.addBox(cx, cy, yaw, TRAM_SECTION / 2, 1.3, {
              id: -1000 - i,
              vx: a.dx * state.speed,
              vy: a.dy * state.speed,
            });
          const close = Math.hypot(cx - camera.position.x, -cy - camera.position.z) < NEAR_DISTANCE + TRAM_SECTION / 2;
          const rotation = new Quaternion().setFromAxisAngle(UP, yaw);
          matrix.compose(position.set(cx, g, -cy), rotation, UNIT);
          for (const [mesh, show] of [
            [section.near, close],
            [section.far, !close],
          ] as const) {
            mesh.setMatrixAt(0, matrix);
            mesh.instanceMatrix.needsUpdate = true;
            vehicleMeshChanged(mesh);
            mesh.visible = visible && show;
          }
        });
      }
    },
    dispose() {
      for (const train of trains) {
        for (const section of train.sections) {
          group.remove(section.near, section.far);
        }
      }
      for (const d of disposables) d.dispose();
    },
  };
}
