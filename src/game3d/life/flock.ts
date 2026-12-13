// Tauben in Schwärmen: Am Boden trippeln sie um ihren Platz und picken. Kommt jemand zu nah (der Spieler, ein Hund,
// ein Jogger), flattern sie auf, fliegen in einem Bogen zu einem anderen Platz und landen dort. Reine Logik ohne
// three.js, Zufall fest aus einem Schlüssel.

import { keyedRandom } from '../../core';

export interface Pigeon {
  x: number;
  y: number;
  /** Höhe über dem Boden. */
  h: number;
  heading: number;
  /** 'ground': am Boden, 'fly': in der Luft. */
  state: 'ground' | 'fly';
  /** Fortschritt des Flugs (0..1) und Start/Ziel. */
  t: number;
  fx: number;
  fy: number;
  tx: number;
  ty: number;
  arc: number;
  duration: number;
  /** Wartezeit bis zum Abheben (gestaffelt) bzw. bis zum nächsten Trippeln. */
  wait: number;
  /** Pickt gerade (Kopf unten) – 0..1. */
  peck: number;
  /** Flügelschlag (Phase). */
  flap: number;
  /** Tempo am Boden (für die Beine und den Kopf). */
  stepping: number;
}

export interface Flock {
  readonly birds: Pigeon[];
  /** Platz, an dem der Schwarm gerade sitzt (Index in spots). */
  spot: number;
  /** Fliegt der Schwarm gerade? */
  readonly flying: boolean;
}

export interface FlockSim {
  readonly flocks: Flock[];
  step(dt: number, threats: readonly { x: number; y: number; r: number }[]): void;
}

/** Ab welcher Nähe ein Spaziergänger die Tauben aufscheucht, wenn er keinen eigenen Abstand mitbringt. */
export const SCARE_RADIUS = 3.5;
const FLIGHT_SPEED = 7.5;

export function createFlocks(
  spots: readonly { x: number; y: number }[],
  sizes: readonly number[],
  key: string,
  /** Darf hier eine Taube landen/laufen? */
  free: (x: number, y: number) => boolean = () => true,
): FlockSim {
  const rng = keyedRandom(`life:flock:${key}`);
  const flocks: Flock[] = [];
  const spread = 2.6;
  const placeAround = (bird: Pigeon, cx: number, cy: number) => {
    for (let attempt = 0; attempt < 6; attempt++) {
      const a = rng() * Math.PI * 2;
      const r = Math.sqrt(rng()) * spread;
      const x = cx + Math.cos(a) * r;
      const y = cy + Math.sin(a) * r;
      if (free(x, y)) {
        bird.tx = x;
        bird.ty = y;
        return;
      }
    }
    bird.tx = cx;
    bird.ty = cy;
  };
  sizes.forEach((size, f) => {
    const spot = spots.length > 0 ? (f * 3) % spots.length : 0;
    const birds: Pigeon[] = [];
    for (let i = 0; i < size; i++) {
      const bird: Pigeon = {
        x: 0,
        y: 0,
        h: 0,
        heading: rng() * Math.PI * 2,
        state: 'ground',
        t: 0,
        fx: 0,
        fy: 0,
        tx: 0,
        ty: 0,
        arc: 0,
        duration: 1,
        wait: rng() * 2,
        peck: 0,
        flap: rng(),
        stepping: 0,
      };
      placeAround(bird, spots[spot]?.x ?? 0, spots[spot]?.y ?? 0);
      bird.x = bird.tx;
      bird.y = bird.ty;
      birds.push(bird);
    }
    flocks.push({
      birds,
      spot,
      get flying() {
        return birds.some((bird) => bird.state === 'fly');
      },
    });
  });

  const takeOff = (flock: Flock) => {
    // Neuer Platz: weit genug weg, nicht derselbe.
    let next = flock.spot;
    for (let attempt = 0; attempt < 8 && spots.length > 1; attempt++) {
      const candidate = Math.floor(rng() * spots.length);
      const here = spots[flock.spot];
      const there = spots[candidate];
      if (candidate !== flock.spot && Math.hypot(there.x - here.x, there.y - here.y) > 12) {
        next = candidate;
        break;
      }
    }
    flock.spot = next;
    for (const bird of flock.birds) {
      bird.state = 'fly';
      bird.t = 0;
      bird.fx = bird.x;
      bird.fy = bird.y;
      placeAround(bird, spots[next].x, spots[next].y);
      const distance = Math.hypot(bird.tx - bird.fx, bird.ty - bird.fy);
      bird.arc = 3 + distance * 0.18 + rng() * 2.5;
      bird.duration = Math.max(1.2, distance / FLIGHT_SPEED);
      // Nicht alle auf einmal: gestaffelt abheben.
      bird.wait = rng() * 0.45;
    }
  };

  return {
    flocks,
    step(dt, threats) {
      for (const flock of flocks) {
        if (!flock.flying) {
          const scared = threats.some((threat) =>
            flock.birds.some((bird) => Math.hypot(bird.x - threat.x, bird.y - threat.y) < threat.r),
          );
          if (scared) takeOff(flock);
        }
        for (const bird of flock.birds) {
          if (bird.state === 'fly') {
            if (bird.wait > 0) {
              bird.wait -= dt;
              bird.h = Math.min(0.3, bird.h + dt);
              bird.flap += dt * 9;
              continue;
            }
            bird.t = Math.min(1, bird.t + dt / bird.duration);
            const t = bird.t;
            const e = t * t * (3 - 2 * t);
            const nx = bird.fx + (bird.tx - bird.fx) * e;
            const ny = bird.fy + (bird.ty - bird.fy) * e;
            if (Math.hypot(nx - bird.x, ny - bird.y) > 1e-4) bird.heading = Math.atan2(ny - bird.y, nx - bird.x);
            bird.x = nx;
            bird.y = ny;
            bird.h = Math.sin(Math.PI * t) * bird.arc + (1 - t) * 0.3 * (t < 0.1 ? 1 : 0);
            // Beim Landen langsamer schlagen.
            bird.flap += dt * (t > 0.85 ? 6 : 8.5);
            if (bird.t >= 1) {
              bird.state = 'ground';
              bird.h = 0;
              bird.wait = 1 + rng() * 2;
            }
            continue;
          }
          // Am Boden: trippeln, picken, umdrehen.
          bird.flap += dt;
          bird.peck = Math.max(0, bird.peck - dt * 3);
          bird.wait -= dt;
          if (bird.wait <= 0) {
            const roll = rng();
            if (roll < 0.45) {
              bird.peck = 1;
              bird.wait = 0.4 + rng() * 0.8;
            } else if (roll < 0.85) {
              // Ein paar Schritte in eine neue Richtung, nah am Platz.
              const center = spots[flock.spot];
              const a = bird.heading + (rng() - 0.5) * 2.2;
              let x = bird.x + Math.cos(a) * 0.5;
              let y = bird.y + Math.sin(a) * 0.5;
              if (Math.hypot(x - center.x, y - center.y) > spread + 0.5 || !free(x, y)) {
                x = bird.x + (center.x - bird.x) * 0.2;
                y = bird.y + (center.y - bird.y) * 0.2;
              }
              bird.tx = x;
              bird.ty = y;
              bird.wait = 0.6 + rng() * 1.2;
            } else {
              bird.heading += (rng() - 0.5) * 2;
              bird.wait = 0.8 + rng() * 1.5;
            }
          }
          const dx = bird.tx - bird.x;
          const dy = bird.ty - bird.y;
          const d = Math.hypot(dx, dy);
          if (d > 0.02) {
            const step = Math.min(d, dt * 0.45);
            bird.x += (dx / d) * step;
            bird.y += (dy / d) * step;
            bird.heading = Math.atan2(dy, dx);
            bird.stepping = 1;
          } else {
            bird.stepping = Math.max(0, bird.stepping - dt * 4);
          }
        }
      }
    },
  };
}
