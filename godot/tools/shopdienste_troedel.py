"""Trödel, Pfandhaus, Geschenke, Handarbeit, Künstlerbedarf, Schreibwaren (Auftrag 67). Reihen 0,93 m um die Regalmitte, Möbel mit Rückseite z = 0."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, WEISS, glanz, glas, lage, mix, rahmen, ring, rot, seed, wand
from shopretail_base import polster, smooth
from shopretail_kit import R
from shopretail_technik import becher, kerze, schuessel, teller


def gitarre_form(k):
    from shapely.geometry import Point
    from shapely.ops import unary_union
    if k == 0:                                                                     # akustisch
        return unary_union([Point(0, 0.18).buffer(0.185, 12), Point(0, 0.42).buffer(0.135, 12), Point(0, 0.31).buffer(0.120, 10)]).buffer(0.02).buffer(-0.02)
    if k == 1:                                                                     # elektrisch mit zwei Hörnern
        a = unary_union([Point(0, 0.16).buffer(0.165, 12), Point(-0.08, 0.34).buffer(0.075, 8), Point(0.08, 0.33).buffer(0.065, 8), Point(0, 0.27).buffer(0.11, 8)])
        return a.difference(Point(0.03, 0.44).buffer(0.075, 8)).buffer(0.015).buffer(-0.015)
    return unary_union([Point(0, 0.09).buffer(0.10, 12), Point(0, 0.24).buffer(0.08, 12), Point(0, 0.165).buffer(0.06, 8)]).buffer(0.012).buffer(-0.012)     # Geige


def saiten(p, k):
    """Saiteninstrument, Unterkante etwa y = 0, Rückseite z = 0."""
    form = gitarre_form(k)
    dick, top = [0.095, 0.045, 0.04][k], [0.50, 0.40, 0.31][k]
    hals = [0.34, 0.42, 0.14][k]
    p.tint = True
    p.plate("lackholz", form, 0.0, dick, ["#c8883e", "#b02a2a", "#8a3f1c"][k], bevel=0.006, side=["#7a4a22", "#8a1f1f", "#6a2c12"][k])
    p.tint = False
    y0 = [0.32, 0.26, 0.20][k]
    p.b("nussbaum", 0, y0, dick - 0.004, [0.052, 0.050, 0.024][k], top + hals - y0, 0.022, "#3a2214", bevel=0.004)
    p.b("nussbaum", 0, top + hals - 0.002, dick - 0.010, [0.075, 0.07, 0.035][k], [0.17, 0.16, 0.09][k], 0.018, "#3a2214" if k != 1 else "#d8b070", bevel=0.005)
    if k < 2:
        for s in (-1, 1):
            for q in range(3):
                p.tube("chrom", [(s * 0.030, top + hals + 0.03 + q * 0.045, dick - 0.010), (s * 0.056, top + hals + 0.03 + q * 0.045, dick - 0.010)], 0.005, CHROM, sides=5)
        for q in range(10):
            p.b("chrom", 0, y0 + 0.05 + q * 0.045, dick + 0.0068, 0.048, 0.003, 0.002, CHROM, n=0)
    if k == 0:
        p.lathe("matt", [(0.055, 0), (0, 0.0005)], "#1a100a", seg=20, axis="z", center=(0, 0.33, dick + 0.0006))
        p.b("nussbaum", 0, 0.14, dick + 0.003, 0.13, 0.022, 0.010, "#2a160c", bevel=0.002)
    elif k == 1:
        p.b("plastik", 0.02, 0.12, dick + 0.001, 0.20, 0.16, 0.004, "#f0ece0", bevel=0.001)
        for q in range(2):
            p.b("plastik", 0, 0.15 + q * 0.07, dick + 0.006, 0.075, 0.020, 0.012, SCHWARZ, bevel=0.003)
        p.b("chrom", 0, 0.09, dick + 0.005, 0.08, 0.025, 0.012, CHROM, bevel=0.002)
        for q in range(2):
            p.lathe("plastik", [(0.012, 0), (0.010, 0.012), (0, 0.013)], SCHWARZ, seg=10, axis="z", center=(0.095, 0.10 + q * 0.04, dick - 0.002))
    else:
        p.b("lackholz", 0, 0.13, dick + 0.008, 0.045, 0.026, 0.018, "#d8a868", bevel=0.002)
        p.b("nussbaum", 0, 0.02, dick + 0.006, 0.03, 0.085, 0.014, SCHWARZ, bevel=0.003)
        p.blob("nussbaum", (0, top + hals + 0.095, dick - 0.008), (0.016, 0.016, 0.014), "#3a2214", seg=8, rings=6)
    for q in range(4):
        x = -0.015 + q * 0.010 if k < 2 else -0.007 + q * 0.0047
        p.tube("chrom", [(x, [0.15, 0.10, 0.10][k], dick + [0.0085, 0.012, 0.012][k]), (x, top + hals + 0.02, dick + 0.008)], 0.0007, "#d8dadc", sides=3)


def instrumente():
    out = []
    for i, (k, c) in enumerate(((0, 0), (1, 1), (2, 2))):
        p = wand(["gitarre_akustisch", "gitarre_elektrisch", "geige"][i])
        p.b("stahl", 0, [0.80, 0.78, 0.42][i], 0.004, 0.05, 0.05, 0.008, STAHL, bevel=0.002)
        p.b("stahl", 0, [0.82, 0.80, 0.435][i], [0.045, 0.02, 0.018][i], 0.02, 0.012, [0.085, 0.04, 0.036][i], STAHL, bevel=0.002)
        saiten(p, k)
        out.append(p)
    p = wand("trompete")                                                                                # liegt im Regal, 0,5 lang
    p.lathe("messing", [(0.062, 0.25), (0.055, 0.248), (0.022, 0.19), (0.009, 0.10), (0.006, -0.22), (0.009, -0.24), (0.010, -0.25), (0, -0.25)], MESSING, seg=18, axis="x", center=(0, 0.062, 0.0), crease=80)
    p.tube("messing", smooth([(0.13, 0.062, 0.0), (0.17, 0.050, 0.03), (0.13, 0.035, 0.04), (-0.05, 0.035, 0.04), (-0.12, 0.040, 0.03), (-0.10, 0.060, 0.0)], 4), 0.0062, MESSING, sides=6)
    for q in range(3):
        p.lathe("messing", [(0.011, 0), (0.011, 0.085), (0.004, 0.088), (0.004, 0.105), (0.010, 0.107), (0, 0.111)], MESSING, seg=10, center=(-0.02 + q * 0.027, 0, 0.022))
    out.append(p)
    p = wand("akkordeon", worn=0.6)
    p.b("lack", -0.14, 0, 0, 0.09, 0.32, 0.17, "#a01f2a", bevel=0.014, n=2)
    p.b("lack", 0.14, 0, 0, 0.09, 0.32, 0.17, "#a01f2a", bevel=0.014, n=2)
    for q in range(9):
        p.b("stoff_fein", -0.088 + q * 0.022, 0.012, 0, 0.012, 0.296, 0.150, "#1d1a1a", bevel=0.004)
        p.b("matt", -0.088 + q * 0.022, 0.02, 0, 0.023, 0.28, 0.140, "#5a1a20", n=0)
    p.b("plastik", 0.18, 0.02, 0.085, 0.045, 0.28, 0.02, "#f4f0e6", bevel=0.003)
    for q in range(9):
        p.b("plastik", 0.17, 0.04 + q * 0.029, 0.097, 0.022, 0.012, 0.010, SCHWARZ, bevel=0.002)
    for a in range(3):
        for b in range(6):
            p.lathe("plastik", [(0.006, 0), (0.005, 0.005), (0, 0.006)], "#f4f0e6", seg=6, axis="z", center=(-0.165 + a * 0.022, 0.06 + b * 0.04, 0.0845))
    out.append(p)
    p = wand("plattenspieler", worn=0.4)
    p.b("nussbaum", 0, 0, 0, 0.44, 0.10, 0.34, NUSS, bevel=0.008)
    p.b("alu", 0, 0.098, 0, 0.42, 0.006, 0.32, "#c8cacc", bevel=0.001)
    p.lathe("gummi", [(0.142, 0.10), (0.145, 0.105), (0.145, 0.118), (0, 0.118)], "#1c1c1e", seg=26, center=(-0.05, 0, 0))
    p.lathe("papier", [(0.048, 0.118), (0.048, 0.1187), (0, 0.1187)], "#c23a2e", seg=16, center=(-0.05, 0, 0))
    p.lathe("chrom", [(0.020, 0.10), (0.020, 0.13), (0, 0.132)], CHROM, seg=12, center=(0.16, 0, -0.11))
    p.tube("chrom", [(0.16, 0.128, -0.11), (0.15, 0.135, 0.05), (0.06, 0.125, 0.09)], 0.005, CHROM, sides=6)
    out.append(p)
    return out


def kisten():
    out = []
    p = R("plattenkiste", worn=0.7, grime=0.08)                                                              # Schallplatten zum Blättern, 0,95 × 0,85 × 0,62 um die Mitte
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.b("altholz", sx * 0.44, 0, sz * 0.27, 0.05, 0.60, 0.05, "#8a6038", bevel=0.005)
    p.b("altholz", 0, 0.55, 0, 0.95, 0.025, 0.62, "#a5784a", bevel=0.005)
    for z in (-0.30, 0.30):
        p.b("altholz", 0, 0.565, z, 0.95, 0.20, 0.018, "#a5784a", bevel=0.004)
    for x in (-0.466, 0, 0.466):
        p.b("altholz", x, 0.565, 0, 0.018, 0.20, 0.60, "#a5784a", bevel=0.004)
    for a, x in enumerate((-0.233, 0.233)):
        for k in range(15):
            p.box("papier", (x, 0.575 + 0.151, 0.235 - k * 0.034), (0.315, 0.315, 0.007), BUNT[(k * 3 + a) % 10], n=0, turn=rot(0, -16 + (k % 4)))
        alt = lage(p, (x, 0.575 + 0.158, 0.2445), rot(0, -16))
        p.b("papier", 0, -0.158, 0, 0.315, 0.315, 0.006, "#d8d0c0", n=0)
        p.label("platte%d" % (a * 3 + 1), (0, 0, 0.0036), (0.313, 0.313))
        p.place(*alt)
    p.b("altholz", 0, 0.16, 0, 0.90, 0.022, 0.52, "#8a6038", bevel=0.004)
    r = seed("kiste")
    for k in range(3):
        p.b("karton", -0.29 + k * 0.29, 0.18, 0, 0.26, 0.20, 0.40, ["#b98e5e", "#7a5a3a", "#a87f52"][k], bevel=0.004)
    p.solid((0, 0.42, 0), (0.95, 0.84, 0.62))
    out.append(p)
    for i in range(2):                                                                                         # Holzkiste mit Krimskrams, 0,6 × 0,4 × 0,42 um die Mitte
        p = R("troedelkiste_%d" % i, worn=0.9, grime=0.12)
        for y in (0.0, 0.10, 0.20):
            for z in (-0.20, 0.20):
                p.b("altholz", 0, y + 0.01, z, 0.60, 0.085, 0.014, "#9a7248", bevel=0.003)
            for x in (-0.295, 0.295):
                p.b("altholz", x, y + 0.01, 0, 0.014, 0.085, 0.40, "#9a7248", bevel=0.003)
        for sx in (-1, 1):
            for sz in (-1, 1):
                p.b("altholz", sx * 0.275, 0, sz * 0.18, 0.03, 0.30, 0.03, "#7a5630", n=0)
        p.b("altholz", 0, 0.0, 0, 0.58, 0.20, 0.39, "#4a3420", n=0)
        r = seed("krims%d" % i)
        for k in range(9):
            x, z = -0.20 + (k % 3) * 0.20, -0.11 + (k // 3) * 0.11
            c = [MESSING, "#2f6a9a", "#e8e2d2", "#8a2f2a", "#3f6a4a", CHROM][int(r.integers(0, 6))]
            art = (k + i) % 4
            if art == 0:
                p.lathe("keramik", [(0.03, 0.195), (0.045, 0.24), (0.040, 0.32), (0.022, 0.36), (0.028, 0.385), (0.022, 0.385), (0.015, 0.36)], c, seg=12, center=(x, 0, z))
            elif art == 1:
                p.box("leder", (x, 0.27, z), (0.12, 0.17, 0.035), c, bevel=0.004, turn=rot(float(r.uniform(-20, 20)), -12))
            elif art == 2:
                p.lathe("messing", [(0.035, 0.195), (0.012, 0.22), (0.009, 0.36), (0.022, 0.375), (0.022, 0.39), (0, 0.385)], MESSING, seg=12, center=(x, 0, z))
            else:
                p.b("lack", x, 0.195, z, 0.12, 0.09, 0.09, c, bevel=0.006)
        p.solid((0, 0.17, 0), (0.6, 0.34, 0.42))
        out.append(p)
    return out


def radio(p, x, y, z, k):
    p.b("nussbaum", x, y, z, 0.30, 0.19, 0.14, ["#6a3f22", "#8a5a30", "#3a2418"][k % 3], bevel=0.022, n=2)
    p.b("stoff", x - 0.055, y + 0.035, z + 0.0695, 0.15, 0.12, 0.003, "#c8a868", n=0)
    p.b("plastik", x + 0.085, y + 0.11, z + 0.070, 0.085, 0.04, 0.003, "#f0e2b0", n=0)
    for q in range(2):
        p.lathe("plastik", [(0.015, 0), (0.013, 0.014), (0, 0.015)], "#e8dcc0", seg=10, axis="z", center=(x + 0.062 + q * 0.045, y + 0.055, z + 0.069))


def regalware():
    out = []
    for i in range(3):
        p = wand("troedelreihe_%d" % i, worn=0.6, grime=0.08)
        r = seed("troedel%d" % i)
        if i == 0:
            radio(p, -0.29, 0, 0, 0)
            p.lathe("messing", [(0.05, 0), (0.05, 0.012), (0.012, 0.03), (0.010, 0.13), (0.026, 0.14), (0.026, 0.155), (0, 0.15)], MESSING, seg=14, center=(-0.07, 0, 0.03))
            p.lathe("plastik", [(0.011, 0.148), (0.010, 0.24), (0, 0.244)], "#f0e8d2", seg=8, center=(-0.07, 0, 0.03))
            p.lathe("keramik", [(0.045, 0), (0.07, 0.06), (0.062, 0.14), (0.025, 0.19), (0.034, 0.22), (0.028, 0.22), (0.018, 0.19)], "#2f5a8a", seg=18, center=(0.07, 0, -0.01), crease=60)
            for q in range(5):
                p.b("leder", 0.18 + q * 0.030, 0, -0.01, 0.028, 0.19 + 0.015 * (q % 3), 0.15, ["#6a2a22", "#3a4a3a", "#7a5a2a", "#2a2a3a", "#8a6a4a"][q], bevel=0.003)
            p.lathe("alu", [(0, -0.03), (0.055, -0.03), (0.058, 0), (0.055, 0.03), (0, 0.032)], "#3a7a6a", seg=18, axis="z", center=(0.40, 0.062, 0.01))
            alt = lage(p, (0.40, 0.062, 0.01))
            p.round_label("zifferblatt2", 0.050, 0.0328, seg=16, part=0.98)
            p.place(*alt)
        elif i == 1:
            p.b("eisen", -0.30, 0, 0, 0.28, 0.07, 0.22, "#22262a", bevel=0.012, n=2)                            # Schreibmaschine
            p.b("eisen", -0.30, 0.065, -0.05, 0.26, 0.07, 0.11, "#22262a", bevel=0.012, n=2)
            p.lathe("gummi", [(0, -0.15), (0.020, -0.15), (0.020, 0.15), (0, 0.15)], SCHWARZ, seg=12, axis="x", center=(-0.30, 0.150, -0.06))
            p.box("papier", (-0.30, 0.20, -0.076), (0.19, 0.12, 0.002), "#f4efe0", n=0, turn=rot(0, -14))
            for a in range(8):
                for b in range(3):
                    p.lathe("plastik", [(0.004, 0), (0.004, 0.008), (0.009, 0.009), (0.009, 0.013), (0, 0.013)], "#f0e8d8", seg=6, center=(-0.40 + a * 0.028, 0.066 - b * 0.0, 0.03 + b * 0.026))
            for q in range(3):
                teller(p, -0.06 + q * 0.13, 0, -0.08, 0.105, color=["#e8dcc8", "#c8d8e0", "#e0c8c0"][q], stehend=True)
                becher(p, -0.05 + q * 0.12, 0, 0.06, ["#a8402f", "#e8dcc8", "#3f6f86"][q])
            p.lathe("messing", [(0.032, 0), (0.05, 0.06), (0.030, 0.11), (0.034, 0.115), (0.010, 0.135), (0.012, 0.15), (0, 0.155)], MESSING, seg=14, center=(0.37, 0, 0))
            p.tube("messing", smooth([(0.37 + 0.044, 0.05, 0), (0.45, 0.07, 0), (0.455, 0.105, 0)], 3), 0.007, MESSING, sides=6)
        else:
            p.b("altleder", -0.33, 0, 0, 0.22, 0.13, 0.13, "#4a2c1a", bevel=0.012)                                 # alte Kamera in Tasche
            p.lathe("chrom", [(0.045, 0.0), (0.045, 0.03), (0.036, 0.035), (0, 0.032)], CHROM, seg=16, axis="z", center=(-0.33, 0.065, 0.062))
            radio(p, -0.05, 0, -0.03, 2)
            for q in range(3):
                p.lathe("chrom", [(0.03, 0), (0.008, 0.01), (0.007, 0.05), (0.030, 0.07), (0.034, 0.12), (0.031, 0.12), (0.026, 0.075), (0, 0.06)], "#d0d4d6", seg=12, center=(0.16 + q * 0.075, 0, 0.05))
            p.b("nussbaum", 0.24, 0, -0.08, 0.30, 0.10, 0.12, "#7a4a28", bevel=0.006)
            p.b("messing", 0.24, 0.04, -0.0185, 0.03, 0.035, 0.004, MESSING, bevel=0.001)
            p.lathe("keramik", [(0.035, 0), (0.03, 0.02), (0.045, 0.09), (0.03, 0.16), (0.018, 0.17), (0.022, 0.20), (0.014, 0.20)], "#7a2a2a", seg=14, center=(0.42, 0, 0.02))
        out.append(p)
    p = wand("silberreihe", worn=0.3)                                                                                # Kerzenleuchter, Kannen, Besteck fürs Pfandhaus
    for q in range(3):
        x = -0.40 + q * 0.40
        p.lathe("chrom", [(0.05, 0), (0.05, 0.01), (0.012, 0.03), (0.010, 0.17), (0, 0.18)], "#d0d4d6", seg=14, center=(x, 0, -0.05))
        p.tube("chrom", smooth([(x - 0.075, 0.20, -0.05), (x - 0.06, 0.15, -0.05), (x, 0.13, -0.05), (x + 0.06, 0.15, -0.05), (x + 0.075, 0.20, -0.05)], 3), 0.005, "#d0d4d6", sides=5)
        for s in (-1, 0, 1):
            p.lathe("chrom", [(0.006, 0.172), (0.018, 0.185), (0.016, 0.205), (0, 0.20)], "#d0d4d6", seg=10, center=(x + s * 0.075, 0, -0.05))
    for q in range(2):
        x = -0.2 + q * 0.40
        p.lathe("chrom", [(0.04, 0), (0.062, 0.05), (0.05, 0.12), (0.032, 0.16), (0.036, 0.165), (0.01, 0.185), (0, 0.19)], "#d0d4d6", seg=16, center=(x, 0, 0.0), crease=60)
        p.tube("chrom", smooth([(x + 0.045, 0.13, 0), (x + 0.10, 0.12, 0), (x + 0.057, 0.045, 0)], 4), 0.006, SCHWARZ, sides=6)
        p.tube("chrom", [(x - 0.05, 0.06, 0), (x - 0.10, 0.145, 0)], [0.014, 0.007], "#d0d4d6", sides=7)
    out.append(p)
    for i in range(2):                                                                                                    # Geschenke: Becher, Kerzen, Karten, Schachteln
        p = wand("geschenkreihe_%d" % i)
        if i == 0:
            for q in range(4):
                c = ["#c23a4a", "#2f6a7a", "#e0a02a", "#7a4a8a"][q]
                h = [0.10, 0.14, 0.08, 0.12][q]
                x = -0.39 + q * 0.13
                p.b("papier", x, 0, 0, 0.115, h, 0.115, c, bevel=0.003)
                p.b("stoff_fein", x, 0.0005, 0, 0.018, h + 0.001, 0.117, "#f4e8c8", n=0)
                p.b("stoff_fein", x, 0.0005, 0, 0.117, h + 0.001, 0.018, "#f4e8c8", n=0)
                for s in (-1, 1):
                    p.blob("stoff_fein", (x + s * 0.022, h + 0.010, 0), (0.026, 0.013, 0.012), "#f4e8c8", seg=8, rings=4, turn=rot(0, 0, s * 18))
            for q in range(3):
                becher(p, 0.17 + q * 0.105, 0, 0.05, ["#e8e2d2", "#c23a2e", "#3f8a8a"][q])
                kerze(p, 0.17 + q * 0.105, 0, -0.06, 0.035, 0.10 + 0.03 * (q % 2), ["#d8a03a", "#e8dcc8", "#a83a4a"][q])
        else:
            for q in range(5):
                alt = lage(p, (-0.37 + q * 0.125, 0.082, -0.03), rot(0, -12))
                p.b("papier", 0, -0.082, 0, 0.115, 0.165, 0.003, "#ffffff", n=0)
                p.label("gruss%d" % q, (0, 0, 0.0021), (0.113, 0.162))
                p.place(*alt)
            p.lathe("glas", [(0.075, 0.02), (0.085, 0.07), (0.055, 0.13), (0, 0.145)], "#d8ecf4", seg=16, center=(0.33, 0, 0))
            p.lathe("lack", [(0.080, 0), (0.080, 0.022), (0.07, 0.028), (0, 0.028)], "#8a2f2a", seg=18, center=(0.33, 0, 0))
            p.b("lack", 0.33, 0.026, 0, 0.05, 0.045, 0.04, "#e8c25a", bevel=0.003)
            p.box("lack", (0.33, 0.082, 0), (0.040, 0.040, 0.045), "#a03028", bevel=0.002, turn=rot(0, 0, 45))
        out.append(p)
    for i in range(2):                                                                                                         # Wolle im Fach, 0,93 × 0,24
        p = wand("garnreihe_%d" % i)
        pal = [["#c23a4a", "#e06a2a", "#e8b53a", "#7a9a4a", "#2f7a7a", "#2f4a8a", "#7a4a8a"], ["#e8e0d0", "#c8b8a0", "#8a7a6a", "#5a6a7a", "#3a3a44", "#a8b8b0", "#d8a8a0"]][i]
        for q in range(7):
            x = -0.39 + q * 0.13
            for y in range(2):
                for z in (-0.06, 0.065):
                    p.lathe("strick", [(0.012, -0.055), (0.052, -0.050), (0.060, -0.02), (0.060, 0.02), (0.052, 0.050), (0.012, 0.055)], pal[q], seg=12, axis="z", center=(x, 0.059 + y * 0.114, z), crease=80)
                p.lathe("papier", [(0.0605, -0.018), (0.0605, 0.018)], "#f4efe2", seg=12, axis="z", center=(x, 0.059 + y * 0.114, 0.065))
        out.append(p)
    p = wand("stoffballen")                                                                                                          # Ballen stehen im Fach, 0,93 × 0,36
    for q in range(9):
        c = ["#c23a4a", "#e8d8b8", "#2f4a8a", "#7a9a4a", "#e0a02a", "#5a3a5a", "#d8a8a0", "#2f7a7a", "#8a5a3a"][q]
        h = [0.36, 0.34, 0.37, 0.33, 0.36, 0.35, 0.37, 0.34, 0.36][q]
        p.b("stoff", -0.41 + q * 0.103, 0, 0, 0.092, h, 0.20, c, bevel=0.030, n=3)
        p.b("karton", -0.41 + q * 0.103, h - 0.002, 0, 0.030, 0.012, 0.13, "#c79a68", n=0)
    out.append(p)
    p = wand("knopfglaeser")
    r = seed("knoepfe")
    for q in range(7):
        x = -0.39 + q * 0.13
        c = BUNT[(q * 3) % 10]
        p.lathe("plastik", [(0, 0.004), (0.046, 0.004), (0.046, 0.115), (0.03, 0.125), (0, 0.127)], c, seg=14, center=(x, 0, 0))
        p.lathe("glas", [(0.050, 0), (0.052, 0.006), (0.052, 0.145), (0.044, 0.158)], "#e4eef0", seg=14, center=(x, 0, 0))
        p.lathe("nussbaum", [(0.046, 0.152), (0.050, 0.156), (0.050, 0.176), (0, 0.178)], EICHE, seg=14, center=(x, 0, 0))
        for k in range(10):
            a = k * 0.63
            p.lathe("plastik", [(0, -0.002), (0.010, -0.002), (0.010, 0.002), (0, 0.003)], mix(c, "#ffffff", 0.3 + 0.3 * (k % 2)), seg=7, axis="z", center=(x + 0.034 * math.sin(a - 3.1), 0.02 + k * 0.0095, 0.034 + 0.008 * (k % 2)))
    out.append(p)
    p = wand("farbtuben")                                                                                                                # Künstlerfarben in Fächern
    for a in range(2):
        for q in range(15):
            x = -0.434 + q * 0.062
            c = ["#c8302a", "#e06a2a", "#e8b53a", "#b8c23a", "#3a9a4a", "#2a9a9a", "#2a6ab0", "#3a3a9a", "#7a3a9a", "#b03a7a", "#7a4a2a", "#1c1c20", "#f0ece0", "#c8a070", "#8a8a8a"][(q + a * 4) % 15]
            z = 0.07 - a * 0.11
            p.b("alu", x, a * 0.05, z, 0.042, 0.12, 0.026, "#d8dadc", bevel=0.010)
            p.b("papier", x, a * 0.05 + 0.025, z, 0.0425, 0.06, 0.0265, c, bevel=0.010)
            p.lathe("plastik", [(0.012, 0), (0.012, 0.018), (0, 0.019)], c, seg=8, center=(x, a * 0.05 + 0.117, z))
    p.b("lackholz", 0, 0, -0.04, 0.92, 0.050, 0.10, WEISS, bevel=0.003)
    out.append(p)
    p = wand("pinselreihe")
    r = seed("pinsel")
    for q in range(6):
        x = -0.38 + q * 0.152
        p.lathe("keramik" if q % 2 else "alu", [(0.045, 0), (0.05, 0.005), (0.052, 0.12), (0.046, 0.12), (0.044, 0.02), (0, 0.02)], [WEISS, "#2f6a7a", "#c8a070"][q % 3], seg=14, center=(x, 0, 0))
        for k in range(8):
            a, b = k * 0.785, 0.030
            x0, z0 = x + b * 0.5 * math.sin(a), b * 0.5 * math.cos(a)
            x1, z1, h = x + b * 1.4 * math.sin(a), b * 1.4 * math.cos(a), 0.20 + 0.05 * float(r.random())
            c = BUNT[(k + q) % 10]
            if q % 3 == 2:
                p.tube("lack", [(x0, 0.021, z0), (x1, h, z1)], 0.0045, c, sides=5)
            else:
                p.tube("lack", [(x0, 0.021, z0), (x1, h, z1)], [0.003, 0.005], c, sides=5)
                p.tube("chrom", [(x1, h - 0.004, z1), (x + b * 1.55 * math.sin(a), h + 0.022, b * 1.55 * math.cos(a))], 0.0055, CHROM, sides=5)
                p.tube("stoff_fein", [(x + b * 1.54 * math.sin(a), h + 0.020, b * 1.54 * math.cos(a)), (x + b * 1.7 * math.sin(a), h + 0.052, b * 1.7 * math.cos(a))], [0.006, 0.002], "#4a2c1a", sides=5)
    out.append(p)
    p = wand("heftreihe")                                                                                                                        # Hefte, Blöcke, Karten stehen, 0,93 m
    for q in range(8):
        for z in range(3):
            alt = lage(p, (-0.405 + q * 0.116, 0.074, 0.07 - z * 0.06), rot(0, -10))
            p.b("papier", 0, -0.075, 0, 0.105, 0.148, 0.012, ["#2a4a7a", "#d8553a", "#3a7a5a", "#e8c24a", "#7a3a6a", "#f0ece0"][(q + z) % 6], n=0)
            if z == 0:
                p.label("heft%d" % (q % 6), (0, -0.001, 0.0066), (0.103, 0.146))
            p.place(*alt)
        p.b("plastik", -0.405 + q * 0.116, 0, 0.0, 0.112, 0.006, 0.24, "#d8dcde", n=0)
    out.append(p)
    p = wand("kissenreihe")
    for q in range(4):
        c = ["#c8a05a", "#5a7a72", "#a8503a", "#d8c8b0"][q]
        p.box("stoff", (-0.34 + q * 0.225, 0.1575 if q % 2 else 0.1625, 0.0), (0.33, 0.31, 0.11), c, bevel=0.054, n=3, turn=rot(0, -8, 0) @ rot(0, 0, 3 * (q % 2)) @ rot(34))
    out.append(p)
    return out


def moebel():
    out = []
    for i in range(2):                                                                                                                               # Kommode 1,0 × 0,85 × 0,45
        p = R("kommode_%d" % i, worn=[0.6, 1.0][i], grime=[0.05, 0.12][i])
        m, c = [("lack", "#8aa098"), ("nussbaum", "#6a4326")][i]
        p.tint = True
        p.b(m, 0, 0.10, 0.22, 0.96, 0.70, 0.42, c, bevel=0.006)
        p.b(m, 0, 0.80, 0.225, 1.02, 0.035, 0.47, mix(c, "#ffffff", 0.08), bevel=0.012, n=2)
        for r in range(3):
            for s in ((-1, 1) if r == 2 else (0,)):
                w = 0.45 if s else 0.92
                p.b(m, s * 0.235, 0.125 + r * 0.225, 0.434, w, 0.21, 0.014, mix(c, "#ffffff", 0.05), bevel=0.006)
        p.tint = False
        for r in range(3):
            for x in ((-0.235, 0.235) if r == 2 else (-0.26, 0.26)):
                p.lathe("messing", [(0.006, 0), (0.008, 0.008), (0.018, 0.014), (0.014, 0.026), (0, 0.028)], MESSING, seg=10, axis="z", center=(x, 0.23 + r * 0.225, 0.440))
        for sx in (-1, 1):
            for z in (0.05, 0.40):
                p.lathe("nussbaum", [(0.012, 0), (0.024, 0.06), (0.028, 0.10), (0, 0.101)], c if i else NUSS, seg=8, center=(sx * 0.42, 0, z))
        p.solid((0, 0.42, 0.22), (1.02, 0.84, 0.46))
        out.append(p)
    p = R("vitrine_alt", worn=0.7, grime=0.08)                                                                                                       # Glasschrank mit Porzellan, 0,9 × 1,95 × 0,42
    c = "#5e3a20"
    p.b("nussbaum", 0, 0, 0.20, 0.90, 0.70, 0.40, c, bevel=0.006)
    for s in (-1, 1):
        p.b("nussbaum", s * 0.215, 0.10, 0.403, 0.40, 0.54, 0.014, mix(c, "#ffffff", 0.06), bevel=0.008)
        p.lathe("messing", [(0.008, 0), (0.014, 0.014), (0, 0.018)], MESSING, seg=8, axis="z", center=(s * 0.04, 0.40, 0.409))
        p.b("nussbaum", s * 0.435, 0.70, 0.18, 0.03, 1.15, 0.34, c, bevel=0.004)
    p.b("nussbaum", 0, 0.70, 0.008, 0.88, 1.15, 0.014, mix(c, "#000000", 0.3), n=0)
    p.b("nussbaum", 0, 0.695, 0.205, 0.94, 0.03, 0.43, c, bevel=0.010)
    p.b("nussbaum", 0, 1.84, 0.19, 0.94, 0.06, 0.40, c, bevel=0.014, n=2)
    p.b("nussbaum", 0, 0.72, 0.343, 0.03, 1.13, 0.022, c, bevel=0.004)
    for s in (-1, 1):
        glas(p, (s * 0.218, 1.285, 0.343), (0.41, 1.13, 0.004), 0.12)
    glanz(p, "#ffe8c0", (0, 1.836, 0.20), (0.70, 0.010, 0.04), 1.5)
    for k, y in enumerate((0.725, 1.10, 1.46)):
        if k:
            p.b("nussbaum", 0, y - 0.018, 0.17, 0.84, 0.018, 0.30, c, n=0)
        for q in range(3):
            teller(p, -0.27 + q * 0.27, y, 0.06, 0.105, color=["#e8e4d8", "#c8d8e4", "#e8d0c8"][(q + k) % 3], stehend=True)
            becher(p, -0.30 + q * 0.27, y, 0.21, ["#e8e4d8", "#a8402f", "#3f6f86"][(q + k) % 3], r=0.036, h=0.065)
    p.solid((0, 0.96, 0.20), (0.94, 1.92, 0.42))
    out.append(p)
    p = R("schneiderpuppe", worn=0.5, grime=0.05)
    from shopretail_mode import koerper, loft
    p.tint = True
    loft(p, "stoff", koerper([(0.80, 0.15, 0.11, 0), (0.88, 0.175, 0.125, 0), (0.98, 0.165, 0.115, 0), (1.10, 0.125, 0.095, 0), (1.25, 0.155, 0.12, 0), (1.36, 0.165, 0.115, 0), (1.44, 0.14, 0.085, 0), (1.48, 0.06, 0.055, 0), (1.54, 0.05, 0.05, 0)]), "#d8c8b0", (True, True))
    p.tint = False
    p.lathe("nussbaum", [(0.05, 1.535), (0.052, 1.55), (0.02, 1.565), (0.022, 1.59), (0, 1.60)], NUSS, seg=12)
    p.tube("nussbaum", [(0, 0.20, 0), (0, 0.82, 0)], 0.018, NUSS, sides=8)
    for a in (90, 210, 330):
        p.tube("nussbaum", smooth([(0, 0.24, 0), (0.14 * math.cos(math.radians(a)), 0.16, 0.14 * math.sin(math.radians(a))), (0.24 * math.cos(math.radians(a)), 0.014, 0.24 * math.sin(math.radians(a)))], 3), 0.014, NUSS, sides=6)
    p.tube("stoff_fein", [(-0.055, 1.46, 0.05), (-0.075, 1.32, 0.122), (-0.07, 1.10, 0.112)], 0.007, "#e8c23a", sides=4, flat=0.4)
    p.solid((0, 0.8, 0), (0.36, 1.6, 0.30))
    out.append(p)
    p = wand("naehmaschine", worn=0.6)                                                                                                                   # 0,42 × 0,32 × 0,2
    p.b("nussbaum", 0, 0, 0, 0.44, 0.045, 0.21, NUSS, bevel=0.006)
    p.b("eisen", 0.14, 0.04, 0, 0.09, 0.22, 0.10, "#17191c", bevel=0.025, n=3)
    p.b("eisen", -0.01, 0.20, 0, 0.33, 0.07, 0.075, "#17191c", bevel=0.025, n=3)
    p.b("eisen", -0.14, 0.13, 0, 0.055, 0.12, 0.065, "#17191c", bevel=0.018, n=2)
    p.tube("chrom", [(-0.14, 0.14, 0.01), (-0.14, 0.05, 0.01)], 0.004, CHROM, sides=5)
    p.b("chrom", -0.14, 0.044, 0.01, 0.03, 0.006, 0.05, CHROM, n=0)
    p.lathe("chrom", [(0.02, -0.010), (0.062, -0.010), (0.062, 0.010), (0.02, 0.010)], CHROM, seg=18, axis="x", center=(0.196, 0.20, 0))
    p.b("messing", 0.0, 0.22, 0.0378, 0.17, 0.018, 0.001, MESSING, n=0)
    p.lathe("stoff_fein", [(0.016, 0.268), (0.016, 0.31), (0, 0.31)], "#c23a2e", seg=10, center=(0.05, 0, 0))
    out.append(p)
    p = R("staffelei", worn=0.8, grime=0.10, ao=0.15)                                                                                                        # mit Bild, nach +z
    alt = lage(p, (0, 0, 0.0), rot(0, -9))
    for s in (-1, 1):
        p.tube("eiche", [(s * 0.30, 0.03, 0.10), (s * 0.05, 1.72, 0.10)], 0.017, EICHE, sides=6)
    p.b("eiche", 0, 0.62, 0.125, 0.62, 0.03, 0.07, EICHE, bevel=0.004)
    p.b("eiche", 0, 1.10, 0.10, 0.36, 0.05, 0.02, EICHE, bevel=0.003)
    p.box("papier", (0, 0.925, 0.13), (0.78, 0.56, 0.022), "#efe8da", n=0)
    p.label("gemaelde2", (0, 0.925, 0.1416), (0.775, 0.555))
    p.place(*alt)
    p.tube("eiche", [(0, 1.62, -0.165), (0, 0.004, -0.42)], 0.015, EICHE, sides=6)
    p.tube("eiche", [(-0.075, 1.6, -0.157), (0.075, 1.6, -0.157)], 0.012, EICHE, sides=5)
    p.solid((0, 0.8, -0.06), (0.7, 1.6, 0.5))
    out.append(p)
    p = R("leinwandstapel", worn=0.4, grime=0.05, ao=0.2)                                                                                                         # lehnt an der Wand, 0,9 × 0,9 × 0,3
    for k in range(5):
        w, h = [0.80, 0.62, 0.70, 0.50, 0.42][k], [0.92, 0.78, 0.60, 0.56, 0.40][k]
        alt = lage(p, (-0.04 + 0.05 * k * (-1) ** k, 0.004, 0.10 + k * 0.034), rot(0, -7 - k))
        p.b("papier", 0, 0, 0, w, h, 0.022, "#f2ece0", n=0)
        p.b("eiche", 0, 0.002, -0.006, w - 0.004, h - 0.006, 0.020, EICHE, n=0)
        if k == 4:
            p.label("gemaelde6", (0, h / 2, 0.0116), (w - 0.004, h - 0.004))
        p.place(*alt)
    p.solid((0, 0.42, 0.12), (0.8, 0.84, 0.22))
    out.append(p)
    p = R("papierrollen", worn=0.5, grime=0.05)                                                                                                                      # Geschenkpapier im Ständer, 0,55 × 1,0 × 0,4 um die Mitte
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.b("eiche", sx * 0.25, 0, sz * 0.17, 0.03, 0.62, 0.03, EICHE, bevel=0.003)
    for y in (0.06, 0.58):
        for z in (-0.17, 0.17):
            p.b("eiche", 0, y, z, 0.50, 0.035, 0.018, EICHE, bevel=0.003)
        for x in (-0.25, 0.25):
            p.b("eiche", x, y, 0, 0.018, 0.035, 0.34, EICHE, bevel=0.003)
    p.b("eiche", 0, 0.05, 0, 0.49, 0.015, 0.33, EICHE, n=0)
    r = seed("rollen")
    for k in range(15):
        x, z = -0.19 + (k % 5) * 0.095, -0.10 + (k // 5) * 0.10
        x1, z1 = x + float(r.uniform(-0.03, 0.03)), z + float(r.uniform(-0.02, 0.02))
        p.tube("papier", [(x, 0.063, z), (x1, 0.86 + 0.12 * float(r.random()), z1)], 0.026, BUNT[(k * 3 + 1) % 10] if k % 3 else mix(BUNT[k % 10], "#ffffff", 0.5), sides=9)
    p.solid((0, 0.45, 0), (0.55, 0.9, 0.4))
    out.append(p)
    p = R("bilderstapel", worn=0.7, grime=0.08, ao=0.2)                                                                                                                   # Rahmen lehnen an der Wand, 1,0 × 0,8 × 0,3
    for k, (x, w, h, c, m) in enumerate(((-0.15, 0.70, 0.78, MESSING, "messing"), (0.18, 0.62, 0.60, NUSS, "nussbaum"), (-0.20, 0.52, 0.46, SCHWARZ, "lack"))):
        alt = lage(p, (x, h / 2 * 0.985, 0.10 + k * 0.05), rot(0, -10))
        rahmen(p, w, h, t=0.05, d=0.03, color=c, mat=m, cell="gemaelde%d" % [5, 0, 7][k], bevel=0.010)
        p.place(*alt)
    p.solid((0, 0.38, 0.13), (0.95, 0.76, 0.2))
    out.append(p)
    for i in range(8):                                                                                                                                                     # Gemälde im Rahmen
        p = wand("gemaelde_%d" % i, worn=0.5)
        w = [0.95, 0.70, 0.80, 1.05, 0.62, 0.72, 0.66, 0.58][i]
        rahmen(p, w, w * 0.714 + 0.03, t=[0.06, 0.03, 0.05, 0.065, 0.03, 0.055, 0.018, 0.045][i], d=0.032, color=[MESSING, WEISS, NUSS, MESSING, SCHWARZ, "#7a5a2a", SCHWARZ, MESSING][i], mat=["messing", "lack", "nussbaum", "messing", "lack", "nussbaum", "lack", "messing"][i], cell="gemaelde%d" % i, bevel=0.012 if i % 3 == 0 else 0.005)
        out.append(p)
    p = wand("tischlampe", worn=0.4)
    p.tint = True
    p.lathe("keramik", [(0.05, 0), (0.075, 0.05), (0.06, 0.13), (0.022, 0.18), (0.015, 0.20), (0, 0.20)], "#3f7a7a", seg=18, crease=60)
    p.tint = False
    p.tube("messing", [(0, 0.195, 0), (0, 0.33, 0)], 0.006, MESSING, sides=6)
    p.glow = 0.7
    p.lathe("stoff_fein", [(0.135, 0.24), (0.085, 0.42), (0.083, 0.42), (0.133, 0.24)], "#f2dcae", seg=20)
    p.glow = 0.0
    p.b("messing", 0, 0.328, 0, 0.21, 0.004, 0.008, MESSING, n=0)
    out.append(p)
    p = wand("schmuckkaestchen")
    p.b("nussbaum", 0, 0, 0, 0.24, 0.10, 0.16, "#6a3a20", bevel=0.006)
    p.box("nussbaum", (0, 0.165, -0.085), (0.24, 0.15, 0.018), "#6a3a20", bevel=0.004, turn=rot(0, -12))
    p.b("stoff_fein", 0, 0.099, 0, 0.215, 0.003, 0.135, "#7a1f2a", n=0)
    for q in range(4):
        ring(p, "messing", (-0.07 + q * 0.045, 0.104, 0.02 * (-1) ** q), 0.013, 0.0024, MESSING, seg=10, sides=4)
    out.append(p)
    return out


BUILD = [instrumente, kisten, regalware, moebel]
