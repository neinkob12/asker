"""Kneipe: Zapfanlage, Kölschstangen, Kranz, Rückbuffet mit Flaschen und Spiegel, Gläserspüle, Dartscheibe, Spielautomat, Musikbox, Fass (Auftrag 64). Aufruf über build_shop_food.py."""
import math

import numpy as np
from shapely.geometry import Polygon

from shopfood_doener import STEEL, STEEL_DARK, pan
from shopkit import Shop, arc3, fit_text, mix, rot, rrect, seed, srgb

LABELS = [("korn", "ALTER KORN", "38 % vol", "#efe6cf", "#7a2418"), ("likoer", "Kräuterfee", "Likör", "#1f3a24", "#e6d08a"), ("whisky", "Old Tobias", "Whisky", "#2a1a10", "#d9b25a"),
          ("rum", "Käpt'n Knut", "Dunkler Rum", "#8a2a1a", "#f3e2b8"), ("gin", "NEBEL", "Dry Gin", "#dfe9ee", "#2a4a66"), ("wodka", "FROST", "Wodka", "#f4f6f8", "#4a5a6a"),
          ("obst", "Obstler", "vom Hof", "#f3ead0", "#5a7a2a"), ("brandy", "Weinbrand", "Alt & mild", "#5a1a1a", "#e8c87a")]
GLASS = {"korn": "#c9d6cf", "likoer": "#1f3a1c", "whisky": "#8a4a16", "rum": "#2a1208", "gin": "#a9d0d8", "wodka": "#d3dde2", "obst": "#d9d6b8", "brandy": "#5a2208"}


def cells(s):
    for key, a, b, bg, fg in LABELS:
        im, d = s.cell("schnaps_" + key, 100, 90, bg)
        d.rectangle((4, 4, 96, 86), outline=fg, width=2)
        fit_text(d, (10, 14, 90, 52), a, "brush" if key in ("likoer", "whisky", "rum", "brandy") else "condensed", fg)
        d.line((24, 58, 76, 58), fill=fg, width=2)
        fit_text(d, (14, 62, 86, 80), b, "script", fg)
    im, d = s.cell("zapfschild", 110, 110, "#f3ead2")
    d.ellipse((3, 3, 107, 107), fill="#a3201a")
    d.ellipse((10, 10, 100, 100), fill="#f3ead2")
    fit_text(d, (18, 28, 92, 62), "Veedels", "brush", "#a3201a")
    fit_text(d, (26, 62, 84, 86), "KÖLSCH", "condensed", "#2a1a10")
    im, d = s.cell("bierdeckel", 120, 120, "#e9dfc6")
    d.ellipse((6, 6, 114, 114), outline="#a3201a", width=6)
    fit_text(d, (22, 36, 98, 66), "Veedels", "brush", "#a3201a")
    fit_text(d, (32, 68, 88, 88), "Drink doch ene met", "script", "#2a1a10")
    # Dartscheibe
    im, d = s.cell("dart", 256, 256, "#17120f")
    f = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
    c = 128
    for r, cols in ((100, ("#b8231c", "#1f6a35")), (93, ("#17120f", "#e9ddbd")), (64, ("#b8231c", "#1f6a35")), (57, ("#17120f", "#e9ddbd"))):
        for k in range(20):
            d.pieslice((c - r, c - r, c + r, c + r), k * 18 - 99, k * 18 - 81, fill=cols[k % 2])
    d.ellipse((c - 11, c - 11, c + 11, c + 11), fill="#1f6a35")
    d.ellipse((c - 5, c - 5, c + 5, c + 5), fill="#b8231c")
    for k, n in enumerate(f):
        a = math.radians(k * 18 - 90)
        x, y = c + 113 * math.cos(a), c + 113 * math.sin(a)
        fit_text(d, (x - 10, y - 8, x + 10, y + 8), str(n), "condensed", "#e9e2d0")
    # Spielautomat: Walzen und Glasbild, frei erfunden
    im, d = s.cell("automat_walzen", 220, 120, "#0c1030")
    for k in range(3):
        x = 14 + k * 68
        d.rounded_rectangle((x, 12, x + 58, 108), 5, fill="#f6f1e0")
        for j, (sym, col) in enumerate((("7", "#d3221a"), ("★", "#e8a81a"), ("7", "#1f5fb0"))):
            fit_text(d, (x + 8, 14 + ((j + k) % 3) * 32, x + 50, 42 + ((j + k) % 3) * 32), sym, "sans", col)
    d.line((8, 60, 212, 60), fill="#ff3a2a", width=3)
    im, d = s.cell("automat_kopf", 220, 110, "#3a0d4a")
    for k in range(18):
        a = math.radians(k * 20)
        d.polygon([(110, 60), (110 + 200 * math.cos(a), 60 + 200 * math.sin(a)), (110 + 200 * math.cos(a + 0.17), 60 + 200 * math.sin(a + 0.17))], fill="#7a1a5a")
    fit_text(d, (14, 14, 206, 66), "GLÜCKSRITTER", "condensed", "#ffd23a", stroke=2, stroke_fill="#5a1408")
    fit_text(d, (40, 70, 180, 98), "Dreh dein Glück", "brush", "#fff3d0")
    im, d = s.cell("musikbox", 200, 160, "#f7d58a")
    for k in range(12):
        x, y = 8 + (k % 2) * 96, 8 + (k // 2) * 25
        d.rectangle((x, y, x + 88, y + 20), fill="#fbf6e4", outline="#a3201a")
        fit_text(d, (x + 14, y + 2, x + 86, y + 18), ("Rheinlied", "Mond am Dom", "Tanz im Hof", "Schäl Sick", "Veedelsblues", "Spätschicht", "Zwei Kölsch", "Regen am Ring", "Kirmes", "Heimweg", "Letzte Bahn", "Sonntagskind")[k], "script", "#2a1a10")
        fit_text(d, (x + 2, y + 4, x + 13, y + 16), "ABCDEFGHJKLM"[k], "condensed", "#a3201a")


# --------------------------------------------------------------------------------------------------- Gläser
def _stange(p, c, full=True, seg=14):
    x, y, z = c
    p.alpha = 0.07 if full else 0.1
    p.lathe("glas", [(0.0, y + 0.001), (0.024, y + 0.001), (0.0255, y + 0.15)], "#e3ecec", seg=seg, center=(x, 0, z))
    p.lathe("glas", [(0.0255, y + 0.15), (0.0240, y + 0.15)], "#f2f6f6", seg=seg, center=(x, 0, z))
    if full:
        p.glow = 0.05
        p.lathe("lack", [(0, y + 0.006), (0.0222, y + 0.007), (0.0238, y + 0.128)], "#c97c00", seg=seg, center=(x, 0, z))
        p.glow = 0.0
        p.lathe("matt", [(0.0238, y + 0.128), (0.0241, y + 0.146), (0.018, y + 0.153), (0, y + 0.155)], "#f8f3e4", seg=seg, center=(x, 0, z))
    else:                                                    # ausgetrunken: dicker Boden, Rest und Schaumränder
        p.lathe("lack", [(0, y + 0.004), (0.0224, y + 0.005), (0.0225, y + 0.011), (0, y + 0.0115)], "#c98a22", seg=seg, center=(x, 0, z))
        for r, q in ((0.0246, 0.034), (0.0250, 0.071), (0.0252, 0.108)):
            p.lathe("matt", [(r - 0.0003, y + q), (r - 0.0002, y + q + 0.0035)], "#efe9da", seg=seg, center=(x, 0, z))


def koelsch():
    p = Shop("koelsch", ao=0.0)
    _stange(p, (0, 0, 0))
    return p


def koelsch_leer():
    p = Shop("koelsch_leer", ao=0.0)
    _stange(p, (0, 0, 0), False)
    return p


def kranz():
    """Kölschkranz mit elf Stangen und Griff."""
    p = Shop("kranz", ao=0.05)
    p.wear = 0.67
    p.lathe("alu", [(0, 0), (0.155, 0), (0.16, 0.006), (0.16, 0.02), (0.154, 0.02), (0.15, 0.008), (0, 0.008)], "#b4b9bd", seg=30)
    p.rod("chrom", (0, 0, 0), (0, 0.26, 0), 0.007, "#c9cdd0")
    p.lathe("plastik", [(0, 0.25), (0.012, 0.25), (0.016, 0.27), (0.012, 0.30), (0, 0.304)], "#1a1a1b", seg=12)
    ring = Polygon([(0.152 * math.cos(a), 0.152 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 28)[:-1]])
    for k in range(11):
        a = 2 * math.pi * k / 11
        _stange(p, (0.115 * math.sin(a), 0.0075, 0.115 * math.cos(a)), k not in (3, 8), seg=11)
        c = (0.115 * math.cos(-a + math.pi / 2), 0.115 * math.sin(-a + math.pi / 2))
        ring = ring.difference(Polygon([(c[0] + 0.029 * math.cos(b), c[1] + 0.029 * math.sin(b)) for b in np.linspace(0, 2 * math.pi, 11)[:-1]]))
    p.place((0, 0.075, 0), rot(0, 90))
    p.plate("alu", ring, -0.002, 0.002, "#b4b9bd")
    p.place()
    return p


def bierdeckel():
    p = Shop("bierdeckel", ao=0.0)
    p.lathe("karton", [(0, 0), (0.047, 0), (0.047, 0.0016), (0, 0.0016)], "#e9dfc6", seg=22)
    _round_label(p, "bierdeckel", (0, 0.0019, 0), 0.0465)
    return p


def deckel_stapel():
    p = Shop("deckel_stapel", ao=0.03)
    rng = seed("deckel")
    for k in range(14):
        c = (rng.normal(0, 0.0012), k * 0.0019, rng.normal(0, 0.0012))
        p.lathe("karton", [(0.047, 0), (0.047, 0.0016)], mix("#e9dfc6", "#c9bc9a", rng.random() * 0.6), seg=18, center=c)
    p.lathe("karton", [(0.047, 14 * 0.0019 - 0.0003), (0, 14 * 0.0019 - 0.0003)], "#e9dfc6", seg=18)
    _round_label(p, "bierdeckel", (0, 14 * 0.0019 + 0.0002, 0), 0.0465)
    return p


def _round_label(p, cell, c, r, turn=None):
    from shopkit import SHEET
    lay, u0, v0, uw, vh = SHEET.rect(cell)
    n = 24
    t = rot(0, -90) if turn is None else turn
    pos, uv = [(0, 0, 0)], [(u0 + uw / 2, v0 + vh / 2)]
    for k in range(n):
        a = 2 * math.pi * k / n
        pos.append((r * math.cos(a), r * math.sin(a), 0))
        uv.append((u0 + uw * (0.5 + 0.5 * math.cos(a)), v0 + vh * (0.5 - 0.5 * math.sin(a))))
    p.add("bild", np.array(pos) @ t.T + np.asarray(c, float), [t @ np.array([0, 0, 1.0])] * (n + 1), [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)], (1, 1, 1), uv=np.array(uv), layer=lay)


# --------------------------------------------------------------------------------------------------- Tresen
def zapfanlage():
    """Messingsäule mit drei Hähnen, Schildern und Tropfschale. Gast schaut von +z, gezapft wird von −z."""
    p = Shop("zapfanlage", split=0.2, ao=0.1)
    p.wear, p.fett = 0.67, 0.33
    p.box("stahl", (0, 0.012, -0.10), (0.62, 0.024, 0.24), STEEL, bevel=0.005)
    p.box("matt", (0, 0.0245, -0.10), (0.58, 0.002, 0.20), "#17181a", n=0)
    for k in range(24):
        p.box("stahl", (-0.276 + k * 0.024, 0.028, -0.10), (0.007, 0.005, 0.20), "#c3c8cc", n=0)
    brass = "#c39a45"
    for x in (-0.17, 0.17):
        p.lathe("messing", [(0.055, 0), (0.055, 0.012), (0.036, 0.03), (0.030, 0.06), (0.030, 0.33), (0.036, 0.345), (0.036, 0.36)], brass, seg=20, center=(x, 0, 0.06))
    p.lathe("messing", [(0.0, -0.30), (0.03, -0.30), (0.046, -0.285), (0.046, 0.285), (0.03, 0.30), (0, 0.30)], brass, seg=20, axis="x", center=(0, 0.40, 0.06))
    for s in (-1, 1):
        p.blob("messing", (s * 0.315, 0.40, 0.06), (0.026, 0.026, 0.026), brass, seg=14, rings=8)
    for k in range(3):
        x = -0.19 + k * 0.19
        p.rod("chrom", (x, 0.40, 0.03), (x, 0.40, -0.045), 0.013, "#cfd3d6", sides=10)
        p.tube("chrom", [(x, 0.40, -0.035), (x, 0.375, -0.05), (x, 0.30, -0.06)], 0.009, "#cfd3d6", sides=8)
        p.rod("chrom", (x, 0.41, -0.04), (x, 0.455, -0.045), 0.005, "#cfd3d6", sides=6)
        p.lathe("nussbaum", [(0, 0.45), (0.009, 0.45), (0.014, 0.47), (0.017, 0.52), (0.011, 0.545), (0, 0.55)], "#3a2114", seg=12, center=(x, 0, -0.045))
        p.lathe("messing", [(0.052, 0), (0.052, 0.008), (0.046, 0.010), (0, 0.010)], brass, seg=24, axis="z", center=(x, 0.405, 0.102))
        _round_label(p, "zapfschild", (x, 0.405, 0.1126), 0.045, turn=np.eye(3))
    p.solid((0, 0.22, 0.0), (0.64, 0.44, 0.28))
    return p


def glaeserspuele():
    """Edelstahleinsatz für den Tresen mit zwei Becken und Spülbürsten, liegt auf der Platte."""
    p = Shop("glaeserspuele", ao=0.05)
    p.wear = 0.67
    fr = rrect(0.66, 0.34, 0.02).difference(rrect(0.27, 0.26, 0.02, (-0.155, 0))).difference(rrect(0.27, 0.26, 0.02, (0.155, 0)))
    p.place((0, 0.004, 0), rot(0, -90))
    p.plate("stahl", fr, -0.004, 0.004, "#c3c8cc")
    p.place()
    for s in (-1, 1):
        p.box("feucht", (s * 0.155, 0.002, 0), (0.27, 0.002, 0.26), "#3f4a50", n=0)
    for k in range(3):
        c = (-0.21 + k * 0.055, 0, 0.03)
        p.lathe("plastik", [(0.016, 0.0), (0.021, 0.02), (0.021, 0.12), (0.010, 0.145), (0, 0.148)], "#2f6aa0", seg=12, center=c)
    p.tube("chrom", [(0.0, 0.0, -0.14), (0.0, 0.17, -0.14), *arc3((0.0, 0.17, -0.09), 0.05, 180, 0, 6, "zy"), (0.0, 0.13, -0.04)], 0.009, "#cfd3d6", sides=9)
    return p


def _flasche(p, c, key, form, seg=9, h=1.0):
    x, y, z = c
    g = GLASS[key]
    if form == 0:
        prof = [(0.036, 0), (0.037, 0.18), (0.030, 0.205), (0.014, 0.235), (0.013, 0.285)]
        lab = (0.0375, 0.06, 0.135)
    elif form == 1:
        prof = [(0.044, 0), (0.045, 0.13), (0.036, 0.16), (0.014, 0.18), (0.014, 0.235)]
        lab = (0.0455, 0.035, 0.105)
    else:
        prof = [(0.032, 0), (0.033, 0.21), (0.027, 0.24), (0.013, 0.26), (0.012, 0.32)]
        lab = (0.0335, 0.07, 0.15)
    p.lathe("lack", prof, g, seg=seg, center=c)
    top = prof[-1][1]
    p.lathe("plastik" if form != 1 else "nussbaum", [(prof[-1][0] + 0.002, top - 0.002), (prof[-1][0] + 0.002, top + 0.018), (0, top + 0.019)], ("#a3201a", "#5a3a22", "#1a1a1b", "#c9a24a")[hash_(key) % 4], seg=8, center=c)
    p.wrap("schnaps_" + key, lab[0], lab[1], lab[2], arc=(-85, 85), seg=6, center=c)


def hash_(t):
    return sum(ord(ch) * (k + 3) for k, ch in enumerate(t))


def flaschenreihe():
    """1 m Flaschen für ein Bord (zwölf Stück, vier Formen Glas, erfundene Etiketten)."""
    p = Shop("flaschenreihe", ao=0.04)
    rng = seed("reihe")
    keys = [k for k, *_ in LABELS]
    x = -0.45
    for k in range(11):
        key = keys[(k * 3 + 1) % 8]
        _flasche(p, (x + rng.normal(0, 0.004), 0, rng.normal(0, 0.008)), key, (hash_(key) // 3) % 3)
        x += 0.09
    return p


def flaschenreihe_b():
    p = Shop("flaschenreihe_b", ao=0.04)
    rng = seed("reihe b")
    keys = [k for k, *_ in LABELS]
    x = -0.45
    for k in range(10):
        key = keys[(k * 5 + 2) % 8]
        if k in (4, 7):
            x += 0.06
        _flasche(p, (x, 0, rng.normal(0, 0.01)), key, (hash_(key) // 3) % 3)
        x += 0.088
    return p


def glaeserreihe():
    """1 m umgedrehte Gläser auf einer Matte: Stangen, Schnapsgläser, Weingläser."""
    p = Shop("glaeserreihe", ao=0.0)
    p.box("gummi", (0, 0.003, 0), (0.98, 0.006, 0.18), "#1d1f20", n=0)
    p.alpha = 0.24
    for k in range(13):
        for r in range(2):
            p.lathe("glas", [(0.0255, 0.007), (0.024, 0.155), (0, 0.155)], "#e3ecec", seg=8, center=(-0.45 + k * 0.055, 0, -0.04 + r * 0.07))
    for k in range(6):
        for r in range(2):
            p.lathe("glas", [(0.02, 0.007), (0.015, 0.065), (0, 0.065)], "#e3ecec", seg=8, center=(0.27 + k * 0.042, 0, -0.03 + r * 0.05))
    return p


def rueckbuffet():
    """Rückwand hinter dem Tresen, 1,2 m breit, 2,25 hoch: unten Schrank mit Schubladen, oben zwei beleuchtete Borde vor altem Spiegel. Marken bord0, bord1 (Oberkanten)
    und platte. Rücken −z an der Wand, Ursprung hinten unten."""
    p = Shop("rueckbuffet", split=0.3, ao=0.22)
    p.wear = 0.67
    W, dk, md = 1.2, "#3b2214", "#54321d"
    p.box("nussbaum", (0, 0.44, 0.24), (W, 0.80, 0.44), dk, n=0)
    p.box("matt", (0, 0.03, 0.22), (W, 0.06, 0.38), "#120c08", n=0)
    p.box("nussbaum", (0, 0.875, 0.25), (W, 0.045, 0.5), md, bevel=0.010, n=2)
    for s in (-1, 1):
        x = s * 0.295
        p.box("nussbaum", (x, 0.735, 0.463), (0.56, 0.15, 0.022), md, bevel=0.007, n=2)
        p.lathe("messing", [(0.012, 0), (0.007, 0.01), (0.015, 0.022), (0, 0.03)], "#c39a45", seg=12, axis="z", center=(x, 0.735, 0.474))
        fr = rrect(0.56, 0.55, 0.004, (x, 0.365)).difference(rrect(0.42, 0.41, 0.002, (x, 0.365)))
        p.place((0, 0, 0.452), None)
        p.plate("nussbaum", fr, 0, 0.022, md, bevel=0.006)
        p.place()
        p.box("nussbaum", (x, 0.365, 0.462), (0.37, 0.36, 0.014), md, bevel=0.012)
        p.lathe("messing", [(0.012, 0), (0.007, 0.01), (0.015, 0.022), (0, 0.03)], "#c39a45", seg=12, axis="z", center=(x - s * 0.245, 0.42, 0.474))
    # Spiegel und Rahmen
    p.fett = 0.33
    p.box("chrom", (0, 1.53, 0.012), (W - 0.1, 1.2, 0.012), "#6d6a5e", n=0)
    p.fett = 0.0
    for s in (-1, 1):
        p.box("nussbaum", (s * (W / 2 - 0.03), 1.53, 0.14), (0.06, 1.27, 0.26), dk, bevel=0.006)
        p.lathe("nussbaum", [(0.024, 0.9), (0.03, 0.92), (0.018, 0.96), (0.022, 1.3), (0.018, 2.05), (0.03, 2.1), (0.024, 2.14)], md, seg=12, center=(s * (W / 2 - 0.03), 0, 0.29))
    for k, y in enumerate((1.29, 1.70)):
        p.box("nussbaum", (0, y - 0.014, 0.14), (W - 0.12, 0.028, 0.24), md, bevel=0.005)
        p.glow = 2.2
        p.box("licht", (0, y - 0.031, 0.235), (W - 0.16, 0.006, 0.014), "#ffb45a", n=0)
        p.glow = 0.0
        p.marks["bord%d" % k] = (0, y, 0.14)
    p.box("nussbaum", (0, 2.17, 0.16), (W, 0.07, 0.34), dk, bevel=0.010, n=2)
    p.box("nussbaum", (0, 2.225, 0.175), (W + 0.0, 0.04, 0.40), md, bevel=0.014, n=2)
    p.glow = 2.2
    p.box("licht", (0, 2.131, 0.27), (W - 0.16, 0.006, 0.014), "#ffb45a", n=0)
    p.glow = 0.0
    p.marks["platte"] = (0, 0.898, 0.25)
    p.solid((0, 1.0, 0.25), (W, 2.0, 0.5))
    return p


def fussstange():
    """Messingrohr vor dem Tresen, 1 m."""
    p = Shop("fussstange", ao=0.03)
    p.wear = 1.0
    p.rod("messing", (-0.5, 0.17, 0), (0.5, 0.17, 0), 0.019, "#b98f3c", sides=12, cap=False)
    p.rod("messing", (0, 0.004, 0), (0, 0.17, 0), 0.012, "#b98f3c", sides=8)               # steht auf eigenen Füßen
    p.lathe("messing", [(0.04, 0), (0.04, 0.006), (0.016, 0.016)], "#b98f3c", seg=16)
    p.lathe("messing", [(0.025, -0.012), (0.025, 0.012)], "#b98f3c", seg=14, axis="x", center=(0, 0.17, 0))
    return p


# --------------------------------------------------------------------------------------------------- Unterhaltung
def dartscheibe():
    """In offenem Schrank mit Kreidetafeln; Wand −z, Mitte der Scheibe im Ursprung."""
    p = Shop("dartscheibe", ground=False, ao=0.08)
    p.wear = 0.67
    p.box("nussbaum", (0, 0, 0.02), (0.56, 0.62, 0.04), "#3b2214", bevel=0.006)
    p.lathe("gummi", [(0.228, 0.04), (0.228, 0.075), (0.222, 0.078), (0, 0.078)], "#141210", seg=36, axis="z")
    _round_label(p, "dart", (0, 0, 0.0785), 0.222, turn=np.eye(3))
    p.lathe("stahl", [(0.176, 0.079), (0.178, 0.081), (0.180, 0.079)], "#c9cdd0", seg=36, axis="z")
    for s in (-1, 1):
        for y in (-0.2, 0.2):
            p.rod("messing", (s * 0.28, y - 0.03, 0.043), (s * 0.28, y + 0.03, 0.043), 0.009, "#b98f3c", sides=8)
        p.place((s * 0.28, 0, 0.04), rot(-s * 62 if s > 0 else 62))
        p.box("nussbaum", (s * 0.14, 0, 0.0), (0.28, 0.62, 0.022), "#54321d", bevel=0.005)
        p.box("matt", (s * 0.14, 0, 0.0115), (0.22, 0.54, 0.002), "#1b211e", n=0)
        for k in range(7):
            p.box("papier", (s * 0.14 - 0.05 + 0.07 * (k % 2), 0.2 - k * 0.055, 0.013), (0.045, 0.006, 0.0005), "#cfd2cc", n=0, turn=rot(0, 0, 8 * (-1) ** k))
        p.place()
    for k, (x, y) in enumerate(((0.03, 0.09), (-0.05, 0.12), (0.10, -0.04))):
        p.rod("chrom", (x, y, 0.078), (x + 0.004, y + 0.012, 0.13), 0.0026, "#c9cdd0", sides=6)
        p.rod("plastik", (x + 0.004, y + 0.012, 0.13), (x + 0.007, y + 0.02, 0.165), 0.002, "#1a1a1b", sides=5)
        for a in (0, 90):
            p.rbox("plastik", (x + 0.0075, y + 0.0215, 0.176), (0.032, 0.0008, 0.034), ("#c5281c", "#2f6aa0", "#d9a52a")[k], n=0, turn=rot(0, -14, a))
    return p


def spielautomat():
    """Geldspielgerät mit drei Walzen, hängt an der Wand auf einem Schrank: 0,56 × 1,75 × 0,42. Vorn +z, frei erfunden."""
    p = Shop("spielautomat", split=0.3, ao=0.14)
    p.wear = 0.67
    p.box("nussbaum", (0, 0.36, -0.02), (0.52, 0.72, 0.36), "#3b2214", bevel=0.008)
    p.box("lack", (0, 1.24, -0.02), (0.56, 1.02, 0.32), "#1a1622", bevel=0.014, n=2)
    p.glow = 0.75
    p.label("automat_kopf", (0, 1.60, 0.1405), (0.50, 0.25))
    p.label("automat_walzen", (0, 1.30, 0.1405), (0.48, 0.262))
    p.glow = 0.0
    for y in (1.462, 1.155, 1.74):
        p.box("chrom", (0, y, 0.145), (0.54, 0.014, 0.014), "#c9cdd0", bevel=0.004)
    for s in (-1, 1):
        p.box("chrom", (s * 0.264, 1.30, 0.145), (0.014, 0.9, 0.014), "#c9cdd0", bevel=0.004)
        p.glow = 2.6
        for k in range(8):
            p.lathe("licht", [(0.008, 0), (0, 0.007)], ("#ff4a2a", "#ffd23a", "#3ad0ff")[k % 3], seg=8, axis="z", center=(s * 0.264, 0.95 + k * 0.105, 0.152))
        p.glow = 0.0
    p.place((0, 1.07, 0.18), rot(0, -52))
    p.box("lack", (0, 0, 0), (0.54, 0.17, 0.03), "#26202e", bevel=0.006)
    for k, col in enumerate(("#ff3a2a", "#ffd23a", "#38e070", "#3a8aff", "#f0f0f0")):
        p.lathe("chrom", [(0.026, 0.015), (0.026, 0.021), (0.02, 0.021)], "#c9cdd0", seg=16, axis="z", center=(-0.19 + k * 0.095, -0.02, 0))
        p.glow = 1.6
        p.lathe("plastik", [(0.02, 0.015), (0.02, 0.026), (0.016, 0.03), (0, 0.031)], col, seg=16, axis="z", center=(-0.19 + k * 0.095, -0.02, 0))
        p.glow = 0.0
    p.place()
    p.box("stahl", (0.18, 0.90, 0.145), (0.12, 0.11, 0.012), "#c3c8cc", bevel=0.003)
    p.box("matt", (0.18, 0.915, 0.1515), (0.004, 0.03, 0.002), "#0a0a0a", n=0)
    p.box("stahl", (-0.06, 0.83, 0.16), (0.30, 0.05, 0.05), "#8a8f94", bevel=0.006)
    p.box("matt", (-0.06, 0.843, 0.166), (0.27, 0.03, 0.045), "#0f0f10", n=0)
    p.marks["licht"] = (0, 1.35, 0.6)
    p.solid((0, 0.9, 0), (0.56, 1.8, 0.4))
    return p


def musikbox():
    """Runde Musikbox mit Leuchtbögen, 0,82 × 1,42 × 0,55. Vorn +z."""
    p = Shop("musikbox", split=0.25, ao=0.14)
    p.wear = 0.67
    outer = Polygon([(-0.41, 0), (0.41, 0), *[(0.41 * math.cos(a), 1.0 + 0.41 * math.sin(a)) for a in np.linspace(0, math.pi, 19)]])
    p.place((0, 0, -0.22), None)
    p.plate("nussbaum", outer, 0, 0.42, "#5a2f18", bevel=0.02)
    p.place()
    for k, (r, col) in enumerate(((0.375, "#ff8a2a"), (0.325, "#ff3f6a"), (0.275, "#ffd05a"))):
        path = [(-r, 0.34, 0.215), (-r, 0.95, 0.215), *[(r * math.cos(a), 1.0 + r * math.sin(a), 0.215) for a in np.linspace(math.pi, 0, 15)], (r, 0.95, 0.215), (r, 0.34, 0.215)]
        p.glow = 1.7
        p.tube("licht", path, 0.017, col, sides=8)
        p.glow = 0.0
        p.tube("chrom", [(x * 0.935, y, 0.203) if y <= 1.0 else (x * 0.935, 1 + (y - 1) * 0.935, 0.203) for x, y, z in path], 0.006, "#c9cdd0", sides=6)
    p.box("chrom", (0, 0.79, 0.206), (0.46, 0.05, 0.022), "#8a8f94", bevel=0.004)
    p.place((0, 0.98, 0.21), rot(0, -18))
    p.box("nussbaum", (0, 0.04, -0.03), (0.46, 0.35, 0.08), "#3b2214", bevel=0.004)
    p.glow = 0.9
    p.label("musikbox", (0, 0.05, 0.012), (0.44, 0.33))
    p.glow = 0.0
    p.box("chrom", (0, -0.125, 0.012), (0.46, 0.014, 0.02), "#c9cdd0", bevel=0.004)
    p.place()
    for k in range(10):
        p.box("plastik", (-0.19 + k * 0.042, 0.79, 0.225), (0.032, 0.03, 0.02), "#f3ecd8", bevel=0.004)
    p.box("stoff", (0, 0.50, 0.205), (0.48, 0.40, 0.012), "#6a2018", n=0)
    for k in range(7):
        p.box("messing", (-0.21 + k * 0.07, 0.50, 0.215), (0.008, 0.40, 0.012), "#c39a45", bevel=0.002)
    p.box("chrom", (0, 0.14, 0.205), (0.80, 0.09, 0.02), "#c9cdd0", bevel=0.006)
    p.marks["licht"] = (0, 1.0, 0.6)
    p.solid((0, 0.7, 0), (0.82, 1.4, 0.46))
    return p


def fass():
    """Holzfass mit Eisenreifen und Zapfhahn, 0,86 hoch."""
    p = Shop("fass", split=0.3, ao=0.14)
    p.wear = 0.67
    n = 18
    rng = seed("fass")
    ys = [0, 0.2, 0.43, 0.66, 0.86]
    rs = [0.27, 0.325, 0.345, 0.325, 0.27]
    for k in range(n):
        a0, a1 = 2 * math.pi * (k + 0.03) / n, 2 * math.pi * (k + 0.97) / n
        am = (a0 + a1) / 2
        pos, nrm, tri = [], [], []
        for y, r in zip(ys, rs):
            for a in (a0, a1):
                pos.append((r * math.sin(a), y, r * math.cos(a)))
                nrm.append((math.sin(am * 0.6 + a * 0.4), (y - 0.43) * -0.35, math.cos(am * 0.6 + a * 0.4)))
        for j in range(4):
            q = 2 * j
            tri += [(q, q + 1, q + 3), (q, q + 3, q + 2)]
        # stehend: Maserung längs
        uv = [((y) * 0.9 + k * 0.37, (r * a) * 0.9) for y, r in zip(ys, rs) for a in (a0, a1)]
        p.add("eiche", pos, nrm, tri, mix("#7a5230", "#9a6c42", rng.random()), uv=uv)
    p.lathe("matt", [(0.268, 0.0), (0.322, 0.2), (0.342, 0.43), (0.322, 0.66), (0.268, 0.86)], "#1d120a", seg=n)
    p.lathe("eiche", [(0.2735, 0.835), (0, 0.835)], "#8a6038", seg=n)
    for y, r in ((0.05, 0.283), (0.2, 0.3225), (0.62, 0.327), (0.78, 0.289)):
        s = 0.012 * (1 if y < 0.43 else -1)
        p.lathe("eisen", [(r - s * 0.3, y - 0.02), (r + 0.003, y - 0.02), (r + s * 0.6 + 0.003, y + 0.02), (r + s * 0.6, y + 0.02)], "#4a4642", seg=28)
    p.solid((0, 0.43, 0), (0.62, 0.86, 0.62))
    return p


def garderobe():
    """Hakenleiste mit drei Jacken, 1,1 m; Wand −z, Ursprung in der Mitte der Leiste."""
    p = Shop("garderobe", ground=False, ao=0.1)
    p.box("nussbaum", (0, 0, 0.012), (1.1, 0.11, 0.024), "#3b2214", bevel=0.006)
    for k in range(5):
        x = -0.44 + k * 0.22
        p.tube("messing", [(x, 0.0, 0.024), (x, -0.012, 0.06), (x, 0.012, 0.085), (x, 0.03, 0.08)], 0.006, "#c39a45", sides=7)
        p.blob("messing", (x, 0.034, 0.08), (0.009, 0.009, 0.009), "#c39a45", seg=8, rings=5)
    for x, mat, col, h, w in ((-0.44, "leder", "#2a211c", 0.66, 0.40), (0.0, "jeans", "#3a4a63", 0.62, 0.40), (0.44, "stoff", "#5a5a3c", 0.86, 0.38)):
        seg, rows = 20, 7
        pos, nrm, tri, col3 = [], [], [], []
        for j in range(rows + 1):
            t = j / rows
            ww = w * (0.26 + 0.74 * min(1, t * 4.0) ** 0.6) * (1 + 0.05 * t)
            dd = 0.07 + 0.05 * min(1, t * 3)
            for k in range(seg + 1):
                a = 2 * math.pi * k / seg
                fold = 1 + 0.10 * math.sin(a * 5 + x * 9) * t + 0.06 * math.sin(a * 9 + 2) * t
                pos.append((x + ww / 2 * math.cos(a) * fold, -0.005 - h * t, 0.075 + dd * 0.62 * math.sin(a) * fold))
                nrm.append((math.cos(a) * dd - 0.3 * math.cos(a * 5 + x * 9) * t * math.sin(a), 0.15 if j == 0 else 0, math.sin(a) * ww * 0.6 + 0.3 * math.cos(a * 5 + x * 9) * t * 0.1))
                col3.append(np.array(srgb(col)) * (0.72 + 0.34 * (0.5 + 0.5 * math.sin(a * 5 + x * 9 + 0.9))))
        for j in range(rows):
            for k in range(seg):
                q = j * (seg + 1) + k
                tri += [(q, q + seg + 1, q + seg + 2), (q, q + seg + 2, q + 1)]
        p.add(mat, pos, nrm, tri, np.clip(np.array(col3), 0, 1))
        for s in (-1, 1):                                                                # Ärmel
            p.tube(mat, [(x + s * w * 0.34, -0.07, 0.08), (x + s * w * 0.50, -0.2, 0.09), (x + s * w * 0.53, -h * 0.55, 0.10), (x + s * w * 0.48, -h * 0.84, 0.10)], 0.046, mix(col, "#000000", 0.12), sides=9)
        p.tube(mat, [(x - 0.06, -0.012, 0.11), (x, -0.075, 0.128), (x + 0.06, -0.012, 0.11)], 0.014, mix(col, "#000000", 0.2), sides=6)
    return p


def pokal():
    p = Shop("pokal", ao=0.04)
    g = "#c9a24a"
    p.box("marmor", (0, 0.025, 0), (0.09, 0.05, 0.09), "#3a3a3c", bevel=0.004)
    p.lathe("messing", [(0.03, 0.05), (0.01, 0.07), (0.009, 0.11), (0.02, 0.125), (0.05, 0.17), (0.056, 0.23), (0.053, 0.23), (0.045, 0.17), (0, 0.14)], g, seg=18)
    for s in (-1, 1):
        p.tube("messing", [(s * 0.05, 0.215, 0), (s * 0.08, 0.21, 0), (s * 0.075, 0.17, 0), (s * 0.044, 0.155, 0)], 0.0045, g, sides=6)
    return p


def erdnuesse():
    p = Shop("erdnuesse", ao=0.03)
    p.lathe("keramik", [(0, 0), (0.04, 0), (0.07, 0.04), (0.066, 0.042), (0.038, 0.008), (0, 0.008)], "#6a3a24", seg=20)
    p.lathe("essen", [(0.061, 0.028), (0.03, 0.036), (0, 0.037)], "#a87438", seg=16)
    rng = seed("nuss")
    for k in range(34):
        a, r = k * 2.4, 0.052 * math.sqrt((k + 0.5) / 34)
        p.blob("essen", (r * math.sin(a), 0.033 + 0.008 * (1 - r / 0.055) + rng.uniform(0, 0.004), r * math.cos(a)), (0.010, 0.006, 0.006), mix("#d9a860", "#b9803c", rng.random()), seg=6, rings=4, turn=rot(rng.uniform(0, 360)))
    return p


def kerze():
    p = Shop("kerze", ao=0.03)
    p.lathe("messing", [(0, 0), (0.045, 0), (0.048, 0.008), (0.018, 0.014), (0.014, 0.04), (0.016, 0.05), (0, 0.05)], "#b98f3c", seg=16)
    p.glow = 0.25
    p.lathe("matt", [(0.011, 0.045), (0.0105, 0.11), (0.006, 0.108), (0, 0.106)], "#f3e6c4", seg=12)
    p.glow = 0.0
    p.rod("lack", (0, 0.10, 0), (0, 0.118, 0), 0.0012, "#1a1410", sides=4)
    p.glow = 4.0
    p.blob("licht", (0, 0.127, 0), (0.0055, 0.015, 0.0055), "#ffc45a", seg=7, rings=6)
    p.glow = 0.0
    return p


def lampe_billard():
    """Lange Messinglampe mit zwei grünen Glasschirmen über dem Tresen, 1,1 m."""
    p = Shop("lampe_billard", ground=False, ao=0.0)
    b = "#b98f3c"
    for x in (-0.4, 0.4):
        p.rod("messing", (x, 0, 0), (x, -0.5, 0), 0.004, b, sides=6, cap=False)
        p.lathe("messing", [(0.035, -0.012), (0.035, 0), (0, 0)], b, seg=14, center=(x, 0, 0))
    p.rod("messing", (-0.55, -0.5, 0), (0.55, -0.5, 0), 0.012, b, sides=10)
    for x in (-0.33, 0.33):
        p.lathe("messing", [(0.03, -0.58), (0.03, -0.52), (0, -0.505)], b, seg=14, center=(x, 0, 0))
        p.glow = 0.12
        p.lathe("lack", [(0.17, -0.73), (0.145, -0.65), (0.08, -0.59), (0.03, -0.57)], "#1f7a45", seg=26, center=(x, 0, 0))
        p.glow = 0.9
        p.lathe("licht", [(0, -0.587), (0.078, -0.596), (0.141, -0.654), (0.167, -0.73)], "#fff0cf", seg=26, center=(x, 0, 0))
        p.glow = 3.6
        p.blob("licht", (x, -0.66, 0), (0.035, 0.045, 0.035), "#ffd79a", seg=12, rings=8)
        p.glow = 0.0
        p.lathe("messing", [(0.169, -0.732), (0.173, -0.728), (0.169, -0.722)], b, seg=26, center=(x, 0, 0))
    p.marks["licht"] = (0, -0.85, 0)
    return p


BUILD = [koelsch, koelsch_leer, kranz, bierdeckel, deckel_stapel, zapfanlage, glaeserspuele, flaschenreihe, flaschenreihe_b, glaeserreihe, rueckbuffet, fussstange, dartscheibe,
         spielautomat, musikbox, fass, garderobe, pokal, erdnuesse, kerze, lampe_billard]
