"""Gemeinsames für die Modelle „dienste“ (Auftrag 67): Sammelbild und kleine Helfer. Gebaut wird mit build_shop_dienste.py."""
import math

import numpy as np

import shopkit
from shopkit import mix, rot, rrect, seed  # noqa: F401
from shopretail_kit import R, RetailSheet

CHROM, STAHL, MESSING, SCHWARZ = "#c4c8cb", "#9a9ea2", "#b8954a", "#1d1e20"
NUSS, EICHE, WEISS = "#5a3d28", "#b08a5a", "#ece9e2"
BUNT = ["#c23a2e", "#e0a02a", "#2f6a9a", "#3f8a55", "#8a4a8a", "#e8e2d2", "#2a2c34", "#d9708a", "#3aa0a0", "#e06a2a"]


def make_sheet():
    import shopdienste_bilder as img
    if not img.ITEMS:
        for fn in img.ALL:
            fn()
    s = RetailSheet()
    for k, im in img.ITEMS.items():
        s.put(k, im.resize((max(1, round(im.width * 0.62)), max(1, round(im.height * 0.62)))))
    s.pack()
    return s


def wand(name, **kw):
    """Hängt an der Wand (Rückseite z = 0) oder steht auf einem Möbel: kein Bodenschatten."""
    kw.setdefault("ao", 0.08)
    kw.setdefault("worn", 0.3)
    kw.setdefault("grime", 0.03)
    return R(name, ground=False, **kw)


def lage(p, at, turn=None):
    alt = (np.array(p.at, float), np.array(p.turn, float))
    p.place(alt[0] + alt[1] @ np.asarray(at, float), alt[1] if turn is None else alt[1] @ turn)
    return alt


def glas(p, c, size, alpha=0.16, color="#dff0f2"):
    p.alpha = alpha
    p.box("glas", c, size, color, bevel=0)


def glanz(p, name_or_f, c, size, glow=1.4):
    p.glow = glow
    p.box("licht", c, size, name_or_f, n=0)
    p.glow = 0.0


def rahmen(p, w, h, c=(0, 0, 0), t=0.03, d=0.03, color="#5a3a22", mat="nussbaum", cell=None, tief=0.4, bevel=0.005):
    """Rahmen um ein Bild: Mitte c (Rückseite bei c.z), Außenmaß w × h."""
    x, y, z = c
    for s in (-1, 1):
        p.box(mat, (x, y + s * (h / 2 - t / 2), z + d / 2), (w, t, d), color, bevel=bevel)
        p.box(mat, (x + s * (w / 2 - t / 2), y, z + d / 2), (t, h - 2 * t + 0.002, d), color, bevel=bevel)
    if cell:
        p.box("karton", (x, y, z + d * tief / 2), (w - t, h - t, d * tief), "#d8d0c0", n=0)
        p.label(cell, (x, y, z + d * tief + 0.0006), (w - 2 * t + 0.002, h - 2 * t + 0.002))


def beine(p, mat, w, d, h, t, color):
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.b(mat, sx * (w / 2 - t / 2), 0, sz * (d / 2 - t / 2), t, h, t, color, bevel=min(0.004, t / 4))


def ring(p, mat, c, r, t, color, axis="y", seg=14, sides=6, turn=None):
    a = np.linspace(0, 2 * math.pi, sides + 1)
    p.lathe(mat, [(r + t * math.cos(q), t * math.sin(q)) for q in a], color, seg=seg, axis=axis, at=c, turn=turn, crease=80)
