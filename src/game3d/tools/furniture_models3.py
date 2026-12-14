"""Straßenmöbel, dritter Teil: Laternen, Ampel, Schilder, Wartehäuschen, Litfaßsäule, Automaten und Auslagen.

Bedruckte Flächen tragen einen Platz (slot): Der Name ist die Kennung im Druck-Atlas (`timetable`, `sign:stop`) oder ein
Platzhalter (`face`, `ad`), den das Aufstellen mit `prints` belegt.
"""

import math

from furniture_geo import V, Geo, arc_points, bez, quad_bez, rounded_path
from furniture_models import BLACK, DARK, GREY, IRON, RUBBER, STEEL, WHITE, ZINC, seeded

T = True

MAST_HEIGHT = 7.2
ARM_REACH = 1.5
LANTERN_HEIGHT = 4.1


# ------------------------------------------------------------------------------------------------ Laternen


def mast_lamp(g: Geo):
    """Peitschenmast an Hauptstraßen: Fuß mit Kragen und Türchen, schlanker Mast, Bogen zur Fahrbahn (+X), Leuchte mit
    Rippen und leuchtendem Glas nach unten."""
    col = 0x4a5056
    dk = 0x34383c
    H = MAST_HEIGHT
    # Fuß und Mast als ein Drehkörper: Platte, Kragen, Sockel, Verjüngung
    g.lathe([(0.0, 0.0), (0.24, 0.0), (0.24, 0.05), (0.2, 0.08), (0.2, 0.14), (0.17, 0.18), (0.16, 0.78), (0.19, 0.8), (0.19, 0.86),
             (0.12, 0.9), (0.1, 1.0)], g.n(16, 8), "metal", col)
    g.lathe([(0.1, 1.0), (0.095, 2.5), (0.075, 4.5), (0.062, H - 0.45)], g.n(14, 6), "metal", col, caps=False)
    g.lathe([(0.062, H - 0.45), (0.0, H - 0.44)], g.n(14, 6), "metal", col, caps=False)
    if g.L1:
        # Türchen im Sockel (Wartungsklappe) mit Rahmen, Schloss und Schrauben
        g.box(0.0, 0.46, 0.168, 0.2, 0.46, 0.02, "metal", dk, bevel=0.008, seg=1)
        g.box(0.0, 0.46, 0.182, 0.15, 0.4, 0.012, "metal", 0x585e64, bevel=0.005, seg=1)
        g.cyl((0.0, 0.5, 0.19), (0.0, 0.5, 0.215), 0.014, 0.014, 8, "metal", 0xa0a4a8)
    if g.L0:
        for sx in (-1, 1):
            g.cyl((sx * 0.07, 0.25, 0.19), (sx * 0.07, 0.25, 0.2), 0.009, 0.009, 6, "metal", ZINC)
            g.cyl((sx * 0.07, 0.67, 0.19), (sx * 0.07, 0.67, 0.2), 0.009, 0.009, 6, "metal", ZINC)
        for k in range(6):
            a = k / 6 * math.tau
            g.cyl((math.cos(a) * 0.2, 0.05, math.sin(a) * 0.2), (math.cos(a) * 0.2, 0.065, math.sin(a) * 0.2), 0.014, 0.014, 6, "metal", 0x6a7076)
        # Mastringe und Kabelschelle, Nummernschild
        for y in (2.9, 5.6):
            g.ring(0.0, y, 0.0, 0.092 - (y - 2.5) * 0.0045, 0.01, 14, 4, "metal", col, axis="y")
        g.box(0.0, 1.55, 0.095, 0.1, 0.06, 0.006, "plastic", 0xd8d6cc)
    # Ausleger: Rohr im Bogen, verjüngt
    arm = bez((0, H - 0.45, 0), (0, H + 0.3, 0), (ARM_REACH * 0.45, H + 0.3, 0), (ARM_REACH, H + 0.12, 0), 8 if g.L0 else 4)
    g.tube(arm, [0.062 - 0.02 * i / (len(arm) - 1) for i in range(len(arm))], g.n(10, 5), "metal", col)
    if g.L0:
        # Strebe unter dem Bogen und Kragen am Ansatz
        g.tube([V(0, H - 1.1, 0), V(ARM_REACH * 0.55, H + 0.2, 0)], 0.018, 6, "metal", col, caps=False)
        g.ring(0.0, H - 0.4, 0.0, 0.07, 0.014, 12, 4, "metal", dk, axis="y")
    # Leuchte: länglicher Körper mit Rippen, Glasboden leuchtet
    cx, cy = ARM_REACH + 0.1, H + 0.04
    prof = [(0.001, 0.13), (0.14, 0.125), (0.27, 0.085), (0.335, 0.03), (0.34, -0.005)]
    from mathutils import Matrix

    stretch = Matrix.Translation((cx, cy, 0.0)) @ Matrix.Diagonal((1.25, 1.0, 0.8, 1.0))
    g.lathe(prof, g.n(22, 10), "metal", dk, xf=stretch)
    if g.L0:
        for k in range(-3, 4):
            g.box(cx + k * 0.09, cy + 0.125, 0.0, 0.018, 0.035, 0.2 - abs(k) * 0.03, "metal", 0x2a2e32, bevel=0.004, seg=1)
        g.cyl((ARM_REACH - 0.08, H + 0.1, 0.0), (ARM_REACH + 0.2, H + 0.07, 0.0), 0.034, 0.034, 10, "metal", dk)
    # Glasboden (leuchtet) und Rahmen
    g.lathe([(0.3, -0.004), (0.27, -0.03), (0.0, -0.045)], g.n(22, 10), "light", 0xffe2b0,
            xf=Matrix.Translation((cx, cy, 0.0)) @ Matrix.Diagonal((1.25, 1.0, 0.8, 1.0)), caps=False)


def lantern(g: Geo):
    """Laterne für Wohnstraßen und Plätze: gerippter Fuß, Mast mit Ringen, Leiterstrebe, Laterne mit Glas, Dach, Spitze."""
    col = 0x27332e
    top = LANTERN_HEIGHT - 0.1
    # Fuß (kannelierter Sockel, Kragen) und Mast
    g.lathe([(0.0, 0.0), (0.19, 0.0), (0.19, 0.06), (0.15, 0.1), (0.145, 0.82), (0.17, 0.86), (0.17, 0.92), (0.105, 0.96), (0.075, 1.02)],
            g.n(14, 8), "metal", col)
    g.lathe([(0.075, 1.02), (0.055, 3.9), (0.05, top)], g.n(12, 6), "metal", col, caps=False)
    if g.L1:
        # Kanneluren am Sockel
        n = 8 if g.L0 else 6
        for k in range(n):
            a = k / n * math.tau
            g.box(math.cos(a) * 0.147, 0.46, math.sin(a) * 0.147, 0.03, 0.62, 0.03, "metal", 0x303c36, ry=-a)
        g.box(0.0, 0.42, 0.15, 0.1, 0.3, 0.012, "metal", 0x1e2824, bevel=0.004, seg=1)
    if g.L0:
        for y, r in ((1.4, 0.085), (2.6, 0.075), (3.3, 0.065)):
            g.ring(0.0, y, 0.0, r * 0.82 + 0.02, 0.013, 14, 4, "metal", col, axis="y")
        # Leiterstrebe (Querholz) und Zierbögen unter der Laterne
        g.tube([V(-0.22, 3.55, 0.0), V(0.22, 3.55, 0.0)], 0.012, 6, "metal", col)
        for sx in (-0.22, 0.22):
            g.sphere(sx, 3.55, 0.0, 0.022, 0.022, 0.022, 6, 3, "metal", col)
        for k in range(4):
            a = k / 4 * math.tau + math.pi / 4
            c, s = math.cos(a), math.sin(a)
            curve = quad_bez(V(c * 0.05, top - 0.35, s * 0.05), V(c * 0.2, top - 0.3, s * 0.2), V(c * 0.15, top, s * 0.15), 5)
            g.tube(curve, 0.01, 4, "metal", col, caps=False)
    # Haltering und Laterne
    g.lathe([(0.0, top - 0.04), (0.12, top - 0.04), (0.14, top), (0.1, top + 0.04), (0.16, top + 0.06)], g.n(12, 6), "metal", col)
    sides = 6
    r_top, r_bot, g0, g1 = 0.22, 0.15, top + 0.06, top + 0.61
    for k in range(sides):
        a0 = (k / sides) * math.tau
        a1 = ((k + 1) / sides) * math.tau
        p = lambda a, r, y: V(math.cos(a) * r, y, math.sin(a) * r)  # noqa: E731
        if g.L0:
            g.quad(p(a0, r_bot, g0), p(a0, r_top, g1), p(a1, r_top, g1), p(a1, r_bot, g0), "light", 0xffdca2, both=True)
    if not g.L0:
        g.lathe([(r_bot, g0), (r_top, g1)], sides, "light", 0xffdca2, caps=False)
    # Glühkörper in der Mitte
    g.sphere(0.0, (g0 + g1) / 2, 0.0, 0.06, 0.09, 0.06, g.n(8, 5), 4, "light", 0xfff6dc)
    for k in range(sides):
        a = (k / sides) * math.tau
        g.cyl((math.cos(a) * r_bot, g0, math.sin(a) * r_bot), (math.cos(a) * r_top, g1, math.sin(a) * r_top), 0.012 if g.L0 else 0.016, 0.012 if g.L0 else 0.016, 4 if g.L1 else 3, "metal", col)
    # Dach: gestuft, Dachrand, Spitze
    g.lathe([(0.31, g1), (0.3, g1 + 0.03), (0.2, g1 + 0.12), (0.06, g1 + 0.26), (0.001, g1 + 0.3)], sides, "metal", col)
    if g.L0:
        g.lathe([(0.0, g1 - 0.02), (0.3, g1 - 0.02), (0.31, g1 + 0.0), (0.0, g1 + 0.0)], 12, "metal", col)
        g.cyl((0, g1 + 0.3, 0), (0, g1 + 0.4, 0), 0.012, 0.012, 6, "metal", col)
        g.sphere(0, g1 + 0.42, 0, 0.03, 0.03, 0.03, 8, 4, "metal", col)
        g.cyl((0, g1 + 0.44, 0), (0, g1 + 0.58, 0), 0.01, 0.002, 5, "metal", col)
    elif g.L1:
        g.cyl((0, g1 + 0.3, 0), (0, g1 + 0.5, 0), 0.03, 0.004, 5, "metal", col)
    # Fuß der Laterne (Becher)
    g.lathe([(0.0, g0 - 0.02), (0.12, g0 - 0.02), (0.15, g0)], g.n(12, 6), "metal", col, caps=True)


# ---------------------------------------------------------------------------------------------- Litfaßsäule


def ad_column(g: Geo):
    """Litfaßsäule: gestufter Sockel mit Klappe, Plakattrommel (bedruckt), Rahmen, Kuppel mit Zierring und Spitze."""
    col = 0x2a3a2a
    # Sockel
    g.lathe([(0.0, 0.0), (0.84, 0.0), (0.84, 0.06), (0.78, 0.09), (0.74, 0.12), (0.72, 0.3), (0.0, 0.3)], g.n(28, 12), "paint", col)
    if g.L1:
        g.ring(0.0, 0.3, 0.0, 0.7, 0.025, g.n(28, 12), 5, "metal", 0x58664f, axis="y")
    # Plakattrommel
    g.lathe([(0.68, 0.3), (0.68, 2.7)], g.n(32, 12), "print", 0xffffff, slot="litfass", caps=False, uv=True)
    # Dach: Ring, Kranz, Kuppel
    g.lathe([(0.7, 2.7), (0.74, 2.72), (0.74, 2.78), (0.7, 2.8)], g.n(28, 12), "paint", col)
    g.lathe([(0.7, 2.8), (0.66, 2.82), (0.45, 3.0), (0.2, 3.2), (0.1, 3.3), (0.0, 3.4)], g.n(28, 12), "paint", col)
    g.lathe([(0.0, 3.4), (0.07, 3.4), (0.06, 3.46), (0.0, 3.46)], g.n(10, 6), "metal", 0x7a6a3a)
    g.cyl((0, 3.46, 0), (0, 3.78, 0), 0.05, 0.004, g.n(8, 5), "metal", 0x7a6a3a)
    if g.L0:
        # Rahmen: waagerechte Reifen und Teiler um die Trommel
        for y in (0.3, 2.7):
            g.ring(0.0, y, 0.0, 0.684, 0.016, 36, 4, "metal", 0x58664f, axis="y")
        for k in range(10):
            a = k / 10 * math.tau
            g.box(math.cos(a) * 0.688, 1.5, math.sin(a) * 0.688, 0.02, 2.4, 0.024, "metal", 0x58664f, ry=-a)
        # Klappe im Sockel mit Schloss, Lüftungsschlitzen
        g.box(0.72, 0.17, 0.0, 0.03, 0.22, 0.34, "metal", 0x3a4a3a, bevel=0.006, seg=1)
        for k in range(4):
            g.box(0.738, 0.1 + k * 0.045, 0.0, 0.012, 0.016, 0.24, "plastic", 0x101410)
        g.cyl((0.74, 0.17, 0.12), (0.76, 0.17, 0.12), 0.014, 0.014, 8, "metal", 0xb0b4b8)
        # Zierperlen am Kranz
        for k in range(24):
            a = k / 24 * math.tau
            g.sphere(math.cos(a) * 0.745, 2.76, math.sin(a) * 0.745, 0.018, 0.018, 0.018, 5, 3, "metal", 0x7a6a3a)
        # Rippen auf der Kuppel
        for k in range(8):
            a = k / 8 * math.tau
            g.tube([V(math.cos(a) * 0.66, 2.83, math.sin(a) * 0.66), V(math.cos(a) * 0.44, 3.0, math.sin(a) * 0.44), V(math.cos(a) * 0.2, 3.2, math.sin(a) * 0.2)], 0.012, 4, "metal", 0x58664f, caps=False)


# ------------------------------------------------------------------------------------------------- Schilder


def _pole(g: Geo, height: float, r=0.035):
    g.cyl((0, 0.0, 0), (0, height, 0), r, r, g.n(10, 5), "metal", 0x9a9ea4)
    g.cyl((0, height, 0), (0, height + 0.02, 0), r + 0.004, r + 0.004, g.n(10, 5), "metal", 0x808488)
    if g.L0:
        g.lathe([(0.0, 0.0), (0.06, 0.0), (0.045, 0.06), (r, 0.1)], 10, "metal", 0x808488)


def _clamp(g: Geo, y: float, r=0.035):
    g.cyl((0, y - 0.02, 0), (0, y + 0.02, 0), r + 0.01, r + 0.01, g.n(10, 5), "metal", 0x7a7e84)
    if g.L0:
        g.box(0.0, y, 0.05, 0.05, 0.04, 0.03, "metal", 0x6a6e74, bevel=0.004, seg=1)
        g.cyl((0.0, y, 0.062), (0.0, y, 0.075), 0.01, 0.01, 6, "metal", ZINC)


def sign_round(g: Geo):
    """Rundes Verkehrsschild (Vorderseite +Z), Druck im Platz `face`."""
    y = 2.4
    _pole(g, 2.75)
    g.disc(0.0, y, 0.0455, 0.3, g.n(32, 12), "print", 0xffffff, slot="face", uvdisc=True)
    g.lathe([(0.0, 0.0), (0.3, 0.0), (0.3, 0.02), (0.0, 0.02)], g.n(32, 12), "metal", 0x8e9298, rx=math.pi / 2, y=y, z=0.0235)
    if g.L1:
        g.ring(0.0, y, 0.0335, 0.3, 0.0135, g.n(32, 12), 5, "metal", 0xb0b4b8, axis="z")
    _clamp(g, y + 0.15)
    _clamp(g, y - 0.17)


def sign_triangle(g: Geo):
    """Dreieck (Vorfahrt gewähren, Spitze unten), Druck im Platz `face`."""
    y = 2.4
    _pole(g, 2.8)
    g.quad(V(-0.3, y - 0.3, 0.0455), V(0.3, y - 0.3, 0.0455), V(0.3, y + 0.3, 0.0455), V(-0.3, y + 0.3, 0.0455), "print", 0xffffff, slot="face", both=False)
    tri = [(-0.3, 0.25), (0.3, 0.25), (0.0, -0.3)]
    g.prism(tri, "xy", 0.025, 0.0445, "metal", 0x8e9298, bevel=0.01, seg=1, y=y)
    if g.L1:
        g.prism([(-0.31, 0.26), (0.31, 0.26), (0.0, -0.32)], "xy", 0.036, 0.042, "metal", 0xb0b4b8, y=y)
    _clamp(g, y + 0.15)
    _clamp(g, y - 0.15)


def sign_square(g: Geo):
    """Quadratisches Schild (Fußgängerüberweg), Druck im Platz `face`."""
    y = 2.4
    _pole(g, 2.75)
    g.quad(V(-0.3, y - 0.3, 0.0455), V(0.3, y - 0.3, 0.0455), V(0.3, y + 0.3, 0.0455), V(-0.3, y + 0.3, 0.0455), "print", 0xffffff, slot="face", both=False)
    g.box(0.0, y, 0.0345, 0.62, 0.62, 0.02, "metal", 0x8e9298, bevel=0.025, seg=2)
    _clamp(g, y + 0.2)
    _clamp(g, y - 0.2)


def sign_wide(g: Geo):
    """Breites Schild (Einbahnstraße), Druck im Platz `face`."""
    y = 2.4
    _pole(g, 2.7)
    g.quad(V(-0.4, y - 0.15, 0.0455), V(0.4, y - 0.15, 0.0455), V(0.4, y + 0.15, 0.0455), V(-0.4, y + 0.15, 0.0455), "print", 0xffffff, slot="face", both=False)
    g.box(0.0, y, 0.0345, 0.82, 0.32, 0.02, "metal", 0x8e9298, bevel=0.02, seg=2)
    _clamp(g, y + 0.1)
    _clamp(g, y - 0.1)


def stop_sign(g: Geo):
    """Haltestellenschild: Mast, rundes H-Schild beidseitig, Fahrplankasten; Vorderseite +Z."""
    g.cyl((0, 0.0, 0), (0, 2.9, 0), 0.04, 0.04, g.n(10, 5), "metal", GREY)
    g.cyl((0, 2.9, 0), (0, 2.93, 0), 0.046, 0.046, g.n(10, 5), "metal", 0x4a4e54)
    if g.L0:
        g.lathe([(0.0, 0.0), (0.08, 0.0), (0.06, 0.08), (0.04, 0.14)], 12, "metal", 0x4a4e54)
        g.ring(0.0, 0.5, 0.0, 0.05, 0.008, 10, 4, "metal", 0x4a4e54, axis="y")
    # Schild
    y = 2.65
    g.disc(0.0, y, 0.0345, 0.25, g.n(32, 12), "print", 0xffffff, slot="sign:stop", uvdisc=True)
    g.disc(0.0, y, -0.0345, 0.25, g.n(32, 12), "print", 0xffffff, slot="sign:stop", uvdisc=True, flip=True)
    g.lathe([(0.0, -0.03), (0.255, -0.03), (0.255, 0.03), (0.0, 0.03)], g.n(32, 12), "metal", 0xd8d8d0, rx=math.pi / 2, y=y)
    if g.L1:
        g.ring(0.0, y, 0.0, 0.255, 0.014, g.n(32, 12), 5, "metal", 0xe0e0d8, axis="z")
        for yy in (y + 0.16, y - 0.16):
            g.cyl((0, yy - 0.02, 0), (0, yy + 0.02, 0), 0.052, 0.052, 8, "metal", 0x4a4e54)
    # Fahrplankasten: Rahmen, Glasscheibe, Druck
    cy = 1.5
    g.box(0.0, cy, 0.0, 0.46, 0.62, 0.05, "metal", 0x2a2e34, bevel=0.012, seg=2)
    g.quad(V(-0.2, cy - 0.28, 0.0255), V(0.2, cy - 0.28, 0.0255), V(0.2, cy + 0.28, 0.0255), V(-0.2, cy + 0.28, 0.0255), "print", 0xffffff, slot="timetable")
    if g.L1:
        g.quad(V(-0.2, cy - 0.28, 0.0262), V(0.2, cy - 0.28, 0.0262), V(0.2, cy + 0.28, 0.0262), V(-0.2, cy + 0.28, 0.0262), "glass", 0x1a2830)
        for yy in (cy + 0.2, cy - 0.2):
            g.box(0.0, yy, -0.04, 0.08, 0.05, 0.03, "metal", 0x4a4e54)
    if g.L0:
        for sx in (-1, 1):
            for sy in (-1, 1):
                g.cyl((sx * 0.21, cy + sy * 0.29, 0.025), (sx * 0.21, cy + sy * 0.29, 0.034), 0.008, 0.008, 6, "metal", ZINC)


# -------------------------------------------------------------------------------------------------- Ampel


def signal_pole(g: Geo):
    """Ampelmast: Mast mit Sockeltür, Gehäuse mit drei Linsen und Blenden zur Fahrbahn (+Z), Fußgängerlicht (+X), Taster.
    Linsenmitten bei y = 3,03 / 2,75 / 2,47 und z = 0,285 (das Spiel schaltet sie, siehe props.signals)."""
    col = 0x6a6e74
    blk = 0x17191b
    g.lathe([(0.0, 0.0), (0.12, 0.0), (0.12, 0.2), (0.09, 0.24), (0.07, 0.3), (0.065, 3.3), (0.0, 3.3)], g.n(14, 6), "metal", col)
    g.lathe([(0.0, 0.0), (0.15, 0.0), (0.15, 0.03), (0.12, 0.05), (0.0, 0.05)], g.n(14, 6), "metal", 0x3a3c40)
    if g.L1:
        g.box(0.0, 0.5, 0.068, 0.12, 0.34, 0.016, "metal", 0x50545a, bevel=0.005, seg=1)
        g.cyl((0.0, 0.55, 0.078), (0.0, 0.55, 0.09), 0.012, 0.012, 6, "metal", ZINC)
        g.cyl((0, 3.3, 0), (0, 3.35, 0), 0.07, 0.05, g.n(10, 5), "metal", 0x3a3c40)
    if g.L0:
        for y in (1.0, 2.3):
            g.ring(0.0, y, 0.0, 0.067, 0.008, 12, 4, "metal", 0x50545a, axis="y")
        g.tube([V(0.0, 1.0, -0.075), V(0.0, 2.6, -0.075)], 0.008, 4, "plastic", 0x202020, caps=False)
    # Gehäuse: Kasten, Rückplatte mit Rand, Linsen mit Blenden
    g.box(0.0, 2.75, 0.17, 0.3, 0.92, 0.22, "plastic", blk, bevel=0.03, seg=2)
    if g.L1:
        g.box(0.0, 2.75, 0.11, 0.44, 1.06, 0.018, "plastic", 0x222426, bevel=0.01, seg=1)
        g.box(0.0, 2.75, 0.1, 0.46, 1.08, 0.008, "plastic", 0xe8e8e0)
        g.box(0.0, 2.75, 0.0, 0.08, 0.5, 0.1, "metal", 0x3a3c40)  # Halter am Mast
    for i, color in enumerate((0x3a0c0a, 0x3a2a0a, 0x0a2a16)):
        y = 3.03 - i * 0.28
        g.disc(0.0, y, 0.2855, 0.095, g.n(20, 8), "glass", color)
        if g.L1:
            # Linsenfassung und Blende (Dach und Wangen über der Linse)
            g.ring(0.0, y, 0.285, 0.1, 0.008, g.n(20, 8), 4, "plastic", 0x0a0b0c, axis="z")
            g.box(0.0, y + 0.115, 0.34, 0.24, 0.012, 0.13, "plastic", blk, bevel=0.004, seg=1)
            if g.L0:
                for sx in (-1, 1):
                    g.box(sx * 0.118, y + 0.055, 0.34, 0.012, 0.12, 0.13, "plastic", blk)
    # Fußgängerlicht an der Seite (+X): zwei Linsen (Mann rot, Mann grün), Blenden
    g.box(0.17, 2.05, 0.0, 0.16, 0.46, 0.22, "plastic", blk, bevel=0.02, seg=2)
    for i, color in enumerate((0x3a0c0a, 0x0a2a16)):
        y = 2.16 - i * 0.2
        g.disc(0.252, y, 0.0, 0.07, g.n(16, 8), "glass", color, normal="x")
        if g.L1:
            g.box(0.28, y + 0.08, 0.0, 0.07, 0.01, 0.18, "plastic", blk)
    g.cyl((0.08, 2.05, 0.0), (0.12, 2.05, 0.0), 0.03, 0.03, 8, "metal", 0x3a3c40)
    # Anforderungstaster (gelb) mit Pfeilplatte und Knopf
    g.box(0.0, 1.05, 0.1, 0.12, 0.2, 0.08, "plastic", 0xd8b020, bevel=0.012, seg=1)
    if g.L1:
        g.box(0.0, 1.1, 0.146, 0.08, 0.06, 0.01, "plastic", 0x1a1a1a)
        g.cyl((0.0, 1.0, 0.14), (0.0, 1.0, 0.16), 0.022, 0.022, 10, "metal", 0xc0c4c8)
        g.box(0.0, 0.94, 0.146, 0.05, 0.02, 0.01, "plastic", 0x303030)


# ----------------------------------------------------------------------------------------- Wartehäuschen


def tram_shelter(g: Geo):
    """Wartehäuschen der Stadtbahn: Alu-Rahmen, Glaswände mit Sichtstreifen, Dach mit Lichtband, Sitzbank, beidseitig
    bedruckte Vitrine (Platz `ad`), Infotafel. 4,2 × 1,5 × 2,4 m, Vorderseite +Z."""
    w, d, h = 4.2, 1.5, 2.4
    fr = 0x5a6066
    glass = 0x24323a
    # Pfosten
    for x in (w / 2, -w / 2, w / 2 - 1.3):
        g.box(x, h / 2, -d / 2, 0.07, h, 0.07, "metal", fr, bevel=0.01, seg=1)
        if x != w / 2 - 1.3:
            g.box(x, h / 2, d / 2 - 0.2, 0.07, h, 0.07, "metal", fr, bevel=0.01, seg=1)
    # Glas: Rückwand links (x −2.1 … 0.8) beidseitig, Seitenwand links
    def pane(x0, x1, y0, y1, z):
        g.quad(V(x0, y0, z), V(x1, y0, z), V(x1, y1, z), V(x0, y1, z), "glass", glass, both=True)

    pane(-w / 2, w / 2 - 1.3, 0.1, h - 0.1, -d / 2)
    g.quad(V(-w / 2, 0.1, -d / 2 + 0.0), V(-w / 2, 0.1, d / 2 - 0.2), V(-w / 2, h - 0.1, d / 2 - 0.2), V(-w / 2, h - 0.1, -d / 2), "glass", glass, both=True)
    g.quad(V(w / 2, 0.1, -d / 2), V(w / 2, h - 0.1, -d / 2), V(w / 2, h - 0.1, d / 2 - 0.2), V(w / 2, 0.1, d / 2 - 0.2), "glass", glass, both=True)
    # Rahmenleisten unten und oben, Sichtstreifen
    for y in (0.08, h - 0.08):
        g.box(-0.65, y, -d / 2, w - 1.3, 0.05, 0.06, "metal", fr, bevel=0.008, seg=1)
        g.box(-w / 2, y, -0.1, 0.06, 0.05, d - 0.3, "metal", fr, bevel=0.008, seg=1)
    if g.L1:
        g.box(-0.65, 1.25, -d / 2 + 0.002, w - 1.3, 0.08, 0.004, "plastic", 0xe0e0d8)
        g.box(-w / 2 + 0.002, 1.25, -0.1, 0.004, 0.08, d - 0.3, "plastic", 0xe0e0d8)
        g.box(w / 2 - 0.002, 1.25, -0.1, 0.004, 0.08, d - 0.3, "plastic", 0xe0e0d8)
    if g.L0:
        # Zwischenholm in den Glasflächen
        g.box(-0.65 - 0.7, h / 2, -d / 2, 0.04, h - 0.2, 0.04, "metal", fr)
        g.box(-0.65 + 0.7 + 0.1, h / 2, -d / 2, 0.04, h - 0.2, 0.04, "metal", fr)
    # Werbevitrine (rechts an der Rückwand): Rahmen, Glas, Druck auf beiden Seiten
    vx = w / 2 - 0.65
    g.box(vx, 1.15, -d / 2, 1.3, 2.0, 0.14, "metal", 0x3a3e44, bevel=0.012, seg=2)
    for zs in (1, -1):
        z = -d / 2 + zs * 0.0715
        g.quad(V(vx - 0.575 * zs, 0.275, z), V(vx + 0.575 * zs, 0.275, z), V(vx + 0.575 * zs, 2.025, z), V(vx - 0.575 * zs, 2.025, z), "print", 0xffffff, slot="ad")
    # Dach: Rahmen, Dachhaut, Lichtband an der Unterseite, Dachrinne
    g.box(0.0, h + 0.06, 0.0, w + 0.3, 0.1, d + 0.2, "metal", 0x4a5056, bevel=0.025, seg=2)
    if g.L1:
        g.box(0.0, h + 0.12, 0.0, w + 0.1, 0.03, d, "stone", 0x7a8086)
        g.box(0.0, h - 0.0, 0.0, w - 0.1, 0.008, d - 0.2, "light", 0xe8f0f8)
        g.box(0.0, h + 0.015, d / 2 + 0.07, w + 0.3, 0.04, 0.05, "metal", 0x3a3e44, bevel=0.01, seg=1)
    # Sitzbank an der Rückwand (links), Lehne, Stützen
    g.box(-0.7, 0.46, -d / 2 + 0.3, 2.2, 0.05, 0.36, "plastic", 0x8a9096, bevel=0.012, seg=1)
    if g.L1:
        for x in (0.25, -1.65, -0.7):
            g.box(x, 0.23, -d / 2 + 0.3, 0.04, 0.45, 0.3, "metal", 0x6a7076, bevel=0.005, seg=1)
        g.box(-0.7, 0.78, -d / 2 + 0.1, 2.2, 0.28, 0.04, "plastic", 0x8a9096, bevel=0.012, seg=1, rx=-0.15)
    # Infotafel am Pfosten (leuchtet)
    if g.L1:
        g.box(w / 2 - 1.3, 1.8, d / 2 - 0.22, 0.4, 0.5, 0.06, "metal", 0x25282c, bevel=0.01, seg=1)
        g.box(w / 2 - 1.3, 1.85, d / 2 - 0.188, 0.32, 0.22, 0.004, "light", 0xffa020)
        g.box(w / 2 - 1.3, 1.6, d / 2 - 0.188, 0.32, 0.08, 0.004, "glass", 0x15191c)


# ----------------------------------------------------------------------------------- Kisten, Ständer, Tafeln


def _crate_shell(g: Geo, y0: float, top: bool):
    c = 0xf0f0f0
    h = 0.3
    for sz in (-1, 1):
        g.box(0.0, y0 + h / 2, sz * 0.14, 0.4, h, 0.022, "plastic", c, bevel=0.004, seg=1, tint=T)
    for sx in (-1, 1):
        g.box(sx * 0.189, y0 + h / 2, 0.0, 0.022, h, 0.3, "plastic", c, bevel=0.004, seg=1, tint=T)
    g.box(0.0, y0 + 0.02, 0.0, 0.38, 0.03, 0.28, "plastic", 0xe0e0e0, tint=T)
    if g.L1:
        # Griffausschnitte an den Schmalseiten und Rippen
        for sx in (-1, 1):
            g.box(sx * 0.19, y0 + 0.22, 0.0, 0.026, 0.045, 0.12, "plastic", 0x303030)
        for yy in (0.1, 0.17):
            for sz in (-1, 1):
                g.box(0.0, y0 + yy, sz * 0.153, 0.38, 0.012, 0.006, "plastic", 0xd8d8d8, tint=T)
        # Innenseiten zwischen den Wänden (Fächer)
        for k in (-1, 0, 1):
            g.box(k * 0.1, y0 + h / 2, 0.0, 0.008, h - 0.05, 0.28, "plastic", 0xe8e8e8, tint=T)
    if g.L0 and top:
        for ix in range(5):
            for iz in range(4):
                x = -0.16 + ix * 0.08
                z = -0.105 + iz * 0.07
                g.cyl((x, y0 + 0.04, z), (x, y0 + 0.24, z), 0.027, 0.027, 8, "glass", 0x3a5a2a)
                g.cyl((x, y0 + 0.24, z), (x, y0 + 0.3, z), 0.012, 0.013, 8, "glass", 0x3a5a2a)
                g.cyl((x, y0 + 0.3, z), (x, y0 + 0.31, z), 0.014, 0.014, 8, "metal", 0xc8b030)


def crates(layers: int):
    def build(g: Geo):
        for i in range(layers):
            _crate_shell(g, i * 0.305, i == layers - 1)
        if not g.L0:
            top = layers * 0.305 - 0.002
            g.quad(V(-0.19, top, 0.14), V(0.19, top, 0.14), V(0.19, top, -0.14), V(-0.19, top, -0.14), "print", 0xffffff, slot="crate",
                   uv=[(0, 0), (1, 0), (1, 1), (0, 1)])

    return build


def news_rack(g: Geo):
    """Zeitungsständer: Gestell, schräges Fach mit Titelseiten (Druck `papers`), Front +Z."""
    frame = 0x6a6e74
    tilt = 0.9
    for x in (-0.45, 0.45):
        g.tube([V(x, 0.0, -0.15), V(x, 1.0, -0.05)], 0.013, g.n(8, 4), "metal", frame)
        g.tube([V(x, 0.0, 0.2), V(x, 0.5, 0.15)], 0.013, g.n(8, 4), "metal", frame)
        if g.L1:
            g.box(x, 0.02, 0.025, 0.03, 0.02, 0.4, "metal", frame, bevel=0.004, seg=1)
    # Fachplatte, um X gekippt; ihre Vorderseite zeigt nach (0, sin t, cos t), ihre Höhe nach (0, cos t, -sin t)
    g.box(0.0, 0.715, 0.04, 0.92, 0.52, 0.02, "metal", 0x3a3e44, bevel=0.006, seg=1, rx=-tilt)
    ctr = V(0.0, 0.715, 0.04)
    up = V(0.0, math.cos(tilt), -math.sin(tilt))
    front = V(0.0, math.sin(tilt), math.cos(tilt))
    o = ctr + front * 0.0115
    g.quad(o + up * -0.25 + V(-0.45, 0, 0), o + up * -0.25 + V(0.45, 0, 0), o + up * 0.25 + V(0.45, 0, 0), o + up * 0.25 + V(-0.45, 0, 0), "print", 0xffffff, slot="papers")
    if g.L1:
        g.box(0.0, 1.0, -0.05, 0.96, 0.12, 0.03, "metal", 0x3a3e44, bevel=0.008, seg=1)
        g.box(0.0, 0.5, 0.2, 0.92, 0.03, 0.025, "metal", 0x4a4e54, bevel=0.005, seg=1)


def a_frame(g: Geo):
    """Aufsteller (Kundenstopper): zwei Tafeln als Dach mit Scharnier und Kette; Druck im Platz `face` (beide Seiten)."""
    wood = 0x5a3e28
    for side in (1, -1):
        tilt = side * -0.18
        z = side * 0.09
        g.box(0.0, 0.43, z, 0.62, 0.86, 0.03, "wood", wood, bevel=0.008, seg=1, rx=tilt)
        ct, st = math.cos(tilt), math.sin(tilt)

        def pt(u, v, side=side, z=z, ct=ct, st=st):
            # Punkt auf der Außenseite der gekippten Tafel (Vorderseite = Richtung side · Z)
            return V(u, 0.43 + v * ct - side * 0.0165 * st, z + v * st + side * 0.0165 * ct)

        quad = [pt(-0.27, -0.37), pt(0.27, -0.37), pt(0.27, 0.37), pt(-0.27, 0.37)]
        if side < 0:
            quad = [quad[1], quad[0], quad[3], quad[2]]
        g.quad(*quad, "print", 0xffffff, slot="face")
        if g.L1:
            g.box(0.0, 0.03, z, 0.64, 0.05, 0.04, "wood", 0x4a3220, bevel=0.006, seg=1)
    if g.L0:
        g.cyl((-0.31, 0.84, 0), (0.31, 0.84, 0), 0.012, 0.012, 8, "metal", ZINC)
        g.tube([V(-0.28, 0.5, 0.0), V(-0.26, 0.3, 0.0), V(-0.3, 0.1, 0.0)], 0.004, 4, "metal", GREY, caps=False)
        g.tube([V(0.28, 0.5, 0.0), V(0.26, 0.3, 0.0), V(0.3, 0.1, 0.0)], 0.004, 4, "metal", GREY, caps=False)


# ------------------------------------------------------------------------- Automaten und Kästen


def ticket_machine(g: Geo):
    """Fahrscheinautomat der Stadtbahn: schmaler Schrank mit Dach, Bildschirm, Tasten, Münz- und Kartenleser; Front +Z."""
    body = 0x2f4a66
    g.box(0.0, 0.85, 0.0, 0.5, 1.7, 0.36, "metal", body, bevel=0.02, seg=2)
    g.box(0.0, 1.74, 0.0, 0.58, 0.08, 0.44, "metal", 0x25384e, bevel=0.015, seg=2)
    g.box(0.0, 0.04, 0.0, 0.56, 0.08, 0.42, "stone", 0x6a6e72, bevel=0.01, seg=1)
    # Kopfschild (leuchtet), Bildschirm, Tastenfeld
    g.box(0.0, 1.6, 0.185, 0.42, 0.16, 0.012, "light", 0x58a8e8)
    g.box(0.0, 1.28, 0.185, 0.36, 0.28, 0.014, "glass", 0x10181e, bevel=0.004, seg=1)
    if g.L1:
        g.box(0.0, 1.28, 0.193, 0.3, 0.22, 0.004, "light", 0x3a8ad0)
        g.box(0.0, 1.0, 0.19, 0.32, 0.22, 0.02, "metal", 0x1e2a38, bevel=0.006, seg=1)
        # Münzeinwurf, Kartenleser, Ausgabeschacht, Hilfe-Knopf
        g.box(0.12, 0.72, 0.19, 0.08, 0.1, 0.02, "metal", 0x15181b, bevel=0.004, seg=1)
        g.box(-0.1, 0.72, 0.19, 0.14, 0.1, 0.02, "metal", 0x15181b, bevel=0.004, seg=1)
        g.box(0.0, 0.46, 0.19, 0.3, 0.1, 0.03, "plastic", 0x0e1012, bevel=0.006, seg=1)
        g.cyl((0.18, 0.9, 0.18), (0.18, 0.9, 0.205), 0.02, 0.02, 10, "plastic", 0xd02a1f)
    if g.L0:
        for ix in range(3):
            for iy in range(4):
                g.box(-0.1 + ix * 0.1, 1.07 - iy * 0.05, 0.205, 0.07, 0.035, 0.012, "plastic", 0xc4c8cc if (ix + iy) % 3 else 0x58a868, bevel=0.003, seg=1)
        g.box(0.12, 0.72, 0.201, 0.04, 0.006, 0.004, "plastic", 0x000000)
        g.cyl((0.2, 1.74, 0.1), (0.2, 1.84, 0.1), 0.012, 0.012, 6, "metal", GREY)
        g.box(0.2, 1.86, 0.1, 0.1, 0.04, 0.12, "metal", 0x1e2a38, bevel=0.005, seg=1)
        for sx in (-1, 1):
            g.cyl((sx * 0.23, 0.12, 0.17), (sx * 0.23, 0.12, 0.185), 0.012, 0.012, 6, "metal", ZINC)


def parcel_station(g: Geo):
    """Paketstation (grau, ohne Zeichen): Fächer in Reihen, Bedienfeld mit Bildschirm in der Mitte, kleines Dach; Front +Z."""
    grey = 0x7a7f84
    door = 0x9aa0a6
    W, H, D = 3.0, 2.1, 0.6
    g.box(0.0, H / 2 + 0.06, 0.0, W, H, D, "metal", 0x5a5f64, bevel=0.015, seg=1)
    g.box(0.0, 0.03, 0.0, W + 0.04, 0.06, D + 0.04, "stone", 0x5a5a58)
    g.box(0.0, H + 0.1, 0.02, W + 0.1, 0.06, D + 0.2, "metal", 0x4a4f54, bevel=0.012, seg=1)
    # Bedienfeld in der Mitte
    g.box(0.0, 1.2, D / 2 + 0.005, 0.5, 1.9, 0.02, "metal", 0x2a2e32, bevel=0.006, seg=1)
    g.box(0.0, 1.55, D / 2 + 0.018, 0.4, 0.3, 0.01, "glass", 0x0c1418)
    g.box(0.0, 1.55, D / 2 + 0.024, 0.34, 0.24, 0.004, "light", 0x58a8e8)
    if g.L1:
        g.box(0.0, 1.2, D / 2 + 0.02, 0.2, 0.1, 0.012, "plastic", 0x161a1c)
        g.box(0.0, 0.8, D / 2 + 0.02, 0.2, 0.1, 0.012, "metal", 0x161a1c)
    # Fächer links und rechts: je zwei Spalten, mehrere Reihen
    rows = [0.36, 0.3, 0.3, 0.42, 0.5] if g.L0 else [0.36, 0.3, 0.3, 0.42, 0.5][:5]
    for side in (-1, 1):
        for col in range(2):
            x = side * (0.5 + 0.275 + col * 0.54)
            if side == -1 and col == 0:
                pass
            y = 0.12
            for r in rows:
                if g.L2:
                    g.box(x, y + r / 2, D / 2 + 0.004, 0.5, r - 0.02, 0.01, "metal", door)
                    if g.L1:
                        g.box(x + side * 0.18, y + r / 2, D / 2 + 0.016, 0.07, 0.015, 0.012, "plastic", 0x303438)
                y += r
    if g.L0:
        for k in range(10):
            g.box(-1.4 + k * 0.31, 0.1, D / 2 + 0.004, 0.04, 0.02, 0.01, "metal", 0x202428)


def telecom_cabinet(g: Geo):
    """Verteilerkasten am Gehweg: graues Blechgehäuse auf Sockel, zwei Türen mit Lüftungsschlitzen, Griff und Schloss; Front +Z."""
    c = 0xa0a49c
    g.box(0.0, 0.06, 0.0, 1.26, 0.12, 0.46, "stone", 0x7a7a76, bevel=0.01, seg=1)
    g.box(0.0, 0.66, 0.0, 1.2, 1.08, 0.4, "metal", c, bevel=0.012, seg=1)
    # Dach: leicht schräg
    g.taper(0.0, 1.2, 1.28, 0.0, 1.24, 0.44, 1.18, 0.4, "metal", 0x8a8e86, bevel=0.01, seg=1)
    if g.L1:
        # Zwei Türen mit Spalt
        for sx in (-1, 1):
            g.box(sx * 0.29, 0.66, 0.2, 0.57, 1.0, 0.012, "metal", 0xb2b6ae, bevel=0.005, seg=1)
        g.box(0.0, 0.66, 0.206, 0.012, 1.0, 0.008, "metal", 0x6a6e66)
        g.cyl((0.04, 0.66, 0.21), (0.04, 0.66, 0.235), 0.018, 0.018, 8, "metal", 0x4a4e54)
        g.box(0.04, 0.66, 0.235, 0.06, 0.02, 0.012, "metal", 0x303236)
    if g.L0:
        # Lüftungsschlitze oben und unten, Scharniere, Erdungsschraube
        for sx in (-1, 1):
            for k in range(7):
                g.box(sx * 0.29, 1.02 + k * 0.016, 0.2, 0.4, 0.007, 0.016, "plastic", 0x25282a)
                g.box(sx * 0.29, 0.28 + k * 0.016, 0.2, 0.4, 0.007, 0.016, "plastic", 0x25282a)
            for y in (0.3, 0.66, 1.02):
                g.cyl((sx * 0.57, y, 0.2), (sx * 0.57, y, 0.225), 0.012, 0.012, 6, "metal", 0x6a6e66)
        g.box(0.0, 0.5, 0.206, 0.12, 0.08, 0.006, "plastic", 0xd8d8d0)


MODELS = {
    "mast": (mast_lamp, 3),
    "lantern": (lantern, 3),
    "column": (ad_column, 3),
    "sign_round": (sign_round, 2),
    "sign_triangle": (sign_triangle, 2),
    "sign_square": (sign_square, 2),
    "sign_wide": (sign_wide, 2),
    "stopsign": (stop_sign, 2),
    "signal": (signal_pole, 3),
    "shelter": (tram_shelter, 3),
    "crates1": (crates(1), 2),
    "crates2": (crates(2), 2),
    "crates3": (crates(3), 2),
    "news": (news_rack, 2),
    "aframe": (a_frame, 2),
    "ticket": (ticket_machine, 2),
    "parcel": (parcel_station, 2),
    "cabinet": (telecom_cabinet, 2),
}
