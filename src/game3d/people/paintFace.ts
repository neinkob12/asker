// Gesicht der Figur aus dem Code: Haut, Nase und Ohren als echte Quader, Augen, Mund, Bart, Narben, Brille, Maske. Das
// Gesicht ist 12 × 14 Pixel groß (anderthalb Zentimeter pro Pixel): Augen drei Pixel breit, Mund vier. Wer mehr zeigen
// will (Narbe, Veilchen, Goldzahn), setzt einzelne Pixel.
//
// Die Vorderseite des Kopfes gibt es in vier Bildern: in Ruhe, beim Blinzeln und mit halb und ganz offenem Mund, und das
// für jede Stimmung (neutral, froh, wütend, ängstlich, traurig). Die Figur tauscht zur Laufzeit nur die Bildkoordinaten
// der vier Ecken (face.ts), alles andere bleibt gleich.

import { type Color, mix, shade } from '../textures/pixels';
import { DARK, fill, frontCols, GOLD, type PaintContext, pickWeighted, sideList, WHITE } from './paintKit';
import type { Patch } from './sheet';

/** Stimmung im Gesicht: Brauen, Augen und Mund zeigen sie, der Rest bleibt gleich. */
export const MOODS = ['neutral', 'happy', 'angry', 'scared', 'sad'] as const;
export type Mood = (typeof MOODS)[number];

export const MOOD_LABELS: Record<Mood, string> = {
  neutral: 'Ruhig',
  happy: 'Froh',
  angry: 'Wütend',
  scared: 'Ängstlich',
  sad: 'Traurig',
};

/** Zustand des Gesichts in einem Bild: Augen offen oder zu, Mund zu, halb oder ganz offen, dazu die Stimmung. */
export interface FaceState {
  blink: boolean;
  mouth: 0 | 1 | 2;
  mood: Mood;
}

export type FrameName = 'rest' | 'blink' | 'half' | 'wide';

/** Die vier Bilder der Kopfvorderseite in der Reihenfolge der Namen (Augen und Mund; die Stimmung kommt dazu). */
const PHASES: Record<FrameName, Pick<FaceState, 'blink' | 'mouth'>> = {
  rest: { blink: false, mouth: 0 },
  blink: { blink: true, mouth: 0 },
  half: { blink: false, mouth: 1 },
  wide: { blink: false, mouth: 2 },
};
export const FRAME_NAMES = Object.keys(PHASES) as FrameName[];

export function frameState(name: FrameName, mood: Mood): FaceState {
  return { ...PHASES[name], mood };
}

export interface FaceFrame {
  name: FrameName;
  mood: Mood;
  patch: Patch;
}

/** Festgelegte Einzelheiten, die in jedem Bild gleich sein müssen (Farbe der Iris, Fassung der Brille). */
interface FaceStyle {
  iris: Color;
  frame: Color;
}

const EYE_WHITE = 0xe2ded4;
const MOUTH_INSIDE = 0x3a1414;
const MASK_COLORS = { ffp: 0xd8e2e8, tube: 0x30343c, balaclava: 0x1e1e22 } as const;

/** Farbe, in der Nase und Gesicht bei Maske oder Sturmhaube erscheinen (null: Haut). */
function coveringColor(ctx: PaintContext): Color | null {
  if (ctx.look.hat === 'balaclava') return MASK_COLORS.balaclava;
  if (ctx.look.mask === 'none') return null;
  return MASK_COLORS[ctx.look.mask];
}

function styleOf(ctx: PaintContext): FaceStyle {
  const { look, detail } = ctx;
  const light = look.skin <= 2;
  const iris = pickWeighted<Color>(detail, [
    [0x3a2418, light ? 5 : 11],
    [0x3a5a86, light ? 3 : 0.3],
    [0x3f6a45, light ? 1.4 : 0.3],
    [0x5a6068, light ? 1 : 0.2],
  ]);
  const frame = pickWeighted<Color>(detail, [
    [DARK, 2.5],
    [0x3a3c48, 2.5],
    [0x5a3a22, 2.5],
    [0xb59a4a, look.glasses === 'round' ? 3 : 0.8],
    [0x9aa0a8, 1.5],
    [0x8a2a2a, look.feminine ? 1 : 0.3],
  ]);
  return { iris, frame };
}

// ------------------------------------------------------------------------------------------------------ Kopf und Bilder

/** Malt Kopf, Nase und Ohren und gibt die Bilder der Vorderseite zurück (vier je Stimmung) (das erste ist die Vorderseite selbst). */
export function paintFace(ctx: PaintContext): FaceFrame[] {
  const { body, rng, skin } = ctx;
  fill(body.head, skin, rng, 0.04);
  fill(body.neck, shade(skin, 0.9), rng, 0.04);
  const h = body.head.faces;
  const f = h.front;
  const w = f.w;

  // Kinn und Unterkiefer liegen im Schatten, die Stirn ist heller.
  f.tone(0, f.h - 2, w, 2, 0.9);
  f.tone(0, 0, w, 3, 1.04);
  for (const [patch] of sideList(h)) patch.tone(0, patch.h - 2, patch.w, 2, 0.88);
  h.back.tone(0, h.back.h - 2, h.back.w, 2, 0.88);

  paintBeard(ctx);
  paintNose(ctx);
  paintEars(ctx);
  paintSides(ctx);

  // Haut und Bart sind gemalt: Davon gehen alle Bilder aus, jedes bekommt dann seine Augen und seinen Mund.
  const style = styleOf(ctx);
  const frames: FaceFrame[] = [{ name: 'rest', mood: 'neutral', patch: f }];
  for (const mood of MOODS) {
    for (const name of FRAME_NAMES) {
      if (mood === 'neutral' && name === 'rest') continue;
      const patch = ctx.parts.sheet.patch(f.w, f.h);
      patch.copyFrom(f);
      frames.push({ name, mood, patch });
    }
  }
  for (const frame of frames) paintFront(ctx, frame.patch, frameState(frame.name, frame.mood), style);
  return frames;
}

/** Alles auf der Vorderseite, was vom Zustand abhängt oder darüberliegt. */
function paintFront(ctx: PaintContext, f: Patch, state: FaceState, style: FaceStyle): void {
  paintEyes(ctx, f, state, style);
  paintMouth(ctx, f, state);
  paintMarks(ctx, f);
  paintGlasses(ctx, f, style);
  paintMask(ctx, f);
}

/** Sturmhaube: die ganze Vorderseite aus Wolle mit einem Schlitz für die Augen (in jedem Bild neu). */
export function paintBalaclava(ctx: PaintContext, frames: readonly FaceFrame[]): void {
  const { body, rng, skin } = ctx;
  const wool = MASK_COLORS.balaclava;
  const h = body.head.faces;
  for (const patch of [h.back, h.px, h.nx, h.top]) {
    patch.fill(wool);
    patch.grain(rng, 0.1);
  }
  const style = styleOf(ctx);
  for (const frame of frames) {
    const f = frame.patch;
    f.fill(wool);
    f.grain(rng, 0.1);
    // Augenschlitz: ein Streifen Haut, die Augen kommen neu darauf.
    f.rect(1, 4, f.w - 2, 4, skin);
    paintEyes(ctx, f, frameState(frame.name, frame.mood), style);
  }
  for (const [patch, isLeft] of sideList(h)) patch.rect(frontCols(patch, isLeft, 3), 4, 3, 4, skin);
}

// ---------------------------------------------------------------------------------------------------- Nase und Ohren

function paintNose(ctx: PaintContext): void {
  const { body, skin, rng } = ctx;
  const nose = body.nose.faces;
  const covered = coveringColor(ctx);
  for (const patch of [nose.front, nose.back, nose.px, nose.nx, nose.top]) {
    patch.fill(covered ?? skin);
    patch.grain(rng, 0.03);
  }
  if (covered !== null) return;
  // Der Rücken fängt Licht, unten sitzen die Nasenlöcher, an den Seiten liegt Schatten.
  nose.front.tone(0, 0, nose.front.w, 1, 1.08);
  nose.front.set(0, nose.front.h - 1, shade(skin, 0.78));
  nose.front.set(nose.front.w - 1, nose.front.h - 1, shade(skin, 0.78));
  for (const patch of [nose.px, nose.nx]) patch.tone(0, patch.h - 1, patch.w, 1, 0.86);
}

function paintEars(ctx: PaintContext): void {
  const { look, body, skin, rng } = ctx;
  if (!body.ear) return;
  const ring = look.earring;
  [body.ear, body.earRight].forEach((ear, i) => {
    if (!ear) return;
    const isLeft = i === 0;
    fill(ear, shade(skin, 0.97), rng, 0.04);
    // Die Ohrmuschel: innen ein dunkleres Stück auf der Außenseite.
    const outer = isLeft ? ear.faces.px : ear.faces.nx;
    outer.rect(1, 1, 1, Math.max(1, outer.h - 2), shade(skin, 0.76));
    const wearsIt = ring === 'hoops' || ((ring === 'stud' || ring === 'hoop') && isLeft);
    if (!wearsIt) return;
    if (ring === 'stud') {
      outer.set(1, outer.h - 1, GOLD);
      return;
    }
    // Creole: ein dünner goldener Ring unter dem Ohrläppchen (ein Rahmen mit dunklem Loch in der Mitte).
    const hoop = ctx.parts.box('head', [ear.at[0], ear.at[1] - ear.size[1] / 2 - 1.2, ear.at[2]], [0.8, 3.6, 2.6]);
    for (const patch of [hoop.faces.front, hoop.faces.back, hoop.faces.top]) patch.fill(GOLD);
    for (const patch of [hoop.faces.px, hoop.faces.nx]) {
      patch.fill(GOLD);
      patch.rect(1, 1, Math.max(1, patch.w - 2), patch.h - 2, shade(skin, 0.5));
    }
  });
}

/** Dinge an den Seiten des Kopfes, die in allen vier Bildern gleich sind: Tätowierung an der Schläfe, Hals, Bügel. */
function paintSides(ctx: PaintContext): void {
  const { look, body } = ctx;
  const h = body.head.faces;
  if (look.tattoo === 'face') {
    for (const [patch, isLeft] of sideList(h)) {
      const x = frontCols(patch, isLeft, 5) + 1;
      patch.set(x, 3, 0x2a3a6a);
      patch.set(x + 1, 4, 0x2a3a6a);
      patch.set(x, 5, 0x2a3a6a);
    }
  }
  if (look.tattoo === 'neck') {
    const neck = body.neck.faces;
    const ink = 0x2a3a5a;
    for (const patch of [neck.front, neck.px, neck.nx]) {
      patch.set(1, 1, ink);
      patch.set(2, 2, ink);
      patch.set(3, 1, ink);
      patch.set(4, 2, ink);
    }
  }
  // Brillenbügel und Maske reichen an den Seiten nach hinten.
  const eyeY = 5;
  if (look.glasses !== 'none') {
    for (const [patch, isLeft] of sideList(h)) patch.rect(frontCols(patch, isLeft, 7), eyeY, 7, 1, DARK);
  }
  const covered = look.mask !== 'none' ? MASK_COLORS[look.mask] : null;
  if (covered !== null) {
    const ffp = look.mask === 'ffp';
    const top = ffp ? 7 : 8;
    for (const [patch, isLeft] of sideList(h)) {
      patch.rect(frontCols(patch, isLeft, 5), top, 5, patch.h - top, covered);
      if (ffp) patch.rect(0, top - 1, patch.w, 1, 0xaab4ba);
    }
  }
}

// ------------------------------------------------------------------------------------------------------ Augen und Mund

function paintEyes(ctx: PaintContext, f: Patch, state: FaceState, style: FaceStyle): void {
  const { look, skin, hair } = ctx;
  const { mood } = state;
  const cx = f.w / 2;
  const eyeY = 5;
  const left = Math.round(cx - 1 - 3);
  const right = Math.round(cx + 1);
  const browColor = mix(shade(hair, 0.75), skin, look.brows === 'soft' ? 0.25 : 0);
  const lid = mix(skin, 0x2a1810, 0.5);
  // Hinter Gläsern nimmt das Weiße den Ton der getönten Scheibe an: Sonst bilden Rahmen, Weiß und Iris abwechselnd helle
  // und dunkle Streifen wie ein Strichcode.
  const white = look.glasses === 'none' || look.glasses === 'sun' ? EYE_WHITE : mix(skin, 0xd6e0ea, 0.5);
  for (const x of [left, right]) {
    const outer = x === left ? x : x + 2;
    if (state.blink) {
      // Lid zu: eine dunkle Linie, bei Frauen mit Wimpern.
      f.rect(x, eyeY + 1, 3, 1, mix(skin, 0x1a1008, 0.62));
    } else if (mood === 'scared') {
      // Weit aufgerissen: eine Zeile mehr Weiß, die Iris klein in der Mitte.
      f.rect(x, eyeY - 1, 3, 3, white);
      f.set(x + 1, eyeY, style.iris);
      f.set(x + 1, eyeY + 1, style.iris);
    } else if (look.eyes === 'narrow' || mood === 'angry' || mood === 'happy') {
      f.rect(x, eyeY + 1, 3, 1, white);
      f.set(x + 1, eyeY + 1, style.iris);
    } else {
      f.rect(x, eyeY, 3, 2, white);
      f.rect(x + 1, eyeY, 1, 2, style.iris);
    }
    if (!state.blink) {
      if (mood === 'angry') f.rect(x, eyeY, 3, 1, lid);
      if (mood === 'happy') {
        // Wangen drücken von unten: das Auge ist ein Spalt, darunter hebt sich die Haut.
        f.rect(x, eyeY, 3, 1, mix(skin, 0x2a1810, 0.3));
        f.rect(x, eyeY + 2, 3, 1, mix(skin, 0xffffff, 0.12));
        // Rote Wangen.
        f.set(x === left ? x - 1 : x + 3, eyeY + 3, mix(skin, 0xc0504a, 0.35));
      }
      if (mood === 'sad') {
        // Das obere Lid hängt auf der Außenseite, die Ränder sind gerötet.
        f.set(outer, eyeY, lid);
        f.set(x + 1, eyeY, lid);
        f.rect(x, eyeY + 2, 3, 1, mix(skin, 0xb04a4a, 0.4));
      }
    } else if (mood === 'happy') {
      // Lachende Augen: ein kleiner Bogen nach oben.
      const ink = mix(skin, 0x1a1008, 0.62);
      f.rect(x, eyeY + 1, 3, 1, skin);
      f.set(x, eyeY + 1, ink);
      f.set(x + 1, eyeY, ink);
      f.set(x + 2, eyeY + 1, ink);
    }
    if (look.eyes === 'heavy' && mood !== 'angry') f.rect(x, eyeY - 1, 3, 1, lid);
    if (look.eyes === 'rings') f.rect(x, eyeY + 2, 3, 1, mix(skin, 0x4a2c3a, 0.45));
    if (look.feminine) f.rect(x - 1, eyeY - 1, 3 + 2, 1, mix(skin, 0x1a1210, 0.7));
  }
  const row = look.eyes === 'heavy' ? eyeY - 3 : eyeY - 2;
  if (mood !== 'neutral') {
    paintMoodBrows(f, mood, left, right, row, browColor, look.brows === 'heavy');
    return;
  }
  // Brauen.
  if (look.brows === 'heavy') {
    f.rect(left, row - 1, 3, 2, browColor);
    f.rect(right, row - 1, 3, 2, browColor);
  } else if (look.brows === 'hard') {
    f.rect(left, row - 1, 2, 1, browColor);
    f.set(left + 2, row, browColor);
    f.set(right, row, browColor);
    f.rect(right + 1, row - 1, 2, 1, browColor);
    f.set(left, row, browColor);
    f.set(right + 2, row, browColor);
  } else {
    f.rect(left, row, 3, 1, browColor);
    f.rect(right, row, 3, 1, browColor);
  }
}

/** Brauen je Stimmung: wütend fallen sie zur Mitte, ängstlich und traurig steigen sie innen, froh sind sie leicht gehoben. */
function paintMoodBrows(
  f: Patch,
  mood: Mood,
  left: number,
  right: number,
  row: number,
  color: Color,
  heavy: boolean,
): void {
  // Pro Auge Pixel von außen nach innen (dx 0..2) mit der Zeile relativ zu `row`.
  const shapes: Record<Exclude<Mood, 'neutral'>, readonly [number, number][]> = {
    angry: [
      [0, -1],
      [1, 0],
      [2, 1],
    ],
    scared: [
      [0, -1],
      [1, -2],
      [2, -2],
    ],
    sad: [
      [0, 0],
      [1, -1],
      [2, -2],
    ],
    happy: [
      [0, -1],
      [1, -2],
      [2, -1],
    ],
  };
  const place = (x: number, dx: number, dy: number): void => {
    f.set(x + dx, row + dy, color);
    if (heavy) f.set(x + dx, row + dy + 1, color);
  };
  for (const [dx, dy] of shapes[mood as Exclude<Mood, 'neutral'>]) {
    place(left, dx, dy);
    // Rechts gespiegelt: innen ist links vom Auge.
    place(right, 2 - dx, dy);
  }
}

function paintMouth(ctx: PaintContext, f: Patch, state: FaceState): void {
  const { look, skin } = ctx;
  const x = Math.round(f.w / 2 - 2);
  const lip = mix(skin, look.feminine ? 0xa23a52 : 0x8a3a38, look.feminine ? 0.7 : 0.5);
  const dark = shade(lip, 0.7);
  switch (state.mood) {
    case 'happy':
      // Lächeln: Mundwinkel nach oben; wer ohnehin grinst, grinst breiter.
      if (look.mouth === 'grin') {
        paintGrin(look, f, x, lip);
        f.set(x - 1, 10, lip);
        f.set(x + 4, 10, lip);
      } else {
        f.rect(x, 10, 4, 1, lip);
        f.set(x - 1, 9, lip);
        f.set(x + 4, 9, lip);
      }
      break;
    case 'angry':
      // Zusammengebissen: ein dunkler Strich, die Winkel fallen.
      f.rect(x, 10, 4, 1, dark);
      f.rect(x + 1, 10, 2, 1, mix(WHITE, dark, 0.35));
      f.set(x - 1, 11, dark);
      f.set(x + 4, 11, dark);
      break;
    case 'scared':
      // Ein kleines O.
      f.rect(x + 1, 10, 2, 2, MOUTH_INSIDE);
      f.set(x, 10, lip);
      f.set(x + 3, 10, lip);
      break;
    case 'sad':
      f.rect(x + 1, 10, 2, 1, dark);
      f.set(x, 11, dark);
      f.set(x + 3, 11, dark);
      f.set(x - 1, 12, dark);
      f.set(x + 4, 12, dark);
      break;
    default:
      paintNeutralMouth(look, f, x, lip, dark);
  }
  if (state.mouth === 0) return;
  if (state.mood === 'scared') {
    // Das O öffnet sich nach unten.
    f.rect(x + 1, 12, 2, 1, MOUTH_INSIDE);
    if (state.mouth === 2) f.rect(x, 11, 4, 1, MOUTH_INSIDE);
    return;
  }
  // Offener Mund: unter der Oberlippe ein dunkler Streifen (halb) bzw. breiter mit der Unterlippe darunter (ganz). Wer
  // die Zähne zeigt, zeigt sie weiter: Die Zeile darunter öffnet sich.
  f.rect(x + 1, 11, 2, 1, MOUTH_INSIDE);
  if (state.mouth === 2) {
    f.rect(x, 11, 4, 1, MOUTH_INSIDE);
    f.rect(x + 1, 12, 2, 1, lip);
  }
}

function paintGrin(look: PaintContext['look'], f: Patch, x: number, lip: Color): void {
  f.rect(x, 10, 4, 1, WHITE);
  f.rect(x, 11, 4, 1, lip);
  if (look.teeth === 'gold') f.rect(x + 1, 10, 2, 1, GOLD);
  if (look.teeth === 'grill') {
    f.rect(x, 10, 4, 1, 0xc8ccd8);
    f.set(x + 1, 10, 0x8c90a0);
    f.set(x + 3, 10, 0x8c90a0);
  }
}

function paintNeutralMouth(look: PaintContext['look'], f: Patch, x: number, lip: Color, dark: Color): void {
  switch (look.mouth) {
    case 'neutral':
      f.rect(x, 10, 4, 1, lip);
      break;
    case 'hard':
      f.rect(x, 10, 4, 1, dark);
      f.set(x - 1, 11, dark);
      f.set(x + 4, 11, dark);
      break;
    case 'grin':
      paintGrin(look, f, x, lip);
      f.set(x - 1, 9, lip);
      f.set(x + 4, 9, lip);
      break;
    case 'smirk':
      f.rect(x, 10, 4, 1, lip);
      f.set(x + 4, 9, lip);
      break;
    case 'tired':
      f.rect(x, 10, 4, 1, shade(lip, 0.9));
      f.set(x, 11, dark);
      f.set(x + 3, 11, dark);
      break;
  }
}

// -------------------------------------------------------------------------------------------- Bart, Narben, Brille, Maske

function paintBeard(ctx: PaintContext): void {
  const { look, body, hair } = ctx;
  if (look.beard === 'none') return;
  const h = body.head.faces;
  const f = h.front;
  const w = f.w;
  const cx = Math.floor(w / 2);
  const color = mix(hair, 0x2a2420, 0.15);
  const cheek = (rows: [number, number], cols: number) => {
    for (const [patch, isLeft] of sideList(h))
      patch.rect(frontCols(patch, isLeft, cols), rows[0], cols, rows[1], color);
  };
  switch (look.beard) {
    case 'stubble':
      f.blendRect(0, 8, w, 6, hair, 0.3);
      for (const [patch] of sideList(h)) patch.blendRect(0, 8, patch.w, 6, hair, 0.3);
      break;
    case 'moustache':
      f.rect(cx - 3, 9, 6, 1, color);
      break;
    case 'goatee':
      f.rect(cx - 3, 9, 6, 1, color);
      f.rect(cx - 2, 11, 4, 3, color);
      break;
    case 'full':
      f.rect(0, 8, w, 6, color);
      f.rect(0, 7, 2, 1, color);
      f.rect(w - 2, 7, 2, 1, color);
      cheek([7, 7], 6);
      break;
    case 'chinstrap':
      f.rect(0, 11, 2, 3, color);
      f.rect(w - 2, 11, 2, 3, color);
      f.rect(2, 13, w - 4, 1, color);
      cheek([11, 3], 6);
      break;
  }
}

function paintMarks(ctx: PaintContext, f: Patch): void {
  const { look, skin } = ctx;
  const cx = f.w / 2;
  const left = Math.round(cx - 4);
  const right = Math.round(cx + 1);
  const eyeY = 5;
  const pink = mix(skin, 0xe29a9a, 0.65);
  if (look.scar === 'cheek') {
    f.set(left, 8, pink);
    f.set(left + 1, 9, pink);
    f.set(left + 2, 10, pink);
  } else if (look.scar === 'brow') {
    f.rect(left + 1, 2, 1, 4, pink);
  } else if (look.scar === 'lip') {
    f.rect(Math.round(cx + 2), 9, 1, 3, pink);
  }
  if (look.bruise) f.blendRect(right - 1, eyeY - 1, 5, 4, 0x5a3a78, 0.55);
  if (look.tattoo === 'tear') f.set(left + 1, eyeY + 3, 0x2a3a6a);
}

function paintGlasses(ctx: PaintContext, f: Patch, style: FaceStyle): void {
  const { look, skin } = ctx;
  if (look.glasses === 'none') return;
  const cx = f.w / 2;
  const left = Math.round(cx - 4);
  const right = Math.round(cx + 1);
  const eyeY = 5;
  for (const x of [left, right]) {
    if (look.glasses === 'round' || look.glasses === 'square') {
      // Gläser leicht getönt, mit einem Glanzpunkt oben links; der Rahmen in der Farbe der Fassung.
      f.blendRect(x, eyeY, 3, 2, 0x6f86a0, 0.34);
      f.blend(x, eyeY, 0xffffff, 0.25);
      if (look.glasses === 'round') {
        // Runde Gläser: ein ganzer Ring, die Ecken wieder weg.
        f.frame(x - 1, eyeY - 1, 5, 4, style.frame);
        for (const [px, py] of [
          [x - 1, eyeY - 1],
          [x + 3, eyeY - 1],
          [x - 1, eyeY + 2],
          [x + 3, eyeY + 2],
        ] as const) {
          f.set(px, py, skin);
        }
      } else {
        // Eckige Gläser: Oberkante und Außenseite, unten und innen offen (wirkt leichter als ein ganzer Rahmen). In der
        // Mitte bleibt nur der Steg; zwei Innenkanten nebeneinander ergäben einen breiten dunklen Balken zwischen den
        // Augen, und dann liest sich das Gesicht wie ein Strichcode.
        f.rect(x - 1, eyeY - 1, 5, 1, style.frame);
        f.rect(x === left ? x - 1 : x + 3, eyeY, 1, 2, style.frame);
      }
    } else {
      f.rect(x - 1, eyeY - 1, 5, 3, DARK);
      f.set(x, eyeY - 1, 0x4a4a58);
      f.set(x + 1, eyeY, 0x2a2a34);
    }
  }
  f.rect(Math.round(cx - 1), eyeY, 2, 1, look.glasses === 'sun' ? DARK : style.frame);
}

function paintMask(ctx: PaintContext, f: Patch): void {
  const { look } = ctx;
  if (look.mask === 'none') return;
  const ffp = look.mask === 'ffp';
  const color = MASK_COLORS[look.mask];
  const top = ffp ? 7 : 8;
  f.rect(0, top, f.w, f.h - top, color);
  if (ffp) f.rect(2, top + 1, f.w - 4, 1, shade(color, 0.9));
}
