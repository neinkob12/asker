#!/usr/bin/env python3
"""Baut Fahrrad und E-Roller für `TwoWheeler` neu (ersetzt `export_two_wheelers.py`, dessen Vorlage aus dem Browser-Spiel kantig war).

Aufruf (aus godot/):  python3 tools/build_two_wheelers.py [--ziel=Ordner]
Ausgabe: assets/vehicles/two_wheelers.glb mit den Wurzeln `bike` und `escooter`, je mit den Knoten
  Frame      Rahmen (fest); beim E-Roller heißen die Knoten in Godot WheelF2, WheelR2, Fork2, Frame2 (doppelte Namen werden eindeutig)
  WheelF, WheelR   Räder (Ursprung in der Radmitte, drehen um X)
  Fork       Gabel mit Lenker (Ursprung am Lenkkopf, dreht um die Lenkachse)
  Crank      Kurbel mit Pedalen (nur Fahrrad, Ursprung an der Tretlagerachse, dreht um X)
Dazu die Ausführungen des Fahrrads (`TwoWheeler.LOOKS`) `bike_korb`, `bike_weide`, `bike_miet` und `bike_sport`: nur Frame und Fork, Räder und
Kurbel kommen von `bike`. Sie sehen aus wie die abgestellten Räder aus tools/build_finds.py (bike_black, bike_green, bike_rent, bike_blue/ochre).
Radmitten, Lenkkopf, Tretlager, Griffe, Sattel und Pedale liegen dort, wo sie immer lagen: `TwoWheeler.SPECS` hängt daran.
Vorn liegt bei -Z, y nach oben. Lack hat das Material `paint` (Farbe im Spiel). Kein Zufall, keine Schriftzüge.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

from bike_kit import ALU, BLACK, CHROME, DARK, MATS, STEEL, brake_disc, cbox, disc_face, hub, mirrored, pipe, rim_band, shifted, skin, slab, turned, tyre, v3
from car_kit import Mesh, facing, loft, plain_box, revolve, rot_x, unit
from glb import Node, Writer

OUT = Path(__file__).parent.parent / "assets" / "vehicles"
WHITE = (0.95, 0.95, 0.95)                 # Farbfaktor des Lacks
LEATHER = (0.10, 0.055, 0.032)
RED = (0.85, 0.03, 0.03)
RENT = (0.50, 0.017, 0.020)                # Rot der Mieträder: Korb und Schutzbleche
WICKER = (0.30, 0.170, 0.070)


def fender(m, material, color, center, radius, w, a0, a1, n, thick=0.004):
    """Schutzblech: gewölbtes Band um die Radmitte, Winkel in Grad (0 = vorn, 90 = oben, 180 = hinten)."""
    rings = []
    for a in np.linspace(math.radians(a0), math.radians(a1), n):
        e = v3(0, math.sin(a), -math.cos(a))
        rings.append([np.asarray(center) + e * (radius + d) + v3(x, 0, 0)
                      for x, d in ((-w, -0.012), (-w * 0.72, 0.004), (0, 0.009), (w * 0.72, 0.004), (w, -0.012), (0, 0.009 - thick))])
    m.tris(MATS[material], loft(rings), color, 60)


# ====================================================================================================== Fahrrad
def bike_wheel(m, rear):
    r, rim = 0.34, 0.308
    tyre(m, r, 0.044, rim, 26)
    rim_band(m, rim, 0.034, 0.013, CHROME, 26)
    hub(m, 0.017 if not rear else 0.022, 0.040, STEEL, 7, "metal", 0.010)
    n = 20
    for k in range(n):                     # gekreuzte Speichen, abwechselnd links und rechts
        s = 1 if k % 2 else -1
        a = 2 * math.pi * k / n
        b = a + (0.95 if (k // 2) % 2 else -0.95)
        p = v3(s * 0.022, math.sin(b) * 0.026, math.cos(b) * 0.026)
        q = v3(0, math.sin(a) * 0.300, math.cos(a) * 0.300)
        pipe(m, "metal", [p, q], 0.0013, STEEL, 3, 0, False, 0)
    m.tris(MATS["metal"], revolve([(-0.046, 0.0055), (0.046, 0.0055)], 6), STEEL, 60)
    for a in (0.6, 0.6 + math.pi):         # Speichenstrahler
        c = v3(0, math.sin(a), math.cos(a)) * 0.215
        t = v3(0, math.cos(a), -math.sin(a))
        for s in (-1, 1):
            q = [c + t * 0.030 + v3(s * 0.009, 0, 0), c - t * 0.030 + v3(s * 0.009, 0, 0), c + unit(c) * 0.026 + v3(s * 0.009, 0, 0), c - unit(c) * 0.015 + v3(s * 0.009, 0, 0)]
            m.tris(MATS["gloss"], facing([[q[0], q[2], q[1]], [q[0], q[1], q[3]]], v3(s, 0, 0)), (0.90, 0.42, 0.05), 0)
    if rear:
        x = 0.030                          # Ritzelpaket rechts
        m.tris(MATS["metal"], revolve([(x, 0.018), (x, 0.042), (x + 0.003, 0.042), (x + 0.005, 0.034), (x + 0.012, 0.030), (x + 0.012, 0.012)], 12), ALU, 30)


def bike_frame(m, guard=BLACK, rack=True, saddle_color=LEATHER):
    """`guard` Farbe der Schutzbleche (None = keine), `rack` mit Gepäckträger."""
    paint, metal, plastic = "paint", MATS["metal"], MATS["plastic"]
    bb, axle = v3(0, 0.30, 0.06), v3(0, 0.34, 0.53)
    head = lambda y: v3(0, y, -0.45 + (y - 0.64) * 0.2273)  # noqa: E731
    lug = v3(0, 0.735, 0.185)
    m.tris(MATS[paint], turned([(-0.075, 0), (-0.075, 0.021), (-0.066, 0.0185), (0.066, 0.0185), (0.075, 0.021), (0.075, 0)], head(0.765), head(1.0) - head(0.0), 9), WHITE, 40)
    pipe(m, paint, [bb, lug + v3(0, 0.012, 0.003)], 0.0155, WHITE, 8, 0, True)
    pipe(m, paint, [lug + v3(0, -0.020, 0), head(0.805)], 0.0150, WHITE, 8, 0, False)
    pipe(m, paint, [bb, head(0.715)], 0.0185, WHITE, 8, 0, False)
    m.tris(MATS[paint], revolve([(-0.036, 0), (-0.036, 0.021), (0.036, 0.021), (0.036, 0)], 9, center=bb), WHITE, 40)
    for s in (-1, 1):
        pipe(m, paint, [bb + v3(s * 0.018, 0, 0.008), (s * 0.034, 0.312, 0.22), axle + v3(s * 0.047, 0, 0)], [0.0105, 0.0095, 0.0080], WHITE, 6, 0, False)
        pipe(m, paint, [lug + v3(s * 0.012, -0.012, 0.004), (s * 0.034, 0.620, 0.275), axle + v3(s * 0.047, 0.006, 0)], [0.0085, 0.0085, 0.0070], WHITE, 6, 0, False)
        t = slab([(0.512, 0.325), (0.548, 0.330), (0.552, 0.352), (0.520, 0.362)], 0.044, 0.050, 0)
        m.tris(metal, t if s > 0 else mirrored(t), STEEL, 0)
        m.tris(metal, turned([(0, 0.0095), (0.007, 0.0095), (0.010, 0)], axle + v3(s * 0.050, 0, 0), (s, 0, 0), 6), CHROME, 0)
        # Gepäckträger
        if rack:
            pipe(m, "metal", [(s * 0.052, 0.352, 0.530), (s * 0.062, 0.700, 0.560)], 0.0048, BLACK, 5, 0, False)
            pipe(m, "metal", [(s * 0.052, 0.352, 0.530), (s * 0.062, 0.700, 0.745)], 0.0048, BLACK, 5, 0, False)
            pipe(m, "metal", [(s * 0.022, 0.690, 0.270), (s * 0.062, 0.702, 0.350), (s * 0.062, 0.702, 0.770), (s * 0.030, 0.702, 0.800)], 0.0055, BLACK, 5, 0, True)
        if guard:
            pipe(m, "metal", [axle + v3(s * 0.046, 0.008, 0), (s * 0.029, 0.470, 0.880)], 0.0024, STEEL, 3, 0, False)          # Schutzblechstrebe
    if rack:
        for z in (0.40, 0.50, 0.60, 0.70):
            m.tris(metal, plain_box((0, 0.702, z), (0.124, 0.006, 0.010)), BLACK, 0)
        pipe(m, "metal", [(-0.030, 0.702, 0.800), (0.030, 0.702, 0.800)], 0.0055, BLACK, 5)
        for x in (-0.016, 0.016):              # Spannbügel
            pipe(m, "metal", [(x, 0.712, 0.40), (x, 0.716, 0.70)], 0.0032, STEEL, 4, 0, True)
    if guard:
        fender(m, "gloss", guard, (0, 0.34, 0.53), 0.352, 0.029, 42, 205, 13)
    # Sattel, Stütze, Klemme
    pipe(m, "metal", [lug, (0, 0.800, 0.205)], 0.0125, CHROME, 8, 0, False)
    m.tris(metal, turned([(0, 0), (0, 0.021), (0.022, 0.021), (0.022, 0)], lug + v3(0, 0.004, 0.001), v3(0, 1, 0.28), 8), CHROME, 35)
    saddle = [(0.060, 0.016, 0.818, 0.838), (0.085, 0.026, 0.808, 0.846), (0.160, 0.034, 0.802, 0.843), (0.225, 0.056, 0.800, 0.838), (0.290, 0.077, 0.805, 0.845), (0.325, 0.066, 0.812, 0.846), (0.338, 0.040, 0.820, 0.842)]
    m.tris(plastic, skin(saddle, 12, 2.6), saddle_color, 60)
    for s in (-1, 1):
        pipe(m, "metal", [(s * 0.020, 0.812, 0.10), (s * 0.022, 0.797, 0.17), (s * 0.022, 0.797, 0.24), (s * 0.042, 0.808, 0.30)], 0.0035, STEEL, 4, 0, False)
        m.tris(metal, turned([(0, 0.013), (0.008, 0.009), (0.014, 0.013), (0.020, 0.009), (0.026, 0.013)], (s * 0.042, 0.782, 0.293), (0, 1, 0), 6), STEEL, 25)
    # Kettenschutz und Kette rechts
    m.tris(MATS["gloss"], slab([(-0.055, 0.300), (-0.035, 0.352), (0.030, 0.392), (0.110, 0.392), (0.50, 0.388), (0.535, 0.372), (0.50, 0.362), (0.170, 0.352)], 0.046, 0.054, 0.002), BLACK, 30)
    for y0, y1 in ((0.378, 0.380), (0.222, 0.300)):
        pipe(m, "metal", [(0.0385, y0, 0.07), (0.0385, y1, 0.53)], 0.0042, (0.20, 0.17, 0.13), 4, 0, False)
    # Seitenständer, Rücklicht, Trinkflasche am Rahmen
    pipe(m, "metal", [(-0.030, 0.292, 0.13), (-0.068, 0.270, 0.29), (-0.075, 0.262, 0.40)], [0.0085, 0.0070, 0.0085], BLACK, 6)
    lamp = v3(0, 0.672, 0.812) if rack else v3(0, 0.765, 0.236)          # ohne Gepäckträger sitzt das Rücklicht an der Sattelstütze
    m.tris(plastic, cbox(lamp, (0.090 if rack else 0.040, 0.034, 0.018), 0.007, None, 2), BLACK, 40)
    m.tris(MATS["light_rear"], cbox(lamp + v3(0, 0, 0.012), (0.076 if rack else 0.030, 0.020, 0.008), 0.005, None, 2), RED, 40)
    m.tris(MATS["rubber"], turned([(-0.075, 0), (-0.075, 0.020), (0.075, 0.020), (0.075, 0)], (0.0, 0.515, -0.196), v3(0, 0.415, -0.4927), 8), (0.05, 0.12, 0.16), 40)
    pipe(m, "rubber", [head(0.86) + v3(0.02, 0.01, 0.0), head(0.80) + v3(0.024, 0, 0.05), lug + v3(0.018, 0.010, -0.06), lug + v3(0.018, -0.01, 0.02)], 0.0028, BLACK, 3, 0, False)


def bike_fork(m, guard=BLACK, basket=None):
    """`basket`: "draht", "weide" oder "kiste" vorn am Lenker; die Lampe sitzt dann darunter."""
    metal = MATS["metal"]
    head = lambda y, d=0.0: v3(0, y, -0.45 + (y - 0.64) * 0.2273 - d)  # noqa: E731
    up = unit(v3(0, 0.975, 0.222))
    wheel = v3(0, 0.34, -0.53)
    m.tris(metal, turned([(0, 0), (0, 0.024), (0.014, 0.024), (0.018, 0.018)], head(0.668), up, 9), CHROME, 35)         # Gabelkrone
    for s in (-1, 1):
        pipe(m, "paint", [head(0.685) + v3(s * 0.012, 0, 0), head(0.672) + v3(s * 0.034, 0, 0), head(0.55) + v3(s * 0.043, 0, -0.002), (s * 0.046, 0.42, -0.506), wheel + v3(s * 0.047, 0, 0)],
             [0.013, 0.0125, 0.0110, 0.0090, 0.0075], WHITE, 7, 0, True)
        m.tris(metal, turned([(0, 0.0095), (0.007, 0.0095), (0.010, 0)], wheel + v3(s * 0.050, 0, 0), (s, 0, 0), 6), CHROME, 0)
        # Felgenbremse
        pipe(m, "metal", [(s * 0.030, 0.625, -0.490), (s * 0.036, 0.660, -0.492), (s * 0.004, 0.715, -0.468)], 0.0052, DARK, 4, 0, True)
        m.tris(MATS["rubber"], plain_box((s * 0.0225, 0.640, -0.510), (0.010, 0.014, 0.052), rot_x(0.12)), BLACK, 0)
        if guard:
            pipe(m, "metal", [wheel + v3(s * 0.046, 0.01, 0), (s * 0.029, 0.52, -0.832)], 0.0024, STEEL, 3, 0, False)
        # Lenker: nach hinten geschwungen, Griffe wie bisher
        pipe(m, "metal", [(0, 0.952, -0.415), (s * 0.055, 0.958, -0.418), (s * 0.130, 0.982, -0.392), (s * 0.185, 0.978, -0.338), (s * 0.299, 0.967, -0.296)], 0.0105, CHROME, 7, 1, True)
        b, g = v3(s * 0.196, 0.977, -0.334), unit(v3(s * 0.108, -0.010, 0.040))
        m.tris(MATS["rubber"], turned([(0, 0), (0, 0.0190), (0.006, 0.0165), (0.050, 0.0190), (0.098, 0.0165), (0.104, 0.0195), (0.114, 0.0180), (0.114, 0)], b, g, 8), LEATHER, 35)
        pipe(m, "metal", [(s * 0.150, 0.972, -0.372), (s * 0.190, 0.955, -0.398), (s * 0.285, 0.948, -0.364)], [0.007, 0.0055, 0.0055], STEEL, 5, 0, True)
        m.tris(metal, cbox((s * 0.150, 0.980, -0.374), (0.024, 0.026, 0.026), 0.007), DARK, 40)
        pipe(m, "rubber", [(s * 0.150, 0.968, -0.388), (s * 0.085, 0.925, -0.470), (s * 0.010, 0.840, -0.475), (0.0, 0.720, -0.470)], 0.0028, BLACK, 3, 1, False)
    # Vorbau
    m.tris(metal, turned([(0, 0.0125), (0.085, 0.0125), (0.090, 0.016), (0.120, 0.016), (0.124, 0)], head(0.842), up, 9), CHROME, 35)
    pipe(m, "metal", [head(0.945), (0, 0.952, -0.415)], 0.014, CHROME, 8, 0, True)
    m.tris(metal, turned([(-0.020, 0), (-0.020, 0.0185), (0.020, 0.0185), (0.020, 0)], (0, 0.952, -0.415), (1, 0, 0), 9), CHROME, 35)
    # Scheinwerfer an der Gabelkrone
    h, fw = v3(0, 0.742, -0.655) if basket else v3(0, 0.840, -0.420), unit(v3(0, -0.08, -1))
    m.tris(MATS["gloss"], turned([(0, 0), (0.004, 0.020), (0.026, 0.038), (0.050, 0.041)], h, fw, 12), BLACK, 50)
    m.tris(metal, turned([(0.048, 0.043), (0.056, 0.042), (0.055, 0.035)], h, fw, 12), CHROME, 35)
    m.tris(MATS["light_front"], disc_face(h + fw * 0.052, 0.036, fw, 12), (1, 1, 1), 70)
    pipe(m, "metal", [head(0.800), h + v3(0, -0.02, -0.02)], 0.0055, STEEL, 4, 0, False)
    # Klingel
    m.tris(metal, turned([(0, 0.0200), (0.006, 0.0205), (0.014, 0.0165), (0.019, 0.007), (0.020, 0)], (0.115, 0.990, -0.398), (0.05, 1, -0.15), 10), CHROME, 60)
    if guard:
        fender(m, "gloss", guard, (0, 0.34, -0.53), 0.352, 0.029, -8, 118, 10)
    if basket:
        bike_basket(m, basket)


def bike_basket(m, kind):
    """Korb vor dem Lenker, oben offen, unten schmaler; hängt an der Gabel und lenkt mit. Zwei Haken am Lenker, eine Strebe zur Gabelkrone."""
    y0, y1, z0, z1, w = 0.792, 0.990, -0.492, -0.752, 0.170
    def ring(t, grow=0.0):                 # Rechteck in Höhe t (0 unten, 1 oben)
        k = 0.86 + 0.14 * t
        zm, hz = (z0 + z1) / 2, (z0 - z1) / 2 * k + grow
        x = w * k + grow
        y = y0 + (y1 - y0) * t
        return [v3(-x, y, zm - hz), v3(x, y, zm - hz), v3(x, y, zm + hz), v3(-x, y, zm + hz)]
    def closed(material, pts, r, color, sides=4):
        for i in range(4):
            pipe(m, material, [pts[i], pts[(i + 1) % 4]], r, color, sides, 0, True)
    def wall(t0, t1, d, thick, color, material):          # geschlossenes Band rundum, außen und innen
        a0, a1, b0, b1 = ring(t0, d), ring(t1, d), ring(t0, d - thick), ring(t1, d - thick)
        for i in range(4):
            j = (i + 1) % 4
            mid = (a0[i] + a0[j]) / 2 - v3(0, a0[i][1], (z0 + z1) / 2)
            m.tris(MATS[material], facing([[a0[i], a0[j], a1[j]], [a0[i], a1[j], a1[i]]], mid), color, 0)
            m.tris(MATS[material], facing([[b0[i], b0[j], b1[j]], [b0[i], b1[j], b1[i]]], -mid), color, 0)
            m.tris(MATS[material], facing([[a1[i], a1[j], b1[j]], [a1[i], b1[j], b1[i]]], v3(0, 1, 0)), color, 0)
            m.tris(MATS[material], facing([[a0[i], a0[j], b0[j]], [a0[i], b0[j], b0[i]]], v3(0, -1, 0)), color, 0)
    def bottom(color, material):
        q = ring(0.0)
        for y, n in ((0.0, -1), (0.006, 1)):
            r = [p + v3(0, y, 0) for p in q]
            m.tris(MATS[material], facing([[r[0], r[1], r[2]], [r[0], r[2], r[3]]], v3(0, n, 0)), color, 0)
    if kind == "draht":
        wire = (0.50, 0.51, 0.53)
        closed("metal", ring(1.0), 0.0048, wire, 5)
        for t in (0.0, 0.25, 0.5, 0.75):
            closed("metal", ring(t), 0.0022, wire, 3)
        lo, hi = ring(0.0), ring(1.0)
        for i in range(4):
            j = (i + 1) % 4
            n = 9 if i % 2 == 0 else 7
            for k in range(n):
                f = k / n
                pipe(m, "metal", [lo[i] + (lo[j] - lo[i]) * f, hi[i] + (hi[j] - hi[i]) * f], 0.0020, wire, 3, 0, False)
        for k in range(1, 9):
            f = k / 9
            pipe(m, "metal", [lo[0] + (lo[1] - lo[0]) * f, lo[3] + (lo[2] - lo[3]) * f], 0.0020, wire, 3, 0, False)
    elif kind == "weide":
        bottom(tuple(c * 0.7 for c in WICKER), "rubber")
        n = 7
        for k in range(n):                 # Flechtreihen, abwechselnd vor und zurück
            f = 1.0 if k % 2 else 0.80
            wall(k / n, (k + 1) / n, 0.004 if k % 2 else 0.0, 0.010, tuple(c * f for c in WICKER), "rubber")
        closed("rubber", ring(1.0), 0.0095, tuple(c * 1.15 for c in WICKER), 6)
    else:                                  # Kiste des Mietrads: rotes Blech mit Sicke und Rand
        bottom(tuple(c * 0.7 for c in RENT), "gloss")
        wall(0.0, 0.14, 0.003, 0.009, RENT, "gloss")
        wall(0.14, 0.84, 0.0, 0.006, RENT, "gloss")
        wall(0.84, 1.0, 0.005, 0.011, RENT, "gloss")
    for s in (-1, 1):
        pipe(m, "metal", [(s * 0.105, 0.976, -0.400), (s * 0.105, 0.984, -0.470), (s * 0.105, 0.950, z0 + 0.006)], 0.0050, STEEL, 5, 0, True)
        pipe(m, "metal", [(s * 0.030, 0.672, -0.462), (s * 0.075, 0.780, -0.600)], 0.0050, STEEL, 5, 0, True)


def bike_crank(m):
    """Teile in Fahrradkoordinaten; der Aufrufer schiebt sie an die Tretlagerachse. Linkes Pedal hinten, rechtes vorn (wie `FussL`, `FussR`)."""
    c = v3(0, 0.30, 0.06)
    metal = MATS["metal"]
    m.tris(metal, revolve([(-0.082, 0), (-0.082, 0.009), (0.082, 0.009), (0.082, 0)], 7, center=c), STEEL, 40)
    x = 0.0385                             # Kettenblatt mit Armen
    m.tris(metal, revolve([(x - 0.002, 0.062), (x - 0.002, 0.080), (x + 0.002, 0.080), (x + 0.002, 0.062), (x - 0.002, 0.062)], 20, center=c), ALU, 30)
    for k in range(5):
        a = 2 * math.pi * k / 5
        d = v3(0, math.sin(a), math.cos(a))
        t = v3(0, math.cos(a), -math.sin(a)) * 0.006
        q = [c + d * 0.012 - t, c + d * 0.012 + t, c + d * 0.064 + t, c + d * 0.064 - t]
        for s in (-1, 1):
            o = v3(x + s * 0.002, 0, 0)
            m.tris(metal, facing([[q[0] + o, q[1] + o, q[2] + o], [q[0] + o, q[2] + o, q[3] + o]], v3(s, 0, 0)), ALU, 0)
    for s in (-1, 1):
        z = -s * 0.17                      # links (−X) hinten (+Z), rechts vorn
        p = c + v3(s * 0.066, 0, 0)
        ring = lambda zz, hy, hx, dx=0.0: [p + v3(dx * s + a * hx, b * hy, zz) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]  # noqa: E731, B023
        sg = math.copysign(1, z)
        m.tris(metal, loft([ring(-sg * 0.016, 0.012, 0.007), ring(sg * 0.02, 0.0135, 0.0075), ring(z * 0.55, 0.0095, 0.0065, 0.004), ring(z + sg * 0.012, 0.0105, 0.0065, 0.008)]), CHROME, 35)
        q = c + v3(s * 0.123, 0, z)
        m.tris(metal, turned([(-0.052, 0.0045), (0.040, 0.0045)], q, (1, 0, 0), 5), STEEL, 60)
        for dz in (-0.040, 0.040):         # Pedalkörper: zwei Gummiblöcke, zwei Bügel
            m.tris(MATS["plastic"], cbox(q + v3(0, 0, dz * 0.80), (0.078, 0.021, 0.026), 0.006), BLACK, 40)
            m.tris(MATS["gloss"], plain_box(q + v3(0, 0, dz * 1.16), (0.050, 0.009, 0.004)), (0.90, 0.42, 0.05), 0)
        for dx in (-0.041, 0.041):
            m.tris(metal, plain_box(q + v3(dx, 0, 0), (0.004, 0.018, 0.092)), STEEL, 0)


# ====================================================================================================== E-Roller
def scooter_wheel(m, rear):
    tyre(m, 0.11, 0.052, 0.066, 20, 1.0, 7)
    rim_band(m, 0.066, 0.046, 0.012, ALU, 20)
    for s in (-1, 1):                      # Radscheibe mit fünf Aussparungen und Nabe
        m.tris(MATS["metal"], revolve([(0.010, 0.056), (0.013, 0.040), (0.017, 0.022), (0.022, 0.018), (0.022, 0)], 15, side=s), DARK if rear else ALU, 40)
        for k in range(5):
            a = 2 * math.pi * k / 5
            c = v3(s * 0.0142, math.sin(a) * 0.043, math.cos(a) * 0.043)
            m.tris(MATS["plastic"], disc_face(c, 0.0068, (s, 0, 0), 5), BLACK, 0)
    m.tris(MATS["metal"], revolve([(-0.048, 0), (-0.048, 0.008), (0.048, 0.008), (0.048, 0)], 6), STEEL, 25)
    if rear:
        brake_disc(m, -0.030, 0.030, 0.050, 14, 0, CHROME, 0.012, -1)


def scooter_frame(m):
    paint, plastic, metal = MATS["paint"], MATS["plastic"], MATS["metal"]
    # Trittbrett mit Akku darin, vorn zum Lenkkopf hochgezogen
    deck = [(0.350, 0.052, 0.112, 0.150), (0.300, 0.072, 0.106, 0.156), (0.05, 0.078, 0.105, 0.156), (-0.200, 0.072, 0.107, 0.156), (-0.290, 0.050, 0.112, 0.160), (-0.345, 0.032, 0.125, 0.185), (-0.375, 0.026, 0.150, 0.225)]
    m.tris(paint, skin(deck, 16, 5.0), WHITE, 45)
    m.tris(MATS["rubber"], slab([(0.310, 0.1565), (-0.235, 0.1565), (-0.235, 0.1600), (0.310, 0.1600)], -0.064, 0.064, 0), BLACK, 0)
    for k in range(9):                     # Rillen der Gummimatte
        m.tris(MATS["rubber"], plain_box((0, 0.1604, -0.205 + k * 0.061), (0.112, 0.0016, 0.012)), (0.065, 0.065, 0.07), 0)
    for s in (-1, 1):                      # Zierlinie und Schrauben, Schwinge hinten
        m.tris(plastic, plain_box((s * 0.0785, 0.131, 0.02), (0.002, 0.010, 0.380)), DARK, 0)
        t = slab([(0.300, 0.112), (0.300, 0.148), (0.400, 0.140), (0.465, 0.128), (0.470, 0.096), (0.430, 0.090), (0.380, 0.100)], 0.040, 0.050, 0.003)
        m.tris(paint, t if s > 0 else mirrored(t), WHITE, 32)
        m.tris(metal, turned([(0, 0.010), (0.006, 0.010), (0.008, 0)], (s * 0.050, 0.110, 0.450), (s, 0, 0), 6), CHROME, 0)
        m.tris(MATS["gloss"], plain_box((s * 0.0790, 0.131, 0.255), (0.002, 0.016, 0.050)), (0.90, 0.42, 0.05), 0)
    m.tris(metal, turned([(-0.052, 0), (-0.052, 0.029), (-0.044, 0.026), (0.044, 0.026), (0.052, 0.029), (0.052, 0)], (0, 0.205, -0.388), v3(0, 0.9, 0.04), 10), DARK, 40)       # Lenkkopf
    # Schutzbleche, Rücklicht, Ständer, Bremskabel
    fender(m, "plastic", BLACK, (0, 0.11, 0.45), 0.126, 0.034, 45, 165, 9)
    m.tris(MATS["light_rear"], cbox((0, 0.190, 0.548), (0.056, 0.022, 0.012), 0.006, None, 2), RED, 40)
    m.tris(plastic, plain_box((0, 0.165, 0.560), (0.066, 0.044, 0.004), rot_x(-0.35)), (0.80, 0.81, 0.80), 0)         # Versicherungskennzeichen
    m.tris(plastic, plain_box((0, 0.164, 0.5625), (0.044, 0.018, 0.003), rot_x(-0.35)), BLACK, 0)
    pipe(m, "metal", [(-0.060, 0.104, 0.17), (-0.085, 0.080, 0.22), (-0.088, 0.078, 0.33)], [0.0085, 0.0070, 0.0085], STEEL, 6)


def scooter_fork(m):
    paint, plastic, metal = MATS["paint"], MATS["plastic"], MATS["metal"]
    axis = unit(v3(0, 0.9, 0.04))
    at = lambda y, x=0.0, d=0.0: v3(x, y, -0.4 + (y - 0.14) * 0.0444 - d)  # noqa: E731
    wheel = v3(0, 0.11, -0.46)
    for s in (-1, 1):                      # Gabelholme
        t = slab([(-0.480, 0.098), (-0.440, 0.098), (-0.395, 0.225), (-0.415, 0.252), (-0.445, 0.232)], 0.036, 0.046, 0.003)
        m.tris(paint, t if s > 0 else mirrored(t), WHITE, 32)
        m.tris(metal, turned([(0, 0.010), (0.006, 0.010), (0.008, 0)], wheel + v3(s * 0.046, 0, 0), (s, 0, 0), 6), CHROME, 0)
    m.tris(paint, cbox((0, 0.247, -0.415), (0.092, 0.026, 0.044), 0.008), WHITE, 40)
    fender(m, "plastic", BLACK, (0, 0.11, -0.46), 0.126, 0.032, 20, 130, 8)
    # Lenkstange mit Klappgelenk
    m.tris(paint, turned([(0, 0), (0, 0.024), (0.030, 0.0215), (0.690, 0.0190), (0.700, 0.0165), (0.795, 0.0165)], at(0.262), axis, 12), WHITE, 40)
    m.tris(metal, turned([(0, 0), (0, 0.030), (0.050, 0.030), (0.056, 0.022)], at(0.268), axis, 10), DARK, 35)
    m.tris(metal, cbox(at(0.300, 0, -0.034), (0.022, 0.060, 0.016), 0.006), STEEL, 40)
    for y in (0.560, 0.640):               # Reflexstreifen und Zierring
        m.tris(plastic, turned([(0, 0.0212), (0.010, 0.0212)], at(y), axis, 12), DARK, 60)
    # Lenker, Griffe (Mitte bei x ±0.23, y 1.05), Bremshebel, Daumengas
    c = v3(0, 1.050, -0.360)
    pipe(m, "metal", [c + v3(-0.268, 0, 0), c + v3(0.268, 0, 0)], 0.0120, DARK, 8, 0, True)
    m.tris(metal, turned([(-0.030, 0), (-0.030, 0.024), (0.030, 0.024), (0.030, 0)], c, (1, 0, 0), 10), DARK, 35)
    for s in (-1, 1):
        m.tris(MATS["rubber"], turned([(0, 0.013), (0, 0.0205), (0.008, 0.0180), (0.060, 0.0195), (0.100, 0.0180), (0.106, 0.0210), (0.116, 0.0190), (0.116, 0)], c + v3(s * 0.155, 0, 0), (s, 0, 0), 8), BLACK, 35)
        m.tris(MATS["gloss"], turned([(0, 0.0125), (0.008, 0.0125), (0.010, 0)], c + v3(s * 0.270, 0, 0), (s, 0, 0), 8), (0.95, 0.40, 0.03), 40)       # Blinker am Lenkerende
    pipe(m, "metal", [c + v3(-0.120, -0.002, -0.014), c + v3(-0.150, -0.010, -0.048), c + v3(-0.245, -0.016, -0.040)], [0.007, 0.0055, 0.0055], STEEL, 5, 0, True)
    m.tris(plastic, cbox(c + v3(-0.118, 0, -0.004), (0.026, 0.032, 0.036), 0.009), BLACK, 40)
    m.tris(plastic, cbox(c + v3(0.118, 0, -0.002), (0.030, 0.034, 0.036), 0.009), BLACK, 40)
    m.tris(MATS["gloss"], plain_box(c + v3(0.140, -0.016, 0.020), (0.018, 0.008, 0.026), rot_x(0.4)), (0.10, 0.42, 0.20), 0)
    # Anzeige
    rt = rot_x(math.radians(30))
    d = v3(0, 1.076, -0.368)
    m.tris(plastic, cbox(d, (0.118, 0.022, 0.066), 0.012, rt, 1), BLACK, 40)
    m.tris(MATS["gloss"], plain_box(d + rt @ v3(0, 0.0118, 0), (0.098, 0.002, 0.048), rt), (0.012, 0.018, 0.026), 0)
    for x, z, w, h in ((-0.012, 0, 0.036, 0.022), (0.030, -0.008, 0.014, 0.006), (0.030, 0.008, 0.014, 0.006)):
        q = [d + rt @ v3(x + sx * w / 2, 0.0136, z + sz * h / 2) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        m.tris(MATS["light_front"], facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], v3(0, 1, 0)), (0.35, 0.55, 0.62), 0)
    # Scheinwerfer
    h, fw = at(0.960, 0, 0.012), unit(v3(0, -0.10, -1))
    m.tris(MATS["gloss"], turned([(0, 0), (0, 0.028), (0.020, 0.036), (0.038, 0.037)], h, fw, 12), BLACK, 50)
    m.tris(metal, turned([(0.036, 0.039), (0.044, 0.038), (0.043, 0.032)], h, fw, 12), CHROME, 35)
    m.tris(MATS["light_front"], disc_face(h + fw * 0.040, 0.033, fw, 12), (1, 1, 1), 70)
    pipe(m, "rubber", [c + v3(-0.100, -0.012, -0.010), at(0.93, -0.05, 0.045), at(0.70, -0.022, 0.020), at(0.34, -0.022, 0.020), (-0.030, 0.215, -0.370)], 0.0034, BLACK, 3, 1, False)


def build(name, parts, wheels, pivot, crank=None):
    root = Node(name)
    count = {}
    for node, fn, at in parts:
        mesh = Mesh()
        fn(mesh)
        count[node] = mesh.count()
        root.add(Node(node, (shifted(mesh, at) if at is not None else mesh).primitives(), translation=None if at is None else tuple(at)))
    order = {"Frame": 0, "WheelF": 1, "WheelR": 2, "Fork": 3, "Crank": 4}
    for node, fn, at in wheels:
        mesh = Mesh()
        fn(mesh)
        count[node] = mesh.count()
        root.add(Node(node, mesh.primitives(), translation=tuple(at)))
    root.children.sort(key=lambda n: order[n.name])
    print(f"  {name}: {count}, zusammen {sum(count.values())} Dreiecke")
    return root


def main():
    folder = OUT
    for a in sys.argv[1:]:
        if a.startswith("--ziel="):
            folder = Path(a[7:])
    bike = build("bike", [("Frame", bike_frame, None), ("Fork", bike_fork, v3(0, 0.64, -0.45)), ("Crank", bike_crank, v3(0, 0.30, 0.06))],
                 [("WheelF", lambda m: bike_wheel(m, False), (0, 0.34, -0.53)), ("WheelR", lambda m: bike_wheel(m, True), (0, 0.34, 0.53))], None)
    scooter = build("escooter", [("Frame", scooter_frame, None), ("Fork", scooter_fork, v3(0, 0.14, -0.40))],
                    [("WheelF", lambda m: scooter_wheel(m, False), (0, 0.11, -0.46)), ("WheelR", lambda m: scooter_wheel(m, True), (0, 0.11, 0.45))], None)
    looks = []
    for name, frame, fork in (("korb", {}, {"basket": "draht"}), ("weide", {}, {"basket": "weide"}),
                              ("miet", {"guard": RENT, "saddle_color": BLACK}, {"guard": RENT, "basket": "kiste"}), ("sport", {"guard": None, "rack": False}, {"guard": None})):
        looks.append(build("bike_" + name, [("Frame", lambda m, a=frame: bike_frame(m, **a), None), ("Fork", lambda m, a=fork: bike_fork(m, **a), v3(0, 0.64, -0.45))], [], None))
    size = Writer().write(folder / "two_wheelers.glb", [bike, scooter] + looks)
    print(f"  two_wheelers.glb: {size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
