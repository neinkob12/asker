"""Einrichtung des Bads in der eigenen Wohnung (Auftrag 67, docs/wohnung.md). Bauen: `build_home_models.py kueche`, aufgestellt von
scripts/home/home_bad.gd. Wandstücke haben die Wand bei z = 0 und den Boden bei y = 0, wenn nichts anderes dasteht.
"""
from __future__ import annotations

import math
from functools import partial

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from home_kueche import CHROM, S, back, bend, bottle, cloth, hang, image, noise, normals, oval, pic, ringbox, skin, smooth, turned
from shopkit import rot, seed, srgb

KER, FUGE, LACK = "#e9e7e1", "#8b8983", "#e6e4de"
ALU = "#d2d5d7"


def cells(s):
    # Badetuch: große weiße Formen auf Himbeerrot
    n = noise(300, 220, 4, 3, "badetuch", 2)
    m = np.clip((np.sin(n * 13 + 0.6) - 0.05) * 5, 0, 1)[..., None]
    s.put("b_tuch", image(np.array(srgb("#b01648")) * (1 - m) + np.array(srgb("#e9e2de")) * m).filter(ImageFilter.SMOOTH))
    # Spiegel: verschwommen helle Kacheln, links ein dunkler Türspalt; niemand darin
    im = Image.new("RGB", (156, 204), "#c6c9c7")
    d = ImageDraw.Draw(im)
    for y in range(0, 204, 38):
        d.line((0, y, 156, y + 6), fill="#a2a5a3", width=2)
    for x in range(70, 156, 42):
        d.line((x, 0, x + 3, 204), fill="#aaadab", width=2)
    d.rectangle((0, 0, 44, 204), fill="#7b7c7b")
    d.rectangle((44, 0, 58, 204), fill="#d8d6ce")
    s.put("b_spiegel", im.filter(ImageFilter.GaussianBlur(5)))
    # Etikett der Seife und Tube: nur Streifen
    im, d = s.cell("b_etikett", 90, 50, "#e2e0d8")
    for y, w in ((10, 50), (20, 66), (27, 58), (34, 62)):
        d.rectangle((12, y, 12 + w, y + 3), fill="#77767a")
    im, d = s.cell("b_tube", 120, 40, "#e8e6e2")
    d.rectangle((0, 0, 62, 40), fill="#3a2f78")
    d.rectangle((10, 14, 50, 24), fill="#d9d7e4")
    d.rectangle((72, 17, 108, 22), fill="#5a4f98")
    im, d = s.cell("b_schaum", 110, 90, "#e3773a")
    d.rectangle((0, 0, 110, 26), fill="#e9e4da")
    d.rectangle((14, 40, 96, 54), fill="#efe6d6")
    d.rectangle((0, 70, 110, 78), fill="#efe6d6")


def ringe(p, mat, rows, color, **kw):
    """Gefäß aus waagerechten Ringen, außen von unten nach oben und innen wieder hinab."""
    skin(p, mat, rows, color, close=True, flip=True, **kw)


def rosette(p, c, r=0.028):
    p.lathe("chrom", [(r, -0.001), (r, 0.003), (r * 0.6, 0.012), (r * 0.42, 0.014)], CHROM, seg=16, axis="z", center=c)


# --------------------------------------------------------------------------------------------------- Waschplatz
def waschbecken():
    """Halbrundes Becken mit breitem Wulst, hinten gerade Ablage mit abgeschrägten Ecken; Einhebelmischer, Siphon, Eckventile. Rand y = 0,862."""
    p = S("wb_waschbecken", ground=False, wear=0.05, ao=0.06)
    n, cz = 40, 0.258

    def d_form(k, y, dz=0.0):
        out = []
        for i in range(n):
            a = 2 * math.pi * i / n
            s, c = math.sin(a), math.cos(a)
            r = 1 / math.hypot(s / 0.275, c / 0.252)
            if c < 0:
                r = min(r, (cz - 0.001) / -c)
            q = abs(s) * 0.80 - c * 0.60             # schräge Ecken hinten
            if q > 0:
                r = min(r, 0.300 / q)
            z = cz + dz + r * k * c
            out.append((r * k * s, y, max(z, 0.0005)))
        return out
    bowl = lambda k, y, dz=0.0: oval(0.405 * k, 0.335 * k, y, 2.0, n, (0, 0.300 + dz), 2.6)
    ringe(p, "keramik", [d_form(0.02, 0.672), d_form(0.30, 0.674), d_form(0.52, 0.692), d_form(0.76, 0.738), d_form(0.93, 0.800), d_form(0.985, 0.832), d_form(1.0, 0.848), d_form(0.992, 0.858), d_form(0.965, 0.8625),
                         bowl(1.10, 0.8615), bowl(1.03, 0.857), bowl(1.0, 0.848), bowl(0.95, 0.815), bowl(0.82, 0.768), bowl(0.55, 0.735), bowl(0.20, 0.7245), bowl(0.02, 0.724)], KER)
    p.lathe("chrom", [(0.030, 0.7245), (0.029, 0.728), (0.022, 0.729), (0.019, 0.725), (0, 0.725)], CHROM, seg=18, center=(0, 0, 0.300))
    p.lathe("chrom", [(0.0165, 0.7245), (0.014, 0.733), (0, 0.734)], CHROM, seg=16, center=(0, 0, 0.300))
    # Mischer
    old = turned(p, np.eye(3), (0, 0.8615, 0.070))
    p.lathe("chrom", [(0.027, -0.002), (0.027, 0.004), (0.0215, 0.008), (0.021, 0.060), (0.0225, 0.064), (0.0215, 0.082), (0.014, 0.090), (0, 0.092)], CHROM, seg=20)
    p.tube("chrom", smooth([(0, 0.030, 0.010), (0, 0.052, 0.050), (0, 0.058, 0.090), (0, 0.046, 0.120)], 4), 0.0115, CHROM, sides=12, flat=0.8)
    p.lathe("chrom", [(0.010, 0.0), (0.0105, 0.018)], CHROM, seg=12, center=(0, 0.032, 0.119))
    p.tube("chrom", smooth([(0, 0.086, 0.0), (0, 0.104, 0.024), (0, 0.118, 0.070)], 4), [0.009] * 5 + [0.007] * 4, CHROM, sides=10, flat=1.5)
    back(p, old)
    # Ablauf und Zuläufe
    p.lathe("chrom", [(0.020, 0.560), (0.020, 0.676)], CHROM, seg=16, center=(0, 0, 0.258))
    p.lathe("chrom", [(0, 0.470), (0.028, 0.472), (0.032, 0.480), (0.032, 0.558), (0.024, 0.570), (0.019, 0.572)], CHROM, seg=18, center=(0, 0, 0.258))
    p.tube("chrom", bend([(0, 0.532, 0.228), (0, 0.532, 0.130), (0, 0.532, 0.0)], 0.02, 3), 0.016, CHROM, sides=12)
    rosette(p, (0, 0.532, 0), 0.036)
    for s in (-1, 1):
        p.tube("chrom", [(s * 0.110, 0.560, 0.0), (s * 0.110, 0.560, 0.048)], 0.0115, CHROM, sides=10)
        rosette(p, (s * 0.110, 0.560, 0))
        p.lathe("chrom", [(0.013, 0.046), (0.015, 0.050), (0.015, 0.066), (0.012, 0.070), (0, 0.070)], CHROM, seg=8, axis="z", center=(s * 0.110, 0.560, 0))
        p.tube("stahl", smooth([(s * 0.110, 0.566, 0.040), (s * 0.108, 0.620, 0.042), (s * 0.060, 0.660, 0.055), (s * 0.018, 0.735, 0.090)], 4), 0.0050, "#a9acae", sides=8)
    return p


def seifen():
    """Schwarze Pumpflasche mit hellem Etikett links, durchsichtig grüner Spender rechts. y = 0 auf dem Rand."""
    p = S("wb_seifen", wear=0.0, ao=0.04)
    for x, c, cell, r, h in ((-0.172, "#1a181a", "b_etikett", 0.030, 0.118), (0.172, "#5fae8a", None, 0.026, 0.098)):
        if cell is None:
            p.alpha = 0.62
        bottle(p, (x, 0, 0.082), [(r * 0.92, 0), (r, 0.004), (r, h * 0.78), (r * 0.8, h * 0.93), (0.0125, h)], c, cell, 0.022, 0.078, seg=20, mat="keramik")
        p.alpha = 1.0
        d = "#1a181a" if cell else "#d9e4dc"
        p.lathe("plastik", [(0.0125, h - 0.006), (0.0135, h), (0.0135, h + 0.012), (0.005, h + 0.016), (0.005, h + 0.036), (0.0095, h + 0.038), (0.0095, h + 0.046), (0, h + 0.048)], d, seg=14, center=(x, 0, 0.082))
        p.tube("plastik", [(x, h + 0.042, 0.082), (x, h + 0.043, 0.112), (x, h + 0.036, 0.119)], 0.0042, d, sides=8)
    return p


def ablage():
    """Weiße Ablage mit schräg abgerundeten Enden und hochgezogenem Rand; Tube, Zahnbürste, Sprühdose. Oberkante Boden y = 0."""
    p = S("wb_ablage", ground=False, wear=0.04, ao=0.06)
    n = 44

    def form(k, y, inset=0.0):
        """hinten 0,52 breit, nach vorn schmaler"""
        out = []
        for x, _, z in oval(0.52 - 2 * inset, 0.142 - 2 * inset, y, 6.0, n, (0, 0.0715), 9.0):
            t = np.clip(z / 0.142, 0, 1)
            out.append((x * k * (1 - 0.13 * t ** 2.2), y, max(0.0005, 0.0715 + (z - 0.0715) * k)))
        return out
    ringe(p, "plastik", [form(0.02, -0.014), form(0.90, -0.014), form(0.975, -0.008), form(1, 0.004), form(1, 0.011), form(1, 0.0145, 0.002), form(1, 0.0150, 0.005), form(1, 0.0125, 0.008), form(1, 0.004, 0.010), form(1, 0.0, 0.015), form(0.02, 0.0)], KER)
    # Tube, flach gedrückt, mit Kappe
    p.place((-0.085, 0.0, 0.070), rot(6))
    g = [oval(0.036 + 0.010 * t, 0.030 * (1 - t) + 0.004, 0.118 * t, 2.4, 16) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
    g = [[(-0.055 + y, 0.0155 * (1 - i / 4) + 0.0025 + z, x) for x, y, z in q] for i, q in enumerate(g)]
    skin(p, "lack", g, "#ffffff", close=True, flip=False, cell="b_tube", uv=tuple(np.meshgrid(np.linspace(0, 1, 5), np.linspace(0, 1, 17), indexing="ij")))
    p.lathe("plastik", [(0, -0.020), (0.0125, -0.020), (0.0135, 0.0), (0.017, 0.001)], "#e4e2de", seg=14, axis="x", center=(-0.056, 0.0175, 0))
    # Zahnbürste
    p.place((0.035, 0.0045, 0.100), rot(5))
    p.tube("plastik", smooth([(-0.085, 0, 0), (-0.045, 0.0015, 0), (0.0, 0.0005, 0), (0.040, 0, 0), (0.085, 0.0005, 0)], 3), [0.0035, 0.0032, 0.003, 0.0028, 0.003, 0.0035, 0.004, 0.0045, 0.0045, 0.0045, 0.0045, 0.0045, 0.0035], "#e0662c", sides=8)
    p.box("plastik", (-0.076, 0.0070, 0), (0.026, 0.009, 0.009), "#d23a34", bevel=0.001)
    p.place()
    # Sprühdose
    old = turned(p, np.eye(3), (0.142, 0.0, 0.060))
    p.lathe("chrom", [(0, 0.002), (0.0225, 0.0), (0.0240, 0.004)], CHROM, seg=20)
    p.wrap("b_schaum", 0.0238, 0.004, 0.112, seg=20)
    p.lathe("lack", [(0.0238, 0.004), (0.0237, 0.112), (0.0200, 0.122), (0.0170, 0.126)], "#e9e4da", seg=20)
    p.lathe("plastik", [(0.0205, 0.120), (0.0205, 0.150), (0.0185, 0.156), (0, 0.157)], "#e8e5de", seg=20)
    back(p, old)
    return p


def spiegel():
    """Glatter Spiegel 0,52 × 0,68 mit geschliffener Kante und vier Klammern. Ursprung Mitte an der Wand."""
    p = S("wb_spiegel", ground=False, wear=0.0, ao=0.02)
    p.box("chrom", (0, 0, 0.0035), (0.520, 0.680, 0.006), "#b4bab9", bevel=0.002)
    pic(p, "b_spiegel", (0, 0, 0.0068), (0.514, 0.674), mat="chrom")
    for x in (-0.16, 0.16):
        for s in (-1, 1):
            p.box("chrom", (x, s * 0.339, 0.0055), (0.020, 0.014, 0.011), CHROM, bevel=0.002)
    return p


def rundleuchte(on):
    """Große flache runde Leuchte an der Wand über dem Spiegel: weißer Ring, gewölbtes Milchglas."""
    p = S("wb_leuchte_" + ("an" if on else "aus"), ground=False, wear=0.03, ao=0.0 if on else 0.03)
    p.lathe("plastik", [(0.200, 0), (0.205, 0.004), (0.205, 0.042), (0.200, 0.050), (0.188, 0.054), (0.182, 0.050)], "#dcdad4", seg=40, axis="z")
    p.glow = 2.2 if on else 0.0
    p.lathe("licht" if on else "plastik", [(0.184, 0.048), (0.170, 0.062), (0.130, 0.076), (0.070, 0.084), (0, 0.086)], "#fffaf0" if on else "#e6e4dd", seg=40, axis="z", crease=80)
    p.glow = 0.0
    return p


def schalter_creme():
    p = S("wb_schalter", ground=False, wear=0.05, ao=0.03)
    p.box("plastik", (0, 0, 0.0045), (0.080, 0.080, 0.009), "#dccfa4", bevel=0.003, n=2)
    p.box("plastik", (0, 0, 0.0100), (0.052, 0.056, 0.006), "#e2d7b0", bevel=0.002, n=2, turn=rot(0, 3))
    return p


def rohrkasten():
    """Gefliester Rohrkasten in der Ecke, 0,20 × 0,16, 2,58 hoch: einzelne Fliesen auf dunkler Fuge. Ursprung hinten Mitte am Boden."""
    p = S("wb_rohrkasten", wear=0.02, ao=0.05)
    H, w, d, t = 2.578, 0.200, 0.160, 0.006
    p.box("matt", (0, H / 2, d / 2 - 0.001), (w - 0.004, H, d - 0.004), FUGE, n=0)
    r = seed("kasten")
    y = 0.0
    while y < H - 0.01:
        h = min(0.150, H - y) - 0.003
        for x0, x1 in ((-0.1, 0.05), (0.05, 0.1)):
            c = "#e9e9e6" if r.random() < 0.6 else "#e4e4e1"
            p.box("keramik", ((x0 + x1) / 2, y + 0.0015 + h / 2, d - t / 2 - 0.001), (x1 - x0 - 0.003, h, t), c, n=0)
        for s in (-1, 1):
            p.box("keramik", (s * (w / 2 - t / 2), y + 0.0015 + h / 2, (d - 0.010) / 2), (t, h, d - 0.0125), "#e7e7e4", n=0)
        y += 0.150
    return p


def handtuch():
    """Petrolfarbenes Handtuch an einem Chromhaken. Ursprung: Haken an der Wand."""
    p = S("wb_handtuch", ground=False, wear=0.0, ao=0.05)
    p.lathe("chrom", [(0.021, 0), (0.021, 0.004), (0.010, 0.008), (0.004, 0.009)], CHROM, seg=18, axis="z")
    p.tube("chrom", smooth([(0, 0, 0.0005), (0, -0.006, 0.026), (0, 0.004, 0.044), (0, 0.022, 0.048)], 4), 0.0050, CHROM, sides=8)
    g = hang(0.80, 0.045, 0.140, 2.6, 0.022, name="petrol", droop=0.05)[::2, ::1]
    g = np.asarray(g) + np.array([0, 0.010, 0.006])
    c = np.array(srgb("#1f6f7a"))
    f = 0.86 + 0.28 * np.clip((g[..., 2] - 0.01) / 0.05, 0, 1)
    cloth(p, g, 0.007, mat="stoff", color=np.clip(f[..., None] * c, 0, 1), size=0.12)
    return p


# --------------------------------------------------------------------------------------------------- Außenwand
def haengeschrank():
    """Weißer Hängeschrank mit zwei glatten Türen ohne Griffe, obenauf links ein weißer Karton."""
    p = S("wb_haengeschrank", ground=False, wear=0.06, split=0.25, ao=0.08)
    y0, y1 = 1.490, 2.230
    for x in (-0.551, 0.551):
        p.box("lack", (x, 1.860, 0.166), (0.018, 0.740, 0.330), LACK, bevel=0.0015)
    for y in (y0 + 0.009, y1 - 0.009):
        p.box("lack", (0, y, 0.166), (1.084, 0.018, 0.330), LACK, n=0)
    p.box("lack", (0, 1.860, 0.006), (1.084, 0.704, 0.008), "#d6d4cd", n=0)
    p.box("matt", (0, 1.860, 0.3315), (1.090, 0.722, 0.003), "#6d6b66", n=0)
    for s in (-1, 1):
        p.box("lack", (s * 0.2795, 1.860, 0.342), (0.5555, 0.7360, 0.018), LACK, bevel=0.0025, n=2)
    p.box("karton", (-0.300, 2.3705, 0.170), (0.430, 0.281, 0.300), "#e2e0da", bevel=0.004, n=2, turn=rot(2))
    p.box("papier", (-0.300, 2.5113, 0.170), (0.432, 0.0012, 0.050), "#d2cfc6", n=0, turn=rot(2))
    return p


def wasseranschluss():
    """Verchromte Blindkappe und darunter ein Eckventil mit weißem Drehknopf und kurzem Auslauf."""
    p = S("wb_wasseranschluss", ground=False, wear=0.05, ao=0.03, )
    p.lathe("chrom", [(0.032, 0), (0.032, 0.005), (0.026, 0.012), (0.018, 0.014), (0.018, 0.024), (0.014, 0.028), (0, 0.028)], CHROM, seg=20, axis="z", center=(-0.200, 1.280, 0))
    return p


def eckventil():
    p = S("wb_eckventil", ground=False, wear=0.05, ao=0.03)
    p.lathe("chrom", [(0.031, 0), (0.031, 0.004), (0.020, 0.012), (0.012, 0.014), (0.012, 0.050), (0.017, 0.052), (0.017, 0.078), (0.010, 0.082), (0.010, 0.092)], CHROM, seg=18, axis="z")
    p.lathe("plastik", [(0.010, 0.090), (0.021, 0.090), (0.0225, 0.094), (0.0215, 0.114), (0.018, 0.118), (0, 0.118)], "#e6e4de", seg=10, axis="z")
    p.tube("chrom", smooth([(0, 0, 0.064), (0.020, -0.012, 0.066), (0.030, -0.040, 0.070), (0.032, -0.078, 0.072)], 4), 0.0105, CHROM, sides=10)
    p.lathe("chrom", [(0.0135, -0.082), (0.0135, -0.058), (0.0105, -0.056)], CHROM, seg=8, center=(0.0315, 0, 0.0715))
    p.lathe("chrom", [(0, -0.0815), (0.0135, -0.082)], "#8f9294", seg=8, center=(0.0315, 0, 0.0715))
    return p


def treteimer():
    """Kleiner verchromter Treteimer, schwarzer Sockelring und Fußhebel, gewölbter Deckel."""
    p = S("wb_treteimer", wear=0.12, ao=0.08)
    p.lathe("plastik", [(0, 0), (0.092, 0), (0.095, 0.004), (0.095, 0.020), (0.088, 0.024)], "#1b1b1d", seg=30)
    p.lathe("chrom", [(0.0895, 0.020), (0.0895, 0.040), (0.0895, 0.200), (0.0895, 0.222)], "#c6c9cc", seg=30)
    p.lathe("plastik", [(0.0895, 0.220), (0.0925, 0.222), (0.0925, 0.230), (0.0890, 0.232)], "#1b1b1d", seg=30)
    p.lathe("chrom", [(0.0890, 0.230), (0.0915, 0.232), (0.0905, 0.240), (0.078, 0.252), (0.045, 0.262), (0, 0.265)], "#c6c9cc", seg=30, crease=70)
    p.box("plastik", (0, 0.236, -0.092), (0.060, 0.034, 0.020), "#1b1b1d", bevel=0.004)
    p.tube("plastik", [(0, 0.012, 0.085), (0, 0.014, 0.118)], 0.008, "#1b1b1d", sides=8, flat=1.8)
    p.box("plastik", (0, 0.016, 0.126), (0.056, 0.010, 0.030), "#1b1b1d", bevel=0.004, n=2)
    p.tube("eisen", smooth([(-0.0905, 0.200, 0), (-0.099, 0.170, 0.030), (-0.097, 0.150, 0.0), (-0.099, 0.170, -0.030), (-0.0905, 0.200, -0.002)], 3), 0.0022, "#9a9da0", sides=6)
    return p


def besen():
    """Kehrschaufel am langen Stiel, umgedreht angelehnt: graues Metallrohr, unten und oben grüner Kunststoff, oben das breite Blatt.
    Maße der Wand: Fuß bei (0,28 0,02 0,42), Kopf an der Wand bei (0,58 1,34 0,05)."""
    p = S("wb_besen", ground=False, wear=0.08, ao=0.05)
    a, b = np.array([0.28, 0.010, 0.42]), np.array([0.58, 1.34, 0.062])
    y = (b - a) / np.linalg.norm(b - a)
    x = np.cross(y, [0, 0, 1.0]); x /= np.linalg.norm(x)
    z = np.cross(x, y)
    L = float(np.linalg.norm(b - a))
    old = turned(p, np.stack([x, y, z], 1), tuple(a))
    g = "#35a84c"
    p.lathe("plastik", [(0, 0), (0.012, 0.002), (0.0145, 0.010), (0.0145, 0.150), (0.0115, 0.156)], g, seg=14)
    p.lathe("alu", [(0.0100, 0.150), (0.0100, 0.170), (0.0100, L - 0.185), (0.0100, L - 0.090)], "#a4a8a6", seg=14)
    p.lathe("plastik", [(0.0100, L - 0.170), (0.0150, L - 0.168), (0.0165, L - 0.050), (0.020, L - 0.020)], g, seg=14)
    # Blatt: hinten am Stutzen schmal, vorn breit, Seiten hochgezogen
    rows = []
    for t in np.linspace(0, 1, 9):
        w = 0.050 + 0.205 * min(1, t * 1.7) ** 0.7
        h = 0.050 * (1 - t) + 0.006
        rows.append([(u * w / 2, L - 0.035 + 0.190 * t, -0.012 + h * abs(u) ** 5 + 0.010 * (1 - t)) for u in np.linspace(-1, 1, 13)])
    cloth(p, rows, 0.0035, mat="plastik", color=g, size=0.2)
    p.box("plastik", (0, L - 0.022, 0.002), (0.052, 0.034, 0.034), g, bevel=0.008, n=2)
    for u in (-0.05, 0.05):
        p.tube("plastik", [(u * 0.55, L - 0.005, -0.0045), (u, L + 0.140, -0.0085)], 0.0030, "#2c9040", sides=6)
    back(p, old)
    return p


def heizkoerper():
    """Cremefarbener Flachheizkörper 0,56 × 0,62 mit Lüftungsgitter oben und an den Seiten, Thermostatventil. Mitte auf z = 0 (Wand bei −0,1)."""
    p = S("wb_heizkoerper", wear=0.10, ao=0.10)
    c = "#e2dabd"
    y0, y1 = 0.190, 0.812
    ym, h = (y0 + y1) / 2, y1 - y0
    for z in (-0.041, 0.043):
        p.box("blech", (0, ym, z), (0.548, h - 0.012, 0.012), c, bevel=0.003)
        s = 1 if z > 0 else -1
        for i in range(12):
            p.box("blech", (-0.242 + i * 0.044, ym, z + s * 0.0075), (0.024, h - 0.075, 0.006), c, n=0)
    for s in (-1, 1):                                      # Seiten: Rahmen mit Schlitzen
        for z in (-0.043, 0.045):
            p.box("blech", (s * 0.278, ym, z), (0.005, h, 0.012), c, bevel=0.001)
        for i in range(12):
            p.box("blech", (s * 0.278, y0 + 0.012 + i * (h - 0.024) / 11, 0.001), (0.0045, 0.024, 0.080), c, n=0)
    for z in (-0.045, 0.047):
        p.box("blech", (0, y1 - 0.004, z), (0.560, 0.010, 0.012), c, bevel=0.0015)
    for i in range(26):
        p.box("blech", (-0.2735 + i * 0.02188, y1 - 0.005, 0.001), (0.011, 0.007, 0.084), c, n=0)
    p.box("blech", (0, y1 - 0.030, 0.001), (0.540, 0.004, 0.076), "#4a463c", n=0)
    p.box("blech", (0, ym, 0.001), (0.500, h - 0.10, 0.074), "#5a564a", n=0)
    for x in (-0.18, 0.18):
        p.box("blech", (x, 0.60, -0.074), (0.030, 0.200, 0.056), c, bevel=0.002)
    # Ventil und Rohre in den Boden
    p.lathe("chrom", [(0.014, 0.2735), (0.014, 0.310)], CHROM, seg=12, axis="x", center=(0, 0.735, 0.0))
    p.lathe("plastik", [(0.012, 0.300), (0.021, 0.306), (0.023, 0.316), (0.0225, 0.356), (0.018, 0.364), (0, 0.365)], "#e8e5da", seg=14, axis="x", center=(0, 0.735, 0.0))
    for x in (0.225, 0.180):
        p.tube("lack", [(x, 0.0, 0.001), (x, 0.03, 0.001), (x, 0.17, 0.001), (x, 0.215, 0.001)], 0.0080, c, sides=10)
        p.lathe("plastik", [(0.018, 0.0), (0.017, 0.006), (0.0078, 0.009)], c, seg=14, center=(x, 0, 0.001))
    p.solid((0, 0.42, 0), (0.56, 0.80, 0.14))
    return p


def badetuch():
    """Rot-weißes Badetuch, unordentlich über den Heizkörper geworfen: vorn lang, hinten kurz, ein Zipfel hängt tiefer. Maße des Heizkörpers."""
    p = S("wb_badetuch", ground=False, wear=0.0, ao=0.06)
    r = seed("wurf")
    ph = r.uniform(0, 6.28, 6)
    n, m = 30, 19
    top, zf, zb = 0.817, 0.060, -0.060
    g = np.zeros((n, m, 3))
    for j in range(m):
        u = j / (m - 1)
        front = 0.40 + 0.13 * math.sin(2.6 * u + 0.4) + 0.02 * math.sin(9 * u)
        rear = 0.16 + 0.05 * math.sin(3 * u + 1)
        path = [(top - front, zf), (top - front * 0.5, zf), (top - 0.030, zf), (top - 0.004, zf - 0.010), (top + 0.004, zf - 0.030), (top + 0.004, zb + 0.030), (top - 0.004, zb + 0.010), (top - 0.030, zb), (top - rear, zb)]
        q = np.array(path)
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        k = np.linspace(0, 1, n) * s[-1]
        for i in range(n):
            y, z = np.interp(k[i], s, q[:, 0]), np.interp(k[i], s, q[:, 1])
            t = i / (n - 1)
            f = 0.5 + 0.5 * math.sin(15 * u + 3.0 * t + ph[0])
            f2 = 0.5 + 0.5 * math.sin(7 * u - 5 * t + ph[1])
            low = min(1.0, (top + 0.004 - y) / 0.05)
            out = 0.004 + (0.020 * f + 0.012 * f2) * (0.35 + 0.65 * low)
            side = 1 if z > 0.02 else -1 if z < -0.02 else 0
            x = -0.150 + 0.420 * u + (0.030 * math.sin(4 * t + ph[2]) - 0.05 * max(0.45 - t, 0) * (1 - 2 * u))
            g[i, j] = (x, y + (out if side == 0 else out * 0.5 * (1 - low)), z + side * out * low)
    v, u = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m), indexing="ij")
    cloth(p, g[::-1], 0.007, mat="stoff", color="#ffffff", cell="b_tuch", uv=(u, v))
    return p


# --------------------------------------------------------------------------------------------------- Dusche
DW, DL = 0.830, 1.650


def duschwanne():
    """Gemauerter Sockel mit schmalen hohen Fliesen, darauf die weiße Wanne mit Rand und Abfluss. Ursprung: Wandmitte am Boden, x in den Raum."""
    p = S("wb_duschwanne", wear=0.03, ao=0.08)
    p.box("matt", (DW / 2, 0.045, 0), (DW - 0.012, 0.090, DL), FUGE, n=0)
    p.box("matt", (DW - 0.016, 0.095, 0), (0.020, 0.190, DL), FUGE, n=0)
    r = seed("sockel")
    for i in range(17):
        z0 = -DL / 2 + i * DL / 17
        p.box("keramik", (DW - 0.004, 0.0955, z0 + DL / 34), (0.008, 0.186, DL / 17 - 0.0035), "#e4e2db" if r.random() < 0.6 else "#dddbd4", n=0)
    c = (DW / 2, 0)
    rb = lambda i, y, rad, k=0.0: ringbox(DW - 2 * i, DL - 2 * i, y, rad, 4, (c[0], k))
    ringe(p, "emaille", [rb(0.010, 0.189, 0.010), rb(0.0, 0.190, 0.012), rb(0.0, 0.214, 0.012), rb(0.003, 0.2195, 0.012), rb(0.010, 0.221, 0.014), rb(0.052, 0.221, 0.055), rb(0.060, 0.2185, 0.060), rb(0.068, 0.208, 0.065), rb(0.088, 0.120, 0.075),
                         rb(0.110, 0.106, 0.080), rb(0.300, 0.102, 0.004)], "#e8e7e2")
    p.box("emaille", (DW / 2, 0.096, 0), (0.232, 0.012, 1.052), "#e8e7e2", n=0)
    old = turned(p, np.eye(3), (DW / 2, 0.1015, 0.025))
    p.lathe("chrom", [(0.045, 0.0), (0.043, 0.004), (0.030, 0.0055), (0, 0.006)], CHROM, seg=24, crease=60)
    for k in range(6):
        a = k * math.pi / 3
        p.lathe("matt", [(0.0055, 0.0064), (0, 0.0066)], "#2a2a2a", seg=8, center=(0.020 * math.sin(a), 0, 0.020 * math.cos(a)))
    back(p, old)
    return p


def duschtuer():
    """Schiebetüren im Alurahmen, drei Flügel mit mattem Glas, alle auf eine Seite (−z) geschoben; der Einstieg (+z) ist offen."""
    p = S("wb_duschtuer", ground=False, wear=0.04, ao=0.0)
    x = DW - 0.026
    y0, y1 = 0.2215, 2.025
    p.box("alu", (x, y0 + 0.016, 0), (0.052, 0.032, DL), ALU, bevel=0.003, n=2)
    p.box("alu", (x, y0 + 0.036, 0), (0.030, 0.010, DL), "#9fa2a4", bevel=0.001)
    p.box("alu", (x, y1 - 0.024, 0), (0.056, 0.048, DL), ALU, bevel=0.005, n=2)
    for s in (-1, 1):
        p.box("alu", (x, (y0 + y1) / 2, s * (DL / 2 - 0.016)), (0.044, y1 - y0 - 0.060, 0.030), ALU, bevel=0.003, n=2)
    ym, h = (y0 + y1) / 2 - 0.004, y1 - y0 - 0.082
    for k, (dx, z) in enumerate(((0.016, -0.445), (0.0, -0.408), (-0.016, -0.370))):
        w = 0.655
        for s in (-1, 1):
            p.box("alu", (x + dx, ym, z + s * (w / 2 - 0.0125)), (0.0135, h, 0.025), ALU, bevel=0.0025, n=2)
        for s in (-1, 1):
            p.box("alu", (x + dx, ym + s * (h / 2 - 0.011), z), (0.0130, 0.022, w - 0.05), ALU, bevel=0.002)
        p.box("plastik", (x + dx, ym, z), (0.0045, h - 0.044, w - 0.05), "#c9c8c1", n=0)
    p.tube("alu", bend([(x + 0.018, 1.02, -0.130), (x + 0.040, 1.02, -0.130), (x + 0.040, 1.16, -0.130), (x + 0.018, 1.16, -0.130)], 0.01, 3), 0.0045, ALU, sides=8)
    p.solid((DW - 0.02, 1.0, -0.405), (0.05, 2.0, 0.72))
    return p


def brause():
    """Stange mit Schieber und schwarzer Handbrause, Einhebelmischer daneben, Schlauch im Bogen. Wand bei x = 0, Raum +x, y ab Boden."""
    p = S("wb_brause", ground=False, wear=0.05, ao=0.03)
    z0 = 0.325
    for y in (1.40, 1.96):
        p.lathe("chrom", [(0.020, 0.0), (0.020, 0.006), (0.012, 0.012), (0.012, 0.056), (0.0145, 0.060), (0.0145, 0.066), (0, 0.068)], CHROM, seg=16, axis="x", center=(0.010, y, z0))
    bar = 0.054
    p.tube("chrom", [(bar, 1.370, z0), (bar, 1.990, z0)], 0.0100, CHROM, sides=14)
    p.lathe("plastik", [(0.0100, 1.830), (0.0190, 1.832), (0.0190, 1.882), (0.0100, 1.884)], "#2a2a2c", seg=16, center=(bar, 0, z0))
    p.tube("plastik", [(bar + 0.012, 1.857, z0), (bar + 0.040, 1.862, z0)], 0.0125, "#2a2a2c", sides=10)
    # Handbrause: Chromgriff, schwarzer Kopf schaut schräg nach unten in die Wanne
    a, b = np.array([bar + 0.036, 1.800, z0]), np.array([bar + 0.075, 1.945, z0])
    p.tube("chrom", [a - (b - a) * 0.12, a, (a + b) / 2, b], [0.0100, 0.0115, 0.0125, 0.0140], CHROM, sides=12)
    old = turned(p, rot(90, 0, 0) @ rot(0, 62), tuple(b + (0.012, 0.010, 0)))
    p.lathe("plastik", [(0, 0.026), (0.022, 0.024), (0.046, 0.008), (0.050, 0.0), (0.049, -0.006)], "#232326", seg=26, crease=60)
    p.lathe("plastik", [(0.049, -0.006), (0.042, -0.009), (0, -0.010)], "#3a3a3d", seg=26)
    for q, k in ((0.032, 12), (0.016, 6)):
        for i in range(k):
            t = 2 * math.pi * i / k
            p.lathe("gummi", [(0.0018, -0.0085), (0.0012, -0.0125), (0, -0.0125)], "#8a8d90", seg=5, center=(q * math.sin(t), 0, q * math.cos(t)))
    back(p, old)
    # Mischer: zwei Rosetten, liegender Körper, Hebel, Abgang für den Schlauch
    y, zm = 1.150, 0.045
    for s in (-1, 1):
        p.lathe("chrom", [(0.031, 0.010), (0.031, 0.015), (0.022, 0.026), (0.015, 0.028), (0.015, 0.055)], CHROM, seg=18, axis="x", center=(0, y, zm + s * 0.075))
    p.lathe("chrom", [(0, -0.102), (0.020, -0.100), (0.0225, -0.092), (0.0225, -0.030), (0.027, -0.024), (0.027, 0.024), (0.0225, 0.030), (0.0225, 0.092), (0.020, 0.100), (0, 0.102)], CHROM, seg=18, axis="z", center=(0.062, y, zm))
    p.lathe("chrom", [(0.021, 0.020), (0.023, 0.026), (0.023, 0.046), (0.016, 0.054), (0, 0.056)], CHROM, seg=18, center=(0.062, y, zm))
    p.tube("chrom", smooth([(0.066, y + 0.046, zm), (0.110, y + 0.062, zm), (0.158, y + 0.070, zm)], 3), [0.010, 0.0095, 0.009, 0.0085, 0.008, 0.0075, 0.0065], CHROM, sides=10, flat=0.7)
    p.lathe("chrom", [(0.0115, -0.052), (0.0115, -0.018)], CHROM, seg=8, center=(0.062, y, zm))
    end = tuple(a - (b - a) * 0.10)
    hose = smooth([(0.062, y - 0.045, zm), (0.064, 1.000, zm - 0.005), (0.075, 0.905, zm - 0.050), (0.085, 0.930, zm - 0.105), (0.088, 1.060, zm - 0.090), (0.090, 1.300, zm + 0.060), (0.092, 1.560, zm + 0.190), (0.092, 1.720, z0 - 0.020), end], 5)
    p.tube("chrom", hose, 0.0068, "#b9bcbf", sides=8)
    return p


# --------------------------------------------------------------------------------------------------- WC, Kleinzeug
def wc():
    """Stand-WC mit breitem, eckigem Spülkasten, ovaler Sitz, Deckel an den Kasten gelehnt, Eckventil mit Schlauch."""
    p = S("wb_wc", wear=0.03, ao=0.08)
    n = 36
    # Fuß und Becken in einem Stück, innen hinab bis zum Wasser
    o = lambda w, d, y, z, e=2.2: oval(w, d, y, e, n, (0, z), 2.9)
    rows = [o(0.02, 0.02, 0.0, 0.33), o(0.225, 0.400, 0.0, 0.330), o(0.232, 0.408, 0.006, 0.330), o(0.215, 0.385, 0.060, 0.332), o(0.205, 0.370, 0.150, 0.340), o(0.235, 0.400, 0.230, 0.355), o(0.300, 0.450, 0.310, 0.385),
            o(0.345, 0.485, 0.365, 0.405), o(0.356, 0.494, 0.388, 0.408), o(0.354, 0.492, 0.398, 0.408), o(0.342, 0.480, 0.402, 0.408), o(0.262, 0.372, 0.402, 0.425), o(0.250, 0.360, 0.396, 0.425), o(0.236, 0.340, 0.350, 0.425), o(0.170, 0.250, 0.250, 0.415),
            o(0.120, 0.170, 0.200, 0.405), o(0.02, 0.02, 0.199, 0.405)]
    ringe(p, "keramik", rows, KER)
    p.lathe("lack", [(0.080, 0.214), (0, 0.2145)], "#a9b8bb", seg=24, center=(0, 0, 0.408))
    # Sitz: flacher Wulst
    ringe(p, "plastik", [o(0.262, 0.350, 0.404, 0.432), o(0.360, 0.448, 0.404, 0.420), o(0.374, 0.460, 0.410, 0.420), o(0.374, 0.460, 0.418, 0.420), o(0.352, 0.440, 0.4275, 0.421), o(0.300, 0.386, 0.4300, 0.427), o(0.254, 0.340, 0.4270, 0.432), o(0.236, 0.322, 0.416, 0.433),
                         o(0.240, 0.326, 0.406, 0.433), o(0.262, 0.350, 0.404, 0.432)], "#e6e4dd")
    # Deckel: steht hoch und lehnt am Kasten
    old = turned(p, rot(0, -84), (0, 0.430, 0.226))
    d = lambda k, y: [(x, y, z) for x, _, z in oval(0.372 * k, 0.430 * k, 0, 2.2, n, (0, 0.215), 2.9)]
    ringe(p, "plastik", [d(0.02, 0.004), d(0.90, 0.004), d(0.985, 0.0), d(1.0, 0.004), d(1.0, 0.012), d(0.97, 0.018), d(0.80, 0.021), d(0.02, 0.023)], "#e6e4dd")
    back(p, old)
    for s in (-1, 1):
        p.lathe("plastik", [(0, -0.018), (0.012, -0.018), (0.012, 0.018), (0, 0.018)], "#dcdad3", seg=12, axis="x", center=(s * 0.075, 0.424, 0.214))
        p.lathe("chrom", [(0.011, 0.400), (0.011, 0.416)], CHROM, seg=12, center=(s * 0.075, 0, 0.214))
    # Spülkasten: nach unten schmaler, Deckel steht über, Taste
    ringe(p, "keramik", [ringbox(w, dd, y, 0.022, 4, (0, z)) for w, dd, y, z in ((0.02, 0.02, 0.430, 0.09), (0.330, 0.140, 0.430, 0.085), (0.346, 0.152, 0.440, 0.0855), (0.372, 0.166, 0.600, 0.0875), (0.380, 0.170, 0.772, 0.088))], KER)
    ringe(p, "keramik", [ringbox(w, dd, y, 0.024, 4, (0, z)) for w, dd, y, z in ((0.370, 0.165, 0.771, 0.088), (0.392, 0.180, 0.773, 0.092), (0.398, 0.184, 0.780, 0.0935), (0.398, 0.184, 0.800, 0.0935), (0.390, 0.176, 0.808, 0.0935), (0.02, 0.02, 0.811, 0.0935))], KER)
    p.box("chrom", (0, 0.8118, 0.094), (0.070, 0.006, 0.038), CHROM, bevel=0.0025, n=2)
    p.lathe("keramik", [(0.045, 0.360), (0.045, 0.432)], KER, seg=18, center=(0, 0, 0.120))
    p.box("keramik", (0, 0.370, 0.150), (0.150, 0.060, 0.110), KER, bevel=0.015, n=2)
    # Eckventil rechts, Schlauch zum Kasten
    old = turned(p, np.eye(3), (0.265, 0.520, 0.001))
    p.lathe("chrom", [(0.027, 0), (0.027, 0.004), (0.012, 0.012), (0.010, 0.044), (0.014, 0.046), (0.014, 0.064), (0.009, 0.066), (0.009, 0.074), (0.018, 0.076), (0.018, 0.088), (0, 0.090)], CHROM, seg=12, axis="z")
    p.tube("chrom", smooth([(0, 0.006, 0.055), (0.004, 0.050, 0.060), (-0.020, 0.105, 0.068), (-0.082, 0.118, 0.075)], 4), 0.0055, "#b9bcbf", sides=8)
    back(p, old)
    p.solid((0, 0.425, 0.32), (0.38, 0.85, 0.64))
    return p


def papierhalter():
    """Verchromter Halter mit Klappe, Rolle darunter. Ursprung: Wand, Achse der Rolle bei y = 0."""
    p = S("wb_papierhalter", ground=False, wear=0.05, ao=0.04)
    p.box("chrom", (0, 0.050, 0.004), (0.060, 0.060, 0.008), CHROM, bevel=0.003, n=2)
    p.tube("chrom", bend([(0.066, 0.045, 0.006), (0.066, 0.0, 0.064), (-0.066, 0.0, 0.064)], 0.012, 3), 0.0042, CHROM, sides=8)
    p.tube("chrom", [(-0.030, 0.045, 0.006), (0.066, 0.045, 0.006)], 0.0042, CHROM, sides=8)
    q = [(z, y) for z, y in ((0.010, 0.064), (0.040, 0.066), (0.075, 0.060), (0.105, 0.040), (0.122, 0.008), (0.126, -0.022))]
    cloth(p, [[(x, y, z) for x in (-0.068, -0.034, 0, 0.034, 0.068)] for z, y in q], 0.0016, mat="chrom", color="#d3d6d9", size=0.2)
    p.lathe("stoff", [(0.0195, -0.049), (0.050, -0.049), (0.052, -0.046), (0.052, 0.046), (0.050, 0.049), (0.0195, 0.049)], "#e8e5dd", seg=26, axis="x", center=(0, -0.0145, 0.064), crease=50)
    p.lathe("karton", [(0.0195, 0.049), (0.0195, -0.049)], "#b89a72", seg=16, axis="x", center=(0, -0.0145, 0.064))
    p.sheet("papier", __import__("shapely.geometry", fromlist=["box"]).box(-0.048, -0.105, 0.048, -0.014), 0.1155, "#e8e5dd")
    return p


def boiler():
    """Kleiner weißer Durchlauferhitzer mit abgeschrägter Vorderkante, dunklem Sichtfeld und zwei Rohren in die Wand. Mitte an der Wand."""
    p = S("wb_boiler", ground=False, wear=0.04, ao=0.05)
    ringe(p, "plastik", [[(x, y, z) for x, _, z in ringbox(w, d, 0, 0.014, 3, (0, d / 2 + 0.002))] for w, d, y in ((0.02, 0.02, -0.210), (0.190, 0.100, -0.210), (0.198, 0.112, -0.204), (0.200, 0.120, -0.185), (0.200, 0.120, 0.185), (0.198, 0.106, 0.204), (0.190, 0.094, 0.210), (0.02, 0.02, 0.211))], "#e9e7e1")
    p.box("plastik", (-0.052, -0.120, 0.1218), (0.040, 0.112, 0.003), "#d6d4cd", bevel=0.001)
    p.box("keramik", (-0.052, -0.120, 0.1232), (0.030, 0.100, 0.0025), "#17171a", bevel=0.001)
    p.lathe("plastik", [(0.0075, 0.121), (0.0065, 0.128), (0, 0.129)], "#c9c7c0", seg=12, axis="z", center=(-0.052, -0.052, 0))
    for x in (-0.03, 0.03):
        p.tube("chrom", bend([(x, -0.205, 0.045), (x, -0.262, 0.045), (x, -0.262, 0.0)], 0.018, 4), 0.0065, CHROM, sides=10)
        p.lathe("chrom", [(0.018, 0), (0.017, 0.005), (0.007, 0.009)], CHROM, seg=14, axis="z", center=(x, -0.262, 0))
    return p


def matte():
    """Graue, flauschige Badematte, leicht verknittert."""
    p = S("wb_matte", wear=0.0, ao=0.04)
    r = seed("matte")
    ph = r.uniform(0, 6.28, 6)
    n, m = 21, 27
    g = np.zeros((n, m, 3))
    for i in range(n):
        for j in range(m):
            u, v = j / (m - 1) * 2 - 1, i / (n - 1) * 2 - 1
            e = (1 - abs(u) ** 8) * (1 - abs(v) ** 8)
            y = 0.004 + 0.010 * e + e * (0.0035 * math.sin(21 * u + 3 * math.sin(9 * v + ph[0])) * math.sin(17 * v + ph[1]) + 0.012 * max(0, math.sin(3.1 * u + 2.0 * v + ph[2])) ** 6)
            g[i, j] = (u * 0.275 + 0.008 * math.sin(5 * v + ph[3]), y, v * 0.210 + 0.008 * math.sin(4 * u + ph[4]))
    k = np.clip(0.80 + 22 * (g[..., 1] - 0.008), 0.62, 1.25)[..., None]
    skin(p, "strick", g, np.clip(k * np.array(srgb("#85878a")), 0, 1), flip=False, size=0.10)
    rim = np.concatenate([g[0, :], g[1:, -1], g[-1, -2::-1], g[-2:0:-1, 0]])
    low = rim * (1, 0, 1)
    nn, _ = normals(np.stack([np.r_[rim, rim[:1]], np.r_[low, low[:1]]]), True)
    skin(p, "strick", [rim, low], "#6a6c6f", close=True, flip=float((nn[0, :-1] * rim).sum()) < 0, size=0.10)
    return p


def keil():
    p = S("wb_keil", wear=0.3, ao=0.05)
    skin(p, "eiche", [[(x, y, z) for x in (-0.022, 0.022)] for y, z in ((0.0, 0.055), (0.004, 0.055), (0.030, -0.055), (0.0, -0.055))], "#8a5f3c", flip=False, size=0.2)
    for s in (-1, 1):
        q = [(s * 0.022, 0.0, 0.055), (s * 0.022, 0.004, 0.055), (s * 0.022, 0.030, -0.055), (s * 0.022, 0.0, -0.055)]
        skin(p, "eiche", [[q[0], q[1]], [q[3], q[2]]], "#8a5f3c", flip=s < 0, size=0.2)
    return p


BUILD = [waschbecken, seifen, ablage, spiegel, partial(rundleuchte, True), partial(rundleuchte, False), schalter_creme, rohrkasten, handtuch, haengeschrank, wasseranschluss, eckventil, treteimer, besen,
         heizkoerper, badetuch, duschwanne, duschtuer, brause, wc, papierhalter, boiler, matte, keil]
