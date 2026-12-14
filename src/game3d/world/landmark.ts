// Die Severinstorburg am Chlodwigplatz, von Hand aus Grundformen gebaut: Torbau mit spitzbogiger Durchfahrt, darüber
// der Turm mit Zinnen, an der Feldseite zwei niedrigere Flankentürme. Kein Nachbau Stein für Stein, aber die
// Silhouette, an der man den Platz erkennt. Lokale Achsen: X quer zur Durchfahrt, Z entlang der Durchfahrt
// (+Z = Feldseite, also stadtauswärts), Y nach oben.

import {
  BoxGeometry,
  CylinderGeometry,
  ExtrudeGeometry,
  type Group,
  MeshBasicMaterial,
  MeshStandardMaterial,
  Shape,
} from 'three';
import type { KiezMaterials } from './materials';
import { PartBin } from './parts';

export interface GateSize {
  /** Breite quer zur Durchfahrt und Tiefe entlang der Durchfahrt. */
  width: number;
  depth: number;
  /** Rest der Stadtmauer neben dem Tor: Mitte, Maße und Drehung in lokalen Koordinaten. */
  wing?: { x: number; z: number; length: number; depth: number; height: number; rotY: number };
}

export interface Landmark {
  group: Group;
  /** Wände für die Kollision in lokalen Koordinaten [x0, z0, x1, z1] je Strecke. */
  colliders: number[][];
  /** Höhe der Turmspitze (für Strahler und Kamera). */
  height: number;
}

const ARCH_WIDTH = 4.4;
const ARCH_SPRING = 4.2;
const ARCH_TOP = 6.9;

export function buildSeverinstor(materials: KiezMaterials, size: GateSize): Landmark {
  const bin = new PartBin();
  const tuff = materials.tuff;
  // Sockel aus Basalt: dieselbe Textur, dunkler.
  const basalt = tuff.clone();
  basalt.color.setScalar(0.4);
  const dark = new MeshBasicMaterial({ color: 0x0c0b0a });
  const slit = new MeshStandardMaterial({ color: 0x15130f, roughness: 1 });
  const glow = new MeshBasicMaterial({ color: 0xffc070 });
  const slate = new MeshStandardMaterial({ color: 0x3a3f46, roughness: 0.8, flatShading: true });
  const metal = new MeshStandardMaterial({ color: 0x8a8a86, roughness: 0.6 });

  const width = Math.max(10, Math.min(15, size.width));
  const depth = Math.max(8, Math.min(13, size.depth));
  const baseHeight = 11.5;
  const towerWidth = width * 0.72;
  const towerDepth = depth * 0.8;
  const towerHeight = 15.5;

  /** Zinnenkranz: abwechselnd Zinne und Lücke auf einem Rechteck (Mitte ox/oz, gedreht um rot). */
  const battlements = (w: number, d: number, y: number, size = 0.9, height = 1.1, ox = 0, oz = 0, rot = 0) => {
    const cos = Math.cos(rot);
    const sin = Math.sin(rot);
    const place = (x: number, z: number, sx: number, sz: number) => {
      bin.add(new BoxGeometry(sx, height, sz), tuff, {
        x: ox + x * cos + z * sin,
        y: y + height / 2,
        z: oz - x * sin + z * cos,
        rotY: rot,
        uv: 'box',
      });
    };
    const countX = Math.max(2, Math.round(w / (size * 2)));
    const stepX = w / countX;
    for (let i = 0; i < countX; i++) {
      const x = -w / 2 + (i + 0.5) * stepX;
      place(x, -d / 2 + 0.25, stepX * 0.55, 0.5);
      place(x, d / 2 - 0.25, stepX * 0.55, 0.5);
    }
    const countZ = Math.max(2, Math.round(d / (size * 2)));
    const stepZ = d / countZ;
    for (let i = 0; i < countZ; i++) {
      const z = -d / 2 + (i + 0.5) * stepZ;
      place(-w / 2 + 0.25, z, 0.5, stepZ * 0.55);
      place(w / 2 - 0.25, z, 0.5, stepZ * 0.55);
    }
  };

  // Torbau mit Durchfahrt: Stirnfläche mit Spitzbogen, in die Tiefe gezogen. Der Bogen ist eine Kerbe im Umriss und
  // KEIN Loch: Ein Loch, dessen Unterkante auf der Unterkante des Umrisses liegt, gäbe der Durchfahrt einen eigenen
  // Boden (zwei deckungsgleiche Flächen in Höhe des Pflasters, das flimmerte).
  const front = new Shape();
  front.moveTo(-width / 2, 0);
  front.lineTo(-ARCH_WIDTH / 2, 0);
  front.lineTo(-ARCH_WIDTH / 2, ARCH_SPRING);
  // Spitzbogen aus wenigen geraden Stücken.
  const steps = 5;
  const rise = (t: number) => ARCH_SPRING + (ARCH_TOP - ARCH_SPRING) * Math.sin((t * Math.PI) / 2);
  for (let i = 1; i <= steps; i++)
    front.lineTo(-ARCH_WIDTH / 2 + (ARCH_WIDTH / 2) * (i / steps) ** 1.5, rise(i / steps));
  for (let i = steps - 1; i >= 0; i--)
    front.lineTo(ARCH_WIDTH / 2 - (ARCH_WIDTH / 2) * (i / steps) ** 1.5, rise(i / steps));
  front.lineTo(ARCH_WIDTH / 2, 0);
  front.lineTo(width / 2, 0);
  front.lineTo(width / 2, baseHeight);
  front.lineTo(-width / 2, baseHeight);
  front.closePath();
  // Die UVs von ExtrudeGeometry sind schon in Metern.
  bin.add(new ExtrudeGeometry(front, { depth, bevelEnabled: false, curveSegments: 1 }), tuff, { z: -depth / 2 });

  // Basaltsockel als dünne Schale um die beiden Pfeiler.
  const pier = (width - ARCH_WIDTH) / 2;
  for (const side of [-1, 1]) {
    bin.add(new BoxGeometry(pier + 0.12, 2.6, depth + 0.12), basalt, {
      x: side * (ARCH_WIDTH / 2 + pier / 2 + 0.03),
      y: 1.3,
      uv: 'box',
    });
  }
  // Gesims zwischen Torbau und Turm.
  bin.add(new BoxGeometry(width + 0.5, 0.45, depth + 0.5), basalt, { y: baseHeight + 0.22, uv: 'box' });
  battlements(width, depth, baseHeight + 0.45, 0.8, 0.9);

  // Turm.
  bin.add(new BoxGeometry(towerWidth, towerHeight, towerDepth), tuff, { y: baseHeight + towerHeight / 2, uv: 'box' });
  const top = baseHeight + towerHeight;
  bin.add(new BoxGeometry(towerWidth + 0.7, 0.5, towerDepth + 0.7), basalt, { y: top + 0.25, uv: 'box' });
  battlements(towerWidth + 0.7, towerDepth + 0.7, top + 0.5);
  // Niedriges Zeltdach hinter den Zinnen und die Fahnenstange.
  bin.add(new CylinderGeometry(0.4, towerWidth * 0.62, 2.6, 4, 1), slate, {
    y: top + 1.8,
    rotY: Math.PI / 4,
    sz: towerDepth / towerWidth,
  });
  bin.add(new CylinderGeometry(0.05, 0.05, 4, 5), metal, { y: top + 5 });

  // Flankentürme an der Feldseite: sechseckig, halb so hoch wie der Turm.
  const flankHeight = baseHeight + 5.5;
  for (const side of [-1, 1]) {
    const fx = side * (width / 2 - 0.4);
    const fz = depth / 2 - 0.3;
    bin.add(new CylinderGeometry(2.5, 2.7, flankHeight, 6, 1), tuff, {
      x: fx,
      y: flankHeight / 2,
      z: fz,
      uv: 'cylinder',
      radius: 2.6,
    });
    bin.add(new CylinderGeometry(2.78, 2.85, 2.6, 6, 1), basalt, { x: fx, y: 1.3, z: fz, uv: 'cylinder', radius: 2.8 });
    bin.add(new CylinderGeometry(2.85, 2.85, 0.4, 6, 1), basalt, {
      x: fx,
      y: flankHeight + 0.2,
      z: fz,
      uv: 'cylinder',
      radius: 2.85,
    });
    for (let i = 0; i < 6; i++) {
      const angle = (i / 6) * Math.PI * 2 + Math.PI / 6;
      bin.add(new BoxGeometry(1.1, 0.9, 0.45), tuff, {
        x: fx + Math.sin(angle) * 2.45,
        y: flankHeight + 0.85,
        z: fz + Math.cos(angle) * 2.45,
        rotY: angle,
        uv: 'box',
      });
    }
  }

  // Schießscharten und Fenster: dunkle Schlitze auf beiden Seiten, im Turm zwei warm erleuchtete.
  const slits: [number, number, boolean][] = [
    [-towerWidth * 0.26, baseHeight + 4, false],
    [towerWidth * 0.26, baseHeight + 4, false],
    [0, baseHeight + 8.5, true],
    [-towerWidth * 0.26, baseHeight + 12, false],
    [towerWidth * 0.26, baseHeight + 12, true],
    [-width * 0.32, 8.6, false],
    [width * 0.32, 8.6, false],
  ];
  for (const [x, y, lit] of slits) {
    for (const side of [-1, 1]) {
      const z = side * ((y > baseHeight ? towerDepth : depth) / 2 + 0.03);
      bin.add(new BoxGeometry(0.55, 1.5, 0.06), lit && side === -1 ? glow : slit, { x, y, z });
    }
  }
  // Decke über dem Bogen, damit man nicht in den hohlen Torbau schaut.
  bin.add(new BoxGeometry(ARCH_WIDTH + 0.2, 0.1, depth - 0.2), dark, { y: ARCH_TOP + 0.3 });

  // Kollision: zwei Pfeiler (Rechtecke) und die Flankentürme (als Quadrate).
  const colliders: number[][] = [];
  const rect = (x0: number, z0: number, x1: number, z1: number) => {
    colliders.push([x0, z0, x1, z0], [x1, z0, x1, z1], [x1, z1, x0, z1], [x0, z1, x0, z0]);
  };

  // Mauerrest: niedriger Riegel mit Zinnen.
  const wing = size.wing;
  if (wing) {
    bin.add(new BoxGeometry(wing.length, wing.height, wing.depth), tuff, {
      x: wing.x,
      y: wing.height / 2,
      z: wing.z,
      rotY: wing.rotY,
      uv: 'box',
    });
    bin.add(new BoxGeometry(wing.length + 0.1, 1.6, wing.depth + 0.1), basalt, {
      x: wing.x,
      y: 0.8,
      z: wing.z,
      rotY: wing.rotY,
      uv: 'box',
    });
    battlements(wing.length, wing.depth, wing.height, 0.8, 0.8, wing.x, wing.z, wing.rotY);
    const cos = Math.cos(wing.rotY);
    const sin = Math.sin(wing.rotY);
    const corner = (lx: number, lz: number): [number, number] => [
      wing.x + lx * cos + lz * sin,
      wing.z - lx * sin + lz * cos,
    ];
    const c = [
      corner(-wing.length / 2, -wing.depth / 2),
      corner(wing.length / 2, -wing.depth / 2),
      corner(wing.length / 2, wing.depth / 2),
      corner(-wing.length / 2, wing.depth / 2),
    ];
    for (let i = 0; i < 4; i++) colliders.push([c[i][0], c[i][1], c[(i + 1) % 4][0], c[(i + 1) % 4][1]]);
  }
  rect(-width / 2, -depth / 2, -ARCH_WIDTH / 2, depth / 2);
  rect(ARCH_WIDTH / 2, -depth / 2, width / 2, depth / 2);
  for (const side of [-1, 1]) {
    const cx = side * (width / 2 - 0.4);
    const cz = depth / 2 - 0.3;
    rect(cx - 2.4, cz - 2.4, cx + 2.4, cz + 2.4);
  }
  return { group: bin.build('severinstor'), colliders, height: top + 1.6 };
}
