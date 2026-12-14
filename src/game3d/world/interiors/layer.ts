// Die Läden zur Laufzeit: Aus den Plänen (plan.ts) entstehen im Nahbereich echte Räume (Netze mit eingebranntem Licht),
// in der Ferne bleibt die gemalte Scheibe. Dazu Öffnungszeiten, die Tür, die sich beim Näherkommen öffnet, Leute hinter
// der Theke, die Kollision und die Antwort auf „Spieler ist innen“ (kein Regen im Raum).

import {
  BufferAttribute,
  BufferGeometry,
  DoubleSide,
  Float32BufferAttribute,
  Group,
  Mesh,
  MeshBasicMaterial,
  type Object3D,
  Vector3,
} from 'three';
import { keyedRandom, lookFor } from '../../../core';
import { createFigure } from '../../people/figure';
import type { Figure } from '../../people/types';
import { SHOPS, shopTile } from '../../textures/tiles';
import type { MoodId } from '../atmosphere';
import type { Segment, SegmentGrid } from '../geo';
import { CURB } from '../ground';
import type { KiezMaterials } from '../materials';
import { MeshBuilder } from '../mesh';
import { paintInteriorAtlas } from './atlas';
import { isOpenAt, OPENING_HOURS } from './hours';
import { bakery } from './kinds/bakery';
import { kiosk } from './kinds/kiosk';
import { laundromat } from './kinds/laundromat';
import { pub } from './kinds/pub';
import { snack } from './kinds/snack';
import { spaeti } from './kinds/spaeti';
import type { PersonSpec, RoomKind } from './kinds/types';
import { type AnimGroup, type BlinkGroup, type Layer, RoomBuilder } from './kit';
import { INNER, type InteriorKind, type InteriorPlan, inRoom, roomToWorld, worldToRoom } from './plan';
import { texRect } from './texLayout';

const KINDS: Readonly<Record<InteriorKind, RoomKind>> = { kiosk, pub, laundromat, snack, bakery, spaeti };

/** Ab diesem Abstand (Meter) zum Raum wird er gebaut und gezeigt; weiter weg bleibt die gemalte Scheibe. */
const NEAR = 40;
const NEAR_HOLD = 46;
/** Ab diesem Abstand entstehen die Leute im Raum. */
const PEOPLE_NEAR = 28;
/** Bis hierher rechnen Figuren und Bewegung. */
const ANIMATE_NEAR = 22;
/** So weit schwingt das Türblatt auf (Bogenmaß). */
const DOOR_OPEN = 1.75;
/** Wie nah man der Tür kommen muss, damit sie aufgeht (Meter, Luftlinie von der Türmitte). */
const DOOR_REACH = 3.4;
/** Aus dieser Nähe zeigt die Anzeige, ob der Laden offen ist, wenn man zur Tür sieht. */
const DOOR_HINT_REACH = 6;
/** Mindestwert von cos(Winkel zwischen Blick und Tür) für den Hinweis (etwa 40°). */
const DOOR_HINT_VIEW = 0.76;
/** Höhe des Rollgitters (bis zur Oberkante der Scheiben) und seine Lage in der Laibung. */
const SHUTTER_HEIGHT = 2.9;
const SHUTTER_V = INNER * 0.5;
/** Fußmatte vor der Tür: Breite, Tiefe (Meter) und Abstand zur Fassade. */
const MAT_WIDTH = 1.0;
const MAT_DEPTH = 0.7;
const MAT_GAP = 0.06;
/** Schild über der Tür (Meter über dem Boden). */
const SIGN_WIDTH = 0.9;
const SIGN_LOW = 2.36;
const SIGN_HIGH = 2.81;

export interface InteriorPrompt {
  /** Taste (leer: nur eine Anzeige, etwa vor einer Ladentür). */
  key: string;
  text: string;
  target: string;
  /** Zusatz nach dem Namen (etwa „offen bis 3 Uhr“). */
  after?: string;
}

export interface Interiors {
  readonly group: Group;
  readonly count: number;
  /** Steht der Spieler gerade in einem Laden (für Regen, Geräusche)? */
  readonly inside: boolean;
  /** Tageszeit als Stunde (0 bis 24): bestimmt, welche Läden offen haben. */
  setHour(hour: number): void;
  setMood(mood: MoodId): void;
  update(dt: number, camera: Object3D): void;
  /** Hinweis für das Fadenkreuz, wenn eine Person im Laden angesehen wird. */
  prompt(): InteriorPrompt | null;
  /** E gedrückt: die angesehene Person grüßt. Gibt true zurück, wenn jemand reagiert hat. */
  interact(): boolean;
  /** Baut sofort alles, was im Umkreis der Kamera liegt (für Bilder). */
  warm(camera: Object3D): void;
  stats(): { rooms: number; built: number; near: number; triangles: number; people: number };
  dispose(): void;
}

interface Person {
  spec: PersonSpec;
  at: { u: number; v: number; facing: number };
  figure: Figure | null;
  /** Wann (Sekunden) das Gesicht wieder in Ruhe soll. */
  calmAt: number;
}

interface AnimState {
  group: AnimGroup;
  local: Float32Array;
  target: BufferAttribute;
  angle: number;
}

interface Entry {
  plan: InteriorPlan;
  kind: RoomKind;
  open: boolean;
  /** Gemalte Scheibe für die Ferne: eine für offen (Atlasbild), eine dunkle für geschlossen. */
  farOpen: Mesh;
  farClosed: Mesh;
  near: boolean;
  room: Group | null;
  solid: Mesh | null;
  glass: Mesh | null;
  solidMat: MeshBasicMaterial | null;
  glassMat: MeshBasicMaterial | null;
  anims: AnimState[];
  blinks: { blink: BlinkGroup; base: Float32Array; target: BufferAttribute }[];
  people: Person[];
  segments: Segment[];
  doorSegment: Segment | null;
  doorClosedAdded: boolean;
  triangles: number;
  distance: number;
  centerX: number;
  centerY: number;
  doorX: number;
  doorY: number;
}

const GLASS_STYLE: Record<MoodId, { color: number; opacity: number; closedColor: number; closedOpacity: number }> = {
  day: { color: 0xb8d0e0, opacity: 0.2, closedColor: 0xa0b8c8, closedOpacity: 0.32 },
  dusk: { color: 0x8aa0b4, opacity: 0.14, closedColor: 0x405060, closedOpacity: 0.4 },
  night: { color: 0x506070, opacity: 0.1, closedColor: 0x101820, closedOpacity: 0.5 },
};
/** Helligkeit des Raums: offen bei Tag etwas gedämpft, geschlossen je nach Tageslicht. */
const LIGHT_LEVEL: Record<MoodId, { open: number; closed: number }> = {
  day: { open: 0.85, closed: 0.5 },
  dusk: { open: 1, closed: 0.2 },
  night: { open: 1, closed: 0.045 },
};

/** Alles, was der Look sonst würfelt und bei Verkäufern stört. */
const CALM_LOOK = {
  mask: 'none',
  scar: 'none',
  bruise: false,
  tattoo: 'none',
  mouthItem: 'none',
  hat: 'none',
} as const;

/** „3 Uhr“, „5:30 Uhr“: Stunde (auch über 24 hinaus) als Uhrzeit des Tages. */
export function hourLabel(hour: number): string {
  const h = ((Math.floor(hour) % 24) + 24) % 24;
  const m = Math.round((hour - Math.floor(hour)) * 60);
  return m === 0 ? `${h} Uhr` : `${h}:${String(m).padStart(2, '0')} Uhr`;
}

/** Der Name auf dem Schild in Schreibweise für die Anzeige („BÜDCHEN AM TOR“ wird „Büdchen am Tor“). */
export function shopLabel(shopId: string): string {
  const sign = SHOPS.find((shop) => shop.id === shopId)?.sign ?? shopId;
  const small = new Set(['am', 'an', 'im', 'zum', 'zur', 'der', 'die', 'das', 'und', 'bei', 'vom']);
  return sign
    .toLocaleLowerCase('de')
    .split(' ')
    .map((word, index) =>
      index > 0 && small.has(word) ? word : word.charAt(0).toLocaleUpperCase('de') + word.slice(1),
    )
    .join(' ');
}

/** Hinweis für die Anzeige vor einer Ladentür: offen mit Schließzeit, oder geschlossen mit Öffnungszeit. */
export function doorPrompt(kind: InteriorKind, shopId: string, hour: number): InteriorPrompt {
  const open = isOpenAt(kind, hour);
  const hours = OPENING_HOURS[kind];
  return {
    key: '',
    text: '',
    target: shopLabel(shopId),
    after: open ? `· offen bis ${hourLabel(hours.close)}` : `· geschlossen, öffnet um ${hourLabel(hours.open)}`,
  };
}

export function createInteriors(
  plans: readonly InteriorPlan[],
  collision: SegmentGrid,
  materials: KiezMaterials,
  options: { hour?: number; mood?: MoodId } = {},
): Interiors {
  const group = new Group();
  group.name = 'interiors';
  let atlasTexture: ReturnType<typeof paintInteriorAtlas> | null = null;
  const interiorAtlas = () => {
    if (!atlasTexture) atlasTexture = paintInteriorAtlas();
    return atlasTexture;
  };
  let hour = options.hour ?? 23.8;
  let mood: MoodId = options.mood ?? 'night';
  let clock = 0;
  let inside = false;
  const eye = new Vector3();
  let eyeX = 0;
  let eyeY = 0;
  let lookX = 0;
  let lookY = 1;
  let target: { entry: Entry; person: Person } | null = null;
  /** Die Ladentür, zu der man gerade hinsieht (für den Hinweis „offen“ oder „geschlossen“). */
  let doorTarget: Entry | null = null;

  const world = (plan: InteriorPlan, u: number, v: number) => roomToWorld(plan, u, v);

  const addSegment = (entry: Entry, ax: number, ay: number, bx: number, by: number): Segment => {
    const segment: Segment = { ax, ay, bx, by, ref: -1 };
    collision.add(segment);
    entry.segments.push(segment);
    return segment;
  };
  const addRoomSegment = (entry: Entry, u0: number, v0: number, u1: number, v1: number): Segment => {
    const a = world(entry.plan, u0, v0);
    const b = world(entry.plan, u1, v1);
    return addSegment(entry, a[0], a[1], b[0], b[1]);
  };
  const addRoomRect = (entry: Entry, u0: number, v0: number, u1: number, v1: number) => {
    addRoomSegment(entry, u0, v0, u1, v0);
    addRoomSegment(entry, u1, v0, u1, v1);
    addRoomSegment(entry, u1, v1, u0, v1);
    addRoomSegment(entry, u0, v1, u0, v0);
  };

  // ---------------------------------------------------------------------------------------- Eintrag je Laden
  const entries: Entry[] = plans.map((plan) => {
    const kind = KINDS[plan.kind];
    const center = world(plan, plan.width / 2, plan.depth / 2);
    const door = world(plan, plan.doorU, 0);
    const entry: Entry = {
      plan,
      kind,
      open: isOpenAt(plan.kind, hour),
      farOpen: new Mesh(),
      farClosed: new Mesh(),
      near: false,
      room: null,
      solid: null,
      glass: null,
      solidMat: null,
      glassMat: null,
      anims: [],
      blinks: [],
      people: [],
      segments: [],
      doorSegment: null,
      doorClosedAdded: false,
      triangles: 0,
      distance: 1e9,
      centerX: center[0],
      centerY: center[1],
      doorX: door[0],
      doorY: door[1],
    };
    buildFar(entry);
    buildCollision(entry);
    return entry;
  });

  // ------------------------------------------------------------------ Erkennbar: Matte, Schild, Rollgitter
  // Fußmatten (fest, ein Netz für alle Läden), Schilder und Rollgitter (ändern sich mit den Öffnungszeiten, wenige
  // Vierecke; sie werden bei Stundenwechsel neu gebaut). Alles zusammen drei Draw Calls für alle Läden.
  const matsMesh = new Mesh(new BufferGeometry(), materials.facade);
  matsMesh.name = 'laeden:matten';
  const shuttersMesh = new Mesh(new BufferGeometry(), materials.facade);
  shuttersMesh.name = 'laeden:rollgitter';
  shuttersMesh.receiveShadow = true;
  const signsMaterial = new MeshBasicMaterial({ vertexColors: true, map: interiorAtlas() });
  const signsMesh = new Mesh(new BufferGeometry(), signsMaterial);
  signsMesh.name = 'laeden:schilder';
  group.add(matsMesh, shuttersMesh, signsMesh);
  buildMats();
  rebuildDynamic();

  /** Eine Matte in der Farbe des Ladens vor jeder Tür (ein flacher Quader, daher kein Flimmern auf dem Pflaster). */
  function buildMats(): void {
    const b = new MeshBuilder(false, true);
    for (const plan of plans) {
      const tile = materials.atlas.tile(`flat:shop:${plan.shopId}`);
      const [x, y] = world(plan, plan.doorU, -(MAT_GAP + MAT_DEPTH / 2));
      b.box(x, y, CURB, MAT_WIDTH, MAT_DEPTH, 0.025, Math.atan2(plan.ty, plan.tx), tile);
    }
    matsMesh.geometry.dispose();
    matsMesh.geometry = b.build();
  }

  /** Rollgitter vor den geschlossenen und Schilder an allen Türen, nach dem Stand der Öffnungszeiten. */
  function rebuildDynamic(): void {
    const shutter = materials.atlas.tile('shutter');
    const closed = new MeshBuilder(false, true);
    const signs = new MeshBuilder(true, false);
    const openRect = texRect('signOpen');
    const closedRect = texRect('signClosed');
    const dim = mood === 'day' ? 0xffffff : mood === 'dusk' ? 0xc8c8c8 : 0x8a8a8a;
    for (const entry of entries) {
      const { plan } = entry;
      const sign = (
        rect: typeof openRect,
        u: number,
        v: number,
        low: number,
        high: number,
        width: number,
        color: number,
      ) => {
        const a = world(plan, u - width / 2, v);
        const c = world(plan, u + width / 2, v);
        signs.quad(
          [a[0], a[1], CURB + low],
          [c[0], c[1], CURB + low],
          [c[0], c[1], CURB + high],
          [a[0], a[1], CURB + high],
          rect,
          0,
          1,
          color,
        );
      };
      if (entry.open) {
        sign(openRect, plan.doorU, INNER - 0.015, SIGN_LOW, SIGN_HIGH, SIGN_WIDTH, 0xffffff);
        continue;
      }
      const FW = plan.fieldWidth;
      for (let f = 0; f < plan.bays; f++) {
        const a = world(plan, f * FW + 0.125, SHUTTER_V);
        const c = world(plan, (f + 1) * FW - 0.125, SHUTTER_V);
        closed.wall(a[0], a[1], c[0], c[1], CURB, CURB + SHUTTER_HEIGHT, shutter);
      }
      sign(closedRect, plan.doorU, SHUTTER_V - 0.02, 1.15, 1.6, SIGN_WIDTH, dim);
    }
    shuttersMesh.geometry.dispose();
    shuttersMesh.geometry = closed.build();
    shuttersMesh.visible = !closed.empty;
    signsMesh.geometry.dispose();
    signsMesh.geometry = signs.build();
    signsMesh.visible = !signs.empty;
  }

  /** Gemalte Scheiben für die Ferne (Fassadenmaterial, dasselbe Bild wie früher) und eine dunkle für „geschlossen“. */
  function buildFar(entry: Entry): void {
    const { plan } = entry;
    const atlas = materials.atlas;
    const dark = atlas.tile('flat:dark');
    const make = (closed: boolean): Mesh => {
      const b = new MeshBuilder(false, true);
      const FW = plan.fieldWidth;
      for (let f = 0; f < plan.bays; f++) {
        const isDoor = f === plan.doorField;
        const tile = closed ? dark : atlas.tile(shopTile(plan.shopId, isDoor ? 'door' : 'glass'));
        const u0 = f * FW + 0.125;
        const u1 = (f + 1) * FW - 0.125;
        const h0 = isDoor ? 0 : 0.5;
        const h1 = 2.875;
        const a = world(plan, u0, INNER);
        const c = world(plan, u1, INNER);
        const share = (u: number) => (u - f * FW) / FW;
        b.wall(a[0], a[1], c[0], c[1], CURB + h0, CURB + h1, tile, share(u0), share(u1), h0 / 3, h1 / 3);
      }
      const mesh = new Mesh(b.build(), materials.facade);
      mesh.receiveShadow = true;
      mesh.name = `laden:${plan.key}:${closed ? 'zu' : 'auf'}`;
      group.add(mesh);
      return mesh;
    };
    entry.farOpen = make(false);
    entry.farClosed = make(true);
  }

  /** Wände des Ladens: die Fassadenkante wird aufgetrennt (Tür), dazu Seiten, Rückwand und Front hinter den Scheiben. */
  function buildCollision(entry: Entry): void {
    const { plan } = entry;
    // Ring-Strecke der Fassade (Haus-Index als ref) entfernen und das Stück außerhalb des Ladens wieder einsetzen.
    const mx = (plan.edgeA[0] + plan.edgeB[0]) / 2;
    const my = (plan.edgeA[1] + plan.edgeB[1]) / 2;
    const half = Math.hypot(plan.edgeB[0] - plan.edgeA[0], plan.edgeB[1] - plan.edgeA[1]) / 2 + 1;
    const found: Segment[] = [];
    collision.near(mx, my, half, (segment) => {
      if (segment.ref !== plan.building || found.includes(segment)) return;
      const same =
        Math.hypot(segment.ax - plan.edgeA[0], segment.ay - plan.edgeA[1]) < 0.01 &&
        Math.hypot(segment.bx - plan.edgeB[0], segment.by - plan.edgeB[1]) < 0.01;
      if (same) found.push(segment);
    });
    if (found.length === 0) return;
    for (const segment of found) collision.remove(segment);
    const start = world(plan, 0, 0);
    const end = world(plan, plan.width, 0);
    addSegment(entry, plan.edgeA[0], plan.edgeA[1], start[0], start[1]);
    addSegment(entry, end[0], end[1], plan.edgeB[0], plan.edgeB[1]);
    const W = plan.width;
    const D = plan.depth;
    const doorL = plan.doorU - plan.doorWidth / 2 - 0.02;
    const doorR = plan.doorU + plan.doorWidth / 2 + 0.02;
    addRoomSegment(entry, 0, INNER, doorL, INNER);
    addRoomSegment(entry, doorR, INNER, W, INNER);
    addRoomSegment(entry, 0, 0, 0, D);
    addRoomSegment(entry, W, 0, W, D);
    addRoomSegment(entry, 0, D, W, D);
    entry.doorSegment = (() => {
      const a = world(plan, doorL, INNER);
      const b = world(plan, doorR, INNER);
      return { ax: a[0], ay: a[1], bx: b[0], by: b[1], ref: -1 };
    })();
    // Möbel: die Rechtecke kennt erst der gebaute Raum; sie werden beim ersten Bauen eingetragen.
  }

  // ---------------------------------------------------------------------------------------- Raum bauen
  function buildRoom(entry: Entry): void {
    const { plan } = entry;
    const rb = new RoomBuilder(plan.width, plan.depth, plan.height);
    entry.kind.build(rb, plan, keyedRandom(`interior:${plan.key}`));
    const room = new Group();
    room.name = `laden:${plan.key}:raum`;
    entry.room = room;
    group.add(room);

    const solidMat = new MeshBasicMaterial({ vertexColors: true, map: interiorAtlas() });
    const glassMat = new MeshBasicMaterial({ transparent: true, depthWrite: false, side: DoubleSide, opacity: 0.2 });
    entry.solidMat = solidMat;
    entry.glassMat = glassMat;

    const toWorld = (layer: Layer, bake: boolean) => {
      const n = layer.count;
      const positions = new Float32Array(n * 3);
      for (let i = 0; i < n; i++) {
        const [x, y] = world(plan, layer.pos[i * 3], layer.pos[i * 3 + 2]);
        positions[i * 3] = x;
        positions[i * 3 + 1] = CURB + layer.pos[i * 3 + 1];
        positions[i * 3 + 2] = -y;
      }
      const geometry = new BufferGeometry();
      geometry.setAttribute('position', new BufferAttribute(positions, 3));
      geometry.setAttribute('uv', new Float32BufferAttribute(layer.uv, 2));
      if (bake) geometry.setAttribute('color', new BufferAttribute(rb.bake(layer), 3));
      // Das Raumsystem spiegelt die Welt: Reihenfolge der Dreiecke umkehren.
      const flipped: number[] = [];
      for (let i = 0; i < layer.index.length; i += 3)
        flipped.push(layer.index[i], layer.index[i + 2], layer.index[i + 1]);
      geometry.setIndex(flipped);
      geometry.computeBoundingSphere();
      return geometry;
    };

    if (rb.solid.count > 0) {
      const geometry = toWorld(rb.solid, true);
      const mesh = new Mesh(geometry, solidMat);
      mesh.name = `laden:${plan.key}:fest`;
      entry.solid = mesh;
      room.add(mesh);
      for (const g of rb.groups.filter((entryGroup) => entryGroup.layer === 'solid')) {
        entry.anims.push(animFor(g, rb.solid, geometry.getAttribute('position') as BufferAttribute));
      }
      const colors = geometry.getAttribute('color') as BufferAttribute;
      for (const blink of rb.blinks) {
        entry.blinks.push({
          blink,
          base: (colors.array as Float32Array).slice(blink.first * 3, (blink.first + blink.count) * 3),
          target: colors,
        });
      }
    }
    if (rb.glass.count > 0) {
      const geometry = toWorld(rb.glass, false);
      const mesh = new Mesh(geometry, glassMat);
      mesh.name = `laden:${plan.key}:glas`;
      mesh.renderOrder = 5;
      entry.glass = mesh;
      room.add(mesh);
      for (const g of rb.groups.filter((entryGroup) => entryGroup.layer === 'glass')) {
        entry.anims.push(animFor(g, rb.glass, geometry.getAttribute('position') as BufferAttribute));
      }
    }
    entry.triangles = rb.triangles();
    for (const c of rb.colliders) addRoomRect(entry, c.u0, c.v0, c.u1, c.v1);
    entry.people = [];
    for (const spot of rb.spots) {
      const spec = entry.kind.people.find((p) => p.role === spot.role);
      if (spec) entry.people.push({ spec, at: { u: spot.u, v: spot.v, facing: spot.facing }, figure: null, calmAt: 0 });
    }
    applyState(entry);
  }

  function animFor(g: AnimGroup, layer: Layer, target: BufferAttribute): AnimState {
    const local = new Float32Array(g.count * 3);
    for (let i = 0; i < g.count; i++) {
      local[i * 3] = layer.pos[(g.first + i) * 3];
      local[i * 3 + 1] = layer.pos[(g.first + i) * 3 + 1];
      local[i * 3 + 2] = layer.pos[(g.first + i) * 3 + 2];
    }
    return { group: g, local, target, angle: 0 };
  }

  /** Dreht die Ecken einer Gruppe um ihren Drehpunkt und schreibt sie in die Welt. */
  function applyAngle(entry: Entry, anim: AnimState, angle: number): void {
    const { plan } = entry;
    const { pivot, axis } = anim.group;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const array = anim.target.array as Float32Array;
    for (let i = 0; i < anim.group.count; i++) {
      let u = anim.local[i * 3] - pivot[0];
      let h = anim.local[i * 3 + 1] - pivot[1];
      let v = anim.local[i * 3 + 2] - pivot[2];
      if (axis === 'h') {
        const nu = u * cos - v * sin;
        v = u * sin + v * cos;
        u = nu;
      } else if (axis === 'u') {
        const nh = h * cos - v * sin;
        v = h * sin + v * cos;
        h = nh;
      } else {
        const nu = u * cos - h * sin;
        h = u * sin + h * cos;
        u = nu;
      }
      const [x, y] = world(plan, u + pivot[0], v + pivot[2]);
      const at = (anim.group.first + i) * 3;
      array[at] = x;
      array[at + 1] = CURB + h + pivot[1];
      array[at + 2] = -y;
    }
    anim.target.needsUpdate = true;
  }

  // ---------------------------------------------------------------------------------------- Zustand
  function applyState(entry: Entry): void {
    const { open } = entry;
    const level = LIGHT_LEVEL[mood][open ? 'open' : 'closed'];
    entry.solidMat?.color.setScalar(level);
    const style = GLASS_STYLE[mood];
    if (entry.glassMat) {
      entry.glassMat.color.set(open ? style.color : style.closedColor);
      entry.glassMat.opacity = open ? style.opacity : style.closedOpacity;
    }
    // Tür: geschlossener Laden sperrt sie ab.
    if (entry.doorSegment) {
      if (!open && !entry.doorClosedAdded) {
        collision.add(entry.doorSegment);
        entry.doorClosedAdded = true;
      } else if (open && entry.doorClosedAdded) {
        collision.remove(entry.doorSegment);
        entry.doorClosedAdded = false;
      }
    }
    setFar(entry);
  }

  function setFar(entry: Entry): void {
    entry.farOpen.visible = !entry.near && entry.open;
    entry.farClosed.visible = !entry.near && !entry.open;
  }

  // ---------------------------------------------------------------------------------------- Leute
  const makePerson = (entry: Entry, person: Person): void => {
    const { spec } = person;
    const look = lookFor(`laden:${entry.plan.key}:${spec.role}`, spec.name, { ...CALM_LOOK, ...spec.look });
    const figure = createFigure(look, `laden:${entry.plan.key}:${spec.role}`);
    figure.setMood(spec.mood);
    const [x, y] = world(entry.plan, person.at.u, person.at.v);
    const du = Math.sin(person.at.facing);
    const dv = Math.cos(person.at.facing);
    const dx = entry.plan.tx * du - entry.plan.nx * dv;
    const dy = entry.plan.ty * du - entry.plan.ny * dv;
    figure.object.position.set(x, CURB, -y);
    figure.object.rotation.y = Math.atan2(dx, -dy);
    figure.setNightLift(mood === 'night' ? 1 : mood === 'dusk' ? 0.5 : 0);
    entry.room?.add(figure.object);
    person.figure = figure;
  };

  // ---------------------------------------------------------------------------------------- Öffentlich
  const interiors: Interiors = {
    group,
    count: entries.length,
    get inside() {
      return inside;
    },
    setHour(next) {
      hour = next;
      let changed = false;
      for (const entry of entries) {
        const open = isOpenAt(entry.plan.kind, hour);
        if (open !== entry.open) {
          entry.open = open;
          changed = true;
          if (entry.room) applyState(entry);
          else setFar(entry);
        }
      }
      if (changed) rebuildDynamic();
    },
    setMood(next) {
      const moodChanged = mood !== next;
      mood = next;
      if (moodChanged) rebuildDynamic();
      for (const entry of entries) {
        if (entry.room) applyState(entry);
        for (const person of entry.people)
          person.figure?.setNightLift(mood === 'night' ? 1 : mood === 'dusk' ? 0.5 : 0);
      }
    },
    update(dt, camera) {
      clock += dt;
      camera.getWorldPosition(eye);
      eyeX = eye.x;
      eyeY = -eye.z;
      // Blickrichtung in Daten-Koordinaten: (−sin yaw, cos yaw).
      lookX = -Math.sin(camera.rotation.y);
      lookY = Math.cos(camera.rotation.y);
      inside = false;
      let peopleBuilt = false;
      target = null;
      doorTarget = null;
      let bestDoor = Number.POSITIVE_INFINITY;
      let bestTarget = 0.9;
      for (const entry of entries) {
        const d = Math.hypot(entry.centerX - eyeX, entry.centerY - eyeY);
        entry.distance = d;
        // Hinweis vor der Tür: nah dran, draußen, zur Tür gesehen.
        const doorDistance = Math.hypot(entry.doorX - eyeX, entry.doorY - eyeY);
        if (doorDistance < DOOR_HINT_REACH && doorDistance < bestDoor && worldToRoom(entry.plan, eyeX, eyeY)[1] < 0.4) {
          const facing = ((entry.doorX - eyeX) * lookX + (entry.doorY - eyeY) * lookY) / Math.max(doorDistance, 0.01);
          if (facing > DOOR_HINT_VIEW || doorDistance < 1.2) {
            bestDoor = doorDistance;
            doorTarget = entry;
          }
        }
        const wantNear = d < (entry.near ? NEAR_HOLD : NEAR);
        if (wantNear !== entry.near) {
          entry.near = wantNear;
          if (wantNear && !entry.room) buildRoom(entry);
          if (entry.room) entry.room.visible = wantNear;
          setFar(entry);
        }
        if (!entry.near || !entry.room) continue;
        if (inRoom(entry.plan, eyeX, eyeY, 0.05)) inside = true;
        const animate = d < ANIMATE_NEAR + entry.plan.width;
        if (animate) {
          // Tür: öffnet sich, wenn man nah ist und der Laden offen hat.
          const doorDistance = Math.hypot(entry.doorX - eyeX, entry.doorY - eyeY);
          const wantOpen = entry.open && doorDistance < DOOR_REACH ? DOOR_OPEN : 0;
          for (const anim of entry.anims) {
            if (anim.group.name === 'door') {
              const next = anim.angle + Math.max(-4.5 * dt, Math.min(4.5 * dt, wantOpen - anim.angle));
              if (next !== anim.angle) {
                anim.angle = next;
                applyAngle(entry, anim, next);
              }
            } else if (anim.group.name.startsWith('spin') && entry.open) {
              const speed = Number.parseFloat(anim.group.name.slice(4)) || 2;
              anim.angle += speed * dt;
              applyAngle(entry, anim, anim.angle);
            }
          }
          for (const { blink, base, target: colors } of entry.blinks) {
            const k = entry.open ? flicker(blink.name, clock) : 0.04;
            const array = colors.array as Float32Array;
            for (let i = 0; i < base.length; i++) array[blink.first * 3 + i] = base[i] * k;
            colors.needsUpdate = true;
          }
        }
        // Leute: bauen (eine pro Bild), grüßen, schauen.
        for (const person of entry.people) {
          if (!person.figure) {
            if (d < PEOPLE_NEAR && !peopleBuilt) {
              makePerson(entry, person);
              peopleBuilt = true;
            }
            continue;
          }
          if (animate) {
            person.figure.update(dt, 0);
            const [px, py] = world(entry.plan, person.at.u, person.at.v);
            const dx = px - eyeX;
            const dy = py - eyeY;
            const dist = Math.hypot(dx, dy);
            person.figure.lookAt(dist < 7 && entry.open ? eye : null);
            if (person.calmAt > 0 && clock > person.calmAt) {
              person.calmAt = 0;
              person.figure.setMood(person.spec.mood);
            }
            // Angesehen und nah genug: Hinweis „Hallo sagen“.
            if (entry.open && dist < 3.2 && dist > 0.1) {
              const cosAngle = (dx * lookX + dy * lookY) / dist;
              if (cosAngle > bestTarget) {
                bestTarget = cosAngle;
                target = { entry, person };
              }
            }
          }
        }
      }
    },
    prompt() {
      if (target) return { key: 'E', text: target.person.spec.prompt, target: target.person.spec.name };
      const door: Entry | null = doorTarget;
      if (!door) return null;
      return doorPrompt(door.plan.kind, door.plan.shopId, hour);
    },
    interact() {
      const person = target?.person;
      const figure = person?.figure;
      if (!person || !figure) return false;
      figure.gesture('wave', 2.2);
      figure.setMood('happy');
      person.calmAt = clock + 2.6;
      return true;
    },
    warm(camera) {
      for (let i = 0; i < 40; i++) interiors.update(0.05, camera);
    },
    stats() {
      let built = 0;
      let near = 0;
      let triangles = 0;
      let people = 0;
      for (const entry of entries) {
        if (entry.room) built++;
        if (entry.near && entry.room) {
          near++;
          triangles += entry.triangles;
        }
        for (const person of entry.people) if (person.figure && entry.near) people++;
      }
      return { rooms: entries.length, built, near, triangles, people };
    },
    dispose() {
      for (const entry of entries) {
        for (const person of entry.people) person.figure?.dispose();
        for (const mesh of [entry.farOpen, entry.farClosed, entry.solid, entry.glass]) mesh?.geometry.dispose();
        entry.solidMat?.dispose();
        entry.glassMat?.dispose();
        for (const segment of entry.segments) collision.remove(segment);
        if (entry.doorSegment && entry.doorClosedAdded) collision.remove(entry.doorSegment);
      }
      for (const mesh of [matsMesh, shuttersMesh, signsMesh]) mesh.geometry.dispose();
      signsMaterial.dispose();
      atlasTexture?.dispose();
      group.parent?.remove(group);
    },
  };
  // Zustand der Ferne setzen.
  for (const entry of entries) setFar(entry);
  return interiors;
}

/** Flackern der Leuchtschilder: meist ruhig, ab und zu ein kurzes Aussetzen. */
function flicker(name: string, t: number): number {
  if (name === 'arcade') return 0.55 + 0.45 * Math.sin(t * 9) * Math.sin(t * 3.1);
  const slow = Math.sin(t * 1.3) * 0.5 + 0.5;
  const cut = Math.sin(t * 17.3 + Math.sin(t * 2.1) * 6);
  return cut > 0.97 ? 0.15 : 0.9 + slow * 0.1;
}
