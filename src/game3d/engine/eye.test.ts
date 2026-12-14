import { describe, expect, it } from 'vitest';
import { SegmentGrid } from '../world/geo';
import {
  advance,
  type BodyInput,
  type BodyWorld,
  createBody,
  EYE,
  FALL_DAMAGE_SPEED,
  fallDamage,
  JUMP_HEIGHT,
  landingKeep,
} from './body';
import { DynamicColliders } from './colliders';
import { createEye, DIP_MAX, DIP_MIN, eyeOffset, eyePitch, LAND_GAIN, landingDepth, stepEye } from './eye';

const GROUND = 0.12;
const IDLE: BodyInput = { forward: 0, strafe: 0, yaw: 0, run: false, jumpPressed: false, jumpHeld: false };

interface Row {
  t: number;
  /** Höhe der Kamera in der Szene. */
  height: number;
  /** Höhe der Kamera über den Füßen minus Augenhöhe (das Eigene des Auges). */
  offset: number;
  pitch: number;
  foot: number;
  grounded: boolean;
  speed: number;
  landed: number;
}

interface Scenario {
  groundAt?: (x: number, y: number) => number;
  solids?: DynamicColliders;
  /** Startpunkt (y) und Starthöhe der Füße. */
  start?: { y: number; foot: number };
  forward?: number;
  run?: boolean;
  /** Wann die Leertaste gedrückt und wie lange gehalten wird (Sekunden); null = kein Sprung. */
  jump?: { at: number; hold: number } | null;
  seconds: number;
}

/** Spielt eine Szene mit dem Körper und dem Auge bei fester Bildrate, wie `player.update` es tut. */
function play(scenario: Scenario, hz: number): Row[] {
  const groundAt = scenario.groundAt ?? (() => GROUND);
  const world: BodyWorld = { collision: new SegmentGrid(12), solids: scenario.solids, groundAt, half: 400 };
  const start = scenario.start ?? { y: 0, foot: GROUND };
  const body = createBody(0, start.y, start.foot);
  const eye = createEye(body.foot, body.jumps);
  const rows: Row[] = [];
  const dt = 1 / hz;
  const frames = Math.round(scenario.seconds * hz);
  for (let i = 0; i < frames; i++) {
    const t = i * dt;
    const jump = scenario.jump;
    const pressed = !!jump && t <= jump.at && t + dt > jump.at;
    const held = !!jump && t + dt > jump.at && t < jump.at + jump.hold;
    advance(
      body,
      { ...IDLE, forward: scenario.forward ?? 0, run: scenario.run ?? false, jumpPressed: pressed, jumpHeld: held },
      world,
      dt,
    );
    stepEye(
      eye,
      { grounded: body.grounded, foot: body.foot, speed: body.speed, landed: body.landed, jumps: body.jumps },
      dt,
    );
    const offset = eyeOffset(eye);
    rows.push({
      t,
      height: body.foot + EYE + offset,
      offset,
      pitch: eyePitch(eye),
      foot: body.foot,
      grounded: body.grounded,
      speed: body.speed,
      landed: body.landed,
    });
  }
  return rows;
}

/** Größter Sprung des Auges zwischen zwei Bildern, gegen die Füße gerechnet (was die Füße tun, ist Physik). */
function maxEyeStep(rows: Row[]): number {
  let max = 0;
  for (let i = 1; i < rows.length; i++) {
    const step = Math.abs(rows[i].offset - rows[i - 1].offset);
    if (step > max) max = step;
    if (process.env.EYE_DEBUG && step > 0.015)
      console.log(i, rows[i].t.toFixed(3), step.toFixed(4), rows[i].grounded, rows[i].landed);
  }
  return max;
}

/** Größter Sprung der Kamera in der Szene nach dem Aufsetzen (ab dem Bild nach der Landung). */
function maxHeightStepAfterLanding(rows: Row[]): number {
  const first = rows.findIndex((row) => row.landed > 0);
  let max = 0;
  for (let i = first + 1; i < rows.length; i++) max = Math.max(max, Math.abs(rows[i].height - rows[i - 1].height));
  return max;
}

const RATES = [60, 144];
const JUMP = { at: 0.1, hold: 0.5 };
/** Im Laufen: erst Tempo aufnehmen, dann springen. */
const RUN_JUMP = { at: 1.2, hold: 0.5 };

describe('Landung: stetige Kamera', () => {
  for (const hz of RATES) {
    it(`Sprung aus dem Stand bei ${hz} Hz: kein Sprung des Auges über 2 cm, keine Stufe nach dem Aufsetzen`, () => {
      const rows = play({ jump: JUMP, seconds: 1.6 }, hz);
      expect(rows.some((row) => row.landed > 0)).toBe(true);
      expect(maxEyeStep(rows)).toBeLessThan(0.02);
      expect(maxHeightStepAfterLanding(rows)).toBeLessThan(0.02);
    });

    it(`Sprung im Rennen bei ${hz} Hz`, () => {
      const rows = play({ jump: RUN_JUMP, forward: 1, run: true, seconds: 3 }, hz);
      expect(maxEyeStep(rows)).toBeLessThan(0.02);
      expect(maxHeightStepAfterLanding(rows)).toBeLessThan(0.02);
    });

    it(`von einer Bank herunter bei ${hz} Hz`, () => {
      const solids = new DynamicColliders();
      solids.addBox(0, 0, 0, 3, 3, { top: GROUND + 0.45 });
      const rows = play({ solids, start: { y: 0, foot: GROUND + 0.45 }, forward: 1, seconds: 2 }, hz);
      expect(maxEyeStep(rows)).toBeLessThan(0.02);
    });

    it(`Fall aus 1,2 m bei ${hz} Hz: Tiefe unter 10 cm, Bild stetig`, () => {
      const solids = new DynamicColliders();
      solids.addBox(0, 0, 0, 3, 3, { top: GROUND + 1.2 });
      const rows = play({ solids, start: { y: 0, foot: GROUND + 1.2 }, forward: 1, seconds: 2 }, hz);
      expect(rows.some((row) => row.landed > 8)).toBe(true);
      const dips = rows.map((row) => -row.offset);
      expect(Math.max(...dips)).toBeLessThanOrEqual(DIP_MAX + 0.01);
      expect(Math.max(...dips)).toBeGreaterThan(0.05);
    });

    it(`Bordstein hinauf (15 cm) bei ${hz} Hz: Auge gleitet ohne Zucken`, () => {
      // Der Gehweg beginnt bei y = 2: Wer dort hinaufläuft, steigt 15 cm.
      const groundAt = (_x: number, y: number) => (y < 2 ? GROUND : GROUND + 0.15);
      const rows = play({ groundAt, forward: 1, seconds: 1.6 }, hz);
      expect(rows.at(-1)?.foot).toBeCloseTo(GROUND + 0.15, 3);
      // Die Füße springen um 15 cm, die Kamera nicht: Sie gleitet nach (Kamerahöhe, nicht Augenversatz).
      let step = 0;
      for (let i = 1; i < rows.length; i++) step = Math.max(step, Math.abs(rows[i].height - rows[i - 1].height));
      expect(step).toBeLessThan(0.02);
      // Am Ende ist das Auge wieder auf voller Augenhöhe (bis auf das Kopfwippen beim Gehen).
      expect(Math.abs(rows.at(-1)?.offset ?? 1)).toBeLessThan(0.03);
    });

    it(`auf eine Bank springen bei ${hz} Hz`, () => {
      const solids = new DynamicColliders();
      solids.addBox(0, 2.6, 0, 1.5, 0.8, { top: GROUND + 0.45 });
      const rows = play({ solids, forward: 1, jump: { at: 0.7, hold: 0.5 }, seconds: 2.4 }, hz);
      expect(Math.max(...rows.map((row) => row.foot))).toBeGreaterThan(GROUND + 0.4);
      expect(maxEyeStep(rows)).toBeLessThan(0.02);
      // Er steht auf der Bank (Füße oben, am Boden) und geht an der anderen Seite wieder hinunter.
      expect(rows.some((row) => row.grounded && Math.abs(row.foot - (GROUND + 0.45)) < 1e-3)).toBe(true);
    });
  }

  it('die Feder kehrt ohne Nachschwingen zurück, in unter 0,25 s nach dem Tiefpunkt', () => {
    const rows = play({ jump: JUMP, seconds: 1.8 }, 144);
    const landing = rows.findIndex((row) => row.landed > 0);
    const after = rows.slice(landing);
    const dips = after.map((row) => -row.offset);
    const peak = Math.max(...dips);
    const peakAt = dips.indexOf(peak);
    // kein Überschwingen über die Ruhelage hinaus (Auge höher als normal)
    expect(Math.min(...dips)).toBeGreaterThan(-0.002);
    // nach dem Tiefpunkt nur noch aufwärts: die Tiefe nimmt nie wieder zu
    for (let i = peakAt + 1; i < dips.length; i++) expect(dips[i]).toBeLessThanOrEqual(dips[i - 1] + 1e-6);
    // zurück in 0,25 s: dann weniger als 6 % der Tiefe
    const back = after.find((row, i) => i > peakAt && row.t - after[peakAt].t >= 0.25);
    expect(back).toBeDefined();
    expect(-(back?.offset ?? 1)).toBeLessThan(peak * 0.06);
  });

  it('bei 60 und 144 Hz fast dieselbe Kurve (Tiefe und Zeitpunkt)', () => {
    const peaks = RATES.map((hz) => {
      const rows = play({ jump: JUMP, seconds: 1.6 }, hz);
      const landing = rows.findIndex((row) => row.landed > 0);
      const dips = rows.slice(landing).map((row) => -row.offset);
      const peak = Math.max(...dips);
      return { peak, at: rows[landing + dips.indexOf(peak)].t - rows[landing].t };
    });
    expect(Math.abs(peaks[0].peak - peaks[1].peak)).toBeLessThan(0.006);
    expect(Math.abs(peaks[0].at - peaks[1].at)).toBeLessThan(0.03);
  });

  it('ein normaler Sprung federt 3 bis 10 cm ein, die Tiefe wächst mit der Fallgeschwindigkeit', () => {
    const rows = play({ jump: JUMP, seconds: 1.6 }, 144);
    const landing = rows.findIndex((row) => row.landed > 0);
    const peak = Math.max(...rows.slice(landing).map((row) => -row.offset));
    expect(peak).toBeGreaterThan(DIP_MIN * 0.9);
    expect(peak).toBeLessThan(DIP_MAX);
    expect(landingDepth(4)).toBeLessThan(landingDepth(7));
    expect(landingDepth(7)).toBeLessThan(landingDepth(12));
    expect(landingDepth(30)).toBeLessThanOrEqual(DIP_MAX);
    expect(landingDepth(1)).toBe(0);
    // Die Spitze der Feder liegt bei der gewollten Tiefe: so ist LAND_GAIN gerechnet.
    expect(Math.abs(peak - landingDepth(rows[landing].landed))).toBeLessThan(0.006);
    expect(LAND_GAIN).toBeGreaterThan(0.3);
  });

  it('die Kamera nickt bei der Landung leicht nach vorn und kommt zurück', () => {
    const rows = play({ jump: JUMP, seconds: 1.6 }, 144);
    const landing = rows.findIndex((row) => row.landed > 0);
    const pitches = rows.slice(landing).map((row) => row.pitch);
    expect(Math.min(...pitches)).toBeLessThan(-0.012);
    expect(Math.min(...pitches)).toBeGreaterThan(-0.05);
    expect(Math.abs(pitches.at(-1) ?? 1)).toBeLessThan(0.001);
  });

  it('das Kopfwippen setzt nach der Landung weich wieder ein', () => {
    const rows = play({ jump: RUN_JUMP, forward: 1, seconds: 3.5 }, 144);
    const landing = rows.findIndex((row) => row.landed > 0);
    // Die ersten 30 ms nach dem Aufsetzen gibt es kein Wippen, und das Auge springt nie.
    expect(maxEyeStep(rows.slice(landing - 1))).toBeLessThan(0.02);
    expect(rows.slice(landing + 1, landing + 5).every((row) => Math.abs(row.offset) < 0.06)).toBe(true);
  });
});

describe('Sprung und Tempo', () => {
  it('die Sprunghöhe bleibt bei knapp einem Meter', () => {
    const rows = play({ jump: JUMP, seconds: 1.6 }, 144);
    const apex = Math.max(...rows.map((row) => row.foot)) - GROUND;
    expect(apex).toBeGreaterThan(JUMP_HEIGHT - 0.04);
    expect(apex).toBeLessThan(JUMP_HEIGHT + 0.04);
  });

  it('das waagerechte Tempo bleibt bei der Landung erhalten (kein Abstoppen)', () => {
    const rows = play({ jump: RUN_JUMP, forward: 1, run: true, seconds: 3 }, 144);
    const landing = rows.findIndex((row) => row.landed > 0);
    const before = rows[landing - 1].speed;
    const after = rows[landing + 6].speed;
    expect(before).toBeGreaterThan(4);
    expect(after).toBeGreaterThan(before * 0.95);
  });

  it('nur ein hoher Fall bremst und tut weh', () => {
    expect(landingKeep(7.5)).toBe(1);
    expect(landingKeep(13)).toBeLessThan(0.7);
    expect(landingKeep(40)).toBeGreaterThanOrEqual(0.45);
    expect(fallDamage(7.5)).toBe(0);
    expect(fallDamage(FALL_DAMAGE_SPEED)).toBe(0);
    expect(fallDamage(FALL_DAMAGE_SPEED + 3)).toBeGreaterThan(0.1);
    expect(fallDamage(99)).toBeLessThanOrEqual(1);
  });

  it('ein Fall aus über 2,5 m verletzt, einer aus 1,2 m nicht', () => {
    const fall = (height: number) => {
      const solids = new DynamicColliders();
      solids.addBox(0, 0, 0, 3, 3, { top: GROUND + height });
      const rows = play({ solids, start: { y: 0, foot: GROUND + height }, forward: 1, seconds: 3 }, 144);
      return Math.max(...rows.map((row) => row.landed));
    };
    expect(fallDamage(fall(1.2))).toBe(0);
    expect(fallDamage(fall(3))).toBeGreaterThan(0);
  });
});

// Vorher/nachher: die alte Landung als Formel (Stufe beim Aufsetzen, Abklingen mit exp(-9 t)) gegen die neue Feder.
describe('Vorher und nachher', () => {
  const legacyStep = (impact: number): { dip: number; pitch: number } => {
    const hard = Math.min(1, Math.max(0, impact - 1) / 6);
    return { dip: Math.min(0.16, 0.02 + hard * 0.12), pitch: 0.012 + hard * 0.05 };
  };
  it('die alte Landung war eine Stufe von rund 10 cm in einem Bild, die neue höchstens 2 cm', () => {
    for (const hz of RATES) {
      const rows = play({ jump: JUMP, seconds: 1.6 }, hz);
      const landing = rows.findIndex((row) => row.landed > 0);
      const old = legacyStep(rows[landing].landed);
      const newStep = maxEyeStep(rows);
      if (process.env.EYE_LOG)
        console.log(
          `${hz} Hz: Aufprall ${rows[landing].landed.toFixed(1)} m/s, alt: Stufe ${(old.dip * 100).toFixed(1)} cm und ${old.pitch.toFixed(3)} rad in einem Bild; neu: größter Schritt ${(newStep * 100).toFixed(2)} cm, Tiefe ${(Math.max(...rows.slice(landing).map((r) => -r.offset)) * 100).toFixed(1)} cm`,
        );
      expect(old.dip).toBeGreaterThan(0.08);
      expect(newStep).toBeLessThan(old.dip / 4);
    }
  });
});
