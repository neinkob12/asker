import { describe, expect, it } from 'vitest';
import partsData from './data/facade-parts.json';
import { getPart, getProfile, PartSink, partNames, partTriangles, profileNames } from './facadeParts';

/** Alle Teile, die `buildings.ts` beim Namen nennt (mit Stil und Variante zusammengesetzt). */
const USED = [
  ...['altbau', 'fifties', 'klinker', 'modern'].flatMap((s) => ['a', 'b'].map((v) => `win_${s}_${v}`)),
  'win_ground_a',
  'win_ground_b',
  ...['a', 'b', 'c'].flatMap((v) => [`sur_altbau_${v}_up`, `sur_altbau_${v}_gr`]),
  ...['fifties', 'klinker', 'modern'].flatMap((s) => [`sur_${s}_up`, `sur_${s}_gr`]),
  'shutters_altbau',
  'shutters_klinker',
  'shutters_ground',
  'rollbox_fifties',
  'rollbox_klinker',
  'rollbox_modern',
  'french_up_altbau',
  'french_up_fifties',
  'french_up_ground',
  'cellar_grate',
  'door_altbau_a',
  'door_altbau_b',
  'door_fifties',
  'door_klinker',
  'door_modern',
  'gate_wood',
  'balcony_iron_20',
  'balcony_iron_26',
  'balcony_slab_20',
  'balcony_slab_26',
  'balcony_slab_32',
  'erker_altbau',
  'shopfront_wood',
  'shopfront_alu',
  'awning_arm',
  'sign_bracket',
  'quoin_a',
  'quoin_b',
  'ac_wall',
  'dish',
  'flowerbox',
  'wall_lamp',
  'bell_plate',
  'pipe_1m',
  'pipe_clamp',
  'pipe_knee',
  'pipe_head',
  'chimney_a',
  'chimney_b',
  'chimney_c',
  'dormer_altbau',
  'dormer_roof',
  'skylight',
  'vent_pipe',
  'roof_hatch',
  'ac_roof',
  'antenna',
];
const PROFILES = [
  'cornice_altbau',
  'cornice_floor',
  'cornice_fifties',
  'plinth',
  'string_course',
  'parapet_cap',
  'fascia',
  'verge',
  'ridge',
  'gutter',
];

describe('Bauteile der Häuser aus Blender (tools/build-facade-parts.py)', () => {
  it('hat alle Teile und Profile, die die Häuser setzen', () => {
    for (const name of USED) expect(partNames(), name).toContain(name);
    for (const name of PROFILES) expect(profileNames(), name).toContain(name);
  });

  it('hat in sich stimmige Felder: Ecken, Normalen, Farben und Dreiecke passen zusammen', () => {
    const colors = partsData.colors.length;
    const normals = partsData.normals.length;
    for (const name of partNames()) {
      const part = getPart(name);
      let triangles = 0;
      for (const mesh of part.meshes) {
        const n = mesh.pos.length / 3;
        expect(mesh.nrm.length, name).toBe(n * 3);
        expect(mesh.col.length, name).toBe(n * 3);
        expect(mesh.idx.length % 3, name).toBe(0);
        expect(Math.max(...mesh.idx), name).toBeLessThan(n);
        expect(mesh.pos.every(Number.isFinite), name).toBe(true);
        triangles += mesh.idx.length / 3;
      }
      expect(triangles, name).toBe(partTriangles(name));
      expect(triangles, name).toBeGreaterThan(0);
    }
    expect(colors).toBeGreaterThan(0);
    expect(normals).toBeGreaterThan(0);
  });

  it('bleibt klein: Fenster und Faschen sind sparsam, die Datei ist unter anderthalb Megabyte', () => {
    for (const name of USED.filter((n) => n.startsWith('win_') || n.startsWith('sur_'))) {
      expect(partTriangles(name), name).toBeLessThan(260);
    }
    expect(JSON.stringify(partsData).length).toBeLessThan(1.5e6);
  });

  it('liefert Teile in Metern: ein Altbau-Fenster ist etwa so groß wie seine Öffnung', () => {
    const window = getPart('win_altbau_a');
    const xs = window.meshes.flatMap((m) => Array.from(m.pos).filter((_, i) => i % 3 === 0));
    const ys = window.meshes.flatMap((m) => Array.from(m.pos).filter((_, i) => i % 3 === 1));
    expect(Math.max(...xs) - Math.min(...xs)).toBeCloseTo(1.19, 1);
    expect(Math.max(...ys) - Math.min(...ys)).toBeCloseTo(2.125, 1);
  });

  it('hat Profile mit Kappen und Punkten', () => {
    for (const name of PROFILES) {
      const profile = getProfile(name);
      expect(profile.pts.length, name).toBeGreaterThanOrEqual(3);
    }
  });

  it('setzt ein Teil mit Drehung und Maßstab und zieht ein Profil entlang einer Strecke', () => {
    const sink = new PartSink();
    sink.add('win_altbau_a', { x: 10, y: 2, z: -5, rotY: Math.PI / 2, sx: 1, sy: 1 }, { wood: 0xffffff });
    expect(sink.triangles).toBe(partTriangles('win_altbau_a'));
    const before = sink.triangles;
    sink.sweep('cornice_altbau', [0, 3, 0], [6, 3, 0], { miter0: 1, miter1: 1 });
    expect(sink.triangles).toBeGreaterThan(before);
    expect(sink.empty).toBe(false);
  });
});
