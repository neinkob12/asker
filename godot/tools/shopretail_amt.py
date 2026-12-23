"""Optiker und Bank (Auftrag 64): Brillen, beleuchtete Brillenwand, Drehständer, Messgeräte; Schalter, Geldautomat, Tresor, Schließfächer."""
import math

import numpy as np
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

from shopretail_base import smooth
from shopretail_dock import Angedockt
from shopretail_kit import R, dreh, mix, rot, seed

STAHL = "#b9bec2"


# ------------------------------------------------------------------------------------------------ Brillen
def glasform(art):
    """Umriss eines Brillenglases (rechts), Mitte bei x = 0,033."""
    if art == 0:                                              # rund
        return Point(0, 0).buffer(0.0225, 3)
    if art == 1:                                              # eckig
        return box(-0.021, -0.012, 0.021, 0.014).buffer(0.005, 1)
    if art == 2:                                              # Panto
        return Polygon([(-0.022, 0.016), (0.022, 0.016), (0.022, 0.0), (0.013, -0.020), (-0.012, -0.020), (-0.021, -0.004)]).buffer(0.003, 1)
    if art == 3:                                              # Tropfen
        return Polygon([(-0.024, 0.016), (0.023, 0.017), (0.026, 0.002), (0.014, -0.021), (-0.004, -0.020), (-0.022, -0.002)]).buffer(0.004, 1)
    return Polygon([(-0.022, 0.006), (0.020, 0.018), (0.027, 0.020), (0.020, -0.012), (-0.014, -0.015)]).buffer(0.004, 1)    # Schmetterling


def brille(p, art, farbe, sonne=False, metall=False, at=(0, 0, 0), turn=None):
    """Brille mit Bügeln nach hinten (-z), Unterkante der Gläser bei y = 0. Etwa 14 cm breit, 200 Dreiecke."""
    import shapely.affinity as aff
    p.place(at, turn)
    g = glasform(art)
    r = aff.translate(g, 0.034, 0.024)
    l = aff.scale(r, -1, 1, origin=(0, 0))
    dick = 0.0018 if metall else 0.0038
    steg = box(-0.015, 0.0275 if metall else 0.026, 0.015, 0.0295 if metall else 0.032)
    ring = unary_union([r.buffer(dick, 1), l.buffer(dick, 1), steg]).difference(unary_union([r, l]))
    if ring.geom_type != "Polygon":
        ring = max(ring.geoms, key=lambda q: q.area)
    mat = "messing" if metall and farbe.startswith("#c") else ("stahl" if metall else "plastik")
    p.plate(mat, ring.simplify(0.0016), -0.0015, 0.0018 if metall else 0.0035, farbe, bevel=0.0)
    for s in (r, l):
        if sonne:
            p.sheet("feucht", s.simplify(0.0035), 0.0006, sonne)
        else:
            a = p.alpha
            p.alpha = 0.22
            p.sheet("glas", s.simplify(0.002), 0.0006, "#e4f2f6")
            p.alpha = a
    x1 = r.bounds[2] + dick
    for s in (-1, 1):
        w = 0.0016 if metall else 0.0032
        p.box(mat, (s * (x1 + 0.0005), 0.034, -0.050), (w, 0.0045 if not metall else 0.002, 0.102), farbe, bevel=0)
        p.box(mat, (s * (x1 - 0.001), 0.027, -0.115), (w, 0.017, 0.030), farbe, bevel=0)
    p.place()


FARBEN = ["#1c1c20", "#6a3d1f", "#c9a052", "#3a4a7a", "#8a2430", "#2f5a4c", "#b9bec2", "#c8b49a"]
TOENE = ["#20262a", "#4a3018", "#2a3a30", "#26324a"]


def eine(p, rng, at, turn=None, sonne=False):
    art = int(rng.integers(0, 5))
    metall = art in (0, 3) and rng.random() < 0.6
    farbe = ["#c9a052", "#b9bec2", "#3a3c40"][int(rng.integers(0, 3))] if metall else FARBEN[int(rng.choice([0, 0, 1, 1, 3, 4, 5, 7]))]
    brille(p, art, farbe, TOENE[int(rng.integers(0, 4))] if sonne else False, metall, at, turn)


def brillen():
    out = []
    for i in range(8):
        p = R("brille_%d" % i, ao=0.02, grime=0.0, worn=0.1)
        eine(p, seed("brille%d" % i), (0, 0, 0.05), None, i >= 5)
        out.append(p)
    for j in range(4):                                         # Brillenwand (1 m): beleuchtete Glasböden, je Boden fünf Brillen
        sonne = j >= 2
        p = R("brillenwand_%d" % j, ground=False, ao=0.06, worn=0.2, grime=0.0)
        rng = seed("wand%d" % j)
        p.tint = True
        p.b("matt", 0, 0.0, 0.012, 1.0, 2.05, 0.024, "#f4f4f4", n=0)
        p.tint = False
        for s in (-1, 1):
            p.b("alu", s * 0.488, 0.0, 0.034, 0.024, 2.05, 0.022, "#c6cacd", bevel=0.003)
        for r in range(6):
            y = 0.13 + r * 0.315
            p.alpha = 0.42
            p.b("glas", 0, y, 0.115, 0.95, 0.008, 0.180, "#cfe6e4", n=0)
            p.alpha = 0.18
            p.b("alu", 0, y - 0.010, 0.032, 0.95, 0.026, 0.018, "#c6cacd", bevel=0.002)
            p.glow = 2.4
            p.b("licht", 0, y - 0.0125, 0.034, 0.93, 0.0025, 0.010, "#fff3dc", n=0)
            p.glow = 0.0
            for i in range(5):
                if rng.random() < 0.06:
                    continue
                x = -0.375 + i * 0.1875
                p.b("plastik", x, y + 0.008, 0.115, 0.026, 0.026, 0.050, "#f1f1ee", bevel=0)      # Nasenbock
                eine(p, rng, (x, y + 0.021, 0.152), rot(float(rng.uniform(-6, 6))), sonne)
        p.solid((0, 1.0, 0.1), (1.0, 2.05, 0.2))
        out.append(p)
    p = R("brillenstaender", worn=0.3, grime=0.0, ao=0.08)     # Drehsäule, vier Seiten
    rng = seed("saeule")
    p.lathe("blech", [(0.23, 0), (0.23, 0.018), (0.215, 0.026), (0.03, 0.030)], "#e8e8e6", seg=28)
    p.lathe("stahl", [(0.022, 0.03), (0.022, 0.42)], STAHL, seg=12)
    p.b("plastik", 0, 0.40, 0, 0.26, 1.185, 0.26, "#f1f1ee", bevel=0.012, n=2)
    p.lathe("blech", [(0, 1.58), (0.19, 1.58), (0.19, 1.60), (0, 1.605)], "#e8e8e6", seg=24)
    p.b("blech", 0, 1.60, 0, 0.30, 0.15, 0.02, "#24506a", bevel=0.004)
    for f in range(4):
        t = rot(f * 90)
        for r in range(5):
            y = 0.50 + r * 0.215
            c = t @ np.array((0, y, 0.150))
            p.place(tuple(c), t)
            p.b("plastik", 0, 0.018, -0.008, 0.022, 0.016, 0.060, "#d9dad8", bevel=0)
            p.place()
            eine(p, rng, tuple(t @ np.array((0, y + 0.004, 0.172))), t @ rot(0, -6))
    p.solid((0, 0.8, 0), (0.42, 1.6, 0.42))
    out.append(p)
    p = R("standspiegel", ao=0.05, worn=0.2, grime=0.0)        # runder Tischspiegel
    p.lathe("messing", [(0.085, 0), (0.085, 0.006), (0.012, 0.014), (0.008, 0.02), (0.008, 0.16)], "#c0985a", seg=24)
    p.place((0, 0.30, 0), rot(0, -8))
    ring = Point(0, 0).buffer(0.150, 12)
    p.plate("messing", ring, -0.008, 0.008, "#c0985a", bevel=0.003)
    spiegel(p, 0.142, 0.0085)
    p.place()
    out.append(p)
    p = R("wandspiegel", ground=False, ao=0.0, worn=0.2, grime=0.0)      # 0,55 x 0,8 m
    p.plate("alu", box(-0.275, -0.4, 0.275, 0.4).buffer(0.0), 0.002, 0.016, "#c6cacd", bevel=0.004)
    spiegelflaeche(p, 0.262, 0.387, 0.0186)
    out.append(p)
    return out


def spiegelflaeche(p, w, h, z, n=5):
    """Spiegel ohne echte Spiegelung: Verlauf von kühlem Dunkel nach hell, dazu zwei schräge Lichtstreifen."""
    for i in range(n):
        y0, y1 = -h + 2 * h * i / n, -h + 2 * h * (i + 1) / n
        c0, c1 = (np.array((0.36, 0.40, 0.43)) + np.array((0.36, 0.36, 0.35)) * (v / n) for v in (i, i + 1))
        p.add("chrom", [(-w, y0, z), (w, y0, z), (w, y1, z), (-w, y1, z)], [(0, 0, 1)] * 4, [(0, 1, 2), (0, 2, 3)], np.array([c0, c0, c1, c1]))
    for a, b in ((-0.62, 0.10), (-0.40, 0.18)):
        x0 = a * w
        p.flat4("chrom", [(x0, -h, z + 0.0004), (x0 + b * w, -h, z + 0.0004), (x0 + b * w + 0.75 * w, h, z + 0.0004), (x0 + 0.75 * w, h, z + 0.0004)], (0.80, 0.83, 0.85))


def spiegel(p, r, z):
    q = [(r * math.cos(a), r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
    pos = [(0, 0, z)] + [(x, y, z) for x, y in q]
    col = np.array([np.array((0.36, 0.40, 0.43)) + np.array((0.36, 0.36, 0.35)) * ((y / r + 1) / 2) for _, y, _ in pos])
    p.add("chrom", pos, [(0, 0, 1)] * 25, [(0, 1 + i, 1 + (i + 1) % 24) for i in range(24)], col)
    p.flat4("chrom", [(-0.55 * r, -0.6 * r, z + 0.0004), (-0.35 * r, -0.75 * r, z + 0.0004), (0.55 * r, 0.6 * r, z + 0.0004), (0.35 * r, 0.75 * r, z + 0.0004)], (0.80, 0.83, 0.85))


def optik():
    out = []
    p = R("sehtafel", ground=False, ao=0.0, worn=0.2, grime=0.0)          # Leuchtkasten mit Buchstaben
    p.b("alu", 0, -0.42, 0.030, 0.56, 0.84, 0.060, "#b9bec2", bevel=0.006)
    p.glow = 1.1
    p.label("sehtafel", (0, 0, 0.0606), (0.50, 0.78))
    p.glow = 0.0
    out.append(p)
    p = R("messgeraet", worn=0.25, grime=0.0, ao=0.12)                    # Tisch mit Augenmessgerät: Kinnstütze, Optik, Bildschirm
    p.b("lackholz", 0, 0.70, 0, 0.70, 0.030, 0.48, "#ecebe6", bevel=0.008, n=2)
    p.lathe("stahl", [(0.040, 0.05), (0.040, 0.40), (0.030, 0.41), (0.030, 0.70)], STAHL, seg=18)
    p.b("blech", 0, 0.0, 0, 0.50, 0.055, 0.40, "#d4d7d8", bevel=0.012, n=2)
    p.b("plastik", 0, 0.73, -0.02, 0.26, 0.055, 0.34, "#e9ebec", bevel=0.012, n=2)
    p.rbox("plastik", (0, 0.93, -0.03), (0.24, 0.26, 0.30), "#f0f1f1", bevel=0.045, n=3)
    p.b("plastik", 0, 0.785, -0.03, 0.10, 0.03, 0.10, "#3a4248", bevel=0.006)
    p.lathe("gummi", [(0.045, 0), (0.040, 0.030), (0.026, 0.034), (0.024, 0.024)], "#1f2326", at=(0, 0.95, 0.118), turn=rot(0, 90, 0), seg=18)
    p.lathe("feucht", [(0.0, 0.026), (0.024, 0.026)], "#3a5a88", at=(0, 0.95, 0.118), turn=rot(0, 90, 0), seg=14)
    p.place((0, 1.0, -0.19), rot(180, -12))
    p.b("plastik", 0, 0, 0, 0.21, 0.15, 0.014, "#24282b", bevel=0.004)
    p.glow = 0.9
    p.b("licht", 0, 0.012, 0.008, 0.185, 0.122, 0.001, "#16384a", n=0)
    p.sheet("licht", Point(0, 0.075).buffer(0.042, 8).difference(Point(0, 0.075).buffer(0.037, 8)), 0.0092, "#6fe0d0")
    p.sheet("licht", Point(0, 0.075).buffer(0.016, 6), 0.0092, "#b8d8e8")
    p.glow = 0.0
    p.place()
    for s in (-1, 1):                                                      # Gestell für Kinn und Stirn
        p.rod("stahl", (s * 0.12, 0.715, 0.20), (s * 0.12, 1.12, 0.20), 0.007, STAHL, sides=8)
    p.rbox("plastik", (0, 0.845, 0.20), (0.24, 0.018, 0.020), "#e9ebec", bevel=0.005)
    p.rbox("gummi", (0, 0.862, 0.205), (0.075, 0.020, 0.045), "#e6e2d8", bevel=0.008, n=2)
    p.tube("plastik", smooth([(-0.12, 1.12, 0.20), (-0.06, 1.13, 0.175), (0.06, 1.13, 0.175), (0.12, 1.12, 0.20)], 3), 0.012, "#e9ebec", sides=8)
    p.lathe("gummi", [(0.018, 0), (0.014, 0.012), (0.010, 0.05), (0.016, 0.062), (0.0, 0.070)], "#2a2e31", seg=12, center=(0.21, 0.73, 0.10))
    p.solid((0, 0.5, 0), (0.70, 1.0, 0.48))
    out.append(p)
    for i, c in enumerate(("#8a2430", "#24506a", "#2a2a2e", "#a8793e")):
        p = R("brillenetui_%d" % i, ao=0.02, worn=0.4, grime=0.0)
        p.rbox("leder", (0, 0.021, 0), (0.160, 0.042, 0.060), c, bevel=0.018, n=3)
        p.b("messing", 0, 0.0205, 0.0302, 0.014, 0.007, 0.002, "#c9a052", bevel=0.0005)
        p.b("matt", 0, 0.0215, 0, 0.150, 0.0008, 0.0606, mix(c, "#000000", 0.55), n=0)
        out.append(p)
    p = R("etuireihe", ground=False, ao=0.03, worn=0.3, grime=0.0)        # Regalreihe: Etuis, Sprühflaschen, Putztücher
    rng = seed("etui")
    x = -0.46
    for i in range(4):
        c = ("#8a2430", "#24506a", "#2a2a2e", "#a8793e")[i]
        for h in range(3 - i % 2):
            p.rbox("leder", (x + 0.085, 0.021 + h * 0.043, 0.09 + float(rng.uniform(-0.006, 0.006))), (0.160, 0.042, 0.060), c, bevel=0.016, n=1)
        x += 0.170
    for i in range(5):
        c = ("#3f8ab8", "#46a088")[i % 2]
        p.lathe("plastik", [(0.015, 0), (0.016, 0.002), (0.016, 0.070), (0.009, 0.078), (0.009, 0.100), (0, 0.101)], c, seg=8, center=(x + 0.018, 0, 0.10))
        p.lathe("papier", [(0.0163, 0.014), (0.0163, 0.056)], "#f2f0e8", seg=6, arc=(-70, 70), center=(x + 0.018, 0, 0.10))
        x += 0.036
    out.append(p)
    p = R("putztuecher", ground=False, ao=0.03, worn=0.3, grime=0.0)
    for i in range(6):
        c = ("#4a8ab0", "#d8a03c", "#6aa884", "#b85a6a", "#7a78a8", "#d8d4c8")[i]
        x = -0.385 + i * 0.154
        for h in range(4 - i % 3):
            p.rbox("stoff_fein", (x, 0.014 + h * 0.027, 0.07 + 0.004 * ((h * 7 + i) % 3)), (0.135, 0.026, 0.120), mix(c, "#ffffff", 0.05 * (h % 2)), bevel=0.008, n=1)
    out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Bank
def bank():
    out = []
    p = R("schalterscheibe", ground=False, ao=0.0, worn=0.35, grime=0.05)         # steht auf der Theke, 1,2 m
    p.alpha = 0.13
    p.box("glas", (0, 0.62, 0), (1.14, 1.00, 0.010), "#d4ebe6", bevel=0)
    p.alpha = 0.18
    for s in (-1, 1):
        p.b("alu", s * 0.585, 0, 0, 0.040, 1.16, 0.050, "#aeb4b8", bevel=0.004)
    p.b("alu", 0, 1.12, 0, 1.21, 0.045, 0.050, "#aeb4b8", bevel=0.004)
    p.b("alu", 0, 0.105, 0, 1.13, 0.022, 0.030, "#aeb4b8", bevel=0.003)
    p.lathe("stahl", [(0.070, 0.004), (0.075, 0.008), (0.075, 0.014), (0.0, 0.014)], STAHL, at=(0, 0.52, 0), turn=rot(0, 90, 0), seg=24)   # Sprechrosette
    for k in range(13):
        a, r = k * 2.4, 0.016 * math.sqrt(k)
        p.lathe("matt", [(0.0045, 0.0145), (0, 0.0146)], "#17191a", at=(r * math.cos(a), 0.52 + r * math.sin(a), 0), turn=rot(0, 90, 0), seg=6)
    p.b("stahl", 0, 0.001, 0.0, 0.34, 0.006, 0.26, STAHL, bevel=0.002)             # Durchreiche
    p.b("matt", 0, 0.0065, 0.0, 0.28, 0.0012, 0.20, "#54595d", n=0)
    p.b("plastik", 0, 1.165, 0.0, 0.34, 0.15, 0.040, "#1d2226", bevel=0.005)        # Nummernanzeige
    p.glow = 1.3
    p.label("nummer", (0, 1.24, 0.0206), (0.29, 0.115))
    p.glow = 0.0
    out.append(p)
    p = R("geldautomat", worn=0.45, grime=0.10, ao=0.14)
    p.b("blech", 0, 0, 0.20, 0.78, 0.86, 0.40, "#c8ccce", bevel=0.014, n=2)
    p.b("blech", 0, 0.86, 0.13, 0.78, 0.86, 0.26, "#c8ccce", bevel=0.014, n=2)
    p.tint = True
    p.b("blech", 0, 1.72, 0.17, 0.80, 0.24, 0.34, "#e6e6e6", bevel=0.014, n=2)
    p.b("blech", 0, 0.04, 0.402, 0.70, 0.62, 0.006, "#d8d8d8", bevel=0.003)
    p.tint = False
    p.b("plastik", 0, 1.085, 0.2575, 0.46, 0.32, 0.012, "#23282b", bevel=0.006)
    p.glow = 0.9
    p.label("atm", (0, 1.245, 0.2642), (0.38, 0.28))
    p.glow = 0.0
    for s in (-1, 1):
        for i in range(4):
            p.b("plastik", s * 0.215, 1.125 + i * 0.062, 0.262, 0.028, 0.022, 0.010, "#8f979b", bevel=0.003)
    p.place((0, 0.875, 0.30), rot(0, -78))                                          # schräge Bedienplatte
    p.b("stahl", 0, -0.09, 0.0, 0.70, 0.18, 0.012, STAHL, bevel=0.004)
    for r in range(4):
        for c in range(4):
            col = ["#e8eaeb", "#e8eaeb", "#e8eaeb", ("#c23a30", "#d8a32c", "#3f9a4c", "#8f979b")[r]][c]
            p.b("altblech", -0.13 + c * 0.036, 0.050 - r * 0.034, 0.010, 0.030, 0.026, 0.008, col, bevel=0.003)
    p.b("matt", 0.17, -0.03, 0.0068, 0.17, 0.018, 0.001, "#101213", n=0)
    p.place()
    p.b("plastik", 0.29, 1.12, 0.268, 0.10, 0.050, 0.020, "#2e7a4a", bevel=0.005)    # Kartenschlitz
    p.b("matt", 0.29, 1.142, 0.2785, 0.07, 0.006, 0.001, "#0c0d0e", n=0)
    p.glow = 1.6
    p.b("licht", 0.29, 1.180, 0.262, 0.08, 0.006, 0.006, "#6fe08a", bevel=0.001)
    p.glow = 0.0
    p.b("matt", -0.29, 1.15, 0.262, 0.08, 0.008, 0.002, "#0c0d0e", n=0)              # Beleg
    p.b("papier", -0.29, 1.10, 0.268, 0.055, 0.055, 0.0006, "#f2f0e8", n=0)
    p.marks["schirm"] = (0, 1.245, 0.27)
    p.solid((0, 0.98, 0.20), (0.80, 1.96, 0.42))
    out.append(p)
    p = R("tresortuer", ground=False, ao=0.10, worn=0.45, grime=0.08)                # Mitte bei y = 0, Durchmesser 1,7 m
    zz = rot(0, 90, 0)
    p.lathe("stahl", [(0.93, 0.0), (0.93, 0.05), (0.90, 0.07), (0.80, 0.07), (0.765, 0.03)], "#9ba1a6", turn=zz, seg=48)
    p.lathe("stahl", [(0.77, 0.02), (0.77, 0.13), (0.74, 0.16), (0.66, 0.16), (0.64, 0.145), (0.40, 0.145), (0.38, 0.165), (0.0, 0.165)], STAHL, turn=zz, seg=48)
    for k in range(24):
        a = k * math.pi / 12
        p.lathe("stahl", [(0.018, 0.070), (0.018, 0.080), (0.010, 0.086), (0, 0.086)], "#d2d6d9", at=(0.855 * math.cos(a), 0.855 * math.sin(a), 0), turn=zz, seg=8)
    for k in range(10):
        a = k * math.pi / 5 + 0.16
        c, s = math.cos(a), math.sin(a)
        p.rod("chrom", (0.43 * c, 0.43 * s, 0.170), (0.70 * c, 0.70 * s, 0.170), 0.026, "#c9ced2", sides=12)
        p.box("stahl", (0.50 * c, 0.50 * s, 0.165), (0.09, 0.09, 0.05), "#8f959a", bevel=0.006, turn=rot(0, 0, math.degrees(a)))
    p.lathe("messing", [(0.13, 0.165), (0.13, 0.180), (0.10, 0.195), (0.05, 0.200), (0.045, 0.26), (0.0, 0.265)], "#b8924a", turn=zz, seg=28)
    for k in range(5):                                                              # Speichenrad
        a = k * math.tau / 5 + 0.3
        c, s = math.cos(a), math.sin(a)
        p.rod("chrom", (0.03 * c, 0.03 * s, 0.245), (0.30 * c, 0.30 * s, 0.245), 0.013, "#c9ced2", sides=10)
        p.lathe("messing", [(0, -0.026), (0.020, -0.018), (0.024, 0), (0.020, 0.018), (0, 0.026)], "#b8924a", at=(0.315 * c, 0.315 * s, 0.245), turn=zz, seg=12)
    ring = [(0.215 * math.cos(a), 0.215 * math.sin(a), 0.245) for a in np.linspace(0, math.tau, 33)]
    p.tube("chrom", ring, 0.010, "#c9ced2", sides=8)
    p.lathe("stahl", [(0.055, 0.165), (0.055, 0.19), (0.046, 0.21), (0, 0.212)], "#33383c", at=(0, -0.27, 0), turn=zz, seg=24)
    for y in (-0.42, 0.42):                                                         # Bänder
        p.box("stahl", (-0.88, y, 0.09), (0.26, 0.16, 0.10), "#8f959a", bevel=0.012, n=2)
        p.rod("chrom", (-1.0, y - 0.12, 0.10), (-1.0, y + 0.12, 0.10), 0.045, "#c9ced2", sides=16)
    out.append(p)
    p = R("schliessfaecher", ground=False, ao=0.05, worn=0.5, grime=0.06)            # 1 m breit, 2,1 m hoch
    p.b("altblech", 0, 0, 0.02, 1.0, 2.10, 0.04, "#7c868c", n=0)
    rng = seed("faecher")
    y = 0.04
    for hh, cols in ((0.30, 2), (0.30, 2), (0.20, 3), (0.20, 3), (0.13, 4), (0.13, 4), (0.13, 4), (0.20, 3), (0.20, 3), (0.24, 2)):
        wz = 0.98 / cols
        for c in range(cols):
            x = -0.49 + wz * (c + 0.5)
            p.b("altblech", x, y + 0.004, 0.047, wz - 0.010, hh - 0.010, 0.016, mix("#aab3b8", "#8c969c", float(rng.random())), bevel=0.004)
            p.b("messing", x, y + hh - 0.040, 0.0555, 0.050, 0.018, 0.002, "#c0985a", bevel=0.0005)
            for s in (-1, 1):
                p.lathe("messing", [(0.009, 0), (0, 0.004)], "#c0985a", at=(x + s * 0.022, y + hh * 0.42, 0.055), turn=rot(0, 90, 0), seg=6)
                p.b("matt", x + s * 0.022, y + hh * 0.42 - 0.004, 0.0602, 0.0018, 0.008, 0.0004, "#1a1a1a", n=0)
        y += hh
    p.solid((0, 1.05, 0.03), (1.0, 2.1, 0.06))
    out.append(p)
    p = R("stehpult", worn=0.55, grime=0.08, ao=0.12)                                # Pult mit Formularen und Kugelschreiber an der Kette
    w, d = 0.95, 0.46
    p.b("nussbaum", 0, 0, 0, w - 0.10, 0.06, d - 0.10, "#3c2a1e", bevel=0.003)
    for s in (-1, 1):
        p.b("nussbaum", s * (w / 2 - 0.02), 0.0, 0, 0.040, 1.02, d - 0.04, "#7a5236", bevel=0.005)
    p.b("nussbaum", 0, 0.62, -d / 2 + 0.04, w - 0.08, 0.40, 0.022, "#7a5236", bevel=0.002)
    p.b("nussbaum", 0, 0.62, 0, w - 0.08, 0.022, d - 0.08, "#7a5236", bevel=0.003)
    p.place((0, 1.03, 0.0), rot(0, 7))
    p.b("nussbaum", 0, 0, 0, w, 0.030, d, "#7a5236", bevel=0.008, n=2)
    p.b("leder", 0, 0.030, 0.03, w - 0.16, 0.002, d - 0.16, "#2f4a40", bevel=0.0005)
    for i in range(4):
        x = -0.27 + i * 0.18
        p.b("nussbaum", x + 0.09, 0.03, -d / 2 + 0.055, 0.008, 0.075, 0.09, "#6a4630", n=0)
        c = ("#e6a08a", "#f3efe2", "#b8d0b0", "#e8d890")[i]
        p.b("papier", x, 0.03, -d / 2 + 0.055, 0.150, 0.040 + 0.006 * i, 0.080, c, n=0)
        p.b("matt", x, 0.045, -d / 2 + 0.0956, 0.10, 0.004, 0.0004, "#5a5a5a", n=0)
    p.b("papier", 0.14, 0.0325, 0.08, 0.148, 0.001, 0.105, "#e6a08a", n=0)
    for i in range(4):
        p.b("matt", 0.14, 0.0336, 0.045 + i * 0.020, 0.12, 0.0002, 0.0022, "#9a4a3a", n=0)
    p.rod("plastik", (-0.18, 0.037, 0.03), (-0.06, 0.037, 0.09), 0.0045, "#1d2a4a", sides=8)
    p.tube("chrom", smooth([(-0.18, 0.037, 0.03), (-0.26, 0.034, 0.05), (-0.31, 0.034, -0.02), (-0.36, 0.036, -0.06)], 4), 0.0018, "#c9ced2", sides=5)
    p.lathe("messing", [(0.016, 0.03), (0.016, 0.036), (0, 0.040)], "#c0985a", seg=12, center=(-0.36, 0, -0.06))
    p.place()
    p.solid((0, 0.52, 0), (w, 1.05, d))
    out.append(p)
    p = R("ticketsaeule", worn=0.4, grime=0.05)
    p.lathe("blech", [(0.17, 0), (0.17, 0.012), (0.155, 0.020), (0.06, 0.022)], "#c8ccce", seg=28)
    p.b("alu", 0, 0.02, 0, 0.11, 0.90, 0.08, "#b9bec2", bevel=0.012, n=2)
    p.place((0, 0.90, 0.02), rot(0, -28))
    p.rbox("plastik", (0, 0.13, 0), (0.24, 0.30, 0.10), "#e4e7e8", bevel=0.020, n=3)
    p.glow = 0.9
    p.label("nummer", (0, 0.19, 0.0505), (0.17, 0.085))
    p.glow = 0.4
    p.lathe("plastik", [(0.040, 0), (0.040, 0.006), (0.034, 0.010), (0, 0.011)], "#2e9a52", at=(0, 0.09, 0.0425), turn=rot(0, 90, 0), seg=20)
    p.glow = 0.0
    p.b("matt", 0, 0.018, 0.0502, 0.09, 0.006, 0.001, "#0c0d0e", n=0)
    p.b("papier", 0, -0.012, 0.055, 0.058, 0.036, 0.0006, "#f2f0e8", n=0)
    p.place()
    p.solid((0, 0.6, 0), (0.30, 1.2, 0.30))
    out.append(p)
    p = R("absperrung", worn=0.2, ao=0.1, ground=False, grime=0.02)                                            # zwei Pfosten mit Gurt, 1,5 m
    for s in (-1, 1):
        x = s * 0.75
        p.lathe("chrom", [(0.17, 0), (0.17, 0.010), (0.14, 0.024), (0.034, 0.034)], STAHL, seg=28, center=(x, 0, 0))
        p.lathe("chrom", [(0.030, 0.03), (0.030, 0.88), (0.036, 0.885), (0.036, 0.95), (0.028, 0.96), (0, 0.962)], STAHL, seg=18, center=(x, 0, 0))
    pts = [(-0.715 + 1.43 * t, 0.918 - 0.035 * math.sin(math.pi * t)) for t in np.linspace(0, 1, 9)]
    p.tint = True
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for z, o in ((0.002, 1), (-0.002, -1)):
            q = [(x0, y0 - 0.024, z), (x1, y1 - 0.024, z), (x1, y1 + 0.024, z), (x0, y0 + 0.024, z)]
            p.flat4("stoff_fein", q if o > 0 else q[::-1], "#e8e8e8")
    p.tint = False
    p.solid((0, 0.47, 0), (1.55, 0.95, 0.08))
    out.append(p)
    p = R("geldzaehler", worn=0.35, ao=0.08, grime=0.04)
    p.b("plastik", 0, 0, 0, 0.27, 0.14, 0.24, "#d6dadb", bevel=0.020, n=3)
    p.b("plastik", 0, 0.12, -0.05, 0.25, 0.10, 0.12, "#4a5358", bevel=0.014, n=2)
    p.glow = 0.8
    p.label("rechner", (0, 0.175, 0.0105), (0.10, 0.035))
    p.glow = 0.0
    for k in range(14):
        p.b("papier", -0.01 + (k % 3) * 0.001, 0.141 + k * 0.0016, 0.055, 0.150, 0.0014, 0.075, ("#c8d4a8", "#d8b48a", "#a8c0d0")[k % 3], n=0)
    out.append(p)
    return out


ALL = [brillen, optik, bank]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
