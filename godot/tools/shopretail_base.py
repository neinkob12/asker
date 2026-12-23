"""Für alle Läden: Tafeln, Schilder, Uhren, Aushänge, Stühle, Hocker, Tische, Regale, Pflanzen, Kleinkram an der Wand (Auftrag 64).

Dinge für die Wand haben ihren Ursprung hinten in der Mitte (z = 0 ist die Wand, vorn +z); alles andere steht auf y = 0.
"""
import math

import numpy as np

from shopretail_dock import Angedockt
from shopretail_kit import R, arc3, disc, mix, rot, rrect, seed

OAK, WALNUT, BLACK, STEEL = "#b98d5c", "#6a4630", "#1d1e20", "#b9bdc1"


# ------------------------------------------------------------------------------------------------ Tafeln und Schilder
def wall(name, **kw):
    kw.setdefault("ao", 0.06)
    return R(name, ground=False, **kw)


def leuchttafel(name, cells, w=0.98, h=0.64, glow=0.85):
    """Menütafel als Leuchtkasten: schmaler Alurahmen, das Bild leuchtet; zwei Haltewinkel und ein Kabel nach oben. Ursprung: Mitte hinten."""
    p = wall(name, worn=0.3)
    n = len(cells)
    for i, c in enumerate(cells):
        x = (i - (n - 1) / 2) * (w + 0.015)
        p.box("lack", (x, 0, 0.035), (w, h, 0.05), "#26282b", bevel=0.006)
        if i:                                                 # Verbindungslasche zum Nachbarkasten
            p.box("eisen", (x - w / 2 - 0.0075, 0, 0.03), (0.05, 0.10, 0.012), "#55585b", bevel=0)
        for sx in (-1, 1):
            p.box("stahl", (x + sx * (w / 2 - 0.009), 0, 0.062), (0.018, h, 0.008), "#a9adb1", bevel=0.002)
            p.box("stahl", (x, sx * (h / 2 - 0.009), 0.062), (w, 0.018, 0.008), "#a9adb1", bevel=0.002)
        p.glow = glow
        p.label(c, (x, 0, 0.0615), (w - 0.034, h - 0.034))
        p.glow = 0.0
        p.box("eisen", (x - w * 0.3, h / 2 + 0.02, 0.02), (0.03, 0.05, 0.004), "#55585b", bevel=0.001)
        p.box("eisen", (x + w * 0.3, h / 2 + 0.02, 0.02), (0.03, 0.05, 0.004), "#55585b", bevel=0.001)
    p.tube("gummi", [(w * 0.4, h / 2, 0.02), (w * 0.41, h / 2 + 0.1, 0.012), (w * 0.4, h / 2 + 0.3, 0.008)], 0.004, "#1a1a1a", sides=5)
    return p


def kreidetafel(cell, w=0.6, h=0.8):
    """Schiefertafel im Holzrahmen mit Ablage, Kreidestücken und Schwamm."""
    p = wall("kreide_" + cell, worn=0.7)
    p.box("matt", (0, 0, 0.012), (w - 0.02, h - 0.02, 0.018), "#22282a", n=0)
    p.label("kreide_" + cell, (0, 0, 0.0225), (w - 0.07, h - 0.07))
    for s in (-1, 1):
        p.box("altholz", (s * (w / 2 - 0.02), 0, 0.02), (0.045, h, 0.034), "#8a6240", bevel=0.006)
        p.box("altholz", (0, s * (h / 2 - 0.02), 0.021), (w - 0.082, 0.045, 0.032), "#8a6240", bevel=0.006)
    p.box("altholz", (0, -h / 2 - 0.004, 0.045), (w * 0.8, 0.012, 0.055), "#8a6240", bevel=0.003)
    for i, c in enumerate(("#f2f0e6", "#f4d98a", "#e7a6a0")):
        p.lathe("papier", [(0.005, 0), (0.005, 0.045 - i * 0.012), (0, 0.045 - i * 0.012)], c, seg=8, axis="x", center=(-0.12 + i * 0.06, -h / 2 + 0.007, 0.05 + 0.004 * i))
    p.box("stoff", (w * 0.28, -h / 2 + 0.017, 0.048), (0.07, 0.028, 0.04), "#cdbf8f", bevel=0.006)
    return p


def aufsteller(cell):
    """Klappaufsteller mit Kreidetafel auf beiden Seiten."""
    p = R("aufsteller_" + cell, worn=0.8)
    for yaw in (0, 180):
        p.place((0, -0.0345, 0), rot(yaw) @ rot(0, -9))
        z = 0.16
        p.box("matt", (0, 0.56, z), (0.52, 0.78, 0.012), "#22282a", n=0)
        p.label("kreide_" + cell, (0, 0.56, z + 0.0065), (0.50, 0.68))
        for s in (-1, 1):
            p.box("altholz", (s * 0.275, 0.52, z), (0.04, 1.02, 0.024), "#74513a", bevel=0.005)
        for y in (0.16, 0.97):
            p.box("altholz", (0, y, z), (0.52, 0.045, 0.022), "#74513a", bevel=0.005)
    p.place()
    for s in (-1, 1):
        p.lathe("messing", [(0.008, 0), (0.008, 0.05), (0, 0.05)], "#a88a4a", seg=8, axis="x", center=(s * 0.2 - 0.025, 0.978, 0))
        p.tube("eisen", [(s * 0.29, 0.385, 0.09), (s * 0.292, 0.325, 0.0), (s * 0.29, 0.385, -0.09)], 0.002, "#8a8c8e", sides=4)
    p.solid((0, 0.5, 0), (0.58, 1.0, 0.4))
    return p


def schild(cell, w=0.34):
    """Kleines Schild mit Bild, auf vier Abstandshaltern."""
    h = w * 78 / 279
    p = wall("schild_" + cell, worn=0.2, ao=0.03)
    p.box("plastik", (0, 0, 0.012), (w, h, 0.006), "#e9e7e0", bevel=0.002)
    p.label("schild_" + cell, (0, 0, 0.0155), (w - 0.006, h - 0.006))
    for x in (-1, 1):
        for y in (-1, 1):
            p.lathe("chrom", [(0.006, 0), (0.006, 0.016), (0.004, 0.018), (0, 0.018)], "#c9ccce", seg=8, axis="z", center=(x * (w / 2 - 0.014), y * (h / 2 - 0.014), 0))
    return p


def haengeschild(cell, w=0.62):
    """Bereichsschild an zwei Drähten von der Decke, beidseitig. Ursprung: Unterkante der Decke (y = 0 oben)."""
    h = w * 78 / 279
    p = R("haenge_" + cell, ground=False, worn=0.3, ao=0.03)
    y = -0.45 - h / 2
    p.box("lack", (0, y, 0), (w, h, 0.02), "#2a2622", bevel=0.004)
    for yaw in (0, 180):
        p.label("schild_" + cell, tuple(rot(yaw) @ (0, 0, 0.0108) + (0, y, 0)), (w - 0.012, h - 0.012), turn=rot(yaw))
    for s in (-1, 1):
        p.tube("stahl", [(s * w * 0.4, y + h / 2, 0), (s * w * 0.4, 0, 0)], 0.0016, "#8d9093", sides=4)
        p.lathe("stahl", [(0, -0.013), (0.012, -0.012), (0.014, 0)], "#8d9093", seg=8, center=(s * w * 0.4, 0, 0))
    return p


def plakat(i, rahmen):
    """Plakat 42 x 62 cm: gerahmt hinter Leiste oder mit Klebeband an der Wand, eine Ecke steht ab."""
    p = wall("plakat_%02d" % i, worn=0.4)
    w, h = 0.42, 0.617
    if rahmen:
        p.box("matt", (0, 0, 0.008), (w + 0.02, h + 0.02, 0.012), "#151515", n=0)
        p.label("plakat%02d" % i, (0, 0, 0.0146), (w, h))
        for s in (-1, 1):
            p.box("lack", (s * (w / 2 + 0.012), 0, 0.012), (0.024, h + 0.048, 0.022), "#26262a", bevel=0.004)
            p.box("lack", (0, s * (h / 2 + 0.012), 0.012), (w, 0.024, 0.022), "#26262a", bevel=0.004)
        return p
    paper(p, "plakat%02d" % i, w, h, seed("plakat %d" % i))
    return p


def paper(p, cell, w, h, rng, tape=True, at=(0, 0), tilt=0.0):
    """Papier an der Wand: leicht gewellt, eine Ecke steht ab, Klebeband an den Ecken."""
    p.place((at[0], at[1], 0), rot(0, 0, tilt))
    nx, ny = 3, 4
    curl = int(rng.integers(0, 2))
    z = lambda i, j: 0.003 + 0.0025 * math.sin(i * 2.1 + j * 1.7) + (0.022 * (h / 0.6) if (i, j) == ((0, 0) if curl else (nx, 0)) else 0.0)
    P = lambda i, j: (-w / 2 + w * i / nx, -h / 2 + h * j / ny, max(z(i, j), 0.002))
    for i in range(nx):
        for j in range(ny):
            p.quad(cell, [P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)], (i / nx, 1 - (j + 1) / ny, (i + 1) / nx, 1 - j / ny))
    if tape:
        for sx in (-1, 1):
            for sy in (-1, 1):
                if sy < 0 and (sx < 0) == bool(curl):
                    continue
                p.box("papier", (sx * (w / 2 - 0.012), sy * (h / 2 - 0.008), 0.0075), (0.05, 0.018, 0.0006), "#d8cfae", n=0, turn=rot(0, 0, 45 * sx * sy + rng.uniform(-9, 9)))
    p.place()


def aushaenge():
    """Schwarzes Brett aus Kork mit Holzrahmen, Zetteln, Reißzwecken und Kalender; dazu einzelne Zettel."""
    out = []
    p = wall("pinnwand", worn=0.6)
    p.box("kork", (0, 0, 0.012), (0.96, 0.68, 0.016), "#ffffff", n=0)
    for s in (-1, 1):
        p.box("altholz", (s * 0.49, 0, 0.016), (0.03, 0.74, 0.03), "#9a7048", bevel=0.005)
        p.box("altholz", (0, s * 0.355, 0.016), (0.95, 0.03, 0.03), "#9a7048", bevel=0.005)
    r = seed("pinnwand")
    spots = [(-0.36, 0.16), (-0.15, 0.19), (0.06, 0.14), (0.28, 0.17), (-0.32, -0.15), (-0.08, -0.14), (0.14, -0.17), (0.36, -0.13)]
    for i, (x, y) in enumerate(spots):
        t = r.uniform(-6, 6)
        p.place((x, y, 0.0215 + 0.0006 * (i % 3)), rot(0, float(r.uniform(-1.2, 0)), t))
        p.label("zettel%d" % i, (0, 0, 0), (0.18, 0.236))
        p.lathe("plastik", [(0.004, 0), (0.0035, 0.006), (0.007, 0.007), (0.006, 0.010), (0, 0.0105)], ["#c9302a", "#2a62b0", "#e0b030", "#2f8f4a"][i % 4], seg=8, axis="z", center=(0, 0.105, 0))
    p.place()
    out.append(p)
    for i in range(8):
        p = wall("zettel_%d" % i, worn=0)
        paper(p, "zettel%d" % i, 0.18, 0.236, seed("z%d" % i), tilt=seed("zt%d" % i).uniform(-4, 4))
        out.append(p)
    p = wall("kalender", worn=0)
    p.box("papier", (0, 0, 0.006), (0.20, 0.225, 0.010), "#e9e6da", bevel=0.001)
    p.label("kalender", (0, 0, 0.0116), (0.19, 0.215))
    p.box("lack", (0, 0.115, 0.007), (0.205, 0.016, 0.014), "#8a2a24", bevel=0.003)
    p.tube("eisen", [(-0.03, 0.12, 0.004), (0, 0.15, 0.004), (0.03, 0.12, 0.004)], 0.0012, "#777777", sides=4)
    out.append(p)
    for i in range(4):
        p = wall("zeiten_%d" % i, worn=0.2)
        p.box("glas", (0, 0, 0.012), (0.26, 0.32, 0.005), "#dfeef0", bevel=0.001)
        p.label("zeiten%d" % i, (0, 0, 0.008), (0.23, 0.287))
        for x in (-1, 1):
            for y in (-1, 1):
                p.lathe("chrom", [(0.007, 0), (0.007, 0.018), (0, 0.019)], "#c9ccce", seg=8, axis="z", center=(x * 0.12, y * 0.15, 0))
        out.append(p)
    return out


def uhr(i):
    """Wanduhr 30 cm mit gewölbtem Glas, Zeiger als eigene Teile (steht auf 10 nach 10 oder ähnlich)."""
    p = wall("uhr_%d" % i, worn=0.3)
    ring = ["#2a2c2f", "#7a5432", "#b9bdc1", "#a83028"][i]
    mat = ["lack", "nussbaum", "stahl", "lack"][i]
    p.lathe(mat, [(0.150, 0), (0.155, 0.012), (0.155, 0.034), (0.148, 0.044), (0.138, 0.040), (0.136, 0.018)], ring, seg=36, axis="z")
    p.sheet("matt", disc(0.138, 32), 0.015, "#f2efe6")
    p.round_label("uhr%d" % i, 0.131, 0.0165)
    c = "#f0eee8" if i == 2 else "#191a1c"
    hh, mm = [(10, 9), (4, 38), (7, 21), (2, 52)][i]
    for a, l, w, z, col in ((-(hh + mm / 60) * 30, 0.066, 0.011, 0.020, c), (-mm * 6, 0.100, 0.008, 0.0235, c), (-200 - 40 * i, 0.108, 0.0025, 0.0265, "#c9302a")):
        t = rot(0, 0, a)
        p.box("lack", tuple(t @ (0, l / 2 - 0.012, z)), (w, l + 0.024, 0.0022), col, n=0, turn=t)
    p.lathe("chrom", [(0.008, 0.018), (0.008, 0.029), (0, 0.030)], "#999999", seg=12, axis="z")
    p.alpha = 0.06
    p.lathe("glas", [(0.137, 0.034), (0.09, 0.041), (0.0, 0.044)], "#eaf4f6", seg=24, axis="z")
    return p


def bild(i):
    """Gerahmtes Bild 60 x 45 mit Passepartout."""
    p = wall("bild_%d" % i, worn=0.45)
    c, m = [("#2a2826", "lack"), ("#8a6240", "nussbaum"), ("#c9b27a", "messing"), ("#e4e0d6", "lack")][i % 4]
    p.box("matt", (0, 0, 0.007), (0.6, 0.46, 0.012), "#efebe0", n=0)
    p.label("bild%d" % i, (0, 0, 0.0136), (0.50, 0.376))
    for s in (-1, 1):
        p.box(m, (s * 0.305, 0, 0.014), (0.03, 0.50, 0.028), c, bevel=0.007, n=2)
        p.box(m, (0, s * 0.235, 0.014), (0.58, 0.03, 0.028), c, bevel=0.007, n=2)
    p.alpha = 0.04
    p.box("glas", (0, 0, 0.019), (0.58, 0.44, 0.002), "#eaf4f6", n=0)
    return p


def bildschirm(i, w=1.0):
    """Flachbildschirm an der Wandhalterung (auch als Menütafel): dünner Rand, leuchtendes Bild, Kabel."""
    p = wall("bildschirm_%d" % i, worn=0)
    h = w * 0.563
    p.box("plastik", (0, 0, 0.055), (w, h, 0.028), "#17181a", bevel=0.006)
    p.box("eisen", (0, 0, 0.022), (0.22, 0.2, 0.04), "#2a2c2e", bevel=0.004)
    p.glow = 1.0
    p.label("tv%d" % i, (0, 0.004, 0.0698), (w - 0.022, h - 0.030))
    p.glow = 2.0
    p.box("licht", (w * 0.45, -h / 2 + 0.006, 0.0695), (0.006, 0.003, 0.001), "#ff3a2a", n=0)
    p.glow = 0.0
    p.tube("gummi", [(0.05, -h / 2 + 0.02, 0.045), (0.06, -h / 2 - 0.12, 0.012), (0.055, -h / 2 - 0.35, 0.008)], 0.004, "#141414", sides=5)
    return p


def preise():
    """Preisschild auf Klammerfuß (steht), Preisschiene fürs Regal (1 m, Ursprung Mitte hinten), Preis an der Schnur."""
    out = []
    for i in range(24):
        p = R("preis_%02d" % i, worn=0, ao=0.02)
        p.box("plastik", (0, 0.004, 0), (0.05, 0.008, 0.024), "#20262a", bevel=0.002)
        p.label("preis%02d" % i, (0, 0.036, 0.001), (0.090, 0.057), turn=rot(0, -8))
        p.flat4("papier", [(0.045, 0.008, 0.0045), (-0.045, 0.008, 0.0045), (-0.045, 0.0645, -0.0035), (0.045, 0.0645, -0.0035)], "#e4e0d4")
        out.append(p)
    for i in range(6):
        p = wall("schiene_%d" % i, worn=0)
        p.flat4("plastik", [(-0.49, -0.02, 0.012), (0.49, -0.02, 0.012), (0.49, 0.02, 0.003), (-0.49, 0.02, 0.003)], "#d9dcdc")
        q = 0.0165
        p.quad("schiene%d" % i, [(-0.485, -q, 0.0122), (0.485, -q, 0.0122), (0.485, q, 0.0042), (-0.485, q, 0.0042)])
        p.alpha = 0.10
        p.flat4("glas", [(-0.49, -0.019, 0.0145), (0.49, -0.019, 0.0145), (0.49, 0.019, 0.0065), (-0.49, 0.019, 0.0065)], "#eaf4f6")
        out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Sitzen
def stuhl_holz():
    """Kaffeehausstuhl aus gebogenem Holz: runder Sitz mit Geflecht, durchgehender Lehnenbogen, Fußring."""
    p = R("stuhl_holz", worn=0.9)
    p.tint = True
    c = "#8a5a36"
    p.lathe("eiche", [(0.171, 0.462), (0.17, 0.445), (0.205, 0.447), (0.212, 0.458), (0.205, 0.47), (0.17, 0.472), (0.171, 0.460)], c, seg=28)
    p.tint = False
    p.lathe("geflecht", [(0, 0.452), (0.1715, 0.452), (0.1715, 0.462), (0, 0.4615)], "#d9b980", seg=28)
    p.tint = True
    pts = [(-0.175, 0.0, -0.215), (-0.170, 0.25, -0.185), (-0.165, 0.46, -0.165), (-0.172, 0.66, -0.205), (-0.150, 0.80, -0.240), (-0.08, 0.875, -0.257), (0.0, 0.892, -0.262)]
    pts += [(-x, y, z) for x, y, z in reversed(pts[:-1])]
    p.tube("nussbaum", smooth(pts, 3), 0.0145, c, sides=8)
    inner = [(-0.10, 0.462, -0.165), (-0.105, 0.60, -0.190), (-0.085, 0.72, -0.222), (0.0, 0.775, -0.238), (0.085, 0.72, -0.222), (0.105, 0.60, -0.190), (0.10, 0.462, -0.165)]
    p.tube("nussbaum", smooth(inner, 3), 0.0105, c, sides=7)
    for s in (-1, 1):
        p.tube("nussbaum", smooth([(s * 0.15, 0.45, 0.12), (s * 0.165, 0.25, 0.15), (s * 0.185, 0.0, 0.185)], 3), [0.017] * 4 + [0.014] * 3, c, sides=8)
    ring = [(0.206 * math.sin(a * math.pi / 10), 0.235, 0.206 * math.cos(a * math.pi / 10)) for a in range(21)]
    p.tube("nussbaum", ring, 0.0085, c, sides=6, cap=False)
    p.solid((0, 0.45, -0.02), (0.42, 0.9, 0.46))
    return p


def smooth(pts, n):
    """Weiche Kurve durch die Punkte (Catmull-Rom), n Stücke je Abschnitt."""
    import numpy as np
    q = [np.array(p, float) for p in pts]
    q = [2 * q[0] - q[1]] + q + [2 * q[-1] - q[-2]]
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(q[-2])]


def _sheet_y(self, mat, r, y, color, up=True, seg=24):
    from shopkit import MATS
    pos = [(0, y, 0)] + [(r * math.sin(2 * math.pi * k / seg), y, r * math.cos(2 * math.pi * k / seg)) for k in range(seg)]
    self.add(mat, pos, [(0, 1 if up else -1, 0)] * len(pos), [(0, k + 1, (k + 1) % seg + 1) for k in range(seg)], color)


R.sheet_y = _sheet_y


def stuhl_bistro():
    """Eisenstuhl fürs Bistro: Flacheisen, Lattensitz, abgeblätterter Lack."""
    p = R("stuhl_bistro", worn=1.0)
    p.tint = True
    c = "#3f6b58"
    for i in range(6):
        p.box("altlack", (0, 0.452, -0.165 + i * 0.066), (0.40, 0.014, 0.052), c, bevel=0.004)
    for s in (-1, 1):
        p.tube("altlack", smooth([(s * 0.19, 0.0, 0.20), (s * 0.185, 0.44, -0.17)], 1), 0.011, c, sides=8)
        p.tube("altlack", smooth([(s * 0.175, 0.0, -0.24), (s * 0.18, 0.44, 0.17)], 1), 0.011, c, sides=8)
        p.tube("altlack", smooth([(s * 0.185, 0.44, -0.17), (s * 0.182, 0.62, -0.205), (s * 0.175, 0.83, -0.25)], 3), 0.011, c, sides=8)
        p.tube("altlack", [(s * 0.186, 0.44, -0.17), (s * 0.186, 0.44, 0.18)], 0.010, c, sides=6)
        p.lathe("chrom", [(0.010, -0.006), (0.010, 0.006)], "#777777", seg=8, axis="x", center=(s * 0.194, 0.235, 0.0))
    for y, z in ((0.80, -0.243), (0.70, -0.221)):
        p.box("altlack", (0, y, z), (0.36, 0.055, 0.012), c, bevel=0.004, turn=rot(0, -10))
    p.solid((0, 0.42, -0.02), (0.42, 0.84, 0.46))
    return p


def stuhl_schale():
    """Schalenstuhl aus Kunststoff auf Stahlrohr (Wartezimmer, Imbiss, Waschsalon)."""
    import numpy as np
    p = R("stuhl_schale", worn=0.4)
    p.tint = True
    c = "#c9552e"
    prof = [(0.215, 0.435), (0.12, 0.425), (0.0, 0.424), (-0.10, 0.430), (-0.165, 0.455), (-0.20, 0.52), (-0.222, 0.62), (-0.245, 0.74), (-0.258, 0.815)]
    pos, nrm, tri = [], [], []
    nu = 8
    for z, y in prof:
        t = (y - 0.424) / 0.39
        half = 0.215 - 0.045 * max(0, t - 0.6) - (0.012 if z > 0.2 else 0)
        for k in range(nu + 1):
            u = -1 + 2 * k / nu
            lift = 0.030 * abs(u) ** 3
            back = 0.035 * abs(u) ** 3 * min(1, max(0, t) * 2.2)
            pos.append((half * u, y + lift * (1 - min(1, t * 2)), z + back))
    pos = np.array(pos)
    m = nu + 1
    for i in range(len(prof) - 1):
        for k in range(nu):
            a = i * m + k
            tri += [(a, a + 1, a + m + 1), (a, a + m + 1, a + m)]
    tri = np.array(tri)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    n = np.zeros_like(pos)
    for k in range(3):
        np.add.at(n, tri[:, k], g)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    if n[4][1] < 0:
        n = -n
    p.add("plastik", pos, n, tri, c)
    p.add("plastik", pos - n * 0.006, -n, tri, c)
    p.tint = False
    for s in (-1, 1):
        p.tube("stahl", smooth([(s * 0.21, 0.0, 0.20), (s * 0.17, 0.41, 0.13), (s * 0.165, 0.415, 0.10), (s * 0.165, 0.415, -0.09), (s * 0.17, 0.41, -0.12), (s * 0.20, 0.0, -0.22)], 2), 0.0095, STEEL, sides=8)
        for z in (0.20, -0.22):
            p.lathe("gummi", [(0.013, 0), (0.013, 0.018), (0.010, 0.022)], "#1b1b1b", seg=8, center=(s * (0.21 if z > 0 else 0.20), 0, z))
    p.tube("stahl", [(-0.165, 0.408, 0.03), (0.165, 0.408, 0.03)], 0.008, STEEL, sides=6)
    p.solid((0, 0.42, -0.02), (0.44, 0.84, 0.46))
    return p


def polster(p, c, size, color, mat="altleder", dent=0.012, seg=5, r=0.03, turn=None):
    """Polster mit gewölbter, durchgesessener Oberseite und Keder. `c` = Mitte."""
    import numpy as np
    x, y, z = size
    p.box(mat, c, (x, y, z), color, bevel=min(r, y * 0.45), n=3, turn=turn)
    e = np.eye(3) if turn is None else turn
    nx = seg
    pos, nrm, tri = [], [], []
    for i in range(nx + 1):
        for k in range(nx + 1):
            u, v = -1 + 2 * i / nx, -1 + 2 * k / nx
            f = (1 - u ** 4) * (1 - v ** 4)
            h = dent * (1.4 * f - 1.7 * math.exp(-(u * u + v * v) * 3.0) * f)
            pos.append((u * (x / 2 - r * 0.9), y / 2 + h + 0.0008, v * (z / 2 - r * 0.9)))
            nrm.append((-h * u * 2, 1, -h * v * 2))
    for i in range(nx):
        for k in range(nx):
            a = i * (nx + 1) + k
            tri += [(a, a + 1, a + nx + 2), (a, a + nx + 2, a + nx + 1)]
    p.add(mat, np.array(pos) @ e.T + np.asarray(c, float), np.array(nrm) @ e.T, tri, color)
    for sy in (-1, 1):
        path = [(sx * (x / 2 - 0.004), sy * (y / 2 - r * 0.7), sz * (z / 2 - 0.004)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))]
        p.tube("altleder" if mat == "altleder" else mat, [tuple(np.array(q) @ e.T + np.asarray(c, float)) for q in path], 0.004, mix(color, "#000000", 0.25), sides=5, cap=False)


def hocker():
    """Dreibeiniger Holzhocker."""
    p = R("hocker", worn=1.0)
    p.lathe("eiche", [(0, 0.43), (0.155, 0.43), (0.168, 0.437), (0.168, 0.455), (0.158, 0.463), (0.10, 0.458), (0, 0.456)], "#a67a4c", seg=24)
    for k in range(3):
        a = math.radians(k * 120 + 30)
        s, c = math.sin(a), math.cos(a)
        p.tube("nussbaum", [(s * 0.17, 0, c * 0.17), (s * 0.10, 0.44, c * 0.10)], [0.012, 0.017], "#8f6238", sides=8)
        b = math.radians(k * 120 + 150)
        p.tube("nussbaum", [(s * 0.142, 0.17, c * 0.142), (math.sin(b) * 0.142, 0.17, math.cos(b) * 0.142)], 0.008, "#8f6238", sides=6)
    p.solid((0, 0.23, 0), (0.32, 0.46, 0.32))
    return p


def barhocker(polst):
    p = R("barhocker" if polst else "barhocker_holz", worn=0.9)
    if polst:
        p.lathe("chrom", [(0.21, 0), (0.21, 0.006), (0.19, 0.014), (0.05, 0.03), (0.028, 0.045), (0.028, 0.40), (0.02, 0.41), (0.02, 0.68)], "#c4c8cb", seg=28)
        ring = np.linspace(0, 2 * math.pi, 9)                 # Fußring rundum geschlossen, vier Speichen zur Säule
        p.lathe("chrom", [(0.17 + 0.010 * math.cos(t), 0.27 + 0.010 * math.sin(t)) for t in ring], "#c4c8cb", seg=28)
        for a in (0, 90, 180, 270):
            s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
            p.tube("chrom", [(0.02 * s, 0.27, 0.02 * c), (0.17 * s, 0.27, 0.17 * c)], 0.007, "#c4c8cb", sides=6)
        p.tint = True
        c = "#8a2a26"
        p.lathe("altleder", [(0, 0.678), (0.15, 0.68), (0.180, 0.69), (0.190, 0.715), (0.186, 0.74), (0.165, 0.757), (0.11, 0.757), (0, 0.748)], c, seg=28)
        p.tint = False
        p.lathe("chrom", [(0.182, 0.692), (0.193, 0.697), (0.193, 0.712), (0.187, 0.715)], "#c4c8cb", seg=28)
        p.lathe("altleder", [(0.013, 0.7495), (0.011, 0.753), (0, 0.754)], "#5c1c19", seg=10)
    else:
        p.lathe("eiche", [(0, 0.725), (0.15, 0.725), (0.165, 0.732), (0.165, 0.75), (0.155, 0.758), (0.09, 0.752), (0, 0.75)], "#9a6e44", seg=24)
        p.legs4("nussbaum", 0.18, 0.18, 0.735, 0.016, "#7c5534", splay=0.07)
        for y, f in ((0.20, 0.052), (0.42, 0.032)):
            e = 0.09 + f
            for q in range(4):
                a, b = [(-e, -e), (e, -e), (e, e), (-e, e)][q], [(e, -e), (e, e), (-e, e), (-e, -e)][q]
                p.tube("stahl" if y < 0.3 else "nussbaum", [(a[0], y, a[1]), (b[0], y, b[1])], 0.008, "#9a9da0" if y < 0.3 else "#7c5534", sides=6)
    p.solid((0, 0.37, 0), (0.36, 0.74, 0.36))
    return p


def sessel():
    """Lederner Lesesessel: durchgesessenes Kissen, abgeriebene Armlehnen, Messingnägel."""
    p = R("sessel", worn=0.9, grime=0.2)
    p.tint = True
    c = "#7a4128"
    for s in (-1, 1):
        p.box("altleder", (s * 0.335, 0.33, 0.02), (0.13, 0.36, 0.70), c, bevel=0.05, n=3)
        p.lathe("altleder", [(0.0, -0.355), (0.06, -0.35), (0.078, -0.335), (0.078, 0.335), (0.06, 0.35), (0.0, 0.355)], c, seg=16, axis="z", center=(s * 0.345, 0.52, 0.02))
    p.box("altleder", (0, 0.24, 0.0), (0.56, 0.18, 0.66), mix(c, "#000000", 0.2), bevel=0.02)
    polster(p, (0, 0.40, 0.06), (0.53, 0.15, 0.58), c, dent=0.022, r=0.045)
    p.box("altleder", (0, 0.62, -0.30), (0.62, 0.66, 0.17), c, bevel=0.07, n=3, turn=rot(0, -10))
    for x in (-0.15, 0.15):
        for y in (0.62, 0.78):
            p.lathe("altleder", [(0.012, 0), (0.010, 0.004), (0, 0.005)], mix(c, "#000000", 0.35), seg=8, axis="z", center=(x, y, -0.213 - (y - 0.62) * 0.176))
    p.tint = False
    for s in (-1, 1):
        for k in range(9):
            a = math.radians(-60 + k * 37)
            p.lathe("messing", [(0.006, 0), (0.004, 0.003), (0, 0.004)], "#b8954a", seg=6, axis="z", center=(s * 0.345 + 0.062 * math.sin(a), 0.52 + 0.062 * math.cos(a), 0.368))
        for z in (0.29, -0.30):
            p.lathe("nussbaum", [(0.014, 0), (0.02, 0.05), (0.028, 0.10), (0.028, 0.16)], "#4a2e1c", seg=10, center=(s * 0.30, 0, z))
    p.solid((0, 0.45, -0.02), (0.84, 0.9, 0.80))
    return p


def bank_wart():
    """Wartebank: drei Polstersitze auf Stahlträger."""
    p = R("wartebank", worn=0.6, grime=0.15)
    p.box("stahl", (0, 0.36, -0.02), (1.62, 0.05, 0.06), "#9a9ea2", bevel=0.006)
    for s in (-1, 1):
        p.box("stahl", (s * 0.55, 0.19, -0.02), (0.05, 0.32, 0.05), "#9a9ea2", bevel=0.006)
        p.box("stahl", (s * 0.55, 0.018, -0.0), (0.06, 0.03, 0.52), "#9a9ea2", bevel=0.010)
    p.tint = True
    c = "#3a5a78"
    for i in range(3):
        x = (i - 1) * 0.54
        polster(p, (x, 0.425, 0.02), (0.50, 0.075, 0.48), c, dent=0.014, r=0.028)
        polster(p, (x, 0.68, -0.245), (0.50, 0.06, 0.38), c, dent=0.008, r=0.024, turn=rot(0, 80))
    p.tint = False
    for x in (-0.81, 0.81):
        p.tube("stahl", smooth([(x, 0.36, 0.0), (x, 0.60, 0.02), (x, 0.63, 0.06), (x, 0.63, 0.22)], 3), 0.011, "#9a9ea2", sides=8)
        p.box("nussbaum", (x, 0.645, 0.10), (0.045, 0.022, 0.27), "#4a3322", bevel=0.008, n=2)
    for i in range(3):
        p.box("stahl", ((i - 1) * 0.54, 0.52, -0.235), (0.05, 0.30, 0.012), "#9a9ea2", bevel=0.003, turn=rot(0, -10))
    p.solid((0, 0.44, -0.04), (1.66, 0.88, 0.58))
    return p


def bank_holz():
    """Holzbank 1,2 m mit Lattensitz."""
    p = R("bank_holz", worn=1.0, grime=0.2)
    for i in range(4):
        p.box("altholz", (0, 0.44, -0.135 + i * 0.09), (1.2, 0.028, 0.08), "#a5784a", bevel=0.006)
    for s in (-1, 1):
        for z in (-0.12, 0.12):
            p.box("altholz", (s * 0.5, 0.213, z), (0.05, 0.426, 0.05), "#8a6038", bevel=0.006)
        p.box("altholz", (s * 0.5, 0.40, 0), (0.04, 0.05, 0.34), "#8a6038", bevel=0.005)
    p.box("altholz", (0, 0.12, 0), (0.99, 0.04, 0.03), "#8a6038", bevel=0.005)
    for s in (-1, 1):
        p.box("altholz", (s * 0.5, 0.12, 0), (0.035, 0.05, 0.20), "#8a6038", bevel=0.004)
    for s in (-1, 1):
        for i in range(4):
            p.lathe("stahl", [(0.006, 0), (0.004, 0.002), (0, 0.0022)], "#77797c", seg=6, center=(s * 0.5, 0.454, -0.135 + i * 0.09))
    p.solid((0, 0.23, 0), (1.2, 0.46, 0.36))
    return p


# ------------------------------------------------------------------------------------------------ Tische
def tisch_rund():
    """Bistrotisch 70 cm, Marmorplatte mit Messingrand auf Gussfuß."""
    p = R("tisch_rund", worn=0.6)
    p.lathe("marmor", [(0.0, 0.722), (0.33, 0.722), (0.345, 0.727), (0.345, 0.741), (0.337, 0.748), (0.0, 0.748)], "#dcd8d0", seg=36)
    p.lathe("messing", [(0.342, 0.725), (0.350, 0.728), (0.350, 0.741), (0.342, 0.7445)], "#a8884a", seg=36)
    p.lathe("eisen", [(0.12, 0.7235), (0.10, 0.70), (0.035, 0.66), (0.024, 0.55), (0.030, 0.42), (0.022, 0.30), (0.036, 0.16), (0.05, 0.10), (0.05, 0.07)], "#2b2c2e", seg=16)
    for k in range(4):
        t = rot(k * 90 + 45)
        pts = [tuple(t @ q) for q in ((0, 0.10, 0.03), (0, 0.105, 0.12), (0, 0.06, 0.21), (0, 0.018, 0.27))]
        p.tube("eisen", smooth(pts, 2), [0.026, 0.025, 0.023, 0.021, 0.019, 0.018, 0.017], "#2b2c2e", sides=8)
        q = t @ (0, 0, 0.27)
        p.lathe("eisen", [(0.022, 0), (0.022, 0.012), (0.016, 0.02), (0, 0.02)], "#2b2c2e", seg=10, center=(q[0], 0, q[2]))
    p.solid((0, 0.37, 0), (0.62, 0.74, 0.62))
    return p


def tisch_holz(name, w, d, h=0.75, farbe="#a87b4e"):
    """Holztisch mit Brettern, Zarge und vier Beinen; Kerben und blanke Kanten."""
    p = R(name, worn=1.0, grime=0.22, split=0.0)
    n = max(3, round(d / 0.16))
    s = d / n
    for i in range(n):
        p.box("altholz", (0, h - 0.016, -d / 2 + (i + 0.5) * s), (w, 0.032, s - 0.0025), mix(farbe, "#6a4628", 0.12 * ((i * 7) % 3)), bevel=0.005)
    for z in (-1, 1):
        p.box("altholz", (0, h - 0.077, z * (d / 2 - 0.055)), (w - 0.14, 0.09, 0.022), mix(farbe, "#000000", 0.18), bevel=0.004)
    for x in (-1, 1):
        p.box("altholz", (x * (w / 2 - 0.055), h - 0.077, 0), (0.022, 0.09, d - 0.14), mix(farbe, "#000000", 0.18), bevel=0.004)
        for z in (-1, 1):
            p.box("altholz", (x * (w / 2 - 0.055), (h - 0.032) / 2, z * (d / 2 - 0.055)), (0.058, h - 0.032, 0.058), mix(farbe, "#000000", 0.12), bevel=0.006)
    p.solid((0, h / 2, 0), (w, h, d))
    return p


def stehtisch():
    p = R("stehtisch", worn=0.7)
    p.lathe("nussbaum", [(0.0, 1.06), (0.29, 1.06), (0.30, 1.066), (0.30, 1.084), (0.293, 1.09), (0, 1.09)], "#6f4a2e", seg=32)
    p.lathe("stahl", [(0.23, 0), (0.23, 0.008), (0.21, 0.016), (0.05, 0.028), (0.03, 0.05), (0.03, 1.03), (0.10, 1.045), (0.10, 1.06)], "#8f9397", seg=28)
    p.solid((0, 0.54, 0), (0.46, 1.08, 0.46))
    return p


# ------------------------------------------------------------------------------------------------ Regale
def regal_holz(name, w, h, n, d=0.32, farbe=WALNUT, mat="nussbaum", krone=True, back=True):
    """Holzregal mit Sockel, Wangen, Rückwand, `n` Fächern und Kranzleiste. Böden: marks „boden0“ … (Oberkante, Mitte)."""
    p = R(name, worn=0.95, grime=0.18, ao=0.24)
    t = 0.024
    base, top = 0.09, h - (0.07 if krone else t)
    weiss = mat == "lack"
    if weiss:
        p.wear, p.fett, p.ao = 0.33, 0.0, 0.10
    dark = mix(farbe, "#000000", 0.08 if weiss else 0.28)
    for s in (-1, 1):
        p.b(mat, s * (w / 2 - t / 2), 0, d / 2, t, h - (0.03 if krone else 0), d, farbe, bevel=0.004)
    if back:
        p.b(mat, 0, base, 0.006, w - 2 * t, top - base, 0.010, dark, bevel=0, n=0)
        for k in range(1, 4):                            # Bretterfugen der Rückwand
            p.b("matt", -w / 2 + w * k / 4, base, 0.0115, 0.003, top - base, 0.001, mix(dark, "#000000", 0.6), n=0)
    p.b(mat, 0, 0, d - 0.03, w - 2 * t, base, 0.018, mix(farbe, "#000000", 0.12), bevel=0.003)
    gap = (top - base) / n
    for i in range(n + 1):
        y = base + gap * i
        if i == n and krone:
            p.b(mat, 0, y - t / 2, d / 2, w - 2 * t, t, d, farbe, bevel=0.003)
            break
        p.b(mat, 0, y - t / 2, d / 2 + 0.004, w - 2 * t, t, d - 0.014, farbe, bevel=0.004)
        p.marks["boden%d" % i] = (0, y + t / 2, d / 2)
    if krone:
        p.b(mat, 0, h - 0.07, d / 2 + 0.006, w + 0.004, 0.04, d + 0.014, farbe, bevel=0.006)
        p.b(mat, 0, h - 0.03, d / 2 + 0.016, w + 0.004, 0.03, d + 0.034, mix(farbe, "#ffffff", 0.05), bevel=0.012, n=2)
    p.solid((0, h / 2, d / 2), (w, h, d))
    return p


def regal_metall():
    """Lagerregal aus Lochblech-Winkeln, vier Böden, stellenweise Rost."""
    p = R("regal_metall", worn=0.9, grime=0.2)
    w, d, h = 1.0, 0.4, 1.9
    c = "#7f8c94"
    for sx in (-1, 1):
        for sz in (0, 1):
            x, z = sx * (w / 2 - 0.001), sz * d
            p.b("altblech", x - sx * 0.018, 0, z + (0.001 if sz == 0 else -0.001), 0.036, h, 0.002, c, n=0)
            p.b("altblech", x, 0, z + (0.018 if sz == 0 else -0.018), 0.002, h, 0.036, c, n=0)
            for k in range(18):
                zz = z + (0.0022 if sz == 0 else 0.0002)
                p.b("matt", x - sx * 0.020, 0.08 + k * 0.10, zz if sz else z - 0.0002, 0.010, 0.022, 0.0008, "#2b2f32", n=0)
    for i in range(4):
        y = 0.10 + i * 0.56
        p.b("altblech", 0, y, d / 2, w - 0.006, 0.004, d - 0.006, c, n=0)
        for z in (0.004, d - 0.004):
            p.b("altblech", 0, y - 0.030, z, w - 0.006, 0.034, 0.003, c, bevel=0.001)
        p.marks["boden%d" % i] = (0, y + 0.004, d / 2)
    p.solid((0, h / 2, d / 2), (w, h, d))
    return p


def gondel(name, h, n, tief=0.42, farbe="#f1efe9"):
    """Ladenregal aus Blech (1 m): Sockel, Lochrückwand, `n` Fachböden mit Preisschienen-Kante. Böden als marks."""
    p = R(name, worn=0.45, grime=0.07)
    w = 1.0
    p.b("blech", 0, 0, tief / 2, w - 0.004, 0.15, tief - 0.02, mix(farbe, "#000000", 0.45), bevel=0.003)
    p.b("blech", 0, 0.15, tief / 2, w, 0.022, tief, farbe, bevel=0.004)
    p.b("blech", 0, 0.15, 0.0105, w - 0.002, h - 0.15, 0.021, farbe, n=0)
    for i in range(int((h - 0.3) / 0.1)):                 # Lochreihen
        p.b("matt", 0, 0.28 + i * 0.1, 0.0214, w - 0.10, 0.004, 0.0004, mix(farbe, "#000000", 0.35), n=0)
    for s in (-1, 1):
        p.b("blech", s * (w / 2 - 0.012), 0.15, 0.0185, 0.024, h - 0.15, 0.037, mix(farbe, "#000000", 0.12), bevel=0.003)
        for i in range(int((h - 0.24) / 0.12)):
            p.b("matt", s * (w / 2 - 0.012), 0.22 + i * 0.12, 0.0373, 0.005, 0.03, 0.0004, "#1f2224", n=0)
    p.marks["boden0"] = (0, 0.172, tief / 2)
    gap = (h - 0.17) / n
    for i in range(1, n):
        y = 0.16 + gap * i
        dd = tief - 0.06
        p.b("blech", 0, y, 0.03 + dd / 2, w - 0.03, 0.018, dd, farbe, bevel=0.003)
        p.b("plastik", 0, y - 0.012, 0.03 + dd, w - 0.03, 0.036, 0.004, "#cfd2d2", n=0)
        for s in (-1, 1):
            p.b("blech", s * (w / 2 - 0.018), y - 0.05, 0.03 + dd * 0.35, 0.003, 0.05, dd * 0.7, mix(farbe, "#000000", 0.12), n=0)
        p.marks["boden%d" % i] = (0, y + 0.018, 0.03 + dd / 2)
        p.marks["kante%d" % i] = (0, y + 0.006, 0.032 + dd)
    p.marks["kante0"] = (0, 0.161, tief)
    p.solid((0, h / 2, tief / 2), (w, h, tief))
    return p


def wandbord(name, w=1.0, d=0.24, farbe=OAK, mat="eiche"):
    """Bord mit Eisenwinkeln, Oberkante y = 0."""
    p = wall(name, worn=0.9, ao=0.1)
    p.box(mat, (0, -0.014, d / 2), (w, 0.028, d), farbe, bevel=0.005)
    for s in (-1, 1):
        x = s * w * 0.36
        p.box("eisen", (x, -0.115, 0.003), (0.024, 0.17, 0.005), "#2a2b2d", bevel=0.001)
        p.box("eisen", (x, -0.031, d * 0.42), (0.024, 0.005, d * 0.80), "#2a2b2d", bevel=0.001)
        p.tube("eisen", smooth([(x, -0.18, 0.006), (x, -0.13, d * 0.18), (x, -0.036, d * 0.68)], 3), 0.005, "#2a2b2d", sides=6)
    return p


# ------------------------------------------------------------------------------------------------ Pflanzen
def topf(p, r, h, farbe, untersetzer=True, mat="keramik"):
    p.lathe(mat, [(r * 0.70, 0.012), (r * 0.74, 0.02), (r * 0.95, h * 0.86), (r, h * 0.87), (r, h), (r * 0.90, h), (r * 0.87, h * 0.90)], farbe, seg=22)
    p.sheet_y("karton", r * 0.88, h * 0.91, "#3a2a1e", seg=16)
    if untersetzer:
        p.lathe(mat, [(r * 0.80, 0), (r * 0.92, 0.018), (r * 0.88, 0.018), (r * 0.76, 0.008)], mix(farbe, "#000000", 0.15), seg=22)
    rng = seed(p.name + "erde")
    for _ in range(9):
        a, q = rng.uniform(0, 6.28), rng.uniform(0, r * 0.75)
        p.blob("matt", (q * math.sin(a), h * 0.915, q * math.cos(a)), (0.010, 0.006, 0.009), "#51402e", seg=5, rings=3)


def pflanzen():
    out = []
    GREENS = ["#4f8a3a", "#3f7a38", "#6a9a44", "#5b8f4e"]
    p = R("pflanze_gross", worn=0, grime=0.1, ao=0.35)   # Monstera im Kübel
    topf(p, 0.19, 0.34, "#b9633c", mat="terrakotta")
    r = seed("monstera")
    for i in range(15):
        a = i * 2.4 + r.uniform(-0.3, 0.3)
        out_, up = r.uniform(0.18, 0.46), 0.62 + 0.055 * i
        tip = (math.sin(a) * out_, up, math.cos(a) * out_)
        p.tube("matt", smooth([(math.sin(a) * 0.04, 0.3, math.cos(a) * 0.04), (tip[0] * 0.35, up * 0.75, tip[2] * 0.35), tip], 3), 0.006, "#5a7a3a", sides=5)
        s = r.uniform(0.17, 0.27)
        d = (math.sin(a), -0.35, math.cos(a))
        monstera(p, tip, d, s, GREENS[i % 4])
    p.solid((0, 0.4, 0), (0.4, 0.8, 0.4))
    out.append(p)
    p = R("pflanze_palme", worn=0, ao=0.35)
    topf(p, 0.17, 0.30, "#3b4a52")
    r = seed("palme")
    for i in range(13):
        a = i * 2.4
        l, u = r.uniform(0.35, 0.55), 1.55 - 0.055 * i
        path = smooth([(0, 0.27, 0), (math.sin(a) * l * 0.25, u * 0.72, math.cos(a) * l * 0.25), (math.sin(a) * l * 0.7, u, math.cos(a) * l * 0.7), (math.sin(a) * l * 1.25, u * 0.86, math.cos(a) * l * 1.25)], 4)
        p.tube("matt", path, [0.007 - 0.0004 * k for k in range(len(path))], "#7a8a3e", sides=5)
        for k in range(5, len(path) - 1):
            q = path[k]
            for sd in (-1, 1):
                t = (math.sin(a) * 0.10 + sd * math.cos(a) * 0.15, -0.05, math.cos(a) * 0.10 - sd * math.sin(a) * 0.15)
                p.blade(q, (q[0] + t[0], q[1] + t[1], q[2] + t[2]), 0.022, GREENS[(i + k) % 4], bend=0.03, rows=3)
    p.solid((0, 0.4, 0), (0.36, 0.8, 0.36))
    out.append(p)
    p = R("pflanze_gummibaum", worn=0, ao=0.3)
    topf(p, 0.15, 0.27, "#e2ddd0")
    r = seed("gummi")
    p.tube("altholz", smooth([(0, 0.24, 0), (0.02, 0.6, 0.01), (-0.01, 1.05, 0.0), (0.01, 1.35, 0.01)], 3), 0.012, "#6a5038", sides=7)
    for i in range(22):
        a, y = i * 2.4, 0.42 + i * 0.043
        l = r.uniform(0.17, 0.25)
        p.blade((0.02 * math.sin((y - 0.24) * 2.0) * 0.5, y, 0.005), (math.sin(a) * l, y + 0.08, math.cos(a) * l), 0.088, "#3a6638" if i < 19 else "#7a9a4a", bend=0.05)
    p.solid((0, 0.4, 0), (0.32, 0.8, 0.32))
    out.append(p)
    p = R("pflanze_klein", worn=0)
    topf(p, 0.065, 0.11, "#c9c2b0")
    for i in range(18):
        a, l = i * 2.4, 0.06 + 0.004 * i
        p.blade((0, 0.10, 0), (math.sin(a) * l, 0.25 - 0.005 * i, math.cos(a) * l), 0.030, GREENS[i % 4], bend=0.04, rows=3)
    out.append(p)
    p = R("pflanze_bogenhanf", worn=0)
    topf(p, 0.10, 0.16, "#2f5a6a")
    r = seed("hanf")
    for i in range(11):
        a, l = i * 2.4, r.uniform(0.28, 0.52)
        x, z = math.sin(a) * 0.045, math.cos(a) * 0.045
        p.blade((x, 0.14, z), (x * 1.9, 0.14 + l, z * 1.9), 0.045, "#5c7c3c" if i % 2 else "#7c9450", fold=0.3, wide=0.5)
    out.append(p)
    p = R("pflanze_kaktus", worn=0)
    topf(p, 0.05, 0.08, "#c26a3e", mat="terrakotta")
    p.blob("matt", (0, 0.125, 0), (0.038, 0.055, 0.038), "#5a8a4c", rough=0.1, seg=12, rings=7)
    p.blob("matt", (0.03, 0.155, 0.01), (0.017, 0.025, 0.017), "#6a9a58", rough=0.1, seg=8, rings=5)
    p.blob("matt", (0.0, 0.182, 0.0), (0.012, 0.008, 0.012), "#e07090", seg=7, rings=4)
    out.append(p)
    p = R("pflanze_haenge", ground=False, worn=0)        # hängt: Ursprung oben an der Decke
    y = -0.75
    p.place((0, y, 0))
    topf(p, 0.11, 0.15, "#d8d2c4", untersetzer=False)
    p.sheet_y("keramik", 0.077, 0.012, "#b8b2a4", up=False)
    r = seed("haenge")
    for i in range(16):
        a, l = i * 2.4, r.uniform(0.2, 0.6)
        q = smooth([(0, 0.14, 0), (math.sin(a) * 0.11, 0.17, math.cos(a) * 0.11), (math.sin(a) * 0.17, 0.05 - l * 0.4, math.cos(a) * 0.17), (math.sin(a) * 0.16, 0.05 - l, math.cos(a) * 0.16)], 3)
        p.tube("matt", q, 0.0025, "#6a8a44", sides=4)
        for k in range(2, len(q)):
            b = a + (1.2 if k % 2 else -1.2)
            c = q[k]
            p.blade(c, (c[0] + math.sin(b) * 0.055, c[1] - 0.02, c[2] + math.cos(b) * 0.055), 0.034, GREENS[(i + k) % 4], rows=3, bend=0.01)
    for k in range(3):
        a = k * 2.094
        p.tube("altholz", [(math.sin(a) * 0.105, 0.145, math.cos(a) * 0.105), (0, 0.55, 0)], 0.002, "#c9b48a", sides=4)
    p.tube("altholz", [(0, 0.55, 0), (0, 0.75, 0)], 0.003, "#c9b48a", sides=4)
    p.place()
    out.append(p)
    return out


def monstera(p, at, d, s, color):
    """Großes gelapptes Blatt."""
    import numpy as np
    d = np.array(d, float)
    d /= np.linalg.norm(d)
    side = np.cross(d, (0, 1.0, 0))
    side /= np.linalg.norm(side)
    up = np.cross(side, d)
    out = [(0.0, 0.0), (0.05, 0.30), (0.22, 0.47), (0.30, 0.30), (0.42, 0.50), (0.50, 0.28), (0.64, 0.42), (0.70, 0.20), (0.84, 0.24), (1.0, 0.0)]
    c = np.array(__import__("shopkit").srgb(color))
    pos, col, tri = [], [], []
    for t, w in out:
        mid = np.array(at) + d * s * (t - 0.12) + np.array([0, -0.10 * t * t * s, 0])
        for k in (-1, 0, 1):
            pos.append(mid + side * s * w * k + up * s * 0.10 * abs(k) * w * 2)
            col.append(np.clip(c * (0.80 + 0.35 * t) * (0.82 if k == 0 else 1.0), 0, 1))
    for i in range(len(out) - 1):
        for k in range(2):
            a = i * 3 + k
            tri += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
    for sg in (1, -1):
        p.add("blatt", np.array(pos) + up * sg * 0.0008, [up * sg + (0, 0.3, 0)] * len(pos), tri, np.array(col) * (1 if sg > 0 else 0.8))


# ------------------------------------------------------------------------------------------------ Kleinkram, der einen Raum echt macht
def kleinkram():
    out = []
    p = R("muelleimer", worn=0.6)
    p.lathe("stahl", [(0.125, 0), (0.13, 0.01), (0.145, 0.42), (0.150, 0.425), (0.150, 0.44), (0.143, 0.44), (0.138, 0.40)], "#8f9397", seg=22)
    p.sheet_y("matt", 0.137, 0.30, "#1a1b1c", seg=18)
    r = seed("müll")
    for i in range(6):
        a, q = r.uniform(0, 6.28), r.uniform(0, 0.08)
        p.blob("papier", (q * math.sin(a), 0.33 + 0.01 * i, q * math.cos(a)), (0.045, 0.035, 0.04), ["#e8e4d8", "#c9a24a", "#d8d4c8", "#a83028"][i % 4], rough=0.7, seg=7, rings=5, name=str(i))
    p.solid((0, 0.22, 0), (0.3, 0.44, 0.3))
    out.append(p)
    p = R("schirmstaender", worn=0.6)
    p.lathe("altblech", [(0.11, 0), (0.115, 0.008), (0.12, 0.50), (0.125, 0.505), (0.115, 0.508), (0.112, 0.48)], "#3f5a4a", seg=20)
    p.lathe("matt", [(0.113, 0.058), (0.113, 0.062), (0, 0.062)], "#15181a", seg=20)
    for i, (a, c) in enumerate(((0.4, "#24262c"), (2.6, "#8a2a2a"), (4.4, "#31506a"))):
        s, k = math.sin(a), math.cos(a)
        p.tube("stoff", [(s * 0.02, 0.055, k * 0.02), (s * 0.080, 0.45, k * 0.080), (s * 0.095, 0.68, k * 0.095)], [0.008, 0.024, 0.020], c, sides=8)
        p.tube("nussbaum" if i != 1 else "plastik", smooth([(s * 0.095, 0.68, k * 0.095), (s * 0.085, 0.80, k * 0.085), (s * 0.11, 0.835, k * 0.11), (s * 0.135, 0.80, k * 0.135)], 3), 0.009, "#6a4428" if i != 1 else "#1c1c1e", sides=7)
    p.solid((0, 0.3, 0), (0.25, 0.6, 0.25))
    out.append(p)
    p = wall("feuerloescher", worn=0.4)
    p.box("lack", (0, 0, 0.004), (0.10, 0.12, 0.008), "#b02018", bevel=0.002)
    p.box("lack", (0, 0, 0.012), (0.05, 0.05, 0.02), "#b02018", bevel=0)
    p.lathe("lack", [(0.0, -0.33), (0.05, -0.33), (0.062, -0.32), (0.064, -0.31), (0.064, 0.02), (0.050, 0.055), (0.022, 0.075), (0.022, 0.09)], "#c0241c", seg=20, center=(0, 0, 0.078))
    p.box("lack", (0, -0.16, 0.1425), (0.07, 0.12, 0.002), "#efe9dc", n=0)
    p.box("matt", (0, -0.13, 0.1438), (0.05, 0.02, 0.001), "#b02018", n=0)
    p.box("eisen", (0, 0.105, 0.085), (0.022, 0.03, 0.07), "#1c1d1f", bevel=0.004)
    p.box("eisen", (0, 0.13, 0.11), (0.018, 0.010, 0.10), "#1c1d1f", bevel=0.003, turn=rot(0, -12))
    p.tube("gummi", smooth([(0.02, 0.10, 0.10), (0.075, 0.08, 0.11), (0.082, -0.08, 0.10), (0.070, -0.24, 0.10)], 3), 0.008, "#141414", sides=7)
    p.lathe("chrom", [(0.012, 0), (0.012, 0.008), (0, 0.009)], "#d8dadc", seg=10, axis="z", center=(0, 0.075, 0.10))
    out.append(p)
    p = wall("steckdose", worn=0)
    p.box("plastik", (0, 0, 0.005), (0.081, 0.152, 0.010), "#e8e4d6", bevel=0.004)
    p.box("plastik", (0, 0.036, 0.0115), (0.055, 0.055, 0.006), "#f0ecdf", bevel=0.003, turn=rot(0, 4))
    p.lathe("plastik", [(0.021, 0.004), (0.022, 0.0105), (0.026, 0.0115)], "#dcd8ca", seg=16, axis="z", center=(0, -0.036, 0))
    for s in (-1, 1):
        p.box("matt", (s * 0.0095, -0.036, 0.0102), (0.005, 0.005, 0.0008), "#17181a", n=0)
    out.append(p)
    p = wall("heizkoerper", worn=0.7, grime=0.2)
    for i in range(14):
        x = -0.455 + i * 0.07
        p.box("altlack", (x, 0.40, 0.085), (0.052, 0.56, 0.10), "#ddd8c8", bevel=0.016, n=2)
    for y in (0.16, 0.64):
        p.tube("altlack", [(-0.49, y, 0.085), (0.49, y, 0.085)], 0.022, "#ddd8c8", sides=10)
    p.tube("altlack", [(0.49, 0.16, 0.085), (0.55, 0.16, 0.085), (0.55, 0.0, 0.085)], 0.011, "#ddd8c8", sides=8)
    p.lathe("plastik", [(0.018, 0), (0.022, 0.01), (0.022, 0.05), (0.016, 0.06), (0, 0.06)], "#eeeae0", seg=14, axis="x", center=(0.488, 0.64, 0.085))
    p.solid((0, 0.36, 0.08), (1.05, 0.72, 0.16))
    out.append(p)
    p = wall("kamera", worn=0)                           # Überwachungskamera an der Wand
    p.lathe("plastik", [(0.035, 0), (0.035, 0.012), (0.012, 0.018), (0.012, 0.06)], "#d8d6d0", seg=14, axis="z")
    p.place((0, -0.02, 0.09), rot(28, 22))
    p.lathe("plastik", [(0.0, -0.07), (0.030, -0.068), (0.034, -0.06), (0.034, 0.06), (0.030, 0.068), (0.026, 0.060)], "#e2e0da", seg=16, axis="z")
    p.lathe("glas", [(0.026, 0.061), (0, 0.066)], "#101418", seg=14, axis="z")
    p.lathe("lack", [(0.027, 0.055), (0, 0.056)], "#0a0b0d", seg=14, axis="z")
    p.place()
    out.append(p)
    p = R("karton", worn=0.3, grime=0.25)  # Umzugskarton, halb offen
    c = "#b08a5c"
    w, d, h = 0.42, 0.32, 0.30
    for s in (-1, 1):
        p.b("karton", s * (w / 2 - 0.003), 0, 0, 0.006, h, d, c, n=0)
        p.b("karton", 0, 0, s * (d / 2 - 0.003), w - 0.012, h, 0.006, c, n=0)
    p.b("karton", 0, 0.004, 0, w - 0.012, 0.006, d - 0.012, mix(c, "#000000", 0.3), n=0)
    for yaw, ww, off, tilt in ((0, w, d / 2, 50), (180, w, d / 2, 18), (90, d, w / 2, 62), (-90, d, w / 2, 35)):
        p.place(tuple(rot(yaw) @ (0, 0, off) + (0, h, 0)), rot(yaw) @ rot(0, tilt - 0))
        p.box("karton", (0, 0.0, 0.075), (ww - 0.01, 0.005, 0.15), mix(c, "#ffffff", 0.06), n=0)
    p.place()
    p.box("papier", (0, h / 2, d / 2 + 0.0006), (0.05, h, 0.0008), "#c9a869", n=0)
    p.solid((0, h / 2, 0), (w, h, d))
    out.append(p)
    p = R("karton_zu", worn=0.3, grime=0.25)
    p.b("karton", 0, 0, 0, 0.46, 0.30, 0.34, c, bevel=0.004)
    p.b("papier", 0, 0.3002, 0, 0.465, 0.0006, 0.052, "#c9a869", n=0)
    p.b("papier", 0, 0.24, 0.1706, 0.052, 0.06, 0.0006, "#c9a869", n=0)
    p.b("papier", 0.13, 0.08, 0.1706, 0.12, 0.08, 0.0006, "#e9e4d6", n=0)
    p.b("matt", 0.13, 0.095, 0.1712, 0.09, 0.02, 0.0004, "#33343a", n=0)
    p.solid((0, 0.15, 0), (0.46, 0.30, 0.34))
    out.append(p)
    p = R("korb", worn=0.3)                              # Einkaufskörbe, gestapelt
    p.tint = True
    for k in range(5):
        y = -0.01 + k * 0.045
        for s in (-1, 1):
            p.box("plastik", (s * 0.205, y + 0.11, 0), (0.006, 0.20, 0.28), "#a8342a", bevel=0.002, turn=rot(0, 0, -5 * s))
            p.box("plastik", (0, y + 0.11, s * 0.145), (0.40, 0.20, 0.006), "#a8342a", bevel=0.002, turn=rot(0, 5 * s))
            p.box("plastik", (s * 0.218, y + 0.212, 0), (0.02, 0.014, 0.32), "#a8342a", bevel=0.004)
            p.box("plastik", (0, y + 0.212, s * 0.157), (0.44, 0.014, 0.02), "#a8342a", bevel=0.004)
    p.box("plastik", (0, 0.175, 0), (0.38, 0.006, 0.27), "#8a2a22", n=0)
    p.tint = False
    for s in (-1, 1):
        p.tube("stahl", smooth([(-0.218, 0.386, s * 0.06), (-0.12, 0.395, s * 0.14), (0.12, 0.395, s * 0.14), (0.218, 0.386, s * 0.06)], 3), 0.004, "#b0b3b6", sides=6)
    p.solid((0, 0.2, 0), (0.44, 0.40, 0.32))
    out.append(p)
    p = R("teppich", worn=0, ao=0)                       # abgetretener Läufer 1,6 x 1,0
    p.tint = True
    p.box("stoff", (0, 0.004, 0), (1.6, 0.008, 1.0), "#8a3a34", bevel=0.003)
    p.box("stoff", (0, 0.0084, 0), (1.44, 0.001, 0.84), "#a85a48", n=0)
    p.box("stoff", (0, 0.0090, 0), (1.36, 0.001, 0.76), "#7a332e", n=0)
    p.tint = False
    p.ground = False
    for s in (-1, 1):
        for i in range(24):
            p.box("stoff", (s * 0.822, 0.003, -0.47 + i * 0.0409), (0.045, 0.004, 0.012), "#d8c8a8", n=0, turn=rot((i * 37) % 17 - 8))
    out.append(p)
    for i in range(6):
        p = wall("aufkleber_%d" % i, worn=0, ao=0)
        p.round_label("kleber%d" % i, 0.045, 0.0015, seg=20, part=0.94)
        out.append(p)
    return out


def ladenschilder():
    """Schild mit dem Namen des Ladens über der Theke (die Schrift setzt der Raum): Mitte im Ursprung, 2,2 x 0,46 m, Fläche färbbar."""
    out = []
    p = wall("ladenschild_holz", worn=0.8, ao=0.08)                               # lackiertes Brett in profiliertem Holzrahmen
    p.tint = True
    p.box("lackholz", (0, 0, 0.012), (2.12, 0.40, 0.020), "#e0e0e0", bevel=0)
    p.tint = False
    for s in (-1, 1):
        p.box("nussbaum", (0, s * 0.215, 0.018), (2.20, 0.040, 0.034), "#6a4326", bevel=0.008, n=2)
        p.box("nussbaum", (s * 1.08, 0, 0.018), (0.040, 0.40, 0.034), "#6a4326", bevel=0.008, n=2)
        p.box("messing", (0, s * 0.178, 0.0232), (2.02, 0.005, 0.002), "#c09a4a", bevel=0, n=0)
        p.box("messing", (s * 1.008, 0, 0.0232), (0.005, 0.356, 0.002), "#c09a4a", bevel=0, n=0)
    out.append(p)
    p = wall("ladenschild_blech", worn=0.6, ao=0.08)                              # gekantetes Blech auf Abstandshaltern
    p.tint = True
    p.box("blech", (0, 0, 0.034), (2.20, 0.42, 0.028), "#e4e4e4", bevel=0.007, n=2)
    p.tint = False
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.lathe("stahl", [(0.0, 0.0), (0.012, 0.0), (0.012, 0.052), (0.008, 0.055), (0, 0.055)], "#b8bcc0", at=(sx * 1.05, sy * 0.165, 0), turn=rot(0, 90, 0), seg=12)
    out.append(p)
    return out


ALL = [
    lambda: leuchttafel("tafel_doener", ["menu_doener0", "menu_doener1", "menu_doener2"]),
    lambda: leuchttafel("tafel_imbiss", ["menu_imbiss0", "menu_imbiss1", "menu_doener2"]),
    lambda: leuchttafel("tafel_nudel", ["menu_nudel0", "menu_nudel1"]),
    lambda: leuchttafel("tafel_baecker", ["menu_baecker"]),
    lambda: leuchttafel("tafel_cafe", ["menu_cafe"]),
    lambda: leuchttafel("tafel_wasch", ["wasch_tafel"], glow=0.6),
    *[(lambda c=c: kreidetafel(c)) for c in ("cafe", "kneipe", "baecker", "blumen", "friseur", "fahrrad", "buch", "haushalt")],
    *[(lambda c=c: aufsteller(c)) for c in ("cafe", "baecker", "blumen", "buch")],
    lambda: [schild(c) for c in ("kasse", "umkleide", "sale", "neu", "beratung", "abholung", "reparatur", "wc", "diskret", "alarm", "personal", "defekt", "damen", "herren", "rezept")],
    lambda: [haengeschild(c) for c in ("kasse", "umkleide", "sale", "neu", "beratung", "abholung", "romane", "krimi", "reise", "kinder", "kochen", "pflege", "haushalt", "gesund", "koerper", "rezept", "damen", "herren")],
    lambda: [plakat(i, i % 3 != 1) for i in range(12)],
    aushaenge,
    lambda: [uhr(i) for i in range(4)],
    lambda: [bild(i) for i in range(8)],
    lambda: [bildschirm(i) for i in range(4)],
    preise,
    stuhl_holz, stuhl_bistro, stuhl_schale, hocker, lambda: [barhocker(True), barhocker(False)], sessel, bank_wart, bank_holz,
    tisch_rund, lambda: [tisch_holz("tisch_holz", 1.2, 0.75), tisch_holz("tisch_klein", 0.7, 0.7), tisch_holz("tisch_werk", 1.6, 0.7, 0.88, "#94683e")], stehtisch,
    lambda: [regal_holz("regal_holz", 1.0, 2.1, 5), regal_holz("regal_holz_halb", 1.0, 1.1, 3, krone=False),
             regal_holz("regal_hell", 1.0, 1.9, 5, farbe=OAK, mat="eiche", krone=False), regal_holz("regal_weiss", 1.0, 2.2, 5, farbe="#f3f0e9", mat="lack"), regal_holz("regal_hell_halb", 1.0, 1.05, 3, farbe=OAK, mat="eiche", krone=False)],
    regal_metall, lambda: [gondel("gondel", 1.5, 4), gondel("gondel_hoch", 2.1, 6), gondel("gondel_tief", 1.2, 3)],
    lambda: [wandbord("wandbord"), wandbord("wandbord_dunkel", farbe=WALNUT, mat="nussbaum"), wandbord("wandbord_kurz", w=0.6)],
    pflanzen, kleinkram, ladenschilder,
]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
