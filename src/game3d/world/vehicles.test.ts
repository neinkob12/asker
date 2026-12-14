import { describe, expect, it } from 'vitest';
import {
  bytesOf,
  HIDE_DISTANCE,
  KINDS,
  NEAR_DISTANCE,
  partStats,
  VEHICLE_MODELS,
  vehicleGeometry,
  vehicleSize,
} from './vehicles';

const NAMES = [
  'klein',
  'kombi',
  'limousine',
  'suv',
  'van',
  'taxi',
  'bike',
  'escooter',
  'stroller',
  'tram_head',
  'tram_tail',
];
const CARS = ['klein', 'kombi', 'limousine', 'suv', 'van', 'taxi'];

const total = (model: string, lod: 'near' | 'far') => partStats(model, lod).reduce((n, p) => n + p.triangles, 0);

describe('Fahrzeuge aus Blender (tools/build-vehicles.py)', () => {
  it('hat alle Modelle mit beiden Stufen', () => {
    expect(Object.keys(VEHICLE_MODELS).sort()).toEqual([...NAMES].sort());
    expect(KINDS).toEqual(expect.arrayContaining(['paint', 'glass', 'rubber', 'chrome', 'light_front', 'light_rear']));
    for (const name of NAMES) {
      expect(total(name, 'near'), name).toBeGreaterThan(total(name, 'far'));
      expect(total(name, 'far'), name).toBeGreaterThan(100);
    }
  });

  it('hält die Dreiecksbudgets je Auto', () => {
    for (const name of CARS) {
      expect(total(name, 'near'), name).toBeLessThan(9000);
      expect(total(name, 'far'), name).toBeLessThan(1000);
    }
    expect(NEAR_DISTANCE).toBeLessThan(HIDE_DISTANCE);
  });

  it('hat in jedem Teil gleich lange Felder und endliche Werte', () => {
    for (const name of NAMES) {
      for (const lod of ['near', 'far'] as const) {
        for (const part of VEHICLE_MODELS[name].lods[lod]) {
          expect(bytesOf(part.p).byteLength, name).toBe(part.n * 6);
          expect(bytesOf(part.nm).byteLength, name).toBe(part.n * 3);
          expect(bytesOf(part.ao).byteLength, name).toBe(part.n);
          const index = new Uint16Array(bytesOf(part.i).buffer);
          expect(Math.max(...index), name).toBeLessThan(part.n);
          expect(part.c.every(Number.isFinite), name).toBe(true);
        }
      }
    }
  });

  it('hat Autos in Autogröße und Lichter vorn und hinten', () => {
    for (const name of CARS) {
      const size = vehicleSize(name);
      expect(size.length, name).toBeGreaterThan(3.5);
      expect(size.length, name).toBeLessThan(6);
      expect(size.width, name).toBeGreaterThan(1.5);
      expect(size.width, name).toBeLessThan(2.3);
      expect(size.height, name).toBeGreaterThan(1.3);
      expect(size.height, name).toBeLessThan(2.8);
      const kinds = partStats(name, 'near').map((p) => p.kind);
      expect(kinds, name).toEqual(expect.arrayContaining(['paint', 'glass', 'rubber', 'light_front', 'light_rear']));
    }
  });

  it('baut Geometrie mit Art und Verdeckung je Ecke', () => {
    const geometry = vehicleGeometry('limousine', 'near');
    expect(geometry.getAttribute('aSurf').itemSize).toBe(2);
    expect(geometry.getAttribute('position').count).toBe(geometry.getAttribute('normal').count);
    expect(geometry.getIndex()?.count).toBeGreaterThan(3000);
  });
});
