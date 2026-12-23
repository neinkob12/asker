"""Waschsalon und Friseur (Auftrag 64): Frontlader mit Lochtrommel, Trockner, Wäsche, Automaten; Frisierstühle, Spiegelplätze, Waschsessel, Pflege."""
import math

import numpy as np
from shapely.geometry import box as rect
from shapely.ops import unary_union

import shopkit
from shopretail_base import OAK, WALNUT, polster, smooth, wall
from shopretail_dock import Angedockt
from shopretail_kit import R, disc, dreh, mix, rot, rrect, seed

WEISS, CHROM, STAHL = "#e2e2dc", "#b4b9bd", "#a9aeb2"


# ------------------------------------------------------------------------------------------------ Helfer (auch für shopretail_technik)
def innenrohr(p, cell, r, z0, z1, seg=28, c=(0, 0), wdh=1):
    """Innenwand eines Rohrs entlang z mit Bild; das Bild läuft `wdh`-mal herum, seine Oberkante liegt bei z1."""
    lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
    for k in range(seg):
        a, b = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
        ua, ub = (k * wdh / seg) % 1.0, (k * wdh / seg) % 1.0 + wdh / seg
        q = [(c[0] + r * math.cos(t), c[1] + r * math.sin(t), z) for t, z in ((a, z0), (b, z0), (b, z1), (a, z1))]
        n = [(-math.cos(t), -math.sin(t), 0) for t in (a, b, b, a)]
        uv = [(u0 + uw * ua, v0 + vh), (u0 + uw * ub, v0 + vh), (u0 + uw * ub, v0), (u0 + uw * ua, v0)]
        p.add("bild", q, n, [(0, 1, 2), (0, 2, 3)], (1, 1, 1), uv=uv, layer=lay)


def netz(p, mat, pos, nu, nv, color, zu=False):
    """Fläche aus einem Gitter von nu x nv Punkten (Reihe für Reihe), Normalen gerechnet, nach außen vom Mittelpunkt."""
    pos = np.asarray(pos, float)
    tri = []
    for i in range(nv - 1):
        for k in range(nu if zu else nu - 1):
            a, b = i * nu + k, i * nu + (k + 1) % nu
            tri += [(a, b, b + nu), (a + nu, a, b + nu)]
    tri = np.array(tri)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    n = np.zeros_like(pos)
    for k in range(3):
        np.add.at(n, tri[:, k], g)
    if (n * (pos - pos.mean(axis=0))).sum() < 0:
        n = -n
    p.add(mat, pos, n, tri, color)


def knaeuel(p, c, rad, color, key, seg=22, rings=9, mat="stoff_fein", tief=0.62):
    """Zerknülltes Wäschestück: Kuppel mit scharfen Graten und Tälern, unten offen."""
    r = seed(p.name + key)
    w = [(r.normal(size=3) * q, float(r.uniform(0, 6.28))) for q in (1.1, 1.7, 2.6, 3.2)]
    pos, col = [], []
    base = np.array(shopkit.srgb(color))
    for i in range(rings):
        ph = math.pi * 0.58 * i / (rings - 1)
        for k in range(seg):
            th = 2 * math.pi * k / seg + 0.35 * i
            d = np.array([math.sin(ph) * math.sin(th), math.cos(ph), math.sin(ph) * math.cos(th)])
            g = [1 - abs(math.sin(float(d @ v) + o + 0.6 * math.sin(float(d[::-1] @ v)))) for v, o in w]
            f = max(g[0], g[1]) * 0.55 + g[2] * 0.25 + g[3] * 0.20
            pos.append(np.asarray(c, float) + d * rad * (1.12 - tief + tief * f))
            col.append(np.clip(base * (0.52 + 0.62 * f), 0, 1))
    netz(p, mat, pos, seg, rings, np.array(col), zu=True)


def gefaltet(p, x, y, z, w, d, h, color, turn=0.0, lagen=2, mat="stoff"):
    """Zusammengelegtes Stück: runder Falz vorn, darunter Lagen."""
    keep = (np.array(p.at), np.array(p.turn))
    p.place(keep[0] + keep[1] @ np.array((x, y, z)), keep[1] @ dreh(0, turn, 0))
    t = h / lagen
    for q in range(lagen):
        prof = [(-d / 2, 0.001)] + [(d / 2 - t / 2 + math.sin(a) * t / 2, t / 2 - math.cos(a) * t / 2) for a in np.linspace(0.15, math.pi - 0.15, 5)] + [(-d / 2, t - 0.001)]
        pos, nrm, tri = [], [], []
        for s in (-1, 1):
            for zz, yy in prof:
                pos.append((s * w / 2, q * t + yy, zz))
        m = len(prof)
        for k in range(m - 1):
            tri += [(k, m + k, m + k + 1), (k, m + k + 1, k + 1)]
        nrm = [(0, (yy - t / 2) / t * 2, max(0.0, (zz - d / 2 + t / 2) / t * 2)) if zz > -d / 2 + 0.001 else (0, 1 if yy > t / 2 else -1, 0) for _ in (0, 1) for zz, yy in prof]
        p.add(mat, pos, nrm, tri, mix(color, "#000000", 0.05 * (q % 2)))
        for s in (-1, 1):
            c = [(s * w / 2, q * t + yy, zz) for zz, yy in prof]
            p.add(mat, c, [(s, 0, 0)] * m, [(0, k, k + 1) for k in range(1, m - 1)], mix(color, "#000000", 0.14))
    p.place(*keep)


def rolle(p, at, r=0.045, turn=0.0):
    """Lenkrolle: Gabel und Gummirad, Achse quer; `at` = Punkt am Boden."""
    x, y, z = at
    t = rot(math.degrees(turn))
    p.lathe("gummi", [(0, -0.012), (r * 0.9, -0.012), (r, -0.006), (r, 0.006), (r * 0.9, 0.012), (0, 0.012)], "#26272a", at=(x, y + r, z), turn=t @ rot(0, 0, 90), seg=14)
    for s in (-1, 1):
        p.box("stahl", tuple(np.array((x, y + r * 1.35, z)) + t @ (s * 0.017, 0, 0)), (0.003, r * 1.7, r * 0.7), STAHL, n=0, turn=t)
    p.b("stahl", x, y + r * 2.1, z, 0.044, 0.006, 0.044, STAHL, n=0)
    p.b("stahl", x, y + r * 2.1, z, 0.014, 0.034, 0.014, STAHL, n=0)


def knopf(p, x, y, z, r, d, color, strich="#ffffff", mat="plastik", seg=18, dreh_=30):
    """Drehknopf an einer Front (Achse z) mit Rändel und Strich."""
    p.lathe(mat, [(r * 1.12, 0), (r * 1.12, d * 0.22), (r, d * 0.30), (r * 0.94, d * 0.94), (r * 0.8, d), (0, d)], color, seg=seg, axis="z", center=(x, y, z))
    p.box("matt", tuple(np.array((x, y, z + d + 0.0004)) + rot(0, 0, dreh_) @ (0, r * 0.5, 0)), (r * 0.14, r * 0.7, 0.0008), strich, n=0, turn=rot(0, 0, dreh_))


# ------------------------------------------------------------------------------------------------ Waschsalon
def waschmaschine():
    """Gewerblicher Frontlader, 68 x 106 x 70 cm. Hinten z = 0, Tür offen sichtbar mit Trommel; Wäsche steckt extra darin („trommelwaesche“)."""
    p = R("waschmaschine", worn=0.45, grime=0.12, ao=0.16)
    w, h, d, cy, ri = 0.68, 1.06, 0.70, 0.475, 0.205
    p.b("altblech", 0, 0, d / 2 - 0.015, w - 0.03, 0.075, d - 0.05, "#4a4e52", bevel=0.004)
    for s in (-1, 1):
        p.b("lack", s * (w / 2 - 0.009), 0.07, d / 2, 0.018, h - 0.085, d - 0.002, WEISS, bevel=0.007)
    p.b("lack", 0, h - 0.028, d / 2, w, 0.028, d + 0.006, "#e6e6e0", bevel=0.008)
    p.b("altblech", 0, 0.07, 0.008, w - 0.03, h - 0.1, 0.012, "#9a9c9a", n=0)
    front = rect(-w / 2 + 0.016, 0.075, w / 2 - 0.016, 0.845).difference(disc(ri + 0.012, 36, (0, cy)))
    p.plate("lack", front, d - 0.018, d, WEISS, bevel=0.004)
    # Trommel
    p.place((0, cy, 0))
    innenrohr(p, "wm_trommel", ri - 0.004, 0.28, d - 0.055, seg=26)
    p.round_label("wm_boden", ri - 0.002, 0.281, seg=30, part=0.98)
    for k in range(3):                                            # Mitnehmer
        a = math.radians(30 + 120 * k)
        p.box("stahl", (math.cos(a) * (ri - 0.022), math.sin(a) * (ri - 0.022), 0.45), (0.045, 0.026, 0.33), "#b6bbbf", bevel=0.010, turn=rot(0, 0, math.degrees(a)))
    p.lathe("gummi", [(ri + 0.0135, d - 0.012), (ri - 0.022, d - 0.045), (ri - 0.026, d - 0.058), (ri - 0.0035, d - 0.072)][::-1], "#3a3d40", seg=30, axis="z")
    # Tür: Metallring, Glas nach innen gewölbt, Scharnier links, Griff rechts
    p.lathe("chrom", [(0.170, d - 0.0005), (0.172, d + 0.020), (0.182, d + 0.032), (0.205, d + 0.034), (0.228, d + 0.024), (0.235, d - 0.0005)][::-1], CHROM, seg=30, axis="z")
    p.lathe("gummi", [(0.160, d + 0.002), (0.171, d + 0.016)], "#26282a", seg=28, axis="z")
    p.alpha = 0.16
    p.lathe("glas", [(0.168, d + 0.012), (0.150, d - 0.012), (0.095, d - 0.040), (0, d - 0.048)], "#dfeef2", seg=24, axis="z", crease=80)
    for y in (-0.055, 0.055):
        p.lathe("chrom", [(0.011, -0.026), (0.011, 0.026), (0, 0.026)], "#b4b9bd", at=(-0.246, y, d + 0.016), seg=12)
        p.box("stahl", (-0.262, y, d + 0.006), (0.034, 0.044, 0.010), "#b4b9bd", bevel=0.003)
    p.box("plastik", (0.232, 0, d + 0.030), (0.030, 0.120, 0.026), "#2b2e31", bevel=0.008)
    p.box("matt", (0.205, 0, d + 0.0345), (0.030, 0.052, 0.004), "#2b2e31", bevel=0.001)
    p.place()
    # Bedienfeld
    p.box("plastik", (0, 0.938, d - 0.004), (w - 0.036, 0.166, 0.020), "#1d262e", bevel=0.005)
    p.label("wm_feld", (0, 0.938, d + 0.0064), (w - 0.05, 0.135))
    sx = (w - 0.05) / 560
    px = lambda u: (u - 280) * sx
    py = lambda v: 0.938 + (60 - v) * 0.135 / 120
    knopf(p, px(300), py(64), d + 0.0065, 0.029, 0.026, "#c9ccce", "#c8402a", mat="alu", seg=22, dreh_=-40)
    for k in range(4):
        p.lathe("plastik", [(0.0105, 0), (0.0105, 0.006), (0.0085, 0.008), (0, 0.008)], ["#4aa858", "#c9ccce", "#c9ccce", "#d08a30"][k], seg=12, axis="z", center=(px(386 + k * 32), py(66), d + 0.0065))
    p.glow = 1.6
    p.box("licht", (px(434), py(44), d + 0.0068), (0.075, 0.011, 0.001), "#6ae07a", n=0)
    p.glow = 0.0
    p.box("chrom", (px(532), py(68), d + 0.010), (0.040, 0.070, 0.008), CHROM, bevel=0.003)
    p.box("matt", (px(532), py(60), d + 0.0143), (0.005, 0.030, 0.001), "#0c0d0e", n=0)
    p.box("matt", (px(532), py(94), d + 0.0143), (0.022, 0.012, 0.001), "#0c0d0e", n=0)
    p.box("plastik", (px(84), py(74), d + 0.010), (0.150, 0.066, 0.010), "#dcdcd6", bevel=0.004)       # Waschmittelfach
    p.box("matt", (px(84), py(92), d + 0.0154), (0.080, 0.012, 0.001), "#2a2d30", n=0)
    p.wear = 0.9
    p.box("stahl", (0.23, 0.13, d + 0.002), (0.13, 0.075, 0.004), "#c2c6c8", bevel=0.002)              # Flusenklappe
    p.screw((0.18, 0.13, d + 0.004), 0.005)
    p.solid((0, h / 2, d / 2), (w, h, d))
    return p


def trommelwaesche():
    """Wäsche unten in der Trommel; das große Stück ist färbbar. Lage wie die Waschmaschine."""
    out = []
    for i in range(2):
        p = R("trommelwaesche_%d" % i, ground=False, grime=0.0, ao=0.12)
        cols = (("#e6e2d8", "#35507a"), ("#d8b25a", "#e9e5dc"))[i]
        p.tint = True
        knaeuel(p, (-0.04, 0.308, 0.50), (0.125, 0.115, 0.13), "#ffffff", "a", 16, 8)
        p.tint = False
        knaeuel(p, (0.075, 0.308, 0.53), (0.095, 0.080, 0.10), cols[0], "b", 15, 7)
        knaeuel(p, (0.03, 0.338, 0.40), (0.11, 0.115, 0.10), cols[1], "c", 15, 7)
        out.append(p)
    return out


def trockner():
    """Trockner 68 x 92 x 64 cm, wird zu zweit gestapelt. Große Tür mit Rauchglas, Feld oben, Flusenschublade."""
    p = R("trockner", worn=0.42, grime=0.10, ao=0.15)
    w, h, d, cy, ri = 0.68, 0.915, 0.64, 0.415, 0.225
    for s in (-1, 1):
        p.b("lack", s * (w / 2 - 0.009), 0, d / 2, 0.018, h, d - 0.002, "#d9d7ce", bevel=0.006)
    p.b("altblech", 0, h - 0.02, d / 2, w - 0.034, 0.02, d - 0.004, "#d9d7ce", bevel=0.003)
    p.plate("lack", rect(-w / 2 + 0.016, 0.0, w / 2 - 0.016, 0.735).difference(disc(ri, 36, (0, cy))), d - 0.016, d, "#dedcd3", bevel=0.004)
    p.place((0, cy, 0))
    innenrohr(p, "wm_trommel", ri + 0.004, 0.22, d - 0.016, seg=30)
    p.round_label("wm_boden", ri + 0.006, 0.221, seg=30, part=0.98)
    p.lathe("lack", [(0.186, d + 0.003), (0.190, d + 0.024), (0.204, d + 0.032), (0.250, d + 0.028), (0.258, d + 0.018), (0.258, d + 0.001)][::-1], "#c8ccce", seg=30, axis="z")
    p.lathe("gummi", [(0.178, d + 0.010), (0.190, d + 0.022)], "#1e2022", seg=28, axis="z")
    p.alpha = 0.34
    p.lathe("glas", [(0.188, d + 0.018), (0.12, d + 0.022), (0, d + 0.024)], "#5a5348", seg=24, axis="z", crease=80)
    for y in (-0.07, 0.07):
        p.box("stahl", (0.262, y, d + 0.012), (0.030, 0.050, 0.020), "#b4b9bd", bevel=0.004)
    p.tube("chrom", smooth([(-0.222, 0.075, d + 0.026), (-0.228, 0.060, d + 0.056), (-0.228, -0.060, d + 0.056), (-0.222, -0.075, d + 0.026)], 3), 0.008, CHROM, sides=8)
    p.place()
    p.box("plastik", (0, 0.822, d - 0.002), (w - 0.036, 0.158, 0.018), "#bdbab0", bevel=0.005)
    p.label("tr_feld", (0, 0.822, d + 0.0074), (w - 0.05, 0.135))
    sx = (w - 0.05) / 560
    px = lambda u: (u - 280) * sx
    py = lambda v: 0.822 + (60 - v) * 0.135 / 120
    for k in range(3):
        p.lathe("plastik", [(0.0135, 0), (0.0135, 0.008), (0.011, 0.010), (0, 0.010)], ["#c8482a", "#e0a030", "#e8e6de"][k], seg=14, axis="z", center=(px(210 + k * 56), py(44), d + 0.0075))
    knopf(p, px(408), py(52), d + 0.0075, 0.024, 0.024, "#33373b", "#f0f0ea", dreh_=50)
    p.box("chrom", (px(500), py(66), d + 0.011), (0.040, 0.056, 0.008), CHROM, bevel=0.003)
    p.box("matt", (px(500), py(62), d + 0.0153), (0.005, 0.028, 0.001), "#0c0d0e", n=0)
    p.box("altblech", (0, 0.082, d + 0.004), (0.40, 0.085, 0.010), "#cfcdc4", bevel=0.004)
    p.box("matt", (0, 0.105, d + 0.0094), (0.12, 0.014, 0.001), "#2a2d30", n=0)
    p.solid((0, h / 2, d / 2), (w, h, d))
    return p


def nummern():
    out = []
    for k in range(10):
        p = wall("schild_nr_%d" % k, worn=0.2, ao=0)
        p.lathe("plastik", [(0.034, 0), (0.034, 0.002), (0, 0.002)], "#f2f0e8", seg=18, axis="z")
        a = [2 * math.pi * q / 18 for q in range(18)]
        lay, u0, v0, uw, vh = shopkit.SHEET.rect("nummern")
        c = (k * 0.1 + 0.05)
        pos = [(0, 0, 0.0024)] + [(0.031 * math.sin(t), 0.031 * math.cos(t), 0.0024) for t in a]
        uv = [(u0 + uw * c, v0 + vh / 2)] + [(u0 + uw * (c + 0.045 * math.sin(t)), v0 + vh * (0.5 - 0.45 * math.cos(t))) for t in a]
        p.add("bild", pos, [(0, 0, 1)] * 19, [(0, q + 1, (q + 1) % 18 + 1) for q in range(18)], (1, 1, 1), uv=uv, layer=lay)
        out.append(p)
    return out


BUNT = ["#a05048", "#5a7590", "#dcd7cb", "#c4a45c", "#6f8f7c", "#80687e", "#3b4558", "#c49a98"]


def waesche():
    out = []
    p = R("falttisch", worn=0.75, grime=0.12, split=0.4)                          # 1,7 x 0,8 m: Schichtstoff mit Holzkante auf Stahlrohr
    w, d, h = 1.7, 0.8, 0.88
    p.b("emaille", 0, h - 0.032, 0, w - 0.02, 0.032, d - 0.02, "#d5dad8", bevel=0.002)
    for s in (-1, 1):
        p.b("eiche", 0, h - 0.034, s * (d / 2 - 0.006), w, 0.036, 0.014, OAK, bevel=0.005)
        p.b("eiche", s * (w / 2 - 0.006), h - 0.034, 0, 0.014, 0.036, d - 0.014, OAK, bevel=0.005)
        p.tube("stahl", [(s * (w / 2 - 0.10), h - 0.05, -d / 2 + 0.08), (s * (w / 2 - 0.10), h - 0.05, d / 2 - 0.08)], 0.016, STAHL, sides=10)
        p.tube("stahl", [(s * (w / 2 - 0.10), 0.20, -d / 2 + 0.08), (s * (w / 2 - 0.10), 0.20, d / 2 - 0.08)], 0.012, STAHL, sides=8)
        for z in (-1, 1):
            p.tube("stahl", [(s * (w / 2 - 0.10), 0.02, z * (d / 2 - 0.08)), (s * (w / 2 - 0.10), h - 0.028, z * (d / 2 - 0.08))], 0.018, STAHL, sides=12)
            p.lathe("gummi", [(0.024, 0), (0.024, 0.018), (0.019, 0.026)], "#222325", seg=12, center=(s * (w / 2 - 0.10), 0, z * (d / 2 - 0.08)))
    for k in range(7):                                                            # Ablage aus Rundstäben
        z = -d / 2 + 0.11 + k * (d - 0.22) / 6
        p.tube("stahl", [(-w / 2 + 0.10, 0.213, z), (w / 2 - 0.10, 0.213, z)], 0.006, STAHL, sides=6)
    p.solid((0, h / 2, 0), (w, h, d))
    out.append(p)
    for i in range(4):                                                            # Stapel zusammengelegter Wäsche
        p = R("waeschestapel_%d" % i, grime=0.03, ao=0.06)
        r = seed("stapel%d" % i)
        y = 0.0
        for q in range([6, 4, 7, 5][i]):
            t = float(r.uniform(0.022, 0.042))
            gefaltet(p, float(r.normal(0, 0.006)), y, float(r.normal(0, 0.006)), 0.27 + float(r.uniform(-0.02, 0.02)), 0.33 + float(r.uniform(-0.02, 0.01)), t,
                     ["#e6e2d8", "#dfe4e4", "#c9d6e0"][q % 3] if i == 2 else BUNT[int(r.integers(0, 8))], float(r.normal(0, 0.05)), 2)
            y += t
        out.append(p)
    p = R("waeschehaufen", grime=0.03, ao=0.14)                                   # frisch aus dem Trockner, liegt auf dem Tisch
    for k, (x, z, a, c) in enumerate(((-0.12, 0.02, 0.17, 0), (0.10, -0.05, 0.16, 2), (0.05, 0.10, 0.13, 1), (-0.03, -0.09, 0.15, 4), (0.20, 0.06, 0.10, 3), (0.0, 0.0, 0.14, 6))):
        knaeuel(p, (x, 0.032 if k < 5 else 0.12, z), (a, a * 0.75, a * 0.9), BUNT[c], str(k))
    out.append(p)
    for i in range(2):                                                            # Wäschekorb aus Kunststoff mit Schlitzen; Korb färbbar, einer mit Wäsche
        p = R("waeschekorb_voll" if i == 0 else "waeschekorb", worn=0.4, grime=0.1, ao=0.2)
        p.tint = True
        n, rx, rz, H = 28, 0.29, 0.20, 0.30
        ell = lambda t, y, g=0.0: ((rx * (0.80 + 0.20 * y / H) + g) * math.sin(t) * (1 + 0.10 * math.cos(2 * t) ** 2), y, (rz * (0.80 + 0.20 * y / H) + g) * math.cos(t) * (1 + 0.10 * math.cos(2 * t) ** 2))
        for k in range(n):
            a = 2 * math.pi * (k + 0.5) / n
            p0, p1 = np.array(ell(a, 0.03)), np.array(ell(a, H - 0.02))
            m = (p0 + p1) / 2
            p.box("plastik", tuple(m), (0.026, H - 0.05, 0.004), "#f2f2f2", n=0, turn=rot(math.degrees(a), 8))
        for y0, y1, g in ((0.0, 0.055, 0.003), (0.135, 0.165, 0.002), (H - 0.05, H, 0.003)):
            for sg in (0.0, -0.007):
                netz(p, "plastik", [ell(2 * math.pi * k / n, y, g + sg) for y in (y0, y1) for k in range(n)], n, 2, "#f2f2f2" if sg == 0 else "#d8d8d8", zu=True)
        p.tube("plastik", [ell(2 * math.pi * k / n, H, 0.006) for k in range(n + 1)], 0.011, "#ffffff", sides=6, cap=False)
        ring = [(0, 0.012, 0)] + [ell(2 * math.pi * k / n, 0.012) for k in range(n)]
        p.add("plastik", ring, [(0, 1, 0)] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], "#cfcfcf")
        for s in (-1, 1):
            p.box("plastik", (s * (rx * 1.10 + 0.012), H - 0.012, 0), (0.030, 0.020, 0.13), "#ffffff", bevel=0.007)
        p.tint = False
        if i == 0:
            for k, (x, z, a, c) in enumerate(((-0.13, 0.03, 0.12, 5), (0.12, -0.03, 0.13, 2), (0.0, 0.06, 0.12, 7), (0.03, -0.05, 0.12, 1), (-0.05, 0.0, 0.10, 2))):
                knaeuel(p, (x, 0.23 if k < 4 else 0.29, z), (a, a * 0.75, a), BUNT[c], str(k))
        p.solid((0, 0.15, 0), (0.56, 0.30, 0.40))
        out.append(p)
    p = R("waeschewagen", worn=0.7, grime=0.12, ao=0.16)                          # Rollwagen aus verchromtem Draht mit Kleiderstange
    w, d, y0, y1 = 0.62, 0.48, 0.36, 0.74
    c = "#b9bec2"
    for y, r in ((y0, 0.006), (y1, 0.009), ((y0 + y1) / 2, 0.004)):
        f = 0.90 + 0.10 * (y - y0) / (y1 - y0)
        q = [(-w / 2 * f, y, -d / 2 * f), (w / 2 * f, y, -d / 2 * f), (w / 2 * f, y, d / 2 * f), (-w / 2 * f, y, d / 2 * f)]
        for k in range(4):
            p.tube("chrom", [q[k], q[(k + 1) % 4]], r, c, sides=6)
    for k in range(11):
        x = (-0.5 + k / 10) * w
        p.tube("chrom", [(x, y1, -d / 2), (x * 0.9, y0, -d / 2 * 0.9), (x * 0.9, y0, d / 2 * 0.9), (x, y1, d / 2)], 0.0028, c, sides=4)
    for k in range(1, 8):
        z = (-0.5 + k / 8) * d
        p.tube("chrom", [(-w / 2, y1, z), (-w / 2 * 0.9, y0, z * 0.9), (w / 2 * 0.9, y0, z * 0.9), (w / 2, y1, z)], 0.0028, c, sides=4)
    for s in (-1, 1):
        p.tube("chrom", smooth([(s * w / 2, 0.12, 0), (s * (w / 2 + 0.012), 0.8, 0), (s * (w / 2 + 0.012), 1.60, 0), (s * (w / 2 - 0.04), 1.70, 0)], 3), 0.012, c, sides=10)
        p.tube("chrom", [(s * w / 2, 0.12, -d / 2 + 0.03), (s * w / 2, 0.12, d / 2 - 0.03)], 0.012, c, sides=8)
        for z in (-1, 1):
            rolle(p, (s * w / 2, 0, z * (d / 2 - 0.04)), 0.048, 0.4 * s + z)
    p.tube("chrom", [(-w / 2 + 0.04, 1.70, 0), (w / 2 - 0.04, 1.70, 0)], 0.012, c, sides=10)
    for k, (x, col) in enumerate(((-0.10, "#e6e2d8"), (-0.04, "#5a7a96"), (0.06, "#b06a6a"))):      # Hemden auf Bügeln
        a = 0.10 - 0.08 * k
        p.place((x, 1.70, 0), dreh(0, math.pi / 2 + a, 0))
        p.tube("stahl", smooth([(0, 0.012, 0), (0.012, 0.0, 0), (0, -0.03, 0), (0, -0.07, 0)], 2), 0.002, "#8a8e92", sides=4)
        p.tube("stahl", [(-0.19, -0.13, 0), (0, -0.07, 0), (0.19, -0.13, 0)], 0.004, "#8a8e92", sides=5)
        hemd(p, col, 0.60)
    p.place()
    knaeuel(p, (-0.10, y0 + 0.02, 0.03), (0.17, 0.16, 0.15), "#e6e2d8", "a")
    knaeuel(p, (0.13, y0 + 0.02, -0.02), (0.14, 0.14, 0.15), "#3f6a9a", "b")
    p.solid((0, 0.5, 0), (w + 0.04, 1.0, d + 0.02))
    out.append(p)
    return out


def hemd(p, color, l=0.6, mat="stoff_fein"):
    """Hemd am Bügel: Schultern bei y = −0,13, hängt in Falten bis −l; Vorder- und Rückseite, zwei Ärmel."""
    n = 9
    for s in (1, -1):
        pos = []
        for j, (y, w) in enumerate(((-0.07, 0.05), (-0.10, 0.12), (-0.135, 0.20), (-0.25, 0.205), (-l * 0.7, 0.20), (-l, 0.215))):
            for k in range(n):
                u = -1 + 2 * k / (n - 1)
                t = min(1, max(0, (-y - 0.1) / l))
                pos.append((u * w, y - (0.0 if j > 1 else 0.0) - 0.02 * abs(u) * (j < 2), s * (0.030 * (1 - u * u) ** 0.5 + 0.004 + 0.012 * t * math.sin(u * 9 + s))))
        q = np.array(pos)
        g = [(0.25 * (-1 + 2 * (i % n) / (n - 1)) - 0.5 * math.cos((-1 + 2 * (i % n) / (n - 1)) * 9 + s) * min(1, max(0, (-y - 0.1) / l)), 0.05, s) for i, (_, y, _z) in enumerate(pos)]
        tri = [t for i in range(5) for k in range(n - 1) for t in ((i * n + k, i * n + k + 1, i * n + n + k + 1), (i * n + k, i * n + n + k + 1, i * n + n + k))]
        p.add(mat, q, g, tri, color)
    for s in (-1, 1):
        p.tube(mat, [(s * 0.185, -0.15, 0), (s * 0.225, -0.30, 0.008), (s * 0.228, -0.52, 0.015)], [0.040, 0.036, 0.028], mix(color, "#000000", 0.06), sides=8, flat=0.55)


def automaten():
    out = []
    p = R("waschmittelautomat", worn=0.6, grime=0.12, ao=0.2)                      # 0,8 x 1,78 x 0,42, Rücken bei z = 0
    w, h, d = 0.80, 1.78, 0.42
    c = "#2f5f8e"
    for s in (-1, 1):
        p.b("altblech", s * (w / 2 - 0.012), 0.05, d / 2, 0.024, h - 0.05, d, c, bevel=0.008)
    p.b("altblech", 0, h - 0.24, d / 2, w - 0.04, 0.24, d, c, bevel=0.006)
    p.b("altblech", 0, 0.05, d / 2, w - 0.04, 0.37, d, c, bevel=0.006)
    p.b("matt", 0, 0, d / 2 - 0.02, w - 0.06, 0.055, d - 0.06, "#1d1f22", n=0)
    p.b("matt", 0, 0.42, 0.03, w - 0.04, 1.12, 0.01, "#cfd6da", n=0)
    p.b("altblech", 0.29, 0.42, d / 2 + 0.034, 0.17, 1.12, d - 0.052, c, bevel=0.004)      # Säule mit Münzen
    p.glow = 0.75
    p.label("automat_kopf", (0, h - 0.12, d + 0.0012), (w - 0.09, 0.185))
    p.glow = 0.0
    k = 0
    for r in range(4):
        y = 0.47 + r * 0.265
        p.b("stahl", -0.09, y - 0.012, 0.21, 0.58, 0.008, 0.33, "#b9bec2", bevel=0.001)
        p.b("plastik", -0.09, y - 0.022, 0.378, 0.58, 0.026, 0.004, "#e8e6dc", n=0)
        for q in range(4):
            x = -0.305 + q * 0.143
            cell = ["care05", "care14", "care03", "care04"][(r + q // 2) % 4]
            for z in (0.31, 0.22):
                p.pack_box(cell, (x, y + 0.0783, z), (0.112, 0.165, 0.055))
            p.tube("chrom", [(x + 0.052 * math.sin(a), y + 0.052 - 0.050 * math.cos(a), 0.36 - 0.02 * a / math.pi) for a in np.linspace(0, 4 * math.pi, 17)], 0.0022, CHROM, sides=4)
            p.box("papier", (x, y - 0.009, 0.3812), (0.034, 0.018, 0.001), "#2f5f8e", n=0)
            k += 1
    p.glow = 1.6
    p.b("licht", -0.09, 1.529, 0.36, 0.56, 0.012, 0.02, "#f2f6ff", n=0)
    p.glow = 0.0
    p.alpha = 0.10
    p.box("glas", (-0.09, 0.98, d - 0.012), (0.585, 1.10, 0.006), "#e2eff4", n=0)
    p.box("stahl", (0.29, 1.35, d + 0.012), (0.115, 0.075, 0.008), "#24282c", bevel=0.003)
    p.glow = 1.3
    p.box("licht", (0.29, 1.355, d + 0.0165), (0.09, 0.034, 0.001), "#7ae0a0", n=0)
    p.glow = 0.0
    for r in range(4):
        for q in range(3):
            p.box("plastik", (0.257 + q * 0.033, 1.265 - r * 0.033, d + 0.013), (0.025, 0.025, 0.010), "#d9dcdc" if r < 3 else ["#c8402a", "#d9dcdc", "#4aa858"][q], bevel=0.004)
    p.box("chrom", (0.29, 1.08, d + 0.012), (0.085, 0.10, 0.010), CHROM, bevel=0.003)
    p.box("matt", (0.31, 1.09, d + 0.0174), (0.005, 0.036, 0.001), "#0c0d0e", n=0)
    p.lathe("chrom", [(0.012, 0), (0.012, 0.010), (0, 0.011)], "#8a8f93", seg=12, axis="z", center=(0.265, 1.09, d + 0.017))
    p.box("matt", (0.29, 0.88, d + 0.0095), (0.08, 0.055, 0.004), "#15171a", bevel=0.002)
    p.box("chrom", (-0.09, 0.27, d + 0.004), (0.50, 0.17, 0.012), "#9da3a8", bevel=0.004)         # Ausgabeklappe
    p.box("matt", (-0.09, 0.27, d + 0.0108), (0.45, 0.125, 0.004), "#1a1c1f", bevel=0.002)
    p.box("plastik", (-0.09, 0.285, d + 0.015), (0.43, 0.09, 0.006), "#3a3f44", bevel=0.002, turn=rot(0, 6))
    p.solid((0, h / 2, d / 2), (w, h, d))
    out.append(p)
    p = R("wechsler", worn=0.6, grime=0.1, ao=0.1)                                 # Geldwechsler, steht auf der Theke
    p.b("altblech", 0, 0, 0, 0.29, 0.40, 0.22, "#3a4148", bevel=0.010, n=2)
    p.label("wechsler", (0, 0.21, 0.1106), (0.255, 0.348))
    p.box("chrom", (0, 0.232, 0.114), (0.13, 0.030, 0.010), CHROM, bevel=0.003)
    p.glow = 1.6
    p.box("licht", (0, 0.232, 0.1196), (0.10, 0.007, 0.001), "#6ae07a", n=0)
    p.glow = 0.0
    p.lathe("chrom", [(0.075, 0), (0.080, 0.010), (0.072, 0.012), (0.045, 0.004), (0, 0.003)], CHROM, seg=20, center=(0, 0.06, 0.145))
    p.b("altblech", 0, 0.03, 0.14, 0.18, 0.030, 0.10, "#3a4148", bevel=0.006)
    for x, z in ((-0.02, 0.15), (0.03, 0.13), (0.01, 0.165)):
        p.lathe("messing", [(0.012, 0), (0.012, 0.002), (0, 0.002)], "#c9a45a", seg=12, center=(x, 0.0637, z))
    p.lathe("chrom", [(0.010, 0), (0.010, 0.006), (0, 0.007)], CHROM, seg=10, axis="z", center=(0.115, 0.36, 0.110))
    out.append(p)
    p = R("waschpulver", ao=0.06, worn=0.3, grime=0.03)                             # Karton Waschmittel, für Theke und Maschinendeckel
    p.pack_box("care05", (0, 0.11, 0), (0.17, 0.22, 0.075))
    out.append(p)
    p = R("weichspueler", ao=0.06, worn=0.3, grime=0.03)
    flasche(p, 0, 0, 0, 0.045, 0.24, "#7ab0d8", "care14", kappe="#f2f2ee", flach=0.62)
    p.tube("plastik", smooth([(0.040, 0.15, 0), (0.066, 0.17, 0), (0.060, 0.215, 0), (0.024, 0.222, 0)], 3), 0.009, "#7ab0d8", sides=7)
    out.append(p)
    return out


def flasche(p, x, y, z, r, h, color, cell=None, kappe="#e8e8e4", hals=0.36, seg=12, flach=1.0, mat="plastik", etikett=(0.16, 0.62), pumpe=False, turn=0.0):
    """Flasche mit runden Schultern, Schraubkappe oder Pumpe und Etikett; `flach` staucht sie in der Tiefe."""
    keep = (np.array(p.at), np.array(p.turn))
    p.place(keep[0] + keep[1] @ np.array((x, y, z)), keep[1] @ dreh(0, turn, 0) @ np.diag([1, 1, flach]))
    s = h * 0.72
    p.lathe(mat, [(r * 0.90, 0), (r, h * 0.03), (r, s), (r * 0.86, s + h * 0.05), (r * hals, s + h * 0.11), (r * hals, s + h * 0.13)], color, seg=seg)
    if pumpe:
        p.lathe("plastik", [(r * hals * 0.95, s + h * 0.121), (r * hals * 1.25, s + h * 0.12), (r * hals * 1.25, s + h * 0.17), (r * 0.12, s + h * 0.18), (r * 0.12, h * 0.97)], kappe, seg=10)
        p.b("plastik", 0, h * 0.96, r * 0.45, r * 0.42, h * 0.035, r * 1.3, kappe, bevel=0.002)
    else:
        p.lathe("plastik", [(r * hals * 0.95, s + h * 0.112), (r * hals * 1.35, s + h * 0.11), (r * hals * 1.35, h * 0.985), (r * hals * 1.15, h), (0, h)], kappe, seg=8)
    if cell:
        p.wrap(cell, r + 0.0006, h * etikett[0], h * etikett[1], (-75, 75), seg=8)
    p.place(*keep)


def wasch_technik():
    out = []
    p = R("wasserleitung", ground=False, worn=0.6, grime=0.12, ao=0.08)             # 1 m Rohr an der Wand über den Maschinen: kalt, warm, Schelle, Hahn
    for y, c in ((0.0, "#b0683e"), (0.07, "#a9aeb2")):
        p.tube("stahl" if y else "messing", [(-0.5, y, 0.045), (0.5, y, 0.045)], 0.011, c, sides=10)
        p.box("stahl", (-0.25, y, 0.024), (0.022, 0.030, 0.048), "#8e9397", bevel=0.003)
    p.box("stahl", (-0.25, 0.035, 0.004), (0.026, 0.13, 0.008), "#8e9397", bevel=0.002)
    p.tube("messing", [(0.18, 0.0, 0.045), (0.18, -0.10, 0.045)], 0.008, "#b0683e", sides=8)
    p.lathe("messing", [(0.0095, -0.136), (0.013, -0.135), (0.015, -0.13), (0.015, -0.10), (0.011, -0.095), (0.0075, -0.094)], "#b8954a", seg=10, center=(0.18, 0, 0.045))
    p.tube("messing", [(0.18, -0.115, 0.050), (0.18, -0.115, 0.072)], 0.005, "#b8954a", sides=6)
    p.box("lack", (0.18, -0.115, 0.075), (0.050, 0.010, 0.012), "#b8382c", bevel=0.004)
    p.tube("gummi", smooth([(0.18, -0.13, 0.045), (0.185, -0.20, 0.050), (0.14, -0.27, 0.045), (0.13, -0.34, 0.035)], 3), 0.010, "#5a6064", sides=7)
    out.append(p)
    p = R("abluftrohr", ground=False, worn=0.5, grime=0.1, ao=0.1)                  # Wellrohr vom Trockner in die Decke, Ursprung unten
    n = 26
    prof = []
    for k in range(n):
        y = 1.10 * k / n
        prof += [(0.052, y), (0.060, y + 0.55 * 1.10 / n)]
    p.lathe("alu", prof + [(0.052, 1.10)], "#b4b9bc", seg=14, crease=10)
    p.lathe("stahl", [(0.064, 0.0), (0.064, 0.022), (0.0515, 0.024)], "#8e9397", seg=16)
    p.lathe("stahl", [(0.064, 0.0), (0.064, 0.022), (0.0515, 0.024)], "#8e9397", seg=16, at=(0, 1.075, 0))
    out.append(p)
    p = R("bodenablauf", ground=False, worn=0.9, grime=0.2, ao=0.0)                 # Rost im Boden, nasser Rand
    p.place((0, 0, 0), rot(0, -90))
    schl = unary_union([rrect(0.20, 0.012, 0.0055, (0, -0.084 + 0.028 * k)) for k in range(7)])
    p.plate("stahl", rrect(0.26, 0.26, 0.012).difference(schl), 0.001, 0.006, "#a9aeb2", bevel=0.0015)
    p.sheet("matt", rrect(0.22, 0.22, 0.01), 0.0014, "#121415")
    for x in (-1, 1):
        for y in (-1, 1):
            p.screw((x * 0.112, y * 0.112, 0.006), 0.006)
    p.place()
    out.append(p)
    p = R("nassschild", worn=0.5, grime=0.08, ao=0.12)                             # Klappschild „frisch gewischt“ (nur Zeichen, ohne Schrift)
    for yaw in (0, 180):
        p.place((0, -0.022, 0), rot(yaw) @ rot(0, -13))
        z = 0.125
        p.plate("plastik", rect(-0.14, 0.0, 0.14, 0.60).union(rrect(0.20, 0.08, 0.03, (0, 0.60))).difference(rrect(0.10, 0.03, 0.013, (0, 0.605))), z - 0.010, z, "#e8b820", bevel=0.003)
        zz = z + 0.0006
        p.sheet("matt", unary_union([rrect(0.012, 0.012, 0.005, (0.0, 0.0))]), zz, "#1c1c1e")
        dreieck = shopkit_poly([(-0.10, 0.27), (0.10, 0.27), (0, 0.45)])
        p.sheet("matt", dreieck.buffer(0.012).difference(dreieck.buffer(-0.004)), zz, "#1c1c1e")
        p.sheet("matt", rrect(0.016, 0.065, 0.007, (0, 0.365)).union(disc(0.010, 12, (0, 0.305))), zz, "#1c1c1e")
        for q in range(3):
            p.sheet("matt", rrect(0.16 - 0.03 * q, 0.010, 0.004, (0, 0.20 - q * 0.03)), zz, "#1c1c1e")
    p.place()
    p.solid((0, 0.3, 0), (0.28, 0.6, 0.26))
    out.append(p)
    p = R("wischeimer", worn=0.6, grime=0.15, ao=0.14)                             # Eimer mit Presse und Mopp
    p.lathe("plastik", [(0.125, 0.0), (0.13, 0.006), (0.155, 0.27), (0.163, 0.272), (0.163, 0.285), (0.150, 0.285), (0.128, 0.03)], "#3f7a9a", seg=22)
    p.sheet_y("feucht", 0.143, 0.17, "#7a8a8e", seg=18)
    p.lathe("plastik", [(0.05, 0.19), (0.085, 0.285), (0.095, 0.30), (0.080, 0.295), (0.045, 0.20)], "#e0b030", seg=14, center=(0.055, 0, 0))
    p.tube("stahl", [(0.055, 0.30, 0.0), (0.115, 0.92, -0.06), (0.17, 1.42, -0.115)], 0.011, "#4a8ab0", sides=8)
    for k in range(16):
        a = 2 * math.pi * k / 16
        p.tube("stoff", smooth([(0.055, 0.34, 0), (0.055 + 0.045 * math.sin(a), 0.30, 0.045 * math.cos(a)), (0.055 + 0.035 * math.sin(a), 0.21, 0.035 * math.cos(a))], 2), 0.010, mix("#d8d4c6", "#8a8a80", 0.15 * (k % 4)), sides=5)
    p.tube("stahl", smooth([(-0.155, 0.275, 0), (-0.12, 0.36, 0.09), (0.0, 0.40, 0.14), (0.12, 0.36, 0.09), (0.155, 0.275, 0)], 3), 0.003, STAHL, sides=5)
    p.solid((0, 0.2, 0), (0.32, 0.4, 0.32))
    out.append(p)
    return out


def shopkit_poly(pts):
    from shapely.geometry import Polygon
    return Polygon(pts)


# ------------------------------------------------------------------------------------------------ Friseur
def frisierstuhl():
    """Hydraulischer Frisierstuhl: Chromteller, Pumpsäule mit Fußhebel, Lederpolster (färbbar) mit Steppung, Armlehnen, Nackenstütze, Fußstütze."""
    p = R("frisierstuhl", worn=0.1, grime=0.10, ao=0.2)
    p.lathe("chrom", [(0.31, 0), (0.31, 0.010), (0.295, 0.020), (0.12, 0.045), (0.070, 0.062), (0.066, 0.075), (0.066, 0.23)], "#a9adb0", seg=30)
    p.lathe("chrom", [(0.050, 0.23), (0.050, 0.33), (0.10, 0.345), (0.10, 0.36)], "#dfe3e6", seg=20)
    p.tube("chrom", smooth([(0.05, 0.10, -0.03), (0.14, 0.105, -0.10), (0.24, 0.10, -0.17), (0.27, 0.115, -0.19)], 3), 0.011, CHROM, sides=8)
    p.box("gummi", (0.275, 0.118, -0.193), (0.070, 0.020, 0.040), "#1d1e20", bevel=0.007, turn=rot(35))
    p.b("eisen", 0, 0.355, 0.0, 0.46, 0.035, 0.44, "#2b2d30", bevel=0.006)
    p.tint = True
    p.wear = 0.0                                                                   # Leder gepflegt: nur die Armlehnen sind an den Kanten blank
    keep = shopkit.NO_EDGE
    shopkit.NO_EDGE = keep + ("leder",)
    c = "#f0f0f0"
    polster(p, (0, 0.445, 0.02), (0.52, 0.115, 0.52), c, dent=0.018, r=0.040, mat="leder")
    ln = rot(0, -8)                                                               # Lehne: drei gesteppte Wülste
    for k in range(3):
        y, z = 0.605 + k * 0.165, -0.252 - k * 0.024
        p.box("leder", (0, y, z), (0.50 - 0.012 * k, 0.168, 0.095), c, bevel=0.034, n=2, turn=ln)
    p.box("leder", (0, 1.150, -0.315), (0.27, 0.145, 0.085), c, bevel=0.034, n=2, turn=ln)
    shopkit.NO_EDGE = keep
    for s in (-1, 1):
        p.box("leder", (s * 0.315, 0.665, 0.005), (0.075, 0.048, 0.33), c, bevel=0.018, n=2)
    p.tint = False
    p.wear = 0.1
    p.box("plastik_alt", (0, 0.77, -0.330), (0.44, 0.50, 0.016), "#1c1b1a", bevel=0.005, turn=ln)
    for s in (-1, 1):
        p.tube("chrom", smooth([(s * 0.24, 0.385, 0.16), (s * 0.31, 0.40, 0.17), (s * 0.318, 0.52, 0.165), (s * 0.316, 0.636, 0.15), (s * 0.316, 0.640, -0.14), (s * 0.316, 0.55, -0.20), (s * 0.27, 0.45, -0.21), (s * 0.24, 0.385, -0.20)], 2), 0.012, CHROM, sides=6)
        p.tube("chrom", [(s * 0.055, 1.00, -0.315), (s * 0.055, 1.12, -0.328)], 0.008, CHROM, sides=8)
        p.tube("chrom", smooth([(s * 0.15, 0.37, 0.18), (s * 0.15, 0.34, 0.30), (s * 0.15, 0.22, 0.40), (s * 0.15, 0.175, 0.47)], 3), 0.012, CHROM, sides=6)
    for s in (-1, 1):
        p.tube("eisen", smooth([(s * 0.15, 0.372, -0.18), (s * 0.15, 0.375, -0.30), (s * 0.15, 0.42, -0.325), (s * 0.15, 0.62, -0.322)], 2), 0.011, "#2b2d30", sides=6)      # hält die Lehne
        p.tube("chrom", [(s * 0.17, 0.184, 0.550), (s * 0.17, 0.215, 0.565)], 0.007, CHROM, sides=6)
    p.box("chrom", (0, 0.168, 0.475), (0.40, 0.014, 0.17), CHROM, bevel=0.005, turn=rot(0, -14))
    for k in range(5):
        p.box("gummi", (0, 0.1775 + (k - 2) * 0.0069, 0.473 - (k - 2) * -0.028), (0.35, 0.005, 0.012), "#26282b", n=0, turn=rot(0, -14))
    p.tube("chrom", [(-0.20, 0.215, 0.565), (0.20, 0.215, 0.565)], 0.010, CHROM, sides=8)
    p.solid((0, 0.45, 0.1), (0.7, 0.9, 0.9))
    return p


def foehn(p, at, turn, color="#26282c"):
    """Föhn: Griff nach unten, bläst nach +z."""
    keep = (np.array(p.at), np.array(p.turn))
    p.place(keep[0] + keep[1] @ np.asarray(at, float), keep[1] @ turn)
    p.lathe("plastik", [(0.0, -0.085), (0.030, -0.084), (0.040, -0.070), (0.042, -0.02), (0.036, 0.05), (0.027, 0.085), (0.024, 0.085), (0.024, 0.07)], color, seg=16, axis="z")
    p.lathe("chrom", [(0.0365, 0.045), (0.0385, 0.050), (0.0355, 0.056)], CHROM, seg=16, axis="z")
    p.sheet("matt", disc(0.024, 12), 0.066, "#d06a2a")
    p.tube("plastik", [(0, -0.03, -0.028), (0, -0.10, -0.022), (0, -0.155, -0.012)], [0.019, 0.017, 0.016], color, sides=10, flat=0.8)
    p.box("plastik", (0, -0.075, -0.0075), (0.012, 0.030, 0.006), "#c8402a", bevel=0.002)
    p.place(*keep)


def spiegelplatz():
    """Bedienplatz an der Wand, 1,05 m breit: Spiegel (Mitte 1,5 m) mit zwei Leuchtstreifen, Ablage auf 0,86 m mit Schublade, Föhn im Halter."""
    p = R("spiegelplatz", ground=False, worn=0.4, grime=0.08, ao=0.16)
    w, h, y = 0.74, 1.06, 1.52
    p.box("nussbaum", (0, y - 0.05, 0.012), (1.02, h + 0.26, 0.024), "#4e3626", bevel=0.004)
    p.box("messing", (0, y, 0.026), (w + 0.026, h + 0.026, 0.012), "#b8924c", bevel=0.004)
    p.glow = 0.34
    p.label("spiegel", (0, y, 0.0326), (w, h))
    p.glow = 0.0
    p.alpha = 0.05
    p.box("glas", (0, y, 0.0350), (w, h, 0.002), "#eef6f8", n=0)
    for s in (-1, 1):
        p.box("messing", (s * 0.445, y, 0.032), (0.050, h, 0.018), "#a8843f", bevel=0.005)
        p.glow = 1.5
        p.tube("licht", [(s * 0.445, y - h / 2 + 0.05, 0.050), (s * 0.445, y + h / 2 - 0.05, 0.050)], 0.013, "#ffe6bc", sides=10)
        p.glow = 0.0
        for q in (-1, 1):
            p.lathe("messing", [(0.017, -0.02), (0.017, 0.02), (0, 0.02)], "#a8843f", at=(s * 0.445, y + q * (h / 2 - 0.045), 0.050), seg=12)
    p.box("marmor", (0, 0.845, 0.165), (1.05, 0.030, 0.33), "#d9d5cd", bevel=0.006, n=2)
    p.box("nussbaum", (0, 0.765, 0.150), (0.96, 0.130, 0.29), "#4e3626", bevel=0.004)
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.24, 0.765, 0.297), (0.455, 0.108, 0.014), "#5c4230", bevel=0.004)
        p.lathe("messing", [(0.006, 0), (0.006, 0.012), (0.012, 0.018), (0.010, 0.024), (0, 0.026)], "#b8924c", seg=12, axis="z", center=(s * 0.24, 0.765, 0.304))
    p.tube("chrom", smooth([(0.455, 0.80, 0.24), (0.555, 0.80, 0.24), (0.585, 0.80, 0.24)], 2), 0.006, CHROM, sides=6)       # Föhnhalter an der Seite
    p.lathe("chrom", [(0.026, -0.006), (0.040, 0), (0.026, 0.006)], CHROM, at=(0.62, 0.80, 0.24), seg=16)
    foehn(p, (0.62, 0.79, 0.24), rot(200, 78))
    p.tube("gummi", smooth([(0.62, 0.80, 0.09), (0.60, 0.55, 0.10), (0.56, 0.42, 0.14), (0.50, 0.55, 0.10), (0.46, 0.70, 0.02)], 4), 0.0032, "#18191b", sides=5)
    p.marks["ablage"] = (0, 0.86, 0.16)
    p.solid((0, 0.80, 0.165), (1.05, 0.16, 0.33))
    return p


def kamm(p, at, turn, color, l=0.18):
    keep = (np.array(p.at), np.array(p.turn))
    p.place(keep[0] + keep[1] @ np.asarray(at, float), keep[1] @ turn)
    p.box("plastik", (0, l / 2, 0), (0.010, l, 0.003), color, bevel=0.001)
    for k in range(16):
        p.box("plastik", (0.012, l * 0.40 + k * l * 0.037, 0), (0.016, 0.0022, 0.0018), color, n=0)
    p.place(*keep)


def schere(p, at, turn, color="#c9cdd0", offen=0.10, griff="#1d1e20"):
    """Schere, liegt flach in x/y, Spitze nach +y."""
    keep = (np.array(p.at), np.array(p.turn))
    for s in (-1, 1):
        p.place(keep[0] + keep[1] @ np.asarray(at, float), keep[1] @ turn @ rot(0, 0, math.degrees(s * offen)))
        p.sheet("chrom", shopkit_poly([(-0.004, -0.02), (0.004, -0.02), (0.0045, 0.02), (s * 0.001, 0.085), (-0.0045, 0.02)]), 0.0014 * s + 0.002, color)
        p.box("chrom", (s * 0.006, -0.032, 0.0014 * s + 0.0015), (0.005, 0.045, 0.002), color, n=0, turn=rot(0, 0, s * 12))
        p.tube("plastik", [(s * 0.016 + 0.011 * math.cos(a), -0.066 + 0.013 * math.sin(a), 0.002) for a in np.linspace(0, 6.283, 13)], 0.0024, griff, sides=5, cap=False)
    p.place(*keep)
    p.place(*keep)


def buerste(p, at, turn, color, l=0.22):
    """Rundbürste: Griff unten, Borsten rundum."""
    keep = (np.array(p.at), np.array(p.turn))
    p.place(keep[0] + keep[1] @ np.asarray(at, float), keep[1] @ turn)
    p.lathe("eiche", [(0.0, 0), (0.007, 0.002), (0.0085, 0.03), (0.007, l * 0.45), (0.009, l * 0.5)], color, seg=8)
    p.lathe("alu", [(0.011, l * 0.5), (0.011, l * 0.95), (0, l * 0.97)], "#8e9397", seg=8)
    for k in range(18):
        a = k * 2.4
        y = l * (0.53 + 0.40 * k / 18)
        c, s = math.cos(a), math.sin(a)
        p.add("matt", [(c * 0.010, y - 0.003, s * 0.010), (c * 0.010 - s * 0.004, y + 0.005, s * 0.010 + c * 0.004), (c * 0.022, y, s * 0.022)], [(c, 0.2, s)] * 3, [(0, 1, 2)], "#1e1c1a")
        p.add("matt", [(c * 0.010, y - 0.003, s * 0.010), (c * 0.010 + s * 0.004, y + 0.005, s * 0.010 - c * 0.004), (c * 0.022, y, s * 0.022)], [(c, 0.2, s)] * 3, [(0, 1, 2)], "#2a2826")
    p.place(*keep)


def friseur_klein():
    out = []
    for i in range(2):                                                            # was auf der Ablage steht
        p = R("ablage_friseur_%d" % i, worn=0.3, grime=0.04, ao=0.07)
        r = seed("ablage%d" % i)
        x0 = -0.38 if i == 0 else 0.30
        p.alpha = 0.30                                                            # Glas mit blauer Flüssigkeit und Kämmen
        p.lathe("glas", [(0.040, 0.004), (0.042, 0.13), (0.042, 0.15)], "#d8eef4", seg=18, center=(x0, 0, 0))
        p.alpha = 0.55
        p.lathe("glas", [(0.038, 0.006), (0.038, 0.105), (0, 0.105)], "#3f8ec0", seg=18, center=(x0, 0, 0))
        p.lathe("chrom", [(0.046, 0), (0.046, 0.007), (0, 0.007)], CHROM, seg=18, center=(x0, 0, 0))
        p.lathe("chrom", [(0.044, 0.146), (0.046, 0.150), (0.044, 0.156), (0.040, 0.150)], CHROM, seg=18, center=(x0, 0, 0))
        for k, c in enumerate(("#1c1c1e", "#c8b48a", "#1c1c1e", "#9a3a34")):
            kamm(p, (x0 + 0.018 * math.cos(k * 1.7), 0.010, 0.016 * math.sin(k * 1.7)), rot(k * 80, 6, 5 - 4 * k), c)
        x = -x0
        for k, (cell, c, rr, hh, pump) in enumerate((("care10", "#1e1f22", 0.026, 0.17, False), ("care00", "#8ac4d6", 0.030, 0.20, True), ("care11", "#6a4524", 0.019, 0.11, False))):
            flasche(p, x + (k - 1) * 0.070, 0, -0.03 + 0.03 * (k % 2), rr, hh, c, cell, pumpe=pump, kappe="#e8e4da" if k else "#b8bcc0", seg=14)
        p.b("stoff", -x0 * 0.12, 0, 0.03, 0.26, 0.006, 0.17, "#d9d3c6", bevel=0.002)      # Tuch mit Scheren und Bürsten
        schere(p, (-x0 * 0.12 - 0.07, 0.0052, 0.05), rot(0, -90) @ rot(0, 0, 14))
        schere(p, (-x0 * 0.12 - 0.02, 0.0052, 0.05), rot(0, -90) @ rot(0, 0, 4), offen=0.04, griff="#a83a34")
        buerste(p, (-x0 * 0.12 + 0.04, 0.0165, 0.10), rot(0, -90) @ rot(0, 0, -6), "#8a5a36")
        buerste(p, (-x0 * 0.12 + 0.085, 0.0165, 0.11), rot(0, -90) @ rot(0, 0, -12), "#2b2623", 0.19)
        q = -x0 * 0.12 + 0.18 * (1 if i == 0 else -1)                              # Haarschneider
        p.box("plastik", (q, 0.018, 0.0), (0.042, 0.032, 0.15), "#24272b", bevel=0.012, n=2, turn=rot(8))
        p.box("chrom", (q - 0.011, 0.020, -0.083), (0.040, 0.012, 0.022), CHROM, bevel=0.002, turn=rot(8))
        p.box("plastik", (q, 0.0345, 0.012), (0.014, 0.004, 0.030), "#c8a050", bevel=0.001, turn=rot(8))
        out.append(p)
    p = R("friseurwagen", worn=0.5, grime=0.10, ao=0.16)                           # Rollwagen mit fünf Schubladen, oben Fächer mit Wicklern und Bürsten
    w, d = 0.36, 0.34
    p.b("plastik", 0, 0.10, 0, w - 0.045, 0.62, d - 0.04, "#191b1e", bevel=0.004)
    for s in (-1, 1):
        p.b("plastik", s * (w / 2 - 0.012), 0.09, 0, 0.022, 0.68, d, "#2a2d31", bevel=0.008)
        for z in (-1, 1):
            rolle(p, (s * (w / 2 - 0.02), 0, z * (d / 2 - 0.03)), 0.034, s + z)
    for k in range(5):
        y = 0.115 + k * 0.118
        p.b("plastik", 0, y, 0.012, w - 0.052, 0.104, d - 0.02, "#33373c", bevel=0.007)
        p.tube("chrom", smooth([(-0.07, y + 0.062, d / 2 - 0.002), (-0.06, y + 0.058, d / 2 + 0.018), (0.06, y + 0.058, d / 2 + 0.018), (0.07, y + 0.062, d / 2 - 0.002)], 2), 0.004, CHROM, sides=6)
    p.b("plastik", 0, 0.755, 0, w + 0.02, 0.018, d + 0.02, "#2a2d31", bevel=0.006)
    for s in (-1, 1):
        p.b("plastik", s * (w / 2 + 0.004), 0.77, 0, 0.010, 0.045, d + 0.02, "#2a2d31", bevel=0.003)
        p.b("plastik", 0, 0.77, s * (d / 2 + 0.004), w, 0.045, 0.010, "#2a2d31", bevel=0.003)
    p.b("plastik", 0.03, 0.77, 0, 0.006, 0.040, d, "#2a2d31", n=0)
    for k in range(14):                                                           # Lockenwickler
        c = ["#d8688a", "#5aa0c0", "#e0b84a"][k % 3]
        x, z, y = -0.135 + (k % 4) * 0.042, -0.12 + (k // 4) * 0.072, 0.787 + 0.004 * (k % 3)
        p.lathe("plastik", [(0.015, -0.030), (0.017, -0.027), (0.0145, -0.022), (0.0145, 0.022), (0.017, 0.027), (0.015, 0.030), (0, 0.030)], c, at=(x, y, z), turn=rot(k * 37, 90), seg=10)
    for k in range(4):
        buerste(p, (0.075 + 0.025 * (k % 2), 0.79 if k < 2 else 0.82, 0.12), rot(0, -90) @ rot(0, 0, 14 * k - 20), ["#8a5a36", "#2b2623", "#a83a34", "#c09a60"][k], 0.21)
    p.solid((0, 0.40, 0), (w, 0.80, d))
    out.append(p)
    p = R("trockenhaube", worn=0.5, grime=0.08, ao=0.14)                           # Haube auf Rollständer, Öffnung nach unten vorn
    for k in range(5):
        a = 2 * math.pi * k / 5
        x, z = 0.27 * math.sin(a), 0.27 * math.cos(a)
        p.tube("chrom", smooth([(0, 0.115, 0), (x * 0.5, 0.105, z * 0.5), (x, 0.075, z)], 2), [0.018, 0.017, 0.015, 0.013, 0.011], CHROM, sides=8)
        rolle(p, (x, 0, z), 0.030, a)
    p.tube("chrom", [(0, 0.09, 0), (0, 0.80, 0)], 0.020, "#aeb3b7", sides=12)
    p.tube("chrom", [(0, 0.80, 0), (0, 1.30, 0)], 0.013, CHROM, sides=10)
    p.lathe("plastik", [(0.018, 0.768), (0.028, 0.77), (0.030, 0.78), (0.030, 0.83), (0.022, 0.84), (0.011, 0.842)], "#2a2d31", seg=14)
    p.tube("chrom", smooth([(0, 1.29, 0), (0, 1.40, 0.02), (0, 1.47, 0.10), (0, 1.50, 0.17)], 3), 0.013, CHROM, sides=8)
    p.place((0, 1.40, 0.30), rot(0, 14))
    p.tint = True
    prof = [(0.185, -0.12), (0.190, -0.06), (0.182, 0.04), (0.150, 0.13), (0.085, 0.180), (0.0, 0.195)]
    p.lathe("plastik", prof, "#f4f4f4", seg=30, crease=70)
    p.tint = False
    p.lathe("plastik", [(r_ * 0.95 if r_ else 0, y_ - 0.004 if y_ > 0 else y_) for r_, y_ in prof][::-1], "#55585c", seg=30, crease=70)
    p.lathe("chrom", [(0.178, -0.126), (0.194, -0.124), (0.194, -0.112), (0.186, -0.108)], CHROM, seg=30)
    for k in range(20):
        a = 2 * math.pi * k / 20
        p.box("matt", (0.150 * math.sin(a), 0.115, 0.150 * math.cos(a)), (0.012, 0.004, 0.004), "#1b1c1e", n=0, turn=rot(math.degrees(a), -40))
    p.box("plastik", (0, 0.10, -0.175), (0.12, 0.10, 0.06), "#2a2d31", bevel=0.014, n=2)
    p.place()
    p.solid((0, 0.8, 0.1), (0.44, 1.6, 0.6))
    out.append(p)
    p = R("waschsessel", worn=0.1, grime=0.10, ao=0.2)                             # Rückwärtswaschbecken: hinten Becken auf Säule, davor Sessel
    p.tint = True
    polster(p, (0, 0.43, 0.42), (0.54, 0.14, 0.56), "#f0f0f0", dent=0.020, r=0.045, mat="leder")
    p.box("leder", (0, 0.70, 0.10), (0.52, 0.52, 0.14), "#f0f0f0", bevel=0.050, n=3, turn=rot(0, -24))
    for s in (-1, 1):
        p.box("leder", (s * 0.315, 0.40, 0.36), (0.092, 0.46, 0.60), "#f0f0f0", bevel=0.035, n=3)
    p.box("leder", (0, 0.24, 0.45), (0.54, 0.24, 0.48), "#d8d8d8", bevel=0.02, n=2)
    p.tint = False
    p.b("chrom", 0, 0, 0.36, 0.60, 0.13, 0.56, "#9a9fa3", bevel=0.010)
    p.b("lack", 0, 0, -0.32, 0.46, 0.74, 0.40, "#26282c", bevel=0.016, n=2)
    a0 = [(0.0, 0.785), (0.13, 0.790), (0.185, 0.83), (0.215, 0.90), (0.235, 0.945), (0.262, 0.952), (0.268, 0.935), (0.250, 0.85), (0.20, 0.755), (0.10, 0.735), (0, 0.735)]
    ns = 32
    pos = []
    for r_, y_ in a0:                                                             # Becken oval, vorn Mulde für den Nacken
        for k in range(ns):
            t = 2 * math.pi * k / ns
            m = max(0.0, math.cos(t)) ** 10
            pos.append((r_ * 1.02 * math.sin(t), y_ - 0.060 * m * (y_ > 0.89), -0.28 + r_ * 1.12 * math.cos(t)))
    tri = [q for i in range(len(a0) - 1) for k in range(ns) for q in ((i * ns + k, i * ns + (k + 1) % ns, (i + 1) * ns + (k + 1) % ns), (i * ns + k, (i + 1) * ns + (k + 1) % ns, (i + 1) * ns + k))]
    q = np.array(pos)
    g = np.zeros_like(q)
    tr = np.array(tri)
    fn = np.cross(q[tr[:, 1]] - q[tr[:, 0]], q[tr[:, 2]] - q[tr[:, 0]])
    for k in range(3):
        np.add.at(g, tr[:, k], fn)
    if g[ns * 1 + 2][1] < 0:
        g = -g
    p.add("keramik", q, g, tri, "#e6e4de")
    p.lathe("chrom", [(0.024, 0.788), (0.024, 0.793), (0, 0.794)], "#8a8f93", seg=14, center=(0, -0.0035, -0.28))
    p.box("gummi", (0, 0.905, -0.012), (0.20, 0.050, 0.050), "#1d1e20", bevel=0.020, n=2)
    p.lathe("chrom", [(0.026, 0.94), (0.026, 0.955), (0.016, 0.965), (0.016, 1.01), (0, 1.015)], CHROM, seg=14, center=(0.10, 0, -0.535))
    p.box("chrom", (0.10, 1.021, -0.515), (0.018, 0.010, 0.075), CHROM, bevel=0.004, turn=rot(0, -14))
    p.tube("chrom", smooth([(-0.04, 0.94, -0.53), (-0.04, 1.03, -0.53), (-0.03, 1.07, -0.47), (0.0, 1.03, -0.40)], 3), 0.008, CHROM, sides=8)
    p.lathe("plastik", [(0.012, 0), (0.026, 0.045), (0.027, 0.055), (0, 0.056)], "#2a2d31", at=(0.0, 1.035, -0.41), turn=rot(0, 145), seg=14)
    p.solid((0, 0.45, 0.06), (0.72, 0.9, 1.26))
    out.append(p)
    return out


def tiegel(p, x, y, z, r, h, color, cell, deckel="#e4e1d8", seg=16):
    p.lathe("plastik", [(r * 0.94, 0), (r, h * 0.05), (r, h * 0.60)], color, seg=seg, center=(x, y, z))
    p.lathe("plastik", [(r * 0.97, h * 0.598), (r * 1.05, h * 0.60), (r * 1.05, h * 0.96), (r * 0.98, h), (0, h)], deckel, seg=seg, center=(x, y, z))
    p.wrap(cell, r + 0.0006, y + h * 0.10, y + h * 0.56, (-60, 60), seg=6, center=(x, 0, z))


def haarpflege():
    """Regalreihen 0,93 m mit Shampoo, Wachs, Öl, Dosen; Handtücher; Zeitschriften; Bilder; Haare am Boden; Barbierstange."""
    out = []
    for i in range(4):
        p = R("haarpflege_%d" % i, ground=False, ao=0.06, grime=0.0, worn=0.3)
        r = seed("haarpflege%d" % i)
        x, k = -0.455, i
        while True:
            typ = [k % 4, (k * 3 + 1) % 4, (k + 2) % 4, (k * 2 + k // 4) % 4][i]
            rr = [0.030, 0.034, 0.024, 0.038][typ]
            n = [4, 3, 4, 3][typ]
            if x + n * (2 * rr + 0.007) > 0.462:
                n = int((0.462 - x) / (2 * rr + 0.007))
                if n < 1:
                    break
            cell, c, kap = [("care00", "#8ac4d6", "#e8e6de"), ("care10", "#202124", "#b9964e"), ("care11", "#6a4524", "#1c1c1e"), ("care06", "#d98a9c", "#f0ece4"), ("care02", "#e6c8a8", "#f4f0e8"), ("care09", "#5ab0a8", "#f0f0ea"), ("care01", "#4f9a5e", "#22342a"), ("care07", "#3c4a68", "#c9cdd0")][(k * 3 + i * 2) % 8]
            for q in range(n):
                xx = x + rr + 0.003 + q * (2 * rr + 0.007)
                for z in (0.085, 0.085 - 2 * rr - 0.008) if typ != 1 else (0.085,):
                    zz = z + float(r.uniform(-0.004, 0.004))
                    if typ == 0:
                        flasche(p, xx, 0, zz, rr, 0.205, c, cell if z > 0.05 else None, kappe=kap, seg=8, turn=float(r.normal(0, 0.10)))
                    elif typ == 2:
                        flasche(p, xx, 0, zz, rr, 0.150, c, cell if z > 0.05 else None, kappe=kap, seg=8, pumpe=z > 0.05, turn=float(r.normal(0, 0.10)))
                    elif typ == 3:
                        tiegel(p, xx, 0, zz, rr, 0.055, c, cell, kap, 10)
                        if q < n - 1:
                            tiegel(p, xx + 0.003, 0.0555, zz - 0.002, rr, 0.055, c, cell, kap, 10)
                    else:
                        p.lathe("alu", [(rr * 0.90, 0), (rr, 0.004), (rr, 0.175), (rr * 0.72, 0.195), (rr * 0.72, 0.200), (rr * 0.72, 0.232), (0, 0.234)], c, seg=12, center=(xx, 0, zz))
                        p.wrap(cell, rr + 0.0006, 0.02, 0.165, (-80, 80), seg=8, center=(xx, 0, zz))
            x += n * (2 * rr + 0.007) + 0.012
            k += 1
        out.append(p)
    p = R("handtuchrollen", ground=False, grime=0.03, ao=0.07)                      # gerollte Handtücher, 0,9 m, drei Lagen
    r = seed("rollen")
    for lage, n in ((0, 9), (1, 8), (2, 5)):
        for q in range(n):
            x, y, rr = (q - (8 - lage) / 2) * 0.098 + (0 if lage < 2 else 0.05), 0.0495 + lage * 0.081, 0.0508
            c = ["#e4ded2", "#2b2e33", "#b9a58a"][(q // 3 + lage) % 3]
            p.lathe("stoff_fein", [(0.0, -0.10), (0.036, -0.10), (rr, -0.088), (rr, 0.088), (0.036, 0.10), (0.0, 0.092)], c, axis="z", seg=10, center=(x, y, 0.115))
            sp = [(x + (0.006 + 0.0031 * a) * math.cos(a), y + (0.006 + 0.0031 * a) * math.sin(a), 0.2005) for a in np.linspace(0, 10.5, 12)]
            p.tube("matt", sp, 0.0016, mix(c, "#000000", 0.45), sides=3)
    out.append(p)
    p = R("handtuchstapel", grime=0.03, ao=0.06)
    y = 0.0
    for q in range(6):
        t = 0.030 + 0.004 * (q % 3)
        gefaltet(p, 0.003 * (q % 2), y, 0.004 * (q % 3), 0.25, 0.17, t, ["#e4ded2", "#e4ded2", "#2b2e33"][q % 3], 0.03 * ((q * 7) % 3 - 1), 2, "stoff")
        y += t
    out.append(p)
    for i in range(3):                                                            # Haarbüschel am Boden, rund 0,8 m
        p = R("haarreste_%d" % i, ground=False, ao=0, worn=0, grime=0)
        r = seed("haare%d" % i)
        c = ["#3a261a", "#1c1614", "#8a6236"][i]
        for q in range(70):
            a, l = float(r.uniform(0, 6.28)), 0.42 * float(r.random()) ** 0.7
            x, z = l * math.sin(a), l * 0.8 * math.cos(a)
            b, s = float(r.uniform(0, 6.28)), float(r.uniform(0.022, 0.055))
            for v in range(3):
                bb = b + float(r.normal(0, 0.5))
                k = float(r.uniform(0.5, 1.2))
                pts = [(x + s * math.sin(bb + k * u) * u, 0.0016 + 0.004 * math.sin(u * 3), z + s * math.cos(bb + k * u) * u) for u in (0.0, 0.5, 1.0)]
                q0 = [np.array(pp) for pp in pts]
                sd = np.array([math.cos(bb), 0, -math.sin(bb)]) * 0.0048
                p.add("matt", [q0[0] - sd * 0.5, q0[0] + sd * 0.5, q0[1] + sd, q0[1] - sd, q0[2]], [(0, 1, 0)] * 5, [(0, 1, 2), (0, 2, 3), (3, 2, 4)], mix(c, "#000000", float(r.uniform(0, 0.4))))
        out.append(p)
    for i in range(6):
        p = wall("frisurbild_%d" % i, worn=0.3)
        w, h = 0.40, 0.56
        p.box("matt", (0, 0, 0.008), (w + 0.01, h + 0.01, 0.012), "#1b1b1c", n=0)
        p.label("frisur%d" % i, (0, 0, 0.0146), (w, h))
        for s in (-1, 1):
            p.box("nussbaum", (s * (w / 2 + 0.012), 0, 0.013), (0.026, h + 0.050, 0.024), "#3e2a1e", bevel=0.005)
            p.box("nussbaum", (0, s * (h / 2 + 0.012), 0.013), (w, 0.026, 0.024), "#3e2a1e", bevel=0.005)
        out.append(p)
    p = wall("barbierstange", worn=0.4, ao=0.06)                                   # Stange an zwei Armen, Streifen laufen schräg
    r_, n, m, z = 0.058, 24, 12, 0.13
    for k in range(n):
        c = ["#e9e5dc", "#b8322c", "#e9e5dc", "#2a4f86"][(k // 3) % 4]
        for j in range(m):
            q, nn = [], []
            for jj, kk in ((j, k), (j, k + 1), (j + 1, k + 1), (j + 1, k)):
                a = 2 * math.pi * kk / n + jj * 0.30
                q.append((r_ * math.sin(a), -0.27 + 0.54 * jj / m, z + r_ * math.cos(a)))
                nn.append((math.sin(a), 0, math.cos(a)))
            p.glow = 0.25
            p.add("lack", q, nn, [(0, 1, 2), (0, 2, 3)], c)
            p.glow = 0.0
    p.alpha = 0.10
    p.lathe("glas", [(0.066, -0.27), (0.066, 0.27)], "#e8f2f6", seg=24, center=(0, 0, z))
    for s in (-1, 1):
        prof = [(0.057, 0.262), (0.074, 0.262), (0.078, 0.270), (0.078, 0.295), (0.060, 0.315), (0.060, 0.330), (0.030, 0.362), (0.014, 0.366), (0.016, 0.380), (0.0, 0.392)]
        p.lathe("chrom", prof if s > 0 else [(a, -b) for a, b in prof][::-1], CHROM, seg=24, center=(0, 0, z))
        p.box("chrom", (0, s * 0.285, 0.045), (0.034, 0.026, 0.09), CHROM, bevel=0.006)
        p.box("chrom", (0, s * 0.285, 0.004), (0.070, 0.080, 0.008), CHROM, bevel=0.003)
    out.append(p)
    p = R("couchtisch", worn=0.5, grime=0.1)                                       # Glasplatte auf Holzkreuz, darunter Ablage
    p.alpha = 0.16
    p.box("glas", (0, 0.42, 0), (0.74, 0.012, 0.44), "#cfe4e2", bevel=0.004)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.tube("nussbaum", [(sx * 0.33, 0, sz * 0.18), (sx * 0.29, 0.414, sz * 0.15)], [0.013, 0.018], WALNUT, sides=8)
        p.box("nussbaum", (sx * 0.292, 0.390, 0), (0.026, 0.040, 0.30), WALNUT, bevel=0.005)
    p.box("nussbaum", (0, 0.390, 0), (0.56, 0.036, 0.026), WALNUT, bevel=0.005)
    p.box("nussbaum", (0, 0.17, 0), (0.62, 0.016, 0.32), WALNUT, bevel=0.005)
    p.solid((0, 0.21, 0), (0.74, 0.42, 0.44))
    out.append(p)
    p = R("zeitschriften", ao=0.03, grime=0.03, worn=0)                             # aufgefächert, lesbar von +z
    for k, (m_, x, z, t) in enumerate((("mag2", -0.10, 0.01, 0.20), ("mag8", 0.0, -0.02, -0.06), ("mag5", 0.10, 0.015, -0.30))):
        for q in range(2 if k != 1 else 3):
            p.place((x + 0.004 * q, 0.004 * (k + q) + 0.0005, z), dreh(0, t + 0.05 * q, 0))
            p.b("papier", 0, 0, 0, 0.200, 0.0038, 0.268, "#d9d4c6", n=0)
        p.label(m_, (0, 0.0042, 0), (0.200, 0.268), turn=rot(0, -90))
    p.place()
    out.append(p)
    p = wall("umhaenge", worn=0.4, ao=0.14)                                        # Hakenleiste mit Umhängen
    p.box("nussbaum", (0, 0, 0.012), (0.62, 0.09, 0.022), WALNUT, bevel=0.006)
    for k, (x, c) in enumerate(((-0.20, "#1f2023"), (0.0, "#5a2a34"), (0.20, "#24262b"))):
        p.tube("messing", smooth([(x, 0.0, 0.02), (x, -0.01, 0.055), (x, 0.02, 0.075), (x, 0.035, 0.070)], 3), 0.006, "#b8924c", sides=7)
        n, pos = 15, []
        for j, (y, w, dd) in enumerate(((0.02, 0.014, 0.012), (-0.06, 0.045, 0.028), (-0.25, 0.075, 0.040), (-0.60, 0.088, 0.045), (-0.98 + 0.05 * k, 0.095, 0.048))):
            for q in range(n):
                a = 2 * math.pi * q / n
                f = 1 + 0.28 * (j > 0) * math.sin(a * 5 + k)
                pos.append((x + w * f * math.cos(a), y, 0.058 + dd * f * math.sin(a)))
        netz(p, "stoff_fein", pos, n, 5, c, zu=True)
    out.append(p)
    return out


def kehren():
    out = []
    p = R("besen", worn=0.7, grime=0.12, ground=False)                             # lehnt an der Wand: unten z = 0,28, oben z = 0,03
    p.tube("eiche", [(0, 0.10, 0.27), (0, 1.38, 0.035)], 0.012, "#b98d5c", sides=8)
    p.place((0, 0.115, 0.268), rot(0, -10))
    p.box("eiche", (0, 0, 0), (0.30, 0.036, 0.055), "#a8432e", bevel=0.008)
    for r_ in range(3):
        for k in range(20):
            x = -0.14 + k * 0.0147
            p.box("matt", (x, -0.052, (r_ - 1) * 0.017), (0.011, 0.075, 0.013), mix("#c9a45e", "#6a4a2a", 0.12 * ((k * 3 + r_) % 4)), n=0, turn=rot(0, (r_ - 1) * -7, (k - 9.5) * 0.7))
    p.place()
    out.append(p)
    p = R("kehrblech", worn=0.6, grime=0.12, ao=0.08)
    p.b("lack", 0, 0.002, 0, 0.24, 0.004, 0.20, "#a8432e", bevel=0.001)
    for s in (-1, 1):
        p.b("lack", s * 0.119, 0.002, -0.01, 0.004, 0.045, 0.18, "#a8432e", n=0)
    p.b("lack", 0, 0.002, -0.10, 0.24, 0.06, 0.004, "#a8432e", n=0)
    p.tube("lack", [(0, 0.045, -0.10), (0, 0.07, -0.16), (0, 0.075, -0.25)], 0.011, "#a8432e", sides=8, flat=0.6)
    out.append(p)
    return out


ALL = [waschmaschine, trommelwaesche, trockner, nummern, waesche, automaten, wasch_technik, frisierstuhl, spiegelplatz, friseur_klein, haarpflege, kehren]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
