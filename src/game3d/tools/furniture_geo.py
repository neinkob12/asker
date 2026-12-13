"""Werkzeugkasten für die Straßenmöbel (Auftrag 53): Grundformen in bmesh, Detailstufen, Export für den Browser.

Alle Maße sind Meter in den Achsen der Szene (X Osten, Y oben, Z Süden), so wie die Möbel im Spiel stehen. Erst beim
Anlegen der Blender-Objekte wird das Modell um 90 Grad gekippt (Blender: Z oben). Jedes Teil bekommt Material, Farbe,
Tönung (die Farbe kommt beim Aufstellen) und bei bedruckten Flächen einen Platz (slot) für den Druck-Atlas.

Detailstufen: g.lod ist 0 (nah, alles), 1 (ab ca. 25 m: ohne Schrauben und Rippen), 2 (ab ca. 60 m: grobe Form) oder 3
(ab ca. 120 m: Silhouette). Ein Modell baut sich für jede Stufe neu; Flächenzahlen (g.n), Rundungen (g.bev) und
Kleinteile (g.L0 / g.L1 / g.L2) richten sich nach der Stufe.
"""

from __future__ import annotations

import base64
import math
import struct
import zlib
from contextlib import contextmanager

import bpy  # zuerst: bringt bmesh und mathutils mit
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

MATERIALS = ["metal", "paint", "glass", "wood", "plastic", "rubber", "light", "fabric", "stone", "print"]
MAT_INDEX = {m: i for i, m in enumerate(MATERIALS)}
SHARP_ANGLE = math.radians(52)


def hexrgb(h: int) -> tuple[float, float, float]:
    return ((h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255)


def s2l(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def V(x=0.0, y=0.0, z=0.0) -> Vector:
    return Vector((x, y, z))


def Tm(x=0.0, y=0.0, z=0.0, ry=0.0, rx=0.0, rz=0.0, s=1.0) -> Matrix:
    """Verschieben, Drehen (erst um Z, dann X, dann Y) und gleichmäßig Skalieren."""
    rot = Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(rz, 4, "Z")
    return Matrix.Translation((x, y, z)) @ rot @ Matrix.Scale(s, 4)


def bez(p0, p1, p2, p3, n=8):
    """Kubische Bézierkurve als Punktliste (n+1 Punkte)."""
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(u * u * u * Vector(p0) + 3 * u * u * t * Vector(p1) + 3 * u * t * t * Vector(p2) + t * t * t * Vector(p3))
    return out


def quad_bez(p0, p1, p2, n=6):
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(u * u * Vector(p0) + 2 * u * t * Vector(p1) + t * t * Vector(p2))
    return out


def rounded_path(points, radius, n=4):
    """Rundet die Ecken eines Linienzugs (Radius = Abstand vom Eckpunkt, an dem die Kurve beginnt)."""
    pts = [Vector(p) for p in points]
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        r = min(radius, (b - a).length * 0.49, (c - b).length * 0.49)
        p0 = b + (a - b).normalized() * r
        p2 = b + (c - b).normalized() * r
        out.extend(quad_bez(p0, b, p2, n))
    out.append(pts[-1])
    return out


def arc_points(cx, cy, cz, r, a0, a1, n, plane="xy"):
    """Punkte auf einem Kreisbogen; Ebene xy (Achse z), zy (Achse x) oder xz (Achse y)."""
    out = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        c, s = math.cos(a) * r, math.sin(a) * r
        if plane == "xy":
            out.append(V(cx + c, cy + s, cz))
        elif plane == "zy":
            out.append(V(cx, cy + s, cz + c))
        else:
            out.append(V(cx + c, cy, cz + s))
    return out


class Geo:
    """Ein Modell in einer Detailstufe."""

    def __init__(self, lod: int, name: str = "model"):
        self.lod = lod
        self.name = name
        self.bm = bmesh.new()
        self.kept: list = []
        self.layers_color = self.bm.loops.layers.float_color.new("col")
        self.layers_uv = self.bm.loops.layers.uv.new("uv")
        self.f_mat = self.bm.faces.layers.int.new("mat")
        self.f_tint = self.bm.faces.layers.int.new("tint")
        self.f_slot = self.bm.faces.layers.int.new("slot")
        self.f_shade = self.bm.faces.layers.int.new("noshade")
        self.slots: list[str] = []
        self.stack: list[Matrix] = [Matrix.Identity(4)]
        self.shade_off = False

    # ------------------------------------------------------------------------------------------ Stufen
    @property
    def L0(self) -> bool:  # nah
        return self.lod == 0

    @property
    def L1(self) -> bool:  # bis mittlere Nähe
        return self.lod <= 1

    @property
    def L2(self) -> bool:  # bis ferne Form
        return self.lod <= 2

    def n(self, sides: int, floor: int = 4) -> int:
        """Anzahl Seiten je Stufe."""
        k = (1.0, 0.62, 0.42, 0.3)[self.lod]
        return max(floor, int(round(sides * k)))

    def bev(self, seg: int) -> int:
        """Segmente einer Fase je Stufe (0 = keine)."""
        return (seg, 1 if seg > 0 else 0, 0, 0)[self.lod]

    # ----------------------------------------------------------------------------------- Transformationen
    @contextmanager
    def at(self, *args, **kw):
        m = args[0] if args and isinstance(args[0], Matrix) else Tm(*args, **kw)
        self.stack.append(self.stack[-1] @ m)
        try:
            yield
        finally:
            self.stack.pop()

    @contextmanager
    def flat_light(self):
        """Ohne Schattierung (leuchtende Teile)."""
        old = self.shade_off
        self.shade_off = True
        try:
            yield
        finally:
            self.shade_off = old

    # ---------------------------------------------------------------------------------------------- Kern
    def _slot(self, name: str | None) -> int:
        if name is None:
            return 0
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name) + 1

    def _emit(self, verts, faces, mat, color, tint=False, slot=None, smooth=True, uvs=None, bevel=0.0, seg=1, xf=None, keep=False):
        """Fügt Eckpunkte und Flächen (Listen von Indizes, Umlaufsinn gegen den Uhrzeiger von außen) hinzu."""
        if mat == "light":
            smooth = True
        bm = self.bm
        m = self.stack[-1] @ (xf if xf is not None else Matrix.Identity(4))
        if bevel > 0 and seg > 0:
            tmp = bmesh.new()
            tv = [tmp.verts.new(v) for v in verts]
            for f in faces:
                tmp.faces.new([tv[i] for i in f])
            bmesh.ops.remove_doubles(tmp, verts=tmp.verts[:], dist=1e-5)
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
            edges = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(35)]
            res = bmesh.ops.bevel(tmp, geom=edges, offset=bevel, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
            del res
            tmp.verts.ensure_lookup_table()
            verts2 = [v.co.copy() for v in tmp.verts]
            index = {v: i for i, v in enumerate(tmp.verts)}
            faces2 = [[index[v] for v in f.verts] for f in tmp.faces]
            tmp.free()
            verts, faces, uvs = verts2, faces2, None
        nv = [bm.verts.new(m @ Vector(v)) for v in verts]
        slot_i = self._slot(slot)
        r, g, b = hexrgb(color)
        col = (s2l(r), s2l(g), s2l(b), 1.0)
        for fi, f in enumerate(faces):
            try:
                face = bm.faces.new([nv[i] for i in f])
            except ValueError:
                continue
            face.smooth = smooth
            if keep:
                face.normal_update()
                self.kept.append((face, face.normal.copy()))
            face[self.f_mat] = MAT_INDEX[mat]
            face[self.f_tint] = 1 if tint else 0
            face[self.f_slot] = slot_i
            face[self.f_shade] = 1 if (self.shade_off or mat == "light") else 0
            for li, loop in enumerate(face.loops):
                loop[self.layers_color] = col
                if uvs is not None:
                    loop[self.layers_uv].uv = uvs[fi][li]

    # -------------------------------------------------------------------------------------- Grundformen
    def box(self, x, y, z, w, h, d, mat, color, bevel=0.0, seg=2, tint=False, slot=None, ry=0.0, rx=0.0, rz=0.0, smooth=True):
        """Quader mit Mitte (x, y, z), Größe w (X) × h (Y) × d (Z), optional mit Fase."""
        hw, hh, hd = w / 2, h / 2, d / 2
        v = [(-hw, -hh, -hd), (hw, -hh, -hd), (hw, hh, -hd), (-hw, hh, -hd), (-hw, -hh, hd), (hw, -hh, hd), (hw, hh, hd), (-hw, hh, hd)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 4, 7, 3), (1, 2, 6, 5), (0, 1, 5, 4), (3, 7, 6, 2)]
        seg = self.bev(seg)
        self._emit(v, f, mat, color, tint, slot, smooth=smooth if bevel == 0 or seg == 0 else True,
                   bevel=bevel if seg > 0 else 0, seg=seg, xf=Tm(x, y, z, ry, rx, rz))

    def taper(self, x, y0, y1, z, w0, d0, w1, d1, mat, color, bevel=0.0, seg=2, tint=False, slot=None, ry=0.0, smooth=True):
        """Quader, der sich von unten (w0 × d0) nach oben (w1 × d1) verjüngt; Mitte bei (x, z)."""
        a, b, c, d = w0 / 2, d0 / 2, w1 / 2, d1 / 2
        v = [(-a, y0, -b), (a, y0, -b), (c, y1, -d), (-c, y1, -d), (-a, y0, b), (a, y0, b), (c, y1, d), (-c, y1, d)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 4, 7, 3), (1, 2, 6, 5), (0, 1, 5, 4), (3, 7, 6, 2)]
        seg = self.bev(seg)
        self._emit(v, f, mat, color, tint, slot, smooth=smooth if bevel == 0 or seg == 0 else True,
                   bevel=bevel if seg > 0 else 0, seg=seg, xf=Tm(x, 0, z, ry))

    def leaf(self, base, direction, length, width, droop, mat, color, tint=False):
        """Ein Blatt (Drachenviereck, von beiden Seiten sichtbar) von base in Richtung direction."""
        base = Vector(base)
        d = Vector(direction).normalized()
        side = d.cross(Vector((0, 1, 0)))
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        side.normalize()
        mid = base + d * (length * 0.42) + Vector((0, 0.02, 0))
        tip = base + d * length + Vector((0, -droop, 0))
        self.quad(base, mid + side * width, tip, mid - side * width, mat, color, tint=tint, both=True, smooth=False)

    def lathe(self, profile, sides, mat, color, x=0.0, y=0.0, z=0.0, tint=False, slot=None, caps=True, smooth=True,
              xf=None, ry=0.0, rx=0.0, rz=0.0, uv=False):
        """Drehkörper um die Hochachse: profile = [(Radius, Höhe), …] von unten nach oben. Radius 0 = Spitze."""
        sides = max(3, sides)
        rings = []
        verts = []
        for r, hy in profile:
            if r < 1e-6:
                verts.append((0.0, hy, 0.0))
                rings.append([len(verts) - 1] * sides)
            else:
                ring = []
                for k in range(sides):
                    a = k / sides * math.tau
                    verts.append((r * math.cos(a), hy, r * math.sin(a)))
                    ring.append(len(verts) - 1)
                rings.append(ring)
        h0, h1 = profile[0][1], profile[-1][1]
        span = (h1 - h0) or 1.0
        faces = []
        uvs = []
        for j in range(len(profile) - 1):
            r0, r1 = profile[j][0], profile[j + 1][0]
            v0, v1 = (profile[j][1] - h0) / span, (profile[j + 1][1] - h0) / span
            for k in range(sides):
                k2 = (k + 1) % sides
                a, d, c, b = rings[j][k], rings[j + 1][k], rings[j + 1][k2], rings[j][k2]
                ua, ub = 1 - k / sides, 1 - (k + 1) / sides
                if r0 < 1e-6 and r1 < 1e-6:
                    continue
                if r0 < 1e-6:
                    faces.append([a, d, c])
                    uvs.append([(ua, v0), (ua, v1), (ub, v1)])
                elif r1 < 1e-6:
                    faces.append([a, d, b])
                    uvs.append([(ua, v0), (ua, v1), (ub, v0)])
                else:
                    faces.append([a, d, c, b])
                    uvs.append([(ua, v0), (ua, v1), (ub, v1), (ub, v0)])
        if caps:
            if profile[0][0] > 1e-6:
                faces.append(list(rings[0]))
                uvs.append([(0.0, 0.0)] * sides)
            if profile[-1][0] > 1e-6:
                faces.append(list(reversed(rings[-1])))
                uvs.append([(0.0, 0.0)] * sides)
        self._emit(verts, faces, mat, color, tint, slot, smooth=smooth, uvs=uvs if uv else None,
                   xf=(xf if xf is not None else Tm(x, y, z, ry, rx, rz)))

    def cyl(self, a, b, r0, r1, sides, mat, color, tint=False, slot=None, caps=True, smooth=True):
        """Zylinder oder Kegelstumpf von a (Radius r0) nach b (Radius r1)."""
        a, b = Vector(a), Vector(b)
        axis = b - a
        length = axis.length
        if length < 1e-6:
            return
        q = Vector((0, 1, 0)).rotation_difference(axis.normalized())
        xf = Matrix.Translation(a) @ q.to_matrix().to_4x4()
        self.lathe([(r0, 0.0), (r1, length)], sides, mat, color, tint=tint, slot=slot, caps=caps, smooth=smooth, xf=xf)

    def post(self, x, y0, y1, r0, r1, sides, mat, color, z=0.0, **kw):
        self.cyl((x, y0, z), (x, y1, z), r0, r1, sides, mat, color, **kw)

    def sphere(self, x, y, z, rx, ry, rz, sides, rings, mat, color, tint=False, smooth=True, cut=None):
        """Ellipsoid; cut = (von, bis) Winkel in Grad vom Südpol (-90) bis Nordpol (90), etwa (0, 90) für eine Kuppel."""
        a0, a1 = (-90, 90) if cut is None else cut
        prof = []
        for i in range(rings + 1):
            a = math.radians(a0 + (a1 - a0) * i / rings)
            prof.append((rx * math.cos(a) if abs(math.cos(a)) > 1e-6 else 0.0, ry * math.sin(a)))
        if rx != rz:
            # elliptisch in der Draufsicht: Skalieren
            self.lathe([(p[0], p[1]) for p in prof], sides, mat, color, tint=tint, smooth=smooth,
                       xf=Matrix.Translation((x, y, z)) @ Matrix.Diagonal((1.0, 1.0, rz / rx, 1.0)), caps=cut is not None)
        else:
            self.lathe(prof, sides, mat, color, x=x, y=y, z=z, tint=tint, smooth=smooth, caps=cut is not None)

    def tube(self, points, radius, sides, mat, color, tint=False, slot=None, closed=False, caps=True, smooth=True, up=None):
        """Röhre entlang eines Linienzugs (radius: Zahl oder Liste je Punkt)."""
        pts = [Vector(p) for p in points]
        # doppelte Punkte entfernen
        keep = [pts[0]]
        rad_in = radius if isinstance(radius, (list, tuple)) else [radius] * len(pts)
        rads = [rad_in[0]]
        for p, r in zip(pts[1:], rad_in[1:]):
            if (p - keep[-1]).length > 1e-5:
                keep.append(p)
                rads.append(r)
        pts, rads = keep, rads
        if len(pts) < 2:
            return
        sides = max(3, sides)
        tangents = []
        n = len(pts)
        for i in range(n):
            if closed:
                t = (pts[(i + 1) % n] - pts[(i - 1) % n])
            elif i == 0:
                t = pts[1] - pts[0]
            elif i == n - 1:
                t = pts[-1] - pts[-2]
            else:
                t = pts[i + 1] - pts[i - 1]
            tangents.append(t.normalized())
        # Paralleltransport der Querschnitts-Achsen
        t0 = tangents[0]
        ref = Vector(up) if up is not None else (Vector((0, 1, 0)) if abs(t0.y) < 0.9 else Vector((1, 0, 0)))
        u = (ref - t0 * ref.dot(t0)).normalized()
        frames = []
        for i in range(n):
            t = tangents[i]
            if i > 0:
                u = (u - t * u.dot(t))
                if u.length < 1e-6:
                    u = t.orthogonal()
                u = u.normalized()
            v = t.cross(u)  # u × v = t  ->  v = t × u
            frames.append((u.copy(), v.copy()))
        verts = []
        rings = []
        for i in range(n):
            u_, v_ = frames[i]
            ring = []
            for k in range(sides):
                a = k / sides * math.tau
                verts.append(pts[i] + (u_ * math.cos(a) + v_ * math.sin(a)) * rads[i])
                ring.append(len(verts) - 1)
            rings.append(ring)
        faces = []
        last = n if closed else n - 1
        for i in range(last):
            j = (i + 1) % n
            for k in range(sides):
                k2 = (k + 1) % sides
                faces.append([rings[i][k], rings[i][k2], rings[j][k2], rings[j][k]])
        if caps and not closed:
            faces.append(list(reversed(rings[0])))
            faces.append(list(rings[-1]))
        self._emit(verts, faces, mat, color, tint, slot, smooth=smooth)

    def ring(self, x, y, z, R, r, major, minor, mat, color, axis="z", tint=False, smooth=True):
        """Torus (Reifen) um die Achse x, y oder z."""
        pts = []
        for i in range(major):
            a = i / major * math.tau
            c, s = math.cos(a) * R, math.sin(a) * R
            if axis == "z":
                pts.append(V(x + c, y + s, z))
            elif axis == "x":
                pts.append(V(x, y + c, z + s))
            else:
                pts.append(V(x + c, y, z + s))
        self.tube(pts, r, minor, mat, color, tint=tint, closed=True, smooth=smooth, up={"z": (0, 0, 1), "x": (1, 0, 0), "y": (0, 1, 0)}[axis])

    def prism(self, poly, plane, z0, z1, mat, color, tint=False, slot=None, bevel=0.0, seg=1, smooth=False, ry=0.0, rx=0.0, rz=0.0, x=0.0, y=0.0, z=0.0):
        """Ebenes Vieleck (Punkte (u, v)) ausgezogen von z0 bis z1. plane: 'xy' (Tiefe Z), 'zy' (Tiefe X), 'xz' (Tiefe Y)."""
        pts = [(float(a), float(b)) for a, b in poly]
        area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
        if area < 0:
            pts.reverse()

        def at(p, d):
            u, v = p
            if plane == "xy":
                return (u, v, d)
            if plane == "zy":
                return (d, v, u)
            return (u, d, v)

        n = len(pts)
        verts = [at(p, z0) for p in pts] + [at(p, z1) for p in pts]
        # Seitenflächen und Deckel; Umlauf je Ebene so, dass die Normalen nach außen zeigen
        flip = plane == "xy"  # (u,v,d) ist rechtshändig für xy; zy und xz sind linkshändig
        flip = {"xy": False, "zy": True, "xz": True}[plane]
        faces = []
        for i in range(n):
            j = (i + 1) % n
            faces.append([i, j, n + j, n + i])
        bottom = list(reversed(range(n)))
        top = [n + i for i in range(n)]
        faces.append(bottom)
        faces.append(top)
        if flip:
            faces = [list(reversed(f)) for f in faces]
        seg = self.bev(seg)
        self._emit(verts, faces, mat, color, tint, slot, smooth=smooth if bevel == 0 or seg == 0 else True,
                   bevel=bevel if seg > 0 else 0, seg=seg, xf=Tm(x, y, z, ry, rx, rz))

    def skin(self, rings, mat, color, tint=False, both=True, smooth=True, closed=True):
        """Fläche über mehrere Ringe (Listen von Punkten, gleich viele je Ring; ein Ring mit nur einem Punkt = Spitze)."""
        verts = []
        idx = []
        for ring in rings:
            ids = []
            for p in ring:
                verts.append(tuple(p))
                ids.append(len(verts) - 1)
            idx.append(ids)
        n = max(len(r) for r in idx)
        faces = []
        for i in range(len(idx) - 1):
            a, b = idx[i], idx[i + 1]
            for k in range(n if closed else n - 1):
                k2 = (k + 1) % n
                pa = [a[k % len(a)], a[k2 % len(a)]]
                pb = [b[k % len(b)], b[k2 % len(b)]]
                quad = [pa[0], pb[0], pb[1], pa[1]]
                dedup = []
                for q in quad:
                    if q not in dedup:
                        dedup.append(q)
                if len(dedup) >= 3:
                    faces.append(dedup)
                    if both:
                        faces.append(list(reversed(dedup)))
        self._emit(verts, faces, mat, color, tint, None, smooth=smooth)

    def quad(self, p0, p1, p2, p3, mat, color, tint=False, slot=None, both=False, smooth=True, uv=None):
        """Einzelne Fläche (gegen den Uhrzeiger von der Vorderseite gesehen); both = auch von hinten sichtbar."""
        verts = [p0, p1, p2, p3]
        uvs = uv or [(0, 0), (1, 0), (1, 1), (0, 1)]
        faces = [[0, 1, 2, 3]]
        uvl = [uvs]
        if both:
            faces.append([3, 2, 1, 0])
            uvl.append(list(reversed(uvs)))
        self._emit(verts, faces, mat, color, tint, slot, smooth=smooth, uvs=uvl, keep=True)

    def disc(self, x, y, z, r, sides, mat, color, normal="z", flip=False, tint=False, slot=None, uvdisc=False, both=False):
        """Scheibe; normal 'z' (Vorderseite +Z), 'x' oder 'y'. uvdisc: UVs wie ein Kreis im Quadrat (für Schilder)."""
        pts = []
        uvs = []
        for k in range(sides):
            a = k / sides * math.tau
            c, s = math.cos(a), math.sin(a)
            uvs.append((0.5 + c * 0.5, 0.5 + s * 0.5))
            if normal == "z":
                pts.append((x + c * r, y + s * r, z))
            elif normal == "x":
                pts.append((x, y + c * r, z + s * r))
            else:
                pts.append((x + c * r, y, z - s * r))
        faces = [list(range(sides))]
        uvl = [uvs]
        if flip:
            faces = [list(reversed(range(sides)))]
            uvl = [list(reversed(uvs))]
        if both:
            faces.append(list(reversed(faces[0])))
            uvl.append(list(reversed(uvl[0])))
        self._emit(pts, faces, mat, color, tint, slot, uvs=uvl, keep=True)

    def merge_from(self, other: "Geo", xf: Matrix):
        """Kopiert alles aus einem anderen Geo (gleiche Stufe) mit einer Transformation."""
        src = other.bm
        m = self.stack[-1] @ xf
        nv = {v: self.bm.verts.new(m @ v.co) for v in src.verts}
        for f in src.faces:
            nf = self.bm.faces.new([nv[v] for v in f.verts])
            nf.smooth = f.smooth
            for lay in (self.f_mat, self.f_tint, self.f_shade):
                nf[lay] = f[lay]
            nf[self.f_slot] = self._slot(other.slots[f[other.f_slot] - 1]) if f[other.f_slot] else 0
            for ln, lo in zip(nf.loops, f.loops):
                ln[self.layers_color] = lo[other.layers_color]
                ln[self.layers_uv].uv = lo[other.layers_uv].uv

    # ------------------------------------------------------------------------------------------ Abschluss
    def finish(self):
        """Weiche Normalen: Kanten über SHARP_ANGLE werden hart, flache Flächen bleiben flach."""
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        # Einzelne Flächen (Quad, Scheibe) behalten die Richtung, in der sie angelegt wurden
        for face, wanted in self.kept:
            if face.is_valid and face.normal.dot(wanted) < 0:
                face.normal_flip()
        for e in bm.edges:
            if len(e.link_faces) == 2:
                fa, fb = e.link_faces
                if not (fa.smooth and fb.smooth) or e.calc_face_angle(0) > SHARP_ANGLE:
                    e.smooth = False
            else:
                e.smooth = False

    def to_mesh(self):
        self.finish()
        mesh = bpy.data.meshes.new(f"{self.name}-lod{self.lod}")
        self.bm.to_mesh(mesh)
        return mesh

    @property
    def face_count(self) -> int:
        return len(self.bm.faces)


# ---------------------------------------------------------------------------------------------------- Export


def export_geo(g: Geo, mesh, palette: dict) -> dict:
    """Wandelt ein Geo in Teile je (Material, Tönung, Platz) um: Positionen in Millimetern (int16), Normalen (int8),
    Palettenfarbe (uint8; die Schattierung rechnet der Browser aus Normale und Höhe), UVs (uint16 für bedruckte Flächen), Indizes (uint16). Alles als Base64."""
    mesh.calc_loop_triangles()
    normals = mesh.corner_normals
    mats = mesh.attributes["mat"].data
    tints = mesh.attributes["tint"].data
    slots = mesh.attributes["slot"].data
    cols = mesh.attributes["col"].data
    uvl = mesh.uv_layers["uv"].data
    verts = mesh.vertices
    groups: dict[tuple, dict] = {}

    def linear_to_hex(c):
        def l2s(x):
            x = max(0.0, min(1.0, x))
            return 12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055

        return (round(l2s(c[0]) * 255) << 16) | (round(l2s(c[1]) * 255) << 8) | round(l2s(c[2]) * 255)

    for tri in mesh.loop_triangles:
        pi = tri.polygon_index
        mat = mats[pi].value
        key = (mat, tints[pi].value, slots[pi].value)
        grp = groups.setdefault(key, {"p": [], "n": [], "c": [], "u": [], "i": [], "map": {}})
        for li in tri.loops:
            co = verts[mesh.loops[li].vertex_index].co
            nn = normals[li].vector
            hexc = linear_to_hex(cols[li].color)
            ci = palette.setdefault(hexc, len(palette))
            px, py, pz = round(co.x * 1000), round(co.y * 1000), round(co.z * 1000)
            nx, ny, nz = (max(-127, min(127, round(c * 127))) for c in nn)
            u, v = uvl[li].uv
            uq, vq = round(max(0.0, min(1.0, u)) * 65535), round(max(0.0, min(1.0, v)) * 65535)
            ident = (px, py, pz, nx, ny, nz, ci, uq if mat == MAT_INDEX["print"] else 0, vq if mat == MAT_INDEX["print"] else 0)
            idx = grp["map"].get(ident)
            if idx is None:
                idx = len(grp["map"])
                grp["map"][ident] = idx
                grp["p"].extend((px, py, pz))
                grp["n"].extend((nx, ny, nz))
                grp["c"].append(ci)
                grp["u"].extend((uq, vq))
            grp["i"].append(idx)
    parts = []
    tris = 0
    for (mat, tint, slot), grp in sorted(groups.items()):
        count = len(grp["c"])
        if count > 65535:
            raise ValueError(f"{g.name}: Teil mit {count} Ecken")
        count_i = len(grp["i"])
        # Ein Block je Teil, gepackt (zlib): Positionen int16, bei Druck UVs uint16, Indizes uint16, dann Normalen int8 und
        # Palettenindizes uint8 (so beginnen alle 16-Bit-Felder an geraden Stellen)
        blob = struct.pack(f"<{len(grp['p'])}h", *grp["p"])
        if slot:
            blob += struct.pack(f"<{len(grp['u'])}H", *grp["u"])
        blob += struct.pack(f"<{count_i}H", *grp["i"])
        blob += struct.pack(f"<{len(grp['n'])}b", *grp["n"]) + bytes(grp["c"])
        part = {"m": MATERIALS[mat], "v": count, "i": count_i, "d": b64(zlib.compress(blob, 9))}
        if tint:
            part["t"] = 1
        if slot:
            part["slot"] = g.slots[slot - 1]
        parts.append(part)
        tris += len(grp["i"]) // 3
    return {"parts": parts, "tris": tris, "verts": sum(len(p["c"]) for p in groups.values())}


def b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")
