"""Ausbau von Wohnung, Treppenhaus und Tor (Auftrag 67, docs/wohnung.md): Türen, Rahmen, Leisten, Fensterteile, Treppe, Geländer, Briefkästen,
Matten, Lampen, Schalter. Quelle „bau“ von build_home_models.py. Türen: Angel im Ursprung, Blatt nach +x, Mitte der Dicke bei z = 0.
"""
import math

import numpy as np

import shopkit
from shopkit import Shop, fit_text, mix, rot, rrect, seed

FLUR = "#a39f93"                # Türen und Rahmen im Treppenhaus
WEISS = "#e6e3da"
CREME = "#ead9b4"
BRAUN = "#3a2a20"
TOR = "#6f7f8a"
EISEN = "#33312e"
SILBER = "#b9bcbf"
MESSING = "#a88b4e"


# ------------------------------------------------------------------------------------------------ Bilder
def cells(s):
    im, d = s.cell("bau_ausfahrt", 320, 270, "#eceae2")
    d.rectangle((6, 6, 313, 263), outline="#23252a", width=5)
    fit_text(d, (24, 22, 296, 104), "Ausfahrt", "condensed", "#1e2024")
    fit_text(d, (24, 108, 296, 176), "Tag u. Nacht", "condensed", "#1e2024")
    fit_text(d, (24, 184, 296, 250), "freihalten", "condensed", "#b3261e")
    # Kokosmatte: Borsten von oben, dunkler Streifen am Rand
    rng = seed("kokos")
    n = shopkit.tile_noise(512, 170, rng, 2)
    big = shopkit.tile_noise(512, 5, rng, 4)
    f = np.array([0.50, 0.385, 0.25]) * (0.62 + 0.62 * n + 0.22 * (big - 0.5))[..., None]
    f = f[:300]
    y, x = np.mgrid[0:300, 0:512]
    rand = np.minimum(np.minimum(x, 511 - x), np.minimum(y, 299 - y))
    f = np.where(((rand > 26) & (rand < 44))[..., None], f * np.array([0.42, 0.42, 0.46]), f)
    s.put("bau_kokos", shopkit.Image.fromarray(np.uint8(np.clip(f, 0, 1) * 255)))
    # Gummimatte: Ringe mit Löchern
    im, d = s.cell("bau_ringe", 480, 252, "#2b2c2d")
    for r in range(8):
        for c in range(15):
            x, y = 16 + c * 32 + (r % 2) * 8 - 4, 18 + r * 31
            d.ellipse((x - 12, y - 12, x + 12, y + 12), fill="#38393a")
            d.ellipse((x - 9, y - 9, x + 9, y + 9), fill="#131415")
            d.arc((x - 12, y - 12, x + 12, y + 12), 190, 320, fill="#55575a", width=2)
    # Aushang im Treppenhaus: Putzplan ohne Namen, nur Kästchen
    im, d = s.cell("bau_putzplan", 300, 400, "#f1eee4")
    fit_text(d, (24, 18, 276, 62), "Treppenhaus putzen", "condensed", "#2a2c30")
    for i in range(9):
        y = 84 + i * 32
        d.line((24, y, 276, y), fill="#9a9a94", width=2)
        if i < 8:
            d.rectangle((234, y + 7, 252, y + 25), outline="#55565a", width=2)
            d.line((34, y + 18, 34 + 60 + (i * 53) % 90, y + 18), fill="#6d7076", width=4)
            if i < 5:
                d.line((236, y + 16, 242, y + 23, 254, y + 6), fill="#2c6b3c", width=4)
    for x in (24, 220, 276):
        d.line((x, 84, x, 340), fill="#9a9a94", width=2)
    im, d = s.cell("bau_zettel", 200, 260, "#e9d98c")
    fit_text(d, (18, 20, 182, 70), "Bitte Tür", "script", "#3b3a34")
    fit_text(d, (18, 82, 182, 136), "leise zu!", "script", "#3b3a34")
    d.line((60, 190, 90, 214, 140, 180), fill="#3b3a34", width=4)
    # Schildchen am Briefkasten und an der Klingel: unleserliche Handschrift
    for k in range(6):
        im, d = s.cell(f"bau_schild{k}", 120, 36, ["#f0ede2", "#e7e4da", "#f3f1ea"][k % 3])
        rng = seed(f"schild{k}")
        x, pts = 14, []
        while x < 60 + rng.uniform(0, 44):
            pts += [(x, 18 + rng.uniform(-8, 4)), (x + 3, 24 + rng.uniform(-2, 3))]
            x += rng.uniform(5, 8)
        d.line(pts, fill=["#23324f", "#2a2a2c", "#402a24"][k % 3], width=2)


# ------------------------------------------------------------------------------------------------ Bausteine
def rahmen(p, mat, x0, y0, x1, y1, prof, color, z=1, unten=True):
    """Profil auf Gehrung um ein Rechteck. `prof`: (Abstand nach außen, Höhe in z) von innen nach außen; `z` = Seite; `unten=False`: unten offen."""
    prof = [(float(a), float(b)) for a, b in prof]
    prof = [q for i, q in enumerate(prof) if i == 0 or math.dist(q, prof[i - 1]) > 1e-6]
    seg = []
    for (a, b), (c, d) in zip(prof, prof[1:]):
        ln = math.hypot(c - a, d - b)
        seg.append((-(d - b) / ln, (c - a) / ln))
    nr = []
    for i in range(len(prof) - 1):
        def glatt(j):
            if 0 <= j < len(seg) and seg[i][0] * seg[j][0] + seg[i][1] * seg[j][1] > 0.75:
                v = np.add(seg[i], seg[j])
                return v / np.linalg.norm(v)
            return seg[i]
        nr.append((glatt(i - 1), glatt(i + 1)))
    ecke = lambda o: [(x0 - o, y0 - (o if unten else 0)), (x0 - o, y1 + o), (x1 + o, y1 + o), (x1 + o, y0 - (o if unten else 0))]
    raus = [(-1, 0), (0, 1), (1, 0), (0, -1)]
    for s in range(4 if unten else 3):
        pos, nrm, tri = [], [], []
        for i, ((a, b), (c, d)) in enumerate(zip(prof, prof[1:])):
            e0, e1 = ecke(a), ecke(c)
            q = [e0[s], e0[(s + 1) % 4], e1[(s + 1) % 4], e1[s]]
            k = len(pos)
            for (x, y), h, n in zip(q, (b, b, d, d), (nr[i][0], nr[i][0], nr[i][1], nr[i][1])):
                pos.append((x, y, z * h))
                nrm.append((raus[s][0] * n[0], raus[s][1] * n[0], z * n[1]))
            tri += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
        p.add(mat, pos, nrm, tri, color)


def bogen(a0, z0, a1, z1, n=4, hohl=False):
    """Viertelkreis im Profil von (a0, z0) nach (a1, z1)."""
    out = []
    for i in range(n + 1):
        t = math.pi / 2 * i / n
        u, v = (1 - math.cos(t), math.sin(t)) if hohl else (math.sin(t), 1 - math.cos(t))
        out.append((a0 + (a1 - a0) * u, z0 + (z1 - z0) * v))
    return out


def garnitur(p, x, y, dick, zu=-1, metall="chrom", color="#c3c6c8", bad=False, einzel=False):
    """Drücker mit Langschild auf beiden Seiten. `x` = Mitte des Schilds, `zu` = Richtung des Drückers."""
    for s in ((1,) if einzel else (1, -1)):
        z = s * dick / 2
        poly = rrect(0.036, 0.225, 0.016, (x, y - 0.045), 5)
        p.plate(metall, poly, min(z, z + s * 0.005), max(z, z + s * 0.005), color, bevel=0.0016)
        t = rot(0 if s > 0 else 180)
        old = p.at, p.turn
        p.place((x, y, z + s * 0.005), t)
        p.lathe(metall, [(0.0125, 0), (0.0125, 0.006), (0.0085, 0.010), (0.0085, 0.034), (0, 0.034)], color, seg=14, axis="z")
        d = zu * s
        p.tube(metall, [(0, 0, 0.028), (0, 0, 0.040), (d * 0.012, 0, 0.049), (d * 0.045, 0.001, 0.051), (d * 0.09, -0.001, 0.050), (d * 0.116, -0.004, 0.047), (d * 0.125, -0.005, 0.040)],
               [0.0085, 0.0088, 0.0088, 0.0082, 0.0086, 0.0088, 0.0082], color, sides=10)
        if bad:                                               # Riegel mit Knebel
            p.lathe(metall, [(0.011, 0), (0.011, 0.005), (0.005, 0.007), (0.005, 0.016), (0, 0.016)], color, seg=12, axis="z", center=(0, -0.085, 0))
            if s < 0:
                p.box(metall, (0, -0.085, 0.017), (0.007, 0.026, 0.008), color, bevel=0.002)
        else:                                                 # Schlüsselloch
            p.lathe("matt", [(0.0042, 0), (0.0042, 0.0006), (0, 0.0006)], "#0e0e0f", seg=10, axis="z", center=(0, -0.080, 0))
            p.box("matt", (0, -0.090, 0.0003), (0.0040, 0.016, 0.0006), "#0e0e0f", bevel=0, n=0)
        for q in (0.056, -0.146):
            p.screw((0, q, 0.0), 0.0042, color=color)
        p.at, p.turn = old


def schluessel(p, x, y, z, s=1):
    """Schlüssel, der im Schloss steckt, mit kleinem Ring."""
    p.rod("messing", (x, y, z), (x, y, z + s * 0.022), 0.0026, "#b59a5c", sides=8)
    p.plate("messing", rrect(0.021, 0.024, 0.009, (x, y - 0.012), 4), min(z + s * 0.020, z + s * 0.0225), max(z + s * 0.020, z + s * 0.0225), "#b59a5c", bevel=0.0006)
    pts = [(x + 0.012 * math.sin(a), y - 0.028 - 0.012 * math.cos(a), z + s * 0.024) for a in np.linspace(0, math.tau, 13)]
    p.tube("chrom", pts, 0.0009, SILBER, sides=5, cap=False)


def band(p, h, z, metall="messing", color="#9d8a5e"):
    """Drei Türbänder an der Angel."""
    for y in (0.22, h * 0.52, h - 0.24):
        p.lathe(metall, [(0, 0), (0.0045, 0.002), (0.0075, 0.007), (0.0075, 0.043), (0.0062, 0.0445), (0.0062, 0.0465), (0.0075, 0.048), (0.0075, 0.084), (0.0045, 0.090), (0, 0.092)],
                color, seg=10, center=(0, y - 0.046, z))


# Kehle um eine Füllung: außen auf Höhe des Rahmens, innen auf dem Grund (0 = Kante der Öffnung, nach innen negativ)
def fuellung(p, mat, x0, y0, x1, y1, z0, color, s):
    """Vertiefte Füllung in einem Türblatt: Kehlleiste, Grund, abgeplattete Mitte."""
    prof = [(-0.034, z0 - 0.0115), (-0.030, z0 - 0.0115), *bogen(-0.030, z0 - 0.0115, -0.012, z0 - 0.002, 4), (-0.009, z0 + 0.0035), (-0.004, z0 + 0.0045), (0.002, z0 + 0.0030), (0.004, z0)]
    rahmen(p, mat, x0, y0, x1, y1, prof, color, z=s)
    i = 0.034
    rahmen(p, mat, x0 + i, y0 + i, x1 - i, y1 - i, [(-0.052, z0 - 0.003), (-0.046, z0 - 0.003), (-0.045, z0 - 0.0045), (-0.006, z0 - 0.0115), (0, z0 - 0.0115)], color, z=s)
    m = i + 0.052
    q = [(x0 + m, y0 + m), (x1 - m, y0 + m), (x1 - m, y1 - m), (x0 + m, y1 - m)]
    p.add(mat, [(x, y, s * (z0 - 0.003)) for x, y in q], [(0, 0, s)] * 4, [(0, 1, 2), (0, 2, 3)], color)


def blatt(name, w, h, color, felder, mat="lack", dick=0.036):
    """Türblatt mit Füllungen. `felder`: Liste (x0, y0, x1, y1)."""
    p = Shop(name, ground=False, ao=0.0)
    p.wear = 0.18
    p.fett = 0.0
    p.tint = True
    z = dick / 2
    xs = sorted({0.0, w} | {v for f in felder for v in (f[0], f[2])})
    ys = sorted({0.0, h} | {v for f in felder for v in (f[1], f[3])})
    # Flächen zwischen den Füllungen: Friese als durchgehende Rechtecke
    for s in (1, -1):
        for i in range(len(xs) - 1):
            j = 0
            while j < len(ys) - 1:
                def offen(k):
                    cx, cy = (xs[i] + xs[i + 1]) / 2, (ys[k] + ys[k + 1]) / 2
                    return any(f[0] < cx < f[2] and f[1] < cy < f[3] for f in felder)
                if offen(j):
                    j += 1
                    continue
                k = j
                while k + 1 < len(ys) - 1 and not offen(k + 1):
                    k += 1
                a, b = xs[i], xs[i + 1]
                e = 0.0016
                q = [(max(a, e), max(ys[j], e)), (min(b, w - e), max(ys[j], e)), (min(b, w - e), min(ys[k + 1], h - e)), (max(a, e), min(ys[k + 1], h - e))]
                p.add(mat, [(x, y, s * z) for x, y in q], [(0, 0, s)] * 4, [(0, 1, 2), (0, 2, 3)], color)
                j = k + 1
        for f in felder:
            fuellung(p, mat, *f, z, color, s)
        rahmen(p, mat, 0, 0, w, h, [(-0.0016, z), (0, z - 0.0016), (0, 0)], color, z=s)
    p.tint = False
    return p


def tuer_altbau(name, w, h, color, metall, mcolor, spion=False, zu=True):
    fw = (w - 0.12 * 2 - 0.10) / 2
    x = [(0.12, 0.12 + fw), (0.12 + fw + 0.10, w - 0.12)]
    felder = [(a, y0, b, y1) for a, b in x for y0, y1 in ((0.24, 0.80), (1.16, h - 0.13))]
    p = blatt(name, w, h, color, felder)
    garnitur(p, w - 0.058, 1.05, 0.036, metall=metall, color=mcolor)
    band(p, h, 0.014, metall if metall == "messing" else "chrom", mcolor)
    p.box("eisen", (w + 0.0002, 1.03, 0), (0.0012, 0.20, 0.020), SILBER, bevel=0)          # Stulp
    if spion:
        for s in (1, -1):
            p.place((w / 2, 1.50, s * 0.018), rot(0 if s > 0 else 180))
            p.lathe("messing", [(0.013, 0), (0.013, 0.002), (0.010, 0.005), (0.0065, 0.005), (0.0055, 0.003), (0, 0.003)], MESSING, seg=16, axis="z")
            p.lathe("keramik", [(0.0055, 0.0032), (0.003, 0.0045), (0, 0.005)], "#15181b", seg=10, axis="z")
        p.place()
    if zu:
        s = 1 if spion else -1                                 # innen: Das Blatt der Wohnungstür steht gedreht
        schluessel(p, w - 0.058, 1.05 - 0.080, s * 0.023, s)
    return p


def tuer_bad():
    w, h = 0.706, 2.045
    p = blatt("bau_tuer_bad", w, h, CREME, [])
    for s in (1, -1):                                         # glattes Blatt mit aufgesetzter schmaler Leiste, 70er-Jahre
        rahmen(p, "lack", 0.10, 0.12, w - 0.10, h - 0.12, [(-0.018, 0.018), (-0.015, 0.0225), (-0.006, 0.0240), (0, 0.018)], CREME, z=s)
    garnitur(p, w - 0.052, 1.05, 0.036, bad=True)
    band(p, h, 0.014, "chrom", SILBER)
    # Haken innen an der Tür (Badseite)
    for x in (0.27, 0.42):
        p.place((x, 1.72, -0.018), rot(180))
        p.lathe("chrom", [(0.014, 0), (0.014, 0.003), (0.006, 0.006), (0, 0.006)], SILBER, seg=14, axis="z")
        p.tube("chrom", [(0, 0, 0.004), (0, -0.004, 0.022), (0, 0.004, 0.036), (0, 0.020, 0.040)], [0.004, 0.004, 0.004, 0.0052], SILBER, sides=8)
        p.place()
    return p


def zarge(name, w, h, d, color, tuerseite=1):
    """Türfutter mit profilierter Bekleidung auf beiden Seiten. Mitte unten im Ursprung, Wanddicke `d` in z, lichte Breite w, Höhe h."""
    p = Shop(name, ground=False, ao=0.0)
    p.wear = 0.2
    p.tint = True
    t = 0.020
    x = w / 2 - t
    for s in (1, -1):
        z = s * d / 2
        # Futter (innen), dann Bekleidung: Karnies außen, Rundstab innen
        rahmen(p, "lack", -x, 0, x, h - t, [(0, 0), (0, d / 2 + 0.018), (0.002, d / 2 + 0.020), (0.012, d / 2 + 0.020), *bogen(0.014, d / 2 + 0.014, 0.024, d / 2 + 0.018, 3, True), (0.064, d / 2 + 0.019),
                                            *bogen(0.066, d / 2 + 0.021, 0.082, d / 2 + 0.030, 3), (0.100, d / 2 + 0.030), (0.108, d / 2 + 0.024), (0.108, d / 2)], color, z=s, unten=False)
        for a in (-1, 1):                                     # Sockelklötze
            p.box("lack", (a * (x + 0.055), 0.075, z + s * 0.016), (0.118, 0.15, 0.036), color, bevel=0.004)
    # Falz, an dem das Blatt anschlägt
    if tuerseite:
        z0 = tuerseite * (d / 2 - 0.062)
        for a in (-1, 1):
            p.box("lack", (a * (x - 0.005), h / 2 - t / 2, z0), (0.012, h - t, 0.022), color, bevel=0.002)
        p.box("lack", (0, h - t - 0.005, z0), (2 * x, 0.012, 0.022), color, bevel=0.002)
    p.tint = False
    p.box("eiche", (0, 0.005, 0), (2 * x, 0.010, d + 0.02), "#7d5a3c", bevel=0.004)      # Schwelle
    return p


def leiste(name, h, t, color, mat="lack", stein=False):
    """1 m Fußleiste, Rücken bei z = 0; wird beim Aufstellen in x gestreckt."""
    p = Shop(name, ground=False, ao=0.0)
    p.wear = 0.25
    p.tint = True
    if stein:
        prof = [(0, t), (h - 0.012, t), *[(h - 0.012 + 0.012 * math.sin(a), t - 0.008 * (1 - math.cos(a))) for a in np.linspace(0.3, 1.57, 4)], (h, 0)]
    else:
        prof = [(0, t), (h * 0.62, t), (h * 0.66, t - 0.003), (h * 0.70, t - 0.003), *[(h * 0.72 + h * 0.28 * math.sin(a), 0.004 + (t - 0.006) * math.cos(a)) for a in np.linspace(0, 1.4, 5)], (h, 0)]
    pos, nrm, tri = [], [], []
    for (y0, z0), (y1, z1) in zip(prof, prof[1:]):
        n = np.array([0, z0 - z1, y1 - y0])
        n = n / np.linalg.norm(n)
        k = len(pos)
        pos += [(-0.5, y0, z0), (0.5, y0, z0), (0.5, y1, z1), (-0.5, y1, z1)]
        nrm += [n] * 4
        tri += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    p.add(mat, pos, nrm, tri, color)
    for s in (-1, 1):
        poly = [(0, 0)] + prof
        pts = [(s * 0.5, y, z) for y, z in poly]
        p.add(mat, pts, [(s, 0, 0)] * len(pts), [(0, i, i + 1) for i in range(1, len(pts) - 1)], color)
    return p


# ------------------------------------------------------------------------------------------------ Fenster
def fensterbank():
    """1 m Innenbank mit gerundeter Vorderkante, 0,26 tief; Oberkante y = 0, Wand bei z = 0, vorn +z. In x strecken."""
    p = Shop("bau_bank", ground=False, ao=0.05)
    p.wear = 0.2
    p.box("lack", (0, -0.016, 0.045), (1.0, 0.032, 0.33), WEISS, bevel=0.008, n=2)
    p.box("lack", (0, -0.045, 0.165), (0.99, 0.030, 0.022), WEISS, bevel=0.004)
    return p


def olive():
    """Fenstergriff auf Rosette, z = 0 am Rahmen."""
    p = Shop("bau_olive", ground=False, ao=0.02)
    p.plate("alu", rrect(0.030, 0.072, 0.012, q=4), 0, 0.007, "#c4c5c4", bevel=0.002)
    p.lathe("alu", [(0.010, 0), (0.009, 0.030), (0, 0.030)], "#c4c5c4", seg=12, axis="z", center=(0, 0, 0.006))
    p.tube("alu", [(0, 0.006, 0.030), (0, -0.004, 0.036), (0, -0.03, 0.038), (0, -0.085, 0.040), (0, -0.115, 0.036)], [0.0095, 0.0095, 0.0085, 0.0095, 0.008], "#c4c5c4", sides=10, flat=0.75)
    return p


# ------------------------------------------------------------------------------------------------ Schalter und Dosen
def schalter(name, dose=False):
    p = Shop(name, ground=False, ao=0.02)
    p.wear = 0.1
    w = 0.081
    p.plate("plastik", rrect(w, w, 0.006, q=4), 0, 0.009, "#e8e5dc", bevel=0.003)
    if dose:
        p.lathe("plastik", [(0.030, 0.0092), (0.030, 0.0105), (0.0205, 0.0105), (0.0195, 0.0095), (0.0195, 0.0008), (0, 0.0008)], "#e2dfd6", seg=24, axis="z")
        for x in (-0.0095, 0.0095):
            p.lathe("matt", [(0.0026, 0.0010), (0, 0.0010)], "#141414", seg=8, axis="z", center=(x, 0, 0))
        for s in (-1, 1):
            p.box("chrom", (0, s * 0.0178, 0.005), (0.006, 0.003, 0.009), SILBER, bevel=0.0005)
        p.solids = []
    else:
        p.place((0, 0, 0.0105), rot(0, -3.2))
        p.box("plastik", (0, 0, 0), (0.062, 0.062, 0.008), "#eeebe3", bevel=0.0024, n=2)
        p.place()
    return p


# ------------------------------------------------------------------------------------------------ Treppenhaus
STUFE = (1.30, 0.25, 0.18)      # Breite, Auftritt, Steigung (HomeBuilder.stairs)


def stufe():
    """Trittplatte: Vorderkante z = 0 (vorn +z), Oberkante y = 0, 1,30 breit, mit eingelegter Gummikante."""
    p = Shop("bau_stufe", ground=False, ao=0.10, split=0.35)
    p.wear = 0.3
    w, a, _ = STUFE
    prof = [(0, -a), (0, 0.012)] + [(-0.019 + 0.019 * math.cos(t), 0.012 + 0.019 * math.sin(t)) for t in np.linspace(0.25, 2.9, 7)] + [(-0.038, 0.006), (-0.038, -0.03)]
    pos, nrm, tri = [], [], []
    for i, ((y0, z0), (y1, z1)) in enumerate(zip(prof, prof[1:])):
        n = np.array([0, z1 - z0, -(y1 - y0)])
        n = n / np.linalg.norm(n)
        k = len(pos)
        pos += [(-w / 2, y0, z0), (w / 2, y0, z0), (w / 2, y1, z1), (-w / 2, y1, z1)]
        nrm += [n] * 4
        tri += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    p.add("terrazzo", pos, nrm, tri, "#a29a8c")
    for s in (-1, 1):
        pts = [(s * w / 2, y, z) for y, z in prof]
        p.add("terrazzo", pts, [(s, 0, 0)] * len(pts), [(0, i, i + 1) for i in range(1, len(pts) - 1)], "#a29a8c")
    p.box("gummi", (0, 0.0008, -0.022), (w - 0.10, 0.0030, 0.034), "#3a3734", bevel=0.001)
    for z in (-0.031, -0.022, -0.013):
        p.box("gummi", (0, 0.0026, z), (w - 0.10, 0.0016, 0.0035), "#2c2a28", bevel=0)
    return p


def wange():
    """Seitliche Wange der Treppe mit Deckleiste: Ursprung unten am Anfang der ersten Stufe, Treppe steigt nach −z. Dicke in x von 0 bis 0,03."""
    p = Shop("bau_wange", ground=False, ao=0.12, split=0.4)
    p.wear = 0.25
    a, s, n = STUFE[1], STUFE[2], 10
    y1, z1, ende = n * s, n * a, 4.10                          # Podest bis zur Wand (z −6,0)
    oben = lambda z: s * (z / a) + 0.235
    poly = [(0.0, 0.0), (ende, 0.0), (ende, y1 + 0.06), (z1 - 0.22, y1 + 0.06), (z1 - 0.25, oben(z1 - 0.25)), (0.0, oben(0.0))]
    p.place((0, 0, 0), rot(90))                               # x der Platte = −z des Hauses, Dicke in +x
    p.plate("matt", poly, 0.0, 0.030, "#b7a982", bevel=0.003)
    p.place()
    # Deckleiste obenauf, Fußleiste unten
    pfad = [(0.015, oben(0.0) + 0.004, 0.012), (0.015, oben(z1 - 0.25) + 0.004, -(z1 - 0.25)), (0.015, y1 + 0.066, -(z1 - 0.215)), (0.015, y1 + 0.066, -ende)]
    p.tube("lack", pfad, 0.023, "#6b5a47", sides=8, flat=0.5)
    p.box("lack", (0.034, 0.06, -ende / 2), (0.010, 0.12, ende), "#6b5a47", bevel=0.003)
    return p


def gelaender():
    """Geländer auf der Wange (gleicher Ursprung): Stäbe mit Knoten, Untergurt, Handlauf aus Holz, unten Schnecke um den Anfangsstab."""
    p = Shop("bau_gelaender", ground=False, ao=0.05)
    p.wear = 0.25
    a, s, n = STUFE[1], STUFE[2], 10
    y1, z1, ende = n * s, n * a, 4.08
    x = 0.015
    gurt = lambda z: s * (z / a) + 0.235
    lauf = lambda z: gurt(z) + 0.72
    knoten = [(0, 0), (0.0065, 0.002), (0.011, 0.012), (0.0125, 0.020), (0.011, 0.028), (0.0065, 0.038), (0, 0.040)]

    def stab(z, y0, y2, zier):
        p.rod("eisen", (x, y0, -z), (x, y2, -z), 0.0072, EISEN, sides=6, cap=False)
        if zier:
            m = y0 + (y2 - y0) * 0.56
            p.lathe("eisen", knoten, EISEN, seg=8, center=(x, m, -z))
            for q in (-1, 1):                                # Schnörkel links und rechts vom Knoten
                pts = [(x, m + 0.02 + 0.13 * math.cos(t) * (1 - t / 12), -z + q * (0.036 * math.sin(t) * (1 - t / 9))) for t in np.linspace(0.15, 5.4, 13)]
                p.tube("eisen", pts, 0.0042, EISEN, sides=5)

    k = 0
    z = 0.10
    while z < z1 - 0.15:
        stab(z, gurt(z) - 0.005, lauf(z), k % 4 == 2)
        z += 0.125
        k += 1
    zp = z1 - 0.10
    while zp < ende - 0.03:
        stab(zp, y1 + 0.06, y1 + 0.99, k % 4 == 2)
        zp += 0.125
        k += 1
    # Anfangsstab: gegossener Pfosten mit Kugel
    p.lathe("eisen", [(0.036, 0.0), (0.036, 0.020), (0.026, 0.032), (0.022, 0.10), (0.028, 0.115), (0.022, 0.13), (0.017, 0.22), (0.015, 0.60), (0.018, 0.80), (0.026, 0.815), (0.018, 0.83), (0.016, 0.925), (0.0, 0.925)],
            EISEN, seg=16, center=(x, gurt(0.02) - 0.004, -0.02))
    # Handlauf: Buche dunkel gebeizt, unten in einer Schnecke auslaufend
    c = (lauf(0.0) - 0.012, 0.055)
    pts = [(x + 0.055 + r * math.cos(t), c[0] - 0.004, c[1] - 0.045 + r * math.sin(t)) for t, r in zip(np.linspace(-4.2, 3.14, 12), np.linspace(0.012, 0.055, 12))]
    pts += [(x, lauf(0.06), -0.06), (x, lauf(0.25), -0.25), (x, lauf(z1 - 0.30), -(z1 - 0.30)), (x, y1 + 0.975, -(z1 - 0.18)), (x, y1 + 1.0, -(z1 - 0.06)), (x, y1 + 1.0, -ende)]
    p.wear = 0.35
    p.tube("nussbaum", pts, 0.0255, "#5d3a26", sides=12, flat=0.82)
    return p


def briefkasten(k):
    """Kasten aus Blech, Rücken bei z = 0: Klappe mit Schlitz, Tür, Schloss, Schildchen."""
    p = Shop(f"bau_briefkasten{k}", ground=False, ao=0.05)
    p.wear = 0.35
    w, h, d = 0.310, 0.282, 0.125
    c = "#a7aaa9"
    p.box("blech", (0, 0, d / 2), (w, h, d), c, bevel=0.005, n=2)
    p.box("matt", (0, 0.078, d - 0.0005), (w - 0.040, 0.040, 0.003), "#17181a", bevel=0)
    p.place((0, 0.100, d + 0.002), rot(0, 7 if k != 3 else 24))
    p.box("blech", (0, -0.020, 0.002), (w - 0.030, 0.044, 0.0022), mix(c, "#ffffff", 0.12), bevel=0.0008)
    p.box("blech", (0, -0.041, 0.0035), (w - 0.030, 0.004, 0.006), mix(c, "#ffffff", 0.12), bevel=0.001)
    p.place()
    if k == 3:                                               # ein Prospekt schaut heraus
        p.place((0.03, 0.078, d - 0.02), rot(4, 10, 3))
        p.box("papier", (0, 0, 0.03), (0.15, 0.007, 0.10), "#d9d2bf", bevel=0.0015)
        p.box("papier", (0.004, 0.0055, 0.034), (0.145, 0.003, 0.10), "#b9574a", bevel=0.001)
        p.place()
    p.box("blech", (0, -0.042, d + 0.0010), (w - 0.026, 0.172, 0.0045), mix(c, "#ffffff", 0.05), bevel=0.0018)
    p.box("chrom", (-0.045, 0.012, d + 0.0040), (0.108, 0.036, 0.0025), SILBER, bevel=0.001)
    p.label(f"bau_schild{k}", (-0.045, 0.012, d + 0.0055), (0.100, 0.030))
    p.lathe("chrom", [(0.0095, 0), (0.0095, 0.004), (0.007, 0.006), (0, 0.006)], SILBER, seg=14, axis="z", center=(0.108, -0.035, d + 0.003))
    p.box("matt", (0.108, -0.035, d + 0.0092), (0.0018, 0.008, 0.0008), "#141414", bevel=0)
    for x in (-1, 1):                                        # Scharniere der Klappe
        p.rod("eisen", (x * 0.10 - 0.012, 0.1005, d + 0.002), (x * 0.10 + 0.012, 0.1005, d + 0.002), 0.0032, SILBER, sides=6)
    return p


def klingel():
    """Klingelplatte aus gebürstetem Stahl mit fünf Tasten und Sprechsieb."""
    p = Shop("bau_klingel", ground=False, ao=0.02)
    p.wear = 0.3
    p.plate("alu", rrect(0.125, 0.275, 0.008, q=4), 0, 0.012, "#b4b7b8", bevel=0.003)
    for i in range(5):
        y = 0.028 - i * 0.032
        p.box("chrom", (0.034, y, 0.0135), (0.020, 0.018, 0.006), SILBER, bevel=0.003, n=2)
        p.box("plastik", (-0.020, y, 0.0125), (0.072, 0.022, 0.003), "#d9d6cb", bevel=0.001)
        p.glow = 0.25
        p.label(f"bau_schild{(i + 1) % 6}", (-0.020, y, 0.0142), (0.066, 0.018))
        p.glow = 0.0
    for r in range(5):
        for c in range(9):
            p.lathe("matt", [(0.0021, 0.0122), (0, 0.0122)], "#101113", seg=6, axis="z", center=((c - 4) * 0.0085, 0.112 - r * 0.0095, 0))
    for x in (-1, 1):
        for y in (-1, 1):
            p.screw((x * 0.053, y * 0.128, 0.012), 0.0032)
    return p


def flurlampe(an):
    """Deckenlampe: Emaillering mit mattem Glas, y = 0 an der Decke."""
    p = Shop("bau_flurlampe_" + ("an" if an else "aus"), ground=False, ao=0.0)
    p.lathe("emaille", [(0.060, 0), (0.150, -0.012), (0.165, -0.030), (0.165, -0.042), (0.150, -0.044)], "#dad6c8", seg=32)
    p.glow = 0.55 if an else 0.0
    p.lathe("licht" if an else "keramik", [(0.152, -0.040), (0.150, -0.062), (0.132, -0.088), (0.095, -0.108), (0.045, -0.118), (0, -0.120)], "#f6dfb4", seg=32)
    p.glow = 0.0
    p.lathe("messing", [(0.012, -0.117), (0.012, -0.126), (0.006, -0.133), (0, -0.134)], MESSING, seg=12)
    p.marks["licht"] = (0, -0.16, 0)
    return p


def fussmatte():
    p = Shop("bau_fussmatte")
    p.box("gummi", (0, 0.005, 0), (0.72, 0.010, 0.42), "#26241f", bevel=0.003)
    p.box("papier", (0, 0.0135, 0), (0.70, 0.013, 0.40), "#6e5437", bevel=0.005)
    p.label("bau_kokos", (0, 0.0203, 0), (0.692, 0.392), turn=rot(0, -90))
    return p


def gummimatte():
    p = Shop("bau_gummimatte")
    p.box("gummi", (0, 0.009, 0), (0.95, 0.018, 0.50), "#2a2b2c", bevel=0.005, n=2)
    p.label("bau_ringe", (0, 0.0184, 0), (0.925, 0.475), turn=rot(0, -90))
    return p


def aushang():
    """Schwarzes Brett hinter Glas mit Putzplan und Zettel, z = 0 an der Wand."""
    p = Shop("bau_aushang", ground=False, ao=0.03)
    w, h = 0.46, 0.60
    p.box("karton", (0, 0, 0.008), (w - 0.01, h - 0.01, 0.012), "#b08a5c", bevel=0)
    rahmen(p, "lackholz", -w / 2 + 0.03, -h / 2 + 0.03, w / 2 - 0.03, h / 2 - 0.03, [(0, 0.012), (0, 0.022), (0.003, 0.026), (0.022, 0.028), (0.030, 0.022), (0.030, 0)], "#7b5a3e")
    p.place((-0.045, 0.03, 0.0148), rot(roll=1.5))
    p.label("bau_putzplan", (0, 0, 0), (0.21, 0.28))
    p.place((0.125, 0.15, 0.0150), rot(roll=-4))
    p.label("bau_zettel", (0, 0, 0), (0.105, 0.137))
    p.place()
    for x, y, c in ((-0.05, 0.16, "#b8332c"), (0.128, 0.208, "#2f5f9a")):
        p.lathe("plastik", [(0.0055, 0), (0.0055, 0.002), (0.0035, 0.004), (0.0048, 0.008), (0, 0.0095)], c, seg=10, axis="z", center=(x, y, 0.0148))
    p.alpha = 0.06
    return p


# ------------------------------------------------------------------------------------------------ Haustür und Tor
def riffel(p, x0, y0, x1, y1, z, color="#c9ae72", schritt=0.022, alpha=0.62):
    """Riffelglas: senkrechte Rippen als Glas, von beiden Seiten gleich."""
    p.alpha = alpha
    n = max(int(round((x1 - x0) / schritt)), 1)
    st = (x1 - x0) / n
    for s in (1, -1):
        pos, nrm, tri = [], [], []
        for i in range(n):
            for j, (u, h, a) in enumerate(((0, 0, -0.75), (0.5, 0.004, 0), (1, 0, 0.75))):
                for y in (y0, y1):
                    pos.append((x0 + (i + u) * st, y, z + s * (0.002 + h)))
                    nrm.append((math.sin(a), 0, s * math.cos(a)))
            k = i * 6
            tri += [(k, k + 2, k + 3), (k, k + 3, k + 1), (k + 2, k + 4, k + 5), (k + 2, k + 5, k + 3)]
        p.add("glas", pos, nrm, tri, color)


def haustuer(name, w, gang=True):
    """Flügel der Haustür: Eiche dunkel gebeizt, zwei hohe Felder Riffelglas, unten Füllung mit Trittblech. Angel im Ursprung, Blatt nach +x."""
    h, d = 2.21, 0.050
    p = Shop(name, ground=False, ao=0.10, split=0.4)
    p.wear = 0.3
    c = BRAUN
    f = 0.105
    for x in (f / 2, w - f / 2):
        p.box("lackholz", (x, h / 2, 0), (f, h, d), c, bevel=0.003)
    for y0, y1 in ((0, 0.20), (0.62, 0.74), (1.40, 1.47), (h - 0.11, h)):
        p.box("lackholz", (w / 2, (y0 + y1) / 2, 0), (w - 2 * f + 0.004, y1 - y0, d - 0.001), c, bevel=0.003)
    p.box("lackholz", (w / 2, 0.41, 0), (w - 2 * f, 0.42, 0.020), c, bevel=0)
    for s in (1, -1):
        fx0, fx1 = f, w - f
        rahmen(p, "lackholz", fx0, 0.20, fx1, 0.62, [(-0.075, 0.018), (-0.070, 0.018), (-0.040, 0.010), (-0.028, 0.010), *bogen(-0.028, 0.012, -0.006, 0.026, 3), (0.003, 0.0265)], mix(c, "#7a5a40", 0.18), z=s)
        q = [(fx0 + 0.075, 0.275), (fx1 - 0.075, 0.275), (fx1 - 0.075, 0.545), (fx0 + 0.075, 0.545)]
        if fx1 - fx0 > 0.17:
            p.add("lackholz", [(x, y, s * 0.018) for x, y in q], [(0, 0, s)] * 4, [(0, 1, 2), (0, 2, 3)], mix(c, "#7a5a40", 0.12))
        for y0, y1 in ((0.74, 1.40), (1.47, h - 0.11)):       # Glasleisten
            rahmen(p, "lackholz", fx0, y0, fx1, y1, [(-0.016, 0.004), (-0.014, 0.012), (-0.004, 0.022), (0.002, 0.0255)], mix(c, "#7a5a40", 0.18), z=s)
    for y0, y1 in ((0.74, 1.40), (1.47, h - 0.11)):
        riffel(p, f + 0.004, y0 + 0.004, w - f - 0.004, y1 - 0.004, 0)
    if gang:
        p.box("messing", (w / 2, 0.095, 0.0262), (w - 0.06, 0.15, 0.0015), MESSING, bevel=0.0005)      # Trittblech außen
        garnitur(p, w - 0.050, 1.08, d, metall="messing", color=MESSING)
        band(p, h, 0.0, "messing", MESSING)
        # Türschließer innen oben
        p.box("alu", (0.20, h - 0.055, -0.0495), (0.23, 0.058, 0.050), "#8b8d8e", bevel=0.006, n=2)
        p.tube("eisen", [(0.24, h - 0.024, -0.058), (0.24, h - 0.014, -0.060), (0.10, h - 0.013, -0.062), (0.02, h - 0.013, -0.052)], 0.006, "#6d7073", sides=6)
        p.label("bau_zettel", (w / 2, 1.72, -0.0070), (0.10, 0.13), turn=rot(180, 0, 3))
    return p


def hausrahmen():
    """Fester Rahmen der Haustür mit Oberlicht: Öffnung 1,50 breit, unten Mitte im Ursprung. Bogen darüber deckt die Mauer ab."""
    p = Shop("bau_hausrahmen", ground=False, ao=0.12, split=0.5)
    p.wear = 0.3
    c, w = BRAUN, 1.50
    top = 2.69
    for s in (-1, 1):
        p.box("lackholz", (s * (w / 2 - 0.020), top / 2, 0), (0.045, top, 0.095), c, bevel=0.004)
    p.box("lackholz", (0, 2.268, 0), (w, 0.090, 0.090), c, bevel=0.008, n=2)
    p.box("lackholz", (0, 2.325, 0.012), (w, 0.022, 0.110), mix(c, "#7a5a40", 0.18), bevel=0.005)
    p.box("lackholz", (0, top - 0.055, 0), (w, 0.20, 0.080), c, bevel=0.004)
    p.box("lackholz", (0, 2.43, 0), (0.045, 0.21, 0.060), c, bevel=0.004)
    for s in (-1, 1):
        x0, x1 = (0.0225, w / 2 - 0.043) if s > 0 else (-w / 2 + 0.043, -0.0225)
        for q in (1, -1):
            rahmen(p, "lackholz", x0, 2.336, x1, 2.535, [(-0.014, 0.004), (-0.003, 0.020), (0.002, 0.028)], mix(c, "#7a5a40", 0.18), z=q)
        riffel(p, x0 + 0.002, 2.337, x1 - 0.002, 2.534, 0)
    return p


def tor(name, w, fuss):
    """Torflügel: Blech im Winkelrahmen, Sicken, Bänder, unten etwas Rost. Angel im Ursprung, Blatt nach +x, Straße = −z."""
    h = 2.44
    p = Shop(name, ground=False, ao=0.0)
    p.wear = 0.55
    c = TOR
    p.box("blech", (w / 2, h / 2, 0), (w - 0.02, h - 0.02, 0.006), c, bevel=0)
    d = mix(c, "#2c3238", 0.14)
    for s in (1, -1):                                        # Winkel ringsum auf beiden Seiten, Riegel in Hüfthöhe
        z = s * 0.018
        for x in (0.030, w - 0.030):
            p.box("blech", (x, h / 2, z), (0.045, h, 0.030), d, bevel=0.003)
        for y in (0.030, h - 0.030):
            p.box("blech", (w / 2, y, z), (w - 0.10, 0.045, 0.028), d, bevel=0.003)
        p.box("blech", (w / 2, 0.86, s * 0.009), (w - 0.10, 0.030, 0.012), d, bevel=0.003)
    rng = seed(name)
    for i in range(9 if fuss else 14):                       # Rost nur an der Unterkante
        r = rng.uniform(0.006, 0.020)
        x = rng.uniform(0.07, w - 0.07)
        s = -1 if rng.random() < 0.6 else 1
        p.box("matt", (x, 0.053 + r * 0.25, s * 0.0325), (r * 2.2, r * 0.7, 0.0012), mix("#7a4a30", c, rng.uniform(0, 0.35)), bevel=0)
    for y in (0.30, 1.22, h - 0.30):
        p.lathe("eisen", [(0, -0.09), (0.016, -0.088), (0.019, -0.08), (0.019, -0.003), (0.015, -0.001), (0.015, 0.001), (0.019, 0.003), (0.019, 0.08), (0.016, 0.088), (0, 0.09)], "#565f66", seg=12, center=(0, y, 0))
        p.box("eisen", (0.055, y, 0.036), (0.10, 0.045, 0.006), "#565f66", bevel=0.002)
        p.box("eisen", (0.055, y, -0.036), (0.10, 0.045, 0.006), "#565f66", bevel=0.002)
        for x in (0.045, 0.085):
            for s in (1, -1):
                p.lathe("eisen", [(0.007, 0), (0.006, 0.004), (0, 0.005)], "#6a737a", seg=8, axis="z" , center=(x, y, 0.0385)) if s > 0 else None
    if fuss:
        garnitur(p, w - 0.055, 1.08, 0.066, metall="alu", color="#b9b8b0")
        p.lathe("messing", [(0.012, 0.0), (0.012, 0.006), (0, 0.006)], MESSING, seg=14, axis="z", center=(w - 0.055, 0.92, 0.034))
    else:
        # Dieser Flügel steht um 180° gedreht in der Angel: Straße = +z
        x = w * 0.58
        p.box("blech", (x, 1.72, 0.0125), (0.34, 0.285, 0.004), "#dcdad2", bevel=0.001)
        for a in (-0.15, 0.15):
            p.box("blech", (x + a, 1.72, 0.0075), (0.03, 0.24, 0.008), c, bevel=0)
        p.label("bau_ausfahrt", (x, 1.72, 0.0150), (0.33, 0.278))
        for a in (-0.158, 0.158):
            for b in (-0.13, 0.13):
                p.screw((x + a, 1.72 + b, 0.0146), 0.0035)
        p.rod("eisen", (w - 0.030, 0.012, -0.046), (w - 0.030, 0.64, -0.046), 0.009, "#6d7276", sides=8)      # Bodenriegel
        for y in (0.10, 0.34, 0.56):
            p.box("eisen", (w - 0.030, y, -0.044), (0.040, 0.030, 0.024), "#565f66", bevel=0.003)
        p.tube("eisen", [(w - 0.030, 0.62, -0.050), (w - 0.034, 0.63, -0.075), (w - 0.06, 0.63, -0.085)], 0.007, "#6d7276", sides=8)
    return p


from functools import partial as _f  # noqa: E402

BUILD = [
    _f(tuer_altbau, "bau_tuer_wohnung", 0.906, 2.09, FLUR, "messing", MESSING, True),
    _f(tuer_altbau, "bau_tuer_kueche", 0.806, 2.07, WEISS, "chrom", "#c3c6c8"),
    tuer_bad,
    _f(tuer_altbau, "bau_tuer_nachbar", 0.86, 2.02, FLUR, "messing", MESSING, True, False),
    _f(zarge, "bau_zarge_wohnung", 0.95, 2.12, 0.47, FLUR, 0), _f(zarge, "bau_zarge_kueche", 0.85, 2.10, 0.17, WEISS, 0), _f(zarge, "bau_zarge_bad", 0.75, 2.05, 0.17, CREME, 0),
    _f(zarge, "bau_zarge_nachbar", 0.90, 2.05, 0.06, FLUR, 0),
    _f(leiste, "bau_leiste", 0.12, 0.018, WEISS), _f(leiste, "bau_sockel", 0.14, 0.014, "#7d766b", "terrazzo", True),
    fensterbank, olive, _f(schalter, "bau_schalter"), _f(schalter, "bau_dose", True),
    klingel, _f(flurlampe, True), _f(flurlampe, False), fussmatte, gummimatte, aushang,
    *[_f(briefkasten, k) for k in range(6)],
    _f(haustuer, "bau_haustuer", 0.90), _f(haustuer, "bau_haustuer_fest", 0.52, False), hausrahmen, _f(tor, "bau_tor_fuss", 1.31, True), _f(tor, "bau_tor_breit", 1.31, False),
]
