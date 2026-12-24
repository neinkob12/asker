"""Schreibtisch mit Rechner und Drehstuhl (Auftrag 67). Tisch: Breite x, der Stuhl steht bei +z, die Wand liegt bei z = -0,34; Platte 0,758."""
import math

import numpy as np
from shapely.geometry import box as rechteck

import shopkit
from home_zimmer_stoff import bogen, gitter, loft, normals, polster
from shopkit import Shop, disc, fit_text, mix, rot, rrect, seed

TOP = 0.758
SCHWARZ, DUNKEL, GRAU = "#1e1e20", "#2b2b2e", "#55575b"
GRUEN = "#38e060"


def cells(s):
    # Bildschirm: helle Seite mit Textzeilen, oben ein blaugrauer Balken, dunkle Spalte (Aufteilung wie bisher), erfundene Oberfläche
    im, d = s.cell("wz_schirm", 640, 360, "#dfe2e6")
    r = seed("schirm")
    d.rectangle((0, 0, 640, 30), fill="#5b6478")
    d.rectangle((524, 0, 640, 360), fill="#39404e")
    for k in range(3):
        d.rounded_rectangle((12 + k * 92, 8, 92 + k * 92, 30), 4, fill="#dfe2e6" if k == 0 else "#727b8e")
        d.rectangle((22 + k * 92, 17, 62 + k * 92, 20), fill="#7c8088" if k == 0 else "#a9afbb")
    for k in range(12):
        y, w = 52 + k * 23, int(r.integers(130, 350))
        x = 250 - w // 2
        while w > 6:
            q = min(int(r.integers(14, 46)), w)
            d.rectangle((x, y, x + q, y + 5), fill="#80848c")
            x, w = x + q + 6, w - q - 6
    for k in range(9):
        y = 22 + k * 36
        d.ellipse((538, y, 554, y + 16), fill="#6d7585")
        d.rectangle((562, y + 2, 562 + int(r.integers(30, 62)), y + 5), fill="#a6acb8")
        d.rectangle((562, y + 10, 562 + int(r.integers(20, 50)), y + 12), fill="#737b8a")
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
    p.wear = 0.33
    p.box("matt", (0, TOP - 0.014, 0), (1.60, 0.028, 0.66), "#2a2827", bevel=0.004, n=2)
    p.lathe("plastik", [(0.032, 0), (0.032, 0.0015), (0.026, 0.0018), (0.024, -0.004), (0, -0.004)], SCHWARZ, seg=20, center=(-0.36, TOP, -0.27))
    for x in (-0.74, 0.74):
        for z in (-0.28, 0.28):
            p.box("blech", (x, 0.372, z), (0.045, 0.716, 0.045), SCHWARZ, bevel=0.004)
            p.lathe("gummi", [(0.019, 0), (0.021, 0.004), (0.021, 0.010), (0.008, 0.012), (0.008, 0.02)], "#101011", seg=12, center=(x, 0, z))
        p.box("blech", (x, 0.7, 0), (0.030, 0.045, 0.52), SCHWARZ, bevel=0.003)
    for z in (-0.28, 0.28):
        p.box("blech", (0, 0.7, z), (1.44, 0.045, 0.030), SCHWARZ, bevel=0.003)
    # Kabelkorb unter der Platte mit Steckdosenleiste
    p.wear = 0.1
    for z in (-0.265, -0.225, -0.185):
        p.rod("eisen", (-0.42, 0.632, z), (0.42, 0.632, z), 0.0022, "#3a3a3d", sides=5)
    for k in range(8):
        x = -0.42 + k * 0.12
        p.tube("eisen", [(x, 0.70, -0.268), (x, 0.634, -0.266), (x, 0.630, -0.225), (x, 0.634, -0.183), (x, 0.660, -0.181)], 0.0018, "#3a3a3d", sides=4)
    p.box("plastik", (0.02, 0.652, -0.225), (0.38, 0.034, 0.052), "#d9d6cc", bevel=0.004)
    for k in range(5):
        x = -0.115 + k * 0.062
        p.lathe("plastik", [(0, 0.001), (0.017, 0.001), (0.019, 0.0045), (0.021, 0.003)], "#bdb9ae", seg=14, center=(x, 0.6665, -0.225))
        if k < 4:
            c = ("#1c1c1e", "#1c1c1e", "#26262a", "#1c1c1e")[k]
            p.lathe("plastik", [(0.0165, 0.0015), (0.0165, 0.020), (0.012, 0.0255), (0, 0.026)], c, seg=14, center=(x, 0.6665, -0.225))
    p.glow = 1.8
    p.box("licht", (0.19, 0.6695, -0.225), (0.012, 0.004, 0.020), "#e2502e", n=0)
    p.glow = 0.0
    # Schreibunterlage aus Stoff mit gekettelter Kante
    p.wear = 0.0
    p.place((0, TOP, 0.055), rot(0, -90))
    p.plate("stoff_fein", rrect(0.95, 0.42, 0.014, (0, 0)), 0.0, 0.0026, "#2c2d31", bevel=0.001)
    p.place()
    # Wanddose, Hauptkabel aus der Leiste
    dose(p, (-0.55, 0.30, -0.34))
    p.box("plastik", (-0.55, 0.30, -0.33), (0.02, 0.02, 0.004), "#d9d6cc", n=0)
    stecker(p, (-0.55, 0.30, -0.3335))
    kabel(p, [(-0.55, 0.272, -0.3195), (-0.55, 0.19, -0.315), (-0.50, 0.10, -0.31), (-0.42, 0.11, -0.300), (-0.38, 0.40, -0.285), (-0.36, 0.60, -0.262), (-0.30, 0.645, -0.235), (-0.169, 0.652, -0.225)], 0.0036)
    # Bildschirmkabel (Strom, Signal) durch die Durchführung in den Korb und zum Rechner
    kabel(p, [(-0.012, 0.955, -0.232), (-0.03, 0.86, -0.262), (-0.20, 0.785, -0.300), (-0.335, 0.772, -0.285), (-0.355, 0.748, -0.268), (-0.34, 0.69, -0.24), (-0.22, 0.695, -0.21), (-0.115, 0.690, -0.225)])
    kabel(p, [(0.012, 0.955, -0.232), (0.02, 0.85, -0.270), (-0.18, 0.778, -0.308), (-0.34, 0.768, -0.292), (-0.368, 0.745, -0.276), (-0.33, 0.655, -0.25), (0.05, 0.645, -0.258), (0.36, 0.64, -0.265), (0.47, 0.50, -0.325), (0.53, 0.40, -0.318), (0.545, 0.36, -0.272)])
    # Rechner: Netzkabel
    kabel(p, [(0.071, 0.690, -0.225), (0.10, 0.705, -0.22), (0.30, 0.665, -0.235), (0.44, 0.50, -0.31), (0.52, 0.22, -0.325), (0.56, 0.11, -0.310), (0.56, 0.095, -0.272)], 0.0034)
    # Tastatur, Maus, Boxen: über die Hinterkante bzw. durch die Durchführung
    kabel(p, [(0.05, TOP + 0.010, 0.098), (0.045, TOP + 0.0055, 0.05), (-0.05, TOP + 0.0055, -0.06), (-0.22, TOP + 0.003, -0.20), (-0.345, TOP + 0.004, -0.255), (-0.358, TOP - 0.02, -0.27), (-0.35, 0.68, -0.262), (-0.30, 0.645, -0.255), (0.10, 0.640, -0.262), (0.40, 0.62, -0.28), (0.50, 0.42, -0.318), (0.575, 0.34, -0.272)], 0.0018)
    kabel(p, [(-0.27, TOP + 0.012, 0.115), (-0.275, TOP + 0.0055, 0.06), (-0.30, TOP + 0.003, -0.16), (-0.36, TOP + 0.004, -0.245), (-0.366, TOP - 0.02, -0.27), (-0.36, 0.66, -0.264)], 0.0014)
    kabel(p, [(-0.62, TOP + 0.05, -0.243), (-0.61, TOP + 0.006, -0.262), (-0.50, TOP + 0.003, -0.285), (-0.375, TOP + 0.004, -0.262), (-0.364, TOP - 0.02, -0.262), (-0.35, 0.65, -0.25)], 0.0018)
    kabel(p, [(0.62, TOP + 0.05, -0.243), (0.60, TOP + 0.006, -0.270), (0.30, TOP + 0.003, -0.290), (-0.10, TOP + 0.003, -0.296), (-0.345, TOP + 0.004, -0.284), (-0.356, TOP - 0.02, -0.272), (-0.34, 0.66, -0.262)], 0.0018)
    # Zettel, flach, damit Glas und Schachtel darauf stehen können
    for c, x, z, a, y in (("wz_zettel", 0.565, 0.155, -4, 0.0004), ("wz_zettel", 0.555, 0.150, 5, 0.0008)):
        p.place((x, TOP + y, z), rot(a, -90))
        p.label(c, (0, 0, 0), (0.148, 0.21), mat="papier")
    p.place()
    p.solid((0, 0.38, 0), (1.6, 0.76, 0.66))
    return p


def monitor():
    """Steht auf der Tischplatte; Ursprung = Mitte des Fußes."""
    p = Shop("wz_monitor", ao=0.10)
    p.wear = 0.15
    p.place((0, 0, 0), rot(0, -90))
    p.plate("blech", rrect(0.27, 0.19, 0.02), 0.0, 0.008, "#2e2f32", bevel=0.002)
    p.place()
    p.tube("blech", bogen([(0, 0.006, -0.055), (0, 0.10, -0.062), (0, 0.28, -0.060), (0, 0.42, -0.058)], 3), [0.026] * 10, "#2e2f32", sides=12, flat=0.45)
    p.lathe("blech", [(0.034, 0), (0.034, 0.004), (0.026, 0.008)], "#38393d", seg=20, center=(0, 0.006, -0.055))
    p.box("plastik", (0, 0.40, -0.046), (0.11, 0.11, 0.026), "#26272a", bevel=0.008)
    y = 0.422
    p.box("plastik", (0, y, -0.012), (0.70, 0.36, 0.042), "#232427", bevel=0.018, n=2)      # Rücken
    p.box("plastik", (0, y, 0.010), (0.82, 0.478, 0.020), "#1b1b1d", bevel=0.005, n=2)
    p.glow = 0.95
    p.label("wz_schirm", (0, y + 0.004, 0.0206), (0.80, 0.452))
    p.glow = 2.0
    p.box("licht", (0.37, y - 0.2335, 0.0202), (0.010, 0.0022, 0.0012), "#bfe6ff", n=0)
    p.glow = 0.0
    for k in range(7):                                                       # Lüftungsschlitze hinten
        p.box("matt", (0, y + 0.10 + k * 0.009, -0.0334), (0.34, 0.0035, 0.001), "#0f0f10", n=0)
    return p


def tastatur():
    """Tastatur und Maus auf der Unterlage: Ursprung = Mitte des Tischs in der Platte (gleiche Maße wie der Tisch)."""
    p = Shop("wz_tastatur", ao=0.03)
    p.wear = 0.1
    y0 = 0.0026
    p.place((0.05, y0, 0.17), rot(0, 3.5))
    p.box("plastik", (0, 0.009, 0), (0.440, 0.016, 0.142), "#1c1c1f", bevel=0.004, n=2)
    p.box("alu", (0, 0.0172, 0), (0.432, 0.0012, 0.134), "#38393d", n=0)
    p.glow = 1.1                                                             # Lichtstreifen rundum
    for k in range(22):
        c = _regenbogen(k / 22, 0.75, 1.0)
        for s in (-1, 1):
            p.box("licht", (-0.209 + k * 0.0199, 0.008, s * 0.0709), (0.0199, 0.003, 0.0012), c, n=0)
    u, z0 = 0.0190, -0.0555
    reihen = [[1] * 13 + [2] + [None, 1, 1], [1.5] + [1] * 12 + [1.5] + [None, 1, 1], [1.75] + [1] * 11 + [2.25] + [None, 1, 1], [1.25] + [1] * 11 + [2.75] + [None, 1, 1], [1.25, 1.25, 1.25, 6.25, 1.25, 1.25, 1.25, 1.25] + [None, 1, 1]]
    ges = 15 + 0.5 + 2
    b = 0.426 / ges
    pos, nrm, col, tri = [], [], [], []

    def taste(x, z, w, h, c):
        a, e, t = w / 2 - 0.0007, 0.0085, 0.0016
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
            pos[q] = (pos[q][0] + x, pos[q][1] + 0.0172, pos[q][2] + z)
            col.append(np.array(c) * (1.0 if q < n0 + 4 else 0.62))
        tri.extend([(n0, n0 + 1, n0 + 2), (n0, n0 + 2, n0 + 3)])
        for k in range(4):
            i, j = k, (k + 1) % 4
            tri.extend([(n0 + i, n0 + j, n0 + 4 + j), (n0 + i, n0 + 4 + j, n0 + 4 + i)])
    for r, reihe in enumerate(reihen):
        x = -0.213
        for w in reihe:
            if w is None:
                x += 0.5 * b
                continue
            taste(x + w * b / 2, z0 + 0.018 + r * u, w * b, 0.0085 - 0.0012 * min(r, 3) + (0.001 if r == 4 else 0), _regenbogen((x + 0.213) / 0.426 * 0.92 + r * 0.025, 0.62, 0.92))
            x += w * b
    x = -0.213
    for k in range(17):                                                      # obere Reihe
        if k in (1, 5, 9, 13):
            x += 0.35 * b
        taste(x + b * 0.46, z0 - 0.0035, b * 0.94, 0.0085, _regenbogen((x + 0.213) / 0.426 * 0.92 - 0.02, 0.62, 0.92))
        x += b * 0.945
    p.glow = 0.30
    p.add("plastik", pos, nrm, tri, np.clip(np.array(col), 0, 1))
    p.glow = 0.0
    for s in (-1, 1):
        p.box("gummi", (s * 0.17, 0.0008, 0.055), (0.03, 0.0020, 0.010), "#111112", n=0)
    # Maus: gewölbt, zwei Tasten, Rad, Lichtring
    p.place((-0.27, y0, 0.17), rot(-6))
    g, t = gitter(13, 17)
    q = np.sin((g * 2 - 1) * math.pi / 2)
    a, v = q[:, 0], q[:, 1]
    w = 0.031 * (1 - 0.10 * np.exp(-(v + 0.1) ** 2 / 0.1))
    k2 = np.maximum(np.abs(a), np.abs(v))
    r2 = np.where(k2 > 1e-6, np.hypot(a, v) / np.maximum(k2, 1e-6), 1)
    x, z = a / r2 ** 0.75 * w, v / r2 ** 0.9 * 0.061
    h = 0.004 + (0.034 - 0.006 * v ** 2 + 0.005 * v) * np.clip((1 - np.abs(a) ** 3.5) * (1 - np.abs(v) ** 3.0), 0, 1) ** 0.5
    h -= 0.0014 * np.exp(-(a / 0.05) ** 2) * (v < -0.05)
    m = np.column_stack([x, h, z])
    nn = normals(m, t)
    p.add("plastik", m, nn * np.sign(nn[:, 1].sum()), t, "#222225")
    p.place((-0.27, y0, 0.17), rot(-6))
    p.lathe("gummi", [(0.0068, -0.0032), (0.0078, -0.002), (0.0078, 0.002), (0.0068, 0.0032)], "#3a3a3e", seg=14, axis="x", center=(0, 0.0315, -0.030))
    ring = np.array([(w1 * math.sin(k), 0.0044, 0.0605 * math.cos(k)) for k, w1 in ((j * math.tau / 24, 0.0308) for j in range(25))])
    p.glow = 1.6
    p.tube("licht", ring * (0.97, 1, 0.99), 0.0014, "#e64fc8", sides=4, cap=False)
    p.glow = 0.0
    p.place()
    return p


def _regenbogen(t, s, v):
    import colorsys
    return colorsys.hsv_to_rgb(t % 1.0, s, v)


def luefter(p, c, r, turn=None, licht=GRUEN, blaetter=9, n=20):
    """Lüfter, schaut nach +z: Rahmenring leuchtet, sieben bis neun geschwungene Blätter, Nabe."""
    old = (np.array(p.at), np.array(p.turn))
    t = np.eye(3) if turn is None else turn
    p.place(old[1] @ np.asarray(c, float) + old[0], old[1] @ t)
    p.lathe("plastik", [(r, 0.018), (r, 0), (r * 1.06, 0), (r * 1.06, 0.018)], "#17181a", seg=n, axis="z")
    p.glow = 2.4
    p.lathe("licht", [(r * 1.055, 0.0183), (r * 0.945, 0.0183), (r * 0.94, 0.013)], licht, seg=n, axis="z")
    p.glow = 0.45
    pos, nrm, tri = [], [], []
    for k in range(blaetter):
        a0 = math.tau * k / blaetter
        b = len(pos)
        for i in range(4):
            q = 0.30 + 0.60 * i / 3
            for j, z in ((0, 0.011), (1, 0.005)):
                a = a0 + 0.20 * i / 3 + j * (0.42 - 0.03 * i)
                pos.append((q * r * math.cos(a), q * r * math.sin(a), z))
                nrm.append((0.3 * math.sin(a), -0.3 * math.cos(a), 1))
        for i in range(3):
            q = b + i * 2
            tri += [(q, q + 1, q + 3), (q, q + 3, q + 2)]
    p.add("plastik", pos, nrm, tri, mix("#2f3a33", licht, 0.35))
    p.glow = 0.0
    p.lathe("plastik", [(r * 0.33, 0.002), (r * 0.33, 0.013), (r * 0.28, 0.015), (0, 0.015)], "#1c1d1f", seg=12, axis="z")
    p.place(*old)


def rechner():
    """Gehäuse 0,21 × 0,46 × 0,44: Front +z mit drei Lüftern, Glas an der Seite -x (zum Zimmer), Anschlüsse hinten."""
    p = Shop("wz_rechner", ao=0.08)
    p.wear = 0.12
    W, H, D, t = 0.21, 0.44, 0.44, 0.004
    c = "#1d1e20"
    for x in (-0.08, 0.08):
        for z in (-0.17, 0.17):
            p.box("gummi", (x, 0.010, z), (0.030, 0.020, 0.045), "#111112", bevel=0.003)
    y = 0.02
    p.box("blech", (0, y + t / 2, 0), (W, t, D), c, bevel=0.001)
    p.box("blech", (0, y + H - t / 2, 0), (W, t, D), c, bevel=0.001)
    p.box("blech", (W / 2 - t / 2, y + H / 2, 0), (t, H - 2 * t, D), c, n=0)
    p.box("blech", (0, y + H / 2, -D / 2 + t / 2), (W - 2 * t, H - 2 * t, t), "#242528", n=0)
    for s in (-1, 1):                                                         # Kantenleisten
        p.box("blech", (s * (W / 2 - 0.006), y + H / 2, D / 2 - 0.006), (0.012, H, 0.012), c, bevel=0.002)
        p.box("blech", (0, y + H / 2 + s * (H / 2 - 0.006), D / 2 - 0.006), (W - 0.024, 0.012, 0.012), c, bevel=0.002)
    p.box("blech", (-W / 2 + 0.006, y + H / 2, -D / 2 + 0.006), (0.012, H, 0.012), c, bevel=0.002)
    # Front: Gitter vor drei Lüftern
    for k in range(3):
        luefter(p, (0, y + 0.082 + k * 0.138, D / 2 - 0.032), 0.060)
        p.box("blech", (0, y + 0.013 + k * 0.138, D / 2 - 0.022), (W - 0.02, 0.012, 0.016), c, n=0)
    p.box("blech", (0, y + 0.427, D / 2 - 0.022), (W - 0.02, 0.012, 0.016), c, n=0)
    for k in range(13):
        x = -0.084 + k * 0.014
        p.box("blech", (x, y + H / 2, D / 2 - 0.0035), (0.0022, H - 0.022, 0.003), "#2a2b2e", n=0)
    # Innen: Platine, Netzteilblende, Grafikkarte, Kühler, Speicher, Kabel
    p.box("matt", (W / 2 - 0.012, y + 0.25, -0.04), (0.004, 0.30, 0.25), "#1f2f2a", n=0)
    p.box("blech", (0.0, y + 0.052, -0.03), (W - 0.016, 0.092, 0.37), "#26272a", bevel=0.002)
    p.box("plastik", (0.02, y + 0.175, -0.045), (0.12, 0.045, 0.27), "#2d2f33", bevel=0.005)
    p.box("alu", (0.02, y + 0.1985, -0.045), (0.118, 0.002, 0.268), "#5a5d61", n=0)
    p.glow = 2.2
    p.box("licht", (-0.0405, y + 0.186, -0.045), (0.0015, 0.004, 0.22), GRUEN, n=0)
    p.glow = 0.0
    for k in range(7):
        p.box("alu", (0.005 + k * 0.010, y + 0.33, -0.06), (0.0022, 0.12, 0.10), "#8f9397", n=0)
    luefter(p, (-0.006, y + 0.33, -0.06), 0.052, turn=rot(-90), n=18, blaetter=7)
    for k in range(4):
        p.box("alu", (0.070, y + 0.33, 0.012 + k * 0.011), (0.050, 0.125, 0.005), "#3a3c40", n=0)
        p.glow = 1.6
        p.box("licht", (0.0435, y + 0.33, 0.012 + k * 0.011), (0.004, 0.125, 0.005), mix(GRUEN, "#7ad7ff", k / 5), n=0)
        p.glow = 0.0
    for k in range(4):
        p.tube("gummi", bogen([(0.05, y + 0.098, 0.105 + k * 0.007), (0.02, y + 0.16, 0.115 + k * 0.007), (0.04, y + 0.26, 0.095 + k * 0.007), (0.088, y + 0.29, 0.075 + k * 0.007)], 3), 0.0028, "#3c4f44", sides=5)
    luefter(p, (0.0, y + 0.33, -D / 2 + 0.024), 0.052, turn=rot(0), n=18)
    # Glas
    p.alpha = 0.20
    p.box("glas", (-W / 2 + 0.0015, y + H / 2, 0), (0.003, H - 0.024, D - 0.024), "#40464a", n=0)
    p.box("matt", (-W / 2 + 0.0035, y + H / 2, -D / 2 + 0.016), (0.002, H - 0.024, 0.008), "#141415", n=0)
    p.box("matt", (-W / 2 + 0.0035, y + H / 2, D / 2 - 0.016), (0.002, H - 0.024, 0.008), "#141415", n=0)
    for yy in (0.030, H - 0.030):
        for z in (-0.195, 0.195):
            p.lathe("chrom", [(0.006, 0), (0.006, 0.003), (0, 0.0035)], "#7d8084", seg=10, axis="x", center=(0, 0, 0)) if False else p.rod("chrom", (-W / 2 - 0.003, y + yy, z), (-W / 2 + 0.004, y + yy, z), 0.006, "#7d8084", sides=10)
    # Rückseite: Netzbuchse, Anschlüsse, Slotbleche mit Kabelsteckern
    p.box("matt", (0, y + 0.075, -D / 2 - 0.001), (0.05, 0.032, 0.004), "#111112", n=0)
    p.box("plastik", (0, y + 0.075, -D / 2 - 0.018), (0.024, 0.018, 0.036), "#1b1b1d", bevel=0.004)
    p.box("matt", (0.065, y + 0.33, -D / 2 - 0.0005), (0.04, 0.15, 0.002), "#5f6266", n=0)
    for k in range(5):
        p.box("matt", (0.065, y + 0.275 + k * 0.026, -D / 2 - 0.0016), (0.014, 0.012, 0.002), "#1a1c22", n=0)
        p.box("blech", (-0.02, y + 0.13 + k * 0.020, -D / 2 - 0.0005), (0.12, 0.014, 0.002), "#4a4c50", n=0)
    p.box("plastik", (-0.015, y + 0.335 - 0.0, -D / 2 - 0.0), (0.001, 0.001, 0.002), "#1b1b1d", n=0)
    p.box("plastik", (-0.015, 0.36, -D / 2 - 0.012), (0.022, 0.012, 0.030), "#1b1b1d", bevel=0.003)
    p.box("plastik", (0.015, 0.34, -D / 2 - 0.012), (0.014, 0.008, 0.030), "#1b1b1d", bevel=0.002)
    p.rod("chrom", (0.07, y + H - 0.001, 0.19), (0.07, y + H + 0.002, 0.19), 0.007, "#8b8e92", sides=12)
    return p


def box_():
    """Aktivbox, 0,11 × 0,20 × 0,12, vorn +z."""
    p = Shop("wz_box", ao=0.05)
    p.wear = 0.15
    p.box("matt", (0, 0.102, 0), (0.11, 0.196, 0.118), "#252527", bevel=0.005, n=2)
    p.box("matt", (0, 0.102, 0.0595), (0.102, 0.186, 0.003), "#1c1c1e", bevel=0.001)
    for x in (-0.04, 0.04):
        for z in (-0.045, 0.045):
            p.lathe("gummi", [(0.008, 0), (0.008, 0.005)], "#111112", seg=8, center=(x, 0, z))
    p.lathe("gummi", [(0.043, 0.0), (0.043, 0.002), (0.040, 0.003), (0.037, 0.0055), (0.034, 0.003), (0.031, 0.0015)], "#26272a", seg=26, axis="z", center=(0, 0.074, 0.0608))
    p.lathe("matt", [(0.031, 0.0015), (0.013, -0.0002)], "#4c4c50", seg=26, axis="z", center=(0, 0.074, 0.0608))
    p.lathe("matt", [(0.013, -0.0002), (0.011, 0.004), (0.006, 0.0066), (0, 0.0072)], "#333336", seg=16, axis="z", center=(0, 0.074, 0.0608))
    p.lathe("alu", [(0.022, 0), (0.022, 0.0015), (0.017, 0.002), (0.012, 0.0008)], "#3a3b3e", seg=20, axis="z", center=(0, 0.152, 0.0608))
    p.lathe("matt", [(0.012, 0.0008), (0.008, 0.0038), (0, 0.0052)], "#55555a", seg=14, axis="z", center=(0, 0.152, 0.0608))
    p.rod("chrom", (0.036, 0.022, 0.060), (0.036, 0.022, 0.068), 0.006, "#8b8e92", sides=12)
    p.box("matt", (0, 0.06, -0.0595), (0.06, 0.05, 0.002), "#101011", n=0)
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


BUILD = [tisch, monitor, tastatur, rechner, box_, stuhl]
