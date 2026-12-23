"""Blumenladen (Auftrag 64): Eimer voller Schnittblumen, Sträuße in Papier, Topfblumen, Stufenregal, Kränze, Werkzeug zum Binden."""
import math

import numpy as np

from shopretail_base import smooth, topf
from shopretail_kit import R, dreh, mix, rot, seed
from shopretail_mode import loft

GRUEN = ["#3f6b34", "#4f7d3c", "#5c8a4a", "#35592f"]


def richtung(d):
    """Drehung, die die Hochachse nach `d` legt."""
    d = np.asarray(d, float)
    d = d / np.linalg.norm(d)
    s = np.cross(d, (0, 0, 1.0))
    s /= max(np.linalg.norm(s), 1e-6)
    return np.column_stack([s, d, np.cross(s, d)])


def bluete(p, art, farbe, at, d=(0, 1, 0), s=1.0, turn=0.0):
    """Eine Blüte mit Mitte `at`, die nach `d` schaut."""
    t = richtung(d) @ rot(turn)
    p.place(tuple(at), t)
    p.wear, alt = 0.0, p.wear                                  # Blütenblätter haben keine abgestoßenen Kanten
    hell, dunkel = mix(farbe, "#ffffff", 0.28), mix(farbe, "#000000", 0.28)
    if art == "rose":
        p.lathe("blatt", [(0.006, -0.022), (0.020 * s, -0.010), (0.029 * s, 0.010), (0.033 * s, 0.018), (0.026 * s, 0.017), (0.023 * s, 0.010)], farbe, seg=7)
        p.lathe("blatt", [(0.022 * s, 0.006), (0.023 * s, 0.024), (0.017 * s, 0.023), (0.014 * s, 0.014)], mix(farbe, "#ffffff", 0.10), seg=6)
        p.lathe("blatt", [(0.013 * s, 0.012), (0.012 * s, 0.030), (0.004, 0.026), (0, 0.022)], dunkel, seg=5)
    elif art == "tulpe":
        p.lathe("blatt", [(0.004, -0.020), (0.018 * s, -0.012), (0.022 * s, 0.008), (0.018 * s, 0.028), (0.012 * s, 0.036), (0.010 * s, 0.020), (0, 0.012)], farbe, seg=6)
    elif art in ("gerbera", "sonne", "margerite"):
        r, n = {"gerbera": (0.042, 14), "sonne": (0.062, 16), "margerite": (0.027, 11)}[art]
        r *= s
        for lage in range(2 if art != "margerite" else 1):
            pos, tri = [], []
            for k in range(n):
                a = (k + 0.5 * lage) * math.tau / n
                q = r * (1 - 0.22 * lage)
                b = 0.75 * math.pi / n
                z = 0.004 + 0.004 * lage
                i = len(pos)
                pos += [(q * 0.28 * math.cos(a), z, q * 0.28 * math.sin(a)), (q * 0.72 * math.cos(a - b), z + 0.006, q * 0.72 * math.sin(a - b)), (q * math.cos(a), z - 0.001, q * math.sin(a)), (q * 0.72 * math.cos(a + b), z + 0.006, q * 0.72 * math.sin(a + b))]
                tri += [(i, i + 1, i + 2), (i, i + 2, i + 3)]
            p.add("blatt", pos, [(0, 1, 0)] * len(pos), tri, farbe if lage == 0 else hell)
            if lage == 0:
                p.add("blatt", np.array(pos) - (0, 0.0008, 0), [(0, -1, 0)] * len(pos), tri, dunkel)
        kern = {"gerbera": "#d8b040", "sonne": "#3a2414", "margerite": "#e0b030"}[art]
        p.lathe("matt", [(r * 0.36, 0.004), (r * 0.32, 0.014), (0, 0.018)], kern, seg=8)
    elif art == "nelke":
        p.blob("blatt", (0, 0.004, 0), (0.026 * s, 0.017 * s, 0.026 * s), farbe, seg=8, rings=4)
        for k in range(7):
            a = k * 0.9
            p.blob("blatt", (0.015 * s * math.cos(a), 0.012, 0.015 * s * math.sin(a)), (0.012 * s, 0.009 * s, 0.012 * s), hell if k % 2 else farbe, seg=5, rings=3)
    elif art == "lilie":
        for k in range(6):
            a = k * math.tau / 6
            c, q = math.cos(a), math.sin(a)
            p.blade((0.004 * c, 0, 0.004 * q), (0.058 * s * c, 0.030, 0.058 * s * q), 0.026 * s, farbe if k % 2 else hell, bend=0.016, fold=0.16, rows=3)
        for k in range(4):
            a = k * 1.6
            p.rod("matt", (0, 0.004, 0), (0.014 * math.cos(a), 0.034, 0.014 * math.sin(a)), 0.0016, "#c98a2a", sides=3)
    p.place()
    p.wear = alt


def strauch(p, art, farben, n, r0, y0, h, spreiz, rng, gruen=1.0, s=1.0):
    """`n` Stiele aus einem Eimer: Wurzelkreis r0 bei y0, Blüten in einer Kuppel der Höhe h."""
    for i in range(n):
        q = math.sqrt((i + 0.4) / n)
        a = i * 2.39996 + float(rng.uniform(-0.2, 0.2))
        fuss = np.array((r0 * 0.7 * q * math.cos(a), y0, r0 * 0.7 * q * math.sin(a)))
        kopf = np.array((spreiz * q * math.cos(a), y0 + h * (1.0 - 0.30 * q * q) + float(rng.uniform(-0.02, 0.02)), spreiz * q * math.sin(a)))
        d = kopf - fuss
        p.rod("blatt", tuple(fuss), tuple(kopf + d / np.linalg.norm(d) * 0.004), 0.0026, GRUEN[i % 4], sides=3)
        f = farben[int(rng.integers(0, len(farben)))]
        nach = d / np.linalg.norm(d) + np.array((0.5 * q * math.cos(a), 0, 0.5 * q * math.sin(a)))
        bluete(p, art, mix(f, "#ffffff", float(rng.uniform(0, 0.12))), kopf, nach, s * float(rng.uniform(0.9, 1.1)), float(rng.uniform(0, 360)))
    for i in range(int(n * gruen)):
        a = i * 2.39996 + 0.8
        q = 0.45 + 0.6 * float(rng.random())
        unten = (r0 * 0.7 * math.cos(a), y0, r0 * 0.7 * math.sin(a))
        oben = (spreiz * 1.12 * q * math.cos(a), y0 + h * float(rng.uniform(0.45, 0.88)), spreiz * 1.12 * q * math.sin(a))
        p.blade(unten, oben, float(rng.uniform(0.022, 0.036)), GRUEN[int(rng.integers(0, 4))], bend=0.05, fold=0.16, rows=3)


def eimer(p, farbe, r=0.105, h=0.25):
    p.lathe("stahl", [(0, 0.004), (r * 0.74, 0.004), (r * 0.76, 0.0), (r * 0.97, h - 0.008), (r * 1.03, h - 0.004), (r * 1.03, h + 0.003), (r * 0.95, h), (r * 0.90, h - 0.05)], farbe, seg=18)
    for y in (0.30, 0.72):
        q = r * (0.76 + 0.21 * y)
        p.lathe("stahl", [(q, h * y - 0.004), (q + 0.0035, h * y), (q, h * y + 0.004)], mix(farbe, "#ffffff", 0.15), seg=18)
    p.sheet_y("feucht", r * 0.91, h - 0.045, "#24302a", seg=14)


EIMER = [("rose", ["#a81e2c", "#8e1624"], 15, 0.40, 0.15), ("rose", ["#e8a0b0", "#f0c4cc"], 15, 0.40, 0.15), ("rose", ["#f0e6d4", "#f3efe2"], 14, 0.40, 0.15),
         ("tulpe", ["#d8a828", "#e2bc48", "#c94a38"], 20, 0.32, 0.14), ("tulpe", ["#7a4a92", "#c86a94"], 20, 0.32, 0.14), ("gerbera", ["#d8602c", "#e2a030", "#c83a4a"], 12, 0.36, 0.17),
         ("sonne", ["#e0a020", "#e8b438"], 7, 0.46, 0.15), ("nelke", ["#c84a70", "#e8a8bc", "#f0e8e4"], 16, 0.34, 0.15), ("lilie", ["#f0e8e2", "#e8b8c0"], 8, 0.42, 0.15), ("margerite", ["#f2efe4"], 24, 0.32, 0.17)]


def schnittblumen():
    out = []
    for i, (art, farben, n, h, sp) in enumerate(EIMER):
        p = R("blumeneimer_%d" % i, ao=0.05, worn=0.6, grime=0.05)
        eimer(p, ["#aeb4b4", "#9aa2a0", "#b6b2a6"][i % 3])
        strauch(p, art, farben, n, 0.09, 0.18, h, sp, seed("eimer%d" % i), 0.7 if art != "margerite" else 0.35)
        out.append(p)
    p = R("blumeneimer_gruen", ao=0.05, worn=0.6, grime=0.05)                      # Eukalyptus und Schleierkraut
    eimer(p, "#9aa2a0")
    rng = seed("gruen")
    for i in range(9):
        a, q = i * 2.4, 0.04 + 0.13 * math.sqrt((i + 0.5) / 9)
        kopf = np.array((q * math.cos(a), 0.18 + 0.46 - 0.6 * q, q * math.sin(a)))
        fuss = np.array((0.05 * math.cos(a), 0.18, 0.05 * math.sin(a)))
        p.rod("blatt", tuple(fuss), tuple(kopf), 0.0026, "#7a6a4a", sides=3)
        for k in range(8):
            m = fuss + (kopf - fuss) * (0.3 + 0.09 * k)
            b = k * 2.0 + i
            p.blade(tuple(m), tuple(m + np.array((0.040 * math.cos(b), 0.012, 0.040 * math.sin(b)))), 0.030, ["#7f9c8c", "#8fa898"][k % 2], bend=0.006, fold=0.05, rows=3, wide=0.5)
    out.append(p)
    return out


def strauss(p, art, farben, papier, rng, gemischt=()):
    """Gebundener Strauß in Papier, steht auf den Stielen."""
    n = 11
    ringe = []
    for y, r, w in ((0.0, 0.036, 0), (0.10, 0.030, 0.0), (0.13, 0.036, 0.1), (0.24, 0.088, 0.4), (0.33, 0.135, 1.0)):
        ringe.append([((r + 0.007 * w * math.cos(k * math.pi)) * math.cos(k * math.tau / 20), y + 0.018 * w * math.sin(k * 1.9), (r + 0.007 * w * math.cos(k * math.pi)) * math.sin(k * math.tau / 20)) for k in range(20)])
    loft(p, "karton", ringe, papier)
    innen = np.array(ringe)[2:] * np.array((0.97, 1, 0.97))
    g = innen.reshape(-1, 3)
    tri = []
    for i in range(2):
        for k in range(20):
            a, b = i * 20 + k, i * 20 + (k + 1) % 20
            tri += [(a, b, b + 20), (a, b + 20, a + 20)]
    p.add("karton", g, np.column_stack([-g[:, 0], np.full(len(g), 0.06), -g[:, 2]]), tri, mix(papier, "#000000", 0.2))
    p.lathe("stoff_fein", [(0.032, 0.095), (0.036, 0.100), (0.036, 0.120), (0.033, 0.126)], "#8a2f38", seg=12)
    arten = [art] + list(gemischt)
    for i in range(n):
        q = math.sqrt((i + 0.4) / n)
        a = i * 2.39996
        kopf = np.array((0.112 * q * math.cos(a), 0.40 - 0.075 * q * q, 0.112 * q * math.sin(a)))
        nach = (0.7 * q * math.cos(a), 1.0, 0.7 * q * math.sin(a))
        k = arten[i % len(arten)]
        bluete(p, k, farben[i % len(farben)], kopf, nach, 0.75 if k == "sonne" else 1.12, float(rng.uniform(0, 360)))
    for i in range(10):
        a = i * math.tau / 10 + 0.3
        p.blade((0.06 * math.cos(a), 0.25, 0.06 * math.sin(a)), (0.155 * math.cos(a), 0.385 + 0.02 * (i % 2), 0.155 * math.sin(a)), 0.04, GRUEN[i % 4], bend=0.02, fold=0.14, rows=3)


def straeusse():
    out = []
    arten = [("rose", ["#a81e2c", "#c24050", "#8e1624"], "#c9a884", ()), ("gerbera", ["#e2a030", "#d8602c", "#f0e6d4"], "#e8e0d0", ("rose", "margerite")),
             ("rose", ["#f0e6d4", "#e8a0b0", "#f0c4cc"], "#5a6a5a", ("nelke",)), ("sonne", ["#e0a020", "#f2efe4", "#c94a38"], "#c9a884", ("margerite", "nelke"))]
    for i, (art, farben, papier, mehr) in enumerate(arten):
        p = R("strauss_%d" % i, ao=0.05, worn=0.2, grime=0.0)
        strauss(p, art, farben, papier, seed("strauss%d" % i), mehr)
        out.append(p)
    p = R("strauss_vase", ao=0.05, worn=0.2, grime=0.0)
    p.lathe("keramik", [(0.045, 0), (0.050, 0.006), (0.078, 0.07), (0.070, 0.14), (0.040, 0.20), (0.046, 0.225), (0.040, 0.225), (0.034, 0.20)], "#5a7480", seg=22)
    strauch(p, "nelke", ["#e8a8bc", "#f0e8e4", "#c84a70"], 9, 0.03, 0.20, 0.26, 0.14, seed("vase"), 0.8)
    strauch(p, "rose", ["#f0e6d4", "#d8602c"], 5, 0.03, 0.20, 0.30, 0.09, seed("vase2"), 0.4)
    out.append(p)
    return out


def topfpflanze(p, art, x, z, topffarbe, rng, y=0.0):
    r, h = 0.058, 0.10
    c = (x, y, z)
    p.lathe("matt" if topffarbe == "ton" else "keramik", [(r * 0.70, 0.0), (r * 0.93, h * 0.74), (r * 1.06, h * 0.75), (r * 1.08, h), (r * 0.95, h), (r * 0.90, h * 0.86)], "#b06a44" if topffarbe == "ton" else topffarbe, seg=14, center=c)
    p.lathe("karton", [(r * 0.94, h * 0.86), (r * 0.94, h * 0.9), (0, h * 0.92)], "#33261b", seg=10, center=c)
    p.place(c)
    if art == "veilchen":
        for i in range(10):
            a = i * 2.4
            p.blade((0.012 * math.cos(a), h * 0.9, 0.012 * math.sin(a)), (0.085 * math.cos(a), h + 0.012 + 0.01 * (i % 3), 0.085 * math.sin(a)), 0.05, GRUEN[i % 4], bend=0.02, fold=0.1, rows=3, wide=0.55)
        p.place()
        for i in range(7):
            a, q = i * 2.4, 0.012 + 0.010 * (i % 4)
            p.rod("blatt", (x, y + h * 0.9, z), (x + q * math.cos(a) * 1.4, y + h + 0.045 + 0.008 * (i % 2), z + q * math.sin(a) * 1.4), 0.0018, GRUEN[1], sides=3)
            bluete(p, "margerite", ["#6a4a9a", "#8a5ab0"][i % 2], (x + q * math.cos(a) * 1.4, y + h + 0.045 + 0.008 * (i % 2), z + q * math.sin(a) * 1.4), (0.6 * math.cos(a), 1, 0.6 * math.sin(a)), 0.8)
    elif art == "orchidee":
        for i in range(5):
            a = i * 1.3
            p.blade((0.008 * math.cos(a), h * 0.9, 0.008 * math.sin(a)), (0.12 * math.cos(a), h + 0.03, 0.12 * math.sin(a)), 0.045, GRUEN[3 if i % 2 else 0], bend=0.03, fold=0.14, rows=4, wide=0.6)
        pts = smooth([(0, h * 0.9, 0), (0.01, h + 0.18, 0.005), (0.03, h + 0.32, 0.02), (0.09, h + 0.39, 0.05), (0.15, h + 0.37, 0.07)], 3)
        p.tube("blatt", pts, 0.0030, "#5c7a3c", sides=4)
        p.rod("eiche", (-0.008, h * 0.9, 0), (0.024, h + 0.31, 0.014), 0.0026, "#a88a5a", sides=4)
        p.place()
        farbe = ["#e8dce4", "#c05a94"][int(rng.integers(0, 2))]
        for i in range(6):
            q = np.array(pts[len(pts) - 1 - i]) + np.array((x, y, z))
            for k in range(5):
                a = k * math.tau / 5 + 0.3
                p.place(tuple(q + (0, -0.012, 0.012)), rot(20 * (i % 3 - 1), -78) @ rot(0))
                p.blade((0, 0, 0), (0.030 * math.cos(a), 0.004, 0.030 * math.sin(a)), 0.030, farbe, bend=0.0, fold=0.06, rows=3, wide=0.6)
            p.blob("blatt", (0, 0.006, 0), (0.007, 0.007, 0.009), "#a83a6a", seg=5, rings=3)
            p.place()
    elif art == "sukkulente":
        for lage in range(4):
            for i in range(9 - lage):
                a = i * math.tau / (9 - lage) + lage * 0.35
                q = 0.062 - lage * 0.013
                p.blade((0.006 * math.cos(a), h * 0.92 + lage * 0.006, 0.006 * math.sin(a)), (q * math.cos(a), h + 0.012 + lage * 0.015, q * math.sin(a)), 0.026, ["#7fa08a", "#90b09a", "#a0bca4", "#b8c8ac"][lage], bend=-0.006, fold=0.2, rows=3, wide=0.65)
    elif art == "farn":
        for i in range(13):
            a = i * 2.4
            q = 0.12 + 0.05 * float(rng.random())
            p.blade((0.01 * math.cos(a), h * 0.9, 0.01 * math.sin(a)), (q * math.cos(a), h + 0.10 * float(rng.uniform(0.5, 1.1)), q * math.sin(a)), 0.032, ["#5c9a4a", "#4f8a40", "#6aa858"][i % 3], bend=0.05, fold=0.08, rows=4)
    else:                                                                             # Kalanchoe: dichte Blütendolden
        for i in range(8):
            a = i * 2.4
            p.blade((0.012 * math.cos(a), h * 0.9, 0.012 * math.sin(a)), (0.075 * math.cos(a), h + 0.045, 0.075 * math.sin(a)), 0.045, GRUEN[i % 4], bend=0.012, fold=0.1, rows=3, wide=0.6)
        f = ["#d8502c", "#e0a030", "#c83a5a"][int(rng.integers(0, 3))]
        for i in range(12):
            a, q = i * 2.4, 0.055 * math.sqrt((i + 0.5) / 12)
            p.rod("blatt", (0, h * 0.9, 0), (q * math.cos(a), h + 0.093 - 5 * q * q, q * math.sin(a)), 0.0018, GRUEN[1], sides=3)
            p.blob("blatt", (q * math.cos(a), h + 0.095 - 5 * q * q, q * math.sin(a)), (0.015, 0.009, 0.015), mix(f, "#ffffff", 0.14 * (i % 2)), seg=6, rings=3)
    p.place()


def toepfe():
    out = []
    satz = [["veilchen", "kalanchoe", "sukkulente", "farn", "kalanchoe"], ["farn", "sukkulente", "veilchen", "sukkulente", "farn"], ["kalanchoe", "veilchen", "farn", "kalanchoe", "sukkulente"]]
    farben = ["ton", "#e6e0d2", "#6f8a90", "ton", "#c9b48a"]
    for j, arten in enumerate(satz):                                                  # eine Regalreihe, 1 m, Tiefe 0,24
        p = R("topfreihe_%d" % j, ground=False, ao=0.05, worn=0.4, grime=0.05)
        rng = seed("topfreihe%d" % j)
        for i, art in enumerate(arten):
            topfpflanze(p, art, -0.39 + i * 0.195 + float(rng.uniform(-0.01, 0.01)), 0.12, farben[(i + j * 2) % 5], rng)
        out.append(p)
    for i, art in enumerate(("orchidee", "orchidee", "veilchen", "sukkulente", "kalanchoe", "farn")):
        p = R("topf_%d" % i, ao=0.05, worn=0.4, grime=0.05)
        topfpflanze(p, art, 0, 0, ["#e6e0d2", "#33383c", "ton", "#6f8a90", "ton", "#c9b48a"][i], seed("topf%d" % (i + 3)))
        out.append(p)
    p = R("tontoepfe", ao=0.08, worn=0.8, grime=0.12)                                  # ineinander gestapelt, einer liegt
    for i in range(5):
        p.lathe("terrakotta", [(0.075, 0.0), (0.10, 0.135), (0.114, 0.137), (0.116, 0.18), (0.103, 0.18), (0.098, 0.155)], ["#b06a44", "#a8623e", "#b87450"][i % 3], seg=18, center=(0, i * 0.052, 0))
    p.lathe("matt", [(0.105, 0.345), (0.10, 0.35), (0, 0.35)], "#2a1a10", seg=14)
    p.lathe("terrakotta", [(0, 0.004), (0.050, 0.0), (0.070, 0.09), (0.080, 0.092), (0.082, 0.125), (0.072, 0.125), (0.066, 0.09), (0.046, 0.01), (0, 0.012)], "#b06a44", seg=16, at=(0.17, 0.081, 0.10), turn=dreh(math.pi / 2 - 0.03, 0.8, 0))
    p.solid((0, 0.2, 0), (0.24, 0.4, 0.24))
    out.append(p)
    return out


def laden():
    out = []
    p = R("blumentreppe", worn=1.0, grime=0.16, ao=0.14)                               # Stufenregal aus altem Holz, 1,1 m breit, drei Stufen
    w = 1.10
    for i in range(3):
        y, z = 0.62 - i * 0.24, 0.13 + i * 0.25
        for k in range(2):
            p.b("altholz", 0, y - 0.028, z - 0.063 + k * 0.126, w, 0.028, 0.120, ["#8a6a48", "#7d5f40"][(i + k) % 2], bevel=0.004)
        p.b("altholz", 0, y - 0.105, z + 0.114, w - 0.02, 0.079, 0.018, "#6f5438", bevel=0.003)
        p.marks["stufe%d" % i] = (0, y, z)
    for s in (-1, 1):
        x = s * (w / 2 - 0.04)
        for i in range(3):
            y, z = 0.62 - i * 0.24, 0.13 + i * 0.25
            for q in (-0.09, 0.09):
                p.b("altholz", x, 0, z + q, 0.034, y - 0.028, 0.034, "#6a4f34", bevel=0.003)
        p.b("altholz", x, 0.05, 0.38, 0.026, 0.06, 0.72, "#6a4f34", bevel=0.003)
    p.solid((0, 0.31, 0.13), (w, 0.62, 0.26))
    p.solid((0, 0.19, 0.38), (w, 0.38, 0.26))
    p.solid((0, 0.07, 0.63), (w, 0.14, 0.26))
    out.append(p)
    p = R("holzkiste", worn=1.0, grime=0.12, ao=0.12)                                  # Obstkiste, 0,5 x 0,34 x 0,28
    for k in range(3):
        for s in (-1, 1):
            p.b("kiefer", 0, 0.012 + k * 0.093, s * 0.162, 0.50, 0.080, 0.010, ["#b89468", "#a8845a", "#c0a078"][(k + s) % 3], bevel=0.002)
            p.b("kiefer", s * 0.245, 0.012 + k * 0.093, 0, 0.010, 0.080, 0.314, ["#a8845a", "#b89468"][k % 2], bevel=0.002)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.b("kiefer", sx * 0.226, 0, sz * 0.142, 0.030, 0.29, 0.030, "#8a6a44", bevel=0.003)
    p.b("kiefer", 0, 0.006, 0, 0.48, 0.008, 0.31, "#7a5c3a", n=0)
    p.solid((0, 0.145, 0), (0.5, 0.29, 0.34))
    p.marks["oben"] = (0, 0.29, 0)
    out.append(p)
    for i, (dekor, f) in enumerate((("nelke", "#a83040"), ("margerite", "#f0ece0"))):
        p = R("kranz_%d" % i, ground=False, ao=0.05, worn=0.2, grime=0.0)
        rng = seed("kranz%d" % i)
        ring = [(0.165 * math.cos(a), 0.165 * math.sin(a), 0.040) for a in np.linspace(0, math.tau, 17)]
        p.tube("geflecht", ring, 0.030, "#6a4f34", sides=6)
        for k in range(64):
            a = k * math.tau / 64
            b = k * 2.1
            m = np.array((0.165 * math.cos(a), 0.165 * math.sin(a), 0.042))
            o = np.array((math.cos(a) * math.cos(b), math.sin(a) * math.cos(b), abs(math.sin(b)) * 0.9))
            tan = np.array((-math.sin(a), math.cos(a), 0))
            p.blade(tuple(m + o * 0.018), tuple(m + o * 0.060 + tan * 0.050), 0.030, ["#4a6a44", "#5c7a50", "#7f9c7c"][k % 3], bend=0.004, fold=0.12, rows=3)
        for k in range(7):
            a = k * math.tau / 7 + 0.2
            bluete(p, dekor, f, (0.165 * math.cos(a), 0.165 * math.sin(a), 0.082), (0.2 * math.cos(a), 0.2 * math.sin(a), 1), 1.1, k * 40)
        for s in (-1, 1):                                                              # Schleife
            p.tube("stoff_fein", smooth([(0, -0.170, 0.080), (s * 0.045, -0.145, 0.092), (s * 0.055, -0.180, 0.092), (0, -0.172, 0.082)], 3), 0.007, "#c9b48a" if i else "#e6dcc4", sides=5)
            p.box("stoff_fein", (s * 0.018, -0.225, 0.078), (0.018, 0.10, 0.003), "#c9b48a" if i else "#e6dcc4", bevel=0, turn=rot(0, 0, s * 9))
        out.append(p)
    p = R("bandrollen", worn=0.4, ao=0.05, grime=0.0)                                  # Bänder auf einem Ständer
    for s in (-1, 1):
        p.b("eiche", s * 0.24, 0, 0, 0.016, 0.20, 0.11, "#b98d5c", bevel=0.004)
    p.b("eiche", 0, 0, 0, 0.47, 0.014, 0.12, "#b98d5c", bevel=0.003)
    p.rod("eiche", (-0.24, 0.135, 0), (0.24, 0.135, 0), 0.007, "#a87b4e", sides=8)
    for i, c in enumerate(("#a83040", "#e6dcc4", "#4a6a54", "#d8a0ac", "#c9a052", "#3a4a6a")):
        x = -0.185 + i * 0.074
        for q in (-1, 1):
            p.lathe("karton", [(0.056, 0), (0.056, 0.002), (0.006, 0.002)], "#e8e0d0", at=(x + q * 0.026, 0.135, 0), turn=rot(0, 0, -90 * q), seg=16)
        p.lathe("stoff_fein", [(0.046 - 0.004 * (i % 3), -0.025), (0.046 - 0.004 * (i % 3), 0.025)], c, at=(x, 0.135, 0), turn=rot(0, 0, 90), seg=16)
        p.box("stoff_fein", (x, 0.09, 0.046 - 0.004 * (i % 3)), (0.040, 0.10, 0.0012), c, bevel=0)
    out.append(p)
    p = R("papierabroller", worn=0.6, ao=0.06, grime=0.05)                              # Packpapier an Abreißkante, 0,6 m
    for s in (-1, 1):
        p.b("eisen", s * 0.32, 0, 0, 0.010, 0.17, 0.14, "#2a2b2d", bevel=0.002)
    p.lathe("karton", [(0.0, -0.318), (0.012, -0.318), (0.012, -0.30), (0.062, -0.30), (0.062, 0.30), (0.012, 0.30), (0.012, 0.318), (0, 0.318)], "#c9a884", at=(0, 0.095, 0), turn=rot(0, 0, 90), seg=22)
    p.b("eisen", 0, 0.018, 0.078, 0.63, 0.006, 0.020, "#2a2b2d", bevel=0.001)
    p.box("karton", (0, 0.024, 0.15), (0.595, 0.0012, 0.17), "#c9a884", bevel=0)
    p.box("karton", (0, 0.045, 0.064), (0.595, 0.055, 0.0012), "#c9a884", bevel=0)
    out.append(p)
    p = R("bindeplatz", worn=0.5, ao=0.02, grime=0.0, ground=False)                                   # Schere, Messer, Bast und Schnittreste
    rng = seed("reste")
    for s in (-1, 1):
        p.place((-0.06, 0.007 + 0.002 * s, 0.02), rot(24 + s * 9))
        p.b("stahl", 0, 0, -0.075, 0.012, 0.003, 0.09, "#c4c9cc", n=0)
        p.tube("plastik", smooth([(0, 0.0015, -0.03), (s * 0.012, 0.0015, 0.02), (s * 0.028, 0.0015, 0.05), (s * 0.022, 0.0015, 0.085), (s * 0.004, 0.0015, 0.070), (0, 0.0015, 0.02)], 3), 0.0055, "#c8402e", sides=6)
    p.place()
    p.lathe("geflecht", [(0.012, 0.0), (0.045, 0.004), (0.050, 0.022), (0.045, 0.042), (0.012, 0.046)], "#c9b07a", seg=14, center=(0.13, 0, -0.05))
    for i in range(16):
        x, z, a = float(rng.uniform(-0.24, 0.26)), float(rng.uniform(-0.12, 0.13)), float(rng.uniform(0, 6.28))
        if i % 3 == 0:
            p.rod("blatt", (x, 0.003, z), (x + 0.07 * math.cos(a), 0.004, z + 0.07 * math.sin(a)), 0.0026, "#5c8a4a", sides=4)
        else:
            p.blade((x, 0.002, z), (x + 0.05 * math.cos(a), 0.006, z + 0.05 * math.sin(a)), 0.022, GRUEN[i % 4], bend=-0.004, fold=0.1, rows=3)
    out.append(p)
    p = R("giesskanne", worn=0.8, ao=0.08, grime=0.08)
    c = "#8fa09a"
    p.lathe("stahl", [(0, 0.004), (0.095, 0.0), (0.100, 0.006), (0.104, 0.19), (0.098, 0.21), (0.070, 0.235), (0.066, 0.235), (0.060, 0.20)], c, seg=22)
    p.tube("stahl", [(0.09, 0.05, 0), (0.18, 0.13, 0), (0.28, 0.255, 0)], [0.022, 0.016, 0.013], c, sides=10)
    p.lathe("stahl", [(0.013, 0), (0.034, 0.030), (0.036, 0.036), (0, 0.042)], c, at=(0.275, 0.25, 0), turn=rot(0, 0, -40), seg=14)
    p.tube("stahl", smooth([(-0.10, 0.06, 0), (-0.185, 0.13, 0), (-0.14, 0.27, 0), (0.0, 0.31, 0), (0.06, 0.235, 0)], 4), 0.008, c, sides=7)
    out.append(p)
    p = R("erdsaecke", worn=0.4, ao=0.08, grime=0.05)
    for i in range(3):
        p.place((0.012 * (i - 1), 0.062 + i * 0.115, 0.008 * (1 - i)), rot(3 * (i - 1)))
        p.rbox("plastik", (0, 0, 0), (0.56, 0.125, 0.36), ["#4a6a3c", "#54764a", "#4a6a3c"][i], bevel=0.055, n=3)
        p.b("papier", 0, -0.035, 0.1805, 0.24, 0.060, 0.0006, "#efe6cc", n=0)
        p.b("matt", 0, -0.014, 0.1812, 0.17, 0.016, 0.0004, "#5a3a20", n=0)
    p.place()
    p.solid((0, 0.18, 0), (0.56, 0.36, 0.36))
    out.append(p)
    return out


ALL = [schnittblumen, straeusse, toepfe, laden]
