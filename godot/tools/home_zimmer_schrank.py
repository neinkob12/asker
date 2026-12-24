"""Schrankwand des Zimmers (Auftrag 67): Kommode mit Kleinkram, Spiegel, dreitüriger Kleiderschrank mit Inhalt, obenauf Bildschirm und
Kappsäge, davor Klappstühle, daneben der Tritt. Maße, Aufteilung und Farben nach dem Video des Spielers: Nichts dazuerfinden."""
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


def kommode():
    """Drei glatte Schubladen ohne Griffe unter einer überstehenden Platte, 0,60 × 0,56 × 0,42."""
    p = Shop("wz_kommode", ao=0.12)
    p.wear = 0.2
    W, H, D, t = 0.60, 0.56, 0.42, 0.018
    for s in (-1, 1):
        p.box("lack", (s * (W / 2 - t / 2), (H - t) / 2, -0.004), (t, H - t, D - 0.022), HOLZW, bevel=0.0015)
    p.box("lack", (0, H - 0.011, 0), (W, 0.022, D), HOLZW, bevel=0.003, n=2)
    p.box("matt", (0, H / 2, 0), (W - 2 * t, H - 2 * t, D - 0.042), "#55534e", n=0)
    for i in range(3):
        brett(p, "lack", (0, 0.106 + i * 0.172, D / 2 - 0.012), (W - 0.040, 0.164, 0.018), HOLZW, 7, 3, bevel=0.002)
    p.box("lack", (0, 0.011, D / 2 - 0.03), (W - 2 * t, 0.020, 0.016), HOLZW, n=0)
    p.solid((0, H / 2, 0), (W, H, D))
    return p


def kram():
    """Auf der Kommode (y = 0 ist die Platte): weiße Waschtasche mit schwarzem Griff, Gläser, Tuben, Flakon."""
    p = Shop("wz_kommode_kram", ao=0.03)
    p.wear = 0.0
    c = (0.02, 0, 0.02)                                                     # Tasche: weich gerundet, Reißverschluss, zwei Bügel
    p.rbox("leder", (c[0], 0.052, c[2]), (0.165, 0.100, 0.085), "#dcd9d0", bevel=0.024, n=3)
    p.box("matt", (c[0], 0.1025, c[2]), (0.135, 0.003, 0.007), "#2a2a2c", n=0)
    p.box("leder", (c[0], 0.020, c[2]), (0.168, 0.010, 0.088), "#2a2a2c", bevel=0.004)
    for z in (-0.018, 0.018):
        p.tube("leder", bogen([(c[0] - 0.045, 0.094, c[2] + z * 1.6), (c[0] - 0.040, 0.128, c[2] + z), (c[0], 0.140, c[2] + z * 0.8), (c[0] + 0.040, 0.128, c[2] + z), (c[0] + 0.045, 0.094, c[2] + z * 1.6)], 4), 0.0040, "#222224", sides=6)
    for x, z, h, r, f in ((-0.215, 0.00, 0.115, 0.030, "#d9d2c0"), (-0.150, -0.045, 0.085, 0.026, "#cfd6d8")):       # Gläser mit Deckel, halb voll
        p.alpha = 0.30
        p.lathe("glas", [(r - 0.003, 0), (r, 0.004), (r, h - 0.02), (r - 0.005, h - 0.012)], "#dfe8e8", seg=20, center=(x, 0, z))
        p.lathe("papier", [(r - 0.003, 0.003), (r - 0.003, h * 0.58), (0, h * 0.60)], f, seg=16, center=(x, 0, z))
        p.lathe("alu", [(r - 0.003, h - 0.014), (r - 0.003, h), (0, h)], "#b9bdc0", seg=20, center=(x, 0, z))
    p.alpha = 0.45                                                          # Flakon, gelblich
    p.box("glas", (0.205, 0.045, -0.02), (0.052, 0.088, 0.030), "#d3b45e", bevel=0.006)
    p.box("keramik", (0.205, 0.032, -0.02), (0.044, 0.062, 0.022), "#cfae58", n=0)
    p.lathe("chrom", [(0.008, 0.088), (0.008, 0.098), (0.0135, 0.098), (0.0135, 0.122), (0.012, 0.124), (0, 0.124)], "#c9b98a", seg=16, center=(0.205, 0, -0.02))
    p.lathe("plastik", [(0.019, 0), (0.021, 0.003), (0.021, 0.062), (0.012, 0.072), (0.012, 0.092), (0, 0.093)], "#26262a", seg=18, center=(0.140, 0, 0.005))
    p.lathe("plastik", [(0.026, 0), (0.028, 0.002), (0.028, 0.026), (0.029, 0.027), (0.029, 0.042), (0, 0.043)], "#e2dfd6", seg=20, center=(0.250, 0, 0.055))
    for (x, z, a, f, k) in ((-0.055, 0.125, 14, "#3f6da0", "#e4e2da"), (-0.130, 0.095, -24, "#b8403c", "#e4e2da"), (0.075, 0.135, -8, "#dfdcd2", "#8a6cae")):      # Tuben, liegen
        p.place((x, 0, z), rot(a))
        ringe = [[(xx, 0.0125 + h * math.sin(w), t * math.cos(w)) for w in np.linspace(0, math.tau, 12, endpoint=False)] for xx, h, t in ((-0.052, 0.0118, 0.0125), (-0.02, 0.0112, 0.0145), (0.02, 0.0075, 0.0168), (0.055, 0.0012, 0.0185))]
        loft(p, "plastik", ringe, f, (True, True))
        p.rod("plastik", (-0.074, 0.0125, 0), (-0.050, 0.0125, 0), 0.0120, k, sides=14)
    p.place()
    return p


def spiegel():
    """Schmaler hoher Spiegel mit schwarzem Rahmen, steht auf der Kommode und lehnt oben an der Wand. Ursprung: unten Mitte, z = 0 ist die Wand."""
    p = Shop("wz_spiegel", ao=0.0)
    p.wear = 0.1
    w, h, t, a = 0.41, 1.02, 0.024, 4.6
    p.place((0, 0.0009, h * math.sin(math.radians(a)) + 0.0125), rot(0, -a))
    p.plate("lack", rrect(w, h, 0.004, (0, h / 2)).difference(rrect(w - 0.040, h - 0.040, 0.002, (0, h / 2))), -t / 2, t / 2, "#1f1f21", bevel=0.003)
    p.box("matt", (0, h / 2, -0.004), (w - 0.035, h - 0.035, 0.010), "#2a2a2c", n=0)
    p.label("wz_spiegel", (0, h / 2, 0.0045), (w - 0.036, h - 0.036), mat="chrom")
    p.place()
    return p


BREIT, HOCH = 1.50, 2.01                                                    # Schrank: drei Türen zu je einem halben Meter


def schrank():
    """1,50 × 2,01 × 0,58: zwei glatte Türen zu, die rechte steht offen ins Zimmer; keine Griffe. Fach rechts: x 0,26 bis 0,73."""
    p = Shop("wz_schrank", ao=0.20)
    p.wear = 0.15
    H, t = HOCH, 0.018
    z0, z1 = -0.274, 0.270
    dz, mz = z1 - z0, (z0 + z1) / 2
    for x in (-0.741, 0.250, 0.741):
        p.box("lack", (x, H / 2, mz), (t, H, dz), HOLZW, bevel=0.0012)
        g, tri = gitter(4, 9)                                              # Seitenflächen mit weichem Verlauf der Verdeckung
        for s in (-1, 1) if x > 0 else (-1,):
            q = np.column_stack([np.full(len(g), x + s * (t / 2 + 0.0004)), 0.004 + g[:, 1] * (H - 0.008), z0 + 0.003 + g[:, 0] * (dz - 0.006)])
            p.add("lack", q, [(s, 0, 0)] * len(g), tri, HOLZW)
    p.box("lack", (0, H - t / 2, mz), (1.464, t, dz), HOLZW, bevel=0.0012)
    p.box("matt", (0, H / 2, z0 + 0.004), (1.464, H - 0.03, 0.006), "#c9c6be", n=0)
    p.box("matt", (-0.2455, H / 2, mz), (0.972, H - 0.04, dz - 0.02), "#55534e", n=0)      # hinter den Türen: dunkle Fuge
    for cx in (-0.5005, -0.0025):                                           # 3 mm Fuge
        brett(p, "lack", (cx, H / 2, z1 + 0.0105), (0.495, H - 0.012, 0.018), HOLZW, 5, 11, bevel=0.002)
    x0, w = 0.4955, 0.473
    p.box("lack", (x0, H - 0.072, mz - 0.004), (w, t, dz - 0.012), HOLZW, bevel=0.0015)      # Boden dicht unter der Decke
    for y in (0.059, 0.79):
        p.box("lack", (x0, y, mz - 0.004), (w, t, dz - 0.012), HOLZW, bevel=0.0015)
    p.box("lack", (x0, 0.025, z1 - 0.02), (w, 0.050, 0.016), HOLZW, n=0)
    p.box("lack", (x0, 0.710, z1 - 0.028), (w - 0.008, 0.136, 0.016), HOLZW, bevel=0.002)     # Schublade unter dem Boden
    p.box("matt", (x0, 0.705, 0.003), (w - 0.03, 0.10, dz - 0.08), "#8f8a80", n=0)
    for x, s in ((0.2595, 1), (0.7315, -1)):
        p.lathe("chrom", [(0.021, 0), (0.021, 0.004), (0.0145, 0.006), (0.0145, 0.012)] if s > 0 else [(0.0145, -0.012), (0.0145, -0.006), (0.021, -0.004), (0.021, 0)], "#c2c6ca", seg=16, axis="x", center=(x, STANGE, 0))
    p.rod("chrom", (0.260, STANGE, 0), (0.731, STANGE, 0), 0.012, "#c2c6ca", sides=14)
    th = rot(math.degrees(1.80))                                            # offene Tür, gut hundert Grad auf; Topfbänder innen
    p.place((0.757, 0, z1 + 0.012), th)
    brett(p, "lack", (-0.2475, H / 2, 0), (0.495, H - 0.012, 0.018), HOLZW, 5, 11, bevel=0.002)
    for y in (0.20, 0.75, 1.30, 1.85):
        p.lathe("stahl", [(0, -0.0112), (0.0165, -0.0112), (0.0175, -0.0088)], "#a3a7ab", seg=14, axis="z", center=(-0.030, y, 0))
    p.place()
    for y in (0.20, 0.75, 1.30, 1.85):
        p.box("stahl", (0.7295, y, z1 - 0.035), (0.007, 0.030, 0.060), "#a3a7ab", bevel=0.002)
        p.tube("stahl", [(0.728, y, z1 - 0.012), (0.735, y, z1 + 0.012), (0.752, y, z1 + 0.040)], 0.0055, "#a3a7ab", sides=6, flat=1.5)
    inhalt(p)
    p.solid((0, H / 2, -0.030), (BREIT, H, 0.52))                               # vorn etwas knapper: Davor liegt die benutzbare Stelle (Versteck)
    p.solid((0.785, H / 2, 0.440), (0.08, H, 0.31))                             # das letzte Stück der Tür ist frei: Daneben geht es in die Küche
    return p


STANGE = 1.86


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


def inhalt(p):
    """Dunkle Kleider auf Bügeln, dazwischen ein helles Teil, auf dem Boden Gefaltetes mit Gelb und Rot, unten die Tasche."""
    p.wear = 0.0
    for i, (art, c, l) in enumerate((("jacke", "#1f1f22", 0.70), ("hoodie", "#232326", 0.68), ("hemd", "#a9a8a3", 0.76), ("jacke", "#1d1d20", 0.74), ("hoodie", "#28282c", 0.70), ("shirt", "#212124", 0.72))):
        q = Shop("wz_teil%d" % i)
        q.wear = 0.0
        am_buegel(q, art, c, "teil%d" % i, l)
        p.include(q, at=(0.315 + i * 0.071, STANGE, 0.005), turn=rot(90 + (-4, 3, -6, 5, -3, 4)[i]), scale=0.90)
    rng = seed("stapel")
    for x, w, liste in ((0.385, 0.215, (("#26262a", "jeans", 0.055), ("#2b3450", "stoff_fein", 0.045), ("#232326", "strick", 0.055))),
                        (0.610, 0.215, (("#27304c", "jeans", 0.055), ("#d8d5cc", "stoff_fein", 0.030), ("#c79a2a", "strick", 0.055), ("#a8322b", "stoff_fein", 0.035)))):
        y = 0.7995
        for i, (c, m, h) in enumerate(liste):
            gelegt(p, m, w - 0.006 * (i % 2), 0.33, h, c, (x, y, 0.05 + rng.uniform(-0.01, 0.01)), turn=rot(float(rng.uniform(-2.5, 2.5))), key="s%d%.2f" % (i, x))
            y += h
    p.include(tasche(), at=(0.495, 0.0685, 0.03), turn=rot(2))


def fernseher():
    """Bildschirm auf dem Schrank: 0,62 × 0,41, schmaler Rand, kurzer Hals, flacher Fuß."""
    p = Shop("wz_fernseher", ao=0.08)
    p.wear = 0.1
    p.place((0, 0, -0.03), rot(0, -90))
    p.plate("lack", rrect(0.24, 0.17, 0.02), 0.0, 0.010, "#1b1b1d", bevel=0.003)
    p.place()
    p.box("plastik", (0, 0.07, -0.035), (0.055, 0.13, 0.024), "#1b1b1d", bevel=0.005)
    y = 0.255
    p.box("plastik", (0, y, 0.0), (0.62, 0.41, 0.022), "#1a1a1c", bevel=0.004, n=2)
    p.box("plastik", (0, y - 0.03, -0.018), (0.44, 0.26, 0.030), "#1e1e20", bevel=0.012, n=2)
    p.box("keramik", (0, y + 0.005, 0.0106), (0.600, 0.380, 0.0016), "#15181d", n=0)
    return p


def wandschirm():
    """Großer Fernseher an der Wand über dem Schreibtisch, 1,22 × 0,70; Kabel läuft an der Wand herunter. Ursprung Wand, Mitte."""
    p = Shop("wz_wandschirm", ground=False, ao=0.0)
    p.wear = 0.1
    p.box("blech", (0, 0, 0.014), (0.42, 0.24, 0.028), "#232325", bevel=0.003)
    p.box("plastik", (0, 0, 0.045), (1.05, 0.56, 0.034), "#1d1d1f", bevel=0.010, n=2)
    p.box("plastik", (0, 0, 0.064), (1.22, 0.70, 0.020), "#1a1a1c", bevel=0.004, n=2)
    p.box("keramik", (0, 0.003, 0.0742), (1.200, 0.676, 0.0016), "#17191d", n=0)
    p.tube("gummi", bogen([(-0.30, -0.24, 0.050), (-0.31, -0.32, 0.018), (-0.315, -0.42, 0.005), (-0.312, -0.70, 0.004), (-0.318, -1.02, 0.004), (-0.316, -1.25, 0.004)], 3), 0.0034, "#1b1b1d", sides=5)
    return p


def saege():
    """Kappsäge: gelbe Haube links, dunkler Motor und schwarzer Bügelgriff rechts daneben, schwarzer Fuß, Auflage mit gelbem Streifen."""
    p = Shop("wz_kappsaege", ao=0.10)
    p.wear = 0.3
    gelb, grau, sw = "#d19f1a", "#3f4146", "#1f1f21"
    for x in (-0.15, 0.15):
        for z in (-0.09, 0.09):
            p.lathe("gummi", [(0.012, 0), (0.012, 0.012)], "#151516", seg=10, center=(x, 0, z))
    p.box("eisen", (0, 0.026, 0), (0.36, 0.030, 0.23), sw, bevel=0.007, n=2)
    p.lathe("alu", [(0.104, 0.036), (0.108, 0.040), (0.108, 0.047), (0.106, 0.049), (0, 0.049)], "#6d7175", seg=30, center=(0, 0, 0.01))
    p.box("matt", (-0.02, 0.0493, 0.03), (0.007, 0.0014, 0.15), "#111113", n=0)
    p.box("alu", (0.02, 0.078, -0.045), (0.36, 0.064, 0.014), "#54575c", bevel=0.003)
    p.box("eisen", (0.03, 0.10, -0.088), (0.085, 0.130, 0.050), grau, bevel=0.010, n=2)
    p.rod("stahl", (-0.03, 0.165, -0.093), (0.09, 0.165, -0.093), 0.016, "#8a8e92", sides=14)
    p.box("eisen", (0.03, 0.180, -0.050), (0.036, 0.055, 0.110), grau, bevel=0.010, turn=rot(0, -14))
    # ausgezogene Auflage nach rechts, etwas höher, mit gelbem Streifen
    p.rod("stahl", (0.16, 0.036, 0.03), (0.32, 0.036, 0.03), 0.008, "#8a8e92", sides=8)
    p.rod("stahl", (0.16, 0.036, -0.03), (0.32, 0.036, -0.03), 0.008, "#8a8e92", sides=8)
    p.box("plastik", (0.285, 0.056, 0), (0.12, 0.034, 0.14), sw, bevel=0.005)
    p.box("plastik", (0.285, 0.0735, 0), (0.115, 0.004, 0.020), gelb, n=0)
    c = np.array((-0.02, 0.190, 0.030))
    zahn = []
    for k in range(40):
        a = math.tau * k / 40
        zahn += [(0.1035 * math.cos(a), 0.1035 * math.sin(a)), (0.1090 * math.cos(a + 0.05), 0.1090 * math.sin(a + 0.05))]
    p.place(c, rot(90))
    p.plate("stahl", Polygon(zahn), -0.0012, 0.0012, "#b4b8bc")
    a = np.linspace(-0.35, math.pi + 0.65, 24)
    p.plate("lack", Polygon([(0.125 * math.cos(t), 0.125 * math.sin(t)) for t in a] + [(0.045 * math.cos(t), 0.045 * math.sin(t)) for t in a[::-1]]), -0.028, 0.026, gelb, bevel=0.008)
    p.place()
    p.lathe("plastik", [(0, -0.052), (0.030, -0.052), (0.047, -0.044), (0.047, -0.022)], sw, seg=20, axis="x", center=c)
    p.lathe("plastik", [(0.056, 0.026), (0.056, 0.050), (0.044, 0.062), (0.044, 0.150), (0.036, 0.162), (0, 0.162)], grau, seg=22, axis="x", center=c + (0, 0.004, 0))
    p.lathe("matt", [(0.0446, 0.066), (0.0446, 0.080)], gelb, seg=20, axis="x", center=c + (0, 0.004, 0))
    q = bogen([c + (0.038, 0.030, -0.030), c + (0.036, 0.120, -0.020), c + (0.050, 0.148, 0.0), c + (0.120, 0.150, 0.010), c + (0.150, 0.132, 0.012), c + (0.152, 0.050, 0.006), c + (0.140, 0.010, 0.0)], 4)
    p.tube("gummi", q, 0.0125, sw, sides=8)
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
    """Zusammengeklappter Klappstuhl aus Stahlrohr: zwei Kufenbügel bis zum Boden, oben der Rückenstreifen, darunter die Sitzfläche. Lehnt an z = 0."""
    p = Shop(name, ao=0.08)
    p.wear = 0.15
    rohr = "#a9adb1"
    for b, z, oben in ((0.200, 0.0, 0.900), (0.176, 0.026, 0.640)):           # Bügel: unten rund geschlossen
        r = 0.045
        q = [(-b, oben, z), (-b, 0.40, z), (-b, r + 0.011, z), (-b + r * 0.3, r * 0.3 + 0.011, z), (-b + r, 0.011, z), (0, 0.011, z), (b - r, 0.011, z), (b - r * 0.3, r * 0.3 + 0.011, z), (b, r + 0.011, z), (b, 0.40, z), (b, oben, z)]
        p.tube("chrom", q, 0.0105, rohr, sides=10)
    for s in (-1, 1):
        p.rod("chrom", (s * 0.213, 0.42, 0.013), (s * 0.160, 0.42, 0.013), 0.0055, "#8f9397", sides=8)
        p.box("stahl", (s * 0.188, 0.625, 0.013), (0.005, 0.070, 0.036), "#8f9397", bevel=0.0015)
    p.rod("chrom", (-0.176, 0.630, 0.026), (0.176, 0.630, 0.026), 0.0095, rohr, sides=8)
    # Rücken: Streifen umfasst die Rohre; Sitz: glatte Platte mit runden Ecken davor
    p.box("plastik", (0, 0.830, 0.004), (0.432, 0.180, 0.034), farbe, bevel=0.012, n=2)
    p.place((0, 0.605, 0.050), rot(0, -1.5))
    p.plate("plastik", rrect(0.405, 0.350, 0.035, q=5), -0.008, 0.008, farbe, bevel=0.004)
    p.place()
    for s in (-1, 1):
        p.box("stahl", (s * 0.150, 0.632, 0.0375), (0.024, 0.040, 0.010), "#8f9397", n=0)
    return lehnen(p, 5.6)


def tritt():
    """Weiß lackierter Tritthocker mit zwei Stufen, oben ein Griffloch, hinten eine Querleiste."""
    p = Shop("wz_tritt", ao=0.12)
    p.wear = 0.25

    def leiste(a, b, w=0.038, t=0.022):
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        p.rbox("lack", (a + b) / 2, (t, np.linalg.norm(d), w), HOLZW, bevel=0.003, turn=rot(0, math.degrees(math.atan2(d[2], d[1]))))
    for s in (-1, 1):
        x = s * 0.176
        leiste((x, 0.004, 0.205), (x, 0.476, -0.010))
        leiste((x, 0.004, -0.185), (x, 0.476, -0.165))
        leiste((x - s * 0.0222, 0.212, -0.176), (x - s * 0.0222, 0.212, 0.150))
    p.rbox("lack", (0, 0.350, -0.171), (0.330, 0.040, 0.018), HOLZW, bevel=0.003)
    p.rbox("lack", (0, 0.452, 0.012), (0.330, 0.036, 0.018), HOLZW, bevel=0.003)
    for y, z0, z1, loch, w in ((0.476, -0.200, 0.030, True, 0.40), (0.222, 0.045, 0.235, False, 0.43)):
        um = rrect(w, z1 - z0, 0.012, (0, -(z0 + z1) / 2))
        if loch:
            um = um.difference(rrect(0.10, 0.026, 0.0125, (0, 0.085), q=5))
        p.place((0, y, 0), rot(0, -90))
        p.plate("lack", um, 0.0, 0.026, HOLZW, bevel=0.005)
        p.place()
    p.solid((0, 0.25, 0), (0.38, 0.5, 0.36))
    return p


BUILD = [kommode, kram, spiegel, schrank, fernseher, wandschirm, saege, tritt, partial(klappstuhl, "wz_klappstuhl_hell", "#e2dfd6"), partial(klappstuhl, "wz_klappstuhl_dunkel", "#2b2c2f")]
