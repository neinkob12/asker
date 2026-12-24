"""Bewegliche Teile der Dienstwagen, Zustelldienst, Minibagger und Baustelle (assets/betrieb/betrieb.glb), aufgerufen von `build_betrieb.py`.

Je Teil ein Knoten (Kennung in `BUILD`), Ursprung = Drehpunkt bzw. Standfläche. Meter, y hoch, vorn -Z. Farben linear in den Ecken, keine
Texturen, keine Marken. `points()` sammelt, wo jedes Teil am Wagen sitzt, wie weit es sich bewegt und wo man anfasst oder steht.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from betrieb_base import KIT_MATS, Material, Node, P, Polygon, Writer, box, catmull, facing, lerp, lin, loft, pipe, plain_box, rbox, revolve, rot_x, rot_y, rot_z, rounded, softbox, strap, triangulate, unary_union  # noqa: F401
from betrieb_wagen import (AB_BASE, AB_DECK, KM_BRUSH, KO_DOOR_Z, KO_FLOOR, KO_HINGE, KO_OPEN, KO_TOP, MW_HINGE, MW_OPEN, MW_STEP, Abschlepper, Kehrmaschine,
                           Koffer, Muellwagen)

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/betrieb"
POINTS = ROOT / "data/betrieb_points.json"

MATS = dict(KIT_MATS)
MATS["lamp"] = Material("lamp", (1.0, 0.55, 0.06, 1), 0.0, 0.2, emissive=(1.0, 0.42, 0.03))
MATS["light"] = Material("light", (0.95, 0.97, 1.0, 1.0), 0.0, 0.3)
MATS["glass"] = Material("glass", (0.045, 0.06, 0.075, 1.0), 0.0, 0.06)
WHITE, LIGHT, MID, DARK, BLACK = (1, 1, 1), lin("#c9cdd0"), lin("#8b9196"), lin("#2a2d31"), lin("#141518")
STEEL, ALU, YELLOW, RED = lin("#c3c8cd"), lin("#b4b9be"), lin("#efb916"), lin("#c4170f")
GREASE, CARD, TAPE = lin("#3a3d41"), lin("#b98a56"), lin("#d8b98a")
CONCRETE = lin("#9b9a95")


def part(name):
    return P(name, MATS)


# ------------------------------------------------------------------ Müllwagen
MW_LIP = (0.0, -0.36, 0.10)                  # wo der Kragen der Tonne aufliegt, vom Scharnier aus
MW_BIN = (0.0, -MW_HINGE[1], 0.52)           # Ursprung der Tonne (Mitte Boden) vom Scharnier aus, solange sie am Boden steht
MW_TILT = -128.0


def mw_schuettung():
    p = part("MW_Schuettung")
    p.tube("metal", [(-0.77, 0, 0), (0.77, 0, 0)], 0.040, GREASE, 12)
    for x in (0.70,):
        p.rev("metal", [(-0.045, 0), (-0.045, 0.065), (0.045, 0.065), (0.045, 0)], (x, 0, 0), "x", DARK, 14, mirror=True)
    arm = [(0, 0.055, -0.045), (0, 0.055, 0.045), (0, -0.20, 0.075), (0, -0.62, 0.055), (0, -0.62, -0.005), (0, -0.20, -0.035)]
    for x in (0.36,):
        a = [(x - 0.03, y, z) for _, y, z in arm]
        b = [(x + 0.03, y, z) for _, y, z in arm]
        p.add("metal", loft([a, b]), GREASE, 30, mirror=True)
    ly, lz = MW_LIP[1], MW_LIP[2]
    p.box("metal", (0, ly - 0.10, 0.070), (0.86, 0.24, 0.022), GREASE, 0.006)                 # Schild hinter dem Kamm
    p.box("metal", (0, ly - 0.055, lz - 0.012), (0.84, 0.05, 0.022), YELLOW, 0.006)            # Kammleiste
    for k in range(9):                                                                          # Zinken greifen unter den Kragen
        x = lerp(-0.36, 0.36, k / 8)
        ring = lambda y, w, z0, z1: [(x - w, y, z0), (x + w, y, z0), (x + w, y, z1), (x - w, y, z1)]  # noqa: E731,B023
        p.add("metal", loft([ring(ly - 0.07, 0.020, lz - 0.02, lz + 0.004), ring(ly - 0.012, 0.018, lz - 0.014, lz + 0.010), ring(ly + 0.006, 0.010, lz - 0.002, lz + 0.012)]), YELLOW, 30)
    p.box("metal", (0, -0.60, 0.030), (0.80, 0.07, 0.05), GREASE, 0.012)
    p.box("rubber", (0, -0.60, 0.105), (0.52, 0.10, 0.10), BLACK, 0.02)                        # Anschlag für den Bauch der Tonne
    for x in (0.18,):
        p.tube("metal", [(x, -0.03, 0.055), (x, -0.36, 0.072)], 0.022, BLACK, 8, mirror=True)
        p.tube("metal", [(x, -0.33, 0.070), (x, -0.56, 0.055)], 0.012, STEEL, 6, mirror=True)
    p.box("metal", (0, -0.015, 0.045), (0.50, 0.05, 0.04), GREASE, 0.008)
    for x in (0.435,):                                                                          # Klemmbacken
        p.box("metal", (x, ly + 0.04, lz + 0.01), (0.03, 0.12, 0.08), YELLOW, 0.008, mirror=True)
        p.box("metal", (x, ly - 0.05, lz - 0.01), (0.03, 0.10, 0.06), GREASE, 0.004, mirror=True)
    for x in (0.70,):
        p.box("reflect", (x - 0.30, -0.60, 0.0565), (0.10, 0.04, 0.003), RED, 0, mirror=True)
    return p


def leuchte():
    p = part("MW_Leuchte")
    p.rev("plastic", [(-0.002, 0), (-0.002, 0.090), (0.036, 0.086), (0.044, 0.078)], (0, 0, 0), "y", BLACK, 18, 40)
    p.rev("lamp", [(0.040, 0.079), (0.060, 0.080), (0.125, 0.077), (0.150, 0.062), (0.166, 0.034), (0.170, 0)], (0, 0, 0), "y", WHITE, 18, 60)
    for k in range(9):                                                                         # senkrechte Riffeln der Linse
        a = math.tau * k / 9
        p.tube("lamp", [(0.0795 * math.cos(a), 0.05, 0.0795 * math.sin(a)), (0.0770 * math.cos(a), 0.125, 0.0770 * math.sin(a))], 0.0045, (0.8, 0.8, 0.8), 4)
    return p


# ------------------------------------------------------------------ Kehrmaschine
def km_besen():
    p = part("KM_Besen")
    p.rev("plastic", [(0.150, 0), (0.150, 0.215), (0.165, 0.225), (0.190, 0.220), (0.205, 0.150), (0.215, 0.060), (0.300, 0.055), (0.305, 0.0)], (0, 0, 0), "y", YELLOW, 20, 40)
    for k in range(5):
        a = math.tau * k / 5
        p.rev("metal", [(0.196, 0.014), (0.212, 0.013), (0.214, 0)], (0.105 * math.cos(a), 0, 0.105 * math.sin(a)), "y", STEEL, 6, 30)
    n = 44
    t, cols = [], []
    for row, (r0, r1, y0) in enumerate(((0.205, 0.375, 0.178), (0.150, 0.300, 0.155))):
        for k in range(n):
            a0 = math.tau * (k + 0.5 * row) / n
            a1 = a0 + math.tau / n * 0.96
            tw = 0.10                                                                           # Borsten stehen schräg zur Drehung
            u = lambda a, r, y: (r * math.cos(a), y, r * math.sin(a))  # noqa: E731
            jag = 0.012 * ((k * 7) % 5) / 4
            q = [u(a0, r0, y0), u(a1, r0, y0), u(a1 + tw, lerp(r0, r1, 0.62), y0 * 0.45), u(a0 + tw, lerp(r0, r1, 0.62), y0 * 0.45),
                 u(a1 + tw * 1.5, r1 - jag, 0.004 + jag * 0.3), u(a0 + tw * 1.5, r1 - jag, 0.004)]
            t += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]], [q[3], q[2], q[4]], [q[3], q[4], q[5]]], (math.cos(a0), 0.7, math.sin(a0)))
            c = lin(("#4a4c4e", "#6d6a5e", "#2f3133")[(k * 5 + row) % 3])
            cols += [[c] * 3] * 2 + [[c, c, tuple(v * 1.5 for v in c)]] * 2
    p.mesh.tris(MATS["sheet"], t, np.array(cols, float), 25)
    return p


# ------------------------------------------------------------------ Kofferwagen
DOOR_H = KO_TOP - KO_FLOOR - 0.01


def ko_rolltor():
    """Geschlossenes Rolltor, Ursprung an der Oberkante: `scale.y` verkürzt es nach oben, oder ganz verschieben und über der Kante abschneiden."""
    p = part("KO_Rolltor")
    w, n = KO_OPEN - 0.012, 14
    h = (DOOR_H - 0.06) / n
    t, cols = [], []
    skin, seam = lin("#d5d8da"), lin("#74797d")
    for k in range(n):
        y1 = -h * k
        rows = [(y1, -0.006), (y1 - 0.012, 0.0), (y1 - h * 0.5, 0.004), (y1 - h + 0.012, 0.0), (y1 - h, -0.006)]
        for i, ((ya, za), (yb, zb)) in enumerate(zip(rows, rows[1:])):
            t += facing([[(-w, ya, za), (w, ya, za), (w, yb, zb)], [(-w, ya, za), (w, yb, zb), (-w, yb, zb)]], (0, 0, 1))
            cols += [[seam if i in (0, 3) else skin] * 3] * 2
    p.mesh.tris(MATS["plastic"], t, np.array(cols, float), 0)
    back = facing([[(-w, 0, -0.012), (w, 0, -0.012), (w, -DOOR_H + 0.05, -0.012)], [(-w, 0, -0.012), (w, -DOOR_H + 0.05, -0.012), (-w, -DOOR_H + 0.05, -0.012)]], (0, 0, -1))
    p.add("plastic", back, lin("#a9adaf"), 0)
    p.box("metal", (0, -DOOR_H + 0.035, -0.002), (2 * w, 0.07, 0.030), MID, 0.006)
    p.box("rubber", (0, -DOOR_H + 0.004, -0.002), (2 * w, 0.010, 0.022), BLACK, 0)
    yg = -DOOR_H + 0.16
    p.box("metal", (0, yg, 0.004), (0.24, 0.10, 0.010), GREASE, 0.004)                          # Schloss mit Drehgriff
    p.tube("metal", catmull([(-0.075, yg, 0.006), (-0.070, yg, 0.036), (0, yg, 0.042), (0.070, yg, 0.036), (0.075, yg, 0.006)], 3), 0.009, STEEL, 6)
    p.tube("cloth", [(-0.45, -DOOR_H + 0.065, 0.010), (-0.45, -DOOR_H - 0.10, 0.014)], 0.010, DARK, 5)   # Zugschlaufe
    return p


def ko_buehne():
    """Ladebordwand, Ursprung im Scharnier auf Höhe der Ladefläche. Waagerecht bei 0°, hochgeklappt bei -90° um X."""
    p = part("KO_Buehne")
    w, L = 1.10, 1.60
    z0 = 0.020
    side = [(z0, 0.0), (z0, -0.055), (z0 + 0.25, -0.055), (L - 0.02, -0.018), (L, -0.004), (L, 0.0)]
    p.add("metal", loft([[(-w, y, z) for z, y in side], [(w, y, z) for z, y in side]]), ALU, 20)
    p.quad = None
    for k in range(15):                                                                         # Riffelung oben, dunkler Rand
        z = lerp(z0 + 0.10, L - 0.16, k / 14)
        p.add("metal", facing([[(-w + 0.08, 0.0013, z), (w - 0.08, 0.0013, z), (w - 0.08, 0.0013, z + 0.03)], [(-w + 0.08, 0.0013, z), (w - 0.08, 0.0013, z + 0.03), (-w + 0.08, 0.0013, z + 0.03)]], (0, 1, 0)), MID, 0)
    for x in (-w + 0.035, w - 0.035):
        p.box("plastic", (x, 0.0015, (z0 + L) / 2), (0.05, 0.004, L - z0 - 0.10), YELLOW, 0)
    k0 = np.linspace(-w, w, 12)
    for i, (a, b) in enumerate(zip(k0, k0[1:])):
        p.box("plastic", ((a + b) / 2, 0.001, L - 0.055), (b - a, 0.004, 0.07), RED if i % 2 else WHITE, 0)
    for x in (-0.8, -0.27, 0.27, 0.8):                                                         # Längsrippen unten (hochgeklappt außen)
        ring = [(z0 + 0.02, -0.05), (z0 + 0.02, -0.085), (z0 + 0.35, -0.085), (L - 0.12, -0.030), (L - 0.12, -0.012)]
        p.add("metal", loft([[(x - 0.022, y, z) for z, y in ring], [(x + 0.022, y, z) for z, y in ring]]), MID, 20)
    p.tube("metal", [(-1.09, -0.028, 0), (1.09, -0.028, 0)], 0.026, GREASE, 12)
    p.box("metal", (0, -0.028, 0.016), (1.9, 0.045, 0.03), GREASE, 0)
    for x in (-0.55, 0.55):                                                                    # Warnblinker der Plattform
        p.box("lamp", (x, 0.004, L - 0.13), (0.07, 0.010, 0.05), WHITE, 0.003)
    return p


def ko_schlitten():
    """Schlitten an den Säulen: fährt mit der Bühne auf und ab, dreht sich aber nicht mit. Ursprung wie KO_Buehne."""
    p = part("KO_Schlitten")
    for s in (-1, 1):
        p.box("metal", (s * 1.145, 0.13, -0.008), (0.13, 0.42, 0.024), GREASE, 0.006)
        p.box("metal", (s * 1.210, 0.13, -0.045), (0.014, 0.42, 0.09), GREASE, 0)
        p.box("metal", (s * 1.120, -0.028, 0.004), (0.05, 0.085, 0.07), DARK, 0.012)
        p.rev("metal", [(-0.022, 0), (-0.022, 0.034), (0.022, 0.034), (0.022, 0)], (s * 1.170, -0.028, 0.012), "x", STEEL, 10, 30)
    return p


# ------------------------------------------------------------------ Abschlepper: Ladekran
AB_TOP = (0.0, 1.72, 0.0)
AB_L1, AB_L2, AB_L3 = 2.16, 1.94, 1.30
AB_KNEE = (0.0, -0.13, -AB_L1)
AB_OUT = (0.0, 0.10, -AB_L2)
KRAN = lin("#e0a40f")


def tapered(z0, z1, w0, h0, w1, h1, y0=0.0, y1=0.0):
    r = lambda w, h, y, z: [(-w / 2 + 0.02, y - h / 2, z), (w / 2 - 0.02, y - h / 2, z), (w / 2, y - h / 2 + 0.025, z), (w / 2, y + h / 2 - 0.025, z),  # noqa: E731
                            (w / 2 - 0.02, y + h / 2, z), (-w / 2 + 0.02, y + h / 2, z), (-w / 2, y + h / 2 - 0.025, z), (-w / 2, y - h / 2 + 0.025, z)]
    return loft([r(w0, h0, y0, z0), r(w1, h1, y1, z1)])


def pin(p, c, half, r, col=STEEL):
    p.rev("metal", [(-half, 0), (-half, r * 0.8), (-half + 0.008, r), (half - 0.008, r), (half, r * 0.8), (half, 0)], c, "x", col, 14, 35)


def ab_saeule():
    p = part("AB_Saeule")
    p.rev("metal", [(-0.015, 0), (-0.015, 0.205), (0.045, 0.205), (0.065, 0.16), (0.10, 0.150)], (0, 0, 0), "y", GREASE, 20, 35)
    r = lambda w, d, y: [(x, y, z) for x, z in rounded([(-w, -d), (w, -d), (w, d), (-w, d)], 0.035).exterior.coords[:-1]]  # noqa: E731
    p.add("metal", loft([r(0.135, 0.135, 0.06), r(0.125, 0.125, 0.8), r(0.105, 0.115, 1.50)]), KRAN, 35)
    side = [(0.115, 1.42), (-0.115, 1.42), (-0.10, 1.80), (0.0, 1.835), (0.10, 1.80)]
    for x in (0.105,):
        p.add("metal", loft([[(x, y, z) for z, y in side], [(x + 0.028, y, z) for z, y in side]]), KRAN, 25, mirror=True)
    pin(p, AB_TOP, 0.155, 0.055)
    p.tube("metal", [(0, 0.62, -0.135), (0, 0.95, -0.155)], 0.05, BLACK, 10)                   # Fuß des Hubzylinders
    p.box("metal", (0, 0.62, -0.15), (0.16, 0.14, 0.07), KRAN, 0.015)
    for x in (-0.06, 0.06):                                                                    # Schläuche an der Säule
        p.tube("rubber", catmull([(x, 0.12, 0.15), (x, 0.5, 0.145), (x, 1.1, 0.142), (x, 1.48, 0.135), (x * 0.9, 1.60, 0.09)], 3), 0.013, BLACK, 6)
    p.box("plastic", (0, 1.05, 0.128), (0.15, 0.16, 0.012), WHITE, 0.004)                         # Traglasttafel ohne Text
    for k in range(4):
        p.box("plastic", (0, 1.00 + 0.032 * k, 0.1345), (0.11 - 0.018 * k, 0.012, 0.002), DARK, 0)
    return p


def ab_arm():
    p = part("AB_Arm")
    p.rev("metal", [(-0.075, 0), (-0.075, 0.095), (0.075, 0.095), (0.075, 0)], (0, 0, 0), "x", KRAN, 16, 35)
    p.add("metal", tapered(-0.02, -AB_L1 + 0.10, 0.15, 0.24, 0.13, 0.19), KRAN, 25)
    ky = AB_KNEE[1]
    side = [(-AB_L1 + 0.34, 0.085), (-AB_L1 + 0.34, -0.085), (-AB_L1 + 0.07, ky - 0.06), (-AB_L1 - 0.055, ky - 0.045), (-AB_L1 - 0.065, ky + 0.045), (-AB_L1 + 0.02, 0.085)]
    p.add("metal", loft([[(0.066, y, z) for z, y in side], [(0.090, y, z) for z, y in side]]), KRAN, 20, mirror=True)
    pin(p, AB_KNEE, 0.108, 0.042)
    p.tube("metal", [(0, -0.155, -0.62), (0, -0.155, -1.34)], 0.050, BLACK, 12)                # Zylinder unter dem Arm
    p.tube("metal", [(0, -0.155, -1.32), (0, -0.155, -1.60)], 0.026, STEEL, 8)
    for z in (-0.66, -1.62):
        p.box("metal", (0, -0.12, z), (0.09, 0.14, 0.10), KRAN, 0.015)
    p.tube("rubber", catmull([(0.082, 0.02, -0.10), (0.090, 0.05, -0.6), (0.088, 0.04, -1.3), (0.094, 0.0, -1.95)], 3), 0.012, BLACK, 6)
    p.box("plastic", (0, 0.1115, -1.0), (0.12, 0.004, 0.55), BLACK, 0)
    return p


def ab_arm2():
    p = part("AB_Arm2")
    p.rev("metal", [(-0.060, 0), (-0.060, 0.070), (0.060, 0.070), (0.060, 0)], (0, 0, 0), "x", KRAN, 14, 35)
    y = AB_OUT[1]
    side = [(0.055, -0.045), (0.055, 0.05), (-0.10, y + 0.07), (-0.36, y + 0.07), (-0.36, y - 0.07), (-0.06, -0.06)]
    p.add("metal", loft([[(-0.058, b, a) for a, b in side], [(0.058, b, a) for a, b in side]]), KRAN, 20)
    p.add("metal", tapered(-0.30, -AB_L2, 0.135, 0.165, 0.125, 0.150, y, y), KRAN, 25)
    p.box("metal", (0, y, -AB_L2 + 0.03), (0.150, 0.172, 0.07), GREASE, 0.01)
    p.tube("metal", [(0, y + 0.115, -0.42), (0, y + 0.115, -1.40)], 0.034, BLACK, 10)
    p.tube("metal", [(0, y + 0.115, -1.38), (0, y + 0.115, -1.74)], 0.018, STEEL, 8)
    for z in (-0.46, -1.76):
        p.box("metal", (0, y + 0.095, z), (0.08, 0.09, 0.07), KRAN, 0.012)
    return p


AB_HOOK = (0.0, -0.20, -0.02)


def ab_schub():
    """Ausschub: steckt im zweiten Arm, Ursprung an dessen Mündung; `position.z` 0 … -1,2."""
    p = part("AB_Schub")
    p.add("metal", tapered(AB_L3, -0.04, 0.095, 0.110, 0.095, 0.110), MID, 25)
    p.box("metal", (0, 0, -0.045), (0.105, 0.120, 0.05), GREASE, 0.01)
    p.box("metal", (0, -0.075, -0.02), (0.030, 0.06, 0.06), GREASE, 0.008)
    p.tube("metal", [(0, -0.09, -0.02), (0, -0.145, -0.02)], 0.012, STEEL, 8)
    hook = catmull([(0, -0.135, -0.02), (0, -0.165, -0.045), (0, -0.205, -0.050), (0, -0.228, -0.020), (0, -0.205, 0.012), (0, -0.175, 0.012)], 3)
    p.tube("metal", hook, [0.016] * 4 + [0.018] * 8 + [0.014] * 3 + [0.008], RED, 8)
    return p


AB_STRAP = 1.90


def ab_kreuz():
    p = part("AB_Kreuz")
    p.add("metal", pipe([(0.035 * math.sin(a), 0.004 - 0.035 + 0.035 * math.cos(a), 0) for a in np.linspace(0, math.tau, 13)], 0.010, 6, False), STEEL, 60)
    y = -0.46
    for sx in (-1, 1):                                                                         # Ketten vom Ring zur Traverse
        for sz in (-1, 1):
            p.tube("metal", [(0, -0.062, 0), (sx * 0.055, y + 0.05, sz * 0.95)], 0.009, STEEL, 5)
    p.box("metal", (0, y, 0), (0.10, 0.12, 2.62), KRAN, 0.015)
    for z in (-1.27, 1.27):
        p.box("metal", (0, y, z), (1.86, 0.10, 0.09), KRAN, 0.015)
        for s in (-1, 1):
            p.box("metal", (s * 0.90, y, z), (0.05, 0.13, 0.12), GREASE, 0.012)
            x = s * 0.90
            band = lin("#2f6fc0")
            r = 0.24                                                                            # Schlaufe um das Rad
            loop = [(x, y - 0.05, z)] + [(x, -AB_STRAP + 0.34 * math.sin(a) * 0.9, z + 0.32 * math.cos(a)) for a in np.linspace(math.radians(62), math.radians(-242), 13)] + [(x, y - 0.05, z)]
            del r
            p.add("cloth", strap(loop, 0.06, 0.006, (1, 0, 0)), band, 60)
            p.box("metal", (x, y - 0.085, z), (0.075, 0.09, 0.05), STEEL, 0.012)
    return p


# ------------------------------------------------------------------ Zustelldienst
def parcel(p, c, size, col=CARD, rot=0.0, label=True, bevel=0.006):
    """Karton mit Klebeband, Etikett und Strichcode (erfunden)."""
    w, h, d = size
    keep = p.r, p.t
    p.at(np.asarray(p.t) + p.r @ np.asarray(c, float), p.r @ rot_y(rot))
    p.box("cloth", (0, h / 2, 0), size, col, bevel)
    e = 0.0012
    p.box("gloss", (0, h, 0), (0.05, 2 * e, d + 2 * e), TAPE, 0)
    for s in (-1, 1):
        p.box("gloss", (0, h - 0.035, s * d / 2), (0.05, 0.07, 2 * e), TAPE, 0)
    p.box("cloth", (0.025, h + 0.0002, 0), (0.0025, 2 * e + 0.0008, d), lin("#7c5a34"), 0)
    if label:
        lw, ld = min(0.15, w * 0.36), min(0.11, d * 0.6)
        x, z = -w * 0.28, d * 0.06
        p.box("plastic", (x, h + 0.0006, z), (lw, 2 * e, ld), WHITE, 0)
        for k in range(6):
            p.box("plastic", (x - lw * 0.36 + lw * 0.14 * k, h + 0.0014, z + ld * 0.18), (lw * (0.05 if k % 2 else 0.09), 2 * e, ld * 0.42), BLACK, 0)
        p.box("plastic", (x - lw * 0.10, h + 0.0014, z - ld * 0.28), (lw * 0.6, 2 * e, ld * 0.10), DARK, 0)
        p.box("plastic", (x - lw * 0.18, h + 0.0014, z - ld * 0.12), (lw * 0.44, 2 * e, ld * 0.08), DARK, 0)
    p.r, p.t = keep
    return p


PARCELS = {"a": (0.45, 0.30, 0.32), "b": (0.34, 0.20, 0.26), "c": (0.26, 0.14, 0.18)}


def paket(k):
    return lambda: parcel(part("Paket_" + k), (0, 0, 0), PARCELS[k], (CARD, lin("#c2996a"), lin("#a87a48"))["abc".index(k)])


def bar(p, m, a, b, r, col, sides=4):
    p.tube(m, [a, b], r, col, sides, False)


def castor(p, x, z, r=0.05):
    p.rev("rubber", [(-0.016, 0), (-0.016, r * 0.86), (-0.010, r), (0.010, r), (0.016, r * 0.86), (0.016, 0)], (x, r, z), "x", DARK, 12, 40)
    p.box("metal", (x, r + 0.030, z), (0.048, 0.050, 0.036), MID, 0.008)


def rollcontainer():
    p = part("Rollcontainer")
    w, d, h, y0 = 0.40, 0.35, 1.70, 0.17
    for x in (-w + 0.06, w - 0.06):
        for z in (-d + 0.06, d - 0.06):
            castor(p, x, z, 0.055)
    p.box("metal", (0, y0 - 0.03, 0), (2 * w, 0.045, 2 * d), MID, 0.008)
    for x in (-w + 0.012, w - 0.012):
        for z in (-d + 0.012, d - 0.012):
            p.tube("metal", [(x, y0 - 0.02, z), (x, h, z)], 0.012, STEEL, 6)
        p.tube("metal", [(x, h, -d + 0.012), (x, h, d - 0.012)], 0.012, STEEL, 6)
        for y in (0.55, 0.95, 1.33):
            bar(p, "metal", (x, y, -d + 0.012), (x, y, d - 0.012), 0.006, STEEL)
        for z in np.linspace(-d + 0.012, d - 0.012, 7)[1:-1]:
            bar(p, "metal", (x, y0 - 0.02, z), (x, h, z), 0.0045, STEEL)
    p.tube("metal", [(-w + 0.012, h, -d + 0.012), (w - 0.012, h, -d + 0.012)], 0.012, STEEL, 6)
    for x in np.linspace(-w, w, 7)[1:-1]:
        bar(p, "metal", (x, y0 - 0.02, -d + 0.012), (x, h, -d + 0.012), 0.0045, STEEL)
    for y in (0.55, 0.95, 1.33):
        bar(p, "metal", (-w + 0.012, y, -d + 0.012), (w - 0.012, y, -d + 0.012), 0.006, STEEL)
    p.add("cloth", strap([(-w + 0.012, 1.02, d - 0.004), (0, 1.02, d + 0.004), (w - 0.012, 1.02, d - 0.004)], 0.04, 0.003, (0, 1, 0)), lin("#2f6fc0"), 30)
    y = y0 - 0.008
    for k, (c, s, col, rot) in enumerate((((-0.17, y, -0.02), (0.38, 0.34, 0.54), "#b98a56", 0), ((0.20, y, 0.02), (0.32, 0.26, 0.52), "#c2996a", 0), ((0.19, y + 0.26, -0.03), (0.33, 0.30, 0.48), "#a87a48", 0.04),
                                          ((-0.17, y + 0.34, 0.0), (0.37, 0.28, 0.50), "#2f5d86", 0), ((-0.10, y + 0.62, 0.02), (0.48, 0.26, 0.46), "#b98a56", -0.05), ((0.0, y + 0.88, -0.02), (0.36, 0.22, 0.40), "#c2996a", 0.12))):
        if k == 3:
            p.box("plastic", np.array(c) + (0, s[1] / 2, 0), s, lin(col), 0.014)                      # Mehrwegkiste
            p.box("plastic", np.array(c) + (0, s[1] - 0.015, 0), (s[0] + 0.012, 0.03, s[2] + 0.012), lin("#24496b"), 0.006)
        else:
            p.box("cloth", np.array(c) + (0, s[1] / 2, 0), s, lin(col), 0, rot_y(rot))
            p.box("gloss", np.array(c) + (0, s[1], 0), (0.05, 0.003, s[2] + 0.002), TAPE, 0, rot_y(rot))
    return p


SK_R = 0.125


def sackkarre():
    """Sackkarre stehend, Ursprung in der Mitte der Achse (kippen = drehen um X); Schaufel nach vorn (-Z), Griffe hinten oben."""
    p = part("Sackkarre")
    blue, g = lin("#a11a14"), SK_R
    for s in (-1, 1):
        p.rev("rubber", [(-0.030, 0.062), (-0.034, 0.100), (-0.020, g - 0.003), (0, g), (0.020, g - 0.003), (0.034, 0.100), (0.030, 0.062)], (s * 0.255, 0, 0), "x", BLACK, 16, 45)
        p.rev("plastic", [(-0.031, 0), (-0.024, 0.045), (-0.030, 0.064)], (s * 0.255, 0, 0), "x", LIGHT, 12, 30)
        p.rev("plastic", [(0.030, 0.064), (0.024, 0.045), (0.031, 0)], (s * 0.255, 0, 0), "x", LIGHT, 12, 30)
    p.tube("metal", [(-0.292, 0, 0), (0.292, 0, 0)], 0.010, STEEL, 8)
    path = catmull([(0.15, -g + 0.012, -0.10), (0.15, 0.3, -0.10), (0.15, 0.82, -0.10), (0.152, 0.98, -0.085), (0.165, 1.075, -0.02), (0.175, 1.10, 0.075)], 2)
    p.tube("metal", path, 0.014, blue, 7, mirror=True)
    for x in (-0.175, 0.175):
        p.tube("rubber", [(x * 0.985, 1.095, 0.03), (x, 1.106, 0.125)], 0.019, BLACK, 8)
    for y in (0.10, 0.42, 0.74):
        p.tube("metal", [(-0.15, y, -0.10), (0.15, y, -0.10)], 0.011, blue, 6)
    for x in (-0.055, 0.055):
        p.box("metal", (x, 0.42, -0.108), (0.022, 0.64, 0.005), blue, 0)
    p.add("metal", loft([[(-0.20, y, z) for z, y in s] if k == 0 else [(0.20, y, z) for z, y in s] for k, s in
                         enumerate([[(-0.105, -g + 0.004), (-0.36, -g + 0.004), (-0.36, -g + 0.009), (-0.111, -g + 0.010), (-0.111, -g + 0.16), (-0.105, -g + 0.16)]] * 2)]), MID, 20)
    p.box("metal", (0.17, 0.0, -0.05), (0.018, 0.05, 0.12), blue, 0.004, mirror=True)                # Achshalter
    p.tube("metal", [(0.17, 0.0, 0.0), (0.150, 0.30, -0.10)], 0.009, blue, 6, mirror=True)
    return p


def sackkarre_pakete():
    p = part("SackkarrePakete")
    y, z = -SK_R + 0.010, -0.115
    parcel(p, (0.0, y, z - 0.145), (0.42, 0.32, 0.29), CARD)
    parcel(p, (0.02, y + 0.32, z - 0.135), (0.36, 0.26, 0.27), lin("#c2996a"), 0.03)
    parcel(p, (-0.02, y + 0.58, z - 0.115), (0.28, 0.17, 0.22), lin("#a87a48"), -0.06)
    return p


def scannergeraet():
    """Handscanner: Ursprung in der Mitte des Griffs, Anzeige nach oben (+Y), Lesefenster vorn (-Z)."""
    p = part("Scannergeraet")
    ring = lambda w, h, y, z: [(x, y + v, z) for x, v in rounded([(-w, -h), (w, -h), (w, h), (-w, h)], min(w, h) * 0.6, 3).exterior.coords[:-1]]  # noqa: E731
    p.add("rubber", loft([ring(0.022, 0.012, 0, 0.080), ring(0.029, 0.015, 0, 0.072), ring(0.030, 0.016, 0, 0.0), ring(0.037, 0.014, 0.004, -0.030), ring(0.039, 0.013, 0.006, -0.095), ring(0.034, 0.010, 0.006, -0.104)]), DARK, 50)
    p.box("gloss", (0, 0.0195, -0.058), (0.064, 0.003, 0.070), BLACK, 0.0012)
    p.box("screen", (0, 0.0212, -0.058), (0.056, 0.0012, 0.060), WHITE, 0)
    for k in range(3):
        p.box("screen_line", (-0.006, 0.0220, -0.078 + 0.014 * k), (0.036 - 0.008 * k, 0.0008, 0.004), WHITE, 0)
    for i in range(3):
        for k in range(4):
            p.box("plastic", (-0.015 + 0.015 * i, 0.0165, 0.004 + 0.014 * k), (0.010, 0.005, 0.008), LIGHT if k < 3 else (YELLOW if i == 1 else MID), 0)
    p.box("gloss", (0, 0.008, -0.1045), (0.040, 0.010, 0.003), lin("#5c0a08"), 0)
    p.box("gloss", (0.0385, 0.006, -0.045), (0.004, 0.009, 0.026), YELLOW, 0)
    p.add("cloth", strap(catmull([(-0.018, -0.0165, -0.01), (0, -0.032, 0.02), (0.008, -0.030, 0.05), (0, -0.0155, 0.068)], 3), 0.020, 0.002, (1, 0, 0)), BLACK, 50)
    return p


def knoellchen():
    """Gefalteter Zettel in Klarsichttüte, liegt flach (Schrift oben), Ursprung in der Mitte der Unterseite."""
    p = part("Knoellchen")
    n = 6
    g = np.zeros((2, n + 1, 3))
    for k in range(n + 1):
        z = lerp(-0.082, 0.082, k / n)
        y = 0.0015 + 0.0035 * math.sin(math.pi * k / n)
        for i, x in enumerate((-0.056, 0.056)):
            g[i, k] = (x, y, z)
    from build_rescue import grid_sheet
    paper = (g - (0, 0.0015, 0)) * (0.86, 1, 0.84) + (0, 0.0022, 0.004)
    p.add("sheet", grid_sheet(paper), lin("#f2efe4"), 60)
    for z, w, c in ((-0.052, 0.070, "#2f7d4a"), (-0.034, 0.050, "#2a2d31"), (-0.022, 0.062, "#2a2d31"), (-0.010, 0.044, "#2a2d31"), (0.012, 0.066, "#8b9196"), (0.034, 0.034, "#c4170f")):
        y = 0.0015 + 0.0035 * math.sin(math.pi * (z + 0.082) / 0.164) + 0.0012
        p.box("plastic", (-(0.076 - w) / 2 * 0.8, y, z), (w, 0.0008, 0.006 if c != "#2f7d4a" else 0.012), lin(c), 0)
    sleeve = Material("foil_clear", (0.86, 0.92, 0.95, 0.28), 0.0, 0.08, blend=True, double_sided=True)
    p.mats = dict(p.mats, clear=sleeve)
    p.add("clear", grid_sheet(g + (0, 0.0022, 0)), WHITE, 60)
    p.add("gloss", facing([[(-0.056, 0.0040, -0.082), (0.056, 0.0040, -0.082), (0.056, 0.0044, -0.072)], [(-0.056, 0.0040, -0.082), (0.056, 0.0044, -0.072), (-0.056, 0.0044, -0.072)]], (0, 1, 0)), lin("#d8301a"), 0)
    return p


def block():
    """Eingabegerät der Politesse mit Druckwerk und Stift: Ursprung Mitte Unterseite, Anzeige oben, Oberkante bei -Z."""
    p = part("Block")
    p.soft("rubber", (0, 0.013, 0.0), (0.086, 0.026, 0.170), lin("#22344a"), 0.010, 2)
    p.box("gloss", (0, 0.0262, -0.012), (0.070, 0.002, 0.105), BLACK, 0)
    p.box("screen", (0, 0.0275, -0.012), (0.062, 0.001, 0.092), WHITE, 0)
    for k in range(4):
        p.box("screen_line", (-0.010 + 0.004 * (k % 2), 0.0282, -0.045 + 0.018 * k), (0.034 - 0.006 * (k % 3), 0.0008, 0.005), WHITE, 0)
    for i in range(3):
        p.box("plastic", (-0.022 + 0.022 * i, 0.0265, 0.058), (0.014, 0.005, 0.009), (lin("#3f8f55"), LIGHT, RED)[i], 0.0015)
    p.box("plastic", (0, 0.024, -0.082), (0.066, 0.014, 0.018), DARK, 0.003)
    p.box("cloth", (0, 0.038, -0.088), (0.052, 0.030, 0.0012), WHITE, 0, rot_x(-0.35))                # Papier aus dem Druckwerk
    p.tube("plastic", [(0.047, 0.016, 0.050), (0.047, 0.016, -0.052)], 0.004, BLACK, 6)
    p.box("cloth", (0, -0.001, 0.02), (0.090, 0.004, 0.030), BLACK, 0)
    return p


# ------------------------------------------------------------------ Minibagger
BG_SLEW = (0.0, 0.50, 0.0)
BG_BOOM = (0.0, 0.30, -0.74)
BG_L1, BG_L2, BG_L3 = 1.72, 0.98, 0.50
CAT = lin("#e39a10")


def bg_unterwagen():
    p = part("BG_Unterwagen")
    L, r = 0.72, 0.205
    for s in (-1, 1):
        x = s * 0.55
        n, m = 8, 5
        ring = []
        for k in range(n + 1):
            a = -math.pi / 2 + math.pi * k / n
            ring.append((L + r * math.cos(a), r + r * math.sin(a)))
        ring += [(L - 2 * L * k / m, 2 * r - (0.012 * math.sin(math.pi * k / m))) for k in range(1, m)]
        for k in range(n + 1):
            a = math.pi / 2 + math.pi * k / n
            ring.append((-L + r * math.cos(a), r + r * math.sin(a)))
        ring += [(-L + 2 * L * k / m, 0.0) for k in range(1, m)]
        q = np.array(ring)
        inner = q + (np.array([0, r]) - q) * (0.0, 0.0)
        c = np.array([np.clip(q[:, 0], -L, L), np.full(len(q), r)]).T
        inner = c + (q - c) * 0.80
        w = 0.135
        t = []
        N = len(q)
        for k in range(N):
            a, b, ia, ib = q[k], q[(k + 1) % N], inner[k], inner[(k + 1) % N]
            nn = (a + b) / 2 - (c[k] + c[(k + 1) % N]) / 2
            P3 = lambda v, xx: (x + xx, v[1], v[0])  # noqa: E731,B023
            t += facing([[P3(a, -w), P3(a, w), P3(b, w)], [P3(a, -w), P3(b, w), P3(b, -w)]], (0, nn[1], nn[0]))
            t += facing([[P3(ia, -w), P3(ia, w), P3(ib, w)], [P3(ia, -w), P3(ib, w), P3(ib, -w)]], (0, -nn[1], -nn[0]))
            for e in (-w, w):
                t += facing([[P3(a, e), P3(b, e), P3(ib, e)], [P3(a, e), P3(ib, e), P3(ia, e)]], (e, 0, 0))
        p.add("rubber", t, lin("#232426"), 30)
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([q, q[:1]]), axis=0), axis=1))])      # Stollen
        full = np.vstack([q, q[:1]])
        for k in range(32):
            u = ln[-1] * k / 32
            z, y = np.interp(u, ln, full[:, 0]), np.interp(u, ln, full[:, 1])
            z2, y2 = np.interp((u + 0.01) % ln[-1], ln, full[:, 0]), np.interp((u + 0.01) % ln[-1], ln, full[:, 1])
            if y < 0.004:
                continue
            p.box("rubber", (x, y, z), (0.262, 0.022, 0.040), lin("#1a1b1c"), 0, rot_x(-math.atan2(y2 - y, z2 - z)))
        for z, rr in ((-L, 0.1635), (L, 0.1635), (-0.36, 0.075), (0, 0.075), (0.36, 0.075)):
            yy = r if rr > 0.1 else 0.115
            prof = [(-0.105, 0), (-0.105, rr * 0.45), (-0.085, rr * 0.5), (-0.085, rr), (0.085, rr), (0.085, rr * 0.5), (0.105, rr * 0.45), (0.105, 0)]
            p.rev("metal", prof if rr > 0.1 else [(-0.09, 0), (-0.09, rr), (0.09, rr), (0.09, 0)], (x, yy, z), "x", GREASE if rr < 0.1 else CAT, 12, 30)
        p.box("metal", (x, 0.225, 0), (0.12, 0.13, 1.10), CAT, 0.015)
    p.box("metal", (0, 0.30, 0), (0.86, 0.15, 0.62), CAT, 0.03)
    p.rev("metal", [(0.36, 0.30), (0.42, 0.30), (0.42, 0.33), (0.495, 0.33), (0.495, 0)], (0, 0, 0), "y", GREASE, 20, 30)
    for s in (-1, 1):                                                                          # Planierschild vorn
        p.box("metal", (s * 0.30, 0.25, -0.63), (0.07, 0.10, 0.76), CAT, 0.012, rot_x(-0.10))
    blade = [(-0.98, 0.06), (-1.03, 0.20), (-0.98, 0.36), (-0.955, 0.36), (-1.00, 0.20), (-0.945, 0.06)]
    p.add("metal", loft([[(-0.68, y, z) for z, y in blade], [(0.68, y, z) for z, y in blade]]), CAT, 35)
    p.box("metal", (0, 0.055, -0.966), (1.36, 0.07, 0.02), STEEL, 0)
    return p


def bg_oberwagen():
    p = part("BG_Oberwagen")
    # Grundplatte und runder Heckballast
    n = 14
    back = [(0.66 * math.sin(a), 0.16 + 0.60 * math.cos(a) * 0.98) for a in np.linspace(-math.pi / 2, math.pi / 2, n)]
    foot = [(-0.66, -0.56), *back, (0.66, -0.56)]
    body = [(x, z) for x, z in back] + [(0.66, 0.02), (-0.66, 0.02)]
    r = lambda q, y, k=1.0: [(x * k, y, z * k) for x, z in q]  # noqa: E731
    p.add("metal", loft([r(foot, 0.0), r(foot, 0.09)]), GREASE, 35)
    p.add("gloss", loft([r(body, 0.09, 0.985), r(body, 0.12), r(body, 0.52), r(body, 0.585, 0.97), r(body, 0.60, 0.90)]), CAT, 40)
    arc = lambda y, e: [((0.66 + e) * math.sin(q), y, 0.16 + (0.588 + e) * math.cos(q)) for q in np.linspace(-0.55, 0.55, 7)]  # noqa: E731
    for k in range(6):                                                                         # Kühlergitter, folgt der Rundung
        p.tube("plastic", arc(0.28 + 0.032 * k, 0.004), 0.011, BLACK if k % 2 else GREASE, 5)
    for x in (0.56,):
        p.box("gloss", (x, 0.20, 0.495), (0.09, 0.05, 0.03), RED, 0.006, rot_y(0.8), mirror=False)
        p.box("gloss", (-x, 0.20, 0.495), (0.09, 0.05, 0.03), RED, 0.006, rot_y(-0.8))
    p.tube("metal", [(0.36, 0.56, 0.46), (0.36, 0.86, 0.46), (0.36, 0.90, 0.50)], 0.028, DARK, 8)      # Auspuff
    # Sitz und Konsolen
    p.soft("cloth", (0, 0.66, 0.06), (0.44, 0.12, 0.44), BLACK, 0.04, 2)
    p.soft("cloth", (0, 0.96, 0.28), (0.42, 0.56, 0.11), BLACK, 0.04, 2, rot_x(0.14))
    for s in (-1, 1):
        p.box("plastic", (s * 0.33, 0.68, -0.02), (0.13, 0.20, 0.42), DARK, 0.02)
        p.tube("rubber", [(s * 0.33, 0.77, -0.17), (s * 0.33, 0.90, -0.19)], 0.010, BLACK, 6)
        p.soft("rubber", (s * 0.33, 0.93, -0.193), (0.04, 0.09, 0.045), BLACK, 0.012, 1)
        p.tube("metal", [(s * 0.12, 0.09, -0.46), (s * 0.12, 0.40, -0.50)], 0.011, STEEL, 6)          # Fahrhebel
        p.box("rubber", (s * 0.12, 0.14, -0.40), (0.10, 0.02, 0.17), BLACK, 0)
    p.box("metal", (0, 0.34, 0.05), (0.70, 0.52, 0.10), DARK, 0.01)
    p.box("metal", (0, 0.60, 0.05), (0.72, 0.06, 0.50), DARK, 0.01)
    # Schutzdach auf vier Rohren
    for s in (-1, 1):
        x = s * 0.56
        p.tube("metal", catmull([(x, 0.05, -0.50), (x, 0.9, -0.52), (x, 1.62, -0.40), (x, 1.74, -0.28)], 3), 0.027, DARK, 8)
        p.tube("metal", catmull([(s * 0.50, 0.55, 0.33), (s * 0.53, 1.2, 0.37), (x, 1.62, 0.40), (x, 1.74, 0.30)], 3), 0.027, DARK, 8)
        p.tube("metal", [(x, 0.52, -0.505), (x, 0.52, 0.02)], 0.018, DARK, 6)
    p.soft("gloss", (0, 1.765, -0.02), (1.30, 0.075, 1.16), CAT, 0.035, 2)
    p.box("light", (0, 1.70, -0.585), (0.18, 0.06, 0.05), WHITE, 0.01)
    p.box("metal", (0, 1.735, -0.565), (0.05, 0.05, 0.05), DARK, 0)
    # Schwenkbock des Auslegers
    by, bz = BG_BOOM[1], BG_BOOM[2]
    p.box("metal", (0, 0.13, -0.56), (0.30, 0.20, 0.16), GREASE, 0.02)
    side = [(-0.48, 0.03), (-0.66, 0.03), (bz - 0.07, by - 0.05), (bz - 0.05, by + 0.06), (bz + 0.06, by + 0.06), (-0.48, 0.24)]
    p.add("metal", loft([[(0.095, y, z) for z, y in side], [(0.125, y, z) for z, y in side]]), CAT, 20, mirror=True)
    pin(p, BG_BOOM, 0.145, 0.036)
    return p


def beam(p, pts, w, col, angle=25):
    """Kastenprofil längs -Z: `pts` = (z, y_unten, y_oben)."""
    rings = [[(-w / 2, a, z), (w / 2, a, z), (w / 2, b, z), (-w / 2, b, z)] for z, a, b in pts]
    p.add("metal", loft(rings), col, angle)


def bg_ausleger():
    p = part("BG_Ausleger")
    p.rev("metal", [(-0.090, 0), (-0.090, 0.070), (0.090, 0.070), (0.090, 0)], (0, 0, 0), "x", CAT, 14, 35)
    L = BG_L1
    beam(p, [(-0.02, -0.055, 0.055), (-0.30, 0.055, 0.215), (-0.62, 0.165, 0.360), (-0.86, 0.185, 0.385), (-1.10, 0.150, 0.335), (-1.45, 0.045, 0.200), (-L + 0.02, -0.045, 0.050)], 0.125, CAT)
    side = [(-L + 0.26, 0.02), (-L + 0.26, 0.14), (-L - 0.01, 0.055), (-L - 0.055, 0.0), (-L + 0.01, -0.055)]
    p.add("metal", loft([[(0.062, y, z) for z, y in side], [(0.084, y, z) for z, y in side]]), CAT, 20, mirror=True)
    pin(p, (0, 0, -L), 0.100, 0.034)
    for x in (-0.050, 0.050):                                                                  # Bock für den Stielzylinder (BG_Zylinder, BG_Kolben)
        p.box("metal", (x, 0.405, -0.66), (0.018, 0.15, 0.11), CAT, 0.004)
    pin(p, BG_ZA, 0.066, 0.022)
    p.tube("metal", [(0, -0.115, -0.20), (0, 0.075, -0.72)], 0.044, BLACK, 10)                  # Hubzylinder unten
    p.tube("metal", [(0, 0.06, -0.68), (0, 0.150, -0.92)], 0.022, STEEL, 8)
    p.box("metal", (0, 0.155, -0.93), (0.08, 0.10, 0.09), CAT, 0.012)
    p.box("metal", (0, -0.065, -0.13), (0.09, 0.12, 0.16), CAT, 0.012)
    for x in (0.066,):
        p.tube("rubber", catmull([(x, 0.02, -0.03), (x + 0.012, 0.20, -0.34), (x + 0.010, 0.31, -0.80), (x + 0.010, 0.20, -1.25), (x + 0.02, 0.06, -1.62)], 3), 0.011, BLACK, 5, mirror=True)
    p.box("light", (0, 0.120, -0.79), (0.10, 0.06, 0.05), WHITE, 0.01)
    p.box("metal", (0, 0.165, -0.79), (0.03, 0.05, 0.03), DARK, 0)
    return p


BG_ZA, BG_ZB = (0.0, 0.445, -0.66), (0.0, 0.165, 0.17)       # Lager des Stielzylinders: am Ausleger, am Stiel


def bg_zylinder():
    """Rohr des Stielzylinders: Ursprung im hinteren Auge, zeigt nach -Z."""
    p = part("BG_Zylinder")
    p.rev("metal", [(-0.036, 0), (-0.036, 0.034), (0.036, 0.034), (0.036, 0)], (0, 0, 0), "x", GREASE, 12, 30)
    p.tube("metal", [(0, 0, -0.01), (0, 0, -0.74)], 0.038, BLACK, 12)
    p.rev("metal", [(-0.76, 0.0), (-0.76, 0.036), (-0.75, 0.044), (-0.68, 0.044), (-0.68, 0.036)], (0, 0, 0), "z", GREASE, 12, 30)
    p.tube("rubber", catmull([(0, 0.036, -0.68), (0, 0.062, -0.62), (0, 0.058, -0.30), (0, 0.036, -0.12)], 3), 0.009, BLACK, 5)
    return p


def bg_kolben():
    """Kolbenstange dazu: Ursprung im vorderen Auge am Stiel, zeigt nach +Z ins Rohr."""
    p = part("BG_Kolben")
    p.rev("metal", [(-0.036, 0), (-0.036, 0.032), (0.036, 0.032), (0.036, 0)], (0, 0, 0), "x", GREASE, 12, 30)
    p.tube("metal", [(0, 0, 0.01), (0, 0, 0.72)], 0.020, STEEL, 10)
    return p


def bg_stiel():
    p = part("BG_Stiel")
    L = BG_L2
    p.rev("metal", [(-0.060, 0), (-0.060, 0.062), (0.060, 0.062), (0.060, 0)], (0, 0, 0), "x", CAT, 14, 35)
    beam(p, [(0.21, 0.130, 0.205), (0.0, -0.055, 0.145), (-0.22, -0.050, 0.110), (-L - 0.01, -0.035, 0.040)], 0.105, CAT)
    pin(p, (0, 0.165, 0.17), 0.072, 0.028)
    pin(p, (0, 0, -L), 0.088, 0.028)
    p.tube("metal", [(0, 0.175, -0.10), (0, 0.140, -0.56)], 0.034, BLACK, 10)
    p.tube("metal", [(0, 0.142, -0.54), (0, 0.105, -0.80)], 0.017, STEEL, 8)
    p.box("metal", (0, 0.145, -0.10), (0.06, 0.09, 0.09), CAT, 0.01)
    side = [(-0.77, 0.03), (-0.83, 0.03), (-0.825, 0.125), (-0.775, 0.125)]
    p.add("metal", loft([[(0.050, y, z) for z, y in side], [(0.064, y, z) for z, y in side]]), GREASE, 20, mirror=True)
    pin(p, (0, 0.105, -0.80), 0.070, 0.018)
    return p


def bg_loeffel():
    """Tieflöffel: Ursprung am Bolzen, Rücken nach -Z, Öffnung nach -Y, Zähne an der Spitze; Einrollen = negative Drehung um X."""
    p = part("BG_Loeffel")
    w = 0.22
    prof = [(-0.03, -0.055), (-0.12, 0.020), (-0.25, 0.035), (-0.38, -0.015), (-0.465, -0.115), (-0.49, -0.235)]      # Rücken: (z, y)
    prof = np.array(catmull([(0, y, z) for z, y in prof], 2))[:, [2, 1]]
    c = prof.mean(0) + (0.05, -0.1)
    ins = prof + (c - prof) / np.linalg.norm(c - prof, axis=1)[:, None] * 0.014
    t = []
    for (a, b, ia, ib) in zip(prof, prof[1:], ins, ins[1:]):
        nn = (a + b) / 2 - c
        for q0, q1, sgn, ww in ((a, b, 1, w), (ia, ib, -1, w - 0.012)):
            t += facing([[(-ww, q0[1], q0[0]), (ww, q0[1], q0[0]), (ww, q1[1], q1[0])], [(-ww, q0[1], q0[0]), (ww, q1[1], q1[0]), (-ww, q1[1], q1[0])]], (0, sgn * nn[1], sgn * nn[0]))
    p.add("metal", t, GREASE, 40)
    v, idx = triangulate(Polygon(prof).buffer(0))
    for s in (-1, 1):
        for x, sg in ((w, 1), (w - 0.012, -1)):
            p.add("metal", facing([[(s * x, v[i][1], v[i][0]) for i in tri] for tri in idx], (s * sg, 0, 0)), GREASE if sg > 0 else lin("#5a5148"), 0)
        a, b = prof[0], prof[-1]
        p.add("metal", loft([[(s * (w - 0.014), a[1] - 0.004, a[0]), (s * (w + 0.004), a[1] - 0.004, a[0]), (s * (w + 0.004), a[1] + 0.016, a[0]), (s * (w - 0.014), a[1] + 0.016, a[0])],
                             [(s * (w - 0.014), b[1] - 0.004, b[0]), (s * (w + 0.004), b[1] - 0.004, b[0]), (s * (w + 0.004), b[1] + 0.02, b[0] + 0.01), (s * (w - 0.014), b[1] + 0.02, b[0] + 0.01)]]), STEEL, 20)
    p.box("metal", (0, -0.050, -0.030), (2 * w, 0.030, 0.020), GREASE, 0)
    p.box("metal", (0, -0.228, -0.487), (2 * w + 0.01, 0.055, 0.022), STEEL, 0.004)
    for k in range(4):
        x = lerp(-w + 0.045, w - 0.045, k / 3)
        ring = lambda y, hw, hd: [(x - hw, y, -0.488 - hd), (x + hw, y, -0.488 - hd), (x + hw, y, -0.488 + hd), (x - hw, y, -0.488 + hd)]  # noqa: E731,B023
        p.add("metal", loft([ring(-0.225, 0.030, 0.018), ring(-0.262, 0.026, 0.015), ring(-0.318, 0.014, 0.004)]), STEEL, 30)
    side = [(0.040, 0.0), (0.0, 0.040), (-0.20, 0.125), (-0.24, 0.10), (-0.245, 0.030), (-0.115, 0.012), (0.0, -0.040)]
    p.add("metal", loft([[(0.066, y, z) for z, y in side], [(0.084, y, z) for z, y in side]]), CAT, 20, mirror=True)
    pin(p, (0, 0.095, -0.205), 0.092, 0.020)
    pin(p, (0, 0, 0), 0.098, 0.026)
    return p


# ------------------------------------------------------------------ Baustelle
def rubber_foot(p, w=0.80, d=0.40, h=0.115):
    r = lambda k, y: [(x * k * w / 2, y, z * k * d / 2) for x, z in ((-1, -0.72), (-0.86, -1), (0.86, -1), (1, -0.72), (1, 0.72), (0.86, 1), (-0.86, 1), (-1, 0.72))]  # noqa: E731
    p.add("rubber", loft([r(1, 0), r(0.995, h * 0.55), r(0.90, h)]), lin("#26272a"), 30)


def bake():
    p = part("Bake")
    rubber_foot(p)
    p.box("plastic", (0, 0.15, 0), (0.09, 0.12, 0.05), DARK, 0.008)
    y0, y1, w = 0.17, 1.17, 0.125
    p.box("plastic", (0, (y0 + y1) / 2, 0), (2 * w, y1 - y0, 0.034), lin("#e6e6e0"), 0.012)
    field = box(-w + 0.012, y0 + 0.012, w - 0.012, y1 - 0.012)
    for s in (-1, 1):
        for k in range(-2, 5):
            y = y0 + 0.28 * k
            q = Polygon([(-w, y), (w, y + 0.25), (w, y + 0.39), (-w, y + 0.14)]).intersection(field)
            for g in ([q] if q.geom_type == "Polygon" and not q.is_empty else []):
                v, idx = triangulate(g)
                p.add("reflect", facing([[(s * v[i][0], v[i][1], s * 0.0185) for i in tri] for tri in idx], (0, 0, s)), RED, 0)
    p.box("plastic", (0, y1 + 0.012, 0), (0.10, 0.03, 0.05), DARK, 0.008)                        # Aufnahme für die Lampe
    return p


def baulampe():
    """Warnleuchte, Ursprung am Fuß (Oberkante der Bake); Linse nach vorn und hinten."""
    p = part("Baulampe")
    p.soft("plastic", (0, 0.065, 0), (0.17, 0.13, 0.085), YELLOW, 0.018, 2)
    p.box("plastic", (0, 0.004, 0), (0.10, 0.012, 0.06), DARK, 0)
    c = (0, 0.195, 0)
    p.rev("plastic", [(-0.030, 0.082), (-0.030, 0.102), (0.030, 0.102), (0.030, 0.082)], c, "z", YELLOW, 14, 35)
    for s in (-1, 1):
        prof = [(s * 0.028, 0.092), (s * 0.044, 0.078), (s * 0.056, 0.048), (s * 0.060, 0)]
        p.rev("lamp", prof if s > 0 else prof[::-1], c, "z", WHITE, 14, 60)
        p.rev("lamp", [(s * 0.050, 0.0660), (s * 0.0565, 0.0615), (s * 0.0555, 0.0560)][:: s], c, "z", (0.7, 0.7, 0.7), 14, 20)      # Riffel der Linse
    p.tube("plastic", catmull([(-0.045, 0.288, 0), (-0.042, 0.322, 0), (0, 0.334, 0), (0.042, 0.322, 0), (0.045, 0.288, 0)], 2), 0.008, DARK, 6)
    return p


def bauzaun():
    p = part("Bauzaun")
    w, y0, y1 = 1.74, 0.15, 2.0
    for s in (-1, 1):
        x = s * 1.62
        ring = lambda y, k: [(x + a * 0.115 * k, y, b * 0.36 * k) for a, b in ((-1, -0.8), (-0.6, -1), (0.6, -1), (1, -0.8), (1, 0.8), (0.6, 1), (-0.6, 1), (-1, 0.8))]  # noqa: E731,B023
        p.add("cloth", loft([ring(0, 1), ring(0.09, 1), ring(0.13, 0.86)]), CONCRETE, 30)
        p.tube("metal", [(s * w, 0.05 if False else y0, 0), (s * w, y1, 0)], 0.021, STEEL, 8)
        p.tube("metal", [(x, 0.06, 0), (x, y0 + 0.02, 0)], 0.021, STEEL, 8)
        p.box("metal", (s * (w - 0.02), 1.55, 0.0), (0.06, 0.05, 0.075), GREASE, 0.008)                # Schelle zum Nachbarn
    for y in (y0, y1):
        p.tube("metal", [(-w, y, 0), (w, y, 0)], 0.021, STEEL, 8)
    for y in (0.62, 1.08, 1.54):
        bar(p, "metal", (-w, y, 0.006), (w, y, 0.006), 0.005, ALU)
    for x in np.linspace(-w, w, 21)[1:-1]:
        bar(p, "metal", (x, y0, -0.002), (x, y1, -0.002), 0.004, ALU, 3)
    p.box("plastic", (0.35, 1.35, 0.0125), (0.62, 0.40, 0.006), WHITE, 0)                          # Hinweistafel ohne Schrift
    p.box("reflect", (0.35, 1.48, 0.0145), (0.60, 0.075, 0.002), YELLOW, 0)
    for k in range(3):
        p.box("plastic", (0.30 - 0.03 * k, 1.385 - 0.06 * k, 0.0145), (0.44 - 0.06 * k, 0.018, 0.002), DARK, 0)
    return p


def bumps(x, z, k=1.0):
    """Ruhige Unebenheit ohne Zufall."""
    return k * (0.5 * np.sin(x * 9.1 + 1.3) * np.cos(z * 7.7 - 0.4) + 0.3 * np.sin(x * 17 - z * 13 + 2.0) + 0.2 * np.cos(x * 29 + z * 23))


def mound(p, m, rx, rz, h, rings, seg, tone, lump=0.05, slump=1.25):
    """Schüttkegel auf y = 0 mit unruhigem Rand."""
    g = np.zeros((rings + 1, seg + 1, 3))
    for i in range(rings + 1):
        f = i / rings
        for k in range(seg + 1):
            a = math.tau * (k % seg) / seg
            e = 1 + 0.10 * math.sin(3 * a + 0.7) + 0.05 * math.sin(7 * a)
            x, z = math.cos(a) * rx * f * e, math.sin(a) * rz * f * e
            y = h * (1 - f ** slump) * (1 - 0.12 * math.exp(-(f / 0.15) ** 2)) + float(bumps(x, z, lump)) * (1 - f) * min(1, f * 4 + 0.3)
            g[i, k] = (x, max(y, 0) if i < rings else -0.004, z)
    t, cols = [], []
    for i in range(rings):
        for k in range(seg):
            q = [g[i, k], g[i, k + 1], g[i + 1, k + 1], g[i + 1, k]]
            t += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], (0, 1, 0))
            cols += [[tone(q[j]) for j in f] for f in ((0, 1, 2), (0, 2, 3))]
    # `facing` kann Ecken tauschen: Farben hängen am Ort, deshalb neu bestimmen
    p.mesh.tris(MATS[m], t, np.array([[tone(v) for v in tri] for tri in t], float), 70)


def sandhaufen():
    p = part("Sandhaufen")
    a, b = np.array(lin("#c9a76c")), np.array(lin("#8f7044"))

    def tone(v):
        k = 0.5 + 0.5 * float(bumps(v[0] * 1.3 + 3, v[2] * 1.3)) - 0.35 * max(0, 0.12 - v[1]) / 0.12
        return tuple(b + (a - b) * min(max(k, 0), 1))
    mound(p, "cloth", 1.20, 1.0, 0.74, 9, 26, tone, 0.03, 0.88)
    # Schaufel steckt im Haufen
    d = np.array([0.42, 0.86, 0.22])
    d /= np.linalg.norm(d)
    s = np.array([0.22, 0.46, 0.10])
    p.tube("cloth", [s, s + d * 1.02], 0.016, lin("#a47a45"), 7)
    e = s + d * 1.02
    u = np.cross(d, (0, 0, 1.0))
    u /= np.linalg.norm(u)
    p.tube("cloth", [e - u * 0.07, e + u * 0.07], 0.015, lin("#a47a45"), 7)
    return p


def pflasterstapel():
    p = part("Pflasterstapel")
    wood = lin("#9a7b52")
    for z in (-0.44, 0, 0.44):                                                                  # Palette
        p.box("cloth", (0, 0.05, z), (1.16, 0.10, 0.10), tuple(v * 0.7 for v in wood), 0)
    for x in np.linspace(-0.53, 0.53, 7):
        p.box("cloth", (x, 0.111, 0), (0.10, 0.022, 0.98), wood, 0)
    greys = [lin(c) for c in ("#8d8c88", "#9a9893", "#7f7e7b", "#a09d95")]
    y = 0.122
    for layer in range(5):
        n = 5 if layer < 4 else 3
        for i in range(n):
            for k in range(4):
                x = -0.55 + 0.22 * i + 0.11
                z = -0.46 + 0.23 * k + 0.115
                if layer == 4 and k == 3:
                    continue
                o = 0.006 * (((i * 3 + k * 5 + layer * 7) % 5) - 2)
                edge = i in (0, n - 1) or k in (0, 3) or layer >= 3
                if not edge:
                    continue
                p.box("cloth", (x + o, y + 0.05, z - o), (0.212, 0.1005, 0.222), greys[(i * 2 + k * 3 + layer) % 4], 0)
        y += 0.10
    for z in (-0.23, 0.23):
        p.add("gloss", strap([(-0.56, 0.12, z), (-0.561, 0.53, z), (0.561, 0.53, z), (0.56, 0.12, z)], 0.018, 0.002, (0, 0, 1)), BLACK, 20)
    return p


def grube():
    """Aufgebrochene Fahrbahn: der Innenraum ist nur gemalt und liegt knapp über y = 0, damit er auf jeder Straße sichtbar ist."""
    p = part("Grube")
    W, D = 1.20, 0.70
    n = 34
    outer, inner, low = [], [], []
    for k in range(n):
        a = math.tau * k / n
        c, s = math.cos(a), math.sin(a)
        q = 1 / max(abs(c) / 1.0, abs(s) / 1.0)
        j = 0.030 * math.sin(k * 2.4) + 0.022 * math.sin(k * 5.1 + 1)
        inner.append((c * q * (W - 0.10 + j), s * q * (D - 0.09 + j)))
        outer.append((c * q * (W + 0.05 + j * 1.8), s * q * (D + 0.05 + j * 1.8)))
    asphalt, edge, soil, deep = lin("#3c3d3f"), lin("#1c1c1d"), lin("#5b4632"), lin("#0c0a08")
    A = lambda q, y: (q[0], y, q[1])  # noqa: E731
    t, col = [], []
    for k in range(n):
        o0, o1, i0, i1 = outer[k], outer[(k + 1) % n], inner[k], inner[(k + 1) % n]
        up = 0.030 + 0.010 * math.sin(k * 3.7)
        up2 = 0.030 + 0.010 * math.sin(((k + 1) % n) * 3.7)
        t += facing([[A(o0, 0.0), A(o1, 0.0), A(i1, up2)], [A(o0, 0.0), A(i1, up2), A(i0, up)]], (0, 1, 0))
        col += [[asphalt] * 3] * 2
        mid = -np.array([(i0[0] + i1[0]) / 2, 0, (i0[1] + i1[1]) / 2])
        t += facing([[A(i0, up), A(i1, up2), A(i1, 0.010)], [A(i0, up), A(i1, 0.010), A(i0, 0.010)]], mid)
        col += [[edge] * 3] * 2
        # gemalte Wände: hinten (-z) hell bis tief hinein, vorn verdeckt der Rand
        g0, g1 = np.array(i0) * (0.78, 0.60) + (0, 0.05), np.array(i1) * (0.78, 0.60) + (0, 0.05)
        t += facing([[A(i0, 0.010), A(i1, 0.010), A(g1, 0.010)], [A(i0, 0.010), A(g1, 0.010), A(g0, 0.010)]], (0, 1, 0))
        lit = 0.45 + 0.45 * max(0.0, -i0[1] / D)
        s_ = tuple(v * lit for v in soil)
        col += [[s_, s_, s_], [s_, s_, s_]]
        t += facing([[A(g0, 0.010), A(g1, 0.010), (0, 0.010, 0.05)]], (0, 1, 0))
        col += [[deep] * 3]
        low.append((g0, s_))
    p.mesh.tris(MATS["cloth"], t, np.array(col, float), 0)
    # freigelegtes Rohr und Kabel am Boden der Grube
    p.tube("plastic", [(-0.86, 0.004, 0.02), (0.86, 0.004, 0.02)], 0.030, lin("#3a2012"), 8)
    p.tube("plastic", catmull([(-0.84, 0.010, 0.22), (-0.3, 0.010, 0.16), (0.3, 0.010, 0.24), (0.84, 0.010, 0.18)], 3), 0.010, lin("#16283f"), 5)
    # Brocken am Rand
    for k, (x, z, s) in enumerate(((-1.32, -0.25, 0.13), (-1.28, 0.30, 0.10), (0.2, 0.84, 0.12), (0.62, 0.86, 0.09), (1.34, 0.12, 0.12), (1.30, -0.46, 0.08), (-0.4, -0.85, 0.10), (-0.75, 0.83, 0.08))):
        p.box("cloth", (x, s * 0.22, z), (s * 1.7, s * 0.55, s * 1.2), asphalt if k % 3 else lin("#6b675f"), s * 0.12, rot_y(k * 1.1) @ rot_z(0.12 * math.sin(k)))
    return p


def schubkarre():
    """Schubkarre: Rad vorn (-Z), Griffe hinten; Ursprung am Boden unter der Radachse (kippen = drehen um X in Achshöhe)."""
    p = part("Schubkarre")
    r = 0.19
    p.rev("rubber", [(-0.030, 0.11), (-0.044, 0.150), (-0.026, r - 0.004), (0, r), (0.026, r - 0.004), (0.044, 0.150), (0.030, 0.11)], (0, r, 0), "x", BLACK, 18, 45)
    p.rev("metal", [(-0.060, 0), (-0.060, 0.022), (-0.020, 0.030), (-0.030, 0.112)], (0, r, 0), "x", RED, 14, 30)
    p.rev("metal", [(0.030, 0.112), (0.020, 0.030), (0.060, 0.022), (0.060, 0)], (0, r, 0), "x", RED, 14, 30)
    p.tube("metal", [(-0.085, r, 0), (0.085, r, 0)], 0.009, STEEL, 6)
    rail = catmull([(0.075, r, -0.01), (0.105, 0.24, 0.10), (0.17, 0.32, 0.36), (0.25, 0.38, 0.80), (0.28, 0.56, 1.12), (0.28, 0.60, 1.36)], 3)
    p.tube("metal", rail, 0.0165, lin("#3a5f3a"), 8, mirror=True)
    p.tube("rubber", [(0.28, 0.588, 1.24), (0.28, 0.602, 1.40)], 0.021, BLACK, 8, mirror=True)
    p.tube("metal", catmull([(0.235, 0.375, 0.72), (0.24, 0.20, 0.79), (0.245, 0.014, 0.82), (0.245, 0.014, 0.92), (0.262, 0.30, 0.93), (0.262, 0.47, 0.96)], 2), 0.013, lin("#3a5f3a"), 6, mirror=True)
    p.tube("metal", [(-0.24, 0.20, 0.79), (0.24, 0.20, 0.79)], 0.010, lin("#3a5f3a"), 6)
    # Mulde: außen und innen
    R = lambda w, z0, z1, y0, y1: [(x * w, lerp(y0, y1, (z - z0) / (z1 - z0)), z) for x, z in ((-1, lerp(z0, z1, 0.12)), (-0.80, z0), (0.80, z0), (1, lerp(z0, z1, 0.12)), (1, lerp(z0, z1, 0.88)), (0.80, z1), (-0.80, z1), (-1, lerp(z0, z1, 0.88)))]  # noqa: E731
    out = [R(0.17, 0.30, 0.74, 0.330, 0.385), R(0.285, 0.12, 0.90, 0.50, 0.52), R(0.330, 0.02, 0.97, 0.635, 0.62)]
    p.add("metal", loft(out, True, False), lin("#4d7a4d"), 35)
    inn = [[tuple(np.array(v) * (0.965, 1, 1) + (0, 0.010, 0)) for v in ring] for ring in out]
    t = loft(inn, True, False)
    p.add("metal", [[a, c, b] for a, b, c in t], lin("#6b675a"), 35)
    rim = np.array([*out[2], out[2][0]]) + (0, 0.004, 0)
    p.tube("metal", rim, 0.011, lin("#4d7a4d"), 6, False)
    return p


def rohr_stapel():
    p = part("Rohr_Stapel")
    r, L = 0.080, 2.40
    col = lin("#b4552a")
    step = 2 * r - 0.0085
    rows = []
    for k in range(4):
        rows.append((-1.5 * step + k * step, 0.0565 + r))
    for k in range(3):
        rows.append((-step + k * step, 0.0565 + r + step * 0.866))
    for k in range(2):
        rows.append((-0.5 * step + k * step, 0.0565 + r + 2 * step * 0.866))
    for i, (z, y) in enumerate(rows):
        dx = 0.03 * math.sin(i * 2.3)
        flip = 1 if i % 2 else -1
        prof = [(-L / 2, r - 0.012), (-L / 2, r - 0.004), (L / 2 - 0.13, r - 0.004), (L / 2 - 0.12, r + 0.001), (L / 2, r + 0.001), (L / 2, r - 0.010)]
        if flip < 0:
            prof = [(-a, b) for a, b in prof[::-1]]
        c = (dx, y, z)
        p.rev("gloss", prof, c, "x", tuple(v * (1 - 0.06 * (i % 3)) for v in col), 14, 35)
        for s in (-1, 1):                                                                       # dunkles Inneres
            q = [(s * L / 2, r - 0.011), (s * (L / 2 - 0.25), r - 0.012), (s * (L / 2 - 0.25), 0)]
            p.rev("plastic", q if s > 0 else q, c, "x", lin("#1d0e07"), 14, 35)
    for x in (-0.75, 0.75):
        p.box("cloth", (x, 0.03, 0), (0.08, 0.06, 0.86), lin("#9a7b52"), 0)
        for s in (-1, 1):
            p.box("cloth", (x, 0.095, s * (2 * step + 0.012)), (0.06, 0.07, 0.05), lin("#8a6c46"), 0)
        path = [(x, 0.03, -0.36), (x, 0.06 + r, -2 * step - 0.004), (x, 0.06 + r * 2 + 2 * step * 0.866, -0.5 * step - r * 0.55), (x, 0.063 + r * 2 + 2 * step * 0.866, 0.5 * step + r * 0.55), (x, 0.06 + r, 2 * step + 0.004), (x, 0.03, 0.36)]
        p.add("cloth", strap(path, 0.035, 0.004, (1, 0, 0)), lin("#2f6fc0"), 30)
    return p


def dixi():
    """Mobiles Klo: Tür nach vorn (-Z), Ursprung Mitte Boden."""
    p = part("Dixi")
    shell, trim, light = lin("#1f7f86"), lin("#155a60"), lin("#e4e8e6")
    w, y0, y1 = 0.56, 0.14, 2.08
    p.box("plastic", (0, 0.10, 0), (1.18, 0.09, 1.18), DARK, 0.02)
    for x in (-0.42, 0.42):
        p.box("plastic", (x, 0.03, 0), (0.14, 0.06, 1.12), DARK, 0.01)
    ring = lambda k, y: [(x * k, y, z * k) for x, z in rounded([(-w, -w), (w, -w), (w, w), (-w, w)], 0.07, 3).exterior.coords[:-1]]  # noqa: E731
    p.add("plastic", loft([ring(1.0, y0), ring(1.0, y1)]), shell, 40)
    p.add("plastic", loft([ring(1.045, y1 - 0.02), ring(1.045, y1 + 0.05), ring(0.98, y1 + 0.10)]), trim, 35)
    n = 9                                                                                       # gewölbtes, lichtdurchlässiges Dach
    rings = []
    for k in range(n + 1):
        x = lerp(-0.535, 0.535, k / n)
        y = y1 + 0.095 + 0.13 * (1 - (x / 0.56) ** 2)
        rings.append([(x, y1 + 0.08, -0.535), (x, y, -0.535), (x, y, 0.535), (x, y1 + 0.08, 0.535)])
    p.add("gloss", loft(rings), light, 40)
    for s in (-1, 1):                                                                           # Seiten: Felder und Lüftung
        for z0 in (-0.24, 0.24):
            p.box("plastic", (s * w, 0.92, z0), (0.024, 1.20, 0.38), trim, 0.010)
            p.box("plastic", (s * w, 0.92, z0), (0.034, 1.10, 0.30), shell, 0.012)
        for k in range(5):
            p.box("plastic", (s * (w + 0.002), 1.70 + 0.05 * k, 0), (0.014, 0.018, 0.80), BLACK, 0)
    p.box("plastic", (0, 1.0, w), (0.90, 1.5, 0.024), trim, 0.010)
    p.box("plastic", (0, 1.0, w), (0.80, 1.4, 0.034), shell, 0.012)
    z = -w
    p.box("plastic", (0, 1.09, z), (0.86, 1.86, 0.030), trim, 0.010)                                # Tür
    p.box("plastic", (0.01, 1.09, z - 0.008), (0.76, 1.76, 0.036), light, 0.014)
    p.box("plastic", (0.01, 0.62, z - 0.022), (0.56, 0.62, 0.016), lin("#c9cfcc"), 0.007)
    p.box("plastic", (0.01, 1.42, z - 0.022), (0.56, 0.56, 0.016), lin("#c9cfcc"), 0.007)
    for k in range(4):
        p.box("plastic", (0.01, 1.80 + 0.035 * k, z - 0.026), (0.44, 0.012, 0.008), BLACK, 0)
    p.box("plastic", (0.33, 1.06, z - 0.030), (0.09, 0.20, 0.020), DARK, 0.008)                     # Schloss mit Besetzt-Anzeige
    p.tube("metal", [(0.33, 1.00, z - 0.036), (0.33, 1.00, z - 0.070), (0.33, 1.09, z - 0.070), (0.33, 1.09, z - 0.036)], 0.009, STEEL, 6)
    p.box("gloss", (0.33, 1.135, z - 0.041), (0.05, 0.022, 0.004), lin("#2f8a48"), 0)
    for y in (0.35, 1.10, 1.80):
        p.tube("plastic", [(-0.43, y - 0.05, z - 0.014), (-0.43, y + 0.05, z - 0.014)], 0.016, DARK, 8)
    for x, y, s in ((0, 1.42, 1),):                                                               # Zeichen: Tropfen statt Marke
        p.rev("gloss", [(0, 0.085), (0.006, 0.082), (0.008, 0)], (x + 0.01, y - 0.02, z - 0.0275), "z", shell, 16, 30) if s < 0 else None
        ring2 = [(0.01 + 0.08 * math.cos(a), y - 0.03 + 0.08 * math.sin(a) + (0.07 if abs(a - math.pi / 2) < 0.01 else 0), z - 0.0315) for a in np.linspace(0, math.tau, 17)[:-1]]
        p.add("gloss", loft([[(a, b, c + 0.004) for a, b, c in ring2], ring2]), shell, 20)
    p.tube("plastic", [(0.36, y0, 0.44), (0.36, 2.42, 0.44)], 0.050, DARK, 10)                      # Entlüftungsrohr
    p.rev("plastic", [(0, 0.05), (0.01, 0.075), (0.05, 0.070), (0.065, 0)], (0.36, 2.41, 0.44), "y", DARK, 12, 40)
    return p


BUILD = {
    "MW_Schuettung": mw_schuettung, "MW_Leuchte": leuchte, "KM_Besen": km_besen, "KO_Rolltor": ko_rolltor, "KO_Buehne": ko_buehne, "KO_Schlitten": ko_schlitten,
    "AB_Saeule": ab_saeule, "AB_Arm": ab_arm, "AB_Arm2": ab_arm2, "AB_Schub": ab_schub, "AB_Kreuz": ab_kreuz,
    "Rollcontainer": rollcontainer, "Sackkarre": sackkarre, "SackkarrePakete": sackkarre_pakete, "Paket_a": paket("a"), "Paket_b": paket("b"), "Paket_c": paket("c"),
    "Scannergeraet": scannergeraet, "Knoellchen": knoellchen, "Block": block,
    "BG_Unterwagen": bg_unterwagen, "BG_Oberwagen": bg_oberwagen, "BG_Ausleger": bg_ausleger, "BG_Stiel": bg_stiel, "BG_Loeffel": bg_loeffel, "BG_Zylinder": bg_zylinder, "BG_Kolben": bg_kolben,
    "Bake": bake, "Baulampe": baulampe, "Bauzaun": bauzaun, "Sandhaufen": sandhaufen, "Pflasterstapel": pflasterstapel, "Grube": grube, "Schubkarre": schubkarre,
    "Rohr_Stapel": rohr_stapel, "Dixi": dixi,
}
BIG = {"MW_Schuettung", "KM_Besen", "KO_Rolltor", "KO_Buehne", "AB_Saeule", "AB_Arm", "AB_Arm2", "AB_Kreuz", "Rollcontainer", "Sackkarre", "BG_Unterwagen", "BG_Oberwagen", "BG_Ausleger",
       "BG_Stiel", "BG_Loeffel", "Bauzaun", "Sandhaufen", "Pflasterstapel", "Grube", "Schubkarre", "Rohr_Stapel", "Dixi"}


# ------------------------------------------------------------------ Punkte
def points():
    def wagon(cls):
        lo, hi = cls(1).mesh.bounds()
        s = cls.SPEC
        return {"halb": [cls.HW, (hi[1]) / 2, max(-lo[2], hi[2])], "hoehe": hi[1], "kasten": [list(lo), list(hi)], "achsen_z": list(cls.AXLES), "rad_radius": s["radius"], "rad_x": cls.WX}
    hx, hy, hz = MW_HINGE
    sx, sy, sz = MW_STEP
    kf = KO_FLOOR
    ab = AB_BASE
    return {
        "_hinweis": "Erzeugt von tools/build_betrieb.py, nicht von Hand ändern. Meter, y hoch, vorn -Z. Orte in Wagenkoordinaten, wenn nicht anders gesagt; Winkel in Grad um X (rotation.x), beim Kran und Bagger positiv = nach oben.",
        "muellwagen": {
            **wagon(Muellwagen),
            "MW_Schuettung": {"drehpunkt": list(MW_HINGE), "winkel_unten": 0, "winkel_gekippt": MW_TILT, "winkel_fahrt": -20,
                              "tonne_im_teil": list(MW_BIN), "tonne_dreh_y": -90, "tonne_am_boden": [hx + MW_BIN[0], 0, hz + MW_BIN[2]], "kragen_im_teil": list(MW_LIP),
                              "hinweis": "Bei winkel_unten steht die Tonne (bin240, Ursprung Bodenmitte) auf der Straße, ihre Vorderseite am Wagen. Tonne als Kind des Teils mit tonne_im_teil und tonne_dreh_y einhängen."},
            "wanne": {"unterkante": MW_OPEN[0], "oberkante": MW_OPEN[1], "halbe_breite": MW_OPEN[2], "z": 3.46, "mitte": [0, 1.35, 3.0], "wurfziel": [0, 1.30, 2.95]},
            "MW_Leuchte": {"orte": [[-0.86, 2.805, -3.05], [0.86, 2.805, -3.05], [-0.86, 3.13, 2.75], [0.86, 3.13, 2.75]], "hinweis": "Umhüllt die gelbe Haube des Wagens; einblenden, wenn sie blinkt."},
            "trittbrett": [{"fuss": [-sx, sy + 0.01, sz], "griff_aussen": [-1.265, 1.75, 3.49], "griff_heck": [-1.12, 2.0, 3.55], "blick_y_grad": 0},
                           {"fuss": [sx, sy + 0.01, sz], "griff_aussen": [1.265, 1.75, 3.49], "griff_heck": [1.12, 2.0, 3.55], "blick_y_grad": 0}],
            "bedienkasten": [[-1.13, 1.50, 3.53], [1.13, 1.50, 3.53]], "stand_bedienen": [[-1.45, 0, 4.05], [1.45, 0, 4.05]], "stand_tonne": [0, 0, hz + MW_BIN[2] + 0.75],
            "tuer": [[-1.75, 0, -3.15], [1.75, 0, -3.15]]},
        "kehrmaschine": {
            **wagon(Kehrmaschine),
            "KM_Besen": {"orte": [[-KM_BRUSH[0], 0, KM_BRUSH[2]], [KM_BRUSH[0], 0, KM_BRUSH[2]]], "drehsinn_y": [-1, 1], "radius": 0.375, "hub_fahrt": 0.10,
                         "hinweis": "Ursprung am Boden; drehen um Y, beide werfen zur Mitte. Hochgefahren höchstens hub_fahrt anheben."},
            "MW_Leuchte": {"orte": [[0, 2.04, -0.56]], "massstab": 0.9}, "saugmund": [0, 0.03, -1.12], "spruehduesen": [[-0.60, 0.30, -1.95], [0.60, 0.30, -1.95]], "tuer": [[-1.2, 0, -1.4]]},
        "koffer": {
            **wagon(Koffer),
            "KO_Rolltor": {"zu": [0, KO_TOP, KO_DOOR_Z], "hub": KO_TOP - KO_FLOOR - 0.10, "schneiden_ueber_y": KO_TOP, "scale_offen": 0.05, "griff_zu": [0, KO_FLOOR + 0.17, KO_DOOR_Z + 0.04],
                           "hinweis": "Ursprung an der Oberkante. Öffnen: scale.y 1 -> scale_offen (rollt sich nach oben auf) oder um `hub` schieben und über schneiden_ueber_y abschneiden."},
            "KO_Buehne": {"drehpunkt": list(KO_HINGE), "winkel_zu": -90, "winkel_waagerecht": 0, "y_oben": kf, "y_unten": 0.09, "y_boden_winkel": 1.5, "groesse": [2.2, 1.6], "mitte_im_teil": [0, 0, 0.80],
                          "hinweis": "Oberseite = Ladefläche. Ganz unten liegt die Plattform 9 cm hoch (Rippen auf der Straße), die Vorderkante erreicht mit y_boden_winkel fast den Boden."},
            "KO_Schlitten": {"drehpunkt": list(KO_HINGE), "hinweis": "Fährt mit der Bühne auf und ab, dreht nie mit."},
            "laderaum": {"boden_y": kf, "von": [-KO_OPEN, kf, -1.70], "bis": [KO_OPEN, KO_TOP, KO_DOOR_Z - 0.08], "plaetze_rollcontainer": [[-0.55, kf, -1.2], [0.55, kf, -1.2], [-0.55, kf, -0.35], [0.55, kf, -0.35]]},
            "stand_bedienen": [1.75, 0, 4.0], "bedienteil": [1.21, 1.2, 3.55], "tuer": [[-1.65, 0, -2.45], [1.65, 0, -2.45]]},
        "abschlepper": {
            **wagon(Abschlepper),
            "plattform": {"y": AB_DECK, "z": [-1.28, 3.66], "halbe_breite": 1.14, "auto_mitte": [0, AB_DECK, 1.22]},
            "warnbalken": {"mitte": [0, 2.672, -2.95], "hauben": [[-0.55, 2.672, -2.95], [0.55, 2.672, -2.95]], "haube_groesse": [0.50, 0.10, 0.24]},
            "AB_Saeule": {"drehpunkt": list(ab), "dreht": "y"}, "AB_Arm": {"im_teil": "AB_Saeule", "drehpunkt": list(AB_TOP), "laenge": AB_L1, "winkel": [-10, 70]},
            "AB_Arm2": {"im_teil": "AB_Arm", "drehpunkt": list(AB_KNEE), "laenge": AB_L2, "winkel": [-178, 5]},
            "AB_Schub": {"im_teil": "AB_Arm2", "drehpunkt": list(AB_OUT), "ausschub_z": [0, -1.2], "haken": list(AB_HOOK)},
            "AB_Kreuz": {"im_teil": "AB_Schub", "drehpunkt": list(AB_HOOK), "gurt_laenge": AB_STRAP, "schlaufen": [[x, -AB_STRAP, z] for x in (-0.90, 0.90) for z in (-1.27, 1.27)],
                         "hinweis": "Hängt immer lotrecht: Drehung des Arms gegenrechnen. Schlaufenmitte = Radmitte, Haken also Radmitte + gurt_laenge."},
            "ruhe": {"saeule_y": -90, "arm": 3, "arm2": -176, "ausschub": 0, "kreuz_liegt": [0, 1.55, 1.2]},
            "arbeit": {"saeule_y": -120, "arm": 42, "arm2": -50, "ausschub": -0.9},
            "stand_bedienen": [1.75, 0, -1.70], "tuer": [[-1.65, 0, -2.55], [1.65, 0, -2.55]]},
        "bagger": {
            "BG_Oberwagen": {"im_teil": "BG_Unterwagen", "drehpunkt": list(BG_SLEW), "dreht": "y"}, "BG_Ausleger": {"im_teil": "BG_Oberwagen", "drehpunkt": list(BG_BOOM), "laenge": BG_L1, "winkel": [-15, 62]},
            "BG_Stiel": {"im_teil": "BG_Ausleger", "drehpunkt": [0, 0, -BG_L1], "laenge": BG_L2, "winkel": [-150, -35]}, "BG_Loeffel": {"im_teil": "BG_Stiel", "drehpunkt": [0, 0, -BG_L2], "spitze": [0, -0.318, -0.488], "winkel": [-110, 20]},
            "BG_Zylinder": {"im_teil": "BG_Ausleger", "drehpunkt": list(BG_ZA), "hinweis": "Rohr (-Z) auf BG_Kolben richten: look_at in jedem Bild, in dem sich der Stiel dreht."},
            "BG_Kolben": {"im_teil": "BG_Stiel", "drehpunkt": list(BG_ZB), "hinweis": "Stange (+Z) auf BG_Zylinder richten, also mit -Z davon weg."},
            "ruhe": {"ausleger": 40, "stiel": -125, "loeffel": -60}, "graben": {"ausleger": 8, "stiel": -75, "loeffel": -15}, "heben": {"ausleger": 42, "stiel": -110, "loeffel": -85},
            "sitz": [0, 0.72, 0.04], "sitz_im_teil": "BG_Oberwagen", "hebel": [[-0.33, 0.93, -0.193], [0.33, 0.93, -0.193]], "fuesse": [[-0.12, 0.15, -0.40], [0.12, 0.15, -0.40]]},
        "zustellung": {
            "Sackkarre": {"ursprung": "Achse", "y_stehend": SK_R, "winkel_fahren": 38, "griffe": [[-0.175, 1.10, 0.08], [0.175, 1.10, 0.08]], "stand_schieben": [0, -SK_R, 0.55], "hinweis": "SackkarrePakete hat denselben Ursprung. Fahren: rotation.x = winkel_fahren kippt die Griffe nach hinten (+Z)."},
            "Rollcontainer": {"groesse": [0.8, 1.7, 0.7], "griffe": [[-0.39, 1.15, 0.34], [0.39, 1.15, 0.34]], "stand_schieben": [0, 0, 0.75]},
            "pakete": {"Paket_" + k: list(v) for k, v in PARCELS.items()},
            "Scannergeraet": {"griff": [0, 0, 0.03], "lichtfenster": [0, 0.008, -0.106]}, "Block": {"griff": [0, 0.013, 0.03]}, "Knoellchen": {"groesse": [0.112, 0.164]}},
        "baustelle": {"Baulampe": {"auf_bake_y": 1.197, "glas_mitte": [0, 0.195, 0]}, "Bauzaun": {"breite": 3.5, "hoehe": 2.0, "raster": 3.52}, "Grube": {"oeffnung": [2.4, 1.4]},
                      "Schubkarre": {"griffe": [[-0.28, 0.595, 1.32], [0.28, 0.595, 1.32]], "achse_y": 0.19, "stand_schieben": [0, 0, 1.75]}, "Dixi": {"tuer": [0, 0, -1.05]}},
    }


def clean(v):
    if isinstance(v, dict):
        return {k: clean(q) for k, q in v.items()}
    if isinstance(v, (list, tuple, np.ndarray)):
        return [clean(q) for q in v]
    return round(float(v), 4) if isinstance(v, (int, float, np.floating)) and not isinstance(v, bool) else v


def write(folder=None, check=False):
    parts = [f() for f in BUILD.values()]
    roots = [p.node() for p in parts]
    target = Path(folder or OUT)
    target.mkdir(parents=True, exist_ok=True)
    size = Writer().write(target / "betrieb.glb", roots)
    for p in parts:
        lo, hi = p.mesh.bounds()
        n, m = p.count(), 2500 if p.name in BIG else 600
        print(f"  {p.name:16s} {n:5d} Dreiecke  {hi[0] - lo[0]:.2f} × {hi[1] - lo[1]:.2f} × {hi[2] - lo[2]:.2f} m, y {lo[1]:.3f}…{hi[1]:.3f}{'  ÜBER DEM BUDGET' if n > m else ''}")
    print(f"  betrieb.glb: {size / 1024:.0f} KB, {sum(p.count() for p in parts)} Dreiecke")
    if not folder:
        POINTS.write_text(json.dumps(clean(points()), ensure_ascii=False, indent=1) + "\n")
    if check:
        from build_rescue import joints
        joints(parts, ("Pflasterstapel", "Grube", "Sandhaufen", "Bauzaun", "Schubkarre", "Rohr_Stapel"))
