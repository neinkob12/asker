// Flecken auf dem Boden: Gullys an der Bordsteinkante, Kanaldeckel auf der Fahrbahn, Laub unter den Bäumen und im
// Rinnstein, Müll vor Büdchen und Imbiss, Ölflecken. Ein Netz mit Durchsicht über dem Boden, gemalt im Flecken-Atlas.

import { BufferGeometry, Float32BufferAttribute, Mesh, MeshStandardMaterial } from 'three';
import { keyedRandom } from '../../core';
import type { PrintAtlas } from '../textures/props';
import type { ShopFront } from './buildings';
import { lineLength, pointAlong } from './geo';
import { LAYERS, layerOffset } from './layers';
import type { PropContext } from './placement';

export function buildDecals(
  ctx: PropContext,
  atlas: PrintAtlas,
  shops: readonly ShopFront[],
  trees: readonly number[],
): { mesh: Mesh; count: number } {
  const { data } = ctx;
  const position: number[] = [];
  const normal: number[] = [];
  const uv: number[] = [];
  let count = 0;
  /** Ein Fleck: Mitte, Länge (entlang angle) und Breite in Metern. */
  const decal = (id: string, x: number, y: number, angle: number, length: number, width: number) => {
    const tile = atlas.tile(id);
    const h = ctx.groundAt(x, y) + LAYERS.decal.h;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const corner = (u: number, v: number) => {
      const lx = (u - 0.5) * length;
      const ly = (v - 0.5) * width;
      return [x + lx * cos - ly * sin, h, -(y + lx * sin + ly * cos)];
    };
    const quad = [
      [0, 0],
      [1, 0],
      [1, 1],
      [0, 0],
      [1, 1],
      [0, 1],
    ];
    for (const [u, v] of quad) {
      position.push(...corner(u, v));
      normal.push(0, 1, 0);
      uv.push(tile.u0 + u * (tile.u1 - tile.u0), tile.v0 + v * (tile.v1 - tile.v0));
    }
    count++;
  };

  data.roads.forEach((road, index) => {
    if (road.class === 'footway' || road.class === 'steps' || road.class === 'cycleway' || road.class === 'rail')
      return;
    if (road.class === 'pedestrian') return;
    const total = lineLength(road.line);
    const rng = keyedRandom(`decals:${data.id}:${index}`);
    const inside = (x: number, y: number) => Math.abs(x) < data.half && Math.abs(y) < data.half;
    for (const side of [1, -1]) {
      // Gullys alle 20 bis 30 Meter an der Kante, Laub und Müll im Rinnstein.
      for (let s = 6 + rng() * 10; s < total - 4; s += 20 + rng() * 10) {
        const p = pointAlong(road.line, s);
        const off = road.width / 2 - 0.32;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        if (!inside(x, y) || ctx.blocks.find(x, y) >= 0) continue;
        ctx.furniture.add('drain', x, y, ctx.groundAt(x, y), Math.atan2(p.dy, p.dx));
      }
      for (let s = 3 + rng() * 6; s < total - 3; s += 5 + rng() * 9) {
        if (rng() > 0.45) continue;
        const p = pointAlong(road.line, s);
        const off = road.width / 2 - 0.4 - rng() * 0.2;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        if (!inside(x, y) || ctx.blocks.find(x, y) >= 0) continue;
        const roll = rng();
        const angle = Math.atan2(p.dy, p.dx) + (rng() - 0.5) * 0.3;
        if (roll < 0.7) decal(`leaves:${Math.floor(rng() * 3)}`, x, y, angle, 1.2 + rng() * 0.8, 0.5 + rng() * 0.2);
        else decal('litter', x, y, angle, 0.8, 0.4);
      }
    }
    // Kanaldeckel und Ölflecken auf der Fahrbahn.
    for (let s = 12 + rng() * 20; s < total - 8; s += 30 + rng() * 30) {
      const p = pointAlong(road.line, s);
      const off = (rng() - 0.5) * road.width * 0.4;
      const x = p.x - p.dy * off;
      const y = p.y + p.dx * off;
      if (!inside(x, y) || ctx.blocks.find(x, y) >= 0) continue;
      ctx.furniture.add('manhole', x, y, ctx.groundAt(x, y), rng() * Math.PI);
    }
    for (let s = 8 + rng() * 10; s < total - 8; s += 9 + rng() * 14) {
      if (rng() > 0.5) continue;
      const p = pointAlong(road.line, s);
      const off = (rng() < 0.5 ? 1 : -1) * road.width * (0.15 + rng() * 0.25);
      const x = p.x - p.dy * off;
      const y = p.y + p.dx * off;
      if (!inside(x, y) || ctx.blocks.find(x, y) >= 0) continue;
      const size = 0.8 + rng() * 1.2;
      decal('stain', x, y, rng() * Math.PI, size * 1.4, size);
    }
  });

  // Laub rund um die Bäume.
  for (let i = 0; i < trees.length; i += 2) {
    const rng = keyedRandom(`leafdrop:${data.id}:${i}`);
    for (let k = 0; k < 2; k++) {
      const a = rng() * Math.PI * 2;
      const d = 0.6 + rng() * 1.4;
      const x = trees[i] + Math.cos(a) * d;
      const y = trees[i + 1] + Math.sin(a) * d;
      if (ctx.buildings.find(x, y) >= 0) continue;
      decal(`leaves:${Math.floor(rng() * 3)}`, x, y, rng() * Math.PI, 1.3 + rng() * 0.6, 0.65 + rng() * 0.3);
    }
  }

  // Müll vor Büdchen und Imbiss.
  shops.forEach((front, i) => {
    if (front.shop.interior !== 'kiosk' && front.shop.interior !== 'food') return;
    const rng = keyedRandom(`shoplitter:${data.id}:${i}`);
    const f = 0.2 + rng() * 0.6;
    const x = front.ax + (front.bx - front.ax) * f + front.nx * (1.6 + rng());
    const y = front.ay + (front.by - front.ay) * f + front.ny * (1.6 + rng());
    if (ctx.buildings.find(x, y) >= 0) return;
    decal('litter', x, y, rng() * Math.PI, 0.9, 0.45);
  });

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3));
  geometry.setAttribute('normal', new Float32BufferAttribute(normal, 3));
  geometry.setAttribute('uv', new Float32BufferAttribute(uv, 2));
  geometry.computeBoundingSphere();
  const material = new MeshStandardMaterial({
    map: atlas.map,
    normalMap: atlas.normal,
    transparent: true,
    depthWrite: false,
    roughness: 0.75,
    metalness: 0.05,
    ...layerOffset(LAYERS.decal),
  });
  const mesh = new Mesh(geometry, material);
  mesh.name = 'decals';
  mesh.receiveShadow = true;
  mesh.renderOrder = 1;
  mesh.matrixAutoUpdate = false;
  return { mesh, count };
}
