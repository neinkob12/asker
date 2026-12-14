// Der Körper des Spielers zu Fuß: Laufen, Springen, Landen und die Höhe über dem Boden. Reine Mathematik ohne three.js
// und ohne Tasten (die liefert engine/player.ts), damit sich Sprung und Kollision testen lassen. Daten-Koordinaten
// (x Osten, y Norden), Höhen in Metern in der Szene (0 = Fahrbahn, `CURB` = Gehweg).
//
// Sprung: Leertaste, Absprung mit Anfangsgeschwindigkeit `JUMP_VELOCITY` (aus `JUMP_HEIGHT` und `GRAVITY`), beim Fallen
// stärkere Schwerkraft (`FALL_FACTOR`, knackig), kurzer Druck gibt einen niedrigen Sprung (`CUT_FACTOR`), Coyote-Zeit
// (kurz nach dem Verlassen der Kante geht der Sprung noch) und Sprungpuffer (zu früh gedrückt zählt beim Landen).
// Höhenkollision: Jede Strecke der Welt kann eine Oberkante `top` haben. Die Füße kommen über sie, wenn sie höher als
// `top − Toleranz` sind; kleine Stufen (bis `STEP_UP`) geht man zu Fuß hinauf. Auf niedrigen Körpern mit Standfläche
// (`solids`: Bänke, Kübel, Tische) kann man landen und laufen. Hauswände haben keine Oberkante: nie darüber.
//
// Gerechnet wird in Teilschritten von höchstens 1/120 s (`advance`), unabhängig von der Bildrate.

import type { SegmentGrid } from '../world/geo';
import { segmentDistance } from '../world/geo';
import { type DynamicColliders, pushOut, STEP_TOLERANCE, supportAt } from './colliders';

/** Augenhöhe über den Füßen (Meter). */
export const EYE = 1.68;
/** Radius des Spielerkörpers (Meter); auch für Kollision mit Leuten und Autos. */
export const PLAYER_RADIUS = 0.38;
export const WALK = 2.5;
export const RUN = 5.6;
/** Längster Schritt zwischen zwei Kollisionsprüfungen (kleiner als der Radius, sonst läuft man bei Ruckeln durch Wände). */
const MAX_STEP = 0.2;
/** Längster Teilschritt der Rechnung (Sekunden). */
export const MAX_DT = 1 / 120;

/** Höhe des vollen Sprungs (Meter, Füße); der Sprung kommt auf Kisten, Kübel, Bänke und Tische, nicht auf Tonnen. */
export const JUMP_HEIGHT = 0.95;
/** Schwerkraft beim Steigen (m/s²). */
export const GRAVITY = 22;
/** Beim Fallen wirkt die Schwerkraft so viel stärker: kurzer Hang oben, schneller Abstieg. */
export const FALL_FACTOR = 1.3;
/** Zusätzliche Schwerkraft beim Steigen, wenn die Taste schon los ist (niedriger Sprung bei kurzem Druck). */
export const CUT_FACTOR = 3.2;
/** Anfangsgeschwindigkeit nach oben (m/s). */
export const JUMP_VELOCITY = Math.sqrt(2 * GRAVITY * JUMP_HEIGHT);
/** So lange nach dem Verlassen einer Kante geht der Sprung noch (Sekunden). */
export const COYOTE_TIME = 0.1;
/** So lange vor der Landung gedrückt zählt der Sprung noch (Sekunden). */
export const JUMP_BUFFER = 0.12;
/** Stufen bis zu dieser Höhe geht man zu Fuß hinauf (Bordstein, Schwelle). */
export const STEP_UP = 0.3;
/** Bis zu diesem Gefälle bleibt man am Boden (Bordstein hinunter), danach fällt man. */
export const STEP_DOWN = 0.35;
/** Steuerung in der Luft: wie schnell die Geschwindigkeit zur Wunschrichtung geht (1/s, am Boden etwa 10). */
export const AIR_CONTROL = 2.4;
/** Fallgeschwindigkeit, über der die Landung ein Nicken auslöst (m/s). */
export const HARD_LANDING = 3;
/** Ab dieser Aufprallgeschwindigkeit (m/s, etwa ein Fall aus 1,3 m) bremst die Landung das waagerechte Tempo ab. */
export const BRAKING_LANDING = 8.5;
/** Ab dieser Aufprallgeschwindigkeit (m/s, etwa ein Fall aus 2,5 m) tut der Aufprall weh. */
export const FALL_DAMAGE_SPEED = 12;
/** Gesundheit (Anteil an der vollen) je m/s über `FALL_DAMAGE_SPEED`. */
export const FALL_DAMAGE_PER_SPEED = 0.07;

/** Schaden durch einen Aufprall mit dieser Geschwindigkeit (Anteil an der vollen Gesundheit), 0 bei normalen Sprüngen. */
export function fallDamage(impact: number): number {
  return impact > FALL_DAMAGE_SPEED ? Math.min(1, (impact - FALL_DAMAGE_SPEED) * FALL_DAMAGE_PER_SPEED + 0.1) : 0;
}

/** Wie viel vom waagerechten Tempo nach der Landung bleibt: bei normalen Sprüngen alles, bei hohem Fall weniger. */
export function landingKeep(impact: number): number {
  return impact > BRAKING_LANDING ? Math.max(0.45, 1 - (impact - BRAKING_LANDING) * 0.12) : 1;
}

export interface BodyWorld {
  /** Feste Hindernisse (Strecken, einige mit Oberkante `top`). */
  collision: SegmentGrid;
  /** Bewegliche Hindernisse (Autos, Leute, Bahn), jedes Bild neu eingetragen. */
  dynamic?: DynamicColliders;
  /** Niedrige feste Körper mit Oberkante, auf denen man stehen kann (Bänke, Kübel). */
  solids?: DynamicColliders;
  groundAt(x: number, y: number): number;
  /** Halbe Kantenlänge des begehbaren Quadrats. */
  half: number;
}

export interface BodyState {
  x: number;
  y: number;
  /** Höhe der Füße in der Szene. */
  foot: number;
  /** Geschwindigkeit am Boden (Betrag, weich gemittelt) und in der Ebene (Richtung und Betrag). */
  speed: number;
  vx: number;
  vy: number;
  /** Senkrechte Geschwindigkeit (m/s, oben positiv). */
  vz: number;
  grounded: boolean;
  /** Sekunden seit dem Verlassen des Bodens (für die Coyote-Zeit). */
  sinceGround: number;
  /** Restzeit des Sprungpuffers. */
  buffer: number;
  /** Stärkster Aufprall (m/s nach unten) der letzten `advance`-Runde, 0 ohne Landung. */
  landed: number;
  /** Zuletzt ausgeführter Sprung (Anzahl, zum Zählen in Tests). */
  jumps: number;
}

export interface BodyInput {
  forward: number;
  strafe: number;
  yaw: number;
  run: boolean;
  /** Leertaste gerade gedrückt (einmal pro Druck, wird als Puffer gemerkt). */
  jumpPressed: boolean;
  /** Leertaste gehalten. */
  jumpHeld: boolean;
  /** Tempo-Faktor (benommen: unter 1); ohne Angabe 1. */
  speedScale?: number;
}

export function createBody(x = 0, y = 0, foot = 0): BodyState {
  return {
    x,
    y,
    foot,
    speed: 0,
    vx: 0,
    vy: 0,
    vz: 0,
    grounded: true,
    sinceGround: 0,
    buffer: 0,
    landed: 0,
    jumps: 0,
  };
}

/** Schiebt den Kreis aus allen Strecken in der Nähe heraus; Strecken mit Oberkante halten nur Füße darunter auf. */
export function resolveStatic(body: BodyState, world: BodyWorld, radius = PLAYER_RADIUS): void {
  const tolerance = body.grounded ? STEP_UP : STEP_TOLERANCE;
  for (let pass = 0; pass < 3; pass++) {
    let moved = false;
    // Erst das Bewegliche (Autos, Leute, Bahn), dann die festen Strecken: Wer von einem Auto an die Wand geschoben
    // wird, bleibt trotzdem draußen. Der Körper gleitet an den Flächen entlang, weil nur der Teil quer dazu wegfällt.
    if (world.dynamic) {
      const out = pushOut(body.x, body.y, radius, world.dynamic, null, body.foot);
      if (out.moved) {
        body.x = out.x;
        body.y = out.y;
        moved = true;
      }
    }
    world.collision.near(body.x, body.y, radius + 0.1, (segment) => {
      if (segment.top !== undefined && body.foot >= segment.top - tolerance) return;
      const hit = segmentDistance(body.x, body.y, segment.ax, segment.ay, segment.bx, segment.by);
      if (hit.d >= radius) return;
      const cx = segment.ax + (segment.bx - segment.ax) * hit.t;
      const cy = segment.ay + (segment.by - segment.ay) * hit.t;
      let nx = body.x - cx;
      let ny = body.y - cy;
      const len = Math.hypot(nx, ny);
      if (len < 1e-6) {
        // Genau auf der Strecke: quer zur Strecke hinaus.
        const sl = Math.hypot(segment.bx - segment.ax, segment.by - segment.ay) || 1;
        nx = (segment.by - segment.ay) / sl;
        ny = -(segment.bx - segment.ax) / sl;
      } else {
        nx /= len;
        ny /= len;
      }
      body.x = cx + nx * radius;
      body.y = cy + ny * radius;
      moved = true;
    });
    if (!moved) break;
  }
}

/** Höhe der Fläche unter den Füßen: der Boden oder die höchste Standfläche, die man von hier erreicht. */
export function surfaceAt(world: BodyWorld, x: number, y: number, foot: number, reach: number): number {
  const ground = world.groundAt(x, y);
  if (!world.solids) return ground;
  const top = supportAt(world.solids, x, y, foot, reach);
  return top !== null && top > ground ? top : ground;
}

/** Ein Teilschritt (dt höchstens `MAX_DT` empfohlen). */
export function stepBody(body: BodyState, input: BodyInput, world: BodyWorld, dt: number): void {
  // ------------------------------------------------------------------------------------ Wunsch und Sprungtaste
  const len = Math.hypot(input.forward, input.strafe);
  const wishSpeed = len > 0 ? (input.run ? RUN : WALK) * (input.speedScale ?? 1) : 0;
  // Vorwärts in Daten-Koordinaten: (-sin yaw, cos yaw); rechts davon: (cos yaw, sin yaw).
  const fx = -Math.sin(input.yaw);
  const fy = Math.cos(input.yaw);
  const rx = Math.cos(input.yaw);
  const ry = Math.sin(input.yaw);
  const dirX = len > 0 ? (fx * input.forward + rx * input.strafe) / len : 0;
  const dirY = len > 0 ? (fy * input.forward + ry * input.strafe) / len : 0;
  if (input.jumpPressed) body.buffer = JUMP_BUFFER;
  else body.buffer = Math.max(0, body.buffer - dt);
  if (!body.grounded) body.sinceGround += dt;

  const canJump = body.grounded || body.sinceGround <= COYOTE_TIME;
  if (body.buffer > 0 && canJump && body.vz <= 0.01) {
    body.vz = JUMP_VELOCITY;
    body.grounded = false;
    body.sinceGround = COYOTE_TIME + 1;
    body.buffer = 0;
    body.jumps++;
  }

  // ---------------------------------------------------------------------------------------------- Waagerecht
  if (body.grounded) {
    body.speed += (wishSpeed - body.speed) * Math.min(1, dt * 10);
    if (body.speed < 0.01 && wishSpeed === 0) body.speed = 0;
    // Die Richtung folgt dem Blick sofort; im Stand bleibt die letzte erhalten, bis das Tempo ausläuft.
    if (len > 0) {
      body.vx = dirX * body.speed;
      body.vy = dirY * body.speed;
    } else {
      const k = body.speed > 0 ? body.speed / Math.hypot(body.vx, body.vy) : 0;
      body.vx = Number.isFinite(k) ? body.vx * k : 0;
      body.vy = Number.isFinite(k) ? body.vy * k : 0;
    }
  } else {
    // In der Luft nur begrenzt lenken: die Geschwindigkeit nähert sich langsam dem Wunsch, nie über Absprungtempo.
    const cap = Math.max(WALK, Math.hypot(body.vx, body.vy));
    const k = Math.min(1, dt * AIR_CONTROL);
    body.vx += (dirX * Math.min(cap, wishSpeed || 0) - body.vx) * (len > 0 ? k : k * 0.15);
    body.vy += (dirY * Math.min(cap, wishSpeed || 0) - body.vy) * (len > 0 ? k : k * 0.15);
    body.speed = Math.hypot(body.vx, body.vy);
  }
  const distance = Math.hypot(body.vx, body.vy) * dt;
  if (distance > 1e-6 || world.dynamic) {
    const steps = Math.max(1, Math.ceil(distance / MAX_STEP));
    for (let i = 0; i < steps; i++) {
      body.x += (body.vx * dt) / steps;
      body.y += (body.vy * dt) / steps;
      resolveStatic(body, world);
    }
  }
  const limit = world.half - 3;
  body.x = Math.max(-limit, Math.min(limit, body.x));
  body.y = Math.max(-limit, Math.min(limit, body.y));

  // ------------------------------------------------------------------------------------------------ Senkrecht
  if (body.grounded) {
    const surface = surfaceAt(world, body.x, body.y, body.foot, STEP_UP);
    if (surface >= body.foot - STEP_DOWN) {
      body.foot = surface;
      body.sinceGround = 0;
    } else {
      // Kante hinunter: fallen (Coyote-Zeit läuft).
      body.grounded = false;
      body.vz = 0;
      body.sinceGround = 0;
    }
  }
  if (!body.grounded) {
    let gravity = GRAVITY;
    if (body.vz > 0) {
      if (!input.jumpHeld) gravity *= CUT_FACTOR;
    } else gravity *= FALL_FACTOR;
    const before = body.foot;
    const vzBefore = body.vz;
    body.vz -= gravity * dt;
    body.foot += (vzBefore + body.vz) * 0.5 * dt;
    if (body.vz <= 0) {
      // Landen: die Füße haben die Fläche unter sich erreicht oder durchstoßen.
      const surface = surfaceAt(world, body.x, body.y, before, STEP_TOLERANCE);
      if (body.foot <= surface) {
        body.landed = Math.max(body.landed, -body.vz);
        // Nur bei hohem Fall bremst die Landung das Tempo; sonst läuft man weiter (kein Abstoppen).
        const keep = landingKeep(-body.vz);
        body.vx *= keep;
        body.vy *= keep;
        body.speed *= keep;
        body.foot = surface;
        body.vz = 0;
        body.grounded = true;
        body.sinceGround = 0;
        // Gelandet mit gemerktem Sprung: gleich wieder ab.
        if (body.buffer > 0) {
          body.vz = JUMP_VELOCITY;
          body.grounded = false;
          body.sinceGround = COYOTE_TIME + 1;
          body.buffer = 0;
          body.jumps++;
        }
      }
    } else {
      // Beim Steigen schiebt eine Kante knapp unter den Füßen sie nur nach oben (kein Kopf stoßen, keine Decke).
      const surface = surfaceAt(world, body.x, body.y, body.foot, STEP_TOLERANCE);
      if (surface > body.foot) body.foot = surface;
    }
  }
}

/** Rechnet `dt` Sekunden in Teilschritten von höchstens `MAX_DT`. `landed` gilt für die ganze Runde. */
export function advance(body: BodyState, input: BodyInput, world: BodyWorld, dt: number): void {
  body.landed = 0;
  const steps = Math.max(1, Math.ceil(dt / MAX_DT));
  const slice = dt / steps;
  // Der Druck auf die Leertaste zählt nur im ersten Teilschritt (er ist ein Ereignis, kein Zustand).
  let pressed = input.jumpPressed;
  for (let i = 0; i < steps; i++) {
    stepBody(body, { ...input, jumpPressed: pressed }, world, slice);
    pressed = false;
  }
}
