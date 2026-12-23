"""Modegeschäft (Auftrag 64): Kleidung auf Bügeln und gefaltet, Puppen, Schuhe, Taschen, Mützen, Socken, Umkleide, Spiegel."""
import math

import numpy as np

from shopretail_dock import Angedockt
from shopretail_amt import spiegelflaeche
from shopretail_base import smooth
from shopretail_kit import R, dreh, mix, rot, seed

FARBEN = ["#31466e", "#a33c30", "#e4ddcc", "#3f6b52", "#25262b", "#c9973a", "#7a4d72", "#8a8f94", "#6e4a32", "#5a8aa8", "#c77a86", "#4f5a3a"]


def loft(p, mat, rings, farbe, zu=(False, False)):
    """Haut über geschlossene Ringe (m, n, 3), glatt schattiert; `zu` schließt Anfang und Ende."""
    g = np.asarray(rings, float)
    m, n, _ = g.shape
    du = np.roll(g, -1, axis=1) - np.roll(g, 1, axis=1)
    dv = np.gradient(g, axis=0)
    nn = np.cross(du, dv)
    aus = g - g.mean(axis=1, keepdims=True)
    if np.einsum("ijk,ijk->", nn, aus) < 0:
        nn = -nn
    tri = []
    for i in range(m - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            tri += [(a, b, b + n), (a, b + n, a + n)]
    p.add(mat, g.reshape(-1, 3), nn.reshape(-1, 3), tri, farbe)
    for k, an in ((0, zu[0]), (m - 1, zu[1])):
        if an:
            q = g[k]
            c = q.mean(axis=0)
            d = c - g[1 if k == 0 else m - 2].mean(axis=0)
            p.add(mat, np.vstack([[c], q]), [d] * (n + 1), [(0, 1 + j, 1 + (j + 1) % n) for j in range(n)], farbe)


def koerper(profil, n=14, falten=0.0, phase=0.0, vorn=0.0):
    """Ringe aus (y, halbe Breite, halbe Tiefe, Falten 0–1)."""
    out = []
    for y, w, t, f in profil:
        ring = []
        for j in range(n):
            a = 2 * math.pi * j / n
            r = 1 + falten * f * math.sin(4 * a + phase + y * 3)
            c, s = math.cos(a), math.sin(a)
            ring.append((w * math.copysign(abs(c) ** 0.8, c) * (1 + 0.3 * (r - 1)), y, t * math.copysign(abs(s) ** 0.8, s) * r + vorn))
        out.append(ring)
    return out


def buegel(p, holz="#b98d5c"):
    p.tube("eiche", smooth([(-0.205, -0.062, 0), (-0.10, -0.018, 0), (0, 0.0, 0), (0.10, -0.018, 0), (0.205, -0.062, 0)], 1), 0.007, holz, sides=4)
    p.tube("chrom", smooth([(0, 0.0, 0), (0, 0.045, 0), (0.018, 0.062, 0), (0.022, 0.085, 0), (0, 0.103, 0), (-0.018, 0.092, 0)], 1), 0.0022, "#c9ced2", sides=3)


STOFF = {"pulli": "strick", "hemd": "stoff_fein", "jacke": "jeans", "kleid": "stoff_fein", "mantel": "stoff"}


def kleid(p, art, farbe, rng, mit_buegel=True):
    """Kleidungsstück am Bügel: Breite in x, vorn +z, Aufhängepunkt (Stange) bei y = 0,1."""
    ph = float(rng.uniform(0, 6))
    mat = STOFF[art]
    lang = {"pulli": 0.66, "hemd": 0.74, "jacke": 0.62, "kleid": 1.02, "mantel": 0.98}[art]
    t = {"pulli": 0.034, "hemd": 0.022, "jacke": 0.034, "kleid": 0.030, "mantel": 0.042}[art]
    if mit_buegel:
        buegel(p)
    if art == "kleid":
        prof = [(-0.005, 0.07, 0.02, 0), (-0.06, 0.175, t, 0), (-0.22, 0.165, t, 0.2), (-0.38, 0.140, t, 0.4), (-0.66, 0.20, t * 1.3, 0.8), (-lang, 0.27, t * 1.6, 1.0)]
    else:
        prof = [(-0.002, 0.072, 0.024, 0), (-0.055, 0.205, t * 0.8, 0), (-0.13, 0.215, t, 0.2), (-lang * 0.55, 0.205, t * 1.05, 0.5), (-lang + 0.03, 0.222, t * 1.2, 0.8), (-lang, 0.208 if art in ("pulli", "jacke") else 0.224, t, 0.8)]
    loft(p, mat, koerper(prof, 10, 0.28, ph), farbe, (False, True))
    if art != "kleid":
        ende = (0.30, -0.56 if art != "hemd" else -0.58, 0.0)
        for s in (-1, 1):
            p.tube(mat, [(s * 0.185, -0.055, 0), (s * 0.245, -0.20, 0.006), (s * 0.268, -0.38, 0.012), (s * ende[0] * 0.92, ende[1], 0.004)], [0.040, 0.044, 0.038, 0.030], farbe, sides=5)
            if art == "pulli":
                p.tube(mat, [(s * 0.2745, -0.545, 0.004), (s * 0.279, -0.60, 0.003)], 0.027, mix(farbe, "#000000", 0.25), sides=6)
    dunkel, hell = mix(farbe, "#000000", 0.35), mix(farbe, "#ffffff", 0.35)
    if art == "pulli":                                        # Kapuze und Bauchtasche
        p.blob(mat, (0, -0.018, -0.030), (0.095, 0.060, 0.040), farbe, seg=8, rings=5)
        p.b(mat, 0, -lang + 0.05, t * 1.12, 0.24, 0.16, 0.014, mix(farbe, "#000000", 0.08), bevel=0)
        for s in (-1, 1):
            p.rod("stoff_fein", (s * 0.035, -0.05, t + 0.002), (s * 0.04, -0.20, t + 0.006), 0.0028, "#ece8dc", sides=4)
    elif art in ("hemd", "mantel", "jacke"):
        p.b(mat, 0, -lang + 0.02, t * 1.08, 0.022, lang - 0.10, 0.006, mix(farbe, "#000000", 0.12), n=0)
        for i in range(4):
            p.lathe("plastik" if art == "hemd" else "messing", [(0.006, 0), (0.006, 0.002), (0, 0.003)], hell if art == "hemd" else "#c9a052", at=(0, -0.13 - i * (lang - 0.22) / 4.5, t * 1.08 + 0.003), turn=rot(0, 90, 0), seg=5)
        for s in (-1, 1):                                     # Kragen, Brusttaschen
            p.box(mat, (s * 0.045, -0.040, t * 0.9), (0.075, 0.045 if art == "hemd" else 0.07, 0.008), mix(farbe, "#ffffff", 0.06), bevel=0, turn=rot(0, -12, s * -28))
            if art == "jacke":
                p.b(mat, s * 0.105, -0.27, t * 0.98, 0.10, 0.10, 0.012, mix(farbe, "#ffffff", 0.05), bevel=0)
    if mit_buegel and rng.random() < 0.5:                     # Preisanhänger
        p.box("papier", (0.12, -0.30, t * (0.72 if art == "kleid" else 1.0)), (0.035, 0.055, 0.001), "#f1ecdd", bevel=0, turn=rot(0, 0, float(rng.uniform(-14, 14))))


SETS = [("pulli", [0, 2, 3, 1, 7, 5]), ("hemd", [9, 2, 10, 7, 0, 4]), ("jacke", [0, 9, 4, 8, 11, 6]), ("kleid", [1, 5, 9, 6, 10, 3])]


def stangen():
    out = []
    for j, (art, toene) in enumerate(SETS):
        p = R("kleiderstange_%d" % j, worn=0.4, ao=0.05, grime=0.0)
        L, H = 1.30, 1.36 if art != "kleid" else 1.50
        for s in (-1, 1):
            p.rod("chrom", (s * L / 2, 0.075, 0), (s * L / 2, H, 0), 0.014, "#c9ced2", sides=10)
            p.rod("chrom", (s * L / 2, 0.075, -0.24), (s * L / 2, 0.075, 0.24), 0.014, "#c9ced2", sides=10)
            for z in (-0.23, 0.23):
                p.rod("gummi", (s * L / 2 - 0.012, 0.028, z), (s * L / 2 + 0.012, 0.028, z), 0.028, "#232528", sides=12)
                p.rod("chrom", (s * L / 2, 0.028, z), (s * L / 2, 0.075, z), 0.008, "#c9ced2", sides=6)
        p.rod("chrom", (-L / 2 - 0.02, H, 0), (L / 2 + 0.02, H, 0), 0.014, "#c9ced2", sides=10)
        p.rod("chrom", (-L / 2, 0.075, 0), (L / 2, 0.075, 0), 0.011, "#c9ced2", sides=8)
        rng = seed("stange%d" % j)
        x, i = -0.56, 0
        while x < 0.57:
            farbe = FARBEN[toene[(i // 3) % len(toene)]]
            p.place((x, H - 0.098, float(rng.uniform(-0.012, 0.012))), rot(90 + float(rng.uniform(-9, 9)), 0, 0))
            kleid(p, art, mix(farbe, "#ffffff", 0.05 * (i % 3)), rng)
            p.place()
            x += {"pulli": 0.090, "hemd": 0.066, "jacke": 0.090, "kleid": 0.080}[art] * float(rng.uniform(0.85, 1.2))
            i += 1
        p.marks["stange"] = (0, H, 0)
        p.solid((0, H / 2, 0), (L, H, 0.5))
        out.append(p)
    p = R("wandstange", ground=False, worn=0.4, ao=0.06, grime=0.0)       # an der Wand: vier Teile frontal gehängt, 1,1 m
    for s in (-1, 1):
        p.lathe("eisen", [(0.030, 0), (0.030, 0.006), (0.011, 0.010)], "#2a2b2d", at=(s * 0.50, 0, 0), turn=rot(0, 90, 0), seg=14)
        p.rod("eisen", (s * 0.50, 0, 0), (s * 0.50, 0, 0.20), 0.011, "#2a2b2d", sides=8)
    p.rod("eisen", (-0.53, 0, 0.20), (0.53, 0, 0.20), 0.011, "#2a2b2d", sides=8)
    rng = seed("wandstange")
    for i, (art, f) in enumerate((("jacke", 0), ("hemd", 2), ("mantel", 8))):
        p.place((-0.33 + i * 0.33, -0.093, 0.198), rot(float(rng.uniform(-5, 5))))
        kleid(p, art, FARBEN[f], rng)
        p.place()
    out.append(p)
    return out


def gefaltet(p, farbe, x, y, z, w, d, h, rng):
    p.place((x + float(rng.uniform(-0.006, 0.006)), y, z + float(rng.uniform(-0.006, 0.006))), rot(float(rng.uniform(-2.5, 2.5))))
    p.rbox("strick", (0, h / 2, 0), (w, h, d), farbe, bevel=h * 0.42, n=2 if h > 0.03 else 1)
    p.place()


def stapel():
    out = []
    for j in range(5):
        p = R("pullistapel_%d" % j, ao=0.03, worn=0.2, grime=0.0)
        rng = seed("stapel%d" % j)
        base = FARBEN[[0, 2, 1, 3, 5][j]]
        y = 0.0
        for i in range(5 + j % 3):
            h = float(rng.uniform(0.032, 0.040))
            c = mix(base, "#ffffff", [0, 0.12, 0.25][(i // 2) % 3]) if j != 1 else mix(base, "#000000", [0, 0.18, 0.4][(i // 2) % 3])
            gefaltet(p, c, 0, y, 0, 0.27, 0.32, h, rng)
            y += h * 0.94
        p.b("strick", 0, y - 0.004, -0.10, 0.11, 0.010, 0.05, mix(c, "#000000", 0.35), bevel=0.004)      # Halsausschnitt
        p.b("papier", 0.02, y + 0.001, -0.06, 0.030, 0.001, 0.018, "#f1ecdd", n=0)
        p.marks["oben"] = (0, y, 0)
        out.append(p)
    p = R("jeansreihe", ground=False, ao=0.03, worn=0.3, grime=0.0)
    rng = seed("jeans")
    for i in range(3):
        x = -0.31 + i * 0.31
        for k in range(6 - i % 2):
            c = ["#33466a", "#22283a", "#6f8aa8"][i]
            p.place((x + float(rng.uniform(-0.005, 0.005)), k * 0.036, 0.16 + float(rng.uniform(-0.006, 0.006))))
            p.rbox("jeans", (0, 0.018, 0), (0.27, 0.036, 0.26), mix(c, "#ffffff", 0.05 * (k % 2)), bevel=0.014, n=1)
            p.b("leder", 0.09, 0.010, 0.1302, 0.045, 0.018, 0.001, "#9a6a3c", n=0)
        p.place()
    out.append(p)
    p = R("pullireihe", ground=False, ao=0.03, worn=0.2, grime=0.0)
    rng = seed("pullireihe")
    for i in range(3):
        y = 0.0
        for k in range(5):
            c = mix(FARBEN[[3, 7, 10][i]], "#ffffff", 0.10 * (k % 3))
            gefaltet(p, c, -0.31 + i * 0.31, y, 0.17, 0.27, 0.28, 0.040, rng)
            y += 0.038
    out.append(p)
    return out


def ring_halb(z, w, h, y0=0.012, n=9):
    return [(w * math.cos(a), y0 + h * max(math.sin(a), 0) ** 0.8, z) for a in np.linspace(0, math.pi, n)] + [(-w * 0.5, y0, z), (w * 0.5, y0, z)]


def schuh(p, art, farbe, sohle, at, dy=0.0):
    """Schuh, Spitze nach +z, 28 cm."""
    p.place(at, rot(dy))
    if art == "stiefel":
        st = [(-0.125, 0.022, 0.05), (-0.115, 0.034, 0.085), (-0.05, 0.036, 0.095), (0.0, 0.036, 0.080), (0.06, 0.044, 0.060), (0.11, 0.040, 0.050), (0.135, 0.018, 0.024)]
    elif art == "halb":
        st = [(-0.125, 0.022, 0.04), (-0.115, 0.033, 0.065), (-0.05, 0.036, 0.062), (0.0, 0.038, 0.066), (0.06, 0.042, 0.046), (0.11, 0.034, 0.034), (0.140, 0.012, 0.018)]
    else:
        st = [(-0.128, 0.026, 0.05), (-0.115, 0.037, 0.078), (-0.05, 0.039, 0.070), (0.0, 0.041, 0.078), (0.06, 0.047, 0.056), (0.11, 0.043, 0.044), (0.138, 0.020, 0.026)]
    mat = "leder" if art != "turn" else "stoff_fein"
    loft(p, mat, [ring_halb(z, w, h, 0.020) for z, w, h in st], farbe, (True, True))
    q = [(-0.132, 0.026), (-0.115, 0.039), (0.0, 0.041), (0.06, 0.049), (0.115, 0.044), (0.144, 0.020)]
    from shapely.geometry import Polygon
    um = Polygon([(w, z) for z, w in q] + [(-w, z) for z, w in reversed(q)])
    p.place(np.asarray(at, float), rot(dy) @ rot(0, -90))
    p.plate("gummi", Polygon([(x, -z) for x, z in um.exterior.coords]), 0.0, 0.024 if art == "turn" else 0.021, sohle, bevel=0.0, crease=50)
    p.place(at, rot(dy))
    if art == "stiefel":
        loft(p, mat, [[(0.036 * math.cos(a) * k, y, -0.062 + 0.056 * math.sin(a) * k) for a in np.linspace(0, math.tau, 10, endpoint=False)] for y, k in ((0.07, 1.0), (0.14, 1.0), (0.21, 1.08), (0.212, 0.9))], farbe)
        p.b("matt", 0, 0.195, -0.062, 0.055, 0.002, 0.085, "#17120e", n=0)
    else:
        p.b("matt", 0, 0.084 if art == "turn" else 0.074, -0.066, 0.046, 0.004, 0.085, "#1c1814", bevel=0.001)
    if art != "halb":
        for i in range(4):
            y = (0.098 if art == "turn" else 0.112) - i * 0.0095
            p.box("stoff_fein", (0, y, 0.004 + i * 0.016), (0.040, 0.004, 0.005), "#efece2" if art == "turn" else "#2a1d14", bevel=0, turn=rot(0, 30))
    if art == "turn":
        for s in (-1, 1):
            p.box("leder", (s * 0.0405, 0.050, -0.01), (0.004, 0.020, 0.075), mix(farbe, "#ffffff", 0.55), bevel=0, turn=rot(0, 14, s * 14))
    p.place()


def schuhe():
    out = []
    arten = [("turn", "#e9e6dd", "#f2f0ea"), ("turn", "#2b3550", "#f2f0ea"), ("halb", "#5a3422", "#2a1a10"), ("stiefel", "#7a4d2c", "#2a1a10"), ("turn", "#a33c30", "#f2f0ea"), ("halb", "#1c1c20", "#141414"), ("stiefel", "#26262a", "#17171a"), ("turn", "#3f6b52", "#e6e0cc")]
    for j in range(3):
        p = R("schuhreihe_%d" % j, ground=False, ao=0.03, worn=0.2, grime=0.0)
        rng = seed("schuhe%d" % j)
        folge = [(0, 2, 4, 7), (1, 5, 0, 2), (3, 6, 3, 1)][j]
        for i in range(4):
            a, f, s = arten[folge[i]]
            x = -0.345 + i * 0.23
            schuh(p, a, f, s, (x - 0.052, 0, 0.16), float(rng.uniform(-3, 3)))
            schuh(p, a, f, s, (x + 0.052, 0, 0.165), float(rng.uniform(-3, 3)))
        out.append(p)
    p = R("schuhkartons", ao=0.05, worn=0.5, grime=0.05)
    rng = seed("kartons")
    y = 0
    for i, c in enumerate(("#c96a3a", "#2f4a68", "#d8d2c2", "#c96a3a", "#5a6a4a")):
        p.place((float(rng.uniform(-0.012, 0.012)), y, 0), rot(float(rng.uniform(-4, 4))))
        p.b("karton", 0, 0, 0, 0.33, 0.082, 0.20, c, n=0)
        p.b("karton", 0, 0.072, 0, 0.338, 0.034, 0.208, mix(c, "#000000", 0.12), bevel=0.002)
        p.b("papier", 0.10, 0.018, 0.1002, 0.07, 0.04, 0.0006, "#f1ecdd", n=0)
        y += 0.108
    p.place()
    p.solid((0, y / 2, 0), (0.33, y, 0.2))
    out.append(p)
    return out


def tasche(p, art, farbe, at, dy=0.0):
    p.place(at, rot(dy))
    dunkel = mix(farbe, "#000000", 0.35)
    if art == 0:                                              # Henkeltasche
        loft(p, "leder", koerper([(0.0, 0.135, 0.055, 0), (0.02, 0.145, 0.062, 0), (0.12, 0.140, 0.050, 0), (0.20, 0.128, 0.034, 0), (0.205, 0.120, 0.026, 0)], 14), farbe, (True, True))
        for z in (-0.028, 0.028):
            p.tube("leder", smooth([(-0.062, 0.175, z * 1.4), (-0.058, 0.26, z), (0, 0.30, z * 0.8), (0.058, 0.26, z), (0.062, 0.175, z * 1.4)], 3), 0.0055, dunkel, sides=6)
        p.b("messing", 0, 0.165, 0.044, 0.030, 0.022, 0.006, "#c9a052", bevel=0.002)
    elif art == 1:                                            # Umhängetasche mit Klappe
        p.rbox("leder", (0, 0.085, 0), (0.24, 0.17, 0.075), farbe, bevel=0.022, n=2)
        p.rbox("leder", (0, 0.115, 0.006), (0.244, 0.116, 0.075), mix(farbe, "#ffffff", 0.07), bevel=0.020, n=2)
        p.lathe("messing", [(0.012, 0), (0.012, 0.004), (0, 0.006)], "#c9a052", at=(0, 0.078, 0.041), turn=rot(0, 90, 0), seg=10)
        p.tube("leder", smooth([(-0.12, 0.13, 0), (-0.10, 0.24, 0.0), (0, 0.275, -0.01), (0.10, 0.24, 0), (0.12, 0.13, 0)], 3), 0.006, dunkel, sides=5)
    else:                                                     # Rucksack
        loft(p, "stoff", koerper([(0.0, 0.115, 0.060, 0), (0.02, 0.135, 0.075, 0), (0.18, 0.130, 0.070, 0), (0.27, 0.105, 0.052, 0), (0.305, 0.05, 0.02, 0)], 14), farbe, (True, True))
        p.rbox("stoff", (0, 0.095, 0.074), (0.18, 0.12, 0.040), mix(farbe, "#000000", 0.14), bevel=0.016, n=2)
        p.b("messing", 0, 0.150, 0.0915, 0.15, 0.004, 0.002, "#c9a052", n=0)
        p.tube("stoff", smooth([(-0.03, 0.295, -0.02), (0, 0.335, -0.02), (0.03, 0.295, -0.02)], 3), 0.006, dunkel, sides=5)
    p.place()


def zubehoer():
    out = []
    ledern = ["#7a4d2c", "#25262b", "#a33c30", "#c79a63", "#31466e", "#4f5a3a"]
    for j in range(2):
        p = R("taschenreihe_%d" % j, ground=False, ao=0.04, worn=0.25, grime=0.0)
        for i in range(3):
            tasche(p, [(0, 1, 0), (2, 1, 2)][j][i], ledern[(i + j * 3) % 6], (-0.31 + i * 0.31, 0, 0.16), [-6, 4, 8][i])
        out.append(p)
    p = R("muetzenreihe", ground=False, ao=0.03, worn=0.2, grime=0.0)     # Mützen auf kleinen Köpfen
    for i in range(5):
        x, c = -0.37 + i * 0.185, FARBEN[[1, 0, 5, 7, 3][i]]
        p.lathe("eiche", [(0.045, 0), (0.045, 0.010), (0.014, 0.014), (0.014, 0.045), (0.0835, 0.055)], "#b98d5c", seg=14, center=(x, 0, 0.16))
        p.lathe("strick", [(0.078, 0.045), (0.084, 0.05), (0.084, 0.095), (0.080, 0.10), (0.078, 0.13), (0.058, 0.170), (0.025, 0.190), (0, 0.192)], c, seg=14, center=(x, 0, 0.16))
        if i % 2 == 0:
            p.blob("strick", (x, 0.205, 0.16), (0.026, 0.024, 0.026), mix(c, "#ffffff", 0.45), seg=8, rings=5)
    out.append(p)
    p = R("sockenwand", ground=False, ao=0.05, worn=0.4, grime=0.0)        # Lochwand 1 m x 1,5 m mit Sockenpaaren an Haken
    p.b("lackholz", 0, 0, 0.010, 1.0, 1.50, 0.020, "#e9e5da", bevel=0.003)
    rng = seed("socken")
    for r in range(5):
        for c in range(7):
            x, y = -0.42 + c * 0.14, 1.42 - r * 0.29
            p.rod("chrom", (x, y, 0.02), (x, y + 0.004, 0.085), 0.0028, "#c9ced2", sides=4)
            f = FARBEN[int(rng.integers(0, 12))]
            z = 0.062
            p.b("papier", x, y - 0.045, z + 0.012, 0.080, 0.052, 0.0016, "#f1ecdd", n=0)
            p.b("matt", x, y - 0.026, z + 0.0131, 0.050, 0.008, 0.0004, f, n=0)
            p.rbox("strick", (x, y - 0.120, z), (0.072, 0.165, 0.020), f, bevel=0.004, n=0)
            p.rbox("strick", (x + 0.014, y - 0.205, z), (0.096, 0.050, 0.020), mix(f, "#ffffff", 0.25), bevel=0.004, n=0)
            for k in range(2 if r % 2 else 0):
                p.b("strick", x, y - 0.100 - k * 0.03, z + 0.0102, 0.0715, 0.010, 0.0006, mix(f, "#ffffff", 0.6), n=0)
    p.solid((0, 0.75, 0.04), (1.0, 1.5, 0.08))
    out.append(p)
    p = R("guertelstange", ground=False, ao=0.03, worn=0.3, grime=0.0)
    p.rod("eisen", (-0.25, 0, 0.05), (0.25, 0, 0.05), 0.008, "#2a2b2d", sides=8)
    for s in (-1, 1):
        p.rod("eisen", (s * 0.22, 0, 0), (s * 0.22, 0, 0.05), 0.007, "#2a2b2d", sides=6)
    for i in range(6):
        c = ledern[i % 6]
        x = -0.17 + i * 0.068
        p.b("leder", x, -0.86 + 0.05 * (i % 3), 0.050, 0.034, 0.83 - 0.05 * (i % 3), 0.004, c, bevel=0.001)
        p.tube("messing", [(x - 0.020, -0.052, 0.054), (x + 0.020, -0.052, 0.054), (x + 0.020, -0.004, 0.054), (x - 0.020, -0.004, 0.054), (x - 0.020, -0.052, 0.054)], 0.0028, "#c9a052", sides=5)
    out.append(p)
    p = R("tragetaschen", ao=0.04, worn=0.2, grime=0.0)                     # Papiertaschen mit Kordel
    for x, z, w, h, c, t in ((-0.16, 0.0, 0.24, 0.30, "#26303c", 0.10), (0.10, 0.02, 0.20, 0.24, "#c9a884", -0.15), (0.0, -0.09, 0.26, 0.34, "#a33c30", 0.02)):
        p.place((x, 0, z), dreh(0, t, 0))
        p.b("karton", 0, 0, 0, w, h, 0.085, c, n=0)
        p.b("matt", 0, h - 0.001, 0, w - 0.008, 0.0014, 0.077, mix(c, "#000000", 0.6), n=0)
        p.b("papier", 0, h * 0.42, 0.0428, w * 0.5, 0.035, 0.0005, "#f1ecdd", n=0)
        for s in (-1, 1):
            p.tube("stoff_fein", smooth([(-0.045, h - 0.02, s * 0.043), (-0.035, h + 0.06, s * 0.036), (0.035, h + 0.06, s * 0.036), (0.045, h - 0.02, s * 0.043)], 3), 0.003, "#efe9da", sides=5)
    p.place()
    out.append(p)
    return out


def puppe(name, oben, farbe, hose, hfarbe, pose):
    """Schaufensterpuppe, matt weiß ohne Gesicht, 1,85 m, auf Stahlplatte."""
    p = R(name, worn=0.25, ao=0.08, grime=0.0)
    haut = "#cfc7b8"
    rng = seed(name)
    p.lathe("stahl", [(0.19, 0), (0.19, 0.008), (0.18, 0.012), (0, 0.013)], "#b9bec2", seg=32)
    p.rod("chrom", (0, 0.01, -0.10), (0, 0.62, -0.075), 0.010, "#c9ced2", sides=8)
    kl = oben == "kleid"
    for s in (-1, 1):                                          # Beine
        fx, fz = s * (0.095 + 0.02 * pose), 0.05 * s * pose
        knie = (s * 0.092, 0.50, 0.018 + fz * 0.7)
        if not kl:
            loft(p, hose, [[(cx + r * math.cos(a), y, cz + r * 1.12 * math.sin(a)) for a in np.linspace(0, math.tau, 12, endpoint=False)]
                           for cx, y, cz, r in ((s * 0.082, 0.97, 0, 0.088), (s * 0.090, 0.82, 0.004, 0.088), (knie[0], 0.50, knie[2], 0.066), (fx, 0.24, fz * 0.9, 0.062), (fx, 0.085, fz, 0.066), (fx, 0.080, fz, 0.052))], hfarbe)
        else:
            loft(p, "lack", [[(cx + r * math.cos(a), y, cz + r * math.sin(a)) for a in np.linspace(0, math.tau, 12, endpoint=False)]
                             for cx, y, cz, r in ((s * 0.085, 0.80, 0, 0.078), (knie[0], 0.50, knie[2], 0.050), (fx, 0.36, fz * 0.8 - 0.012, 0.052), (fx, 0.10, fz, 0.030))], haut)
        schuh(p, "turn" if not kl else "halb", "#e9e6dd" if not kl else "#7a2f2a", "#f2f0ea" if not kl else "#1c1410", (fx, 0.014, fz + 0.035), s * 9)
    mat = {"pulli": "strick", "hemd": "stoff_fein", "jacke": "jeans", "kleid": "stoff_fein"}[oben]
    if kl:
        prof = [(1.47, 0.075, 0.062, 0), (1.44, 0.150, 0.075, 0), (1.36, 0.172, 0.098, 0), (1.24, 0.160, 0.110, 0), (1.08, 0.125, 0.092, 0), (0.94, 0.172, 0.125, 0.3), (0.72, 0.225, 0.165, 0.8), (0.58, 0.262, 0.195, 1.0)]
    else:
        prof = [(1.49, 0.072, 0.064, 0), (1.455, 0.160, 0.078, 0), (1.38, 0.192, 0.104, 0), (1.25, 0.180, 0.118, 0.1), (1.08, 0.158, 0.108, 0.3), (0.96, 0.176, 0.122, 0.3), (0.90, 0.170, 0.118, 0.3)]
    loft(p, mat, koerper(prof, 18, 0.10, 1.0), farbe, (False, True))
    for s in (-1, 1):                                          # Arme
        beug = 0.12 if (pose and s > 0) else 0.02
        ell, hand = (s * 0.262, 1.14, 0.0), (s * (0.275 - beug * 0.6), 0.90 + beug * 0.5, 0.06 + beug)
        pts = smooth([(s * 0.176, 1.40, 0), (s * 0.212, 1.31, 0), ell, hand], 2)
        dick = lambda a, b: [a + (b - a) * (i / (len(pts) - 1)) for i in range(len(pts))]
        p.blob("lack" if kl else mat, (s * (0.165 if kl else 0.168), 1.398, 0), (0.046, 0.050, 0.046) if kl else (0.066, 0.064, 0.064), haut if kl else farbe, seg=12, rings=8)
        if kl:
            p.tube("lack", pts, dick(0.045, 0.023), haut, sides=9)
        else:
            p.tube(mat, pts, dick(0.060, 0.038), farbe, sides=9)
        p.blob("lack", (hand[0], hand[1] - 0.045, hand[2] + 0.012), (0.022, 0.058, 0.032), haut, seg=8, rings=6)
    if oben in ("jacke", "hemd"):
        p.b(mat, 0, 0.92, 0.116, 0.024, 0.50, 0.012, mix(farbe, "#000000", 0.12), n=0)
        for i in range(5):
            p.lathe("messing", [(0.007, 0), (0, 0.003)], "#c9a052", at=(0, 0.97 + i * 0.095, 0.1225), turn=rot(0, 90, 0), seg=6)
        for s in (-1, 1):
            p.box(mat, (s * 0.050, 1.455, 0.076), (0.085, 0.060, 0.010), mix(farbe, "#ffffff", 0.07), bevel=0.003, turn=rot(s * 10, -24, s * -30))
    if oben == "pulli":
        p.blob(mat, (0, 1.485, -0.055), (0.115, 0.065, 0.065), farbe, seg=12, rings=6)
        p.rbox(mat, (0, 1.02, 0.112), (0.23, 0.15, 0.022), mix(farbe, "#000000", 0.08), bevel=0.008, n=1)
    p.lathe("lack", [(0.074, 1.468 if kl else 1.488), (0.054, 1.484 if kl else 1.498), (0.047, 1.505), (0.050, 1.55)], haut, seg=16)
    p.lathe("lack", [(0.0, 1.500), (0.030, 1.505), (0.050, 1.538), (0.064, 1.572), (0.073, 1.618), (0.077, 1.664), (0.075, 1.708), (0.066, 1.745), (0.049, 1.772), (0.026, 1.788), (0, 1.792)], haut, seg=20, crease=60)
    p.solid((0, 0.9, 0), (0.42, 1.8, 0.32))
    return p


def puppen():
    return [puppe("puppe_0", "jacke", "#3a5272", "stoff", "#b59a6e", 0), puppe("puppe_1", "kleid", "#b0483a", "stoff", "#25262b", 1),
            puppe("puppe_2", "pulli", "#c9973a", "jeans", "#2c3a58", 1), puppe("puppe_3", "hemd", "#dcd6c6", "stoff", "#3a3d44", 0)]


def kabine():
    out = []
    p = R("umkleide", worn=0.5, ao=0.16)                                    # Kabine 1,1 x 1,15 m, Wände links und rechts, offen nach +z, hinten Wand
    w, d, h = 1.10, 1.15, 2.10
    for s in (-1, 1):
        p.b("nussbaum", s * (w / 2 - 0.02), 0.06, d / 2, 0.040, h - 0.06, d, "#7a5236", bevel=0.004)
        p.b("messing", s * (w / 2 - 0.02), 0, d - 0.05, 0.030, 0.06, 0.030, "#c0985a", n=0)
        p.b("messing", s * (w / 2 - 0.02), 0, 0.08, 0.030, 0.06, 0.030, "#c0985a", n=0)
    p.rod("messing", (-w / 2 + 0.04, h - 0.06, d - 0.06), (w / 2 - 0.04, h - 0.06, d - 0.06), 0.013, "#c0985a", sides=10)
    p.b("nussbaum", 0, 0.06, 0.005, w - 0.06, h - 0.06, 0.010, "#6e4a30", bevel=0)
    n, x0, x1 = 34, -w / 2 + 0.05, 0.10                                      # Vorhang, zu zwei Dritteln zugezogen
    p.tint = True
    for o in (1, -1):
        pos, nrm = [], []
        for i in range(n + 1):
            t = i / n
            x = x0 + (x1 - x0) * t
            a = t * 7 * math.tau
            for y, k in ((0.10, 1.25), (1.1, 1.0), (h - 0.072, 0.4)):
                pos.append((x, y, d - 0.06 + 0.030 * k * math.sin(a) + o * 0.001))
                g = 0.030 * k * math.cos(a) * 7 * math.tau / (x1 - x0)
                nn = np.array((-g, 0, 1.0))
                nrm.append(nn / np.linalg.norm(nn) * o)
        tri = []
        for i in range(n):
            for k in range(2):
                a = i * 3 + k
                tri += [(a, a + 3, a + 4), (a, a + 4, a + 1)]
        p.add("stoff", pos, nrm, tri, "#efefef")
    p.tint = False
    for i in range(8):
        x = x0 + (x1 - x0) * (i + 0.25) / 7.4
        p.lathe("messing", [(0.016, -0.002), (0.019, 0), (0.016, 0.002), (0.016, -0.002)], "#c0985a", at=(min(x, x1), h - 0.062, d - 0.06), turn=rot(90, 90, 0), seg=10)
    for x in (-0.25, 0.0, 0.25):                                               # Haken hinten
        p.b("messing", x, 1.60, 0.011, 0.022, 0.05, 0.006, "#c0985a", bevel=0.002)
        p.tube("messing", smooth([(x, 1.615, 0.008), (x, 1.60, 0.045), (x, 1.63, 0.060)], 3), 0.0055, "#c0985a", sides=6)
    p.place((0.25, 1.52, 0.055), rot(0))
    kleid(p, "hemd", "#5a8aa8", seed("kabine"))
    p.place()
    p.b("eiche", -0.18, 0.42, 0.17, 0.62, 0.030, 0.30, "#b98d5c", bevel=0.006, n=2)
    for s in (-1, 1):
        p.b("eisen", -0.18 + s * 0.22, 0.30, 0.10, 0.02, 0.12, 0.18, "#2a2b2d", n=0)
    p.solid((-w / 2 + 0.02, h / 2, d / 2), (0.05, h, d))
    p.solid((w / 2 - 0.02, h / 2, d / 2), (0.05, h, d))
    p.solid((-0.2, h / 2, d - 0.06), (0.68, h, 0.08))
    p.solid((0.3, h / 2, d - 0.06), (0.45, h, 0.08))
    out.append(p)
    p = R("spiegel_gross", worn=0.4, ao=0.10, grime=0.0)                       # Standspiegel, an die Wand gelehnt, 0,75 x 1,85 m
    p.place((0, 0.93, 0.115), rot(0, 5))
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.352, 0, 0), (0.055, 1.86, 0.038), "#7a5236", bevel=0.010, n=2)
        p.box("nussbaum", (0, s * 0.902, 0), (0.66, 0.055, 0.038), "#7a5236", bevel=0.010, n=2)
    p.box("matt", (0, 0, -0.012), (0.68, 1.78, 0.010), "#3a2a1e", bevel=0)
    spiegelflaeche(p, 0.327, 0.877, 0.004, 8)
    p.place()
    p.solid((0, 0.93, 0.08), (0.76, 1.86, 0.16))
    out.append(p)
    return out


ALL = [stangen, stapel, schuhe, zubehoer, puppen, kabine]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
