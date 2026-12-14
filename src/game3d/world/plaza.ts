// Plätze gestalten: Pflasterflächen mit Randsteinreihe und Steinlinien, ein Brunnen als Blickfang, Baumscheiben um jeden
// Baum auf dem Pflaster, Beete mit Hecken und Sträuchern, Bänke in Gruppen, Fahrradbügel in Reihen, Poller,
// Trinkbrunnen und Lichterketten zwischen den Bäumen. Wo was steht, steht von Hand in einem Plan je Kiez
// (`world/data/chlodwigplatz-plaza.ts`, Achsenkoordinaten s längs und t quer); die Baumscheiben und Lichterketten
// ergeben sich aus den Bäumen und gelten im ganzen Kiez. Alles fest aus Schlüsseln gewürfelt (`keyedRandom`).

import {
  BoxGeometry,
  type BufferGeometry,
  CircleGeometry,
  CylinderGeometry,
  Group,
  IcosahedronGeometry,
  LatheGeometry,
  Mesh,
  RingGeometry,
  SphereGeometry,
  Vector2,
  Vector3,
} from 'three';
import { keyedRandom } from '../../core';
import { CHLODWIGPLATZ_PLAZA } from './data/chlodwigplatz-plaza';
import { band, CURB, stoneBand } from './ground';
import { LAYERS } from './layers';
import { MeshBuilder } from './mesh';
import { boxCollider, limb, type PropContext, postCollider, pushCollider } from './placement';

/** Ein Punkt in Achsenkoordinaten: s längs der Achse vom Torbogen, t quer (positiv nach Osten). */
export type AxisPoint = readonly [s: number, t: number];

export type PlazaInlay =
  | { shape: 'rect'; s: readonly [number, number]; t: readonly [number, number] }
  | { shape: 'disc'; at: AxisPoint; radius: number };

export interface PlazaPlan {
  /** Ursprung der Achse (am Torbogen), Winkel der Richtung s in der Karte. */
  axis: { x: number; y: number; angle: number };
  /** Pflasterflächen (Granitpflaster) mit Randsteinreihe. */
  inlays: readonly PlazaInlay[];
  /** Linien: hell aus Stein oder dunkel aus Pflaster. */
  lines: readonly { from: AxisPoint; to: AxisPoint; width: number; material: 'stone' | 'cobble' }[];
  fountain?: { at: AxisPoint; radius: number };
  /** Bänke: Mitte und das Ziel, auf das sie blicken. */
  benches: readonly { at: AxisPoint; face: AxisPoint }[];
  bins: readonly { at: AxisPoint }[];
  planters: readonly { at: AxisPoint; model: 'planter' | 'planter2' | 'planterbox' }[];
  bikeRows: readonly { from: AxisPoint; to: AxisPoint; step: number }[];
  bollards: readonly { from: AxisPoint; to: AxisPoint; step: number }[];
  lamps: readonly AxisPoint[];
  beds: readonly { s: readonly [number, number]; t: readonly [number, number]; hedge?: 'inner' }[];
  drinking: readonly AxisPoint[];
  /** Bereich, in dem die Bäume durch Lichterketten verbunden werden. */
  stringLights?: { s: readonly [number, number]; t: readonly [number, number] };
}

/** Pläne je Kiez. */
const PLANS: Record<string, PlazaPlan> = { chlodwigplatz: CHLODWIGPLATZ_PLAZA };

export interface PlazaResult {
  /** Bodenflächen des Platzes (Pflaster, Randsteine, Steinlinien). */
  group: Group | null;
  /** Stellen der Laternen des Plans in Daten-Koordinaten. */
  lamps: { x: number; y: number }[];
  counts: Record<string, number>;
  dispose(): void;
}

const STONE = 0x9c978c;
const STONE_LIGHT = 0xb0aba0;
const SOIL = [0x5a4a35, 0x6a5a44, 0x4d4a3a];
const LEAVES = [0x3e6b32, 0x4c7c3a, 0x2f5a2c, 0x5b8a3e, 0x6a8f3c];
const FLOWERS = [0xc03a3a, 0xe0c040, 0xe8e4d8, 0x8a5ab0, 0xd070a0];
const SEAM = 0.18;

/** Eine kleine Kugel aus Dreiecken mit leicht verschobenen Ecken: Strauch, Heckenstück, Blütenbüschel. */
function blob(rng: () => number, radius: number, detail = 1): BufferGeometry {
  const geometry = new IcosahedronGeometry(radius, detail).toNonIndexed();
  const position = geometry.getAttribute('position');
  // Gleiche Ecken bekommen die gleiche Verschiebung (sonst reißt die Kugel auf): nach Lage merken.
  const shift = new Map<string, number>();
  for (let i = 0; i < position.count; i++) {
    const key = `${position.getX(i).toFixed(3)}:${position.getY(i).toFixed(3)}:${position.getZ(i).toFixed(3)}`;
    let k = shift.get(key);
    if (k === undefined) {
      k = 0.86 + rng() * 0.28;
      shift.set(key, k);
    }
    position.setXYZ(i, position.getX(i) * k, position.getY(i) * k, position.getZ(i) * k);
  }
  geometry.computeVertexNormals();
  return geometry;
}

/** Dreht ein Profil (Radius, Höhe) um die Hochachse, mit flachen Flächen. */
function lathe(points: readonly (readonly [number, number])[], segments: number): BufferGeometry {
  const geometry = new LatheGeometry(
    points.map(([r, y]) => new Vector2(r, y)),
    segments,
  ).toNonIndexed();
  geometry.computeVertexNormals();
  return geometry;
}

export function buildPlaza(ctx: PropContext, trees: readonly { x: number; y: number }[]): PlazaResult {
  const { data } = ctx;
  const plan = PLANS[data.id];
  const counts: Record<string, number> = {};
  const count = (key: string, n = 1) => {
    counts[key] = (counts[key] ?? 0) + n;
  };
  const solid = ctx.bins.solid;
  const mat = ctx.materials;
  const lamps: { x: number; y: number }[] = [];
  const cobble = new MeshBuilder();
  const seams = new MeshBuilder();
  const stones = new MeshBuilder();

  // Umrechnung Achsenkoordinaten → Daten-Koordinaten.
  const sin = plan ? Math.sin(plan.axis.angle) : 0;
  const cos = plan ? Math.cos(plan.axis.angle) : 1;
  const at = (s: number, t: number): [number, number] =>
    plan ? [plan.axis.x + sin * s + cos * t, plan.axis.y - cos * s + sin * t] : [s, t];
  /** Winkel einer Richtung (dx, dy) in Daten-Koordinaten, damit lokal +Z dorthin zeigt (Bänke, Möbel). */
  const facing = (dx: number, dy: number) => Math.atan2(dy, dx) + Math.PI / 2;
  const onPavement = (x: number, y: number) =>
    ctx.blocks.find(x, y) >= 0 &&
    ctx.buildings.find(x, y) < 0 &&
    ctx.greens.find(x, y) < 0 &&
    !ctx.doorZones.blocked(x, y, 0.5);
  /** Setzt ein Möbel auf den Boden, wenn der Platz dort Pflaster ist. */
  const put = (
    id: string,
    x: number,
    y: number,
    heading: number,
    options?: Parameters<typeof ctx.furniture.add>[5],
  ) => {
    if (!onPavement(x, y)) return false;
    ctx.furniture.add(id, x, y, ctx.groundAt(x, y), heading, options);
    return true;
  };

  // ---------------------------------------------------------------------------------------- Pflaster
  if (plan) {
    for (const inlay of plan.inlays) {
      let ring: number[] = [];
      if (inlay.shape === 'rect') {
        for (const [s, t] of [
          [inlay.s[0], inlay.t[0]],
          [inlay.s[1], inlay.t[0]],
          [inlay.s[1], inlay.t[1]],
          [inlay.s[0], inlay.t[1]],
        ] as const)
          ring.push(...at(s, t));
      } else {
        const n = 40;
        for (let k = 0; k < n; k++) {
          const a = (k / n) * Math.PI * 2;
          ring.push(...at(inlay.at[0] + Math.cos(a) * inlay.radius, inlay.at[1] + Math.sin(a) * inlay.radius));
        }
      }
      cobble.flat({ ring }, LAYERS.inlay.h);
      // Randsteinreihe außen, damit der Wechsel von Platten zu Pflaster eine Naht hat.
      const outer: number[] = [];
      if (inlay.shape === 'rect') {
        for (const [s, t] of [
          [inlay.s[0] - SEAM, inlay.t[0] - SEAM],
          [inlay.s[1] + SEAM, inlay.t[0] - SEAM],
          [inlay.s[1] + SEAM, inlay.t[1] + SEAM],
          [inlay.s[0] - SEAM, inlay.t[1] + SEAM],
        ] as const)
          outer.push(...at(s, t));
      } else {
        const n = 40;
        for (let k = 0; k < n; k++) {
          const a = (k / n) * Math.PI * 2;
          const r = inlay.radius + SEAM;
          outer.push(...at(inlay.at[0] + Math.cos(a) * r, inlay.at[1] + Math.sin(a) * r));
        }
      }
      band(seams, outer, 0, SEAM, LAYERS.inlay.h);
      ring = [];
      count('inlays');
    }
    for (const line of plan.lines) {
      const a = at(line.from[0], line.from[1]);
      const b = at(line.to[0], line.to[1]);
      if (line.material === 'stone') stoneBand(stones, [...a, ...b], line.width, LAYERS.inlayLine.h);
      else stoneBand(cobble, [...a, ...b], line.width, LAYERS.inlay.h - 0.003);
      count('lines');
    }
    // Sternmuster im Brunnen-Rund: acht Strahlen und ein Ring aus hellem Stein.
    if (plan.fountain) {
      const [fs, ft] = plan.fountain.at;
      const inner = plan.fountain.radius + 0.55;
      for (let k = 0; k < 8; k++) {
        const a = (k / 8) * Math.PI * 2 + Math.PI / 8;
        const p = at(fs + Math.cos(a) * inner, ft + Math.sin(a) * inner);
        const q = at(fs + Math.cos(a) * 5.4, ft + Math.sin(a) * 5.4);
        stoneBand(stones, [...p, ...q], 0.24, LAYERS.inlayLine.h);
      }
      const ringPoints: number[] = [];
      for (let k = 0; k <= 40; k++) {
        const a = (k / 40) * Math.PI * 2;
        ringPoints.push(...at(fs + Math.cos(a) * 4.0, ft + Math.sin(a) * 4.0));
      }
      stoneBand(stones, ringPoints, 0.2, LAYERS.inlayLine.h);
    }
  }

  // --------------------------------------------------------------------------------------- Brunnen
  if (plan?.fountain) {
    const [fx, fy] = at(plan.fountain.at[0], plan.fountain.at[1]);
    const r = plan.fountain.radius;
    const h = CURB;
    const rng = keyedRandom(`fountain:${data.id}`);
    // Becken: Wand mit Deckplatte.
    solid.add(
      lathe(
        [
          [r, 0],
          [r, 0.55],
          [r - 0.33, 0.55],
          [r - 0.33, 0.28],
        ],
        28,
      ),
      mat.props,
      { x: fx, y: h, z: -fy, color: STONE },
    );
    // Sockel im Becken, Schale darüber, Spitze.
    solid.add(
      lathe(
        [
          [0.78, 0.28],
          [0.5, 0.5],
          [0.34, 0.62],
          [0.32, 1.25],
          [0.55, 1.32],
          [1.25, 1.5],
          [1.45, 1.68],
          [1.32, 1.73],
          [0.85, 1.58],
          [0.18, 1.56],
          [0.15, 1.95],
          [0.32, 2.02],
          [0.58, 2.1],
          [0.64, 2.18],
          [0.5, 2.21],
          [0.22, 2.13],
          [0.1, 2.15],
          [0.08, 2.6],
          [0, 2.72],
        ],
        20,
      ),
      mat.props,
      { x: fx, y: h, z: -fy, color: STONE_LIGHT },
    );
    // Wasser: dunkle, spiegelnde Fläche knapp unter dem Rand, dazu ein heller Schaumring um den Sockel.
    const water = new CircleGeometry(r - 0.33, 28);
    water.rotateX(-Math.PI / 2);
    ctx.bins.glass.add(water, mat.glass, { x: fx, y: h + 0.34, z: -fy, color: 0x2c4a52 });
    const foam = new RingGeometry(0.8, 1.1, 20);
    foam.rotateX(-Math.PI / 2);
    ctx.bins.glass.add(foam, mat.glass, { x: fx, y: h + 0.345, z: -fy, color: 0x8fb0b8 });
    // Moos am Fuß der Wand, unregelmäßig.
    for (let k = 0; k < 14; k++) {
      const a = rng() * Math.PI * 2;
      solid.add(blob(rng, 0.16, 0), mat.props, {
        x: fx + Math.cos(a) * (r + 0.02),
        y: h + 0.1,
        z: -(fy + Math.sin(a) * (r + 0.02)),
        sy: 0.5,
        color: 0x4a6a3a,
      });
    }
    // Kollision: Achteck um das Becken.
    for (let k = 0; k < 12; k++) {
      const a = (k / 12) * Math.PI * 2;
      const b = ((k + 1) / 12) * Math.PI * 2;
      pushCollider(
        ctx,
        [
          fx + Math.cos(a) * (r + 0.15),
          fy + Math.sin(a) * (r + 0.15),
          fx + Math.cos(b) * (r + 0.15),
          fy + Math.sin(b) * (r + 0.15),
        ],
        'fountain',
      );
    }
    ctx.occupied.take(fx, fy, 6.5);
    count('fountains');
  }

  // ------------------------------------------------------------------------------------ Baumscheiben
  for (const [index, tree] of trees.entries()) {
    if (!onPavement(tree.x, tree.y)) continue;
    const rng = keyedRandom(`pit:${data.id}:${index}`);
    const h = CURB;
    const soil = new CircleGeometry(1.0, 18);
    soil.rotateX(-Math.PI / 2);
    solid.add(soil, mat.props, { x: tree.x, y: h + 0.022, z: -tree.y, color: SOIL[index % SOIL.length] });
    // Fürs Höhenfeld: Erde und Rost liegen bei +0,022 bis +0,04 (hier +0,03), der Rahmen bei +0,05.
    ctx.raised.push({ shape: 'disc', kind: 'pit', x: tree.x, y: tree.y, r: 1.0, top: h + 0.03 });
    ctx.raised.push({ shape: 'disc', kind: 'pitRim', x: tree.x, y: tree.y, r: 1.26, r0: 1.0, top: h + 0.05 });
    const frame = new RingGeometry(1.0, 1.26, 20);
    frame.rotateX(-Math.PI / 2);
    solid.add(frame, mat.props, { x: tree.x, y: h + 0.05, z: -tree.y, color: rng() < 0.5 ? STONE : 0x7c786e });
    // Außenkante der Einfassung als senkrechter Streifen.
    const wall = new CylinderGeometry(1.26, 1.26, 0.05, 20, 1, true);
    solid.add(wall, mat.props, { x: tree.x, y: h + 0.025, z: -tree.y, color: 0x86827a });
    if (rng() < 0.45) {
      // Baumrost aus Gusseisen: Ring mit dunklen Stegen.
      const grate = new RingGeometry(0.34, 0.98, 20, 1);
      grate.rotateX(-Math.PI / 2);
      solid.add(grate, mat.metal, { x: tree.x, y: h + 0.04, z: -tree.y, color: 0x2a2b2e });
      count('grates');
    } else {
      // Kies und ein paar Steine und Blätter.
      for (let k = 0; k < 5; k++) {
        const a = rng() * Math.PI * 2;
        const d = 0.25 + rng() * 0.65;
        solid.add(blob(rng, 0.05 + rng() * 0.05, 0), mat.props, {
          x: tree.x + Math.cos(a) * d,
          y: h + 0.04,
          z: -(tree.y + Math.sin(a) * d),
          sy: 0.55,
          color: [0x8a857a, 0x6e6a60, 0xa09a8e, 0xa68a3c, 0x8a5a2c][k],
        });
      }
    }
    count('treePits');
  }

  // ------------------------------------------------------------------------------------- Beete, Hecken
  if (plan) {
    plan.beds.forEach((bed, index) => {
      const rng = keyedRandom(`bed:${data.id}:${index}`);
      const [s0, s1] = bed.s;
      const [t0, t1] = bed.t;
      const [cx, cy] = at((s0 + s1) / 2, (t0 + t1) / 2);
      const length = s1 - s0;
      const width = t1 - t0;
      // Lokal zeigt Z des Quaders längs s, X quer dazu: Drehung = Winkel der Achse.
      const heading = plan.axis.angle;
      const along = (s: number, t: number) => at(s, t);
      solid.add(new BoxGeometry(width, 0.06, length), mat.props, {
        x: cx,
        y: CURB + 0.03,
        z: -cy,
        rotY: heading,
        color: 0x4a3b2a,
      });
      // Höhenfeld: die Erde 6 cm hoch, die Randsteine 15 cm (Maße der Boxen unten, Ecken über die Achsenkoordinaten).
      const rect = (a0: number, a1: number, b0: number, b1: number) => [
        ...at(a0, b0),
        ...at(a1, b0),
        ...at(a1, b1),
        ...at(a0, b1),
      ];
      ctx.raised.push({ shape: 'poly', kind: 'bed', pts: rect(s0, s1, t0, t1), top: CURB + 0.06 });
      for (const kerb of [
        rect(s0 - 0.08, s0 + 0.08, t0, t1),
        rect(s1 - 0.08, s1 + 0.08, t0, t1),
        rect(s0, s1, t0 - 0.08, t0 + 0.08),
        rect(s0, s1, t1 - 0.08, t1 + 0.08),
      ])
        ctx.raised.push({ shape: 'poly', kind: 'bedKerb', pts: kerb, top: CURB + 0.15 });
      // Randsteine rundherum als vier Boxen.
      for (const [es, et, w, l] of [
        [s0, (t0 + t1) / 2, width, 0.16],
        [s1, (t0 + t1) / 2, width, 0.16],
        [(s0 + s1) / 2, t0, 0.16, length],
        [(s0 + s1) / 2, t1, 0.16, length],
      ] as const) {
        const [ex, ey] = along(es, et);
        solid.add(new BoxGeometry(w, 0.15, l), mat.props, {
          x: ex,
          y: CURB + 0.075,
          z: -ey,
          rotY: heading,
          color: STONE,
        });
      }
      // Hecke an der Innenseite (zur Platzmitte hin), zwei Reihen überlappender Büsche.
      if (bed.hedge) {
        const hedgeT = t0 < 0 ? t1 - 0.45 : t0 + 0.45;
        for (let s = s0 + 0.45; s <= s1 - 0.4; s += 0.62) {
          const [hx, hy] = along(s, hedgeT);
          solid.add(blob(rng, 0.52, 1), mat.props, {
            x: hx,
            y: CURB + 0.5,
            z: -hy,
            sy: 0.95,
            sx: 0.8,
            color: LEAVES[Math.floor(rng() * LEAVES.length)],
          });
        }
      }
      // Sträucher und Blüten in der Fläche.
      const bushT = (t0 + t1) / 2 + (bed.hedge ? (t0 < 0 ? -0.35 : 0.35) : 0);
      for (let s = s0 + 1.1; s <= s1 - 0.8; s += 1.4 + rng() * 0.7) {
        const [bx, by] = along(s, bushT + (rng() - 0.5) * 0.5);
        const r = 0.34 + rng() * 0.22;
        solid.add(blob(rng, r, 1), mat.props, {
          x: bx,
          y: CURB + 0.06 + r * 0.7,
          z: -by,
          sy: 0.85,
          color: LEAVES[Math.floor(rng() * LEAVES.length)],
        });
      }
      for (let k = 0; k < 28; k++) {
        const [fx, fy] = along(s0 + 0.3 + rng() * (length - 0.6), t0 + 0.25 + rng() * (width - 0.5));
        solid.add(blob(rng, 0.07 + rng() * 0.05, 0), mat.props, {
          x: fx,
          y: CURB + 0.2 + rng() * 0.14,
          z: -fy,
          color: FLOWERS[Math.floor(rng() * FLOWERS.length)],
        });
      }
      ctx.occupied.take(cx, cy, Math.max(length, width) / 2);
      count('beds');
    });
  }

  // --------------------------------------------------------------------------- Bänke, Kübel, Bügel
  if (plan) {
    for (const bench of plan.benches) {
      const [x, y] = at(...bench.at);
      const [tx, ty] = at(...bench.face);
      const heading = facing(tx - x, ty - y);
      if (!put('bench', x, y, heading)) continue;
      boxCollider(ctx, x, y, heading, 0.9, 0.3, 'bench');
      ctx.occupied.take(x, y, 1.0);
      count('benches');
    }
    for (const bin of plan.bins) {
      const [x, y] = at(...bin.at);
      if (!put('litter', x, y, 0)) continue;
      postCollider(ctx, x, y, 0.25, 'litter');
      ctx.occupied.take(x, y, 0.5);
      count('bins');
    }
    for (const planter of plan.planters) {
      const [x, y] = at(...planter.at);
      if (!put(planter.model, x, y, plan.axis.angle)) continue;
      postCollider(ctx, x, y, 0.45, 'planter');
      ctx.occupied.take(x, y, 0.8);
      count('planters');
    }
    for (const row of plan.bikeRows) {
      const length = Math.hypot(row.to[0] - row.from[0], row.to[1] - row.from[1]);
      const n = Math.floor(length / row.step) + 1;
      const rng = keyedRandom(`bikerow:${data.id}:${row.from.join(',')}`);
      for (let k = 0; k < n; k++) {
        const f = n > 1 ? k / (n - 1) : 0;
        const [x, y] = at(row.from[0] + (row.to[0] - row.from[0]) * f, row.from[1] + (row.to[1] - row.from[1]) * f);
        // Bügel quer zur Reihe, Räder daran (jeder zweite besetzt).
        const heading = plan.axis.angle;
        if (!put('bikestand', x, y, heading)) continue;
        postCollider(ctx, x, y, 0.4, 'bikestand');
        ctx.occupied.take(x, y, 0.5);
        count('stands');
        if (rng() < 0.5) {
          const id = rng() < 0.55 ? 'bike' : 'bike2';
          put(
            id,
            x + Math.cos(heading + Math.PI / 2) * 0.1,
            y + Math.sin(heading + Math.PI / 2) * 0.1,
            heading + Math.PI / 2 + (rng() < 0.5 ? Math.PI : 0),
            {
              tint: [0x1a1a1a, 0x2a4a7a, 0x8a1a1a, 0xd8d8d0, 0x2a5a3a, 0x6a6e74][Math.floor(rng() * 6)],
            },
          );
          count('bikes');
        }
      }
    }
    for (const row of plan.bollards) {
      const length = Math.hypot(row.to[0] - row.from[0], row.to[1] - row.from[1]);
      const n = Math.floor(length / row.step) + 1;
      for (let k = 0; k < n; k++) {
        const f = n > 1 ? k / (n - 1) : 0;
        const [x, y] = at(row.from[0] + (row.to[0] - row.from[0]) * f, row.from[1] + (row.to[1] - row.from[1]) * f);
        if (!put('bollard', x, y, 0)) continue;
        postCollider(ctx, x, y, 0.09, 'bollard');
        ctx.occupied.take(x, y, 0.4);
        count('bollards');
      }
    }
    // Trinkbrunnen: ein Steinpfeiler mit kleiner Schale.
    for (const spot of plan.drinking) {
      const [x, y] = at(...spot);
      if (!onPavement(x, y)) continue;
      solid.add(new CylinderGeometry(0.17, 0.2, 1.0, 8), mat.props, { x, y: CURB + 0.5, z: -y, color: STONE });
      solid.add(
        lathe(
          [
            [0.0, 1.0],
            [0.34, 1.02],
            [0.38, 1.12],
            [0.3, 1.12],
            [0.0, 1.06],
          ],
          12,
        ),
        mat.props,
        {
          x,
          y: CURB,
          z: -y,
          color: STONE_LIGHT,
        },
      );
      solid.add(new CylinderGeometry(0.03, 0.03, 0.2, 6), mat.metal, { x, y: CURB + 1.15, z: -y, color: 0x6a6e74 });
      postCollider(ctx, x, y, 0.3, 'drinking');
      ctx.occupied.take(x, y, 0.7);
      count('drinkingFountains');
    }
    for (const lamp of plan.lamps) {
      const [x, y] = at(...lamp);
      if (onPavement(x, y)) lamps.push({ x, y });
    }
    // Platz freihalten für das, was sonst „irgendwo auf dem Platz“ landet (Litfaßsäule, Container, Baustelle).
    for (const inlay of plan.inlays) {
      if (inlay.shape === 'rect') {
        const [x, y] = at((inlay.s[0] + inlay.s[1]) / 2, (inlay.t[0] + inlay.t[1]) / 2);
        ctx.occupied.take(x, y, Math.max(inlay.s[1] - inlay.s[0], inlay.t[1] - inlay.t[0]) / 2 + 2);
      }
    }
  }

  // ---------------------------------------------------------------------------------- Lichterketten
  // Zwischen Baumstämmen in der Höhe der untersten Äste, dazu quer über die Allee: Ketten aus dunklem Draht mit
  // warmen Lichtpunkten. Nur dort, wo der Plan es will (die Straßenbäume sonst bleiben ohne).
  const lights = plan?.stringLights;
  if (plan && lights) {
    const inZone = (p: { x: number; y: number }) => {
      const dx = p.x - plan.axis.x;
      const dy = p.y - plan.axis.y;
      const s = dx * sin - dy * cos;
      const t = dx * cos + dy * sin;
      return { s, t, ok: s >= lights.s[0] && s <= lights.s[1] && t >= lights.t[0] && t <= lights.t[1] };
    };
    const zoned = trees
      .map((tree) => ({ tree, ...inZone(tree) }))
      .filter((entry) => entry.ok && onPavement(entry.tree.x, entry.tree.y));
    const string = (ax: number, ay: number, bx: number, by: number, sag: number, height: number) => {
      const length = Math.hypot(bx - ax, by - ay);
      const hooks = Math.max(1, Math.round(length / 3.2));
      const steps = hooks * 7;
      let prev: Vector3 | null = null;
      for (let k = 0; k <= steps; k++) {
        const f = k / steps;
        const local = (f * hooks) % 1 || (k === steps ? 1 : 0);
        const dip = Math.sin(local * Math.PI) * sag;
        const point = new Vector3(ax + (bx - ax) * f, CURB + height - dip, -(ay + (by - ay) * f));
        if (prev) solid.add(limb(prev, point, 0.006, 0.006, 3), mat.props, { color: 0x101010 });
        if (k % 2 === 1) {
          ctx.bins.glow.add(new SphereGeometry(0.04, 5, 3), mat.glowProps, {
            x: point.x,
            y: point.y - 0.04,
            z: point.z,
            color: 0xffcf86,
          });
        }
        prev = point;
      }
      count('lightStrings');
    };
    // Längs der Reihen: jeder Baum mit seinem nächsten weiter hinten (auf derselben Seite der Achse).
    for (const a of zoned) {
      let best: (typeof zoned)[number] | null = null;
      for (const b of zoned) {
        if (b === a || b.s <= a.s + 1 || Math.sign(b.t) !== Math.sign(a.t)) continue;
        if (!best || b.s < best.s) best = b;
      }
      if (best && best.s - a.s < 13) string(a.tree.x, a.tree.y, best.tree.x, best.tree.y, 0.5, 3.7);
    }
    // Quer über die Allee: gegenüberliegende Bäume bei ähnlichem s, an jeder zweiten Stelle.
    let cross = 0;
    for (const a of zoned) {
      if (a.t >= 0) continue;
      let best: (typeof zoned)[number] | null = null;
      for (const b of zoned) {
        if (b.t <= 0 || Math.abs(b.s - a.s) > 4.5) continue;
        if (!best || Math.abs(b.s - a.s) < Math.abs(best.s - a.s)) best = b;
      }
      if (best && cross++ % 2 === 0) string(a.tree.x, a.tree.y, best.tree.x, best.tree.y, 1.0, 4.4);
    }
  }

  const geometries: BufferGeometry[] = [];
  let group: Group | null = null;
  const meshes: Mesh[] = [];
  for (const [builder, material] of [
    [cobble, mat.cobble],
    [seams, mat.curb],
    [stones, mat.stone],
  ] as const) {
    if (builder.empty) continue;
    const geometry = builder.build();
    geometries.push(geometry);
    const mesh = new Mesh(geometry, material);
    mesh.matrixAutoUpdate = false;
    mesh.receiveShadow = true;
    meshes.push(mesh);
  }
  if (meshes.length > 0) {
    // Gruppe im Ergebnis, damit props sie einhängen kann.
    group = new Group();
    group.name = 'plaza-ground';
    for (const mesh of meshes) group.add(mesh);
  }
  return {
    group,
    lamps,
    counts,
    dispose() {
      for (const geometry of geometries) geometry.dispose();
    },
  };
}
