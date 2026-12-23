#!/usr/bin/env python3
"""Baut den Motorroller (rundes Blechkleid im Stil der alten Stadtroller, ohne Marke) für `TwoWheeler`, Art `moped`, und für den Straßenrand.

Aufruf (aus godot/):  python3 tools/build_moped.py [--ziel=Ordner]     danach  godot --headless --path . --import
Ausgabe: assets/vehicles/moped.glb mit zwei Wurzeln
  moped    die Teile zum Fahren: Frame, WheelF, WheelR, Fork (Gabel, Schutzblech, Lenker; dreht um AXIS) und Stand (Ständer, nur im Stand)
  parked   dasselbe als ein Netz mit wenigen Flächen für abgestellte Roller (`FindsChunks`), mit fernen Stufen aus dem Import
Vorn ist -Z, y hoch, Ursprung am Boden. Achsen, Lenkachse, Griffe, Trittbrett und Sitz stehen auch in `TwoWheeler.SPECS["moped"]`:
Wer sie hier ändert, ändert sie dort mit. Lack hat das Material `paint` (Farbe im Spiel), kein Zufall, keine Schriftzüge.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

import bike_kit
from bike_kit import ALU, BLACK, CHROME, DARK, MATS, STEEL, cbox, disc_face, hub, mirrored, shifted, skin, slab, smooth_sections, turned, tyre, v3
from car_kit import Mesh, catmull, facing, loft, plain_box, revolve, rot_x, unit
from glb import Node, Writer

OUT = Path(__file__).parent.parent / "assets" / "vehicles"
R = 0.22                                   # Radradius
FRONT, REAR = v3(0, R, -0.60), v3(0, R, 0.58)
AXIS = unit(v3(0, 0.76, 0.22))
PIVOT = FRONT + AXIS * 0.62                # Lenkkopf
REACH = 0.05                               # so weit rückt die Vorderpartie am Ende nach hinten (`closer`)
WHITE = (0.95, 0.95, 0.95)                 # Farbfaktor des Lacks
LEATHER = (0.105, 0.042, 0.020)
LINER = (0.055, 0.056, 0.060)
CREAM = (0.62, 0.58, 0.48)
AMBER = (0.95, 0.38, 0.03)
RED = (0.55, 0.02, 0.015)


def pipe(m, material, path, radius, color, sides=8, n=0, caps=True, angle=70):
    """Wie `bike_kit.pipe`, aber Radien je Punkt laufen auch durch die Zwischenpunkte."""
    if n and not np.isscalar(radius):
        k = len(radius) - 1
        radius = list(np.interp(np.arange(k * n + 1) / n, np.arange(k + 1), radius))
    bike_kit.pipe(m, material, path, radius, color, sides, n, caps, angle)


def on_fork(up, side=0.0, ahead=0.0):
    return FRONT + AXIS * up + v3(side, 0, 0) + v3(0, AXIS[2], -AXIS[1]) * ahead


def grid(rows, want, close=False):
    """Fläche über gleich lange Punktreihen; `want(Mitte)` gibt die Außenseite."""
    out = []
    for a, b in zip(rows, rows[1:]):
        n = len(a)
        for k in range(n if close else n - 1):
            j = (k + 1) % n
            q = [a[k], a[j], b[j], b[k]]
            out += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], want(sum(q) / 4))
    return out


def closer(m):
    """Rückt alles vor dem Trittbrett um `REACH` zum Fahrer hin, das Trittbrett wird um so viel kürzer."""
    for q in m.mats.values():
        q["pos"] = [p + (REACH * np.clip((-0.02 - p[..., 2]) / 0.28, 0, 1))[..., None] * v3(0, 0, 1) for p in q["pos"]]


def wheel(m):
    w = 0.092
    rim = 0.146
    tyre(m, R, w, rim, 24, 1.0, 7)
    metal, gloss = MATS["metal"], MATS["gloss"]
    # Stahlfelge: Horn, Tiefbett, gewölbte Scheibe mit Löchern; auf beiden Seiten gleich
    for s in (-1, 1):
        prof = [(0.031, rim + 0.003), (0.036, rim - 0.004), (0.026, rim - 0.014), (0.012, rim - 0.022), (0.020, 0.088), (0.030, 0.062), (0.032, 0.046)]
        m.tris(gloss, revolve(prof, 24, side=s), CREAM, 38)
        for k in range(8):
            a = 2 * math.pi * k / 8
            c = v3(s * 0.0205, math.sin(a) * 0.104, math.cos(a) * 0.104)
            m.tris(MATS["plastic"], disc_face(c, 0.0125, (s, 0, 0), 7), BLACK, 0)
        for k in range(5):
            a = 2 * math.pi * k / 5 + 0.3
            m.tris(metal, turned([(0, 0.0065), (0.007, 0.0065), (0.007, 0)], v3(s * 0.029, math.sin(a) * 0.057, math.cos(a) * 0.057), (s, 0, 0), 6), STEEL, 20)
        m.tris(metal, turned([(0, 0.040), (0.012, 0.036), (0.020, 0.022), (0.022, 0)], (s * 0.031, 0, 0), (s, 0, 0), 14), CHROME, 45)
    hub(m, 0.030, 0.050, DARK, 8, "metal")


def shield_row(y, z, w, sweep, n=11):
    """Waagerechter Schnitt durchs Beinschild: außen nach hinten gezogen."""
    return [v3(x, y + 0.012 * (1 - (x / w) ** 2), z + sweep * abs(x / w) ** 2.2) for x in np.linspace(-w, w, n)]


def shell(m, rows, t, inner):
    """Blech mit Dicke: vorn Lack, hinten `inner`, Kante rundum als Zierleiste."""
    back = [[p + v3(0, 0, t) for p in r] for r in rows]
    m.tris(MATS["paint"], grid(rows, lambda c: v3(0, 0, -1)), WHITE, 50)
    m.tris(MATS["plastic"], grid(back, lambda c: v3(0, 0, 1)), inner, 50)
    edge = [r[0] for r in rows] + rows[-1][1:-1] + [r[-1] for r in rows[::-1]]
    pipe(m, "metal", [p + v3(0, 0, t / 2) for p in edge], 0.0085, CHROME, 6, 0, True, 70)
    a, b = rows[0], back[0]
    m.tris(MATS["paint"], grid([a, b], lambda c: v3(0, -1, 0)), WHITE, 0)


def frame(m):
    metal, plastic, gloss, paint, rubber = (MATS[k] for k in ("metal", "plastic", "gloss", "paint", "rubber"))
    # Heck: mittlerer Körper über dem Rad und zwei runde Backen
    body = [(0.10, 0.112, 0.400, 0.745), (0.17, 0.134, 0.400, 0.765), (0.32, 0.140, 0.450, 0.772), (0.52, 0.134, 0.478, 0.772), (0.70, 0.118, 0.485, 0.758),
            (0.82, 0.094, 0.505, 0.735), (0.885, 0.066, 0.545, 0.708), (0.905, 0.040, 0.580, 0.680)]
    m.tris(paint, skin(smooth_sections(body, 2), 22, 3.0), WHITE, 50)
    # Schürze: ein Blech aus einem Schwung, das vom Trittbrett (ganze Breite) hinauf unter die Sitzbank läuft und seitlich unter die Backen
    apron = [(0.256, 0.166, -0.070, 0.330), (0.264, 0.172, -0.078, 0.340), (0.312, 0.172, -0.078, 0.345), (0.322, 0.171, -0.050, 0.350), (0.345, 0.169, -0.008, 0.355), (0.385, 0.164, 0.026, 0.360),
             (0.450, 0.156, 0.046, 0.360), (0.540, 0.147, 0.056, 0.360), (0.650, 0.138, 0.058, 0.360), (0.725, 0.128, 0.060, 0.355), (0.762, 0.108, 0.075, 0.340)]
    rings = []
    for y, w, z0, z1 in smooth_sections(apron, 2):
        ring = []
        for k in range(28):
            a = 2 * math.pi * (k + 0.5) / 28
            c, d = math.cos(a), math.sin(a)
            ring.append((w * math.copysign(abs(c) ** 0.5, c), y, (z0 + z1) / 2 + (z1 - z0) / 2 * math.copysign(abs(d) ** 0.5, d)))
        rings.append(ring)
    m.tris(paint, loft(rings), WHITE, 50)
    for s in (-1, 1):
        cheek = [(0.150, 0.012, 0.430, 0.560, 0.128), (0.185, 0.044, 0.365, 0.625, 0.126), (0.29, 0.070, 0.322, 0.668, 0.128), (0.44, 0.078, 0.318, 0.684, 0.130), (0.60, 0.070, 0.352, 0.680, 0.126),
                 (0.74, 0.050, 0.428, 0.662, 0.114), (0.83, 0.026, 0.505, 0.630, 0.100), (0.858, 0.007, 0.550, 0.592, 0.092)]
        rows = [(z, w, lo, hi, s * cx) for z, w, lo, hi, cx in smooth_sections(cheek, 2)]
        m.tris(paint, skin(rows, 18, 2.35), WHITE, 55)
        # Zierleiste auf der Backe
        line = [(z, cx + w * 0.985, (lo + hi) / 2 + 0.018) for z, w, lo, hi, cx in smooth_sections(cheek, 2)[2:-2]]
        pipe(m, "metal", [(s * x, y, z) for z, x, y in line], 0.0062, CHROME, 5, 0, True, 70)
        # Lüftungsschlitze hinten
        for k in range(4):
            z = 0.585 + k * 0.030
            m.tris(plastic, plain_box((s * (0.186 - k * 0.0062), 0.450 + k * 0.007, z), (0.022, 0.052, 0.009), rot_x(-0.25)), BLACK, 0)
    # Radkasten innen dunkel
    m.tris(plastic, plain_box((0, 0.470, 0.58), (0.120, 0.030, 0.40)), BLACK, 0)
    # Sitzbank mit Keder und Nähten
    seat = [(0.045, 0.060, 0.762, 0.792), (0.075, 0.098, 0.754, 0.812), (0.17, 0.122, 0.756, 0.826), (0.31, 0.136, 0.762, 0.824), (0.42, 0.137, 0.764, 0.834), (0.52, 0.134, 0.764, 0.852), (0.66, 0.126, 0.758, 0.856),
            (0.77, 0.106, 0.748, 0.846), (0.825, 0.074, 0.748, 0.822), (0.838, 0.045, 0.756, 0.804)]
    sm = smooth_sections(seat, 2)
    m.tris(plastic, skin(sm, 20, 2.9), LEATHER, 60)
    for s in (-1, 1):
        pipe(m, "plastic", [(s * (w + 0.001), lo + 0.016, z) for z, w, lo, hi in sm], 0.0055, CREAM, 5, 0, True, 70)
    for z, w, hi in ((0.24, 0.130, 0.8262), (0.34, 0.136, 0.8275), (0.44, 0.137, 0.8395), (0.58, 0.130, 0.8580), (0.68, 0.122, 0.8570)):
        pts = [(w * t, (hi + 0.761) / 2 + (hi - 0.761) / 2 * (1 - abs(t) ** 2.9) ** (1 / 2.9) - 0.0008, z) for t in np.linspace(-0.93, 0.93, 9)]
        pipe(m, "plastic", pts, 0.0028, (0.05, 0.02, 0.01), 4, 0, False, 70)
    # Haltebügel hinten
    pipe(m, "metal", [(-0.128, 0.755, 0.60), (-0.138, 0.800, 0.74), (-0.112, 0.838, 0.865), (0, 0.852, 0.915), (0.112, 0.838, 0.865), (0.138, 0.800, 0.74), (0.128, 0.755, 0.60)], 0.0095, CHROME, 7, 3, True, 70)
    # Trittbrett mit Gummileisten, seitlich gerundet
    deck = [(0.10, 0.315), (-0.315, 0.315), (-0.345, 0.345), (-0.365, 0.330), (-0.335, 0.272), (-0.30, 0.258), (0.10, 0.258)]
    m.tris(paint, slab(deck, -0.172, 0.172, 0.014), WHITE, 40)
    for s in (-1, 1):
        pipe(m, "metal", [(s * 0.168, 0.300, 0.225), (s * 0.173, 0.300, 0.150), (s * 0.173, 0.300, -0.300), (s * 0.173, 0.322, -0.338)], 0.0075, CHROME, 5, 0, True, 70)
        for x in (0.045, 0.085, 0.125):
            m.tris(rubber, plain_box((s * x, 0.318, -0.185), (0.020, 0.010, 0.235)), BLACK, 0)
    m.tris(plastic, plain_box((0, 0.245, -0.09), (0.15, 0.030, 0.36)), DARK, 0)
    # Mitteltunnel vom Trittbrett hinauf zur Sitzbank
    # Beinschild
    rows = [shield_row(y, z, w, sw) for y, z, w, sw in ((0.318, -0.352, 0.172, 0.020), (0.38, -0.372, 0.188, 0.034), (0.47, -0.388, 0.203, 0.050), (0.58, -0.395, 0.209, 0.060), (0.69, -0.391, 0.206, 0.062),
                                                       (0.78, -0.382, 0.192, 0.058), (0.845, -0.374, 0.166, 0.048), (0.885, -0.369, 0.124, 0.032), (0.900, -0.367, 0.070, 0.016))]
    shell(m, rows, 0.016, LINER)
    # Staufach innen mit Klappe, Zündschloss, Taschenhaken
    m.tris(plastic, cbox((0, 0.640, -0.318), (0.270, 0.225, 0.080), 0.026, None, 0), LINER, 45)
    m.tris(plastic, cbox((0, 0.650, -0.277), (0.250, 0.150, 0.010), 0.008, None, 2), (0.085, 0.087, 0.092), 30)
    m.tris(metal, turned([(0, 0.013), (0.009, 0.013), (0.009, 0.004), (0.004, 0)], (0.0, 0.700, -0.273), (0, 0, 1), 10), CHROME, 40)
    m.tris(metal, turned([(0, 0.016), (0.010, 0.016), (0.012, 0.006), (0.006, 0)], (0.075, 0.808, -0.362), (0, 0.2, 1), 10), CHROME, 40)
    pipe(m, "metal", [(0, 0.480, -0.372), (0, 0.472, -0.320), (0, 0.488, -0.304), (0, 0.506, -0.310)], 0.0055, CHROME, 5, 2)
    # Lenksäule: gewölbte Blende vorn auf dem Schild (die „Krawatte“) und Hupengitter
    tr = []
    for y, w, skew in ((0.560, 0.036, -0.020), (0.572, 0.050, -0.006), (0.62, 0.058, 0), (0.70, 0.061, 0), (0.78, 0.063, 0), (0.85, 0.064, 0), (0.905, 0.060, 0.004)):
        zb = float(np.interp(y, [0.38, 0.47, 0.58, 0.69, 0.78, 0.845, 0.90], [-0.372, -0.388, -0.395, -0.391, -0.382, -0.374, -0.367])) - 0.006
        nose = FRONT[2] + (y - FRONT[1]) * AXIS[2] / AXIS[1] - 0.046 - skew
        tr.append([v3(w * math.sin(t), y, zb + (nose - zb) * max(math.cos(t), 0.0) ** 0.6) for t in np.linspace(-math.pi / 2, math.pi / 2, 13)])
    m.tris(paint, grid(tr, lambda c: v3(c[0] * 2, 0, -0.06)), WHITE, 45)
    m.tris(paint, facing([[sum(tr[-1]) / 13, tr[-1][k], tr[-1][k + 1]] for k in range(12)], v3(0, 1, 0)), WHITE, 0)
    m.tris(paint, facing([[sum(tr[0]) / 13, tr[0][k], tr[0][k + 1]] for k in range(12)], v3(0, -1, 0)), WHITE, 0)
    for k in range(5):
        m.tris(metal, cbox((0, 0.660 + k * 0.021, FRONT[2] + (0.44 + k * 0.021) * AXIS[2] / AXIS[1] - 0.046), (0.070 - abs(k - 2) * 0.008, 0.0075, 0.012), 0.003), CHROME, 40)
    # Steuerrohr und Blinker vorn im Schild
    m.tris(metal, turned([(-0.10, 0), (-0.10, 0.030), (0.075, 0.030), (0.075, 0.036), (0.090, 0.036), (0.090, 0)], PIVOT, AXIS, 12), DARK, 35)
    for s in (-1, 1):
        c = v3(s * 0.142, 0.745, -0.354)
        d = unit(v3(s * 0.28, 0.06, -1))
        m.tris(metal, turned([(-0.010, 0.036), (0.012, 0.034), (0.014, 0.029)], c, d, 14), CHROME, 40)
        m.tris(gloss, turned([(0.012, 0.030), (0.024, 0.024), (0.029, 0.012), (0.030, 0)], c, d, 12), AMBER, 60)
    # Motor mit Getriebekasten links, Schwinge, Federbein
    case = [(0.23, 0.275), (0.33, 0.215), (0.50, 0.165), (0.62, 0.160), (0.665, 0.205), (0.655, 0.270), (0.58, 0.300), (0.42, 0.345), (0.27, 0.350)]
    t = slab(case, 0.056, 0.122, 0.016)
    m.tris(metal, mirrored(t), ALU, 40)
    for c, r in (((-0.122, 0.285, 0.315), 0.052), ((-0.122, 0.222, 0.580), 0.040)):
        m.tris(metal, turned([(-0.004, r + 0.006), (0.008, r), (0.012, r * 0.55), (0.009, 0)], c, (-1, 0, 0), 14), DARK, 35)
    for k in range(4):
        m.tris(metal, plain_box((-0.1235, 0.262 - k * 0.010, 0.440 + k * 0.004), (0.006, 0.004, 0.105), rot_x(0.22)), DARK, 0)
    pipe(m, "metal", [(-0.128, 0.285, 0.315), (-0.152, 0.262, 0.360), (-0.156, 0.212, 0.455)], 0.0075, STEEL, 5, 1)                     # Kickstarter
    m.tris(rubber, cbox((-0.168, 0.210, 0.460), (0.048, 0.018, 0.024), 0.006), BLACK, 30)
    m.tris(metal, plain_box((0, 0.300, 0.265), (0.19, 0.090, 0.110)), DARK, 0)
    m.tris(metal, slab([(0.21, 0.255), (0.60, 0.190), (0.625, 0.240), (0.24, 0.340)], 0.062, 0.084, 0.006), DARK, 35)
    m.tris(metal, turned([(0, 0.020), (0.016, 0.020), (0.018, 0.010), (0.018, 0)], (0.084, R, 0.58), (1, 0, 0), 8), STEEL, 30)
    a, b = v3(-0.098, 0.300, 0.630), v3(-0.092, 0.520, 0.690)
    m.tris(metal, turned([(0, 0.010), (0.22, 0.010)], a, b - a, 6), STEEL, 70)
    prof = [(0.03, 0.014)]
    for k in range(5):
        q = 0.036 + k * 0.026
        prof += [(q, 0.016), (q + 0.008, 0.027), (q + 0.016, 0.027)]
    m.tris(gloss, turned(prof + [(0.196, 0.014)], a, b - a, 7), (0.13, 0.13, 0.14), 30)
    # Auspuff rechts: Krümmer, Topf mit gebrochenen Enden, Hitzeblech, Endrohr
    pipe(m, "metal", [(0.060, 0.295, 0.230), (0.105, 0.235, 0.265), (0.128, 0.208, 0.340)], 0.0135, (0.40, 0.33, 0.25), 7, 2)
    d = unit(v3(0.02, 0.17, 1))
    m.tris(metal, turned([(-0.045, 0.014), (0.0, 0.040), (0.03, 0.049), (0.27, 0.050), (0.300, 0.040), (0.312, 0.020), (0.312, 0)], (0.140, 0.208, 0.372), d, 16), (0.30, 0.30, 0.31), 40)
    m.tris(metal, turned([(0.30, 0.013), (0.365, 0.013), (0.365, 0.009), (0.33, 0.009), (0.33, 0)], (0.146, 0.196, 0.372), d, 9), CHROME, 40)
    arc = [[v3(0.140, 0.208, 0.372) + d * q + v3(math.cos(t), math.sin(t), 0) * 0.056 for t in np.linspace(-0.55, 1.15, 7)] for q in (0.045, 0.09, 0.20, 0.245)]
    m.tris(metal, grid(arc, lambda c: v3(1, 0.4, 0)), CHROME, 40)
    # Rücklicht, Kennzeichenträger, Spritzlappen, Blinker hinten
    m.tris(metal, cbox((0, 0.640, 0.902), (0.106, 0.066, 0.030), 0.016, None, 2), CHROME, 40)
    m.tris(MATS["light_rear"], cbox((0, 0.640, 0.914), (0.088, 0.050, 0.028), 0.014, None, 2), RED, 50)
    rt = rot_x(math.radians(-14))
    m.tris(plastic, slab([(0.80, 0.545), (0.885, 0.560), (0.905, 0.470), (0.925, 0.330), (0.905, 0.325), (0.870, 0.470)], -0.062, 0.062, 0.008), BLACK, 35)
    pc = v3(0, 0.468, 0.922)
    m.tris(plastic, cbox(pc, (0.138, 0.128, 0.008), 0.008, rt, 2), BLACK, 30)
    m.tris(gloss, cbox(pc + rt @ v3(0, 0, 0.005), (0.126, 0.116, 0.006), 0.007, rt, 2), (0.80, 0.80, 0.77), 30)
    for j, row in enumerate(((0, 1, 1), (1, 1, 1))):                       # erfundene Zeichen: nur dunkle Balken
        for k, on in enumerate(row):
            if on:
                m.tris(plastic, plain_box(pc + rt @ v3((k - 1) * 0.036, 0.024 - j * 0.050, 0.0086), (0.022, 0.034, 0.001), rt), (0.03, 0.03, 0.035), 0)
    for s in (-1, 1):
        c = v3(s * 0.098, 0.590, 0.855)
        dd = unit(v3(s * 0.55, 0, 1))
        m.tris(metal, turned([(-0.03, 0.020), (0.008, 0.027), (0.012, 0.024)], c, dd, 12), CHROME, 40)
        m.tris(gloss, turned([(0.010, 0.024), (0.024, 0.018), (0.030, 0.008), (0.031, 0)], c, dd, 10), AMBER, 60)


def fork(m):
    metal, plastic, gloss, paint = (MATS[k] for k in ("metal", "plastic", "gloss", "paint"))
    # Schutzblech: rund gewölbt, seitlich heruntergezogen, hinten länger
    steps = [math.radians(a) for a in np.linspace(14, 172, 17)]
    prof = [(-0.079, -0.070), (-0.081, -0.030), (-0.072, 0.004), (-0.048, 0.028), (-0.018, 0.039), (0.018, 0.039), (0.048, 0.028), (0.072, 0.004), (0.081, -0.030), (0.079, -0.070)]
    rows, inner = [], []
    for i, a in enumerate(steps):
        e = v3(0, math.sin(a), -math.cos(a))
        q = i / (len(steps) - 1)
        narrow = 1 - 0.30 * max(0.0, 1 - q / 0.22) ** 2 - 0.16 * max(0.0, (q - 0.8) / 0.2) ** 2
        skirt = 0.45 + 0.55 * math.sin(math.pi * min(1.0, 0.12 + q * 0.80))
        c = FRONT + v3(0, 0.012, 0)
        rows.append([c + e * (R + (d if d > 0 else d * skirt)) + v3(x * narrow, 0, 0) for x, d in prof])
        inner.append([c + e * (R + (d if d > 0 else d * skirt) - 0.005) + v3(x * narrow * 0.95, 0, 0) for x, d in prof])
    m.tris(paint, grid(rows, lambda c: (c - FRONT) * v3(6, 1, 1)), WHITE, 55)
    m.tris(plastic, grid(inner, lambda c: -(c - FRONT) * v3(6, 1, 1)), BLACK, 55)
    edge = [r[0] for r in rows] + rows[-1][1:-1] + [r[-1] for r in rows[::-1]] + rows[0][::-1][1:-1]
    pipe(m, "paint", edge + [edge[0]], 0.0045, WHITE, 4, 0, False, 70)
    pipe(m, "metal", [r[4] * 0.5 + r[5] * 0.5 + unit((r[4] + r[5]) / 2 - FRONT) * 0.003 for r in rows[2:9]], 0.0062, CHROME, 5, 0, True, 70)    # Zierleiste
    # Einarmschwinge links mit Federbein, Trommelbremse
    pipe(m, "metal", [on_fork(0.55), on_fork(0.315), on_fork(0.255, -0.030, 0.0), on_fork(0.215, -0.084, 0.006), on_fork(0.10, -0.092, -0.030), on_fork(0.030, -0.090, -0.050)], [0.022, 0.022, 0.022, 0.020, 0.018, 0.018], STEEL, 9, 2, True, 70)
    arm = [FRONT + v3(-0.088, 0.030, 0.062), FRONT + v3(-0.088, 0.006, 0.0)]
    pipe(m, "metal", arm, [0.020, 0.024], ALU, 9, 0)
    m.tris(metal, turned([(-0.036, 0.052), (0.0, 0.052), (0.010, 0.040), (0.010, 0.018), (0.024, 0.014), (0.024, 0)], FRONT + v3(-0.070, 0, 0), (-1, 0, 0), 14), ALU, 35)
    a, b = FRONT + v3(-0.108, 0.012, -0.020), on_fork(0.225, -0.106, 0.035)
    L = float(np.linalg.norm(b - a))
    prof = [(0, 0.008), (0.03, 0.008)]
    for k in range(5):
        q = 0.035 + k * (L - 0.07) / 5
        prof += [(q, 0.012), (q + 0.007, 0.020), (q + 0.014, 0.020)]
    m.tris(gloss, turned(prof + [(L - 0.02, 0.011), (L, 0.011)], a, b - a, 7), (0.13, 0.13, 0.14), 30)
    # Lenkerkopf aus Blech, in die Lenkerenden auslaufend
    head = [(-0.152, 0.018, 0.018, 1.004, -0.364), (-0.120, 0.027, 0.028, 0.998, -0.372), (-0.080, 0.049, 0.050, 0.984, -0.392), (-0.045, 0.064, 0.066, 0.973, -0.408), (0.0, 0.069, 0.071, 0.969, -0.413)]
    head = head + [(-x, a, b, y, z) for x, a, b, y, z in head[-2::-1]]
    rings = []
    for x, ry, rz, y, z in smooth_sections(head, 2):
        rings.append([v3(x, y + ry * math.sin(t), z + rz * math.cos(t)) for t in np.linspace(0, 2 * math.pi, 16, endpoint=False)])
    mids = [sum(r) / 16 for r in rings]
    skin_ = []
    for (ra, ma), (rb, mb) in zip(zip(rings, mids), zip(rings[1:], mids[1:])):
        skin_ += grid([ra, rb], lambda c, q=(ma + mb) / 2: (c - q) * v3(0, 1, 1), True)
    m.tris(paint, skin_, WHITE, 55)
    pipe(m, "paint", [on_fork(0.655), on_fork(0.76, 0, 0.0)], [0.040, 0.052], WHITE, 14, 0, True, 50)                                  # Hals
    # Scheinwerfer: Chromring, Streuscheibe mit Kern
    h, fw = v3(0, 0.972, -0.468), unit(v3(0, -0.05, -1))
    m.tris(paint, turned([(-0.050, 0.067), (0.0, 0.066)], h, fw, 22), WHITE, 50)
    m.tris(metal, turned([(-0.006, 0.068), (0.010, 0.071), (0.019, 0.066), (0.018, 0.058)], h, fw, 22), CHROME, 50)
    m.tris(MATS["light_front"], turned([(0.017, 0.058), (0.025, 0.040), (0.029, 0.020), (0.030, 0)], h, fw, 18), (0.96, 0.96, 0.92), 80)
    # Tacho oben im Kopf, zum Fahrer geneigt
    c, up = v3(0, 1.028, -0.398), unit(v3(0, 1, 0.42))
    m.tris(metal, turned([(-0.020, 0.043), (0.010, 0.043), (0.012, 0.037)], c, up, 18), CHROME, 40)
    m.tris(gloss, disc_face(c + up * 0.008, 0.038, up, 18), (0.72, 0.70, 0.62), 0)
    side = unit(np.cross(up, v3(1, 0, 0)))
    for k in range(9):
        a = math.radians(-40 + k * 32.5)
        e = v3(1, 0, 0) * math.cos(a) + side * -math.sin(a) * -1
        q = c + up * 0.0125 + e * 0.028
        m.tris(plastic, facing([[q + e * 0.005, q + np.cross(up, e) * 0.0016, q - e * 0.005], [q + e * 0.005, q - e * 0.005, q - np.cross(up, e) * 0.0016]], up), BLACK, 0)
    e = unit(v3(-0.7, 0, 0) + side * 0.5)
    m.tris(plastic, facing([[c + up * 0.0158 + e * 0.026, c + up * 0.0158 + np.cross(up, e) * 0.003, c + up * 0.0158 - np.cross(up, e) * 0.003]], up), RED, 0)
    for s in (-1, 1):
        # Griff, Schalter, Hebel, Spiegel
        a, b = v3(s * 0.145, 1.0045, -0.3625), v3(s * 0.340, 1.012, -0.328)
        g = unit(b - a)
        m.tris(plastic, cbox(a + g * 0.018, (0.042, 0.044, 0.046), 0.013), BLACK, 40)
        prof = [(0.036, 0.013), (0.040, 0.0225), (0.046, 0.0225)]
        for k in range(5):
            q = 0.050 + k * 0.027
            prof += [(q, 0.0170), (q + 0.005, 0.0186), (q + 0.021, 0.0186)]
        prof += [(0.188, 0.0175), (0.190, 0.021), (0.199, 0.021), (0.203, 0.012), (0.203, 0)]
        m.tris(MATS["rubber"], turned(prof, a, g, 11), BLACK, 30)
        pipe(m, "metal", [a + v3(s * 0.010, 0.0, -0.020), a + v3(s * 0.042, -0.003, -0.050), a + v3(s * 0.110, -0.006, -0.052), a + v3(s * 0.182, -0.006, -0.040)], [0.0085, 0.0070, 0.0062, 0.0080], CHROME, 6, 3, True, 70)
        pipe(m, "metal", [a + v3(s * 0.012, 0.018, -0.004), a + v3(s * 0.026, 0.066, -0.014), a + v3(s * 0.066, 0.122, -0.010)], 0.0052, CHROME, 6, 3, True, 70)
        c = a + v3(s * 0.088, 0.158, -0.008)
        d = unit(v3(-s * 0.16, 0.02, 1))
        m.tris(metal, turned([(-0.022, 0), (-0.019, 0.022), (-0.008, 0.044), (0.004, 0.050), (0.007, 0.046)], c, d, 18), CHROME, 50)
        m.tris(metal, disc_face(c + d * 0.0005, 0.0455, d, 16), (0.52, 0.57, 0.63), 60)
    pipe(m, "rubber", [(-0.150, 0.992, -0.386), (-0.115, 0.955, -0.452), (-0.050, 0.890, -0.425)], 0.0045, BLACK, 5, 3, False)


def stand(m):
    """Mittelständer: zwei Beine mit Querstrebe, ausgeklappt."""
    for s in (-1, 1):
        pipe(m, "metal", [(s * 0.052, 0.250, 0.235), (s * 0.085, 0.130, 0.262), (s * 0.115, 0.012, 0.285), (s * 0.140, 0.009, 0.300)], 0.0105, DARK, 6, 1)
    pipe(m, "metal", [(-0.083, 0.135, 0.261), (0.083, 0.135, 0.261)], 0.008, DARK, 5, 0)


def main():
    folder = OUT
    for a in sys.argv[1:]:
        if a.startswith("--ziel="):
            folder = Path(a[7:])
    fr, fk, wh, st = Mesh(), Mesh(), Mesh(), Mesh()
    frame(fr)
    fork(fk)
    wheel(wh)
    stand(st)
    closer(fr)
    closer(fk)
    front, pivot = FRONT + v3(0, 0, REACH), PIVOT + v3(0, 0, REACH)
    root = Node("moped")
    root.add(Node("Frame", fr.primitives()))
    root.add(Node("WheelF", wh.primitives(), translation=tuple(front)))
    root.add(Node("WheelR", wh.primitives(), translation=tuple(REAR)))
    root.add(Node("Fork", shifted(fk, pivot).primitives(), translation=tuple(pivot)))
    root.add(Node("Stand", st.primitives()))
    whole, few = Mesh(), {"rubber": MATS["plastic"], "light_front": MATS["gloss"], "light_rear": MATS["gloss"]}
    for part, at in ((fr, (0, 0, 0)), (fk, (0, 0, 0)), (st, (0, 0, 0)), (wh, front), (wh, REAR)):
        whole.extend(part, at, few)
    size = Writer().write(folder / "moped.glb", [root, Node("parked", whole.primitives())])
    n = [q.count() for q in (fr, fk, wh, st)]
    lo, hi = whole.bounds()
    print(f"  moped: {size / 1024:.0f} KB, Rahmen {n[0]}, Gabel {n[1]}, Rad {n[2]}, Ständer {n[3]}, zusammen {whole.count()} Dreiecke")
    print("  Hülle", lo.round(3).tolist(), hi.round(3).tolist(), "Lenkkopf", pivot.round(4).tolist())


if __name__ == "__main__":
    main()
