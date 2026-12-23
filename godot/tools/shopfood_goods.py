"""Waren für alle Läden (Auftrag 64): Flaschen, Dosen, Tüten, Packungen, Obst, Kästen, Zeitungen und Regal-Bündel `reihe_…`.

Alle Namen auf den Etiketten sind erfunden. Jede Ware gibt es in drei Stufen: 2 = einzeln in der Hand oder auf der Theke, 1 = vorn im Regal,
0 = zweite Reihe. `item(name, stufe)` gibt sie fertig gebaut zurück (für `p.include`), so füllen sich auch Kühlschrank und Kästen damit.
"""
import functools
import math

import numpy as np
from PIL import Image, ImageDraw

import shopkit
from shopkit import Shop, fit_text, mix, rot, rrect, seed, srgb

SS = 3                          # so viel feiner wird gemalt und dann verkleinert


class Pen:
    """Malt ein Etikett dreifach so groß und legt es verkleinert ins Sammelbild (glatte Kanten). Maße in Bildpunkten des Etiketts."""

    def __init__(self, sheet, name, w, h, bg="#ffffff"):
        self.sheet, self.name, self.w, self.h = sheet, name, w, h
        self.im = Image.new("RGB", (w * SS, h * SS), bg)
        self.d = ImageDraw.Draw(self.im)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.sheet.put(self.name, self.im.resize((self.w, self.h), Image.LANCZOS))

    def _c(self, pts):
        return [v * SS for v in pts]

    def rect(self, x0, y0, x1, y1, c, r=0, line=None, lw=1):
        if x1 <= x0 or y1 <= y0:
            return
        self.d.rounded_rectangle(self._c((x0, y0, x1, y1)), r * SS, fill=c, outline=line, width=int(lw * SS))

    def ell(self, x, y, rx, ry, c, line=None, lw=1):
        self.d.ellipse(self._c((x - rx, y - ry, x + rx, y + ry)), fill=c, outline=line, width=int(lw * SS))

    def poly(self, pts, c):
        self.d.polygon([(x * SS, y * SS) for x, y in pts], fill=c)

    def line(self, pts, c, w=1.0):
        self.d.line([(x * SS, y * SS) for x, y in pts], fill=c, width=max(1, int(w * SS)), joint="curve")

    def arc(self, x, y, r, a0, a1, c, w=1.0, ry=None):
        ry = ry or r
        self.d.arc(self._c((x - r, y - ry, x + r, y + ry)), a0, a1, fill=c, width=max(1, int(w * SS)))

    def text(self, x0, y0, x1, y1, t, font="sans", c="#222222", stroke=0, sc=None):
        fit_text(self.d, tuple(self._c((x0, y0, x1, y1))), t, font, c, stroke=int(stroke * SS), stroke_fill=sc)

    def grad(self, a, b, y0=0, y1=None):
        y1 = self.h if y1 is None else y1
        n = int((y1 - y0) * SS)
        for k in range(n):
            c = tuple(int(v * 255) for v in mix(a, b, k / max(n - 1, 1)))
            self.d.line((0, y0 * SS + k, self.w * SS, y0 * SS + k), fill=c)

    def burst(self, x, y, r, n, c, r0=0.0, turn=0.0):
        for k in range(n):
            a, b = turn + 2 * math.pi * k / n, turn + 2 * math.pi * (k + 0.5) / n
            self.poly([(x + r0 * math.cos(a), y + r0 * math.sin(a)), (x + r * math.cos(a), y + r * math.sin(a)),
                       (x + r * math.cos(b), y + r * math.sin(b)), (x + r0 * math.cos(b), y + r0 * math.sin(b))], c)

    def star(self, x, y, r, c, n=5, inner=0.45, turn=-math.pi / 2):
        self.poly([(x + (r if k % 2 == 0 else r * inner) * math.cos(turn + math.pi * k / n), y + (r if k % 2 == 0 else r * inner) * math.sin(turn + math.pi * k / n)) for k in range(2 * n)], c)

    def code(self, x, y, w, h):
        """Strichcode auf weißem Feld."""
        self.rect(x, y, x + w, y + h, "#ffffff")
        rng, q = seed(self.name + "code"), x + 2.0
        while q < x + w - 3:
            b = float(rng.choice([0.5, 0.8, 1.3]))
            self.rect(q, y + 2, q + b, y + h - 4, "#111111")
            q += b + float(rng.choice([0.6, 0.9, 1.4]))

    def fine(self, x, y, w, n, c, step=3.4):
        """Kleingedrucktes."""
        rng = seed(self.name + "fein" + str(x))
        for k in range(n):
            self.rect(x, y + k * step, x + w * float(rng.uniform(0.7, 1.0)), y + k * step + step * 0.42, c)

    def leafy(self, x, y, r, a, c):
        """Ein Blatt mit Rippe, Mitte (x, y), Richtung a."""
        u, v = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        self.poly([(x + u[0] * r * t + v[0] * w * r, y + u[1] * r * t + v[1] * w * r) for t, w in ((-1, 0), (-0.4, 0.38), (0.3, 0.34), (1, 0), (0.3, -0.34), (-0.4, -0.38))], c)
        self.line([(x - u[0] * r, y - u[1] * r), (x + u[0] * r, y + u[1] * r)], "#dfeee0", 0.6)

    def fruit(self, kind, x, y, r):
        if kind == "orange":
            self.ell(x, y, r, r, "#f08a1c")
            self.ell(x, y, r * 0.86, r * 0.86, "#fbe3b0")
            for k in range(8):
                a, b = math.pi * 2 * k / 8 + 0.08, math.pi * 2 * (k + 1) / 8 - 0.08
                m = (a + b) / 2
                self.poly([(x + r * 0.1 * math.cos(m), y + r * 0.1 * math.sin(m)), (x + r * 0.78 * math.cos(a), y + r * 0.78 * math.sin(a)),
                           (x + r * 0.8 * math.cos(m), y + r * 0.8 * math.sin(m)), (x + r * 0.78 * math.cos(b), y + r * 0.78 * math.sin(b))], "#f7a02e")
        elif kind == "zitrone":
            self.ell(x, y, r * 1.15, r * 0.85, "#f2cf1d")
            self.ell(x + r * 1.1, y, r * 0.2, r * 0.18, "#f2cf1d")
            self.ell(x - r * 0.3, y - r * 0.35, r * 0.4, r * 0.18, "#fbe878")
            self.poly([(x - r * 0.9, y - r * 0.5), (x - r * 0.2, y - r * 1.25), (x + r * 0.25, y - r * 0.8)], "#3f8a3a")
        elif kind == "kirsche":
            self.line([(x - r * 0.6, y + r * 0.3), (x + r * 0.1, y - r * 1.2), (x + r * 0.6, y + r * 0.1)], "#4a6b2a", r * 0.13)
            for dx, dy in ((-0.6, 0.45), (0.6, 0.25)):
                self.ell(x + dx * r, y + dy * r, r * 0.55, r * 0.55, "#b5122a")
                self.ell(x + dx * r - r * 0.18, y + dy * r - r * 0.2, r * 0.14, r * 0.12, "#f3a0ab")
        elif kind == "apfel":
            for s in (-1, 1):
                self.ell(x + s * r * 0.32, y, r * 0.68, r * 0.88, "#c8322a")
            self.ell(x - r * 0.45, y - r * 0.3, r * 0.2, r * 0.3, "#eb8d6c")
            self.line([(x, y - r * 0.7), (x + r * 0.1, y - r * 1.25)], "#4a331f", r * 0.12)
            self.poly([(x + r * 0.1, y - r * 0.95), (x + r * 0.75, y - r * 1.4), (x + r * 0.65, y - r * 0.85)], "#4c9a3f")
        elif kind == "beere":
            self.poly([(x - r * 0.85, y - r * 0.4), (x, y + r), (x + r * 0.85, y - r * 0.4), (x, y - r * 0.65)], "#d3203c")
            self.ell(x, y - r * 0.25, r * 0.82, r * 0.5, "#d3203c")
            for k in range(9):
                self.ell(x + r * 0.5 * math.sin(k * 2.4), y - r * 0.1 + r * 0.45 * math.cos(k * 1.7), r * 0.06, r * 0.09, "#ffd98a")
            self.star(x, y - r * 0.6, r * 0.55, "#3f8f3c", 6)
        elif kind == "tomate":
            self.ell(x, y, r, r * 0.88, "#d2321f")
            self.ell(x - r * 0.35, y - r * 0.3, r * 0.25, r * 0.16, "#f0937c")
            self.star(x, y - r * 0.6, r * 0.55, "#3b7d33", 5, 0.3)
        elif kind == "mais":
            self.ell(x, y, r * 0.55, r * 1.1, "#f3c02c")
            for i in range(-1, 2):
                for k in range(-4, 5):
                    self.ell(x + i * r * 0.3, y + k * r * 0.21, r * 0.11, r * 0.08, "#fbdc6e")
            for s, c in ((-1, "#5a9a3d"), (1, "#4c8a34")):
                self.poly([(x + s * r * 0.95, y - r * 0.1), (x + s * r * 0.1, y + r * 1.2), (x + s * r * 0.45, y + r * 0.1)], c)
        elif kind == "gurke":
            for k, (dx, a) in enumerate(((-0.55, 0.35), (0.0, -0.1), (0.55, 0.2))):
                self.line([(x + dx * r - a * r, y - r * 0.8), (x + dx * r + a * r, y + r * 0.8)], ["#5f8f35", "#4b7a2b", "#6b9c3d"][k], r * 0.42)


def mix255(a, b, t):
    return tuple(int(v * 255) for v in mix(a, b, t))


def _bier_a(p):
    p.grad("#f4ecd6", "#ead9ae")
    for y in (0, p.h - 7):
        p.rect(0, y, p.w, y + 7, "#8e1b1f")
    p.rect(0, 7, p.w, 9, "#c69a3a")
    p.rect(0, p.h - 9, p.w, p.h - 7, "#c69a3a")
    cx = p.w / 2
    p.ell(cx, 46, 40, 36, "#8e1b1f", "#c69a3a", 2)
    p.burst(cx, 40, 28, 14, "#a92a2c")
    p.poly([(cx - 26, 54), (cx - 10, 30), (cx + 2, 44), (cx + 12, 24), (cx + 28, 54)], "#c69a3a")
    p.rect(cx - 64, 50, cx + 64, 76, "#1f3a2c", 3, "#c69a3a", 1.5)
    p.text(cx - 58, 52, cx + 58, 74, "Rheinkiesel", "jugend", "#f7e8bd")
    p.text(cx - 40, 77, cx + 40, 86, "HELL · OBERGÄRIG", "condensed", "#5a1416")
    p.fine(10, 16, 44, 9, "#7a6a48")
    p.text(10, 54, 50, 78, "0,5 l", "serif", "#5a1416")
    p.code(p.w - 54, 44, 40, 30)


def _bier_b(p):
    p.grad("#10263f", "#1f4a6d")
    cx = p.w / 2
    p.ell(cx + 40, 24, 13, 13, "#f1e3b2")
    p.ell(cx + 35, 21, 11, 11, "#16324f")
    for k in range(4):
        for x in range(-10, p.w, 20):
            p.arc(x + 5 * (k % 2) + 5, 62 + k * 5, 10, 200, 340, "#6fa7c4", 1.2, 5)
    p.poly([(cx - 40, 48), (cx + 24, 48), (cx + 16, 60), (cx - 32, 60)], "#e6d9b4")
    p.rect(cx - 22, 39, cx + 8, 48, "#c8503a")
    p.rect(cx - 14, 30, cx - 7, 39, "#e6d9b4")
    p.text(cx - 64, 2, cx + 26, 28, "Nachtfähre", "brush", "#ffffff")
    p.rect(cx - 54, 78, cx + 54, 93, "#d8b04a", 2)
    p.text(cx - 50, 79, cx + 50, 92, "PILS · HERB · 0,5 l", "condensed", "#10263f")
    p.fine(10, 16, 44, 9, "#86a8bf")
    p.code(p.w - 54, 20, 40, 26)


def _mate(p):
    p.grad("#f3c43a", "#ec9f27")
    cx = p.w / 2
    p.burst(cx, 48, 130, 24, "#f7d463")
    p.ell(cx, 46, 27, 32, "#2a4a3a")                               # Eule
    for s in (-1, 1):
        p.poly([(cx + s * 24, 26), (cx + s * 21, 6), (cx + s * 6, 18)], "#2a4a3a")
        p.ell(cx + s * 11, 34, 11, 11, "#f7f0d8")
        p.ell(cx + s * 10, 35, 5.5, 5.5, "#151515")
        p.ell(cx + s * 8, 33, 1.8, 1.8, "#ffffff")
    p.poly([(cx - 4, 42), (cx + 4, 42), (cx, 50)], "#e8742a")
    for r in range(3):
        for k in range(4 - r):
            p.arc(cx - 12 + r * 4 + k * 8, 54 + r * 6, 4.5, 0, 180, "#8fc08a", 1.4)
    p.rect(cx - 68, 69, cx + 68, 94, "#c2352b", 4)
    p.text(cx - 64, 70, cx + 64, 93, "EULENMATE", "round", "#fff4d0")
    p.text(8, 14, 58, 46, "macht\nwach", "brush", "#2a4a3a")
    p.fine(8, 54, 46, 8, "#7a4b12")
    p.code(p.w - 54, 22, 42, 28)
    p.fine(p.w - 54, 56, 42, 8, "#7a4b12")


def _wasser(p):
    p.grad("#e8f6fb", "#9fd3ea")
    cx = p.w / 2
    for a, c in ((0, "#4f9cc4"), (14, "#2f7aa8"), (28, "#1f5d8a")):
        p.poly([(cx - 90 + a, 62), (cx - 48 + a, 22 + a * 0.7), (cx - 26 + a, 42), (cx + 6 + a, 12 + a * 0.8), (cx + 34 + a, 44), (cx + 50 + a, 32), (cx + 86, 62)], c)
    p.rect(0, 58, p.w, 84, "#ffffff")
    p.text(cx - 74, 59, cx + 74, 83, "Siebenquell", "serif", "#17507a")
    p.text(cx - 50, 85, cx + 50, 95, "STILLES MINERALWASSER", "condensed", "#17507a")
    p.fine(8, 18, 40, 9, "#4b7f9c")
    p.code(p.w - 50, 18, 40, 26)


def _limo_a(p):
    p.grad("#fff6bd", "#f6d93b")
    cx = p.w / 2
    for x, y, r in ((cx - 60, 24, 15), (cx + 62, 66, 16), (cx + 46, 18, 9)):
        p.fruit("zitrone", x, y, r)
    p.text(cx - 62, 30, cx + 62, 68, "Zitropia", "brush", "#2d7a3a", 1.6, "#ffffff")
    p.text(cx - 44, 72, cx + 40, 88, "Zitronenlimonade", "round", "#8a5b0c")
    p.fine(6, 56, 34, 9, "#9a8420")
    p.code(p.w - 44, 12, 36, 24)


def _limo_b(p):
    p.grad("#fbd8dd", "#e8506a")
    cx = p.w / 2
    for k in range(12):
        p.ell((k * 53) % p.w, (k * 31) % 90, 3 + k % 4, 3 + k % 4, "#fbeaec")
    p.fruit("kirsche", cx - 62, 40, 20)
    p.fruit("kirsche", cx + 66, 52, 16)
    p.text(cx - 40, 10, cx + 48, 40, "Kirsch-", "brush", "#8d0f2a", 1.6, "#ffffff")
    p.text(cx - 40, 38, cx + 48, 72, "kind", "brush", "#8d0f2a", 1.6, "#ffffff")
    p.text(cx - 40, 76, cx + 44, 90, "Fassbrause Kirsche", "round", "#ffffff")
    p.fine(6, 62, 32, 8, "#8d0f2a")
    p.code(p.w - 42, 10, 36, 22)


def _wein(p, bg, ink, title, sub, year):
    p.rect(0, 0, p.w, p.h, bg)
    cx = p.w / 2
    p.rect(cx - 68, 5, cx + 68, p.h - 5, None, 0, ink, 0.8)
    p.rect(cx - 65, 8, cx + 65, p.h - 8, None, 0, ink, 0.4)
    p.d.chord([v * SS for v in (cx - 62, 24, cx + 40, 88)], 180, 360, fill=mix255(bg, ink, 0.25))      # Hügel mit Rebzeilen
    p.d.chord([v * SS for v in (cx - 24, 30, cx + 62, 82)], 180, 360, fill=mix255(bg, ink, 0.4))
    for k in range(9):
        p.line([(cx - 44 + k * 7, 57), (cx - 28 + k * 3.5, 32)], bg, 0.8)
    p.rect(cx + 30, 24, cx + 36, 38, ink)
    p.poly([(cx + 28, 24), (cx + 33, 14), (cx + 38, 24)], ink)
    p.text(cx - 58, 11, cx - 20, 23, year, "serif", ink)
    p.text(cx - 60, 57, cx + 60, 82, title, "script", ink)
    p.text(cx - 52, 84, cx + 52, 94, sub, "serif", ink)
    p.fine(8, 22, 40, 12, mix255(bg, ink, 0.6))
    p.code(p.w - 50, 60, 38, 24)
    p.fine(p.w - 50, 18, 38, 10, mix255(bg, ink, 0.6))


def _schnaps_a(p):
    p.rect(0, 0, p.w, p.h, "#1d3322")
    cx = p.w / 2
    p.rect(cx - 60, 4, cx + 60, p.h - 4, "#e7dcb2", 6)
    for s in (-1, 1):
        for k in range(4):
            p.leafy(cx + s * (12 + k), 34 - k * 7, 9, -math.pi / 2 + s * 0.9, "#3c6b38")
    p.line([(cx, 46), (cx, 10)], "#6b4a26", 2)
    for a in (-14, -6, 5, 13):
        p.line([(cx, 40), (cx + a * 0.6, 46), (cx + a, 54)], "#6b4a26", 1.6)
    p.text(cx - 54, 54, cx + 54, 80, "Wurzelpitter", "jugend", "#7a1d14")
    p.text(cx - 40, 82, cx + 40, 93, "KRÄUTERLIKÖR", "condensed", "#1d3322")
    p.fine(8, 20, 40, 14, "#8aa088")
    p.code(p.w - 50, 30, 38, 26)


def _schnaps_b(p):
    p.rect(0, 0, p.w, p.h, "#f7f9fb")
    cx = p.w / 2
    p.rect(0, 0, p.w, 8, "#2b4fa3")
    p.rect(0, p.h - 8, p.w, p.h, "#2b4fa3")
    for k in range(10):
        a = math.pi * 2 * k / 10
        p.ell(cx + 13 * math.cos(a), 30 + 13 * math.sin(a), 7, 7, "#3f6fd0" if k % 2 else "#5a86dd")
    p.ell(cx, 30, 6, 6, "#1b2f6b")
    p.text(cx - 58, 48, cx + 58, 76, "Kornblume", "serif", "#1b2f6b")
    p.text(cx - 36, 78, cx + 36, 90, "KLARER · MILD", "condensed", "#2b4fa3")
    p.fine(8, 20, 40, 14, "#8b97ad")
    p.code(p.w - 50, 30, 38, 26)


def _schnaps_c(p):
    p.grad("#3a1d0c", "#7a3e16")
    cx = p.w / 2
    p.ell(cx, 36, 32, 32, "#e2a33a")
    p.poly([(cx - 22, 44), (cx + 24, 44), (cx + 16, 56), (cx - 15, 56)], "#3a1d0c")
    p.line([(cx, 44), (cx, 10)], "#3a1d0c", 2)
    p.poly([(cx + 2, 11), (cx + 22, 38), (cx + 2, 40)], "#fbeccb")
    p.poly([(cx - 2, 14), (cx - 20, 38), (cx - 2, 40)], "#f3d79c")
    p.rect(cx - 62, 60, cx + 62, 85, "#fbeccb", 2)
    p.text(cx - 58, 60, cx + 58, 85, "Goldene Bö", "brush", "#7a2a10")
    p.text(cx - 48, 87, cx + 48, 98, "BRAUNER RUM-VERSCHNITT", "condensed", "#e2a33a")
    p.fine(8, 20, 38, 14, "#c08a4a")
    p.code(p.w - 50, 30, 38, 26)


def _dose_a(p):
    p.grad("#12907f", "#0a4a52")
    for k in range(-2, 9):
        p.poly([(k * 34, 0), (k * 34 + 12, 0), (k * 34 + 52, p.h), (k * 34 + 40, p.h)], "#1ba38d")
    for x in (p.w * 0.25, p.w * 0.75):
        p.ell(x, 60, 48, 34, "#fdf4e3")
        p.text(x - 42, 36, x + 42, 72, "Klüngel", "round", "#083338")
        p.text(x - 28, 74, x + 28, 86, "BRAUSE", "round", "#c0561a")
        p.text(x - 20, 108, x + 20, 120, "0,33 l", "sans", "#fdf4e3")


def _dose_b(p):
    p.grad("#0d1118", "#1c2a3f")
    for x in (p.w * 0.25, p.w * 0.75):
        p.burst(x, 50, 58, 18, "#16324a", 20)
        p.poly([(x + 10, 6), (x - 24, 56), (x - 2, 56), (x - 14, 96), (x + 26, 42), (x + 4, 42), (x + 18, 6)], "#a6f02c")
        p.text(x - 46, 82, x + 46, 110, "VOLTINO", "condensed", "#ffffff", 1, "#0d1118")
        p.text(x - 26, 113, x + 26, 124, "ENERGY", "sans", "#a6f02c")


def _dose_c(p):
    p.grad("#ffb43a", "#ef7414")
    for x in (p.w * 0.25, p.w * 0.75):
        p.fruit("orange", x - 14, 36, 24)
        p.fruit("orange", x + 24, 54, 17)
        p.text(x - 50, 70, x + 50, 102, "Orangello", "round", "#ffffff", 1.4, "#a13d06")
        p.text(x - 36, 108, x + 36, 120, "mit Fruchtfleisch", "sans", "#7a2c04")


def _dose_d(p):
    p.grad("#dff1ee", "#7fc4bb")
    for x in (p.w * 0.25, p.w * 0.75):
        for k in range(7):
            p.leafy(x - 34 + k * 11, 24 + (k * 13) % 17, 14, 0.5 + k * 0.7, "#2f7d5e")
        p.text(x - 46, 46, x + 46, 80, "Teelicht", "jugend", "#14503f")
        p.text(x - 38, 82, x + 38, 96, "Eistee Minze", "round", "#1f6b55")
        p.ell(x, 111, 12, 12, "#f2cf1d")
        p.ell(x, 111, 9, 9, "#fbe878")


def _chips(p, a, b, title, sub, ink, motif):
    p.grad(a, b)
    p.burst(p.w / 2, 110, 190, 26, mix255(a, "#ffffff", 0.18), 40)
    for y in (0, p.h - 12):                                      # geriffelte Naht
        p.rect(0, y, p.w, y + 12, mix255(b, "#ffffff", 0.35))
        for x in range(0, p.w, 5):
            p.rect(x, y, x + 1.6, y + 12, mix255(b, "#000000", 0.12))
    p.poly([(8, 46), (p.w - 8, 26), (p.w - 8, 80), (8, 96)], ink)
    p.text(16, 36, p.w - 16, 84, title, "brush", "#ffffff")
    rng = seed(p.name)
    for k in range(9):
        x, y, r = p.w * (0.2 + 0.6 * rng.random()), 142 + 80 * rng.random(), 19 + 7 * rng.random()
        t = rng.uniform(0, 6.28)
        pts = []
        for i in range(12):
            q = t + i * math.pi / 6
            f = (1.3 if i % 4 == 0 else 0.68) if motif == "ecke" else 1.0
            pts.append((x + r * math.cos(q) * (1.15 if motif != "ecke" else 1) * f, y + r * math.sin(q) * (0.8 if motif != "ecke" else 1) * f))
        p.poly([(u + 2, v + 3) for u, v in pts], mix255(b, "#000000", 0.4))
        p.poly(pts, ["#eab54a", "#f2c765", "#e3a53a"][k % 3])
        for _ in range(5):
            p.ell(x + rng.uniform(-10, 10), y + rng.uniform(-6, 6), 1.3, 1.1, "#c9551f" if motif != "salz" else "#fff6dc")
    p.rect(p.w * 0.2, 100, p.w * 0.8, 120, "#fff6dc", 6)
    p.text(p.w * 0.23, 101, p.w * 0.77, 119, sub, "round", ink)
    p.text(p.w - 56, p.h - 30, p.w - 10, p.h - 16, "175 g", "sans", "#ffffff")


def _riegel(p, a, b, title, ink):
    p.grad(a, b)
    for x in (0, p.w - 9):
        p.rect(x, 0, x + 9, p.h, mix255(a, "#ffffff", 0.4))
        for y in range(0, p.h, 4):
            p.rect(x, y, x + 9, y + 1.3, mix255(b, "#000000", 0.2))
    p.poly([(12, p.h - 4), (28, 4), (p.w - 12, 4), (p.w - 28, p.h - 4)], ink)
    p.text(30, 5, p.w - 30, p.h - 6, title, "round", "#ffffff")


def _packs(s):
    with Pen(s, "w_nudeln", 150, 210) as p:
        p.grad("#2a63bd", "#173c7c")
        p.text(8, 12, 142, 46, "Nudelglück", "brush", "#ffffff")
        p.rect(18, 50, 132, 66, "#d9322a", 3)
        p.text(22, 51, 128, 65, "SPIRELLI", "condensed", "#ffffff")
        p.rect(18, 74, 132, 168, "#c98f35", 14)
        rng = seed("spirelli")
        for k in range(46):
            x, y, a = 28 + 94 * rng.random(), 82 + 78 * rng.random(), rng.uniform(0, 3.14)
            for t in (-6, -3, 0, 3, 6):
                q = (x + t * math.cos(a), y + t * math.sin(a))
                p.line([(q[0] - 3.4 * math.sin(a + 0.5), q[1] + 3.4 * math.cos(a + 0.5)), (q[0] + 3.4 * math.sin(a + 0.5), q[1] - 3.4 * math.cos(a + 0.5))], ["#f6dc8c", "#e2b048", "#eec566"][k % 3], 2)
        p.text(20, 174, 78, 194, "500 g", "sans", "#ffffff")
        p.text(88, 174, 134, 194, "9 min", "round", "#ffd75a")
    with Pen(s, "w_muesli", 190, 270) as p:
        p.grad("#fbf3df", "#e3b566")
        p.burst(95, 150, 220, 28, "#f6dfa8", 50)
        p.text(10, 10, 180, 58, "Morgenkorn", "jugend", "#6d3512")
        p.text(24, 60, 166, 80, "Müsli mit roten Beeren", "round", "#a3262f")
        p.ell(95, 210, 78, 26, "#c8a870")
        p.ell(95, 198, 78, 32, "#ffffff", "#d5cbb8", 1)
        p.ell(95, 193, 68, 23, "#f4ead2")
        rng = seed("muesli")
        for k in range(140):
            a, r = rng.uniform(0, 6.28), math.sqrt(rng.random())
            p.ell(95 + 64 * r * math.cos(a), 191 + 20 * r * math.sin(a), rng.uniform(2, 5), rng.uniform(1.5, 3), ["#c98f45", "#e1b163", "#8e5a28", "#f0cf8a"][k % 4])
        for x, y in ((62, 186), (92, 196), (120, 184), (138, 194), (80, 178)):
            p.fruit("beere", x, y, 8)
        p.text(14, 246, 70, 262, "750 g", "sans", "#6d3512")
        p.star(34, 112, 22, "#c33a2a", 12, 0.8)
        p.text(20, 103, 48, 121, "NEU", "condensed", "#ffffff")
    with Pen(s, "w_muesli_seite", 60, 270) as p:
        p.grad("#f1dcae", "#d9a552")
        p.text(6, 10, 54, 40, "Morgen-\nkorn", "jugend", "#6d3512")
        p.rect(8, 56, 52, 150, "#fffaf0", 2)
        p.fine(12, 62, 34, 24, "#8a7a62")
        p.code(9, 220, 42, 30)
    with Pen(s, "w_suppe", 130, 150) as p:
        p.grad("#e0502a", "#a8231a")
        p.text(6, 10, 124, 34, "Suppenkasper", "brush", "#fff3d2")
        p.ell(65, 98, 54, 34, "#ffffff")
        p.ell(65, 94, 46, 26, "#e8a92e")
        rng = seed("suppe")
        for k in range(26):
            a, r = rng.uniform(0, 6.28), math.sqrt(rng.random()) * 0.9
            p.ell(65 + 42 * r * math.cos(a), 94 + 22 * r * math.sin(a), 3.4, 2.2, ["#e2622a", "#5f9a3a", "#f7e2a2"][k % 3])
        for k in range(5):
            p.arc(48 + k * 8, 90 + k % 2 * 6, 9, 20, 200, "#fbeec0", 2)
        p.rect(16, 38, 114, 54, "#2f6b34", 3)
        p.text(20, 39, 110, 53, "Hühnernudeltopf", "round", "#ffffff")
        p.text(76, 135, 122, 147, "5 Minuten", "sans", "#fff3d2")
    with Pen(s, "w_keks", 200, 90) as p:
        p.grad("#6a3aa0", "#43206a")
        for x, y, r in ((160, 50, 28), (130, 62, 19)):
            p.ell(x, y + 3, r, r * 0.94, "#2a1346")
            p.ell(x, y, r, r * 0.94, "#d9a35a")
            for k in range(9):
                p.ell(x + r * 0.65 * math.cos(k * 2.4) * (k % 3 + 1) / 3, y + r * 0.6 * math.sin(k * 2.4) * (k % 3 + 1) / 3, r * 0.13, r * 0.11, "#4a2412")
        p.text(10, 14, 118, 50, "Krümelchen", "script", "#ffe9b0")
        p.text(14, 54, 104, 70, "Schoko-Mürbekekse", "round", "#ffffff")
    with Pen(s, "w_kaese", 120, 90) as p:
        p.grad("#ffe07a", "#efb82e")
        for x, y, r in ((20, 72, 11), (100, 16, 9), (92, 76, 13), (58, 78, 6)):
            p.ell(x, y, r, r * 0.8, "#dca32a")
        p.rect(8, 24, 112, 60, "#a8231a", 5)
        p.text(12, 26, 108, 58, "Hofgouda", "serif", "#fff3d2")
        p.text(18, 5, 96, 20, "jung · in Scheiben", "round", "#7a4b12")
    with Pen(s, "w_wurst", 120, 90) as p:
        p.rect(0, 0, 120, 90, "#5a1416")
        for k, (x, y) in enumerate(((22, 64), (46, 68), (70, 64), (96, 68))):
            p.ell(x, y, 21, 21, "#b5483e", "#e9d6c0", 1.5)
            rng = seed(f"salami{k}")
            for _ in range(24):
                a, r = rng.uniform(0, 6.28), 17 * math.sqrt(rng.random())
                p.ell(x + r * math.cos(a), y + r * math.sin(a), 1.6, 1.3, "#f0c9b4")
        p.rect(0, 0, 120, 38, "#f3efe6")
        p.text(5, 2, 115, 24, "Fleischerei Jupp", "jugend", "#8d1f22")
        p.text(28, 24, 92, 36, "Salami fein", "round", "#444444")
    with Pen(s, "w_brot", 170, 110) as p:
        p.rect(0, 0, 170, 110, "#c98f45")
        for k in range(14):
            p.rect(k * 13, 0, k * 13 + 1.5, 110, "#b0762f")
        p.rect(0, 22, 170, 88, "#24552f")
        p.rect(0, 25, 170, 28, "#e8c46a")
        p.rect(0, 82, 170, 85, "#e8c46a")
        for s2 in (-1, 1):
            for k in range(6):
                p.leafy(85 + s2 * (66 + k % 2 * 5), 74 - k * 8, 7, -1.57 + s2 * (0.6 if k % 2 else -0.6), "#e8c46a")
        p.text(28, 30, 142, 62, "Kastenjupp", "brush", "#ffffff")
        p.text(34, 63, 136, 79, "Weizenmischbrot 500 g", "sans", "#e8c46a")
    with Pen(s, "w_eier", 180, 80) as p:
        p.grad("#cfe6f2", "#f4f8ee")
        p.ell(40, 90, 70, 30, "#7db04a")
        p.ell(130, 92, 90, 28, "#94c25a")
        p.ell(34, 48, 14, 11, "#c0622a")
        p.ell(46, 38, 7, 7, "#c0622a")
        p.poly([(22, 48), (14, 34), (30, 42)], "#8d3f18")
        p.poly([(52, 36), (59, 39), (52, 41)], "#e8b02e")
        p.poly([(43, 32), (47, 25), (50, 32)], "#d2241c")
        p.line([(32, 58), (32, 65)], "#e8b02e", 1.5)
        p.line([(38, 58), (38, 65)], "#e8b02e", 1.5)
        p.text(66, 6, 172, 40, "Hofeier", "brush", "#7a2d12")
        p.text(76, 42, 168, 60, "10 Stück · Freiland", "round", "#33512a")
    with Pen(s, "w_milch", 90, 200) as p:
        p.grad("#ffffff", "#d7ecfa")
        p.rect(0, 136, 90, 200, "#3f93cf")
        p.ell(45, 136, 60, 14, "#3f93cf")
        p.text(6, 14, 84, 44, "Lindenhof", "script", "#1c5d92")
        p.text(10, 46, 80, 64, "VOLLMILCH", "condensed", "#d2322d")
        for x, y, r in ((12, 92, 13), (40, 78, 9), (72, 84, 15), (44, 106, 12), (84, 112, 9), (18, 118, 8)):
            p.ell(x, y, r * 1.2, r * 0.8, "#26262a")
            p.ell(x + r * 0.7, y + r * 0.5, r * 0.7, r * 0.6, "#26262a")
        p.text(18, 156, 72, 178, "3,5 %", "sans", "#ffffff")
        p.text(26, 181, 64, 195, "1 Liter", "sans", "#ffffff")
    with Pen(s, "w_saft", 90, 200) as p:
        p.grad("#fff3c4", "#e6b53a")
        p.text(6, 12, 84, 42, "Obsthans", "brush", "#8d1f1a")
        p.text(6, 44, 84, 60, "Apfelsaft naturtrüb", "round", "#4a6b2a")
        p.fruit("apfel", 34, 104, 25)
        p.fruit("apfel", 62, 130, 19)
        p.rect(0, 166, 90, 200, "#4a7a2f")
        p.text(20, 172, 70, 194, "1 Liter", "sans", "#ffffff")
    with Pen(s, "w_tetra_seite", 70, 200, "#f7f7f2") as p:
        p.fine(8, 14, 52, 18, "#8f9aa3")
        p.rect(8, 90, 62, 130, "#e4eaee", 3)
        p.fine(12, 95, 44, 9, "#8f9aa3")
        p.code(12, 156, 46, 30)
    with Pen(s, "w_zeitung", 260, 192, "#ece8dc") as p:
        p.text(12, 5, 248, 36, "Südstadt-Bote", "jugend", "#161616")
        p.rect(12, 38, 248, 39, "#161616")
        p.text(12, 40, 110, 49, "Mittwoch · Nr. 294 · 1,90 €", "serif", "#333333")
        p.rect(12, 50, 248, 50.6, "#161616")
        p.text(12, 53, 248, 80, "Brücke bleibt bis Ostern dicht", "serif", "#161616")
        p.rect(12, 84, 126, 156, "#8c9196")
        p.rect(12, 84, 126, 114, "#b9c0c4")
        p.poly([(12, 128), (34, 110), (60, 122), (96, 102), (126, 118), (126, 156), (12, 156)], "#5b6166")
        for x in (40, 72, 104):
            p.arc(x, 146, 16, 180, 360, "#2e3235", 2.6)
        p.rect(22, 129, 122, 133, "#2e3235")
        for c in range(2):
            p.fine(133 + c * 60, 85, 54, 20, "#6c6a64", 3.6)
        p.fine(12, 162, 112, 7, "#6c6a64", 3.6)
        p.text(133, 162, 248, 180, "Kater nach 9 Tagen heim", "serif", "#161616")
    with Pen(s, "w_heft_a", 160, 215) as p:
        p.grad("#f7c04a", "#e2552f")
        p.text(6, 6, 154, 46, "Topf & Kelle", "brush", "#ffffff", 1, "#8d2a12")
        p.ell(80, 124, 64, 60, "#7a2a16")
        p.ell(80, 120, 60, 55, "#ffffff")
        p.ell(80, 118, 48, 43, "#d2442a")
        rng = seed("heft")
        for k in range(30):
            a, r = rng.uniform(0, 6.28), 40 * math.sqrt(rng.random())
            p.ell(80 + r * math.cos(a), 118 + r * 0.88 * math.sin(a), 4, 3, ["#5f9a3a", "#f7e2a2", "#8e1b1f"][k % 3])
        p.leafy(82, 108, 14, 0.4, "#3f8a3a")
        p.leafy(70, 114, 12, 2.4, "#4f9a44")
        p.text(8, 186, 112, 210, "33 Eintöpfe für kalte Tage", "round", "#ffffff")
        p.code(118, 186, 36, 22)
    with Pen(s, "w_heft_b", 160, 215) as p:
        p.grad("#8fb6cc", "#27323c")
        p.text(6, 6, 154, 44, "SCHRAUBER", "condensed", "#ffe14a", 1, "#1a1a1a")
        p.poly([(14, 132), (26, 108), (52, 102), (70, 84), (110, 84), (128, 104), (148, 112), (148, 132)], "#c0271f")
        p.poly([(58, 102), (74, 88), (88, 88), (88, 103)], "#cfe3ee")
        p.poly([(93, 103), (93, 88), (107, 88), (120, 104)], "#cfe3ee")
        for x in (42, 124):
            p.ell(x, 132, 14, 14, "#111111")
            p.ell(x, 132, 7, 7, "#c5ccd1")
        p.text(8, 152, 152, 178, "Rost? Na und!", "brush", "#ffffff")
        p.text(8, 180, 106, 208, "20 alte Kisten\nim Test", "sans", "#ffe14a")
        p.code(118, 186, 36, 22)
    with Pen(s, "w_heft_c", 160, 215) as p:
        p.grad("#f8d9e4", "#b86a92")
        rng = seed("blumen")
        for k in range(16):
            x, y, r = 14 + 132 * rng.random(), 70 + 90 * rng.random(), 9 + 8 * rng.random()
            p.leafy(x + r, y + r, r, rng.uniform(0, 6), "#4c8a4a")
            for q in range(7):
                p.ell(x + r * 0.7 * math.cos(q * 0.9), y + r * 0.7 * math.sin(q * 0.9), r * 0.45, r * 0.45, ["#ffffff", "#e8447a", "#f7b23a"][k % 3])
            p.ell(x, y, r * 0.36, r * 0.36, "#f2cf1d" if k % 3 != 2 else "#8a3a1a")
        p.text(6, 6, 154, 44, "Balkonien", "script", "#5d1f45")
        p.text(8, 184, 112, 208, "Was jetzt blüht", "round", "#ffffff")
        p.code(118, 186, 36, 22)
    with Pen(s, "w_heft_d", 160, 215, "#f4f1e4") as p:
        p.rect(0, 0, 160, 46, "#1f7a8c")
        p.text(6, 4, 154, 42, "Rätselfuchs", "round", "#ffffff")
        rng = seed("raetsel")
        for y in range(9):
            for x in range(9):
                p.rect(17 + x * 14, 54 + y * 14, 31 + x * 14, 68 + y * 14, "#1c1c1c" if rng.random() < 0.2 else "#ffffff", 0, "#777777", 0.5)
        p.text(6, 188, 114, 208, "150 Rätsel · 2,20 €", "sans", "#a3262f")
        p.code(118, 188, 36, 22)


def cells(s):
    for name, w, h, fn in (("w_bier_a", 316, 96, _bier_a),
                           ("w_bier_b", 316, 96, _bier_b), ("w_mate", 316, 96, _mate), ("w_wasser", 316, 96, _wasser),
                           ("w_limo_a", 290, 96, _limo_a), ("w_limo_b", 290, 96, _limo_b),
                           ("w_wein_rot", 316, 104, lambda p: _wein(p, "#f3ead6", "#5a1420", "Alte Leyhalde", "SPÄTBURGUNDER TROCKEN", "2023")),
                           ("w_wein_weiss", 316, 104, lambda p: _wein(p, "#eef2e2", "#2f5a38", "Kieselsteig", "RIESLING FEINHERB", "2024")),
                           ("w_schnaps_a", 316, 100, _schnaps_a), ("w_schnaps_b", 316, 100, _schnaps_b), ("w_schnaps_c", 316, 100, _schnaps_c),
                           ("w_dose_a", 250, 128, _dose_a), ("w_dose_b", 250, 128, _dose_b), ("w_dose_c", 250, 128, _dose_c), ("w_dose_d", 250, 128, _dose_d)):
        with Pen(s, name, w, h) as p:
            fn(p)
    with Pen(s, "w_hals_a", 90, 28, "#8e1b1f") as p:
        p.rect(0, 0, 90, 2.5, "#c69a3a")
        p.rect(0, 25, 90, 28, "#c69a3a")
        p.star(45, 14, 9, "#f4ecd6")
    with Pen(s, "w_hals_b", 90, 28, "#10263f") as p:
        p.rect(0, 0, 90, 2.5, "#d8b04a")
        p.ell(47, 14, 8, 8, "#f1e3b2")
        p.ell(43, 12, 7, 7, "#10263f")
    with Pen(s, "w_ayran", 220, 100) as p:
        p.grad("#ffffff", "#e3f1fa")
        p.poly([(0, 78), (30, 58), (60, 74), (95, 50), (130, 76), (165, 56), (220, 80), (220, 100), (0, 100)], "#3a8f5a")
        for x in (55, 165):
            p.text(x - 46, 10, x + 46, 50, "Ayran", "round", "#1b5fa8")
            p.text(x - 44, 78, x + 44, 94, "Bergmilch · gesalzen", "sans", "#ffffff")
    with Pen(s, "w_joghurt", 220, 90) as p:
        p.grad("#ffffff", "#f7c3cb")
        for x in (55, 165):
            p.fruit("beere", x - 26, 60, 15)
            p.fruit("beere", x + 4, 68, 12)
            p.text(x - 46, 6, x + 46, 38, "Löffelchen", "script", "#a01c3a")
            p.text(x + 12, 42, x + 50, 56, "Erdbeere", "sans", "#a01c3a")
    with Pen(s, "w_konserve_a", 250, 120) as p:
        p.grad("#f7edd2", "#e9d199")
        p.rect(0, 0, 250, 8, "#a8231a")
        p.rect(0, 112, 250, 120, "#a8231a")
        for x in (62, 187):
            p.fruit("tomate", x - 20, 82, 21)
            p.fruit("tomate", x + 22, 84, 18)
            p.text(x - 54, 12, x + 54, 42, "Sonnenfeld", "jugend", "#a8231a")
            p.text(x - 44, 42, x + 44, 55, "GEHACKTE TOMATEN", "condensed", "#33512a")
    with Pen(s, "w_konserve_b", 250, 120) as p:
        p.grad("#3f9a4c", "#1f5a2b")
        for x in (62, 187):
            p.ell(x, 72, 42, 34, "#ffe9a0")
            p.fruit("mais", x, 70, 27)
            p.text(x - 54, 4, x + 54, 36, "Goldähre", "brush", "#ffffff")
            p.text(x - 34, 104, x + 34, 118, "Zuckermais", "round", "#ffffff")
    with Pen(s, "w_gurken", 250, 80, "#f5efd8") as p:
        p.rect(0, 0, 250, 6, "#33622b")
        p.rect(0, 74, 250, 80, "#33622b")
        for x in (62, 187):
            p.fruit("gurke", x - 38, 40, 18)
            p.text(x - 18, 10, x + 58, 48, "Gurken-\nliese", "jugend", "#33622b")
            p.text(x - 14, 54, x + 56, 68, "süß-sauer mit Dill", "sans", "#7a4b12")
    _packs(s)
    for name, a, b, t, sub, ink, motif in (("w_chips_a", "#e2452c", "#a81c18", "Krosskopf", "Paprika", "#5a0f10", "chip"),
                                           ("w_chips_b", "#3f8fd0", "#1d4f94", "Krosskopf", "Meersalz", "#102f5e", "salz"),
                                           ("w_chips_c", "#f0b02c", "#c86a14", "Feuerecke", "Chili-Mais", "#7a1d10", "ecke")):
        with Pen(s, name, 180, 260) as p:
            _chips(p, a, b, t, sub, ink, motif)
    for name, a, b, t, ink in (("w_riegel_a", "#c98a2e", "#8e5414", "Nussbert", "#4a2410"), ("w_riegel_b", "#e8d04a", "#c9a01c", "Karamops", "#8a1f3a"),
                               ("w_riegel_c", "#7fcbe6", "#3c93c0", "Kokolino", "#173f6a")):
        with Pen(s, name, 150, 46) as p:
            _riegel(p, a, b, t, ink)
    with Pen(s, "w_kaugummi", 100, 30) as p:
        p.grad("#3cc4a8", "#168068")
        p.text(6, 2, 94, 28, "Blubbi", "brush", "#ffffff")
    with Pen(s, "w_tabak", 120, 120, "#2f4a2b") as p:
        p.ell(60, 60, 52, 52, None, "#d8b45a", 2)
        p.poly([(28, 62), (78, 62), (92, 70), (28, 70)], "#d8b45a")
        p.rect(84, 44, 91, 66, "#d8b45a", 2)
        for k in range(3):
            p.arc(88 + k * 2, 34 - k * 9, 6, 90 + 180 * (k % 2), 270 + 180 * (k % 2), "#e9dcb4", 1.6)
        p.text(22, 20, 80, 46, "Dampfer", "jugend", "#f1e3b2")
        p.text(34, 78, 86, 96, "No. 7", "serif", "#d8b45a")
    with Pen(s, "w_kasten", 200, 80, "#f4ecd6") as p:
        p.rect(3, 3, 197, 77, None, 0, "#8e1b1f", 2.5)
        p.text(12, 8, 188, 54, "Rheinkiesel", "jugend", "#8e1b1f")
        p.text(40, 56, 160, 72, "20 × 0,5 l  MEHRWEG", "condensed", "#1f3a2c")
    with Pen(s, "w_steige", 180, 50, "#d9b98a") as p:
        p.text(10, 6, 106, 44, "Hof Rheinaue", "brush", "#2f6b34")
        p.fruit("apfel", 130, 27, 14)
        p.fruit("zitrone", 160, 27, 10)


# --------------------------------------------------------------------------------------------------- Formen
def skin(p, mat, grid, color, uv=None, layer=None, close=False):
    """Fläche aus einem Punktgitter [Reihe][Spalte] mit weichen Normalen. `color` = Farbe oder Feld je Punkt. `close` = Spalten schließen sich."""
    g = np.asarray(grid, float)
    n, m, _ = g.shape
    idx = np.arange(n * m).reshape(n, m)
    tri = np.concatenate([np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:]], -1).reshape(-1, 3), np.stack([idx[:-1, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 3)])
    pos = g.reshape(-1, 3)
    f = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    nrm = np.zeros_like(pos)
    for k in range(3):
        np.add.at(nrm, tri[:, k], f)
    if close:
        a, b = idx[:, 0], idx[:, -1]
        nrm[a] = nrm[b] = nrm[a] + nrm[b]
    for row in (0, n - 1):                                       # Pole
        if np.ptp(g[row], axis=0).max() < 1e-6:
            nrm[idx[row]] = nrm[idx[row]].sum(axis=0)
    p.add(mat, pos, nrm, tri, color if np.ndim(color) < 3 else np.asarray(color).reshape(-1, 3), uv=uv, layer=layer)


def round_body(p, mat, prof, seg, color, lobes=0, amp=0.0, jitter=0.0, at=(0, 0, 0), turn=None, tone=None):
    """Drehkörper mit Rippen (`lobes`) und kleinen Unregelmäßigkeiten. `tone(h, a)` = Farbe je Höhe 0 bis 1 und Winkel."""
    ph = seed(p.name + str(at)).uniform(0, 6.28, 3)
    ys = [y for _, y in prof]
    grid, col = [], []
    for r, y in prof[::-1]:                                      # von oben nach unten: So schaut die Fläche nach außen
        row, crow = [], []
        for k in range(seg + 1):
            a = 2 * math.pi * k / seg
            f = 1 + amp * math.cos(lobes * a) + jitter * (math.sin(a + ph[0]) * 0.6 + math.sin(2 * a + ph[1] + y * 40) * 0.4)
            row.append((r * f * math.sin(a), y, r * f * math.cos(a)))
            crow.append(srgb(color) if tone is None else srgb(tone((y - min(ys)) / max(max(ys) - min(ys), 1e-6), a)))
        grid.append(row)
        col.append(crow)
    g = np.array(grid)
    if turn is not None:
        g = g @ turn.T
    skin(p, mat, g + np.asarray(at, float), np.array(col), close=True)


def pillow(p, cell, w, h, t, nx=6, ny=8, seam=0.012, back=True, crease=0.0, at=(0, 0, 0), turn=None):
    """Tüte: vorn und hinten gewölbt, oben und unten flache Naht. Steht auf y = 0, `cell` = Bild über die ganze Fläche."""
    lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
    ph = seed(p.name + cell).uniform(0, 6.28, 4)
    ys = [h] + list(np.linspace(h - seam, seam, ny - 1)) + [0.0]
    for side in (1, -1) if back else (1,):
        grid, uv = [], []
        for y in ys:
            v = min(max((y - seam) / (h - 2 * seam), 0.0), 1.0)
            e = max(0.0, math.sin(math.pi * v)) ** 0.45
            row = []
            for i in range(nx + 1):
                u = (i / nx * 2 - 1) * side
                b = e * (1 - abs(u) ** 2.4)
                wr = crease * (math.sin(u * 7 + v * 5 + ph[0]) + math.sin(u * 3 - v * 11 + ph[1])) * (1 - 0.5 * e) * (1 - abs(u) ** 6)
                row.append((u * w / 2 * (1 - 0.07 * e), y, side * (b * t / 2 + 0.0006) + wr * (1 if 0 < y < h else 0.3)))
                uv.append((u0 + uw * i / nx, v0 + vh * (1 - y / h)))
            grid.append(row)
        g = np.array(grid)
        if turn is not None:
            g = g @ turn.T
        skin(p, "bild", g + np.asarray(at, float), (1, 1, 1), uv=uv, layer=lay)


SEG = {2: 16, 1: 8, 0: 6}


def thin(prof, lvl):
    """Profil mit weniger Punkten für die einfachen Stufen: Punkte mit drittem Wert fallen dort weg."""
    return [q[:2] for q in prof if len(q) == 2 or lvl == 2]


def bottle(p, lvl, prof, color, label, y0, y1, r, neck=None, cap=None, capcol="#c9a23a", fill=None, clear=False):
    seg = SEG[lvl]
    pr = thin(prof, lvl)
    if lvl < 2:
        pr = pr[1:]                                              # Boden sieht man nicht
    if clear and lvl == 2:                                       # durchsichtig: Inhalt innen, Hülle als Glas
        inner = [(max(a - 0.0015, 0), b + 0.001) for a, b in pr if b <= fill]
        p.lathe("keramik", inner + [(inner[-1][0], fill), (0, fill)], color, seg=seg, crease=50)
        p.alpha = 0.22
        p.lathe("glas", pr, "#dfeef2", seg=seg, crease=50)
    else:
        p.lathe("keramik", pr, color, seg=seg, crease=60)
        if fill and lvl == 2:                                    # über dem Füllstand ist das Glas heller
            part = p.parts["fest"][-1]
            part[3][:, :3] = np.where(part[0][:, 1:2] > fill, np.clip(part[3][:, :3] * 1.5 + 0.05, 0, 1), part[3][:, :3])
    p.wrap(label, r + 0.0005, y0, y1, seg=seg)
    if neck and lvl > 0:
        p.wrap(neck[0], neck[1], neck[2], neck[3], seg=seg, r1=neck[4])
    y = prof[-1][1]
    if cap == "kron":
        if lvl == 2:                                             # gezackter Kronkorken
            n = 24
            pos, nrm, tri = [], [], []
            for k in range(n + 1):
                a = 2 * math.pi * k / n
                rr = 0.0158 if k % 2 == 0 else 0.0146
                pos += [(rr * math.sin(a), y - 0.0065, rr * math.cos(a)), (0.0134 * math.sin(a), y, 0.0134 * math.cos(a))]
                nrm += [(math.sin(a), 0.2, math.cos(a)), (math.sin(a), 0.6, math.cos(a))]
            for k in range(n):
                tri += [(2 * k, 2 * k + 2, 2 * k + 3), (2 * k, 2 * k + 3, 2 * k + 1)]
            p.add("chrom", pos, nrm, tri, capcol)
            p.lathe("lack", [(0.0134, y), (0.012, y + 0.0014), (0, y + 0.0016)], capcol, seg=12)
        elif lvl:
            p.lathe("lack", [(0.0155, y - 0.006), (0.0135, y), (0, y + 0.001)], capcol, seg=seg)
        else:
            p.lathe("lack", [(0.0155, y - 0.006), (0, y + 0.001)], capcol, seg=seg)
    elif cap:                                                    # Schraubverschluss: (r, höhe)
        rr, h = cap
        y += 0.001
        if lvl < 2:
            p.lathe("plastik", [(rr, y - h), (rr, y), (0, y)], capcol, seg=seg)
        else:
            p.lathe("plastik", [(rr, y - h), (rr, y - 0.0012), (rr - 0.0012, y), (0, y)], capcol, seg=18)
            for k in range(18):
                a = 2 * math.pi * (k + 0.5) / 18
                p.box("plastik", (rr * math.sin(a), y - h * 0.5, rr * math.cos(a)), (0.0016, h * 0.8, 0.0012), capcol, n=0, turn=rot(math.degrees(a)))


BEER = [(0, 0), (0.0325, 0), (0.0345, 0.004, 0), (0.0345, 0.148), (0.0325, 0.163, 0), (0.0250, 0.180), (0.0165, 0.203), (0.0135, 0.238), (0.0150, 0.2385, 0), (0.0150, 0.246, 0), (0.0135, 0.247, 0), (0.0125, 0.256)]
MATE = [(0, 0), (0.0325, 0), (0.0350, 0.004, 0), (0.0350, 0.142), (0.0320, 0.166, 0), (0.0230, 0.196), (0.0150, 0.226), (0.0135, 0.250), (0.0150, 0.2505, 0), (0.0150, 0.258, 0), (0.0125, 0.268)]
LIMO = [(0, 0), (0.0280, 0), (0.0305, 0.004, 0), (0.0305, 0.128), (0.0240, 0.155), (0.0150, 0.180), (0.0135, 0.216), (0.0150, 0.2165, 0), (0.0150, 0.224, 0), (0.0125, 0.232)]
WEIN = [(0, 0.004), (0.0340, 0), (0.0375, 0.005, 0), (0.0375, 0.185), (0.0340, 0.203, 0), (0.0200, 0.222), (0.0145, 0.240), (0.0140, 0.300)]
PET = [(0, 0.004), (0.0280, 0.0), (0.0400, 0.010), (0.0420, 0.040, 0), (0.0385, 0.060, 0), (0.0415, 0.078, 0), (0.0415, 0.185), (0.0385, 0.205, 0), (0.0415, 0.222, 0), (0.0330, 0.262), (0.0160, 0.292), (0.0140, 0.300), (0.0140, 0.312)]
SCHN_A = [(0, 0), (0.0380, 0), (0.0410, 0.005, 0), (0.0410, 0.120), (0.0330, 0.146, 0), (0.0160, 0.165), (0.0145, 0.215), (0.0165, 0.216, 0), (0.0165, 0.224, 0), (0.0140, 0.226)]
SCHN_B = [(0, 0), (0.0330, 0), (0.0360, 0.005, 0), (0.0360, 0.200), (0.0325, 0.216, 0), (0.0165, 0.232), (0.0145, 0.272), (0.0140, 0.290)]
SCHN_C = [(0, 0), (0.0400, 0), (0.0440, 0.008, 0), (0.0440, 0.100), (0.0420, 0.128, 0), (0.0320, 0.152), (0.0170, 0.172), (0.0150, 0.225), (0.0140, 0.240)]


def wein(p, l, color, label, foil, fy, fill):
    bottle(p, l, WEIN, color, label, 0.05, 0.145, 0.0375, fill=fill)
    pr = [(0.0152, fy), (0.0152, 0.294), (0.0163, 0.296), (0.0163, 0.309), (0.0145, 0.312), (0, 0.312)] if l == 2 else [(0.0152, fy), (0.0158, 0.311), (0, 0.311)]
    p.lathe("lack", pr, foil, seg=SEG[l])


def can(p, l, cell, r=0.033, h=0.115):
    seg = {2: 20, 1: 8, 0: 6}[l]
    if l < 2:
        p.wrap(cell, r, 0.007 if l else 0.0, h - (0.01 if l else 0.002), seg=seg)
        if l:
            p.lathe("alu", [(r - 0.0055, 0), (r, 0.007)], "#b4b8bb", seg=seg)
        p.lathe("alu", [(r, h - 0.01), (r - 0.0055, h), (0, h - 0.004)] if l else [(r, h - 0.002), (0, h - 0.002)], "#cdd0d2", seg=seg)
        return
    p.lathe("alu", [(0.024, 0), (r, 0.009)], "#c3c7ca", seg=seg)
    p.wrap(cell, r, 0.009, h - 0.012, seg=seg)
    p.lathe("alu", [(r, h - 0.012), (r - 0.0055, h - 0.002), (r - 0.0055, h), (r - 0.0068, h), (r - 0.0072, h - 0.005), (0, h - 0.005)], "#d3d6d8", seg=seg, crease=50)
    ring = rrect(0.012, 0.024, 0.0058).difference(rrect(0.006, 0.009, 0.0029, c=(0, -0.005)))
    p.place((0, h - 0.0045, 0.004), rot(0, -90))
    p.plate("chrom", ring, 0, 0.0012, "#c9cdd0")
    p.place()
    p.lathe("matt", [(0.009, h - 0.0048), (0, h - 0.0048)], "#8d9295", seg=10, center=(0, 0, 0.013))


def konserve(p, l, cell):
    r, h = 0.0375, 0.108
    seg = {2: 20, 1: 10, 0: 6}[l]
    if l < 2:
        p.wrap(cell, r, 0.0, h - 0.002, seg=seg)
        p.lathe("alu", [(r, h - 0.002), (0, h - 0.002)], "#c3c6c8", seg=seg)
        return
    for y in (0, h - 0.004):
        p.lathe("alu", [(r + 0.0012, y), (r + 0.0018, y + 0.002), (r + 0.0012, y + 0.004)], "#c9ccce", seg=seg)
    p.wrap(cell, r, 0.004, h - 0.004, seg=seg)
    p.lathe("alu", [(r + 0.001, h), (r - 0.002, h - 0.003), (r - 0.012, h - 0.003), (r - 0.014, h - 0.002), (0, h - 0.002)], "#c9ccce", seg=seg)


def gurkenglas(p, l):
    r = 0.043
    seg = SEG[l]
    prof = [(0, 0), (r - 0.003, 0), (r, 0.004, 0), (r, 0.100), (0.036, 0.116), (0.036, 0.120)]
    if l == 2:
        rng = seed("gurkenglas")
        p.lathe("keramik", [(0, 0.003), (r - 0.012, 0.003), (r - 0.012, 0.104), (0, 0.106)], "#a9a04a", seg=10)
        for k in range(9):
            a = 2 * math.pi * k / 9
            x, z = (r - 0.0125) * math.sin(a), (r - 0.0125) * math.cos(a)
            t = 0.006 * rng.uniform(-1, 1)
            p.tube("keramik", [(x, 0.006, z), (x + t, 0.05, z), (x, 0.100, z)], [0.006, 0.0095, 0.006], mix("#5f7a2a", "#86983e", rng.random()), sides=5)
        p.alpha = 0.2
        p.lathe("glas", thin(prof, l), "#e2efda", seg=seg, crease=50)
    else:
        p.lathe("keramik", thin(prof, l)[1:], "#7c8638", seg=seg, crease=60)
    p.wrap("w_gurken", r + 0.0005, 0.028, 0.082, seg=seg)
    p.lathe("lack", [(0.0385, 0.112), (0.0385, 0.128), (0.0365, 0.131), (0, 0.131)] if l == 2 else [(0.0385, 0.112), (0.0385, 0.13), (0, 0.13)], "#33622b", seg=seg if l < 2 else 20)


def becher(p, l, cell, r0, r1, h, body, lid):
    seg = SEG[l]
    p.lathe("plastik", [(0, 0.002), (r0, 0), (r1, h)] if l == 2 else [(r0, 0), (r1, h)], body, seg=seg)
    p.wrap(cell, r0 + (r1 - r0) * 0.12 + 0.0004, h * 0.12, h * 0.88, seg=seg, r1=r0 + (r1 - r0) * 0.88 + 0.0004)
    p.lathe("alu", [(r1, h - 0.002), (r1 + 0.0028, h - 0.001), (r1 + 0.0028, h + 0.0008), (0, h + 0.0012)] if l == 2 else [(r1 + 0.002, h - 0.001), (0, h + 0.001)], lid, seg=seg)
    if l == 2:                                                   # Lasche des Deckels
        p.box("alu", (0.0, h, r1 + 0.007), (0.014, 0.0007, 0.012), lid, n=0, turn=rot(0, 20))


def tetra(p, l, cell, lid):
    p.pack_box(cell, (0, 0.0975, 0), (0.092, 0.195, 0.064), side="w_tetra_seite" if l else None)
    if l:
        p.lathe("plastik", [(0.0145, 0.195), (0.0145, 0.207), (0.013, 0.2085), (0, 0.2085)] if l == 2 else [(0.0145, 0.195), (0.0145, 0.208), (0, 0.208)], lid, seg=16 if l == 2 else 8, center=(0.012, 0, 0.004))
    if l == 2:
        p.box("papier", (0, 0.1958, -0.022), (0.092, 0.0015, 0.008), tuple(np.array(shopkit.SHEET.mean(cell)) * 0.92), n=0)


def beutel(p, l, cell, w, h, t):
    pillow(p, cell, w, h, t, *{2: (6, 8), 1: (4, 5), 0: (2, 3)}[l], seam=0.012, back=l == 2, crease=0.0015 if l else 0)


def folie(p, l, cell, w, h):
    """Flache Schale mit Folie und Etikett."""
    p.box("plastik", (0, h / 2, 0), (w, h, 0.012), "#e9e6de", bevel=0.004 if l == 2 else 0, n=1 if l == 2 else 0)
    p.label(cell, (0, h / 2, 0.0064), (w * 0.95, h * 0.94))


def eier(p, l):
    p.box("karton", (0, 0.020, 0), (0.25, 0.040, 0.10), "#b9b4a4", bevel=0.008 if l == 2 else 0, n=1 if l == 2 else 0, taper=(1.04, 1.06))
    p.box("karton", (0, 0.0535, 0), (0.252, 0.028, 0.102), "#c6c1b0", bevel=0.010 if l == 2 else 0, n=1 if l == 2 else 0, taper=(0.97, 0.92))
    p.label("w_eier", (0, 0.0678, 0), (0.17, 0.0756), turn=rot(0, -90))
    p.label("w_eier", (0, 0.022, 0.0520), (0.10, 0.026), turn=rot(0, 4.3))


def brot(p, l):
    """Kastenbrot in bedruckter Tüte, der Zipfel mit Clip rechts."""
    n, m = {2: (9, 12), 1: (5, 8), 0: (3, 6)}[l]
    lay, u0, v0, uw, vh = shopkit.SHEET.rect("w_brot")
    grid, uv = [], []
    for i in range(n + 1):
        x = -0.12 + 0.24 * i / n
        f = min(1.0, 0.72 + 2.2 * min(i, n - i) / n)
        row = []
        for k in range(m + 1):                                   # Umfang als abgerundetes Quadrat, Naht unten
            a = 2 * math.pi * k / m
            c, s = math.cos(a), math.sin(a)
            q = (abs(c) ** 4 + abs(s) ** 4) ** -0.25
            y = 0.052 - 0.052 * q * c * f * (1.0 if c > 0 else 1.12)
            row.append((x, max(y, 0.0), 0.055 * q * s * f))
            t = 2 * k / m
            uv.append((u0 + uw * i / n, v0 + vh * (1 - t if t <= 1 else t - 1)))
        grid.append(row)
    skin(p, "bild", grid, (1, 1, 1), uv=uv, layer=lay, close=True)
    for s, g in ((-1, grid[0]), (1, grid[-1])):
        skin(p, "plastik", [np.tile((s * 0.125, 0.05, 0.0), (m + 1, 1)), g], "#c98f45")
        part = p.parts["fest"][-1]
        if (part[1][:, 0] * s).mean() < 0:                       # Endstück schaut nach außen
            p.parts["fest"][-1] = (part[0], -part[1], part[2][:, [0, 2, 1]], *part[3:])
    if l == 2:
        p.tube("plastik", [(0.122, 0.05, 0), (0.137, 0.048, 0.002), (0.165, 0.04, 0.008)], [0.012, 0.005, 0.019], "#dcb67a", sides=7)
        p.box("plastik", (0.137, 0.048, 0.002), (0.004, 0.022, 0.02), "#d2322d", bevel=0.001)


# ---- Obst und Gemüse: Stufe 0 ist nur die obere Hälfte
def _sphere(rx, ry, n, top=0.0, dimple=0.0, half=False):
    out = []
    for k in range(n + 1):
        t = math.pi * k / n
        if half and t < math.pi * 0.38:
            continue
        y, r = -math.cos(t), math.sin(t)
        d = dimple * math.exp(-(r / 0.33) ** 2)
        out.append((max(r, 0) * rx * (1 + top * y), ry * (1 + y) - (d * ry if y > 0 else -d * ry * 0.5)))
    return out


def _at(at, turn, v):
    v = np.asarray(v, float)
    return np.asarray(at, float) + (v if turn is None else turn @ v)


FN = {2: 8, 1: 6, 0: 5}
FS = {2: 14, 1: 9, 0: 7}


def apfel(p, l, a="#b5261f", b="#d9a53a", at=(0, 0, 0), turn=None):
    ph = seed("apfel" + p.name + str(at)).uniform(0, 6.28)
    round_body(p, "keramik", _sphere(0.037, 0.0345, FN[l], 0.09, 0.34, l == 0), FS[l], a, 5, 0.012, 0.02, at, turn,
               lambda h, w: mix(a, b, float(np.clip(0.45 + 0.5 * math.sin(w + ph) - 0.5 * h + 0.15 * abs(math.sin(5 * w)), 0, 1)) * 0.8))
    if l:
        p.rod("eiche", _at(at, turn, (0, 0.052, 0)), _at(at, turn, (0.004, 0.077, 0.003)), 0.0014 if l == 2 else 0.002, "#4d3520", sides=5 if l == 2 else 3, cap=False)


def orange(p, l, at=(0, 0, 0), turn=None):
    round_body(p, "leder", _sphere(0.039, 0.0375, FN[l], 0, 0.05, l == 0), FS[l], "#ef8412", 0, 0, 0.018, at, turn, lambda h, w: mix("#ef8412", "#f7a638", 0.3 * h + 0.15 * math.sin(w) + 0.1))
    if l == 2:
        p.lathe("matt", [(0.004, 0.0735), (0, 0.0742)], "#5b6b2a", seg=6)


def zitrone(p, l, at=(0, 0, 0), turn=None):
    pr = [(0, 0), (0.006, 0.002), (0.010, 0.010), (0.022, 0.020), (0.0285, 0.038), (0.0285, 0.052), (0.022, 0.070), (0.010, 0.081), (0.007, 0.088), (0, 0.0905)]
    if l < 2:
        pr = [(0, 0), (0.010, 0.010), (0.0285, 0.036), (0.0285, 0.054), (0.010, 0.081), (0, 0.0905)]
    t = rot(0, 90) if turn is None else turn @ rot(0, 90)
    round_body(p, "leder", pr, {2: 12, 1: 8, 0: 6}[l], "#f0cb1c", 0, 0, 0.02, _at(at, turn, (0, 0.0285, -0.045)), t, lambda h, w: mix("#eab00c", "#fbd634", 0.5 + 0.4 * math.sin(w)))


def tomate(p, l, at=(0, 0, 0), turn=None):
    round_body(p, "keramik", _sphere(0.034, 0.028, FN[l], 0.03, 0.22, l == 0), {2: 15, 1: 9, 0: 7}[l], "#c8281a", 5, 0.02, 0.02, at, turn, lambda h, w: mix("#c41f16", "#e0562a", 0.35 * h + 0.2 + 0.2 * math.sin(w)))
    if l:
        o = _at(at, turn, (0, 0.0505, 0))
        for k in range(5):
            a = k * 1.257
            e = _at(at, turn, (math.sin(a) * 0.021, 0.0525, math.cos(a) * 0.021))
            s = _at((0, 0, 0), turn, (math.cos(a) * 0.0028, 0, -math.sin(a) * 0.0028))
            m = (o + e) / 2 + (0, 0.003, 0)
            p.add("blatt", [o, m - s, e, m + s], [(0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], "#3b7a2f")
        p.rod("blatt", o, _at(at, turn, (0.002, 0.0625, 0)), 0.0018, "#4a7f33", sides=4, cap=False)


def gurke(p, l, at=(0, 0, 0), turn=None):
    xs = np.linspace(-0.135, 0.135, 9 if l == 2 else 5)
    r = [0.021 * (1 - (abs(x) / 0.142) ** 6) ** 0.5 for x in xs]
    path = np.array([(x, 0.021 + 0.10 * x * x, 0.0) for x in xs])
    if turn is not None:
        path = path @ turn.T
    p.tube("feucht" if l == 2 else "keramik", path + np.asarray(at, float), r, "#2f5a1f", sides={2: 10, 1: 7, 0: 5}[l])


def paprika(p, l, at=(0, 0, 0), turn=None, a="#c4201a"):
    pr = [(0, 0.004), (0.018, 0.0), (0.028, 0.010), (0.034, 0.040), (0.038, 0.066), (0.034, 0.083), (0.020, 0.088), (0.008, 0.081), (0, 0.080)]
    if l < 2:
        pr = [(0.0, 0.0), (0.026, 0.008), (0.037, 0.060), (0.033, 0.084), (0.010, 0.080), (0, 0.080)]
    round_body(p, "keramik", pr, {2: 18, 1: 12, 0: 8}[l], a, 4, 0.10, 0.03, at, turn, lambda h, w: mix(a, "#ffffff", 0.04 + 0.04 * math.sin(3 * w)))
    if l:
        p.tube("blatt", [_at(at, turn, v) for v in ((0, 0.078, 0), (0.002, 0.092, 0), (0.008, 0.104, 0.003))], [0.008, 0.0042, 0.005], "#4f8234", sides=6 if l == 2 else 4)


def zwiebel(p, l, at=(0, 0, 0), turn=None):
    pr = [(0, 0.002), (0.012, 0), (0.030, 0.014), (0.035, 0.030), (0.029, 0.046), (0.012, 0.058), (0.005, 0.070), (0.006, 0.078), (0, 0.076)]
    if l < 2:
        pr = [(0, 0), (0.027, 0.008), (0.036, 0.028), (0.028, 0.047), (0.008, 0.056), (0.005, 0.070), (0, 0.071)]
    round_body(p, "lack", pr, {2: 18, 1: 9, 0: 7}[l], "#b8772e", 0, 0, 0.03, at, turn, lambda h, w: mix(mix("#a8641f", "#d69a48", 0.5 + 0.5 * math.sin(9 * w)), "#e6c184", 0.6 * max(0, h - 0.6)))


def salat(p, l, at=(0, 0, 0), turn=None):
    p.blob("blatt", np.asarray(at, float) + (0, 0.074, 0), (0.074, 0.070, 0.074), "#b4d070", rough=0.16, seg=10 if l == 2 else 7, rings=6 if l == 2 else 4)
    rng = seed("salat" + p.name + str(at))
    for ring, (n, rr, hh, op, c) in enumerate(((5, 0.084, 0.138, 0.012, "#9cc455"), (7, 0.100, 0.118, 0.045, "#64a035"))):
        n = n if l else n - 2
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * ring) / n + rng.uniform(-0.12, 0.12)
            nu, nv = (4, 5) if l == 2 else (2, 3)
            grid, col = [], []
            for i in range(nv, -1, -1):
                v = i / nv
                row, cr = [], []
                for j in range(nu + 1):
                    u = j / nu * 2 - 1
                    ang = a + u * 0.62 * math.sin(math.pi * (0.25 + 0.68 * v))
                    r = rr * math.sin(math.pi * (0.12 + 0.5 * v)) + op * v ** 3 + 0.006 * math.sin(j * 3.1 + i * 2 + k) * v
                    row.append((r * math.sin(ang), 0.004 + hh * v ** 0.85 + 0.005 * math.cos(j * 2.7 + k) * v, r * math.cos(ang)))
                    cr.append(mix("#e3ecc0", c, min(1.0, 0.25 + v * 0.8 + abs(u) * 0.3)))
                grid.append(row)
                col.append(cr)
            g, col = np.array(grid) + np.asarray(at, float), np.array(col)
            skin(p, "blatt", g, col)
            skin(p, "blatt", g[:, ::-1], col[:, ::-1] * 0.8)


def banane(p, l):
    """Hand mit fünf Bananen, liegt mit dem Bauch nach unten."""
    n = 8 if l == 2 else 5
    radius = [0.0055, 0.0125, 0.0165, 0.0175, 0.017, 0.0145, 0.009, 0.0045]
    for k in range(5):
        a = (k - 2) * 0.17
        pts, rr = [], []
        for i in range(n + 1):
            t = i / n
            w = -1.15 + 2.3 * t
            z = 0.095 * math.sin(w)
            side = (k - 2) * 0.028 * (0.3 + 0.7 * math.sin(math.pi * min(1.0, t * 0.8 + 0.12)))
            pts.append((side + z * math.sin(a) * 0.4, 0.018 + 0.075 * (math.cos(w * 0.95) - math.cos(1.15 * 0.95)) + 0.004 * abs(k - 2), z))
            rr.append(float(np.interp(t * 7, range(8), radius)))
        before = len(p.parts.get("fest", []))
        p.tube("lack", pts, rr, mix("#e8bd22", "#f2d248", 0.5 + 0.5 * math.sin(k * 2)), sides=6 if l == 2 else 4)
        for q in p.parts["fest"][before:]:                         # Spitze dunkel, Stiel grünlich
            z = q[0][:, 2:3]
            q[3][:, :3] = np.where(z > 0.080, q[3][:, :3] * (0.35, 0.28, 0.2), np.where(z < -0.072, q[3][:, :3] * (0.72, 0.8, 0.5), q[3][:, :3]))
    p.blob("lack", (0, 0.019, -0.087), (0.024, 0.011, 0.012), "#8a7a2c", seg=8, rings=5)


# ---- Sonstiges
def zeitung(p, l):
    rng = seed("zeitung")
    for k in range(7):
        y = 0.005 + k * 0.0108
        dx, dz, a = rng.uniform(-0.006, 0.006), rng.uniform(-0.005, 0.005), rng.uniform(-2.2, 2.2)
        p.box("papier", (dx, y, dz), (0.31, 0.0102, 0.23), mix("#d9d4c4", "#ece8dc", rng.random()), bevel=0.003, turn=rot(a))
    p.label("w_zeitung", (dx, y + 0.0054, dz), (0.304, 0.2245), turn=rot(a) @ rot(0, -90))


def heft(p, l, cell):
    p.box("papier", (0, 0.145, 0), (0.205, 0.285, 0.004), "#e9e6de", bevel=0.0, n=0)
    p.label(cell, (0, 0.145, 0.0022), (0.207, 0.287))
    if l:
        p.label("w_heft_d" if cell != "w_heft_d" else "w_heft_a", (0, 0.145, -0.0022), (0.207, 0.287), turn=rot(180))


def feuerzeug(p, l):
    p.tint = True
    p.box("plastik", (0, 0.029, 0), (0.024, 0.058, 0.012), "#e2574a", bevel=0.005, n=2)
    p.tint = False
    p.box("chrom", (0, 0.066, 0), (0.022, 0.018, 0.0115), "#c9cdd0", bevel=0.003)
    p.lathe("stahl", [(0, -0.004), (0.0042, -0.004), (0.0042, 0.004), (0, 0.004)], "#6d7074", seg=10, axis="x", center=(0.004, 0.0765, 0))
    p.box("plastik", (-0.007, 0.075, 0), (0.008, 0.004, 0.009), "#b3231f", bevel=0.001)


def kaugummi(p, l):
    p.box("papier", (0, 0.0055, 0), (0.074, 0.011, 0.021), shopkit.SHEET.mean("w_kaugummi"), bevel=0.0015)
    p.label("w_kaugummi", (0, 0.0112, 0), (0.0625, 0.0185), turn=rot(0, -90))
    p.label("w_kaugummi", (0, 0.0055, 0.0107), (0.029, 0.0085))
    if l == 2:
        p.box("alu", (0.0385, 0.0055, 0), (0.006, 0.0085, 0.0175), "#d5d8da", bevel=0.001)


def tabakdose(p, l):
    p.lathe("lack", [(0.047, 0), (0.049, 0.003), (0.049, 0.024)], "#2f4a2b", seg=24)
    p.lathe("lack", [(0.0505, 0.021), (0.0505, 0.036), (0.049, 0.0385), (0.046, 0.0388)], "#d8b45a", seg=24)
    lay, u0, v0, uw, vh = shopkit.SHEET.rect("w_tabak")
    q = np.array([(0, 0.0388, 0)] + [(0.0465 * math.sin(2 * math.pi * k / 24), 0.0388, 0.0465 * math.cos(2 * math.pi * k / 24)) for k in range(24)])
    uv = np.column_stack([u0 + uw * (0.5 + q[:, 0] / 0.094), v0 + vh * (0.5 + q[:, 2] / 0.094)])
    p.add("bild", q, [(0, 1, 0)] * 25, [(0, k + 1, (k + 1) % 24 + 1) for k in range(24)], (1, 1, 1), uv=uv, layer=lay)


def _call(fn, *args, **kw):
    return lambda p, l: fn(p, l, *args, **kw)


NECK_A, NECK_B = ("w_hals_a", 0.0168, 0.205, 0.226, 0.0152), ("w_hals_b", 0.0168, 0.205, 0.226, 0.0152)
GOODS = {
    "flasche_bier_a": _call(bottle, BEER, "#4a230c", "w_bier_a", 0.045, 0.128, 0.0345, neck=NECK_A, cap="kron", capcol="#b3231f", fill=0.196),
    "flasche_bier_b": _call(bottle, BEER, "#1d3a22", "w_bier_b", 0.045, 0.128, 0.0345, neck=NECK_B, cap="kron", capcol="#d8b04a", fill=0.196),
    "flasche_mate": _call(bottle, MATE, "#b9771f", "w_mate", 0.038, 0.124, 0.035, cap="kron", capcol="#f0b92c", fill=0.21),
    "flasche_wasser": _call(bottle, PET, "#cfe4ec", "w_wasser", 0.095, 0.175, 0.0415, cap=(0.0155, 0.016), capcol="#2f7fc4", fill=0.27, clear=True),
    "flasche_limo_a": _call(bottle, LIMO, "#e9d256", "w_limo_a", 0.030, 0.105, 0.0305, cap="kron", capcol="#3f9a4a", fill=0.178),
    "flasche_limo_b": _call(bottle, LIMO, "#a31f33", "w_limo_b", 0.030, 0.105, 0.0305, cap="kron", capcol="#f2ece0", fill=0.178),
    "flasche_wein_rot": _call(wein, "#14100c", "w_wein_rot", "#5e1420", 0.245, None),
    "flasche_wein_weiss": _call(wein, "#7d8a3c", "w_wein_weiss", "#c9a85a", 0.262, 0.252),
    "flasche_schnaps_a": _call(bottle, SCHN_A, "#1f2f16", "w_schnaps_a", 0.022, 0.112, 0.041, cap=(0.0168, 0.024), capcol="#c79a3a", fill=0.17),
    "flasche_schnaps_b": _call(bottle, SCHN_B, "#dde6ea", "w_schnaps_b", 0.055, 0.150, 0.036, cap=(0.0162, 0.026), capcol="#2b4fa3", fill=0.225, clear=True),
    "flasche_schnaps_c": _call(bottle, SCHN_C, "#8e4a14", "w_schnaps_c", 0.014, 0.096, 0.044, cap=(0.0165, 0.022), capcol="#2a170c", fill=0.17),
    "dose_a": _call(can, "w_dose_a"), "dose_b": _call(can, "w_dose_b"), "dose_c": _call(can, "w_dose_c"), "dose_d": _call(can, "w_dose_d"),
    "becher_ayran": _call(becher, "w_ayran", 0.027, 0.036, 0.095, "#fafcfd", "#e6eaec"),
    "joghurt": _call(becher, "w_joghurt", 0.027, 0.034, 0.066, "#fdf7f5", "#e9d9dc"),
    "tetra_milch": _call(tetra, "w_milch", "#2f7fc4"), "tetra_saft": _call(tetra, "w_saft", "#4a7a2f"),
    "chips_a": lambda p, l: chips(p, l, "w_chips_a"), "chips_b": lambda p, l: chips(p, l, "w_chips_b"), "chips_c": lambda p, l: chips(p, l, "w_chips_c"),
    "riegel_a": lambda p, l: riegel(p, l, "w_riegel_a"), "riegel_b": lambda p, l: riegel(p, l, "w_riegel_b"), "riegel_c": lambda p, l: riegel(p, l, "w_riegel_c"),
    "kaugummi": kaugummi,
    "packung_nudeln": _call(beutel, "w_nudeln", 0.15, 0.215, 0.062),
    "packung_muesli": lambda p, l: p.pack_box("w_muesli", (0, 0.135, 0), (0.19, 0.27, 0.062), side="w_muesli_seite" if l else None),
    "packung_suppe": _call(beutel, "w_suppe", 0.135, 0.155, 0.026),
    "packung_keks": _call(beutel, "w_keks", 0.20, 0.09, 0.052),
    "glas_gurken": gurkenglas, "dose_konserve_a": _call(konserve, "w_konserve_a"), "dose_konserve_b": _call(konserve, "w_konserve_b"),
    "eier": eier, "brot_verpackt": brot,
    "apfel": apfel, "orange": orange, "banane": banane, "zitrone": zitrone, "tomate": tomate, "gurke": gurke, "paprika": paprika, "salatkopf": salat, "zwiebel": zwiebel,
    "kaese": _call(folie, "w_kaese", 0.15, 0.115), "wurst_packung": _call(folie, "w_wurst", 0.15, 0.115),
    "tabakdose": tabakdose, "feuerzeug": feuerzeug, "zeitung": zeitung,
    "zeitschrift_a": _call(heft, "w_heft_a"), "zeitschrift_b": _call(heft, "w_heft_b"), "zeitschrift_c": _call(heft, "w_heft_c"), "zeitschrift_d": _call(heft, "w_heft_d"),
}


def chips(p, l, cell):
    pillow(p, cell, 0.20, 0.285, 0.092, *{2: (8, 10), 1: (5, 6), 0: (3, 4)}[l], seam=0.013, back=l == 2, crease=0.0042 if l else 0.001)


def riegel(p, l, cell):
    if l == 2:
        pillow(p, cell, 0.125, 0.04, 0.019, 6, 5, seam=0.004, at=(0, 0.0095, 0.02), turn=rot(0, -90))
    else:
        pillow(p, cell, 0.125, 0.04, 0.018, 2, 4, seam=0.004, at=(0, 0.0095, 0.02), turn=rot(0, -90))


@functools.lru_cache(maxsize=None)
def item(name, lvl):
    p = Shop(name, ao=0.1)
    p.wear = 0.0
    GOODS[name](p, lvl)
    low = min(it[0][:, 1].min() for v in p.parts.values() for it in v)
    if lvl and abs(low) > 0.0004:                                   # steht genau auf y = 0
        for v in p.parts.values():
            for it in v:
                it[0][:, 1] -= low
    return p


# ---- Kästen
def kasten_koerper(p, w, h, d, color, label=None, fine=True):
    """Getränkekasten: Wände mit Griffloch, Rippen und Rand. Farbe kommt beim Platzieren (`tint`)."""
    from shapely.geometry import box as sbox
    p.tint = True
    dark = mix(color, "#000000", 0.3)
    for yaw, ln, off in ((0, w, d / 2), (180, w, d / 2), (90, d - 0.018, w / 2), (-90, d - 0.018, w / 2)):
        hole = rrect(0.11 if ln < 0.35 else 0.13, 0.034, 0.015, c=(0, h - 0.045), q=3 if fine else 1)
        t = rot(yaw)
        p.place(t @ np.array([0, 0, off - 0.008]), t)
        p.plate("plastik", sbox(-ln / 2, 0.0, ln / 2, h).difference(hole), 0, 0.007, color, side=dark)
        p.box("plastik", (0, h - 0.006, 0.0055), (ln, 0.012, 0.011), color, bevel=0.003 if fine else 0, n=1 if fine else 0)
        p.box("plastik", (0, 0.012, 0.0055), (ln, 0.024, 0.011), color, bevel=0.003 if fine else 0, n=1 if fine else 0)
        for x in (-ln / 2 + 0.03, ln / 2 - 0.03):
            p.box("plastik", (x, h * 0.45, 0.009), (0.012, h * 0.7, 0.005), color, bevel=0.002 if fine else 0, n=1 if fine else 0)
    p.place()
    p.box("plastik", (0, 0.012, 0), (w - 0.018, 0.008, d - 0.018), dark, n=0)
    p.tint = False
    if label:
        for yaw in (0, 180):
            t = rot(yaw)
            p.label(label, t @ np.array([0, h * 0.42, d / 2 + 0.0003]), (0.24, 0.096), turn=t)


def _upper(q, y):
    """Nur der obere Teil einer Flasche: Unten im Kasten sieht man nichts."""
    out = Shop("x")
    for m, items in q.parts.items():
        for pos, nrm, tri, col, uv, uv2 in items:
            keep = tri[pos[tri][:, :, 1].max(axis=1) > y]
            if len(keep):
                used, re = np.unique(keep, return_inverse=True)
                out.parts.setdefault(m, []).append((pos[used], nrm[used], re.reshape(-1, 3), col[used], uv[used], uv2[used]))
    return out


def kasten(name, goods, color="#8e2a26", gaps=(), label="w_kasten", lvl=1):
    p = Shop(name, ao=0.15)
    p.wear = 0.67
    w, h, d = 0.40, 0.225, 0.30
    kasten_koerper(p, w, h, d, color, label, lvl > 0)
    p.tint = True
    p.wear = 0.33
    dark = mix(color, "#000000", 0.25)
    for k in range(1, 5):
        p.box("plastik", (-w / 2 + w * k / 5, 0.12, 0), (0.003, 0.16, d - 0.018), dark, n=0)
    for k in range(1, 4):
        p.box("plastik", (0, 0.12, -d / 2 + d * k / 4), (w - 0.018, 0.16, 0.003), dark, n=0)
    p.tint = False
    rng = seed(name)
    for x in range(5):
        for z in range(4):
            if (x, z) not in gaps:
                q = _upper(item(goods[(x * 3 + z) % len(goods)], lvl), 0.15)
                p.include(q, (-0.182 + 0.364 * (x + 0.5) / 5, 0.016, -0.132 + 0.264 * (z + 0.5) / 4), rot(float(rng.uniform(0, 360))))
    p.solid((0, 0.14, 0), (w, 0.28, d))
    return p


def kiste_bier():
    return kasten("kiste_bier", ["flasche_bier_a"])


def steige(p, w=0.5, h=0.11, d=0.32, label=True, fine=True):
    """Holzsteige: Eckpfosten, Latten, Boden mit Spalten. Vorn +z, mit Aufdruck."""
    c = ["#c9a26a", "#d2ad78", "#bd9258", "#dab985"]
    k = 0
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box("kiefer", (sx * (w / 2 - 0.0155), h / 2 + 0.008, sz * (d / 2 - 0.0155)), (0.022, h + 0.016, 0.022), c[k % 4], bevel=0.002 if fine else 0, n=1 if fine else 0)
            k += 1
    for sz in (-1, 1):
        for i, y in enumerate((0.028, h - 0.026)):
            p.box("kiefer", (0, y, sz * (d / 2 - 0.0020)), (w, 0.042, 0.005), c[(k + i) % 4], n=0)
        k += 1
    for sx in (-1, 1):
        for i, y in enumerate((0.028, h - 0.026)):
            p.box("kiefer", (sx * (w / 2 - 0.0020), y, 0), (0.005, 0.042, d - 0.009), c[(k + i) % 4], n=0)
        k += 1
    for i in range(5):
        p.box("kiefer", (0, 0.006, -d / 2 + d * (i + 0.5) / 5), (w - 0.012, 0.005, d / 5 - 0.010), c[i % 4], n=0)
    if label:
        for s in (0, 180):
            t = rot(s)
            p.label("w_steige", t @ np.array([0, h - 0.026, d / 2 + 0.0009]), (0.144, 0.040), turn=t)


def kiste_obst():
    p = Shop("kiste_obst", ao=0.12)
    p.wear = 0.67
    steige(p)
    p.solid((0, 0.06, 0), (0.5, 0.12, 0.32))
    return p


# --------------------------------------------------------------------------------------------------- Bündel fürs Regal
# Name: (Waren, Stück nebeneinander, Abstand, Tiefe je Reihe, Verdrehen in Grad, Lücken vorn, Höhe der zweiten Lage)
ROWS = {
    "reihe_dosen": (["dose_a"], 5, 0.0685, 0.07, 14, (), 0),
    "reihe_dosen_b": (["dose_b"], 5, 0.0685, 0.07, 14, (3,), 0),
    "reihe_dosen_c": (["dose_c", "dose_d"], 5, 0.0685, 0.07, 14, (), 0),
    "reihe_flaschen": (["flasche_bier_a"], 5, 0.0715, 0.073, 16, (), 0),
    "reihe_flaschen_b": (["flasche_bier_b"], 5, 0.0715, 0.073, 16, (1,), 0),
    "reihe_mate": (["flasche_mate"], 5, 0.0725, 0.074, 16, (4,), 0),
    "reihe_limo": (["flasche_limo_a", "flasche_limo_b"], 5, 0.0650, 0.067, 16, (), 0),
    "reihe_wasser": (["flasche_wasser"], 4, 0.0860, 0.088, 10, (), 0),
    "reihe_wein": (["flasche_wein_rot"], 4, 0.0820, 0.080, 8, (), 0),
    "reihe_wein_b": (["flasche_wein_weiss", "flasche_wein_rot"], 4, 0.0820, 0.080, 8, (2,), 0),
    "reihe_schnaps": (["flasche_schnaps_a", "flasche_schnaps_b", "flasche_schnaps_c"], 4, 0.0930, 0.092, 6, (), 0),
    "reihe_schnaps_b": (["flasche_schnaps_c", "flasche_schnaps_a"], 4, 0.0930, 0.092, 6, (1,), 0),
    "reihe_chips": (["chips_a", "chips_b"], 2, 0.200, 0.08, 4, (), 0),
    "reihe_chips_b": (["chips_c", "chips_a"], 2, 0.200, 0.08, 4, (), 0),
    "reihe_packungen": (["packung_nudeln"], 3, 0.150, 0.068, 4, (), 0),
    "reihe_muesli": (["packung_muesli"], 2, 0.194, 0.066, 2, (), 0),
    "reihe_suppe": (["packung_suppe"], 3, 0.138, 0.034, 3, (2,), 0),
    "reihe_keks": (["packung_keks"], 2, 0.205, 0.058, 3, (), 0.086),
    "reihe_glaeser": (["glas_gurken"], 4, 0.0900, 0.09, 8, (), 0),
    "reihe_konserven": (["dose_konserve_a"], 4, 0.0790, 0.08, 12, (), 0.106),
    "reihe_konserven_b": (["dose_konserve_b", "dose_konserve_a"], 4, 0.0790, 0.08, 12, (2,), 0.106),
    "reihe_milch": (["tetra_milch"], 4, 0.0945, 0.068, 2, (), 0),
    "reihe_saft": (["tetra_saft"], 4, 0.0945, 0.068, 2, (1,), 0),
    "reihe_joghurt": (["joghurt"], 5, 0.0720, 0.073, 12, (), 0.067),
    "reihe_ayran": (["becher_ayran"], 5, 0.0775, 0.078, 12, (4,), 0),
    "reihe_kaese": (["kaese"], 3, 0.153, 0.03, 2, (), 0),
    "reihe_wurst": (["wurst_packung"], 3, 0.153, 0.03, 2, (0,), 0),
    "reihe_eier": (["eier"], 2, 0.262, 0.11, 2, (), 0.068),
}


def reihe(name):
    """n Stück nebeneinander und zwei tief, Mitte im Ursprung; hinten vereinfacht."""
    goods, n, step, depth, wobble, gap, stack = ROWS[name]
    p = Shop(name, ao=0.12)
    rng = seed(name)
    for i in range(n):
        key = goods[i * len(goods) // n]
        for row in (0, 1):
            for lay in range(2 if stack else 1):
                if row == 0 and i in gap and (lay == 1 or not stack):
                    continue
                at = ((i - (n - 1) / 2) * step + float(rng.uniform(-0.002, 0.002)), lay * stack, (0.5 - row) * depth + float(rng.uniform(-0.003, 0.003)))
                p.include(item(key, 1 if row == 0 or i in gap else 0), at, rot(float(rng.uniform(-wobble, wobble))))
    return p


def reihe_brot():
    """Brote mit dem Ende nach vorn, zweite Lage versetzt."""
    p = Shop("reihe_brot", ao=0.12)
    rng = seed("reihe_brot")
    for lay, n in ((0, 3), (1, 2)):
        for i in range(n):
            p.include(item("brot_verpackt", 1), ((i - (n - 1) / 2) * 0.122, lay * 0.099, float(rng.uniform(-0.01, 0.01))), rot(-90 + float(rng.uniform(-4, 4))))
    return p


def reihe_riegel():
    """Aufsteller mit drei Fächern Riegel, für Kasse und Theke."""
    p = Shop("reihe_riegel", ao=0.1)
    rng = seed("riegelkiste")
    for k, cell in enumerate(("riegel_a", "riegel_b", "riegel_c")):
        x = (k - 1) * 0.136
        c = shopkit.SHEET.mean("w_" + cell)
        p.box("karton", (x, 0.003, 0), (0.132, 0.006, 0.17), c, n=0)
        for sx in (-1, 1):
            p.box("karton", (x + sx * 0.066, 0.03, 0), (0.002, 0.055, 0.17), c, n=0)
        p.box("karton", (x, 0.018, 0.084), (0.130, 0.034, 0.002), c, n=0)
        p.box("karton", (x, 0.05, -0.084), (0.130, 0.10, 0.002), c, n=0)
        p.label("w_" + cell, (x, 0.018, 0.0855), (0.098, 0.030))
        p.label("w_" + cell, (x, 0.076, -0.0825), (0.120, 0.037))
        for z in range(4):
            for y in range(2 if (k, z) != (1, 3) else 1):
                p.include(item(cell, 1), (x + float(rng.uniform(-0.002, 0.002)), 0.006 + y * 0.0175, -0.060 + z * 0.040), rot(float(rng.uniform(-3, 3))))
    return p


BUILD = [functools.partial(item, n, 2) for n in GOODS] + [kiste_bier, kiste_obst, reihe_brot, reihe_riegel] + [functools.partial(reihe, k) for k in ROWS]
