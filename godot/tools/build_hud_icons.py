#!/usr/bin/env python3
"""Zeichnet die Symbole der Bildschirm-Anzeige (Auftrag 56, Strang hud): weiße Formen auf durchsichtigem Grund, ein Bogen.

    pip install pillow
    python3 godot/tools/build_hud_icons.py        # schreibt godot/assets/ui/hud_icons.png und godot/data/hud_icons.json

Eigene Zeichnungen, keine fremden Symbole. Ein neues Symbol ist eine Funktion mit `@icon("name")`; gezeichnet wird auf
100 × 100 Einheiten, y nach unten. Die Farbe kommt im Spiel dazu, die Silhouetten der Waffen kommen aus den 3D-Modellen
(`scripts/ui/hud_icons.gd`).
"""
from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "assets" / "ui" / "hud_icons.png"
INDEX = HERE.parent / "data" / "hud_icons.json"
CELL, SS, COLS = 128, 6, 10
ICONS: list = []


class Pen:
    """Zeichnet in eine Maske; `cut=True` nimmt weg."""

    def __init__(self):
        self.k = CELL * SS / 112.0            # 100 Einheiten plus 6 Rand je Seite
        self.img = Image.new("L", (CELL * SS, CELL * SS), 0)
        self.d = ImageDraw.Draw(self.img)

    def p(self, x, y):
        return ((x + 6) * self.k, (y + 6) * self.k)

    def poly(self, pts, cut=False):
        self.d.polygon([self.p(*q) for q in pts], fill=0 if cut else 255)

    def circ(self, x, y, r, cut=False):
        a, b = self.p(x - r, y - r), self.p(x + r, y + r)
        self.d.ellipse([*a, *b], fill=0 if cut else 255)

    def ell(self, x, y, rx, ry, cut=False):
        self.d.ellipse([*self.p(x - rx, y - ry), *self.p(x + rx, y + ry)], fill=0 if cut else 255)

    def rect(self, x0, y0, x1, y1, r=0.0, cut=False):
        self.d.rounded_rectangle([*self.p(x0, y0), *self.p(x1, y1)], radius=r * self.k, fill=0 if cut else 255)

    def line(self, pts, w, cut=False):
        f = 0 if cut else 255
        q = [self.p(*a) for a in pts]
        self.d.line(q, fill=f, width=int(w * self.k), joint="curve")
        for a in pts:
            self.circ(a[0], a[1], w / 2, cut)

    def ring(self, x, y, r, w):
        self.circ(x, y, r)
        self.circ(x, y, r - w, cut=True)

    def arc(self, x, y, r, w, a0, a1, cut=False):
        n = 40
        self.line([(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], w, cut)


def icon(name):
    def deco(fn):
        ICONS.append((name, fn))
        return fn
    return deco


def star_pts(cx, cy, r, ratio=0.5, turn=0.0):
    out = []
    for i in range(10):
        a = math.radians(-90 + turn + i * 36)
        q = r if i % 2 == 0 else r * ratio
        out.append((cx + q * math.cos(a), cy + q * math.sin(a)))
    return out


# --- Fahndung: kräftiger Stern mit leichter Neigung und einer Kerbe wie ein geprägtes Abzeichen ---
@icon("star")
def _(p):
    p.poly(star_pts(50, 54, 52, 0.52, 6))


@icon("star_ring")
def _(p):
    p.poly(star_pts(50, 54, 52, 0.52, 6))
    p.poly(star_pts(50, 54, 40, 0.52, 6), cut=True)


@icon("eye")
def _(p):
    p.poly([(2, 50), (22, 28), (50, 18), (78, 28), (98, 50), (78, 72), (50, 82), (22, 72)])
    p.circ(50, 50, 21, cut=True)
    p.circ(50, 50, 13)


# --- Werte ---
@icon("health")
def _(p):
    p.rect(36, 6, 64, 94, 4)
    p.rect(6, 36, 94, 64, 4)


@icon("armor")
def _(p):
    p.poly([(50, 4), (88, 16), (88, 50), (76, 76), (50, 96), (24, 76), (12, 50), (12, 16)])
    p.poly([(50, 18), (50, 80), (34, 67), (26, 48), (26, 26)], cut=True)


@icon("stamina")
def _(p):
    p.poly([(60, 2), (18, 56), (46, 56), (38, 98), (84, 40), (54, 40)])


@icon("cash")
def _(p):
    p.rect(2, 22, 98, 78, 6)
    p.circ(50, 50, 18, cut=True)
    p.arc(52, 50, 9, 4.5, 60, 300)
    p.line([(39, 47), (52, 47)], 3.5)
    p.line([(39, 53), (52, 53)], 3.5)
    p.circ(14, 50, 4, cut=True)
    p.circ(86, 50, 4, cut=True)


@icon("cash_dirty")
def _(p):
    p.rect(14, 12, 98, 56, 5)
    p.circ(56, 34, 12, cut=True)
    p.rect(6, 22, 90, 72, 5, cut=True)
    p.rect(2, 30, 86, 86, 5)
    p.circ(44, 58, 16, cut=True)
    p.arc(46, 58, 8, 4, 60, 300)
    p.line([(34, 55.5), (46, 55.5)], 3)
    p.line([(34, 61), (46, 61)], 3)


@icon("leaf")
def _(p):
    for ang, ln in ((0, 56), (38, 50), (-38, 50), (76, 38), (-76, 38), (112, 24), (-112, 24)):
        a = math.radians(-90 + ang)
        ux, uy = math.cos(a), math.sin(a)
        nx, ny = -uy, ux
        w = ln * 0.16
        pts = [(0, 0), (0.3, 0.8), (0.55, 1.0), (0.8, 0.55), (1, 0), (0.8, -0.55), (0.55, -1.0), (0.3, -0.8)]
        p.poly([(50 + ux * ln * t + nx * w * s, 62 + uy * ln * t + ny * w * s) for t, s in pts])
    p.line([(50, 62), (50, 96)], 4.5)


@icon("joint")
def _(p):
    p.poly([(4, 84), (12, 94), (70, 56), (60, 42)])
    p.poly([(66, 40), (74, 53), (84, 46), (77, 33)])
    p.line([(84, 26), (90, 18), (82, 10), (90, 2)], 5)


@icon("ammo")
def _(p):
    for x in (8, 38, 68):
        p.poly([(x, 38), (x + 4, 18), (x + 12, 6), (x + 20, 18), (x + 24, 38)])
        p.rect(x, 43, x + 24, 86, 1)
        p.rect(x - 2, 89, x + 26, 97, 2)


@icon("bandage")
def _(p):
    p.poly([(8, 66), (66, 8), (92, 34), (34, 92)])
    for x, y in ((50, 42), (58, 50), (42, 50), (50, 58)):
        p.circ(x, y, 3.6, cut=True)
    p.line([(30, 44), (56, 70)], 3, cut=True)
    p.line([(44, 30), (70, 56)], 3, cut=True)


@icon("fist")
def _(p):
    for i, x in enumerate((12, 31, 50, 69)):
        p.rect(x, 18 + (3 if i in (0, 3) else 0), x + 17, 58, 7)
    p.rect(12, 44, 86, 84, 10)
    p.line([(16, 60), (56, 60)], 4, cut=True)
    p.rect(8, 60, 54, 78, 9, cut=True)
    p.rect(6, 63, 51, 77, 7)
    p.rect(26, 86, 78, 98, 2)


@icon("hand")
def _(p):
    for x, y in ((22, 22), (38, 8), (54, 10), (70, 22)):
        p.rect(x, y, x + 13, 66, 6.5)
    p.rect(22, 48, 83, 94, 16)
    p.line([(28, 76), (8, 52)], 13)


@icon("bottle")
def _(p):
    p.rect(41, 2, 59, 12, 2)
    p.poly([(43, 15), (57, 15), (57, 34), (70, 48), (70, 94), (66, 98), (34, 98), (30, 94), (30, 48), (43, 34)])
    p.rect(30, 58, 70, 80, 0, cut=True)
    p.rect(34, 62, 66, 76, 0)


@icon("brick")
def _(p):
    p.poly([(4, 44), (62, 22), (96, 36), (96, 62), (40, 86), (4, 70)])
    p.line([(4, 44), (40, 58), (96, 36)], 3.4, cut=True)
    p.line([(40, 58), (40, 86)], 3.4, cut=True)


@icon("stone")
def _(p):
    p.poly([(10, 66), (18, 36), (44, 18), (74, 24), (94, 52), (86, 78), (52, 88), (22, 84)])
    p.line([(44, 18), (52, 46), (86, 52)], 3.4, cut=True)
    p.line([(52, 46), (30, 62)], 3.4, cut=True)


@icon("can")
def _(p):
    p.poly([(28, 10), (72, 10), (78, 20), (78, 82), (72, 94), (28, 94), (22, 82), (22, 20)])
    p.rect(22, 22, 78, 26, 0, cut=True)
    p.rect(22, 78, 78, 82, 0, cut=True)
    p.poly([(60, 34), (38, 58), (50, 58), (42, 72), (64, 50), (52, 50)], cut=True)


@icon("box")
def _(p):
    p.poly([(50, 4), (94, 24), (94, 74), (50, 96), (6, 74), (6, 24)])
    p.line([(6, 24), (50, 45), (94, 24)], 4, cut=True)
    p.line([(50, 45), (50, 96)], 4, cut=True)


@icon("throw")
def _(p):
    p.circ(72, 30, 18)
    p.arc(70, 92, 60, 7, 200, 252)
    p.line([(12, 30), (34, 30)], 6)
    p.line([(20, 16), (42, 18)], 6)


# --- Zustände und Meldungen ---
@icon("phone")
def _(p):
    p.rect(24, 2, 76, 98, 10)
    p.rect(30, 13, 70, 82, 2, cut=True)
    p.rect(42, 88, 58, 92, 2, cut=True)
    p.rect(35, 24, 58, 38, 4)
    p.rect(42, 46, 65, 60, 4)


@icon("info")
def _(p):
    p.poly([(50, 0), (100, 50), (50, 100), (0, 50)])
    p.circ(50, 29, 6.5, cut=True)
    p.rect(44, 41, 56, 75, 2, cut=True)


@icon("warn")
def _(p):
    p.poly([(50, 4), (98, 92), (2, 92)])
    p.poly([(43, 34), (57, 34), (54, 64), (46, 64)], cut=True)
    p.circ(50, 77, 6.5, cut=True)


@icon("check")
def _(p):
    p.line([(10, 54), (38, 82), (90, 20)], 15)


@icon("cross")
def _(p):
    p.line([(16, 16), (84, 84)], 15)
    p.line([(84, 16), (16, 84)], 15)


@icon("fire")
def _(p):
    p.poly([(52, 0), (60, 22), (80, 42), (88, 64), (80, 86), (62, 98), (38, 98), (20, 86), (12, 64), (22, 42), (34, 50), (36, 28)])
    p.poly([(52, 52), (64, 70), (62, 86), (50, 94), (38, 86), (36, 72), (46, 70)], cut=True)


@icon("engine")
def _(p):
    p.poly([(18, 34), (34, 34), (34, 26), (28, 26), (28, 18), (62, 18), (62, 26), (54, 26), (54, 34), (70, 34), (78, 46), (86, 46), (86, 38), (96, 38), (96, 76), (86, 76), (86, 68), (78, 68), (70, 82), (34, 82), (24, 70), (18, 70)])
    p.rect(4, 38, 12, 68, 1)
    p.rect(10, 50, 20, 56)


@icon("car")
def _(p):
    p.poly([(8, 46), (22, 20), (30, 14), (70, 14), (78, 20), (92, 46), (96, 54), (96, 80), (4, 80), (4, 54)])
    p.rect(10, 76, 26, 92, 3)
    p.rect(74, 76, 90, 92, 3)
    p.poly([(22, 44), (32, 24), (68, 24), (78, 44)], cut=True)
    p.circ(20, 62, 6, cut=True)
    p.circ(80, 62, 6, cut=True)


@icon("skull")
def _(p):
    p.ell(50, 40, 40, 37)
    p.rect(28, 58, 72, 92, 6)
    p.circ(34, 44, 11, cut=True)
    p.circ(66, 44, 11, cut=True)
    p.poly([(50, 54), (56, 66), (44, 66)], cut=True)
    for x in (39, 50, 61):
        p.line([(x, 78), (x, 92)], 3, cut=True)


@icon("cuffs")
def _(p):
    p.ring(26, 62, 24, 9)
    p.ring(76, 44, 24, 9)
    p.line([(46, 56), (56, 50)], 8)


@icon("talk")
def _(p):
    p.poly([(4, 12), (96, 12), (96, 68), (48, 68), (24, 92), (26, 68), (4, 68)])
    for x in (30, 50, 70):
        p.circ(x, 40, 6, cut=True)


@icon("lock")
def _(p):
    p.arc(50, 38, 22, 10, 180, 360)
    p.line([(28, 38), (28, 52)], 10)
    p.line([(72, 38), (72, 52)], 10)
    p.rect(14, 48, 86, 96, 6)
    p.circ(50, 68, 8, cut=True)
    p.rect(46, 70, 54, 84, 0, cut=True)


@icon("clock")
def _(p):
    p.circ(50, 50, 48)
    p.line([(50, 22), (50, 52), (68, 64)], 8, cut=True)


# --- Karte ---
@icon("player")
def _(p):
    p.poly([(50, 2), (90, 94), (50, 74), (10, 94)])


@icon("mission")
def _(p):
    p.poly([(50, 0), (100, 50), (50, 100), (0, 50)])
    p.poly([(43, 22), (57, 22), (54, 58), (46, 58)], cut=True)
    p.circ(50, 71, 6.5, cut=True)


@icon("waypoint")
def _(p):
    p.poly([(50, 100), (16, 48), (14, 32), (24, 12), (50, 2), (76, 12), (86, 32), (84, 48)])
    p.circ(50, 36, 15, cut=True)


@icon("person")
def _(p):
    p.circ(50, 24, 20)
    p.poly([(12, 96), (14, 68), (26, 52), (74, 52), (86, 68), (88, 96)])


@icon("cop")
def _(p):
    p.poly([(50, 2), (62, 14), (86, 12), (90, 46), (76, 78), (50, 98), (24, 78), (10, 46), (14, 12), (38, 14)])
    p.poly(star_pts(50, 47, 24, 0.5), cut=True)


@icon("home")
def _(p):
    p.poly([(50, 6), (98, 50), (84, 50), (84, 94), (16, 94), (16, 50), (2, 50)])
    p.rect(40, 60, 60, 94, 0, cut=True)


@icon("gun_shop")
def _(p):
    p.poly([(4, 24), (92, 24), (96, 30), (96, 46), (60, 46), (54, 60), (36, 60), (28, 92), (4, 92), (14, 48), (4, 44)])
    p.arc(47, 50, 9, 4, -20, 160, cut=True)


@icon("shop")
def _(p):
    p.poly([(14, 34), (86, 34), (94, 96), (6, 96)])
    p.arc(50, 34, 19, 8, 180, 360)
    p.line([(31, 34), (31, 48)], 5, cut=True)
    p.line([(69, 34), (69, 48)], 5, cut=True)


@icon("food")
def _(p):
    for x in (16, 28, 40):
        p.line([(x, 6), (x, 34)], 6)
    p.rect(13, 32, 43, 42, 4)
    p.line([(28, 40), (28, 94)], 9)
    p.poly([(66, 4), (82, 14), (86, 40), (80, 56), (66, 56)])
    p.line([(71, 54), (71, 94)], 9)


@icon("coffee")
def _(p):
    p.poly([(10, 38), (74, 38), (70, 84), (62, 94), (22, 94), (14, 84)])
    p.arc(76, 58, 13, 7, -90, 90)
    p.line([(28, 28), (34, 18), (28, 6)], 6)
    p.line([(50, 28), (56, 18), (50, 6)], 6)


@icon("beer")
def _(p):
    p.poly([(26, 24), (74, 24), (68, 96), (32, 96)])
    p.ell(50, 16, 28, 13)
    p.line([(40, 40), (42, 82)], 5, cut=True)
    p.line([(60, 40), (58, 82)], 5, cut=True)


@icon("drink")
def _(p):
    p.poly([(6, 10), (94, 10), (54, 56), (54, 86), (74, 96), (26, 96), (46, 86), (46, 56)])
    p.poly([(26, 20), (74, 20), (66, 30), (34, 30)], cut=True)


@icon("pharmacy")
def _(p):
    p.rect(4, 4, 96, 96, 12)
    p.rect(41, 20, 59, 80, 1, cut=True)
    p.rect(20, 41, 80, 59, 1, cut=True)


@icon("scissors")
def _(p):
    p.ring(24, 78, 18, 8)
    p.ring(76, 78, 18, 8)
    p.line([(34, 62), (72, 6)], 8)
    p.line([(66, 62), (28, 6)], 8)


@icon("bank")
def _(p):
    p.poly([(50, 2), (98, 28), (98, 36), (2, 36), (2, 28)])
    for x in (12, 32, 56, 76):
        p.rect(x, 42, x + 12, 78)
    p.rect(2, 84, 98, 97)


@icon("shirt")
def _(p):
    p.poly([(32, 8), (42, 16), (58, 16), (68, 8), (98, 28), (86, 50), (76, 44), (76, 94), (24, 94), (24, 44), (14, 50), (2, 28)])


@icon("flower")
def _(p):
    for i in range(6):
        a = math.radians(i * 60)
        p.circ(50 + 22 * math.cos(a), 34 + 22 * math.sin(a), 13)
    p.circ(50, 34, 9, cut=True)
    p.line([(50, 58), (50, 98)], 6)
    p.poly([(50, 90), (76, 66), (80, 82)])


@icon("cart")
def _(p):
    p.line([(2, 12), (18, 12), (32, 66), (84, 66)], 7)
    p.poly([(22, 22), (96, 22), (86, 58), (32, 58)])
    p.circ(38, 86, 9)
    p.circ(78, 86, 9)


@icon("bread")
def _(p):
    p.poly([(2, 60), (14, 34), (44, 20), (78, 22), (98, 42), (92, 64), (60, 78), (20, 80)])
    for x in (28, 48, 68):
        p.line([(x, 34), (x - 9, 60)], 5, cut=True)


@icon("book")
def _(p):
    p.poly([(4, 16), (28, 10), (48, 20), (48, 92), (28, 82), (4, 88)])
    p.poly([(96, 16), (72, 10), (52, 20), (52, 92), (72, 82), (96, 88)])


@icon("ice")
def _(p):
    p.circ(50, 30, 27)
    p.poly([(24, 46), (76, 46), (50, 98)])
    p.line([(20, 48), (80, 48)], 4, cut=True)


@icon("tram")
def _(p):
    p.rect(16, 16, 84, 84, 10)
    p.rect(26, 28, 74, 52, 3, cut=True)
    p.circ(33, 68, 6, cut=True)
    p.circ(67, 68, 6, cut=True)
    p.line([(36, 4), (64, 4)], 6)
    p.line([(50, 4), (50, 16)], 5)
    p.line([(28, 86), (18, 98)], 6)
    p.line([(72, 86), (82, 98)], 6)


def main() -> None:
    rows = math.ceil(len(ICONS) / COLS)
    sheet = Image.new("L", (COLS * CELL, rows * CELL), 0)
    index = {}
    for i, (name, fn) in enumerate(ICONS):
        pen = Pen()
        fn(pen)
        small = pen.img.resize((CELL, CELL), Image.LANCZOS)
        x, y = (i % COLS) * CELL, (i // COLS) * CELL
        sheet.paste(small, (x, y))
        index[name] = i
    white = Image.new("L", sheet.size, 255)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.merge("LA", (white, sheet)).save(OUT, optimize=True)
    INDEX.write_text(json.dumps({"hinweis": "Von tools/build_hud_icons.py erzeugt.", "cell": CELL, "cols": COLS, "icons": index}, ensure_ascii=False) + "\n", encoding="utf-8")
    print("Symbole:", len(ICONS), OUT, sheet.size)


if __name__ == "__main__":
    main()
