#!/usr/bin/env python3
"""Baut den Mannschaftswagen der Polizei (assets/vehicles/mannschaftswagen.glb) und seine Schiebetür
(assets/vehicles/mannschaftswagen_tuer.glb), ohne Blender (Auftrag 56; neu mit den Flächen aus `build_cars.py`).

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_teamvan.py [--ziel=<Ordner>]

Ein hoher Kastenwagen mit kurzer Schnauze, schräger Scheibe, Fenstern ringsum, blauem Band und Hecktüren: dieselbe Bauart wie die anderen
Autos (`Car`, Maße als `SPEC`). Maße: 6,1 m lang, 2,0 m breit (Blech), 2,6 m hoch. Vorn ist -Z. Knoten und Materialnamen wie überall
(`CarModels`), dazu "stripe". Die Schiebetür sitzt rechts (+X): Knoten "Opening" (dunkler Einstieg) und "Door" (Türblatt, Material "door"
für den Lack), `TrafficEmergency` schiebt das Blatt nach hinten. Schrift und Lichtbalken kommen ebenfalls von dort; das Modell trägt kein
Wappen und kein Kennzeichen.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import BLACK, DARK, GREY, MATS, OUT, SILVER, WHITE, Car, assemble  # noqa: E402
from car_kit import Mesh, Patch, box, rbox, rounded  # noqa: E402
from car_specs import car, rows  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402

STRIPE = Material("stripe", (0.06, 0.16, 0.55, 1.0), metallic=0.1, roughness=0.4)
DOOR_PAINT = Material("door", (0.86, 0.89, 0.95, 1.0), metallic=0.3, roughness=0.32)
INSIDE = Material("inside", (0.03, 0.03, 0.035, 1.0), metallic=0.0, roughness=0.95)
SEAT = Material("seat", (0.11, 0.13, 0.2, 1.0), metallic=0.0, roughness=0.9)

DOOR = (-0.86, 0.34)       # Schiebetür rechts, von vorn nach hinten
DOOR_Y = (0.46, 2.28)
STRIPE_Y = (0.98, 1.29)
WIN = (1.52, 2.20)


def roof_vent(c):
    """Lüfter und Sicken auf dem Dach."""
    c.add("plastic", rbox((0, 2.595, 1.5), (0.52, 0.06, 0.62), 0.02), GREY, 30, False)
    for x in (0.45,):
        z0, z1 = -0.5, 2.3
        y = [float(np.interp(z, c.pz[: len(c.pz)], c.py)) for z in (z0, z1)]
        up = 0.035 * (1 - (x / 0.86) ** 2) - 0.004
        c.add("paint", rbox((x, (y[0] + y[1]) / 2 + up, (z0 + z1) / 2), (0.045, 0.02, z1 - z0), 0.008), None, 30)


SPEC = car(
    color=(0.86, 0.89, 0.95), length=6.06, half_width=1.0, axles=(-2.02, 1.85), radius=0.37, tire=0.25, flare=0.03, wheel_in=0.025, lift=0.04,
    arch_gap=0.07, no_plate=True, trim=False, fin=False, fuel=False, shoulder=0.03,
    rows=rows([0.315, 0.41, 0.58, 0.68, 0.76, 0.87, 0.97], [0.315, 0.41, 0.58, 0.72, 0.84, 1.00, 1.20],
              [0.32, 0.42, 0.55, 0.84, 1.02, 1.20, 1.36], [0.32, 0.42, 0.55, 0.84, 1.02, 1.20, 1.37],
              [0.33, 0.43, 0.62, 0.84, 1.02, 1.20, 1.37], [0.33, 0.43, 0.62, 0.84, 1.02, 1.20, 1.37]),
    light_slant_f=0.07, corner_f=0.44, corner_r=0.14, nose=0.46, tail=0.2,
    front_curve=[0.0, 0.01, 0.035, 0.10, 0.21], rear_curve=[0.0, 0.002, 0.006, 0.018, 0.05],
    inset_front=[0.05, 0.015, 0.0, 0.02, 0.05, 0.09, 0.15], inset_rear=[0.04, 0.0, 0.0, 0.05, 0.055, 0.055, 0.055],
    inset_side=[0.04, 0.012, 0.015, 0.0, 0.002, 0.002, 0.004],
    plan=[(0.0, 0.92), (0.44, 0.96), (1.0, 0.995), (1.8, 1.0), (-1.8, 1.0), (-0.9, 1.0), (-0.14, 0.995), (-0.001, 0.97)],
    roof=[(-2.32, 1.33), (-1.42, 2.44), (-0.85, 2.565), (0.8, 2.575), (2.70, 2.565), (2.935, 1.37)], win_y=WIN, roof_round=0.26,
    cabin_k=0.995, tumble=0.125, bulge=0.006, crown=0.05, frame=0.075, belt=0.13, roof_crown=0.035, screen=(0.07, 0.94), rear_screen=(0.13, 0.80), rear_rim=0.10,
    bow=(0.13, 0.0), rear_doors=True, cabin_seams=(DOOR[0], DOOR[1]),
    pillars=[(-1.03, -1.03, 0.28, "paint"), (0.23, 0.23, 0.28, "paint"), (1.52, 1.52, 0.16, "paint"), (2.72, 2.66, None, "paint")],
    seams=[(-1.94, -1.94, 1.9, 6.0), (DOOR[0], DOOR[0], 0.9, 6.0), (DOOR[1], DOOR[1], 0.9, 6.0)], door_low=(-1.45, 1.30), handles=[-1.02, -0.70],
    handle_row=5.72, light_cups=True, slide_rail=[(0.42, 1.60, 5.75)], splitter=0.035, skirt=0.035,
    mirror=(-1.84, 1.60), mirror_size=(0.155, 0.32, 0.14), rim="stahl", rim_color=(0.42, 0.43, 0.45), sidewall=0.12,
    bands=[(-2.42, STRIPE_Y[0], None, STRIPE_Y[1], STRIPE, WHITE), (-1.42, 0.885, 1.30, 0.925, STRIPE, WHITE)],
    face={"lamp": [(0.56, 3.5), (0.68, 3.15), (1.04, 3.25), (1.24, 4.0), (1.28, 5.2), (1.02, 5.2), (0.62, 4.6)],
          "bowls": [(0.76, 3.95, 0.050), (0.97, 4.05, 0.050)], "drl": [([(0.60, 3.62), (0.70, 3.34), (1.02, 3.44), (1.18, 4.1), (1.22, 5.0)], 0.014)],
          "blink": [([(1.14, 5.0), (0.98, 4.85)], 0.016)],
          "grille": [(0, 3.1), (0.48, 3.1), (0.53, 3.5), (0.50, 4.6), (0, 4.7)], "grille_fill": ("bars", 2, "plastic", GREY), "grille_frame": ("plastic", GREY, 0.016),
          "intake": [(0, 1.05), (0.62, 1.05), (0.68, 1.4), (0.60, 2.2), (0, 2.2)], "intake_fill": ("bars", 2, "plastic", GREY),
          "side_intake": [(0.80, 1.2), (1.0, 1.25), (1.02, 1.95), (0.84, 1.95)], "side_intake_fill": ("bars", 1, "light_front", (0.6, 0.62, 0.66)), "hood": 0.76},
    back={"lamp": [[(0.93, 3.3), (1.16, 3.3), (1.16, 5.9), (0.93, 5.9)]],
          "cells": [([(0.96, 3.4), (1.13, 3.4), (1.13, 3.8), (0.96, 3.8)], "reverse"), ([(0.96, 5.0), (1.13, 5.0), (1.13, 5.35), (0.96, 5.35)], "amber")],
          "strips": [([(0.965, 4.0), (1.125, 4.0), (1.125, 4.85), (0.965, 4.85)], 0.013)],
          "lower": [(0, 0.0), (1.02, 0.0), (1.06, 2.1), (0, 2.1)], "fins": (), "exhaust": (), "lines": [[(0, 2.2), (0.90, 2.2), (0.90, 5.9)]], "sensors": ()},
    extras=(roof_vent,))


def door_parts(c):
    """Einstieg (dunkel, mit Bank) und Türblatt, beide in Wagenkoordinaten in geschlossener Lage: Sie liegen knapp auf der Karosserie."""
    zm = np.linspace(DOOR[0], DOOR[1], 5)
    ys = np.linspace(0.40, 2.36, 60)
    tab = []
    for z in zm:
        s = c.s_z(z)
        xs = []
        top = float(c.shell(s, c.v_top)[1])
        base = c.base_line(z)[1] + 0.03
        for y in ys:
            if y <= top:
                xs.append(c.shell(s, c.v_y(s, y))[0])
            elif y >= base:
                xs.append(c.cab_x(z, y))
            else:
                k = (y - top) / (base - top)
                xs.append((1 - k) * c.shell(s, c.v_top)[0] + k * c.cab_x(z, base) + 0.004)
        tab.append(xs)
    tab = np.array(tab)

    def skin(z, y):
        col = [np.interp(y, ys, row) for row in tab]
        return np.array([np.interp(z, zm, col), y, z])

    grid_y = [0.4, 0.84, 1.33, 1.42, 1.9, 2.4]
    z0, z1 = DOOR
    lo, hi = DOOR_Y

    def patch(m, off):
        return Patch(m, lambda z, y: skin(z, y) + (off, 0, 0), [z0 - 0.1, (z0 + z1) / 2, z1 + 0.1], grid_y, (1, 0, 0), creases=(0.84,), mirror=False)

    o = Mesh()
    p = patch(o, 0.012)
    bench = rounded([(z0 + 0.45, 0.84), (z1 - 0.10, 0.84), (z1 - 0.10, 1.02), (z0 + 0.45, 1.02)], 0.03)
    back = rounded([(z0 + 0.74, 1.05), (z1 - 0.10, 1.05), (z1 - 0.12, 1.62), (z0 + 0.80, 1.62)], 0.05)
    head = rounded([(z0 + 0.86, 1.66), (z1 - 0.14, 1.66), (z1 - 0.16, 1.84), (z0 + 0.88, 1.84)], 0.04)
    step = box(z0 + 0.05, lo, z1 - 0.05, lo + 0.05)
    rest = box(z0 + 0.03, lo, z1 - 0.03, hi - 0.02)
    p.fill(INSIDE, rest.difference(step), WHITE)
    for r, off in ((bench, 0.003), (back, 0.003), (head, 0.003)):
        p.fill(SEAT, r, WHITE, off)
    p.fill(MATS["metal"], step, SILVER, 0.004)
    p.ribbon(MATS["metal"], [(z0 + 0.10, 0.95), (z0 + 0.10, 1.75)], 0.025, SILVER, 0.005)       # Haltestange

    d = Mesh()
    p = patch(d, 0.020)
    leaf = rounded([(z0, lo), (z1, lo), (z1, hi), (z0, hi)], 0.02)
    win = rounded([(z0 + 0.12, WIN[0]), (z1 - 0.12, WIN[0]), (z1 - 0.12, WIN[1]), (z0 + 0.12, WIN[1])], 0.035)
    seal = win.buffer(0.014)
    band = box(z0, STRIPE_Y[0], z1, STRIPE_Y[1])
    thin = box(z0, 0.885, z1, 0.925)
    edge = leaf.difference(leaf.buffer(-0.007))
    inner = leaf.difference(edge)
    p.fill(MATS["plastic"], edge, BLACK)
    p.fill(DOOR_PAINT, inner.difference(seal).difference(band).difference(thin), WHITE)
    for b in (band, thin):
        p.fill(STRIPE, b.intersection(inner), WHITE)
    p.fill(MATS["plastic"], seal.difference(win), BLACK)
    p.fill(MATS["glass"], win, WHITE)
    p.walls(MATS["plastic"], leaf, 0.016, BLACK)                                  # Kante des Blatts
    q = p.lift(z0 + 0.17, 1.335, 0.014)
    d.tris(MATS["plastic"], rbox(q, (0.026, 0.034, 0.19), 0.008), DARK, 35)       # Griff
    return o, d


def main(folder=OUT):
    near, far = Car("mannschaftswagen", SPEC, 1).build(), Car("mannschaftswagen", SPEC, 0).build()
    assemble("mannschaftswagen", near, far, SPEC, folder)
    o, d = door_parts(near)
    root = Node("mannschaftswagen_tuer")
    root.add(Node("Opening", o.primitives()))
    root.add(Node("Door", d.primitives()))
    size = Writer().write(Path(folder) / "mannschaftswagen_tuer.glb", [root])
    print(f"  mannschaftswagen_tuer: {size / 1024:.0f} KB, Einstieg {o.count()}, Türblatt {d.count()} Dreiecke")


if __name__ == "__main__":
    main(next((Path(a[7:]) for a in sys.argv[1:] if a.startswith("--ziel=")), OUT))
