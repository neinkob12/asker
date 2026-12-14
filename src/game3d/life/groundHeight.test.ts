// Inventur der Bodenhöhe am echten Kiez (Chlodwigplatz), ohne Browser: Die Welt und die Bahnsteige werden gebaut, dann wird
// von oben auf die sichtbare Geometrie geschossen und mit `groundAt` verglichen. Rückmeldung des Spielers: „Das Fahrrad
// buggt oft im Boden bei Erhöhungen“ (Bahnsteig: Räder und Standfuß steckten bis zur Nabe in der Platte, weil `groundAt` nur
// Fahrbahn 0 und Gehweg CURB kannte).
//
// Vorher-Liste (Messung mit demselben Strahl, jede Abweichung über 2 cm):
//   - Bahnsteige: 0,22 m über dem Gehweg unsichtbar (groundAt 0,14, Oberkante 0,36), weiße Kante 0,24
//   - Rampen der Bordsteinabsenkung: bis 0,14 m (groundAt 0 auf der Fahrbahn, die Rampe steigt bis zur Kante)
//   - Einfassung der Rasenflächen: 0,07 m über dem Gehweg, auf der Fahrbahnseite 0,21 m
//   - Rasen außerhalb der Gehwegflächen: 0,16 m (groundAt 0)
//   - Beete: Erde +0,06, Randsteine +0,15 über dem Gehweg; Baumscheiben: Erde und Rost +0,03, Rahmen +0,05
// Danach darf nichts über 2 cm abweichen.

import { Group, type Mesh, Raycaster, Vector3 } from 'three';
import { beforeAll, describe, expect, it } from 'vitest';
import { keyedRandom } from '../../core';
import { LAB_SHOPS } from '../lab/views';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { type Raised, RIDE_STEP } from '../world/raised';
import { buildHeadlessWorld, type HeadlessWorld } from '../world/testing/headless';
import { CHLODWIGPLATZ_LIFE } from './places';
import { createSignBoard } from './signs';
import { createTramView } from './tramView';

const TOLERANCE = 0.02;

/** Alle gezeichneten Netze unter der Wurzel, ohne Instanzen, Leuchtschleier und Lichtflecken (die liegen nicht „im Boden“). */
function surfaceMeshes(root: Group, skipLight = true): Mesh[] {
  const out: Mesh[] = [];
  root.traverse((object) => {
    const mesh = object as Mesh;
    if (!mesh.isMesh || (mesh as unknown as { isInstancedMesh?: boolean }).isInstancedMesh) return;
    const material = mesh.material as { isShaderMaterial?: boolean; transparent?: boolean };
    if (skipLight && (material.isShaderMaterial || material.transparent)) return;
    // Straßenmöbel (Blender-Modelle) stehen auf dem Boden, sie sind nicht der Boden.
    if (mesh.name.startsWith('furniture')) return;
    out.push(mesh);
  });
  return out;
}

/** Punkte im Innern einer Fläche (zum Rand hin zurückgezogen), fest gewürfelt. */
function insidePoints(shape: Raised, count: number, key: string): [number, number][] {
  const rng = keyedRandom(key);
  const out: [number, number][] = [];
  if (shape.shape === 'disc') {
    for (let i = 0; i < count; i++) {
      const a = rng() * Math.PI * 2;
      const lo = (shape.r0 ?? 0) + 0.06;
      const r = lo + rng() * Math.max(0, shape.r - 0.06 - lo);
      out.push([shape.x + Math.cos(a) * r, shape.y + Math.sin(a) * r]);
    }
    return out;
  }
  const n = shape.pts.length / 2;
  let cx = 0;
  let cy = 0;
  for (let i = 0; i < n; i++) {
    cx += shape.pts[i * 2] / n;
    cy += shape.pts[i * 2 + 1] / n;
  }
  for (let i = 0; i < count; i++) {
    // Zufallspunkt im Vieleck: Mischung der Ecken, dann leicht zur Mitte gezogen (nie auf der Kante).
    const w = Array.from({ length: n }, () => rng() + 0.05);
    const sum = w.reduce((a, b) => a + b, 0);
    let x = 0;
    let y = 0;
    for (let k = 0; k < n; k++) {
      x += (w[k] / sum) * shape.pts[k * 2];
      y += (w[k] / sum) * shape.pts[k * 2 + 1];
    }
    out.push([cx + (x - cx) * 0.9, cy + (y - cy) * 0.9]);
  }
  return out;
}

describe('Bodenhöhe: sichtbare Oberkante gegen groundAt', () => {
  let world: HeadlessWorld;
  let tram: Group;
  let groundMeshes: Mesh[];
  let allMeshes: Mesh[];
  const caster = new Raycaster();
  const down = new Vector3(0, -1, 0);

  /** Höhe der obersten Fläche unter (x, y), von `from` aus nach unten gesehen (null: nichts getroffen). */
  const topBelow = (meshes: Mesh[], x: number, y: number, from: number): number | null => {
    caster.set(new Vector3(x, from, -y), down);
    caster.far = 4;
    const hit = caster.intersectObjects(meshes, false)[0];
    return hit ? hit.point.y : null;
  };

  beforeAll(() => {
    world = buildHeadlessWorld(KIEZ_CHLODWIGPLATZ, LAB_SHOPS);
    tram = new Group();
    const stop = CHLODWIGPLATZ_LIFE.stop;
    createTramView(tram, world.data, {
      stop: { x: stop[0], y: stop[1] },
      groundAt: world.groundAt,
      ground: world.ground,
      collision: world.collision,
      board: createSignBoard(64),
      key: 'boden',
    });
    const ground = new Group();
    ground.add(world.groundPlan.group, tram);
    ground.updateMatrixWorld(true);
    groundMeshes = surfaceMeshes(ground);
    const props = new Group();
    props.add(world.props.group);
    props.updateMatrixWorld(true);
    // Beete und Baumscheiben liegen in den Teilen der Props (Erde, Randsteine, Rahmen).
    allMeshes = [...groundMeshes, ...surfaceMeshes(props)];
  }, 120000);

  it('meldet Bahnsteige, Rampen, Einfassungen, Beete und Baumscheiben an', () => {
    const kinds = new Set(world.ground.shapes.map((s) => s.kind));
    for (const kind of ['platform', 'ramp', 'edging', 'bed', 'bedKerb', 'pit', 'pitRim'] as const) {
      expect(kinds.has(kind), kind).toBe(true);
    }
  });

  it('jede angemeldete Fläche liegt, wo ihre Geometrie liegt (unter 2 cm)', () => {
    const worst: Record<string, { dev: number; at: string }> = {};
    let checked = 0;
    let pitMiss = 0;
    let pitTotal = 0;
    for (const [index, shape] of world.ground.shapes.entries()) {
      // Je Art genügen ein paar Punkte je Fläche; Bahnsteig, Rampen und Beete lückenlos genug.
      const count = shape.kind === 'edging' ? 2 : shape.kind === 'pit' || shape.kind === 'pitRim' ? 3 : 8;
      const meshes =
        shape.kind === 'bed' || shape.kind === 'bedKerb' || shape.kind === 'pit' || shape.kind === 'pitRim'
          ? allMeshes
          : groundMeshes;
      for (const [x, y] of insidePoints(shape, count, `h:${index}`)) {
        const want = world.groundAt(x, y);
        const got = topBelow(meshes, x, y, want + 0.04);
        checked++;
        const dev = got === null ? 9 : Math.abs(got - want);
        if (shape.kind === 'pit') {
          pitTotal++;
          if (dev >= TOLERANCE) pitMiss++;
        }
        if (!worst[shape.kind] || dev > worst[shape.kind].dev) {
          worst[shape.kind] = {
            dev,
            at: `${x.toFixed(2)},${y.toFixed(2)} Geometrie ${got?.toFixed(3)} groundAt ${want.toFixed(3)}`,
          };
        }
      }
    }
    expect(checked).toBeGreaterThan(300);
    for (const [kind, w] of Object.entries(worst)) {
      // Kies und Steine in den Baumscheiben sind lose Brocken über dem Boden (bis 9 cm): Dort zählt der Anteil.
      if (kind === 'pit') continue;
      expect(w.dev, `${kind}: ${w.at}`).toBeLessThan(TOLERANCE);
    }
    expect(pitMiss / Math.max(1, pitTotal), 'Baumscheiben mit Abweichung').toBeLessThan(0.06);
  }, 120000);

  it('Raster über den Kiez: Boden und Bahnsteige stimmen mit groundAt überein (unter 2 cm)', () => {
    const half = world.data.half - 6;
    const bad: string[] = [];
    let samples = 0;
    for (let x = -half; x <= half; x += 3.1) {
      for (let y = -half; y <= half; y += 3.1) {
        // Beete und Baumscheiben (Teile der Props, mit Kies, Blumen und Sträuchern) prüft der Test oben.
        if (world.ground.kindsAt(x, y).some((k) => k === 'bed' || k === 'bedKerb' || k === 'pit' || k === 'pitRim'))
          continue;
        const want = world.groundAt(x, y);
        const got = topBelow(groundMeshes, x, y, want + 0.06);
        samples++;
        if (got === null || Math.abs(got - want) >= TOLERANCE)
          bad.push(`${x.toFixed(1)},${y.toFixed(1)} ${got?.toFixed(3)} / ${want.toFixed(3)}`);
      }
    }
    expect(samples).toBeGreaterThan(10000);
    // Bekannter Rest, nicht Teil der Höhen: An einer Stelle am Rand (−161, −59) überlappen sich zwei Löcher eines Blocks; das
    // Netz des Gehwegs lässt dort einen schmalen Streifen frei, den `pointInArea` zum Gehweg zählt.
    expect(bad.slice(0, 12).length).toBeLessThanOrEqual(2);
  }, 240000);

  it('die Oberkante der Bahnsteigplatten liegt 22 cm über dem Boden darunter', () => {
    const platforms = world.ground.shapes.filter((s) => s.shape === 'poly' && s.kind === 'platform' && !s.heights);
    expect(platforms.length).toBeGreaterThan(10);
    for (const shape of platforms) {
      const [[x, y]] = insidePoints(shape, 1, 'p');
      expect(world.groundAt(x, y) - world.ground.baseAt(x, y)).toBeCloseTo(0.22, 3);
    }
  });

  it('Wände stehen nur an Kanten, die höher sind als eine befahrbare Stufe', () => {
    expect(world.ground.walls.length).toBeGreaterThan(20);
    for (const wall of world.ground.walls) {
      expect(wall.kind).toBe('step');
      const mx = (wall.ax + wall.bx) / 2;
      const my = (wall.ay + wall.by) / 2;
      const len = Math.hypot(wall.bx - wall.ax, wall.by - wall.ay);
      // Auf einer der beiden Seiten liegt der Boden mehr als RIDE_STEP tiefer (außen); innen höchstens die Wandhöhe.
      const nx = -(wall.by - wall.ay) / len;
      const ny = (wall.bx - wall.ax) / len;
      const low = Math.min(world.groundAt(mx + nx * 0.2, my + ny * 0.2), world.groundAt(mx - nx * 0.2, my - ny * 0.2));
      expect((wall.top ?? 0) - low, `${mx.toFixed(1)},${my.toFixed(1)}`).toBeGreaterThan(RIDE_STEP - 0.03);
    }
  });
});
