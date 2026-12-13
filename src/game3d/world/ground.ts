// Der Boden des Kiezes: Asphalt als Grundfläche, darauf die Gehweg- und Platzflächen mit Bordstein, Grün,
// Fußgängerzonen als Pflaster, Mittelstreifen und Schienen der Stadtbahn.

import { Group, Mesh, MeshStandardMaterial } from 'three';
import { type AreaIndex, lineLength, pointAlong } from './geo';
import type { KiezMaterials } from './materials';
import { ChunkedBuilder, MeshBuilder } from './mesh';
import type { KiezArea, KiezData, KiezRoad } from './types';

/** Höhe des Bordsteins: Gehwege liegen so viel über der Fahrbahn. */
export const CURB = 0.14;

const MARKED: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
const RAIL_GAUGE = 1.435;

/** Breite der Bordsteine (oben sichtbar) und der Rinne davor. */
const CURB_WIDTH = 0.24;
const GUTTER_WIDTH = 0.375;

/**
 * Band entlang eines Rings, Stück für Stück je Kante: von w0 bis w1 Meter nach innen (negativ = nach außen), auf
 * Höhe h. UV: u läuft die Kante entlang, v quer dazu (Bordstein- und Rinnen-Textur liegen so immer längs).
 */
function band(builder: MeshBuilder, ring: readonly number[], w0: number, w1: number, h: number): void {
  const n = ring.length / 2;
  let run = 0;
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    const ax = ring[i * 2];
    const ay = ring[i * 2 + 1];
    const bx = ring[j * 2];
    const by = ring[j * 2 + 1];
    const len = Math.hypot(bx - ax, by - ay);
    if (len < 0.05) continue;
    const tx = (bx - ax) / len;
    const ty = (by - ay) / len;
    // Links von der Laufrichtung ist innen (Ringe laufen gegen den Uhrzeigersinn).
    const nx = -ty;
    const ny = tx;
    const base = builder.vertexCount;
    const v0 = Math.abs(w0);
    const v1 = Math.abs(w1);
    builder.vertex(ax + nx * w0, ay + ny * w0, h, 0, 0, 1, run, v0);
    builder.vertex(bx + nx * w0, by + ny * w0, h, 0, 0, 1, run + len, v0);
    builder.vertex(bx + nx * w1, by + ny * w1, h, 0, 0, 1, run + len, v1);
    builder.vertex(ax + nx * w1, ay + ny * w1, h, 0, 0, 1, run, v1);
    // Von oben gegen den Uhrzeigersinn.
    if (w1 > w0) {
      builder.triangle(base, base + 1, base + 2);
      builder.triangle(base, base + 2, base + 3);
    } else {
      builder.triangle(base, base + 2, base + 1);
      builder.triangle(base, base + 3, base + 2);
    }
    run += len;
  }
}

function addMeshes(group: Group, builder: ChunkedBuilder, material: Mesh['material'], receive = true): void {
  for (const geometry of builder.build()) {
    const mesh = new Mesh(geometry, material);
    mesh.receiveShadow = receive;
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
}

export function buildGround(data: KiezData, materials: KiezMaterials, blocks: AreaIndex<KiezArea>): Group {
  const group = new Group();
  group.name = 'ground';

  // Asphalt: eine große Fläche, etwas über den Ausschnitt hinaus (der Rand verschwindet im Dunst).
  const reach = data.half + 80;
  const asphalt = new MeshBuilder();
  asphalt.flat({ ring: [-reach, -reach, reach, -reach, reach, reach, -reach, reach] }, 0);
  const road = new Mesh(asphalt.build(), materials.asphalt);
  road.receiveShadow = true;
  road.matrixAutoUpdate = false;
  group.add(road);

  // Gehwege und Plätze mit Bordstein.
  const pavement = new ChunkedBuilder(140);
  const curbs = new ChunkedBuilder(140);
  const gutters = new ChunkedBuilder(140);
  for (const block of data.blocks) {
    const at = pavement.at(block.ring[0], block.ring[1]);
    at.flat(block, CURB);
    // Bordstein: senkrechte Kante und oben ein Streifen Stein; davor die Rinne auf dem Asphalt.
    const edge = curbs.at(block.ring[0], block.ring[1]);
    const gutter = gutters.at(block.ring[0], block.ring[1]);
    for (const ring of [block.ring, ...(block.holes ?? [])]) {
      edge.skirt(ring, 0, CURB);
      band(edge, ring, 0, CURB_WIDTH, CURB + 0.004);
      band(gutter, ring, 0, -GUTTER_WIDTH, 0.006);
    }
  }
  addMeshes(group, pavement, materials.pavement);
  addMeshes(group, curbs, materials.curb);
  addMeshes(group, gutters, materials.gutter);

  // Grün.
  const green = new ChunkedBuilder(140);
  for (const area of data.green) green.at(area.ring[0], area.ring[1]).flat(area, CURB + 0.03);
  addMeshes(group, green, materials.grass);

  // Wasser (falls im Ausschnitt): dunkle, glatte Fläche.
  if (data.water.length > 0) {
    const water = new MeshBuilder();
    for (const area of data.water) water.flat(area, 0.03);
    const mesh = new Mesh(
      water.build(),
      new MeshStandardMaterial({ color: 0x1c2a36, roughness: 0.12, metalness: 0.2 }),
    );
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }

  // Fußgängerzonen und Plätze als Pflaster über dem Gehweg.
  const cobble = new ChunkedBuilder(140);
  const markings = new MeshBuilder();
  const rails = new MeshBuilder();
  data.roads.forEach((item: KiezRoad) => {
    const line = item.line;
    if (item.class === 'pedestrian') {
      cobble.at(line[0], line[1]).ribbon(line, item.width, CURB + 0.012);
      return;
    }
    if (item.class === 'rail') {
      // Zwei Schienen, Stück für Stück auf der Höhe des Bodens darunter (Fahrbahn oder Platz).
      for (let i = 2; i < line.length; i += 2) {
        const piece = [line[i - 2], line[i - 1], line[i], line[i + 1]];
        const mx = (piece[0] + piece[2]) / 2;
        const my = (piece[1] + piece[3]) / 2;
        const h = (blocks.find(mx, my) >= 0 ? CURB : 0) + 0.02;
        rails.ribbon(piece, 0.07, h, RAIL_GAUGE / 2);
        rails.ribbon(piece, 0.07, h, -RAIL_GAUGE / 2);
      }
      return;
    }
    if (MARKED.has(item.class) && !item.oneway && item.width >= 6.5) {
      // Mittelstreifen: drei Meter Strich, sechs Meter Lücke.
      const total = lineLength(line);
      for (let s = 4; s + 3 < total - 4; s += 9) {
        const a = pointAlong(line, s);
        const b = pointAlong(line, s + 3);
        markings.ribbon([a.x, a.y, b.x, b.y], 0.12, 0.012);
      }
    }
  });
  addMeshes(group, cobble, materials.cobble);
  if (!markings.empty) {
    const mesh = new Mesh(markings.build(), materials.marking);
    mesh.matrixAutoUpdate = false;
    mesh.receiveShadow = true;
    group.add(mesh);
  }
  if (!rails.empty) {
    const mesh = new Mesh(rails.build(), materials.rail);
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
  }
  return group;
}
