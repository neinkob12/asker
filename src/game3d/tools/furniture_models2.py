"""Straßenmöbel, zweiter Teil: Fahrräder, Roller, Sitzmöbel (Bank, Stühle, Tische, Schirm) und Fahrradbügel."""

import math

from furniture_geo import V, Geo, arc_points, bez, quad_bez, rounded_path
from furniture_models import BLACK, DARK, GREY, IRON, RUBBER, STEEL, WHITE, ZINC, seeded

T = True


# ------------------------------------------------------------------------------------------------- Fahrräder


def _wheel(g: Geo, x: float, hub_z=0.0, spokes=16, R=0.34, hub_w=0.05):
    """Laufrad (Achse Z) mit Reifen, Felge, Nabe und Speichen."""
    g.ring(x, R, 0.0, R - 0.022, 0.022, g.n(26, 10), g.n(6, 4), "rubber", RUBBER, axis="z")
    if g.L1:
        g.ring(x, R, 0.0, R - 0.05, 0.007, g.n(26, 10), 4, "metal", 0xb4b8bc, axis="z")
    g.cyl((x, R, -hub_w / 2), (x, R, hub_w / 2), 0.016, 0.016, g.n(8), "metal", 0x8a8e94)
    if g.L1:
        g.cyl((x, R, -hub_w / 2 - 0.02), (x, R, hub_w / 2 + 0.02), 0.006, 0.006, 5, "metal", ZINC)
    if g.L0:
        for k in range(spokes):
            a = k / spokes * math.tau
            side = 0.02 if k % 2 == 0 else -0.02
            rim = V(x + math.cos(a) * (R - 0.05), R + math.sin(a) * (R - 0.05), 0.0)
            g.cyl((x, R, side), tuple(rim), 0.0022, 0.0022, 3, "metal", 0xa0a4a8, caps=False)
    elif g.lod == 1:
        for k in range(3):
            a = k / 3 * math.pi
            g.box(x, R, 0.0, 0.004, (R - 0.05) * 2, 0.004, "metal", 0xa0a4a8, rz=a)


def _frame_tubes(g: Geo, tubes, color=0xffffff):
    for a, b, r in tubes:
        g.cyl(a, b, r, r, g.n(8, 4), "paint", color, tint=T)


def bicycle(g: Geo):
    """Stadtrad (Diamantrahmen), Vorderrad bei +X. Die Farbe kommt beim Aufstellen (Rahmen)."""
    R = 0.34
    fx, rx = 0.52, -0.52
    _wheel(g, fx, R=R)
    _wheel(g, rx, R=R)
    bb = (0.02, 0.3, 0.0)
    seat = (-0.17, 0.86, 0.0)
    head = (0.42, 0.9, 0.0)
    head_low = (0.44, 0.78, 0.0)
    tubes = [
        (bb, seat, 0.017),  # Sitzrohr
        (bb, head_low, 0.02),  # Unterrohr
        ((seat[0] + 0.02, seat[1] - 0.04, 0.0), (head[0] - 0.02, head[1] - 0.04, 0.0), 0.017),  # Oberrohr
        (head_low, head, 0.024),  # Steuerrohr
    ]
    _frame_tubes(g, tubes)
    for sz in (-0.045, 0.045):
        _frame_tubes(g, [(bb, (rx, R, sz), 0.0105), ((seat[0], seat[1] - 0.04, 0.0), (rx, R, sz), 0.009)])
    # Gabel: zwei Holme zur Achse, leicht gebogen
    for sz in (-0.05, 0.05):
        fork = [V(*head_low), V(0.47, 0.6, sz * 0.9), V(fx - 0.02, 0.45, sz), V(fx, R, sz)]
        g.tube(fork if g.L0 else [fork[0], fork[3]], 0.0105, g.n(8, 4), "paint", 0xffffff, tint=T)
    # Lenker: Vorbau, Stange mit Biegung, Griffe, Bremshebel, Klingel
    g.cyl((0.42, 0.9, 0.0), (0.4, 1.04, 0.0), 0.012, 0.012, g.n(8, 4), "metal", 0x707478)
    bar = [V(0.39, 1.04, -0.28), V(0.4, 1.05, -0.18), V(0.4, 1.05, 0.18), V(0.39, 1.04, 0.28)]
    bar = rounded_path([V(0.34, 1.0, -0.28), V(0.4, 1.05, -0.21), V(0.4, 1.05, 0.21), V(0.34, 1.0, 0.28)], 0.06, 4 if g.L0 else 2)
    g.tube(bar, 0.0115, g.n(8, 4), "metal", 0x707478)
    for sz in (-1, 1):
        g.cyl((0.345, 1.0, sz * 0.2), (0.33, 0.99, sz * 0.285), 0.017, 0.017, g.n(8, 4), "rubber", 0x1a1a1a)
        if g.L1:
            g.box(0.43, 1.02, sz * 0.15, 0.1, 0.012, 0.012, "metal", ZINC, rz=-0.1)
    if g.L0:
        g.cyl((0.4, 1.06, 0.1), (0.4, 1.085, 0.1), 0.028, 0.028, 10, "metal", 0xc0c4c8)
        # Frontlicht am Lenker
        g.cyl((0.45, 0.98, 0.0), (0.49, 0.98, 0.0), 0.026, 0.026, 10, "plastic", 0x2a2a2a)
        g.cyl((0.49, 0.98, 0.0), (0.495, 0.98, 0.0), 0.02, 0.02, 10, "glass", 0xe8e8d0)
    # Sattelstütze und Sattel
    g.cyl((seat[0], seat[1] - 0.05, 0.0), (seat[0] - 0.02, 0.97, 0.0), 0.014, 0.014, g.n(8, 4), "metal", 0x707478)
    g.taper(-0.2, 0.975, 1.0, 0.0, 0.27, 0.14, 0.22, 0.17, "rubber", 0x161616, bevel=0.012, seg=1)
    g.sphere(-0.075, 0.99, 0.0, 0.07, 0.022, 0.04, g.n(10, 5), 3, "rubber", 0x161616, cut=(0, 90)) if g.L1 else None
    if g.L0:
        for sz in (-0.04, 0.04):
            g.tube([V(-0.3, 0.965, sz), V(-0.1, 0.965, sz * 0.7)], 0.004, 4, "metal", 0x707478)
    # Tretlager, Kurbel, Pedale, Kettenblatt, Kette
    g.cyl((bb[0], bb[1], -0.05), (bb[0], bb[1], 0.05), 0.02, 0.02, g.n(8, 4), "metal", 0x707478)
    if g.L1:
        g.ring(bb[0], bb[1], 0.06, 0.075, 0.006, g.n(16, 8), 4, "metal", 0x909498, axis="z")
        g.box(bb[0] - 0.04, bb[1] - 0.05, 0.075, 0.16, 0.025, 0.012, "metal", 0x909498, rz=0.5)
        g.box(bb[0] + 0.04, bb[1] + 0.05, -0.075, 0.16, 0.025, 0.012, "metal", 0x909498, rz=0.5)
        g.box(bb[0] - 0.09, bb[1] - 0.1, 0.12, 0.1, 0.02, 0.07, "rubber", 0x1a1a1a, bevel=0.005, seg=1)
        g.box(bb[0] + 0.09, bb[1] + 0.1, -0.12, 0.1, 0.02, 0.07, "rubber", 0x1a1a1a, bevel=0.005, seg=1)
    if g.L0:
        chain = [V(bb[0], bb[1] + 0.075, 0.06), V(rx, R + 0.03, 0.06), V(rx, R - 0.03, 0.06), V(bb[0], bb[1] - 0.075, 0.06)]
        g.tube(chain, 0.004, 3, "metal", 0x4a4a4e, closed=True)
        g.ring(rx, R, 0.06, 0.03, 0.005, 12, 3, "metal", 0x909498, axis="z")
    # Schutzbleche, Gepäckträger, Rücklicht, Reflektor, Ständer
    if g.L1:
        for x in (fx, rx):
            if x > 0:
                pts = arc_points(x, R, 0.0, R + 0.012, math.radians(150), math.radians(10), 10, "xy")
            else:
                pts = arc_points(x, R, 0.0, R + 0.012, math.radians(160), math.radians(-10), 10, "xy")
            g.tube(pts, [0.012] * len(pts), 4, "paint", 0xffffff, tint=T, caps=False)
        g.box(-0.5, 0.74, 0.0, 0.3, 0.012, 0.11, "metal", 0x404448, bevel=0.004, seg=1)
        g.cyl((-0.66, 0.71, 0.0), (-0.66, 0.78, 0.0), 0.01, 0.01, 6, "plastic", 0xc82a20)
    if g.L0:
        for sz in (-0.045, 0.045):
            g.tube([V(-0.5, 0.74, sz), V(-0.52, 0.34, sz)], 0.006, 4, "metal", 0x404448, caps=False)
        g.box(-0.68, 0.76, 0.0, 0.025, 0.05, 0.08, "light", 0xff3020)
        # Kettenschutz, Ständer, Schloss
        g.tube([V(-0.14, 0.2, -0.07), V(-0.5, 0.31, -0.07)], 0.007, 4, "metal", 0x404448, caps=False)
        lock = rounded_path([V(-0.1, 0.52, 0.0), V(-0.1, 0.4, 0.0), V(0.05, 0.4, 0.0), V(0.05, 0.52, 0.0)], 0.04, 3)
        g.tube(lock, 0.011, 6, "plastic", 0x303030, tint=False)
        g.box(-0.025, 0.54, 0.0, 0.05, 0.03, 0.03, "metal", 0x707478, bevel=0.005, seg=1)


def bicycle_city(g: Geo):
    """Damenrad mit tief liegendem Rahmen und Korb am Lenker, Vorderrad bei +X."""
    R = 0.34
    fx, rx = 0.52, -0.52
    _wheel(g, fx, R=R, spokes=14)
    _wheel(g, rx, R=R, spokes=14)
    bb = (0.0, 0.3, 0.0)
    head_low = (0.44, 0.74, 0.0)
    head = (0.42, 0.94, 0.0)
    seat = (-0.2, 0.78, 0.0)
    # Tiefer Bogen: vom Steuerrohr zum Tretlager, zweiter Bogen unten
    arc = bez(head_low, (0.38, 0.55, 0.0), (0.2, 0.4, 0.0), bb, 6)
    g.tube(arc, 0.02, g.n(8, 4), "paint", 0xffffff, tint=T)
    g.cyl(bb, seat, 0.017, 0.017, g.n(8, 4), "paint", 0xffffff, tint=T)
    g.cyl(head_low, head, 0.024, 0.024, g.n(8, 4), "paint", 0xffffff, tint=T)
    for sz in (-0.045, 0.045):
        _frame_tubes(g, [(bb, (rx, R, sz), 0.0105), ((seat[0], seat[1] - 0.04, 0.0), (rx, R, sz), 0.009)])
        g.cyl((0.45, 0.66, sz), (fx, R, sz), 0.0105, 0.0105, g.n(8, 4), "paint", 0xffffff, tint=T)
    g.cyl((0.45, 0.74, 0.0), (0.45, 0.66, 0.0), 0.022, 0.022, g.n(8, 4), "paint", 0xffffff, tint=T)
    # Lenker (hoch, zurückgebogen), Griffe
    g.cyl(head, (0.38, 1.08, 0.0), 0.012, 0.012, g.n(8, 4), "metal", 0x707478)
    bar = rounded_path([V(0.3, 1.04, -0.3), V(0.4, 1.1, -0.22), V(0.4, 1.1, 0.22), V(0.3, 1.04, 0.3)], 0.07, 4 if g.L0 else 2)
    g.tube(bar, 0.0115, g.n(8, 4), "metal", 0x707478)
    for sz in (-1, 1):
        g.cyl((0.31, 1.04, sz * 0.22), (0.29, 1.03, sz * 0.31), 0.017, 0.017, g.n(8, 4), "rubber", 0x6a4a2a)
    # Korb vorn: Ring oben, Ring unten, Drähte
    bx, by = 0.52, 1.0
    if g.L1:
        g.ring(bx, by + 0.2, 0.0, 0.17, 0.007, g.n(18, 8), 4, "metal", 0x8a6a40, axis="y")
        g.ring(bx, by, 0.0, 0.13, 0.006, g.n(18, 8), 4, "metal", 0x8a6a40, axis="y")
        if g.L0:
            for k in range(14):
                a = k / 14 * math.tau
                g.cyl((bx + math.cos(a) * 0.13, by, math.sin(a) * 0.13), (bx + math.cos(a) * 0.17, by + 0.2, math.sin(a) * 0.17), 0.0035, 0.0035, 4, "metal", 0x8a6a40, caps=False)
        g.cyl((bx - 0.13, by, 0.0), (0.4, 1.08, 0.0), 0.007, 0.007, 4, "metal", 0x8a6a40)
    else:
        g.lathe([(0.12, by), (0.17, by + 0.2)], 6, "metal", 0x8a6a40, x=bx, caps=False)
    # Sattel auf gefederter Stütze
    g.cyl((seat[0] - 0.01, seat[1] - 0.05, 0.0), (seat[0] - 0.02, 0.92, 0.0), 0.014, 0.014, g.n(8, 4), "metal", 0x707478)
    g.taper(-0.22, 0.93, 0.965, 0.0, 0.3, 0.16, 0.24, 0.2, "rubber", 0x6a4a2a, bevel=0.015, seg=1)
    # Kurbel, Pedale, Kettenschutz
    g.cyl((bb[0], bb[1], -0.05), (bb[0], bb[1], 0.05), 0.02, 0.02, g.n(8, 4), "metal", 0x707478)
    if g.L1:
        g.box(0.0, 0.24, 0.075, 0.17, 0.025, 0.012, "metal", 0x909498, rz=0.3)
        g.box(0.09, 0.28, 0.115, 0.1, 0.02, 0.07, "rubber", 0x1a1a1a, bevel=0.005, seg=1)
        # Kettenschutz (Platte)
        g.prism([(-0.5, 0.31), (-0.5, 0.36), (0.1, 0.4), (0.1, 0.22), (0.0, 0.2)], "xy", 0.065, 0.075, "paint", 0xffffff, tint=T)
        # Schutzbleche
        for x in (fx, rx):
            if x < 0:
                pts = arc_points(x, R, 0.0, R + 0.014, math.radians(160), math.radians(-10), 10, "xy")
            else:
                pts = arc_points(x, R, 0.0, R + 0.014, math.radians(150), math.radians(10), 10, "xy")
            g.tube(pts, [0.014] * len(pts), 4, "paint", 0xffffff, tint=T, caps=False)
        g.box(-0.53, 0.74, 0.0, 0.34, 0.014, 0.14, "metal", 0x404448, bevel=0.004, seg=1)
        g.box(-0.62, 0.77, 0.0, 0.02, 0.04, 0.07, "light", 0xff3020)
    if g.L0:
        g.cyl((0.46, 1.05, 0.0), (0.5, 1.05, 0.0), 0.024, 0.024, 10, "plastic", 0x2a2a2a)
        g.cyl((0.5, 1.05, 0.0), (0.505, 1.05, 0.0), 0.018, 0.018, 10, "glass", 0xe8e8d0)
        # Gepäckträgerstreben und Ring-Schloss am Hinterrad
        for sz in (-0.05, 0.05):
            g.tube([V(-0.4, 0.74, sz), V(-0.52, 0.34, sz)], 0.006, 4, "metal", 0x404448, caps=False)
        g.cyl((-0.64, 0.58, -0.05), (-0.64, 0.58, 0.05), 0.035, 0.035, 10, "plastic", 0x2a2a2a)


def bicycle_wreck(g: Geo):
    """Fahrradwrack: rostiger Rahmen ohne Vorderrad, Hinterrad verbogen und ohne Reifen, Sattel fehlt; Vorderseite +X."""
    R = 0.34
    rx = -0.52
    rust = 0x7a4a30
    dark = 0x3a2e26
    # Hinterrad: nur Felge, schief, mit wenigen Speichen
    g.ring(rx, R - 0.02, 0.0, R - 0.05, 0.009, g.n(24, 10), 4, "metal", rust, axis="z")
    g.cyl((rx, R - 0.02, -0.025), (rx, R - 0.02, 0.025), 0.016, 0.016, g.n(8), "metal", rust)
    if g.L0:
        for k in (0, 3, 4, 7, 9, 12):
            a = k / 14 * math.tau
            g.cyl((rx, R - 0.02, 0.0), (rx + math.cos(a) * (R - 0.06), R - 0.02 + math.sin(a) * (R - 0.06), 0.0), 0.0022, 0.0022, 3, "metal", rust, caps=False)
    bb = (0.02, 0.3, 0.0)
    seat = (-0.17, 0.86, 0.0)
    head = (0.42, 0.9, 0.0)
    head_low = (0.44, 0.78, 0.0)
    for a, b, r in ((bb, seat, 0.017), (bb, head_low, 0.02), (head_low, head, 0.024), ((seat[0] + 0.02, seat[1] - 0.04, 0.0), (head[0] - 0.02, head[1] - 0.04, 0.0), 0.017)):
        g.cyl(a, b, r, r, g.n(8, 4), "metal", rust)
    for sz in (-0.045, 0.045):
        g.cyl(bb, (rx, R - 0.02, sz), 0.0105, 0.0105, g.n(8, 4), "metal", rust)
        g.cyl((seat[0], seat[1] - 0.04, 0.0), (rx, R - 0.02, sz), 0.009, 0.009, g.n(8, 4), "metal", rust)
    # Gabel ohne Rad, Stummel
    for sz in (-0.05, 0.05):
        g.tube([V(*head_low), V(0.47, 0.6, sz * 0.9), V(0.5, 0.4, sz)], 0.0105, g.n(8, 4), "metal", rust)
    # Lenker schief, ein Griff fehlt
    g.cyl((0.42, 0.9, 0.0), (0.38, 1.03, 0.04), 0.012, 0.012, g.n(8, 4), "metal", rust)
    g.tube(rounded_path([V(0.3, 1.0, -0.2), V(0.38, 1.03, -0.12), V(0.4, 1.05, 0.22), V(0.34, 1.0, 0.3)], 0.05, 3), 0.0115, g.n(8, 4), "metal", dark)
    g.cyl((0.345, 1.0, 0.2), (0.33, 0.99, 0.285), 0.017, 0.017, g.n(8, 4), "rubber", 0x1a1a1a)
    # Sattelstütze ohne Sattel
    g.cyl((seat[0], seat[1] - 0.05, 0.0), (seat[0] - 0.02, 0.97, 0.0), 0.014, 0.014, g.n(8, 4), "metal", rust)
    g.cyl((seat[0] - 0.02, 0.97, 0.0), (seat[0] - 0.02, 0.99, 0.0), 0.022, 0.022, g.n(8, 4), "metal", dark)
    g.cyl((bb[0], bb[1], -0.05), (bb[0], bb[1], 0.05), 0.02, 0.02, g.n(8, 4), "metal", dark)
    if g.L1:
        g.ring(bb[0], bb[1], 0.06, 0.075, 0.006, g.n(16, 8), 4, "metal", rust, axis="z")
        g.box(bb[0] - 0.04, bb[1] - 0.05, 0.075, 0.16, 0.025, 0.012, "metal", rust, rz=0.5)
    if g.L0:
        # Schlosskette um den Rahmen (das Schloss hält nur noch den Rest fest) und Kettenglieder
        g.ring(0.15, 0.6, 0.0, 0.07, 0.01, 14, 5, "metal", 0x303030, axis="z")
        g.tube([V(0.2, 0.55, 0.0), V(0.3, 0.3, 0.0), V(0.5, 0.2, 0.0)], 0.006, 4, "metal", 0x303030, caps=False)


def scooter(g: Geo):
    """E-Roller, Vorderrad bei +X. Die Farbe (Verleih, erfunden) kommt beim Aufstellen."""
    # Trittbrett: Akku-Gehäuse in der Farbe, griffige Auflage obenauf
    g.taper(0.0, 0.1, 0.18, 0.0, 0.78, 0.17, 0.72, 0.15, "paint", 0xffffff, bevel=0.03, seg=2, tint=T)
    g.box(0.0, 0.183, 0.0, 0.6, 0.008, 0.14, "rubber", 0x1a1a1a, bevel=0.003, seg=1)
    # Räder: Reifen, Felgenscheibe, Nabe
    for x, r in ((0.43, 0.1), (-0.43, 0.1)):
        g.ring(x, r + 0.002, 0.0, r - 0.025, 0.025, g.n(16, 8), g.n(6, 4), "rubber", RUBBER, axis="z")
        g.cyl((x, r + 0.002, -0.03), (x, r + 0.002, 0.03), 0.07, 0.07, g.n(12), "metal", 0x8a8e94)
        if g.L1:
            g.cyl((x, r + 0.002, -0.036), (x, r + 0.002, 0.036), 0.025, 0.025, g.n(8), "plastic", 0x3a3c40)
    if g.L1:
        g.cyl((0.43, 0.1, -0.06), (0.43, 0.1, 0.06), 0.01, 0.01, 6, "metal", ZINC)
    # Lenksäule (leicht nach hinten geneigt), Faltgelenk, Lenker, Griffe, Anzeige
    g.cyl((0.4, 0.16, 0.0), (0.33, 1.02, 0.0), 0.022, 0.02, g.n(10, 6), "paint", 0xffffff, tint=T)
    if g.L1:
        g.cyl((0.397, 0.22, 0.0), (0.39, 0.3, 0.0), 0.03, 0.03, g.n(10, 6), "metal", 0x303236)
        g.cyl((0.385, 0.42, 0.0), (0.378, 0.5, 0.0), 0.028, 0.028, g.n(10, 6), "metal", 0x4a4e52)
        # Gabelholme zum Vorderrad
        for sz in (-0.05, 0.05):
            g.cyl((0.4, 0.2, sz), (0.43, 0.1, sz), 0.012, 0.012, g.n(8, 4), "metal", 0x303236)
    g.tube([V(0.33, 1.02, -0.2), V(0.33, 1.04, -0.12), V(0.33, 1.04, 0.12), V(0.33, 1.02, 0.2)], 0.014, g.n(8, 4), "metal", 0x2a2a2a)
    for sz in (-1, 1):
        g.cyl((0.33, 1.03, sz * 0.2), (0.33, 1.03, sz * 0.27), 0.018, 0.018, g.n(8, 4), "rubber", 0x1a1a1a)
    if g.L1:
        g.box(0.34, 1.06, 0.0, 0.1, 0.035, 0.12, "plastic", 0x202226, bevel=0.01, seg=1)
        g.box(0.348, 1.079, 0.0, 0.07, 0.003, 0.08, "light", 0x40ff90)
        g.box(0.31, 1.04, 0.18, 0.05, 0.015, 0.012, "metal", ZINC)  # Bremshebel
        # Klingel, Vorderlicht
        g.cyl((0.33, 1.06, -0.12), (0.33, 1.08, -0.12), 0.02, 0.02, 8, "metal", 0xc0c4c8)
        g.box(0.42, 0.88, 0.0, 0.025, 0.05, 0.08, "light", 0xfff0c0)
    # Schutzblech hinten, Rücklicht, Ständer
    if g.L1:
        g.prism([(-0.55, 0.17), (-0.34, 0.2), (-0.32, 0.24), (-0.55, 0.22)], "xy", -0.04, 0.04, "paint", 0xffffff, tint=T, bevel=0.005, seg=1)
        g.box(-0.55, 0.16, 0.0, 0.02, 0.03, 0.06, "light", 0xff2820)
        g.tube([V(-0.3, 0.1, 0.0), V(-0.18, 0.0, 0.07)], 0.008, 4, "metal", 0x303236, caps=False)
    if g.L0:
        # Schrauben auf dem Trittbrett, Griffmulden
        for x in (-0.28, 0.28):
            for sz in (-0.06, 0.06):
                g.cyl((x, 0.188, sz), (x, 0.194, sz), 0.01, 0.01, 6, "metal", ZINC)
        g.box(0.0, 0.1, 0.092, 0.3, 0.03, 0.006, "plastic", 0x202226)


# ------------------------------------------------------------------------------------------------- Sitzmöbel


def bench(g: Geo):
    """Bank mit Holzlatten auf gegossenen Seitenteilen; Sitzfläche entlang X, Lehne bei −Z, man sitzt zu +Z."""
    L = 1.8
    wood = 0x7a5634
    iron = 0x25292d
    for sx in (-1, 1):
        x = sx * 0.78
        # Seitenteil: Platte im Umriss (Z–Y) als Prisma, mit Fase
        side = [(0.24, 0.0), (0.2, 0.0), (0.18, 0.4), (-0.16, 0.36), (-0.24, 0.0), (-0.3, 0.0), (-0.3, 0.02), (-0.22, 0.44),
                (-0.3, 0.84), (-0.27, 0.86), (-0.18, 0.5), (0.14, 0.46), (0.22, 0.44), (0.26, 0.08)]
        g.prism([(0.2, 0.0), (0.26, 0.0), (0.22, 0.42), (-0.26, 0.4), (-0.3, 0.86), (-0.34, 0.86), (-0.32, 0.4), (-0.26, 0.0), (-0.2, 0.0),
                 (-0.2, 0.33), (0.18, 0.35)], "zy", x - 0.025, x + 0.025, "metal", iron, bevel=0.006, seg=1)
        # Armlehne: gebogenes Rohr mit Knauf
        arm = rounded_path([V(x, 0.42, 0.22), V(x, 0.66, 0.24), V(x, 0.7, -0.2), V(x, 0.46, -0.24)], 0.08, 4 if g.L0 else 2)
        g.tube(arm, 0.02, g.n(8, 4), "metal", iron)
        if g.L1:
            g.sphere(x, 0.7, 0.24, 0.03, 0.03, 0.03, g.n(10, 5), 4, "metal", iron)
        # Füße mit Gleitern
        if g.L0:
            for z in (0.23, -0.28):
                g.box(x, 0.008, z, 0.07, 0.016, 0.09, "rubber", RUBBER, bevel=0.004, seg=1)
            # Zierrolle im Seitenteil
            scroll = arc_points(x, 0.2, 0.0, 0.1, math.radians(10), math.radians(300), 10, "zy")
            g.tube(scroll, 0.011, 4, "metal", iron, caps=False)
    # Sitzlatten (drei), Rückenlatten (zwei), jeweils Fase und Schrauben
    for i in range(3):
        g.box(0.0, 0.445 + 0.0 * i, 0.13 - i * 0.12 + 0.0, L, 0.04, 0.1, "wood", wood, bevel=0.012, seg=1)
    for i in range(2):
        g.box(0.0, 0.58 + i * 0.16, -0.255 - i * 0.04, L, 0.12, 0.03, "wood", wood, bevel=0.01, seg=1, rx=-0.18)
    if g.L0:
        for sx in (-1, 1):
            x = sx * (0.78 + 0.04)
            for i in range(3):
                g.cyl((x, 0.465, 0.13 - i * 0.12), (x + sx * 0.01, 0.465, 0.13 - i * 0.12), 0.011, 0.011, 6, "metal", ZINC)
            for i in range(2):
                g.cyl((x, 0.58 + i * 0.16, -0.27 - i * 0.04), (x + sx * 0.01, 0.58 + i * 0.16, -0.27 - i * 0.04), 0.011, 0.011, 6, "metal", ZINC)
        # Querstreben unter der Sitzfläche
        g.box(0.0, 0.4, 0.0, L - 0.1, 0.03, 0.04, "metal", iron, bevel=0.004, seg=1)
        g.box(0.0, 0.35, -0.24, L - 0.1, 0.03, 0.03, "metal", iron, bevel=0.004, seg=1)


def bike_stand(g: Geo):
    """Fahrradbügel (Anlehnbügel) aus Rohr mit Fußplatten; Bogen in der X–Y-Ebene."""
    w = 0.4
    path = rounded_path([V(-w, 0.0, 0.0), V(-w, 0.85, 0.0), V(w, 0.85, 0.0), V(w, 0.0, 0.0)], 0.2, 6 if g.L0 else 3)
    g.tube(path, 0.0245, g.n(10, 5), "metal", 0x8a8e94)
    if g.L1:
        g.tube([V(-w, 0.42, 0.0), V(w, 0.42, 0.0)], 0.016, g.n(8, 4), "metal", 0x8a8e94)
        for sx in (-w, w):
            g.cyl((sx, 0.0, 0.0), (sx, 0.01, 0.0), 0.06, 0.06, g.n(12, 6), "metal", 0x707478)
    if g.L0:
        for sx in (-w, w):
            for k in range(3):
                a = k / 3 * math.tau
                g.cyl((sx + math.cos(a) * 0.045, 0.01, math.sin(a) * 0.045), (sx + math.cos(a) * 0.045, 0.018, math.sin(a) * 0.045), 0.009, 0.009, 6, "metal", 0xb0b4b8)


def chair_bentwood(g: Geo):
    """Bistrostuhl aus Bugholz (nach Art von Thonet): runder Sitz, Rückenring, gebogene Hinterbeine; Lehne bei −X."""
    wood = 0x4e2f1c
    seat_y = 0.45
    # Sitz: Scheibe mit Rand (Rohrgeflecht heller)
    g.lathe([(0.0, seat_y - 0.01), (0.205, seat_y - 0.01), (0.215, seat_y + 0.005), (0.2, seat_y + 0.03), (0.0, seat_y + 0.025)],
            g.n(20, 8), "wood", wood)
    if g.L1:
        g.lathe([(0.0, seat_y + 0.026), (0.17, seat_y + 0.026)], g.n(18, 8), "fabric", 0xc4985a, caps=False)
        g.ring(0.0, seat_y - 0.012, 0.0, 0.2, 0.012, g.n(20, 8), 4, "wood", wood, axis="y")
    # Vorderbeine (gerade, nach außen) und Hinterbeine (durch bis zum Rückenbogen)
    for sz in (-1, 1):
        g.cyl((0.16, seat_y, sz * 0.12), (0.2, 0.0, sz * 0.16), 0.016, 0.012, g.n(8, 4), "wood", wood)
        rear = [V(-0.2, 0.0, sz * 0.16), V(-0.16, 0.3, sz * 0.13), V(-0.15, seat_y, sz * 0.12), V(-0.17, 0.7, sz * 0.12)]
        rear.append(V(-0.2, 0.82, sz * 0.09))
        g.tube(rear if g.L0 else [rear[0], rear[2], rear[4]], [0.012, 0.014, 0.015, 0.013, 0.011] if g.L0 else [0.012, 0.015, 0.011], g.n(8, 4), "wood", wood)
    # Rückenbogen: oben quer, dazwischen ein Ring
    top = [V(-0.2, 0.82, -0.09), V(-0.22, 0.9, -0.04), V(-0.22, 0.9, 0.04), V(-0.2, 0.82, 0.09)]
    g.tube(top, 0.011, g.n(8, 4), "wood", wood)
    if g.L1:
        g.ring(-0.19, 0.71, 0.0, 0.085, 0.009, g.n(16, 8), 4, "wood", wood, axis="x")
        # Sitzring unter dem Sitz
        g.ring(0.0, 0.3, 0.0, 0.17, 0.008, g.n(18, 8), 4, "wood", wood, axis="y")
    if g.L0:
        g.ring(0.0, 0.14, 0.0, 0.185, 0.007, 18, 4, "wood", wood, axis="y")
        for sz in (-1, 1):
            g.cyl((0.2, 0.0, sz * 0.16), (0.2, 0.006, sz * 0.16), 0.014, 0.014, 6, "rubber", RUBBER)
            g.cyl((-0.2, 0.0, sz * 0.16), (-0.2, 0.006, sz * 0.16), 0.014, 0.014, 6, "rubber", RUBBER)


def chair_metal(g: Geo):
    """Bistrostuhl aus Metall (flache Lehne mit Stäben, Lattensitz); Lehne bei −X."""
    col = 0x2f4a3a
    seat_y = 0.46
    # Sitz: Rahmen und Latten
    g.box(0.0, seat_y, 0.0, 0.4, 0.02, 0.4, "metal", col, bevel=0.005, seg=1)
    if g.L1:
        for i in range(5):
            g.box(0.0, seat_y + 0.016, -0.16 + i * 0.08, 0.36, 0.012, 0.05, "metal", col, bevel=0.003, seg=1)
    for sz in (-1, 1):
        # Vorderbein
        g.cyl((0.18, seat_y, sz * 0.18), (0.2, 0.0, sz * 0.2), 0.011, 0.01, g.n(8, 4), "metal", col)
        # Hinterbein mit Lehnenholm
        rear = [V(-0.2, 0.0, sz * 0.2), V(-0.18, seat_y, sz * 0.18), V(-0.2, 0.85, sz * 0.17), V(-0.22, 0.92, sz * 0.16)]
        g.tube(rear if g.L0 else [rear[0], rear[3]], 0.011, g.n(8, 4), "metal", col)
    # Lehne: Querholme und Stäbe
    g.tube([V(-0.22, 0.92, -0.16), V(-0.22, 0.92, 0.16)], 0.01, g.n(8, 4), "metal", col)
    g.tube([V(-0.2, 0.62, -0.17), V(-0.2, 0.62, 0.17)], 0.008, g.n(8, 4), "metal", col)
    spindles = 6 if g.L0 else 3 if g.L1 else 0
    for i in range(spindles):
        z = -0.13 + i * 0.26 / max(1, spindles - 1)
        g.cyl((-0.2, 0.62, z), (-0.22, 0.92, z), 0.005, 0.005, 4, "metal", col, caps=False)
    if g.L0:
        g.tube(arc_points(-0.2, 0.78, 0.0, 0.17, math.radians(200), math.radians(340), 8, "zy"), 0.007, 4, "metal", col, caps=False)
        for sz in (-1, 1):
            g.cyl((0.2, 0.0, sz * 0.2), (0.2, 0.006, sz * 0.2), 0.013, 0.013, 6, "rubber", RUBBER)
            g.cyl((-0.2, 0.0, sz * 0.2), (-0.2, 0.006, sz * 0.2), 0.013, 0.013, 6, "rubber", RUBBER)
        # Querstreben unten
        g.tube([V(0.19, 0.22, -0.19), V(-0.19, 0.22, -0.19)], 0.006, 4, "metal", col)
        g.tube([V(0.19, 0.22, 0.19), V(-0.19, 0.22, 0.19)], 0.006, 4, "metal", col)


def table_round(g: Geo):
    """Bistrotisch mit runder Steinplatte und gusseisernem Fuß."""
    g.lathe([(0.0, 0.715), (0.3, 0.715), (0.305, 0.72), (0.305, 0.735), (0.3, 0.74), (0.0, 0.74)], g.n(28, 10), "stone", 0xdcd8cc)
    if g.L1:
        g.ring(0.0, 0.72, 0.0, 0.307, 0.008, g.n(28, 10), 4, "metal", 0x2a2a2c, axis="y")
    g.lathe([(0.0, 0.0), (0.2, 0.0), (0.21, 0.015), (0.16, 0.04), (0.05, 0.07), (0.03, 0.12), (0.0, 0.12)], g.n(16, 8), "metal", 0x2a2a2c)
    g.cyl((0, 0.1, 0), (0, 0.72, 0), 0.026, 0.02, g.n(10, 6), "metal", 0x2a2a2c)
    if g.L0:
        g.lathe([(0.03, 0.3), (0.045, 0.32), (0.045, 0.34), (0.03, 0.36)], 12, "metal", 0x2a2a2c, caps=False)
        g.lathe([(0.034, 0.62), (0.05, 0.64), (0.034, 0.66)], 12, "metal", 0x2a2a2c, caps=False)
        for k in range(3):
            a = k / 3 * math.tau
            g.box(math.cos(a) * 0.13, 0.009, math.sin(a) * 0.13, 0.08, 0.018, 0.03, "rubber", RUBBER, ry=-a)
        g.box(0.0, 0.7, 0.0, 0.14, 0.025, 0.14, "metal", 0x2a2a2c, bevel=0.004, seg=1, ry=0.78)


def table_square(g: Geo):
    """Quadratischer Holztisch (60 × 60) mit vier Beinen und Zarge."""
    wood = 0x7a5a38
    g.box(0.0, 0.735, 0.0, 0.62, 0.03, 0.62, "wood", wood, bevel=0.008, seg=1)
    for sx in (-1, 1):
        for sz in (-1, 1):
            g.cyl((sx * 0.26, 0.72, sz * 0.26), (sx * 0.27, 0.0, sz * 0.27), 0.024, 0.016, g.n(8, 4), "wood", 0x5a3e24)
    if g.L1:
        for s in (-1, 1):
            g.box(0.0, 0.69, s * 0.255, 0.5, 0.05, 0.02, "wood", 0x5a3e24)
            g.box(s * 0.255, 0.69, 0.0, 0.02, 0.05, 0.5, "wood", 0x5a3e24)
    if g.L0:
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.cyl((sx * 0.27, 0.0, sz * 0.27), (sx * 0.27, 0.01, sz * 0.27), 0.017, 0.017, 6, "rubber", RUBBER)
        g.tube([V(-0.26, 0.2, 0.26), V(0.26, 0.2, 0.26)], 0.008, 6, "wood", 0x5a3e24)


def parasol(g: Geo):
    """Sonnenschirm auf Betonfuß; der Stoff ist tönbar. 2,7 m hoch, Radius 1,25 m."""
    # Fuß: zwei Scheiben aus Beton mit Mulde, Hülse
    g.lathe([(0.0, 0.0), (0.27, 0.0), (0.27, 0.07), (0.2, 0.09), (0.0, 0.09)], g.n(20, 8), "stone", 0x6a6a68)
    g.lathe([(0.0, 0.09), (0.19, 0.09), (0.19, 0.12), (0.0, 0.12)], g.n(20, 8), "stone", 0x7a7a78)
    g.cyl((0, 0.12, 0), (0, 0.3, 0), 0.05, 0.04, g.n(12, 6), "metal", 0x3a3a3a)
    g.cyl((0, 0.1, 0), (0, 2.5, 0), 0.025, 0.02, g.n(10, 6), "metal", 0xd8d4cc)
    if g.L0:
        g.cyl((0, 1.2, 0), (0, 1.3, 0), 0.034, 0.034, 10, "metal", 0xb0aca4)
        g.box(0.045, 1.15, 0.0, 0.03, 0.12, 0.02, "plastic", 0x303030, bevel=0.005, seg=1)
        for k in range(3):
            a = k / 3 * math.tau
            g.box(math.cos(a) * 0.17, 0.115, math.sin(a) * 0.17, 0.05, 0.04, 0.04, "metal", 0x303030, ry=-a)
    # Schirm: 8 Bahnen, Rippen, Volant
    n = 16
    R, y_rim, y_mid, y_top = 1.25, 2.2, 2.42, 2.6
    rings = [[V(0, y_top, 0)]]
    mid = []
    rim = []
    for k in range(n):
        a = k / n * math.tau
        rib = k % 2 == 0
        mid.append(V(math.cos(a) * 0.62, y_mid + (0.0 if rib else 0.03), math.sin(a) * 0.62))
        rim.append(V(math.cos(a) * (R if rib else R * 0.94), y_rim + (0.0 if rib else 0.07), math.sin(a) * (R if rib else R * 0.94)))
    if g.lod >= 2:
        n2 = 8
        rings = [[V(0, y_top, 0)], [V(math.cos(k / n2 * math.tau) * 1.25, y_rim, math.sin(k / n2 * math.tau) * 1.25) for k in range(n2)]]
        g.skin(rings, "fabric", 0xffffff, tint=T, both=g.lod < 3)
    else:
        rings += [mid, rim]
        g.skin(rings, "fabric", 0xffffff, tint=T, both=True)
        # Volant: kurzer Saum unter dem Rand
        hem = [V(p.x * 1.0, p.y - (0.09 if i % 2 == 0 else 0.02), p.z) for i, p in enumerate(rim)]
        g.skin([rim, hem], "fabric", 0xe8e8e8, tint=T, both=True)
    if g.L1:
        for k in range(0, n, 2):
            a = k / n * math.tau
            g.cyl((0, 2.52, 0), (math.cos(a) * 1.22, y_rim - 0.01, math.sin(a) * 1.22), 0.007, 0.006, 4, "metal", 0xb8b4ac, caps=False)
        g.sphere(0, 2.64, 0, 0.03, 0.04, 0.03, g.n(10, 5), 4, "metal", 0xb8b4ac)
    if g.L0:
        for k in range(0, n, 2):
            a = k / n * math.tau
            g.cyl((0, 1.9, 0), (math.cos(a) * 0.72, 2.34, math.sin(a) * 0.72), 0.004, 0.004, 3, "metal", 0xb8b4ac, caps=False)
            g.sphere(math.cos(a) * 1.25, y_rim - 0.01, math.sin(a) * 1.25, 0.012, 0.012, 0.012, 5, 3, "metal", 0xd8d4cc)
        g.cyl((0, 1.86, 0), (0, 1.94, 0), 0.032, 0.032, 8, "metal", 0xb0aca4)


MODELS = {
    "bike": (bicycle, 2),
    "bike2": (bicycle_city, 2),
    "bikewreck": (bicycle_wreck, 2),
    "scooter": (scooter, 2),
    "bench": (bench, 2),
    "bikestand": (bike_stand, 2),
    "chair": (chair_bentwood, 2),
    "chair2": (chair_metal, 2),
    "table": (table_round, 2),
    "table2": (table_square, 2),
    "parasol": (parasol, 3),
}
