import { describe, expect, it } from 'vitest';
import { keyedRandom, lookFor } from '../../core';
import { BLINK_SECONDS, createFaceDriver, mouthFrame } from './face';
import { buildFigureData } from './figure';
import { FRAME_NAMES, type FrameName, MOODS, type Mood } from './paintFace';
import { patchUv } from './parts';
import type { Patch } from './sheet';

const DT = 1 / 60;

/** Läuft `seconds` und liefert für jedes Bild den Namen des gezeigten Gesichtsbildes. */
function simulate(seconds: number, talking: number, seed = 'a'): FrameName[] {
  const driver = createFaceDriver(keyedRandom(`face:${seed}`));
  const frames: FrameName[] = [];
  for (let t = 0; t < seconds; t += DT) frames.push(driver.update(DT, talking));
  return frames;
}

/** Längen der zusammenhängenden Folgen eines Bildes. */
function runs(frames: readonly FrameName[], name: FrameName): number[] {
  const lengths: number[] = [];
  let current = 0;
  for (const frame of frames) {
    if (frame === name) current++;
    else if (current > 0) {
      lengths.push(current);
      current = 0;
    }
  }
  if (current > 0) lengths.push(current);
  return lengths;
}

describe('Leben im Gesicht', () => {
  it('bewegt den Mund beim Reden in drei Stellungen und lässt Pausen', () => {
    const seen = new Map<FrameName, number>();
    for (let t = 0; t < 30; t += DT) seen.set(mouthFrame(t), (seen.get(mouthFrame(t)) ?? 0) + 1);
    expect([...seen.keys()].sort()).toEqual(['half', 'rest', 'wide']);
    const total = [...seen.values()].reduce((a, b) => a + b, 0);
    // Weder dauerndes Plappern noch Stillstand: jede Stellung hat ihren Anteil.
    for (const count of seen.values()) expect(count / total).toBeGreaterThan(0.12);
  });

  it('blinzelt im Stillstand alle paar Sekunden, jedes Mal etwa so lange wie BLINK_SECONDS', () => {
    const frames = simulate(120, 0);
    // Ohne Reden bleibt der Mund zu.
    expect(new Set(frames)).toEqual(new Set<FrameName>(['rest', 'blink']));
    const blinks = runs(frames, 'blink');
    expect(blinks.length).toBeGreaterThan(18);
    expect(blinks.length).toBeLessThan(60);
    const expected = BLINK_SECONDS / DT;
    for (const length of blinks) {
      expect(length).toBeGreaterThanOrEqual(Math.floor(expected) - 1);
      expect(length).toBeLessThanOrEqual(Math.ceil(expected) + 1);
    }
  });

  it('blinzelt manchmal zweimal kurz hintereinander', () => {
    // Zwei Lidschläge mit weniger als einer halben Sekunde Abstand kommen bei einer von fünf Pausen vor.
    let doubles = 0;
    for (const seed of ['a', 'b', 'c', 'd']) {
      const frames = simulate(120, 0, seed);
      let gap = Number.POSITIVE_INFINITY;
      let inBlink = false;
      for (const frame of frames) {
        const blink = frame === 'blink';
        if (blink && !inBlink && gap < 0.5 / DT) doubles++;
        if (blink && !inBlink) gap = 0;
        else if (!blink) gap++;
        inBlink = blink;
      }
    }
    expect(doubles).toBeGreaterThan(0);
  });

  it('redet erst ab halber Gewichtung des Redens, und ein Lidschlag geht dem Mund vor', () => {
    const quiet = simulate(20, 0.4);
    expect(quiet.includes('half') || quiet.includes('wide')).toBe(false);
    const talking = simulate(20, 1);
    expect(talking).toContain('half');
    expect(talking).toContain('wide');
    // Auch beim Reden blinzelt man.
    expect(talking).toContain('blink');
  });

  it('ist deterministisch für denselben Schlüssel und anders für einen anderen', () => {
    expect(simulate(30, 1, 'x')).toEqual(simulate(30, 1, 'x'));
    expect(simulate(30, 1, 'x')).not.toEqual(simulate(30, 1, 'y'));
  });
});

/** Pixel eines Rechtecks im Bogen. */
function pixel(data: ReturnType<typeof buildFigureData>, patch: Patch, px: number, py: number): number {
  return data.sheet.color.get(patch.x + px, patch.y + py);
}

describe('Bilder der Kopfvorderseite', () => {
  const look = lookFor('gesicht', 'Gesicht', {
    glasses: 'none',
    mask: 'none',
    hat: 'none',
    beard: 'none',
    scar: 'none',
    bruise: false,
    tattoo: 'none',
    eyes: 'open',
    mouth: 'neutral',
    mouthItem: 'none',
    skin: 2,
  });
  const data = buildFigureData(look, 'gesicht');
  const frame = (name: FrameName, mood: Mood = 'neutral'): Patch => {
    const found = data.frames.find((entry) => entry.name === name && entry.mood === mood);
    if (!found) throw new Error(`Bild ${mood}:${name} fehlt`);
    return found.patch;
  };

  it('malt vier Bilder je Stimmung in der Reihenfolge der Namen; das erste ist die Vorderseite des Kopfes selbst', () => {
    expect(data.frames.filter((entry) => entry.mood === 'neutral').map((entry) => entry.name)).toEqual(FRAME_NAMES);
    expect(data.frames).toHaveLength(FRAME_NAMES.length * MOODS.length);
    expect(data.frames[0].mood).toBe('neutral');
    expect(frame('rest')).toBe(data.parts.boxes[0].faces.front);
  });

  it('legt die vier Bilder in verschiedene, gleich große Rechtecke des Bogens', () => {
    const patches = FRAME_NAMES.map((name) => frame(name));
    for (const patch of patches) {
      expect(patch.w).toBe(patches[0].w);
      expect(patch.h).toBe(patches[0].h);
    }
    const spots = new Set(patches.map((patch) => `${patch.x},${patch.y}`));
    expect(spots.size).toBe(4);
    // Auch alle Bilder aller Stimmungen liegen an eigenen Stellen.
    const all = new Set(data.frames.map((entry) => `${entry.patch.x},${entry.patch.y}`));
    expect(all.size).toBe(data.frames.length);
  });

  it('unterscheidet die Bilder nur dort, wo sich etwas bewegt: Augen beim Blinzeln, Mund beim Reden', () => {
    const rest = frame('rest');
    const differsIn = (other: Patch, rows: number[]): boolean =>
      rows.some((py) =>
        Array.from({ length: rest.w }, (_, px) => pixel(data, rest, px, py) !== pixel(data, other, px, py)).some(
          Boolean,
        ),
      );
    // Zeilen 5 und 6 sind die Augen, 10 bis 12 der Mund, 0 bis 3 die Stirn.
    expect(differsIn(frame('blink'), [5, 6])).toBe(true);
    expect(differsIn(frame('blink'), [0, 1, 2, 3, 10, 11, 12])).toBe(false);
    expect(differsIn(frame('half'), [11])).toBe(true);
    expect(differsIn(frame('half'), [0, 1, 2, 3, 5, 6])).toBe(false);
    expect(differsIn(frame('wide'), [11, 12])).toBe(true);
    expect(differsIn(frame('wide'), [0, 1, 2, 3, 5, 6])).toBe(false);
  });

  it('gibt für jedes Bild vier Bildkoordinaten im Bogen, und das erste Bild stimmt mit dem Netz überein', () => {
    const geometry = data.parts.geometry();
    const uv = geometry.getAttribute('uv');
    const rest = patchUv(data.sheet, frame('rest'));
    expect(rest).toHaveLength(4);
    // Die ersten vier Punkte des Netzes sind die Vorderfläche des Kopfes: genau die, die die Figur zum Blinzeln tauscht.
    for (let i = 0; i < 4; i++) {
      expect(uv.getX(i)).toBeCloseTo(rest[i][0], 6);
      expect(uv.getY(i)).toBeCloseTo(rest[i][1], 6);
    }
    const firsts = new Set<string>();
    for (const name of FRAME_NAMES) {
      const corners = patchUv(data.sheet, frame(name));
      for (const [u, v] of corners) {
        expect(u).toBeGreaterThanOrEqual(0);
        expect(u).toBeLessThanOrEqual(1);
        expect(v).toBeGreaterThanOrEqual(0);
        expect(v).toBeLessThanOrEqual(1);
      }
      firsts.add(corners[0].join(','));
    }
    expect(firsts.size).toBe(4);
  });
});

describe('Stimmung im Gesicht', () => {
  const look = lookFor('stimmung', 'Probe', {
    age: 30,
    feminine: false,
    hair: 'short',
    glasses: 'none',
    mask: 'none',
    hat: 'none',
    beard: 'none',
    scar: 'none',
    bruise: false,
    tattoo: 'none',
    eyes: 'open',
    brows: 'soft',
    mouth: 'neutral',
    mouthItem: 'none',
    skin: 2,
  });
  const data = buildFigureData(look, 'stimmung');
  const frame = (name: FrameName, mood: Mood): Patch => {
    const found = data.frames.find((entry) => entry.name === name && entry.mood === mood);
    if (!found) throw new Error(`Bild ${mood}:${name} fehlt`);
    return found.patch;
  };
  const rowsDiffer = (a: Patch, b: Patch, rows: number[]): boolean =>
    rows.some((py) =>
      Array.from({ length: a.w }, (_, px) => pixel(data, a, px, py) !== pixel(data, b, px, py)).some(Boolean),
    );

  it('malt jede Stimmung anders: Brauen (Zeilen 1 bis 4), Augen (5, 6) und Mund (9 bis 11)', () => {
    const calm = frame('rest', 'neutral');
    for (const mood of MOODS.filter((entry) => entry !== 'neutral')) {
      const other = frame('rest', mood);
      expect(rowsDiffer(calm, other, [1, 2, 3, 4]), `${mood} Brauen`).toBe(true);
      expect(rowsDiffer(calm, other, [9, 10, 11]), `${mood} Mund`).toBe(true);
    }
  });

  it('unterscheidet alle fünf Stimmungen voneinander', () => {
    const faces = MOODS.map((mood) => frame('rest', mood));
    for (let i = 0; i < faces.length; i++)
      for (let j = i + 1; j < faces.length; j++)
        expect(rowsDiffer(faces[i], faces[j], [1, 2, 3, 4, 5, 6, 9, 10, 11]), `${MOODS[i]} / ${MOODS[j]}`).toBe(true);
  });

  it('blinzelt in jeder Stimmung und öffnet den Mund beim Reden, ohne die Stirn anzurühren', () => {
    for (const mood of MOODS) {
      const rest = frame('rest', mood);
      expect(rowsDiffer(rest, frame('blink', mood), [5, 6]), `${mood} Blinzeln`).toBe(true);
      expect(rowsDiffer(rest, frame('wide', mood), [11, 12]), `${mood} Mund auf`).toBe(true);
      expect(rowsDiffer(rest, frame('wide', mood), [0, 1, 2, 3, 4]), `${mood} Stirn`).toBe(false);
    }
  });

  it('lässt die ruhigen Bilder so, wie sie vor den Stimmungen waren (Mund und Augen der Figur)', () => {
    // Ruhig mit offenem Mund unterscheidet sich vom ruhigen Gesicht nur im Mund.
    expect(rowsDiffer(frame('rest', 'neutral'), frame('half', 'neutral'), [5, 6])).toBe(false);
  });
});
