// Fallen wie ein Mensch: Ragdoll light, reine Rechnung ohne three.js (getestet in ragdoll.test.ts).
// Der Körper ist ein Gerüst aus 16 Massepunkten (Kopf, Schultern, Hüften, Bauch, Ellbogen, Hände, Knie, Knöchel, Zehen)
// mit festen Abständen (Verlet-Integration, feste Schritte von 1/120 s). Dazu kommen
// - Schwerkraft und Bodenkontakt je Punkt (Radius, Reibung, kleiner Rückprall; der Boden darf eine Höhenfunktion sein,
//   etwa mit Bordstein): Kein Punkt liegt je unter dem Boden, nichts schwebt;
// - Gelenkgrenzen: Knie und Ellbogen knicken nur in ihre Richtung, der Kopf nickt nur in Grenzen, der Fuß knickt nicht durch;
// - „Muskelspannung“ (`tone`): Solange sie da ist, hält sie die Hüfte auf Höhe und den Rumpf aufrecht; ein Fall besteht
//   aus Stoß (Anfangsgeschwindigkeiten), Einknicken (die Spannung klingt ab) und, bei Bewusstsein, Armen, die rudern
//   und abfangen.
// Aus den Punkten rechnet `poseOf` die Drehung jedes Knochens (Rumpf als starre Pyramide, Glieder aus ihrer Richtung);
// das Anlegen an die Knochen steht in bodyPose.ts. Koordinaten wie die Figur: x links, y oben, z nach vorn, Meter.

import type { BoneId } from './parts';

export type V3 = [number, number, number];
export type Quat = [number, number, number, number];

export const PARTS = [
  'head',
  'shL',
  'shR',
  'hipL',
  'hipR',
  'belly',
  'elL',
  'elR',
  'haL',
  'haR',
  'knL',
  'knR',
  'anL',
  'anR',
  'toeL',
  'toeR',
] as const;
export type Part = (typeof PARTS)[number];
export type Points = Record<Part, V3>;
const N = PARTS.length;
const I = Object.fromEntries(PARTS.map((p, i) => [p, i])) as Record<Part, number>;

/** Kugelradius je Punkt gegenüber dem Boden (Meter): Dicke des Körperteils. */
export const RADIUS: Record<Part, number> = {
  head: 0.105,
  shL: 0.085,
  shR: 0.085,
  hipL: 0.09,
  hipR: 0.09,
  belly: 0.045,
  elL: 0.05,
  elR: 0.05,
  haL: 0.04,
  haR: 0.04,
  knL: 0.07,
  knR: 0.07,
  anL: 0.075,
  anR: 0.075,
  toeL: 0.035,
  toeR: 0.035,
};

/** Schwere je Punkt (relativ): Rumpf und Kopf schwer, Hände und Zehen leicht. */
const MASS: Record<Part, number> = {
  head: 1.6,
  shL: 2,
  shR: 2,
  hipL: 2.6,
  hipR: 2.6,
  belly: 1,
  elL: 0.8,
  elR: 0.8,
  haL: 0.5,
  haR: 0.5,
  knL: 1.2,
  knR: 1.2,
  anL: 0.8,
  anR: 0.8,
  toeL: 0.4,
  toeR: 0.4,
};

export const STEP = 1 / 120;
const GRAVITY = 9.81;

// -------------------------------------------------------------------------------------------------------- Vektoren

const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const add = (a: V3, b: V3): V3 => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const mul = (a: V3, s: number): V3 => [a[0] * s, a[1] * s, a[2] * s];
const dot = (a: V3, b: V3): number => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a: V3, b: V3): V3 => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = (a: V3): number => Math.hypot(a[0], a[1], a[2]);
const norm = (a: V3, fallback: V3 = [0, 1, 0]): V3 => {
  const l = len(a);
  return l < 1e-9 ? fallback : [a[0] / l, a[1] / l, a[2] / l];
};
const mid = (a: V3, b: V3): V3 => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2];
const clamp = (v: number, lo: number, hi: number): number => Math.min(hi, Math.max(lo, v));
const smooth = (x: number): number => {
  const t = clamp(x, 0, 1);
  return t * t * (3 - 2 * t);
};

// ----------------------------------------------------------------------------------------------------- Quaternionen

export const qMul = (a: Quat, b: Quat): Quat => [
  a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
  a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
  a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
  a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
];
export const qInv = (a: Quat): Quat => [-a[0], -a[1], -a[2], a[3]];
export const Q_ID: Quat = [0, 0, 0, 1];

/** Drehung, deren Spalten die Achsen x, y, z sind (rechtshändig: x × y = z). */
export function qFromBasis(x: V3, y: V3, z: V3): Quat {
  const m00 = x[0];
  const m10 = x[1];
  const m20 = x[2];
  const m01 = y[0];
  const m11 = y[1];
  const m21 = y[2];
  const m02 = z[0];
  const m12 = z[1];
  const m22 = z[2];
  const trace = m00 + m11 + m22;
  let q: Quat;
  if (trace > 0) {
    const s = 0.5 / Math.sqrt(trace + 1);
    q = [(m21 - m12) * s, (m02 - m20) * s, (m10 - m01) * s, 0.25 / s];
  } else if (m00 > m11 && m00 > m22) {
    const s = 2 * Math.sqrt(1 + m00 - m11 - m22);
    q = [0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s];
  } else if (m11 > m22) {
    const s = 2 * Math.sqrt(1 + m11 - m00 - m22);
    q = [(m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s];
  } else {
    const s = 2 * Math.sqrt(1 + m22 - m00 - m11);
    q = [(m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s];
  }
  const l = Math.hypot(q[0], q[1], q[2], q[3]) || 1;
  return [q[0] / l, q[1] / l, q[2] / l, q[3] / l];
}

export function qSlerp(a: Quat, b: Quat, t: number): Quat {
  let cos = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3];
  let bb = b;
  if (cos < 0) {
    cos = -cos;
    bb = [-b[0], -b[1], -b[2], -b[3]];
  }
  let ka: number;
  let kb: number;
  if (cos > 0.9995) {
    ka = 1 - t;
    kb = t;
  } else {
    const angle = Math.acos(cos);
    const s = Math.sin(angle);
    ka = Math.sin((1 - t) * angle) / s;
    kb = Math.sin(t * angle) / s;
  }
  const q: Quat = [a[0] * ka + bb[0] * kb, a[1] * ka + bb[1] * kb, a[2] * ka + bb[2] * kb, a[3] * ka + bb[3] * kb];
  const l = Math.hypot(q[0], q[1], q[2], q[3]) || 1;
  return [q[0] / l, q[1] / l, q[2] / l, q[3] / l];
}

/** Dreht den Vektor v mit q. */
export function qRotate(q: Quat, v: V3): V3 {
  const [x, y, z, w] = q;
  const tx = 2 * (y * v[2] - z * v[1]);
  const ty = 2 * (z * v[0] - x * v[2]);
  const tz = 2 * (x * v[1] - y * v[0]);
  return [v[0] + w * tx + (y * tz - z * ty), v[1] + w * ty + (z * tx - x * tz), v[2] + w * tz + (x * ty - y * tx)];
}

// ------------------------------------------------------------------------------------------------------------ Pose

export interface BodyPose {
  /** Ort der Hüfte (Raum der Figur, Meter). */
  hips: V3;
  /** Drehung je Knochen (lokal zum Elternknochen); die Hüfte relativ zur Figur. */
  q: Record<BoneId, Quat>;
}

/** Die Koordinatenachsen des Rumpfes (x links, y oben, z vorn) aus den fünf Punkten. */
export function torsoFrame(p: Points): { x: V3; y: V3; z: V3; hips: V3 } {
  const hips = mid(p.hipL, p.hipR);
  const shoulders = mid(p.shL, p.shR);
  const y = norm(sub(shoulders, hips));
  const lateral = add(sub(p.shL, p.shR), sub(p.hipL, p.hipR));
  // Links, rechtwinklig zur Längsachse.
  let x = sub(lateral, mul(y, dot(lateral, y)));
  x = norm(x, [1, 0, 0]);
  let z = cross(x, y);
  // Der Bauch zeigt nach vorn: Spiegelt die Rechnung, kehrt sie um (entartete Lagen).
  const center = mid(hips, shoulders);
  if (dot(z, sub(p.belly, center)) < 0) {
    z = mul(z, -1);
    x = mul(x, -1);
  }
  return { x, y, z, hips };
}

/** Basis eines Gliedes, das mit seiner Unterseite (−y) zum Kind zeigt; `ref` ist die Seitenachse (x) des Elternteils. */
function limbBasis(from: V3, to: V3, ref: V3, alt: V3): { x: V3; y: V3; z: V3 } {
  const y = mul(norm(sub(to, from), [0, -1, 0]), -1);
  let x = sub(ref, mul(y, dot(ref, y)));
  // Zeigt das Glied fast entlang der Seitenachse, nimmt die Rechnung eine andere Bezugsachse.
  if (len(x) < 0.25) x = sub(alt, mul(y, dot(alt, y)));
  x = norm(x, [1, 0, 0]);
  return { x, y, z: cross(x, y) };
}

const basisQ = (b: { x: V3; y: V3; z: V3 }): Quat => qFromBasis(b.x, b.y, b.z);

/** Drehung aller Knochen aus den Punkten. */
export function poseOf(p: Points): BodyPose {
  const t = torsoFrame(p);
  const qHips = qFromBasis(t.x, t.y, t.z);
  const qHipsInv = qInv(qHips);
  // Kopf: Längsachse vom Nacken zum Kopf, Blick wie der Rumpf (soweit es geht).
  const neck = mid(p.shL, p.shR);
  const up = norm(sub(p.head, neck));
  let hz = sub(t.z, mul(up, dot(t.z, up)));
  hz = norm(hz, t.z);
  const hx = norm(cross(up, hz), t.x);
  const qHead = qFromBasis(hx, up, cross(hx, up));
  const q = {} as Record<BoneId, Quat>;
  q.hips = qHips;
  q.spine = Q_ID;
  q.head = qMul(qHipsInv, qHead);
  const arm = (side: 'L' | 'R') => {
    const a = limbBasis(p[`sh${side}`], p[`el${side}`], t.x, t.z);
    const e = limbBasis(p[`el${side}`], p[`ha${side}`], a.x, a.z);
    q[`arm${side}`] = qMul(qHipsInv, basisQ(a));
    q[`elbow${side}`] = qMul(qInv(basisQ(a)), basisQ(e));
  };
  const leg = (side: 'L' | 'R') => {
    const l = limbBasis(p[`hip${side}`], p[`kn${side}`], t.x, t.z);
    const k = limbBasis(p[`kn${side}`], p[`an${side}`], l.x, l.z);
    // Fuß: Vorwärtsachse vom Knöchel zur Zehe, Seitenachse vom Schienbein.
    const fz = norm(sub(p[`toe${side}`], p[`an${side}`]), t.z);
    let fx = sub(k.x, mul(fz, dot(k.x, fz)));
    fx = norm(fx, t.x);
    const f = { x: fx, y: cross(fz, fx), z: fz };
    q[`leg${side}`] = qMul(qHipsInv, basisQ(l));
    q[`knee${side}`] = qMul(qInv(basisQ(l)), basisQ(k));
    q[`foot${side}`] = qMul(qInv(basisQ(k)), basisQ(f));
  };
  arm('L');
  arm('R');
  leg('L');
  leg('R');
  return { hips: t.hips, q };
}

/** Eine stehende Figur in Normalgröße (Maße des Gerüsts bei Standardbau), für Proben und Tests. */
export function standingPoints(): Points {
  const legX = 0.0875;
  const armX = 0.197;
  return {
    head: [0, 1.65, 0.01],
    shL: [armX, 1.461, 0],
    shR: [-armX, 1.461, 0],
    hipL: [legX, 0.844, 0],
    hipR: [-legX, 0.844, 0],
    belly: [0, 1.152, 0.09],
    elL: [armX, 1.1875, 0],
    elR: [-armX, 1.1875, 0],
    haL: [armX, 0.9075, 0],
    haR: [-armX, 0.9075, 0],
    knL: [legX, 0.4375, 0],
    knR: [-legX, 0.4375, 0],
    anL: [legX, 0.078, 0],
    anR: [-legX, 0.078, 0],
    toeL: [legX, 0.033, 0.17],
    toeR: [-legX, 0.033, 0.17],
  };
}

// ------------------------------------------------------------------------------------------------ Vorwärtskinematik

/** Maße des Gerüsts einer Figur: Abstand jedes Knochens zu seinem Elternknochen und die Punkte, die nur ausgedacht sind. */
export interface BodyDims {
  offset: Record<BoneId, V3>;
  /** Mitte des Kopfes im Raum des Kopfknochens. */
  head: V3;
  /** Hand im Raum des Ellbogenknochens, Zehe im Raum des Fußknochens, Bauch im Raum der Hüfte. */
  hand: V3;
  toe: V3;
  belly: V3;
}

/** Standardmaße der Figur (Meter), wie sie rig.ts und die weiche Figur bauen. */
export function standardDims(): BodyDims {
  const legX = 0.0875;
  const armX = 0.197;
  return {
    offset: {
      hips: [0, 0.844, 0],
      spine: [0, 0.188, 0],
      head: [0, 0.5, 0],
      armL: [armX, 0.43, 0],
      elbowL: [0, -0.273, 0],
      armR: [-armX, 0.43, 0],
      elbowR: [0, -0.273, 0],
      legL: [legX, 0, 0],
      kneeL: [0, -0.406, 0],
      footL: [0, -0.359, 0],
      legR: [-legX, 0, 0],
      kneeR: [0, -0.406, 0],
      footR: [0, -0.359, 0],
    },
    head: [0, 0.12, 0.01],
    hand: [0, -0.28, 0],
    toe: [0, -0.045, 0.17],
    belly: [0, 0.31, 0.09],
  };
}

/** Wo alle Punkte stehen, wenn die Knochen so gedreht sind (und die Hüfte dort sitzt). */
export function fk(pose: BodyPose, dims: BodyDims): Points {
  const o = dims.offset;
  const world = (q: Quat, v: V3, at: V3): V3 => add(at, qRotate(q, v));
  const q0 = pose.q.hips;
  const spineAt = world(q0, o.spine, pose.hips);
  const qs = qMul(q0, pose.q.spine);
  const headAt = world(qs, o.head, spineAt);
  const qh = qMul(qs, pose.q.head);
  const out = {} as Points;
  out.head = world(qh, dims.head, headAt);
  for (const s of ['L', 'R'] as const) {
    const shoulder = world(qs, o[`arm${s}`], spineAt);
    const qa = qMul(qs, pose.q[`arm${s}`]);
    const elbow = world(qa, o[`elbow${s}`], shoulder);
    const qe = qMul(qa, pose.q[`elbow${s}`]);
    out[`sh${s}`] = shoulder;
    out[`el${s}`] = elbow;
    out[`ha${s}`] = world(qe, dims.hand, elbow);
    const hip = world(q0, o[`leg${s}`], pose.hips);
    const ql = qMul(q0, pose.q[`leg${s}`]);
    const knee = world(ql, o[`knee${s}`], hip);
    const qk = qMul(ql, pose.q[`knee${s}`]);
    const ankle = world(qk, o[`foot${s}`], knee);
    const qf = qMul(qk, pose.q[`foot${s}`]);
    out[`hip${s}`] = hip;
    out[`kn${s}`] = knee;
    out[`an${s}`] = ankle;
    out[`toe${s}`] = world(qf, dims.toe, ankle);
  }
  out.belly = world(q0, dims.belly, pose.hips);
  return out;
}

/** Kleinster Abstand (Meter) zwischen irgendeinem Punkt samt Radius und dem Boden; negativ = steckt im Boden. */
export function groundGap(p: Points, ground: GroundFn): number {
  let gap = Number.POSITIVE_INFINITY;
  for (const part of PARTS) gap = Math.min(gap, p[part][1] - RADIUS[part] - ground(p[part][0], p[part][2]));
  return gap;
}

/** Drehung aus Eulerwinkeln (Reihenfolge XYZ wie bei three.js: R = Rx · Ry · Rz). */
export function qEuler(x: number, y: number, z: number): Quat {
  const ax: Quat = [Math.sin(x / 2), 0, 0, Math.cos(x / 2)];
  const ay: Quat = [0, Math.sin(y / 2), 0, Math.cos(y / 2)];
  const az: Quat = [0, 0, Math.sin(z / 2), Math.cos(z / 2)];
  return qMul(qMul(ax, ay), az);
}

// ---------------------------------------------------------------------------------------------------- Fallplan

export type FallKind = 'back' | 'side' | 'knees' | 'forward' | 'limp';
export const FALL_KINDS: readonly FallKind[] = ['back', 'side', 'knees', 'forward', 'limp'];

export interface FallPlan {
  kind: FallKind;
  /** Richtung, in die der Körper zu Boden geht (waagerecht, Raum der Figur, Einheit). */
  dir: [number, number];
  /** Wucht 0 bis 1,5 (Schlag ≈ 0,3 bis 0,6, Auto: bis 1,5). */
  force: number;
  /** Bewusstlos: Arme hängen schlaff, nichts fängt ab. */
  ko: boolean;
  /** Schwung des Körpers beim Beginn (m/s, Raum der Figur): aus dem Taumeln. */
  velocity: [number, number];
  /** Fest aus dem Schlüssel: +1 oder −1 (welche Seite, welcher Arm zuerst). */
  mirror: 1 | -1;
  /** Schlüssel der Person: kleine Unterschiede im Sturz (Armhaltung, Beine, Kopfseite) würfeln fest daraus. */
  seed?: string;
}

/** Bodenhöhe an (x, z) im Raum der Figur. */
export type GroundFn = (x: number, z: number) => number;

export interface Ragdoll {
  /** Rechnet `dt` Sekunden (in festen Schritten). */
  step(dt: number): void;
  readonly points: Readonly<Points>;
  readonly time: number;
  /** Ruht der Körper (kaum Bewegung seit einer halben Sekunde)? */
  readonly settled: boolean;
  /** Bewegungsenergie (m²/s², Summe der Quadrate der Geschwindigkeiten). */
  readonly energy: number;
  /** Lage der Hüfte. */
  hips(): V3;
  pose(): BodyPose;
  /** Hat der Körper den Boden erreicht (Rumpf unter 0,45 m)? */
  readonly onGround: boolean;
  /** Ein Stoß auf einen am Boden liegenden Körper (zuckt kurz, rollt etwas). */
  nudge(dirX: number, dirZ: number, force: number): void;
}

interface Link {
  a: number;
  b: number;
  rest: number;
  /** 0 = fest; sonst Spielraum (Anteil) für Mindest- und Höchstabstand. */
  min?: number;
  max?: number;
  stiff: number;
}

const linkOf = (p: Points, a: Part, b: Part, stiff = 1): Link => ({
  a: I[a],
  b: I[b],
  rest: len(sub(p[a], p[b])),
  stiff,
});

/** Alle Abstände des Gerüsts, gemessen an der Ausgangshaltung. */
function buildLinks(p: Points): Link[] {
  const links: Link[] = [];
  const torso: Part[] = ['shL', 'shR', 'hipL', 'hipR', 'belly'];
  for (let i = 0; i < torso.length; i++)
    for (let j = i + 1; j < torso.length; j++) links.push(linkOf(p, torso[i], torso[j]));
  links.push(linkOf(p, 'head', 'shL'), linkOf(p, 'head', 'shR'));
  const headBelly = linkOf(p, 'head', 'belly', 0.6);
  headBelly.min = 0.55;
  headBelly.max = 1.25;
  links.push(headBelly);
  for (const s of ['L', 'R'] as const) {
    links.push(linkOf(p, `sh${s}`, `el${s}`), linkOf(p, `el${s}`, `ha${s}`));
    links.push(linkOf(p, `hip${s}`, `kn${s}`), linkOf(p, `kn${s}`, `an${s}`), linkOf(p, `an${s}`, `toe${s}`));
    // Der Fuß knickt nicht durch: Knie bis Zehe bleibt in Grenzen.
    const foot = linkOf(p, `kn${s}`, `toe${s}`, 0.8);
    foot.min = 0.85;
    foot.max = 1.12;
    links.push(foot);
    // Hüfte bis Knöchel: ein Bein streckt sich nicht über seine Länge.
    const reach = linkOf(p, `hip${s}`, `an${s}`, 0.9);
    reach.min = 0.18;
    reach.max = 1;
    links.push(reach);
    // Schulter bis Hand: dito.
    const arm = linkOf(p, `sh${s}`, `ha${s}`, 0.9);
    arm.min = 0.12;
    arm.max = 1;
    links.push(arm);
  }
  return links;
}

/** Zeitplan der Spannung eines Sturzes. */
interface Tone {
  /** Hüfte hochhalten (0 bis 1) und auf welche Höhe (Anteil der Ausgangshöhe). */
  hip: number;
  hipLevel: number;
  /** Rumpf aufrecht halten und wie weit nach vorn (Meter, Richtung `dir`) die Schultern über der Hüfte stehen. */
  trunk: number;
  lean: number;
  /** Kopf halten. */
  neck: number;
  /** Arme: 0 = schlaff, sonst Spannung; `catch` zieht die Hände vor den Körper zum Boden. */
  arms: number;
  catching: boolean;
  /** Arme werfen (nur am Anfang). */
  flail: number;
}

function toneOf(plan: FallPlan, t: number): Tone {
  const f = clamp(plan.force, 0, 1.5);
  const k = plan.kind;
  if (k === 'limp') {
    return {
      hip: 0.9 * (1 - smooth(t / 0.28)),
      hipLevel: 0.7,
      trunk: 0.6 * (1 - smooth(t / 0.2)),
      lean: 0,
      neck: 0,
      arms: 0,
      catching: false,
      flail: 0,
    };
  }
  const flail = plan.ko ? 0 : smooth(t / 0.05) * (1 - smooth((t - 0.2) / 0.25));
  if (k === 'knees') {
    return {
      hip: 1 - smooth((t - 0.5) / 0.35),
      hipLevel: 1 - 0.5 * smooth((t - 0.04) / 0.38),
      trunk: 1 - smooth((t - 0.55) / 0.3),
      lean: 0.06 + 0.3 * smooth((t - 0.2) / 0.5),
      neck: 0.6,
      arms: plan.ko ? 0 : 1,
      catching: !plan.ko && t > 0.32,
      flail: 0,
    };
  }
  if (k === 'forward') {
    return {
      hip: 0.85 * (1 - smooth((t - 0.1) / 0.3)),
      hipLevel: 0.9 - 0.3 * smooth(t / 0.4),
      trunk: 0.9 * (1 - smooth((t - 0.12) / 0.2)),
      lean: 0.12 + 0.3 * smooth(t / 0.2),
      neck: 0.4,
      arms: plan.ko ? 0 : 1,
      catching: !plan.ko && t > 0.18,
      flail: 0,
    };
  }
  // back, side: Hüfte sackt ab, der Rumpf kippt, die Arme rudern.
  const sit = k === 'side' ? 0.62 : 0.55;
  return {
    hip: 1 - smooth((t - 0.1) / 0.4),
    hipLevel: 1 - (1 - sit) * smooth((t - 0.06) / 0.36),
    trunk: 0.9 * (1 - smooth((t - 0.1) / 0.25)),
    lean: 0.3 + 0.25 * f,
    neck: 0.2 * (1 - smooth((t - 0.1) / 0.2)),
    arms: plan.ko ? 0 : 0.5,
    catching: false,
    flail,
  };
}

/**
 * Ein Fall: `start` sind die Punkte der stehenden (oder taumelnden) Figur, `ground` der Boden.
 * Die Ausgangsgeschwindigkeit steckt im Plan; Wucht und Art bestimmen Stoß und Einknicken.
 */
export function createRagdoll(start: Points, plan: FallPlan, ground: GroundFn): Ragdoll {
  const links = buildLinks(start);
  const pos = new Float64Array(N * 3);
  const prev = new Float64Array(N * 3);
  const inv = new Float64Array(N);
  const radius = new Float64Array(N);
  PARTS.forEach((part, i) => {
    pos.set(start[part], i * 3);
    prev.set(start[part], i * 3);
    inv[i] = 1 / MASS[part];
    radius[i] = RADIUS[part];
  });
  const at = (i: number): V3 => [pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]];
  const velocity = (i: number): V3 => [
    pos[i * 3] - prev[i * 3],
    pos[i * 3 + 1] - prev[i * 3 + 1],
    pos[i * 3 + 2] - prev[i * 3 + 2],
  ];
  /** Geschwindigkeit setzen (m/s): Verlet merkt sich den Schritt davor. */
  const setVelocity = (i: number, v: V3, add = false): void => {
    for (let c = 0; c < 3; c++) {
      const cur = add ? pos[i * 3 + c] - prev[i * 3 + c] : 0;
      prev[i * 3 + c] = pos[i * 3 + c] - cur - v[c] * STEP;
    }
  };

  const [dx, dz] = plan.dir;
  const dir: V3 = [dx, 0, dz];
  const side: V3 = [-dz, 0, dx];
  const f = clamp(plan.force, 0, 1.5);
  const startHips = mid(start.hipL, start.hipR);
  const standHeight = startHips[1] - ground(startHips[0], startHips[2]);
  const torsoLength = len(sub(mid(start.shL, start.shR), mid(start.hipL, start.hipR)));

  // Anfangsgeschwindigkeit: der Schwung des Taumelns für alle, dazu der Stoß (oben mehr als unten: der Körper dreht).
  const [vx, vz] = plan.velocity;
  for (let i = 0; i < N; i++) setVelocity(i, [vx, 0, vz]);
  const kick = (parts: readonly Part[], v: V3): void => {
    for (const part of parts) setVelocity(I[part], v, true);
  };
  const upper: Part[] = ['head', 'shL', 'shR', 'belly'];
  const along = (s: number, up = 0): V3 => [dir[0] * s, up, dir[2] * s];
  switch (plan.kind) {
    case 'back':
    case 'side':
      kick(upper, along(1.1 + 1.6 * f, 0.1));
      kick(['hipL', 'hipR'], along(0.4 + 0.8 * f, 0.2));
      if (f > 0.9) kick(Object.keys(I) as Part[], along(0.4 * f, 1.1 * (f - 0.8)));
      if (plan.kind === 'side') {
        // Der Rumpf dreht beim Fallen: Schultern und Hüfte bekommen gegenläufigen Schwung.
        kick(['shL', 'shR', 'head'], mul(side, 0.5 * plan.mirror));
        kick(['hipL', 'hipR'], mul(side, -0.3 * plan.mirror));
      }
      break;
    case 'knees':
      kick(upper, along(0.35 + 0.4 * f, -0.2));
      kick(['hipL', 'hipR'], along(0.05, -0.6 - 0.3 * f));
      break;
    case 'forward':
      kick(upper, along(1.0 + 1.2 * f, -0.1));
      kick(['hipL', 'hipR'], along(0.5 + 0.5 * f, 0));
      break;
    case 'limp':
      kick(upper, along(0.4 + 0.6 * f, -0.1));
      kick(['hipL', 'hipR'], along(0.1, -0.3));
      break;
  }
  // Arme: Wer bei Bewusstsein ist, wirft sie hoch und nach außen.
  if (!plan.ko && (plan.kind === 'back' || plan.kind === 'side')) {
    const out = (s: number): V3 => [side[0] * s, 1.6 + 0.6 * f, side[2] * s];
    kick(['elL', 'haL'], add(out(1.6 * plan.mirror), along(0.4 * f)));
    kick(['elR', 'haR'], add(out(-1.6 * plan.mirror), along(0.4 * f)));
  }

  let time = 0;
  let calm = 0;
  let settled = false;
  let energy = 0;
  let acc = 0;
  const fresh: Points = Object.fromEntries(PARTS.map((p) => [p, [0, 0, 0] as V3])) as Points;

  const refresh = (): void => {
    for (const part of PARTS) {
      const i = I[part];
      fresh[part][0] = pos[i * 3];
      fresh[part][1] = pos[i * 3 + 1];
      fresh[part][2] = pos[i * 3 + 2];
    }
  };
  refresh();

  const accel = new Float64Array(N * 3);
  const push = (i: number, a: V3, s = 1): void => {
    accel[i * 3] += a[0] * s;
    accel[i * 3 + 1] += a[1] * s;
    accel[i * 3 + 2] += a[2] * s;
  };

  /** Beschleunigungen aus der Spannung und den Armen. */
  const forces = (): void => {
    accel.fill(0);
    const tone = toneOf(plan, time);
    const hl = at(I.hipL);
    const hr = at(I.hipR);
    const hipsMid = mid(hl, hr);
    const sMid = mid(at(I.shL), at(I.shR));
    const groundY = ground(hipsMid[0], hipsMid[2]);
    if (tone.hip > 0) {
      // Die Beine halten die Hüfte: Feder nach oben, nie stärker als Schwerkraft mal 1,6.
      const want = groundY + standHeight * tone.hipLevel;
      const gap = want - hipsMid[1];
      const vy = (velocity(I.hipL)[1] + velocity(I.hipR)[1]) / 2 / STEP;
      const a = clamp(tone.hip * (90 * gap - 14 * vy), -GRAVITY * 2, GRAVITY * 1.6);
      if (gap > 0 || vy < 0) {
        push(I.hipL, [0, a, 0]);
        push(I.hipR, [0, a, 0]);
      }
    }
    if (tone.trunk > 0) {
      // Der Rumpf will aufrecht über der Hüfte stehen (bei Spannung ein Stück zur Fallrichtung geneigt).
      const lean = tone.lean;
      const goal: V3 = [
        hipsMid[0] + dir[0] * lean,
        hipsMid[1] + torsoLength * Math.cos(lean * 1.2),
        hipsMid[2] + dir[2] * lean,
      ];
      for (const part of ['shL', 'shR'] as const) {
        const i = I[part];
        const g = add(goal, mul(sub(start[part], mid(start.shL, start.shR)), 1));
        const off = sub(g, at(i));
        const v = mul(velocity(i), 1 / STEP);
        push(i, sub(mul(off, 70 * tone.trunk), mul(v, 9 * tone.trunk)));
      }
      void sMid;
    }
    if (tone.neck > 0) {
      const head = at(I.head);
      const sm = mid(at(I.shL), at(I.shR));
      const goal: V3 = [sm[0], sm[1] + len(sub(start.head, mid(start.shL, start.shR))), sm[2]];
      push(I.head, mul(sub(goal, head), 60 * tone.neck));
    }
    if (tone.arms > 0 && tone.catching) {
      // Die Hände suchen den Boden vor dem Körper.
      for (const [h, sh] of [
        ['haL', 'shL'],
        ['haR', 'shR'],
      ] as const) {
        const s = at(I[sh]);
        const lead = 0.3 + 0.25 * f;
        const goal: V3 = [
          s[0] + dir[0] * lead,
          ground(s[0] + dir[0] * lead, s[2] + dir[2] * lead) + 0.05,
          s[2] + dir[2] * lead,
        ];
        const hand = at(I[h]);
        const off = sub(goal, hand);
        push(I[h], sub(mul(off, 55), mul(mul(velocity(I[h]), 1 / STEP), 7)));
      }
    }
    if (tone.arms > 0 && !tone.catching && tone.flail === 0) {
      // Nach dem Rudern fallen die Arme aus.
    }
    if (tone.flail > 0) {
      // Arme rudern: nach außen und oben, weg vom Rumpf.
      for (const [h, e, sgn] of [
        ['haL', 'elL', 1],
        ['haR', 'elR', -1],
      ] as const) {
        const outward: V3 = [side[0] * sgn * plan.mirror, 0.9, side[2] * sgn * plan.mirror];
        push(I[h], mul(outward, 22 * tone.flail));
        push(I[e], mul(outward, 12 * tone.flail));
      }
    }
  };

  const hinge = (): void => {
    // Rumpf-Vorwärtsachse.
    const t = torsoFrame(fresh);
    const fwd = t.z;
    const apply = (i: number, j: number, k: number, sign: 1 | -1): void => {
      // k = Gelenk, i und j seine Nachbarn: Das Gelenk liegt auf der Seite sign·fwd der Linie i–j.
      const a = at(i);
      const b = at(j);
      const c = at(k);
      const m = mid(a, b);
      const off = dot(sub(c, m), fwd) * sign;
      const min = 0.012;
      if (off >= min) return;
      const fix = (min - off) * sign;
      // Das Gelenk geht zur richtigen Seite, die Enden ein Stück zurück.
      for (let q = 0; q < 3; q++) {
        pos[k * 3 + q] += fwd[q] * fix * 0.7;
        pos[i * 3 + q] -= fwd[q] * fix * 0.15;
        pos[j * 3 + q] -= fwd[q] * fix * 0.15;
      }
    };
    apply(I.hipL, I.anL, I.knL, 1);
    apply(I.hipR, I.anR, I.knR, 1);
    apply(I.shL, I.haL, I.elL, -1);
    apply(I.shR, I.haR, I.elR, -1);
  };

  const solve = (): void => {
    for (let iter = 0; iter < 8; iter++) {
      for (const link of links) {
        const { a, b } = link;
        const ax = pos[a * 3];
        const ay = pos[a * 3 + 1];
        const az = pos[a * 3 + 2];
        const ddx = pos[b * 3] - ax;
        const ddy = pos[b * 3 + 1] - ay;
        const ddz = pos[b * 3 + 2] - az;
        const d = Math.hypot(ddx, ddy, ddz) || 1e-9;
        let target = link.rest;
        if (link.min !== undefined && link.max !== undefined) {
          target = clamp(d, link.rest * link.min, link.rest * link.max);
        }
        const diff = ((d - target) / d) * link.stiff;
        if (diff === 0) continue;
        const wa = inv[a];
        const wb = inv[b];
        const s = wa + wb;
        const ca = (diff * wa) / s;
        const cb = (diff * wb) / s;
        pos[a * 3] += ddx * ca;
        pos[a * 3 + 1] += ddy * ca;
        pos[a * 3 + 2] += ddz * ca;
        pos[b * 3] -= ddx * cb;
        pos[b * 3 + 1] -= ddy * cb;
        pos[b * 3 + 2] -= ddz * cb;
      }
      refresh();
      hinge();
      collide(iter === 7);
    }
  };

  /** Boden: Kein Punkt unter seinem Radius; auf dem Boden bremst die Reibung, der Aufprall federt kaum. */
  const collide = (last: boolean): void => {
    for (let i = 0; i < N; i++) {
      const g = ground(pos[i * 3], pos[i * 3 + 2]) + radius[i];
      if (pos[i * 3 + 1] >= g) continue;
      const vy = pos[i * 3 + 1] - prev[i * 3 + 1];
      pos[i * 3 + 1] = g;
      if (!last) continue;
      // Rückprall nur bei hartem Aufprall, Reibung gegen Rutschen.
      prev[i * 3 + 1] = vy < -0.04 ? g + vy * 0.16 : g;
      const part = PARTS[i];
      const foot = part.startsWith('an') || part.startsWith('toe');
      const mu = foot ? 0.55 : 0.2;
      const slide = Math.hypot(pos[i * 3] - prev[i * 3], pos[i * 3 + 2] - prev[i * 3 + 2]);
      const cut = Math.min(slide, mu * GRAVITY * STEP * STEP * 2.2);
      if (slide > 1e-9) {
        const k = cut / slide;
        prev[i * 3] += (pos[i * 3] - prev[i * 3]) * k;
        prev[i * 3 + 2] += (pos[i * 3 + 2] - prev[i * 3 + 2]) * k;
      }
    }
  };

  const tick = (): void => {
    forces();
    const damp = settled ? 0.9 : time > 1.2 ? 0.985 : 0.998;
    for (let i = 0; i < N; i++) {
      for (let c = 0; c < 3; c++) {
        const k = i * 3 + c;
        const v = (pos[k] - prev[k]) * damp;
        prev[k] = pos[k];
        pos[k] += v + (accel[k] - (c === 1 ? GRAVITY : 0)) * STEP * STEP;
      }
    }
    refresh();
    solve();
    refresh();
    time += STEP;
    let e = 0;
    for (let i = 0; i < N; i++) {
      const v = velocity(i);
      e += (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) / (STEP * STEP);
    }
    energy = e;
    if (time > 0.6 && e < 0.06) calm += STEP;
    else calm = Math.max(0, calm - STEP * 2);
    if (calm > 0.5) settled = true;
    if (time > 6) settled = true;
  };

  const trunkLow = (): boolean => mid(fresh.hipL, fresh.hipR)[1] - ground(fresh.hipL[0], fresh.hipL[2]) < 0.45;

  return {
    get points() {
      return fresh;
    },
    get time() {
      return time;
    },
    get settled() {
      return settled;
    },
    get energy() {
      return energy;
    },
    get onGround() {
      return trunkLow();
    },
    hips: () => mid(fresh.hipL, fresh.hipR),
    pose: () => poseOf(fresh),
    step(dt) {
      acc += Math.min(dt, 0.1);
      while (acc >= STEP) {
        acc -= STEP;
        if (settled) break;
        tick();
      }
      if (settled) acc = 0;
    },
    nudge(nx, nz, force) {
      settled = false;
      calm = 0;
      time = Math.min(time, 1);
      const push: V3 = [nx * 0.9 * force, 0.5 * force, nz * 0.9 * force];
      for (const part of ['shL', 'shR', 'head', 'belly', 'elL', 'elR', 'haL', 'haR'] as const)
        setVelocity(I[part], push, true);
    },
  };
}

/** Wie weit unter dem Boden (Meter, positiv = darunter) liegt der tiefste Punkt, Radius eingerechnet? Nur für Prüfungen. */
export function deepest(p: Points, ground: GroundFn): number {
  let worst = 0;
  for (const part of PARTS) {
    const v = p[part];
    worst = Math.max(worst, ground(v[0], v[2]) + RADIUS[part] - v[1]);
  }
  return worst;
}
