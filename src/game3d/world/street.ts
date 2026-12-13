// Straßenmöbel und Kleinkram, der eine Straße belebt: Mülltonnen an den Haustüren, Papierkörbe, Altglascontainer,
// Fahrräder an Laternen und Bügeln, E-Roller (auch umgefallen), Poller, Litfaßsäulen, Außengastro mit Lichterketten,
// Auslagen der Büdchen, Bänke, Wartehäuschen an den Gleisen, Verkehrsschilder und Ampelmasten (nur der Mast, die
// Lichter schaltet später das Spiel). Alles glatte Grundformen, einmal als Vorlage gebaut und dann nur kopiert;
// fest gewürfelt aus Schlüsseln (gleicher Kiez = gleiche Straße).

import {
  type BufferGeometry,
  CircleGeometry,
  ConeGeometry,
  CylinderGeometry,
  LatheGeometry,
  PlaneGeometry,
  SphereGeometry,
  TorusGeometry,
  Vector2,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import type { PrintAtlas } from '../textures/props';
import type { DoorSpot, ShopFront } from './buildings';
import { lineLength, pointAlong } from './geo';
import { CURB } from './ground';
import {
  boxCollider,
  limb,
  onSidewalk,
  type PropContext,
  place,
  postCollider,
  printUv,
  roundedBox,
  type Template,
  TemplateBuilder,
} from './placement';

/** Ein Ampelmast: Lage des Mastes und die Richtung, in die die Lichter zeigen (für das Spiel, das sie schaltet). */
export interface SignalSpot {
  x: number;
  y: number;
  /** Richtung der Lichter (Winkel in Daten-Koordinaten, zur ankommenden Fahrbahn). */
  heading: number;
  /** Höhe der Mitte des roten, gelben und grünen Lichts über dem Boden. */
  lights: [number, number, number];
}

export interface StreetResult {
  signals: SignalSpot[];
  counts: Record<string, number>;
}

const MAJOR: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
const RESIDENTIAL: ReadonlySet<string> = new Set(['residential', 'living_street']);
const TRIM = 0x1a1b1d;
const POLE = 0x5c6066;

const box = (w: number, h: number, d: number, x: number, y: number, z: number): BufferGeometry => {
  const geometry = roundedBox(w, h, d, Math.min(w, h, d) * 0.18, 1, 1);
  geometry.translate(x, y, z);
  return geometry;
};
const cyl = (r0: number, r1: number, h: number, x: number, y: number, z: number, seg = 12): BufferGeometry => {
  const geometry = new CylinderGeometry(r1, r0, h, seg, 1);
  geometry.translate(x, y + h / 2, z);
  return geometry;
};
const v = (x: number, y: number, z: number) => new Vector3(x, y, z);

// ------------------------------------------------------------------------------------------------ Vorlagen

/** Mülltonne (240 Liter) auf zwei Rädern, Vorderseite +X. Lack = Farbe der Tonne. */
function wheelieBin(): Template {
  const t = new TemplateBuilder();
  const body = roundedBox(0.72, 0.95, 0.58, 0.06, 1, 2);
  // Nach unten schmaler.
  const p = body.getAttribute('position');
  for (let i = 0; i < p.count; i++) {
    const k = 0.92 + ((p.getY(i) + 0.475) / 0.95) * 0.08;
    p.setX(i, p.getX(i) * k);
    p.setZ(i, p.getZ(i) * k);
  }
  body.translate(0, 0.52, 0);
  t.add('solid', body, undefined, { paint: true, crease: Math.PI / 4 });
  t.add('solid', box(0.8, 0.06, 0.62, 0.02, 1.03, 0), undefined, { paint: true });
  t.add('solid', box(0.06, 0.05, 0.5, -0.4, 0.98, 0), TRIM);
  for (const side of [1, -1]) {
    const wheel = new CylinderGeometry(0.1, 0.1, 0.05, 8, 1);
    wheel.rotateX(Math.PI / 2);
    wheel.translate(-0.34, 0.1, side * 0.27);
    t.add('solid', wheel, TRIM);
  }
  return t.build();
}

/** Papierkorb an einem Pfosten. */
function litterBin(): Template {
  const t = new TemplateBuilder();
  t.add('metal', cyl(0.035, 0.035, 1.0, 0, 0, -0.26, 8), POLE);
  t.add('solid', cyl(0.22, 0.24, 0.62, 0, 0.3, 0, 16), 0x505458, { crease: Math.PI / 4 });
  t.add('solid', cyl(0.245, 0.245, 0.05, 0, 0.88, 0, 16), 0xd2691e);
  t.add('solid', cyl(0.2, 0.2, 0.01, 0, 0.93, 0, 16), 0x0c0c0c);
  return t.build();
}

/** Altglascontainer, rund und hoch, mit Einwurf oben. Lack = Farbe (weiß, grün, braun). */
function glassContainer(): Template {
  const t = new TemplateBuilder();
  const body = roundedBox(1.3, 1.55, 1.3, 0.3, 3);
  body.translate(0, 0.9, 0);
  t.add('solid', body, undefined, { paint: true, crease: Math.PI / 4 });
  const neck = new CylinderGeometry(0.22, 0.32, 0.22, 16, 1);
  neck.translate(0, 1.78, 0);
  t.add('solid', neck, undefined, { paint: true, crease: Math.PI / 4 });
  t.add('solid', cyl(0.14, 0.14, 0.02, 0, 1.885, 0, 16), 0x0a0a0a);
  const hook = new TorusGeometry(0.1, 0.025, 6, 12);
  hook.translate(0, 2.0, 0);
  t.add('metal', hook, 0x8a8e94);
  for (const [x, z] of [
    [0.5, 0.5],
    [-0.5, 0.5],
    [0.5, -0.5],
    [-0.5, -0.5],
  ]) {
    t.add('solid', cyl(0.05, 0.05, 0.14, x, 0, z, 6), TRIM);
  }
  return t.build();
}

/** Fahrrad, Vorderrad bei +X. Lack = Rahmenfarbe. */
function bicycle(): Template {
  const t = new TemplateBuilder();
  const r = 0.34;
  for (const x of [0.52, -0.52]) {
    const tire = new TorusGeometry(r, 0.02, 5, 18);
    tire.translate(x, r, 0);
    t.add('solid', tire, 0x0e0e0e);
    const rim = new TorusGeometry(r - 0.03, 0.008, 3, 16);
    rim.translate(x, r, 0);
    t.add('metal', rim, 0xb0b4b8);
    t.add('metal', limb(v(x, r, -0.02), v(x, r, 0.02), 0.025, 0.025, 6, true), 0x808488);
  }
  const bb = v(0.02, 0.3, 0);
  const seat = v(-0.16, 0.86, 0);
  const head = v(0.42, 0.9, 0);
  const tube = (a: Vector3, b: Vector3, rr = 0.016) =>
    t.add('metal', limb(a, b, rr, rr, 6), undefined, { paint: true });
  tube(bb, seat);
  tube(bb, head);
  tube(seat.clone().add(v(0.02, -0.06, 0)), head.clone().add(v(0, -0.06, 0)));
  tube(bb, v(-0.52, r, 0.04), 0.012);
  tube(bb, v(-0.52, r, -0.04), 0.012);
  tube(seat, v(-0.52, r, 0.04), 0.011);
  tube(seat, v(-0.52, r, -0.04), 0.011);
  tube(head, v(0.52, r, 0), 0.016);
  t.add('metal', limb(head, v(0.38, 1.02, 0), 0.014, 0.014, 6), 0x707478);
  t.add('metal', limb(v(0.38, 1.02, -0.27), v(0.38, 1.02, 0.27), 0.012, 0.012, 6), 0x707478);
  for (const side of [1, -1])
    t.add('solid', limb(v(0.38, 1.02, side * 0.2), v(0.38, 1.02, side * 0.28), 0.02, 0.02, 6, true), TRIM);
  t.add('metal', limb(seat, v(-0.18, 0.94, 0), 0.012, 0.012, 6), 0x707478);
  const saddle = roundedBox(0.26, 0.05, 0.12, 0.02, 1);
  saddle.translate(-0.19, 0.97, 0);
  t.add('solid', saddle, 0x161616);
  // Schutzblech hinten und Gepäckträger.
  t.add('metal', limb(v(-0.3, 0.72, 0), v(-0.7, 0.66, 0), 0.03, 0.03, 4), 0x2a2a2a);
  return t.build();
}

/** E-Roller, Vorderrad bei +X. Lack = Farbe des Verleihs (erfunden). */
function scooter(): Template {
  const t = new TemplateBuilder();
  const deck = roundedBox(0.8, 0.07, 0.17, 0.03, 1);
  deck.translate(0, 0.13, 0);
  t.add('solid', deck, undefined, { paint: true });
  for (const x of [0.42, -0.42]) {
    const wheel = new CylinderGeometry(0.1, 0.1, 0.05, 14, 1);
    wheel.rotateX(Math.PI / 2);
    wheel.translate(x, 0.1, 0);
    t.add('solid', wheel, 0x111111);
  }
  t.add('solid', limb(v(0.42, 0.12, 0), v(0.36, 1.08, 0), 0.025, 0.022, 8), undefined, { paint: true });
  t.add('metal', limb(v(0.36, 1.08, -0.24), v(0.36, 1.08, 0.24), 0.014, 0.014, 6), 0x2a2a2a);
  t.add('solid', box(0.1, 0.05, 0.1, 0.38, 1.0, 0), 0x202020);
  t.add('solid', limb(v(-0.4, 0.2, 0), v(-0.48, 0.22, 0), 0.06, 0.06, 8), undefined, { paint: true });
  return t.build();
}

/** Poller, schwarz mit hellem Ring. */
function bollard(): Template {
  const t = new TemplateBuilder();
  t.add('solid', cyl(0.085, 0.08, 0.86, 0, 0, 0, 12), 0x2a2c2e, { crease: Math.PI / 4 });
  const top = new SphereGeometry(0.08, 12, 4, 0, Math.PI * 2, 0, Math.PI / 2);
  top.translate(0, 0.86, 0);
  t.add('solid', top, 0x2a2c2e, { crease: Math.PI / 3 });
  t.add('solid', cyl(0.087, 0.087, 0.06, 0, 0.66, 0, 12), 0xd8d8d0);
  return t.build();
}

/** Litfaßsäule: Sockel, rundum Plakate, Kuppel mit Spitze. */
function advertisingColumn(prints: PrintAtlas): Template {
  const t = new TemplateBuilder();
  t.add('solid', cyl(0.78, 0.72, 0.3, 0, 0, 0, 24), 0x2a3a2a, { crease: Math.PI / 4 });
  const side = new CylinderGeometry(0.68, 0.68, 2.4, 32, 1, true);
  side.translate(0, 0.3 + 1.2, 0);
  t.add('print', printUv(side, prints.tile('litfass')), 0xffffff, { crease: Math.PI / 3 });
  t.add('solid', cyl(0.74, 0.74, 0.1, 0, 2.7, 0, 24), 0x2a3a2a, { crease: Math.PI / 4 });
  const dome = new LatheGeometry(
    [
      new Vector2(0.001, 0.62),
      new Vector2(0.2, 0.58),
      new Vector2(0.45, 0.45),
      new Vector2(0.66, 0.18),
      new Vector2(0.74, 0),
    ],
    24,
  );
  dome.translate(0, 2.8, 0);
  t.add('solid', dome, 0x2a3a2a, { crease: Math.PI / 3 });
  t.add('metal', limb(v(0, 3.4, 0), v(0, 3.75, 0), 0.05, 0.005, 8), 0x7a6a3a);
  return t.build();
}

/** Bistrotisch mit zwei Stühlen, Tisch in der Mitte, Stühle bei ±X. */
function bistroSet(): Template {
  const t = new TemplateBuilder();
  t.add('solid', cyl(0.3, 0.3, 0.03, 0, 0.73, 0, 20), 0xd8d4cc, { crease: Math.PI / 4 });
  t.add('metal', cyl(0.025, 0.025, 0.72, 0, 0.01, 0, 8), 0x3a3a3a);
  t.add('metal', cyl(0.22, 0.22, 0.02, 0, 0, 0, 16), 0x3a3a3a);
  for (const side of [1, -1]) {
    const cx = side * 0.55;
    t.add('solid', box(0.42, 0.04, 0.42, cx, 0.45, 0), 0x6a4a30);
    for (const [lx, lz] of [
      [0.18, 0.18],
      [-0.18, 0.18],
      [0.18, -0.18],
      [-0.18, -0.18],
    ]) {
      t.add('metal', limb(v(cx + lx, 0, lz), v(cx + lx * 0.95, 0.44, lz * 0.95), 0.012, 0.012, 5), 0x2a2a2a);
    }
    // Lehne außen.
    const bx = cx + side * 0.2;
    t.add('metal', limb(v(bx, 0.45, 0.18), v(bx + side * 0.04, 0.86, 0.18), 0.012, 0.012, 5), 0x2a2a2a);
    t.add('metal', limb(v(bx, 0.45, -0.18), v(bx + side * 0.04, 0.86, -0.18), 0.012, 0.012, 5), 0x2a2a2a);
    t.add('solid', box(0.03, 0.2, 0.4, bx + side * 0.035, 0.74, 0), 0x6a4a30);
  }
  return t.build();
}

/** Sonnenschirm mit Fuß (Lack = Stoff). */
function parasol(): Template {
  const t = new TemplateBuilder();
  t.add('solid', cyl(0.25, 0.25, 0.08, 0, 0, 0, 16), 0x3a3a3a);
  t.add('metal', cyl(0.025, 0.025, 2.3, 0, 0.08, 0, 8), 0xd8d4cc);
  const canopy = new ConeGeometry(1.25, 0.45, 8, 1, true);
  canopy.translate(0, 2.25, 0);
  t.add('solid', canopy, undefined, { paint: true });
  const under = new ConeGeometry(1.24, 0.44, 8, 1, true);
  under.rotateX(Math.PI);
  under.translate(0, 2.25, 0);
  // Unterseite: die Kegelfläche von innen, damit der Stoff von unten sichtbar bleibt.
  const p = under.getAttribute('position');
  for (let i = 0; i < p.count; i++) p.setY(i, 2.25 * 2 - p.getY(i) - 0.005);
  t.add('solid', under, undefined, { paint: true });
  return t.build();
}

/** Bank mit Holzlatten auf Metallfüßen, Sitzfläche entlang X, Lehne bei -Z. */
function bench(): Template {
  const t = new TemplateBuilder();
  for (let i = 0; i < 3; i++) t.add('solid', box(1.8, 0.035, 0.11, 0, 0.44, 0.1 - i * 0.13), 0x7a5634);
  for (let i = 0; i < 2; i++) t.add('solid', box(1.8, 0.1, 0.03, 0, 0.62 + i * 0.16, -0.24 - i * 0.03), 0x7a5634);
  for (const x of [0.75, -0.75]) {
    t.add('metal', limb(v(x, 0, 0.16), v(x, 0.42, 0.12), 0.022, 0.022, 6), 0x2e3236);
    t.add('metal', limb(v(x, 0, -0.18), v(x, 0.86, -0.28), 0.022, 0.022, 6), 0x2e3236);
    t.add('metal', limb(v(x, 0.42, 0.16), v(x, 0.42, -0.22), 0.018, 0.018, 6), 0x2e3236);
  }
  return t.build();
}

/** Fahrradbügel (Bogen aus Rohr). */
function bikeStand(): Template {
  const t = new TemplateBuilder();
  const arc = new TorusGeometry(0.4, 0.024, 6, 14, Math.PI);
  arc.translate(0, 0.45, 0);
  t.add('metal', arc, 0x8a8e94);
  for (const x of [0.4, -0.4]) t.add('metal', cyl(0.024, 0.024, 0.45, x, 0, 0, 6), 0x8a8e94);
  return t.build();
}

/** Wartehäuschen der Stadtbahn: Rückwand und Seiten aus Glas, Dach, Werbevitrine, Bank. Vorderseite +Z. */
function tramShelter(prints: PrintAtlas, ad: number): Template {
  const t = new TemplateBuilder();
  const w = 4.2;
  const d = 1.5;
  const h = 2.4;
  for (const x of [w / 2, -w / 2, w / 2 - 1.3]) {
    t.add('metal', cyl(0.04, 0.04, h, x, 0, -d / 2, 8), 0x6a7076);
    if (x !== w / 2 - 1.3) t.add('metal', cyl(0.04, 0.04, h, x, 0, d / 2 - 0.2, 8), 0x6a7076);
  }
  const back = new PlaneGeometry(w - 1.3, h - 0.3);
  back.translate(-0.65, h / 2 + 0.05, -d / 2);
  t.add('glass', back, 0x24323a);
  const backB = back.clone();
  backB.rotateY(Math.PI);
  backB.translate(-1.3, 0, -d);
  t.add('glass', backB, 0x24323a);
  for (const x of [-w / 2]) {
    const side = new PlaneGeometry(d - 0.3, h - 0.3);
    side.rotateY(Math.PI / 2);
    side.translate(x, h / 2 + 0.05, -0.15);
    t.add('glass', side, 0x24323a);
    const sideB = side.clone();
    sideB.rotateY(Math.PI);
    sideB.translate(2 * x, 0, -0.3);
    t.add('glass', sideB, 0x24323a);
  }
  // Werbevitrine: leuchtet nachts.
  const vitrine = box(1.3, 2.0, 0.16, w / 2 - 0.65, 1.15, -d / 2);
  t.add('solid', vitrine, 0x3a3e44);
  for (const z of [0.085, -0.085]) {
    const face = new PlaneGeometry(1.15, 1.75);
    if (z < 0) face.rotateY(Math.PI);
    face.translate(w / 2 - 0.65, 1.15, -d / 2 + z);
    t.add('print', printUv(face, prints.tile(`ad:${ad}`)), 0xffffff);
  }
  // Dach.
  const roof = roundedBox(w + 0.3, 0.12, d + 0.2, 0.05, 1);
  roof.translate(0, h + 0.06, 0);
  t.add('solid', roof, 0x4a5056);
  const roofGlass = new PlaneGeometry(w + 0.1, d);
  roofGlass.rotateX(-Math.PI / 2);
  roofGlass.translate(0, h - 0.002, 0);
  t.add('glow', roofGlass, 0xd8e0e8);
  // Bank an der Rückwand.
  t.add('solid', box(2.2, 0.05, 0.36, -0.7, 0.46, -d / 2 + 0.3), 0x8a9096);
  for (const x of [0.25, -1.65]) t.add('metal', cyl(0.03, 0.03, 0.45, x, 0, -d / 2 + 0.3, 6), 0x6a7076);
  return t.build();
}

/** Haltestellenschild: Mast mit grünem H-Schild und Fahrplan. */
function stopSign(prints: PrintAtlas): Template {
  const t = new TemplateBuilder();
  t.add('metal', cyl(0.04, 0.04, 2.9, 0, 0, 0, 8), POLE);
  for (const back of [false, true]) {
    const disc = new CircleGeometry(0.25, 24);
    if (back) disc.rotateY(Math.PI);
    disc.translate(0, 2.65, back ? -0.03 : 0.03);
    t.add('print', printUv(disc, prints.tile('sign:stop')), 0xffffff);
  }
  t.add(
    'solid',
    cyl(0.255, 0.255, 0.05, 0, 0, 0, 24)
      .rotateX(Math.PI / 2)
      .translate(0, 2.65, 0.03),
    0xd8d8d0,
  );
  const table = new PlaneGeometry(0.4, 0.56);
  table.translate(0, 1.5, 0.045);
  t.add('print', printUv(table, prints.tile('timetable')), 0xffffff);
  t.add('solid', box(0.46, 0.62, 0.05, 0, 1.5, 0.015), 0x2a2e34);
  return t.build();
}

/** Verkehrsschild am Mast (Vorderseite +Z). round: rundes Schild, sonst eckig mit Seitenverhältnis. */
function roadSign(prints: PrintAtlas, id: string, shape: 'round' | 'square' | 'wide' | 'triangle'): Template {
  const t = new TemplateBuilder();
  t.add('metal', cyl(0.035, 0.035, 2.75, 0, 0, 0, 8), 0x9a9ea4);
  const y = 2.4;
  let front: BufferGeometry;
  if (shape === 'round') front = new CircleGeometry(0.3, 28);
  else if (shape === 'wide') front = new PlaneGeometry(0.8, 0.3);
  else front = new PlaneGeometry(0.6, 0.6);
  front.translate(0, y, 0.045);
  t.add('print', printUv(front, prints.tile(id)), 0xffffff);
  const backing =
    shape === 'round'
      ? new CylinderGeometry(0.3, 0.3, 0.02, 28, 1).rotateX(Math.PI / 2)
      : shape === 'wide'
        ? roundedBox(0.8, 0.3, 0.02, 0.02, 1)
        : roundedBox(0.6, 0.6, 0.02, 0.03, 1);
  if (shape === 'triangle') {
    // Dreieck: Rückseite als flaches Prisma.
    backing.dispose();
    const tri = new CylinderGeometry(0.34, 0.34, 0.02, 3, 1);
    tri.rotateX(Math.PI / 2);
    tri.translate(0, y + 0.07, 0.03);
    t.add('solid', tri, 0x8a8e94);
  } else {
    backing.translate(0, y, 0.03);
    t.add('solid', backing, 0x8a8e94);
  }
  // Schellen am Mast.
  t.add('metal', cyl(0.045, 0.045, 0.04, 0, y + 0.15, 0, 8), 0x7a7e84);
  t.add('metal', cyl(0.045, 0.045, 0.04, 0, y - 0.19, 0, 8), 0x7a7e84);
  return t.build();
}

/** Ampelmast mit Gehäuse (drei dunkle Linsen) zur Fahrbahn (+Z) und einem kleinen Fußgängerlicht. */
function signalPole(): Template {
  const t = new TemplateBuilder();
  t.add('metal', cyl(0.07, 0.065, 3.3, 0, 0, 0, 12), 0x6a6e74);
  t.add('solid', cyl(0.12, 0.12, 0.2, 0, 0, 0, 12), 0x3a3c40);
  const housing = roundedBox(0.3, 0.92, 0.22, 0.05, 2);
  housing.translate(0, 2.75, 0.17);
  t.add('solid', housing, 0x1a1c1e, { crease: Math.PI / 4 });
  const lenses = [0x3a0c0a, 0x3a2a0a, 0x0a2a16];
  lenses.forEach((color, i) => {
    const lens = new CircleGeometry(0.095, 20);
    lens.translate(0, 3.03 - i * 0.28, 0.285);
    t.add('glass', lens, color);
    // Schute über jedem Licht.
    const visor = new CylinderGeometry(0.11, 0.11, 0.14, 12, 1, true, -Math.PI / 2, Math.PI);
    visor.rotateX(Math.PI / 2);
    visor.translate(0, 3.03 - i * 0.28, 0.35);
    t.add('solid', visor, 0x1a1c1e);
  });
  // Fußgängerlicht seitlich, Anforderungstaster.
  const walk = roundedBox(0.22, 0.46, 0.16, 0.03, 1);
  walk.translate(0.17, 2.05, 0);
  walk.rotateY(Math.PI / 2);
  t.add('solid', walk, 0x1a1c1e);
  t.add('solid', box(0.12, 0.2, 0.08, 0, 1.05, 0.1), 0xd8b020);
  return t.build();
}

/** Getränkekisten, gestapelt (Lack = Farbe der Kiste), die oberste zeigt Flaschen. */
function crateStack(prints: PrintAtlas, layers: number): Template {
  const t = new TemplateBuilder();
  for (let i = 0; i < layers; i++) {
    t.add('solid', box(0.4, 0.3, 0.3, 0, 0.15 + i * 0.305, 0), undefined, { paint: true });
  }
  const top = new PlaneGeometry(0.38, 0.28);
  top.rotateX(-Math.PI / 2);
  top.translate(0, layers * 0.305 + 0.002, 0);
  t.add('print', printUv(top, prints.tile('crate')), 0xffffff);
  return t.build();
}

/** Zeitungsständer: Metallgestell mit schrägem Fach. Vorderseite +Z. */
function newsRack(prints: PrintAtlas): Template {
  const t = new TemplateBuilder();
  for (const x of [0.45, -0.45]) {
    t.add('metal', limb(v(x, 0, -0.15), v(x, 1.0, -0.05), 0.012, 0.012, 5), 0x6a6e74);
    t.add('metal', limb(v(x, 0, 0.2), v(x, 0.5, 0.15), 0.012, 0.012, 5), 0x6a6e74);
  }
  const shelf = new PlaneGeometry(0.9, 0.5);
  shelf.rotateX(-0.9);
  shelf.translate(0, 0.72, 0.05);
  t.add('print', printUv(shelf, prints.tile('papers')), 0xffffff);
  const back = roundedBox(0.92, 0.52, 0.02, 0.01, 1);
  back.rotateX(-0.9);
  back.translate(0, 0.715, 0.04);
  t.add('solid', back, 0x3a3e44);
  return t.build();
}

/** Aufsteller (Kundenstopper), zwei Tafeln als Dach. Vorderseite +Z. */
function aFrame(prints: PrintAtlas, id: string): Template {
  const t = new TemplateBuilder();
  for (const side of [1, -1]) {
    const board = roundedBox(0.62, 0.86, 0.025, 0.01, 1);
    board.translate(0, 0.43, 0);
    board.rotateX(side * -0.18);
    board.translate(0, 0, side * 0.09);
    t.add('solid', board, 0x5a3e28);
    const face = new PlaneGeometry(0.54, 0.74);
    if (side < 0) face.rotateY(Math.PI);
    face.translate(0, 0.44, side * 0.0135);
    face.rotateX(side * -0.18);
    face.translate(0, 0, side * 0.09);
    t.add('print', printUv(face, prints.tile(id)), 0xffffff);
  }
  return t.build();
}

/** Blumenkübel aus Beton mit Grün. */
function planter(): Template {
  const t = new TemplateBuilder();
  t.add('solid', cyl(0.42, 0.48, 0.5, 0, 0, 0, 16), 0x9a968c, { crease: Math.PI / 4 });
  const bush = new SphereGeometry(0.42, 10, 6);
  bush.scale(1, 0.7, 1);
  bush.translate(0, 0.6, 0);
  t.add('solid', bush, 0x3a5a30);
  return t.build();
}

// ------------------------------------------------------------------------------------------------ Aufbau

/** Farben der Tonnen: Restmüll (grau), Papier (blau), Bio (braun), Wertstoff (gelb). */
const BIN_COLORS = [0x3a3e42, 0x3a3e42, 0x1e4a8a, 0x5a3a24, 0xd0a820];
const BIKE_COLORS = [0x1a1a1a, 0x2a4a7a, 0x8a1a1a, 0xd8d8d0, 0x2a5a3a, 0x6a6e74, 0xb08a30, 0x3a2a4a];
const SCOOTER_COLORS = [0x6ab83a, 0x2aa89a, 0xe05a8a, 0xe8a020];
const CRATE_COLORS = [0x2a5a2a, 0xc0281f, 0x1e4a8a, 0xd8b030, 0x3a3a3a];
const PARASOL_COLORS = [0xe8e0cc, 0xc0281f, 0x2a4a3a, 0xe8e0cc];

export interface StreetInput {
  doors: readonly DoorSpot[];
  shops: readonly ShopFront[];
  /** Stellen der Laternen [x, y, …]. */
  lamps: readonly number[];
  prints: PrintAtlas;
}

export function buildStreet(ctx: PropContext, input: StreetInput): StreetResult {
  const { data, occupied } = ctx;
  const { prints } = input;
  const counts: Record<string, number> = {};
  const count = (key: string) => {
    counts[key] = (counts[key] ?? 0) + 1;
  };
  const T = {
    bin: wheelieBin(),
    litter: litterBin(),
    glass: glassContainer(),
    bike: bicycle(),
    scooter: scooter(),
    bollard: bollard(),
    column: advertisingColumn(prints),
    bistro: bistroSet(),
    parasol: parasol(),
    bench: bench(),
    stand: bikeStand(),
    stop: stopSign(prints),
    signal: signalPole(),
    news: newsRack(prints),
    chalk: aFrame(prints, 'chalk'),
    standee: aFrame(prints, 'standee'),
    menu: aFrame(prints, 'menu'),
    planter: planter(),
    crates: [crateStack(prints, 1), crateStack(prints, 2), crateStack(prints, 3)],
    signs: {
      '30': roadSign(prints, 'sign:30', 'round'),
      noparking: roadSign(prints, 'sign:noparking', 'round'),
      yield: roadSign(prints, 'sign:yield', 'triangle'),
      oneway: roadSign(prints, 'sign:oneway', 'wide'),
      crossing: roadSign(prints, 'sign:crossing', 'square'),
    },
  };
  const ground = (x: number, y: number) => ctx.groundAt(x, y);
  /** Lage neben einer Fassade: s längs (t), out nach außen (n). */
  const along = (x: number, y: number, tx: number, ty: number, nx: number, ny: number, s: number, out: number) => ({
    x: x + tx * s + nx * out,
    y: y + ty * s + ny * out,
  });
  /** Winkel in der Szene, damit lokal +X in Daten-Richtung (dx, dy) zeigt. */
  const headingOf = (dx: number, dy: number) => Math.atan2(dy, dx);
  /** Winkel, damit lokal +Z in Daten-Richtung (dx, dy) zeigt. */
  const facing = (dx: number, dy: number) => Math.atan2(dy, dx) + Math.PI / 2;

  // ---------------------------------------------------------------------------------- an den Haustüren
  input.doors.forEach((door, i) => {
    const rng = keyedRandom(`door:${data.id}:${i}`);
    const tx = -door.ny;
    const ty = door.nx;
    if (rng() < 0.32) {
      // Zwei bis vier Tonnen neben der Tür, an der Wand aufgereiht, Deckel zur Straße.
      const n = 2 + Math.floor(rng() * 2.4);
      const dir = rng() < 0.5 ? 1 : -1;
      for (let k = 0; k < n; k++) {
        const p = along(door.x, door.y, tx, ty, door.nx, door.ny, dir * (1.1 + k * 0.66), -0.15 + rng() * 0.08);
        if (!onSidewalk(ctx, p.x, p.y, 0.2) || !occupied.free(p.x, p.y, 0.3)) break;
        const heading = headingOf(door.nx, door.ny) + (rng() - 0.5) * 0.25;
        place(ctx, T.bin, p.x, p.y, ground(p.x, p.y), heading, BIN_COLORS[Math.floor(rng() * BIN_COLORS.length)]);
        occupied.take(p.x, p.y, 0.35);
        boxCollider(ctx, p.x, p.y, heading, 0.36, 0.3);
        count('bins');
      }
    }
    if (rng() < 0.22) {
      // Fahrrad an der Hauswand, längs der Fassade.
      const p = along(door.x, door.y, tx, ty, door.nx, door.ny, (rng() < 0.5 ? -1 : 1) * (2.2 + rng()), -0.05);
      if (onSidewalk(ctx, p.x, p.y, 0.15) && occupied.free(p.x, p.y, 0.6)) {
        const heading = headingOf(tx, ty) + (rng() < 0.5 ? 0 : Math.PI);
        place(ctx, T.bike, p.x, p.y, ground(p.x, p.y), heading, BIKE_COLORS[Math.floor(rng() * BIKE_COLORS.length)], {
          rotX: (heading > 0 ? 1 : -1) * 0.12,
        });
        occupied.take(p.x, p.y, 0.6);
        count('bikes');
      }
    }
  });

  // --------------------------------------------------------------------------------- an den Laternen
  for (let i = 0; i < input.lamps.length; i += 2) {
    const x = input.lamps[i];
    const y = input.lamps[i + 1];
    const rng = keyedRandom(`lampside:${data.id}:${i}`);
    const near = ctx.roadGrid.nearest(x, y, 12);
    if (!near) continue;
    const s = near.segment;
    const len = Math.hypot(s.bx - s.ax, s.by - s.ay) || 1;
    const tx = (s.bx - s.ax) / len;
    const ty = (s.by - s.ay) / len;
    const roll = rng();
    if (roll < 0.3) {
      // Fahrrad angeschlossen, an den Mast gelehnt.
      const p = { x: x + tx * 0.45, y: y + ty * 0.45 };
      if (occupied.free(p.x, p.y, 0.5) && onSidewalk(ctx, p.x, p.y, 0.3, 0.2)) {
        const heading = headingOf(tx, ty);
        place(ctx, T.bike, p.x, p.y, ground(p.x, p.y), heading, BIKE_COLORS[Math.floor(rng() * BIKE_COLORS.length)], {
          rotX: 0.1,
        });
        occupied.take(p.x, p.y, 0.5);
        count('bikes');
      }
    } else if (roll < 0.55) {
      const p = { x: x - tx * 1.6, y: y - ty * 1.6 };
      if (occupied.free(p.x, p.y, 0.4) && onSidewalk(ctx, p.x, p.y, 0.4, 0.2)) {
        const n = ctx.roadGrid.nearest(p.x, p.y, 12);
        const away = n
          ? Math.atan2(
              p.y - (n.segment.ay + (n.segment.by - n.segment.ay) * n.t),
              p.x - (n.segment.ax + (n.segment.bx - n.segment.ax) * n.t),
            )
          : 0;
        place(ctx, T.litter, p.x, p.y, ground(p.x, p.y), away + Math.PI / 2);
        occupied.take(p.x, p.y, 0.4);
        postCollider(ctx, p.x, p.y, 0.25);
        count('litter');
      }
    }
  }

  // ------------------------------------------------------------- an den Fahrbahnen: Gehweg-Streifen
  /** Punkt auf dem Gehweg neben einer Straße: s längs, off von der Bordsteinkante nach außen, side ±1. */
  const curbside = (line: readonly number[], width: number, s: number, side: number, off: number) => {
    const p = pointAlong(line, s);
    const d = width / 2 + off;
    return {
      x: p.x - p.dy * d * side,
      y: p.y + p.dx * d * side,
      dx: p.dx,
      dy: p.dy,
      nx: -p.dy * side,
      ny: p.dx * side,
    };
  };
  const signals: SignalSpot[] = [];
  data.roads.forEach((road, index) => {
    if (road.class === 'footway' || road.class === 'steps' || road.class === 'cycleway' || road.class === 'rail')
      return;
    if (road.class === 'service') return;
    const total = lineLength(road.line);
    const rng = keyedRandom(`street:${data.id}:${index}`);
    const pedestrian = road.class === 'pedestrian';
    for (const side of [1, -1]) {
      // Schilder am Anfang der Straße, rechts in Fahrtrichtung.
      if (!pedestrian && total > 30) {
        for (const end of [0, 1]) {
          const s = end === 0 ? 7 : total - 7;
          // Ampel an großen Kreuzungen (rechts für den Verkehr, der auf die Kreuzung zufährt), sonst ein Schild
          // (rechts für den Verkehr, der von der Kreuzung in die Straße einbiegt).
          const endPoint = pointAlong(road.line, end === 0 ? 0.5 : total - 0.5);
          const other = ctx.roadGrid.nearest(endPoint.x, endPoint.y, 3, index);
          const crossing = !!other && MAJOR.has(data.roads[other.segment.ref].class) && MAJOR.has(road.class);
          const wanted = (end === 0 ? -1 : 1) * (crossing ? -1 : 1);
          if (side !== wanted) continue;
          const p = curbside(road.line, road.width, s, side, 0.45);
          if (!onSidewalk(ctx, p.x, p.y, 0.4, 0.2) || !occupied.free(p.x, p.y, 1.2)) continue;
          // Richtung, in die das Schild bzw. die Ampel schaut: dem Verkehr entgegen.
          const toward = (end === 0 ? -1 : 1) * (crossing ? -1 : 1);
          const heading = facing(p.dx * toward, p.dy * toward);
          if (crossing) {
            place(ctx, T.signal, p.x, p.y, ground(p.x, p.y), heading);
            const h = ground(p.x, p.y);
            signals.push({
              x: p.x,
              y: p.y,
              heading: Math.atan2(p.dy * toward, p.dx * toward),
              lights: [h + 3.03, h + 2.75, h + 2.47],
            });
            postCollider(ctx, p.x, p.y, 0.15);
            occupied.take(p.x, p.y, 1.2);
            count('signals');
            continue;
          }
          let sign: keyof typeof T.signs | null = null;
          if (road.oneway && end === 0) sign = 'oneway';
          else if (RESIDENTIAL.has(road.class) && other && MAJOR.has(data.roads[other.segment.ref].class))
            sign = rng() < 0.5 ? 'yield' : '30';
          else if (RESIDENTIAL.has(road.class) && rng() < 0.5) sign = '30';
          else if (rng() < 0.3) sign = 'noparking';
          else if (rng() < 0.15) sign = 'crossing';
          if (!sign) continue;
          place(ctx, T.signs[sign], p.x, p.y, ground(p.x, p.y), heading);
          postCollider(ctx, p.x, p.y, 0.1);
          occupied.take(p.x, p.y, 1.0);
          count('signs');
        }
      }
      // Entlang der Straße: Fahrradbügel, Roller, Poller, Kübel, Bänke (in Fußgängerzonen).
      for (let s = 10 + rng() * 14; s < total - 10; s += 12 + rng() * 22) {
        const roll = rng();
        if (pedestrian) {
          const p = curbside(road.line, 0, s, side, road.width / 2 - 1.2);
          if (!onSidewalk(ctx, p.x, p.y, 1.0, -10) || !occupied.free(p.x, p.y, 1.2)) continue;
          if (roll < 0.45) {
            place(ctx, T.bench, p.x, p.y, ground(p.x, p.y), facing(-p.nx, -p.ny));
            boxCollider(ctx, p.x, p.y, headingOf(p.dx, p.dy), 0.9, 0.3);
            count('benches');
          } else if (roll < 0.75) {
            place(ctx, T.planter, p.x, p.y, ground(p.x, p.y), 0);
            postCollider(ctx, p.x, p.y, 0.45);
            count('planters');
          } else {
            place(ctx, T.stand, p.x, p.y, ground(p.x, p.y), headingOf(p.nx, p.ny));
            count('stands');
          }
          occupied.take(p.x, p.y, 1.2);
          continue;
        }
        const p = curbside(road.line, road.width, s, side, 0.55);
        if (!onSidewalk(ctx, p.x, p.y, 0.8, 0.3)) continue;
        if (roll < 0.16) {
          // Bügel quer zur Straße, zwei bis vier, ein paar Räder daran.
          const n = 2 + Math.floor(rng() * 3);
          for (let k = 0; k < n; k++) {
            const q = { x: p.x + p.dx * k * 1.0, y: p.y + p.dy * k * 1.0 };
            if (!onSidewalk(ctx, q.x, q.y, 0.8, 0.3) || !occupied.free(q.x, q.y, 0.45)) break;
            place(ctx, T.stand, q.x, q.y, ground(q.x, q.y), headingOf(p.nx, p.ny));
            if (rng() < 0.55) {
              place(
                ctx,
                T.bike,
                q.x + p.dx * 0.12,
                q.y + p.dy * 0.12,
                ground(q.x, q.y),
                headingOf(p.nx, p.ny) + (rng() < 0.5 ? Math.PI : 0),
                BIKE_COLORS[Math.floor(rng() * BIKE_COLORS.length)],
              );
              count('bikes');
            }
            occupied.take(q.x, q.y, 0.45);
            postCollider(ctx, q.x, q.y, 0.4);
            count('stands');
          }
        } else if (roll < 0.3) {
          if (!occupied.free(p.x, p.y, 0.6)) continue;
          // E-Roller: meist ordentlich, manchmal umgefallen.
          const fallen = rng() < 0.3;
          const heading = headingOf(p.dx, p.dy) + (rng() - 0.5) * (fallen ? 2 : 0.6);
          place(
            ctx,
            T.scooter,
            p.x,
            p.y,
            ground(p.x, p.y) + (fallen ? 0.1 : 0),
            heading,
            SCOOTER_COLORS[Math.floor(rng() * SCOOTER_COLORS.length)],
            {
              rotX: fallen ? Math.PI / 2 - 0.08 : 0.08,
            },
          );
          occupied.take(p.x, p.y, 0.6);
          count('scooters');
        } else if (roll < 0.4 && MAJOR.has(road.class)) {
          // Poller an der Bordsteinkante, drei bis fünf.
          const n = 3 + Math.floor(rng() * 3);
          const q0 = curbside(road.line, road.width, s, side, 0.3);
          for (let k = 0; k < n; k++) {
            const q = { x: q0.x + q0.dx * k * 1.6, y: q0.y + q0.dy * k * 1.6 };
            if (!onSidewalk(ctx, q.x, q.y, 0.6, 0.1) || !occupied.free(q.x, q.y, 0.3)) break;
            place(ctx, T.bollard, q.x, q.y, ground(q.x, q.y), 0);
            occupied.take(q.x, q.y, 0.3);
            postCollider(ctx, q.x, q.y, 0.09);
            count('bollards');
          }
        }
      }
    }
  });

  // ------------------------------------------------------------- vor den Läden: Gastro und Auslagen
  input.shops.forEach((front, i) => {
    const rng = keyedRandom(`shopfront:${data.id}:${i}`);
    const len = Math.hypot(front.bx - front.ax, front.by - front.ay);
    const tx = (front.bx - front.ax) / len;
    const ty = (front.by - front.ay) / len;
    const { shop } = front;
    const at = (s: number, out: number) => along(front.ax, front.ay, tx, ty, front.nx, front.ny, s, out);
    const gastro = shop.interior === 'food' || shop.interior === 'pub' || shop.id === 'cafe' || shop.id === 'eis';
    if (gastro) {
      // Tische vor der Scheibe, je drei Meter einer, Schirme bei Cafés und Eis.
      const umbrellas = shop.id === 'cafe' || shop.id === 'eis' || (shop.interior === 'food' && rng() < 0.4);
      for (let s = 1.2; s < len - 0.8; s += 2.2) {
        const p = at(s, 1.3);
        if (!onSidewalk(ctx, p.x, p.y, 0.3, 0.9) || !occupied.free(p.x, p.y, 0.8)) continue;
        place(ctx, T.bistro, p.x, p.y, ground(p.x, p.y), headingOf(tx, ty) + (rng() - 0.5) * 0.3);
        postCollider(ctx, p.x, p.y, 0.35);
        occupied.take(p.x, p.y, 0.8);
        count('tables');
        if (umbrellas && s + 2.2 < len) {
          const u = at(s + 1.1, 1.4);
          if (onSidewalk(ctx, u.x, u.y, 0.3, 0.5)) {
            place(ctx, T.parasol, u.x, u.y, ground(u.x, u.y), rng(), PARASOL_COLORS[i % PARASOL_COLORS.length]);
            postCollider(ctx, u.x, u.y, 0.05);
          }
        }
      }
      // Lichterkette über der Scheibe, in Bögen zwischen Haken.
      if (shop.night && (shop.interior === 'pub' || shop.id === 'cafe' || rng() < 0.5)) {
        const h0 = CURB + 3.05;
        const hooks = Math.max(2, Math.round(len / 1.6));
        let prev: Vector3 | null = null;
        for (let k = 0; k <= hooks * 6; k++) {
          const f = k / (hooks * 6);
          const local = (f * hooks) % 1;
          const sag = Math.sin(local * Math.PI) * 0.28;
          const p = at(0.1 + f * (len - 0.2), 0.25);
          const point = new Vector3(p.x, h0 - sag, -p.y);
          if (prev) ctx.bins.solid.add(limb(prev, point, 0.006, 0.006, 3), ctx.materials.props, { color: 0x101010 });
          if (k % 2 === 1) {
            ctx.bins.glow.add(new SphereGeometry(0.035, 6, 4), ctx.materials.glowProps, {
              x: point.x,
              y: point.y - 0.03,
              z: point.z,
              color: 0xffcf86,
            });
          }
          prev = point;
        }
        count('lightStrings');
      }
      const board = at(len - 0.4, 0.7);
      if (onSidewalk(ctx, board.x, board.y, 0.3, 0.6) && occupied.free(board.x, board.y, 0.4)) {
        place(
          ctx,
          shop.interior === 'pub' ? T.chalk : T.menu,
          board.x,
          board.y,
          ground(board.x, board.y),
          facing(-tx, -ty) + 0.3,
        );
        occupied.take(board.x, board.y, 0.4);
        count('boards');
      }
    }
    if (shop.interior === 'kiosk') {
      // Auslage: Kisten an der Scheibe, Zeitungsständer, Aufsteller.
      for (let s = 0.4; s < Math.min(len, 3.2); s += 0.45) {
        const p = at(s, 0.3);
        if (!onSidewalk(ctx, p.x, p.y, 0.1, 0.8)) continue;
        if (rng() < 0.25) continue;
        place(
          ctx,
          T.crates[Math.floor(rng() * 3)],
          p.x,
          p.y,
          ground(p.x, p.y),
          headingOf(tx, ty) + (rng() - 0.5) * 0.15,
          CRATE_COLORS[Math.floor(rng() * CRATE_COLORS.length)],
        );
        occupied.take(p.x, p.y, 0.25);
      }
      ctx.colliders.push([
        at(0.2, 0.55).x,
        at(0.2, 0.55).y,
        at(Math.min(len, 3.2), 0.55).x,
        at(Math.min(len, 3.2), 0.55).y,
      ]);
      const n = at(len - 1.0, 0.45);
      if (onSidewalk(ctx, n.x, n.y, 0.1, 0.8) && occupied.free(n.x, n.y, 0.5)) {
        place(ctx, T.news, n.x, n.y, ground(n.x, n.y), facing(front.nx, front.ny));
        occupied.take(n.x, n.y, 0.5);
        boxCollider(ctx, n.x, n.y, headingOf(tx, ty), 0.45, 0.2);
      }
      const a = at(len + 0.3, 1.2);
      if (onSidewalk(ctx, a.x, a.y, 0.2, 0.6) && occupied.free(a.x, a.y, 0.4)) {
        place(ctx, T.standee, a.x, a.y, ground(a.x, a.y), facing(front.nx, front.ny) - 0.4);
        occupied.take(a.x, a.y, 0.4);
      }
      count('kioskDisplays');
    }
  });

  // ------------------------------------------------------- freie Flächen: Litfaßsäulen, Altglas, Bänke
  /** Stellen mit viel Platz: nicht nah an Wand oder Fahrbahn. Gesucht im Raster, sortiert nach Nähe zur Mitte. */
  const open: { x: number; y: number }[] = [];
  for (let y = -data.half + 6; y < data.half - 6; y += 3) {
    for (let x = -data.half + 6; x < data.half - 6; x += 3) {
      if (onSidewalk(ctx, x, y, 3.2, 2.0)) open.push({ x, y });
    }
  }
  open.sort((a, b) => Math.hypot(a.x, a.y) - Math.hypot(b.x, b.y));
  let columns = 0;
  let glassSites = 0;
  let plazaBenches = 0;
  for (const spot of open) {
    if (columns < 3 && occupied.free(spot.x, spot.y, 12)) {
      place(ctx, T.column, spot.x, spot.y, ground(spot.x, spot.y), keyedRandom(`column:${spot.x}:${spot.y}`)() * 6);
      for (let k = 0; k < 8; k++) {
        const a = (k / 8) * Math.PI * 2;
        const b = ((k + 1) / 8) * Math.PI * 2;
        ctx.colliders.push([
          spot.x + Math.cos(a) * 0.75,
          spot.y + Math.sin(a) * 0.75,
          spot.x + Math.cos(b) * 0.75,
          spot.y + Math.sin(b) * 0.75,
        ]);
      }
      occupied.take(spot.x, spot.y, 2.5);
      columns++;
      count('columns');
      continue;
    }
    if (glassSites < 1 && columns >= 1 && occupied.free(spot.x, spot.y, 4)) {
      const near = ctx.roadGrid.nearest(spot.x, spot.y, 20);
      const dir = near ? Math.atan2(near.segment.by - near.segment.ay, near.segment.bx - near.segment.ax) : 0;
      [0xd8d8d0, 0x2a6a3a, 0x6a4a2a].forEach((color, k) => {
        const x = spot.x + Math.cos(dir) * (k - 1) * 1.45;
        const y = spot.y + Math.sin(dir) * (k - 1) * 1.45;
        place(ctx, T.glass, x, y, ground(x, y), dir, color);
        boxCollider(ctx, x, y, dir, 0.66, 0.66);
      });
      occupied.take(spot.x, spot.y, 3);
      glassSites++;
      count('glassContainers');
      continue;
    }
    // Bänke auf dem Platz, mit Blick zur Mitte des Kiezes.
    if (plazaBenches < 10 && occupied.free(spot.x, spot.y, 7)) {
      place(ctx, T.bench, spot.x, spot.y, ground(spot.x, spot.y), facing(-spot.x, -spot.y));
      boxCollider(ctx, spot.x, spot.y, facing(-spot.x, -spot.y), 0.9, 0.3);
      occupied.take(spot.x, spot.y, 1.2);
      plazaBenches++;
      count('benches');
    }
  }

  // ------------------------------------------------------------------- Wartehäuschen an den Gleisen
  const railStops: { x: number; y: number }[] = [];
  data.roads.forEach((road, index) => {
    if (road.class !== 'rail') return;
    const total = lineLength(road.line);
    const candidates: { s: number; d: number }[] = [];
    for (let s = 10; s < total - 10; s += 4) {
      const p = pointAlong(road.line, s);
      candidates.push({ s, d: Math.hypot(p.x, p.y) });
    }
    candidates.sort((a, b) => a.d - b.d);
    for (const side of [1, -1]) {
      for (const c of candidates.slice(0, 40)) {
        const p = pointAlong(road.line, c.s);
        const off = 3.4;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        if (railStops.some((stop) => Math.hypot(stop.x - x, stop.y - y) < 30)) continue;
        if (!onSidewalk(ctx, x, y, 1.6, -10)) continue;
        // Alle vier Ecken auf dem Gehweg.
        const nx = -p.dy * side;
        const ny = p.dx * side;
        const corners = [
          [2.2, 0.6],
          [-2.2, 0.6],
          [2.2, -0.9],
          [-2.2, -0.9],
        ].every(([a, b]) => onSidewalk(ctx, x + p.dx * a + nx * b, y + p.dy * a + ny * b, 0.3, -10));
        if (!corners || !occupied.free(x, y, 2.4)) continue;
        // Vorderseite zum Gleis.
        const heading = facing(-nx, -ny);
        place(ctx, tramShelter(prints, railStops.length % 4), x, y, ground(x, y), heading);
        const sx = x + p.dx * 3.0 - nx * 0.3;
        const sy = y + p.dy * 3.0 - ny * 0.3;
        place(ctx, T.stop, sx, sy, ground(sx, sy), heading);
        boxCollider(ctx, x + nx * 0.75, y + ny * 0.75, Math.atan2(p.dy, p.dx), 2.1, 0.05);
        postCollider(ctx, sx, sy, 0.08);
        occupied.take(x, y, 2.6);
        railStops.push({ x, y });
        count('tramShelters');
        // Bank und Papierkorb daneben.
        const b = { x: x - p.dx * 3.6, y: y - p.dy * 3.6 };
        if (onSidewalk(ctx, b.x, b.y, 0.6, -10) && occupied.free(b.x, b.y, 1)) {
          place(ctx, T.bench, b.x, b.y, ground(b.x, b.y), heading);
          occupied.take(b.x, b.y, 1);
          count('benches');
        }
        break;
      }
    }
    void index;
  });
  return { signals, counts };
}
