// Die Besetzung der Straße: ein fester Vorrat an Figuren (createFigure), gebaut nach und nach (ein paar pro Bild),
// damit der Start nicht hängt. Passanten und Radfahrer leihen sich eine Figur der passenden Gruppe und geben sie
// zurück, wenn sie verschwinden. So entstehen keine neuen Netze und Bilder, während man durch den Kiez läuft.
// Figuren weit weg rechnen seltener (LOD), ganz weit weg sind sie aus.

import type { Object3D } from 'three';
import { keyedRandom, type Look, lookFor } from '../../core';
import { createFigure, type FigureOptions } from '../people/figure';
import type { Figure } from '../people/types';

export const CAST_GROUPS = ['casual', 'shopper', 'sporty', 'elder', 'parent', 'night', 'rider'] as const;
export type CastGroup = (typeof CAST_GROUPS)[number];

/** Wie viele Figuren je Gruppe gebaut werden. */
export const CAST_SIZE: Readonly<Record<CastGroup, number>> = {
  casual: 20,
  shopper: 7,
  sporty: 5,
  elder: 5,
  parent: 4,
  night: 12,
  rider: 9,
};

const pick = <T>(rng: () => number, items: readonly T[]): T => items[Math.floor(rng() * items.length)];

/** Aussehen je Gruppe: Was der Look offen lässt, würfelt lookFor aus dem Schlüssel. */
function castLook(group: CastGroup, index: number): { look: Look; options: FigureOptions } {
  const seed = `life:cast:${group}:${index}`;
  const rng = keyedRandom(`${seed}:wahl`);
  const feminine = rng() < 0.5;
  const plain: Partial<Look> = { mask: 'none', mouthItem: 'none' };
  switch (group) {
    case 'shopper':
      return {
        look: lookFor(seed, '', { ...plain, feminine, age: 24 + Math.floor(rng() * 40) }),
        options: { accessory: 'bag' },
      };
    case 'sporty':
      return {
        look: lookFor(seed, '', {
          ...plain,
          feminine,
          age: 21 + Math.floor(rng() * 22),
          top: pick(rng, ['tracksuit', 'tee', 'tank', 'hoodie'] as const),
          hat: rng() < 0.3 ? 'cap' : 'none',
          glasses: 'none',
          chain: 'none',
        }),
        options: { accessory: rng() < 0.4 ? 'headphones' : 'none' },
      };
    case 'elder':
      return {
        look: lookFor(seed, '', {
          ...plain,
          feminine,
          age: 66 + Math.floor(rng() * 16),
          top: pick(rng, ['raincoat', 'jacket', 'suit', 'jacket'] as const),
          tattoo: 'none',
          teeth: 'none',
          chain: 'none',
        }),
        options: { accessory: rng() < 0.5 ? 'bag' : 'none' },
      };
    case 'parent':
      return {
        look: lookFor(seed, '', {
          ...plain,
          feminine,
          age: 28 + Math.floor(rng() * 12),
          top: pick(rng, ['jacket', 'raincoat', 'hoodie', 'puffer'] as const),
        }),
        options: { accessory: 'none' },
      };
    case 'night':
      return {
        look: lookFor(seed, '', {
          feminine: rng() < 0.35,
          age: 18 + Math.floor(rng() * 14),
          top: pick(rng, ['hoodie', 'puffer', 'bomber', 'tracksuit', 'leather'] as const),
          hat: pick(rng, ['none', 'cap', 'backcap', 'beanie', 'hood', 'none'] as const),
          mask: 'none',
        }),
        options: {},
      };
    case 'rider':
      return {
        look: lookFor(seed, '', { ...plain, feminine, age: 19 + Math.floor(rng() * 30), hat: 'none' }),
        options: { accessory: rng() < 0.5 ? 'backpack' : 'none' },
      };
    default:
      return { look: lookFor(seed, '', { ...plain, feminine }), options: {} };
  }
}

export interface Cast {
  /** Sind alle Figuren gebaut? */
  readonly ready: boolean;
  /** Baut höchstens count weitere Figuren (für den Start nach und nach). */
  build(count: number): void;
  /** Leiht eine freie Figur der Gruppe (sonst einer Ersatzgruppe), null, wenn keine frei ist. */
  take(group: CastGroup, fallback?: readonly CastGroup[]): Figure | null;
  release(figure: Figure): void;
  /** Wie viele Figuren sind gerade verliehen? */
  readonly inUse: number;
  setNightLift(amount: number): void;
  dispose(): void;
}

export function createCast(scene: Object3D): Cast {
  const order: { group: CastGroup; index: number }[] = [];
  // Abwechselnd aus allen Gruppen bauen, damit früh von allem etwas da ist.
  const max = Math.max(...Object.values(CAST_SIZE));
  for (let i = 0; i < max; i++) {
    for (const group of CAST_GROUPS) if (i < CAST_SIZE[group]) order.push({ group, index: i });
  }
  const free = new Map<CastGroup, Figure[]>(CAST_GROUPS.map((group) => [group, []]));
  const groupOf = new Map<Figure, CastGroup>();
  const all: Figure[] = [];
  let built = 0;
  let lift = 0;
  let inUse = 0;
  return {
    get ready() {
      return built >= order.length;
    },
    get inUse() {
      return inUse;
    },
    build(count) {
      for (let k = 0; k < count && built < order.length; k++) {
        const { group, index } = order[built++];
        const { look, options } = castLook(group, index);
        const figure = createFigure(look, `life:cast:${group}:${index}`, options);
        figure.object.visible = false;
        figure.setNightLift(lift);
        scene.add(figure.object);
        all.push(figure);
        groupOf.set(figure, group);
        free.get(group)?.push(figure);
      }
    },
    take(group, fallback = []) {
      for (const g of [group, ...fallback]) {
        const list = free.get(g);
        if (list && list.length > 0) {
          const figure = list.pop() as Figure;
          inUse++;
          return figure;
        }
      }
      return null;
    },
    release(figure) {
      const group = groupOf.get(figure);
      if (!group) return;
      figure.object.visible = false;
      figure.gesture(null);
      figure.lookAt(null);
      figure.object.rotation.set(0, figure.object.rotation.y, 0);
      inUse--;
      free.get(group)?.push(figure);
    },
    setNightLift(amount) {
      lift = amount;
      for (const figure of all) figure.setNightLift(amount);
    },
    dispose() {
      for (const figure of all) {
        scene.remove(figure.object);
        figure.dispose();
      }
    },
  };
}

/** Wie oft eine Figur gerechnet wird: nah jedes Bild, weiter weg jedes dritte, ganz weit weg gar nicht (aus). */
export const LOD_NEAR = 40;
export const LOD_FAR = 90;

/** Rechnet eine Figur nach Entfernung: gibt false zurück, wenn sie zu weit weg ist (dann ausblenden). */
export class FigureClock {
  private readonly pending = new Map<Figure, number>();
  frame = 0;
  tick(figure: Figure, dt: number, speed: number, distance: number): boolean {
    if (distance > LOD_FAR) {
      this.pending.delete(figure);
      return false;
    }
    if (distance < LOD_NEAR) {
      const extra = this.pending.get(figure) ?? 0;
      this.pending.delete(figure);
      figure.update(dt + extra, speed);
      return true;
    }
    const sum = (this.pending.get(figure) ?? 0) + dt;
    // Jedes dritte Bild, verteilt über die Figuren (nicht alle im selben Bild).
    if ((this.frame + (figure.object.id % 3)) % 3 === 0) {
      this.pending.set(figure, 0);
      figure.update(Math.min(sum, 0.2), speed);
    } else {
      this.pending.set(figure, sum);
    }
    return true;
  }
}
