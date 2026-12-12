// Stil-Labor des 3D-Spiels (Auftrag 53): eine Ecke am Chlodwigplatz zum Ansehen und Durchlaufen. Hier wird das Design
// festgelegt, bevor das Spiel gebaut wird: Stimmung und Licht, Pixelgröße der Texturen, Art der Figuren.
//
// Adresse: /3d/ (Entwicklung: npm run dev, dann http://localhost:5173/3d/). Parameter für Bilder:
//   ?ansicht=platz|torburg|kreisel|ring|gasse|figuren|ueberblick  &zeit=nacht|daemmerung|tag  &regen=0|1
//   &pixel=16|32  &ui=0 (ohne Bedienfeld)  &namen=0 (ohne Schilder)  &fokus=0..6 (Nahaufnahme einer Figur der Reihe)
//   &seite=1 (Nahaufnahme von der Seite)  &gehen=1 (die Reihe geht auf der Stelle)  &solo=1 (nur die Figur im Fokus)  &abstand=  &hoehe=

import './lab.css';
import { createPlayer } from '../engine/player';
import { createStage } from '../engine/stage';
import type { MoodId } from '../world/atmosphere';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { buildKiez } from '../world/kiez';
import { createPanel } from './panel';
import { createLabPeople, figureY } from './people';
import { FIGURE_ROW, LAB_SHOPS, VIEWS } from './views';

const MOOD_PARAM: Record<string, MoodId> = { nacht: 'night', daemmerung: 'dusk', tag: 'day' };

function start(): void {
  const container = document.getElementById('lab');
  if (!container) return;
  const params = new URLSearchParams(window.location.search);
  const state = {
    mood: MOOD_PARAM[params.get('zeit') ?? ''] ?? ('night' as MoodId),
    rain: params.has('regen') ? params.get('regen') === '1' : true,
    density: params.get('pixel') === '32' ? 32 : 16,
    view: VIEWS.find((view) => view.id === params.get('ansicht'))?.id ?? VIEWS[0].id,
  };

  const stage = createStage(container);
  const kiez = buildKiez(stage.scene, stage.renderer, KIEZ_CHLODWIGPLATZ, { density: state.density, shops: LAB_SHOPS });
  const player = createPlayer(
    stage.camera,
    stage.renderer.domElement,
    { collision: kiez.collision, groundAt: kiez.groundAt, half: kiez.data.half },
    (locked) => {
      panel.setHint(locked ? 'WASD laufen · Umschalt rennen · Esc gibt die Maus frei' : HINT);
    },
  );

  const applyMood = () => {
    kiez.setMood(state.mood, state.rain);
    const bloom = kiez.atmosphere.bloom;
    stage.setBloom(bloom.strength, bloom.radius, bloom.threshold);
  };
  const applyView = () => {
    const view = VIEWS.find((entry) => entry.id === state.view) ?? VIEWS[0];
    player.lookFrom(view.eye, view.target, view.free);
    showLabels();
  };

  const HINT = 'Klick ins Bild: umsehen · WASD laufen · Umschalt rennen';
  const panel = createPanel(
    container,
    'Stil-Labor · Chlodwigplatz',
    'Köln Tycoon 3D (Arbeitstitel). Hier legen wir den Look fest.',
    [
      {
        label: 'Tageszeit',
        choices: [
          { value: 'night', label: 'Nacht' },
          { value: 'dusk', label: 'Dämmerung' },
          { value: 'day', label: 'Tag' },
        ],
        get: () => state.mood,
        set: (value: MoodId) => {
          state.mood = value;
          applyMood();
        },
      },
      {
        label: 'Regen',
        choices: [
          { value: true, label: 'An' },
          { value: false, label: 'Aus' },
        ],
        get: () => state.rain,
        set: (value: boolean) => {
          state.rain = value;
          applyMood();
        },
      },
      {
        label: 'Pixel pro Meter',
        choices: [
          { value: 16, label: '16 (grob)' },
          { value: 32, label: '32 (fein)' },
        ],
        get: () => state.density,
        set: (value: number) => {
          state.density = value;
          kiez.setDensity(value);
        },
      },
      {
        label: 'Blickpunkt',
        choices: VIEWS.map((view) => ({ value: view.id, label: view.label })),
        get: () => state.view,
        set: (value: string) => {
          state.view = value;
          applyView();
        },
      },
    ],
  );
  panel.setHint(HINT);
  panel.setVisible(params.get('ui') !== '0');

  const people = createLabPeople(stage.scene, container, kiez.groundAt, params.get('gehen') === '1');
  const showLabels = () => people.setLabels(state.view === 'figuren' && params.get('namen') !== '0');
  const lab = { frames: 0, peopleReady: false };
  people.ready.then(() => {
    lab.peopleReady = true;
    showLabels();
    // ?fokus=<n>: ganz nah an die n-te Figur der Reihe (für Nahaufnahmen von Gesichtern).
    const focus = params.get('fokus');
    if (focus !== null) {
      const y = figureY(Number(focus));
      const distance = Number(params.get('abstand') ?? 1.9);
      const height = Number(params.get('hoehe') ?? 1.5);
      // seite=1: von der Seite (Süden) statt von vorn, für den Gang.
      const eye: [number, number, number] =
        params.get('seite') === '1' ? [FIGURE_ROW.x, y - distance, 1.4] : [FIGURE_ROW.x - distance, y, 1.7];
      player.lookFrom(eye, [FIGURE_ROW.x, y, height]);
      if (params.get('solo') === '1') people.solo(Number(focus));
    }
  });

  applyMood();
  applyView();

  let sinceStats = 1;
  stage.onFrame((dt) => {
    lab.frames++;
    player.update(dt);
    kiez.update(dt, stage.camera);
    people.update(dt, stage.camera);
    sinceStats += dt;
    if (sinceStats > 0.5) {
      sinceStats = 0;
      const s = stage.stats;
      panel.setStats(
        `${s.fps.toFixed(0).padStart(3)} Bilder/s\n${String(s.calls).padStart(3)} Draw Calls\n${(s.triangles / 1000).toFixed(0).padStart(3)} Tsd. Dreiecke\n` +
          `${kiez.stats.buildings} Häuser · ${kiez.stats.lamps} Laternen`,
      );
    }
  });
  stage.start();

  // Für Bildschirmfotos und zum Ausprobieren in der Konsole.
  Object.assign(window, {
    kiezLab: {
      lab,
      stage,
      kiez,
      player,
      state,
      set(next: Partial<typeof state>) {
        Object.assign(state, next);
        if (next.density !== undefined) kiez.setDensity(state.density);
        applyMood();
        if (next.view !== undefined) applyView();
        panel.refresh();
      },
    },
  });
}

start();
