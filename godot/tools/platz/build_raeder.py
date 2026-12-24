#!/usr/bin/env python3
"""Abgestellte Fahrräder und E-Roller für den Vorzeige-Platz (Auftrag 68, docs/platz/natur.md): dieselben Bauteile wie `tools/build_two_wheelers.py`,
aber rund statt eckig, mit 36 gekreuzten Speichen, geflochtenem Korb, Kette und gerechneter Verdeckung (UV2.x).

Aufruf (aus godot/):  python3 tools/platz/build_raeder.py [korb weide miet sport roller]
Ausgabe: assets/platz/natur/rad_<art>.glb mit den Knoten Stufe0 (nah) und Stufe1 (Netz der fahrbaren Räder, zusammengelegt).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[1])]
import bike_kit as bk  # noqa: E402
import build_autos as ba  # noqa: E402
import build_two_wheelers as tw  # noqa: E402
import car_kit as ck  # noqa: E402
from bike_kit import ALU, BLACK, CHROME, MATS, STEEL, v3  # noqa: E402
from car_kit import Mesh, catmull, revolve, tube, unit  # noqa: E402
from glb import Node, Writer  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "platz" / "natur"
RAW = {k: getattr(tw, k) for k in ("pipe", "turned", "tyre", "rim_band", "hub", "skin", "revolve", "disc_face", "bike_wheel", "bike_basket", "fender")}


def pipe(mesh, material, path, radius, color, sides=8, n=0, caps=True, angle=60):
    p = [v3(*q) for q in path]
    thick = float(np.max(radius))
    sides = 5 if thick < 0.0025 else (8 if thick < 0.006 else (14 if thick < 0.012 else 20))
    if len(p) > 2:                                              # Biegungen weich, Halbmesser mitführen
        m = 7
        if np.isscalar(radius):
            p = catmull(p, m)
        else:
            both = catmull([np.append(q, r) for q, r in zip(p, radius)], m)
            p, radius = [q[:3] for q in both], [max(float(q[3]), 0.001) for q in both]
    mesh.tris(MATS[material], tube(p, radius, sides, caps), color, 50)


def finer(seg, hi=40):
    return max(seg, min(hi, seg * 3))


def bike_wheel(m, rear):
    r, rim = 0.34, 0.308
    tyre(m, r, 0.044, rim, 64)
    RAW["rim_band"](m, rim, 0.034, 0.013, CHROME, 64)
    RAW["hub"](m, 0.017 if not rear else 0.022, 0.040, STEEL, 20, "metal", 0.010)
    n = 36
    for k in range(n):
        s = 1 if k % 2 else -1
        a = 2 * math.pi * k / n
        b = a + (1.05 if (k // 2) % 2 else -1.05)
        p = v3(s * (0.021 + 0.002 * ((k // 2) % 2)), math.sin(b) * 0.026, math.cos(b) * 0.026)
        q = v3(s * 0.003, math.sin(a) * 0.298, math.cos(a) * 0.298)
        m.tris(MATS["metal"], tube([p, q], 0.0011, 4, False), STEEL, 80)
        m.tris(MATS["metal"], tube([q * 0.955 + v3(s * 0.0002, 0, 0), q], 0.0019, 5, False), ALU, 80)       # Nippel
    m.tris(MATS["metal"], revolve([(-0.046, 0.0055), (0.046, 0.0055)], 12), STEEL, 60)
    a = 1.35 if rear else 1.9                                                                             # Ventil
    d = v3(0, math.sin(a), math.cos(a))
    m.tris(MATS["metal"], tube([d * 0.297, d * 0.262], 0.0032, 8), ALU, 50)
    for a in (0.6, 0.6 + math.pi):                                                                        # Reflektoren zwischen den Speichen
        d, t = v3(0, math.sin(a), math.cos(a)), v3(0, math.cos(a), -math.sin(a))
        c = d * 0.215
        rot = np.stack([v3(1, 0, 0), d, t], axis=1)
        m.tris(MATS["gloss"], bk.cbox(c, (0.012, 0.030, 0.066), 0.009, rot, 0), (0.90, 0.36, 0.03), 40)
    if rear:
        for k, rr in enumerate((0.043, 0.039, 0.035, 0.031, 0.027, 0.023)):                              # Ritzelpaket
            x = 0.027 + 0.0036 * k
            gear(m, (0, 0, 0), x, rr, int(rr * 2 * math.pi / 0.0127), 0.0018, STEEL)


def gear(m, c, x, r, teeth, w, color):
    """Kettenrad mit Zähnen."""
    pts = []
    for k in range(teeth * 4):
        a = 2 * math.pi * k / (teeth * 4)
        rr = r + (0.0018 if k % 4 in (1, 2) else -0.0022)
        pts.append((math.cos(a) * rr + c[2], math.sin(a) * rr + c[1]))
    m.tris(MATS["metal"], bk.slab(pts, x - w / 2, x + w / 2, 0), color, 30)


def tyre(mesh, radius, width, rim, seg=28, round_=1.0, treads=0):
    seg = max(seg, 60) if radius > 0.2 else 40
    h, w = radius - rim, width / 2
    half = [(-w * 0.60, rim), (-w * 0.84, rim + h * 0.16), (-w * 0.99, rim + h * 0.46), (-w * 0.93, rim + h * 0.70), (-w * 0.70, radius - h * 0.13), (-w * 0.40, radius - h * 0.035), (0, radius)]
    prof = half + [(-x, r) for x, r in half[:-1][::-1]]
    mesh.tris(MATS["rubber"], revolve(prof, seg), (0.030, 0.029, 0.028), 60)
    n = int(2 * math.pi * radius / 0.016)                                                                 # Profilblöcke
    for k in range(n):
        for s in (-1, 1):
            a = 2 * math.pi * (k + (0.5 if s > 0 else 0)) / n
            d, t = v3(0, math.sin(a), math.cos(a)), v3(0, math.cos(a), -math.sin(a))
            c = d * (radius - h * 0.075) + v3(s * w * 0.48, 0, 0)
            nrm = unit(d + v3(s * 0.55, 0, 0))
            rot = np.stack([unit(np.cross(nrm, t)), nrm, t], axis=1)
            mesh.tris(MATS["rubber"], ck.plain_box(c, (w * 0.62, 0.0022, 0.0085), rot), (0.022, 0.0215, 0.021), 0)


def fender(m, material, color, center, radius, w, a0, a1, n, thick=0.004):
    rings = []
    for a in np.linspace(math.radians(a0), math.radians(a1), 40):
        e = v3(0, math.sin(a), -math.cos(a))
        arc = [(w * math.sin(b), 0.009 - 0.021 * (1 - math.cos(b))) for b in np.linspace(-1.45, 1.45, 11)]
        rings.append([np.asarray(center) + e * (radius + d) + v3(x, 0, 0) for x, d in arc] + [np.asarray(center) + e * (radius + d - 0.0022) + v3(x * 0.96, 0, 0) for x, d in arc[::-1]])
    m.tris(MATS[material], ck.loft(rings), color, 50)


def bike_basket(m, kind):
    """Weidenkorb geflochten: Staken und Ruten, die abwechselnd davor und dahinter laufen. Die anderen Körbe wie gehabt, nur runder."""
    if kind != "weide":
        return RAW["bike_basket"](m, kind)
    y0, y1, zm, w, d = 0.792, 0.990, -0.622, 0.166, 0.126
    def at(t, u, off):                                                                                    # u 0..1 rundum, abgerundetes Rechteck
        a = u * 2 * math.pi
        k = 0.84 + 0.16 * t
        c, s = math.cos(a), math.sin(a)
        e = 2 / 5.0
        x, z = math.copysign(abs(c) ** e, c) * w * k, math.copysign(abs(s) ** e, s) * d * k
        o = unit(v3(c / w, 0, s / d))
        return v3(x, y0 + (y1 - y0) * t, zm + z) + o * off
    stakes, rows = 33, 21
    base = np.array(tw.WICKER)
    us = np.linspace(0, 1, 400)                                                                           # gleich weit verteilt
    ring = np.array([at(1, u, 0) for u in us])
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(ring, axis=0), axis=1))]
    even = lambda f: float(np.interp((f % 1.0) * s[-1], s, us))  # noqa: E731
    for k in range(stakes):
        u = even(k / stakes)
        m.tris(MATS["rubber"], tube([at(t, u, 0) for t in (0, 0.5, 1.0)], 0.0028, 6, False), base * 0.8, 70)
    for j in range(rows):
        t = (j + 0.5) / rows
        f = 0.82 + 0.36 * ((j * 7) % 5) / 4
        path = [at(t, even((k + 0.5 * (i % 2 == 1)) / stakes), 0.0052 * (1 if (k + j) % 2 else -1) * (1 if i % 2 == 0 else 0)) for k in range(stakes) for i in range(2)]
        m.tris(MATS["rubber"], tube(path + [path[0], path[1]], 0.0046, 6, False), base * f, 80)
    for off, dy, rr in ((0.004, 0, 0.0062), (-0.004, 0.004, 0.0062), (0.0, 0.010, 0.0060)):               # Rand gedreht
        path = [at(1.0, even(k / 60), off * math.cos(k * 1.3)) + v3(0, dy + 0.004 * math.sin(k * 1.3), 0) for k in range(62)]
        m.tris(MATS["rubber"], tube(path, rr, 7, False), base * 1.1, 80)
    for k in range(17):                                                                                   # Boden
        x = -w * 0.80 + 2 * w * 0.80 * k / 16
        m.tris(MATS["rubber"], tube([v3(x, y0 + 0.003, zm - d * 0.82), v3(x, y0 + 0.003, zm + d * 0.82)], 0.0052, 6), base * (0.6 + 0.12 * (k % 2)), 70)
    for q in (-1, 1):
        pipe(m, "metal", [(q * 0.105, 0.976, -0.400), (q * 0.105, 0.984, -0.470), (q * 0.105, 0.950, zm + d)], 0.0050, STEEL)
        pipe(m, "metal", [(q * 0.030, 0.672, -0.462), (q * 0.075, 0.780, -0.600)], 0.0050, STEEL)
        m.tris(MATS["rubber"], bk.cbox((q * 0.105, 0.925, zm + d + 0.004), (0.016, 0.075, 0.006), 0.003), tw.LEATHER, 40)          # Lederriemen


def saddle_skin(sections, n=16, power=2.6, cap0=True, cap1=True):
    return bk.skin(bk.smooth_sections(sections, 6), 30, power, cap0, cap1)


FINE = {"pipe": pipe, "tyre": tyre, "bike_wheel": bike_wheel, "bike_basket": bike_basket, "fender": fender, "skin": saddle_skin,
        "turned": lambda p, b, d, seg=12: RAW["turned"](p, b, d, finer(seg)), "revolve": lambda p, seg, **k: RAW["revolve"](p, finer(seg, 48), **k),
        "disc_face": lambda c, r, d, seg=14: RAW["disc_face"](c, r, d, finer(seg)), "rim_band": lambda m, a, b, c, d, seg=28, *k: RAW["rim_band"](m, a, b, c, d, finer(seg, 48), *k),
        "hub": lambda m, a, b, c, seg=12, *k: RAW["hub"](m, a, b, c, finer(seg), *k)}

LOOKS = {"korb": ({}, {"basket": "draht"}), "weide": ({}, {"basket": "weide"}), "miet": ({"guard": tw.RENT, "saddle_color": BLACK}, {"guard": tw.RENT, "basket": "kiste"}),
         "sport": ({"guard": None, "rack": False}, {"guard": None})}


def chain(m):
    """Kette aus Gliedern um Kettenblatt und Ritzel, Zähne am Kettenblatt."""
    a, b, ra, rb, x = np.array([0.06, 0.30]), np.array([0.53, 0.34]), 0.080, 0.035, 0.0385
    d = b - a
    L = np.linalg.norm(d)
    base = math.atan2(d[1], d[0])
    k = math.acos((ra - rb) / L)
    pts = [a + ra * np.array([math.cos(t), math.sin(t)]) for t in np.linspace(base + k, base + 2 * math.pi - k, 60)]
    pts += [b + rb * np.array([math.cos(t), math.sin(t)]) for t in np.linspace(base - k, base + k, 30)]
    pts.append(pts[0])
    p = np.array(pts)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    n = int(s[-1] / 0.0127)
    q = np.stack([np.interp(np.arange(n + 1) * s[-1] / n, s, p[:, c]) for c in (0, 1)], axis=1)
    for i in range(n):
        c, e = (q[i] + q[i + 1]) / 2, q[i + 1] - q[i]
        w = math.atan2(e[1], e[0])
        rot = np.array([[1, 0, 0], [0, math.cos(w), math.sin(w)], [0, -math.sin(w), math.cos(w)]])
        m.tris(MATS["metal"], bk.cbox((x, c[1], c[0]), (0.0062 if i % 2 else 0.0042, 0.0074, 0.0142), 0.002, rot, 0), (0.17, 0.145, 0.115), 0)
    gear(m, (0, 0.30, 0.06), x, 0.080, 40, 0.0022, ALU)


def assemble(kind, fine):
    for key in RAW:
        setattr(tw, key, FINE.get(key, RAW[key]) if fine else RAW[key])
    m = Mesh()
    if kind == "roller":
        tw.scooter_frame(m)
        tw.scooter_fork(m)
        wheels, at = tw.scooter_wheel, ((0, 0.11, -0.46), (0, 0.11, 0.45))
    else:
        frame, fork = LOOKS[kind]
        tw.bike_frame(m, **frame)
        tw.bike_fork(m, **fork)
        tw.bike_crank(m)
        if fine:
            chain(m)
        wheels, at = tw.bike_wheel, ((0, 0.34, -0.53), (0, 0.34, 0.53))
    for rear in (False, True):
        w = Mesh()
        wheels(w, rear)
        m.extend(w, at[1 if rear else 0])
    prims = m.primitives()
    ba.occlusion(prims, 48 if fine else 24, 0.35)
    return prims, m.count()


def main():
    for kind in [a for a in sys.argv[1:] if not a.startswith("--")] or [*LOOKS, "roller"]:
        root = Node("Rad")
        n = []
        for i, fine in enumerate((True, False)):
            prims, count = assemble(kind, fine)
            root.add(Node(f"Stufe{i}", prims))
            n.append(count)
        wr = Writer()
        wr.compact = True
        print(f"  {kind}: {wr.write(OUT / f'rad_{kind}.glb', [root]) // 1024} KB, Dreiecke {n}")


if __name__ == "__main__":
    main()
