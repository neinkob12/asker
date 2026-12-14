// Fahrrad und E-Roller zum Aufsteigen: Maße (die Fahrzeugdaten haben für sie keine) und welche Möbel der Straße
// (`street.ts`, `plaza.ts`) als aufsteigbare Zweiräder stehen. Sie liegen nicht in den verschmolzenen Möbelkacheln, sondern
// als Instanzen bei den geparkten Autos (`cars.ts`), damit sie weg sind, wenn der Spieler eines nimmt.

import type { FurnitureOptions } from './furniture';

/** Länge, Breite der Kollision und Höhe in Metern. */
export const TWO_WHEELER_SIZE: Readonly<Record<string, { length: number; width: number; height: number }>> = {
  bike: { length: 1.8, width: 0.55, height: 1.1 },
  escooter: { length: 1.2, width: 0.5, height: 1.1 },
};

/** Ist das Modell ein Zweirad? */
export const isTwoWheelerModel = (model: string): boolean => model in TWO_WHEELER_SIZE;

/** Lack, wenn das Möbel keinen mitbringt. */
const DEFAULT_PAINT = 0x2a4a7a;

/**
 * Wird ein Möbel der Straße zum aufsteigbaren Zweirad? Fahrräder und stehende Roller ja; umgefallene Roller und Wracks
 * bleiben Möbel (Dekoration).
 */
export function twoWheelerFor(id: string, options: FurnitureOptions): { model: string; paint: number } | null {
  if (id === 'bike' || id === 'bike2') return { model: 'bike', paint: options.tint ?? DEFAULT_PAINT };
  if (id === 'scooter' && Math.abs(options.rotX ?? 0) < 0.5)
    return { model: 'escooter', paint: options.tint ?? 0x6ab83a };
  return null;
}
