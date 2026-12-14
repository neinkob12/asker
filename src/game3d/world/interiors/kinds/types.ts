// Gemeinsame Form der Ladenarten: Jede Art baut ihren Raum in einen RoomBuilder und nennt die Leute darin.

import type { Look } from '../../../../core';
import type { Mood } from '../../../people/paintFace';
import type { RoomBuilder } from '../kit';
import type { InteriorPlan } from '../plan';

export interface PersonSpec {
  /** Muss zu einem `rb.spot(role, …)` der Art passen. */
  role: string;
  name: string;
  look: Partial<Look>;
  mood: Mood;
  /** Hinweis in der Anzeige: „Hallo sagen“ und wie die Person heißt. */
  prompt: string;
}

export interface RoomKind {
  build(rb: RoomBuilder, plan: InteriorPlan, rng: () => number): void;
  people: readonly PersonSpec[];
}
