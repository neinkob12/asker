"""Gastronomie, Teil 3: Bar, Club, Shisha, Kneipe (Barregal, Zapfsäule, Cocktails, DJ-Pult, Discokugel, Boxen, Lichter, Wasserpfeife, Billard). Aufruf über build_shop_gastro.py."""
import math

import numpy as np
from shapely.geometry import Polygon

from shopfood_bakery import curve
from shopfood_doener import STEEL, STEEL_DARK
from shopgastro_base import _polster, weinkelch
from shopkit import Shop, arc3, fit_text, mix, rot, rrect, seed, srgb

SPIRIT = [("KORN 38", "#efe6cf", "#7a2418"), ("Nordlicht", "#1f3a4a", "#d9e6ea"), ("Alte Eiche", "#2a1a10", "#d9b25a"), ("Rosenrot", "#7a1f3a", "#f6dfe0"), ("KLAR", "#f4f6f8", "#33424f"), ("Bitterling", "#c2501c", "#fff0d0"), ("Kräuter 9", "#24402a", "#e6d08a"), ("Goldkorn", "#d9a52a", "#3a2410")]
GLAS = ["#cfd9d2", "#8fb8cc", "#8a4a16", "#b23a5a", "#d9e2e6", "#d9641f", "#2f5a2c", "#d9a52a"]


def cells(s):
    for k, (a, bg, ink) in enumerate(SPIRIT):
        im, d = s.cell("spirit_%d" % k, 90, 80, bg)
        d.rectangle((4, 4, 86, 76), outline=ink, width=2)
        fit_text(d, (9, 20, 81, 52), a, "condensed" if a.isupper() else "brush", ink)
        d.line((24, 60, 66, 60), fill=ink, width=2)
    im, d = s.cell("dj_front", 300, 160, "#0c0c10")
    for i in range(24):
        h = 20 + int(60 * abs(math.sin(i * 1.7) * math.cos(i * 0.6)))
        for j in range(h // 9):
            c = ("#36e0c8", "#49a8ff", "#b45cff", "#ff4f9a")[min(j // 2, 3)]
            d.rectangle((8 + i * 12, 140 - j * 9, 17 + i * 12, 146 - j * 9), fill=c)
    im, d = s.cell("plattenteller", 120, 120, "#141416")
    d.ellipse((4, 4, 116, 116), fill="#0b0b0c")
    for r in range(22, 56, 4):
        d.ellipse((60 - r, 60 - r, 60 + r, 60 + r), outline="#26262a")
    d.ellipse((42, 42, 78, 78), fill="#e0552f")
    fit_text(d, (46, 52, 74, 66), "NACHT", "condensed", "#fff3dc")
    im, d = s.cell("laptop_dj", 120, 80, "#10141c")
    for i in range(58):
        for y, c in ((26, "#36e0c8"), (54, "#ff7a4a")):
            h = 3 + 9 * abs(math.sin(i * 0.9) * math.cos(i * 0.31))
            d.line((2 + i * 2, y - h, 2 + i * 2, y + h), fill=c)


def _spirit(p, c, k, seg=8):
    form = (k * 3 + 1) % 3
    prof, lab = (([(0.036, 0), (0.037, 0.19), (0.03, 0.215), (0.014, 0.24), (0.013, 0.29)], (0.0375, 0.06, 0.14)), ([(0.045, 0), (0.046, 0.12), (0.036, 0.155), (0.014, 0.175), (0.014, 0.23)], (0.0465, 0.03, 0.10)),
                 ([(0.032, 0), (0.033, 0.215), (0.027, 0.245), (0.013, 0.265), (0.012, 0.32)], (0.0335, 0.07, 0.15)))[form]
    p.lathe("lack", prof, GLAS[k], seg=seg, center=c)
    y = prof[-1][1]
    p.lathe("plastik", [(0.0155, y - 0.004), (0.0155, y + 0.018), (0, y + 0.019)], ("#c9a24a", "#1a1a1b", "#8a2a1c")[k % 3], seg=8, center=c)
    p.wrap("spirit_%d" % k, *lab, arc=(-85, 85), seg=5, center=c)


def barregale():
    """Rückwand der Bar, 1,20 x 2,25 x 0,36: hinterleuchtete Borde mit Flaschen (`barregal` dunkel und klar, `barregal_holz` warm), unten Schrank. Rücken −z."""
    out = []
    for name, wood, hi, lampc, mat in (("barregal", "#1d1e21", "#2c2e33", "#ffffff", "lack"), ("barregal_holz", "#5f3a22", "#7a4c2e", "#ffcf8a", "nussbaum")):
        p = Shop(name, ao=0.16, split=0.4)
        p.box(mat, (0, 0.44, 0.17), (1.2, 0.80, 0.32), wood, n=0)
        p.box("matt", (0, 0.03, 0.15), (1.16, 0.06, 0.26), "#0f0f10", n=0)
        for k in range(3):
            p.box(mat, (-0.395 + 0.395 * k, 0.46, 0.335), (0.38, 0.72, 0.018), hi, bevel=0.004)
            p.box("messing", (-0.395 + 0.395 * k + 0.14, 0.76, 0.35), (0.06, 0.010, 0.014), "#c39a45", bevel=0.003)
        p.box("granit" if mat == "lack" else mat, (0, 0.862, 0.18), (1.2, 0.045, 0.36), "#3a3a3d" if mat == "lack" else "#8a5a34", bevel=0.006, n=2)
        for s in (-1, 1):
            p.box(mat, (s * 0.585, 1.56, 0.13), (0.03, 1.36, 0.26), wood, bevel=0.003)
        p.box(mat, (0, 2.235, 0.14), (1.2, 0.035, 0.28), wood, bevel=0.005)
        p.box(mat, (0, 1.56, 0.006), (1.16, 1.34, 0.012), hi, n=0)
        p.tint = True                                            # Rückwand leuchtet, Farbe beim Aufstellen
        p.glow = 0.4
        for j in range(3):
            p.box("licht", (0, 1.09 + 0.43 * j, 0.0135), (1.12, 0.36, 0.004), lampc, n=0)
        p.glow = 0.0
        p.tint = False
        rng = seed(name)
        for j, y in enumerate((0.885, 1.33, 1.76)):
            if j:
                p.box("glas" if mat == "lack" else mat, (0, y - 0.011, 0.135), (1.14, 0.020, 0.235), "#cfe0e4" if mat == "lack" else hi, n=0)
                if mat == "lack":
                    p.box("chrom", (0, y - 0.011, 0.2545), (1.14, 0.022, 0.006), "#c9cdd0", n=0)
            for i in range(11):
                if (i * 7 + j * 5) % 12 == 3:
                    continue
                _spirit(p, (-0.50 + 0.1 * i + rng.normal(0, 0.004), y, 0.14 + (0.04 if j == 0 else 0) + rng.normal(0, 0.008)), (i * 3 + j * 5) % 8)
        p.solid((0, 1.1, 0.17), (1.2, 2.2, 0.34))
        out.append(p)
    return out


def zapfsaeule():
    """Schlanke Zapfsäule aus Chrom mit vier Hähnen, für Bar und Club (steht auf der Theke, Hähne zur Bedienung −z)."""
    p = Shop("zapfsaeule", ao=0.06)
    p.wear = 0.3
    p.box("stahl", (0, 0.008, -0.10), (0.50, 0.016, 0.18), STEEL_DARK, bevel=0.004)
    for s in (-1, 1):
        p.lathe("chrom", [(0.04, 0), (0.042, 0.01), (0.032, 0.03), (0.030, 0.34)], "#d3d6d8", seg=18, center=(s * 0.17, 0, 0.03))
    p.lathe("chrom", [(0, -0.27), (0.036, -0.265), (0.040, -0.25), (0.040, 0.25), (0.036, 0.265), (0, 0.27)], "#d3d6d8", seg=18, axis="x", center=(0, 0.36, 0.03))
    for k in range(4):
        x = -0.18 + 0.12 * k
        p.rod("chrom", (x, 0.36, 0.0), (x, 0.36, -0.06), 0.010, "#c9cdd0")
        p.rod("chrom", (x, 0.36, -0.06), (x, 0.28, -0.075), 0.008, "#c9cdd0")
        p.lathe("lack", [(0.008, 0.37), (0.014, 0.39), (0.016, 0.47), (0.010, 0.49), (0, 0.49)], ("#1c1c1e", "#b2261c", "#e6e0d0", "#2f5a2c")[k], seg=10, center=(x, 0, -0.06))
    p.solid((0, 0.24, 0), (0.54, 0.48, 0.16))
    return p


def cocktails():
    """Drei Drinks, ein Shaker mit Barwerkzeug, Nüsschen und eine Reihe Kerzengläser."""
    out = []
    for k, (name, col) in enumerate((("drink_a", "#e0652a"), ("drink_b", "#4a9a5a"), ("drink_c", "#c22a4a"))):
        p = Shop(name, ao=0.0)
        p.alpha = 0.14
        if k == 2:                                               # Schale
            p.lathe("glas", [(0, 0.001), (0.035, 0.001), (0.006, 0.008), (0.004, 0.02), (0.004, 0.085), (0.02, 0.095), (0.048, 0.125), (0.050, 0.140)], "#e6efef", seg=18)
            p.lathe("lack", [(0.003, 0.0855), (0.0185, 0.0965), (0.0465, 0.127), (0, 0.128)], col, seg=18)
            p.blob("feucht", (0.02, 0.131, 0.0), (0.010, 0.010, 0.010), "#8a0f1c")
        else:
            p.lathe("glas", [(0, 0.001), (0.032, 0.001), (0.036, 0.135)], "#e6efef", seg=18)
            p.lathe("lack", [(0, 0.008), (0.031, 0.009), (0.0345, 0.112), (0, 0.113)], col, seg=16)
            for j in range(3):
                p.rbox("glas", (0.012 * (j - 1), 0.116, 0.010 * (-1) ** j), (0.022, 0.022, 0.022), "#eef6f8", n=0, turn=rot(30 * j, 12))
            p.lathe("feucht", [(0.024, -0.003), (0.026, 0), (0.024, 0.003), (0, 0.003)], ("#f0a02a", "#9fcf4a")[k], seg=14, axis="x", center=(0.034, 0.14, 0))
            p.rod("papier", (-0.01, 0.05, 0.0), (-0.024, 0.20, 0.006), 0.003, "#1c1c1e", sides=6)
        out.append(p)
    p = Shop("barwerkzeug", ao=0.05)
    p.box("gummi", (0, 0.006, 0), (0.42, 0.012, 0.20), "#17181a", bevel=0.003)
    p.lathe("chrom", [(0.030, 0.010), (0.042, 0.12), (0.042, 0.125), (0.030, 0.165), (0.020, 0.19), (0.018, 0.215), (0, 0.22)], "#d3d6d8", seg=20, center=(-0.12, 0, 0))
    p.lathe("chrom", [(0.022, 0.010), (0.008, 0.05), (0.018, 0.085), (0.017, 0.085), (0, 0.05)], "#c39a45", seg=14, center=(-0.02, 0, 0.03))
    p.lathe("stahl", [(0.028, 0.010), (0.030, 0.10), (0.028, 0.10), (0.026, 0.02)], STEEL, seg=16, center=(0.08, 0, -0.02))
    for j in range(4):
        p.rod(("chrom", "nussbaum")[j % 2], (0.08 + 0.008 * (j - 1.5), 0.012, -0.02), (0.08 + 0.022 * (j - 1.5), 0.21 + 0.02 * (j % 3), -0.03), 0.004, ("#d3d6d8", "#6b4426")[j % 2], sides=6)
    for j in range(5):
        p.blob("feucht", (0.155 + 0.03 * (j % 2), 0.025, -0.05 + 0.028 * j), (0.017, 0.016, 0.022), ("#9fcf4a", "#f0c83a")[j % 2])
    out.append(p)
    p = Shop("windlicht", ao=0.0)
    p.tint = True
    p.alpha = 0.35
    p.lathe("glas", [(0, 0.001), (0.036, 0.001), (0.042, 0.03), (0.038, 0.085), (0.036, 0.09)], "#e07a3a", seg=16)
    p.tint = False
    p.lathe("papier", [(0.028, 0.003), (0.028, 0.03), (0, 0.031)], "#f4ecd8", seg=12)
    p.glow = 4.0
    p.blob("licht", (0, 0.048, 0), (0.007, 0.017, 0.007), "#ffc25a", seg=8)
    p.glow = 1.2
    p.lathe("licht", [(0.0275, 0.0313), (0, 0.0316)], "#ffb45a", seg=12)
    p.glow = 0.0
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Club
def dj_pult():
    """DJ-Pult 1,70 x 1,05 x 0,72: Front +z mit Leuchtbild, dahinter Platten, Mischer, Laptop, Kopfhörer. Bedienung von −z."""
    p = Shop("dj_pult", split=0.3, ao=0.16)
    W = 1.7
    p.box("lack", (0, 0.50, 0.0), (W, 0.90, 0.60), "#121214", bevel=0.006)
    p.box("matt", (0, 0.03, 0), (W - 0.08, 0.06, 0.52), "#060607", n=0)
    p.box("alu", (0, 0.965, 0), (W + 0.04, 0.035, 0.70), "#2a2b2f", bevel=0.006, n=2)
    p.glow = 1.7
    p.label("dj_front", (0, 0.52, 0.3015), (W - 0.12, 0.72))
    p.glow = 0.0
    fr = rrect(W, 0.88, 0.01, (0, 0.50)).difference(rrect(W - 0.10, 0.74, 0.01, (0, 0.52)))
    p.plate("alu", fr, 0.296, 0.322, "#5a5d63", bevel=0.004)
    y = 0.983
    from shopfood_bar import _round_label
    for s in (-1, 1):
        x = s * 0.53
        p.box("alu", (x, y + 0.03, -0.02), (0.44, 0.06, 0.36), "#3a3c41", bevel=0.008, n=2)
        p.lathe("gummi", [(0.152, y + 0.059), (0.152, y + 0.070), (0, y + 0.071)], "#0d0d0e", seg=30, center=(x - 0.04, 0, -0.02))
        _round_label(p, "plattenteller", (x - 0.04, y + 0.0718, -0.02), 0.148)
        p.lathe("chrom", [(0.018, y + 0.059), (0.016, y + 0.09), (0, y + 0.09)], "#c9cdd0", seg=12, center=(x + 0.17, 0, -0.14))
        p.tube("chrom", [(x + 0.17, y + 0.086, -0.14), (x + 0.17, y + 0.088, 0.02), (x + 0.10, y + 0.076, 0.09)], 0.005, "#c9cdd0", sides=6)
    p.box("matt", (0, y + 0.04, -0.02), (0.32, 0.08, 0.34), "#17181b", bevel=0.006)
    for i in range(4):
        for j in range(4):
            p.lathe("plastik", [(0.010, 0), (0.009, 0.014), (0, 0.015)], ("#e6e0d0", "#ff7a4a", "#36e0c8")[(i + j) % 3], seg=8, center=(-0.105 + 0.07 * i, y + 0.0795, -0.15 + 0.045 * j))
        p.box("plastik", (-0.105 + 0.07 * i, y + 0.084, 0.075 + 0.012 * (i % 3)), (0.022, 0.012, 0.012), "#e6e0d0", bevel=0.002)
        p.glow = 2.5
        p.box("licht", (-0.105 + 0.07 * i, y + 0.081, 0.125), (0.010, 0.003, 0.010), ("#ff4a3a", "#5aff7a")[i % 2], n=0)
        p.glow = 0.0
    p.box("alu", (0, y + 0.012, 0.23), (0.36, 0.022, 0.20), "#8a8d92", bevel=0.004)
    p.place((0, y + 0.022, 0.32), rot(180, 14))
    p.box("alu", (0, 0.12, 0), (0.36, 0.24, 0.010), "#8a8d92", bevel=0.003)
    p.glow = 0.9
    p.label("laptop_dj", (0, 0.12, 0.0065), (0.33, 0.21))
    p.glow = 0.0
    p.place()
    p.solid((0, 0.5, 0), (W, 1.0, 0.68))
    return p


def discokugel():
    """Spiegelkugel 0,50 m an der Decke (Ursprung oben), dreht sich mit `spin`."""
    p = Shop("discokugel", ground=False, ao=0.0)
    p.wear = 0.0
    p.lathe("lack", [(0.06, 0), (0.06, -0.05), (0, -0.05)], "#1a1a1b", seg=16)
    p.rod("chrom", (0, -0.05, 0), (0, -0.22, 0), 0.006, "#c9cdd0")
    R, cy = 0.25, -0.46
    p.lathe("chrom", [(0.03, cy + 0.236), (0.03, cy + 0.262), (0, cy + 0.262)], "#8a8d92", seg=14)
    p.blob("matt", (0, cy, 0), (R - 0.0002, R - 0.0002, R - 0.0002), "#3a3d42", seg=44, rings=28)
    rng = seed("disco")
    rows = 15
    for j in range(rows):
        la = math.pi * (j + 0.5) / rows - math.pi / 2
        n = max(4, int(round(2 * math.pi * R * math.cos(la) / 0.054)))
        for i in range(n):
            a = 2 * math.pi * i / n
            c = np.array([R * math.cos(la) * math.sin(a), cy + R * math.sin(la), R * math.cos(la) * math.cos(a)])
            nn = np.array([math.cos(la) * math.sin(a), math.sin(la), math.cos(la) * math.cos(a)])
            u = np.array([math.cos(a), 0, -math.sin(a)])
            v = np.cross(nn, u)
            h = 0.0235
            wob = rng.normal(0, 0.05, 3)
            g = rng.uniform(0.55, 1.0)
            p.glow = 0.25 if rng.random() < 0.18 else 0.0
            q = [c + u * h * a1 + v * h * b1 for a1, b1 in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            p.add("chrom", q, [nn + wob] * 4, [(0, 1, 2), (0, 2, 3)], (g, g, min(1.0, g * 1.04)))
    p.glow = 0.0
    p.marks["licht"] = (0, cy - 0.35, 0)
    return p


def boxen():
    """Lautsprecherturm 0,62 x 1,55 x 0,55, dazu eine Hängebox (Ursprung oben an der Decke)."""
    out = []
    p = Shop("boxenturm", split=0.3, ao=0.15)
    p.wear = 0.67
    for k, (y, h) in enumerate(((0.36, 0.70), (0.98, 0.52), (1.40, 0.30))):
        p.box("lack", (0, y, 0.275), (0.62, h, 0.54), "#1a1a1c", bevel=0.010, n=2)
        if k < 2:
            r = (0.255, 0.20)[k]
            p.lathe("gummi", [(r, 0.546), (r, 0.556), (r - 0.018, 0.562), (r - 0.05, 0.548), (0.06, 0.546)], "#0c0c0d", seg=28, axis="z", center=(0, y, 0))
            p.lathe("matt", [(r * 0.36, 0.5455), (r * 0.30, 0.558), (0, 0.566)], "#3a3c41", seg=18, axis="z", center=(0, y, 0))
            p.lathe("chrom", [(r + 0.006, 0.544), (r + 0.004, 0.552), (r - 0.002, 0.552)], "#8a8d92", seg=28, axis="z", center=(0, y, 0))
        else:
            p.box("matt", (0, y, 0.547), (0.44, 0.16, 0.008), "#0c0c0d", bevel=0.003)
            p.lathe("alu", [(0.055, 0.550), (0.05, 0.556), (0.02, 0.552), (0, 0.553)], "#8a8d92", seg=16, axis="z", center=(0, y, 0))
    p.box("lack", (0, 0.715, 0.275), (0.60, 0.012, 0.50), "#0c0c0d", n=0)
    p.box("lack", (0, 1.245, 0.275), (0.60, 0.014, 0.50), "#0c0c0d", n=0)
    p.solid((0, 0.77, 0.275), (0.62, 1.54, 0.55))
    out.append(p)
    p = Shop("haengebox", ground=False, ao=0.0)
    for s in (-1, 1):
        p.box("eisen", (s * 0.19, -0.14, 0), (0.012, 0.28, 0.04), "#1c1c1e", n=0)
    p.box("eisen", (0, -0.006, 0), (0.40, 0.012, 0.05), "#1c1c1e", n=0)
    p.place((0, -0.30, 0), rot(0, 14))
    p.box("lack", (0, 0, 0), (0.37, 0.36, 0.30), "#1a1a1c", bevel=0.010, n=2)
    p.lathe("gummi", [(0.115, 0.150), (0.115, 0.156), (0.10, 0.160), (0.03, 0.150), (0, 0.156)], "#0c0c0d", seg=22, axis="z", center=(0, -0.04, 0))
    p.lathe("alu", [(0.035, 0.150), (0.03, 0.154), (0, 0.153)], "#8a8d92", seg=14, axis="z", center=(0, 0.125, 0))
    p.place()
    out.append(p)
    return out


def clublichter():
    """Scheinwerfer an der Decke (`strahler_kopf`, Lichtauge einfärbbar), Lichterschiene mit vier Farben (`strahler_vier`, 1,40 m), senkrechter Leuchtstab (`leuchtstab`, 1,50 hoch)."""
    out = []
    p = Shop("strahler_kopf", ground=False, ao=0.0)
    p.box("lack", (0, -0.04, 0), (0.22, 0.08, 0.16), "#17181a", bevel=0.008)
    for s in (-1, 1):
        p.box("lack", (s * 0.105, -0.17, 0), (0.022, 0.24, 0.08), "#17181a", bevel=0.005)
    p.place((0, -0.24, 0), rot(0, 52))
    p.lathe("lack", [(0, -0.11), (0.06, -0.105), (0.078, -0.06), (0.080, 0.10), (0.072, 0.11)], "#17181a", seg=18, axis="z")
    p.rod("lack", (-0.11, 0, 0), (0.11, 0, 0), 0.014, "#17181a")
    p.tint = True
    p.glow = 4.0
    p.lathe("licht", [(0.073, 0.103), (0, 0.108)], "#7ad0ff", seg=18, axis="z")
    p.glow = 0.0
    p.tint = False
    p.place()
    p.marks["licht"] = (0, -0.45, 0.25)
    out.append(p)
    p = Shop("strahler_vier", ground=False, ao=0.0)
    p.rod("alu", (-0.7, -0.10, 0), (0.7, -0.10, 0), 0.022, "#8a8d92", sides=10)
    for s in (-1, 1):
        p.rod("eisen", (s * 0.55, 0, 0), (s * 0.55, -0.10, 0), 0.006, "#1c1c1e")
        p.lathe("eisen", [(0.03, 0), (0.03, -0.01), (0, -0.01)], "#1c1c1e", seg=10, center=(s * 0.55, 0, 0))
    for k, col in enumerate(("#ff3a6a", "#3a7aff", "#38e08a", "#ffb03a")):
        x = -0.51 + 0.34 * k
        p.rod("eisen", (x, -0.10, 0), (x, -0.20, 0), 0.008, "#1c1c1e")
        p.place((x, -0.24, 0.0), rot(14 * (k - 1.5), 48))
        p.lathe("lack", [(0, -0.09), (0.05, -0.085), (0.066, 0.05), (0.075, 0.09), (0.070, 0.09)], "#17181a", seg=16, axis="z")
        p.glow = 3.6
        p.lathe("licht", [(0.068, 0.075), (0, 0.078)], col, seg=16, axis="z")
        p.glow = 0.0
        p.place()
    p.marks["licht"] = (0, -0.5, 0.2)
    out.append(p)
    p = Shop("leuchtstab", ground=False, ao=0.0)
    p.box("alu", (0, 0.75, 0.012), (0.05, 1.5, 0.024), "#1c1c1e", bevel=0.004)
    p.tint = True
    p.glow = 3.0
    p.lathe("licht", [(0.0, 0.02), (0.014, 0.025), (0.014, 1.475), (0, 1.48)], "#ff4f9a", seg=10, center=(0, 0, 0.034))
    p.glow = 0.0
    p.tint = False
    out.append(p)
    return out


def podest():
    """Niedriges Podest 1,40 x 0,14 x 1,10 mit Lichtkante für das DJ-Pult."""
    p = Shop("podest", split=0.3, ao=0.08)
    p.wear = 0.67
    p.box("lack", (0, 0.065, 0), (1.4, 0.13, 1.1), "#151517", bevel=0.006)
    p.box("gummi", (0, 0.133, 0), (1.38, 0.006, 1.08), "#232326", n=0)
    p.glow = 2.6
    p.box("licht", (0, 0.105, 0.5525), (1.36, 0.012, 0.004), "#36e0c8", n=0)
    p.glow = 0.0
    p.solid((0, 0.065, 0), (1.4, 0.13, 1.1))
    return p


# --------------------------------------------------------------------------------------------------- Shisha
def wasserpfeifen():
    """Wasserpfeife, 0,72 hoch, mit Schlauch, Glasbauch einfärbbar."""
    p = Shop("wasserpfeife", ao=0.08)
    p.wear = 0.2
    p.tint = True
    p.alpha = 0.55
    p.lathe("glas", [(0.075, 0.0), (0.088, 0.012), (0.095, 0.05), (0.085, 0.10), (0.045, 0.155), (0.028, 0.19), (0.026, 0.23), (0.032, 0.245)], "#2f6a9a", seg=24)
    p.tint = False
    p.lathe("lack", [(0.0, 0.004), (0.072, 0.005), (0.088, 0.045), (0.079, 0.095), (0, 0.096)], "#9fb8c4", seg=20)
    p.lathe("messing", [(0.034, 0.238), (0.038, 0.25), (0.030, 0.265), (0.018, 0.28), (0.022, 0.30), (0.036, 0.315), (0.036, 0.33), (0.018, 0.345), (0.013, 0.37), (0.020, 0.40), (0.024, 0.43), (0.013, 0.46), (0.011, 0.53), (0.018, 0.55), (0.012, 0.565), (0.011, 0.60)], "#c39a45", seg=18)
    p.lathe("messing", [(0.010, 0.585), (0.085, 0.588), (0.098, 0.597), (0.096, 0.600), (0.084, 0.592), (0, 0.592)], "#c39a45", seg=26)
    p.lathe("terrakotta", [(0.014, 0.590), (0.018, 0.615), (0.034, 0.635), (0.036, 0.665), (0.032, 0.667), (0, 0.660)], "#b2643a", seg=18)
    p.lathe("alu", [(0.037, 0.664), (0.036, 0.669), (0, 0.670)], "#c9cdd0", seg=18)
    p.glow = 1.3
    for k in range(3):
        a = 2.1 * k
        p.box("licht", (0.015 * math.cos(a), 0.678, 0.015 * math.sin(a)), (0.018, 0.018, 0.018), "#e0501c", bevel=0.003, turn=rot(30 * k))
    p.glow = 0.0
    pts = [(0.036, 0.322, 0), (0.075, 0.335, 0.005), (0.13, 0.28, 0.03), (0.16, 0.14, 0.08), (0.15, 0.02, 0.13), (0.06, 0.012, 0.17), (-0.06, 0.012, 0.165), (-0.15, 0.012, 0.10), (-0.185, 0.02, 0.0), (-0.17, 0.10, -0.05), (-0.13, 0.19, -0.06)]
    fine = [tuple(q) for q in curve(pts, 34)]
    p.tube("stoff_fein", fine + [pts[-1]], 0.0085, "#5a1c2a", sides=7)
    p.tube("messing", [pts[-1], (-0.10, 0.27, -0.055), (-0.065, 0.36, -0.045)], [0.010, 0.008, 0.005], "#c39a45", sides=8)
    p.tube("chrom", [(-0.036, 0.322, 0), (-0.06, 0.33, -0.01)], 0.006, "#c9cdd0", sides=6)
    p.rod("messing", (-0.018, 0.33, -0.012), (-0.112, 0.255, -0.056), 0.003, "#c39a45", sides=5)
    p.solid((0, 0.30, 0), (0.22, 0.60, 0.22))
    return p


def sitzecke():
    """Niedrige Polster für die Shisha-Bar: `diwan` 1,20 m (Rücken an der Wand, Sitz 0,46), `diwan_ecke` 0,80 x 0,80, runder `pouf`, `kissen`."""
    out = []
    p = Shop("diwan", split=0.3, ao=0.18)
    p.box("nussbaum", (0, 0.10, 0.42), (1.2, 0.20, 0.80), "#2e1c12", bevel=0.008)
    p.tint = True
    p.box("stoff", (0, 0.33, 0.45), (1.196, 0.26, 0.78), "#6a1f2f", bevel=0.05, n=3)
    for k in range(2):
        p.place((-0.30 + 0.60 * k, 0.45, 0.17), rot(0, -10))
        p.box("stoff", (0, 0.20, 0), (0.592, 0.44, 0.18), "#6a1f2f", bevel=0.06, n=3)
        p.place()
    p.tint = False
    p.box("nussbaum", (0, 0.40, 0.03), (1.2, 0.62, 0.05), "#2e1c12", bevel=0.006)
    p.box("messing", (0, 0.205, 0.823), (1.19, 0.014, 0.008), "#c39a45", n=0)
    for k, col in ((-1, "#d9a441"), (1, "#2f6a78")):
        p.place((k * 0.42, 0.44, 0.33), rot(k * 14, -22))
        p.box("stoff_fein", (0, 0.17, 0), (0.36, 0.34, 0.12), col, bevel=0.055, n=3)
        p.place()
    p.solid((0, 0.23, 0.42), (1.2, 0.46, 0.80))
    p.solid((0, 0.64, 0.10), (1.2, 0.40, 0.20))
    out.append(p)
    p = Shop("pouf", ao=0.12)
    p.tint = True
    p.lathe("leder", [(0.20, 0), (0.245, 0.04), (0.26, 0.20), (0.24, 0.36), (0.18, 0.425), (0.05, 0.445), (0, 0.44)], "#a8622c", seg=24, crease=60)
    p.tint = False
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.tube("stoff", [(r * math.sin(a), y, r * math.cos(a)) for r, y in ((0.202, 0.004), (0.247, 0.045), (0.262, 0.20), (0.242, 0.362), (0.182, 0.428), (0.05, 0.4475))], 0.0035, "#f0e0c0", sides=4)
    p.solid((0, 0.22, 0), (0.46, 0.44, 0.46))
    out.append(p)
    p = Shop("tablett_tee", ao=0.05)                              # Messingtablett mit Kanne und Teegläsern
    p.wear = 0.2
    p.lathe("messing", [(0.0, 0.0), (0.19, 0.0), (0.21, 0.012), (0.208, 0.014), (0.188, 0.004), (0, 0.004)], "#c39a45", seg=30)
    p.lathe("chrom", [(0.045, 0.003), (0.06, 0.03), (0.062, 0.07), (0.04, 0.12), (0.025, 0.135), (0.028, 0.145), (0.012, 0.17), (0, 0.185)], "#c9cdd0", seg=18)
    p.tube("chrom", [(0.055, 0.06, 0), (0.09, 0.08, 0), (0.105, 0.13, 0)], [0.012, 0.008, 0.005], "#c9cdd0", sides=7)
    p.tube("chrom", [(-0.055, 0.045, 0), (-0.095, 0.05, 0), (-0.10, 0.10, 0), (-0.045, 0.118, 0)], 0.005, "#c9cdd0", sides=6)
    for k in range(4):
        a = 0.8 + 1.57 * k
        c = (0.13 * math.cos(a), 0.003, 0.13 * math.sin(a))
        p.lathe("lack", [(0.018, 0.001), (0.017, 0.03), (0.023, 0.055), (0, 0.056)], "#a8501c", seg=12, center=c)
        p.alpha = 0.2
        p.lathe("glas", [(0.0195, 0.0), (0.0185, 0.03), (0.025, 0.065), (0.025, 0.068)], "#e6efef", seg=12, center=c)
        p.leaf("blatt", (c[0], 0.056, c[2]), (c[0] + 0.012, 0.082, c[2] + 0.006), 0.014, "#3f8a3a")
    out.append(p)
    return out


def raumteiler():
    """Gitterwand aus Holz 1,20 x 1,75 x 0,05 (freistehend, Mitte im Ursprung); asiatisch oder für die Shisha-Bar."""
    p = Shop("raumteiler", split=0.4, ao=0.1)
    col = "#4a2a1a"
    p.wear = 0.4
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.575, 0.875, 0), (0.05, 1.75, 0.05), col, bevel=0.005)
        p.box("nussbaum", (s * 0.575, 0.03, 0), (0.07, 0.06, 0.34), col, bevel=0.006)
    for y in (0.14, 0.70, 1.72):
        p.box("nussbaum", (0, y, 0), (1.10, 0.05, 0.045), col, bevel=0.005)
    p.box("nussbaum", (0, 0.42, 0), (1.10, 0.52, 0.016), "#5c3622", n=0)
    for k in range(9):
        p.box("nussbaum", (-0.44 + 0.11 * k, 1.21, 0), (0.016, 0.98, 0.022), col, n=0)
    for k in range(8):
        p.box("nussbaum", (0, 0.82 + 0.112 * k, 0), (1.10, 0.016, 0.018), col, n=0)
    p.solid((0, 0.87, 0), (1.2, 1.75, 0.12))
    return p


def aquarium():
    """Aquarium auf Unterschrank, 0,95 x 1,30 x 0,42, leuchtet. Rücken −z an der Wand."""
    p = Shop("aquarium", split=0.3, ao=0.14)
    p.box("nussbaum", (0, 0.36, 0.21), (0.95, 0.72, 0.40), "#2e1c12", bevel=0.006)
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.235, 0.36, 0.414), (0.45, 0.62, 0.014), "#3b2417", bevel=0.004)
    p.glow = 1.1
    p.box("licht", (0, 0.985, 0.03), (0.88, 0.50, 0.01), "#2f8ab0", n=0)
    p.glow = 0.35
    p.box("terrakotta", (0, 0.75, 0.215), (0.90, 0.06, 0.37), "#c9b08a", bevel=0.01)
    rng = seed("aquarium")
    for k in range(26):
        x, z = rng.uniform(-0.40, 0.40), rng.uniform(0.08, 0.36)
        h = rng.uniform(0.12, 0.36)
        p.leaf("blatt", (x, 0.775, z), (x + rng.uniform(-0.05, 0.05), 0.775 + h, z), 0.022, mix("#2f7a3a", "#8fbb3a", rng.random()), bend=0.02)
    for k in range(5):
        p.blob("terrakotta", (rng.uniform(-0.35, 0.35), 0.79, rng.uniform(0.12, 0.32)), (0.05, 0.035, 0.04), "#6a6a66", rough=0.3)
    p.glow = 0.7
    fish = []
    for k in range(7):                                            # Fische kleben nicht in der Luft: Sie hängen an feinen Wasserlinsen bis zum Grund
        c = np.array([rng.uniform(-0.36, 0.36), rng.uniform(0.90, 1.14), rng.uniform(0.10, 0.34)])
        col = ("#ff7a2a", "#ffd24a", "#ff4a3a")[k % 3]
        p.blob("lack", c, (0.034, 0.017, 0.009), col, seg=10, rings=6)
        p.leaf("lack", c - (0.028, 0, 0), c - (0.062, 0, 0), 0.034, col, side=(0, 1, 0))
        fish.append(c)
    p.glow = 0.0
    p.alpha = 0.22
    p.box("glas", (0, 0.985, 0.215), (0.92, 0.52, 0.39), "#7ac0d8", n=0)
    for c in fish:
        p.alpha = 0.04
        p.rod("glas", c, (c[0], 0.77, c[2]), 0.0015, "#9fd3e6", sides=4)
    p.box("lack", (0, 1.265, 0.215), (0.95, 0.06, 0.42), "#1c1c1e", bevel=0.008)
    p.solid((0, 0.65, 0.21), (0.95, 1.30, 0.42))
    p.marks["licht"] = (0, 1.0, 0.7)
    return p


# --------------------------------------------------------------------------------------------------- Kneipe
def billardtisch():
    """Billardtisch 2,00 x 0,84 x 1,12, Tuch einfärbbar, mit Kugeln und Queue."""
    p = Shop("billardtisch", split=0.3, ao=0.25)
    p.wear = 0.5
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box("nussbaum", (sx * 0.82, 0.32, sz * 0.40), (0.15, 0.64, 0.15), "#3b2114", bevel=0.02, n=2)
    p.box("nussbaum", (0, 0.68, 0), (1.90, 0.18, 1.02), "#4a2a18", bevel=0.012, n=2)
    p.tint = True
    p.box("stoff_fein", (0, 0.772, 0), (1.78, 0.02, 0.90), "#1f6a42", n=0)
    for s in (-1, 1):
        p.box("stoff_fein", (0, 0.798, s * 0.462), (1.74, 0.034, 0.035), "#1f6a42", bevel=0.010)
        p.box("stoff_fein", (s * 0.902, 0.798, 0), (0.035, 0.034, 0.86), "#1f6a42", bevel=0.010)
    p.tint = False
    for s in (-1, 1):
        p.box("nussbaum", (0, 0.79, s * 0.518), (2.0, 0.06, 0.085), "#5a3420", bevel=0.012, n=2)
        p.box("nussbaum", (s * 0.958, 0.79, 0), (0.085, 0.06, 1.0), "#5a3420", bevel=0.012, n=2)
    for x in (-0.895, 0, 0.895):
        for s in (-1, 1):
            p.lathe("gummi", [(0.052, 0.0), (0.052, 0.002), (0, 0.0025)], "#0a0a0a", seg=16, center=(x, 0.8145 if x else 0.8145, s * 0.462))
    cols = ["#e6b81c", "#1c3f9a", "#c2201c", "#4a1f6a", "#d9641f", "#1f6a35", "#6a1c1c", "#141414", "#e6b81c", "#f4f1ea"]
    pos = [(0.45, 0.0), (0.51, 0.033), (0.51, -0.033), (0.57, 0.062), (0.57, 0.0), (0.57, -0.066), (0.22, 0.21), (-0.18, -0.26), (0.05, 0.30), (-0.52, 0.02)]
    for (x, z), c in zip(pos, cols):
        p.blob("keramik", (x, 0.811, z), (0.0286, 0.0286, 0.0286), c, seg=14, rings=9)
    p.tube("kiefer", [(-1.0, 0.835, 0.56), (-0.2, 0.820, 0.18), (0.10, 0.811, 0.02)], [0.015, 0.010, 0.006], "#d9b27a", sides=8)
    p.solid((0, 0.41, 0), (2.0, 0.82, 1.1))
    return p


def queues():
    """Queueständer an der Wand, 0,60 x 1,50; Unterkante im Ursprung."""
    p = Shop("queues", ground=False, ao=0.08)
    p.box("nussbaum", (0, 0.05, 0.05), (0.60, 0.06, 0.10), "#3b2114", bevel=0.006)
    p.box("nussbaum", (0, 0.72, 0.012), (0.56, 1.30, 0.022), "#4a2a18", bevel=0.005)
    p.box("nussbaum", (0, 1.08, 0.045), (0.60, 0.05, 0.08), "#3b2114", bevel=0.006)
    for k in range(5):
        x = -0.22 + 0.11 * k
        p.lathe("nussbaum" if k % 2 else "kiefer", [(0.014, 0.078), (0.013, 0.45), (0.010, 0.80), (0.006, 1.48), (0, 1.482)], ("#d9b27a", "#6a2a1c")[k % 2], seg=9, center=(x, 0, 0.060))
    return p


def kamin():
    """Kachelofen für Brauhaus und Kneipe, 0,85 x 1,95 x 0,55, grün glasiert (einfärbbar), mit Glut. Rücken −z."""
    p = Shop("kachelofen", split=0.0, ao=0.18)
    p.wear = 0.3
    p.box("granit", (0, 0.06, 0.28), (0.92, 0.12, 0.60), "#5c5a57", bevel=0.01)
    p.box("matt", (0, 0.98, 0.27), (0.80, 1.74, 0.48), "#2a2622", n=0)
    p.tint = True
    for j in range(8):
        w = 0.82 if j < 5 else 0.70
        for i in range(4):
            if j in (1, 2) and i in (1, 2):
                continue
            s = w / 4
            p.box("emaille", (-w / 2 + s * (i + 0.5), 0.225 + 0.205 * j, 0.500 if j < 5 else 0.47), (s - 0.006, 0.199, 0.04 if j < 5 else 0.10), "#2f6a4a", bevel=0.016)
        for sd in (-1, 1):
            for i in range(2):
                p.box("emaille", (sd * (0.405 if j < 5 else 0.365), 0.225 + 0.205 * j, 0.145 + 0.235 * i), (0.04 if j < 5 else 0.12, 0.199, 0.229), "#2f6a4a", bevel=0.014)
    p.box("emaille", (0, 1.145, 0.28), (0.90, 0.05, 0.56), "#24543a", bevel=0.018, n=2)
    p.box("emaille", (0, 1.87, 0.28), (0.84, 0.07, 0.54), "#24543a", bevel=0.025, n=2)
    p.tint = False
    p.box("eisen", (0, 0.53, 0.512), (0.41, 0.40, 0.03), "#1c1c1e", bevel=0.006)
    p.glow = 2.2
    p.label("ofen_glut", (0, 0.53, 0.5285), (0.30, 0.26))
    p.glow = 0.0
    for k in range(3):
        p.box("eisen", (-0.075 + 0.075 * k, 0.53, 0.533), (0.012, 0.28, 0.010), "#1c1c1e", n=0)
    p.rod("messing", (0.17, 0.49, 0.525), (0.17, 0.49, 0.56), 0.006, "#c39a45")
    p.blob("messing", (0.17, 0.49, 0.563), (0.014, 0.014, 0.012), "#c39a45")
    p.solid((0, 0.95, 0.28), (0.86, 1.90, 0.56))
    p.marks["licht"] = (0, 0.6, 0.9)
    return p


BUILD = [barregale, zapfsaeule, cocktails, dj_pult, discokugel, boxen, clublichter, podest, wasserpfeifen, sitzecke, raumteiler, aquarium, billardtisch, queues, kamin]
