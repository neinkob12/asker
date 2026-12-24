"""Dinge des Alltags (Auftrag 69 H, docs/alltag.md): was Leute tragen, schieben, lesen und verlieren. Ergebnis: assets/alltag/alltag.glb, .json, .jpg.
Danach `godot --headless --path godot --import`. Gleiche Eingabe, gleiche Dateien.

  python3 tools/build_alltag.py

Was hängt, hat seinen Ursprung im Griff (die Hand) und reicht nach −y. Was rollt oder steht, steht auf y = 0. Vorn ist +z. Namen und Aufdrucke sind erfunden.
Einfärbbare Teile (`tint`) bekommen ihre Farbe je Stück im Spiel.
"""
import math
import os

import numpy as np

import shopkit
from propkit import arc3, rot, rrect
from shopkit import Sheet, Shop, fit_text, mix, seed, srgb

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "alltag")
KRAFT, STAHL, SCHWARZ, CREME = "#b98a5a", "#b9bdc2", "#1f2023", "#efe6d2"


# --------------------------------------------------------------------------------------------------- Bilder
def bogen(d, x, y, w, h, rng, ink="#2a2826", lines=True):
    """Ein Artikel: Überschrift, Bild oder Zeilen (aus der Nähe nur Balken und Wörter)."""
    fit_text(d, (x, y, x + w, y + h * 0.16), str(rng.choice(["Tor im Licht", "Rhein steigt", "Neue Bahn", "Büdchen bleibt", "Markt am Tor", "Regen am Rhein", "Hund findet heim", "Was kostet ein Brot?"])), "serif", ink)
    y0 = y + h * 0.2
    if rng.random() < 0.55:
        c = tuple(int(v) for v in rng.integers(90, 170, 3))
        d.rectangle((x, y0, x + w, y0 + h * 0.32), fill=c)
        d.polygon([(x, y0 + h * 0.32), (x + w * 0.3, y0 + h * 0.12), (x + w * 0.55, y0 + h * 0.24), (x + w * 0.8, y0 + h * 0.08), (x + w, y0 + h * 0.32)], fill=tuple(int(v * 0.6) for v in c))
        y0 += h * 0.36
    cols = 2 if w > 90 else 1
    cw = w / cols
    for k in range(cols):
        yy = y0
        while yy < y + h - 4:
            d.line((x + k * cw, yy, x + (k + 1) * cw - 6 - float(rng.random() ** 4) * cw * 0.4, yy), fill="#77736c", width=2)
            yy += 5


def make_sheet():
    s = Sheet(2)
    rng = seed("alltag-bilder")
    im, d = s.cell("zeitung_l", 300, 420, "#ddd6c4")
    for q in range(2):
        bogen(d, 14 + q * 140, 16, 130, 190, rng)
        bogen(d, 14 + q * 140, 220, 130, 186, rng)
    im, d = s.cell("zeitung_r", 300, 420, "#ddd6c4")
    bogen(d, 14, 16, 270, 210, rng)
    for q in range(2):
        bogen(d, 14 + q * 140, 240, 130, 166, rng)
    im, d = s.cell("zeitung_titel", 300, 420, "#e2dccb")
    d.rectangle((12, 12, 288, 74), fill="#8d2a22")
    fit_text(d, (22, 16, 278, 70), "Südtor-Bote", "serif", "#f4ecd8")
    bogen(d, 14, 88, 270, 190, rng)
    for q in range(2):
        bogen(d, 14 + q * 140, 292, 130, 116, rng)
    im, d = s.cell("papiertuete", 220, 260, KRAFT)
    d.ellipse((60, 50, 160, 150), outline="#4d6b3a", width=6)
    d.line((110, 135, 110, 70), fill="#4d6b3a", width=6)
    for k in (-1, 1):
        d.line((110, 100, 110 + k * 28, 76), fill="#4d6b3a", width=6)
        d.line((110, 122, 110 + k * 26, 98), fill="#4d6b3a", width=6)
    fit_text(d, (20, 170, 200, 215), "Rübe & Kraut", "round", "#4d6b3a")
    im, d = s.cell("jute", 220, 240, "#d9c9a4")
    fit_text(d, (24, 40, 196, 110), "Is dat", "brush", "#2f3a52")
    fit_text(d, (24, 110, 196, 200), "schön!", "brush", "#a8352c")
    im, d = s.cell("pizza", 256, 256, "#e4ddcb")
    d.ellipse((38, 60, 218, 240), fill="#d8a24a", outline="#a8352c", width=10)
    for k in range(9):
        a, r = float(rng.uniform(0, 6.28)), float(rng.uniform(10, 62))
        d.ellipse((128 + r * math.cos(a) - 13, 150 + r * math.sin(a) - 13, 128 + r * math.cos(a) + 13, 150 + r * math.sin(a) + 13), fill="#a8352c")
    fit_text(d, (20, 8, 236, 58), "Forno Tino", "script", "#a8352c")
    im, d = s.cell("bildschirm", 90, 180, "#10141c")
    d.rectangle((6, 14, 84, 60), fill="#3f6f8a")
    for k in range(5):
        d.rounded_rectangle((8, 68 + k * 21, 60 + (k % 2) * 20, 82 + k * 21), 5, fill="#2c4a3f" if k % 2 else "#2b2f38")
    im, d = s.cell("bildschirm_riss", 90, 180, "#0c0e13")
    d.rectangle((6, 14, 84, 60), fill="#25404f")
    c = np.array([62.0, 128.0])
    for k in range(17):
        a, p = float(k * 6.283 / 17 + rng.normal(0, 0.12)), c.copy()
        for q in range(7):
            n = p + np.array([math.cos(a), math.sin(a)]) * float(rng.uniform(10, 26))
            d.line((*p, *n), fill="#c9d4dc" if q < 3 else "#7d8a94", width=2 if q < 2 else 1)
            p, a = n, a + float(rng.normal(0, 0.28))
    for r in (12, 24, 40):
        pts = [tuple(c + np.array([math.cos(a), math.sin(a)]) * r * float(rng.uniform(0.8, 1.2))) for a in np.linspace(0, 6.283, 13)]
        d.line(pts, fill="#aab6c0", width=1)
    im, d = s.cell("schach", 256, 256, "#e6d2a8")
    for i in range(8):
        for k in range(8):
            if (i + k) % 2:
                d.rectangle((i * 32, k * 32, i * 32 + 31, k * 32 + 31), fill="#6a4128")
    im, d = s.cell("schild", 300, 160, "#b08a5c")
    fit_text(d, (22, 20, 278, 76), "Danke.", "brush", "#23201d")
    fit_text(d, (22, 80, 278, 142), "Schönen Tag noch!", "brush", "#23201d")
    im, d = s.cell("karo", 256, 256, "#8d2f2b")
    for k in range(4):
        d.rectangle((k * 64 + 10, 0, k * 64 + 30, 255), fill="#274a3c")
        d.line((k * 64 + 46, 0, k * 64 + 46, 255), fill="#e4c55a", width=3)
    im2 = np.asarray(im, float)
    t = im2.transpose(1, 0, 2)
    im.paste(shopkit.Image.fromarray(np.uint8((im2 + t) / 2)))
    return s


# --------------------------------------------------------------------------------------------------- Formen
def beutel(p, mat, rows, col, seg=28, crumple=0.0, name="", inner=True, cell=None, bottom=True, cell_rows=None):
    """Weicher Beutel aus Reihen (y, halbe Breite x, halbe Tiefe z, Eckigkeit 0 rund .. 1 kantig), mit Knitter. Oben offen (`inner` zeichnet die Innenseite)."""
    rng = seed(p.name + name)
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    k1, k2, ph = rng.uniform(3, 6, 5), rng.uniform(10, 26, 5), rng.uniform(0, 6.28, 5)
    pts = []
    for y, hx, hz, sq in rows:
        e = 2.0 / (2.0 + 7.0 * sq)
        x, z = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** e * hx, np.sign(np.cos(a)) * np.abs(np.cos(a)) ** e * hz
        w = sum(np.sin(a * round(k1[i]) + y * k2[i] + ph[i]) for i in range(5)) / 5.0
        f = 1.0 + crumple * w
        pts.append(np.column_stack([x * f, np.full(seg, y) + crumple * 0.12 * hx * w, z * (1.0 + crumple * 2.2 * w)]))
    q = np.array(pts)
    m = len(rows)
    tri = []
    for i in range(m - 1):
        for k in range(seg):
            b, c = i * seg + k, i * seg + (k + 1) % seg
            tri += [(b, c, c + seg), (b, c + seg, b + seg)]
    tri = np.array(tri)
    v = q.reshape(-1, 3)
    n = np.zeros_like(v)
    g = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]])
    for k in range(3):
        np.add.at(n, tri[:, k], g)
    mid = np.repeat(q.mean(axis=1), seg, axis=0)
    if ((v - mid) * n).sum() < 0:
        n = -n
    p.add(mat, v, n, tri, col)
    if inner:
        p.add(mat, v * (0.985, 1, 0.985), -n, tri, mix(col, "#000000", 0.45))
    if bottom:
        c = q[0].mean(axis=0)
        down = -1 if rows[0][0] < rows[-1][0] else 1
        p.add(mat, np.vstack([[c], q[0]]), [(0, down, 0)] * (seg + 1), [(0, i + 1, (i + 1) % seg + 1) for i in range(seg)], col)
    return q


def schlaufe(p, mat, x, top, drop, z, r, col, flat=None, sides=6):
    """Henkel von (−x) nach (+x), oben im Griff y = top, unten y = drop."""
    pts = [(-x, drop, z), (-x * 0.92, drop + (top - drop) * 0.45, z * 0.8), (-x * 0.5, top - 0.012, z * 0.25), (0, top, 0.0), (x * 0.5, top - 0.012, z * 0.25), (x * 0.92, drop + (top - drop) * 0.45, z * 0.8), (x, drop, z)]
    from curve3 import smooth3
    p.tube(mat, smooth3(pts, 3), r, col, sides=sides, flat=flat)


def lauch(p, at, turn, ln=0.40):
    alt = (p.at, p.turn)
    p.at, p.turn = p.turn @ np.asarray(at, float) + p.at, p.turn @ turn
    p.tube("essen", [(0, 0, 0), (0, ln * 0.35, 0), (0, ln * 0.55, 0)], [0.015, 0.014, 0.016], "#e6ead2", sides=8)
    for k in range(6):
        a = k * 1.05
        p.leaf("blatt", (0.006 * math.sin(a), ln * 0.45, 0.006 * math.cos(a)), (0.07 * math.sin(a), ln * (0.9 + 0.12 * (k % 3)), 0.07 * math.cos(a)), 0.034, ["#4f7a3a", "#5f8a44", "#3f6a34"][k % 3], bend=0.02)
    p.at, p.turn = alt


def stange(p, at, turn, ln=0.42):
    """Baguette mit Schnitten."""
    alt = (p.at, p.turn)
    p.at, p.turn = p.turn @ np.asarray(at, float) + p.at, p.turn @ turn
    n = 11
    p.tube("essen", [(0, ln * k / (n - 1), 0) for k in range(n)], [0.008 + 0.023 * math.sin(math.pi * min(max(k / (n - 1), 0.06), 0.94)) ** 0.45 * (1.0 if k % 2 else 0.93) for k in range(n)], "#c08a48", sides=9)
    for k in range(4):
        p.rbox("essen", (0, ln * (0.24 + 0.17 * k), 0.026), (0.013, 0.055, 0.010), "#e2c08a", bevel=0.004, turn=rot(0, 0, 28))
    p.at, p.turn = alt



# --------------------------------------------------------------------------------------------------- Taschen
def taschen():
    out = []
    # Papiertüte mit Kordel: Griff bei 0, Rand 9 cm darunter, 32 cm hoch
    for name, fill in (("tuete_papier", True), ("tuete_papier_leer", False)):
        p = Shop(name, ground=False, ao=0.12)
        t, h = -0.10, 0.32
        beutel(p, "papier", [(t - h, 0.125, 0.062, 0.95), (t - h * 0.93, 0.130, 0.066, 0.95), (t - h * 0.55, 0.132, 0.068, 0.85), (t - h * 0.2, 0.130, 0.062, 0.8), (t, 0.128, 0.058, 0.8)], KRAFT, crumple=0.018)
        p.label("papiertuete", (0, t - h * 0.56, 0.0715), (0.19, 0.225))
        for sz in (-1, 1):
            schlaufe(p, "papier", 0.052, 0.0, t - 0.03, sz * 0.056, 0.0032, "#8a6238")
            p.rbox("papier", (0, t - 0.022, sz * 0.0590), (0.13, 0.035, 0.0016), "#a87a4c", n=0)
        if fill:
            stange(p, (0.055, t - 0.20, -0.01), rot(0, 6, -9), 0.42)
            lauch(p, (-0.055, t - 0.24, 0.012), rot(0, -5, 10), 0.42)
            for k, (x, z) in enumerate(((0.0, 0.02), (-0.02, -0.03), (0.035, 0.035))):
                p.blob("essen", (x, t - 0.028, z), (0.037, 0.036, 0.037), ["#e08a2a", "#b8332a", "#7f9a3a"][k], rough=0.03, seg=12, rings=8)
        out.append(p)
    # Dünne Tragetasche: Hemdchenform, ausgebeult
    p = Shop("tuete_plastik", ground=False, ao=0.10)
    p.tint = True
    c = "#e8e6de"
    beutel(p, "plastik_alt", [(-0.44, 0.045, 0.040, 0.1), (-0.43, 0.095, 0.070, 0.2), (-0.38, 0.125, 0.088, 0.25), (-0.30, 0.122, 0.085, 0.2), (-0.22, 0.105, 0.060, 0.15), (-0.16, 0.098, 0.034, 0.1), (-0.135, 0.098, 0.022, 0.1)], c, crumple=0.075, seg=32)
    for sx in (-1, 1):
        pts = [(sx * 0.074, -0.145, 0.0), (sx * 0.062, -0.09, 0.004 * sx), (sx * 0.030, -0.03, 0.006 * sx), (0.0, 0.0, 0.0)]
        from curve3 import smooth3
        q = smooth3(pts, 4)
        p.tube("plastik_alt", q, [0.024 - 0.016 * k / (len(q) - 1) for k in range(len(q))], c, sides=8, flat=0.22)
    p.tint = False
    out.append(p)
    # Stoffbeutel mit langen Henkeln
    p = Shop("jutebeutel", ground=False, ao=0.10)
    p.tint = True
    beutel(p, "stoff", [(-0.60, 0.15, 0.030, 0.4), (-0.585, 0.17, 0.048, 0.35), (-0.50, 0.178, 0.058, 0.3), (-0.38, 0.176, 0.044, 0.25), (-0.27, 0.172, 0.022, 0.2), (-0.225, 0.170, 0.012, 0.2)], "#d9c9a4", crumple=0.03, seg=32)
    p.tint = False
    p.label("jute", (0, -0.415, 0.0585), (0.20, 0.215), turn=rot(0, -5))
    for sz in (-1, 1):
        schlaufe(p, "stoff", 0.085, 0.0, -0.255, sz * 0.016, 0.0125, "#cbb98f", flat=0.18, sides=8)
    out.append(p)
    # Orangennetz: Netz aus Schnüren, sechs Früchte
    p = Shop("orangennetz", ground=False, ao=0.08)
    rng = seed("netz")
    fr = [(0, -0.36, 0), (0.05, -0.33, 0.035), (-0.05, -0.325, 0.02), (0.005, -0.32, -0.052), (0.035, -0.262, -0.012), (-0.03, -0.255, 0.012), (0.0, -0.20, 0.004)]
    for k, c in enumerate(fr):
        p.blob("essen", c, (0.0385, 0.037, 0.0385), "#e58a26" if k % 3 else "#dd7a1e", rough=0.012, name=str(k), seg=16, rings=11, shade=0.0)
    for k in range(14):
        for sg in (-1, 1):
            pts = []
            for i in range(9):
                t = i / 8
                a = 2 * math.pi * k / 14 + sg * t * 1.5
                r = 0.004 + 0.088 * math.sin(math.pi * min(t * 1.02 + 0.02, 1)) ** 0.55 * (1 - 0.45 * t)
                pts.append((r * math.sin(a), -0.40 + 0.30 * t, r * math.cos(a)))
            p.tube("plastik", pts, 0.0006, "#d8782e", sides=3, cap=False)
    p.tube("plastik", [(0, -0.105, 0), (0, -0.03, 0), (0.0, 0.0, 0.0)], [0.006, 0.008, 0.012], "#c8432a", sides=7, flat=0.5)
    p.rbox("papier", (0, -0.085, 0.006), (0.05, 0.05, 0.001), "#f0e6c8", n=0)
    out.append(p)
    # Handtasche am kurzen Henkel
    p = Shop("handtasche", ground=False, ao=0.10)
    p.tint = True
    p.rbox("leder", (0, -0.26, 0), (0.27, 0.19, 0.095), "#6a3b2a", bevel=0.028, n=3, taper=(0.86, 0.72))
    p.rbox("leder", (0, -0.215, 0.034), (0.245, 0.105, 0.022), mix("#6a3b2a", "#000000", 0.12), bevel=0.010, n=2)
    p.tint = False
    for sz in (-1, 1):
        schlaufe(p, "leder", 0.075, 0.0, -0.175, sz * 0.022, 0.0065, "#4a281c")
        for sx in (-1, 1):
            p.lathe("messing", [(0.004, -0.002), (0.012, 0), (0.012, 0.003), (0.004, 0.005)], "#c8a455", seg=10, axis="z", center=(sx * 0.075, -0.18, sz * 0.030))
    p.rbox("messing", (0, -0.258, 0.048), (0.026, 0.018, 0.006), "#c8a455", bevel=0.002)
    out.append(p)
    return out


def ruecken():
    out = []
    # Rucksack: Ursprung zwischen den Schulterblättern am Rücken, Tasche nach −z
    p = Shop("rucksack", ground=False, ao=0.14)
    p.tint = True
    c = "#33506b"
    p.rbox("stoff", (0, -0.10, -0.095), (0.29, 0.44, 0.17), c, bevel=0.06, n=4, taper=(0.86, 0.80))
    p.rbox("stoff", (0, -0.19, -0.185), (0.235, 0.21, 0.07), mix(c, "#000000", 0.14), bevel=0.028, n=3)
    p.rbox("stoff", (0, 0.035, -0.150), (0.20, 0.10, 0.06), mix(c, "#000000", 0.10), bevel=0.022, n=2)
    for sx in (-1, 1):
        p.rbox("stoff", (sx * 0.148, -0.20, -0.085), (0.035, 0.18, 0.10), mix(c, "#000000", 0.2), bevel=0.014, n=2)
    p.tint = False
    for pts in ([(-0.10, -0.095, -0.2215), (0.10, -0.095, -0.2215)], [(-0.085, 0.075, -0.1815), (0.085, 0.075, -0.1815)]):
        p.tube("plastik", pts, 0.0035, "#15161a", sides=5)
        p.rbox("chrom", (pts[1][0], pts[1][1] - 0.012, pts[1][2] - 0.003), (0.006, 0.026, 0.003), STAHL, n=0)
    p.tube("stoff", arc3((0, 0.115, -0.055), 0.033, 0, 180, 6), 0.007, "#1c1d21", sides=6)
    p.rbox("matt", (0, -0.285, -0.2205), (0.12, 0.010, 0.002), "#d8dde0", n=0)                       # Leuchtstreifen
    out.append(p)
    # Instrumentenkoffer, auf dem Rücken: Geige (kurz) und Gitarre (Tasche)
    p = Shop("geigenkasten", ground=False, ao=0.12)
    from shapely.geometry import Point
    from shapely.ops import unary_union
    form = unary_union([Point(0, 0.0).buffer(0.125), Point(0, 0.20).buffer(0.098), rrect(0.15, 0.24, 0.02, (0, 0.10)), rrect(0.085, 0.42, 0.035, (0, 0.38))]).buffer(0.02).buffer(-0.02).simplify(0.003)
    p.tint = True
    p.plate("leder", form, -0.115, 0.0, "#2a2320", bevel=0.018)
    p.tint = False
    p.plate("messing", form.buffer(0.0015), -0.060, -0.055, "#a88a4a")
    for x, y in ((0.128, 0.0), (0.05, 0.42), (-0.128, 0.0)):
        p.rbox("messing", (x, y, -0.057), (0.012, 0.03, 0.022), "#c8a455", bevel=0.003)
    p.tube("leder", [(0.132, 0.05, -0.057), (0.158, 0.07, -0.057), (0.158, 0.13, -0.057), (0.128, 0.15, -0.057)], 0.008, "#1a1512", sides=6)
    out.append(p)
    # Riemen: zwei Bögen über die Schultern (eigenes Modell, damit es jede Rückenlast tragen kann)
    p = Shop("riemen", ground=False, ao=0.0)
    from curve3 import smooth3
    for sx in (-1, 1):
        pts = [(sx * 0.085, 0.10, -0.012), (sx * 0.100, 0.165, 0.045), (sx * 0.112, 0.150, 0.125), (sx * 0.122, 0.05, 0.178), (sx * 0.135, -0.08, 0.170), (sx * 0.165, -0.18, 0.105), (sx * 0.150, -0.23, 0.0)]
        p.tube("stoff", smooth3(pts, 4), 0.021, "#1c1d21", sides=8, flat=0.22, cap=False)
    out.append(p)
    # Kopfhörer: Ursprung in der Kopfmitte auf Ohrhöhe, Bügel nach oben
    p = Shop("kopfhoerer_an", ground=False, ao=0.0)
    p.tint = True
    p.tube("plastik", [(0.092 * math.cos(a), 0.0 + 0.138 * math.sin(a), 0) for a in np.linspace(0.12, math.pi - 0.12, 15)], 0.0105, "#2a2c30", sides=8, flat=0.45)
    for sx in (-1, 1):
        p.lathe("plastik", [(0, 0.030), (0.024, 0.029), (0.036, 0.022), (0.038, 0.010), (0.036, 0.0)], "#2a2c30", seg=16, axis="x", center=(sx * 0.078 if sx > 0 else -0.078, 0, 0)) if sx > 0 else \
            p.lathe("plastik", [(0.036, 0.0), (0.038, -0.010), (0.036, -0.022), (0.024, -0.029), (0, -0.030)], "#2a2c30", seg=16, axis="x", center=(-0.078, 0, 0))
    p.tint = False
    for sx in (-1, 1):
        p.lathe("leder", [(0.024, -0.007), (0.035, -0.006), (0.038, 0.0), (0.035, 0.006), (0.024, 0.007)], "#141416", seg=16, axis="x", center=(sx * 0.074, 0, 0))
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Rollen und Stützen
def rad(p, c, r, w, col="#1c1d20", hub="#b9bdc2"):
    p.lathe("gummi", [(r * 0.72, -w / 2), (r * 0.94, -w / 2), (r, -w / 4), (r, w / 4), (r * 0.94, w / 2), (r * 0.72, w / 2)], col, seg=20, axis="x", center=c)
    p.lathe("plastik", [(0, -w * 0.42), (r * 0.72, -w * 0.30), (r * 0.72, w * 0.30), (0, w * 0.42)], hub, seg=16, axis="x", center=c)
    p.lathe("chrom", [(0, -w * 0.62), (r * 0.12, -w * 0.62), (r * 0.12, w * 0.62), (0, w * 0.62)], STAHL, seg=8, axis="x", center=c)


def rollen():
    out = []
    # Einkaufsroller („Hackenporsche“): steht aufrecht, Griff oben bei y = 0,98, Räder hinten (−z)
    p = Shop("hackenporsche", ao=0.2)
    for sx in (-1, 1):
        rad(p, (sx * 0.185, 0.085, -0.075), 0.085, 0.026)
        p.tube("alu", [(sx * 0.13, 0.06, -0.085), (sx * 0.13, 0.72, -0.085), (sx * 0.125, 0.92, -0.10), (sx * 0.10, 0.985, -0.135)], 0.009, STAHL, sides=8)
        p.tube("alu", [(sx * 0.13, 0.05, 0.13), (sx * 0.13, 0.05, -0.075)], 0.008, STAHL, sides=6)
        p.lathe("gummi", [(0, 0), (0.013, 0), (0.013, 0.05)], SCHWARZ, seg=8, center=(sx * 0.13, 0.0, 0.125))
    p.tube("chrom", [(-0.20, 0.085, -0.075), (0.20, 0.085, -0.075)], 0.006, STAHL, sides=6)
    p.tube("gummi", [(-0.105, 0.985, -0.135), (0.105, 0.985, -0.135)], 0.0155, SCHWARZ, sides=10)
    p.tube("alu", [(-0.13, 0.62, -0.085), (0.13, 0.62, -0.085)], 0.006, STAHL, sides=6)
    p.tint = True
    p.rbox("stoff", (0, 0.36, 0.03), (0.33, 0.60, 0.21), "#8d2f2b", bevel=0.04, n=3, taper=(1.04, 1.06))
    p.rbox("stoff", (0, 0.668, 0.035), (0.355, 0.05, 0.245), mix("#8d2f2b", "#000000", 0.25), bevel=0.022, n=2)
    p.tint = False
    p.label("karo", (0, 0.36, 0.1375), (0.30, 0.50))
    p.rbox("stoff", (0, 0.22, 0.146), (0.24, 0.20, 0.018), "#3b1c1a", bevel=0.007)
    for sx in (-1, 1):
        p.rbox("stoff", (sx * 0.09, 0.62, 0.158), (0.022, 0.10, 0.004), "#2a1614", n=0)
        p.rbox("messing", (sx * 0.09, 0.575, 0.161), (0.03, 0.022, 0.004), "#c8a455", n=0)
    lauch(p, (0.08, 0.50, 0.0), rot(0, -6, -6), 0.40)
    out.append(p)
    # Rollator: Griffe bei y = 0,90, z = −0,20 (zur Person), Korb vorn
    p = Shop("rollator", ao=0.2)
    c = "#7f1f2a"
    p.tint = True
    for sx in (-1, 1):
        x = sx * 0.245
        p.tube("lack", [(x, 0.10, 0.27), (x, 0.50, 0.10), (x, 0.74, -0.03)], 0.0125, c, sides=8)
        p.tube("lack", [(x, 0.10, -0.24), (x, 0.42, -0.08), (x, 0.60, 0.05)], 0.0125, c, sides=8)
    p.tube("lack", [(-0.245, 0.50, 0.10), (0.245, 0.50, 0.10)], 0.011, c, sides=8)
    p.tint = False
    for sx in (-1, 1):
        x = sx * 0.245
        p.tube("alu", [(x, 0.72, -0.02), (x, 0.88, -0.10)], 0.0105, STAHL, sides=8)
        p.tube("gummi", [(x, 0.895, -0.105), (x, 0.905, -0.24)], [0.016, 0.0185], SCHWARZ, sides=10)
        p.tube("alu", [(x, 0.865, -0.115), (x, 0.850, -0.21)], 0.005, STAHL, sides=6)                 # Bremshebel
        for z in (0.27, -0.24):
            rad(p, (x, 0.095, z), 0.095, 0.028, hub="#8f959b")
            p.rbox("plastik", (x, 0.125, z), (0.045, 0.075, 0.03), "#2b2d31", bevel=0.006)
    p.rbox("stoff", (0, 0.565, 0.0), (0.44, 0.022, 0.24), "#24262b", bevel=0.009, n=2)
    p.tube("stoff", [(-0.245, 0.80, -0.06), (-0.16, 0.815, 0.06), (0.16, 0.815, 0.06), (0.245, 0.80, -0.06)], 0.014, "#24262b", sides=8)
    # Korb aus Draht
    for y in (0.28, 0.36, 0.44):
        q = [(-0.18, y, 0.13), (0.18, y, 0.13), (0.18, y, 0.33), (-0.18, y, 0.33), (-0.18, y, 0.13)]
        p.tube("chrom", q, 0.0035 if y < 0.44 else 0.005, "#a9aeb4", sides=4, cap=False)
    for k in range(9):
        x = -0.16 + 0.04 * k
        p.tube("chrom", [(x, 0.44, 0.33), (x, 0.28, 0.33), (x, 0.28, 0.13), (x, 0.44, 0.13)], 0.0022, "#a9aeb4", sides=3, cap=False)
    p.blob("essen", (-0.09, 0.32, 0.23), (0.10, 0.052, 0.055), "#b9803f", rough=0.05, seg=12, rings=7, shade=0.2)
    p.rbox("papier", (0.08, 0.35, 0.23), (0.09, 0.14, 0.07), "#dfe8ee", bevel=0.004)
    out.append(p)
    # Gehstock: Griff bei 0, Spitze bei −0,86
    p = Shop("gehstock", ground=False, ao=0.0)
    from curve3 import smooth3
    p.tube("nussbaum", [(0, -0.84, 0), (0, -0.10, 0), (0, -0.035, 0.004)], [0.0085, 0.0105, 0.0115], "#5a3620", sides=9)
    p.tube("nussbaum", smooth3([(0, -0.04, 0.004), (0, -0.008, 0.012), (0, 0.004, 0.045), (0, -0.004, 0.085), (0, -0.018, 0.102)], 4), [0.0115, 0.012, 0.0125, 0.013, 0.0135, 0.0135, 0.014, 0.014, 0.014, 0.014, 0.014, 0.014, 0.0138, 0.0135, 0.013, 0.012, 0.009], "#5a3620", sides=9)
    p.lathe("messing", [(0.0122, -0.075), (0.0132, -0.072), (0.0132, -0.055), (0.0122, -0.052)], "#c8a455", seg=12)
    p.lathe("gummi", [(0, -0.865), (0.013, -0.865), (0.015, -0.85), (0.0115, -0.825), (0.009, -0.822)], SCHWARZ, seg=10)
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Kleines in der Hand
def kleines():
    out = []
    p = Shop("pizzakarton", ground=False, ao=0.05)                          # flach auf der Hand, Unterseite y = 0
    p.rbox("karton", (0, 0.02, 0), (0.335, 0.038, 0.335), "#e4ddcb", bevel=0.003)
    p.label("pizza", (0, 0.0395, 0), (0.325, 0.325), turn=rot(0, -90))
    p.rbox("karton", (0, 0.030, 0.168), (0.30, 0.012, 0.003), "#c9bfa6", n=0)
    out.append(p)
    p = Shop("paket", ground=True, ao=0.05)                                 # Mitte unten bei 0
    p.rbox("karton", (0, 0.13, 0), (0.38, 0.26, 0.28), "#b98e5e", bevel=0.005)
    p.rbox("papier", (0, 0.13, 0), (0.05, 0.2612, 0.2812), "#d8c09a", n=0)
    p.rbox("papier", (0.10, 0.17, 0.1405), (0.12, 0.08, 0.001), "#f1eee6", n=0)
    for k in range(3):
        p.rbox("papier", (0.095, 0.19 - k * 0.018, 0.1412), (0.09 - k * 0.02, 0.005, 0.0006), "#3a3a3a", n=0)
    out.append(p)
    # Eis in der Waffel: Griff in der Mitte der Waffel
    for name, balls in (("eis_a", ("#5a3622", "#f0dfb2")), ("eis_b", ("#c8465a", "#bcd6a0")), ("eis_rest", ())):
        p = Shop(name, ground=False, ao=0.04)
        p.lathe("essen", [(0.002, -0.075), (0.012, -0.045), (0.024, 0.0), (0.030, 0.030), (0.0315, 0.036), (0.027, 0.036), (0.020, 0.0)], "#cf9a52", seg=16)
        for k in range(8):
            for sg in (-1, 1):
                p.tube("essen", [(math.sin(k * 0.785 + sg * t * 1.2) * (0.0035 + 0.0275 * t), -0.073 + 0.105 * t, math.cos(k * 0.785 + sg * t * 1.2) * (0.0035 + 0.0275 * t)) for t in np.linspace(0, 1, 5)], 0.0009, "#a8743a", sides=3, cap=False)
        for k, c in enumerate(balls):
            p.blob("feucht", (0.004 * (1 - 2 * k), 0.052 + k * 0.040, 0), (0.034 - k * 0.003, 0.030, 0.034 - k * 0.003), c, rough=0.10, name=str(k), seg=14, rings=9)
        if not balls:
            p.blob("feucht", (0, 0.032, 0), (0.026, 0.012, 0.026), "#f0dfb2", rough=0.15, seg=12, rings=6)
        out.append(p)
    # Kaffee zum Mitnehmen: Becher mit Manschette und Deckel, unten bei 0
    p = Shop("kaffeebecher", ground=False, ao=0.03)
    p.lathe("papier", [(0.0, 0.0), (0.0285, 0.0), (0.0295, 0.003), (0.0385, 0.100), (0.0400, 0.103), (0.0385, 0.106)], "#efe9dc", seg=22)
    p.lathe("karton", [(0.0322, 0.030), (0.0335, 0.030), (0.0382, 0.080), (0.0370, 0.080)], "#8f6a45", seg=22)
    p.lathe("plastik", [(0.0412, 0.101), (0.0412, 0.108), (0.0375, 0.110), (0.0370, 0.118), (0.0340, 0.120), (0.0325, 0.1165), (0.0, 0.1165)], "#1d1b1a", seg=22)
    p.rbox("plastik", (0, 0.1175, 0.024), (0.013, 0.002, 0.005), "#0a0909", n=0)
    out.append(p)
    p = Shop("eis_klecks", ground=False, ao=0.02)                            # heruntergefallen: Waffel steht im Klecks
    p.blob("feucht", (0, 0.004, 0), (0.058, 0.010, 0.050), "#f0dfb2", rough=0.22, seg=30, rings=7, flat=0.2)
    p.blob("feucht", (0.012, 0.010, 0.006), (0.034, 0.016, 0.032), "#5a3622", rough=0.25, seg=12, rings=6)
    p.lathe("essen", [(0.030, 0.016), (0.0315, 0.022), (0.024, 0.05), (0.012, 0.095), (0.002, 0.125)], "#cf9a52", seg=14, center=(0.012, 0, 0.006))
    out.append(p)
    # Handy, heil und gesprungen (Rückseite nach −z)
    for name, cell in (("handy", "bildschirm"), ("handy_riss", "bildschirm_riss")):
        p = Shop(name, ground=False, ao=0.0)
        p.tint = True
        p.rbox("plastik", (0, 0, 0), (0.073, 0.150, 0.0085), "#24262b", bevel=0.004, n=2)
        p.tint = False
        p.label(cell, (0, 0, 0.0044), (0.067, 0.142), mat="keramik")
        p.rbox("plastik", (0.018, 0.052, -0.0045), (0.024, 0.030, 0.003), "#121317", bevel=0.0012)
        out.append(p)
    # Schlüsselbund, hängt am Ring
    p = Shop("schluesselbund", ground=False, ao=0.0)
    p.tube("chrom", arc3((0, -0.012, 0), 0.012, 0, 360, 14), 0.0012, STAHL, sides=4, cap=False)
    for k in range(4):
        t = rot(k * 23 - 30, 0, k * 14 - 22)
        c = ["#c8a455", STAHL, "#c8a455", "#9a9ea2"][k]
        m = "messing" if k % 2 == 0 else "chrom"
        p.place((0, -0.024, 0), t)
        p.lathe(m, [(0.004, -0.001), (0.011, -0.001), (0.011, 0.001), (0.004, 0.001)], c, seg=12, axis="z", center=(0, -0.010, 0))
        p.rbox(m, (0, -0.036, 0), (0.0065, 0.034, 0.0018), c, n=0)
        for q in range(3):
            p.rbox(m, (0.0042, -0.034 - q * 0.007, 0), (0.003, 0.0035, 0.0018), c, n=0)
        p.place()
    p.rbox("leder", (0.004, -0.045, 0.006), (0.020, 0.042, 0.004), "#a8352c", bevel=0.0015)
    out.append(p)
    p = Shop("taschentuch", ground=False, ao=0.02)
    p.blob("papier", (0, 0, 0), (0.034, 0.038, 0.020), "#f2f0ea", rough=0.42, seg=22, rings=14)
    out.append(p)
    for k in range(2):
        p = Shop("knaeuel_%d" % k, ground=False, ao=0.03)
        p.blob("papier", (0, 0.024, 0), (0.030, 0.024, 0.027), ["#e4dcc8", "#c9cdd0"][k], rough=0.5, name="k%d" % k, seg=20, rings=13)
        out.append(p)
    p = Shop("hundebeutel", ground=False, ao=0.02)
    p.blob("plastik", (0, -0.062, 0), (0.026, 0.028, 0.024), "#1c1d20", rough=0.14, seg=20, rings=13)
    p.tube("plastik", [(0, -0.040, 0), (0, -0.018, 0.002), (0.003, 0.0, 0.0)], [0.012, 0.005, 0.008], "#1c1d20", sides=6)
    out.append(p)
    # Ei: ganz und zerlaufen
    p = Shop("ei", ground=False, ao=0.0)
    p.blob("keramik", (0, 0.022, 0), (0.0215, 0.028, 0.0215), "#d9a87c", seg=12, rings=9)
    out.append(p)
    p = Shop("ei_kaputt", ground=False, ao=0.0)
    p.blob("feucht", (0, 0.001, 0), (0.060, 0.0035, 0.052), "#eceae0", rough=0.24, seg=32, rings=5)
    p.blob("feucht", (0.008, 0.005, 0.004), (0.019, 0.009, 0.019), "#eba021", seg=12, rings=6)
    for k in range(5):
        a = k * 1.3
        p.rbox("keramik", (0.035 * math.sin(a), 0.006, 0.032 * math.cos(a)), (0.016, 0.0015, 0.013), "#d9a87c", bevel=0.0005, turn=rot(k * 50, 25, 20 * (k % 3 - 1)))
    out.append(p)
    # Brötchenhälfte zum Knabbern, Zeitung aufgeschlagen, gefaltet
    p = Shop("zeitung_offen", ground=False, ao=0.0)                          # wird gelesen: Seiten nach −z (zum Gesicht), Mitte unten bei 0
    for sx in (-1, 1):
        n = 7
        xs = [sx * 0.29 * k / (n - 1) for k in range(n)]
        zs = [0.030 * math.sin(math.pi * k / (n - 1) * 0.8) - 0.10 * (k / (n - 1)) ** 2 for k in range(n)]
        for back in (0, 1):
            cell = ("zeitung_l" if sx > 0 else "zeitung_r") if not back else ("zeitung_titel" if sx < 0 else "zeitung_l")
            lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
            pos, nrm, uv, tri = [], [], [], []
            for k in range(n):
                t = k / (n - 1)
                d = 1e-3 * (1 if back else 0)
                for y, v in ((0.0, 1.0), (0.41 - 0.012 * math.sin(3 * t), 0.0)):
                    pos.append((xs[k], y, zs[k] + d))
                    nrm.append((0, 0, 1 if back else -1))
                    u = t if (sx > 0) == bool(back) else 1 - t
                    uv.append((u0 + uw * u, v0 + vh * v))
            for k in range(n - 1):
                b = k * 2
                tri += [(b, b + 2, b + 3), (b, b + 3, b + 1)]
            p.add("bild", np.array(pos), nrm, tri, (1, 1, 1), uv=np.array(uv), layer=lay)
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Plätze: Schach, Lager auf Pappe
def figur(p, kind, x, z, y, col):
    c = "#e8d6b0" if col == 0 else "#2e2019"
    prof = {"b": [(0, 0), (0.010, 0), (0.0105, 0.004), (0.005, 0.009), (0.004, 0.018), (0.0075, 0.020)],
            "k": [(0, 0), (0.013, 0), (0.0135, 0.005), (0.006, 0.012), (0.005, 0.036), (0.010, 0.046), (0.0085, 0.050), (0, 0.052)],
            "t": [(0, 0), (0.012, 0), (0.0125, 0.005), (0.007, 0.010), (0.0065, 0.024), (0.010, 0.026), (0.010, 0.035), (0, 0.034)],
            "l": [(0, 0), (0.012, 0), (0.0125, 0.005), (0.0055, 0.010), (0.004, 0.028), (0.0075, 0.034), (0.005, 0.042), (0, 0.047)]}[kind]
    p.lathe("lackholz", prof, c, seg=9, center=(x, y, z))
    if kind == "b":
        p.blob("lackholz", (x, y + 0.024, z), (0.007, 0.007, 0.007), c, seg=8, rings=5)
    if kind == "k":
        p.rbox("lackholz", (x, y + 0.058, z), (0.0035, 0.013, 0.0035), c, n=0)
        p.rbox("lackholz", (x, y + 0.060, z), (0.010, 0.0035, 0.0035), c, n=0)


def plaetze():
    out = []
    # Schachtisch: Klapptisch 0,62 x 0,62, 0,72 hoch, Partie im Gang
    p = Shop("schachtisch", ao=0.25)
    p.rbox("altholz", (0, 0.715, 0), (0.64, 0.025, 0.64), "#8a5f3a", bevel=0.006, n=2)
    p.label("schach", (0, 0.7285, 0), (0.42, 0.42), turn=rot(0, -90), mat="lackholz")
    for sx in (-1, 1):
        p.tube("eisen", [(sx * 0.27, 0.01, -0.27), (sx * 0.27, 0.70, 0.25)], 0.011, "#3a3d40", sides=8)
        p.tube("eisen", [(sx * 0.245, 0.01, 0.27), (sx * 0.245, 0.70, -0.25)], 0.011, "#3a3d40", sides=8)
    for z in (-0.27, 0.27):
        p.tube("eisen", [(-0.27, 0.012, z), (0.27, 0.012, z)], 0.010, "#3a3d40", sides=8)
    q = 0.42 / 8
    brett = ["t...k..t", "bb...bbb", "..l.....", "...b....", "...b....", "..l..b..", "bbb...bb", "t..k...t"]
    for r, row in enumerate(brett):
        for f, ch in enumerate(row):
            if ch != ".":
                figur(p, ch, (f - 3.5) * q, (r - 3.5) * q, 0.729, 1 if r < 4 else 0)
    for k in range(5):
        figur(p, "bbbll"[k], 0.265, -0.10 + k * 0.032, 0.728, 0)
        figur(p, "bblbt"[k], -0.265, 0.12 - k * 0.034, 0.728, 1)
    p.rbox("plastik", (0.255, 0.752, 0.19), (0.045, 0.05, 0.10), "#6a2a22", bevel=0.006)                      # Schachuhr
    for z in (0.166, 0.214):
        p.lathe("keramik", [(0.020, 0.0), (0.018, -0.002), (0, -0.002)], "#efe9da", seg=14, axis="x", center=(0.2325, 0.752, z))
    p.solid((0, 0.36, 0), (0.62, 0.72, 0.62))
    out.append(p)
    p = Shop("klapphocker", ao=0.2)                                                                            # Sitz bei 0,45
    p.tint = True
    p.rbox("stoff", (0, 0.447, 0), (0.38, 0.018, 0.34), "#2f5a4a", bevel=0.008, n=2)
    p.tint = False
    for sx in (-1, 1):
        p.tube("eisen", [(sx * 0.18, 0.01, -0.15), (sx * 0.18, 0.44, 0.15)], 0.009, "#54585c", sides=7)
        p.tube("eisen", [(sx * 0.165, 0.01, 0.15), (sx * 0.165, 0.44, -0.15)], 0.009, "#54585c", sides=7)
    out.append(p)
    # Lager auf Pappe: Pappe, Schlafsack, Decke, Rucksack, Becher, Schild. Sauber zusammengelegt.
    p = Shop("lager", ao=0.25)
    p.rbox("karton", (0, 0.006, 0), (1.15, 0.010, 0.78), "#a87f52", bevel=0.002)
    p.rbox("karton", (0.05, 0.014, 0.03), (0.98, 0.008, 0.66), "#b98e5e", bevel=0.002, turn=rot(3))
    p.tube("stoff", [(0.36, 0.115, -0.30), (0.36, 0.118, -0.15), (0.36, 0.116, 0.02)], [0.090, 0.098, 0.088], "#2f4a3f", sides=16)      # eingerollter Schlafsack
    for z in (-0.22, -0.05):
        p.tube("leder", [(0.36 + 0.099 * math.sin(a), 0.116 + 0.099 * math.cos(a), z) for a in np.linspace(0, 6.283, 17)], 0.006, "#1c1d20", sides=5, cap=False)
    p.rbox("strick", (-0.16, 0.040, -0.02), (0.52, 0.045, 0.46), "#6a4a5a", bevel=0.020, n=3, turn=rot(-4))
    p.rbox("strick", (-0.17, 0.073, -0.03), (0.50, 0.028, 0.44), "#7a5666", bevel=0.013, n=2, turn=rot(-3))
    p.rbox("stoff", (0.36, 0.20, 0.24), (0.26, 0.38, 0.17), "#4a4438", bevel=0.05, n=3, turn=rot(12, -8), taper=(0.8, 0.75))
    p.rbox("stoff", (0.375, 0.13, 0.335), (0.19, 0.15, 0.04), "#3f3a30", bevel=0.015, n=2, turn=rot(12, -8))
    p.lathe("papier", [(0.027, 0.0), (0.038, 0.095), (0.0395, 0.098), (0.036, 0.098), (0.026, 0.010), (0, 0.010)], "#e8e2d4", seg=16, center=(0.02, 0.018, 0.36))
    for k in range(5):
        p.lathe("messing" if k % 2 else "chrom", [(0, 0.0), (0.011, 0.0), (0.011, 0.002), (0, 0.002)], "#c8a455" if k % 2 else STAHL, seg=10, center=(0.02 + 0.010 * math.sin(k * 2.0), 0.030 + k * 0.0022, 0.36 + 0.010 * math.cos(k * 2.0)))
    p.rbox("karton", (-0.28, 0.115, 0.30), (0.30, 0.17, 0.006), "#b08a5c", n=0, turn=rot(0, -18))
    p.label("schild", tuple(np.array((-0.28, 0.115, 0.30)) + rot(0, -18) @ np.array((0, 0, 0.0036))), (0.28, 0.15), turn=rot(0, -18))
    p.rbox("papier", (-0.46, 0.030, -0.25), (0.13, 0.026, 0.19), "#7a2f2a", bevel=0.003, turn=rot(20))                # Taschenbuch
    p.rbox("papier", (-0.459, 0.030, -0.2505), (0.126, 0.021, 0.192), "#e8e0cc", n=0, turn=rot(20))
    out.append(p)
    # Napf mit Wasser (vor Läden und beim Lager)
    p = Shop("wassernapf", ao=0.06)
    p.lathe("chrom", [(0, 0.0), (0.105, 0.0), (0.110, 0.006), (0.088, 0.055), (0.092, 0.058), (0.082, 0.056), (0.072, 0.012), (0, 0.012)], STAHL, seg=22)
    p.lathe("feucht", [(0.078, 0.042), (0, 0.042)], "#8fa6ad", seg=20)
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Karneval
def karneval():
    out = []
    p = Shop("narrenkappe", ground=False, ao=0.05)                          # sitzt auf dem Kopf: Rand bei y = 0
    for k in range(6):
        c = ["#b3262e", "#f1efe8"][k % 2]
        p.lathe("stoff", [(0.108, 0.0), (0.112, 0.030), (0.104, 0.075), (0.070, 0.118), (0.0, 0.135)], c, seg=4, arc=(k * 60, k * 60 + 60))
    p.lathe("messing", [(0.110, -0.004), (0.114, 0.006), (0.113, 0.018), (0.110, 0.020)], "#d8b04a", seg=24)
    from curve3 import smooth3
    for sx in (-1, 1):
        q = smooth3([(sx * 0.05, 0.10, 0), (sx * 0.11, 0.155, 0), (sx * 0.17, 0.135, 0), (sx * 0.195, 0.075, 0)], 4)
        p.tube("stoff", q, [0.045 - 0.036 * k / (len(q) - 1) for k in range(len(q))], "#b3262e" if sx < 0 else "#f1efe8", sides=9)
        p.blob("messing", (sx * 0.197, 0.058, 0), (0.015, 0.015, 0.015), "#d8b04a", seg=10, rings=7)
    out.append(p)
    p = Shop("rote_nase", ground=False, ao=0.0)
    p.blob("plastik", (0, 0, 0), (0.021, 0.020, 0.018), "#cf1f26", seg=12, rings=8)
    out.append(p)
    for k, c in enumerate(("#c23a4a", "#3a78b0", "#d8a22e")):
        p = Shop("kamelle_%d" % k, ground=False, ao=0.0)
        p.blob("feucht", (0, 0.009, 0), (0.013, 0.009, 0.009), c, seg=8, rings=5)
        for sx in (-1, 1):
            p.lathe("papier", [(0.002, 0.011), (0.011, 0.024), (0.010, 0.025), (0.001, 0.012)], mix(c, "#ffffff", 0.4), seg=8, axis="x", center=(0, 0.009, 0)) if sx > 0 else \
                p.lathe("papier", [(0.001, -0.012), (0.010, -0.025), (0.011, -0.024), (0.002, -0.011)], mix(c, "#ffffff", 0.4), seg=8, axis="x", center=(0, 0.009, 0))
        out.append(p)
    p = Shop("strueusschen", ground=False, ao=0.02)
    for k in range(5):
        a = k * 1.257
        p.tube("blatt", [(0, -0.05, 0), (0.012 * math.sin(a), 0.03, 0.012 * math.cos(a))], 0.0014, "#4f7a3a", sides=4, cap=False)
        p.blob("blatt", (0.018 * math.sin(a), 0.042, 0.018 * math.cos(a)), (0.012, 0.010, 0.012), ["#d8c23a", "#e8e6de", "#c23a4a"][k % 3], rough=0.5, name=str(k), seg=8, rings=5)
        p.leaf("blatt", (0, -0.02, 0), (0.035 * math.sin(a + 0.6), 0.02, 0.035 * math.cos(a + 0.6)), 0.016, "#5a8544")
    out.append(p)
    return out


BUILD = [taschen, ruecken, rollen, kleines, plaetze, karneval]

if __name__ == "__main__":
    shopkit.write_all("alltag", BUILD, make_sheet(), out=OUT)
