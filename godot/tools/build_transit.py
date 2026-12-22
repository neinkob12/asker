"""Baut Stadtbahn und Bus (Auftrag 56) ohne Blender: Low Poly, innen begehbar, mit echten Türöffnungen.

    python3 godot/tools/build_transit.py

Schreibt nach `assets/vehicles/`:
  tram_nf_cab.glb, tram_nf_mid.glb, bus_solo.glb   Knoten `Body` (nah, innen und außen), `ShutL`/`ShutR` (geschlossene Türblätter
                                                   links und rechts), `Far` (grob, Türen zu, Fenster undurchsichtig)
  transit_leaf_tram.glb, transit_leaf_bus.glb      ein Türblatt (für die offenen Türen, bewegt `transit_vehicle.gd`)
  transit_bellows.glb                              Faltenbalg (knickt im Shader)
  transit_wheel.glb                                Rad des Busses
und nach `data/transit_layout.json` dieselben Maße für die Begehbarkeit: Boden, Türen, Sitze, Stehplätze, Hindernisse. So passt
das Bild immer zu dem, was man betreten kann.

Koordinaten je Teil: vorn ist −z, rechts +x, y hoch, Mitte des Teils im Ursprung. Im Layout: `x` rechts, `d` Meter hinter der Nase.
Farbe je Ecke; Alpha trägt das Leuchten (siehe `transit_vehicle.gd`, Shader): 0 außen, 0,3 innen (leuchtet nachts mit), 0,5 Lampe,
0,6 Scheinwerfer, 0,7 Rücklicht, 0,8 Türlicht, 0,9 Bremslicht. Keine Logos; Linie und Ziel schreibt das Spiel auf die schwarzen Anzeigen.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from glb import Material, Node, Writer, srgb_to_linear
from meshkit import Soup

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "assets" / "vehicles"
LAYOUT = HERE.parent / "data" / "transit_layout.json"

A_OUT, A_IN, A_LAMP, A_HEAD, A_REAR, A_DOOR, A_BRAKE = 0.0, 0.3, 0.5, 0.6, 0.7, 0.8, 0.9


def col(r, g, b, a=A_OUT):
    lin = srgb_to_linear((r, g, b))
    return (float(lin[0]), float(lin[1]), float(lin[2]), a)


RED = col(196, 24, 30)
RED_D = col(150, 16, 24)
WHITE = col(236, 236, 232)
GREY = col(176, 180, 184)
DARK = col(42, 44, 48)
BLACK = col(14, 15, 18)
FRAME = col(38, 42, 50)
BELLOW_L, BELLOW_D = col(196, 194, 186), col(150, 148, 141)
RUBBER = col(20, 20, 22)
STEEL = col(120, 124, 128)
RUST = col(92, 80, 72)
I_WALL = col(214, 214, 208, A_IN)
I_CEIL = col(232, 232, 228, A_IN)
I_FLOOR = col(84, 88, 94, A_IN)
I_FLOOR2 = col(108, 112, 116, A_IN)
I_DARK = col(48, 50, 56, A_IN)
I_SHELL = col(150, 154, 160, A_IN)
I_CUSH = col(150, 28, 36, A_IN)
I_CUSH2 = col(38, 58, 96, A_IN)
I_POLE = col(232, 180, 40, A_IN)
I_YEL = col(240, 200, 40, A_IN)
LAMP = col(255, 246, 226, A_LAMP)
HEAD = col(255, 246, 226, A_HEAD)
REAR = col(200, 16, 16, A_REAR)
BRAKE = col(220, 20, 16, A_BRAKE)
DOORLAMP = col(255, 150, 30, A_DOOR)

BODY = Material("transit_body", roughness=0.5)
GLASS = Material("glass", color=(0.05, 0.075, 0.095, 0.42), roughness=0.08, metallic=0.1, blend=True)
G = (1.0, 1.0, 1.0, 1.0)


# ----------------------------------------------------------------------------------------------- Grundformen

def face(s, pts, want, color, both=None, mat=BODY):
    """Viereck mit Normale Richtung `want`; `both` = Farbe der Rückseite (dann doppelseitig)."""
    p = [np.asarray(v, np.float32) for v in pts]
    n = np.cross(p[1] - p[0], p[2] - p[0])
    if float(np.linalg.norm(n)) < 1e-9:
        n = np.cross(p[2] - p[0], p[3] - p[0])
    if float(np.dot(n, np.asarray(want, np.float32))) < 0:
        p = p[::-1]
    s.quad(mat, *p, color=color)
    if both is not None:
        s.quad(mat, *p[::-1], color=both)


def box(s, x0, x1, y0, y1, z0, z1, color, skip=(), mat=BODY):
    s.box(mat, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), color=color, skip=skip)


def tube(s, a, b, r, color, sides=6):
    s.tube(BODY, a, b, r, sides=sides, color=color)


def disc(s, x, y, z, r, width, side, tyre=RUBBER, hub=STEEL, sides=14):
    """Rad mit Achse längs x: Reifen, Felge, Nabe. `side` = Außenseite (+1/−1)."""
    ring = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
    xo, xi = x + side * width / 2, x - side * width / 2
    for k in range(sides):
        (c0, s0), (c1, s1) = ring[k], ring[(k + 1) % sides]
        m = ((c0 + c1) / 2, (s0 + s1) / 2)
        face(s, [(xi, y + r * s0, z + r * c0), (xi, y + r * s1, z + r * c1), (xo, y + r * s1, z + r * c1), (xo, y + r * s0, z + r * c0)],
             (0, m[1], m[0]), tyre)
        # Flanke, Felgenrand (nach innen versetzt), Schüssel
        r1, r2 = r * 0.66, r * 0.26
        xr = xo - side * 0.05
        face(s, [(xo, y + r * s0, z + r * c0), (xo, y + r * s1, z + r * c1), (xo, y + r1 * s1, z + r1 * c1), (xo, y + r1 * s0, z + r1 * c0)],
             (side, 0, 0), tyre)
        shade = hub if k % 2 == 0 else tuple(v * 0.62 for v in hub[:3]) + (hub[3],)
        face(s, [(xo, y + r1 * s0, z + r1 * c0), (xo, y + r1 * s1, z + r1 * c1), (xr, y + r2 * s1, z + r2 * c1), (xr, y + r2 * s0, z + r2 * c0)],
             (side, 0, 0), shade)
        s.tri_list(BODY, [_wind([(xr + side * 0.03, y, z), (xr, y + r2 * s0, z + r2 * c0), (xr, y + r2 * s1, z + r2 * c1)], (side, 0, 0))], color=DARK)
        s.tri_list(BODY, [_wind([(xi, y, z), (xi, y + r * s0, z + r * c0), (xi, y + r * s1, z + r * c1)], (-side, 0, 0))], color=DARK)


def _wind(p, want):
    p = [np.asarray(v, np.float32) for v in p]
    if float(np.dot(np.cross(p[1] - p[0], p[2] - p[0]), np.asarray(want, np.float32))) < 0:
        p = [p[0], p[2], p[1]]
    return p


# ----------------------------------------------------------------------------------------------- Maße

class Spec:
    """Querschnitt eines Fahrzeugs."""

    def __init__(self, **k):
        self.__dict__.update(k)


TRAM = Spec(hw=1.44, inner=1.35, floor=0.30, ceil=2.46, skirt=0.15, belt=1.02, wtop=2.18, shoulder=2.62, roof=2.98, roof_x=1.16,
            door_w=1.30, door_top=2.26, wall_top=2.56)
BUS = Spec(hw=1.275, inner=1.19, floor=0.33, ceil=2.52, skirt=0.24, belt=1.02, wtop=2.24, shoulder=2.66, roof=2.98, roof_x=1.06,
           door_w=1.24, door_top=2.30, wall_top=2.60)


# ----------------------------------------------------------------------------------------------- Seitenwand

def wall(s, sp, side, z0, z1, kind="win", far=False, posts=(), low=RED, skirt=DARK, arch=None):
    """Ein Stück Seitenwand von z0 bis z1: Schürze, Brüstung, Fenster oder Tür, Voute. Außen- und Innenhaut."""
    x, xi = side * sp.hw, side * sp.inner
    out = (side, 0, 0)
    inn = (-side, 0, 0)
    xs = side * (sp.hw - 0.05)
    if kind == "door":
        # Öffnung: Laibung rundum, Trittkante gelb, Sturz mit Türlicht
        if far:
            zc = (z0 + z1) / 2
            face(s, [(x, sp.skirt, z0), (x, sp.skirt, z1), (x, sp.shoulder, z1), (x, sp.shoulder, z0)], out, WHITE)
            for a, b in ((z0 + 0.03, zc - 0.03), (zc + 0.03, z1 - 0.03)):
                face(s, [(x + side * 0.004, sp.floor, a), (x + side * 0.004, sp.floor, b), (x + side * 0.004, sp.door_top, b), (x + side * 0.004, sp.door_top, a)], out, col(26, 32, 40, 0.16))
            return
        face(s, [(xs, sp.skirt, z0), (xs, sp.skirt, z1), (x, sp.floor - 0.03, z1), (x, sp.floor - 0.03, z0)], out, skirt)
        box(s, side * (sp.inner - 0.05), side * (sp.hw + 0.012), sp.floor - 0.05, sp.floor + 0.004, z0, z1, I_YEL)
        for z, d in ((z0, 1), (z1, -1)):
            face(s, [(x, sp.floor, z), (xi, sp.floor, z), (xi, sp.door_top, z), (x, sp.door_top, z)], (0, 0, d), RUBBER)
        face(s, [(x, sp.door_top, z0), (xi, sp.door_top, z0), (xi, sp.door_top, z1), (x, sp.door_top, z1)], (0, -1, 0), RUBBER)
        face(s, [(x, sp.door_top, z0), (x, sp.door_top, z1), (x, sp.shoulder, z1), (x, sp.shoulder, z0)], out, WHITE)
        face(s, [(xi, sp.door_top, z0), (xi, sp.door_top, z1), (xi, sp.wall_top, z1), (xi, sp.wall_top, z0)], inn, I_WALL)
        # Laufschiene außen über der Tür, Warnleuchten außen und innen
        box(s, side * sp.hw, side * (sp.hw + 0.035), sp.door_top + 0.03, sp.door_top + 0.09, z0 - 0.5, z1 + 0.5, DARK)
        zc = (z0 + z1) / 2
        box(s, side * sp.hw, side * (sp.hw + 0.04), sp.door_top + 0.13, sp.door_top + 0.21, zc - 0.16, zc + 0.16, DOORLAMP)
        box(s, side * (sp.inner - 0.09), side * sp.inner, sp.door_top + 0.02, sp.door_top + 0.17, z0 + 0.05, z1 - 0.05, I_SHELL)
        box(s, side * (sp.inner - 0.12), side * (sp.inner - 0.09), sp.door_top + 0.06, sp.door_top + 0.12, zc - 0.14, zc + 0.14, DOORLAMP)
        return
    # Schürze, bei Rädern mit Ausschnitt
    if arch is None:
        face(s, [(xs, sp.skirt, z0), (xs, sp.skirt, z1), (x, sp.floor, z1), (x, sp.floor, z0)], out, skirt)
        face(s, [(x, sp.floor, z0), (x, sp.floor, z1), (x, sp.belt, z1), (x, sp.belt, z0)], out, low)
    else:
        _arch_wall(s, sp, side, z0, z1, arch, low, skirt)
    # zwei Zierstreifen: weiß unter der Fensterkante
    if not far:
        face(s, [(x + side * 0.004, sp.belt - 0.13, z0), (x + side * 0.004, sp.belt - 0.13, z1), (x + side * 0.004, sp.belt - 0.05, z1),
                 (x + side * 0.004, sp.belt - 0.05, z0)], out, WHITE)
    if kind == "solid":
        face(s, [(x, sp.belt, z0), (x, sp.belt, z1), (x, sp.wtop, z1), (x, sp.wtop, z0)], out, BLACK)
        if not far:
            face(s, [(xi, sp.belt, z0), (xi, sp.belt, z1), (xi, sp.wtop, z1), (xi, sp.wtop, z0)], inn, I_WALL)
    elif far:
        face(s, [(x, sp.belt, z0), (x, sp.belt, z1), (x, sp.wtop, z1), (x, sp.wtop, z0)], out, col(22, 28, 34, 0.16))
        for zp in posts:
            face(s, [(x + side * 0.004, sp.belt, zp - 0.05), (x + side * 0.004, sp.belt, zp + 0.05), (x + side * 0.004, sp.wtop, zp + 0.05),
                     (x + side * 0.004, sp.wtop, zp - 0.05)], out, BLACK)
    else:
        xg = side * (sp.hw - 0.012)
        face(s, [(xg, sp.belt, z0), (xg, sp.belt, z1), (xg, sp.wtop, z1), (xg, sp.wtop, z0)], out, G, both=G, mat=GLASS)
        # schwarzer Rahmen oben und unten auf der Scheibe, Pfosten dahinter: das Band läuft durch
        for y0, y1 in ((sp.belt, sp.belt + 0.05), (sp.wtop - 0.08, sp.wtop)):
            face(s, [(x, y0, z0), (x, y0, z1), (x, y1, z1), (x, y1, z0)], out, BLACK)
        for zp in posts:
            box(s, xi, side * (sp.hw - 0.02), sp.belt, sp.wtop, zp - 0.045, zp + 0.045, I_DARK, skip=("+y", "-y"))
        # Fensterbrett und oberer Rahmen
        face(s, [(xg, sp.belt, z0), (xi, sp.belt, z0), (xi, sp.belt, z1), (xg, sp.belt, z1)], (0, 1, 0), I_SHELL)
        face(s, [(xg, sp.wtop, z0), (xi, sp.wtop, z0), (xi, sp.wtop, z1), (xg, sp.wtop, z1)], (0, -1, 0), I_SHELL)
    face(s, [(x, sp.wtop, z0), (x, sp.wtop, z1), (x, sp.shoulder, z1), (x, sp.shoulder, z0)], out, WHITE)
    if not far:
        face(s, [(xi, sp.floor, z0), (xi, sp.floor, z1), (xi, sp.belt, z1), (xi, sp.belt, z0)], inn, I_WALL)
        face(s, [(xi - side * 0.004, sp.floor, z0), (xi - side * 0.004, sp.floor, z1), (xi - side * 0.004, sp.floor + 0.12, z1),
                 (xi - side * 0.004, sp.floor + 0.12, z0)], inn, I_DARK)
        face(s, [(xi, sp.wtop, z0), (xi, sp.wtop, z1), (xi, sp.wall_top, z1), (xi, sp.wall_top, z0)], inn, I_WALL)


def body_wall(s, sp, side, z0, z1, wins, far=False):
    """Seitenwand der Bahn nach den Fotos: glatter weißer Kasten, einzelne dunkle Fenster mit abgeschrägten Ecken in einer Reihe,
    Schürze bis dicht über die Schiene, darunter ein schwarzer Streifen."""
    x, xi = side * sp.hw, side * sp.inner
    out, inn = (side, 0, 0), (-side, 0, 0)
    xs = side * (sp.hw - 0.06)
    y0, y1 = sp.belt, sp.wtop
    c = 0.075

    def out_q(za, zb, ya, yb, colr, lift=0.0):
        face(s, [(x + side * lift, ya, za), (x + side * lift, ya, zb), (x + side * lift, yb, zb), (x + side * lift, yb, za)], out, colr)

    def in_q(za, zb, ya, yb, colr, lift=0.0):
        face(s, [(xi - side * lift, ya, za), (xi - side * lift, ya, zb), (xi - side * lift, yb, zb), (xi - side * lift, yb, za)], inn, colr)

    face(s, [(xs, 0.10, z0), (xs, 0.10, z1), (xs, 0.22, z1), (xs, 0.22, z0)], out, BLACK)
    out_q(z0, z1, 0.20, y0, WHITE)
    out_q(z0, z1, y1, sp.shoulder, WHITE)
    if not far:
        out_q(z0, z1, 0.55, 0.562, GREY, 0.003)      # Fuge der Schürzenklappen
        in_q(z0, z1, sp.floor, y0, I_WALL)
        in_q(z0, z1, sp.floor, sp.floor + 0.12, I_DARK, 0.004)
        in_q(z0, z1, y1, sp.wall_top, I_WALL)
    edge = z0
    for a, b in list(wins) + [(z1, None)]:
        if a - edge > 0.001:
            out_q(edge, a, y0, y1, WHITE)
            if not far:
                in_q(edge, a, y0, y1, I_WALL)
        if b is None:
            break
        edge = b
        if far:
            out_q(a, b, y0, y1, col(26, 32, 40, 0.16))
            continue
        xg = side * (sp.hw - 0.016)
        ring = [(a + c, y0), (b - c, y0), (b, y0 + c), (b, y1 - c), (b - c, y1), (a + c, y1), (a, y1 - c), (a, y0 + c)]
        # Zwickel in den Ecken (weiß), dunkler Gummirahmen, Scheibe
        for cz, cy, p, q in ((a, y0, ring[7], ring[0]), (b, y0, ring[1], ring[2]), (b, y1, ring[3], ring[4]), (a, y1, ring[5], ring[6])):
            s.tri_list(BODY, [_wind([(x, cy, cz), (x, p[1], p[0]), (x, q[1], q[0])], out)], color=WHITE)
            s.tri_list(BODY, [_wind([(xi, cy, cz), (xi, p[1], p[0]), (xi, q[1], q[0])], inn)], color=I_WALL)
        zc, yc = (a + b) / 2, (y0 + y1) / 2
        f = 0.045
        for i in range(8):
            p, q = ring[i], ring[(i + 1) % 8]

            def shrink(v):
                return (v[0] + (f if v[0] < zc else -f), v[1] + (f if v[1] < yc else -f))
            pi, qi = shrink(p), shrink(q)
            face(s, [(x, p[1], p[0]), (x, q[1], q[0]), (x, qi[1], qi[0]), (x, pi[1], pi[0])], out, BLACK)
            m = (yc - (p[1] + q[1]) / 2, zc - (p[0] + q[0]) / 2)
            face(s, [(xg, p[1], p[0]), (xg, q[1], q[0]), (xi, q[1], q[0]), (xi, p[1], p[0])], (0, m[0], m[1]), I_DARK)
        for tri in ((0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 5), (0, 5, 6), (0, 6, 7)):
            t = [(xg, ring[i][1], ring[i][0]) for i in tri]
            s.tri_list(GLASS, [_wind(t, out)], color=G)
            s.tri_list(GLASS, [_wind(t, inn)], color=G)
        # Kippfenster-Leiste oben
        box(s, side * (sp.hw - 0.03), side * (sp.hw - 0.004), y1 - 0.30, y1 - 0.275, a + 0.02, b - 0.02, BLACK)


def _arch_wall(s, sp, side, z0, z1, arch, low, skirt):
    """Seitenwand mit Radausschnitt: `arch` = (zMitte, halbe Breite, Höhe, rund?)."""
    zc, half, top, rnd = arch
    x = side * sp.hw
    xs = side * (sp.hw - 0.05)
    out = (side, 0, 0)
    for a, b in ((z0, zc - half), (zc + half, z1)):
        if b - a > 0.01:
            face(s, [(xs, sp.skirt, a), (xs, sp.skirt, b), (x, sp.floor, b), (x, sp.floor, a)], out, skirt)
            face(s, [(x, sp.floor, a), (x, sp.floor, b), (x, sp.belt, b), (x, sp.belt, a)], out, low)
    n = 8 if rnd else 1
    pts = []
    if rnd:
        for k in range(n + 1):
            t = math.pi * k / n
            pts.append((zc - half * math.cos(t), sp.skirt + (top - sp.skirt) * math.sin(t) ** 0.75))
    else:
        c = 0.14
        pts = [(zc - half, sp.skirt), (zc - half, top - c), (zc - half + c, top), (zc + half - c, top), (zc + half, top - c), (zc + half, sp.skirt)]
    for (za, ya), (zb, yb) in zip(pts[:-1], pts[1:]):
        if zb - za > 1e-4:
            face(s, [(x, ya, za), (x, yb, zb), (x, sp.belt, zb), (x, sp.belt, za)], out, low)
        # Laibung nach innen und Schatten dahinter
        xd = side * (sp.hw - 0.42)
        mid = ((ya + yb) / 2, (za + zb) / 2)
        face(s, [(x, ya, za), (x, yb, zb), (xd, yb, zb), (xd, ya, za)], (0, sp.skirt - mid[0] - 0.01, zc - mid[1]), BLACK, both=BLACK)
    xd = side * (sp.hw - 0.42)
    for (za, ya), (zb, yb) in zip(pts[:-1], pts[1:]):
        if zb - za > 1e-4:
            face(s, [(xd, 0.1, za), (xd, 0.1, zb), (xd, yb, zb), (xd, ya, za)], out, BLACK)


def shell(s, sp, z0, z1, far=False, lamps=True):
    """Dach, Decke, Boden und Unterseite von z0 bis z1."""
    for side in (-1, 1):
        x = side * sp.hw
        xr = side * sp.roof_x
        xm = side * (sp.hw - 0.05)
        ym = sp.shoulder + (sp.roof - sp.shoulder) * 0.55
        face(s, [(x, sp.shoulder, z0), (x, sp.shoulder, z1), (xm, ym, z1), (xm, ym, z0)], (side, 0.3, 0), WHITE)
        face(s, [(xm, ym, z0), (xm, ym, z1), (xr, sp.roof, z1), (xr, sp.roof, z0)], (side, 1, 0), GREY)
        if not far:
            xi, xc = side * sp.inner, side * (sp.inner - 0.32)
            face(s, [(xi, sp.wall_top - 0.06, z0), (xi, sp.wall_top - 0.06, z1), (xc, sp.ceil + 0.02, z1), (xc, sp.ceil + 0.02, z0)], (-side, -1, 0), I_CEIL)
            if lamps:
                xl0, xl1 = side * 0.40, side * 0.56
                face(s, [(xl0, sp.ceil + 0.005, z0 + 0.1), (xl1, sp.ceil + 0.005, z0 + 0.1), (xl1, sp.ceil + 0.005, z1 - 0.1), (xl0, sp.ceil + 0.005, z1 - 0.1)], (0, -1, 0), LAMP)
    face(s, [(-sp.roof_x, sp.roof, z0), (sp.roof_x, sp.roof, z0), (sp.roof_x, sp.roof, z1), (-sp.roof_x, sp.roof, z1)], (0, 1, 0), GREY)
    face(s, [(-sp.hw + 0.05, sp.skirt, z0), (sp.hw - 0.05, sp.skirt, z0), (sp.hw - 0.05, sp.skirt, z1), (-sp.hw + 0.05, sp.skirt, z1)], (0, -1, 0), BLACK)
    if not far:
        c = sp.inner - 0.30
        face(s, [(-c, sp.ceil + 0.02, z0), (c, sp.ceil + 0.02, z0), (c, sp.ceil + 0.02, z1), (-c, sp.ceil + 0.02, z1)], (0, -1, 0), I_CEIL)
        face(s, [(-sp.inner, sp.floor, z0), (sp.inner, sp.floor, z0), (sp.inner, sp.floor, z1), (-sp.inner, sp.floor, z1)], (0, 1, 0), I_FLOOR)
        # heller Gang
        face(s, [(-0.42, sp.floor + 0.004, z0), (0.42, sp.floor + 0.004, z0), (0.42, sp.floor + 0.004, z1), (-0.42, sp.floor + 0.004, z1)], (0, 1, 0), I_FLOOR2)


# ----------------------------------------------------------------------------------------------- Bug

def nose(s, sp, plan, levels, zf, depth, far=False, kind="tram"):
    """Front als Netz aus Grundriss `plan` (x-Anteil, d) und Höhenstufen `levels` (y, Rücksetzung, Breite, Farbe je Spalte oder 'glass').
    `zf` ist die Spitze, `depth` die Tiefe bis zur geraden Wand."""
    def pt(level, k, sx):
        y, back, wid = level[0], level[1], level[2]
        px, pd = plan[k]
        d = pd + back * (1.0 - pd / depth)
        return (sx * px * sp.hw * wid, y, zf + d)

    for sx in (-1, 1):
        for li in range(len(levels) - 1):
            a, b = levels[li], levels[li + 1]
            cols = a[3]
            for k in range(len(plan) - 1):
                c = cols[min(k, len(cols) - 1)]
                q = [pt(a, k, sx), pt(a, k + 1, sx), pt(b, k + 1, sx), pt(b, k, sx)]
                want = (sx * (0.15 + plan[k][1]), 0.15, -1.0 + plan[k][1] / depth)
                if c == "glass":
                    if far:
                        face(s, q, want, col(20, 26, 32, 0.10))
                    else:
                        face(s, q, want, G, both=G, mat=GLASS)
                elif c == "head":
                    face(s, q, want, HEAD)
                else:
                    face(s, q, want, c, both=None if far else I_DARK)
        # Dachabschluss
        t = levels[-1]
        for k in range(len(plan) - 1):
            p0, p1 = pt(t, k, sx), pt(t, k + 1, sx)
            face(s, [p0, p1, (p1[0], t[0], zf + depth), (p0[0], t[0], zf + depth)], (0, 1, 0), t[3][0])
    return pt


def patch(s, pt, la, lb, k, u0, u1, v0, v1, sx, color, lift=0.012):
    """Fläche auf einer Zelle der Front, ein Stück davor (Scheinwerfer, Blenden): u quer, v hoch, jeweils 0..1."""
    p00, p10 = np.array(pt(la, k, sx)), np.array(pt(la, k + 1, sx))
    p01, p11 = np.array(pt(lb, k, sx)), np.array(pt(lb, k + 1, sx))

    def at(u, v):
        return (1 - v) * ((1 - u) * p00 + u * p10) + v * ((1 - u) * p01 + u * p11)

    n = np.cross(p10 - p00, p01 - p00)
    n = n / np.linalg.norm(n)
    if n[2] > 0:
        n = -n
    q = [at(u0, v0) + n * lift, at(u1, v0) + n * lift, at(u1, v1) + n * lift, at(u0, v1) + n * lift]
    face(s, q, n, color)


# ----------------------------------------------------------------------------------------------- Innenausbau

class Fit:
    """Sammelt Sitze, Stehplätze und Hindernisse eines Teils in Teil-Koordinaten."""

    def __init__(self):
        self.seats, self.stands, self.solids, self.doors = [], [], [], []


def seat(s, fit, sp, x, z, facing=1, tint=I_CUSH, base=0.0):
    """Ein Sitz: `facing` +1 schaut nach vorn (−z). (x, z) ist die Mitte der Sitzfläche."""
    f = sp.floor + base
    w = 0.43
    bz = z + facing * 0.21             # Lehne hinten
    box(s, x - w / 2, x + w / 2, f + 0.36, f + 0.41, z - 0.21, z + 0.21, I_SHELL)
    box(s, x - w / 2 + 0.03, x + w / 2 - 0.03, f + 0.41, f + 0.46, z - 0.20, z + 0.18, tint, skip=("-y",))
    s.box(BODY, (x, f + 0.76, bz + facing * 0.03), (w, 0.70, 0.045), color=I_SHELL)
    box(s, x - w / 2 + 0.03, x + w / 2 - 0.03, f + 0.50, f + 1.04, min(bz, bz - facing * 0.03), max(bz, bz - facing * 0.03), tint)
    box(s, x - 0.05, x + 0.05, f, f + 0.36, z - 0.12, z + 0.12, I_DARK, skip=("+y", "-y"))
    fit.seats.append((x, z, facing, base))


def row(s, fit, sp, side, z, facing=1, tint=I_CUSH, n=2, base=0.0):
    """Reihe an der Wand mit Haltegriff am Gang; Hindernis bis zum Gang."""
    x_wall = side * (sp.inner - 0.02)
    for k in range(n):
        seat(s, fit, sp, x_wall - side * (0.225 + 0.44 * k), z, facing, tint, base)
    x_edge = x_wall - side * 0.44 * n
    zb = z + facing * 0.24
    tube(s, (x_edge + side * 0.03, sp.floor + base + 1.12, zb), (x_edge + side * 0.20, sp.floor + base + 1.12, zb), 0.018, I_POLE, 5)
    fit.solids.append((min(x_wall, x_edge), max(x_wall, x_edge), z - 0.24, z + 0.27) if facing > 0 else
                      (min(x_wall, x_edge), max(x_wall, x_edge), z - 0.27, z + 0.24))


def pole(s, sp, x, z, top=None):
    tube(s, (x, sp.floor, z), (x, top or sp.ceil + 0.02, z), 0.02, I_POLE, 6)


def rail(s, sp, x, z0, z1, straps=True):
    """Haltestange unter der Decke mit Schlaufen."""
    y = sp.floor + 1.88
    tube(s, (x, y, z0), (x, y, z1), 0.018, I_POLE, 5)
    n = max(2, int((z1 - z0) / 1.6))
    for k in range(n + 1):
        z = z0 + (z1 - z0) * k / n
        tube(s, (x, y, z), (x, sp.ceil + 0.02, z), 0.014, I_POLE, 4)
    if straps:
        m = int((z1 - z0) / 0.75)
        for k in range(m):
            z = z0 + (k + 0.5) * (z1 - z0) / m
            box(s, x - 0.012, x + 0.012, y - 0.20, y, z - 0.015, z + 0.015, I_DARK, skip=("+y",))
            box(s, x - 0.014, x + 0.014, y - 0.27, y - 0.20, z - 0.05, z + 0.05, I_DARK)


def screen(s, fit, sp, side, z, reach=0.62, solid=True):
    """Windfang neben der Tür: Glasscheibe mit Rahmen und Stange."""
    x0 = side * sp.inner
    x1 = side * (sp.inner - reach)
    y0, y1 = sp.floor + 0.35, sp.floor + 1.45
    face(s, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], (0, 0, 1), G, both=G, mat=GLASS)
    box(s, min(x0, x1), max(x0, x1), sp.floor + 0.02, y0, z - 0.015, z + 0.015, I_SHELL)
    pole(s, sp, x1, z)
    if solid:
        fit.solids.append((min(x0, x1), max(x0, x1), z - 0.03, z + 0.03))


# ----------------------------------------------------------------------------------------------- Türblätter

def leaf(s, sp, x, side, z0, z1, rubber_at, y0=None):
    """Ein Türblatt nach den Fotos: schmaler dunkler Rahmen, hohe Scheibe bis kurz über den Boden, Gummikante an der Schließkante
    (`rubber_at` = z), gelber Griff innen, Taster außen."""
    y0 = sp.floor + 0.025 if y0 is None else y0
    y1 = sp.door_top - 0.02
    t = 0.045
    xo, xi = x, x - side * t
    fr = 0.065
    ys = sp.floor + 0.24
    x0, x1 = min(xo, xi), max(xo, xi)
    box(s, x0, x1, y0, ys, z0, z1, FRAME)
    box(s, x0, x1, y1 - fr, y1, z0, z1, FRAME)
    box(s, x0, x1, ys, y1 - fr, z0, z0 + fr, FRAME, skip=("+y", "-y"))
    box(s, x0, x1, ys, y1 - fr, z1 - fr, z1, FRAME, skip=("+y", "-y"))
    xg = (x0 + x1) / 2
    face(s, [(xg, ys, z0 + fr), (xg, ys, z1 - fr), (xg, y1 - fr, z1 - fr), (xg, y1 - fr, z0 + fr)], (side, 0, 0), G, both=G, mat=GLASS)
    d = 0.028 if rubber_at > (z0 + z1) / 2 else -0.028
    box(s, x0 - 0.006, x1 + 0.006, y0, y1, min(rubber_at - d, rubber_at), max(rubber_at - d, rubber_at), RUBBER)
    zc = (z0 + z1) / 2
    # Warnstreifen auf Augenhöhe, Taster, Griffstange innen
    for y in (sp.floor + 1.18,):
        face(s, [(xg + side * 0.004, y, z0 + fr + 0.05), (xg + side * 0.004, y, z1 - fr - 0.05), (xg + side * 0.004, y + 0.10, z1 - fr - 0.05),
                 (xg + side * 0.004, y + 0.10, z0 + fr + 0.05)], (side, 0, 0), WHITE, both=WHITE)
    zt = rubber_at - d * 1.9
    box(s, xo, xo + side * 0.012, sp.floor + 0.92, sp.floor + 1.02, zt - 0.028, zt + 0.028, col(40, 150, 70))
    tube(s, (xi - side * 0.05, sp.floor + 0.8, zc), (xi - side * 0.05, sp.floor + 1.35, zc), 0.014, I_POLE, 5)


def shut_doors(sp, side, zs):
    s = Soup()
    for zc in zs:
        w = sp.door_w / 2
        leaf(s, sp, side * (sp.hw - 0.005), side, zc - w + 0.005, zc - 0.002, zc - 0.002)
        leaf(s, sp, side * (sp.hw - 0.005), side, zc + 0.002, zc + w - 0.005, zc + 0.002)
    return s


def single_leaf(sp):
    """Das Blatt vor (−z) der Türmitte an der rechten Seite; Ursprung: Türmitte, Außenhaut. Das andere entsteht durch Spiegeln."""
    s = Soup()
    w = sp.door_w / 2
    leaf(s, sp, 0.0, 1, -w + 0.005, -0.002, -0.002)
    return s


# ----------------------------------------------------------------------------------------------- Bahn

CAB_LEN, MID_LEN = 12.6, 3.8            # zwei lange Endteile, kurzes Mittelteil (Fotos): 29,0 m je Wagen
BELLOW = 0.38                           # so weit endet der Kasten vor dem Gelenk
TRAM_PLAN = [(0.0, 0.0), (0.34, 0.025), (0.62, 0.10), (0.84, 0.28), (0.96, 0.62), (1.0, 1.10), (1.0, 1.95)]
TRAM_NOSE = 1.95
TRAM_DOORS = (5.35, 9.62)               # je Endteil zwei Doppeltüren


def bogie(s, x_in, z, far=False):
    """Drehgestell: Rahmen, zwei Achsen, vier Räder, Feder, Magnetschiene."""
    for dz in (-0.9, 0.9):
        for side in (-1, 1):
            disc(s, side * 0.80, 0.33, z + dz, 0.31, 0.13, side, tyre=STEEL, hub=RUST, sides=8 if far else 12)
        if not far:
            tube(s, (-0.8, 0.33, z + dz), (0.8, 0.33, z + dz), 0.06, DARK, 6)
    for side in (-1, 1):
        box(s, side * 0.92, side * 1.04, 0.26, 0.42, z - 1.2, z + 1.2, DARK)
        if not far:
            box(s, side * 0.94, side * 1.02, 0.10, 0.20, z - 0.42, z + 0.42, RUST)
            box(s, side * 0.90, side * 1.08, 0.42, 0.52, z - 0.2, z + 0.2, STEEL)


def lamp(s, pt, la, lb, k, u, v, r, sx, color, lift=0.02, sides=8):
    """Runde Lampe auf einer Zelle der Front."""
    p00, p10 = np.array(pt(la, k, sx)), np.array(pt(la, k + 1, sx))
    p01, p11 = np.array(pt(lb, k, sx)), np.array(pt(lb, k + 1, sx))
    c = (1 - v) * ((1 - u) * p00 + u * p10) + v * ((1 - u) * p01 + u * p11)
    ex = (p10 - p00) / np.linalg.norm(p10 - p00)
    n = np.cross(p10 - p00, p01 - p00)
    n = n / np.linalg.norm(n)
    if n[2] > 0:
        n = -n
    ey = np.cross(n, ex)
    c = c + n * lift
    for i in range(sides):
        a0, a1 = 2 * math.pi * i / sides, 2 * math.pi * (i + 1) / sides
        s.tri_list(BODY, [_wind([c, c + r * (math.cos(a0) * ex + math.sin(a0) * ey), c + r * (math.cos(a1) * ex + math.sin(a1) * ey)], n)], color=color)


def tram_cab(far=False):
    s, fit = Soup(), Fit()
    sp = TRAM
    z0 = -CAB_LEN / 2
    ze = CAB_LEN / 2 - BELLOW
    R, W, K = RED, WHITE, BLACK
    # Front nach Foto 2: roter Stoßfänger, weiße Maske mit rotem Mittelteil, hohe Scheibe, schwarzes Anzeigefeld, rote Säulen
    levels = [
        (0.12, 0.20, 0.95, [DARK]),
        (0.22, 0.06, 0.985, [R]),
        (0.62, 0.00, 1.0, [R, W, W, W, R, R]),
        (0.98, 0.02, 1.0, ["glass", "glass", "glass", R, "glass", R]),
        (2.12, 0.34, 1.0, [K, K, K, R, R, R]),
        (2.50, 0.46, 1.0, [R]),
        (2.74, 0.62, 0.985, [R]),
        (2.90, 0.92, 0.92, [R]),
        (2.98, 1.30, sp.roof_x / sp.hw, [R]),
    ]
    pt = nose(s, sp, TRAM_PLAN, levels, z0, TRAM_NOSE, far)
    # Spitze der Maske: das rote Mittelteil läuft nach unten zusammen
    for sx in (-1, 1):
        a, b, c = np.array(pt(levels[2], 0, sx)), np.array(pt(levels[3], 1, sx)), np.array(pt(levels[2], 1, sx))
        n = np.array([0, 0.0, -0.012])
        s.tri_list(BODY, [_wind([a + n, np.array(pt(levels[3], 1, sx)) + n, np.array(pt(levels[2], 1, sx)) + n], (0, 0, -1))], color=W)
        m = np.array(pt(levels[3], 1, sx)) * 0.45 + np.array(pt(levels[3], 2, sx)) * 0.55
        s.tri_list(BODY, [_wind([np.array(pt(levels[2], 1, sx)) * 0.62 + np.array(pt(levels[3], 1, sx)) * 0.38 + n, b + n, m + n], (sx * 0.2, 0, -1))], color=R)
        # je drei runde Scheinwerfer in einer Linie, darunter Rück- und Bremslicht
        for k, u in ((1, 0.62), (2, 0.18), (2, 0.72)):
            lamp(s, pt, levels[2], levels[3], k, u, 0.36, 0.062, sx, DARK, 0.016)
            lamp(s, pt, levels[2], levels[3], k, u, 0.36, 0.047, sx, HEAD, 0.024)
        patch(s, pt, levels[1], levels[2], 2, 0.20, 0.85, 0.74, 0.88, sx, REAR, 0.014)
        patch(s, pt, levels[1], levels[2], 3, 0.05, 0.40, 0.74, 0.88, sx, BRAKE, 0.014)
        patch(s, pt, levels[1], levels[2], 0, 0.0, 0.95, 0.40, 0.66, sx, RED_D, 0.008)
        if not far:
            # großer Wischer
            a = np.array(pt(levels[3], 0, sx)) * 0.55 + np.array(pt(levels[3], 1, sx)) * 0.45
            t0, t1 = np.array(pt(levels[4], 1, sx)), np.array(pt(levels[4], 2, sx))
            c = a * 0.38 + (t0 * 0.6 + t1 * 0.4) * 0.62
            q = np.array([0, 0, -0.035])
            tube(s, a + q, c + q, 0.013, K, 4)
            tube(s, c * 0.55 + a * 0.45 + q + np.array([0, -0.10, 0]), c + q + np.array([sx * 0.05, 0.22, 0.06]), 0.018, K, 4)
            # schwarze Spiegelarme
            zc = z0 + 0.92
            box(s, sx * 1.40, sx * 1.62, 2.30, 2.35, zc - 0.03, zc + 0.03, K)
            box(s, sx * 1.54, sx * 1.66, 1.82, 2.35, zc - 0.07, zc + 0.02, K)
            # Fahrertür: Fugen und Griff im roten Kopf
            for dz_ in (1.18, 1.86):
                box(s, sx * (sp.hw - 0.002), sx * (sp.hw + 0.003), 0.30, 2.40, z0 + dz_, z0 + dz_ + 0.014, RED_D)
            box(s, sx * sp.hw, sx * (sp.hw + 0.02), 1.02, 1.06, z0 + 1.24, z0 + 1.38, K)
            xs_ = sx * (sp.hw + 0.004)
            face(s, [(xs_, 1.12, z0 + 1.26), (xs_, 1.12, z0 + 1.80), (xs_, 2.06, z0 + 1.80), (xs_, 2.06, z0 + 1.26)], (sx, 0, 0), K)
    box(s, -0.28, 0.28, 0.16, 0.36, z0 - 0.02, z0 + 0.12, DARK)
    zn = z0 + TRAM_NOSE
    w = sp.door_w / 2
    d1, d2 = z0 + TRAM_DOORS[0], z0 + TRAM_DOORS[1]
    for side in (-1, 1):
        body_wall(s, sp, side, zn, d1 - w, [(z0 + 2.20, z0 + 3.28), (z0 + 3.44, z0 + 4.52)], far)
        wall(s, sp, side, d1 - w, d1 + w, "door", far, skirt=WHITE)
        body_wall(s, sp, side, d1 + w, d2 - w, [(z0 + 6.18, z0 + 7.38), (z0 + 7.58, z0 + 8.78)], far)
        wall(s, sp, side, d2 - w, d2 + w, "door", far, skirt=WHITE)
        body_wall(s, sp, side, d2 + w, ze, [(z0 + 10.46, z0 + 11.70)], far)
        # Zielanzeige als dunkles Feld oben im ersten Fenster
        box(s, side * (sp.hw - 0.01), side * (sp.hw + 0.006), 1.90, 2.14, z0 + 2.24, z0 + 3.24, BLACK)
    fit.doors += [d1, d2]
    shell(s, sp, zn, ze, far)
    zb = z0 + 3.25
    bogie(s, 0, zb, far)
    # Dachgeräte, dazwischen Blenden
    box(s, -0.80, 0.80, sp.roof - 0.02, sp.roof + 0.32, z0 + 3.0, z0 + 5.4, col(200, 203, 205))
    box(s, -0.66, 0.66, sp.roof - 0.02, sp.roof + 0.24, z0 + 6.4, z0 + 8.2, col(172, 176, 180))
    box(s, -0.80, 0.80, sp.roof - 0.02, sp.roof + 0.30, z0 + 9.2, z0 + 11.2, col(196, 199, 201))
    if not far:
        for za, zz in ((3.2, 5.2), (9.4, 11.0)):
            k = za
            while k < zz:
                box(s, -0.70, 0.70, sp.roof + 0.30, sp.roof + 0.335, z0 + k, z0 + k + 0.2, DARK)
                k += 0.42
        box(s, -0.86, -0.70, sp.roof - 0.02, sp.roof + 0.10, z0 + 5.4, ze - 0.1, STEEL)
    if far:
        return s, fit
    end_ring(s, sp, ze, 1)
    zp = z0 + 2.12
    cabin(s, fit, sp, zp, z0 + 0.95, z0)
    for side in (-1, 1):
        for k, z in enumerate((2.85, 3.68)):
            row(s, fit, sp, side, z0 + z, 1, I_CUSH if (k + (side > 0)) % 2 else I_CUSH2)
        screen(s, fit, sp, side, d1 - w - 0.10)
        screen(s, fit, sp, side, d1 + w + 0.10)
        for k, z in enumerate((6.70, 7.52, 8.34)):
            row(s, fit, sp, side, z0 + z, 1, I_CUSH if (k + (side > 0)) % 2 else I_CUSH2)
        screen(s, fit, sp, side, d2 - w - 0.10)
        rail(s, sp, side * 0.52, z0 + 2.4, ze - 0.2)
        pole(s, sp, side * 0.66, d2 + w + 0.05)
    for k, z in enumerate((10.98, 11.78)):
        row(s, fit, sp, 1, z0 + z, 1, I_CUSH if k else I_CUSH2)
    # Mehrzweckfläche: Lehne und Stange
    box(s, -sp.inner, -sp.inner + 0.10, sp.floor + 0.72, sp.floor + 0.92, z0 + 10.55, z0 + 11.95, I_CUSH2)
    tube(s, (-sp.inner + 0.07, sp.floor + 1.05, z0 + 10.5), (-sp.inner + 0.07, sp.floor + 1.05, z0 + 12.0), 0.018, I_POLE, 5)
    for x, d in ((-0.95, 10.8), (-0.95, 11.5), (0.0, 11.2), (0.0, 7.1), (0.0, 8.6), (-0.4, 5.3), (0.5, 5.6), (0.0, 3.4), (-0.5, 9.6), (0.4, 9.9)):
        fit.stands.append((x, z0 + d))
    return s, fit


def end_ring(s, sp, z, facing):
    """Stirnfläche des Kastens am Gelenk (Rahmen um den Durchgang)."""
    ix, it = 0.98, 2.30
    c = I_WALL
    zz = z
    for side in (-1, 1):
        face(s, [(side * sp.hw, sp.skirt, zz), (side * ix, sp.skirt, zz), (side * ix, sp.shoulder, zz), (side * sp.hw, sp.shoulder, zz)], (0, 0, facing), RUBBER, both=c)
    face(s, [(-sp.hw, it, zz), (sp.hw, it, zz), (sp.roof_x, sp.roof, zz), (-sp.roof_x, sp.roof, zz)], (0, 0, facing), RUBBER, both=c)


def cabin(s, fit, sp, zp, zseat, z0):
    """Fahrerraum: Trennwand bei zp, Pult vor zseat."""
    x = sp.inner
    f = sp.floor
    # Brüstung, Scheibe, Sturz
    face(s, [(-x, f, zp), (x, f, zp), (x, f + 0.95, zp), (-x, f + 0.95, zp)], (0, 0, 1), I_DARK, both=I_DARK)
    face(s, [(-x, f + 0.95, zp), (x, f + 0.95, zp), (x, f + 1.75, zp), (-x, f + 1.75, zp)], (0, 0, 1), G, both=G, mat=GLASS)
    face(s, [(-x, f + 1.75, zp), (x, f + 1.75, zp), (x, sp.wall_top, zp), (-x, sp.wall_top, zp)], (0, 0, 1), I_DARK, both=I_DARK)
    for xx in (-0.36, 0.40):
        box(s, xx - 0.025, xx + 0.025, f, f + 1.75, zp - 0.02, zp + 0.025, I_SHELL)
    box(s, 0.27, 0.33, f + 0.98, f + 1.06, zp + 0.02, zp + 0.06, I_POLE)
    # Schwarze Anzeigetafel innen (Nächster Halt)
    box(s, -0.62, 0.62, f + 1.80, f + 2.06, zp + 0.005, zp + 0.05, BLACK)
    # Boden des Fahrerraums, Pult, Sitz
    zn = z0 + 0.35
    face(s, [(-x * 0.9, f, zn), (x * 0.9, f, zn), (x, f, zp), (-x, f, zp)], (0, 1, 0), I_DARK)
    s.box(BODY, (0, f + 0.66, z0 + 0.62), (1.9, 0.10, 0.52), color=I_DARK, pitch=0.0)
    box(s, -0.95, 0.95, f, f + 0.62, z0 + 0.40, z0 + 0.62, I_DARK)
    for k in range(3):
        box(s, -0.42 + k * 0.30, -0.18 + k * 0.30, f + 0.72, f + 0.86, z0 + 0.52, z0 + 0.56, col(60, 110, 120, A_LAMP) if k == 1 else BLACK)
    box(s, -0.24, 0.24, f + 0.38, f + 0.48, zseat - 0.05, zseat + 0.40, I_DARK)
    box(s, -0.24, 0.24, f + 0.48, f + 1.15, zseat + 0.40, zseat + 0.47, I_DARK)
    fit.solids.append((-x, x, z0 - 1.0, zp + 0.05))


def tram_mid(far=False):
    """Kurzes Mittelteil zwischen den Faltenbälgen: ein schmales hohes Fenster je Seite, Drehgestell, Stromabnehmer."""
    s, fit = Soup(), Fit()
    sp = TRAM
    ze = MID_LEN / 2 - BELLOW
    for side in (-1, 1):
        body_wall(s, sp, side, -ze, ze, [(-0.34, 0.34)], far)
    shell(s, sp, -ze, ze, far)
    bogie(s, 0, 0.0, far)
    yb, ytop = sp.roof + 0.26, 5.46
    if not far:
        for sx in (-1, 1):
            for z in (-1.3, 1.1):
                tube(s, (sx * 0.5, sp.roof, z), (sx * 0.5, sp.roof + 0.24, z), 0.05, col(120, 60, 40), 6)
    for sx in (-1, 1):
        box(s, sx * 0.46, sx * 0.54, yb - 0.03, yb + 0.03, -1.4, 1.2, DARK)
    # Einholm: Unterarm nach hinten, Oberarm nach vorn zur Wippe
    knee = (0.0, yb + 1.05, 1.75)
    tube(s, (-0.46, yb, -0.95), (0.46, yb, -0.95), 0.045, DARK, 5)
    tube(s, (0, yb, -0.95), knee, 0.05, DARK, 6)
    for sx in (-1, 1):
        tube(s, (sx * 0.05, knee[1], knee[2]), (sx * 0.30, ytop - 0.08, -0.25), 0.028, DARK, 5)
    if not far:
        tube(s, (0.12, yb, -0.45), (0.02, knee[1] - 0.12, knee[2] + 0.1), 0.022, STEEL, 5)
    for z in (-0.40, -0.10):
        box(s, -0.72, 0.72, ytop - 0.05, ytop, z - 0.03, z + 0.03, DARK)
        for sx in (-1, 1):
            tube(s, (sx * 0.72, ytop - 0.03, z), (sx * 0.92, ytop - 0.20, z), 0.022, DARK, 4)
    if far:
        return s, fit
    end_ring(s, sp, ze, 1)
    end_ring(s, sp, -ze, -1)
    for side in (-1, 1):
        row(s, fit, sp, side, -0.72, -1, I_CUSH2)
        row(s, fit, sp, side, 0.72, 1, I_CUSH)
        rail(s, sp, side * 0.52, -ze + 0.1, ze - 0.1, straps=False)
    fit.stands.append((0.0, 0.0))
    return s, fit


def bellows():
    """Faltenbalg, 2 × BELLOW lang, um den Ursprung; `transit_vehicle.gd` knickt ihn im Shader (z = Anteil −1..1 mal halbe Länge)."""
    s = Soup()
    sp = TRAM
    n = 9
    L = BELLOW + 0.01

    def ring(k):
        z = -L + 2 * L * k / n
        inset = 0.03 if k % 2 == 0 else 0.11
        hw, top = sp.hw - inset, sp.roof - inset
        return [(hw, sp.skirt + 0.06 + inset * 0.5, z), (hw, sp.shoulder, z), (sp.roof_x - inset * 0.5, top, z), (-sp.roof_x + inset * 0.5, top, z),
                (-hw, sp.shoulder, z), (-hw, sp.skirt + 0.06 + inset * 0.5, z)]

    c_out, c_out2 = BELLOW_L, BELLOW_D
    for k in range(n):
        a, b = ring(k), ring(k + 1)
        for i in range(5):
            m = (np.array(a[i]) + np.array(a[i + 1])) / 2 - np.array([0, 1.5, 0])
            m[2] = 0
            face(s, [a[i], a[i + 1], b[i + 1], b[i]], m, c_out if k % 2 else c_out2, both=col(120, 122, 126, A_IN) if k % 2 else col(92, 94, 98, A_IN))
    # Innenverkleidung des Durchgangs und Drehscheibe im Boden
    f = sp.floor
    r = 0.98
    seg = 14
    pts = [(math.cos(2 * math.pi * k / seg) * r, math.sin(2 * math.pi * k / seg) * min(r, L)) for k in range(seg)]
    for k in range(seg):
        p, q = pts[k], pts[(k + 1) % seg]
        s.tri_list(BODY, [_wind([(0, f + 0.002, 0), (p[0], f + 0.002, p[1]), (q[0], f + 0.002, q[1])], (0, 1, 0))], color=I_SHELL)
    face(s, [(-1.36, f - 0.012, -L), (1.36, f - 0.012, -L), (1.36, f - 0.012, L), (-1.36, f - 0.012, L)], (0, 1, 0), I_DARK, both=BLACK)
    return s


# ----------------------------------------------------------------------------------------------- Bus

BUS_LEN = 12.0
BUS_PLAN = [(0.0, 0.0), (0.40, 0.02), (0.74, 0.07), (0.91, 0.17), (0.98, 0.34), (1.0, 0.62)]
BUS_NOSE = 0.62
BUS_AXLES = (2.72, 8.60)
BUS_DOORS = (1.36, 5.90, 9.98)
WHEEL_R = 0.48


def bus(far=False):
    s, fit = Soup(), Fit()
    sp = BUS
    z0 = -BUS_LEN / 2
    ze = BUS_LEN / 2
    R, W, K = RED, WHITE, BLACK
    levels = [
        (0.24, 0.10, 0.96, [DARK]),
        (0.40, 0.02, 1.0, [R]),
        (0.86, 0.00, 1.0, [K]),
        (0.98, 0.01, 1.0, ["glass", "glass", "glass", "glass", "glass"]),
        (2.22, 0.13, 1.0, [K]),
        (2.62, 0.18, 0.995, [W]),
        (2.84, 0.30, 0.94, [GREY]),
        (2.98, 0.55, sp.roof_x / sp.hw, [GREY]),
    ]
    pt = nose(s, sp, BUS_PLAN, levels, z0, BUS_NOSE, far, "bus")
    for sx in (-1, 1):
        patch(s, pt, levels[1], levels[2], 1, 0.62, 1.0, 0.22, 0.78, sx, K)
        patch(s, pt, levels[1], levels[2], 2, 0.0, 0.95, 0.22, 0.78, sx, K)
        patch(s, pt, levels[1], levels[2], 1, 0.70, 0.98, 0.34, 0.66, sx, HEAD, 0.02)
        patch(s, pt, levels[1], levels[2], 2, 0.08, 0.72, 0.34, 0.66, sx, HEAD, 0.02)
        patch(s, pt, levels[0], levels[1], 2, 0.1, 0.8, 0.25, 0.75, sx, STEEL)
        if not far:
            a = np.array(pt(levels[3], 0, sx)) * 0.2 + np.array(pt(levels[3], 1, sx)) * 0.8
            b = np.array(pt(levels[4], 0, sx)) * 0.6 + np.array(pt(levels[4], 1, sx)) * 0.4
            tube(s, a + np.array([0, 0.02, -0.03]), a * 0.35 + b * 0.65 + np.array([0, 0, -0.03]), 0.012, K, 4)
            # Spiegelarme
            zz = z0 - 0.02
            box(s, sx * 1.18, sx * 1.42, 2.46, 2.52, zz - 0.05, zz + 0.10, K)
            box(s, sx * 1.36, sx * 1.50, 2.02, 2.50, zz - 0.05, zz + 0.04, K)
            face(s, [(sx * 1.38, 2.06, zz + 0.045), (sx * 1.48, 2.06, zz + 0.045), (sx * 1.48, 2.42, zz + 0.045), (sx * 1.38, 2.42, zz + 0.045)], (0, 0, 1), col(150, 165, 175))
    w = sp.door_w / 2
    zn = z0 + BUS_NOSE
    zr = ze - 0.30                       # Beginn der Heckrundung
    ax0, ax1 = z0 + BUS_AXLES[0], z0 + BUS_AXLES[1]
    d1, d2, d3 = (z0 + d for d in BUS_DOORS)
    arch0, arch1 = (ax0, 0.60, 1.0, True), (ax1, 0.60, 1.0, True)
    # rechts: drei Türen
    wall(s, sp, 1, zn, d1 - w, "win", far)
    wall(s, sp, 1, d1 - w, d1 + w, "door", far)
    wall(s, sp, 1, d1 + w, d2 - w, "win", far, posts=(d1 + w + 0.03, z0 + 3.55, d2 - w - 0.03), arch=arch0)
    wall(s, sp, 1, d2 - w, d2 + w, "door", far)
    wall(s, sp, 1, d2 + w, d3 - w, "win", far, posts=(d2 + w + 0.03, z0 + 7.95, d3 - w - 0.03), arch=arch1)
    wall(s, sp, 1, d3 - w, d3 + w, "door", far)
    wall(s, sp, 1, d3 + w, zr, "solid", far)
    # links: durchgehend
    wall(s, sp, -1, zn, z0 + 1.85, "win", far, posts=(z0 + 1.82,))
    wall(s, sp, -1, z0 + 1.85, z0 + 5.2, "win", far, posts=(z0 + 3.55, z0 + 5.17), arch=arch0)
    wall(s, sp, -1, z0 + 5.2, z0 + 7.3, "win", far, posts=(z0 + 6.70,))
    wall(s, sp, -1, z0 + 7.3, z0 + 10.0, "win", far, posts=(z0 + 8.30, z0 + 9.95), arch=arch1)
    wall(s, sp, -1, z0 + 10.0, zr, "win", far, posts=(z0 + 11.4,))
    fit.doors += [d1, d2, d3]
    shell(s, sp, zn, zr, far)
    # Heck: gerundete Ecken, Scheibe, Motorklappe, Lichter
    hx = sp.hw - 0.16
    for side in (-1, 1):
        for y0, y1, c in ((0.24, 0.42, DARK), (0.42, 1.02, R), (1.02, 2.24, K), (2.24, 2.66, W)):
            face(s, [(side * sp.hw, y0, zr), (side * hx, y0, ze), (side * hx, y1, ze), (side * sp.hw, y1, zr)], (side, 0, 1), c)
        face(s, [(side * sp.hw, 2.66, zr), (side * hx, 2.66, ze), (side * (sp.roof_x - 0.05), 2.98, ze - 0.12), (side * sp.roof_x, 2.98, zr)], (side, 1, 0.5), GREY)
        # Rücklichter hochkant
        xl = side * (hx - 0.10)
        for y0, y1, c in ((0.62, 0.92, REAR), (0.96, 1.16, BRAKE), (1.20, 1.32, col(230, 140, 20))):
            box(s, xl - 0.07, xl + 0.07, y0, y1, ze - 0.01, ze + 0.025, c)
    face(s, [(-hx, 0.24, ze), (hx, 0.24, ze), (hx, 0.42, ze), (-hx, 0.42, ze)], (0, 0, 1), DARK)
    face(s, [(-hx, 0.42, ze), (hx, 0.42, ze), (hx, 1.42, ze), (-hx, 1.42, ze)], (0, 0, 1), R)
    face(s, [(-hx, 1.42, ze), (hx, 1.42, ze), (hx, 2.24, ze), (-hx, 2.24, ze)], (0, 0, 1), K)
    face(s, [(-hx, 2.24, ze), (hx, 2.24, ze), (hx, 2.66, ze), (-hx, 2.66, ze)], (0, 0, 1), W)
    face(s, [(-hx, 2.66, ze), (hx, 2.66, ze), (sp.roof_x - 0.05, 2.98, ze - 0.12), (-sp.roof_x + 0.05, 2.98, ze - 0.12)], (0, 0.5, 1), W)
    face(s, [(-sp.roof_x, 2.98, zr), (sp.roof_x, 2.98, zr), (sp.roof_x - 0.05, 2.98, ze - 0.12), (-sp.roof_x + 0.05, 2.98, ze - 0.12)], (0, 1, 0), GREY)
    if not far:
        for k in range(6):
            box(s, -0.62, 0.62, 0.60 + k * 0.10, 0.64 + k * 0.10, ze - 0.005, ze + 0.012, DARK)
        box(s, -0.26, 0.26, 1.24, 1.37, ze, ze + 0.012, WHITE)
    # Dachgeräte
    box(s, -0.78, 0.78, sp.roof - 0.02, sp.roof + 0.22, z0 + 3.2, z0 + 5.6, col(206, 208, 210))
    box(s, -0.70, 0.70, sp.roof - 0.02, sp.roof + 0.26, z0 + 7.4, z0 + 10.6, col(190, 194, 198))
    if not far:
        for z in (1.6, 6.5):
            box(s, -0.32, 0.32, sp.roof - 0.01, sp.roof + 0.05, z0 + z, z0 + z + 0.7, STEEL)
    if far:
        for a in (ax0, ax1):
            for side in (-1, 1):
                disc(s, side * (sp.hw - 0.17), WHEEL_R, a, WHEEL_R, 0.28, side, sides=10)
        return s, fit
    # seitliche Anzeige über dem Fenster hinter der ersten Tür, kleine Anzeige am Heck
    box(s, sp.hw, sp.hw + 0.012, 2.30, 2.58, z0 + 2.75, z0 + 4.35, BLACK)
    box(s, 0.50, 0.92, 1.86, 2.18, ze, ze + 0.008, BLACK)
    # Innen: Heckwand mit hoher Rückbank, Motorpodest
    pz = z0 + 10.75
    pb = 0.42
    zi = ze - 0.34
    face(s, [(-sp.inner, sp.floor + pb, pz), (sp.inner, sp.floor + pb, pz), (sp.inner, sp.floor + pb, zi), (-sp.inner, sp.floor + pb, zi)], (0, 1, 0), I_FLOOR)
    face(s, [(-sp.inner, sp.floor, pz), (sp.inner, sp.floor, pz), (sp.inner, sp.floor + pb, pz), (-sp.inner, sp.floor + pb, pz)], (0, 0, -1), I_YEL)
    face(s, [(-sp.inner, sp.floor, zi), (sp.inner, sp.floor, zi), (sp.inner, sp.wall_top, zi), (-sp.inner, sp.wall_top, zi)], (0, 0, -1), I_WALL)
    face(s, [(-0.9, 1.45, zi - 0.01), (0.9, 1.45, zi - 0.01), (0.9, 2.2, zi - 0.01), (-0.9, 2.2, zi - 0.01)], (0, 0, -1), I_DARK)
    for k in range(5):
        seat(s, fit, sp, -0.92 + 0.46 * k, zi - 0.32, 1, I_CUSH if k % 2 else I_CUSH2, pb)
    fit.solids.append((-sp.inner, sp.inner, pz - 0.02, ze))
    # Radkästen innen mit Sitzen darauf bzw. Ablage
    for a, sides in ((ax0, (-1, 1)), (ax1, (-1, 1))):
        for side in sides:
            box(s, side * (sp.inner - 0.44), side * sp.inner, sp.floor, sp.floor + 0.62, a - 0.56, a + 0.56, I_SHELL, skip=("-y", "+x" if side > 0 else "-x"))
            fit.solids.append((min(side * (sp.inner - 0.44), side * sp.inner), max(side * (sp.inner - 0.44), side * sp.inner), a - 0.58, a + 0.58))
    # Fahrerplatz: Trennwand hinter dem Sitz links, Kassentisch, Pult
    zp = z0 + 2.02
    xd = -0.30
    face(s, [(-sp.inner, sp.floor, zp), (xd, sp.floor, zp), (xd, sp.floor + 1.25, zp), (-sp.inner, sp.floor + 1.25, zp)], (0, 0, 1), I_DARK, both=I_DARK)
    face(s, [(-sp.inner, sp.floor + 1.25, zp), (xd, sp.floor + 1.25, zp), (xd, sp.floor + 1.9, zp), (-sp.inner, sp.floor + 1.9, zp)], (0, 0, 1), G, both=G, mat=GLASS)
    pole(s, sp, xd, zp)
    box(s, xd - 0.05, xd, sp.floor, sp.floor + 0.95, z0 + 0.95, zp, I_DARK)
    box(s, -1.12, xd + 0.05, sp.floor + 0.95, sp.floor + 1.0, z0 + 0.62, z0 + 0.98, I_DARK)
    box(s, -1.12, 0.2, sp.floor, sp.floor + 0.72, z0 + 0.25, z0 + 0.50, I_DARK)
    box(s, -1.02, -0.38, sp.floor + 0.72, sp.floor + 0.92, z0 + 0.36, z0 + 0.44, BLACK)
    # Lenkrad
    seg = 12
    cx, cy, cz, rr = -0.72, sp.floor + 0.88, z0 + 0.72, 0.23
    for k in range(seg):
        a0, a1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
        tube(s, (cx + rr * math.cos(a0), cy + rr * math.sin(a0) * 0.35, cz + rr * math.sin(a0) * 0.93),
             (cx + rr * math.cos(a1), cy + rr * math.sin(a1) * 0.35, cz + rr * math.sin(a1) * 0.93), 0.017, BLACK, 4)
    box(s, cx - 0.23, cx + 0.23, sp.floor + 0.40, sp.floor + 0.50, z0 + 1.12, z0 + 1.55, I_DARK)
    box(s, cx - 0.23, cx + 0.23, sp.floor + 0.50, sp.floor + 1.2, z0 + 1.55, z0 + 1.62, I_DARK)
    face(s, [(-1.1, sp.floor, z0 + 0.2), (1.1, sp.floor, z0 + 0.2), (sp.inner, sp.floor, zn), (-sp.inner, sp.floor, zn)], (0, 1, 0), I_FLOOR)
    fit.solids.append((-sp.inner, xd + 0.02, z0 - 0.5, zp + 0.04))
    fit.solids.append((-sp.inner, sp.inner, z0 - 0.5, z0 + 0.52))
    # Anzeige innen
    box(s, -0.50, 0.50, sp.ceil - 0.26, sp.ceil - 0.02, z0 + 2.10, z0 + 2.16, BLACK)
    # Sitze
    for k, z in enumerate((3.95, 4.77)):
        row(s, fit, sp, -1, z0 + z, 1, I_CUSH if k % 2 else I_CUSH2)
    row(s, fit, sp, 1, z0 + 3.95, 1, I_CUSH)
    row(s, fit, sp, 1, z0 + 4.77, 1, I_CUSH2)
    # Mehrzweckfläche gegenüber der Mitteltür: Lehne und Stange
    box(s, -sp.inner, -sp.inner + 0.10, sp.floor + 0.72, sp.floor + 0.92, z0 + 5.35, z0 + 6.75, I_CUSH2)
    tube(s, (-sp.inner + 0.07, sp.floor + 1.05, z0 + 5.3), (-sp.inner + 0.07, sp.floor + 1.05, z0 + 6.8), 0.018, I_POLE, 5)
    for k, z in enumerate((7.45, 9.72)):
        row(s, fit, sp, -1, z0 + z, 1, I_CUSH if k % 2 else I_CUSH2)
    row(s, fit, sp, 1, z0 + 7.45, 1, I_CUSH)
    screen(s, fit, sp, 1, d2 - w - 0.10, 0.55)
    screen(s, fit, sp, 1, d2 + w + 0.10, 0.55)
    screen(s, fit, sp, 1, d3 - w - 0.06, 0.55)
    screen(s, fit, sp, 1, d1 + w + 0.06, 0.45)
    for side in (-1, 1):
        rail(s, sp, side * 0.40, z0 + 2.6, z0 + 10.6)
    for x, z in ((0.55, d1 + 0.75), (-0.34, d2 - 0.4), (0.62, d2), (-0.34, d3), (0.62, d3 + 0.5)):
        pole(s, sp, x, z)
    for x, d in ((0.0, 2.6), (0.25, 3.4), (-0.85, 5.6), (-0.85, 6.3), (0.0, 6.9), (0.2, 7.9), (0.0, 9.0), (-0.1, 10.3)):
        fit.stands.append((x, z0 + d))
    return s, fit


def bus_wheel():
    s = Soup()
    disc(s, 0, 0, 0, WHEEL_R, 0.28, 1, sides=16)
    return s


# ----------------------------------------------------------------------------------------------- Ausgabe

def layout_part(fit, sp, front, length, flip):
    """Teil-Koordinaten → Fahrzeug (x, d)."""
    k = -1.0 if flip else 1.0

    def m(x, z):
        return round(k * x, 3), round(front + length / 2 + k * z, 3)

    out = {"doors": [], "seats": [], "stands": [], "solids": []}
    for z in fit.doors:
        out["doors"].append(m(0, z)[1])
    for x, z, f, base in fit.seats:
        xx, d = m(x, z)
        out["seats"].append([xx, d, int(f * k), round(base, 2)])
    for x, z in fit.stands:
        out["stands"].append(list(m(x, z)))
    for x0, x1, a, b in fit.solids:
        p, q = m(x0, a), m(x1, b)
        out["solids"].append([min(p[0], q[0]), max(p[0], q[0]), min(p[1], q[1]), max(p[1], q[1])])
    return out


def merge(parts):
    out = {"doors": [], "seats": [], "stands": [], "solids": []}
    for p in parts:
        for k in out:
            out[k] += p[k]
    out["doors"].sort()
    return out


def base(sp):
    return {"hw": sp.hw, "inner": sp.inner, "floor": sp.floor, "ceil": sp.ceil, "door_w": sp.door_w, "door_top": sp.door_top}


def write(name, near, far=None, shut=None, node="Body"):
    root = Node(name)
    root.add(Node(node, near.primitives()))
    if shut is not None:
        root.add(Node("ShutL", shut[0].primitives()) if shut[0].mats else Node("ShutL"))
        root.add(Node("ShutR", shut[1].primitives()))
    if far is not None:
        root.add(Node("Far", far.primitives()))
    path = OUT / f"{name}.glb"
    size = Writer().write(path, [root], separate=False)
    tris = [sum(len(p.index) // 3 for p in n.mesh) if n.mesh else 0 for n in root.children]
    print(f"{path.name}: {size / 1024:.0f} KB, Dreiecke {dict(zip([n.name for n in root.children], tris))}")


def main():
    cab, cab_fit = tram_cab()
    mid, mid_fit = tram_mid()
    b, bus_fit = bus()
    write("tram_nf_cab", cab, tram_cab(True)[0], (shut_doors(TRAM, -1, cab_fit.doors), shut_doors(TRAM, 1, cab_fit.doors)))
    write("tram_nf_mid", mid, tram_mid(True)[0], (shut_doors(TRAM, -1, mid_fit.doors), shut_doors(TRAM, 1, mid_fit.doors)))
    write("bus_solo", b, bus(True)[0], (Soup(), shut_doors(BUS, 1, bus_fit.doors)))
    write("transit_leaf_tram", single_leaf(TRAM))
    write("transit_leaf_bus", single_leaf(BUS))
    write("transit_bellows", bellows())
    write("transit_wheel", bus_wheel())
    t = base(TRAM)
    t["len"] = round(2 * CAB_LEN + MID_LEN, 3)
    t["parts"] = [{"model": "tram_nf_cab", "front": 0.0, "len": CAB_LEN, "flip": False},
                  {"model": "tram_nf_mid", "front": CAB_LEN, "len": MID_LEN, "flip": False},
                  {"model": "tram_nf_cab", "front": round(CAB_LEN + MID_LEN, 3), "len": CAB_LEN, "flip": True}]
    t["joints"] = [CAB_LEN, round(CAB_LEN + MID_LEN, 3)]
    t["bellow"] = BELLOW
    t["door_sides"] = [-1, 1]
    t.update(merge([layout_part(cab_fit, TRAM, 0.0, CAB_LEN, False), layout_part(mid_fit, TRAM, CAB_LEN, MID_LEN, False),
                    layout_part(cab_fit, TRAM, CAB_LEN + MID_LEN, CAB_LEN, True)]))
    # Durchgang am Gelenk schmaler als der Wagen
    for j in t["joints"]:
        for side in (-1, 1):
            t["solids"].append([min(side * 0.96, side * 1.4), max(side * 0.96, side * 1.4), round(j - BELLOW - 0.02, 3), round(j + BELLOW + 0.02, 3)])
    t["driver"] = [0.0, 1.12]
    t["side_sign"] = [2.74, 2.02]
    bb = base(BUS)
    bb["len"] = BUS_LEN
    bb["parts"] = [{"model": "bus_solo", "front": 0.0, "len": BUS_LEN, "flip": False}]
    bb["joints"] = []
    bb["door_sides"] = [1]
    bb["axles"] = list(BUS_AXLES)
    bb["wheel_r"] = WHEEL_R
    bb["driver"] = [-0.72, 1.32]
    bb["side_sign"] = [3.55, 2.44]
    bb.update(merge([layout_part(bus_fit, BUS, 0.0, BUS_LEN, False)]))
    LAYOUT.write_text(json.dumps({"tram": t, "bus": bb}, ensure_ascii=False, separators=(",", ":")) + "\n")
    print("Türen Bahn", t["doors"], "Sitze", len(t["seats"]), "· Türen Bus", bb["doors"], "Sitze", len(bb["seats"]))


if __name__ == "__main__":
    main()
