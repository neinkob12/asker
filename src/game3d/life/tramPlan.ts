// Fahrplan der Stadtbahn: Je Richtung kommt alle `period` Sekunden ein Zug, fährt mit Anfahren und Bremsen über die
// Gleise, hält an der Haltestelle und verlässt den Ausschnitt am anderen Ende. Der Weg über die Zeit wird einmal
// vorgerechnet (Tabelle), danach ist die Stelle zu jeder Zeit eine reine Funktion. Reine Logik ohne three.js.

export interface TramPlanOptions {
  /** Höchsttempo (m/s), Anfahren und Bremsen (m/s²). */
  vmax?: number;
  accel?: number;
  decel?: number;
  /** Halt an der Haltestelle (Sekunden). */
  dwell?: number;
  /** Takt (Sekunden) und Versatz im Takt. */
  period?: number;
  offset?: number;
  /** Länge des Zuges: Er beginnt so weit vor dem Anfang der Gleise und endet so weit dahinter. */
  train?: number;
}

export interface TramPlan {
  length: number;
  stopAt: number;
  period: number;
  offset: number;
  dwell: number;
  /** Stelle des Zugkopfes alle STEP Sekunden ab der Einfahrt. */
  table: Float32Array;
  /** Dauer einer Fahrt durch den Ausschnitt (Sekunden). */
  runTime: number;
  /** Ab wann und bis wann er an der Haltestelle steht (Sekunden seit der Einfahrt). */
  dwellFrom: number;
  dwellTo: number;
}

const STEP = 0.1;

export function tramPlan(length: number, stopAt: number, options: TramPlanOptions = {}): TramPlan {
  const vmax = options.vmax ?? 11;
  const accel = options.accel ?? 1.1;
  const decel = options.decel ?? 1.15;
  const dwell = options.dwell ?? 20;
  const train = options.train ?? 32;
  const values: number[] = [];
  let s = -train - 5;
  let v = vmax;
  let t = 0;
  let stopped = false;
  let dwellFrom = -1;
  let dwellTo = -1;
  const end = length + train + 5;
  const fine = STEP / 10;
  values.push(s);
  while (s < end && t < 3600) {
    // Zehn feine Schritte je Tabelleneintrag.
    for (let k = 0; k < 10; k++) {
      if (!stopped) {
        const toStop = stopAt - s;
        if (toStop <= 0.05 && v < 0.5) {
          stopped = true;
          v = 0;
          dwellFrom = t;
          dwellTo = t + dwell;
        } else if (toStop > 0 && v * v >= 2 * decel * toStop) {
          v = Math.max(0.25, v - decel * fine);
        } else {
          v = Math.min(vmax, v + accel * fine);
        }
      } else if (t >= dwellTo) {
        v = Math.min(vmax, v + accel * fine);
      }
      if (!stopped || t >= dwellTo) s += v * fine;
      t += fine;
    }
    values.push(s);
  }
  return {
    length,
    stopAt,
    period: options.period ?? 150,
    offset: options.offset ?? 0,
    dwell,
    table: Float32Array.from(values),
    runTime: (values.length - 1) * STEP,
    dwellFrom,
    dwellTo,
  };
}

export interface TramState {
  /** Ist ein Zug im Ausschnitt? */
  active: boolean;
  /** Stelle des Zugkopfes auf den Gleisen (Meter). */
  s: number;
  speed: number;
  /** Steht an der Haltestelle (Türen offen). */
  dwelling: boolean;
  /** Sekunden seit der Einfahrt. */
  local: number;
}

/** Wo der Zug zur Zeit t ist. */
export function tramAt(plan: TramPlan, t: number): TramState {
  const local = (((t - plan.offset) % plan.period) + plan.period) % plan.period;
  if (local >= plan.runTime) return { active: false, s: -1e3, speed: 0, dwelling: false, local };
  const f = local / STEP;
  const i = Math.min(plan.table.length - 2, Math.floor(f));
  const k = f - i;
  const s = plan.table[i] + (plan.table[i + 1] - plan.table[i]) * k;
  const speed = (plan.table[i + 1] - plan.table[i]) / STEP;
  return { active: true, s, speed, dwelling: local >= plan.dwellFrom && local < plan.dwellTo, local };
}
