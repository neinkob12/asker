import { describe, expect, it } from 'vitest';
import {
  blackout,
  choices,
  clockPlus,
  dazedness,
  downness,
  giveUp,
  hurt,
  isAlive,
  newVitals,
  respawn,
  respawnLoss,
  reviveWithJoint,
  smokeProgress,
  speedFactor,
  stepVitals,
  VITALS,
  type Vitals,
  vision,
  wakeTextAlpha,
} from './vitals';

/** Lässt `seconds` vergehen (in 50-ms-Schritten) und sammelt die Ereignisse. */
function run(v: Vitals, seconds: number): string[] {
  const events: string[] = [];
  for (let t = 0; t < seconds - 1e-9; t += 0.05) events.push(...stepVitals(v, 0.05));
  return events;
}

/** Ein am Boden liegender Spieler mit sichtbarem Auswahlfeld. */
function lying(): Vitals {
  const v = newVitals();
  expect(hurt(v, 1)).toBe(true);
  run(v, VITALS.choiceDelay + 0.1);
  return v;
}

describe('Lebensanzeige', () => {
  it('Treffer ziehen ab, danach erholt sie sich erst nach der Pause', () => {
    const v = newVitals();
    expect(hurt(v, 0.2)).toBe(false);
    expect(v.health).toBeCloseTo(0.8);
    run(v, VITALS.regenDelay - 0.5);
    expect(v.health).toBeCloseTo(0.8);
    run(v, 10);
    expect(v.health).toBeGreaterThan(0.8);
    run(v, 100);
    expect(v.health).toBe(1);
  });

  it('der rote Rand klingt ab', () => {
    const v = newVitals();
    hurt(v, 0.2);
    expect(v.flash).toBeGreaterThan(0.5);
    run(v, 3);
    expect(v.flash).toBe(0);
  });

  it('bei 0 geht der Spieler zu Boden und steht nicht von selbst wieder auf', () => {
    const v = newVitals();
    expect(hurt(v, 0.6)).toBe(false);
    expect(hurt(v, 0.6)).toBe(true);
    expect(v.phase).toBe('down');
    expect(isAlive(v)).toBe(false);
    // weitere Treffer am Boden zählen nicht
    expect(hurt(v, 0.5)).toBe(false);
    expect(v.health).toBe(0);
    // eine Weile liegen: die Gesundheit bleibt 0, er bleibt unten
    run(v, VITALS.downTimeout - 2);
    expect(v.phase).toBe('down');
    expect(v.health).toBe(0);
    expect(downness(v)).toBe(1);
  });
});

describe('Am Boden', () => {
  it('das Auswahlfeld erscheint erst, wenn die Kamera unten ist; vorher geht keine Wahl', () => {
    const v = newVitals();
    hurt(v, 1);
    expect(choices(v).visible).toBe(false);
    expect(reviveWithJoint(v)).toBe(false);
    expect(giveUp(v)).toBe(false);
    run(v, VITALS.choiceDelay + 0.05);
    expect(choices(v)).toMatchObject({ visible: true, canJoint: true, joints: VITALS.startJoints });
  });

  it('Bild verblasst und Kamera sackt weich (stetig, ohne Sprung)', () => {
    const v = newVitals();
    hurt(v, 1);
    let lastDown = 0;
    let lastVision = 0;
    for (let t = 0; t < 2; t += 0.016) {
      stepVitals(v, 0.016);
      expect(downness(v) - lastDown).toBeLessThan(0.08);
      expect(vision(v) - lastVision).toBeLessThan(0.08);
      lastDown = downness(v);
      lastVision = vision(v);
    }
    expect(lastDown).toBe(1);
    expect(lastVision).toBe(1);
  });

  it('die Restzeit bis zum Aufgeben zählt herunter', () => {
    const v = lying();
    expect(choices(v).remaining).toBeCloseTo(VITALS.downTimeout - VITALS.choiceDelay - 0.1, 0);
  });
});

describe('Joint rauchen', () => {
  it('nur mit Vorrat; ein Joint weniger, Gesundheit nur zum Teil zurück, danach benommen', () => {
    const v = lying();
    expect(reviveWithJoint(v)).toBe(true);
    expect(v.joints).toBe(VITALS.startJoints - 1);
    expect(v.phase).toBe('smoking');
    expect(v.health).toBe(0);
    expect(smokeProgress(v)).toBe(0);
    const events = run(v, VITALS.smokeSeconds + VITALS.riseSeconds + 0.2);
    expect(events).toEqual(['revived', 'stood']);
    expect(v.phase).toBe('alive');
    expect(v.health).toBeCloseTo(VITALS.jointHealth, 1);
    expect(v.dazed).toBeGreaterThan(VITALS.dazedSeconds - 0.5);
    expect(speedFactor(v)).toBeLessThan(0.8);
    // Die Benommenheit klingt ab.
    run(v, VITALS.dazedSeconds + 0.1);
    expect(dazedness(v)).toBe(0);
    expect(speedFactor(v)).toBe(1);
  });

  it('ohne Joint geht es nicht, der Vorrat bleibt bei 0', () => {
    const v = newVitals();
    v.joints = 0;
    hurt(v, 1);
    run(v, 2);
    expect(choices(v).canJoint).toBe(false);
    expect(reviveWithJoint(v)).toBe(false);
    expect(v.joints).toBe(0);
    expect(v.phase).toBe('down');
  });

  it('der zweite Joint geht auch, der dritte nicht', () => {
    const v = lying();
    reviveWithJoint(v);
    run(v, VITALS.smokeSeconds + VITALS.riseSeconds + 0.1);
    hurt(v, 1);
    run(v, VITALS.choiceDelay + 0.1);
    expect(reviveWithJoint(v)).toBe(true);
    expect(v.joints).toBe(0);
    run(v, VITALS.smokeSeconds + VITALS.riseSeconds + 0.1);
    hurt(v, 1);
    run(v, VITALS.choiceDelay + 0.1);
    expect(reviveWithJoint(v)).toBe(false);
  });

  it('Kamera und Bild kommen stetig zurück, bis der Spieler steht', () => {
    const v = lying();
    reviveWithJoint(v);
    let last = downness(v);
    let lastVision = vision(v);
    for (let t = 0; t < VITALS.smokeSeconds + VITALS.riseSeconds + 0.1; t += 0.016) {
      stepVitals(v, 0.016);
      expect(Math.abs(downness(v) - last)).toBeLessThan(0.05);
      expect(Math.abs(vision(v) - lastVision)).toBeLessThan(0.05);
      last = downness(v);
      lastVision = vision(v);
    }
    expect(last).toBe(0);
    expect(lastVision).toBe(0);
  });

  it('keine Aktion während des Rauchens: weder zweiter Joint noch Aufgeben', () => {
    const v = lying();
    reviveWithJoint(v);
    run(v, 0.5);
    expect(reviveWithJoint(v)).toBe(false);
    expect(giveUp(v)).toBe(false);
    expect(v.joints).toBe(VITALS.startJoints - 1);
    expect(smokeProgress(v)).toBeGreaterThan(0);
  });
});

describe('Aufgeben und Aufwachen', () => {
  it('Geldabzug: ein Anteil vom Schwarzgeld, mindestens ein fester Betrag, nie unter 0', () => {
    expect(respawnLoss(1250)).toBe(375);
    expect(respawnLoss(200)).toBe(VITALS.loseMin);
    expect(respawnLoss(60)).toBe(60);
    expect(respawnLoss(0)).toBe(0);
    expect(respawnLoss(-5)).toBe(0);
    expect(respawnLoss(Number.NaN)).toBe(0);
    expect(respawnLoss(1e6)).toBe(Math.round(1e6 * VITALS.loseShare));
  });

  it('respawn: volle Gesundheit, weniger Schwarzgeld, sauberes Geld bleibt, Zeit vergeht', () => {
    const v = newVitals();
    v.health = 0;
    v.clean = 320;
    v.dirty = 1250;
    expect(respawn(v)).toBe(375);
    expect(v).toMatchObject({ health: 1, clean: 320, dirty: 875, lost: 375, awayMinutes: VITALS.respawnMinutes });
  });

  it('Aufgeben per Taste: Blende, Umzug in der Schwarzphase, Aufwachen', () => {
    const v = lying();
    expect(giveUp(v)).toBe(true);
    expect(v.phase).toBe('fading');
    const events = run(v, VITALS.fadeOutSeconds + VITALS.blackSeconds + VITALS.wakeSeconds + 0.2);
    expect(events).toEqual(['respawn', 'awake']);
    expect(v.phase).toBe('alive');
    expect(v.health).toBe(1);
    expect(v.dirty).toBe(VITALS.startDirty - 375);
    expect(v.clean).toBe(VITALS.startClean);
    expect(v.joints).toBe(VITALS.startJoints);
    expect(blackout(v)).toBe(0);
    expect(vision(v)).toBe(0);
    expect(downness(v)).toBe(0);
  });

  it('Aufgeben ohne Joint geht auch (der Spieler bestätigt)', () => {
    const v = newVitals();
    v.joints = 0;
    hurt(v, 1);
    run(v, 2);
    expect(giveUp(v)).toBe(true);
  });

  it('ohne Entscheidung gibt er nach der Frist von selbst auf', () => {
    const v = newVitals();
    hurt(v, 1);
    const events = run(v, VITALS.downTimeout + 0.2);
    expect(events).toContain('gave-up');
    expect(v.phase === 'fading' || v.phase === 'black').toBe(true);
    run(v, VITALS.fadeOutSeconds + 0.2);
    expect(v.dirty).toBe(VITALS.startDirty - 375);
  });

  it('die Schwarzblende ist stetig, in der Schwarzphase steht die Zeile da', () => {
    const v = lying();
    giveUp(v);
    let last = 0;
    let text = 0;
    let sawFull = false;
    for (let t = 0; t < VITALS.fadeOutSeconds + VITALS.blackSeconds + VITALS.wakeSeconds; t += 0.016) {
      stepVitals(v, 0.016);
      expect(Math.abs(blackout(v) - last)).toBeLessThan(0.06);
      last = blackout(v);
      text = Math.max(text, wakeTextAlpha(v));
      if (blackout(v) === 1) sawFull = true;
    }
    expect(sawFull).toBe(true);
    expect(text).toBe(1);
  });

  it('Verlust steht für die Anzeige bereit und wird bei einem zweiten Tod vom Rest gerechnet', () => {
    const v = lying();
    giveUp(v);
    run(v, VITALS.fadeOutSeconds + VITALS.blackSeconds + VITALS.wakeSeconds + 0.1);
    expect(v.lost).toBe(375);
    hurt(v, 1);
    run(v, VITALS.choiceDelay + 0.1);
    giveUp(v);
    run(v, VITALS.fadeOutSeconds + 0.1);
    expect(v.lost).toBe(respawnLoss(VITALS.startDirty - 375));
    expect(v.dirty).toBe(VITALS.startDirty - 375 - v.lost);
  });
});

describe('Uhr', () => {
  it('Spielzeit rund um Mitternacht', () => {
    expect(clockPlus('23:47', 360)).toBe('05:47');
    expect(clockPlus('13:20', 360)).toBe('19:20');
    expect(clockPlus('00:05', -10)).toBe('23:55');
  });
});
