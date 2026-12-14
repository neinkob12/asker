// Stil-Labor des 3D-Spiels (Auftrag 53): eine Ecke am Chlodwigplatz zum Ansehen und Durchlaufen. Hier wird das Design
// festgelegt, bevor das Spiel gebaut wird: Stimmung und Licht, Texturqualität, Art der Figuren.
//
// Adresse: /3d/ (Entwicklung: npm run dev, dann http://localhost:5173/3d/). Parameter für Bilder:
//   ?ansicht=platz|torburg|kreisel|ring|gasse|figuren|gang|vielfalt|ueberblick  &zeit=nacht|daemmerung|tag  &regen=0|1|auto
//   &textur=mittel|hoch (Texturqualität, Standard hoch)  &ui=0 (ohne Bedienfeld)  &namen=0 (ohne Schilder)  &fokus=0..6 (Nahaufnahme einer Figur der Reihe)
//   &seite=1 (Nahaufnahme von der Seite)  &gehen=1 (die Reihe geht auf der Stelle)  &solo=1 (nur die Figur im Fokus)  &abstand=  &hoehe=
//   &geste=winken|handy|uebergabe|reden (die Reihe zeigt eine Geste)  &blick=0 (die Figuren sehen den Spieler nicht an)
//   &haende=handy|uebergabe|faeuste (Ego-Hände sofort in dieser Haltung; im Spiel: Tab Handy, G Übergabe, F Fäuste)
//   &anzeige=0 (ohne Anzeige: Uhr, Geld, Ort, Fadenkreuz)  &hinweis=1 (Anzeige mit Hinweis auf die Taste E)
//   &gruppe=1..5 (Ansicht Vielfalt: welche fünf Figuren)  &rueck=1 (von hinten)
//   &stimmung=neutral|froh|wuetend|aengstlich|traurig (Gesichtsausdruck aller Figuren; ohne Angabe zeigt jede ihren eigenen)
//   &auto=1 (der Spieler sitzt am Start im nächsten geparkten Auto; &auto=rad oder &auto=roller: auf dem nächsten Fahrrad bzw.
//   E-Roller; im Spiel: E steigt ein, auf oder ab, W Gas (Rad: treten), S Bremse und Rückwärts, A D lenken, Leertaste
//   Handbremse, V Kamera Verfolger, weit oder Motorhaube, Maus dreht die Kamera um das Fahrzeug; zu Fuß springt die Leertaste)
//   &spuren=1 (Spurlage auf den Boden zeichnen)  &fps=1 (Anzeige: Bilder pro Sekunde und längstes Bild)  &leben=0 (ohne Leben auf der Straße)  &zeitpunkt=<Sekunden> (das Leben so weit vorspulen und anhalten, für Bilder)

import './lab.css';
import { lookFor } from '../../core';
import { createDriving } from '../drive';
import { createHands } from '../ego/hands';
import { createHud } from '../ego/hud';
import { MELEE } from '../ego/melee';
import { LAB_TIMES } from '../ego/phoneScreen';
import { HAND_STATE_LABELS, HAND_STATES, type HandState } from '../ego/poses';
import {
  choiceVisible,
  clockPlus,
  dazedness,
  downness,
  giveUp,
  hurt,
  isAlive,
  newVitals,
  reviveWithJoint,
  smokeProgress,
  speedFactor,
  stepVitals,
  VITALS,
} from '../ego/vitals';
import { fallDamage } from '../engine/body';
import { DynamicColliders } from '../engine/colliders';
import { createPlayer } from '../engine/player';
import { createStage } from '../engine/stage';
import { createLife } from '../life';
import type { PunchResult } from '../life/fights';
import { createTramRide } from '../life/tramRide';
import { MOOD_LABELS, MOODS, type Mood } from '../people/paintFace';
import { GESTURE_LABELS, type GestureKind } from '../people/types';
import type { TextureQuality } from '../textures/atlas';
import type { MoodId } from '../world/atmosphere';
import { KIEZ_CHLODWIGPLATZ } from '../world/data/chlodwigplatz';
import { GALLERY_PER_ROW, galleryIds } from '../world/gallery';
import { roomToWorld } from '../world/interiors/plan';
import { buildKiez } from '../world/kiez';
import { isRaining, weatherPlan } from '../world/weather';
import { createFightUi } from './fightUi';
import { GALLERY_GROUPS } from './gallery';
import { addLaneDebug } from './laneDebug';
import { createPanel } from './panel';
import { createLabPeople, figureY } from './people';
import { FIGURE_ROW, LAB_SHOPS, ROOM_CAMS, type RoomCam, roomCamera, VIEWS } from './views';

const MOOD_PARAM: Record<string, MoodId> = { nacht: 'night', daemmerung: 'dusk', tag: 'day' };
const NIGHT_LIFT: Record<MoodId, number> = { night: 1, dusk: 0.5, day: 0 };
const MOOD_FACE_PARAM: Partial<Record<string, Mood>> = {
  neutral: 'neutral',
  froh: 'happy',
  wuetend: 'angry',
  aengstlich: 'scared',
  traurig: 'sad',
};
const GESTURE_PARAM: Partial<Record<string, GestureKind>> = {
  winken: 'wave',
  handy: 'phone',
  uebergabe: 'give',
  reden: 'talk',
};
const HANDS_PARAM: Partial<Record<string, HandState>> = {
  handy: 'phone',
  uebergabe: 'give',
  faeuste: 'fists',
  joint: 'joint',
};
/** Tasten für die Ego-Hände: noch einmal drücken legt sie wieder weg. */
const HAND_KEYS: Partial<Record<string, HandState>> = { Tab: 'phone', KeyG: 'give', KeyF: 'fists' };

/** Wo der Spieler nach dem Aufgeben aufwacht: die Ansicht des Labors (später: Krankenhaus). */
const RESPAWN_VIEW = 'buedchen';

/** Grundwert der Aufmerksamkeit in der Anzeige (erfunden im Labor). */
const HEAT_BASE = 0.35;

function start(): void {
  const container = document.getElementById('lab');
  if (!container) return;
  const params = new URLSearchParams(window.location.search);
  const state = {
    mood: MOOD_PARAM[params.get('zeit') ?? ''] ?? ('night' as MoodId),
    /** Regen: 'auto' folgt dem Wetterplan (nur manchmal), '1' dauernd, '0' nie. */
    rainMode: (['0', '1'].includes(params.get('regen') ?? '') ? params.get('regen') : 'auto') as '0' | '1' | 'auto',
    rain: params.get('regen') === '1',
    quality: (params.get('textur') === 'mittel' ? 'medium' : 'high') as TextureQuality,
    view: VIEWS.find((view) => view.id === params.get('ansicht'))?.id ?? VIEWS[0].id,
    /** Blick in die Läden (Ansichten mit Raum): hinein, zurück, Seite, von draußen, durchs Fenster. */
    cam: (ROOM_CAMS.find((cam) => cam === params.get('richtung')) ?? 'hinein') as RoomCam,
    gesture: GESTURE_PARAM[params.get('geste') ?? ''] ?? null,
    hands: HANDS_PARAM[params.get('haende') ?? ''] ?? ('none' as HandState),
    hud: params.get('anzeige') !== '0',
    /** Ansicht „Vielfalt“: welche Gruppe der Galerie (ab 0) und von hinten? */
    group: Math.min(GALLERY_GROUPS - 1, Math.max(0, Math.round(Number(params.get('gruppe') ?? 1)) - 1 || 0)),
    back: params.get('rueck') === '1',
    /** Gesichtsausdruck aller Figuren der Galerie (null: jede ihren eigenen). */
    face: MOOD_FACE_PARAM[params.get('stimmung') ?? ''] ?? (null as Mood | null),
  };

  const stage = createStage(container);
  /** Der Spieler: Gesundheit, Joints, Geld und der Ablauf beim Hinfallen (ego/vitals.ts). */
  const vitals = newVitals();
  const startJoints = Number(params.get('joints'));
  if (params.get('joints') !== null && Number.isFinite(startJoints))
    vitals.joints = Math.max(0, Math.round(startJoints));
  // Die Anzeige: im Labor mit erfundenen Werten (Uhrzeit nach Tageszeit, siehe applyMood).
  const hud = createHud(container, {
    time: LAB_TIMES.night.time,
    day: LAB_TIMES.night.day,
    weather: 'Regen',
    place: 'Chlodwigplatz',
    district: 'Südstadt',
    clean: vitals.clean,
    dirty: vitals.dirty,
    joints: vitals.joints,
    heat: HEAT_BASE,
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
  const kiez = buildKiez(stage.scene, stage.renderer, KIEZ_CHLODWIGPLATZ, { quality: state.quality, shops: LAB_SHOPS });
  // Bewegliche Hindernisse (Autos, Leute, Bahn): das Leben trägt sie ein, der Spieler läuft nicht hindurch.
  const colliders = new DynamicColliders();
  const player = createPlayer(
    stage.camera,
    stage.renderer.domElement,
    {
      collision: kiez.collision,
      dynamic: colliders,
      solids: kiez.solids,
      groundAt: kiez.groundAt,
      half: kiez.data.half,
    },
    (locked) => {
      panel.setHint(locked ? 'WASD laufen · Umschalt rennen · Leertaste springen · Esc gibt die Maus frei' : HINT);
    },
  );

  /** Stunde der Tageszeit im Labor (aus der Uhr der Anzeige); &uhr=14.5 setzt sie von Hand (Öffnungszeiten der Läden). */
  const hourOf = (mood: MoodId): number => {
    const forced = Number(params.get('uhr'));
    if (params.get('uhr') !== null && Number.isFinite(forced)) return forced;
    const [h, min] = LAB_TIMES[mood].time.split(':').map(Number);
    return h + min / 60;
  };
  const applyMood = () => {
    kiez.setMood(state.mood, state.rain);
    kiez.interiors.setHour(hourOf(state.mood));
    // Gesichter und Hände leuchten im Dunkeln etwas mit (Nacht ganz, Dämmerung halb, Tag nicht).
    people.setNightLift(NIGHT_LIFT[state.mood]);
    life?.setMood(state.mood, state.rain);
    driving.setMood(kiez.atmosphere.night);
    hands.setMood(state.mood, state.rain);
    hands.setNightLift(NIGHT_LIFT[state.mood]);
    const clock = LAB_TIMES[state.mood];
    hud.set({
      time: clockPlus(clock.time, vitals.awayMinutes),
      day: clock.day,
      weather: state.rain ? 'Regen' : state.mood === 'day' ? 'Bedeckt' : 'Klar',
      appointment: { who: 'Hein', where: 'Büdchen am Tor', at: clock.next, meters: 40 },
    });
    const bloom = kiez.atmosphere.bloom;
    stage.setBloom(bloom.strength, bloom.radius, bloom.threshold);
  };
  const applyView = () => {
    const view = VIEWS.find((entry) => entry.id === state.view) ?? VIEWS[0];
    if (view.room) {
      // Der nächste Laden dieser Art am Platz: Auge und Ziel kommen aus seinem Plan.
      const shop = view.room.shop;
      const plans = kiez.buildings.interiors
        .filter((plan) => plan.shopId === shop)
        .sort((a, b) => Math.hypot(a.ox, a.oy + 30) - Math.hypot(b.ox, b.oy + 30));
      const plan = plans[0];
      if (plan) {
        const cam = roomCamera(state.cam, plan.width, plan.depth, plan.doorU);
        const at = (p: readonly [number, number, number]): [number, number, number] => {
          const [x, y] = roomToWorld(plan, p[0], p[1]);
          return [x, y, p[2] + 0.14];
        };
        player.lookFrom(at(cam.eye), at(cam.target), view.free);
        showLabels();
        return;
      }
    }
    // Eigener Kamerastand für Bilder: ?ort=x,y,z&ziel=x,y,z (&frei=1 schwebt).
    const at = (name: string) => {
      const v = (params.get(name) ?? '').split(',').map(Number);
      return v.length === 3 && v.every(Number.isFinite) ? (v as [number, number, number]) : null;
    };
    const eye = at('ort') ?? view.eye;
    const target = at('ziel') ?? view.target;
    player.lookFrom(eye, target, params.get('frei') === '1' || (view.free ?? false));
    showLabels();
    people.setGait(state.view === 'gang');
    people.setGallery(state.view === 'vielfalt' ? state.group : null, state.back);
  };

  const HINT =
    'Klick ins Bild: umsehen · WASD laufen · Umschalt rennen · Leertaste springen · E Auto nehmen oder grüßen · Tab Handy · G Übergabe · F Fäuste (im Auto: W S A D, Leertaste Handbremse, V)';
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
          { value: 'auto', label: 'Mal so, mal so' },
          { value: '1', label: 'Dauernd' },
          { value: '0', label: 'Nie' },
        ],
        get: () => state.rainMode,
        set: (value: '0' | '1' | 'auto') => {
          state.rainMode = value;
          clock = 0;
          state.rain = value === '1';
          applyMood();
        },
      },
      {
        label: 'Texturqualität',
        choices: [
          { value: 'medium', label: 'Mittel (32 px/m)' },
          { value: 'high', label: 'Hoch (64 px/m)' },
        ],
        get: () => state.quality,
        set: (value: TextureQuality) => {
          state.quality = value;
          kiez.setQuality(value);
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
        label: 'Gesichter',
        choices: [
          { value: null, label: 'Je eigener' },
          ...MOODS.map((mood) => ({ value: mood as Mood | null, label: MOOD_LABELS[mood] })),
        ],
        get: () => state.face,
        set: (value: Mood | null) => {
          state.face = value;
          people.setMood(value);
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
        label: 'Blick im Laden',
        choices: ROOM_CAMS.map((value) => ({
          value,
          label: { hinein: 'Hinein', zurueck: 'Zurück', seite: 'Seite', aussen: 'Außen', fenster: 'Fenster' }[value],
        })),
        get: () => state.cam,
        set: (value: RoomCam) => {
          state.cam = value;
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
  people.setMood(state.face);
  // Leben auf der Straße (life/): Passanten, Szenen, Verkehr, Stadtbahn, Tauben. Die Figurenreihe bleibt frei.
  const life =
    params.get('leben') === '0'
      ? null
      : createLife(stage.scene, kiez, {
          colliders,
          keepClear: Array.from({ length: 7 }, (_, i) => ({ x: FIGURE_ROW.x, y: figureY(i), r: 1.1 })),
        });
  // &spuren=1: Spurlage, freie Fahrbahn und Parkstreifen flach auf den Boden gezeichnet (lab/laneDebug.ts).
  if (params.get('spuren') === '1') addLaneDebug(stage.scene, kiez);
  // Autos klauen und fahren (drive/): E steigt ein und aus, die Kamera gehört dann dem Fahren.
  const driving = createDriving({
    stage,
    kiez,
    life,
    player,
    colliders,
    container,
    addHeat: (amount) => {
      heat = Math.min(1, heat + amount);
      hud.set({ heat });
    },
    onMode: (on) => {
      if (on) setHands('none', true);
      hud.set({ prompt: null });
      lastPrompt = '';
    },
  });
  // Stadtbahn: durch die offene Tür einsteigen, mitfahren, hinsetzen, aussteigen (life/tramRide.ts).
  const tramRide = createTramRide({
    player,
    camera: stage.camera,
    life,
    groundAt: kiez.groundAt,
    container,
    canBoard: () => !driving.active,
    onMode: (on) => {
      if (on) setHands('none', true);
      hud.set({ prompt: null });
      lastPrompt = '';
    },
  });
  const ids = galleryIds(window.location.search);
  const moment = params.get('zeitpunkt');
  const showLabels = () =>
    people.setLabels((state.view === 'figuren' || state.view === 'vielfalt') && params.get('namen') !== '0');
  const lab = {
    frames: 0,
    peopleReady: false,
    lifeReady: life === null,
    /** Ergebnis des letzten Schlags (zum Prüfen). */
    lastPunch: null as PunchResult | null,
  };
  people.ready.then(() => {
    lab.peopleReady = true;
    showLabels();
    // ?fokus=<n>: ganz nah an die n-te Figur der Reihe (für Nahaufnahmen von Gesichtern).
    const focus = params.get('fokus');
    const gallery = kiez.props.gallery;
    if (gallery) {
      // ?moebel=alle|<kennungen>: Möbelgalerie. fokus=<n>: n-tes Möbel, abstand/hoehe wie bei den Figuren.
      const distance = Number(params.get('abstand') ?? 9);
      const height = Number(params.get('hoehe') ?? 1);
      const rise = Number(params.get('oben') ?? 1.6);
      const first = focus === null ? null : Number(focus);
      const cols = GALLERY_PER_ROW;
      const spacing = gallery.spacing;
      const gx =
        first === null ? gallery.x : gallery.x - (Math.min(ids.length, cols) / 2 - 0.5 - (first % cols)) * spacing;
      const gy =
        first === null
          ? gallery.y
          : gallery.y + ((Math.ceil(ids.length / cols) - 1) / 2 - Math.floor(first / cols)) * spacing;
      player.lookFrom([gx, gy - distance, rise], [gx, gy, height], true);
    } else if (focus !== null) {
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
    if (!wanted || event.repeat || event.ctrlKey || event.metaKey || event.altKey || driving.active || tramRide.active)
      return;
    event.preventDefault();
    setHands(state.hands === wanted ? 'none' : wanted);
  });
  // Mit erhobenen Fäusten schlägt ein Klick zu (die Maus ist dann schon im Spiel gefangen).
  // Der Treffer zählt, wenn die Faust vorn ist (MELEE.impactAt): Wer dann im Kegel vor dem Spieler steht, wird getroffen.
  let swing = -1;
  let swingHeavy = false;
  /** Seit wann die linke Taste gehalten wird (Sekunden, −1 = nicht gedrückt): Halten holt aus, Loslassen schlägt hart zu. */
  let held = -1;
  const CHARGE_SECONDS = 0.45;
  const fightUi = createFightUi(container);
  /** Kurzes Einfrieren beim Treffer (Hit-Stop): Welt und Leben stehen, Spieler und Hände laufen weiter. */
  let hitStop = 0;
  const fists = () => state.hands === 'fists' && isAlive(vitals) && !driving.active && !tramRide.active;
  const canvas = stage.renderer.domElement;
  const inGame = () => document.pointerLockElement === canvas;
  canvas.addEventListener('pointerdown', (event) => {
    if (!inGame() || driving.active || tramRide.active) return;
    if (event.button === 0 && fists()) held = 0;
    if (event.button === 2 && fists()) {
      hands.block(true);
      life?.setBlocking(true);
    }
  });
  window.addEventListener('pointerup', (event) => {
    if (event.button === 0 && held >= 0) {
      const heavy = held >= CHARGE_SECONDS;
      held = -1;
      hands.charge(0);
      throwPunch(heavy);
    }
    if (event.button === 2) {
      hands.block(false);
      life?.setBlocking(false);
    }
  });
  canvas.addEventListener('contextmenu', (event) => event.preventDefault());
  const throwPunch = (heavy = false) => {
    if (hands.punch({ heavy })) {
      swing = heavy ? MELEE.impactAt + 0.14 : MELEE.impactAt;
      swingHeavy = heavy;
    }
  };
  const resolveSwing = (dt: number) => {
    if (held >= 0) {
      held += dt;
      hands.charge(Math.min(1, held / CHARGE_SECONDS));
    }
    if (swing < 0) return;
    swing -= dt;
    if (swing >= 0) return;
    swing = -1;
    const heavy = swingHeavy;
    // nextArm ist der andere Arm als der, der gerade zugeschlagen hat.
    const usedArm: 'L' | 'R' = hands.nextArm === 'left' ? 'R' : 'L';
    const result = life?.punch(
      { x: player.x, y: player.y, yaw: player.yaw, pitch: player.pitch },
      { hand: usedArm, heavy },
    );
    lab.lastPunch = result ?? null;
    if (!result?.hit) return;
    if (result.outcome === 'blocked') {
      player.kick(0.012, 0);
      hitStop = 0.03;
      hands.impact(0.5);
      return;
    }
    hands.impact(result.down ? 1 : heavy ? 0.95 : 0.8);
    // Kamera-Ruck, kurzes Einfrieren und steigende Aufmerksamkeit (Totschlag zieht die Polizei am stärksten an).
    player.kick(heavy ? 0.055 : 0.035, (usedArm === 'L' ? -1 : 1) * 0.012);
    hitStop = heavy || result.down ? 0.07 : 0.045;
    const more = result.dead ? 0.6 : result.ko ? 0.35 : result.down ? 0.18 : heavy ? 0.1 : 0.07;
    heat = Math.min(1, heat + more);
    hud.set({ heat });
  };
  /** Kippen der Kamera nach einem Treffer (Bogenmaß), klingt ab. */
  let hitRoll = 0;
  /** Laufzeit für das Schwanken nach dem Joint (Sekunden). */
  let clock2 = 0;
  /** Gegenschläge auf den Spieler: Ruck in Schlagrichtung, Kippen, roter Rand, Abzug von der Gesundheit; bei 0 geht er zu Boden. */
  const takeHits = () => {
    for (const hit of life?.takePlayerHits() ?? []) {
      if (hit.result === 'blocked') {
        player.kick(0.015 + hit.damage * 0.5, hit.side * 0.012);
        hands.impact(0.4);
        continue;
      }
      if (hit.result !== 'hit') continue;
      // Der Kopf schnappt weg: Ein Haken von rechts dreht den Blick nach links, jeder Treffer nickt nach oben und kippt.
      const hard = Math.min(1, hit.damage / 0.19);
      player.kick(0.03 + 0.07 * hard, hit.side * (0.035 + 0.075 * hard));
      hitRoll += -hit.side * (0.03 + 0.05 * hard);
      hitStop = Math.max(hitStop, 0.05 + 0.04 * hard);
      if (hurt(vitals, hit.damage)) goDown();
    }
  };
  /** Hände, die der Spieler vor dem Hinfallen hatte (kommen beim Aufstehen zurück). */
  let handsBeforeDown: HandState = 'none';
  /** Der Spieler geht zu Boden: Fäuste runter, nichts mehr gehalten; im Auto zuerst aussteigen. Angreifer lassen ab. */
  const goDown = () => {
    held = -1;
    hands.charge(0);
    hands.block(false);
    life?.setBlocking(false);
    if (driving.active) driving.exit();
    handsBeforeDown = state.hands;
    setHands('none');
    player.setDown(true);
    life?.setPlayerDown(true);
  };
  /** Nach Joint oder Aufwachen steht er wieder: Bewegung, Hände und Angreifer wie vorher. */
  const getUp = () => {
    player.setDown(false);
    life?.setPlayerDown(false);
    if (state.hands === 'none') setHands(handsBeforeDown);
  };
  /** Der Spieler wacht am festen Ort auf (Büdchen am Tor): Ort, Uhr, Geld und Joints der Anzeige. */
  const respawnAt = () => {
    const view = VIEWS.find((entry) => entry.id === RESPAWN_VIEW) ?? VIEWS[0];
    player.lookFrom(view.eye, view.target);
    const clock = LAB_TIMES[state.mood];
    hud.set({
      clean: vitals.clean,
      dirty: vitals.dirty,
      joints: vitals.joints,
      time: clockPlus(clock.time, vitals.awayMinutes),
    });
    hud.showLoss(vitals.lost);
  };
  /** Joint rauchen (J oder 1) oder aufgeben (Enter oder 2), solange das Auswahlfeld da ist. */
  window.addEventListener('keydown', (event) => {
    if (event.repeat || event.ctrlKey || event.metaKey || event.altKey || !choiceVisible(vitals)) return;
    if (event.code === 'KeyJ' || event.code === 'Digit1' || event.code === 'Numpad1') {
      if (reviveWithJoint(vitals)) {
        setHands('joint', true);
        hands.setJointProgress(0);
        hud.set({ joints: vitals.joints });
      }
    } else if (
      event.code === 'Enter' ||
      event.code === 'NumpadEnter' ||
      event.code === 'Digit2' ||
      event.code === 'Numpad2'
    ) {
      giveUp(vitals);
    }
  });
  /** Aufprall nach einem hohen Fall (über 2,5 m): Schaden, harter Stoß; normale Sprünge kosten nichts. */
  const takeFall = () => {
    const impact = player.takeLanding();
    const damage = fallDamage(impact);
    if (damage <= 0) return;
    player.kick(0.07, 0);
    hands.impact(0.6);
    hitStop = Math.max(hitStop, 0.06);
    if (hurt(vitals, damage)) goDown();
  };

  // Wetter: Im Modus „Mal so, mal so“ regnet es nur manchmal, nach einem festen Plan (world/weather.ts).
  const weather = weatherPlan('labor');
  let clock = 0;
  let sinceStats = 1;
  let lastPrompt = '';
  window.addEventListener('keydown', (event) => {
    if (event.code !== 'KeyE' || event.repeat) return;
    // In oder an der Stadtbahn: Einsteigen, Hinsetzen, Aufstehen, Aussteigen.
    if (tramRide.interact()) return;
    // Im Auto: aussteigen. Sonst hat der Laden Vorrang, wenn er einen Hinweis zeigt, sonst das Auto neben einem.
    if (driving.active) driving.exit();
    else if (kiez.interiors.prompt()) kiez.interiors.interact();
    else driving.enter();
  });
  let heat = HEAT_BASE;
  let lastYaw = player.yaw;
  let lastPitch = player.pitch;
  // &fps=1: kleine Anzeige mit Bildern pro Sekunde und dem längsten Bild der letzten Sekunde.
  let fpsBox: HTMLDivElement | null = null;
  if (params.get('fps') === '1') {
    fpsBox = document.createElement('div');
    fpsBox.style.cssText =
      'position:fixed;right:8px;bottom:8px;z-index:9;padding:4px 8px;border-radius:4px;background:rgba(0,0,0,.6);' +
      'color:#9f9;font:12px/1.3 monospace;pointer-events:none;white-space:pre';
    document.body.append(fpsBox);
  }
  const fpsWindow: { t: number; dt: number }[] = [];
  let fpsClock = 0;
  /**
   * Übersetzt alle Shader einmal jetzt, auch die der gerade versteckten Dinge (Figuren im Vorrat, Fahrzeuge, die erst
   * später ins Bild kommen). Sonst hängt das Spiel beim ersten Auftauchen kurz, weil der Browser das Programm erst dann baut.
   */
  const warmShaders = () => {
    const hidden: { visible: boolean }[] = [];
    stage.scene.traverse((object) => {
      if (!object.visible) {
        hidden.push(object);
        object.visible = true;
      }
    });
    stage.renderer.compile(stage.scene, stage.camera);
    for (const object of hidden) object.visible = false;
  };
  /** Ein Schritt von Spieler, Händen, Kiez und Leben (ohne Zeichnen); auch von Hand aufrufbar, für Proben. */
  const simulate = (dt: number) => {
    player.update(dt);
    takeFall();
    driving.update(dt, stage.camera);
    resolveSwing(dt);
    takeHits();
    for (const event of stepVitals(vitals, dt)) {
      if (event === 'revived') {
        // Der Zug ist vorbei: Hände weg, er rappelt sich auf (die Gesundheit ist zum Teil zurück).
        setHands('none');
        player.kick(0.02, 0);
      } else if (event === 'stood') getUp();
      else if (event === 'respawn') respawnAt();
      else if (event === 'awake') getUp();
    }
    if (vitals.phase === 'smoking') hands.setJointProgress(smokeProgress(vitals));
    const lying = downness(vitals);
    const daze = dazedness(vitals);
    player.setSpeedScale(speedFactor(vitals));
    hitRoll *= Math.exp(-dt * 7);
    // Am Boden: Kamera sackt nach unten und kippt zur Seite; benommen schwankt das Bild leicht.
    clock2 += dt;
    stage.camera.rotation.z = lying * 1.15 + hitRoll + Math.sin(clock2 * 1.7) * 0.035 * daze;
    stage.camera.rotation.x += lying * -0.12 + Math.sin(clock2 * 1.1 + 1) * 0.022 * daze;
    stage.camera.position.y -= lying * 1.28;
    fightUi.update(vitals);
    // Hit-Stop: die Welt steht einen Augenblick, Spieler und Hände laufen weiter.
    const worldDt = hitStop > 0 ? 0 : dt;
    hitStop = Math.max(0, hitStop - dt);
    // Die Hände hängen dem Blick leicht hinterher: Drehgeschwindigkeit aus der Kamera.
    hands.update(dt, {
      speed: player.speed,
      vertical: player.verticalSpeed,
      yawRate: (player.yaw - lastYaw) / Math.max(dt, 1e-3),
      pitchRate: (player.pitch - lastPitch) / Math.max(dt, 1e-3),
      dip: player.eye.dip,
      nod: player.eye.nod,
    });
    lastYaw = player.yaw;
    lastPitch = player.pitch;
    handsLayer.setEnabled(hands.visible);
    kiez.update(worldDt, stage.camera);
    // Läden: Hinweis „Hallo sagen“, wenn man eine Person im Laden ansieht.
    const shopPrompt = tramRide.active
      ? tramRide.prompt()
      : driving.active
        ? driving.prompt()
        : (tramRide.prompt() ?? kiez.interiors.prompt() ?? driving.prompt());
    const promptKey = shopPrompt
      ? `${shopPrompt.text}|${shopPrompt.target}|${'after' in shopPrompt ? shopPrompt.after : ''}`
      : '';
    if (promptKey !== lastPrompt && params.get('hinweis') !== '1') {
      lastPrompt = promptKey;
      hud.set({ prompt: shopPrompt });
    }
    people.update(dt, stage.camera);
    life?.update(worldDt, stage.camera);
    // Nach dem Leben: Kamera und Zug im selben Bild.
    tramRide.update(dt);
  };
  stage.onFrame((dt) => {
    lab.frames++;
    if (fpsBox) {
      fpsClock += dt;
      fpsWindow.push({ t: fpsClock, dt });
      while (fpsWindow.length > 1 && fpsClock - fpsWindow[0].t > 1) fpsWindow.shift();
      if (lab.frames % 6 === 0) {
        const longest = Math.max(...fpsWindow.map((frame) => frame.dt));
        fpsBox.textContent = `${fpsWindow.length} Bilder/s\nlängstes Bild ${(longest * 1000).toFixed(0)} ms`;
        fpsBox.style.color = longest > 0.033 ? '#fc6' : '#9f9';
      }
    }
    if (state.rainMode === 'auto') {
      clock += dt;
      const raining = isRaining(weather, clock);
      if (raining !== state.rain) {
        state.rain = raining;
        applyMood();
      }
    }
    simulate(dt);
    // &zeitpunkt=: sobald alle Figuren stehen, vorspulen und anhalten (fester Zustand für Bilder).
    if (life && !lab.lifeReady && life.ready) {
      if (moment !== null) life.advance(Number(moment) || 0, stage.camera);
      lab.lifeReady = true;
      warmShaders();
    }
    sinceStats += dt;
    if (sinceStats > 0.5) {
      sinceStats = 0;
      // Die Aufmerksamkeit klingt langsam ab, bis zum Grundwert.
      if (heat > HEAT_BASE) {
        heat = Math.max(HEAT_BASE, heat - 0.012);
        hud.set({ heat });
      }
      const s = stage.stats;
      panel.setStats(
        `${s.fps.toFixed(0).padStart(3)} Bilder/s\n${String(s.calls).padStart(3)} Draw Calls\n${(s.triangles / 1000).toFixed(0).padStart(3)} Tsd. Dreiecke\n` +
          `${kiez.stats.buildings} Häuser · ${kiez.stats.lamps} Laternen` +
          (life ? `\n${life.stats.people} Leute · ${life.stats.vehicles + life.stats.trams} Fahrzeuge` : ''),
      );
    }
  });
  // &auto=1: gleich im nächsten geparkten Auto sitzen (Bilder und Tests).
  const autoStart = params.get('auto');
  if (autoStart === '1') driving.enterNearest(80);
  else if (autoStart === 'rad') driving.enterNearest(80, 'bike');
  else if (autoStart === 'roller') driving.enterNearest(80, 'escooter');
  stage.start();
  /** Spieler-Haken zum Prüfen: `kill()` schickt ihn zu Boden, `state` ist der ganze Zustand (ego/vitals.ts). */
  const vitalsHook = {
    state: vitals,
    kill() {
      if (hurt(vitals, 1)) goDown();
      return vitals.phase;
    },
    /** Wie die Taste J bzw. Enter, ohne Warten auf das Auswahlfeld (für Proben). */
    joint() {
      vitals.time = Math.max(vitals.time, VITALS.choiceDelay);
      const ok = reviveWithJoint(vitals);
      if (ok) {
        setHands('joint', true);
        hands.setJointProgress(0);
        hud.set({ joints: vitals.joints });
      }
      return ok;
    },
    giveUp() {
      vitals.time = Math.max(vitals.time, VITALS.choiceDelay);
      return giveUp(vitals);
    },
  };
  // &tot=1: gleich am Boden liegen (Bilder und Proben des Auswahlfelds).
  if (params.get('tot') === '1') vitalsHook.kill();

  // Für Bildschirmfotos und zum Ausprobieren in der Konsole.
  Object.assign(window, {
    kiezLab: {
      lab,
      stage,
      kiez,
      player,
      hands,
      handsLayer,
      life,
      colliders,
      punch: throwPunch,
      simulate,
      vitals: vitalsHook,
      /** Kampf ausprobieren: Leute in der Nähe und den Spieler vor eine von ihnen stellen. */
      fight: {
        people: () => life?.people() ?? [],
        /** Stellt den Spieler `distance` Meter vor die Person mit dem Index `index` (nächste zuerst) und lässt ihn sie ansehen. */
        face(index = 0, distance = 1, from = 0) {
          const people = (life?.people() ?? [])
            .filter((p) => p.phase === 'idle')
            .map((p) => ({ ...p, d: Math.hypot(p.x - player.x, p.y - player.y) }))
            .sort((a, b) => a.d - b.d);
          const target = people[index];
          if (!target) return null;
          // Von der Seite, aus der die Person kommt (from = 0: von vorn, ±π/2: von der Seite).
          const heading = target.heading;
          const dirX = Math.sin(heading + from);
          const dirY = -Math.cos(heading + from);
          const ex = target.x + dirX * distance;
          const ey = target.y + dirY * distance;
          player.lookFrom([ex, ey, 0], [target.x, target.y, 1.5]);
          return target;
        },
        life,
      },
      ride: tramRide,
      drive: {
        /** Steigt ein: in das Auto in Reichweite, sonst in das nächste geparkte im Umkreis von 60 m. */
        enter: () => driving.enter() || driving.enterNearest(60),
        /** Steigt in das nächste geparkte Fahrzeug eines Modells (`'bike'`, `'escooter'`, `'klein'` …) im Umkreis. */
        enterModel: (model: string, radius = 60) => driving.enterNearest(radius, model),
        exit: () => driving.exit(),
        hold: driving.hold,
        place: driving.place,
        setCamera: driving.setCamera,
        get state() {
          return driving.info;
        },
        driving,
      },
      state,
      set(next: Partial<typeof state>) {
        Object.assign(state, next);
        // Wer den Regen von Hand setzt, schaltet den Wetterplan ab.
        if (next.rain !== undefined) state.rainMode = next.rain ? '1' : '0';
        if (next.quality !== undefined) kiez.setQuality(state.quality);
        applyMood();
        if (next.view !== undefined) applyView();
        panel.refresh();
      },
    },
  });
}

start();
