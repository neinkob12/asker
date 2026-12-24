"""Kosmetik, Nägel, Sonnenstudio, Hörakustik, Reformhaus (Auftrag 67). Wand- und Standmöbel: Rückseite z = 0, Vorderseite +z."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, WEISS, glanz, glas, lage, mix, rahmen, ring, rot, seed, wand
from shopretail_base import polster, smooth
from shopretail_dienst import flasche, tiegel
from shopretail_kit import R

LACK = ["#c22a4a", "#e06a8a", "#8a1f3a", "#f0a0a8", "#e8502a", "#5a2a6a", "#2a3a6a", "#f2d8d0", "#3a9a8a", "#d8b04a", "#1d1e24", "#b8b8c8"]


def flakon(p, x, y, z, c, s=1.0):
    p.lathe("lack", [(0.0125 * s, 0), (0.0135 * s, 0.003), (0.0135 * s, 0.028 * s), (0.006 * s, 0.036 * s)], c, seg=8, center=(x, y, z))
    p.lathe("plastik", [(0.0065 * s, 0.035 * s), (0.006 * s, 0.072 * s), (0, 0.073 * s)], SCHWARZ if c != SCHWARZ else "#e8e8e4", seg=6, center=(x, y, z))


def behandlung():
    out = []
    for i in range(2):
        p = R("liege_%d" % i, worn=0.3, grime=0.04)                                # 1,9 × 0,7, Kopf bei −x, Mitte
        if i == 0:                                                                 # auf einer Hubsäule
            p.b("lack", 0, 0, 0, 0.90, 0.08, 0.52, WEISS, bevel=0.02, n=2)
            p.b("lack", 0, 0.08, 0, 0.34, 0.46, 0.30, WEISS, bevel=0.03, n=2)
            p.b("stahl", 0, 0.53, 0, 1.30, 0.05, 0.44, STAHL, bevel=0.006)
        else:                                                                      # Holzgestell mit Ablage
            for sx in (-1, 1):
                for sz in (-1, 1):
                    p.b("eiche", sx * 0.80, 0, sz * 0.28, 0.07, 0.56, 0.07, EICHE, bevel=0.006)
            p.b("eiche", 0, 0.50, 0, 1.70, 0.08, 0.62, EICHE, bevel=0.005)
            p.b("eiche", 0, 0.18, 0, 1.62, 0.025, 0.56, EICHE, bevel=0.004)
            for k in range(4):
                p.b("stoff", -0.55 + k * 0.36, 0.204, 0, 0.30, 0.16, 0.36, ["#f2ede2", "#d8c8b0", "#b8ccc4", "#e6cfc8"][k], bevel=0.05, n=3)
        p.tint = True
        c = "#e6dcd0"
        y = 0.63
        polster(p, (0.20, y, 0), (1.46, 0.11, 0.68), c, mat="stoff_fein", dent=0.006, r=0.04)
        polster(p, (-0.72, y + 0.085, 0), (0.50, 0.11, 0.66), c, mat="stoff_fein", dent=0.008, r=0.04, turn=rot(0, 0, -22))
        p.tint = False
        p.b("stoff", 0.38, 0.676, 0, 1.02, 0.028, 0.72, "#f6f2e8", bevel=0.010)
        for s in (-1, 1):
            p.b("stoff", 0.38, 0.52, s * 0.352, 1.02, 0.17, 0.012, "#f6f2e8", bevel=0.004)
        p.lathe("stoff", [(0, -0.22), (0.05, -0.21), (0.055, -0.18), (0.055, 0.18), (0.05, 0.21), (0, 0.22)], "#c8a89a", seg=14, axis="z", center=(0.62, 0.755, 0))
        p.b("stoff", -0.06, 0.70, 0.05, 0.30, 0.05, 0.24, "#c8a89a", bevel=0.02, n=2)
        p.solid((0, 0.36, 0), (1.92, 0.72, 0.72))
        out.append(p)
    p = R("nageltisch", worn=0.3, grime=0.03)                                       # 1,05 × 0,75 × 0,48, Kundin bei +z, Mitarbeiterin bei −z
    p.tint = True
    p.b("lackholz", 0, 0.72, 0, 1.05, 0.03, 0.48, "#f0ece6", bevel=0.010, n=2)
    p.b("lackholz", 0.36, 0.10, 0, 0.30, 0.62, 0.44, "#f0ece6", bevel=0.005)
    p.tint = False
    for k in range(4):
        p.b("lackholz", 0.36, 0.12 + k * 0.148, -0.224, 0.27, 0.138, 0.012, "#e2dcd2", bevel=0.004)
        p.b("messing", 0.36, 0.19 + k * 0.148, -0.233, 0.08, 0.010, 0.012, MESSING, bevel=0.003)
    p.b("lackholz", 0.36, 0, 0, 0.26, 0.10, 0.40, "#2a2a2c", n=0)
    for z in (-0.18, 0.18):
        p.b("messing", -0.48, 0, z, 0.03, 0.725, 0.03, MESSING, bevel=0.004)
    p.b("messing", -0.48, 0.0, 0, 0.03, 0.03, 0.36, MESSING, bevel=0.004)
    p.b("stoff_fein", 0, 0.749, 0.08, 0.30, 0.05, 0.11, "#e8a8b8", bevel=0.022, n=2)
    p.b("stoff_fein", 0, 0.749, -0.02, 0.34, 0.006, 0.26, "#ffffff", n=0)
    p.b("plastik", -0.30, 0.749, 0.03, 0.20, 0.085, 0.17, "#f2f0ec", bevel=0.016, n=2)       # Lichthärter
    glanz(p, "#b8a0ff", (-0.30, 0.785, 0.116), (0.14, 0.035, 0.003), 1.4)
    for k in range(8):
        flakon(p, 0.24 + (k % 4) * 0.04, 0.749, -0.13 + (k // 4) * 0.05, LACK[k], 1.1)
    p.lathe("lack", [(0.055, 0), (0.055, 0.012), (0.04, 0.02), (0, 0.02)], "#e8e4de", seg=16, center=(0.42, 0.749, 0.10))
    p.tube("lack", [(0.42, 0.765, 0.10), (0.42, 1.02, 0.08), (0.18, 1.16, 0.05)], 0.007, "#e8e4de", sides=6)
    p.b("lack", 0.05, 1.145, 0.045, 0.34, 0.022, 0.05, "#e8e4de", bevel=0.006)
    glanz(p, "#fff4e4", (0.05, 1.143, 0.045), (0.30, 0.006, 0.034), 2.0)
    p.solid((0, 0.375, 0), (1.05, 0.75, 0.48))
    out.append(p)
    p = wand("nagellackwand")                                                         # 1,0 × 0,95, Unterkante 0
    p.tint = True
    p.b("lackholz", 0, 0, 0.007, 1.0, 0.95, 0.014, "#f4efe8", bevel=0.003)
    for k in range(7):
        p.b("lackholz", 0, 0.03 + k * 0.128, 0.035, 0.96, 0.010, 0.05, "#f4efe8", n=0)
    p.tint = False
    for k in range(7):
        p.tube("messing", [(-0.48, 0.065 + k * 0.128, 0.057), (0.48, 0.065 + k * 0.128, 0.057)], 0.002, MESSING, sides=3)
        for s in (-1, 1):
            p.b("messing", s * 0.477, 0.035 + k * 0.128, 0.057, 0.004, 0.032, 0.004, MESSING, n=0)
        for q in range(26):
            flakon(p, -0.45 + q * 0.036, 0.039 + k * 0.128, 0.034, LACK[(q // 2 + k * 5) % 12] if (q * 7 + k * 3) % 5 else mix(LACK[(q + k) % 12], "#ffffff", 0.4), 1.05)
    out.append(p)
    p = R("fusspflegestuhl", worn=0.35, grime=0.04)                                    # Sessel mit Fußbad davor, 0,75 × 1,15 × 1,35, Rückseite z = 0
    p.b("lack", 0, 0, 0.42, 0.66, 0.26, 0.70, WEISS, bevel=0.03, n=2)
    p.tint = True
    c = "#b86a7a"
    polster(p, (0, 0.44, 0.50), (0.52, 0.16, 0.56), c, dent=0.014, r=0.04)
    polster(p, (0, 0.80, 0.20), (0.54, 0.15, 0.72), c, dent=0.010, r=0.045, turn=rot(0, 76))
    for s in (-1, 1):
        p.b("altleder", s * 0.31, 0.24, 0.46, 0.11, 0.38, 0.58, c, bevel=0.035, n=3)
    p.tint = False
    p.b("lack", 0, 0, 1.02, 0.56, 0.26, 0.56, WEISS, bevel=0.05, n=3)
    p.b("feucht", 0, 0.245, 1.04, 0.42, 0.018, 0.38, "#8ac4d0", bevel=0.004)
    p.tube("chrom", smooth([(0, 0.25, 0.80), (0, 0.36, 0.80), (0, 0.39, 0.86), (0, 0.37, 0.90)], 3), 0.010, CHROM, sides=7)
    p.solid((0, 0.55, 0.40), (0.76, 1.1, 0.8))
    p.solid((0, 0.13, 1.02), (0.56, 0.26, 0.56))
    out.append(p)
    p = R("geraetewagen", worn=0.3, grime=0.03)                                        # Rollwagen mit Lupenlampe und Tiegeln, 0,5 × 1,45 × 0,4 um die Mitte
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.tube("chrom", [(sx * 0.22, 0.05, sz * 0.16), (sx * 0.22, 0.86, sz * 0.16)], 0.009, CHROM, sides=6)
            p.lathe("gummi", [(0, -0.01), (0.028, -0.01), (0.028, 0.01), (0, 0.01)], SCHWARZ, seg=10, axis="x", center=(sx * 0.22, 0.028, sz * 0.16))
    for k in range(3):
        p.b("lack", 0, 0.14 + k * 0.34, 0, 0.46, 0.02, 0.34, WEISS, bevel=0.006)
        for q in range(3):
            if k < 2:
                p.b("stoff", -0.14 + q * 0.14, 0.158 + k * 0.34, 0, 0.12, 0.09, 0.26, ["#f6f2e8", "#e6cfc8", "#d0dcd4"][(q + k) % 3], bevel=0.025, n=2)
            else:
                tiegel(p, -0.15 + q * 0.09, 0.839, 0.08, 0.034, 0.05, ["#f3d9d2", "#cfe0d4", "#e9e2d0"][q], "tiegel%d" % q, seg=12)
    p.b("plastik", 0.12, 0.839, -0.05, 0.17, 0.16, 0.18, "#f2f0ec", bevel=0.03, n=2)
    p.tube("lack", [(-0.20, 0.84, -0.12), (-0.20, 1.22, -0.12), (0.0, 1.42, -0.04)], 0.008, WEISS, sides=6)
    alt = lage(p, (0.08, 1.42, -0.02), rot(0, 60))
    p.lathe("lack", [(0.075, -0.012), (0.105, -0.010), (0.108, 0.006), (0.09, 0.018), (0.075, 0.014)], WEISS, seg=22)
    glas(p, (0, 0, 0.0), (0.156, 0.004, 0.156), 0.2)
    p.place(*alt)
    p.solid((0, 0.45, 0), (0.48, 0.9, 0.36))
    out.append(p)
    for i in range(2):
        p = R("paravent_%d" % i, worn=0.4, grime=0.05, ao=0.03)                           # drei Flügel im Zickzack, 1,55 × 1,8 × 0,3, Mitte
        for k, a in enumerate((18, -18, 18)):
            alt = lage(p, ((k - 1) * 0.50, 0, 0), rot(a))
            for s in (-1, 1):
                p.b("nussbaum" if i else "eiche", s * 0.245, 0, 0, 0.03, 1.80, 0.03, NUSS if i else EICHE, bevel=0.004)
            for y in (0.08, 0.92, 1.765):
                p.b("nussbaum" if i else "eiche", 0, y, 0, 0.47, 0.035, 0.026, NUSS if i else EICHE, bevel=0.004)
            p.tint = True
            p.b("stoff_fein", 0, 0.10, 0, 0.47, 1.68, 0.008, "#e6d8c8", n=0)
            p.tint = False
            p.place(*alt)
        p.solid((0, 0.9, 0), (1.55, 1.8, 0.22))
        out.append(p)
    for i in range(3):                                                                    # Tiegel und Fläschchen, 0,93 m
        p = wand("cremereihe_%d" % i)
        for q in range(9):
            x = -0.40 + q * 0.10
            k = (q // 3 + i * 2) % 5
            farbe = ["#f3d9d2", "#cfe0d4", "#e9e2d0", "#d8cfe4", "#c9dde6"][k]
            for z in (-0.06, 0.055):
                if (q // 3 + i) % 2:
                    tiegel(p, x, 0, z, 0.040, 0.058, farbe, "tiegel%d" % k, deckel=[MESSING, "#f4f0ea", "#c4c8cb"][i], seg=12)
                    if z > 0:
                        tiegel(p, x, 0.058, z, 0.040, 0.058, farbe, "tiegel%d" % k, deckel=[MESSING, "#f4f0ea", "#c4c8cb"][i], seg=12)
                else:
                    flasche(p, x, 0, z, 0.030, 0.175, farbe, "tiegel%d" % k, kappe=[MESSING, "#f4f0ea", SCHWARZ][i], pumpe=q % 3 == 1, seg=10)
        out.append(p)
    return out


def sonne():
    out = []
    p = R("sonnenbank", worn=0.3, grime=0.04)                                              # 2,2 × 1,25 × 0,95, offen, Rückseite z = 0
    p.tint = True
    c = "#2a2c34"
    p.b("plastik", 0, 0, 0.48, 1.9, 0.36, 0.62, c, bevel=0.05, n=2)
    p.b("plastik", 0, 0.34, 0.48, 2.2, 0.16, 0.92, c, bevel=0.06, n=3)
    p.tint = False
    p.b("plastik", 0, 0.46, 0.49, 2.02, 0.05, 0.76, "#d8dce0", bevel=0.02)
    for k in range(9):
        glanz(p, "#9ab8ff", (0, 0.512, 0.16 + k * 0.082), (1.92, 0.010, 0.045), 1.7)
    glas(p, (0, 0.522, 0.49), (1.98, 0.008, 0.72), 0.22, "#cfe0ff")
    alt = lage(p, (0, 0.62, 0.10), rot(0, -52))                                              # Haube offen
    p.tint = True
    p.b("plastik", 0, 0.03, 0.42, 2.2, 0.17, 0.86, c, bevel=0.07, n=3)
    p.tint = False
    p.b("plastik", 0, 0.012, 0.42, 2.02, 0.04, 0.74, "#d8dce0", bevel=0.01)
    for k in range(9):
        glanz(p, "#9ab8ff", (0, 0.010, 0.10 + k * 0.08), (1.92, 0.010, 0.045), 1.7)
    p.place(*alt)
    for s in (-1, 1):
        p.b("plastik", s * 0.88, 0.44, 0.09, 0.14, 0.30, 0.14, SCHWARZ, bevel=0.03, n=2)
        p.tube("chrom", [(s * 0.96, 0.52, 0.30), (s * 0.96, 1.05, 0.26)], 0.012, CHROM, sides=6)
    p.box("plastik", (0.55, 0.42, 0.945), (0.30, 0.09, 0.02), "#17181b", bevel=0.004)
    p.glow = 0.9
    p.label("bedienfeld", (0.55, 0.42, 0.9558), (0.27, 0.078))
    p.glow = 0.0
    p.b("stoff", -0.62, 0.524, 0.50, 0.34, 0.07, 0.26, "#e8a83a", bevel=0.03, n=2)
    p.solid((0, 0.28, 0.48), (2.2, 0.56, 0.94))
    p.solid((0, 0.95, 0.24), (2.2, 0.9, 0.42))
    out.append(p)
    p = R("sonnendusche", worn=0.3, grime=0.04)                                               # Stehkabine 1,0 × 2,2 × 0,95, Tür halb offen
    p.tint = True
    from shapely.geometry import Point, box
    um = Point(0, 0).buffer(0.50, 8).difference(Point(0, 0).buffer(0.45, 8)).difference(box(-0.33, -1, 0.33, 0))
    alt = lage(p, (0, 0, 0.48), rot(0, -90))
    p.plate("plastik", um, 0.10, 2.12, "#d8602a", bevel=0.0)
    for y0, y1 in ((0, 0.10), (2.10, 2.22)):
        p.plate("plastik", Point(0, 0).buffer(0.50, 8), y0, y1, "#d8602a", bevel=0.01)
    p.place(*alt)
    p.tint = False
    for k in range(9):
        a = math.radians(-130 + k * 32.5 + 0) - math.pi / 2
        x, z = 0.435 * math.cos(a), 0.48 + 0.435 * math.sin(a)
        p.glow = 1.7
        p.lathe("licht", [(0, 0.099), (0.022, 0.099), (0.022, 2.101), (0, 2.101)], "#a8c0ff", seg=8, center=(x, 0, z))
        p.glow = 0.0
    p.solid((0, 1.1, 0.40), (1.0, 2.2, 0.80))
    out.append(p)
    return out


def hoergeraet(p, x, y, z, c, s=1.6):
    alt = lage(p, (x, y, z))
    p.tube("plastik", smooth([(0, 0, 0), (0.004 * s, 0.012 * s, 0), (0.0, 0.026 * s, 0), (-0.010 * s, 0.031 * s, 0)], 3), 0.0045 * s, c, sides=7)
    p.tube("plastik", smooth([(-0.010 * s, 0.031 * s, 0), (-0.018 * s, 0.026 * s, 0), (-0.019 * s, 0.012 * s, 0)], 3), 0.0010 * s, "#e8eef0", sides=4)
    p.blob("gummi", (-0.019 * s, 0.009 * s, 0), (0.004 * s, 0.005 * s, 0.004 * s), "#e8e4e0", seg=6, rings=4)
    p.place(*alt)


def hoeren():
    out = []
    p = wand("hoergeraete")                                                                       # Aufsteller 0,46 × 0,42 × 0,22
    p.b("lack", 0, 0, 0, 0.46, 0.02, 0.22, "#f4f2ee", bevel=0.005)
    p.b("lack", 0, 0.018, -0.07, 0.42, 0.05, 0.06, "#f4f2ee", bevel=0.003)
    for k, (y, z) in enumerate(((0.019, 0.065), (0.067, -0.07))):
        for q in range(5):
            hoergeraet(p, -0.16 + q * 0.08, y + 0.002, z, ["#b8a08a", "#2a2c30", "#c4c8cb", "#7a4a3a", "#a83a4a"][(q + k * 2) % 5])
    p.b("lack", 0, 0.018, -0.105, 0.46, 0.38, 0.010, "#2f7a8a", bevel=0.003)
    p.label("ohr", (0, 0.27, -0.0995), (0.24, 0.24))
    out.append(p)
    p = wand("ohrmodell")                                                                           # Ohr auf Sockel, 0,25 hoch
    p.b("nussbaum", 0, 0, 0, 0.17, 0.025, 0.12, NUSS, bevel=0.006)
    p.tube("chrom", [(0, 0.02, 0), (0, 0.08, 0)], 0.007, CHROM, sides=6)
    p.tube("keramik", smooth([(0.02, 0.07, 0), (0.048, 0.12, 0.0), (0.055, 0.18, 0), (0.025, 0.235, 0), (-0.02, 0.225, 0), (-0.035, 0.18, 0)], 4), [0.017] * 21, "#e0a888", sides=8)
    p.blob("keramik", (0.010, 0.150, -0.004), (0.042, 0.075, 0.014), "#d99a7a", seg=14, rings=8)
    p.tube("keramik", smooth([(0.02, 0.12, 0.010), (0.030, 0.155, 0.014), (0.014, 0.19, 0.012)], 3), 0.008, "#e8b496", sides=6)
    p.blob("keramik", (0.006, 0.076, 0.0), (0.018, 0.020, 0.012), "#e0a888", seg=10, rings=6)
    out.append(p)
    p = R("hoerkabine", worn=0.3, grime=0.05)                                                          # 1,2 × 2,15 × 1,1, Tür mit Fenster vorn, Rückseite z = 0
    p.tint = True
    p.b("lack", 0, 0, 0.53, 1.2, 0.10, 1.06, "#dcd8ce", bevel=0.006)
    p.b("lack", 0, 2.05, 0.53, 1.2, 0.10, 1.06, "#dcd8ce", bevel=0.006)
    p.b("lack", 0, 0.10, 0.02, 1.2, 1.95, 0.04, "#dcd8ce", bevel=0)
    for s in (-1, 1):
        p.b("lack", s * 0.575, 0.10, 0.53, 0.05, 1.95, 1.06, "#dcd8ce", bevel=0.004)
    p.b("lack", 0, 0.10, 1.035, 1.10, 0.92, 0.05, "#dcd8ce", bevel=0.003)
    p.b("lack", 0, 1.80, 1.035, 1.10, 0.25, 0.05, "#dcd8ce", bevel=0.003)
    for s in (-1, 1):
        p.b("lack", s * 0.48, 1.01, 1.035, 0.15, 0.80, 0.05, "#dcd8ce", bevel=0.003)
    p.tint = False
    for a in range(8):                                                                                      # Schaumstoffkeile innen
        for b in range(7):
            p.b("stoff", -0.47 + a * 0.134, 0.62 + b * 0.2, 0.055, 0.125, 0.19, 0.035, "#3a4650" if (a + b) % 2 else "#46545e", bevel=0.016)
    glas(p, (0, 1.41, 1.035), (0.82, 0.80, 0.008), 0.12)
    p.b("gummi", 0, 1.005, 1.062, 0.84, 0.014, 0.012, SCHWARZ, n=0)
    p.b("gummi", 0, 1.80, 1.062, 0.84, 0.014, 0.012, SCHWARZ, n=0)
    p.tube("chrom", smooth([(0.50, 0.92, 1.058), (0.50, 0.93, 1.10), (0.50, 1.18, 1.10), (0.50, 1.19, 1.058)], 2), 0.010, CHROM, sides=6)
    glanz(p, "#ffeccc", (0, 2.047, 0.5), (0.5, 0.010, 0.5), 1.6)
    p.b("eiche", 0, 0.10, 0.40, 0.44, 0.45, 0.40, EICHE, bevel=0.01)
    ring(p, "plastik", (0, 1.30, 0.10), 0.085, 0.010, SCHWARZ, axis="z", seg=14, sides=6)
    for s in (-1, 1):
        p.blob("altleder", (s * 0.085, 1.27, 0.11), (0.028, 0.045, 0.040), "#26282c", seg=10, rings=6)
    p.solid((0, 1.075, 0.53), (1.2, 2.15, 1.06))
    out.append(p)
    return out


def reform():
    out = []
    p = wand("getreidespender", ao=0.2)                                                                        # sechs Schütten, 1,05 × 0,62 × 0,30, Unterkante 0
    p.b("eiche", 0, 0.56, 0.12, 1.05, 0.035, 0.26, EICHE, bevel=0.005)
    p.b("eiche", 0, 0, 0.008, 1.05, 0.60, 0.016, EICHE, n=0)
    for k, c in enumerate(["#d8b070", "#8a5a34", "#e8d8a8", "#b8482a", "#5a4a34", "#c89a4a"]):
        x = -0.43 + k * 0.172
        glas(p, (x, 0.36, 0.105), (0.145, 0.40, 0.17), 0.18)
        p.b("essen", x, 0.165, 0.105, 0.138, 0.18 + 0.03 * ((k * 5) % 5), 0.163, c, n=0)
        p.b("plastik", x, 0.09, 0.105, 0.15, 0.08, 0.175, "#3a3c40", bevel=0.010)
        p.box("plastik", (x, 0.085, 0.185), (0.10, 0.05, 0.05), "#3a3c40", bevel=0.006, turn=rot(0, 30))
        p.b("plastik", x, 0.112, 0.196, 0.05, 0.02, 0.04, "#c8c2b4", bevel=0.004)
        p.b("papier", x, 0.42, 0.191, 0.09, 0.05, 0.0015, "#f6f0dc", n=0)
    p.b("eiche", 0, 0.0, 0.12, 1.05, 0.02, 0.24, EICHE, bevel=0.004)
    out.append(p)
    for i in range(2):
        p = wand("teereihe_%d" % i)                                                                               # Teedosen und Tüten, 0,93 m
        for q in range(8):
            k = 5 + (q + i * 2) % 5
            c = ["#7a4a2a", "#3f6b45", "#c98a2e", "#8a2f3a", "#2f4a5a"][k - 5]
            x = -0.41 + q * 0.117
            if i == 0 or q % 2:
                for z in (-0.06, 0.055):
                    p.lathe("lack", [(0.046, 0), (0.048, 0.004), (0.048, 0.13), (0.050, 0.132), (0.050, 0.158), (0.044, 0.165), (0, 0.166)], c, seg=14, center=(x, 0, z))
                p.wrap("tiegel%d" % k, 0.0487, 0.03, 0.11, (-70, 70), seg=7, center=(x, 0, 0.055))
            else:
                for z in (-0.06, 0.05):
                    p.b("papier", x, 0, z, 0.095, 0.19, 0.075, ["#e8dcc0", "#d8c49a"][q % 4 // 2], bevel=0.006)
                    p.b("papier", x, 0.188, z, 0.085, 0.022, 0.02, "#c8b080", bevel=0.004)
                p.label("tiegel%d" % k, (x, 0.09, 0.0882), (0.085, 0.048))
        out.append(p)
    return out


BUILD = [behandlung, sonne, hoeren, reform]
