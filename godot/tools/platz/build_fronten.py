#!/usr/bin/env python3
"""Neue Ladenfronten am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): dieselben Läden, Namen, Maße, Türen und Fenster wie in
data/shop_fronts.bin (tools/shop_fronts.py), aber mit Profilen, Fasen, echten Materialien, Glas und Schildern mit Tiefe.

  python3 godot/tools/platz/build_fronten.py          danach `godot --headless --path godot --import` (nur für die Karte)

  data/platz_fronten.bin              Netze `wand_<i>_<j>` (je Zelle eins) und je Front `glas_<nr>`, `tuer_<nr>`
  data/platz_fronten.json             je Front Schlüssel, Laden, Lage, Maße; dazu die Karte, wo die alten Fronten verschwinden
  assets/platz/strasse/fronten_nr.png Kästchen von 0,25 m: R und G = bis zu zwei Fronten (Nummer + 1), die dort stehen

Ecken: COLOR = Farbe (sRGB) und Leuchten, UV = Lage in Metern, UV2.x = Karte (0 bis 15) + Rauheit * 0,98, UV2.y = Lichtschein der Fenster + 2 * Metall.
Glas: UV = Lage im gerechneten Raumbild (Meter, x von der Mitte, y über dem Boden), UV2.x = Raumart, UV2.y = 0 Fenster mit Auslage, 1 Tür, 2 Fenster ohne echten Raum dahinter.
"""
from __future__ import annotations

import json
import math
import random
import struct
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent), str(HERE)]

import shop_fronts as sf                                     # noqa: E402
from shop_fronts import CELL, DEPTH, DOOR_H, FASCIA, HEAD, SILL, VACANT, WALK, mix, rgb, shade, text      # noqa: E402

from build_shop_rooms import open_rooms                       # noqa: E402

ROOT = HERE.parent.parent
CENTER, REACH = (-3.0, 18.0), 122.0                          # wie PlatzLook (Mitte, Radius + Übergang)
PLAIN = 8                                                    # keine Karte
GRANITE, BRICK, PLASTER = 7, 5, 6
ROOMS = ["baeckerei", "cafe", "restaurant", "kneipe", "imbiss", "kiosk", "drogerie", "apotheke", "mode", "schuhe", "buch", "haushalt", "blumen", "reise",
         "metzger", "dienst"]
ROOM_OF = {"eis": "cafe", "pizzeria": "restaurant", "bar": "kneipe", "shisha": "kneipe", "club": "kneipe", "doener": "imbiss", "nudel": "imbiss",
           "supermarkt": "kiosk", "getraenke": "kiosk", "tee": "metzger", "wein": "metzger", "feinkost": "metzger", "reformhaus": "apotheke",
           "sanitaetshaus": "apotheke", "hoerakustik": "apotheke", "optiker": "apotheke", "kosmetik": "drogerie", "kaufhaus": "mode", "schmuck": "schuhe",
           "sonderposten": "haushalt", "spielwaren": "haushalt", "pfandhaus": "haushalt", "reisebuero": "reise", "handy": "dienst", "bank": "dienst", "foto": "dienst"}
WORDS = {"baeckerei": ["Frisch aus dem Ofen", "Brot · Kuchen · Kaffee"], "cafe": ["Kaffee · Kuchen · Frühstück"], "eis": ["Eis aus eigener Herstellung"],
         "restaurant": ["Mittagstisch 12–15 Uhr", "Warme Küche bis 22 Uhr"], "pizzeria": ["Steinofen", "Pizza auch zum Mitnehmen"], "kneipe": ["Frisch gezapft"],
         "doener": ["Alles auch zum Mitnehmen"], "imbiss": ["Heiß und frisch"], "nudel": ["Hausgemachte Nudeln"], "kiosk": ["Zeitungen · Getränke · Eis"],
         "drogerie": ["Pflege · Duft · Haushalt"], "apotheke": ["Wir beraten Sie gern"], "mode": ["Neue Kollektion"], "schuhe": ["Damen · Herren · Kinder"],
         "buch": ["Wir bestellen über Nacht"], "haushalt": ["Alles fürs Haus"], "blumen": ["Sträuße nach Wunsch"], "metzger": ["Eigene Herstellung"],
         "friseur": ["Ohne Termin"], "handy": ["Reparatur sofort"], "reisebuero": ["Last Minute"], "feinkost": ["Käse · Wein · Antipasti"]}


class Rich(sf.Mesh):
    """Netz mit Material je Ecke. `m.mat = (Karte, Rauheit, Metall)` gilt für alles, was danach dazukommt."""

    def __init__(self, mat=(PLAIN, 0.6, 0)):
        super().__init__()
        self.s, self._mat = [], mat

    def sync(self):
        self.s += [self._mat] * (len(self.v) - len(self.s))

    @property
    def mat(self):
        return self._mat

    @mat.setter
    def mat(self, value):
        self.sync()
        self._mat = value

    def add(self, other, at=(0, 0, 0), yaw=0.0):
        self.sync()
        super().add(other, at, yaw)
        if isinstance(other, Rich):
            other.sync()
            self.s += other.s

    def box(self, c, s, col, yaw=0.0, glow=0.0, spill=0.25, skip="", tilt=0.0, bevel=None):
        """Quader mit gebrochenen, weich schattierten Kanten (Glanzlicht auf der Kante)."""
        b = min(0.006, min(s) * 0.28) if bevel is None else bevel
        if b < 0.0012:
            return super().box(c, s, col, yaw, glow, spill, skip, tilt)
        h = [q / 2 for q in s]
        cy, sy, ct, st = math.cos(yaw), math.sin(yaw), math.cos(tilt), math.sin(tilt)

        def turn(p):
            x, y, z = p
            y, z = y * ct - z * st, y * st + z * ct
            return (x * cy + z * sy, y, -x * sy + z * cy)

        def quad(pts, nrm):
            q = [tuple(a + d for a, d in zip(turn(p), c)) for p in pts]
            self.smooth(q, [turn(n) for n in nrm], col, glow, spill)
        names = {(0, 1): "r", (0, -1): "l", (1, 1): "u", (1, -1): "d", (2, 1): "f", (2, -1): "b"}
        for (ax, sg), name in names.items():
            if name in skip:
                continue
            u, v = (ax + 1) % 3, (ax + 2) % 3
            pts = []
            for a, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                p = [0.0, 0.0, 0.0]
                p[ax], p[u], p[v] = sg * h[ax], a * (h[u] - b), d * (h[v] - b)
                pts.append(p)
            n = [0.0, 0.0, 0.0]
            n[ax] = float(sg)
            quad(pts if sg > 0 else pts[::-1], [n] * 4)
        for a1 in range(3):                                  # zwölf Kanten
            for a2 in range(a1 + 1, 3):
                a3 = 3 - a1 - a2
                for s1 in (-1, 1):
                    for s2 in (-1, 1):
                        if names[(a1, s1)] in skip or names[(a2, s2)] in skip:
                            continue
                        def at(first, end):
                            p = [0.0, 0.0, 0.0]
                            p[a1] = s1 * (h[a1] - (0 if first else b))
                            p[a2] = s2 * (h[a2] - (b if first else 0))
                            p[a3] = end * (h[a3] - b)
                            return p
                        n1, n2 = [0.0] * 3, [0.0] * 3
                        n1[a1], n2[a2] = float(s1), float(s2)
                        pts, nn = [at(True, -1), at(False, -1), at(False, 1), at(True, 1)], [n1, n2, n2, n1]
                        e1, e2 = np.subtract(pts[1], pts[0]), np.subtract(pts[2], pts[0])
                        if np.dot(np.cross(e1, e2), np.add(n1, n2)) < 0:
                            pts, nn = pts[::-1], nn[::-1]
                        quad(pts, nn)


class Glass:
    """Scheiben: Rechtecke in der xy-Ebene der Front."""

    def __init__(self):
        self.v, self.uv, self.kind = [], [], []

    def pane(self, x0, x1, y0, y1, z, room, shift, what=0):
        self.v += [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
        k = -1 if room % 1 else 1                            # gespiegelt
        self.uv += [(k * (x0 + shift), y0 - WALK), (k * (x1 + shift), y0 - WALK), (k * (x1 + shift), y1 - WALK), (k * (x0 + shift), y1 - WALK)]
        self.kind += [(room, float(what))] * 4


ALU, STEEL, RUBBER = (150, 152, 154), (96, 98, 102), (22, 22, 24)


def metal_of(c):
    """Rahmenfarbe -> Material: Lack, helle neutrale Töne gebürstetes Metall."""
    return (PLAIN, 0.38, 0)


def clad(m, x0, x1, y0, y1, z, kind, col, rng, ret=0.0):
    w, h = x1 - x0, y1 - y0
    if w <= 0.01 or h <= 0.01:
        return
    if kind in ("granite", "stone"):
        px, py = (0.62, 0.62) if kind == "stone" else (0.8, 0.95)
        nx, ny, gap = max(1, round(w / px)), max(1, round(h / py)), 0.0035
        m.mat = (PLAIN, 0.95, 0)
        m.poly([(x0, y0, z - 0.02), (x1, y0, z - 0.02), (x1, y1, z - 0.02), (x0, y1, z - 0.02)], shade(col, 0.35))
        m.mat = (GRANITE, 0.22 if kind == "granite" else 0.55, 0)
        for i in range(nx):
            for j in range(ny):
                a, b = x0 + w * i / nx + gap, x0 + w * (i + 1) / nx - gap
                c, d = y0 + h * j / ny + gap, y0 + h * (j + 1) / ny - gap
                m.box(((a + b) / 2, (c + d) / 2, z - 0.015 + rng.uniform(-0.0012, 0.0012)), (b - a, d - c, 0.03), shade(col, rng.uniform(0.93, 1.05)), skip="b", bevel=0.004)
    elif kind == "clinker":
        m.mat = (BRICK, 0.8, 0)
        m.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], col)
    elif kind in ("wood", "planks"):
        m.mat = (PLAIN, 0.42 if kind == "wood" else 0.85, 0)
        m.poly([(x0, y0, z - 0.012), (x1, y0, z - 0.012), (x1, y1, z - 0.012), (x0, y1, z - 0.012)], shade(col, 0.92))
        n = max(1, round(w / 0.85))
        rail = min(0.075, w * 0.2, h * 0.2)
        for a, b, c, d in [(x0, x1, y0, y0 + rail), (x0, x1, y1 - rail, y1)] + [(x0 + w * k / n - (rail / 2 if 0 < k < n else (rail if k == n else 0)),
                                                                               x0 + w * k / n + (rail / 2 if 0 < k < n else (0 if k == n else rail)), y0 + rail, y1 - rail) for k in range(n + 1)]:
            m.box(((a + b) / 2, (c + d) / 2, z), (b - a, d - c, 0.024), col, skip="b", bevel=0.005)
        for k in range(n):                                   # Füllung mit Leiste
            a, b = x0 + w * k / n + rail * 1.15, x0 + w * (k + 1) / n - rail * 1.15
            c, d = y0 + rail * 1.5, y1 - rail * 1.5
            if b - a > 0.05 and d - c > 0.05:
                m.box(((a + b) / 2, (c + d) / 2, z - 0.006), (b - a, d - c, 0.014), shade(col, 1.05), skip="b", bevel=0.006)
    else:
        m.mat = (PLASTER, 0.75 if kind == "plaster" else 0.5, 0)
        m.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], col)


def frame(m, x0, x1, y0, y1, z, t, deep, col):
    """Rahmen aus vier Profilen mit Glasleiste und Gummi."""
    m.mat = metal_of(col)
    for a, b, c, d in ((x0, x1, y0, y0 + t), (x0, x1, y1 - t, y1), (x0, x0 + t, y0 + t, y1 - t), (x1 - t, x1, y0 + t, y1 - t)):
        m.box(((a + b) / 2, (c + d) / 2, z), (b - a, d - c, deep), col, bevel=0.005)
    m.mat = (PLAIN, 0.8, 0)
    g = 0.007
    q0, q1, r0, r1 = x0 + t, x1 - t, y0 + t, y1 - t
    for a, b, c, d in ((q0, q1, r0, r0 + g), (q0, q1, r1 - g, r1), (q0, q0 + g, r0, r1), (q1 - g, q1, r0, r1)):
        m.box(((a + b) / 2, (c + d) / 2, z + 0.004), (b - a, d - c, 0.016), RUBBER, bevel=0.0)


def window(m, gl, f, x0, x1, y0, y1, fr, rng, room, shift, real):
    t, z = 0.055, DEPTH - 0.05
    frame(m, x0, x1, y0, y1, z, t, 0.07, fr)
    m.mat = metal_of(fr)
    n = int((x1 - x0) / 1.9)
    for k in range(1, n + 1):
        m.box((x0 + (x1 - x0) * k / (n + 1), (y0 + y1) / 2, z), (0.045, y1 - y0 - 2 * t, 0.065), fr, skip="ud", bevel=0.005)
    gl.pane(x0 + t, x1 - t, y0 + t, y1 - t, z + 0.002, room, shift, 0 if real else 2)
    m.mat = (PLASTER, 0.7, 0)
    for x, s in ((x0, 1), (x1, -1)):                         # Laibung
        q = [(x, y0, 0.0), (x, y0, DEPTH), (x, y1, DEPTH), (x, y1, 0.0)]
        m.poly(q if s > 0 else q[::-1], shade(fr, 0.8))
    m.poly([(x0, y1, DEPTH), (x1, y1, DEPTH), (x1, y1, 0.0), (x0, y1, 0.0)][::-1], shade(fr, 0.7))
    words = WORDS.get(f["kind"])
    if words and x1 - x0 > 1.5 and rng.random() < 0.6:       # Schrift auf der Scheibe
        m.mat = (PLAIN, 0.5, 0)
        text(m, "sans", rng.choice(words), ((x0 + x1) / 2, y1 - 0.24, z + 0.006), 0.075, (x1 - x0) * 0.8, (236, 234, 226), 0.0, 0.0, 0.03)


def door(m, leaf, gl, f, x, width, fr, rng, room, shift):
    y0, y1 = WALK, DOOR_H + WALK
    x0, x1 = x - width / 2, x + width / 2
    m.mat = (GRANITE, 0.6, 0)
    m.box((x, y0 - 0.004, DEPTH / 2), (width, 0.03, DEPTH), (120, 116, 110), skip="lrdb")
    m.mat = (PLASTER, 0.7, 0)
    for xx, s in ((x0, 1), (x1, -1)):
        q = [(xx, y0, 0.0), (xx, y0, DEPTH), (xx, HEAD, DEPTH), (xx, HEAD, 0.0)]
        m.poly(q if s > 0 else q[::-1], shade(fr, 0.8))
    m.poly([(x0, HEAD, DEPTH), (x1, HEAD, DEPTH), (x1, HEAD, 0.0), (x0, HEAD, 0.0)][::-1], shade(fr, 0.7))
    z = 0.125
    leaves = 2 if width > 1.4 else 1
    for k in range(leaves):
        a, b = x0 + width * k / leaves + 0.004, x0 + width * (k + 1) / leaves - 0.004
        frame(leaf, a, b, y0 + 0.012, y1, z, 0.085, 0.055, fr)
        leaf.mat = (PLAIN, 0.3, 1)
        leaf.box(((a + b) / 2, y0 + 0.17, z + 0.03), (b - a - 0.16, 0.13, 0.004), ALU, skip="b", bevel=0.001)          # Trittblech
        hx = b - 0.045 if k == 0 else a + 0.045
        leaf.tube((hx, y0 + 0.75, z + 0.075), (hx, y0 + 1.45, z + 0.075), 0.013, (176, 178, 182), 10)
        for yy in (0.8, 1.4):
            leaf.tube((hx, y0 + yy, z + 0.02), (hx, y0 + yy, z + 0.075), 0.008, (176, 178, 182), 8, cap=False)
        leaf.box((hx + (-0.0 if k == 0 else 0.0), y0 + 1.02, z + 0.03), (0.03, 0.09, 0.012), ALU, skip="b")                 # Schloss
        gl.pane(a + 0.08, b - 0.08, y0 + 0.09, y1 - 0.08, z + 0.002, room, shift, 1)
        if k == leaves - 1:                                  # Öffnungszeiten
            leaf.mat = (PLAIN, 0.4, 0)
            px, py = a + 0.24, y0 + 1.5
            leaf.box((px, py, z + 0.005), (0.2, 0.27, 0.003), (238, 236, 228), skip="b", bevel=0.0)
            for q, line in enumerate(["ÖFFNUNGSZEITEN", "Mo – Fr   9 – 19", "Sa   10 – 18", "So   geschlossen"]):
                text(leaf, "sans", line, (px, py + 0.09 - q * 0.05, z + 0.0068), 0.017, 0.17, (40, 40, 44), 0.0)
    leaf.mat = metal_of(fr)
    leaf.box((x, y1 + 0.03, z), (width, 0.05, 0.07), fr, skip="lr")
    if HEAD - y1 > 0.14:
        frame(leaf, x0, x1, y1 + 0.055, HEAD, z, 0.045, 0.055, fr)
        gl.pane(x0 + 0.045, x1 - 0.045, y1 + 0.1, HEAD - 0.045, z + 0.002, room, shift, 1)


def panel(m, c, s, col, mat, glow=0.0, spill=0.05, lip=0.0, rim=None):
    """Tafel oder Leuchtkasten: Gehäuse, vorn eine um `lip` zurückgesetzte Fläche in einem Rahmen."""
    x, y, z = c
    w, h, d = s
    m.mat = (PLAIN, 0.42, 1 if rim is None else 0)
    k = rim or ALU
    if lip:
        r = 0.022
        for a, b, p, q in ((x - w / 2, x + w / 2, y - h / 2, y - h / 2 + r), (x - w / 2, x + w / 2, y + h / 2 - r, y + h / 2), (x - w / 2, x - w / 2 + r, y - h / 2 + r, y + h / 2 - r),
                           (x + w / 2 - r, x + w / 2, y - h / 2 + r, y + h / 2 - r)):
            m.box(((a + b) / 2, (p + q) / 2, z), (b - a, q - p, d), k, skip="b", bevel=0.004)
        m.mat = mat
        zz = z + d / 2 - lip
        m.poly([(x - w / 2 + r, y - h / 2 + r, zz), (x + w / 2 - r, y - h / 2 + r, zz), (x + w / 2 - r, y + h / 2 - r, zz), (x - w / 2 + r, y + h / 2 - r, zz)], col, glow, spill)
        return zz
    m.mat = mat
    m.box(c, s, col, glow=glow, skip="b", spill=spill, bevel=0.006)
    return z + d / 2


def spots(m, w, y, z):
    """Auslegerstrahler über der Tafel."""
    n = max(2, int(w / 1.5))
    for k in range(n):
        x = -w / 2 + w * (k + 0.5) / n
        m.mat = (PLAIN, 0.45, 0)
        black = (30, 30, 33)
        m.box((x, y, z + 0.015), (0.07, 0.07, 0.03), black, skip="b")
        pts = [(x, y, z + 0.02), (x, y + 0.06, z + 0.14), (x, y + 0.05, z + 0.3), (x, y - 0.0, z + 0.4)]
        for a, b in zip(pts, pts[1:]):
            m.tube(a, b, 0.009, black, 8, cap=False)
        m.tube((x, y + 0.0, z + 0.42), (x, y - 0.085, z + 0.36), 0.028, black, 12, 0.05, cap=False)
        m.tube((x, y - 0.06, z + 0.378), (x, y - 0.0601, z + 0.3779), 0.044, (255, 236, 200), 12, glow=1.0)


def letters(m, face, txt, centre, cap, max_w, col, depth, glow, spacing=0.0, rough=0.35):
    """Einzelbuchstaben: Zarge dunkel, Fläche leuchtet, auf Abstandhaltern vor der Wand."""
    m.mat = (PLAIN, rough, 0)
    return text(m, face, txt, centre, cap, max_w, col, depth, glow, spacing, [int(v * 0.55) for v in (col[0] if isinstance(col, list) else col)])


def sign(m, f, w, rng):
    base = rgb(f["base"][1])
    kind, bg, fg, face = f["sign"] if f["sign"] else (None, f["base"][1], "#222222", "sans")
    bg, fg = rgb(bg), rgb(fg)
    name = f["name"]
    if kind == "bigband":
        y0, y1 = 2.72, 3.86
        n = max(2, round(w / 0.3))
        m.mat = (PLAIN, 0.45, 0)
        m.box((0, (y0 + y1) / 2, DEPTH + 0.05), (w, y1 - y0, 0.18), bg, skip="b", spill=0.05, bevel=0.01)
        for k in range(1, n):
            m.box((-w / 2 + w * k / n, (y0 + y1) / 2, DEPTH + 0.148), (0.03, y1 - y0 - 0.06, 0.022), shade(bg, 0.82), skip="bud", bevel=0.007)
        tw = letters(m, face, name.split(" ", 1)[-1], (0.45, y0 + 0.62, DEPTH + 0.18), 0.52, w * 0.72, fg, 0.06, 0.95, 0.09)
        sf.ear(m, 0.45 - tw / 2 - 0.5, y0 + 0.6, DEPTH + 0.19, fg)
        m.box((0, y0 - 0.03, DEPTH + 0.1), (w - 0.1, 0.035, 0.05), (255, 230, 180), glow=1.0, skip="b")
        for k in range(max(1, int(w / 2.6))):
            text(m, face, name.split(" ", 1)[0], (-w / 2 + w * (k + 0.5) / max(1, int(w / 2.6)), y0 + 0.13, DEPTH + 0.16), 0.12, 1.6, fg, 0.01, 0.8)
        return y0 - 0.06
    back = f["base"][0] if kind != "letters" else ("plaster" if f["base"][0] in ("plaster", "paint", "stone") else f["base"][0])
    clad(m, -w / 2, w / 2, HEAD, FASCIA, DEPTH, back if back != "granite" else "granite", base if kind != "letters" else bg, rng)
    if kind is None:
        return HEAD
    yc = 3.24
    if kind == "patch":
        z = panel(m, (0, yc, DEPTH + 0.06), (w - 0.04, 0.86, 0.14), bg, (PLAIN, 0.3, 0), 0.3, 0.08, 0.006, shade(bg, 0.8))
        pw = min(w * 0.5, 3.6)
        m.mat = (PLAIN, 0.3, 0)
        m.poly([(w * 0.12 - pw / 2, yc - 0.4, z + 0.003), (w * 0.12 + pw / 2, yc - 0.4, z + 0.003), (w * 0.12 + pw / 2, yc + 0.4, z + 0.003), (w * 0.12 - pw / 2, yc + 0.4, z + 0.003)], fg, 0.55, 0.05)
        text(m, face, name.split(" ", 1)[-1], (w * 0.12, yc, z + 0.003), 0.32, pw - 0.3, (250, 248, 244), 0.006, 0.9)
        text(m, "sans", name.split(" ", 1)[0], (-w * 0.3, yc, z), 0.16, w * 0.3, fg, 0.004, 0.6)
    elif kind == "lightbox":
        z = panel(m, (0, yc, DEPTH + 0.075), (w - 0.16, 0.64, 0.15), bg, (PLAIN, 0.22, 0), 0.55, 0.08, 0.008)
        m.mat = (PLAIN, 0.22, 0)
        text(m, face, name, (0, yc, z), 0.34, w - 0.7, fg, 0.0035, 0.85)
    elif kind == "band":
        z = panel(m, (0, yc, DEPTH + 0.025), (w - 0.16, 0.64, 0.05), bg, (PLAIN, 0.36, 0), 0.0, 0.1, 0.004, mix(bg, fg, 0.25))
        letters(m, face, name, (0, yc, z + 0.012), 0.34, w - 0.7, fg, 0.026, 0.42)
        spots(m, w - 0.3, yc + 0.42, DEPTH)
    elif kind == "rainbow":
        z = panel(m, (0, yc, DEPTH + 0.04), (w - 0.16, 0.72, 0.08), bg, (PLAIN, 0.5, 0), 0.0, 0.05)
        letters(m, face, name.split(" ", 1)[-1].upper(), (0, yc, z + 0.015), 0.36, w - 0.8, sf.RAINBOW, 0.07, 0.95, 0.06)
    elif kind == "letters":
        letters(m, face, name, (0, yc, DEPTH + 0.02), 0.36, w - 0.7, fg, 0.05, 0.6, 0.02)
        m.mat = (PLAIN, 0.5, 0)                              # Kabelkanal unter der Schrift
        m.box((0, yc - 0.27, DEPTH + 0.01), (min(w - 0.8, 0.2 * len(name)), 0.025, 0.02), shade(bg, 0.85), skip="b")
    elif kind == "script":
        letters(m, face, name.split(" ")[-1], (0, yc + 0.02, DEPTH + 0.05), 0.46, w - 1.0, fg, 0.03, 1.0)
        text(m, "sans", " ".join(name.split(" ")[:-1]), (0, yc - 0.36, DEPTH + 0.012), 0.1, w - 1.0, mix(fg, (255, 240, 210), 0.6), 0.01, 0.6)
    return HEAD


def blade(m, f, w, rng):
    s = Rich((PLAIN, 0.3, 0))
    sf.blade(s, f, w, rng)
    m.add(s)


def awning(m, f, w, y_top, rng):
    if not f["awning"]:
        return
    kind, cols = f["awning"]
    cols = [rgb(c) for c in cols]
    a, b = -w / 2 + 0.1, w / 2 - 0.1
    if kind == "canopy":
        out = 0.95
        m.mat = (PLAIN, 0.45, 0)
        m.box((0, y_top - 0.03, DEPTH + out / 2), (b - a, 0.14, out), cols[0], skip="b", spill=0.6, bevel=0.012)
        m.mat = (PLAIN, 0.35, 1)
        m.box((0, y_top - 0.09, DEPTH + out - 0.01), (b - a + 0.01, 0.018, 0.03), ALU)
        for k in range(max(2, int(w / 1.3))):                # Einbaustrahler in der Untersicht
            x = a + (b - a) * (k + 0.5) / max(2, int(w / 1.3))
            m.mat = (PLAIN, 0.4, 0)
            m.tube((x, y_top - 0.099, DEPTH + out * 0.5), (x, y_top - 0.106, DEPTH + out * 0.5), 0.05, (255, 236, 200), 14, glow=0.9)
        return
    out, drop, val = 1.35, 0.5, 0.2
    y1, z0, z1 = y_top - drop, DEPTH, DEPTH + out
    corner = f.get("corner", "")
    a, b = -w / 2 if "l" in corner else a, w / 2 if "r" in corner else b
    ea, eb = a - (out + DEPTH if "l" in corner else 0.0), b + (out + DEPTH if "r" in corner else 0.0)
    m.mat = (PLAIN, 0.42, 0)
    m.box(((a + b) / 2, y_top + 0.03, DEPTH + 0.05), (b - a, 0.12, 0.13), (214, 212, 206), skip="b", bevel=0.02)           # Kasten
    m.mat = (9, 0.9, 0)
    stripes = len(cols) if len(cols) == 3 else max(1, round((b - a) / 0.21)) if len(cols) > 1 else 1
    steps = 6
    parts = max(stripes, round((b - a) / 0.25))
    parts = (parts + stripes - 1) // stripes * stripes

    def cloth(u, v):
        """u quer 0..1, v von der Wand nach vorn 0..1: leicht durchhängend, zwischen den Armen eine flache Welle."""
        xw, xo = a + (b - a) * u, ea + (eb - ea) * u
        sag = 0.045 * math.sin(math.pi * v) + 0.012 * math.sin(math.pi * v) * math.sin(u * (b - a) * 2.1)
        return (xw + (xo - xw) * v, y_top + (y1 - y_top) * v - sag, z0 + 0.08 + (z1 - z0 - 0.08) * v)

    def nrm(u, v):
        e = 0.01
        p, q, r = (np.array(cloth(*t)) for t in ((u, v), (u + e, v), (u, v + e)))
        return tuple(np.cross(r - p, q - p))
    for i in range(parts):
        u0, u1 = i / parts, (i + 1) / parts
        c = cols[(i * stripes // parts) % len(cols)]
        for j in range(steps):
            v0, v1 = j / steps, (j + 1) / steps
            q = [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]
            pts, nn = [cloth(*t) for t in q], [nrm(*t) for t in q]
            m.smooth(pts, nn, c, spill=0.05)
            m.smooth([(x, y - 0.004, z) for x, y, z in pts][::-1], [(-x, -y, -z) for x, y, z in nn][::-1], shade(c, 0.8), spill=0.8)
        # Volant mit Wellen und Bogenkante
        for h in range(2):
            t0, t1 = u0 + (u1 - u0) * h / 2, u0 + (u1 - u0) * (h + 1) / 2
            x0, x1 = ea + (eb - ea) * t0, ea + (eb - ea) * t1

            def hem(x):
                return z1 + 0.012 * math.sin(x * 19.0), y1 - val + 0.022 * abs(math.sin(x * math.pi / 0.25))
            (za, ya), (zb, yb) = hem(x0), hem(x1)
            na, nb = (-0.23 * math.cos(x0 * 19.0), 0.1, 1.0), (-0.23 * math.cos(x1 * 19.0), 0.1, 1.0)
            q = [(x0, ya, za), (x1, yb, zb), (x1, y1, z1), (x0, y1, z1)]
            m.smooth(q, [na, nb, nb, na], shade(c, 0.96))
            m.smooth([(x, y, z - 0.004) for x, y, z in q][::-1], [(-n[0], n[1], -n[2]) for n in (na, nb, nb, na)][::-1], shade(c, 0.75), spill=0.8)
    m.mat = (PLAIN, 0.35, 0)
    m.box(((ea + eb) / 2, y1 + 0.005, z1 - 0.02), (eb - ea, 0.05, 0.045), (206, 206, 204), bevel=0.01)
    for x in ([a + 0.3, b - 0.3] if b - a < 5 else [a + 0.3, (a + b) / 2, b - 0.3]):
        k = (x + 0.42 if x < (a + b) / 2 + 0.01 else x - 0.42, y_top - 0.32, DEPTH + 0.62)
        m.tube((x, y_top - 0.14, z0), k, 0.018, (190, 191, 192), 8)
        m.tube(k, (x, y1 - 0.03, z1 - 0.05), 0.015, (190, 191, 192), 8)
        m.ball(k, (0.026, 0.026, 0.026), (170, 171, 173), 8, 4)
    dark = 0.299 * cols[0][0] + 0.587 * cols[0][1] + 0.114 * cols[0][2] < 140
    if w > 3.2:
        m.mat = (9, 0.9, 0)
        text(m, "sans" if f["sign"] else "round", f["name"], (0, y1 - val / 2 + 0.01, z1 + 0.014), 0.08, (b - a) * (0.9 if stripes == 1 else 0.5), (240, 236, 226) if dark else (50, 46, 42), 0.0, 0.05)


def extras(m, f, w, spans, dx, dw, col, rng):
    """Kleinkram, der an jeder echten Ladenfront hängt: Alarmkasten, Kabel, Klingeln, Lüftung, Aufkleber."""
    z = DEPTH
    m.mat = (PLAIN, 0.45, 0)
    side = -1 if dx > 0 else 1
    x = side * (w / 2 - 0.2)
    y = FASCIA - 0.2
    if rng.random() < 0.7:                                   # Alarmanlage mit Blitzleuchte
        m.box((x, y, z + 0.035), (0.2, 0.24, 0.07), (226, 224, 216), skip="b", bevel=0.012)
        m.tube((x, y - 0.12, z + 0.035), (x, y - 0.17, z + 0.035), 0.03, (190, 70, 30), 10, glow=0.08)
    if rng.random() < 0.8:                                   # Kabel am Rand herunter, mit Schellen
        xc = x + side * 0.1
        m.tube((xc, SILL + 0.3, z + 0.008), (xc, FASCIA, z + 0.008), 0.007, (60, 60, 62), 6, cap=False)
        for k in range(4):
            m.box((xc, SILL + 0.5 + k * 0.75, z + 0.009), (0.035, 0.014, 0.016), (130, 130, 128), skip="b", bevel=0.0)
        m.box((xc, SILL + 0.27, z + 0.02), (0.075, 0.09, 0.04), (170, 170, 166), skip="b")
    if rng.random() < 0.6 and spans:                         # Lüftungsgitter im Sockel
        a, b = rng.choice(spans)
        xg = rng.uniform(a + 0.3, b - 0.3)
        m.mat = (PLAIN, 0.4, 1)
        m.box((xg, 0.34, z + 0.012), (0.3, 0.16, 0.012), (120, 122, 124), skip="b")
        for k in range(5):
            m.box((xg, 0.29 + k * 0.025, z + 0.02), (0.26, 0.008, 0.012), (80, 82, 84), skip="b", bevel=0.0)
    if dw:                                                   # Klingel und Aufkleber neben der Tür
        xs = dx + (dw / 2 + 0.09) * (1 if dx < w / 2 - dw / 2 - 0.25 else -1)
        m.mat = (PLAIN, 0.3, 1)
        m.box((xs, WALK + 1.2, z + 0.006), (0.07, 0.11, 0.012), ALU, skip="b")
        m.mat = (PLAIN, 0.5, 0)
        for k in range(rng.randint(2, 5)):
            c = rng.choice(sf.POP)
            sx, sy = rng.uniform(0.04, 0.09), rng.uniform(0.04, 0.07)
            px, py = xs + rng.uniform(-0.05, 0.05), WALK + rng.uniform(0.7, 1.9)
            m.box((px, py, z + 0.0015), (sx, sy, 0.002), c, skip="b", bevel=0.0)
            m.box((px, py + sy * 0.12, z + 0.003), (sx * 0.7, sy * 0.2, 0.001), (240, 238, 230), skip="b", bevel=0.0)


def front(f, w, door_x, opened=()):
    rng = random.Random("platz|" + f["key"])
    m, leaf, gl = Rich(), Rich(), Glass()
    w, _, dx, dw, spans = sf.layout(f, w, door_x)
    kind, col = f["base"][0], rgb(f["base"][1])
    fr = rgb(f["frame"])
    room = ROOMS.index(ROOM_OF.get(f["kind"], f["kind"] if f["kind"] in ROOMS else "dienst"))
    edges = sorted([(dx - dw / 2, dx + dw / 2), *spans] if dw else spans)
    prev = -w / 2
    for a, b in [*edges, (w / 2, w / 2)]:
        clad(m, prev, a, SILL + 0.0, HEAD, DEPTH, kind, col, rng)
        prev = b
    low = shade(col, 0.72) if kind in ("plaster", "paint") else col
    base_kind = "granite" if kind in ("plaster", "paint", "granite") else kind                       # Sockel: Stein gegen Spritzwasser
    prev = -w / 2
    for a, b in ([(dx - dw / 2, dx + dw / 2), (w / 2, w / 2)] if dw else [(w / 2, w / 2)]):
        clad(m, prev, a, 0.0, SILL, DEPTH + 0.012, base_kind, low, rng)
        prev = b
    spans, shifts = [tuple(q) for q in spans], []
    for a, b in spans:
        m.mat = (GRANITE, 0.4, 0)
        m.box(((a + b) / 2, SILL + 0.012, DEPTH + 0.0), (b - a + 0.05, 0.036, 0.13), (150, 146, 140), skip="b", bevel=0.005)
        free = max(0.0, 2.2 - (b - a) / 2)                   # abwechselnd linker und rechter Teil
        shift = -(a + b) / 2 + free * rng.uniform(0.45, 1.0) * (1 if len(shifts) % 2 else -1)
        shifts.append(shift)
        window(m, gl, f, a, b, SILL + 0.03, HEAD, fr, rng, room + 0.5 * (spans.index((a, b)) % 2 if (a, b) in spans else 0), shift, any(p - 0.05 < (a + b) / 2 - dx < q + 0.05 for p, q in opened))
    if dw:
        door(m, leaf, gl, f, dx, dw, fr, rng, room, rng.uniform(-1.2, 1.2) - dx)
    side = shade(col, 0.9)
    m.mat = (PLASTER, 0.75, 0)
    for s in (-1, 1):
        q = [(s * w / 2, 0, 0), (s * w / 2, 0, DEPTH), (s * w / 2, FASCIA, DEPTH), (s * w / 2, FASCIA, 0)]
        m.poly(q if s < 0 else q[::-1], side)
    y_top = sign(m, f, w, rng)
    trng = random.Random("graffiti|" + f["key"])
    m.mat = (PLAIN, 0.55, 0)
    for _ in range(max(0, int(f["tags"]) - 1)):
        a, b = trng.choice(spans) if spans else (-w / 2, w / 2)
        sf.tag(m, trng.uniform(a + 0.3, b - 0.3), trng.uniform(0.26, 0.36), DEPTH + 0.02, (b - a) * 0.5, trng.uniform(0.16, 0.26), trng)
    if f["kind"] == VACANT or f["shutter"][2] == "half" and spans:
        m2 = Rich((PLAIN, 0.4, 0))
        if f["kind"] == VACANT:
            m2.add(sf.gate({**f, "tags": max(2, f["tags"])}, w, dx))
        else:
            a, b = max(spans, key=lambda q: q[1] - q[0])
            sf.gate_bay(m2, a, b, SILL + 0.03, HEAD, f["shutter"][0], rgb(f["shutter"][1]), trng, 2)
        m.add(m2)
    if "hedge" in f["goods"]:
        h = Rich()
        h.box((0, FASCIA + 0.02, DEPTH + 0.25), (w, 0.1, 0.62), shade(col, 0.8))
        for k in range(max(2, int(w / 0.9))):
            x = -w / 2 + w * (k + 0.5) / max(2, int(w / 0.9))
            h.box((x, FASCIA + 0.18, DEPTH + 0.3), (0.34, 0.24, 0.34), (58, 60, 62), skip="d", bevel=0.015)
            h.ball((x, FASCIA + 0.62, DEPTH + 0.3), (0.24, 0.36, 0.24), (52, 92, 44), 12, 8)
        m.add(h)
    m.mat = (PLAIN, 0.4, 1)                                  # Abdeckblech
    if y_top == HEAD:
        m.box((0, FASCIA + 0.025, DEPTH / 2 + 0.03), (w, 0.03, DEPTH + 0.1), (128, 130, 132), skip="b")
        m.box((0, FASCIA + 0.0, DEPTH + 0.078), (w, 0.05, 0.006), (128, 130, 132), skip="b", bevel=0.0)
    else:
        m.box((0, 3.89, DEPTH / 2 + 0.05), (w, 0.04, 0.42), (90, 92, 94), skip="b")
    awning(m, f, w, y_top, rng)
    blade(m, f, w, rng)
    extras(m, f, w, spans, dx, dw, col, rng)
    m.sync()
    leaf.sync()
    return m, leaf, gl


def pack_mesh(m):
    """Rich -> Lage, Normale, UV (Meter), UV2, Farbe, Dreiecke; alles noch in Laden-Koordinaten."""
    v = np.asarray(m.v, np.float32)
    f = np.asarray(m.i, np.int64).reshape(-1, 3)
    e, c, s = np.asarray(m.e, np.float32), np.asarray(m.c, np.float32), np.asarray(m.s, np.float32)
    t = v[f]
    fn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    good = np.linalg.norm(fn, axis=1) > 1e-10
    f, fn = f[good], fn[good]
    n = (e[:, :3] - 128) / 127
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    ax = np.zeros(len(v), int)
    ax[f.ravel()] = np.repeat(np.argmax(np.abs(fn) + np.array([0, 0, 1e-9]), axis=1), 3)
    uv = np.where((ax == 0)[:, None], v[:, [2, 1]], np.where((ax == 1)[:, None], v[:, [0, 2]], v[:, [0, 1]])) * np.array([1, -1])
    uv2 = np.column_stack([s[:, 0] + np.clip(s[:, 1], 0, 1) * 0.98, np.clip(c[:, 3] / 255, 0, 1) + 2 * s[:, 2]])
    col = np.column_stack([c[:, :3], e[:, 3]]).clip(0, 255).astype(np.uint8)
    return v, n, uv.astype(np.float32), uv2.astype(np.float32), col, f


class Pack:
    """Eigene, gepresste Datei: Länge und Kopf (JSON), danach ein Brotli-Block. Alle Werte gerundet und nach Bytes sortiert wäre kleiner, kostete
    aber beim Laden Rechenzeit; gerundete Kommazahlen genügen."""

    def __init__(self):
        self.nodes, self.body = [], bytearray()

    def node(self, name, parts, mat, at):
        v, n, uv, uv2, col, f = parts
        key = np.column_stack([np.round(v * 2048) / 2048, np.round(n * 64) / 64, np.round(uv * 512) / 512, np.round(uv2 * 256) / 256]).astype(np.float32) + 0.0
        c = col if col is not None else np.zeros((len(v), 4), np.uint8)
        both = np.column_stack([key.view(np.uint32), np.ascontiguousarray(c).view(np.uint32)])
        _, first, back = np.unique(both, axis=0, return_index=True, return_inverse=True)       # gleiche Ecken nur einmal
        order = np.argsort(first)
        rank = np.empty(len(first), np.int64)
        rank[order] = np.arange(len(first))
        key, c, f = key[first[order]], c[first[order]], rank[back.reshape(-1)][f]
        self.nodes.append({"name": name, "at": [round(float(q), 4) for q in at], "von": len(self.body), "n": len(key), "i": int(f.size), "glas": mat})
        for a in (key[:, 0:3], key[:, 3:6], key[:, 6:8], key[:, 8:10], c, f[:, ::-1].reshape(-1).astype(np.int32)):      # Godot: im Uhrzeigersinn
            self.body += np.ascontiguousarray(a).tobytes()

    def write(self, path):
        import brotli
        data = brotli.compress(bytes(self.body), quality=9, lgwin=24)
        head = json.dumps({"roh": len(self.body), "netze": self.nodes}, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        path.write_bytes(struct.pack("<I", len(head)) + head + data)


def turned(parts, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    r = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    v, n, *rest = parts
    return (v @ r.T, n @ r.T, *rest)


def main():
    placement = json.loads((sf.DATA / "placement.json").read_text())
    specs = {f["key"]: f for f in sf.load_fronts()}
    rooms = open_rooms()
    out, cells, info, tris = Pack(), {}, [], [0, 0]
    size, step = 1024, 0.25
    x0, z0 = CENTER[0] - size * step / 2, CENTER[1] - size * step / 2
    index = np.zeros((size, size, 3), np.uint8)
    gx, gz = np.meshgrid(x0 + (np.arange(size) + 0.5) * step, z0 + (np.arange(size) + 0.5) * step)
    for s in placement["shop_slots"]:
        x, z = s["c"][0], -s["c"][1]
        if math.hypot(x - CENTER[0], z - CENTER[1]) > REACH:
            continue
        f = {**specs[s["key"]], "corner": s["corner"], "nodoor": s["side"]}
        if s["side"]:                                        # wie shop_city.py
            f = {**f, "blade": None, "goods": [g for g in f["goods"] if g in ("fruit", "crates", "flowers")]}
        nr, w, yaw = len(info), s["w"], s["yaw"]
        m, leaf, gl = front(f, w, None if s["side"] else s["door_x"],
                            [] if s["side"] or s["key"] not in rooms else [[q - rooms[s["key"]]["door_x"] for q in span] for span in rooms[s["key"]]["spans"]])
        body = turned(pack_mesh(m), yaw)
        tris[0] += len(body[5])
        cell = (math.floor(x / CELL), math.floor(z / CELL))
        cells.setdefault(cell, []).append((body, x, z))
        if leaf.n:
            door_part = turned(pack_mesh(leaf), yaw)
            tris[0] += len(door_part[5])
            out.node(f"tuer_{nr}", door_part, 0, (x, 0, z))
        v = np.asarray(gl.v, np.float32)
        k = np.arange(0, len(v), 4)
        faces = np.vstack([np.column_stack([k, k + 1, k + 2]), np.column_stack([k, k + 2, k + 3])])
        n = np.tile(np.array([0, 0, 1], np.float32), (len(v), 1))
        out.node(f"glas_{nr}", turned((v, n, np.asarray(gl.uv, np.float32), np.asarray(gl.kind, np.float32), None, faces), yaw), 1, (x, 0, z))
        info.append({"key": s["key"] + (("-seite-" + s["corner"] + ("2" if s.get("turn") == 2 else "")) if s["side"] else ""), "shop": s["key"], "kind": f["kind"],
                     "x": round(x, 3), "z": round(z, 3), "yaw": round(yaw, 5), "w": round(w, 3), "corner": s["corner"], "schirm": bool(f["umbrella"])})
        # Karte: zu welcher Front ein Punkt gehört (die alten Ecken dort verschwinden, shaders/shop_front.gdshader)
        c, q = math.cos(yaw), math.sin(yaw)
        lx, lz = (gx - x) * c - (gz - z) * q, (gx - x) * q + (gz - z) * c
        more = 1.7 if s["corner"] else 0.1
        hit = (np.abs(lx) < w / 2 + more + step) & (lz > -0.1 - step) & (lz < 1.75 + step)
        for ch in range(3):
            free = hit & (index[..., ch] == 0)
            index[..., ch][free] = nr + 1
            hit &= ~free
        if hit.any():
            print("mehr als drei Fronten auf einem Kästchen:", s["key"], int(hit.sum()))
    for (i, j), parts in sorted(cells.items()):
        cx, cz = (i + 0.5) * CELL, (j + 0.5) * CELL
        at, cat = 0, [[] for _ in range(6)]
        for (v, n, uv, uv2, col, f), x, z in parts:
            for lst, a in zip(cat, (v + np.array([x - cx, 0, z - cz]), n, uv, uv2, col, f + at)):
                lst.append(a)
            at += len(v)
        out.node(f"wand_{i}_{j}", [np.concatenate(q) for q in cat], 0, (cx, 0, cz))
    path = ROOT / "assets" / "platz" / "strasse"
    out.write(ROOT / "data" / "platz_fronten.bin")
    from PIL import Image
    Image.fromarray(index).save(path / "fronten_nr.png", optimize=True)
    (ROOT / "data" / "platz_fronten.json").write_text(json.dumps({"karte": [x0, z0, size * step], "fronten": info}, ensure_ascii=False, separators=(",", ":")))
    print(f"{len(info)} Fronten, {tris[0]} Dreiecke, {len(cells)} Zellen, {(ROOT / 'data' / 'platz_fronten.bin').stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
