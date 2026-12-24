#!/usr/bin/env python3
"""Wo der Boden am Vorzeige-Platz abgefahren und schmutzig ist (Auftrag 68, docs/platz/strasse.md): aus Spuren, Hauskanten und Türen gerechnet.
  python3 godot/tools/platz/build_spuren.py   ->  assets/platz/strasse/spuren.webp, danach --import
R = Rollspuren der Räder, G = Öl und dunkle Mitte der Spur (vor Haltelinien stärker), B = Dreck an Hauswänden, A = 255 - schwarze Bremsspuren"""
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent.parent
CENTER, SIZE, METERS = (-3.0, 18.0), 4096, 250.0           # gleich mit SPUREN in shaders/platz/boden.gdshaderinc
K = SIZE / METERS
FLIP = -1                                                      # Grundrisse stehen mit y nach Norden in den Daten


def px(x, z):
    return (x - CENTER[0]) * K + SIZE / 2, (z - CENTER[1]) * K + SIZE / 2


def side(pts, d):
    out = []
    for i, p in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        t = np.subtract(b, a)
        t = t / max(np.linalg.norm(t), 1e-6)
        out.append((p[0] - t[1] * d, p[1] + t[0] * d))
    return out


def main():
    rng = random.Random("spuren")
    lanes = json.loads((ROOT / "data" / "lanes.json").read_text())["lanes"]
    place = json.loads((ROOT / "data" / "placement.json").read_text())
    wheel, oil, skid, wall = (Image.new("L", (SIZE, SIZE)) for _ in range(4))
    dw, do, ds, da = (ImageDraw.Draw(q) for q in (wheel, oil, skid, wall))
    for lane in lanes:
        q = lane["pts"]
        pts = [(q[i], q[i + 1]) for i in range(0, len(q) - 1, 2)]
        if min(math.hypot(x - CENTER[0], z - CENTER[1]) for x, z in pts) > METERS * 0.75 or len(pts) < 2:
            continue
        for s in (-0.76, 0.76):
            dw.line([px(*p) for p in side(pts, s)], fill=200, width=int(0.42 * K), joint="curve")
        do.line([px(*p) for p in pts], fill=110, width=int(0.5 * K), joint="curve")
        total = lane.get("length", 0)
        if total > 12 and lane.get("kind") == "road" and rng.random() < 0.95:     # Bremsspuren vor dem Ende
            tail, run = [], 0.0
            goal = rng.uniform(5, 10)
            for a, b in zip(pts[::-1], pts[-2::-1]):
                run += math.dist(a, b)
                if run > goal + 3:
                    break
                if run > 1.5:
                    tail.append(a)
            if len(tail) > 1:
                off = rng.uniform(-0.25, 0.25)
                for s in (-0.76, 0.76):
                    ds.line([px(*p) for p in side(tail, s + off)], fill=rng.randint(90, 200), width=max(2, int(0.17 * K)), joint="curve")
            do.line([px(*p) for p in pts[-max(2, len(pts) // 4):]], fill=220, width=int(0.55 * K), joint="curve")
    for f in place["footprints"]:
        poly = [px(f[i], FLIP * f[i + 1]) for i in range(0, len(f), 2)]
        if any(-200 < x < SIZE + 200 and -200 < y < SIZE + 200 for x, y in poly):
            da.line([*poly, poly[0]], fill=255, width=int(0.3 * K), joint="curve")
    blur = lambda im, m: im.filter(ImageFilter.GaussianBlur(m * K))
    dirt = ImageChops.lighter(blur(wall, 0.1), blur(wall, 0.45).point(lambda v: min(255, v * 2)))
    out = Image.merge("RGBA", (blur(wheel, 0.1), blur(oil, 0.16), dirt, ImageChops.invert(blur(skid, 0.02))))
    path = ROOT / "assets" / "platz" / "strasse" / "spuren.webp"
    out.save(path, quality=80, method=2, exact=True)
    print(path, path.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
