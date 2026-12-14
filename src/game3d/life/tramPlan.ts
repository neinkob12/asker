// Fahrplan der Stadtbahn: Je Richtung (Gleis) kommt im Takt ein Zug, fährt mit sanftem Anfahren und Bremsen über die
// Gleise, hält an der Haltestelle (die Türen öffnen sich, einige Sekunden Halt) und verlässt den Ausschnitt am anderen
// Ende. Die Linien 15 und 16 wechseln sich ab. Der Weg eines Zuges ist eine reine Funktion der Zeit (geschlossene Formeln
// mit begrenztem Ruck, keine Tabelle), der Fahrplan eine Liste von Abfahrten aus festen Schlüsseln. Reine Logik ohne
// three.js, getestet in tramPlan.test.ts.

import { keyedRandom } from '../../core';
import { TRAIN_LENGTH, TRAM_DWELL, TRAM_HEADWAY, TRAM_TYPES, type TramKind } from './transit';

// ------------------------------------------------------------------------------------------------ Fahrverlauf

export interface MotionOptions {
  /** Höchsttempo (m/s), größte Beschleunigung und Bremsung (m/s²), größter Ruck (m/s³). */
  vmax?: number;
  accel?: number;
  jerk?: number;
  /** Halt an der Haltestelle (Sekunden). */
  dwell?: number;
  /** Länge des Zuges: Er beginnt so weit vor dem Anfang der Gleise und endet so weit dahinter. */
  train?: number;
}

/** Weg und Tempo beim Beschleunigen aus dem Stand bis `vmax` mit begrenztem Ruck (Bremsen ist dasselbe rückwärts). */
export interface AccelCurve {
  /** Dauer und Strecke bis zum Höchsttempo. */
  duration: number;
  distance: number;
  /** Weg und Tempo nach τ Sekunden (τ von 0 bis duration, danach gleichmäßig). */
  at(tau: number): { s: number; v: number };
}

export function accelCurve(vmax: number, amax: number, jerk: number): AccelCurve {
  // Drei Phasen: Beschleunigung steigt, bleibt, fällt. Reicht das Tempo nicht für die Mitte, fällt sie weg.
  let a = amax;
  let t1 = a / jerk;
  if (jerk * t1 * t1 > vmax) {
    t1 = Math.sqrt(vmax / jerk);
    a = jerk * t1;
  }
  const t2 = Math.max(0, (vmax - jerk * t1 * t1) / a);
  const phases: { dt: number; j: number }[] = [
    { dt: t1, j: jerk },
    { dt: t2, j: 0 },
    { dt: t1, j: -jerk },
  ];
  // Zustand am Anfang jeder Phase.
  const starts: { t: number; s: number; v: number; a: number }[] = [];
  let state = { t: 0, s: 0, v: 0, a: 0 };
  for (const phase of phases) {
    starts.push(state);
    const { dt, j } = phase;
    state = {
      t: state.t + dt,
      s: state.s + state.v * dt + (state.a * dt * dt) / 2 + (j * dt * dt * dt) / 6,
      v: state.v + state.a * dt + (j * dt * dt) / 2,
      a: state.a + j * dt,
    };
  }
  const duration = state.t;
  const distance = state.s;
  const vEnd = state.v;
  return {
    duration,
    distance,
    at(tau) {
      if (tau <= 0) return { s: 0, v: 0 };
      if (tau >= duration) return { s: distance + vEnd * (tau - duration), v: vEnd };
      let k = phases.length - 1;
      for (let i = 0; i < phases.length; i++) {
        if (tau < starts[i].t + phases[i].dt) {
          k = i;
          break;
        }
      }
      const p = starts[k];
      const dt = tau - p.t;
      const j = phases[k].j;
      return {
        s: p.s + p.v * dt + (p.a * dt * dt) / 2 + (j * dt * dt * dt) / 6,
        v: p.v + p.a * dt + (j * dt * dt) / 2,
      };
    },
  };
}

export interface TramProfile {
  length: number;
  stopAt: number;
  train: number;
  vmax: number;
  /** Zeit (seit der Einfahrt), zu der das Bremsen beginnt, der Zug steht und wieder losfährt. */
  brakeFrom: number;
  dwellFrom: number;
  dwellTo: number;
  /** Dauer einer Fahrt durch den Ausschnitt (Sekunden). */
  runTime: number;
  /** Zeit, in der die Türen sich öffnen oder schließen (Sekunden), und wann sie damit beginnen. */
  doorTime: number;
  doorsOpenFrom: number;
  doorsCloseFrom: number;
  curve: AccelCurve;
  start: number;
}

/** Wann die Türen nach dem Stehen aufgehen und vor der Abfahrt zuklappen (Sekunden). Die Klingel ist hier nur Text. */
const DOOR_OPEN_DELAY = 1.2;
const DOOR_TIME = 2.0;
const DOOR_CLOSE_LEAD = 4.4;

export function tramProfile(length: number, stopAt: number, options: MotionOptions = {}): TramProfile {
  const vmax = options.vmax ?? 12;
  const curve = accelCurve(vmax, options.accel ?? 1.1, options.jerk ?? 0.8);
  const dwell = options.dwell ?? TRAM_DWELL;
  const train = options.train ?? TRAIN_LENGTH;
  const start = -train - 5;
  const brakeStart = stopAt - curve.distance;
  const brakeFrom = Math.max(0, (brakeStart - start) / vmax);
  const dwellFrom = brakeFrom + curve.duration;
  const dwellTo = dwellFrom + dwell;
  const end = length + train + 5;
  const afterStop = end - stopAt;
  const runTime =
    dwellTo + (afterStop <= curve.distance ? curve.duration : curve.duration + (afterStop - curve.distance) / vmax);
  return {
    length,
    stopAt,
    train,
    vmax,
    brakeFrom,
    dwellFrom,
    dwellTo,
    runTime,
    doorTime: DOOR_TIME,
    doorsOpenFrom: dwellFrom + DOOR_OPEN_DELAY,
    doorsCloseFrom: dwellTo - DOOR_CLOSE_LEAD,
    curve,
    start,
  };
}

export interface TramState {
  /** Ist ein Zug im Ausschnitt? */
  active: boolean;
  /** Stelle der Zugspitze auf den Gleisen (Meter) und Tempo. */
  s: number;
  speed: number;
  /** Steht an der Haltestelle (zwischen Stehen und Abfahrt). */
  dwelling: boolean;
  /** Wie weit die Türen offen sind (0 zu bis 1 ganz auf). */
  doors: number;
  /** Sekunden seit der Einfahrt. */
  local: number;
}

const smooth = (t: number): number => {
  const k = Math.max(0, Math.min(1, t));
  return k * k * (3 - 2 * k);
};

/** Türen zur Zeit `local` seit der Einfahrt: 0 zu, 1 auf. */
export function doorsAt(profile: TramProfile, local: number): number {
  const opening = smooth((local - profile.doorsOpenFrom) / profile.doorTime);
  const closing = smooth((local - profile.doorsCloseFrom) / profile.doorTime);
  return Math.max(0, opening - closing);
}

/** Wo der Zug zur Zeit `local` (Sekunden seit der Einfahrt) ist. */
export function tramAt(profile: TramProfile, local: number): TramState {
  if (local < 0 || local >= profile.runTime) {
    return { active: false, s: -1e3, speed: 0, dwelling: false, doors: 0, local };
  }
  let s: number;
  let speed: number;
  if (local < profile.brakeFrom) {
    s = profile.start + profile.vmax * local;
    speed = profile.vmax;
  } else if (local < profile.dwellFrom) {
    // Bremsen ist das Anfahren rückwärts: Zeit bis zum Stehen und Weg davor.
    const rest = profile.dwellFrom - local;
    const c = profile.curve.at(rest);
    s = profile.stopAt - c.s;
    speed = c.v;
  } else if (local < profile.dwellTo) {
    s = profile.stopAt;
    speed = 0;
  } else {
    const c = profile.curve.at(local - profile.dwellTo);
    s = profile.stopAt + c.s;
    speed = c.v;
  }
  const dwelling = local >= profile.dwellFrom && local < profile.dwellTo;
  return { active: true, s, speed, dwelling, doors: doorsAt(profile, local), local };
}

/** Bogenlängen von Vorder- und Hinterkante jedes Wagenteils bei Spitze `s` (Teil 0 vorn). */
export function sectionSpans(s: number, kind: TramKind = 'nf'): { front: number; back: number }[] {
  const type = TRAM_TYPES[kind];
  return type.offsets.map((offset, i) => ({ front: s - offset, back: s - offset - type.parts[i].length }));
}

// ------------------------------------------------------------------------------------------------ Fahrplan

export interface Departure {
  id: number;
  track: number;
  /** Index in TRAM_LINES. */
  line: number;
  /** Zeit der Einfahrt in den Ausschnitt (Sekunden, auch vor 0). */
  spawn: number;
}

export interface TimetableOptions {
  lines: number;
  key: string;
  /** Je Gleis: Dauer einer Fahrt durch den Ausschnitt und wann der Zug an der Haltestelle hält und wieder abfährt (Sekunden nach der Einfahrt). */
  tracks: readonly { runTime: number; arrive: number; leave: number }[];
}

export interface Timetable {
  /** Nacht (0 bis 1): ab 0,5 fährt der Nachttakt; schon Geplantes in der Zukunft wird neu gelegt. */
  setNight(night: number, now: number): void;
  /** Legt Abfahrten bis `until` fest. */
  extend(until: number): void;
  /** Züge, die zur Zeit t im Ausschnitt sind (gleiche Gleise in Einfahrtsreihenfolge). */
  trainsOn(track: number, t: number): Departure[];
  /** Die nächsten Halte (Ankunft nach t oder noch am Halt) für die Anzeige. */
  upcoming(track: number, t: number, count: number): { departure: Departure; arrival: number; here: boolean }[];
  /** Alle Abfahrten eines Gleises (zum Prüfen). */
  all(track: number): readonly Departure[];
  /** Setzt einen Zug außer der Reihe auf ein Gleis (etwa nach dem Wenden am Kartenrand), einsortiert nach `spawn`. */
  insert(track: number, spawn: number, line: number): Departure;
  /** Nimmt eine Abfahrt aus dem Fahrplan. */
  remove(id: number): void;
}

export function createTimetable(options: TimetableOptions): Timetable {
  const count = options.tracks.length;
  const lists: Departure[][] = Array.from({ length: count }, () => []);
  const nextTime: number[] = Array.from({ length: count }, () => 0);
  const counters: number[] = Array.from({ length: count }, () => 0);
  let night = 0;
  let nextId = 1;
  const headway = () => (night >= 0.5 ? TRAM_HEADWAY.night : TRAM_HEADWAY.day);
  // Der erste Zug jedes Gleises ist schon unterwegs, damit gleich zu Beginn Bahnen zu sehen sind.
  const first = (track: number) => -options.tracks[track].runTime * 0.6 + track * (headway() / count);
  lists.forEach((_, track) => {
    nextTime[track] = first(track);
  });

  const push = (track: number) => {
    const index = counters[track]++;
    const roll = keyedRandom(`life:tram:${options.key}:${track}:${index}`)();
    const spawn = nextTime[track];
    lists[track].push({ id: nextId++, track, line: (index + track) % options.lines, spawn });
    const gap = headway() * (1 + TRAM_HEADWAY.jitter * (roll * 2 - 1));
    nextTime[track] = spawn + Math.max(TRAM_HEADWAY.min, gap);
  };

  const timetable: Timetable = {
    setNight(value, now) {
      const before = night >= 0.5;
      night = value;
      if (before === night >= 0.5) return;
      // Was noch nicht eingefahren ist, wird mit dem neuen Takt neu gelegt.
      lists.forEach((list, track) => {
        while (list.length > 0 && list[list.length - 1].spawn > now) {
          list.pop();
          counters[track]--;
        }
        const last = list[list.length - 1];
        nextTime[track] = last ? Math.max(last.spawn + TRAM_HEADWAY.min, now) : first(track);
        if (last && nextTime[track] < last.spawn + headway() * 0.5) nextTime[track] = last.spawn + headway() * 0.5;
      });
    },
    extend(until) {
      for (let track = 0; track < count; track++) {
        let guard = 0;
        while (nextTime[track] <= until && guard++ < 200) push(track);
      }
    },
    trainsOn(track, t) {
      return lists[track].filter((d) => t >= d.spawn && t < d.spawn + options.tracks[track].runTime);
    },
    upcoming(track, t, count) {
      const out: { departure: Departure; arrival: number; here: boolean }[] = [];
      for (const d of lists[track]) {
        const arrival = d.spawn + options.tracks[track].arrive;
        const leaving = d.spawn + options.tracks[track].leave;
        if (leaving <= t) continue;
        out.push({ departure: d, arrival, here: arrival <= t });
        if (out.length >= count) break;
      }
      return out;
    },
    all(track) {
      return lists[track];
    },
    insert(track, spawn, line) {
      const departure: Departure = { id: nextId++, track, line, spawn };
      const list = lists[track];
      let at = list.length;
      while (at > 0 && list[at - 1].spawn > spawn) at--;
      list.splice(at, 0, departure);
      return departure;
    },
    remove(id) {
      for (const list of lists) {
        const at = list.findIndex((d) => d.id === id);
        if (at >= 0) list.splice(at, 1);
      }
    },
  };
  return timetable;
}

/** Text der Anzeige: "sofort" bei weniger als 30 Sekunden, sonst Minuten. */
export function minutesLabel(seconds: number): string {
  if (seconds < 30) return 'sofort';
  return `${Math.ceil(seconds / 60)} min`;
}
