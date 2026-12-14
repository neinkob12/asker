// Die Stadtbahn auf dem Ring: Züge in Doppeltraktion (zwei dreiteilige Niederflurwagen, weiß mit roter Schürze, ohne Logo oder Schriftzug) nach
// Fahrplan (tramPlan.ts) in beiden Richtungen, mit Halt an der Haltestelle (Türen öffnen sich sichtbar). Dazu Fahrdraht
// und Masten über den Gleisen, zwei Bahnsteige mit Wartehäuschen, Haltestellenschild mit Namen und Liniennummern und eine
// Abfahrtstafel, die mit dem Fahrplan stimmt. Steht der Spieler im Gleis, bleibt der Zug stehen, bis er weg ist.
//
// Wagenteile (`TRAM_PARTS` in transit.ts): je Wagen `tram_cab`, `tram_mid` (mit Stromabnehmer), `tram_cab`, der Führerstand
// bei +X; das hintere Kopfteil jedes Wagens ist um 180° gedreht. Weiße Scheinwerfer vorn, rote Lichter hinten, in der Mitte
// des Zuges aus (`setVehicleLamps`). Die Türflügel sind `tram_door` (eigene Instanzen, damit sie aufgehen können). Das
// Modell hat Schienenoberkante bei y = 0; die Schiene liegt `RAIL_TOP` über dem Boden.

import {
  BoxGeometry,
  BufferAttribute,
  BufferGeometry,
  CylinderGeometry,
  type BufferGeometry as Geometry,
  type Group,
  LineBasicMaterial,
  LineSegments,
  Matrix4,
  Mesh,
  MeshStandardMaterial,
  type Object3D,
  Quaternion,
  Vector3,
} from 'three';
import type { DynamicColliders } from '../engine/colliders';
import type { SegmentGrid } from '../world/geo';
import type { KiezData } from '../world/types';
import {
  createVehicleMaterial,
  createVehicleMesh,
  NEAR_DISTANCE,
  setVehicleLamps,
  VEHICLE_MODELS,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
} from '../world/vehicles';
import { Polyline } from './geom';
import { merge, part, tube } from './models';
import type { SignBoard } from './signs';
import { createTimetable, type Departure, minutesLabel, sectionSpans, tramAt, tramProfile } from './tramPlan';
import { type Footprint, TRAIN_LENGTH, TRAM_LINES, TRAM_PARTS, TRAM_WIDTH } from './transit';

export interface TramStopSpot {
  x: number;
  y: number;
  /** Blickrichtung zum Gleis (Daten). */
  dx: number;
  dy: number;
  /** Gleis (Richtung), an dem der Platz liegt. */
  line: number;
}

export interface TramView {
  /** Plätze zum Warten auf den Bahnsteigen. */
  readonly spots: TramStopSpot[];
  update(dt: number, time: number, player: { x: number; y: number }, camera: Object3D): void;
  /** Steht ein Zug des Gleises gerade an der Haltestelle? */
  dwelling(track: number): boolean;
  /** Seit wann (Sekunden) ist der letzte Zug des Gleises abgefahren? */
  sinceDeparture(track: number): number;
  /** Wie viele Züge gerade im Ausschnitt sind. */
  readonly active: number;
  /** Die Wagenteile als Rechtecke (für Stöße), aktuell nach dem letzten `update`. */
  footprints(): readonly Footprint[];
  setNight(night: number): void;
  dispose(): void;
}

const UP = new Vector3(0, 1, 0);
const UNIT = new Vector3(1, 1, 1);
const PLATFORM_FROM = 1.45;
const PLATFORM_TO = 3.25;
/** Höhe des Fahrdrahts über dem Gleis (Meter); der Stromabnehmer des Modells reicht bis 5,4. */
const WIRE = 5.5;
/** Mehr als so viele Züge je Gleis gleichzeitig gibt es nicht (der Takt lässt höchstens zwei zu). */
const PER_TRACK = 4;
const DOOR_PLUG = 0.1;
const DOOR_SLIDE = 0.62;
const DOOR_HALF = 0.325;
const DOOR_WALL = 1.3;
/** Höhe der Schienenoberkante über dem Boden (Meter, `LAYERS.rail`). */
const RAIL_TOP = 0.014;
const LEAVES_PER_TRAIN = 32;

interface TrackInfo {
  line: Polyline;
  west: boolean;
  profile: ReturnType<typeof tramProfile>;
}

interface Running {
  dep: Departure;
  /** Verzögerung (Sekunden): Spieler im Gleis oder Zug davor. */
  delay: number;
  dwelling: boolean;
  quads: [number, number];
  cells: [number, number];
}

const smooth = (t: number): number => {
  const k = Math.max(0, Math.min(1, t));
  return k * k * (3 - 2 * k);
};

export function createTramView(
  group: Group,
  data: KiezData,
  options: {
    stop: { x: number; y: number };
    groundAt(x: number, y: number): number;
    collision: SegmentGrid;
    /** Hier trägt jeder sichtbare Wagen sein Rechteck ein (der Spieler läuft nicht durch die Bahn). */
    colliders?: DynamicColliders;
    board: SignBoard;
    key?: string;
  },
): TramView {
  const rails = data.roads.filter((road) => road.class === 'rail').map((road) => new Polyline(road.line));
  const lines = rails.filter((poly) => poly.length > 200).slice(0, 2);
  const disposables: { dispose(): void }[] = [];
  const material = createVehicleMaterial({ lights: true });
  disposables.push(material);
  const board = options.board;

  // ------------------------------------------------------------------------------------------ Gleise und Fahrplan
  const at0 = { x: 0, y: 0, dx: 1, dy: 0 };
  const tracks: TrackInfo[] = lines.map((line) => {
    const stopAt = Math.min(line.length - 5, line.project(options.stop.x, options.stop.y).s + TRAIN_LENGTH / 2);
    const start = line.at(0, at0);
    const end = line.at(line.length, { x: 0, y: 0, dx: 1, dy: 0 });
    return { line, west: end.x < start.x, profile: tramProfile(line.length, stopAt) };
  });
  const timetable = createTimetable({
    lines: TRAM_LINES.length,
    key: options.key ?? data.id,
    tracks: tracks.map((track) => ({
      runTime: track.profile.runTime,
      arrive: track.profile.dwellFrom,
      leave: track.profile.dwellTo,
    })),
  });

  // Je Wagenteil zwei Stufen; die ferne wird ab NEAR_DISTANCE gezeigt. Instanzen für alle Züge in einem Mesh.
  const trains = tracks.length * PER_TRACK;
  const makeMesh = (model: string, lod: 'near' | 'far', count: number): VehicleMesh => {
    const geometry = vehicleGeometry(model, lod);
    const mesh = createVehicleMesh(geometry, material, count);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.frustumCulled = false;
    mesh.visible = false;
    group.add(mesh);
    disposables.push(mesh.geometry);
    return mesh;
  };
  const perTrain = (model: string) => TRAM_PARTS.filter((part) => part.model === model).length;
  const parts = {
    tram_cab: {
      near: makeMesh('tram_cab', 'near', trains * perTrain('tram_cab')),
      far: makeMesh('tram_cab', 'far', trains * perTrain('tram_cab')),
    },
    tram_mid: {
      near: makeMesh('tram_mid', 'near', trains * perTrain('tram_mid')),
      far: makeMesh('tram_mid', 'far', trains * perTrain('tram_mid')),
    },
  };
  const leafMesh = makeMesh('tram_door', 'near', trains * LEAVES_PER_TRAIN);

  // Orte der Zielanzeigen im Modell (Szenenkoordinaten des Modells).
  const frontSign = VEHICLE_MODELS.tram_cab.signs?.find((sign) => sign.id === 'front');
  const doorXs = {
    tram_cab: VEHICLE_MODELS.tram_cab.doors ?? [],
    tram_mid: VEHICLE_MODELS.tram_mid.doors ?? [],
  };

  // ------------------------------------------------------------------------------ Fahrdraht, Masten, Bahnsteige, Häuschen
  const wire: number[] = [];
  const statics: Geometry[] = [];
  const glassParts: Geometry[] = [];
  const spots: TramStopSpot[] = [];
  const at = { x: 0, y: 0, dx: 1, dy: 0 };
  const onBlock = (x: number, y: number) => options.groundAt(x, y) > 0.05;
  const infoBoards: { track: number; cell: number; text: string }[] = [];
  tracks.forEach((track, li) => {
    const { line } = track;
    for (let s = 0; s < line.length; s += 6) {
      const a = line.at(s, { ...at });
      const b = line.at(Math.min(line.length, s + 6), { ...at });
      wire.push(a.x, options.groundAt(a.x, a.y) + WIRE, -a.y, b.x, options.groundAt(b.x, b.y) + WIRE, -b.y);
    }
    // Masten rechts neben dem Gleis, mit Ausleger über den Draht.
    for (let s = 12; s < line.length - 6; s += 34) {
      const p = line.at(s, { ...at });
      const mx = p.x + p.dy * 2.2;
      const my = p.y - p.dx * 2.2;
      if (!onBlock(mx, my)) continue;
      const g = options.groundAt(mx, my);
      statics.push(tube([mx, g, -my], [mx, g + 6.3, -my], 0.09, 0x4a4f55, 8));
      statics.push(
        tube([mx, g + WIRE + 0.2, -my], [p.x - p.dy * 0.3, g + WIRE + 0.2, -(p.y - p.dx * 0.3)], 0.035, 0x4a4f55, 5),
      );
      options.collision.add({ ax: mx - 0.15, ay: my, bx: mx + 0.15, by: my, ref: -1 });
      options.collision.add({ ax: mx, ay: my - 0.15, bx: mx, by: my + 0.15, ref: -1 });
    }
    // Bahnsteig: rechts vom Gleis, so lang wie der Zug am Halt.
    const head = track.profile.stopAt;
    const from = Math.max(0, head - TRAIN_LENGTH - 1.5);
    const to = Math.min(line.length, head + 1);
    for (let s = from; s < to; s += 2) {
      const p = line.at(s + 1, { ...at });
      const mid = (PLATFORM_FROM + PLATFORM_TO) / 2;
      const cx = p.x + p.dy * mid;
      const cy = p.y - p.dx * mid;
      const g = options.groundAt(p.x, p.y);
      const yaw = Math.atan2(p.dy, p.dx);
      statics.push(
        part(new BoxGeometry(2.05, 0.24, PLATFORM_TO - PLATFORM_FROM), 0x8f8d88, {
          x: cx,
          y: g + 0.1,
          z: -cy,
          ry: yaw,
        }),
      );
      // Weiße Kante am Gleis.
      const ex = p.x + p.dy * (PLATFORM_FROM + 0.12);
      const ey = p.y - p.dx * (PLATFORM_FROM + 0.12);
      statics.push(part(new BoxGeometry(2.05, 0.02, 0.18), 0xe9e4cf, { x: ex, y: g + 0.23, z: -ey, ry: yaw }));
    }
    // Wartehäuschen in der Mitte des Bahnsteigs, Schild am Kopfende.
    const middle = line.at((from + to) / 2, { ...at });
    const yaw = Math.atan2(middle.dy, middle.dx);
    const g = options.groundAt(middle.x, middle.y) + 0.22;
    const wallOff = PLATFORM_TO - 0.25;
    const wx = middle.x + middle.dy * wallOff;
    const wy = middle.y - middle.dx * wallOff;
    const sx = middle.x + middle.dy * (PLATFORM_FROM + 1.0);
    const sy = middle.y - middle.dx * (PLATFORM_FROM + 1.0);
    const centerX = (wx + sx) / 2;
    const centerY = (wy + sy) / 2;
    statics.push(part(new BoxGeometry(4.2, 0.08, 1.9), 0x55595f, { x: centerX, y: g + 2.45, z: -centerY, ry: yaw }));
    for (const k of [-1.9, 1.9]) {
      statics.push(
        tube(
          [wx + middle.dx * k, g, -(wy + middle.dy * k)],
          [wx + middle.dx * k, g + 2.45, -(wy + middle.dy * k)],
          0.045,
          0x3a3e44,
          6,
        ),
      );
    }
    statics.push(
      part(new BoxGeometry(2.4, 0.06, 0.38), 0x6a5038, {
        x: wx - middle.dy * 0.35,
        y: g + 0.45,
        z: -(wy - middle.dx * 0.35),
        ry: yaw,
      }),
    );
    glassParts.push(part(new BoxGeometry(3.9, 2.1, 0.04), 0xffffff, { x: wx, y: g + 1.2, z: -wy, ry: yaw }));
    options.collision.add({
      ax: wx - middle.dx * 2,
      ay: wy - middle.dy * 2,
      bx: wx + middle.dx * 2,
      by: wy + middle.dy * 2,
      ref: -1,
    });
    // Haltestellenschild: gelbe Scheibe mit grünem H am Mast (wie überall in Deutschland, kein Zeichen eines Unternehmens),
    // darunter eine Tafel mit dem Namen und den Liniennummern (beide Seiten, quer zum Gleis lesbar von der Bahn her).
    const signS = Math.min(line.length, to - 1.5);
    const sp = line.at(signS, { ...at });
    const px = sp.x + sp.dy * (PLATFORM_TO - 0.4);
    const py = sp.y - sp.dx * (PLATFORM_TO - 0.4);
    const pg = options.groundAt(sp.x, sp.y) + 0.22;
    statics.push(tube([px, pg, -py], [px, pg + 3.1, -py], 0.04, 0x8d9196, 6));
    const disc = part(new CylinderGeometry(0.28, 0.28, 0.03, 20), 0xf2c94a, { rx: Math.PI / 2, ry: yaw + Math.PI / 2 });
    disc.translate(px, pg + 2.85, -py);
    statics.push(disc);
    for (const [w, h, ox, oy] of [
      [0.05, 0.3, -0.08, 0],
      [0.05, 0.3, 0.08, 0],
      [0.16, 0.05, 0, 0],
    ] as const) {
      for (const sideSign of [1, -1]) {
        const bar = part(new BoxGeometry(w, h, 0.02), 0x1e7a3a, { ry: yaw + Math.PI / 2 });
        // Auf beiden Seiten der Scheibe.
        bar.translate(
          px + Math.cos(yaw + Math.PI / 2) * ox + middle.dx * 0.02 * sideSign,
          pg + 2.85 + oy,
          -(py + Math.sin(yaw + Math.PI / 2) * ox) - middle.dy * 0.02 * sideSign,
        );
        statics.push(bar);
      }
    }
    const plateCell = board.plateCell(
      'Chlodwigplatz',
      TRAM_LINES.map((l) => l.id),
    );
    placeBoardQuads(board, plateCell, [px, pg + 2.3, -py], [sp.dx, 0, -sp.dy], 0.86, 0.32);
    // Abfahrtstafel: Mast mit Gehäuse beim Häuschen, Anzeige zu beiden Seiten (längs des Bahnsteigs lesbar).
    const bp = line.at((from + to) / 2 + 3.9, { ...at });
    const bx = bp.x + bp.dy * (PLATFORM_FROM + 1.35);
    const by = bp.y - bp.dx * (PLATFORM_FROM + 1.35);
    const bg = options.groundAt(bp.x, bp.y) + 0.22;
    statics.push(tube([bx, bg, -by], [bx, bg + 2.55, -by], 0.045, 0x3a3e44, 6));
    statics.push(part(new BoxGeometry(0.12, 0.42, 0.92), 0x1d1f23, { x: bx, y: bg + 2.3, z: -by, ry: yaw }));
    const cell = board.boardCell();
    placeBoardQuads(board, cell, [bx, bg + 2.3, -by], [bp.dx, 0, -bp.dy], 0.84, 0.31, 0.065);
    infoBoards.push({ track: li, cell, text: '' });
    // Warteplätze vor dem Häuschen, Blick zum Gleis.
    for (const k of [-1.4, -0.3, 0.9, 2.6, -2.9]) {
      const q = line.at((from + to) / 2 + k, { ...at });
      spots.push({
        x: q.x + q.dy * (PLATFORM_FROM + 0.85),
        y: q.y - q.dx * (PLATFORM_FROM + 0.85),
        dx: -q.dy,
        dy: q.dx,
        line: li,
      });
    }
  });
  const wireGeometry = new BufferGeometry();
  wireGeometry.setAttribute('position', new BufferAttribute(new Float32Array(wire), 3));
  const wireMaterial = new LineBasicMaterial({ color: 0x1b1d20 });
  const wires = new LineSegments(wireGeometry, wireMaterial);
  group.add(wires);
  disposables.push(wireGeometry, wireMaterial);
  const staticMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.7, metalness: 0.15 });
  const glassMaterial = new MeshStandardMaterial({
    vertexColors: true,
    color: 0x9fb4c4,
    roughness: 0.1,
    metalness: 0.2,
    transparent: true,
    opacity: 0.28,
    depthWrite: false,
  });
  for (const [parts, mat, shadow] of [
    [statics, staticMaterial, true],
    [glassParts, glassMaterial, false],
  ] as const) {
    if (parts.length === 0) continue;
    const geometry = merge(parts as Geometry[]);
    const mesh = new Mesh(geometry, mat);
    mesh.castShadow = shadow;
    mesh.receiveShadow = shadow;
    group.add(mesh);
    disposables.push(geometry);
  }
  disposables.push(staticMaterial, glassMaterial);

  // ------------------------------------------------------------------------------------------------------- Ablauf
  const running = new Map<number, Running>();
  const freeQuads: number[] = [];
  const takeQuad = (): number => freeQuads.pop() ?? board.quad();
  const since = tracks.map(() => 1e3);
  const standing = tracks.map(() => false);
  const feet: Footprint[] = [];
  const p0 = { x: 0, y: 0, dx: 1, dy: 0 };
  const p1 = { x: 0, y: 0, dx: 1, dy: 0 };
  const matrix = new Matrix4();
  const leafMatrix = new Matrix4();
  const rotation = new Quaternion();
  const position = new Vector3();
  const offset = new Vector3();
  const corners = [new Vector3(), new Vector3(), new Vector3(), new Vector3()] as [Vector3, Vector3, Vector3, Vector3];
  let activeCount = 0;
  let lastTime = 0;
  const shift = new Matrix4();

  /** Setzt eine Zielanzeige des Modells (Ort `sign` im Modell) mit der Matrix des Wagenteils in die Welt. */
  const placeSign = (quad: number, sign: NonNullable<typeof frontSign>, world: Matrix4) => {
    const n = new Vector3(...sign.n).normalize();
    const up = new Vector3(0, 1, 0).addScaledVector(n, -n.y).normalize();
    const right = new Vector3().crossVectors(up, n).normalize();
    const c = new Vector3(...sign.p);
    const hw = sign.w / 2;
    const hh = sign.h / 2;
    const set = (target: Vector3, sx: number, sy: number) =>
      target
        .copy(c)
        .addScaledVector(right, sx * hw)
        .addScaledVector(up, sy * hh)
        .applyMatrix4(world);
    set(corners[0], -1, -1);
    set(corners[1], 1, -1);
    set(corners[2], 1, 1);
    set(corners[3], -1, 1);
    board.setCorners(quad, corners);
  };

  const release = (run: Running) => {
    for (const q of run.quads) {
      board.hide(q);
      freeQuads.push(q);
    }
  };

  return {
    spots,
    get active() {
      return activeCount;
    },
    dwelling(track) {
      return standing[track] ?? false;
    },
    sinceDeparture(track) {
      return since[track] ?? 1e3;
    },
    footprints() {
      return feet;
    },
    setNight(value) {
      material.setNight(value);
      timetable.setNight(value, lastTime);
    },
    update(dt, time, player, camera) {
      lastTime = time;
      timetable.extend(time + 420);
      activeCount = 0;
      feet.length = 0;
      const used = { tram_cab: [0, 0], tram_mid: [0, 0], leaves: 0 };
      const live = new Set<number>();
      tracks.forEach((track, ti) => {
        since[ti] += dt;
        let anyStanding = false;
        const deps = timetable.trainsOn(ti, time).slice(-PER_TRACK);
        let leaderTail = Number.POSITIVE_INFINITY;
        deps.forEach((dep) => {
          live.add(dep.id);
          let run = running.get(dep.id);
          if (!run) {
            run = { dep, delay: 0, dwelling: false, quads: [takeQuad(), takeQuad()], cells: [-1, -1] };
            running.set(dep.id, run);
            const line = TRAM_LINES[dep.line];
            const dest = track.west ? line.west : line.east;
            run.cells = [board.ledCell(line.id, dest), board.ledCell(line.id, '')];
            board.setCell(run.quads[0], run.cells[0]);
            board.setCell(run.quads[1], run.cells[1]);
          }
          let state = tramAt(track.profile, time - dep.spawn - run.delay);
          // Der Zug davor ist noch nicht weg, oder der Spieler steht im Gleis: Zug hält an.
          if (state.active && state.speed > 0) {
            const head = track.line.at(state.s, p0);
            const rx = player.x - head.x;
            const ry = player.y - head.y;
            const ahead = rx * head.dx + ry * head.dy;
            const lateral = Math.abs(rx * head.dy - ry * head.dx);
            const brake = (state.speed * state.speed) / 2.4;
            const blocked = ahead > 0 && ahead < 22 && lateral < 1.9;
            const tooClose = state.s > leaderTail - 8 - brake;
            if (blocked || tooClose) {
              run.delay += dt;
              state = tramAt(track.profile, time - dep.spawn - run.delay);
            }
          }
          if (state.active) leaderTail = state.s - TRAIN_LENGTH;
          if (run.dwelling && !state.dwelling) since[ti] = 0;
          run.dwelling = state.dwelling;
          if (state.dwelling) anyStanding = true;
          if (!state.active) {
            board.hide(run.quads[0]);
            board.hide(run.quads[1]);
            return;
          }
          activeCount++;
          const spans = sectionSpans(state.s);
          let frontSection: Matrix4 | null = null;
          let rearSection: Matrix4 | null = null;
          spans.forEach((span, k) => {
            const part = TRAM_PARTS[k];
            const a = track.line.at(span.front, p0);
            const b = track.line.at(span.back, p1);
            const cx = (a.x + b.x) / 2;
            const cy = (a.y + b.y) / 2;
            let yaw = Math.atan2(a.y - b.y, a.x - b.x);
            const rotated = part.rotated;
            if (rotated) yaw += Math.PI;
            const g = options.groundAt(cx, cy) + RAIL_TOP;
            // Nur Teile ganz auf der Strecke (am Ende gestaucht sähe man sie sonst als Stummel).
            const visible = span.back >= 0 && span.front <= track.line.length;
            const dxs = (a.x - b.x) / (Math.hypot(a.x - b.x, a.y - b.y) || 1);
            const dys = (a.y - b.y) / (Math.hypot(a.x - b.x, a.y - b.y) || 1);
            if (visible && options.colliders)
              options.colliders.addBox(cx, cy, yaw, part.length / 2, TRAM_WIDTH / 2, {
                id: -1000 - dep.id * 8 - k,
                vx: a.dx * state.speed,
                vy: a.dy * state.speed,
              });
            if (visible)
              feet.push({
                x: cx,
                y: cy,
                dx: dxs,
                dy: dys,
                halfLength: part.length / 2,
                halfWidth: TRAM_WIDTH / 2,
                kind: 'tram',
              });
            rotation.setFromAxisAngle(UP, yaw);
            matrix.compose(position.set(cx, g, -cy), rotation, UNIT);
            if (k === 0) frontSection = matrix.clone();
            if (k === TRAM_PARTS.length - 1) rearSection = matrix.clone();
            if (!visible) return;
            const close = Math.hypot(cx - camera.position.x, -cy - camera.position.z) < NEAR_DISTANCE + part.length / 2;
            const mesh = parts[part.model][close ? 'near' : 'far'];
            const slot = used[part.model][close ? 0 : 1]++;
            mesh.setMatrixAt(slot, matrix);
            // Scheinwerfer vorn, Rücklichter hinten, in der Mitte des Zuges aus.
            setVehicleLamps(mesh, slot, k === 0 ? 1 : k === TRAM_PARTS.length - 1 ? 2 : 3);
            if (close) {
              // Türflügel: je Tür zwei Flügel auf jeder Seite; geöffnet nur auf der Bahnsteigseite (rechts).
              const open = rotated ? -1 : 1;
              for (const side of [1, -1]) {
                const opened = side === open ? state.doors : 0;
                const plug = smooth(opened / 0.35) * DOOR_PLUG;
                const slide = smooth((opened - 0.3) / 0.7) * DOOR_SLIDE;
                for (const dx of doorXs[part.model]) {
                  for (const leaf of [-1, 1]) {
                    offset.set(dx + leaf * (DOOR_HALF + slide), 0, side * (DOOR_WALL + plug));
                    leafMatrix.copy(matrix).multiply(shift.makeTranslation(offset.x, offset.y, offset.z));
                    leafMesh.setMatrixAt(used.leaves++, leafMatrix);
                  }
                }
              }
            }
          });
          if (frontSection && frontSign) placeSign(run.quads[0], frontSign, frontSection);
          if (rearSection && frontSign) placeSign(run.quads[1], frontSign, rearSection);
        });
        standing[ti] = anyStanding;
      });
      for (const [id, run] of running) {
        if (live.has(id)) continue;
        release(run);
        running.delete(id);
      }
      for (const [mesh, count] of [
        [parts.tram_cab.near, used.tram_cab[0]],
        [parts.tram_cab.far, used.tram_cab[1]],
        [parts.tram_mid.near, used.tram_mid[0]],
        [parts.tram_mid.far, used.tram_mid[1]],
        [leafMesh, used.leaves],
      ] as const) {
        mesh.count = count;
        mesh.visible = count > 0;
        if (count > 0) vehicleMeshChanged(mesh);
      }
      // Abfahrtstafeln: nur neu zeichnen, wenn sich der Text ändert.
      for (const info of infoBoards) {
        const track = tracks[info.track];
        const rows = timetable.upcoming(info.track, time, 3).map((entry) => {
          const line = TRAM_LINES[entry.departure.line];
          const wait = entry.arrival - time;
          return {
            line: line.id,
            dest: track.west ? line.west : line.east,
            time: entry.here ? 'jetzt' : minutesLabel(wait),
          };
        });
        const text = rows.map((row) => `${row.line}|${row.dest}|${row.time}`).join(';');
        if (text !== info.text) {
          info.text = text;
          board.drawDepartures(info.cell, rows);
        }
      }
    },
    dispose() {
      for (const run of running.values()) release(run);
      running.clear();
      for (const mesh of [parts.tram_cab.near, parts.tram_cab.far, parts.tram_mid.near, parts.tram_mid.far, leafMesh])
        group.remove(mesh);
      for (const d of disposables) d.dispose();
    },
  };
}

/**
 * Zwei Tafeln Rücken an Rücken (je eine Seite entlang `along`, gelesen von dort), Mitte `c` in Szenenkoordinaten.
 * `gap` ist der halbe Abstand der Tafeln.
 */
function placeBoardQuads(
  board: SignBoard,
  cell: number,
  c: readonly [number, number, number],
  along: readonly [number, number, number],
  w: number,
  h: number,
  gap = 0.03,
): void {
  const a = new Vector3(...along).normalize();
  for (const sign of [1, -1]) {
    const n = a.clone().multiplyScalar(sign);
    // Zum Betrachter hin (Normale n) ist rechts: oben × n.
    const right = new Vector3().crossVectors(new Vector3(0, 1, 0), n).normalize();
    const center = new Vector3(...c).addScaledVector(n, gap);
    const q = board.quad();
    const set = (sx: number, sy: number) =>
      center
        .clone()
        .addScaledVector(right, (sx * w) / 2)
        .addScaledVector(new Vector3(0, 1, 0), (sy * h) / 2);
    board.setCorners(q, [set(-1, -1), set(1, -1), set(1, 1), set(-1, 1)]);
    board.setCell(q, cell);
  }
}
