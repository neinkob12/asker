"""Bauteile der neuen Fassaden (Auftrag 61, docs/haeuser.md): Fensterrahmungen, Verdachungen, Hauseingänge, Balkone, Konsolen, Gauben, Rohre.

Jedes Teil ist ein Netz mit einem Material (`fassade_teil`), Farbe je Ecke. COLOR.a sagt dem Shader, was es ist: 1 = Schmuckfarbe des Hauses
(kommt je Exemplar dazu), 0 = eigene Farbe, 0.5 = Glas. Ursprung an der Wand (z = 0, +z heraus). Teile mit `_m` sind die vereinfachte Stufe.

Fensterteile: Ursprung in der Mitte der Unterkante der Öffnung, gebaut für eine Öffnung von 1,2 x 1,9 m; das Spiel streckt sie auf das Maß.
"""
from __future__ import annotations

import math

import numpy as np

from glb import Material, Node
from meshkit import Soup, quad_facing

MAT = Material("fassade_teil", (1, 1, 1, 1), roughness=0.85)
HW, WH = 0.6, 1.9


def lin(r, g, b, a=0.0):
    c = np.array([r, g, b], np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return np.array([*c, a], np.float32)


def tint(f=1.0):
    return np.array([f, f, f, 1.0], np.float32)


SCHMUCK = tint()
SCHATTIG = tint(0.8)
EISEN = lin(34, 36, 38)
ZINK = lin(134, 140, 142)
BETON = lin(168, 166, 160)
GLAS = np.array([0.03, 0.04, 0.05, 0.5], np.float32)
WEISS = lin(222, 220, 212)
SCHIEFER = lin(62, 62, 68)
STUFE = lin(150, 146, 138)


def box(s, c, size, col, skip=("-z",), **kw):
    s.box(MAT, c, size, color=col, skip=skip, **kw)


def quad(s, a, b, c, d, want, col):
    quad_facing(s, MAT, a, b, c, d, want, col)


def path_sweep(s, pts, nrm, profile, col, caps=True):
    """Profil [(Abstand nach außen, Tiefe)] entlang einer Linie in der Wandebene; `nrm` = Richtung nach außen je Punkt (Gehrung drin)."""
    for i in range(len(pts) - 1):
        p, q, n, m = pts[i], pts[i + 1], nrm[i], nrm[i + 1]
        mid = np.array([n[0] + m[0], n[1] + m[1]])
        mid = mid / max(np.linalg.norm(mid), 1e-6)
        for (d0, z0), (d1, z1) in zip(profile, profile[1:]):
            want = (mid[0] * -(z1 - z0), mid[1] * -(z1 - z0), d1 - d0)
            quad(s, (p[0] + n[0] * d0, p[1] + n[1] * d0, z0), (q[0] + m[0] * d0, q[1] + m[1] * d0, z0),
                 (q[0] + m[0] * d1, q[1] + m[1] * d1, z1), (p[0] + n[0] * d1, p[1] + n[1] * d1, z1), want, col)
    if caps:
        for p, n, o in ((pts[0], nrm[0], pts[1]), (pts[-1], nrm[-1], pts[-2])):
            want = (p[0] - o[0], p[1] - o[1], 0)
            for (d0, z0), (d1, z1) in zip(profile, profile[1:]):
                if abs(d1 - d0) > 1e-5:
                    quad(s, (p[0] + n[0] * d0, p[1] + n[1] * d0, 0), (p[0] + n[0] * d1, p[1] + n[1] * d1, 0),
                         (p[0] + n[0] * d1, p[1] + n[1] * d1, z1), (p[0] + n[0] * d0, p[1] + n[1] * d0, z0), want, col)


def opening(hw, y0, y1, rise=0.0, n=8):
    """Linie links hoch, oben herum (gerade oder Bogen mit Stich `rise`), rechts hinunter; dazu die Richtungen nach außen."""
    if rise <= 0:
        return [(-hw, y0), (-hw, y1), (hw, y1), (hw, y0)], [(-1, 0), (-1, 1), (1, 1), (1, 0)]
    r = (hw * hw + rise * rise) / (2 * rise)
    cy = y1 - r
    a0 = math.asin(min(hw / r, 1.0))
    pts, nrm = [(-hw, y0)], [(-1, 0)]
    for k in range(n + 1):
        a = -a0 + 2 * a0 * k / n
        pts.append((r * math.sin(a), cy + r * math.cos(a)))
        nn = [math.sin(a), math.cos(a)]
        if k in (0, n) and rise < hw * 0.95:
            side = -1 if k == 0 else 1
            t = (side + nn[0], nn[1])
            f = 1 + side * nn[0]
            nn = [t[0] / f, t[1] / f]
        nrm.append(tuple(nn))
    pts.append((hw, y0))
    nrm.append((1, 0))
    return pts, nrm


def sill(s, hw, col=SCHMUCK, out=0.17, h=0.1, over=0.1, consoles=False):
    """Fensterbank: Oberseite fällt nach vorn, Tropfkante unten vorn."""
    x = hw + over
    top, low = 0.02, -h
    quad(s, (-x, top, 0), (x, top, 0), (x, top - 0.025, out), (-x, top - 0.025, out), (0, 1, 0.1), col)
    quad(s, (-x, top - 0.025, out), (x, top - 0.025, out), (x, low, out), (-x, low, out), (0, 0, 1), col)
    quad(s, (-x, low, out), (x, low, out), (x, low, out - 0.035), (-x, low, out - 0.035), (0, -1, 0), SCHATTIG if col is SCHMUCK else col)
    quad(s, (-x, low, out - 0.035), (x, low, out - 0.035), (x, low + 0.025, out - 0.035), (-x, low + 0.025, out - 0.035), (0, 0, -1), col)
    quad(s, (-x, low + 0.025, out - 0.035), (x, low + 0.025, out - 0.035), (x, low + 0.025, 0), (-x, low + 0.025, 0), (0, -1, 0), SCHATTIG if col is SCHMUCK else col)
    for sx in (-1, 1):
        quad(s, (sx * x, low, 0), (sx * x, low, out), (sx * x, top - 0.025, out), (sx * x, top, 0), (sx, 0, 0), col)
    if consoles:
        for sx in (-1, 1):
            console(s, sx * (hw + 0.02), low + 0.025, 0.1, 0.2, out - 0.06)


def console(s, x, top, w, h, d, col=SCHMUCK):
    """Kleine Konsole: oben tief, unten in die Wand laufend (zwei Knicke)."""
    prof = [(0.0, -h), (d * 0.35, -h * 0.82), (d * 0.5, -h * 0.4), (d, -h * 0.22), (d, 0.0)]
    for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
        quad(s, (x - w / 2, top + y0, z0), (x + w / 2, top + y0, z0), (x + w / 2, top + y1, z1), (x - w / 2, top + y1, z1), (0, -(z1 - z0), y1 - y0), col)
        for sx in (-1, 1):
            quad(s, (x + sx * w / 2, top + y0, 0), (x + sx * w / 2, top + y0, z0), (x + sx * w / 2, top + y1, z1), (x + sx * w / 2, top + y1, 0), (sx, 0, 0), col)


FRAME = [(0.0, 0.0), (0.0, 0.05), (0.07, 0.05), (0.07, 0.075), (0.15, 0.075), (0.15, 0.0)]


def cornice(s, x0, x1, y, col=SCHMUCK, out=0.2, h=0.2):
    """Gerade Verdachung: Hohlkehle in drei Schritten, oben leicht schräg."""
    prof = [(0.03, 0.0), (0.05, h * 0.35), (out * 0.55, h * 0.6), (out, h * 0.68), (out, h * 0.9), (0.0, h)]
    for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
        quad(s, (x0, y + y0, z0), (x1, y + y0, z0), (x1, y + y1, z1), (x0, y + y1, z1), (0, -(z1 - z0), y1 - y0), col)
        for x, sx in ((x0, -1), (x1, 1)):
            quad(s, (x, y + y0, 0), (x, y + y0, z0), (x, y + y1, z1), (x, y + y1, 0), (sx, 0, 0), col)


def keystone(s, y0, y1, w0, w1, d, col=SCHMUCK):
    a = [(-w0 / 2, y0), (w0 / 2, y0), (w1 / 2, y1), (-w1 / 2, y1)]
    quad(s, *[(x, y, d) for x, y in a], (0, 0, 1), col)
    for k, want in ((0, (0, -1, 0)), (1, (1, 0, 0)), (2, (0, 1, 0)), (3, (-1, 0, 0))):
        p, q = a[k], a[(k + 1) % 4]
        quad(s, (*p, 0), (*q, 0), (*q, d), (*p, d), want, col)


def parapet_panel(s, hw):
    """Brüstungsfeld unter der Bank."""
    pts = [(-hw + 0.06, -0.52), (-hw + 0.06, -0.2), (hw - 0.06, -0.2), (hw - 0.06, -0.52), (-hw + 0.06, -0.52)]
    nrm = [(-1, -1), (-1, 1), (1, 1), (1, -1), (-1, -1)]
    path_sweep(s, pts, nrm, [(-0.05, 0.0), (-0.05, 0.03), (0.0, 0.03), (0.0, 0.0)], SCHMUCK, caps=False)


def window_parts():
    out = {}
    p, n = opening(HW, 0, WH)

    def base(consoles=True, panel=False):
        s = Soup()
        path_sweep(s, p, n, FRAME, SCHMUCK)
        sill(s, HW + 0.1, consoles=consoles)
        if panel:
            parapet_panel(s, HW)
        return s

    def simple(top=None):
        """Mittlere Entfernung: Rahmen flach, Bank als Quader."""
        s = Soup()
        path_sweep(s, p, n, [(0.0, 0.07), (0.15, 0.07), (0.15, 0.0)], SCHMUCK, caps=False)
        box(s, (0, -0.04, 0.085), (2 * HW + 0.4, 0.12, 0.17), SCHMUCK)
        if top == "gerade":
            box(s, (0, WH + 0.35, 0.1), (2 * HW + 0.5, 0.13, 0.2), SCHMUCK)
        elif top:
            box(s, (0, WH + 0.31, 0.09), (2 * HW + 0.5, 0.09, 0.18), SCHMUCK)
            s.tri_list(MAT, [[(-HW - 0.25, WH + 0.36, 0.16), (HW + 0.25, WH + 0.36, 0.16), (0, WH + 0.66, 0.16)]], SCHMUCK)
        return s

    s = base()
    keystone(s, WH - 0.02, WH + 0.27, 0.14, 0.22, 0.12)
    out["f_gz_rahmen"], out["f_gz_rahmen_m"] = s, simple()

    s = base(panel=True)
    for sx in (-1, 1):
        console(s, sx * (HW + 0.13), WH + 0.24, 0.12, 0.3, 0.13)
    cornice(s, -HW - 0.26, HW + 0.26, WH + 0.24)
    out["f_gz_gerade"], out["f_gz_gerade_m"] = s, simple("gerade")

    # Dreiecksgiebel: Gebälk, zwei schräge Profile, vertieftes Feld
    s = base(panel=True)
    for sx in (-1, 1):
        console(s, sx * (HW + 0.13), WH + 0.24, 0.12, 0.3, 0.13)
    cornice(s, -HW - 0.26, HW + 0.26, WH + 0.24, h=0.13, out=0.17)
    x, y0, rise = HW + 0.26, WH + 0.37, 0.34
    ln = math.hypot(x, rise)
    path_sweep(s, [(-x, y0), (0, y0 + rise), (x, y0)], [(-rise / ln * 0 - 0.0, 1.0), (0, 1.0 / (x / ln)), (0.0, 1.0)],
               [(-0.02, 0.05), (-0.02, 0.17), (0.09, 0.2), (0.09, 0.0)], SCHMUCK)
    s.tri_list(MAT, [[(-x + 0.05, y0, 0.05), (x - 0.05, y0, 0.05), (0, y0 + rise - 0.02, 0.05)]], SCHATTIG)
    out["f_gz_dreieck"], out["f_gz_dreieck_m"] = s, simple("dreieck")

    # Segmentgiebel
    s = base(panel=True)
    for sx in (-1, 1):
        console(s, sx * (HW + 0.13), WH + 0.24, 0.12, 0.3, 0.13)
    cornice(s, -HW - 0.26, HW + 0.26, WH + 0.24, h=0.13, out=0.17)
    bp, bn = opening(HW + 0.24, y0, y0 + 0.3, 0.3)
    path_sweep(s, bp[1:-1], [(0.0, 1.0)] + bn[2:-2] + [(0.0, 1.0)], [(-0.02, 0.05), (-0.02, 0.17), (0.09, 0.2), (0.09, 0.0)], SCHMUCK)
    s.tri_list(MAT, [[(0, y0, 0.05), (*b, 0.05), (*a, 0.05)] for a, b in zip(bp[1:-2], bp[2:-1])], SCHATTIG)
    out["f_gz_bogen"], out["f_gz_bogen_m"] = s, simple("bogen")

    # Rahmen mit flachem Bogen
    s = Soup()
    ap, an = opening(HW, 0, WH, 0.16)
    path_sweep(s, ap, an, FRAME, SCHMUCK)
    keystone(s, WH - 0.03, WH + 0.3, 0.14, 0.24, 0.12)
    sill(s, HW + 0.1, consoles=True)
    out["f_bogen"] = s
    s = Soup()
    ap4, an4 = opening(HW, 0, WH, 0.16, n=4)
    path_sweep(s, ap4, an4, [(0.0, 0.07), (0.15, 0.07), (0.15, 0.0)], SCHMUCK, caps=False)
    box(s, (0, -0.04, 0.085), (2 * HW + 0.4, 0.12, 0.17), SCHMUCK)
    out["f_bogen_m"] = s

    # Backstein: Bogen aus stehenden Steinen mit Schlussstein und Kämpfern, bzw. gerader Sturz
    s = Soup()
    ap, an = opening(HW, WH - 0.3, WH, 0.16, n=8)
    path_sweep(s, ap[1:-1], an[1:-1], [(0.0, 0.0), (0.0, 0.035), (0.26, 0.035), (0.26, 0.0)], tint(0.86))
    keystone(s, WH - 0.02, WH + 0.32, 0.16, 0.26, 0.08)
    for sx in (-1, 1):
        box(s, (sx * (HW + 0.13), WH - 0.2, 0.03), (0.26, 0.16, 0.06), SCHMUCK)
    sill(s, HW + 0.04, out=0.13)
    out["f_bs_bogen"] = s
    s = Soup()
    path_sweep(s, ap4[1:-1], an4[1:-1], [(0.0, 0.035), (0.26, 0.035), (0.26, 0.0)], tint(0.86), caps=False)
    box(s, (0, -0.04, 0.065), (2 * HW + 0.28, 0.12, 0.13), SCHMUCK)
    out["f_bs_bogen_m"] = s
    s = Soup()
    box(s, (0, WH + 0.12, 0.03), (2 * HW + 0.4, 0.24, 0.06), SCHMUCK)
    sill(s, HW + 0.04, out=0.13)
    out["f_bs_gerade"] = s
    s = Soup()
    box(s, (0, WH + 0.12, 0.03), (2 * HW + 0.4, 0.24, 0.06), SCHMUCK)
    box(s, (0, -0.04, 0.065), (2 * HW + 0.28, 0.12, 0.13), SCHMUCK)
    out["f_bs_gerade_m"] = s

    # Naturstein: Gewände aus wechselnd langen Blöcken
    s = Soup()
    n_b = 5
    for k in range(n_b):
        w = 0.3 if k % 2 else 0.2
        for sx in (-1, 1):
            box(s, (sx * (HW + w / 2), WH * (k + 0.5) / n_b, 0.035), (w, WH / n_b - 0.02, 0.07), SCHMUCK)
    for k in range(3):
        box(s, ((k - 1) * (2 * HW + 0.44) / 3, WH + 0.16, 0.045 if k != 1 else 0.07), ((2 * HW + 0.44) / 3 - 0.02, 0.32, 0.09 if k != 1 else 0.14), SCHMUCK)
    sill(s, HW + 0.1, h=0.13)
    out["f_ns"] = s
    s = Soup()
    path_sweep(s, p, n, [(0.0, 0.07), (0.22, 0.07), (0.22, 0.0)], SCHMUCK, caps=False)
    box(s, (0, -0.05, 0.085), (2 * HW + 0.4, 0.13, 0.17), SCHMUCK)
    out["f_ns_m"] = s

    # schlichter Altbau: glatter Putzrahmen
    s = Soup()
    path_sweep(s, p, n, [(0.0, 0.0), (0.0, 0.035), (0.13, 0.035), (0.13, 0.0)], SCHMUCK)
    sill(s, HW + 0.08, out=0.14)
    out["f_einfach"] = s
    s = Soup()
    path_sweep(s, p, n, [(0.0, 0.035), (0.13, 0.035), (0.13, 0.0)], SCHMUCK, caps=False)
    box(s, (0, -0.04, 0.07), (2 * HW + 0.36, 0.11, 0.14), SCHMUCK)
    out["f_einfach_m"] = s

    # Nachkrieg: dünne Bank aus Blech oder Kunststein
    s = Soup()
    sill(s, HW, out=0.12, h=0.045, over=0.05)
    out["f_bank"] = s
    s = Soup()
    box(s, (0, -0.01, 0.06), (2 * HW + 0.1, 0.05, 0.12), SCHMUCK)
    out["f_bank_m"] = s
    return out


def flowers(s, w, y, z):
    """Blumenkasten mit Büscheln."""
    box(s, (0, y + 0.08, z), (w, 0.16, 0.17), lin(106, 62, 44), skip=())
    cols = [lin(170, 52, 58), lin(196, 104, 130), lin(214, 196, 120), lin(212, 208, 204)]
    # Laub als flacher, unregelmäßiger Buschstreifen, darauf kleine Blüten
    n = max(4, int(w / 0.2))
    line = [(-w / 2 + w * k / n, 0.24 + 0.05 * ((k * 5) % 3), 0.1 + 0.02 * ((k * 7) % 3)) for k in range(n + 1)]
    green = [lin(58, 88, 48), lin(74, 102, 56)]
    for k, ((x0, h0, d0), (x1, h1, d1)) in enumerate(zip(line, line[1:])):
        c = green[k % 2]
        quad(s, (x0, y + 0.1, z + d0), (x1, y + 0.1, z + d1), (x1, y + h1, z + 0.03), (x0, y + h0, z + 0.03), (0, 0.4, 1), c)
        quad(s, (x0, y + h0, z + 0.03), (x1, y + h1, z + 0.03), (x1, y + 0.14, z - 0.08), (x0, y + 0.14, z - 0.08), (0, 1, -0.6), c)
        m = (x0 + x1) / 2
        for j in range(2):
            bx, by, bz = m + (0.05 if j else -0.05), y + (h0 + h1) / 2 * (0.75 if j else 0.98), z + (0.075 if j else 0.045)
            box(s, (bx, by, bz), (0.05, 0.05, 0.045), cols[(k + int(w * 10)) % 4], skip=("-z", "-y"))


def door_parts():
    """Hauseingänge: Öffnung 1,2 m breit; die Tür selbst liegt in der Nische und kommt aus dem Wand-Shader. Rahmung höchstens 16 cm breit
    (Klingel und Hausnummer sitzen bei 0,88 m)."""
    out = {}
    hw = 0.6

    def step(s):
        box(s, (0, 0.095, 0.16), (1.5, 0.19, 0.32), STUFE)
        box(s, (0, 0.07, 0.42), (1.7, 0.14, 0.24), STUFE)

    def mail(s, x):
        """Briefkästen neben der Tür."""
        for i in range(2):
            for j in range(3):
                box(s, (x + i * 0.2, 1.02 - j * 0.14, 0.045), (0.18, 0.12, 0.09), lin(150, 152, 154) if (i + j) % 3 else lin(196, 196, 192))
                box(s, (x + i * 0.2, 1.05 - j * 0.14, 0.092), (0.13, 0.014, 0.006), EISEN)

    for name, h in (("t_gz", 3.05), ("t_ab", 2.7), ("t_bs", 2.8)):
        s = Soup()
        step(s)
        p, n = opening(hw, 0.14, h, 0.22 if name == "t_bs" else 0.0)
        if name == "t_gz":
            for sx in (-1, 1):
                x = sx * (hw + 0.085)
                box(s, (x, 0.42, 0.075), (0.19, 0.56, 0.15), SCHMUCK)
                box(s, (x, 1.6, 0.055), (0.15, 1.8, 0.11), SCHMUCK)
                box(s, (x, 2.55, 0.075), (0.19, 0.12, 0.15), SCHMUCK)
                console(s, x, h + 0.02, 0.14, 0.4, 0.2)
            box(s, (0, h + 0.08, 0.05), (2 * hw + 0.34, 0.16, 0.1), SCHMUCK)
            cornice(s, -hw - 0.28, hw + 0.28, h + 0.02, out=0.3, h=0.24)
            keystone(s, h - 0.18, h + 0.12, 0.2, 0.28, 0.16)
        else:
            path_sweep(s, p, n, [(0.0, 0.0), (0.0, 0.05), (0.15, 0.05), (0.15, 0.0)], SCHMUCK)
            if name == "t_ab":
                cornice(s, -hw - 0.24, hw + 0.24, h + 0.15, out=0.18, h=0.14)
            else:
                keystone(s, h - 0.03, h + 0.32, 0.18, 0.28, 0.11)
        out[name] = s
    # Nachkrieg: Vordach aus Beton mit Blechkante, seitlich eine Glasbausteinwand, Lampe
    s = Soup()
    step(s)
    p, n = opening(hw, 0.14, 2.42)
    path_sweep(s, p, n, [(0.0, 0.0), (0.0, 0.04), (0.1, 0.04), (0.1, 0.0)], lin(150, 150, 148))
    box(s, (0, 2.74, 0.45), (2.1, 0.12, 0.9), BETON)
    box(s, (0, 2.78, 0.905), (2.12, 0.16, 0.02), ZINK, skip=())
    box(s, (0, 2.65, 0.3), (0.26, 0.06, 0.26), lin(246, 236, 206), skip=())
    out["t_nk"] = s
    for k in ("t_gz", "t_ab", "t_bs", "t_nk"):
        m = Soup()
        h = {"t_gz": 3.05, "t_ab": 2.7, "t_bs": 2.8, "t_nk": 2.42}[k]
        box(m, (0, 0.095, 0.27), (1.6, 0.19, 0.54), STUFE)
        p, n = opening(hw, 0.14, h)
        path_sweep(m, p, n, [(0.0, 0.07), (0.15, 0.07), (0.15, 0.0)], SCHMUCK, caps=False)
        if k == "t_nk":
            box(m, (0, 2.76, 0.46), (2.1, 0.16, 0.92), BETON)
        elif k == "t_gz":
            box(m, (0, h + 0.17, 0.14), (2 * hw + 0.5, 0.16, 0.28), SCHMUCK)
        out[k + "_m"] = m
    s = Soup()
    mail(s, 0.0)
    out["briefkasten"] = s
    return out


def rail(s, w, d, y0, y1, bars=True, col=EISEN, gap=0.12):
    """Eisengeländer auf drei Seiten: Handlauf, Untergurt, Stäbe."""
    for y, t in ((y1, 0.05), (y0 + 0.08, 0.03), (y1 - 0.14, 0.025)):
        box(s, (0, y, d - 0.03), (w, t, 0.04), col, skip=())
        for sx in (-1, 1):
            box(s, (sx * (w / 2 - 0.02), y, d / 2), (0.04, t, d - 0.06), col, skip=("-z", "+z"))
    if bars:
        n = int(w / gap)
        for k in range(n + 1):
            x = -w / 2 + 0.02 + (w - 0.04) * k / n
            thick = 0.035 if k in (0, n) else 0.016
            box(s, (x, (y0 + y1) / 2, d - 0.03), (thick, y1 - y0, thick), col, skip=("+y", "-y"))
        m = max(int(d / gap), 1)
        for k in range(1, m):
            for sx in (-1, 1):
                box(s, (sx * (w / 2 - 0.02), (y0 + y1) / 2, d * k / m), (0.016, y1 - y0, 0.016), col, skip=("+y", "-y"))


def balcony_parts():
    """Balkone 1,9 m breit; Ursprung auf dem Geschossboden."""
    out = {}
    w, d = 1.9, 1.05

    def slab(s, col, prof=True, th=0.16):
        box(s, (0, -th / 2 + 0.02, d / 2), (w + 0.06, th, d + 0.04), col)
        if prof:
            box(s, (0, -th - 0.02, d / 2 - 0.04), (w - 0.06, 0.07, d - 0.06), SCHATTIG if col is SCHMUCK else col)

    # Konsole einzeln: Über einem Laden wird sie flacher, damit sie nicht in das Schild reicht. Ursprung an ihrer Oberkante.
    s = Soup()
    console(s, 0.0, 0.0, 0.18, 0.62, d - 0.25)
    out["b_konsole"] = s
    s = Soup()
    slab(s, SCHMUCK)
    rail(s, w, d, 0.02, 1.0)
    # Zierbogen im Gitter
    for k in range(5):
        x = -w / 2 + w * (k + 0.5) / 5
        s.tube(MAT, (x - 0.13, 0.3, d - 0.03), (x, 0.52, d - 0.03), 0.012, sides=3, color=EISEN)
        s.tube(MAT, (x, 0.52, d - 0.03), (x + 0.13, 0.3, d - 0.03), 0.012, sides=3, color=EISEN)
    out["b_eisen"] = s
    s = Soup()
    slab(s, SCHMUCK, prof=False)
    rail(s, w, d, 0.02, 1.0, gap=0.3)
    out["b_eisen_m"] = s

    s = Soup()
    slab(s, SCHMUCK)
    m = Soup()
    slab(m, SCHMUCK, prof=False)
    for q in (s, m):
        for sx in (-1, 1):
            box(q, (sx * (w / 2 - 0.1), 0.5, d - 0.1), (0.2, 1.0, 0.2), SCHMUCK, skip=("-y",))
            box(q, (sx * (w / 2 - 0.1), 0.92, d / 2 - 0.05), (0.16, 0.12, d - 0.2), SCHMUCK)
        box(q, (0, 0.92, d - 0.1), (w - 0.3, 0.12, 0.18), SCHMUCK, skip=())
        box(q, (0, 0.08, d - 0.1), (w - 0.3, 0.12, 0.18), SCHMUCK, skip=("-y",))
    n = 8
    for k in range(n):       # Baluster
        x = -w / 2 + 0.3 + (w - 0.6) * k / (n - 1)
        for y0, y1, r0, r1 in ((0.14, 0.34, 0.04, 0.065), (0.34, 0.62, 0.065, 0.03), (0.62, 0.86, 0.03, 0.045)):
            ring = [(1, 0), (0, 1), (-1, 0), (0, -1)]
            for i in range(4):
                (a, b), (c, e) = ring[i], ring[(i + 1) % 4]
                quad(s, (x + a * r0, y0, d - 0.1 + b * r0), (x + c * r0, y0, d - 0.1 + e * r0), (x + c * r1, y1, d - 0.1 + e * r1),
                     (x + a * r1, y1, d - 0.1 + b * r1), (a + c, 0, b + e), SCHMUCK)
        box(m, (x, 0.5, d - 0.1), (0.09, 0.76, 0.09), SCHMUCK, skip=("+y", "-y", "-z"))
    for k in range(3):
        for sx in (-1, 1):
            box(s, (sx * (w / 2 - 0.1), 0.5, 0.2 + 0.22 * k), (0.08, 0.76, 0.08), SCHMUCK, skip=("+y", "-y"))
    out["b_stein"], out["b_stein_m"] = s, m

    s = Soup()
    slab(s, BETON, prof=False, th=0.17)
    box(s, (0, 0.52, d - 0.03), (w, 0.82, 0.05), SCHMUCK, skip=())            # Brüstungsplatte
    for sx in (-1, 1):
        box(s, (sx * (w / 2 - 0.025), 0.52, d / 2), (0.05, 0.82, d - 0.1), SCHMUCK, skip=("-z", "+z"))
        for z in (0.12, d - 0.06):
            box(s, (sx * (w / 2 - 0.05), 0.52, z), (0.04, 1.0, 0.04), ZINK, skip=("-y",))
    box(s, (0, 1.04, d - 0.03), (w + 0.04, 0.05, 0.09), ZINK, skip=())
    for sx in (-1, 1):
        box(s, (sx * (w / 2 - 0.02), 1.04, d / 2), (0.09, 0.05, d - 0.06), ZINK, skip=("-z",))
    out["b_beton"] = s
    s = Soup()
    slab(s, BETON, prof=False, th=0.17)
    box(s, (0, 0.56, d - 0.03), (w, 1.0, 0.05), SCHMUCK, skip=())
    for sx in (-1, 1):
        box(s, (sx * (w / 2 - 0.025), 0.56, d / 2), (0.05, 1.0, d - 0.1), SCHMUCK, skip=("-z", "+z"))
    out["b_beton_m"] = s

    # Geländer einer Loggia: sitzt in der Öffnung, bündig mit der Wand
    s = Soup()
    box(s, (0, 0.5, -0.02), (w, 0.8, 0.04), SCHMUCK, skip=())
    box(s, (0, 1.0, -0.01), (w, 0.05, 0.08), ZINK, skip=())
    box(s, (0, -0.04, 0.03), (w + 0.1, 0.14, 0.06), BETON)
    out["loggia"] = s
    # Blumenkasten am Fenster
    s = Soup()
    flowers(s, 1.0, 0.0, 0.12)
    for sx in (-1, 1):
        box(s, (sx * 0.4, 0.05, 0.1), (0.02, 0.03, 0.22), EISEN)
    out["blumen"] = s
    s = Soup()
    flowers(s, 1.6, 0.9, d + 0.06)
    out["blumen_balkon"] = s
    # Gitter vor Fenstern im Erdgeschoss
    s = Soup()
    for k in range(7):
        box(s, (-HW + 2 * HW * k / 6, WH * 0.33, 0.06), (0.018, WH * 0.66, 0.018), EISEN, skip=("-y",))
    for y in (0.08, WH * 0.6):
        box(s, (0, y, 0.06), (2 * HW + 0.06, 0.03, 0.025), EISEN, skip=())
    out["gitter"] = s
    # Balkongeländer vor bodentiefem Fenster (französischer Balkon)
    s = Soup()
    rail(s, 1.36, 0.16, 0.02, 0.95)
    out["franz"] = s
    return out


def roof_parts():
    out = {}

    def front(s, hw, y0, y1, col):
        fw, a, b = hw * 0.62, y0 + 0.3, y1 - 0.14
        for p, q, r, t in (((-hw, y0), (-fw, y0), (-fw, y1), (-hw, y1)), ((fw, y0), (hw, y0), (hw, y1), (fw, y1)),
                           ((-fw, y0), (fw, y0), (fw, a), (-fw, a)), ((-fw, b), (fw, b), (fw, y1), (-fw, y1))):
            quad(s, (*p, 0), (*q, 0), (*r, 0), (*t, 0), (0, 0, 1), col)
        quad(s, (-fw, a, -0.12), (fw, a, -0.12), (fw, b, -0.12), (-fw, b, -0.12), (0, 0, 1), GLAS)
        for x0, x1, y, yy in ((-fw, -fw, a, b), (fw, fw, a, b)):
            quad(s, (x0, y, 0), (x1, y, -0.12), (x1, yy, -0.12), (x0, yy, 0), (-x0, 0, 0), col)
        quad(s, (-fw, b, 0), (fw, b, 0), (fw, b, -0.12), (-fw, b, -0.12), (0, -1, 0), col)
        quad(s, (-fw, a, 0), (fw, a, 0), (fw, a, -0.12), (-fw, a, -0.12), (0, 1, 0), col)
        for sx in (-1, 0, 1):
            box(s, (sx * (fw - 0.03), (a + b) / 2, -0.1), (0.055, b - a, 0.04), WEISS)
        for y in (a + 0.03, b - 0.03):
            box(s, (0, y, -0.1), (2 * fw, 0.055, 0.04), WEISS)
        box(s, (0, a - 0.03, 0.05), (2 * fw + 0.16, 0.06, 0.1), ZINK)

    def cheeks(s, hw, y1f, y1b, dp, col=SCHIEFER):
        for sx in (-1, 1):
            quad(s, (sx * hw, 0, 0), (sx * hw, 0, -dp), (sx * hw, y1b, -dp), (sx * hw, y1f, 0), (sx, 0, 0), col)

    # Gaube mit Giebel
    s = Soup()
    hw, hh, dp, ov = 0.72, 1.5, 2.2, 0.16
    front(s, hw, 0.0, hh, SCHMUCK)
    cheeks(s, hw, hh, hh, dp)
    r = hh + 0.55
    s.tri_list(MAT, [[(-hw, hh, 0), (hw, hh, 0), (0, r, 0)]], SCHMUCK)
    for sx in (-1, 1):
        quad(s, (sx * (hw + ov), hh - 0.12, ov), (0, r, ov), (0, r, -dp), (sx * (hw + ov), hh - 0.12, -dp), (sx, 1, 0), SCHIEFER)
        quad(s, (sx * (hw + ov), hh - 0.12, ov), (0, r, ov), (0, r - 0.1, ov), (sx * (hw + ov), hh - 0.22, ov), (0, 0, 1), WEISS)
        quad(s, (sx * (hw + ov), hh - 0.12, ov), (0, r, ov), (0, r - 0.1, 0), (sx * (hw + ov), hh - 0.22, 0), (-sx * 0.2, -1, 0), WEISS)
    out["g_giebel"] = s
    # Gaube mit rundem Dach
    s = Soup()
    front(s, hw, 0.0, hh, SCHMUCK)
    cheeks(s, hw, hh, hh, dp)
    pts, _ = opening(hw + 0.12, hh, hh + 0.42, 0.42, n=6)
    pts = pts[1:-1]
    for a, b in zip(pts, pts[1:]):
        quad(s, (*a, 0.14), (*b, 0.14), (*b, -dp), (*a, -dp), (a[0] + b[0], 1.2, 0), ZINK)
        quad(s, (*a, 0.14), (*b, 0.14), (b[0] * 0.9, b[1] - 0.09, 0.14), (a[0] * 0.9, a[1] - 0.09, 0.14), (0, 0, 1), SCHMUCK)
        s.tri_list(MAT, [[(0, hh, 0.02), (b[0] * 0.94, b[1] - 0.04, 0.02), (a[0] * 0.94, a[1] - 0.04, 0.02)]], SCHMUCK)
    out["g_rund"] = s
    # Schleppgaube
    s = Soup()
    hw2 = 1.05
    front(s, hw2, 0.0, 1.3, SCHIEFER)
    cheeks(s, hw2, 1.3, 1.62, dp)
    quad(s, (-hw2 - 0.14, 1.27, 0.2), (hw2 + 0.14, 1.27, 0.2), (hw2 + 0.14, 1.66, -dp), (-hw2 - 0.14, 1.66, -dp), (0, 1, 0), SCHIEFER)
    box(s, (0, 1.25, 0.2), (2 * hw2 + 0.28, 0.1, 0.04), WEISS, skip=())
    out["g_schlepp"] = s
    # Dachfenster und Solarmodule in vier Neigungen (Exemplare lassen sich nur um die Hochachse drehen): Ursprung auf der Dachfläche, +z talwärts
    def slab(s, tilt, w, l, h, col, cols, rows, gap, lift=0.0):
        c, q = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

        def at(x, y, z):
            return (x, lift + y * c - z * q, y * q + z * c)
        up, x, z = (0, c, q), w / 2, l / 2
        quad(s, at(-x, h, -z), at(x, h, -z), at(x, h, z), at(-x, h, z), up, col)
        for a, b, want in (((-x, -z), (x, -z), (0, q, -c)), ((-x, z), (x, z), (0, -q, c)), ((-x, -z), (-x, z), (-1, 0, 0)), ((x, -z), (x, z), (1, 0, 0))):
            quad(s, at(a[0], -0.12, a[1]), at(b[0], -0.12, b[1]), at(b[0], h, b[1]), at(a[0], h, a[1]), want, col)
        pw, pl = (w - gap) / cols, (l - gap) / rows
        for i in range(cols):
            for k in range(rows):
                a, b = -x + gap + i * pw, -z + gap + k * pl
                quad(s, at(a, h + 0.008, b), at(a + pw - gap, h + 0.008, b), at(a + pw - gap, h + 0.008, b + pl - gap), at(a, h + 0.008, b + pl - gap), up, GLAS if cols == 1 else lin(24, 34, 58))

    for tilt in (25, 35, 45, 55):
        s = Soup()
        slab(s, tilt, 0.86, 1.25, 0.1, lin(92, 94, 98), 1, 1, 0.08)
        out[f"dachfenster{tilt}"] = s
        s = Soup()
        slab(s, tilt, 1.04, 1.7, 0.1, lin(120, 124, 130), 2, 3, 0.03)
        out[f"solar{tilt}"] = s
    s = Soup()        # Modul auf dem Flachdach, flach aufgeständert
    slab(s, 14, 1.04, 1.7, 0.05, lin(120, 124, 130), 2, 3, 0.03, 0.34)
    for sx in (-1, 1):
        box(s, (sx * 0.4, 0.14, -0.6), (0.05, 0.6, 0.05), ZINK, skip=("-y",))
        box(s, (sx * 0.4, 0.02, 0.6), (0.05, 0.3, 0.05), ZINK, skip=("-y",))
    out["solar"] = s
    s = Soup()        # Lichtkuppel: Kranz und flache Haube
    box(s, (0, 0.12, 0), (1.2, 0.36, 1.2), lin(150, 152, 152), skip=("-y",))
    a, b = 0.54, 0.34
    for k in range(4):
        w, v = math.cos(math.pi / 2 * k), math.sin(math.pi / 2 * k)

        def spin(x, y, z, w=w, v=v):
            return (x * w + z * v, y, z * w - x * v)
        quad(s, spin(-a, 0.3, a), spin(a, 0.3, a), spin(b, 0.46, b), spin(-b, 0.46, b), (v, 0.8, w), lin(206, 212, 214))
    quad(s, (-b, 0.46, -b), (b, 0.46, -b), (b, 0.46, b), (-b, 0.46, b), (0, 1, 0), lin(222, 226, 226))
    out["lichtkuppel"] = s
    s = Soup()        # Dachausstieg oder Lüftungskasten mit Lamellen
    box(s, (0, 0.5, 0), (1.5, 1.1, 1.1), lin(158, 160, 158), skip=("-y",))
    box(s, (0, 1.09, 0), (1.64, 0.08, 1.24), lin(112, 114, 116), skip=())
    for k in range(5):
        box(s, (0, 0.3 + 0.14 * k, 0.56), (1.1, 0.05, 0.03), lin(88, 90, 92))
    out["dachluke"] = s
    s = Soup()        # Entlüftung mit Hut
    s.tube(MAT, (0, -0.1, 0), (0, 0.55, 0), 0.07, sides=6, color=ZINK)
    s.tube(MAT, (0, 0.55, 0), (0, 0.62, 0), 0.14, sides=6, color=lin(96, 98, 100))
    out["dachrohr"] = s
    # Schornsteine
    for name, w, d, h, pots in (("kamin_a", 0.9, 0.55, 1.5, 2), ("kamin_b", 1.5, 0.55, 1.25, 3)):
        s = Soup()
        c = lin(122, 86, 74) if name == "kamin_a" else lin(128, 122, 114)          # Ziegel verwittert oder verputzt
        box(s, (0, h / 2 - 0.8, 0), (w, h + 1.6, d), c, skip=("-y",))
        box(s, (0, h + 0.05, 0), (w + 0.14, 0.12, d + 0.14), BETON, skip=())
        for k in range(pots):
            x = -w / 2 + w * (k + 0.5) / pots
            box(s, (x, h + 0.27, 0), (0.24, 0.32, 0.24), lin(132, 96, 80), skip=("-y",))
            box(s, (x, h + 0.44, 0), (0.16, 0.02, 0.16), lin(20, 18, 18), skip=("-y",))
        out[name] = s
    s = Soup()        # Antenne
    s.tube(MAT, (0, -0.4, 0), (0, 2.2, 0), 0.022, sides=4, color=ZINK)
    for y, w in ((2.1, 0.5), (1.9, 0.7), (1.6, 0.9)):
        box(s, (0, y, 0), (w, 0.02, 0.02), ZINK, skip=())
    out["antenne"] = s
    return out


def detail_parts():
    out = {}
    # Fries unter der Traufe, 1,5 m lang: zwei Konsolen, dazwischen Zahnschnitt
    s = Soup()
    for x in (-0.375, 0.375):
        console(s, x, 0.0, 0.2, 0.46, 0.36)
    for k in range(6):
        x = -0.625 + 0.25 * k
        box(s, (x, -0.05, 0.05), (0.12, 0.1, 0.1), SCHMUCK, skip=("-z", "+y"))
    out["fries"] = s
    s = Soup()
    for x in (-0.375, 0.375):
        box(s, (x, -0.17, 0.12), (0.2, 0.34, 0.24), SCHMUCK, skip=("-z", "+y"))
    out["fries_m"] = s
    # Eckquader, 3 m hoch: abwechselnd lang und kurz; rechte Kante bei x = 0
    s = Soup()
    n = 6
    for k in range(n):
        w = 0.62 if k % 2 else 0.4
        box(s, (-w / 2, 3.0 * (k + 0.5) / n, 0.03), (w, 3.0 / n - 0.035, 0.06), SCHMUCK)
    out["quader"] = s
    s = Soup()                                           # gespiegelt (negative Streckung drehte die Dreiecke um)
    for k in range(n):
        w = 0.62 if k % 2 else 0.4
        box(s, (w / 2, 3.0 * (k + 0.5) / n, 0.03), (w, 3.0 / n - 0.035, 0.06), SCHMUCK)
    out["quader_l"] = s
    # Fallrohr: 1 m Rohr (gestreckt), Kopf mit Bogen zur Rinne, Fuß, Schelle
    r = 0.05
    s = Soup()
    ring = [(math.cos(math.pi * k / 3), math.sin(math.pi * k / 3)) for k in range(6)]
    for k in range(6):
        (a, b), (c, e) = ring[k], ring[(k + 1) % 6]
        quad(s, (a * r, 0, 0.1 + b * r), (c * r, 0, 0.1 + e * r), (c * r, 1, 0.1 + e * r), (a * r, 1, 0.1 + b * r), (a + c, 0, b + e), SCHMUCK)
    out["rohr"] = s
    s = Soup()
    s.tube(MAT, (0, 0.0, 0.1), (0, 0.42, 0.36), r, sides=6, color=SCHMUCK)
    s.tube(MAT, (0, 0.4, 0.36), (0, 0.62, 0.36), r, sides=6, color=SCHMUCK)
    out["rohr_kopf"] = s
    s = Soup()
    box(s, (0, 0.55, 0.1), (0.15, 1.1, 0.15), lin(70, 72, 74), skip=("-y",))          # Standrohr aus Guss
    out["rohr_fuss"] = s
    s = Soup()
    box(s, (0, 0, 0.09), (0.14, 0.04, 0.15), lin(84, 88, 90), skip=())
    out["schelle"] = s
    # Satellitenschüssel
    s = Soup()
    s.tube(MAT, (0, 0, 0), (0, 0.06, 0.25), 0.018, sides=4, color=ZINK)
    c = np.array([0, 0.1, 0.3])
    nrm = np.array([0.35, 0.45, 0.82])
    nrm /= np.linalg.norm(nrm)
    u = np.cross((0, 1, 0), nrm)
    u /= np.linalg.norm(u)
    v = np.cross(nrm, u)
    rim = [c + 0.36 * (math.cos(math.pi * k / 5) * u + math.sin(math.pi * k / 5) * v) + 0.07 * nrm for k in range(10)]
    for k in range(10):
        a, b = rim[k], rim[(k + 1) % 10]
        s.tri_list(MAT, [[c, a, b]], lin(206, 206, 202))
        s.tri_list(MAT, [[c, b, a]], lin(170, 170, 168))
    s.tube(MAT, c - 0.3 * v, c + 0.4 * nrm, 0.012, sides=3, color=ZINK)
    box(s, tuple(c + 0.42 * nrm), (0.07, 0.07, 0.09), lin(80, 80, 84), skip=())
    out["sat"] = s
    # Klimagerät
    s = Soup()
    box(s, (0, 0.3, 0.2), (0.82, 0.56, 0.32), lin(214, 214, 208))
    box(s, (-0.14, 0.3, 0.365), (0.44, 0.44, 0.012), lin(70, 74, 78))
    for y in (0.16, 0.3, 0.44):
        box(s, (-0.14, y, 0.374), (0.46, 0.02, 0.01), lin(176, 178, 176))
    for sx in (-1, 1):
        box(s, (sx * 0.3, 0.0, 0.18), (0.04, 0.05, 0.36), ZINK)
    s.tube(MAT, (0.41, 0.2, 0.12), (0.5, -0.7, 0.04), 0.02, sides=4, color=lin(222, 222, 216))
    out["klima"] = s
    # Lüftungsgitter
    s = Soup()
    box(s, (0, 0, 0.012), (0.3, 0.22, 0.024), lin(150, 150, 146))
    for k in range(4):
        box(s, (0, -0.07 + k * 0.047, 0.03), (0.25, 0.02, 0.012), lin(66, 68, 70))
    out["luefter"] = s
    # Efeu: Blätter in Büscheln auf 2,4 x 3 m, unten dicht, oben ausfransend
    rng = np.random.default_rng(61)
    s = Soup()
    for _ in range(420):
        y = 3.0 * rng.random() ** 1.25
        half = 1.2 * (1.0 - 0.55 * (y / 3.0) ** 2)
        x = rng.uniform(-half, half) * (0.75 + 0.25 * math.sin(y * 4.0))
        z = rng.uniform(0.03, 0.13)
        a = rng.uniform(-0.6, 0.6)
        size = rng.uniform(0.09, 0.17)
        dx, dy = math.cos(a) * size, math.sin(a) * size
        tip = (x + dy * 0.4, y - size * 1.1, z + 0.05)
        g = rng.uniform(0.75, 1.2)
        col = lin(*(np.array([46, 78, 40]) * g if rng.random() < 0.85 else np.array([92, 96, 46]) * g))
        s.tri_list(MAT, [[(x - dx, y - dy, z), tip, (x + dx, y + dy, z)]], col)
        s.tri_list(MAT, [[(x - dx, y - dy, z), (x + dx, y + dy, z), (x, y + size * 0.7, z - 0.015)]], col)
    out["efeu"] = s
    # Konsole eines Erkers
    s = Soup()
    console(s, 0.0, 0.0, 0.26, 0.6, 0.62)
    out["erkerkonsole"] = s
    # Hausnummernlampe / Laterne neben der Tür
    s = Soup()
    box(s, (0, 0.0, 0.05), (0.05, 0.05, 0.1), EISEN)
    box(s, (0, 0.0, 0.16), (0.14, 0.2, 0.14), lin(240, 226, 190), skip=())
    box(s, (0, 0.12, 0.16), (0.18, 0.04, 0.18), EISEN, skip=())
    out["wandlampe"] = s
    return out


# Sichtweiten je Stufe: (nah bis, danach die einfache Form `_m` bis). Ohne `_m` gilt nur die erste Zahl.
def models() -> dict:
    out = {}
    for part in (window_parts(), door_parts(), balcony_parts(), roof_parts(), detail_parts()):
        out.update(part)
    return out


def write(writer_cls, path) -> tuple[list[str], dict]:
    m = models()
    names = sorted(m)
    size = writer_cls().write(path, [Node(k, m[k].primitives()) for k in names], separate=True)
    tris = {k: sum(len(p.index) for p in m[k].primitives()) // 3 for k in names}
    print(f"  {path.name} {size / 1024:.0f} KB, {len(names)} Teile, {sum(tris.values())} Dreiecke")
    return names, tris


if __name__ == "__main__":
    for k, s in models().items():
        print(k, sum(len(p.index) for p in s.primitives()) // 3)
