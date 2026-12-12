// Wetter im Labor: Es regnet nur manchmal, nicht immer. Der Plan ist eine feste Folge aus Trocken- und Regenzeiten, aus
// einem Schlüssel gewürfelt (gleiche Nummer, gleiches Wetter) und reine Rechnung ohne Browser.

import { keyedRandom } from '../../core';

/** Wie lange es trocken bleibt und wie lange es regnet (Sekunden von bis). */
export const DRY_SECONDS = [150, 330] as const;
export const RAIN_SECONDS = [45, 120] as const;

export interface WeatherSpell {
  /** Beginn in Sekunden seit Start. */
  from: number;
  to: number;
  rain: boolean;
}

/** Die ersten `count` Abschnitte des Plans: Es beginnt trocken, dann wechseln sich Regen und Trockenheit ab. */
export function weatherPlan(key: string, count = 64): WeatherSpell[] {
  const rng = keyedRandom(`weather:${key}`);
  const spells: WeatherSpell[] = [];
  let t = 0;
  for (let i = 0; i < count; i++) {
    const rain = i % 2 === 1;
    const [min, max] = rain ? RAIN_SECONDS : DRY_SECONDS;
    const length = min + rng() * (max - min);
    spells.push({ from: t, to: t + length, rain });
    t += length;
  }
  return spells;
}

/** Regnet es zur Zeit `t` (Sekunden seit Start)? Nach dem Ende des Plans bleibt es trocken. */
export function isRaining(plan: readonly WeatherSpell[], t: number): boolean {
  for (const spell of plan) if (t >= spell.from && t < spell.to) return spell.rain;
  return false;
}
