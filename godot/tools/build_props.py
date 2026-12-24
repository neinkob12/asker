#!/usr/bin/env python3
"""Straßenmöbel für das Godot-Spiel, neu gezeichnet mit Rundungen, Fasen, Schrauben und Farben (Auftrag 59).

    python3 godot/tools/build_props.py            # baut assets/props/furniture.glb (ruft export_models.export_furniture)
    python3 godot/tools/build_props.py --probe    # nur Maße und Dreiecke

Jedes Modell hier ersetzt das gleichnamige aus dem Browser-Spiel (`export_models.py`), was hier fehlt, bleibt das alte. Maße und Ursprung
bleiben gleich (Kollision, Tragen und Aufstellung hängen daran): Boden y = 0, vorn +z. Keine Marken, Schilder nur mit Bildzeichen.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, str(Path(__file__).parent))
from propkit import Prop, arc3, disc, fillet, lin, rot, rrect  # noqa: E402

MODELS = {}
IRON = "#26332e"            # Gusseisen, dunkelgrün
ANTHRA = "#2b2e31"
ZINC = "#8d9396"
STEEL = "#a9afb3"
WHITE = "#e9e8e2"
RED = "#b3161b"
BLUE = "#12489a"
YELLOW = "#f0b400"
BLACK = "#121314"


def model(fn):
    MODELS[fn.__name__] = fn
    return fn


def screws(p, pts, r=0.006, color=ZINC, axis="z", depth=0.004):
    for c in pts:
        p.lathe("metal", [(r, 0), (r, depth * 0.7), (0, depth)], color, 6, 20, c, axis)


# ------------------------------------------------------------------------------------------------ Tonnen und Abfall

@model
def bin240(p):
    """Mülltonne, 240 Liter: konischer Korpus mit Rippen, gewölbter Deckel mit Griffen, Achse, Räder mit Speichen. Vorn ist −x (Griff bei +x)."""
    body, dark = "#3a4043", "#25282a"
    lid = "#1c4f8f"
    p.rbox("plastic", (-0.03, 0.51, 0), (0.60, 0.84, 0.50), body, 0.035, 2, taper=(1.24, 1.16))
    p.rbox("plastic", (-0.03, 0.935, 0), (0.77, 0.07, 0.62), body, 0.018, 2)             # Kragen
    p.rbox("plastic", (-0.03, 0.90, 0), (0.755, 0.02, 0.60), dark, 0.008)
    for z in (-0.17, -0.06, 0.06, 0.17):                                                 # Rippen vorn
        p.rbox("plastic", (-0.372, 0.60, z), (0.020, 0.50, 0.022), body, 0.008, turn=rot(roll=4.6))
    for s in (-1, 1):                                                                    # Seitensicken
        for x in (-0.17, 0.10):
            p.rbox("plastic", (x, 0.55, s * 0.272), (0.10, 0.56, 0.016), "#33393c", 0.007, turn=rot(pitch=s * 2.6))
    p.rbox("plastic", (-0.335, 0.955, 0), (0.06, 0.05, 0.34), body, 0.015)               # Kammleiste für den Müllwagen
    # Deckel: drei Schichten, leicht gewölbt
    p.rbox("plastic", (-0.02, 0.992, 0), (0.80, 0.045, 0.645), lid, 0.02, 2)
    p.rbox("plastic", (-0.02, 1.022, 0), (0.74, 0.05, 0.585), lid, 0.024, 2, taper=(0.92, 0.9))
    p.rbox("plastic", (-0.02, 1.045, 0), (0.50, 0.03, 0.36), lid, 0.014, 2, taper=(0.95, 0.94))
    for z in (-0.18, 0.18):                                                              # Deckelgriffe vorn
        p.rbox("plastic", (-0.405, 1.008, z), (0.05, 0.022, 0.15), lid, 0.01, 2)
    # Griffstange hinten
    for z in (-0.24, 0.0, 0.24):
        p.rbox("plastic", (0.375, 0.985, z), (0.09, 0.055, 0.035), body, 0.012)
    p.tube("plastic", [(0.418, 0.99, -0.27), (0.418, 0.99, 0.27)], 0.017, body, 10)
    for z in (-0.15, 0.15):
        p.lathe("plastic", [(0.0, -0.05), (0.026, -0.05), (0.026, 0.05), (0.0, 0.05)], dark, 10, 40, (0.36, 1.03, z), "z")
    # Achse und Räder
    p.tube("metal", [(0.29, 0.10, -0.29), (0.29, 0.10, 0.29)], 0.011, ZINC, 8)
    for s in (-1, 1):
        prof = [(0.03, -0.018), (0.068, -0.018), (0.072, -0.022), (0.094, -0.022), (0.10, -0.014), (0.10, 0.014), (0.094, 0.022), (0.072, 0.022), (0.068, 0.018), (0.03, 0.018)]
        p.lathe("rubber", prof, "#161718", 22, 30, (0.29, 0.10, s * 0.268), "z")
        p.lathe("plastic", [(0.034, -0.024), (0.034, 0.024), (0.022, 0.032), (0, 0.032)], "#4b5154", 12, 40, (0.29, 0.10, s * 0.268), "z")
        for k in range(6):
            a = math.pi * 2 * k / 6
            p.rbox("plastic", (0.29 + 0.05 * math.cos(a), 0.10 + 0.05 * math.sin(a), s * 0.268), (0.05, 0.012, 0.03), "#3b4043", 0.004, 0, turn=rot(roll=math.degrees(a)))
        p.rbox("plastic", (0.24, 0.13, s * 0.22), (0.16, 0.13, 0.03), body, 0.012)
    for z in (-0.18, 0.18):
        p.rbox("plastic", (-0.26, 0.06, z), (0.10, 0.12, 0.07), body, 0.015)
    p.place((-0.392, 0.76, 0.0), rot(yaw=-90) @ rot(pitch=-4.6))                          # Aufkleber vorn: Papierpfeile
    p.sheet("print", rrect(0.17, 0.11, 0.01), 0.010, WHITE)
    p.sheet("print", unary_union([box(-0.06, 0.018, 0.02, 0.028), Polygon([(0.02, 0.008), (0.06, 0.023), (0.02, 0.038)]),
                                  box(-0.02, -0.028, 0.06, -0.018), Polygon([(-0.02, -0.038), (-0.06, -0.023), (-0.02, -0.008)])]), 0.0125, BLUE)
    p.place()


def _oval(rx, rz, n=44, e=2.35):
    """Ringpunkte (x, z) und Normalen einer etwas kantigen Ellipse."""
    t = np.linspace(0, 2 * math.pi, n, endpoint=False)
    c, s = np.sin(t), np.cos(t)
    q = np.c_[rx * np.sign(c) * np.abs(c) ** (2 / e), rz * np.sign(s) * np.abs(s) ** (2 / e)]
    d = np.roll(q, -1, axis=0) - np.roll(q, 1, axis=0)
    nn = np.c_[-d[:, 1], d[:, 0]]
    nn *= np.sign((nn * q).sum(axis=1))[:, None]
    return q, nn / np.linalg.norm(nn, axis=1, keepdims=True)


def _band(p, mat, q, nn, low, high, color, n_low=None):
    """Senkrechte Wand entlang eines geschlossenen Rings (x, z); `low`, `high` = Höhe je Punkt."""
    m = len(q)
    low, high = np.broadcast_to(low, m), np.broadcast_to(high, m)
    pos = np.r_[np.c_[q[:, 0], low, q[:, 1]], np.c_[q[:, 0], high, q[:, 1]]]
    nrm = np.tile(np.c_[nn[:, 0], np.zeros(m), nn[:, 1]], (2, 1))
    tri = [t for i in range(m) for t in ((i, (i + 1) % m, (i + 1) % m + m), (i, (i + 1) % m + m, i + m))]
    p.add(mat, pos, nrm, tri, color)


def _slab(p, mat, poly, top, slope, color):
    """Fläche über dem Grundriss (x, z) auf der schrägen Ebene y = top + slope * z, schaut nach oben."""
    q = Prop("x")
    q.sheet(mat, poly, 0.0, color)
    for v, _, tri, _, _ in q.parts[mat]:
        p.add(mat, np.c_[v[:, 0], top + slope * v[:, 1], v[:, 1]], np.tile((0, 1, -slope), (len(v), 1)), tri, color)


@model
def litter(p):
    """Kölner Straßenmülleimer nach Foto: ovaler Körper aus gebürstetem Edelstahl auf einem Standfuß, schräge Haube mit rundem Einwurf nach vorn
    (+z), Grat mit zwei Scharnieren, dahinter die Tür mit Fuge und Schloss, im Einwurf der graue Müllsack. Ohne Schrift und Aufkleber."""
    steel, dull = "#949592", "#828381"
    ridge, top = -0.085, 1.050                                                           # Grat: Tiefe und Höhe
    front, back = -0.74, 0.62                                                            # Gefälle nach vorn und hinten
    height = lambda z: np.where(z > ridge, top + front * (z - ridge), top + back * (z - ridge))
    p.lathe("metal", [(0.105, 0), (0.105, 0.010), (0.075, 0.014), (0.062, 0.05), (0.052, 0.20), (0.050, 0.292)], "#5f615f", 18, 34)
    screws(p, [(0.088 * math.cos(a), 0.010, 0.088 * math.sin(a)) for a in (0.8, 2.36, 3.93, 5.5)], 0.008, STEEL, "y", 0.010)
    q, nn = _oval(0.205, 0.255)
    # Ein Ringpunkt sitzt genau auf dem Grat, sonst schneidet die Wand die Kante ab
    for sgn in (-1, 1):
        k = min((i for i in range(len(q)) if q[i, 0] * sgn > 0), key=lambda i: abs(q[i, 1] - ridge))
        q[k, 1] = ridge
    _band(p, "metal", q * 0.985, nn, 0.284, 0.292, dull)
    _band(p, "metal", q, nn, 0.290, height(q[:, 1]), steel)
    _slab(p, "metal", Polygon(q * 0.985), 0.284, 0.0, dull)
    pos = np.c_[q[:, 0] * 0.985, np.full(len(q), 0.284), q[:, 1] * 0.985]                # Unterseite
    p.add("metal", np.r_[pos, [(0, 0.284, 0)]], np.tile((0, -1, 0), (len(q) + 1, 1)), [(i, (i + 1) % len(q), len(q)) for i in range(len(q))], dull)
    # Haube: vorn mit Einwurf, hinten geschlossen, beide mit überstehendem Rand
    rim = Polygon(q).buffer(0.007, 6)
    hole = Polygon(q).buffer(-0.046, 8).intersection(box(-1, ridge + 0.055, 1, 1)).buffer(-0.022, 6).buffer(0.022, 6)
    t = 0.010
    fr, bk = rim.intersection(box(-1, ridge, 1, 1)), rim.intersection(box(-1, -1, 1, ridge))
    _slab(p, "plastic", fr.difference(hole), top + t - front * ridge, front, "#8b8d8c")
    _slab(p, "plastic", bk, top + t - back * ridge, back, "#8b8d8c")
    r = np.array(shapely.segmentize(rim, 0.03).exterior.coords)[:-1]
    d = np.roll(r, -1, axis=0) - np.roll(r, 1, axis=0)
    rn = np.c_[d[:, 1], -d[:, 0]]
    rn *= np.sign((rn * r).sum(axis=1))[:, None]
    rn /= np.linalg.norm(rn, axis=1, keepdims=True)
    _band(p, "metal", r, rn, height(r[:, 1]) - 0.006, height(r[:, 1]) + t, dull)
    # Einwurf: umgelegter Rand, darin der Müllsack in Falten, unten dunkel
    h = np.array(shapely.segmentize(hole, 0.016).exterior.coords)[:-1]
    mid = h.mean(axis=0)
    hd = np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)                                  # senkrecht zum Rand, zur Mitte hin
    inn = np.c_[hd[:, 1], -hd[:, 0]]
    inn *= np.sign((inn * (mid - h)).sum(axis=1))[:, None]
    inn /= np.linalg.norm(inn, axis=1, keepdims=True)
    _band(p, "metal", h, inn, height(h[:, 1]) - 0.012, height(h[:, 1]) + t, dull)
    m = len(h)
    fold = 0.010 * np.sin(np.arange(m) * 2 * math.pi * 9 / m) + 0.005 * np.sin(np.arange(m) * 2 * math.pi * 23 / m + 1.0)
    rows, cols = [], []
    for depth, inset, shade in ((0.006, -0.004, 0.62), (0.05, 0.012, 0.50), (0.12, 0.030, 0.30), (0.20, 0.055, 0.10)):
        pt = h + inn * (inset + fold * min(depth / 0.05, 1.0))[:, None]
        rows.append(np.c_[pt[:, 0], height(h[:, 1]) + (float(height(mid[1])) - height(h[:, 1])) * min(depth / 0.2, 1.0) * 0.6 - depth, pt[:, 1]])
        cols.append(np.array(lin("#c3c8ca"))[None, :] * (shade * (1.0 + 18.0 * fold))[:, None])
    k = len(rows)
    tri = [t3 for j in range(k - 1) for i in range(m) for t3 in ((j * m + i, j * m + (i + 1) % m, (j + 1) * m + i), (j * m + (i + 1) % m, (j + 1) * m + (i + 1) % m, (j + 1) * m + i))]
    fn = np.clip(np.gradient(fold) * 60.0, -0.7, 0.7)[:, None] * np.c_[-inn[:, 1], inn[:, 0]] + inn
    bag = np.tile(np.c_[fn[:, 0], np.full(m, 0.25), fn[:, 1]], (k, 1))
    for sgn in (1, -1):                                                                  # beidseitig: in den Ecken schlagen die Falten um
        p.add("plastic", np.concatenate(rows), sgn * bag, tri, np.clip(np.concatenate(cols), 0.004, 1.0))
    low = rows[-1]
    p.add("plastic", np.r_[low, [(mid[0], low[:, 1].mean() - 0.03, mid[1])]], np.tile((0, 1, 0), (m + 1, 1)), [(i, (i + 1) % m, m) for i in range(m)], "#0d0f10")
    # Fuge der Tür über beide Seiten, Schloss, Scharniere am Grat
    for sgn in (-1, 1):
        k = max((i for i in range(len(q)) if abs(q[i, 1] - ridge) < 1e-9 and q[i, 0] * sgn > 0), key=lambda i: abs(q[i, 0]))
        x = q[k, 0]
        p.rbox("metal", (x + sgn * 0.0005, 0.667, ridge), (0.004, 0.752, 0.0035), "#1d1f1f", 0.0005, 0)
        p.rbox("metal", (x + sgn * 0.001, 0.667, ridge - 0.0065), (0.006, 0.752, 0.009), "#a2a4a3", 0.0015, 0)
    x = 0.2045
    p.lathe("metal", [(0.0135, 0.0), (0.0135, 0.0025), (0.0105, 0.003)], "#a2a4a3", 14, 40, (x - 0.001, 0.905, -0.030), axis="x")
    p.lathe("rubber", [(0.0108, 0.0), (0.0108, 0.0022), (0, 0.0022)], BLACK, 12, 40, (x - 0.001, 0.905, -0.030), axis="x")
    tilt = math.degrees(math.atan(-front))
    for sx in (-0.095, 0.095):
        p.rbox("metal", (sx, top + t + 0.004 + front * 0.022, ridge + 0.022), (0.050, 0.008, 0.042), dull, 0.002, 0, turn=rot(pitch=tilt))
        p.tube("metal", [(sx - 0.027, top + t + 0.005, ridge), (sx + 0.027, top + t + 0.005, ridge)], 0.0075, "#5f615f", 8)


@model
def litter_park(p):
    """Kölner Parkmülleimer nach Foto: runder Korb aus grünem Gitterrost um einen dunklen Innenbehälter, kegelige Haube mit runder Öffnung, Müll
    schaut heraus; steht auf einer Betonplatte."""
    green, dark = "#113b2f", "#0e2f26"
    y0 = 0.055                                                                           # Oberkante der Platte
    p.rbox("stone", (0, y0 / 2 - 0.05, 0), (0.60, y0 + 0.10, 0.60), "#98958b", 0.012, 1)
    r, y1 = 0.228, 0.745
    p.lathe("plastic", [(0.0, y0 + 0.03), (0.196, y0 + 0.03), (0.196, y1 + 0.02)], "#14191a", 24, 40)
    seg = 32
    turn = round(2 * math.pi * r / 0.027) * 0.027                                        # Maschen gehen rundherum auf
    rows = round((y1 - y0 - 0.02) / 0.027)
    for layer, rr in ((0, r), (0, r - 0.007), (1, r - 0.0025)):
        pos, nn, uv, tri = [], [], [], []
        for i in range(seg + 1):
            a = 2 * math.pi * i / seg
            for y, v in ((y0 + 0.02, 0.0), (y1, rows * 0.027)):
                pos.append((rr * math.sin(a), y, rr * math.cos(a)))
                nn.append((math.sin(a), 0, math.cos(a)))
                uv.append((20.0 + 10.0 * layer + turn * i / seg, v))
        for i in range(seg):
            tri += [(2 * i, 2 * i + 2, 2 * i + 3), (2 * i, 2 * i + 3, 2 * i + 1)]
        p.add("grid", pos, nn, tri, green, np.array(uv))
    p.lathe("paint", [(r - 0.012, y0), (r + 0.004, y0), (r + 0.004, y0 + 0.022), (r - 0.012, y0 + 0.022)], dark, 28, 40)
    # Haube: senkrechter Rand, Kegel, gerollte Kante um die Öffnung
    p.lathe("paint", [(r + 0.002, y1 - 0.012), (r + 0.012, y1 - 0.012), (r + 0.014, y1 + 0.028), (r + 0.008, y1 + 0.040), (0.128, y1 + 0.128), (0.118, y1 + 0.135),
                      (0.108, y1 + 0.131), (0.105, y1 + 0.120)], green, 32, 34)
    p.lathe("paint", [(0.105, y1 + 0.121), (0.112, y1 + 0.09), (0.19, y1 + 0.03)], BLACK, 24, 60)
    p.lathe("plastic", [(0.190, y1 + 0.02), (0.12, y1 + 0.055), (0.05, y1 + 0.075), (0, y1 + 0.07)], "#23282b", 18, 60)
    # Müll: Papprolle, Becher, zerknülltes Papier
    p.place((-0.045, y1 + 0.03, 0.01), rot(pitch=-10) @ rot(yaw=20))
    p.lathe("plastic", [(0.026, 0.0), (0.026, 0.150)], "#a58a68", 14, 40)
    p.lathe("plastic", [(0.0235, 0.150), (0.0235, 0.09), (0, 0.09)], "#4a3b2a", 14, 40)
    p.place((0.045, y1 + 0.045, 0.030), rot(pitch=38) @ rot(yaw=-30))
    p.lathe("plastic", [(0, 0), (0.028, 0.0), (0.037, 0.085), (0.040, 0.088), (0.036, 0.092)], "#cfcabd", 14, 40)
    p.lathe("plastic", [(0.035, 0.09), (0.028, 0.01), (0, 0.01)], "#5b4632", 14, 60)
    p.place()
    for c, s, col in (((0.02, y1 + 0.080, -0.045), 0.062, "#b9b6ac"), ((-0.035, y1 + 0.072, 0.062), 0.05, "#9c2f27")):
        p.rbox("print", c, (s, s * 0.7, s * 0.9), col, 0.012, 1, turn=rot(yaw=37, pitch=24))


@model
def glasscont(p):
    """Altglas-Glocke: Kunststoffglocke mit Naht, Einwürfen mit Gummilippe, Kranöse, Sockel, Schild mit Flasche."""
    green, dark = "#2f6a3f", "#23272a"
    p.lathe("plastic", [(0.0, 0.0), (0.67, 0.0), (0.695, 0.02), (0.695, 0.13), (0.675, 0.15)], dark, 36, 32)
    prof = [(0.675, 0.15), (0.69, 0.20), (0.69, 1.10), (0.675, 1.27), (0.625, 1.45), (0.54, 1.60), (0.42, 1.715), (0.33, 1.765)]
    p.lathe("plastic", prof, green, 36, 40)
    p.lathe("plastic", [(0.33, 1.755), (0.345, 1.775), (0.335, 1.81), (0.24, 1.86), (0.12, 1.885), (0, 1.89)], "#275a35", 28, 40)
    for y in (0.24, 0.78, 1.08):
        p.lathe("plastic", [(0.688, y - 0.02), (0.699, y - 0.01), (0.699, y + 0.01), (0.688, y + 0.02)], green, 36, 60)
    for k in range(4):                                                                   # senkrechte Nähte
        a = math.radians(45 + 90 * k)
        pts = [((r + 0.002) * math.sin(a), y, (r + 0.002) * math.cos(a)) for r, y in prof]
        p.tube("plastic", pts, 0.012, "#2a5f39", 6)
    for k in (0, 1, 2, 3):                                                               # Einwürfe
        tilt = rot(pitch=-20)
        c = rot(yaw=90 * k) @ np.array([0, 1.345, 0.655])
        p.place(c, rot(yaw=90 * k) @ tilt)
        p.lathe("plastic", [(0.135, -0.05), (0.135, 0.025), (0.122, 0.04), (0.100, 0.04), (0.092, 0.03), (0.092, 0.005)], "#2a5f39", 24, 50, axis="z")
        p.lathe("rubber", [(0.094, 0.012), (0.0, 0.004)], BLACK, 24, 50, axis="z")
        for j in range(6):
            t = math.pi * j / 3
            p.rbox("rubber", (0.05 * math.cos(t), 0.05 * math.sin(t), 0.014), (0.085, 0.006, 0.006), "#2c2f31", 0.002, 0, turn=rot(roll=math.degrees(t)))
    p.place()
    p.tube("metal", arc3((0, 1.93, 0), 0.075, -40, 220, 14), 0.014, ZINC, 8)
    p.tube("metal", [(0, 1.86, 0), (0, 1.90, 0)], 0.04, ZINC, 12)
    # Schild folgt der Rundung
    n = 10
    bottle = unary_union([rrect(0.11, 0.20, 0.03, (0, -0.05)), Polygon([(-0.055, 0.03), (0.055, 0.03), (0.02, 0.10), (-0.02, 0.10)]), box(-0.02, 0.09, 0.02, 0.17), rrect(0.055, 0.02, 0.005, (0, 0.17))])
    for poly, col, off in ((rrect(0.46, 0.44, 0.03), WHITE, 0.005), (bottle, green, 0.0085)):
        q = Prop("tmp")
        for k in range(n):
            strip = poly.intersection(box(-0.25 + 0.05 * k, -1, -0.20 + 0.05 * k, 1))
            if not strip.is_empty:
                q.sheet("print", strip, 0, col)
        for pos, nrm, tri, c, _ in q.parts["print"]:
            a = pos[:, 0] / 0.69
            r = 0.69 + off
            p.add("print", np.column_stack([r * np.sin(a), pos[:, 1] + 0.52, r * np.cos(a)]), np.column_stack([np.sin(a), a * 0, np.cos(a)]), tri, c)
    p.place()


@model
def litterstation(p):
    """Zwei Wertstoffsäulen im Rohrrahmen."""
    for x, col, lid in ((-0.31, "#4c5256", "#33383b"), (0.29, "#1d56a0", "#17457f")):
        p.lathe("plastic", [(0.0, 0.10), (0.20, 0.10), (0.22, 0.125), (0.235, 0.80), (0.245, 0.81), (0.245, 0.835)], col, 26, 35, (x, 0, 0))
        p.lathe("plastic", [(0.235, 0.835), (0.25, 0.84), (0.255, 0.86), (0.25, 0.90), (0.20, 0.965), (0.10, 0.99), (0, 0.995)], lid, 26, 42, (x, 0, 0))
        for y in (0.3, 0.55):
            p.lathe("plastic", [(0.228, y - 0.012), (0.24, y - 0.006), (0.24, y + 0.006), (0.23, y + 0.012)], col, 26, 60, (x, 0, 0))
        p.place((x, 0.915, 0.215), rot(pitch=-42))
        p.lathe("rubber", [(0.085, 0.0), (0.085, 0.022), (0.065, 0.024), (0.06, 0.012), (0, 0.012)], BLACK, 20, 50, axis="z")
        p.place((x, 0.67, 0.236), rot(pitch=-1))
        p.sheet("print", rrect(0.16, 0.13, 0.012), 0.006, WHITE)
        p.sheet("print", unary_union([rrect(0.05, 0.075, 0.006), box(-0.034, 0.045, 0.034, 0.052)]), 0.0085, col)
        p.place()
    path = [(-0.62, 0.03, -0.18), (-0.62, 1.04, -0.18)] + arc3((-0.55, 1.05, -0.18), 0.07, 180, 90, 5) + arc3((0.53, 1.05, -0.18), 0.07, 90, 0, 5) + [(0.60, 0.03, -0.18)]
    p.tube("paint", path, 0.022, ANTHRA, 10)
    for x in (-0.62, 0.60):
        p.tube("paint", [(x, 0.045, -0.24), (x, 0.045, 0.26)], 0.024, ANTHRA, 10)
        for z in (-0.22, 0.24):
            p.lathe("metal", [(0.055, 0.0), (0.055, 0.01), (0.03, 0.022), (0.026, 0.035)], ZINC, 14, 40, (x, 0, z))
    p.tube("paint", [(-0.62, 0.12, -0.18), (0.60, 0.12, -0.18)], 0.018, ANTHRA, 8)
    p.rbox("plastic", (0, 1.13, -0.18), (0.52, 0.045, 0.17), "#3b4043", 0.016, 2)


# ------------------------------------------------------------------------------------------------ Poller, Bügel, Hydrant, Kasten

@model
def bollard(p):
    """Kölner Poller: Gusskörper mit Ringen, Kugelkopf, Reflexband."""
    p.lathe("paint", [(0.098, 0), (0.098, 0.03), (0.09, 0.045), (0.074, 0.06), (0.066, 0.09), (0.066, 0.66), (0.072, 0.67), (0.076, 0.685), (0.072, 0.70), (0.062, 0.71),
                      (0.060, 0.75), (0.066, 0.765), (0.074, 0.79), (0.077, 0.82), (0.072, 0.855), (0.055, 0.882), (0.03, 0.896), (0, 0.90)], ANTHRA, 22, 40)
    p.lathe("print", [(0.0655, 0.54), (0.0685, 0.543), (0.0685, 0.617), (0.0655, 0.62)], WHITE, 22, 40)
    p.lathe("print", [(0.0685, 0.566), (0.0710, 0.568), (0.0710, 0.592), (0.0685, 0.594)], RED, 22, 40)
    screws(p, [(0.086 * math.cos(a), 0.043, 0.086 * math.sin(a)) for a in (0.8, 2.36, 3.93, 5.5)], 0.007, STEEL, "y", 0.008)


@model
def bikestand(p):
    """Anlehnbügel aus Rundrohr mit Querholm, Fußplatten und Schrauben."""
    r, w, h = 0.13, 0.43, 0.85
    path = [(-w, 0.01, 0), (-w, 0.35, 0), (-w, h - r, 0)] + arc3((-w + r, h - r, 0), r, 170, 90, 7) + arc3((w - r, h - r, 0), r, 90, 10, 7) + [(w, h - r, 0), (w, 0.35, 0), (w, 0.01, 0)]
    p.tube("metal", path, 0.0225, STEEL, 12)
    p.tube("metal", [(-w, 0.42, 0), (w, 0.42, 0)], 0.0165, STEEL, 10)
    for s in (-1, 1):
        p.lathe("metal", [(0.030, 0.40), (0.030, 0.44)], STEEL, 12, 40, (s * w, 0, 0))
        p.lathe("metal", [(0.055, 0), (0.055, 0.008), (0.05, 0.011), (0.028, 0.012), (0.026, 0.03)], ZINC, 18, 40, (s * (w - 0.025), 0, 0))
        screws(p, [(s * (w - 0.025) + 0.041 * math.cos(a), 0.010, 0.041 * math.sin(a)) for a in (0.8, 2.36, 3.93, 5.5)], 0.0075, "#c2c7ca", "y", 0.009)


@model
def hydrant(p):
    """Überflurhydrant: Säule mit Flanschen, Bolzen, zwei Abgängen mit Deckelkappen und Kette, Vierkant oben. Abgang groß bei +x."""
    red, metal = "#a81c1c", "#b9a24a"
    p.lathe("paint", [(0.158, 0), (0.158, 0.022), (0.15, 0.03), (0.105, 0.034), (0.092, 0.05), (0.088, 0.075), (0.088, 0.30), (0.094, 0.315), (0.125, 0.32), (0.128, 0.328), (0.128, 0.345),
                      (0.125, 0.353), (0.094, 0.358), (0.090, 0.375), (0.090, 0.64), (0.10, 0.655), (0.104, 0.675), (0.10, 0.70), (0.088, 0.735), (0.062, 0.765), (0.034, 0.78), (0.032, 0.80)], red, 26, 36)
    p.lathe("paint", [(0.092, 0.60), (0.0955, 0.603), (0.0955, 0.631), (0.092, 0.634)], WHITE, 26, 60)
    p.rbox("metal", (0, 0.828, 0), (0.044, 0.06, 0.044), metal, 0.006)
    p.lathe("metal", [(0.034, 0.795), (0.034, 0.806), (0.02, 0.812)], metal, 14, 40)
    for n, rad, y, d in ((10, 0.132, 0.03, 0.016), (8, 0.110, 0.353, 0.014)):
        screws(p, [(rad * math.cos(2 * math.pi * k / n), y, rad * math.sin(2 * math.pi * k / n)) for k in range(n)], 0.010, ZINC, "y", d)
    def outlet(turn, reach, r):
        p.place((0, 0.53, 0), turn)
        p.lathe("paint", [(r * 0.95, 0.07), (r * 0.95, reach - 0.055), (r * 1.18, reach - 0.05), (r * 1.18, reach - 0.036)], red, 18, 40, axis="z")
        p.lathe("metal", [(r * 1.05, reach - 0.036), (r * 1.25, reach - 0.034), (r * 1.25, reach - 0.014), (r * 1.05, reach - 0.004), (0, reach - 0.002)], metal, 18, 40, axis="z")
        for a in (45, 135, 225, 315):
            t = math.radians(a)
            p.rbox("metal", (r * 1.25 * math.cos(t), r * 1.25 * math.sin(t), reach - 0.024), (0.02, 0.022, 0.016), metal, 0.004, 0, turn=rot(roll=a))
        p.place()
    outlet(rot(yaw=90), 0.25, 0.052)
    outlet(rot(yaw=0), 0.215, 0.040)
    outlet(rot(yaw=180), 0.215, 0.040)
    for s in (-1, 1):                                                                    # Ketten
        a, b = np.array([0.075, 0.45, s * 0.05]), np.array([0.05, 0.505, s * 0.20])
        pts = [a + (b - a) * t + np.array([0.03, -0.09, 0]) * 4 * t * (1 - t) for t in np.linspace(0, 1, 10)]
        p.tube("metal", pts, 0.0045, ZINC, 5)


@model
def mailbox(p):
    """Briefkasten am Pfosten: gerundete Haube, Einwurfklappe, Leerungsschild, Schloss, Horn als Bildzeichen fehlt bewusst (keine Marke)."""
    y0, w, d = 0.70, 0.325, 0.255
    p.lathe("metal", [(0.06, 0), (0.06, 0.01), (0.036, 0.022), (0.03, 0.035), (0.03, 0.74)], ZINC, 16, 40)
    h = 0.40
    side = Polygon([(-d / 2, 0), (d / 2, 0), (d / 2, h)] + [(d / 2 * math.cos(a), h + 0.13 * math.sin(a)) for a in np.linspace(0.15, math.pi - 0.15, 14)] + [(-d / 2, h)])
    p.place((0, y0, 0.0), rot(yaw=-90))
    p.plate("paint", side, -w / 2 + 0.008, w / 2 - 0.008, YELLOW, 0.012, crease=32)
    for s in (-1, 1):                                                                    # umlaufende Randwulst
        ring = [(x * 1.02, y, s * (w / 2 - 0.012)) for x, y in side.exterior.coords]
        p.tube("paint", ring, 0.007, "#d9a200", 6, cap=False)
    p.place((0, y0, 0))
    f = d / 2
    p.rbox("paint", (0, 0.385, f + 0.006), (0.27, 0.085, 0.022), "#d9a200", 0.008)        # Einwurf mit Klappe
    p.rbox("plastic", (0, 0.377, f + 0.016), (0.225, 0.028, 0.008), BLACK, 0.003)
    p.rbox("paint", (0, 0.405, f + 0.021), (0.25, 0.045, 0.012), YELLOW, 0.005, turn=rot(pitch=14))
    p.rbox("print", (0, 0.225, f + 0.003), (0.20, 0.13, 0.010), WHITE, 0.003)             # Leerungsschild
    for k in range(4):
        p.sheet("print", box(-0.085, 0.262 - k * 0.026, 0.02 + 0.015 * (k % 3), 0.270 - k * 0.026), f + 0.0105, "#30343a")
        p.sheet("print", box(0.055, 0.262 - k * 0.026, 0.085, 0.270 - k * 0.026), f + 0.0105, "#30343a")
    p.rbox("paint", (0, 0.09, f + 0.001), (0.27, 0.13, 0.008), "#eaae00", 0.003)          # Entnahmetür
    p.lathe("metal", [(0.014, 0), (0.014, 0.012), (0.010, 0.015), (0, 0.015)], STEEL, 14, 40, (0.105, 0.09, f + 0.004), "z")
    p.rbox("plastic", (0.105, 0.09, f + 0.0195), (0.003, 0.014, 0.002), BLACK, 0.0008)
    p.place()
    p.rbox("metal", (0, 0.705, 0), (0.16, 0.02, 0.16), ZINC, 0.006)


@model
def cabinet(p):
    """Schaltkasten: Betonsockel, zwei Türen mit Fuge, Lüftung, Scharniere, Drehgriff, Dach mit Tropfkante, Aufkleber."""
    c, c2 = "#a9aba0", "#9b9d93"
    p.rbox("stone", (0, 0.065, 0), (1.25, 0.13, 0.46), "#8c8a84", 0.012)
    p.rbox("paint", (0, 0.665, -0.005), (1.16, 1.09, 0.40), c, 0.012)
    p.rbox("paint", (0, 1.225, 0), (1.25, 0.045, 0.46), c2, 0.014, 2)
    p.rbox("paint", (0, 1.255, 0), (1.16, 0.045, 0.40), c2, 0.018, 2, taper=(0.96, 0.8))
    z = 0.195
    for s in (-1, 1):
        cx = s * 0.283
        p.rbox("paint", (cx, 0.665, z + 0.006), (0.545, 1.02, 0.020), c, 0.006)
        p.rbox("paint", (cx, 0.665, z + 0.014), (0.43, 0.42, 0.012), c, 0.005)           # Prägung
        for y0 in (0.225, 1.025):
            for k in range(6):
                p.rbox("paint", (cx, y0 + k * 0.019, z + 0.018), (0.30, 0.010, 0.014), c2, 0.004, 0, turn=rot(pitch=28))
                p.rbox("plastic", (cx, y0 + 0.008 + k * 0.019, z + 0.0152), (0.29, 0.007, 0.004), "#3a3c39", 0.001, 0)
        for y in (0.32, 0.67, 1.02):
            p.tube("metal", [(s * 0.558, y - 0.035, z + 0.014), (s * 0.558, y + 0.035, z + 0.014)], 0.010, ZINC, 8)
    p.rbox("plastic", (0, 0.665, z + 0.012), (0.012, 1.02, 0.006), "#2d2f2e", 0.002)
    p.rbox("metal", (0.06, 0.68, z + 0.022), (0.045, 0.15, 0.014), ZINC, 0.006)
    p.lathe("metal", [(0.017, 0), (0.017, 0.022), (0.012, 0.028), (0, 0.028)], STEEL, 12, 40, (0.06, 0.71, z + 0.026), "z")
    p.rbox("metal", (0.06, 0.675, z + 0.048), (0.018, 0.09, 0.012), STEEL, 0.005)
    tri = Polygon([(-0.055, 0), (0.055, 0), (0, 0.095)])
    p.place((-0.28, 0.80, z + 0.021))
    p.sheet("print", tri.buffer(0.006), 0, BLACK)
    p.sheet("print", tri, 0.0022, YELLOW)
    p.sheet("print", Polygon([(0.006, 0.066), (-0.014, 0.030), (0.0, 0.030), (-0.006, 0.006), (0.015, 0.040), (0.001, 0.040)]), 0.0044, BLACK)
    p.place((0.36, 0.60, z + 0.021), rot(roll=8))                                        # Aufkleber, erfunden
    p.sheet("print", disc(0.05, 20), 0, "#c23b6a")
    p.sheet("print", unary_union([disc(0.009, 10, (-0.017, 0.012)), disc(0.009, 10, (0.017, 0.012)), LineString([(-0.024, -0.010), (0, -0.024), (0.024, -0.010)]).buffer(0.004)]), 0.0024, WHITE)
    p.place((-0.44, 0.52, z + 0.0165), rot(roll=-5))
    p.sheet("print", rrect(0.12, 0.05, 0.006), 0, "#1e7a78")
    p.sheet("print", unary_union([box(-0.045 + 0.02 * k, -0.012, -0.033 + 0.02 * k, 0.012 - 0.006 * (k % 2)) for k in range(5)]), 0.0024, "#f2e6c2")
    p.place()


# ------------------------------------------------------------------------------------------------ Bänke, Stühle, Tische

@model
def bench(p):
    """Parkbank: Gusswangen mit geschwungener Lehne, gerundete Latten mit Schrauben, Armlehnen."""
    wood = ["#8a5a30", "#7f5129", "#926136", "#845530", "#8d5c33", "#7b4e28"]
    for x in (-0.72, 0.0, 0.72):
        back = [(x, 0.02, -0.285), (x, 0.20, -0.235), (x, 0.40, -0.215), (x, 0.60, -0.265), (x, 0.84, -0.325)]
        p.tube("paint", back, [0.024, 0.021, 0.022, 0.018, 0.014], IRON, 8)
        p.tube("paint", [(x, 0.405, -0.22), (x, 0.395, 0.0), (x, 0.41, 0.20), (x, 0.36, 0.245), (x, 0.20, 0.225), (x, 0.02, 0.245)], [0.02, 0.021, 0.02, 0.021, 0.019, 0.024], IRON, 8)
        p.tube("paint", [(x, 0.20, -0.235), (x, 0.17, 0.0), (x, 0.20, 0.225)], 0.013, IRON, 6)
        for z in (-0.285, 0.245):
            p.lathe("paint", [(0.045, 0), (0.045, 0.012), (0.026, 0.03)], IRON, 12, 45, (x, 0, z))
        if x:
            p.tube("paint", [(x, 0.62, -0.27), (x, 0.655, -0.16), (x, 0.645, 0.08), (x, 0.605, 0.19), (x, 0.50, 0.215), (x, 0.41, 0.20)], 0.014, IRON, 8)
    for k in range(5):                                                                   # Sitz
        z = -0.17 + k * 0.094
        y = 0.437 - 0.010 * math.sin(math.pi * k / 4)
        p.rbox("wood", (0, y, z), (1.80, 0.034, 0.078), wood[k % 6], 0.010, 1, turn=rot(pitch=(2 - k) * 2.2))
        screws(p, [(x, y + 0.0165, z) for x in (-0.72, 0, 0.72)], 0.009, STEEL, "y", 0.004)
    for k in range(4):                                                                   # Lehne
        t = k / 3
        y, z = 0.525 + 0.30 * t, -0.222 - 0.082 * t
        turn = rot(pitch=-14)
        p.rbox("wood", (0, y, z), (1.80, 0.074, 0.030), wood[(k + 2) % 6], 0.010, 1, turn=turn)
        screws(p, [(x, y + 0.004, z + 0.0145) for x in (-0.72, 0, 0.72)], 0.009, STEEL, "z", 0.004)


def _path_normals(path):
    """Normalen (z, y) eines Wegs, nach außen (oben, vorn)."""
    t = np.gradient(path, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    return np.column_stack([-t[:, 1], t[:, 0]]) * -1.0


def bench_grid(p, green="#173a31", dark="#122e27"):
    """Kölner Parkbank nach Fotos: zwei Wangen aus Flachstahl in einem Stück (Bein, Sitz, Lehne, Umbug, hinteres Bein), dazwischen eine Gittermatte,
    vorn und oben umgebogen. Die Drähte zeichnet der Shader; die Matte liegt in zwei Lagen, Längs- und Querdrähte, wie geschweißt."""
    half = 0.96                                                                          # Mitte der Wange
    w, t = 0.058, 0.022
    path = fillet([(0.262, -0.06, 0), (0.262, 0.438, 0.075), (-0.165, 0.408, 0.085), (-0.300, 0.822, 0.048), (-0.392, 0.790, 0.030), (-0.402, -0.06, 0)], 7)
    path = path[np.r_[True, np.linalg.norm(np.diff(path, axis=0), axis=1) > 1e-5]]
    nrm = _path_normals(path)
    c = 0.005                                                                            # gefaste Kanten
    sec = [(-w / 2, -t / 2 + c, -1, 0), (-w / 2, t / 2 - c, -1, 0), (-w / 2 + c, t / 2, 0, 1), (w / 2 - c, t / 2, 0, 1),
           (w / 2, t / 2 - c, 1, 0), (w / 2, -t / 2 + c, 1, 0), (w / 2 - c, -t / 2, 0, -1), (-w / 2 + c, -t / 2, 0, -1)]
    for s in (-1, 1):
        pos, nn, tri = [], [], []
        for (z, y), (nz, ny) in zip(path, nrm):
            for a, b, na, nb in sec:
                pos.append((s * half + a, y + ny * b, z + nz * b))
                nn.append((na, ny * nb, nz * nb))
        for k in range(len(path) - 1):
            for i in range(8):
                a, b = k * 8 + i, k * 8 + (i + 1) % 8
                tri += [(a, b, b + 8), (a, b + 8, a + 8)]
        p.add("paint", pos, nn, tri, green)
        for z, y, tilt in ((0.130, 0.404, 4), (-0.085, 0.389, 4)):                       # Halter der Matte, unter dem Sitz
            p.rbox("paint", (s * (half - 0.055), y, z), (0.085, 0.008, 0.038), dark, 0.002, 0, turn=rot(pitch=-tilt))
            screws(p, [(s * (half - 0.036), y - 0.010, z)], 0.008, ZINC, "y", 0.006)
        for y in (0.52, 0.70):                                                           # und hinter der Lehne
            z = -0.165 - 0.135 * (y - 0.408) / 0.414 - 0.016
            p.rbox("paint", (s * (half - 0.055), y, z), (0.085, 0.036, 0.008), dark, 0.002, 0, turn=rot(pitch=-18))
            screws(p, [(s * (half - 0.036), y, z - 0.008)], 0.008, ZINC, "z", 0.005)
    # Matte: folgt der Wange, vorn 9 cm nach unten, oben nach hinten
    mat = fillet([(0.268, 0.335, 0), (0.268, 0.443, 0.070), (-0.158, 0.413, 0.080), (-0.293, 0.826, 0.045), (-0.350, 0.806, 0.01), (-0.352, 0.800, 0)], 7)
    mat = mat[np.r_[True, np.linalg.norm(np.diff(mat, axis=0), axis=1) > 1e-5]]
    mn = _path_normals(mat)
    s_len = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(mat, axis=0), axis=1))]
    s_len *= round(s_len[-1] / 0.027) * 0.027 / s_len[-1]                                # geht glatt auf: außen läuft überall ein Draht
    x1 = 0.918
    for layer, off in ((0, 0.0022), (1, -0.0022)):                                       # 0 = Längsdrähte (oben), 1 = Querdrähte
        pos, nn, uv, tri = [], [], [], []
        for (z, y), (nz, ny), d in zip(mat, mn, s_len):
            for x in (-x1, x1):
                pos.append((x, y + ny * off, z + nz * off))
                nn.append((0, ny, nz))
                uv.append((x + x1 + 10.0 * layer, d))
        for k in range(len(mat) - 1):
            a = k * 2
            tri += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
        p.add("grid", pos, nn, tri, green, np.array(uv))
    p.place((-0.74, 0.770, -0.262), rot(pitch=-18))                                      # Spenderschild ohne Namen
    p.rbox("metal", (0, 0, 0), (0.13, 0.045, 0.003), "#6f6c62", 0.001)
    for y in (0.010, 0.0, -0.010):
        p.rbox("print", (0, y, 0.0018), (0.09 - 0.02 * (y < 0), 0.0028, 0.0006), "#2c2a26", 0.0002, 0)
    p.place()


MODELS["bench_grid"] = bench_grid
MODELS["bench_grid_red"] = lambda p: bench_grid(p, "#4a1f22", "#381719")                 # weinrot, wie im Park im Nordosten


@model
def chair(p):
    """Kaffeehausstuhl: gebogenes Holz, Lehnenbogen mit Innenbogen, geflochtener Sitz, Fußring."""
    w, w2 = "#5a3219", "#6b3d20"
    seat = 0.455
    p.lathe("wood_up", [(0.0, seat - 0.022), (0.185, seat - 0.022), (0.203, seat - 0.014), (0.207, seat), (0.200, seat + 0.012), (0.176, seat + 0.014)], w, 26, 45)
    p.lathe("fabric", [(0.178, seat + 0.012), (0.10, seat + 0.006), (0, seat + 0.004)], "#b98d55", 24, 60)
    for k in range(-5, 6):
        x = k * 0.030
        ln = math.sqrt(max(0.172 ** 2 - x * x, 0))
        p.rbox("fabric", (x, seat + 0.0095, 0), (0.006, 0.005, ln * 2), "#a0743f", 0.002, 0)
        p.rbox("fabric", (0, seat + 0.0105, x), (ln * 2, 0.005, 0.006), "#ab7e48", 0.002, 0)
    for sx in (-1, 1):                                                                   # Vorderbeine
        p.tube("wood_up", [(sx * 0.135, seat - 0.01, 0.135), (sx * 0.150, 0.24, 0.155), (sx * 0.172, 0.008, 0.195)], [0.017, 0.015, 0.012], w, 10)
        p.tube("rubber", [(sx * 0.172, 0.010, 0.195), (sx * 0.1725, 0.0, 0.196)], 0.013, BLACK, 8)
    bow = [(-0.175, 0.008, -0.205), (-0.160, 0.24, -0.168), (-0.158, seat, -0.150), (-0.165, 0.62, -0.165), (-0.155, 0.76, -0.182), (-0.112, 0.862, -0.196), (-0.045, 0.900, -0.202)]
    bow += [(-x, y, z) for x, y, z in reversed(bow)]
    p.tube("wood_up", bow, 0.0135, w, 10)
    inner = [(-0.095, seat + 0.01, -0.158), (-0.098, 0.60, -0.170), (-0.080, 0.70, -0.180), (-0.035, 0.758, -0.187), (0.0, 0.768, -0.188)]
    inner += [(-x, y, z) for x, y, z in reversed(inner[:-1])]
    p.tube("wood_up", inner, 0.009, w2, 8)
    p.tube("wood_up", arc3((0, 0.24, -0.004), 0.158, 0, 360, 28, "xz"), 0.008, w2, 7, cap=False)


@model
def chair2(p):
    """Klappstuhl aus Stahl: gebogene Lattensitze und -lehne, Kreuzgestell."""
    g, leg = "#2f5b45", "#284d3b"
    for sx in (-1, 1):
        p.tube("paint", [(sx * 0.205, 0.008, 0.20), (sx * 0.20, 0.25, 0.03), (sx * 0.195, 0.48, -0.12), (sx * 0.192, 0.72, -0.165), (sx * 0.19, 0.915, -0.195)], 0.0105, leg, 8)
        p.tube("paint", [(sx * 0.182, 0.008, -0.195), (sx * 0.180, 0.24, -0.02), (sx * 0.178, 0.452, 0.165)], 0.0105, leg, 8)
        for z in (0.20, -0.195):
            p.lathe("rubber", [(0.014, 0), (0.014, 0.02), (0.011, 0.026)], BLACK, 8, 50, (sx * (0.205 if z > 0 else 0.182), 0, z))
        p.lathe("metal", [(0.009, 0), (0.009, 0.032), (0, 0.032)], STEEL, 8, 50, (sx * 0.190 - 0.016, 0.243, 0.018), "x")
    p.tube("paint", [(-0.205, 0.12, 0.118), (0.205, 0.12, 0.118)], 0.007, leg, 6)
    p.tube("paint", [(-0.182, 0.12, -0.11), (0.182, 0.12, -0.11)], 0.007, leg, 6)
    for k in range(7):
        z = -0.13 + k * 0.050
        p.rbox("paint", (0, 0.462 - 0.009 * math.sin(math.pi * k / 6), z), (0.42, 0.009, 0.036), g, 0.004)
    for k in range(4):
        t = k / 3
        p.rbox("paint", (0, 0.66 + 0.225 * t, -0.150 - 0.037 * t), (0.39, 0.042, 0.009), g, 0.004, turn=rot(pitch=-9))


@model
def table(p):
    """Bistrotisch: Marmorplatte mit Messingrand, gedrehte Gusssäule, geschwungener Dreifuß."""
    p.lathe("stone", [(0.0, 0.716), (0.292, 0.716), (0.304, 0.722), (0.307, 0.733), (0.304, 0.744), (0.292, 0.75), (0.0, 0.75)], "#d6d2c8", 36, 38)
    p.lathe("metal", [(0.3055, 0.722), (0.3095, 0.725), (0.3095, 0.741), (0.3055, 0.744)], "#a98947", 36, 50)
    p.lathe("paint", [(0.034, 0.13), (0.046, 0.15), (0.046, 0.17), (0.03, 0.19), (0.026, 0.24), (0.026, 0.33), (0.042, 0.355), (0.050, 0.375), (0.042, 0.395), (0.026, 0.42), (0.024, 0.60), (0.036, 0.63),
                      (0.040, 0.65), (0.070, 0.69), (0.13, 0.708), (0.13, 0.717)], ANTHRA, 18, 42)
    p.lathe("paint", [(0.05, 0.03), (0.055, 0.07), (0.044, 0.12), (0.034, 0.135)], ANTHRA, 18, 42)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        s, c = math.sin(a), math.cos(a)
        p.tube("paint", [(s * r, y, c * r) for r, y in ((0.03, 0.12), (0.09, 0.115), (0.16, 0.075), (0.22, 0.03), (0.268, 0.022))], [0.022, 0.021, 0.018, 0.016, 0.018], ANTHRA, 8)
        p.lathe("rubber", [(0.020, 0), (0.020, 0.012), (0.014, 0.02)], BLACK, 10, 50, (s * 0.268, 0, c * 0.268))
    p.lathe("print", [(0.047, 0.7505), (0.047, 0.7525), (0, 0.7525)], "#e6ddc4", 18, 50, (0.12, 0, 0.09))
    p.lathe("print", [(0.036, 0.7528), (0.030, 0.7528)], RED, 18, 50, (0.12, 0, 0.09))


@model
def table2(p):
    """Holztisch: Platte aus Dielen, konische Beine, Zarge."""
    tone = ["#8b5c33", "#80532c", "#946439", "#86582f"]
    for k in range(5):
        p.rbox("wood_up", (-0.248 + k * 0.124, 0.735, 0), (0.121, 0.028, 0.62), tone[k % 4], 0.006, 2)
    for s in (-1, 1):
        p.rbox("wood", (0, 0.690, s * 0.255), (0.50, 0.062, 0.020), tone[1], 0.004)
        p.rbox("wood", (s * 0.255, 0.690, 0), (0.020, 0.062, 0.50), tone[1], 0.004)
        for t in (-1, 1):
            p.rbox("wood_up", (s * 0.258, 0.363, t * 0.258), (0.034, 0.716, 0.034), tone[2], 0.006, 2, taper=(1.45, 1.45))
            p.rbox("rubber", (s * 0.258, 0.004, t * 0.258), (0.032, 0.008, 0.032), BLACK, 0.002)
        p.rbox("wood", (s * 0.258, 0.19, 0), (0.018, 0.030, 0.49), tone[0], 0.005)
    p.rbox("wood", (0, 0.19, 0), (0.50, 0.030, 0.018), tone[0], 0.005)


@model
def parasol(p):
    """Sonnenschirm: gespannte Bahnen mit Durchhang und Volant, Streben, Schieber, Betonfuß."""
    a_col, b_col = np.array(lin("#d9cfb6")), np.array(lin("#a83a30"))
    n, sub = 8, 4
    pos, nrm, tri, col = [], [], [], []
    def pt(t, r):
        k = t * sub
        f = (k % sub) / sub
        sag = 1 - 0.055 * math.sin(math.pi * f) * r
        a = 2 * math.pi * t / n
        rr = 1.255 * r * sag
        return np.array([rr * math.sin(a), 2.62 - 0.40 * r ** 1.25 - 0.045 * math.sin(math.pi * f) * r, rr * math.cos(a)])
    rs = [0.03, 0.35, 0.68, 1.0]
    for i in range(n * sub):
        t0, t1 = i / sub, (i + 1) / sub
        c = a_col if (i // sub) % 2 == 0 else b_col
        for r0, r1 in zip(rs, rs[1:]):
            q = [pt(t0, r0), pt(t1, r0), pt(t1, r1), pt(t0, r1)]
            m = np.cross(q[2] - q[0], q[1] - q[3])
            m = m if m[1] > 0 else -m
            for sg, dy, dim in ((1, 0, 1.0), (-1, -0.004, 0.55)):
                b = len(pos)
                pos += [v + (0, dy, 0) for v in q]
                nrm += [m * sg] * 4
                col += [c * dim] * 4
                tri += [(b, b + 1, b + 2), (b, b + 2, b + 3)]
        q = [pt(t0, 1), pt(t1, 1)]
        lo = [v - np.array([0, 0.13 + 0.03 * math.sin(math.pi * ((i + k) % sub) / sub), 0]) for k, v in enumerate(q)]
        o = q[0] + q[1]
        o = np.array([o[0], 0, o[2]])
        for sg, dim in ((1, 0.95), (-1, 0.6)):
            b = len(pos)
            sh = o / np.linalg.norm(o) * 0.002 * sg
            pos += [q[0] + sh, q[1] + sh, lo[1] + sh, lo[0] + sh]
            nrm += [o * sg] * 4
            col += [c * dim] * 4
            tri += [(b, b + 1, b + 2), (b, b + 2, b + 3)]
    p.add("fabric", pos, nrm, tri, np.array(col))
    for k in range(n):
        a = 2 * math.pi * k / n
        s, c = math.sin(a), math.cos(a)
        p.tube("metal", [(0.05 * s, 2.585, 0.05 * c), (0.62 * s, 2.43, 0.62 * c), (1.235 * s, 2.20, 1.235 * c)], 0.007, STEEL, 5)
        p.tube("metal", [(0.04 * s, 2.02, 0.04 * c), (0.62 * s, 2.42, 0.62 * c)], 0.006, STEEL, 5)
    p.lathe("metal", [(0.021, 0.10), (0.021, 2.62)], STEEL, 12)
    p.lathe("plastic", [(0.034, 1.98), (0.042, 1.99), (0.042, 2.05), (0.03, 2.06)], BLACK, 14, 40)
    p.lathe("plastic", [(0.05, 2.60), (0.05, 2.625), (0.02, 2.645), (0.018, 2.67), (0, 2.68)], BLACK, 14, 40)
    p.lathe("stone", [(0.235, 0), (0.245, 0.015), (0.245, 0.055), (0.22, 0.075), (0.07, 0.10), (0.045, 0.11)], "#8f8c84", 26, 36)
    p.lathe("metal", [(0.032, 0.10), (0.032, 0.32), (0.028, 0.33)], ZINC, 14, 40)
    p.rbox("plastic", (0.045, 0.27, 0), (0.05, 0.022, 0.022), BLACK, 0.007)


# ------------------------------------------------------------------------------------------------ Pflanzkübel

def soil_and_rim(p, r, h, stone, seg=32):
    p.lathe("stone", [(0.0, 0.0), (r * 0.80, 0.0), (r * 0.83, 0.015), (r * 0.94, h * 0.80), (r * 0.95, h * 0.84), (r * 0.985, h * 0.86), (r, h * 0.90), (r * 0.99, h * 0.985), (r * 0.965, h),
                      (r * 0.88, h), (r * 0.86, h * 0.98), (r * 0.85, h * 0.90)], stone, seg, 36)
    for y in (h * 0.22, h * 0.70):
        q = r * (0.835 + 0.11 * y / (h * 0.8))
        p.lathe("stone", [(q, y - 0.012), (q + 0.009, y - 0.005), (q + 0.009, y + 0.005), (q, y + 0.012)], stone, seg, 60)
    p.lathe("fabric", [(r * 0.86, h * 0.90), (r * 0.5, h * 0.93), (0, h * 0.95)], "#2a1c12", 24, 60)


@model
def planter(p):
    """Betonkübel mit Buschgrün."""
    rnd = random.Random(11)
    h = 0.50
    soil_and_rim(p, 0.52, h, "#97928a")
    for k in range(46):
        a = rnd.uniform(0, 2 * math.pi)
        r = 0.34 * math.sqrt(rnd.random())
        out = rnd.uniform(0.08, 0.20)
        b = np.array([r * math.sin(a), h * 0.93, r * math.cos(a)])
        t = b + np.array([out * math.sin(a), rnd.uniform(0.14, 0.32) * (1.15 - r), out * math.cos(a)])
        p.leaf("fabric", b, t, rnd.uniform(0.05, 0.085), rnd.choice(["#2f5a28", "#3c6d2f", "#4b7d36", "#29502a"]), 0.05)


@model
def planter2(p):
    """Rundkübel mit Blumen: Blätter unten, Blüten mit fünf Blütenblättern."""
    rnd = random.Random(23)
    h = 0.55
    soil_and_rim(p, 0.457, h, "#a19c92")
    for k in range(30):
        a, r = rnd.uniform(0, 2 * math.pi), 0.30 * math.sqrt(rnd.random())
        b = np.array([r * math.sin(a), h * 0.93, r * math.cos(a)])
        p.leaf("fabric", b, b + (0.12 * math.sin(a), rnd.uniform(0.10, 0.17), 0.12 * math.cos(a)), 0.055, rnd.choice(["#35642c", "#437535", "#2c5628"]), 0.03)
    for k in range(17):
        a, r = k * 2.39996, 0.32 * math.sqrt((k + 0.5) / 17)
        b = np.array([r * math.sin(a), h * 0.93, r * math.cos(a)])
        top = b + (0.05 * math.sin(a), rnd.uniform(0.16, 0.26), 0.05 * math.cos(a))
        p.tube("fabric", [b, (b + top) / 2 + (0.008, 0, 0), top], 0.004, "#3f6a30", 4, cap=False)
        col = rnd.choice(["#c8232c", "#e2b21b", "#d96aa0", "#efe9dc", "#8a4bb0"])
        for j in range(5):
            t = 2 * math.pi * j / 5 + k
            p.leaf("fabric", top, top + (0.034 * math.sin(t), 0.012, 0.034 * math.cos(t)), 0.030, col, 0.0)
        p.lathe("fabric", [(0.009, 0), (0.007, 0.007), (0, 0.009)], "#d9a01c", 6, 60, top)


@model
def planterbox(p):
    """Holzkasten mit Bohlen, Eckpfosten, Metallband und Gräsern."""
    rnd = random.Random(5)
    tone = ["#7d5330", "#8a5d37", "#744b29", "#835733"]
    for k in range(4):
        y = 0.095 + k * 0.118
        for s in (-1, 1):
            p.rbox("wood", (0, y, s * 0.300), (1.36, 0.112, 0.030), tone[(k + (s > 0)) % 4], 0.006)
            p.rbox("wood", (s * 0.670, y, 0), (0.030, 0.112, 0.58), tone[(k + 2) % 4], 0.006)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.rbox("wood_up", (sx * 0.665, 0.265, sz * 0.297), (0.062, 0.53, 0.050), tone[0], 0.008)
            screws(p, [(sx * 0.665, 0.095 + k * 0.118, sz * 0.323) for k in range(4)] if sz > 0 else [], 0.008, ZINC, "z", 0.004)
    p.rbox("fabric", (0, 0.44, 0), (1.32, 0.05, 0.57), "#2a1c12", 0.01)
    for k in range(70):
        b = np.array([rnd.uniform(-0.60, 0.60), 0.46, rnd.uniform(-0.23, 0.23)])
        p.leaf("fabric", b, b + (rnd.uniform(-0.12, 0.12), rnd.uniform(0.28, 0.50), rnd.uniform(-0.10, 0.10)), rnd.uniform(0.014, 0.022), rnd.choice(["#8a9a4a", "#6f8a3c", "#a3a75a", "#5d7b36"]), 0.10)


# ------------------------------------------------------------------------------------------------ Baustelle, Boden

@model
def cone(p):
    """Leitkegel mit zwei Reflexbändern und schwerem Fuß."""
    o = "#e2500f"
    p.rbox("rubber", (0, 0.018, 0), (0.358, 0.036, 0.358), "#1a1b1c", 0.012, 2)
    r = lambda y: 0.128 - (y - 0.05) * 0.146
    p.lathe("plastic", [(0.150, 0.034), (0.146, 0.046), (r(0.05), 0.056), (r(0.25), 0.25)], o, 26, 36)
    p.lathe("print", [(r(0.25), 0.25), (r(0.37), 0.37)], "#e8e8e4", 26, 40)
    p.lathe("plastic", [(r(0.37), 0.37), (r(0.47), 0.47)], o, 26, 40)
    p.lathe("print", [(r(0.47), 0.47), (r(0.56), 0.56)], "#e8e8e4", 26, 40)
    p.lathe("plastic", [(r(0.56), 0.56), (r(0.73), 0.73), (0.024, 0.745), (0.016, 0.747), (0.014, 0.70), (0, 0.70)], o, 26, 40)


@model
def manhole(p):
    """Kanaldeckel: Gussring, Noppenfeld in Ringen, Wappenfeld, Hebelöcher."""
    c, hi = "#3a3b3c", "#5a5c5d"
    p.lathe("metal", [(0.34, 0.0), (0.34, 0.016), (0.334, 0.020), (0.300, 0.020), (0.297, 0.014)], "#4a4b4c", 40, 40)
    p.lathe("metal", [(0.297, 0.014), (0.290, 0.013), (0.287, 0.018), (0.275, 0.019), (0.272, 0.014), (0.0, 0.014)], c, 40, 30)
    for r, n, w in ((0.245, 26, 0.040), (0.195, 21, 0.040), (0.145, 15, 0.042)):
        for k in range(n):
            a = 2 * math.pi * k / n
            p.rbox("metal", (r * math.sin(a), 0.016, r * math.cos(a)), (w, 0.010, 0.026), hi, 0.004, 0, turn=rot(yaw=math.degrees(a)))
    p.lathe("metal", [(0.108, 0.014), (0.106, 0.021), (0.094, 0.021), (0.092, 0.014)], hi, 28, 40)
    for k in range(3):
        p.rbox("metal", (0, 0.0165, 0), (0.17, 0.007, 0.012), hi, 0.003, 0, turn=rot(yaw=60 * k))
    for s in (-1, 1):
        p.rbox("rubber", (s * 0.262, 0.0165, 0), (0.016, 0.006, 0.045), BLACK, 0.002)


@model
def drain(p):
    """Straßenablauf: Rahmen und gerundete Roststäbe."""
    p.rbox("metal", (0, 0.004, 0), (0.60, 0.008, 0.40), "#0d0e0f", 0.002)
    for s in (-1, 1):
        p.rbox("metal", (0, 0.014, s * 0.192), (0.62, 0.028, 0.030), "#4b4d4e", 0.005)
        p.rbox("metal", (s * 0.295, 0.014, 0), (0.030, 0.028, 0.38), "#4b4d4e", 0.005)
    for k in range(9):
        p.rbox("metal", (-0.232 + k * 0.058, 0.018, 0), (0.026, 0.020, 0.36), "#5a5c5e", 0.006)
    p.rbox("metal", (0, 0.017, 0), (0.56, 0.018, 0.024), "#55575a", 0.005)


@model
def barricade(p):
    """Absperrschranke mit schrägen Streifen, Rohrfüßen und Warnleuchte."""
    for y in (0.62, 0.90):
        p.rbox("plastic", (0, y, 0), (1.48, 0.20, 0.034), WHITE, 0.008)
        for sg in (1, -1):
            stripes = unary_union([Polygon([(x, -0.095), (x + 0.15, -0.095), (x + 0.27, 0.095), (x + 0.12, 0.095)]) for x in np.arange(-1.1, 0.9, 0.30)]).intersection(box(-0.73, -0.093, 0.73, 0.093))
            p.sheet("print", affinity.translate(stripes, 0, y), sg * 0.0195, RED, back=sg < 0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.tube("metal", [(sx * 0.60, 1.00, sz * 0.022), (sx * 0.60, 0.50, sz * 0.18), (sx * 0.60, 0.015, sz * 0.385)], 0.016, STEEL, 8)
            p.tube("rubber", [(sx * 0.60, 0.05, sz * 0.372), (sx * 0.60, 0.0, sz * 0.392)], 0.021, BLACK, 8)
        p.tube("metal", [(sx * 0.60, 0.28, -0.275), (sx * 0.60, 0.28, 0.275)], 0.009, STEEL, 6)
        p.lathe("metal", [(0.022, -0.03), (0.022, 0.03)], ZINC, 10, 40, (sx * 0.60, 1.005, 0), "z")
    p.rbox("plastic", (0, 1.035, 0), (0.12, 0.075, 0.075), "#26292b", 0.012)
    p.lathe("light", [(0.0, -0.03), (0.046, -0.03), (0.050, 0.0), (0.046, 0.03), (0.0, 0.036)], "#f59a18", 18, 40, (0, 1.108, 0), "z")


@model
def fence(p):
    """Absperrgitter: Rohrrahmen mit runden Ecken, Stäbe, Bügelfüße."""
    r = 0.09
    x, y0, y1 = 0.985, 0.16, 1.04
    path = arc3((-x + r, y1 - r, 0), r, 180, 90, 5) + arc3((x - r, y1 - r, 0), r, 90, 0, 5) + arc3((x - r, y0 + r, 0), r, 0, -90, 5) + arc3((-x + r, y0 + r, 0), r, 270, 180, 5)
    p.tube("metal", path + [path[0]], 0.019, STEEL, 9, cap=False)
    p.tube("metal", [(-x, 0.86, 0), (x, 0.86, 0)], 0.011, STEEL, 7)
    for k in range(17):
        q = -0.88 + k * 0.11
        p.tube("metal", [(q, y0, 0), (q, y1, 0)], 0.0065, STEEL, 6, cap=False)
    for s in (-1, 1):
        p.tube("metal", [(s * 0.72, y0, 0), (s * 0.72, 0.06, 0.05), (s * 0.72, 0.012, 0.31)], 0.012, STEEL, 7)
        p.tube("metal", [(s * 0.72, y0, 0), (s * 0.72, 0.06, -0.05), (s * 0.72, 0.012, -0.31)], 0.012, STEEL, 7)
        p.tube("metal", arc3((s * (x + 0.012), 0.72, 0), 0.024, 0, 360, 10), 0.005, ZINC, 5, cap=False)


# ------------------------------------------------------------------------------------------------ Schilder

def sign_post(p, top):
    p.lathe("metal", [(0.056, 0), (0.056, 0.008), (0.034, 0.03), (0.030, 0.05), (0.030, top - 0.012), (0.022, top), (0, top)], ZINC, 14, 40, (0, 0, -0.012))


def clamps(p, ys, w=0.16):
    for y in ys:
        p.lathe("metal", [(0.036, y - 0.014), (0.036, y + 0.014)], STEEL, 14, 40, (0, 0, -0.012))
        p.rbox("metal", (0, y, 0.030), (w, 0.028, 0.014), STEEL, 0.004)
        screws(p, [(s * 0.055, y, 0.036) for s in (-1, 1)], 0.007, ZINC, "z", 0.003)


def panel(p, poly, layers, y, back="#7d8285"):
    """Schildtafel mit gefalztem Rand: `layers` = [(Umriss, Farbe), …] vorn übereinander."""
    q = affinity.translate(poly, 0, y)
    p.plate("paint", q, 0.040, 0.062, back, 0.003)
    for k, (shape, col) in enumerate(layers):
        p.sheet("print", affinity.translate(shape, 0, y), 0.0640 + 0.0024 * k, col)


@model
def sign_round(p):
    """Halteverbot (blau mit rotem Rand und Kreuz)."""
    sign_post(p, 2.77)
    clamps(p, (2.33, 2.57))
    d = disc(0.305, 40)
    bars = unary_union([LineString([(-0.2, -0.2), (0.2, 0.2)]).buffer(0.028, cap_style=2), LineString([(-0.2, 0.2), (0.2, -0.2)]).buffer(0.028, cap_style=2)]).intersection(disc(0.25, 40))
    panel(p, d, [(disc(0.300, 40), WHITE), (disc(0.292, 40), RED), (disc(0.238, 40), BLUE), (bars, RED)], 2.45)


@model
def sign_triangle(p):
    """Vorfahrt achten."""
    sign_post(p, 2.70)
    clamps(p, (2.48, 2.66))
    t = Polygon([(-0.29, 0.20), (0.29, 0.20), (0.0, -0.30)])
    panel(p, t.buffer(0.018, quad_segs=5), [(t.buffer(0.013, quad_segs=5), RED), (t.buffer(-0.062, join_style=1).buffer(0.008), WHITE)], 2.60)


@model
def sign_square(p):
    """Parkplatz (blau mit weißem P)."""
    sign_post(p, 2.77)
    clamps(p, (2.33, 2.57))
    letter = box(-0.10, -0.18, -0.035, 0.18).union(Point(0.015, 0.075).buffer(0.105, quad_segs=10).union(box(-0.10, -0.03, 0.015, 0.18))
                                                     .difference(Point(0.015, 0.075).buffer(0.045, quad_segs=8).union(box(-0.035, 0.030, 0.015, 0.120))))
    panel(p, rrect(0.61, 0.61, 0.045), [(rrect(0.60, 0.60, 0.042), WHITE), (rrect(0.575, 0.575, 0.036), BLUE), (letter, WHITE)], 2.45)


@model
def sign_wide(p):
    """Einbahnstraße (Pfeil auf Blau)."""
    sign_post(p, 2.72)
    clamps(p, (2.46, 2.58))
    arrow = Polygon([(-0.32, -0.055), (0.13, -0.055), (0.13, -0.105), (0.32, 0.0), (0.13, 0.105), (0.13, 0.055), (-0.32, 0.055)])
    panel(p, rrect(0.81, 0.30, 0.03), [(rrect(0.80, 0.29, 0.028), "#17191b"), (rrect(0.785, 0.275, 0.024), WHITE), (rrect(0.765, 0.255, 0.02), BLUE), (arrow, WHITE)], 2.52)


@model
def aframe(p):
    """Klappaufsteller: Holzrahmen, Tafelfläche mit Kreide-Zeichnung (Tasse), Kette. Beide Seiten."""
    w = ["#7a4a25", "#865430"]
    for sg in (1, -1):
        turn = rot(yaw=0 if sg > 0 else 180) @ rot(pitch=-11)
        p.place((0, 0, sg * 0.175), turn)
        for s in (-1, 1):
            p.rbox("wood_up", (s * 0.292, 0.425, 0), (0.050, 0.86, 0.026), w[0], 0.006)
        for y in (0.115, 0.825):
            p.rbox("wood", (0, y, 0.001), (0.54, 0.055, 0.024), w[1], 0.006)
        p.rbox("paint", (0, 0.47, -0.002), (0.545, 0.67, 0.012), "#1d2522", 0.002)
        z = 0.0065
        chalk = "#dcd9cc"
        cup = unary_union([Polygon([(-0.085, 0.03), (0.085, 0.03), (0.062, -0.075), (-0.062, -0.075)]), LineString([(0.075, 0.012), (0.118, 0.005), (0.112, -0.045), (0.065, -0.052)]).buffer(0.007)])
        cup = cup.difference(cup.buffer(-0.008)).union(box(-0.11, -0.095, 0.11, -0.087))
        steam = unary_union([LineString([(x, 0.05), (x + 0.012, 0.075), (x - 0.008, 0.10), (x + 0.006, 0.13)]).buffer(0.004) for x in (-0.04, 0.0, 0.04)])
        p.sheet("print", affinity.translate(cup.union(steam), 0, 0.60), z, chalk)
        for k, (a, b) in enumerate(((-0.20, 0.06), (-0.20, 0.10), (-0.20, 0.02), (-0.20, 0.08))):
            y = 0.40 - k * 0.062
            p.sheet("print", LineString([(a + t * (b - a), y + 0.004 * math.sin(t * 23 + k)) for t in np.linspace(0, 1, 14)]).buffer(0.0055), z, [chalk, "#e7c65a", chalk, "#d98aa5"][k])
            p.sheet("print", box(0.15, y - 0.010, 0.20, y + 0.010), z, chalk)
    p.place()
    for s in (-1, 1):
        p.tube("metal", [(s * 0.292, 0.30, 0.10), (s * 0.292, 0.265, 0.0), (s * 0.292, 0.30, -0.10)], 0.0035, ZINC, 5)
        p.lathe("metal", [(0.012, -0.03), (0.012, 0.03)], ZINC, 8, 40, (s * 0.24, 0.848, 0), "x")


@model
def column(p):
    """Litfaßsäule: Sockel, umlaufend geklebte erfundene Plakate, Dach mit Rippen und Spitze."""
    g = "#24402f"
    R = 0.70
    p.lathe("paint", [(0.835, 0), (0.835, 0.10), (0.815, 0.13), (0.79, 0.15), (0.77, 0.24), (0.735, 0.28), (R, 0.30)], g, 40, 36)
    p.lathe("print", [(R, 0.30), (R, 2.88)], "#cfc8b6", 40)
    p.lathe("paint", [(R, 2.86), (0.75, 2.89), (0.80, 2.93), (0.835, 2.96), (0.835, 3.01), (0.80, 3.03), (0.72, 3.10), (0.55, 3.24), (0.34, 3.37), (0.14, 3.44), (0.10, 3.46), (0.08, 3.50), (0.05, 3.52)], g, 40, 34)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.tube("paint", [(r * math.sin(a), y + 0.008, r * math.cos(a)) for r, y in ((0.81, 3.03), (0.72, 3.10), (0.55, 3.24), (0.34, 3.37), (0.14, 3.44))], 0.012, g, 5)
    p.lathe("metal", [(0.03, 3.52), (0.055, 3.55), (0.055, 3.585), (0.02, 3.62), (0.012, 3.70), (0, 3.78)], "#b08d3e", 16, 40)
    rnd = random.Random(8)

    def wrap(poly, col, a0, y0, off):
        """Ebenen Umriss (x in m am Umfang) um die Säule legen."""
        minx, _, maxx, _ = poly.bounds
        q = Prop("t")
        step = 2 * math.pi * R / 40
        x = math.floor(minx / step) * step
        while x < maxx:
            s = poly.intersection(box(x, -9, x + step, 9))
            if s.area > 1e-6:
                q.sheet("print", s if s.geom_type in ("Polygon", "MultiPolygon") else unary_union([g2 for g2 in s.geoms if g2.area > 0]), 0, col)
            x += step
        for pos, _, tri, c, _ in q.parts.get("print", []):
            a = pos[:, 0] / R + a0
            rr = R + off
            p.add("print", np.column_stack([rr * np.sin(a), pos[:, 1] + y0, rr * np.cos(a)]), np.column_stack([np.sin(a), a * 0, np.cos(a)]), tri, c)

    pal = [("#c8352b", "#f2e4c4", "#1b1b1d"), ("#173f5f", "#f0b429", "#f3efe4"), ("#e8dcc0", "#1f1f22", "#c4452f"), ("#2f6b57", "#f4e9cd", "#e79a2c"), ("#5b2a57", "#f1c6d0", "#f4e9cd"), ("#e6a92c", "#20232a", "#b5322b")]
    motifs = [lambda: disc(0.17, 26, (0, 0.10)), lambda: unary_union([Polygon([(0, 0.32), (0.05, 0.14), (0.24, 0.14), (0.09, 0.03), (0.15, -0.15), (0, -0.04), (-0.15, -0.15), (-0.09, 0.03), (-0.24, 0.14), (-0.05, 0.14)])]),
              lambda: unary_union([box(-0.03, -0.12, 0.0, 0.26), Point(-0.075, -0.12).buffer(0.062), Polygon([(0, 0.26), (0.13, 0.20), (0.13, 0.12), (0, 0.18)])]),
              lambda: unary_union([Polygon([(-0.2 + 0.1 * k, -0.12), (-0.12 + 0.1 * k, -0.12), (-0.12 + 0.1 * k, 0.06 + 0.07 * (k % 3)), (-0.2 + 0.1 * k, 0.06 + 0.07 * (k % 3))]) for k in range(4)]),
              lambda: disc(0.19, 28, (0, 0.08)).difference(disc(0.13, 24, (0.06, 0.12)))]
    n = 0
    for row, (y, hh) in enumerate(((0.92, 1.10), (2.17, 1.22))):
        for k in range(6):
            bg, fg, tx = pal[(k + row * 2) % 6]
            wd = 0.62
            a = 2 * math.pi * k / 6 + row * 0.32 + rnd.uniform(-0.02, 0.02)
            wrap(rrect(wd, hh, 0.004), bg, a, y, 0.004 + 0.002 * (k % 2))
            wrap(affinity.scale(motifs[n % 5](), 1.15, 1.15, origin=(0, 0)), fg, a, y, 0.0088)
            for j, w in enumerate((0.44, 0.30, 0.38)):
                wrap(box(-w / 2, -0.34 - j * 0.065, w / 2, -0.30 - j * 0.065 + 0.012 * (j == 0)), tx, a, y, 0.0088)
            n += 1


# ------------------------------------------------------------------------------------------------ Bogenlampe

@model
def lantern_arc(p):
    """Bogenlampe der Ringe: profilierter Gussmast, Zierringe, Wartungsklappe, Bogen mit Schnörkel, Glockenschirm mit Glas. Schirm bei (0, 4,9, 1,0)."""
    g = "#20372d"
    p.lathe("paint", [(0.19, 0), (0.19, 0.04), (0.175, 0.06), (0.165, 0.10), (0.155, 0.42), (0.165, 0.45), (0.17, 0.48), (0.155, 0.51), (0.125, 0.55), (0.105, 0.62), (0.092, 0.68), (0.098, 0.70), (0.098, 0.73), (0.075, 0.76),
                      (0.066, 0.90), (0.058, 2.60), (0.074, 2.63), (0.078, 2.66), (0.074, 2.69), (0.056, 2.72), (0.048, 4.86), (0.064, 4.89), (0.068, 4.92), (0.060, 4.95), (0.044, 4.98), (0.038, 5.20)], g, 18, 36)
    for k in range(8):                                                                   # Kannelierung am Sockel
        a = math.radians(22.5 + 45 * k)
        p.rbox("paint", (0.158 * math.sin(a), 0.26, 0.158 * math.cos(a)), (0.022, 0.28, 0.014), g, 0.006, turn=rot(yaw=math.degrees(a)) @ rot(pitch=-1.8))
    p.rbox("paint", (0.158, 0.27, 0), (0.016, 0.22, 0.10), "#1a2e25", 0.005)
    p.lathe("metal", [(0.008, 0), (0.008, 0.012), (0, 0.014)], ZINC, 8, 40, (0.164, 0.34, 0), "x")
    arc = [(0, 5.18, 0)] + [(0, 5.2 + math.sin(math.pi * k / 14) * 0.55, 0.5 - math.cos(math.pi * k / 14) * 0.5) for k in range(1, 15)] + [(0, 5.12, 1.0)]
    p.tube("paint", arc, [0.038] + [0.034 - 0.0008 * k for k in range(14)] + [0.024], g, 10)
    spiral = [(0, 5.33 + (0.20 - 0.010 * k) * math.sin(0.55 * k - 0.6) * 0.75, 0.30 + (0.20 - 0.010 * k) * math.cos(0.55 * k - 0.6)) for k in range(16)]
    p.tube("paint", spiral, 0.010, g, 6)
    c = (0, 0, 1.0)
    p.lathe("paint", [(0.024, 5.16), (0.042, 5.15), (0.046, 5.13), (0.034, 5.115), (0.05, 5.10), (0.085, 5.08), (0.10, 5.055), (0.13, 5.03), (0.20, 4.985), (0.275, 4.92), (0.325, 4.86), (0.342, 4.845), (0.342, 4.828)], g, 26, 40, c)
    p.lathe("paint", [(0.336, 4.828), (0.318, 4.85), (0.19, 4.965), (0.0, 5.0)], "#d8d6cc", 26, 60, c)
    p.lathe("light", [(0.0, 4.74), (0.07, 4.748), (0.125, 4.775), (0.155, 4.815), (0.162, 4.86), (0.15, 4.90), (0.12, 4.93)], (1.0, 0.9, 0.7), 20, 50, c)


def nodes():
    out = {}
    for name, fn in MODELS.items():
        p = Prop(name)
        fn(p)
        out[name] = p
    return out


if __name__ == "__main__":
    for name, p in nodes().items():
        t, lo, hi = p.stats()
        print(f"  {name:14s} {t:5d} Dreiecke  {np.round(lo, 2).tolist()} {np.round(hi, 2).tolist()}")
    if "--probe" not in sys.argv:
        from export_models import export_furniture
        export_furniture()
