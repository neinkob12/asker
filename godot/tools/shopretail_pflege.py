"""Apotheke und Drogerie (Auftrag 64): Packungen und Flaschen als vorgebaute Reihen, Schubladenwand, Kreuz, Waage, Schminktisch, Laufband."""
import math

import numpy as np

import shopkit
from shopretail_dock import Angedockt
from shopretail_kit import R, dreh, mix, rot, seed
from shopretail_base import smooth

W = 0.93


def mittel(cell, k=1.0):
    return tuple(np.clip(np.array(shopkit.SHEET.mean(cell)) * k, 0, 1))


# ------------------------------------------------------------------------------------------------ Packungen
def schachtel(p, cell, x, y, z, sx, sy, sz, top=True):
    """Bedruckte Schachtel: Mitte x, Unterkante y, Vorderseite bei z."""
    col = mittel(cell, 0.9)
    a, b = sx / 2, sz
    p.quad(cell, [(x - a, y, z), (x + a, y, z), (x + a, y + sy, z), (x - a, y + sy, z)])
    for s in (-1, 1):
        p.flat4("papier", [(x + s * a, y, z if s > 0 else z - b), (x + s * a, y, z - b if s > 0 else z), (x + s * a, y + sy, z - b if s > 0 else z), (x + s * a, y + sy, z if s > 0 else z - b)], col)
    if top:
        p.quad(cell, [(x - a, y + sy, z), (x + a, y + sy, z), (x + a, y + sy, z - b), (x - a, y + sy, z - b)], (0, 0, 1, min(sz / sy, 1) if sz < sy else 1))


def medreihen():
    """Freiwahl: Schachteln in Stapeln nebeneinander, je Sorte eigene Größe."""
    out = []
    for j in range(6):
        p = R("medreihe_%d" % j, ground=False, ao=0.03, grime=0.0)
        rng = seed("med%d" % j)
        x, k = -W / 2, j * 5 % 16
        while x < W / 2 - 0.07:
            f = 0.62 + 0.5 * seed("schachtel%d" % k).random()
            sx, sy, sz = 0.115 * f, 0.0535 * f, 0.06
            n = 1 if f > 0.95 else 2
            hoch = max(int(0.20 / sy) - int(rng.integers(0, 2)), 2)
            for q in range(n):
                if x + sx > W / 2:
                    break
                for i in range(hoch - (1 if rng.random() < 0.3 else 0)):
                    schachtel(p, "med%02d" % k, x + sx / 2 + float(rng.uniform(-0.0015, 0.0015)), i * (sy + 0.0004), 0.13 - float(rng.uniform(0, 0.007)), sx, sy, 0.22, True)
                x += sx + 0.003
            x += 0.004
            k = (k + int(rng.integers(1, 4))) % 16
        out.append(p)
    p = R("schachteln", ao=0.03, grime=0.0)                                        # lose Schachteln an der Kasse
    for i, (k, x, z, t) in enumerate(((3, -0.03, 0.02, 0.2), (0, 0.05, -0.02, -0.4), (9, 0.0, 0.0, 0.9))):
        p.place((x, 0.05 if i == 2 else 0.0, z), dreh(0, t, 0))
        schachtel(p, "med%02d" % k, 0, 0, 0.03, 0.11, 0.05, 0.05)
    p.place()
    out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Flaschen, Tuben, Dosen
def pflege(p, k, x, z, voll=True):
    """Ein Pflegeprodukt mit Etikett `care<k>`: k bestimmt Form und Größe. `voll` = mit Etikett und Verschluss (vorn), sonst nur die Form."""
    cell = "care%02d" % (k % 16)
    c = np.array(shopkit.SHEET.mean(cell))
    hell = tuple(np.clip(c * 0.55 + 0.45, 0, 1))
    art = k % 16
    w = 0.0
    if not voll and art not in (5, 8, 14):                                         # zweite Reihe: nur die Masse, man sieht kaum etwas davon
        ww, hh = {3: (0.088, 0.196), 4: (0.088, 0.196), 7: (0.050, 0.186), 10: (0.050, 0.186), 13: (0.056, 0.15)}.get(art, (0.064, 0.165))
        p.b("plastik", x, 0, z, ww * 0.9, hh, 0.036, tuple(c), n=0)
        return ww
    deckel = "#f2f1ec" if (art * 7) % 3 else "#2c2c30"
    if art in (0, 1, 9, 15):                                                       # flache Flasche mit Klappdeckel
        w, d, h = 0.066, 0.036, 0.165
        p.rbox("plastik", (x, h / 2, z), (w, h, d), tuple(c), bevel=0.013, n=1)
        if voll:
            p.b("plastik", x, h, z, 0.040, 0.028, 0.026, deckel, n=0)
            p.quad(cell, [(x - 0.026, 0.030, z + d / 2 + 0.0005), (x + 0.026, 0.030, z + d / 2 + 0.0005), (x + 0.026, 0.130, z + d / 2 + 0.0005), (x - 0.026, 0.130, z + d / 2 + 0.0005)], (0, 0, 1, 1))
    elif art in (2, 6, 11):                                                        # runde Flasche mit Pumpe
        w, h = 0.064, 0.140
        p.lathe("plastik", [(0.032, 0), (0.032, h - 0.012), (0.014, h)], hell, seg=8, center=(x, 0, z))
        if voll:
            p.wrap(cell, 0.0326, 0.024, 0.112, arc=(-72, 72), seg=5, center=(x, 0, z))
            p.lathe("plastik", [(0.014, h), (0.013, h + 0.018), (0.005, h + 0.020), (0.005, h + 0.038)], deckel, seg=6, center=(x, 0, z))
            p.b("plastik", x + 0.008, h + 0.036, z, 0.038, 0.010, 0.014, deckel, n=0)
    elif art in (7, 10):                                                           # Sprühdose
        w, h = 0.050, 0.150
        p.lathe("blech", [(0.0245, 0), (0.0245, h - 0.014), (0.018, h)], tuple(c), seg=8, center=(x, 0, z))
        if voll:
            p.wrap(cell, 0.0249, 0.020, 0.112, arc=(-85, 85), seg=6, center=(x, 0, z))
            p.lathe("plastik", [(0.0215, h - 0.010), (0.0215, h + 0.036), (0, h + 0.038)], deckel, seg=8, center=(x, 0, z))
    elif art in (3, 4):                                                            # große Flasche mit Griffmulde und Drehdeckel
        w, d, h = 0.088, 0.054, 0.200
        p.rbox("plastik", (x, h / 2 - 0.012, z), (w, h - 0.024, d), tuple(c), bevel=0.018, n=1)
        if voll:
            p.lathe("plastik", [(0.017, h - 0.030), (0.017, h + 0.024), (0, h + 0.025)], "#d8432f" if art == 4 else "#f0f0ec", seg=8, center=(x, 0, z))
            p.quad(cell, [(x - 0.034, 0.024, z + d / 2 + 0.0005), (x + 0.034, 0.024, z + d / 2 + 0.0005), (x + 0.034, 0.124, z + d / 2 + 0.0005), (x - 0.034, 0.124, z + d / 2 + 0.0005)])
    elif art in (12,):                                                             # Tablettendose
        w, h = 0.066, 0.110
        p.lathe("plastik", [(0.033, 0), (0.033, h - 0.010), (0.028, h)], tuple(c * 0.9), seg=8, center=(x, 0, z))
        if voll:
            p.wrap(cell, 0.0334, 0.014, 0.092, arc=(-68, 68), seg=5, center=(x, 0, z))
            p.lathe("plastik", [(0.030, h - 0.004), (0.030, h + 0.019), (0, h + 0.021)], "#f2f1ec", seg=10, center=(x, 0, z))
    elif art in (13,):                                                             # Tube auf dem Kopf
        w = 0.056
        if voll:
            p.lathe("plastik", [(0.018, 0), (0.019, 0.024), (0, 0.024)], deckel, seg=8, center=(x, 0, z))
            p.quad(cell, [(x - 0.022, 0.026, z + 0.019), (x + 0.022, 0.026, z + 0.019), (x + 0.026, 0.150, z + 0.002), (x - 0.026, 0.150, z + 0.002)])
        for s in (-1, 1):
            p.flat4("plastik", [(x + s * 0.022, 0.026, z + 0.019 * s), (x + s * 0.022, 0.026, z - 0.019 * s), (x + s * 0.026, 0.150, z - 0.002 * s), (x + s * 0.026, 0.150, z + 0.002 * s)], tuple(c * 0.9))
    else:                                                                          # Schachtel: Waschmittel (5, 14), Seife, Riegel
        w, h, d = (0.150, 0.195, 0.062) if art in (5, 14) else (0.072, 0.094, 0.05)
        schachtel(p, cell, x, 0, z + d / 2, w, h, d)
    return w


def pflegereihe(name, arten, rng, menge=3, tief=2):
    p = R(name, ground=False, ao=0.035, grime=0.0)
    x, i = -W / 2, 0
    while True:
        k = arten[i % len(arten)]
        w0 = {5: 0.150, 14: 0.150, 3: 0.088, 4: 0.088, 8: 0.072, 7: 0.050, 10: 0.050, 13: 0.056}.get(k % 16, 0.066)
        for q in range(menge if w0 < 0.1 else 2):
            if x + w0 > W / 2:
                return p
            fehlt = rng.random() < 0.08
            for r in range(tief):
                if fehlt and r == 0:
                    continue
                pflege(p, k, x + w0 / 2, 0.125 - w0 * 0.32 - r * 0.078 - float(rng.uniform(0, 0.008)), voll=r == 0 or fehlt)
            x += w0 + 0.006
        i += 1
        x += 0.006


def pflegereihen():
    sorten = [("haar", [[0, 9, 2, 10], [1, 0, 11, 6], [10, 11, 0, 7]]), ("koerper", [[7, 1, 6, 13], [2, 8, 9, 7], [13, 6, 1, 15]]),
              ("gesund", [[12, 13, 12, 15], [15, 12, 8, 13]]), ("putz", [[3, 4, 5], [5, 14, 3], [4, 3, 14]])]
    out = []
    for name, sets in sorten:
        for j, arten in enumerate(sets):
            out.append(pflegereihe("reihe_%s_%d" % (name, j), arten, seed(name + str(j))))
    for k in range(16):                                                            # Einzelstücke zum Hinstellen
        p = R("pflege_%02d" % k, ao=0.03, grime=0.0)
        pflege(p, k, 0, 0)
        out.append(p)
    p = R("reihe_riegel", ground=False, ao=0.03, grime=0.0)                        # Riegel und Traubenzucker in offenen Kartons
    for i in range(5):
        x = -0.372 + i * 0.186
        cell = "care15" if i % 2 == 0 else "med05"
        c = mittel(cell, 0.9)
        for s in (-1, 1):
            p.b("karton", x + s * 0.087, 0, 0.02, 0.002, 0.07, 0.20, c, n=0)
        p.b("karton", x, 0, -0.08, 0.174, 0.115, 0.002, c, n=0)
        p.quad(cell, [(x - 0.087, 0.055, -0.0785), (x + 0.087, 0.055, -0.0785), (x + 0.087, 0.115, -0.0785), (x - 0.087, 0.115, -0.0785)], (0, 0.1, 1, 0.55))
        p.b("karton", x, 0, 0.12, 0.174, 0.034, 0.002, c, n=0)
        for q in range(6):
            p.place((x - 0.070 + q * 0.028, 0.012, 0.0), dreh(-0.10, 0, 0))
            schachtel(p, cell, 0, 0, 0.10, 0.024, 0.062, 0.17)
        p.place()
    out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Apotheke
def schubladenwand():
    """Apothekerschrank (1 m): 5 x 11 kleine Schubladen mit Messingmuscheln und Emailleschildern, Sockel und Kranz. Korpus färbbar."""
    p = R("schubladenwand", worn=0.55, grime=0.10, ao=0.06)
    w, h, d = 1.0, 2.15, 0.42
    p.tint = True
    p.b("lackholz", 0, 0.10, d / 2, w, h - 0.16, d - 0.02, "#d9d9d9", bevel=0.0)
    p.b("lackholz", 0, 0, d / 2 - 0.01, w, 0.10, d - 0.05, "#a8a8a8", bevel=0.003)
    p.b("lackholz", 0, h - 0.06, d / 2 + 0.01, w, 0.06, d + 0.02, "#f0f0f0", bevel=0.010, n=2)
    p.tint = False
    cols, rows = 5, 11
    cw, rh = w / cols, (h - 0.18) / rows
    rng = seed("schub")
    worte = ["med%02d" % i for i in range(16)]
    for r in range(rows):
        for c in range(cols):
            x, y = -w / 2 + cw * (c + 0.5), 0.115 + rh * r
            raus = 0.05 if (r, c) in ((3, 1), (7, 3)) else 0.0                      # zwei stehen einen Spalt offen
            z = d - 0.010 + raus
            p.tint = True
            p.b("lackholz", x, y, z - raus / 2, cw - 0.010, rh - 0.010, 0.020 + raus, "#fbfbfb", bevel=0)
            p.tint = False
            p.b("emaille", x, y + rh * 0.56, z + 0.0095, 0.088, 0.034, 0.003, "#f4f1e6", bevel=0, n=0)
            p.b("matt", x, y + rh * 0.56 + 0.013, z + 0.0126, float(rng.uniform(0.04, 0.070)), 0.0055, 0.0003, "#3b4046", n=0)
            p.b("matt", x, y + rh * 0.56 + 0.022, z + 0.0126, float(rng.uniform(0.025, 0.055)), 0.0025, 0.0003, "#7a7f86", n=0)
            prof = [(0.0, 0.017), (0.015, 0.013), (0.021, 0.0)]                    # Muschelgriff: halbe Schale
            p.lathe("messing", [(0.022, 0.0), (0.0205, 0.007), (0.014, 0.0135), (0, 0.016)], "#c49a4e", at=(x, y + rh * 0.36, z + 0.010), turn=rot(0, 90, 0), seg=5, arc=(180, 360))
    p.solid((0, h / 2, d / 2), (w, h, d))
    return p


def kreuz():
    out = []
    for name, tief in (("apothekenkreuz", 0.09),):
        p = R(name, ground=False, ao=0.0, worn=0.2)                                # Leuchtkreuz an der Wand, 0,5 m
        a, b = 0.27, 0.095
        umriss = [(-b, -a), (b, -a), (b, -b), (a, -b), (a, b), (b, b), (b, a), (-b, a), (-b, b), (-a, b), (-a, -b), (-b, -b)]
        from shapely.geometry import Polygon
        poly = Polygon(umriss)
        p.plate("blech", poly, 0.012, tief - 0.008, "#d9dcdc", bevel=0.006)
        p.glow = 1.5
        p.sheet("licht", poly.buffer(-0.014), tief - 0.0075, "#18a04c")
        p.glow = 3.2
        for q in (0.036, 0.060):
            ring = poly.buffer(-q)
            p.sheet("licht", ring.difference(poly.buffer(-q - 0.008)), tief - 0.0068, "#9dffb8")
        p.glow = 0.0
        out.append(p)
    return out


def geraete():
    out = []
    p = R("waage", worn=0.4)                                                       # Personenwaage mit Säule
    p.b("blech", 0, 0.012, 0, 0.36, 0.045, 0.44, "#dfe3e4", bevel=0.012, n=2)
    p.b("gummi", 0, 0.057, 0.03, 0.30, 0.003, 0.32, "#3a3e42", bevel=0.001)
    for i in range(9):
        p.b("gummi", 0, 0.060, -0.09 + i * 0.030, 0.28, 0.002, 0.006, "#2a2d30", n=0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.014), (0, 0.014)], "#222426", seg=10, center=(sx * 0.14, 0, sz * 0.18))
    p.b("blech", 0, 0.05, -0.185, 0.085, 1.02, 0.045, "#dfe3e4", bevel=0.010, n=2)
    p.place((0, 1.09, -0.175), dreh(-0.35, 0, 0))
    p.rbox("blech", (0, 0.05, 0), (0.22, 0.16, 0.05), "#dfe3e4", bevel=0.014, n=2)
    p.glow = 0.7
    p.label("lauf", (0, 0.07, 0.0256), (0.17, 0.055))
    p.glow = 0.0
    p.b("plastik", 0, 0.0, 0.025, 0.05, 0.018, 0.004, "#2f8a55", bevel=0.002)
    p.place()
    p.solid((0, 0.55, -0.05), (0.36, 1.1, 0.42))
    out.append(p)
    p = R("blutdruck", worn=0.3, ao=0.06)                                          # Blutdruckmesser auf der Theke
    p.b("plastik", 0, 0, 0, 0.15, 0.045, 0.12, "#eceeee", bevel=0.012, n=2)
    p.place((0, 0.047, 0.004), rot(0, -90, 0))
    p.b("plastik", 0, -0.036, 0, 0.10, 0.072, 0.003, "#22282a", bevel=0.001)
    p.glow = 0.5
    p.label("nummer", (0, 0, 0.0022), (0.088, 0.055))
    p.glow = 0.0
    p.place()
    p.lathe("stoff", [(0.055, 0.0), (0.058, 0.004), (0.058, 0.116), (0.055, 0.12), (0.045, 0.118), (0.045, 0.002)], "#2f4a68", seg=20, at=(0.17, 0.055, -0.06), turn=rot(0, 90, 0))
    p.tube("gummi", smooth([(0.07, 0.02, 0.0), (0.095, 0.02, 0.05), (0.13, 0.012, 0.07), (0.17, 0.02, 0.06)], 3), 0.004, "#2a2d30", sides=6)
    out.append(p)
    p = R("moerser", worn=0.7, ao=0.05)
    p.lathe("messing", [(0.045, 0), (0.048, 0.008), (0.034, 0.020), (0.046, 0.045), (0.056, 0.095), (0.062, 0.100), (0.060, 0.106), (0.050, 0.100), (0.040, 0.05), (0, 0.035)], "#a5823f", seg=24)
    p.rod("messing", (0.0, 0.032, 0.0), (0.066, 0.175, 0.01), 0.008, "#b08c48", sides=10)
    p.lathe("messing", [(0, -0.014), (0.012, -0.010), (0.014, 0), (0.011, 0.010), (0, 0.013)], "#b08c48", seg=10, at=(0.066, 0.178, 0.0104))
    out.append(p)
    for i, (c, f) in enumerate((("#e9e2d0", "#2f5a48"), ("#dfe4e2", "#274a78"), ("#8a5a2a", "#efe4c8"))):     # Standgefäße mit Schild
        p = R("apothekerglas_%d" % i, worn=0.4, ao=0.05)
        mat = "keramik"
        p.lathe(mat, [(0.040, 0), (0.044, 0.006), (0.050, 0.03), (0.052, 0.13), (0.042, 0.160), (0.034, 0.168), (0.036, 0.176), (0, 0.176)], c, seg=20)
        p.lathe(mat, [(0.040, 0.176), (0.040, 0.186), (0.022, 0.198), (0.010, 0.204), (0.014, 0.216), (0.010, 0.226), (0, 0.228)], c, seg=18)
        p.lathe("lack", [(0.0528, 0.045), (0.0532, 0.105)], "#f6f1e2", seg=8, arc=(-48, 48))
        for y, ww in ((0.082, 26), (0.068, 18)):
            p.lathe("matt", [(0.0536, y - 0.0035), (0.0536, y + 0.0035)], f, seg=4, arc=(-ww, ww))
        for y in (0.018, 0.138):
            p.lathe("lack", [(0.0512, y - 0.002), (0.0532, y), (0.0512, y + 0.002)], f, seg=20)
        out.append(p)
    p = R("spuckschutz", ground=False, ao=0.0, worn=0.3)                           # Scheibe auf der Theke, 0,95 m
    p.alpha = 0.12
    p.box("glas", (0, 0.42, 0), (0.95, 0.62, 0.006), "#dff0ee", bevel=0.0)
    p.alpha = 0.18
    for s in (-1, 1):
        p.rod("stahl", (s * 0.44, 0, -0.012), (s * 0.44, 0.70, -0.012), 0.008, "#b9bec2", sides=8)
        p.lathe("stahl", [(0.035, 0), (0.035, 0.005), (0.010, 0.010)], "#b9bec2", seg=14, center=(s * 0.44, 0, -0.012))
    out.append(p)
    p = R("prospektstaender", worn=0.5, ao=0.08)                                   # Bodenständer mit Broschüren
    p.b("blech", 0, 0, 0, 0.36, 0.014, 0.30, "#c9cdd0", bevel=0.004)
    p.b("blech", 0, 0.014, -0.05, 0.05, 1.50, 0.022, "#c9cdd0", bevel=0.004)
    rng = seed("prospekt")
    for i in range(4):
        y, z = 0.38 + i * 0.29, 0.02
        p.place((0, y, z), dreh(-0.22, 0, 0))
        p.b("blech", 0, 0, 0.0, 0.32, 0.006, 0.05, "#c9cdd0", n=0)
        p.b("blech", 0, 0, 0.026, 0.32, 0.055, 0.002, "#d8dcde", n=0)
        p.b("blech", 0, 0, -0.026, 0.32, 0.19, 0.002, "#c9cdd0", n=0)
        for q in range(2):
            cell = "plakat%02d" % ((i * 2 + q * 5 + 3) % 12)
            n = int(rng.integers(3, 8))
            x = -0.078 + q * 0.156
            p.box("papier", (x, 0.115, -0.018 + n * 0.002), (0.132, 0.21, 0.004 * n), "#e8e4da", bevel=0)
            p.label(cell, (x, 0.115, -0.0175 + n * 0.004), (0.132, 0.21))
        p.place()
    p.solid((0, 0.75, 0), (0.36, 1.5, 0.3))
    out.append(p)
    p = R("wasserspender", worn=0.5)
    p.b("plastik", 0, 0, 0, 0.31, 0.98, 0.32, "#e9ebea", bevel=0.020, n=2)
    p.b("plastik", 0, 0.62, 0.150, 0.24, 0.26, 0.022, "#4a545c", bevel=0.006)
    p.b("stahl", 0, 0.61, 0.175, 0.20, 0.012, 0.075, "#a9aeb2", bevel=0.003)
    for s, c in ((-1, "#2f6ab0"), (1, "#c23a30")):
        p.b("plastik", s * 0.055, 0.80, 0.175, 0.026, 0.045, 0.030, c, bevel=0.005)
    p.lathe("plastik", [(0.115, 0.98), (0.120, 0.995), (0.07, 1.02), (0.06, 1.04)], "#dfe2e2", seg=20)
    p.alpha = 0.42
    p.lathe("glas", [(0.05, 1.02), (0.06, 1.05), (0.130, 1.09), (0.135, 1.12), (0.135, 1.22), (0.128, 1.235), (0.135, 1.25), (0.135, 1.36), (0.12, 1.39), (0, 1.395)], "#8fc4e8", seg=20)
    p.alpha = 0.18
    p.lathe("plastik", [(0.034, 0.60), (0.036, 0.64), (0.036, 0.94), (0.030, 0.95)], "#f4f4f2", seg=12, center=(0.180, 0, 0.09))
    p.solid((0, 0.7, 0), (0.33, 1.4, 0.34))
    out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Drogerie
def kopfschilder():
    """Leuchtende Blende über einer Gondel (1 m), Grund färbbar, dazu mit Abteilungsnamen."""
    out = []
    for name in ("", "pflege", "koerper", "gesund", "haushalt"):
        p = R("regalkopf" + ("_" + name if name else ""), ground=False, ao=0.0, worn=0.25)
        p.tint = True
        p.glow = 0.10
        p.b("blech", 0, 0, 0.215, 1.0, 0.24, 0.43, "#f2f2f2", bevel=0.006)
        p.tint = False
        p.glow = 2.6
        p.b("licht", 0, -0.012, 0.36, 0.96, 0.012, 0.045, "#fff6e4", bevel=0.002)
        p.glow = 0.0
        if name:
            p.glow = 0.35
            p.label("schild_" + name, (0, 0.12, 0.4306), (0.62, 0.173))
            p.glow = 0.0
        out.append(p)
    return out


def drogerie():
    out = []
    p = R("laufband", ground=False, ao=0.05, worn=0.6)                             # liegt auf der Theke, 1,2 m, Oberkante 4 cm
    p.b("stahl", 0, 0, 0, 1.24, 0.034, 0.54, "#b4b9bd", bevel=0.006)
    p.b("gummi", 0, 0.034, 0, 1.18, 0.005, 0.46, "#26282b", bevel=0.002)
    for s in (-1, 1):
        p.b("stahl", 0, 0.034, s * 0.250, 1.24, 0.022, 0.018, "#b4b9bd", bevel=0.004)
    p.b("altblech", 0.12, 0.039, 0, 0.022, 0.030, 0.42, "#d98f1f", bevel=0.005)     # Warentrenner
    out.append(p)
    p = R("schminktisch", worn=0.35)                                                # Probiertisch mit Lampenspiegel, färbbar
    w = 1.15
    p.tint = True
    p.b("lackholz", 0, 0.08, 0.24, w - 0.06, 0.74, 0.44, "#ececec", bevel=0.004)
    p.tint = False
    p.b("matt", 0, 0, 0.22, w - 0.12, 0.08, 0.38, "#2b2b2e", n=0)
    for i in range(3):
        for r in range(2):
            x = (i - 1) * 0.36
            p.tint = True
            p.b("lackholz", x, 0.11 + r * 0.35, 0.462, 0.345, 0.335, 0.016, "#ffffff", bevel=0.004)
            p.tint = False
            p.rod("messing", (x - 0.05, 0.34 + r * 0.35, 0.486), (x + 0.05, 0.34 + r * 0.35, 0.486), 0.005, "#c9a052", sides=6)
            for q in (-1, 1):
                p.b("messing", x + q * 0.04, 0.337 + r * 0.35, 0.477, 0.006, 0.006, 0.018, "#c9a052", n=0)
    p.b("marmor", 0, 0.82, 0.25, w, 0.028, 0.50, "#efeae4", bevel=0.006, n=2)
    p.b("lackholz", 0, 0.848, 0.030, w - 0.04, 1.02, 0.045, "#f1ede6", bevel=0.008, n=2)
    q = 0.0535
    for i in range(6):                                                              # Spiegel: ruhiger Verlauf statt greller Fläche
        y0, y1 = 0.95 + i * 0.135, 0.95 + (i + 1) * 0.135
        c0, c1 = (np.array((0.36, 0.40, 0.43)) + np.array((0.36, 0.36, 0.35)) * (v / 6.0) for v in (i, i + 1))
        p.add("chrom", [(-0.42, y0, q), (0.42, y0, q), (0.42, y1, q), (-0.42, y1, q)], [(0, 0, 1)] * 4, [(0, 1, 2), (0, 2, 3)], np.array([c0, c0, c1, c1]))
    for k in range(3):
        a = -0.30 + k * 0.10
        p.flat4("chrom", [(a, 0.95, q + 0.0004), (a + 0.035 + 0.02 * k, 0.95, q + 0.0004), (a + 0.36 + 0.02 * k, 1.76, q + 0.0004), (a + 0.33, 1.76, q + 0.0004)], (0.80, 0.83, 0.85))
    for i in range(5):
        for s in (-1, 1):
            y = 0.99 + i * 0.185
            p.lathe("messing", [(0.022, 0), (0.022, 0.008), (0.014, 0.014)], "#c9a052", at=(s * 0.485, y, 0.053), turn=rot(0, 90, 0), seg=12)
            p.glow = 2.8
            p.lathe("licht", [(0.012, 0.010), (0.024, 0.024), (0.026, 0.036), (0.018, 0.050), (0, 0.056)], "#ffe9c4", at=(s * 0.485, y, 0.053), turn=rot(0, 90, 0), seg=12)
            p.glow = 0.0
    p.marks["licht"] = (0, 1.5, 0.3)
    p.marks["oben"] = (0, 0.848, 0.28)
    p.solid((0, 0.45, 0.25), (w, 0.9, 0.5))
    out.append(p)
    farben = ["#a3182c", "#c8304a", "#d8607a", "#7a1c3c", "#b84a3a", "#e08a80", "#8a2f58", "#c0503c", "#d02848"]
    p = R("lippenstifte", ao=0.03, grime=0.0)                                       # Aufsteller: drei Stufen Lippenstifte
    for r in range(3):
        p.b("plastik", 0, 0, -0.05 + 0.05 * (1 - r), 0.34, 0.028 + r * 0.028, 0.05, "#26262a", bevel=0.003)
        for i in range(9):
            x, y, z = -0.144 + i * 0.036, 0.028 + r * 0.028, -0.05 + 0.05 * (1 - r)
            auf = (i + r) % 4 == 0
            p.lathe("messing", [(0.0085, 0), (0.0085, 0.022), (0.007, 0.024)] + ([(0.007, 0.034)] if auf else [(0.0085, 0.024), (0.0085, 0.055), (0, 0.055)]), "#c9a052" if (i // 3) % 2 else "#33333a", seg=8, center=(x, y, z))
            if auf:
                p.lathe("feucht", [(0.0062, 0.034), (0.0062, 0.050), (0.0035, 0.058), (0, 0.059)], farben[(i + r * 2) % 9], seg=8, center=(x, y, z))
    p.quad("schild_neu", [(-0.10, 0.118, -0.074), (0.10, 0.118, -0.074), (0.10, 0.174, -0.074), (-0.10, 0.174, -0.074)])
    p.b("plastik", 0, 0.084, -0.078, 0.34, 0.095, 0.004, "#26262a", bevel=0.001)
    out.append(p)
    p = R("nagellack", ao=0.03, grime=0.0)
    p.b("plastik", 0, 0, 0, 0.30, 0.016, 0.13, "#ecebe8", bevel=0.004)
    pal = farben + ["#2f3a6a", "#3a7a78", "#e0b8c0", "#c9b26a", "#5a3a6a", "#e8e2d8"]
    for r in range(3):
        for i in range(8):
            x, z = -0.126 + i * 0.036, 0.042 - r * 0.040
            p.lathe("feucht", [(0.0125, 0.016), (0.014, 0.019), (0.014, 0.040), (0.006, 0.046), (0, 0.046)], pal[(i * 2 + r * 5) % len(pal)], seg=8, center=(x, 0, z))
            p.lathe("plastik", [(0.0068, 0.045), (0.0055, 0.082), (0, 0.083)], "#222226", seg=6, center=(x, 0, z))
    out.append(p)
    for j in range(2):                                                              # Düfte: Flakons aus Glas in einer Reihe
        p = R("flakonreihe_%d" % j, ground=False, ao=0.04, grime=0.0)
        rng = seed("flakon%d" % j)
        x = -W / 2 + 0.03
        toene = ["#e8c078", "#d89aa8", "#9ac0d8", "#c8d8a8", "#e0b090", "#b8a0d0"]
        while x < W / 2 - 0.04:
            t = int(rng.integers(0, 4))
            c = toene[int(rng.integers(0, 6))]
            n = int(rng.integers(1, 4))
            for q in range(n):
                if x > W / 2 - 0.04:
                    break
                z = 0.06 - float(rng.uniform(0, 0.01))
                if t == 0:
                    ww, h = 0.060, 0.075
                    p.rbox("feucht", (x, h / 2, z), (0.054, h, 0.030), c, bevel=0.006, n=1)
                elif t == 1:
                    ww, h = 0.064, 0.060
                    p.lathe("feucht", [(0.018, 0), (0.029, 0.014), (0.029, 0.034), (0.009, h)], c, seg=10, center=(x, 0, z))
                elif t == 2:
                    ww, h = 0.042, 0.110
                    p.rbox("feucht", (x, h / 2, z), (0.036, h, 0.030), c, bevel=0.005, n=1)
                else:
                    ww, h = 0.072, 0.095
                    schachtel(p, "care%02d" % [6, 10, 2][q % 3], x, 0, z + 0.02, 0.062, 0.095, 0.05)
                if t < 3:
                    p.lathe("messing", [(0.009, h), (0.012, h + 0.012), (0.012, h + 0.030), (0, h + 0.031)], "#c9a860" if t != 2 else "#2a2a2e", seg=8, center=(x, 0, z))
                    p.b("papier", x, h * 0.30, z + 0.0156 if t != 1 else z + 0.029, 0.026, h * 0.30, 0.0008, "#f5efe2", n=0)
                x += ww + 0.012
            x += 0.018
        out.append(p)
    p = R("aktionskorb", worn=0.7, ao=0.14)                                         # Drahtkorb auf Beinen, gefüllt
    w, d, h0, h1 = 0.92, 0.62, 0.42, 0.80
    c = "#b9bec2"
    for y in (h0, (h0 + h1) / 2, h1):
        r = 0.005 if y < h1 else 0.008
        for s in (-1, 1):
            p.rod("chrom", (-w / 2, y, s * d / 2), (w / 2, y, s * d / 2), r, c, sides=6)
            p.rod("chrom", (s * w / 2, y, -d / 2), (s * w / 2, y, d / 2), r, c, sides=6)
    for i in range(14):
        x = -w / 2 + w * i / 13
        for s in (-1, 1):
            p.rod("chrom", (x, h0, s * d / 2), (x, h1, s * d / 2), 0.0028, c, sides=4, cap=False)
    for i in range(10):
        z = -d / 2 + d * i / 9
        for s in (-1, 1):
            p.rod("chrom", (s * w / 2, h0, z), (s * w / 2, h1, z), 0.0028, c, sides=4, cap=False)
    p.b("blech", 0, h0 - 0.004, 0, w, 0.004, d, "#9aa0a4", n=0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.rod("chrom", (sx * w / 2, 0.02, sz * d / 2), (sx * w / 2, h0, sz * d / 2), 0.009, c, sides=8)
            p.lathe("gummi", [(0.014, 0), (0.014, 0.022), (0, 0.022)], "#222426", seg=8, center=(sx * w / 2, 0, sz * d / 2))
    rng = seed("korb voll")
    for lage in range(3):
        for i in range(6):
            for j in range(3):
                k = [0, 1, 13, 7, 9, 8][int(rng.integers(0, 6))]
                x = -w / 2 + 0.09 + i * 0.148 + float(rng.uniform(-0.02, 0.02))
                z = -d / 2 + 0.12 + j * 0.19 + float(rng.uniform(-0.02, 0.02))
                p.place((x, h0 + 0.03 + lage * 0.075 + float(rng.uniform(0, 0.02)), z), rot(float(rng.uniform(0, 360)), -90 + float(rng.uniform(-22, 22)), 0) @ rot(0, 0, float(rng.uniform(-14, 14))))
                vor = {m: len(v) for m, v in p.parts.items()}
                if lage == 2:
                    pflege(p, k, 0, 0, True)
                elif i in (0, 5) or j in (0, 2):
                    pflege(p, k, 0, 0, False)
                neu = [(m, q) for m, v in p.parts.items() for q in range(vor.get(m, 0), len(v))]
                if neu:                                                             # nichts ragt durch das Gitter
                    alle = np.concatenate([p.parts[m][q][0] for m, q in neu])
                    innen = np.array((w / 2 - 0.006, 9.0, d / 2 - 0.006))
                    v = np.maximum(0, -innen - alle.min(axis=0)) - np.maximum(0, alle.max(axis=0) - innen)
                    for m, q in neu:
                        p.parts[m][q] = (p.parts[m][q][0] + v,) + tuple(p.parts[m][q][1:])
    p.place()
    p.b("papier", 0, h0 + 0.02, d / 2 + 0.0055, 0.44, 0.17, 0.003, "#c8281e", n=0)
    p.label("schild_sale", (0, h0 + 0.105, d / 2 + 0.0082), (0.42, 0.117))
    p.solid((0, 0.4, 0), (w, 0.8, d))
    out.append(p)
    return out


ALL = [medreihen, pflegereihen, schubladenwand, kreuz, geraete, kopfschilder, drogerie]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
