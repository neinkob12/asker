"""Kühlmöbel für alle Läden (Auftrag 64): Getränkekühlschränke, offene Kühlwand, Eistruhe, Kühltheke, Aufsatzvitrine. Marken erfunden.

Punkte (`marks`) boden1, boden2 … sind die Mitten der Stellflächen: Dorthin stellt der Raum seine Ware.
"""
import math

import numpy as np
from shapely.geometry import Polygon

from shopkit import Shop, arc3, mix, rot, rrect, seed
from shopfood_goods import Pen, item, pillow

WHITE = "#cfd4d6"
STEEL = "#c9ced2"


def cells(s):
    with Pen(s, "k_kopf_a", 420, 120) as p:
        p.grad("#12907f", "#0a4a52")
        p.burst(210, 150, 330, 44, "#1ba38d", 30)
        p.text(70, 8, 350, 92, "Klüngel", "round", "#ffe27a", 2, "#083338")
        p.text(120, 92, 300, 112, "DIE BRAUSE VON HIER", "condensed", "#ffd9a0")
    with Pen(s, "k_kopf_b", 420, 120) as p:
        p.grad("#dff3fb", "#5fb4dc")
        for a, c in ((0, "#4f9cc4"), (60, "#2f7aa8"), (150, "#1f5d8a")):
            p.poly([(a - 60, 120), (a + 40, 44), (a + 90, 80), (a + 150, 30), (a + 270, 120)], c)
        p.text(60, 10, 360, 78, "Siebenquell", "serif", "#123f63", 2, "#ffffff")
        p.text(130, 86, 290, 110, "Quellfrisch gekühlt", "round", "#ffffff")
    with Pen(s, "k_seite", 150, 300) as p:                          # Aufkleber auf der Seitenwand
        p.grad("#12907f", "#0a4a52")
        for k in range(-3, 6):
            p.poly([(k * 60, 300), (k * 60 + 24, 300), (k * 60 + 130, 0), (k * 60 + 106, 0)], "#1ba38d")
        p.text(12, 96, 138, 176, "Klüngel", "round", "#ffe27a", 1.5, "#083338")
        for x, y, r in ((30, 40, 5), (110, 60, 7), (60, 230, 6), (120, 250, 4), (24, 270, 7), (90, 30, 3)):
            p.ell(x, y, r, r * 1.2, "#bfeee2")
            p.ell(x - r * 0.3, y - r * 0.3, r * 0.3, r * 0.4, "#ffffff")
    with Pen(s, "k_preise", 700, 30, "#d9dde0") as p:
        rng = seed("preise")
        x = 6
        k = 0
        while x < 640:
            sale = rng.random() < 0.2
            p.rect(x, 3, x + 58, 28, "#ffe14a" if sale else "#ffffff", 1)
            p.fine(x + 3, 6, 24, 4, "#8b9094", 4)
            p.text(x + 28, 6, x + 56, 25, ["0,99", "1,79", "2,49", "1,19", "3,29", "0,69"][k % 6], "sans", "#c0211c" if sale else "#1c1f22")
            x += 58 + int(rng.integers(10, 60))
            k += 1
    with Pen(s, "k_tuer", 120, 46, "#1d5d92") as p:
        p.text(6, 4, 114, 24, "Tür bitte zu!", "round", "#ffffff")
        p.text(10, 26, 110, 40, "Der Kompressor dankt.", "sans", "#bfe0f7")
    with Pen(s, "k_truhe", 640, 230) as p:
        p.grad("#38b6d8", "#1a6fae")
        p.burst(150, 250, 700, 40, "#4cc4e2", 60)
        for x, c, d in ((560, "#f48fb0", "#fff0f4"), (70, "#7a4326", "#c98a5a")):       # Eis am Stiel
            p.rect(x - 7, 150, x + 7, 214, "#e6c48a", 6)
            p.rect(x - 36, 26, x + 36, 162, c, 34)
            p.rect(x - 26, 36, x - 14, 140, d, 6)
            p.poly([(x + 6, 24), (x + 40, 24), (x + 40, 62)], "#2f98c6")
        p.text(130, 20, 500, 140, "Frostfritz", "brush", "#ffffff", 3, "#12507f")
        p.text(180, 148, 450, 184, "Eis · Sorbet · Stieleis", "round", "#ffe14a")
        for k in range(26):
            p.star((k * 97) % 640, (k * 61) % 230, 5 + k % 3, "#dff6ff", 6, 0.35)
    for name, a, b, t, ink in (("k_eis_a", "#f7b6c8", "#d9476f", "Erdbeer-\nfritz", "#8d0f35"), ("k_eis_b", "#8a5230", "#4a2412", "Nuss-\nknuspe", "#ffe0a8"),
                               ("k_eis_c", "#bfeef0", "#3aa7b5", "Pfeffi", "#0d4f5a"), ("k_eis_d", "#fff0a8", "#f2a51c", "Mango-\nblitz", "#a13d06")):
        with Pen(s, name, 80, 150) as p:
            p.grad(a, b)
            for y in (0, 142):
                p.rect(0, y, 80, y + 8, "#ffffff")
            p.text(5, 16, 75, 58, t, "round", ink)
            p.rect(37, 104, 43, 134, "#e6c48a", 3)
            p.rect(24, 62, 56, 112, mix_i(b, "#000000", 0.15), 15)
            p.rect(28, 67, 34, 100, mix_i(a, "#ffffff", 0.5), 3)
    with Pen(s, "k_schale", 150, 60, "#ffffff") as p:
        p.rect(0, 0, 150, 60, "#f3f7f9")
        p.text(6, 4, 144, 34, "Frisch gemacht", "brush", "#2f6b34")
        p.text(20, 36, 130, 54, "heute · bitte wählen", "sans", "#444444")
    with Pen(s, "k_thermo", 80, 34, "#101416") as p:
        p.text(8, 4, 72, 30, "4,2 °C", "condensed", "#4de0ff")


def mix_i(a, b, t):
    return tuple(int(v * 255) for v in mix(a, b, t))


def lit(p, q, at, turn=None, glow=0.3):
    """Ware im Licht des Möbels: leuchtet selbst ein wenig, sonst wäre sie hinter der Scheibe schwarz."""
    marks = {m: len(v) for m, v in p.parts.items()}
    p.include(q, at, turn)
    for m, items in p.parts.items():
        if m != "glas":
            for it in items[marks.get(m, 0):]:
                it[3][:, 3] = np.maximum(it[3][:, 3], glow / 4)


def extrude(p, mat, pts, x0, x1, color, bevel=0.0, crease=35):
    """Profil aus (z, y) entlang x von x0 bis x1."""
    p.place((0, 0, 0), rot(-90))
    p.plate(mat, pts if isinstance(pts, Polygon) else Polygon(pts), -x1, -x0, color, bevel=bevel, crease=crease)
    p.place()


def strip(p, cell, c, size, turn=None):
    p.label(cell, c, size, turn=turn)


def grille(p, x0, x1, y0, y1, z, n, color="#0c0d0e", bar="#2a2d30"):
    """Lüftungsgitter: dunkler Grund mit schrägen Lamellen."""
    p.box("matt", ((x0 + x1) / 2, (y0 + y1) / 2, z - 0.006), (x1 - x0, y1 - y0, 0.004), color, n=0)
    for k in range(n):
        y = y0 + (y1 - y0) * (k + 0.5) / n
        p.box("blech", ((x0 + x1) / 2, y, z), (x1 - x0, (y1 - y0) / n * 0.42, 0.010), bar, n=0, turn=rot(0, 25))


SHELVES = [0.143, 0.485, 0.805, 1.125, 1.445]


def _schrank(name, body, trim, head, fill, side=None):
    """Glastürkühlschrank 0,68 x 2,0 x 0,68, gefüllt. `fill` = je Boden (Ware, Anzahl nebeneinander, Lagen)."""
    p = Shop(name, ao=0.16)
    w, h, d = 0.68, 2.0, 0.66
    zf = 0.27                                                       # Vorderkante des Körpers, davor die Tür
    zb = zf - d + 0.06
    p.wear = 0.67
    p.fett = 0.33
    for x in (-0.18, 0.18):                                         # Füße
        for z in (zb + 0.06, zf - 0.06):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.02), (0.012, 0.03)], "#151515", seg=8, center=(x * 1.6, 0, z))
    p.glow = 0.045
    for s in (-1, 1):
        p.box("blech", (s * (w / 2 - 0.015), 1.0 + 0.0125, (zf + zb) / 2), (0.03, h - 0.025, zf - zb), body, bevel=0.007)
    p.box("blech", (0, 1.0125, zb + 0.0125), (w - 0.05, h - 0.03, 0.025), mix(body, "#000000", 0.3), n=0)
    p.box("blech", (0, h - 0.0125, (zf + zb) / 2), (w - 0.05, 0.025, zf - zb - 0.004), body, n=0)
    p.glow = 0.0
    if side:
        for s in (-1, 1):
            p.label(side, (s * (w / 2 + 0.0008), 1.02, (zf + zb) / 2), (0.40, 0.80), turn=rot(90 * s))
    # Sockel mit Lüftungsgitter
    p.box("blech", (0, 0.078, zf - 0.03), (w - 0.06, 0.106, 0.02), mix(body, "#000000", 0.25), n=0)
    grille(p, -0.27, 0.27, 0.036, 0.122, zf - 0.012, 7)
    # Innenraum
    p.glow = 0.16
    inner = "#a9b6bc"
    p.box("plastik", (0, 0.945, zb + 0.03), (w - 0.06, 1.63, 0.01), inner, n=0)
    for s in (-1, 1):
        p.box("plastik", (s * (w / 2 - 0.033), 0.945, (zf + zb) / 2 + 0.01), (0.006, 1.63, zf - zb - 0.06), inner, n=0)
    p.box("plastik", (0, 0.135, (zf + zb) / 2), (w - 0.06, 0.012, zf - zb - 0.05), "#c6cfd4", n=0)
    p.box("plastik", (0, 1.757, (zf + zb) / 2), (w - 0.06, 0.012, zf - zb - 0.05), inner, n=0)
    p.glow = 1.6
    for s in (-1, 1):                                               # Leuchtstreifen hinter dem Rahmen
        p.box("licht", (s * (w / 2 - 0.041), 0.945, zf - 0.025), (0.012, 1.55, 0.014), "#f2fbff", n=0)
    p.glow = 0.0
    # Böden: Gitter mit Preisschiene
    zs0, zs1 = zb + 0.05, zf - 0.05
    for k, y in enumerate(SHELVES):
        if k:
            p.glow = 0.08
            p.box("lack", (0, y - 0.006, (zs0 + zs1) / 2), (w - 0.068, 0.006, zs1 - zs0), "#9aa3a8", n=0)
            p.glow = 0.1
            p.box("plastik", (0, y - 0.010, zs1 + 0.004), (w - 0.10, 0.030, 0.006), "#e9ecee", n=0)
            p.label("k_preise", (0, y - 0.010, zs1 + 0.0078), (w - 0.10, 0.026))
            p.glow = 0.0
        goods, n, lay, gap = fill[k]
        rng = seed(name + str(k))
        step = (w - 0.10) / n
        for i in range(n):
            g = goods[i * len(goods) // n]
            deep = {"dose": 0.07, "beche": 0.08, "tetra": 0.07}.get(g[:4] if g[:4] == "dose" else g[:5], 0.078)
            tall = 0.1128 if g.startswith("dose") else 0.0945
            for row in range(2):
                for q in range(lay):
                    if (row == 0 and i in gap and q == lay - 1) or (row and ((i + k) % 3 or n == 8) and i not in gap):
                        continue                                    # hinten steht nur, was man zwischen den vorderen sieht
                    at = (-(w - 0.10) / 2 + step * (i + 0.5) + float(rng.uniform(-0.003, 0.003)), y - 0.002 + q * tall, zs1 - 0.055 - row * deep + float(rng.uniform(-0.006, 0.006)))
                    lit(p, item(g, 1 if row == 0 or (i in gap and q == lay - 1) else 0), at, rot(float(rng.uniform(-16, 16))), 0.13 if row == 0 else 0.05)
    # Tür: Rahmen, Dichtung, Scheibe, Griff, Scharniere
    y0, y1 = 0.145, 1.755
    zd = zf + 0.022
    fw = 0.045
    p.wear = 0.67
    for s in (-1, 1):
        p.box("alu", (s * (w / 2 - fw / 2), (y0 + y1) / 2, zd), (fw, y1 - y0, 0.034), trim, bevel=0.007)
        p.box("gummi", (s * (w / 2 - fw / 2 - 0.004), (y0 + y1) / 2, zf + 0.002), (fw - 0.006, y1 - y0 - 0.01, 0.012), "#101113", n=0)
        p.box("gummi", (s * (w / 2 - fw - 0.002), (y0 + y1) / 2, zd + 0.008), (0.006, y1 - y0 - 2 * fw, 0.006), "#101113", n=0)
    for y in (y0 + fw / 2, y1 - fw / 2):
        p.box("alu", (0, y, zd), (w - 2 * fw + 0.004, fw, 0.032), trim, bevel=0.006)
        p.box("gummi", (0, y, zf + 0.002), (w - 2 * fw, fw - 0.006, 0.012), "#101113", n=0)
    hx = -w / 2 + fw / 2
    p.fett = 1.0
    p.tube("chrom", [(hx, 0.80, zd + 0.016), (hx, 0.80, zd + 0.045), (hx, 0.83, zd + 0.058), (hx, 1.27, zd + 0.058), (hx, 1.30, zd + 0.045), (hx, 1.30, zd + 0.016)], 0.0095, "#b9bdc0", sides=6)
    for y in (0.80, 1.30):
        p.lathe("chrom", [(0.017, 0), (0.017, 0.004), (0.011, 0.007)], "#b9bdc0", seg=8, axis="z", center=(hx, y, zd + 0.016))
    p.fett = 0.33
    for y in (y0 + 0.03, y1 - 0.03):
        p.lathe("chrom", [(0, -0.03), (0.009, -0.03), (0.009, 0.03), (0, 0.03)], "#8d9195", seg=8, center=(w / 2 - 0.004, y, zd - 0.012))
    p.label("k_tuer", (0.17, 0.235, zd + 0.0045), (0.13, 0.05))
    p.alpha = 0.10
    p.box("glas", (0, (y0 + y1) / 2, zd), (w - 2 * fw, y1 - y0 - 2 * fw, 0.006), "#e6f4f6", n=0)
    # Leuchtkopf
    p.box("blech", (0, 1.875, zf - 0.03), (w - 0.06, 0.225, 0.05), mix(body, "#000000", 0.4), n=0)
    p.box("blech", (0, 1.7685, zd - 0.004), (w, 0.014, 0.05), trim, bevel=0.003)
    p.box("blech", (0, 1.9925, zd - 0.004), (w, 0.015, 0.05), trim, bevel=0.003)
    for s in (-1, 1):
        p.box("blech", (s * (w / 2 - 0.0075), 1.880, zd - 0.004), (0.015, 0.21, 0.05), trim, bevel=0.003)
    p.glow = 0.55
    p.label(head, (0, 1.880, zd + 0.010), (w - 0.03, 0.21))
    p.glow = 0.0
    p.box("lack", (0.22, 0.079, zf + 0.0), (0.055, 0.03, 0.012), "#15171a", bevel=0.003)
    p.glow = 1.2
    p.label("k_thermo", (0.22, 0.079, zf + 0.0066), (0.044, 0.02))
    p.glow = 0.0
    p.solid((0, 1.0, (zb + zd) / 2 + 0.01), (w, 2.0, zd - zb + 0.02))
    return p


def kuehlschrank_getraenke():
    return _schrank("kuehlschrank_getraenke", "#26282b", "#3b3e42", "k_kopf_a", [
        (["flasche_wasser"], 6, 1, (2,)), (["flasche_mate"], 7, 1, (5,)), (["flasche_limo_a", "flasche_limo_b"], 8, 1, (3,)),
        (["dose_c", "dose_d"], 8, 2, (1, 6)), (["dose_a", "dose_b"], 8, 2, (4,))], "k_seite")


def kuehlschrank_getraenke_b():
    return _schrank("kuehlschrank_getraenke_b", "#c8cdcf", "#9da3a7", "k_kopf_b", [
        (["flasche_wasser"], 6, 1, ()), (["flasche_bier_b"], 7, 1, (2, 3)), (["flasche_bier_a"], 7, 1, (6,)),
        (["flasche_bier_a", "flasche_mate"], 7, 1, (0,)), (["dose_b", "becher_ayran"], 7, 2, (5,))])


# --------------------------------------------------------------------------------------------------- Kühlwand
def kuehlregal():
    """Offene Kühlwand, 1 m breit (aneinanderreihen, Enden mit kuehlregal_ende). Rückseite z = −0,38, Vorderkante z = +0,42."""
    p = Shop("kuehlregal", ao=0.22, split=0.25)
    zb, zf = -0.38, 0.42
    p.wear = 0.33
    # Wanne vorn: Sockel, Gitter, Stoßleiste
    p.box("matt", (0, 0.03, 0.0), (1.0, 0.06, 0.66), "#131416", n=0)
    p.glow = 0.045
    extrude(p, "blech", [(zb, 0.06), (0.38, 0.06), (zf, 0.10), (zf, 0.40), (0.405, 0.425), (0.375, 0.425), (0.375, 0.30), (zb, 0.30)], -0.5, 0.5, "#c6cbcd", crease=50)
    p.glow = 0.0
    p.wear = 1.0
    extrude(p, "gummi", [(zf - 0.002, 0.225), (zf + 0.022, 0.232), (zf + 0.026, 0.25), (zf + 0.022, 0.268), (zf - 0.002, 0.275)], -0.5, 0.5, "#2b2e31", crease=60)
    p.wear = 0.33
    grille(p, -0.46, 0.46, 0.115, 0.185, zf + 0.002, 5, bar="#a9afb3")
    p.box("alu", (0, 0.427, 0.390), (1.0, 0.006, 0.034), "#b9bec2", bevel=0.002)
    # Rückwand mit Luftschlitzen, leuchtet schwach im Licht der Blende
    p.glow = 0.10
    p.box("lack", (0, 1.13, zb + 0.05), (1.0, 1.66, 0.012), "#aab4b9", n=0)
    p.glow = 0.0
    for y in (0.58, 0.92, 1.24, 1.56):
        for k in range(3):
            p.box("matt", (0, y + k * 0.018, zb + 0.0565), (0.92, 0.006, 0.002), "#7f8a90", n=0)
    p.glow = 0.045
    p.box("blech", (0, 1.0, zb + 0.02), (1.0, 1.96, 0.04), "#c9ced1", n=0)
    p.glow = 0.0
    # Böden mit Konsolen und Preisschienen; unten tief, oben flacher
    p.marks["boden1"] = (0, 0.352, 0.09)
    p.glow = 0.045
    p.box("lack", (0, 0.343, 0.032), (0.998, 0.016, 0.69), "#a9b1b5", n=0)
    p.glow = 0.0
    for k, (y, depth) in enumerate(((0.74, 0.46), (1.06, 0.43), (1.36, 0.40), (1.64, 0.36))):
        z1 = zb + 0.056 + depth
        p.glow = 0.045
        p.box("lack", (0, y - 0.010, zb + 0.056 + depth / 2), (0.996, 0.018, depth), "#a9b1b5", n=0)
        p.glow = 0.0
        for s in (-1, 1):
            extrude(p, "blech", [(zb + 0.056, y - 0.019), (z1 - 0.03, y - 0.019), (z1 - 0.05, y - 0.032), (zb + 0.056, y - 0.10)], s * 0.488 - 0.004, s * 0.488 + 0.004, "#b9bec2")
        p.box("plastik", (0, y - 0.012, z1 + 0.004), (0.996, 0.042, 0.007), "#f0f2f3", bevel=0.0015, turn=rot(0, -12))
        p.label("k_preise", (0, y - 0.012, z1 + 0.0082), (0.98, 0.034), turn=rot(0, -12))
        p.marks[f"boden{k + 2}"] = (0, y, z1 - 0.115)
    # Haube: Blende, Leuchte darunter, Luftauslass
    p.glow = 0.045
    extrude(p, "blech", [(zb, 1.86), (0.25, 1.86), (0.27, 1.875), (0.27, 1.985), (0.255, 2.0), (zb, 2.0)], -0.5, 0.5, "#cdd1d3", crease=50)
    p.glow = 0.0
    p.tint = True
    p.glow = 0.06
    p.box("lack", (0, 1.93, 0.2745), (1.0, 0.085, 0.010), "#ffffff", n=0)
    p.glow = 0.0
    p.tint = False
    p.box("matt", (0, 1.856, 0.05), (0.96, 0.006, 0.10), "#3a3f43", n=0)
    p.glow = 2.6
    p.box("licht", (0, 1.852, 0.20), (0.96, 0.016, 0.035), "#f4fbff", n=0)
    p.glow = 0.0
    p.solid((0, 0.22, 0.02), (1.0, 0.44, 0.82))
    p.solid((0, 1.0, -0.14), (1.0, 2.0, 0.50))
    return p


def kuehlregal_ende():
    """Seitenwange der Kühlwand, Außenseite nach +x. Ursprung an der Schnittkante."""
    p = Shop("kuehlregal_ende", ao=0.0)
    p.wear = 0.67
    prof = Polygon([(-0.38, 0.02), (0.40, 0.02), (0.44, 0.06), (0.44, 0.41), (0.40, 0.46), (0.17, 0.52), (0.10, 0.62), (0.10, 1.66), (0.14, 1.78), (0.28, 1.85), (0.29, 1.98), (0.27, 2.01), (-0.38, 2.01)]).buffer(-0.01).buffer(0.01, quad_segs=2)
    extrude(p, "blech", prof, 0.0, 0.034, "#bdc3c6", bevel=0.005)
    p.tint = True
    p.box("lack", (0.0355, 1.93, -0.045), (0.004, 0.085, 0.64), "#ffffff", n=0)
    p.tint = False
    p.box("gummi", (0.018, 0.25, 0.445), (0.040, 0.05, 0.024), "#2b2e31", bevel=0.006)
    p.box("matt", (0.018, 0.012, 0), (0.03, 0.024, 0.7), "#131416", n=0)
    p.solid((0.017, 0.22, 0.02), (0.034, 0.44, 0.84))
    p.solid((0.017, 1.0, -0.14), (0.034, 2.0, 0.50))
    return p


# --------------------------------------------------------------------------------------------------- Eistruhe
def kuehltruhe():
    """Eistruhe 1,28 x 0,90 x 0,66 mit gewölbten Schiebescheiben, gefüllt."""
    p = Shop("kuehltruhe", ao=0.18)
    w, d, h = 1.28, 0.66, 0.82
    p.wear = 0.67
    p.fett = 0.33
    for x in (-0.54, 0.54):                                         # Rollen
        for z in (-0.24, 0.24):
            p.lathe("gummi", [(0, -0.012), (0.030, -0.012), (0.030, 0.012), (0, 0.012)], "#1a1a1a", seg=12, axis="x", center=(x, 0.030, z))
            p.box("blech", (x, 0.062, z), (0.04, 0.02, 0.05), "#8d9195", bevel=0.003)
    ring = rrect(w, d, 0.055, q=4)
    hole = rrect(w - 0.12, d - 0.12, 0.03, q=3)
    p.place((0, 0, 0), rot(0, -90))                                 # Umriss in x/−z, Höhe nach oben
    p.glow = 0.045
    p.plate("blech", ring, 0.07, h, WHITE, side="#d2d6d7", bevel=0.006)
    p.glow = 0.0
    p.plate("plastik", ring.buffer(0.008).difference(hole), h, h + 0.045, "#6e777d", bevel=0.008)
    p.place()
    # Innenraum: helle Wände, vereiste Kante, Ware bis knapp unter den Rand
    top = h + 0.0455
    p.glow = 0.12
    p.box("lack", (0, h + 0.002, 0), (w - 0.13, 0.004, d - 0.13), "#dfeaf0", n=0)
    p.glow = 0.0
    p.glow = 0.0
    # Aufdruck vorn, Gitter, Thermometer
    p.label("k_truhe", (0, 0.50, d / 2 + 0.0012), (w - 0.13, 0.415))
    p.label("k_truhe", (0, 0.50, -d / 2 - 0.0012), (w - 0.13, 0.415), turn=rot(180))
    grille(p, 0.24, 0.55, 0.12, 0.25, d / 2 + 0.002, 8, bar="#c3c8cb")
    p.glow = 1.2
    p.label("k_thermo", (-0.48, 0.235, d / 2 + 0.0016), (0.07, 0.03))
    p.glow = 0.0
    p.label("k_tuer", (-0.32, 0.185, d / 2 + 0.0016), (0.17, 0.065))
    # Ware liegt oben im Korb: Stieleis in Tüten, Becher
    rng = seed("eistruhe")
    for col, cell in enumerate(("k_eis_a", "k_eis_b", "k_eis_d", "k_eis_c", "k_eis_a", "k_eis_b")):
        q = Shop("eis" + cell)
        pillow(q, cell, 0.082, 0.165, 0.030, 3, 4, seam=0.010, back=False, crease=0.002)
        x = -0.475 + col * 0.19
        for r in range(3):
            for s in (0, 1):
                a = float(rng.uniform(-9, 9))
                lit(p, q, (x - 0.043 + s * 0.086 + float(rng.uniform(-0.004, 0.004)), h + 0.004 + float(rng.uniform(0, 0.002)), -0.085 + r * 0.165 + float(rng.uniform(-0.01, 0.01)) - 0.0),
                    rot(a) @ rot(0, -90 + float(rng.uniform(-2, 2))), 0.12)
        if col < 5:                                                 # Drahtteiler
            p.tube("chrom", [(x + 0.095, h, -0.255), (x + 0.095, h + 0.036, -0.25), (x + 0.095, h + 0.036, 0.25), (x + 0.095, h, 0.255)], 0.0028, "#c3c7ca", sides=4, cap=False)
    # Schiebescheiben: zwei flache Bögen in Schienen
    for s in (-1, 1):
        lift = 0.012 if s > 0 else 0.0
        x0, x1 = (-0.585, 0.03) if s < 0 else (-0.02, 0.585)
        pts = []
        for k in range(9):
            t = k / 8 * 2 - 1
            pts.append((t * (d / 2 - 0.045), top + 0.008 + lift + 0.05 * (1 - t * t)))
        poly = Polygon(pts + [(z, y - 0.004) for z, y in reversed(pts)])
        p.alpha = 0.16
        extrude(p, "glas", poly, x0, x1, "#dff0f5", crease=40)
        for x in (x0, x1):
            p.tube("alu", [(x, y - 0.002, z) for z, y in pts], 0.007, "#9aa1a6", sides=6)
        gx = x1 - 0.03 if s < 0 else x0 + 0.03
        p.box("plastik", (gx, top + 0.030 + lift, 0.20), (0.026, 0.020, 0.13), "#2f3438", bevel=0.007, n=2)
    for z in (-1, 1):
        p.box("alu", (0, top + 0.004, z * (d / 2 - 0.04)), (w - 0.10, 0.018, 0.022), "#aeb4b8", bevel=0.004)
    p.solid((0, 0.46, 0), (w, 0.92, d))
    return p


# --------------------------------------------------------------------------------------------------- Kühltheke
VZ0, VZ1 = -0.36, 0.40


def _scheibe():
    """Profil der Frontscheibe (z, y): unten senkrecht, oben nach hinten gebogen."""
    out = [(0.385, 0.845)]
    for k in range(7):
        a = math.radians(4 + k * 11.5)
        out.append((0.115 + 0.27 * math.cos(a), 0.965 + 0.265 * math.sin(a)))
    return out + [(0.10, 1.236)]


def vitrine_kuehl():
    """Kühltheke, 1 m breit, 1,25 m hoch, Kundenseite +z. Wanne auf 0,86 m (boden1), Glasboden 1,06 m (boden2), hinten Ablage auf 0,95 m."""
    p = Shop("vitrine_kuehl", ao=0.18, split=0.25)
    p.wear = 0.67
    p.fett = 0.33
    p.box("matt", (0, 0.05, 0), (1.0, 0.10, 0.60), "#141518", n=0)
    p.box("matt", (0, 0.45, 0), (0.998, 0.72, 0.62), "#26282b", n=0)
    # Bedienseite: Türen mit Griffen
    for s in (-1, 1):
        p.box("stahl", (s * 0.25, 0.45, -0.316), (0.485, 0.66, 0.016), "#b9bec2", bevel=0.004)
        p.box("chrom", (s * 0.05, 0.70, -0.332), (0.05, 0.014, 0.018), "#d5d8da", bevel=0.004)
    # Kundenseite: Blende, einfärbbar
    p.tint = True
    p.glow = 0.045
    p.box("lack", (0, 0.445, 0.332), (1.0, 0.64, 0.02), "#ffffff", n=0)
    p.glow = 0.0
    p.tint = False
    p.box("stahl", (0, 0.108, 0.330), (1.0, 0.036, 0.030), "#9aa0a4", bevel=0.004)
    for k in range(5):
        p.box("matt", (0, 0.082 - k * 0.012, 0.3005), (0.9, 0.005, 0.004), "#050505", n=0)
    extrude(p, "stahl", [(0.30, 0.765), (0.355, 0.765), (0.400, 0.795), (0.404, 0.815), (0.404, 0.838), (0.396, 0.846), (0.30, 0.846)], -0.5, 0.5, STEEL, crease=40)
    # Wanne
    p.fett = 0.67
    p.glow = 0.12
    extrude(p, "stahl", [(-0.24, 0.846), (-0.24, 0.935), (-0.225, 0.935), (-0.215, 0.862), (0.345, 0.862), (0.352, 0.87), (0.372, 0.87), (0.372, 0.846)], -0.5, 0.5, "#cfd4d7", crease=30)
    p.glow = 0.0
    # hintere Ablage
    p.box("stahl", (0, 0.94, -0.295), (1.0, 0.024, 0.15), STEEL, bevel=0.007, n=2)
    p.box("stahl", (0, 0.89, -0.32), (0.998, 0.09, 0.03), "#a9aeb2", n=0)
    # Glasboden auf Stiften, Pfosten, Oberplatte mit Licht
    for s in (-1, 1):
        x = s * 0.47
        p.rod("chrom", (x, 0.93, -0.205), (x, 1.225, -0.205), 0.010, "#c9cdd0", sides=8)
        p.rod("chrom", (x, 1.052, -0.205), (x, 1.052, 0.10), 0.0045, "#c9cdd0", sides=6)
    p.alpha = 0.2
    p.box("glas", (0, 1.060, -0.055), (0.985, 0.008, 0.30), "#cfe8e4", n=0)
    p.box("glas", (0, 1.243, -0.065), (0.998, 0.010, 0.34), "#cfe8e4", n=0)
    p.box("stahl", (0, 1.232, -0.205), (1.0, 0.016, 0.045), STEEL, bevel=0.004)
    p.box("alu", (0, 1.232, 0.098), (1.0, 0.020, 0.030), "#b4b9bd", bevel=0.005)
    p.glow = 2.6
    p.box("licht", (0, 1.2205, 0.094), (0.97, 0.004, 0.018), "#fff3dc", n=0)
    p.glow = 0.0
    pts = _scheibe()
    p.alpha = 0.13
    extrude(p, "glas", Polygon(pts + [(z - 0.005, y - 0.003) for z, y in reversed(pts)]), -0.499, 0.499, "#dff0f0", crease=40)
    p.marks["boden1"] = (0, 0.863, 0.08)
    p.marks["boden2"] = (0, 1.065, -0.055)
    p.marks["ablage"] = (0, 0.952, -0.295)
    p.solid((0, 0.42, 0), (1.0, 0.84, 0.70))
    p.solid((0, 1.04, 0.01), (1.0, 0.42, 0.62))
    return p


def vitrine_ende():
    """Seitenscheibe und Wange der Kühltheke, Außenseite nach +x."""
    p = Shop("vitrine_ende", ao=0.0)
    p.wear = 0.67
    p.fett = 0.33
    p.box("stahl", (0.012, 0.42, 0.015), (0.024, 0.85, 0.73), "#b9bec2", bevel=0.005)
    front = _scheibe()
    p.alpha = 0.13
    extrude(p, "glas", Polygon([(-0.21, 0.846)] + front + [(-0.21, 1.236)]), 0.006, 0.014, "#dff0f0")
    p.tube("chrom", [(0.010, y, z) for z, y in front] + [(0.010, 1.238, -0.215), (0.010, 0.846, -0.215)], 0.007, "#c3c8cb", sides=6)
    p.solid((0.012, 0.62, 0), (0.024, 1.24, 0.70))
    return p


def vitrine_aufsatz():
    """Kleine Glasvitrine für die Theke, 0,8 x 0,35 x 0,35, zwei Böden (boden1, boden2), hinten offen."""
    p = Shop("vitrine_aufsatz", ao=0.10)
    p.wear = 0.67
    p.fett = 0.33
    w, h, d = 0.8, 0.35, 0.35
    p.box("stahl", (0, 0.012, 0), (w, 0.024, d), STEEL, bevel=0.005, n=2)
    p.box("stahl", (0, h - 0.008, 0), (w, 0.016, d), STEEL, bevel=0.005, n=2)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box("chrom", (sx * (w / 2 - 0.007), h / 2, sz * (d / 2 - 0.007)), (0.012, h - 0.03, 0.012), "#c9cdd0", bevel=0.003)
        p.rod("chrom", (sx * (w / 2 - 0.012), 0.180, -d / 2 + 0.01), (sx * (w / 2 - 0.012), 0.180, d / 2 - 0.03), 0.003, "#c9cdd0", sides=5)
    p.glow = 2.4
    p.box("licht", (0, h - 0.018, d / 2 - 0.03), (w - 0.06, 0.005, 0.014), "#ffe9c4", n=0)
    p.glow = 0.0
    p.box("alu", (0, 0.188, d / 2 - 0.028), (w - 0.03, 0.010, 0.006), "#c3c8cb", n=0)
    p.alpha = 0.12
    p.box("glas", (0, 0.186, -0.005), (w - 0.026, 0.006, d - 0.06), "#cfe8e4", n=0)
    p.box("glas", (0, h / 2 + 0.004, d / 2 - 0.006), (w - 0.026, h - 0.042, 0.004), "#e2f1f1", n=0)
    for sx in (-1, 1):
        p.box("glas", (sx * (w / 2 - 0.006), h / 2 + 0.004, 0), (0.004, h - 0.042, d - 0.026), "#e2f1f1", n=0)
    p.marks["boden1"] = (0, 0.024, 0)
    p.marks["boden2"] = (0, 0.189, -0.005)
    return p


BUILD = [kuehlschrank_getraenke, kuehlschrank_getraenke_b, kuehlregal, kuehlregal_ende, kuehltruhe, vitrine_kuehl, vitrine_ende, vitrine_aufsatz]
