#!/usr/bin/env python3
"""Baut das Löschfahrzeug (assets/vehicles/firetruck.glb) aus Grundformen, ohne Blender.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_firetruck.py

Warum ein eigenes Modell: Der Feuerwehrwagen war ein roter Kastenwagen und wirkte klobig. Dieses Modell hat ein hohes
Fahrerhaus mit schräger Frontscheibe, einen schlankeren Aufbau mit Rollläden an den Seiten, Radkästen, eine Dachleiter und
Dachkästen. Maße: 7,5 m lang, 2,5 m breit, 3,0 m hoch (Fahrerhaus). Vorn ist -Z (Konvention von Godot), y zeigt nach oben.

Knoten im GLB wie bei den anderen Fahrzeugen: "Body" (Karosserie), "Far" (grobe Stufe mit eingebackenen Rädern) und
"Wheel_fl/fr/rl/rr" (Räder mit Lage). Materialien tragen die Namen, nach denen `CarModels` sie behandelt (paint, glass,
rubber, light_front, light_rear). Erfundene Aufschrift kommt vom Verkehrssystem (`TrafficEmergency`), nicht aus dem Modell.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from glb import Material, Node, Writer  # noqa: E402
from meshkit import Soup  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets/vehicles/firetruck.glb"

WHITE = (1.0, 1.0, 1.0)
M = {
    "paint": Material("paint", (0.72, 0.1, 0.08, 1.0), metallic=0.35, roughness=0.32),
    "rubber": Material("rubber", (0.05, 0.05, 0.055, 1.0), metallic=0.0, roughness=0.92),
    "metal": Material("metal", (0.64, 0.66, 0.68, 1.0), metallic=0.85, roughness=0.4),
    "shutter": Material("shutter", (0.74, 0.76, 0.78, 1.0), metallic=0.6, roughness=0.45),
    "plastic": Material("plastic", (0.07, 0.075, 0.08, 1.0), metallic=0.0, roughness=0.55),
    "glass": Material("glass", (0.045, 0.06, 0.075, 1.0), metallic=0.0, roughness=0.06),
    "marking": Material("marking", (0.93, 0.93, 0.9, 1.0), metallic=0.0, roughness=0.5),
    "light_front": Material("light_front", (1, 1, 1, 1.0), metallic=0.0, roughness=0.2, emissive=(1.0, 0.95, 0.8)),
    "light_rear": Material("light_rear", (1, 1, 1, 1.0), metallic=0.0, roughness=0.3, emissive=(1.0, 0.1, 0.05)),
}

# --- Maße ---
HW = 1.25            # halbe Breite
FRONT_Z = -3.6       # Front des Fahrerhauses
CAB_BACK = -1.6      # Rückwand des Fahrerhauses = Beginn des Aufbaus
BODY_END = 3.72
CAB_FLOOR = 1.08
CAB_ROOF = 2.98
BODY_TOP = 2.7
RADIUS = 0.5
WHEEL_W = 0.42
WHEEL_X = 1.0
WHEELS = {"fl": (-WHEEL_X, -2.45), "fr": (WHEEL_X, -2.45), "rl": (-WHEEL_X, 1.6), "rr": (WHEEL_X, 1.6)}


def tri_facing(soup, mat, a, b, c, want):
    a, b, c = (np.asarray(v, np.float32) for v in (a, b, c))
    n = np.cross(b - a, c - a)
    if float(np.dot(n, np.asarray(want, np.float32))) < 0:
        b, c = c, b
    soup.tri_list(mat, [[a, b, c]], WHITE)


def quad_facing(soup, mat, a, b, c, d, want):
    a, b, c, d = (np.asarray(v, np.float32) for v in (a, b, c, d))
    n = np.cross(b - a, c - a)
    if float(np.dot(n, np.asarray(want, np.float32))) < 0:
        a, b, c, d = d, c, b, a
    soup.quad(mat, a, b, c, d, color=WHITE)


def box(soup, mat, cx, cy, cz, w, h, l):
    """Quader: Mitte, Breite (x), Höhe (y), Länge (z)."""
    soup.box(mat, (cx, cy, cz), (w, h, l), color=WHITE)


def extrude_x(soup, mat, profile, x0, x1):
    """Gerade Säule entlang x über einem konvexen Seitenprofil [(z, y), ...]."""
    cz = sum(p[0] for p in profile) / len(profile)
    cy = sum(p[1] for p in profile) / len(profile)
    n = len(profile)
    for i in range(n):
        (za, ya), (zb, yb) = profile[i], profile[(i + 1) % n]
        out = np.array([0.0, (yb - ya) * 0 + (za - zb) * 0, 0.0])
        mid = ((za + zb) / 2 - cz, (ya + yb) / 2 - cy)
        want = (0.0, mid[1], mid[0])
        quad_facing(soup, mat, (x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb), want)
    for k in range(1, n - 1):
        tri_facing(soup, mat, (x1, profile[0][1], profile[0][0]), (x1, profile[k][1], profile[k][0]),
                   (x1, profile[k + 1][1], profile[k + 1][0]), (1, 0, 0))
        tri_facing(soup, mat, (x0, profile[0][1], profile[0][0]), (x0, profile[k][1], profile[k][0]),
                   (x0, profile[k + 1][1], profile[k + 1][0]), (-1, 0, 0))


def cylinder_x(soup, mat, cx, cy, cz, radius, half_w, sides):
    """Zylinder, Achse entlang x."""
    ring = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
    for k in range(sides):
        (c0, s0), (c1, s1) = ring[k], ring[(k + 1) % sides]
        p = lambda x, c, s: (cx + x, cy + s * radius, cz + c * radius)  # noqa: E731
        want = (0.0, (s0 + s1) / 2, (c0 + c1) / 2)
        quad_facing(soup, mat, p(-half_w, c0, s0), p(half_w, c0, s0), p(half_w, c1, s1), p(-half_w, c1, s1), want)
    for sign in (-1, 1):
        for k in range(1, sides - 1):
            pts = [ring[0], ring[k], ring[k + 1]]
            tri_facing(soup, mat, *[(cx + sign * half_w, cy + s * radius, cz + c * radius) for c, s in pts], (sign, 0, 0))


def wheel_mesh(soup, detail=True):
    """Ein Rad um den Ursprung (Reifen, Felge, Radmutterkranz); `detail` False = weniger Ecken für die ferne Stufe."""
    sides = 18 if detail else 10
    cylinder_x(soup, M["rubber"], 0, 0, 0, RADIUS, WHEEL_W / 2, sides)
    for sign in (-1, 1):
        cylinder_x(soup, M["metal"], sign * (WHEEL_W / 2 + 0.012), 0, 0, RADIUS * 0.62, 0.012, sides)
        if detail:
            cylinder_x(soup, M["plastic"], sign * (WHEEL_W / 2 + 0.026), 0, 0, RADIUS * 0.22, 0.014, 8)


def build_body(detail=True):
    s = Soup()
    paint = M["paint"]

    # Fahrwerk: Rahmen zwischen den Rädern, damit unter dem Aufbau nichts hohl wirkt
    box(s, M["plastic"], 0, 0.7, -0.4, 1.7, 0.36, 7.0)
    # Stoßstange vorn, Rammschutz hinten
    box(s, M["plastic"], 0, 0.62, -3.66, 2.5, 0.42, 0.34)
    box(s, M["marking"], 0, 0.62, -3.835, 1.5, 0.1, 0.012)  # Streifen auf der Stoßstange (flach, kein Schild)
    box(s, M["plastic"], 0, 0.55, 3.9, 2.4, 0.3, 0.4)

    # Fahrerhaus: konvexes Seitenprofil (z, y), vorn schräg zur Scheibe, dann Dach
    cab = [(FRONT_Z, CAB_FLOOR), (FRONT_Z, 1.85), (-3.3, 2.82), (-3.2, CAB_ROOF), (CAB_BACK, CAB_ROOF), (CAB_BACK, CAB_FLOOR)]
    extrude_x(s, paint, cab, -HW, HW)

    # Front: Kühlergitter, Scheinwerfer, Blinker
    box(s, M["plastic"], 0, 1.4, FRONT_Z - 0.006, 1.2, 0.5, 0.02)
    for side in (-1, 1):
        box(s, M["light_front"], side * 0.92, 1.48, FRONT_Z - 0.008, 0.36, 0.2, 0.02)
        box(s, M["plastic"], side * 0.92, 1.28, FRONT_Z - 0.006, 0.38, 0.08, 0.02)

    # Frontscheibe auf der schrägen Fläche (Normale zeigt nach vorn und leicht nach oben)
    n = np.array([0.0, 0.3, -0.95])
    n /= np.linalg.norm(n)
    off = n * 0.012
    p = lambda x, y, z: np.array([x, y, z]) + off  # noqa: E731
    z_of = lambda y: FRONT_Z + (y - 1.85) / (2.82 - 1.85) * (-3.3 - FRONT_Z)  # noqa: E731
    y0, y1 = 1.98, 2.76
    quad_facing(s, M["glass"], p(-1.08, y0, z_of(y0)), p(1.08, y0, z_of(y0)), p(1.08, y1, z_of(y1)), p(-1.08, y1, z_of(y1)), n)

    # Seitenfenster, Türfugen, Griffe, Tritt
    for side in (-1, 1):
        x = side * (HW + 0.008)
        box(s, M["glass"], x, 2.36, -2.75, 0.014, 0.66, 1.0)
        box(s, M["glass"], x, 2.36, -1.95, 0.014, 0.66, 0.5)
        box(s, M["plastic"], x, 1.75, -2.35, 0.012, 1.4, 0.014)     # Türfuge
        box(s, M["plastic"], x, 1.75, -3.08, 0.012, 1.4, 0.014)
        box(s, M["metal"], side * (HW + 0.02), 1.95, -2.5, 0.03, 0.03, 0.14)      # Türgriff
        box(s, M["plastic"], side * (HW - 0.05), 0.98, -2.45, 0.3, 0.05, 1.5)    # Trittbrett an der Tür
        box(s, M["metal"], side * 1.36, 2.2, -3.2, 0.1, 0.34, 0.06)             # Spiegel
        box(s, M["plastic"], side * 1.36, 2.2, -3.2, 0.11, 0.3, 0.05)

    # Aufbau hinter dem Fahrerhaus: oberer Teil über den ganzen Rahmen, unten Schürzen mit Aussparung für das Hinterrad
    body_len = BODY_END - CAB_BACK
    box(s, paint, 0, (1.12 + BODY_TOP) / 2, (CAB_BACK + BODY_END) / 2, 2 * HW, BODY_TOP - 1.12, body_len)
    # untere Schürze: vor dem Radkasten und dahinter
    box(s, paint, 0, (0.8 + 1.12) / 2, (CAB_BACK + 1.0) / 2, 2 * HW - 0.04, 1.12 - 0.8, 1.0 - CAB_BACK)
    box(s, paint, 0, (0.8 + 1.12) / 2, (2.2 + BODY_END) / 2, 2 * HW - 0.04, 1.12 - 0.8, BODY_END - 2.2)
    # Radkasten: dunkle Kappe über dem Hinterrad
    for side in (-1, 1):
        box(s, M["plastic"], side * (HW - 0.12), 1.08, 1.6, 0.26, 0.06, 1.3)

    # Rollläden in drei Fächern je Seite (leicht erhaben, mit Rippen), dazwischen Rahmen
    shutters = [(-1.4, -0.3), (-0.12, 1.0), (1.2, 2.5)]
    y_lo, y_hi = 1.26, 2.28
    for side in (-1, 1):
        x = side * (HW + 0.012)
        for z0, z1 in shutters:
            zc, zl = (z0 + z1) / 2, z1 - z0
            box(s, M["plastic"], x, (y_lo + y_hi) / 2, zc, 0.012, y_hi - y_lo + 0.06, zl + 0.06)   # Rahmen
            box(s, M["shutter"], x + side * 0.008, (y_lo + y_hi) / 2, zc, 0.012, y_hi - y_lo, zl)
            if detail:
                ribs = int((y_hi - y_lo) / 0.1)
                for r in range(1, ribs):
                    box(s, M["plastic"], x + side * 0.014, y_lo + r * (y_hi - y_lo) / ribs, zc, 0.006, 0.012, zl - 0.04)
                box(s, M["metal"], x + side * 0.02, y_lo + 0.14, zc, 0.02, 0.05, 0.2)      # Griffleiste
        # weißer Streifen unter dem Dachrand, über den Fächern (Aufschrift liegt darüber)
        box(s, M["marking"], x, 2.34, (CAB_BACK + BODY_END) / 2, 0.01, 0.1, body_len - 0.1)

    # Heck: Rücklichter, Heckklappe als Rahmen
    for side in (-1, 1):
        box(s, M["light_rear"], side * 1.08, 1.45, BODY_END + 0.006, 0.14, 0.62, 0.02)
        box(s, M["light_rear"], side * 1.08, 2.25, BODY_END + 0.006, 0.14, 0.2, 0.02)
    box(s, M["marking"], 0, 1.0, BODY_END + 0.006, 1.5, 0.12, 0.012)

    # Dach: Dachkästen und Leiter (Leiter liegt auf dem Aufbau, bleibt niedriger als das Fahrerhaus)
    for side in (-1, 1):
        box(s, M["metal"], side * 0.95, BODY_TOP + 0.09, 2.7, 0.7, 0.18, 1.5)
        box(s, M["metal"], side * 0.95, BODY_TOP + 0.09, -0.9, 0.7, 0.18, 1.2)
        box(s, M["metal"], side * 0.4, BODY_TOP + 0.05, 1.0, 0.07, 0.09, 4.4)           # Holme der Leiter
    z = -1.0
    while z < 3.4:
        box(s, M["metal"], 0, BODY_TOP + 0.09, z, 0.8, 0.04, 0.05)                        # Sprossen
        z += 0.42
    # Pumpenbedienung an der Seite (nur ein Rahmen, kein Griff) — bei Details
    return s


def prims_of(soup, extra=None):
    return soup.primitives()


def main():
    near = build_body(True)
    far = build_body(False)
    # Räder in die ferne Stufe einbacken (an ihren Orten)
    for name, (x, z) in WHEELS.items():
        w = Soup()
        wheel_mesh(w, False)
        for prim in w.primitives():
            prim.position = prim.position + np.array([x, RADIUS, z], np.float32)
            far_slot = far._slot(prim.material)
            count = len(prim.position)
            far_slot["pos"].append(prim.position)
            far_slot["nrm"].append(prim.normal)
            far_slot["col"].append(np.tile(np.array(WHITE, np.float32), (count, 1)))
            far_slot["uv"].append(None)
            far_slot["idx"].append(prim.index + far_slot["base"])
            far_slot["base"] += count

    root = Node("firetruck")
    root.add(Node("Body", near.primitives()))
    root.add(Node("Far", far.primitives()))
    for name, (x, z) in WHEELS.items():
        w = Soup()
        wheel_mesh(w, True)
        root.add(Node("Wheel_" + name, w.primitives(), translation=(x, RADIUS, z)))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    size = Writer().write(OUT, [root])
    tris = sum(len(p.index) // 3 for p in near.primitives())
    print(f"{OUT.name}: {size / 1024:.0f} KB, {tris} Dreiecke (nah)")


if __name__ == "__main__":
    main()
