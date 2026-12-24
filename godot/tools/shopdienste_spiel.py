"""Spielwaren (Auftrag 67): Schachteln, Stofftiere, Autos, Klötze, Eisenbahntisch, Schaukelpferd, Kaufladen, Drachen. Reihen 0,93 m um die Regalmitte."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, WEISS, lage, mix, ring, rot, seed, wand
from shopretail_base import smooth
from shopretail_kit import R


def tier(p, x, y, z, s, art, c, dreh=0.0):
    """Sitzendes Stofftier, `s` = Höhe."""
    alt = lage(p, (x, y, z), rot(dreh))
    hell = mix(c, "#ffffff", 0.45)
    p.blob("stoff", (0, 0.27 * s, 0), (0.24 * s, 0.27 * s, 0.20 * s), c, seg=10, rings=7)
    p.blob("stoff", (0, 0.27 * s, 0.07 * s), (0.16 * s, 0.19 * s, 0.15 * s), hell, seg=8, rings=6)
    p.blob("stoff", (0, 0.68 * s, 0.03 * s), (0.22 * s, 0.20 * s, 0.19 * s), c, seg=12, rings=8)
    p.blob("stoff", (0, 0.62 * s, 0.17 * s), (0.10 * s, 0.075 * s, 0.09 * s), hell, seg=8, rings=5)
    p.blob("plastik", (0, 0.65 * s, 0.255 * s), (0.028 * s, 0.022 * s, 0.02 * s), "#1a1512", seg=6, rings=4)
    for q in (-1, 1):
        p.blob("plastik", (q * 0.085 * s, 0.73 * s, 0.196 * s), (0.022 * s, 0.026 * s, 0.018 * s), "#141210", seg=6, rings=4)
        p.blob("stoff", (q * 0.24 * s, 0.33 * s, 0.10 * s), (0.075 * s, 0.17 * s, 0.09 * s), c, seg=8, rings=5, turn=rot(0, -25, q * 25))
        p.blob("stoff", (q * 0.15 * s, 0.09 * s, 0.22 * s), (0.09 * s, 0.09 * s, 0.16 * s), c, seg=8, rings=5)
        if art == "hase":
            p.blob("stoff", (q * 0.09 * s, 0.98 * s, 0.0), (0.05 * s, 0.20 * s, 0.03 * s), c, seg=8, rings=6, turn=rot(0, 0, -q * 8))
        elif art == "elefant":
            p.blob("stoff", (q * 0.26 * s, 0.70 * s, 0.0), (0.13 * s, 0.16 * s, 0.03 * s), c, seg=10, rings=5)
        else:
            p.blob("stoff", (q * 0.16 * s, 0.85 * s, 0.02 * s), (0.07 * s, 0.07 * s, 0.04 * s), c, seg=8, rings=5)
    if art == "elefant":
        p.tube("stoff", smooth([(0, 0.63 * s, 0.22 * s), (0, 0.52 * s, 0.32 * s), (0, 0.38 * s, 0.33 * s), (0, 0.34 * s, 0.40 * s)], 2), [0.05 * s, 0.047 * s, 0.045 * s, 0.043 * s, 0.04 * s, 0.037 * s, 0.035 * s], c, sides=7)
    p.place(*alt)


def reihen():
    out = []
    for i in range(3):
        p = wand("spielreihe_%d" % i)
        r = seed("spiele%d" % i)
        x, k = -0.46, i * 4
        while x < 0.44:
            stehend = r.random() < 0.55
            w = min(float(r.uniform(0.20, 0.30)), 0.465 - x)
            if w < 0.13:
                break
            c = ["#7a2430", "#e0902a", "#1f5a8a", "#2f8a5a", "#c8302a", "#4a2a7a", "#e8c03a", "#1a8a9a", "#e06a9a", "#2a2c34", "#6aa03a", "#8a7a6a"]
            if stehend:
                h = w * 0.727 if w < 0.27 else 0.20
                p.b("karton", x + w / 2, 0, 0.09, w - 0.008, h, 0.05, c[k % 12], bevel=0.002)
                p.label("spiel%02d" % (k % 12), (x + w / 2, h / 2, 0.1157), (w - 0.012, h - 0.006))
                p.b("karton", x + w / 2, 0, 0.02, w - 0.008, h * 1.12, 0.06, c[(k + 5) % 12], bevel=0.002)
            else:
                for q in range(4):
                    p.b("karton", x + w / 2 + float(r.normal(0, 0.004)), q * 0.050, -0.005, w - 0.012, 0.050, 0.22, c[(k + q) % 12], bevel=0.002)
                    p.label("spiel%02d" % ((k + q) % 12), (x + w / 2, q * 0.050 + 0.025, 0.1065), (min(w - 0.04, 0.062), 0.045)) if q % 2 else p.b("papier", x + w / 2, q * 0.050 + 0.012, 0.1055, w * 0.5, 0.026, 0.0008, "#f6f0e0", n=0)
            x += w
            k += 1 if stehend else 4
        out.append(p)
    for i in range(2):
        p = wand("pluschreihe_%d" % i)
        for q in range(6):
            tier(p, -0.385 + q * 0.154, 0.0, 0.0, 0.225 if q % 2 else 0.255, ["baer", "hase", "elefant"][(q + i) % 3], [["#a5713f", "#d8c8b0", "#8a96a4", "#6a4226", "#e8b0b8", "#c8a070"], ["#c89a5a", "#f0e6d8", "#7a8a9a", "#3a2a20", "#b8c8d8", "#d8a03a"]][i][q], (q * 37) % 30 - 15)
        out.append(p)
    p = wand("autoreihe")
    for q in range(12):
        x, z = -0.40 + (q % 6) * 0.16, 0.06 if q < 6 else -0.07
        c = BUNT[(q * 3) % 10]
        lang = q % 5 == 2
        p.b("lack", x, 0.018, z, 0.14 if lang else 0.115, 0.032, 0.058, c, bevel=0.010, n=2)
        p.b("lack", x - 0.006, 0.048, z, 0.10 if lang else 0.062, 0.034 if lang else 0.026, 0.052, c, bevel=0.009, n=2)
        p.b("matt", x - 0.006, 0.054, z, 0.094 if lang else 0.054, 0.016, 0.0535, "#1a2228", n=0)
        for a in (-0.036, 0.036):
            for b in (-0.027, 0.027):
                p.lathe("gummi", [(0, -0.006), (0.014, -0.006), (0.014, 0.006), (0, 0.006)], "#18181a", seg=8, axis="z", center=(x + a, 0.014, z + b))
    out.append(p)
    p = wand("kloetzereihe")                                                                        # Holzklötze, Ringpyramide, Kreisel, Trommel
    r = seed("kloetze")
    for q in range(3):
        for a in range(3 - q):
            p.box("lack", (-0.38 + a * 0.066 + q * 0.033, 0.030 + q * 0.0598, 0.02), (0.06, 0.06, 0.06), BUNT[(a + q * 3) % 7], bevel=0.005, turn=rot(float(r.uniform(-6, 6))))
    for q in range(6):
        p.lathe("lack", [(0.01, 0), (0.060 - q * 0.007, 0.004), (0.062 - q * 0.007, 0.012), (0.058 - q * 0.007, 0.022), (0.01, 0.0245)], BUNT[(q * 2 + 1) % 9], seg=16, center=(-0.09, q * 0.024, 0.01), crease=60)
    p.blob("lack", (-0.09, 0.158, 0.01), (0.02, 0.02, 0.02), "#c23a2e", seg=10, rings=6)
    p.lathe("lack", [(0.075, 0), (0.078, 0.004), (0.078, 0.115), (0.075, 0.12), (0, 0.118)], "#2f6a9a", seg=20, center=(0.12, 0, 0))
    for y in (0.004, 0.106):
        p.lathe("lack", [(0.079, y), (0.082, y + 0.002), (0.082, y + 0.012), (0.079, y + 0.014)], "#e8c25a", seg=20, center=(0.12, 0, 0))
    for s in (-1, 1):
        p.tube("eiche", [(0.05, 0.123, s * 0.02), (0.20, 0.126, s * 0.02 + 0.02)], 0.005, EICHE, sides=6)
    for q in range(3):
        p.b("eiche", 0.30 + q * 0.062, 0, 0.02, 0.052, 0.045, 0.045, BUNT[q * 2 + 1], bevel=0.008)
        for s in (-1, 1):
            p.lathe("lack", [(0, -0.005), (0.015, -0.005), (0.015, 0.005), (0, 0.005)], SCHWARZ, seg=10, axis="z", center=(0.30 + q * 0.062, 0.014, 0.02 + s * 0.026))
    p.lathe("lack", [(0.014, 0.04), (0.014, 0.085), (0.018, 0.09), (0, 0.09)], "#c23a2e", seg=10, center=(0.415, 0, 0.02))
    p.b("eiche", 0.362, 0.018, 0.02, 0.13, 0.010, 0.012, EICHE, n=0)
    out.append(p)
    p = wand("teddy_gross")
    tier(p, 0, 0.002, 0, 0.62, "baer", "#a5713f")
    p.solid((0, 0.28, 0.02), (0.34, 0.56, 0.36))
    out.append(p)
    return out


def gross():
    out = []
    p = R("eisenbahntisch", worn=0.6, grime=0.06)                                                    # 1,2 × 0,5 × 0,8 um die Mitte, zum Spielen
    p.b("eiche", 0, 0.40, 0, 1.20, 0.03, 0.80, EICHE, bevel=0.006)
    for z in (-0.39, 0.39):
        p.b("eiche", 0, 0.36, z, 1.20, 0.12, 0.02, EICHE, bevel=0.005)
    for s in (-1, 1):
        p.b("eiche", s * 0.59, 0.36, 0, 0.02, 0.12, 0.78, EICHE, bevel=0.005)
        for z in (-0.33, 0.33):
            p.b("eiche", s * 0.53, 0, z, 0.06, 0.41, 0.06, EICHE, bevel=0.005)
    p.b("stoff_fein", 0, 0.4295, 0, 1.15, 0.003, 0.75, "#5a8a4a", n=0)
    a = [(0.40 * math.cos(t) * (1.05), 0.4375, 0.25 * math.sin(t)) for t in [k * math.pi / 14 for k in range(29)]]
    p.tube("eiche", a, 0.017, "#c89a62", sides=4, flat=0.35, cap=False)
    for k in range(3):
        t = 0.9 + k * 0.32
        x, z = 0.42 * math.cos(t), 0.25 * math.sin(t)
        alt = lage(p, (x, 0.4385, z), rot(math.degrees(math.atan2(0.42 * math.sin(t), 0.25 * math.cos(t))) * 1.0))
        p.b("lack", 0, 0.004, 0, 0.085, 0.034, 0.036, BUNT[k * 2], bevel=0.006)
        if k == 0:
            p.b("lack", 0.024, 0.034, 0, 0.032, 0.03, 0.034, "#2a2c34", bevel=0.004)
            p.lathe("lack", [(0.008, 0.036), (0.008, 0.058), (0.012, 0.064), (0, 0.064)], "#e0a02a", seg=8, center=(-0.022, 0, 0))
        p.place(*alt)
    r = seed("bahn")
    for k in range(7):
        x, z = float(r.uniform(-0.25, 0.25)), float(r.uniform(-0.13, 0.13))
        if k % 2:
            p.lathe("lack", [(0.004, 0.43), (0.004, 0.45), (0.022, 0.452), (0, 0.51)], "#3a7a3a", seg=8, center=(x, 0, z))
        else:
            p.b("lack", x, 0.43, z, 0.05, 0.045, 0.05, ["#e8e2d2", "#c23a2e", "#e0a02a", "#e8e2d2"][k // 2], bevel=0.003)
            p.box("lack", (x, 0.483, z), (0.044, 0.044, 0.052), "#8a2f2a", bevel=0.002, turn=rot(0, 0, 45))
    p.solid((0, 0.24, 0), (1.2, 0.48, 0.8))
    out.append(p)
    p = R("schaukelpferd", worn=0.7, grime=0.06)                                                          # 0,85 lang, Kopf bei +x
    for s in (-1, 1):
        p.tube("eiche", [(0.43 * math.sin(t), 0.55 - 0.533 * math.cos(t), s * 0.13) for t in [(-0.9 + k * 0.18) for k in range(11)]], 0.017, "#a03028", sides=6)
        for x in (-0.20, 0.20):
            p.tube("eiche", [(x * 1.15, 0.05, s * 0.13), (x * 0.9, 0.40, s * 0.06)], [0.016, 0.024], "#d8b88a", sides=7)
    for x in (-0.2, 0.2):
        p.b("eiche", x, 0.035, 0, 0.05, 0.02, 0.28, "#a03028", bevel=0.004)
    p.blob("eiche", (0, 0.45, 0), (0.29, 0.115, 0.10), "#d8b88a", seg=14, rings=8)
    p.tube("eiche", [(0.20, 0.47, 0), (0.29, 0.62, 0), (0.33, 0.70, 0)], [0.085, 0.062, 0.055], "#d8b88a", sides=10)
    p.blob("eiche", (0.38, 0.685, 0), (0.105, 0.052, 0.048), "#d8b88a", seg=10, rings=6, turn=rot(0, 0, -28))
    for s in (-1, 1):
        p.blob("eiche", (0.305, 0.752, s * 0.028), (0.014, 0.035, 0.012), "#c8a070", seg=6, rings=4)
        p.blob("plastik", (0.365, 0.712, s * 0.044), (0.010, 0.010, 0.007), "#15110e", seg=6, rings=4)
    p.tube("nussbaum", [(0.28, 0.66, -0.13), (0.28, 0.66, 0.13)], 0.011, NUSS, sides=7)
    for k in range(7):
        p.blob("stoff", (0.285 - k * 0.022, 0.755 - k * 0.035, 0), (0.034, 0.040, 0.020), "#4a2c1a", seg=6, rings=4)
    p.tube("stoff", smooth([(-0.27, 0.48, 0), (-0.36, 0.46, 0), (-0.41, 0.30, 0)], 3), [0.02, 0.025, 0.03, 0.03, 0.028, 0.022, 0.010], "#4a2c1a", sides=6)
    p.blob("altleder", (-0.02, 0.545, 0), (0.13, 0.030, 0.092), "#a03028", seg=10, rings=5)
    p.solid((0, 0.38, 0), (0.86, 0.76, 0.30))
    out.append(p)
    p = R("puppenhaus", worn=0.4, grime=0.04)                                                                # offen nach vorn, 0,8 × 0,95 × 0,35, Rückseite z = 0
    from shapely.geometry import Polygon
    p.b("lack", 0, 0, 0.17, 0.80, 0.03, 0.34, "#6aa06a", bevel=0.004)
    p.plate("lack", Polygon([(-0.36, 0.03), (0.36, 0.03), (0.36, 0.60), (0, 0.90), (-0.36, 0.60)]), 0.01, 0.022, "#f0dcc0")
    for x in (-0.353, 0, 0.353):
        p.b("lack", x, 0.03, 0.16, 0.014, 0.57 if x else 0.56, 0.29, "#f0dcc0", n=0)
    for y in (0.30, 0.585):
        p.b("lack", 0, y, 0.16, 0.72, 0.014, 0.29, "#d8b890", n=0)
    for s in (-1, 1):
        p.box("lack", (s * 0.20, 0.747, 0.17), (0.54, 0.022, 0.33), "#b8402e", bevel=0.004, turn=rot(0, 0, -s * 39.8))
    for x, y, c in ((-0.18, 0.030, "#c8e0e8"), (0.18, 0.030, "#e8c8d0"), (-0.18, 0.314, "#e8e0a8"), (0.18, 0.314, "#c8d8b0")):
        p.b("papier", x, y, 0.0225, 0.33, 0.255, 0.001, c, n=0)
        p.b("eiche", x - 0.08, y - 0.002, 0.10, 0.10, 0.06, 0.09, NUSS, bevel=0.004)
        p.b("stoff", x + 0.08, y - 0.002, 0.12, 0.09, 0.07, 0.10, mix(c, "#5a2a3a", 0.5), bevel=0.012)
        p.b("chrom", x + 0.04, y + 0.12, 0.024, 0.07, 0.08, 0.003, "#a8c8d8", n=0)
    p.solid((0, 0.45, 0.17), (0.8, 0.9, 0.34))
    out.append(p)
    p = wand("ballkorb", ao=0.25)                                                                                # Drahtkorb voller Bälle 0,6 × 0,75
    for k in range(12):
        t = math.tau * k / 12
        p.tube("stahl", [(0.24 * math.cos(t), 0.0, 0.24 * math.sin(t)), (0.28 * math.cos(t), 0.62, 0.28 * math.sin(t))], 0.005, STAHL, sides=4)
    for y, q in ((0.012, 0.241), (0.22, 0.255), (0.42, 0.268), (0.615, 0.28)):
        ring(p, "stahl", (0, y, 0), q, 0.006, STAHL, seg=20, sides=4)
    r = seed("baelle")
    for k, (x, y, z) in enumerate([(-0.10, 0.14, -0.08), (0.12, 0.14, -0.04), (0, 0.14, 0.12), (-0.12, 0.33, 0.07), (0.10, 0.33, 0.09), (0.02, 0.33, -0.12), (-0.11, 0.52, -0.06), (0.12, 0.52, -0.05), (0.0, 0.53, 0.12), (0.01, 0.68, 0.0)]):
        p.blob("lack", (x, y, z), (0.123, 0.123, 0.123), BUNT[(k * 3 + 1) % 10], seg=14, rings=8)
    p.solid((0, 0.36, 0), (0.56, 0.72, 0.56))
    out.append(p)
    p = wand("drachen")                                                                                              # hängt flach an der Wand oder Decke, 0,8 × 1,1
    q = [(0, 0.50), (0.34, 0.16), (0, -0.42), (-0.34, 0.16)]
    for k in range(4):
        a, b = q[k], q[(k + 1) % 4]
        p.add("stoff_fein", [(0, 0.16, 0.022), (b[0], b[1], 0.012), (a[0], a[1], 0.012)], [(0, 0, 1)] * 3, [(0, 1, 2), (0, 2, 1)], ["#c23a2e", "#e0a02a", "#2f6a9a", "#3f8a55"][k])
    p.tube("eiche", [(0, 0.50, 0.010), (0, -0.42, 0.010)], 0.006, EICHE, sides=5)
    p.tube("eiche", [(-0.34, 0.16, 0.012), (0.34, 0.16, 0.012)], 0.006, EICHE, sides=5)
    schwanz = smooth([(0, -0.41, 0.010), (0.06, -0.52, 0.010), (-0.05, -0.64, 0.010), (0.04, -0.78, 0.010)], 4)
    p.tube("stoff_fein", schwanz, 0.003, "#e8e2d2", sides=4)
    for k in (3, 7, 11):
        x, y, z = schwanz[k]
        p.box("stoff_fein", (x, y, z), (0.09, 0.03, 0.004), BUNT[k % 5], bevel=0, turn=rot(0, 0, 20))
    out.append(p)
    return out


BUILD = [reihen, gross]
