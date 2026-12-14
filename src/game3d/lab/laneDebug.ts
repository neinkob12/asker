// Spuren-Ansicht des Labors (`&spuren=1`): zeichnet die Lage der Fahrzeuge flach auf den Boden. Grün ist die freie
// Fahrbahn, Rot der Parkstreifen (so tief, wie die Regel in world/roadSpace.ts ihn reserviert), Orange die Umrisse der
// geparkten Autos, Weiß die Spurmitte (mit der Fahrtrichtung als Verlauf: dunkel am Anfang, hell am Ende), Cyan die Bögen
// über die Kreuzungen und Blau die Gleise. Hilft beim Melden („da fährt einer zu weit außen“) und beim Prüfen.

import { BufferAttribute, BufferGeometry, DoubleSide, Mesh, MeshBasicMaterial, type Scene } from 'three';
import { offsetLine } from '../life/geom';
import { buildLanes, DRIVE_CLASSES } from '../life/lanes';
import { CHLODWIGPLATZ_LIFE } from '../life/places';
import { BUS_ROAD_NAMES } from '../world/data/transitStops';
import type { Kiez } from '../world/kiez';
import { isBusRoad, PARK_DEPTH, roadSpace } from '../world/roadSpace';

const HEIGHT = 0.07;

type Rgb = readonly [number, number, number];

class Paint {
  readonly position: number[] = [];
  readonly color: number[] = [];

  private vertex(x: number, y: number, rgb: Rgb, alpha: number): void {
    this.position.push(x, HEIGHT, -y);
    this.color.push(rgb[0], rgb[1], rgb[2], alpha);
  }

  /** Band entlang eines Linienzugs zwischen zwei Seitenversätzen (rechts positiv). */
  band(line: readonly number[], from: number, to: number, rgb: Rgb, alpha: number, end?: Rgb): void {
    const a = offsetLine(line, from);
    const b = offsetLine(line, to);
    const n = line.length / 2;
    for (let i = 0; i + 1 < n; i++) {
      const t0 = i / (n - 1);
      const t1 = (i + 1) / (n - 1);
      const c0 = end ? mix(rgb, end, t0) : rgb;
      const c1 = end ? mix(rgb, end, t1) : rgb;
      this.vertex(a[i * 2], a[i * 2 + 1], c0, alpha);
      this.vertex(b[i * 2], b[i * 2 + 1], c0, alpha);
      this.vertex(a[i * 2 + 2], a[i * 2 + 3], c1, alpha);
      this.vertex(b[i * 2], b[i * 2 + 1], c0, alpha);
      this.vertex(b[i * 2 + 2], b[i * 2 + 3], c1, alpha);
      this.vertex(a[i * 2 + 2], a[i * 2 + 3], c1, alpha);
    }
  }

  /** Rechteck (Mitte, Richtung, halbe Länge und Breite) als Rahmen. */
  frame(x: number, y: number, heading: number, hl: number, hw: number, rgb: Rgb, alpha: number): void {
    const c = Math.cos(heading);
    const s = Math.sin(heading);
    const p = (lx: number, ly: number): [number, number] => [x + lx * c - ly * s, y + lx * s + ly * c];
    const corners = [p(-hl, -hw), p(hl, -hw), p(hl, hw), p(-hl, hw), p(-hl, -hw)];
    this.band(corners.flat(), -0.05, 0.05, rgb, alpha);
  }

  mesh(): Mesh {
    const geometry = new BufferGeometry();
    geometry.setAttribute('position', new BufferAttribute(new Float32Array(this.position), 3));
    geometry.setAttribute('color', new BufferAttribute(new Float32Array(this.color), 4));
    const material = new MeshBasicMaterial({
      vertexColors: true,
      transparent: true,
      depthWrite: false,
      side: DoubleSide,
      polygonOffset: true,
      polygonOffsetFactor: -4,
    });
    const mesh = new Mesh(geometry, material);
    mesh.frustumCulled = false;
    mesh.renderOrder = 50;
    return mesh;
  }
}

const mix = (a: Rgb, b: Rgb, t: number): Rgb => [
  a[0] + (b[0] - a[0]) * t,
  a[1] + (b[1] - a[1]) * t,
  a[2] + (b[2] - a[2]) * t,
];

export function addLaneDebug(scene: Scene, kiez: Kiez): void {
  const data = kiez.data;
  const paint = new Paint();
  data.roads.forEach((road) => {
    if (DRIVE_CLASSES.has(road.class) && road.line.length >= 4) {
      const space = roadSpace(road, isBusRoad(road, BUS_ROAD_NAMES));
      paint.band(road.line, space.lo, space.hi, [0.2, 0.9, 0.3], 0.28);
      if (space.parkRight) paint.band(road.line, space.hi, space.hi + PARK_DEPTH, [0.95, 0.2, 0.15], 0.3);
      if (space.parkLeft) paint.band(road.line, space.lo - PARK_DEPTH, space.lo, [0.95, 0.2, 0.15], 0.3);
    } else if (road.class === 'rail') {
      paint.band(road.line, -0.7, 0.7, [0.2, 0.4, 1], 0.5);
    }
  });
  const net = buildLanes(data.roads, { half: data.half, lights: CHLODWIGPLATZ_LIFE.lights });
  for (const lane of net.lanes) {
    const points: number[] = [];
    for (let s = 0; s <= lane.poly.length; s += 0.5) {
      const p = lane.poly.at(s);
      points.push(p.x, p.y);
    }
    if (points.length < 4) continue;
    if (lane.road >= 0) paint.band(points, -0.07, 0.07, [0.15, 0.15, 0.15], 0.9, [1, 1, 1]);
    else paint.band(points, -0.07, 0.07, [0, 0.4, 0.5], 0.9, [0.3, 1, 1]);
  }
  for (const car of kiez.props.parked.near(0, 0, 1e4)) {
    if (car.hx > 1.2) paint.frame(car.x, car.y, car.heading, car.hx, car.hz, [1, 0.6, 0.1], 0.95);
  }
  scene.add(paint.mesh());
}
