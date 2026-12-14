import { describe, expect, it } from 'vitest';
import { VEHICLE_MODELS, vehicleSteer } from '../world/vehicles';
import { standardDims, type V3 } from './ragdoll';
import {
  crankFromSpin,
  distance,
  GEAR_RATIO,
  NEUTRAL_RIDE,
  RIDE_SPECS,
  type RideInput,
  solveRide,
  vehicleToFigure,
} from './ridePose';

const dims = standardDims();
const input = (patch: Partial<RideInput> = {}): RideInput => ({ ...NEUTRAL_RIDE, ...patch });

describe('Fahrrad', () => {
  const spec = RIDE_SPECS.bike;
  it('hält Hände an den Griffen und Füße auf den Pedalen, über den ganzen Kurbelumlauf', () => {
    for (let i = 0; i < 24; i++) {
      const s = solveRide(spec, dims, input({ crank: (i / 24) * Math.PI * 2 }));
      expect(distance(s.points.haL, s.targets.handL), `Hand L ${i}`).toBeLessThan(0.02);
      expect(distance(s.points.haR, s.targets.handR), `Hand R ${i}`).toBeLessThan(0.02);
      expect(distance(s.points.anL, s.targets.ankleL), `Fuß L ${i}`).toBeLessThan(0.02);
      expect(distance(s.points.anR, s.targets.ankleR), `Fuß R ${i}`).toBeLessThan(0.02);
    }
  });

  it('setzt das Becken auf den Sattel', () => {
    const s = solveRide(spec, dims, input());
    const seat = s.targets.seat as V3;
    const hips = s.points.hipL.map((v, i) => (v + s.points.hipR[i]) / 2);
    expect(Math.abs(hips[0] - seat[0])).toBeLessThan(0.02);
    expect(Math.abs(hips[2] - seat[2])).toBeLessThan(0.02);
    expect(hips[1] - seat[1]).toBeGreaterThan(0.05);
    expect(hips[1] - seat[1]).toBeLessThan(0.14);
  });

  it('streckt Knie und Ellbogen nicht über', () => {
    for (let i = 0; i < 24; i++) {
      const s = solveRide(spec, dims, input({ crank: (i / 24) * Math.PI * 2, steer: i % 2 ? 0.3 : -0.3 }));
      const p = s.points;
      const thigh = distance(p.hipL, p.knL) + distance(p.knL, p.anL);
      expect(distance(p.hipL, p.anL)).toBeLessThan(thigh - 1e-3);
      expect(distance(p.shL, p.haL)).toBeLessThan(distance(p.shL, p.elL) + distance(p.elL, p.haL) - 1e-3);
      // Knie vor der Linie Hüfte-Knöchel (nach vorn gebeugt), Ellbogen hinter der Linie Schulter-Hand.
      const forward = (a: V3, b: V3, c: V3) => b[2] - (a[2] + c[2]) / 2;
      expect(forward(p.hipL, p.knL, p.anL)).toBeGreaterThan(-0.005);
      expect(forward(p.hipR, p.knR, p.anR)).toBeGreaterThan(-0.005);
    }
  });

  it('beugt sich beim Anfahren vor und beim Bremsen zurück', () => {
    const go = solveRide(spec, dims, input({ accel: 1 }));
    const rest = solveRide(spec, dims, input());
    const brake = solveRide(spec, dims, input({ accel: -1 }));
    expect(go.lean).toBeGreaterThan(rest.lean);
    expect(brake.lean).toBeLessThan(rest.lean);
    // Auch dann bleiben die Hände an den Griffen.
    for (const s of [go, brake]) {
      expect(distance(s.points.haL, s.targets.handL)).toBeLessThan(0.02);
      expect(distance(s.points.haR, s.targets.handR)).toBeLessThan(0.02);
    }
  });

  it('dreht die Hände mit dem Lenker und lehnt sich in die Kurve', () => {
    const left = solveRide(spec, dims, input({ steer: 0.4, lean: -0.15 }));
    const straight = solveRide(spec, dims, input());
    // Lenker nach links: die rechte Hand kommt nach vorn (z größer), die linke zurück.
    expect(left.targets.handR[2]).toBeGreaterThan(straight.targets.handR[2]);
    expect(left.targets.handL[2]).toBeLessThan(straight.targets.handL[2]);
    expect(distance(left.points.haL, left.targets.handL)).toBeLessThan(0.02);
    expect(distance(left.points.haR, left.targets.handR)).toBeLessThan(0.02);
    // Neigung nach links (lean < 0): Schulter-Mitte wandert zur linken Seite (x positiv).
    const mid = (p: typeof left.points) => (p.shL[0] + p.shR[0]) / 2;
    expect(mid(left.points)).toBeGreaterThan(mid(straight.points));
  });

  it('stellt im Stand den rechten Fuß auf den Boden', () => {
    const s = solveRide(spec, dims, input({ stand: 1, crank: Math.PI }));
    expect(distance(s.points.anR, s.targets.ankleR)).toBeLessThan(0.02);
    // Sohle auf dem Boden: Knöchel gut 7 cm darüber.
    expect(s.targets.ankleR[1]).toBeLessThan(0.2);
    expect(distance(s.points.haL, s.targets.handL)).toBeLessThan(0.02);
  });

  it('dreht die Kurbel passend zur Strecke', () => {
    const wheelR = 0.34;
    const meters = 2;
    const spin = meters / wheelR;
    const turns = Math.abs(crankFromSpin(spin) - crankFromSpin(0)) / (Math.PI * 2);
    expect(turns).toBeCloseTo(spin / (Math.PI * 2) / GEAR_RATIO, 6);
    // Vorwärts: die Kurbel dreht gegen den Umlaufsinn des Rades (Winkel sinkt).
    expect(crankFromSpin(1)).toBeLessThan(crankFromSpin(0));
  });
});

describe('E-Roller', () => {
  const spec = RIDE_SPECS.escooter;
  it('steht mit beiden Füßen auf dem Brett und hält den Lenker', () => {
    const s = solveRide(spec, dims, input());
    for (const side of ['L', 'R'] as const) {
      expect(distance(s.points[`an${side}`], s.targets[`ankle${side}`]), `Fuß ${side}`).toBeLessThan(0.02);
      expect(distance(s.points[`ha${side}`], s.targets[`hand${side}`]), `Hand ${side}`).toBeLessThan(0.02);
    }
    // Sohle auf der Oberkante des Brettes.
    expect(s.targets.ankleL[1] - 0.078).toBeCloseTo(spec.deck?.top ?? 0, 2);
    // Füße hintereinander: vorderer Fuß weiter vorn.
    expect(s.targets.ballL[2]).toBeGreaterThan(s.targets.ballR[2] + 0.15);
  });

  it('beugt die Knie leicht', () => {
    const s = solveRide(spec, dims, input());
    const p = s.points;
    const stretched = distance(p.hipL, p.knL) + distance(p.knL, p.anL);
    expect(distance(p.hipL, p.anL) / stretched).toBeLessThan(0.97);
    expect(distance(p.hipL, p.anL) / stretched).toBeGreaterThan(0.7);
  });

  it('stößt sich ab: der hintere Fuß verlässt das Brett, berührt den Boden und kommt zurück', () => {
    let touched = 0;
    let lifted = 0;
    for (let i = 0; i <= 40; i++) {
      const s = solveRide(spec, dims, input({ kick: i / 40, kickAmount: 1 }));
      expect(distance(s.points.haL, s.targets.handL)).toBeLessThan(0.03);
      if (s.targets.ballR[1] < 0.03) touched++;
      if (s.targets.ballR[1] > (spec.deck?.top ?? 0) + 0.04) lifted++;
    }
    expect(touched).toBeGreaterThan(3);
    expect(lifted).toBeGreaterThan(3);
    const start = solveRide(spec, dims, input({ kick: 0, kickAmount: 1 }));
    const end = solveRide(spec, dims, input({ kick: 1, kickAmount: 1 }));
    expect(distance(start.targets.ballR, end.targets.ballR)).toBeLessThan(1e-6);
  });

  it('lehnt sich beim Bremsen zurück', () => {
    const brake = solveRide(spec, dims, input({ accel: -1 }));
    const go = solveRide(spec, dims, input({ accel: 1 }));
    expect(brake.lean).toBeLessThan(go.lean);
  });
});

describe('Kontaktpunkte gegen das Modell', () => {
  it('Griffe liegen am Lenker (Gabel) und Sattel an der Oberseite', () => {
    for (const [model, spec] of Object.entries(RIDE_SPECS)) {
      const raw = VEHICLE_MODELS[model];
      expect(raw.forkParts).toBeTruthy();
      const steer = vehicleSteer(model);
      expect(steer?.pivot[0]).toBeCloseTo(spec.steer.pivot[0], 2);
      expect(steer?.pivot[1]).toBeCloseTo(spec.steer.pivot[1], 2);
      expect(Math.abs(spec.grips.l[2])).toBeLessThan((raw.width ?? 0.6) / 2 + 0.01);
      expect(spec.grips.l[1]).toBeLessThan((raw.height ?? 1) + 0.12);
      void vehicleToFigure;
    }
    expect(VEHICLE_MODELS.bike.crank?.x).toBeCloseTo(RIDE_SPECS.bike.crank?.hub[0] ?? 0, 2);
    expect(VEHICLE_MODELS.bike.crank?.y).toBeCloseTo(RIDE_SPECS.bike.crank?.hub[1] ?? 0, 2);
    expect(VEHICLE_MODELS.bike.crank?.length).toBeCloseTo(RIDE_SPECS.bike.crank?.length ?? 0, 2);
  });
});
