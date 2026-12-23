#!/usr/bin/env python3
"""Bilder für das Schießen (Auftrag 65): Mündungsfeuer, Rauch und Einschusslöcher, alles gerechnet, nichts aus dem Netz.

  python3 godot/tools/build_gun_fx.py        # danach einmal --import

assets/fx/feuer.png   4 × 2 Felder: oben vier Sterne (von hinten gesehen), unten vier Zungen (von der Seite, Mündung links)
assets/fx/rauch.png   2 × 2 Felder: vier weiche Ballen
assets/fx/loch.png    4 × 2 Felder: Putz, Blech, Glas, Holz, je zwei Fassungen
"""
import pathlib

import numpy as np
from PIL import Image, ImageFilter

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "fx"
S = 128


def grid():
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    return (x - S / 2 + 0.5) / (S / 2), (y - S / 2 + 0.5) / (S / 2)


def noise(r, cells):
    n = Image.fromarray((r.random((cells, cells)) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)
    return np.asarray(n, np.float32) / 255


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def fire_rgb(heat):
    """heat 0..1: außen dunkles Orange, innen fast weiß"""
    keys = np.array([[0.55, 0.13, 0.02], [1.0, 0.42, 0.08], [1.0, 0.74, 0.3], [1.0, 0.95, 0.78]])
    f = np.clip(heat, 0, 1) * 3
    i = np.clip(f.astype(int), 0, 2)
    t = (f - i)[..., None]
    return keys[i] * (1 - t) + keys[i + 1] * t


def star(k):
    r = np.random.default_rng(650 + k)
    x, y = grid()
    rad, ang = np.hypot(x, y), np.arctan2(y, x)
    reach = np.full_like(rad, 0.2)
    n = [5, 3, 6, 4][k]
    for j in range(n):
        a = j / n * 2 * np.pi + r.uniform(-0.35, 0.35)
        d = np.abs(np.angle(np.exp(1j * (ang - a))))
        reach = np.maximum(reach, r.uniform(0.45, 0.98) * np.exp(-(d / r.uniform(0.18, 0.4)) ** 2))
    reach *= 0.82 + 0.36 * noise(r, 9)
    heat = np.clip(1 - rad / np.maximum(reach, 0.02), 0, 1)
    core = np.clip(1 - rad / 0.24, 0, 1)
    v = np.clip(heat ** 0.8 + core, 0, 1)
    return np.dstack([fire_rgb(v * 1.05), smooth(0.0, 0.35, v)])


def tongue(k):
    r = np.random.default_rng(690 + k)
    x, y = grid()
    u = (x + 1) / 2                                   # 0 an der Mündung, 1 Spitze
    ln = r.uniform(0.7, 0.97)
    w = 0.42 * np.sin(np.pi * np.clip(u / ln, 0, 1) ** 0.55) * (1 - 0.35 * u) + 0.05
    bend = (noise(r, 4) - 0.5) * 0.35 * u
    v = np.clip(1 - np.abs(y + bend) / np.maximum(w * (0.7 + 0.6 * noise(r, 7)), 0.02), 0, 1) * smooth(ln, ln * 0.6, u) * smooth(0, 0.05, u)
    return np.dstack([fire_rgb(v * (1.15 - 0.4 * u)), smooth(0.0, 0.4, v)])


def puff(k):
    r = np.random.default_rng(710 + k)
    x, y = grid()
    v = np.zeros_like(x)
    for _ in range(9):
        a, d = r.uniform(0, 2 * np.pi), r.uniform(0, 0.42)
        s = r.uniform(0.2, 0.36)
        v += np.exp(-(((x - d * np.cos(a)) ** 2 + (y - d * np.sin(a)) ** 2) / s ** 2)) * r.uniform(0.35, 0.8)
    v = np.clip(v * (0.6 + 0.8 * noise(r, 7)), 0, 1.2) / 1.2 * smooth(1.0, 0.55, np.hypot(x, y))
    g = 0.78 + 0.22 * noise(r, 5)
    return np.dstack([g, g, g, v])


def hole(kind, k):
    r = np.random.default_rng(730 + kind * 10 + k)
    x, y = grid()
    rad, ang = np.hypot(x, y), np.arctan2(y, x)
    rough = np.interp(ang, np.linspace(-np.pi, np.pi, 15), np.append(w := r.uniform(0.7, 1.3, 14), w[0]))
    rgb, al = np.zeros((S, S, 3)), np.zeros((S, S))
    if kind == 0:                                     # Putz: heller Krater, dunkle Mitte, Staubhof
        crater = rad < 0.52 * rough
        rgb[:] = 0.62
        al = 0.34 * smooth(1.0, 0.4, rad)
        shade = 0.74 + 0.2 * (-y / 0.55) + 0.12 * (noise(r, 14) - 0.5)
        rgb[crater] = np.clip(shade, 0.4, 0.92)[crater, None] * np.array([1.0, 0.97, 0.92])
        al[crater] = 1
        core = rad < 0.19 * rough
        rgb[core] = 0.07
    elif kind == 1:                                   # Blech: blanker Rand, eingedellt, schwarzes Loch
        dent = rad < 0.62
        rgb[:] = np.clip(0.4 - 0.55 * y, 0.08, 0.95)[..., None]
        al = np.where(dent, 0.5 * smooth(0.62, 0.3, rad), 0)
        rim = rad < 0.34 * (0.85 + 0.3 * (rough - 0.7))
        rgb[rim] = np.clip(0.78 - 0.5 * y, 0.3, 1.0)[rim, None]
        al[rim] = 1
        core = rad < 0.2 * (0.8 + 0.3 * rough)
        rgb[core] = 0.03
    elif kind == 2:                                   # Glas: Loch, matter Hof, Risse
        rgb[:] = 0.93
        al = 0.75 * smooth(0.34, 0.12, rad)
        for j in range(r.integers(8, 12)):
            a, ln = r.uniform(-np.pi, np.pi), r.uniform(0.5, 1.0)
            a2 = a + 0.07 * np.sin(rad * r.uniform(3, 9) + j) * r.uniform(-1, 1)
            d = np.abs(np.angle(np.exp(1j * (ang - a2)))) * rad
            al = np.maximum(al, (d < 0.016) * (rad < ln) * 0.95 * (1 - 0.5 * rad))
        for q in (0.33, 0.6):
            al = np.maximum(al, (np.abs(rad - q * (0.9 + 0.2 * rough * 0.7)) < 0.014) * (noise(r, 8) > 0.5) * 0.7)
        core = rad < 0.09 * rough
        rgb[core], al[core] = 0.02, 1
    else:                                             # Holz: Splitter längs der Faser
        lx, ly = x * 1.9, y * (0.75 + 0.25 * noise(r, 10))
        torn = np.hypot(lx, ly) < 0.72 * (0.6 + 0.8 * np.repeat(r.random((1, S // 4)), 4, 1))
        rgb[:] = np.array([0.8, 0.62, 0.4]) * (0.75 + 0.4 * np.repeat(r.random((1, S // 2)), 2, 1))[..., None]
        al = torn.astype(float)
        core = np.hypot(x * 1.2, y) < 0.18 * rough
        rgb[core], al[core] = 0.05, 1
    return np.dstack([rgb, al])


def save(name, rows):
    a = np.clip(np.vstack([np.hstack(r) for r in rows]), 0, 1)
    im = Image.fromarray((a * 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(0.6))
    OUT.mkdir(parents=True, exist_ok=True)
    im.save(OUT / name, optimize=True)


save("feuer.png", [[star(k) for k in range(4)], [tongue(k) for k in range(4)]])
save("rauch.png", [[puff(0), puff(1)], [puff(2), puff(3)]])
save("loch.png", [[hole(k, 0) for k in range(4)], [hole(k, 1) for k in range(4)]])
