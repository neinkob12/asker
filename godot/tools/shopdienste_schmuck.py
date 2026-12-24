"""Schmuck und Uhren (Auftrag 67): Glastheke, Standvitrine, Wandvitrine, Büsten, Ringe, Uhren, Goldschmiedetisch."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, glanz, glas, lage, mix, rahmen, ring, rot, seed, wand
from shopretail_kit import R

SAMT = "#23304a"
STEINE = ["#d8f0ff", "#c02a3a", "#2a5ac0", "#2a9a5a", "#e8c25a", "#f4f0ea"]


def bueste(p, x, y, z, s=1.0, samt=SAMT, stein="#c02a3a", metall=MESSING):
    """Samtbüste mit Kette, Rückseite bei z."""
    alt = lage(p, (x, y, z))
    from shapely.geometry import Polygon
    um = [(-0.085, 0), (0.085, 0), (0.095, 0.05), (0.088, 0.10), (0.045, 0.135), (0.036, 0.185), (-0.036, 0.185), (-0.045, 0.135), (-0.088, 0.10), (-0.095, 0.05)]
    p.tint = True
    p.plate("stoff_fein", Polygon([(a * s, b * s) for a, b in um]).buffer(0.004 * s), 0.0, 0.035 * s, samt, bevel=0.012 * s)
    p.tint = False
    pts = [((-0.046 + 0.092 * t) * s, (0.130 - 0.085 * math.sin(math.pi * t)) * s, 0.0365 * s) for t in [k / 8 for k in range(9)]]
    p.tube("messing" if metall == MESSING else "chrom", pts, 0.0026 * s, metall, sides=3)
    p.blob("chrom", (0, 0.034 * s, 0.040 * s), (0.012 * s, 0.015 * s, 0.008 * s), stein, seg=6, rings=4)
    p.place(*alt)


def ringe(p, x, y, z, w, n, k0=0, samt=SAMT):
    """Samtrolle mit n Ringen."""
    p.tint = True
    p.b("stoff_fein", x, y, z, w, 0.026, 0.05, samt, bevel=0.012, n=2)
    p.tint = False
    for i in range(n):
        xx = x - w / 2 + w * (i + 0.5) / n
        gold = (i + k0) % 3
        ring(p, "messing" if gold else "chrom", (xx, y + 0.030, z), 0.0095, 0.0018, MESSING if gold else CHROM, axis="x", seg=8, sides=3)
        p.blob("chrom", (xx, y + 0.0415, z), (0.0046, 0.0036, 0.0046), STEINE[(i * 2 + k0) % 6], seg=4, rings=3)


def uhr(p, x, y, z, k, stehend=True):
    """Armbanduhr um ein Kissen."""
    c = ["#5a3018", SCHWARZ, "#8a8e92", "#2a3a5a", "#7a2a2a", MESSING][k % 6]
    p.b("stoff_fein", x, y, z, 0.045, 0.05, 0.045, "#e8e2d6", bevel=0.012)
    p.b("leder" if k % 6 not in (2, 5) else "chrom", x, y + 0.001, z, 0.020, 0.052, 0.050, c, bevel=0.010)
    alt = lage(p, (x, y + 0.034, z + 0.0235), rot(0, -30))
    p.lathe("messing" if k % 2 else "chrom", [(0.0, -0.004), (0.017, -0.004), (0.0185, 0.002), (0.016, 0.006), (0, 0.006)], MESSING if k % 2 else CHROM, seg=10, axis="z")
    p.round_label("zifferblatt%d" % (k % 4), 0.0152, 0.0068, seg=10, part=0.96)
    p.place(*alt)


def auslagen():
    out = []
    for i in range(3):                                                         # 0,9 m für Regal, Fenster, Theke
        p = wand("schmuckreihe_%d" % i)
        p.tint = True
        p.b("stoff_fein", 0, 0, 0, 0.92, 0.012, 0.24, SAMT, bevel=0.004)
        p.tint = False
        if i == 0:
            for q in range(4):
                bueste(p, -0.33 + q * 0.22, 0.010, -0.10, 0.92, stein=STEINE[q], metall=MESSING if q % 2 else CHROM)
            for q in range(3):
                ringe(p, -0.3 + q * 0.3, 0.010, 0.07, 0.24, 6, q)
        elif i == 1:
            for z in (-0.08, -0.01, 0.06):
                for s in (-1, 1):
                    ringe(p, s * 0.23, 0.010, z, 0.40, 9, int(z * 100) % 5)
        else:
            for q in range(9):
                uhr(p, -0.40 + q * 0.10, 0.010, 0.05, q)
                uhr(p, -0.40 + q * 0.10, 0.010, -0.05, q + 3)
        out.append(p)
    for i in range(3):
        p = wand("schmuckbueste_%d" % i)
        bueste(p, 0, 0, -0.03, 1.5, stein=STEINE[i * 2 % 6], metall=[MESSING, CHROM, MESSING][i])
        p.b("stoff_fein", 0, 0, 0.0, 0.26, 0.010, 0.12, "#e6e0d4", bevel=0.004)
        out.append(p)
    p = wand("armreifstaender")
    p.lathe("nussbaum", [(0.07, 0), (0.07, 0.012), (0.05, 0.018), (0.012, 0.024), (0.012, 0.21), (0, 0.212)], NUSS, seg=20)
    p.tint = True
    p.lathe("stoff_fein", [(0, -0.13), (0.026, -0.13), (0.028, -0.12), (0.028, 0.12), (0.026, 0.13), (0, 0.13)], SAMT, seg=14, axis="x", center=(0, 0.21, 0))
    p.tint = False
    for q in range(9):
        ring(p, "messing" if q % 3 else "chrom", (-0.112 + q * 0.028, 0.203, 0), 0.034, 0.0035, MESSING if q % 3 else CHROM, axis="x", seg=16, sides=5)
    out.append(p)
    return out


def vitrinen():
    out = []
    p = R("schmuckvitrine", worn=0.3, grime=0.04)                               # Glastheke 1,0 × 0,95 × 0,62, passt in die Thekenreihe
    p.b("matt", 0, 0, 0, 0.98, 0.08, 0.56, "#1c1b1a", bevel=0)
    p.tint = True
    p.b("lack", 0, 0.08, 0, 1.0, 0.44, 0.62, "#e8e4da", bevel=0.004)
    p.tint = False
    for x in (-0.25, 0.25):
        p.b("lack", x, 0.115, 0.310, 0.46, 0.37, 0.008, "#d8d2c4", bevel=0.004)
        p.b("messing", x, 0.44, 0.316, 0.10, 0.010, 0.010, MESSING, bevel=0.003)
    p.b("messing", 0, 0.52, 0, 1.0, 0.014, 0.62, MESSING, bevel=0.003)
    p.tint = True
    p.b("stoff_fein", 0, 0.532, 0, 0.97, 0.012, 0.59, SAMT, bevel=0.003)
    p.tint = False
    for q in range(3):
        bueste(p, -0.31 + q * 0.31, 0.543, -0.16, 1.0, stein=STEINE[q + 1], metall=[MESSING, CHROM, MESSING][q])
        ringe(p, -0.31 + q * 0.31, 0.543, 0.02, 0.27, 7, q)
        ringe(p, -0.31 + q * 0.31, 0.543, 0.10, 0.27, 7, q + 2)
    for q in range(8):
        uhr(p, -0.40 + q * 0.114, 0.543, 0.20, q)
    for sx in (-1, 1):
        for z in (-0.303, 0.303):
            p.b("messing", sx * 0.493, 0.53, z, 0.012, 0.40, 0.012, MESSING, bevel=0.002)
    glas(p, (0, 0.735, 0.304), (0.976, 0.40, 0.006), 0.12)
    for z in (-0.304, 0.304):
        p.b("messing", 0, 0.925, z, 1.0, 0.014, 0.012, MESSING, bevel=0.002)
    for sx in (-1, 1):
        p.b("messing", sx * 0.494, 0.925, 0, 0.012, 0.014, 0.60, MESSING, bevel=0.002)
    glas(p, (0, 0.936, 0), (0.99, 0.008, 0.61), 0.16)
    glanz(p, "#fff2d8", (0, 0.923, 0.295), (0.985, 0.006, 0.016), 1.6)
    p.solid((0, 0.47, 0), (1.0, 0.94, 0.62))
    out.append(p)

    p = R("schmucksaeule", worn=0.25, grime=0.03)                               # Standvitrine 0,5 × 1,95 × 0,42, Rückseite z = 0
    p.tint = True
    p.b("lack", 0, 0, 0.21, 0.50, 0.55, 0.42, "#e8e4da", bevel=0.005)
    p.b("lack", 0, 1.86, 0.21, 0.50, 0.09, 0.42, "#e8e4da", bevel=0.005)
    p.b("lack", 0, 0.55, 0.008, 0.48, 1.32, 0.016, "#e8e4da", n=0)
    p.tint = False
    p.b("messing", 0, 0.50, 0.418, 0.10, 0.012, 0.012, MESSING, bevel=0.003)
    for sx in (-1, 1):
        for z in (0.012, 0.408):
            p.b("messing", sx * 0.241, 0.545, z, 0.014, 1.33, 0.014, MESSING, bevel=0.002)
    glanz(p, "#fff0d0", (0, 1.856, 0.21), (0.40, 0.010, 0.30), 1.7)
    p.b("lack", 0, 0.545, 0.21, 0.48, 0.01, 0.40, "#d8d2c4", n=0)
    for i, y in enumerate((0.55, 0.90, 1.22, 1.54)):
        if i:
            glas(p, (0, y, 0.21), (0.476, 0.008, 0.40), 0.35)
        p.tint = True
        p.b("stoff_fein", 0, y + 0.003, 0.21, 0.40, 0.012, 0.32, SAMT, bevel=0.003)
        p.tint = False
        if i % 2 == 0:
            for q in range(2):
                bueste(p, -0.10 + q * 0.2, y + 0.012, 0.10, 0.95, stein=STEINE[(i + q) % 6], metall=MESSING if q else CHROM)
            ringe(p, 0, y + 0.012, 0.31, 0.34, 8, i)
        else:
            for q in range(4):
                uhr(p, -0.14 + q * 0.093, y + 0.012, 0.28, q + i)
            ringe(p, 0, y + 0.012, 0.18, 0.34, 8, i)
    glas(p, (0, 1.205, 0.410), (0.476, 1.31, 0.005), 0.10)
    for sx in (-1, 1):
        glas(p, (sx * 0.243, 1.205, 0.21), (0.005, 1.31, 0.39), 0.10)
    p.solid((0, 0.975, 0.21), (0.5, 1.95, 0.42))
    out.append(p)

    p = wand("schmuckwand", ao=0.12)                                             # Wandvitrine 1,0 × 0,95 × 0,16, Unterkante y = 0
    p.tint = True
    p.b("lack", 0, 0, 0.008, 1.0, 0.95, 0.016, "#e8e4da", n=0)
    for y in (0, 0.925):
        p.b("lack", 0, y, 0.08, 1.0, 0.025, 0.16, "#e8e4da", bevel=0.004)
    for s in (-1, 1):
        p.b("lack", s * 0.4875, 0.02, 0.08, 0.025, 0.91, 0.16, "#e8e4da", bevel=0.004)
    p.tint = False
    p.tint = True
    p.b("stoff_fein", 0, 0.024, 0.018, 0.952, 0.903, 0.010, SAMT, n=0)
    p.tint = False
    glanz(p, "#fff0d0", (0, 0.921, 0.12), (0.90, 0.010, 0.02), 1.6)
    for q in range(4):
        bueste(p, -0.345 + q * 0.23, 0.66, 0.022, 1.05, stein=STEINE[q + 1], metall=MESSING if q % 2 else CHROM)
    glas(p, (0, 0.655, 0.085), (0.95, 0.007, 0.13), 0.35)
    glas(p, (0, 0.36, 0.085), (0.95, 0.007, 0.13), 0.35)
    for q in range(7):
        uhr(p, -0.39 + q * 0.13, 0.363, 0.085, q)
    for q in range(3):
        ringe(p, -0.31 + q * 0.31, 0.024, 0.09, 0.28, 7, q)
        bueste(p, -0.31 + q * 0.31, 0.024, 0.022, 0.9, stein=STEINE[q], metall=CHROM)
    glas(p, (0, 0.475, 0.157), (0.952, 0.90, 0.004), 0.10)
    out.append(p)
    return out


def werktisch():
    from shapely.geometry import Point, box
    p = R("goldschmiedetisch", worn=0.9, grime=0.12)                             # Werkbrett mit Ausschnitt, 1,2 × 0,95 × 0,65, Rückseite z = 0, Platz davor
    um = box(-0.60, -0.65, 0.60, 0.0).difference(Point(0, -0.70).buffer(0.26, 10))
    alt = lage(p, (0, 0, 0), rot(0, -90))
    p.plate("altholz", um, 0.88, 0.93, "#8a6238", bevel=0.006)
    p.place(*alt)
    for sx in (-1, 1):
        for z in (0.05, 0.60):
            p.b("altholz", sx * 0.55, 0, z, 0.07, 0.885, 0.07, "#6f4b2a", bevel=0.006)
        p.b("altholz", sx * 0.46, 0.55, 0.32, 0.22, 0.335, 0.56, "#7a5430", bevel=0.004)
        for k in range(4):
            p.b("altholz", sx * 0.46, 0.565 + k * 0.08, 0.602, 0.19, 0.068, 0.010, "#8f683c", bevel=0.003)
            p.lathe("messing", [(0.008, 0), (0.010, 0.012), (0, 0.016)], MESSING, seg=8, axis="z", center=(sx * 0.46, 0.60 + k * 0.08, 0.605))
    p.b("altholz", 0, 0.70, 0.05, 1.10, 0.10, 0.03, "#6f4b2a", bevel=0.004)
    p.tube("leder", [(-0.37, 0.80, 0.55), (-0.2, 0.68, 0.47), (0, 0.64, 0.44), (0.2, 0.68, 0.47), (0.37, 0.80, 0.55)], [0.02, 0.05, 0.06, 0.05, 0.02], "#7a4a28", sides=8, flat=0.35)
    p.b("altholz", 0, 0.925, 0.44, 0.07, 0.022, 0.11, "#b08a5a", bevel=0.004)      # Feilnagel
    p.b("stahl", -0.36, 0.928, 0.30, 0.10, 0.05, 0.10, STAHL, bevel=0.004)          # Amboss
    p.b("stahl", -0.36, 0.975, 0.30, 0.16, 0.03, 0.08, STAHL, bevel=0.008)
    r = seed("goldschmied")
    for k in range(10):                                                            # Zangen, Feilen im Block
        x = 0.24 + (k % 5) * 0.045
        z = 0.13 + (k // 5) * 0.06
        h = 0.10 + float(r.uniform(0, 0.06))
        p.tube("stahl", [(x, 0.95, z), (x + float(r.normal(0, 0.008)), 0.98 + h, z)], 0.004, STAHL, sides=5)
        p.lathe("nussbaum", [(0.005, 0), (0.010, 0.01), (0.011, 0.05), (0.004, 0.065), (0, 0.066)], BUNT[k % 5], seg=8, center=(x, 0.955 + h * 0.2, z))
    p.b("nussbaum", 0.33, 0.928, 0.16, 0.26, 0.04, 0.13, NUSS, bevel=0.005)
    p.lathe("lack", [(0.075, 0), (0.075, 0.012), (0.06, 0.02), (0, 0.02)], "#2f5a4a", seg=18, center=(-0.20, 0.928, 0.10))   # Lampe
    p.tube("lack", [(-0.20, 0.94, 0.10), (-0.26, 1.20, 0.08), (-0.10, 1.36, 0.22)], 0.007, "#2f5a4a", sides=7)
    p.lathe("lack", [(0.014, 0.05), (0.030, 0.045), (0.075, -0.02), (0.070, -0.02), (0.026, 0.038), (0.0, 0.04)], "#2f5a4a", seg=18, center=(-0.10, 1.33, 0.22))
    p.glow = 2.0
    p.blob("licht", (-0.10, 1.335, 0.22), (0.026, 0.032, 0.026), "#ffe6b0", seg=10, rings=6)
    p.glow = 0.0
    p.lathe("alu", [(0.035, 0), (0.035, 0.05), (0.012, 0.06), (0.010, 0.075), (0, 0.076)], CHROM, seg=14, center=(0.12, 0.928, 0.14))     # Spiritusbrenner
    for k in range(5):
        ring(p, "messing", (-0.10 + k * 0.035, 0.9316, 0.32 + 0.02 * (k % 2)), 0.010, 0.0018, MESSING, seg=10, sides=4)
    p.solid((0, 0.47, 0.32), (1.2, 0.94, 0.64))
    return p


def uhrenkram():
    out = []
    p = R("standuhr", worn=0.7, grime=0.10)
    c = "#5a3620"
    p.b("nussbaum", 0, 0, 0.14, 0.46, 0.34, 0.28, c, bevel=0.008)
    p.b("nussbaum", 0, 0.34, 0.12, 0.34, 1.12, 0.22, c, bevel=0.005)
    p.b("nussbaum", 0, 1.44, 0.14, 0.46, 0.42, 0.27, c, bevel=0.008)
    p.b("nussbaum", 0, 1.85, 0.145, 0.52, 0.05, 0.30, mix(c, "#000000", 0.15), bevel=0.012, n=2)
    p.lathe("nussbaum", [(0, -0.01), (0.16, -0.01), (0.16, 0.01), (0, 0.012)], mix(c, "#000000", 0.1), seg=20, axis="z", center=(0, 1.88, 0.2))
    p.b("matt", 0, 0.42, 0.2295, 0.22, 0.94, 0.003, "#120d0a", n=0)
    p.tube("messing", [(0, 1.34, 0.238), (0, 0.72, 0.238)], 0.004, MESSING, sides=5)
    p.lathe("messing", [(0, -0.008), (0.06, -0.006), (0.065, 0), (0.06, 0.006), (0, 0.010)], MESSING, seg=20, axis="z", center=(0, 0.68, 0.238))
    for x in (-0.055, 0.055):
        p.tube("messing", [(x, 1.35, 0.238), (x, 1.02 + x, 0.238)], 0.0015, MESSING, sides=3)
        p.lathe("messing", [(0, 0), (0.016, 0.002), (0.016, 0.13), (0, 0.132)], MESSING, seg=10, center=(x, 0.90 + x, 0.243))
    p.lathe("messing", [(0.155, 0.0), (0.165, 0.012), (0.15, 0.014)], MESSING, seg=24, axis="z", center=(0, 1.65, 0.274))
    alt = lage(p, (0, 1.65, 0))
    p.round_label("zifferblatt0", 0.155, 0.2765, seg=24, part=0.98)
    p.place(*alt)
    p.solid((0, 0.95, 0.14), (0.5, 1.9, 0.3))
    out.append(p)
    p = wand("uhrenwand")                                                        # sechs Wanduhren, 1,1 × 0,8, Unterkante y = 0
    p.b("altholz", 0, 0, 0.008, 1.12, 0.84, 0.016, "#c9b28c", bevel=0.004)
    for k, (x, y, r, c) in enumerate(((-0.38, 0.62, 0.15, "#5a3620"), (0.0, 0.64, 0.12, "#c4c8cb"), (0.36, 0.58, 0.17, "#b8954a"), (-0.32, 0.20, 0.13, "#1f2a38"), (0.02, 0.24, 0.17, "#8a5a34"), (0.40, 0.17, 0.12, "#a03028"))):
        alt = lage(p, (x, y, 0.015))
        p.lathe(["nussbaum", "chrom", "messing", "lack", "nussbaum", "lack"][k], [(0, 0), (r, 0), (r + 0.006, 0.015), (r, 0.032), (r * 0.9, 0.034), (r * 0.88, 0.024), (0, 0.024)], c, seg=24, axis="z")
        p.round_label("zifferblatt%d" % (k % 4), r * 0.89, 0.0246, seg=24, part=0.98)
        p.place(*alt)
    out.append(p)
    return out


BUILD = [auslagen, vitrinen, werktisch, uhrenkram]
