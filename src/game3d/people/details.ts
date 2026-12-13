// Einzelheiten an der Kleidung und Zubehör der Figur aus dem Code: Kragen, Schuhe, Uhr, Rucksack, Bauchtasche, Kopfhörer,
// Schal, Tüte in der Hand und die Teile einer Dienstkleidung (Polizei, Zoll; ohne Waffen). Was eine Figur trägt, würfelt
// `planDetails` fest aus dem Schlüssel der Figur (eigener Zufall, die Farben der Kleidung bleiben davon unberührt) oder
// es wird ausdrücklich verlangt (`FigureOptions`, etwa für das Labor).

import type { Look, TopStyle } from '../../core';
import { type Color, mix, shade } from '../textures/pixels';
import { edge, faceList, fill, GOLD, type PaintContext, pickWeighted, WHITE } from './paintKit';
import type { Box } from './parts';
import type { Build } from './rig';

export const ACCESSORIES = ['none', 'backpack', 'waistbag', 'headphones', 'scarf', 'bag'] as const;
export type Accessory = (typeof ACCESSORIES)[number];

export const ACCESSORY_LABELS: Record<Accessory, string> = {
  none: 'Nichts',
  backpack: 'Rucksack',
  waistbag: 'Bauchtasche',
  headphones: 'Kopfhörer',
  scarf: 'Schal',
  bag: 'Tüte',
};

/** Ausdrückliche Wünsche an eine Figur; was fehlt, würfelt `planDetails` aus dem Schlüssel. */
export interface FigureOptions {
  accessory?: Accessory;
  /** Armbanduhr am linken Handgelenk. */
  watch?: boolean;
  /** Körperbau statt des gewürfelten. */
  build?: Build;
}

export interface DetailPlan {
  accessory: Accessory;
  watch: boolean;
  /** Welche Farbe aus der Liste des Zubehörs (fest gewürfelt). */
  color: number;
  /** Auf welcher Seite die Tasche hängt (+1 links der Figur, −1 rechts). */
  side: 1 | -1;
}

/** Dienstkleidung: Polizei und Zoll tragen ihre Mütze, haben Dienstgürtel, Funkgerät und Abzeichen. */
export const wearsUniform = (look: Look): boolean => look.hat === 'police' || look.hat === 'customs';

/** Fester Plan für Zubehör und Uhr aus Look und festem Zufall; `options` überschreibt einzelne Teile. */
export function planDetails(look: Look, detail: () => number, options: FigureOptions = {}): DetailPlan {
  const young = look.age < 30;
  const old = look.age >= 55;
  const uniform = wearsUniform(look);
  const heavyCoat = look.top === 'raincoat' || look.top === 'leather';
  // Jeder Wurf wird immer gezogen, damit ein Wunsch die übrigen Würfe nicht verschiebt.
  const rolled = pickWeighted<Accessory>(detail, [
    ['none', uniform ? 1000 : 5],
    ['backpack', uniform ? 0 : old ? 0.4 : 1.5],
    ['waistbag', uniform ? 0 : look.feminine ? 0.8 : young ? 1.7 : old ? 0.2 : 0.9],
    ['headphones', uniform || look.hat !== 'none' ? 0 : young ? 1.5 : 0.3],
    ['scarf', uniform || look.mask === 'tube' ? 0 : 0.7 + (heavyCoat ? 0.7 : 0)],
    ['bag', uniform ? 0 : 1],
  ]);
  const watchRoll = detail();
  const color = Math.floor(detail() * 1000);
  const side = detail() < 0.5 ? 1 : -1;
  return {
    accessory: options.accessory ?? rolled,
    watch: options.watch ?? watchRoll < (uniform ? 0.9 : old ? 0.55 : 0.32),
    color,
    side,
  };
}

const BAG_COLORS = [0x23252b, 0x3a3f4c, 0x6b2a2a, 0x2a4a6b, 0x4a5a3a, 0x8a6a2a, 0x5a5f68];
const SCARF_COLORS = [0x8a2a34, 0xc79a2a, 0x59606b, 0x1c1c20, 0xe0dcd0, 0x2a5a5c];
const BAG_FILM = [0xe6e6e0, 0x3a6fb0, 0xd8782a, 0xc8d0d4];

/** Abstand zweier Farben (0 bis etwa 1,7) im RGB-Raum. */
export function colorDistance(a: Color, b: Color): number {
  const d = (shift: number): number => (((a >> shift) & 255) - ((b >> shift) & 255)) / 255;
  return Math.hypot(d(16), d(8), d(0));
}

/** Die Farbe ab Platz `index` der Liste, die sich von `against` abhebt (sonst verschwindet das Teil im Oberteil). */
export function contrasting(colors: readonly Color[], index: number, against: Color, minimum = 0.22): Color {
  for (let i = 0; i < colors.length; i++) {
    const color = colors[(index + i) % colors.length];
    if (colorDistance(color, against) >= minimum) return color;
  }
  return colors[index % colors.length];
}

/** Quader am Knochen, in einer Farbe mit etwas Körnung. */
function solid(
  ctx: PaintContext,
  bone: Box['bone'],
  at: Box['at'],
  size: Box['size'],
  color: Color,
  grain = 0.05,
): Box {
  const box = ctx.parts.box(bone, at, size);
  fill(box, color, ctx.rng, grain);
  return box;
}

export function paintDetails(ctx: PaintContext): void {
  const { plan } = ctx;
  paintCollar(ctx);
  paintShoes(ctx);
  if (plan.watch) paintWatch(ctx);
  if (wearsUniform(ctx.look)) paintUniform(ctx);
  switch (plan.accessory) {
    case 'backpack':
      addBackpack(ctx, contrasting(BAG_COLORS, plan.color, ctx.top));
      break;
    case 'waistbag':
      addWaistBag(ctx, contrasting(BAG_COLORS, plan.color, ctx.top), plan.side);
      break;
    case 'headphones':
      addHeadphones(ctx, plan.color);
      break;
    case 'scarf':
      addScarf(ctx, contrasting(SCARF_COLORS, plan.color, ctx.top, 0.28));
      break;
    case 'bag':
      addCarrierBag(ctx, BAG_FILM[plan.color % BAG_FILM.length]);
      break;
    case 'none':
      break;
  }
}

// ------------------------------------------------------------------------------------------------------------- Kragen

/** Kragen um den Hals: Maße (Breite, Höhe, Tiefe) und Helligkeit gegenüber dem Oberteil. */
const COLLARS: Partial<Record<TopStyle, { w: number; h: number; d: number; tone: number }>> = {
  hoodie: { w: 10, h: 3, d: 8.4, tone: 0.88 },
  jacket: { w: 10.4, h: 3.2, d: 8.6, tone: 0.8 },
  leather: { w: 11, h: 3.4, d: 9, tone: 0.72 },
  bomber: { w: 9.6, h: 3, d: 8, tone: 1.22 },
  puffer: { w: 11.4, h: 4.2, d: 9.8, tone: 0.94 },
  suit: { w: 9.2, h: 2.4, d: 7.6, tone: 1 },
  raincoat: { w: 11, h: 4, d: 9.4, tone: 0.82 },
  tracksuit: { w: 9.6, h: 3.4, d: 8, tone: 1.18 },
};

function paintCollar(ctx: PaintContext): void {
  const { look, shape, top } = ctx;
  const spec = COLLARS[look.top];
  if (!spec) return;
  const base = look.top === 'leather' ? shade(top, 0.78) : top;
  const color = look.top === 'suit' ? WHITE : edge(base, spec.tone);
  const box = solid(
    ctx,
    'spine',
    [0, 95.8 + spec.h / 2, 0.3],
    [spec.w, spec.h, Math.min(spec.d, shape.torsoD - 2)],
    color,
  );
  // Oben ein feiner Rand, bei der Lederjacke ein heller Saum.
  box.faces.top.fill(shade(color, 0.7));
  for (const patch of [box.faces.front, box.faces.px, box.faces.nx, box.faces.back]) {
    patch.rect(0, 0, patch.w, 1, edge(color, look.top === 'leather' ? 1.35 : 1.12));
  }
}

// -------------------------------------------------------------------------------------------------------------- Schuhe

/** Ankleidung des Schuhs: Rand um den Knöchel und eine Kappe vorn (heller bei Turnschuhen), beide am Fußknochen. */
function paintShoes(ctx: PaintContext): void {
  const { shape, shoe, look, rng } = ctx;
  const sneaker = look.top !== 'suit';
  const width = shape.legW - 1;
  const legX = shape.legW / 2 + 0.6;
  const rim = shade(shoe.upper, 0.9);
  const cap = sneaker ? mix(shoe.sole, 0xffffff, 0.35) : shade(shoe.upper, 0.82);
  for (const side of ['footL', 'footR'] as const) {
    const x = side === 'footL' ? legX : -legX;
    // Knöchelrand: ein wenig breiter als das Schienbein, sitzt oben auf dem Schuh.
    const collar = ctx.parts.box(side, [x, 7, -0.5], [shape.legW - 1.4, 2.2, 7.4]);
    fill(collar, rim, rng, 0.04);
    collar.faces.top.fill(shade(shoe.upper, 0.55));
    // Kappe vorn über den Zehen (bei Anzugschuhen dunkler und schmaler).
    const toe = ctx.parts.box(side, [x, 2.4, 10.2], [width + 0.4, 3.6, 3.4]);
    fill(toe, cap, rng, 0.04);
    toe.faces.top.fill(shade(cap, 0.92));
  }
}

// ---------------------------------------------------------------------------------------------------------------- Uhr

/** Armbanduhr: ein Band um das linke Handgelenk und eine Scheibe auf der Außenseite. */
function paintWatch(ctx: PaintContext): void {
  const { body, detail } = ctx;
  const bandColor = pickWeighted<Color>(detail, [
    [0x1c1c20, 4],
    [0x9aa0a8, 2],
    [GOLD, 1],
    [0x5a3a22, 1.5],
  ]);
  const dial = bandColor === GOLD ? 0xf0e2b0 : 0xdfe6ec;
  const palm = body.hand.faces;
  for (const patch of [palm.front, palm.back, palm.px, palm.nx]) patch.rect(0, 0, patch.w, 2, bandColor);
  // Außen (links der Figur: +X) sitzt das Zifferblatt.
  palm.px.rect(Math.max(0, Math.floor(palm.px.w / 2) - 1), 0, Math.min(3, palm.px.w), 2, dial);
  palm.px.set(Math.floor(palm.px.w / 2), 1, shade(dial, 0.6));
}

// -------------------------------------------------------------------------------------------------------- Dienstkleidung

/** Polizei und Zoll: Abzeichen, Streifen an der Schulter, Dienstgürtel mit Etuis, Funkgerät an der Schulter. Keine Waffen. */
function paintUniform(ctx: PaintContext): void {
  const { look, body, shape, top } = ctx;
  const police = look.hat === 'police';
  const badge = police ? GOLD : 0xc8ccd0;
  const t = body.torso.faces;
  const cx = Math.floor(t.front.w / 2);
  // Abzeichen links auf der Brust, Namensschild rechts.
  t.front.rect(cx + 3, 6, 3, 3, badge);
  t.front.set(cx + 4, 7, shade(badge, 0.7));
  t.front.rect(cx - 6, 7, 4, 1, WHITE);
  // Schulterklappen.
  for (const patch of [t.px, t.nx]) patch.rect(0, 0, patch.w, 1, edge(top, 1.5));
  // Dienstgürtel an der Hüfte: breiter Gürtel, Schnalle, zwei Etuis (Handschellen und Taschenlampe) und ein Funkgerät.
  const belt = 0x15151a;
  const pv = body.pelvis.faces;
  for (const patch of [pv.front, pv.back, pv.px, pv.nx]) patch.rect(0, 0, patch.w, 2, belt);
  const pc = Math.floor(pv.front.w / 2);
  pv.front.rect(pc - 1, 0, 2, 2, 0xb0b4bc);
  const pouch = (x: number): void => {
    const box = solid(ctx, 'hips', [x, 61.5, 7.6], [3.6, 4.2, 2.2], 0x1c1c22, 0.04);
    box.faces.front.rect(1, 0, 1, 1, 0x80848c);
  };
  pouch(shape.pelvisW / 2 - 3);
  pouch(-(shape.pelvisW / 2 - 3));
  // Funkgerät an der Brust rechts (−X) mit kurzer Antenne.
  const radio = solid(
    ctx,
    'spine',
    [-(shape.torsoW / 2 - 4.2), 91.5, shape.torsoD / 2 + 0.7],
    [3, 4.6, 1.8],
    0x1b1c20,
    0.03,
  );
  radio.faces.front.rect(1, 1, 1, 1, 0x4fa0d8);
  solid(ctx, 'spine', [-(shape.torsoW / 2 - 3.4), 95.6, shape.torsoD / 2 + 0.7], [0.7, 3.4, 0.7], 0x1b1c20, 0.02);
}

// ------------------------------------------------------------------------------------------------------------ Rucksack

function addBackpack(ctx: PaintContext, color: Color): void {
  const { shape } = ctx;
  const w = shape.torsoW;
  const d = shape.torsoD;
  const z = -(d / 2 + 3.1);
  const pack = solid(ctx, 'spine', [0, 84, z], [w - 5, 17, 7], color);
  const trim = shade(color, 0.7);
  pack.faces.top.fill(shade(color, 0.85));
  // Reißverschluss quer, Naht an den Seiten.
  pack.faces.back.rect(0, 5, pack.faces.back.w, 1, trim);
  for (const patch of [pack.faces.px, pack.faces.nx]) patch.rect(0, 5, patch.w, 1, trim);
  // Fronttasche (hinten am Rucksack) mit Reißverschluss und einem hellen Zug.
  const pocket = solid(ctx, 'spine', [0, 78.5, z - 4.2], [w - 10, 8, 2.2], edge(color, 1.14));
  pocket.faces.front.rect(0, 1, pocket.faces.front.w, 1, trim);
  pocket.faces.back.rect(0, 1, pocket.faces.back.w, 1, trim);
  pocket.faces.back.set(Math.floor(pocket.faces.back.w / 2), 2, 0xb0b4bc);
  // Tragegriff oben.
  solid(ctx, 'spine', [0, 93.2, z], [4, 1.4, 1.4], trim);
  // Träger: über die Schultern, vorn an der Brust herunter (zu sehen von vorn), hinten kurz oberhalb des Rucksacks.
  const strap = shade(color, 0.55);
  const sx = w / 2 - 4.4;
  for (const sign of [-1, 1]) {
    solid(ctx, 'spine', [sign * sx, 97.4, 0], [2.4, 0.9, d + 1.1], strap, 0.03);
    solid(ctx, 'spine', [sign * sx, 89, d / 2 + 0.35], [2.4, 14, 0.9], strap, 0.03);
    solid(ctx, 'spine', [sign * sx, 94.5, -(d / 2 + 0.35)], [2.4, 5, 0.9], strap, 0.03);
  }
}

// -------------------------------------------------------------------------------------------------------- Bauchtasche

/** Eine kleine Tasche vorn an der Hüfte, an einem Gurt, der schräg über Brust und Rücken läuft (als Streifen aufgemalt). */
function addWaistBag(ctx: PaintContext, color: Color, side: 1 | -1): void {
  const { shape, body } = ctx;
  const w = shape.torsoW;
  const d = shape.torsoD;
  const strap = shade(color, 0.6);
  // Gurt: von der Schulter gegenüber der Tasche schräg nach unten zur Tasche.
  const bagX = side * (w / 2 - 5.2);
  const top = -side * (w / 2 - 4);
  const t = body.torso.faces;
  const rows = t.front.h;
  for (let row = 0; row < rows; row++) {
    const x = top + ((bagX - top) * row) / (rows - 1);
    // Vorn zählt die Spalte von der rechten Seite der Figur (−X), hinten von der linken (+X).
    t.front.rect(x + w / 2 - 1, row, 2, 1, strap);
    t.back.rect(w / 2 - x - 1, row, 2, 1, strap);
  }
  const box = solid(ctx, 'spine', [bagX, 69.5, d / 2 + 1.5], [9.4, 6.6, 3.2], color);
  box.faces.top.fill(shade(color, 0.85));
  box.faces.front.rect(0, 2, box.faces.front.w, 1, shade(color, 0.62));
  box.faces.front.rect(Math.floor(box.faces.front.w / 2), 1, 2, 2, 0xb0b4bc);
}

// ---------------------------------------------------------------------------------------------------------- Kopfhörer

function addHeadphones(ctx: PaintContext, colorIndex: number): void {
  const { body } = ctx;
  const hw = body.head.size[0];
  const color = [0x1c1c20, 0xdcdcd4, 0x2a3a5c, 0x8a2a2a][colorIndex % 4];
  const cx = hw / 2 + 1.9;
  const band = solid(ctx, 'head', [0, 115.9, 0.5], [hw + 4.8, 1.3, 2.4], color, 0.03);
  band.faces.top.fill(edge(color, 1.2));
  for (const sign of [-1, 1]) {
    const bar = solid(ctx, 'head', [sign * (cx + 0.3), 111.8, 0.5], [1.2, 6.4, 1.8], color, 0.03);
    bar.faces.front.fill(shade(color, 0.85));
    const cup = solid(ctx, 'head', [sign * cx, 106.2, 0.2], [2.4, 5.6, 6], color, 0.03);
    const outer = sign === 1 ? cup.faces.px : cup.faces.nx;
    outer.rect(1, 1, Math.max(1, outer.w - 2), Math.max(1, outer.h - 2), edge(color, 1.3));
    for (const patch of faceList(cup.faces)) patch.rect(0, 0, patch.w, 1, shade(color, 0.8));
  }
}

// ------------------------------------------------------------------------------------------------------------- Schal

function addScarf(ctx: PaintContext, color: Color): void {
  const { shape } = ctx;
  const d = shape.torsoD;
  const stripe = shade(color, 0.7);
  const ring = solid(ctx, 'spine', [0, 96.6, 0.3], [11.6, 4.6, Math.min(10.4, d - 0.6)], color, 0.07);
  for (const patch of [ring.faces.front, ring.faces.back, ring.faces.px, ring.faces.nx]) {
    patch.rect(0, 1, patch.w, 1, stripe);
    patch.rect(0, 3, patch.w, 1, stripe);
  }
  ring.faces.top.fill(shade(color, 0.8));
  // Das eine Ende hängt vorn über die Brust.
  const end = solid(ctx, 'spine', [2.6, 89.2, d / 2 + 0.9], [3.8, 11, 1.6], color, 0.07);
  for (let y = 1; y < end.faces.front.h; y += 3) end.faces.front.rect(0, y, end.faces.front.w, 1, stripe);
  end.faces.top.fill(shade(color, 0.8));
}

// ----------------------------------------------------------------------------------------------------- Tüte in der Hand

/** Eine Plastiktüte in der linken Hand: Henkel durch die Faust, Beutel darunter mit etwas Inhalt, schwingt mit dem Arm. */
function addCarrierBag(ctx: PaintContext, film: Color): void {
  const { shape } = ctx;
  const armX = shape.torsoW / 2 + shape.armW / 2 + 0.2;
  // Griff durch die Faust, darunter der Beutel (etwa 18 mal 22 Zentimeter, ein Stück nach außen, damit er am Bein vorbeischwingt).
  solid(ctx, 'elbowL', [armX, 53.2, 0.4], [0.9, 5.4, 0.9], shade(film, 0.85), 0.02);
  const bag = solid(ctx, 'elbowL', [armX + 1.2, 43.4, 0.4], [11, 14, 4.4], film, 0.05);
  const print = film === 0xe6e6e0 || film === 0xc8d0d4 ? 0x2a5a9a : 0xf0f0e8;
  for (const patch of [bag.faces.front, bag.faces.back]) {
    patch.rect(1, 2, patch.w - 2, 2, print);
    patch.rect(1, 5, Math.max(1, patch.w - 5), 1, mix(film, print, 0.5));
  }
  bag.faces.top.fill(shade(film, 0.8));
}
