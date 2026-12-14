// Parkende Autos: die Blender-Modelle aus `vehicles.json` (`tools/build-vehicles.py`: glatte Karosserie, Radkästen mit
// Rädern, Scheiben mit Dichtung, Spiegel, Griffe, Lichter, Kennzeichen), je Modell zwei Stufen. Jede Stufe ist eine
// InstancedMesh (ein Draw Call); wer nah an der Kamera steht, kommt in die detaillierte Liste, wer weiter weg ist, in die
// einfache, jenseits von `HIDE_DISTANCE` fällt das Auto ganz weg. Sortiert wird nicht jedes Bild, sondern wenn die Kamera
// sich 3 m bewegt hat oder eine halbe Sekunde vergangen ist. Lack und Lage würfelt ein Schlüssel aus der Straße.

import { Matrix4, Object3D, type PerspectiveCamera, Quaternion, Vector3 } from 'three';
import { keyedRandom } from '../../core';
import { BUS_ROAD_NAMES, BUS_STOP_CLEAR, BUS_STOP_POINTS } from './data/transitStops';
import { lineLength, pointAlong, type Segment, type SegmentGrid } from './geo';
import { boxCollider, type PropContext } from './placement';
import { isBusRoad, PARK_CURB_GAP, parkingOf } from './roadSpace';
import { isTwoWheelerModel, TWO_WHEELER_SIZE } from './twoWheelers';
import type { KiezRoad } from './types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  HIDE_DISTANCE,
  NEAR_DISTANCE,
  restOffset,
  setVehiclePaint,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
  vehicleSize,
} from './vehicles';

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

/** Weitere Modelle, die nur durch den Spieler dazukommen (ein Taxi, das er aus dem Verkehr geklaut und abgestellt hat). */
const EXTRA_MODELS = ['taxi', 'bike', 'escooter'] as const;
/** Platz für abgestellte Autos des Spielers je Modell (zusätzlich zu den geparkten). */
const SPARE = 8;
/** Fahrräder und Roller stehen überall an den Straßen (`twoWheelers.ts`): Platz für alle und die, die der Spieler abstellt. */
const TWO_WHEELER_CAPACITY: Readonly<Record<string, number>> = { bike: 260, escooter: 120 };
const sizeOf = (id: string) => TWO_WHEELER_SIZE[id] ?? vehicleSize(id);

const REFRESH_SECONDS = 0.5;
/** Parkende Autos stehen 12 mm über der Fahrbahn: so liegen die Reifen über Rinne und Markierungen (siehe world/layers.ts), nicht darin. */
const REST_LIFT = 0.012;
const REFRESH_METERS = 3;

export interface CarsResult {
  count: number;
  meshes: Object3D[];
  parked: ParkedCars;
}

/** Ein geparktes Auto (Lage, Lack in sRGB-Hex, Maße des Modells). */
export interface ParkedCar {
  id: number;
  /** Name des Modells in `vehicles.json`. */
  model: string;
  x: number;
  y: number;
  heading: number;
  paint: number;
  /** Halbe Länge und halbe Breite. */
  hx: number;
  hz: number;
}

/**
 * Zugriff auf die geparkten Autos für den Spieler: eines nehmen (es verschwindet aus den Instanzen und aus der Kollision),
 * eines abstellen (es kommt in die Instanzen und die Kollision zurück).
 */
export interface ParkedCars {
  /** Lebende Autos im Umkreis. */
  near(x: number, y: number, radius: number): ParkedCar[];
  take(id: number): ParkedCar | null;
  put(car: { model: string; x: number; y: number; heading: number; paint: number }): ParkedCar;
  /** Hängt die Kollision ein: `segments[i]` gehört zu `colliders[i]` der Props (vier je Auto). */
  bind(grid: SegmentGrid, segments: readonly Segment[]): void;
  /**
   * Die Höhe des Bodens (Höhenfeld): Abgestellte Fahrzeuge (Räder, Roller und alles, was der Spieler abstellt) stehen darauf,
   * auf dem Gehweg und auf dem Bahnsteig also nicht im Boden. Die Autos am Fahrbahnrand bleiben auf der Fahrbahn.
   */
  setGround(ground: (x: number, y: number) => number): void;
}

interface Parked {
  id: number;
  model: number;
  x: number;
  y: number;
  heading: number;
  paint: number;
  alive: boolean;
  /** Steht auf dem Boden unter sich (abgestellt) statt auf der Fahrbahn (am Rand geparkt). */
  onGround: boolean;
  /** Erste der vier Strecken in den Hindernissen der Props (−1: erst nach `bind` angelegt). */
  collider: number;
  segments: Segment[];
}

/** Ecken des Rechtecks als vier Strecken (wie `boxCollider`). */
function boxSegments(x: number, y: number, heading: number, hx: number, hz: number): Segment[] {
  const cos = Math.cos(heading);
  const sin = Math.sin(heading);
  const corner = (lx: number, lz: number): [number, number] => [x + lx * cos + lz * sin, y + lx * sin - lz * cos];
  const c = [corner(-hx, -hz), corner(hx, -hz), corner(hx, hz), corner(-hx, hz)];
  return c.map((p, i) => ({ ax: p[0], ay: p[1], bx: c[(i + 1) % 4][0], by: c[(i + 1) % 4][1], ref: -1 }));
}

/** Steht eines der vier Räder (an den Ecken, leicht eingerückt) auf einem Gehweg-Block? */
function wheelOnCurb(ctx: PropContext, x: number, y: number, heading: number, length: number, width: number): boolean {
  const cos = Math.cos(heading);
  const sin = Math.sin(heading);
  for (const lx of [-0.36, 0.36]) {
    for (const lz of [-0.5, 0.5]) {
      const a = lx * length;
      const b = lz * width;
      if (ctx.blocks.find(x + a * cos - b * sin, y + a * sin + b * cos) >= 0) return true;
    }
  }
  return false;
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
  /** Anhebung je Modell, damit die Reifen auf dem Boden stehen (aus der Geometrie gemessen). */
  rest: number[] = [];
  /** Länge und Breite je Modell (für die Räder, auf denen ein abgestelltes Fahrzeug steht). */
  sizes: { length: number; width: number }[] = [];
  /** Bodenhöhe für abgestellte Fahrzeuge (null: überall 0). */
  ground: ((x: number, y: number) => number) | null = null;

  constructor(private readonly cars: Parked[]) {
    super();
  }

  /** Höhe des Bodens unter den Rädern eines abgestellten Fahrzeugs (die höchste der vier Aufstandsstellen). */
  private liftOf(car: Parked): number {
    if (!car.onGround || !this.ground) return 0;
    const size = this.sizes[car.model];
    if (!size) return this.ground(car.x, car.y);
    const cos = Math.cos(car.heading);
    const sin = Math.sin(car.heading);
    let h = this.ground(car.x, car.y);
    for (const lx of [-0.36, 0.36]) {
      for (const lz of [-0.5, 0.5]) {
        const a = lx * size.length;
        const b = lz * size.width;
        h = Math.max(h, this.ground(car.x + a * cos - b * sin, car.y + a * sin + b * cos));
      }
    }
    return h;
  }

  /** Beim nächsten Bild sofort neu sortieren (ein Auto kam oder ging). */
  refresh(): void {
    this.lastTime = -1e9;
    this.last.set(1e9, 0, 0);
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
      if (!car.alive) continue;
      const dx = car.x - camera.x;
      const dz = -car.y - camera.z;
      const d2 = dx * dx + dz * dz;
      if (d2 > hide2) continue;
      quaternion.setFromAxisAngle(axis, car.heading);
      position.set(car.x, (this.rest[car.model] ?? 0) + REST_LIFT + this.liftOf(car), -car.y);
      matrix.compose(position, quaternion, unit);
      const list = d2 < near2 ? this.near : this.far;
      const count = d2 < near2 ? counts : farCounts;
      const mesh = list[car.model];
      const index = count[car.model]++;
      if (index >= mesh.instanceMatrix.count) {
        count[car.model]--;
        continue;
      }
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
  const ids: string[] = [...MODELS.map((m) => m.id), ...EXTRA_MODELS];
  const sizes = ids.map((id) => sizeOf(id));
  const total = MODELS.reduce((sum, m) => sum + m.weight, 0);
  const cars: Parked[] = [];
  const spots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    // Wo geparkt wird, bestimmt `roadSpace.ts` (damit die Spuren des Verkehrs nie in einem Parkstreifen liegen).
    const park = parkingOf(road, isBusRoad(road, BUS_ROAD_NAMES));
    if (!park.right && !park.left) return;
    const length = lineLength(road.line);
    const rng = keyedRandom(`cars:${data.id}:${index}`);
    // +1: rechts der Linie (Autos in Linienrichtung), −1: links (gegen die Linie, in Einbahnstraßen auch längs).
    const sides = [park.right ? 1 : 0, park.left ? -1 : 0].filter((side) => side !== 0);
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
        const off = road.width / 2 - model.width / 2 - PARK_CURB_GAP;
        // Rechts der Linie: Normale (dy, −dx).
        let x = p.x + p.dy * off * side;
        let y = p.y - p.dx * off * side;
        // Die Räder stehen auf der Fahrbahn, nicht im Bordstein: Steht ein Rad auf dem Gehweg, rückt das Auto zur Mitte.
        const heading0 = Math.atan2(p.dy, p.dx);
        for (let tries = 0; tries < 4 && wheelOnCurb(ctx, x, y, heading0, model.length, model.width); tries++) {
          x -= p.dy * 0.08 * side;
          y += p.dx * 0.08 * side;
        }
        s += model.length + 0.8 + rng() * 1.3;
        if (Math.abs(x) > data.half - 4 || Math.abs(y) > data.half - 4) continue;
        if (ctx.blocks.find(x, y) >= 0 || ctx.buildings.find(x, y) >= 0) continue;
        if (ctx.doorZones.blocked(x, y, model.length / 2)) continue;
        // Haltebucht: An Bushaltestellen bleibt der Straßenrand frei.
        if (
          Object.values(BUS_STOP_POINTS).some(
            ([sx, sy]) => Math.hypot(sx - x, sy - y) < BUS_STOP_CLEAR + model.length / 2,
          )
        )
          continue;
        // Nicht auf einer Kreuzung parken: keine andere Straße direkt daneben.
        const other = ctx.roadGrid.nearest(x, y, 9, index);
        // (Der Wagen ragt mit seiner halben Länge zur Seite, wenn er nah an der Einmündung steht; die Bögen der Kreuzung brauchen Platz.)
        if (other && other.d < data.roads[other.segment.ref].width / 2 + model.length / 2 + 0.8) continue;
        if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 4.4)) continue;
        spots.push({ x, y });
        // Rechts parkt man in Fahrtrichtung, links dagegen; nicht ganz gerade.
        const against = side === -1 && road.oneway !== true;
        const heading = Math.atan2(p.dy, p.dx) + (against ? Math.PI : 0) + (rng() - 0.5) * 0.04;
        cars.push({
          id: cars.length,
          model: k,
          x,
          y,
          heading,
          paint: PAINTS[Math.floor(rng() * PAINTS.length)],
          alive: true,
          onGround: false,
          collider: ctx.colliders.length,
          segments: [],
        });
        boxCollider(ctx, x, y, heading, model.length / 2, model.width / 2, 'car');
        ctx.occupied.take(x, y, model.length / 2);
      }
    }
  });
  const field = new ParkedField(cars);
  field.rest = ids.map((id) => restOffset(id));
  field.sizes = sizes;
  const material = createVehicleMaterial({ lights: false });
  const perModel = ids.map((_, i) => cars.filter((car) => car.model === i).length);
  ids.forEach((id, i) => {
    const capacity = TWO_WHEELER_CAPACITY[id] ?? Math.max(1, perModel[i]) + SPARE;
    for (const [lod, list] of [
      ['near', field.near],
      ['far', field.far],
    ] as const) {
      const mesh = createVehicleMesh(vehicleGeometry(id, lod), material, capacity);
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

  // Zugriff für den Spieler (Auto nehmen und abstellen).
  let grid: SegmentGrid | null = null;
  const toCar = (car: Parked): ParkedCar => ({
    id: car.id,
    model: ids[car.model],
    x: car.x,
    y: car.y,
    heading: car.heading,
    paint: car.paint,
    hx: sizes[car.model].length / 2,
    hz: sizes[car.model].width / 2,
  });
  const parked: ParkedCars = {
    near(x, y, radius) {
      const out: ParkedCar[] = [];
      for (const car of cars) {
        if (car.alive && Math.hypot(car.x - x, car.y - y) <= radius) out.push(toCar(car));
      }
      return out;
    },
    take(id) {
      const car = cars[id];
      if (!car?.alive) return null;
      car.alive = false;
      for (const segment of car.segments) grid?.remove(segment);
      car.segments = [];
      field.refresh();
      return toCar(car);
    },
    put(input) {
      const model = Math.max(0, ids.indexOf(input.model));
      const car: Parked = {
        id: cars.length,
        model,
        x: input.x,
        y: input.y,
        heading: input.heading,
        paint: input.paint,
        alive: true,
        onGround: true,
        collider: -1,
        // Räder und Roller stehen ohne Kollision (man läuft und fährt daran vorbei, sie sind keine Wand).
        segments: isTwoWheelerModel(input.model)
          ? []
          : boxSegments(input.x, input.y, input.heading, sizes[model].length / 2, sizes[model].width / 2),
      };
      cars.push(car);
      for (const segment of car.segments) grid?.add(segment);
      field.refresh();
      return toCar(car);
    },
    setGround(ground) {
      field.ground = ground;
      field.refresh();
    },
    bind(target, segments) {
      grid = target;
      for (const car of cars) {
        if (car.collider >= 0 && car.segments.length === 0)
          car.segments = segments.slice(car.collider, car.collider + 4);
      }
    },
  };
  return { count: spots.length, meshes: [field], parked };
}
