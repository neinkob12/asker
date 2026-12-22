#!/usr/bin/env python3
"""Baut das Motorrad (unverkleidete Straßenmaschine ohne Marke) für `TwoWheeler`, Art `motorbike`.

Aufruf (aus godot/):  python3 tools/build_motorbike.py [--ziel=Ordner]
Ausgabe: assets/vehicles/motorbike.glb mit der Wurzel `motorbike` und den Knoten
  Frame   Rahmen, Motor, Tank, Sitzbank, Auspuff, Schwinge (fest)
  WheelF, WheelR   Räder (Ursprung in der Achse, drehen um X); am Hinterrad sitzen Kettenrad und Bremsscheibe
  Fork    Gabel mit Lenker, Spiegeln, Scheinwerfer, Schutzblech und Bremszangen (Ursprung im Lenkkopf, dreht um AXIS)
Vorn ist -Z, y hoch, Ursprung am Boden. Maße, Lenkachse, Griffe, Rasten und Sitz stehen auch in `TwoWheeler.SPECS["motorbike"]`:
Wer sie hier ändert, ändert sie dort mit. Lack hat das Material `paint` (Farbe im Spiel), kein Zufall, keine Schriftzüge.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

from bike_kit import (ALU, BLACK, CHROME, DARK, MATS, STEEL, brake_disc, cbox, disc_face, hub, mirrored, pipe, rim_band, shifted, skin, slab,
                      turned, tyre, v3)
from car_kit import Mesh, facing, loft, plain_box, revolve, rot_x, unit
from glb import Node, Writer

OUT = Path(__file__).parent.parent / "assets" / "vehicles"
R = 0.31                                   # Radradius vorn und hinten
FRONT, REAR = v3(0, R, -0.72), v3(0, R, 0.70)
PIVOT = v3(0, 0.88, -0.42)                 # Lenkkopf
RAKE = math.radians(24)
AXIS = v3(0, math.cos(RAKE), math.sin(RAKE))
SWING = v3(0, 0.425, 0.25)                 # Schwingenlager
WHITE = (0.95, 0.95, 0.95)                 # Farbfaktor des Lacks (wie der Grauwert der Autos)
BRONZE = (0.36, 0.25, 0.12)
AMBER = (0.95, 0.38, 0.03)


def on_fork(up, side=0.0, ahead=0.0):
    """Punkt an der Gabel: `up` m über der Vorderachse entlang der Gabel, `side` in x, `ahead` quer dazu nach vorn."""
    return FRONT + AXIS * up + v3(side, 0, 0) + v3(0, math.sin(RAKE), -math.cos(RAKE)) * ahead


def wheel(m, rear):
    w = 0.165 if rear else 0.115
    rim = 0.218
    tyre(m, R, w, rim, 22, 1.0, 7)
    rim_band(m, rim, w, 0.020, BLACK, 22, "gloss")
    x0 = w * 0.16
    for k in range(5):                     # Y-Speichen aus Guss
        a = 2 * math.pi * k / 5
        def cut(r, b, hw, hx):
            q, c = v3(0, math.cos(b), -math.sin(b)), v3(0, math.sin(b), math.cos(b)) * r
            return [c + q * hw * s + v3(hx * u, 0, 0) for s, u in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        m.tris(MATS["gloss"], loft([cut(0.034, a, 0.017, 0.028), cut(0.115, a, 0.017, 0.020)], False, False), BLACK, 30)
        for d in (-1, 1):
            m.tris(MATS["gloss"], loft([cut(0.106, a + d * 0.070, 0.0105, 0.020), cut(0.204, a + d * 0.30, 0.011, x0)], False, False), BLACK, 30)
    hub(m, 0.036, 0.062 if not rear else 0.075, DARK, 8, "metal")
    m.tris(MATS["metal"], revolve([(-0.088, 0.012), (0.088, 0.012)], 6), STEEL, 60)
    if rear:
        brake_disc(m, 0.060, 0.070, 0.110, 14, 8, STEEL, 0.034, 1)
        x = -0.080                         # Kettenrad links
        m.tris(MATS["metal"], revolve([(x - 0.004, 0.034), (x - 0.004, 0.098), (x + 0.004, 0.098)], 15), ALU, 30)
    else:
        for s in (-1, 1):
            brake_disc(m, s * 0.068, 0.108, 0.150, 18, 8, STEEL, 0.034, s)


def engine(m):
    metal, plastic, gloss = MATS["metal"], MATS["plastic"], MATS["gloss"]
    case = [(-0.27, 0.36), (-0.23, 0.265), (-0.10, 0.235), (0.14, 0.235), (0.24, 0.30), (0.285, 0.41), (0.24, 0.50), (0.10, 0.535), (-0.10, 0.525), (-0.23, 0.46)]
    m.tris(metal, slab(case, -0.135, 0.135, 0.022), DARK, 35)
    m.tris(metal, slab([(-0.19, 0.18), (0.10, 0.18), (0.13, 0.245), (-0.21, 0.245)], -0.075, 0.075, 0), BLACK, 35)      # Ölwanne
    # Deckel: Kupplung rechts, Lichtmaschine links, Ritzelabdeckung
    for x, side, z, y, r in ((0.130, 1, 0.055, 0.385, 0.092), (-0.130, -1, -0.120, 0.375, 0.080)):
        prof = [(0.0, r + 0.010), (0.020, r + 0.008), (0.042, r * 0.80), (0.036, r * 0.55), (0.036, 0)]
        m.tris(metal, revolve([(q, p) for q, p in reversed(prof)], 12, center=(x, y, z), side=side, inward=True), ALU, 32)
    m.tris(metal, mirrored(slab([(0.14, 0.33), (0.265, 0.36), (0.27, 0.47), (0.16, 0.49), (0.11, 0.41)], 0.130, 0.160, 0.008, False)), BLACK, 35)
    # Zylinder mit Kühlrippen, nach vorn geneigt: zwei Töpfe nebeneinander
    tilt = rot_x(-math.radians(17))
    base = v3(0, 0.50, -0.105)
    at = lambda x, y, z: base + tilt @ v3(x, y, z)  # noqa: E731
    m.tris(metal, plain_box(at(0, 0.075, 0), (0.250, 0.150, 0.150), tilt), BLACK, 0)
    for k in range(7):
        wd = 0.300 if k not in (0, 6) else 0.285
        m.tris(metal, plain_box(at(0, 0.020 + k * 0.0205, 0), (wd, 0.0065, 0.196), tilt), ALU, 0)
    m.tris(metal, cbox(at(0, 0.190, 0), (0.296, 0.080, 0.200), 0.014, tilt), DARK, 30)
    m.tris(gloss, cbox(at(0, 0.247, 0), (0.270, 0.042, 0.176), 0.016, tilt), BLACK, 40)
    # Auspuff: zwei Krümmer, Sammler, Topf rechts
    for s in (-1, 1):
        a = at(s * 0.072, 0.180, -0.098)
        pipe(m, "metal", [a, a + v3(0, -0.012, -0.055), (s * 0.075, 0.50, -0.345), (s * 0.072, 0.33, -0.325), (s * 0.060, 0.215, -0.22), (s * 0.035, 0.195, -0.06), (0.012 * s + 0.02, 0.195, 0.08)], 0.0205, (0.48, 0.40, 0.31), 7, 1, False)
        m.tris(metal, turned([(0, 0.031), (0.010, 0.031), (0.010, 0.020)], a, (0, -0.25, -1), 6), STEEL, 30)
    pipe(m, "metal", [(0.022, 0.196, 0.04), (0.050, 0.200, 0.14), (0.125, 0.235, 0.26), (0.170, 0.300, 0.36)], 0.030, (0.44, 0.40, 0.35), 8, 1, False)
    d = unit(v3(0.05, 0.36, 1.0))
    b = v3(0.172, 0.303, 0.362)
    m.tris(metal, turned([(-0.03, 0.030), (0.04, 0.055), (0.33, 0.056), (0.345, 0.050)], b, d, 10), ALU, 35)
    m.tris(gloss, turned([(0.345, 0.050), (0.372, 0.038), (0.372, 0.024), (0.33, 0.022), (0.33, 0.0)], b, d, 10), BLACK, 40)
    m.tris(plastic, slab([(0.395, 0.330), (0.56, 0.390), (0.545, 0.428), (0.385, 0.368)], 0.224, 0.234, 0, False), BLACK, 30)          # Hitzeschutz
    # Kühler vor dem Motor
    rt = rot_x(-math.radians(20))
    rc = v3(0, 0.625, -0.352)
    m.tris(plastic, plain_box(rc, (0.310, 0.210, 0.036), rt), BLACK, 0)
    for k in range(7):                     # Lamellen: je ein Streifen
        q = [rc + rt @ v3(sx * 0.136, -0.084 + k * 0.028 + sy * 0.004, -0.0188) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        m.tris(metal, facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], rt @ v3(0, 0, -1)), ALU, 0)
    for s in (-1, 1):
        m.tris(metal, plain_box(rc + rt @ v3(s * 0.150, 0, 0), (0.026, 0.216, 0.044), rt), DARK, 0)
    pipe(m, "rubber", [(0.140, 0.535, -0.33), (0.165, 0.47, -0.29), (0.140, 0.43, -0.20)], 0.013, BLACK, 5, 2, False)
    # Ansaugkasten unter der Sitzbank
    m.tris(plastic, slab([(0.02, 0.56), (0.20, 0.56), (0.25, 0.74), (0.02, 0.77)], -0.085, 0.085, 0), BLACK, 0)


def frame(m):
    metal, plastic, gloss, paint = MATS["metal"], MATS["plastic"], MATS["gloss"], MATS["paint"]
    # Rohrrahmen
    m.tris(metal, turned([(-0.10, 0), (-0.10, 0.034), (0.085, 0.034), (0.085, 0)], PIVOT, AXIS, 8), DARK, 35)
    for s in (-1, 1):
        c = (0.13, 0.13, 0.14)
        pipe(m, "gloss", [(s * 0.030, 0.90, -0.405), (s * 0.135, 0.820, -0.24), (s * 0.158, 0.700, -0.02), (s * 0.150, 0.560, 0.17), (s * 0.130, 0.440, 0.25)], 0.0165, c, 6, 1, False)
        pipe(m, "gloss", [(s * 0.030, 0.82, -0.445), (s * 0.150, 0.690, -0.235), (s * 0.160, 0.560, 0.005)], 0.0135, c, 5, 0, False)
        pipe(m, "gloss", [(s * 0.140, 0.800, -0.21), (s * 0.150, 0.690, -0.235)], 0.0115, c, 5, 0, False)
        pipe(m, "gloss", [(s * 0.158, 0.700, -0.02), (s * 0.160, 0.560, 0.005), (s * 0.140, 0.500, 0.06)], 0.0125, c, 5, 0, False)
        pipe(m, "gloss", [(s * 0.150, 0.690, 0.01), (s * 0.115, 0.755, 0.22), (s * 0.085, 0.800, 0.52)], 0.0125, c, 5, 0, False)
        pipe(m, "gloss", [(s * 0.145, 0.520, 0.20), (s * 0.092, 0.775, 0.42)], 0.0115, c, 5, 0, False)
        # Rahmenplatte am Schwingenlager
        t = slab([(0.17, 0.36), (0.285, 0.36), (0.300, 0.47), (0.235, 0.58), (0.150, 0.55)], 0.142, 0.156, 0.004, False)
        m.tris(metal, t if s > 0 else mirrored(t), DARK, 30)
        m.tris(metal, turned([(0, 0.020), (0.010, 0.020), (0.012, 0.010)], SWING + v3(s * 0.155, 0, 0), (s, 0, 0), 6), STEEL, 30)
        # Fußrasten mit Haltern
        t = slab([(0.225, 0.325), (0.262, 0.325), (0.262, 0.385), (0.225, 0.41)], 0.156, 0.166, 0, False)
        m.tris(metal, t if s > 0 else mirrored(t), ALU, 30)
        pipe(m, "metal", [(s * 0.160, 0.335, 0.125), (s * 0.160, 0.345, 0.225)], 0.008, ALU, 4, 0, False)
        m.tris(MATS["rubber"], cbox((s * 0.205, 0.338, 0.115), (0.095, 0.018, 0.026), 0.006), BLACK, 30)
        pipe(m, "metal", [(s * 0.175, 0.330, 0.12), (s * 0.185, 0.315, 0.03), (s * 0.185, 0.330, -0.03)], 0.0055, STEEL, 4, 0, False)       # Schalt- und Bremshebel
        m.tris(MATS["rubber"], plain_box((s * 0.205, 0.332, -0.035), (0.048, 0.015, 0.015)), BLACK, 0)
    # Schwinge
    for s in (-1, 1):
        t = slab([(0.21, 0.385), (0.29, 0.375), (0.58, 0.285), (0.745, 0.285), (0.750, 0.335), (0.60, 0.350), (0.34, 0.462), (0.23, 0.468)], 0.098, 0.126, 0.007, False)
        m.tris(metal, t if s > 0 else mirrored(t), ALU, 32)
        m.tris(metal, turned([(0, 0.022), (0.012, 0.022), (0.012, 0)], REAR + v3(s * 0.126, 0, 0), (s, 0, 0), 6), STEEL, 25)
    m.tris(metal, plain_box((0, 0.425, 0.315), (0.20, 0.060, 0.050)), ALU, 0)
    m.tris(metal, cbox((0.088, 0.400, 0.640), (0.036, 0.075, 0.060), 0.014, rot_x(0.5)), BLACK, 35)         # hintere Bremszange
    # Federbein mit Feder
    a, b = v3(0, 0.44, 0.33), v3(0, 0.70, 0.21)
    m.tris(metal, turned([(0, 0.016), (float(np.linalg.norm(b - a)), 0.016)], a, b - a, 5), STEEL, 80)
    prof = []
    for k in range(5):
        t = 0.045 + k * 0.038
        prof += [(t, 0.018), (t + 0.012, 0.037), (t + 0.024, 0.037)]
    prof += [(0.236, 0.018)]
    m.tris(gloss, turned(prof, a, b - a, 5), (0.55, 0.05, 0.03), 30)
    # Kette links: oberes und unteres Trum um Ritzel und Kettenrad
    f, rr = v3(-0.080, 0.425, 0.215), v3(-0.080, R, 0.70)
    ru, rl = 0.034, 0.099
    dirc = math.atan2(rr[1] - f[1], rr[2] - f[2])
    loop = [rr + v3(0, rl * math.cos(t), rl * math.sin(t)) for t in np.linspace(-dirc - 0.10, math.pi - dirc + 0.10, 7)]
    loop += [f + v3(0, ru * math.cos(t), ru * math.sin(t)) for t in np.linspace(math.pi - dirc, 2 * math.pi - dirc, 3)]
    mid = (f + rr) / 2
    for i in range(len(loop)):
        p, q = loop[i], loop[(i + 1) % len(loop)]
        dd = unit(q - p)
        nn = v3(0, dd[2], -dd[1])
        if nn @ ((p + q) / 2 - mid) < 0:
            nn = -nn
        lo = [p - nn * 0.006, q - nn * 0.006, q + nn * 0.007, p + nn * 0.007]
        xs = v3(0.007, 0, 0)
        m.tris(metal, facing([[lo[0] - xs, lo[1] - xs, lo[2] - xs], [lo[0] - xs, lo[2] - xs, lo[3] - xs]], v3(-1, 0, 0)), (0.20, 0.17, 0.12), 0)
        m.tris(metal, facing([[lo[2] - xs, lo[3] - xs, lo[3] + xs], [lo[2] - xs, lo[3] + xs, lo[2] + xs]], nn), (0.20, 0.17, 0.12), 0)
        m.tris(metal, facing([[lo[0] - xs, lo[1] - xs, lo[1] + xs], [lo[0] - xs, lo[1] + xs, lo[0] + xs]], -nn), (0.10, 0.09, 0.07), 0)
    m.tris(plastic, slab([(0.33, 0.478), (0.64, 0.415), (0.70, 0.425), (0.66, 0.440), (0.35, 0.500)], -0.100, -0.066, 0), BLACK, 0)     # Kettenschutz
    # Seitenständer, eingeklappt
    pipe(m, "metal", [(-0.120, 0.275, 0.02), (-0.150, 0.235, 0.20), (-0.158, 0.232, 0.27)], [0.011, 0.009, 0.013], DARK, 5)
    # Tank: vorn breit, an den Knien schmal
    tank = [(-0.375, 0.050, 0.865, 0.945), (-0.345, 0.105, 0.815, 0.985), (-0.27, 0.146, 0.780, 1.012), (-0.17, 0.150, 0.768, 1.010),
            (-0.07, 0.122, 0.762, 0.975), (0.02, 0.098, 0.760, 0.900), (0.065, 0.080, 0.770, 0.845)]
    m.tris(paint, skin(tank, 16, 2.5, True, True), WHITE, 60)
    m.tris(metal, turned([(0, 0.036), (0.008, 0.034), (0.008, 0.014), (0.004, 0)], (0, 1.009, -0.235), (0, 1, -0.02), 10), CHROME, 25)
    for s in (-1, 1):                      # Kniepolster und Kühlerverkleidung
        t = slab([(-0.33, 0.775), (-0.405, 0.700), (-0.385, 0.560), (-0.335, 0.545), (-0.290, 0.655), (-0.175, 0.755), (-0.180, 0.800)], 0.158, 0.172, 0.006, False)
        m.tris(paint, t if s > 0 else mirrored(t), WHITE, 32)
        t = slab([(-0.375, 0.660), (-0.365, 0.590), (-0.345, 0.585), (-0.318, 0.655)], 0.170, 0.1745, 0, False)
        m.tris(plastic, t if s > 0 else mirrored(t), BLACK, 0)
        # Seitendeckel unter der Bank
        t = slab([(0.055, 0.745), (0.300, 0.760), (0.235, 0.640), (0.130, 0.600), (0.060, 0.640)], 0.118, 0.130, 0.006, False)
        m.tris(paint, t if s > 0 else mirrored(t), WHITE, 32)
    # Sitzbank in zwei Stufen, Heck mit Bürzel
    seat = [(0.030, 0.085, 0.780, 0.835), (0.10, 0.105, 0.765, 0.812), (0.21, 0.135, 0.758, 0.802), (0.30, 0.140, 0.762, 0.818), (0.345, 0.128, 0.785, 0.858)]
    m.tris(plastic, skin(seat, 12, 3.2, False, True), BLACK, 50)
    pill = [(0.335, 0.108, 0.795, 0.862), (0.42, 0.112, 0.815, 0.882), (0.52, 0.098, 0.835, 0.898), (0.575, 0.075, 0.850, 0.895)]
    m.tris(plastic, skin(pill, 12, 3.0, False, True), BLACK, 50)
    for z, w, y in ((0.155, 0.112, 0.807), (0.265, 0.131, 0.8115)):                              # Nähte
        m.tris(plastic, plain_box((0, y, z), (w * 1.55, 0.0022, 0.004)), (0.16, 0.16, 0.17), 0)
    tail = [(0.20, 0.110, 0.728, 0.775), (0.34, 0.118, 0.745, 0.812), (0.48, 0.100, 0.782, 0.845), (0.60, 0.072, 0.820, 0.880), (0.665, 0.048, 0.840, 0.882)]
    m.tris(paint, skin(tail, 12, 2.6, False, True), WHITE, 55)
    # Rücklicht, Kennzeichen, Blinker
    m.tris(gloss, plain_box((0, 0.858, 0.664), (0.086, 0.034, 0.016)), BLACK, 0)
    for y, h in ((0.866, 0.0085), (0.851, 0.0085)):
        m.tris(MATS["light_rear"], plain_box((0, y, 0.673), (0.074, h, 0.005)), (0.85, 0.03, 0.03), 0)
    m.tris(plastic, slab([(0.50, 0.785), (0.60, 0.822), (0.72, 0.790), (0.865, 0.775), (0.875, 0.755), (0.71, 0.762), (0.60, 0.775)], -0.022, 0.022, 0), BLACK, 0)
    pr = rot_x(math.radians(-16))
    pc = v3(0, 0.690, 0.876)
    m.tris(plastic, plain_box(pc, (0.190, 0.155, 0.010), pr), DARK, 0)
    m.tris(plastic, plain_box(pc + pr @ v3(0.012, 0, 0.0062), (0.156, 0.140, 0.002), pr), (0.80, 0.81, 0.80), 0)
    m.tris(plastic, plain_box(pc + pr @ v3(-0.077, 0, 0.0062), (0.022, 0.140, 0.002), pr), (0.03, 0.10, 0.42), 0)
    for x, y in ((-0.030, 0.032), (0.020, 0.032), (0.062, 0.032), (-0.018, -0.032), (0.026, -0.032), (0.064, -0.032)):
        q = [pc + pr @ v3(x + sx * 0.014, y + sy * 0.022, 0.0082) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        m.tris(plastic, facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], v3(0, 0, 1)), BLACK, 0)
    m.tris(MATS["light_rear"], plain_box((0, 0.782, 0.874), (0.040, 0.010, 0.012)), (0.8, 0.8, 0.75), 0)
    for s in (-1, 1):
        pipe(m, "plastic", [(s * 0.015, 0.783, 0.80), (s * 0.095, 0.786, 0.805)], 0.006, BLACK, 4, 0, False)
        m.tris(gloss, turned([(-0.028, 0), (-0.020, 0.015), (0.010, 0.019), (0.020, 0)], (s * 0.112, 0.787, 0.806), (0, 0, 1), 5), AMBER, 50)
    # Spritzschutz am Hinterrad
    arc = [(math.radians(a), R + 0.020) for a in range(-8, 74, 16)]
    out = [(REAR[2] - r * math.cos(a), REAR[1] + r * math.sin(a)) for a, r in arc]
    ins = [(REAR[2] - (r - 0.010) * math.cos(a), REAR[1] + (r - 0.010) * math.sin(a)) for a, r in reversed(arc)]
    m.tris(plastic, slab(out + ins, -0.092, 0.092, 0), BLACK, 40)


def fork(m):
    metal, plastic, gloss = MATS["metal"], MATS["plastic"], MATS["gloss"]
    for s in (-1, 1):
        x = s * 0.102
        m.tris(metal, turned([(-0.030, 0), (-0.028, 0.022), (0.040, 0.026), (0.075, 0.0185), (0.27, 0.0185)], on_fork(0, x), AXIS, 8), CHROME, 40)
        m.tris(metal, turned([(0.262, 0.0185), (0.262, 0.031), (0.290, 0.0275), (0.690, 0.0275), (0.695, 0)], on_fork(0, x), AXIS, 8), BRONZE, 40)
        # Bremszange vorn mit Leitung
        m.tris(metal, cbox(on_fork(0.105, s * 0.076, -0.078), (0.050, 0.092, 0.050), 0.014, rot_x(0.25)), BLACK, 40)
        m.tris(metal, plain_box(on_fork(0.060, s * 0.092, -0.035), (0.016, 0.050, 0.055)), DARK, 0)
        pipe(m, "rubber", [on_fork(0.15, s * 0.082, -0.080), on_fork(0.30, s * 0.110, -0.050), on_fork(0.44, s * 0.112, -0.036), on_fork(0.56, s * 0.06, 0.036)], 0.0045, BLACK, 3, 1, False)
    m.tris(metal, turned([(-0.080, 0.012), (0.080, 0.012)], FRONT, (1, 0, 0), 6), STEEL, 40)
    for up in (0.485, 0.665):              # Gabelbrücken
        t = [on_fork(up, 0, 0.034), on_fork(up, 0, -0.052)]
        rt = rot_x(RAKE)
        c = (t[0] + t[1]) / 2
        m.tris(metal, cbox(c, (0.262, 0.030, 0.080), 0.016, rt, 1), BLACK, 40)
    m.tris(metal, turned([(0, 0.021), (0.010, 0.021), (0.012, 0.014), (0.012, 0)], on_fork(0.680, 0, -0.034), AXIS, 6), CHROME, 30)
    # Schutzblech vorn
    arc = [math.radians(a) for a in range(28, 154, 9)]
    rings = []
    for a in arc:
        e = v3(0, math.sin(a), -math.cos(a))
        c = FRONT
        rings.append([c + e * (R + d) + v3(x, 0, 0) for x, d in ((-0.066, -0.022), (-0.062, 0.010), (-0.032, 0.024), (0.032, 0.024), (0.062, 0.010), (0.066, -0.022),
                                                                 (0.058, -0.020), (0.028, 0.017), (-0.028, 0.017), (-0.058, -0.020))])
    band = []
    for a, b in zip(rings, rings[1:]):
        for k in (0, 1, 2, 3, 4, 5, 9):    # die Innenseite über dem Reifen sieht niemand
            j = (k + 1) % 10
            q = [a[k], a[j], b[j], b[k]]
            mid = sum(q) / 4
            want = (mid - FRONT) * v3(0, 1, 1) if k in (1, 2, 3) or k in (0, 4) else -(mid - FRONT) * v3(0, 1, 1)
            if k in (0, 4):
                want = v3(mid[0], 0, 0)
            band += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], want)
    for r, d in ((rings[0], v3(0, 0, 0) + rings[0][3] - rings[1][3]), (rings[-1], rings[-1][3] - rings[-2][3])):
        for k in range(4):
            i, j = k, k + 1
            q = [r[i], r[j], r[9 - j if 9 - j > 5 else 6], r[9 - i if i else 9]]
            band += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], d)
    m.tris(MATS["paint"], band, WHITE, 45)
    for s in (-1, 1):
        t = slab([(FRONT[2] - 0.055, 0.615), (FRONT[2] + 0.075, 0.600), (FRONT[2] + 0.145, 0.500), (FRONT[2] + 0.105, 0.485)], 0.062, 0.070, 0, False)
        m.tris(plastic, t if s > 0 else mirrored(t), BLACK, 30)
    # Lenker mit Klemmen, Griffen, Hebeln, Schaltern
    y0 = on_fork(0.70, 0, -0.030)
    for s in (-1, 1):
        m.tris(metal, plain_box(y0 + v3(s * 0.045, 0.004, 0), (0.030, 0.056, 0.040)), DARK, 0)
        pipe(m, "metal", [(0, y0[1] + 0.018, y0[2]), (s * 0.075, y0[1] + 0.018, y0[2]), (s * 0.165, 1.012, -0.372), (s * 0.250, 1.004, -0.325), (s * 0.385, 1.000, -0.298)], 0.0112, DARK, 6, 1, False)
        g = unit(v3(s * 0.135, -0.004, 0.027))
        b = v3(s * 0.268, 1.0035, -0.3215)
        prof = [(-0.002, 0.012), (-0.002, 0.024), (0.004, 0.0165)]
        prof += [(0.050, 0.0185), (0.112, 0.0165)]
        m.tris(MATS["rubber"], turned(prof, b, g, 6), BLACK, 30)
        m.tris(metal, turned([(0.112, 0.013), (0.116, 0.019), (0.132, 0.019), (0.138, 0)], b, g, 6), ALU, 35)
        m.tris(plastic, cbox((s * 0.243, 1.008, -0.330), (0.040, 0.036, 0.040), 0.010), BLACK, 35)
        pipe(m, "metal", [(s * 0.225, 1.004, -0.360), (s * 0.262, 1.002, -0.392), (s * 0.330, 0.998, -0.382), (s * 0.392, 0.994, -0.360)], [0.009, 0.0065, 0.006, 0.0075], ALU, 4, 1)
        # Spiegel
        pipe(m, "metal", [(s * 0.222, 1.020, -0.340), (s * 0.255, 1.090, -0.355), (s * 0.315, 1.155, -0.345)], 0.0058, BLACK, 4, 1, False)
        c = v3(s * 0.345, 1.170, -0.338)
        ring = []
        for zz, k in ((-0.024, 0.60), (0.004, 1.0)):
            ring.append([c + v3((0.062 * math.copysign(abs(math.cos(t)) ** 0.7, math.cos(t))) * k, (0.036 * math.copysign(abs(math.sin(t)) ** 0.7, math.sin(t))) * k, zz) for t in np.linspace(0, 2 * math.pi, 9, endpoint=False)])
        m.tris(gloss, loft(ring, True, False), BLACK, 50)
        face = [q for q in ring[-1]]
        m.tris(metal, facing([[c + v3(0, 0, 0.003), face[k], face[(k + 1) % 9]] for k in range(9)], v3(0, 0, 1)), (0.55, 0.60, 0.66), 0)
        # Blinker vorn
        pipe(m, "plastic", [on_fork(0.575, s * 0.120), on_fork(0.575, s * 0.185, 0.01)], 0.006, BLACK, 4, 0, False)
        m.tris(gloss, turned([(-0.028, 0), (-0.020, 0.015), (0.010, 0.019), (0.020, 0)], on_fork(0.575, s * 0.200, 0.012), (0, 0, -1), 5), AMBER, 50)
        # Züge
        pipe(m, "rubber", [(s * 0.225, 1.000, -0.350), (s * 0.150, 0.985, -0.470), (s * 0.060, 0.900, -0.470)], 0.0045, BLACK, 3, 1, False)
    m.tris(metal, turned([(0, 0.018), (0.034, 0.020), (0.036, 0)], (0.215, 1.018, -0.365), (0, 1, 0), 8), DARK, 35)          # Bremsflüssigkeit
    # Scheinwerfer: Topf, Ring, Tagfahrlicht, Linse
    h = on_fork(0.560, 0, 0.115)
    fw = unit(v3(0, -0.05, -1))
    m.tris(gloss, turned([(-0.085, 0), (-0.075, 0.050), (-0.030, 0.084), (0.034, 0.092)], h, fw, 13), BLACK, 50)
    m.tris(metal, turned([(0.032, 0.096), (0.047, 0.093), (0.044, 0.083)], h, fw, 13), CHROME, 40)
    m.tris(MATS["light_front"], turned([(0.044, 0.083), (0.044, 0.067)], h, fw, 13), (1, 1, 1), 40)
    m.tris(gloss, turned([(0.044, 0.067), (0.020, 0.052), (0.020, 0.036)], h, fw, 13), (0.18, 0.19, 0.20), 40)
    m.tris(MATS["light_front"], disc_face(h + fw * 0.021, 0.040, fw, 8), (0.95, 0.97, 1.0), 70)
    for s in (-1, 1):
        m.tris(plastic, plain_box(h + v3(s * 0.098, 0.0, 0.040), (0.010, 0.040, 0.085)), BLACK, 0)
    # Anzeige: flaches Display im Gehäuse, zum Fahrer geneigt
    rt = rot_x(math.radians(38))
    c = v3(0, 1.052, -0.488)
    m.tris(plastic, cbox(c, (0.142, 0.020, 0.086), 0.014, rt, 1), BLACK, 40)
    m.tris(gloss, plain_box(c + rt @ v3(0, 0.0108, 0), (0.122, 0.002, 0.066), rt), (0.012, 0.018, 0.026), 0)
    for x, z, w, hh in ((-0.018, -0.006, 0.050, 0.026), (0.038, -0.014, 0.022, 0.008), (0.038, 0.004, 0.022, 0.008)):
        q = [c + rt @ v3(x + sx * w / 2, 0.0126, z + sz * hh / 2) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        m.tris(MATS["light_front"], facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], v3(0, 1, 0)), (0.35, 0.55, 0.62), 0)
    pipe(m, "plastic", [on_fork(0.665, 0, 0.03), c + v3(0, -0.012, 0.005)], 0.010, BLACK, 4, 0, False)


def main():
    folder = OUT
    for a in sys.argv[1:]:
        if a.startswith("--ziel="):
            folder = Path(a[7:])
    fr, fk, wf, wr = Mesh(), Mesh(), Mesh(), Mesh()
    frame(fr)
    engine(fr)
    fork(fk)
    wheel(wf, False)
    wheel(wr, True)
    root = Node("motorbike")
    root.add(Node("Frame", fr.primitives()))
    root.add(Node("WheelF", wf.primitives(), translation=tuple(FRONT)))
    root.add(Node("WheelR", wr.primitives(), translation=tuple(REAR)))
    root.add(Node("Fork", shifted(fk, PIVOT).primitives(), translation=tuple(PIVOT)))
    size = Writer().write(folder / "motorbike.glb", [root])
    n = [q.count() for q in (fr, fk, wf, wr)]
    print(f"  motorbike: {size / 1024:.0f} KB, Rahmen {n[0]}, Gabel {n[1]}, Räder {n[2]} + {n[3]}, zusammen {sum(n)} Dreiecke{'  ÜBER DEM BUDGET' if sum(n) > 6000 else ''}")
    print("  Achse", AXIS.round(4).tolist(), "Lenkkopf", PIVOT.tolist())


if __name__ == "__main__":
    main()
