"""Fahrradladen, Elektro und Haushaltswaren (Auftrag 64): Räder mit Speichen, Kette und Zügen, Werkstatt, Handys und Geräte, Geschirr, Eimer, Besen."""
import math

import numpy as np
from shapely.geometry import box as rect
from shapely.ops import unary_union

import shopkit
from shopretail_base import OAK, WALNUT, smooth, wall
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
    laufrad(p, r, zh, r, 0.017 if art == "diamant" else 0.022, 18 if kind else 28, flanke="#a9825a" if art == "diamant" else ("#e4ddcb" if holl else None), seg=26 if kind else 32)
    laufrad(p, r, zv, r, 0.017 if art == "diamant" else 0.022, 18 if kind else 28, flanke="#a9825a" if art == "diamant" else ("#e4ddcb" if holl else None), seg=26 if kind else 32)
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
            p.tube("leder" if not kind else "gummi", [tuple(e + d_ * L * q / 4), tuple(e + d_ * L * (q + 0.88) / 4)], 0.0160 - 0.001 * (q % 2), gc, sides=8, cap=q == 0)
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
        q = vec(0, 2 * r - 0.022, z + (-0.035 if z > 0 else 0.055))
        for s in (-1, 1):
            p.tube("alu", smooth([tuple(q + vec(s * 0.006, 0.045, 0)), tuple(q + vec(s * 0.034, 0.030, 0)), tuple(q + vec(s * 0.030, -0.022, 0))], 2), 0.0055, "#9da2a6", sides=6, flat=0.7)
            p.box("gummi", tuple(q + vec(s * 0.020, -0.026, 0)), (0.012, 0.012, 0.050), "#26282a", bevel=0.003)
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
                    pos += [(w, r + (R_ + dr) * math.sin(t), z + (R_ + dr) * math.cos(t)) for t in np.linspace(math.pi - t0, math.pi - t1, 13)]
                p.tint = holl or True
                netz(p, "lack", pos, 13, 2, "#ffffff")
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
    p.lathe("chrom", [(0.022, 0), (0.022, 0.006), (0.015, 0.016), (0, 0.020)], CHROM, seg=12, center=tuple(kq + vec(-0.035, 0.012, 0.0)))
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
    p.lathe("plastik", [(0.032, 0.76), (0.034, 0.77), (0.034, 0.83), (0.026, 0.84)], "#1d1e20", seg=12)
    p.tube("lack", [(-0.05, 1.28, 0), (0.17, 1.28, 0)], 0.022, "#26384a", sides=10)
    for s in (-1, 1):
        p.box("lack", (0.215, 1.28 + s * 0.030, 0), (0.095, 0.022, 0.050), "#26384a", bevel=0.006)
        p.box("gummi", (0.220, 1.28 + s * 0.016, 0), (0.080, 0.010, 0.046), "#8a2a22", bevel=0.002)
    p.tube("stahl", [(0.17, 1.33, 0.0), (0.17, 1.36, 0.0), (0.17, 1.36, 0.10)], 0.007, CHROM, sides=6)
    p.lathe("plastik", [(0.0, 1.075), (0.115, 1.075), (0.125, 1.09), (0.118, 1.09), (0.110, 1.083), (0, 1.083)], "#33373b", seg=16, center=(-0.02, -0.12, 0.13))
    for k in range(5):
        p.tube("stahl", [(-0.08 + 0.028 * k, 0.972, 0.07 + 0.01 * (k % 2)), (-0.07 + 0.028 * k, 0.972, 0.17 + 0.02 * (k % 3))], 0.004, ["#c84a2a", STAHL][k % 2], sides=5)
    p.solid((0, 0.6, 0), (0.30, 1.2, 0.30))
    out.append(p)
    p = R("werkbank", worn=0.95, grime=0.22, ao=0.2, split=0.45)                   # 1,8 x 0,66 x 0,9 m, dicke Buchenplatte, Schubladenblock rechts
    w, d, h = 1.8, 0.66, 0.90
    for k in range(4):
        p.b("altholz", 0, h - 0.055, -d / 2 + (k + 0.5) * d / 4, w, 0.055, d / 4 - 0.002, mix("#b08a5c", "#7a5a38", 0.16 * (k * 3 % 4)), bevel=0.004)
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
    p.box("stahl", (0.565, 0.232, z + 0.006), (0.50, 0.012, 0.034), "#8a8e92", n=0)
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
    p.lathe("alu", [(0, -0.12), (0.060, -0.118), (0.070, -0.10), (0.070, 0.06), (0.055, 0.08), (0, 0.082)], "#6f7478", axis="x", seg=14, center=(-0.05, 0.42, 0))
    for k in range(6):
        p.box("alu", (0.095 + k * 0.012, 0.44, 0), (0.005, 0.17, 0.115), "#7d8286", n=0)
    p.b("eisen", 0.125, 0.35, 0, 0.085, 0.17, 0.085, "#3a3d40", bevel=0.006)
    for s in (-1, 1):
        p.lathe("gummi", [(0, -0.018), (0.060, -0.018), (0.080, -0.013), (0.080, 0.013), (0.060, 0.018), (0, 0.018)], GUMMI, axis="z", seg=16, center=(-0.20, 0.08, s * 0.145))
        p.b("eisen", 0.20, 0, s * 0.07, 0.03, 0.12, 0.03, "#2b2d30", bevel=0.004)
    p.tube("eisen", smooth([(0.24, 0.24, -0.08), (0.36, 0.42, -0.08), (0.37, 0.45, 0), (0.36, 0.42, 0.08), (0.24, 0.24, 0.08)], 3), 0.010, "#2b2d30", sides=8)
    for x in (0.03, 0.09):
        p.lathe("chrom", [(0.022, 0), (0.022, 0.016), (0, 0.016)], "#2a2d30", seg=12, axis="z", center=(x + 0.13, 0.33, 0.10))
        p.sheet("papier", disc(0.018, 12, (x + 0.13, 0.33)), 0.1168, "#f0ece0")
    seil(p, [(-0.10 + 0.15 * math.cos(a), 0.012 + 0.0012 * a, 0.30 + 0.11 * math.sin(a)) for a in np.linspace(0, 17, 40)] + [(0.10, 0.10, 0.20), (0.18, 0.30, 0.13)], 0.0065, "#d8a020", sides=5, n=1)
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
        p.box("stahl", (x, 0.011, z_), (0.004, 0.004, 0.016), STAHL, n=0, turn=rot(float(r.uniform(0, 180))))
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
    p.lathe("plastik", [(0.026, 1.70), (0.028, 1.73), (0.016, 1.75), (0, 1.752)], "#26282b", seg=12)
    n = 0
    for k, y in enumerate((0.52, 0.92, 1.32)):
        p.lathe("lack", [(0.030, y - 0.02), (0.030, y + 0.02), (0.017, y + 0.02)], "#26282b", seg=12)
        for q in range(4):
            a = math.pi / 2 * q + 0.785 * (k % 2)
            x, z = 0.20 * math.sin(a), 0.20 * math.cos(a)
            p.tube("lack", smooth([(0, y, 0), (x * 0.7, y, z * 0.7), (x, y + 0.03, z), (x, y + 0.095, z)], 2), 0.007, "#26282b", sides=6)
            p.lathe("plastik", [(0.0, y + 0.108), (0.045, y + 0.100), (0.060, y + 0.080)][::-1], "#3a3d40", seg=12, center=(x, 0, z))
            p.marks["helm%d" % n] = (x, y + 0.045, z)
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
    for k in range(9):
        x = -0.41 + k * 0.1025
        p.b("karton", x, 0, 0.10, 0.075, 0.035, 0.075, ["#c8402a", "#2a5a7a", "#e0b040"][k // 3], n=0)
        c, m = (("#c9cdd0", "chrom"), ("#c8a050", "messing"), ("#2a2d30", "lack"))[k // 3]
        p.lathe(m, [(0.029, 0.045), (0.031, 0.050), (0.027, 0.066), (0.015, 0.076), (0.004, 0.078), (0.004, 0.083), (0, 0.084)], c, seg=14, center=(x, 0, 0.10))
        p.lathe("plastik", [(0.021, 0.035), (0.021, 0.048)], "#1c1d1f", seg=10, center=(x, 0, 0.10))
        p.box("chrom", (x + 0.030, 0.046, 0.115), (0.020, 0.005, 0.010), CHROM, n=0)
        if k % 3 != 1:
            p.b("karton", x, 0, 0.02, 0.075, 0.075, 0.075, ["#c8402a", "#2a5a7a", "#e0b040"][k // 3], n=0)
    out.append(p)
    p = R("lichtreihe", ground=False, ao=0.05, grime=0.0, worn=0.3)                  # Scheinwerfer und Rücklichter, dahinter Schachteln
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
            p.tube("gummi", smooth([(x - 0.055, 0.09, 0.06), (x - 0.055, 0.25, 0.06), (x - 0.035, 0.305, 0.06), (x, 0.322, 0.06), (x + 0.035, 0.305, 0.06), (x + 0.055, 0.25, 0.06), (x + 0.055, 0.09, 0.06)], 2), 0.009, "#1f2022", sides=7)
            p.tube("lack", [(x - 0.088, 0.085, 0.06), (x + 0.088, 0.085, 0.06)], 0.017, c, sides=10)
            p.lathe("chrom", [(0.010, 0), (0.010, 0.003), (0, 0.003)], CHROM, axis="z", seg=10, center=(x, 0.085, 0.076))
        else:
            for q in range(18):
                t = -1.45 + 5.99 * q / 17
                a = (x + 0.070 * math.cos(t), 0.235 + 0.092 * math.sin(t), 0.055)
                b = (x + 0.070 * math.cos(t + 0.35), 0.235 + 0.092 * math.sin(t + 0.35), 0.055)
                p.tube("stoff" if k == 3 else "stahl", [a, b], 0.011 if q % 2 else 0.009, "#24303c" if k == 3 else "#7d8286", sides=5)
            p.box("lack", (x, 0.132, 0.060), (0.075, 0.040, 0.028), "#2a2c2f", bevel=0.006)
    out.append(p)
    return out


ALL = [raeder, werkstatt, zubehoer]
