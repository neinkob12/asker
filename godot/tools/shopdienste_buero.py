"""Beratung, Reisen, Post, Hotel, Kino, Foto (Auftrag 67). Rückseite der Wand- und Standmöbel bei z = 0, Vorderseite nach +z; Tische um ihre Mitte."""
import math

from shopdienste_base import BUNT, CHROM, EICHE, MESSING, NUSS, SCHWARZ, STAHL, WEISS, beine, glanz, glas, lage, mix, rahmen, ring, rot, seed, wand
from shopretail_base import polster, smooth
from shopretail_kit import R


def rolle(p, x, z, y=0.0, r=0.03):
    p.lathe("gummi", [(0, -0.012), (r, -0.012), (r, 0.012), (0, 0.012)], SCHWARZ, seg=10, axis="x", center=(x, y + r, z))


def bildschirm(p, at, k, dreh=0.0):
    alt = lage(p, at, rot(dreh))
    p.b("plastik", 0, 0, 0, 0.24, 0.012, 0.18, "#26282c", bevel=0.005)
    p.b("plastik", 0, 0.01, -0.03, 0.05, 0.14, 0.03, "#26282c", bevel=0.004)
    p.b("plastik", 0, 0.11, 0.0, 0.54, 0.33, 0.035, "#1c1e22", bevel=0.006)
    p.glow = 0.7
    p.label("schirm%d" % k, (0, 0.28, 0.0182), (0.50, 0.285))
    p.glow = 0.0
    p.place(*alt)


def tastatur(p, x, y, z):
    p.b("plastik", x, y, z, 0.40, 0.018, 0.13, "#2a2c30", bevel=0.004)
    for r in range(4):
        p.b("plastik", x, y + 0.0175, z - 0.045 + r * 0.03, 0.37, 0.006, 0.022, "#3c3f45", bevel=0.002)
    p.b("plastik", x + 0.27, y, z + 0.01, 0.055, 0.026, 0.09, "#2a2c30", bevel=0.012, n=2)


def beratung():
    out = []
    for i in range(3):                                                          # Kunden sitzen bei +z, Berater bei −z
        p = R("beratungstisch_%d" % i, worn=0.4, grime=0.05)
        w = 1.4
        p.tint = True
        if i == 0:
            p.b("eiche", 0, 0.715, 0, w, 0.03, 0.72, EICHE, bevel=0.005)
        elif i == 1:
            p.b("lackholz", 0, 0.715, 0, w, 0.03, 0.72, "#e9e6de", bevel=0.005)
        else:
            p.b("nussbaum", 0, 0.715, 0, w, 0.032, 0.72, NUSS, bevel=0.012, n=2)
        p.tint = False
        if i == 2:
            for s in (-1, 1):
                p.b("nussbaum", s * 0.50, 0, 0, 0.34, 0.72, 0.62, "#4a3020", bevel=0.005)
                for k in range(3):
                    p.b("nussbaum", s * 0.50, 0.06 + k * 0.215, -0.313, 0.30, 0.20, 0.012, "#5e4029", bevel=0.004)
                    p.b("messing", s * 0.50, 0.17 + k * 0.215, -0.322, 0.09, 0.012, 0.012, MESSING, bevel=0.003)
            p.b("nussbaum", 0, 0.20, 0.25, 0.68, 0.52, 0.02, "#5e4029", bevel=0.003)
        else:
            for s in (-1, 1):
                p.b("stahl", s * 0.62, 0, 0, 0.05, 0.03, 0.62, STAHL if i else SCHWARZ, bevel=0.004)
                p.b("stahl", s * 0.62, 0.02, 0, 0.05, 0.70, 0.05, STAHL if i else SCHWARZ, bevel=0.004)
            p.b("stahl", 0, 0.60, 0, 1.22, 0.05, 0.04, STAHL if i else SCHWARZ, bevel=0.004)
            p.b("blech", 0, 0.34, 0.12, 1.16, 0.34, 0.012, "#d4d6d4" if i else "#c8bda8", bevel=0.003)
            p.b("stahl", 0, 0.615, 0.07, 0.06, 0.03, 0.15, STAHL if i else SCHWARZ, bevel=0)
        bildschirm(p, (-0.36, 0.745, -0.05), i, 148)
        tastatur(p, -0.28, 0.745, -0.24)
        for k in range(3):                                                      # Unterlagen und Kataloge
            p.box("papier", (0.24 + 0.012 * k, 0.7465 + 0.0028 * k, 0.10), (0.21, 0.003, 0.297), "#f6f3ea", n=0, turn=rot(6 * k - 5))
        p.tube("plastik", [(0.18, 0.757, 0.10), (0.27, 0.757, 0.18)], 0.004, "#1f4a8a", sides=6)
        p.lathe("plastik", [(0.036, 0), (0.038, 0.09), (0.034, 0.09), (0.032, 0.01), (0, 0.01)], "#2a2c30", seg=14, center=(0.58, 0.745, -0.18))
        for k in range(5):
            a = k * 1.3
            p.tube("plastik", [(0.58 + 0.010 * math.sin(a), 0.753, -0.18 + 0.01 * math.cos(a)), (0.58 + 0.03 * math.sin(a), 0.745 + 0.15, -0.18 + 0.03 * math.cos(a))], 0.0035, BUNT[k], sides=5)
        for k in range(3):
            p.b("plastik", 0.50, 0.745 + k * 0.045, -0.02 - 0.0, 0.25, 0.012, 0.30, "#3a3e44", bevel=0.003)
            p.b("papier", 0.50, 0.755 + k * 0.045, -0.02, 0.215, 0.028 if k < 2 else 0.015, 0.27, "#f2eee4", n=0)
        p.solid((0, 0.375, 0), (w, 0.75, 0.72))
        out.append(p)
    p = R("buerostuhl", worn=0.5, grime=0.08)                                    # Sitz schaut nach +z
    for k in range(5):
        a = math.radians(k * 72)
        s, c = math.sin(a), math.cos(a)
        p.tube("plastik", [(0, 0.10, 0), (s * 0.29, 0.065, c * 0.29)], [0.024, 0.014], SCHWARZ, sides=6)
        rolle(p, s * 0.285, c * 0.285, 0, 0.028)
    p.lathe("chrom", [(0.026, 0.08), (0.026, 0.26), (0.017, 0.27), (0.017, 0.42), (0, 0.42)], CHROM, seg=12)
    p.tint = True
    polster(p, (0, 0.46, 0.02), (0.48, 0.08, 0.46), "#33455a", mat="stoff", dent=0.012, r=0.03)
    polster(p, (0, 0.80, -0.21), (0.44, 0.07, 0.50), "#33455a", mat="stoff", dent=0.010, r=0.03, turn=rot(0, 82))
    p.tint = False
    p.tube("plastik", smooth([(0, 0.42, -0.10), (0, 0.45, -0.24), (0, 0.66, -0.232)], 3), 0.02, SCHWARZ, sides=6)
    for s in (-1, 1):
        p.tube("plastik", smooth([(s * 0.20, 0.44, 0.0), (s * 0.29, 0.46, 0.0), (s * 0.29, 0.64, 0.0)], 3), 0.014, SCHWARZ, sides=6)
        p.b("plastik", s * 0.29, 0.63, 0.02, 0.06, 0.025, 0.26, SCHWARZ, bevel=0.010)
    p.solid((0, 0.5, -0.03), (0.56, 1.0, 0.56))
    out.append(p)
    for i in range(2):                                                           # Ordner, 0,9 m, für Regale
        p = wand("ordnerreihe_%d" % i)
        r = seed("ordner%d" % i)
        x, k = -0.455, 0
        while x < 0.40:
            w = 0.075 if r.random() < 0.7 else 0.05
            c = ["#2a2c32", "#33527a", "#7a2a2a", "#3a6a4a", "#c8c2b4", "#c8902e"][int(r.integers(0, 6))] if i else ["#2a2c32", "#e8e4da", "#8a9298"][k % 3]
            lehnt = rot(0, 0, -7) if r.random() < 0.10 and x < 0.3 else None
            p.box("karton", (x + w / 2, 0.158, 0), (w - 0.002, 0.316, 0.28), c, bevel=0.003, turn=None)
            p.b("papier", x + w / 2, 0.10, 0.1402, w - 0.02, 0.15, 0.001, "#f4f0e4", n=0)
            p.lathe("chrom", [(0.006, 0), (0.012, 0), (0.012, 0.003), (0.006, 0.003)], CHROM, seg=8, axis="z", center=(x + w / 2, 0.06, 0.139))
            x += w + 0.001
            k += 1
        out.append(p)
    p = R("aktenschrank", worn=0.4, grime=0.05)                                  # 0,8 × 1,32 × 0,42
    p.tint = True
    p.b("blech", 0, 0, 0.21, 0.80, 1.32, 0.42, "#c9ccc8", bevel=0.004)
    p.tint = False
    for k in range(4):
        p.b("blech", 0, 0.05 + k * 0.315, 0.424, 0.76, 0.30, 0.012, "#b9bdb9", bevel=0.004)
        p.b("stahl", 0, 0.24 + k * 0.315, 0.436, 0.16, 0.014, 0.018, STAHL, bevel=0.004)
        p.b("papier", 0, 0.28 + k * 0.315, 0.4305, 0.09, 0.03, 0.001, "#f4f0e4", n=0)
    p.solid((0, 0.66, 0.21), (0.8, 1.32, 0.42))
    out.append(p)
    return out


def reise():
    out = []
    for i in range(8):
        p = wand("reiseplakat_%d" % i)
        if i % 2:
            rahmen(p, 0.62, 0.87, t=0.02, d=0.02, color=["#22242a", "#b08a5a", "#ece9e2", "#22242a"][i // 2], mat="lack", cell="reise%d" % i, bevel=0.003)
        else:
            p.box("papier", (0, 0, 0.002), (0.60, 0.857, 0.004), "#f4f0e4", n=0)
            p.label("reise%d" % i, (0, 0, 0.0046), (0.594, 0.849))
            for sx in (-1, 1):
                for sy in (-1, 1):
                    p.b("papier", sx * 0.285, sy * 0.415 - 0.012, 0.0045, 0.05, 0.024, 0.0012, "#e8e2c8", n=0)
        out.append(p)
    p = wand("weltkarte")
    rahmen(p, 1.7, 0.93, t=0.03, d=0.025, color=NUSS, cell="weltkarte")
    for x, y, c in ((-0.35, 0.2, "#c22a2a"), (0.05, 0.26, "#2a5ac0"), (0.1, -0.05, "#e8c22a"), (0.45, 0.12, "#c22a2a"), (0.6, -0.2, "#2a9a4a"), (-0.38, -0.12, "#2a5ac0")):
        p.lathe("plastik", [(0.0, 0.008), (0.0015, 0.010), (0.002, 0.022), (0.007, 0.026), (0.006, 0.034), (0, 0.036)], c, seg=8, axis="z", center=(x, y, 0))
    out.append(p)
    p = R("katalogwand", worn=0.4, grime=0.05)                                   # 1,0 × 1,95 × 0,34, sechs schräge Reihen Kataloge
    p.tint = True
    for s in (-1, 1):
        p.b("lackholz", s * 0.488, 0, 0.17, 0.024, 1.95, 0.34, "#e6e2d8", bevel=0.004)
    p.b("lackholz", 0, 0.0, 0.01, 0.96, 1.93, 0.02, "#d8d3c6", n=0)
    p.b("lackholz", 0, 0, 0.17, 0.96, 0.10, 0.32, "#d8d3c6", bevel=0.003)
    p.b("lackholz", 0, 1.92, 0.17, 1.0, 0.03, 0.35, "#e6e2d8", bevel=0.005)
    p.tint = False
    for r in range(6):
        y = 0.10 + r * 0.30
        z = 0.27 - r * 0.022
        p.box("lackholz", (0, y + 0.16, z - 0.115), (0.96, 0.33, 0.010), "#cfc9ba", n=0, turn=rot(0, -18))
        p.b("lackholz", 0, y, z - 0.06, 0.96, 0.014, 0.14, "#cfc9ba", n=0)
        p.tube("chrom", [(-0.48, y + 0.055, z), (0.48, y + 0.055, z)], 0.004, CHROM, sides=5)
        for q in range(4):
            x = -0.345 + q * 0.23
            alt = lage(p, (x, y + 0.012, z - 0.030), rot(0, -18))
            p.b("papier", 0, 0, 0, 0.195, 0.272, 0.018, "#efeade", n=0)
            p.label("katalog%d" % ((q + r * 3) % 10), (0, 0.136, 0.0096), (0.193, 0.270))
            p.place(*alt)
    p.solid((0, 0.975, 0.17), (1.0, 1.95, 0.34))
    out.append(p)
    p = wand("flugzeugmodell")                                                   # auf Ständer, 0,42 lang
    p.lathe("chrom", [(0.06, 0), (0.06, 0.008), (0.01, 0.014), (0.005, 0.02), (0.005, 0.15), (0, 0.15)], CHROM, seg=16)
    alt = lage(p, (0, 0.17, 0), rot(35, -8))
    p.lathe("lack", [(0, -0.20), (0.010, -0.19), (0.026, -0.12), (0.028, 0.10), (0.024, 0.15), (0.012, 0.185), (0, 0.192)], "#f2f1ec", seg=14, axis="z", crease=80)
    from shapely.geometry import Polygon
    for turn, pts in ((rot(0, -90), [(-0.02, 0.05), (0.02, 0.05), (0.22, -0.07), (0.22, -0.095), (0.0, -0.045), (-0.22, -0.095), (-0.22, -0.07)]), (rot(0, -90), [(0, -0.13), (0.075, -0.175), (0.075, -0.19), (0, -0.175), (-0.075, -0.19), (-0.075, -0.175)])):
        a2 = lage(p, (0, 0, 0), turn)
        p.plate("lack", Polygon([(x, -y) for x, y in pts]), -0.004, 0.004, "#d8dcdf")
        p.place(*a2)
    p.box("lack", (0, 0.055, -0.170), (0.005, 0.085, 0.05), "#c8462e", bevel=0, turn=rot(0, 20))
    for s in (-1, 1):
        p.lathe("alu", [(0, -0.03), (0.012, -0.03), (0.013, 0.02), (0.0, 0.024)], "#9aa0a6", seg=10, axis="z", center=(s * 0.085, -0.013, 0.0))
    p.place(*alt)
    out.append(p)
    for i, (w, h, t, c) in enumerate(((0.42, 0.62, 0.26, "#c23a2e"), (0.36, 0.50, 0.22, "#2f6a7a"), (0.56, 0.38, 0.18, "#7a5030"))):
        p = R("koffer_%d" % i, worn=0.6, grime=0.08)
        y0 = 0.035 if i < 2 else 0
        p.tint = True
        p.box("plastik" if i < 2 else "altleder", (0, y0 + h / 2, 0), (w, h, t), c, bevel=0.035 if i < 2 else 0.02, n=2)
        p.tint = False
        if i < 2:
            for k in range(5):
                for s in (-1, 1):
                    p.b("plastik", -w * 0.36 + k * w * 0.18, y0 + 0.05, s * t / 2, 0.014, h - 0.1, 0.008, mix(c, "#000000", 0.15), bevel=0.003)
            for sx in (-1, 1):
                for sz in (-1, 1):
                    rolle(p, sx * (w / 2 - 0.05), sz * (t / 2 - 0.05), 0, 0.022)
                p.tube("alu", [(sx * 0.09, y0 + h - 0.02, -t * 0.32), (sx * 0.09, y0 + h + 0.30, -t * 0.32)], 0.007, STAHL, sides=6)
            p.b("plastik", 0, y0 + h + 0.285, -t * 0.32, 0.22, 0.03, 0.03, SCHWARZ, bevel=0.010)
        else:
            for s in (-1, 1):
                p.b("leder", s * 0.17, y0 - 0.0, 0, 0.035, h + 0.004, t + 0.006, "#4a2c18", bevel=0.004)
                p.b("messing", s * 0.17, h * 0.62, t / 2 + 0.004, 0.045, 0.035, 0.006, MESSING, bevel=0.002)
            p.tube("leder", smooth([(-0.08, h - 0.004, 0), (-0.06, h + 0.035, 0), (0.06, h + 0.035, 0), (0.08, h - 0.004, 0)], 3), 0.010, "#4a2c18", sides=6)
        p.solid((0, h / 2, 0), (w, h, t))
        out.append(p)
    return out


def paket(p, x, y, z, w, h, d, k, dreh=0.0, zettel=True):
    alt = lage(p, (x, y, z), rot(dreh))
    c = ["#b98e5e", "#c79a68", "#a87f52", "#e8e4da"][k % 4]
    p.b("karton", 0, 0, 0, w, h, d, c, bevel=0.004)
    p.b("papier", 0, 0.0005, 0, 0.05, h, d + 0.001, "#d8c09a" if k % 3 else "#c23a2e", n=0)
    if zettel:
        s = min(w * 0.42, h * 0.8 * 1.45, 0.15)
        p.label("paket%d" % (k % 3), (-w * 0.22, h * 0.52, d / 2 + 0.0009), (s, s / 1.45))
    p.place(*alt)


def post():
    out = []
    p = R("paketregal", worn=0.6, grime=0.08)                                    # 1,1 × 2,05 × 0,5, fünf Böden voller Pakete
    for sx in (-1, 1):
        for z in (0.02, 0.48):
            p.b("blech", sx * 0.53, 0, z, 0.04, 2.05, 0.04, "#5a6a74", bevel=0.003)
    r = seed("paketregal")
    for i in range(5):
        y = 0.08 + i * 0.42
        p.b("blech", 0, y, 0.25, 1.09, 0.025, 0.49, "#8a979e", bevel=0.003)
        x = -0.50
        while x < 0.42 and i < 5:
            w = min(float(r.uniform(0.16, 0.36)), 0.50 - x)
            h, d = float(r.uniform(0.10, 0.30 if i < 4 else 0.22)), float(r.uniform(0.28, 0.42))
            k = int(r.integers(0, 12))
            paket(p, x + w / 2, y + 0.025, 0.47 - d / 2, w - 0.012, h, d, k, float(r.uniform(-2, 2)))
            if h < 0.17 and w > 0.18:
                h2 = float(r.uniform(0.07, 0.13))
                paket(p, x + w / 2, y + 0.025 + h, 0.44 - d * 0.4, w * 0.8, h2, d * 0.75, k + 1, float(r.uniform(-7, 7)))
            x += w
    p.solid((0, 1.02, 0.25), (1.1, 2.05, 0.5))
    out.append(p)
    for i in range(2):
        p = R("paketstapel_%d" % i, worn=0.4, grime=0.05)
        for k, (x, y, z, w, h, d, t) in enumerate([[(0, 0, 0, 0.55, 0.36, 0.42, 4), (-0.06, 0.36, 0, 0.42, 0.28, 0.36, -6), (0.02, 0.64, 0.01, 0.30, 0.18, 0.26, 12)], [(0, 0, 0, 0.42, 0.52, 0.40, -3), (0.03, 0.52, 0, 0.36, 0.16, 0.34, 8)]][i]):
            paket(p, x, y, z, w, h, d, k + i, t)
        p.solid((0, 0.4 if i == 0 else 0.34, 0), (0.56, 0.8 if i == 0 else 0.68, 0.44))
        out.append(p)
    p = wand("postfaecher", ao=0.2)                                               # Briefe in Fächern, 1,0 × 0,9 × 0,26, Unterkante 0
    p.tint = True
    p.b("eiche", 0, 0, 0.006, 1.0, 0.9, 0.012, "#a8834e", n=0)
    for k in range(6):
        p.b("eiche", -0.49 + k * 0.196, 0, 0.13, 0.016, 0.9, 0.26, "#b08a5a", bevel=0.002)
    for k in range(6):
        p.b("eiche", 0, k * 0.177, 0.13, 0.996, 0.014, 0.26, "#b08a5a", bevel=0.002)
    p.tint = False
    r = seed("fach")
    for a in range(5):
        for b in range(5):
            n = int(r.integers(1, 5))
            for q in range(n):
                p.box("papier", (-0.39 + a * 0.196 + float(r.uniform(-0.01, 0.01)), 0.0165 + b * 0.177 + 0.007 * q, 0.135 + float(r.uniform(-0.01, 0.015))), (0.155, 0.0085, 0.22), ["#f2ede0", "#e6d6b0", "#d8e2ea", "#c79a68"][int(r.integers(0, 4))], n=0)
    out.append(p)
    p = wand("postwaage")
    p.b("plastik", 0, 0, 0, 0.32, 0.05, 0.30, "#d4d6d4", bevel=0.010)
    p.b("stahl", 0, 0.05, -0.01, 0.30, 0.010, 0.26, "#b8bcc0", bevel=0.004)
    paket(p, 0.01, 0.06, -0.02, 0.20, 0.11, 0.16, 1, 8)
    p.box("plastik", (0, 0.028, 0.152), (0.12, 0.035, 0.006), "#1a2a20", bevel=0.001)
    out.append(p)
    return out


def hotel():
    out = []
    p = wand("schluesselfaecher", ao=0.2, worn=0.5)                               # 1,2 × 0,85 × 0,16, Unterkante 0
    p.b("nussbaum", 0, 0, 0.006, 1.2, 0.85, 0.012, "#3e2818", n=0)
    p.b("nussbaum", 0, -0.02, 0.085, 1.26, 0.04, 0.19, NUSS, bevel=0.010)
    p.b("nussbaum", 0, 0.835, 0.085, 1.26, 0.04, 0.19, NUSS, bevel=0.010)
    for k in range(7):
        p.b("nussbaum", -0.60 + k * 0.2, 0, 0.08, 0.018, 0.85, 0.16, NUSS, bevel=0.003)
    for k in range(1, 4):
        p.b("nussbaum", 0, k * 0.21, 0.08, 1.2, 0.016, 0.16, NUSS, bevel=0.003)
    r = seed("hotel")
    for a in range(6):
        for b in range(4):
            x, y = -0.5 + a * 0.2, 0.016 + b * 0.21
            p.b("messing", x, y - 0.018 + (0.004 if b == 0 else 0), 0.1605 if b else 0.1812, 0.05, 0.016, 0.003, MESSING, n=0)
            if r.random() < 0.72:
                p.lathe("messing", [(0, 0), (0.004, 0), (0.004, 0.03), (0.007, 0.032), (0, 0.036)], MESSING, seg=6, axis="z", center=(x, y + 0.155, 0.011))
                ring(p, "chrom", (x, y + 0.140, 0.036), 0.014, 0.0016, CHROM, axis="z", seg=10, sides=4)
                p.b("messing", x, y + 0.045, 0.034, 0.030, 0.085, 0.008, MESSING, bevel=0.004)
            if r.random() < 0.4:
                p.box("papier", (x + 0.01, y + 0.040, 0.05), (0.11, 0.16 * 0.55, 0.002), "#f2ede0", n=0, turn=rot(0, -40))
                p.box("papier", (x, y + 0.004, 0.07), (0.12, 0.012, 0.11), "#efe8d6", n=0)
    out.append(p)
    p = wand("rezeptionsglocke")
    p.lathe("lack", [(0.045, 0), (0.045, 0.010), (0.036, 0.016), (0, 0.016)], SCHWARZ, seg=18)
    p.lathe("messing", [(0.038, 0.014), (0.037, 0.028), (0.024, 0.046), (0.007, 0.052), (0.006, 0.062), (0, 0.063)], MESSING, seg=20, crease=70)
    out.append(p)
    p = R("gepaeckwagen", worn=0.5, grime=0.04)                                   # 1,0 × 1,7 × 0,55
    p.b("lack", 0, 0.13, 0, 0.98, 0.045, 0.54, "#6a1f26", bevel=0.010)
    p.tube("messing", [(-0.49, 0.152, -0.27), (0.49, 0.152, -0.27), (0.49, 0.152, 0.27), (-0.49, 0.152, 0.27), (-0.49, 0.152, -0.27)], 0.012, MESSING, sides=6)
    for sx in (-1, 1):
        for sz in (-1, 1):
            rolle(p, sx * 0.40, sz * 0.21, 0.0, 0.066)
            p.b("stahl", sx * 0.40, 0.066, sz * 0.21, 0.05, 0.07, 0.02, STAHL, n=0)
            p.tube("messing", smooth([(sx * 0.46, 0.15, sz * 0.24), (sx * 0.46, 1.15, sz * 0.24), (sx * 0.34, 1.52, sz * 0.13), (0, 1.66, 0)], 4), 0.013, MESSING, sides=7)
        p.tube("messing", [(sx * 0.46, 0.9, -0.24), (sx * 0.46, 0.9, 0.24)], 0.011, MESSING, sides=6)
    p.lathe("messing", [(0, 1.64), (0.025, 1.65), (0.025, 1.69), (0, 1.71)], MESSING, seg=12)
    for k, (x, z, w, h, d, c) in enumerate(((-0.22, 0, 0.42, 0.52, 0.26, "#7a5030"), (0.20, 0.02, 0.38, 0.34, 0.24, "#2f3f5a"), (0.20, 0.0, 0.34, 0.22, 0.20, "#a08a5a"))):
        y = 0.174 if k < 2 else 0.512
        p.b("altleder", x, y, z, w, h, d, c, bevel=0.022, n=2)
        for s in (-1, 1):
            p.b("leder", x + s * w * 0.3, y, z, 0.03, h + 0.003, d + 0.005, "#3a2414", bevel=0.003)
        p.tube("leder", smooth([(x - 0.07, y + h - 0.004, z), (x - 0.05, y + h + 0.03, z), (x + 0.05, y + h + 0.03, z), (x + 0.07, y + h - 0.004, z)], 2), 0.009, "#3a2414", sides=5)
    p.solid((0, 0.85, 0), (1.0, 1.7, 0.56))
    out.append(p)
    for i in range(2):                                                            # Sofa 1,6 m, Rückseite z = 0
        p = R("sofa_%d" % i, worn=0.6, grime=0.08)
        c = ["#5a6a5a", "#7a2a30"][i]
        m = ["stoff", "altleder"][i]
        p.tint = True
        p.b(m, 0, 0.10, 0.40, 1.56, 0.20, 0.72, mix(c, "#000000", 0.12), bevel=0.02)
        for s in (-1, 1):
            p.b(m, s * 0.72, 0.10, 0.40, 0.16, 0.50, 0.76, c, bevel=0.05, n=3)
            polster(p, (s * 0.32, 0.36, 0.46), (0.63, 0.15, 0.62), c, mat=m, dent=0.018, r=0.04)
            polster(p, (s * 0.32, 0.62, 0.20), (0.63, 0.14, 0.44), c, mat=m, dent=0.012, r=0.04, turn=rot(0, 78))
        p.b(m, 0, 0.10, 0.09, 1.50, 0.70, 0.16, c, bevel=0.05, n=3)
        p.tint = False
        for sx in (-1, 1):
            for z in (0.08, 0.70):
                p.lathe("nussbaum", [(0.012, 0), (0.022, 0.11), (0, 0.112)], NUSS, seg=8, center=(sx * 0.70, 0, z))
        for k, cc in ((-1, ["#c8a05a", "#d8c8a0"][i]), (1, ["#a85a3a", "#2a3a4a"][i])):
            p.box("stoff", (k * 0.50, 0.58, 0.36), (0.36, 0.34, 0.12), cc, bevel=0.055, n=3, turn=rot(-k * 18, -20))
        p.solid((0, 0.4, 0.40), (1.6, 0.8, 0.8))
        out.append(p)
    return out


def kino():
    out = []
    for i in range(8):
        p = wand("filmplakat_%d" % i)                                             # Leuchtkasten 0,72 × 1,02
        rahmen(p, 0.72, 1.02, t=0.035, d=0.055, color=["#1c1c20", "#b8954a"][i % 2], mat="alu" if i % 2 == 0 else "messing", bevel=0.004)
        p.box("matt", (0, 0, 0.02), (0.68, 0.98, 0.04), "#2a2a2e", n=0)
        p.glow = 0.75
        p.label("film%d" % i, (0, 0, 0.041), (0.655, 0.955))
        p.glow = 0.0
        out.append(p)
    for name, cell, w, h in (("programmtafel", "programm", 1.6, 0.84), ("kinopreistafel", "kinopreise", 0.9, 0.69)):
        p = wand(name)
        p.box("matt", (0, 0, 0.03), (w, h, 0.06), "#17171a", bevel=0.006)
        p.glow = 0.8
        p.label(cell, (0, 0, 0.0608), (w - 0.04, h - 0.04))
        p.glow = 0.0
        out.append(p)
    p = wand("popcornmaschine", ao=0.2)                                           # Aufsatz 0,62 × 0,86 × 0,5 (Mitte, Boden y = 0)
    c = "#b3202a"
    p.b("lack", 0, 0, 0, 0.62, 0.20, 0.50, c, bevel=0.008)
    p.b("lack", 0, 0.74, 0, 0.62, 0.07, 0.50, c, bevel=0.008)
    p.b("lack", 0, 0.80, 0, 0.50, 0.06, 0.40, "#e8c25a", bevel=0.012)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.b("messing", sx * 0.295, 0.195, sz * 0.235, 0.022, 0.55, 0.022, MESSING, bevel=0.003)
    r = seed("popcorn")
    for k in range(150):
        a, q = float(r.uniform(0, 6.28)), float(r.uniform(0, 1)) ** 0.5
        x, z = 0.25 * q * math.cos(a), 0.19 * q * math.sin(a)
        p.blob("essen", (x, 0.205 + 0.20 * (1 - q * q * 0.75) + float(r.normal(0, 0.005)), z), (0.020, 0.016, 0.020), ["#fff3cf", "#fbe6ae", "#f6dc98"][k % 3], rough=0.3, name=str(k), seg=5, rings=3)
    p.lathe("essen", [(0.0, 0.195), (0.26, 0.195), (0.235, 0.27), (0.13, 0.36), (0, 0.395)], "#f2dda0", seg=16)
    p.lathe("stahl", [(0, 0.50), (0.09, 0.50), (0.11, 0.53), (0.11, 0.60), (0, 0.61)], STAHL, seg=18)
    p.tube("stahl", [(0, 0.60, 0), (0, 0.745, 0)], 0.012, STAHL, sides=6)
    glanz(p, "#ffe2a0", (0, 0.736, 0), (0.50, 0.012, 0.36), 2.2)
    for z in (-0.243, 0.243):
        glas(p, (0, 0.47, z), (0.57, 0.545, 0.004), 0.10)
    for x in (-0.302, 0.302):
        glas(p, (x, 0.47, 0), (0.004, 0.545, 0.45), 0.10)
    p.solid((0, 0.43, 0), (0.62, 0.86, 0.5))
    out.append(p)
    p = wand("limospender", ao=0.2)
    p.b("lack", 0, 0, 0.03, 0.62, 0.08, 0.50, "#2a2c30", bevel=0.006)
    p.b("stahl", 0, 0.08, 0.13, 0.56, 0.006, 0.26, STAHL, n=0)
    p.b("lack", 0, 0.08, -0.11, 0.62, 0.58, 0.22, "#c22a3a", bevel=0.010)
    p.b("lack", 0, 0.42, 0.04, 0.62, 0.24, 0.14, "#c22a3a", bevel=0.010)
    for k in range(4):
        x = -0.225 + k * 0.15
        p.b("plastik", x, 0.47, 0.112, 0.11, 0.13, 0.010, BUNT[[9, 1, 3, 2][k]], bevel=0.003)
        p.tube("plastik", [(x, 0.43, 0.075), (x, 0.36, 0.075)], 0.012, SCHWARZ, sides=8)
        p.b("plastik", x, 0.37, 0.08, 0.045, 0.045, 0.035, "#e8e8e4", bevel=0.006)
    p.solid((0, 0.33, 0), (0.62, 0.66, 0.5))
    out.append(p)
    p = wand("becherturm")
    for k, (x, n, c) in enumerate(((-0.12, 9, "#c22a3a"), (0, 12, "#e8b53a"), (0.12, 7, "#c22a3a"))):
        p.lathe("papier", [(0.034, 0), (0.046, 0.12), (0.048, 0.122)] + [(0.048, 0.122 + q * 0.012) for q in range(1, n)] + [(0.044, 0.122 + (n - 1) * 0.012), (0.034, 0.06 + n * 0.012)], c, seg=14, center=(x, 0, 0))
    out.append(p)
    p = wand("popcorntueten")
    r = seed("tueten")
    for k in range(4):
        x = -0.27 + k * 0.18
        for q in range(8):
            a0, a1 = math.pi / 4 * q, math.pi / 4 * (q + 1)
            w0, w1 = 0.055, 0.075
            p.flat4("papier", [(x + w0 * math.cos(a1), 0, w0 * math.sin(a1)), (x + w0 * math.cos(a0), 0, w0 * math.sin(a0)), (x + w1 * math.cos(a0), 0.19, w1 * math.sin(a0)), (x + w1 * math.cos(a1), 0.19, w1 * math.sin(a1))], ["#c22a3a", "#f6f2e6"][q % 2])
        p.lathe("essen", [(0, 0.17), (0.073, 0.175), (0.055, 0.205), (0, 0.215)], "#f6e2a6", seg=8, center=(x, 0, 0))
        for q in range(16):
            a, b = float(r.uniform(0, 6.28)), float(r.uniform(0, 0.062))
            p.blob("essen", (x + b * math.cos(a), 0.197 + 0.02 * (1 - b / 0.062), b * math.sin(a)), (0.017, 0.014, 0.017), "#fff0c4", rough=0.3, name=str(q), seg=5, rings=3)
    out.append(p)
    p = wand("saaltuer", ao=0.2)                                                  # gepolsterte Doppeltür 1,7 × 2,15 × 0,1, Unterkante 0
    for s in (-1, 1):
        p.b("nussbaum", s * 0.81, 0, 0.05, 0.10, 2.15, 0.10, "#3a2216", bevel=0.006)
        p.tint = True
        p.b("altleder", s * 0.38, 0.01, 0.035, 0.75, 2.05, 0.06, "#7a1a22", bevel=0.010)
        p.tint = False
        for a in range(4):
            for b in range(8):
                p.lathe("messing", [(0.010, 0), (0.007, 0.005), (0, 0.007)], MESSING, seg=6, axis="z", center=(s * 0.38 - 0.27 + a * 0.18, 0.20 + b * 0.25, 0.0645))
        p.tube("messing", smooth([(s * 0.08, 0.90, 0.06), (s * 0.08, 0.92, 0.115), (s * 0.08, 1.28, 0.115), (s * 0.08, 1.30, 0.06)], 3), 0.012, MESSING, sides=7)
        p.b("messing", s * 0.38, 0.02, 0.066, 0.72, 0.16, 0.004, MESSING, bevel=0)
        p.lathe("messing", [(0.10, 0), (0.115, 0.01), (0.10, 0.018)], MESSING, seg=18, axis="z", center=(s * 0.38, 1.62, 0.064))
        p.lathe("glas", [(0.1005, 0.0005), (0, 0.004)], "#1a1418", seg=18, axis="z", center=(s * 0.38, 1.62, 0.064))
    p.b("nussbaum", 0, 2.05, 0.05, 1.72, 0.10, 0.10, "#3a2216", bevel=0.006)
    p.b("matt", 0, 2.14, 0.05, 0.46, 0.20, 0.09, "#101014", bevel=0.005)
    p.glow = 1.0
    p.label("saal", (0, 2.24, 0.0956), (0.40, 0.17), inset=0.0)
    p.glow = 0.0
    p.solid((0, 1.07, 0.05), (1.72, 2.15, 0.1))
    out.append(p)
    p = R("kinosessel", worn=0.6, grime=0.08)                                     # drei alte Klappsessel, Rückseite z = 0
    p.tint = True
    c = "#7a1a22"
    for k in range(3):
        x = (k - 1) * 0.58
        polster(p, (x, 0.42, 0.36), (0.48, 0.12, 0.46), c, mat="stoff", dent=0.014, r=0.035)
        polster(p, (x, 0.74, 0.12), (0.50, 0.12, 0.60), c, mat="stoff", dent=0.012, r=0.04, turn=rot(0, 80))
    p.tint = False
    p.b("eisen", 0, 0.33, 0.20, 1.76, 0.05, 0.05, "#2a2a2c", bevel=0.004)
    for k in range(4):
        x = -0.87 + k * 0.58
        p.b("eisen", x, 0, 0.26, 0.035, 0.62, 0.05, "#2a2a2c", bevel=0.004)
        p.b("eisen", x, 0, 0.26, 0.05, 0.02, 0.36, "#2a2a2c", bevel=0.004)
        p.b("eisen", x, 0.45, 0.13, 0.03, 0.14, 0.26, "#2a2a2c", bevel=0.004)
        p.b("nussbaum", x, 0.62, 0.30, 0.07, 0.035, 0.40, NUSS, bevel=0.012, n=2)
    p.solid((0, 0.5, 0.29), (1.8, 1.0, 0.58))
    out.append(p)
    return out


def foto():
    out = []
    r = seed("fotowand")
    p = wand("fotowand")                                                           # 1,3 × 1,05 um die Mitte, gerahmte Bilder dicht an dicht
    p.box("lackholz", (0, 0, 0.005), (1.34, 1.08, 0.010), "#e6e1d4", bevel=0.002)
    k = 0
    for y, row in ((0.36, ((-0.47, 0.34), (-0.12, 0.30), (0.20, 0.28), (0.50, 0.26))), (0.03, ((-0.50, 0.28), (-0.16, 0.36), (0.22, 0.34), (0.52, 0.22))), (-0.32, ((-0.44, 0.40), (-0.02, 0.38), (0.42, 0.44)))):
        for x, w in row:
            rahmen(p, w, w * 0.733 + 0.02, (x, y, 0.009), t=0.014, d=0.016, color=[SCHWARZ, EICHE, WEISS, NUSS][k % 4], mat="lack" if k % 4 in (0, 2) else "eiche", cell="foto%02d" % k, bevel=0.002)
            k += 1
    out.append(p)
    for i in range(2):                                                             # Bilderrahmen stehen im Regal
        p = wand("rahmenreihe_%d" % i)
        for z, n, h in ((-0.08, 4, 0.24), (0.06, 5, 0.17)):
            for q in range(n):
                w = 0.90 / n
                hh = h * (0.85 + 0.15 * ((q + i) % 2))
                ww = min(w - 0.02, hh * (1.3 if (q + i) % 3 else 0.8))
                alt = lage(p, (-0.45 + w * (q + 0.5), hh * 0.489, z), rot(float(r.uniform(-5, 5)), -12))
                rahmen(p, ww, hh, t=0.016, d=0.014, color=[SCHWARZ, "#b8954a", WEISS, EICHE, "#8a9298", "#7a2a2a"][(q * 2 + i + (n == 5)) % 6], mat="lack", cell="foto%02d" % ((q * 3 + i * 5 + n) % 12), bevel=0.002)
                p.box("karton", (0, -hh * 0.16, -0.022), (0.03, hh * 0.60, 0.003), "#2a2620", n=0, turn=rot(0, 14))
                p.place(*alt)
        out.append(p)
    p = R("kopierer", worn=0.4, grime=0.05)                                        # 0,66 × 1,12 × 0,68, Rückseite z = 0
    p.b("plastik", 0, 0.04, 0.33, 0.62, 0.72, 0.62, "#dcdcd6", bevel=0.010)
    p.b("plastik", 0, 0.76, 0.33, 0.66, 0.16, 0.66, "#c9cbc8", bevel=0.012)
    p.b("plastik", -0.03, 0.92, 0.31, 0.58, 0.09, 0.54, "#e6e6e0", bevel=0.016, n=2)
    p.b("plastik", -0.05, 1.005, 0.30, 0.36, 0.055, 0.34, "#3a3e44", bevel=0.012)
    for sx in (-1, 1):
        for z in (0.08, 0.58):
            rolle(p, sx * 0.26, z, 0, 0.026)
    for k in range(3):
        p.b("plastik", 0, 0.07 + k * 0.16, 0.638, 0.56, 0.145, 0.014, "#cfd1cc", bevel=0.004)
        p.b("plastik", 0, 0.16 + k * 0.16, 0.645, 0.16, 0.025, 0.012, "#8a8e90", bevel=0.004)
    p.b("matt", 0, 0.58, 0.6405, 0.46, 0.12, 0.003, "#26282a", n=0)
    p.box("papier", (0, 0.615, 0.66), (0.21, 0.004, 0.16), "#f6f3ea", n=0, turn=rot(0, 10))
    p.box("plastik", (0.18, 0.945, 0.61), (0.26, 0.09, 0.02), "#2a2c30", bevel=0.004, turn=rot(0, -40))
    alt = lage(p, (0.18, 0.945, 0.61), rot(0, -40))
    p.glow = 0.8
    p.label("bedienfeld", (0, 0, 0.0106), (0.24, 0.078))
    p.glow = 0.0
    p.place(*alt)
    p.solid((0, 0.53, 0.33), (0.66, 1.06, 0.66))
    out.append(p)
    p = R("fotokiosk", worn=0.3, grime=0.04)                                       # Bilder selbst drucken, 0,55 × 1,5 × 0,45
    p.tint = True
    p.b("lack", 0, 0, 0.21, 0.52, 0.98, 0.42, "#e06a2a", bevel=0.012)
    p.b("lack", 0, 0.98, 0.10, 0.52, 0.52, 0.18, "#e06a2a", bevel=0.012)
    p.tint = False
    p.box("plastik", (0, 1.23, 0.20), (0.46, 0.36, 0.035), "#1c1e22", bevel=0.006, turn=rot(0, -16))
    alt = lage(p, (0, 1.23, 0.20), rot(0, -16))
    p.glow = 0.8
    p.label("foto00", (0, 0, 0.0182), (0.42, 0.31))
    p.glow = 0.0
    p.place(*alt)
    p.b("matt", 0, 0.62, 0.4205, 0.32, 0.10, 0.003, "#17181a", n=0)
    p.b("plastik", 0, 0.60, 0.45, 0.34, 0.014, 0.08, "#2a2c30", bevel=0.003)
    for q in range(3):
        p.box("papier", (0.0 + q * 0.012, 0.616 + q * 0.0015, 0.452), (0.15, 0.0016, 0.07), "#f4f0e4", n=0, turn=rot(q * 5))
    p.b("plastik", 0, 0.978, 0.30, 0.44, 0.012, 0.18, "#2a2c30", bevel=0.003)
    p.solid((0, 0.75, 0.21), (0.55, 1.5, 0.45))
    out.append(p)
    p = R("fotohintergrund", worn=0.3, grime=0.05, ao=0.1)                          # Rolle an zwei Stativen, 1,8 × 2,25 × 1,2
    p.tint = True
    pts = smooth([(0, 2.18, 0.10), (0, 1.2, 0.10), (0, 0.42, 0.12), (0, 0.06, 0.34), (0, 0.006, 0.75), (0, 0.006, 1.18)], 4)
    for q in range(len(pts) - 1):
        a, b = pts[q], pts[q + 1]
        p.flat4("papier", [(-0.72, b[1], b[2]), (0.72, b[1], b[2]), (0.72, a[1], a[2]), (-0.72, a[1], a[2])], "#8fa6b4")
        p.flat4("papier", [(0.72, b[1] - 0.001, b[2] - 0.001), (-0.72, b[1] - 0.001, b[2] - 0.001), (-0.72, a[1] - 0.001, a[2] - 0.001), (0.72, a[1] - 0.001, a[2] - 0.001)], "#7a8f9c")
    p.lathe("papier", [(0, -0.72), (0.045, -0.72), (0.045, 0.72), (0, 0.72)], "#8fa6b4", seg=14, axis="x", center=(0, 2.20, 0.07))
    p.tint = False
    p.tube("alu", [(-0.88, 2.20, 0.07), (0.88, 2.20, 0.07)], 0.012, STAHL, sides=6)
    for s in (-1, 1):
        p.tube("alu", [(s * 0.86, 0.25, 0.07), (s * 0.86, 2.22, 0.07)], 0.014, SCHWARZ, sides=8)
        for a in (30, 150, 270):
            c, q = math.cos(math.radians(a)), math.sin(math.radians(a))
            p.tube("alu", [(s * 0.86, 0.45, 0.07), (s * 0.86 + 0.06 * s * abs(c), 0.0, 0.07 + 0.09 * q + 0.03)], 0.007, SCHWARZ, sides=5)
    p.solid((0, 1.1, 0.10), (1.8, 2.2, 0.16))
    out.append(p)
    p = R("studiolampe", worn=0.4, grime=0.05, ao=0.1)                              # Softbox auf Stativ, leuchtet nach +z
    p.tube("alu", [(0, 0.35, 0), (0, 1.75, 0)], 0.013, SCHWARZ, sides=8)
    for a in (90, 210, 330):
        p.tube("alu", [(0, 0.62, 0), (0.30 * math.cos(math.radians(a)), 0.006, 0.30 * math.sin(math.radians(a)))], 0.008, SCHWARZ, sides=6)
        p.tube("alu", [(0, 0.36, 0), (0.17 * math.cos(math.radians(a)), 0.26, 0.17 * math.sin(math.radians(a)))], 0.005, SCHWARZ, sides=5)
    alt = lage(p, (0, 1.78, 0.02), rot(0, 12))
    p.b("plastik", 0, -0.06, -0.10, 0.12, 0.13, 0.20, "#26282c", bevel=0.012)
    for sg, ax in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
        a, b = (0.06, 0.0), (0.29, 0.22)
        q = [(-1, sg), (1, sg)] if ax else [(sg, -1), (sg, 1)]
        P = [(q[0][0] * a[0], q[0][1] * a[0], a[1]), (q[1][0] * a[0], q[1][1] * a[0], a[1]), (q[1][0] * b[0], q[1][1] * b[0], b[1]), (q[0][0] * b[0], q[0][1] * b[0], b[1])]
        p.flat4("stoff_fein", P, "#1c1d20")
        p.flat4("stoff_fein", P[::-1], "#1c1d20")
    glanz(p, "#fff8ec", (0, 0, 0.21), (0.57, 0.57, 0.02), 1.8)
    p.place(*alt)
    p.solid((0, 0.9, 0), (0.5, 1.9, 0.4))
    out.append(p)
    p = R("stativkamera", worn=0.4, grime=0.04, ao=0.1)
    for a in (90, 210, 330):
        p.tube("alu", [(0, 1.12, 0), (0.30 * math.cos(math.radians(a)), 0.006, 0.30 * math.sin(math.radians(a)))], 0.012, SCHWARZ, sides=7)
    p.tube("alu", [(0, 1.0, 0), (0, 1.27, 0)], 0.013, STAHL, sides=8)
    p.b("plastik", 0, 1.26, 0, 0.09, 0.02, 0.09, SCHWARZ, bevel=0.004)
    p.b("plastik", 0, 1.28, 0, 0.145, 0.095, 0.06, "#202226", bevel=0.012, n=2)
    p.b("plastik", 0, 1.37, 0, 0.06, 0.03, 0.05, "#202226", bevel=0.008)
    p.lathe("plastik", [(0.036, 0.025), (0.038, 0.05), (0.036, 0.13), (0.041, 0.135), (0.041, 0.15), (0.033, 0.15), (0.030, 0.13), (0, 0.128)], "#17181b", seg=18, axis="z", center=(0, 1.325, 0))
    p.lathe("glas", [(0.031, 0.133), (0, 0.138)], "#2a2a5a", seg=16, axis="z", center=(0, 1.325, 0))
    p.solid((0, 0.7, 0), (0.4, 1.4, 0.4))
    out.append(p)
    p = wand("papierreihe")                                                        # Papierstapel und Rollen fürs Regal
    for q, (x, c, n) in enumerate(((-0.34, "#f6f3ea", 6), (-0.09, "#cfe0ea", 5), (0.16, "#f0dcb0", 7), (0.38, "#e8c8cc", 4))):
        for k in range(n):
            p.b("papier", x + 0.004 * ((k * 7) % 3 - 1), k * 0.036, 0.004 * ((k * 5) % 3 - 1), 0.215, 0.036, 0.29, mix(c, "#ffffff", 0.0 if k % 2 else 0.35), n=0)
    out.append(p)
    p = R("plotter", worn=0.4, grime=0.05)                                         # Großdrucker 1,2 × 1,05 × 0,5 mit Plakat, Rückseite z = 0
    for s in (-1, 1):
        p.b("stahl", s * 0.50, 0.04, 0.25, 0.05, 0.74, 0.06, "#5a5e62", bevel=0.004)
        p.b("stahl", s * 0.50, 0.03, 0.25, 0.05, 0.04, 0.46, "#5a5e62", bevel=0.004)
        for z in (0.05, 0.45):
            rolle(p, s * 0.50, z, 0, 0.022)
    p.b("plastik", 0, 0.76, 0.25, 1.20, 0.26, 0.38, "#33373c", bevel=0.020, n=2)
    p.b("plastik", 0, 1.01, 0.22, 1.10, 0.03, 0.26, "#d8dad8", bevel=0.010)
    p.b("matt", 0, 0.83, 0.4395, 0.90, 0.05, 0.004, "#101113", n=0)
    p.box("papier", (0, 0.60, 0.4425), (0.62, 0.50, 0.003), "#f4f0e4", n=0)
    p.quad("reise5", [(-0.30, 0.355, 0.4446), (0.30, 0.355, 0.4446), (0.30, 0.845, 0.4446), (-0.30, 0.845, 0.4446)], part=(0, 0.42, 1, 1))
    p.box("plastik", (0.46, 1.045, 0.32), (0.20, 0.03, 0.10), "#1c1e22", bevel=0.005)
    p.solid((0, 0.52, 0.25), (1.2, 1.05, 0.5))
    out.append(p)
    return out


BUILD = [beratung, reise, post, hotel, kino, foto]
