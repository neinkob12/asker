// Parkende Autos: die Blender-Modelle aus `vehicles.json` (`tools/build-vehicles.py`: glatte Karosserie, Radkästen mit
// Rädern, Scheiben mit Dichtung, Spiegel, Griffe, Lichter, Kennzeichen), je Modell zwei Stufen. Jede Stufe ist eine
// InstancedMesh (ein Draw Call); wer nah an der Kamera steht, kommt in die detaillierte Liste, wer weiter weg ist, in die
// einfache, jenseits von `HIDE_DISTANCE` fällt das Auto ganz weg. Sortiert wird nicht jedes Bild, sondern wenn die Kamera
// sich 3 m bewegt hat oder eine halbe Sekunde vergangen ist. Lack und Lage würfelt ein Schlüssel aus der Straße.

import { Matrix4, Object3D, type PerspectiveCamera, Quaternion, Vector3 } from 'three';
import { keyedRandom } from '../../core';
import { lineLength, pointAlong } from './geo';
import { boxCollider, type PropContext } from './placement';
import type { KiezRoad } from './types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  HIDE_DISTANCE,
  NEAR_DISTANCE,
  setVehiclePaint,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
  vehicleSize,
} from './vehicles';

const PARKING_CLASSES: ReadonlySet<string> = new Set(['secondary', 'tertiary', 'residential', 'living_street']);

/** Lacke: viel Grau, Schwarz, Weiß und Silber wie in jeder deutschen Straße, dazu ein paar Farben. */
const PAINTS = [
  0xb9bcc0, 0x1d1f23, 0xe6e6e2, 0x24344e, 0x7a1f1f, 0x565a60, 0x2f4a3a, 0x8a8f96, 0xc7b68a, 0x3a3f46, 0x15171a,
  0xd8d8d4, 0x5a2430, 0x2a5a8a,
];

/** Modelle (Namen in `vehicles.json`) und wie häufig sie vorkommen. */
const MODELS = [
  { id: 'klein', weight: 4 },
  { id: 'kombi', weight: 4 },
  { id: 'limousine', weight: 3 },
  { id: 'suv', weight: 2 },
  { id: 'van', weight: 1 },
] as const;

const REFRESH_SECONDS = 0.5;
const REFRESH_METERS = 3;

export interface CarsResult {
  count: number;
  meshes: Object3D[];
}

interface Parked {
  model: number;
  x: number;
  y: number;
  heading: number;
  paint: number;
}

const matrix = new Matrix4();
const quaternion = new Quaternion();
const axis = new Vector3(0, 1, 0);
const position = new Vector3();
const unit = new Vector3(1, 1, 1);

/** Hält die Listen der Autos nach Abstand zur Kamera; hängt als Objekt in der Szene und hört auf das Zeichnen. */
class ParkedField extends Object3D {
  readonly near: VehicleMesh[] = [];
  readonly far: VehicleMesh[] = [];
  private camera: PerspectiveCamera | null = null;
  private readonly last = new Vector3(1e9, 0, 0);
  private lastTime = -1e9;
  private clock = 0;

  constructor(private readonly cars: Parked[]) {
    super();
  }

  watch(mesh: VehicleMesh): void {
    mesh.onBeforeRender = (_renderer, _scene, camera) => {
      this.camera = camera as PerspectiveCamera;
    };
  }

  override updateMatrixWorld(force?: boolean): void {
    super.updateMatrixWorld(force);
    const camera = this.camera;
    if (!camera) return;
    this.clock += 1 / 60;
    const p = camera.position;
    const moved = Math.hypot(p.x - this.last.x, p.z - this.last.z);
    if (moved < REFRESH_METERS && this.clock - this.lastTime < REFRESH_SECONDS) return;
    this.last.copy(p);
    this.lastTime = this.clock;
    this.sort(p);
  }

  sort(camera: Vector3): void {
    const counts = this.near.map(() => 0);
    const farCounts = this.far.map(() => 0);
    const near2 = NEAR_DISTANCE * NEAR_DISTANCE;
    const hide2 = HIDE_DISTANCE * HIDE_DISTANCE;
    for (const car of this.cars) {
      const dx = car.x - camera.x;
      const dz = -car.y - camera.z;
      const d2 = dx * dx + dz * dz;
      if (d2 > hide2) continue;
      quaternion.setFromAxisAngle(axis, car.heading);
      position.set(car.x, 0, -car.y);
      matrix.compose(position, quaternion, unit);
      const list = d2 < near2 ? this.near : this.far;
      const count = d2 < near2 ? counts : farCounts;
      const mesh = list[car.model];
      const index = count[car.model]++;
      mesh.setMatrixAt(index, matrix);
      setVehiclePaint(mesh, index, car.paint);
    }
    this.near.forEach((mesh, i) => {
      mesh.count = counts[i];
      vehicleMeshChanged(mesh);
    });
    this.far.forEach((mesh, i) => {
      mesh.count = farCounts[i];
      vehicleMeshChanged(mesh);
    });
  }
}

/** Stellt Autos an den Fahrbahnrand: rechts in Fahrtrichtung, links dagegen, mit Lücken. */
export function buildCars(ctx: PropContext): CarsResult {
  const { data } = ctx;
  const sizes = MODELS.map((m) => vehicleSize(m.id));
  const total = MODELS.reduce((sum, m) => sum + m.weight, 0);
  const cars: Parked[] = [];
  const spots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    if (!PARKING_CLASSES.has(road.class) || road.width < 5.5) return;
    const length = lineLength(road.line);
    const rng = keyedRandom(`cars:${data.id}:${index}`);
    const sides = road.width >= 7.5 ? [1, -1] : [rng() < 0.5 ? 1 : -1];
    for (const side of sides) {
      let s = 9 + rng() * 6;
      while (s < length - 9) {
        let roll = rng() * total;
        let k = 0;
        while (roll >= MODELS[k].weight && k < MODELS.length - 1) {
          roll -= MODELS[k].weight;
          k++;
        }
        const model = sizes[k];
        if (rng() < 0.28) {
          // Lücke.
          s += 5 + rng() * 9;
          continue;
        }
        const p = pointAlong(road.line, s + model.length / 2);
        const off = road.width / 2 - model.width / 2 - 0.22;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        s += model.length + 0.8 + rng() * 1.3;
        if (Math.abs(x) > data.half - 4 || Math.abs(y) > data.half - 4) continue;
        if (ctx.blocks.find(x, y) >= 0 || ctx.buildings.find(x, y) >= 0) continue;
        // Nicht auf einer Kreuzung parken: keine andere Straße direkt daneben.
        const other = ctx.roadGrid.nearest(x, y, 9, index);
        if (other && other.d < data.roads[other.segment.ref].width / 2 + 1.5) continue;
        if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 4.4)) continue;
        spots.push({ x, y });
        // Rechts parkt man in Fahrtrichtung, links dagegen; nicht ganz gerade.
        const heading = Math.atan2(p.dy, p.dx) + (side === 1 ? Math.PI : 0) + (rng() - 0.5) * 0.04;
        cars.push({ model: k, x, y, heading, paint: PAINTS[Math.floor(rng() * PAINTS.length)] });
        boxCollider(ctx, x, y, heading, model.length / 2, model.width / 2);
        ctx.occupied.take(x, y, model.length / 2);
      }
    }
  });
  const field = new ParkedField(cars);
  const material = createVehicleMaterial({ lights: false });
  const perModel = MODELS.map((_, i) => cars.filter((car) => car.model === i).length);
  MODELS.forEach((m, i) => {
    const capacity = Math.max(1, perModel[i]);
    for (const [lod, list] of [
      ['near', field.near],
      ['far', field.far],
    ] as const) {
      const mesh = createVehicleMesh(vehicleGeometry(m.id, lod), material, capacity);
      mesh.frustumCulled = false;
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      field.watch(mesh);
      list.push(mesh);
      field.add(mesh);
    }
  });
  // props.ts kennt die Autos nur als Zahl; die Szene bekommt das Feld mit dem Lack-Sammler, der danach gebaut wird.
  // (Wer `meshes` selbst in die Szene hängt, nimmt dem Sammler das Feld wieder ab: ein Objekt hat nur einen Elternteil.)
  const bin = ctx.bins.paint;
  const build = bin.build.bind(bin);
  bin.build = (name, shadows) => {
    const group = build(name, shadows);
    group.add(field);
    return group;
  };
  return { count: spots.length, meshes: [field] };
}
