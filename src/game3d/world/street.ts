// Straßenmöbel und Kleinkram, der eine Straße belebt: Mülltonnen an den Haustüren, Papierkörbe, Altglascontainer,
// Fahrräder an Laternen und Bügeln, E-Roller (auch umgefallen), Poller, Litfaßsäulen, Außengastro mit Stühlen, Tischen
// und Schirmen, Auslagen der Büdchen, Bänke, Wartehäuschen an den Gleisen, Verkehrsschilder und Ampelmasten (nur der
// Mast, die Lichter schaltet später das Spiel), dazu Hydranten, Briefkästen, Verteilerkästen, Absperrungen einer
// Baustelle, Paketstation, Gullydeckel. Die Modelle stammen aus Blender (`tools/build-furniture.py`, `furniture.ts`, in
// Detailstufen nach Abstand); hier steht nur, WO etwas steht. Fest gewürfelt aus Schlüsseln (gleicher Kiez = gleiche
// Straße).

import { SphereGeometry, Vector3 } from 'three';
import { keyedRandom } from '../../core';
import type { DoorSpot, ShopFront } from './buildings';
import { BUS_STOP_POINTS } from './data/transitStops';
import type { FurnitureOptions } from './furniture';
import { lineLength, pointAlong, SegmentGrid, segmentDistance } from './geo';
import { CURB } from './ground';
import { boxCollider, limb, onSidewalk, type PropContext, postCollider, pushCollider, treeSpots } from './placement';

/** Ein Ampelmast: Lage des Mastes und die Richtung, in die die Lichter zeigen (für das Spiel, das sie schaltet). */
export interface SignalSpot {
  x: number;
  y: number;
  /** Richtung der Lichter (Winkel in Daten-Koordinaten, zur ankommenden Fahrbahn). */
  heading: number;
  /** Höhe der Mitte des roten, gelben und grünen Lichts über dem Boden. */
  lights: [number, number, number];
}

export interface StreetResult {
  signals: SignalSpot[];
  counts: Record<string, number>;
}

const MAJOR: ReadonlySet<string> = new Set(['primary', 'secondary', 'tertiary']);
const RESIDENTIAL: ReadonlySet<string> = new Set(['residential', 'living_street']);

// ------------------------------------------------------------------------------------------------ Aufbau

/** Farben der Tonnen: Restmüll (grau), Papier (blau), Bio (braun), Wertstoff (gelb). */
const BIN_COLORS = [0x3a3e42, 0x3a3e42, 0x1e4a8a, 0x5a3a24, 0xd0a820];
const BIKE_COLORS = [0x1a1a1a, 0x2a4a7a, 0x8a1a1a, 0xd8d8d0, 0x2a5a3a, 0x6a6e74, 0xb08a30, 0x3a2a4a];
const SCOOTER_COLORS = [0x6ab83a, 0x2aa89a, 0xe05a8a, 0xe8a020];
const CRATE_COLORS = [0x2a5a2a, 0xc0281f, 0x1e4a8a, 0xd8b030, 0x3a3a3a];
const PARASOL_COLORS = [0xe8e0cc, 0xc0281f, 0x2a4a3a, 0xe8e0cc];
const PLANTERS = ['planter', 'planter2', 'planterbox'];
const CHAIR_TINTS = [0x2f4a3a, 0x2a2e36, 0x6a2a24, 0x3a4a62];

type SignKind = 'oneway' | 'yield' | '30' | 'noparking' | 'crossing';
/** Verkehrsschilder: Modell (Form) und Druck im Atlas. */
const SIGNS: Record<SignKind, { model: string; print: string }> = {
  '30': { model: 'sign_round', print: 'sign:30' },
  noparking: { model: 'sign_round', print: 'sign:noparking' },
  yield: { model: 'sign_triangle', print: 'sign:yield' },
  oneway: { model: 'sign_wide', print: 'sign:oneway' },
  crossing: { model: 'sign_square', print: 'sign:crossing' },
};

export interface StreetInput {
  doors: readonly DoorSpot[];
  shops: readonly ShopFront[];
  /** Stellen der Laternen [x, y, …]. */
  lamps: readonly number[];
}

export function buildStreet(ctx: PropContext, input: StreetInput): StreetResult {
  const { data, occupied } = ctx;
  const counts: Record<string, number> = {};
  const count = (key: string) => {
    counts[key] = (counts[key] ?? 0) + 1;
  };
  const ground = (x: number, y: number) => ctx.groundAt(x, y);
  /** Stellt ein Möbel auf den Boden (lift: Höhe darüber). */
  const put = (id: string, x: number, y: number, heading: number, options?: FurnitureOptions, lift = 0) =>
    ctx.furniture.add(id, x, y, ground(x, y) + lift, heading, options);
  /** Ein Fahrrad: meist ein Stadtrad oder Damenrad, selten ein Wrack. */
  const putBike = (x: number, y: number, heading: number, rng: () => number, lean: number) => {
    const roll = rng();
    const id = roll < 0.05 ? 'bikewreck' : roll < 0.6 ? 'bike' : 'bike2';
    const tint = BIKE_COLORS[Math.floor(rng() * BIKE_COLORS.length)];
    put(id, x, y, heading, { tint, rotX: id === 'bikewreck' ? lean * 1.8 : lean });
    return id;
  };
  /** Ein Bistro-Satz: Tisch mit zwei bis drei Stühlen, Lage lokal zur Blickrichtung des Satzes. */
  const bistroSet = (x: number, y: number, heading: number, rng: () => number, seed: number) => {
    const c = Math.cos(heading);
    const sn = Math.sin(heading);
    const local = (lx: number, lz: number) => ({ x: x + lx * c + lz * sn, y: y + lx * sn - lz * c });
    put(rng() < 0.5 ? 'table' : 'table2', x, y, heading);
    const tint = CHAIR_TINTS[seed % CHAIR_TINTS.length];
    const model = seed % 2 === 0 ? 'chair' : 'chair2';
    const a = local(-0.55, 0);
    const b = local(0.55, 0);
    put(model, a.x, a.y, heading + (rng() - 0.5) * 0.3, { tint });
    put(model, b.x, b.y, heading + Math.PI + (rng() - 0.5) * 0.3, { tint });
    if (rng() < 0.45) {
      const q = local(0, 0.55);
      put(model, q.x, q.y, heading + Math.PI / 2 + (rng() - 0.5) * 0.3, { tint });
    }
  };
  /** Lage neben einer Fassade: s längs (t), out nach außen (n). */
  const along = (x: number, y: number, tx: number, ty: number, nx: number, ny: number, s: number, out: number) => ({
    x: x + tx * s + nx * out,
    y: y + ty * s + ny * out,
  });
  /** Winkel in der Szene, damit lokal +X in Daten-Richtung (dx, dy) zeigt. */
  const headingOf = (dx: number, dy: number) => Math.atan2(dy, dx);
  /** Winkel, damit lokal +Z in Daten-Richtung (dx, dy) zeigt. */
  const facing = (dx: number, dy: number) => Math.atan2(dy, dx) + Math.PI / 2;

  // ---------------------------------------------------------------------------------- an den Haustüren
  input.doors.forEach((door, i) => {
    const rng = keyedRandom(`door:${data.id}:${i}`);
    const tx = -door.ny;
    const ty = door.nx;
    if (rng() < 0.32) {
      // Zwei bis vier Tonnen neben der Tür, an der Wand aufgereiht, Deckel zur Straße.
      const n = 2 + Math.floor(rng() * 2.4);
      const dir = rng() < 0.5 ? 1 : -1;
      for (let k = 0; k < n; k++) {
        const p = along(door.x, door.y, tx, ty, door.nx, door.ny, dir * (1.1 + k * 0.66), -0.15 + rng() * 0.08);
        if (!onSidewalk(ctx, p.x, p.y, 0.2) || !occupied.free(p.x, p.y, 0.3)) break;
        const heading = headingOf(door.nx, door.ny) + (rng() - 0.5) * 0.25;
        put('bin240', p.x, p.y, heading, { tint: BIN_COLORS[Math.floor(rng() * BIN_COLORS.length)] });
        occupied.take(p.x, p.y, 0.35);
        boxCollider(ctx, p.x, p.y, heading, 0.36, 0.3, 'bin');
        count('bins');
      }
    }
    if (rng() < 0.22) {
      // Fahrrad an der Hauswand, längs der Fassade.
      const p = along(door.x, door.y, tx, ty, door.nx, door.ny, (rng() < 0.5 ? -1 : 1) * (2.2 + rng()), -0.05);
      if (onSidewalk(ctx, p.x, p.y, 0.15) && occupied.free(p.x, p.y, 0.6)) {
        const heading = headingOf(tx, ty) + (rng() < 0.5 ? 0 : Math.PI);
        putBike(p.x, p.y, heading, rng, (heading > 0 ? 1 : -1) * 0.12);
        occupied.take(p.x, p.y, 0.6);
        count('bikes');
      }
    }
  });

  // --------------------------------------------------------------------------------- an den Laternen
  for (let i = 0; i < input.lamps.length; i += 2) {
    const x = input.lamps[i];
    const y = input.lamps[i + 1];
    const rng = keyedRandom(`lampside:${data.id}:${i}`);
    const near = ctx.roadGrid.nearest(x, y, 12);
    if (!near) continue;
    const s = near.segment;
    const len = Math.hypot(s.bx - s.ax, s.by - s.ay) || 1;
    const tx = (s.bx - s.ax) / len;
    const ty = (s.by - s.ay) / len;
    const roll = rng();
    if (roll < 0.3) {
      // Fahrrad angeschlossen, an den Mast gelehnt.
      const p = { x: x + tx * 0.45, y: y + ty * 0.45 };
      if (occupied.free(p.x, p.y, 0.5) && onSidewalk(ctx, p.x, p.y, 0.3, 0.2)) {
        const heading = headingOf(tx, ty);
        putBike(p.x, p.y, heading, rng, 0.1);
        occupied.take(p.x, p.y, 0.5);
        count('bikes');
      }
    } else if (roll < 0.55) {
      const p = { x: x - tx * 1.6, y: y - ty * 1.6 };
      if (occupied.free(p.x, p.y, 0.4) && onSidewalk(ctx, p.x, p.y, 0.4, 0.2)) {
        const n = ctx.roadGrid.nearest(p.x, p.y, 12);
        const away = n
          ? Math.atan2(
              p.y - (n.segment.ay + (n.segment.by - n.segment.ay) * n.t),
              p.x - (n.segment.ax + (n.segment.bx - n.segment.ax) * n.t),
            )
          : 0;
        put('litter', p.x, p.y, away + Math.PI / 2);
        occupied.take(p.x, p.y, 0.4);
        postCollider(ctx, p.x, p.y, 0.25, 'litter');
        count('litter');
      }
    }
  }

  // ------------------------------------------------------------- an den Fahrbahnen: Gehweg-Streifen
  /** Punkt auf dem Gehweg neben einer Straße: s längs, off von der Bordsteinkante nach außen, side ±1. */
  const curbside = (line: readonly number[], width: number, s: number, side: number, off: number) => {
    const p = pointAlong(line, s);
    const d = width / 2 + off;
    return {
      x: p.x - p.dy * d * side,
      y: p.y + p.dx * d * side,
      dx: p.dx,
      dy: p.dy,
      nx: -p.dy * side,
      ny: p.dx * side,
    };
  };
  const signals: SignalSpot[] = [];
  data.roads.forEach((road, index) => {
    if (road.class === 'footway' || road.class === 'steps' || road.class === 'cycleway' || road.class === 'rail')
      return;
    if (road.class === 'service') return;
    const total = lineLength(road.line);
    const rng = keyedRandom(`street:${data.id}:${index}`);
    const pedestrian = road.class === 'pedestrian';
    for (const side of [1, -1]) {
      // Schilder am Anfang der Straße, rechts in Fahrtrichtung.
      if (!pedestrian && total > 30) {
        for (const end of [0, 1]) {
          const s = end === 0 ? 7 : total - 7;
          // Ampel an großen Kreuzungen (rechts für den Verkehr, der auf die Kreuzung zufährt), sonst ein Schild
          // (rechts für den Verkehr, der von der Kreuzung in die Straße einbiegt).
          const endPoint = pointAlong(road.line, end === 0 ? 0.5 : total - 0.5);
          const other = ctx.roadGrid.nearest(endPoint.x, endPoint.y, 3, index);
          const crossing = !!other && MAJOR.has(data.roads[other.segment.ref].class) && MAJOR.has(road.class);
          const wanted = (end === 0 ? -1 : 1) * (crossing ? -1 : 1);
          if (side !== wanted) continue;
          const p = curbside(road.line, road.width, s, side, 0.45);
          if (!onSidewalk(ctx, p.x, p.y, 0.4, 0.2) || !occupied.free(p.x, p.y, 1.2)) continue;
          // Richtung, in die das Schild bzw. die Ampel schaut: dem Verkehr entgegen.
          const toward = (end === 0 ? -1 : 1) * (crossing ? -1 : 1);
          const heading = facing(p.dx * toward, p.dy * toward);
          if (crossing) {
            put('signal', p.x, p.y, heading);
            const h = ground(p.x, p.y);
            signals.push({
              x: p.x,
              y: p.y,
              heading: Math.atan2(p.dy * toward, p.dx * toward),
              lights: [h + 3.03, h + 2.75, h + 2.47],
            });
            postCollider(ctx, p.x, p.y, 0.15, 'signal');
            occupied.take(p.x, p.y, 1.2);
            count('signals');
            continue;
          }
          let sign: SignKind | null = null;
          if (road.oneway && end === 0) sign = 'oneway';
          else if (RESIDENTIAL.has(road.class) && other && MAJOR.has(data.roads[other.segment.ref].class))
            sign = rng() < 0.5 ? 'yield' : '30';
          else if (RESIDENTIAL.has(road.class) && rng() < 0.5) sign = '30';
          else if (rng() < 0.3) sign = 'noparking';
          else if (rng() < 0.15) sign = 'crossing';
          if (!sign) continue;
          put(SIGNS[sign].model, p.x, p.y, heading, { prints: { face: SIGNS[sign].print } });
          postCollider(ctx, p.x, p.y, 0.1, 'sign');
          occupied.take(p.x, p.y, 1.0);
          count('signs');
        }
      }
      // Entlang der Straße: Fahrradbügel, Roller, Poller, Kübel, Bänke (in Fußgängerzonen).
      for (let s = 10 + rng() * 14; s < total - 10; s += 12 + rng() * 22) {
        const roll = rng();
        if (pedestrian) {
          const p = curbside(road.line, 0, s, side, road.width / 2 - 1.2);
          if (!onSidewalk(ctx, p.x, p.y, 1.0, -10) || !occupied.free(p.x, p.y, 1.2)) continue;
          if (roll < 0.45) {
            put('bench', p.x, p.y, facing(-p.nx, -p.ny));
            boxCollider(ctx, p.x, p.y, headingOf(p.dx, p.dy), 0.9, 0.3, 'bench');
            count('benches');
          } else if (roll < 0.75) {
            put(PLANTERS[Math.floor(rng() * PLANTERS.length)], p.x, p.y, headingOf(p.dx, p.dy));
            postCollider(ctx, p.x, p.y, 0.45, 'planter');
            count('planters');
          } else {
            put('bikestand', p.x, p.y, headingOf(p.nx, p.ny));
            count('stands');
          }
          occupied.take(p.x, p.y, 1.2);
          continue;
        }
        const p = curbside(road.line, road.width, s, side, 0.55);
        if (!onSidewalk(ctx, p.x, p.y, 0.8, 0.3)) continue;
        if (roll < 0.16) {
          // Bügel quer zur Straße, zwei bis vier, ein paar Räder daran.
          const n = 2 + Math.floor(rng() * 3);
          for (let k = 0; k < n; k++) {
            const q = { x: p.x + p.dx * k * 1.0, y: p.y + p.dy * k * 1.0 };
            if (!onSidewalk(ctx, q.x, q.y, 0.8, 0.3) || !occupied.free(q.x, q.y, 0.45)) break;
            put('bikestand', q.x, q.y, headingOf(p.nx, p.ny));
            if (rng() < 0.55) {
              putBike(
                q.x + p.dx * 0.12,
                q.y + p.dy * 0.12,
                headingOf(p.nx, p.ny) + (rng() < 0.5 ? Math.PI : 0),
                rng,
                0,
              );
              count('bikes');
            }
            occupied.take(q.x, q.y, 0.45);
            postCollider(ctx, q.x, q.y, 0.4, 'bikestand');
            count('stands');
          }
        } else if (roll < 0.3) {
          if (!occupied.free(p.x, p.y, 0.6)) continue;
          // E-Roller: meist ordentlich, manchmal umgefallen.
          const fallen = rng() < 0.3;
          const heading = headingOf(p.dx, p.dy) + (rng() - 0.5) * (fallen ? 2 : 0.6);
          put(
            'scooter',
            p.x,
            p.y,
            heading,
            {
              tint: SCOOTER_COLORS[Math.floor(rng() * SCOOTER_COLORS.length)],
              rotX: fallen ? Math.PI / 2 - 0.08 : 0.08,
            },
            fallen ? 0.1 : 0,
          );
          occupied.take(p.x, p.y, 0.6);
          count('scooters');
        } else if (roll < 0.34) {
          // Hydrant am Rand, etwas weiter hinten Verteilerkasten oder Briefkasten.
          if (!occupied.free(p.x, p.y, 0.6)) continue;
          const kind = rng();
          const heading = facing(p.nx, p.ny);
          if (kind < 0.4) {
            put('hydrant', p.x, p.y, heading);
            postCollider(ctx, p.x, p.y, 0.12, 'hydrant');
            count('hydrants');
          } else if (kind < 0.7) {
            put('mailbox', p.x, p.y, heading);
            postCollider(ctx, p.x, p.y, 0.2, 'mailbox');
            count('mailboxes');
          } else if (kind < 0.9) {
            put('cabinet', p.x, p.y, heading);
            boxCollider(ctx, p.x, p.y, headingOf(p.dx, p.dy), 0.6, 0.25, 'cabinet');
            count('cabinets');
          } else {
            put('litterstation', p.x, p.y, heading);
            boxCollider(ctx, p.x, p.y, headingOf(p.dx, p.dy), 0.5, 0.3, 'litterstation');
            count('litterStations');
          }
          occupied.take(p.x, p.y, 0.8);
        } else if (roll < 0.4 && MAJOR.has(road.class)) {
          // Poller an der Bordsteinkante, drei bis fünf.
          const n = 3 + Math.floor(rng() * 3);
          const q0 = curbside(road.line, road.width, s, side, 0.3);
          for (let k = 0; k < n; k++) {
            const q = { x: q0.x + q0.dx * k * 1.6, y: q0.y + q0.dy * k * 1.6 };
            if (!onSidewalk(ctx, q.x, q.y, 0.6, 0.1) || !occupied.free(q.x, q.y, 0.3)) break;
            put('bollard', q.x, q.y, 0);
            occupied.take(q.x, q.y, 0.3);
            postCollider(ctx, q.x, q.y, 0.09, 'bollard');
            count('bollards');
          }
        }
      }
    }
  });

  // ------------------------------------------------------------- vor den Läden: Gastro und Auslagen
  input.shops.forEach((front, i) => {
    const rng = keyedRandom(`shopfront:${data.id}:${i}`);
    const len = Math.hypot(front.bx - front.ax, front.by - front.ay);
    const tx = (front.bx - front.ax) / len;
    const ty = (front.by - front.ay) / len;
    const { shop } = front;
    const at = (s: number, out: number) => along(front.ax, front.ay, tx, ty, front.nx, front.ny, s, out);
    const gastro = shop.interior === 'food' || shop.interior === 'pub' || shop.id === 'cafe' || shop.id === 'eis';
    if (gastro) {
      // Tische vor der Scheibe, je drei Meter einer, Schirme bei Cafés und Eis.
      const umbrellas = shop.id === 'cafe' || shop.id === 'eis' || (shop.interior === 'food' && rng() < 0.4);
      for (let s = 1.2; s < len - 0.8; s += 2.2) {
        const p = at(s, 1.3);
        if (!onSidewalk(ctx, p.x, p.y, 0.3, 0.9) || !occupied.free(p.x, p.y, 0.8)) continue;
        bistroSet(p.x, p.y, headingOf(tx, ty) + (rng() - 0.5) * 0.3, rng, i);
        postCollider(ctx, p.x, p.y, 0.35, 'table');
        occupied.take(p.x, p.y, 0.8);
        count('tables');
        if (umbrellas && s + 2.2 < len) {
          const u = at(s + 1.1, 1.4);
          if (onSidewalk(ctx, u.x, u.y, 0.3, 0.5)) {
            put('parasol', u.x, u.y, rng(), { tint: PARASOL_COLORS[i % PARASOL_COLORS.length] });
            postCollider(ctx, u.x, u.y, 0.05, 'parasol');
          }
        }
      }
      // Lichterkette über der Scheibe, in Bögen zwischen Haken.
      if (shop.night && (shop.interior === 'pub' || shop.id === 'cafe' || rng() < 0.5)) {
        const h0 = CURB + 3.05;
        const hooks = Math.max(2, Math.round(len / 1.6));
        let prev: Vector3 | null = null;
        for (let k = 0; k <= hooks * 6; k++) {
          const f = k / (hooks * 6);
          const local = (f * hooks) % 1;
          const sag = Math.sin(local * Math.PI) * 0.28;
          const p = at(0.1 + f * (len - 0.2), 0.25);
          const point = new Vector3(p.x, h0 - sag, -p.y);
          if (prev) ctx.bins.solid.add(limb(prev, point, 0.006, 0.006, 3), ctx.materials.props, { color: 0x101010 });
          if (k % 2 === 1) {
            ctx.bins.glow.add(new SphereGeometry(0.035, 6, 4), ctx.materials.glowProps, {
              x: point.x,
              y: point.y - 0.03,
              z: point.z,
              color: 0xffcf86,
            });
          }
          prev = point;
        }
        count('lightStrings');
      }
      const board = at(len - 0.4, 0.7);
      if (onSidewalk(ctx, board.x, board.y, 0.3, 0.6) && occupied.free(board.x, board.y, 0.4)) {
        put('aframe', board.x, board.y, facing(-tx, -ty) + 0.3, {
          prints: { face: shop.interior === 'pub' ? 'chalk' : 'menu' },
        });
        occupied.take(board.x, board.y, 0.4);
        count('boards');
      }
    }
    if (shop.interior === 'kiosk') {
      // Auslage: Kisten an der Scheibe, Zeitungsständer, Aufsteller.
      for (let s = 0.4; s < Math.min(len, 3.2); s += 0.45) {
        const p = at(s, 0.3);
        if (!onSidewalk(ctx, p.x, p.y, 0.1, 0.8)) continue;
        if (rng() < 0.25) continue;
        put(`crates${1 + Math.floor(rng() * 3)}`, p.x, p.y, headingOf(tx, ty) + (rng() - 0.5) * 0.15, {
          tint: CRATE_COLORS[Math.floor(rng() * CRATE_COLORS.length)],
        });
        occupied.take(p.x, p.y, 0.25);
        // Die Kisten halten auf, aber nur dort, wo wirklich welche stehen (nicht quer vor einer Tür).
        const a = at(s - 0.25, 0.55);
        const b = at(s + 0.25, 0.55);
        pushCollider(ctx, [a.x, a.y, b.x, b.y], 'crates');
      }
      const n = at(len - 1.0, 0.45);
      if (onSidewalk(ctx, n.x, n.y, 0.1, 0.8) && occupied.free(n.x, n.y, 0.5)) {
        put('news', n.x, n.y, facing(front.nx, front.ny));
        occupied.take(n.x, n.y, 0.5);
        boxCollider(ctx, n.x, n.y, headingOf(tx, ty), 0.45, 0.2, 'news');
      }
      const a = at(len + 0.3, 1.2);
      if (onSidewalk(ctx, a.x, a.y, 0.2, 0.6) && occupied.free(a.x, a.y, 0.4)) {
        put('aframe', a.x, a.y, facing(front.nx, front.ny) - 0.4, { prints: { face: 'standee' } });
        occupied.take(a.x, a.y, 0.4);
      }
      count('kioskDisplays');
    }
  });

  // ------------------------------------------------------- freie Flächen: Litfaßsäulen, Altglas, Bänke
  /** Stellen mit viel Platz: nicht nah an Wand oder Fahrbahn. Gesucht im Raster, sortiert nach Nähe zur Mitte. */
  const open: { x: number; y: number }[] = [];
  for (let y = -data.half + 6; y < data.half - 6; y += 3) {
    for (let x = -data.half + 6; x < data.half - 6; x += 3) {
      if (onSidewalk(ctx, x, y, 3.2, 2.0)) open.push({ x, y });
    }
  }
  open.sort((a, b) => Math.hypot(a.x, a.y) - Math.hypot(b.x, b.y));
  let columns = 0;
  let glassSites = 0;
  for (const spot of open) {
    if (columns < 3 && occupied.free(spot.x, spot.y, 12)) {
      put('column', spot.x, spot.y, keyedRandom(`column:${spot.x}:${spot.y}`)() * 6);
      for (let k = 0; k < 8; k++) {
        const a = (k / 8) * Math.PI * 2;
        const b = ((k + 1) / 8) * Math.PI * 2;
        pushCollider(
          ctx,
          [
            spot.x + Math.cos(a) * 0.75,
            spot.y + Math.sin(a) * 0.75,
            spot.x + Math.cos(b) * 0.75,
            spot.y + Math.sin(b) * 0.75,
          ],
          'column',
        );
      }
      occupied.take(spot.x, spot.y, 2.5);
      columns++;
      count('columns');
      continue;
    }
    if (glassSites < 1 && columns >= 1 && occupied.free(spot.x, spot.y, 4)) {
      const near = ctx.roadGrid.nearest(spot.x, spot.y, 20);
      const dir = near ? Math.atan2(near.segment.by - near.segment.ay, near.segment.bx - near.segment.ax) : 0;
      [0xd8d8d0, 0x2a6a3a, 0x6a4a2a].forEach((color, k) => {
        const x = spot.x + Math.cos(dir) * (k - 1) * 1.45;
        const y = spot.y + Math.sin(dir) * (k - 1) * 1.45;
        put('glasscont', x, y, dir, { tint: color });
        boxCollider(ctx, x, y, dir, 0.66, 0.66, 'glasscont');
      });
      occupied.take(spot.x, spot.y, 3);
      glassSites++;
      count('glassContainers');
    }
  }

  // ------------------------------------------------------------------------------------- Bänke unter Bäumen
  // Eine Bank steht neben einem Baum (Rücken zum Stamm), blickt dorthin, wo am meisten Platz ist, und hat einen Papierkorb
  // daneben. Nie mitten im Laufweg (Wege, Fußgängerzonen), nie an der Fahrbahnkante, nie vor einer Tür und nie mit dem
  // Blick gegen eine Wand. Ein Teil der Bäume bekommt eine, die Auswahl fällt fest aus dem Schlüssel.
  {
    const walkways = new SegmentGrid(12);
    data.roads.forEach((road, i) => {
      if (road.class === 'footway' || road.class === 'pedestrian' || road.class === 'steps')
        walkways.addLine(road.line, i);
    });
    /** Frei zum Sitzen: auf dem Gehweg, nicht am Weg, nicht an der Kante, nicht vor einer Tür. */
    const benchOk = (x: number, y: number) => {
      if (!onSidewalk(ctx, x, y, 0.9, 2.4) || !occupied.free(x, y, 1.1)) return false;
      const way = walkways.nearest(x, y, 6);
      if (way) {
        const road = data.roads[way.segment.ref];
        // Wege brauchen anderthalb Meter, Fußgängerzonen nur den Mittelstreifen (dort läuft man, am Rand sitzt man).
        const keep = road.class === 'pedestrian' ? Math.max(0.5, road.width / 2 - 1.3) : 1.7;
        if (way.d < keep) return false;
      }
      return !input.doors.some((door) => Math.hypot(door.x - x, door.y - y) < 2.4);
    };
    const trees = treeSpots(ctx);
    let placed = 0;
    for (const [index, tree] of trees.entries()) {
      if (placed >= 26) break;
      const rng = keyedRandom(`treebench:${data.id}:${index}`);
      if (rng() > 0.42 || ctx.greens.find(tree.x, tree.y) >= 0) continue;
      let best: { x: number; y: number; angle: number; score: number } | null = null;
      for (let k = 0; k < 8; k++) {
        const angle = (k / 8) * Math.PI * 2 + rng() * 0.3;
        const dx = Math.cos(angle);
        const dy = Math.sin(angle);
        const x = tree.x + dx * 1.9;
        const y = tree.y + dy * 1.9;
        if (!benchOk(x, y)) continue;
        // Wie weit reicht der Blick nach vorn (bis zu zwölf Meter, bis Wand oder Fahrbahn)?
        let reach = 0;
        while (reach < 12 && onSidewalk(ctx, x + dx * (reach + 1.4), y + dy * (reach + 1.4), 0.5, 0.8)) reach++;
        const score = reach + rng() * 0.5;
        if (reach >= 5 && (!best || score > best.score)) best = { x, y, angle, score };
      }
      if (!best) continue;
      const heading = facing(Math.cos(best.angle), Math.sin(best.angle));
      put('bench', best.x, best.y, heading);
      boxCollider(ctx, best.x, best.y, heading, 0.9, 0.3, 'bench');
      occupied.take(best.x, best.y, 1.2);
      count('benches');
      placed++;
      // Papierkorb daneben, an der Seite der Bank.
      const side = rng() < 0.5 ? 1 : -1;
      const bx = best.x - Math.sin(best.angle) * 1.25 * side;
      const by = best.y + Math.cos(best.angle) * 1.25 * side;
      if (rng() < 0.8 && benchOk(bx, by)) {
        put('litter', bx, by, best.angle);
        postCollider(ctx, bx, by, 0.25, 'litter');
        occupied.take(bx, by, 0.5);
        count('litter');
      }
    }
  }

  // ------------------------------------------------------- Baustelle und Paketstation am Rand des Platzes
  let site = false;
  let parcel = false;
  for (const spot of open.slice(Math.floor(open.length * 0.3))) {
    const near = ctx.roadGrid.nearest(spot.x, spot.y, 20);
    const dir = near ? Math.atan2(near.segment.by - near.segment.ay, near.segment.bx - near.segment.ax) : 0;
    if (!site && occupied.free(spot.x, spot.y, 5)) {
      // Absperrgitter, Barke und Leitkegel im Bogen.
      const rng = keyedRandom(`site:${data.id}:${spot.x}:${spot.y}`);
      for (let k = 0; k < 3; k++) {
        const x = spot.x + Math.cos(dir) * (k - 1) * 2.0;
        const y = spot.y + Math.sin(dir) * (k - 1) * 2.0;
        put('fence', x, y, dir);
        boxCollider(ctx, x, y, dir, 1.0, 0.08, 'fence');
      }
      put('barricade', spot.x - Math.sin(dir) * 1.4, spot.y + Math.cos(dir) * 1.4, dir + 0.1);
      boxCollider(ctx, spot.x - Math.sin(dir) * 1.4, spot.y + Math.cos(dir) * 1.4, dir, 0.9, 0.1, 'barricade');
      for (const k of [-1, 1]) {
        put('cone', spot.x + Math.cos(dir) * k * 3.2, spot.y + Math.sin(dir) * k * 3.2, rng() * 6);
      }
      occupied.take(spot.x, spot.y, 4.5);
      site = true;
      count('constructionSites');
      continue;
    }
    if (!parcel && site && occupied.free(spot.x, spot.y, 3)) {
      put('parcel', spot.x, spot.y, dir + Math.PI / 2);
      boxCollider(ctx, spot.x, spot.y, dir + Math.PI / 2, 0.8, 0.3, 'parcel');
      occupied.take(spot.x, spot.y, 2);
      parcel = true;
      count('parcelStations');
    }
    if (site && parcel) break;
  }

  // ------------------------------------------------------------------- Wartehäuschen an den Gleisen
  const railStops: { x: number; y: number }[] = [];
  // Abstand zu JEDEM Gleis, nicht nur zu dem, an dem das Häuschen hängt: Am Platz liegen mehrere Gleise
  // nebeneinander im Pflaster, das Häuschen stand sonst auf dem Nachbargleis.
  const railLines = data.roads.filter((road) => road.class === 'rail').map((road) => road.line);
  const RAIL_CLEAR = 2.0;
  const offRails = (px: number, py: number, margin = RAIL_CLEAR): boolean => {
    for (const line of railLines) {
      for (let i = 2; i < line.length; i += 2) {
        if (segmentDistance(px, py, line[i - 2], line[i - 1], line[i], line[i + 1]).d < margin) return false;
      }
    }
    return true;
  };
  data.roads.forEach((road, index) => {
    if (road.class !== 'rail') return;
    const total = lineLength(road.line);
    const candidates: { s: number; d: number }[] = [];
    for (let s = 10; s < total - 10; s += 4) {
      const p = pointAlong(road.line, s);
      candidates.push({ s, d: Math.hypot(p.x, p.y) });
    }
    candidates.sort((a, b) => a.d - b.d);
    for (const side of [1, -1]) {
      for (const c of candidates.slice(0, 40)) {
        const p = pointAlong(road.line, c.s);
        const off = 3.4;
        const x = p.x - p.dy * off * side;
        const y = p.y + p.dx * off * side;
        if (railStops.some((stop) => Math.hypot(stop.x - x, stop.y - y) < 30)) continue;
        if (!onSidewalk(ctx, x, y, 1.6, -10)) continue;
        // Alle vier Ecken auf dem Gehweg.
        const nx = -p.dy * side;
        const ny = p.dx * side;
        const corners = [
          [2.2, 0.6],
          [-2.2, 0.6],
          [2.2, -0.9],
          [-2.2, -0.9],
        ].every(([a, b]) => {
          const cx = x + p.dx * a + nx * b;
          const cy = y + p.dy * a + ny * b;
          return onSidewalk(ctx, cx, cy, 0.3, -10) && offRails(cx, cy);
        });
        if (!corners || !offRails(x, y) || !occupied.free(x, y, 2.4)) continue;
        // Vorderseite zum Gleis.
        const heading = facing(-nx, -ny);
        put('shelter', x, y, heading, { prints: { ad: `ad:${railStops.length % 4}` } });
        const sx = x + p.dx * 3.0 - nx * 0.3;
        const sy = y + p.dy * 3.0 - ny * 0.3;
        put('stopsign', sx, sy, heading);
        boxCollider(ctx, x + nx * 0.75, y + ny * 0.75, Math.atan2(p.dy, p.dx), 2.1, 0.05, 'shelter');
        postCollider(ctx, sx, sy, 0.08, 'sign');
        occupied.take(x, y, 2.6);
        railStops.push({ x, y });
        count('tramShelters');
        // Fahrkartenautomat neben dem Häuschen.
        const tk = { x: x + p.dx * 2.7 + nx * 0.3, y: y + p.dy * 2.7 + ny * 0.3 };
        if (onSidewalk(ctx, tk.x, tk.y, 0.4, -10) && offRails(tk.x, tk.y) && occupied.free(tk.x, tk.y, 0.6)) {
          put('ticket', tk.x, tk.y, heading);
          boxCollider(ctx, tk.x, tk.y, Math.atan2(p.dy, p.dx), 0.5, 0.25, 'ticket');
          occupied.take(tk.x, tk.y, 0.6);
          count('ticketMachines');
        }
        // Bank und Papierkorb daneben.
        const b = { x: x - p.dx * 3.6, y: y - p.dy * 3.6 };
        if (onSidewalk(ctx, b.x, b.y, 0.6, -10) && offRails(b.x, b.y) && occupied.free(b.x, b.y, 1)) {
          put('bench', b.x, b.y, heading);
          occupied.take(b.x, b.y, 1);
          count('benches');
        }
        break;
      }
    }
    void index;
  });

  // ------------------------------------------------------------ Bushaltestellen: Häuschen und Schild rechts der Fahrbahn
  for (const [, [sx, sy, dx, dy]] of Object.entries(BUS_STOP_POINTS)) {
    // Rechts in Fahrtrichtung: (dy, -dx). Vom Rand der Fahrbahn nach außen den ersten freien Gehwegplatz nehmen.
    for (let off = 3.4; off <= 7.5; off += 0.4) {
      const nx = dy;
      const ny = -dx;
      const x = sx + nx * off;
      const y = sy + ny * off;
      if (!onSidewalk(ctx, x, y, 1.1, 0.2) || !offRails(x, y, 3.2) || !occupied.free(x, y, 2.2)) continue;
      const heading = facing(-nx, -ny);
      put('shelter', x, y, heading, { prints: { ad: `ad:${Math.abs(Math.round(sx)) % 4}` } });
      boxCollider(ctx, x + nx * 0.75, y + ny * 0.75, Math.atan2(dy, dx), 2.1, 0.05, 'shelter');
      // Schild vor dem Häuschen, an der Haltestelle der Front.
      const px = x + dx * 2.9 - nx * 0.2;
      const py = y + dy * 2.9 - ny * 0.2;
      put('stopsign', px, py, heading);
      postCollider(ctx, px, py, 0.08, 'sign');
      occupied.take(x, y, 2.4);
      count('busShelters');
      break;
    }
  }
  return { signals, counts };
}
