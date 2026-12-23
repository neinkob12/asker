"""Buchladen (Auftrag 64): Bücher in Reihen, Stapeln und Auslagen, hohe Regale mit Leiter, Büchertisch, Zeitungen, Postkarten, Leseecke."""
import math

import numpy as np

import shopkit
from shopretail_dock import Angedockt
from shopretail_kit import R, dreh, mix, seed
from shopretail_base import OAK, WALNUT, regal_holz, smooth

SEITEN = "#e6d8b8"


def buch(p, t, h, d, k, rng=None, seiten=SEITEN):
    """Stehendes Buch: Rücken nach +z bei z = 0, Mitte x = 0, unten y = 0. `k` = Nummer des Rückens. Runder Rücken, Schnitt liegt tiefer als der Deckel."""
    cell = "spine%02d" % (k % 64)
    c = np.array(shopkit.SHEET.mean(cell))
    side = tuple(c * 0.86)
    r = t * 0.16
    xs = [(-t / 2, -r), (-t / 4, -r * 0.25), (t / 4, -r * 0.25), (t / 2, -r)]
    us = [0.0, 0.25, 0.75, 1.0]
    for i, slant in ((0, -0.8), (1, 0.0), (2, 0.8)):
        (x0, z0), (x1, z1) = xs[i], xs[i + 1]
        p.quad(cell, [(x0, 0, z0), (x1, 0, z1), (x1, h, z1), (x0, h, z0)], (us[i], 0, us[i + 1], 1),
               nrm=[(-0.9 if i == 0 else 0, 0, 1), (0 if i == 0 else 0.9 if i == 2 else 0, 0, 1), (0 if i == 0 else 0.9 if i == 2 else 0, 0, 1), (-0.9 if i == 0 else 0, 0, 1)])
    e = min(0.003, t * 0.15)                                                       # Deckelstärke
    p.flat4("papier", [(-t / 2 + e, h - 0.004, -r), (t / 2 - e, h - 0.004, -r), (t / 2 - e, h - 0.004, -d + 0.004), (-t / 2 + e, h - 0.004, -d + 0.004)], seiten)
    for s in (-1, 1):
        a, b = s * t / 2, s * (t / 2 - e)
        q = [(b, h, -r), (a, h, -r), (a, h, -d), (b, h, -d)]
        p.add("papier", q, [(0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], side)
        p.add("papier", [(a, 0, -r), (a, 0, -d), (a, h, -d), (a, h, -r)], [(s, 0, 0)] * 4, [(0, 1, 2), (0, 2, 3)], side)


def liegend(p, t, w, d, k, cover=None, x=0.0, y=0.0, z=0.0, turn=0.0, oben=True):
    """Liegendes Buch, Rücken nach −x, Titel oben lesbar von +z. `cover` = Nummer des Einbands (None: schlichte Fläche)."""
    keep = (np.array(p.at), np.array(p.turn))
    base = keep[0] + keep[1] @ np.array((x, y, z))
    p.place(base, keep[1] @ dreh(0, turn, 0))
    cell = "spine%02d" % (k % 64) if cover is None else "cover%02d" % (cover % 28)
    c = np.array(shopkit.SHEET.mean(cell))
    e = min(0.003, t * 0.15)
    p.box("papier", (0, e / 2, 0), (w, e, d), tuple(c * 0.8), bevel=0)
    if cover is None or not oben:
        p.box("papier", (0, t - e / 2, 0), (w, e, d), tuple(c * 0.92), bevel=0)
    else:
        p.box("papier", (0, t - e / 2, 0), (w, e, d), tuple(c * 0.86), bevel=0)
        p.quad(cell, [(-w / 2, t + 0.0004, d / 2), (w / 2, t + 0.0004, d / 2), (w / 2, t + 0.0004, -d / 2), (-w / 2, t + 0.0004, -d / 2)])
    a, b, f = w / 2 - 0.002, t - e, d / 2 - 0.003                                   # Schnitt: Seiten als feine Linien
    for q in ([(-a, e, f), (a, e, f), (a, b, f), (-a, b, f)], [(a, e, f), (a, e, -f), (a, b, -f), (a, b, f)], [(a, e, -f), (-a, e, -f), (-a, b, -f), (a, b, -f)],
              [(-a, e, -f), (-a, e, f), (-a, b, f), (-a, b, -f)]):
        p.quad("seiten", q, (0, 0, 1, min(t / 0.05, 1)))
    if cover is None:                                                              # Rücken nach vorn, Schrift läuft von links nach rechts
        z = d / 2 + 0.0004
        p.quad(cell, [(w / 2, 0, z), (w / 2, t, z), (-w / 2, t, z), (-w / 2, 0, z)])
    else:
        p.flat4("papier", [(-w / 2 - 0.0004, 0, -d / 2), (-w / 2 - 0.0004, 0, d / 2), (-w / 2 - 0.0004, t, d / 2), (-w / 2 - 0.0004, t, -d / 2)], tuple(c * 0.78))
    p.place(*keep)


def reihe(name, breite, hoch, k0):
    """Eine Regalreihe: Bücher in Gruppen gleicher Reihen, dazwischen Lücken mit schrägen Büchern oder einem liegenden Stapel."""
    p = R(name, ground=False, ao=0.045, worn=0.6, grime=0.0)
    rng = seed(name)
    x, end = -breite / 2, breite / 2
    k = k0
    front = 0.10
    luecke = rng.uniform(0.35, 0.7) * breite - breite / 2
    done = False
    while True:
        if not done and x > luecke:
            done = True
            if k0 % 3 == 0 and end - x > 0.26:                                     # liegender Stapel mit lesbaren Rücken
                y = 0.0
                w = float(rng.uniform(0.20, 0.23))
                for i in range(int(rng.integers(3, 6))):
                    t = float(rng.uniform(0.018, 0.036))
                    ww = w - i * 0.004 - float(rng.uniform(0, 0.012))
                    liegend(p, t, ww, 0.155, int(rng.integers(0, 64)), None, x + 0.012 + w / 2, y, front - 0.085 + float(rng.uniform(-0.006, 0.006)), float(rng.normal(0, 0.03)))
                    y += t
                x += w + 0.024
                continue
            if end - x > 0.24:                                                     # schräge Bücher, das erste lehnt am letzten geraden
                lean = float(rng.uniform(0.16, 0.30))
                for i in range(int(rng.integers(2, 4))):
                    t = float(rng.uniform(0.020, 0.036))
                    h = hoch * float(rng.uniform(0.72, 0.84))
                    a = lean + i * 0.008
                    p.place((x + math.sin(a) * h + t / 2 * math.cos(a), t / 2 * math.sin(a), front - float(rng.uniform(0, 0.012))), dreh(0, 0, a))
                    # um die untere linke Ecke gekippt: oben zeigt nach links
                    buch(p, t, h, 0.15, k)
                    x += t / math.cos(a) + 0.001
                    k += int(rng.integers(1, 9))
                p.place()
                x += math.sin(lean) * h + 0.012
                continue
        serie = rng.random() < 0.28
        n = int(rng.integers(3, 6)) if serie else 1
        t0 = float(np.clip(rng.gamma(4, 0.008), 0.014, 0.052))
        h0 = hoch * float(np.clip(rng.normal(0.83, 0.10), 0.62, 0.99))
        dd = float(rng.uniform(0.13, 0.17))
        tief = float(rng.uniform(0, 0.012))
        if x + t0 > end:
            break
        for i in range(n):
            if x + t0 > end:
                break
            wob = float(rng.normal(0, 0.006))
            p.place((x + t0 / 2, 0, front - tief - (0.0 if serie else float(rng.uniform(0, 0.006)))), dreh(0, 0, wob if not serie else 0.0))
            buch(p, t0, h0, dd, k)
            x += t0 + 0.0012
            if not serie:
                break
        k += int(rng.integers(1, 9))
    p.place()
    return p


def reihen():
    out = [reihe("buchreihe_%d" % i, 0.93, 0.29, i) for i in range(10)]
    # Einbände nach vorn: vier Bücher schräg angelehnt, dahinter weitere Stücke
    for j in range(3):
        p = R("buchfront_%d" % j, ground=False, ao=0.05, grime=0.0)
        rng = seed("front%d" % j)
        for i in range(5):
            x = -0.37 + i * 0.185
            h = 0.235 + float(rng.uniform(-0.012, 0.012))
            for q in range(2):
                p.place((x + float(rng.uniform(-0.004, 0.004)), 0.0, 0.085 - q * 0.026), dreh(-0.20, float(rng.normal(0, 0.03)), 0))
                w = 0.16
                c = np.array(shopkit.SHEET.mean("cover%02d" % ((j * 5 + i) % 28)))
                p.box("papier", (0, h / 2, -0.011), (w - 0.006, h - 0.008, 0.018), SEITEN, bevel=0)
                p.box("papier", (0, h / 2, -0.001), (w, h, 0.002), tuple(c * 0.86), bevel=0)
                p.box("papier", (0, h / 2, -0.021), (w, h, 0.002), tuple(c * 0.8), bevel=0)
                if q == 0:
                    p.label("cover%02d" % ((j * 5 + i) % 28), (0, h / 2, 0.0006), (w, h))
        p.place()
        p.b("eiche", 0, 0, 0.108, 0.93, 0.022, 0.010, OAK, bevel=0.002)
        p.b("eiche", 0, 0, 0.06, 0.93, 0.004, 0.10, OAK, n=0)
        out.append(p)
    return out


def stapel():
    """Stapel für Tisch und Boden. novitaet_*: gleiche Bücher mit Titel oben, buchstapel_*: bunt gemischt, Rücken nach vorn."""
    out = []
    for i in range(12):
        p = R("novitaet_%d" % i, ao=0.05, grime=0.0)
        rng = seed("nov%d" % i)
        y, t = 0.0, float(rng.uniform(0.020, 0.032))
        n = int(rng.integers(3, 8))
        for q in range(n):
            liegend(p, t, 0.150, 0.220, i, 2 * i, float(rng.normal(0, 0.003)), y, float(rng.normal(0, 0.003)), float(rng.normal(0, 0.035)), oben=q == n - 1)
            y += t + 0.0006
        out.append(p)
    for i in range(6):
        p = R("buchstapel_%d" % i, ao=0.05, grime=0.0, worn=0.8)
        rng = seed("stap%d" % i)
        y = 0.0
        n = int(rng.integers(4, 9))
        w = 0.25
        for q in range(n):
            t = float(rng.uniform(0.016, 0.040))
            ww = max(w - q * 0.006 + float(rng.normal(0, 0.012)), 0.19)
            liegend(p, t, ww, ww * 0.70, int(rng.integers(0, 64)), None, float(rng.normal(0, 0.006)), y, float(rng.normal(0, 0.006)), float(rng.normal(0, 0.09)))
            y += t + 0.0006
        p.marks["oben"] = (0, y, 0)
        out.append(p)
    return out


def einzeln():
    out = []
    for i in range(8):                                                             # Buch auf dem Drahtständer
        p = R("buch_staender_%d" % i, ao=0.05, grime=0.0)
        k = (3 * i + 1) % 28
        c = np.array(shopkit.SHEET.mean("cover%02d" % k))
        w, h = 0.155, 0.228
        p.place((0, 0.018, 0.02), dreh(-0.26, 0, 0))
        p.box("papier", (0.001, h / 2, -0.014), (w - 0.006, h - 0.008, 0.023), SEITEN, bevel=0)
        p.box("papier", (0, h / 2, -0.0012), (w, h, 0.0024), tuple(c * 0.86), bevel=0)
        p.box("papier", (0, h / 2, -0.0268), (w, h, 0.0024), tuple(c * 0.8), bevel=0)
        p.label("cover%02d" % k, (0, h / 2, 0.0004), (w, h))
        p.place()
        for s in (-1, 1):
            x = s * 0.045
            p.tube("stahl", smooth([(x, 0.036, 0.045), (x, 0.016, 0.042), (x, 0.004, 0.020), (x, 0.004, -0.085), (x, 0.03, -0.075), (x, 0.17, -0.048)], 3), 0.0022, "#9a9da0", sides=5)
        p.rod("stahl", (-0.045, 0.004, -0.02), (0.045, 0.004, -0.02), 0.0022, "#9a9da0", sides=5)
        out.append(p)
    p = R("buch_offen", ao=0.05, grime=0.05)                                       # aufgeschlagen, Seiten wölben sich
    w, d, n = 0.150, 0.215, 6
    p.b("papier", 0, 0, 0, 2 * w + 0.012, 0.003, d + 0.010, "#6e2a2c", bevel=0.001)
    for s in (-1, 1):
        f = lambda u: 0.004 + 0.020 * math.sin(min(u * 1.25, 1.0) * math.pi) ** 0.8 * (1 - 0.45 * u) + 0.004
        for i in range(n):
            u0, u1 = i / n, (i + 1) / n
            a, b = (s * u0 * w, f(u0)), (s * u1 * w, f(u1))
            nn = [(-(f(u + 0.02) - f(max(u - 0.02, 0))) / 0.04 / w * s, 1, 0) for u in (u0, u1, u1, u0)]
            pts = [(a[0], a[1], d / 2), (b[0], b[1], d / 2), (b[0], b[1], -d / 2), (a[0], a[1], -d / 2)]
            p.add("papier", pts, nn, [(0, 1, 2), (0, 2, 3)], "#efe6d0")
            for z in (-1, 1):
                p.flat4("papier", [(a[0], 0.003, z * d / 2), (b[0], 0.003, z * d / 2), (b[0], b[1], z * d / 2), (a[0], a[1], z * d / 2)], "#cfc0a0")
        for q in range(15):                                                        # Zeilen
            z = -d / 2 + 0.022 + q * 0.0118
            ln = (0.82 if q % 5 != 4 else 0.45) * w
            for (u0, u1) in ((0.12, 0.5), (0.5, 0.12 + ln / w * 0.92)):
                if u1 <= u0:
                    continue
                y = [f(u) + 0.0005 for u in (u0, u1)]
                p.add("matt", [(s * u0 * w, y[0], z + 0.0022), (s * u1 * w, y[1], z + 0.0022), (s * u1 * w, y[1], z - 0.0022), (s * u0 * w, y[0], z - 0.0022)], [(0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], "#8a8274")
    out.append(p)
    return out


def buchregal():
    """Hohes Ladenregal (1 m, 2,55 m) aus altem Nussbaum: Wangen mit Kanneluren, Konsolen, Kranz. Sechs Fächer, das unterste höher."""
    p = regal_holz("buchregal", 1.0, 2.55, 6, d=0.30)
    for s in (-1, 1):
        x = s * 0.474
        p.b("nussbaum", x, 0.0, 0.309, 0.052, 0.13, 0.022, mix(WALNUT, "#000000", 0.08), bevel=0.004)
        p.b("nussbaum", x, 0.13, 0.305, 0.044, 2.30, 0.012, WALNUT, bevel=0.003)
        for k in (-1, 0, 1):
            p.b("matt", x + k * 0.012, 0.18, 0.3113, 0.004, 2.18, 0.0005, mix(WALNUT, "#000000", 0.62), n=0)
        p.b("nussbaum", x, 2.40, 0.312, 0.054, 0.09, 0.030, mix(WALNUT, "#ffffff", 0.06), bevel=0.008, n=2)
    q = regal_holz("buchregal_schmal", 0.6, 2.55, 6, d=0.30)
    return [p, q]


def leiter():
    """Rollleiter: steht schräg an der Stange über den Regalen. Fuß bei z = 0,62, oben bei z = 0 auf 2,32 m."""
    p = R("buchleiter", ground=False, worn=0.95, grime=0.2, ao=0.1)
    fuss, kopf = np.array((0, 0.05, 0.62)), np.array((0, 2.36, 0.0))
    ax = kopf - fuss
    for s in (-1, 1):
        x = s * 0.20
        for a, b in ((0.0, 1.0),):
            m = fuss + ax * (a + b) / 2
            ang = math.atan2(-ax[2], ax[1])
            p.place((x, m[1], m[2]), dreh(-ang, 0, 0))
            p.box("eiche", (0, 0, 0), (0.026, float(np.linalg.norm(ax)), 0.062), "#8a5c34", bevel=0.004)
        p.place()
        p.tube("eisen", smooth([(x, 2.22, 0.06), (x, 2.36, 0.05), (x, 2.42, 0.0), (x, 2.36, -0.03)], 3), 0.008, "#2a2a2c", sides=6)
        p.lathe("gummi", [(0, -0.012), (0.046, -0.012), (0.050, -0.006), (0.050, 0.006), (0.046, 0.012), (0, 0.012)], "#2c2a28", at=(x * 1.12, 0.05, 0.62), turn=dreh(0, 0, math.pi / 2), seg=16)
        p.box("eisen", (x, 0.09, 0.61), (0.034, 0.10, 0.030), "#2a2a2c", bevel=0.002)
    for i in range(8):
        c = fuss + ax * (0.10 + i * 0.112)
        p.box("eiche", (0, c[1], c[2]), (0.39, 0.024, 0.085), "#9a6a3e", bevel=0.005)
    p.solid((0, 0.7, 0.45), (0.46, 1.4, 0.34))
    q = R("leiterstange", ground=False, ao=0.0)                                    # 1 m Messingrohr vor den Regalen, Ursprung in der Mitte
    q.rod("messing", (-0.5, 0, 0), (0.5, 0, 0), 0.011, "#b8893f", sides=10)
    q.rod("messing", (0, 0, 0), (0, 0, -0.045), 0.008, "#b8893f", sides=8)
    return [p, q]


def buechertisch():
    """Tisch für Neuerscheinungen: dicke Platte, gedrechselte Beine, unteres Bord für Nachschub."""
    p = R("buechertisch", worn=0.95, grime=0.2, split=0.35)
    w, d, h = 1.40, 0.90, 0.74
    for i in range(5):
        p.b("altholz", 0, h - 0.036, -d / 2 + d * (i + 0.5) / 5, w, 0.036, d / 5 - 0.002, mix("#a4703f", "#000000", 0.05 * (i % 2)), bevel=0.004)
    p.b("altholz", 0, h - 0.12, 0, w - 0.14, 0.085, d - 0.14, "#7c5230", bevel=0.003)
    prof = [(0.036, 0.0), (0.030, 0.02), (0.026, 0.05), (0.034, 0.09), (0.036, 0.15), (0.024, 0.22), (0.030, 0.36), (0.038, 0.46), (0.026, 0.52), (0.038, 0.545), (0.040, 0.56)]
    for sx in (-1, 1):
        for sz in (-1, 1):
            at = (sx * (w / 2 - 0.08), 0, sz * (d / 2 - 0.08))
            p.lathe("altholz", prof, "#8a5c34", at=at, seg=12)
            p.b("altholz", at[0], 0.55, at[2], 0.080, 0.10, 0.080, "#8a5c34", bevel=0.004)
    p.b("altholz", 0, 0.14, 0, w - 0.13, 0.024, d - 0.13, "#8a5c34", bevel=0.004)
    p.marks["oben"] = (0, h, 0)
    p.marks["unten"] = (0, 0.164, 0)
    p.solid((0, h / 2, 0), (w, h, d))
    return p


def staender():
    out = []
    p = R("zeitungsstaender", worn=0.8, ao=0.12)                                   # vier schräge Stufen: unten Zeitungen, darüber Zeitschriften
    w = 0.92
    for s in (-1, 1):
        for a, b in (((0.0, 0.0), (0.0, 1.36)), ((0.40, 0.0), (0.0, 1.36)), ((0.0, 0.02), (0.40, 0.02))):
            p.rod("eisen", (s * w / 2, a[1], a[0]), (s * w / 2, b[1], b[0]), 0.010, "#26272a", sides=6)
    rng = seed("zeitung")
    for i in range(4):
        y0, z0 = 0.16 + i * 0.29, 0.360 - i * 0.090
        p.b("blech", 0, y0, z0 - 0.030, w, 0.004, 0.070, "#33353a", bevel=0.001)
        p.b("blech", 0, y0, z0 + 0.006, w, 0.035, 0.003, "#33353a", bevel=0.001)
        p.place((0, y0, z0 - 0.050), dreh(-0.30, 0, 0))
        p.box("blech", (0, 0.13, -0.004), (w, 0.26, 0.003), "#33353a", bevel=0.001)
        p.place()
        n, cw, ch = (3, 0.262, 0.350) if i == 0 else (5, 0.172, 0.230)
        for j in range(n):
            x = -w / 2 + w * (j + 0.5) / n
            for q in range(2):
                p.place((x + float(rng.normal(0, 0.003)), y0 + 0.006 + q * 0.005, z0 - 0.014 - q * 0.007), dreh(-0.30, 0, float(rng.normal(0, 0.012))))
                cell = "news%d" % (j % 3) if i == 0 else "mag%d" % ((i * 5 + j) % 10)
                if q == 0:
                    p.box("papier", (0, ch / 2, -0.003), (cw, ch, 0.005), "#d9d2c0", bevel=0)
                    p.label(cell, (0, ch / 2, 0.0002), (cw, ch))
                else:
                    p.box("papier", (0, ch / 2, -0.003), (cw, ch, 0.005), "#c8c1b0", bevel=0)
        p.place()
    p.solid((0, 0.68, 0.2), (w, 1.36, 0.42))
    out.append(p)
    p = R("kartenstaender", worn=0.7, ao=0.08)                                     # Drehständer mit Postkarten und Stadtplänen
    p.lathe("eisen", [(0.20, 0), (0.20, 0.010), (0.17, 0.02), (0.03, 0.035), (0.014, 0.06), (0.012, 1.66), (0.03, 1.68), (0, 1.70)], "#2b2c30", seg=20)
    cards = ["bild%d" % i for i in range(8)] + ["plan"] * 2 + ["plakat%02d" % i for i in range(4)]
    k = 0
    for f in range(4):
        a = f * math.pi / 2
        for row in range(6):
            y = 0.34 + row * 0.215
            for col in (-1, 1):
                p.place((0, 0, 0), dreh(0, a, 0) @ dreh(0, 0, 0))
                cell = cards[(k * 5 + f) % len(cards)]
                k += 1
                land = cell.startswith("bild")
                cw, ch = (0.148, 0.105) if land else (0.095, 0.150)
                x = col * 0.080
                for zz in (0.158,):
                    p.box("papier", (x, y + ch / 2, zz - 0.004), (cw, ch, 0.007), "#e4ddcd", bevel=0)
                    p.label(cell, (x, y + ch / 2, zz), (cw, ch))
                p.rod("eisen", (x - 0.076, y - 0.002, 0.164), (x + 0.076, y - 0.002, 0.164), 0.0022, "#3a3b40", sides=4)
                p.rod("eisen", (x - 0.076, y + 0.030, 0.166), (x + 0.076, y + 0.030, 0.166), 0.0022, "#3a3b40", sides=4)
        p.place((0, 0, 0), dreh(0, a, 0))
        for s in (-1, 1):
            p.rod("eisen", (s * 0.160, 0.30, 0.160), (s * 0.160, 1.62, 0.160), 0.004, "#3a3b40", sides=5)
        for y in (0.30, 1.62):
            p.rod("eisen", (-0.160, y, 0.160), (0.160, y, 0.160), 0.004, "#3a3b40", sides=5)
            p.rod("eisen", (0, y, 0), (0.160, y, 0.160), 0.004, "#3a3b40", sides=5)
    p.place()
    p.solid((0, 0.85, 0), (0.36, 1.7, 0.36))
    out.append(p)
    p = R("lesezeichen", ao=0.05)                                                  # Tischständer mit bunten Lesezeichen und Quasten
    p.b("eiche", 0, 0, 0, 0.22, 0.020, 0.11, OAK, bevel=0.004)
    for r in range(2):
        for i in range(7):
            x = -0.084 + i * 0.028
            z = 0.018 - r * 0.036
            p.place((x, 0.018, z), dreh(-0.10, 0, 0))
            hh = 0.13 + r * 0.035
            cell = "spine%02d" % ((i * 9 + r * 5 + 3) % 64)
            p.box("papier", (0, hh / 2, -0.0008), (0.024, hh, 0.0012), "#efe8d8", bevel=0)
            p.quad(cell, [(-0.012, 0, 0.0002), (0.012, 0, 0.0002), (0.012, hh, 0.0002), (-0.012, hh, 0.0002)])
            p.rod("stoff", (0, hh, 0), (0.004, hh + 0.022, 0), 0.0016, ["#a33a32", "#2d5a88", "#c79a36"][i % 3], sides=4)
    p.place()
    out.append(p)
    return out


def leseecke():
    out = []
    p = R("stehlampe", worn=0.7, ao=0.06)                                          # Leselampe aus Messing mit Stoffschirm; marks „licht“
    p.lathe("messing", [(0.15, 0), (0.15, 0.012), (0.12, 0.026), (0.03, 0.036), (0.012, 0.06), (0.011, 1.40), (0, 1.40)], "#a87a36", seg=20)
    p.glow = 0.42
    p.lathe("stoff", [(0.205, 1.24), (0.135, 1.52)], "#f0d9a8", seg=24)
    p.glow = 0.6
    p.lathe("stoff", [(0.134, 1.52), (0.203, 1.24)], "#ffe9c0", seg=24)
    p.glow = 0.0
    p.lathe("messing", [(0.206, 1.236), (0.209, 1.240), (0.206, 1.246), (0.204, 1.241)], "#a87a36", seg=24)
    for a in range(3):                                                              # drei Streben halten den Schirm
        t = a * math.tau / 3
        p.rod("messing", (0, 1.39, 0), (0.158 * math.cos(t), 1.43, 0.158 * math.sin(t)), 0.003, "#a87a36", sides=5)
    p.marks["licht"] = (0, 1.36, 0)
    out.append(p)
    p = R("globus", worn=0.7, ao=0.05)
    p.lathe("nussbaum", [(0.085, 0), (0.085, 0.010), (0.06, 0.022), (0.016, 0.034), (0.012, 0.082), (0, 0.082)], "#5a3a22", seg=18)
    p.rod("messing", (0, 0.078, 0), (0.054, 0.088, 0), 0.006, "#a87a36", sides=6)
    p.place((0, 0.215, 0), dreh(0, 0, 0.40))
    rng = seed("globus")
    n, m = 18, 30
    pos, nrm, col, tri = [], [], [], []
    bl = [(rng.uniform(0, 6.28), rng.uniform(-1.0, 1.1), rng.uniform(0.25, 0.6)) for _ in range(9)]
    pt = lambda la, lo: np.array((math.cos(la) * math.cos(lo), math.sin(la), math.cos(la) * math.sin(lo)))
    for i in range(n):
        for j in range(m):
            q = [(math.pi * (a / n - 0.5), 2 * math.pi * b / m) for a, b in ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))]
            la, lo = math.pi * ((i + 0.5) / n - 0.5), 2 * math.pi * (j + 0.5) / m
            land = min(math.hypot((lo - a + math.pi) % (2 * math.pi) - math.pi, (la - b) * 1.2) / c for a, b, c in bl) < 1 + 0.25 * math.sin(lo * 7 + la * 5)
            k = len(pos)
            for a, b in q:
                pos.append(pt(a, b) * 0.125)
                nrm.append(pt(a, b))
                col.append([(0.66, 0.58, 0.36), (0.50, 0.54, 0.32), (0.74, 0.64, 0.44)][(i + j) % 3 if i % 4 else 1] if land else (0.24, 0.40, 0.48))
            tri += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    p.add("papier", pos, nrm, tri, np.array(col))
    ring = [(0, 0.138 * math.sin(t), 0.138 * math.cos(t)) for t in np.linspace(-math.pi / 2, math.pi / 2, 12)]
    p.tube("messing", [(z * 0 + 0.0, y, -z) for (_, y, z) in ring], 0.004, "#a87a36", sides=5)
    p.place()
    out.append(p)
    p = R("tritthocker", worn=1.0, grime=0.25)
    for i, (y, z, dd) in enumerate(((0.22, 0.15, 0.20), (0.44, -0.05, 0.22))):
        p.b("altholz", 0, y - 0.022, z, 0.40, 0.022, dd, "#9a6a3e", bevel=0.005)
    for s in (-1, 1):
        x = s * 0.17
        p.b("altholz", x, 0, -0.06, 0.022, 0.42, 0.20, "#8a5c34", bevel=0.004)
        p.b("altholz", x, 0, 0.15, 0.022, 0.20, 0.18, "#8a5c34", bevel=0.004)
    p.solid((0, 0.2, 0.04), (0.4, 0.4, 0.42))
    out.append(p)
    p = R("tasse", ao=0.04, worn=0.4)
    p.lathe("keramik", [(0.026, 0), (0.030, 0.004), (0.038, 0.05), (0.040, 0.085), (0.037, 0.085), (0.034, 0.05), (0.024, 0.008)], "#e9e2d2", seg=18)
    p.lathe("feucht", [(0.0355, 0.070), (0, 0.070)], "#3a2010", seg=18)
    p.tube("keramik", smooth([(0.037, 0.070, 0), (0.060, 0.066, 0), (0.060, 0.032, 0), (0.035, 0.024, 0)], 3), 0.0045, "#e9e2d2", sides=6)
    out.append(p)
    p = R("buchtuete", ao=0.05)                                                    # Papiertüte des Ladens an der Kasse
    for s in (-1, 1):
        p.b("karton", 0, 0, s * 0.045, 0.22, 0.28, 0.001, "#c49a66", n=0)
        p.b("karton", s * 0.11, 0, 0, 0.001, 0.28, 0.09, "#b88e5c", n=0)
        p.tube("karton", smooth([(-0.04, 0.27, s * 0.046), (-0.035, 0.335, s * 0.046), (0.035, 0.335, s * 0.046), (0.04, 0.27, s * 0.046)], 3), 0.003, "#a87d4c", sides=5)
    p.b("karton", 0, 0.004, 0, 0.21, 0.001, 0.085, "#8a6840", n=0)
    out.append(p)
    return out


ALL = [reihen, stapel, einzeln, buchregal, leiter, buechertisch, staender, leseecke]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
