"""Formen für die Gegenstände (`build_props.py`): Drehkörper, gerundete Quader, Rohre, Platten mit Fase, Blätter.

Jede Form bringt weiche Normalen mit (harte Kante erst über dem Grenzwinkel), dazu Farbe je Ecke; der Shader `prop.gdshader` liest beide.
Maße in Metern, y hoch, vorn ist +z, x nach rechts. Farben als "#rrggbb" oder linear als Tupel. Nur numpy, shapely, mapbox_earcut.
"""
from __future__ import annotations

import math

import mapbox_earcut as earcut
import numpy as np
from shapely.geometry import MultiPolygon, Polygon

from glb import Material, Node, Primitive, srgb_to_linear

MATERIALS = {
    "metal": dict(metallic=0.75, roughness=0.42),
    "chrome": dict(metallic=0.95, roughness=0.18),
    "plastic": dict(metallic=0.0, roughness=0.5),
    "paint": dict(metallic=0.1, roughness=0.38),
    "rubber": dict(metallic=0.0, roughness=0.92),
    "fabric": dict(metallic=0.0, roughness=0.95),
    "stone": dict(metallic=0.0, roughness=0.9),
    "wood": dict(metallic=0.0, roughness=0.72),
    "wood_up": dict(metallic=0.0, roughness=0.72),        # Holz mit Maserung senkrecht bzw. längs z (Beine, Pfosten, Bohlen)
    "grid": dict(metallic=0.0, roughness=0.42),           # Gittermatte: Drähte zeichnet `gitter.gdshader` aus UV (Meter)
    "print": dict(metallic=0.0, roughness=0.45),
    "light": dict(metallic=0.0, roughness=0.5, emissive=(1.0, 0.82, 0.55)),
}


def lin(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return tuple(float(v) for v in srgb_to_linear([int(c[i:i + 2], 16) for i in (0, 2, 4)]))
    return tuple(c)


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    """Drehung in Grad: erst Rollen um z, dann Neigen um x, dann Gieren um y."""
    y, p, r = (math.radians(v) for v in (yaw, pitch, roll))
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rx = np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
    rz = np.array([[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]])
    return ry @ rx @ rz


class Prop:
    def __init__(self, name):
        self.name = name
        self.parts = {}
        self.at = np.zeros(3)
        self.turn = np.eye(3)

    # ---------------------------------------------------------------- Sammeln
    def place(self, at=(0, 0, 0), turn=None):
        """Lage für alles Folgende (ohne Angabe zurück auf den Ursprung)."""
        self.at = np.asarray(at, float)
        self.turn = np.eye(3) if turn is None else turn
        return self

    def add(self, mat, pos, nrm, tri, color, uv=None):
        pos = np.asarray(pos, float).reshape(-1, 3)
        nrm = np.asarray(nrm, float).reshape(-1, 3)
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
        tri = np.asarray(tri, np.int64).reshape(-1, 3)
        a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
        g = np.cross(b - a, c - a)
        keep = np.linalg.norm(g, axis=1) > 1e-9
        tri, g = tri[keep], g[keep]
        flip = np.einsum("ij,ij->i", g, nrm[tri].sum(axis=1)) < 0
        tri[flip] = tri[flip][:, [0, 2, 1]]
        col = np.tile(lin(color), (len(pos), 1)) if isinstance(color, str) or np.ndim(color) == 1 else np.asarray(color, float)
        self.parts.setdefault(mat, []).append((pos @ self.turn.T + self.at, nrm @ self.turn.T, tri, col, uv))

    # ---------------------------------------------------------------- Formen
    def lathe(self, mat, prof, color, seg=20, crease=38, center=(0, 0, 0), axis="y", arc=None, shade=None):
        """Drehkörper aus (Radius, Höhe) von unten nach oben (außen); `crease` = Grenzwinkel für harte Kanten."""
        prof = [np.array(p, float) for p in prof]
        segn = []
        for p, q in zip(prof, prof[1:]):
            d = q - p
            n = np.array([d[1], -d[0]])
            segn.append(n / max(np.linalg.norm(n), 1e-9))
        rows = []                                  # je Abschnitt zwei Reihen (Punkt, Normale)
        lim = math.cos(math.radians(crease))
        for k, (p, q) in enumerate(zip(prof, prof[1:])):
            na = nb = segn[k]
            if k > 0 and float(segn[k] @ segn[k - 1]) > lim:
                na = segn[k] + segn[k - 1]
            if k < len(segn) - 1 and float(segn[k] @ segn[k + 1]) > lim:
                nb = segn[k] + segn[k + 1]
            rows.append((p, na, q, nb))
        a0, a1 = (0, 2 * math.pi) if arc is None else (math.radians(arc[0]), math.radians(arc[1]))
        ang = np.linspace(a0, a1, seg + 1)
        pos, nrm, tri = [], [], []
        for p, na, q, nb in rows:
            base = len(pos)
            for t in ang:
                s, c = math.sin(t), math.cos(t)
                for pt, n in ((p, na), (q, nb)):
                    pos.append((pt[0] * s, pt[1], pt[0] * c))
                    nrm.append((n[0] * s, n[1], n[0] * c))
            for i in range(seg):
                b = base + i * 2
                tri += [(b, b + 2, b + 3), (b, b + 3, b + 1)]
        pos, nrm = np.array(pos), np.array(nrm)
        if axis == "x":
            pos, nrm = pos[:, [1, 0, 2]], nrm[:, [1, 0, 2]]
        elif axis == "z":
            pos, nrm = pos[:, [0, 2, 1]], nrm[:, [0, 2, 1]]
        self.add(mat, pos + np.asarray(center, float), nrm, tri, color)

    def rbox(self, mat, c, size, color, bevel=0.01, n=1, turn=None, taper=None):
        """Quader mit runder Fase (n Stufen). `taper` = (fx, fz): Faktor auf die Breite oben."""
        h = np.asarray(size, float) / 2
        if n == 0:                                 # Kleinteil ohne Fase (12 Dreiecke)
            for ax in range(3):
                u, v = (ax + 1) % 3, (ax + 2) % 3
                for sg in (-1, 1):
                    q, d = np.zeros((4, 3)), np.zeros(3)
                    d[ax] = sg
                    q[:, ax] = sg * h[ax]
                    q[:, u] = np.array([-1, 1, 1, -1]) * h[u]
                    q[:, v] = np.array([-1, -1, 1, 1]) * h[v]
                    if turn is not None:
                        q, d = q @ turn.T, turn @ d
                    self.add(mat, q + np.asarray(c, float), [d] * 4, [(0, 1, 2), (0, 2, 3)], color)
            return
        b = min(bevel, h.min() * 0.98)
        inner = h - b
        an = [math.tan(math.radians(45.0 * k / n)) for k in range(n, 0, -1)]
        steps = [(-1, -v) for v in an] + [(-1, 0.0), (1, 0.0)] + [(1, v) for v in reversed(an)]
        m = len(steps)
        for ax in range(3):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            for sg in (-1, 1):
                pos, nrm, tri = [], [], []
                for su, tu in steps:
                    for sv, tv in steps:
                        d = np.zeros(3)
                        d[ax], d[u], d[v] = sg, tu, tv
                        d /= np.linalg.norm(d)
                        p = np.zeros(3)
                        p[ax], p[u], p[v] = sg * inner[ax], su * inner[u], sv * inner[v]
                        pos.append(p + d * b)
                        nrm.append(d)
                for i in range(m - 1):
                    for j in range(m - 1):
                        k = i * m + j
                        tri += [(k, k + m, k + m + 1), (k, k + m + 1, k + 1)]
                pos, nrm = np.array(pos), np.array(nrm)
                if taper is not None:
                    t = (pos[:, 1] + h[1]) / (2 * h[1])
                    pos[:, 0] *= 1 + (taper[0] - 1) * t
                    pos[:, 2] *= 1 + (taper[1] - 1) * t
                if turn is not None:
                    pos, nrm = pos @ turn.T, nrm @ turn.T
                self.add(mat, pos + np.asarray(c, float), nrm, tri, color)

    def tube(self, mat, path, r, color, sides=10, cap=True, flat=None):
        """Rohr entlang eines Weges (Radius fest oder je Punkt); `flat` staucht den Querschnitt in der zweiten Richtung."""
        p = np.asarray(path, float)
        rr = np.full(len(p), r) if np.isscalar(r) else np.asarray(r, float)
        t = np.gradient(p, axis=0)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        up = np.array([0, 1.0, 0]) if abs(t[0][1]) < 0.9 else np.array([0, 0, 1.0])
        u = np.cross(t[0], up)
        u /= np.linalg.norm(u)
        pos, nrm, tri = [], [], []
        for k in range(len(p)):
            u = u - t[k] * float(u @ t[k])
            u /= np.linalg.norm(u)
            w = np.cross(t[k], u)
            for i in range(sides):
                a = 2 * math.pi * i / sides
                d = u * math.cos(a) + w * math.sin(a) * (flat or 1.0)
                pos.append(p[k] + d * rr[k])
                nrm.append(u * math.cos(a) * (flat or 1.0) + w * math.sin(a))
        for k in range(len(p) - 1):
            for i in range(sides):
                a, b = k * sides + i, k * sides + (i + 1) % sides
                tri += [(a, b, b + sides), (a, b + sides, a + sides)]
        self.add(mat, pos, nrm, tri, color)
        if cap:
            for k, sg in ((0, -1), (len(p) - 1, 1)):
                ring = pos[k * sides:(k + 1) * sides]
                self.add(mat, [p[k]] + ring, [t[k] * sg] * (sides + 1), [(0, i + 1, (i + 1) % sides + 1) for i in range(sides)], color)

    def sheet(self, mat, poly, z, color, back=False):
        """Ebene Fläche aus einem Umriss in x/y bei z, schaut nach +z (`back`: nach −z)."""
        for q in poly.geoms if isinstance(poly, MultiPolygon) else [poly]:
            if q.is_empty or q.area < 1e-7:
                continue
            rings = [np.array(q.exterior.coords)[:-1]] + [np.array(h.coords)[:-1] for h in q.interiors]
            v = np.concatenate(rings)
            idx = earcut.triangulate_float64(v[:, :2].astype(np.float64), np.cumsum([len(r) for r in rings]).astype(np.uint32))
            self.add(mat, np.column_stack([v, np.full(len(v), z)]), [(0, 0, -1 if back else 1)] * len(v), idx, color)

    def plate(self, mat, poly, z0, z1, color, bevel=0.0, side=None, crease=35):
        """Platte aus einem Umriss (x/y) zwischen z0 und z1, auf Wunsch mit Fase vorn und hinten."""
        polys = list(poly.geoms) if isinstance(poly, MultiPolygon) else [poly]
        for q in polys:
            face = q.buffer(-bevel, join_style=2) if bevel else q
            self.sheet(mat, face, z1, color)
            self.sheet(mat, face, z0, color, back=True)
            for ring, sg in [(q.exterior, 1)] + [(h, -1) for h in q.interiors]:
                c = np.array(ring.coords)[:-1]
                if (ring.is_ccw) != (sg > 0):
                    c = c[::-1]
                e = np.roll(c, -1, axis=0) - c
                ln = np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)
                en = np.column_stack([e[:, 1], -e[:, 0]]) / ln
                lim = math.cos(math.radians(crease))
                m = len(c)
                vn = en + np.roll(en, 1, axis=0)
                vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
                miter = vn / np.maximum(np.einsum("ij,ij->i", vn, en)[:, None], 0.35)
                pos, nrm, tri = [], [], []
                bands = [(z0, 0.0 if not bevel else -bevel), (z0 + bevel, 0.0), (z1 - bevel, 0.0), (z1, -bevel)] if bevel else [(z0, 0.0), (z1, 0.0)]
                for i in range(m):
                    j = (i + 1) % m
                    na = vn[i] if float(en[i] @ en[i - 1]) > lim else en[i]
                    nb = vn[j] if float(en[i] @ en[j]) > lim else en[i]
                    for k in range(len(bands) - 1):
                        (za, oa), (zb, ob) = bands[k], bands[k + 1]
                        tilt = 0.0 if len(bands) == 2 or k == 1 else (-0.7 if k == 0 else 0.7)
                        b = len(pos)
                        for ix, n2 in ((i, na), (j, nb)):
                            for z, o in ((za, oa), (zb, ob)):
                                xy = c[ix] + miter[ix] * o
                                pos.append((xy[0], xy[1], z))
                                nrm.append((n2[0], n2[1], tilt))
                        tri += [(b, b + 2, b + 3), (b, b + 3, b + 1)]
                self.add(mat, pos, nrm, tri, side or color)

    def leaf(self, mat, base, tip, width, color, bend=0.0, side=None):
        """Ein gewölbtes Blatt mit Mittelrippe, von beiden Seiten sichtbar."""
        base, tip = np.asarray(base, float), np.asarray(tip, float)
        d = tip - base
        s = np.cross(d, (0, 1.0, 0)) if side is None else np.asarray(side, float)
        s = s / max(np.linalg.norm(s), 1e-9)
        up = np.cross(s, d)
        up /= max(np.linalg.norm(up), 1e-9)
        c = np.array(lin(color))
        rows = [(0.0, 0.25), (0.35, 1.0), (0.7, 0.75), (1.0, 0.0)]
        pos, col = [], []
        for t, w in rows:
            m = base + d * t + np.array([0, -bend * t * t, 0])
            for k in (-1, 0, 1):
                pos.append(m + s * width * 0.5 * w * k + up * (0.12 * width * abs(k) * w))
                col.append(c * (0.55 + 0.5 * t) * (0.86 if k == 0 else 1.0))
        tri = []
        for r in range(3):
            for k in range(2):
                a = r * 3 + k
                tri += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
        for sg in (1, -1):
            self.add(mat, np.array(pos) + up * sg * 0.0006, [up * sg + (0, 0.35, 0)] * len(pos), tri, np.array(col))

    # ---------------------------------------------------------------- Ausgabe
    def node(self, table=None):
        prims = []
        for m, items in self.parts.items():
            at = 0
            tri = []
            for p, _, t, _, _ in items:
                tri.append(t + at)
                at += len(p)
            prims.append(Primitive(Material(m, (1, 1, 1, 1), **(table or MATERIALS)[m]), np.concatenate([i[0] for i in items]), np.concatenate(tri),
                                   np.concatenate([i[1] for i in items]), np.concatenate([i[3] for i in items]),
                                   np.concatenate([i[4] for i in items]) if items[0][4] is not None else None))
        n = Node(self.name, prims)
        n.layered = True
        return n

    def stats(self):
        p = np.concatenate([i[0] for v in self.parts.values() for i in v])
        return sum(len(i[2]) for v in self.parts.values() for i in v), p.min(axis=0), p.max(axis=0)


def fillet(pts, n=6):
    """Weg aus (z, y, Radius) mit runden Ecken; der Radius am Anfang und Ende zählt nicht."""
    out = [np.array(pts[0][:2], float)]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        p, q, r, rad = np.array(a[:2], float), np.array(b[:2], float), np.array(c[:2], float), b[2]
        u, v = (p - q) / np.linalg.norm(p - q), (r - q) / np.linalg.norm(r - q)
        half = math.acos(float(np.clip(u @ v, -1, 1))) / 2
        d = rad / math.tan(half)
        mid = q + (u + v) / np.linalg.norm(u + v) * rad / math.sin(half)
        s, e = q + u * d - mid, q + v * d - mid
        a0, a1 = math.atan2(s[1], s[0]), math.atan2(e[1], e[0])
        a1 = a0 + (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        out += [mid + rad * np.array([math.cos(a0 + (a1 - a0) * k / n), math.sin(a0 + (a1 - a0) * k / n)]) for k in range(n + 1)]
    return np.array(out + [np.array(pts[-1][:2], float)])


def ring_pts(r, n, start=0.0):
    return [(r * math.cos(start + 2 * math.pi * k / n), r * math.sin(start + 2 * math.pi * k / n)) for k in range(n)]


def disc(r, n=24, c=(0, 0)):
    return Polygon([(c[0] + x, c[1] + y) for x, y in ring_pts(r, n)])


def rrect(w, h, r=0.02, c=(0, 0), q=3):
    b = Polygon([(-w / 2 + r, -h / 2 + r), (w / 2 - r, -h / 2 + r), (w / 2 - r, h / 2 - r), (-w / 2 + r, h / 2 - r)])
    b = b.buffer(r, quad_segs=q)
    return Polygon([(x + c[0], y + c[1]) for x, y in list(b.exterior.coords)[:-1]])


def arc3(c, r, a0, a1, n, plane="xy"):
    out = []
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n)
        u, v = r * math.cos(a), r * math.sin(a)
        out.append({"xy": (c[0] + u, c[1] + v, c[2]), "zy": (c[0], c[1] + v, c[2] + u), "xz": (c[0] + u, c[1], c[2] + v)}[plane])
    return out
