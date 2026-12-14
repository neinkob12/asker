// Öffnungszeiten der Läden als Daten (Stunden; über 24 heißt: bis in die Nacht des nächsten Tages).

import type { InteriorKind } from './plan';

export interface OpeningHours {
  open: number;
  close: number;
}

export const OPENING_HOURS: Readonly<Record<InteriorKind, OpeningHours>> = {
  kiosk: { open: 6, close: 27 },
  pub: { open: 15, close: 28 },
  laundromat: { open: 7, close: 22 },
  snack: { open: 11, close: 27 },
  bakery: { open: 5.5, close: 18 },
  spaeti: { open: 8, close: 26 },
};

/** Hat der Laden zur Stunde `hour` (0 bis 24, auch mit Nachkomma) offen? */
export function isOpenAt(kind: InteriorKind, hour: number): boolean {
  const { open, close } = OPENING_HOURS[kind];
  const h = ((hour % 24) + 24) % 24;
  return (h >= open && h < close) || h + 24 < close;
}
