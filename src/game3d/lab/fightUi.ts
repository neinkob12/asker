import { blackout, choices, VITALS, type Vitals, vision, wakeTextAlpha } from '../ego/vitals';

/**
 * Anzeigen zum Kampf und zum Hinfallen (nur DOM): schmale Lebensleiste, die nur bei weniger als voller Gesundheit
 * auftaucht, roter Rand bei Treffern, am Boden ein graues, dunkles Bild (CSS-Filter auf einer eigenen Fläche, nicht der
 * Nachbearbeitungsstapel der Bühne), das ruhige Auswahlfeld mit den zwei Möglichkeiten und die Schwarzblende mit der
 * Zeile „Du wachst … auf“.
 */
export function createFightUi(container: HTMLElement) {
  const box = document.createElement('div');
  box.className = 'fight-ui';
  const grey = document.createElement('div');
  grey.className = 'fight-grey';
  const bar = document.createElement('div');
  bar.className = 'fight-health';
  bar.hidden = true;
  const fill = document.createElement('i');
  bar.append(fill);
  const edge = document.createElement('div');
  edge.className = 'fight-edge';
  const fade = document.createElement('div');
  fade.className = 'fight-fade';

  // Auswahlfeld am Boden.
  const panel = document.createElement('div');
  panel.className = 'down-panel';
  const title = document.createElement('div');
  title.className = 'down-panel__title';
  title.textContent = 'Du liegst am Boden';
  const option = (key: string, name: string) => {
    const row = document.createElement('div');
    row.className = 'down-option';
    const kbd = document.createElement('kbd');
    kbd.textContent = key;
    const text = document.createElement('span');
    const head = document.createElement('b');
    head.textContent = name;
    const note = document.createElement('em');
    text.append(head, note);
    row.append(kbd, text);
    panel.append(row);
    return { row, head, note };
  };
  panel.append(title);
  const joint = option('J', 'Joint rauchen');
  const quit = option('Enter', 'Aufgeben');
  const timer = document.createElement('div');
  timer.className = 'down-panel__time';
  const timerFill = document.createElement('i');
  timer.append(timerFill);
  panel.append(timer);
  quit.note.textContent = `Du wachst später auf · Schwarzgeld −${Math.round(VITALS.loseShare * 100)} %`;

  // Zeile in der Schwarzblende.
  const wake = document.createElement('div');
  wake.className = 'fight-wake';
  const wakeMain = document.createElement('b');
  wakeMain.textContent = 'Du wachst … auf';
  const wakeSub = document.createElement('span');
  wakeSub.textContent = `${Math.round(VITALS.respawnMinutes / 60)} Stunden später`;
  wake.append(wakeMain, wakeSub);

  box.append(edge, bar, panel, fade, wake);
  // Das graue Bild liegt unter der Anzeige (z-index 1, die Anzeige hat 2), damit Uhr und Geld lesbar bleiben.
  container.append(grey, box);
  let lastFilter = '';
  let lastJoints = -1;
  return {
    update(v: Vitals) {
      const lying = v.phase !== 'alive';
      bar.hidden = v.health >= 0.999 && !lying;
      fill.style.width = `${Math.round(v.health * 100)}%`;
      bar.dataset.low = v.health < 0.35 ? '1' : '0';
      edge.style.opacity = String(Math.min(1, v.flash + (v.health < 0.35 && v.phase === 'alive' ? 0.2 : 0)));
      // Entsättigen und abdunkeln, am Boden zusätzlich leicht verschwommen.
      const grade = vision(v);
      const filter =
        grade > 0.002
          ? `grayscale(${(grade * 0.92).toFixed(3)}) brightness(${(1 - grade * 0.5).toFixed(3)}) contrast(${(1 - grade * 0.12).toFixed(3)}) blur(${(grade * 1.6).toFixed(2)}px)`
          : '';
      if (filter !== lastFilter) {
        lastFilter = filter;
        grey.style.backdropFilter = filter;
        grey.style.setProperty('-webkit-backdrop-filter', filter);
        grey.style.opacity = filter ? '1' : '0';
      }
      fade.style.opacity = String(blackout(v));
      const text = wakeTextAlpha(v);
      wake.style.opacity = String(text);
      // Auswahlfeld: erst, wenn die Kamera unten ist; ohne Joint ist die erste Zeile gedimmt.
      const ch = choices(v);
      panel.classList.toggle('is-on', ch.visible);
      if (ch.visible) {
        if (ch.joints !== lastJoints) {
          lastJoints = ch.joints;
          joint.row.dataset.disabled = ch.canJoint ? '0' : '1';
          joint.note.textContent = ch.canJoint
            ? `Du kommst wieder auf die Beine · ${ch.joints} dabei`
            : 'Du hast keinen Joint dabei';
        }
        timerFill.style.width = `${Math.round((ch.remaining / VITALS.downTimeout) * 100)}%`;
      }
    },
  };
}
