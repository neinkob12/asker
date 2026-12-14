import type { Vitals } from '../ego/vitals';
import { downness } from '../ego/vitals';

/**
 * Anzeigen zum Kampf (nur DOM): schmale Lebensleiste, die nur bei weniger als voller Gesundheit auftaucht, roter Rand
 * bei Treffern und Schwarzblende, wenn der Spieler am Boden liegt.
 */
export function createFightUi(container: HTMLElement) {
  const box = document.createElement('div');
  box.className = 'fight-ui';
  const bar = document.createElement('div');
  bar.className = 'fight-health';
  bar.hidden = true;
  const fill = document.createElement('i');
  bar.append(fill);
  const edge = document.createElement('div');
  edge.className = 'fight-edge';
  const fade = document.createElement('div');
  fade.className = 'fight-fade';
  box.append(edge, fade, bar);
  container.append(box);
  return {
    update(v: Vitals) {
      bar.hidden = v.health >= 0.999 && v.down <= 0;
      fill.style.width = `${Math.round(v.health * 100)}%`;
      bar.dataset.low = v.health < 0.35 ? '1' : '0';
      edge.style.opacity = String(Math.min(1, v.flash + (v.health < 0.35 ? 0.2 : 0)));
      fade.style.opacity = String(downness(v) * 0.96);
    },
  };
}
