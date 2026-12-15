// Was auf der Straße steht: Laternen (mit Lichtschein am Boden und Hof im Dunst), dazu Bäume (trees.ts), parkende
// Autos (cars.ts), Straßenmöbel (street.ts) und Flecken am Boden (decals.ts). Alles fest aus den Daten und Schlüsseln
// gewürfelt (gleicher Kiez = gleiche Straße), zu wenigen Netzen je Material und Kachel verschmolzen.

import {
  AdditiveBlending,
  BufferGeometry,
  type Camera,
  CanvasTexture,
  Float32BufferAttribute,
  Group,
  LinearFilter,
  Mesh,
  MeshPhysicalMaterial,
  MeshStandardMaterial,
  ShaderMaterial,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import { LIGHT_STYLE } from '../engine/lightStyle';
import { makeCanvas } from '../textures/canvas';
import { buildDecals as buildDecalAtlas, buildPrints } from '../textures/props';
import type { DoorSpot, ShopFront } from './buildings';
import { buildCars, type ParkedCars } from './cars';
import { buildDecals } from './decals';
import { DoorZones } from './doorZones';
import { FurnitureLayer, type FurnitureView } from './furniture';
import { buildGallery, type GalleryPlace } from './gallery';
import { AreaIndex, lineLength, pointAlong, SegmentGrid } from './geo';
import { buildGrass } from './grass';
import { CURB } from './ground';
import type { InteriorPlan } from './interiors/plan';
import type { KiezMaterials } from './materials';
import { MeshBuilder } from './mesh';
import { PartBin } from './parts';
import { materialOf, Occupancy, type PropContext, postCollider, type SolidSpec, treeSpots } from './placement';
import { buildPlaza } from './plaza';
import type { Raised } from './raised';
import { buildStreet, type SignalSpot } from './street';
import { buildTrees } from './trees';
import { twoWheelerFor } from './twoWheelers';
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
  /** Art jedes Hindernisses (gleicher Index wie `colliders`). */
  colliderKinds: string[];
  /** Standflächen niedriger Hindernisse zum Daraufspringen. */
  solids: SolidSpec[];
  /** Bodenflächen mit eigener Höhe (Beete, Baumscheiben) fürs Höhenfeld (raised.ts). */
  raised: Raised[];
  /** Stellen der Laternen in Daten-Koordinaten [x, y, …] (für Figuren und Kamera). */
  lamps: number[];
  /** Ampelmasten mit der Höhe ihrer Lichter (die Lichter schaltet das Spiel, hier sind sie dunkel). */
  signals: SignalSpot[];
  counts: { lamps: number; trees: number; cars: number; street: Record<string, number>; decals: number };
  /** Lichtschein am Boden und Höfe um die Laternen: 0 am Tag, 1 in der Nacht. fog = Dichte des Dunstes. */
  setNight(strength: number, fogDensity: number, wetness: number): void;
  /** Wind in den Bäumen. */
  update(time: number, camera?: Camera): void;
  /** Straßenmöbel: Zählung nach Modell, gezeichnete Stufen (für Messungen und Tests). */
  furniture: { view: FurnitureView; count: number };
  /** Die geparkten Autos: eines nehmen und fahren, eines abstellen (Fahren, `drive/`). */
  parked: ParkedCars;
  /** Platz für die Möbelgalerie des Labors (`?moebel=…`), sonst null. */
  gallery: GalleryPlace | null;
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
const MAIN: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
const LAMP_COLOR = 0xffb45e;
const MAST_HEIGHT = 7.2;
const ARM_REACH = 1.5;
const LANTERN_HEIGHT = 4.1;

/** Lichtkegel am Boden: weicher Fleck, nach außen dunkler. Nur für die Ferne, nah leuchten echte Lichter. */
function poolTexture(): CanvasTexture {
  const size = 128;
  const { canvas, ctx } = makeCanvas(size, size);
  const gradient = ctx.createRadialGradient(size / 2, size / 2, 0, size / 2, size / 2, size / 2);
  for (let i = 0; i <= 8; i++) {
    const f = i / 8;
    const v = Math.round((1 - f) ** 1.8 * 255);
    gradient.addColorStop(f, `rgb(${v},${v},${v})`);
  }
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, size, size);
  const texture = new CanvasTexture(canvas);
  texture.magFilter = LinearFilter;
  texture.minFilter = LinearFilter;
  texture.generateMipmaps = false;
  return texture;
}

/** Zählungen zusammenlegen (gleiche Namen addieren sich). */
function mergeCounts(...lists: Record<string, number>[]): Record<string, number> {
  const out: Record<string, number> = {};
  for (const list of lists) for (const [key, value] of Object.entries(list)) out[key] = (out[key] ?? 0) + value;
  return out;
}

export function buildProps(
  data: KiezData,
  materials: KiezMaterials,
  buildings: AreaIndex<KiezBuilding>,
  blocks: AreaIndex<KiezArea>,
  walls: SegmentGrid,
  shops: readonly ShopFront[],
  doors: readonly DoorSpot[],
  interiors: readonly InteriorPlan[] = [],
): PropsResult {
  const group = new Group();
  group.name = 'props';
  const lights: LightSource[] = [];
  const pools = new MeshBuilder(true);
  const groundAt = (x: number, y: number) => (blocks.find(x, y) >= 0 ? CURB : 0);

  // Nur echte Fahrbahnen (nicht Wege, Plätze und Gleise).
  const roadGrid = new SegmentGrid(24);
  data.roads.forEach((road, i) => {
    if (road.class === 'footway' || road.class === 'steps' || road.class === 'cycleway') return;
    if (road.class === 'pedestrian' || road.class === 'rail') return;
    roadGrid.addLine(road.line, i);
  });

  const prints = buildPrints();
  const decalAtlas = buildDecalAtlas();
  const printMaterial = new MeshStandardMaterial({
    map: prints.map,
    emissiveMap: prints.glow,
    emissive: 0xffffff,
    emissiveIntensity: 0,
    vertexColors: true,
    alphaTest: 0.5,
    roughness: 0.45,
    metalness: 0,
  });
  // Autolack: Grundfarbe aus den Ecken, darüber Klarlack (Spiegelungen der Laternen bei Nacht).
  const paintMaterial = new MeshPhysicalMaterial({
    vertexColors: true,
    roughness: 0.38,
    metalness: 0.25,
    clearcoat: 1,
    clearcoatRoughness: 0.12,
  });
  const CHUNK = 90;
  const furniture = new FurnitureLayer(
    (bucket) => materialOf(ctx, bucket),
    (id) => prints.tile(id),
  );
  // Fahrräder und stehende Roller der Straße sind keine Möbelkacheln, sondern Instanzen bei den geparkten Autos: Der
  // Spieler kann sie nehmen (drive/). Sie werden gesammelt und nach dem Straßenbau bei den Autos aufgestellt.
  const twoWheelers: { model: string; x: number; y: number; heading: number; paint: number }[] = [];
  furniture.intercept = (id, x, y, heading, options) => {
    const wheeler = twoWheelerFor(id, options);
    if (!wheeler) return false;
    twoWheelers.push({ ...wheeler, x, y, heading });
    return true;
  };
  const ctx: PropContext = {
    data,
    materials,
    buildings,
    blocks,
    greens: new AreaIndex(data.green, 16),
    walls,
    roadGrid,
    occupied: new Occupancy(4),
    doorZones: new DoorZones(interiors),
    bins: {
      solid: new PartBin(CHUNK),
      paint: new PartBin(CHUNK),
      metal: new PartBin(CHUNK),
      glass: new PartBin(CHUNK),
      glow: new PartBin(CHUNK),
      print: new PartBin(CHUNK),
    },
    furniture,
    colliders: [],
    colliderKinds: [],
    solids: [],
    raised: [],
    print: printMaterial,
    paint: paintMaterial,
    groundAt,
  };

  // Plätze gestalten (Pflaster, Brunnen, Baumscheiben, Beete, Bänke …) vor den Laternen: Die Laternen des Plans stehen fest.
  const plaza = buildPlaza(ctx, treeSpots(ctx));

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
  /** Höfe um die Lampen im Dunst (Mitte in der Szene, Größe). */
  const halos: number[] = [];

  // ------------------------------------------------------------------------------------------ Laternen
  const lamps: number[] = [];
  const lampSpots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    if (!LAMP_CLASSES.has(road.class)) return;
    const main = MAIN.has(road.class);
    const total = lineLength(road.line);
    const rng = keyedRandom(`lamps:${data.id}:${index}`);
    const spacing = main ? 26 : 22;
    let side = rng() < 0.5 ? 1 : -1;
    for (let s = 6 + rng() * 10; s < total - 4; s += spacing) {
      const p = pointAlong(road.line, s);
      // Links bzw. rechts neben der Fahrbahn, knapp auf dem Gehweg (auf Plätzen am Rand der Fläche).
      const off = road.class === 'pedestrian' ? road.width / 2 - 1.0 : road.width / 2 + 0.6;
      let placed = false;
      for (const tryside of [side, -side]) {
        const x = p.x - p.dy * off * tryside;
        const y = p.y + p.dx * off * tryside;
        if (Math.abs(x) > data.half || Math.abs(y) > data.half) continue;
        if (blocks.find(x, y) < 0 || buildings.find(x, y) >= 0) continue;
        if (walls.nearest(x, y, main ? 2.2 : 0.9)) continue;
        if (ctx.doorZones.blocked(x, y, 0.5)) continue;
        if (lampSpots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 13)) continue;
        const ground = CURB;
        let lx = x;
        let ly = y;
        let lh = ground + LANTERN_HEIGHT + 0.3;
        if (main) {
          // Arm zeigt zur Fahrbahn.
          const ax = p.dy * tryside;
          const ay = -p.dx * tryside;
          furniture.add('mast', x, y, ground, Math.atan2(ay, ax));
          lx = x + ax * (ARM_REACH + 0.1);
          ly = y + ay * (ARM_REACH + 0.1);
          lh = ground + MAST_HEIGHT - 0.05;
          halos.push(lx, lh - 0.1, -ly, 2.2);
        } else {
          furniture.add('lantern', x, y, ground, rng() * Math.PI);
          halos.push(lx, lh, -ly, 1.6);
        }
        lights.push({
          x: lx,
          y: lh - 0.3,
          z: -ly,
          color: LAMP_COLOR,
          intensity: main ? 1.15 : 0.85,
          distance: main ? 26 : 20,
        });
        pool(lx, ly, groundAt(lx, ly) + 0.03, main ? 7.5 : 5.5, main ? 7.5 : 5.5, 1, 0, LAMP_COLOR);
        lamps.push(x, y);
        lampSpots.push({ x, y });
        postCollider(ctx, x, y, main ? 0.18 : 0.14, 'lamp');
        ctx.occupied.take(x, y, 0.6);
        placed = true;
        break;
      }
      if (placed) side = -side;
    }
  });

  // Plätze: Laternen auch mitten auf freien Flächen, damit ein Platz nachts nicht schwarz bleibt. Zuerst die des Plans
  // (von Hand), dann ein Raster mit mindestens 17 Metern Abstand, Reihe für Reihe von Norden nach Süden.
  const plazaLamp = (x: number, y: number) => {
    const lh = CURB + LANTERN_HEIGHT + 0.3;
    furniture.add('lantern', x, y, CURB, keyedRandom(`plazalamp:${x}:${y}`)() * Math.PI);
    halos.push(x, lh, -y, 1.6);
    lights.push({ x, y: lh - 0.3, z: -y, color: LAMP_COLOR, intensity: 0.85, distance: 20 });
    pool(x, y, CURB + 0.03, 5.5, 5.5, 1, 0, LAMP_COLOR);
    lamps.push(x, y);
    lampSpots.push({ x, y });
    postCollider(ctx, x, y, 0.14, 'lamp');
    ctx.occupied.take(x, y, 0.6);
  };
  for (const spot of plaza.lamps) plazaLamp(spot.x, spot.y);
  const open: { x: number; y: number; row: number }[] = [];
  for (let y = -data.half + 8; y < data.half - 8; y += 4) {
    for (let x = -data.half + 8; x < data.half - 8; x += 4) {
      if (blocks.find(x, y) < 0 || buildings.find(x, y) >= 0 || walls.nearest(x, y, 4)) continue;
      if (ctx.doorZones.blocked(x, y, 0.5)) continue;
      if (ctx.greens.find(x, y) >= 0) continue;
      const near = roadGrid.nearest(x, y, 14);
      if (near && near.d < data.roads[near.segment.ref].width / 2 + 2.5) continue;
      open.push({ x, y, row: Math.round(y / 14) });
    }
  }
  open.sort((a, b) => b.row - a.row || a.x - b.x);
  for (const spot of open) {
    if (lampSpots.some((other) => Math.hypot(other.x - spot.x, other.y - spot.y) < 17)) continue;
    plazaLamp(spot.x, spot.y);
  }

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

  // ------------------------------------------------------------------ Bäume, Autos, Möbel, Flecken
  const trees = buildTrees(ctx);
  group.add(...trees.meshes);
  if (plaza.group) group.add(plaza.group);
  const grass = buildGrass(ctx);
  group.add(...grass.meshes);
  const cars = buildCars(ctx);
  const street = buildStreet(ctx, { doors, shops, lamps });
  furniture.intercept = null;
  for (const wheeler of twoWheelers) cars.parked.put(wheeler);
  const decals = buildDecals(ctx, decalAtlas, shops, data.trees);
  group.add(decals.mesh);
  const gallery = buildGallery(ctx);
  if (gallery?.vehicles) group.add(...gallery.vehicles.meshes);
  const furnitureView = furniture.build();
  group.add(furnitureView.group);

  group.add(ctx.bins.solid.build('props-solid'));
  group.add(ctx.bins.paint.build('props-paint'));
  group.add(ctx.bins.metal.build('props-metal'));
  group.add(ctx.bins.glass.build('props-glass'));
  group.add(ctx.bins.print.build('props-print'));
  group.add(ctx.bins.glow.build('props-glow', false));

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

  // ------------------------------------------------------------------ Höfe um die Lampen im Dunst
  // Je Lampe ein Viereck, das sich im Shader zur Kamera dreht: weicher Schein, stärker bei Nebel und Regen.
  const haloGeometry = new BufferGeometry();
  const centers: number[] = [];
  const corners: number[] = [];
  const index: number[] = [];
  for (let i = 0; i < halos.length; i += 4) {
    const base = centers.length / 3;
    for (const [u, v] of [
      [-1, -1],
      [1, -1],
      [1, 1],
      [-1, 1],
    ]) {
      centers.push(halos[i], halos[i + 1], halos[i + 2]);
      corners.push(u, v, halos[i + 3]);
    }
    index.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }
  haloGeometry.setAttribute('position', new Float32BufferAttribute(centers, 3));
  haloGeometry.setAttribute('corner', new Float32BufferAttribute(corners, 3));
  haloGeometry.setIndex(index);
  const haloMaterial = new ShaderMaterial({
    uniforms: { strength: { value: 0 }, tint: { value: new Vector3(1.0, 0.72, 0.42) } },
    vertexShader: /* glsl */ `
      attribute vec3 corner;
      varying vec2 vCorner;
      varying float vFade;
      void main() {
        vec4 mv = modelViewMatrix * vec4(position, 1.0);
        float size = corner.z;
        // Etwas zur Kamera hin, damit der Schein nicht im Lampenkopf steckt.
        mv.xyz += normalize(-mv.xyz) * 0.6;
        mv.xy += corner.xy * size;
        vCorner = corner.xy;
        // Ganz nah nicht (sonst ein Schleier vor dem Gesicht), in der Ferne schwächer.
        float d = -mv.z;
        vFade = smoothstep(2.0, 7.0, d) * (1.0 - smoothstep(60.0, 140.0, d));
        gl_Position = projectionMatrix * mv;
      }
    `,
    fragmentShader: /* glsl */ `
      uniform float strength;
      uniform vec3 tint;
      varying vec2 vCorner;
      varying float vFade;
      const float HALO_SOFT = ${LIGHT_STYLE.halo.soft.toFixed(2)};
      const float HALO_BROAD = ${LIGHT_STYLE.halo.broad.toFixed(2)};
      const float HALO_TIGHT = ${LIGHT_STYLE.halo.tight.toFixed(2)};
      const float HALO_CORE = ${LIGHT_STYLE.halo.core.toFixed(2)};
      void main() {
        float r = length(vCorner);
        float glow = exp(-r * r * HALO_SOFT) * HALO_BROAD + exp(-r * r * HALO_TIGHT) * HALO_CORE;
        glow *= 1.0 - smoothstep(0.85, 1.0, r);
        gl_FragColor = vec4(tint * glow * strength * vFade, 1.0);
      }
    `,
    blending: AdditiveBlending,
    depthWrite: false,
    transparent: true,
  });
  const haloMesh = new Mesh(haloGeometry, haloMaterial);
  haloMesh.name = 'halos';
  haloMesh.renderOrder = 3;
  haloMesh.frustumCulled = false;
  if (halos.length > 0) group.add(haloMesh);

  return {
    group,
    lights,
    colliders: ctx.colliders,
    colliderKinds: ctx.colliderKinds,
    solids: ctx.solids,
    raised: ctx.raised,
    parked: cars.parked,
    lamps,
    signals: street.signals,
    counts: {
      lamps: lampSpots.length,
      trees: trees.count,
      cars: cars.count,
      street: mergeCounts(street.counts, plaza.counts),
      decals: decals.count,
    },
    setNight(strength, fogDensity, wetness) {
      poolMaterial.uniforms.strength.value = strength * LIGHT_STYLE.pool.strength;
      poolMaterial.uniforms.fogDensity.value = fogDensity;
      haloMaterial.uniforms.strength.value =
        strength *
        (LIGHT_STYLE.halo.base +
          Math.min(LIGHT_STYLE.halo.maxFog, fogDensity * LIGHT_STYLE.halo.fog) +
          wetness * LIGHT_STYLE.halo.wet);
      materials.glowProps.color.setScalar(0.35 + strength * 0.65);
      printMaterial.emissiveIntensity = strength * 0.9;
      gallery?.vehicles?.material.setNight(strength);
    },
    furniture: { view: furnitureView, count: furniture.count },
    gallery,
    update(time, camera) {
      trees.update(time);
      if (camera) grass.update(time, camera);
      if (camera) furnitureView.update(camera, time);
    },
    dispose() {
      poolMap.dispose();
      trees.dispose();
      grass.dispose();
      plaza.dispose();
      furnitureView.dispose();
      prints.dispose();
      decalAtlas.dispose();
      printMaterial.dispose();
      paintMaterial.dispose();
      poolMaterial.dispose();
      haloMaterial.dispose();
      (decals.mesh.material as MeshStandardMaterial).dispose();
    },
  };
}
