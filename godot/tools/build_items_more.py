"""Zweite Runde der kleinen Gegenstände (Auftrag 58): übrige Waffen, Wurfdinge, Kasten, Geld, Geldbörse, Sporttasche, Patronenhülse.

Wird von build_items.py aufgerufen (`more(nets)`). Maße, Lage und bewegliche Teile sind die aus weapon_models.gd: Die Finger greifen weiter an
den groben Formen dort, deshalb füllen die Modelle hier dieselben Umrisse.
"""
import math

import bmesh
import numpy as np
from mathutils import Matrix, Vector

from build_items import (BLUED, BORE, BRASS, DARK, PANEL, POLY, STEEL, WHITE, Net, Solid, bake_ao, bar, block, plate, rod, rounded, rx, sweep, tube_end)

WALNUT = (0.28, 0.165, 0.098)
STOCK = (0.24, 0.138, 0.082)
RUBBER = (0.115, 0.11, 0.11)
TRIGGER = (0.36, 0.36, 0.38)
WHOLE = Matrix.Identity(4)


def loft(rings, caps=True):
    """Haut über Ringe mit gleich vielen Ecken."""
    bm = bmesh.new()
    rows = [[bm.verts.new(v) for v in r] for r in rings]
    n = len(rings[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if caps:
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[-1])
    return Solid(bm)


def lump(size, seed, amount, level=2, power=2.0):
    """Unregelmäßiger Klumpen: Kugel mit Beulen (power > 2 wird kantiger)."""
    r = np.random.default_rng(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1.0)
    ph = r.random(6) * 6.28
    for v in bm.verts:
        c = v.co.normalized()
        k = (abs(c.x) ** power + abs(c.y) ** power + abs(c.z) ** power) ** (-1.0 / power)
        b = 1 + amount * (math.sin(c.x * 2.6 + ph[0]) * math.sin(c.y * 2.9 + ph[1]) + 0.6 * math.sin(c.z * 4.1 + ph[2]) * math.sin(c.x * 3.7 + ph[3])) + float(r.normal(0, amount * 0.16))
        v.co = Vector((c.x * size[0], c.y * size[1], c.z * size[2])) * k * b
    return Solid(bm)


def guard(net, path, stoff="stahl", tint=BLUED, w=0.0095, t=0.0048):
    net.add(sweep(path, w, t), stoff, tint, 0.7)


def pins(net, spots, r=0.0019, length=0.03, tint=(0.4, 0.4, 0.42)):
    for y, z in spots:
        net.add(rod((0, y, z), "x", r, length, 8), "klinge", tint, 0.0)


# --- Revolver ---

def revolver():
    tilt = rx(-18.0)
    b = Net()
    wood = [(0.066, 0.0000), (0.058, -0.0140), (0.044, -0.0185), (0.032, -0.0180), (0.016, -0.0212), (0.0, -0.0200), (-0.016, -0.0214), (-0.034, -0.0206), (-0.052, -0.0236), (-0.0560, -0.0120), (-0.0560, 0.0205),
            (-0.049, 0.0245), (-0.030, 0.0218), (-0.008, 0.0202), (0.014, 0.0208), (0.032, 0.0205), (0.050, 0.0215), (0.064, 0.0180)]
    b.add(plate(wood, -0.0160, 0.0160).bevel(0.0070, 3, 40).move(tilt), "holz", WALNUT, 0.3, smooth=50)
    for sx in (-1, 1):                                       # Fischhaut und Medaillon
        a, c = sorted((sx * 0.0135, sx * 0.0166))
        b.add(plate([(0.012, -0.0120), (-0.036, -0.0125), (-0.041, -0.006), (-0.040, 0.0130), (-0.010, 0.0120), (0.008, 0.0105)], a, c).bevel(0.0006, 1, 40).move(tilt), "griff", (0.21, 0.125, 0.08), 0.2)
        b.add(rod((sx * 0.0156, 0.026, 0.0), "x", 0.0052, 0.0024, 14).bevel(0.0005, 1).move(tilt), "klinge", BRASS, 0.0)
    # Rahmen mit Fenster für die Trommel
    fr = plate([(0.1062, -0.1125), (0.1062, -0.0120), (0.1035, 0.0100), (0.0970, 0.0235), (0.0870, 0.0290), (0.0740, 0.0285), (0.0600, 0.0245), (0.0460, 0.0160), (0.0360, 0.0020), (0.0330, -0.0140), (0.0415, -0.0260),
                (0.0415, -0.0960), (0.0530, -0.1125)], -0.0118, 0.0118)
    fr.cut(block((0, 0.0725, -0.0700), (0.05, 0.0505, 0.0485)), block((0, 0.1062, 0.0), (0.0042, 0.0060, 0.09)))
    b.add(fr.bevel(0.0018, 2, 30), "stahl", BLUED, 1.0)
    # Lauf mit Schiene oben und Hülse unten
    b.add(rod((0, 0.0820, -0.1540), "z", 0.0106, 0.0890, 18).bevel(0.0010, 1, 60), "stahl", BLUED, 0.8, smooth=40)
    b.add(bar([(x, y + 0.0665) for x, y in rounded(0.0128, 0.0200, 0.0062, 3)], -0.1965, -0.1080).bevel(0.0008, 1, 60), "stahl", BLUED, 0.8, smooth=40)
    rib = block((0, 0.0935, -0.1525), (0.0062, 0.0090, 0.0880))
    for i in range(3):
        rib.cut(block((0, 0.0915, -0.1770 + i * 0.0230), (0.02, 0.0050, 0.0130)))
    b.add(rib.bevel(0.0005, 1), "stahl", BLUED, 0.7)
    tube_end(b, 0.0820, -0.2025, 0.0088, 0.010, 18, "stahl", (0.42, 0.42, 0.44))
    b.add(rod((0, 0.0655, -0.1955), "z", 0.0032, 0.004, 10), "stahl", (0.42, 0.42, 0.44), 1.0)
    b.add(plate([(0.0970, -0.1955), (0.1070, -0.1930), (0.1070, -0.1885), (0.0970, -0.1740)], -0.0021, 0.0021).bevel(0.0004, 1), "stahl", DARK, 1.0)
    b.add(block((0, 0.1035, -0.19335), (0.0030, 0.0046, 0.0012)), "gummi", (0.85, 0.25, 0.10), 0.0)
    guard(b, [(0.0440, -0.0910), (0.0350, -0.0900), (0.0265, -0.0850), (0.0215, -0.0740), (0.0205, -0.0580), (0.0205, -0.0400), (0.0240, -0.0240), (0.0330, -0.0140)])
    b.add(sweep([(0.0450, -0.0520), (0.0370, -0.0552), (0.0300, -0.0556), (0.0235, -0.0595)], 0.0070, [0.0070, 0.0056, 0.0046, 0.0034], 0.0009), "stahl", TRIGGER, 1.0)
    b.add(plate([(0.0700, 0.0050), (0.0760, 0.0120), (0.0700, 0.0200), (0.0630, 0.0120)], -0.0142, -0.0112).bevel(0.0008, 1), "stahl", (0.3, 0.3, 0.32), 1.0)
    pins(b, [(0.060, 0.0040), (0.0455, -0.0350)], 0.0022, 0.0246)
    # Trommel, Ursprung in ihrer Mitte
    c = Net()
    drum = rod((0, 0, 0), "z", 0.0242, 0.0460, 24).bevel(0.0016, 1, 40)
    hole = []
    for k in range(6):
        a = math.tau * k / 6
        hole.append((math.cos(a) * 0.0148, math.sin(a) * 0.0148))
        drum.cut(rod((hole[-1][0], hole[-1][1], -0.018), "z", 0.0052, 0.014, 8))
        a += math.pi / 6
        drum.cut(rod((math.cos(a) * 0.0286, math.sin(a) * 0.0286, -0.0105), "z", 0.0075, 0.032, 10))
        drum.cut(block((math.cos(a) * 0.0243, math.sin(a) * 0.0243, 0.0160), (0.0036, 0.0036, 0.0055), Matrix.Rotation(a, 4, "Z")))

    def dark(m, n):
        inside = any((m.x - x) ** 2 + (m.y - y) ** 2 < 0.0051 ** 2 for x, y in hole)
        return ("gummi", BORE) if inside and m.z > -0.0226 and m.z < 0.0 else None
    c.add(drum, "stahl", BLUED, 1.0, dark, 32)
    for x, y in hole:                                        # Patronenböden hinten
        c.add(rod((x, y, 0.0232), "z", 0.0061, 0.0016, 10), "klinge", BRASS, 0.0)
        c.add(rod((x, y, 0.0242), "z", 0.0021, 0.0006, 6), "klinge", (0.7, 0.68, 0.62), 0.0)
    h = Net()
    h.add(plate([(-0.006, -0.0045), (0.014, -0.0040), (0.022, 0.0010), (0.0245, 0.0120), (0.0285, 0.0190), (0.0245, 0.0195), (0.0190, 0.0120), (0.0120, 0.0070), (-0.006, 0.0065)], -0.0040, 0.0040)
          .bevel(0.0010, 1), "stahl", (0.30, 0.30, 0.32), 1.0)
    h.add(block((0, 0.0268, 0.0160), (0.0105, 0.0032, 0.0085), rx(35)).bevel(0.0007, 1), "griff", (0.30, 0.30, 0.32), 0.3)
    nets = [b, c, h]
    bake_ao(nets, [(0, 0, 0), (0, 0.0725, -0.07), (0, 0.092, 0.027)])
    return nets


# --- Schrotflinte ---

def schrotflinte():
    b = Net()
    stock = [(0.0660, 0.0340), (0.0280, 0.0340), (0.0280, -0.0350), (0.0120, -0.0315), (-0.0180, -0.0272), (-0.0500, -0.0192), (-0.0800, -0.0120), (-0.0905, -0.0050), (-0.0925, 0.0280),
             (-0.0850, 0.0375), (-0.0520, 0.0290), (-0.0220, 0.0225), (0.0000, 0.0260), (0.0100, 0.0400), (0.0100, 0.0650), (-0.0020, 0.1100), (-0.0240, 0.1700), (-0.0480, 0.2300), (-0.0620, 0.2980),
             (0.0460, 0.3020), (0.0510, 0.2300), (0.0540, 0.1500), (0.0610, 0.0800)]
    b.add(plate(stock, -0.0180, 0.0180).bevel(0.0085, 3, 24), "holz", STOCK, 0.25, smooth=52)
    for sx in (-1, 1):
        a, c = sorted((sx * 0.0150, sx * 0.0186))
        b.add(plate([(-0.012, -0.0170), (-0.066, -0.0050), (-0.074, 0.0060), (-0.066, 0.0220), (-0.022, 0.0120)], a, c).bevel(0.0006, 1, 40), "griff", (0.17, 0.10, 0.065), 0.2)
    pad = block((0, -0.0075, 0.3060), (0.0370, 0.1130, 0.0150), rx(-2.0)).bevel(0.0045, 2)
    for i in range(3):
        pad.cut(block((0, 0.0300 - i * 0.0370, 0.3060), (0.05, 0.0200, 0.0046)))
    b.add(pad, "gummi", RUBBER, 0.3)
    b.add(block((0, -0.0080, 0.2970), (0.0378, 0.1120, 0.0030), rx(-2.0)).bevel(0.0008, 1), "kunststoff", (0.06, 0.06, 0.06), 0.2)
    # Gehäuse, oben gerundet, Auswurföffnung rechts, Ladeöffnung unten
    sec = [(-0.0170, 0.0255), (0.0170, 0.0255), (0.0170, 0.0740), (0.0130, 0.0845), (0.0060, 0.0890), (-0.0060, 0.0890), (-0.0130, 0.0845), (-0.0170, 0.0740)]
    r = bar(sec, -0.1530, 0.0370)
    r.cut(block((0.0160, 0.0620, -0.0450), (0.0130, 0.0215, 0.0700)), block((0, 0.0240, -0.1180), (0.0200, 0.0080, 0.0560)))

    def port(m, n):
        if (0.0094 < m.x < 0.0169 and 0.0510 < m.y < 0.0730 and -0.0801 < m.z < -0.0099) or (0.0256 < m.y < 0.0282 and abs(m.x) < 0.0101 and -0.1461 < m.z < -0.0899):
            return ("stahl", (0.07, 0.07, 0.075))
        return None
    b.add(r.bevel(0.0018, 2, 28), "stahl", BLUED, 1.0, port, 34)
    pins(b, [(0.0360, 0.0220), (0.0360, -0.0220)], 0.0026, 0.0350)
    b.add(rod((0.0, 0.0310, -0.0870), "x", 0.0036, 0.0374, 12).bevel(0.0006, 1), "stahl", (0.45, 0.14, 0.10), 0.3)      # Sicherung
    guard(b, [(0.0280, -0.0970), (0.0170, -0.0975), (0.0060, -0.0935), (0.0005, -0.0840), (-0.0010, -0.0600), (-0.0005, -0.0400), (0.0050, -0.0270)])
    b.add(sweep([(0.0270, -0.0545), (0.0170, -0.0580), (0.0090, -0.0585), (0.0025, -0.0625)], 0.0070, [0.0070, 0.0056, 0.0046, 0.0034], 0.0009), "stahl", TRIGGER, 1.0)
    # Lauf mit Schiene auf Stegen, Magazinrohr mit Kappe und Halter
    b.add(rod((0, 0.0700, -0.4080), "z", 0.0124, 0.5180, 18), "stahl", BLUED, 0.0, smooth=50)
    tube_end(b, 0.0700, -0.6725, 0.0118, 0.012, 18, "stahl", (0.42, 0.42, 0.44))
    b.add(rod((0, 0.0370, -0.3300), "z", 0.0104, 0.4600, 16), "stahl", (0.15, 0.155, 0.17), 0.0, smooth=50)
    b.add(rod((0, 0.0370, -0.5660), "z", 0.0122, 0.0200, 14).bevel(0.0018, 1), "griff", (0.24, 0.245, 0.26), 0.5)
    b.add(plate([(0.0560, -0.5420), (0.0560, -0.5300), (0.0460, -0.5300), (0.0460, -0.5420)], -0.0050, 0.0050), "stahl", BLUED, 0.0)
    for y, rr in ((0.0700, 0.0142), (0.0370, 0.0126)):
        b.add(rod((0, y, -0.5360), "z", rr, 0.0100, 14).bevel(0.0010, 1), "stahl", BLUED, 1.0)
    b.add(block((0, 0.0892, -0.4050), (0.0076, 0.0024, 0.5060)).bevel(0.0005, 1), "stahl", (0.16, 0.165, 0.18), 1.0)
    for i in range(9):
        b.add(block((0, 0.0850, -0.1750 - i * 0.0580), (0.0044, 0.0080, 0.0075)), "stahl", BLUED, 0.0)
    b.add(lump((0.0028, 0.0028, 0.0028), 1, 0.0, 1).move(Matrix.Translation((0, 0.0920, -0.6500))), "klinge", (0.95, 0.82, 0.45), 0.0)
    # Vorderschaft, Ursprung in seiner Mitte: umfasst das Rohr, Rillen quer
    p = Net()
    half = [(0.0110, 0.0210), (0.0210, 0.0170), (0.0265, 0.0060), (0.0265, -0.0080), (0.0205, -0.0195), (0.0110, -0.0238)]
    s = bar(half + [(-x, y) for x, y in half[::-1]], -0.0950, 0.0950).bevel(0.0050, 2, 25)
    for i in range(7):
        z = -0.0570 + i * 0.0190
        ring = bar([(0.04, 0.012), (0.04, -0.04), (-0.04, -0.04), (-0.04, 0.012)], z - 0.0024, z + 0.0024)
        ring.cut(bar([(x * 0.93, y * 0.93) for x, y in half + [(-x, y) for x, y in half[::-1]]], z - 0.01, z + 0.01))
        s.cut(ring)
    p.add(s, "holz", STOCK, 0.3, smooth=46)
    for z in (-0.0965, 0.0965):
        p.add(rod((0, 0.0050, z), "z", 0.0135, 0.0050, 16).bevel(0.0010, 1), "stahl", BLUED, 1.0)
    v = Net()
    v.add(block((-0.0040, 0, 0), (0.0060, 0.0170, 0.0560)).bevel(0.0014, 1), "klinge", (0.56, 0.57, 0.6), 0.6)
    v.add(block((-0.0008, 0.0030, -0.0120), (0.0020, 0.0046, 0.0220)).bevel(0.0005, 1), "stahl", (0.3, 0.3, 0.32), 1.0)
    nets = [b, p, v]
    bake_ao(nets, [(0, 0, 0), (0, 0.032, -0.31), (0.0188, 0.062, -0.045)])
    return nets


# --- Maschinenpistole ---

def maschinenpistole():
    tilt = rx(-12.0)
    b = Net()
    grip = [(0.050, -0.0195), (0.034, -0.0185), (0.018, -0.0206), (0.002, -0.0196), (-0.014, -0.0208), (-0.032, -0.0198), (-0.0470, -0.0210), (-0.0490, 0.0205), (-0.028, 0.0195), (-0.006, 0.0208),
            (0.016, 0.0200), (0.034, 0.0170), (0.050, 0.0190)]
    b.add(plate(grip, -0.0160, 0.0160).bevel(0.0062, 2, 40).move(tilt), "kunststoff", POLY, 0.25)
    panel = [(0.026, -0.0125), (0.016, -0.0150), (-0.036, -0.0145), (-0.041, -0.009), (-0.041, 0.010), (-0.034, 0.0142), (0.004, 0.0148), (0.019, 0.0105), (0.026, 0.003)]
    b.add(plate(panel, -0.0172, 0.0172).bevel(0.0007, 1, 40).move(tilt), "griff", PANEL, 0.2)
    low = plate([(0.0775, -0.1950), (0.0775, 0.0745), (0.0540, 0.0745), (0.0465, 0.0560), (0.0465, -0.0750), (0.0400, -0.0800), (0.0400, -0.1240), (0.0480, -0.1320), (0.0500, -0.1950)], -0.0200, 0.0200)
    b.add(low.bevel(0.0030, 1, 30), "kunststoff", POLY, 0.5)
    sec = [(-0.0180, 0.0770), (0.0180, 0.0770), (0.0180, 0.0900), (0.0120, 0.0985), (-0.0120, 0.0985), (-0.0180, 0.0900)]
    up = bar(sec, -0.1900, 0.0720)
    up.cut(block((0.0160, 0.0880, -0.0200), (0.0110, 0.0130, 0.0470)))
    for i in range(5):                                       # Kühlschlitze seitlich
        for sx in (-1, 1):
            up.cut(block((sx * 0.0185, 0.0845, -0.0860 - i * 0.0195), (0.0050, 0.0050, 0.0125)))

    def port(m, n):
        if (0.0104 < m.x < 0.0179 and 0.0816 < m.y < 0.0944 and -0.0434 < m.z < 0.0034) or (abs(m.x) < 0.0179 and m.z < -0.079 and 0.0821 < m.y < 0.0869):
            return ("stahl", (0.07, 0.07, 0.075))
        return None
    b.add(up.bevel(0.0014, 1, 28), "stahl", BLUED, 1.0, port, 30)
    b.add(block((0.0135, 0.0880, -0.0200), (0.0050, 0.0115, 0.0440)).bevel(0.0008, 1), "klinge", (0.5, 0.51, 0.54), 0.5)
    rail = block((0, 0.1005, -0.0720), (0.0170, 0.0052, 0.2180))
    for i in range(8):
        rail.cut(block((0, 0.1025, -0.1680 + i * 0.0270), (0.03, 0.0034, 0.0070)))
    b.add(rail.bevel(0.0006, 1, 40), "stahl", (0.16, 0.165, 0.18), 1.0)
    # Laufmantel mit runden Löchern, Lauf darin
    sh = rod((0, 0.0820, -0.2550), "z", 0.0185, 0.1300, 20)
    sh.cut(rod((0, 0.0820, -0.2560), "z", 0.0150, 0.1400, 12))
    for i in range(5):
        for a in range(4):
            turn = Matrix.Translation((0, 0.0820, -0.2120 - i * 0.0210)) @ Matrix.Rotation(math.radians(45 + 90 * a + 45 * (i % 2)), 4, "Z") @ Matrix.Translation((0.0170, 0, 0))
            sh.cut(rod((0, 0, 0), "x", 0.0054, 0.012, 6).move(turn))
    b.add(sh, "stahl", BLUED, 0.0, smooth=34)
    b.add(rod((0, 0.0820, -0.2600), "z", 0.0068, 0.1300, 12), "stahl", (0.30, 0.30, 0.32), 0.0)
    tube_end(b, 0.0820, -0.3480, 0.0090, 0.0300, 16, "stahl", (0.30, 0.31, 0.33))
    b.add(plate([(0.0985, -0.2950), (0.1165, -0.2890), (0.1165, -0.2820), (0.0985, -0.2720)], -0.0022, 0.0022).bevel(0.0005, 1), "stahl", DARK, 1.0)
    b.add(rod((0, 0.1135, -0.2886), "z", 0.0014, 0.0030, 8), "gummi", WHITE, 0.0)
    for sx in (-1, 1):                                       # Kornschutz
        b.add(plate([(0.0960, -0.2960), (0.1130, -0.2900), (0.1130, -0.2780), (0.0960, -0.2720)], sx * 0.0072 - 0.0011, sx * 0.0072 + 0.0011).bevel(0.0004, 1), "stahl", BLUED, 1.0)
    rear = block((0, 0.1060, 0.0520), (0.0220, 0.0130, 0.0130))
    rear.cut(block((0, 0.1110, 0.0520), (0.0064, 0.0080, 0.03)))
    b.add(rear.bevel(0.0008, 1), "stahl", DARK, 1.0)
    # Vordergriff
    turn = Matrix.Translation((0, 0.0320, -0.2050)) @ rx(8.0)
    fore = [(0.0390, -0.0170), (0.0120, -0.0155), (-0.0010, -0.0172), (-0.0140, -0.0155), (-0.0330, -0.0170), (-0.0370, -0.0130), (-0.0370, 0.0140), (-0.0310, 0.0170), (0.0, 0.0155), (0.0390, 0.0170)]
    b.add(plate(fore, -0.0140, 0.0140).bevel(0.0052, 1, 40).move(turn), "kunststoff", POLY, 0.3)
    b.add(plate([(0.0180, -0.0100), (-0.0260, -0.0100), (-0.0290, 0.0), (-0.0260, 0.0105), (0.0180, 0.0105)], -0.0151, 0.0151).bevel(0.0006, 1).move(turn), "griff", PANEL, 0.2)
    # Endkappe und eingeklappte Schulterstütze links
    b.add(block((0, 0.0740, 0.0780), (0.0380, 0.0520, 0.0090)).bevel(0.0032, 2), "kunststoff", POLY, 0.6)
    b.add(block((0, 0.0600, 0.0845), (0.0120, 0.0080, 0.0050)).bevel(0.0010, 1), "stahl", BLUED, 1.0)
    for y in (0.0735, 0.0655):
        b.add(rod((-0.0228, y, -0.0500), "z", 0.0027, 0.2300, 8), "stahl", (0.24, 0.245, 0.26), 0.0)
    b.add(block((-0.0235, 0.0660, -0.1720), (0.0074, 0.0500, 0.0140)).bevel(0.0022, 2), "gummi", RUBBER, 0.3)
    b.add(block((-0.0215, 0.0700, 0.0660), (0.0072, 0.0180, 0.0140)).bevel(0.0012, 1), "stahl", BLUED, 1.0)
    guard(b, [(0.0480, -0.0785), (0.0360, -0.0790), (0.0250, -0.0755), (0.0195, -0.0665), (0.0183, -0.0520), (0.0190, -0.0380), (0.0260, -0.0260)], "kunststoff", POLY)
    b.add(sweep([(0.0470, -0.0480), (0.0380, -0.0514), (0.0300, -0.0516), (0.0225, -0.0555)], 0.0066, [0.0068, 0.0056, 0.0046, 0.0034], 0.0009), "stahl", TRIGGER, 1.0)
    b.add(plate([(0.0600, -0.0080), (0.0660, -0.0050), (0.0640, 0.0180), (0.0590, 0.0170)], -0.0222, -0.0196).bevel(0.0007, 1), "stahl", (0.3, 0.3, 0.32), 1.0)     # Wahlhebel
    pins(b, [(0.0560, -0.0550), (0.0560, 0.0380)], 0.0024, 0.0408)
    # Magazin, leicht gebogen
    m = Net()
    path = [(0.0600, -0.1105), (0.0350, -0.1080), (0.0050, -0.1050), (-0.0250, -0.1010), (-0.0550, -0.0960), (-0.0870, -0.0890)]
    s = sweep(path, 0.0240, 0.0335, 0.0030)
    for sx in (-1, 1):
        for i in range(4):
            y = 0.0050 - i * 0.0240
            s.cut(block((sx * 0.0122, y, -0.1060 + i * 0.0045), (0.0016, 0.0040, 0.0250), rx(-7.0)))
    m.add(s, "stahl", (0.22, 0.225, 0.24), 1.0)
    m.add(block((0, -0.0920, -0.0885), (0.0300, 0.0095, 0.0420), rx(-10.0)).bevel(0.0022, 2), "kunststoff", POLY, 0.6)
    v = Net()                                                # Spanngriff
    v.add(block((0, 0, 0), (0.0130, 0.0120, 0.0300)).bevel(0.0016, 1), "stahl", (0.34, 0.34, 0.36), 1.0)
    v.add(block((0, 0.0075, 0), (0.0200, 0.0052, 0.0340)).bevel(0.0016, 2), "griff", (0.2, 0.2, 0.21), 0.4)
    nets = [b, m, v]
    bake_ao(nets, [(0, 0, 0), (0, 0, 0), (0, 0.108, 0)])
    return nets


# --- Schlagwaffen ---

def schlaeger():
    n = Net()
    raw, dark, burn = (0.58, 0.41, 0.25), (0.46, 0.30, 0.17), (0.20, 0.12, 0.08)
    prof = [(-0.1700, 0.0), (-0.1700, 0.0090), (-0.1640, 0.0178), (-0.1530, 0.0206), (-0.1400, 0.0190), (-0.1190, 0.0142), (0.1400, 0.0130), (0.2400, 0.0162),
            (0.3320, 0.0206), (0.3440, 0.0214), (0.4200, 0.0262), (0.5000, 0.0305), (0.5600, 0.0332), (0.6200, 0.0350), (0.6900, 0.0352), (0.7250, 0.0332), (0.7450, 0.0282),
            (0.7560, 0.0190), (0.7600, 0.0080), (0.7600, 0.0)]
    tint = [dark] * 8 + [burn] + [raw] * 11
    n.lathe(prof, 14, "holz", tint, sharp=60)
    # Griffband: Wickel als Stufen, oben eine dunkle Abschlusswicklung
    wrap = []
    for i in range(12):
        y = -0.1180 + i * 0.0213
        r = 0.0149 if y < -0.08 else 0.0144
        wrap += [(y, r - 0.0004), (y + 0.0197, r + 0.0007)]
    n.lathe([(-0.1185, 0.0135)] + wrap + [(0.1390, 0.0128)], 12, "gummi", RUBBER, sharp=50)
    n.lathe([(0.1330, 0.0138), (0.1335, 0.0152), (0.1455, 0.0152), (0.1460, 0.0132)], 12, "stoff", (0.45, 0.10, 0.09), sharp=50)
    bake_ao([n], strength=0.6)
    # Schrammen am Schlagkopf: dunklere Stellen
    r = np.random.default_rng(4)
    spots = [(r.uniform(0.52, 0.72), r.uniform(0, math.tau), r.uniform(0.015, 0.03)) for _ in range(9)]
    for i, p in enumerate(n.p):
        for y, a, s in spots:
            d = math.hypot(p[1] - y, (math.atan2(p[0], p[2]) - a + math.pi) % math.tau - math.pi if p[1] > 0.5 else 9)
            if d < 0.25 and n.p[i][1] > 0.5:
                n.c[i] = (*[c * (0.86 + 0.14 * min(d / 0.25, 1)) for c in n.c[i][:3]], n.c[i][3])
    return n


def brechstange():
    n = Net()
    blue = (0.10, 0.17, 0.27)
    rings = []

    def ring(o, side, up, a, b):
        return [o + side * (math.cos(math.radians(30 + 60 * k)) * a) + up * (math.sin(math.radians(30 + 60 * k)) * b) for k in range(6)]
    X, Z = Vector((1, 0, 0)), Vector((0, 0, 1))
    # unten der Meißel, dann gerade, oben der Bogen, zuletzt die Klaue
    for y, z, a, b in ((-0.1520, -0.0085, 0.0140, 0.0010), (-0.1350, -0.0060, 0.0140, 0.0032), (-0.1050, -0.0020, 0.0125, 0.0075), (-0.0820, 0.0, 0.0118, 0.0112), (0.10, 0, 0.0118, 0.0112), (0.4000, 0, 0.0118, 0.0112)):
        rings.append(ring(Vector((0, y, z)), X, Z, a, b))
    rad = 0.0480
    for i in range(1, 9):
        a = math.radians(150.0 * i / 8)
        o = Vector((0, 0.4000 + math.sin(a) * rad, -rad + math.cos(a) * rad))
        flat = max(0.0, (i - 5) / 3.0)
        rings.append(ring(o, X, Vector((0, math.sin(a), math.cos(a))), 0.0118 + 0.0045 * flat, 0.0112 - 0.0045 * flat))
    a = math.radians(150.0)
    end, d, up = Vector((0, 0.4000 + math.sin(a) * rad, -rad + math.cos(a) * rad)), Vector((0, math.cos(a), -math.sin(a))), Vector((0, math.sin(a), math.cos(a)))
    rings.append(ring(end + d * 0.0220 + up * 0.0015, X, up, 0.0172, 0.0045))
    rings.append(ring(end + d * 0.0460 + up * 0.0050, X, up, 0.0178, 0.0010))
    s = loft(rings)
    tip = end + d * 0.048 + up * 0.004
    root = end + d * 0.012
    bm = bmesh.new()                                         # Kerbe der Klaue: spitzer Keil
    q = [root + X * 0.0004, tip + X * 0.0052, tip - X * 0.0052, root - X * 0.0004]
    lo, hi = [bm.verts.new(v - up * 0.02) for v in q], [bm.verts.new(v + up * 0.02) for v in q]
    bm.faces.new(lo)
    bm.faces.new(hi[::-1])
    for i in range(4):
        bm.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]))
    s.cut(Solid(bm))

    def bare(m, nn):
        if m.y < -0.112 or (m - end).dot(d) > 0.0060 and m.z < -0.05:
            return ("klinge", (0.60, 0.61, 0.63))
        return None
    n.add(s.bevel(0.0012, 1, 28), "stahl", blue, 1.0, bare, 26)
    tape = []
    for i in range(8):
        y = -0.0690 + i * 0.0187
        tape += [(y, 0.0130), (y + 0.0170, 0.0137)]
    n.lathe([(-0.0695, 0.0110)] + tape + [(0.0815, 0.0110)], 12, "gummi", RUBBER, sharp=50)
    bake_ao([n], strength=0.6)
    return n


def latte():
    n = Net()
    raw, fresh = (0.42, 0.33, 0.245), (0.62, 0.48, 0.33)
    out = [(-0.1350, -0.0230), (-0.1350, 0.0240), (0.0400, 0.0250), (0.2100, 0.0245), (0.2350, 0.0365), (0.5000, 0.0370), (0.7750, 0.0362), (0.8460, 0.0300), (0.7980, 0.0215), (0.8150, 0.0150), (0.7860, 0.0085),
           (0.8640, -0.0060), (0.8020, -0.0135), (0.8300, -0.0225), (0.7760, -0.0290), (0.7900, -0.0350), (0.7550, -0.0372), (0.5200, -0.0366), (0.2450, -0.0370), (0.2200, -0.0250), (0.0500, -0.0245)]
    s = plate(out, -0.0165, 0.0165)
    for y, z, w in ((0.36, -0.0372, 0.05), (0.62, 0.0370, 0.07), (0.02, 0.0252, 0.04)):                    # Macken an den Kanten
        s.cut(block((0.0165, y, z), (0.012, w, 0.010), Matrix.Rotation(0.6, 4, "Y")))
    n.add(s.bevel(0.0016, 1, 30), "rohholz", raw, 0.4, lambda m, nn: ("rohholz", fresh) if m.y > 0.752 and abs(nn.x) < 0.6 else None, 25)
    for sx, y, z in ((1, 0.50, 0.010), (-1, 0.56, -0.012)):  # Risse
        n.add(block((sx * 0.0163, y, z), (0.0010, 0.26, 0.0016), rx(1.5)), "gummi", (0.12, 0.085, 0.06), 0.0)
    rust = (0.40, 0.27, 0.19)
    for k in range(3):
        turn = Matrix.Translation((0, 0.6350 + 0.0480 * k, 0.016 - 0.017 * k)) @ Matrix.Rotation(0.24 - 0.22 * k, 4, "Z")
        L0 = 0.0920 - 0.012 * k
        n.add(rod((0.0100, 0, 0), "x", 0.0021, L0, 7).move(turn), "stahl", rust, 0.2)
        n.add(rod((0.0100 + L0 / 2 + 0.0045, 0, 0), "x", 0.0021, 0.0090, 7, 0.0002).move(turn), "stahl", rust, 0.2)
        n.add(rod((0.0100 - L0 / 2, 0, 0), "x", 0.0050, 0.0018, 10).bevel(0.0004, 1).move(turn), "stahl", rust, 0.8)
    bake_ao([n], strength=0.6)
    return n


def scherbe():
    """Abgebrochene Bierflasche, Hals in der Faust. Rand und Papier (undurchsichtig), Glas (durchsichtig), alles einfach (undurchsichtig)."""
    segs = 16
    prof = [(-0.0750, 0.0095), (-0.0750, 0.0136), (-0.0735, 0.0150), (-0.0660, 0.0150), (-0.0640, 0.0132), (-0.0100, 0.0130), (0.0400, 0.0134), (0.0560, 0.0152), (0.0720, 0.0205), (0.0880, 0.0290), (0.1000, 0.0338), (0.1120, 0.0360)]
    r = np.random.default_rng(12)
    top = [0.1180 + (0.052 * r.random() ** 1.4 if k % 2 else 0.012 * r.random()) for k in range(segs)]
    top[3], top[9], top[13] = 0.172, 0.181, 0.165

    def shell(net, stoff, tint, d, flip):
        rows = [[Vector((math.sin(math.tau * k / segs) * max(rr - d, 0.001), y, math.cos(math.tau * k / segs) * max(rr - d, 0.001))) for k in range(segs)] for y, rr in prof]
        rows.append([Vector((math.sin(math.tau * (k + 0.12) / segs) * (0.0362 - d), top[k], math.cos(math.tau * (k + 0.12) / segs) * (0.0362 - d))) for k in range(segs)])
        nr = [[None] * segs for _ in rows]
        for i in range(len(rows)):
            for k in range(segs):
                u = rows[min(i + 1, len(rows) - 1)][k] - rows[max(i - 1, 0)][k]
                w = rows[i][(k + 1) % segs] - rows[i][k - 1]
                m = w.cross(u) * -1
                radial = Vector((rows[i][k].x, 0, rows[i][k].z))
                m = (m if m.dot(radial) > 0 else -m).normalized()
                nr[i][k] = -m if flip else m
        for i in range(len(rows) - 1):
            for k in range(segs):
                q = [(i, k), (i, (k + 1) % segs), (i + 1, (k + 1) % segs), (i + 1, k)]
                us = [((kk if kk >= k else segs) / segs * 2.0, rows[a][kk].y / 0.113) for a, kk in q]
                for t in ((0, 1, 2), (0, 2, 3)):
                    net.tri([rows[q[j][0]][q[j][1]] for j in t], [nr[q[j][0]][q[j][1]] for j in t], tint, stoff, [0] * 3, [us[j] for j in t])
        return rows
    glas = Net()
    inner = shell(glas, "fingerabdruck", (1, 1, 1), 0.0026, True)
    outer = shell(glas, "fingerabdruck", (1, 1, 1), 0.0, False)
    fern = Net()
    shell(fern, "gummi", (1, 1, 1), 0.0026, True)
    shell(fern, "gummi", (1, 1, 1), 0.0, False)
    rand = Net()
    for k in range(segs):                                    # Bruchkante, hell
        j = (k + 1) % segs
        q = [outer[-1][k], outer[-1][j], inner[-1][j], inner[-1][k]]
        for t in ((0, 1, 2), (0, 2, 3)):
            rand.tri([q[i] for i in t], [Vector((0, 1, 0))] * 3, (0.86, 0.70, 0.46), "klinge", [0.0] * 3)
    rand.lathe([(-0.0610, 0.0136), (-0.0400, 0.0136)], 14, "rueckseite", (1, 1, 1), uv=lambda f, y: (1 - f, 0.125 + (y + 0.061) / 0.021 * 0.25))     # Halsband, auf dem Kopf
    bake_ao([rand], strength=0.3)
    for net in (glas, fern):
        for i in range(len(net.c)):
            net.c[i] = (1, 1, 1, 1)
    return rand, glas, fern


def schlagring():
    n = Net()
    xs = [-0.0310, -0.0025, 0.0260, 0.0545]
    ys = [0.0, 0.0020, 0.0, -0.0040]
    top, low = [], []
    for x in np.linspace(-0.0500, 0.0735, 60):
        up, dn = None, None
        for cx, cy in zip(xs, ys):
            e = 0.0192 ** 2 - (x - cx) ** 2
            if e > 0:
                h = math.sqrt(e)
                bump = 0.0075 * max(0.0, 1 - ((x - cx) / 0.0125) ** 2) ** 0.6
                up = max(up if up is not None else -9, cy + h * 0.98 + bump)
                dn = min(dn if dn is not None else 9, cy - h * 1.02)
        if up is not None and up - dn > 0.006:
            top.append((float(x), up))
            low.append((float(x), dn))
    s = bar(top + low[::-1], -0.0058, 0.0058)
    for cx, cy in zip(xs, ys):
        s.cut(rod((cx, cy, 0), "z", 0.0140, 0.03, 22))
    n.add(s.bevel(0.0020, 2, 35), "stahl", (0.70, 0.52, 0.24), 0.4, smooth=48)
    bake_ao([n], strength=0.6)
    return n


# --- Wurfdinge ---

def dose():
    n = Net()
    body = [(-0.0500, 0.0330), (0.0420, 0.0330)]
    n.lathe(body, 22, "dose", (1, 1, 1), uv=lambda f, y: (f, 1 - (y + 0.05) / 0.092))
    alu = (0.78, 0.79, 0.81)
    n.lathe([(-0.0500, 0.0330), (-0.0560, 0.0290), (-0.0600, 0.0252), (-0.0600, 0.0236), (-0.0560, 0.0200), (-0.0530, 0.0)], 22, "klinge", alu, sharp=50)
    n.lathe([(0.0420, 0.0330), (0.0520, 0.0282), (0.0560, 0.0266), (0.0600, 0.0278), (0.0600, 0.0262), (0.0555, 0.0250), (0.0550, 0.0)], 22, "klinge", alu, sharp=50)
    n.add(bar(rounded(0.0140, 0.0220, 0.0060, 3), -0.0006, 0.0006).move(Matrix.Translation((0, 0.0568, 0.0040)) @ rx(90)), "klinge", (0.66, 0.67, 0.69), 0.0)     # Lasche
    n.add(bar(rounded(0.0150, 0.0130, 0.0055, 3), -0.0002, 0.0002).move(Matrix.Translation((0, 0.0553, -0.0130)) @ rx(90)), "gummi", BORE, 0.0)
    for i, (p, c) in enumerate(zip(n.p, n.c)):               # eine Delle
        d = math.hypot(p[1] + 0.008, p[0] - 0.012)
        if p[2] > 0 and d < 0.026 and abs(p[1]) < 0.055:
            k = (1 - d / 0.026) ** 2 * 0.005
            n.p[i] = (p[0], p[1], p[2] - k)
    bake_ao([n], strength=0.6)
    return n


def stein():
    n = Net()
    n.add(lump((0.0550, 0.0475, 0.0500), 21, 0.075, 3, 2.7), "stein", (0.52, 0.50, 0.47), 0.0, smooth=24)
    bake_ao([n], strength=0.4)
    return n


def ziegel():
    n = Net()
    s = block((0, 0, 0), (0.2100, 0.0650, 0.1000))
    r = np.random.default_rng(31)
    for ix in range(5):                                      # Lochziegel
        for iz in (-1, 1):
            s.cut(rod((-0.0700 + ix * 0.0350, 0, iz * 0.0220), "y", 0.0098, 0.0900, 10))
    s.bevel(0.0025, 1, 50)
    for c, size, a in (((0.1050, 0.0325, 0.0500), 0.034, 0.7), ((-0.1050, -0.0325, 0.0480), 0.026, 0.5), ((-0.0500, 0.0330, -0.0510), 0.022, 0.9), ((0.0980, 0.0310, -0.0500), 0.018, 0.4)):
        s.cut(block(c, (size, size * 0.7, size), Matrix.Rotation(a, 4, "Y") @ Matrix.Rotation(0.7, 4, "X")))                  # abgeplatzte Ecken
    red, fresh, dark = (0.60, 0.29, 0.20), (0.74, 0.40, 0.28), (0.26, 0.12, 0.09)

    def pick(m, nn):
        if abs(m.y) < 0.0320 and abs(m.x) < 0.085 and abs(m.z) < 0.034 and abs(nn.y) < 0.5:
            return ("ziegel", dark)
        return ("ziegel", fresh) if 0.15 < max(abs(nn.x), abs(nn.y), abs(nn.z)) < 0.93 and abs(m.y) > 0.01 and abs(m.x) + abs(m.z) > 0.08 else None
    n.add(s, "ziegel", red, 0.0, pick, 20)
    for x, z, a in ((-0.045, 0.048, 0.02), (0.035, -0.049, 0.026)):                                                           # Mörtelreste
        n.add(lump((a, 0.014, 0.004), int(a * 1000) + int(r.integers(9)), 0.16, 2, 2.6).move(Matrix.Translation((x, -0.006, z))), "stein", (0.50, 0.48, 0.45), 0.0, smooth=20)
    bake_ao([n], strength=0.7)
    return n


# --- Kasten, Geld, Börse, Tasche, Hülse ---

def kasten():
    """Außen 0,4 x 0,3 x 0,3, Ursprung am Boden, zwanzig Flaschen."""
    n = Net()
    red, deep = (0.70, 0.13, 0.11), (0.44, 0.08, 0.075)
    hx, hz, t = 0.200, 0.150, 0.012
    shell = block((0, 0.1430, 0), (0.4000, 0.2860, 0.3000)).bevel(0.0140, 2, 60)
    shell.cut(block((0, 0.1600, 0), (0.4000 - 2 * t, 0.2900, 0.3000 - 2 * t)))
    for sx in (-1, 1):                                       # Grifflöcher und Fenster
        shell.cut(block((sx * hx, 0.2200, 0), (0.05, 0.0440, 0.1180)).bevel(0.012, 2, 60))
        for z in (-0.075, 0.075):
            shell.cut(block((sx * hx, 0.1050, z), (0.05, 0.0900, 0.0900)).bevel(0.012, 1, 60))
    n.add(shell, "kunststoff", red, 0.6, lambda m, nn: ("kunststoff", deep) if abs(m.x) < hx - t - 0.0005 and abs(m.z) < hz - t - 0.0005 else None, 32)
    rim = block((0, 0.2790, 0), (0.4080, 0.0170, 0.3080)).bevel(0.0040, 2, 60)
    rim.cut(block((0, 0.2790, 0), (0.4000 - 2 * t, 0.05, 0.3000 - 2 * t)))
    n.add(rim, "kunststoff", red, 1.0)
    foot = block((0, 0.0140, 0), (0.4060, 0.0220, 0.3060)).bevel(0.0030, 1, 60)
    n.add(foot, "kunststoff", deep, 1.0)
    for ix in range(4):
        n.add(block((-0.114 + ix * 0.076, 0.1000, 0), (0.0040, 0.1700, 0.2760)), "kunststoff", deep, 0.0)
    for iz in range(3):
        n.add(block((0, 0.1000, -0.070 + iz * 0.070), (0.3760, 0.1700, 0.0040)), "kunststoff", deep, 0.0)
    glass, paper = (0.33, 0.17, 0.075), (0.60, 0.12, 0.11)
    for ix in range(5):
        for iz in range(4):
            a = Net()
            a.lathe([(0.1450, 0.0310), (0.1880, 0.0310), (0.2060, 0.0235), (0.2240, 0.0135)], 8, "gummi", glass, sharp=60)
            a.lathe([(0.2240, 0.0138), (0.2440, 0.0132)], 8, "gummi", paper)
            a.lathe([(0.2440, 0.0126), (0.2600, 0.0126)], 8, "gummi", glass)
            a.lathe([(0.2585, 0.0158), (0.2680, 0.0146), (0.2695, 0.0128)], 12, "stahl", (0.80, 0.62, 0.28), sharp=70)
            a.lathe([(0.2695, 0.0128), (0.2702, 0.0)], 12, "kronkorken", (1, 1, 1), sharp=80,
                    uv=lambda f, y: (0.5, 0.5) if y > 0.27 else (0.5 + math.sin(f * math.tau) * 0.46, 0.5 + math.cos(f * math.tau) * 0.46))
            turn = Matrix.Translation((-0.152 + ix * 0.076, 0, -0.105 + iz * 0.070)) @ Matrix.Rotation((ix * 1.7 + iz * 2.9) % math.tau, 4, "Y")
            a.p = [tuple(turn @ Vector(p)) for p in a.p]
            a.n = [tuple(turn.to_3x3() @ Vector(p)) for p in a.n]
            for f in ("p", "n", "c", "u", "m"):
                getattr(n, f).extend(getattr(a, f))
    # Schild auf beiden Längsseiten: oberer Teil des Felds, Ellipse
    for s in (-1, 1):
        rim_pts = [Vector((math.cos(a) * 0.1560 * s, 0.1500 + math.sin(a) * 0.0760, s * (hz + 0.0012))) for a in np.linspace(0, math.tau, 28, endpoint=False)]
        uv = [(0.5 + math.cos(a) * 0.483, 0.25 - math.sin(a) * 0.2335) for a in np.linspace(0, math.tau, 28, endpoint=False)]
        for i in range(28):
            j = (i + 1) % 28
            n.tri([Vector((0, 0.1500, s * (hz + 0.0012))), rim_pts[i], rim_pts[j]], [Vector((0, 0, s))] * 3, (1, 1, 1), "kasten", [0] * 3, [(0.5, 0.25), uv[i], uv[j]])
    bake_ao([n], strength=0.75)
    for i, p in enumerate(n.p):                              # große Wände haben nur Ecken unter dem Rand: dort nicht abdunkeln
        if max(abs(p[0]) - hx, abs(p[2]) - hz) > -0.0005:
            n.c[i] = (*n.c[i][:3], max(n.c[i][3], 0.88))
    return n


def buendel(n, at, yaw, h, seed):
    """Ein Bündel Scheine mit Banderole: 0,135 x h x 0,066, Unterkante bei at.y."""
    w, d = 0.0675, 0.0330
    turn = Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Y")
    r = np.random.default_rng(seed)
    a = Net()
    lay = [0.0, h * 0.35, h * 0.7, h]
    off = [Vector((float(r.uniform(-1, 1)) * 0.0016, 0, float(r.uniform(-1, 1)) * 0.0014)) for _ in lay]
    ring = [[Vector((x * w, y + (0.0012 if abs(x) == 1 and i == 3 else 0), z * d)) + off[i] for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for i, y in enumerate(lay)]
    white = (0.84, 0.84, 0.82)
    for i in range(3):
        for k in range(4):
            j = (k + 1) % 4
            q = [ring[i][k], ring[i][j], ring[i + 1][j], ring[i + 1][k]]
            nn = Vector(((0, 0, -1), (1, 0, 0), (0, 0, 1), (-1, 0, 0))[k])
            v0, v1 = 0.515 + lay[i] / 0.09, 0.515 + lay[i + 1] / 0.09
            us = [(0, v0), (0.9 if k % 2 == 0 else 0.45, v0), (0.9 if k % 2 == 0 else 0.45, v1), (0, v1)]
            for t in ((0, 1, 2), (0, 2, 3)):
                a.tri([q[m] for m in t], [nn] * 3, white, "geld", [0] * 3, [us[m] for m in t])
    q, us = ring[3], [(0.01, 0.01), (0.99, 0.01), (0.99, 0.49), (0.01, 0.49)]
    for t in ((0, 1, 2), (0, 2, 3)):
        a.tri([q[m] for m in t], [Vector((0, 1, 0))] * 3, white, "geld", [0] * 3, [us[m] for m in t])
    # Banderole
    b = [(-d - 0.0022, -0.0002), (-d - 0.0022, h + 0.0014), (d + 0.0022, h + 0.0014), (d + 0.0022, -0.0002)]
    for i in range(3):
        (z0, y0), (z1, y1) = b[i], b[i + 1]
        nn = Vector(((0, 0, -1), (0, 1, 0), (0, 0, 1))[i])
        q = [Vector((-0.0125, y0, z0)), Vector((0.0125, y0, z0)), Vector((0.0125, y1, z1)), Vector((-0.0125, y1, z1))]
        us = [(0.0, 0.835), (0.0, 0.995), (0.6, 0.995), (0.6, 0.835)]
        for t in ((0, 1, 2), (0, 2, 3)):
            a.tri([q[m] for m in t], [nn] * 3, white, "geld", [0] * 3, [us[m] for m in t])
    a.p = [tuple(turn @ Vector(p)) for p in a.p]
    a.n = [tuple(turn.to_3x3() @ Vector(p)) for p in a.n]
    for f in ("p", "n", "c", "u", "m"):
        getattr(n, f).extend(getattr(a, f))


def schein(n, at, yaw, seed, width=0.135):
    """Ein loser Schein, leicht gewellt."""
    r = np.random.default_rng(seed)
    turn = Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Y")
    ph = r.random(2) * 6.28
    nx, nz = 6, 2
    g = [[Vector(((i / nx - 0.5) * width, 0.0012 + 0.0030 * (1 + math.sin(i * 1.1 + ph[0] + j * 0.6)) * 0.5, (j / nz - 0.5) * 0.066)) for j in range(nz + 1)] for i in range(nx + 1)]
    for i in range(nx):
        for j in range(nz):
            c = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            for t in ((0, 1, 2), (0, 2, 3)):
                n.tri([turn @ g[c[m][0]][c[m][1]] for m in t], [Vector((0, 1, 0))] * 3, (0.84, 0.84, 0.82), "geld", [0] * 3, [(0.01 + c[m][0] / nx * 0.98, 0.01 + c[m][1] / nz * 0.48) for m in t])


def geldstapel():
    """Beute auf dem Tresen, Platz 0,34 x 0,06 x 0,16, Mitte bei 0 (wie der alte Klotz)."""
    n = Net()
    y = -0.030
    for i, (x, z, yaw, h, lay) in enumerate(((-0.098, -0.038, 0.06, 0.019, 0), (-0.094, 0.036, -0.08, 0.021, 0), (0.050, -0.036, 0.12, 0.020, 0), (0.046, 0.040, -0.03, 0.018, 0), (-0.092, 0.002, 0.30, 0.020, 0.021), (0.030, 0.004, 1.35, 0.019, 0.020))):
        buendel(n, (x, y + lay, z), yaw, h, 40 + i)
    schein(n, (0.118, y, -0.050), 0.7, 51)
    schein(n, (0.125, y + 0.0015, 0.030), -0.5, 52)
    schein(n, (0.050, y + 0.0410, 0.004), 0.3, 53)
    bake_ao([n], strength=0.7)
    return n


def boerse():
    """Geldbörse 0,12 x 0,02 x 0,085, geschlossen, ein Schein schaut heraus."""
    n = Net()
    tan = (0.40, 0.24, 0.14)
    for y, h in ((0.0050, 0.0088), (-0.0050, 0.0088)):
        n.add(bar(rounded(0.1200, 0.0850, 0.0070, 3), -h / 2, h / 2).bevel(0.0028, 2, 50).move(Matrix.Translation((0, y, 0)) @ rx(90)), "leder", tan, 0.5)
    n.add(block((0, 0, 0.0405), (0.1180, 0.0165, 0.0060)).bevel(0.0028, 2), "leder", tan, 0.6)
    n.add(block((0.0, 0.0, -0.0400), (0.1060, 0.0022, 0.0080)), "leder", (0.20, 0.12, 0.08), 0.0)
    for s in (-1, 1):                                        # Naht
        for i in range(15):
            n.add(block((-0.0510 + i * 0.0073, s * 0.0096, -0.0385), (0.0044, 0.0006, 0.0008)), "stoff", (0.80, 0.68, 0.48), 0.0)
        for i in range(10):
            n.add(block((0.0560, s * 0.0096, -0.0330 + i * 0.0073), (0.0008, 0.0006, 0.0044)), "stoff", (0.80, 0.68, 0.48), 0.0)
    schein(n, (-0.004, -0.0024, -0.0180), 0.0, 61, 0.104)
    n.add(rod((0.0380, 0.0098, 0.0060), "y", 0.0058, 0.0024, 14).bevel(0.0008, 1), "klinge", BRASS, 0.0)
    bake_ao([n], strength=0.6)
    return n


def tasche():
    """Sporttasche, liegt entlang X: 0,56 lang, Rolle mit Radius 0,17, Boden bei 0."""
    n = Net()
    blue, dark, cream = (0.17, 0.235, 0.335), (0.08, 0.10, 0.14), (0.68, 0.61, 0.45)
    segs = 20

    def ring(x, k, sag):
        out = []
        for i in range(segs):
            a = math.tau * i / segs
            y, z = math.cos(a) * 0.170 * k, math.sin(a) * 0.172 * k
            y = max(y * (1 - sag * max(math.cos(a), 0)), -0.158 * k)                        # Boden flach, oben etwas eingesunken
            out.append(Vector((x, 0.160 + y, z * (1 + 0.05 * (math.cos(a) < 0)))))
        return out
    xs = [(-0.280, 0.86, 0.04), (-0.272, 0.95, 0.05), (-0.250, 1.0, 0.06), (-0.160, 0.99, 0.10), (-0.060, 0.985, 0.13), (0.050, 0.98, 0.13), (0.160, 0.99, 0.09), (0.250, 1.0, 0.06), (0.272, 0.95, 0.05), (0.280, 0.86, 0.04)]
    body = loft([ring(*q) for q in xs])
    n.add(body, "stoff", blue, 0.0, lambda m, nn: ("stoff", dark) if abs(m.x) > 0.2795 or m.y < 0.008 else None, 48)
    for x in (-0.250, 0.250):                                # Keder an den Stirnseiten
        rr = ring(x, 1.002, 0.06)
        for i in range(segs):
            a, b = rr[i], rr[(i + 1) % segs]
            m = (a + b) / 2
            q = (b - a).normalized().to_track_quat("Z", "X").to_matrix().to_4x4()
            n.add(rod((0, 0, 0), "z", 0.0042, (b - a).length * 1.08, 5).move(Matrix.Translation(m) @ q), "stoff", dark, 0.0)

    def band(pts, half, tint, stoff="stoff", t=0.0022):
        """Gurt entlang eines Pfads, Breite in X."""
        for a, b in zip(pts, pts[1:]):
            m, d = (a + b) / 2, b - a
            up = d.cross(Vector((1, 0, 0))).normalized()
            rot = Matrix((Vector((1, 0, 0)), up, d.normalized())).transposed().to_4x4()
            n.add(block((0, 0, 0), (half * 2, t, d.length * 1.04)).move(Matrix.Translation(m) @ rot), stoff, tint, 0.0)
    for x in (-0.130, 0.130):                                # Gurte rundherum
        rr = ring(x, 1.004, 0.095)
        band(rr + rr[:1], 0.0190, cream)
    for s in (-1, 1):                                        # Tragegriffe
        pts = []
        for i in range(12):
            f = i / 12
            pts.append(Vector((-0.130 + 0.260 * f, 0.292 + 0.052 * math.sin(f * math.pi) ** 0.7, s * (0.070 - 0.030 * math.sin(f * math.pi)))))
        for a, b in zip(pts, pts[1:]):
            d = b - a
            q = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
            mid = abs((a + b).x / 2) < 0.045
            n.add(rod((0, 0, 0), "z", 0.0100 if mid else 0.0062, d.length * 1.08, 7).move(Matrix.Translation((a + b) / 2) @ q), "gummi" if mid else "stoff", RUBBER if mid else cream, 0.0)
    # Reißverschluss oben, Seitentasche vorn
    top = [Vector((x, 0.160 + 0.170 * k * (1 - sag) + 0.0008, 0)) for x, k, sag in xs[1:-1]]
    for a, b in zip(top, top[1:]):
        d = b - a
        q = Matrix((d.normalized(), Vector((0, 0, 1)).cross(d).normalized(), Vector((0, 0, 1)))).transposed().to_4x4()
        n.add(block((0, 0, 0), (d.length * 1.02, 0.0030, 0.0230)).move(Matrix.Translation((a + b) / 2) @ q), "stoff", dark, 0.0)
        n.add(block((0, 0.0020, 0), (d.length * 1.02, 0.0022, 0.0060)).move(Matrix.Translation((a + b) / 2) @ q), "griff", (0.50, 0.50, 0.52), 0.0)
    n.add(block((-0.180, 0.3190, 0.0), (0.0240, 0.0050, 0.0100)).bevel(0.0015, 1), "klinge", (0.62, 0.62, 0.64), 0.4)
    n.add(block((0, 0.1450, 0.1700), (0.2000, 0.1300, 0.0220), rx(4.0)).bevel(0.0090, 2), "stoff", (0.155, 0.215, 0.31), 0.2)
    n.add(block((0, 0.2020, 0.1800), (0.1700, 0.0100, 0.0040), rx(4.0)), "griff", (0.50, 0.50, 0.52), 0.0)
    bake_ao([n], strength=0.6)
    return n


def huelse():
    n = Net()
    n.lathe([(-0.0075, 0.0), (-0.0075, 0.0034), (-0.0066, 0.0034), (-0.0063, 0.0028), (-0.0054, 0.0031), (0.0075, 0.0030), (0.0075, 0.0024), (0.0010, 0.0022)], 10, "stahl",
            [(0.72, 0.55, 0.26)] * 6 + [BORE] * 2, sharp=50)
    return n


def turned(net, mat):
    net.p = [tuple(mat @ Vector(p)) for p in net.p]
    net.n = [tuple((mat.to_3x3() @ Vector(p)).normalized()) for p in net.n]
    return net


def geldhand():
    """Das Bündel in der Hand beim Übergeben: hochkant, die Schauseite nach +Z, 0,066 x 0,124 x 0,0125."""
    n = Net()
    buendel(n, (0, 0, 0), 0.0, 0.0105, 71)
    turn = Matrix.Translation((0, 0, -0.0055)) @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Diagonal((0.92, 1.0, 1.0, 1.0))
    turned(n, turn)
    bake_ao([n], strength=0.3)
    return n


def tuetchen_papier(length, r0, r1, filt):
    """Selbstgedrehte (r0 Mundstück, r1 Glut) bzw. Zigarette, entlang Y, Glut oben."""
    n = Net()
    h = length / 2
    paper, cork, ash = (0.93, 0.91, 0.86), (0.80, 0.55, 0.30), (0.42, 0.41, 0.40)

    def r(y):
        return r0 + (r1 - r0) * (y + h) / length
    n.lathe([(-h, 0.0), (-h, r0 * 0.95), (-h + filt, r(-h + filt))], 10, "ziegel" if filt > 0.02 else "leder", cork if filt > 0.02 else (0.82, 0.76, 0.66), sharp=60)
    ys = np.linspace(-h + filt, h - 0.008, 5)
    n.lathe([(float(y), r(y) * (1.02 + (0.02 if i % 2 else -0.02))) for i, y in enumerate(ys)], 10, "leder", paper, sharp=80)
    n.lathe([(h - 0.008, r1), (h - 0.003, r1 * 0.95), (h, r1 * 0.6), (h, 0.0)], 10, "stein", ash, sharp=80)
    return n


def fern():
    """Einfache Fassungen für die Ferne und die Grafikstufe niedrig."""
    out = {}
    n = Net()
    n.lathe([(-0.0600, 0.0), (-0.0600, 0.0250), (-0.0500, 0.0330)], 10, "klinge", (0.78, 0.79, 0.81), sharp=50)
    n.lathe([(-0.0500, 0.0330), (0.0420, 0.0330)], 10, "dose", (1, 1, 1), uv=lambda f, y: (f, 1 - (y + 0.05) / 0.092))
    n.lathe([(0.0420, 0.0330), (0.0590, 0.0265), (0.0570, 0.0)], 10, "klinge", (0.78, 0.79, 0.81), sharp=50)
    out["dose"] = n
    n = Net()
    n.add(lump((0.0550, 0.0475, 0.0500), 21, 0.075, 1, 2.7), "stein", (0.52, 0.50, 0.47), 0.0, smooth=24)
    out["stein"] = n
    n = Net()
    n.add(block((0, 0, 0), (0.2100, 0.0650, 0.1000)), "ziegel", (0.58, 0.28, 0.20), 0.0)
    out["ziegel"] = n
    n = Net()
    red, deep = (0.70, 0.13, 0.11), (0.30, 0.06, 0.055)
    n.add(block((0, 0.1430, 0), (0.4040, 0.2860, 0.3040)), "kunststoff", red, 0.0, lambda m, nn: ("kunststoff", deep) if nn.y > 0.9 else None)
    for sx in (-1, 1):
        n.add(block((sx * 0.2022, 0.2200, 0), (0.001, 0.0440, 0.1180)), "gummi", (0.10, 0.03, 0.03), 0.0)
    for ix in range(5):
        for iz in range(4):
            x, z = -0.152 + ix * 0.076, -0.105 + iz * 0.070
            c = [Vector((x + math.sin(a) * 0.0150, 0.2880, z + math.cos(a) * 0.0150)) for a in np.linspace(0, math.tau, 5, endpoint=False)]
            for i in range(1, 4):
                n.tri([c[0], c[i], c[i + 1]], [Vector((0, 1, 0))] * 3, (0.80, 0.62, 0.28), "stahl", [0] * 3)
    for s in (-1, 1):
        q = [Vector((-0.158 * s, 0.072, s * 0.1524)), Vector((0.158 * s, 0.072, s * 0.1524)), Vector((0.158 * s, 0.228, s * 0.1524)), Vector((-0.158 * s, 0.228, s * 0.1524))]
        us = [(0.01, 0.49), (0.99, 0.49), (0.99, 0.01), (0.01, 0.01)]
        for t in ((0, 1, 2), (0, 2, 3)):
            n.tri([q[i] for i in t], [Vector((0, 0, s))] * 3, (1, 1, 1), "kasten", [0] * 3, [us[i] for i in t])
    out["kasten"] = n
    n = Net()
    n.add(bar(rounded(0.1200, 0.0850, 0.0070, 1), -0.0098, 0.0098).move(rx(90)), "leder", (0.40, 0.24, 0.14), 0.0)
    out["boerse"] = n
    n = Net()
    ring = [Vector((0, 0.160 + max(math.cos(a) * 0.170, -0.158), math.sin(a) * 0.176)) for a in np.linspace(0, math.tau, 10, endpoint=False)]
    n.add(loft([[v * 1.0 + Vector((x, 0, 0)) for v in ring] for x in (-0.278, 0.278)]), "stoff", (0.17, 0.235, 0.335), 0.0, smooth=48)
    for x in (-0.130, 0.130):
        n.add(loft([[Vector((x + d, 0.160 + (v.y - 0.160) * 1.02, v.z * 1.02)) for v in ring] for d in (-0.019, 0.019)]), "stoff", (0.68, 0.61, 0.45), 0.0, smooth=48)
    out["tasche"] = n
    return out


def more(nets):
    for name, parts, got in (("revolver", ("koerper", "trommel", "hahn"), revolver()), ("flinte", ("koerper", "schaft", "verschluss"), schrotflinte()), ("mp", ("koerper", "magazin", "verschluss"), maschinenpistole())):
        for part, net in zip(parts, got):
            nets["%s_%s" % (name, part)] = net
    nets["schlaeger"], nets["brechstange"], nets["latte"], nets["schlagring"] = schlaeger(), brechstange(), latte(), schlagring()
    nets["scherbe_rand"], nets["scherbe_glas"], nets["scherbe_einfach"] = scherbe()
    nets["dose"], nets["stein"], nets["ziegel"] = dose(), stein(), ziegel()
    nets["kasten"], nets["geldstapel"], nets["boerse"], nets["tasche"], nets["huelse"] = kasten(), geldstapel(), boerse(), tasche(), huelse()
    nets["geldhand"], nets["joint"], nets["zigarette"] = geldhand(), turned(tuetchen_papier(0.092, 0.0052, 0.0072, 0.016), rx(-90)), tuetchen_papier(0.110, 0.0062, 0.0062, 0.028)
    for name, net in fern().items():
        nets[name + "_fern"] = net
