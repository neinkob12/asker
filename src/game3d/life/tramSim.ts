// Die Bewegung der Stadtbahn ohne Bild: Züge nach Fahrplan (tramPlan.ts) auf den Gleisen, mit Halt, Wenden am Kartenrand
// und Rücksicht. Reine Logik ohne three.js (die Darstellung steht in tramView.ts), damit der Verkehr die Bahn kennt
// (railZones.ts, traffic.ts) und die strenge Probe (strictProbe.ts) sie ohne Browser mitrechnet.
//
// Die Bahn hat Vorrang: Autos halten vor den Gleisen (railZones.ts). Steht trotzdem etwas im Lichtraum vor dem Zug
// (ein Auto, das Auto des Spielers, ein abgestelltes Rad, ein Mensch), bremst er so, dass er davor steht
// (`allowedSpeed`: Bremsen mit `BRAKE_COMFORT`, härter bis `PACE_DOWN` je Sekunde), und fährt erst wieder los, wenn der
// Lichtraum frei ist. Gebremst wird, indem die Uhr des Zuges langsamer läuft (`pace`, 1 = Fahrplan): Ort und Tempo
// folgen weiter der geschlossenen Formel des Fahrverlaufs, nur die Zeit dehnt sich.

import { type Box, boxAt, overlapDepth } from './bodies';
import type { LinePoint, Polyline } from './geom';
import {
  createTimetable,
  type Departure,
  sectionSpans,
  type Timetable,
  type TramState,
  tramAt,
  tramProfile,
} from './tramPlan';
import { TRAIN_LENGTH, TRAM_LINES, TRAM_TYPES, TRAM_WIDTH, type TramKind } from './transit';

/** Lage eines Wagenteils in der Welt (Mitte, Fahrtrichtung des Zuges, Höhe der Schienenoberkante). */
export interface SectionPose {
  cx: number;
  cy: number;
  /** Einheitsvektor in Fahrtrichtung. */
  tx: number;
  ty: number;
  g: number;
  visible: boolean;
}

export interface TrainInfo {
  id: number;
  kind: TramKind;
  track: number;
  line: number;
  /** Tür offen (0 zu bis 1 ganz auf), Tempo, steht am Halt, Weg der Spitze auf dem Gleis. */
  doors: number;
  speed: number;
  dwelling: boolean;
  s: number;
  /** Am Ende der Strecke angehalten. */
  terminal: boolean;
  sections: SectionPose[];
}

export interface TrackInfo {
  line: Polyline;
  west: boolean;
  profile: ReturnType<typeof tramProfile>;
}

/** Ein Zug im Ausschnitt (auch einer, der gerade außerhalb der Strecke ist: `state.active` false). */
export interface TrainRun {
  dep: Departure;
  track: number;
  state: TramState;
  /** Verzögerung (Sekunden): Spieler in der Tür, Zug davor, Hindernis im Lichtraum. */
  delay: number;
  /** Tempo der Uhr (1: nach Fahrplan, 0: steht wegen eines Hindernisses). */
  pace: number;
  dwelling: boolean;
  /** Fährt mit dem Spieler am Ende der Strecke aus: eigene Rechnung statt Fahrplan. */
  terminal: { s: number; v: number; a: number; still: number } | null;
  /** Wartet gerade auf etwas im Lichtraum. */
  held: boolean;
  /** Was ihn hält (nur zum Suchen von Knoten). */
  why: string;
  info: TrainInfo;
}

/** Bremsen und Anfahren am Ende der Strecke (m/s²) und Abstand der Zugspitze zum Streckenende (Meter). */
const TERMINAL_ACCEL = 1.1;
const TERMINAL_BRAKE = 1.2;
const TERMINAL_GAP = 4;
/** So lange steht der Zug am Ende, bevor er wendet (Sekunden). */
const TERMINAL_STAND = 3.5;
/** Höhe der Schienenoberkante über dem Boden (Meter, `LAYERS.rail`). */
export const RAIL_TOP = 0.014;

/** Halbe Breite des Lichtraums: Zug und ein Rand dazu. */
export const GAUGE_HALF = TRAM_WIDTH / 2 + 0.2;
/** So weit voraus schaut ein Zug nach Hindernissen im Lichtraum (Meter). */
const LOOK = 60;
/** Bequemes Bremsen (m/s²) für die Rechnung des erlaubten Tempos; Abstand zum Hindernis, vor dem er stehen will (Meter). */
const BRAKE_COMFORT = 2.0;
const STOP_MARGIN = 3.5;
/** Notbremsung: Verzögerung (m/s²), ab der ein Hindernis zu nah ist, und wie schnell das Tempo dann fällt (Anteil je Sekunde). */
const BRAKE_HARD = 4;
const PACE_EMERGENCY = 1.6;
/** Wie schnell die Uhr langsamer wird (Anteil je Sekunde) und wieder schneller. */
const PACE_DOWN = 0.5;
const PACE_UP = 0.2;
/** Abstand der Prüfpunkte im Lichtraum (Meter). */
const SAMPLE = 1;

/** Ergebnis von `TramSim.forecast`. */
export interface TramForecast {
  enter: number;
  leave: number;
}

/** So weit (Sekunden) schaut `forecast` voraus. */
const FORECAST_HORIZON = 40;

export interface TramInput {
  /** Der Spieler zu Fuß (er hält den Zug an, wenn er im Gleis steht). */
  player: { x: number; y: number };
  /** Feste und bewegliche Körper, die im Lichtraum stehen könnten (Autos, Räder, Spielerauto, Passanten). */
  obstacles?: readonly Box[];
}

export interface TramSim {
  readonly tracks: readonly TrackInfo[];
  readonly timetable: Timetable;
  /** Alle Züge im Ausschnitt in Reihenfolge der Gleise und der Einfahrt (nach dem letzten `update`). */
  readonly runs: readonly TrainRun[];
  /** Züge, die mit dem letzten `update` aus dem Fahrplan gefallen sind (die Darstellung räumt sie ab). */
  readonly dropped: readonly TrainRun[];
  /** Steht ein Zug des Gleises gerade an der Haltestelle? Seit wann ist der letzte abgefahren? */
  dwelling(track: number): boolean;
  sinceDeparture(track: number): number;
  /** Der Zug des Spielers steht am Ende der Strecke (Sekunden seit dem Stehen), sonst 0. */
  terminalWait(): number;
  /** Aktuelle Rechtecke der sichtbaren Wagenteile (Körper für Stöße, die Probe und die Rücksicht des Verkehrs). */
  bodies(): readonly Box[];
  /** Wird gerufen, wenn der Zug des Spielers am Kartenrand gewendet hat (alte und neue Nummer des Zuges). */
  onTurn: ((from: number, to: number) => void) | null;
  setNight(night: number): void;
  /**
   * Wann ein Zug das Gleisstück [t0, t1] (Meter ab Gleisanfang) belegt, aus dem Fahrverlauf vorausgerechnet (ohne weitere
   * Verzögerung): `enter` Sekunden bis die Spitze bei `t0` ist (<= 0: schon da), `leave` bis das Ende `t1` hinter sich hat.
   * Der früheste Zug, der das Stück noch nicht verlassen hat; ohne Zug `enter` und `leave` unendlich.
   */
  forecast(track: number, t0: number, t1: number, out: TramForecast): TramForecast;
  /** Meldet den Zug, in dem der Spieler fährt (oder null), und ob er in einer Tür steht (dann fährt der Zug nicht los). */
  setRide(id: number | null, hold: boolean): void;
  update(dt: number, time: number, input: TramInput): void;
}

export interface TramSimOptions {
  /** Gleise des Kiezes (Linienzüge); es fahren die zwei längsten über 200 m. */
  rails: readonly Polyline[];
  stop: { x: number; y: number };
  key: string;
}

export function createTramSim(options: TramSimOptions): TramSim {
  const lines = options.rails.filter((poly) => poly.length > 200).slice(0, 2);
  const at0 = { x: 0, y: 0, dx: 1, dy: 0 };
  const tracks: TrackInfo[] = lines.map((line) => {
    const stopAt = Math.min(line.length - 5, line.project(options.stop.x, options.stop.y).s + TRAIN_LENGTH / 2);
    const start = line.at(0, at0);
    const end = line.at(line.length, { x: 0, y: 0, dx: 1, dy: 0 });
    return { line, west: end.x < start.x, profile: tramProfile(line.length, stopAt) };
  });
  const timetable = createTimetable({
    lines: TRAM_LINES.length,
    key: options.key,
    tracks: tracks.map((track) => ({
      runTime: track.profile.runTime,
      arrive: track.profile.dwellFrom,
      leave: track.profile.dwellTo,
    })),
  });

  const running = new Map<number, TrainRun>();
  const runs: TrainRun[] = [];
  const dropped: TrainRun[] = [];
  const since = tracks.map(() => 1e3);
  const standing = tracks.map(() => false);
  const boxes: Box[] = [];
  const p0 = { x: 0, y: 0, dx: 1, dy: 0 };
  const p1 = { x: 0, y: 0, dx: 1, dy: 0 };
  const probe = { x: 0, y: 0, dx: 1, dy: 0 };
  const gauge: Box = { x: 0, y: 0, dx: 1, dy: 0, hl: SAMPLE * 0.6, hw: GAUGE_HALF, owner: 0, tag: 'gauge' };
  let rideId: number | null = null;
  let rideHold = false;
  let terminalStill = 0;
  let lastTime = 0;
  let turnHandler: ((from: number, to: number) => void) | null = null;
  const turnPending: { from: number; track: number }[] = [];

  /** Bogenlänge ab `s` bis zum ersten Körper im Lichtraum (Unendlich: frei). */
  let lastBlock = '';
  const clearAhead = (track: TrackInfo, s: number, obstacles: readonly Box[]): number => {
    if (obstacles.length === 0) return Number.POSITIVE_INFINITY;
    const line = track.line;
    const near: Box[] = [];
    const head = line.at(s, probe);
    const hx = head.x;
    const hy = head.y;
    for (const o of obstacles) if (Math.hypot(o.x - hx, o.y - hy) < LOOK + o.hl + 4) near.push(o);
    if (near.length === 0) return Number.POSITIVE_INFINITY;
    const end = Math.min(line.length, s + LOOK);
    for (let d = 0; s + d <= end; d += SAMPLE) {
      const p = line.at(s + d + SAMPLE / 2, probe);
      gauge.x = p.x;
      gauge.y = p.y;
      gauge.dx = p.dx;
      gauge.dy = p.dy;
      for (const o of near)
        if (overlapDepth(gauge, o) > 0.02) {
          lastBlock = `${o.tag}#${o.owner} (${o.x.toFixed(0)},${o.y.toFixed(0)})`;
          return d;
        }
    }
    return Number.POSITIVE_INFINITY;
  };

  /** Tempo, mit dem ein Zug vor einem Hindernis in `distance` Metern noch zum Stehen kommt. */
  const allowedSpeed = (distance: number): number => Math.sqrt(2 * BRAKE_COMFORT * Math.max(0, distance - STOP_MARGIN));

  const update = (dt: number, time: number, input: TramInput) => {
    lastTime = time;
    timetable.extend(time + 420);
    runs.length = 0;
    dropped.length = 0;
    boxes.length = 0;
    terminalStill = 0;
    const live = new Set<number>();
    const obstacles = input.obstacles ?? [];
    tracks.forEach((track, ti) => {
      since[ti] += dt;
      let anyStanding = false;
      const deps = timetable.trainsOn(ti, time).slice(-4);
      // Der Zug des Spielers bleibt auch nach der Laufzeit des Fahrplans, solange er am Ende steht.
      const ridden = rideId === null ? undefined : running.get(rideId);
      if (ridden && ridden.dep.track === ti && !deps.some((d) => d.id === ridden.dep.id)) deps.push(ridden.dep);
      let leaderTail = Number.POSITIVE_INFINITY;
      deps.forEach((dep) => {
        live.add(dep.id);
        let run = running.get(dep.id);
        if (!run) {
          const info: TrainInfo = {
            id: dep.id,
            kind: TRAM_LINES[dep.line].kind,
            track: ti,
            line: dep.line,
            doors: 0,
            speed: 0,
            dwelling: false,
            s: 0,
            terminal: false,
            sections: [],
          };
          run = {
            dep,
            track: ti,
            state: tramAt(track.profile, -1),
            delay: 0,
            pace: 1,
            dwelling: false,
            terminal: null,
            held: false,
            why: '',
            info,
          };
          running.set(dep.id, run);
        }
        const mine = rideId === dep.id;
        const type = TRAM_TYPES[TRAM_LINES[dep.line].kind];
        const profile = track.profile;
        let state: TramState;
        run.held = false;
        if (run.terminal) {
          // Am Ende der Strecke: bremsen auf die Endstelle, kurz stehen, dann wenden.
          const term = run.terminal;
          const target = track.line.length - TERMINAL_GAP;
          const dist = target - term.s;
          const want = Math.min(profile.vmax, Math.sqrt(2 * TERMINAL_BRAKE * Math.max(0, dist)));
          const aWant = Math.max(-TERMINAL_BRAKE * 1.3, Math.min(TERMINAL_ACCEL, (want - term.v) / 0.7));
          term.a += (aWant - term.a) * Math.min(1, dt * 2.5);
          term.v = Math.max(0, term.v + term.a * dt);
          term.s += term.v * dt;
          if (dist < 0.08 || term.s > target) {
            term.s = Math.min(term.s, target);
            term.v = 0;
            term.a = 0;
          }
          term.still = term.v < 0.02 ? term.still + dt : 0;
          if (mine) terminalStill = term.still;
          state = { active: true, s: term.s, speed: term.v, dwelling: false, doors: 0, local: 0 };
          if (term.still >= TERMINAL_STAND && !turnPending.some((p) => p.from === dep.id))
            turnPending.push({ from: dep.id, track: ti });
        } else {
          state = tramAt(profile, time - dep.spawn - run.delay);
          const local = time - dep.spawn - run.delay;
          // Der Spieler steht in einer Tür: Der Zug wartet, bis er die Tür frei gemacht hat.
          if (mine && rideHold && state.dwelling && local > profile.doorsCloseFrom - 0.6) {
            run.delay += dt;
            state = tramAt(profile, time - dep.spawn - run.delay);
          } else if (state.active && !state.dwelling) {
            // Rücksicht: Wie schnell darf der Zug sein, damit er vor dem Hindernis (Mensch, Körper im Lichtraum, Zug davor)
            // steht? Läuft die Uhr schneller als das erlaubt, wird sie gebremst; sonst holt sie auf.
            let room = Number.POSITIVE_INFINITY;
            if (!mine) {
              const head = track.line.at(state.s, p0);
              const rx = input.player.x - head.x;
              const ry = input.player.y - head.y;
              const ahead = rx * head.dx + ry * head.dy;
              const lateral = Math.abs(rx * head.dy - ry * head.dx);
              if (ahead > 0 && ahead < 40 && lateral < 1.9) room = ahead;
            }
            room = Math.min(room, leaderTail - 8 - state.s);
            room = Math.min(room, clearAhead(track, state.s, obstacles));
            const full = Math.max(0.5, tramAt(profile, time - dep.spawn - run.delay).speed);
            const want = Math.min(1, allowedSpeed(room) / full);
            // Bleibt weniger Weg, als die Bremse braucht (plötzlich im Gleis), bremst der Zug mit voller Kraft.
            const brake =
              room < (full * full * run.pace * run.pace) / (2 * BRAKE_HARD) + STOP_MARGIN ? PACE_EMERGENCY : PACE_DOWN;
            if (run.pace > want) run.pace = Math.max(want, run.pace - brake * dt);
            else run.pace = Math.min(want, run.pace + PACE_UP * dt);
            run.held = want < 0.05;
            run.why = run.held ? `${room === leaderTail - 8 - state.s ? 'leader' : lastBlock}` : '';
            run.delay += dt * (1 - run.pace);
            state = tramAt(profile, time - dep.spawn - run.delay);
            state.speed *= run.pace;
          } else {
            // Im Halt oder außerhalb: die Uhr läuft nach Fahrplan.
            run.pace = Math.min(1, run.pace + PACE_UP * dt);
          }
          // Mit dem Spieler an Bord: nach der Abfahrt nicht aus dem Ausschnitt fahren, sondern am Ende anhalten.
          if (mine && local >= profile.dwellTo && state.active) {
            run.terminal = { s: state.s, v: state.speed, a: 0, still: 0 };
          }
        }
        if (state.active) leaderTail = state.s - TRAIN_LENGTH;
        if (run.dwelling && !state.dwelling) since[ti] = 0;
        run.dwelling = state.dwelling;
        if (state.dwelling) anyStanding = true;
        run.state = state;
        runs.push(run);
        if (!state.active) return;
        const info = run.info;
        info.doors = state.doors;
        info.speed = state.speed;
        info.dwelling = state.dwelling;
        info.s = state.s;
        info.terminal = run.terminal !== null;
        const spans = sectionSpans(state.s, type.kind);
        spans.forEach((span, k) => {
          const part = type.parts[k];
          const a = track.line.at(span.front, p0);
          const b = track.line.at(span.back, p1);
          const cx = (a.x + b.x) / 2;
          const cy = (a.y + b.y) / 2;
          // Nur Teile ganz auf der Strecke (am Ende gestaucht sähe man sie sonst als Stummel).
          const visible = span.back >= 0 && span.front <= track.line.length;
          const dist = Math.hypot(a.x - b.x, a.y - b.y) || 1;
          if (!info.sections[k]) info.sections[k] = { cx: 0, cy: 0, tx: 1, ty: 0, g: 0, visible: false };
          const pose = info.sections[k];
          pose.cx = cx;
          pose.cy = cy;
          pose.tx = (a.x - b.x) / dist;
          pose.ty = (a.y - b.y) / dist;
          pose.g = 0;
          pose.visible = visible;
          if (visible) {
            const box = boxAt(
              cx,
              cy,
              Math.atan2(pose.ty, pose.tx),
              part.length / 2,
              TRAM_WIDTH / 2,
              'tram',
              -1000 - dep.id,
            );
            boxes.push(box);
          }
        });
      });
      standing[ti] = anyStanding;
    });
    for (const [id, run] of running) {
      if (live.has(id)) continue;
      dropped.push(run);
      running.delete(id);
    }
    // Wenden: Der Zug des Spielers steht am Ende, er kommt auf dem anderen Gleis wieder herein.
    for (const pending of turnPending.splice(0)) {
      const run = running.get(pending.from);
      if (!run) continue;
      const other = (pending.track + 1) % tracks.length;
      const entry = tracks[other].profile;
      const spawn = time - (TRAIN_LENGTH + TERMINAL_GAP - entry.start) / entry.vmax;
      const departure = timetable.insert(other, spawn, run.dep.line);
      timetable.remove(run.dep.id);
      if (rideId === run.dep.id) rideId = departure.id;
      turnHandler?.(run.dep.id, departure.id);
    }
  };

  /** Weg der Spitze eines Zuges `ahead` Sekunden später (nach dem Fahrverlauf, auch vor der Einfahrt und nach der Ausfahrt). */
  const headAfter = (run: TrainRun, ahead: number): number => {
    const profile = tracks[run.track].profile;
    if (run.terminal) return run.terminal.s + run.terminal.v * ahead;
    const local = run.state.local + ahead;
    if (local < 0) return profile.start + profile.vmax * local;
    if (local >= profile.runTime) return Number.POSITIVE_INFINITY;
    return tramAt(profile, local).s;
  };

  /** Erster Zeitpunkt in [0, FORECAST_HORIZON], an dem `reach(ahead)` wahr wird (monoton); unendlich, wenn nie. */
  const firstTime = (reach: (ahead: number) => boolean): number => {
    if (reach(0)) return 0;
    if (!reach(FORECAST_HORIZON)) return Number.POSITIVE_INFINITY;
    let lo = 0;
    let hi = FORECAST_HORIZON;
    for (let i = 0; i < 12; i++) {
      const mid = (lo + hi) / 2;
      if (reach(mid)) hi = mid;
      else lo = mid;
    }
    return hi;
  };

  const forecast = (track: number, t0: number, t1: number, out: TramForecast): TramForecast => {
    out.enter = Number.POSITIVE_INFINITY;
    out.leave = Number.POSITIVE_INFINITY;
    for (const run of runs) {
      if (run.track !== track) continue;
      if (run.state.local >= tracks[track].profile.runTime && !run.terminal) continue;
      const leave = firstTime((a) => headAfter(run, a) - TRAIN_LENGTH > t1);
      // Das Ende ist schon vorbei: dieser Zug ist keine Sorge mehr.
      if (leave <= 0) continue;
      let enter = firstTime((a) => headAfter(run, a) >= t0);
      // Steht er gerade wegen eines Hindernisses, kommt er nicht pünktlich; trotzdem nicht als "sofort" zählen.
      if (run.held && enter > 0) enter = Math.max(enter, 4);
      if (enter < out.enter) {
        out.enter = enter;
        out.leave = leave;
      }
    }
    return out;
  };

  return {
    tracks,
    timetable,
    runs,
    forecast,
    dropped,
    dwelling: (track) => standing[track] ?? false,
    sinceDeparture: (track) => since[track] ?? 1e3,
    terminalWait: () => terminalStill,
    bodies: () => boxes,
    get onTurn() {
      return turnHandler;
    },
    set onTurn(fn) {
      turnHandler = fn;
    },
    setNight(night) {
      timetable.setNight(night, lastTime);
    },
    setRide(id, hold) {
      rideId = id;
      rideHold = hold;
    },
    update,
  };
}

export type { LinePoint };
