#!/usr/bin/env python3
"""Ladenfronten als Geometrie (Auftrag 56): Sockel und Pfeiler, Schaufenster mit Auslage dahinter, Tür, Schild mit echten Buchstaben,
Ausleger, Markise, Schirme und Tische, Waren vor dem Laden. Low Poly, Farbe je Fläche, alles in einem Netz und mit einem Material
(scripts/shops/shop_fronts.gd, shaders/shop_front.gdshader), nachts leuchten Schild und Schaufenster.

Eingabe: data/shop_fronts.json (Aussehen je Laden, siehe front_specs.py). Die Form hängt nur an Breite und Beschreibung, nicht an der Karte:
`front(f)` baut in Laden-Koordinaten (x längs der Wand, von außen gesehen nach rechts, y hoch, z aus der Wand heraus, Ursprung Mitte der
Front am Boden). `write(path, placed)` legt Fronten nach Lage in Zellen zusammen (Teil 2: Aufruf aus build_world.py).

  python3 godot/tools/shop_fronts.py            schreibt die Musterzeile data/shop_fronts_demo.bin (alle Läden am Platz nebeneinander),
                                                 ansehen mit tools/shot_front.gd, prüfen mit tools/check_fronts.gd

Dateiform: 4 Byte Länge, JSON-Kopf {"cells": [{"x", "z", "near": Netz, "far": Netz, "solid"}], "items": [{…, "gate": Netz, "goods": Netz}]},
dann die Netze, jedes für sich mit Brotli gepackt. Netz = {"n" Ecken, "q" Vierecke, "i" übrige Indizes, "box": [x, y, z, sx, sy, sz], "at", "len"}.
Der Inhalt ist genau das, was Godot als Puffer an die Grafikkarte gibt (kein Umrechnen je Ecke beim Laden): Lage als 4 × uint16 im Kasten
`box`, dann je Ecke 8 Byte Farbe (rgba8, sRGB, a = Lichtschein vom Fenster) und Zusatz (rgba8: Normale, Eigenleuchten), dann die Indizes (uint16)
der Flächen, die keine Vierecke sind. Die Vierecke stehen vorn, ihre Indizes sind immer gleich und kommen aus dem Spiel. „far“ ist die ferne Stufe
(rund 20 Flächen je Laden). „gate“ ist das heruntergelassene Rollgitter des Ladens, „goods“ die Auslage vor der Tür, beide in
Laden-Koordinaten: Das Spiel zeigt das eine, solange zu ist, das andere, solange offen ist.
"""
from __future__ import annotations

import json
import math
import random
import struct
from functools import lru_cache
from pathlib import Path

import brotli
import mapbox_earcut
import numpy as np
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from shapely import set_precision
from shapely.geometry import MultiPolygon, Polygon

HERE = Path(__file__).resolve().parent
DATA = HERE.parent / "data"
CELL = 48.0

# --- Maße (m) ---
DEPTH = 0.24          # so weit steht die Front vor der Hauswand (dahinter liegt die Auslage im Schaufenster)
BACK = 0.03           # Rückwand des Schaufensters
SILL = 0.55           # Oberkante des Sockels
HEAD = 2.78           # Oberkante der Schaufenster
FASCIA = 3.72         # Oberkante der Ladenzone (Erdgeschoss 3,9 m)
WALK = 0.14           # Oberkante Gehweg
DOOR_W, DOOR_H = 1.16, 2.42
WIDE_DOOR = {"supermarkt", "drogerie", "kaufhaus", "haushalt", "bank", "baeckerei"}
VACANT = "leer"        # Art eines leer stehenden Ladens (kein Eingang, Gitter immer unten)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def shade(c, k):
    return tuple(max(0, min(255, int(round(v * k)))) for v in c)


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


class Mesh:
    """Dreiecke mit Farbe, Lichtschein (spill) und Eigenleuchten (glow)."""

    def __init__(self):
        self.v, self.c, self.e, self.i, self.n = [], [], [], [], 0
        self.solid = []                    # Kästen mit Kollision: [x, y, z, sx, sy, sz, yaw]

    def poly(self, pts, col, glow=0.0, spill=0.25):
        a, b, c = (np.asarray(p, float) for p in pts[:3])
        nn = np.cross(b - a, c - a)
        ln = np.linalg.norm(nn)
        if ln < 1e-9:
            return
        nn = nn / ln
        col = (*col, int(spill * 255))
        ex = (*(int(round(k * 127 + 128)) for k in nn), int(min(glow, 1.0) * 255))
        for p in pts:
            self.v.append(tuple(p))
            self.c.append(col)
            self.e.append(ex)
        for k in range(1, len(pts) - 1):
            self.i += [self.n, self.n + k, self.n + k + 1]
        self.n += len(pts)

    def box(self, c, s, col, yaw=0.0, glow=0.0, spill=0.25, skip="", tilt=0.0):
        """Quader (Mitte, Maße). skip: Buchstaben der Seiten, die fehlen (l r u d f b). tilt: Neigung um x."""
        hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
        cy, sy, ct, st = math.cos(yaw), math.sin(yaw), math.cos(tilt), math.sin(tilt)

        def p(x, y, z):
            y, z = y * ct - z * st, y * st + z * ct
            return (c[0] + x * cy + z * sy, c[1] + y, c[2] - x * sy + z * cy)
        f = {"f": [(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)], "b": [(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)],
             "r": [(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)], "l": [(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)],
             "u": [(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)], "d": [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)]}
        for k, q in f.items():
            if k not in skip:
                self.poly([p(*v) for v in q], col, glow, spill)

    def tube(self, a, b, r, col, sides=5, r2=None, glow=0.0, spill=0.25, cap=True):
        a, b = np.asarray(a, float), np.asarray(b, float)
        ax = (b - a) / np.linalg.norm(b - a)
        ref = np.array([0, 1, 0]) if abs(ax[1]) < 0.9 else np.array([1, 0, 0])
        u = np.cross(ax, ref)
        u /= np.linalg.norm(u)
        w = np.cross(ax, u)
        r2 = r if r2 is None else r2
        ring = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
        lo = [a + r * (cc * u + s * w) for cc, s in ring]
        hi = [b + r2 * (cc * u + s * w) for cc, s in ring]
        for k in range(sides):
            j = (k + 1) % sides
            self.poly([lo[k], lo[j], hi[j], hi[k]] if r2 > 1e-4 else [lo[k], lo[j], b], col, glow, spill)
        if cap and r2 > 1e-4:
            self.poly(hi, col, glow, spill)

    def add(self, other, at=(0, 0, 0), yaw=0.0):
        cy, sy = math.cos(yaw), math.sin(yaw)

        def rot(x, z):
            return x * cy + z * sy, -x * sy + z * cy
        for x, y, z in other.v:
            rx, rz = rot(x, z)
            self.v.append((rx + at[0], y + at[1], rz + at[2]))
        self.c += other.c
        for nx, ny, nz, g in other.e:
            rx, rz = rot((nx - 128) / 127, (nz - 128) / 127)
            self.e.append((int(round(rx * 127 + 128)), ny, int(round(rz * 127 + 128)), g))
        self.i += [k + self.n for k in other.i]
        self.n += other.n
        for x, y, z, a, b, c, w in other.solid:
            rx, rz = rot(x, z)
            self.solid.append([rx + at[0], y + at[1], rz + at[2], a, b, c, w + yaw])


# --- Schrift ---------------------------------------------------------------------------------------------------------

@lru_cache(None)
def font(name):
    f = TTFont(HERE / "sign_fonts" / f"{name}.woff2")
    cap = getattr(f["OS/2"], "sCapHeight", 0) or 700
    return f, f.getBestCmap(), f.getGlyphSet(), cap / f["head"].unitsPerEm, f["head"].unitsPerEm


@lru_cache(None)
def glyph(name, ch):
    """(Fläche als shapely-Polygon in Geviert, Vorschub). Kurven werden in wenige Stücke zerlegt (Low Poly)."""
    f, cmap, glyphs, _, em = font(name)
    g = cmap.get(ord(ch))
    if g is None:
        return None, 0.3
    pen = DecomposingRecordingPen(glyphs)
    glyphs[g].draw(pen)
    rings, cur = [], []
    for op, args in pen.value:
        if op == "moveTo":
            cur = [args[0]]
        elif op == "lineTo":
            cur.append(args[0])
        elif op == "qCurveTo":
            pts = list(args)
            p0 = cur[-1]
            for k in range(len(pts) - 1):
                c = pts[k]
                e = pts[k + 1] if k == len(pts) - 2 else ((c[0] + pts[k + 1][0]) / 2, (c[1] + pts[k + 1][1]) / 2)
                for t in (0.5, 1.0):
                    cur.append(tuple((1 - t) ** 2 * p0[i] + 2 * t * (1 - t) * c[i] + t * t * e[i] for i in (0, 1)))
                p0 = e
        elif op == "curveTo":
            p0, (a, b, e) = cur[-1], args
            for t in (1 / 3, 2 / 3, 1.0):
                cur.append(tuple((1 - t) ** 3 * p0[i] + 3 * t * (1 - t) ** 2 * a[i] + 3 * t * t * (1 - t) * b[i] + t ** 3 * e[i] for i in (0, 1)))
        elif op in ("closePath", "endPath"):
            if len(cur) >= 3:
                rings.append(cur)
            cur = []
    solid = Polygon()
    # Außenringe und Löcher unterscheiden sich in der Umlaufrichtung (die größte Fläche ist außen)
    area = lambda r: sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r))) / 2  # noqa: E731
    rings.sort(key=lambda r: -abs(area(r)))
    if rings:
        sign = area(rings[0]) > 0
        for r in rings:
            p = Polygon(r).buffer(0)
            solid = solid.union(p) if (area(r) > 0) == sign else solid.difference(p)
    solid = solid.simplify(em * 0.009)
    solid = Polygon() if solid.is_empty else set_precision(solid, 0.5)
    parts = [p for p in (solid.geoms if isinstance(solid, MultiPolygon) or hasattr(solid, "geoms") else [solid]) if isinstance(p, Polygon) and p.area > em * em * 1e-4]
    return [([(x / em, y / em) for x, y in p.exterior.coords[:-1]], [[(x / em, y / em) for x, y in h.coords[:-1]] for h in p.interiors]) for p in parts], \
        glyphs[g].width / em


def text_width(name, text, spacing=0.0):
    return sum(glyph(name, c)[1] + spacing for c in text) - spacing


def text(m, name, txt, centre, cap_h, max_w, col, depth=0.02, glow=0.0, spacing=0.0, side=None, spill=0.1):
    """Schrift in der xy-Ebene, Mitte bei `centre` (z = Rückseite). `col` eine Farbe oder Liste (Farbe je Buchstabe). Gibt die Breite zurück."""
    _, _, _, cap, _ = font(name)
    size = cap_h / cap
    w = text_width(name, txt, spacing) * size
    if w > max_w:
        size *= max_w / w
        w = max_w
    x = centre[0] - w / 2
    y0 = centre[1] - cap * size / 2
    k = 0
    for ch in txt:
        parts, adv = glyph(name, ch)
        c = col[k % len(col)] if isinstance(col, list) else col
        k += ch != " "
        for outer, holes in parts or []:
            pts = np.array([p for r in [outer, *holes] for p in r], np.float64)
            ends = np.cumsum([len(r) for r in [outer, *holes]]).astype(np.uint32)
            idx = mapbox_earcut.triangulate_float64(pts, ends).reshape(-1, 3)
            q = [(x + px * size, y0 + py * size) for px, py in pts]
            z1 = centre[2] + depth
            base = m.n
            m.v += [(px, py, z1) for px, py in q]
            m.c += [(*c, int(spill * 255))] * len(q)
            m.e += [(128, 128, 255, int(min(glow, 1) * 255))] * len(q)
            for t in idx:
                a, b, d = (q[i] for i in t)
                ccw = (b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0]) > 0
                m.i += [base + int(i) for i in (t if ccw else t[::-1])]
            m.n += len(q)
            if side:          # Seiten der Einzelbuchstaben
                start = 0
                for ri, r in enumerate([outer, *holes]):
                    ring = q[start:start + len(r)]
                    start += len(r)
                    ar = sum(ring[i][0] * ring[(i + 1) % len(ring)][1] - ring[(i + 1) % len(ring)][0] * ring[i][1] for i in range(len(ring)))
                    if (ar > 0) == (ri > 0):
                        ring = ring[::-1]
                    for i in range(len(ring)):
                        a, b = ring[i], ring[(i + 1) % len(ring)]
                        m.poly([(a[0], a[1], centre[2]), (b[0], b[1], centre[2]), (b[0], b[1], z1), (a[0], a[1], z1)], side, glow * 0.5, spill)
        x += (adv + spacing) * size
    return w


# --- Bauteile --------------------------------------------------------------------------------------------------------

def clad(m, x0, x1, y0, y1, z, kind, col, rng, ret=0.0):
    """Verkleidete Fläche nach vorn: Platten (Granit, Stein), Klinkerschichten, Holzkassetten oder glatt. ret: Tiefe der seitlichen Laibung."""
    w, h = x1 - x0, y1 - y0
    if w <= 0.01 or h <= 0.01:
        return
    if kind in ("granite", "stone"):
        px, py = (0.62, 0.62) if kind == "stone" else (0.8, 0.95)
        nx, ny = max(1, round(w / px)), max(1, round(h / py))
        gap, base = 0.008, shade(col, 0.62)
        m.poly([(x0, y0, z - 0.012), (x1, y0, z - 0.012), (x1, y1, z - 0.012), (x0, y1, z - 0.012)], base)
        for i in range(nx):
            for j in range(ny):
                a, b = x0 + w * i / nx + gap, x0 + w * (i + 1) / nx - gap
                c, d = y0 + h * j / ny + gap, y0 + h * (j + 1) / ny - gap
                m.poly([(a, c, z), (b, c, z), (b, d, z), (a, d, z)], shade(col, rng.uniform(0.9, 1.08)))
    elif kind == "clinker":
        m.poly([(x0, y0, z - 0.006), (x1, y0, z - 0.006), (x1, y1, z - 0.006), (x0, y1, z - 0.006)], mix(col, (150, 140, 130), 0.55))
        rows = max(1, round(h / 0.125))
        for j in range(rows):
            y, x = y0 + h * j / rows, x0 - (0.21 if j % 2 else 0.0)
            while x < x1 - 0.02:
                a, b = max(x, x0) + 0.006, min(x + 0.42, x1) - 0.006
                if b - a > 0.02:
                    m.poly([(a, y + 0.012, z), (b, y + 0.012, z), (b, y + h / rows, z), (a, y + h / rows, z)], shade(col, rng.uniform(0.82, 1.14)))
                x += 0.42
    elif kind == "planks":        # rohe, senkrechte Bretter, ungleich breit und hoch
        m.poly([(x0, y0, z - 0.02), (x1, y0, z - 0.02), (x1, y1, z - 0.02), (x0, y1, z - 0.02)], shade(col, 0.4))
        x = x0
        while x < x1 - 0.03:
            b = min(x1, x + rng.uniform(0.13, 0.24))
            m.box(((x + b) / 2, (y0 + y1) / 2, z + rng.uniform(-0.01, 0.012)), (b - x - 0.012, h, 0.03), shade(col, rng.uniform(0.72, 1.2)), skip="bd" if y0 < 0.1 else "b")
            x = b
    elif kind == "wood":
        m.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], col)
        n = max(1, round(w / 0.9))
        for i in range(n):
            a, b = x0 + w * i / n + 0.06, x0 + w * (i + 1) / n - 0.06
            if b - a > 0.06 and h > 0.2:
                m.box(((a + b) / 2, (y0 + y1) / 2, z + 0.008), (b - a, h - 0.12, 0.016), shade(col, 1.18), skip="b")
    else:
        m.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], col)
    if ret:
        c = shade(col, 0.85)
        m.poly([(x0, y0, z - ret), (x0, y0, z), (x0, y1, z), (x0, y1, z - ret)], c)
        m.poly([(x1, y0, z), (x1, y0, z - ret), (x1, y1, z - ret), (x1, y1, z)], c)


WARM, COOL, DIM = (246, 214, 158), (226, 234, 238), (120, 84, 52)
BREAD = [(176, 116, 56), (204, 150, 80), (150, 92, 44), (222, 178, 110)]
DISPLAY = {     # Art -> (Bild im Schaufenster, Farbe der Rückwand)
    "baeckerei": ("bread", WARM), "cafe": ("cafe", (150, 104, 66)), "eis": ("cafe", (240, 214, 214)), "kneipe": ("pub", DIM), "bar": ("pub", (74, 46, 56)),
    "shisha": ("pub", (70, 48, 92)), "club": ("pub", (54, 40, 74)), "restaurant": ("cafe", (168, 120, 78)), "pizzeria": ("cafe", (190, 136, 84)),
    "doener": ("food", (232, 190, 128)), "imbiss": ("food", (236, 214, 150)), "nudel": ("food", (206, 160, 110)), "supermarkt": ("shelf", COOL),
    "drogerie": ("shelf", (236, 240, 240)), "apotheke": ("shelf", (226, 238, 230)), "kiosk": ("shelf", (232, 214, 170)), "getraenke": ("bottles", (214, 200, 170)),
    "wein": ("bottles", (150, 108, 74)), "tee": ("shelf", (206, 180, 132)), "feinkost": ("bottles", (226, 200, 144)), "metzger": ("food", (238, 226, 216)),
    "mode": ("clothes", (228, 220, 206)), "schuhe": ("shoes", (232, 224, 208)), "buch": ("books", (224, 200, 156)), "haushalt": ("home", (236, 220, 188)),
    "spielwaren": ("home", (240, 226, 170)), "kaufhaus": ("clothes", COOL), "sonderposten": ("home", COOL), "blumen": ("plants", (206, 216, 176)),
    "handy": ("poster", (222, 230, 238)), "bank": ("poster", (226, 230, 230)), "reisebuero": ("poster", (214, 232, 240)), "foto": ("poster", (226, 236, 222)),
    "optiker": ("shoes", COOL), "schmuck": ("shoes", (70, 62, 74)), "hoerakustik": ("poster", (232, 232, 226)), "reformhaus": ("shelf", (226, 230, 200)),
}
POP = [(196, 62, 54), (232, 170, 56), (70, 128, 84), (64, 104, 158), (232, 226, 212), (142, 74, 120), (224, 120, 60), (90, 164, 176)]


def display(m, kind, x0, x1, y0, y1, rng):
    """Was hinter der Scheibe zu sehen ist: Rückwand (leuchtet nachts) und flache Auslage davor."""
    pic, wall = DISPLAY.get(kind, ("home", (226, 216, 196)))
    w = x1 - x0
    cx = (x0 + x1) / 2
    g = 0.3 if pic == "pub" else 0.62 * min(1.0, 165 / (sum(wall) / 3))
    # Rückwand, oben heller (Lampen), unten dunkler
    ym = y0 + (y1 - y0) * 0.55
    m.poly([(x0, y0, BACK), (x1, y0, BACK), (x1, ym, BACK), (x0, ym, BACK)], shade(wall, 0.72), g * 0.7, 0)
    m.poly([(x0, ym, BACK), (x1, ym, BACK), (x1, y1, BACK), (x0, y1, BACK)], wall, g, 0)
    m.box((cx, y0 + 0.02, BACK + 0.09), (w, 0.04, 0.18), shade(wall, 0.6), glow=0.2, skip="bdlr")
    if pic in ("bread", "shelf", "bottles", "books"):
        rows = 4
        for r in range(rows):
            y = y0 + 0.08 + r * (y1 - y0 - 0.25) / rows
            if r:
                m.box((cx, y - 0.02, BACK + 0.06), (w - 0.04, 0.03, 0.12), shade(wall, 0.55), glow=0.25, skip="bdlr")
            x = x0 + 0.06
            while x < x1 - 0.16:
                if pic == "bread":
                    bw = rng.uniform(0.16, 0.3)
                    m.box((x + bw / 2, y + 0.06, BACK + 0.07), (bw * 0.9, 0.12, 0.1), rng.choice(BREAD), glow=0.45, skip="bd")
                elif pic == "bottles":
                    bw = 0.13
                    c = rng.choice([(50, 84, 48), (86, 34, 40), (190, 160, 90), (60, 60, 54)])
                    m.box((x + 0.05, y + 0.11, BACK + 0.06), (0.085, 0.22, 0.08), c, glow=0.3, skip="bd")
                    m.box((x + 0.05, y + 0.27, BACK + 0.06), (0.03, 0.1, 0.03), c, glow=0.3, skip="bd")
                elif pic == "books":
                    bw = rng.uniform(0.05, 0.22)
                    m.box((x + bw / 2, y + 0.14, BACK + 0.06), (bw * 0.9, rng.uniform(0.22, 0.32), 0.08), rng.choice(POP), glow=0.4, skip="bd")
                else:
                    bw = rng.uniform(0.1, 0.26)
                    m.box((x + bw / 2, y + 0.12, BACK + 0.06), (bw * 0.9, rng.uniform(0.16, 0.3), 0.08), rng.choice(POP), glow=0.45, skip="bd")
                x += bw + 0.02
    elif pic == "clothes":
        n = max(1, int(w / 0.8))
        for k in range(n):
            x, c = x0 + w * (k + 0.5) / n, rng.choice(POP)
            skin = (214, 206, 194)
            m.box((x, y0 + 0.34, BACK + 0.07), (0.24, 0.62, 0.08), rng.choice([(52, 56, 70), (90, 78, 66), c]), glow=0.35, skip="bd")
            m.box((x, y0 + 0.94, BACK + 0.08), (0.36, 0.6, 0.12), c, glow=0.45, skip="bd")
            m.box((x, y0 + 1.38, BACK + 0.08), (0.14, 0.2, 0.1), skin, glow=0.4, skip="bd")
    elif pic == "shoes":
        for r in range(3):
            y = y0 + 0.25 + r * 0.55
            m.box((cx, y - 0.02, BACK + 0.07), (w - 0.1, 0.03, 0.14), shade(wall, 0.7), glow=0.3, skip="bdlr")
            x = x0 + 0.12
            while x < x1 - 0.2:
                m.box((x + 0.08, y + 0.05, BACK + 0.08), (0.17, 0.08, 0.09), rng.choice(POP), glow=0.45, skip="bd")
                x += 0.3
    elif pic == "home":
        n = max(1, int(w / 0.34))
        for k in range(n):
            x, h = x0 + w * (k + 0.5) / n, rng.uniform(0.2, 0.9)
            m.box((x, y0 + 0.04 + h / 2, BACK + 0.06), (0.24, h, 0.1), shade(wall, 0.86), glow=0.4, skip="bd")
            m.tube((x, y0 + 0.04 + h, BACK + 0.08), (x, y0 + 0.2 + h, BACK + 0.08), rng.uniform(0.05, 0.08), rng.choice(POP), 6, rng.uniform(0.05, 0.1), glow=0.45)
        for k in range(max(1, int(w / 0.7))):       # Lampen hängen von oben
            x, y = x0 + w * (k + 0.5) / max(1, int(w / 0.7)), y1 - rng.uniform(0.35, 0.6)
            m.box((x, (y + y1) / 2, BACK + 0.07), (0.012, y1 - y, 0.012), (40, 40, 44), skip="bud")
            m.tube((x, y - 0.14, BACK + 0.09), (x, y, BACK + 0.09), 0.09, (250, 226, 170), 6, 0.04, glow=0.9)
    elif pic == "plants":
        n = max(2, int(w / 0.22))
        for k in range(n):
            x, h = x0 + w * (k + 0.5) / n, rng.uniform(0.5, 1.5)
            green = rng.choice([(58, 108, 52), (86, 138, 60), (44, 86, 56)])
            m.tube((x, y0 + 0.04, BACK + 0.08), (x, y0 + 0.22, BACK + 0.08), 0.07, rng.choice([(168, 96, 62), (214, 210, 200)]), 5, 0.08, glow=0.3)
            m.box((x, y0 + 0.2 + h / 2, BACK + 0.08), (0.05, h, 0.03), green, glow=0.3, skip="bd")
            m.box((x + rng.uniform(-0.03, 0.03), y0 + 0.2 + h, BACK + 0.09), (0.17, 0.17, 0.1), rng.choice([*POP[:2], (236, 214, 226), green]), glow=0.45, skip="b")
    elif pic == "poster":
        n = max(1, int(w / 0.95))
        for k in range(n):
            x, c = x0 + w * (k + 0.5) / n, rng.choice(POP)
            m.box((x, (y0 + y1) / 2 + 0.05, BACK + 0.05), (0.62, 1.1, 0.03), (244, 243, 238), glow=0.7, skip="b")
            m.box((x, (y0 + y1) / 2 + 0.24, BACK + 0.07), (0.54, 0.6, 0.02), c, glow=0.7, skip="b")
            m.box((x, (y0 + y1) / 2 - 0.26, BACK + 0.07), (0.4, 0.06, 0.02), (60, 64, 72), glow=0.4, skip="b")
            m.box((x, (y0 + y1) / 2 - 0.38, BACK + 0.07), (0.3, 0.05, 0.02), (120, 124, 132), glow=0.4, skip="b")
    elif pic == "food":
        n = max(2, int(w / 0.62))
        for k in range(n):       # Leuchttafeln mit Gerichten über der Theke
            x = x0 + w * (k + 0.5) / n
            m.box((x, y1 - 0.34, BACK + 0.05), (w / n - 0.05, 0.42, 0.04), (244, 226, 176), glow=0.9, skip="b")
            m.box((x, y1 - 0.32, BACK + 0.075), (0.2, 0.18, 0.02), rng.choice([(176, 82, 40), (206, 134, 54), (120, 140, 60)]), glow=0.8, skip="b")
        m.box((cx, y0 + 0.3, BACK + 0.08), (w - 0.02, 0.56, 0.12), (176, 180, 184), glow=0.25, skip="bdlr")
        m.box((cx, y0 + 0.68, BACK + 0.07), (w - 0.02, 0.2, 0.08), (206, 150, 84), glow=0.6, skip="bdlr")
        m.box((cx, y0 + 0.8, BACK + 0.09), (w - 0.02, 0.03, 0.14), (214, 216, 218), glow=0.4, skip="bdlr")
    elif pic == "cafe":
        n = max(1, int(w / 1.1))
        for k in range(n):       # Tisch, zwei Gäste als Silhouette, Hängelampe
            x = x0 + w * (k + 0.5) / n
            m.box((x, y0 + 0.36, BACK + 0.09), (0.5, 0.04, 0.12), (92, 62, 40), glow=0.3, skip="b")
            m.box((x, y0 + 0.18, BACK + 0.08), (0.05, 0.34, 0.05), (48, 42, 38), glow=0.15, skip="bd")
            for s in (-1, 1):
                if rng.random() < 0.6:
                    c = rng.choice([(78, 62, 58), (58, 70, 84), (112, 66, 54), (84, 88, 66)])
                    m.box((x + s * 0.36, y0 + 0.42, BACK + 0.07), (0.24, 0.62, 0.08), c, glow=0.3, skip="bd")
                    m.box((x + s * 0.35, y0 + 0.86, BACK + 0.07), (0.14, 0.18, 0.08), (196, 152, 122), glow=0.35, skip="bd")
            m.box((x, y1 - 0.22, BACK + 0.08), (0.012, 0.44, 0.012), (40, 34, 30), skip="bud")
            m.tube((x, y1 - 0.56, BACK + 0.09), (x, y1 - 0.42, BACK + 0.09), 0.1, (250, 214, 140), 6, 0.04, glow=1.0)
    else:       # Kneipe: halbhohe Gardine, dunkler Raum, kleine Lampen
        m.box((cx, y0 + 0.42, BACK + 0.12), (w, 0.8, 0.02), (196, 180, 150), glow=0.3, skip="b")
        for k in range(max(2, int(w / 0.3))):
            x = x0 + w * (k + 0.5) / max(2, int(w / 0.3))
            m.box((x, y0 + 0.42, BACK + 0.135), (0.03, 0.78, 0.02), (168, 150, 122), glow=0.25, skip="bud")
        m.box((cx, y0 + 0.84, BACK + 0.13), (w, 0.03, 0.04), (150, 118, 62), glow=0.3, skip="bd")
        for k in range(max(1, int(w / 0.8))):
            x = x0 + w * (k + 0.5) / max(1, int(w / 0.8))
            m.tube((x, y1 - 0.4, BACK + 0.09), (x, y1 - 0.26, BACK + 0.09), 0.08, (246, 190, 100), 6, 0.04, glow=0.9)


def behind_glass(m, start):
    """Lichtschein 0 heißt im Shader „hinter der Scheibe“: am Tag dunkler als draußen, mit Spiegelung."""
    m.c[start:] = [(c[0], c[1], c[2], 0) for c in m.c[start:]]


def window(m, kind, x0, x1, y0, y1, fr, rng):
    """Schaufenster: Auslage, Rahmen mit Pfosten, schräger Lichtstreif als Andeutung der Scheibe."""
    start = m.n
    display(m, kind, x0, x1, y0, y1, rng)
    behind_glass(m, start)
    t = 0.06
    z = DEPTH - 0.035
    for a, b, c, d in ((x0, x1, y0, y0 + t), (x0, x1, y1 - t, y1), (x0, x0 + t, y0, y1), (x1 - t, x1, y0, y1)):
        m.box(((a + b) / 2, (c + d) / 2, z), (b - a, d - c, 0.05), fr, skip="b")
    n = int((x1 - x0) / 1.7)
    for k in range(1, n + 1):
        m.box((x0 + (x1 - x0) * k / (n + 1), (y0 + y1) / 2, z), (0.05, y1 - y0 - 0.1, 0.05), fr, skip="bud")
    if y1 - y0 > 1.9:       # Oberlicht
        m.box(((x0 + x1) / 2, y1 - 0.5, z), (x1 - x0 - 0.1, 0.045, 0.05), fr, skip="blr")
    # Laibung
    for x, s in ((x0, 1), (x1, -1)):
        q = [(x, y0, BACK), (x, y0, DEPTH), (x, y1, DEPTH), (x, y1, BACK)]
        m.poly(q if s > 0 else q[::-1], shade(fr, 0.8))
    m.poly([(x0, y1, DEPTH), (x1, y1, DEPTH), (x1, y1, BACK), (x0, y1, BACK)][::-1], shade(fr, 0.7))


def door(m, kind, x, width, fr, rng):
    y0, y1 = WALK, DOOR_H + WALK
    x0, x1 = x - width / 2, x + width / 2
    _, wall = DISPLAY.get(kind, ("home", (226, 216, 196)))
    g = 0.3 if DISPLAY.get(kind, ("",))[0] == "pub" else 0.55
    m.poly([(x0, y0, BACK), (x1, y0, BACK), (x1, y1, BACK), (x0, y1, BACK)], shade(wall, 0.62), g, 0)
    m.box((x, y0 + 0.01, DEPTH / 2), (width, 0.02, DEPTH), (96, 94, 90), skip="blrd")
    leaves = 2 if width > 1.4 else 1
    z = 0.12
    for k in range(leaves):
        a, b = x0 + width * k / leaves, x0 + width * (k + 1) / leaves
        for p, q, c, d in ((a, b, y0 + 0.02, y0 + 0.24), (a, b, y1 - 0.1, y1), (a, a + 0.09, y0, y1), (b - 0.09, b, y0, y1)):
            m.box(((p + q) / 2, (c + d) / 2, z), (q - p, d - c, 0.05), fr, skip="b")
        hx = b - 0.16 if k == 0 else a + 0.16
        m.box((hx, y0 + 1.05, z + 0.06), (0.03, 0.5, 0.03), (186, 188, 192), skip="b")
        # Raum hinter der Scheibe: heller Boden und Theke
        m.box(((a + b) / 2, y0 + 0.62, BACK + 0.03), (b - a - 0.2, 0.74, 0.03), shade(wall, 0.42), glow=0.3, skip="b", spill=0.0)
        m.box((a + 0.2, y0 + 1.55, z + 0.032), (0.13, 0.18, 0.006), (238, 236, 228), glow=0.1, skip="b")   # Öffnungszeiten
    for xx, s in ((x0, 1), (x1, -1)):
        q = [(xx, y0, BACK), (xx, y0, DEPTH), (xx, HEAD, DEPTH), (xx, HEAD, BACK)]
        m.poly(q if s > 0 else q[::-1], shade(fr, 0.8))
    # Oberlicht über der Tür
    m.poly([(x0, y1, BACK + 0.05), (x1, y1, BACK + 0.05), (x1, HEAD, BACK + 0.05), (x0, HEAD, BACK + 0.05)], wall, g, 0)
    m.poly([(x0, HEAD, DEPTH), (x1, HEAD, DEPTH), (x1, HEAD, BACK), (x0, HEAD, BACK)][::-1], shade(fr, 0.7))


RAINBOW = [(238, 92, 72), (250, 190, 58), (110, 190, 92), (72, 160, 216), (232, 120, 176), (240, 240, 232)]


def sign(m, f, w, rng):
    """Schild in der Zone über den Fenstern. Gibt die Unterkante zurück (Platz für Markisen)."""
    base = rgb(f["base"][1])
    kind, bg, fg, face = f["sign"] if f["sign"] else (None, f["base"][1], "#222222", "sans")
    bg, fg = rgb(bg), rgb(fg)
    name = f["name"]
    if kind == "bigband":
        y0, y1 = 2.72, 3.86
        n = max(2, round(w / 0.42))
        m.box((0, (y0 + y1) / 2, DEPTH + 0.05), (w, y1 - y0, 0.18), bg, skip="b", spill=0.05)
        for k in range(1, n):        # Blechrippen
            m.box((-w / 2 + w * k / n, (y0 + y1) / 2, DEPTH + 0.142), (0.018, y1 - y0 - 0.04, 0.012), shade(bg, 0.6), skip="bud")
        tw = text(m, face, name.split(" ", 1)[-1], (0.45, y0 + 0.62, DEPTH + 0.15), 0.52, w * 0.72, fg, 0.05, 0.95, 0.09, shade(fg, 0.5))
        ear(m, 0.45 - tw / 2 - 0.5, y0 + 0.6, DEPTH + 0.17, fg)
        m.box((0, y0 - 0.03, DEPTH + 0.1), (w - 0.1, 0.06, 0.1), (255, 226, 160), glow=1.0, skip="b")
        for k in range(max(1, int(w / 2.6))):
            text(m, face, name.split(" ", 1)[0], (-w / 2 + w * (k + 0.5) / max(1, int(w / 2.6)), y0 + 0.13, DEPTH + 0.141), 0.12, 1.6, fg, 0.01, 0.8)
        return y0 - 0.06
    m.box((0, (HEAD + FASCIA) / 2, DEPTH / 2 + 0.005), (w, FASCIA - HEAD, DEPTH - 0.01), base if kind != "letters" else bg, skip="bd")
    if kind is None:
        return HEAD
    yc = 3.24
    if kind == "patch":           # weißes Band über die ganze Front, darin ein farbiges Feld mit dem Namen
        m.box((0, yc, DEPTH + 0.06), (w, 0.86, 0.12), bg, glow=0.3, skip="b", spill=0.08)
        pw = min(w * 0.5, 3.6)
        m.box((w * 0.12, yc, DEPTH + 0.125), (pw, 0.86, 0.03), fg, glow=0.55, skip="b", spill=0.05)
        text(m, face, name.split(" ", 1)[-1], (w * 0.12, yc, DEPTH + 0.14), 0.32, pw - 0.3, (250, 248, 244), 0.012, 0.9)
        text(m, "sans", name.split(" ", 1)[0], (-w * 0.3, yc, DEPTH + 0.12), 0.16, w * 0.3, fg, 0.01, 0.6)
    if kind in ("band", "lightbox", "rainbow"):
        h = 0.62 if kind != "rainbow" else 0.7
        m.box((0, yc, DEPTH + 0.045), (w - 0.16, h, 0.09), bg, glow=0.55 if kind == "lightbox" else 0.16, skip="b", spill=0.08)
        z = DEPTH + 0.09
        if kind == "band":
            edge = mix(bg, fg, 0.35)
            for y in (yc - h / 2 + 0.03, yc + h / 2 - 0.03):
                m.box((0, y, z + 0.004), (w - 0.24, 0.016, 0.01), edge, skip="b")
        if kind == "rainbow":
            text(m, face, name.split(" ", 1)[-1].upper(), (0, yc, z), 0.36, w - 0.8, RAINBOW, 0.06, 0.95, 0.06, (30, 30, 32))
        else:
            text(m, face, name, (0, yc, z), 0.35, w - 0.7, fg, 0.018, 0.85 if kind == "lightbox" else 0.6)
        if kind == "band" and w > 3.0:       # Strahler über der Tafel
            for k in range(int(w / 1.6)):
                x = -w / 2 + w * (k + 0.5) / int(w / 1.6)
                m.box((x, yc + h / 2 + 0.13, DEPTH + 0.14), (0.025, 0.025, 0.28), (38, 38, 42), skip="b")
                m.box((x, yc + h / 2 + 0.11, DEPTH + 0.3), (0.12, 0.05, 0.07), (255, 232, 180), glow=0.9)
    elif kind == "letters":
        text(m, face, name, (0, yc, DEPTH + 0.02), 0.36, w - 0.7, fg, 0.05, 0.75, 0.02, shade(fg, 0.6))
    elif kind == "script":
        text(m, face, name.split(" ")[-1], (0, yc + 0.02, DEPTH + 0.05), 0.46, w - 1.0, fg, 0.05, 1.0, 0.0, shade(fg, 0.6))
        first = " ".join(name.split(" ")[:-1])
        text(m, "sans", first, (0, yc - 0.36, DEPTH + 0.012), 0.1, w - 1.0, mix(fg, (255, 240, 210), 0.6), 0.01, 0.6)
    return HEAD


def ear(m, x, y, z, col):
    """Ähre als Zeichen der Bäckerei (eigenes Zeichen)."""
    m.box((x, y - 0.1, z), (0.03, 0.62, 0.03), col, glow=0.95, skip="b")
    for k in range(4):
        for s in (-1, 1):
            c, r = (x + s * 0.09, y - 0.06 + k * 0.11), 0.075
            m.poly([(c[0] - r * 0.55, c[1] - r, z + 0.015), (c[0] + r * 0.55, c[1] - r * 0.2, z + 0.015), (c[0] + r * 0.55 * s, c[1] + r, z + 0.015),
                    (c[0] - r * 0.55, c[1] + r * 0.2, z + 0.015)] if s > 0 else
                   [(c[0] - r * 0.55, c[1] - r * 0.2, z + 0.015), (c[0] + r * 0.55, c[1] - r, z + 0.015), (c[0] + r * 0.55, c[1] + r * 0.2, z + 0.015),
                    (c[0] - r * 0.55, c[1] + r, z + 0.015)], col, 0.95)


def blade(m, f, w, rng):
    """Schild quer zur Wand (beidseitig lesbar) am rechten Rand der Front."""
    if not f["blade"]:
        return
    kind, bg, fg, label = f["blade"]
    bg, fg = rgb(bg), rgb(fg)
    x = w / 2 - 0.22
    iron = (44, 45, 48)
    s = Mesh()                    # in der xy-Ebene gebaut (Breite = x), danach um 90° gedreht: Fläche zeigt längs der Wand
    if kind == "flag":
        ww, y0, y1 = 0.62, 4.1, 8.2
        for z in (-1, 1):
            t = Mesh()
            t.box((0, (y0 + y1) / 2, 0.02), (ww, y1 - y0, 0.04), bg, glow=0.35, skip="b")
            stack(t, "condensed", label, (0, (y0 + y1) / 2, 0.04), 0.36, y1 - y0 - 0.5, fg, 0.7)
            s.add(t, yaw=0.0 if z > 0 else math.pi)
        for y in (y0 + 0.12, y1 - 0.12):
            s.box((-0.1, y, 0), (ww + 0.3, 0.04, 0.06), iron)
        reach = ww / 2 + 0.16
    elif kind == "vertical":
        n = max(3, len(label))
        ww, hh = 0.46, 0.34 * n + 0.2
        yc = 4.0 + hh / 2
        for z in (-1, 1):
            t = Mesh()
            t.box((0, yc, 0.05), (ww, hh, 0.1), bg, glow=0.45, skip="b")
            stack(t, "condensed", label, (0, yc, 0.1), 0.24, hh - 0.2, fg, 0.8)
            s.add(t, yaw=0.0 if z > 0 else math.pi)
        reach = ww / 2 + 0.12
    elif kind == "round":
        r, yc = 0.42, 4.25
        for z in (-1, 1):
            t = Mesh()
            t.tube((0, yc, 0.0), (0, yc, 0.06), r, bg, 14, glow=0.5)
            ring = [(math.cos(2 * math.pi * k / 14), math.sin(2 * math.pi * k / 14)) for k in range(14)]
            for k in range(14):
                a, b = ring[k], ring[(k + 1) % 14]
                t.poly([(a[0] * r * 0.8, yc + a[1] * r * 0.8, 0.065), (a[0] * r * 0.88, yc + a[1] * r * 0.88, 0.065),
                        (b[0] * r * 0.88, yc + b[1] * r * 0.88, 0.065), (b[0] * r * 0.8, yc + b[1] * r * 0.8, 0.065)], fg, 0.8)
            text(t, "jugend", (label or f["name"].split(" ")[-1])[0], (0, yc, 0.062), 0.34, 0.5, fg, 0.01, 0.85)
            s.add(t, yaw=0.0 if z > 0 else math.pi)
        s.box((-0.3, yc + r + 0.04, 0), (0.7, 0.04, 0.04), iron)
        reach = r + 0.2
    else:
        ww, hh, yc = 0.8, 0.52, 4.2
        for z in (-1, 1):
            t = Mesh()
            t.box((0, yc, 0.045), (ww, hh, 0.09), bg, glow=0.55, skip="b")
            text(t, "sans", label or f["name"].split(" ")[0], (0, yc, 0.09), 0.2, ww - 0.12, fg, 0.01, 0.85)
            s.add(t, yaw=0.0 if z > 0 else math.pi)
        for y in (yc - 0.16, yc + 0.16):
            s.box((-ww / 2 - 0.1, y, 0), (0.22, 0.035, 0.035), iron)
        reach = ww / 2 + 0.2
    m.add(s, (x, 0, reach), -math.pi / 2)


def stack(m, face, label, centre, cap_h, max_h, col, glow):
    """Buchstaben untereinander."""
    step = min(cap_h * 1.42, max_h / max(1, len(label)))
    for k, ch in enumerate(label):
        text(m, face, ch, (centre[0], centre[1] + (len(label) - 1) / 2 * step - k * step, centre[2]), step * 0.7, 0.5, col, 0.01, glow)


def awning(m, f, w, y_top, rng):
    if not f["awning"]:
        return
    kind, cols = f["awning"]
    cols = [rgb(c) for c in cols]
    a, b = -w / 2 + 0.1, w / 2 - 0.1
    if kind == "canopy":
        out = 0.95
        m.box((0, y_top - 0.03, DEPTH + out / 2), (b - a, 0.14, out), cols[0], skip="b", spill=0.6)
        m.box((0, y_top - 0.105, DEPTH + out / 2), (b - a - 0.2, 0.012, out - 0.2), (255, 232, 190), glow=0.5, skip="bu")
        return
    out, drop, val = 1.35, 0.5, 0.2
    y1, z0, z1 = y_top - drop, DEPTH, DEPTH + out
    n = len(cols) if len(cols) == 3 else max(1, round((b - a) / 0.42)) if len(cols) > 1 else 1
    corner = f.get("corner", "")       # Eckladen: Die Markise läuft über Eck, an diesem Ende auf Gehrung geschnitten ("l" oder "r")
    a, b = -w / 2 if "l" in corner else a, w / 2 if "r" in corner else b
    ea, eb = a - (out + DEPTH if "l" in corner else 0.0), b + (out + DEPTH if "r" in corner else 0.0)
    for k in range(n):
        t0, t1 = a + (b - a) * k / n, a + (b - a) * (k + 1) / n
        x0, x1 = ea if k == 0 else t0, eb if k == n - 1 else t1
        c = cols[k % len(cols)]
        top = [(t0, y_top, z0), (x0, y1, z1), (x1, y1, z1), (t1, y_top, z0)]
        m.poly(top, c, spill=0.05)
        m.poly([(p[0], p[1] - 0.015, p[2]) for p in top][::-1], shade(c, 0.7), spill=1.0)
        m.poly([(x0, y1 - val, z1), (x1, y1 - val, z1), (x1, y1, z1), (x0, y1, z1)], shade(c, 0.94))
        m.poly([(x0, y1 - val, z1 - 0.01), (x1, y1 - val, z1 - 0.01), (x1, y1, z1 - 0.01), (x0, y1, z1 - 0.01)][::-1], shade(c, 0.66), spill=1.0)
    m.box(((ea + eb) / 2, y1, z1 - 0.02), (eb - ea, 0.045, 0.045), (206, 206, 204))
    for x in (a + 0.25, b - 0.25):       # Gelenkarme
        m.tube((x, y_top - 0.32, z0), (x, y1 - 0.02, z1 - 0.05), 0.016, (180, 182, 184), 4)
    dark = 0.299 * cols[0][0] + 0.587 * cols[0][1] + 0.114 * cols[0][2] < 140
    if w > 3.2:
        text(m, "sans" if f["sign"] else "round", f["name"], (0, y1 - val / 2, z1 + 0.002), 0.085, (b - a) * (0.9 if n == 1 else 1 / 1.05), (240, 236, 226) if dark else (50, 46, 42), 0.004, 0.1)


# --- Draußen ---------------------------------------------------------------------------------------------------------

def chair(m, x, z, yaw, col):
    c = Mesh()
    leg = shade(col, 0.6)
    c.box((0, 0.45, 0), (0.4, 0.035, 0.4), col, skip="")
    c.box((0, 0.76, -0.19), (0.4, 0.28, 0.03), col)
    for s in (-1, 1):
        c.box((s * 0.18, 0.44, -0.19), (0.03, 0.88, 0.03), leg, skip="d")
        c.box((s * 0.18, 0.22, 0.17), (0.03, 0.44, 0.03), leg, skip="ud")
    m.add(c, (x, WALK, z), yaw)


def table_set(m, x, z, col, rng):
    top = (222, 218, 206) if sum(col) < 300 else (120, 92, 66)
    m.tube((x, WALK + 0.71, z), (x, WALK + 0.74, z), 0.34, top, 8)
    m.tube((x, WALK, z), (x, WALK + 0.71, z), 0.03, (60, 60, 64), 4, cap=False)
    m.box((x, WALK + 0.015, z), (0.4, 0.03, 0.4), (60, 60, 64), skip="d")
    a = rng.uniform(-0.25, 0.25)
    for k in range(2):
        t = a + math.pi * k + math.pi / 2
        chair(m, x + math.sin(t) * 0.62, z + math.cos(t) * 0.62, t + math.pi, col)
    if rng.random() < 0.7:
        m.box((x + 0.08, WALK + 0.78, z), (0.07, 0.09, 0.07), (240, 238, 230), skip="d")
    m.solid.append([x, WALK + 0.45, z, 0.7, 0.9, 0.7, 0.0])
    m.seats = [(x + math.sin(a + s) * 0.62, z + math.cos(a + s) * 0.62) for s in (math.pi / 2, math.pi * 1.5)]      # für die Gäste (shop_city.py)


def umbrella(m, x, z, col, open_, rng):
    y = WALK
    m.box((x, y + 0.04, z), (0.62, 0.08, 0.62), (120, 118, 112), skip="d")
    if open_:
        m.tube((x, y, z), (x, y + 2.75, z), 0.028, (188, 188, 184), 5, cap=False)
        r, lo, hi = 1.5, y + 2.25, y + 2.8
        ring = [(x + r * math.cos(math.pi / 4 + math.pi / 4 * k) * (1.0 if k % 2 else 1.25), z + r * math.sin(math.pi / 4 + math.pi / 4 * k) * (1.0 if k % 2 else 1.25))
                for k in range(8)]
        ring = [(x + max(-r, min(r, px - x)), z + max(-r, min(r, pz - z))) for px, pz in ring]
        for k in range(8):
            a, b = ring[k], ring[(k + 1) % 8]
            c = shade(col, 1.0 if (k // 2) % 2 else 0.9)
            m.poly([(b[0], lo, b[1]), (a[0], lo, a[1]), (x, hi, z)], c, spill=0.05)
            m.poly([(a[0], lo - 0.01, a[1]), (b[0], lo - 0.01, b[1]), (x, hi - 0.02, z)], shade(col, 0.65), spill=0.8)
            m.poly([(b[0], lo - 0.16, b[1]), (a[0], lo - 0.16, a[1]), (a[0], lo, a[1]), (b[0], lo, b[1])], shade(c, 0.92))
            m.poly([(a[0], lo - 0.16, a[1]), (b[0], lo - 0.16, b[1]), (b[0], lo, b[1]), (a[0], lo, a[1])], shade(col, 0.6), spill=0.6)
    else:       # zugeklappt: schmaler, oben spitzer Stoff mit Band
        m.tube((x, y, z), (x, y + 0.9, z), 0.028, (188, 188, 184), 5, cap=False)
        m.tube((x, y + 0.75, z), (x, y + 1.35, z), 0.2, shade(col, 0.9), 7, 0.12, cap=False)
        m.poly([(x + 0.2 * math.cos(-2 * math.pi * k / 7), y + 0.75, z + 0.2 * math.sin(-2 * math.pi * k / 7)) for k in range(7)][::-1], shade(col, 0.6))
        m.tube((x, y + 1.35, z), (x, y + 1.42, z), 0.13, shade(col, 0.72), 7)
        m.tube((x, y + 1.4, z), (x, y + 2.6, z), 0.17, col, 7, 0.05)
    m.solid.append([x, y + 1.0, z, 0.3, 2.0, 0.3, 0.0])


def goods_fruit(rng):
    m = Mesh()
    wood, rim = (150, 112, 66), (118, 86, 48)
    fruit = [(196, 44, 38), (230, 136, 34), (216, 200, 66), (118, 160, 52), (124, 60, 110), (84, 132, 60)]
    for r in range(2):
        for k in range(3):
            x, y, z = (k - 1) * 0.6, 0.42 + r * 0.24, 0.72 - r * 0.42
            m.box((x, y, z), (0.56, 0.16, 0.38), wood, tilt=0.18, skip="d")
            c = fruit[(k + r * 3 + rng.randrange(2)) % 6]
            m.box((x, y + 0.09, z), (0.5, 0.03, 0.32), shade(c, 0.7), tilt=0.18, skip="dlrb")
            for _ in range(9):
                m.box((x + rng.uniform(-0.2, 0.2), y + 0.13 + 0.0 * r, z + rng.uniform(-0.12, 0.12)), (0.09, 0.08, 0.09), shade(c, rng.uniform(0.85, 1.12)), yaw=rng.uniform(0, 3), skip="d")
    for x in (-0.88, 0.88):
        m.box((x, 0.28, 0.5), (0.04, 0.56, 0.8), rim, skip="d")
    m.solid.append([0, 0.4, 0.5, 1.8, 0.8, 0.85, 0.0])
    return m, 1.9


def goods_flowers(rng):
    m = Mesh()
    steel = (150, 156, 158)
    blooms = [(204, 48, 66), (238, 156, 178), (244, 210, 66), (240, 236, 230), (142, 84, 172), (236, 128, 56)]
    for r in range(3):
        y, z = 0.12 + r * 0.42, 0.72 - r * 0.24
        m.box((0, y, z), (1.6, 0.03, 0.26), steel)
        for k in range(7):
            x = -0.69 + k * 0.23
            pot = rng.choice([(166, 94, 60), (92, 96, 98), (212, 206, 194)])
            m.box((x, y + 0.09, z), (0.15, 0.15, 0.15), pot, skip="d")
            g = rng.choice([(62, 112, 54), (88, 140, 62), (50, 92, 58)])
            m.box((x, y + 0.23, z), (0.2, 0.15, 0.19), g, yaw=rng.uniform(-0.4, 0.4), skip="d")
            if rng.random() < 0.75:
                c = rng.choice(blooms)
                for _ in range(3):
                    m.box((x + rng.uniform(-0.07, 0.07), y + 0.33 + rng.uniform(-0.02, 0.05), z + rng.uniform(-0.06, 0.06)), (0.08, 0.07, 0.08), c, yaw=rng.uniform(0, 3), skip="d")
    for x in (-0.8, 0.8):
        m.box((x, 0.5, 0.82), (0.03, 1.0, 0.03), steel, skip="d")
        m.box((x, 0.55, 0.12), (0.03, 1.1, 0.03), steel, skip="d")
    m.solid.append([0, 0.5, 0.5, 1.65, 1.0, 0.75, 0.0])
    return m, 1.8


def goods_clothes(rng):
    m = Mesh()
    steel = (60, 60, 64)
    for x in (-0.55, 0.55):
        m.box((x, 0.75, 0.45), (0.03, 1.5, 0.03), steel, skip="d")
        m.box((x, 0.03, 0.45), (0.04, 0.05, 0.5), steel, skip="d")
    m.box((0, 1.5, 0.45), (1.14, 0.03, 0.03), steel)
    for k in range(9):
        h = rng.uniform(0.62, 0.92)
        m.box((-0.48 + k * 0.12, 1.45 - h / 2, 0.45), (0.05, h, 0.4), rng.choice([*POP, (52, 54, 60), (206, 196, 178)]))
    m.solid.append([0, 0.75, 0.45, 1.2, 1.5, 0.5, 0.0])
    return m, 1.4


def goods_board(rng):
    m = Mesh()
    wood, slate = (132, 96, 58), (34, 38, 36)
    for s in (-1, 1):
        m.box((0, 0.48, 0.6 + s * 0.14), (0.62, 1.0, 0.03), wood, tilt=-0.2 * s)
        m.box((0, 0.5, 0.6 + s * 0.16), (0.52, 0.8, 0.02), slate, tilt=-0.2 * s)
    for i in range(5):
        y = 0.78 - i * 0.13
        c = [(240, 236, 222), (240, 200, 90), (240, 236, 222), (170, 214, 200), (240, 236, 222)][i]
        m.box((rng.uniform(-0.04, 0.04), y, 0.772 + (0.5 - y) * 0.2), (rng.uniform(0.2, 0.42), 0.035 if i else 0.06, 0.006), c, tilt=-0.2, skip="b")
    m.solid.append([0, 0.48, 0.6, 0.62, 0.96, 0.4, 0.0])
    return m, 0.9


def goods_papers(rng):
    m = Mesh()
    m.box((0, 0.6, 0.32), (0.9, 1.2, 0.08), (74, 78, 86), skip="d")
    for r in range(4):
        for k in range(4):
            x, y = -0.33 + k * 0.22, 0.24 + r * 0.28
            m.box((x, y, 0.38), (0.19, 0.25, 0.02), rng.choice([(236, 232, 218), (226, 220, 200), *POP]), tilt=-0.1, skip="b")
            m.box((x, y + 0.07, 0.395), (0.16, 0.05, 0.012), rng.choice([(176, 40, 36), (34, 60, 120), (40, 40, 44)]), tilt=-0.1, skip="b")
    m.box((0, 1.25, 0.34), (0.94, 0.14, 0.12), (184, 44, 38), glow=0.2)
    m.solid.append([0, 0.6, 0.34, 0.92, 1.2, 0.16, 0.0])
    return m, 1.1


def goods_bargain(rng):
    m = Mesh()
    wire = (196, 198, 200)
    for x in (-0.45, 0.45):
        m.box((x, 0.55, 0.62), (0.76, 0.34, 0.6), wire, skip="d")
        m.box((x, 0.72, 0.62), (0.7, 0.02, 0.54), (92, 92, 96), skip="dlrfb")
        for _ in range(8):
            m.box((x + rng.uniform(-0.26, 0.26), 0.77, 0.62 + rng.uniform(-0.18, 0.18)), (0.16, 0.1, 0.13), rng.choice(POP), yaw=rng.uniform(0, 3), skip="d")
        for a in (-0.33, 0.33):
            for b in (0.36, 0.88):
                m.box((x + a, 0.2, b), (0.03, 0.4, 0.03), (120, 122, 126), skip="ud")
    m.box((0, 1.1, 0.62), (0.42, 0.3, 0.02), (246, 214, 60))
    m.box((0, 0.85, 0.62), (0.03, 0.3, 0.03), (120, 122, 126), skip="ud")
    m.solid.append([0, 0.45, 0.62, 1.7, 0.9, 0.65, 0.0])
    return m, 1.9


def goods_crates(rng):
    """Obst und Gemüse in Holzkisten auf umgedrehten grünen Kisten, dicht an dicht (Feinkost an der Severinstraße)."""
    m = Mesh()
    green, dark, wood = (38, 142, 70), (24, 100, 50), (170, 132, 84)
    fruit = [(206, 48, 36), (232, 138, 34), (222, 196, 62), (122, 166, 56), (112, 52, 96), (74, 124, 58), (226, 92, 40)]
    for k in range(3):
        x = (k - 1) * 0.62
        for r in range(2):
            z, h = 0.82 - r * 0.44, 0.34 + r * 0.2
            m.box((x, h / 2, z), (0.58, h, 0.42), green, skip="d")
            for y in (h * 0.35, h * 0.7):
                m.box((x, y, z + 0.215), (0.5, 0.05, 0.012), dark, skip="b")
            y = h + 0.09
            m.box((x, y, z), (0.6, 0.15, 0.42), wood, tilt=0.2, skip="d")
            c = rng.choice(fruit)
            m.box((x, y + 0.08, z), (0.54, 0.03, 0.36), shade(c, 0.62), tilt=0.2, skip="dlrb")
            for i in range(4):
                for j in range(3):
                    dz = (j - 1) * 0.11
                    m.box((x + (i - 1.5) * 0.125 + rng.uniform(-0.02, 0.02), y + 0.115 - dz * 0.2, z + dz), (0.1, 0.085, 0.095), shade(c, rng.uniform(0.86, 1.14)), yaw=rng.uniform(0, 1.5), skip="d")
        m.box((x + 0.12, 0.92, 0.42), (0.18, 0.12, 0.01), (244, 240, 226), skip="b")       # Preisschild
        m.box((x + 0.12, 0.92, 0.427), (0.1, 0.05, 0.004), (190, 40, 34), skip="b")
    m.solid.append([0, 0.4, 0.62, 1.86, 0.8, 0.9, 0.0])
    return m, 1.9


def goods_socks(rng):
    """Drehständer voller Socken und Mützen."""
    m = Mesh()
    m.box((0, 0.05, 0.62), (0.56, 0.06, 0.56), (70, 70, 74), skip="d")
    m.tube((0, 0.05, 0.62), (0, 1.75, 0.62), 0.025, (160, 162, 166), 5)
    for r in range(4):
        y = 0.42 + r * 0.36
        for k in range(8):
            a = math.pi * 2 * k / 8 + r * 0.2
            m.box((math.sin(a) * 0.26, y, 0.62 + math.cos(a) * 0.26), (0.13, 0.28, 0.05), rng.choice([*POP, (40, 42, 48), (236, 234, 228)]), yaw=a)
    m.box((0, 1.86, 0.62), (0.4, 0.2, 0.02), (214, 40, 36), glow=0.15)
    m.solid.append([0, 0.9, 0.62, 0.6, 1.8, 0.6, 0.0])
    return m, 0.9


def goods_stack(rng):
    m = Mesh()
    for s in range(3):       # rote Klappstühle an die Wand gelehnt
        for k in range(4):
            m.box((-0.55 + s * 0.5 + k * 0.05, 0.42, 0.3 + k * 0.05), (0.44, 0.8, 0.03), (200, 40, 32), tilt=-0.22)
    m.solid.append([0, 0.4, 0.38, 1.6, 0.8, 0.45, 0.0])
    return m, 1.8


GOODS = {"fruit": goods_fruit, "flowers": goods_flowers, "clothes": goods_clothes, "board": goods_board, "papers": goods_papers, "bargain": goods_bargain,
         "stack": goods_stack, "crates": goods_crates, "socks": goods_socks}


# --- Rollgitter und Graffiti -----------------------------------------------------------------------------------------

TAG_COLORS = [(28, 28, 32), (222, 222, 218), (52, 92, 178), (196, 48, 70), (62, 150, 84), (232, 176, 52), (150, 80, 170)]
TAG_WORDS = ["SÜD", "NOKO", "RAZE", "0221", "KAZ", "VEEDEL", "OMSK", "TILT", "PLUM", "ZORN", "JECK", "MOFA"]


def tag(m, x, y, z, max_w, size, rng):
    """Ein gesprühtes Kürzel: Schrift mit dünnem Schatten, leicht versetzt."""
    word, col = rng.choice(TAG_WORDS), rng.choice(TAG_COLORS)
    face = rng.choice(["brush", "brush", "script"])
    word = word if face == "brush" else word.capitalize()
    if rng.random() < 0.4:
        text(m, face, word, (x + 0.03, y - 0.03, z), size, max_w, shade(col, 0.45) if sum(col) > 330 else (226, 224, 218), 0.0, 0.0)
    text(m, face, word, (x, y, z + 0.002), size, max_w, col, 0.0, 0.0)


def gate_bay(m, x0, x1, y0, y1, kind, col, rng, tags=0):
    """Eine Öffnung hinter Gitter. roll: Lamellen mit Kasten oben und Schiene unten; grille: Scherengitter, man sieht hindurch."""
    z = DEPTH + 0.012
    dark = shade(col, 0.55)
    if kind == "grille":
        w, h = x1 - x0, y1 - y0
        pitch, t = 0.24, 0.011
        n = int((w + h) / pitch) + 1
        for k in range(1, n):
            c = k * pitch
            for flip in (0, 1):
                pa = (min(c, w), max(0.0, c - w))
                pb = (max(0.0, c - h), min(c, h))
                a, b = [((x1 - p[0]) if flip else (x0 + p[0]), y0 + p[1]) for p in (pa, pb)]
                d = np.array([b[0] - a[0], b[1] - a[1]])
                ln = np.linalg.norm(d)
                if ln < 0.05:
                    continue
                o = np.array([-d[1], d[0]]) / ln * t
                q = [(a[0] - o[0], a[1] - o[1], z), (a[0] + o[0], a[1] + o[1], z), (b[0] + o[0], b[1] + o[1], z), (b[0] - o[0], b[1] - o[1], z)]
                nz = (q[1][0] - q[0][0]) * (q[2][1] - q[0][1]) - (q[1][1] - q[0][1]) * (q[2][0] - q[0][0])
                m.poly(q if nz > 0 else q[::-1], shade(col, 1.0 if flip else 0.85), spill=0.3)
        for x in (x0 + 0.02, x1 - 0.02):
            m.box((x, (y0 + y1) / 2, z), (0.04, h, 0.03), dark, skip="bd")
    else:
        rows = max(4, round((y1 - y0) / 0.13))
        st = (y1 - y0) / rows
        for r in range(rows):
            y, c = y0 + r * st, shade(col, rng.uniform(0.95, 1.04))
            m.poly([(x0, y, z), (x1, y, z), (x1, y + st * 0.78, z + 0.022), (x0, y + st * 0.78, z + 0.022)], c, spill=0.05)
            m.poly([(x0, y + st * 0.78, z + 0.022), (x1, y + st * 0.78, z + 0.022), (x1, y + st, z), (x0, y + st, z)], shade(c, 0.62), spill=0.0)
        m.box(((x0 + x1) / 2, y0 + 0.03, z + 0.02), (x1 - x0, 0.07, 0.05), dark, skip="b")
        for _ in range(tags):
            size = rng.uniform(0.28, 0.62)
            tag(m, x0 + (x1 - x0) * rng.uniform(0.35, 0.65), y0 + rng.uniform(0.35, max(0.4, min(1.3, y1 - y0 - 0.5))), z + 0.026, (x1 - x0) * 0.62, size, rng)
    m.box(((x0 + x1) / 2, y1 - 0.02, z + 0.03), (x1 - x0, 0.14, 0.11), dark, skip="b")


def gate(f, w=None, door_x=None):
    """Das heruntergelassene Gitter vor Tür und Fenstern als eigenes Netz (Laden-Koordinaten)."""
    rng = random.Random("gitter|" + f["key"])
    m = Mesh()
    w, _, dx, dw, spans = layout(f, w, door_x)
    kind, col, _ = f["shutter"]
    tags = int(f["tags"])
    if dw:
        gate_bay(m, dx - dw / 2, dx + dw / 2, WALK, HEAD, kind, rgb(col), rng, min(1, tags))
    for a, b in spans:
        gate_bay(m, a, b, SILL + 0.03, HEAD, kind, rgb(col), rng, rng.randint(0, 1) + (tags > 3) if tags else 0)
    return m


# --- Zusammenbau -----------------------------------------------------------------------------------------------------

def layout(f, w=None, door_x=None):
    """Aufteilung der Front: Pfeiler, Tür, Fenster [(x0, x1)]. Die Tür sitzt bei schmalen Läden an der Seite, sonst in der Mitte."""
    w = w or f["w"]
    rng = random.Random("layout|" + f["key"])
    pil = 0.34 if w > 3.6 else 0.18
    dw = 1.9 if f["kind"] in WIDE_DOOR and w > 6.0 else DOOR_W
    if f.get("nodoor"):           # zweite Seite eines Eckladens: nur Schaufenster (zählt als Tür der Breite 0 am Rand)
        door_x, dw = -w / 2 + pil, 0.0
    elif door_x is None:
        door_x = 0.0 if w > 6.2 else rng.choice([-1, 1]) * (w / 2 - pil - dw / 2)
    left, right = -w / 2 + pil, w / 2 - pil
    door_x = max(left + dw / 2, min(right - dw / 2, door_x)) if dw else left
    spans = []
    for a, b in ((left, door_x - dw / 2), (door_x + dw / 2, right)):
        if b - a > 0.7:
            n = max(1, round((b - a) / 3.0))
            gap = 0.22
            step = (b - a - gap * (n - 1) - 0.0) / n
            spans += [(a + k * (step + gap), a + k * (step + gap) + step) for k in range(n)]
    return w, pil, door_x, dw, spans


def front(f, w=None, door_x=None) -> tuple[Mesh, dict]:
    """Die feste Front eines Ladens. Gibt (Netz, {door_x, w}) zurück."""
    rng = random.Random("front|" + f["key"])
    m = Mesh()
    w, pil, dx, dw, spans = layout(f, w, door_x)
    kind, col = f["base"][0], rgb(f["base"][1])
    fr = rgb(f["frame"])
    edges = sorted([(dx - dw / 2, dx + dw / 2), *spans] if dw else spans)
    prev = -w / 2
    for a, b in [*edges, (w / 2, w / 2)]:        # Pfeiler zwischen den Öffnungen
        clad(m, prev, a, 0.0, HEAD, DEPTH, kind, col, rng)
        prev = b
    for a, b in spans:
        clad(m, a, b, 0.0, SILL, DEPTH, kind, col, rng)
        m.box(((a + b) / 2, SILL + 0.015, DEPTH + 0.02), (b - a, 0.03, 0.1), shade(fr, 1.1), skip="bd")
        window(m, f["kind"], a, b, SILL + 0.03, HEAD, fr, rng)
    if dw:
        door(m, f["kind"], dx, dw, fr, rng)
    side = shade(col, 0.8)
    for s in (-1, 1):       # Seiten der Front bis zur Hauswand
        q = [(s * w / 2, 0, 0), (s * w / 2, 0, DEPTH), (s * w / 2, FASCIA, DEPTH), (s * w / 2, FASCIA, 0)]
        m.poly(q if s < 0 else q[::-1], side)
    m.box((0, 0.17, DEPTH + 0.02), (w, 0.1, 0.04), shade(col, 0.6), skip="bd") if kind in ("plaster", "paint") else None
    trng = random.Random("graffiti|" + f["key"])
    for _ in range(max(0, int(f["tags"]) - 1)):       # Kürzel auf Sockel und Pfeilern
        a, b = trng.choice(spans) if spans else (-w / 2, w / 2)
        tag(m, trng.uniform(a + 0.3, b - 0.3), trng.uniform(0.26, 0.36), DEPTH + 0.018, (b - a) * 0.5, trng.uniform(0.16, 0.26), trng)
    if f["kind"] == VACANT or f["shutter"][2] == "half" and spans:       # leer: alles zu; half: ein Fenster ist immer vergittert
        m2 = gate({**f, "tags": max(2, f["tags"])}, w, dx) if f["kind"] == VACANT else Mesh()
        if f["kind"] != VACANT:
            a, b = max(spans, key=lambda q: q[1] - q[0])
            gate_bay(m2, a, b, SILL + 0.03, HEAD, f["shutter"][0], rgb(f["shutter"][1]), trng, 2)
        m.add(m2)
    y_top = sign(m, f, w, rng)
    if "hedge" in f["goods"]:       # Vorsprung mit Buchsbäumen über dem Laden
        m.box((0, FASCIA + 0.02, DEPTH + 0.25), (w, 0.1, 0.62), shade(col, 0.8))
        for k in range(max(2, int(w / 0.9))):
            x = -w / 2 + w * (k + 0.5) / max(2, int(w / 0.9))
            m.box((x, FASCIA + 0.18, DEPTH + 0.3), (0.34, 0.24, 0.34), (58, 60, 62), skip="d")
            m.tube((x, FASCIA + 0.28, DEPTH + 0.3), (x, FASCIA + 0.7, DEPTH + 0.3), 0.2, (62, 112, 50), 7, 0.25, cap=False)
            m.tube((x, FASCIA + 0.7, DEPTH + 0.3), (x, FASCIA + 1.35, DEPTH + 0.3), 0.25, (76, 128, 58), 7, 0.0)
    m.box((0, FASCIA + 0.03 if y_top == HEAD else 3.89, DEPTH / 2 + 0.05), (w, 0.06, DEPTH + 0.1 if y_top == HEAD else 0.42), shade(col, 0.9), skip="b")
    awning(m, f, w, y_top, rng)
    blade(m, f, w, rng)
    return m, {"door_x": round(dx, 3), "door_w": dw, "w": w}


def outside(f, w=None, door_x=None) -> tuple[list, list]:
    """Was vor dem Laden steht, als einzelne Teile [(Netz, x, z, Radius)]: Der Weltbau lässt weg, was im Weg steht. Zwei Listen:
    Auslage (wird abends hereingeholt, eigenes Netz je Laden) und Tische mit Schirmen (bleiben draußen, liegen in der Zelle)."""
    rng = random.Random("draussen|" + f["key"])
    w, _, dx, dw, _ = layout(f, w, door_x)
    goods, out, free = [], [], []
    for a, b in ((-w / 2 + 0.1, dx - dw / 2 - 0.25), (dx + dw / 2 + 0.25, w / 2 - 0.1)):
        if b - a > 0.8:
            free.append([a, b])
    for g in f["goods"]:
        if g not in GOODS or f["kind"] == VACANT:
            continue
        m, need = GOODS[g](rng)
        spot = max(free, key=lambda s: s[1] - s[0], default=None)
        if spot is None or spot[1] - spot[0] < need:
            continue
        moved = Mesh()
        x = spot[0] + need / 2
        moved.add(m, (x, WALK, DEPTH))
        spot[0] += need
        goods.append((moved, x, DEPTH + 0.5, need / 2))
    if f["tables"] and f["tables"][1]:
        col, n = rgb(f["tables"][0]), int(f["tables"][1])
        cols = max(1, min(n, int(w / 1.9)))
        z0 = 3.0 if n > 2 else 1.55
        for k in range(n):
            x = -w / 2 + w * (k % cols + 0.5) / cols
            z = z0 + (k // cols) * 1.75
            m = Mesh()
            table_set(m, x, z, col, rng)
            out.append((m, x, z, 0.95))
    if f["umbrella"]:
        col, n, open_ = f["umbrella"]
        for k in range(int(n)):
            x = -w / 2 + w * (k + 0.5) / n
            m = Mesh()
            umbrella(m, x, 3.0 + 0.87 if f["tables"] and f["tables"][1] > 4 else 3.0, rgb(col), open_, rng)
            out.append((m, x, 3.4, 0.35))
    return goods, out


def far_front(f, w=None, door_x=None) -> Mesh:
    """Ferne Stufe: Wand, Scheiben, Schildband und Markise als wenige große Flächen in denselben Farben."""
    m, probe = Mesh(), Mesh()
    w, _, dx, dw, spans = layout(f, w, door_x)
    col, fr = rgb(f["base"][1]), rgb(f["frame"])
    _, inside = DISPLAY.get(f["kind"], ("home", (226, 216, 196)))
    y_top = sign(probe, f, w, random.Random("fern"))
    z = DEPTH

    def face(x0, x1, y0, y1, zz, c, glow=0.0, spill=0.25):
        m.poly([(x0, y0, zz), (x1, y0, zz), (x1, y1, zz), (x0, y1, zz)], c, glow, spill)
    face(-w / 2, w / 2, 0.0, HEAD, z, col)
    for s in (-1, 1):
        q = [(s * w / 2, 0, 0), (s * w / 2, 0, z), (s * w / 2, FASCIA, z), (s * w / 2, FASCIA, 0)]
        m.poly(q if s < 0 else q[::-1], shade(col, 0.8))
    if f["kind"] == VACANT:
        face(-w / 2 + 0.3, w / 2 - 0.3, WALK, HEAD, z + 0.02, rgb(f["shutter"][1]))
    else:
        for a, b in spans:
            face(a, b, SILL, HEAD, z + 0.01, fr)
            face(a + 0.07, b - 0.07, SILL + 0.08, HEAD - 0.07, z + 0.02, shade(inside, 0.72), 0.5, 0.0)
        if dw:
            face(dx - dw / 2, dx + dw / 2, WALK, HEAD, z + 0.01, shade(mix(inside, fr, 0.55), 0.8), 0.25, 0.0)
    kind, bg, fg, _ = f["sign"] if f["sign"] else (None, f["base"][1], "#222222", "sans")
    bg, fg = rgb(bg), rgb(fg)
    y0 = 2.72 if kind == "bigband" else HEAD
    face(-w / 2, w / 2, y0, FASCIA, z + 0.05, bg, 0.5 if kind in ("lightbox", "rainbow") else 0.12, 0.08)
    if kind:
        tw = min(w * 0.36, 0.13 * len(f["name"]))
        face(-tw, tw, 3.12, 3.36, z + 0.09, fg if kind != "patch" else mix(bg, fg, 0.6), 0.6, 0.0)
    m.poly([(-w / 2, FASCIA, z + 0.05), (w / 2, FASCIA, z + 0.05), (w / 2, FASCIA, 0), (-w / 2, FASCIA, 0)], shade(col, 0.9))
    if f["awning"]:
        out = 0.95 if f["awning"][0] == "canopy" else 1.35
        drop = 0.0 if out < 1 else 0.5
        c = f["awning"][1]
        c = mix(rgb(c[0]), rgb(c[1]), 0.5) if len(c) == 2 else rgb(c[0])
        top = [(-w / 2, y_top, z), (-w / 2, y_top - drop, z + out), (w / 2, y_top - drop, z + out), (w / 2, y_top, z)]
        m.poly(top, c, spill=0.05)
        m.poly([(p[0], p[1] - 0.02, p[2]) for p in top][::-1], shade(c, 0.7), spill=1.0)
        face(-w / 2, w / 2, y_top - drop - 0.2, y_top - drop, z + out, shade(c, 0.94))
    return m


def far_umbrella(m, x, z, col):
    """Schirm der fernen Stufe: vier Dreiecke."""
    top, r, y = (x, 2.95, z), 1.45, 2.35
    ring = [(x - r, y, z - r), (x - r, y, z + r), (x + r, y, z + r), (x + r, y, z - r)]
    for k in range(4):
        m.poly([ring[k], ring[(k + 1) % 4], top], shade(col, 1.0 - 0.07 * k), spill=0.1)


def packed(m, cx=0.0, cz=0.0):
    """Netz -> (Kopf, Bytes) in der Dateiform von oben."""
    v = np.asarray(m.v, np.float64) - np.asarray([cx, 0, cz])
    idx = np.asarray(m.i, np.int64).reshape(-1, 3)
    n = len(v)
    # Vierecke erkennen: (a, a+1, a+2), (a, a+2, a+3), deren Ecken sonst niemand nutzt
    uses = np.bincount(idx.ravel(), minlength=n + 4)
    a = idx[:-1, 0]
    quad = ((idx[:-1, 1] == a + 1) & (idx[:-1, 2] == a + 2) & (idx[1:, 0] == a) & (idx[1:, 1] == a + 2) & (idx[1:, 2] == a + 3)
            & (uses[a] == 2) & (uses[a + 1] == 1) & (uses[a + 2] == 2) & (uses[a + 3] == 1))
    q = np.flatnonzero(quad)
    first = idx[q, 0]
    in_quad = np.zeros(n, bool)
    for k in range(4):
        in_quad[first + k] = True
    rest_v = np.flatnonzero(~in_quad)
    order = np.concatenate([(first[:, None] + np.arange(4)).ravel(), rest_v])
    new = np.empty(n, np.int64)
    new[order] = np.arange(n)
    keep = np.ones(len(idx), bool)
    keep[q] = keep[q + 1] = False
    rest = new[idx[keep][:, [0, 2, 1]]].astype(np.uint16)                  # Godot: im Uhrzeigersinn = vorn
    if n > 65535:
        raise SystemExit("Zelle mit mehr als 65535 Ecken: CELL verkleinern")
    v = v[order]
    lo = np.floor(v.min(0) * 100) / 100
    size = np.maximum(np.ceil((v.max(0) - lo) * 100) / 100, 0.01)
    pos = np.zeros((n, 4), np.uint16)
    pos[:, :3] = np.round((v - lo) / size * 65535)
    attr = np.hstack([np.asarray(m.c, np.uint8), np.asarray(m.e, np.uint8)])[order]
    blob = brotli.compress(pos.tobytes() + attr.tobytes() + rest.tobytes(), quality=11, lgwin=22)
    return {"n": n, "q": len(q), "i": rest.size, "box": [round(float(x), 2) for x in (*lo, *size)]}, blob


def write(path: Path, placed: list, items=None, far=(), tables=()) -> dict:
    """placed: [(Netz, x, z, Drehung)] in Godot-Koordinaten; sammelt je Zelle (48 m) ein Netz. far: dasselbe für die ferne Stufe; die Zelle kann
    als fünfter Wert dabeistehen (gleiche Zelle für nah und fern, auch wenn die Teile daneben stehen). tables: [x, z, [[x, z] je Stuhl]]."""
    cells: dict = {}
    for level, group in enumerate((placed, far)):
        for m, x, z, yaw, *cell in group:
            key = cell[0] if cell else (math.floor(x / CELL), math.floor(z / CELL))
            cells.setdefault(key, (Mesh(), Mesh()))[level].add(m, (x, 0.0, z), yaw)
    head, body, at = {"cells": [], "items": items or [], "tables": list(tables)}, [], 0

    def pack(m, cx=0.0, cz=0.0):
        nonlocal at
        info, blob = packed(m, cx, cz)
        body.append(blob)
        at += len(blob)
        return {**info, "at": at - len(blob), "len": len(blob)}
    for (i, j), (m, f) in sorted(cells.items()):
        cx, cz = (i + 0.5) * CELL, (j + 0.5) * CELL
        head["cells"].append({"x": cx, "z": cz, "near": pack(m, cx, cz), "far": pack(f, cx, cz) if f.n else None,
                              "solid": [[round(v, 2) for v in q] for q in m.solid]})
    for it in head["items"]:
        for key in ("gate", "goods"):
            if isinstance(it.get(key), Mesh):
                m = it[key]
                it[key] = {**pack(m), "solid": [[round(v, 2) for v in q] for q in m.solid]} if m.n else None
    h = json.dumps(head, ensure_ascii=False, separators=(",", ":")).encode()
    h += b" " * (-len(h) % 4)
    path.write_bytes(struct.pack("<I", len(h)) + h + b"".join(body))
    return {"cells": len(cells), "tris": sum(len(m.i) // 3 for m, _ in cells.values()), "far_tris": sum(len(f.i) // 3 for _, f in cells.values()),
            "bytes": path.stat().st_size}


def load_fronts() -> list[dict]:
    return json.loads((DATA / "shop_fronts.json").read_text(encoding="utf-8"))["fronts"]


def joined(parts) -> Mesh:
    m = Mesh()
    for p, _, _, _ in parts:
        m.add(p)
    return m


ROW = 44.0          # Musterzeile: so lang ist eine Reihe (m), die Reihen liegen ROW_STEP hintereinander
ROW_STEP = 26.0


def main():
    fronts = load_fronts()
    soll = {}
    for e in json.loads((DATA.parents[1] / "docs/recherche/laeden-soll.json").read_text(encoding="utf-8"))["laeden"]:
        soll[e["spielname"]] = e.get("foto")
    show = [f for f in fronts if f["square"] or soll.get(f["name"])]
    plain = [f for f in fronts if f not in show]
    show += plain[::max(1, len(plain) // 24)][:24]         # dazu ein Querschnitt der übrigen
    show.append({**show[0], "key": "leer-1", "name": "Zu vermieten", "kind": VACANT, "sign": None, "blade": None, "awning": None, "umbrella": None,
                 "tables": None, "goods": [], "shutter": ["roll", "#7d7f80", "night"], "tags": 5, "w": 6.5})
    placed, items, x, row, tris = [], [], 0.0, 0, []
    for f in show:
        w = max(3.2, min(f["w"], 12.0))
        if x + w > ROW:
            x, row = 0.0, row + 1
        m, info = front(f, w)
        x += w / 2
        z = row * ROW_STEP
        placed.append((m, x, z, 0.0))
        goods, tables = outside(f, w)
        for part, _, _, _ in tables:
            placed.append((part, x, z, 0.0))
        items.append({"key": f["key"], "name": f["name"], "kind": f["kind"], "x": round(x, 2), "z": z, "yaw": 0.0, "w": round(w, 2),
                      "door_x": info["door_x"], "gate": gate(f, w), "goods": joined(goods)})
        tris.append(len(m.i) // 3)
        x += w / 2 + 0.3
    corner = next(f for f in fronts if f["kind"] == "feinkost" and "crates" in f["goods"])       # Eckladen: zwei Fronten, eine Markise über Eck
    row += 1
    for part, yaw, at in (("r", 0.0, (6.0, row * ROW_STEP + 6.5)), ("l", math.pi / 2, (12.0, row * ROW_STEP + 0.5))):
        f = {**corner, "key": f"ecke-{part}", "corner": part, "blade": None}
        placed.append((front(f, 12.0)[0], at[0], at[1], yaw))
        items.append({"key": f["key"], "name": f["name"], "kind": f["kind"], "x": at[0], "z": at[1], "yaw": round(yaw, 4), "w": 12.0, "door_x": 0.0,
                      "gate": gate(f, 12.0), "goods": joined(outside(f, 12.0)[0])})
    print(write(DATA / "shop_fronts_demo.bin", placed, items), f"{len(items)} Fronten in {row + 1} Reihen, Dreiecke je Front: Mittel {sum(tris) / len(tris):.0f}, größte {max(tris)}")


if __name__ == "__main__":
    main()
