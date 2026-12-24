"""Schlüsseldienst, Schuhe, Schilder und Preistafeln (Auftrag 67). Wand- und Standmöbel: Rückseite z = 0, Vorderseite +z."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, WEISS, glanz, glas, lage, mix, rahmen, ring, rot, seed, wand
from shopretail_base import polster, smooth
from shopretail_kit import R
from shopretail_mode import schuh


def schluessel(p, x, y, z, k, s=1.0):
    """Rohling hängt am Haken, Bart nach unten."""
    c = [MESSING, CHROM, "#9a9ea2", "#c8a86a", BUNT[k % 5]][k % 5]
    m = ["messing", "chrom", "stahl", "messing", "lack"][k % 5]
    p.b(m, x, y - 0.026 * s, z, 0.023 * s, 0.024 * s, 0.003, c, n=0)
    p.b("messing" if k % 5 in (0, 3) else "chrom", x, y - 0.062 * s, z, 0.008 * s, 0.038 * s, 0.0025, MESSING if k % 5 in (0, 3) else CHROM, n=0)


def dienst():
    out = []
    p = wand("schluesselwand")                                                       # 1,3 × 1,1, Unterkante 0, rund 230 Rohlinge
    p.tint = True
    p.b("lackholz", 0, 0, 0.009, 1.3, 1.1, 0.018, "#c23a2a", bevel=0.004)
    p.tint = False
    for r in range(10):
        p.b("stahl", 0, 0.115 + r * 0.103, 0.022, 1.24, 0.012, 0.010, STAHL, n=0)
        for q in range(23):
            x = -0.60 + q * 0.0545
            if (q * 13 + r * 7) % 17 == 0:
                continue
            k = (q // 4 + r * 3) % 5
            p.b("stahl", x, 0.115 + r * 0.103, 0.036, 0.003, 0.004, 0.030, CHROM, n=0)
            schluessel(p, x, 0.121 + r * 0.103, 0.034, k, 1.15)
    out.append(p)
    p = wand("fraesmaschine", ao=0.2, worn=0.6)                                        # 0,46 × 0,36 × 0,38
    p.b("lack", 0, 0, 0, 0.44, 0.06, 0.34, "#2f5a7a", bevel=0.008)
    p.b("lack", -0.06, 0.06, -0.10, 0.30, 0.20, 0.14, "#2f5a7a", bevel=0.015, n=2)
    p.b("lack", -0.06, 0.24, -0.03, 0.20, 0.07, 0.16, "#2f5a7a", bevel=0.010)
    p.lathe("stahl", [(0, -0.008), (0.045, -0.008), (0.045, 0.008), (0, 0.008)], STAHL, seg=20, axis="x", center=(0.115, 0.17, -0.06))
    p.tube("stahl", [(0.08, 0.17, -0.06), (0.15, 0.17, -0.06)], 0.010, STAHL, sides=8)
    p.b("stahl", 0.06, 0.058, 0.07, 0.26, 0.03, 0.10, STAHL, bevel=0.004)
    for x in (-0.02, 0.13):
        p.b("stahl", x, 0.086, 0.06, 0.05, 0.045, 0.06, "#7a7e82", bevel=0.004)
        p.lathe("plastik", [(0.004, 0.03), (0.004, 0.045), (0.018, 0.047), (0.018, 0.06), (0, 0.062)], SCHWARZ, seg=8, center=(x, 0.085, 0.06))
        p.b("messing", x + 0.0, 0.115, 0.03, 0.008, 0.004, 0.06, MESSING, n=0)
    p.tube("plastik", [(-0.17, 0.12, -0.035), (-0.20, 0.22, 0.10)], 0.009, SCHWARZ, sides=7)
    p.blob("plastik", (-0.203, 0.235, 0.108), (0.018, 0.018, 0.018), "#c23a2a", seg=10, rings=6)
    p.lathe("plastik", [(0.012, 0), (0.012, 0.006), (0, 0.007)], "#c23a2a", seg=10, axis="z", center=(-0.15, 0.03, 0.169))
    p.lathe("plastik", [(0.012, 0), (0.012, 0.006), (0, 0.007)], "#3a9a4a", seg=10, axis="z", center=(-0.11, 0.03, 0.169))
    p.solid((0, 0.16, 0), (0.46, 0.32, 0.36))
    out.append(p)
    p = R("schuhmaschine", worn=0.7, grime=0.12)                                         # Ausputzmaschine 1,5 × 1,35 × 0,6 mit Bürsten und Schleifband
    p.b("altblech", 0, 0, 0.24, 1.46, 0.72, 0.46, "#4f6a5a", bevel=0.008)
    p.b("altblech", 0, 0.72, 0.16, 1.46, 0.44, 0.28, "#5a7766", bevel=0.010)
    p.b("altblech", 0, 1.15, 0.22, 1.50, 0.16, 0.40, "#5a7766", bevel=0.012)
    p.tube("stahl", [(-0.70, 0.95, 0.40), (0.70, 0.95, 0.40)], 0.013, STAHL, sides=8)
    for k in range(3):
        p.b("altblech", -0.66 + k * 0.66, 0.90, 0.33, 0.06, 0.10, 0.16, "#4a5f52", bevel=0.006)
    for k, (x, r, w, c, m) in enumerate(((-0.52, 0.10, 0.10, "#5a3a20", "stoff"), (-0.36, 0.09, 0.09, "#1f1a17", "stoff"), (-0.18, 0.085, 0.08, "#c8a878", "stoff"), (0.14, 0.095, 0.07, "#a86a3a", "matt"), (0.30, 0.095, 0.05, "#6a6e72", "matt"), (0.50, 0.10, 0.10, "#e0d8c8", "stoff"))):
        p.lathe(m, [(0.013, -w / 2), (r * 0.94, -w / 2), (r, -w / 4), (r, w / 4), (r * 0.94, w / 2), (0.013, w / 2)], c, seg=20, axis="x", center=(x, 0.95, 0.40))
    for k in range(3):
        p.b("matt", -0.45 + k * 0.45, 0.30, 0.4705, 0.40, 0.34, 0.002, "#3d5246", n=0)
        p.b("stahl", -0.45 + k * 0.45, 0.58, 0.478, 0.12, 0.014, 0.016, STAHL, bevel=0.004)
    for k in range(4):
        p.lathe("plastik", [(0.014, 0), (0.014, 0.010), (0, 0.012)], ["#c23a2a", "#3a9a4a", "#e8b53a", SCHWARZ][k], seg=10, axis="z", center=(0.45 + k * 0.06, 1.23, 0.418))
    glanz(p, "#fff0d0", (0, 1.147, 0.36), (1.2, 0.008, 0.05), 1.8)
    p.solid((0, 0.66, 0.24), (1.5, 1.32, 0.5))
    out.append(p)
    p = wand("absatzwand")                                                                  # Sohlen, Absätze, Schnürsenkel an Haken, 1,0 × 0,95
    p.b("lackholz", 0, 0, 0.008, 1.0, 0.95, 0.016, "#d8d2c2", bevel=0.003)
    from shapely.geometry import Point
    from shapely.ops import unary_union
    sohle = unary_union([Point(0, 0.06 + t * 0.018).buffer(0.034 - 0.012 * math.sin(t / 10 * 3.14) + 0.006 * (t > 6), 5) for t in range(11)]).simplify(0.002)
    for r in range(2):
        for q in range(8):
            alt = lage(p, (-0.42 + q * 0.12, 0.60 - r * 0.31, 0.0))
            p.b("stahl", 0, 0.262, 0.030, 0.004, 0.004, 0.032, CHROM, n=0)
            for t in range(3):
                p.plate("gummi" if (q + r) % 3 else "leder", sohle, 0.020 + t * 0.008, 0.027 + t * 0.008, ["#2a2622", "#a5713f", "#4a4038", "#1d1e20"][(q // 2 + r) % 4], bevel=0)
            p.place(*alt)
    for q in range(16):
        x = -0.45 + q * 0.06
        c = ["#1d1e20", "#6a4226", "#ece6d8", "#2a3a5a", "#a03028"][q // 2 % 5]
        p.b("stahl", x, 0.255, 0.028, 0.004, 0.004, 0.026, CHROM, n=0)
        for s in (-1, 1):
            p.tube("stoff_fein", [(x, 0.262, 0.030), (x + s * 0.009, 0.20, 0.032), (x + s * 0.007, 0.05, 0.032), (x, 0.035, 0.032)], 0.0035, c, sides=4)
        p.b("papier", x, 0.17, 0.030, 0.028, 0.035, 0.014, BUNT[q % 7], n=0)
    out.append(p)
    p = wand("gravuren")                                                                       # Schilder, Stempel, Pokal, 0,9 m
    for q in range(5):
        alt = lage(p, (-0.38 + q * 0.13, 0.055, -0.05), rot(0, -14))
        p.b("messing" if q % 2 else "chrom", 0, -0.052, 0, 0.115, 0.08 + 0.02 * (q % 2), 0.004, MESSING if q % 2 else CHROM, bevel=0.001)
        for t in range(2):
            p.b("matt", 0, 0.0 - t * 0.018, 0.0022, 0.07 - t * 0.02, 0.006, 0.0006, "#2a2622", n=0)
        p.box("nussbaum", (0, -0.03, -0.014), (0.10, 0.04, 0.026), NUSS, bevel=0.002)
        p.place(*alt)
    for q in range(6):
        p.lathe("nussbaum", [(0.014, 0), (0.014, 0.012), (0.008, 0.016), (0.007, 0.030), (0.014, 0.046), (0.012, 0.06), (0, 0.064)], ["#6a2a1c", SCHWARZ, "#2f4a6a"][q % 3], seg=10, center=(-0.36 + q * 0.055, 0, 0.07))
    for q, h in enumerate((0.24, 0.20, 0.17)):
        p.lathe("nussbaum", [(0.040, 0), (0.040, 0.03), (0, 0.031)], NUSS, seg=14, center=(0.26 + q * 0.085, 0, 0.02 - q * 0.02))
        p.lathe("messing", [(0.022, 0.03), (0.008, 0.045), (0.008, h * 0.48), (0.026, h * 0.62), (0.036, h), (0.033, h), (0.02, h * 0.64), (0, h * 0.6)], MESSING if q != 1 else CHROM, seg=16, center=(0.26 + q * 0.085, 0, 0.02 - q * 0.02))
    out.append(p)
    return out


def schuhe():
    out = []
    p = R("anprobebank", worn=0.5, grime=0.05)                                                     # Polsterbank 1,3 × 0,47 × 0,5 um die Mitte
    p.tint = True
    polster(p, (0, 0.41, 0), (1.30, 0.11, 0.48), "#8a4a3a", mat="stoff", dent=0.012, r=0.04)
    p.tint = False
    p.b("eiche", 0, 0.30, 0, 1.20, 0.06, 0.40, EICHE, bevel=0.005)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.tube("eiche", [(sx * 0.58, 0, sz * 0.19), (sx * 0.52, 0.32, sz * 0.15)], [0.014, 0.020], EICHE, sides=8)
    p.solid((0, 0.24, 0), (1.3, 0.48, 0.5))
    out.append(p)
    p = R("fussspiegel", worn=0.4, grime=0.03)                                                        # schräger Bodenspiegel 0,5 × 0,45
    from shopretail_amt import spiegelflaeche
    alt = lage(p, (0, 0.225, 0.02), rot(0, -22))
    p.b("eiche", 0, -0.23, -0.012, 0.52, 0.46, 0.024, EICHE, bevel=0.006)
    spiegelflaeche(p, 0.235, 0.205, 0.0012)
    p.place(*alt)
    p.box("eiche", (0, 0.17, -0.11), (0.05, 0.36, 0.018), EICHE, bevel=0.004, turn=rot(0, 18))
    p.solid((0, 0.22, 0), (0.52, 0.44, 0.24))
    out.append(p)
    for i in range(2):                                                                                  # einzelne Schuhe auf Ständern, 0,93 m
        p = wand("schuhauslage_%d" % i)
        for q in range(5):
            x = -0.37 + q * 0.185
            c = [["#6a4226", "#1d1e20", "#a5713f", "#7a2a2a", "#3a4a3a"], ["#e8e4da", "#c23a2e", "#2f6a9a", "#d8a03a", "#3f8a55"]][i][q]
            h = 0.0 if q % 2 else 0.05
            if h:
                p.b("lack", x, 0, 0, 0.13, h, 0.26, "#e6e0d4", bevel=0.004)
            schuh(p, ["halb", "turn"][i] , c, "#d8cdb8" if i == 0 else "#f4f2ec", (x, h - 0.0005, 0.0), dy=22)
        out.append(p)
    p = wand("schuhkartonwand")                                                                            # Kartons im Fach, 0,93 × 0,36 × 0,3
    for a in range(3):
        for b in range(3):
            k = (a * 2 + b * 5) % 6
            x, y = -0.31 + a * 0.31, b * 0.119
            p.b("karton", x, y, -0.004 * ((a + b) % 2), 0.300, 0.118, 0.28, ["#c8bda6", "#20242a", "#b5472e", "#e9e5da", "#2f5a78", "#8a7a3a"][k], bevel=0.003)
            p.b("karton", x, y + 0.085, -0.004 * ((a + b) % 2), 0.303, 0.034, 0.284, mix(["#c8bda6", "#20242a", "#b5472e", "#e9e5da", "#2f5a78", "#8a7a3a"][k], "#ffffff", 0.08), bevel=0.002)
            p.label("schuhkarton%d" % k, (x + 0.02, y + 0.044, 0.1412 - 0.004 * ((a + b) % 2)), (0.17, 0.073))
    out.append(p)
    return out


def tafeln():
    out = []
    for n, w in (("kosmetik", 0.62), ("nagel", 0.62), ("schluessel", 0.66), ("sonne", 0.66), ("druck", 0.62), ("waesche", 0.62)):
        p = wand("preistafel_" + n)
        rahmen(p, w, w * 1.364, t=0.022, d=0.022, color={"kosmetik": "#b8954a", "nagel": "#b8954a", "schluessel": SCHWARZ, "sonne": WEISS, "druck": SCHWARZ, "waesche": WEISS}[n], mat="lack", cell="preise_" + n, bevel=0.003)
        out.append(p)
    p = wand("farbkarte")
    p.b("papier", 0, -0.40, 0.003, 0.62, 0.80, 0.006, "#f4f0e4", n=0)
    p.label("farbkarte", (0, 0, 0.0066), (0.60, 0.78))
    out.append(p)
    p = wand("ohrtafel")
    rahmen(p, 0.60, 0.60, t=0.018, d=0.018, color=WEISS, mat="lack", cell="ohr", bevel=0.003)
    out.append(p)
    p = R("snackautomat", worn=0.4, grime=0.05)                                                                 # 0,85 × 1,85 × 0,75, Rückseite z = 0
    p.tint = True
    p.b("lack", 0, 0.03, 0.36, 0.85, 1.82, 0.72, "#2a4a6a", bevel=0.012)
    p.tint = False
    p.b("matt", 0, 0, 0.36, 0.78, 0.04, 0.62, "#1a1a1c", n=0)
    p.glow = 0.55
    p.label("snackschacht", (-0.11, 1.18, 0.7212), (0.56, 0.98))
    p.glow = 0.0
    glas(p, (-0.11, 1.18, 0.732), (0.60, 1.04, 0.006), 0.10)
    for s in (-1, 1):
        p.b("alu", -0.11 + s * 0.305, 0.65, 0.728, 0.022, 1.06, 0.022, STAHL, bevel=0.004)
        p.b("alu", -0.11, 1.18 + s * 0.52 - 0.011, 0.728, 0.63, 0.022, 0.022, STAHL, bevel=0.004)
    p.b("plastik", -0.11, 0.28, 0.722, 0.52, 0.20, 0.012, "#17181b", bevel=0.005)
    p.glow = 0.8
    p.label("bedienfeld", (0.32, 1.40, 0.7215), (0.16, 0.055))
    p.glow = 0.0
    p.b("plastik", 0.32, 1.06, 0.724, 0.14, 0.24, 0.014, "#26282c", bevel=0.004)
    p.b("stahl", 0.32, 0.90, 0.724, 0.12, 0.07, 0.012, STAHL, bevel=0.004)
    p.solid((0, 0.93, 0.36), (0.85, 1.85, 0.72))
    out.append(p)
    return out


BUILD = [dienst, schuhe, tafeln]
