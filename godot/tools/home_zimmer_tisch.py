"""Schreibtisch mit zwei Bildschirmen, Rechner, Router und Drehstuhl (Auftrag 67), nach dem Video des Spielers. Tisch: Breite x, der Stuhl steht bei +z,
die Wand liegt bei z = -0,34; Platte 0,758. Rechte Hand (Maus, Regal) = +x."""
import math
from functools import partial

import numpy as np
from shapely.geometry import box as rechteck

import shopkit
from home_zimmer_stoff import bogen, gitter, loft, normals, polster
from shopkit import Shop, mix, rot, rrect, seed

TOP = 0.758
SCHWARZ = "#1e1e20"


def cells(s):
    # Bildschirm: dunkelblaue Seite mit Textzeilen, oben ein blaugrauer Balken, dunkle Spalte (Aufteilung wie bisher), erfundene Oberfläche
    im, d = s.cell("wz_schirm", 640, 360, "#1f2740")
    r = seed("schirm")
    d.rectangle((0, 0, 640, 30), fill="#2d3654")
    d.rectangle((524, 0, 640, 360), fill="#171d31")
    for k in range(3):
        d.rounded_rectangle((12 + k * 92, 8, 92 + k * 92, 30), 4, fill="#1f2740" if k == 0 else "#3b4566")
        d.rectangle((22 + k * 92, 17, 62 + k * 92, 20), fill="#b4bcd6" if k == 0 else "#a9afbb")
    for k in range(12):
        y, w = 52 + k * 23, int(r.integers(130, 350))
        x = 250 - w // 2
        while w > 6:
            q = min(int(r.integers(14, 46)), w)
            d.rectangle((x, y, x + q, y + 5), fill=("#8e98bd", "#7a86b4", "#a78fc0")[k % 3])
            x, w = x + q + 6, w - q - 6
    for k in range(9):
        y = 22 + k * 36
        d.ellipse((538, y, 554, y + 16), fill="#6d7585")
        d.rectangle((562, y + 2, 562 + int(r.integers(30, 62)), y + 5), fill="#a6acb8")
        d.rectangle((562, y + 10, 562 + int(r.integers(20, 50)), y + 12), fill="#737b8a")
    # zweiter Schirm: blaugraue Fläche, links eine Leiste mit Zeilen, unten heller Streifen
    im, d = s.cell("wz_schirm2", 480, 270, "#5d6c78")
    for y in range(270):
        k = y / 270
        d.line((0, y, 480, y), fill=tuple(int(a + (b - a) * k) for a, b in zip((74, 88, 100), (132, 148, 160))))
    d.rectangle((0, 0, 118, 270), fill="#48545f")
    for k in range(11):
        w = int(r.integers(34, 78))
        d.rectangle((12, 16 + k * 22, 24, 28 + k * 22), fill=("#a8b4bd", "#8a6f6a", "#7f9a8c")[k % 3])
        d.rectangle((30, 19 + k * 22, 30 + w, 23 + k * 22), fill="#b9c3ca")
    d.polygon([(118, 200), (250, 160), (360, 190), (480, 130), (480, 270), (118, 270)], fill="#8fa0ab")
    d.rounded_rectangle((300, 34, 372, 52), 4, fill="#c9d1d6")
    im, d = s.cell("wz_zettel", 120, 170, "#ece8dd")
    d.rectangle((12, 14, 70, 20), fill="#55534e")
    y = 34
    while y < 150:
        d.rectangle((12, y, int(r.integers(70, 108)), y + 2), fill="#9a968c")
        y += 9


def kabel(p, pts, r=0.0028, c="#1b1b1d", n=5, sides=5):
    p.tube("gummi", bogen(pts, n), r, c, sides=sides)


def dose(p, at, turn=None, n=1, farbe="#e6e3da"):
    """Steckdose, Rahmen für `n`, schaut nach +z; Topf mit Kontakten."""
    p.place(at, turn)
    p.box("plastik", (0, 0, 0.0045), (0.081 * n, 0.081, 0.009), farbe, bevel=0.003)
    for k in range(n):
        x = (k - (n - 1) / 2) * 0.071
        p.box("plastik", (x, 0, 0.0095), (0.055, 0.055, 0.004), mix(farbe, "#ffffff", 0.25), bevel=0.0015)
        p.lathe("plastik", [(0, 0.0022), (0.0165, 0.0022), (0.0185, 0.0128), (0.0205, 0.0128)], mix(farbe, "#000000", 0.10), seg=16, axis="z", center=(x, 0, 0))
        for s in (-1, 1):
            p.lathe("matt", [(0.0026, 0), (0, 0)], "#17171a", seg=6, axis="z", center=(x + s * 0.0095, 0, 0.0125))
            p.box("chrom", (x, s * 0.0170, 0.0110), (0.005, 0.0022, 0.005), "#b9bdc0", n=0)
    p.place()


def stecker(p, at, turn=None, c="#1c1c1e"):
    """Schukostecker, steckt nach -z, Kabel kommt nach unten heraus (y = -0,03 unter der Mitte)."""
    p.place(at, turn)
    p.lathe("plastik", [(0.0178, 0), (0.0178, 0.012), (0.0150, 0.022), (0.0100, 0.026), (0, 0.027)], c, seg=16, axis="z")
    p.tube("gummi", [(0, -0.006, 0.014), (0, -0.018, 0.014), (0, -0.030, 0.014)], [0.0065, 0.0055, 0.0036], c, sides=8)
    p.place()


def tisch():
    p = Shop("wz_schreibtisch", ao=0.16)
    p.wear = 0.25
    p.box("eiche", (0, TOP - 0.014, 0), (1.60, 0.028, 0.66), "#a87a4e", bevel=0.003, n=2)
    for x in (-0.74, 0.74):
        for z in (-0.28, 0.28):
            p.box("blech", (x, 0.372, z), (0.045, 0.716, 0.045), SCHWARZ, bevel=0.004)
            p.lathe("gummi", [(0.019, 0), (0.021, 0.004), (0.021, 0.010), (0.008, 0.012), (0.008, 0.02)], "#101011", seg=12, center=(x, 0, z))
        p.box("blech", (x, 0.7, 0), (0.030, 0.045, 0.52), SCHWARZ, bevel=0.003)
    for z in (-0.28, 0.28):
        p.box("blech", (0, 0.7, z), (1.44, 0.045, 0.030), SCHWARZ, bevel=0.003)
    # Steckdosenleiste unter der Platte an der hinteren Zarge
    p.wear = 0.1
    p.box("plastik", (0.02, 0.652, -0.250), (0.38, 0.050, 0.034), "#d9d6cc", bevel=0.004)
    for k in range(5):
        x = -0.115 + k * 0.062
        p.lathe("plastik", [(0, 0.001), (0.017, 0.001), (0.019, 0.0045), (0.021, 0.003)], "#bdb9ae", seg=14, axis="z", center=(x, 0.652, -0.2335))
        if k < 4:
            p.lathe("plastik", [(0.0165, 0.0015), (0.0165, 0.020), (0.012, 0.0255), (0, 0.026)], "#1c1c1e", seg=14, axis="z", center=(x, 0.652, -0.2335))
    # Schreibunterlage, lang und schwarz
    p.wear = 0.0
    p.place((0.12, TOP, 0.150), rot(0, -90))
    p.plate("stoff_fein", rrect(0.90, 0.33, 0.014, (0, 0)), 0.0, 0.0022, "#26272b", bevel=0.001)
    p.place()
    dose(p, (-0.55, 0.30, -0.34))
    p.box("plastik", (-0.55, 0.30, -0.33), (0.02, 0.02, 0.004), "#d9d6cc", n=0)
    stecker(p, (-0.55, 0.30, -0.3335))
    kabel(p, [(-0.55, 0.272, -0.3195), (-0.55, 0.19, -0.315), (-0.50, 0.10, -0.31), (-0.42, 0.11, -0.300), (-0.34, 0.40, -0.30), (-0.28, 0.60, -0.285), (-0.22, 0.650, -0.255), (-0.169, 0.652, -0.250)], 0.0036)
    # Kabel gehen hinter der Platte hinunter in die Leiste
    for k, (x, y, z) in enumerate(((-0.20, 0.965, -0.232), (0.46, 0.965, -0.200), (0.10, 0.83, -0.305), (-0.60, 0.775, -0.243))):
        sx = -0.115 + k * 0.062
        weg = [(x, y, z), (x + 0.01, y - 0.05, z - 0.045)] + ([(x + 0.01, 0.80, -0.318)] if y > 0.9 else []) + [(x * 0.8 + sx * 0.2, TOP - 0.02, -0.3355), (x * 0.4 + sx * 0.6, 0.62, -0.320), (sx + 0.02, 0.585, -0.250), (sx, 0.600, -0.205), (sx, 0.640, -0.202), (sx, 0.652, -0.209)]
        kabel(p, weg)
    # Tastatur und Maus: flach nach hinten zum Rechner
    kabel(p, [(-0.10, TOP + 0.010, 0.080), (-0.08, TOP + 0.0055, 0.04), (0.00, TOP + 0.003, -0.05), (0.06, TOP + 0.003, -0.12), (0.075, TOP + 0.010, -0.150)], 0.0018)
    kabel(p, [(0.355, TOP + 0.012, 0.095), (0.35, TOP + 0.0055, 0.05), (0.27, TOP + 0.003, -0.03), (0.17, TOP + 0.003, -0.10), (0.125, TOP + 0.010, -0.150)], 0.0014)
    # Karten und Zettel neben dem Router, flach
    for c, x, z, a, y in (("wz_zettel", -0.44, -0.02, -14, 0.0004), ("wz_zettel", -0.455, 0.00, 12, 0.0008)):
        p.place((x, TOP + y, z), rot(a, -90))
        p.label(c, (0, 0, 0), (0.105, 0.148), mat="papier")
    p.place()
    p.solid((0, 0.38, 0), (1.6, 0.76, 0.66))
    return p


def monitor(name="wz_monitor", bild="wz_schirm"):
    """Schmaler schwarzer Bildschirm, 0,61 × 0,36; Ursprung = Mitte des Fußes auf der Platte."""
    p = Shop(name, ao=0.08)
    p.wear = 0.1
    p.place((0, 0, 0), rot(0, -90))
    p.plate("blech", rrect(0.23, 0.17, 0.02), 0.0, 0.008, "#232326", bevel=0.002)
    p.place()
    p.tube("blech", bogen([(0, 0.006, -0.045), (0, 0.10, -0.050), (0, 0.22, -0.048), (0, 0.32, -0.046)], 3), [0.022] * 10, "#232326", sides=12, flat=0.45)
    p.box("plastik", (0, 0.32, -0.036), (0.10, 0.10, 0.022), "#1f1f22", bevel=0.006)
    y = 0.315
    p.box("plastik", (0, y - 0.02, -0.010), (0.40, 0.20, 0.034), "#1f1f22", bevel=0.014, n=2)
    p.box("plastik", (0, y, 0.006), (0.614, 0.362, 0.016), "#1b1b1d", bevel=0.004, n=2)
    p.glow = 0.62
    p.label(bild, (0, y + 0.004, 0.0146), (0.600, 0.340))
    p.glow = 0.0
    for k in range(5):
        p.box("matt", (0, y + 0.03 + k * 0.009, -0.0274), (0.20, 0.0035, 0.001), "#0f0f10", n=0)
    return p


def tastatur():
    """Helle Tastatur mit bunten Tasten (Mint, Rosa, Creme) und Licht darunter, etwas schräg. Ursprung = Mitte des Tischs in Höhe der Platte."""
    p = Shop("wz_tastatur", ao=0.03)
    p.wear = 0.0
    y0 = 0.0022
    p.place((-0.10, y0, 0.185), rot(-4, 3.5))
    p.box("plastik", (0, 0.009, 0), (0.392, 0.016, 0.142), "#e4e1da", bevel=0.004, n=2)
    # Boden zwischen den Tasten leuchtet in Regenbogenfarben
    p.glow = 0.55
    for k in range(20):
        p.box("licht", (-0.1805 + k * 0.019, 0.0170, 0), (0.019, 0.0012, 0.128), _regenbogen(0.92 - k / 20 * 0.95, 0.80, 0.85), n=0)
    p.glow = 0.0
    u, z0 = 0.0212, -0.0530
    reihen = [[1] * 13 + [2] + [1], [1.5] + [1] * 12 + [1.5] + [1], [1.75] + [1] * 11 + [2.25] + [1], [2.25] + [1] * 10 + [1.75] + [1, 1], [1.25, 1.25, 1.25, 6.25, 1, 1, 1] + [1, 1, 1]]
    b = 0.380 / 16
    pos, nrm, col, tri = [], [], [], []
    mint, rosa, creme = (np.array(shopkit.srgb(c)) for c in ("#8fd3bd", "#e3a0a0", "#e6e0cf"))

    def taste(x, z, w, h, c):
        a, e, t = w / 2 - 0.0012, 0.0092, 0.0018
        uu = [(-a, 0, -e), (a, 0, -e), (a, 0, e), (-a, 0, e)]
        oo = [(-a + t, h, -e + t * 0.7), (a - t, h, -e + t * 0.7), (a - t, h - 0.0008, e - t * 1.3), (-a + t, h - 0.0008, e - t * 1.3)]
        n0 = len(pos)
        for q in oo:
            pos.append(q)
            nrm.append((q[0] * 25, 1, q[2] * 25))
        for q in uu:
            pos.append(q)
            nrm.append((np.sign(q[0]), 0.35, np.sign(q[2])))
        for q in range(n0, n0 + 8):
            pos[q] = (pos[q][0] + x, pos[q][1] + 0.0174, pos[q][2] + z)
            col.append(np.array(c) * (1.0 if q < n0 + 4 else 0.80))
        tri.extend([(n0, n0 + 1, n0 + 2), (n0, n0 + 2, n0 + 3)])
        for k in range(4):
            i, j = k, (k + 1) % 4
            tri.extend([(n0 + i, n0 + j, n0 + 4 + j), (n0 + i, n0 + 4 + j, n0 + 4 + i)])
    for r, reihe in enumerate(reihen):
        x = -0.190
        for i, w in enumerate(reihe):
            rand = i == 0 or i >= len(reihe) - 2
            f = mint if rand or r == 0 and i > 11 else rosa if (i + r) % 7 in (1, 2) and r in (0, 1, 3) else creme
            taste(x + w * b / 2, z0 + 0.0095 + r * u * 1.03, w * b, 0.0092 - 0.0012 * min(r, 3) + (0.001 if r == 4 else 0), f)
            x += w * b
    p.add("plastik", pos, nrm, tri, np.clip(np.array(col), 0, 1))
    for s in (-1, 1):
        p.box("gummi", (s * 0.15, 0.0008, 0.055), (0.03, 0.0020, 0.010), "#111112", n=0)
    p.place()
    return p


def maus():
    """Weiß-rosa Maus, gewölbt, zwei Tasten, Rad, zwei rosa Lichtstreifen."""
    p = Shop("wz_maus", ao=0.02)
    p.wear = 0.0
    g, t = gitter(13, 17)
    q = np.sin((g * 2 - 1) * math.pi / 2)
    a, v = q[:, 0], q[:, 1]
    w = 0.032 * (1 - 0.10 * np.exp(-(v + 0.1) ** 2 / 0.1))
    k2 = np.maximum(np.abs(a), np.abs(v))
    r2 = np.where(k2 > 1e-6, np.hypot(a, v) / np.maximum(k2, 1e-6), 1)
    x, z = a / r2 ** 0.75 * w, v / r2 ** 0.9 * 0.061

    def hoch(a, v):
        return 0.004 + (0.034 - 0.006 * v ** 2 + 0.005 * v) * np.clip((1 - np.abs(a) ** 3.5) * (1 - np.abs(v) ** 3.0), 0, 1) ** 0.5
    h = hoch(a, v) - 0.0014 * np.exp(-(a / 0.05) ** 2) * (v < -0.05)
    m = np.column_stack([x, h, z])
    nn = normals(m, t)
    p.add("plastik", m, nn * np.sign(nn[:, 1].sum()), t, "#e3d9dc")
    p.lathe("gummi", [(0.0068, -0.0032), (0.0078, -0.002), (0.0078, 0.002), (0.0068, 0.0032)], "#3a3a3e", seg=14, axis="x", center=(0, 0.0315, -0.030))
    p.glow = 1.3
    for s in (-1, 1):
        vv = np.linspace(-0.25, 0.72, 9)
        aa = s * np.linspace(0.30, 0.62, 9)
        rr = np.hypot(aa, vv) / np.maximum(np.maximum(np.abs(aa), np.abs(vv)), 1e-6)
        p.tube("licht", np.column_stack([aa / rr ** 0.75 * 0.0315, hoch(aa, vv) + 0.0003, vv / rr ** 0.9 * 0.061]), 0.0022, "#ec4fe0", sides=5)
    p.glow = 0.0
    p.place()
    return p


def kleinkram():
    """Router mit rotem Deckel, Kopfhörer, Stofftier, Spielecontroller, heller Stoffballen in der Ecke. Ursprung wie die Tastatur."""
    p = Shop("wz_tisch_kram", ao=0.05)
    p.wear = 0.0
    # Router: weiß, dunkelroter Deckel, Lüftungsschlitze, zwei grüne Lämpchen, liegt schräg
    p.place((-0.63, 0, -0.165), rot(8))
    p.rbox("plastik", (0, 0.021, 0), (0.245, 0.036, 0.165), "#e0ddd4", bevel=0.012, n=2)
    p.rbox("plastik", (0.008, 0.0385, 0.010), (0.205, 0.008, 0.122), "#7c2227", bevel=0.0035, n=2)
    for k in range(9):
        p.box("matt", (-0.092 + k * 0.023, 0.0392, -0.066), (0.014, 0.001, 0.010), "#8b8880", n=0)
    p.glow = 1.5
    for x in (0.045, 0.080):
        p.box("licht", (x, 0.0430, 0.062), (0.022, 0.0012, 0.0042), "#7dff3a", n=0)
    p.glow = 0.0
    for x in (-0.09, 0.09):
        p.box("gummi", (x, 0.0018, 0), (0.02, 0.0036, 0.12), "#2a2a2c", n=0)
    # kleine weiße Dose auf den Karten
    p.place((-0.45, 0.0012, -0.015), rot(10))
    p.box("plastik", (0, 0.010, 0), (0.078, 0.020, 0.090), "#e2dfd6", bevel=0.006, n=2)
    p.box("matt", (0, 0.0203, 0), (0.024, 0.0008, 0.028), "#4a4a4c", n=0)
    # Kopfhörer, liegt
    p.place((-0.50, 0, 0.235), rot(150))
    w = np.linspace(-0.12, math.pi + 0.12, 17)
    q = np.column_stack([0.083 * np.cos(w), 0.034 + 0.004 * np.sin(w), -0.088 * np.sin(w)])
    p.tube("plastik", q, 0.0085, "#242427", sides=8, flat=0.5)
    p.tube("leder", q[4:13] * (0.93, 1, 0.93) + (0, 0.0, 0), 0.0075, "#303034", sides=8)
    for s in (-1, 1):
        prof = [(0.036, -0.004), (0.036, 0.008), (0.030, 0.014), (0, 0.014)]
        p.lathe("plastik", prof if s > 0 else [(r, -y) for r, y in prof[::-1]], "#242427", seg=18, axis="x", center=(s * 0.083, 0.037, 0.016))
        ring = [(s * 0.076, 0.037 + 0.025 * math.cos(b), 0.016 + 0.025 * math.sin(b)) for b in np.linspace(0, math.tau, 15)]
        p.tube("leder", ring, 0.0105, "#303034", sides=7, cap=False)
    # Stofftier: grau-weiß, sitzt am Router
    p.place((-0.745, 0, 0.02), rot(35))
    fell, hell, dkl = "#8f8b84", "#d8d4ca", "#3c3936"
    p.blob("stoff", (0, 0.044, 0), (0.040, 0.046, 0.036), fell, seg=14, rings=9)
    p.blob("stoff", (0, 0.040, 0.012), (0.028, 0.034, 0.028), hell, seg=12, rings=8)
    p.blob("stoff", (0, 0.106, 0.006), (0.038, 0.032, 0.033), hell, seg=14, rings=9)
    p.blob("stoff", (0, 0.094, 0.034), (0.014, 0.011, 0.014), hell, seg=10, rings=6)
    p.blob("matt", (0, 0.099, 0.047), (0.005, 0.004, 0.004), "#1b1b1d", seg=8, rings=5)
    for s in (-1, 1):
        p.blob("stoff", (s * 0.017, 0.110, 0.029), (0.012, 0.010, 0.009), dkl, seg=8, rings=6)
        p.blob("keramik", (s * 0.016, 0.111, 0.0365), (0.0035, 0.0035, 0.003), "#121213", seg=6, rings=5)
        p.blob("stoff", (s * 0.028, 0.136, 0.002), (0.012, 0.014, 0.007), fell, seg=8, rings=6)
        p.blob("stoff", (s * 0.040, 0.060, 0.012), (0.012, 0.028, 0.013), fell, seg=8, rings=6)
        p.blob("stoff", (s * 0.024, 0.013, 0.034), (0.014, 0.013, 0.024), fell, seg=8, rings=6)
    # Controller, weiß
    p.place((0.615, 0, 0.225), rot(-20))
    ringe = []
    for t in np.linspace(-1, 1, 15):
        b = 0.022 + 0.016 * abs(t) ** 1.5 - 0.030 * max(abs(t) - 0.75, 0)
        zc = 0.030 * abs(t) ** 2.2
        hh = 0.0165 - 0.004 * abs(t) ** 2 - 0.028 * max(abs(t) - 0.80, 0)
        ringe.append([(t * 0.072, 0.0185 - 0.004 * abs(t) + hh * math.sin(w), zc + b * math.cos(w)) for w in np.linspace(0, math.tau, 14, endpoint=False)])
    loft(p, "plastik", ringe, "#e4e2db", (True, True))
    for x, z in ((-0.040, -0.004), (0.020, 0.012)):
        p.lathe("gummi", [(0.0075, 0.028), (0.0060, 0.036), (0.0085, 0.039), (0.0080, 0.042), (0, 0.041)], "#2c2c2e", seg=12, center=(x, 0, z))
    for x, z, c in ((0.044, -0.006, "#c9b23c"), (0.036, 0.002, "#3f6da0"), (0.052, 0.002, "#b0393a"), (0.044, 0.010, "#4a8a5a")):
        p.lathe("plastik", [(0.0036, 0.026), (0.0036, 0.0325), (0, 0.033)], c, seg=8, center=(x, 0, z))
    # heller gemusterter Ballen, lehnt hinten in der Ecke
    p.place((0.735, 0.0, -0.215), rot(-20, -9))
    ringe = []
    for i, t in enumerate(np.linspace(0, 1, 9)):
        k = (0.80, 0.97, 1, 1, 0.98, 1, 0.99, 0.95, 0.72)[i]
        ringe.append([(0.062 * k * math.copysign(abs(math.cos(w)) ** 0.7, math.cos(w)), 0.008 + 0.40 * t, 0.040 * k * math.copysign(abs(math.sin(w)) ** 0.7, math.sin(w))) for w in np.linspace(0, math.tau, 16, endpoint=False)])
    loft(p, "geflecht", ringe, "#b09a7c", (True, True))
    p.place()
    return p


def _regenbogen(t, s, v):
    import colorsys
    return colorsys.hsv_to_rgb(t % 1.0, s, v)


def rechner():
    """Flacher schwarzer Rechner, liegt zwischen den Füßen der Bildschirme: 0,30 × 0,12 × 0,165."""
    p = Shop("wz_rechner", ao=0.06)
    p.wear = 0.15
    p.box("blech", (0, 0.063, 0), (0.30, 0.114, 0.165), "#1d1e20", bevel=0.005, n=2)
    for x in (-0.115, 0.115):
        p.box("gummi", (x, 0.0035, 0), (0.022, 0.007, 0.13), "#111112", n=0)
    p.box("matt", (0, 0.063, 0.0830), (0.282, 0.096, 0.002), "#17181a", n=0)
    for k in range(4):
        p.box("blech", (-0.03, 0.040 + k * 0.016, 0.0845), (0.190, 0.004, 0.002), "#2a2b2e", n=0)
    for k in range(2):
        p.box("matt", (0.095 + k * 0.025, 0.040, 0.0842), (0.014, 0.006, 0.002), "#0d0d0e", n=0)
    p.box("matt", (0, 0.07, -0.0830), (0.05, 0.03, 0.002), "#0d0d0e", n=0)
    return p


def stuhl():
    """Drehstuhl: Fünfstern mit Rollen, Gasfeder, gepolsterter Sitz, Netzrücken im Rahmen, Armlehnen. Man schaut nach +z."""
    p = Shop("wz_drehstuhl", ao=0.18)
    p.wear = 0.2
    pl = "#222326"
    # Fünfstern
    p.lathe("plastik", [(0.036, 0.082), (0.040, 0.088), (0.040, 0.112), (0.032, 0.124), (0.024, 0.126)], pl, seg=20)
    for k in range(5):
        p.place((0, 0, 0), rot(72 * k + 36))
        q = bogen([(0, 0.104, 0.025), (0, 0.108, 0.10), (0, 0.098, 0.20), (0, 0.082, 0.288)], 2)
        rings = [[(math.copysign(abs(math.cos(a)) ** 0.7, math.cos(a)) * w, c[1] + math.copysign(abs(math.sin(a)) ** 0.7, math.sin(a)) * h, c[2]) for a in np.linspace(0, math.tau, 10, endpoint=False)]
                 for c, w, h in zip(q, np.linspace(0.027, 0.017, len(q)), np.linspace(0.020, 0.011, len(q)))]
        loft(p, "plastik", rings, pl, (False, True))
        # Rolle: Gabel, zwei Räder, um eine zufällige Richtung gedreht
        p.place(rot(72 * k + 36) @ np.array((0, 0, 0.278)), rot(72 * k + 50 + 47 * k))
        p.rod("chrom", (0, 0.050, 0), (0, 0.078, 0), 0.0055, "#9a9da1", sides=8)
        p.lathe("plastik", [(0.0245, -0.004), (0.0245, 0.004)], pl, seg=12, axis="x", center=(0, 0.032, -0.012), arc=(-100, 100))
        p.box("plastik", (0, 0.046, -0.006), (0.010, 0.022, 0.022), pl, bevel=0.003)
        for s in (-1, 1):
            p.lathe("gummi", [(0.0, 0.0), (0.0245, 0.0), (0.027, 0.003), (0.027, 0.014), (0.024, 0.017), (0.010, 0.019), (0, 0.019)] if s > 0 else [(0, -0.019), (0.010, -0.019), (0.024, -0.017), (0.027, -0.014), (0.027, -0.003), (0.0245, 0.0), (0, 0.0)], "#2f3033", seg=16, axis="x", center=(0.0055 * s, 0.027, -0.012))
    p.place()
    # Gasfeder und Mechanik
    p.lathe("plastik", [(0.027, 0.12), (0.027, 0.24), (0.024, 0.245)], "#1a1a1c", seg=16)
    p.lathe("chrom", [(0.0145, 0.24), (0.0145, 0.40)], "#b4b8bc", seg=14)
    p.box("blech", (0, 0.405, -0.01), (0.15, 0.040, 0.20), "#1c1c1e", bevel=0.008)
    p.tube("eisen", bogen([(0.06, 0.405, 0.03), (0.16, 0.402, 0.03), (0.235, 0.398, 0.035)], 2), 0.005, "#2a2a2c", sides=6)
    p.box("plastik", (0.245, 0.398, 0.036), (0.05, 0.010, 0.022), pl, bevel=0.004)
    # Sitz: Schale, Polster mit runder Vorderkante, Naht
    p.box("plastik", (0, 0.430, 0.0), (0.42, 0.018, 0.40), "#1c1c1e", bevel=0.008)
    form = lambda u, v: -0.022 * np.clip(v - 0.45, 0, 1) ** 2 / 0.3 - 0.010 * np.exp(-(u ** 2 / 0.25 + (v + 0.1) ** 2 / 0.3))  # noqa: E731
    polster(p, "stoff", 0.49, 0.48, 0.078, "#2e3034", at=(0, 0.434, 0.005), n=(17, 17), kante=6, ecke=4.5, form=form, naht="#3b3e43")
    # Rückenträger
    q = bogen([(0, 0.400, -0.09), (0, 0.405, -0.20), (0, 0.47, -0.268), (0, 0.62, -0.292), (0, 0.80, -0.300)], 3)
    p.tube("plastik", q, np.interp(np.linspace(0, 1, len(q)), [0, 0.4, 1], [0.030, 0.026, 0.020]), pl, sides=10, flat=0.55)
    # Rahmen: gebogen, mit Lordose; Netz dazwischen
    def lehne(u, v):                                                          # u -1..1, v 0..1 von unten
        z = -0.262 + 0.030 * math.sin(v * 3.0) - 0.075 * v ** 2 + 0.045 * u * u
        return np.array((u * (0.225 - 0.018 * (2 * v - 1) ** 2 - 0.02 * v), 0.56 + 0.56 * v, z))
    m = 7
    ecke = []
    for u, v in [(a, 0) for a in np.linspace(-0.86, 0.86, m)] + [(0.97, 0.03), (1, 0.09)] + [(1, a) for a in np.linspace(0.18, 0.82, m)] + [(1, 0.92), (0.96, 0.98)] + [(a, 1) for a in np.linspace(0.84, -0.84, m)] + [(-0.96, 0.98), (-1, 0.92)] + [(-1, a) for a in np.linspace(0.82, 0.18, m)] + [(-1, 0.09), (-0.97, 0.03)]:
        ecke.append(lehne(u, v))
    p.tube("plastik", ecke + ecke[:1], 0.0125, pl, sides=8, cap=False)
    g, t = gitter(11, 13)
    netz = np.array([lehne((a * 2 - 1) * (0.995 - 0.05 * abs(2 * b - 1) ** 8), b) for a, b in g])
    uv = g * (0.44, 0.56) / 0.085
    n = normals(netz, t)
    for s in (1, -1):
        p.add("geflecht", netz + n * 0.0016 * s, n * s, t, "#3a3d42", uv=uv)
    for v in (0.30,):                                                         # Lendenstütze hinter dem Netz
        q = [lehne(a, v) + (0, 0, -0.020) for a in np.linspace(-0.98, 0.98, 9)]
        p.tube("plastik", q, 0.012, pl, sides=8, flat=2.0)
    p.box("plastik", lehne(0, 0.42) + (0, 0, -0.030), (0.09, 0.12, 0.030), pl, bevel=0.008)
    # Armlehnen
    for s in (-1, 1):
        q = bogen([(s * 0.16, 0.420, -0.02), (s * 0.255, 0.425, -0.02), (s * 0.283, 0.47, -0.02), (s * 0.283, 0.56, -0.018), (s * 0.280, 0.668, -0.012)], 3)
        p.tube("plastik", q, 0.0165, pl, sides=8, flat=1.35)
        polster(p, "gummi", 0.076, 0.255, 0.030, "#27282b", at=(s * 0.277, 0.664, 0.018), n=(7, 11), kante=4, ecke=3.2)
    p.solid((0, 0.475, 0), (0.46, 0.95, 0.46))
    return p


BUILD = [tisch, monitor, partial(monitor, "wz_monitor2", "wz_schirm2"), tastatur, maus, kleinkram, rechner, stuhl]
