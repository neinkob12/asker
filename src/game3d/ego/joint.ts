// Der Joint in Ego-Sicht: Ablauf als Daten (Schlüsselbilder über den Fortschritt 0 bis 1), dazu die Rechnung, die daraus
// Haltungen der beiden Hände und die Stärke von Flamme, Glut und Rauch macht. Reine Mathematik ohne three.js, damit der
// Ablauf sich testen lässt (ego/joint.test.ts). Die Hände (ego/hands.ts) lesen jedes Bild `jointFrame(progress)`.
//
// Ablauf: Die rechte Hand hebt den Joint, die linke zündet ihn mit dem Feuerzeug an, die Flamme geht aus, die Hand
// führt ihn zum Mund, ein Zug (die Glut leuchtet), die Hand sinkt, der Rauch kommt langsam heraus.
import { type HandPose, HIDDEN } from './poses';

type Vec = readonly [number, number, number];

export interface JointKey {
  /** Fortschritt 0 bis 1 des Rauchens. */
  t: number;
  /** Haltung der rechten und linken Hand; null = unter dem Bildrand. */
  right: HandPose | null;
  left: HandPose | null;
  /** Flamme des Feuerzeugs 0 bis 1, Glut des Joints 0 (kalt) bis 1 (Zug), Rauch 0 bis 1 (Menge pro Sekunde). */
  flame: number;
  ember: number;
  smoke: number;
}

const pose = (wrist: Vec, aim: Vec, palm: Vec, curl: number, thumb: number, pole: Vec): HandPose => ({
  wrist,
  aim,
  palm,
  curl,
  thumb,
  pole,
});

const RIGHT_POLE: Vec = [0.5, -1, 0.2];
const LEFT_POLE: Vec = [-0.5, -1, 0.2];

/** Rechte Hand mit dem Joint zwischen Daumen und Zeigefinger. */
const holdLow = pose([0.18, -0.32, -0.34], [-0.3, 0.85, -0.45], [-0.5, 0.1, 0.85], 0.5, 0.75, RIGHT_POLE);
const holdLit = pose([0.1, -0.13, -0.38], [-0.32, 0.85, -0.42], [-0.5, 0.1, 0.85], 0.5, 0.75, RIGHT_POLE);
const holdMouth = pose([0.06, -0.12, -0.31], [-0.2, 0.9, -0.38], [-0.4, 0.05, 0.9], 0.5, 0.75, RIGHT_POLE);
const holdAway = pose([0.14, -0.2, -0.36], [-0.3, 0.85, -0.42], [-0.5, 0.1, 0.85], 0.5, 0.75, RIGHT_POLE);
/** Linke Hand mit dem Feuerzeug unter der Spitze. */
const lighterLow = pose([-0.14, -0.34, -0.34], [0.45, 0.7, -0.55], [0.7, 0.3, 0.6], 0.8, 0.8, LEFT_POLE);
const lighterAt = pose([-0.07, -0.12, -0.38], [0.5, 0.65, -0.55], [0.7, 0.3, 0.6], 0.8, 0.8, LEFT_POLE);

/**
 * Schlüsselbilder, nach `t` geordnet. Dazwischen wird weich übergeblendet (Hermite). Rauch kommt nach dem Zug heraus.
 */
export const JOINT_KEYS: readonly JointKey[] = [
  { t: 0, right: null, left: null, flame: 0, ember: 0, smoke: 0 },
  { t: 0.16, right: holdLow, left: lighterLow, flame: 0, ember: 0, smoke: 0 },
  { t: 0.26, right: holdLit, left: lighterAt, flame: 1, ember: 0.25, smoke: 0 },
  { t: 0.4, right: holdLit, left: lighterAt, flame: 1, ember: 0.55, smoke: 0 },
  { t: 0.46, right: holdLit, left: lighterLow, flame: 0, ember: 0.5, smoke: 0.12 },
  { t: 0.58, right: holdMouth, left: null, flame: 0, ember: 1, smoke: 0 },
  { t: 0.72, right: holdMouth, left: null, flame: 0, ember: 1, smoke: 0 },
  { t: 0.82, right: holdAway, left: null, flame: 0, ember: 0.6, smoke: 1 },
  { t: 0.92, right: holdAway, left: null, flame: 0, ember: 0.35, smoke: 0.7 },
  { t: 1, right: null, left: null, flame: 0, ember: 0.3, smoke: 0.2 },
];

export interface JointFrame {
  right: HandPose;
  left: HandPose;
  flame: number;
  ember: number;
  smoke: number;
}

const ease = (x: number): number => x * x * (3 - 2 * x);
const lerpVec = (a: Vec, b: Vec, t: number): [number, number, number] => [
  a[0] + (b[0] - a[0]) * t,
  a[1] + (b[1] - a[1]) * t,
  a[2] + (b[2] - a[2]) * t,
];
const lerpPose = (a: HandPose, b: HandPose, t: number): HandPose => ({
  wrist: lerpVec(a.wrist, b.wrist, t),
  aim: lerpVec(a.aim, b.aim, t),
  palm: lerpVec(a.palm, b.palm, t),
  curl: a.curl + (b.curl - a.curl) * t,
  thumb: a.thumb + (b.thumb - a.thumb) * t,
  pole: lerpVec(a.pole, b.pole, t),
});

/** Haltung zu einem Schlüsselbild; null = versteckt (die Hand wartet unter dem Bildrand mit dem Joint-Griff). */
const resolve = (side: 'left' | 'right', pose: HandPose | null): HandPose =>
  pose ?? { ...HIDDEN[side], curl: 0.55, thumb: 0.75 };

/** Alles zu einem Fortschritt (0 bis 1, wird begrenzt). */
export function jointFrame(progress: number): JointFrame {
  const p = Math.min(1, Math.max(0, Number.isFinite(progress) ? progress : 0));
  let index = JOINT_KEYS.findIndex((key) => key.t > p) - 1;
  if (index < 0) index = p >= 1 ? JOINT_KEYS.length - 2 : 0;
  const a = JOINT_KEYS[index];
  const b = JOINT_KEYS[index + 1];
  const t = ease(Math.min(1, Math.max(0, (p - a.t) / (b.t - a.t))));
  return {
    right: lerpPose(resolve('right', a.right), resolve('right', b.right), t),
    left: lerpPose(resolve('left', a.left), resolve('left', b.left), t),
    flame: a.flame + (b.flame - a.flame) * t,
    ember: a.ember + (b.ember - a.ember) * t,
    smoke: a.smoke + (b.smoke - a.smoke) * t,
  };
}

/** Fortschritt, an dem der Zug am Mund liegt (für die Vorschau im Labor: Haltung „Joint“). */
export const JOINT_DRAG = 0.65;
