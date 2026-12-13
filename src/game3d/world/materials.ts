// Die Materialien des Kiezes: ein Fassaden-Material für alle Häuser (Atlas), dazu Böden mit sich wiederholenden
// Texturen. Wenige Materialien heißt wenige Draw Calls. Die Pixelgröße (16 oder 32 Pixel pro Meter) lässt sich im
// Stil-Labor umschalten: Dann werden alle Texturen neu gemalt.

import {
  type CanvasTexture,
  Color,
  DoubleSide,
  MeshBasicMaterial,
  MeshStandardMaterial,
  NearestFilter,
  NoColorSpace,
  type Texture,
} from 'three';
import { keyedRandom } from '../../core';
import { type Atlas, buildAtlas, repeatTexture } from '../textures/atlas';
import type { PixelCanvas } from '../textures/pixels';
import {
  facadeTiles,
  paintAsphalt,
  paintCobble,
  paintGrass,
  paintPavement,
  paintRoof,
  paintTuff,
} from '../textures/tiles';

/** Kantenlänge der Bodentexturen in Metern. */
const GROUND_SIZE = 4;
/** Kantenlänge der Pfützen-Karte in Metern (größer als das Muster, damit sich Pfützen nicht sichtbar wiederholen). */
const PUDDLE_SIZE = 24;

type Painter = (canvas: PixelCanvas, d: number) => void;

export interface KiezMaterials {
  atlas: Atlas;
  facade: MeshStandardMaterial;
  asphalt: MeshStandardMaterial;
  pavement: MeshStandardMaterial;
  cobble: MeshStandardMaterial;
  grass: MeshStandardMaterial;
  roof: MeshStandardMaterial;
  tuff: MeshStandardMaterial;
  /** Einfarbige Kleinteile (Laternen, Bäume, Autos) mit Farbe pro Ecke. */
  props: MeshStandardMaterial;
  /** Leuchtende Kleinteile (Lampenköpfe, Rücklichter): Farbe pro Ecke, ohne Schatten und Licht. */
  glowProps: MeshBasicMaterial;
  /** Markierungen auf der Fahrbahn. */
  marking: MeshStandardMaterial;
  rail: MeshStandardMaterial;
  density: number;
  /** Malt alle Texturen mit anderer Pixelgröße neu. */
  setDensity(density: number): void;
  /** Nässe von 0 (trocken) bis 1 (Regen): macht Asphalt und Gehweg glatt und dunkel. */
  setWetness(wet: number): void;
  /** Wie stark Fenster und Schilder leuchten (0 am Tag). */
  setGlow(strength: number): void;
}

/** Pfützen als Rauheit: dunkle Flecken sind glatt (spiegeln), der Rest bleibt rau. */
function paintPuddles(canvas: PixelCanvas, d: number): void {
  const rng = keyedRandom('ground:puddles');
  canvas.fill(0xffffff);
  const count = 26;
  for (let i = 0; i < count; i++) {
    const cx = rng() * canvas.w;
    const cy = rng() * canvas.h;
    const rx = (0.5 + rng() * 1.6) * d;
    const ry = (0.3 + rng() * 0.9) * d;
    for (let y = Math.floor(cy - ry); y <= cy + ry; y++) {
      for (let x = Math.floor(cx - rx); x <= cx + rx; x++) {
        const dx = (x - cx) / rx;
        const dy = (y - cy) / ry;
        if (dx * dx + dy * dy <= 1) {
          // Über den Rand hinaus weiterzählen: Die Textur wiederholt sich.
          const px = ((x % canvas.w) + canvas.w) % canvas.w;
          const py = ((y % canvas.h) + canvas.h) % canvas.h;
          canvas.set(px, py, 0x101010);
        }
      }
    }
  }
}

export function createMaterials(density: number): KiezMaterials {
  const atlas = buildAtlas(facadeTiles(), density);

  const facade = new MeshStandardMaterial({
    map: atlas.color,
    emissiveMap: atlas.glow,
    emissive: new Color(0xffffff),
    emissiveIntensity: 1,
    roughness: 0.92,
    metalness: 0,
  });
  atlas.onChange(() => {
    facade.map = atlas.color;
    facade.emissiveMap = atlas.glow;
    facade.needsUpdate = true;
  });

  const ground = (painter: Painter, roughness: number) => {
    const texture = repeatTexture(GROUND_SIZE, density, painter);
    texture.repeat.set(1 / GROUND_SIZE, 1 / GROUND_SIZE);
    return { painter, material: new MeshStandardMaterial({ map: texture, roughness, metalness: 0 }) };
  };
  const grounds = {
    asphalt: ground(paintAsphalt, 0.95),
    pavement: ground(paintPavement, 0.95),
    cobble: ground(paintCobble, 0.95),
    grass: ground(paintGrass, 1),
    roof: ground(paintRoof, 0.9),
    tuff: ground(paintTuff, 0.95),
  };

  // Pfützen: eine Rauheits-Karte in grober Auflösung (acht Pixel pro Meter reichen, die Kanten bleiben pixelig).
  const makePuddles = (): CanvasTexture => {
    const texture = repeatTexture(PUDDLE_SIZE, 8, paintPuddles);
    texture.repeat.set(1 / PUDDLE_SIZE, 1 / PUDDLE_SIZE);
    texture.minFilter = NearestFilter;
    texture.generateMipmaps = false;
    texture.colorSpace = NoColorSpace;
    return texture;
  };
  const puddles = makePuddles();
  grounds.asphalt.material.roughnessMap = puddles;

  const props = new MeshStandardMaterial({ vertexColors: true, roughness: 0.8, metalness: 0.05, flatShading: true });
  const glowProps = new MeshBasicMaterial({ vertexColors: true, side: DoubleSide, fog: true });
  const marking = new MeshStandardMaterial({
    color: 0xd8d6cc,
    roughness: 0.8,
    polygonOffset: true,
    polygonOffsetFactor: -2,
    polygonOffsetUnits: -2,
  });
  const rail = new MeshStandardMaterial({
    color: 0x8a8f96,
    roughness: 0.3,
    metalness: 0.8,
    polygonOffset: true,
    polygonOffsetFactor: -2,
    polygonOffsetUnits: -2,
  });

  const materials: KiezMaterials = {
    atlas,
    facade,
    asphalt: grounds.asphalt.material,
    pavement: grounds.pavement.material,
    cobble: grounds.cobble.material,
    grass: grounds.grass.material,
    roof: grounds.roof.material,
    tuff: grounds.tuff.material,
    props,
    glowProps,
    marking,
    rail,
    density,
    setDensity(next) {
      if (next === materials.density) return;
      materials.density = next;
      atlas.setDensity(next);
      for (const entry of Object.values(grounds)) {
        const old = entry.material.map as Texture;
        const texture = repeatTexture(GROUND_SIZE, next, entry.painter);
        texture.repeat.set(1 / GROUND_SIZE, 1 / GROUND_SIZE);
        entry.material.map = texture;
        entry.material.needsUpdate = true;
        old.dispose();
      }
    },
    setWetness(wet) {
      // Trocken: überall rau. Nass: Pfützen spiegeln (Rauheit aus der Karte), der Rest glänzt matt.
      grounds.asphalt.material.roughness = 0.95 - wet * 0.4;
      grounds.asphalt.material.roughnessMap = wet > 0.05 ? puddles : null;
      grounds.asphalt.material.color.setScalar(1 - wet * 0.3);
      grounds.asphalt.material.needsUpdate = true;
      grounds.pavement.material.roughness = 0.95 - wet * 0.35;
      grounds.pavement.material.color.setScalar(1 - wet * 0.22);
      grounds.cobble.material.roughness = 0.95 - wet * 0.45;
      grounds.cobble.material.color.setScalar(1 - wet * 0.25);
    },
    setGlow(strength) {
      facade.emissiveIntensity = strength;
    },
  };
  return materials;
}
