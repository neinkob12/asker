// Bedienung des Stil-Labors: ein kleines Feld mit Schaltern für Tageszeit, Regen, Pixelgröße und Blickpunkt, dazu
// Zähler (Bilder pro Sekunde, Draw Calls, Dreiecke). Schlichtes DOM, ohne Framework: Das Labor soll für sich stehen.

export interface PanelChoice<T extends string | number | boolean> {
  value: T;
  label: string;
}

export interface PanelRow<T extends string | number | boolean> {
  label: string;
  choices: readonly PanelChoice<T>[];
  get(): T;
  set(value: T): void;
}

export interface Panel {
  root: HTMLElement;
  /** Zieht die Markierung der Schalter nach (nach einer Änderung von außen). */
  refresh(): void;
  setStats(text: string): void;
  setHint(text: string): void;
  setVisible(visible: boolean): void;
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

// biome-ignore lint/suspicious/noExplicitAny: Zeilen mit verschiedenen Wertetypen in einer Liste.
type AnyRow = PanelRow<any>;

export function createPanel(container: HTMLElement, title: string, subtitle: string, rows: readonly AnyRow[]): Panel {
  const root = element('div', 'lab-panel');
  root.append(element('h1', '', title), element('p', '', subtitle));
  const updates: Array<() => void> = [];
  for (const row of rows) {
    const box = element('div', 'lab-row');
    box.append(element('div', 'lab-row__label', row.label));
    const buttons = element('div', 'lab-row__buttons');
    for (const choice of row.choices) {
      const button = element('button', 'lab-button', choice.label);
      button.type = 'button';
      button.addEventListener('click', () => {
        row.set(choice.value);
        for (const update of updates) update();
        button.blur();
      });
      updates.push(() => button.classList.toggle('is-active', row.get() === choice.value));
      buttons.append(button);
    }
    box.append(buttons);
    root.append(box);
  }
  const stats = element('div', 'lab-stats');
  const hint = element('div', 'lab-hint');
  const cross = element('div', 'lab-cross');
  container.append(root, stats, hint, cross);
  const refresh = () => {
    for (const update of updates) update();
  };
  refresh();
  return {
    root,
    refresh,
    setStats(text) {
      stats.textContent = text;
    },
    setHint(text) {
      hint.textContent = text;
    },
    setVisible(visible) {
      root.hidden = !visible;
      stats.hidden = !visible;
      hint.hidden = !visible;
      cross.hidden = !visible;
    },
  };
}
