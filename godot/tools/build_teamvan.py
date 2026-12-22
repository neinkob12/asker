#!/usr/bin/env python3
"""Baut den Mannschaftswagen der Polizei (assets/vehicles/mannschaftswagen.glb) und seine Schiebetür
(assets/vehicles/mannschaftswagen_tuer.glb) aus Grundformen, ohne Blender (Auftrag 56, Vorbild tools/build_firetruck.py).

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_teamvan.py

Ein hoher Kastenwagen mit kurzer Schnauze, schräger Scheibe, Fenstern ringsum, blauem Band und Hecktüren. Die Karosserie ist eine Haut
aus Spanten entlang der Fahrzeugachse (`TOP`, `half_width`), in die die Radkästen eingeschnitten sind. Maße: 6,0 m lang, 2,0 m breit,
2,6 m hoch. Vorn ist -Z, y zeigt nach oben. Knoten und Materialnamen wie bei den anderen Fahrzeugen (`CarModels`). Die Schiebetür
sitzt rechts (+X): Knoten "Opening" (dunkler Einstieg) und "Door" (Türblatt), `TrafficEmergency` schiebt das Blatt nach hinten.
Schrift und Lichtbalken kommen ebenfalls von dort; das Modell trägt kein Wappen und kein Kennzeichen.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import build_firetruck as ft  # noqa: E402
from build_firetruck import box, quad_facing, tri_facing  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402
from meshkit import Soup  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets/vehicles"

M = dict(ft.M)
M["paint"] = Material("paint", (0.86, 0.89, 0.95, 1.0), metallic=0.3, roughness=0.32)
M["stripe"] = Material("stripe", (0.06, 0.16, 0.55, 1.0), metallic=0.1, roughness=0.4)
M["door"] = Material("door", (0.86, 0.89, 0.95, 1.0), metallic=0.3, roughness=0.32)
M["inside"] = Material("inside", (0.03, 0.03, 0.035, 1.0), metallic=0.0, roughness=0.95)
M["seat"] = Material("seat", (0.11, 0.13, 0.2, 1.0), metallic=0.0, roughness=0.9)

RADIUS = 0.37
WHEEL_W = 0.25
WHEEL_X = 0.88
FRONT, REAR = -2.02, 1.85
WHEELS = {"fl": (-WHEEL_X, FRONT), "fr": (WHEEL_X, FRONT), "rl": (-WHEEL_X, REAR), "rr": (WHEEL_X, REAR)}
ARCH = 0.47
SILL = 0.34
BELT = 1.38
# Oberkante der Haut entlang der Achse: Schnauze, Haube, Scheibe, Dach, Heck
TOP = [(-3.0, 0.98), (-2.9, 1.14), (-2.3, 1.34), (-1.5, 2.36), (-1.28, 2.5), (-0.9, 2.56), (2.6, 2.56), (2.9, 2.5), (2.98, 2.36)]
W0, W2 = 1.0, 0.87


def top_at(z):
    return float(np.interp(z, [p[0] for p in TOP], [p[1] for p in TOP]))


def half_width(z, y):
    """Halbe Breite: unten gerade, über der Gürtellinie nach innen geneigt, die Schnauze läuft zu."""
    w = W0 if y <= BELT else W0 + (W2 - W0) * (y - BELT) / (2.36 - BELT)
    nose = float(np.interp(z, [-3.0, -2.86, -2.4], [0.84, 0.95, 1.0]))
    tail = float(np.interp(z, [2.85, 2.98], [1.0, 0.965]))
    return w * nose * tail


def bottom_at(z):
    y = SILL
    for c in (FRONT, REAR):
        d = abs(z - c)
        if d < ARCH:
            y = max(y, RADIUS + math.sqrt(ARCH * ARCH - d * d))
    return y


def stations(detail):
    zs = {p[0] for p in TOP}
    n = 9 if detail else 5
    for c in (FRONT, REAR):
        for k in range(n + 1):
            zs.add(round(c + ARCH * -math.cos(math.pi * k / n), 4))
    return sorted(zs)


def column(z):
    top = top_at(z)
    y0 = bottom_at(z)
    y1 = max(y0, min(BELT, top - 0.14))
    y2 = max(y1, min(2.36, top - 0.07))
    pts = [(half_width(z, y0), y0), (half_width(z, y1), y1), (half_width(z, y2), y2), (half_width(z, y2) - 0.13, top), (0.0, top + 0.02)]
    return pts


def skin(s, detail):
    zs = stations(detail)
    for za, zb in zip(zs, zs[1:]):
        a, b = column(za), column(zb)
        for k in range(4):
            for side in (-1, 1):
                p = [(side * a[k][0], a[k][1], za), (side * b[k][0], b[k][1], zb), (side * b[k + 1][0], b[k + 1][1], zb), (side * a[k + 1][0], a[k + 1][1], za)]
                area = np.linalg.norm(np.cross(np.subtract(p[2], p[0]), np.subtract(p[3], p[1])))
                if area < 1e-5:
                    continue
                want = (side, 0.2, 0) if k < 2 else (side * 0.4, 1, 0)
                quad_facing(s, M["paint"], *p, want)
    for z, d in ((zs[0], -1), (zs[-1], 1)):
        c = column(z)
        ring = [(x, y, z) for x, y in c] + [(-x, y, z) for x, y in reversed(c[:-1])]
        for k in range(1, len(ring) - 1):
            tri_facing(s, M["paint"], ring[0], ring[k], ring[k + 1], (0, 0, d))


def side_panel(s, mat, side, z0, z1, y0, y1, off, z0b=None, z1b=None):
    """Viereck auf der Flanke (folgt der Neigung), `z0b`/`z1b`: Lage der Oberkante, falls schräg."""
    z0b = z0 if z0b is None else z0b
    z1b = z1 if z1b is None else z1b
    p = [(side * (half_width(z0, y0) + off), y0, z0), (side * (half_width(z1, y0) + off), y0, z1),
         (side * (half_width(z1b, y1) + off), y1, z1b), (side * (half_width(z0b, y1) + off), y1, z0b)]
    quad_facing(s, mat, *p, (side, 0.1, 0))


def band(s, mat, side, z0, z1, y0, y1, off):
    """Band auf der Flanke, an den Spanten geteilt."""
    cuts = sorted({z0, z1} | {z for z in stations(False) if z0 < z < z1})
    for a, b in zip(cuts, cuts[1:]):
        lo_a, lo_b = max(y0, bottom_at(a) + 0.0), max(y0, bottom_at(b) + 0.0)
        p = [(side * (half_width(a, lo_a) + off), lo_a, a), (side * (half_width(b, lo_b) + off), lo_b, b),
             (side * (half_width(b, y1) + off), y1, b), (side * (half_width(a, y1) + off), y1, a)]
        quad_facing(s, mat, *p, (side, 0.05, 0))


DOOR = (-0.86, 0.34)       # Schiebetür rechts, von vorn nach hinten
WIN = (1.5, 2.2)


def wheel(s, detail=True):
    n = 18 if detail else 9
    ft.cylinder_x(s, M["rubber"], 0, 0, 0, RADIUS, WHEEL_W / 2, n)
    for sign in (-1, 1):
        ft.cylinder_x(s, M["metal"], sign * (WHEEL_W / 2 + 0.008), 0, 0, RADIUS * 0.64, 0.01, n)
        if detail:
            ft.cylinder_x(s, M["plastic"], sign * (WHEEL_W / 2 + 0.02), 0, 0, RADIUS * 0.24, 0.012, 8)
            for k in range(5):
                a = math.tau * k / 5
                box(s, M["plastic"], sign * (WHEEL_W / 2 + 0.019), math.sin(a) * RADIUS * 0.43, math.cos(a) * RADIUS * 0.43, 0.006, 0.055, 0.055)


def body(detail=True):
    s = Soup()
    skin(s, detail)
    # Unterboden und dunkle Radkästen
    box(s, M["plastic"], 0, 0.42, 0, 1.6, 0.2, 5.7)
    for c in (FRONT, REAR):
        box(s, M["inside"], 0, 0.62, c, 1.72, 0.5, ARCH * 2 + 0.04)
    # Stoßstangen, Schweller
    box(s, M["plastic"], 0, 0.46, -2.98, 1.72, 0.24, 0.18)
    box(s, M["plastic"], 0, 0.46, 2.99, 1.88, 0.22, 0.14)
    for side in (-1, 1):
        box(s, M["plastic"], side * 0.985, 0.37, (FRONT + REAR) / 2, 0.07, 0.11, REAR - FRONT - 2 * ARCH)
        if detail:                                                       # Radlaufleisten
            for c in (FRONT, REAR):
                for k in range(8):
                    a0, a1 = math.pi * k / 8, math.pi * (k + 1) / 8
                    q = lambda a, r: (side * (half_width(c, 0.6) * (0.985 if c == FRONT else 1.0) + 0.018), RADIUS + math.sin(a) * r, c - math.cos(a) * r)  # noqa: E731,B023
                    quad_facing(s, M["plastic"], q(a0, ARCH - 0.01), q(a1, ARCH - 0.01), q(a1, ARCH + 0.05), q(a0, ARCH + 0.05), (side, 0, 0))
    # Front: Grill, Scheinwerfer
    box(s, M["plastic"], 0, 0.76, -3.004, 0.92, 0.2, 0.03)
    if detail:
        for k in range(3):
            box(s, M["metal"], 0, 0.7 + k * 0.06, -3.022, 0.88, 0.012, 0.01)
    for side in (-1, 1):
        box(s, M["light_front"], side * 0.66, 0.8, -2.985, 0.3, 0.17, 0.06)
        side_panel(s, M["light_front"], side, -2.93, -2.72, 0.74, 0.88, 0.012)
    # Frontscheibe (auf der schrägen Fläche zwischen Haube und Dach)
    n = np.array([0.0, 0.8, -1.02])
    n /= np.linalg.norm(n)

    def ws(x, z):
        return np.array([x, top_at(z) + 0.02 * (1 - abs(x) / 0.9), z]) + n * 0.014
    quad_facing(s, M["glass"], ws(-0.82, -2.22), ws(0.82, -2.22), ws(0.72, -1.56), ws(-0.72, -1.56), n)
    # Wischer
    for x in (-0.3, 0.35):
        a, b = ws(x, -2.2) + n * 0.012, ws(x + 0.34, -2.05) + n * 0.012
        quad_facing(s, M["plastic"], a, a + (0, 0.02, 0.02), b + (0, 0.02, 0.02), b, n)
    # blaues Band rundum, darunter eine feine Linie
    for side in (-1, 1):
        band(s, M["stripe"], side, -2.86, 2.96, 0.98, 1.29, 0.008)
        band(s, M["stripe"], side, -1.5, 1.34, 0.86, 0.9, 0.008)
    quad_facing(s, M["stripe"], (-0.95, 0.98, 2.988), (0.95, 0.98, 2.988), (0.95, 1.29, 2.988), (-0.95, 1.29, 2.988), (0, 0, 1))
    # Fenster
    for side in (-1, 1):
        y0, y1 = WIN
        side_panel(s, M["glass"], side, -1.93, -1.02, 1.46, y1, 0.012, -1.42, -1.02)
        if side < 0:
            side_panel(s, M["glass"], side, DOOR[0] + 0.1, DOOR[1] - 0.1, y0, y1, 0.012)
        side_panel(s, M["glass"], side, 0.5, 1.52, y0, y1, 0.012)
        side_panel(s, M["glass"], side, 1.68, 2.7, y0, y1, 0.012)
        # Fugen: Fahrertür, (links) feste Tür; Griffe
        seams = [-0.96, -1.98] + ([DOOR[0], DOOR[1]] if side < 0 else [])
        for z in seams:
            side_panel(s, M["plastic"], side, z - 0.008, z + 0.008, max(0.5, bottom_at(z)), 1.38 if z < -1.9 else 2.28, 0.011)
        box(s, M["plastic"], side * 1.025, 1.36, -1.12, 0.03, 0.035, 0.16)
        # Spiegel
        box(s, M["plastic"], side * 1.06, 1.62, -1.86, 0.2, 0.3, 0.1)
        box(s, M["glass"], side * 1.06, 1.62, -1.805, 0.15, 0.24, 0.012)
        # Rückleuchten hochkant an den Ecken
        box(s, M["light_rear"], side * 0.88, 1.52, 2.985, 0.11, 0.42, 0.03)
    # Schiene der Schiebetür
    side_panel(s, M["plastic"], 1, DOOR[1] + 0.05, 1.6, 1.4, 1.43, 0.012)
    # Hecktüren: Fuge, Scheiben, Griff
    zr = 2.988
    quad_facing(s, M["plastic"], (-0.008, 0.6, zr + 0.002), (0.008, 0.6, zr + 0.002), (0.008, 2.3, zr + 0.002), (-0.008, 2.3, zr + 0.002), (0, 0, 1))
    for side in (-1, 1):
        quad_facing(s, M["glass"], (side * 0.08, 1.5, zr), (side * 0.72, 1.5, zr), (side * 0.68, 2.2, zr), (side * 0.08, 2.2, zr), (0, 0, 1))
    box(s, M["plastic"], 0.12, 1.38, zr + 0.015, 0.16, 0.04, 0.03)
    # Dach: Lüfter und Sicken
    if detail:
        box(s, M["plastic"], 0, 2.6, 1.5, 0.5, 0.05, 0.6)
        for x in (-0.45, 0.45):
            box(s, M["paint"], x, 2.57, 0.9, 0.05, 0.03, 3.0)
    return s


def door_parts():
    """Einstieg (dunkel, mit Bank) und Türblatt, beide in Wagenkoordinaten in geschlossener Lage."""
    side = 1
    z0, z1 = DOOR
    o = Soup()
    lo = SILL + 0.12
    side_panel(o, M["inside"], side, z0 + 0.03, z1 - 0.03, lo, BELT, 0.012)
    side_panel(o, M["inside"], side, z0 + 0.03, z1 - 0.03, BELT, 2.26, 0.012)
    side_panel(o, M["seat"], side, z0 + 0.45, z1 - 0.1, 0.86, 1.02, 0.014)       # Sitzfläche
    side_panel(o, M["seat"], side, z0 + 0.78, z1 - 0.1, 1.02, BELT, 0.014)       # Lehne
    side_panel(o, M["seat"], side, z0 + 0.78, z1 - 0.1, BELT, 1.62, 0.014)
    side_panel(o, M["metal"], side, z0 + 0.05, z1 - 0.05, lo, lo + 0.04, 0.02)   # Trittkante
    d = Soup()
    off = 0.02
    for y0, y1 in ((lo, 0.98), (1.29, BELT), (BELT, WIN[0]), (WIN[1], 2.28)):
        side_panel(d, M["door"], side, z0, z1, y0, y1, off)
    side_panel(d, M["stripe"], side, z0, z1, 0.98, 1.29, off)
    side_panel(d, M["door"], side, z0, z0 + 0.1, WIN[0], WIN[1], off)
    side_panel(d, M["door"], side, z1 - 0.1, z1, WIN[0], WIN[1], off)
    side_panel(d, M["glass"], side, z0 + 0.1, z1 - 0.1, WIN[0], WIN[1], off - 0.003)
    for z in (z0, z1):
        side_panel(d, M["plastic"], side, z - 0.012, z + 0.006, lo, BELT, off + 0.002)
        side_panel(d, M["plastic"], side, z - 0.012, z + 0.006, BELT, 2.28, off + 0.002)
    box(d, M["plastic"], 1.05, 1.36, z0 + 0.16, 0.03, 0.035, 0.18)
    return o, d


def main():
    near, far = body(True), body(False)
    for x, z in WHEELS.values():
        w = Soup()
        wheel(w, False)
        for prim in w.primitives():
            slot = far._slot(prim.material)
            count = len(prim.position)
            slot["pos"].append(prim.position + np.array([x, RADIUS, z], np.float32))
            slot["nrm"].append(prim.normal)
            slot["col"].append(np.ones((count, 3), np.float32))
            slot["uv"].append(None)
            slot["idx"].append(prim.index + slot["base"])
            slot["base"] += count
    root = Node("mannschaftswagen")
    root.add(Node("Body", near.primitives()))
    root.add(Node("Far", far.primitives()))
    for name, (x, z) in WHEELS.items():
        w = Soup()
        wheel(w, True)
        root.add(Node("Wheel_" + name, w.primitives(), translation=(x, RADIUS, z)))
    size = Writer().write(OUT / "mannschaftswagen.glb", [root])
    o, d = door_parts()
    droot = Node("mannschaftswagen_tuer")
    droot.add(Node("Opening", o.primitives()))
    droot.add(Node("Door", d.primitives()))
    Writer().write(OUT / "mannschaftswagen_tuer.glb", [droot])
    tris = sum(len(p.index) // 3 for p in near.primitives())
    print(f"mannschaftswagen.glb: {size / 1024:.0f} KB, {tris} Dreiecke (nah)")


if __name__ == "__main__":
    main()
