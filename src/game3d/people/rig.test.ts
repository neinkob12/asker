import { describe, expect, it } from 'vitest';
import { keyedRandom, lookFor } from '../../core';
import { type Build, buildOf, shapeOf } from './rig';

const BUILDS: readonly Build[] = ['slim', 'normal', 'stocky'];

/** Maße für denselben Look und dieselben Würfe, nur der Körperbau ist erzwungen. */
const shapes = (look: ReturnType<typeof lookFor>) =>
  Object.fromEntries(
    BUILDS.map((build) => [build, shapeOf(look, keyedRandom('r'), keyedRandom('d'), build)]),
  ) as Record<Build, ReturnType<typeof shapeOf>>;

describe('Körperbau', () => {
  it('schmal ist schmaler als normal und kräftig breiter, ohne dass sich Größe und Haltung ändern', () => {
    const look = lookFor('bau', 'Bau', { feminine: false, age: 40, top: 'tee' });
    const { slim, normal, stocky } = shapes(look);
    expect(slim.torsoW).toBeLessThan(normal.torsoW);
    expect(normal.torsoW).toBeLessThan(stocky.torsoW);
    expect(slim.torsoD).toBeLessThanOrEqual(normal.torsoD);
    expect(normal.torsoD).toBeLessThan(stocky.torsoD);
    expect(slim.legW).toBeLessThanOrEqual(normal.legW);
    expect(normal.legW).toBeLessThan(stocky.legW);
    expect(slim.build).toBe('slim');
    expect(stocky.build).toBe('stocky');
    // Der erzwungene Körperbau verbraucht denselben Würfelfluss: Größe und Haltung bleiben gleich.
    expect(slim.scale).toBe(stocky.scale);
    expect(slim.stoop).toBe(stocky.stoop);
  });

  it('trägt eine dicke Jacke auf: Daunenjacke breiter als T-Shirt', () => {
    const tee = shapeOf(
      lookFor('j', 'J', { top: 'tee', feminine: false }),
      keyedRandom('r'),
      keyedRandom('d'),
      'normal',
    );
    const puffer = shapeOf(
      lookFor('j', 'J', { top: 'puffer', feminine: false }),
      keyedRandom('r'),
      keyedRandom('d'),
      'normal',
    );
    expect(puffer.torsoW).toBeGreaterThan(tee.torsoW);
    expect(puffer.torsoD).toBeGreaterThanOrEqual(tee.torsoD);
  });

  it('gibt Männern ab vierunddreißig einen Bauch, wenn sie kräftig sind, und Frauen oder Jüngeren nie', () => {
    const detail = () => 0.2;
    const belly = (partial: Parameters<typeof lookFor>[2], build: Build) =>
      shapeOf(lookFor('b', 'B', partial), keyedRandom('r'), detail, build).belly;
    expect(belly({ feminine: false, age: 50 }, 'stocky')).toBeGreaterThanOrEqual(1.5);
    expect(belly({ feminine: false, age: 50 }, 'stocky')).toBeLessThanOrEqual(3.5);
    expect(belly({ feminine: false, age: 30 }, 'stocky')).toBe(0);
    expect(belly({ feminine: true, age: 55 }, 'stocky')).toBe(0);
    // Ältere Männer haben auch ohne kräftigen Bau manchmal einen (Wurf unter 0,45).
    expect(belly({ feminine: false, age: 60 }, 'normal')).toBe(1.5);
    expect(belly({ feminine: false, age: 60 }, 'slim')).toBe(1.5);
  });

  it('beugt den Rücken mit dem Alter, aber höchstens etwa acht Grad', () => {
    const zero = () => 0;
    const stoop = (age: number) => shapeOf(lookFor('h', 'H', { age }), keyedRandom('r'), zero).stoop;
    expect(stoop(25)).toBe(0);
    expect(stoop(42)).toBe(0);
    expect(stoop(60)).toBeGreaterThan(stoop(50));
    expect(stoop(80)).toBeGreaterThan(stoop(60));
    expect(stoop(95)).toBeLessThanOrEqual(0.14);
    expect(stoop(95)).toBeLessThan((9 * Math.PI) / 180);
  });

  it('verteilt den Körperbau nach Alter: Junge eher schmal, Ältere eher kräftig', () => {
    const share = (age: number, build: Build): number => {
      let hits = 0;
      for (let i = 0; i < 2000; i++) {
        const look = lookFor(`v:${i}`, 'V', { age, feminine: false });
        if (buildOf(look, keyedRandom(`v:${age}:${i}`)) === build) hits++;
      }
      return hits / 2000;
    };
    expect(share(20, 'slim')).toBeGreaterThan(share(60, 'slim') + 0.15);
    expect(share(60, 'stocky')).toBeGreaterThan(share(20, 'stocky') + 0.15);
    // Jeder Körperbau kommt in jedem Alter vor, keiner beherrscht alles.
    for (const age of [20, 35, 60]) for (const build of BUILDS) expect(share(age, build)).toBeGreaterThan(0.05);
  });

  it('hält Maße in ganzen Pixeln, mit Mindestbreiten für Arm und Bein, und die Größe im Rahmen', () => {
    for (let i = 0; i < 300; i++) {
      const look = lookFor(`m:${i}`, 'M');
      const shape = shapeOf(look, keyedRandom(`m:${i}`), keyedRandom(`m:${i}:d`));
      for (const value of [shape.torsoW, shape.torsoD, shape.pelvisW, shape.armW, shape.legW, shape.headW]) {
        expect(Number.isInteger(value)).toBe(true);
      }
      expect(shape.armW).toBeGreaterThanOrEqual(4);
      expect(shape.legW).toBeGreaterThanOrEqual(8);
      expect(shape.scale).toBeGreaterThan(0.9);
      expect(shape.scale).toBeLessThan(1.06);
    }
  });
});
