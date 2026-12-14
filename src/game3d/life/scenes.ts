// Szenen und Grüppchen an festen Orten: Schlange am Büdchen, Raucher vor der Kneipe, Leute, die zusammenstehen und
// reden, ein Streit, ein Straßenmusiker mit Zuhörern, jemand, der telefonierend auf und ab geht, ein Pärchen vor dem
// Schaufenster, Jugendliche an der Ecke, Wartende an der Haltestelle. Jede Szene gilt nur zu bestimmten Tageszeiten.
// Die Figuren werden beim ersten Bedarf gebaut; wer redet, gestikuliert, die anderen sehen ihn an.

import { type Group, Mesh, MeshStandardMaterial, type Object3D, Vector3 } from 'three';
import { keyedRandom, type Look, lookFor } from '../../core';
import { createFigure, type FigureOptions } from '../people/figure';
import type { Figure } from '../people/types';
import type { MoodId } from '../world/atmosphere';
import { type FigureClock, LOD_FAR } from './cast';
import { figureYaw } from './geom';
import type { GlowPoints } from './glow';
import { guitarCaseModel, guitarModel } from './models';
import type { TramStopSpot } from './tramView';

type FaceMood = Parameters<Figure['setMood']>[0];

export const SCENE_KINDS = [
  'queue',
  'smokers',
  'chat',
  'argument',
  'musician',
  'phoner',
  'stop',
  'window',
  'youths',
] as const;
export type SceneKind = (typeof SCENE_KINDS)[number];

export interface ScenePlace {
  kind: SceneKind;
  /** Fester Schlüssel (Aussehen, Zufall). */
  key: string;
  /** Ort der Szene und Blickrichtung (zum Laden, zur Straße …), Daten-Koordinaten. */
  x: number;
  y: number;
  fx: number;
  fy: number;
  /** Zu welchen Tageszeiten sie stattfindet. */
  when: readonly MoodId[];
  /** Anzahl der Leute (wo sinnvoll). */
  size?: number;
  /** Haltestelle: die Warteplätze. */
  spots?: readonly TramStopSpot[];
}

interface Member {
  figure: Figure | null;
  look: Look;
  options: FigureOptions;
  mood: FaceMood;
  x: number;
  y: number;
  /** Blickrichtung (Daten). */
  dx: number;
  dy: number;
  smokes: boolean;
  /** Wann der nächste Zug an der Zigarette kommt (Sekunden) und wie hell die Glut gerade ist. */
  puff: number;
  ember: number;
  /** Ausgeblendet (z. B. in die Bahn gestiegen). */
  away: boolean;
  /** Für immer weg (zum Beispiel nach einem Kampf): kommt nicht wieder. */
  gone?: boolean;
}

interface LiveScene {
  place: ScenePlace;
  members: Member[];
  rng: () => number;
  timer: number;
  speaker: number;
  active: boolean;
  /** Requisiten (Gitarre, Koffer). */
  props: Object3D[];
  phase: number;
  /** Wie lange die Bahn schon hält (Haltestelle). */
  dwell: number;
}

export interface TramInfo {
  dwelling(line: number): boolean;
  sinceDeparture(line: number): number;
}

export interface Scenes {
  /** Baut höchstens count Figuren der aktiven Szenen; true, wenn alles gebaut ist. */
  build(count: number): boolean;
  update(dt: number, camera: Object3D, glows: GlowPoints, tram: TramInfo | null): void;
  setMood(mood: MoodId, night: number): void;
  /** Wo Leute stehen (für das Ausweichen der Passanten). */
  obstacles(): { x: number; y: number; r: number }[];
  /** Wie viele Leute gerade in Szenen stehen. */
  readonly people: number;
  /** Leute in aktiven Szenen mit Figur (zum Anfassen: Schlagen, Anrempeln). */
  members(): { key: string; group: string; x: number; y: number; figure: Figure }[];
  /** Nimmt einen Mitspieler für immer aus der Szene (Kennung wie bei `members`). */
  remove(key: string): void;
  dispose(): void;
}

const pick = <T>(rng: () => number, items: readonly T[]): T => items[Math.floor(rng() * items.length)];

/** Aussehen der Mitglieder je Szene. */
function memberLook(
  kind: SceneKind,
  key: string,
  index: number,
  rng: () => number,
): { look: Look; options: FigureOptions; smokes: boolean; mood: FaceMood } {
  const seed = `life:scene:${key}:${index}`;
  const feminine = rng() < 0.45;
  const base: Partial<Look> = { feminine, mask: 'none', mouthItem: 'none' };
  switch (kind) {
    case 'smokers': {
      const smokes = index !== 1 || rng() < 0.5;
      return {
        look: lookFor(seed, '', {
          ...base,
          age: 24 + Math.floor(rng() * 34),
          top: pick(rng, ['jacket', 'leather', 'hoodie', 'bomber', 'raincoat'] as const),
          mouthItem: smokes ? 'cigarette' : 'none',
        }),
        options: {},
        smokes,
        mood: pick(rng, ['neutral', 'happy', 'neutral'] as const),
      };
    }
    case 'youths': {
      const smokes = index === 2;
      return {
        look: lookFor(seed, '', {
          feminine: rng() < 0.3,
          age: 17 + Math.floor(rng() * 6),
          top: pick(rng, ['hoodie', 'puffer', 'tracksuit', 'bomber'] as const),
          hat: pick(rng, ['cap', 'backcap', 'hood', 'beanie', 'none'] as const),
          mask: 'none',
          mouthItem: smokes ? 'joint' : 'none',
        }),
        options: { accessory: rng() < 0.4 ? 'waistbag' : 'none' },
        smokes,
        mood: pick(rng, ['happy', 'neutral', 'happy'] as const),
      };
    }
    case 'argument':
      return {
        look: lookFor(seed, '', {
          ...base,
          feminine: index === 2 ? feminine : rng() < 0.25,
          age: 22 + Math.floor(rng() * 20),
          top: pick(rng, ['puffer', 'leather', 'tracksuit', 'jacket'] as const),
        }),
        options: {},
        smokes: false,
        mood: index < 2 ? 'angry' : 'scared',
      };
    case 'musician':
      return {
        look: lookFor(seed, '', {
          ...base,
          feminine: index === 0 ? rng() < 0.3 : feminine,
          age: index === 0 ? 30 + Math.floor(rng() * 25) : 20 + Math.floor(rng() * 50),
          hat: index === 0 ? pick(rng, ['beanie', 'bucket', 'none'] as const) : undefined,
          beard: index === 0 && !feminine ? pick(rng, ['full', 'stubble', 'goatee'] as const) : undefined,
        }),
        options: index === 0 ? { accessory: 'none' } : {},
        smokes: false,
        mood: index === 0 ? 'happy' : pick(rng, ['happy', 'neutral'] as const),
      };
    default:
      return {
        look: lookFor(seed, '', { ...base, age: 20 + Math.floor(rng() * 50) }),
        options: {},
        smokes: false,
        mood: pick(rng, ['neutral', 'happy', 'neutral', 'sad'] as const),
      };
  }
}

/** Stellt die Mitglieder einer Szene auf: Ort und Blickrichtung je Person. */
function layout(place: ScenePlace, rng: () => number): { x: number; y: number; dx: number; dy: number }[] {
  const { x, y, fx, fy } = place;
  // Quer zur Blickrichtung (rechts): (fy, −fx).
  const ux = fy;
  const uy = -fx;
  const at = (u: number, v: number) => ({ x: x + ux * u + fx * v, y: y + uy * u + fy * v });
  const facing = (px: number, py: number, tx: number, ty: number) => {
    const len = Math.hypot(tx - px, ty - py) || 1;
    return { dx: (tx - px) / len, dy: (ty - py) / len };
  };
  const ring = (count: number, radius: number) =>
    Array.from({ length: count }, (_, i) => {
      const a = (i / count) * Math.PI * 2 + rng() * 0.4;
      const p = { x: x + Math.cos(a) * radius, y: y + Math.sin(a) * radius };
      return { ...p, ...facing(p.x, p.y, x, y) };
    });
  switch (place.kind) {
    case 'queue': {
      const count = place.size ?? 3;
      return Array.from({ length: count }, (_, k) => {
        const p = at(k * 0.85, 0);
        // Der Erste sieht zum Laden, die anderen nach vorn in der Schlange und ein wenig zum Laden.
        const dir = k === 0 ? { dx: fx, dy: fy } : facing(0, 0, -ux * 0.8 + fx * 0.4, -uy * 0.8 + fy * 0.4);
        return { ...p, ...dir };
      });
    }
    case 'smokers':
      return ring(place.size ?? 3, 0.7);
    case 'chat':
      return ring(place.size ?? 3, 0.72);
    case 'youths': {
      // Halbkreis, offen zur Straße.
      const count = place.size ?? 4;
      return Array.from({ length: count }, (_, i) => {
        const a = Math.PI * (0.15 + (0.7 * i) / Math.max(1, count - 1));
        const p = at(Math.cos(a) * 1.0, -Math.sin(a) * 1.0 + 1.0);
        const center = at(0, 0.6);
        return { ...p, ...facing(p.x, p.y, center.x, center.y) };
      });
    }
    case 'argument': {
      const a = at(-0.5, 0);
      const b = at(0.5, 0);
      const c = at(2.0, 1.8);
      return [
        { ...a, dx: ux, dy: uy },
        { ...b, dx: -ux, dy: -uy },
        { ...c, ...facing(c.x, c.y, x, y) },
      ];
    }
    case 'musician': {
      const m = { x, y, dx: fx, dy: fy };
      const l1 = at(-0.9, 2.7);
      const l2 = at(0.8, 2.9);
      return [m, { ...l1, ...facing(l1.x, l1.y, x, y) }, { ...l2, ...facing(l2.x, l2.y, x, y) }];
    }
    case 'window': {
      return [
        { ...at(-0.33, 0), dx: fx, dy: fy },
        { ...at(0.33, 0), dx: fx, dy: fy },
      ];
    }
    case 'stop':
      return (place.spots ?? []).slice(0, place.size ?? 3).map((spot) => ({ ...spot }));
    default:
      return [{ x, y, dx: ux, dy: uy }];
  }
}

export function createScenes(
  group: Group,
  places: readonly ScenePlace[],
  clock: FigureClock,
  groundAt: (x: number, y: number) => number,
): Scenes {
  const scenes: LiveScene[] = places.map((place) => {
    const rng = keyedRandom(`life:scene:${place.key}`);
    const spots = layout(place, rng);
    const members: Member[] = spots.map((spot, i) => {
      const { look, options, smokes, mood } = memberLook(place.kind, place.key, i, rng);
      return {
        figure: null,
        look,
        options,
        mood,
        ...spot,
        smokes,
        puff: 2 + rng() * 6,
        ember: 0.3,
        away: false,
      };
    });
    return {
      place,
      members,
      rng,
      timer: 1 + rng() * 2,
      speaker: 0,
      active: false,
      props: [],
      phase: rng() * 10,
      dwell: 0,
    };
  });
  let mood: MoodId = 'night';
  let night = 1;
  const guitarMaterial = new MeshStandardMaterial({ vertexColors: true, roughness: 0.5 });
  const guitarGeometry = guitarModel();
  const caseGeometry = guitarCaseModel();
  const look = new Vector3();

  const isActive = (scene: LiveScene) => scene.place.when.includes(mood);

  const showMember = (member: Member, visible: boolean) => {
    if (member.figure) member.figure.object.visible = visible && !member.away;
  };

  let peopleCount = 0;
  return {
    get people() {
      return peopleCount;
    },
    build(count) {
      let left = count;
      for (const scene of scenes) {
        if (!isActive(scene)) continue;
        for (const member of scene.members) {
          if (member.figure) continue;
          if (left-- <= 0) return false;
          const figure = createFigure(
            member.look,
            `life:scene:${scene.place.key}:${scene.members.indexOf(member)}`,
            member.options,
          );
          figure.setMood(member.mood);
          figure.setNightLift(night);
          figure.object.position.set(member.x, groundAt(member.x, member.y), -member.y);
          figure.object.rotation.order = 'YXZ';
          figure.object.rotation.y = figureYaw(member.dx, member.dy);
          figure.object.visible = false;
          group.add(figure.object);
          member.figure = figure;
          if (scene.place.kind === 'musician' && member === scene.members[0]) {
            // Gitarre vor dem Bauch, Hals nach links oben; der Koffer liegt offen vor ihm.
            const guitar = new Mesh(guitarGeometry, guitarMaterial);
            guitar.position.set(0.05, figure.height * 0.56, 0.19);
            guitar.rotation.set(0, 0, 0.38);
            guitar.castShadow = true;
            figure.object.add(guitar);
            figure.gesture('talk', 60);
            const box = new Mesh(caseGeometry, guitarMaterial);
            const cx = member.x + member.dx * 1.0;
            const cy = member.y + member.dy * 1.0;
            box.position.set(cx, groundAt(cx, cy), -cy);
            box.rotation.y = figureYaw(member.dx, member.dy) + Math.PI / 2;
            box.receiveShadow = true;
            group.add(box);
            scene.props.push(box);
          }
        }
      }
      return true;
    },
    setMood(next, n) {
      mood = next;
      night = n;
      for (const scene of scenes) {
        for (const member of scene.members) member.figure?.setNightLift(n);
      }
    },
    remove(key) {
      for (const scene of scenes) {
        scene.members.forEach((member, i) => {
          if (`${scene.place.key}:${i}` !== key) return;
          member.away = true;
          member.gone = true;
        });
      }
    },
    members() {
      const out: { key: string; group: string; x: number; y: number; figure: Figure }[] = [];
      for (const scene of scenes) {
        if (!scene.active) continue;
        scene.members.forEach((member, i) => {
          if (member.away || !member.figure?.object.visible) return;
          out.push({
            key: `${scene.place.key}:${i}`,
            group: scene.place.key,
            x: member.x,
            y: member.y,
            figure: member.figure,
          });
        });
      }
      return out;
    },
    obstacles() {
      const out: { x: number; y: number; r: number }[] = [];
      for (const scene of scenes) {
        if (!scene.active) continue;
        for (const member of scene.members) if (!member.away) out.push({ x: member.x, y: member.y, r: 0.4 });
        if (scene.place.kind === 'musician')
          out.push({ x: scene.place.x + scene.place.fx, y: scene.place.y + scene.place.fy, r: 0.6 });
      }
      return out;
    },
    update(dt, camera, glows, tram) {
      peopleCount = 0;
      for (const scene of scenes) {
        const active = isActive(scene);
        scene.active = active;
        for (const prop of scene.props) prop.visible = active;
        if (!active) {
          for (const member of scene.members) showMember(member, false);
          continue;
        }
        scene.phase += dt;
        scene.timer -= dt;
        const { kind } = scene.place;
        const members = scene.members;
        // Wer redet als Nächstes?
        if (scene.timer <= 0) {
          const talky =
            kind === 'chat' || kind === 'smokers' || kind === 'youths' || kind === 'argument' || kind === 'window';
          scene.speaker = Math.floor(scene.rng() * (kind === 'argument' ? 2 : members.length));
          const speaker = members[scene.speaker]?.figure;
          if (talky && speaker)
            speaker.gesture('talk', kind === 'argument' ? 1.4 + scene.rng() : 2 + scene.rng() * 2.5);
          if (kind === 'queue') {
            members[0]?.figure?.gesture('give', 2.5);
            if (members.length > 2) members[members.length - 1].figure?.gesture('phone', 9);
          }
          if (kind === 'stop') members[Math.floor(scene.rng() * members.length)]?.figure?.gesture('phone', 8);
          scene.timer =
            kind === 'argument'
              ? 1.2 + scene.rng() * 1.2
              : kind === 'queue'
                ? 9 + scene.rng() * 5
                : 2.5 + scene.rng() * 3;
        }
        // Haltestelle: Wer wartet, steigt ein, wenn die Bahn hält; nach der Abfahrt kommen nach und nach Neue.
        if (kind === 'stop' && tram && scene.place.spots?.[0]) {
          const line = scene.place.spots[0].line;
          if (tram.dwelling(line)) {
            scene.dwell += dt;
            members.forEach((member, i) => {
              if (scene.dwell > 3 + i * 1.5 && !member.gone) member.away = true;
            });
          } else {
            scene.dwell = 0;
            const since = tram.sinceDeparture(line);
            members.forEach((member, i) => {
              if (member.away && !member.gone && since > 12 + i * 14) member.away = false;
            });
          }
        }
        const speakerFigure = members[scene.speaker]?.figure ?? null;
        members.forEach((member, i) => {
          const figure = member.figure;
          if (!figure) return;
          showMember(member, true);
          if (member.away) return;
          let x = member.x;
          let y = member.y;
          let speed = 0;
          // Auf und ab beim Telefonieren.
          if (kind === 'phoner') {
            const t = scene.phase * 0.32;
            const s = Math.sin(t);
            const ux = scene.place.fy;
            const uy = -scene.place.fx;
            x += ux * s * 1.8;
            y += uy * s * 1.8;
            const v = Math.cos(t);
            speed = Math.abs(v) > 0.25 ? 0.9 : 0;
            const dir = v >= 0 ? 1 : -1;
            figure.object.rotation.y = figureYaw(ux * dir, uy * dir);
            if (scene.timer > 0 && scene.rng() < dt * 0.2) figure.gesture('phone', 10);
          }
          // Beim Streit lehnt man sich vor und zurück.
          if (kind === 'argument' && i < 2) {
            const lean = Math.sin(scene.phase * 2.2 + i * 1.7) * 0.12;
            x += member.dx * lean;
            y += member.dy * lean;
          }
          figure.object.position.set(x, groundAt(x, y), -y);
          // Der Musiker wippt im Takt und spielt (Hände vor dem Bauch).
          if (kind === 'musician' && i === 0) {
            figure.object.rotation.x = Math.sin(scene.phase * Math.PI * 2 * 1.4) * 0.03;
            if (scene.timer <= 0.05) figure.gesture('talk', 60);
          }
          // Blicke: zum Redner, zum Musiker, im Streit zueinander; an der Haltestelle die Straße entlang.
          let target: Figure | null = null;
          if (kind === 'musician' && i > 0) target = members[0].figure;
          else if (kind === 'argument')
            target = i === 0 ? members[1].figure : i === 1 ? members[0].figure : members[0].figure;
          else if (kind === 'window' && i < 2) target = members[1 - i].figure;
          else if (speakerFigure && speakerFigure !== figure && kind !== 'queue' && kind !== 'stop')
            target = speakerFigure;
          if (target) {
            const p = target.object.position;
            look.set(p.x, p.y + target.height * 0.92, p.z);
            figure.lookAt(look);
          } else {
            figure.lookAt(null);
          }
          const distance = figure.object.position.distanceTo(camera.position);
          const shown = clock.tick(figure, dt, speed, distance);
          figure.object.visible = shown;
          if (shown) peopleCount++;
          // Glut der Zigarette: glimmt, beim Ziehen hell.
          if (member.smokes && shown) {
            member.puff -= dt;
            if (member.puff <= 0) {
              member.puff = 5 + scene.rng() * 7;
              member.ember = 1;
            }
            member.ember = Math.max(0.3, member.ember - dt * 0.6);
            const h = figure.height;
            const yaw = figure.object.rotation.y;
            const fwd = 0.16;
            glows.add(
              figure.object.position.x + Math.sin(yaw) * fwd + Math.cos(yaw) * 0.04,
              figure.object.position.y + h * 0.9,
              figure.object.position.z + Math.cos(yaw) * fwd - Math.sin(yaw) * 0.04,
              0xff6a2a,
              member.ember * (0.35 + night * 1.2),
            );
          }
        });
        if (scene.props.length > 0 && distanceToCamera(scene, camera) > LOD_FAR)
          for (const prop of scene.props) prop.visible = false;
      }
    },
    dispose() {
      for (const scene of scenes) {
        for (const member of scene.members) {
          if (!member.figure) continue;
          group.remove(member.figure.object);
          member.figure.dispose();
        }
        for (const prop of scene.props) group.remove(prop);
      }
      guitarGeometry.dispose();
      caseGeometry.dispose();
      guitarMaterial.dispose();
    },
  };
}

function distanceToCamera(scene: LiveScene, camera: Object3D): number {
  return Math.hypot(scene.place.x - camera.position.x, -scene.place.y - camera.position.z);
}
