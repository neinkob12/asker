// Baut einen Kiez aus seinen Daten zusammen: Boden, Häuser, Wahrzeichen, Straßenmöbel, Licht. Liefert alles, was das
// Spiel später braucht: die Szene, die Kollision (Wände als Strecken), die Höhe des Bodens und Schalter für Stimmung,
// Regen und Texturqualität.

import { Group, type PerspectiveCamera, type Scene, type WebGLRenderer } from 'three';
import { DynamicColliders } from '../engine/colliders';
import type { TextureQuality } from '../textures/atlas';
import { type Atmosphere, createAtmosphere, type MoodId } from './atmosphere';
import { type BuildingsResult, buildBuildings } from './buildings';
import { AreaIndex, ringArea, ringBounds, type Segment, type SegmentGrid } from './geo';
import { buildGround, type Crossing, CURB } from './ground';
import { createInteriors, type Interiors } from './interiors/layer';
import { buildSeverinstor } from './landmark';
import { createMaterials, type KiezMaterials } from './materials';
import type { SolidSpec } from './placement';
import { buildProps, type PropsResult } from './props';
import { GroundField } from './raised';
import { buildSubstation, isSubstation } from './substation';
import { applyTrackBeds } from './trackbed';
import type { KiezArea, KiezBuilding, KiezData } from './types';

export interface KiezOptions {
  /** Texturqualität: Pixel pro Meter an Fassaden und Böden (mittel oder hoch). */
  quality: TextureQuality;
  /** Feste Läden: ein Punkt im Haus und die Kennung des Ladens. */
  shops?: readonly { at: readonly [number, number]; shop: string }[];
}

export interface Kiez {
  group: Group;
  data: KiezData;
  materials: KiezMaterials;
  atmosphere: Atmosphere;
  buildings: BuildingsResult;
  props: PropsResult;
  /** Begehbare Läden (Räume, Öffnungszeiten, Türen, Leute). */
  interiors: Interiors;
  /** Alles, wogegen man läuft: Hauswände, Autos, Laternen, Bäume, das Tor. ref ≥ 0 = Haus, -1 = anderes. */
  collision: SegmentGrid;
  /** Niedrige feste Hindernisse mit Oberkante (`top`): Der Spieler kann darauf springen und landen (engine/body.ts). */
  solids: DynamicColliders;
  /** Die Übergänge für Fußgänger (Bordstein zu Bordstein, quer zur Fahrbahn), für die Wegsuche der Passanten. */
  crossings: readonly Crossing[];
  /**
   * Höhe des Bodens an einem Punkt (Daten-Koordinaten): die sichtbare Oberkante von Fahrbahn, Gehweg, Rasen, Rampen,
   * Bahnsteigen, Beeten und Baumscheiben. Eine Funktion für alles, was den Boden berührt (raised.ts).
   */
  groundAt(x: number, y: number): number;
  /** Das Höhenfeld hinter `groundAt`: Neues mit eigener Höhe (Bahnsteige) meldet sich hier an. */
  ground: GroundField;
  setMood(mood: MoodId, rain: boolean): void;
  setQuality(quality: TextureQuality): void;
  update(dt: number, camera: PerspectiveCamera): void;
  stats: { buildings: number; shops: number; lamps: number; trees: number; cars: number };
  dispose(): void;
}

/** Dreht Ringe in die vereinbarte Richtung (außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn). */
function normalize<T extends KiezArea | KiezBuilding>(item: T): T {
  const flip = (ring: readonly number[]): number[] => {
    const out: number[] = [];
    for (let i = ring.length - 2; i >= 0; i -= 2) out.push(ring[i], ring[i + 1]);
    return out;
  };
  const ring = ringArea(item.ring) < 0 ? flip(item.ring) : item.ring;
  const holes = item.holes?.map((hole) => (ringArea(hole) > 0 ? flip(hole) : hole));
  return ring === item.ring && !holes ? item : { ...item, ring, holes };
}

/** Standflächen als Körper mit Oberkante (einmal gebaut, nie geleert). */
export function solidsOf(specs: readonly SolidSpec[]): DynamicColliders {
  const solids = new DynamicColliders();
  for (const spec of specs) {
    if (spec.shape === 'circle') solids.addCircle(spec.x, spec.y, spec.r, { top: spec.top });
    else solids.addBox(spec.x, spec.y, spec.heading, spec.hx, spec.hz, { top: spec.top });
  }
  return solids;
}

/** Lage der Severinstorburg: aus dem Grundriss in den Daten (Mitte und Drehung des Hauptbaus). */
const GATE = { x: -17.5, y: 6.5, angle: (12.4 * Math.PI) / 180, width: 15, depth: 11 };
const GATE_WING = { x: -17.4, z: -3.9, length: 18.5, depth: 3.4, height: 6.4, rotY: (-21.7 * Math.PI) / 180 };

export function buildKiez(scene: Scene, renderer: WebGLRenderer, source: KiezData, options: KiezOptions): Kiez {
  // Gleiskörper: Gehweg und Rasen weichen den Gleisen (trackbed.ts), danach lesen alle dieselben Flächen.
  const data: KiezData = applyTrackBeds({
    ...source,
    buildings: source.buildings.map(normalize),
    blocks: source.blocks.map(normalize),
    green: source.green.map(normalize),
    water: source.water.map(normalize),
  });
  const materials = createMaterials(options.quality);
  const group = new Group();
  group.name = `kiez:${data.id}`;
  scene.add(group);

  const blocks = new AreaIndex(data.blocks, 24);
  const ground = buildGround(data, materials, blocks);
  group.add(ground.group);
  // Das Höhenfeld: Grundhöhe plus alles, was der Boden und die Plätze mit eigener Höhe bauen.
  const field = new GroundField(blocks, data.green);
  for (const raised of ground.raised) field.add(raised);

  // Das Tor steht an der Stelle seines Grundrisses; dort wird kein gewöhnliches Haus gebaut.
  const gateIndex = data.buildings.findIndex((building) => building.name === 'Severinstorburg');
  const skip = new Set<number>(gateIndex >= 0 ? [gateIndex] : []);
  // Freistehende Kleingebäude ohne Angaben sind Trafohäuschen: Sie bekommen ein eigenes Aussehen statt einer Hausfassade.
  const substations: { index: number; cx: number; cy: number; angle: number; width: number; depth: number }[] = [];
  data.buildings.forEach((building, index) => {
    const area = ringArea(building.ring);
    if (area <= 0 || area >= 12) return;
    const box = ringBounds(building.ring);
    const cx = (box.x0 + box.x1) / 2;
    const cy = (box.y0 + box.y1) / 2;
    let nearest = Number.POSITIVE_INFINITY;
    data.buildings.forEach((other, j) => {
      if (j === index) return;
      const b = ringBounds(other.ring);
      const dx = Math.max(0, b.x0 - box.x1, box.x0 - b.x1);
      const dy = Math.max(0, b.y0 - box.y1, box.y0 - b.y1);
      nearest = Math.min(nearest, Math.hypot(dx, dy));
    });
    if (!isSubstation(building, area, nearest)) return;
    const r = building.ring;
    const ex = r[2] - r[0];
    const ey = r[3] - r[1];
    const width = Math.hypot(ex, ey);
    const depth = Math.hypot(r[4] - r[2], r[5] - r[3]);
    substations.push({ index, cx, cy, angle: Math.atan2(ey, ex), width, depth });
    skip.add(index);
  });
  const lookup = new AreaIndex(data.buildings);
  const shops: Record<number, string> = {};
  for (const entry of options.shops ?? []) {
    const index = lookup.find(entry.at[0], entry.at[1]);
    if (index >= 0) shops[index] = entry.shop;
  }
  const buildings = buildBuildings(data, materials, { skip, shops });
  group.add(buildings.group);

  const collision = buildings.walls;
  if (gateIndex >= 0) {
    const gate = buildSeverinstor(materials, { width: GATE.width, depth: GATE.depth, wing: GATE_WING });
    gate.group.position.set(GATE.x, CURB, -GATE.y);
    gate.group.rotation.y = GATE.angle;
    group.add(gate.group);
    const cos = Math.cos(GATE.angle);
    const sin = Math.sin(GATE.angle);
    const toData = (lx: number, lz: number): [number, number] => [
      GATE.x + lx * cos + lz * sin,
      GATE.y + lx * sin - lz * cos,
    ];
    for (const [x0, z0, x1, z1] of gate.colliders) {
      const a = toData(x0, z0);
      const b = toData(x1, z1);
      collision.add({ ax: a[0], ay: a[1], bx: b[0], by: b[1], ref: -1 });
    }
  }

  for (const item of substations) {
    // Die Tür zeigt zur Seite mit mehr Platz (zum nächsten Gehweg hin ist egal, sie schaut in Richtung +Z des Hauses).
    const station = buildSubstation(materials, item.width, item.depth);
    station.group.position.set(item.cx, CURB, -item.cy);
    station.group.rotation.y = item.angle;
    group.add(station.group);
    const cos = Math.cos(item.angle);
    const sin = Math.sin(item.angle);
    const toData = (lx: number, lz: number): [number, number] => [
      item.cx + lx * cos + lz * sin,
      item.cy + lx * sin - lz * cos,
    ];
    for (const [x0, z0, x1, z1] of station.colliders) {
      const a = toData(x0, z0);
      const b = toData(x1, z1);
      collision.add({ ax: a[0], ay: a[1], bx: b[0], by: b[1], ref: -1 });
    }
  }

  const props = buildProps(
    data,
    materials,
    buildings.index,
    blocks,
    buildings.walls,
    buildings.shops,
    buildings.doors,
    buildings.interiors,
  );
  group.add(props.group);
  for (const raised of props.raised) field.add(raised);
  field.attachCollision(collision);
  const colliderSegments = props.colliders.map(([ax, ay, bx, by, top], i) => {
    const segment: Segment = { ax, ay, bx, by, ref: -1, kind: props.colliderKinds[i] || undefined };
    if (top !== undefined) segment.top = top;
    collision.add(segment);
    return segment;
  });
  // Standflächen niedriger Hindernisse (Bänke, Kübel, Tische): Darauf kann der Spieler landen.
  const solids = solidsOf(props.solids);
  // Geparkte Autos müssen ihre Strecken wiederfinden, wenn der Spieler eines nimmt.
  props.parked.bind(collision, colliderSegments);
  // Abgestellte Räder, Roller und Autos des Spielers stehen auf dem Höhenfeld (Gehweg, Bahnsteig), nicht auf der Fahrbahn.
  props.parked.setGround((x, y) => field.heightAt(x, y));

  // Begehbare Läden: lösen die Fassadenkante der Häuser mit Innenraum in Wandstücke und eine Tür auf.
  const interiors = createInteriors(buildings.interiors, collision, materials);
  group.add(interiors.group);

  const atmosphere = createAtmosphere(scene, renderer);
  atmosphere.setSources(props.lights);

  const apply = () => {
    materials.setGlow(atmosphere.night * 0.9);
    materials.setWetness(atmosphere.wetness);
    props.setNight(atmosphere.night, atmosphere.fogDensity, atmosphere.wetness);
  };

  let clock = 0;
  const kiez: Kiez = {
    group,
    data,
    materials,
    atmosphere,
    buildings,
    props,
    interiors,
    collision,
    solids,
    crossings: ground.crossings,
    groundAt: (x, y) => field.heightAt(x, y),
    ground: field,
    setMood(mood, rain) {
      atmosphere.set(mood, rain);
      interiors.setMood(mood);
      apply();
    },
    setQuality(quality) {
      materials.setQuality(quality);
    },
    update(dt, camera) {
      clock += dt;
      materials.update(clock);
      props.update(clock, camera);
      buildings.update(camera.position);
      interiors.update(dt, camera);
      atmosphere.indoor = interiors.inside;
      atmosphere.update(dt, camera);
      buildings.build();
    },
    stats: {
      buildings: buildings.count,
      shops: buildings.shops.length,
      lamps: props.counts.lamps,
      trees: props.counts.trees,
      cars: props.counts.cars,
    },
    dispose() {
      interiors.dispose();
      props.dispose();
      materials.dispose();
      atmosphere.dispose();
      scene.remove(group);
    },
  };
  return kiez;
}
