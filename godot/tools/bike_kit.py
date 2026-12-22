"""Gemeinsame Bauteile für Zweiräder (`build_two_wheelers.py`, `build_motorbike.py`): Reifen, Felgen, Scheiben, Platten, Gelenke.
Vorn ist -Z, y hoch, rechts +X. Kein Zufall."""
from __future__ import annotations

import math

import numpy as np

from car_kit import Mesh, catmull, facing, loft, revolve, triangulate, tube, unit
from glb import Material
from shapely.geometry import Polygon

MATS = {
    "paint": Material("paint", (1, 1, 1, 1), metallic=0.0, roughness=0.3),
    "plastic": Material("plastic", (1, 1, 1, 1), metallic=0.0, roughness=0.6),
    "gloss": Material("gloss", (1, 1, 1, 1), metallic=0.0, roughness=0.15),
    "rubber": Material("rubber", (1, 1, 1, 1), metallic=0.0, roughness=0.9),
    "metal": Material("metal", (1, 1, 1, 1), metallic=0.8, roughness=0.32),
    "light_front": Material("light_front", (1, 1, 1, 1), roughness=0.12, emissive=(1.0, 0.95, 0.8)),
    "light_rear": Material("light_rear", (1, 1, 1, 1), roughness=0.15, emissive=(1.0, 0.035, 0.02)),
}
BLACK = (0.030, 0.031, 0.034)
DARK = (0.07, 0.072, 0.078)
TYRE = (0.026, 0.026, 0.028)
STEEL = (0.62, 0.63, 0.65)
ALU = (0.42, 0.43, 0.45)
CHROME = (0.78, 0.79, 0.81)


def v3(*a):
    return np.array(a, np.float64)


def slab(points, x0, x1, bevel=0.01, back=True):
    """Platte aus einem Seitenriss `points` (z, y), von x0 bis x1, mit gebrochenen Kanten. Auch einspringende Formen.
    `back=False` lässt die Rückseite (bei x0) weg, wo sie niemand sieht."""
    p = [np.asarray(q, np.float64) for q in points]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1]))
    if area < 0:
        p = p[::-1]
    n = len(p)
    nrm = []
    for i in range(n):
        d = unit(p[(i + 1) % n] - p[i])
        nrm.append(np.array([d[1], -d[0]]))                       # außen bei Umlauf gegen den Uhrzeigersinn
    inner = []
    for i in range(n):
        a, b = nrm[i - 1], nrm[i]
        m = a + b
        inner.append(p[i] - m * bevel / max(float(m @ m) / 2, 0.35))
    b = min(bevel, abs(x1 - x0) * 0.45)
    lo, hi = min(x0, x1), max(x0, x1)
    rings = [(inner, lo), (p, lo + b), (p, hi - b), (inner, hi)]
    if not back:
        rings = [(p, lo), (p, hi - b), (inner, hi)] if b > 0 else [(p, lo), (p, hi)]
    elif b <= 0:
        rings = [(p, lo), (p, hi)]
    out = []
    for (r0, xa), (r1, xb) in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            want = v3((xa + xb - lo - hi) * 2 if b > 0 else 0, nrm[i][1], nrm[i][0])
            q = [v3(xa, r0[i][1], r0[i][0]), v3(xa, r0[j][1], r0[j][0]), v3(xb, r1[j][1], r1[j][0]), v3(xb, r1[i][1], r1[i][0])]
            out += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], want)
    pts, idx = triangulate(Polygon([tuple(q) for q in inner]))
    for t in idx:
        if back:
            out += facing([[v3(lo, pts[k][1], pts[k][0]) for k in t]], v3(-1, 0, 0))
        out += facing([[v3(hi, pts[k][1], pts[k][0]) for k in t]], v3(1, 0, 0))
    return out


def skin(sections, n=16, power=2.6, cap0=True, cap1=True):
    """Haut über Querschnitte (z, halbe Breite, y unten, y oben[, x Mitte]) als Superellipsen: Tank, Sitzbank, Heck."""
    rings = []
    for s in sections:
        z, w, lo, hi = s[:4]
        cx = s[4] if len(s) > 4 else 0.0
        r = []
        for k in range(n):
            a = 2 * math.pi * (k + 0.5) / n
            c, d = math.cos(a), math.sin(a)
            r.append((cx + w * math.copysign(abs(c) ** (2 / power), c), (lo + hi) / 2 + (hi - lo) / 2 * math.copysign(abs(d) ** (2 / power), d), z))
        rings.append(r)
    return loft(rings, cap0, cap1)


def smooth_sections(sections, n):
    """Mehr Querschnitte aus wenigen (Catmull-Rom über die Zahlen)."""
    return [tuple(p) for p in catmull([np.asarray(s, np.float64) for s in sections], n)]


def tyre(mesh, radius, width, rim, seg=28, round_=1.0, treads=0):
    """Reifen mit runder Lauffläche, Flankenlinie und (bei `treads`) Pfeilprofil."""
    h, w = radius - rim, width / 2
    prof = [(-w * 0.62, rim), (-w * 0.99, rim + h * 0.52), (-w * 0.72, radius - h * 0.17 * round_), (-w * 0.27, radius - h * 0.022 * round_)]
    prof += [(-x, r) for x, r in reversed(prof)]
    mesh.tris(MATS["rubber"], revolve(prof, seg), TYRE, 60)
    if treads:
        def at(x, a):
            t = abs(x) / w
            r = np.interp(t, [0, 0.27, 0.72], [radius - h * 0.022 * round_, radius - h * 0.022 * round_, radius - h * 0.17 * round_]) + 0.0009
            return v3(x, r * math.sin(a), r * math.cos(a))
        for k in range(treads):
            for s in (-1, 1):
                a = 2 * math.pi * (k + (0.5 if s > 0 else 0)) / treads
                da, wa = 0.34 * 2 * math.pi / treads * 1.6, 0.05 * 6.28 / treads * 1.6
                pts = [at(s * w * 0.10, a), at(s * w * 0.27, a + da * 0.35), at(s * w * 0.66, a + da)]
                pt2 = [at(s * w * 0.10, a + wa), at(s * w * 0.27, a + da * 0.35 + wa), at(s * w * 0.66, a + da + wa)]
                for i in range(2):
                    q = [pts[i], pts[i + 1], pt2[i + 1], pt2[i]]
                    out = sum(q) / 4 * v3(0, 1, 1)
                    mesh.tris(MATS["rubber"], facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], out), (0.008, 0.008, 0.009), 0)


def rim_band(mesh, rim, width, depth, color, seg=28, material="metal"):
    """Felgenring zwischen den Reifenflanken: Horn außen, zur Nabe hin gewölbt."""
    w = width / 2
    prof = [(w * 0.64, rim + 0.003), (w * 0.30, rim - depth), (-w * 0.30, rim - depth), (-w * 0.64, rim + 0.003)]
    mesh.tris(MATS[material], revolve(prof, seg), color, 50)


def hub(mesh, r, w, color, seg=12, material="metal", flange=0.0):
    prof = [(-w, r * 0.55), (-w * 0.6, r + flange)]
    if flange:
        prof += [(-w * 0.5, r + flange), (-w * 0.42, r)]
    prof += [(-x, q) for x, q in reversed(prof)]
    mesh.tris(MATS[material], revolve(prof, seg), color, 40)


def brake_disc(mesh, x, r0, r1, seg=22, holes=0, color=CHROME, carrier=None, side=1):
    """Bremsscheibe (Ring mit Kante) bei x, sichtbar von `side`; `holes` dunkle Bohrungen, `carrier`: Radius des dunklen Trägers innen."""
    t = 0.0025
    mesh.tris(MATS["metal"], revolve([(-t, r1), (t, r1), (t, r0)], seg, center=(x, 0, 0), side=side), color, 30)
    if carrier:
        mesh.tris(MATS["metal"], revolve([(t * 1.6, r0 + 0.007), (t * 1.6, carrier)], 10, center=(x, 0, 0), side=side), DARK, 30)
    for k in range(holes):
        a = 2 * math.pi * k / holes
        r = r0 + (r1 - r0) * (0.3 if k % 2 else 0.68)
        for s in (side,):
            c = v3(x + s * (t + 0.0006), r * math.sin(a), r * math.cos(a))
            e1, e2 = v3(0, math.sin(a), math.cos(a)) * 0.005, v3(0, math.cos(a), -math.sin(a)) * 0.005
            mesh.tris(MATS["metal"], facing([[c + e1, c + e2, c - e1], [c + e1, c - e1, c - e2]], v3(s, 0, 0)), BLACK, 0)


def disc_face(center, radius, direction, seg=14):
    """Runde Fläche mit Blick nach `direction` (Lampenglas, Zifferblatt)."""
    d = unit(direction)
    u = unit(np.cross(d, v3(1, 0, 0) if abs(d[0]) < 0.9 else v3(0, 1, 0)))
    w = np.cross(d, u)
    c = np.asarray(center, np.float64)
    r = [c + radius * (math.cos(2 * math.pi * k / seg) * u + math.sin(2 * math.pi * k / seg) * w) for k in range(seg)]
    return facing([[c + d * radius * 0.16, r[k], r[(k + 1) % seg]] for k in range(seg)], d)


def turned(profile, base, direction, seg=12):
    """Drehkörper mit freier Achse: Profil (Weg, Radius) ab `base` in `direction` (Lampentopf, Federbein, Deckel)."""
    d = unit(direction)
    path = [np.asarray(base, np.float64) + d * t for t, _ in profile]
    u = unit(np.cross(d, v3(1, 0, 0) if abs(d[0]) < 0.9 else v3(0, 1, 0)))
    w = np.cross(d, u)
    out = []
    ang = [2 * math.pi * k / seg for k in range(seg + 1)]
    ang[-1] = 0.0
    for i in range(len(profile) - 1):
        (t0, r0), (t1, r1) = profile[i], profile[i + 1]
        nt, nr = -(r1 - r0), t1 - t0
        for k in range(seg):
            e0, e1 = math.cos(ang[k]) * u + math.sin(ang[k]) * w, math.cos(ang[k + 1]) * u + math.sin(ang[k + 1]) * w
            want = d * nt + unit(e0 + e1) * nr
            q = [path[i] + e0 * r0, path[i + 1] + e0 * r1, path[i + 1] + e1 * r1, path[i] + e1 * r0]
            t = []
            if r1 > 1e-6:
                t.append([q[0], q[1], q[2]])
            if r0 > 1e-6:
                t.append([q[0], q[2], q[3]])
            out += facing(t, want)
    return out


def pipe(mesh, material, path, radius, color, sides=8, n=0, caps=True, angle=60):
    """Rohr, bei n > 0 weich durch die Punkte geführt."""
    p = [v3(*q) for q in path]
    mesh.tris(MATS[material], tube(catmull(p, n) if n else p, radius, sides, caps), color, angle)


def mirrored(tris):
    return [[v * v3(-1, 1, 1) for v in t][::-1] for t in tris]


def shifted(mesh, pivot):
    """Kopie des Meshes mit dem Drehpunkt im Ursprung."""
    m = Mesh()
    m.extend(mesh, tuple(-np.asarray(pivot, np.float64)))
    return m


def cbox(center, size, bevel=0.006, rot=None, axis=0):
    """Quader, dessen vier Kanten entlang `axis` gebrochen sind (28 Dreiecke): Gehäuse, Klemmen, Halter."""
    h = np.asarray(size, np.float64) / 2
    o1, o2 = (axis + 1) % 3, (axis + 2) % 3
    b = min(bevel, h[o1] * 0.9, h[o2] * 0.9)
    ring = [(-h[o1] + b, -h[o2]), (h[o1] - b, -h[o2]), (h[o1], -h[o2] + b), (h[o1], h[o2] - b), (h[o1] - b, h[o2]), (-h[o1] + b, h[o2]), (-h[o1], h[o2] - b), (-h[o1], -h[o2] + b)]
    r = np.eye(3) if rot is None else np.asarray(rot, np.float64)
    c = np.asarray(center, np.float64)
    ends = []
    for s in (-1, 1):
        e = []
        for a, d in ring:
            v = np.zeros(3)
            v[axis], v[o1], v[o2] = s * h[axis], a, d
            e.append(c + r @ v)
        ends.append(e)
    return loft(ends)
