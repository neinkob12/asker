// Fahrzeuge aus Blender (`tools/build-vehicles.py`, Ausgabe `data/vehicles.json`): Autos, Taxi, Lieferwagen, Fahrrad,
// E-Roller, Stadtbahn und Kinderwagen, je Modell zwei Stufen ("near" voll detailliert, "far" wenige hundert Dreiecke).
// Die Teile eines Modells (Lack, Glas, Gummi, Chrom, Kunststoff, Lichter ...) werden zu einer Geometrie vereint; die Art
// einer Ecke steht im Attribut `aSurf` (x: Art, y: Verdeckung), die Eigenschaften der Art (Rauheit, Metall, Klarlack,
// Leuchten) liegen im Material (`createVehicleMaterial`). Ein Modell kostet so einen Draw Call je Stufe, der Lack ist je
// Instanz tönbar (`aPaint`), die Bremslichter gehen je Instanz an (`aState`).

import {
  BufferGeometry,
  Color,
  DynamicDrawUsage,
  Float32BufferAttribute,
  InstancedBufferAttribute,
  InstancedMesh,
  Int8BufferAttribute,
  type Matrix4,
  MeshPhysicalMaterial,
  Quaternion,
  Uint16BufferAttribute,
  Vector3,
  type WebGLProgramParametersWithUniforms,
} from 'three';
import { LIGHT_STYLE } from '../engine/lightStyle';
import transitData from './data/transit.json';
import vehicleData from './data/vehicles.json';

export type VehicleLod = 'near' | 'far';

/** Bis hierhin (Meter Abstand zur Kamera) wird die detaillierte Stufe gezeichnet, darüber die einfache. */
export const NEAR_DISTANCE = 26;
/** Ab hier (Meter) fehlen Autos ganz. */
export const HIDE_DISTANCE = 120;

/** Arten in der Reihenfolge der JSON-Datei (Index = Wert in `aSurf.x`). */
export const KINDS = vehicleData.kinds as readonly string[];

interface RawPart {
  k: number;
  c: number[];
  n: number;
  p: string;
  nm: string;
  ao: string;
  i: string;
}

/** Zielanzeige eines Modells: Mitte, Blickrichtung (Normale) und Größe in Metern, in Szenenkoordinaten des Modells. */
export interface RawSign {
  id: string;
  p: [number, number, number];
  n: [number, number, number];
  w: number;
  h: number;
}

/**
 * Ein Rad eines Straßenfahrzeugs (nur die nahe Stufe hat sie als eigene Teile). Lage der Radmitte in Szenenkoordinaten des
 * Modells (x vorn, y oben, z rechts, Ursprung Fahrzeugmitte am Boden; die Radunterkante liegt bei y = 0), `r` der Radius.
 * `steer`: das Rad schlägt mit der Lenkung ein (Vorderrad). `side`: 'l' links (z < 0), 'r' rechts, 'c' mittig (Zweirad).
 */
export interface WheelSpec {
  id: string;
  x: number;
  y: number;
  z: number;
  r: number;
  steer: boolean;
  side: 'l' | 'r' | 'c';
}

/** Drehpunkt und Achse der Lenkung eines Zweirads (Gabel mit Lenker und Vorderrad), in Szenenkoordinaten. */
export interface SteerSpec {
  pivot: [number, number, number];
  axis: [number, number, number];
}

/**
 * Innenraum eines Wagenteils zum Mitfahren (Bahn, `tools/build-transit.py`): Bodenhöhe, halbe Innenbreite, Ausdehnung des
 * Teils, Wand zum Führerstand, Gelenke (−1 hinten, 1 vorn), Sitzplätze (Ort im Modell, Blickrichtung ±1 in x, besetzt) und
 * Rechtecke der Sitze (x0, x1, y0, y1) für die Kollision. Modellkoordinaten: x vorn, y links (Blender).
 */
export interface RideMeta {
  floor: number;
  halfWidth: number;
  x0: number;
  x1: number;
  cabWall: number | null;
  joints: number[];
  seats: { x: number; y: number; dir: 1 | -1; taken: boolean }[];
  solids: [number, number, number, number][];
  ceiling: number;
}

export interface RawModel {
  length?: number;
  width?: number;
  height?: number;
  /** Räder mit Lage (siehe `WheelSpec`), nur Straßenfahrzeuge; Radstand und Spurweite in Metern. */
  wheels?: WheelSpec[];
  wheelbase?: number;
  track?: number;
  wheelRadius?: number;
  steer?: SteerSpec;
  /** Teile der Räder (je Rad Teile um die Radmitte) und der Gabel mit Lenker, nur nah; in der fernen Stufe sind sie im Körper. */
  wheelParts?: { near: Record<string, RawPart[]> };
  forkParts?: { near: RawPart[] };
  /** Kurbeln mit Pedalen (nur Fahrrad, nur nah): Teile um das Tretlager `crank`, Ruhelage waagerecht, rechts vorn. */
  crankParts?: { near: RawPart[] };
  crank?: { x: number; y: number; z: number; length: number };
  /** Zielanzeigen (Bahn und Bus) und Türen der Bahn (Mitte der Doppeltür im Wagenteil, Breite). */
  signs?: RawSign[];
  doors?: number[];
  doorWidth?: number;
  /** Innenraum zum Mitfahren (nur Bahn). */
  ride?: RideMeta;
  lods: Record<VehicleLod, RawPart[]>;
}

// Autos und Kleinteile stehen in vehicles.json, Bahn und Busse in transit.json (vehicles.json unter 1,5 MB, transit.json mit den Innenräumen der Bahn rund 2 MB).
export const VEHICLE_MODELS = { ...vehicleData.models, ...transitData.models } as unknown as Record<string, RawModel>;
export type VehicleModelName = keyof typeof vehicleData.models | keyof typeof transitData.models;

export function bytesOf(text: string): Uint8Array {
  const raw = atob(text);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out;
}

function srgbToLinear(v: number): number {
  const c = v / 255;
  return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
}

/** Die Teile eines Modells als Rohdaten (für Tests und Zählungen): Ecken, Dreiecke je Art. */
export function partStats(model: string, lod: VehicleLod): { kind: string; vertices: number; triangles: number }[] {
  const raw = VEHICLE_MODELS[model];
  const parts = [...raw.lods[lod]];
  if (lod === 'near') {
    parts.push(...(raw.forkParts?.near ?? []), ...(raw.crankParts?.near ?? []));
    for (const wheel of raw.wheels ?? []) parts.push(...(raw.wheelParts?.near[wheel.id] ?? []));
  }
  return parts.map((part) => ({
    kind: KINDS[part.k],
    vertices: part.n,
    triangles: bytesOf(part.i).byteLength / 6,
  }));
}

const cache = new Map<string, BufferGeometry>();

interface PartItem {
  part: RawPart;
  /** Verschiebung in Metern (Szenenkoordinaten), für Räder um die Radmitte. */
  at?: readonly [number, number, number];
}

/** Baut aus Teilen eine Geometrie: Lage, Normale, Farbe (linear), `aSurf` (Art, Verdeckung). */
function geometryOf(label: string, items: readonly PartItem[]): BufferGeometry {
  const total = items.reduce((sum, item) => sum + item.part.n, 0);
  const position = new Float32Array(total * 3);
  const normal = new Int8Array(total * 3);
  const color = new Float32Array(total * 3);
  const surf = new Float32Array(total * 2);
  const index: number[] = [];
  let base = 0;
  for (const { part, at } of items) {
    const p = new Int16Array(bytesOf(part.p).buffer.slice(0));
    const nm = new Int8Array(bytesOf(part.nm).buffer.slice(0));
    const ao = bytesOf(part.ao);
    const idx = new Uint16Array(bytesOf(part.i).buffer.slice(0));
    const r = srgbToLinear(part.c[0]);
    const g = srgbToLinear(part.c[1]);
    const b = srgbToLinear(part.c[2]);
    const dx = at?.[0] ?? 0;
    const dy = at?.[1] ?? 0;
    const dz = at?.[2] ?? 0;
    for (let v = 0; v < part.n; v++) {
      const o = (base + v) * 3;
      position[o] = p[v * 3] / 1000 + dx;
      position[o + 1] = p[v * 3 + 1] / 1000 + dy;
      position[o + 2] = p[v * 3 + 2] / 1000 + dz;
      normal[o] = nm[v * 3];
      normal[o + 1] = nm[v * 3 + 1];
      normal[o + 2] = nm[v * 3 + 2];
      color[o] = r;
      color[o + 1] = g;
      color[o + 2] = b;
      surf[(base + v) * 2] = part.k;
      surf[(base + v) * 2 + 1] = ao[v] / 255;
    }
    for (let i = 0; i < idx.length; i++) index.push(idx[i] + base);
    base += part.n;
  }
  if (total > 65535) throw new Error(`Fahrzeug ${label}: zu viele Ecken`);
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('normal', new Int8BufferAttribute(normal, 3, true));
  geometry.setAttribute('color', new Float32BufferAttribute(color, 3));
  geometry.setAttribute('aSurf', new Float32BufferAttribute(surf, 2));
  geometry.setIndex(new Uint16BufferAttribute(Uint16Array.from(index), 1));
  geometry.computeBoundingSphere();
  geometry.computeBoundingBox();
  return geometry;
}

function cached(key: string, make: () => BufferGeometry): BufferGeometry {
  let geometry = cache.get(key);
  if (!geometry) {
    geometry = make();
    cache.set(key, geometry);
  }
  return geometry;
}

function bodyItems(model: string, lod: VehicleLod): PartItem[] {
  const parts = VEHICLE_MODELS[model]?.lods[lod];
  if (!parts) throw new Error(`Fahrzeug ${model}/${lod} fehlt`);
  return parts.map((part) => ({ part }));
}

/** Räder und Gabel in Ruhelage (nur die nahe Stufe hat sie getrennt, in der fernen stecken sie schon im Körper). */
function riggingItems(model: string, lod: VehicleLod): PartItem[] {
  const raw = VEHICLE_MODELS[model];
  if (lod !== 'near') return [];
  const items: PartItem[] = (raw.forkParts?.near ?? []).map((part) => ({ part }));
  for (const wheel of raw.wheels ?? []) {
    for (const part of raw.wheelParts?.near[wheel.id] ?? []) items.push({ part, at: [wheel.x, wheel.y, wheel.z] });
  }
  items.push(...crankItems(model));
  return items;
}

/** Kurbeln und Pedale in Ruhelage (waagerecht) am Tretlager. */
function crankItems(model: string): PartItem[] {
  const raw = VEHICLE_MODELS[model];
  const at: [number, number, number] = [raw.crank?.x ?? 0, raw.crank?.y ?? 0, raw.crank?.z ?? 0];
  return (raw.crankParts?.near ?? []).map((part) => ({ part, at }));
}

/**
 * Geometrie eines Modells (alle Teile in einer, Räder in Ruhelage): Lage, Normale, Farbe (linear), `aSurf` (Art, Verdeckung).
 * Wer Räder drehen oder einschlagen will, nimmt stattdessen `vehicleBodyGeometry` und `vehicleWheelGeometry`.
 */
export function vehicleGeometry(model: string, lod: VehicleLod): BufferGeometry {
  return cached(`${model}:${lod}`, () =>
    geometryOf(`${model}/${lod}`, [...bodyItems(model, lod), ...riggingItems(model, lod)]),
  );
}

/** Nur der Körper ohne Räder (und beim Zweirad ohne Gabel mit Lenker). In der fernen Stufe gleich `vehicleGeometry`. */
export function vehicleBodyGeometry(model: string, lod: VehicleLod): BufferGeometry {
  return cached(`${model}:${lod}:body`, () => geometryOf(`${model}/${lod}/body`, bodyItems(model, lod)));
}

/** Karosserie mit festen Kurbeln in Ruhelage (für Fahrräder, deren Kurbeln niemand dreht, etwa im Verkehr). */
export function vehicleBodyWithCranksGeometry(model: string): BufferGeometry {
  if (!VEHICLE_MODELS[model]?.crankParts) return vehicleBodyGeometry(model, 'near');
  return cached(`${model}:near:body+crank`, () =>
    geometryOf(`${model}/near/body+crank`, [...bodyItems(model, 'near'), ...crankItems(model)]),
  );
}

/**
 * Ein Rad um seine Mitte (Ursprung = Radmitte, Achse = z). Nur nah. Drehen: `rotation.z -= Weg / r` (beim Vorwärtsrollen
 * negativ), einschlagen: Drehung um y vor der Rollbewegung, positiv = nach links. Siehe `wheelMatrix`.
 */
export function vehicleWheelGeometry(model: string, wheelId: string): BufferGeometry {
  return cached(`${model}:wheel:${wheelId}`, () => {
    const parts = VEHICLE_MODELS[model]?.wheelParts?.near[wheelId];
    if (!parts) throw new Error(`Rad ${model}/${wheelId} fehlt`);
    return geometryOf(
      `${model}/${wheelId}`,
      parts.map((part) => ({ part })),
    );
  });
}

/**
 * Wie `vehicleGeometry` (nah), aber ohne Kurbeln: Wer die Kurbeln selbst dreht (`vehicleCrankGeometry`), nimmt diese
 * Geometrie für das Fahrzeug, damit die festen Kurbeln nicht doppelt neben den drehenden stehen. Ohne Kurbeln im Modell
 * gleich `vehicleGeometry`.
 */
export function vehicleGeometryWithoutCranks(model: string): BufferGeometry {
  if (!VEHICLE_MODELS[model]?.crankParts) return vehicleGeometry(model, 'near');
  return cached(`${model}:near:nocrank`, () => {
    const raw = VEHICLE_MODELS[model];
    const items: PartItem[] = [...bodyItems(model, 'near'), ...(raw.forkParts?.near ?? []).map((part) => ({ part }))];
    for (const wheel of raw.wheels ?? []) {
      for (const part of raw.wheelParts?.near[wheel.id] ?? []) items.push({ part, at: [wheel.x, wheel.y, wheel.z] });
    }
    return geometryOf(`${model}/near/nocrank`, items);
  });
}

/** Kurbeln mit Pedalen um das Tretlager (Ursprung = Tretlager; Drehen um z, siehe `vehicleCrank`), sonst null. */
export function vehicleCrankGeometry(model: string): BufferGeometry | null {
  const parts = VEHICLE_MODELS[model]?.crankParts?.near;
  if (!parts) return null;
  return cached(`${model}:crank`, () =>
    geometryOf(
      `${model}/crank`,
      parts.map((part) => ({ part })),
    ),
  );
}

/** Lage des Tretlagers (Szenenkoordinaten) und Länge der Kurbel, sonst null. */
export function vehicleCrank(model: string): { x: number; y: number; z: number; length: number } | null {
  return VEHICLE_MODELS[model]?.crank ?? null;
}

/** Gabel mit Lenker eines Zweirads (nur nah), in Lage des Fahrzeugs; Drehpunkt `vehicleSteer(model)`. */
export function vehicleForkGeometry(model: string): BufferGeometry | null {
  const parts = VEHICLE_MODELS[model]?.forkParts?.near;
  if (!parts) return null;
  return cached(`${model}:fork`, () =>
    geometryOf(
      `${model}/fork`,
      parts.map((part) => ({ part })),
    ),
  );
}

/** Die Räder eines Fahrzeugs (leer bei Bahn, Bus, Kinderwagen). */
export function vehicleWheels(model: string): readonly WheelSpec[] {
  return VEHICLE_MODELS[model]?.wheels ?? [];
}

/** Lenkachse eines Zweirads, sonst null. */
export function vehicleSteer(model: string): SteerSpec | null {
  return VEHICLE_MODELS[model]?.steer ?? null;
}

const spinAxis = new Vector3(0, 0, 1);
const turnAxis = new Vector3(0, 1, 0);
const spinQuat = new Quaternion();
const turnQuat = new Quaternion();

/**
 * Matrix eines Rads im Modell: Radmitte, dann einschlagen (`steer`, Bogenmaß, positiv nach links, nur bei Rädern mit `steer`),
 * dann Drehung der Achse (`spin`, Bogenmaß, vorwärts rollen = negativ). Mit der Matrix des Fahrzeugs multiplizieren.
 */
export function wheelMatrix(wheel: WheelSpec, spin: number, steer: number, out: Matrix4): Matrix4 {
  spinQuat.setFromAxisAngle(spinAxis, spin);
  turnQuat.setFromAxisAngle(turnAxis, wheel.steer ? steer : 0);
  turnQuat.multiply(spinQuat);
  return out.compose(tmpPosition.set(wheel.x, wheel.y, wheel.z), turnQuat, UNIT);
}

const UNIT = new Vector3(1, 1, 1);
const tmpPosition = new Vector3();
const tmpAxis = new Vector3();

/**
 * Matrix der Lenkung eines Zweirads: Drehung um die Achse des Steuerrohrs durch den Drehpunkt (positiv nach links). Gilt für
 * Gabel, Lenker und Vorderrad zusammen; das Vorderrad dreht sich zusätzlich mit `wheelMatrix` (ohne `steer`) in dieser Lage.
 */
export function steerMatrix(spec: SteerSpec, angle: number, out: Matrix4): Matrix4 {
  tmpAxis.set(spec.axis[0], spec.axis[1], spec.axis[2]).normalize();
  turnQuat.setFromAxisAngle(tmpAxis, angle);
  tmpPosition.set(spec.pivot[0], spec.pivot[1], spec.pivot[2]);
  // Drehung um einen Punkt: p' = pivot + R (p - pivot) = R p + (pivot - R pivot)
  out.compose(tmpPosition.set(0, 0, 0), turnQuat, UNIT);
  const rotated = tmpPosition.set(spec.pivot[0], spec.pivot[1], spec.pivot[2]).applyQuaternion(turnQuat);
  out.setPosition(spec.pivot[0] - rotated.x, spec.pivot[1] - rotated.y, spec.pivot[2] - rotated.z);
  return out;
}

export function disposeVehicleGeometries(): void {
  for (const geometry of cache.values()) geometry.dispose();
  cache.clear();
}

/** Länge, Breite und Höhe eines Fahrzeugs (Meter). */
export function vehicleSize(model: string): { length: number; width: number; height: number } {
  const m = VEHICLE_MODELS[model];
  return { length: m.length ?? 4, width: m.width ?? 1.8, height: m.height ?? 1.5 };
}

/**
 * Wie weit ein Modell angehoben werden muss, damit seine Unterseite (Reifen) genau auf dem Boden liegt. Gemessen an der
 * Geometrie, nicht angenommen: Sitzt die Unterseite im Modell etwas zu tief oder zu hoch, steht das Fahrzeug trotzdem
 * richtig. Begrenzt auf −5 bis +10 cm, damit ein einzelner Ausreißer im Modell nichts verschiebt.
 */
export function restOffset(model: string): number {
  const geometry = vehicleGeometry(model, 'near');
  const low = geometry.boundingBox?.min.y ?? 0;
  return Math.max(-0.05, Math.min(0.1, -low));
}

// ------------------------------------------------------------------------------------------------ Material

/**
 * Eigenschaften je Art: Rauheit, Metall, Klarlack, Leuchten (0 keins, 1 vorn, 2 hinten, 3 Fenster, 4 Schild). Die Tabelle
 * steht im Shader; die Reihenfolge muss zu `KINDS` passen.
 */
const SURFACES: readonly [number, number, number, number][] = [
  [0.3, 0.45, 1, 0], // paint
  [LIGHT_STYLE.smooth.vehicleGlass, 0.3, 0.6, 0], // glass
  [0.92, 0, 0, 0], // rubber
  [LIGHT_STYLE.smooth.chrome, 1, 0, 0], // chrome
  [0.55, 0, 0, 0], // plastic
  [0.95, 0, 0, 0], // interior
  [0.1, 0.1, 0.5, 1], // light_front
  [0.18, 0, 0.5, 2], // light_rear
  [0.42, 0.85, 0, 0], // metal
  [0.45, 0, 0, 0], // plate
  [0.33, 0.25, 1, 0], // body
  [LIGHT_STYLE.smooth.vehicleGlass, 0.3, 0.6, 3], // window_lit
  [0.4, 0, 0, 4], // sign
];

export interface VehicleMaterial extends MeshPhysicalMaterial {
  /** 0 Tag bis 1 Nacht: Scheinwerfer, Rücklichter, Fenster der Bahn und Schilder leuchten stärker. */
  setNight(night: number): void;
  /** Lichter dauerhaft aus (parkende Autos). */
  setLightsOn(on: boolean): void;
}

/** Ein Material für alle Fahrzeuge: liest `aSurf`, `aPaint` und `aState` und setzt je Art Rauheit, Metall, Klarlack, Glühen. */
export function createVehicleMaterial(options: { lights?: boolean; cabin?: number } = {}): VehicleMaterial {
  // Stärke des Innenlichts bei Nacht. Die Bahn mit begehbarem Innenraum nimmt weniger: Dort leuchten ganze Wände und
  // Decken, und mit dem vollen Wert brannte das Bild von innen weiß aus (Rückmeldung des Spielers).
  const cabin = options.cabin ?? 1.5;
  const material = new MeshPhysicalMaterial({
    vertexColors: true,
    roughness: 0.4,
    metalness: 0.2,
    clearcoat: 1,
    clearcoatRoughness: LIGHT_STYLE.vehicle.clearcoatRoughness,
  }) as VehicleMaterial;
  const uniforms = {
    uHead: { value: 0 },
    uTail: { value: 0 },
    uCabin: { value: 0 },
    uSign: { value: 0.4 },
  };
  let night = 0;
  let lightsOn = options.lights ?? true;
  const apply = () => {
    const on = lightsOn ? 1 : 0;
    uniforms.uHead.value = on * (LIGHT_STYLE.vehicle.headBase + night * LIGHT_STYLE.vehicle.headNight);
    uniforms.uTail.value = on * (LIGHT_STYLE.vehicle.tailBase + night * LIGHT_STYLE.vehicle.tailNight);
    uniforms.uCabin.value = night * cabin;
    uniforms.uSign.value = 0.5 + night * 1.2;
  };
  material.setNight = (value: number) => {
    night = value;
    apply();
  };
  material.setLightsOn = (on: boolean) => {
    lightsOn = on;
    apply();
  };
  apply();
  const table = SURFACES.map((s) => `vec4(${s.map((v) => v.toFixed(3)).join(', ')})`).join(',\n    ');
  material.onBeforeCompile = (shader: WebGLProgramParametersWithUniforms) => {
    Object.assign(shader.uniforms, uniforms);
    shader.vertexShader = shader.vertexShader
      .replace(
        '#include <common>',
        /* glsl */ `#include <common>
        attribute vec2 aSurf;
        attribute vec3 aPaint;
        attribute vec2 aState;
        varying vec2 vSurf;
        varying vec3 vPaint;
        varying vec2 vState;`,
      )
      .replace(
        '#include <begin_vertex>',
        /* glsl */ `#include <begin_vertex>
        vSurf = aSurf;
        vPaint = aPaint;
        vState = aState;`,
      );
    shader.fragmentShader = shader.fragmentShader
      .replace(
        '#include <common>',
        /* glsl */ `#include <common>
        uniform float uHead;
        uniform float uTail;
        uniform float uCabin;
        uniform float uSign;
        const float BRAKE_GLOW = ${LIGHT_STYLE.vehicle.brake.toFixed(2)};
        varying vec2 vSurf;
        varying vec3 vPaint;
        varying vec2 vState;
        const vec4 SURF[${SURFACES.length}] = vec4[${SURFACES.length}](
    ${table});
        vec4 surfOf(float kind) { return SURF[int(kind + 0.5)]; }`,
      )
      .replace(
        '#include <color_fragment>',
        /* glsl */ `#include <color_fragment>
        float kindId = floor(vSurf.x + 0.5);
        vec4 surfaceInfo = surfOf(kindId);
        if (kindId < 0.5) diffuseColor.rgb = vPaint;
        diffuseColor.rgb *= mix(0.22, 1.0, vSurf.y);`,
      )
      .replace(
        '#include <roughnessmap_fragment>',
        /* glsl */ `#include <roughnessmap_fragment>
        roughnessFactor = surfaceInfo.x;`,
      )
      .replace(
        '#include <metalnessmap_fragment>',
        /* glsl */ `#include <metalnessmap_fragment>
        metalnessFactor = surfaceInfo.y;`,
      )
      .replace(
        '#include <lights_physical_fragment>',
        /* glsl */ `#include <lights_physical_fragment>
        #ifdef USE_CLEARCOAT
          material.clearcoat = surfaceInfo.z;
        #endif`,
      )
      .replace(
        '#include <emissivemap_fragment>',
        /* glsl */ `#include <emissivemap_fragment>
        float glowKind = surfaceInfo.w;
        float glow = 0.0;
        // vState.y: 0 Auto (vorn und hinten wie üblich), 1 Bahn fährt vorwärts (nur weiße Lichter), 2 Bahn fährt rückwärts
        // (nur rote Lichter), 3 beide Lichter aus (Führerstand in der Mitte des Zuges).
        float lampMode = floor(vState.y + 0.5);
        float headOn = (lampMode < 0.5 || (lampMode > 0.5 && lampMode < 1.5)) ? 1.0 : 0.0;
        float tailOn = (lampMode < 0.5 || (lampMode > 1.5 && lampMode < 2.5)) ? 1.0 : 0.0;
        if (glowKind > 0.5 && glowKind < 1.5) glow = uHead * headOn;
        else if (glowKind > 1.5 && glowKind < 2.5) glow = uTail * tailOn + vState.x * BRAKE_GLOW * tailOn;
        else if (glowKind > 2.5 && glowKind < 3.5) glow = uCabin;
        else if (glowKind > 3.5) glow = uSign;
        totalEmissiveRadiance += diffuseColor.rgb * glow / mix(0.22, 1.0, vSurf.y);`,
      );
  };
  material.customProgramCacheKey = () => 'vehicle-material-4';
  return material;
}

// ------------------------------------------------------------------------------------------------ Instanzen

export interface VehicleMesh extends InstancedMesh {
  paint: InstancedBufferAttribute;
  state: InstancedBufferAttribute;
}

/** Eine InstancedMesh mit Lackfarbe (`aPaint`, linear) und Zustand (`aState`: x Bremslicht) je Instanz. */
export function createVehicleMesh(geometry: BufferGeometry, material: VehicleMaterial, capacity: number): VehicleMesh {
  const mesh = new InstancedMesh(geometry, material, capacity) as unknown as VehicleMesh;
  // Eigene Attribute je Mesh, damit die Geometrie von mehreren Meshes geteilt werden kann.
  const own = new BufferGeometry();
  for (const name of Object.keys(geometry.attributes)) own.setAttribute(name, geometry.getAttribute(name));
  own.setIndex(geometry.getIndex());
  own.boundingSphere = geometry.boundingSphere;
  own.boundingBox = geometry.boundingBox;
  mesh.geometry = own;
  mesh.paint = new InstancedBufferAttribute(new Float32Array(capacity * 3).fill(1), 3);
  mesh.state = new InstancedBufferAttribute(new Float32Array(capacity * 2), 2);
  mesh.paint.setUsage(DynamicDrawUsage);
  mesh.state.setUsage(DynamicDrawUsage);
  own.setAttribute('aPaint', mesh.paint);
  own.setAttribute('aState', mesh.state);
  mesh.count = 0;
  return mesh;
}

const tint = new Color();

/** Lackfarbe der Instanz (0xRRGGBB, sRGB). */
export function setVehiclePaint(mesh: VehicleMesh, index: number, hex: number): void {
  tint.set(hex);
  mesh.paint.setXYZ(index, tint.r, tint.g, tint.b);
}

/** Lichter der Instanz: 0 Auto, 1 Bahn vorwärts (weiß), 2 Bahn rückwärts (rot), 3 beide aus. */
export function setVehicleLamps(mesh: VehicleMesh, index: number, mode: 0 | 1 | 2 | 3): void {
  mesh.state.setY(index, mode);
}

/** Bremslicht der Instanz (0 aus, 1 an). */
export function setVehicleBrake(mesh: VehicleMesh, index: number, brake: number): void {
  mesh.state.setX(index, brake);
}

export function vehicleMeshChanged(mesh: VehicleMesh): void {
  mesh.instanceMatrix.needsUpdate = true;
  mesh.paint.needsUpdate = true;
  mesh.state.needsUpdate = true;
}
