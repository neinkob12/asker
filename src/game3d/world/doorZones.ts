// Türzonen der begehbaren Läden: Vor jeder Tür bleibt ein Streifen frei, in dem nichts steht, nichts wächst und kein
// Auto parkt (Regel der Platzierung, keine Einzelfälle): Tische, Schirme, Zeitungsständer, Bänke, Laternen, Bäume,
// Kübel, Fahrradbügel und geparkte Autos halten Abstand. So kommt man vom Gehweg ohne Umweg durch die Tür.
// Reine Rechnung ohne three.js (getestet in doorZones.test.ts).

import { DOOR_CLEAR, type InteriorPlan } from './interiors/plan';

/** Länge des freien Streifens vor der Fassade (Meter): Platz für den Anlauf, die Tür öffnet nach innen. */
export const DOOR_APPROACH = 2.6;
/** Der Streifen reicht ein Stück hinter die Fassadenebene (Schwelle). */
const BEHIND = 0.2;

export interface DoorZone {
  /** Mitte der Tür auf der Fassade (Daten-Koordinaten). */
  x: number;
  y: number;
  /** Richtung nach außen (zur Straße) und Richtung längs der Fassade. */
  nx: number;
  ny: number;
  tx: number;
  ty: number;
  /** Halbe lichte Breite der Tür. */
  half: number;
}

export class DoorZones {
  readonly zones: DoorZone[];

  constructor(plans: readonly InteriorPlan[]) {
    this.zones = plans.map((plan) => ({
      x: plan.ox + plan.tx * plan.doorU,
      y: plan.oy + plan.ty * plan.doorU,
      nx: plan.nx,
      ny: plan.ny,
      tx: plan.tx,
      ty: plan.ty,
      half: DOOR_CLEAR / 2,
    }));
  }

  /** Liegt der Punkt (mit Abstand `margin` zum Rand) im freien Streifen vor einer Tür? */
  blocked(x: number, y: number, margin = 0): boolean {
    for (const zone of this.zones) {
      const dx = x - zone.x;
      const dy = y - zone.y;
      // Weit weg: gleich weiter.
      if (Math.abs(dx) > DOOR_APPROACH + margin + 2 || Math.abs(dy) > DOOR_APPROACH + margin + 2) continue;
      const along = dx * zone.tx + dy * zone.ty;
      const out = dx * zone.nx + dy * zone.ny;
      if (Math.abs(along) < zone.half + margin && out > -BEHIND - margin && out < DOOR_APPROACH + margin) return true;
    }
    return false;
  }

  /** Schneidet die Strecke den freien Streifen (mit Abstand `margin`)? Abgetastet alle 10 cm. */
  crosses(ax: number, ay: number, bx: number, by: number, margin = 0): boolean {
    const length = Math.hypot(bx - ax, by - ay);
    const steps = Math.max(1, Math.ceil(length / 0.1));
    for (let i = 0; i <= steps; i++) {
      const f = i / steps;
      if (this.blocked(ax + (bx - ax) * f, ay + (by - ay) * f, margin)) return true;
    }
    return false;
  }
}
