#!/usr/bin/env python3
"""Baut die Tiere des Systems `alltag` (Auftrag 69 H, docs/alltag.md): Hunde, Katze, Fuchs, Ratte als Netz mit 22 Knochen, Spatz und Möwe als starre
Teile. Alles entsteht hier aus weichen Körpern (people_sculpt.py), nichts ist fremdes Material.
  python3 tools/build_animals.py [--nur=labrador]   schreibt assets/alltag/tiere/<art>.json (danach --import ist nicht nötig)
+Z ist vorn, +Y oben, Meter. Knochen haben in Ruhe keine Drehung; der Code (animal_body.gd) stellt sie einzeln.
Eckenfarbe: r = heller Anteil (Brust, Pfoten), g = dunkler Anteil (Rücken, Maske), b = Sorte (0 Fell, 0.33 Nase, 0.66 Zunge/Haut, 1 Auge), a = Felllänge."""
import base64
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from people_sculpt import blender_decimate, cap, ell, rot, sculpt, spline_through, su, vertex_normals  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "alltag", "tiere")

# h Schulterhöhe, l Rumpflänge/h, fat Rumpfdicke, neck Halslänge, up Halssteigung (Grad), head Kopfgröße, snout Schnauzenlänge, leg Beindicke,
# ear Art, earl Ohrlänge, tail Länge/h, tailr Dicke, tailup Ruhewinkel, fur Felllänge (m)
SPECIES = {
    "labrador": dict(h=0.56, l=1.00, fat=1.16, neck=0.32, up=46, head=0.122, snout=0.095, leg=1.30, ear="hang", earl=0.095, tail=0.60, tailr=0.024, tailup=-14, fur=0.010, riech=1.0),
    "schaefer": dict(h=0.61, l=1.08, fat=1.08, neck=0.32, up=50, head=0.120, snout=0.115, leg=1.18, ear="spitz", earl=0.108, tail=0.72, tailr=0.036, tailup=-52, fur=0.022, riech=1.0),
    "terrier": dict(h=0.30, l=0.98, fat=1.22, neck=0.28, up=58, head=0.084, snout=0.055, leg=1.25, ear="spitz", earl=0.052, tail=0.40, tailr=0.016, tailup=58, fur=0.018, riech=0.85),
    "dackel": dict(h=0.23, l=1.85, fat=1.42, neck=0.50, up=50, head=0.076, snout=0.078, leg=1.60, ear="hang", earl=0.085, tail=0.90, tailr=0.013, tailup=0, fur=0.006, riech=0.55),
    "katze": dict(h=0.245, l=1.25, fat=1.12, neck=0.14, up=38, head=0.066, snout=0.016, leg=1.12, ear="spitz", earl=0.042, tail=1.05, tailr=0.014, tailup=-6, fur=0.011, riech=0.85),
    "fuchs": dict(h=0.36, l=1.18, fat=0.98, neck=0.28, up=40, head=0.082, snout=0.078, leg=0.82, ear="spitz", earl=0.075, tail=1.00, tailr=0.050, tailup=-30, fur=0.022, riech=0.9),
    "ratte": dict(h=0.056, l=2.5, fat=1.85, neck=0.30, up=6, head=0.027, snout=0.018, leg=1.0, ear="rund", earl=0.016, tail=3.1, tailr=0.0032, tailup=-14, fur=0.003, riech=0.3),
}
BONES = ["pelvis", "chest", "neck", "head", "jaw", "ear_l", "ear_r", "tail1", "tail2", "tail3"] + [a + b for a in ("fl_", "fr_", "hl_", "hr_") for b in ("up", "low", "foot")]


def joints(s):
    """Gelenke je Knochen: (Kopf, Ende)"""
    h, L = s["h"], s["h"] * s["l"]
    a = np.radians(s["up"])
    w = 0.115 * h * s["fat"] * (1.15 if s["l"] > 1.8 else 1.0)
    hd = s["head"]
    nb = np.array([0, 0.86 * h, 0.40 * L])
    nl = s["neck"] * h
    he = nb + nl * np.array([0, np.sin(a), np.cos(a)])
    tip = he + np.array([0, -0.10 * hd, 0.62 * hd + s["snout"]])
    t = np.radians(s["tailup"])
    ta = np.array([0, 0.90 * h, -0.50 * L])
    tl = s["tail"] * h / 3
    td = [np.array([0, np.sin(t + k), -np.cos(t + k)]) for k in (0.0, 0.16, 0.32)]
    t1, t2 = ta + tl * td[0], ta + tl * (td[0] + td[1])
    j = {
        "pelvis": ((0, 0.80 * h, -0.36 * L), (0, 0.82 * h, -0.02 * L)),
        "chest": ((0, 0.82 * h, -0.02 * L), (0, 0.80 * h, 0.40 * L)),
        "neck": (nb, he),
        "head": (he, tip),
        "jaw": (he + np.array([0, -0.38 * hd, 0.25 * hd]), tip + np.array([0, -0.28 * hd, -0.25 * hd])),
        "tail1": (ta, t1), "tail2": (t1, t2), "tail3": (t2, t2 + tl * td[2]),
    }
    for sx, n in ((1, "l"), (-1, "r")):
        e0 = he + np.array([sx * 0.52 * hd, 0.50 * hd, 0.02 * hd])
        ed = {"hang": np.array([sx * 0.55, -0.95, 0.10]), "spitz": np.array([sx * 0.30, 1.0, 0.06]), "rund": np.array([sx * 0.7, 0.8, -0.1])}[s["ear"]]
        j["ear_" + n] = (e0, e0 + s["earl"] * ed / np.linalg.norm(ed))
        x = sx * w
        j["f%s_up" % n] = ((x * 0.95, 0.68 * h, 0.42 * L), (x, 0.50 * h, 0.27 * L))
        j["f%s_low" % n] = ((x, 0.50 * h, 0.27 * L), (x, 0.17 * h, 0.31 * L))
        j["f%s_foot" % n] = ((x, 0.17 * h, 0.31 * L), (x, 0.0, 0.31 * L + 0.05 * h))
        j["h%s_up" % n] = ((x * 0.85, 0.76 * h, -0.36 * L), (x, 0.47 * h, -0.36 * L + 0.12 * h))
        j["h%s_low" % n] = ((x, 0.47 * h, -0.36 * L + 0.12 * h), (x, 0.26 * h, -0.36 * L - 0.17 * h))
        j["h%s_foot" % n] = ((x, 0.26 * h, -0.36 * L - 0.17 * h), (x, 0.0, -0.36 * L - 0.10 * h))
    return {k: (np.asarray(a, float), np.asarray(b, float)) for k, (a, b) in j.items()}


def field(s, j):
    h, L, f, hd = s["h"], s["h"] * s["l"], s["fat"], s["head"]
    he, tip = j["head"]
    sl = s["snout"]
    lr = s["leg"] * h
    rat = s["ear"] == "rund"

    def body(p):
        d = ell(p, (0, 0.735 * h, 0.27 * L), (0.150 * h * f, 0.215 * h * f, 0.27 * L))              # Brustkorb
        d = su(d, ell(p, (0, 0.752 * h, -0.05 * L), (0.132 * h * f, 0.172 * h * f, 0.32 * L)), 0.10 * h)       # Lende, Bauch eingezogen
        d = su(d, ell(p, (0, 0.775 * h, -0.36 * L), (0.135 * h * f, 0.165 * h * f, 0.18 * L)), 0.10 * h)      # Kruppe
        a, b = j["neck"]
        d = su(d, cap(p, a + np.array([0, -0.05 * h, -0.05 * h]), b + np.array([0, -0.12 * hd, 0]), 0.152 * h * f * (0.9 if rat else 1), max(0.66 * hd, 0.085 * h)), 0.09 * h)
        return d

    def head(p):
        c = he + np.array([0, 0.10 * hd, 0.10 * hd])
        d = ell(p, c, (0.62 * hd, 0.58 * hd, 0.72 * hd))
        d = su(d, ell(p, c + np.array([0, -0.22 * hd, 0.15 * hd]), (0.60 * hd, 0.42 * hd, 0.55 * hd)), 0.2 * hd)       # Wangen
        m0 = he + np.array([0, -0.12 * hd, 0.52 * hd])
        r0, r1 = (0.42 * hd, 0.27 * hd) if not rat else (0.42 * hd, 0.16 * hd)
        d = su(d, cap(p * np.array([1, 1.08, 1]), m0 * np.array([1, 1.08, 1]), (tip + np.array([0, -0.02 * hd, -0.18 * hd])) * np.array([1, 1.08, 1]), r0, r1), 0.24 * hd)
        for sx in (1, -1):                                                                          # Augenbogen, Augenhöhle
            e = he + np.array([sx * 0.36 * hd, 0.20 * hd, 0.62 * hd])
            d = -su(-d, ell(p, e + np.array([sx * 0.07 * hd, 0, 0.10 * hd]), (0.15 * hd, 0.12 * hd, 0.14 * hd)), 0.10 * hd)
        return d

    def jaw(p):
        a, b = j["jaw"]
        return cap(p * np.array([0.85, 1.25, 1]), a * np.array([1, 1.25, 1]), b * np.array([1, 1.25, 1]), 0.26 * hd, 0.17 * hd)

    def ears(p):
        d = None
        for n in "lr":
            sx = 1 if n == "l" else -1
            a, b = j["ear_" + n]
            el = s["earl"]
            m = (a + b) / 2
            if s["ear"] == "hang":
                e = ell(p, m + np.array([sx * 0.006, 0, 0]), (0.14 * el, 0.60 * el, 0.36 * el), rot(0, 0, sx * 26))
            elif s["ear"] == "rund":
                e = ell(p, a + 0.55 * (b - a), (0.52 * el, 0.66 * el, 0.20 * el))
            else:
                e = np.maximum(cap(p, a - 0.1 * (b - a), b, 0.40 * el, 0.05 * el), -ell(p, m + np.array([sx * 0.02 * el, -0.04 * el, 0.36 * el]), (0.24 * el, 0.60 * el, 0.28 * el)))
                e = np.maximum(e, np.abs(p[:, 2] - m[2] + 0.02 * el) - 0.24 * el)
            d = e if d is None else np.minimum(d, e)
        return d

    def tail(p):
        pts = [j["tail1"][0] + np.array([0, -0.01 * h, 0.05 * h]), j["tail1"][1], j["tail2"][1], j["tail3"][1]]
        r = s["tailr"]
        rs = [r * 0.9, r * 1.15, r * 1.2, r * 0.45] if r > 0.03 else [r * 1.35, r * 1.05, r * 0.85, r * 0.5]
        q, rr = spline_through(pts, rs)
        d = None
        for i in range(len(q) - 1):
            c = cap(p, q[i], q[i + 1], float(rr[i]), float(rr[i + 1]))
            d = c if d is None else np.minimum(d, c)
        return d

    def legs(p):
        d = None
        for n in "lr":
            sx = 1 if n == "l" else -1
            a, b = j["f%s_up" % n]
            e = cap(p, a - np.array([sx * 0.02 * h, 0, 0]), b, 0.092 * lr, 0.052 * lr)
            a, b = j["f%s_low" % n]
            e = su(e, cap(p, a, b, 0.050 * lr, 0.031 * lr), 0.03 * h)
            a, b = j["f%s_foot" % n]
            e = su(e, cap(p, a, b + np.array([0, 0.035 * h, -0.01 * h]), 0.031 * lr, 0.034 * lr), 0.02 * h)
            e = su(e, ell(p, b + np.array([0, 0.030 * h, 0.012 * h]), (0.043 * lr, 0.034 * h, 0.062 * lr)), 0.02 * h)
            a, b = j["h%s_up" % n]
            g = cap(p, a - np.array([sx * 0.015 * h, 0.03 * h, 0]), b, 0.125 * lr, 0.060 * lr)
            a, b = j["h%s_low" % n]
            g = su(g, cap(p, a, b, 0.060 * lr, 0.028 * lr), 0.04 * h)
            a, b = j["h%s_foot" % n]
            g = su(g, cap(p, a, b + np.array([0, 0.035 * h, -0.01 * h]), 0.030 * lr, 0.032 * lr), 0.018 * h)
            g = su(g, ell(p, b + np.array([0, 0.030 * h, 0.012 * h]), (0.041 * lr, 0.034 * h, 0.060 * lr)), 0.02 * h)
            e = np.minimum(e, g)
            d = e if d is None else np.minimum(d, e)
        return d

    def f_all(p):
        d = su(body(p), legs(p), 0.05 * h)
        d = su(d, tail(p), 0.03 * h if s["tailr"] > 0.01 else 0.01 * h)
        hh = np.minimum(head(p), 1e9)
        hh = su(hh, ears(p), 0.10 * hd)
        hh = su(hh, jaw(p), 0.03 * hd)
        return su(d, hh, 0.28 * hd)

    return f_all


def seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1)


def weights(s, j, p):
    h, hd = s["h"], s["head"]
    rad = {"pelvis": 0.17 * h, "chest": 0.19 * h, "neck": 0.11 * h, "head": 0.55 * hd, "jaw": 0.17 * hd, "ear_l": 0.2 * s["earl"], "ear_r": 0.2 * s["earl"]}
    W = np.zeros((len(p), len(BONES)))
    he = j["head"][0]
    for i, b in enumerate(BONES):
        r = rad.get(b) or ((s["tailr"] * 1.2 + 0.004 * h) if b.startswith("tail") else {"up": 0.085, "low": 0.045, "foot": 0.036}[b.split("_")[1]] * h * s["leg"])
        d = seg_dist(p, *j[b]) / r
        w = 1.0 / (0.25 + np.maximum(d - 0.55, 0) ** 2) ** 2.5
        if b[:2] in ("fl", "hl"):
            w *= np.clip(p[:, 0] / (0.03 * h) + 0.4, 0, 1)
        if b[:2] in ("fr", "hr"):
            w *= np.clip(-p[:, 0] / (0.03 * h) + 0.4, 0, 1)
        if b.endswith(("_up",)):
            w *= np.clip((0.86 * h - p[:, 1]) / (0.20 * h), 0, 1)
        if b.endswith(("low", "foot")):
            w *= np.clip((0.66 * h - p[:, 1]) / (0.10 * h), 0, 1)
        if b == "jaw":
            w *= np.clip((he[1] - 0.26 * hd - p[:, 1]) / (0.10 * hd), 0, 1) * (p[:, 2] > he[2] + 0.2 * hd) * 6
        if b.startswith("ear"):
            sx = 1 if b.endswith("l") else -1
            a, e = j[b]
            t = ((p - a) @ (e - a)) / ((e - a) @ (e - a))
            w *= np.clip(t * 2.2 + 0.25, 0, 1) * (p[:, 0] * sx > 0.3 * hd) * 5
        if b.startswith("tail"):
            w *= p[:, 2] < j["tail1"][0][2] + 0.02 * h
        if b in ("pelvis", "chest"):
            w *= np.where(p[:, 1] < 0.45 * h, 0.02, 1.0)
        W[:, i] = w
    top = np.argsort(-W, axis=1)[:, :4]
    v = np.take_along_axis(W, top, 1)
    v[v < 0.04 * v[:, :1]] = 0
    return top, v / v.sum(1, keepdims=True)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def zones(s, j, p, n):
    """hell, dunkel, Sorte, Felllänge"""
    h, L, hd = s["h"], s["h"] * s["l"], s["head"]
    he, tip = j["head"]
    y = p[:, 1] / h
    inhead = smooth(he[2] - 0.35 * hd, he[2] + 0.1 * hd, p[:, 2]) * (p[:, 1] > he[1] - 1.1 * hd)
    belly = smooth(0.15, 0.75, -n[:, 1]) * smooth(0.40, 0.55, y) * (1 - inhead)
    chest = smooth(0.35 * L, 0.5 * L, p[:, 2]) * smooth(0.0, 0.5, -n[:, 1] + 0.35 * n[:, 2]) * (1 - inhead)
    paws = 1 - smooth(0.05, 0.16, y)
    muzzle = smooth(he[2] + 0.55 * hd, he[2] + 0.95 * hd, p[:, 2]) * inhead
    cheek = inhead * smooth(0.0, 0.35, (he[1] - 0.05 * hd - p[:, 1]) / hd)
    light = np.clip(np.maximum.reduce([belly, chest, paws, muzzle * 0.8, cheek]), 0, 1)
    back = smooth(0.25, 0.8, n[:, 1]) * smooth(0.70, 0.84, y) * (1 - inhead) * smooth(-0.62 * L, -0.45 * L, p[:, 2])
    saddle = smooth(0.66, 0.80, y) * (1 - inhead) * smooth(-0.55 * L, -0.35 * L, p[:, 2]) * (1 - smooth(0.30 * L, 0.48 * L, p[:, 2]))
    ears = np.zeros(len(p))
    for b in ("ear_l", "ear_r"):
        a, e = j[b]
        t = ((p - a) @ (e - a)) / ((e - a) @ (e - a))
        ears = np.maximum(ears, smooth(0.1, 0.5, t) * (seg_dist(p, a, e) < 0.5 * s["earl"]))
    tip3 = smooth(0.2, 0.9, 1 - seg_dist(p, j["tail3"][1], j["tail3"][1]) / (s["tail"] * h / 3.0))
    if s is SPECIES["schaefer"]:
        dark = np.maximum.reduce([saddle, muzzle * 0.95, ears * 0.7, tip3])
    elif s is SPECIES["fuchs"]:
        dark = np.maximum(ears * smooth(-0.2, 0.2, -n[:, 2]), smooth(0.42, 0.22, y) * 0.0 + (1 - smooth(0.14, 0.40, y)))
        light = np.maximum(np.where(y < 0.42, 0, light), tip3)
    elif s is SPECIES["dackel"]:
        dark = np.clip(1 - np.maximum.reduce([belly, chest, 1 - smooth(0.25, 0.5, y), muzzle, cheek]), 0, 1)
    else:
        dark = np.maximum(back * 0.6, ears * 0.7)
        if s["ear"] == "rund":
            dark = back * 0.7
    light = light * (1 - dark)
    fur = np.clip(0.35 + 0.65 * smooth(0.45, 0.7, y), 0, 1) * (1 - 0.75 * inhead) * (1 - 0.6 * ears)
    fur = np.where(seg_dist(p, *j["tail2"]) < s["tailr"] * 2.5, 1.0 if s["tailr"] > 0.02 else 0.5, fur)
    neck = smooth(0.10 * h, 0.0, seg_dist(p, *j["neck"]) - 0.12 * h) * (1 - inhead)
    fur = np.maximum(fur, neck)
    kind = np.zeros(len(p))
    if s["ear"] == "rund":                                     # nackter Schwanz, Ohren, Pfoten
        bare = (p[:, 2] < j["tail1"][0][2] - 0.10 * h) | (ears > 0.5) | (y < 0.12)
        kind = np.where(bare, 0.66, kind)
        fur = np.where(bare, 0, fur)
    return np.stack([light, dark, kind, fur], 1)


def ball(c, r, seg=10, rings=7):
    v, t = [], []
    for i in range(rings + 1):
        a = np.pi * i / rings
        for k in range(seg):
            b = 2 * np.pi * k / seg
            v.append((np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)))
    for i in range(rings):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg
            t += [(a, b, b + seg), (a, b + seg, a + seg)]
    n = np.array(v)
    return np.asarray(c) + n * np.asarray(r), n, np.array(t)


def pack(a, kind):
    return base64.b64encode(np.asarray(a, dtype=kind).tobytes()).decode()


def quadruped(name, s):
    j = joints(s)
    f = field(s, j)
    h = s["h"]
    pts = np.array([q for v in j.values() for q in v])
    lo, hi = pts.min(0) - 0.22 * h - s["tailr"], pts.max(0) + 0.22 * h + s["tailr"]
    lo[1] = -0.02 * h
    pos, tri, _ = sculpt(f, lo, hi, h / (95 if s["ear"] != "rund" else 60))
    pos[:, 1] = np.maximum(pos[:, 1], 0)
    hd = s["head"]
    he, tip = j["head"]
    lods = []
    for want in ((5200, 1300) if s["ear"] != "rund" else (2200, 500)):
        p, t = blender_decimate(pos, tri, want)
        n = vertex_normals(p, t)
        bi, bw = weights(s, j, p)
        col = zones(s, j, p, n)
        P, N, C, I, W, T = [p], [n], [col], [bi], [bw], [t]
        off = len(p)

        def part(c, r, bone, kind, seg=12, rings=8):
            nonlocal off
            v, nn, tt = ball(c, r, seg, rings)
            P.append(v); N.append(nn); T.append(tt + off); off += len(v)
            C.append(np.tile([0, 0, kind, 0], (len(v), 1)))
            I.append(np.tile([BONES.index(bone), 0, 0, 0], (len(v), 1)))
            W.append(np.tile([1.0, 0, 0, 0], (len(v), 1)))
        few = want < 1500
        for sx in (1, -1):
            part(he + np.array([sx * 0.37 * hd, 0.20 * hd, 0.60 * hd]), np.full(3, 0.135 * hd if s["ear"] != "rund" else 0.12 * hd), "head", 1.0, 6 if few else 12, 4 if few else 8)
        nr = 0.15 * hd if s["ear"] not in ("rund",) and name != "katze" else 0.085 * hd
        part(tip + np.array([0, 0.10 * hd, 0.05 * hd if s["ear"] != "rund" else -0.08 * hd]), np.array([nr * 1.15, nr * 0.85, nr]), "head", 0.33 if name not in ("katze", "ratte") else 0.66, 6 if few else 12, 4 if few else 8)
        if not few and s["ear"] != "rund":
            a, b = j["jaw"]
            part((a + b) / 2 + np.array([0, 0.10 * hd, 0.15 * np.linalg.norm(b - a)]), np.array([0.13 * hd, 0.035 * hd, 0.5 * np.linalg.norm(b - a)]), "jaw", 0.66)
        P, N, C, I, W, T = (np.concatenate(x) for x in (P, N, C, I, W, T))
        # Godot: Vorderseite im Uhrzeigersinn
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
        flip = (fn * N[T].mean(1)).sum(1) > 0
        T[flip] = T[flip][:, ::-1]
        lods.append({"n": len(P), "pos": pack(P, "<f4"), "nor": pack(N, "<f4"), "col": pack(C, "<f4"), "bones": pack(I, "<i4"), "weights": pack(W, "<f4"), "tri": pack(T, "<i4")})
        print(name, len(P), "Ecken", len(T), "Dreiecke")
    return {"kind": "vier", "spec": s, "bones": BONES, "joints": [[*map(lambda x: round(float(x), 5), j[b][0]), *map(lambda x: round(float(x), 5), j[b][1])] for b in BONES], "lods": lods}


# --- Vögel: Rumpf und ein Flügel (der andere gespiegelt); Farbe steht fest in den Ecken ---------------------------------------
BIRDS = {
    # u Rumpflänge halb, c = (Rücken, Bauch, Kappe, Schnabel, Flügelspitze)
    "spatz": dict(u=0.052, fat=0.52, bill=0.014, span=0.105, chord=0.050, c=("#7a5a3c", "#b9ab97", "#6b6864", "#3a332c", "#4a3626"), leg="#8a6a58"),
    "moewe": dict(u=0.165, fat=0.40, bill=0.050, span=0.50, chord=0.135, c=("#aeb6bd", "#f3f2ee", "#f3f2ee", "#d9a13a", "#26282b"), leg="#c98a86"),
}


def lin(c):
    v = np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)])
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def bird(name, s):
    u, r = s["u"], s["u"] * s["fat"]
    back, belly, crown, bill, tipc = (lin(c) for c in s["c"])
    foot = 0.55 * u + r
    hc = np.array([0, foot + 0.75 * r + 0.15 * u, 0.86 * u])
    hr = 0.62 * r if name == "spatz" else 0.55 * r

    def f(p):
        d = ell(p, (0, foot, 0), (r, r * 0.98, u), rot(-14, 0, 0))
        d = su(d, cap(p, (0, foot + 0.2 * r, 0.55 * u), hc, 0.75 * r, hr), 0.5 * r)
        d = su(d, ell(p, (0, foot + 0.05 * r, -1.25 * u), (0.42 * r, 0.13 * r, 0.62 * u), rot(6, 0, 0)), 0.35 * r)
        return d
    pos, tri, _ = sculpt(f, (-1.6 * r, 0, -2.1 * u), (1.6 * r, foot + 3 * r + u, 1.6 * u), u / 16)
    p, t = blender_decimate(pos, tri, 520)
    n = vertex_normals(p, t)
    g = smooth(-0.25, 0.35, n[:, 1])[:, None]
    c = belly * (1 - g) + back * g
    k = smooth(0.45 * u, 0.75 * u, p[:, 2])[:, None] * (smooth(-0.1, 0.2, (p[:, 1] - hc[1]) / hr)[:, None] if name == "spatz" else 1.0)
    c = c * (1 - k) + crown * k
    if name == "spatz":                                         # Latz
        b = (smooth(0.7 * u, 0.95 * u, p[:, 2]) * smooth(0.0, -0.5, (p[:, 1] - hc[1]) / hr))[:, None]
        c = c * (1 - b) + lin("#241d18") * b
    tl = smooth(-1.4 * u, -1.75 * u, p[:, 2])[:, None]
    c = c * (1 - tl) + (tipc if name == "spatz" else belly) * tl
    P, N, C, T = [p], [n], [c], [t]
    off = len(p)

    def part(cc, rr, col, seg=8, rings=5):
        nonlocal off
        v, nn, tt = ball(cc, rr, seg, rings)
        P.append(v); N.append(nn); C.append(np.tile(col, (len(v), 1))); T.append(tt + off); off += len(v)
    part(hc + np.array([0, -0.05 * hr, hr + 0.30 * s["bill"]]), (0.22 * hr, 0.20 * hr, 0.8 * s["bill"]), bill)
    for sx in (1, -1):
        part(hc + np.array([sx * 0.80 * hr, 0.18 * hr, 0.42 * hr]), np.full(3, 0.17 * hr), lin("#0c0a09"))
        part((sx * 0.42 * r, foot * 0.42, -0.05 * u), (0.035 * u + 0.001, foot * 0.45, 0.035 * u + 0.001), lin(s["leg"]), 6, 4)
        part((sx * 0.42 * r, 0.004, 0.10 * u), (0.12 * u, 0.004, 0.24 * u), lin(s["leg"]), 8, 4)
    # Flügel: an der Schulter (0,0,0), nach +X gestreckt, leicht gewölbt, Hand nach hinten gepfeilt
    sp, ch = s["span"], s["chord"]
    v, nn, cc, tt = [], [], [], []
    m = 9
    for i in range(m + 1):
        a = i / m
        lead = 0.35 * ch + (0.30 * ch * np.sin(a * np.pi * 0.55)) - 0.95 * ch * max(a - 0.45, 0)
        wid = ch * (1.0 - 0.25 * a) * (1 - max(a - 0.8, 0) / 0.2 * 0.72)
        for k in range(5):
            b = k / 4
            y = 0.10 * ch * np.sin(np.pi * min(b * 1.4, 1)) * (1 - 0.5 * a) + 0.04 * sp * np.sin(a * np.pi)
            v.append((a * sp, y, lead - b * wid))
            nn.append((0, 1, 0))
            w = smooth(0.78, 0.86, np.array(a)) if name == "moewe" else smooth(0.35, 0.8, np.array(b))
            cc.append(back * (1 - w) + tipc * w)
    for i in range(m):
        for k in range(4):
            a = i * 5 + k
            tt += [(a, a + 5, a + 6), (a, a + 6, a + 1)]
    out = {}
    P, N, C, T = (np.concatenate(x) for x in (P, N, C, T))
    for key, (a, b, c2, d) in {"rumpf": (P, N, C, T), "fluegel": (np.array(v), np.array(nn, float), np.array(cc), np.array(tt))}.items():
        fn = np.cross(a[d[:, 1]] - a[d[:, 0]], a[d[:, 2]] - a[d[:, 0]])
        flip = (fn * b[d].mean(1)).sum(1) > 0
        d[flip] = d[flip][:, ::-1]
        out[key] = {"n": len(a), "pos": pack(a, "<f4"), "nor": pack(b, "<f4"), "col": pack(c2, "<f4"), "tri": pack(d, "<i4")}
    print(name, len(P), "Ecken", len(T), "Dreiecke")
    return {"kind": "vogel", "shoulder": [round(0.62 * r, 5), round(foot + 0.45 * r, 5), round(0.32 * u, 5)], "span": sp, "foot": foot, **out}


if __name__ == "__main__":
    only = [a.split("=")[1] for a in sys.argv if a.startswith("--nur=")]
    os.makedirs(OUT, exist_ok=True)
    for name, s in {**SPECIES, **BIRDS}.items():
        if only and name not in only[0].split(","):
            continue
        d = quadruped(name, s) if name in SPECIES else bird(name, s)
        json.dump(d, open(os.path.join(OUT, name + ".json"), "w"), separators=(",", ":"))
