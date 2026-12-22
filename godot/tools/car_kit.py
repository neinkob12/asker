"""Werkzeuge für die Fahrzeug-Skripte (`build_cars.py`, `build_teamvan.py`, `build_firetruck.py`, `build_motorbike.py`, `build_two_wheelers.py`).

Zwei Ideen tragen alles:

* **Gerechnete Normalen.** `Mesh` sammelt Dreiecke je Material mit Normalen je Ecke. Kleinteile bekommen sie aus den Nachbarflächen
  (`Mesh.tris`: weich unter dem Grenzwinkel, sonst harte Kante), Blech aus seiner Flächenfunktion (`Patch`: Ableitung der Funktion).
  Beim Schreiben fallen gleiche Ecken zusammen.
* **Flächen als Funktion.** Blech ist eine glatte Funktion (a, b) -> Punkt, die nichts vom Gitter weiß. Leuchten, Grill, Fugen und Radläufe sind
  Vielecke in (a, b); `Patch.fill` schneidet sie mit dem Gitter (shapely) und hebt sie auf die Fläche. Nachbarfelder teilen ihre Ecken,
  und weil die Normalen aus der Funktion kommen, sieht man die Dreiecke im Lack nicht.

Vorn ist -Z, y hoch, rechts +X. Gerechnet wird die rechte Hälfte, `mirror=True` spiegelt sie. Kein Zufall, keine Dateien.
"""
from __future__ import annotations

import math

import mapbox_earcut as earcut
import numpy as np
from shapely import prepare
from shapely.geometry import LineString, MultiPolygon, Polygon, box
from shapely.ops import unary_union

from glb import Primitive

FLIP = np.array([-1.0, 1.0, 1.0])


def cross(a, b):
    return np.array([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]])


def lerp(a, b, t):
    return a + (b - a) * t


def smooth01(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def unit(v):
    v = np.asarray(v, np.float64)
    n = np.linalg.norm(v)
    return v / n if n > 1e-12 else v * 0.0


# ------------------------------------------------------------------ glatte Kurven
def pchip_slopes(x, y):
    """Steigungen der formtreuen kubischen Interpolation (kein Überschwingen); y darf Spalten haben: (n, …)."""
    x = np.asarray(x, np.float64)
    y = np.asarray(y, np.float64)
    h = np.diff(x)
    sh = (len(h),) + (1,) * (y.ndim - 1)
    d = np.diff(y, axis=0) / h.reshape(sh)
    m = np.zeros_like(y)
    if len(x) == 2:
        m[0] = m[1] = d[0]
        return m
    for k in range(1, len(x) - 1):
        w1, w2 = 2 * h[k] + h[k - 1], h[k] + 2 * h[k - 1]
        same = d[k - 1] * d[k] > 0
        with np.errstate(divide="ignore", invalid="ignore"):
            v = (w1 + w2) / (w1 / d[k - 1] + w2 / d[k])
        m[k] = np.where(same, v, 0.0)
    m[0] = d[0]
    m[-1] = d[-1]
    return m


def hermite(x, y, m, q):
    """Wert der Kurve an der Stelle q (Zahl); außerhalb linear weiter."""
    if q <= x[0]:
        return y[0] + m[0] * (q - x[0])
    if q >= x[-1]:
        return y[-1] + m[-1] * (q - x[-1])
    k = int(np.searchsorted(x, q) - 1)
    k = min(max(k, 0), len(x) - 2)
    h = x[k + 1] - x[k]
    t = (q - x[k]) / h
    t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * y[k] + (t3 - 2 * t2 + t) * h * m[k] + (3 * t2 - 2 * t3) * y[k + 1] + (t3 - t2) * h * m[k + 1]


class Curve:
    """Glatte Kurve y(x) durch Stützpunkte ohne Überschwingen."""

    def __init__(self, xs, ys):
        self.x = np.asarray(xs, np.float64)
        self.y = np.asarray(ys, np.float64)
        self.m = pchip_slopes(self.x, self.y)

    def __call__(self, q):
        return hermite(self.x, self.y, self.m, q)


def catmull(points, n=24):
    """Glatte Linie durch Punkte (Catmull-Rom, zentripetal), n Stücke je Abschnitt."""
    p = np.asarray(points, np.float64)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        t0 = 0.0
        t1 = t0 + max(np.linalg.norm(p1 - p0), 1e-6) ** 0.5
        t2 = t1 + max(np.linalg.norm(p2 - p1), 1e-6) ** 0.5
        t3 = t2 + max(np.linalg.norm(p3 - p2), 1e-6) ** 0.5
        for k in range(n):
            t = t1 + (t2 - t1) * k / n
            a1 = (t1 - t) / (t1 - t0) * p0 + (t - t0) / (t1 - t0) * p1
            a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
            a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
            b1 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
            b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
            out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    out.append(p[-2])
    return np.array(out)


# ------------------------------------------------------------------ Vielecke
def polys(g):
    """Alle Vielecke einer shapely-Form (leere und Splitter weg)."""
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g] if g.area > 1e-9 else []
    if hasattr(g, "geoms"):
        return [q for p in g.geoms for q in polys(p)]
    return []


def rounded(points, r, seg=2):
    """Vieleck mit runden Ecken (Radius r)."""
    p = Polygon(points).buffer(0)
    if r <= 0:
        return p
    q = p.buffer(-r, join_style=2).buffer(r, quad_segs=seg)
    return q if q.area > p.area * 0.9 else rounded(points, r * 0.5 if r > 0.004 else 0, seg)


def ring_area(r):
    x, y = r[:, 0], r[:, 1]
    return 0.5 * float(np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y))


def triangulate(poly):
    rings = [np.array(poly.exterior.coords)[:-1]] + [np.array(h.coords)[:-1] for h in poly.interiors]
    v = np.concatenate(rings)[:, :2]
    if len(rings) == 1 and len(v) == 3:
        return v, np.array([[0, 1, 2]])
    ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    return v, earcut.triangulate_float64(v.astype(np.float64), ends).reshape(-1, 3).astype(int)


class Mesh:
    """Sammelt Dreiecke je Material mit Normalen und Farben je Ecke."""

    def __init__(self):
        self.mats = {}

    def _slot(self, material):
        k = material.key()
        if k not in self.mats:
            self.mats[k] = {"m": material, "pos": [], "nrm": [], "col": []}
        return self.mats[k]

    def raw(self, material, pos, nrm, col, mirror=False):
        """pos/nrm: (N, 3, 3), Umlaufsinn schon richtig; col: Farbe oder (N, 3, 3)."""
        pos = np.asarray(pos, np.float64).reshape(-1, 3, 3)
        if len(pos) == 0:
            return
        nrm = np.asarray(nrm, np.float64).reshape(-1, 3, 3)
        c = np.asarray(col, np.float64)
        c = np.broadcast_to(c, pos.shape) if c.ndim == 1 else c.reshape(-1, 3, 3)
        s = self._slot(material)
        s["pos"].append(pos)
        s["nrm"].append(nrm)
        s["col"].append(c)
        if mirror:
            s["pos"].append((pos * FLIP)[:, ::-1])
            s["nrm"].append((nrm * FLIP)[:, ::-1])
            s["col"].append(c[:, ::-1])

    def tris(self, material, tris, color, angle=42.0, mirror=False):
        """Lose Dreiecke (Umlaufsinn richtig); Normalen weich, wo Nachbarflächen weniger als `angle` Grad auseinanderliegen."""
        t = np.asarray(tris, np.float64).reshape(-1, 3, 3)
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        ln = np.linalg.norm(n, axis=1)
        ok = ln > 1e-10
        t, n, ln = t[ok], n[ok], ln[ok]
        if len(t) == 0:
            return
        fn = n / ln[:, None]
        c = np.asarray(color, np.float64)
        if c.ndim > 1:
            c = c.reshape(-1, 3, 3)[ok]
        nrm = np.repeat(fn[:, None], 3, axis=1)
        if angle > 0:
            key = np.round(t.reshape(-1, 3) * 20000).astype(np.int64)
            _, inv = np.unique(key, axis=0, return_inverse=True)
            inv = inv.reshape(-1)
            order = np.argsort(inv, kind="stable")
            cuts = np.flatnonzero(np.diff(inv[order])) + 1
            lim = math.cos(math.radians(angle))
            face = np.repeat(np.arange(len(t)), 3)
            # Gewicht: Winkel an der Ecke
            w = np.zeros(len(t) * 3)
            for k in range(3):
                a, b = t[:, (k + 1) % 3] - t[:, k], t[:, (k + 2) % 3] - t[:, k]
                cs = np.einsum("ij,ij->i", a, b) / np.maximum(np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1), 1e-12)
                w[k::3] = np.arccos(np.clip(cs, -1, 1))
            flat = nrm.reshape(-1, 3)
            for grp in np.split(order, cuts):
                if len(grp) < 2:
                    continue
                f = fn[face[grp]]
                near = (f @ f.T) >= lim
                v = (near * w[grp][None, :]) @ f
                ln2 = np.linalg.norm(v, axis=1)
                good = ln2 > 1e-9
                flat[grp[good]] = v[good] / ln2[good][:, None]
        self.raw(material, t, nrm, c, mirror)

    def count(self):
        return sum(len(p) for s in self.mats.values() for p in s["pos"])

    def extend(self, other, offset=(0, 0, 0), swap=None):
        """Anderes Mesh verschoben übernehmen; `swap`: Material-Name -> Material (für die ferne Stufe)."""
        for s in other.mats.values():
            m = (swap or {}).get(s["m"].name, s["m"])
            d = self._slot(m)
            d["pos"] += [p + np.asarray(offset, np.float64) for p in s["pos"]]
            d["nrm"] += s["nrm"]
            d["col"] += s["col"]

    def bounds(self):
        p = np.concatenate([q.reshape(-1, 3) for s in self.mats.values() for q in s["pos"]])
        return p.min(axis=0), p.max(axis=0)

    def primitives(self):
        out = []
        for s in self.mats.values():
            pos = np.concatenate(s["pos"]).reshape(-1, 3)
            nrm = np.concatenate(s["nrm"]).reshape(-1, 3)
            col = np.concatenate(s["col"]).reshape(-1, 3)
            nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
            key = np.hstack([np.round(pos * 20000), np.round(nrm * 60), np.round(col * 200)]).astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            inv = inv.reshape(-1)
            rank = np.argsort(np.argsort(first))
            order = np.sort(first)
            idx = rank[inv].reshape(-1, 3)
            good = (idx[:, 0] != idx[:, 1]) & (idx[:, 1] != idx[:, 2]) & (idx[:, 0] != idx[:, 2])
            out.append(Primitive(s["m"], pos[order], idx[good].reshape(-1), nrm[order], np.clip(col[order], 0, 1)))
        return out


class Patch:
    """Glatte Fläche `f(a, b) -> Punkt` (rechte Hälfte) mit Gitterlinien `us`, `vs`. `out`: ungefähre Außenrichtung als Funktion oder Vektor.
    `creases`: b-Werte, an denen die Fläche einen Knick haben darf (harte Lichtkante). `shade(p) -> Farbe` für Lack ohne eigene Farbe."""

    def __init__(self, mesh, f, us, vs, out, creases=(), shade=None, mirror=True, step=0.004):
        self.mesh, self.f = mesh, f
        self.us, self.vs = np.asarray(us, np.float64), np.asarray(vs, np.float64)
        self.out = out if callable(out) else (lambda p, _v=np.asarray(out, np.float64): _v)
        self.creases = creases
        self.shade = shade
        self.mirror = mirror
        self.step = step
        self._cache = {}
        a, b = (0.1, 0.1)
        p, q = np.asarray(f(a + self.us[0], b + self.vs[0])), None
        self.flip = None
        self.cells = [(box(u0, v0, u1, v1), u0, v0, u1, v1) for u0, u1 in zip(self.us, self.us[1:]) for v0, v1 in zip(self.vs, self.vs[1:])]
        del p, q

    def normal(self, a, b, side_b=0.0):
        for c in self.creases:
            if abs(b - c) < 1e-5 and side_b != 0.0:
                b = c + math.copysign(self.step * 1.1, side_b)
        h = self.step
        k = (round(a, 5), round(b, 5))
        if k in self._cache:
            return self._cache[k]
        du = np.asarray(self.f(a + h, b)) - np.asarray(self.f(a - h, b))
        dv = np.asarray(self.f(a, b + h)) - np.asarray(self.f(a, b - h))
        p = np.asarray(self.f(a, b))
        n = cross(du, dv)
        if float(n @ self.out(p)) < 0:
            n = -n
        n = unit(n)
        if self.mirror and abs(p[0]) < 1e-5:
            n = unit(n * np.array([0.0, 1.0, 1.0]))
        self._cache[k] = n
        return n

    def lift(self, a, b, off=0.0, side_b=0.0):
        p = np.asarray(self.f(a, b), np.float64)
        return p + self.normal(a, b, side_b) * off if off else p

    def fill(self, material, region, color=None, off=0.0, plain=False, mirror=None):
        """Vieleck der Fläche mit Gitter schneiden und ausgeben. `plain`: ohne Gitter (kleine, fast ebene Felder)."""
        mirror = self.mirror if mirror is None else mirror
        P, N, C = [], [], []
        for poly in polys(region):
            prepare(poly)
            x0, y0, x1, y1 = poly.bounds
            pieces = []
            if plain:
                pieces = [poly]
            else:
                for cell, u0, v0, u1, v1 in self.cells:
                    if u1 <= x0 or u0 >= x1 or v1 <= y0 or v0 >= y1:
                        continue
                    if poly.contains(cell):
                        pieces.append(cell)
                    else:
                        pieces += polys(cell.intersection(poly))
            for q in pieces:
                v, idx = triangulate(q)
                mid = v[idx].mean(axis=1)
                for t, m in zip(idx, mid):
                    tri = v[t]
                    e, g = tri[1] - tri[0], tri[2] - tri[0]
                    if abs(e[0] * g[1] - e[1] * g[0]) < 2e-8:
                        continue
                    ps = [self.lift(x, y, off, m[1] - y) for x, y in tri]
                    ns = [self.normal(x, y, m[1] - y) for x, y in tri]
                    fn = cross(ps[1] - ps[0], ps[2] - ps[0])
                    if np.linalg.norm(fn) < 1e-9:
                        continue
                    if float(fn @ (ns[0] + ns[1] + ns[2])) < 0:
                        ps, ns = ps[::-1], ns[::-1]
                    P.append(ps)
                    N.append(ns)
                    if color is None:
                        C.append([self.shade(p) for p in ps])
        if P:
            self.mesh.raw(material, P, N, C if color is None else color, mirror)

    def outline(self, poly):
        """Ringe eines Vielecks, an den Gitterlinien geteilt (passt genau an die geschnittenen Nachbarfelder)."""
        rings = []
        for r in [poly.exterior, *poly.interiors]:
            c = np.array(r.coords)
            pts = []
            for a, b in zip(c, c[1:]):
                ts = [0.0]
                for lines, k in ((self.us, 0), (self.vs, 1)):
                    d = b[k] - a[k]
                    if abs(d) > 1e-9:
                        for g in lines:
                            t = (g - a[k]) / d
                            if 1e-6 < t < 1 - 1e-6:
                                ts.append(float(t))
                for t in sorted(ts):
                    pts.append(a + (b - a) * t)
            pts.append(c[-1])
            rings.append(np.array(pts))
        return rings

    def walls(self, material, region, depth, color, skip=None, mirror=None):
        """Wände eines eingelassenen Feldes von der Oberfläche bis `depth` darunter; `skip(a, b)` lässt Randstücke weg (z. B. an der Mitte)."""
        mirror = self.mirror if mirror is None else mirror
        out = []
        for poly in polys(region):
            for n, ring in enumerate(self.outline(poly)):
                ccw = ring_area(ring[:-1]) > 0
                inside_left = ccw == (n == 0)
                for a, b in zip(ring, ring[1:]):
                    if skip and skip(a, b):
                        continue
                    d = b - a
                    if np.linalg.norm(d) < 1e-7:
                        continue
                    into = np.array([-d[1], d[0]]) if inside_left else np.array([d[1], -d[0]])     # ins Feld hinein
                    m = (a + b) / 2
                    q = m + unit(into) * 0.003
                    want = np.asarray(self.f(*q)) - np.asarray(self.f(*m))
                    p0, p1 = self.lift(*a), self.lift(*b)
                    r0, r1 = self.lift(a[0], a[1], -depth), self.lift(b[0], b[1], -depth)
                    out += facing([[p0, p1, r1], [p0, r1, r0]], want)
        if out:
            self.mesh.tris(material, out, color, 50, mirror)

    def ribbon(self, material, path, width, color, off=0.0015, mirror=None, thick=0.0):
        """Schmales Band entlang von (a, b)-Punkten, `off` über der Fläche; `thick` > 0 gibt ihm Seitenflächen (Leiste)."""
        mirror = self.mirror if mirror is None else mirror
        path = [np.asarray(p, np.float64) for p in path]
        rails = []
        for i, p in enumerate(path):
            d = unit(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
            s = np.array([-d[1], d[0]]) * width / 2
            n = self.normal(*p)
            rails.append((self.lift(*(p - s), off), self.lift(*(p + s), off), n))
        P, N = [], []
        extra = []
        for (a0, a1, na), (b0, b1, nb) in zip(rails, rails[1:]):
            for t, nn in (([a0, b0, b1], [na, nb, nb]), ([a0, b1, a1], [na, nb, na])):
                if float(cross(t[1] - t[0], t[2] - t[0]) @ nn[0]) < 0:
                    t, nn = t[::-1], nn[::-1]
                P.append(t)
                N.append(nn)
            if thick:
                extra += facing([[a0, b0, b0 - nb * thick], [a0, b0 - nb * thick, a0 - na * thick]], a0 - a1)
                extra += facing([[a1, b1, b1 - nb * thick], [a1, b1 - nb * thick, a1 - na * thick]], a1 - a0)
        self.mesh.raw(material, P, N, color if color is not None else [[self.shade(p) for p in t] for t in P], mirror)
        if extra:
            self.mesh.tris(material, extra, color if color is not None else (0.8, 0.8, 0.8), 30, mirror)


def facing(tris, want):
    """Dreiecke so drehen, dass sie nach `want` zeigen."""
    out = []
    for t in tris:
        a, b, c = (np.asarray(v, np.float64) for v in t)
        if float(cross(b - a, c - a) @ np.asarray(want, np.float64)) < 0:
            b, c = c, b
        out.append([a, b, c])
    return out


def outward(tris, mid):
    """Dreiecke eines rundum konvexen Körpers nach außen drehen."""
    out = []
    for t in tris:
        t = [np.asarray(v, np.float64) for v in t]
        out += facing([t], sum(t) / 3 - np.asarray(mid, np.float64))
    return out


# ------------------------------------------------------------------ Kleinteile (geben Dreiecke zurück)
def loft(rings, cap0=True, cap1=True, closed=True):
    """Haut über gleich lange Ringe (Liste von Punktlisten). Der Umlaufsinn richtet sich nach der Lage: außen ist außen."""
    rings = [np.asarray(r, np.float64) for r in rings]
    n = len(rings[0])
    out = []
    mids = [r.mean(axis=0) for r in rings]
    for (a, ma), (b, mb) in zip(zip(rings, mids), zip(rings[1:], mids[1:])):
        for k in range(n if closed else n - 1):
            j = (k + 1) % n
            quad = [a[k], a[j], b[j], b[k]]
            want = sum(quad) / 4 - (ma + mb) / 2
            axis = unit(mb - ma)
            want = want - axis * float(want @ axis) if np.linalg.norm(mb - ma) > 1e-6 else want
            if np.linalg.norm(want) < 1e-9:
                want = sum(quad) / 4 - (ma + mb) / 2
            out += facing([[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]], want)
    for on, r, m, d in ((cap0, rings[0], mids[0], mids[0] - mids[1]), (cap1, rings[-1], mids[-1], mids[-1] - mids[-2])):
        if on:
            for k in range(1, n - 1):
                out += facing([[r[0], r[k], r[k + 1]]], d)
    return out


def tube(path, radius, sides=6, caps=True):
    """Rohr entlang von Punkten; `radius` Zahl oder je Punkt."""
    p = [np.asarray(v, np.float64) for v in path]
    rad = [radius] * len(p) if np.isscalar(radius) else list(radius)
    ref = None
    rings = []
    for i, q in enumerate(p):
        d = unit(unit(p[min(i + 1, len(p) - 1)] - q) + unit(q - p[max(i - 1, 0)]))
        if ref is None:
            ref = np.array([0, 1.0, 0]) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])
        u = unit(np.cross(d, ref))
        v = np.cross(u, d)
        ref = v
        rings.append([q + rad[i] * (math.cos(2 * math.pi * k / sides) * u + math.sin(2 * math.pi * k / sides) * v) for k in range(sides)])
    return loft(rings, caps, caps)


def rbox(center, size, bevel=0.01, rot=None):
    """Quader mit gebrochenen Kanten (44 Dreiecke), `rot` 3×3-Drehung."""
    c = np.asarray(center, np.float64)
    h = np.asarray(size, np.float64) / 2
    b = min(bevel, float(h.min()) * 0.98)
    pts = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                s = np.array([sx, sy, sz])
                for ax in range(3):
                    v = h - b
                    v[ax] = h[ax]
                    pts[(sx, sy, sz, ax)] = s * v
    out = []
    for ax in range(3):
        o1, o2 = (ax + 1) % 3, (ax + 2) % 3
        for sg in (-1, 1):
            q = []
            for a, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                s = [0, 0, 0]
                s[ax], s[o1], s[o2] = sg, a, d
                q.append(pts[(*s, ax)])
            out += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        for a in (-1, 1):                          # Kanten entlang der Achse ax
            for d in (-1, 1):
                s0, s1 = [0, 0, 0], [0, 0, 0]
                s0[ax], s1[ax] = -1, 1
                s0[o1] = s1[o1] = a
                s0[o2] = s1[o2] = d
                q = [pts[(*s0, o1)], pts[(*s1, o1)], pts[(*s1, o2)], pts[(*s0, o2)]]
                out += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                out.append([pts[(sx, sy, sz, ax)] for ax in range(3)])
    out = outward(out, (0, 0, 0))
    r = np.eye(3) if rot is None else np.asarray(rot, np.float64)
    return [[c + r @ v for v in t] for t in out]


def plain_box(center, size, rot=None):
    """Quader mit 12 Dreiecken."""
    c = np.asarray(center, np.float64)
    h = np.asarray(size, np.float64) / 2
    out = []
    for ax in range(3):
        o1, o2 = (ax + 1) % 3, (ax + 2) % 3
        for sg in (-1, 1):
            q = []
            for a, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v = np.zeros(3)
                v[ax], v[o1], v[o2] = sg * h[ax], a * h[o1], d * h[o2]
                q.append(v)
            out += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    out = outward(out, (0, 0, 0))
    r = np.eye(3) if rot is None else np.asarray(rot, np.float64)
    return [[c + r @ v for v in t] for t in out]


def revolve(profile, seg, axis="x", center=(0, 0, 0), side=1.0, a0=0.0, a1=2 * math.pi, inward=False):
    """Drehkörper um die Achse x (Profil (x, Radius)); `side` spiegelt x. Das Profil läuft so, dass außen links davon liegt, `inward` dreht um."""
    c = np.asarray(center, np.float64)
    full = abs(a1 - a0 - 2 * math.pi) < 1e-9
    ang = [a0 + (a1 - a0) * k / seg for k in range(seg + 1)]
    if full:
        ang[-1] = ang[0]

    def pt(x, r, a):
        v = np.array([side * x, math.sin(a) * r, math.cos(a) * r])
        if axis == "y":
            v = np.array([v[1], v[0], v[2]])
        elif axis == "z":
            v = np.array([v[1], v[2], v[0]])
        return c + v

    out = []
    for (x0, r0), (x1, r1) in zip(profile, profile[1:]):
        nx, nr = -(r1 - r0), (x1 - x0)                                   # links vom Weg in der (x, r)-Ebene
        if inward:
            nx, nr = -nx, -nr
        for k in range(seg):
            b0, b1 = ang[k], ang[k + 1]
            bm = a0 + (a1 - a0) * (k + 0.5) / seg
            want = pt(nx, nr, bm) - c if True else None
            q = [pt(x0, r0, b0), pt(x1, r1, b0), pt(x1, r1, b1), pt(x0, r0, b1)]
            t = []
            if r1 > 1e-6:
                t.append([q[0], q[1], q[2]])
            if r0 > 1e-6:
                t.append([q[0], q[2], q[3]])
            out += facing(t, want)
    return out


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], np.float64)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], np.float64)


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], np.float64)


__all__ = ["Curve", "LineString", "Mesh", "MultiPolygon", "Patch", "Polygon", "box", "catmull", "facing", "hermite", "lerp", "loft", "outward",
           "pchip_slopes", "plain_box", "polys", "rbox", "revolve", "rot_x", "rot_y", "rot_z", "rounded", "smooth01", "triangulate", "tube", "unary_union", "unit"]
