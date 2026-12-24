"""Wandregal, Metallkiste, Turnschuhe, Rucksack, Korblampe, Lichtschalter (Auftrag 67)."""
import math
from functools import partial

import numpy as np

from home_zimmer_stoff import bogen, gitter, loft, normals
from shopkit import Shop, mix, rot, seed

SCHWARZ, WEISS, HOLZ = "#1e1e20", "#e6e3dc", "#a88055"


def cells(s):
    # vier kleine Bilder: gedämpfte Hügel, Wasser, Formen
    for i, (h, a, b, c) in enumerate((("#cfc9b8", "#a7a48f", "#7f8574", "#5f6a5e"), ("#d3c8b4", "#b7a98d", "#8c9a9c", "#6e7f84"), ("#c8c4b8", "#9ea39b", "#a08d74", "#6b6253"), ("#d6d0c0", "#c2a98a", "#94917f", "#6a6d62"))):
        im, d = s.cell("wz_bild%d" % i, 72, 112, h)
        d.ellipse((40 - i * 7, 18 + i * 4, 56 - i * 7, 34 + i * 4), fill=a)
        r = seed("bild%d" % i)
        for k, f in enumerate((a, b, c)):
            y = 52 + k * 18
            d.polygon([(0, 112), (0, y + int(r.integers(-8, 8)))] + [(x, y + int(r.integers(-9, 9))) for x in (18, 36, 54)] + [(72, y + int(r.integers(-8, 8))), (72, 112)], fill=f)


def regal():
    """Brett 1,75 × 0,20 auf zwei Winkeln, darauf sieben Rahmen und vier Dosen. Ursprung: Wand, Mitte des Bretts."""
    p = Shop("wz_wandregal", ground=False, ao=0.06)
    p.wear = 0.15
    p.box("lack", (0, 0, 0.1005), (1.75, 0.028, 0.199), "#dedbd3", bevel=0.002)
    for x in (-0.70, 0.70):
        p.box("stahl", (x, -0.0735, 0.0025), (0.026, 0.119, 0.004), "#b0b4b8", n=0)
        p.box("stahl", (x, -0.0160, 0.083), (0.026, 0.004, 0.160), "#b0b4b8", n=0)
        p.tube("stahl", [(x, -0.118, 0.006), (x, -0.075, 0.075), (x, -0.020, 0.148)], 0.006, "#b0b4b8", sides=6, flat=0.6)
        for y in (-0.045, -0.105):
            p.lathe("chrom", [(0.006, 0), (0.0045, 0.002), (0, 0.0024)], "#8f9397", seg=8, axis="z", center=(x, y, 0.0044))
    rng = seed("regal")
    for i in range(7):
        h = float(rng.uniform(0.125, 0.20))
        c = SCHWARZ if i % 3 else HOLZ
        t = rot(float(rng.uniform(-8, 8)), -7)
        z = 0.045
        p.place((0.75 - i * 0.17, 0.0145 + 0.0008, z), t)
        w, r = 0.12, 0.013
        for s in (-1, 1):
            p.box("lack" if i % 3 else "eiche", (s * (w - r) / 2, h / 2, 0), (r, h, 0.014), c, bevel=0.002)
            p.box("lack" if i % 3 else "eiche", (0, h / 2 + s * (h - r) / 2, 0), (w - 2 * r, r, 0.014), c, bevel=0.002)
        p.box("karton", (0, h / 2, -0.003), (w - 0.012, h - 0.012, 0.006), "#8a7458", n=0)
        p.box("papier", (0, h / 2, 0.0012), (w - 2 * r, h - 2 * r, 0.0016), "#dcd7c9", n=0)
        p.label("wz_bild%d" % (i % 4), (0, h / 2, 0.0022), (w - 2 * r - 0.024, h - 2 * r - 0.026))
        p.box("karton", (0, h * 0.30, -0.013), (0.030, h * 0.58, 0.003), "#4a4034", n=0, turn=rot(0, 12))
    p.place()
    for i, (c, k) in enumerate((("#a5383a", "#b9bdc0"), (WEISS, "#c9c5ba"), ("#4a6a88", "#b9bdc0"), ("#c39c36", "#b9bdc0"))):
        h = 0.10 + 0.03 * (i % 2)
        at = (-0.47 - i * 0.09, 0.014, 0.10)
        p.lathe("lack", [(0.0255, 0), (0.0275, 0.003), (0.0275, h - 0.014)], c, seg=20, center=at)
        p.lathe("alu", [(0.0290, h - 0.016), (0.0290, h - 0.002), (0.0275, h), (0, h)], k, seg=20, center=at)
    return p


def kiste():
    """Olivgrüne Metallkiste 0,80 × 0,41 × 0,42: Sicken, Deckel mit Kante, zwei Schnallen, Griffe."""
    p = Shop("wz_metallkiste", ao=0.16)
    p.wear = 0.45
    gr, dk, st = "#465038", "#3c4531", "#8f9397"
    p.rbox("lack", (0, 0.174, 0), (0.78, 0.340, 0.40), gr, bevel=0.010, n=2)
    p.rbox("lack", (0, 0.3755, 0), (0.80, 0.069, 0.42), gr, bevel=0.012, n=2)
    p.box("lack", (0, 0.3435, 0), (0.808, 0.008, 0.428), dk, bevel=0.002)
    for y in (0.085, 0.215):                                                # waagrechte Sicken rundum
        for s in (-1, 1):
            p.rbox("lack", (0, y, s * 0.200), (0.70, 0.026, 0.010), gr, bevel=0.0048, n=2)
            p.rbox("lack", (s * 0.390, y, 0), (0.010, 0.026, 0.32), gr, bevel=0.0048, n=2)
    for x in (-0.24, 0, 0.24):                                              # Deckel
        p.rbox("lack", (x, 0.410, 0), (0.026, 0.008, 0.33), gr, bevel=0.0038, n=1)
    for sx in (-1, 1):                                                      # Eckwinkel
        for sz in (-1, 1):
            p.box("blech", (sx * 0.372, 0.022, sz * 0.182), (0.044, 0.040, 0.044), dk, bevel=0.005)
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
        q.add("leder", pos, n, tri, np.array(col))
        for e, d in ((0, -1), (nz - 1, 1)):
            m = g[e].mean(axis=0)
            q.add("leder", np.vstack([[m], g[e]]), [(0, 0, d)] * (na + 1), [(0, 1 + j, 1 + (j + 1) % na) for j in range(na)], np.vstack([[col[e * na]], col[e * na:e * na + na]]))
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
    """Schwarzer Rucksack, lehnt mit dem Rücken nach hinten: 0,30 breit, 0,17 tief, 0,50 hoch; Vorfach mit Reißverschluss, Schlaufe."""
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
        p.tube("stoff", q, np.interp(np.linspace(0, 1, len(q)), [0, 0.2, 0.7, 1], [0.022, 0.028, 0.024, 0.010]), "#29292c", sides=8, flat=0.35)
    return p


def korblampe(an):
    """Pendelleuchte: Baldachin, Kabel, Fassung, Korb aus flachen Bändern (zwei Lagen über Kreuz, abwechselnd oben und unten). Ursprung an der Decke."""
    p = Shop("wz_korblampe_" + ("an" if an else "aus"), ground=False, ao=0.0)
    p.wear = 0.0
    p.lathe("plastik", [(0, -0.026), (0.020, -0.026), (0.046, -0.012), (0.050, 0.0)], "#2a2622", seg=22)
    p.tube("stoff", [(0, -0.02, 0), (0, -0.30, 0), (0, -0.565, 0)], 0.0033, "#26221e", sides=6)
    p.lathe("nussbaum", [(0, -0.655), (0.021, -0.655), (0.023, -0.650), (0.022, -0.600), (0.017, -0.580), (0.006, -0.560), (0.0034, -0.555)], "#7a5636", seg=18)
    glut = 0.34 if an else 0.0
    prof = np.array([(-0.600, 0.052), (-0.625, 0.080), (-0.65, 0.103), (-0.72, 0.133), (-0.80, 0.157), (-0.88, 0.176), (-0.96, 0.190), (-1.030, 0.191)])
    yy = np.linspace(-0.605, -1.028, 15)
    rr = np.interp(-yy, -prof[:, 0], prof[:, 1])
    stroh = ("#d6a468", "#c8925a", "#dcb077", "#cd9a60")
    m = 18
    p.glow = glut
    for richtung in (-1, 1):
        for k in range(m):
            pts, nn = [], []
            for i, (y, r) in enumerate(zip(yy, rr)):
                a = math.tau * k / m + richtung * i * math.pi / m * 0.5
                kreuz = (i % 4)                                             # an jeder zweiten Lage kreuzen sich die Bänder
                hoch = {0: 1, 1: 0, 2: -1, 3: 0}[kreuz] * richtung * (1 if k % 2 == 0 else 1)
                q = r + 0.0022 * hoch
                pts.append((q * math.cos(a), y, q * math.sin(a)))
                nn.append((math.cos(a), 0.35, math.sin(a)))
            pts, nn = np.array(pts), np.array(nn)
            nn /= np.linalg.norm(nn, axis=1, keepdims=True)
            d = np.gradient(pts, axis=0)
            quer = np.cross(d, nn)
            quer /= np.linalg.norm(quer, axis=1, keepdims=True)
            b = 0.0062
            e = pts.shape[0]
            tri = []
            for i in range(e - 1):
                tri += [(i, i + 1, e + i + 1), (i, e + i + 1, e + i)]
            tri = np.array(tri)
            pos = np.vstack([pts - quer * b, pts + quer * b])
            f = np.cross(pos[tri[0, 1]] - pos[tri[0, 0]], pos[tri[0, 2]] - pos[tri[0, 0]])
            if f @ nn[0] < 0:
                tri = tri[:, [0, 2, 1]]
            n2 = np.vstack([nn, nn])
            c = stroh[(k * 7 + (richtung > 0)) % 4]
            p.add("eiche", pos + n2 * 0.0005, n2, tri, c)
            p.add("eiche", pos - n2 * 0.0005, -n2, tri[:, [0, 2, 1]], mix(c, "#ffffff", 0.12))
    for y, r, d in ((-0.602, 0.052, 0.0050), (-0.655, 0.1065, 0.0032), (-0.80, 0.1605, 0.0032), (-0.93, 0.1875, 0.0032), (-1.029, 0.191, 0.0062)):
        p.tube("eiche", [(r * math.cos(a), y, r * math.sin(a)) for a in np.linspace(0, math.tau, 25)], d, "#c08c52", sides=6, cap=False)
    for k in range(3):                                                      # Tragstern an der Fassung
        a = k * math.tau / 3
        p.rod("eisen", (0.015 * math.cos(a), -0.604, 0.015 * math.sin(a)), (0.052 * math.cos(a), -0.602, 0.052 * math.sin(a)), 0.0018, "#2a2622", sides=5)
    p.glow = 3.0 if an else 0.0
    p.lathe("licht" if an else "keramik", [(0.0, -0.785), (0.018, -0.780), (0.030, -0.765), (0.0345, -0.745), (0.031, -0.720), (0.019, -0.690), (0.0145, -0.668), (0.0145, -0.652)], "#ffdb99" if an else "#e9e4d6", seg=20)
    return p


def schalter():
    """Lichtschalter: Rahmen, Wippe leicht gekippt. Ursprung an der Wand."""
    p = Shop("wz_lichtschalter", ground=False, ao=0.0)
    p.wear = 0.05
    p.box("plastik", (0, 0, 0.0045), (0.085, 0.085, 0.009), "#e6e3da", bevel=0.003, n=2)
    p.box("matt", (0, 0, 0.0092), (0.058, 0.063, 0.0012), "#9c998f", n=0)
    p.box("plastik", (0, 0, 0.0105), (0.055, 0.060, 0.007), "#eae8e0", bevel=0.0022, n=2, turn=rot(0, 3.5))
    return p


BUILD = [regal, kiste, turnschuhe, rucksack, partial(korblampe, True), partial(korblampe, False), schalter]
