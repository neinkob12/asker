// Bildschirm des Handys in der Hand (60 × 126 Pixel, wie ein kleines Bild vom Startbildschirm des Spiel-Handys):
// schwarzer Grund, Uhrzeit, eine Nachricht, drei Apps im Dock. Erfundene Inhalte, nur zum Ansehen im Stil-Labor.

import { mix, PixelCanvas, shade, textWidth } from '../textures/pixels';

export const PHONE_SCREEN = { w: 60, h: 126 } as const;

/** Uhrzeit und Wochentag der Tageszeiten im Labor (Handy und Anzeige zeigen dasselbe), dazu der nächste Termin. */
export const LAB_TIMES = {
  night: { time: '23:47', day: 'Freitag', next: '23:50' },
  dusk: { time: '19:42', day: 'Freitag', next: '19:55' },
  day: { time: '13:20', day: 'Samstag', next: '13:30' },
} as const;

const BLUE = 0x2f7df6;
const GREEN = 0x34c759;
const ORANGE = 0xf29b2c;
const GRAY = 0x8e8e96;
const WHITE = 0xf2f2f4;

/** Abgerundetes Rechteck aus Pixeln (Ecken abgeschnitten). */
function round(canvas: PixelCanvas, x: number, y: number, w: number, h: number, color: number, r = 2): void {
  canvas.rect(x + r, y, w - 2 * r, h, color);
  canvas.rect(x, y + r, w, h - 2 * r, color);
  canvas.rect(x + 1, y + 1, w - 2, h - 2, color);
}

export function drawPhoneScreen(time = '23:47', weekday = 'Freitag'): PixelCanvas {
  const c = new PixelCanvas(PHONE_SCREEN.w, PHONE_SCREEN.h);
  c.fill(0x050508);
  // Uhrzeit und Tag.
  c.text(time, Math.round((c.w - textWidth(time, 2)) / 2), 12, WHITE, 2);
  c.text(weekday, Math.round((c.w - textWidth(weekday)) / 2), 31, GRAY);

  // Eine Nachricht: Kopf mit blauem Symbol und App, vor einer Minute, darunter Name und zwei Zeilen Text
  // (die Pixelschrift ist 5 × 7 und braucht 6 Pixel pro Zeichen).
  round(c, 3, 42, 54, 44, 0x1d1d23, 3);
  round(c, 6, 46, 9, 9, BLUE, 2);
  round(c, 8, 48, 5, 4, WHITE, 1);
  c.text('Chat', 18, 47, GRAY);
  c.text('1m', 43, 47, shade(GRAY, 0.8));
  c.text('Hein', 6, 58, WHITE);
  c.text('Bin am', 6, 66, mix(WHITE, 0x050508, 0.35));
  c.text('Tor', 6, 74, mix(WHITE, 0x050508, 0.35));
  // Dock: drei Apps (Chat, Lieferanten, Personal) und der Strich unten; rechts unten liegt der Daumen auf dem Bildschirm.
  const dock: Array<[number, (x: number, y: number) => void]> = [
    [
      BLUE,
      (x, y) => {
        round(c, x + 2, y + 2, 7, 5, WHITE, 1);
        c.rect(x + 3, y + 7, 2, 2, WHITE);
      },
    ],
    [
      ORANGE,
      (x, y) => {
        c.rect(x + 2, y + 3, 7, 5, WHITE);
        c.rect(x + 2, y + 5, 7, 1, ORANGE);
      },
    ],
    [
      GREEN,
      (x, y) => {
        c.rect(x + 4, y + 2, 3, 3, WHITE);
        c.rect(x + 3, y + 6, 5, 3, WHITE);
      },
    ],
  ];
  dock.forEach(([color, glyph], i) => {
    const x = 4 + i * 14;
    round(c, x, 96, 11, 11, color, 3);
    glyph(x, 96);
  });
  c.rect(20, 120, 20, 2, shade(WHITE, 0.8));
  return c;
}
