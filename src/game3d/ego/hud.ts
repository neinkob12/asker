// Die Anzeige in Ego-Sicht: ruhig und klein, im Glas-Look des Spiel-Handys (dunkles Glas, Barlow, Bedeutungsfarben).
// Oben die Uhr mit dem nächsten Termin, unten links das Geld (sauber und schwarz), unten rechts Ort und Aufmerksamkeit
// der Polizei, in der Mitte ein Fadenkreuz, das sich weitet, wenn man etwas benutzen kann, mit dem Hinweis auf die Taste.
// Schlichtes DOM ohne Framework; die Werte sind im Labor erfunden. Gestaltet in lab.css (Klassen hud-*).

export interface HudAppointment {
  who: string;
  where: string;
  /** Uhrzeit des Treffens. */
  at: string;
  /** Entfernung zum Treffpunkt in Metern. */
  meters: number;
}

export interface HudPrompt {
  key: string;
  text: string;
  /** Wen oder was man vor sich hat. */
  target: string;
  /** Zusatz hinter dem Namen (etwa „· offen bis 3 Uhr“). */
  after?: string;
}

export interface HudData {
  time: string;
  day: string;
  weather: string;
  place: string;
  district: string;
  /** Sauberes Geld und Schwarzgeld in Euro. */
  clean: number;
  dirty: number;
  /** Aufmerksamkeit der Polizei, 0 bis 1. */
  heat: number;
  /** Vorrat an Joints (Wiederbeleben am Boden); ohne Angabe keine Anzeige. */
  joints?: number;
  appointment: HudAppointment | null;
  prompt: HudPrompt | null;
}

export interface Hud {
  readonly root: HTMLElement;
  /** Ändert einzelne Werte; alles andere bleibt. */
  set(data: Partial<HudData>): void;
  /** Zeigt kurz einen Verlust neben dem Schwarzgeld („−375 €“); danach blendet er sich selbst aus. */
  showLoss(amount: number): void;
  setVisible(visible: boolean): void;
}

export const HEAT_STEPS = 5;

/** Geld in Euro mit Tausenderpunkt: 1250 wird „1.250 €“. */
export function formatEuro(amount: number): string {
  const whole = Number.isFinite(amount) ? Math.max(0, Math.round(amount)) : 0;
  return `${String(whole).replace(/\B(?=(\d{3})+(?!\d))/g, '.')} €`;
}

/** Wie viele der fünf Striche leuchten (0 = ruhig, 5 = Großeinsatz). */
export function heatSteps(heat: number): number {
  if (!(heat > 0)) return 0;
  return Math.min(HEAT_STEPS, Math.max(1, Math.ceil(Math.min(1, heat) * HEAT_STEPS)));
}

/** Entfernung kurz: unter einem Kilometer in Metern auf fünf gerundet, darüber mit einer Nachkommastelle. */
export function formatDistance(meters: number): string {
  const rounded = Number.isFinite(meters) ? Math.round(meters / 5) * 5 : 0;
  if (rounded < 1000) return `${Math.max(0, rounded)} m`;
  return `${(rounded / 1000).toFixed(1).replace('.', ',')} km`;
}

function element<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className: string,
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

export function createHud(container: HTMLElement, initial: HudData): Hud {
  const data: HudData = { ...initial };
  const root = element('div', 'hud');

  // Oben Mitte: Uhr und der nächste Termin.
  const top = element('div', 'hud__top');
  const clock = element('div', 'hud-glass hud-clock');
  const time = element('b', 'hud-clock__time');
  const sub = element('span', 'hud-clock__sub');
  clock.append(time, sub);
  const appointment = element('div', 'hud-glass hud-appointment');
  const appointmentIcon = element('i', 'hud-appointment__icon');
  const appointmentText = element('span', 'hud-appointment__text');
  const appointmentWho = element('b', 'hud-appointment__who');
  const appointmentWhere = element('span', 'hud-appointment__where');
  appointmentText.append(appointmentWho, appointmentWhere);
  const appointmentWhen = element('span', 'hud-appointment__when');
  appointment.append(appointmentIcon, appointmentText, appointmentWhen);
  top.append(clock, appointment);

  // Unten links: Geld.
  const money = element('div', 'hud__money');
  const chip = (kind: 'clean' | 'dirty' | 'joints', label: string) => {
    const box = element('div', `hud-glass hud-money hud-money--${kind}`);
    const dot = element('i', 'hud-money__dot');
    const text = element('span', 'hud-money__label', label);
    const value = element('b', 'hud-money__value');
    box.append(dot, text, value);
    money.append(box);
    return value;
  };
  const cleanValue = chip('clean', 'Sauber');
  const dirtyValue = chip('dirty', 'Schwarz');
  const dirtyChip = dirtyValue.parentElement as HTMLElement;
  const loss = element('em', 'hud-money__loss');
  dirtyChip.append(loss);
  const jointsValue = chip('joints', 'Joints');
  const jointsChip = jointsValue.parentElement as HTMLElement;

  // Unten rechts: Ort und Aufmerksamkeit.
  const where = element('div', 'hud-glass hud-where');
  const place = element('b', 'hud-where__place');
  const district = element('span', 'hud-where__district');
  const heat = element('div', 'hud-heat');
  heat.append(element('span', 'hud-heat__label', 'Aufmerksamkeit'));
  const steps = element('span', 'hud-heat__steps');
  const stepNodes = Array.from({ length: HEAT_STEPS }, () => element('i', 'hud-heat__step'));
  steps.append(...stepNodes);
  heat.append(steps);
  where.append(place, district, heat);

  // Mitte: Fadenkreuz und Hinweis.
  const cross = element('div', 'hud-cross');
  const prompt = element('div', 'hud-glass hud-prompt');
  const promptKey = element('kbd', 'hud-prompt__key');
  const promptText = element('span', 'hud-prompt__text');
  const promptTarget = element('b', 'hud-prompt__target');
  const promptAfter = element('span', 'hud-prompt__after');
  prompt.append(promptKey, promptText, promptTarget, promptAfter);

  root.append(top, money, where, cross, prompt);
  container.append(root);

  const render = () => {
    time.textContent = data.time;
    sub.textContent = `${data.day} · ${data.weather}`;
    appointment.hidden = data.appointment === null;
    if (data.appointment) {
      appointmentWho.textContent = data.appointment.who;
      appointmentWhere.textContent = data.appointment.where;
      appointmentWhen.textContent = `${data.appointment.at} · ${formatDistance(data.appointment.meters)}`;
    }
    cleanValue.textContent = formatEuro(data.clean);
    dirtyValue.textContent = formatEuro(data.dirty);
    jointsChip.hidden = data.joints === undefined;
    jointsValue.textContent = String(data.joints ?? 0);
    jointsChip.dataset.empty = (data.joints ?? 0) <= 0 ? '1' : '0';
    place.textContent = data.place;
    district.textContent = data.district;
    const lit = heatSteps(data.heat);
    stepNodes.forEach((node, index) => {
      node.classList.toggle('is-lit', index < lit);
      node.dataset.level = String(index + 1);
    });
    heat.dataset.lit = String(lit);
    prompt.hidden = data.prompt === null;
    cross.classList.toggle('is-active', data.prompt !== null);
    if (data.prompt) {
      promptKey.textContent = data.prompt.key;
      promptKey.hidden = data.prompt.key === '';
      promptText.textContent = data.prompt.text;
      promptText.hidden = data.prompt.text === '';
      promptTarget.textContent = data.prompt.target;
      promptAfter.textContent = data.prompt.after ?? '';
      promptAfter.hidden = !data.prompt.after;
    }
  };
  render();

  return {
    root,
    set(next) {
      Object.assign(data, next);
      render();
    },
    showLoss(amount) {
      loss.textContent = `−${formatEuro(amount)}`;
      // Die Animation neu starten (Klasse weg, Layout lesen, Klasse wieder dran).
      loss.classList.remove('is-on');
      void loss.offsetWidth;
      loss.classList.toggle('is-on', amount > 0);
    },
    setVisible(visible) {
      root.hidden = !visible;
    },
  };
}
