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
  for (const block of data.blocks) {
    const at = pavement.at(block.ring[0], block.ring[1]);
    at.flat(block, CURB);
    const edge = curbs.at(block.ring[0], block.ring[1]);
    edge.skirt(block.ring, 0, CURB);
    if (block.holes) for (const hole of block.holes) edge.skirt(hole, 0, CURB);
  }
  addMeshes(group, pavement, materials.pavement);
  addMeshes(group, curbs, new MeshStandardMaterial({ color: 0xa3a39c, roughness: 0.9 }));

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
