#!/usr/bin/env python3
"""Materialien der Grafikprobe (Auftrag 57): lädt die Karten von Poly Haven (CC0) und packt sie in zwei Sammelbilder mit 4 x 4 Feldern.

  python3 godot/tools/build_materials.py [--cache=/tmp/ph]     (braucht Pillow und numpy, danach `godot --headless --path godot --import`)

  assets/materials/farbe.jpg      Farbe als Faktor: jedes Feld ist auf denselben Mittelwert gebracht (linear MEAN), mit eingerechneter Verdeckung.
                                  Im Shader: unsere Farbe * Textur / MEAN. So bleibt jedes Haus in seiner Farbe, die Textur bringt nur die Oberfläche.
  assets/materials/flaeche.jpg    R, G = Normale (nor_gl), B = Rauheit

Die Reihenfolge der Felder steht auch in shaders/material.gdshaderinc (M_*), beide Listen müssen übereinstimmen.
"""
import io
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

MEAN = 0.35
SIZE = 1024
# Name bei Poly Haven, Buntheit (1 = wie im Foto, 0 = grau), Kontrast der Farbe
LAYERS = [
    ("painted_plaster_wall", 0.6, 1.0),     # 0 Putz glatt
    ("white_plaster_02", 0.5, 1.0),         # 1 Putz rau
    ("plaster_grey_04", 0.6, 0.9),          # 2 Putz verwittert
    ("red_brick_03", 0.8, 1.0),             # 3 Klinker
    ("factory_brick", 0.8, 1.0),            # 4 Klinker hell
    ("castle_brick_07", 0.7, 0.9),          # 5 Klinker alt
    ("medieval_blocks_03", 0.8, 1.0),       # 6 Quader der Torburg
    ("asphalt_04", 0.5, 1.0),               # 7 Asphalt
    ("asphalt_02", 0.5, 1.0),               # 8 Asphalt mit Rissen
    ("cobblestone_floor_04", 0.25, 0.9),    # 9 Kleinpflaster (Moos entfärbt)
    ("concrete_pavement", 0.6, 1.0),        # 10 Gehwegplatten
    ("rock_tile_floor", 0.6, 0.9),          # 11 Naturstein
    ("grey_roof_tiles_02", 0.7, 1.0),       # 12 Schiefer
    ("clay_roof_tiles_02", 0.5, 0.9),       # 13 Ziegel
    ("weathered_brown_planks", 0.7, 1.0),   # 14 Holz
]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "materials")


def fetch(cache, name, kind):
    path = os.path.join(cache, f"{name}_{kind}.jpg")
    if not os.path.exists(path):
        url = f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{name}/{name}_{kind}_1k.jpg"
        req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
        with urllib.request.urlopen(req) as r, open(path, "wb") as f:
            f.write(r.read())
    return np.asarray(Image.open(path).convert("RGB").resize((SIZE, SIZE)), dtype=np.float32) / 255.0


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-8), 1 / 2.4) - 0.055)


def main():
    cache = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), "/tmp/ph")
    os.makedirs(cache, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    color = np.full((SIZE * 4, SIZE * 4, 3), MEAN, np.float32)
    surface = np.zeros((SIZE * 4, SIZE * 4, 3), np.float32)
    surface[:] = (0.5, 0.5, 0.8)
    for i, (name, chroma, contrast) in enumerate(LAYERS):
        diff, nor, arm = (fetch(cache, name, k) for k in ("diff", "nor_gl", "arm"))
        lin = to_linear(diff) * (0.4 + 0.6 * arm[:, :, :1])
        grey = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        lin = grey[:, :, None] + (lin - grey[:, :, None]) * chroma
        lin = lin / lin.mean(axis=(0, 1))
        lin = np.power(np.maximum(lin, 1e-4), contrast)
        lin = np.clip(lin / lin.mean(axis=(0, 1)) * MEAN, 0.0, 1.0)
        y, x = i // 4 * SIZE, i % 4 * SIZE
        color[y:y + SIZE, x:x + SIZE] = lin
        surface[y:y + SIZE, x:x + SIZE] = np.dstack([nor[:, :, 0], nor[:, :, 1], arm[:, :, 1]])
        print(f"{i:2d} {name:24s} Mittel {lin.mean():.3f}  Rauheit {arm[:, :, 1].mean():.2f}")
    for name, data in (("farbe", to_srgb(color)), ("flaeche", surface)):
        path = os.path.join(OUT, name + ".jpg")
        Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, quality=90, subsampling=0, optimize=True)
        print(path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
