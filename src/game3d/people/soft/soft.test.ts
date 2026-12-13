import { describe, expect, it } from 'vitest';
import { keyedRandom, lookFor } from '../../../core';
import { GALLERY } from '../../lab/gallery';
import { MOODS } from '../paintFace';
import { BLINK_LENGTH, blinkCurve, createExpression, LID_CLOSED, MOOD_SHAPES, moodTarget } from './expression';
import { buildSoftFigureData, FAR_LEVEL, MOOD_POSTURE } from './figure';
import { FACE, headPoint, headSpec, jawWeight, MORPHS, morphDelta } from './head';
import { SoftMesh, X, Z } from './mesh';
import { SOFT_BONES } from './rig';

const QUIET = { talking: 0, gazeYaw: 0, gazePitch: 0, gazeWeight: 0 };

describe('Weiche Figuren: Netz', () => {
  it('schließt eine Röhre mit Deckeln, deren Normalen nach außen zeigen', () => {
    const mesh = new SoftMesh();
    mesh.loft(
      [0, 1, 2].map((i) => ({
        c: [0, 10 - i * 2, 0] as [number, number, number],
        u: X,
        ru: 1,
        v: Z,
        rv: 1,
        weights: [[0, 1]] as const,
        color: 0xffffff,
        surface: { rough: 1, glow: 0 },
      })),
      { segments: 8, capStart: true, capEnd: true },
    );
    expect(mesh.triangles).toBeGreaterThan(16);
    // Jede Normale zeigt vom Mittelpunkt der Röhre weg (außen).
    for (let i = 0; i < mesh.count; i++) {
      const p = mesh.position.slice(i * 3, i * 3 + 3);
      const n = mesh.normal.slice(i * 3, i * 3 + 3);
      const d = [p[0], p[1] - 8, p[2]];
      expect(d[0] * n[0] + d[1] * n[1] + d[2] * n[2], `Punkt ${i}`).toBeGreaterThan(-1e-6);
    }
  });
});

describe('Weiche Figuren: Kopf und Gesicht', () => {
  const look = lookFor('soft:test', 'Test', {});
  const spec = headSpec(look, keyedRandom('soft:test'));

  it('legt die Augen über den Mund und die Nase nach vorn', () => {
    const eye = headPoint(spec, FACE.eyeT, FACE.eyeP);
    const mouth = headPoint(spec, 0, FACE.mouthP);
    const nose = headPoint(spec, 0, FACE.noseTip);
    expect(eye[1]).toBeGreaterThan(mouth[1]);
    expect(nose[2]).toBeGreaterThan(mouth[2]);
  });

  it('bewegt mit dem Kiefer nur die untere Gesichtshälfte', () => {
    expect(jawWeight(0, FACE.eyeP)).toBe(0);
    expect(jawWeight(0, -0.8)).toBeGreaterThan(0.9);
  });

  it('hebt beim Lächeln die Mundwinkel und senkt bei finsterem Blick die Brauen', () => {
    const corner = FACE.mouthT;
    expect(morphDelta('smileL', corner, FACE.mouthP)[1]).toBeGreaterThan(0);
    expect(morphDelta('frown', corner, FACE.mouthP)[1]).toBeLessThan(0);
    expect(morphDelta('browDown', 0.15, FACE.browP)[1]).toBeLessThan(0);
    expect(morphDelta('browInnerUp', 0.08, FACE.browP)[1]).toBeGreaterThan(0);
  });
});

describe('Weiche Figuren: Stimmung', () => {
  const look = lookFor('soft:mood', 'Mia', {});

  it('hat für jede Stimmung eine Gesichtsform und eine Haltung', () => {
    for (const mood of MOODS) {
      expect(MOOD_SHAPES[mood], mood).toBeDefined();
      expect(MOOD_POSTURE[mood], mood).toBeDefined();
    }
  });

  it('unterscheidet die Stimmungen an den richtigen Stellen', () => {
    const happy = moodTarget(look, 'happy');
    const angry = moodTarget(look, 'angry');
    const sad = moodTarget(look, 'sad');
    const scared = moodTarget(look, 'scared');
    expect(happy.morphs.smileL).toBeGreaterThan(angry.morphs.smileL);
    expect(angry.morphs.browDown).toBeGreaterThan(happy.morphs.browDown);
    expect(sad.morphs.frown).toBeGreaterThan(happy.morphs.frown);
    expect(sad.morphs.browInnerUp).toBeGreaterThan(angry.morphs.browInnerUp);
    expect(scared.lidUpper).toBeLessThan(sad.lidUpper);
  });

  it('wechselt die Stimmung weich statt mit einem Sprung', () => {
    const expression = createExpression(look, keyedRandom('soft:mood:expr'));
    const before = expression.update(0.016, QUIET).morphs.smileL;
    expression.setMood('happy');
    const step = expression.update(0.016, QUIET).morphs.smileL;
    let later = step;
    for (let i = 0; i < 120; i++) later = expression.update(0.016, QUIET).morphs.smileL;
    expect(step - before).toBeLessThan((later - before) * 0.5);
    expect(later).toBeCloseTo(moodTarget(look, 'happy').morphs.smileL, 1);
  });

  it('schließt beim Blinzeln die Lider und öffnet sie wieder', () => {
    expect(blinkCurve(0)).toBe(0);
    expect(blinkCurve(BLINK_LENGTH * 0.35)).toBeGreaterThan(0.7);
    expect(blinkCurve(BLINK_LENGTH)).toBe(0);
    expect(LID_CLOSED).toBeGreaterThan(0.5);
  });
});

describe('Weiche Figuren: ganze Figur', () => {
  it('baut jede Figur der Galerie ohne kaputte Zahlen und im Budget', () => {
    for (const [i, entry] of GALLERY.entries()) {
      const key = `lab:gal:${i}`;
      const data = buildSoftFigureData(lookFor(key, entry.name, entry.look), key, entry.options);
      for (const mesh of [data.body, data.head]) {
        expect(mesh.position.every(Number.isFinite), entry.name).toBe(true);
        expect(mesh.normal.every(Number.isFinite), entry.name).toBe(true);
        expect(
          mesh.skinIndex.every((b) => b >= 0 && b < SOFT_BONES.length),
          entry.name,
        ).toBe(true);
        // Gewichte je Punkt summieren sich zu 1.
        for (let v = 0; v < mesh.count; v += 17) {
          const w = mesh.skinWeight.slice(v * 4, v * 4 + 4).reduce((a, b) => a + b, 0);
          expect(w, entry.name).toBeCloseTo(1, 3);
        }
      }
      expect(data.morphs.length).toBe(MORPHS.length);
      for (const morph of data.morphs) expect(morph.length).toBe(data.head.count * 3);
      // Budget: Detail zuerst, aber höchstens 40.000 Dreiecke je Figur in der nahen Stufe (nur wenige stehen so nah).
      expect(data.body.triangles + data.head.triangles, entry.name).toBeLessThan(40000);
    }
  });

  it('hat eine ferne Stufe mit weniger als einem Drittel der Dreiecke und denselben Morph-Zielen', () => {
    const look = lookFor('soft:far', 'Kalle', {});
    const nah = buildSoftFigureData(look, 'soft:far');
    const fern = buildSoftFigureData(look, 'soft:far', {}, FAR_LEVEL);
    const tris = (d: typeof nah): number => d.body.triangles + d.head.triangles;
    expect(tris(fern)).toBeLessThan(tris(nah) / 3);
    expect(fern.morphs.length).toBe(nah.morphs.length);
    expect(fern.skinTexture).toBeNull();
    expect(fern.pivots).toEqual(nah.pivots);
  });

  it('baut dieselbe Figur aus demselben Schlüssel gleich', () => {
    const look = lookFor('soft:same', 'Kalle', {});
    const a = buildSoftFigureData(look, 'soft:same');
    const b = buildSoftFigureData(look, 'soft:same');
    expect(a.body.position).toEqual(b.body.position);
    expect(Array.from(a.skinTexture?.toBytes().slice(0, 4096) ?? [])).toEqual(
      Array.from(b.skinTexture?.toBytes().slice(0, 4096) ?? []),
    );
  });
});
