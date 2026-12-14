// Der Spieler als Figur auf Rad oder E-Roller (Verfolgerkamera): eine Figur aus dem Code, gebaut beim ersten Aufsteigen.
// Die Haltung rechnet `people/ridePose.ts` aus den Kontaktpunkten des Fahrzeugs (Becken auf dem Sattel, Hände an den
// Griffen, Füße auf Pedalen oder Brett); `people/rideAnimator.ts` bewegt sie (Kurbel, Abstoßen, Lehnen, Fuß am Boden im
// Stand, Auf- und Absteigen).

import type { Scene } from 'three';
import { type Look, lookFor } from '../../core';
import { createFigure } from '../people/figure';
import { createRideAnimator, placeRider, type RideAnimator, type RideKind } from '../people/rideAnimator';
import type { Figure } from '../people/types';

/** Der Fahrer, wie er im Bild steht. */
export interface RiderPlacement {
  x: number;
  y: number;
  heading: number;
  lift: number;
  /** Rollen des Fahrzeugs (nach außen positiv, wie bei `carView`) und Nicken. */
  roll: number;
  pitch: number;
  /** Tempo vorwärts (m/s, rückwärts negativ). */
  speed: number;
  /** Lenkwinkel (links positiv), Drehwinkel des Hinterrades, Gas und Bremse (0 bis 1). */
  steer?: number;
  spin?: number;
  /** Boden unter dem Standfuß über der Fläche unter den Rädern (Meter). */
  footGround?: number;
  throttle?: number;
  brake?: number;
}

export interface RiderView {
  /** Steigt auf (mit kurzer Bewegung; `instant` ohne). */
  show(kind: RideKind, instant?: boolean): void;
  /** Steigt ab (kurze Bewegung, danach unsichtbar) oder verschwindet sofort. */
  hide(instant?: boolean): void;
  place(p: RiderPlacement, dt: number): void;
  /** Ein Bild ohne Fahrzeug: lässt das Absteigen auslaufen. */
  tick(dt: number): void;
  setNight(night: number): void;
  /** Neigung des Rades im Stand (Bogenmaß, rechts positiv); das Fahrzeug neigt sich damit zum Standbein. */
  readonly standLean: number;
  /** Winkel der rechten Kurbel (Bogenmaß). */
  readonly crank: number;
  readonly visible: boolean;
  dispose(): void;
}

const PLAYER_LOOK: Partial<Look> = {
  mask: 'none',
  mouthItem: 'none',
  hat: 'none',
  age: 26,
  feminine: false,
  top: 'hoodie',
};

export function createRiderView(scene: Scene): RiderView {
  let figure: Figure | null = null;
  const animators = new Map<RideKind, RideAnimator>();
  let kind: RideKind = 'bike';
  let shown = false;
  let leaving = false;
  let night = 0;
  let last: RiderPlacement | null = null;
  const animator = (): RideAnimator => {
    let a = animators.get(kind);
    if (!a) {
      a = createRideAnimator(ensure(), kind, { mounted: false });
      animators.set(kind, a);
    }
    return a;
  };
  const ensure = (): Figure => {
    if (figure) return figure;
    figure = createFigure(lookFor('drive:rider', '', PLAYER_LOOK), 'drive:rider', { accessory: 'backpack' });
    figure.object.visible = false;
    figure.setNightLift(night);
    scene.add(figure.object);
    return figure;
  };
  const finishLeaving = (): void => {
    leaving = false;
    shown = false;
    if (figure) figure.object.visible = false;
    for (const a of animators.values()) a.release();
  };
  const step = (p: RiderPlacement, dt: number): void => {
    const f = ensure();
    const a = animator();
    a.update({
      dt,
      speed: p.speed,
      roll: p.roll,
      steer: p.steer ?? 0,
      spin: p.spin,
      throttle: p.throttle,
      brake: p.brake,
      lift: p.lift,
      footGround: p.footGround,
    });
    placeRider(f.object, { x: p.x, y: p.lift, z: -p.y }, p.heading, p.roll, p.pitch, a.offset);
    f.update(dt, 0);
    if (leaving && a.mounted <= 0) finishLeaving();
  };
  return {
    show(next, instant = false) {
      kind = next;
      shown = true;
      leaving = false;
      const f = ensure();
      f.object.visible = true;
      animator().mount(true, instant);
    },
    hide(instant = false) {
      if (!shown) return;
      if (instant || !figure || !last) {
        finishLeaving();
        return;
      }
      leaving = true;
      animator().mount(false);
    },
    place(p, dt) {
      if (!shown) return;
      last = { ...p };
      step(p, dt);
    },
    tick(dt) {
      if (!shown || !leaving || !last) return;
      // Das Fahrzeug steht; der Fahrer steigt noch ab.
      step({ ...last, speed: 0, throttle: 0, brake: 0 }, dt);
    },
    setNight(value) {
      night = value;
      figure?.setNightLift(value);
    },
    get standLean() {
      return shown && !leaving ? (animators.get(kind)?.standLean ?? 0) : 0;
    },
    get crank() {
      return animators.get(kind)?.crank ?? 0;
    },
    get visible() {
      return shown;
    },
    dispose() {
      if (!figure) return;
      scene.remove(figure.object);
      figure.dispose();
      figure = null;
      animators.clear();
    },
  };
}
