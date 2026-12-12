import { describe, expect, it } from 'vitest';
import { shade } from '../textures/pixels';
import { edge, liftDark } from './paintKit';

const channels = (color: number): [number, number, number] => [(color >> 16) & 255, (color >> 8) & 255, color & 255];
const average = (color: number): number => channels(color).reduce((a, b) => a + b, 0) / 3;

describe('Farben für Dunkles', () => {
  it('hellt sehr dunkle Farben auf und lässt alles ab mittlerer Helligkeit in Ruhe', () => {
    const black = 0x1b1b20;
    expect(average(liftDark(black))).toBeGreaterThan(average(black) + 8);
    for (const color of [0x565c66, 0xbf9834, 0x4f5a3e]) expect(liftDark(color)).toBe(color);
    // Das dunkle Blau der Palette (0x22304c) liegt knapp unter der Grenze und rückt nur ein wenig hoch.
    expect(average(liftDark(0x22304c)) - average(0x22304c)).toBeLessThan(6);
  });

  it('bleibt dunkel genug, um noch als Schwarz zu lesen, und wird mit der Helligkeit des Ausgangs nie dunkler', () => {
    expect(average(liftDark(0x000000))).toBeLessThan(0x50);
    for (let value = 0; value <= 0x40; value += 4) {
      const color = (value << 16) | (value << 8) | value;
      expect(average(liftDark(color))).toBeGreaterThanOrEqual(value);
    }
  });

  it('hellt Haare in einem eigenen Ton auf (wärmer als die Kleidung)', () => {
    const hair = liftDark(0x1a1514, 0x4a4036);
    const cloth = liftDark(0x1a1514);
    expect(channels(hair)[0]).toBeGreaterThan(channels(cloth)[0] - 1);
    expect(hair).not.toBe(cloth);
  });

  it('edge dunkelt unter 1 wie shade und hellt darüber Richtung Weiß auf', () => {
    expect(edge(0x808080, 0.7)).toBe(shade(0x808080, 0.7));
    expect(edge(0x808080, 1)).toBe(0x808080);
    // Auch bei fast Schwarz ist ein Zug von 1,2 zu sehen (Multiplizieren zeigte dort nichts).
    expect(average(edge(0x20202a, 1.2))).toBeGreaterThan(average(0x20202a) + 14);
    expect(edge(0xffffff, 2)).toBe(0xffffff);
  });
});
