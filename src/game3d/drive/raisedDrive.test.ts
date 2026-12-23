// Fahrtest über Erhöhungen am echten Kiez, ohne Browser: Rad, Roller und Auto fahren im Fahrmodell (feste Schritte, Kollision
// mit den Wänden der Welt) über die Rampe eines Bahnsteigs, die Rampe einer Bordsteinabsenkung und über die Einfassung einer
// Rasenfläche, und gegen die Kante eines Bahnsteigs und einer Einfassung, die höher ist als eine befahrbare Stufe. Gemessen
// wird in jedem Schritt, wie tief die Unterkante jedes Rades (Bogen) unter der sichtbaren Oberfläche liegt.

import { Group } from 'three';
import { beforeAll, describe, expect, it } from 'vitest';
import { LAB_SHOPS } from '../lab/views';
import { CHLODWIGPLATZ_LIFE } from '../life/places';
import { createSignBoard } from '../life/signs';
import { createTramView } from '../life/tramView';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { type RaisedPoly, RIDE_STEP } from '../world/raised';
import { buildHeadlessWorld, type HeadlessWorld } from '../world/testing/headless';
import { resolveCar } from './collide';
import { wheelBottom } from './contact';
import {
  advanceCar,
  type CarSpec,
  carSpecFor,
  createCarSim,
  createCarState,
  DRIVE_STEP,
  NO_INPUT,
  specForModel,
} from './model';

/** Wie tief die Räder höchstens im Boden stehen dürfen (Meter). */
const SINK = 0.01;

interface Trace {
  /** Größte Tiefe, mit der ein Rad im Boden steckte (Meter, ≤ 0: nie). */
  sink: number;
  /** Höchste Bodenhöhe unter der Mitte des Fahrzeugs. */
  top: number;
  /** Letzte Lage. */
  x: number;
  y: number;
}

// Rechnet lange (bis 5 s auf dem Prüfrechner von GitHub), deshalb mehr Zeit als üblich
describe('Fahren über Erhöhungen', { timeout: 60000 }, () => {
  let world: HeadlessWorld;

  beforeAll(() => {
    world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS);
    const stop = CHLODWIGPLATZ_LIFE.stop;
    createTramView(new Group(), world.data, {
      stop: { x: stop[0], y: stop[1] },
      groundAt: world.groundAt,
      ground: world.ground,
      collision: world.collision,
      board: createSignBoard(64),
      key: 'fahrt',
    });
  }, 120000);

  /** Tiefe der Räder im Boden an einer Stelle: Bogen jedes Rades gegen die Oberfläche (fein abgetastet). */
  const sinkAt = (sim: ReturnType<typeof createCarSim>, spec: CarSpec): number => {
    const s = sim.state;
    const b = sim.body;
    const c = Math.cos(s.heading);
    const n = Math.sin(s.heading);
    const a = spec.wheelbase / 2;
    const w = spec.suspension.rigid ? 0 : spec.track / 2;
    const r = spec.wheelRadius;
    let worst = Number.NEGATIVE_INFINITY;
    for (const f of [a, -a]) {
      for (const l of spec.suspension.rigid ? [0] : [w, -w]) {
        const wx = s.x + c * f - n * l;
        const wy = s.y + n * f + c * l;
        // Zweirad: Unterkante im Bild = Rahmen auf z, geneigt um das Nicken. Auto: Die Räder hängen an der Achse auf dem Boden
        // (`CarView`, Bogen auf dem Boden), die Karosserie federt darüber.
        const bottom = spec.suspension.rigid
          ? b.z + Math.sin(b.pitch) * f
          : wheelBottom(world.groundAt, wx, wy, s.heading, r);
        for (let k = -12; k <= 12; k++) {
          const dx = (k / 12) * r;
          const arc = bottom + r - Math.sqrt(r * r - dx * dx);
          worst = Math.max(worst, world.groundAt(wx + c * dx, wy + n * dx) - arc);
        }
      }
    }
    return worst;
  };

  /** Fährt von (x, y) in Richtung `heading` `meters` weit (mit Gas, dann rollen lassen). */
  const drive = (model: string, x: number, y: number, heading: number, meters: number, throttle = 0.6): Trace => {
    const spec = model === 'hatch' ? carSpecFor('hatch') : specForModel(model);
    const sim = createCarSim(createCarState(x, y, heading, 0), world.groundAt(x, y));
    const trace: Trace = { sink: Number.NEGATIVE_INFINITY, top: 0, x, y };
    const hx = spec.length / 2;
    const hz = spec.width / 2;
    let travelled = 0;
    for (let t = 0; t < 14 && travelled < meters; t += DRIVE_STEP) {
      advanceCar(
        sim,
        spec,
        { ...NO_INPUT, throttle: travelled < meters - 2 ? throttle : 0, brake: travelled >= meters - 2 ? 0.5 : 0 },
        DRIVE_STEP,
        (s) => resolveCar(s, hx, hz, { walls: world.collision, solidCircles: false, half: world.data.half }),
        world.groundAt,
      );
      travelled = Math.hypot(sim.state.x - x, sim.state.y - y);
      // Erst messen, wenn sich die Federung eingeschwungen hat (die Fahrt beginnt auf ebenem Boden).
      if (t > 0.3) trace.sink = Math.max(trace.sink, sinkAt(sim, spec));
      trace.top = Math.max(trace.top, world.groundAt(sim.state.x, sim.state.y));
    }
    trace.x = sim.state.x;
    trace.y = sim.state.y;
    return trace;
  };

  const MODELS = ['bike', 'escooter', 'hatch'] as const;
  const allowed = (_model: string) => SINK;

  const ramps = (kind: string, sloped: boolean): RaisedPoly[] =>
    world.ground.shapes.filter(
      (s): s is RaisedPoly => s.shape === 'poly' && s.kind === kind && (sloped ? !!s.heights : !s.heights),
    );
  const mid = (p: RaisedPoly, a: number, b: number): [number, number] => [
    (p.pts[a * 2] + p.pts[b * 2]) / 2,
    (p.pts[a * 2 + 1] + p.pts[b * 2 + 1]) / 2,
  ];

  it.each(MODELS)('%s: Rampe am Ende des Bahnsteigs hinauf, Räder nie im Boden', (model) => {
    const list = ramps('platform', true);
    expect(list.length).toBeGreaterThanOrEqual(2);
    let climbed = 0;
    for (const ramp of list) {
      const low = mid(ramp, 0, 1);
      const high = mid(ramp, 2, 3);
      const len = Math.hypot(high[0] - low[0], high[1] - low[1]);
      const dir = [(high[0] - low[0]) / len, (high[1] - low[1]) / len];
      const trace = drive(model, low[0] - dir[0] * 5, low[1] - dir[1] * 5, Math.atan2(dir[1], dir[0]), 5 + len + 3);
      expect(trace.sink, `${model} Rampe ${low.map((v) => v.toFixed(1))}`).toBeLessThan(allowed(model));
      if (trace.top >= (ramp.top > 0 ? 0.3 : 0.3)) climbed++;
    }
    if (process.env.DRIVE_LOG) console.log(model, 'Bahnsteigrampen', list.length, 'ganz hinauf', climbed);
    // Wenigstens eine Rampe ist frei genug (Masten, Schilder), dass man ganz hinauffährt.
    expect(climbed).toBeGreaterThanOrEqual(1);
  });

  it.each(MODELS)('%s: Rampe der Bordsteinabsenkung hinauf, Räder nie im Boden', (model) => {
    const list = ramps('ramp', true);
    expect(list.length).toBeGreaterThan(10);
    let climbed = 0;
    for (const ramp of list.slice(0, 12)) {
      // Von der Fahrbahn (niedrige Seite: Ecken 2 und 3) zum Gehweg (Ecken 0 und 1).
      const low = mid(ramp, 2, 3);
      const high = mid(ramp, 0, 1);
      const len = Math.hypot(high[0] - low[0], high[1] - low[1]);
      const dir = [(high[0] - low[0]) / len, (high[1] - low[1]) / len];
      const trace = drive(model, low[0] - dir[0] * 5, low[1] - dir[1] * 5, Math.atan2(dir[1], dir[0]), 5 + len + 3);
      expect(trace.sink, `${model} Absenkung ${low.map((v) => v.toFixed(1))}`).toBeLessThan(allowed(model));
      if (trace.top >= 0.13) climbed++;
    }
    if (process.env.DRIVE_LOG) console.log(model, 'Absenkungen', Math.min(12, list.length), 'hinauf', climbed);
    expect(climbed).toBeGreaterThanOrEqual(3);
  });

  it.each(MODELS)('%s: gegen eine Kante höher als eine Stufe: kein Hinaufklettern, kein Einsinken', (model) => {
    const walls = world.ground.walls.filter((w) => (w.top ?? 0) > 0.3 || (w.top ?? 0) > 0.2);
    expect(walls.length).toBeGreaterThan(10);
    let tried = 0;
    for (const wall of walls.filter((_, i) => i % Math.ceil(walls.length / 14) === 0)) {
      const mx = (wall.ax + wall.bx) / 2;
      const my = (wall.ay + wall.by) / 2;
      const len = Math.hypot(wall.bx - wall.ax, wall.by - wall.ay);
      // Die Seite mit dem tieferen Boden ist außen.
      let nx = -(wall.by - wall.ay) / len;
      let ny = (wall.bx - wall.ax) / len;
      if (world.groundAt(mx + nx * 0.2, my + ny * 0.2) > world.groundAt(mx - nx * 0.2, my - ny * 0.2)) {
        nx = -nx;
        ny = -ny;
      }
      const startHeight = world.groundAt(mx + nx * 5, my + ny * 5);
      const trace = drive(model, mx + nx * 5, my + ny * 5, Math.atan2(-ny, -nx), 8);
      tried++;
      expect(trace.sink, `${model} Wand ${mx.toFixed(1)},${my.toFixed(1)}`).toBeLessThan(allowed(model));
      // Höher als die Stufe über dem Startboden kommt das Fahrzeug nicht (Bordstein 14 cm darf es noch).
      expect(trace.top, `${model} Wand ${mx.toFixed(1)},${my.toFixed(1)}`).toBeLessThan(startHeight + RIDE_STEP + 0.01);
    }
    if (process.env.DRIVE_LOG) console.log(model, 'Wände', tried);
    expect(tried).toBeGreaterThanOrEqual(10);
  });

  it.each(MODELS)('%s: über die Einfassung einer Rasenfläche vom Gehweg her, Räder nie im Boden', (model) => {
    // Einfassungen, an deren Außenseite der Gehweg liegt (7 cm Stufe, keine Wand).
    const list = ramps('edging', false).filter((e) => {
      const [mx, my] = mid(e, 0, 1);
      const [ix, iy] = mid(e, 2, 3);
      const len = Math.hypot(mx - ix, my - iy) || 1;
      const ox = mx + ((mx - ix) / len) * 0.3;
      const oy = my + ((my - iy) / len) * 0.3;
      return Math.abs(world.groundAt(ox, oy) - 0.14) < 0.005;
    });
    expect(list.length).toBeGreaterThan(5);
    let crossed = 0;
    for (const edge of list.filter((_, i) => i % Math.ceil(list.length / 10) === 0)) {
      const [mx, my] = mid(edge, 0, 1);
      const [ix, iy] = mid(edge, 2, 3);
      const len = Math.hypot(ix - mx, iy - my);
      const dir = [(ix - mx) / len, (iy - my) / len];
      const trace = drive(model, mx - dir[0] * 4, my - dir[1] * 4, Math.atan2(dir[1], dir[0]), 7, 0.4);
      expect(trace.sink, `${model} Einfassung ${mx.toFixed(1)},${my.toFixed(1)}`).toBeLessThan(allowed(model));
      if (trace.top >= 0.2) crossed++;
    }
    if (process.env.DRIVE_LOG) console.log(model, 'Einfassungen', list.length, 'darüber', crossed);
    expect(crossed).toBeGreaterThanOrEqual(1);
  });
});
