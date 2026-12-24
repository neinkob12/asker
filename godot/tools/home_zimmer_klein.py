"""Würfelregal mit Rahmen, Metallkiste, Turnschuhe, Rucksack, Kleiderständer, Korblampe, Lichtschalter (Auftrag 67), nach dem Video des Spielers."""
import math
from functools import partial

import numpy as np

from home_zimmer_stoff import bogen, gelegt, gitter, kissen, loft, normals
from shopkit import Shop, mix, rot, seed

SCHWARZ, HELL = "#1e1e20", "#e6e3dc"


def regal():
    """Weißes Würfelregal 2 × 2 auf kleinen Füßen, 0,70 breit, 0,79 hoch, 0,37 tief; oben vier schwarze Rahmen mit leerem Passepartout, Teller, Schälchen.
    In den Fächern Stoff, ein Korb und Tüten. Ursprung: Boden, Mitte, Rückseite bei z = -0,185."""
    p = Shop("wz_regal", ao=0.14)
    p.wear = 0.15
    W, H, D, U, t, i = 0.70, 0.79, 0.37, 0.10, 0.034, 0.014
    for x in (-1, 1):
        for z in (-1, 1):
            p.box("blech", (x * (W / 2 - 0.022), U / 2, z * (D / 2 - 0.022)), (0.028, U, 0.028), "#d5d2ca", bevel=0.002)
        p.box("lack", (x * (W / 2 - t / 2), (U + H) / 2, 0), (t, H - U, D), HELL, bevel=0.0015)
    for y in (U + t / 2, H - t / 2):
        p.box("lack", (0, y, 0), (W if y > 0.5 else W - 2 * t, t, D), HELL, bevel=0.0015)
    m = (U + H) / 2
    p.box("lack", (0, m, 0), (W - 2 * t, i, D - 0.004), HELL, bevel=0.001)
    for y0, y1 in ((U + t, m - i / 2), (m + i / 2, H - t)):
        p.box("lack", (0, (y0 + y1) / 2, 0), (i, y1 - y0, D - 0.004), HELL, bevel=0.001)
    p.box("matt", (0, m, -D / 2 + 0.003), (W - 2 * t, H - U - 2 * t, 0.004), "#cbc8c0", n=0)
    fw = (W - 2 * t - i) / 2
    fx = (fw + i) / 2
    # oben links dunkler Stoff und heller, oben rechts Graues über einem Korb; unten weiße Tasche, dunkle Decke
    y = m + i / 2 + 0.001
    for k, (c, mt, h) in enumerate((("#26262a", "strick", 0.045), ("#3a3c42", "stoff", 0.035), ("#1f1f22", "strick", 0.040), ("#2d2f34", "stoff", 0.038), ("#26262a", "strick", 0.042))):
        gelegt(p, mt, fw - 0.05 - 0.01 * k, 0.29, h, c, (-fx + 0.005 * k, y, 0.01), lagen=1, key="r%d" % k)
        y += h
    korb(p, (fx, m + i / 2 + 0.001, 0.0), 0.245, 0.26, 0.150, "#b7a489")
    kissen(p, "stoff", 0.235, 0.24, 0.13, "#85837d", "rk1", at=(fx, m + 0.105, 0.0), turn=rot(8, 4))
    korb(p, (fx, U + t + 0.001, 0.0), 0.255, 0.27, 0.190, "#d8d3c6")
    kissen(p, "stoff_fein", 0.24, 0.25, 0.13, "#d6d2c7", "rk2", at=(fx, U + t + 0.135, 0.0), turn=rot(-5, 3))
    y = U + t + 0.001
    for k, (c, mt, h) in enumerate((("#4c4a48", "strick", 0.095), ("#8b8781", "strick", 0.085))):
        gelegt(p, mt, fw - 0.05, 0.30, h, c, (-fx, y, 0.0), lagen=1, key="u%d" % k)
        y += h
    # oben drauf
    rng = seed("rahmen")
    for k in range(4):
        w, h, r = 0.105, 0.150, 0.010
        p.place((-0.265 + k * 0.128, H + 0.0011, -0.085 + float(rng.uniform(-0.01, 0.01))), rot(float(rng.uniform(-7, 7)), -8))
        for s in (-1, 1):
            p.box("lack", (s * (w - r) / 2, h / 2, 0), (r, h, 0.014), SCHWARZ, bevel=0.0015)
            p.box("lack", (0, h / 2 + s * (h - r) / 2, 0), (w - 2 * r, r, 0.014), SCHWARZ, bevel=0.0015)
        p.box("karton", (0, h / 2, -0.004), (w - 0.012, h - 0.012, 0.004), "#6b5a45", n=0)
        p.box("papier", (0, h / 2, 0.002), (w - 2 * r + 0.002, h - 2 * r + 0.002, 0.0084), "#dedad0", n=0)
        p.box("karton", (0, h * 0.30, -0.018), (0.028, h * 0.60, 0.003), "#2a2826", n=0, turn=rot(0, 14))
    p.place()
    c = (0.225, H, 0.065)                                                    # Teller
    p.lathe("keramik", [(0.045, 0), (0.048, 0.003), (0.092, 0.012), (0.096, 0.016), (0.093, 0.0165), (0.060, 0.008), (0, 0.007)], "#dedbd3", seg=28, center=c)
    c = (0.010, H, 0.075)                                                    # Schälchen mit Kram
    p.lathe("keramik", [(0.026, 0), (0.030, 0.002), (0.050, 0.022), (0.052, 0.026), (0.049, 0.026), (0.028, 0.007), (0, 0.006)], "#3f6b52", seg=22, center=c)
    for k, (x, z, f) in enumerate(((0.010, 0.006, "#a83a38"), (-0.014, 0.010, "#c9c3b4"), (0.0, -0.014, "#8a3130"))):
        p.blob("plastik", (c[0] + x, H + 0.019, c[2] + z), (0.014, 0.011, 0.014), f, seg=10, rings=6)
    p.lathe("keramik", [(0.022, 0), (0.026, 0.004), (0.027, 0.045), (0.025, 0.045), (0.023, 0.008), (0, 0.007)], "#dcd8cd", seg=20, center=(-0.140, H, 0.080))
    p.solid((0, H / 2, 0), (W, H, D))
    return p


def korb(p, at, w, d, h, farbe):
    """Weicher Korb: runde Ecken, Wand mit Dicke, Wulst am Rand."""
    x0, y0, z0 = at
    def ring(k, y, n=20):
        return [(x0 + w / 2 * k * math.copysign(abs(math.cos(a)) ** 0.45, math.cos(a)), y0 + y, z0 + d / 2 * k * math.copysign(abs(math.sin(a)) ** 0.45, math.sin(a))) for a in np.linspace(0, math.tau, n, endpoint=False)]
    loft(p, "geflecht", [ring(0.90, 0), ring(0.97, h * 0.10), ring(1.0, h * 0.5), ring(0.98, h)], farbe, (True, False))
    r = np.array(ring(0.965, h))
    p.tube("geflecht", np.vstack([r, r[:1]]), 0.0065, mix(farbe, "#000000", 0.12), sides=6, cap=False)


def kiste():
    """Olivgrüne Metallkiste 0,80 × 0,41 × 0,42: Sicken, Deckel mit Kante, zwei Schnallen, Griffe."""
    p = Shop("wz_metallkiste", ao=0.16)
    p.wear = 0.45
    gr, dk, st = "#465038", "#3c4531", "#8f9397"
    p.rbox("lack", (0, 0.174, 0), (0.78, 0.340, 0.40), gr, bevel=0.010, n=1)
    p.rbox("lack", (0, 0.3755, 0), (0.80, 0.069, 0.42), gr, bevel=0.012, n=1)
    p.box("lack", (0, 0.3435, 0), (0.808, 0.008, 0.428), dk, bevel=0.002)
    for y in (0.085, 0.215):                                                # waagrechte Sicken rundum
        for s in (-1, 1):
            p.rbox("lack", (0, y, s * 0.200), (0.70, 0.026, 0.010), gr, bevel=0.0048, n=1)
            p.rbox("lack", (s * 0.390, y, 0), (0.010, 0.026, 0.32), gr, bevel=0.0048, n=1)
    for x in (-0.24, 0, 0.24):                                              # Deckel
        p.rbox("lack", (x, 0.410, 0), (0.026, 0.008, 0.33), gr, bevel=0.0038, n=1)
    for sx in (-1, 1):                                                      # Eckwinkel
        for sz in (-1, 1):
            p.box("blech", (sx * 0.372, 0.022, sz * 0.182), (0.044, 0.040, 0.044), dk, bevel=0.005, n=0)
    for x in (-0.25, 0.25):                                                 # Kistenverschluss: Platte, Bügel, Hebel, Haken
        p.box("stahl", (x, 0.294, 0.2025), (0.044, 0.046, 0.004), st, bevel=0.001)
        p.box("stahl", (x, 0.372, 0.2125), (0.036, 0.026, 0.004), st, bevel=0.001)
        p.box("stahl", (x, 0.371, 0.2170), (0.028, 0.007, 0.007), st, bevel=0.0015)
        p.tube("stahl", [(x - 0.013, 0.300, 0.209), (x - 0.013, 0.366, 0.2185), (x - 0.009, 0.3745, 0.2195), (x + 0.009, 0.3745, 0.2195), (x + 0.013, 0.366, 0.2185), (x + 0.013, 0.300, 0.209)], 0.0022, "#a3a7ab", sides=6)
        p.box("stahl", (x, 0.286, 0.2085), (0.034, 0.044, 0.005), "#a3a7ab", bevel=0.002)
        p.rod("stahl", (x - 0.020, 0.300, 0.2075), (x + 0.020, 0.300, 0.2075), 0.0042, st, sides=8)
    for x, z, a in ((0, 0.2005, 0), (0.3905, 0, 90), (-0.3905, 0, -90)):     # Klappgriffe
        y = 0.262
        p.place((x, y, z), rot(a))
        for s in (-1, 1):
            p.box("stahl", (s * 0.072, 0, 0.003), (0.022, 0.034, 0.006), st, bevel=0.0015)
        p.tube("eisen", bogen([(-0.072, 0, 0.0075), (-0.072, -0.030, 0.0115), (-0.060, -0.044, 0.0125), (0.060, -0.044, 0.0125), (0.072, -0.030, 0.0115), (0.072, 0, 0.0075)], 3), 0.0050, "#2a2a2c", sides=7)
        p.place()
    p.solid((0, 0.205, 0), (0.80, 0.41, 0.42))
    return p


def turnschuhe():
    """Ein Paar weiße Schuhe mit dunkler Ferse, Spitzen nach +z."""
    p = Shop("wz_turnschuhe", ao=0.06)
    p.wear = 0.1
    for s, dreh in ((-1, 3), (1, -5)):
        q = Shop("wz_schuh")
        q.wear = 0.08
        nz, na = 21, 26
        zz = np.linspace(-1, 1, nz)

        def breite(t):                                                      # Leisten: Ferse schmal, Ballen breit, Spitze rund
            b = np.interp(t, [-1, -0.92, -0.75, -0.3, 0.1, 0.45, 0.75, 0.92, 1], [0.010, 0.022, 0.030, 0.032, 0.038, 0.043, 0.037, 0.024, 0.008])
            return b
        def innen(t):
            return 0.005 * np.sin((t + 0.4) * 1.9)
        hoch = lambda t: np.interp(t, [-1, -0.93, -0.75, -0.40, -0.12, 0.10, 0.42, 0.72, 0.92, 1], [0.070, 0.098, 0.100, 0.090, 0.094, 0.086, 0.061, 0.050, 0.040, 0.030])  # noqa: E731
        z = zz * 0.136
        um = [(breite(t) * 1.06 + innen(t), t * 0.141) for t in zz] + [(-breite(t) * 1.06 + innen(t), t * 0.141) for t in zz[::-1]]
        from shapely.geometry import Polygon
        q.place((0, 0, 0), rot(0, 90))                                      # Sohle: z der Platte zeigt nach unten
        q.plate("gummi", Polygon([(x, zq) for x, zq in um]).buffer(0.003, quad_segs=3).simplify(0.0008), -0.027, 0.0, "#e3e1da", bevel=0.004)
        q.place()
        rings, col = [], []
        weiss, dunkel, loch = (np.array(__import__("shopkit").srgb(c)) for c in ("#dcdad4", "#38383c", "#1a1a1c"))
        for t, zq in zip(zz, z):
            r = []
            for j in range(na):
                a = math.tau * j / na
                c, si = math.cos(a), math.sin(a)
                x = breite(t) * math.copysign(abs(c) ** 0.62, c) * (1 - 0.16 * max(si, 0) ** 2 * (1 if t < 0.4 else 0.4)) + innen(t)
                h = hoch(t)
                y = 0.024 + (h - 0.024) * max(si, 0) ** 0.62
                f = weiss
                if -0.86 < t < -0.02 and si > 0.80:                          # Einstieg: Kragen bleibt stehen, innen geht es hinunter
                    y = 0.040 + 0.010 * (t + 0.86)
                    x = innen(t) + (x - innen(t)) * 1.15
                    f = loch
                elif t < -0.62:
                    f = dunkel
                r.append((x, y, zq))
                col.append(f)
            rings.append(r)
        g = np.array(rings)
        a = np.arange(nz - 1)[:, None] * na + np.arange(na)
        b = np.arange(nz - 1)[:, None] * na + (np.arange(na) + 1) % na
        tri = np.concatenate([np.stack([a, b, b + na], -1).reshape(-1, 3), np.stack([a, b + na, a + na], -1).reshape(-1, 3)])
        pos = g.reshape(-1, 3)
        n = normals(pos, tri)
        if n[na * 15 + na // 4][1] < 0:
            n, tri = -n, tri[:, [0, 2, 1]]
        c3 = np.array(col)                                                  # Farbe je Viereck: scharfe Kante zwischen Leder, Ferse und Einstieg
        vier = np.concatenate([np.stack([a, b, b + na, a + na], -1).reshape(-1, 4)] * 2)
        def fq(v):
            k = c3[v]
            return loch if (np.abs(k - loch).sum(1) < 1e-6).sum() >= 3 else dunkel if (np.abs(k - dunkel).sum(1) < 1e-6).sum() >= 3 else weiss
        q.add("stoff_fein", pos[tri].reshape(-1, 3), n[tri].reshape(-1, 3), np.arange(tri.size).reshape(-1, 3), np.repeat([fq(v) for v in vier], 3, axis=0))
        for e, d in ((0, -1), (nz - 1, 1)):
            m = g[e].mean(axis=0)
            q.add("stoff_fein", np.vstack([[m], g[e]]), [(0, 0, d)] * (na + 1), [(0, 1 + j, 1 + (j + 1) % na) for j in range(na)], np.vstack([[col[e * na]], col[e * na:e * na + na]]))
        # Zunge und Schnürung
        zu = [[(innen(-0.1) + w * k, y + 0.0016 * (1 - k * k), zq) for k in (-1, -0.5, 0, 0.5, 1)] + [(innen(-0.1) + w * k, y - 0.004, zq - 0.002) for k in (1, 0, -1)]
              for w, y, zq in ((0.019, 0.066, 0.044), (0.020, 0.084, 0.018), (0.021, 0.098, -0.006), (0.019, 0.112, -0.020))]
        loft(q, "stoff_fein", zu, "#cfcdc6", (True, True))
        for k in range(5):
            zq = 0.044 - k * 0.0115
            t = zq / 0.136
            y = hoch(t) + 0.0032
            x0 = innen(t)
            q.tube("stoff", [(x0 - 0.0225, y - 0.0085, zq), (x0 - 0.012, y - 0.0005, zq), (x0, y + 0.0014, zq + 0.001), (x0 + 0.012, y - 0.0005, zq), (x0 + 0.0225, y - 0.0085, zq)], 0.0026, "#ecebe6", sides=5, flat=0.6)
        zq, y, x0 = -0.004, hoch(-0.03) + 0.004, innen(-0.03)
        for d in (-1, 1):                                                   # Schleife und Enden
            q.tube("stoff", bogen([(x0, y + 0.002, zq), (x0 + d * 0.014, y + 0.006, zq + 0.004), (x0 + d * 0.027, y - 0.004, zq + 0.010), (x0 + d * 0.018, y - 0.001, zq + 0.013), (x0, y + 0.002, zq + 0.002)], 2), 0.0020, "#ecebe6", sides=5)
            q.tube("stoff", bogen([(x0, y + 0.002, zq), (x0 + d * 0.012, y + 0.002, zq + 0.012), (x0 + d * 0.026, y - 0.010, zq + 0.026)], 2), 0.0020, "#ecebe6", sides=5)
        p.include(q, at=(s * 0.065, 0, 0.004 * s), turn=rot(dreh))
    return p


def rucksack():
    """Dunkler Rucksack, 0,32 breit, 0,50 hoch: hinten (−z) graue Rückenpolster und Tragegurte mit Querriemen, vorn ein Fach mit Reißverschluss."""
    p = Shop("wz_rucksack", ao=0.14)
    p.wear = 0.0
    c = "#232326"

    def sack(w, d, h, y0, zmitte, farbe, m=26, key=0.0, spitz=0.30, nr=13):
        ringe = []
        for i in range(nr):
            t = i / (nr - 1)
            k = min(1, (t / 0.10 + 0.55) if t < 0.045 else 1) * (1 - max((t - (1 - spitz)) / spitz, 0) ** 2.4 * 0.80)
            kt = min(1, (t / 0.10 + 0.55) if t < 0.045 else 1) * (1 - max((t - (1 - spitz)) / spitz, 0) ** 2.4 * 0.72)
            falte = 1 + 0.018 * math.sin(t * 17 + key)
            r = []
            for a in np.linspace(0, math.tau, m, endpoint=False):
                x = w / 2 * k * math.copysign(abs(math.cos(a)) ** 0.55, math.cos(a)) * (1 + 0.012 * math.sin(a * 5 + t * 9))
                z = d / 2 * kt * math.copysign(abs(math.sin(a)) ** 0.60, math.sin(a)) * (falte if math.sin(a) > 0 else 0.92)
                r.append((x, y0 + h * t, zmitte + z))
            ringe.append(r)
        loft(p, "stoff", ringe, farbe, (True, True))
    sack(0.30, 0.17, 0.478, 0.002, 0.0, c)
    sack(0.24, 0.075, 0.235, 0.028, 0.096, "#2b2b2f", key=1.4, m=22, spitz=0.35, nr=10)
    # Reißverschluss des Hauptfachs im Bogen, vorn am Vorfach quer
    b = [(0.148 * math.cos(a), 0.30 + 0.155 * math.sin(a), 0.030) for a in np.linspace(0.15, math.pi - 0.15, 13)]
    b = [(-0.147, 0.21, 0.034)] + [q for q in b[::-1]] + [(0.147, 0.21, 0.034)]
    p.tube("matt", bogen(b, 1), 0.0045, "#131314", sides=6)
    p.tube("chrom", bogen([(-0.100, 0.212, 0.119), (0, 0.222, 0.1325), (0.100, 0.212, 0.119)], 5), 0.0028, "#77797d", sides=6)
    p.box("chrom", (0.086, 0.203, 0.1265), (0.006, 0.020, 0.002), "#a3a7ab", n=0)
    # Tragschlaufe, Schultergurte hinten
    p.tube("stoff", bogen([(-0.045, 0.462, -0.020), (-0.036, 0.500, -0.024), (0, 0.512, -0.026), (0.036, 0.500, -0.024), (0.045, 0.462, -0.020)], 4), 0.0095, "#2f2f33", sides=8, flat=0.45)
    for s in (-1, 1):
        q = bogen([(s * 0.050, 0.440, -0.050), (s * 0.078, 0.420, -0.094), (s * 0.096, 0.30, -0.112), (s * 0.108, 0.16, -0.104), (s * 0.122, 0.06, -0.066)], 3)
        p.tube("stoff", q, np.interp(np.linspace(0, 1, len(q)), [0, 0.2, 0.7, 1], [0.022, 0.028, 0.024, 0.010]), "#85878a", sides=8, flat=0.35)
        p.rbox("stoff", (s * 0.060, 0.215, -0.0800), (0.070, 0.25, 0.018), "#4a4c50", bevel=0.008, n=1)
    for y, z in ((0.335, -0.112), (0.205, -0.109)):
        p.tube("stoff", bogen([(-0.100, y, z), (0, y - 0.006, z - 0.004), (0.100, y, z)], 3), 0.0105, "#7b7d80", sides=6, flat=0.35)
    p.box("plastik", (0, 0.329, -0.1165), (0.034, 0.024, 0.008), "#2a2a2c", bevel=0.003)
    return p


def korblampe(an):
    """Pendelleuchte wie eine Flasche ohne Boden: enger Hals, weiter Bauch, dicht geflochten, unten ein dunkler Ring und ein offener Rand. Ursprung an der Decke."""
    p = Shop("wz_korblampe_" + ("an" if an else "aus"), ground=False, ao=0.0)
    p.wear = 0.0
    p.lathe("plastik", [(0, -0.026), (0.020, -0.026), (0.046, -0.012), (0.050, 0.0)], "#dedbd2", seg=22)
    y0, L, R = -0.45, 0.62, 0.188                                           # Oberkante, Länge, Radius
    p.tube("stoff", [(0, -0.02, 0), (0, -0.25, 0), (0, y0 - 0.30, 0)], 0.0033, "#dcd8cc", sides=6)
    p.lathe("plastik", [(0, y0 - 0.375), (0.021, y0 - 0.375), (0.023, y0 - 0.370), (0.022, y0 - 0.320), (0.015, y0 - 0.300), (0.0034, y0 - 0.290)], "#e2dfd6", seg=16)
    prof = np.array([(0, .37), (.10, .375), (.17, .42), (.24, .55), (.32, .70), (.42, .84), (.55, .94), (.70, .995), (.80, 1.0), (1.0, .985)])

    def rad(t):
        return np.interp(t, prof[:, 0], prof[:, 1]) * R
    g = 0.30 if an else 0.0
    farben = ("#d3a065", "#c8925a", "#d9ac72", "#cb985e")
    m = 26                                                                  # Rippen

    def band(pts, nn, quer, b, farbe):
        """Flaches Band mit Vorder- und Rückseite."""
        pts, nn, quer = (np.asarray(v, float) for v in (pts, nn, quer))
        e = len(pts)
        i = np.arange(e - 1)
        tri = np.concatenate([np.stack([i, i + 1, e + i + 1], 1), np.stack([i, e + i + 1, e + i], 1)])
        pos = np.vstack([pts - quer * b, pts + quer * b])
        if np.cross(pos[tri[0, 1]] - pos[tri[0, 0]], pos[tri[0, 2]] - pos[tri[0, 0]]) @ nn[0] < 0:
            tri = tri[:, [0, 2, 1]]
        n2 = np.vstack([nn, nn])
        p.add("eiche", pos + n2 * 0.0006, n2, tri, farbe)
        p.add("eiche", pos - n2 * 0.0006, -n2, tri[:, [0, 2, 1]], mix(farbe, "#ffffff", 0.10))
    p.glow = g
    for k in range(m):                                                      # senkrechte Rippen
        a = math.tau * k / m
        t = np.concatenate([np.linspace(0.005, 0.905, 9)])
        r = rad(t)
        d = np.array((math.cos(a), 0, math.sin(a)))
        band(d * r[:, None] + np.outer(y0 - t * L, (0, 1, 0)), np.tile(d, (len(t), 1)), np.tile((-math.sin(a), 0, math.cos(a)), (len(t), 1)), 0.0033, farben[k % 4])
    n = 32                                                                  # umlaufende Halme, über und unter den Rippen
    for i in range(n):
        t = 0.012 + (0.885 - 0.012) * i / (n - 1)
        a = np.linspace(0, math.tau, m + 1)
        w = np.where(np.arange(m + 1) % 2 == i % 2, 1, -1) * 0.0030
        r = rad(t) + w
        d = np.column_stack([np.cos(a), 0 * a, np.sin(a)])
        steig = (rad(t + 0.01) - rad(t - 0.01)) / (0.02 * L)
        quer = np.column_stack([-d[:, 0] * steig, np.ones(len(a)), -d[:, 2] * steig])
        quer /= np.linalg.norm(quer, axis=1, keepdims=True)
        band(d * r[:, None] + np.outer(np.full(len(a), y0 - t * L) + 0.0012 * np.sin(a * 3 + i * 2.1), (0, 1, 0)), d, quer, 0.0078, farben[(i * 3) % 4])
    for s in (-1, 1):                                                       # offener Rand: schräge Halme über Kreuz
        for k in range(m):
            a = math.tau * (k + np.linspace(0, 1.0 * s, 2)) / m
            t = np.linspace(0.915, 0.988, 2)
            d = np.column_stack([np.cos(a), 0 * a, np.sin(a)])
            pts = d * (rad(t) + s * 0.0014)[:, None] + np.outer(y0 - t * L, (0, 1, 0))
            v = np.gradient(pts, axis=0)
            q = np.cross(v, d)
            band(pts, d, q / np.linalg.norm(q, axis=1, keepdims=True), 0.0030, farben[(k + 1) % 4])
    def reif(t, dicke, farbe, flach=1.0, extra=0.0):
        r = rad(t) + extra
        p.tube("eiche", [(r * math.cos(a), y0 - t * L, r * math.sin(a)) for a in np.linspace(0, math.tau, 33)], dicke, farbe, sides=6, cap=False)
    p.glow = g * 0.15
    for t in (0.899, 0.914):
        reif(t, 0.0060, "#6b4526", extra=0.001)
    p.glow = g
    reif(0.990, 0.0065, "#c9945a")
    reif(0.004, 0.0050, "#b98850")
    for k in range(3):                                                      # Tragstern im Hals
        a = k * math.tau / 3
        p.rod("eisen", (0.012 * math.cos(a), y0 - 0.306, 0.012 * math.sin(a)), (rad(0.30) * 0.98 * math.cos(a), y0 - 0.186, rad(0.30) * 0.98 * math.sin(a)), 0.0016, "#b9b5aa", sides=5)
    p.glow = 3.0 if an else 0.0
    yb = y0 - 0.375
    p.lathe("licht" if an else "keramik", [(0.0, yb - 0.108), (0.020, yb - 0.102), (0.036, yb - 0.084), (0.041, yb - 0.062), (0.036, yb - 0.040), (0.022, yb - 0.016), (0.0145, yb + 0.002)], "#ffdb99" if an else "#e9e4d6", seg=20)
    return p


def staender():
    """Schmaler weißer Ständer aus Rohr neben der Küchentür, darüber graue Kleider. Ursprung: Boden, Mitte; Breite x."""
    p = Shop("wz_kleiderstaender", ao=0.12)
    p.wear = 0.1
    w = "#dcdad3"
    for s in (-1, 1):
        for z in (-1, 1):
            p.tube("lack", [(s * 0.235, 0.004, z * 0.150), (s * 0.235, 0.42, z * 0.018), (s * 0.235, 0.74, -z * 0.085)], 0.0085, w, sides=8)
            p.lathe("gummi", [(0.012, 0), (0.012, 0.022), (0.009, 0.024)], "#cfccc4", seg=10, center=(s * 0.235, 0, z * 0.148))
    for z in (-0.085, 0.085):
        p.rod("lack", (-0.235, 0.74, z), (0.235, 0.74, z), 0.0085, w, sides=8)
    for z, y in ((-0.112, 0.14), (0.112, 0.14)):
        p.rod("lack", (-0.235, y, z), (0.235, y, z), 0.0065, w, sides=8)
    # Tücher über den Stangen: vorn und hinten ungleich lang, mit Falten
    for i, (x, z, br, vorn, hint, c, mat) in enumerate(((-0.105, 0.085, 0.235, 0.40, 0.30, "#8b8b84", "stoff"), (0.115, 0.085, 0.215, 0.33, 0.38, "#a3a29a", "strick"), (0.02, -0.085, 0.35, 0.36, 0.42, "#6f716c", "stoff"))):
        g, tri = gitter(19, 15)
        u, v = g[:, 0] * 2 - 1, g[:, 1]
        l = v * (vorn + hint) - hint                                        # Lauf über die Stange
        rr = 0.0125
        bogenl = rr * math.pi / 2
        th = np.clip(l / rr, -math.pi / 2, math.pi / 2)
        tief = np.maximum(np.abs(l) - bogenl, 0)
        amp = np.minimum(tief / 0.12, 1)
        f = np.sin(u * 7.5 + i * 2 + np.sign(l) * 0.8) * 0.014 + np.sin(u * 15 + i) * 0.005
        yy = 0.74 + rr * np.cos(th) - tief + 0.020 * np.sin(u * 3 + i) * amp
        zz = z + rr * np.sin(th) + np.sign(l) * amp * (0.010 + 0.018 * np.minimum(tief / 0.3, 1)) + f * amp
        xx = x + u * br / 2 * (1 - 0.10 * amp + 0.05 * np.sin(tief * 9 + i))
        q = np.column_stack([xx, yy, zz])
        n = normals(q, tri)
        ob = np.abs(l) < 0.01
        if n[ob][:, 1].sum() < 0:
            tri, n = tri[:, [0, 2, 1]], -n
        p.add(mat, q + n * 0.002, n, tri, c)
        p.add(mat, q - n * 0.002, -n, tri[:, [0, 2, 1]], mix(c, "#000000", 0.12))
    return p


def schalter():
    """Lichtschalter: Rahmen, Wippe leicht gekippt. Ursprung an der Wand."""
    p = Shop("wz_lichtschalter", ground=False, ao=0.0)
    p.wear = 0.05
    p.box("plastik", (0, 0, 0.0045), (0.085, 0.085, 0.009), "#e6e3da", bevel=0.003, n=2)
    p.box("matt", (0, 0, 0.0092), (0.058, 0.063, 0.0012), "#9c998f", n=0)
    p.box("plastik", (0, 0, 0.0105), (0.055, 0.060, 0.007), "#eae8e0", bevel=0.0022, n=2, turn=rot(0, 3.5))
    return p


BUILD = [regal, kiste, turnschuhe, rucksack, staender, partial(korblampe, True), partial(korblampe, False), schalter]
