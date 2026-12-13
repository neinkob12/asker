// Parkende Autos: glatte Karosserien aus einem Seitenprofil (mit Radkästen, abgerundeten Kanten und weichen
// Normalen), Scheiben, Säulen, Räder mit Felgen, Spiegel, Lichter und Nummernschild. Jedes Modell wird einmal gebaut
// und dann nur noch kopiert; Lack und Lage würfelt ein Schlüssel aus der Straße.

import { BoxGeometry, CylinderGeometry, ExtrudeGeometry, Shape, SphereGeometry } from 'three';
import { keyedRandom } from '../../core';
import { lineLength, pointAlong } from './geo';
import { boxCollider, type PropContext, place, type Template, TemplateBuilder } from './placement';
import type { KiezRoad } from './types';

const PARKING_CLASSES: ReadonlySet<string> = new Set(['secondary', 'tertiary', 'residential', 'living_street']);

/** Lacke: viel Grau, Schwarz, Weiß und Silber wie in jeder deutschen Straße, dazu ein paar Farben. */
const PAINTS = [
  0xb9bcc0, 0x1d1f23, 0xe6e6e2, 0x24344e, 0x7a1f1f, 0x565a60, 0x2f4a3a, 0x8a8f96, 0xc7b68a, 0x3a3f46, 0x15171a,
  0xd8d8d4, 0x5a2430, 0x2a5a8a,
];

interface CarModel {
  id: string;
  length: number;
  width: number;
  /** Höhe der Gürtellinie (Unterkante der Seitenscheiben). */
  belt: number;
  /** Dachhöhe. */
  roof: number;
  /** Unterkante der Windschutzscheibe, vom Bug gemessen (Anteil der Länge). */
  windBase: number;
  /** Wie weit die Windschutzscheibe nach hinten läuft (Meter). */
  windRun: number;
  /** Ende des Dachs vom Heck gemessen (Anteil der Länge). */
  roofEnd: number;
  /** Wie weit die Heckscheibe nach hinten läuft (Meter). */
  rearRun: number;
  wheel: number;
  /** Radstand als Anteil der Länge. */
  base: number;
  /** Höhe der Front über dem Boden, wo die Haube beginnt. */
  nose: number;
  /** Wie häufig (Gewicht). */
  weight: number;
}

const MODELS: readonly CarModel[] = [
  {
    id: 'klein',
    length: 3.8,
    width: 1.7,
    belt: 0.92,
    roof: 1.48,
    windBase: 0.3,
    windRun: 0.62,
    roofEnd: 0.08,
    rearRun: 0.18,
    wheel: 0.3,
    base: 0.64,
    nose: 0.78,
    weight: 4,
  },
  {
    id: 'kombi',
    length: 4.65,
    width: 1.8,
    belt: 0.95,
    roof: 1.47,
    windBase: 0.3,
    windRun: 0.72,
    roofEnd: 0.05,
    rearRun: 0.14,
    wheel: 0.32,
    base: 0.6,
    nose: 0.74,
    weight: 4,
  },
  {
    id: 'limousine',
    length: 4.75,
    width: 1.82,
    belt: 0.93,
    roof: 1.43,
    windBase: 0.32,
    windRun: 0.8,
    roofEnd: 0.3,
    rearRun: 0.62,
    wheel: 0.32,
    base: 0.6,
    nose: 0.72,
    weight: 3,
  },
  {
    id: 'suv',
    length: 4.5,
    width: 1.86,
    belt: 1.1,
    roof: 1.66,
    windBase: 0.28,
    windRun: 0.62,
    roofEnd: 0.07,
    rearRun: 0.16,
    wheel: 0.36,
    base: 0.6,
    nose: 0.95,
    weight: 2,
  },
  {
    id: 'transporter',
    length: 5.2,
    width: 1.98,
    belt: 1.22,
    roof: 2.05,
    windBase: 0.16,
    windRun: 0.38,
    roofEnd: 0.02,
    rearRun: 0.02,
    wheel: 0.34,
    base: 0.62,
    nose: 1.05,
    weight: 1,
  },
];

const CLEARANCE = 0.16;
const TRIM = 0x18191b;
const GLASS = 0x141b22;

/** Seitenprofil der Karosserie bis zur Gürtellinie, mit Radkästen. */
function bodyShape(m: CarModel): Shape {
  const L = m.length / 2;
  const r = m.wheel;
  const arch = r + 0.07;
  const xf = (m.base * m.length) / 2;
  const xr = -xf;
  const c = CLEARANCE;
  const s = new Shape();
  s.moveTo(-L + 0.18, c);
  s.lineTo(xr - arch, c);
  s.absarc(xr, r, arch, Math.PI, 0, true);
  s.lineTo(xf - arch, c);
  s.absarc(xf, r, arch, Math.PI, 0, true);
  s.lineTo(L - 0.2, c);
  // Bug: rund nach oben, dann die Haube.
  s.quadraticCurveTo(L + 0.02, c + 0.02, L, c + 0.3);
  s.lineTo(L - 0.03, m.nose - 0.08);
  s.quadraticCurveTo(L - 0.06, m.nose, L - 0.3, m.nose + 0.02);
  const windX = L - m.windBase * m.length;
  s.quadraticCurveTo(windX + 0.4, m.belt - 0.02, windX, m.belt);
  // Gürtellinie nach hinten, Heck rund nach unten.
  s.lineTo(-L + 0.22, m.belt - 0.02);
  s.quadraticCurveTo(-L - 0.01, m.belt - 0.04, -L, m.belt - 0.25);
  s.lineTo(-L + 0.01, c + 0.25);
  s.quadraticCurveTo(-L, c, -L + 0.18, c);
  return s;
}

/** Fenster-Aufbau von der Gürtellinie bis zum Dach. */
function cabinShape(m: CarModel, inset: number): Shape {
  const L = m.length / 2;
  const windX = L - m.windBase * m.length;
  const roofFront = windX - m.windRun;
  const roofBack = -L + m.roofEnd * m.length + m.rearRun;
  const rearX = -L + m.roofEnd * m.length;
  const s = new Shape();
  s.moveTo(windX - inset, m.belt);
  s.lineTo(roofFront + inset * 0.3, m.roof - inset);
  s.lineTo(roofBack - inset * 0.3, m.roof - inset);
  s.lineTo(rearX + inset, m.belt);
  s.closePath();
  return s;
}

function extrude(shape: Shape, width: number, bevel: number, segments = 3): ExtrudeGeometry {
  const geometry = new ExtrudeGeometry(shape, {
    depth: Math.max(0.01, width - bevel * 2),
    bevelEnabled: bevel > 0,
    bevelThickness: bevel,
    bevelSize: bevel,
    bevelSegments: segments,
    curveSegments: 6,
  });
  geometry.translate(0, 0, -(width - bevel * 2) / 2);
  return geometry;
}

/** Ein schmaler Balken zwischen zwei Punkten im Profil (Säulen), quer bei z. */
function strut(x0: number, y0: number, x1: number, y1: number, z: number, thick: number, depth: number): BoxGeometry {
  const len = Math.hypot(x1 - x0, y1 - y0);
  const geometry = new BoxGeometry(len, thick, depth);
  geometry.rotateZ(Math.atan2(y1 - y0, x1 - x0));
  geometry.translate((x0 + x1) / 2, (y0 + y1) / 2, z);
  return geometry;
}

function buildModel(m: CarModel): Template {
  const t = new TemplateBuilder();
  const L = m.length / 2;
  const W = m.width;
  // Karosserie mit runden Kanten; Lack kommt beim Setzen.
  t.add('paint', extrude(bodyShape(m), W, 0.08, 2), undefined, { paint: true, crease: Math.PI / 5 });
  // Scheiben: der Aufbau etwas schmaler, darüber ein Dach in Lackfarbe.
  const cabinW = W * 0.86;
  t.add('glass', extrude(cabinShape(m, 0), cabinW, 0.04, 2), GLASS, { crease: Math.PI / 6 });
  const windX = L - m.windBase * m.length;
  const roofFront = windX - m.windRun;
  const rearX = -L + m.roofEnd * m.length;
  const roofBack = rearX + m.rearRun;
  const roof = new Shape();
  roof.moveTo(roofFront - 0.02, m.roof - 0.03);
  roof.lineTo(roofBack + 0.02, m.roof - 0.03);
  roof.quadraticCurveTo(roofBack - 0.02, m.roof + 0.04, roofBack + 0.1, m.roof + 0.04);
  roof.lineTo(roofFront - 0.12, m.roof + 0.04);
  roof.quadraticCurveTo(roofFront + 0.02, m.roof + 0.04, roofFront - 0.02, m.roof - 0.03);
  t.add('paint', extrude(roof, cabinW + 0.04, 0.03, 2), undefined, { paint: true, crease: Math.PI / 5 });
  // Säulen an beiden Seiten: A vorn, B in der Mitte, C hinten (Lack, etwas vor der Scheibe).
  for (const side of [1, -1]) {
    const z = side * (cabinW / 2 + 0.005);
    t.add('paint', strut(windX, m.belt, roofFront, m.roof, z, 0.07, 0.04), undefined, { paint: true });
    t.add('paint', strut(rearX, m.belt, roofBack, m.roof, z, 0.1, 0.04), undefined, { paint: true });
    const bx = (roofFront + roofBack) / 2 + (m.id === 'transporter' ? 0.4 : -0.05);
    t.add('paint', strut(bx, m.belt, bx, m.roof, z, 0.08, 0.04), undefined, { paint: true });
    // Spiegel am Fuß der A-Säule.
    const mirror = new BoxGeometry(0.12, 0.1, 0.2);
    mirror.translate(windX - 0.12, m.belt + 0.08, side * (W / 2 + 0.08));
    t.add('paint', mirror, undefined, { paint: true });
    const glassM = new BoxGeometry(0.01, 0.08, 0.16);
    glassM.translate(windX - 0.185, m.belt + 0.08, side * (W / 2 + 0.08));
    t.add('glass', glassM, 0x5a646e);
    // Türgriffe.
    for (const hx of [bx + 0.35, bx - 0.55]) {
      const handle = new BoxGeometry(0.16, 0.03, 0.02);
      handle.translate(hx, m.belt - 0.1, side * (W / 2 + 0.005));
      t.add('metal', handle, 0x8a8e94);
    }
  }
  // Stoßstangen (dunkler Kunststoff) und Schweller.
  for (const end of [1, -1]) {
    const bumper = new BoxGeometry(0.14, 0.16, W - 0.12);
    bumper.translate(end * (L - 0.02), CLEARANCE + 0.14, 0);
    t.add('solid', bumper, TRIM);
    // Nummernschild.
    const plate = new BoxGeometry(0.02, 0.11, 0.52);
    plate.translate(end * (L + 0.06), CLEARANCE + 0.32, 0);
    t.add('solid', plate, 0xe8e8e0);
    const euro = new BoxGeometry(0.022, 0.11, 0.05);
    euro.translate(end * (L + 0.062), CLEARANCE + 0.32, 0.235);
    t.add('solid', euro, 0x1e3a9a);
  }
  // Scheinwerfer und Rückleuchten: Glas, flach an den Ecken.
  for (const side of [1, -1]) {
    const head = new BoxGeometry(0.06, 0.1, 0.36);
    head.translate(L - 0.04, m.nose - 0.14, side * (W / 2 - 0.3));
    t.add('glass', head, 0xd8dee4);
    const tail = new BoxGeometry(0.06, 0.12, 0.3);
    tail.translate(-L + 0.02, m.belt - 0.2, side * (W / 2 - 0.22));
    t.add('glass', tail, 0x8a1010);
  }
  // Kühlergrill.
  const grill = new BoxGeometry(0.04, 0.14, W * 0.42);
  grill.translate(L - 0.005, m.nose - 0.26, 0);
  t.add('solid', grill, 0x0c0d0e);
  // Räder: Reifen mit runder Flanke, Felge aus Metall, Radnabe.
  const xf = (m.base * m.length) / 2;
  for (const wx of [xf, -xf]) {
    for (const side of [1, -1]) {
      const z = side * (W / 2 - 0.13);
      const tire = new CylinderGeometry(m.wheel, m.wheel, 0.21, 14, 1);
      tire.rotateX(Math.PI / 2);
      tire.translate(wx, m.wheel, z);
      t.add('solid', tire, 0x111213, { crease: Math.PI / 4 });
      const rim = new CylinderGeometry(m.wheel * 0.62, m.wheel * 0.62, 0.02, 10, 1);
      rim.rotateX(Math.PI / 2);
      rim.translate(wx, m.wheel, z + side * 0.106);
      t.add('metal', rim, 0x8e9298);
      const hub = new SphereGeometry(m.wheel * 0.16, 6, 2, 0, Math.PI * 2, 0, Math.PI / 2);
      hub.rotateX(side * (Math.PI / 2));
      hub.translate(wx, m.wheel, z + side * 0.115);
      t.add('metal', hub, 0x5a5e64);
    }
  }
  return t.build();
}

export interface CarsResult {
  count: number;
}

/** Stellt Autos an den Fahrbahnrand: rechts in Fahrtrichtung, links dagegen, mit Lücken. */
export function buildCars(ctx: PropContext): CarsResult {
  const { data } = ctx;
  const templates = MODELS.map(buildModel);
  const total = MODELS.reduce((sum, m) => sum + m.weight, 0);
  const spots: { x: number; y: number }[] = [];
  data.roads.forEach((road: KiezRoad, index) => {
    if (!PARKING_CLASSES.has(road.class) || road.width < 5.5) return;
    const length = lineLength(road.line);
    const rng = keyedRandom(`cars:${data.id}:${index}`);
    const sides = road.width >= 7.5 ? [1, -1] : [rng() < 0.5 ? 1 : -1];
    for (const side of sides) {
      let s = 9 + rng() * 6;
      while (s < length - 9) {
        let roll = rng() * total;
        let k = 0;
        while (roll >= MODELS[k].weight && k < MODELS.length - 1) {
          roll -= MODELS[k].weight;
          k++;
        }
        const model = MODELS[k];
        if (rng() < 0.28) {
          // Lücke.
          s += 5 + rng() * 9;
          continue;
        }
        const p = pointAlong(road.line, s + model.length / 2);
        const off = road.width / 2 - model.width / 2 - 0.22;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        s += model.length + 0.8 + rng() * 1.3;
        if (Math.abs(x) > data.half - 4 || Math.abs(y) > data.half - 4) continue;
        if (ctx.blocks.find(x, y) >= 0 || ctx.buildings.find(x, y) >= 0) continue;
        // Nicht auf einer Kreuzung parken: keine andere Straße direkt daneben.
        const other = ctx.roadGrid.nearest(x, y, 9, index);
        if (other && other.d < data.roads[other.segment.ref].width / 2 + 1.5) continue;
        if (spots.some((spot) => Math.hypot(spot.x - x, spot.y - y) < 4.4)) continue;
        spots.push({ x, y });
        // Rechts parkt man in Fahrtrichtung, links dagegen; nicht ganz gerade.
        const heading = Math.atan2(p.dy, p.dx) + (side === 1 ? Math.PI : 0) + (rng() - 0.5) * 0.04;
        place(ctx, templates[k], x, y, 0, heading, PAINTS[Math.floor(rng() * PAINTS.length)]);
        boxCollider(ctx, x, y, heading, model.length / 2, model.width / 2);
        ctx.occupied.take(x, y, model.length / 2);
      }
    }
  });
  for (const template of templates) for (const part of template.parts) part.geometry.dispose();
  return { count: spots.length };
}
