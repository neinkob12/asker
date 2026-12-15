// Welt ohne Browser (nur für Tests und Proben): ersetzt die 2D-Leinwand durch eine Attrappe, die nichts zeichnet, und
// baut Häuser, Straßenmöbel und Läden so wie `buildKiez`, aber ohne Renderer und Himmel; der Boden wird nur als Plan gebaut (`buildGround`) und füllt das Höhenfeld (`GroundField`). Damit lässt sich die
// Kollision der echten Welt (Zugang zu den Ladentüren) prüfen, ohne Chromium zu starten.

import type { DynamicColliders } from '../../engine/colliders';
import { type BuildingsResult, buildBuildings } from '../buildings';
import { AreaIndex, ringArea, type Segment, type SegmentGrid } from '../geo';
import { buildGround, type GroundResult } from '../ground';
import { createInteriors, type Interiors } from '../interiors/layer';
import { solidsOf } from '../kiez';
import { createMaterials, type KiezMaterials } from '../materials';
import { buildProps, type PropsResult } from '../props';
import { GroundField } from '../raised';
import { applyTrackBeds } from '../trackbed';
import type { KiezArea, KiezBuilding, KiezData } from '../types';

/** Eine Leinwand, die alles annimmt und nichts malt (Bilddaten sind leer). */
function fakeContext(canvas: { width: number; height: number }): CanvasRenderingContext2D {
  const gradient = { addColorStop: () => {} };
  const state: Record<string, unknown> = {};
  return new Proxy(state, {
    get(target, key) {
      if (key in target) return target[key as string];
      if (key === 'canvas') return canvas;
      if (key === 'createImageData' || key === 'getImageData') {
        return (a: number, b: number, c?: number, d?: number) => {
          const w = key === 'getImageData' ? (c ?? 1) : a;
          const h = key === 'getImageData' ? (d ?? 1) : b;
          return { width: w, height: h, data: new Uint8ClampedArray(Math.max(1, w * h * 4)) };
        };
      }
      if (key === 'createLinearGradient' || key === 'createRadialGradient') return () => gradient;
      if (key === 'createPattern') return () => ({ setTransform: () => {} });
      if (key === 'measureText') return () => ({ width: 10 });
      return () => {};
    },
    set(target, key, value) {
      target[key as string] = value;
      return true;
    },
  }) as unknown as CanvasRenderingContext2D;
}

/** Legt `document.createElement('canvas')` und `ImageData` an, falls es keinen Browser gibt. */
export function installCanvasStub(): void {
  const g = globalThis as unknown as Record<string, unknown>;
  if (g.document) return;
  g.DOMMatrix = class {};
  g.ImageData = class {
    constructor(
      public data: Uint8ClampedArray,
      public width: number,
      public height: number,
    ) {}
  };
  g.document = {
    createElement: () => {
      const canvas = { width: 1, height: 1, getContext: () => null as unknown };
      const context = fakeContext(canvas);
      canvas.getContext = () => context;
      return canvas;
    },
  };
}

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

export interface HeadlessWorld {
  data: KiezData;
  materials: KiezMaterials;
  buildings: BuildingsResult;
  props: PropsResult;
  interiors: Interiors;
  collision: SegmentGrid;
  solids: DynamicColliders;
  groundAt(x: number, y: number): number;
  /** Das Höhenfeld hinter `groundAt` (wie im echten Kiez: Grundhöhe, Rampen, Rasen, Beete, Baumscheiben). */
  ground: GroundField;
  /** Was der Boden an Plänen liefert (Übergänge, Absenkungen, Erhöhungen); die Netze selbst sind nicht für den Browser. */
  groundPlan: GroundResult;
}

/**
 * Baut die festen Teile des Kiezes ohne Browser. `shops` wie bei `buildKiez` (feste Läden); die Kacheln der Häuser
 * werden nicht gebaut, die Pläne und die Kollision stehen aber vollständig da. `doorZones: false` lässt die freien
 * Streifen vor den Ladentüren weg (der Stand vor der Regel, zum Vergleichen).
 */
export function buildHeadlessWorld(
  source: KiezData,
  shops?: readonly { at: readonly [number, number]; shop: string }[],
  options: { doorZones?: boolean } = {},
): HeadlessWorld {
  installCanvasStub();
  const data: KiezData = applyTrackBeds({
    ...source,
    buildings: source.buildings.map(normalize),
    blocks: source.blocks.map(normalize),
    green: source.green.map(normalize),
    water: source.water.map(normalize),
  });
  const materials = createMaterials('medium');
  const blocks = new AreaIndex(data.blocks, 24);
  const gateIndex = data.buildings.findIndex((building) => building.name === 'Severinstorburg');
  const skip = new Set<number>(gateIndex >= 0 ? [gateIndex] : []);
  const lookup = new AreaIndex(data.buildings);
  const forced: Record<number, string> = {};
  for (const entry of shops ?? []) {
    const index = lookup.find(entry.at[0], entry.at[1]);
    if (index >= 0) forced[index] = entry.shop;
  }
  const buildings = buildBuildings(data, materials, { skip, shops: forced });
  const collision = buildings.walls;
  const props = buildProps(
    data,
    materials,
    buildings.index,
    blocks,
    collision,
    buildings.shops,
    buildings.doors,
    options.doorZones === false ? [] : buildings.interiors,
  );
  props.colliders.forEach(([ax, ay, bx, by, top], i) => {
    const segment: Segment = { ax, ay, bx, by, ref: -1, kind: props.colliderKinds[i] || undefined };
    if (top !== undefined) segment.top = top;
    collision.add(segment);
  });
  const interiors = createInteriors(buildings.interiors, collision, materials);
  // Das Höhenfeld wie in `buildKiez` (der Boden wird gebaut, um seine Pläne zu bekommen, und nicht gezeigt).
  const groundPlan = buildGround(data, materials, blocks);
  const ground = new GroundField(blocks, data.green);
  for (const raised of groundPlan.raised) ground.add(raised);
  for (const raised of props.raised) ground.add(raised);
  ground.attachCollision(collision);
  return {
    data,
    materials,
    buildings,
    props,
    interiors,
    collision,
    solids: solidsOf(props.solids),
    groundAt: (x, y) => ground.heightAt(x, y),
    ground,
    groundPlan,
  };
}
