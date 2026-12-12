// Stil-Labor des 3D-Spiels (Auftrag 53): eine Ecke am Chlodwigplatz zum Ansehen und Durchlaufen. Hier wird das Design
// festgelegt, bevor das Spiel gebaut wird: Stimmung und Licht, Pixelgröße der Texturen, Art der Figuren.
//
// Adresse: /3d/ (Entwicklung: npm run dev, dann http://localhost:5173/3d/). Parameter für Bilder:
//   ?ansicht=platz|torburg|kreisel|ring|gasse|figuren|gang|vielfalt|ueberblick  &zeit=nacht|daemmerung|tag  &regen=0|1
//   &pixel=16|32  &ui=0 (ohne Bedienfeld)  &namen=0 (ohne Schilder)  &fokus=0..6 (Nahaufnahme einer Figur der Reihe)
//   &seite=1 (Nahaufnahme von der Seite)  &gehen=1 (die Reihe geht auf der Stelle)  &solo=1 (nur die Figur im Fokus)  &abstand=  &hoehe=
//   &geste=winken|handy|uebergabe|reden (die Reihe zeigt eine Geste)  &blick=0 (die Figuren sehen den Spieler nicht an)
//   &haende=handy|uebergabe|faeuste (Ego-Hände sofort in dieser Haltung; im Spiel: Tab Handy, G Übergabe, F Fäuste)
//   &anzeige=0 (ohne Anzeige: Uhr, Geld, Ort, Fadenkreuz)  &hinweis=1 (Anzeige mit Hinweis auf die Taste E)
//   &gruppe=1..4 (Ansicht Vielfalt: welche fünf Figuren)  &rueck=1 (von hinten)

import './lab.css';
import { lookFor } from '../../core';
import { createHands } from '../ego/hands';
import { createHud } from '../ego/hud';
import { LAB_TIMES } from '../ego/phoneScreen';
import { HAND_STATE_LABELS, HAND_STATES, type HandState } from '../ego/poses';
import { createPlayer } from '../engine/player';
import { createStage } from '../engine/stage';
import { GESTURE_LABELS, type GestureKind } from '../people/types';
import type { MoodId } from '../world/atmosphere';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { buildKiez } from '../world/kiez';
import { GALLERY_GROUPS } from './gallery';
import { createPanel } from './panel';
import { createLabPeople, figureY } from './people';
import { FIGURE_ROW, LAB_SHOPS, VIEWS } from './views';

const MOOD_PARAM: Record<string, MoodId> = { nacht: 'night', daemmerung: 'dusk', tag: 'day' };
const NIGHT_LIFT: Record<MoodId, number> = { night: 1, dusk: 0.5, day: 0 };
const GESTURE_PARAM: Partial<Record<string, GestureKind>> = {
  winken: 'wave',
  handy: 'phone',
  uebergabe: 'give',
  reden: 'talk',
};
const HANDS_PARAM: Partial<Record<string, HandState>> = { handy: 'phone', uebergabe: 'give', faeuste: 'fists' };
/** Tasten für die Ego-Hände: noch einmal drücken legt sie wieder weg. */
const HAND_KEYS: Partial<Record<string, HandState>> = { Tab: 'phone', KeyG: 'give', KeyF: 'fists' };

function start(): void {
  const container = document.getElementById('lab');
  if (!container) return;
  const params = new URLSearchParams(window.location.search);
  const state = {
    mood: MOOD_PARAM[params.get('zeit') ?? ''] ?? ('night' as MoodId),
    rain: params.has('regen') ? params.get('regen') === '1' : true,
    density: params.get('pixel') === '32' ? 32 : 16,
    view: VIEWS.find((view) => view.id === params.get('ansicht'))?.id ?? VIEWS[0].id,
    gesture: GESTURE_PARAM[params.get('geste') ?? ''] ?? null,
    hands: HANDS_PARAM[params.get('haende') ?? ''] ?? ('none' as HandState),
    hud: params.get('anzeige') !== '0',
    /** Ansicht „Vielfalt“: welche Gruppe der Galerie (ab 0) und von hinten? */
    group: Math.min(GALLERY_GROUPS - 1, Math.max(0, Math.round(Number(params.get('gruppe') ?? 1)) - 1 || 0)),
    back: params.get('rueck') === '1',
  };

  const stage = createStage(container);
  // Die Anzeige: im Labor mit erfundenen Werten (Uhrzeit nach Tageszeit, siehe applyMood).
  const hud = createHud(container, {
    time: LAB_TIMES.night.time,
    day: LAB_TIMES.night.day,
    weather: 'Regen',
    place: 'Chlodwigplatz',
    district: 'Südstadt',
    clean: 320,
    dirty: 1250,
    heat: 0.35,
    appointment: { who: 'Hein', where: 'Büdchen am Tor', at: LAB_TIMES.night.next, meters: 40 },
    prompt: params.get('hinweis') === '1' ? { key: 'E', text: 'Ansprechen', target: 'Murat' } : null,
  });
  hud.setVisible(state.hud);
  // Die Hände des Spielers: eigene Szene, die über die Welt gelegt wird (siehe ego/hands.ts).
  const hands = createHands(
    lookFor('lab:spieler', 'Du', { feminine: false, age: 26, skin: 3, top: 'hoodie', topColor: 2 }),
    'lab:spieler',
  );
  const handsLayer = stage.addOverlay(hands.scene, hands.camera);
  hands.warm(stage.renderer);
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
    // Gesichter und Hände leuchten im Dunkeln etwas mit (Nacht ganz, Dämmerung halb, Tag nicht).
    people.setNightLift(NIGHT_LIFT[state.mood]);
    hands.setMood(state.mood, state.rain);
    hands.setNightLift(NIGHT_LIFT[state.mood]);
    const clock = LAB_TIMES[state.mood];
    hud.set({
      time: clock.time,
      day: clock.day,
      weather: state.rain ? 'Regen' : state.mood === 'day' ? 'Bedeckt' : 'Klar',
      appointment: { who: 'Hein', where: 'Büdchen am Tor', at: clock.next, meters: 40 },
    });
    const bloom = kiez.atmosphere.bloom;
    stage.setBloom(bloom.strength, bloom.radius, bloom.threshold);
  };
  const applyView = () => {
    const view = VIEWS.find((entry) => entry.id === state.view) ?? VIEWS[0];
    player.lookFrom(view.eye, view.target, view.free);
    showLabels();
    people.setGait(state.view === 'gang');
    people.setGallery(state.view === 'vielfalt' ? state.group : null, state.back);
  };

  const HINT = 'Klick ins Bild: umsehen · WASD laufen · Umschalt rennen · Tab Handy · G Übergabe · F Fäuste';
  const setHands = (value: HandState, instant = false) => {
    state.hands = value;
    hands.setState(value, instant);
    handsLayer.setEnabled(hands.visible);
    panel.refresh();
  };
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
        label: 'Geste',
        choices: [
          { value: null, label: 'Keine' },
          ...(Object.keys(GESTURE_LABELS) as GestureKind[]).map((kind) => ({
            value: kind,
            label: GESTURE_LABELS[kind],
          })),
        ],
        get: () => state.gesture,
        set: (value: GestureKind | null) => {
          state.gesture = value;
          people.setGesture(value);
        },
      },
      {
        label: 'Hände (Tab · G · F)',
        choices: HAND_STATES.map((value) => ({ value, label: HAND_STATE_LABELS[value] })),
        get: () => state.hands,
        set: (value: HandState) => setHands(value),
      },
      {
        label: 'Anzeige',
        choices: [
          { value: true, label: 'An' },
          { value: false, label: 'Aus' },
        ],
        get: () => state.hud,
        set: (value: boolean) => {
          state.hud = value;
          hud.setVisible(value);
        },
      },
      {
        label: 'Vielfalt: Gruppe',
        choices: Array.from({ length: GALLERY_GROUPS }, (_, i) => ({ value: i, label: String(i + 1) })),
        get: () => state.group,
        set: (value: number) => {
          state.group = value;
          applyView();
        },
      },
      {
        label: 'Vielfalt: von hinten',
        choices: [
          { value: false, label: 'Aus' },
          { value: true, label: 'An' },
        ],
        get: () => state.back,
        set: (value: boolean) => {
          state.back = value;
          applyView();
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

  const people = createLabPeople(stage.scene, container, kiez.groundAt, {
    walkInPlace: params.get('gehen') === '1',
    gesture: state.gesture,
    follow: params.get('blick') !== '0',
    gallery: state.view === 'vielfalt' ? { group: state.group, back: state.back } : null,
  });
  const showLabels = () =>
    people.setLabels((state.view === 'figuren' || state.view === 'vielfalt') && params.get('namen') !== '0');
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
  setHands(state.hands, true);

  window.addEventListener('keydown', (event) => {
    const wanted = HAND_KEYS[event.code];
    if (!wanted || event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
    event.preventDefault();
    setHands(state.hands === wanted ? 'none' : wanted);
  });
  // Mit erhobenen Fäusten schlägt ein Klick zu (die Maus ist dann schon im Spiel gefangen).
  stage.renderer.domElement.addEventListener('pointerdown', (event) => {
    if (event.button === 0 && document.pointerLockElement === stage.renderer.domElement) hands.punch();
  });

  let sinceStats = 1;
  let lastYaw = player.yaw;
  let lastPitch = player.pitch;
  stage.onFrame((dt) => {
    lab.frames++;
    player.update(dt);
    // Die Hände hängen dem Blick leicht hinterher: Drehgeschwindigkeit aus der Kamera.
    hands.update(dt, {
      speed: player.speed,
      yawRate: (player.yaw - lastYaw) / Math.max(dt, 1e-3),
      pitchRate: (player.pitch - lastPitch) / Math.max(dt, 1e-3),
    });
    lastYaw = player.yaw;
    lastPitch = player.pitch;
    handsLayer.setEnabled(hands.visible);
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
      hands,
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
