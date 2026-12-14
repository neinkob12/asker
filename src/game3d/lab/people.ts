// Die Figuren im Stil-Labor: vor dem Büdchen am Platz stehen abwechselnd Figuren aus dem Code und aus dem freien Paket in
// einer Reihe, damit man sie nebeneinander vergleichen kann. Zwei weitere laufen auf dem Gehweg auf und ab (nur live).
// Dazu die Galerie (gallery.ts) mit zwanzig Figuren aus dem Code in vier Gruppen, in der Ansicht „Vielfalt“.

import { type Camera, type Scene, Vector3 } from 'three';
import { type Look, lookFor } from '../../core';
import { createFigure } from '../people/figure';
import { cycleSeconds } from '../people/motion';
import { createPackFigure } from '../people/packFigure';
import type { Mood } from '../people/paintFace';
import type { Figure, GestureKind } from '../people/types';
import { GALLERY } from './gallery';
import { FIGURE_ROW, GAIT_SHEET, GALLERY_ROW, galleryY } from './views';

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

/** Bis zu diesem Abstand (Meter) sehen die Figuren den Spieler an. */
const FOLLOW_RANGE = 7;

/** Wie lange eine im Labor gewählte Geste gehalten wird (praktisch: bis man sie abwählt). */
const HOLD = 1_000_000;

export interface LabPeople {
  /** Alle Figuren sind geladen und stehen in der Szene. */
  readonly ready: Promise<void>;
  /** Nur die n-te Figur der Reihe zeigen (null: alle). Für Nahaufnahmen ohne Nachbarn im Bild. */
  solo(index: number | null): void;
  /** Alle Figuren der Reihe zeigen diese Geste (null: keine). */
  setGesture(kind: GestureKind | null): void;
  /** Gesichtslicht aller Figuren: 0 = aus (Tag), 1 = voll (Nacht). */
  setNightLift(amount: number): void;
  /** Die Reihe durch acht Figuren in acht Phasen des Gangs ersetzen (für Bilder vom Gang). */
  setGait(on: boolean): void;
  /** Die Vielfalt zeigen: eine Gruppe der Galerie, auf Wunsch von hinten (null: Galerie aus, die Reihe steht wieder da). */
  setGallery(group: number | null, back?: boolean): void;
  /** Gesichtsausdruck aller Figuren der Galerie (null: jede ihren eigenen). */
  setMood(mood: Mood | null): void;
  setLabels(on: boolean): void;
  update(dt: number, camera: Camera): void;
  dispose(): void;
}

export function createLabPeople(
  scene: Scene,
  container: HTMLElement,
  groundAt: (x: number, y: number) => number,
  options: {
    walkInPlace?: boolean;
    gesture?: GestureKind | null;
    follow?: boolean;
    /** Die Galerie von Anfang an zeigen (die Figuren sind dann beim Fertigwerden von `ready` gebaut). */
    gallery?: { group: number; back: boolean } | null;
  } = {},
): LabPeople {
  const walkInPlace = options.walkInPlace ?? false;
  // Wer in der Nähe steht, sieht den Spieler an (Kopf folgt der Kamera).
  const follow = options.follow ?? true;
  let gesture = options.gesture ?? null;
  const figures: Figure[] = [];
  /** Die acht Phasen des Gangs: stehen eingefroren, werden nicht weiterbewegt. */
  const gait: Figure[] = [];
  let gaitOn = false;
  let gaitBuilding: Promise<void> | null = null;
  let lift = 0;
  const row: Figure[] = [];
  /** Die Galerie: alle Figuren auf einmal gebaut, zu sehen ist eine Gruppe. */
  const gallery: Figure[] = [];
  let galleryBuilding: Promise<void> | null = null;
  /** Stimmung für alle Figuren der Galerie (null: jede zeigt ihre eigene). */
  let moodOverride: Mood | null = null;
  let galleryState: { group: number; back: boolean } | null = options.gallery ?? null;
  const tags: Array<{ element: HTMLElement; figure: Figure }> = [];
  const walkers: Array<{ figure: Figure; y: number; dir: 1 | -1; x: number }> = [];
  let labels = false;

  const place = (figure: Figure, x: number, y: number, facing: number): void => {
    figure.object.position.set(x, groundAt(x, y), -y);
    figure.object.rotation.y = facing;
    figure.object.visible = !gaitOn && galleryState === null;
    figure.setNightLift(lift);
    if (moodOverride) figure.setMood(moodOverride);
    scene.add(figure.object);
    figures.push(figure);
  };

  /** Wer zu sehen ist: die Reihe samt Läufern, die acht Phasen des Gangs oder eine Gruppe der Galerie. */
  const refresh = (): void => {
    for (const figure of figures) figure.object.visible = !gaitOn && galleryState === null;
    for (const figure of gait) figure.object.visible = gaitOn;
    gallery.forEach((figure, i) => {
      const shown = galleryState !== null && Math.floor(i / GALLERY_ROW.count) === galleryState.group;
      figure.object.visible = shown;
      if (!shown || galleryState === null) return;
      const y = galleryY(i % GALLERY_ROW.count);
      figure.object.position.set(GALLERY_ROW.x, groundAt(GALLERY_ROW.x, y), -y);
      // Von vorn: Blick nach Westen (zur Kamera); von hinten: nach Osten, die Kamera sieht den Rücken.
      figure.object.rotation.y = galleryState.back ? Math.PI / 2 : -Math.PI / 2;
    });
  };

  const buildGallery = (): Promise<void> => {
    galleryBuilding ??= (async () => {
      GALLERY.forEach((entry, i) => {
        const key = `lab:gal:${i}`;
        const figure = createFigure(lookFor(key, entry.name, { ...CLEAN, ...entry.look }), key, entry.options);
        figure.setMood(moodOverride ?? entry.mood ?? 'neutral');
        figure.setNightLift(lift);
        figure.object.visible = false;
        scene.add(figure.object);
        gallery.push(figure);
        const element = document.createElement('div');
        element.className = 'lab-tag lab-tag--code';
        element.textContent = `${entry.name} · ${entry.note}`;
        element.hidden = !labels;
        container.append(element);
        tags.push({ element, figure });
      });
      applyGesture();
      refresh();
    })();
    return galleryBuilding;
  };

  const buildGait = (): Promise<void> => {
    gaitBuilding ??= (async () => {
      const look = lookFor('lab:gang', 'Gang', {
        ...CLEAN,
        age: 28,
        feminine: false,
        skin: 2,
        hair: 'short',
        hairColor: 1,
        top: 'jacket',
        topColor: 0,
      });
      const frame = 1 / 60;
      for (let i = 0; i < GAIT_SHEET.count; i++) {
        // Derselbe Schlüssel: gleiche Figur, gleicher Anfang. Erst einlaufen, dann i/8 eines Zyklus weiter.
        // Adresse: &gangtempo=<m/s> (Standard 1,4), &gangwinkel=<Grad> (0 Seite, -90 von vorn, 90 von hinten).
        const query = new URLSearchParams(location.search);
        const speed = Number(query.get('gangtempo')) || GAIT_SHEET.speed;
        const figure = createFigure(look, query.get('gangschluessel') ?? 'lab:gang');
        for (let k = 0; k < 120; k++) figure.update(frame, speed);
        const extra = (i / GAIT_SHEET.count) * cycleSeconds(speed);
        for (let t = 0; t < extra; t += frame) figure.update(frame, speed);
        const y = GAIT_SHEET.y + ((GAIT_SHEET.count - 1) / 2 - i) * GAIT_SHEET.step;
        figure.object.position.set(GAIT_SHEET.x, groundAt(GAIT_SHEET.x, y), -y);
        // Blick nach Süden (+Z), mit &gangwinkel= gedreht.
        figure.object.rotation.y = ((Number(query.get('gangwinkel')) || 0) * Math.PI) / 180;
        figure.object.visible = gaitOn;
        figure.setNightLift(lift);
        scene.add(figure.object);
        gait.push(figure);
      }
    })();
    return gaitBuilding;
  };

  const applyGesture = (): void => {
    for (const figure of [...row, ...gallery]) figure.gesture(gesture, HOLD);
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
    applyGesture();
    if (gaitBuilding) await gaitBuilding;
    if (galleryState) await buildGallery();
    refresh();
  })();

  const projected = new Vector3();
  return {
    ready,
    solo(index) {
      for (const figure of figures) figure.object.visible = index === null || figure === row[index];
    },
    setGesture(kind) {
      gesture = kind;
      applyGesture();
    },
    setNightLift(amount) {
      lift = amount;
      for (const figure of [...figures, ...gait, ...gallery]) figure.setNightLift(amount);
    },
    setGait(on) {
      gaitOn = on;
      // Im Gang-Bild stehen nur die acht Phasen; die Reihe und die Läufer sind ausgeblendet.
      refresh();
      if (on) void buildGait();
    },
    setGallery(group, back = false) {
      galleryState = group === null ? null : { group, back };
      refresh();
      if (group !== null) void buildGallery();
    },
    setMood(mood) {
      moodOverride = mood;
      gallery.forEach((figure, i) => {
        figure.setMood(mood ?? GALLERY[i].mood ?? 'neutral');
      });
      // Die Reihe zeigt entweder die gewählte Stimmung oder ihr ruhiges Gesicht.
      for (const figure of figures) figure.setMood(mood ?? 'neutral');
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
        const near = follow && figure.object.position.distanceTo(camera.position) < FOLLOW_RANGE;
        figure.lookAt(near ? camera.position : null);
        figure.update(dt, walking ? 1.35 : walkInPlace ? 1.4 : 0);
      }
      for (const figure of gallery) {
        if (!figure.object.visible) continue;
        const near = follow && figure.object.position.distanceTo(camera.position) < FOLLOW_RANGE;
        figure.lookAt(near ? camera.position : null);
        figure.update(dt, walkInPlace ? 1.4 : 0);
      }
      if (!labels) return;
      const width = window.innerWidth;
      const height = window.innerHeight;
      for (const { element, figure } of tags) {
        if (!figure.object.visible) {
          element.style.display = 'none';
          continue;
        }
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
      for (const figure of [...figures, ...gait, ...gallery]) {
        scene.remove(figure.object);
        figure.dispose();
      }
      for (const tag of tags) tag.element.remove();
    },
  };
}
