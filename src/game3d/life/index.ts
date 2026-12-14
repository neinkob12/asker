// Leben auf der Straße (3D-Ableger): Passanten mit Zielen, Szenen und Grüppchen, Verkehr mit Ampeln, die Stadtbahn mit
// Haltestelle, Tauben und Hunde. createLife hängt alles an eine Szene und rechnet es jedes Bild um den Spieler herum.
// Die Logik (Wegnetz, Spuren, Fahrplan, Ausweichen, Schwärme) liegt in reinen Modulen ohne three.js und ist getestet;
// hier wird sie verbunden und ins Bild gebracht.

import { Group, type Object3D, type Scene } from 'three';
import type { DynamicColliders } from '../engine/colliders';
import type { MoodId } from '../world/atmosphere';
import type { Kiez } from '../world/kiez';
import { isTwoWheelerModel } from '../world/twoWheelers';
import { type Box, boxAt } from './bodies';
import { createBusView } from './busView';
import { createCast, FigureClock } from './cast';
import { type CrowdMix, createCrowd, startFlee } from './crowd';
import {
  BODY_RADIUS,
  createFights,
  type FightProbe,
  type PlayerHit,
  type PlayerRef,
  type PunchOptions,
  type PunchResult,
  type StrikeSpec,
} from './fights';
import { createFlocks } from './flock';
import { Polyline } from './geom';
import { GlowPoints } from './glow';
import { buildLanes } from './lanes';
import { PAINTS } from './models';
import { createPigeonsView } from './pigeonsView';
import { CHLODWIGPLATZ_LIFE, type LifePlaces } from './places';
import { createScenes, type ScenePlace } from './scenes';
import { createCrossingSignals } from './signals';
import { createSignBoard } from './signs';
import { type TrafficMix, VEHICLE_SPECS } from './traffic';
import { createTrafficView } from './trafficView';
import { createTrafficWorld } from './trafficWorld';
import { createTramView, type TramView } from './tramView';
import type { Footprint } from './transit';
import { createWalkSetup } from './walkEnv';
import { createWalkersView } from './walkersView';

export interface LifeOptions {
  /** Schlüssel für allen Zufall (gleicher Schlüssel = gleiches Leben). */
  key?: string;
  /** Orte des Kiezes (Plätze, Haltestelle, Szenen). */
  places?: LifePlaces;
  /** Stellen, die frei bleiben (z. B. die Figurenreihe des Labors). */
  keepClear?: readonly { x: number; y: number; r: number }[];
  /**
   * Hier trägt das Leben jedes Bild seine festen Körper ein (Autos, Räder, Bahn, Passanten, Hunde), damit der Spieler
   * nicht hindurchläuft (engine/colliders.ts, PlayerWorld.dynamic).
   */
  colliders?: DynamicColliders;
}

/** Kennung des Spielerautos unter den beweglichen Hindernissen (das eigene Auto überspringt sie bei der Kollision). */
export const PLAYER_CAR_ID = -9000;
/** Ab diesem Tempo (m/s) wirft das Spielerauto Passanten um, statt an ihnen anzuhalten. */
export const RUN_OVER_SPEED = 1.1;

/** Das Auto, das der Spieler fährt: Das Leben bremst davor, weicht ihm aus und merkt sich seine Körper. */
export interface PlayerCar {
  x: number;
  y: number;
  heading: number;
  /** Halbe Länge und halbe Breite. */
  hx: number;
  hz: number;
  /** Tempo in Weltkoordinaten (m/s). */
  vx: number;
  vy: number;
  /** Wie viele Passanten das Fahrzeug seit dem letzten Lesen getroffen hat; wer es liest, setzt es auf 0 zurück. */
  struck?: number;
}

/** Ein Auto im Verkehr, das der Spieler nehmen könnte. */
export interface TrafficCar {
  id: number;
  kind: string;
  x: number;
  y: number;
  heading: number;
  hx: number;
  hz: number;
  speed: number;
}

/** Ein Auto, das der Spieler aus dem Verkehr genommen hat (Fahrer ist ausgestiegen und läuft weg). */
export interface TakenCar {
  kind: string;
  /** Lack (sRGB-Hex). */
  paint: number;
  x: number;
  y: number;
  heading: number;
  speed: number;
}

export interface LifeStats {
  /** Leute im Bild (Passanten mit Figur und Leute in Szenen). */
  people: number;
  /** Fahrzeuge (Autos, Räder, Roller) und Züge. */
  vehicles: number;
  trams: number;
  pigeons: number;
  /** Knoten im Wegnetz und Fahrspuren (zur Kontrolle). */
  walkNodes: number;
  lanes: number;
}

export interface Life {
  /** Sind alle Figuren gebaut? (Vorher fehlen Passanten im Bild.) */
  readonly ready: boolean;
  readonly stats: LifeStats;
  readonly group: Group;
  update(dt: number, camera: Object3D): void;
  setMood(mood: MoodId, rain: boolean): void;
  /**
   * Spult die Simulation um `seconds` vor (feste Schritte, ohne Bild) und hält sie dann an: ein fester Zustand der
   * Straße für Bilder (Labor: &zeitpunkt=). Baut vorher alle Figuren.
   */
  advance(seconds: number, camera: Object3D): void;
  /** Aktuelle Rechtecke von Bahn und Bus (für Stöße mit dem Spieler). */
  footprints(): Footprint[];
  /** Die Stadtbahn (für das Mitfahren, life/tramRide.ts). */
  readonly tram: TramView;
  /** Fahrzeuge im Verkehr (Autos, Räder und Roller), die stehen oder fahren, im Umkreis um einen Punkt. */
  trafficCars(x: number, y: number, radius: number): TrafficCar[];
  /**
   * Nimmt ein Auto aus dem Verkehr (der Spieler steigt ein): Der Fahrer steigt links aus und rennt auf dem Wegnetz davon.
   * Gibt null zurück, wenn es das Auto nicht mehr gibt.
   */
  takeTrafficCar(id: number): TakenCar | null;
  /** Das Auto des Spielers (oder null, wenn er zu Fuß geht). Das Objekt darf jedes Bild verändert werden. */
  setPlayerCar(car: PlayerCar | null): void;
  /** Angehalten (nach advance) oder wieder laufen lassen. */
  setFrozen(frozen: boolean): void;
  /** Ein Schlag des Spielers von (x, y) mit Blick yaw: trifft, wer davor steht (life/fights.ts). */
  punch(player: { x: number; y: number; yaw: number; pitch?: number }, options?: PunchOptions): PunchResult;
  /**
   * Ein Treffer von außen mit Ort, Richtung und Wucht (Daten-Koordinaten; Jab 0,3, schwerer Schlag 0,6, Auto ab Tempo
   * etwa 0,2 + 0,07 · m/s, ab 0,8 bewusstlos, ab 1,1 tot): `source: 'fist' | 'vehicle'`. Trifft den nächsten im Umkreis.
   */
  strike(spec: StrikeSpec): PunchResult;
  /** Alle Figuren, die man schlagen kann (Ort, Phase, Blickrichtung); zum Ausprobieren. */
  people(): { x: number; y: number; phase: string; key: string; heading: number }[];
  /** Der Spieler deckt sich (Block): Gegenschläge werden abgefangen. */
  setBlocking(on: boolean): void;
  /** Der Spieler liegt am Boden: Angreifer lassen ab. */
  setPlayerDown(on: boolean): void;
  /** Schläge der Gegner auf den Spieler seit dem letzten Aufruf (leert die Liste). */
  takePlayerHits(): PlayerHit[];
  /** Messpunkte der Figuren im Kampf (Proben und Tests). */
  inspectFights(): FightProbe[];
  /** Wie viele Figuren gerade in einer Schlägerei-Reaktion sind, wie viele reglos liegen, wie viele den Spieler angreifen. */
  readonly reacting: number;
  readonly lying: number;
  readonly attackers: number;
  dispose(): void;
}

const CROWD_MIX: Readonly<Record<MoodId, CrowdMix>> = {
  day: {
    count: 36,
    kinds: { stroll: 4, shopper: 3, dog: 1.5, jogger: 1, stroller: 1.1, phone: 2, couple: 1.7, elder: 1.6 },
  },
  dusk: {
    count: 30,
    kinds: { stroll: 4, shopper: 2, dog: 1.6, jogger: 1, stroller: 0.5, phone: 2, couple: 2.2, elder: 0.8 },
  },
  night: { count: 15, kinds: { stroll: 4, dog: 0.9, jogger: 0.3, phone: 2.5, couple: 2.4, elder: 0.2 } },
};
const TRAFFIC_MIX: Readonly<Record<MoodId, TrafficMix>> = {
  day: { cars: 18, bikes: 6 },
  dusk: { cars: 16, bikes: 4 },
  night: { cars: 9, bikes: 2 },
};
const NIGHT_LIFT: Readonly<Record<MoodId, number>> = { night: 1, dusk: 0.5, day: 0 };
/** Fester Schritt der Simulation beim Vorspulen. */
const ADVANCE_STEP = 1 / 20;

export function createLife(scene: Scene, kiez: Kiez, options: LifeOptions = {}): Life {
  const key = options.key ?? kiez.data.id;
  const places = options.places ?? CHLODWIGPLATZ_LIFE;
  const data = kiez.data;
  const group = new Group();
  group.name = 'life';
  scene.add(group);

  // ------------------------------------------------------------------------------------- Umgebung der Fußgänger
  const keepClear = options.keepClear ?? [];
  const walk = createWalkSetup(kiez, places, keepClear);
  const { env, graph, onBlock, standable } = walk;

  // ------------------------------------------------------------------------------------------- Simulationen
  const lanes = buildLanes(data.roads, { half: data.half, lights: places.lights });
  const crowd = createCrowd(graph, env, key, {
    onRoad: (x, y) => !onBlock(x, y),
    hotspots: places.plazas,
    signal: createCrossingSignals(lanes.lights),
    doors: kiez.buildings.doors,
    fronts: kiez.buildings.shops.map((f) => ({
      x: (f.ax + f.bx) / 2,
      y: (f.ay + f.by) / 2,
      nx: f.nx,
      ny: f.ny,
    })),
  });
  const world = createTrafficWorld({
    net: lanes,
    half: data.half,
    key,
    rails: data.roads.filter((road) => road.class === 'rail').map((road) => new Polyline(road.line)),
    stop: { x: places.stop[0], y: places.stop[1] },
  });
  const traffic = world.traffic;
  const buses = world.buses;
  /** Nächste freie Stelle (Spirale) um einen Punkt, mit Abstand zu Hindernissen. */
  const freeSpot = (x: number, y: number, clearance: number): { x: number; y: number } | null => {
    for (let r = 0; r <= 7; r += 0.5) {
      const steps = Math.max(1, Math.round(r * 4));
      for (let k = 0; k < steps; k++) {
        const a = (k / steps) * Math.PI * 2;
        const px = x + Math.cos(a) * r;
        const py = y + Math.sin(a) * r;
        if (standable(px, py, clearance)) return { x: px, y: py };
      }
    }
    return null;
  };
  const pigeonSpots = places.pigeons
    .map(([x, y]) => freeSpot(x, y, 1.2))
    .filter((spot): spot is { x: number; y: number } => spot !== null);
  const flocks = createFlocks(pigeonSpots, places.flocks, key, (x, y) => standable(x, y, 0.3));

  // ------------------------------------------------------------------------------------------------- Bild
  const cast = createCast(group);
  const clock = new FigureClock();
  const glows = new GlowPoints(160, 0.09);
  group.add(glows.object);
  const board = createSignBoard(64);
  group.add(board.object);
  const tram = createTramView(group, data, {
    stop: { x: places.stop[0], y: places.stop[1] },
    groundAt: kiez.groundAt,
    ground: kiez.ground,
    collision: kiez.collision,
    colliders: options.colliders,
    board,
    key,
    sim: world.tram,
  });
  const busView = createBusView(group, lanes, buses, board, kiez.groundAt);
  const walkersView = createWalkersView(group, cast, clock, kiez.groundAt);
  const trafficView = createTrafficView(group, lanes, cast, clock, kiez.groundAt);
  const pigeonsView = createPigeonsView(
    group,
    places.flocks.reduce((a, b) => a + b, 0),
  );

  // Szenen: an Läden (Ladenfront aus den Häusern) oder an freien Orten.
  const scenePlaces: ScenePlace[] = [];
  for (const plan of places.scenes) {
    if (plan.kind === 'stop') {
      const spots = tram.spots.filter((spot) => spot.line === plan.line);
      if (spots.length === 0) continue;
      scenePlaces.push({
        kind: 'stop',
        key: plan.key,
        x: spots[0].x,
        y: spots[0].y,
        fx: spots[0].dx,
        fy: spots[0].dy,
        when: plan.when,
        size: plan.size,
        spots,
      });
      continue;
    }
    let anchor: { x: number; y: number; fx: number; fy: number } | null = null;
    if (plan.shop) {
      let best = Number.POSITIVE_INFINITY;
      for (const front of kiez.buildings.shops) {
        if (front.shop.id !== plan.shop) continue;
        const mx = (front.ax + front.bx) / 2;
        const my = (front.ay + front.by) / 2;
        const d = Math.hypot(mx - plan.near[0], my - plan.near[1]);
        if (d >= best) continue;
        const out = plan.out ?? 1.2;
        const spot = freeSpot(mx + front.nx * out, my + front.ny * out, 0.45);
        if (!spot) continue;
        best = d;
        // Die Leute sehen zum Laden (gegen die Richtung nach außen).
        anchor = { x: spot.x, y: spot.y, fx: -front.nx, fy: -front.ny };
      }
    }
    if (!anchor && !plan.shop) {
      const spot = freeSpot(plan.near[0], plan.near[1], 1.4);
      const [fx, fy] = plan.facing ?? [1, 0];
      const len = Math.hypot(fx, fy) || 1;
      if (spot) anchor = { x: spot.x, y: spot.y, fx: fx / len, fy: fy / len };
    }
    if (!anchor) continue;
    // Schlange: Die Reihe läuft an der Front entlang; ist dort kein Platz, wird sie kürzer.
    scenePlaces.push({ kind: plan.kind, key: plan.key, ...anchor, when: plan.when, size: plan.size });
  }
  const scenes = createScenes(group, scenePlaces, clock, kiez.groundAt);
  const fights = createFights({ crowd, walkersView, scenes, groundAt: kiez.groundAt });
  const playerRef: PlayerRef = { x: 0, y: 0, yaw: 0, pitch: 0 };

  // ------------------------------------------------------------------------------------------------ Ablauf
  let mood: MoodId = 'night';
  let rain = false;
  let night = 1;
  let time = 0;
  let frozen = false;
  let filled = false;
  /** Verkehr rechnet in festen Schritten; das Bild interpoliert dazwischen. */
  let scenesBuilt = false;
  const player = { x: 0, y: 0 };
  let playerCar: PlayerCar | null = null;
  const lastPlayer = { x: Number.NaN, y: Number.NaN };
  const stats: LifeStats = {
    people: 0,
    vehicles: 0,
    trams: 0,
    pigeons: 0,
    walkNodes: graph.x.length,
    lanes: lanes.roadLanes.length,
  };

  const crowdMix = (): CrowdMix => {
    const base = CROWD_MIX[mood];
    if (!rain) return base;
    // Bei Regen sind weniger unterwegs, kaum Jogger.
    return { count: Math.round(base.count * 0.65), kinds: { ...base.kinds, jogger: (base.kinds.jogger ?? 0) * 0.2 } };
  };
  const trafficMix = (): TrafficMix => {
    const base = TRAFFIC_MIX[mood];
    return rain ? { cars: base.cars + 2, bikes: Math.round(base.bikes * 0.35) } : base;
  };

  /** Erste Nummer, die nicht zu den Autos und Rädern der Welt gehört: was danach abgestellt wird, hat der Spieler hingestellt. */
  const firstPlayerParked = kiez.props.parked.near(0, 0, 1e6).reduce((m, c) => Math.max(m, c.id + 1), 0);
  const solidList: Box[] = [];
  /**
   * Feste Körper auf der Fahrbahn, die der Verkehr kennen muss: das Auto des Spielers, abgestellte Räder und Roller und
   * alles, was der Spieler abgestellt hat. Die Autos am Fahrbahnrand stehen in ihren Streifen und brauchen das nicht.
   */
  const trafficSolids = (): Box[] => {
    solidList.length = 0;
    if (playerCar)
      solidList.push(boxAt(playerCar.x, playerCar.y, playerCar.heading, playerCar.hx, playerCar.hz, 'player'));
    for (const car of kiez.props.parked.near(player.x, player.y, 60)) {
      const left = car.id >= firstPlayerParked;
      if (!left && !isTwoWheelerModel(car.model)) continue;
      // 'parked': stand schon in der Welt (der Zug lässt sich davon nicht aufhalten); 'left': hat der Spieler hingestellt.
      solidList.push(boxAt(car.x, car.y, car.heading, car.hx, car.hz, left ? 'left' : 'parked', -1 - car.id));
    }
    return solidList;
  };

  const step = (dt: number) => {
    time += dt;
    const mix = crowdMix();
    if (!filled) {
      crowd.fill({ player, mix, obstacles: [] });
      world.fill({ player, movers: [], mix: trafficMix(), time, night, solids: trafficSolids() });
      filled = true;
    }
    fights.update(dt, playerRef);
    crowd.step(dt, {
      player,
      mix,
      obstacles: scenes.obstacles(),
      yaw: Math.atan2(Math.cos(playerRef.yaw), -Math.sin(playerRef.yaw)),
      time,
      vehicles: traffic.vehicles,
      rain,
    });
    const movers = crowd.walkers.map((w) => ({ x: w.x, y: w.y, onRoad: w.onRoad }));
    // Zu Fuß: der Spieler ist ein Mensch auf der Fahrbahn; im Auto ist er ein fester Körper (unten in `trafficSolids`).
    if (!playerCar) movers.push({ x: player.x, y: player.y, onRoad: !onBlock(player.x, player.y) });
    world.update(dt, { player, movers, mix: trafficMix(), time, night, solids: trafficSolids() });
    if (playerCar) carAmongPeople(playerCar);
    // Tauben flattern auf, wenn jemand zu nah kommt: der Spieler, Hunde, Jogger, eilige Passanten.
    const threats: { x: number; y: number; r: number }[] = [{ x: player.x, y: player.y, r: 4.5 }];
    for (const w of crowd.walkers)
      threats.push({ x: w.x, y: w.y, r: w.kind === 'jogger' ? 4 : w.kind === 'dog' ? 3 : 1.3 });
    for (const dog of walkersView.dogs()) threats.push({ x: dog.x, y: dog.y, r: 3.2 });
    flocks.step(dt, threats);
    publishColliders();
  };

  /**
   * Passanten vor dem Fahrzeug des Spielers weichen aus (zu Fuß bei Schritttempo, rennend bei Tempo). Wen es ab
   * Schritttempo trotzdem berührt, fällt hin und steht wieder auf (kein Blut, keine Toten). Nie bleibt ein Fahrzeug an
   * einer Person hängen: Leute sind für das Fahrzeug keine festen Hindernisse. Der einzige Aufruf der Trefferreaktion
   * (`fights.runOver`) steht hier.
   */
  const carAmongPeople = (car: PlayerCar) => {
    const speed = Math.hypot(car.vx, car.vy);
    if (speed < 0.3) return;
    const fx = Math.cos(car.heading);
    const fy = Math.sin(car.heading);
    for (const w of crowd.walkers) {
      if (w.fleeing || w.rooted) continue;
      const rx = w.x - car.x;
      const ry = w.y - car.y;
      const along = rx * fx + ry * fy;
      const side = Math.abs(rx * fy - ry * fx);
      if (along < 0 || along > car.hx + speed * 0.9 + 1.5 || side > car.hz + 1.2) continue;
      startFlee(w, car.x, car.y, speed < 3 ? 1.8 : 2.4);
    }
    if (speed >= RUN_OVER_SPEED) car.struck = (car.struck ?? 0) + fights.runOver(car, car.vx, car.vy);
  };

  /** Trägt alles Bewegliche, durch das der Spieler nicht laufen darf, in die Kollision ein (neu in jedem Schritt). */
  const publishColliders = () => {
    const target = options.colliders;
    if (!target) return;
    target.clear();
    // Fahrzeuge (Autos, Lieferwagen, Taxis, Räder, Roller): gedrehte Rechtecke in Fahrtrichtung.
    for (const v of traffic.vehicles) {
      const spec = VEHICLE_SPECS[v.kind];
      target.addBox(v.x, v.y, Math.atan2(v.dy, v.dx), spec.length / 2, spec.width / 2, {
        id: -v.id,
        vx: v.dx * v.speed,
        vy: v.dy * v.speed,
      });
    }
    if (playerCar) {
      target.addBox(playerCar.x, playerCar.y, playerCar.heading, playerCar.hx, playerCar.hz, {
        id: PLAYER_CAR_ID,
        vx: playerCar.vx,
        vy: playerCar.vy,
      });
    }
    // Busse: Rechtecke aus dem Busplan.
    buses.footprints().forEach((f, i) => {
      target.addBox(f.x, f.y, Math.atan2(f.dy, f.dx), f.halfLength, f.halfWidth, { id: -5000 - i });
    });
    // Passanten: ein Kreis je Körper; Pärchen zwei, Kinderwagen und Hund dazu.
    for (const w of crowd.walkers) {
      const vx = w.dx * w.speed;
      const vy = w.dy * w.speed;
      if (w.kind === 'couple') {
        target.addCircle(w.x + w.dy * 0.34, w.y - w.dx * 0.34, BODY_RADIUS, { id: w.id, vx, vy });
        target.addCircle(w.x - w.dy * 0.34, w.y + w.dx * 0.34, BODY_RADIUS, { id: w.id, vx, vy });
      } else {
        target.addCircle(w.x, w.y, BODY_RADIUS, { id: w.id, vx, vy });
      }
      if (w.kind === 'stroller') target.addCircle(w.x + w.dx * 0.95, w.y + w.dy * 0.95, 0.4, { id: w.id, vx, vy });
    }
    for (const dog of walkersView.dogs()) target.addCircle(dog.x, dog.y, 0.25);
    // Stehende Leute in Szenen (Schlange, Raucher, Musiker mit Koffer).
    for (const o of scenes.obstacles()) target.addCircle(o.x, o.y, Math.min(o.r, 0.4));
  };

  const render = (dt: number, camera: Object3D) => {
    clock.frame++;
    glows.begin();
    walkersView.update(dt, crowd.walkers, camera, glows);
    trafficView.update(dt, traffic.vehicles, time, camera, { tick: world.tick, alpha: world.alpha });
    tram.update(dt, time, player, camera, glows);
    busView.update(camera, world.alpha);
    scenes.update(dt, camera, glows, tram);
    // Schläge: Rückstoß, Sturz und Blick der Getroffenen liegen zuletzt über allem anderen.
    fights.apply(camera);
    pigeonsView.update(flocks, kiez.groundAt, mood !== 'night');
    glows.end();
    // Passanten mit Figur (ohne die auf Rad und Roller) und Leute in Szenen.
    stats.people = cast.inUse - countRiders() + scenes.people;
    stats.vehicles = traffic.vehicles.length;
    stats.trams = tram.active;
    stats.pigeons = mood !== 'night' ? places.flocks.reduce((a, b) => a + b, 0) : 0;
  };
  const countRiders = () => {
    let riders = 0;
    for (const v of traffic.vehicles) if (v.kind === 'bike' || v.kind === 'escooter') riders++;
    return riders;
  };

  const syncPlayer = (camera: Object3D) => {
    // Im Auto zählt das Auto, nicht die Kamera (die kann hinter dem Wagen hängen).
    player.x = playerCar ? playerCar.x : camera.position.x;
    player.y = playerCar ? playerCar.y : -camera.position.z;
    playerRef.x = player.x;
    playerRef.y = player.y;
    playerRef.yaw = camera.rotation.y;
    playerRef.pitch = camera.rotation.x;
    // Sprung (anderer Blickpunkt): Die Straße um den neuen Ort sofort füllen.
    if (Number.isFinite(lastPlayer.x) && Math.hypot(player.x - lastPlayer.x, player.y - lastPlayer.y) > 40) {
      crowd.walkers.length = 0;
      world.clear();
      filled = false;
    }
    lastPlayer.x = player.x;
    lastPlayer.y = player.y;
  };

  const life: Life = {
    group,
    stats,
    get ready() {
      return cast.ready && scenesBuilt;
    },
    update(dt, camera) {
      if (!cast.ready) cast.build(1);
      if (!scenesBuilt) scenesBuilt = scenes.build(1);
      if (frozen) return;
      const step0 = Math.min(dt, 0.1);
      syncPlayer(camera);
      step(step0);
      render(step0, camera);
    },
    setMood(next, wet) {
      mood = next;
      rain = wet;
      night = kiez.atmosphere.night;
      cast.setNightLift(NIGHT_LIFT[next]);
      scenes.setMood(next, NIGHT_LIFT[next]);
      walkersView.setMood(night, wet);
      trafficView.setNight(night);
      tram.setNight(night);
      busView.setNight(night);
      board.setNight(night);
      // Neue Szenen der Tageszeit brauchen vielleicht noch Figuren.
      scenesBuilt = false;
    },
    advance(seconds, camera) {
      cast.build(1e4);
      scenes.build(1e4);
      scenesBuilt = true;
      syncPlayer(camera);
      const steps = Math.round(seconds / ADVANCE_STEP);
      // Die letzten zwei Sekunden auch im Bild rechnen, damit Haltung und Gang der Figuren stimmen.
      const visibleFrom = Math.max(0, steps - Math.round(2 / ADVANCE_STEP));
      for (let i = 0; i < steps; i++) {
        step(ADVANCE_STEP);
        if (i >= visibleFrom) render(ADVANCE_STEP, camera);
      }
      if (steps === 0) render(ADVANCE_STEP, camera);
      frozen = true;
    },
    trafficCars(x, y, radius) {
      const out: TrafficCar[] = [];
      for (const v of traffic.vehicles) {
        const spec = VEHICLE_SPECS[v.kind];
        if (Math.hypot(v.x - x, v.y - y) > radius) continue;
        out.push({
          id: v.id,
          kind: v.kind,
          x: v.x,
          y: v.y,
          heading: Math.atan2(v.dy, v.dx),
          hx: spec.length / 2,
          hz: spec.width / 2,
          speed: v.speed,
        });
      }
      return out;
    },
    takeTrafficCar(id) {
      const at = traffic.vehicles.findIndex((v) => v.id === id);
      if (at < 0) return null;
      const [v] = traffic.vehicles.splice(at, 1);
      const spec = VEHICLE_SPECS[v.kind];
      // Der Fahrer steigt links aus (Fahrerseite) und rennt davon.
      const side = spec.width / 2 + 0.55;
      crowd.spawnRunner(v.x - v.dy * side + v.dx * 0.4, v.y + v.dx * side + v.dy * 0.4, 2.2);
      const paints = PAINTS[v.kind];
      return {
        kind: v.kind,
        paint: paints[v.paint % paints.length],
        x: v.x,
        y: v.y,
        heading: Math.atan2(v.dy, v.dx),
        speed: v.speed,
      };
    },
    setPlayerCar(car) {
      playerCar = car;
    },
    footprints() {
      return [...tram.footprints(), ...buses.footprints()];
    },
    tram,
    setFrozen(value) {
      frozen = value;
    },
    punch(from, options) {
      return fights.punch(from, options);
    },
    strike(spec) {
      return fights.strike(spec);
    },
    people() {
      return fights.people();
    },
    setBlocking(on) {
      fights.setBlocking(on);
    },
    setPlayerDown(on) {
      fights.setPlayerDown(on);
    },
    takePlayerHits() {
      return fights.takePlayerHits();
    },
    inspectFights() {
      return fights.inspect();
    },
    get lying() {
      return fights.lying;
    },
    get attackers() {
      return fights.attackers;
    },
    get reacting() {
      return fights.active;
    },
    dispose() {
      fights.dispose();
      options.colliders?.clear();
      walkersView.dispose();
      trafficView.dispose();
      tram.dispose();
      busView.dispose();
      group.remove(board.object);
      board.dispose();
      scenes.dispose();
      pigeonsView.dispose();
      cast.dispose();
      glows.dispose();
      scene.remove(group);
    },
  };
  return life;
}
