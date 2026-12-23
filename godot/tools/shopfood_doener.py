"""Döner und Grillküche: Drehspieß, Grill, Salattheke, Soßen, Brot, Fritteuse, Arbeitstische, Dunsthaube (Auftrag 64). Aufruf über build_shop_food.py."""
import math

import numpy as np
from shapely.geometry import LineString, Polygon

from shopkit import SHEET, Shop, arc3, disc, fit_text, mix, rot, rrect, seed, srgb  # noqa: F401

STEEL = "#b4b9bd"
STEEL_DARK = "#7e8388"


def cells(s):
    # glühende Keramik: Waben, in der Mitte heller
    im, d = s.cell("glut", 160, 200, "#5a1404")
    for y in range(20):
        for x in range(16):
            cx, cy = x * 10 + (5 if y % 2 else 0), y * 10 + 5
            k = max(0.0, 1.0 - math.hypot((cx - 80) / 95, (cy - 100) / 120))
            c = tuple(int(v * 255) for v in mix("#a82406", "#ffb040", k))
            d.ellipse((cx - 4, cy - 4, cx + 4, cy + 4), fill=c)
    for name, title, sub, bg, fg in (("sosse_knoblauch", "KNOBLAUCH", "Hausgemacht", "#f3efe2", "#33692f"), ("sosse_scharf", "SCHARF", "Vorsicht!", "#c5281c", "#fff3d8"),
                                     ("sosse_kraeuter", "KRÄUTER", "Hausgemacht", "#dfe9c9", "#2c5a2b")):
        im, d = s.cell(name, 200, 110, bg)
        d.rectangle((0, 0, 200, 9), fill=fg)
        d.rectangle((0, 101, 200, 110), fill=fg)
        fit_text(d, (14, 20, 186, 66), title, "condensed", fg)
        fit_text(d, (40, 72, 160, 94), sub, "script", fg)
    im, d = s.cell("folie_karton", 220, 60, "#d8dde0")
    d.rectangle((0, 0, 220, 16), fill="#2f63a8")
    fit_text(d, (10, 20, 150, 52), "ALUFOLIE", "condensed", "#2f63a8")
    fit_text(d, (158, 24, 212, 50), "30 cm", "sans", "#5a646c")
    im, d = s.cell("doener_papier", 160, 160, "#f4efe4")
    for k in range(-4, 8):
        d.line((k * 28, 0, k * 28 + 160, 160), fill="#cf3a2c", width=5)
    d.rounded_rectangle((26, 56, 134, 106), 8, fill="#f4efe4", outline="#cf3a2c", width=3)
    fit_text(d, (32, 60, 128, 88), "Frisch vom Spieß", "brush", "#cf3a2c")
    fit_text(d, (40, 88, 120, 102), "guten Appetit", "script", "#5a4a3a")
    im, d = s.cell("gewuerz", 120, 60, "#7d1f14")
    fit_text(d, (8, 6, 112, 34), "PUL BIBER", "condensed", "#ffe9b8")
    fit_text(d, (8, 36, 112, 54), "scharf", "script", "#ffe9b8")
    im, d = s.cell("handschrift_karte", 170, 110, "#fbf6d8")
    d.rectangle((0, 0, 170, 110), outline="#c9b98a", width=3)
    fit_text(d, (10, 8, 160, 40), "Heute frisch:", "script", "#20407a")
    fit_text(d, (10, 42, 160, 100), "Linsensuppe\n4,50", "brush", "#b3261b")
    im, d = s.cell("trinkgeld", 120, 60, "#ffffff")
    fit_text(d, (6, 6, 114, 54), "Danke!", "brush", "#b3261b")


# --------------------------------------------------------------------------------------------------- Helfer
def heap(p, c, size, base, bits, name, h=0.03, n=(8, 6), count=40, bit=(0.016, 0.004, 0.006), mat="feucht", curl=0.5):
    """Haufen in einer Schale: gewölbte Fläche aus Farbe `base` und `count` kleinen Stücken `bits` darauf. `c` = Mitte der Oberkante der Füllung."""
    rng = seed(p.name + name)
    w, d = size
    nx, nz = n
    pos, col = [], []
    hh = np.zeros((nz + 1, nx + 1))
    for j in range(nz + 1):
        for i in range(nx + 1):
            u, v = i / nx * 2 - 1, j / nz * 2 - 1
            hh[j, i] = h * max(0.0, (1 - u ** 4) * (1 - v ** 4)) * (0.55 + 0.75 * rng.random())
            pos.append((u * w / 2, hh[j, i], v * d / 2))
            col.append(np.array(srgb(base)) * (0.72 + 0.4 * rng.random()))
    pos = np.array(pos)
    tri = []
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            tri += [(a, a + nx + 1, a + nx + 2), (a, a + nx + 2, a + 1)]
    tri = np.array(tri)
    nrm = np.zeros_like(pos)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    for k in range(3):
        np.add.at(nrm, tri[:, k], g)
    p.add(mat, pos + np.asarray(c, float), nrm, tri, np.clip(col, 0, 1))
    # Stücke: gewölbte Streifen aus zwei Vierecken
    for _ in range(count):
        u, v = rng.uniform(-0.86, 0.86), rng.uniform(-0.84, 0.84)
        fx, fz = (u + 1) / 2 * nx, (v + 1) / 2 * nz
        ix, iz = int(fx), int(fz)
        fx, fz = fx - ix, fz - iz
        y = (hh[iz, ix] * (1 - fx) + hh[iz, ix + 1] * fx) * (1 - fz) + (hh[iz + 1, ix] * (1 - fx) + hh[iz + 1, ix + 1] * fx) * fz
        low = min(hh[iz, ix], hh[iz, ix + 1], hh[iz + 1, ix], hh[iz + 1, ix + 1])           # nie über der geteilten Fläche schweben
        y = low + 0.45 * (y - low) - 0.002
        yaw, tilt = rng.uniform(0, 360), rng.uniform(-28, 28)
        t = rot(yaw, tilt)
        L, up, B = bit[0] * rng.uniform(0.7, 1.3), bit[1], bit[2]
        k = curl * L
        q = np.array([(-L / 2, 0, -B / 2), (-L / 2, 0, B / 2), (0, k * 0.5, -B / 2), (0, k * 0.5, B / 2), (L / 2, 0, -B / 2), (L / 2, 0, B / 2)], float)
        nn = np.array([(-0.5, 1, 0), (-0.5, 1, 0), (0, 1, 0), (0, 1, 0), (0.5, 1, 0), (0.5, 1, 0)], float)
        q += (0, up * 0.3, 0)
        cc = bits[int(rng.integers(len(bits)))]
        p.add(mat, q @ t.T + np.asarray(c, float) + (u * w / 2, y, v * d / 2), nn @ t.T, [(0, 1, 3), (0, 3, 2), (2, 3, 5), (2, 5, 4)], np.clip(np.array(srgb(cc)) * rng.uniform(0.8, 1.15), 0, 1))


def pan(p, c, size, depth=0.09, color=STEEL, outer_side=False):
    """GN-Schale: Rand und Innenwände, Boden offen (darin liegt etwas)."""
    w, d = size
    x, y, z = c
    r = 0.012
    outer, inner = rrect(w, d, 0.014), rrect(w - 2 * r, d - 2 * r, 0.012)
    p2 = (p.at.copy(), p.turn.copy())
    p.place(p.turn @ np.array(c, float) + p.at, p.turn @ rot(0, -90))
    p.plate("stahl", outer.difference(inner), -0.004, 0.0, color)
    ring = np.array(inner.exterior.coords)[:-1]
    m = len(ring)
    pos, nrm, tri = [], [], []
    for i, (a, b) in enumerate(ring):
        nn = -np.array([a, b, 0]) / max(math.hypot(a, b), 1e-6)
        pos += [(a, b, 0), (a * 0.94, b * 0.94, -depth)]
        nrm += [nn, nn]
        j = (i + 1) % m
        tri += [(2 * i, 2 * j, 2 * j + 1), (2 * i, 2 * j + 1, 2 * i + 1)]
    p.add("stahl", pos, nrm, tri, mix(color, "#000000", 0.25))
    if outer_side:
        p.add("stahl", np.array(pos) * (1.02, 1.02, 1), -np.array(nrm), tri, color)
    p.place(*p2)


# --------------------------------------------------------------------------------------------------- Drehspieß
def doener_fleisch():
    """Der Fleischkegel, dreht sich um die eigene Achse (`spin`). Steht auf der Tellerscheibe, 0,66 hoch, vorn schon abgeschnitten."""
    p = Shop("doener_fleisch", ground=False, ao=0.05)
    rng = seed("spiess")
    layers, seg = 17, 30
    H0, H1 = 0.03, 0.60
    prof = lambda t: 0.095 + 0.105 * math.sin(min(t, 0.86) / 0.86 * math.pi * 0.5) ** 0.9 - 0.05 * max(0.0, t - 0.86) / 0.14
    ang = np.linspace(0, 2 * math.pi, seg + 1)
    pos, col, rows = [], [], []
    cutsy = np.cumsum(np.concatenate([[0], rng.uniform(0.6, 1.5, layers)]))
    cutsy /= cutsy[-1]
    for k in range(layers):
        t0, t1 = cutsy[k], cutsy[k + 1]
        ph = rng.uniform(0, 6.28, 4)
        lobes = 1 + 0.035 * np.sin(2 * ang + ph[0]) + 0.028 * np.sin(3 * ang + ph[1]) + 0.022 * np.sin(5 * ang + ph[2])
        push = rng.uniform(-0.006, 0.007)
        for frac, shrink, tone in ((0.0, 0.009, 0), (0.18, 0.001, 1), (0.55, -0.002, 2), (0.88, 0.002, 1)):
            t = t0 + (t1 - t0) * frac
            r = (prof(t) + push) * lobes - shrink
            jag = rng.normal(0, 0.0022, seg)
            r[:-1] += jag
            r[-1] = r[0]
            cut = 0.86 * prof(t) + 0.0025 * math.sin(k * 2.1) - (0.002 if tone == 0 else 0.0)                       # abgeschnittene Seite: ebener Schnitt
            for i, a in enumerate(ang):
                rr, fresh = r[i], 0.0
                for mid in (0.5, 1.5, 2.6, 4.2):
                    da = (a - mid + math.pi) % (2 * math.pi) - math.pi
                    if abs(da) < 0.62:
                        flat = (cut if mid < 2 else cut * 1.04) / math.cos(da)
                        if flat < rr + shrink + 0.004:
                            rr, fresh = flat, 1.0
                pos.append((rr * math.sin(a), H0 + (H1 - H0) * t, rr * math.cos(a)))
                noise = rng.random()
                if fresh:
                    c = mix("#a9663c", "#d29a68", noise) if tone else mix("#8a4c2a", "#a9663c", noise)
                else:
                    c = (mix("#2d150b", "#4d2614", noise), mix("#6d3619", "#9a5427", noise), mix("#8a4520", "#c27a3c", noise))[tone]
                    if rng.random() < 0.10:
                        c = mix(c, "#1c0c06", 0.6)
                col.append(c)
            rows.append(len(rows))
    col = np.array(col)
    n = seg + 1
    col = col.reshape(len(rows), n, 3)
    col[:, -1] = col[:, 0]
    col = col.reshape(-1, 3)
    pos = np.array(pos)
    tri = [q for a in range(len(rows) - 1) for i in range(seg) for q in (((a * n + i), (a * n + i + 1), ((a + 1) * n + i + 1)), ((a * n + i), ((a + 1) * n + i + 1), ((a + 1) * n + i)))]
    tri = np.array(tri)
    nrm = np.zeros_like(pos)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    for k in range(3):
        np.add.at(nrm, tri[:, k], g)
    nrm = nrm.reshape(len(rows), n, 3)
    nrm[:, 0] = nrm[:, -1] = nrm[:, 0] + nrm[:, -1]
    nrm = nrm.reshape(-1, 3)
    p.fett = 1.0
    p.add("feucht", pos, nrm, tri, col)
    # Fettdeckel, Tomate und Paprika obenauf
    p.lathe("feucht", [(prof(0.98) - 0.006, H1 - 0.006), (prof(0.98) * 0.8, H1 + 0.012), (0.03, H1 + 0.018), (0, H1 + 0.018)], "#d9b98c", seg=22)
    p.blob("feucht", (0.0, H1 + 0.045, 0.0), (0.042, 0.034, 0.042), "#c4281a", seg=12, rings=7)
    p.blob("feucht", (0.0, H1 + 0.092, 0.0), (0.03, 0.026, 0.03), "#4f8a2e", rough=0.15, seg=10, rings=6)
    p.rod("chrom", (0, -0.03, 0), (0, H1 + 0.2, 0), 0.008, "#c9cdd0", sides=10)
    p.lathe("stahl", [(0, 0.0), (0.125, 0.0), (0.13, 0.006), (0.125, 0.012), (0.02, 0.016), (0, 0.016)], STEEL, seg=28)
    return p


def doener_grill():
    """Gasgrill mit vier glühenden Brennern, Fettwanne, Knebeln und Galgen. `spiess` = Fuß des Fleischkegels. 0,62 breit, 1,02 hoch; Vorderseite +z."""
    p = Shop("doener_grill", split=0.2, ao=0.18)
    p.wear, p.fett = 0.67, 1.0
    # Wanne
    p.box("stahl", (0, 0.045, 0.02), (0.62, 0.05, 0.54), STEEL, bevel=0.012, n=2)
    p.box("stahl", (0, 0.066, 0.28), (0.60, 0.022, 0.016), "#cfd3d6", bevel=0.005)
    for x in (-0.302, 0.302):
        p.box("stahl", (x, 0.08, 0.03), (0.012, 0.05, 0.50), "#cfd3d6", bevel=0.004)
    p.box("feucht", (0, 0.072, 0.04), (0.56, 0.004, 0.42), "#3a1d0c", n=0)            # Fett in der Wanne
    for x in (-0.25, 0.25):
        for z in (-0.2, 0.24):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.022)], "#141414", seg=10, center=(x, 0, z))
    # Turm hinten mit Brennern
    p.box("stahl", (0, 0.50, -0.225), (0.36, 0.84, 0.06), STEEL_DARK, bevel=0.008, n=2)
    for k in range(4):
        y = 0.185 + k * 0.19
        p.box("eisen", (0, y, -0.193), (0.29, 0.178, 0.022), "#2b2522", bevel=0.006)
        p.glow = 2.6
        p.label("glut", (0, y, -0.1805), (0.258, 0.15))
        p.glow = 0.0
        for j in range(7):                                                             # Schutzgitter
            p.rod("eisen", (-0.135 + j * 0.045, y - 0.082, -0.180), (-0.135 + j * 0.045, y + 0.082, -0.180), 0.0022, "#4a3a30", sides=5, cap=False)
        for j in (-0.05, 0.05):
            p.rod("eisen", (-0.145, y + j, -0.180), (0.145, y + j, -0.180), 0.0022, "#4a3a30", sides=5, cap=False)
    # Seitenflügel, nach vorn geöffnet
    for s in (-1, 1):
        p.place((s * 0.18, 0, -0.2), rot(s * -38))
        p.box("stahl", (s * 0.075, 0.50, 0.0), (0.15, 0.80, 0.008), "#a7a49c", bevel=0.003)
        p.place()
    # Galgen mit Motor
    p.box("stahl", (0, 0.942, -0.10), (0.07, 0.06, 0.31), STEEL, bevel=0.008)
    p.box("lack", (0, 1.0, 0.03), (0.13, 0.09, 0.13), "#3b3f44", bevel=0.012, n=2)
    p.lathe("chrom", [(0.02, 0.93), (0.02, 0.96)], "#c9cdd0", seg=12, center=(0, 0, 0.03))
    # Knebel und Zündung vorn an der Wanne
    for k in range(4):
        x = -0.18 + k * 0.12
        p.lathe("plastik", [(0.021, 0), (0.021, 0.012), (0.015, 0.018), (0.015, 0.028), (0, 0.03)], "#1a1b1d", seg=14, axis="z", center=(x, 0.042, 0.288))
        p.box("lack", (x, 0.05, 0.3185), (0.003, 0.014, 0.001), "#f2f2f2", n=0)
    # Gasschlauch
    p.tube("gummi", [(0.2, 0.05, -0.24), (0.27, 0.05, -0.3), (0.31, 0.02, -0.33), (0.34, 0.008, -0.33), (0.42, 0.008, -0.33)], 0.008, "#c8571f", sides=8)
    p.marks["spiess"] = (0, 0.105, 0.03)
    p.marks["licht"] = (0, 0.5, 0.0)
    p.solid((0, 0.5, 0), (0.62, 1.0, 0.56))
    return p


def doener_messer():
    p = Shop("doener_messer", ao=0.02)
    blade = Polygon([(0, 0), (0.36, 0.004), (0.40, 0.022), (0.37, 0.034), (0, 0.034)])
    p.place((-0.13, 0.004, 0), rot(0, -90))
    p.plate("stahl", blade, 0, 0.0025, "#cfd3d6")
    p.place((0, 0, 0), None)
    p.box("plastik", (-0.2, 0.011, -0.017), (0.14, 0.02, 0.032), "#1b1c1e", bevel=0.008, n=2)
    return p


def fleischschale():
    """Flache Schale unter dem Spieß mit abgeschnittenem Fleisch, dazu die Schaufel."""
    p = Shop("fleischschale", ao=0.06)
    p.fett = 0.67
    p.box("stahl", (0, 0.006, 0), (0.32, 0.006, 0.225), STEEL_DARK, bevel=0.002, n=1)
    pan(p, (0, 0.05, 0), (0.35, 0.25), 0.045, outer_side=True)
    heap(p, (0, 0.03, 0), (0.32, 0.222), "#7a4322", ["#9a5a30", "#b97a48", "#6b3519", "#c48a58", "#4d2614"], "fleisch", h=0.035, count=70, bit=(0.045, 0.004, 0.014), curl=0.22)
    p.place((0.08, 0.062, 0.02), rot(25, 14))
    p.box("stahl", (0.02, 0, 0), (0.13, 0.002, 0.09), "#c9cdd0", n=0)
    p.rod("plastik", (0.08, 0.004, 0), (0.22, 0.03, 0), 0.010, "#1b1c1e")
    p.place()
    return p


# --------------------------------------------------------------------------------------------------- Salattheke
FILL = [
    ("Eisberg", "#8fbb55", ["#b9d97f", "#dceab0", "#7fae45", "#a6cf66"], (0.045, 0.005, 0.012), 46),
    ("Tomate", "#b5281a", ["#d63a24", "#e2583a", "#c22e1e", "#e98a62"], (0.026, 0.004, 0.02), 34),
    ("Gurke", "#7da552", ["#c9dca0", "#dbe8bd", "#5d8a3a", "#b8d088"], (0.026, 0.004, 0.024), 34),
    ("Rotkohl", "#4d1c44", ["#7c2f6c", "#9a4a8a", "#5e2352", "#b06aa2"], (0.05, 0.005, 0.006), 60),
    ("Weißkohl", "#cfd3a4", ["#eceed2", "#dfe4bb", "#f6f6e6"], (0.05, 0.005, 0.006), 60),
    ("Zwiebel", "#d9cfd6", ["#f2eaf0", "#b98aae", "#e6d6e2"], (0.034, 0.007, 0.005), 48),
    ("Käse", "#e9e4d0", ["#fbf8ec", "#f1ecd9"], (0.016, 0.007, 0.016), 34),
    ("Peperoni", "#7d9a34", ["#a9c04a", "#8fae3a", "#c3d068"], (0.05, 0.006, 0.012), 26),
    ("Mais", "#d9a828", ["#f2c848", "#e8b534"], (0.010, 0.005, 0.009), 60),
    ("Karotte", "#c8641c", ["#e88436", "#f09a4c"], (0.04, 0.005, 0.006), 50),
]


def salattheke():
    """Gekühlte Salatauslage, 1,4 m, Kundenseite +z: Unterbau, zehn Schalen, gebogene Scheibe mit Lichtleiste. Bedienung von −z. Glas bis 1,30 m."""
    p = Shop("salattheke", split=0.26, ao=0.22)
    p.wear = 0.67
    W = 1.4
    p.box("stahl", (0, 0.05, -0.04), (W, 0.10, 0.52), "#2a2c2f", n=0)
    p.tint = True
    p.glow = 0.045                                            # große glatte Front: ohne gerechnete Verdeckung, sonst Zacken
    p.box("blech", (0, 0.42, 0.30), (W - 0.006, 0.60, 0.022), "#ffffff", bevel=0.005)
    p.tint = False
    p.glow = 0.0
    p.box("stahl", (0, 0.42, -0.02), (W, 0.62, 0.62), STEEL_DARK, n=0)
    p.fett = 0.33
    p.box("stahl", (0, 0.745, 0.303), (W, 0.045, 0.03), "#d2d6d9", bevel=0.008, n=2)
    p.box("stahl", (0, 0.125, 0.312), (W, 0.03, 0.012), "#9aa0a5", bevel=0.004)
    # Lüftungsschlitze
    for k in range(9):
        p.box("matt", (0.38 + k * 0.022, 0.21, 0.3118), (0.010, 0.085, 0.002), "#0c0d0e", n=0)
    # Seitenwangen
    for s in (-1, 1):
        side = Polygon([(-0.335, 0.74), (0.315, 0.74), (0.315, 0.80), (-0.335, 0.99)])
        p.place((s * (W / 2 - 0.006), 0, 0), rot(-90))
        p.plate("stahl", side, -0.006, 0.006, STEEL)
        p.place()
    # Wanne schräg, zwei Reihen zu fünf Schalen
    tilt = 15.5
    p.place((0, 0.875, -0.01), rot(0, tilt))
    p.box("stahl", (0, -0.028, 0), (W - 0.02, 0.012, 0.63), "#6d7277", n=0)
    pw, pd = 0.268, 0.292
    for r in range(2):
        for k in range(5):
            i = r * 5 + k
            name, base, bits, bit, cnt = FILL[(i * 3 + r) % 10]
            c = (-(W / 2) + 0.03 + pw * (k + 0.5), 0.0, -0.152 + r * 0.304)
            pan(p, c, (pw - 0.008, pd), 0.07)
            heap(p, (c[0], -0.006 - 0.009 * ((i * 7) % 3), c[2]), (pw - 0.03, pd - 0.024), base, bits, name, h=0.034, count=int(cnt * 1.5), bit=bit)
            if i in (0, 3, 4, 7, 9):                                               # Zangen und Löffel
                x = c[0] + 0.03 * ((i % 3) - 1)
                for o in (-0.006, 0.006):
                    p.tube("chrom", [(x + o, 0.012, c[2] + 0.05), (x + o * 2.2, 0.035, c[2] - 0.03), (x + o * 0.6, 0.045, c[2] - 0.13)], 0.0035, "#c9cdd0", sides=5)
    p.place()
    # Scheibe: steigt vorn schräg auf und biegt oben nach hinten
    y0, z0 = 0.765, 0.305
    prof = [(z0, y0), (z0 + 0.012, y0 + 0.16), (z0 - 0.006, y0 + 0.33), (z0 - 0.05, y0 + 0.45), (z0 - 0.12, y0 + 0.515), (z0 - 0.22, y0 + 0.53)]
    pos, nrm, tri = [], [], []
    for i, (z, y) in enumerate(prof):
        a, b = np.array(prof[max(i - 1, 0)]), np.array(prof[min(i + 1, len(prof) - 1)])
        t = b - a
        n = np.array([0, -t[0], t[1]])
        for x in (-W / 2 + 0.014, W / 2 - 0.014):
            pos.append((x, y, z))
            nrm.append(n)
        if i:
            k = 2 * i
            tri += [(k - 2, k - 1, k + 1), (k - 2, k + 1, k)]
    p.alpha = 0.10
    p.add("glas", pos, nrm, tri, "#cfe4e0")
    p.add("glas", pos, -np.array(nrm), tri, "#cfe4e0")
    for s in (-1, 0, 1):                                                              # Träger
        x = s * (W / 2 - 0.012)
        p.tube("chrom", [(x, y, z - 0.004) for z, y in prof], 0.007, "#c9cdd0", sides=7)
        p.tube("chrom", [(x, y0 + 0.53, z0 - 0.22), (x, y0 + 0.50, z0 - 0.36), (x, 0.96, -0.32)], 0.008, "#c9cdd0", sides=7)
    # Glasablage mit Lichtleiste
    p.box("glas", (0, y0 + 0.538, z0 - 0.29), (W, 0.008, 0.26), "#cfe4e0", n=0)
    p.box("alu", (0, y0 + 0.522, z0 - 0.2), (W - 0.03, 0.018, 0.03), "#b4b9bd", bevel=0.004)
    p.glow = 3.2
    p.box("licht", (0, y0 + 0.511, z0 - 0.2), (W - 0.06, 0.006, 0.018), "#fff4dc", n=0)
    p.glow = 0.0
    p.marks["ablage"] = (0, y0 + 0.542, z0 - 0.29)
    p.solid((0, 0.52, 0), (W, 1.04, 0.66))
    return p


def sossen():
    """Drei Quetschflaschen im Ständer."""
    p = Shop("sossen", ao=0.05)
    p.fett = 0.67
    p.box("stahl", (0, 0.03, 0), (0.29, 0.06, 0.095), STEEL, bevel=0.004)
    for k, (cell, col) in enumerate((("sosse_knoblauch", "#f4f0e2"), ("sosse_scharf", "#c9301f"), ("sosse_kraeuter", "#dfe6c6"))):
        c = (-0.093 + k * 0.093, 0.02, 0.0)
        p.lathe("plastik", [(0.036, 0), (0.038, 0.01), (0.038, 0.15), (0.034, 0.168), (0.02, 0.178)], col, seg=18, center=c)
        p.lathe("plastik", [(0.022, 0.176), (0.022, 0.19), (0.013, 0.2), (0.004, 0.242), (0.003, 0.242)], col if k != 1 else "#b52a1b", seg=12, center=c)
        p.wrap(cell, 0.0386, 0.055, 0.115, arc=(-75, 75), seg=8, center=c)
    return p


def fladenbrot():
    """Rundes Fladenbrot mit Rautenmuster und Sesam."""
    p = Shop("fladenbrot", ao=0.03)
    _fladen(p, (0, 0, 0), 0.15, 0)
    return p


def _fladen(p, c, r, k):
    rng = seed("fladen%d" % k)
    seg, rings = 26, 6
    pos, col, tri = [], [], []
    for j in range(rings + 2):
        q = min(j / rings, 1.0) if j <= rings else 0.94
        for i in range(seg):
            a = 2 * math.pi * i / seg
            rr = r * q * (1 + 0.02 * math.sin(3 * a + k))
            x, z = rr * math.sin(a), rr * math.cos(a)
            dent = 0.004 * (math.cos(x * 95) * math.cos(z * 95)) if q < 0.85 else 0.0
            y = 0.028 * (1 - q ** 5) + dent * (q < 0.9) + 0.004
            pos.append((x, y if j < rings else (0.012 if j == rings else 0.0), z))
            col.append(mix("#c98a43", "#f0cd8c", 0.5 + dent * 110) if q < 0.95 else srgb("#d8a45c"))
    for j in range(rings + 1):
        for i in range(seg):
            a, b = j * seg + i, j * seg + (i + 1) % seg
            tri += [(a, a + seg, b + seg), (a, b + seg, b)]
    pos, tri = np.array(pos), np.array(tri)
    nrm = np.zeros_like(pos)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    for q in range(3):
        np.add.at(nrm, tri[:, q], g)
    nrm[:seg] = (0, 1, 0)
    p.add("essen", pos + np.asarray(c, float), nrm, tri, np.array(col))
    for _ in range(22):
        a, q = rng.uniform(0, 6.28), rng.uniform(0.1, 0.8) * r
        p.rbox("essen", (c[0] + q * math.sin(a), c[1] + 0.0312 - 0.028 * (q / r) ** 5, c[2] + q * math.cos(a)), (0.005, 0.002, 0.003), "#f6e7c4", n=0, turn=rot(rng.uniform(0, 180)))


def fladen_stapel():
    p = Shop("fladen_stapel", ao=0.06)
    rng = seed("stapel")
    for k in range(6):
        _fladen(p, (rng.uniform(-0.012, 0.012), k * 0.0212, rng.uniform(-0.012, 0.012)), 0.148 + 0.004 * (k % 2), k)
    return p


def doener_fertig():
    """Ein Döner im Papier, steht schräg angelehnt oder liegt: gefülltes Viertel, Öffnung nach oben."""
    p = Shop("doener_fertig", ao=0.04)
    rng = seed("fertig")
    out = Polygon([(-0.082, 0.085), (0.082, 0.085), (0.048, 0.016), (-0.048, 0.016)]).buffer(0.008, quad_segs=2)
    p.plate("essen", out, -0.034, -0.012, "#d9a55e", bevel=0.006)
    p.plate("essen", out, 0.012, 0.034, "#d9a55e", bevel=0.006)
    low = Polygon([(-0.076, 0.055), (0.076, 0.055), (0.046, 0.012), (-0.046, 0.012)]).buffer(0.012, quad_segs=2)
    p.plate("papier", low, -0.04, 0.04, "#efe9dc", bevel=0.008)
    p.label("doener_papier", (0, 0.034, 0.0405), (0.075, 0.05))
    cols = ["#8fbb55", "#b97a48", "#d63a24", "#eceed2", "#7c2f6c", "#9a5a30", "#c9dca0"]
    for k in range(34):
        x, z = rng.uniform(-0.072, 0.072), rng.uniform(-0.012, 0.012)
        p.rbox("feucht", (x, 0.09 + rng.uniform(-0.006, 0.014), z), (0.03 * rng.uniform(0.6, 1.2), 0.006, 0.016), cols[int(rng.integers(len(cols)))], n=0,
               turn=rot(rng.uniform(0, 180), rng.uniform(-40, 40), rng.uniform(-40, 40)))
    p.box("feucht", (0.012, 0.104, 0.002), (0.05, 0.005, 0.016), "#f6f2e6", bevel=0.002)
    return p


def kontaktgrill():
    """Doppelplatte zum Anrösten des Brots, halb offen, mit Federgriff."""
    p = Shop("kontaktgrill", ao=0.1)
    p.wear, p.fett = 0.67, 1.0
    p.box("stahl", (0, 0.07, 0), (0.42, 0.10, 0.36), STEEL_DARK, bevel=0.012, n=2)
    p.box("eisen", (0, 0.124, -0.01), (0.37, 0.012, 0.28), "#1d1c1b", bevel=0.003)
    for x in (-0.17, 0.17):
        for z in (-0.14, 0.14):
            p.lathe("gummi", [(0.018, 0), (0.018, 0.022)], "#111111", seg=8, center=(x, 0, z))
    for x in (-0.196, 0.196):                                             # Scharnierböcke
        p.box("stahl", (x, 0.145, -0.145), (0.02, 0.11, 0.06), STEEL_DARK, bevel=0.004)
    p.rod("chrom", (-0.2, 0.165, -0.14), (0.2, 0.165, -0.14), 0.007, "#c9cdd0")
    p.place((0, 0.135, -0.15), rot(0, -24))
    p.box("stahl", (0, 0.045, 0.15), (0.38, 0.05, 0.29), STEEL, bevel=0.012, n=2)
    p.box("eisen", (0, 0.016, 0.15), (0.36, 0.012, 0.27), "#1d1c1b", bevel=0.003)
    for x in (-0.13, 0.13):
        p.rod("chrom", (x, 0.05, 0.29), (x, 0.075, 0.345), 0.006, "#c9cdd0")
    p.rod("plastik", (-0.15, 0.078, 0.35), (0.15, 0.078, 0.35), 0.014, "#1a1a1b", sides=10)
    p.place()
    p.lathe("plastik", [(0.02, 0), (0.02, 0.014), (0, 0.016)], "#1a1b1d", seg=12, axis="z", center=(-0.11, 0.07, 0.18))
    p.glow = 2.5
    p.lathe("licht", [(0.006, 0), (0, 0.004)], "#ff5a2a", seg=8, axis="z", center=(0.12, 0.08, 0.18))
    p.glow = 0.0
    p.glow = 0.0
    return p


def folie_spender():
    p = Shop("folie_spender", ao=0.05)
    p.box("karton", (0, 0.035, 0), (0.33, 0.07, 0.07), "#d8dde0", bevel=0.003)
    p.label("folie_karton", (0, 0.036, 0.0355), (0.32, 0.062))
    p.sheet("stahl", Polygon([(-0.145, 0), (0.145, 0), (0.12, 0.05), (0.03, 0.062), (-0.1, 0.045)]), 0.0, "#d9dde0")
    p.parts["fest"].pop()                                        # Blatt neu, schräg herausgezogen
    p.place((0, 0.066, 0.036), rot(0, -70))
    sh = Polygon([(-0.145, 0), (0.145, 0), (0.13, 0.05), (0.03, 0.066), (-0.1, 0.05)])
    p.sheet("stahl", sh, 0.0, "#dfe3e6")
    p.sheet("stahl", sh, 0.0, "#c3c8cc", back=True)
    p.place()
    return p


def gewuerze():
    """Drei Streuer und ein Löffelglas."""
    p = Shop("gewuerze", ao=0.05)
    for k, c in enumerate(("#a5301c", "#d9b98c", "#3f4a22")):
        x = -0.08 + k * 0.08
        p.alpha = 0.28
        p.lathe("glas", [(0, 0.001), (0.026, 0.001), (0.027, 0.085)], "#dfe9e6", seg=14, center=(x, 0, 0))
        p.lathe("essen", [(0.0258, 0.002), (0.0262, 0.05 + 0.012 * k), (0, 0.056 + 0.012 * k)], c, seg=12, center=(x, 0, 0))
        p.lathe("chrom", [(0.0265, 0.083), (0.029, 0.082), (0.029, 0.1), (0.02, 0.112), (0, 0.115)], "#c5c9cc", seg=14, center=(x, 0, 0))
    p.wrap("gewuerz", 0.0275, 0.024, 0.052, arc=(-60, 60), seg=6, center=(-0.08, 0, 0))
    return p


def trinkgeldglas():
    p = Shop("trinkgeldglas", ao=0.05)
    p.alpha = 0.2
    p.lathe("glas", [(0.045, 0.0), (0.05, 0.02), (0.05, 0.12), (0.042, 0.135), (0.044, 0.15)], "#dfe9e6", seg=18)
    rng = seed("glas")
    for k in range(16):
        r, a = rng.uniform(0, 0.034), rng.uniform(0, 6.28)
        p.place((r * math.sin(a), 0.006 + k * 0.0024, r * math.cos(a)), rot(0, rng.uniform(-35, 35), rng.uniform(-30, 30)))
        p.lathe("messing", [(0.011, 0), (0.011, 0.002), (0, 0.002)], ("#c9a24a", "#b87a4a", "#c5c9cc")[k % 3], seg=9)
    p.place()
    p.label("trinkgeld", (0, 0.07, 0.0515), (0.06, 0.03))
    return p


# --------------------------------------------------------------------------------------------------- Küche
def arbeitstisch():
    """Edelstahltisch 1 m, 0,9 hoch, 0,6 tief, mit Zwischenboden und Aufkantung hinten (−z)."""
    p = Shop("arbeitstisch", split=0.3, ao=0.25)
    p.wear, p.fett = 0.67, 0.67
    p.box("stahl", (0, 0.885, 0), (1.0, 0.035, 0.62), "#c3c8cc", bevel=0.006)
    p.box("stahl", (0, 0.94, -0.302), (1.0, 0.09, 0.014), "#c3c8cc", bevel=0.004)
    p.box("stahl", (0, 0.24, -0.01), (0.96, 0.022, 0.54), STEEL_DARK, bevel=0.004)
    for x in (-0.47, 0.47):
        for z in (-0.27, 0.27):
            p.box("stahl", (x, 0.45, z), (0.036, 0.84, 0.036), STEEL, bevel=0.004)
            p.lathe("gummi", [(0.018, 0), (0.024, 0.008), (0.018, 0.035)], "#1a1a1a", seg=8, center=(x, 0, z))
    p.solid((0, 0.45, 0), (1.0, 0.9, 0.62))
    return p


def unterschrank():
    """Kühlunterschrank 1 m mit zwei Türen, gleiche Höhe wie der Arbeitstisch."""
    p = Shop("unterschrank", split=0.3, ao=0.2)
    p.wear, p.fett = 0.67, 0.67
    p.box("stahl", (0, 0.885, 0), (1.0, 0.035, 0.62), "#c3c8cc", bevel=0.006)
    p.box("stahl", (0, 0.94, -0.302), (1.0, 0.09, 0.014), "#c3c8cc", bevel=0.004)
    p.box("stahl", (0, 0.47, -0.02), (0.995, 0.80, 0.56), "#6d7277", n=0)
    p.box("matt", (0, 0.035, -0.04), (0.98, 0.07, 0.5), "#17181a", n=0)
    for x in (-0.249, 0.249):
        p.box("stahl", (x, 0.46, 0.272), (0.485, 0.74, 0.03), "#b9bec2", bevel=0.008, n=2)
        p.box("stahl", (x, 0.80, 0.296), (0.30, 0.018, 0.026), "#d9dcdf", bevel=0.006)
    p.solid((0, 0.45, 0), (1.0, 0.9, 0.62))
    return p


def dunsthaube():
    """Haube 1,4 m, hängt an der Wand (Ursprung: Unterkante hinten an der Wand), mit Filtern und Lampe. Vorn +z."""
    p = Shop("dunsthaube", ground=False, ao=0.0)
    p.wear, p.fett = 0.67, 1.0
    W = 1.4
    side = Polygon([(0, 0), (0.78, 0), (0.78, 0.13), (0.34, 0.42), (0, 0.42)])
    p.place((0, 0, 0), rot(-90))
    p.plate("stahl", side.difference(side.buffer(-0.012)), -W / 2 + 0.01, W / 2 - 0.01, "#a9aeb3")
    for s in (-1, 1):
        p.plate("stahl", side, s * W / 2 - 0.006, s * W / 2 + 0.006, "#b9bec2")
    p.place()
    p.box("stahl", (0, 0.066, 0.783), (W + 0.01, 0.13, 0.014), "#cfd3d6", bevel=0.005)
    p.box("matt", (0, 0.10, 0.385), (W - 0.004, 0.012, 0.77), "#1b1a19", n=0)
    for k in range(3):                                                    # Fettfilter
        x = -0.45 + k * 0.45
        p.box("alu", (x, 0.085, 0.36), (0.42, 0.02, 0.40), "#8d8a82", bevel=0.003)
        for j in range(6):
            p.box("matt", (x, 0.0735, 0.20 + j * 0.064), (0.38, 0.003, 0.022), "#24201c", n=0)
    p.glow = 3.4
    p.box("licht", (0, 0.089, 0.68), (0.9, 0.012, 0.05), "#fff0d0", n=0)
    p.glow = 0.0
    p.lathe("alu", [(0.13, 0.42), (0.13, 1.2)], "#a9aeb3", seg=18, center=(0, 0, 0.2))
    for y in (0.6, 0.78, 0.96):
        p.lathe("alu", [(0.13, y), (0.136, y + 0.006), (0.13, y + 0.012)], "#a9aeb3", seg=18, center=(0, 0, 0.2))
    p.marks["licht"] = (0, 0.0, 0.62)
    return p


def fritteuse():
    """Doppelfritteuse 0,6 × 0,6, zwei Körbe, einer voll Pommes. Höhe 0,9 plus Rückwand. Bedienung +z."""
    p = Shop("fritteuse", split=0.3, ao=0.14)
    p.wear, p.fett = 0.67, 1.0
    p.box("stahl", (0, 0.45, 0), (0.60, 0.80, 0.58), "#a9aeb3", bevel=0.006)
    p.box("matt", (0, 0.03, -0.01), (0.56, 0.06, 0.52), "#17181a", n=0)
    p.box("stahl", (0, 0.95, -0.275), (0.60, 0.2, 0.03), "#b9bec2", bevel=0.005)
    fr = rrect(0.60, 0.58, 0.01).difference(rrect(0.24, 0.40, 0.02, (-0.145, -0.02))).difference(rrect(0.24, 0.40, 0.02, (0.145, -0.02)))
    p.place((0, 0.85, 0), rot(0, -90))
    p.plate("stahl", fr, 0, 0.03, "#c3c8cc", bevel=0.003)
    p.place()
    for s in (-1, 1):
        x = s * 0.145
        p.box("feucht", (x, 0.853, 0.02), (0.24, 0.002, 0.40), "#8a4a10", n=0)                 # Öl
        y = 0.90 if s > 0 else 0.875
        rim = rrect(0.205, 0.30, 0.015)
        p.place((x, y, 0.01), rot(0, -90))
        p.plate("chrom", rim.difference(rim.buffer(-0.006)), -0.004, 0.004, "#c9cdd0")
        p.place()
        for k in range(7):
            p.rod("chrom", (x - 0.1, y, -0.13 + k * 0.046), (x - 0.095, y - 0.05, -0.13 + k * 0.046), 0.0016, "#a8a49a", sides=4, cap=False)
            p.rod("chrom", (x + 0.1, y, -0.13 + k * 0.046), (x + 0.095, y - 0.05, -0.13 + k * 0.046), 0.0016, "#a8a49a", sides=4, cap=False)
        for k in range(5):
            p.rod("chrom", (x - 0.08 + k * 0.04, y, 0.158), (x - 0.08 + k * 0.04, y - 0.05, 0.152), 0.0016, "#a8a49a", sides=4, cap=False)
        p.tube("chrom", [(x, y, 0.16), (x, y + 0.05, 0.22), (x, y + 0.07, 0.30)], 0.006, "#c9cdd0", sides=6)
        p.rod("plastik", (x, y + 0.066, 0.29), (x, y + 0.095, 0.40), 0.013, "#1a1a1b", sides=8)
        if s > 0:
            pommes(p, (x, y - 0.03, 0.01), (0.19, 0.28), 90, "korb")
        p.lathe("plastik", [(0.024, 0), (0.024, 0.014), (0.016, 0.022), (0, 0.024)], "#1a1b1d", seg=14, axis="z", center=(x, 0.76, 0.29))
        p.glow = 2.5
        p.lathe("licht", [(0.006, 0), (0, 0.004)], "#ff9a3a" if s > 0 else "#4dff70", seg=8, axis="z", center=(x + 0.05, 0.775, 0.29))
        p.glow = 0.0
        p.box("stahl", (x, 0.38, 0.292), (0.275, 0.58, 0.014), "#b9bec2", bevel=0.005)
        p.box("stahl", (x, 0.62, 0.31), (0.16, 0.016, 0.022), "#d9dcdf", bevel=0.005)
    p.solid((0, 0.45, 0), (0.6, 0.9, 0.6))
    return p


def pommes(p, c, size, count, name):
    rng = seed(p.name + name)
    p.box("essen", (c[0], c[1] - 0.004, c[2]), (size[0] * 0.74, 0.014, size[1] * 0.76), "#b9801f", n=0)
    for _ in range(count):
        x, z = rng.normal(0, size[0] * 0.23), rng.normal(0, size[1] * 0.23)
        x, z = float(np.clip(x, -size[0] * 0.36, size[0] * 0.36)), float(np.clip(z, -size[1] * 0.38, size[1] * 0.38))
        top = 0.03 * (1 - (2 * x / size[0]) ** 2) * (1 - (2 * z / size[1]) ** 2)
        p.rbox("essen", (c[0] + x, c[1] + 0.006 + top * rng.uniform(0.05, 0.55), c[2] + z), (rng.uniform(0.04, 0.07), 0.009, 0.009), mix("#e8b13c", "#f6d272", rng.random()), n=0,
               turn=rot(rng.uniform(0, 180), 0, rng.uniform(-24, 24)))


def pommes_schale():
    p = Shop("pommes_schale", ao=0.05)
    bot, top = rrect(0.09, 0.13, 0.02), rrect(0.13, 0.18, 0.025)
    a, b = np.array(bot.exterior.coords)[:-1], np.array(top.exterior.coords)[:-1]
    m = len(a)
    for flip in (1, -1):
        pos = np.concatenate([np.column_stack([a[:, 0], np.full(m, 0.002), a[:, 1]]), np.column_stack([b[:, 0], np.full(m, 0.045), b[:, 1]])])
        nrm = np.column_stack([pos[:, 0], np.full(2 * m, -0.02), pos[:, 2]]) * flip
        tri = [q for i in range(m) for q in ((i, (i + 1) % m, m + (i + 1) % m), (i, m + (i + 1) % m, m + i))]
        p.add("papier", pos, nrm, tri, "#f1ebdd")
    pommes(p, (0, 0.03, 0), (0.115, 0.165), 46, "schale")
    p.blob("feucht", (0.02, 0.054, 0.045), (0.026, 0.01, 0.022), "#f6efd8", rough=0.2, seg=9, rings=5)
    p.blob("feucht", (-0.022, 0.054, 0.04), (0.022, 0.009, 0.02), "#b5281a", rough=0.2, seg=9, rings=5)
    return p


def bord_stahl():
    """Edelstahl-Wandbord 1 m (Ursprung: Oberkante hinten an der Wand)."""
    p = Shop("bord_stahl", ground=False, ao=0.12)
    p.wear, p.fett = 0.67, 0.67
    p.box("stahl", (0, -0.012, 0.15), (1.0, 0.024, 0.30), "#b9bec2", bevel=0.005)
    for x in (-0.4, 0.4):
        p.place((x, 0, 0), rot(-90))
        p.plate("stahl", Polygon([(0.0, -0.024), (0.26, -0.024), (0.24, -0.04), (0.02, -0.17), (0.0, -0.17)]), -0.003, 0.003, STEEL_DARK)
        p.place()
    return p


def spuelbecken():
    """Spültisch 1 m mit Becken, Schwenkhahn und Geschirrbrause."""
    p = Shop("spuelbecken", split=0.3, ao=0.2)
    p.wear, p.fett = 0.67, 0.33
    fr = rrect(1.0, 0.62, 0.006).difference(rrect(0.44, 0.40, 0.03, (-0.2, -0.02)))
    p.place((0, 0.87, 0), rot(0, -90))
    p.plate("stahl", fr, 0, 0.032, "#c3c8cc", bevel=0.004)
    p.place()
    p.box("stahl", (0, 0.94, -0.302), (1.0, 0.09, 0.014), "#c3c8cc", bevel=0.004)
    pan(p, (-0.2, 0.899, 0.02), (0.462, 0.422), 0.2, outer_side=True)
    p.box("stahl", (-0.2, 0.70, 0.02), (0.44, 0.004, 0.40), "#8a8f94", n=0)
    for x in (-0.47, 0.47):
        for z in (-0.27, 0.27):
            p.box("stahl", (x, 0.44, z), (0.036, 0.87, 0.036), STEEL, bevel=0.004)
    p.box("stahl", (0, 0.24, 0), (0.94, 0.02, 0.52), STEEL_DARK, bevel=0.003)
    p.tube("chrom", [(-0.2, 0.9, -0.23), (-0.2, 1.12, -0.23), *arc3((-0.2, 1.12, -0.14), 0.09, 180, 0, 8, "zy"), (-0.2, 1.06, -0.05)], 0.011, "#cfd3d6", sides=10)
    p.rod("chrom", (-0.12, 0.9, -0.23), (-0.12, 0.95, -0.23), 0.012, "#cfd3d6")
    p.rod("chrom", (-0.12, 0.95, -0.23), (-0.06, 0.975, -0.2), 0.006, "#cfd3d6")
    for k in range(5):                                                    # Teller zum Abtropfen
        p.lathe("keramik", [(0, 0), (0.06, 0.002), (0.1, 0.016), (0.102, 0.018), (0.06, 0.008), (0, 0.006)], "#f1efe8", seg=18, center=(0.27, 0.9015 + k * 0.0065, 0.02))
    p.solid((0, 0.45, 0), (1.0, 0.9, 0.62))
    return p


def kanister():
    p = Shop("kanister", ao=0.06)
    p.wear, p.fett = 0.67, 0.67
    p.box("plastik_alt", (0, 0.14, 0), (0.19, 0.28, 0.24), "#d9c98a", bevel=0.03, n=3)
    p.tube("plastik_alt", [(0, 0.27, -0.06), (0, 0.325, -0.05), (0, 0.33, 0.02), (0, 0.27, 0.04)], 0.013, "#d9c98a", sides=8)
    p.lathe("plastik", [(0.026, 0.27), (0.026, 0.305), (0, 0.307)], "#b3261b", seg=12, center=(0, 0, 0.085))
    return p


def papierhandtuch():
    p = Shop("papierhandtuch", ground=False, ao=0.05)                    # Ursprung an der Wand, vorn +z
    p.box("plastik", (0, 0, 0.06), (0.26, 0.34, 0.12), "#e6e8ea", bevel=0.02, n=2)
    p.box("matt", (0, -0.171, 0.06), (0.2, 0.002, 0.05), "#17181a", n=0)
    p.box("papier", (0.0, -0.20, 0.06), (0.19, 0.07, 0.003), "#fbfaf5", n=0)
    return p


def fussmatte():
    p = Shop("fussmatte", ao=0.0)
    p.wear, p.fett = 1.0, 0.67
    p.box("stoff", (0, 0.006, 0), (1.2, 0.012, 0.8), "#4a4440", bevel=0.004)
    for x in (-0.575, 0.575):
        p.box("gummi", (x, 0.007, 0), (0.05, 0.014, 0.8), "#1b1b1c", bevel=0.004)
    return p


def servietten():
    p = Shop("servietten", ao=0.05)
    p.box("stahl", (0, 0.055, 0), (0.12, 0.11, 0.09), STEEL_DARK, bevel=0.008, n=2)
    p.box("papier", (0, 0.055, 0.03), (0.095, 0.08, 0.036), "#fbfaf5", bevel=0.002)
    p.box("papier", (0.004, 0.05, 0.054), (0.09, 0.055, 0.002), "#f3f1ea", n=0, turn=rot(0, 12))
    return p


def karte_hand():
    """Handgeschriebene Karte im Ständer."""
    p = Shop("karte_hand", ao=0.03)
    p.box("eiche", (0, 0.009, 0), (0.09, 0.018, 0.04), "#a87f52", bevel=0.004)
    p.place((0, 0.075, 0), rot(0, -8))
    p.box("papier", (0, 0, 0), (0.17, 0.112, 0.002), "#fbf6d8", n=0)
    p.label("handschrift_karte", (0, 0, 0.0014), (0.168, 0.11))
    p.place()
    return p


BUILD = [doener_fleisch, doener_grill, doener_messer, fleischschale, salattheke, sossen, fladenbrot, fladen_stapel, doener_fertig, kontaktgrill, folie_spender, gewuerze,
         trinkgeldglas, arbeitstisch, unterschrank, dunsthaube, fritteuse, pommes_schale, bord_stahl, spuelbecken, kanister, papierhandtuch, fussmatte, servietten, karte_hand]
