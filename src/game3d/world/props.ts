// Was auf der Straße steht: Laternen, Bäume, parkende Autos, dazu der Lichtschein von Laternen und Läden auf dem
// Boden. Alles fest aus den Daten und einem Schlüssel gewürfelt (gleicher Kiez = gleiche Straße), zu wenigen
// Geometrien verschmolzen.

import {
  AdditiveBlending,
  BoxGeometry,
  CanvasTexture,
  Color,
  CylinderGeometry,
  Group,
  IcosahedronGeometry,
  InstancedMesh,
  LinearFilter,
  Matrix4,
  Mesh,
  MeshStandardMaterial,
  Quaternion,
  ShaderMaterial,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import { repeatTexture } from '../textures/atlas';
import { PixelCanvas } from '../textures/pixels';
import type { ShopFront } from './buildings';
import { type AreaIndex, lineLength, pointAlong, SegmentGrid } from './geo';
import { CURB } from './ground';
import type { KiezMaterials } from './materials';
import { MeshBuilder } from './mesh';
import { PartBin } from './parts';
import type { KiezArea, KiezBuilding, KiezData, KiezRoad } from './types';

/** Eine Lichtquelle des Kiezes. Nur die nächsten bekommen ein echtes Licht (siehe atmosphere.ts). */
export interface LightSource {
  x: number;
  y: number;
  z: number;
  color: number;
  intensity: number;
  distance: number;
}

export interface PropsResult {
  group: Group;
  lights: LightSource[];
  /** Hindernisse für die Kollision in Daten-Koordinaten [ax, ay, bx, by]. */
  colliders: number[][];
  /** Stellen der Laternen in Daten-Koordinaten [x, y, …] (für Figuren und Kamera). */
  lamps: number[];
  counts: { lamps: number; trees: number; cars: number };
  /** Lichtschein am Boden: 0 am Tag, 1 in der Nacht. fog = Dichte des Dunstes. */
  setNight(strength: number, fogDensity: number): void;
  dispose(): void;
}

const LAMP_CLASSES: ReadonlySet<string> = new Set([
  'primary',
  'secondary',
  'tertiary',
  'residential',
  'living_street',
  'pedestrian',
]);
const PARKING_CLASSES: ReadonlySet<string> = new Set(['secondary', 'tertiary', 'residential', 'living_street']);
const LAMP_HEIGHT = 5.6;
const LAMP_COLOR = 0xffb45e;
const CAR_COLORS = [0xb9bcc0, 0x1d1f23, 0xe6e6e2, 0x24344e, 0x7a1f1f, 0x565a60, 0x2f4a3a, 0x8a8f96, 0xc7b68a, 0x3a3f46];

interface CarModel {
  length: number;
  width: number;
  body: number;
  cabin: number;
  cabinFrom: number;
  cabinTo: number;
}

const CAR_MODELS: readonly CarModel[] = [
  // Kleinwagen, Kombi, Limousine, Transporter.
  { length: 3.7, width: 1.65, body: 0.62, cabin: 0.58, cabinFrom: -0.36, cabinTo: 0.2 },
  { length: 4.5, width: 1.78, body: 0.64, cabin: 0.56, cabinFrom: -0.44, cabinTo: 0.16 },
  { length: 4.6, width: 1.8, body: 0.6, cabin: 0.52, cabinFrom: -0.26, cabinTo: 0.14 },
  { length: 5.1, width: 1.95, body: 0.9, cabin: 0.95, cabinFrom: -0.47, cabinTo: 0.28 },
];

/** Lichtkegel am Boden: weicher Fleck, nach außen dunkler. Nur für die Ferne, nah leuchten echte Lichter. */
function poolTexture(): CanvasTexture {
  const size = 64;
  const canvas = new PixelCanvas(size, size);
  canvas.fill(0x000000);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const r = Math.hypot(x + 0.5 - size / 2, y + 0.5 - size / 2) / (size / 2);
      if (r >= 1) continue;
      const v = Math.min(255, Math.round((1 - r) ** 1.8 * 255));
      canvas.set(x, y, (v << 16) | (v << 8) | v);
    }
  }
  const texture = new CanvasTexture(canvas.toCanvas());
  texture.magFilter = LinearFilter;
  texture.minFilter = LinearFilter;
  texture.generateMipmaps = false;
  return texture;
}

function paintLeaves(canvas: PixelCanvas): void {
  const rng = keyedRandom('prop:leaves');
  canvas.fill(0x97a493);
  canvas.grain(rng, 0, 0, canvas.w, canvas.h, 0.08);
  canvas.speckle(rng, 0, 0, canvas.w, canvas.h, 0xaebba8, 0.1);
  canvas.speckle(rng, 0, 0, canvas.w, canvas.h, 0x7c8a7a, 0.12);
}

/** Zieht die oberen Ecken eines Quaders zusammen: aus dem Kasten wird eine Kabine mit schrägen Scheiben. */
function taper(geometry: BoxGeometry, front: number, back: number, side: number): BoxGeometry {
  const position = geometry.getAttribute('position');
  for (let i = 0; i < position.count; i++) {
    if (position.getY(i) <= 0) continue;
    const x = position.getX(i);
    position.setX(i, x > 0 ? x - front : x + back);
    position.setZ(i, position.getZ(i) * side);
  }
  geometry.computeVertexNormals();
  return geometry;
}

export function buildProps(
  data: KiezData,
  materials: KiezMaterials,
  buildings: AreaIndex<KiezBuilding>,
  blocks: AreaIndex<KiezArea>,
  walls: SegmentGrid,
  shops: readonly ShopFront[],
): PropsResult {
  const group = new Group();
  group.name = 'props';
  const lights: LightSource[] = [];
  const colliders: number[][] = [];
  const bin = new PartBin();
  const glowBin = new PartBin();
  const pools = new MeshBuilder(true);
  const groundAt = (x: number, y: number) => (blocks.find(x, y) >= 0 ? CURB : 0);

  const roadGrid = new SegmentGrid(24);
  data.roads.forEach((road, i) => {
    if (road.class !== 'footway' && road.class !== 'steps' && road.class !== 'cycleway') roadGrid.addLine(road.line, i);
  });

  /** Lichtfleck am Boden: Mitte, halbe Größe längs und quer, Richtung, Farbe. */
  const pool = (x: number, y: number, h: number, half: number, deep: number, dx: number, dy: number, color: number) => {
    const corner = (u: number, v: number): [number, number] => [
      x + dx * u * half - dy * v * deep,
      y + dy * u * half + dx * v * deep,
    ];
    const corners = [corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1)];
    const uv = [0, 0, 1, 0, 1, 1, 0, 1];
    const base = pools.vertexCount;
    corners.forEach((c, i) => {
      pools.vertex(c[0], c[1], h, 0, 0, 1, uv[i * 2], uv[i * 2 + 1], color);
    });
    pools.triangle(base, base + 1, base + 2);
    pools.triangle(base, base + 2, base + 3);
  };

  // ------------------------------------------------------------------------------------------ Laternen
  const lamps: number[] = [];
  const lampSpots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    if (!LAMP_CLASSES.has(road.class)) return;
    const total = lineLength(road.line);
    const rng = keyedRandom(`lamps:${data.id}:${index}`);
    const spacing = road.class === 'residential' || road.class === 'living_street' ? 34 : 28;
    let side = rng() < 0.5 ? 1 : -1;
    for (let s = 6 + rng() * 10; s < total - 4; s += spacing) {
      const p = pointAlong(road.line, s);
      // Links bzw. rechts neben der Fahrbahn, knapp auf dem Gehweg.
      const off = road.width / 2 + 0.7;
      let placed = false;
      for (const tryside of [side, -side]) {
        const x = p.x - p.dy * off * tryside;
        const y = p.y + p.dx * off * tryside;
        if (Math.abs(x) > data.half || Math.abs(y) > data.half) continue;
        if (blocks.find(x, y) < 0 || buildings.find(x, y) >= 0) continue;
        if (walls.nearest(x, y, 0.9)) continue;
        if (lampSpots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 15)) continue;
        // Arm zeigt zur Fahrbahn.
        const ax = p.dy * tryside;
        const ay = -p.dx * tryside;
        const rot = Math.atan2(ay, ax);
        const ground = CURB;
        bin.add(new CylinderGeometry(0.055, 0.085, LAMP_HEIGHT, 6, 1), materials.props, {
          x,
          y: ground + LAMP_HEIGHT / 2,
          z: -y,
          color: 0x3c4046,
        });
        bin.add(new BoxGeometry(1.5, 0.07, 0.07), materials.props, {
          x: x + ax * 0.7,
          y: ground + LAMP_HEIGHT,
          z: -(y + ay * 0.7),
          rotY: rot,
          color: 0x3c4046,
        });
        bin.add(new BoxGeometry(0.62, 0.12, 0.26), materials.props, {
          x: x + ax * 1.45,
          y: ground + LAMP_HEIGHT - 0.02,
          z: -(y + ay * 1.45),
          rotY: rot,
          color: 0x2c2f34,
        });
        glowBin.add(new BoxGeometry(0.5, 0.05, 0.2), materials.glowProps, {
          x: x + ax * 1.45,
          y: ground + LAMP_HEIGHT - 0.1,
          z: -(y + ay * 1.45),
          rotY: rot,
          color: 0xffe0a8,
        });
        const lx = x + ax * 1.45;
        const ly = y + ay * 1.45;
        lights.push({ x: lx, y: ground + LAMP_HEIGHT - 0.35, z: -ly, color: LAMP_COLOR, intensity: 1, distance: 24 });
        pool(lx, ly, groundAt(lx, ly) + 0.03, 6.5, 6.5, 1, 0, LAMP_COLOR);
        lamps.push(x, y);
        lampSpots.push({ x, y });
        colliders.push([x - 0.12, y, x + 0.12, y], [x, y - 0.12, x, y + 0.12]);
        placed = true;
        break;
      }
      if (placed) side = -side;
    }
  });

  // ------------------------------------------------------------------------------------- Läden: Schein
  for (const front of shops) {
    if (!front.shop.night) continue;
    const mx = (front.ax + front.bx) / 2;
    const my = (front.ay + front.by) / 2;
    const len = Math.hypot(front.bx - front.ax, front.by - front.ay);
    const tx = (front.bx - front.ax) / len;
    const ty = (front.by - front.ay) / len;
    // Halbes Oval vor der Scheibe: die Textur von der Mitte nach außen.
    const half = len / 2 + 0.8;
    const deep = 3.6;
    const corner = (u: number, v: number): [number, number] => [
      mx + tx * u * half + front.nx * v * deep,
      my + ty * u * half + front.ny * v * deep,
    ];
    const base = pools.vertexCount;
    const h = groundAt(mx + front.nx * 1.5, my + front.ny * 1.5) + 0.035;
    const quad: [number, number, number, number][] = [
      [-1, 0, 0, 0.5],
      [1, 0, 1, 0.5],
      [1, 1, 1, 1],
      [-1, 1, 0, 1],
    ];
    for (const [u, v, tu, tv] of quad) {
      const c = corner(u, v);
      pools.vertex(c[0], c[1], h, 0, 0, 1, tu, tv, front.shop.spill);
    }
    pools.triangle(base, base + 1, base + 2);
    pools.triangle(base, base + 2, base + 3);
    // Das Licht sitzt knapp hinter der Scheibe: So fällt es auf den Gehweg und die Häuser gegenüber, die eigene
    // Fassade bleibt unbeleuchtet (sie leuchtet schon selbst) und überstrahlt nicht.
    lights.push({
      x: mx - front.nx * 0.35,
      y: CURB + 2.0,
      z: -(my - front.ny * 0.35),
      color: front.shop.spill,
      intensity: 0.42,
      distance: 13,
    });
  }

  // -------------------------------------------------------------------------------------------- Autos
  const carSpots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    if (!PARKING_CLASSES.has(road.class) || road.width < 5.5) return;
    const total = lineLength(road.line);
    const rng = keyedRandom(`cars:${data.id}:${index}`);
    const sides = road.width >= 7.5 ? [1, -1] : [rng() < 0.5 ? 1 : -1];
    for (const side of sides) {
      let s = 9 + rng() * 6;
      while (s < total - 9) {
        const model = CAR_MODELS[Math.floor(rng() ** 1.4 * CAR_MODELS.length)];
        if (rng() < 0.3) {
          // Lücke.
          s += 5 + rng() * 9;
          continue;
        }
        const p = pointAlong(road.line, s);
        const off = road.width / 2 - model.width / 2 - 0.25;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        s += model.length + 0.9 + rng() * 1.2;
        if (Math.abs(x) > data.half - 4 || Math.abs(y) > data.half - 4) continue;
        if (blocks.find(x, y) >= 0 || buildings.find(x, y) >= 0) continue;
        // Nicht auf einer Kreuzung parken: keine andere Straße direkt daneben.
        const other = roadGrid.nearest(x, y, 9, index);
        if (other && other.d < data.roads[other.segment.ref].width / 2 + 1.5) continue;
        if (carSpots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 4.6)) continue;
        carSpots.push({ x, y });
        // Rechts parkt man in Fahrtrichtung, links dagegen.
        const heading = Math.atan2(p.dy, p.dx) + (side === 1 ? Math.PI : 0) + (rng() - 0.5) * 0.05;
        addCar(model, x, y, heading, CAR_COLORS[Math.floor(rng() * CAR_COLORS.length)]);
      }
    }
  });

  function addCar(model: CarModel, x: number, y: number, heading: number, color: number): void {
    const cos = Math.cos(heading);
    const sin = Math.sin(heading);
    // Lokal: vorn = +X. at() rechnet einen Punkt des Autos in die Szene um.
    const at = (lx: number, lz: number) => ({ x: x + lx * cos + lz * sin, z: -(y + lx * sin - lz * cos) });
    const wheel = 0.31;
    const floor = 0.2;
    const body = at(0, 0);
    bin.add(new BoxGeometry(model.length, model.body, model.width), materials.props, {
      x: body.x,
      y: floor + model.body / 2,
      z: body.z,
      rotY: heading,
      color,
    });
    const cabinLength = (model.cabinTo - model.cabinFrom) * model.length;
    const cabinMid = ((model.cabinTo + model.cabinFrom) / 2) * model.length;
    const cabin = at(cabinMid, 0);
    bin.add(taper(new BoxGeometry(cabinLength, model.cabin, model.width - 0.08), 0.42, 0.22, 0.86), materials.props, {
      x: cabin.x,
      y: floor + model.body + model.cabin / 2,
      z: cabin.z,
      rotY: heading,
      color: 0x3a4854,
    });
    const roofLength = cabinLength - 0.7;
    const roof = at(cabinMid - 0.1, 0);
    bin.add(new BoxGeometry(roofLength, 0.05, (model.width - 0.08) * 0.86), materials.props, {
      x: roof.x,
      y: floor + model.body + model.cabin + 0.02,
      z: roof.z,
      rotY: heading,
      color,
    });
    for (const lx of [model.length * 0.32, -model.length * 0.32]) {
      for (const lz of [model.width / 2 - 0.1, -model.width / 2 + 0.1]) {
        const w = at(lx, lz);
        bin.add(new CylinderGeometry(wheel, wheel, 0.22, 8, 1), materials.props, {
          x: w.x,
          y: wheel,
          z: w.z,
          rotX: Math.PI / 2,
          rotY: heading,
          color: 0x121315,
        });
      }
    }
    // Scheinwerfer und Rücklichter als kleine Kästen.
    for (const lz of [model.width / 2 - 0.3, -model.width / 2 + 0.3]) {
      const frontLight = at(model.length / 2, lz);
      bin.add(new BoxGeometry(0.06, 0.14, 0.34), materials.props, {
        x: frontLight.x,
        y: floor + model.body * 0.72,
        z: frontLight.z,
        rotY: heading,
        color: 0xd8dce0,
      });
      const rear = at(-model.length / 2, lz);
      bin.add(new BoxGeometry(0.06, 0.14, 0.34), materials.props, {
        x: rear.x,
        y: floor + model.body * 0.72,
        z: rear.z,
        rotY: heading,
        color: 0x7a1414,
      });
    }
    // Kollision: das Rechteck des Autos.
    const hx = model.length / 2;
    const hz = model.width / 2;
    const corner = (lx: number, lz: number): [number, number] => [x + lx * cos + lz * sin, y + lx * sin - lz * cos];
    const c = [corner(-hx, -hz), corner(hx, -hz), corner(hx, hz), corner(-hx, hz)];
    for (let i = 0; i < 4; i++) colliders.push([c[i][0], c[i][1], c[(i + 1) % 4][0], c[(i + 1) % 4][1]]);
  }

  const solid = bin.build('props-solid');
  group.add(solid);
  const glowing = glowBin.build('props-glow', false);
  group.add(glowing);

  // ------------------------------------------------------------------------------------------- Bäume
  const treeSpots: { x: number; y: number }[] = [];
  for (let i = 0; i < data.trees.length; i += 2) {
    const x = data.trees[i];
    const y = data.trees[i + 1];
    if (buildings.find(x, y) >= 0 || walls.nearest(x, y, 1.2)) continue;
    if (treeSpots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 3)) continue;
    treeSpots.push({ x, y });
  }
  const leaves = repeatTexture(2, materials.density, (canvas) => paintLeaves(canvas));
  // Die Krone wird auf etwa zwei Meter Radius vergrößert: so bleiben die Pixel so groß wie an den Häusern.
  leaves.repeat.set(1, 1);
  const trunkMaterial = new MeshStandardMaterial({ color: 0x4a3a2c, roughness: 1, flatShading: true });
  const crownMaterial = new MeshStandardMaterial({ map: leaves, roughness: 1, flatShading: true });
  const trunkGeometry = new CylinderGeometry(0.16, 0.24, 1, 6, 1);
  trunkGeometry.translate(0, 0.5, 0);
  // Krone: zwei kantige Ballen, UVs in Metern.
  const crownBin = new PartBin();
  crownBin.add(new IcosahedronGeometry(1, 1), crownMaterial, { sy: 0.8, uv: 'box' });
  crownBin.add(new IcosahedronGeometry(0.72, 1), crownMaterial, { x: 0.6, y: 0.3, z: 0.25, uv: 'box' });
  crownBin.add(new IcosahedronGeometry(0.64, 1), crownMaterial, { x: -0.55, y: 0.25, z: -0.35, uv: 'box' });
  crownBin.add(new IcosahedronGeometry(0.58, 1), crownMaterial, { x: 0.05, y: 0.72, z: 0.1, uv: 'box' });
  const crownGeometry = (crownBin.build('crown').children[0] as Mesh).geometry;
  const trunks = new InstancedMesh(trunkGeometry, trunkMaterial, Math.max(1, treeSpots.length));
  const crowns = new InstancedMesh(crownGeometry, crownMaterial, Math.max(1, treeSpots.length));
  trunks.count = treeSpots.length;
  crowns.count = treeSpots.length;
  const matrix = new Matrix4();
  const quaternion = new Quaternion();
  const up = new Vector3(0, 1, 0);
  const tint = new Color();
  treeSpots.forEach((spot, i) => {
    const rng = keyedRandom(`tree:${data.id}:${i}`);
    const ground = groundAt(spot.x, spot.y);
    const height = 3.4 + rng() * 1.6;
    const radius = 1.7 + rng() * 0.8;
    quaternion.setFromAxisAngle(up, rng() * Math.PI * 2);
    matrix.compose(
      new Vector3(spot.x, ground, -spot.y),
      quaternion,
      new Vector3(1 + rng() * 0.5, height, 1 + rng() * 0.5),
    );
    trunks.setMatrixAt(i, matrix);
    matrix.compose(
      new Vector3(spot.x, ground + height + radius * 0.5, -spot.y),
      quaternion,
      new Vector3(radius, radius * (0.9 + rng() * 0.25), radius),
    );
    crowns.setMatrixAt(i, matrix);
    // Grüntöne, gedämpft.
    tint.setRGB(0.3 + rng() * 0.14, 0.46 + rng() * 0.16, 0.26 + rng() * 0.1);
    crowns.setColorAt(i, tint);
    colliders.push([spot.x - 0.25, spot.y, spot.x + 0.25, spot.y], [spot.x, spot.y - 0.25, spot.x, spot.y + 0.25]);
  });
  trunks.castShadow = true;
  crowns.castShadow = true;
  crowns.receiveShadow = true;
  trunks.instanceMatrix.needsUpdate = true;
  crowns.instanceMatrix.needsUpdate = true;
  if (crowns.instanceColor) crowns.instanceColor.needsUpdate = true;
  trunks.computeBoundingSphere();
  crowns.computeBoundingSphere();
  if (treeSpots.length > 0) group.add(trunks, crowns);

  // ---------------------------------------------------------------------------------- Lichtschein
  const poolMap = poolTexture();
  const poolMaterial = new ShaderMaterial({
    uniforms: { map: { value: poolMap }, strength: { value: 1 }, fogDensity: { value: 0.01 } },
    vertexShader: /* glsl */ `
      attribute vec3 color;
      varying vec2 vUv;
      varying vec3 vColor;
      varying float vDepth;
      void main() {
        vUv = uv;
        vColor = color;
        vec4 mv = modelViewMatrix * vec4(position, 1.0);
        vDepth = -mv.z;
        gl_Position = projectionMatrix * mv;
      }
    `,
    fragmentShader: /* glsl */ `
      uniform sampler2D map;
      uniform float strength;
      uniform float fogDensity;
      varying vec2 vUv;
      varying vec3 vColor;
      varying float vDepth;
      void main() {
        float glow = texture2D(map, vUv).r;
        float fog = exp(-fogDensity * fogDensity * vDepth * vDepth);
        // Nah an der Kamera leuchten echte Lichter: Dort blendet der gemalte Schein aus.
        float far = smoothstep(16.0, 42.0, vDepth);
        gl_FragColor = vec4(vColor * glow * strength * fog * far, 1.0);
      }
    `,
    blending: AdditiveBlending,
    depthWrite: false,
    transparent: true,
    polygonOffset: true,
    polygonOffsetFactor: -4,
    polygonOffsetUnits: -4,
  });
  const poolMesh = new Mesh(pools.build(), poolMaterial);
  poolMesh.renderOrder = 2;
  poolMesh.frustumCulled = false;
  if (!pools.empty) group.add(poolMesh);

  return {
    group,
    lights,
    colliders,
    lamps,
    counts: { lamps: lampSpots.length, trees: treeSpots.length, cars: carSpots.length },
    setNight(strength, fogDensity) {
      poolMaterial.uniforms.strength.value = strength * 0.42;
      poolMaterial.uniforms.fogDensity.value = fogDensity;
      materials.glowProps.color.setScalar(0.35 + strength * 0.65);
    },
    dispose() {
      poolMap.dispose();
      leaves.dispose();
    },
  };
}
