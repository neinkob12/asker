// Möbelgalerie für das Labor (`?moebel=alle` oder `?moebel=bin240,bench`): stellt die Straßenmöbel aus Blender in Reihen
// auf eine freie Fläche, damit man sie aus der Nähe ansehen kann. `&dreh=<Grad>` dreht alle, `&abstand=` und `&hoehe=`
// stellen die Kamera ein (siehe lab/main.ts). Nur zum Ansehen: ohne den Adressparameter passiert hier nichts.

import { FURNITURE_IDS } from './furniture';
import { onSidewalk, type PropContext } from './placement';
import { buildVehicleGallery, VEHICLE_GALLERY_SPACING, type VehicleGallery, vehicleGalleryIds } from './vehicleGallery';

/** Abstand der Möbel in der Galerie (Meter). */
export const GALLERY_SPACING = 3.4;
export const GALLERY_PER_ROW = 8;

const TINTS = [0x1e4a8a, 0x3a3e42, 0x5a3a24, 0xd0a820, 0xc0281f, 0x2a6a3a, 0xe8e0cc, 0x6ab83a];

/** Druckflächen, die ein Modell in der Galerie braucht (im Kiez setzt sie street.ts). */
const PRINTS: Record<string, Record<string, string>> = {
  sign_round: { face: 'sign:30' },
  sign_triangle: { face: 'sign:yield' },
  sign_square: { face: 'sign:crossing' },
  sign_wide: { face: 'sign:oneway' },
  aframe: { face: 'menu' },
  shelter: { ad: 'ad:1' },
};

/** Wo die Galerie steht (Mitte der Reihe) und wie weit die Stücke auseinanderstehen. */
export interface GalleryPlace {
  x: number;
  y: number;
  spacing: number;
  /** Nur bei `?fahrzeuge=…`: die Fahrzeuge (Meshes und Material) für die Szene. */
  vehicles?: VehicleGallery;
}

export function galleryIds(search: string): string[] {
  const vehicles = vehicleGalleryIds(search);
  if (vehicles.length > 0) return vehicles;
  const value = new URLSearchParams(search).get('moebel');
  if (!value) return [];
  if (value === 'alle' || value === '1') return [...FURNITURE_IDS];
  return value.split(',').filter((id) => FURNITURE_IDS.includes(id));
}

/** Sucht eine freie Fläche in der Nähe der Mitte für ein Feld aus `width` mal `depth` Metern (Ecke oben links). */
export function findFreeSpot(ctx: PropContext, width: number, depth: number): { x: number; y: number } {
  const candidates: { x: number; y: number; d: number }[] = [];
  for (let y = -ctx.data.half + 10; y < ctx.data.half - 10; y += 4) {
    for (let x = -ctx.data.half + 10; x < ctx.data.half - 10; x += 4)
      candidates.push({ x, y, d: Math.hypot(x, y + 40) });
  }
  candidates.sort((a, b) => a.d - b.d);
  for (const c of candidates) {
    let free = true;
    for (let dy = 0; dy <= depth && free; dy += 3) {
      for (let dx = 0; dx <= width && free; dx += 3) {
        if (!onSidewalk(ctx, c.x + dx, c.y - dy, 1.2, 0.5) || !ctx.occupied.free(c.x + dx, c.y - dy, 1.4)) free = false;
      }
    }
    if (free) return { x: c.x, y: c.y };
  }
  return { x: 0, y: -40 };
}

/** Sucht eine freie Fläche in der Nähe der Mitte und stellt die Möbel darauf. Gibt die Mitte der ersten Reihe zurück. */
export function buildGallery(ctx: PropContext): GalleryPlace | null {
  if (typeof window === 'undefined') return null;
  const vehicles = buildVehicleGallery(ctx, findFreeSpot);
  if (vehicles) return { x: vehicles.x, y: vehicles.y, spacing: VEHICLE_GALLERY_SPACING, vehicles };
  const ids = galleryIds(window.location.search);
  if (ids.length === 0) return null;
  const rows = Math.ceil(ids.length / GALLERY_PER_ROW);
  const width = Math.min(ids.length, GALLERY_PER_ROW) * GALLERY_SPACING;
  const depth = rows * GALLERY_SPACING + 2;
  const spot = findFreeSpot(ctx, width, depth);
  const heading = (Number(new URLSearchParams(window.location.search).get('dreh') ?? 0) * Math.PI) / 180;
  ids.forEach((id, i) => {
    const col = i % GALLERY_PER_ROW;
    const row = Math.floor(i / GALLERY_PER_ROW);
    const x = spot.x + GALLERY_SPACING / 2 + col * GALLERY_SPACING;
    const y = spot.y - row * GALLERY_SPACING;
    ctx.furniture.add(id, x, y, ctx.groundAt(x, y), heading, { tint: TINTS[i % TINTS.length], prints: PRINTS[id] });
  });
  return { x: spot.x + width / 2, y: spot.y - ((rows - 1) * GALLERY_SPACING) / 2, spacing: GALLERY_SPACING };
}
