"""Fahrradladen, Elektro und Haushaltswaren (Auftrag 64): Räder mit Speichen, Kette und Zügen, Werkstatt, Handys und Geräte, Geschirr, Eimer, Besen."""
import math

import numpy as np
from shapely.geometry import box as rect
from shapely.ops import unary_union

import shopkit
from shopretail_base import OAK, WALNUT, smooth, wall
from shopretail_dock import Angedockt
from shopretail_dienst import CHROM, STAHL, flasche, gefaltet, knopf, netz, rolle, shopkit_poly
from shopretail_kit import R, disc, dreh, mix, rot, rrect, seed

GUMMI = "#1c1d1f"


def vec(*a):
    return np.array(a, float)


def lage(p, at, turn=None):
    """Setzt den Platz relativ zum jetzigen und gibt den alten zurück (zum Zurückstellen: p.place(*alt))."""
    alt = (np.array(p.at), np.array(p.turn))
    p.place(alt[0] + alt[1] @ np.asarray(at, float), alt[1] @ (np.eye(3) if turn is None else turn))
    return alt


def seil(p, pts, r, color, mat="gummi", sides=4, n=3):
    p.tube(mat, smooth([tuple(q) for q in pts], n), r, color, sides=sides)


# ------------------------------------------------------------------------------------------------ Fahrrad
def laufrad(p, y, z, r, reifen=0.018, speichen=24, felge="#b9bec2", flanke=None, seg=32, bremse=False):
    """Laufrad in der y/z-Ebene (Achse x): Reifen mit Lauffläche, Felge, gekreuzte Speichen, Nabe."""
    alt = lage(p, (0, y, z), rot(0, 0, 90))
    ri = r - 2 * reifen
    p.lathe("gummi", [(ri, -reifen * 0.55), (r - reifen, -reifen), (r - reifen * 0.25, -reifen * 0.62), (r, 0), (r - reifen * 0.25, reifen * 0.62), (r - reifen, reifen), (ri, reifen * 0.55)][::-1], flanke or GUMMI, seg=seg)
    if flanke:
        p.lathe("gummi", [(r - reifen * 0.5, -reifen * 0.9), (r + 0.0015, 0), (r - reifen * 0.5, reifen * 0.9)][::-1], GUMMI, seg=seg)
    p.lathe("alu", [(ri - 0.014, -0.004), (ri - 0.010, -0.011), (ri + 0.003, -0.012), (ri + 0.003, 0.012), (ri - 0.010, 0.011), (ri - 0.014, 0.004), (ri - 0.014, -0.004)][::-1], felge, seg=seg)
    p.lathe("alu", [(0, -0.050), (0.008, -0.048), (0.008, -0.034), (0.022, -0.033), (0.022, -0.029), (0.013, -0.024), (0.013, 0.024), (0.022, 0.029), (0.022, 0.033), (0.008, 0.034), (0.008, 0.048), (0, 0.050)], "#a4a9ad", seg=12)
    for k in range(speichen):
        s = 1 if k % 2 else -1
        a = 2 * math.pi * k / speichen
        b = a + (0.75 if (k // 2) % 2 else -0.75)
        q0, q1 = vec(0.021 * math.cos(b), s * 0.031, 0.021 * math.sin(b)), vec((ri - 0.010) * math.cos(a), s * 0.002, (ri - 0.010) * math.sin(a))
        e = q1 - q0
        e /= np.linalg.norm(e)
        o = np.cross(e, (0, 1, 0))
        o /= np.linalg.norm(o)
        o2 = np.cross(e, o)
        w = 0.0013
        for u in (o, o2):                                         # zwei gekreuzte Streifen, von beiden Seiten sichtbar
            n = np.cross(e, u)
            p.add("chrom", [q0 - u * w, q0 + u * w, q1 + u * w, q1 - u * w], [tuple(n)] * 4, [(0, 1, 2), (0, 2, 3)], "#aeb3b7")
            p.add("chrom", [q0 - u * w, q0 + u * w, q1 + u * w, q1 - u * w], [tuple(-n)] * 4, [(0, 1, 2), (0, 2, 3)], "#8c9195")
    p.place(*alt)


def rohr(p, a, b, r, color="#ffffff", mat="lack", sides=10, r1=None):
    p.tube(mat, [a, b], [r, r1 or r], color, sides=sides)


def rad(art):
    """Fahrrad, Räder stehen auf y = 0, Mitte bei z = 0, Lenker bei +z; Rahmen färbbar."""
    name = "rad_" + art
    p = R(name, ao=0.0, worn=0.35, grime=0.05)
    kind = art == "kind"
    holl = art == "holland"
    r = {"diamant": 0.345, "holland": 0.350, "kind": 0.250}[art]
    zh, zv = {"diamant": (-0.50, 0.52), "holland": (-0.54, 0.58), "kind": (-0.35, 0.37)}[art]
    tl = vec(0, {"diamant": 0.275, "holland": 0.29, "kind": 0.205}[art], {"diamant": -0.075, "holland": -0.07, "kind": -0.05}[art])
    sr = {"diamant": vec(0, 0.80, -0.255), "holland": vec(0, 0.76, -0.25), "kind": vec(0, 0.50, -0.155)}[art]       # Sattelrohr oben
    so = {"diamant": vec(0, 0.86, 0.330), "holland": vec(0, 0.90, 0.335), "kind": vec(0, 0.62, 0.215)}[art]         # Steuerrohr oben
    su = {"diamant": vec(0, 0.715, 0.385), "holland": vec(0, 0.70, 0.40), "kind": vec(0, 0.46, 0.265)}[art]
    laufrad(p, r, zh, r, 0.017 if art == "diamant" else 0.022, 18 if kind else 24, flanke="#a9825a" if art == "diamant" else ("#e4ddcb" if holl else None), seg=26 if kind else 30)
    laufrad(p, r, zv, r, 0.017 if art == "diamant" else 0.022, 18 if kind else 24, flanke="#a9825a" if art == "diamant" else ("#e4ddcb" if holl else None), seg=26 if kind else 30)
    ah, av = vec(0, r, zh), vec(0, r, zv)
    p.tint = True
    k = 1.15 if holl else 1.0
    rohr(p, tl, sr, 0.0155 * k)
    if holl or kind:                                              # tiefer Einstieg: geschwungenes Oberrohr
        p.tube("lack", smooth([tuple(so * 0.35 + su * 0.65), tuple((so + tl) / 2 + vec(0, -0.075, 0.02)), tuple(tl * 0.62 + sr * 0.38)], 4), 0.013 * k, "#ffffff", sides=8)
        p.tube("lack", smooth([tuple(su + vec(0, 0.015, -0.005)), tuple((su + tl) / 2 + vec(0, -0.06, 0.0)), tuple(tl)], 4), 0.0165 * k, "#ffffff", sides=10)
    else:
        rohr(p, so + vec(0, -0.022, 0.008), sr + vec(0, -0.020, 0.005), 0.0135)
        rohr(p, su + vec(0, 0.018, -0.006), tl, 0.0165)
    rohr(p, su, so, 0.0190 * k, sides=12)
    for s in (-1, 1):
        rohr(p, tl + vec(s * 0.022, 0, -0.01), ah + vec(s * 0.056, 0, 0), 0.0095, r1=0.007, sides=8)
        rohr(p, sr + vec(s * 0.012, -0.025, 0.0), ah + vec(s * 0.056, 0, 0), 0.0075, r1=0.006, sides=8)
        p.tube("lack", smooth([tuple(su + vec(s * 0.030, -0.035, 0.012)), tuple(su * 0.5 + av * 0.5 + vec(s * 0.043, 0.0, -0.012)), tuple(av + vec(s * 0.050, 0, 0))], 3), [0.0115, 0.0115, 0.010, 0.0095, 0.009, 0.0085, 0.008][:7], "#ffffff", sides=8)
    p.box("lack", tuple(su + vec(0, -0.030, 0.010)), (0.075, 0.022, 0.030), "#ffffff", bevel=0.007)
    p.tint = False
    p.lathe("chrom", [(0.021, -0.036), (0.021, 0.036), (0, 0.036)], CHROM, at=tuple(tl), turn=rot(0, 0, 90), seg=12)
    p.tube("stahl", [tuple(tl + vec(-0.060, 0, 0)), tuple(tl + vec(0.060, 0, 0))], 0.008, "#8e9397", sides=6)
    p.lathe("chrom", [(0, -0.036), (0.021, -0.036)], CHROM, at=tuple(tl), turn=rot(0, 0, 90), seg=12)
    for e in (su, so):                                            # Steuersatz
        d = (so - su) / np.linalg.norm(so - su)
        q = e - d * 0.004
        p.tube("chrom", [tuple(q), tuple(q + d * 0.012)], 0.023 * k, CHROM, sides=12)
    # Sattelstütze, Sattel
    d = (sr - tl) / np.linalg.norm(sr - tl)
    sp = sr + d * (0.13 if not kind else 0.08)
    rohr(p, sr - d * 0.01, sp, 0.0125, CHROM, "chrom", 10)
    p.tube("chrom", [tuple(sr - d * 0.004), tuple(sr + d * 0.012)], 0.020 * k, "#8f9498", sides=10)
    f = 0.82 if kind else 1.0
    W = (0.100 if holl else 0.072) * f
    reihe = []
    n = 10
    for z, w, y in ((-0.125, 0.55, 0.026), (-0.115, 0.95, 0.036), (-0.06, 1.0, 0.030), (0.0, 0.55, 0.022), (0.07, 0.27, 0.020), (0.135, 0.22, 0.016), (0.150, 0.10, 0.004)):
        for q in range(n):
            a = 2 * math.pi * q / n
            reihe.append(tuple(sp + vec(w * W * math.sin(a), 0.010 + y * f + 0.018 * math.cos(a) * (1 if math.cos(a) > 0 else 1.7), z * f)))
    netz(p, "leder" if holl or art == "diamant" else "plastik", reihe, n, 7, "#7a4a2a" if art != "kind" else "#26282b", zu=True)
    c = sp + vec(0, 0.030 * f, -0.127 * f)
    p.box("leder" if not kind else "plastik", tuple(c), (W * 1.0, 0.028, 0.006), "#6a3f24" if not kind else "#26282b", bevel=0.002)
    for s in (-1, 1):
        p.tube("chrom", smooth([tuple(sp + vec(s * 0.030, 0.018, -0.10 * f)), tuple(sp + vec(s * 0.020, 0.004, -0.02)), tuple(sp + vec(s * 0.018, 0.004, 0.03)), tuple(sp + vec(s * 0.010, 0.018, 0.12 * f))], 2), 0.0035, CHROM, sides=5)
        if holl:
            p.lathe("chrom", [(0.013, 0), (0.016, 0.006), (0.012, 0.012), (0.016, 0.018), (0.012, 0.024), (0.016, 0.030), (0.012, 0.036)], CHROM, seg=8, center=tuple(sp + vec(s * 0.045, -0.004, -0.085)))
    # Lenker, Vorbau, Griffe
    ds = (so - su) / np.linalg.norm(so - su)
    vt = so + ds * (0.05 if art == "diamant" else 0.115 if holl else 0.09)
    rohr(p, so, vt, 0.0125, CHROM, "chrom", 10)
    g = []
    if art == "diamant":                                          # gerader Stadtlenker
        ko = vt + vec(0, 0.020, 0.075)
        rohr(p, vt, ko, 0.013, CHROM, "chrom", 10)
        pts = [ko + vec(x, 0.012 * (abs(x) > 0.05) + 0.02 * max(0, abs(x) - 0.05), -0.10 * max(0, abs(x) - 0.06)) for x in (-0.29, -0.18, -0.06, 0.06, 0.18, 0.29)]
        p.tube("lack", [tuple(q) for q in pts], 0.0115, "#1d1e20", sides=8)
        g = [(pts[0], pts[1]), (pts[5], pts[4])]
    else:                                                         # nach hinten gebogen
        ko = vt + vec(0, 0.012, 0.045)
        rohr(p, vt, ko, 0.013, CHROM, "chrom", 10)
        b = 0.27 if holl else 0.215
        for s in (-1, 1):
            q = [ko, ko + vec(s * 0.05, 0.005, 0.012), ko + vec(s * b * 0.7, 0.045 * f, 0.02), ko + vec(s * b, 0.045 * f, -0.07), ko + vec(s * (b + 0.012), 0.020 * f, -0.24 * f)]
            p.tube("chrom", smooth([tuple(e) for e in q], 3), 0.011, CHROM, sides=8)
            g.append((q[4], q[4] * 0.45 + q[3] * 0.55))
    gc = "#7a4a2a" if art != "kind" else "#d8503c"
    for i, (e, a) in enumerate(g):
        d_ = (a - e) / np.linalg.norm(a - e)
        L = 0.105 if not kind else 0.085
        for q in range(4):
            p.tube("leder" if not kind else "gummi", [tuple(e + d_ * L * q / 4), tuple(e + d_ * L * (q + 0.88) / 4)], 0.0160 - 0.001 * (q % 2), gc, sides=8, cap=q == 0 or art == "diamant")
        h = e + d_ * (L + 0.018)
        s = 1 if e[0] > 0 else -1
        p.box("alu", tuple(h + vec(0, 0.004, 0.0)), (0.022, 0.026, 0.026), "#2a2c2f", bevel=0.005)
        vor = vec(0, -0.022, 0.030) if art == "diamant" else vec(-s * 0.030, -0.012, 0.0)
        p.tube("alu", smooth([tuple(h + vor * 0.5), tuple(h + vor * 1.25 - d_ * 0.03), tuple(h + vor * 1.4 - d_ * (L + 0.005))], 2), 0.0048, "#b0b5b9", sides=5, flat=0.7)
        ziel = vec(s * 0.024, r + (r - 0.030) + 0.008, zv - 0.02) if i == 0 else sr + vec(0.018, -0.06, -0.02)                # Bremszüge vorn und hinten
        mid = ko + vec(-s * 0.03, 0.055 * f, 0.11 * f)
        weg = [h + vor * 0.5, mid, su * 0.4 + so * 0.6 + vec(s * 0.030, 0, 0.055)] + ([ziel] if i == 0 else [su + vec(s * 0.026, 0.02, -0.03), (su + tl) / 2 + vec(0.024, 0.02, 0.0) if holl or kind else (so + sr) / 2 + vec(0.020, -0.020, 0), ziel])
        seil(p, weg, 0.0024, "#18191b", sides=4)
    # Bremsen: Zangen über den Reifen
    for z, oben in ((zv, su), (zh, sr)):
        hub = vec(0, r, z)
        krone = su + vec(0, -0.030, 0.030) if z > 0 else hub + (sr - hub) * 0.9
        e = (krone - hub) / np.linalg.norm(krone - hub)            # von der Nabe zu Gabelkrone bzw. Sattelstreben
        q = hub + e * (r + (0.030 if holl or kind else 0.022))
        p.tube("alu", [tuple(q + vec(-0.036, 0, 0)), tuple(q + vec(0.036, 0, 0))], 0.006, "#9da2a6", sides=6)
        if z > 0:
            p.tube("alu", [tuple(q), tuple(su + vec(0, -0.030, 0.010))], 0.006, "#9da2a6", sides=6)
        tief = r + 0.026 - 2 * (0.017 if art == "diamant" else 0.022)
        for s in (-1, 1):
            p.tube("alu", smooth([tuple(q + vec(s * 0.006, 0, 0)), tuple(q + vec(s * 0.035, 0, 0) - e * 0.012), tuple(hub + e * (tief + 0.004) + vec(s * 0.029, 0, 0))], 2), 0.0055, "#9da2a6", sides=6, flat=0.7)
            p.box("gummi", tuple(hub + e * tief + vec(s * 0.020, 0, 0)), (0.014, 0.012, 0.050), "#26282a", bevel=0.003, turn=rot(0, math.degrees(math.atan2(e[2], e[1]))))
    # Antrieb: Kettenblatt mit Armen, Ritzel, Kette, Kurbeln, Pedale (rechts = −x, weil vorn +z)
    X = -0.046
    kb, rz = (0.082, 0.036) if not kind else (0.062, 0.034)
    alt = lage(p, (0, tl[1], tl[2]), rot(0, 0, 90))
    ring = disc(kb, 30).difference(disc(kb * 0.78, 24))
    arme = unary_union([rect(-0.006, 0, 0.006, kb * 0.85).buffer(0.001)] + [shopkit_poly([(math.cos(a) * 0.005, math.sin(a) * 0.005), (math.cos(a + 0.09) * kb * 0.85, math.sin(a + 0.09) * kb * 0.85), (math.cos(a - 0.09) * kb * 0.85, math.sin(a - 0.09) * kb * 0.85)]).buffer(0.003) for a in np.arange(5) * 1.2566])
    p.place(*alt)
    alt = lage(p, (X, tl[1], tl[2]), rot(-90))
    p.plate("stahl", ring.union(arme).union(disc(0.022, 14)), -0.0015, 0.0015, "#8e9397", bevel=0.0)
    p.place(*alt)
    alt = lage(p, (X, r, zh), rot(-90))
    p.lathe("stahl", [(0, -0.004), (rz, -0.003), (rz, 0.003), (0, 0.012)], "#6f7478", seg=16, axis="z")
    p.place(*alt)
    a0, b0 = vec(X, tl[1], tl[2]), vec(X, r, zh)
    e = (b0 - a0)[1:]
    L = np.linalg.norm(e)
    th = math.atan2(e[0], e[1])
    ph = math.acos((kb - rz) / L)
    kette = [a0 + vec(0, math.sin(t) * kb, math.cos(t) * kb) for t in np.linspace(th + ph, th + 2 * math.pi - ph, 14)] + [b0 + vec(0, math.sin(t) * rz, math.cos(t) * rz) for t in np.linspace(th - ph, th + ph, 8)]
    for q in range(len(kette)):
        p.tube("stahl", [tuple(kette[q]), tuple(kette[(q + 1) % len(kette)])], 0.0040, "#4a4c4e", sides=4, cap=False, flat=0.6)
    if holl or kind:                                              # Kettenschutz
        s0, s1 = a0 + vec(-0.012, kb * 0.62, 0.02), b0 + vec(-0.012, rz + 0.030, 0.02)
        p.tube("lack", smooth([tuple(s0 + vec(0, -0.03, 0.075)), tuple(s0 + vec(0, 0.030, 0.03)), tuple((s0 + s1) / 2 + vec(0, 0.022, 0)), tuple(s1)], 3), 0.020, "#26282b" if holl else "#e8e4da", sides=8, flat=0.45)
    kl = 0.165 if not kind else 0.115
    for s, a in ((-1, 0.5), (1, 0.5 + math.pi)):
        c0 = vec(s * 0.058, tl[1], tl[2])
        c1 = c0 + vec(s * 0.012, math.sin(a) * -kl, math.cos(a) * kl)
        p.tube("alu", [tuple(c0), tuple(c1)], [0.012, 0.008], "#a4a9ad", sides=6, flat=0.7)
        m = c1 + vec(s * 0.052, 0, 0)
        p.tube("stahl", [tuple(c1), tuple(m)], 0.005, "#8e9397", sides=5)
        p.box("gummi", tuple(m), (0.085, 0.020, 0.062), "#26282a", bevel=0.005)
        p.box("plastik", tuple(m + vec(0, 0, 0.0315)), (0.045, 0.010, 0.002), "#e08a2a", n=0)
    # Schutzbleche, Gepäckträger, Licht, Klingel, Ständer
    if holl or kind:
        R_ = r + 0.016
        for z, t0, t1 in ((zh, 0.10, 2.75), (zv, 0.75, 2.72)):
            for s in (-1, 0, 1):
                w0 = (-0.030, -0.012, 0.012)[s + 1]
                pos = []
                for w, dr in ((w0, -0.010 if s == -1 else 0.0), (w0 + (0.018 if s else 0.024), -0.010 if s == 1 else 0.0)):
                    pos += [(w, r + (R_ + dr) * math.sin(t), z + (R_ + dr) * math.cos(t)) for t in np.linspace(math.pi - t0, math.pi - t1, 11)]
                p.tint = holl or True
                netz(p, "lack", pos, 11, 2, "#ffffff")
                p.tint = False
            for s in (-1, 1):
                t = math.pi - (0.55 if z < 0 else 2.55)
                p.tube("chrom", [(s * 0.05, r, z), (s * 0.028, r + R_ * math.sin(t), z + R_ * math.cos(t))], 0.0025, CHROM, sides=4)
    if holl or art == "diamant":
        y = 2 * r + 0.045
        for x in (-0.055, 0.0, 0.055):
            p.tube("lack", [(x, y, zh + 0.20), (x, y, zh - 0.17)], 0.0045, "#26282b", sides=6)
        for z in (0.20, 0.02, -0.17):
            p.tube("lack", [(-0.058, y, zh + z), (0.058, y, zh + z)], 0.0045, "#26282b", sides=6)
        for s in (-1, 1):
            p.tube("lack", [(s * 0.055, y, zh - 0.08), (s * 0.058, r + 0.01, zh)], 0.0045, "#26282b", sides=6)
            p.tube("lack", [(s * 0.055, y, zh + 0.20), (s * 0.014, sr[1] - 0.06, sr[2] - 0.012)], 0.0045, "#26282b", sides=5)
        p.box("plastik", (0, y - 0.018, zh - 0.180), (0.080, 0.036, 0.018), "#a01c1c", bevel=0.006)
    lz = su + vec(0, 0.09, 0.050) if art == "diamant" else su * 0.4 + so * 0.6 + vec(0, 0, 0.065)
    if not kind:
        p.lathe("chrom", [(0.0, -0.035), (0.018, -0.030), (0.032, -0.006), (0.034, 0.012), (0.030, 0.014)], CHROM, seg=16, axis="z", center=tuple(lz))
        p.sheet("plastik", disc(0.030, 14, (lz[0], lz[1])), lz[2] + 0.0125, "#e8ecee")
    kq = g[1][1]
    p.lathe("chrom", [(0.022, 0), (0.022, 0.006), (0.015, 0.016), (0, 0.020)], CHROM, seg=12, center=tuple(kq + vec(-0.035, 0.0075, 0.0)))
    if holl:                                                      # Mittelständer, ausgeklappt
        for s in (-1, 1):
            p.tube("stahl", [(s * 0.02, tl[1] - 0.02, tl[2] - 0.06), (s * 0.11, 0.004, tl[2] - 0.13)], 0.008, STAHL, sides=6)
    elif art == "diamant":
        p.tube("stahl", [(0.03, tl[1] - 0.01, tl[2] - 0.06), (0.165, 0.004, tl[2] - 0.10)], 0.007, STAHL, sides=6)
    if kind:                                                      # Stützräder und Fähnchen
        for s in (-1, 1):
            p.tube("stahl", smooth([(s * 0.06, r, zh), (s * 0.15, r - 0.02, zh), (s * 0.18, 0.06, zh)], 2), 0.006, STAHL, sides=5)
            p.lathe("gummi", [(0, -0.013), (0.050, -0.013), (0.055, -0.006), (0.055, 0.006), (0.050, 0.013), (0, 0.013)], "#e8e4da", at=(s * 0.195, 0.056, zh), turn=rot(0, 0, 90), seg=14)
        p.tube("plastik", [(0.07, r, zh), (0.075, r + 0.95, zh - 0.06)], 0.003, "#e8e4da", sides=4)
        w = [(0.075, r + 0.95, zh - 0.06), (0.075, r + 0.80, zh - 0.05), (0.075, r + 0.86, zh - 0.25)]
        for s in (-1, 1):
            p.add("stoff_fein", w, [(s, 0, 0)] * 3, [(0, 1, 2)], "#e0682a")
    p.solid((0, 0.5 if not kind else 0.35, 0), (0.42, 1.0 if not kind else 0.7, zv - zh + 2 * r))
    return p


def raeder():
    return [rad("diamant"), rad("holland"), rad("kind")]


def werkstatt():
    out = []
    p = R("montagestaender", worn=0.7, grime=0.14, ao=0.12)                        # Klemme auf 1,28 m, zeigt nach +x
    for a in (0.4, 2.5, 4.6):
        p.tube("lack", [(0, 0.09, 0), (0.42 * math.sin(a), 0.018, 0.42 * math.cos(a))], [0.020, 0.015], "#26384a", sides=8)
        p.lathe("gummi", [(0.024, 0), (0.024, 0.016), (0.016, 0.024)], GUMMI, seg=10, center=(0.42 * math.sin(a), 0, 0.42 * math.cos(a)))
    p.tube("lack", [(0, 0.06, 0), (0, 0.80, 0)], 0.024, "#26384a", sides=12)
    p.tube("chrom", [(0, 0.80, 0), (0, 1.30, 0)], 0.018, CHROM, sides=10)
    p.lathe("plastik", [(0.022, 0.758), (0.032, 0.76), (0.034, 0.77), (0.034, 0.83), (0.026, 0.84), (0.016, 0.842)], "#1d1e20", seg=12)
    p.tube("lack", [(-0.05, 1.28, 0), (0.17, 1.28, 0)], 0.022, "#26384a", sides=10)
    for s in (-1, 1):
        p.box("lack", (0.215, 1.28 + s * 0.030, 0), (0.095, 0.022, 0.050), "#26384a", bevel=0.006)
        p.box("gummi", (0.220, 1.28 + s * 0.016, 0), (0.080, 0.010, 0.046), "#8a2a22", bevel=0.002)
    p.tube("stahl", [(0.17, 1.29, 0.0), (0.17, 1.36, 0.0), (0.17, 1.36, 0.10)], 0.007, CHROM, sides=6)
    p.lathe("plastik", [(0.0, 1.075), (0.115, 1.075), (0.125, 1.09), (0.118, 1.09), (0.110, 1.083), (0, 1.083)], "#33373b", seg=16, center=(-0.02, -0.12, 0.13))
    for k in range(5):
        p.tube("stahl", [(-0.08 + 0.028 * k, 0.9665, 0.07 + 0.01 * (k % 2)), (-0.07 + 0.028 * k, 0.9665, 0.17 + 0.02 * (k % 3))], 0.004, ["#c84a2a", STAHL][k % 2], sides=5)
    p.solid((0, 0.6, 0), (0.30, 1.2, 0.30))
    out.append(p)
    p = R("werkbank", worn=0.95, grime=0.22, ao=0.2, split=0.45)                   # 1,8 x 0,66 x 0,9 m, dicke Buchenplatte, Schubladenblock rechts
    w, d, h = 1.8, 0.66, 0.90
    for k in range(4):
        p.b("altholz", 0, h - 0.055, -d / 2 + (k + 0.5) * d / 4, w, 0.055, d / 4 - 0.0006, mix("#b08a5c", "#7a5a38", 0.16 * (k * 3 % 4)), bevel=0.004)
    for x in (-w / 2 + 0.08, w / 2 - 0.60):
        for z in (-1, 1):
            p.b("altholz", x, 0, z * (d / 2 - 0.08), 0.085, h - 0.055, 0.085, "#8a6a44", bevel=0.006)
        p.b("altholz", x, 0.14, 0, 0.05, 0.09, d - 0.24, "#7d5f3c", bevel=0.004)
    p.b("altholz", -0.26, 0.20, 0, 1.12, 0.026, d - 0.14, "#94724a", bevel=0.004)
    p.b("altholz", -0.26, h - 0.155, d / 2 - 0.07, 1.10, 0.10, 0.028, "#8a6a44", bevel=0.004)
    p.b("altlack", w / 2 - 0.27, 0.0, 0, 0.50, h - 0.057, d - 0.06, "#a8382a", bevel=0.006)
    for k in range(5):
        hh = [0.21, 0.17, 0.15, 0.13, 0.10][k]
        y = 0.035 + sum([0.21, 0.17, 0.15, 0.13, 0.10][:k]) + 0.008 * k
        p.b("altlack", w / 2 - 0.27, y, d / 2 - 0.025, 0.46, hh, 0.014, "#b8402f", bevel=0.004)
        p.b("chrom", w / 2 - 0.27, y + hh - 0.034, d / 2 - 0.012, 0.30, 0.018, 0.016, "#9ba0a4", bevel=0.004)
    # Kisten und Dosen unten
    for k, (x, c) in enumerate(((-0.62, "#3a6a8a"), (-0.28, "#c8a030"), (0.05, "#3a6a8a"))):
        p.b("plastik", x, 0.226, 0.02, 0.29, 0.16, 0.38, c, bevel=0.010)
        p.b("matt", x, 0.375, 0.02, 0.26, 0.014, 0.35, "#1c1c1c", n=0)
        for q in range(5):
            p.tube(["stahl", "gummi"][q % 2], [(x - 0.10 + 0.05 * q, 0.385, -0.10 + 0.02 * q), (x - 0.06 + 0.035 * q, 0.40, 0.13 - 0.02 * q)], 0.010, ["#8a8e92", GUMMI][q % 2], sides=6)
    p.solid((0, h / 2, 0), (w, h, d))
    out.append(p)
    p = R("schraubstock", worn=0.9, grime=0.15, ao=0.14)                            # Backen zeigen nach +z
    c = "#2f5a72"
    p.b("altlack", 0, 0, -0.02, 0.15, 0.022, 0.20, c, bevel=0.005)
    p.lathe("altlack", [(0.075, 0.022), (0.075, 0.034), (0.050, 0.045), (0.045, 0.075)], c, seg=16, center=(0, 0, -0.03))
    p.b("altlack", 0, 0.07, -0.05, 0.10, 0.085, 0.15, c, bevel=0.012, n=2)
    p.b("eisen", 0, 0.115, 0.010, 0.155, 0.058, 0.026, "#8a8e92", bevel=0.003)
    p.b("eisen", 0, 0.115, 0.052, 0.155, 0.058, 0.026, "#8a8e92", bevel=0.003)
    p.b("altlack", 0, 0.07, 0.085, 0.10, 0.075, 0.045, c, bevel=0.010, n=2)
    p.b("eisen", 0, 0.075, 0.04, 0.050, 0.040, 0.14, "#74787c", bevel=0.003)
    p.tube("chrom", [(0, 0.095, 0.10), (0, 0.095, 0.165)], 0.012, "#a4a9ad", sides=10)
    p.tube("chrom", [(-0.10, 0.110, 0.155), (0.10, 0.080, 0.155)], 0.006, CHROM, sides=8)
    for s in (-1, 1):
        p.blob("chrom", (s * 0.10, 0.095 - s * 0.015, 0.155), (0.010, 0.010, 0.010), CHROM, 0.0, "k%d" % s, 8, 6)
    out.append(p)
    p = wall("lochwand", worn=0.8, grime=0.15)                                      # 1,8 x 0,9 m Lochblech mit Werkzeug an Haken
    W, H = 1.8, 0.92
    p.box("altlack", (0, 0, 0.018), (W, H, 0.012), "#c6c9c4", bevel=0.003)
    for s in (-1, 1):
        p.box("altlack", (s * (W / 2 - 0.02), 0, 0.006), (0.03, H - 0.02, 0.014), "#8a8e8c", n=0)
    lo = unary_union([rect(-0.004 + x * 0.05, -0.004 + y * 0.05, 0.004 + x * 0.05, 0.004 + y * 0.05) for x in range(-17, 18) for y in range(-8, 9)])
    p.sheet("matt", lo, 0.0246, "#3b3e3d")
    z = 0.040

    def ring(x, y, a, b, n=10):
        """Umrissform eines Schlüsselkopfs."""
        return disc(a, 12, (x, y)).difference(disc(b, 6, (x, y)))
    for k in range(9):                                            # Ring-Maul-Schlüssel, nach Größe
        l = 0.27 - k * 0.018
        x = -0.80 + k * 0.066
        y = 0.36
        a = 0.022 - k * 0.0013
        poly = unary_union([ring(x, y - a, a, a * 0.55), rect(x - a * 0.36, y - l + a, x + a * 0.36, y - a * 1.85), disc(a * 1.15, 12, (x, y - l)).difference(rect(x - a * 0.52, y - l - 0.05, x + a * 0.52, y - l + a * 0.1))])
        p.plate("chrom", poly, z - 0.004, z + 0.003, "#aeb3b7", bevel=0.0012)
    for k, (x, c) in enumerate(((-0.10, "#c8402a"), (0.0, "#c8402a"), (0.105, "#2a6a9a"), (0.21, "#e0a020"))):     # Zangen
        y = 0.34
        for s in (-1, 1):
            p.tube("plastik", smooth([(x + s * 0.008, y - 0.075, z), (x + s * 0.026, y - 0.125, z), (x + s * 0.022, y - 0.21, z)], 2), [0.0075, 0.008, 0.0085, 0.008, 0.007], c, sides=6)
            p.sheet("stahl", shopkit_poly([(x + s * 0.001, y), (x + s * 0.012, y - 0.02), (x + s * 0.018, y - 0.055), (x + s * 0.010, y - 0.085), (x, y - 0.075)]), z + 0.004, "#7d8286" if s > 0 else "#8c9195")
        p.lathe("stahl", [(0.007, 0), (0.007, 0.004), (0, 0.004)], "#5a5e62", axis="z", seg=10, center=(x, y - 0.065, z + 0.004))
    for k in range(7):                                            # Schraubendreher in einer Leiste
        x = 0.36 + k * 0.068
        y = 0.34
        p.lathe("plastik", [(0, y + 0.0), (0.010, y - 0.004), (0.0135, y - 0.03), (0.0115, y - 0.06), (0.0135, y - 0.09), (0.008, y - 0.10)][::-1], ["#d8a020", "#c8402a", "#2a6a9a"][k % 3], seg=8, center=(x, 0, z + 0.008))
        p.tube("chrom", [(x, y - 0.10, z + 0.008), (x, y - 0.20 - 0.012 * (k % 3), z + 0.008)], 0.0032, CHROM, sides=5)
    p.box("stahl", (0.565, 0.2365, z + 0.001), (0.50, 0.012, 0.044), "#8a8e92", n=0)

    def stift(x, y, bis=0.046):
        p.tube("stahl", [(x, y, 0.022), (x, y, bis)], 0.0030, "#6f7478", sides=3)
    for x, y in [(-0.80, 0.010), (-0.62, 0.0), (-0.44, -0.012), (-0.276, -0.034), (0.20, 0.0), (0.50, 0.0), (0.16, -0.02), (0.72, -0.02), (0.72, -0.055)] + [(-0.13 + k * 0.034 + 0.012, -0.02) for k in range(6)] + [(x, 0.30) for x in (-0.10, 0.0, 0.105, 0.21)] + [(x + s * 0.006, 0.31) for x in (-0.10, 0.0, 0.105, 0.21) for s in (-1, 1)]:
        stift(x, y)
    for k in range(9):
        a = 0.022 - k * 0.0013
        stift(-0.80 + k * 0.066, 0.36 - a * 0.22, 0.042)
    p.tube("eiche", [(-0.80, 0.0, z), (-0.80, -0.30, z)], [0.011, 0.014], "#b98d5c", sides=8, flat=0.75)            # Hammer
    p.box("eisen", (-0.80, 0.008, z), (0.115, 0.030, 0.028), "#5a5e62", bevel=0.004)
    p.tube("eiche", [(-0.62, -0.02, z), (-0.62, -0.30, z)], [0.011, 0.014], "#b98d5c", sides=8, flat=0.75)          # Gummihammer
    p.lathe("gummi", [(0, -0.050), (0.028, -0.048), (0.030, 0), (0.028, 0.048), (0, 0.050)], GUMMI, at=(-0.62, 0.0, z + 0.006), turn=rot(0, 0, 90), seg=12)
    kp = [(-0.44 + 0.085 * math.cos(a), -0.13 + 0.12 * math.sin(a), z) for a in np.linspace(0, 6.283, 25)]                # Kettenpeitsche/Kette als Ring
    for q in range(24):
        p.tube("stahl", [kp[q], kp[q + 1]], 0.0055 if q % 2 else 0.0040, "#5a5c5e" if q % 2 else "#8a8e92", sides=4, cap=False)
    p.plate("lack", unary_union([rect(-0.29, -0.31, -0.262, 0.0), disc(0.026, 12, (-0.276, -0.02))]).difference(disc(0.010, 8, (-0.276, -0.02))), z - 0.004, z + 0.004, "#2a6a9a", bevel=0.002)      # Kettenpeitsche
    for q in range(6):
        p.tube("stahl", [(-0.276 + 0.018 * q, -0.045 - 0.012 * q * q * 0.6, z + 0.006), (-0.276 + 0.018 * (q + 1), -0.045 - 0.012 * (q + 1) ** 2 * 0.6, z + 0.006)], 0.004, "#5a5c5e", sides=4)
    for k in range(6):                                            # Inbusschlüssel
        x = -0.13 + k * 0.034
        l = 0.17 - k * 0.018
        p.tube("stahl", [(x + 0.024 - k * 0.002, -0.02, z), (x, -0.02, z), (x, -0.02 - l, z)], 0.0045 - k * 0.0005, "#33363a", sides=5)
    p.tube("lack", smooth([(0.16, -0.02, z), (0.15, -0.09, z), (0.17, -0.17, z), (0.15, -0.30, z)], 2), 0.010, "#c8402a", sides=8)       # Bügelsäge
    p.tube("chrom", smooth([(0.20, 0.0, z), (0.34, 0.01, z), (0.50, 0.0, z), (0.52, -0.05, z), (0.52, -0.08, z)], 2), 0.007, CHROM, sides=6)
    p.box("stahl", (0.36, -0.080, z), (0.33, 0.014, 0.002), "#8a8e92", n=0)
    p.box("plastik", (0.205, -0.045, z), (0.030, 0.10, 0.022), "#c8402a", bevel=0.007, turn=rot(0, 0, -14))
    seil(p, [(0.72 + 0.07 * math.cos(a) * (1 - 0.01 * a), -0.12 + 0.10 * math.sin(a), z + 0.003 * a * 0.6) for a in np.linspace(0.5, 15, 26)], 0.0030, "#1c1d1f", n=1)      # Bremszug-Rolle
    p.b("lack", -0.45, -0.445, 0.075, 0.80, 0.008, 0.10, "#8a8e8c", n=0)                                                # Ablage mit Dosen
    p.b("lack", -0.45, -0.445, 0.125, 0.80, 0.030, 0.006, "#8a8e8c", n=0)
    for k, (c, hh) in enumerate((("#c8402a", 0.17), ("#2f7a4a", 0.20), ("#e0a020", 0.14), ("#2a2d30", 0.18), ("#c9cdd0", 0.13))):
        x = -0.78 + k * 0.105
        p.lathe("lack", [(0.028, -0.436), (0.028, -0.436 + hh * 0.86), (0.020, -0.436 + hh * 0.92), (0.020, -0.436 + hh), (0, -0.436 + hh)], c, seg=10, center=(x, 0, 0.078))
        p.lathe("papier", [(0.0286, -0.436 + hh * 0.25), (0.0286, -0.436 + hh * 0.68)], "#e4dfd0", seg=10, center=(x, 0, 0.078))
    p.b("stoff", -0.17, -0.437, 0.078, 0.15, 0.035, 0.075, "#8a3a32", bevel=0.012, n=2)
    out.append(p)
    for i in range(2):                                            # Laufrad bzw. Reifen an der Wand, Mitte = Ursprung, Haken oben
        p = wall("wandrad_%d" % i, worn=0.4, grime=0.05)
        alt = lage(p, (0, 0, 0.065), rot(90))
        if i == 0:
            laufrad(p, 0, 0, 0.335, 0.016, 28, flanke="#a9825a")
        else:
            p.place((0, 0, 0.05), rot(0, 90))
            p.lathe("gummi", [(0.290, -0.016), (0.312, -0.024), (0.332, -0.016), (0.338, 0), (0.332, 0.016), (0.312, 0.024), (0.290, 0.016), (0.300, 0.0), (0.290, -0.016)][::-1], GUMMI, seg=34)
            for k in range(34):
                a = 2 * math.pi * k / 34
                p.box("gummi", (0.3375 * math.cos(a), 0, 0.3375 * math.sin(a)), (0.004, 0.018, 0.026), "#2a2b2d", n=0, turn=rot(-math.degrees(a)) @ rot(0, 0, 0))
        p.place(*alt)
        y = 0.285 if i == 0 else 0.288
        p.tube("stahl", smooth([(0, y + 0.02, 0.0), (0, y - 0.006, 0.05), (0, y - 0.004, 0.10), (0, y + 0.025, 0.112)], 2), 0.006, "#6f7478", sides=6)
        p.box("stahl", (0, y + 0.02, 0.003), (0.035, 0.07, 0.006), "#6f7478", bevel=0.002)
        out.append(p)
    p = wall("radhaken", worn=0.6)                                                  # Wandausleger, trägt ein Rad am Oberrohr
    p.box("stahl", (0, 0, 0.005), (0.10, 0.18, 0.010), "#3a3d40", bevel=0.003)
    for s in (-1, 1):
        p.tube("stahl", smooth([(s * 0.12, 0.0, 0.01), (s * 0.13, -0.005, 0.12), (s * 0.13, 0.0, 0.30), (s * 0.13, 0.035, 0.335)], 2), 0.010, "#3a3d40", sides=8)
    p.tube("stahl", [(-0.13, 0, 0.012), (0.13, 0, 0.012)], 0.010, "#3a3d40", sides=6)
    out.append(p)
    p = wall("radschiene", worn=0.6)                                                # Rinne auf zwei Konsolen, darin stehen die Räder; Oberkante y = 0, 1,72 m
    for s in (-1, 1):
        p.box("stahl", (s * 0.52, -0.07, 0.005), (0.06, 0.16, 0.010), "#3a3d40", bevel=0.003)
        p.box("stahl", (s * 0.52, -0.024, 0.185), (0.035, 0.022, 0.37), "#3a3d40", bevel=0.003)
        p.tube("stahl", [(s * 0.52, -0.13, 0.010), (s * 0.52, -0.030, 0.25)], 0.008, "#3a3d40", sides=6)
        p.box("stahl", (0, 0.004, 0.32 + s * 0.030), (1.72, 0.034, 0.004), "#6f7478", n=0)
    p.box("stahl", (0, -0.010, 0.32), (1.72, 0.008, 0.062), "#6f7478", n=0)
    out.append(p)
    p = R("radstaender", worn=0.6, grime=0.1, ao=0.0)                               # Bügel am Boden für ein Vorderrad
    for s in (-1, 1):
        p.tube("stahl", smooth([(s * 0.035, 0.010, -0.24), (s * 0.035, 0.25, -0.12), (s * 0.035, 0.30, 0.0), (s * 0.035, 0.25, 0.12), (s * 0.035, 0.010, 0.24)], 2), 0.008, "#8e9397", sides=6)
        p.tube("stahl", [(-0.16, 0.010, s * 0.24), (0.16, 0.010, s * 0.24)], 0.010, "#8e9397", sides=6)
    out.append(p)
    p = R("standpumpe", worn=0.5, grime=0.08, ao=0.1)
    p.b("lack", 0, 0, 0, 0.24, 0.018, 0.08, "#c8402a", bevel=0.007)
    p.tube("lack", [(0, 0.015, 0), (0, 0.50, 0)], 0.019, "#c8402a", sides=12)
    p.tube("chrom", [(0, 0.50, 0), (0, 0.60, 0)], 0.007, CHROM, sides=6)
    p.tube("eiche", [(-0.12, 0.61, 0), (-0.05, 0.615, 0), (0.05, 0.615, 0), (0.12, 0.61, 0)], [0.013, 0.015, 0.015, 0.013], "#8a5a34", sides=8)
    p.lathe("chrom", [(0.036, 0), (0.036, 0.020), (0.032, 0.024), (0, 0.024)], "#2a2d30", seg=16, axis="z", center=(0, 0.07, 0.014))
    p.sheet("papier", disc(0.029, 14, (0, 0.07)), 0.0386, "#f0ece0")
    p.box("lack", (0.006, 0.078, 0.0392), (0.0025, 0.024, 0.0006), "#c8402a", n=0, turn=rot(0, 0, -36))
    seil(p, [(0.018, 0.04, 0), (0.09, 0.10, 0.02), (0.10, 0.35, 0.02), (0.05, 0.50, 0.02), (0.024, 0.42, 0.012)], 0.0055, "#1c1d1f", sides=6)
    out.append(p)
    p = R("kompressor", worn=0.8, grime=0.18, ao=0.18)                              # liegender Kessel mit Motor, Rädern, Griff, Schlauch
    c = "#b8392c"
    p.lathe("altlack", [(0, -0.30), (0.09, -0.292), (0.125, -0.25), (0.125, 0.25), (0.09, 0.292), (0, 0.30)], c, axis="x", seg=20, center=(0, 0.21, 0))
    p.b("eisen", -0.02, 0.33, 0, 0.34, 0.016, 0.20, "#2b2d30", bevel=0.003)
    p.lathe("alu", [(0, -0.12), (0.060, -0.118), (0.070, -0.10), (0.070, 0.06), (0.055, 0.08), (0, 0.082)], "#6f7478", axis="x", seg=14, center=(-0.05, 0.4125, 0))
    for k in range(6):
        p.box("alu", (0.095 + k * 0.012, 0.44, 0), (0.005, 0.17, 0.115), "#7d8286", n=0)
    p.b("eisen", 0.125, 0.344, 0, 0.085, 0.176, 0.085, "#3a3d40", bevel=0.006)
    for s in (-1, 1):
        p.lathe("gummi", [(0, -0.018), (0.060, -0.018), (0.080, -0.013), (0.080, 0.013), (0.060, 0.018), (0, 0.018)], GUMMI, axis="z", seg=16, center=(-0.20, 0.08, s * 0.145))
        p.b("eisen", 0.20, 0, s * 0.07, 0.03, 0.12, 0.03, "#2b2d30", bevel=0.004)
    p.tube("eisen", smooth([(0.24, 0.24, -0.08), (0.36, 0.42, -0.08), (0.37, 0.45, 0), (0.36, 0.42, 0.08), (0.24, 0.24, 0.08)], 3), 0.010, "#2b2d30", sides=8)
    p.tube("stahl", [(0.10, 0.336, 0.09), (0.236, 0.336, 0.09)], 0.008, "#8a8e92", sides=6)
    for x in (0.03, 0.09):
        p.tube("stahl", [(x + 0.13, 0.334, 0.088), (x + 0.13, 0.332, 0.1163)], 0.007, "#8a8e92", sides=6)
        p.lathe("chrom", [(0.022, 0), (0.022, 0.016), (0, 0.016)], "#2a2d30", seg=12, axis="z", center=(x + 0.13, 0.33, 0.10))
        p.sheet("papier", disc(0.018, 12, (x + 0.13, 0.33)), 0.1168, "#f0ece0")
    seil(p, [(-0.10 + 0.15 * math.cos(a), 0.012 + 0.0012 * a, 0.30 + 0.11 * math.sin(a)) for a in np.linspace(0, 17, 40)] + [(0.10, 0.10, 0.20), (0.13, 0.28, 0.13), (0.115, 0.334, 0.092)], 0.0065, "#d8a020", sides=5, n=1)
    p.solid((0, 0.26, 0), (0.62, 0.52, 0.34))
    out.append(p)
    for i in range(2):                                            # Ölfleck: flache dunkle Lachen, unregelmäßig
        p = R("oelfleck_%d" % i, ground=False, ao=0, worn=0, grime=0)
        r = seed("oel%d" % i)
        for q in range(5 + 3 * i):
            a = float(r.uniform(0.02, 0.10)) if q else 0.13
            x, z_ = (float(r.normal(0, 0.16)), float(r.normal(0, 0.13))) if q else (0, 0)
            n = 14
            pts = [(x, 0.0018, z_)] + [(x + a * (1 + float(r.normal(0, 0.16))) * math.cos(6.283 * k / n), 0.0018, z_ + a * 0.8 * (1 + float(r.normal(0, 0.16))) * math.sin(6.283 * k / n)) for k in range(n)]
            p.add("matt" if q % 2 else "feucht", pts, [(0, 1, 0)] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], mix("#2a2826", "#4a4642", float(r.random()) * 0.6))
        out.append(p)
    p = R("werkbank_kram", worn=0.8, grime=0.12, ao=0.1)                            # liegt auf der Werkbank: Lappen, Ölkanne, Schlüssel, Kettenrest, Schrauben
    netz(p, "stoff", [(-0.30 + 0.036 * (k % 7) + 0.012 * math.sin(k), 0.008 + 0.012 * abs(math.sin(k * 1.9)), -0.05 + 0.034 * (k // 7) + 0.01 * math.cos(k * 1.3)) for k in range(42)], 7, 6, "#8a4038")
    p.lathe("lack", [(0.045, 0), (0.045, 0.055), (0.012, 0.085), (0.005, 0.095)], "#c8a030", seg=14, center=(0.08, 0, -0.08))
    p.tube("chrom", smooth([(0.08, 0.09, -0.08), (0.10, 0.15, -0.08), (0.16, 0.19, -0.08)], 2), [0.005, 0.004, 0.003, 0.003, 0.002], CHROM, sides=6)
    for k in range(3):
        p.box("chrom", (0.22 + k * 0.035, 0.004, 0.05), (0.012, 0.005, 0.15 - 0.02 * k), "#aeb3b7", bevel=0.001, turn=rot(12 * k - 8))
    p.lathe("plastik", [(0.0, 0.002), (0.055, 0.002), (0.062, 0.022), (0.058, 0.022), (0.052, 0.006), (0, 0.006)], "#3a6a8a", seg=16, center=(-0.05, 0, 0.12))
    r = seed("schrauben")
    for k in range(12):
        x, z_ = float(r.normal(-0.05, 0.022)), float(r.normal(0.12, 0.022))
        p.box("stahl", (x, 0.0078, z_), (0.004, 0.004, 0.016), STAHL, n=0, turn=rot(float(r.uniform(0, 180))))
    out.append(p)
    return out


def helm_form(p, color, art=0):
    """Fahrradhelm, unten y = 0, vorn +z: dunkler Kern, darüber färbbare Längsrippen und ein Rand (Art 0) oder glatte Schale mit Löchern (Art 1)."""
    def punkt(u, v, k=1.0):
        """u quer (Bogenmaß, 0 = Mitte), v längs von vorn (0) nach hinten (pi)."""
        q = vec(math.sin(u) * math.sin(v) ** 0.6 * 0.100, 0.0, 0.0)
        y = math.cos(u) * math.sin(v) ** 0.8 * 0.115 + 0.050
        z = math.cos(v) * 0.142 * (0.72 + 0.28 * math.cos(u))
        c = vec(0, 0.050, 0)
        return tuple(c + (vec(q[0], y, z - 0.008) - c) * k)
    alt = p.tint
    if art == 0:
        p.tint = False
        netz(p, "matt", [punkt(u, v, 0.90) for v in np.linspace(0.03, math.pi - 0.03, 9) for u in np.linspace(-1.62, 1.62, 11)], 11, 9, "#1b1c1e")
        p.tint = alt
        for u, w in ((0, 0.13), (-0.50, 0.13), (0.50, 0.13), (-1.0, 0.13), (1.0, 0.13)):
            pos = []
            for v in np.linspace(0.10, math.pi - 0.10, 9):
                ww = w * (0.9 + 0.35 * abs(math.cos(v)))
                pos += [punkt(u - ww, v, 0.88), punkt(u - ww * 0.85, v, 1.0), punkt(u, v, 1.035), punkt(u + ww * 0.85, v, 1.0), punkt(u + ww, v, 0.88)]
            netz(p, "lack", pos, 5, 9, color)
        for v in (0.95, 2.15):                                    # zwei Querstege
            netz(p, "lack", [punkt(u, v + dv, k) for dv, k in ((-0.09, 0.90), (-0.05, 0.985), (0.05, 0.985), (0.09, 0.90)) for u in np.linspace(-1.2, 1.2, 9)], 9, 4, color)
    else:
        netz(p, "lack", [punkt(u, v, 1.02) for v in np.linspace(0.02, math.pi - 0.02, 11) for u in np.linspace(-1.60, 1.60, 13)], 13, 11, color)
        p.tint = False
        for v in (0.80, 1.25, 1.72, 2.20):
            for u in (-0.42, 0.0, 0.42):
                q, q2 = vec(*punkt(u, v, 1.026)), vec(*punkt(u, v, 1.2))
                nn = (q2 - q) / np.linalg.norm(q2 - q)
                e1 = np.cross(nn, (1, 0, 0))
                e1 /= np.linalg.norm(e1)
                e2 = np.cross(nn, e1)
                pts = [q] + [q + e1 * 0.017 * math.cos(t) + e2 * 0.0065 * math.sin(t) - nn * 0.0015 * abs(math.cos(t)) for t in np.linspace(0, 6.283, 10, endpoint=False)]
                p.add("matt", pts, [tuple(nn)] * 11, [(0, k + 1, (k + 1) % 10 + 1) for k in range(10)], "#17181a")
        p.tint = alt
    n = 22                                                        # Rand rundum
    pos = []
    for k_, y in ((0.94, 0.026), (1.035, 0.030), (1.035, 0.052), (0.98, 0.066)):
        for q in range(n):
            a = 2 * math.pi * q / n
            pos.append((0.101 * k_ * math.sin(a), y + 0.010 * math.cos(2 * a), (0.128 + 0.014 * abs(math.cos(a))) * k_ * math.cos(a) - 0.008))
    netz(p, "lack", pos, n, 4, color, zu=True)
    p.tint = False
    for s in (-1, 1):
        p.tube("stoff", smooth([(s * 0.092, 0.035, 0.05), (s * 0.075, -0.03, 0.02), (s * 0.03, -0.085, 0.015), (0, -0.092, 0.015)], 2), 0.004, "#2a2c2f", sides=4, flat=0.4)
        p.tube("stoff", [(s * 0.092, 0.035, -0.05), (s * 0.072, -0.035, 0.018)], 0.0035, "#2a2c2f", sides=4, flat=0.4)
    p.tint = alt


def zubehoer():
    out = []
    for i in range(2):
        p = R("helm_%d" % i, ground=False, worn=0.3, grime=0.03, ao=0.0)
        p.tint = True
        helm_form(p, "#ffffff", i)
        p.tint = False
        out.append(p)
    p = R("helmstaender", worn=0.5, grime=0.08, ao=0.12)                            # Säule mit drei Kränzen zu je vier Tellern; marks: Lage der Helme
    p.lathe("lack", [(0.24, 0), (0.24, 0.012), (0.20, 0.022), (0.030, 0.030)], "#26282b", seg=24)
    p.tube("chrom", [(0, 0.02, 0), (0, 1.72, 0)], 0.017, CHROM, sides=12)
    p.lathe("plastik", [(0.0160, 1.699), (0.026, 1.70), (0.028, 1.73), (0.016, 1.75), (0, 1.752)], "#26282b", seg=12)
    n = 0
    for k, y in enumerate((0.52, 0.92, 1.32)):
        p.lathe("lack", [(0.030, y - 0.02), (0.030, y + 0.02), (0.017, y + 0.02)], "#26282b", seg=12)
        for q in range(4):
            a = math.pi / 2 * q + 0.785 * (k % 2)
            x, z = 0.20 * math.sin(a), 0.20 * math.cos(a)
            p.tube("lack", smooth([(0, y, 0), (x * 0.7, y, z * 0.7), (x, y + 0.03, z), (x, y + 0.27, z)], 2), 0.007, "#26282b", sides=6)
            p.lathe("plastik", [(0.0, y + 0.288), (0.045, y + 0.278), (0.068, y + 0.250), (0.0, y + 0.245)][::-1], "#3a3d40", seg=12, center=(x, 0, z))
            p.lathe("plastik", [(0.0, y + 0.041), (0.030, y + 0.041), (0.032, y + 0.036), (0.0, y + 0.030)][::-1], "#3a3d40", seg=10, center=(x, 0, z))      # hier liegt der Kinnriemen
            p.marks["helm%d" % n] = (x, y + 0.135, z)
            n += 1
    p.solid((0, 0.85, 0), (0.55, 1.7, 0.55))
    out.append(p)

    def reihe(name, breite, cell, tiefe, hoehe, lagen, farbe):
        """Schachteln dicht nebeneinander, 0,93 m, hintereinander verdeckt."""
        q = R(name, ground=False, ao=0.05, grime=0.0, worn=0.3)
        r = seed(name)
        x, k = -0.455, 0
        while x + breite <= 0.46:
            for y in range(lagen if (k * 7) % 5 else max(1, lagen - 1)):
                c = cell[(k // 3) % len(cell)]
                q.pack_box(c, (x + breite / 2, hoehe * (y + 0.5) + 0.0005, 0.16 - tiefe / 2 + float(r.uniform(-0.008, 0.008))), (breite - 0.003, hoehe - 0.001, tiefe))
            x += breite + 0.002
            k += 1
        return q
    out.append(reihe("schlauchreihe", 0.088, ["schlauch0", "schlauch1", "schlauch2"], 0.10, 0.066, 3, None))
    out.append(reihe("flickreihe", 0.100, ["box08", "box06", "box05"], 0.10, 0.100, 2, None))
    p = R("klingelreihe", ground=False, ao=0.05, grime=0.0, worn=0.3)                # Klingeln auf Pappsockeln
    p.place((0, 0, -0.04))
    for k in range(9):
        x = -0.41 + k * 0.1025
        p.b("karton", x, 0, 0.10, 0.075, 0.035, 0.075, ["#c8402a", "#2a5a7a", "#e0b040"][k // 3], n=0)
        c, m = (("#c9cdd0", "chrom"), ("#c8a050", "messing"), ("#2a2d30", "lack"))[k // 3]
        p.lathe(m, [(0.020, 0.046), (0.029, 0.045), (0.031, 0.050), (0.027, 0.066), (0.015, 0.076), (0.004, 0.078), (0.004, 0.083), (0, 0.084)], c, seg=14, center=(x, 0, 0.10))
        p.lathe("plastik", [(0.021, 0.035), (0.021, 0.048)], "#1c1d1f", seg=10, center=(x, 0, 0.10))
        p.box("chrom", (x + 0.030, 0.046, 0.115), (0.020, 0.005, 0.010), CHROM, n=0)
        if k % 3 != 1:
            p.b("karton", x, 0, 0.02, 0.075, 0.075, 0.075, ["#c8402a", "#2a5a7a", "#e0b040"][k // 3], n=0)
    out.append(p)
    p = R("lichtreihe", ground=False, ao=0.05, grime=0.0, worn=0.3)                  # Scheinwerfer und Rücklichter, dahinter Schachteln
    p.place((0, 0, -0.04))
    for k in range(8):
        x = -0.405 + k * 0.116
        p.pack_box("box06" if k % 4 < 2 else "box03", (x, 0.055, 0.045), (0.105, 0.11, 0.06))
        if k % 2 == 0:
            p.lathe("lack", [(0, 0.075), (0.016, 0.080), (0.027, 0.105), (0.029, 0.130), (0.026, 0.132)], "#26282b" if k % 4 else CHROM, seg=12, axis="z", center=(x, 0.032, 0.02))
            p.sheet("plastik", disc(0.026, 12, (x, 0.032)), 0.1510, "#e8f0f4")
        else:
            p.box("plastik", (x, 0.028, 0.115), (0.036, 0.055, 0.028), "#26282b", bevel=0.007)
            p.box("plastik", (x, 0.030, 0.1305), (0.028, 0.040, 0.006), "#c02018", bevel=0.003)
    out.append(p)
    p = R("oelreihe", ground=False, ao=0.05, grime=0.0, worn=0.3)                    # Kettenöl, Reiniger, Luftpumpen
    p.place((0, 0, -0.04))
    for k in range(6):
        flasche(p, -0.42 + k * 0.062, 0, 0.12, 0.026, 0.16, ["#c8a030", "#2f7a4a"][k // 3], None, kappe="#c8402a", seg=10)
        p.lathe("papier", [(0.0266, 0.03), (0.0266, 0.095)], ["#f0e8d0", "#e8ecd8"][k // 3], seg=10, center=(-0.42 + k * 0.062, 0, 0.12))
    for k in range(4):
        x = -0.01 + k * 0.066
        p.lathe("lack", [(0.029, 0), (0.029, 0.19), (0.020, 0.205), (0.020, 0.235), (0, 0.236)], ["#2a5a8a", "#c8402a"][k // 2], seg=10, center=(x, 0, 0.12))
        p.lathe("papier", [(0.0296, 0.05), (0.0296, 0.14)], "#f0ece0", seg=10, center=(x, 0, 0.12))
    for k in range(6):
        p.lathe("alu", [(0.013, 0), (0.013, 0.20), (0.010, 0.21), (0.016, 0.215), (0.016, 0.26), (0, 0.262)], ["#26282b", "#b0b5b9", "#c8402a"][k % 3], seg=8, center=(0.275 + k * 0.034, 0, 0.12 - 0.02 * (k % 2)))
    out.append(p)
    p = wall("schlosswand", worn=0.4, grime=0.05)                                    # 1,3 m Leiste mit Bügel- und Kettenschlössern
    p.box("stahl", (0, 0.32, 0.010), (1.30, 0.045, 0.018), "#3a3d40", bevel=0.004)
    for k in range(6):
        x = -0.54 + k * 0.215
        p.tube("stahl", smooth([(x, 0.315, 0.015), (x, 0.31, 0.09), (x, 0.33, 0.10)], 2), 0.004, CHROM, sides=5)
        if k % 2 == 0:
            c = ["#e0a020", "#c8402a", "#2a5a8a"][k // 2]
            p.tube("gummi", smooth([(x - 0.055, 0.09, 0.06), (x - 0.055, 0.25, 0.06), (x - 0.035, 0.305, 0.06), (x, 0.318, 0.06), (x + 0.035, 0.305, 0.06), (x + 0.055, 0.25, 0.06), (x + 0.055, 0.09, 0.06)], 2), 0.009, "#1f2022", sides=7)
            p.tube("lack", [(x - 0.088, 0.085, 0.06), (x + 0.088, 0.085, 0.06)], 0.017, c, sides=10)
            p.lathe("chrom", [(0.010, 0), (0.010, 0.003), (0, 0.003)], CHROM, axis="z", seg=10, center=(x, 0.085, 0.076))
        else:
            for q in range(18):
                t = -1.45 + 5.99 * q / 17
                a = (x + 0.070 * math.cos(t), 0.231 + 0.092 * math.sin(t), 0.055)
                b = (x + 0.070 * math.cos(t + 0.35), 0.231 + 0.092 * math.sin(t + 0.35), 0.055)
                p.tube("stoff" if k == 3 else "stahl", [a, b], 0.011 if q % 2 else 0.009, "#24303c" if k == 3 else "#7d8286", sides=5)
            p.box("lack", (x, 0.132, 0.060), (0.075, 0.040, 0.028), "#2a2c2f", bevel=0.006)
    out.append(p)
    return out


# ------------------------------------------------------------------------------------------------ Elektro
def vorfuehrtisch():
    """Präsentationstisch 1,4 x 0,66 x 0,88 m: helle Platte auf schwarzem Gestell, unten Schubkästen mit Kartons."""
    p = R("vorfuehrtisch", worn=0.2, grime=0.05, ao=0.16, split=0.45)
    w, d, h = 1.4, 0.66, 0.88
    p.b("kiefer", 0, h - 0.045, 0, w, 0.045, d, "#c9a878", bevel=0.007, n=2)
    p.b("lack", 0, h - 0.060, 0, w - 0.06, 0.015, d - 0.06, "#1c1e21", n=0)
    for x in (-1, 1):
        for z in (-1, 1):
            p.b("lack", x * (w / 2 - 0.05), 0, z * (d / 2 - 0.05), 0.045, h - 0.06, 0.045, "#24272b", bevel=0.004)
        p.b("lack", x * (w / 2 - 0.05), 0.12, 0, 0.040, 0.030, d - 0.12, "#24272b", bevel=0.003)
    p.b("kiefer", 0, 0.15, 0, w - 0.11, 0.024, d - 0.08, "#c9a878", bevel=0.004)
    r = seed("unten")
    x = -w / 2 + 0.10
    k = 0
    while x < w / 2 - 0.26:                                       # Kartons unter dem Tisch
        b = [0.20, 0.16, 0.24][k % 3]
        for z in (0.12, -0.13):
            for q in range(1 + (k * 5 + int(z > 0)) % 3):
                p.pack_box(["box01", "box02", "box04", "box00"][(k + (z < 0)) % 4], (x + b / 2, 0.174 + 0.055 + q * 0.110, z + float(r.uniform(-0.01, 0.01))), (b - 0.01, 0.11, 0.20))
        x += b
        k += 1
    p.solid((0, h / 2, 0), (w, h, d))
    return p


def telefon(p, cell, at, turn, w=0.074, h=0.156, rand="#1d1f22", dicke=0.0085):
    """Handy oder Tablet: Rahmen, leuchtender Schirm nach +z, hinten Kamerainsel."""
    alt = lage(p, at, turn)
    p.box("alu", (0, 0, 0), (w, h, dicke), rand, bevel=0.003, n=2)
    p.box("plastik", (0, 0, dicke / 2 + 0.0002), (w - 0.003, h - 0.003, 0.0008), "#0c0d0f", n=0)
    p.glow = 0.8
    p.label(cell, (0, 0, dicke / 2 + 0.0008), (w - 0.008, h - 0.009))
    p.glow = 0.0
    if w < 0.1:
        p.box("plastik", (-w * 0.25, h * 0.36, -dicke / 2 - 0.0008), (w * 0.38, w * 0.42, 0.003), "#141517", bevel=0.001)
    p.place(*alt)


def karte(p, cell, at, wh, turn):
    """Kleines Preisschild auf dem Tisch."""
    alt = lage(p, at, turn)
    p.box("plastik", (0, 0, 0), (wh[0] + 0.003, wh[1] + 0.003, 0.002), "#d8d8d4", n=0)
    p.label(cell, (0, 0, 0.0016), wh)
    p.place(*alt)


def handys():
    out = []
    for i in range(6):                                            # Handy im Halter mit Spiralkabel und Preisschild
        p = R("handy_halter_%d" % i, worn=0.15, grime=0.02, ao=0.10)
        p.lathe("alu", [(0.036, 0), (0.036, 0.008), (0.033, 0.011), (0, 0.011)], "#c2c6c9", seg=18)
        p.tube("alu", [(0, 0.01, 0), (0, 0.075, -0.002), (0, 0.090, 0.001)], 0.007, "#b0b5b9", sides=8)
        p.box("alu", (0, 0.085, 0.0), (0.046, 0.055, 0.008), "#b0b5b9", bevel=0.002, turn=rot(0, -18))
        telefon(p, "handy%d" % i, (0, 0.1045, 0.0023), rot(0, -18), rand=["#1d1f22", "#b9bcc0", "#3a4a5e", "#c8b49a", "#1d1f22", "#5a2a34"][i])
        weg = smooth([(0.0, 0.075, -0.008), (0.012, 0.045, -0.035), (0.020, 0.010, -0.060), (0.014, 0.006, -0.10), (0.0, 0.006, -0.15)], 9)
        p.tube("gummi", [(q[0] + 0.0045 * math.cos(k * 1.25), q[1] + 0.0045 * max(0.0, math.sin(k * 1.25)), q[2]) for k, q in enumerate(weg)], 0.0014, "#26282b", sides=3)
        karte(p, "preis%02d" % ((i * 5 + 3) % 24), (0.062, 0.017, 0.012), (0.046, 0.030), rot(-10, -24))
        out.append(p)
    for i in range(2):                                            # Laptop, offen
        p = R("laptop_%d" % i, worn=0.15, grime=0.02, ao=0.08)
        c = ["#a9aeb3", "#2b2e33"][i]
        p.b("alu", 0, 0.002, 0, 0.33, 0.014, 0.225, c, bevel=0.004, n=2)
        p.b("matt", 0, 0.0155, -0.030, 0.29, 0.001, 0.105, "#17181a", n=0)
        for zz in range(5):
            for xx in range(13):
                if zz < 4 or xx in (0, 1, 2, 10, 11, 12):
                    p.flat4("plastik", [(-0.140 + xx * 0.0216, 0.0174, -0.066 + zz * 0.0205), (-0.122 + xx * 0.0216, 0.0174, -0.066 + zz * 0.0205), (-0.122 + xx * 0.0216, 0.0174, -0.082 + zz * 0.0205), (-0.140 + xx * 0.0216, 0.0174, -0.082 + zz * 0.0205)], "#3b3e43")
        p.b("plastik", -0.0, 0.0174, 0.016, 0.115, 0.0006, 0.015, "#3b3e43", n=0)
        p.b("alu", 0, 0.0155, 0.068, 0.10, 0.0008, 0.062, mix(c, "#000000", 0.12), n=0)
        alt = lage(p, (0, 0.016, -0.110), rot(0, -16))
        p.box("alu", (0, 0.108, -0.004), (0.33, 0.216, 0.007), c, bevel=0.003, n=2)
        p.box("matt", (0, 0.110, 0.0002), (0.322, 0.206, 0.001), "#0c0d0f", n=0)
        p.glow = 0.8
        p.label("laptop%d" % i, (0, 0.111, 0.0012), (0.308, 0.1925))
        p.glow = 0.0
        p.place(*alt)
        karte(p, "preis%02d" % ((i * 5 + 3) % 24), (0.215, 0.020, 0.07), (0.060, 0.038), rot(-10, -24))
        out.append(p)
    p = R("tablet_halter", worn=0.15, grime=0.02, ao=0.08)
    p.b("alu", 0, 0, 0, 0.12, 0.010, 0.12, "#b0b5b9", bevel=0.003)
    p.tube("alu", [(0, 0.01, -0.03), (0, 0.10, -0.045)], 0.009, "#b0b5b9", sides=8)
    telefon(p, "laptop1", (0, 0.105, -0.02), rot(0, -24), 0.25, 0.172, "#c2c6c9", 0.008)
    out.append(p)
    return out


def geraete():
    out = []
    p = wall("tvwand", worn=0.2, grime=0.04, ao=0.05)                                # Lattenpaneel 1,2 x 1,75 m, Ursprung Mitte; davor hängen die Fernseher
    p.box("matt", (0, 0, 0.004), (1.2, 1.75, 0.008), "#17181a", n=0)
    for k in range(20):
        p.box("nussbaum", (-0.572 + k * 0.0602, 0, 0.020), (0.038, 1.75, 0.024), mix("#6a4a32", "#8a6444", (k * 7 % 5) / 5), bevel=0.003)
    out.append(p)
    p = R("konsole", worn=0.1, grime=0.02, ao=0.08)                                  # Spielekonsole ohne Vorbild: zweifarbiger Keil mit Leuchtband, zwei Pads
    p.b("plastik", -0.02, 0, 0, 0.28, 0.022, 0.20, "#24272c", bevel=0.007, n=2)
    p.b("plastik", -0.02, 0.026, 0, 0.28, 0.026, 0.20, "#c8c4b8", bevel=0.009, n=2)
    p.glow = 1.4
    p.b("licht", -0.02, 0.0215, 0, 0.268, 0.005, 0.189, "#ff9a4a", n=0)
    p.glow = 0.0
    for q in range(8):
        p.b("matt", 0.03 + q * 0.010, 0.0515, 0, 0.004, 0.0008, 0.12, "#4a4a48", n=0)
    p.lathe("plastik", [(0.012, 0.0515), (0.012, 0.0535), (0, 0.0535)], "#24272c", seg=12, center=(-0.12, 0, 0.06))
    for x, z, t, c in ((0.20, 0.03, 0.3, "#24272c"), (0.12, 0.17, -0.35, "#c05a3a")):
        alt = lage(p, (x, 0.0195, z), dreh(0, t, 0))
        p.box("plastik", (0, 0, 0), (0.105, 0.030, 0.052), c, bevel=0.012, n=2)
        for s in (-1, 1):
            p.tube("plastik", [(s * 0.040, 0.002, 0.004), (s * 0.058, -0.004, 0.045), (s * 0.060, -0.008, 0.066)], [0.018, 0.015, 0.011], c, sides=9)
            p.lathe("gummi", [(0.006, 0.012), (0.006, 0.020), (0.0095, 0.022), (0.009, 0.026), (0, 0.025)], "#1a1b1d", seg=10, center=(s * 0.020, 0, 0.014))
        for q in range(4):
            a = q * 1.5708
            p.lathe("plastik", [(0.0042, 0.014), (0.0042, 0.018), (0, 0.0185)], ["#e0b040", "#5aa0c0", "#c84a5a", "#6ab07a"][q], seg=8, center=(0.040 + 0.0085 * math.cos(a), 0, -0.008 + 0.0085 * math.sin(a)))
        p.box("plastik", (-0.040, 0.0165, -0.008), (0.024, 0.004, 0.008), "#1a1b1d", bevel=0.001)
        p.box("plastik", (-0.040, 0.0165, -0.008), (0.008, 0.004, 0.024), "#1a1b1d", bevel=0.001)
        p.place(*alt)
    out.append(p)

    def box_(p, x, z, w, h, d, c, stoff="#2b2d31", y=0.0):
        p.b("nussbaum" if c else "plastik", x, y, z, w, h, d, c or "#1f2125", bevel=0.006, n=2)
        p.box("stoff", (x, y + h / 2, z + d / 2 + 0.002), (w - 0.016, h - 0.016, 0.004), stoff, n=0)
        for yy, r_ in ((h * 0.36, w * 0.36), (h * 0.76, w * 0.19)):
            p.lathe("gummi", [(r_, 0.004), (r_, 0.009), (r_ * 0.86, 0.011), (r_ * 0.78, 0.006), (r_ * 0.35, 0.002), (r_ * 0.32, 0.006), (0, 0.009)], "#151618", seg=18, axis="z", center=(x, y + yy, z + d / 2 + 0.002))
            p.lathe("chrom", [(r_ * 1.04, 0.002), (r_ * 1.04, 0.0065), (r_ * 0.99, 0.0075)], "#7d8286", seg=18, axis="z", center=(x, y + yy, z + d / 2 + 0.002))
    p = R("lautsprecher", worn=0.15, grime=0.03, ao=0.08)
    box_(p, 0, 0, 0.17, 0.29, 0.20, "#7a5438")
    out.append(p)
    p = R("standbox", worn=0.15, grime=0.03, ao=0.08)                                # Standbox mit drei Tönern
    p.b("lack", 0, 0, 0, 0.26, 0.02, 0.28, "#1c1e21", bevel=0.005)
    box_(p, 0, 0, 0.20, 0.50, 0.25, "#7a5438", y=0.02)
    box_(p, 0, 0, 0.20, 0.40, 0.25, "#7a5438", y=0.52)
    p.solid((0, 0.46, 0), (0.26, 0.92, 0.28))
    out.append(p)
    p = R("funkbox", worn=0.15, grime=0.03, ao=0.06)                                 # runde Boxen und Radiowecker für das Bord
    p.place((0, 0, -0.07))
    for x, c, r_, h in ((-0.33, "#b8482f", 0.045, 0.17), (-0.21, "#2f5a6e", 0.045, 0.17), (-0.10, "#2a2c30", 0.038, 0.13)):
        p.lathe("stoff", [(r_ * 0.96, 0.006), (r_, 0.012), (r_, h - 0.012), (r_ * 0.96, h - 0.006)], c, seg=18, center=(x, 0, 0.10))
        p.lathe("plastik", [(r_ * 0.96, 0), (r_ * 0.96, 0.007)], "#17181a", seg=18, center=(x, 0, 0.10))
        p.lathe("plastik", [(r_ * 0.97, h - 0.008), (r_ * 0.90, h), (r_ * 0.6, h - 0.003), (0, h - 0.003)], "#17181a", seg=18, center=(x, 0, 0.10))
    p.b("nussbaum", 0.12, 0, 0.09, 0.26, 0.15, 0.11, "#7a5438", bevel=0.010, n=2)    # Kofferradio
    p.box("stoff", (0.07, 0.075, 0.1465), (0.13, 0.115, 0.003), "#d0c4a8", n=0)
    p.glow = 0.9
    p.box("licht", (0.185, 0.115, 0.1465), (0.085, 0.030, 0.003), "#f4d8a0", n=0)
    p.glow = 0.0
    knopf(p, 0.165, 0.055, 0.145, 0.014, 0.012, "#c9b48a", "#3a2a1a", mat="messing", seg=14)
    knopf(p, 0.208, 0.055, 0.145, 0.014, 0.012, "#c9b48a", "#3a2a1a", mat="messing", seg=14)
    p.tube("leder", smooth([(0.02, 0.145, 0.09), (0.05, 0.185, 0.09), (0.19, 0.185, 0.09), (0.22, 0.145, 0.09)], 3), 0.006, "#4a2f1e", sides=6)
    p.tube("chrom", [(0.235, 0.14, 0.06), (0.30, 0.34, 0.05)], 0.002, CHROM, sides=4)
    p.b("plastik", 0.36, 0, 0.10, 0.11, 0.07, 0.07, "#24272b", bevel=0.012, n=2)
    p.glow = 1.5
    for q, x in enumerate((-0.030, -0.012, 0.012, 0.030)):
        p.box("licht", (0.36 + x, 0.036, 0.1355), (0.011, 0.026, 0.001), "#ff5a3a", n=0)
    p.glow = 0.0
    out.append(p)
    p = R("kameras", worn=0.15, grime=0.02, ao=0.06)                                 # drei Kameras und ein Objektiv, 0,9 m breit
    p.place((0, 0, -0.07))
    for i, (x, c, gr) in enumerate(((-0.34, "#1f2125", "#2f3136"), (-0.07, "#b9bcbf", "#5a3a28"), (0.20, "#1f2125", "#6a2a2a"))):
        p.b("plastik", x, 0, 0.09, 0.135, 0.080, 0.050, c, bevel=0.010, n=2)
        p.b("leder", x, 0.012, 0.0905, 0.137, 0.042, 0.051, gr, bevel=0.009)
        p.b("plastik", x - 0.055, 0.0, 0.105, 0.028, 0.078, 0.040, gr if i == 0 else c, bevel=0.010, n=2)
        p.b("plastik", x + 0.005, 0.077, 0.085, 0.050, 0.026, 0.045, c, bevel=0.008)
        L = [0.085, 0.045, 0.060][i]
        p.lathe("plastik", [(0.036, 0.0), (0.036, 0.012), (0.033, 0.014), (0.033, L * 0.7), (0.036, L * 0.72), (0.036, L), (0.031, L), (0.029, L - 0.012)], "#1a1b1e", seg=20, axis="z", center=(x + 0.010, 0.040, 0.112))
        p.lathe("gummi", [(0.0342, L * 0.25), (0.0342, L * 0.55)], "#2a2c30", seg=20, axis="z", center=(x + 0.010, 0.040, 0.112))
        p.lathe("chrom", [(0.030, 0.0), (0.018, 0.005), (0, 0.007)], "#2a3a5a", seg=16, axis="z", center=(x + 0.010, 0.040, 0.110 + L - 0.012), crease=80)
        for q, (dx, r_) in enumerate(((-0.052, 0.011), (0.048, 0.013))):
            p.lathe("alu", [(r_, 0), (r_, 0.009), (r_ * 0.85, 0.011), (0, 0.011)], "#8e9397", seg=12, center=(x + dx, 0.079, 0.085))
        karte(p, "preis%02d" % ((i * 5 + 3) % 24), (x + 0.100, 0.020, 0.135), (0.056, 0.036), rot(0, -20))
    p.lathe("plastik", [(0.038, 0), (0.038, 0.02), (0.034, 0.024), (0.034, 0.09), (0.041, 0.10), (0.041, 0.135), (0.035, 0.135), (0.032, 0.12), (0, 0.118)], "#1a1b1e", seg=20, center=(0.40, 0, 0.09))
    out.append(p)
    p = R("kopfhoerer", worn=0.15, grime=0.02, ao=0.06)                              # Bügelkopfhörer auf Ständer, Bügel färbbar
    p.lathe("alu", [(0.055, 0), (0.055, 0.006), (0.050, 0.009), (0, 0.009)], "#b0b5b9", seg=18)
    p.tube("alu", [(0, 0.008, 0), (0, 0.235, 0)], 0.007, "#b0b5b9", sides=8)
    p.box("alu", (0, 0.236, 0), (0.060, 0.012, 0.030), "#b0b5b9", bevel=0.005)
    p.tint = True
    p.tube("leder", [(0.078 * math.sin(a), 0.165 + 0.086 * math.cos(a), 0) for a in np.linspace(-1.75, 1.75, 15)], 0.013, "#f0f0f0", sides=8, flat=0.45)
    for s in (-1, 1):
        p.lathe("plastik", [(0.034, 0.0), (0.036, 0.010), (0.030, 0.020), (0, 0.022)], "#f0f0f0", at=(s * 0.076, 0.130, 0), turn=rot(0, 0, -s * 90), seg=16)
    p.tint = False
    for s in (-1, 1):
        p.lathe("leder", [(0.018, -0.020), (0.030, -0.022), (0.036, -0.012), (0.034, 0.0)], "#1c1d20", at=(s * 0.076, 0.130, 0), turn=rot(0, 0, -s * 90), seg=16)
        p.lathe("stoff", [(0.0, -0.012), (0.020, -0.013)][::-1], "#2c2e32", at=(s * 0.076, 0.130, 0), turn=rot(0, 0, -s * 90), seg=12)
        p.lathe("chrom", [(0.012, 0.0215), (0.010, 0.024), (0, 0.024)], CHROM, at=(s * 0.076, 0.130, 0), turn=rot(0, 0, -s * 90), seg=12)
    out.append(p)
    return out


def hakenwand(p, w, h, farbe="#d6d8d8"):
    """Lamellenwand mit Nuten, Ursprung unten Mitte."""
    n = round(h / 0.10)
    for k in range(n):
        p.b("lack", 0, k * h / n, 0.011, w, h / n - 0.010, 0.018, farbe, n=0)
    p.b("matt", 0, 0, 0.004, w, h, 0.007, "#8a8d8d", n=0)


def huellen_kabel():
    out = []
    p = R("huellenwand", ground=False, worn=0.15, grime=0.03, ao=0.05)               # 1 x 1,5 m, Hüllen am Haken, sechs Reihen
    hakenwand(p, 1.0, 1.5)
    r = seed("huellen")
    for y in range(6):
        for x in range(9):
            i = (x // 1 + y * 3 + (x * y) % 4) % 8
            xx, yy = -0.44 + x * 0.110, 0.045 + y * 0.243
            p.b("papier", xx, yy, 0.105, 0.088, 0.205, 0.0012, ["#f0eee8", "#26282c", "#e8dcc8"][(y + x // 3) % 3], n=0)
            p.box("plastik", (xx, yy + 0.088, 0.1105), (0.068, 0.140, 0.009), "#2a2c30", n=0)
            p.label("huelle%d" % i, (xx, yy + 0.088, 0.1156), (0.066, 0.138))
            for q in range(2):
                p.b("papier", xx + 0.002, yy + 0.002, 0.085 - q * 0.018, 0.088, 0.203, 0.008, "#c8c6c0", n=0)
            p.tube("chrom", [(xx, yy + 0.190, 0.018), (xx, yy + 0.194, 0.125)], 0.0018, CHROM, sides=3)
    out.append(p)
    p = R("kabelwand", ground=False, worn=0.15, grime=0.03, ao=0.05)                  # Kabel, Ladegeräte, Speicherkarten in Hängeschachteln
    hakenwand(p, 1.0, 1.5)
    for y in range(6):
        cells = [["box00", "box02"], ["box10", "box00"], ["box01", "box02"], ["box03", "box10"], ["box00", "box04"], ["box01", "box02"]][y]
        ring = y in (1, 4)
        for x in range(8 if not ring else 7):
            step = 0.121 if not ring else 0.138
            xx, yy = (x - (7 if not ring else 6) / 2) * step, 0.045 + y * 0.243
            if ring:                                              # Kabel als Ring mit Pappreiter
                c = ["#26282b", "#e8e6e0", "#c8502f", "#2f5a8a"][(x + y) % 4]
                for q in range(2):
                    p.tube("gummi", [(xx + (0.044 - 0.004 * q) * math.sin(a), yy + 0.075 + (0.058 - 0.004 * q) * math.cos(a), 0.095 + 0.010 * q) for a in np.linspace(0, 6.283, 15)], 0.0035, c, sides=4, cap=False)
                p.b("papier", xx, yy + 0.115, 0.100, 0.060, 0.080, 0.012, ["#2f5a8a", "#c8a030"][x // 4], n=0)
                for s in (-1, 1):
                    p.box("alu", (xx + s * 0.012, yy + 0.035, 0.108), (0.009, 0.026, 0.005), "#9da2a6", n=0)
            else:
                p.pack_box(cells[(x // 2) % 2], (xx, yy + 0.085, 0.100), (0.098, 0.150, 0.024))
                p.b("papier", xx, yy + 0.158, 0.111, 0.040, 0.035, 0.001, "#e8e6e0", n=0)
            p.tube("chrom", [(xx, yy + 0.182, 0.018), (xx, yy + 0.186, 0.130)], 0.0018, CHROM, sides=3)
    out.append(p)
    p = R("elektroreihe", ground=False, ao=0.05, grime=0, worn=0.2)                   # Schachtelreihe 0,93 m fürs Regal hinter der Theke
    p.place((0, 0, -0.09))
    x, k = -0.455, 0
    while x < 0.36:
        b, h = [(0.11, 0.14), (0.15, 0.10), (0.09, 0.17)][(k // 2) % 3]
        for q in range(max(1, int(0.2 / h))):
            p.pack_box(["box01", "box02", "box04", "box00", "box10"][(k // 2) % 5], (x + b / 2, h * (q + 0.5), 0.10), (b - 0.004, h - 0.001, 0.14))
        x += b + 0.003
        k += 1
    out.append(p)
    return out


def reparatur():
    p = R("reparaturplatz", worn=0.3, grime=0.05, ao=0.10)                           # liegt auf der Theke: Matte, offenes Handy, Lupenlampe, Schrauber, Magnetschale; 0,8 m
    p.b("gummi", 0, 0, 0, 0.56, 0.004, 0.36, "#2f5f6e", bevel=0.001)
    for k in range(6):
        p.flat4("matt", [(-0.27 + 0.09 * k, 0.0045, 0.17), (-0.2685 + 0.09 * k, 0.0045, 0.17), (-0.2685 + 0.09 * k, 0.0045, -0.17), (-0.27 + 0.09 * k, 0.0045, -0.17)], "#5a8a98")
    alt = lage(p, (-0.06, 0.004, 0.03), dreh(0, 0.12, 0))
    p.b("alu", 0, 0, 0, 0.078, 0.009, 0.160, "#2a2d31", bevel=0.003)
    p.label("handy_innen", (0, 0.0095, 0), (0.074, 0.153), turn=rot(0, -90))
    p.place(*alt)
    alt = lage(p, (0.055, 0.004, 0.02), dreh(0, -0.25, 0))                            # abgenommener Schirm mit Sprung
    p.b("plastik", 0, 0, 0, 0.074, 0.004, 0.154, "#0d0e10", bevel=0.001)
    for a, l in ((0.2, 0.06), (1.3, 0.05), (2.3, 0.07), (3.6, 0.04), (4.6, 0.06), (5.5, 0.05)):
        c, s = math.cos(a), math.sin(a)
        p.tube("chrom", [(0.01, 0.0042, 0.02), (0.01 + c * min(l, 0.024), 0.0042, 0.02 + s * l)], 0.0004, "#b0b8be", sides=3)
    p.place(*alt)
    for k in range(5):                                                                # Feinschrauber im Ständer
        x = 0.15 + k * 0.022
        p.tube("chrom", [(x, 0.030, -0.12), (x, 0.055, -0.12)], 0.0015, CHROM, sides=4)
        p.lathe("alu", [(0.001, 0.054), (0.005, 0.055), (0.0055, 0.06), (0.0055, 0.115), (0.007, 0.117), (0.007, 0.122), (0, 0.123)], ["#c8402a", "#2f5a8a", "#c8a030", "#3a7a4a", "#26282b"][k], seg=8, center=(x, 0, -0.12))
    p.b("plastik", 0.194, 0.004, -0.12, 0.13, 0.030, 0.035, "#26282b", bevel=0.004)
    p.lathe("chrom", [(0, 0.005), (0.036, 0.005), (0.042, 0.016), (0.039, 0.016), (0.034, 0.008), (0, 0.008)], CHROM, seg=18, center=(0.17, 0, 0.07))
    r = seed("magnet")
    for k in range(9):
        p.box("stahl", (0.17 + float(r.normal(0, 0.012)), 0.0105, 0.07 + float(r.normal(0, 0.012))), (0.003, 0.003, 0.006), STAHL, n=0, turn=rot(float(r.uniform(0, 180))))
    for s in (-1, 1):                                                                 # Pinzette
        p.tube("chrom", [(-0.17, 0.007, 0.10), (-0.165 + s * 0.006, 0.007, 0.03), (-0.160, 0.007, -0.035)], 0.0018, CHROM, sides=4)
    # Lupenlampe auf Gelenkarm
    p.lathe("lack", [(0.070, 0), (0.070, 0.014), (0.060, 0.022), (0, 0.022)], "#e4e2da", seg=20, center=(-0.33, 0, -0.10))
    p.tube("lack", [(-0.33, 0.02, -0.10), (-0.36, 0.26, -0.12)], 0.007, "#e4e2da", sides=8)
    p.lathe("plastik", [(0, -0.012), (0.014, -0.010), (0.014, 0.010), (0, 0.012)], "#26282b", seg=12, axis="z", center=(-0.36, 0.265, -0.12))
    p.tube("lack", [(-0.36, 0.265, -0.12), (-0.17, 0.34, -0.03)], 0.007, "#e4e2da", sides=8)
    alt = lage(p, (-0.085, 0.325, 0.01), rot(20, 22))
    p.lathe("lack", [(0.066, -0.014), (0.092, -0.012), (0.095, 0.004), (0.088, 0.016), (0.068, 0.014), (0.066, -0.014)][::-1], "#e4e2da", seg=26)
    p.glow = 1.3
    p.lathe("licht", [(0.068, -0.0146), (0.086, -0.0142)], "#f4f8ff", seg=26)
    p.glow = 0.0
    p.alpha = 0.22
    p.lathe("glas", [(0.067, 0.0), (0.04, 0.007), (0, 0.010)], "#d8ecf4", seg=22, crease=80)
    p.place(*alt)
    p2 = wall("leuchtband", worn=0.1, ao=0)                                           # 1 m warmes Lichtband in Aluleiste
    p2.box("alu", (0, 0, 0.012), (1.0, 0.030, 0.024), "#b0b5b9", bevel=0.003)
    p2.glow = 1.5
    p2.box("licht", (0, 0, 0.0245), (0.99, 0.018, 0.002), "#ffeccc", n=0)
    p2.glow = 0.0
    return [p, p2]


# ------------------------------------------------------------------------------------------------ Haushalt
def teller(p, x, y, z, r, cell=None, color="#e6e2d8", stehend=False, tief=0.0):
    if stehend:                                                   # lehnt schräg, Bild nach vorn
        alt = lage(p, (x, y + r * 0.96, z), rot(0, -14))
        p.lathe("keramik", [(0, -0.012), (r * 0.6, -0.010), (r, 0.004), (r * 0.98, 0.007), (r * 0.62, -0.003), (0, -0.003)], color, seg=20, axis="z", crease=60)
        if cell:
            p.round_label(cell, r * 0.985, 0.0075, seg=20, part=0.98)
        p.place(*alt)
    else:
        p.lathe("keramik", [(r * 0.55, 0), (r * 0.60, 0.003), (r, 0.018 + tief), (r * 0.985, 0.021 + tief), (r * 0.62, 0.007), (0, 0.007)], color, seg=14, center=(x, y, z), crease=60)


def schuessel(p, x, y, z, r, h, color, innen="#efece4", seg=16, voll=True):
    p.lathe("keramik", [(r * 0.45, 0), (r * 0.50, h * 0.08), (r * 0.85, h * 0.55), (r, h * 0.97), (r * 0.985, h)], color, seg=seg, center=(x, y, z), crease=60)
    if not voll:                                                  # im Stapel sieht man nur den Rand
        return
    p.lathe("keramik", [(r * 0.985, h), (r * 0.95, h * 0.96), (r * 0.78, h * 0.5), (r * 0.4, h * 0.16), (0, h * 0.13)], innen, seg=seg, center=(x, y, z), crease=60)


def becher(p, x, y, z, color, turn=0.6, r=0.040, h=0.092, innen="#efece4", seg=12):
    p.lathe("keramik", [(r * 0.93, 0), (r, h * 0.08), (r, h), (r * 0.90, h), (r * 0.86, h * 0.25)], color, seg=seg, center=(x, y, z))
    c, s = math.sin(turn), math.cos(turn)
    p.tube("keramik", [(x + c * r * 0.95, y + h * 0.80, z + s * r * 0.95), (x + c * r * 1.65, y + h * 0.72, z + s * r * 1.65), (x + c * r * 1.65, y + h * 0.36, z + s * r * 1.65), (x + c * r * 0.95, y + h * 0.22, z + s * r * 0.95)], 0.0055, color, sides=3, cap=False)


def topf(p, x, y, z, r, h, color="#b4b9bd", mat="chrom", deckel=True, turn=0.0, seg=20):
    c, s = math.cos(turn), math.sin(turn)
    p.lathe(mat, [(0, 0), (r * 0.94, 0), (r, h * 0.05), (r, h * 0.96), (r * 1.03, h), (r * 0.97, h)] + ([] if deckel else [(r * 0.96, h * 0.1), (0, h * 0.08)]), color, seg=seg, center=(x, y, z))
    for q in (-1, 1):
        a = vec(x + q * c * r, y + h * 0.78, z - q * s * r)
        o, t = vec(q * c, 0, -q * s), vec(s, 0, c)
        i = o * (r - math.sqrt(r * r - 0.035 ** 2) + 0.004)       # Enden bis an die runde Wand
        p.tube("plastik" if mat == "chrom" else mat, [tuple(a + t * 0.035 - i), tuple(a + t * 0.030 + o * 0.028), tuple(a - t * 0.030 + o * 0.028), tuple(a - t * 0.035 - i)], 0.007, "#1d1e20" if mat == "chrom" else color, sides=6)
    if deckel:
        p.lathe(mat, [(r * 1.03, h), (r * 1.03, h + 0.006), (r * 0.75, h + 0.022), (r * 0.12, h + 0.032), (0, h + 0.033)], color, seg=seg, center=(x, y, z), crease=60)
        p.lathe("plastik", [(0.007, h + 0.032), (0.007, h + 0.042), (0.019, h + 0.046), (0.019, h + 0.056), (0, h + 0.058)], "#1d1e20", seg=10, center=(x, y, z))


def pfanne(p, r, color="#26282b", griff="#1d1e20", innen="#3a3c3f", seg=22):
    """Pfanne liegend, Ursprung Mitte unten, Griff nach +z."""
    p.lathe("eisen", [(0, 0), (r * 0.80, 0), (r * 0.86, 0.004), (r, 0.042), (r * 0.985, 0.045), (r * 0.80, 0.007), (0, 0.007)], color, seg=seg)
    p.tube("plastik", [(0, 0.036, r * 0.98), (0, 0.048, r + 0.05), (0, 0.062, r + 0.19)], [0.008, 0.011, 0.012], griff, sides=8, flat=0.7)
    p.lathe("chrom", [(0.005, 0), (0.013, 0), (0.013, 0.012), (0.005, 0.012)], CHROM, axis="z", seg=8, center=(0, 0.040, r))


def kerze(p, x, y, z, r, h, color, brennt=False, seg=12):
    p.lathe("plastik_alt", [(r, 0), (r, h - 0.004), (r * 0.9, h), (r * 0.5, h - 0.004), (0, h - 0.004)], color, seg=seg, center=(x, y, z))
    p.tube("matt", [(x, y + h - 0.004, z), (x + 0.001, y + h + 0.010, z)], 0.0012, "#2a2622", sides=3)


HB = ["#c25a44", "#3f6f86", "#d9a944", "#6f8f6a", "#e6e0d2", "#8a4a5a", "#2f3a4a", "#7aa6a8"]


def hausreihen():
    """Vorgebaute Regalreihen, 0,93 m breit, rund 0,2 bis 0,28 m hoch, um die Mitte des Regalbodens."""
    out = []

    def neu(name):
        q = R("hausreihe_" + name, ground=False, ao=0.07, grime=0.0, worn=0.25)
        q.place((0, 0, -0.150 if name not in ("pfannen", "vasen", "dosen") else -0.165))
        out.append(q)
        return q
    p = neu("toepfe")
    for k, (x, r, h, c, m) in enumerate(((-0.34, 0.115, 0.13, "#b4b9bd", "chrom"), (-0.06, 0.10, 0.12, "#a8402f", "emaille"), (0.19, 0.095, 0.11, "#3f6f86", "emaille"), (0.39, 0.070, 0.09, "#b4b9bd", "chrom"))):
        topf(p, x, 0, 0.17, r, h, c, m, turn=0.15 * k)
    p = neu("pfannen")                                            # stehen hochkant im Drahtgestell
    for k in range(7):
        r = [0.13, 0.12, 0.135, 0.11, 0.13, 0.12, 0.10][k]
        alt = lage(p, (-0.40 + k * 0.128, r + 0.012, 0.13), rot(52, 0, 0) @ rot(0, 90) @ rot(180))
        pfanne(p, r, ["#26282b", "#7a2f26", "#26282b", "#3a4a52"][k % 4], seg=18)
        p.place(*alt)
        for s in (-1, 1):
            p.tube("chrom", [(-0.455 + k * 0.128, 0.004, 0.13 + s * 0.09), (-0.44 + k * 0.128, 0.13, 0.13 + s * 0.09)], 0.0025, CHROM, sides=4)
    for s in (-1, 1):
        p.tube("chrom", [(-0.46, 0.004, 0.13 + s * 0.09), (0.46, 0.004, 0.13 + s * 0.09)], 0.003, CHROM, sides=4)
    p = neu("teller")
    for k in range(4):
        x = -0.345 + k * 0.23
        c = ["#ece8dd", "#ecdfc6", "#e2e8e0", "#ece8dd"][k]
        teller(p, x, 0.002, 0.045, 0.108, "teller%d" % (k % 3), c, stehend=True)
        n = 5 + k % 3
        for q in range(n):
            c2 = mix(c, ["#3f6f86", "#c25a44", "#6f8f6a", "#3f6f86"][k], 0.0 if q % 2 else 0.25)
            if q == n - 1:
                teller(p, x, q * 0.0085, 0.225, 0.095, None, c2)
                p.lathe("keramik", [(0.0545, q * 0.0085 - 0.0085), (0.053, q * 0.0085 + 0.001)], c2, seg=14, center=(x, 0, 0.225))
            else:
                p.lathe("keramik", ([(0.0552, q * 0.0085 - 0.0084)] if q else []) + [(0.055, q * 0.0085), (0.095, q * 0.0085 + 0.018), (0.090, q * 0.0085 + 0.020)], c2, seg=14, center=(x, 0, 0.225))
    p = neu("schuesseln")
    for k in range(5):
        x = -0.365 + k * 0.183
        c = HB[(k * 3 + 1) % 8]
        for q in range(4 - k % 2):
            schuessel(p, x, q * 0.030, 0.20, 0.080, 0.070, mix(c, "#ffffff", 0.08 * q), seg=12, voll=q == 3 - k % 2)
            if q:                                                 # Innenwand der Schüssel darunter
                p.lathe("keramik", [(0.0785, q * 0.030 + 0.0385), (0.066, q * 0.030 + 0.004), (0.0385, q * 0.030 + 0.0045)], "#d8d2c4", seg=12, center=(x, 0, 0.20))
        if k % 2 == 0:
            schuessel(p, x + 0.09, 0, 0.07, 0.060, 0.055, HB[(k + 4) % 8], seg=12)
    p = neu("becher")
    for k in range(9):
        for z in (0.24, 0.13):
            becher(p, -0.41 + k * 0.103, 0, z, HB[(k // 3 * 3 + (z < 0.2)) % 8], 0.6 + 0.3 * (k % 3), seg=10)
        if k % 3 != 1:
            becher(p, -0.41 + k * 0.103, 0.0915, 0.13, HB[(k // 3 * 3 + 1) % 8], 0.9, seg=10)
    p = neu("glaeser")
    p.alpha = 0.26
    for k in range(10):
        for z in (0.24, 0.14):
            x, art = -0.415 + k * 0.092, k // 4
            if art == 0:
                pr = [(0.026, 0.004), (0.033, 0.12), (0.031, 0.12)]
            elif art == 1:
                pr = [(0.030, 0.0), (0.030, 0.004), (0.004, 0.010), (0.004, 0.075), (0.026, 0.095), (0.034, 0.13), (0.029, 0.17)]
            else:
                pr = [(0.036, 0.004), (0.038, 0.085), (0.036, 0.085)]
            p.lathe("glas", pr, ["#cfe6ea", "#dfecea", "#e8d9b0"][art], seg=12, center=(x, 0, z), crease=60)
            if art != 1:
                p.lathe("glas", [(pr[0][0] * 0.99, 0.0), (pr[0][0] * 0.99, 0.008), (0, 0.008)], "#b8d4d8", seg=10, center=(x, 0, z))
    p.alpha = 0.18
    for k in range(3):
        p.pack_box("haus2", (-0.30 + k * 0.30, 0.09, 0.045), (0.26, 0.18, 0.075))
    p = neu("kerzen")
    for k in range(11):
        x = -0.42 + k * 0.084
        c = ["#e9dcc0", "#b8503c", "#7a8f6a", "#d9b06a", "#8a5a6a"][(k // 2) % 5]
        kerze(p, x, 0, 0.23, 0.028, [0.075, 0.12][k % 2], c)
        if k < 5:
            kerze(p, x + 0.03, 0, 0.14, 0.032, 0.16, mix(c, "#ffffff", 0.1))
    for k in range(4):                                            # Duftkerzen im Glas mit Banderole
        x = 0.06 + k * 0.118
        p.lathe("keramik", [(0.040, 0), (0.042, 0.004), (0.042, 0.085), (0.037, 0.085), (0.036, 0.070), (0, 0.070)], ["#d9d2c2", "#4a5a52", "#8a4a3a", "#d9d2c2"][k], seg=14, center=(x, 0, 0.12))
        p.lathe("papier", [(0.0425, 0.02), (0.0425, 0.06)], ["#b8503c", "#e9dcc0", "#e9dcc0", "#3f6f86"][k], seg=14, center=(x, 0, 0.12))
    p = neu("dosen")                                              # Vorratsdosen mit Schrift
    for k in range(7):
        x = -0.40 + k * 0.133
        i = k % 4
        r, h = 0.056, [0.17, 0.14, 0.19, 0.12][i]
        c = ["#8a5236", "#3a7494", "#b8553a", "#54784e"][i]
        p.lathe("emaille", [(r, 0), (r, h)], c, seg=18, center=(x, 0, 0.18))
        p.lathe("emaille", [(r * 0.98, h - 0.0005), (r * 1.03, h), (r * 1.03, h + 0.022), (r * 0.95, h + 0.028), (0.012, h + 0.030), (0.010, h + 0.040), (0.013, h + 0.048), (0, h + 0.050)], mix(c, "#ffffff", 0.2), seg=18, center=(x, 0, 0.18))
        q = [(x + (r + 0.0006) * math.sin(a), 0, 0.18 + (r + 0.0006) * math.cos(a)) for a in np.linspace(-0.9, 0.9, 7)]
        for s in range(6):
            a0, a1 = q[s], q[s + 1]
            p.quad("dosen", [(a0[0], 0.030, a0[2]), (a1[0], 0.030, a1[2]), (a1[0], 0.030 + 0.075, a1[2]), (a0[0], 0.030 + 0.075, a0[2])], part=((i + s / 6) / 4, 0.0, (i + (s + 1) / 6) / 4, 1.0))
    p = neu("kartons")
    x, k = -0.455, 0
    for c, b, h, n in (("haus0", 0.24, 0.115, 2), ("haus7", 0.20, 0.155, 1), ("haus4", 0.115, 0.095, 2), ("haus4", 0.115, 0.095, 2), ("haus3", 0.135, 0.120, 2), ("haus6", 0.10, 0.075, 3)):
        for q in range(n):
            p.pack_box(c, (x + b / 2, h * (q + 0.5), 0.17 + 0.006 * (q % 2)), (b - 0.003, h - 0.001, 0.22))
        x += b + 0.003
    p = neu("birnen")
    for k in range(8):
        x = -0.405 + k * 0.116
        for q in range(2):
            p.pack_box("haus4" if k % 4 < 3 else "box09", (x, 0.042 + q * 0.085, 0.14), (0.108, 0.084, 0.10))
        if k % 2:                                                 # ausgepackte Birne davor
            p.glow = 0.0
            p.lathe("keramik", [(0.012, 0.028), (0.014, 0.034), (0.029, 0.062), (0.030, 0.076), (0.022, 0.094), (0, 0.102)], "#f2e8c8", seg=12, center=(x, 0, 0.265), crease=80)
            p.lathe("chrom", [(0.010, 0), (0.0135, 0.004), (0.012, 0.010), (0.0135, 0.014), (0.012, 0.020), (0.013, 0.028)], "#b4b9bd", seg=10, center=(x, 0, 0.265))
    p = neu("werkzeug")                                           # Hämmer, Zangen, Rollen, Schraubenkartons
    for k in range(3):
        p.pack_box("haus6", (-0.40 + k * 0.105, 0.04, 0.23), (0.10, 0.078, 0.10))
        p.pack_box("haus6", (-0.40 + k * 0.105, 0.118, 0.23), (0.10, 0.078, 0.10))
    for k in range(4):                                            # Hämmer im Eimer
        a = k * 1.57 + 0.3
        p.tube("eiche", [(0.02 + 0.02 * math.sin(a), 0.018, 0.18 + 0.02 * math.cos(a)), (0.02 + 0.055 * math.sin(a), 0.26, 0.18 + 0.055 * math.cos(a))], 0.010, "#c39a66", sides=6)
        p.box("eisen", (0.02 + 0.057 * math.sin(a), 0.265, 0.18 + 0.057 * math.cos(a)), (0.075, 0.022, 0.022), "#4a4d50", bevel=0.003, turn=rot(math.degrees(a) + 40))
    p.lathe("emaille", [(0.062, 0), (0.080, 0.15), (0.084, 0.152), (0.076, 0.15), (0.060, 0.02), (0, 0.02)], "#3f6f86", seg=16, center=(0.02, 0, 0.18))
    for k in range(6):                                            # Klebeband, Schnur
        c = ["#c8a878", "#8a8e92", "#b8503c"][k % 3]
        for q in range(3):
            p.lathe("plastik", [(0.026, q * 0.032), (0.044, q * 0.032), (0.044, q * 0.032 + 0.032), (0.026, q * 0.032 + 0.032), (0.026, q * 0.032)], c if q % 2 == 0 else mix(c, "#000000", 0.2), seg=12, center=(0.19 + (k % 3) * 0.10, 0, 0.25 - (k // 3) * 0.10))
    p = neu("vasen")
    for k, (x, r, h, c) in enumerate(((-0.38, 0.055, 0.22, 1), (-0.24, 0.070, 0.14, 4), (-0.09, 0.045, 0.24, 0), (0.05, 0.065, 0.17, 7), (0.20, 0.050, 0.23, 3), (0.34, 0.070, 0.13, 2))):
        pr = [[(0.6, 0), (0.95, 0.2), (1, 0.4), (0.5, 0.8), (0.45, 0.9), (0.6, 1), (0.5, 1), (0.36, 0.9)], [(0.5, 0), (1, 0.35), (0.9, 0.7), (0.5, 0.92), (0.55, 1), (0.45, 1), (0.4, 0.9)], [(0.8, 0), (1, 0.05), (0.9, 0.95), (0.95, 1), (0.8, 1), (0.75, 0.9)]][k % 3]
        p.lathe("keramik", [(r * a, h * b) for a, b in pr], HB[c], seg=18, center=(x, 0, 0.18), crease=50)
    p = neu("koerbe")                                             # Körbchen mit Wäscheklammern, Schwämmen, Bürsten
    for k in range(4):
        x = -0.345 + k * 0.23
        w, d, h = 0.21, 0.26, 0.10
        for sx, sz, l, t in ((0, 1, w, 0), (0, -1, w, 0), (1, 0, d, 90), (-1, 0, d, 90)):
            for y in range(3):
                p.box("geflecht", (x + sx * w / 2, 0.018 + y * 0.034, 0.18 + sz * d / 2), (l, 0.0345, 0.008), ["#b98d5a", "#a87c4a"][y % 2], n=0, turn=rot(t))
        p.b("geflecht", x, 0.0, 0.18, w, 0.006, d, "#a87c4a", n=0)
        p.b("matt", x, 0.004, 0.18, w - 0.006, [0.079, 0.066, 0.062, 0.066][k], d - 0.006, ["#a88a60", "#a8944a", "#8a6a44", "#6a6258"][k], n=0)      # Füllung, die Stücke liegen obenauf
        r = seed("korb%d" % k)
        for q in range(10):
            xx, zz, yy, t = x + float(r.uniform(-0.075, 0.075)), 0.18 + float(r.uniform(-0.10, 0.10)), 0.075 + 0.7 * float(r.uniform(0, 0.035)), float(r.uniform(0, 180))
            if k == 0:
                p.box("kiefer", (xx, yy, zz), (0.013, 0.012, 0.075), ["#d9b98a", "#c25a44", "#3f6f86"][q % 3], n=0, turn=rot(t, 12))
            elif k == 1:
                p.box("stoff", (xx, yy, zz), (0.065, 0.032, 0.095), ["#e0c040", "#6fa06a", "#d98a9a"][q % 3], bevel=0.006, turn=rot(t, 8))
            elif k == 2:
                p.box("eiche", (xx, yy, zz), (0.045, 0.018, 0.115), "#c39a66", bevel=0.005, turn=rot(t, 6))
                p.box("matt", (xx, yy - 0.018, zz), (0.036, 0.020, 0.10), "#e0d6be", n=0, turn=rot(t, 6))
            else:
                p.lathe("stoff", [(0, -0.05), (0.022, -0.05), (0.026, -0.04), (0.026, 0.04), (0.022, 0.05), (0, 0.05)], HB[q % 8], at=(xx, yy, zz), turn=rot(t, 90), seg=9)
    p = neu("tuecher")
    for k in range(5):
        x = -0.37 + k * 0.185
        y = 0.0
        for q in range(5):
            gefaltet(p, x, y, 0.19, 0.165, 0.23, 0.034, HB[(k * 2 + q // 2) % 8], 0.02 * (q % 3 - 1), 2)
            y += 0.034
    p = neu("putzmittel")
    for k in range(10):
        x = -0.41 + k * 0.091
        i = (k // 3) % 3
        for z in (0.24, 0.15) if k % 2 else (0.24,):
            flasche(p, x, 0, z, 0.036, [0.23, 0.25, 0.20][i], ["#6ab0d0", "#e0c848", "#a8cce0"][i], ["care03", "care04", "care14"][i] if z > 0.2 else None, kappe=["#e8e8e2", "#c8402a", "#7a3a7a"][i], seg=9, flach=0.72, pumpe=False)
    return out


def hausrat():
    out = []
    for i in range(3):                                            # gedeckte Auslagen für die Thementische, 1,2 x 0,7 m
        p = R("auslage_%d" % i, ground=False, ao=0.08, grime=0.0, worn=0.2)
        if i == 0:                                                # Geschirr
            for k, (x, z) in enumerate(((-0.40, 0.17), (0.0, 0.17), (0.40, 0.17))):
                p.b("stoff", x, 0, z, 0.36, 0.004, 0.27, ["#c9b48e", "#7f9a98", "#c9b48e"][k], bevel=0.001)
                teller(p, x, 0.004, z, 0.118, None, "#e8e4d8")
                teller(p, x, 0.0105, z, 0.088, None, ["#3f6f86", "#c25a44", "#6f8f6a"][k])
                schuessel(p, x, 0.0170, z, 0.062, 0.050, "#e8e4d8", seg=14)
                for s, h in ((-1, "g"), (1, "m")):
                    p.b("chrom", x + s * 0.145, 0.0045, z, 0.010, 0.003, 0.17, CHROM, bevel=0.001)
                    p.b("chrom", x + s * 0.145, 0.0045, z - 0.085, 0.020, 0.003, 0.055, CHROM, bevel=0.001)
                becher(p, x + 0.12, 0, z - 0.19, ["#3f6f86", "#c25a44", "#6f8f6a"][k])
            p.lathe("keramik", [(0.06, 0), (0.095, 0.05), (0.10, 0.10), (0.075, 0.16), (0.045, 0.175)], "#c25a44", seg=20, center=(0, 0, -0.17), crease=60)      # Kanne
            p.lathe("keramik", [(0.050, 0.172), (0.048, 0.182), (0.012, 0.195), (0.010, 0.205), (0.015, 0.215), (0, 0.218)], "#c25a44", seg=16, center=(0, 0, -0.17))
            p.tube("keramik", smooth([(0.085, 0.06, -0.17), (0.14, 0.09, -0.17), (0.165, 0.155, -0.17)], 3), [0.018, 0.017, 0.015, 0.013, 0.012, 0.011, 0.010], "#c25a44", sides=8)
            p.tube("keramik", smooth([(-0.085, 0.14, -0.17), (-0.15, 0.13, -0.17), (-0.14, 0.06, -0.17), (-0.09, 0.05, -0.17)], 3), 0.008, "#c25a44", sides=6)
            for s in (-1, 1):
                teller(p, s * 0.36, 0.0, -0.22, 0.125, "teller%d" % (0 if s < 0 else 1), "#ece8dd", stehend=True)
        elif i == 1:                                              # Küche: Töpfe, Pfanne, Holz
            topf(p, -0.38, 0, -0.10, 0.125, 0.15, "#a8402f", "emaille", turn=0.3)
            topf(p, -0.10, 0, -0.19, 0.095, 0.12, "#a8402f", "emaille", turn=-0.2)
            alt = lage(p, (0.24, 0.0, -0.08), rot(-155))
            pfanne(p, 0.14)
            p.place(*alt)
            alt = lage(p, (-0.12, 0.0, 0.14), rot(100))
            pfanne(p, 0.11, "#7a2f26")
            p.place(*alt)
            p.b("eiche", 0.34, 0, 0.19, 0.36, 0.022, 0.23, "#b98a58", bevel=0.007, n=2)
            p.b("chrom", 0.32, 0.022, 0.19, 0.19, 0.003, 0.030, CHROM, bevel=0.001)
            p.b("plastik", 0.46, 0.020, 0.19, 0.10, 0.018, 0.024, "#1d1e20", bevel=0.005)
            p.lathe("keramik", [(0.050, 0), (0.055, 0.01), (0.055, 0.14), (0.050, 0.14), (0.048, 0.03), (0, 0.03)], "#d9d2c0", seg=16, center=(0.50, 0, -0.18))
            for k in range(7):                                    # Kochlöffel
                a = k * 0.9
                q0, q1 = vec(0.50 + 0.01 * math.sin(a), 0.03, -0.18 + 0.01 * math.cos(a)), vec(0.50 + 0.065 * math.sin(a), 0.27 + 0.02 * (k % 3), -0.18 + 0.065 * math.cos(a))
                p.tube("eiche", [tuple(q0), tuple(q1)], 0.0055, ["#c39a66", "#a87c4a"][k % 2], sides=5)
                p.blob("eiche", tuple(q1), (0.020, 0.030, 0.008), ["#c39a66", "#a87c4a"][k % 2], 0.0, "l%d" % k, 8, 5, turn=rot(math.degrees(a)))
            for k in range(3):
                gefaltet(p, -0.42, k * 0.022, 0.20, 0.20, 0.14, 0.022, HB[[4, 0, 1][k]], 0.05 * k)
        else:                                                     # Kerzen und Wohnen
            p.b("stoff", 0, 0, 0, 0.36, 0.004, 0.68, "#6a7f78", bevel=0.001)
            for k, (x, z, h) in enumerate(((-0.10, 0.02, 0.24), (0.0, -0.08, 0.30), (0.10, 0.02, 0.20))):       # Leuchter
                p.lathe("messing", [(0.045, 0.004), (0.045, 0.010), (0.012, 0.018), (0.008, 0.03), (0.008, h - 0.03), (0.018, h - 0.015), (0.018, h), (0.011, h)], "#b8924c", seg=14, center=(x, 0, z))
                p.lathe("plastik_alt", [(0.011, h - 0.01), (0.010, h + 0.19), (0.002, h + 0.205)], "#e9dcc0", seg=8, center=(x, 0, z))
            for k, (x, z) in enumerate(((-0.45, 0.20), (-0.33, 0.24), (-0.40, 0.08), (0.34, 0.22), (0.46, 0.20), (0.42, 0.07))):
                c = HB[(k * 3) % 8]
                kerze(p, x, 0, z, 0.038, [0.10, 0.07, 0.15][k % 3], c, seg=14)
            for k, (x, c, r, h) in enumerate(((-0.43, 7, 0.075, 0.26), (0.42, 0, 0.085, 0.20))):
                p.lathe("keramik", [(r * 0.6, 0), (r, h * 0.35), (r * 0.8, h * 0.7), (r * 0.35, h * 0.88), (r * 0.45, h), (r * 0.35, h), (r * 0.28, h * 0.85)], HB[c], seg=20, center=(x, 0, -0.18), crease=55)
                for q in range(9):                                # Trockengräser
                    a = q * 0.7
                    l = 0.30 + 0.04 * (q % 3)
                    b_ = vec(x + 0.13 * math.sin(a), h + l * 0.85, -0.18 + 0.13 * math.cos(a))
                    p.tube("matt", [(x + r * 0.31 * math.sin(a), h * 0.93, -0.18 + r * 0.31 * math.cos(a)), (x + 0.04 * math.sin(a), h + l * 0.45, -0.18 + 0.04 * math.cos(a)), tuple(b_)], 0.0018, "#b89a62", sides=3)
                    p.blob("matt", tuple(b_), (0.008, 0.045, 0.008), "#d0b47c", 0.1, "g%d%d" % (k, q), 5, 5, turn=rot(math.degrees(a), 18))
            p.lathe("geflecht", [(0.10, 0.004), (0.13, 0.05), (0.135, 0.055), (0.125, 0.05), (0.095, 0.010), (0, 0.010)], "#b98d5a", seg=18, center=(0.0, 0, 0.24))
            for q in range(6):
                p.blob("strick", (0.055 * math.sin(q), 0.045, 0.24 + 0.055 * math.cos(q)), (0.036, 0.034, 0.036), HB[(q * 3 + 1) % 8], 0.05, "w%d" % q, 9, 6)
        out.append(p)
    p = R("thementisch", worn=0.45, grime=0.10, ao=0.16, split=0.45)                  # 1,3 x 0,8 x 0,78 m, gedrechselte Beine, unten Bord; Holz färbbar
    w, d, h = 1.3, 0.8, 0.78
    p.tint = True
    for k in range(4):
        p.b("eiche", 0, h - 0.035, -d / 2 + (k + 0.5) * d / 4, w, 0.035, d / 4 - 0.002, mix("#ffffff", "#d8d8d8", (k * 3 % 4) / 4), bevel=0.005)
    p.tint = False
    for s in (-1, 1):
        p.b("lackholz", 0, h - 0.115, s * (d / 2 - 0.07), w - 0.16, 0.080, 0.022, "#dcd5c4", bevel=0.004)
        p.b("lackholz", s * (w / 2 - 0.07), h - 0.115, 0, 0.022, 0.080, d - 0.16, "#dcd5c4", bevel=0.004)
        for z in (-1, 1):
            c = (s * (w / 2 - 0.07), 0, z * (d / 2 - 0.07))
            p.b("lackholz", c[0], h - 0.135, c[2], 0.075, 0.10, 0.075, "#dcd5c4", bevel=0.005)
            p.lathe("lackholz", [(0.018, 0), (0.026, 0.02), (0.022, 0.05), (0.034, 0.10), (0.034, 0.20), (0.022, 0.22), (0.032, 0.30), (0.036, 0.50), (0.026, 0.60), (0.034, 0.62), (0.034, h - 0.135)], "#dcd5c4", seg=8, center=c)
    p.b("lackholz", 0, 0.13, 0, w - 0.13, 0.022, d - 0.13, "#dcd5c4", bevel=0.004)
    for k, (x, c, b_, hh) in enumerate(((-0.40, "haus0", 0.30, 0.17), (-0.40, "haus1", 0.28, 0.17), (0.0, "haus7", 0.27, 0.20), (0.36, "haus2", 0.30, 0.18), (0.36, "haus5", 0.26, 0.15))):
        y = 0.152 + (0.17 if k == 1 else 0.18 if k == 4 else 0)
        for s in (0, 180):
            alt = lage(p, (0, 0, 0), rot(s))
            p.pack_box(c, (x if s == 0 else -x, y + hh / 2, 0.16), (b_, hh, 0.26))
            p.place(*alt)
    p.solid((0, h / 2, 0), (w, h, d))
    out.append(p)
    p = R("eimerstapel", worn=0.35, grime=0.05, ao=0.12)                             # Zinkeimer und bunte Eimer ineinander
    for x, z, n, c, m in ((-0.17, 0, 5, "#a9aeb2", "blech"), (0.17, 0.02, 4, "#b8503c", "plastik"), (0.0, 0.24, 1, "#3f6f86", "plastik")):
        for q in range(n):
            y = q * 0.055
            c2 = mix(c, "#ffffff", 0.10 * (q % 2)) if m == "blech" else ["#b8503c", "#d9a944", "#3f6f86", "#6f8f6a"][(q + (n == 1) * 2) % 4]
            if q == n - 1:
                p.lathe(m, [(0.098, y), (0.138, y + 0.24), (0.144, y + 0.242), (0.144, y + 0.254), (0.134, y + 0.252), (0.095, y + 0.012), (0, y + 0.012)], c2, seg=18, center=(x, 0, z))
                if q:
                    p.lathe(m, [(0.130, y + 0.1965), (0.1343, y + 0.1970)], c2, seg=18, center=(x, 0, z))
                p.tube("stahl", smooth([(x - 0.1385, y + 0.235, z), (x - 0.12, y + 0.20, z + 0.09), (x, y + 0.17, z + 0.150), (x + 0.12, y + 0.20, z + 0.09), (x + 0.1385, y + 0.235, z)], 3), 0.0028, STAHL, sides=4)
            else:
                p.lathe(m, [(0.098, y) if q == 0 else (0.1337, y + 0.1965), (0.138, y + 0.24), (0.144, y + 0.242), (0.144, y + 0.254), (0.134, y + 0.252)], c2, seg=18, center=(x, 0, z))
    p.solid((0, 0.22, 0.08), (0.62, 0.44, 0.56))
    out.append(p)
    p = R("besenstaender", worn=0.4, grime=0.08, ao=0.14)                            # Tonne mit Besen, Schrubbern, Moppstielen
    p.lathe("blech", [(0.17, 0), (0.19, 0.005), (0.20, 0.42), (0.208, 0.425), (0.208, 0.44), (0.192, 0.438), (0.18, 0.05), (0, 0.05)], "#9da2a6", seg=22)
    r = seed("besen")
    for k in range(8):
        a = k * 0.785 + 0.2
        q0, q1 = vec(0.06 * math.sin(a), 0.049, 0.06 * math.cos(a)), vec(0.20 * math.sin(a), 1.16 + 0.05 * (k % 3), 0.20 * math.cos(a))
        p.tube("eiche" if k % 3 else "stahl", [tuple(q0), tuple(q1)], 0.011, ["#8a8e92", "#c39a66", "#b8503c"][k % 3], sides=7)
        alt = lage(p, q1, rot(math.degrees(a) + 90, 0) @ rot(0, 0, 0))
        c = [HB[0], "#b98d5c", HB[1], HB[2]][k % 4]
        p.box("eiche", (0, 0.015, 0), (0.24 if k % 4 else 0.18, 0.030, 0.045), c, bevel=0.007)
        for q in range(9):
            p.box("matt", (-0.092 + q * 0.023, 0.062, 0), (0.017, 0.070, 0.038), mix("#d8b878" if k % 2 else "#3a3c40", "#6a5434", 0.12 * (q % 3)), n=0, turn=rot(0, 0, (4 - q) * 2.2))
        p.place(*alt)
    p.solid((0, 0.6, 0), (0.42, 1.2, 0.42))
    out.append(p)
    p = R("waeschestaender", worn=0.3, grime=0.05, ao=0.04)                           # aufgeklappter Wäscheständer mit Tüchern
    c = "#c2c6c8"
    for s in (-1, 1):
        for x in (-0.42, 0.42):
            p.tube("stahl", [(x, 0.01, s * 0.26), (x, 0.88, -s * 0.24)], 0.009, c, sides=6)
            p.lathe("gummi", [(0.012, 0), (0.012, 0.02)], "#33363a", seg=6, center=(x, 0, s * 0.26))
        p.tube("stahl", [(-0.42, 0.88, s * 0.24), (0.42, 0.88, s * 0.24)], 0.009, c, sides=6)
        p.tube("stahl", [(-0.42, 0.25, s * 0.122), (0.42, 0.25, s * 0.122)], 0.006, c, sides=5)
    for x in (-0.42, 0.42):
        p.tube("stahl", [(x, 0.90, -0.27), (x, 0.90, 0.27)], 0.008, c, sides=6)
    for k in range(9):
        p.tube("stahl", [(-0.42, 0.90, -0.24 + k * 0.06), (0.42, 0.90, -0.24 + k * 0.06)], 0.003, "#e4e6e6", sides=4)
    for k, (x, z, w_, l, col) in enumerate(((-0.20, 0.24, 0.30, 0.42, HB[1]), (0.17, 0.24, 0.26, 0.34, HB[4]), (0.05, 0.0, 0.46, 0.38, HB[2]), (-0.10, -0.24, 0.40, 0.44, HB[0]))):
        n = 11
        pos = []
        for y, dz in ((-l, 0.014), (-l * 0.5, 0.012), (-0.02, 0.008), (0.006, 0.0), (-0.02, -0.008), (-l * 0.45, -0.012), (-l * 0.85, -0.014)):
            for q in range(n):
                u = -0.5 + q / (n - 1)
                pos.append((x + u * w_, 0.90 + y, z + dz + 0.007 * math.sin(u * 16 + k) * min(1, -y / 0.2 if y < 0 else 0)))
        netz(p, "stoff_fein", pos, n, 7, col)
    p.solid((0, 0.45, 0), (0.86, 0.9, 0.56))
    out.append(p)
    p = R("grabbelkorb", worn=0.45, grime=0.08, ao=0.12)                             # Drahtkorb 0,9 x 0,6 x 0,72 m voller Kleinkram
    w, d, h = 0.9, 0.6, 0.72
    c = "#9da2a6"
    for y, r_ in ((0.10, 0.008), (0.36, 0.005), (0.54, 0.005), (h, 0.010)):
        q = [(-w / 2, y, -d / 2), (w / 2, y, -d / 2), (w / 2, y, d / 2), (-w / 2, y, d / 2)]
        for k in range(4):
            p.tube("stahl", [q[k], q[(k + 1) % 4]], r_, c, sides=5)
    for s in (-1, 1):
        for k in range(16):
            x = -w / 2 + k * w / 15
            p.tube("stahl", [(x, 0.10, s * d / 2), (x, h, s * d / 2)], 0.003, c, sides=4)
        for k in range(1, 10):
            z = -d / 2 + k * d / 10
            p.tube("stahl", [(s * w / 2, 0.10, z), (s * w / 2, h, z)], 0.003, c, sides=4)
        for z in (-1, 1):
            rolle(p, (s * (w / 2 - 0.006), 0, z * (d / 2 - 0.006)), 0.036, s + z)
    p.b("karton", 0, 0.36, 0, w - 0.005, 0.10, d - 0.005, "#a98458", n=0)
    r = seed("grabbel")
    for k in range(46):
        x, z = float(r.uniform(-0.38, 0.38)), float(r.uniform(-0.23, 0.23))
        y = 0.49 + 0.10 * (1 - (x / 0.45) ** 2) * (1 - (z / 0.3) ** 2) * float(r.uniform(0.4, 1.3))
        t = rot(float(r.uniform(0, 360)), float(r.uniform(-25, 25)), float(r.uniform(-25, 25)))
        i = k % 6
        if i in (0, 3):
            alt = lage(p, (x, y, z), t)
            p.pack_box(["haus6", "haus4", "haus3", "box09"][k % 4], (0, 0, 0), (0.12, 0.08, 0.09))
            p.place(*alt)
        elif i == 1:
            alt = lage(p, (x, y, z), t)
            becher(p, 0, -0.045, 0, HB[k % 8], 0.5)
            p.place(*alt)
        elif i == 2:
            p.box("stoff", (x, y, z), (0.10, 0.035, 0.07), ["#e0c040", "#6fa06a", "#d98a9a"][k % 3], bevel=0.007, turn=t)
        elif i == 4:
            p.lathe("plastik_alt", [(0, -0.05), (0.026, -0.05), (0.026, 0.05), (0, 0.05)], HB[(k * 3) % 8], at=(x, y, z), turn=t @ rot(0, 80), seg=10)
        else:
            p.lathe("strick", [(0, -0.05), (0.030, -0.048), (0.036, 0), (0.030, 0.048), (0, 0.05)], HB[(k * 5) % 8], at=(x, y, z), turn=t @ rot(0, 80), seg=9)
    p.solid((0, 0.36, 0), (w, h, d))
    out.append(p)
    p = R("kartonstapel", worn=0.4, grime=0.05, ao=0.10)
    for k, (c, x, y, z, b_, hh, t) in enumerate((("haus1", 0, 0, 0, 0.42, 0.32, 0.05), ("haus1", 0.02, 0.32, 0.0, 0.42, 0.32, -0.06), ("haus5", -0.01, 0.64, 0.01, 0.34, 0.26, 0.10), ("haus0", 0.44, 0, 0.02, 0.38, 0.29, -0.05), ("haus7", 0.45, 0.29, 0.0, 0.34, 0.26, 0.09))):
        alt = lage(p, (x, y, z), dreh(0, t, 0))
        p.pack_box(c, (0, hh / 2, 0), (b_, hh - 0.001, 0.32), side=c)
        p.place(*alt)
    p.solid((0.2, 0.35, 0), (0.86, 0.7, 0.34))
    out.append(p)
    p = R("riegelauslage", ground=False, ao=0.08, grime=0.0, worn=0.2)                # Thekenaufsteller mit Riegeln, zwei Stufen, 0,52 m
    for q in range(2):
        y, z = q * 0.045, 0.055 - q * 0.10
        p.b("karton", 0, 0, z, 0.52, y + 0.012, 0.098, "#b8503c", n=0)
        p.b("karton", 0, y, z + 0.047, 0.52, 0.045, 0.003, "#c25a44", n=0)
        for k in range(10):
            for v in range(2):
                p.pack_box(["care15", "care12"][(k // 5 + q) % 2] if v == 0 else "care15", (-0.232 + k * 0.0515, y + 0.068, z + 0.024 - v * 0.030), (0.047, 0.110, 0.016))
    out.append(p)
    p = wall("pfannenwand", worn=0.4, grime=0.05)                                    # Stange 1,5 m mit hängenden Pfannen, Sieb und Kelle; Ursprung Stange
    p.tube("eisen", [(-0.75, 0, 0.055), (0.75, 0, 0.055)], 0.009, "#2b2d30", sides=8)
    for s in (-0.6, 0.0, 0.6):
        p.box("eisen", (s, 0, 0.028), (0.026, 0.050, 0.056), "#2b2d30", bevel=0.004)
    for k, (x, r_, c) in enumerate(((-0.60, 0.115, "#26282b"), (-0.33, 0.135, "#26282b"), (-0.05, 0.10, "#7a2f26"), (0.20, 0.12, "#26282b"))):
        alt = lage(p, (x, -0.050 - 0.19 - r_, 0.030), rot(0, 90) @ rot(180))
        pfanne(p, r_, c, seg=20)
        p.place(*alt)
        p.tube("eisen", smooth([(x, 0.012, 0.055), (x, 0.010, 0.075), (x, -0.03, 0.078), (x, -0.06, 0.082)], 2), 0.0028, "#2b2d30", sides=4)
    for k, x in enumerate((0.40, 0.49, 0.58, 0.67)):
        p.tube("chrom", [(x, 0.004, 0.066), (x, -0.27, 0.070)], 0.0045, CHROM, sides=6, flat=0.6)
        if k % 2 == 0:
            p.lathe("eisen", [(0.040, 0.0), (0.030, -0.028), (0, -0.040)], "#8a8f93", seg=14, at=(x, -0.290, 0.0895), turn=rot(0, 60), crease=70)
        else:
            p.b("eisen", x, -0.36, 0.070, 0.070, 0.095, 0.003, "#8a8f93", n=0)
    out.append(p)
    p = R("lampenschirm_bunt", ground=False, worn=0.2, grime=0.03, ao=0.0)            # Hängelampe, färbbarer Schirm, Ursprung an der Decke
    p.lathe("messing", [(0, -0.026), (0.030, -0.024), (0.045, -0.004), (0.045, 0.0)], "#b8924c", seg=14)
    p.tube("stoff", [(0, -0.02, 0), (0, -0.52, 0)], 0.003, "#4a3a2c", sides=5)
    p.lathe("messing", [(0.018, -0.58), (0.020, -0.53), (0.008, -0.515), (0.0025, -0.513)], "#b8924c", seg=12)
    p.tint = True
    p.lathe("emaille", [(0.150, -0.70), (0.146, -0.685), (0.105, -0.62), (0.050, -0.575), (0.018, -0.565)], "#ffffff", seg=16, crease=70)
    p.tint = False
    p.lathe("emaille", [(0.148, -0.70), (0.143, -0.688), (0.102, -0.624), (0.048, -0.580)][::-1], "#efe9da", seg=16, crease=70)
    p.glow = 2.2
    p.lathe("licht", [(0, -0.695), (0.020, -0.690), (0.034, -0.665), (0.030, -0.640), (0.013, -0.605), (0.013, -0.585)], "#ffe2b0", seg=12, crease=80)
    p.glow = 0.0
    out.append(p)
    return out


ALL = [raeder, werkstatt, zubehoer, vorfuehrtisch, handys, geraete, huellen_kabel, reparatur, hausreihen, hausrat]

BUILD = [Angedockt(f) for f in ALL]                              # rückt lose Teile an, siehe shopretail_dock.py
