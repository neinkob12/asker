// Malt eine Figur nach ihrem Look auf den Bogen: Haut, Haare, Kopfbedeckung, Kleidung, Hände, Schmuck. Das Gesicht malt
// paintFace.ts, Zubehör und Einzelheiten der Kleidung details.ts. Haare und Mützen sind eigene Quader über dem Kopf.

import type { HairStyle, TopStyle } from '../../core';
import { type Color, mix, shade } from '../textures/pixels';
import { paintDetails, wearsUniform } from './details';
import { type FaceFrame, paintBalaclava, paintFace } from './paintFace';
import { backCols, edge, faceList, fill, GOLD, type PaintContext, sideList, WHITE } from './paintKit';
import type { Box } from './parts';
import type { Patch } from './sheet';

/** Malt alles und gibt die vier Bilder der Kopfvorderseite zurück (Blinzeln und Sprechen tauschen sie später aus). */
export function paintFigure(ctx: PaintContext): FaceFrame[] {
  paintLegs(ctx);
  paintTop(ctx);
  const frames = paintFace(ctx);
  paintHeadwear(ctx, frames);
  paintDetails(ctx);
  paintBelly(ctx);
  return frames;
}

// ---------------------------------------------------------------------------------------------------- Beine, Schuhe

function paintLegs(ctx: PaintContext): void {
  const { body, pants, rng, look } = ctx;
  fill(body.thigh, pants, rng, 0.045);
  fill(body.shin, pants, rng, 0.045);
  const t = body.thigh.faces;
  const s = body.shin.faces;
  // Knieknick und Saum.
  for (const patch of [s.front, s.back, s.px, s.nx]) {
    patch.rect(0, 0, patch.w, 1, shade(pants, 0.84));
    // Der Saum sitzt zwei Pixel über dem unteren Rand: Das Schienbein steckt dort schon im Schuh.
    patch.rect(0, patch.h - 4, patch.w, 2, shade(pants, 0.86));
  }
  if (look.top === 'tracksuit') {
    for (const patch of [t.px, t.nx, s.px, s.nx]) patch.rect(Math.floor(patch.w / 2), 0, 1, patch.h, WHITE);
  } else if (look.top === 'raincoat') {
    // Der Mantel hängt über die Oberschenkel.
    for (const patch of [t.front, t.back, t.px, t.nx]) {
      patch.rect(0, 0, patch.w, 12, ctx.top);
      patch.rect(0, 12, patch.w, 1, shade(ctx.top, 0.78));
    }
  } else {
    // Jeans: helle Stellen vorn, die Tasche vorn als Schräge an der Außenseite (beide Beine sind gespiegelt), hinten
    // Taschenkante und aufgesetzte Tasche.
    t.front.tone(2, 4, t.front.w - 4, 8, 1.1);
    for (let i = 0; i < 3; i++) t.front.set(t.front.w - 1 - i, 1 + i, shade(pants, 0.7));
    t.back.rect(1, 2, t.back.w - 2, 1, shade(pants, 0.8));
    t.back.frame(2, 3, Math.max(3, t.back.w - 4), 4, shade(pants, 0.78));
  }

  // Schuhe: Schaft, Sohle, Schnürung.
  const shoe = body.shoe.faces;
  for (const patch of faceList(shoe)) {
    patch.fill(ctx.shoe.upper);
    patch.grain(rng, 0.04);
  }
  for (const patch of [shoe.front, shoe.back, shoe.px, shoe.nx]) patch.rect(0, patch.h - 2, patch.w, 2, ctx.shoe.sole);
  shoe.front.rect(0, 0, shoe.front.w, 2, shade(ctx.shoe.upper, 0.9));
  for (let y = 6; y < shoe.top.h - 3; y += 2) shoe.top.rect(2, y, shoe.top.w - 4, 1, shade(ctx.shoe.upper, 0.8));
}

// ------------------------------------------------------------------------------------------------------- Oberteil

interface TopSpec {
  sleeves: 'none' | 'short' | 'long';
  /** Wie viele Zeilen der Hüfte noch zum Oberteil gehören. */
  hem: number;
  tone?: number;
}

const TOPS: Record<TopStyle, TopSpec> = {
  tee: { sleeves: 'short', hem: 2 },
  tank: { sleeves: 'none', hem: 1 },
  hoodie: { sleeves: 'long', hem: 4 },
  jacket: { sleeves: 'long', hem: 3 },
  leather: { sleeves: 'long', hem: 3, tone: 0.78 },
  bomber: { sleeves: 'long', hem: 2 },
  puffer: { sleeves: 'long', hem: 4 },
  suit: { sleeves: 'long', hem: 5 },
  raincoat: { sleeves: 'long', hem: 13 },
  tracksuit: { sleeves: 'long', hem: 3 },
  openshirt: { sleeves: 'short', hem: 4 },
};

function paintTop(ctx: PaintContext): void {
  const { look, body, rng, skin, parts } = ctx;
  const spec = TOPS[look.top];
  const color = spec.tone ? shade(ctx.top, spec.tone) : ctx.top;
  const t = body.torso.faces;
  const w = t.front.w;
  const h = t.front.h;
  const cx = Math.floor(w / 2);
  fill(body.torso, color, rng, 0.045);

  switch (look.top) {
    case 'tee': {
      t.front.rect(cx - 4, 0, 8, 2, shade(color, 0.8));
      t.front.rect(cx - 3, 0, 6, 1, skin);
      if (rng() < 0.4) t.front.rect(cx - 3, 8, 6, 3, mix(color, WHITE, 0.55));
      break;
    }
    case 'tank': {
      // Schultern frei.
      t.front.rect(0, 0, 5, 4, skin);
      t.front.rect(w - 5, 0, 5, 4, skin);
      t.back.rect(0, 0, 5, 4, skin);
      t.back.rect(w - 5, 0, 5, 4, skin);
      t.front.rect(cx - 4, 0, 8, 2, skin);
      for (const [patch] of sideList(t)) patch.rect(0, 0, patch.w, 5, skin);
      t.top.fill(skin);
      break;
    }
    case 'hoodie': {
      t.front.rect(cx - 4, 0, 8, 2, shade(color, 0.8));
      t.front.rect(cx - 3, 2, 1, 6, WHITE);
      t.front.rect(cx + 2, 2, 1, 6, WHITE);
      t.front.rect(4, 18, w - 8, 7, shade(color, 0.86));
      t.front.rect(cx, 18, 1, 7, shade(color, 0.72));
      t.back.rect(3, 0, w - 6, 7, shade(color, 0.85));
      // Die Kapuze liegt im Nacken.
      const hood = parts.box('spine', [0, 93, -8], [w - 8, 7, 4]);
      fill(hood, shade(color, 0.9), rng, 0.05);
      break;
    }
    case 'jacket': {
      t.front.rect(cx, 0, 1, h, edge(color, 1.4));
      t.front.rect(cx - 5, 0, 10, 3, shade(color, 0.8));
      t.front.rect(3, 19, 5, 1, shade(color, 0.72));
      t.front.rect(w - 8, 19, 5, 1, shade(color, 0.72));
      break;
    }
    case 'leather': {
      t.top.speckle(rng, edge(color, 1.35), 0.12);
      t.front.rect(cx - 6, 0, 4, 9, shade(color, 0.7));
      t.front.rect(cx + 2, 0, 4, 9, shade(color, 0.7));
      t.front.rect(cx, 4, 1, h - 4, 0x9aa0a8);
      t.front.rect(2, 20, 6, 2, shade(color, 0.7));
      t.front.rect(w - 8, 20, 6, 2, shade(color, 0.7));
      for (const patch of [t.front, t.px, t.nx]) patch.rect(0, 5, patch.w, 1, edge(color, 1.1));
      break;
    }
    case 'bomber': {
      const rib = edge(color, 1.2);
      for (const patch of [t.front, t.back, t.px, t.nx]) patch.rect(0, h - 3, patch.w, 3, rib);
      t.front.rect(cx - 5, 0, 10, 2, rib);
      t.front.rect(cx, 0, 1, h, edge(color, 1.45));
      t.back.rect(cx - 5, 0, 10, 2, rib);
      break;
    }
    case 'puffer': {
      for (const patch of [t.front, t.back, t.px, t.nx]) {
        for (let y = 5; y < patch.h; y += 6) {
          patch.rect(0, y, patch.w, 1, shade(color, 0.7));
          patch.rect(0, y + 1, patch.w, 1, edge(color, 1.12));
        }
      }
      t.front.rect(cx - 4, 0, 8, 3, shade(color, 0.8));
      break;
    }
    case 'suit': {
      for (let row = 0; row < 14; row++) {
        const half = Math.max(0, 3 - Math.floor(row / 4));
        t.front.rect(cx - half - 1, row, half * 2 + 2, 1, WHITE);
      }
      t.front.rect(cx - 1, 2, 2, 11, 0x7a2a34);
      t.front.rect(cx - 5, 0, 3, 14, shade(color, 0.8));
      t.front.rect(cx + 2, 0, 3, 14, shade(color, 0.8));
      t.front.set(cx + 3, 17, edge(color, 1.8));
      t.front.set(cx + 3, 21, edge(color, 1.8));
      break;
    }
    case 'raincoat': {
      t.front.rect(cx - 5, 0, 10, 3, shade(color, 0.8));
      for (let y = 5; y < h; y += 5) t.front.set(cx, y, shade(color, 0.6));
      t.front.rect(0, 17, w, 2, shade(color, 0.78));
      t.back.rect(0, 17, w, 2, shade(color, 0.78));
      for (const [patch] of sideList(t)) patch.rect(0, 17, patch.w, 2, shade(color, 0.78));
      break;
    }
    case 'tracksuit': {
      t.front.rect(cx, 0, 1, h, edge(color, 1.45));
      t.front.rect(cx - 5, 0, 10, 3, edge(color, 1.2));
      for (const [patch] of sideList(t)) patch.rect(Math.floor(patch.w / 2), 0, 1, patch.h, WHITE);
      break;
    }
    case 'openshirt': {
      t.front.rect(cx - 3, 0, 6, h - 4, WHITE);
      t.front.rect(cx - 5, 0, 2, 4, edge(color, 1.2));
      t.front.rect(cx + 3, 0, 2, 4, edge(color, 1.2));
      break;
    }
  }

  // Ärmel.
  const arm = body.upperArm.faces;
  const fore = body.foreArm.faces;
  const sleeveRows = Math.round(arm.front.h * 0.5);
  for (const patch of faceList(arm)) {
    patch.fill(spec.sleeves === 'none' ? skin : color);
    patch.grain(rng, 0.045);
    if (spec.sleeves === 'short') patch.rect(0, sleeveRows, patch.w, patch.h, skin);
  }
  if (spec.sleeves === 'short') arm.top.fill(color);
  for (const patch of faceList(fore)) {
    patch.fill(spec.sleeves === 'long' ? color : skin);
    patch.grain(rng, 0.045);
  }
  if (spec.sleeves === 'long') {
    const cuff = look.top === 'bomber' ? edge(color, 1.2) : shade(color, 0.82);
    for (const patch of [fore.front, fore.back, fore.px, fore.nx]) patch.rect(0, patch.h - 2, patch.w, 2, cuff);
    fore.top.fill(color);
  }
  if (look.top === 'tracksuit') {
    for (const patch of [arm.px, arm.nx, fore.px, fore.nx]) patch.rect(Math.floor(patch.w / 2), 0, 1, patch.h, WHITE);
  }
  paintHand(ctx);

  // Hüfte: oben der Saum des Oberteils, darunter die Hose.
  const pv = body.pelvis.faces;
  for (const patch of faceList(body.pelvis.faces)) {
    patch.fill(ctx.pants);
    patch.grain(rng, 0.045);
  }
  const hem = look.top === 'bomber' ? edge(color, 1.2) : color;
  for (const patch of [pv.front, pv.back, pv.px, pv.nx]) patch.rect(0, 0, patch.w, spec.hem, hem);
  pv.top.fill(color);
  // Gürtel unter dem Oberteil (nur wo die Hose zu sehen ist; der Dienstgürtel kommt aus details.ts) mit Schnalle vorn.
  if (spec.hem < 5 && !wearsUniform(look)) {
    for (const patch of [pv.front, pv.back, pv.px, pv.nx]) patch.rect(0, spec.hem, patch.w, 1, 0x26221e);
    pv.front.rect(Math.floor(pv.front.w / 2) - 1, spec.hem, 2, 1, 0xa8acb4);
  }

  // Kette über dem Oberteil.
  paintChain(ctx, t.front);
}

/** Hand: Handfläche, Fingerblock und Daumen in Hautfarbe, die Fingerglieder als feine Linien. */
function paintHand(ctx: PaintContext): void {
  const { body, rng, skin } = ctx;
  for (const box of [body.hand, body.fingers, body.thumb]) fill(box, skin, rng, 0.05);
  const joint = shade(skin, 0.84);
  const fingers = body.fingers.faces;
  // Gelenke quer über Außen- und Innenseite, vorn und hinten ein Strich zwischen den Fingern.
  for (const patch of [fingers.px, fingers.nx]) {
    patch.rect(0, 1, patch.w, 1, joint);
    patch.rect(0, patch.h - 1, patch.w, 1, shade(skin, 0.92));
  }
  for (const patch of [fingers.front, fingers.back]) patch.rect(Math.floor(patch.w / 2), 0, 1, patch.h, joint);
  body.thumb.faces.front.rect(0, 0, body.thumb.faces.front.w, 1, shade(skin, 0.9));
  const palm = body.hand.faces;
  for (const patch of [palm.front, palm.back]) patch.rect(0, patch.h - 1, patch.w, 1, shade(skin, 0.9));
}

/** Der Bauch ist vorn das untere Stück des Oberkörpers noch einmal, an den Seiten in der Farbe des Oberteils. */
function paintBelly(ctx: PaintContext): void {
  const belly = ctx.body.belly;
  if (!belly) return;
  const spec = TOPS[ctx.look.top];
  const color = spec.tone ? shade(ctx.top, spec.tone) : ctx.top;
  const t = ctx.body.torso.faces;
  const b = belly.faces;
  b.front.blit(t.front, Math.floor((t.front.w - b.front.w) / 2), t.front.h - b.front.h, b.front.w, b.front.h, 0, 0);
  for (const patch of [b.back, b.px, b.nx, b.top]) {
    patch.fill(color);
    patch.grain(ctx.rng, 0.045);
  }
}

function paintChain(ctx: PaintContext, front: Patch): void {
  const { look } = ctx;
  if (look.chain === 'none') return;
  const cx = Math.floor(front.w / 2);
  const thick = look.chain !== 'thin';
  for (let i = 0; i < 7; i++) {
    const half = 6 - i;
    front.set(cx - half, i, GOLD);
    front.set(cx + half - 1, i, GOLD);
    if (thick) {
      front.set(cx - half + 1, i, GOLD);
      front.set(cx + half - 2, i, GOLD);
    }
  }
  if (look.chain === 'pendant') front.rect(cx - 1, 7, 3, 3, GOLD);
}

// --------------------------------------------------------------------------------------------- Haare und Kopfbedeckung

interface HairSpec {
  /** Höhe der Haarkappe über dem Kopf in Pixeln (0 = keine). */
  cap: number;
  /** Zeilen Haar hinten und an den Seiten, bündig auf dem Kopf. */
  back: number;
  side: number;
  /** Seiten rasiert: von Haar zu Haut verlaufen. */
  fade?: boolean;
  stripes?: boolean;
  sheen?: boolean;
  curls?: boolean;
}

const HAIRS: Record<HairStyle, HairSpec> = {
  bald: { cap: 0, back: 0, side: 0 },
  buzz: { cap: 2, back: 3, side: 2, fade: true },
  short: { cap: 4, back: 6, side: 4 },
  side: { cap: 4, back: 6, side: 4, sheen: true },
  curly: { cap: 5, back: 7, side: 5, curls: true },
  long: { cap: 5, back: 14, side: 13 },
  bun: { cap: 4, back: 6, side: 4 },
  ponytail: { cap: 4, back: 6, side: 4 },
  slick: { cap: 4, back: 6, side: 4, sheen: true },
  afro: { cap: 0, back: 9, side: 8, curls: true },
  fade: { cap: 3, back: 5, side: 5, fade: true },
  cornrows: { cap: 3, back: 6, side: 5, stripes: true },
  undercut: { cap: 6, back: 5, side: 5, fade: true },
  dreads: { cap: 3, back: 6, side: 5 },
  mullet: { cap: 3, back: 6, side: 5 },
  tight: { cap: 3, back: 5, side: 4, sheen: true },
  braids: { cap: 4, back: 6, side: 5 },
};

/** Hüte, die die Haarkappe ersetzen. */
const COVERING = new Set(['cap', 'backcap', 'beanie', 'skipper', 'hood', 'bucket', 'police', 'customs', 'balaclava']);

function paintHeadwear(ctx: PaintContext, frames: readonly FaceFrame[]): void {
  const { look } = ctx;
  if (look.hat === 'balaclava') {
    paintBalaclava(ctx, frames);
    return;
  }
  paintHair(ctx, COVERING.has(look.hat));
  paintHat(ctx);
  paintMouthItem(ctx);
}

function shell(
  ctx: PaintContext,
  size: [number, number, number],
  offset: [number, number, number],
  color: Color,
  grain = 0.06,
): Box {
  const head = ctx.body.head;
  const box = ctx.parts.box('head', [head.at[0] + offset[0], head.at[1] + offset[1], head.at[2] + offset[2]], size);
  fill(box, color, ctx.rng, grain);
  return box;
}

function paintHair(ctx: PaintContext, hidden: boolean): void {
  const { look, body, rng, hair, skin } = ctx;
  const spec = HAIRS[look.hair];
  if (look.hair === 'bald') {
    body.head.faces.top.tone(2, 2, body.head.faces.top.w - 4, 4, 1.1);
    return;
  }
  const hw = body.head.size[0];
  const hd = body.head.size[2];
  const h = body.head.faces;
  const tone = (row: number): number => (spec.fade ? Math.max(0, 0.95 - row * 0.3) : 1);

  // Haar bündig auf Hinterkopf und Seiten.
  for (let row = 0; row < spec.back; row++) {
    h.back.blendRect(0, row, h.back.w, 1, hair, Math.min(1, tone(row) + (row < 2 ? 0.2 : 0)));
  }
  for (const [patch, isLeft] of sideList(h)) {
    const x = backCols(patch, isLeft, patch.w - 4);
    for (let row = 0; row < spec.side; row++) patch.blendRect(x, row, patch.w - 4, 1, hair, spec.fade ? tone(row) : 1);
  }

  if (!hidden && spec.cap > 0) {
    const cap = shell(ctx, [hw + 1, spec.cap, hd + 1], [0, 8 - spec.cap / 2, 0], hair);
    const t = cap.faces.top;
    if (spec.sheen) t.rect(2, 1, 2, t.h - 3, edge(hair, 1.5));
    if (spec.curls) for (const patch of faceList(cap.faces)) patch.speckle(rng, edge(hair, 1.5), 0.2);
    if (spec.stripes) {
      for (let x = 1; x < t.w; x += 3) t.rect(x, 0, 1, t.h, shade(hair, 0.6));
      for (const patch of [cap.faces.front, cap.faces.px, cap.faces.nx]) {
        for (let x = 1; x < patch.w; x += 3) patch.rect(x, 0, 1, patch.h, shade(hair, 0.6));
      }
    }
    if (spec.fade) {
      for (const patch of [cap.faces.px, cap.faces.nx, cap.faces.back])
        patch.blendRect(0, patch.h - 2, patch.w, 2, skin, 0.4);
    }
  }
  if (!hidden && look.hair === 'afro') {
    const afro = shell(ctx, [hw + 5, 9, hd + 4], [0, 8.5, -1.5], hair, 0.1);
    for (const patch of faceList(afro.faces)) patch.speckle(rng, edge(hair, 1.4), 0.25);
    shell(ctx, [hw + 4, 9, 4], [0, -1, -7], hair, 0.1);
  }
  if (!hidden && look.hair === 'bun') shell(ctx, [5, 5, 5], [0, 10, -3], hair);
  if (!hidden && look.hair === 'tight') shell(ctx, [4, 4, 4], [0, 5, -8], hair);

  switch (look.hair) {
    case 'long':
      shell(ctx, [hw + 1, 19, 3], [0, -1.5, -8], hair);
      for (const sign of [-1, 1]) shell(ctx, [2, 13, 9], [sign * (hw / 2 + 0.5), -2, -1.5], hair);
      break;
    case 'ponytail':
      shell(ctx, [3, 14, 3], [0, 1, -9], hair);
      break;
    case 'mullet':
      shell(ctx, [hw - 1, 11, 3], [0, -1, -8], hair);
      break;
    case 'dreads':
      for (const [x, z] of [
        [-4, -8],
        [0, -8.5],
        [4, -8],
        [-7.5, -3],
        [7.5, -3],
        [-7.5, 2],
        [7.5, 2],
      ] as const) {
        const lock = shell(ctx, [2, 13, 2], [x, -1.5, z], hair, 0.08);
        for (const patch of faceList(lock.faces)) patch.rect(0, 4, patch.w, 1, edge(hair, 1.4));
      }
      break;
    case 'braids':
      for (const sign of [-1, 1]) shell(ctx, [2, 20, 2], [sign * (hw / 2 + 1), -13, 7], hair, 0.08);
      break;
    default:
      break;
  }
}

function paintHat(ctx: PaintContext): void {
  const { look, body, rng } = ctx;
  if (look.hat === 'none') return;
  const hw = body.head.size[0];
  const hd = body.head.size[2];
  const color = ctx.top;
  const crown = (height: number, bottom: number, tint: Color): Box => {
    const box = shell(ctx, [hw + 1.5, height, hd + 1.5], [0, bottom + height / 2 - 7, 0], tint, 0.05);
    box.faces.top.tone(0, 0, box.faces.top.w, box.faces.top.h, 1.12);
    return box;
  };
  switch (look.hat) {
    case 'cap':
    case 'backcap': {
      const c = crown(4.5, 111.5 - 100, color);
      c.faces.front.rect(0, c.faces.front.h - 1, c.faces.front.w, 1, shade(color, 0.85));
      const dir = look.hat === 'cap' ? 1 : -1;
      shell(ctx, [hw - 2, 1, 5], [0, 5, dir * (hd / 2 + 2.5)], shade(color, 0.8), 0.04);
      break;
    }
    case 'beanie': {
      const c = crown(6, 110.5 - 100, color);
      c.faces.front.rect(0, c.faces.front.h - 2, c.faces.front.w, 2, edge(color, 1.18));
      for (const patch of [c.faces.px, c.faces.nx, c.faces.back])
        patch.rect(0, patch.h - 2, patch.w, 2, edge(color, 1.18));
      break;
    }
    case 'skipper': {
      crown(3.5, 112 - 100, 0x1d2840);
      shell(ctx, [hw - 1, 1, 4], [0, 6.5, hd / 2 + 2], 0x14192a, 0.03);
      break;
    }
    case 'bucket': {
      crown(5, 111 - 100, color);
      shell(ctx, [hw + 8, 1, hd + 8], [0, 4.5, 0], shade(color, 0.9), 0.04);
      break;
    }
    case 'hood': {
      // Die Kapuze ist eine geschlossene Schale: Dach, Rückwand und zwei Seiten, die ohne Lücke aneinanderstoßen und
      // bis über das Kinn reichen. Mit schwebenden Brettern an den Schläfen liest sie sich wie ein Kopfhörer.
      const crown = shell(ctx, [hw + 3, 2.5, hd + 3], [0, 8.75, 0], color, 0.05);
      // Der Rand über der Stirn wirft einen Schatten aufs Gesicht.
      crown.faces.front.rect(0, crown.faces.front.h - 1, crown.faces.front.w, 1, shade(color, 0.62));
      shell(ctx, [hw + 3, 17, 2], [0, 0, -(hd / 2 + 1.5)], color, 0.05);
      for (const sign of [-1, 1]) {
        const wall = shell(ctx, [2, 17, hd + 1], [sign * (hw / 2 + 1), 0, 0], shade(color, 0.92), 0.05);
        // Zum Gesicht hin liegt die Kapuze im Schatten, außen sitzt ein heller Saum.
        const inner = sign === 1 ? 0 : wall.faces.front.w - 1;
        wall.faces.front.rect(inner, 0, 1, wall.faces.front.h, shade(color, 0.7));
        wall.faces.front.rect(wall.faces.front.w - 1 - inner, 0, 1, wall.faces.front.h, edge(color, 1.12));
      }
      break;
    }
    case 'durag': {
      const durag = look.topColor === 1 ? 0x24242c : 0x1f2a4a;
      shell(ctx, [hw + 0.8, 3, hd + 0.8], [0, 7.5, 0], durag, 0.04);
      shell(ctx, [3, 2, 7], [0, -2, -(hd / 2 + 3.5)], durag, 0.04);
      break;
    }
    case 'bandana': {
      const red = 0xa22a2a;
      const band = shell(ctx, [hw + 1, 3, hd + 1], [0, 4.5, 0], red, 0.05);
      for (const patch of faceList(band.faces)) patch.speckle(rng, 0xe0d0c0, 0.12);
      shell(ctx, [3, 3, 3], [0, 4.5, -(hd / 2 + 2)], red, 0.05);
      break;
    }
    case 'police':
    case 'customs': {
      const police = look.hat === 'police';
      const tint = police ? 0x1b2644 : 0x2d4a33;
      const c = crown(4.5, 111.5 - 100, tint);
      c.faces.front.rect(0, c.faces.front.h - 1, c.faces.front.w, 1, edge(tint, 1.5));
      c.faces.front.rect(Math.floor(c.faces.front.w / 2) - 1, 1, 2, 2, police ? GOLD : 0xc8ccd0);
      shell(ctx, [hw - 1, 1, 5], [0, 5, hd / 2 + 2.5], 0x101216, 0.03);
      break;
    }
    default:
      break;
  }
}

function paintMouthItem(ctx: PaintContext): void {
  const { look, body } = ctx;
  if (look.mouthItem === 'none') return;
  const head = body.head;
  const length = look.mouthItem === 'toothpick' ? 3 : 5;
  const item = ctx.parts.box(
    'head',
    [head.at[0] - 2.5, head.at[1] - 3.5, head.at[2] + head.size[2] / 2 + length / 2 - 0.5],
    [1, 1, length],
  );
  const paper = look.mouthItem === 'toothpick' ? 0xc8a468 : 0xe6e0d0;
  for (const patch of faceList(item.faces)) patch.fill(paper);
  if (look.mouthItem !== 'toothpick') {
    // Glut vorn: leuchtet im Dunkeln.
    item.faces.front.fill(0xff7a28);
    item.faces.front.glow(0, 0, 0xff8a30);
  }
}
