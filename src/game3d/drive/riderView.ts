// Der Spieler als Figur auf Rad oder E-Roller (Verfolgerkamera): eine Figur aus dem Code, gebaut beim ersten Aufsteigen.
// Haltung und Lage wie bei den Fahrern im Verkehr (`life/trafficView.ts`): Sie sitzt etwas hinter der Mitte, beugt sich
// auf dem Rad nach vorn, lehnt sich mit dem Fahrzeug in die Kurve und tritt beim Fahren (Gehtempo der Figur).

import type { Scene } from 'three';
import { type Look, lookFor } from '../../core';
import { createFigure } from '../people/figure';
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
  /** Tempo (m/s). */
  speed: number;
}

export interface RiderView {
  show(kind: 'bike' | 'escooter'): void;
  hide(): void;
  place(p: RiderPlacement, dt: number): void;
  setNight(night: number): void;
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
  let kind: 'bike' | 'escooter' = 'bike';
  let shown = false;
  let night = 0;
  const ensure = (): Figure => {
    if (figure) return figure;
    figure = createFigure(lookFor('drive:rider', '', PLAYER_LOOK), 'drive:rider', { accessory: 'backpack' });
    figure.object.rotation.order = 'YXZ';
    figure.object.visible = false;
    figure.setNightLift(night);
    scene.add(figure.object);
    return figure;
  };
  return {
    show(next) {
      kind = next;
      shown = true;
      ensure().object.visible = true;
    },
    hide() {
      shown = false;
      if (figure) figure.object.visible = false;
    },
    place(p, dt) {
      if (!shown) return;
      const f = ensure();
      const bike = kind === 'bike';
      const hx = Math.cos(p.heading);
      const hy = Math.sin(p.heading);
      const back = bike ? -0.12 : -0.05;
      f.object.position.set(p.x + hx * back, p.lift + (bike ? 0.3 : 0.17), -(p.y + hy * back));
      f.object.rotation.set((bike ? 0.28 : 0.06) + p.pitch, Math.atan2(hx, -hy), -p.roll);
      f.update(dt, bike && p.speed > 0.5 ? 0.95 : 0);
    },
    setNight(value) {
      night = value;
      figure?.setNightLift(value);
    },
    get visible() {
      return shown;
    },
    dispose() {
      if (!figure) return;
      scene.remove(figure.object);
      figure.dispose();
      figure = null;
    },
  };
}
