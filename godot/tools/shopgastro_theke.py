"""Gastronomie, Teil 2: Eistheke, Auslagen für die Kühltheke, Würste am Haken, Regale für Wein, Tee und Feinkost, Küche. Aufruf über build_shop_gastro.py."""
import math

import numpy as np
from shapely.geometry import Polygon

from propkit import disc
from shopfood_cool import extrude
from shopfood_doener import STEEL, STEEL_DARK, heap, pan
from shopkit import Shop, arc3, fit_text, mix, rot, rrect, seed, srgb

WINE = [("Rheinhang", "Riesling", "#f3ecd9", "#5a4a1c"), ("Alter Turm", "Spätburgunder", "#e9dfc8", "#7a1c22"), ("Haus Linde", "Grauburgunder", "#20352b", "#e2c98a"), ("Kellerblick", "Dornfelder", "#2a1418", "#d9a55a"),
        ("Sonnenrain", "Silvaner", "#f4e3b0", "#6a3a1a"), ("Mondberg", "Rosé", "#f3d9d2", "#8a2a3a")]
TEE = [("ASSAM", "#7a1f1c", "#f0d79a"), ("DARJEELING", "#1f4a3a", "#f0dfb0"), ("SENCHA", "#5a7a3a", "#f6f0d6"), ("ROOIBOS", "#b2521f", "#fbe9c8"), ("EARL", "#26324f", "#e6d3a0"), ("FRÜCHTE", "#8a1f4a", "#f8dfe0"),
       ("MINZE", "#2f7a6a", "#eaf6e6"), ("JASMIN", "#e6dcc0", "#5a4a2a"), ("INGWER", "#d9a02f", "#3a2410"), ("HAUS", "#1b1b1d", "#d9b25a")]
JAR = [("Oliven", "#e9dfc2", "#3a5a26"), ("Pesto", "#f4efe0", "#2f6a3a"), ("Tomaten", "#f6e6c9", "#b2321f"), ("Honig", "#f3d28a", "#6a3a10"), ("Kapern", "#dfe6cf", "#3f5a3a"), ("Senf", "#7a2418", "#f0d79a")]


def cells(s):
    for k, (a, b, bg, ink) in enumerate(WINE):
        im, d = s.cell("wein_%d" % k, 110, 90, bg)
        d.rectangle((5, 5, 105, 85), outline=ink, width=2)
        fit_text(d, (12, 14, 98, 44), a, "brush" if k % 2 else "serif", ink)
        d.line((30, 50, 80, 50), fill=ink, width=2)
        fit_text(d, (16, 56, 94, 76), b, "script", ink)
    for k, (a, bg, ink) in enumerate(TEE):
        im, d = s.cell("tee_%d" % k, 100, 100, bg)
        d.rectangle((6, 6, 94, 94), outline=ink, width=3)
        fit_text(d, (12, 30, 88, 58), a, "jugend", ink)
        fit_text(d, (22, 62, 78, 80), "loser Tee", "script", ink)
    for k, (a, bg, ink) in enumerate(JAR):
        im, d = s.cell("glas_%d" % k, 80, 60, bg)
        d.rectangle((3, 3, 77, 57), outline=ink, width=2)
        fit_text(d, (8, 10, 72, 40), a, "brush", ink)
        fit_text(d, (18, 42, 62, 54), "im Haus gemacht", "sans", ink)
    names = ["Vanille", "Schoko", "Erdbeer", "Mango", "Pistazie", "Zitrone", "Haselnuss", "Heidelbeer", "Stracciatella", "Mohn", "Himbeer", "Karamell"]
    for k, a in enumerate(names):
        im, d = s.cell("sorte_%d" % k, 90, 34, "#f8f4ea")
        fit_text(d, (4, 3, 86, 31), a, "brush", "#5a2f3a")
    im, d = s.cell("ofen_glut", 160, 90, "#1a0a05")
    rng = seed("glut")
    for _ in range(420):
        x, y = rng.uniform(0, 160), 90 - abs(rng.normal(0, 26))
        q = rng.uniform(2, 7)
        d.ellipse((x - q, y - q * 1.5, x + q, y + q), fill=["#ff7a1a", "#ffb03a", "#d9380f", "#ffdf8a", "#7a1c08"][int(rng.integers(5))])
    im, d = s.cell("bons", 60, 110, "#f8f6ef")
    for j in range(9):
        d.line((8, 14 + j * 10, 30 + (j * 17) % 24, 14 + j * 10), fill="#4a4a4a", width=3)


ICE = [("#f4e6b4", ["#f8eec8", "#ecd994"]), ("#4a2a1a", ["#5c3522", "#38200f"]), ("#e8808a", ["#f09aa2", "#c9404f"]), ("#f0a83a", ["#f6bd5a", "#e2902a"]), ("#a9bf6a", ["#bccf82", "#8a9f4a"]), ("#f3efb8", ["#faf6d0", "#e6dd8a"]),
       ("#b98a5a", ["#c99c6c", "#9a6c3e"]), ("#6a4a8a", ["#7d5c9e", "#4c3068"]), ("#f2ece0", ["#3a2418", "#f8f4ea"]), ("#b9b2b0", ["#3a3840", "#cfc9c6"]), ("#c92f4a", ["#d94a62", "#a01c34"]), ("#cf9440", ["#dba85a", "#a86c22"])]


def eistheke():
    """Eistheke 1,20 m, Kundenseite +z, 1,28 hoch: zwölf Wannen mit Eis, gebogene Scheibe, einfärbbare Front. Bedienung von −z."""
    p = Shop("eistheke", split=0.3, ao=0.2)
    W = 1.2
    p.box("matt", (0, 0.05, -0.02), (W, 0.10, 0.56), "#141518", n=0)
    p.box("stahl", (0, 0.47, -0.02), (W, 0.74, 0.60), "#c3c8cb", n=0)
    p.tint = True
    p.glow = 0.045
    p.box("lack", (0, 0.44, 0.30), (W, 0.66, 0.045), "#f0a9b4", bevel=0.012, n=2)
    p.glow = 0.0
    p.tint = False
    p.box("messing", (0, 0.785, 0.315), (W, 0.018, 0.03), "#c9a24a", bevel=0.004)
    p.box("messing", (0, 0.115, 0.312), (W, 0.014, 0.03), "#c9a24a", bevel=0.004)
    p.box("stahl", (0, 0.82, 0.29), (W, 0.055, 0.05), STEEL, bevel=0.006)
    p.box("stahl", (0, 0.90, -0.335), (W, 0.13, 0.05), STEEL, bevel=0.006)
    p.place((0, 0.865, -0.02), rot(0, 6))
    p.box("stahl", (0, -0.018, 0), (W, 0.02, 0.61), "#9aa1a6", n=0)
    pw, pd = W / 4, 0.196
    for r in range(3):
        for k in range(4):
            i = r * 4 + k
            c = (-W / 2 + pw * (k + 0.5), 0.004, -0.20 + r * 0.20)
            pan(p, c, (pw - 0.010, pd - 0.006), 0.07, "#d3d7da")
            base, bits = ICE[(i * 5 + 1) % 12]
            heap(p, (c[0], -0.004, c[2]), (pw - 0.028, pd - 0.024), base, bits, "eis%d" % i, h=0.062 - 0.012 * (i % 3), n=(7, 5), count=10, bit=(0.03, 0.007, 0.018), curl=0.35)
            p.label("sorte_%d" % ((i * 5 + 1) % 12), (c[0], 0.030, c[2] + pd / 2 - 0.004), (0.10, 0.038), turn=rot(0, -18))
            p.box("plastik", (c[0], 0.014, c[2] + pd / 2 - 0.007), (0.012, 0.034, 0.006), "#d9d4c8", n=0)
            if i in (1, 4, 7, 10):
                p.box("chrom", (c[0] + 0.05, 0.062, c[2] - 0.045), (0.028, 0.004, 0.14), "#cfd2d4", bevel=0.0015, turn=rot(12, 24))
    p.place()
    prof = [(0.300, 0.845), (0.335, 0.98), (0.330, 1.10), (0.285, 1.20), (0.20, 1.258), (0.06, 1.275)]
    p.alpha = 0.10
    extrude(p, "glas", Polygon(prof + [(z - 0.005, y - 0.004) for z, y in reversed(prof)]), -W / 2 + 0.012, W / 2 - 0.012, "#dff0f0", crease=50)
    for s in (-1, 1):
        x = s * (W / 2 - 0.012)
        p.tube("messing", [(x, y, z) for z, y in prof] + [(x, 1.262, -0.10), (x, 0.96, -0.33)], 0.008, "#c9a24a", sides=7)
    p.box("glas", (0, 1.279, -0.03), (W - 0.02, 0.008, 0.20), "#dff0f0", n=0)
    p.box("alu", (0, 1.262, 0.055), (W - 0.03, 0.022, 0.03), "#c9a24a", bevel=0.004)
    p.glow = 2.8
    p.box("licht", (0, 1.249, 0.055), (W - 0.07, 0.005, 0.018), "#fff3dc", n=0)
    p.glow = 0.0
    p.marks["ablage"] = (0, 1.284, -0.03)
    p.solid((0, 0.62, -0.01), (W, 1.24, 0.66))
    return p


# --------------------------------------------------------------------------------------------------- Auslagen (stehen auf boden1 der vitrine_kuehl)
def _schild(p, c, k=0):
    p.box("plastik", (c[0], c[1] + 0.022, c[2]), (0.055, 0.034, 0.002), "#f7f2e6", n=0, turn=rot(0, -16))
    p.box("plastik", (c[0], c[1] + 0.006, c[2] + 0.002), (0.012, 0.012, 0.008), "#2a2a2c", n=0)
    p.box("matt", (c[0], c[1] + 0.0225, c[2] + 0.0014), (0.036, 0.006, 0.0008), ("#b3261c", "#2a2a2c")[k % 2], n=0, turn=rot(0, -16))


def _kraut(p, c, n=9, name=""):
    rng = seed(p.name + "kraut" + name + str(c))
    for _ in range(n):
        a = rng.uniform(0, 6.28)
        p.leaf("blatt", c, (c[0] + 0.035 * math.cos(a), c[1] + rng.uniform(0.012, 0.03), c[2] + 0.035 * math.sin(a)), 0.018, mix("#3f7a34", "#6fa03e", rng.random()), bend=0.01)


def _wurst(p, a, b, r, col, sag=0.0, sides=9, n=7):
    a, b = np.array(a, float), np.array(b, float)
    pts, rr = [], []
    for k in range(n + 1):
        t = k / n
        pts.append(a + (b - a) * t + np.array([0, -sag * math.sin(math.pi * t), 0]))
        rr.append(r * (0.35 if k in (0, n) else (0.85 if k in (1, n - 1) else 1.0)))
    p.tube("feucht", pts, rr, col, sides=sides)


def auslagen():
    """Füllungen für die Kühltheke, 0,94 x 0,52, stehen auf `boden1`: Fleisch, Wurst, Vorspeisen, Käse."""
    out = []
    # Fleisch
    p = Shop("auslage_fleisch", ao=0.08)
    p.wear = 0.0
    rng = seed("fleisch")
    for k in range(3):
        x = -0.315 + 0.315 * k
        p.box("stahl", (x, 0.006, 0), (0.30, 0.012, 0.50), "#dfe3e5", bevel=0.004)
    for k in range(5):                                            # Steaks, schräg geschichtet
        p.box("feucht", (-0.315, 0.036, -0.17 + 0.075 * k), (0.20, 0.022, 0.11), mix("#a82a22", "#c24236", rng.random()), bevel=0.010, n=2, turn=rot(4 * rng.normal(), -22))
        p.box("feucht", (-0.225, 0.040, -0.17 + 0.075 * k), (0.022, 0.0215, 0.108), "#f0dcc8", bevel=0.008, n=2, turn=rot(0, -22))
    heap(p, (0, 0.012, -0.12), (0.26, 0.22), "#b84a42", ["#c9645a", "#e2a89c", "#a83a34"], "hack", h=0.07, count=60, bit=(0.026, 0.004, 0.006))
    for i in range(3):
        for j in range(2):
            p.lathe("essen", [(0.030, 0.011), (0.038, 0.020), (0.036, 0.036), (0.022, 0.042), (0, 0.043)], "#7a4a26", seg=14, center=(-0.085 + 0.085 * i, 0, 0.06 + 0.10 * j))
    for k in range(6):                                            # Bratwürste
        _wurst(p, (0.20, 0.028 + 0.001 * (k % 2), -0.21 + 0.036 * k), (0.43, 0.028, -0.20 + 0.036 * k), 0.016, mix("#d9a08a", "#e6b8a0", rng.random()))
    for k in range(4):
        p.box("feucht", (0.315, 0.034, 0.05 + 0.052 * k), (0.20, 0.018, 0.07), "#c9635a", bevel=0.008, n=2, turn=rot(3 * rng.normal(), -20))
    for c in ((-0.167, 0.012, 0.18), (0.167, 0.012, 0.18), (-0.167, 0.012, -0.12), (0.167, 0.012, -0.12)):
        _kraut(p, c)
    for k in range(3):
        _schild(p, (-0.315 + 0.315 * k, 0.010, 0.246), k)
    out.append(p)
    # Wurst und Aufschnitt
    p = Shop("auslage_wurst", ao=0.08)
    p.wear = 0.0
    rng = seed("wurst")
    for k in range(3):
        p.box("stahl", (-0.315 + 0.315 * k, 0.006, 0), (0.30, 0.012, 0.50), "#dfe3e5", bevel=0.004)
    for k, (cut, skin) in enumerate((("#e2a099", "#c98a5a"), ("#a8322a", "#5a1c16"), ("#d9857a", "#e9d9c0"), ("#c8584a", "#7a2a1c"))):
        z = -0.19 + 0.105 * k
        p.lathe("feucht", [(0.0, -0.13), (0.036, -0.125), (0.040, -0.10), (0.040, 0.10)], skin, seg=16, axis="x", center=(-0.33, 0.050, z))
        p.lathe("feucht", [(0.040, 0.10), (0.036, 0.101), (0, 0.101)], cut, seg=16, axis="x", center=(-0.33, 0.050, z))
        for j in range(3):
            p.lathe("feucht", [(0.038, 0), (0.038, 0.004), (0, 0.0042)], cut, seg=14, center=(-0.196 + 0.012 * j, 0.012 + 0.0035 * j, z), axis="y")
    for r in range(4):
        for j in range(6):
            t = rot(90, -58)
            p.box("feucht", (-0.10 + 0.036 * j, 0.034, -0.19 + 0.115 * r), (0.085, 0.085, 0.004), ("#e8a9a0", "#b8443a", "#ecd27a", "#d98a78")[r], bevel=0.0018, turn=t)
    p.blob("feucht", (0.32, 0.066, -0.11), (0.11, 0.056, 0.10), "#8a4a2a", rough=0.15, seg=18, rings=10)
    p.lathe("feucht", [(0.078, 0), (0.078, 0.004), (0, 0.0045)], "#d98a80", seg=18, axis="x", center=(0.212, 0.082, -0.11))
    for k in range(7):
        _wurst(p, (0.21, 0.0245, 0.045 + 0.0255 * k), (0.43, 0.0245, 0.04 + 0.0255 * k), 0.0135, mix("#a8452a", "#7a2a18", rng.random()))
    for c in ((-0.158, 0.010, 0.22), (0.158, 0.010, 0.06), (0.158, 0.010, -0.2)):
        _kraut(p, c)
    for k in range(3):
        _schild(p, (-0.315 + 0.315 * k, 0.010, 0.246), k)
    out.append(p)
    # Vorspeisen in Tonschalen
    p = Shop("auslage_antipasti", ao=0.08)
    p.wear = 0.0
    fills = [("Oliven", "#3f4a1c", ["#5a6a26", "#6f7f34", "#2a1f2a"], (0.018, 0.012, 0.014)), ("Paprika", "#b2321f", ["#c9421f", "#d9641f", "#e0a02a"], (0.05, 0.006, 0.02)), ("Kaese", "#eae4d2", ["#f6f2e6", "#efe8d6"], (0.022, 0.018, 0.02)),
             ("Tomate", "#8a1f16", ["#a82a1c", "#7a1a12"], (0.034, 0.007, 0.022)), ("Aubergine", "#4a2f3a", ["#5c3a48", "#d9c08a", "#3a222c"], (0.045, 0.006, 0.03)), ("Hummus", "#dcc08a", ["#e6cf9e", "#c9a868"], (0.03, 0.003, 0.02)),
             ("Artischocke", "#a8a45a", ["#bdb872", "#8a8640"], (0.032, 0.012, 0.022)), ("Peperoni", "#8f9f2f", ["#a8b83a", "#b8c85a"], (0.05, 0.009, 0.012))]
    for i, (nm, base, bits, bit) in enumerate(fills):
        c = (-0.354 + 0.236 * (i % 4), 0, -0.125 + 0.25 * (i // 4))
        p.lathe("terrakotta", [(0.075, 0), (0.09, 0.01), (0.108, 0.058), (0.112, 0.062), (0.104, 0.062), (0.094, 0.044), (0, 0.040)], ("#b2643a", "#e9dfc8", "#2f6a78")[i % 3], seg=20, center=c)
        p.lathe("feucht", [(0.0985, 0.049), (0.05, 0.062), (0, 0.066)], base, seg=18, center=c)
        rng = seed("anti" + nm)
        for _ in range(26):
            a, q = rng.uniform(0, 6.28), math.sqrt(rng.random()) * 0.082
            k = rng.uniform(0.8, 1.2)
            p.rbox("feucht", (c[0] + q * math.sin(a), 0.064 - 9.0 * 0.12 * q * q / 0.1 * 0.12, c[2] + q * math.cos(a)), (bit[0] * k, bit[1] * 1.3, bit[2] * k), bits[int(rng.integers(len(bits)))], n=0, turn=rot(rng.uniform(0, 180), rng.uniform(-18, 18)))
        _kraut(p, (c[0] + 0.02, 0.060, c[2] - 0.03), 4, nm)
        _schild(p, (c[0], 0.0, c[2] + 0.121), i)
    p.box("glas", (0, 0.0015, 0), (0.94, 0.003, 0.52), "#cfe8e4", n=0)
    out.append(p)
    # Käse
    p = Shop("auslage_kaese", ao=0.08)
    p.wear = 0.0
    p.box("eiche", (-0.24, 0.011, 0), (0.45, 0.022, 0.50), "#9a6a3e", bevel=0.005)
    p.box("marmor", (0.24, 0.011, 0), (0.45, 0.022, 0.50), "#e4e2dc", bevel=0.005)
    for k, (r, h, col, rind, c, a) in enumerate(((0.12, 0.085, "#ecd07a", "#c98f2a", (-0.33, -0.10), 230), (0.10, 0.06, "#f3ead0", "#e9e3d4", (-0.11, -0.13), 280), (0.09, 0.075, "#e6b450", "#8a2a1c", (-0.34, 0.15), 200),
                                                 (0.085, 0.05, "#f6f1e2", "#d9d6cc", (-0.12, 0.12), 300), (0.11, 0.09, "#e9c46a", "#4a3a2a", (0.12, -0.11), 210), (0.08, 0.045, "#dfe3dc", "#8fa0a0", (0.35, -0.13), 260))):
        q = Polygon([(0, 0)] + [(r * math.cos(math.radians(t)), r * math.sin(math.radians(t))) for t in range(0, a + 1, 15)])
        p.place((c[0], 0.0215 + h, c[1]), rot(40 * k, 90))
        p.plate("feucht", q, 0.0, h, col, bevel=0.003, side=rind)
        p.place()
        _schild(p, (c[0] + 0.03, 0.020, c[1] + r + 0.014 if c[1] < 0 else min(c[1] + r + 0.014, 0.24)), k)
    for k in range(9):
        p.box("feucht", (0.10 + 0.034 * (k % 5), 0.0385 + 0.0335 * (k // 5), 0.13), (0.031, 0.034, 0.10), "#f6f3ea", bevel=0.003, turn=rot(2.0 * ((k * 3) % 3 - 1)))
    for k in range(3):
        p.lathe("essen", [(0.03, 0.021), (0.036, 0.03), (0.036, 0.045), (0.03, 0.053), (0, 0.054)], ("#f4efe0", "#3a3a3c", "#b2643a")[k], seg=14, center=(0.33 + 0.045 * (k - 1), 0, 0.08 + 0.075 * (k % 2)))
    out.append(p)
    return out


def wursthaken():
    """Stange mit Haken, 1 m: Würste, Schinken, Salami. Ursprung an der Wand auf Höhe der Stange, hängt rund 0,75 m tief."""
    p = Shop("wursthaken", ground=False, ao=0.08)
    p.wear = 0.33
    for s in (-1, 1):
        p.box("eisen", (s * 0.44, 0, 0.006), (0.05, 0.12, 0.012), "#1d1d1f", bevel=0.003)
        p.rod("eisen", (s * 0.44, 0, 0.01), (s * 0.44, 0, 0.15), 0.009, "#1d1d1f")
    p.rod("chrom", (-0.5, 0, 0.15), (0.5, 0, 0.15), 0.011, "#cfd3d6", sides=10)
    rng = seed("haken")
    kinds = ["kette", "salami", "schinken", "ring", "salami", "kette", "schinken", "ring"]
    for k, kind in enumerate(kinds):
        x = -0.43 + 0.123 * k
        z = 0.15
        p.tube("chrom", arc3((x, 0.0, z), 0.0135, 0, 180, 5, "zy") + [(x, -0.03, z - 0.0135), (x, -0.052, z - 0.004), (x, -0.045, z + 0.010)], 0.0028, "#cfd3d6", sides=5)
        top = -0.045
        if kind == "kette":
            for j in range(4):
                a = (x + 0.010 * (-1) ** j, top - 0.150 * j, z)
                b = (x - 0.010 * (-1) ** j, top - 0.150 * (j + 1), z)
                _wurst(p, a, b, 0.018, mix("#9a3a24", "#b8552f", rng.random()))
        elif kind == "ring":
            for q in (0, 1):
                r = 0.085 + 0.012 * q
                p.tube("feucht", [(x + 0.55 * r * math.sin(a), top - r * 1.35 + 1.35 * r * math.cos(a), z + 0.03 * q - 0.004 + 0.012 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 18)], 0.0155, ("#7a2a18", "#8a3a20")[q], sides=8, cap=False)
        elif kind == "salami":
            p.rod("stoff", (x, top + 0.004, z), (x, top - 0.07, z), 0.002, "#e9e2d0", sides=4)
            p.lathe("feucht", [(0.0, top - 0.44), (0.022, top - 0.43), (0.030, top - 0.39), (0.031, top - 0.12), (0.022, top - 0.075), (0.004, top - 0.06), (0, top - 0.06)], ("#5a1f18", "#d9cdb8")[k % 2], seg=14, center=(x, 0, z))
            for j in range(4):
                p.lathe("stoff", [(0.0308, -0.002), (0.0322, 0), (0.0308, 0.002)], "#e9e2d0", seg=14, center=(x, top - 0.15 - 0.075 * j, z))
        else:
            p.lathe("feucht", [(0.0, top - 0.50), (0.05, top - 0.485), (0.078, top - 0.41), (0.074, top - 0.29), (0.045, top - 0.15), (0.022, top - 0.05), (0.018, top + 0.002), (0, top + 0.006)], ("#8a4326", "#9a5230")[k % 2], seg=18, center=(x, 0, z))
    return p


def aufschnitt():
    """Aufschnittmaschine mit rundem Messer."""
    p = Shop("aufschnitt", ao=0.08)
    p.wear = 0.4
    p.box("lack", (0, 0.05, 0), (0.46, 0.07, 0.34), "#b2261c", bevel=0.02, n=2)
    for x in (-0.18, 0.18):
        for z in (-0.12, 0.12):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.02)], "#1a1a1b", seg=10, center=(x, 0, z))
    p.box("lack", (0.12, 0.17, -0.05), (0.13, 0.20, 0.14), "#b2261c", bevel=0.03, n=2)
    p.lathe("chrom", [(0.135, 0), (0.14, 0.004), (0.12, 0.012), (0.04, 0.016), (0, 0.018)], "#d9dcde", seg=32, axis="z", center=(0.02, 0.235, 0.015))
    p.lathe("lack", [(0.05, 0.012), (0.05, 0.03), (0.03, 0.038), (0, 0.038)], "#b2261c", seg=20, axis="z", center=(0.02, 0.235, 0.015))
    p.lathe("chrom", [(0.03, 0), (0.03, -0.05)], "#c9cdd0", seg=12, axis="z", center=(0.05, 0.22, 0.02))
    p.box("stahl", (-0.12, 0.10, 0.10), (0.20, 0.014, 0.16), STEEL, bevel=0.004)
    p.rod("chrom", (-0.12, 0.08, 0.10), (-0.12, 0.10, 0.10), 0.012, "#c9cdd0")
    p.box("stahl", (-0.20, 0.17, 0.10), (0.012, 0.14, 0.16), STEEL, bevel=0.003)
    p.solid((0, 0.18, 0), (0.46, 0.36, 0.34))
    return p


def hackblock():
    """Hackklotz mit Beil und Messern."""
    p = Shop("hackblock", split=0.2, ao=0.18)
    p.wear = 1.0
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box("eiche", (sx * 0.24, 0.23, sz * 0.18), (0.08, 0.46, 0.08), "#6b4426", bevel=0.008)
    for i in range(6):
        p.box("eiche", (-0.25 + 0.1 * i, 0.64, 0), (0.0995, 0.38, 0.48), mix("#b98a58", "#a87646", (i * 3 % 5) / 5), bevel=0.004)
    for y in (0.54, 0.76):
        p.box("eisen", (0, y, 0), (0.612, 0.03, 0.492), "#3a3835", bevel=0.003)
    p.place((0.10, 0.828, 0.02), rot(24))
    p.box("chrom", (0, 0.005, 0), (0.16, 0.006, 0.10), "#c9cdd0", bevel=0.002)
    p.box("nussbaum", (0.145, 0.008, -0.030), (0.14, 0.022, 0.028), "#3b2417", bevel=0.007, n=2)
    p.place()
    p.place((-0.15, 0.829, 0.06), rot(-40))
    p.box("chrom", (0, 0.003, 0), (0.19, 0.003, 0.028), "#d3d6d8", bevel=0.001)
    p.box("plastik", (0.15, 0.007, 0), (0.12, 0.016, 0.024), "#1f1f21", bevel=0.005, n=2)
    p.place()
    p.solid((0, 0.42, 0), (0.60, 0.84, 0.48))
    return p


# --------------------------------------------------------------------------------------------------- Regale
def _flasche_stehend(p, c, k, white=False, seg=8):
    g = "#c9c27a" if white else ("#20301c", "#1c2a1a", "#2a1a14")[k % 3]
    p.lathe("keramik", [(0.0365, 0), (0.0372, 0.185), (0.03, 0.208), (0.0145, 0.238), (0.014, 0.300)], g, seg=seg, center=c, crease=50)
    p.wrap("wein_%d" % k, 0.0378, 0.05, 0.13, arc=(-88, 88), seg=6, center=c)
    p.lathe("lack", [(0.0155, 0.246), (0.0158, 0.303), (0, 0.304)], ("#7a1c22", "#c9a24a", "#1c1c1e", "#8a8a5a")[k % 4], seg=seg, center=c)


def _flasche_liegend(p, c, k, seg=8):
    """Liegt, der Hals schaut nach +z; nur was man sieht."""
    g = ("#20301c", "#1c2a1a", "#2a1a14")[k % 3]
    p.lathe("keramik", [(0.0370, -0.17), (0.0372, 0.03), (0.03, 0.052), (0.0145, 0.082)], g, seg=seg, axis="z", center=c, crease=50)
    p.lathe("lack", [(0.0155, 0.082), (0.0158, 0.143), (0, 0.144)], ("#7a1c22", "#c9a24a", "#1c1c1e", "#8a8a5a", "#e6e0d0")[k % 5], seg=seg, axis="z", center=c)


def weinregale():
    """Weinregal 1,00 x 2,15 x 0,36: oben stehende Flaschen, unten liegende im Fachwerk; `weinregal_rauten` mit Rautenfächern. Rücken −z."""
    out = []
    p = Shop("weinregal", ao=0.14, split=0.4)
    dk, md = "#4a2c19", "#6b4426"
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.485, 1.075, 0.17), (0.03, 2.15, 0.34), dk, bevel=0.004)
    p.box("nussbaum", (0, 1.075, 0.008), (0.96, 2.10, 0.014), "#2f1c12", n=0)
    p.box("nussbaum", (0, 2.135, 0.175), (1.02, 0.04, 0.37), md, bevel=0.008, n=2)
    p.box("nussbaum", (0, 0.05, 0.16), (0.95, 0.10, 0.30), dk, n=0)
    rng = seed("weinregal")
    for j, y in enumerate((1.66, 1.24, 0.96)):
        p.box("nussbaum", (0, y, 0.165), (0.945, 0.024, 0.32), md, bevel=0.003)
        if j < 2:
            p.glow = 1.6
            p.box("licht", (0, y - 0.0145, 0.30), (0.90, 0.005, 0.012), "#ffcf8a", n=0)
            p.glow = 0.0
            for i in range(10):
                if (i + j * 3) % 9 == 5:
                    continue
                _flasche_stehend(p, (-0.41 + 0.091 * i, y + 0.012, 0.20 + rng.normal(0, 0.004)), (i // 2 + j * 3) % 6, (i // 2 + j) % 3 == 0)
            for i in range(5):
                p.box("papier", (-0.36 + 0.182 * i, y, 0.3255), (0.06, 0.022, 0.002), "#f4ecd8", n=0)
    for i in range(1, 8):                                        # Fächer für liegende Flaschen
        p.box("nussbaum", (-0.47 + 0.1175 * i, 0.525, 0.165), (0.012, 0.85, 0.31), md, n=0)
    for j in range(7):
        y = 0.10 + 0.1215 * j
        p.box("nussbaum", (0, y + 0.004, 0.165), (0.94, 0.010, 0.31), md, n=0)
        for i in range(8):
            if (i * 5 + j * 3) % 11 != 4:
                _flasche_liegend(p, (-0.41 + 0.1175 * i, y + 0.0461, 0.195), (i * 7 + j * 5) % 5)
    p.solid((0, 1.05, 0.18), (1.0, 2.1, 0.36))
    out.append(p)
    p = Shop("weinregal_rauten", ao=0.14, split=0.4)
    p.box("eiche", (0, 0.03, 0.17), (1.0, 0.06, 0.30), "#5c3820", n=0)
    for s in (-1, 1):
        p.box("eiche", (s * 0.485, 1.05, 0.17), (0.03, 2.10, 0.34), "#8a5c34", bevel=0.004)
    p.box("eiche", (0, 1.05, 0.008), (0.96, 2.06, 0.014), "#5c3820", n=0)
    for y in (0.072, 0.73, 1.39, 2.05):
        p.box("eiche", (0, y, 0.17), (0.945, 0.026, 0.33), "#9a6a3e", bevel=0.003)
    rng = seed("rauten")
    for f, y0 in enumerate((0.085, 0.743, 1.403)):
        w, h = 0.47, 0.632
        for i in range(2):
            cx = -0.235 + 0.47 * i
            for s in (-1, 1):
                L = math.hypot(w, h)
                p.box("eiche", (cx, y0 + h / 2, 0.165 + 0.001 * s), (L - 0.012, 0.014, 0.30), "#8a5c34", n=0, turn=rot(0, 0, s * math.degrees(math.atan2(h, w))))
            spots = [(x, 0.0365 - h / 2) for x in (0, 0.071, -0.071, 0.142, -0.142)] + [(x, 0.0975 - h / 2) for x in (0.0355, -0.0355, 0.1065, -0.1065)] + [(0, 0.158 - h / 2)]      # unten auf dem Boden
            spots += [(0, 0.069), (0.039, 0.121), (-0.039, 0.121), (0, 0.1785)]                                                        # oben im V der Bretter
            for sd in (-1, 1):                                                                                                       # seitlich an der Wange
                spots += [(sd * 0.1915, -0.182), (sd * 0.1915, -0.1105), (sd * 0.1915, -0.039), (sd * 0.1915, 0.0325), (sd * 0.131, -0.075)]
            for dx, dy in spots:
                if rng.random() > 0.06 or dy > 0.1 or abs(dx) > 0.19:
                    _flasche_liegend(p, (cx + dx, y0 + h / 2 + dy, 0.195), int(rng.integers(5)))
    p.box("eiche", (0, 1.05, 0.165), (0.014, 1.96, 0.30), "#8a5c34", n=0)
    p.box("eiche", (0, 2.08, 0.175), (1.02, 0.035, 0.37), "#8a5c34", bevel=0.008, n=2)
    p.solid((0, 1.05, 0.18), (1.0, 2.1, 0.36))
    out.append(p)
    return out


def _teedose(p, c, k, h=0.15, r=0.052, seg=12):
    col = TEE[k][1]
    p.lathe("blech", [(r - 0.002, 0), (r, 0.003), (r, h * 0.8)], col, seg=seg, center=c)
    p.wrap("tee_%d" % k, r + 0.0006, 0.018, h * 0.74, arc=(-62, 62), seg=6, center=c)
    p.lathe("blech", [(r + 0.0015, h * 0.78), (r + 0.0015, h - 0.004), (r - 0.003, h), (0, h)], mix(col, "#000000", 0.25), seg=seg, center=c)
    p.lathe("messing", [(0.008, h - 0.001), (0.006, h + 0.008), (0.012, h + 0.016), (0, h + 0.02)], "#c9a24a", seg=8, center=c)


def tee():
    """Teeregal 1,00 x 2,15 x 0,34 mit Dosen und Schubladen, dazu eine Reihe Dosen (0,9 m) und eine einzelne."""
    out = []
    p = Shop("teeregal", ao=0.14, split=0.4)
    dk, md = "#3b2417", "#5f3a22"
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.485, 1.075, 0.165), (0.03, 2.15, 0.33), dk, bevel=0.004)
    p.box("nussbaum", (0, 1.075, 0.008), (0.96, 2.10, 0.014), "#7a4c2e", n=0)
    p.box("nussbaum", (0, 2.135, 0.175), (1.04, 0.045, 0.37), md, bevel=0.012, n=2)
    p.box("nussbaum", (0, 0.05, 0.15), (0.95, 0.10, 0.28), dk, n=0)
    p.box("nussbaum", (0, 0.42, 0.155), (0.945, 0.66, 0.29), dk, n=0)
    for j in range(4):                                           # Schubladen mit Schildchen
        for i in range(4):
            c = (-0.354 + 0.236 * i, 0.185 + 0.158 * j, 0.303)
            p.box("nussbaum", c, (0.226, 0.148, 0.018), md, bevel=0.006)
            p.box("papier", (c[0], c[1] + 0.028, 0.3128), (0.09, 0.034, 0.002), "#f0e6cc", n=0)
            p.lathe("messing", [(0.010, 0), (0.006, 0.008), (0.013, 0.018), (0, 0.024)], "#c39a45", seg=10, axis="z", center=(c[0], c[1] - 0.03, 0.3115))
    rng = seed("teeregal")
    for j, y in enumerate((0.775, 1.105, 1.435, 1.765)):
        p.box("nussbaum", (0, y, 0.17), (0.945, 0.026, 0.32), md, bevel=0.003)
        if j:
            p.glow = 1.6
            p.box("licht", (0, y - 0.016, 0.30), (0.90, 0.005, 0.012), "#ffcf8a", n=0)
            p.glow = 0.0
        for i in range(8):
            if (i * 3 + j * 5) % 13 == 6:
                continue
            _teedose(p, (-0.408 + 0.1165 * i, y + 0.013, 0.215 + rng.normal(0, 0.004)), (i * 3 + j * 4) % 10, (0.15, 0.19, 0.15, 0.17)[(i + j) % 4], seg=9)
        for i in range(4):
            _teedose(p, (-0.35 + 0.23 * i, y + 0.013, 0.09), (i * 7 + j) % 10, 0.21, 0.052, 7)
    p.solid((0, 1.05, 0.17), (1.0, 2.1, 0.34))
    out.append(p)
    p = Shop("teedosen", ao=0.06)
    for i in range(7):
        _teedose(p, (-0.375 + 0.125 * i, 0, 0.004 * (-1) ** i), (i * 3 + 1) % 10, (0.15, 0.19, 0.17)[i % 3])
    out.append(p)
    p = Shop("teewaage", ao=0.05)
    p.wear = 0.4
    p.lathe("messing", [(0.07, 0), (0.075, 0.01), (0.03, 0.025), (0.012, 0.05), (0.010, 0.26), (0.016, 0.28), (0, 0.29)], "#c39a45", seg=20)
    p.box("messing", (0, 0.262, 0), (0.36, 0.012, 0.012), "#c39a45", bevel=0.003)
    for s in (-1, 1):
        for a in (90, 210, 330):
            x, z = 0.055 * math.cos(math.radians(a)), 0.055 * math.sin(math.radians(a))
            p.rod("messing", (s * 0.172, 0.258, 0), (s * 0.172 + x, 0.092, z), 0.0016, "#c39a45", sides=4)
        p.lathe("messing", [(0, 0.075), (0.04, 0.078), (0.062, 0.093), (0.060, 0.095), (0.038, 0.081), (0, 0.079)], "#c39a45", seg=20, center=(s * 0.172, 0, 0))
    p.blob("essen", (0.172, 0.082, 0), (0.035, 0.014, 0.035), "#2f2a18", rough=0.3, seg=10)
    out.append(p)
    return out


def feinkostregal():
    """Regal 1,00 x 2,05 x 0,34 mit Gläsern, Ölflaschen, Nudeln und Dosen; unten Kisten."""
    p = Shop("feinkostregal", ao=0.14, split=0.4)
    md = "#a87a4a"
    for s in (-1, 1):
        p.box("eiche", (s * 0.485, 1.025, 0.165), (0.03, 2.05, 0.33), "#8a5c34", bevel=0.004)
    p.box("eiche", (0, 1.025, 0.008), (0.96, 2.02, 0.014), "#6b4426", n=0)
    p.box("eiche", (0, 0.05, 0.15), (0.95, 0.10, 0.28), "#5c3820", n=0)
    rng = seed("feinkostregal")
    for j, y in enumerate((0.115, 0.55, 0.90, 1.24, 1.58)):
        p.box("eiche", (0, y, 0.17), (0.945, 0.026, 0.32), md, bevel=0.003)
        if j in (1, 3):                                          # Gläser, zwei hoch
            for i in range(9):
                for lay in (0, 1):
                    if lay and (i * 5 + j) % 7 in (1, 4):
                        continue
                    k = (i // 3 + j * 2) % 6
                    c = (-0.41 + 0.1025 * i, y + 0.013 + 0.1090 * lay, 0.24)
                    p.lathe("feucht", [(0.038, 0), (0.0405, 0.004), (0.0405, 0.085), (0.0373, 0.094)], ("#5a6a26", "#4a7a34", "#a82a1c", "#c9822a", "#7a8a4a", "#c9a03a")[k], seg=10, center=c)
                    p.wrap("glas_%d" % k, 0.041, 0.022, 0.068, arc=(-70, 70), seg=6, center=c)
                    p.lathe("blech", [(0.0375, 0.092), (0.0375, 0.1115), (0, 0.112)], ("#b2321f", "#c9a24a", "#e6e0d0")[k % 3], seg=10, center=c)
        elif j in (2,):                                          # Öl in Flaschen
            for i in range(11):
                c = (-0.42 + 0.084 * i, y + 0.013, 0.23)
                p.lathe("keramik", [(0.03, 0), (0.031, 0.15), (0.013, 0.19), (0.012, 0.235)], ("#8a9a2a", "#c9a52a", "#5a2a1c")[(i // 4) % 3], seg=9, center=c)
                p.wrap("glas_%d" % (0, 3, 4)[(i // 4) % 3], 0.0315, 0.04, 0.10, arc=(-85, 85), seg=6, center=c)
                p.lathe("plastik", [(0.0135, 0.215), (0.0135, 0.25), (0, 0.251)], "#1c1c1e", seg=8, center=c)
        elif j == 4:                                             # Nudeln in Tüten
            for i in range(6):
                c = (-0.375 + 0.15 * i, y + 0.013, 0.21)
                p.box("papier", (c[0], c[1] + 0.12, c[2]), (0.125, 0.24, 0.075), ("#e6c36a", "#d9a84a", "#3a5a3a")[i % 3], bevel=0.02, n=2)
                p.label("glas_%d" % ((i * 2) % 6), (c[0], c[1] + 0.12, c[2] + 0.0385), (0.09, 0.075))
        else:                                                    # Kisten
            for i in range(2):
                x = -0.235 + 0.47 * i
                p.box("kiefer", (x, y + 0.1125, 0.19), (0.44, 0.20, 0.28), "#c9a06a", bevel=0.004)
                p.box("kiefer", (x, y + 0.115, 0.332), (0.30, 0.10, 0.004), "#b2885a", n=0)
                p.label("glas_%d" % (i * 3), (x, y + 0.115, 0.3345), (0.12, 0.09))
    p.box("eiche", (0, 2.035, 0.175), (1.02, 0.035, 0.36), "#8a5c34", bevel=0.008, n=2)
    p.solid((0, 1.0, 0.17), (1.0, 2.0, 0.34))
    return p


# --------------------------------------------------------------------------------------------------- Küche
def herd():
    """Gasherd 0,90 x 0,92 x 0,62 mit Backofen, Töpfen und Pfanne; Rücken −z an der Wand."""
    p = Shop("herd", split=0.3, ao=0.18)
    p.wear = 0.67
    p.fett = 0.33
    p.box("matt", (0, 0.05, 0.31), (0.84, 0.10, 0.52), "#141518", n=0)
    p.box("stahl", (0, 0.49, 0.31), (0.90, 0.78, 0.60), STEEL, bevel=0.005)
    p.box("matt", (0, 0.40, 0.612), (0.66, 0.36, 0.012), "#1b1c1e", bevel=0.004)
    p.glow = 0.5
    p.box("licht", (0, 0.40, 0.619), (0.52, 0.22, 0.002), "#a8501c", n=0)
    p.glow = 0.0
    p.rod("chrom", (-0.32, 0.625, 0.655), (0.32, 0.625, 0.655), 0.010, "#cfd3d6", sides=9)
    for s in (-1, 1):
        p.rod("chrom", (s * 0.30, 0.625, 0.61), (s * 0.30, 0.625, 0.655), 0.007, "#cfd3d6")
    for k in range(5):
        p.lathe("plastik", [(0.024, 0), (0.022, 0.028), (0, 0.030)], "#1c1c1e", seg=14, axis="z", center=(-0.32 + 0.16 * k, 0.76, 0.609))
    p.box("stahl", (0, 0.96, 0.012), (0.90, 0.18, 0.024), STEEL_DARK, bevel=0.003)
    for i in range(2):
        for j in range(2):
            c = (-0.22 + 0.44 * i, 0.88, 0.18 + 0.27 * j)
            for s in (-1, 1):
                p.box("eisen", (c[0] + s * 0.09, 0.894, c[2]), (0.014, 0.028, 0.25), "#1c1c1e", n=0)
                p.box("eisen", (c[0], 0.894, c[2] + s * 0.09), (0.40, 0.027, 0.014), "#1c1c1e", n=0)
            p.lathe("eisen", [(0.045, 0.0), (0.045, 0.014), (0, 0.016)], "#2a2a2c", seg=12, center=c)
    y = 0.908
    def topf(c, r, h, fill=None, lid=False):
        p.lathe("stahl", [(r - 0.004, 0), (r, 0.006), (r, h), (r - 0.004, h), (r - 0.006, h - 0.03 if fill else h - 0.002)], STEEL, seg=22, center=c)
        for s in (-1, 1):
            p.tube("chrom", [(c[0] + s * (r - 0.002), c[1] + h * 0.7, c[2] - 0.03), (c[0] + s * (r + 0.03), c[1] + h * 0.72, c[2] - 0.02), (c[0] + s * (r + 0.03), c[1] + h * 0.72, c[2] + 0.02), (c[0] + s * (r - 0.002), c[1] + h * 0.7, c[2] + 0.03)], 0.005, "#c9cdd0", sides=6)
        if lid:
            p.lathe("stahl", [(r - 0.001, h - 0.003), (r + 0.002, h - 0.001), (r, h + 0.008), (0.03, h + 0.022), (0, h + 0.024)], STEEL, seg=22, center=c)
            p.lathe("plastik", [(0.012, h + 0.02), (0.018, h + 0.045), (0, h + 0.05)], "#1c1c1e", seg=10, center=c)
        if fill:
            p.lathe("feucht", [(r - 0.004, h - 0.03), (0, h - 0.028)], fill, seg=22, center=c)
    topf((-0.22, y, 0.18), 0.13, 0.20, None, True)
    topf((0.22, y, 0.18), 0.115, 0.15, "#a8501c")
    p.lathe("eisen", [(0.10, 0), (0.105, 0.004), (0.13, 0.042), (0.126, 0.042), (0.10, 0.010), (0, 0.009)], "#232325", seg=24, center=(-0.20, y, 0.45))
    p.rod("eisen", (-0.20 + 0.10, y + 0.034, 0.52), (0.02, y + 0.075, 0.66), 0.009, "#232325")
    for k in range(3):
        p.blob("feucht", (-0.20 + 0.05 * math.cos(2.1 * k), y + 0.017, 0.45 + 0.05 * math.sin(2.1 * k)), (0.035, 0.012, 0.026), "#9a5a2c", rough=0.2)
    topf((0.24, y, 0.46), 0.09, 0.10, "#e6d9a8")
    p.solid((0, 0.46, 0.31), (0.90, 0.92, 0.62))
    return p


def durchreiche():
    """Durchreiche zur Küche, 1,30 m breit, 1,05 hoch, 0,34 tief; Unterkante im Ursprung, Rücken −z an der Wand. Gekachelte Nische mit Wärmelampen, Tellern und Bons."""
    p = Shop("durchreiche", ground=False, split=0.3, ao=0.16)
    p.wear = 0.5
    W, H, D = 1.3, 1.05, 0.30
    p.box("matt", (0, H / 2, 0.006), (W, H, 0.012), "#26231f", n=0)
    p.glow = 0.55
    for j in range(5):                                            # dahinter: helle Küchenkacheln
        for i in range(8):
            p.box("emaille", (-0.525 + 0.15 * i, 0.215 + 0.15 * j, 0.0135), (0.146, 0.146, 0.004), mix("#e9e2cf", "#f6f0df", ((i * 7 + j * 3) % 5) / 5), n=0)
    p.glow = 0.0
    fr = rrect(W, H, 0.01, (0, H / 2)).difference(rrect(W - 0.16, H - 0.20, 0.006, (0, H / 2 + 0.03)))
    p.plate("nussbaum", fr, 0.012, D - 0.04, "#4a2c19", bevel=0.006)
    p.box("stahl", (0, 0.105, 0.17), (W + 0.04, 0.03, 0.34), STEEL, bevel=0.006, n=2)
    p.box("stahl", (0, 0.62, 0.09), (W - 0.17, 0.018, 0.16), STEEL, bevel=0.003)
    for k in range(4):                                            # Tellerstapel auf dem Bord
        c = (-0.42 + 0.22 * k, 0.6285, 0.10)
        for q in range(4 + k % 3):
            p.lathe("keramik", [(0.04, 0.007 * q), (0.072, 0.007 * q + 0.010), (0.072, 0.007 * q + 0.0125), (0.04, 0.007 * q + 0.008), (0, 0.007 * q + 0.008)], "#f4f1ea", seg=16, center=c)
    for k in range(3):                                            # fertige Teller
        c = (-0.36 + 0.36 * k, 0.12, 0.19)
        p.lathe("keramik", [(0.07, 0), (0.075, 0.006), (0.118, 0.018), (0.116, 0.020), (0.07, 0.010), (0, 0.009)], "#f4f1ea", seg=22, center=c)
        p.blob("feucht", (c[0] - 0.02, c[1] + 0.022, c[2]), (0.06, 0.018, 0.045), ("#7a4426", "#c8842e", "#b2321f")[k], rough=0.25, seg=14)
        p.blob("feucht", (c[0] + 0.045, c[1] + 0.02, c[2] - 0.02), (0.032, 0.016, 0.04), ("#8a2f5a", "#4a7a30", "#ecd9a6")[k], rough=0.3, seg=10)
    p.rod("chrom", (-W / 2 + 0.08, 0.92, 0.20), (W / 2 - 0.08, 0.92, 0.20), 0.008, "#c9cdd0")
    for k in range(3):                                            # Wärmelampen
        c = (-0.36 + 0.36 * k, 0, 0.20)
        p.rod("gummi", (c[0], 0.92, 0.20), (c[0], 0.86, 0.20), 0.004, "#1c1c1e", sides=6)
        p.lathe("messing", [(0.075, 0.765), (0.072, 0.80), (0.035, 0.845), (0.012, 0.862), (0, 0.864)], "#b9803c", seg=20, center=c)
        p.glow = 3.4
        p.lathe("licht", [(0.068, 0.768), (0, 0.772)], "#ffb865", seg=18, center=c)
        p.glow = 0.0
    p.box("alu", (0, 0.985, D - 0.034), (0.7, 0.03, 0.014), "#b4b9bd", bevel=0.003)
    for k in range(4):
        p.label("bons", (-0.24 + 0.16 * k, 0.945 - 0.008 * (k % 2), D - 0.0255), (0.055, 0.10), turn=rot(0, 0, 3 * (-1) ** k))
    p.marks["licht"] = (0, 0.6, 0.5)
    return p


def steinofen():
    """Gemauerter Pizzaofen mit Kuppel, Mosaik und Feuer, 1,20 x 1,90 x 1,05; Rücken bei z = 0. Rohr bis 2,30."""
    p = Shop("steinofen", split=0.3, ao=0.2)
    p.wear = 0.3
    z0 = 0.52
    p.box("terrakotta", (0, 0.45, z0), (1.16, 0.90, 0.96), "#c9b89a", bevel=0.01)
    p.box("matt", (0, 0.40, 1.0), (0.66, 0.52, 0.012), "#17120f", n=0)
    rng = seed("holz im ofen")
    for j in range(3):
        for i in range(5 - (j % 2)):
            c = (-0.25 + 0.125 * i + 0.06 * (j % 2), 0.205 + 0.107 * j, 1.0)
            p.lathe("altholz", [(0.056, -0.004), (0.057, 0.022), (0, 0.0225)], mix("#8a5f3a", "#6b4426", rng.random()), seg=9, axis="z", center=c)
    p.box("granit", (0, 0.925, z0 + 0.03), (1.20, 0.05, 1.04), "#5c5a57", bevel=0.008, n=2)
    # Kuppel mit Mosaik
    prof = [(0.555, 0.945), (0.565, 1.10), (0.545, 1.28), (0.48, 1.46), (0.36, 1.61), (0.20, 1.70), (0.0, 1.73)]
    p.lathe("emaille", prof, "#8a2a1c", seg=36, center=(0, 0, z0 - 0.02), crease=60)
    for j in range(7):
        y = 1.0 + 0.092 * j
        r = float(np.interp(y, [q[1] for q in prof], [q[0] for q in prof]))
        n = max(8, int(2 * math.pi * r / 0.115))
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * (j % 2)) / n
            x, z = r * math.sin(a), r * math.cos(a)
            if z > 0.28 and abs(x) < 0.36 and y < 1.42 or z < -0.30:
                continue
            sl = math.degrees(math.atan2(*(np.array([float(np.interp(y - 0.03, [q[1] for q in prof], [q[0] for q in prof])) - float(np.interp(y + 0.03, [q[1] for q in prof], [q[0] for q in prof])), 0.06]))))
            p.box("emaille", (x, y, z0 - 0.02 + z), (0.105, 0.080, 0.014), ("#b23a22", "#d9a441", "#a8321c", "#e6d9ba", "#c2502c")[(i * 7 + j * 3) % 5], n=0, turn=rot(math.degrees(a), -sl))
    # Mund
    arch = [(-0.30, 0.95), (0.30, 0.95), (0.30, 1.10)] + [(0.30 * math.cos(math.radians(t)), 1.10 + 0.24 * math.sin(math.radians(t))) for t in range(15, 166, 15)] + [(-0.30, 1.10)]
    inn = [(-0.225, 0.95), (0.225, 0.95), (0.225, 1.09)] + [(0.225 * math.cos(math.radians(t)), 1.09 + 0.165 * math.sin(math.radians(t))) for t in range(15, 166, 15)] + [(-0.225, 1.09)]
    p.plate("granit", Polygon(arch).difference(Polygon(inn)), 0.78, 1.03, "#7a756c", bevel=0.008)
    p.glow = 2.2
    p.label("ofen_glut", (0, 1.08, 0.80), (0.46, 0.30))
    p.glow = 0.0
    p.box("matt", (0, 1.12, 0.792), (0.50, 0.36, 0.012), "#120806", n=0)
    p.lathe("essen", [(0.11, 0.0), (0.115, 0.012), (0.10, 0.016), (0, 0.012)], "#e2b05a", seg=20, center=(0.02, 0.951, 0.93))
    p.lathe("feucht", [(0.098, 0.0165), (0, 0.0168)], "#c8402a", seg=20, center=(0.02, 0.951, 0.93))
    p.lathe("messing", [(0.09, 1.70), (0.10, 1.74), (0.085, 1.76), (0.085, 2.30)], "#b9803c", seg=18, center=(0, 0, z0 - 0.02))
    p.solid((0, 0.47, z0), (1.18, 0.94, 1.0))
    p.solid((0, 1.35, z0 - 0.02), (1.0, 0.82, 0.95))
    p.marks["licht"] = (0, 1.15, 1.25)
    return p


# --------------------------------------------------------------------------------------------------- Eisdiele
def eiskram():
    out = []
    p = Shop("softeis", split=0.2, ao=0.12)                       # Softeismaschine
    p.wear = 0.4
    p.box("stahl", (0, 0.40, 0), (0.46, 0.72, 0.56), STEEL, bevel=0.012, n=2)
    for x in (-0.18, 0.18):
        for z in (-0.22, 0.22):
            p.lathe("gummi", [(0.02, 0), (0.02, 0.045)], "#1c1c1e", seg=10, center=(x, 0, z))
    p.box("lack", (0, 0.63, 0.285), (0.42, 0.20, 0.02), "#f0a9b4", bevel=0.006)
    p.box("stahl", (0, 0.43, 0.31), (0.36, 0.10, 0.07), STEEL_DARK, bevel=0.012, n=2)
    for k in range(3):
        x = -0.11 + 0.11 * k
        p.lathe("chrom", [(0.012, 0.33), (0.018, 0.38), (0.018, 0.40)], "#cfd3d6", seg=12, center=(x, 0, 0.325))
        p.rod("chrom", (x, 0.46, 0.335), (x, 0.50, 0.38), 0.005, "#cfd3d6")
        p.blob("plastik", (x, 0.505, 0.386), (0.014, 0.014, 0.014), "#1c1c1e")
    p.box("stahl", (0, 0.13, 0.33), (0.36, 0.02, 0.12), STEEL_DARK, bevel=0.003)
    p.solid((0, 0.39, 0), (0.46, 0.76, 0.56))
    out.append(p)
    p = Shop("waffelturm", ao=0.05)                               # Ständer mit gestapelten Hörnchen
    p.box("lackholz", (0, 0.012, 0), (0.34, 0.024, 0.13), "#e8dcc6", bevel=0.006)
    for k in range(3):
        x = -0.11 + 0.11 * k
        for j in range(5):
            y = 0.024 + 0.026 * j
            p.lathe("geflecht", [(0.007, y), (0.029, y + 0.10), (0.031, y + 0.112), (0.027, y + 0.110)], mix("#d9a05a", "#c98a42", j / 6), seg=12, center=(x, 0, 0))
        p.lathe("alu", [(0.034, 0.05), (0.036, 0.055), (0.034, 0.06)], "#b4b9bd", seg=14, center=(x, 0, 0))
        p.rod("alu", (x, 0.02, -0.045), (x, 0.06, -0.034), 0.003, "#b4b9bd", sides=5)
    out.append(p)
    for name, a, b in (("eisbecher", "#e8808a", "#f4e6b4"), ("eisbecher_b", "#4a2a1a", "#a9bf6a")):
        p = Shop(name, ao=0.03)
        p.alpha = 0.16
        p.lathe("glas", [(0, 0.001), (0.034, 0.001), (0.01, 0.010), (0.008, 0.03), (0.022, 0.045), (0.042, 0.11), (0.045, 0.115)], "#e6efef", seg=18)
        p.lathe("lack", [(0.006, 0.035), (0.0205, 0.0465), (0.039, 0.106), (0, 0.108)], mix(a, "#ffffff", 0.35), seg=16)
        for k, (x, z, y, c) in enumerate(((-0.017, 0.006, 0.122, a), (0.018, 0.006, 0.122, b), (0.0, -0.016, 0.130, "#f4f0e6"))):
            p.blob("feucht", (x, y, z), (0.024, 0.023, 0.024), c, rough=0.12, seg=12, rings=8)
        p.blob("matt", (0, 0.152, 0.002), (0.016, 0.014, 0.016), "#fbf8f0", rough=0.3)
        p.blob("feucht", (0.0, 0.168, 0.002), (0.007, 0.007, 0.007), "#b2101c")
        p.box("geflecht", (0.026, 0.158, -0.014), (0.022, 0.07, 0.002), "#d9a05a", n=0, turn=rot(20, 0, -20))
        out.append(p)
    p = Shop("eistuete_gross", ao=0.12)                           # Riesenwaffel als Blickfang, 1,45 hoch
    p.lathe("eisen", [(0.24, 0), (0.24, 0.02), (0.05, 0.04), (0.04, 0.10), (0, 0.10)], "#2a2a2c", seg=22)
    p.lathe("geflecht", [(0.045, 0.08), (0.20, 0.82), (0.225, 0.86), (0.225, 0.90), (0.0, 0.905)], "#d39a52", seg=24)
    for k, (c, r, col) in enumerate((((-0.09, 1.0, 0.03), 0.165, "#f0a0aa"), ((0.09, 1.0, 0.03), 0.165, "#f4e6b4"), ((0.0, 1.20, 0.0), 0.165, "#6a3f28"))):
        p.blob("lack", c, (r, r * 0.95, r), col, rough=0.10, seg=20, rings=12)
    p.blob("lack", (0, 1.385, 0), (0.05, 0.05, 0.05), "#c01828", seg=14, rings=8)
    p.tube("nussbaum", [(0, 1.42, 0), (0.01, 1.47, 0.0), (0.04, 1.51, 0.0)], 0.005, "#4a2c19", sides=5)
    p.solid((0, 0.7, 0), (0.44, 1.4, 0.44))
    out.append(p)
    p = Shop("streusel", ao=0.04)                                 # vier Gläser mit Streuseln und Soßen
    for k, col in enumerate(("#d94a6a", "#5a3420", "#e6c36a", "#7a9a4a")):
        c = (-0.12 + 0.08 * k, 0, 0)
        p.lathe("feucht", [(0.029, 0.0), (0.031, 0.003), (0.031, 0.07), (0, 0.075)], col, seg=12, center=c)
        p.lathe("chrom", [(0.0325, 0.068), (0.0325, 0.085), (0.02, 0.098), (0, 0.10)], "#cfd3d6", seg=12, center=c)
    out.append(p)
    return out


BUILD = [eistheke, auslagen, wursthaken, aufschnitt, hackblock, weinregale, tee, feinkostregal, herd, durchreiche, steinofen, eiskram]
