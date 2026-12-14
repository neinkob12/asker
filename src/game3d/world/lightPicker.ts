// Wählt, welche Lichtquellen ein echtes Licht bekommen (die Zahl ist fest, jedes echte Licht kostet in jedem Pixel).
//
// Früher stand Rang 1 bis 12 nach Abstand fest an den zwölf Lichtern: Wechselte die Reihenfolge oder die Auswahl,
// sprang ein Licht von einer Laterne zur nächsten, und eine Laterne an der Grenze ging hart an oder aus. Auf der Straße
// wirkte das wie Flackern. Jetzt hat jede gewählte Quelle ein eigenes Gewicht (0 bis 1), das über `fadeSeconds` ein- und
// ausblendet; ein Licht wechselt die Quelle erst, wenn es auf 0 ausgeblendet ist. Eine gewählte Quelle bleibt, solange ihr
// Rang kleiner ist als Anzahl + Reserve (Hysterese), eine neue kommt erst mit einem Rang unter der Anzahl.
//
// Reine Rechnung ohne three.js, damit sie sich testen lässt.

export interface PickSource {
  x: number;
  y: number;
  z: number;
  /** Reichweite des Lichts: Quellen weiter weg als diese Strecke bringen nichts. */
  distance: number;
}

export interface PickSlot {
  /** Index in der Quellenliste, -1 = frei. */
  source: number;
  /** Aktuelles Gewicht 0..1. */
  weight: number;
  /** Ziel: 1 = soll leuchten, 0 = soll ausblenden. */
  target: number;
}

export interface LightPickerOptions {
  slots: number;
  fadeSeconds: number;
  pickEvery: number;
  stayMargin: number;
}

export interface LightPicker {
  readonly slots: readonly PickSlot[];
  setSources(sources: readonly PickSource[]): void;
  /** Rechnet einen Schritt; `snap` setzt alles sofort auf Ziel (erste Aufnahme, Ortswechsel). */
  update(dt: number, x: number, z: number, snap?: boolean): void;
}

export function createLightPicker(options: LightPickerOptions): LightPicker {
  const slots: PickSlot[] = Array.from({ length: options.slots }, () => ({ source: -1, weight: 0, target: 0 }));
  let sources: readonly PickSource[] = [];
  let since = Number.POSITIVE_INFINITY;
  let snapNext = true;
  // Bevor die Rangfolge nötig wird: Quellen, die überhaupt in Reichweite sein können (grober Filter).
  const MAX_RANGE = 60;

  const choose = (x: number, z: number, snap: boolean) => {
    const ranked: { index: number; score: number }[] = [];
    for (let i = 0; i < sources.length; i++) {
      const s = sources[i];
      const dx = s.x - x;
      const dz = s.z - z;
      if (Math.abs(dx) > MAX_RANGE || Math.abs(dz) > MAX_RANGE) continue;
      const d = Math.hypot(dx, dz);
      // Verhältnis zur eigenen Reichweite: Ein Ladenlicht (13 m) zählt bei 10 m weniger als eine Laterne (26 m).
      const score = d / s.distance;
      if (score >= 1.15) continue;
      ranked.push({ index: i, score });
    }
    ranked.sort((a, b) => a.score - b.score || a.index - b.index);
    const active = new Map<number, PickSlot>();
    for (const slot of slots) if (slot.source >= 0) active.set(slot.source, slot);
    const wanted = new Set<number>();
    ranked.forEach((entry, rank) => {
      const held = active.has(entry.index);
      if (held ? rank < options.slots + options.stayMargin : rank < options.slots) {
        if (wanted.size < options.slots) wanted.add(entry.index);
      }
    });
    // Ziel der belegten Plätze.
    for (const slot of slots) {
      if (slot.source < 0) continue;
      slot.target = wanted.has(slot.source) ? 1 : 0;
    }
    // Neue Quellen auf freie Plätze (in Rangfolge). Ist keiner frei, wartet die Quelle, bis einer ausgeblendet hat.
    const free = slots.filter((slot) => slot.source < 0);
    for (const entry of ranked) {
      if (!wanted.has(entry.index) || active.has(entry.index)) continue;
      const slot = free.shift();
      if (!slot) break;
      slot.source = entry.index;
      slot.weight = snap ? 1 : 0;
      slot.target = 1;
    }
  };

  return {
    slots,
    setSources(next) {
      sources = next;
      for (const slot of slots) {
        slot.source = -1;
        slot.weight = 0;
        slot.target = 0;
      }
      since = Number.POSITIVE_INFINITY;
      snapNext = true;
    },
    update(dt, x, z, snap = false) {
      since += dt;
      if (since >= options.pickEvery || snap) {
        since = 0;
        choose(x, z, snap || snapNext);
        snapNext = false;
      }
      const step = dt / Math.max(0.05, options.fadeSeconds);
      for (const slot of slots) {
        if (slot.source < 0) continue;
        if (slot.weight < slot.target) slot.weight = Math.min(slot.target, slot.weight + step);
        else if (slot.weight > slot.target) slot.weight = Math.max(slot.target, slot.weight - step);
        if (slot.weight <= 0 && slot.target <= 0) slot.source = -1;
      }
    },
  };
}
