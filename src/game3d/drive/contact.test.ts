import { describe, expect, it } from 'vitest';
import { type GroundFn, wheelBottom } from './contact';
import { advanceCar, bodyPose, createCarSim, createCarState, DRIVE_STEP, NO_INPUT, specForModel } from './model';

const CURB = 0.14;
/** Gehweg ab x = 12 (Stufe von 14 cm), wie `kiez.groundAt`. */
const curb: GroundFn = (x) => (x > 12 ? CURB : 0);

describe('Radunterkante (contact.ts)', () => {
  it('liegt auf ebenem Boden auf dem Boden', () => {
    expect(wheelBottom(() => 0.2, 3, 4, 1, 0.3)).toBeCloseTo(0.2, 6);
  });

  it('steigt vor einer Kante auf dem Bogen des Rades, nie über die Kante', () => {
    const r = 0.11;
    let last = 0;
    for (let x = 12 - r - 0.05; x <= 12 + r + 0.05; x += 0.01) {
      const b = wheelBottom(curb, x, 0, 0, r);
      expect(b).toBeGreaterThanOrEqual(last - 1e-9);
      expect(b).toBeLessThanOrEqual(CURB + 1e-9);
      last = b;
    }
    // Die Achse steht noch auf der Straße, das Rad ruht schon auf der Kante.
    expect(wheelBottom(curb, 12 - 0.05, 0, 0, r)).toBeGreaterThan(0.05);
    expect(wheelBottom(curb, 12 + r + 0.01, 0, 0, r)).toBeCloseTo(CURB, 6);
    expect(wheelBottom(curb, 12 - r - 0.02, 0, 0, r)).toBeCloseTo(0, 6);
  });
});

describe('Zweirad am Bordstein', () => {
  it.each(['bike', 'escooter'])('%s: beide Räder stehen immer auf dem Boden (±1 cm)', (model) => {
    const spec = specForModel(model);
    const sim = createCarSim(createCarState(5, 0, 0, 0), 0);
    const half = spec.wheelbase / 2;
    let worst = 0;
    let climbed = false;
    for (let t = 0; t < 4; t += DRIVE_STEP) {
      advanceCar(sim, spec, { ...NO_INPUT, throttle: 1 }, DRIVE_STEP, undefined, curb);
      const s = sim.state;
      const z = sim.body.z;
      const pitch = sim.body.pitch;
      // Unterkante des vorderen und hinteren Rades im Bild: Fahrzeug auf z, geneigt um das Nicken.
      const front = z + Math.sin(pitch) * half;
      const rear = z - Math.sin(pitch) * half;
      const wantFront = wheelBottom(curb, s.x + half, s.y, 0, spec.wheelRadius);
      const wantRear = wheelBottom(curb, s.x - half, s.y, 0, spec.wheelRadius);
      worst = Math.max(worst, Math.abs(front - wantFront), Math.abs(rear - wantRear));
      if (sim.body.z > 0.05) climbed = true;
    }
    expect(climbed).toBe(true);
    // Die Neigung ist der Winkel zwischen den Rädern: Höhenunterschied über den Radstand (atan statt sin: weniger als 1 cm).
    expect(worst).toBeLessThan(0.01);
    expect(bodyPose(sim).lift).toBeCloseTo(sim.body.z, 6);
  });
});
