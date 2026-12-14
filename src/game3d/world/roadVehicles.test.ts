// Prüft die Straßenfahrzeuge aus Blender (`tools/road_vehicles.py`): Räder als eigene Teile mit Lage, Radunterkante bei 0,
// Dreiecksbudget je Stufe, Ergebnisse der Netzprüfungen aus dem Bau und keine doppelten oder entarteten Dreiecke.

import { Matrix4, Vector3 } from 'three';
import { describe, expect, it } from 'vitest';
import vehicleData from './data/vehicles.json';
import {
  bytesOf,
  partStats,
  steerMatrix,
  vehicleBodyGeometry,
  vehicleForkGeometry,
  vehicleGeometry,
  vehicleSteer,
  vehicleWheelGeometry,
  vehicleWheels,
  wheelMatrix,
} from './vehicles';

const CARS = ['klein', 'kombi', 'limousine', 'suv', 'van', 'taxi'];
const BIKES = ['bike', 'escooter'];

/** Dreiecksbudget (nah, fern) je Fahrzeug; Obergrenze mit etwas Luft über dem gemessenen Stand. */
const BUDGET: Record<string, [number, number]> = {
  klein: [9000, 1500],
  kombi: [9000, 1500],
  limousine: [9000, 1500],
  suv: [9000, 1500],
  van: [9500, 1500],
  taxi: [9500, 1500],
  bike: [3200, 1000],
  escooter: [1600, 600],
};

type Entry = {
  width: number;
  tireWidth?: number;
  mirrors?: [number, number, number][];
  wheels: { id: string; x: number; y: number; z: number; r: number; steer: boolean }[];
  checks: Record<string, number | null>;
  lods: Record<string, { k: number; p: string; i: string }[]>;
  wheelParts: { near: Record<string, { k: number; p: string; i: string }[]> };
};
const MODELS = vehicleData.models as unknown as Record<string, Entry>;

describe('Straßenfahrzeuge: Räder', () => {
  for (const name of [...CARS, ...BIKES]) {
    it(`${name}: Räder mit Lage, Radunterkante genau am Boden`, () => {
      const wheels = vehicleWheels(name);
      expect(wheels.length).toBe(CARS.includes(name) ? 4 : 2);
      for (const wheel of wheels) {
        expect(Math.abs(wheel.y - wheel.r)).toBeLessThan(0.002);
        const geometry = vehicleWheelGeometry(name, wheel.id);
        geometry.computeBoundingBox();
        const box = geometry.boundingBox as NonNullable<typeof geometry.boundingBox>;
        // Um die Radmitte gebaut: Unterkante liegt einen Radius unter der Mitte (Reifen +-2 mm)
        expect(Math.abs(box.min.y + wheel.r)).toBeLessThan(0.002);
        expect(Math.abs(box.max.y - wheel.r)).toBeLessThan(0.004);
      }
      const whole = vehicleGeometry(name, 'near');
      whole.computeBoundingBox();
      expect(Math.abs((whole.boundingBox as NonNullable<typeof whole.boundingBox>).min.y)).toBeLessThan(0.002);
    });
  }

  it('Autos: Radstand und Spurweite stehen im Modell, vorn schlagen die Räder ein', () => {
    for (const name of CARS) {
      const wheels = vehicleWheels(name);
      const front = wheels.filter((w) => w.steer);
      expect(front.length).toBe(2);
      const track = Math.abs(wheels[0].z - wheels[1].z);
      expect(track).toBeGreaterThan(1.2);
      const base = Math.abs(front[0].x - (wheels.find((w) => !w.steer)?.x ?? 0));
      expect(base).toBeGreaterThan(2);
      // Rad ohne Körper: Körper hat keine Räder mehr
      const body = vehicleBodyGeometry(name, 'near');
      const full = vehicleGeometry(name, 'near');
      expect(body.getAttribute('position').count).toBeLessThan(full.getAttribute('position').count);
    }
  });

  it('Zweiräder: Gabel mit Lenker und Lenkachse', () => {
    for (const name of BIKES) {
      expect(vehicleForkGeometry(name)).not.toBeNull();
      const spec = vehicleSteer(name);
      expect(spec).not.toBeNull();
      const front = vehicleWheels(name).find((w) => w.steer);
      expect(front).toBeDefined();
      // Lenkachse zeigt etwa nach oben
      const axis = new Vector3(...(spec as NonNullable<typeof spec>).axis).normalize();
      expect(Math.abs(axis.y)).toBeGreaterThan(0.9);
    }
  });

  it('wheelMatrix: Radmitte bleibt, Drehung und Einschlag ändern nur die Ausrichtung', () => {
    const wheel = vehicleWheels('klein').find((w) => w.id === 'fl') as NonNullable<
      ReturnType<typeof vehicleWheels>[number]
    >;
    const m = wheelMatrix(wheel, 1.2, 0.4, new Matrix4());
    const p = new Vector3().setFromMatrixPosition(m);
    expect(p.x).toBeCloseTo(wheel.x);
    expect(p.y).toBeCloseTo(wheel.y);
    expect(p.z).toBeCloseTo(wheel.z);
    const spec = vehicleSteer('bike') as NonNullable<ReturnType<typeof vehicleSteer>>;
    const s = steerMatrix(spec, 0.3, new Matrix4());
    const pivot = new Vector3(...spec.pivot).applyMatrix4(s);
    expect(pivot.distanceTo(new Vector3(...spec.pivot))).toBeLessThan(1e-6);
  });
});

describe('Straßenfahrzeuge: Netz', () => {
  for (const name of [...CARS, ...BIKES]) {
    it(`${name}: Dreiecksbudget`, () => {
      const [near, far] = BUDGET[name];
      const count = (lod: 'near' | 'far') => partStats(name, lod).reduce((sum, p) => sum + p.triangles, 0);
      expect(count('near')).toBeLessThanOrEqual(near);
      expect(count('far')).toBeLessThanOrEqual(far);
      expect(count('far')).toBeGreaterThan(100);
    });

    it(`${name}: keine doppelten oder entarteten Dreiecke`, () => {
      const parts = [
        ...MODELS[name].lods.near,
        ...MODELS[name].lods.far,
        ...Object.values(MODELS[name].wheelParts?.near ?? {}).flat(),
      ];
      for (const part of parts) {
        const idx = new Uint16Array(bytesOf(part.i).buffer);
        const seen = new Set<string>();
        for (let t = 0; t < idx.length; t += 3) {
          const tri = [idx[t], idx[t + 1], idx[t + 2]];
          expect(new Set(tri).size).toBe(3);
          const key = [...tri].sort((a, b) => a - b).join(',');
          expect(seen.has(key)).toBe(false);
          seen.add(key);
        }
      }
    });
  }

  for (const name of CARS) {
    it(`${name}: Prüfwerte aus dem Bau (geschlossen, Glas mindestens 8 mm tief, Rad bei 0)`, () => {
      const c = MODELS[name].checks;
      expect(c.openEdges).toBe(0);
      expect(c.degenerate).toBe(0);
      expect(c.duplicates).toBe(0);
      expect(c.volume as number).toBeGreaterThan(3);
      expect(c.minGlassDepth as number).toBeGreaterThanOrEqual(0.008);
      expect(Math.abs(c.wheelBottom as number)).toBeLessThanOrEqual(0.002);
    });
  }

  for (const name of BIKES) {
    it(`${name}: Radunterkante bei 0`, () => {
      expect(Math.abs(MODELS[name].checks.wheelBottom as number)).toBeLessThanOrEqual(0.002);
    });
  }
});

// ------------------------------------------------------------------------------------------------ Reifen und Radkästen

const KIND_NAMES = vehicleData.kinds as string[];

/** Echte Reifenbreiten (ganze Breite in Metern): Kleinwagen 185 bis 195 mm, Kombi und Limousine 205 bis 225, SUV 235 bis 255, Lieferwagen 215 bis 235. */
const TIRE_WIDTH: Record<string, [number, number]> = {
  klein: [0.185, 0.205],
  kombi: [0.205, 0.225],
  limousine: [0.205, 0.225],
  taxi: [0.205, 0.225],
  suv: [0.235, 0.255],
  van: [0.215, 0.235],
};

/** Abstand der Radkastenkante vom Reifen (`ARCH_CLEAR` in tools/road_vehicles.py). */
const ARCH_CLEAR = 0.065;
const FULL_LOCK = (32 * Math.PI) / 180;

/** Eckpunkte der Teile einer Art (Meter, im Modell). */
function pointsOf(parts: { k: number; p: string }[], kind: string): Vector3[] {
  const out: Vector3[] = [];
  for (const part of parts) {
    if (KIND_NAMES[part.k] !== kind) continue;
    const p = new Int16Array(bytesOf(part.p).buffer.slice(0));
    for (let v = 0; v < p.length; v += 3) out.push(new Vector3(p[v] / 1000, p[v + 1] / 1000, p[v + 2] / 1000));
  }
  return out;
}

describe('Straßenfahrzeuge: Reifen und Radkästen', () => {
  for (const name of CARS) {
    it(`${name}: Reifen so breit wie echte (${TIRE_WIDTH[name].join(' bis ')} m), Außenflanke nah am Kotflügel`, () => {
      const entry = MODELS[name];
      for (const wheel of entry.wheels) {
        const rubber = pointsOf(entry.wheelParts.near[wheel.id], 'rubber');
        const lateral = rubber.map((q) => q.z);
        const width = Math.max(...lateral) - Math.min(...lateral);
        expect(width).toBeGreaterThanOrEqual(TIRE_WIDTH[name][0]);
        expect(width).toBeLessThanOrEqual(TIRE_WIDTH[name][1]);
        // Reifen mittig um die Radmitte; Außenflanke 1 bis 4 cm hinter der breitesten Stelle des Wagens
        expect(Math.abs(Math.max(...lateral) + Math.min(...lateral))).toBeLessThan(0.004);
        const gap = entry.width / 2 - (Math.abs(wheel.z) + width / 2);
        expect(gap).toBeGreaterThanOrEqual(0.01);
        expect(gap).toBeLessThanOrEqual(0.04);
        // Innenflanke bleibt mindestens 5 cm von der Innenwand des Radhauses weg (Radhaus beginnt 0,42 m innerhalb der Breite)
        expect(Math.abs(wheel.z) - width / 2).toBeGreaterThan(entry.width / 2 - 0.42 + 0.05);
      }
    });

    it(`${name}: Reifen bleibt auch bei vollem Lenkeinschlag im Radkasten`, () => {
      const entry = MODELS[name];
      const m = new Matrix4();
      for (const wheel of vehicleWheels(name)) {
        const rubber = pointsOf(entry.wheelParts.near[wheel.id], 'rubber');
        for (const steer of wheel.steer ? [-FULL_LOCK, 0, FULL_LOCK] : [0]) {
          wheelMatrix(wheel, 0.7, steer, m);
          for (const q of rubber) {
            const world = q.clone().applyMatrix4(m);
            // Radkasten: Zylinder um die Achse (quer zum Wagen) mit Radius Reifen plus ARCH_CLEAR
            const radius = Math.hypot(world.x - wheel.x, world.y - wheel.y);
            expect(radius).toBeLessThan(wheel.r + ARCH_CLEAR - 0.01);
          }
        }
      }
    });
  }

  it('Zweiräder: Reifen bleiben schmal', () => {
    for (const name of BIKES) {
      const entry = MODELS[name];
      for (const wheel of entry.wheels) {
        const rubber = pointsOf(entry.wheelParts.near[wheel.id], 'rubber');
        const lateral = rubber.map((q) => q.z);
        expect(Math.max(...lateral) - Math.min(...lateral)).toBeLessThan(0.07);
      }
    }
  });
});

// ------------------------------------------------------------------------------------------------ Lack im Fenster

/** Dreiecke (Eckpunkte in Metern) aller Teile einer Art. */
function trianglesOf(parts: { k: number; p: string; i: string }[], kind: string): Vector3[][] {
  const out: Vector3[][] = [];
  for (const part of parts) {
    if (KIND_NAMES[part.k] !== kind) continue;
    const p = new Int16Array(bytesOf(part.p).buffer.slice(0));
    const idx = new Uint16Array(bytesOf(part.i).buffer.slice(0));
    const at = (i: number) => new Vector3(p[i * 3] / 1000, p[i * 3 + 1] / 1000, p[i * 3 + 2] / 1000);
    for (let t = 0; t < idx.length; t += 3) out.push([at(idx[t]), at(idx[t + 1]), at(idx[t + 2])]);
  }
  return out;
}

/** Trifft der Strahl das Dreieck? Gibt die Strecke bis zum Treffer zurück (Möller-Trumbore), sonst null. */
function rayTriangle(origin: Vector3, dir: Vector3, tri: Vector3[]): number | null {
  const e1 = tri[1].clone().sub(tri[0]);
  const e2 = tri[2].clone().sub(tri[0]);
  const h = dir.clone().cross(e2);
  const a = e1.dot(h);
  if (Math.abs(a) < 1e-12) return null;
  const f = 1 / a;
  const s = origin.clone().sub(tri[0]);
  const u = f * s.dot(h);
  if (u < 0 || u > 1) return null;
  const q = s.clone().cross(e1);
  const v = f * dir.dot(q);
  if (v < 0 || u + v > 1) return null;
  const t = f * e2.dot(q);
  return t > 1e-5 ? t : null;
}

describe('Straßenfahrzeuge: Fenster', () => {
  for (const name of CARS) {
    it(`${name}: kein Lack vor dem Glas (keine Karosserie-Inseln in den Fensteröffnungen, beide Seiten)`, () => {
      const entry = MODELS[name];
      const glass = trianglesOf(entry.lods.near, 'glass');
      const paint = trianglesOf(entry.lods.near, 'paint');
      expect(glass.length).toBeGreaterThan(100);
      const center = new Vector3(0, 0.5, 0);
      const covered: string[] = [];
      for (const tri of glass) {
        const c = tri[0].clone().add(tri[1]).add(tri[2]).divideScalar(3);
        // Außenspiegel (Spiegelglas, Gehäuse davor) sind kein Fehler
        if ((entry.mirrors ?? []).some((m) => c.distanceTo(new Vector3(...m)) < 0.3)) continue;
        const n = tri[1].clone().sub(tri[0]).cross(tri[2].clone().sub(tri[0]));
        if (n.length() < 1e-9) continue;
        n.normalize();
        if (n.dot(c.clone().sub(center)) < 0) n.negate();
        const origin = c.clone().addScaledVector(n, 0.0015);
        for (const p of paint) {
          const t = rayTriangle(origin, n, p);
          if (t !== null && t < 0.12) {
            covered.push(`${c.x.toFixed(2)},${c.y.toFixed(2)},${c.z.toFixed(2)} in ${(t * 1000).toFixed(0)} mm`);
            break;
          }
        }
      }
      expect(covered).toEqual([]);
    });
  }
});
