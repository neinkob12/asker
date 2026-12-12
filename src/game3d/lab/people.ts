// Die Figuren im Stil-Labor: vor dem Büdchen am Platz stehen abwechselnd Figuren aus dem Code und aus dem freien Paket in
// einer Reihe, damit man sie nebeneinander vergleichen kann. Zwei weitere laufen auf dem Gehweg auf und ab (nur live).

import { type Camera, type Scene, Vector3 } from 'three';
import { type Look, lookFor } from '../../core';
import { createFigure } from '../people/figure';
import { createPackFigure } from '../people/packFigure';
import type { Figure } from '../people/types';
import { FIGURE_ROW } from './views';

interface Standing {
  /** Wird über der Figur angezeigt. */
  label: string;
  make(): Promise<Figure>;
}

/** Alles, was der Look sonst würfelt und im Vergleich stört (Masken, Schmuck, Narben), ist aus, wenn es nicht gesetzt ist. */
const CLEAN: Partial<Look> = {
  mask: 'none',
  scar: 'none',
  bruise: false,
  tattoo: 'none',
  teeth: 'none',
  mouthItem: 'none',
  earring: 'none',
  chain: 'none',
  glasses: 'none',
  beard: 'none',
  hat: 'none',
};

const code = (name: string, partial: Partial<Look>): Standing => ({
  label: name,
  make: async () => createFigure(lookFor(`lab:${name}`, name, { ...CLEAN, ...partial }), `lab:${name}`),
});

const pack = (kind: 'man' | 'woman', name: string, look = {}): Standing => ({
  label: name,
  make: () => createPackFigure(kind, name, look),
});

/** Von Norden nach Süden: abwechselnd Code und Paket. */
const ROW: readonly Standing[] = [
  code('Murat', {
    age: 24,
    feminine: false,
    skin: 2,
    hair: 'fade',
    hairColor: 0,
    beard: 'stubble',
    top: 'puffer',
    topColor: 1,
    chain: 'thick',
    mouth: 'grin',
    teeth: 'gold',
    brows: 'hard',
    hat: 'none',
    glasses: 'none',
  }),
  pack('man', 'Paket-Mann'),
  code('Jana', {
    age: 27,
    feminine: true,
    skin: 1,
    hair: 'ponytail',
    hairColor: 2,
    top: 'tracksuit',
    topColor: 7,
    earring: 'hoops',
    mouth: 'smirk',
    brows: 'soft',
    eyes: 'open',
    hat: 'none',
  }),
  pack('woman', 'Paket-Frau'),
  code('Hein', {
    age: 54,
    feminine: false,
    skin: 0,
    hair: 'short',
    hairColor: 5,
    hat: 'cap',
    top: 'leather',
    topColor: 1,
    beard: 'full',
    glasses: 'square',
    mouth: 'tired',
    eyes: 'heavy',
  }),
  pack('man', 'Paket-Mann, umgefärbt', { skin: 4, hairColor: 0, topColor: 4 }),
  code('Kerim', {
    age: 21,
    feminine: false,
    skin: 3,
    hat: 'hood',
    top: 'hoodie',
    topColor: 2,
    mouthItem: 'cigarette',
    scar: 'brow',
    eyes: 'narrow',
    brows: 'hard',
    mouth: 'hard',
    beard: 'stubble',
    glasses: 'none',
  }),
];

/** Querposition (data-y) der i-ten Figur in der Reihe. */
export function figureY(index: number): number {
  return FIGURE_ROW.y - (index - (ROW.length - 1) / 2) * FIGURE_ROW.step;
}

export interface LabPeople {
  /** Alle Figuren sind geladen und stehen in der Szene. */
  readonly ready: Promise<void>;
  /** Nur die n-te Figur der Reihe zeigen (null: alle). Für Nahaufnahmen ohne Nachbarn im Bild. */
  solo(index: number | null): void;
  setLabels(on: boolean): void;
  update(dt: number, camera: Camera): void;
  dispose(): void;
}

export function createLabPeople(
  scene: Scene,
  container: HTMLElement,
  groundAt: (x: number, y: number) => number,
  /** Die Reihe geht auf der Stelle (für Bilder vom Gang). */
  walkInPlace = false,
): LabPeople {
  const figures: Figure[] = [];
  const row: Figure[] = [];
  const tags: Array<{ element: HTMLElement; figure: Figure }> = [];
  const walkers: Array<{ figure: Figure; y: number; dir: 1 | -1; x: number }> = [];
  let labels = false;

  const place = (figure: Figure, x: number, y: number, facing: number): void => {
    figure.object.position.set(x, groundAt(x, y), -y);
    figure.object.rotation.y = facing;
    scene.add(figure.object);
    figures.push(figure);
  };

  const ready = (async () => {
    const made = await Promise.all(ROW.map((entry) => entry.make()));
    made.forEach((figure, i) => {
      place(figure, FIGURE_ROW.x, figureY(i), FIGURE_ROW.facing);
      row.push(figure);
      const element = document.createElement('div');
      element.className = `lab-tag lab-tag--${figure.kind}`;
      element.textContent = `${figure.kind === 'code' ? 'Code' : 'Paket'} · ${ROW[i].label}`;
      element.hidden = true;
      container.append(element);
      tags.push({ element, figure });
    });
    // Zwei Läufer auf dem Gehweg davor, erst außerhalb des Bildes.
    const [coder, packer] = await Promise.all([
      createFigure(
        lookFor('lab:laeufer', 'Mara', { feminine: true, hair: 'long', top: 'jacket', topColor: 4, age: 30 }),
        'lab:laeufer',
      ),
      createPackFigure('woman', 'laeufer', { topColor: 5 }),
    ]);
    for (const [figure, x, y, dir] of [
      [coder, 3.6, -12, -1],
      [packer, 4.6, -38, 1],
    ] as const) {
      place(figure, x, y, dir === -1 ? Math.PI : 0);
      walkers.push({ figure, x, y, dir });
    }
  })();

  const projected = new Vector3();
  return {
    ready,
    solo(index) {
      for (const figure of figures) figure.object.visible = index === null || figure === row[index];
    },
    setLabels(on) {
      labels = on;
      for (const tag of tags) tag.element.hidden = !on;
    },
    update(dt, camera) {
      for (const walker of walkers) {
        walker.y += walker.dir * 1.35 * dt * (walker.figure.kind === 'code' ? 1 : 1.1);
        if (walker.y < -40 || walker.y > -10) walker.dir = (walker.dir === 1 ? -1 : 1) as 1 | -1;
        const { object } = walker.figure;
        object.position.set(walker.x, groundAt(walker.x, walker.y), -walker.y);
        // Nach Norden (+y) schaut man nach −Z: Drehung π; nach Süden 0.
        object.rotation.y = walker.dir === 1 ? Math.PI : 0;
      }
      for (const figure of figures) {
        const walking = walkers.some((walker) => walker.figure === figure);
        figure.update(dt, walking ? 1.35 : walkInPlace ? 1.4 : 0);
      }
      if (!labels) return;
      const width = window.innerWidth;
      const height = window.innerHeight;
      for (const { element, figure } of tags) {
        projected.copy(figure.object.position);
        projected.y += figure.height + 0.22;
        projected.project(camera);
        const visible = projected.z < 1 && Math.abs(projected.x) < 1.1 && Math.abs(projected.y) < 1.1;
        element.style.display = visible ? '' : 'none';
        element.style.left = `${((projected.x + 1) / 2) * width}px`;
        element.style.top = `${((1 - projected.y) / 2) * height}px`;
      }
    },
    dispose() {
      for (const figure of figures) {
        scene.remove(figure.object);
        figure.dispose();
      }
      for (const tag of tags) tag.element.remove();
    },
  };
}
