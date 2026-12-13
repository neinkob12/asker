// Sammelt Bauteile aus Grundformen (Quader, Zylinder …) und verschmilzt sie je Material zu einer Geometrie: Ein
// Wahrzeichen oder alle Laternen des Kiezes sind dann ein einziger Draw Call. Koordinaten hier sind die der Szene
// (X Osten, Y oben, Z Süden).

import {
  type BufferGeometry,
  Euler,
  Float32BufferAttribute,
  Group,
  type Material,
  Matrix4,
  Mesh,
  Quaternion,
  Vector3,
} from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

export interface PartOptions {
  x?: number;
  y?: number;
  z?: number;
  rotX?: number;
  rotY?: number;
  rotZ?: number;
  sx?: number;
  sy?: number;
  sz?: number;
  /**
   * UVs in Metern, damit sich wiederholende Texturen überall gleich groß sind: 'box' legt sie je Seite aus der Lage
   * der Ecken, 'cylinder' wickelt sie um die Hochachse (radius = Radius des Zylinders).
   */
  uv?: 'box' | 'cylinder';
  radius?: number;
  /** Farbe für alle Ecken (für Materialien mit vertexColors). */
  color?: number;
}

function boxUv(geometry: BufferGeometry): void {
  const position = geometry.getAttribute('position');
  const normal = geometry.getAttribute('normal');
  const uv: number[] = [];
  for (let i = 0; i < position.count; i++) {
    const ax = Math.abs(normal.getX(i));
    const ay = Math.abs(normal.getY(i));
    const az = Math.abs(normal.getZ(i));
    if (ay >= ax && ay >= az) uv.push(position.getX(i), position.getZ(i));
    else if (ax >= az) uv.push(position.getZ(i), position.getY(i));
    else uv.push(position.getX(i), position.getY(i));
  }
  geometry.setAttribute('uv', new Float32BufferAttribute(uv, 2));
}

function cylinderUv(geometry: BufferGeometry, radius: number): void {
  const position = geometry.getAttribute('position');
  const normal = geometry.getAttribute('normal');
  const old = geometry.getAttribute('uv');
  const uv: number[] = [];
  for (let i = 0; i < position.count; i++) {
    if (Math.abs(normal.getY(i)) > 0.7) uv.push(position.getX(i), position.getZ(i));
    else uv.push(old.getX(i) * Math.PI * 2 * radius, position.getY(i));
  }
  geometry.setAttribute('uv', new Float32BufferAttribute(uv, 2));
}

export class PartBin {
  private readonly lists = new Map<Material, Map<string, BufferGeometry[]>>();

  /**
   * chunk: Kantenlänge der Kacheln in Metern, nach denen die Teile getrennt werden (dann lässt die Grafikkarte Kacheln
   * außerhalb des Blicks weg). Ohne Angabe wird alles je Material zu einem Netz.
   */
  constructor(private readonly chunk = 0) {}

  /** Nimmt eine frische Geometrie (sie wird verändert und gehört danach dem Sammler). */
  add(source: BufferGeometry, material: Material, options: PartOptions = {}): void {
    let geometry = source;
    if (options.sx !== undefined || options.sy !== undefined || options.sz !== undefined) {
      geometry.scale(options.sx ?? 1, options.sy ?? 1, options.sz ?? 1);
    }
    // UVs vor dem Drehen und Verschieben: Das Muster wandert mit dem Bauteil.
    if (options.uv === 'box') boxUv(geometry);
    else if (options.uv === 'cylinder') cylinderUv(geometry, options.radius ?? 1);
    const matrix = new Matrix4().compose(
      new Vector3(options.x ?? 0, options.y ?? 0, options.z ?? 0),
      new Quaternion().setFromEuler(new Euler(options.rotX ?? 0, options.rotY ?? 0, options.rotZ ?? 0, 'YXZ')),
      new Vector3(1, 1, 1),
    );
    geometry.applyMatrix4(matrix);
    if (geometry.index) {
      const flat = geometry.toNonIndexed();
      geometry.dispose();
      geometry = flat;
    }
    if (options.color !== undefined) {
      const count = geometry.getAttribute('position').count;
      const colors = new Float32Array(count * 3);
      const r = ((options.color >> 16) & 255) / 255;
      const g = ((options.color >> 8) & 255) / 255;
      const b = (options.color & 255) / 255;
      for (let i = 0; i < count; i++) {
        // Farben stehen in sRGB, die Grafikkarte rechnet linear.
        colors[i * 3] = r ** 2.2;
        colors[i * 3 + 1] = g ** 2.2;
        colors[i * 3 + 2] = b ** 2.2;
      }
      geometry.setAttribute('color', new Float32BufferAttribute(colors, 3));
    }
    const key =
      this.chunk > 0 ? `${Math.floor((options.x ?? 0) / this.chunk)}:${Math.floor((options.z ?? 0) / this.chunk)}` : '';
    let byChunk = this.lists.get(material);
    if (!byChunk) {
      byChunk = new Map();
      this.lists.set(material, byChunk);
    }
    const list = byChunk.get(key);
    if (list) list.push(geometry);
    else byChunk.set(key, [geometry]);
  }

  get empty(): boolean {
    return this.lists.size === 0;
  }

  /** Verschmilzt alles zu einem Mesh je Material. */
  build(name: string, shadows = true): Group {
    const group = new Group();
    group.name = name;
    for (const [material, byChunk] of this.lists) {
      for (const list of byChunk.values()) {
        const merged = mergeGeometries(list, false);
        for (const geometry of list) geometry.dispose();
        if (!merged) continue;
        merged.computeBoundingSphere();
        const mesh = new Mesh(merged, material);
        mesh.castShadow = shadows;
        mesh.receiveShadow = shadows;
        mesh.matrixAutoUpdate = false;
        group.add(mesh);
      }
    }
    this.lists.clear();
    return group;
  }
}
