// Das Höhenfeld (raised.ts) in kleinen, handgemachten Fällen: Grundhöhe, flache und geneigte Flächen, Ringe, Rasen und die
// Wände an Kanten, die für Fahrzeuge zu hoch sind.

import { describe, expect, it } from 'vitest';
import { AreaIndex } from './geo';
import { CURB, LAYERS } from './layers';
import { GroundField, RIDE_STEP, rectPts } from './raised';
import type { KiezArea } from './types';

// Gehweg: x von 0 bis 20 (Block), davor die Fahrbahn.
const BLOCK: KiezArea = { ring: [0, -50, 20, -50, 20, 50, 0, 50] };
const LAWN: KiezArea = { ring: [-30, -5, -20, -5, -20, 5, -30, 5] };

const field = () => new GroundField(new AreaIndex([BLOCK], 8), [LAWN]);

describe('Höhenfeld', () => {
  it('Grundhöhe: Fahrbahn 0, Gehweg CURB, Rasen darüber', () => {
    const f = field();
    expect(f.heightAt(-5, 0)).toBe(0);
    expect(f.heightAt(5, 0)).toBe(CURB);
    expect(f.heightAt(-25, 0)).toBeCloseTo(LAYERS.green.h, 9);
    expect(f.onPavement(5, 0)).toBe(true);
    expect(f.onPavement(-25, 0)).toBe(false);
  });

  it('flache Fläche: in beiden Umlaufrichtungen, außerhalb gilt die Grundhöhe', () => {
    for (const reverse of [false, true]) {
      const f = field();
      const pts = rectPts(10, 0, 0.3, 2, 1);
      f.add({
        shape: 'poly',
        kind: 'platform',
        pts: reverse ? pts.map((_, i) => pts[(3 - Math.floor(i / 2)) * 2 + (i % 2)]) : pts,
        top: 0.36,
      });
      expect(f.heightAt(10, 0)).toBeCloseTo(0.36, 9);
      expect(f.heightAt(10 + 1.9 * Math.cos(0.3), 1.9 * Math.sin(0.3))).toBeCloseTo(0.36, 9);
      expect(f.heightAt(10 + 2.2 * Math.cos(0.3), 2.2 * Math.sin(0.3))).toBe(CURB);
      expect(f.shapes).toHaveLength(1);
    }
  });

  it('geneigte Fläche: Höhe je Ecke, linear dazwischen', () => {
    const f = field();
    // Rampe von der Gehwegkante (x = 0, Höhe CURB) in die Fahrbahn (x = −1,4, Höhe 0).
    f.add({
      shape: 'poly',
      kind: 'ramp',
      pts: [0, 0, 0, 2, -1.4, 2, -1.4, 0],
      top: CURB,
      heights: [CURB, CURB, 0.004, 0.004],
    });
    expect(f.heightAt(-0.001, 1)).toBeCloseTo(CURB, 2);
    expect(f.heightAt(-0.7, 1)).toBeCloseTo((CURB + 0.004) / 2, 3);
    expect(f.heightAt(-1.39, 1)).toBeCloseTo(0.004, 2);
    expect(f.heightAt(-0.7, 3)).toBe(0);
  });

  it('Kreis und Ring', () => {
    const f = field();
    f.add({ shape: 'disc', kind: 'pit', x: 8, y: 8, r: 1, top: CURB + 0.03 });
    f.add({ shape: 'disc', kind: 'pitRim', x: 8, y: 8, r: 1.26, r0: 1, top: CURB + 0.05 });
    expect(f.heightAt(8, 8)).toBeCloseTo(CURB + 0.03, 9);
    expect(f.heightAt(8 + 1.1, 8)).toBeCloseTo(CURB + 0.05, 9);
    expect(f.heightAt(8 + 1.4, 8)).toBe(CURB);
  });

  it('Wand nur dort, wo die Kante höher ist als eine befahrbare Stufe', () => {
    const f = field();
    // Platte 24 cm über der Fahrbahn quer über die Gehwegkante (x = 0): zum Gehweg hin 10 cm Stufe, zur Fahrbahn 24 cm.
    const pts = [-3, -1, 3, -1, 3, 1, -3, 1];
    const walls = f.add({ shape: 'poly', kind: 'platform', pts, top: 0.24, walls: [0, 1, 2, 3] });
    expect(walls.length).toBeGreaterThan(0);
    for (const wall of walls) {
      expect(wall.kind).toBe('step');
      expect(wall.top).toBeCloseTo(0.24, 9);
      // Jede Wand steht an einer Kante, hinter der der Boden mehr als RIDE_STEP tiefer liegt.
      const outside = f.baseAt(wall.ax < 0 || wall.bx < 0 ? -4 : 4, 0);
      expect((wall.top ?? 0) - Math.min(outside, CURB)).toBeGreaterThan(RIDE_STEP);
    }
    // Die Kante auf der Gehwegseite (y = ±1, x > 0): nur 10 cm Stufe, keine Wand; auf der Fahrbahnseite (x < 0) steht sie.
    expect(walls.some((w) => Math.min(w.ax, w.bx) >= 0 && Math.abs(w.ay) === 1)).toBe(false);
    expect(walls.some((w) => Math.max(w.ax, w.bx) <= 0 && Math.abs(w.ay) === 1)).toBe(true);
    // Die Stirnseite zur Fahrbahn (x = −3) ist eine Wand über die ganze Kante (zwei Stücke), die zum Gehweg (x = 3) nicht.
    expect(walls.filter((w) => w.ax === -3 && w.bx === -3)).toHaveLength(2);
    expect(walls.some((w) => w.ax === 3 && w.bx === 3)).toBe(false);
  });

  it('Wände kommen in die angehängte Kollision, auch die schon vorhandenen', () => {
    const f = field();
    f.add({ shape: 'poly', kind: 'platform', pts: [-3, -1, -1, -1, -1, 1, -3, 1], top: 0.36, walls: [0, 1, 2, 3] });
    const seen: number[] = [];
    f.attachCollision({ add: () => seen.push(1), near: () => {} } as never);
    expect(seen.length).toBe(f.walls.length);
    expect(f.walls.length).toBeGreaterThan(0);
    f.add({ shape: 'poly', kind: 'platform', pts: [-9, -1, -7, -1, -7, 1, -9, 1], top: 0.36, walls: [0] });
    expect(seen.length).toBe(f.walls.length);
  });

  it('eine niedrige Kante (bis RIDE_STEP) bekommt keine Wand', () => {
    const f = field();
    const walls = f.add({
      shape: 'poly',
      kind: 'bedKerb',
      pts: [-3, -1, -1, -1, -1, 1, -3, 1],
      top: RIDE_STEP - 0.01,
      walls: [0, 1, 2, 3],
    });
    expect(walls).toHaveLength(0);
  });
});
