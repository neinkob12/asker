// Kleine Dinge in der Hand der Figuren und der Ego-Sicht. Aus Grundformen, ohne Bilddateien. Alles in Metern.

import {
  BoxGeometry,
  CanvasTexture,
  Color,
  Group,
  Mesh,
  MeshBasicMaterial,
  MeshStandardMaterial,
  NearestFilter,
  PlaneGeometry,
  SRGBColorSpace,
  type Texture,
} from 'three';
import { mix, PixelCanvas, shade } from '../textures/pixels';

export interface Prop {
  readonly object: Group;
  dispose(): void;
}

export function pixelTexture(canvas: PixelCanvas): CanvasTexture {
  const texture = new CanvasTexture(canvas.toCanvas());
  texture.colorSpace = SRGBColorSpace;
  texture.magFilter = NearestFilter;
  texture.minFilter = NearestFilter;
  texture.generateMipmaps = false;
  return texture;
}

export interface PhoneOptions {
  /** Breite, Höhe, Tiefe in Metern. */
  size?: readonly [number, number, number];
  /** Bild des Bildschirms (sonst eine glatte helle Fläche). */
  screen?: Texture;
  screenColor?: number;
}

/**
 * Ein Handy im Hochformat: dunkler Körper, leuchtende Vorderseite (Blick nach +Z). Ohne Angaben so groß wie in der
 * Hand einer Figur aus dem Code (5 × 10 Pixel des Figurenbogens).
 */
export function createPhone(options: PhoneOptions = {}): Prop {
  const [w, h, d] = options.size ?? [5.2 / 64, 9.6 / 64, 1.2 / 64];
  const bodyGeometry = new BoxGeometry(w, h, d);
  const bodyMaterial = new MeshStandardMaterial({ color: 0x17171c, roughness: 0.45, metalness: 0.25 });
  const screenGeometry = new PlaneGeometry(w * 0.9, h * 0.94);
  // Heller als weiß dargestellt, damit der Bloom-Pass den Schein aufgreift.
  const screenMaterial = new MeshBasicMaterial({
    map: options.screen ?? null,
    color: new Color(options.screen ? 0xffffff : (options.screenColor ?? 0xa9d6ff)).multiplyScalar(
      options.screen ? 1.25 : 1.5,
    ),
    toneMapped: false,
  });
  const body = new Mesh(bodyGeometry, bodyMaterial);
  const screen = new Mesh(screenGeometry, screenMaterial);
  screen.position.z = d / 2 + 0.0004;
  const object = new Group();
  object.add(body, screen);
  return {
    object,
    dispose(): void {
      bodyGeometry.dispose();
      bodyMaterial.dispose();
      screenGeometry.dispose();
      screenMaterial.dispose();
    },
  };
}

/** Ein Tütchen: dünner heller Beutel mit Verschlussleiste und ein paar grünen Brocken darin (flach, Blick nach +Z). */
export function createBag(rng: () => number): Prop {
  const [w, h, d] = [0.056, 0.078, 0.005];
  const geometries: BoxGeometry[] = [];
  const materials: MeshStandardMaterial[] = [];
  const object = new Group();
  const add = (geometry: BoxGeometry, material: MeshStandardMaterial, x: number, y: number, z: number): Mesh => {
    geometries.push(geometry);
    const mesh = new Mesh(geometry, material);
    mesh.position.set(x, y, z);
    object.add(mesh);
    return mesh;
  };
  const film = new MeshStandardMaterial({ color: 0xdfe9ee, roughness: 0.25, transparent: true, opacity: 0.55 });
  const zip = new MeshStandardMaterial({ color: 0x3f7fc4, roughness: 0.6 });
  materials.push(film, zip);
  add(new BoxGeometry(w, h, d), film, 0, 0, 0);
  add(new BoxGeometry(w, 0.007, d + 0.002), zip, 0, h / 2 - 0.016, 0);
  // Der Inhalt: kleine Brocken in zwei Grüntönen, fest aus dem Zufall des Schlüssels verstreut.
  const greens = [
    new MeshStandardMaterial({ color: 0x6f9a3c, roughness: 0.9 }),
    new MeshStandardMaterial({ color: 0x4f7a2a, roughness: 0.9 }),
  ];
  materials.push(...greens);
  for (let i = 0; i < 9; i++) {
    const size = 0.009 + rng() * 0.009;
    add(
      new BoxGeometry(size, size * (0.7 + rng() * 0.5), size),
      greens[i % 2],
      (rng() - 0.5) * (w - 0.02),
      -h / 2 + 0.012 + rng() * (h - 0.05),
      (rng() - 0.5) * 0.002,
    );
  }
  return {
    object,
    dispose(): void {
      for (const g of geometries) g.dispose();
      for (const m of materials) m.dispose();
    },
  };
}

/** Ein kleiner Stapel Scheine, leicht gefächert (Blick nach +Z, lang entlang x). Erfundene, einfache Scheine. */
export function createCash(rng: () => number): Prop {
  const [w, h, d] = [0.12, 0.064, 0.0016];
  const object = new Group();
  const geometry = new BoxGeometry(w, h, d);
  const textures: CanvasTexture[] = [];
  const materials: MeshStandardMaterial[] = [];
  const palette = [0x9fc3d8, 0xb7d3a2, 0xd6b778];
  palette.forEach((base, i) => {
    const canvas = new PixelCanvas(30, 16);
    canvas.fill(base);
    canvas.frame(1, 1, 28, 14, shade(base, 0.7));
    canvas.rect(11, 3, 8, 10, mix(base, 0xffffff, 0.3));
    canvas.frame(11, 3, 8, 10, shade(base, 0.8));
    canvas.text('50', 3, 5, shade(base, 0.6));
    canvas.text('50', 21, 5, shade(base, 0.6));
    canvas.grain(rng, 0, 0, 30, 16, 0.04);
    const texture = pixelTexture(canvas);
    textures.push(texture);
    const material = new MeshStandardMaterial({ map: texture, roughness: 0.85 });
    materials.push(material);
    const bill = new Mesh(geometry, material);
    bill.position.set((i - 1) * 0.012, (i - 1) * 0.004, i * 0.0022);
    bill.rotation.z = (i - 1) * 0.1;
    object.add(bill);
  });
  return {
    object,
    dispose(): void {
      geometry.dispose();
      for (const t of textures) t.dispose();
      for (const m of materials) m.dispose();
    },
  };
}
