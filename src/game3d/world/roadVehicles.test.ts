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
  checks: Record<string, number | null>;
  lods: Record<string, { p: string; i: string }[]>;
  wheelParts: { near: Record<string, { p: string; i: string }[]> };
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
