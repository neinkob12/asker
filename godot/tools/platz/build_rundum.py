#!/usr/bin/env python3
"""Rundbild des Platzes für die Spiegelung in Scheiben (Auftrag 68, docs/platz/strasse.md).
  python3 -I godot/tools/platz/build_rundum.py <ordner>   liest r_<tag|nacht>_<px|nx|pz|nz|py|ny>.png (90° Blickwinkel, Kamera bei -3, 4, 18)
  und dasselbe als s_<tag|nacht>_… aus der Severinstraße (Kamera bei -28, 3, -62). Ohne r_-Bilder bleibt der Platz aus der Datei stehen.
  -> assets/platz/strasse/rundum.webp (je 2048 x 1024: Platz Tag, Platz Nacht, Straße Tag, Straße Nacht), danach --import"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent.parent / "assets" / "platz" / "strasse" / "rundum.webp"
W, H = 2048, 1024


def faces(folder, time, place):
    out = {}
    for f in ("px", "nx", "pz", "nz", "py", "ny"):
        im = Image.open(Path(folder) / f"{place}_{time}_{f}.png").convert("RGB")
        s = im.height                                       # 90° gelten für die Höhe, die Mitte ist quadratisch
        a = np.asarray(im.crop(((im.width - s) // 2, 0, (im.width + s) // 2, s)), np.float32) / 255
        out[f] = a
    return out


def pano(fs):
    az = ((np.arange(W) + 0.5) / W - 0.5) * 2 * np.pi
    el = (0.5 - (np.arange(H) + 0.5) / H) * np.pi
    az, el = np.meshgrid(az, el)
    d = np.stack([np.cos(el) * np.cos(az), np.sin(el), np.cos(el) * np.sin(az)], -1)
    # Blick, rechts, oben wie `look_at` in Godot; oben und unten war der Blick um 0,001 nach +x gekippt
    axes = {"px": ((1, 0, 0), (0, 1, 0)), "nx": ((-1, 0, 0), (0, 1, 0)), "pz": ((0, 0, 1), (0, 1, 0)), "nz": ((0, 0, -1), (0, 1, 0)),
            "py": ((0, 1, 0), (-1, 0, 0)), "ny": ((0, -1, 0), (1, 0, 0))}
    out, best = np.zeros((H, W, 3), np.float32), np.full((H, W), -1.0)
    for k, (f, u) in axes.items():
        f, u = np.array(f, float), np.array(u, float)
        r = np.cross(f, u)
        z = d @ f
        x, y = (d @ r) / np.maximum(z, 1e-6), (d @ u) / np.maximum(z, 1e-6)
        hit = (z > best) & (np.abs(x) <= 1.001) & (np.abs(y) <= 1.001) & (z > 0)
        n = fs[k].shape[0]
        i = np.clip(((x + 1) / 2 * n).astype(int), 0, n - 1)
        j = np.clip(((1 - y) / 2 * n).astype(int), 0, n - 1)
        out[hit] = fs[k][j[hit], i[hit]]
        best[hit] = z[hit]
    return out


def main(folder):
    rows = []
    old = None
    if not (Path(folder) / "r_tag_px.png").exists():
        old = np.asarray(Image.open(OUT).convert("RGB"), np.float32) / 255
    for place, t in (("r", "tag"), ("r", "nacht"), ("s", "tag"), ("s", "nacht")):
        if place == "r" and old is not None:
            rows.append(old[H * len(rows):H * (len(rows) + 1)])
            continue
        p = pano(faces(folder, t, place))
        if t == "tag":                                      # Himmel am Horizont wird 0,62 (linear), so passt `probe_horizont` als Maßstab
            lin = p ** 2.2
            # oberes Viertel statt der Mitte: Im Band stehen auch Häuser und Bäume
            sky = np.percentile((lin[int(H * 0.05):int(H * 0.12)] if place == "s" else lin[int(H * 0.25):int(H * 0.32)]).mean(-1), 75)
            print(place, "Himmel", round(float(sky), 3), "Faktor", round(0.62 / float(sky), 2))
            p = np.clip(lin * 0.62 / max(sky, 1e-3), 0, 1) ** (1 / 2.2)
        rows.append(p)
    a = np.vstack(rows)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8)).save(OUT, quality=88, method=6)
    print(OUT, OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1])
