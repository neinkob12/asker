"""Schrankwand des Zimmers (Auftrag 67): Kommode mit Fläschchen, Spiegel, Kleiderschrank mit Inhalt, obenauf Fernseher, Säge und Koffer, davor
Klappstühle, daneben der Tritt. Aufteilung und Farben wie in der Fassung nach dem Video des Spielers, nichts dazuerfinden."""
import math
from functools import partial

import numpy as np
from shapely.geometry import Polygon

from home_zimmer_bett import brett
from home_zimmer_stoff import am_buegel, bogen, gelegt, gitter, loft
from shopkit import Shop, mix, rot, rrect, seed

HOLZW, SCHWARZ = "#e6e3dc", "#1e1e20"


def cells(s):
    # Spiegelbild: unscharfe Wand, heller Streifen vom Fenster, unten die Dielen
    from PIL import Image, ImageDraw, ImageFilter
    im = Image.new("RGB", (224, 640), "#a9acab")
    d = ImageDraw.Draw(im)
    for y in range(640):
        t = y / 640
        a, b, k = ((176, 181, 184), (150, 150, 148), t / 0.8) if t < 0.8 else ((112, 90, 80), (92, 70, 60), (t - 0.8) / 0.2)
        d.line((0, y, 224, y), fill=tuple(int(u + (v - u) * k) for u, v in zip(a, b)))
    d.rectangle((118, -20, 176, 520), fill="#cdd5da")
    im = im.filter(ImageFilter.GaussianBlur(14))
    g = Image.new("L", im.size, 0)
    dd = ImageDraw.Draw(g)
    dd.polygon([(-40, 330), (224, 60), (224, 150), (-40, 420)], fill=40)
    dd.polygon([(-40, 450), (224, 180), (224, 200), (-40, 470)], fill=30)
    im.paste(Image.new("RGB", im.size, "#eef3f6"), (0, 0), g.filter(ImageFilter.GaussianBlur(5)))
    s.put("wz_spiegel", im)


def griff(p, x, y, z, l=0.14, r=0.0055, farbe="#b4b8bc"):
    """Senkrechter Griff auf zwei Stielen, Montagefläche bei z."""
    p.rod("stahl", (x, y - l / 2, z + 0.024), (x, y + l / 2, z + 0.024), r, farbe, sides=10)
    for s in (-1, 1):
        p.rod("stahl", (x, y + s * l * 0.36, z - 0.001), (x, y + s * l * 0.36, z + 0.024), r * 0.8, farbe, sides=8)


def kommode():
    """Vier glatte Schubladen."""
    p = Shop("wz_kommode", ao=0.12)
    p.wear = 0.2
    W, H, D, t = 0.52, 0.66, 0.38, 0.018
    for s in (-1, 1):
        p.box("lack", (s * (W / 2 - t / 2), (H - t) / 2, -0.004), (t, H - t, D - 0.018), HOLZW, bevel=0.0015)
    p.box("lack", (0, H - t / 2, 0), (W, t, D), HOLZW, bevel=0.003, n=2)
    p.box("matt", (0, H / 2, 0), (W - 2 * t, H - 2 * t, D - 0.05), "#55534e", n=0)
    for i in range(4):
        brett(p, "lack", (0, 0.1005 + i * 0.158 - 0.004 * i, D / 2 - 0.005), (W - 0.036, 0.1505, 0.018), HOLZW, 7, 3, bevel=0.002)
    p.solid((0, 0.35, 0), (W, 0.7, D))
    return p


def kram():
    """Sieben Fläschchen und Dosen in einer lockeren Reihe, y = 0 ist die Platte der Kommode."""
    p = Shop("wz_kommode_kram", ao=0.03)
    p.wear = 0.0
    rot_, creme, blau = "#a8404a", "#d6cb9e", "#5c7c96"
    for i, (c, h, z, art) in enumerate(((SCHWARZ, 0.15, 0.03, 0), (rot_, 0.09, 0.09, 1), (creme, 0.12, 0.02, 2), (blau, 0.15, 0.07, 0), (SCHWARZ, 0.075, 0.11, 1), (rot_, 0.13, 0.03, 2), (creme, 0.10, 0.08, 1))):
        at, k = (-0.2 + i * 0.065, 0, z), mix(c, "#ffffff", 0.18) if c == SCHWARZ else mix(c, "#000000", 0.30)
        if art == 0:                                                        # Sprühdose mit Kappe
            p.lathe("lack", [(0.0215, 0), (0.0225, 0.002), (0.0225, h - 0.045), (0.0195, h - 0.036)], c, seg=18, center=at)
            p.lathe("plastik", [(0.0205, h - 0.037), (0.0205, h - 0.004), (0.018, h), (0, h)], k, seg=18, center=at)
        elif art == 1:                                                      # Tiegel oder kurze Flasche mit Schraubdeckel
            p.lathe("plastik", [(0.020, 0), (0.0225, 0.002), (0.0225, h - 0.034), (0.016, h - 0.024), (0.012, h - 0.022)], c, seg=18, center=at)
            p.lathe("plastik", [(0.0135, h - 0.023), (0.0135, h - 0.002), (0.012, h), (0, h)], k, seg=16, center=at)
        else:                                                               # Flakon mit langem Hals
            p.lathe("keramik", [(0.018, 0), (0.021, 0.003), (0.021, h * 0.55), (0.009, h * 0.70), (0.008, h * 0.80)], c, seg=18, center=at)
            p.lathe("chrom", [(0.0105, h * 0.78), (0.0105, h - 0.002), (0.009, h), (0, h)], "#b9bdc0", seg=14, center=at)
    return p


def spiegel():
    """Hoher Spiegel mit schwarzem Rahmen, steht auf der Kommode und lehnt oben an der Wand. Ursprung: unten Mitte, z = 0 ist die Wand."""
    p = Shop("wz_spiegel", ao=0.0)
    p.wear = 0.1
    w, h, t, a = 0.46, 1.24, 0.024, 4.6
    p.place((0, 0.0009, h * math.sin(math.radians(a)) + 0.0125), rot(0, -a))
    p.plate("lack", rrect(w, h, 0.006, (0, h / 2)).difference(rrect(w - 0.056, h - 0.056, 0.003, (0, h / 2))), -t / 2, t / 2, "#1f1f21", bevel=0.003)
    p.box("matt", (0, h / 2, -0.004), (w - 0.05, h - 0.05, 0.010), "#2a2a2c", n=0)
    p.label("wz_spiegel", (0, h / 2, 0.0045), (w - 0.052, h - 0.052), mat="chrom")
    p.place()
    return p


def schrank():
    """2,36 × 2,08 × 0,55. Zwei große glatte Türen, rechts ein offenes Fach (x 0,74 bis 1,16); die schmale Tür ist ganz zur Seite geschwenkt."""
    p = Shop("wz_schrank", ao=0.20)
    p.wear = 0.2
    H, t = 2.08, 0.018
    z0, z1 = -0.274, 0.255
    dz, mz = z1 - z0, (z0 + z1) / 2
    for x in (-1.171, 0.729, 1.171):
        p.box("lack", (x, H / 2, mz), (t, H, dz), HOLZW, bevel=0.0012)
        g, tri = gitter(5, 14)                                              # Seitenflächen mit weichem Verlauf der Verdeckung
        for s in (-1, 1) if x > 0 else (-1,):
            q = np.column_stack([np.full(len(g), x + s * (t / 2 + 0.0004)), 0.004 + g[:, 1] * (H - 0.008), z0 + 0.003 + g[:, 0] * (dz - 0.006)])
            p.add("lack", q, [(s, 0, 0)] * len(g), tri, HOLZW)
    p.box("lack", (0, H - t / 2, mz), (2.324, t, dz), HOLZW, bevel=0.0012)
    p.box("matt", (0, H / 2, z0 + 0.004), (2.324, H - 0.03, 0.006), "#c4c1b9", n=0)
    p.box("matt", (-0.221, H / 2, mz), (1.88, H - 0.04, dz - 0.02), "#55534e", n=0)      # hinter den Türen: dunkle Fuge
    for cx in (-0.7005, 0.2445):                                            # 4 mm Fuge
        brett(p, "lack", (cx, H / 2, z1 + 0.0105), (0.939, H - 0.030, 0.018), HOLZW, 9, 16, bevel=0.002)
    for x in (-0.288, -0.161):
        griff(p, x, 1.05, z1 + 0.0195)
    for y in (0.05, 0.42, 1.0):
        p.box("lack", (0.95, y, mz - 0.004), (0.424, t, dz - 0.012), HOLZW, bevel=0.0015)
    for x, s in ((0.7385, 1), (1.1615, -1)):
        p.lathe("chrom", [(0.021, 0), (0.021, 0.004), (0.0145, 0.006), (0.0145, 0.012)] if s > 0 else [(0.0145, -0.012), (0.0145, -0.006), (0.021, -0.004), (0.021, 0)], "#c2c6ca", seg=16, axis="x", center=(x, 1.93, 0))
    p.rod("chrom", (0.739, 1.93, 0), (1.161, 1.93, 0), 0.012, "#c2c6ca", sides=14)
    th = rot(-math.degrees(1.75))                                           # schmale Tür neben der Seitenwand, drei Bänder
    p.place((1.187, 0, 0.262), th)
    brett(p, "lack", (-0.213, H / 2, 0), (0.420, H - 0.030, 0.018), HOLZW, 5, 12, bevel=0.002)
    p.place()
    for y in (0.22, 1.04, 1.86):
        p.box("stahl", (1.182, y, 0.236), (0.012, 0.050, 0.044), "#a3a7ab", bevel=0.002)
        p.lathe("stahl", [(0.0055, -0.027), (0.0055, 0.027)], "#8f9397", seg=10, center=(1.188, y, 0.258))
    p.solid((0, H / 2, 0), (2.36, H, 0.53))
    return p


def tasche():
    """Schwarze Sporttasche, 0,36 breit, liegt auf y = 0."""
    b = Shop("wz_tasche")
    b.wear = 0.0
    n, rings = 22, []
    for u in (-1, -0.985, -0.93, -0.6, -0.2, 0.2, 0.6, 0.93, 0.985, 1):
        k = 1 - 0.12 * max(abs(u) - 0.9, 0) / 0.1
        rings.append([(u * 0.18, 0.115 + (0.115 + (0.006 * math.sin(u * 7 + 1) if math.sin(a) > 0 else 0)) * k * math.copysign(abs(math.sin(a)) ** 0.75, math.sin(a)),
                       0.150 * k * math.copysign(abs(math.cos(a)) ** 0.75, math.cos(a))) for a in np.linspace(0, math.tau, n, endpoint=False)])
    loft(b, "stoff", rings, "#232427", (True, True))
    b.box("stoff", (0, 0.2285, 0), (0.33, 0.008, 0.026), "#141416", bevel=0.002)
    b.box("chrom", (0, 0.2328, 0), (0.31, 0.0016, 0.006), "#74777b", n=0)
    for s in (-1, 1):
        b.tube("stoff", bogen([(-0.075, 0.03, s * 0.1485), (-0.077, 0.13, s * 0.151), (-0.070, 0.200, s * 0.121), (-0.045, 0.256, s * 0.062), (0.045, 0.256, s * 0.062), (0.070, 0.200, s * 0.121), (0.077, 0.13, s * 0.151), (0.075, 0.03, s * 0.1485)], 4),
               0.011, "#303236", sides=6, flat=0.3)
    return b


def inhalt():
    """Kleider auf Bügeln, gefaltete Stapel, Sporttasche: gleicher Ursprung wie der Schrank."""
    p = Shop("wz_schrank_inhalt", ground=False, ao=0.10)
    p.wear = 0.0
    for i, (art, c, l) in enumerate((("hoodie", "#222225", 0.70), ("hemd", "#2c2f34", 0.76), ("shirt", "#2a2a2d", 0.70), ("hemd", "#414a57", 0.76), ("jacke", "#232326", 0.70), ("shirt", "#2e2a2c", 0.76))):
        q = Shop("wz_teil%d" % i)
        q.wear = 0.0
        am_buegel(q, art, c, "teil%d" % i, l)
        p.include(q, at=(0.79 + i * 0.066, 1.93, 0.005), turn=rot(90 + (-4, 3, -2, 5, -3, 4)[i]), scale=0.90)
    y, rng = 0.4295, seed("stapel")
    for i, (c, m, h) in enumerate((("#3a3a3d", "jeans", 0.056), ("#bd9a35", "strick", 0.058), ("#222225", "strick", 0.054), ("#a09f9c", "strick", 0.056), ("#33405c", "stoff_fein", 0.050))):
        gelegt(p, m, 0.335 - 0.008 * (i % 3), 0.335, h, c, (0.95 + rng.uniform(-0.006, 0.006), y, 0.02 + rng.uniform(-0.008, 0.008)), turn=rot(float(rng.uniform(-2.5, 2.5))), key="s%d" % i)
        y += h
    p.include(tasche(), at=(0.95, 0.0595, 0.02), turn=rot(2))
    return p


def fernseher():
    p = Shop("wz_fernseher", ao=0.08)
    p.wear = 0.1
    p.place((0, 0, 0), rot(0, -90))
    p.plate("lack", rrect(0.24, 0.18, 0.02), 0.0, 0.012, "#1b1b1d", bevel=0.003)
    p.place()
    p.box("plastik", (0, 0.055, 0), (0.05, 0.10, 0.034), "#1b1b1d", bevel=0.006)
    y = 0.33
    p.box("plastik", (0, y, 0.006), (0.82, 0.49, 0.024), "#1a1a1c", bevel=0.005, n=2)
    p.box("plastik", (0, y - 0.04, -0.014), (0.56, 0.30, 0.036), "#1e1e20", bevel=0.014, n=2)
    p.box("keramik", (0, y + 0.004, 0.0176), (0.79, 0.456, 0.0016), "#101216", n=0)
    return p


def saege():
    """Kappsäge, Bedienseite +z; das Sägeblatt steht in der y/z-Ebene. Gelb, schwarz und grau."""
    p = Shop("wz_kappsaege", ao=0.10)
    p.wear = 0.35
    gelb, grau, sw = "#cf9f1c", "#8d9195", "#1f1f21"
    for x in (-0.18, 0.18):
        for z in (-0.09, 0.09):
            p.lathe("gummi", [(0.012, 0), (0.012, 0.012)], sw, seg=10, center=(x, 0, z))
    p.box("eisen", (0, 0.028, 0), (0.40, 0.036, 0.23), grau, bevel=0.008, n=2)
    p.lathe("alu", [(0.104, 0.040), (0.108, 0.044), (0.108, 0.053), (0.106, 0.055), (0, 0.055)], "#b9bdc0", seg=32, center=(0, 0, 0.01))
    p.box("matt", (0, 0.0553, 0.03), (0.007, 0.0014, 0.17), "#17171a", n=0)
    for s in (-1, 1):                                                       # Anschlag
        p.box("alu", (s * 0.118, 0.080, -0.045), (0.160, 0.070, 0.014), "#aeb2b6", bevel=0.003)
    p.box("eisen", (0.0, 0.095, -0.088), (0.085, 0.110, 0.050), "#6d7175", bevel=0.010, n=2)
    p.rod("stahl", (-0.055, 0.150, -0.093), (0.055, 0.150, -0.093), 0.016, "#9a9ea2", sides=16)
    p.box("eisen", (0.028, 0.175, -0.055), (0.034, 0.055, 0.120), "#6d7175", bevel=0.010, turn=rot(0, -18))
    c = np.array((0.0, 0.180, 0.030))
    zahn = []
    for k in range(40):
        a = math.tau * k / 40
        zahn += [(0.1035 * math.cos(a), 0.1035 * math.sin(a)), (0.1090 * math.cos(a + 0.05), 0.1090 * math.sin(a + 0.05))]
    p.place(c, rot(90))
    p.plate("stahl", Polygon(zahn), -0.0012, 0.0012, "#c0c4c8")
    p.lathe("stahl", [(0.022, 0.001), (0.022, 0.006), (0.010, 0.009), (0, 0.009)], "#8f9397", seg=14, axis="z")
    a = np.linspace(-0.25, math.pi + 0.55, 22)
    p.plate("lack", Polygon([(0.121 * math.cos(t), 0.121 * math.sin(t)) for t in a] + [(0.02 * math.cos(t), 0.02 * math.sin(t)) for t in a[::-1]]), -0.030, 0.026, gelb, bevel=0.008)
    p.place()
    p.lathe("plastik", [(0, 0.140), (0.036, 0.140), (0.044, 0.130), (0.044, 0.040), (0.050, 0.030), (0.050, 0.016)], sw, seg=24, axis="x", center=c + (0.0, 0.012, -0.004))
    q = bogen([c + (0.004, 0.105, -0.035), c + (0.004, 0.150, -0.005), c + (0.004, 0.156, 0.060), c + (0.004, 0.125, 0.112), c + (0.004, 0.072, 0.098)], 4)
    p.tube("gummi", q, 0.0155, sw, sides=10)
    return p


def koffer():
    """Schwarzer Werkzeugkoffer mit gelbem Tragegriff."""
    p = Shop("wz_werkzeugkoffer", ao=0.06)
    p.wear = 0.35
    sw, gelb = "#26282b", "#cf9f1c"
    p.rbox("plastik", (0, 0.066, 0), (0.336, 0.132, 0.29), sw, bevel=0.012, n=2)
    p.rbox("plastik", (0, 0.167, 0), (0.34, 0.066, 0.30), "#2b2d30", bevel=0.014, n=2)
    for s in (-1, 1):
        p.box("plastik", (s * 0.105, 0.136, 0.1495), (0.044, 0.052, 0.009), sw, bevel=0.003)
        p.box("plastik", (s * 0.135, 0.205, 0), (0.022, 0.024, 0.036), sw, bevel=0.004)
    p.tube("plastik", bogen([(-0.135, 0.208, 0), (-0.120, 0.226, 0), (0, 0.229, 0), (0.120, 0.226, 0), (0.135, 0.208, 0)], 4), 0.015, gelb, sides=10, flat=0.7)
    return p


def lehnen(p, grad):
    """Kippt das fertige Modell nach hinten: Danach steht es auf y = 0 und lehnt mit seiner hintersten Stelle an der Ebene z = 0."""
    t = rot(0, -grad)
    neu = [it[0] @ t.T for items in p.parts.values() for it in items]
    dy, dz = min(q[:, 1].min() for q in neu), min(q[:, 2].min() for q in neu)
    for m, items in p.parts.items():
        p.parts[m] = [(it[0] @ t.T - (0, dy, dz), it[1] @ t.T, *it[2:]) for it in items]
    return p


def klappstuhl(name, farbe):
    """Zusammengeklappter Klappstuhl aus Rohr mit Platten für Sitz und Rücken, lehnt an z = 0."""
    p = Shop(name, ao=0.08)
    p.wear = 0.25
    rohr, b1, b2 = "#b9bdc1", 0.180, 0.155
    q = bogen([(-b1, 0.012, 0), (-b1, 0.5, 0), (-b1, 0.90, -0.004), (-b1 + 0.03, 0.965, -0.006), (0, 0.972, -0.006), (b1 - 0.03, 0.965, -0.006), (b1, 0.90, -0.004), (b1, 0.5, 0), (b1, 0.012, 0)], 4)
    p.tube("chrom", q, 0.0105, rohr, sides=10)
    q = bogen([(-b2, 0.012, 0.026), (-b2, 0.40, 0.024), (-b2, 0.62, 0.022)], 2)
    for s in (-1, 1):
        p.tube("chrom", q * (-s, 1, 1), 0.0095, rohr, sides=10)
        for x, z, r in ((s * b1, 0.0, 0.0105), (s * b2, 0.026, 0.0095)):
            p.lathe("gummi", [(0, 0), (r + 0.003, 0), (r + 0.004, 0.004), (r + 0.003, 0.028), (r, 0.030)], "#1c1c1e", seg=12, center=(x, 0, z))
        p.rod("chrom", (s * (b1 + 0.013), 0.44, 0.012), (s * (b2 - 0.012), 0.44, 0.012), 0.006, "#8f9397", sides=8)
        p.box("stahl", (s * 0.168, 0.60, 0.012), (0.006, 0.09, 0.034), "#9a9ea2", bevel=0.002)
    p.rod("chrom", (-b1, 0.05, 0), (b1, 0.05, 0), 0.007, rohr, sides=8)
    p.rod("chrom", (-b2, 0.05, 0.026), (b2, 0.05, 0.026), 0.007, rohr, sides=8)
    p.rod("chrom", (-b2, 0.62, 0.022), (b2, 0.62, 0.022), 0.0085, rohr, sides=8)
    p.place((0, 0.605, 0.039))
    p.plate("lack", rrect(0.350, 0.44, 0.030, q=5), -0.009, 0.009, farbe, bevel=0.003)
    p.place((0, 0.87, 0.012))
    p.plate("lack", rrect(0.350, 0.19, 0.030, q=5), -0.007, 0.007, farbe, bevel=0.0025)
    p.place()
    return lehnen(p, 5.6)


def tritt():
    """Weiß lackierter Tritthocker mit drei Stufen, oben ein Griffloch."""
    p = Shop("wz_tritt", ao=0.12)
    p.wear = 0.3

    def leiste(a, b, w=0.040, t=0.020):
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        p.rbox("lack", (a + b) / 2, (t, np.linalg.norm(d), w), HOLZW, bevel=0.003, turn=rot(0, math.degrees(math.atan2(d[2], d[1]))))
    for s in (-1, 1):
        x = s * 0.178
        leiste((x, 0.004, 0.205), (x, 0.640, -0.085))
        leiste((x, 0.004, -0.190), (x, 0.640, -0.150))
        for y, z in ((0.185, 0.125), (0.410, 0.020)):
            leiste((x - s * 0.0202, y, -0.172), (x - s * 0.0202, y, z), w=0.032)
    for y, z0, z1, loch in ((0.638, -0.205, -0.020, True), (0.418, -0.085, 0.100, False), (0.193, 0.015, 0.200, False)):
        um = rrect(0.40, z1 - z0, 0.012, (0, -(z0 + z1) / 2))
        if loch:
            um = um.difference(rrect(0.14, 0.035, 0.0165, (0, 0.1125), q=5))
        p.place((0, y, 0), rot(0, -90))
        p.plate("lack", um, 0.0, 0.024, HOLZW, bevel=0.004)
        p.place()
    p.solid((0, 0.33, 0), (0.38, 0.66, 0.36))
    return p


BUILD = [kommode, kram, spiegel, schrank, inhalt, fernseher, saege, koffer, tritt, partial(klappstuhl, "wz_klappstuhl_hell", "#e2dfd6"), partial(klappstuhl, "wz_klappstuhl_dunkel", "#232326")]
