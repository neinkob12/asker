import { describe, expect, it } from 'vitest';
import { SegmentGrid } from '../world/geo';
import { advanceCar, carPose, createCarSim, createCarState, type DriveInput, NO_INPUT, specForModel } from './model';
import {
  type CameraPlacement,
  type ChaseTarget,
  chaseTuning,
  clearDistance,
  createChase,
  hoodPoint,
  LOOK_HOLD,
  type LookState,
  placeChase,
  REVERSE_VIEW_AFTER,
  relaxLook,
  stepChase,
} from './rig';

describe('Blick mit der Maus', () => {
  it('der Blick bleibt, solange die Maus sich bewegt, und kehrt nach etwa 1,5 s Ruhe weich zurück', () => {
    const look: LookState = { yaw: 1.2, pitch: 0.3, idle: 0 };
    for (let i = 0; i < 60; i++) relaxLook(look, 1 / 60, true);
    expect(look.yaw).toBeCloseTo(1.2, 6);
    // Kurz nach dem Loslassen noch nichts.
    for (let i = 0; i < Math.floor(LOOK_HOLD * 60) - 2; i++) relaxLook(look, 1 / 60, false);
    expect(look.yaw).toBeCloseTo(1.2, 6);
    // Dann zurück: stetig und ohne Überschwingen.
    let last = look.yaw;
    for (let i = 0; i < 400; i++) {
      relaxLook(look, 1 / 60, false);
      expect(look.yaw).toBeLessThanOrEqual(last + 1e-12);
      expect(look.yaw).toBeGreaterThanOrEqual(0);
      last = look.yaw;
    }
    expect(look.yaw).toBeLessThan(0.01);
    expect(look.pitch).toBeLessThan(0.01);
  });

  it('der Blick bleibt in den Grenzen', () => {
    const look: LookState = { yaw: 9, pitch: -9, idle: 0 };
    relaxLook(look, 1 / 60, true);
    expect(look.yaw).toBeLessThan(3.2);
    expect(look.pitch).toBeGreaterThan(-1);
  });
});

describe('Verfolgerkamera', () => {
  const tuning = chaseTuning(3.9, false);
  const still: ChaseTarget = { x: 0, y: 0, heading: 0, u: 0, v: 0, r: 0, topSpeed: 27 };
  const noLook: LookState = { yaw: 0, pitch: 0, idle: 0 };
  const place = (state: ReturnType<typeof createChase>, target: ChaseTarget, look = noLook): CameraPlacement =>
    placeChase(state, tuning, target, look);

  it('hängt im Stand hinter und über dem Fahrzeug und schaut auf es', () => {
    const state = createChase(0, tuning);
    const c = place(state, still);
    expect(c.x).toBeLessThan(-tuning.back * 0.9);
    expect(Math.abs(c.y)).toBeLessThan(1e-9);
    expect(c.height).toBeGreaterThan(tuning.up * 0.9);
    expect(c.aimX).toBeGreaterThanOrEqual(-0.01);
  });

  it('zieht bei Tempo zurück, weitet die Öffnung und schaut weiter voraus', () => {
    const state = createChase(0, tuning);
    const fast: ChaseTarget = { ...still, u: 27 };
    for (let i = 0; i < 240; i++) stepChase(state, tuning, fast, 1 / 60);
    const c = place(state, fast);
    expect(-c.x).toBeGreaterThan(tuning.back + tuning.pull * 0.8);
    expect(state.fov).toBeGreaterThan(tuning.fov + tuning.fovBoost * 0.8);
    expect(c.aimX).toBeGreaterThan(tuning.aimLead * 0.8);
  });

  it('folgt dem Kurs mit Verzug, schwingt in Kurven mit herum und überschwingt nicht', () => {
    const state = createChase(0, tuning);
    let heading = 0;
    let maxLag = 0;
    for (let i = 0; i < 600; i++) {
      heading += (0.7 / 60) * (i < 300 ? 1 : 0);
      stepChase(state, tuning, { ...still, heading, u: 12, r: i < 300 ? 0.7 : 0 }, 1 / 60);
      maxLag = Math.max(maxLag, Math.abs(heading - state.yaw));
      expect(state.yaw).toBeLessThanOrEqual(heading + 0.31);
    }
    expect(maxLag).toBeGreaterThan(0.03);
    expect(maxLag).toBeLessThan(0.5);
    // Nach der Kurve wieder hinter dem Fahrzeug.
    expect(Math.abs(state.yaw - heading)).toBeLessThan(0.02);
  });

  it('rückwärts: erst bei längerer Fahrt schwenkt der Blick nach hinten, danach wieder nach vorn', () => {
    const state = createChase(0, tuning);
    const back: ChaseTarget = { ...still, u: -4 };
    for (let i = 0; i < 60 * (REVERSE_VIEW_AFTER - 0.4); i++) stepChase(state, tuning, back, 1 / 60);
    expect(Math.abs(state.yaw)).toBeLessThan(0.15);
    for (let i = 0; i < 60 * 3; i++) stepChase(state, tuning, back, 1 / 60);
    expect(Math.abs(Math.abs(state.yaw) - Math.PI)).toBeLessThan(0.2);
    // Wieder vorwärts: zurück hinter das Fahrzeug.
    for (let i = 0; i < 60 * 4; i++) stepChase(state, tuning, { ...still, u: 5 }, 1 / 60);
    expect(Math.abs(state.yaw)).toBeLessThan(0.2);
  });

  it('die Maus dreht die Kamera um das Fahrzeug, Blick nach oben senkt sie', () => {
    const state = createChase(0, tuning);
    const base = place(state, still);
    const left = place(state, still, { yaw: 1.0, pitch: 0, idle: 0 });
    // Maus nach links: Die Kamera wandert nach rechts (Süden, y negativ) und blickt dann nach links.
    expect(left.y).toBeLessThan(-1);
    const up = place(state, still, { yaw: 0, pitch: 0.5, idle: 0 });
    expect(up.height).toBeLessThan(base.height);
    const down = place(state, still, { yaw: 0, pitch: -0.4, idle: 0 });
    expect(down.height).toBeGreaterThan(base.height);
  });

  it('vor einer Wand wird der Abstand sofort kürzer und danach langsam wieder länger', () => {
    const state = createChase(0, tuning);
    for (let i = 0; i < 60; i++) stepChase(state, tuning, still, 1 / 60);
    const free = state.dist;
    stepChase(state, tuning, still, 1 / 60, 2.6);
    expect(state.dist).toBeLessThan(2.7);
    const near = state.dist;
    for (let i = 0; i < 30; i++) stepChase(state, tuning, still, 1 / 60);
    expect(state.dist).toBeGreaterThan(near);
    expect(state.dist).toBeLessThan(free - 0.3);
    expect(state.dist).toBeGreaterThanOrEqual(tuning.minBack);
  });

  it('Zweiräder: Kamera näher und tiefer als beim Auto', () => {
    const bike = chaseTuning(1.8, true);
    expect(bike.back).toBeLessThan(tuning.back);
    expect(bike.up).toBeLessThan(tuning.up);
    expect(chaseTuning(5.4, false).back).toBeGreaterThan(tuning.back);
    const far = chaseTuning(3.9, false, 'far');
    expect(far.back).toBeGreaterThan(tuning.back);
    expect(far.up).toBeGreaterThan(tuning.up);
  });

  it('Haubenkamera sitzt vor der Mitte des Fahrzeugs', () => {
    const p = hoodPoint(10, 20, Math.PI / 2, 4);
    expect(p.y).toBeGreaterThan(20);
    expect(Math.abs(p.x - 10)).toBeLessThan(1e-9);
  });
});

describe('Stetigkeit: Fahrzeug und Kamera von Bild zu Bild', () => {
  /** Fährt ein Fahrzeug eine Kurvenfahrt mit der Bildzeitfolge `frames` und liefert Kamera- und Fahrzeuglage je Bild. */
  const drive = (model: string, frames: (i: number) => number, seconds: number) => {
    const spec = specForModel(model);
    const t = chaseTuning(spec.length, spec.twoWheeled);
    const sim = createCarSim(createCarState(0, 0, 0, 3));
    const chase = createChase(0, t);
    const pose = { x: 0, y: 0, heading: 0 };
    const rows: {
      time: number;
      cam: { x: number; y: number; h: number; fov: number; yaw: number };
      car: { x: number; y: number };
    }[] = [];
    let time = 0;
    for (let i = 0; time < seconds; i++) {
      const dt = frames(i);
      time += dt;
      // Eingabe hängt nur von der Spielzeit ab (nicht von der Bildzeit).
      const input: DriveInput = {
        ...NO_INPUT,
        throttle: time < 6 ? 1 : 0,
        brake: time > 6.5 ? 1 : 0,
        steer: Math.sin(time * 0.9) > 0.3 ? 1 : Math.sin(time * 0.9) < -0.3 ? -1 : 0,
        handbrake: time > 3 && time < 3.4,
      };
      advanceCar(sim, spec, input, dt);
      carPose(sim, pose);
      const target: ChaseTarget = {
        x: pose.x,
        y: pose.y,
        heading: pose.heading,
        u: sim.state.u,
        v: sim.state.v,
        r: sim.state.r,
        topSpeed: spec.topSpeed,
      };
      stepChase(chase, t, target, dt);
      const c = placeChase(chase, t, target, { yaw: 0, pitch: 0, idle: 0 });
      rows.push({
        time,
        cam: { x: c.x, y: c.y, h: c.height, fov: chase.fov, yaw: chase.yaw },
        car: { x: pose.x, y: pose.y },
      });
    }
    return rows;
  };

  it.each(['klein', 'van', 'bike'])(
    '%s: Kamera und Fahrzeug springen von Bild zu Bild nicht (schwankende Bildzeit)',
    (model) => {
      // Bildzeit schwankt zwischen 8 und 45 ms.
      const rows = drive(model, (i) => 0.008 + ((i * 7) % 13) * 0.003, 9);
      let camJump = 0;
      let carJump = 0;
      let turnJump = 0;
      let fovJump = 0;
      for (let i = 1; i < rows.length; i++) {
        const dt = rows[i].time - rows[i - 1].time;
        const a = rows[i - 1];
        const b = rows[i];
        const car = Math.hypot(b.car.x - a.car.x, b.car.y - a.car.y);
        const cam = Math.hypot(b.cam.x - a.cam.x, b.cam.y - a.cam.y);
        // Kamera bewegt sich höchstens wie das Fahrzeug plus das, was die Schwenkgeschwindigkeit hergibt.
        camJump = Math.max(camJump, cam / dt);
        carJump = Math.max(carJump, car / dt);
        turnJump = Math.max(turnJump, Math.abs(b.cam.yaw - a.cam.yaw) / dt);
        fovJump = Math.max(fovJump, Math.abs(b.cam.fov - a.cam.fov) / dt);
      }
      expect(camJump).toBeLessThan(carJump + 14);
      expect(turnJump).toBeLessThan(3);
      expect(fovJump).toBeLessThan(10);
    },
  );

  it.each(['klein', 'bike'])('%s: bildratenunabhängig: gleiche Spielzeit gibt fast die gleiche Kamera', (model) => {
    const a = drive(model, () => 1 / 60, 8);
    const b = drive(model, (i) => 0.006 + ((i * 5) % 11) * 0.004, 8);
    const at = (rows: ReturnType<typeof drive>, time: number) =>
      rows.reduce((best, row) => (Math.abs(row.time - time) < Math.abs(best.time - time) ? row : best));
    for (const time of [3, 5.5, 7.5]) {
      const x = at(a, time);
      const y = at(b, time);
      // Beide Läufe unterscheiden sich nur darin, wann die Eingabe umschaltet (bis 45 ms bei 20 m/s) und um einen Schritt.
      expect(Math.hypot(x.cam.x - y.cam.x, x.cam.y - y.cam.y)).toBeLessThan(2.6);
    }
  });
});

describe('Kamera und Wände', () => {
  it('die Verfolgerkamera wird vor einer Wand kürzer', () => {
    const walls = new SegmentGrid(12);
    walls.add({ ax: -4, ay: -20, bx: -4, by: 20, ref: -1 });
    const free = clearDistance(walls, { x: 0, y: 0 }, { x: -3, y: 0 });
    expect(free).toBeCloseTo(3, 6);
    const blocked = clearDistance(walls, { x: 0, y: 0 }, { x: -9, y: 0 });
    expect(blocked).toBeLessThan(4);
    expect(blocked).toBeGreaterThan(1.5);
  });
});
