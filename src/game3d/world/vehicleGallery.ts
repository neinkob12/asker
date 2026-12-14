// Fahrzeuggalerie für das Labor (`?fahrzeuge=alle` oder `?fahrzeuge=klein,van`): stellt die Straßenfahrzeuge aus Blender in
// eine Reihe auf eine freie Fläche, damit man sie aus der Nähe ansehen kann (Tag und Nacht, `&nacht=1` im Labor).
// `&dreh=<Grad>` dreht alle (0 = Nase nach Osten, von Süden gesehen die Seite), `&fokus=<n>` stellt die Kamera vor das n-te,
// `&abstand=`, `&hoehe=` und `&oben=` stellen sie ein (siehe lab/main.ts). `&stufe=far` zeigt die einfache Stufe.
// Nur zum Ansehen: ohne den Adressparameter passiert hier nichts.

import { Quaternion, Vector3 } from 'three';
import type { PropContext } from './placement';
import {
  createVehicleMaterial,
  createVehicleMesh,
  setVehiclePaint,
  type VehicleLod,
  type VehicleMaterial,
  type VehicleMesh,
  vehicleGeometry,
  vehicleMeshChanged,
} from './vehicles';

/** Fahrzeuge der Galerie in fester Reihenfolge. */
export const VEHICLE_GALLERY_IDS = ['klein', 'kombi', 'limousine', 'suv', 'van', 'taxi', 'bike', 'escooter'] as const;

/** Abstand der Fahrzeuge in der Reihe (Meter, Nase an Heck). */
export const VEHICLE_GALLERY_SPACING = 6.4;

const PAINTS = [0xb21f24, 0x2f5f9a, 0x2c7a4a, 0xe2e0d8, 0x3a3d42, 0xd9a21b, 0xf2d12a, 0x7a2f6a];

export function vehicleGalleryIds(search: string): string[] {
  const value = new URLSearchParams(search).get('fahrzeuge');
  if (!value) return [];
  if (value === 'alle' || value === '1') return [...VEHICLE_GALLERY_IDS];
  return value.split(',').filter((id) => (VEHICLE_GALLERY_IDS as readonly string[]).includes(id));
}

export interface VehicleGallery {
  /** Mitte der Reihe (Szene x, Kiez y). */
  x: number;
  y: number;
  meshes: VehicleMesh[];
  material: VehicleMaterial;
}

/** Stellt die Fahrzeuge auf eine freie Fläche. `findSpot` kommt aus gallery.ts (gleiche Suche wie bei den Möbeln). */
export function buildVehicleGallery(
  ctx: PropContext,
  findSpot: (ctx: PropContext, width: number, depth: number) => { x: number; y: number },
): VehicleGallery | null {
  if (typeof window === 'undefined') return null;
  const params = new URLSearchParams(window.location.search);
  const ids = vehicleGalleryIds(window.location.search);
  if (ids.length === 0) return null;
  const lod: VehicleLod = params.get('stufe') === 'far' ? 'far' : 'near';
  const width = ids.length * VEHICLE_GALLERY_SPACING;
  const spot = findSpot(ctx, width, 8);
  const heading = (Number(params.get('dreh') ?? 0) * Math.PI) / 180;
  const material = createVehicleMaterial({ lights: false });
  const meshes: VehicleMesh[] = [];
  const quaternion = new Quaternion();
  const axis = new Vector3(0, 1, 0);
  ids.forEach((id, i) => {
    const mesh = createVehicleMesh(vehicleGeometry(id, lod), material, 1);
    mesh.frustumCulled = false;
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    const x = spot.x + VEHICLE_GALLERY_SPACING / 2 + i * VEHICLE_GALLERY_SPACING;
    const y = spot.y;
    quaternion.setFromAxisAngle(axis, heading);
    mesh.setMatrixAt(0, mesh.matrix.compose(new Vector3(x, ctx.groundAt(x, y), -y), quaternion, new Vector3(1, 1, 1)));
    setVehiclePaint(mesh, 0, PAINTS[i % PAINTS.length]);
    mesh.count = 1;
    vehicleMeshChanged(mesh);
    meshes.push(mesh);
  });
  return { x: spot.x + width / 2, y: spot.y, meshes, material };
}
