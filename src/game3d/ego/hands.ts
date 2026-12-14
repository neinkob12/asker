// Die Hände des Spielers in Ego-Sicht. Eigene kleine Szene mit eigener Kamera, die nach der Welt darübergelegt wird
// (die Tiefe wird vorher gelöscht, die Hände stecken also nie in einer Wand). Arme und Hände sind Quader im Stil der
// Figuren: Ärmel und Hautton kommen aus dem Look des Spielers, jeder Finger ist ein eigener Quader mit zwei Gliedern.
// Hände zeigen sich nur, wenn man etwas tut (Handy, Tütchen und Geld, Fäuste); sonst gleiten sie unter den Bildrand.

import {
  BoxGeometry,
  CanvasTexture,
  ConeGeometry,
  CylinderGeometry,
  DirectionalLight,
  Group,
  HemisphereLight,
  Matrix4,
  Mesh,
  MeshBasicMaterial,
  MeshStandardMaterial,
  PerspectiveCamera,
  PointLight,
  Quaternion,
  Scene,
  Sprite,
  SpriteMaterial,
  SRGBColorSpace,
  Vector3,
  type WebGLRenderer,
} from 'three';
import { keyedRandom, type Look } from '../../core';
import { skinColor, topColor } from '../people/figure';
import { createBag, createCash, createPhone, type Prop, pixelTexture } from '../people/props';
import { PixelCanvas, shade } from '../textures/pixels';
import type { MoodId } from '../world/atmosphere';
import { type ArmSolution, type HandFrame, handFrame, solveArm } from './arm';
import { JOINT_DRAG, jointFrame } from './joint';
import { drawPhoneScreen, LAB_TIMES } from './phoneScreen';
import {
  ARM,
  HANDS_CAMERA,
  type HandPose,
  type HandState,
  HIDDEN,
  HIDDEN_BELOW,
  POSES,
  PUNCH,
  SHOULDERS,
} from './poses';

export interface HandsMotion {
  /** Lauftempo in m/s. */
  speed: number;
  /** Senkrechte Geschwindigkeit des Spielers in m/s (oben positiv): beim Springen schwingen die Hände mit. */
  vertical?: number;
  /** Wie schnell sich der Blick dreht (Bogenmaß pro Sekunde): nach links und nach oben positiv. */
  yawRate: number;
  pitchRate: number;
  /** Einfedern der Kamera bei Landung und Absprung (Meter nach unten) und Nicken nach vorn (Bogenmaß). */
  dip?: number;
  nod?: number;
}

export interface Hands {
  readonly scene: Scene;
  readonly camera: PerspectiveCamera;
  readonly state: HandState;
  /** Gibt es etwas zu zeichnen? Ohne Hände (und ausgeblendet) kann die Ebene ausfallen. */
  readonly visible: boolean;
  /** Wechselt die Haltung; instant = ohne Übergang (für Bilder). */
  setState(state: HandState, instant?: boolean): void;
  /**
   * Eine Faust nach vorn (nur mit erhobenen Fäusten); false, wenn gerade kein Schlag möglich ist. Ohne Angabe wechseln
   * die Fäuste sich ab (rechts, links, rechts …); `heavy` holt weiter aus und schlägt schwerer zu.
   */
  punch(options?: { arm?: 'left' | 'right'; heavy?: boolean }): boolean;
  /** Welcher Arm schlägt als Nächstes? */
  readonly nextArm: 'left' | 'right';
  /** Aufziehen für einen schweren Schlag: 0 (nichts) bis 1 (ganz zurück). */
  charge(amount: number): void;
  /** Block: Die Fäuste gehen vor das Gesicht (nur mit erhobenen Fäusten). */
  block(on: boolean): void;
  /** Die Faust ist auf ein Ziel getroffen: Sie stoppt kurz am Ziel und federt zurück (stärker bei strength 1). */
  impact(strength?: number): void;
  /**
   * Fortschritt des Rauchens 0 bis 1 (Haltung `'joint'`): anzünden, Zug, Rauch (ego/joint.ts). Ohne Aufruf bleibt die
   * Hand beim Zug am Mund.
   */
  setJointProgress(progress: number): void;
  setMood(mood: MoodId, rain: boolean): void;
  /** Übersetzt Shader und lädt Bilder schon jetzt, damit das erste Heben des Handys nicht ruckelt. */
  warm(renderer: WebGLRenderer): void;
  /** Hautlicht im Dunkeln: 0 = aus (Tag), 1 = voll (Nacht). */
  setNightLift(amount: number): void;
  update(dt: number, motion: HandsMotion): void;
  dispose(): void;
}

const NEG_Z = new Vector3(0, 0, -1);
const UP = new Vector3(0, 1, 0);

interface Finger {
  proximal: Group;
  distal: Group;
}

interface Pose {
  wrist: Vector3;
  aim: Vector3;
  palm: Vector3;
  curl: number;
  thumb: number;
  pole: Vector3;
}

interface ArmRig {
  side: 1 | -1;
  shoulder: Vector3;
  upper: Mesh;
  fore: Mesh;
  cuff: Mesh;
  hand: Group;
  fingers: Finger[];
  thumb: { base: Group; tip: Group };
  /** Aufnahme in der Handfläche: Handy, Tütchen oder Geld liegen hier. */
  holder: Group;
  now: Pose;
  solution: ArmSolution;
}

const toPose = (pose: HandPose): Pose => ({
  wrist: new Vector3(...pose.wrist),
  aim: new Vector3(...pose.aim).normalize(),
  palm: new Vector3(...pose.palm).normalize(),
  curl: pose.curl,
  thumb: pose.thumb,
  pole: new Vector3(...pose.pole),
});

function pixels(w: number, h: number, paint: (canvas: PixelCanvas) => void): CanvasTexture {
  const canvas = new PixelCanvas(w, h);
  paint(canvas);
  return pixelTexture(canvas);
}

/**
 * Eigenes Licht für die Hände je Tageszeit: Sie sollen immer gut lesbar sein, auch wenn die Welt dunkel ist (Nacht:
 * kühles Himmelslicht, dazu ein warmes Hauptlicht wie von einer Laterne; Dämmerung und Tag heller und wärmer).
 */
const HAND_LIGHT: Record<
  MoodId,
  { sky: number; ground: number; fill: number; key: number; keyColor: number; glow: number }
> = {
  night: { sky: 0x9db0e0, ground: 0x4c4038, fill: 1.6, key: 2.1, keyColor: 0xffd7aa, glow: 0.016 },
  dusk: { sky: 0xbdb8dc, ground: 0x5c4a40, fill: 1.9, key: 2.7, keyColor: 0xffc58f, glow: 0.009 },
  day: { sky: 0xe8eff7, ground: 0x7c7268, fill: 2.3, key: 3.0, keyColor: 0xfff1de, glow: 0.002 },
};

/** Breite, Höhe und Dicke des Handys in der Hand (Meter). */
const PHONE_SIZE = [0.066, 0.138, 0.0085] as const;

export function createHands(look: Look, key: string): Hands {
  const rng = keyedRandom(`hands:${key}`);
  const skin = skinColor(look);
  const top = topColor(look);

  // Bilder und Stoffe: Haut, Ärmel mit leichter Webung, Bündchen mit Rippen.
  const textures: CanvasTexture[] = [
    pixels(12, 12, (c) => {
      c.fill(skin);
      c.grain(rng, 0, 0, 12, 12, 0.05);
    }),
    pixels(16, 16, (c) => {
      c.fill(top);
      for (let y = 2; y < 16; y += 4) c.rect(0, y, 16, 1, shade(top, 0.9));
      c.grain(rng, 0, 0, 16, 16, 0.05);
    }),
    pixels(16, 16, (c) => {
      c.fill(shade(top, 0.82));
      for (let x = 0; x < 16; x += 2) c.rect(x, 0, 1, 16, shade(top, 0.68));
    }),
  ];
  const [skinMap, clothMap, ribMap] = textures;
  const skinMaterial = new MeshStandardMaterial({
    map: skinMap,
    emissive: skin,
    emissiveMap: skinMap,
    emissiveIntensity: 0,
    roughness: 0.9,
  });
  const clothMaterial = new MeshStandardMaterial({ map: clothMap, roughness: 0.95 });
  const ribMaterial = new MeshStandardMaterial({ map: ribMap, roughness: 0.95 });

  const unit = new BoxGeometry(1, 1, 1);
  const box = (material: MeshStandardMaterial, w: number, h: number, d: number, x = 0, y = 0, z = 0): Mesh => {
    const mesh = new Mesh(unit, material);
    mesh.scale.set(w, h, d);
    mesh.position.set(x, y, z);
    return mesh;
  };

  const scene = new Scene();
  const camera = new PerspectiveCamera(HANDS_CAMERA.fov, 16 / 9, HANDS_CAMERA.near, HANDS_CAMERA.far);
  const root = new Group();
  scene.add(root);

  // Licht: wie in der Welt gefärbt (setMood), dazu der Schein des Handys.
  const hemi = new HemisphereLight(0xffffff, 0x444444, 1);
  const sun = new DirectionalLight(0xffffff, 1);
  sun.position.set(-0.6, 0.9, 0.7);
  const glow = new PointLight(0x8fc4ff, 0, 1.1, 2);
  scene.add(hemi, sun);

  const screen = pixelTexture(drawPhoneScreen());
  const phone = createPhone({ size: PHONE_SIZE, screen });
  const bag = createBag(rng);
  const cash = createCash(rng);
  const props: Prop[] = [phone, bag, cash];

  // Daumen und Fingerspitzen am Handy: kleine Quader aus Haut, die über die Ränder greifen.
  const [pw, ph, pd] = PHONE_SIZE;
  const thumbOnPhone = box(skinMaterial, 0.024, 0.056, 0.014, pw / 2 - 0.004, -ph * 0.3, pd / 2 + 0.005);
  thumbOnPhone.rotation.z = 0.28;
  const thumbRoot = box(skinMaterial, 0.026, 0.04, 0.016, pw / 2 + 0.006, -ph * 0.42, 0);
  thumbRoot.rotation.z = 0.12;
  phone.object.add(thumbOnPhone, thumbRoot);
  for (const y of [0.04, 0.012, -0.016]) {
    phone.object.add(box(skinMaterial, 0.0165, 0.02, pd + 0.011, -pw / 2 - 0.002, y, 0.0025));
  }

  // Dinge in der Handfläche: Vorderseite weg von der Handfläche, lange Seite entlang der Finger.
  const palmBasis = new Matrix4().makeBasis(new Vector3(-1, 0, 0), new Vector3(0, 0, -1), new Vector3(0, -1, 0));
  const palmFacing = new Quaternion().setFromRotationMatrix(palmBasis);

  const arms: ArmRig[] = ([1, -1] as const).map((side) => {
    const name = side === 1 ? 'right' : 'left';
    const group = new Group();
    root.add(group);
    const upper = box(clothMaterial, 0.082, 0.082, 1);
    const fore = box(clothMaterial, 0.074, 0.074, 1);
    const cuff = box(ribMaterial, 0.082, 0.082, 0.034);
    group.add(upper, fore, cuff);

    // Hand: Ursprung im Handgelenk, Finger zeigen nach −z, der Handrücken nach +y.
    const hand = new Group();
    group.add(hand);
    hand.add(box(skinMaterial, 0.082, 0.026, 0.084, 0, 0, -0.042));
    const thumbSide = -side;
    const lengths = [
      [0.042, 0.034],
      [0.046, 0.036],
      [0.042, 0.033],
      [0.034, 0.027],
    ] as const;
    const fingers: Finger[] = lengths.map(([first, second], i) => {
      const proximal = new Group();
      proximal.position.set(thumbSide * (0.0315 - i * 0.021), 0, -0.084);
      proximal.add(box(skinMaterial, 0.0195, 0.021, first, 0, 0, -first / 2));
      const distal = new Group();
      distal.position.set(0, 0, -first);
      distal.add(box(skinMaterial, 0.0185, 0.019, second, 0, 0, -second / 2));
      proximal.add(distal);
      hand.add(proximal);
      return { proximal, distal };
    });
    const thumbBase = new Group();
    thumbBase.position.set(thumbSide * 0.0455, -0.004, -0.028);
    thumbBase.rotation.order = 'YXZ';
    thumbBase.add(box(skinMaterial, 0.024, 0.023, 0.042, 0, 0, -0.021));
    const thumbTip = new Group();
    thumbTip.position.set(0, 0, -0.042);
    thumbTip.add(box(skinMaterial, 0.022, 0.02, 0.034, 0, 0, -0.017));
    thumbBase.add(thumbTip);
    hand.add(thumbBase);

    // Aufnahme: auf der Haut der Handfläche, die Dinge liegen mit dem Rücken darauf.
    const holder = new Group();
    holder.position.set(0, -0.0135, -0.08);
    holder.quaternion.copy(palmFacing);
    hand.add(holder);

    const shoulder = new Vector3(...SHOULDERS[name]);
    return {
      side,
      shoulder,
      upper,
      fore,
      cuff,
      hand,
      fingers,
      thumb: { base: thumbBase, tip: thumbTip },
      holder,
      now: toPose(HIDDEN[name]),
      solution: { elbow: new Vector3(), wrist: new Vector3(), stretch: 0 },
    };
  });
  const [right, left] = arms;
  right.holder.add(phone.object, bag.object);
  left.holder.add(cash.object);
  // Auf der Haut: halbe Dicke nach außen; Handy etwas weiter vorn (Daumenballen unten), Tütchen mittig.
  phone.object.position.set(0, 0.02, PHONE_SIZE[2] / 2);
  bag.object.position.set(0, -0.01, 0.0025);
  cash.object.position.set(0, 0, 0.003);
  cash.object.scale.setScalar(0.78);
  // Joint (rechte Hand, zwischen Daumen und Zeigefinger) und Feuerzeug (linke Hand), nur im Zustand 'joint' sichtbar.
  const jointPaper = new MeshStandardMaterial({ color: 0xe9e3d3, roughness: 0.95 });
  const jointTip = new MeshStandardMaterial({ color: 0xb59c6a, roughness: 0.95 });
  const jointEmber = new MeshBasicMaterial({ color: 0x3a2018, toneMapped: false });
  const jointGeometry = new CylinderGeometry(0.0042, 0.0048, 0.08, 10);
  const tipGeometry = new CylinderGeometry(0.0039, 0.0039, 0.014, 10);
  const emberGeometry = new CylinderGeometry(0.0044, 0.0049, 0.007, 10);
  const jointObject = new Group();
  const stick = new Mesh(jointGeometry, jointPaper);
  const filter = new Mesh(tipGeometry, jointTip);
  filter.position.y = -0.047;
  const ember = new Mesh(emberGeometry, jointEmber);
  ember.position.y = 0.0435;
  jointObject.add(stick, filter, ember);
  // Zwischen Daumen und Zeigefinger: Das Filterende steckt in der Faust, die Glut zeigt nach vorn (weg vom Mund).
  jointObject.rotation.set(-Math.PI / 2, 0.12, 0);
  jointObject.position.set(-0.034, -0.03, -0.118);
  right.hand.add(jointObject);
  const lighterMetal = new MeshStandardMaterial({ color: 0x2a2d33, roughness: 0.35, metalness: 0.7 });
  const flameMaterial = new MeshBasicMaterial({ color: 0xffa640, toneMapped: false, transparent: true, opacity: 0.95 });
  const lighterObject = new Group();
  lighterObject.add(box(lighterMetal, 0.021, 0.05, 0.011, 0, 0, 0));
  const lighterCap = box(lighterMetal, 0.021, 0.008, 0.012, 0, 0.029, 0);
  const flame = new Mesh(new ConeGeometry(0.009, 0.042, 8), flameMaterial);
  flame.position.set(0, 0.06, 0);
  lighterObject.add(lighterCap, flame);
  // Der Körper steckt in der Faust, die Flamme ragt nach vorn über die Fingerspitzen.
  lighterObject.rotation.set(-Math.PI / 2, 0, 0);
  lighterObject.position.set(0.004, -0.028, -0.082);
  left.hand.add(lighterObject);
  jointObject.visible = false;
  lighterObject.visible = false;

  // Rauch: weiche Wölkchen in der Hände-Szene (Sprites, eine Textur), laufen nach dem Zug aus dem Mund nach vorn.
  const smokeCanvas = document.createElement('canvas');
  smokeCanvas.width = smokeCanvas.height = 64;
  const smokeContext = smokeCanvas.getContext('2d');
  if (smokeContext) {
    const gradient = smokeContext.createRadialGradient(32, 32, 0, 32, 32, 32);
    gradient.addColorStop(0, 'rgba(255,255,255,0.85)');
    gradient.addColorStop(0.45, 'rgba(255,255,255,0.35)');
    gradient.addColorStop(1, 'rgba(255,255,255,0)');
    smokeContext.fillStyle = gradient;
    smokeContext.fillRect(0, 0, 64, 64);
  }
  const smokeTexture = new CanvasTexture(smokeCanvas);
  smokeTexture.colorSpace = SRGBColorSpace;
  const smokeRng = keyedRandom(`hands:smoke:${key}`);
  interface Puff {
    sprite: Sprite;
    life: number;
    total: number;
    velocity: Vector3;
    size: number;
  }
  const puffs: Puff[] = Array.from({ length: 18 }, () => {
    const material = new SpriteMaterial({
      map: smokeTexture,
      color: 0xd8d8d8,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      opacity: 0,
    });
    const sprite = new Sprite(material);
    sprite.visible = false;
    scene.add(sprite);
    return { sprite, life: 0, total: 1, velocity: new Vector3(), size: 0.1 };
  });
  let smokeDebt = 0;
  let puffsAlive = 0;
  let jointProgress = JOINT_DRAG;

  // Der Schein des Handys sitzt vor dem Bildschirm an der Hand (immer in der Szene, nur die Stärke ändert sich: So
  // bleibt die Zahl der Lichter gleich und es gibt keine neuen Shader beim Heben des Handys).
  right.hand.add(glow);
  glow.position.set(0, -0.2, -0.1);

  let state: HandState = 'none';
  let time = 0;
  let punchLeft = 0;
  /** Welche Faust schlägt (+1 rechts), wie lange der Schlag dauert, wie weit er reicht. */
  let punchSide: 1 | -1 = 1;
  let punchTotal: number = PUNCH.seconds;
  let punchReach: number = PUNCH.reach;
  let chargeAmount = 0;
  let blocking = false;
  /** Rückprall nach einem Treffer: Sekunden übrig und Stärke. */
  let impactLeft = 0;
  let impactPower = 0;
  let bobPhase = 0;
  const sway = new Vector3();
  /** Die Hände hängen dem Einfedern des Kopfes hinterher: gefilterte Werte von Kamera-Tiefe und -Nicken. */
  let trailDip = 0;
  let trailNod = 0;
  const scratch = new Vector3();
  const basis = new Matrix4();
  const frame: HandFrame = { across: new Vector3(), dorsal: new Vector3(), back: new Vector3() };
  let shown = false;
  let glowBase = 0;

  /** Quader zwischen zwei Punkten spannen (Länge entlang z). */
  const span = (mesh: Mesh, from: Vector3, to: Vector3, thickness: number): void => {
    scratch.subVectors(to, from);
    const length = Math.max(0.001, scratch.length());
    mesh.position.addVectors(from, to).multiplyScalar(0.5);
    mesh.scale.set(thickness, thickness, length);
    basis.lookAt(to, from, Math.abs(scratch.y / length) > 0.97 ? NEG_Z : UP);
    mesh.quaternion.setFromRotationMatrix(basis);
  };

  /** Hand ausrichten: Finger nach aim (−z der Hand), Handfläche nach palm (−y der Hand). */
  const orient = (hand: Group, aim: Vector3, palm: Vector3): void => {
    handFrame(aim, palm, frame);
    basis.makeBasis(frame.across, frame.dorsal, frame.back);
    hand.quaternion.setFromRotationMatrix(basis);
  };

  const applyArm = (arm: ArmRig): void => {
    const { now, solution } = arm;
    scratch.copy(now.wrist);
    if (arm.side === punchSide && punchLeft > 0) {
      const bump = Math.sin(Math.PI * (1 - punchLeft / punchTotal));
      scratch.x -= arm.side * 0.04 * bump;
      scratch.y += PUNCH.lift * bump;
      scratch.z -= punchReach * bump;
      if (impactLeft > 0) {
        // Die Faust stoppt am Ziel (der Weg nach vorn wird gekappt) und federt kurz zurück, die Hand zuckt.
        const back = Math.sin(Math.PI * (1 - impactLeft / PUNCH.impact));
        scratch.z += punchReach * bump * 0.45 * impactPower + 0.03 * back * impactPower;
        scratch.x += 0.012 * Math.sin(time * 90) * back * impactPower;
      }
    } else if (arm.side === 1 && chargeAmount > 0 && punchLeft <= 0) {
      // Aufziehen: Die rechte Faust geht zurück und nach außen, die Schulter dreht ein.
      scratch.z += PUNCH.windBack * chargeAmount;
      scratch.x += 0.035 * chargeAmount;
      scratch.y -= 0.025 * chargeAmount;
    }
    solveArm(arm.shoulder, scratch, now.pole, ARM.upper, ARM.lower, solution);
    span(arm.upper, arm.shoulder, solution.elbow, 0.082);
    span(arm.fore, solution.elbow, solution.wrist, 0.074);
    // Bündchen am Handgelenk.
    scratch.subVectors(solution.wrist, solution.elbow).normalize();
    arm.cuff.position.copy(solution.wrist).addScaledVector(scratch, -0.014);
    arm.cuff.quaternion.copy(arm.fore.quaternion);
    arm.hand.position.copy(solution.wrist);
    orient(arm.hand, now.aim, now.palm);
    arm.fingers.forEach((finger, i) => {
      const c = now.curl * (0.92 + 0.05 * i);
      finger.proximal.rotation.x = -c * 1.45;
      finger.distal.rotation.x = -c * 1.6;
    });
    // Daumen: locker nach außen, bei 1 quer über die Finger.
    const t = now.thumb;
    arm.thumb.base.rotation.set(-0.15 - 0.55 * t, arm.side * (0.45 - 1.0 * t), 0);
    arm.thumb.tip.rotation.x = -0.15 - 0.75 * t;
  };

  const settle = (arm: ArmRig, target: Pose, k: number): void => {
    const { now } = arm;
    now.wrist.lerp(target.wrist, k);
    now.aim.lerp(target.aim, k).normalize();
    now.palm.lerp(target.palm, k).normalize();
    now.pole.lerp(target.pole, k);
    now.curl += (target.curl - now.curl) * k;
    now.thumb += (target.thumb - now.thumb) * k;
  };

  // Zielhaltungen je Zustand, einmal gebaut (nur gelesen).
  const goals = new Map<HandState, { left: Pose; right: Pose }>();
  const targets = (): { left: Pose; right: Pose } => {
    const shown: HandState = blocking && state === 'fists' ? 'guard' : state;
    if (shown === 'joint') {
      const f = jointFrame(jointProgress);
      return { left: toPose(f.left), right: toPose(f.right) };
    }
    let goal = goals.get(shown);
    if (!goal) {
      const pose = POSES[shown];
      goal = { left: toPose(pose.left ?? HIDDEN.left), right: toPose(pose.right ?? HIDDEN.right) };
      goals.set(shown, goal);
    }
    return goal;
  };

  const updateProps = (): void => {
    // Mit dem Handy greifen Daumen und Fingerspitzen aus dem Handy-Modell; die Finger der Hand bleiben dahinter weg.
    const holding = state === 'phone';
    for (const finger of right.fingers) finger.proximal.visible = !holding;
    right.thumb.base.visible = !holding;
    phone.object.visible = holding;
    bag.object.visible = state === 'give';
    cash.object.visible = state === 'give';
    glow.intensity = state === 'phone' ? glowBase : 0;
    jointObject.visible = state === 'joint';
    lighterObject.visible = state === 'joint';
  };

  /** Rauch: neue Wölkchen nach Menge, alte steigen, wachsen und blenden aus. */
  const stepSmoke = (dt: number, amount: number): void => {
    smokeDebt += amount * 7 * dt;
    while (smokeDebt >= 1) {
      smokeDebt -= 1;
      const puff = puffs.find((entry) => entry.life <= 0);
      if (!puff) break;
      puff.life = puff.total = 1.7 + smokeRng() * 1.0;
      puff.sprite.position.set((smokeRng() - 0.5) * 0.04, -0.09 + smokeRng() * 0.02, -0.2);
      puff.velocity.set((smokeRng() - 0.5) * 0.05, 0.02 + smokeRng() * 0.05, -0.1 - smokeRng() * 0.1);
      puff.size = 0.05;
      puff.sprite.visible = true;
    }
    puffsAlive = 0;
    for (const puff of puffs) {
      if (puff.life <= 0) continue;
      puff.life -= dt;
      if (puff.life <= 0) {
        puff.sprite.visible = false;
        continue;
      }
      puffsAlive++;
      const age = 1 - puff.life / puff.total;
      puff.sprite.position.addScaledVector(puff.velocity, dt);
      puff.velocity.multiplyScalar(Math.exp(-dt * 0.8));
      const size = 0.06 + 0.3 * Math.sqrt(age);
      puff.sprite.scale.set(size, size, 1);
      puff.sprite.material.opacity = Math.min(1, age * 6) * (1 - age) * 0.42;
    }
  };

  return {
    scene,
    camera,
    get state() {
      return state;
    },
    get visible() {
      return shown || puffsAlive > 0;
    },
    setState(next, instant = false) {
      state = next;
      updateProps();
      if (instant) {
        const goal = targets();
        for (const arm of arms) settle(arm, arm.side === 1 ? goal.right : goal.left, 1);
        shown = next !== 'none';
        root.visible = shown;
        for (const arm of arms) applyArm(arm);
      } else {
        shown = true;
        root.visible = true;
      }
    },
    get nextArm() {
      return punchSide === 1 ? 'left' : 'right';
    },
    punch(options = {}) {
      if (state !== 'fists' || punchLeft > 0) return false;
      // Ohne Angabe wechseln die Fäuste sich ab.
      punchSide = options.arm ? (options.arm === 'right' ? 1 : -1) : punchSide === 1 ? -1 : 1;
      punchTotal = options.heavy ? PUNCH.heavySeconds : PUNCH.seconds;
      punchReach = options.heavy ? PUNCH.heavyReach : PUNCH.reach;
      punchLeft = punchTotal;
      impactLeft = 0;
      chargeAmount = 0;
      return true;
    },
    charge(amount) {
      chargeAmount = Math.max(0, Math.min(1, amount));
    },
    block(on) {
      blocking = on;
    },
    impact(strength = 1) {
      if (punchLeft <= 0) return;
      impactLeft = PUNCH.impact;
      impactPower = strength;
    },
    setJointProgress(progress) {
      jointProgress = Math.min(1, Math.max(0, Number.isFinite(progress) ? progress : 0));
    },
    setMood(mood, rain) {
      // Das Handy zeigt die Uhrzeit der Tageszeit.
      const clock = LAB_TIMES[mood];
      screen.image = drawPhoneScreen(clock.time, clock.day).toCanvas();
      screen.needsUpdate = true;
      const light = HAND_LIGHT[mood];
      hemi.color.set(light.sky);
      hemi.groundColor.set(light.ground);
      hemi.intensity = light.fill;
      sun.color.set(light.keyColor);
      sun.intensity = light.key * (rain ? 0.85 : 1);
      glowBase = light.glow;
      updateProps();
    },
    warm(renderer) {
      const hidden = [phone.object, bag.object, cash.object].filter((object) => !object.visible);
      for (const object of hidden) object.visible = true;
      const wasVisible = root.visible;
      root.visible = true;
      renderer.compile(scene, camera);
      for (const texture of [...textures, screen]) renderer.initTexture(texture);
      for (const object of hidden) object.visible = false;
      root.visible = wasVisible;
    },
    setNightLift(amount) {
      skinMaterial.emissiveIntensity = 0.1 * amount;
    },
    update(dt, motion) {
      time += dt;
      // Joint: Glut und Flamme folgen dem Ablauf, Rauch kommt nach dem Zug.
      let smokeAmount = 0;
      if (state === 'joint') {
        const f = jointFrame(jointProgress);
        jointEmber.color.setRGB(0.23 + 2.4 * f.ember, 0.1 + 0.55 * f.ember, 0.06 + 0.12 * f.ember);
        flame.visible = f.flame > 0.05;
        const flicker = 1 + Math.sin(time * 37) * 0.12 + Math.sin(time * 23) * 0.08;
        flame.scale.set(f.flame * flicker, f.flame * (0.9 + 0.25 * flicker), f.flame * flicker);
        smokeAmount = f.smoke;
      }
      stepSmoke(dt, smokeAmount);
      const k = 1 - Math.exp(-dt * 10);
      const goal = targets();
      for (const arm of arms) settle(arm, arm.side === 1 ? goal.right : goal.left, k);
      if (punchLeft > 0) punchLeft = Math.max(0, punchLeft - dt);
      if (impactLeft > 0) impactLeft = Math.max(0, impactLeft - dt);

      // Wippen beim Gehen, Atmen, und die Hände hängen dem Blick leicht hinterher.
      bobPhase += dt * motion.speed * 2.3;
      const vertical = motion.vertical ?? 0;
      // In der Luft kein Schrittwippen; die Hände bleiben beim Steigen etwas zurück und heben sich beim Fallen.
      const walking = Math.abs(vertical) > 0.05 ? 0 : Math.min(1, motion.speed / 2.5);
      const jumpLag = Math.max(-0.045, Math.min(0.04, -vertical * 0.007));
      const lag = (rate: number) => Math.max(-0.05, Math.min(0.05, rate * 0.014));
      // Federt der Kopf ein, bleiben die Hände einen Augenblick oben (relativ zur Kamera steigen sie) und folgen dann.
      const kTrail = 1 - Math.exp(-dt * 9);
      trailDip += ((motion.dip ?? 0) - trailDip) * kTrail;
      trailNod += ((motion.nod ?? 0) - trailNod) * kTrail;
      const dipLag = Math.max(
        -0.05,
        Math.min(0.05, ((motion.dip ?? 0) - trailDip) * 0.9 + ((motion.nod ?? 0) - trailNod) * 0.5),
      );
      sway.x += (lag(motion.yawRate) - sway.x) * k;
      sway.y += (-lag(motion.pitchRate) + jumpLag + dipLag - sway.y) * k;
      root.position.set(
        sway.x + Math.cos(bobPhase) * 0.006 * walking,
        sway.y + Math.abs(Math.sin(bobPhase)) * -0.008 * walking + Math.sin(time * 1.6) * 0.0015,
        0,
      );
      for (const arm of arms) applyArm(arm);
      // Fertig ausgeblendet: nicht mehr zeichnen.
      if (state === 'none' && arms.every((arm) => arm.now.wrist.y < HIDDEN_BELOW)) {
        shown = false;
        root.visible = false;
      }
    },
    dispose() {
      unit.dispose();
      for (const material of [skinMaterial, clothMaterial, ribMaterial]) material.dispose();
      for (const texture of [...textures, screen]) texture.dispose();
      for (const prop of props) prop.dispose();
      for (const geometry of [jointGeometry, tipGeometry, emberGeometry, flame.geometry]) geometry.dispose();
      for (const material of [jointPaper, jointTip, jointEmber, lighterMetal, flameMaterial]) material.dispose();
      for (const puff of puffs) puff.sprite.material.dispose();
      smokeTexture.dispose();
    },
  };
}
