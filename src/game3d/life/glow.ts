// Kleine Lichtpunkte und Lichtflecken für das Straßenleben: Glut von Zigaretten, Handybildschirme, Scheinwerferkegel
// auf dem Asphalt. Alles additiv, ohne echtes Licht (die zwölf echten Lichter gehören den Laternen, siehe atmosphere.ts).

import {
  AdditiveBlending,
  BufferAttribute,
  BufferGeometry,
  CanvasTexture,
  Points,
  PointsMaterial,
  type Texture,
} from 'three';

/** Weicher runder Fleck (hell in der Mitte), optional in die Länge gezogen. */
export function softSpot(stretch = 1): Texture {
  const width = 64;
  const height = Math.round(64 * stretch);
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  if (ctx) {
    ctx.save();
    ctx.scale(1, stretch);
    const gradient = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
    gradient.addColorStop(0, 'rgba(255,255,255,1)');
    gradient.addColorStop(0.35, 'rgba(255,255,255,0.45)');
    gradient.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, 64, 64);
    ctx.restore();
  }
  const texture = new CanvasTexture(canvas);
  texture.generateMipmaps = false;
  return texture;
}

/** Viele kleine Leuchtpunkte in einem Draw Call; jedes Bild neu befüllt. */
export class GlowPoints {
  readonly object: Points;
  private readonly positions: Float32Array;
  private readonly colors: Float32Array;
  private readonly geometry: BufferGeometry;
  private count = 0;

  constructor(
    private readonly capacity: number,
    size: number,
  ) {
    this.positions = new Float32Array(capacity * 3);
    this.colors = new Float32Array(capacity * 3);
    this.geometry = new BufferGeometry();
    this.geometry.setAttribute('position', new BufferAttribute(this.positions, 3));
    this.geometry.setAttribute('color', new BufferAttribute(this.colors, 3));
    const material = new PointsMaterial({
      size,
      map: softSpot(),
      vertexColors: true,
      blending: AdditiveBlending,
      depthWrite: false,
      transparent: true,
      sizeAttenuation: true,
      toneMapped: false,
    });
    this.object = new Points(this.geometry, material);
    this.object.frustumCulled = false;
    this.object.renderOrder = 2;
  }

  begin(): void {
    this.count = 0;
  }

  /** Ein Punkt in Szenen-Koordinaten mit Farbe (0xRRGGBB) und Helligkeit. */
  add(x: number, y: number, z: number, color: number, intensity: number): void {
    if (this.count >= this.capacity || intensity <= 0.01) return;
    const i = this.count++;
    this.positions[i * 3] = x;
    this.positions[i * 3 + 1] = y;
    this.positions[i * 3 + 2] = z;
    this.colors[i * 3] = (((color >> 16) & 255) / 255) * intensity;
    this.colors[i * 3 + 1] = (((color >> 8) & 255) / 255) * intensity;
    this.colors[i * 3 + 2] = ((color & 255) / 255) * intensity;
  }

  end(): void {
    this.geometry.setDrawRange(0, this.count);
    (this.geometry.getAttribute('position') as BufferAttribute).needsUpdate = true;
    (this.geometry.getAttribute('color') as BufferAttribute).needsUpdate = true;
    this.object.visible = this.count > 0;
  }

  dispose(): void {
    this.geometry.dispose();
    const material = this.object.material as PointsMaterial;
    material.map?.dispose();
    material.dispose();
  }
}
