#!/usr/bin/env python3
"""Materialkarten für Straße und Häuser am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): 2K je Feld, mit Höhe für echte Tiefe.

  python3 godot/tools/platz/build_materialien.py [--cache=/ordner]     (braucht numpy und Pillow, danach `godot --headless --path godot --import`)

  assets/platz/strasse/mat_farbe.webp     RGB = Farbe als Faktor um MEAN (wie assets/materials/farbe.jpg), A = Höhe (1 = oben)
  assets/platz/strasse/mat_flaeche.webp   RG = Normale (nor_gl), B = Rauheit, A = Verdeckung
                                          Pflaster (Feld 3): A = 0 Fuge, 0,55 bis 1 Stein mit eigenem Ton je Stein (siehe `stones`)

Quelle: Poly Haven (CC0). Die Reihenfolge der Felder steht auch in shaders/platz/strasse_mat.gdshaderinc (P_*), beide gleich halten.
"""
import json
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

MEAN = 0.35
SIZE = 2048
COLS, ROWS = 4, 2
LAYERS = [                                     # Name, Buntheit, Kontrast
    ("rough_block_wall", 0.75, 0.95),          # 0 Mauerwerk der Torburg
    ("asphalt_04", 0.4, 1.0),                  # 1 Asphalt
    ("asphalt_02", 0.4, 1.0),                  # 2 Asphalt mit Rissen
    ("cobblestone_floor_08", 0.45, 1.0),       # 3 Pflaster
    ("concrete_pavement", 0.6, 1.0),           # 4 Gehwegplatten
    ("red_brick_03", 0.8, 1.0),                # 5 Klinker
    ("painted_plaster_wall", 0.6, 1.0),        # 6 Putz
    ("granite_tile_03", 0.5, 1.0),             # 7 Granitplatten
]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "platz", "strasse")


def load(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"}), timeout=60).read()


def fetch(cache, name, kind, mode="RGB"):
    path = os.path.join(cache, f"{name}_{kind}_2k.jpg")
    if not os.path.exists(path):
        files = json.loads(load(f"https://api.polyhaven.com/files/{name}"))
        with open(path, "wb") as f:
            f.write(load(files[kind]["2k"]["jpg"]["url"]))
    return np.asarray(Image.open(path).convert(mode).resize((SIZE, SIZE)), np.float32) / 255.0


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-8), 1 / 2.4) - 0.055)


def stones(rough, seed=7):
    """Fugenmaske mit Ton je Stein. Die Höhenkarte taugt dafür nicht (tief liegende Steine sind so dunkel wie Fugen), die Rauheit trennt sauber."""
    from scipy import ndimage as nd
    soft = nd.gaussian_filter(rough, 4.0, mode="wrap")
    edge = (np.percentile(soft, 30) + np.percentile(soft, 95)) / 2
    core = nd.binary_opening(np.pad(soft < edge, 64, mode="wrap"), iterations=9)[64:-64, 64:-64]
    label, n = nd.label(core)
    same = np.arange(n + 1)
    for a, b in ((label[0], label[-1]), (label[:, 0], label[:, -1])):       # Steine, die über den Rand der Kachel laufen
        for i, j in set(zip(a.tolist(), b.tolist())):
            if i and j:
                same[same == same[i]] = same[j]
    tone = np.random.default_rng(seed).uniform(0.55, 1.0, n + 1)[same]
    _, near = nd.distance_transform_edt(label == 0, return_indices=True)
    each = tone[label[near[0], near[1]]]
    return each * np.clip((edge + 0.03 - nd.gaussian_filter(rough, 2.0, mode="wrap")) / 0.06, 0.0, 1.0), len(set(same[1:]))


def main():
    cache = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), "/tmp/ph2k")
    os.makedirs(cache, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    color = np.zeros((SIZE * ROWS, SIZE * COLS, 4), np.uint8)
    surface = np.zeros_like(color)
    for i, (name, chroma, contrast) in enumerate(LAYERS):
        diff, nor, arm = (fetch(cache, name, k) for k in ("Diffuse", "nor_gl", "arm"))
        high = fetch(cache, name, "Displacement", "L")
        lo, hi = np.percentile(high, (0.5, 99.5))
        high = np.clip((high - lo) / max(hi - lo, 1e-3), 0.0, 1.0)
        lin = to_linear(diff)
        grey = (lin @ np.array([0.2126, 0.7152, 0.0722], np.float32))[:, :, None]
        lin = grey + (lin - grey) * chroma
        lin = np.power(np.maximum(lin / lin.mean(axis=(0, 1)), 1e-4), contrast)
        lin = np.clip(lin / lin.mean(axis=(0, 1)) * MEAN, 0.0, 1.0)
        y, x = i // COLS * SIZE, i % COLS * SIZE
        color[y:y + SIZE, x:x + SIZE] = (np.dstack([to_srgb(lin), np.maximum(high, 0.01)]) * 255 + 0.5).astype(np.uint8)
        if name.startswith("cobblestone"):
            arm = arm.copy()
            arm[:, :, 0], n = stones(arm[:, :, 1])
            print(f"  {n} Steine, Fugenanteil {(arm[:, :, 0] < 0.3).mean():.2f}")
        surface[y:y + SIZE, x:x + SIZE] = (np.dstack([nor[:, :, :2], arm[:, :, 1], np.maximum(arm[:, :, 0], 0.01)]) * 255 + 0.5).astype(np.uint8)
        print(f"{i} {name:22s} Rauheit {arm[:, :, 1].mean():.2f}  Höhe {high.mean():.2f}")
    for key, data in (("mat_farbe", color), ("mat_flaeche", surface)):
        path = os.path.join(OUT, key + ".webp")
        Image.fromarray(data, "RGBA").save(path, quality=76, method=3, exact=True)
        print(path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
