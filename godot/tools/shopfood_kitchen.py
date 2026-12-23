"""Imbiss und Nudelbar: Pizzaofen, Pizza, Wokherd, Suppentopf, Dampfkörbe, Schalen, Papierlaterne, Winkekatze (Auftrag 64). Aufruf über build_shop_food.py."""
import math

import numpy as np
from shapely.geometry import Polygon

from shopfood_doener import STEEL, STEEL_DARK, heap, pan
from shopkit import Shop, arc3, fit_text, mix, rot, rrect, seed, srgb


def cells(s):
    im, d = s.cell("pizzakarton", 200, 200, "#c9a274")
    d.ellipse((22, 22, 178, 178), outline="#a5281c", width=5)
    d.pieslice((60, 58, 140, 138), 60, 120, fill="#a5281c")
    d.ellipse((92, 108, 102, 118), fill="#c9a274")
    d.ellipse((104, 116, 112, 124), fill="#c9a274")
    fit_text(d, (40, 34, 160, 70), "Pizza", "brush", "#a5281c")
    fit_text(d, (46, 142, 154, 162), "ofenfrisch & heiß", "script", "#2f5a2b")
    im, d = s.cell("sojasosse", 90, 100, "#8e1a14")
    d.rectangle((6, 6, 84, 94), outline="#e8c25a", width=3)
    fit_text(d, (12, 14, 78, 52), "SOJA", "condensed", "#f6e2a0")
    fit_text(d, (12, 54, 78, 84), "salzig, kräftig", "script", "#f6e2a0")
    im, d = s.cell("schale_muster", 256, 40, "#f3eee2")
    d.rectangle((0, 0, 256, 5), fill="#a8231a")
    d.rectangle((0, 34, 256, 37), fill="#a8231a")
    for k in range(16):
        x = k * 16
        d.line([(x + 2, 28), (x + 2, 12), (x + 13, 12), (x + 13, 24), (x + 7, 24), (x + 7, 18)], fill="#a8231a", width=2)
    im, d = s.cell("ofenfenster", 200, 60, "#2a0d04")
    for k in range(3):
        y = 10 + k * 17
        d.rectangle((0, y, 200, y + 3), fill="#ff8c2a")
    for k in range(40):
        d.line((k * 5, 0, k * 5, 60), fill="#3a1408")


# --------------------------------------------------------------------------------------------------- Pizza
def _pizza(p, c, r, kind, name):
    rng = seed("pizza" + name)
    seg, prof = 26, [(0.0, 0.014, 0), (0.45, 0.015, 0), (0.80, 0.014, 0), (0.86, 0.022, 1), (0.93, 0.030, 1), (0.99, 0.020, 1), (1.0, 0.004, 1)]
    pos, col, tri = [], [], []
    for q, y, crust in prof:
        for k in range(seg):
            a = 2 * math.pi * k / seg
            w = 1 + 0.02 * math.sin(3 * a + 1)
            pos.append((r * q * w * math.sin(a), y + (rng.uniform(-0.002, 0.004) if crust or q else 0), r * q * w * math.cos(a)))
            if crust:
                col.append(mix("#c98a42", "#6d3a18", max(0, rng.normal(0.25, 0.3))))
            else:
                col.append(mix("#e9b64a", "#c9421f", min(1, max(0, rng.normal(0.35, 0.35)))))
    for j in range(len(prof) - 1):
        for k in range(seg):
            a, b = j * seg + k, j * seg + (k + 1) % seg
            tri += [(a, a + seg, b + seg), (a, b + seg, b)]
    pos, tri = np.array(pos), np.array(tri)
    n = np.zeros_like(pos)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    for k in range(3):
        np.add.at(n, tri[:, k], g)
    n[:seg] = (0, 1, 0)
    p.add("essen", pos + np.asarray(c, float), n, tri, np.clip(np.array(col), 0, 1))
    for k in range(13):
        a, q = k * 2.4 + rng.uniform(-0.2, 0.2), r * 0.76 * math.sqrt((k + 0.5) / 13)
        at = (c[0] + q * math.sin(a), c[1] + 0.0155, c[2] + q * math.cos(a))
        if kind == "salami":
            p.lathe("feucht", [(r * 0.115, 0), (r * 0.115, 0.003), (r * 0.09, 0.002), (0, 0.002)], mix("#a8281a", "#7d1a12", rng.random()), seg=10, center=at)
        elif k % 3 == 0:
            p.blob("feucht", at, (0.012, 0.004, 0.006), "#2f6a24", seg=6, rings=3, turn=rot(rng.uniform(0, 360)))
        else:
            p.blob("feucht", at, (rng.uniform(0.014, 0.022), 0.005, rng.uniform(0.012, 0.02)), "#f6ecc8", rough=0.4, name=str(k), seg=8, rings=3)


def pizza_salami():
    p = Shop("pizza_salami", ao=0.02)
    _pizza(p, (0, 0, 0), 0.15, "salami", "a")
    p.lathe("alu", [(0, 0), (0.158, 0), (0.165, 0.008), (0.163, 0.009), (0.155, 0.003), (0, 0.003)], "#9a9d9f", seg=26)
    return p


def pizza_margherita():
    p = Shop("pizza_margherita", ao=0.02)
    _pizza(p, (0, 0, 0), 0.15, "marg", "b")
    p.lathe("alu", [(0, 0), (0.158, 0), (0.165, 0.008), (0.163, 0.009), (0.155, 0.003), (0, 0.003)], "#9a9d9f", seg=26)
    return p


def pizzakartons():
    p = Shop("pizzakartons", ao=0.08)
    rng = seed("kartons")
    for k in range(9):
        t = rot(rng.normal(0, 3))
        p.place((rng.normal(0, 0.006), k * 0.039 + 0.02, rng.normal(0, 0.006)), t)
        p.box("karton", (0, 0, 0), (0.33, 0.039, 0.33), mix("#c9a274", "#b38b5c", rng.random()), bevel=0.003)
    p.label("pizzakarton", (0, 0.0198, 0), (0.32, 0.32), turn=rot(0, -90))
    p.place()
    return p


def pizzaofen():
    """Zwei Backkammern übereinander auf Untergestell, 1,1 × 0,8, 1,72 hoch. Obere Klappe offen: Man sieht Glut und Pizza. Vorn +z."""
    p = Shop("pizzaofen", split=0.3, ao=0.12)
    p.wear, p.fett = 0.67, 1.0
    W, D = 1.1, 0.8
    for x in (-0.5, 0.5):
        for z in (-0.34, 0.34):
            p.box("stahl", (x, 0.4, z), (0.045, 0.8, 0.045), STEEL, bevel=0.004)
    p.box("stahl", (0, 0.22, 0), (W - 0.06, 0.02, D - 0.1), STEEL_DARK, bevel=0.003)
    p.box("stahl", (0, 0.81, 0), (W, 0.034, D - 0.03), STEEL_DARK, bevel=0.003)
    for k in range(2):
        y = 0.82 + k * 0.42
        fr = rrect(W, 0.42, 0.006, (0, 0.21)).difference(rrect(0.78, 0.2, 0.004, (-0.08, 0.2)))
        p.place((0, y, D / 2 - 0.02), None)
        p.plate("stahl", fr, 0, 0.02, "#b9bec2", bevel=0.003)
        p.place()
        for s in (-1, 1):
            p.box("stahl", (s * (W / 2 - 0.006), y + 0.21, -0.005), (0.012, 0.42, D - 0.01), "#a9aeb3", n=0)
        p.box("stahl", (0, y + 0.414, -0.005), (W, 0.012, D - 0.01), "#a9aeb3", n=0)
        p.box("stahl", (0, y + 0.21, -D / 2 + 0.006), (W, 0.42, 0.012), "#8a8f94", n=0)
        # Kammer
        p.box("eisen", (0, y + 0.075, -0.005), (W - 0.012, 0.012, D - 0.02), "#2a1a12", n=0)
        p.box("terrakotta", (-0.08, y + 0.09, 0), (0.80, 0.02, D - 0.06), "#8a6a50", n=0)
        p.box("eisen", (-0.08, y + 0.31, 0), (0.80, 0.014, D - 0.06), "#1b1512", n=0)
        p.box("eisen", (-0.08, y + 0.2, -D / 2 + 0.03), (0.80, 0.22, 0.012), "#2a1a12", n=0)
        for s in (-1, 1):
            p.box("eisen", (-0.08 + s * 0.396, y + 0.2, 0), (0.008, 0.22, D - 0.06), "#2a1a12", n=0)
        p.glow = 3.0
        for j in range(4):
            p.rod("licht", (-0.45, y + 0.299, -0.26 + j * 0.15), (0.29, y + 0.299, -0.26 + j * 0.15), 0.006, "#ff6a1e", sides=6)
        p.glow = 0.0
        # Klappe: oben offen nach unten geklappt, unten zu mit Fenster
        p.place((-0.08, y + 0.10, D / 2 + 0.0005), rot(0, 78 if k else 0))
        p.box("stahl", (0, 0.10, 0.01), (0.80, 0.205, 0.024), "#c3c8cc", bevel=0.006)
        if not k:
            p.glow = 0.9
            p.label("ofenfenster", (0, 0.10, 0.0225), (0.5, 0.09))
            p.glow = 0.0
        for s in (-1, 1):
            p.rod("chrom", (s * 0.3, 0.175, 0.022), (s * 0.3, 0.175, 0.05), 0.006, "#c9cdd0")
        p.rod("plastik", (-0.33, 0.175, 0.052), (0.33, 0.175, 0.052), 0.012, "#1a1a1b", sides=10)
        p.place()
        # Bedienfeld
        p.box("matt", (0.44, y + 0.21, D / 2 + 0.001), (0.16, 0.34, 0.006), "#1d1f22", bevel=0.002)
        for j in range(3):
            p.lathe("plastik", [(0.024, 0), (0.024, 0.012), (0.017, 0.02), (0, 0.022)], "#c9cdd0", seg=14, axis="z", center=(0.44, y + 0.31 - j * 0.085, D / 2 + 0.004))
            p.box("lack", (0.44, y + 0.32 - j * 0.085, D / 2 + 0.0258), (0.003, 0.018, 0.001), "#b3261b", n=0)
        p.glow = 2.6
        p.lathe("licht", [(0.007, 0), (0, 0.004)], "#ff8a2a", seg=8, axis="z", center=(0.44, y + 0.06, D / 2 + 0.005))
        p.glow = 0.0
    _pizza(p, (-0.24, 1.337, 0.14), 0.15, "salami", "c")
    _pizza(p, (0.1, 1.337, 0.1), 0.15, "marg", "d")
    p.marks["licht"] = (-0.08, 1.38, 0.5)
    p.marks["oben"] = (0, 1.66, 0)
    p.solid((0, 0.85, 0), (W, 1.7, D))
    return p


def pizzaschaufel():
    """Lehnt an der Wand: Ursprung am Fuß, Wand bei −z."""
    p = Shop("pizzaschaufel", ao=0.05)
    p.place((0, 0, 0.2), rot(0, -7))
    p.rod("eiche", (0, 0.01, 0), (0, 1.15, 0), 0.014, "#a87f52", sides=8)
    p.plate("alu", rrect(0.3, 0.34, 0.03, (0, 1.32)), -0.0015, 0.0015, "#b4b9bd")
    p.place()
    return p


def currywurst():
    p = Shop("currywurst", ao=0.04)
    rng = seed("curry")
    p.box("papier", (0, 0.004, 0), (0.10, 0.004, 0.17), "#f1ebdd", n=0)
    for s, w, d in ((rot(0, 0), 0.1, 0.17),):
        for sx in (-1, 1):
            p.rbox("papier", (sx * 0.057, 0.018, 0), (0.002, 0.036, 0.18), "#f1ebdd", n=0, turn=rot(0, 0, -sx * 22))
            p.rbox("papier", (0, 0.018, sx * 0.092), (0.112, 0.036, 0.002), "#f1ebdd", n=0, turn=rot(0, sx * 22))
    for k in range(9):
        p.blob("feucht", (0.02 * (-1) ** k, 0.022, -0.068 + k * 0.017), (0.02, 0.015, 0.012), "#9a4a22", seg=9, rings=5, turn=rot(rng.uniform(-30, 30)))
    p.blob("feucht", (0, 0.032, 0), (0.042, 0.013, 0.074), "#a3200f", rough=0.1, seg=14, rings=6)
    for k in range(20):
        cx, cz = float(np.clip(rng.normal(0, 0.014), -0.028, 0.028)), float(np.clip(rng.normal(0, 0.026), -0.05, 0.05))
        p.rbox("essen", (cx, 0.0315 + 0.013 * math.sqrt(1 - (cx / 0.042) ** 2 - (cz / 0.074) ** 2), cz), (0.003, 0.001, 0.003), "#d9a02a", n=0)
    p.rod("kiefer", (0.02, 0.04, 0.03), (0.06, 0.075, 0.1), 0.0025, "#e0c48c", sides=5)
    return p


def wurstrost():
    """Bratplatte mit Würsten, 0,6 breit, steht auf dem Tisch."""
    p = Shop("wurstrost", ao=0.1)
    p.wear, p.fett = 0.67, 1.0
    p.box("stahl", (0, 0.09, 0), (0.62, 0.15, 0.48), STEEL_DARK, bevel=0.008)
    p.box("eisen", (0, 0.168, 0.0), (0.58, 0.01, 0.42), "#1c1a18", bevel=0.002)
    for x in (-0.25, 0.25):
        for z in (-0.18, 0.18):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.02)], "#111111", seg=8, center=(x, 0, z))
    p.box("stahl", (0, 0.22, -0.23), (0.62, 0.12, 0.012), STEEL, bevel=0.003)
    for s in (-1, 1):
        p.box("stahl", (s * 0.304, 0.2, 0), (0.01, 0.08, 0.46), STEEL, bevel=0.003)
    rng = seed("würste")
    for k in range(8):
        x = -0.24 + k * 0.058
        a, b = (x + rng.normal(0, 0.004), 0.188, -0.1), (x + rng.normal(0, 0.006), 0.188, 0.08)
        p.tube("feucht", [(a[0], 0.188, -0.108), a, (x + 0.004, 0.19, -0.01), b, (b[0], 0.188, 0.088)], 0.0155, mix("#8a3f1a", "#b8652c", rng.random()), sides=9, cap=False)
        for e in (a, b):
            p.blob("feucht", (e[0], 0.188, e[2] + (0.008 if e is b else -0.008)), (0.0155, 0.0155, 0.014), "#8a4a20", seg=9, rings=6)
    for k in range(3):
        p.lathe("plastik", [(0.02, 0), (0.02, 0.014), (0, 0.017)], "#1a1b1d", seg=12, axis="z", center=(-0.2 + k * 0.1, 0.09, 0.24))
    p.glow = 2.5
    p.lathe("licht", [(0.006, 0), (0, 0.004)], "#ff5a2a", seg=8, axis="z", center=(0.2, 0.09, 0.24))
    p.glow = 0.0
    return p


# --------------------------------------------------------------------------------------------------- Nudelbar
def wokherd():
    """Wokherd mit zwei Flammen, Wok mit Gemüse und Nudeln, großer Topf mit Brühe, Wasserhahn und Spritzschutz. 1,4 × 0,7, Platte 0,84, Bedienung +z."""
    p = Shop("wokherd", split=0.3, ao=0.14)
    p.wear, p.fett = 0.67, 1.0
    W, D = 1.4, 0.7
    p.box("stahl", (0, 0.44, 0), (W, 0.76, D - 0.04), "#a9aeb3", bevel=0.006)
    p.box("matt", (0, 0.03, -0.02), (W - 0.06, 0.06, D - 0.12), "#17181a", n=0)
    p.box("stahl", (0, 0.835, 0), (W, 0.03, D), "#b9bec2", bevel=0.005)
    p.box("stahl", (0, 1.1, -D / 2 + 0.01), (W, 0.5, 0.016), "#b9bec2", bevel=0.003)
    for k, x in enumerate((-0.36, 0.36)):
        p.lathe("eisen", [(0.2, 0.848), (0.2, 0.93), (0.175, 0.94 if k else 0.954), (0.165, 0.848)], "#24211f", seg=26, center=(x, 0, 0.02))
        p.lathe("eisen", [(0.16, 0.848), (0.16, 0.866), (0, 0.868)], "#24211f", seg=20, center=(x, 0, 0.02))
        p.glow = 3.2
        for j in range(14):
            a = 2 * math.pi * j / 14
            p.lathe("licht", [(0.0075, 0), (0.009, 0.014), (0, 0.045 + 0.012 * (j % 3))], "#3f8cff" if j % 4 else "#ffb060", seg=5, center=(x + 0.13 * math.sin(a), 0.865, 0.02 + 0.13 * math.cos(a)))
        p.glow = 0.0
        p.lathe("plastik", [(0.026, 0), (0.026, 0.014), (0.018, 0.024), (0, 0.026)], "#1a1b1d", seg=14, axis="z", center=(x, 0.76, D / 2 - 0.02))
        p.box("lack", (x, 0.772, D / 2 + 0.0065), (0.003, 0.018, 0.001), "#f0f0f0", n=0)
    # Wok
    x = -0.36
    outer = [(0, 0.9), (0.09, 0.905), (0.17, 0.945), (0.215, 1.0), (0.225, 1.03)]
    p.lathe("eisen", outer, "#1e1d1c", seg=28, center=(x, 0, 0.02))
    p.lathe("eisen", [(0.225, 1.03), (0.219, 1.032), (0.208, 1.0), (0.165, 0.952), (0.09, 0.915), (0, 0.91)], "#2a2826", seg=28, center=(x, 0, 0.02))
    p.rod("eisen", (x, 1.02, 0.235), (x, 1.05, 0.30), 0.009, "#2a2826")
    p.rod("kiefer", (x, 1.045, 0.29), (x, 1.10, 0.46), 0.015, "#8a6238", sides=8)
    heap(p, (x, 0.955, 0.02), (0.26, 0.26), "#b98a4a", ["#e6c27a", "#d9a85a", "#5f8f34", "#c9421f", "#e88436", "#f0d9a0", "#7a4322"], "wok", h=0.05, count=90, bit=(0.05, 0.004, 0.007), curl=0.35)
    # Topf auf vier Stegen
    x = 0.36
    for a in range(4):
        s, c = math.sin(a * math.pi / 2 + 0.78), math.cos(a * math.pi / 2 + 0.78)
        p.rod("eisen", (x + 0.05 * s, 0.9385, 0.02 + 0.05 * c), (x + 0.185 * s, 0.9385, 0.02 + 0.185 * c), 0.0065, "#24211f", sides=6)
    p.lathe("stahl", [(0, 0.945), (0.17, 0.945), (0.175, 0.955), (0.175, 1.25), (0.182, 1.255), (0.182, 1.262), (0.168, 1.262), (0.166, 1.19)], "#c3c8cc", seg=28, center=(x, 0, 0.02))
    p.lathe("feucht", [(0.166, 1.205), (0, 1.207)], "#b9803a", seg=22, center=(x, 0, 0.02))
    rng = seed("suppe")
    for k in range(16):
        a, q = rng.uniform(0, 6.28), rng.uniform(0, 0.13)
        p.lathe("feucht", [(0.006, 0), (0.0075, 0.001), (0.004, 0.002)], "#6d9a3a", seg=7, center=(x + q * math.sin(a), 1.206, 0.02 + q * math.cos(a)))
    for s in (-1, 1):
        p.tube("chrom", [(x + s * 0.163, 1.2, -0.02), (x + s * 0.205, 1.2, -0.015), (x + s * 0.205, 1.2, 0.055), (x + s * 0.163, 1.2, 0.06)], 0.006, "#c9cdd0", sides=6)
    p.rod("chrom", (x + 0.03, 1.15, 0.0), (x + 0.14, 1.46, -0.09), 0.006, "#c9cdd0", sides=6)
    # Hahn über dem Herd
    p.tube("chrom", [(0, 1.18, -D / 2 + 0.02), (0, 1.36, -D / 2 + 0.03), (0, 1.42, -D / 2 + 0.09), (-0.05, 1.42, -0.12), (-0.05, 1.36, -0.1)], 0.010, "#cfd3d6", sides=8)
    p.marks["dampf"] = (0.36, 1.3, 0.02)
    p.marks["licht"] = (0, 1.15, 0.35)
    p.solid((0, 0.55, 0), (W, 1.1, D))
    return p


def dampfkoerbe():
    p = Shop("dampfkoerbe", ao=0.05)
    p.fett = 0.33
    for k in range(3):
        y = k * 0.0575
        p.lathe("geflecht", [(0.13, y), (0.133, y + 0.003), (0.133, y + 0.056), (0.127, y + 0.058)], "#c9a263", seg=26)
        for yy in (0.008, 0.046):
            p.lathe("kiefer", [(0.1335, y + yy), (0.136, y + yy + 0.004), (0.1335, y + yy + 0.008)], "#a87a3c", seg=26)
    y = 0.172
    p.lathe("geflecht", [(0.126, y), (0.138, y), (0.138, y + 0.02), (0.11, y + 0.038), (0, y + 0.046)], "#d0aa6c", seg=26)
    p.tube("geflecht", [(-0.03, y + 0.044, 0), (-0.02, y + 0.07, 0), (0.02, y + 0.07, 0), (0.03, y + 0.044, 0)], 0.005, "#a87a3c", sides=6)
    return p


def _schale(p, c, full, k=0):
    x, y, z = c
    p.lathe("keramik", [(0, y), (0.038, y), (0.04, y + 0.012), (0.07, y + 0.035), (0.088, y + 0.075), (0.085, y + 0.077), (0.067, y + 0.04), (0.02, y + 0.018), (0, y + 0.018)], "#f3eee2", seg=22, center=(x, 0, z))
    p.wrap("schale_muster", 0.0795, y + 0.053, y + 0.0725, seg=22, center=(x, 0, z), r1=0.0878)
    if full:
        rng = seed("schale%d" % k)
        p.lathe("feucht", [(0.081, y + 0.066), (0, y + 0.067)], "#b9803a", seg=18, center=(x, 0, z))
        for j in range(9):                                             # Nudelschlingen
            a, r = rng.uniform(0, 6.28), rng.uniform(0.02, 0.045)
            o = (x + rng.normal(0, 0.016), z + rng.normal(0, 0.016))
            p.tube("feucht", [(o[0] + r * math.cos(a + t), y + 0.0685 + 0.005 * math.sin(t * 2 + j), o[1] + r * math.sin(a + t)) for t in np.linspace(0, 4.0, 7)], 0.0024, "#f0d48e", sides=4, cap=False)
        p.blob("feucht", (x + 0.035, y + 0.073, z - 0.02), (0.021, 0.009, 0.017), "#f7f1df", seg=10, rings=5)
        p.blob("feucht", (x + 0.035, y + 0.079, z - 0.02), (0.010, 0.005, 0.009), "#e89a2a", seg=8, rings=4)
        for j in range(3):
            p.rbox("feucht", (x - 0.03 + j * 0.013, y + 0.076, z + 0.025), (0.03, 0.004, 0.022), "#8a4a2c", bevel=0.001, turn=rot(30 + j * 8, 14))
        for j in range(9):
            p.lathe("feucht", [(0.003, 0), (0.0042, 0.001), (0.002, 0.002)], "#5f9a34", seg=6, center=(x + rng.normal(0, 0.03), y + 0.0665, z + rng.normal(0, 0.026)))


def nudelschale():
    p = Shop("nudelschale", ao=0.04)
    _schale(p, (0, 0, 0), True)
    for o in (-0.006, 0.006):                                              # Stäbchen liegen über dem Rand
        p.rod("lackholz", (-0.13, 0.082, 0.045 + o), (0.11, 0.080, 0.02 + o * 2.2), 0.003, "#3a1c12", sides=5)
    return p


def schalen_stapel():
    p = Shop("schalen_stapel", ao=0.05)
    for k in range(5):
        _schale(p, (0.001 * (-1) ** k, k * 0.026, 0), False)
    return p


def staebchen():
    p = Shop("staebchen", ao=0.05)
    p.lathe("lackholz", [(0, 0), (0.036, 0), (0.038, 0.004), (0.036, 0.13), (0.032, 0.13), (0.032, 0.03)], "#7d1a14", seg=18)
    rng = seed("staebchen")
    for k in range(18):
        a, r = k * 2.4, 0.025 * math.sqrt((k + 0.5) / 18)
        p.rod("kiefer", (r * math.sin(a) * 0.6, 0.02, r * math.cos(a) * 0.6), (r * math.sin(a) * 1.15, 0.21 + rng.uniform(-0.01, 0.006), r * math.cos(a) * 1.15), 0.0032, "#c9a263" if k % 3 else "#3a1c12", sides=5)
    return p


def sojaflasche():
    p = Shop("sojaflasche", ao=0.04)
    p.fett = 0.67
    p.lathe("lack", [(0, 0), (0.031, 0), (0.033, 0.004), (0.031, 0.06), (0.018, 0.092), (0.014, 0.105)], "#1c0d08", seg=16)
    p.lathe("plastik", [(0.017, 0.1), (0.017, 0.122), (0.008, 0.13), (0, 0.13)], "#c5281c", seg=12)
    p.rod("plastik", (0.012, 0.118, 0), (0.028, 0.124, 0), 0.004, "#c5281c", sides=6)
    p.wrap("sojasosse", 0.0338, 0.012, 0.052, arc=(-70, 70), seg=8)
    return p


def teekanne():
    p = Shop("teekanne", ao=0.05)
    c = "#2f4a42"
    p.lathe("keramik", [(0, 0), (0.05, 0), (0.054, 0.006), (0.072, 0.045), (0.066, 0.085), (0.036, 0.108), (0.033, 0.108)], c, seg=22)
    p.lathe("keramik", [(0.036, 0.108), (0.034, 0.114), (0.01, 0.122), (0.008, 0.128), (0.012, 0.136), (0, 0.141)], c, seg=18)
    p.tube("keramik", [(0.062, 0.045, 0), (0.094, 0.062, 0), (0.108, 0.098, 0)], 0.010, c, sides=8)
    p.tube("geflecht", [(-0.052, 0.09, 0), *arc3((0, 0.095, 0), 0.075, 150, 30, 8, "xy"), (0.052, 0.09, 0)], 0.0045, "#a87a3c", sides=6)
    for x in (-0.12, -0.19):
        p.lathe("keramik", [(0, 0), (0.02, 0), (0.028, 0.05), (0.025, 0.05), (0.018, 0.008), (0, 0.008)], c, seg=16, center=(x, 0, 0.05))
        p.lathe("feucht", [(0.0255, 0.04), (0, 0.041)], "#8a9a3a", seg=14, center=(x, 0, 0.05))
    return p


def winkekatze():
    """Winkende Glückskatze aus glasierter Keramik, goldfarben."""
    p = Shop("winkekatze", ao=0.05)
    g, r = "#d9a83a", "#b3231a"
    p.blob("keramik", (0, 0.075, 0), (0.07, 0.08, 0.06), g, flat=0.93, seg=20, rings=12)
    p.blob("keramik", (0, 0.185, 0.006), (0.066, 0.055, 0.052), g, seg=20, rings=12)
    for s in (-1, 1):
        p.lathe("keramik", [(0.021, 0), (0.012, 0.022), (0, 0.036)], g, seg=8, center=(s * 0.038, 0.222, 0))
        p.lathe("keramik", [(0.011, 0), (0, 0.02)], r, seg=6, center=(s * 0.038, 0.225, 0.008))
        p.blob("lack", (s * 0.025, 0.192, 0.053), (0.009, 0.005, 0.003), "#15120f", seg=8, rings=4)
        p.blob("keramik", (s * 0.035, 0.018, 0.045), (0.024, 0.018, 0.03), g, seg=12, rings=6)
        for k in range(3):
            p.rod("lack", (s * 0.03, 0.176 - k * 0.006, 0.050 - k * 0.0014), (s * 0.062, 0.181 - k * 0.010, 0.036), 0.0009, "#15120f", sides=3)
    p.blob("lack", (0, 0.179, 0.057), (0.005, 0.003, 0.003), r, seg=8, rings=4)
    p.tube("keramik", [(0.055, 0.12, 0.012), (0.082, 0.15, 0.02), (0.084, 0.21, 0.024)], 0.0165, g, sides=10)
    p.blob("keramik", (0.084, 0.222, 0.026), (0.021, 0.023, 0.019), g, seg=12, rings=8)
    p.lathe("lack", [(0.05, 0.133), (0.055, 0.139), (0.05, 0.146)], r, seg=20, center=(0, 0, 0.004))
    p.blob("messing", (0, 0.128, 0.057), (0.011, 0.011, 0.009), "#c9a24a", seg=10, rings=6)
    p.blob("messing", (-0.02, 0.075, 0.062), (0.026, 0.036, 0.008), "#e6c25a", seg=14, rings=6)
    return p


def lampe_laterne():
    """Papierlaterne mit Rippen, Quaste und Goldrand; Farbe über tint."""
    p = Shop("lampe_laterne", ground=False, ao=0.0)
    p.rod("gummi", (0, 0, 0), (0, -0.36, 0), 0.003, "#17110d", sides=5, cap=False)
    prof = []
    n = 14
    for k in range(n + 1):
        t = k / n
        r = 0.08 + 0.13 * math.sin(math.pi * t) ** 0.75
        prof.append((r, -0.74 + 0.36 * t))
        if k < n:
            tm = t + 0.5 / n
            prof.append((0.08 + 0.13 * math.sin(math.pi * tm) ** 0.75 - 0.006, -0.74 + 0.36 * tm))
    p.glow, p.tint = 1.1, True
    p.lathe("papier", prof, "#d92c1a", seg=20)
    p.glow, p.tint = 0.0, False
    for y in (-0.385, -0.755):
        p.lathe("messing", [(0, y), (0.083, y), (0.083, y + 0.026), (0, y + 0.026)], "#c9a24a", seg=18)
    p.rod("lack", (0, -0.75, 0), (0, -0.80, 0), 0.004, "#c5281c", sides=5)
    p.blob("messing", (0, -0.808, 0), (0.012, 0.012, 0.012), "#c9a24a", seg=8, rings=5)
    p.lathe("stoff_fein", [(0, -0.815), (0.010, -0.818), (0.017, -0.93), (0, -0.93)], "#c5281c", seg=9)
    p.marks["licht"] = (0, -0.86, 0)
    return p


def nudelsieb():
    p = Shop("nudelsieb", ground=False, ao=0.03)               # hängt am Haken, Ursprung oben, Wand −z
    p.rod("kiefer", (0, -0.01, 0.02), (0, -0.2, 0.02), 0.011, "#8a6238", sides=8)
    p.tube("chrom", [(0, -0.19, 0.02), (0, -0.262, 0.022), (0, -0.285, 0.013)], 0.004, "#c9cdd0", sides=6)
    p.tube("chrom", [(0, -0.19, 0.02), (0, -0.262, 0.022), (0, -0.285, 0.036)], 0.004, "#c9cdd0", sides=6)
    p.place((0, -0.352, 0.024), rot(0, 80))
    for k in range(5):
        r = 0.075 - 0.011 * k * 0.6
        p.lathe("chrom", [(r, -k * 0.022), (r + 0.003, -k * 0.022 - 0.002), (r, -k * 0.022 - 0.004)], "#b4b9bd", seg=18)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.rod("chrom", (0.075 * math.sin(a), 0, 0.075 * math.cos(a)), (0.048 * math.sin(a), -0.09, 0.048 * math.cos(a)), 0.0014, "#b4b9bd", sides=4, cap=False)
    for k in range(3):                                                  # Boden aus Draht
        a = math.pi * k / 3
        p.rod("chrom", (0.048 * math.sin(a), -0.09, 0.048 * math.cos(a)), (-0.048 * math.sin(a), -0.09, -0.048 * math.cos(a)), 0.0014, "#b4b9bd", sides=4, cap=False)
    p.place()
    return p


BUILD = [pizza_salami, pizza_margherita, pizzakartons, pizzaofen, pizzaschaufel, currywurst, wurstrost, wokherd, dampfkoerbe, nudelschale, schalen_stapel, staebchen, sojaflasche,
         teekanne, winkekatze, lampe_laterne, nudelsieb]
