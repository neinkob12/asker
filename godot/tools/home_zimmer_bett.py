"""Bett der eigenen Wohnung: weißes Gestell mit Kopf- und Fußteil, Leisten, Matratze, zerwühlte Decke mit Streifen, Kissen (Auftrag 67)."""
import math

import numpy as np

import shopkit
from home_zimmer_stoff import Tuch, bogen, gemerkt, gitter, haut, kissen, normals, rand_abstand, welle
from shopkit import Shop, mix, rot, seed, tile_noise

QUELLE = open(__file__).read()
WEISS = "#e4e1d9"
ROSA, HELL = "#c9708a", "#e3b4bf"


def cells(s):
    # Bettbezug: rosa mit bunten Streifen quer über das Bett, wie gewebt
    from PIL import Image
    w, h = 384, 640
    rng = seed("bettbezug")
    f = np.zeros((h, w, 3))
    f[:] = shopkit.srgb(ROSA)
    gelb, tuerkis, creme = (np.array(shopkit.srgb(c)) for c in ("#dcae4e", "#5c9a9c", "#eee4da"))
    y = 12
    folge = [(gelb, 26), (None, 48), (tuerkis, 26), (None, 48), (creme, 26), (None, 48)]
    k = 0
    while y < h:
        c, b = folge[k % len(folge)]
        if c is not None:
            f[y:y + b] = c
        y += b
        k += 1
    yy, xx = np.mgrid[0:h, 0:w]
    faden = 1 + 0.05 * np.sin(yy * math.pi) * np.cos(xx * math.pi / 1.0) + (rng.random((h, w)) - 0.5) * 0.09
    weich = np.asarray(Image.fromarray((tile_noise(1024, 9, rng, 4) * 255).astype(np.uint8)).resize((w, h)), float) / 255
    f = f * (faden * (0.95 + 0.10 * weich))[..., None]
    s.put("wz_bezug", Image.fromarray((np.clip(f, 0, 1) * 255).astype(np.uint8)))


def brett(p, mat, c, size, farbe, nx, ny, bevel=0.003):
    """Senkrechtes Brett (Breite x, Höhe y, Stärke z) mit unterteilten Flächen, damit die Verdeckung weich verläuft."""
    p.box(mat, c, (size[0], size[1], size[2] - 0.0016), farbe, bevel=bevel)
    g, tri = gitter(nx, ny)
    for s in (-1, 1):
        q = np.column_stack([(g[:, 0] - 0.5) * (size[0] - 2 * bevel), (g[:, 1] - 0.5) * (size[1] - 2 * bevel), np.full(len(g), s * size[2] / 2)])
        p.add(mat, q + np.asarray(c, float), [(0, 0, s)] * len(g), tri, farbe)


def _raus(p, c, half, r):
    """Schiebt Punkte aus einem runden Quader (halbe Maße mit Rundung r)."""
    q = p - c
    h = half - r
    a = np.abs(q) - h
    drin = np.all(a < r, axis=1)
    out = np.maximum(a, 0)
    d = np.linalg.norm(out, axis=1)
    hit = drin & ((d < r))
    if not hit.any():
        return hit
    a2, q2, h = a[hit], q[hit], h[hit]
    kern = d[hit] < 1e-9
    n = out[hit] / np.maximum(d[hit], 1e-9)[:, None]
    ax = np.argmax(a2, axis=1)
    n[kern] = np.eye(3)[ax[kern]]
    base = np.minimum(np.abs(q2), h)
    base[kern, ax[kern]] = h[kern, ax[kern]]
    neu = base + n * r
    p[hit] = c + np.where(q2 < 0, -1, 1) * neu
    return hit


def staerke(d):
    """Halbe Dicke der Decke, `d` = Abstand zum Rand."""
    return 0.005 + 0.021 * np.clip(d / 0.10, 0, 1) ** 0.6


def decke():
    """(flache Lage 0–1, Dreiecke, Punkte, Abstand zum Rand) der Bettdecke."""
    def rechne():
        nu, nv, W, L = 50, 44, 1.80, 1.46
        g, tri = gitter(nu, nv)
        rest = np.column_stack([g[:, 0] * W, g[:, 1] * L])
        rand = np.minimum(np.minimum(rest[:, 0], W - rest[:, 0]), np.minimum(rest[:, 1], L - rest[:, 1]))
        dick = staerke(rand)[:, None] - 0.003
        q = rest * (0.90, 0.88)
        falte = 0.05 * welle(rest, 1.4, "decke-hoch", 1) + 0.045 * np.abs(welle(rest, 1.7, "decke-grat", 2)) + 0.02 * np.sin(welle(rest, 0.9, "decke-weg") * 5 + rest[:, 1] * 9)
        x = -0.665 + q[:, 0] + 0.05 * welle(rest, 1.2, "decke-x")
        z = -0.47 + q[:, 1] + 0.05 * welle(rest, 1.1, "decke-z")
        y = 0.60 + falte
        # oben über die ganze Breite umgeschlagen, zur Zimmerseite etwas weiter
        a, n = np.array([-0.70, -0.32]), np.array([0.08, -0.9968])
        s = (np.column_stack([x, z]) - a) @ n
        um = s > 0
        x[um] -= 2 * s[um] * n[0]
        z[um] -= 2 * s[um] * n[1]
        y[um] = 0.60 + falte[um] * 0.4 + 0.085 * np.sin(np.minimum(s[um] / 0.10, 1) * 1.57)
        t = Tuch(rest, tri, np.column_stack([x, y, z]), dick=0.05, biege=0.16, merkt=0.95)
        ding = [(np.array([0, 0.38, 0]), np.array([0.69, 0.10, 0.99]) + dick, 0.06), (np.array([0.715, 0.27, 0]), np.array([0.017, 0.087, 1.02]) + dick, 0.03)]

        def gegen(p):
            hit = np.zeros(len(p), bool)
            for c, h, r in ding:
                hit |= _raus(p, c, h, r)
            p[:, 0] = np.maximum(p[:, 0], -0.70)
            p[:, 2] = np.minimum(p[:, 2], 0.965)
            return p, hit
        t.lauf(gegen, 200, its=10, reib=0.75, damp=0.96)
        t.glatt(2, 0.3)
        return g, tri, t.x, rand_abstand(rest, t.rand)
    return gemerkt("decke", rechne, QUELLE)


def bett():
    """1,46 × 2,08 m, Kopfende bei −z (an der Wand), Fußende +z, Zimmerseite +x."""
    p = Shop("wz_bett", ao=0.16)
    p.wear = 0.2
    # Kopf- und Fußteil: Pfosten, Rahmenholm, glatte Füllung
    for z, hh in ((-1.02, 0.95), (1.02, 0.50)):
        for x in (-0.703, 0.703):
            p.box("lack", (x, hh / 2 + 0.028, z), (0.052, hh + 0.044, 0.052), WEISS, bevel=0.006, n=1)
            p.lathe("plastik", [(0.018, 0), (0.018, 0.006)], "#3a3a3c", seg=12, center=(x, 0, z))
        p.box("lack", (0, hh, z), (1.354, 0.10, 0.040), WEISS, bevel=0.005, n=1)
        lo = 0.20
        p.box("lack", (0, lo + 0.03, z), (1.354, 0.06, 0.034), WEISS, bevel=0.005, n=1)
        n = 1
        b = (hh - 0.05 - lo - 0.06) / n
        for k in range(n):
            brett(p, "lack", (0, lo + 0.06 + b * (k + 0.5), z), (1.354, b - 0.003, 0.018), mix(WEISS, "#000000", 0.03), 12, 6)
    # Seiten, Auflageleisten, Leisten des Lattenrosts
    for s in (-1, 1):
        p.box("lack", (s * 0.715, 0.27, 0), (0.028, 0.17, 1.99), WEISS, bevel=0.005, n=1)
        p.box("kiefer", (s * 0.687, 0.2410, 0), (0.028, 0.03, 1.98), "#c8a478", n=0)
        for z in (-0.93, 0.93):
            p.lathe("chrom", [(0.009, 0), (0.009, 0.002), (0.005, 0.0035), (0, 0.0025)], "#a9adb0", seg=10, axis="x", center=(s * 0.729 if s > 0 else -0.7325, 0.27, z))
    for k in range(13):
        z = -0.90 + k * 0.15
        p.box("eiche", (0, 0.2615, z), (1.37, 0.012, 0.062), "#cda877", n=0)
    p.box("matt", (0, 0.2695, 0), (0.05, 0.004, 1.90), "#2b2b2e", n=0)
    p.wear = 0.0
    # Matratze mit Spannlaken
    p.rbox("stoff_fein", (0, 0.375, 0), (1.375, 0.206, 1.975), "#e2ddd2", bevel=0.055, n=3)
    for y in (0.328,):
        q = [(-0.688, y, -0.93), (-0.688, y, 0.93), (-0.63, y, 0.988), (0.63, y, 0.988), (0.688, y, 0.93), (0.688, y, -0.93), (0.63, y, -0.988), (-0.63, y, -0.988), (-0.688, y, -0.93)]
        p.tube("stoff_fein", q, 0.004, "#cfc8ba", sides=5, cap=False)
    # Decke
    lay, u0, v0, uw, vh = shopkit.SHEET.rect("wz_bezug")
    g, tri, x, d = decke()
    dick = staerke(d)
    n = normals(x, tri)
    m = x[tri].mean(axis=1)
    fn = np.cross(x[tri[:, 1]] - x[tri[:, 0]], x[tri[:, 2]] - x[tri[:, 0]])
    unten = (fn[:, 1] < np.linalg.norm(fn, axis=1) * 0.25) | (m[:, 0] > 0.70) | (d[tri].min(axis=1) < 0.24)
    if n[:, 1].sum() < 0:                                       # Gitter läuft so, dass die Normalen nach unten zeigen
        tri = tri[:, [0, 2, 1]]
        unten = (-fn[:, 1] < np.linalg.norm(fn, axis=1) * 0.25) | (m[:, 0] > 0.70) | (d[tri].min(axis=1) < 0.24)
    haut(p, "stoff", x, tri, (1, 1, 1), innen=HELL, dick=dick, uv=np.column_stack([u0 + uw * g[:, 0], v0 + vh * g[:, 1]]), layer=lay, unten=unten)
    # Kissen: ans Kopfteil gelehnt weiß, davor rosa, dazu ein kleines
    kissen(p, "stoff_fein", 0.66, 0.50, 0.19, "#e6e2d8", "k1", at=(0.335, 0.505, -0.735), turn=rot(4, 20, 0), delle=0.35, keder="#d3cdbf")
    kissen(p, "stoff_fein", 0.66, 0.48, 0.18, ROSA, "k2", at=(-0.335, 0.500, -0.735), turn=rot(-6, 17, 0), delle=0.22, keder="#b45c78")
    kissen(p, "stoff_fein", 0.38, 0.27, 0.13, "#cd7a92", "k3", at=(0.10, 0.590, -0.50), turn=rot(16, 38, 0), delle=0.1, keder="#b45c78", n=(13, 11))
    p.solid((0, 0.3, 0), (1.46, 0.6, 2.08))
    return p


BUILD = [bett]
