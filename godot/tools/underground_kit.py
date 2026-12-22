"""Baukasten für unterirdische Bahnhöfe (Auftrag 62): ebene Flächen sammeln, Licht vorausrechnen, als GLB schreiben.

Jede Fläche ist eine „Karte“ (`Chart`): ein ebenes Vieleck mit Oberfläche (`kind`), Farbe und eigenem Feld im Lichtbild. `bake` rechnet das
Licht mit Strahlen (Embree): direkte Röhren mit Schatten, zwei Rückwürfe, dazu getrennt das Tageslicht aus Treppen und Oberlicht. Im Spiel
kostet das keine einzige Lampe. Feste Körper sammelt `hull`: nur gewölbte Teile, damit nichts durch den Boden fällt.

Achsen: Godot-Koordinaten (x Ost, y hoch, z Süd). Braucht: pip install numpy shapely pillow trimesh embreex mapbox_earcut
"""
from __future__ import annotations

import math

import mapbox_earcut as earcut
import numpy as np
from PIL import Image
from shapely import contains_xy
from shapely.geometry import Polygon

from glb import Material, Node, Primitive

# Oberflächen, gleiche Zahlen wie in shaders/underground.gdshader
CONCRETE, TERRAZZO, TILE, PANEL, METAL, LAMP, PAINT, TRACK, TACTILE, SIGN, SKYLIGHT, WOOD, GRANITE, PERF, GLOW, FAIR = range(16)
KINDS = 16.0
MAT = Material("underground", (1, 1, 1, 1))
GLAS = Material("ug_glas", (0.55, 0.68, 0.7, 0.16), roughness=0.08, blend=True, double_sided=True)

LM_SCALE = 4.0        # hellster Wert im Lichtbild; gespeichert wird die Wurzel (shaders/underground.gdshader)
PAD = 1


def lin(r, g, b):
    c = np.asarray([r, g, b], float) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


class Chart:
    __slots__ = ("poly", "o", "ux", "uy", "n", "kind", "color", "w", "h", "x0", "y0", "tw", "th", "px", "py", "section", "emit", "uv", "tris", "vn")

    def __init__(self, poly, o, ux, uy, kind, color, res, section, emit, uv):
        self.poly, self.o, self.ux, self.uy = poly, np.asarray(o, float), np.asarray(ux, float), np.asarray(uy, float)
        self.n = np.cross(self.ux, self.uy)
        self.vn = None                       # Normalen je Ecke (runde Teile)
        self.kind, self.color, self.section, self.emit, self.uv = kind, np.asarray(color, float), section, emit, uv
        self.x0, self.y0, x1, y1 = poly.bounds
        self.w, self.h = x1 - self.x0, y1 - self.y0
        self.tw, self.th = max(2, math.ceil(self.w / res) + 1), max(2, math.ceil(self.h / res) + 1)
        rings = [np.asarray(poly.exterior.coords)[:-1]] + [np.asarray(r.coords)[:-1] for r in poly.interiors]
        pts = np.concatenate(rings)
        idx = earcut.triangulate_float64(pts[:, :2], np.cumsum([len(r) for r in rings]).astype(np.uint32)).reshape(-1, 3)
        a, b, c = pts[idx[:, 0]], pts[idx[:, 1]], pts[idx[:, 2]]
        area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
        idx = idx[np.abs(area) > 1e-8]
        area = area[np.abs(area) > 1e-8]
        idx[area < 0] = idx[area < 0][:, ::-1]
        self.tris = (pts[:, :2], idx)

    def at(self, p):
        p = np.asarray(p, float)
        return self.o + p[..., :1] * self.ux + p[..., 1:2] * self.uy


class Lamp:
    """Leuchtende Fläche: Mitte, Richtung, Länge und Breite in Metern, Farbe mal Stärke."""

    def __init__(self, mid, along, length, width, normal, power, day=False, focus=0.0):
        self.focus = focus                   # 0 streut nach allen Seiten, größer bündelt nach vorn (Leuchte mit Raster)
        self.mid, self.along, self.normal = np.asarray(mid, float), np.asarray(along, float), np.asarray(normal, float)
        self.length, self.width, self.power, self.day = length, width, np.asarray(power, float), day


class Kit:
    def __init__(self, res=0.125):
        self.charts: list[Chart] = []
        self.lamps: list[Lamp] = []
        self.glass: list = []
        self.hulls: list = []
        self.res = res
        self.section = "halle"
        self.halo = 0.0
        self.dynamic = {}

    # ------------------------------------------------------------------ Flächen
    def face(self, poly, o, ux, uy, kind, color, res=None, emit=None, uv=None):
        if isinstance(poly, (list, tuple)):
            poly = Polygon(poly)
        for p in getattr(poly, "geoms", [poly]):
            if p.geom_type == "Polygon" and p.area > 1e-5:
                self.charts.append(Chart(p, o, ux, uy, kind, color, res or self.res, self.section, emit, uv))

    def flat(self, poly_uv, frame, y, up, kind, color, **kw):
        """Waagerechte Fläche über einem Grundriss in örtlichen Koordinaten (u, v)."""
        o = frame.p3(0, y, 0)
        ux, uy = frame.d3(1, 0), frame.d3(0, 1)
        if up:
            self.face(poly_uv, o, ux, uy, kind, color, **kw)
        else:      # gespiegelt, damit die Normale nach unten zeigt
            def flip(p):
                return Polygon([(y_, x_) for x_, y_ in p.exterior.coords], [[(y_, x_) for x_, y_ in r.coords] for r in p.interiors])
            for p in getattr(poly_uv, "geoms", [poly_uv]):
                if p.geom_type == "Polygon":
                    self.face(flip(p), o, uy, ux, kind, color, **kw)

    def quad(self, a, b, c, d, kind, color, res=None, emit=None, uv=None):
        """Ebenes Viereck, von der sichtbaren Seite gegen den Uhrzeigersinn. `uv`: vier Ecken im Schilderbild (nur SIGN)."""
        a, b, c, d = (np.asarray(p, float) for p in (a, b, c, d))
        ux = b - a
        ln = np.linalg.norm(ux)
        if ln < 1e-6:
            ux = c - d
            ln = np.linalg.norm(ux)
        ux = ux / ln
        n = np.cross(c - a, d - b)
        n = n / np.linalg.norm(n)
        uy = np.cross(n, ux)
        pts = [((p - a) @ ux, (p - a) @ uy) for p in (a, b, c, d)]
        self.face(pts, a, ux, uy, kind, color, res, emit, uv)

    def wall(self, frame, p, q, y0, y1, kind, color, **kw):
        """Senkrechte Wand von p nach q (örtlich); sichtbar von links der Laufrichtung (Umlauf gegen den Uhrzeigersinn um den Raum)."""
        a, b = frame.p3(q[0], y0, q[1]), frame.p3(p[0], y0, p[1])
        c, d = frame.p3(p[0], y1, p[1]), frame.p3(q[0], y1, q[1])
        self.quad(a, b, c, d, kind, color, **kw)

    def box(self, frame, u, y0, v, size, kind, color, skip="", res=None, solid=False, turn=0.0, emit=None):
        """Quader mit Unterkante y0; size = (entlang u, hoch, entlang v). `skip`: Seiten weglassen (b unten, t oben, e/w ±u, n/s ±v)."""
        su, h, sv = size[0] / 2, size[1], size[2] / 2
        c, s = math.cos(turn), math.sin(turn)

        def p(i, j, k):
            du, dv = i * su, k * sv
            return frame.p3(u + du * c - dv * s, y0 + (h if j else 0), v + du * s + dv * c)
        res = res or 0.3
        faces = {"e": [(1, 0, -1), (1, 0, 1), (1, 1, 1), (1, 1, -1)], "w": [(-1, 0, 1), (-1, 0, -1), (-1, 1, -1), (-1, 1, 1)],
                 "n": [(1, 0, 1), (-1, 0, 1), (-1, 1, 1), (1, 1, 1)], "s": [(-1, 0, -1), (1, 0, -1), (1, 1, -1), (-1, 1, -1)],
                 "t": [(-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)], "b": [(-1, 0, 1), (1, 0, 1), (1, 0, -1), (-1, 0, -1)]}
        for name, idx in faces.items():
            if name not in skip:
                self.quad(*[p(*i) for i in idx], kind, color, res=res, emit=emit)
        if solid:
            self.hull([p(i, j, k) for i in (-1, 1) for j in (0, 1) for k in (-1, 1)])

    def bar(self, a, b, w, h, kind, color, res=0.4, solid=False):
        """Balken von a nach b (Godot-Punkte), Querschnitt w breit und h hoch; auch schräg."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        t = (b - a) / np.linalg.norm(b - a)
        side = np.cross(t, [0, 1, 0]) if abs(t[1]) < 0.95 else np.array([1.0, 0, 0])
        side = side / np.linalg.norm(side) * w / 2
        up = np.cross(side, t)
        up = up / np.linalg.norm(up) * h / 2
        c = [[p + side * i + up * j for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for p in (a, b)]
        for k in range(4):
            m = (k + 1) % 4
            self.quad(c[0][m], c[0][k], c[1][k], c[1][m], kind, color, res=res)
        self.quad(*c[0], kind, color, res=res)
        self.quad(*c[1][::-1], kind, color, res=res)
        if solid:
            self.hull(c[0] + c[1])

    def lathe(self, frame, u, v, profile, sides, kind, color, res=0.25, turn=0.0):
        """Drehkörper: profile = [(Radius, Höhe), …] von unten nach oben."""
        for k in range(sides):
            a0, a1 = turn + 2 * math.pi * k / sides, turn + 2 * math.pi * (k + 1) / sides
            for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
                a, b = frame.p3(u + r0 * math.cos(a0), h0, v + r0 * math.sin(a0)), frame.p3(u + r0 * math.cos(a1), h0, v + r0 * math.sin(a1))
                c, d = frame.p3(u + r1 * math.cos(a1), h1, v + r1 * math.sin(a1)), frame.p3(u + r1 * math.cos(a0), h1, v + r1 * math.sin(a0))
                before = len(self.charts)
                self.quad(a, b, c, d, kind, color, res=res)
                if len(self.charts) > before and r0 > 1e-3 and r1 > 1e-3:
                    vn = [np.asarray(frame.d3(math.cos(t), math.sin(t))) * (h1 - h0) - np.array([0, r1 - r0, 0]) for t in (a0, a1, a1, a0)]
                    vn = np.asarray(vn) / math.hypot(h1 - h0, r1 - r0)
                    if vn[0] @ self.charts[-1].n > 0.5:
                        self.charts[-1].vn = vn

    def pane(self, a, b, c, d):
        self.glass += [[a, b, c], [a, c, d]]

    def hull(self, pts):
        self.hulls.append([self.section, [[round(float(x), 3) for x in p] for p in pts]])

    def prism_hull(self, frame, ring, y0, y1):
        self.hull([frame.p3(u, y, v) for u, v in ring for y in (y0, y1)])

    def lamp(self, frame, mid, along, length, width, normal, power, body=True, focus=0.0):
        """Röhre: leuchtende Fläche, die Richtung `normal` strahlt (Godot-Achsen). `along` örtlich (u, v)."""
        al = np.asarray(frame.d3(*along), float)
        al /= np.linalg.norm(al)
        n = np.asarray(normal, float)
        side = np.cross(n, al)
        m = np.asarray(mid, float)
        a, b = m - al * length / 2 - side * width / 2, m + al * length / 2 - side * width / 2
        c, d = m + al * length / 2 + side * width / 2, m - al * length / 2 + side * width / 2
        power = np.asarray(power, float)
        if body:
            peak = power.max() if power.max() > 0 else 1.0
            self.quad(a, b, c, d, LAMP, power / peak, res=1.0, emit=power)
        if power.max() > 0:
            self.lamps.append(Lamp(m + n * 0.02, al, length, width, n, power, focus=focus))
            if n[1] < -0.9 and self.halo > 0.0:          # Lichthof an der Decke: ein Teil des Lichts geht seitlich und nach oben
                self.lamps.append(Lamp(m + n * 0.9, al, length, max(width, 0.15), -n, power * self.halo))

    # ------------------------------------------------------------------ Lichtbild
    def pack(self, width=2048):
        """Regale: Karten nach Höhe sortiert nebeneinander. Gibt die Höhe zurück."""
        order = sorted(range(len(self.charts)), key=lambda i: (-self.charts[i].th, -self.charts[i].tw, i))
        x = y = PAD
        x += 6                       # die ersten Felder oben links bleiben für bewegte Teile (gleichmäßiges Licht)
        row = 6
        for i in order:
            c = self.charts[i]
            if x + c.tw + PAD > width:
                x, y, row = PAD, y + row + PAD, 0
            c.px, c.py = x, y
            x += c.tw + 2 * PAD
            row = max(row, c.th + PAD)
        self.width = width
        self.height = 2 ** math.ceil(math.log2(y + row + PAD))
        return self.height

    def bake(self, rays=96, bounces=2, seed=62, clear_day=0.0):
        from trimesh import Trimesh
        from trimesh.ray.ray_pyembree import RayMeshIntersector
        h = self.pack()
        verts, faces, owner = [], [], []
        base = 0
        for ci, c in enumerate(self.charts):
            pts, idx = c.tris
            verts.append(c.at(pts))
            faces.append(idx + base)
            owner.append(np.full(len(idx), ci))
            base += len(pts)
        verts, faces, owner = np.concatenate(verts), np.concatenate(faces), np.concatenate(owner)
        rmi = RayMeshIntersector(Trimesh(verts, faces, process=False), scale_to_box=False)
        # Messpunkte
        pos, nrm, tex, alb = [], [], [], []
        for c in self.charts:
            gx, gy = np.meshgrid(np.linspace(0, c.w, c.tw), np.linspace(0, c.h, c.th))
            ix, iy = min(0.035, c.w * 0.3), min(0.035, c.h * 0.3)
            gx, gy = np.clip(gx, ix, c.w - ix) + c.x0, np.clip(gy, iy, c.h - iy) + c.y0
            ok = np.ones(gx.shape, bool)
            if len(c.poly.exterior.coords) != 5 or c.poly.interiors or c.poly.area < c.w * c.h * 0.97:
                inner = c.poly.buffer(-min(0.03, 0.2 * min(c.w, c.h)))
                ok = contains_xy(inner if not inner.is_empty else c.poly, gx, gy)
                if not ok.any():
                    q = c.poly.representative_point()
                    gx, gy, ok = np.full_like(gx, q.x), np.full_like(gy, q.y), np.ones(gx.shape, bool)
            ty, tx = np.nonzero(ok)
            p = np.stack([gx[ok], gy[ok]], 1)
            pos.append(c.at(p) + c.n * 0.012)
            if c.vn is None:
                nrm.append(np.repeat(c.n[None], len(p), 0))
            else:
                f = ((p[:, :1] - c.x0) / max(c.w, 1e-6))
                m = c.vn[0] * (1 - f) + c.vn[1] * f
                nrm.append(m / np.linalg.norm(m, axis=1, keepdims=True))
            tex.append(np.stack([tx + c.px, ty + c.py], 1))
            alb.append(np.repeat((c.color * (0.0 if c.kind == LAMP else 0.85))[None], len(p), 0))
        pos, nrm, tex, alb = np.concatenate(pos), np.concatenate(nrm), np.concatenate(tex), np.concatenate(alb)
        print(f"  Licht: {len(self.charts)} Flächen, {len(pos)} Messpunkte, Bild {self.width}x{h}, {len(self.lamps)} Lampen")
        rng = np.random.default_rng(seed)
        direct = np.zeros((len(pos), 4))
        for lamp in self.lamps:
            near = np.nonzero(((pos - lamp.mid) ** 2).sum(1) < 26.0 ** 2)[0]
            k = max(2, min(6, round(lamp.length / 0.7)))
            for j in range(k):
                q = lamp.mid + lamp.along * lamp.length * ((j + 0.5) / k - 0.5)
                d = q - pos[near]
                r2 = (d ** 2).sum(1)
                r = np.sqrt(r2)
                d /= r[:, None]
                out = np.clip(-(d @ lamp.normal), 0, 1)
                g = np.clip((d * nrm[near]).sum(1), 0, 1) * out ** (1 + lamp.focus) * (1 + lamp.focus / 2) / np.maximum(r2, 0.06)
                hit = g > 1e-5
                sel = near[hit]
                if len(sel) == 0:
                    continue
                d, r, g = d[hit], r[hit], g[hit]
                tri = rmi.intersects_first(pos[sel], d)          # erste Fläche auf dem Weg
                free = np.ones(len(sel), bool)
                blocked = np.nonzero(tri >= 0)[0]
                n = np.cross(verts[faces[tri[blocked], 1]] - verts[faces[tri[blocked], 0]], verts[faces[tri[blocked], 2]] - verts[faces[tri[blocked], 0]])
                t = ((verts[faces[tri[blocked], 0]] - pos[sel[blocked]]) * n).sum(1) / np.where(np.abs((d[blocked] * n).sum(1)) < 1e-12, 1e-12, (d[blocked] * n).sum(1))
                free[blocked] = t > r[blocked] - 0.06
                e = g[free, None] * lamp.power[None] * (lamp.length * lamp.width / k / math.pi)
                direct[sel[free], 3 if lamp.day else slice(0, 3)] += e[:, 0] if lamp.day else e
        img = np.zeros((h, self.width, 4), np.float32)
        light = direct.copy()
        cx = np.array([(c.px, c.py, c.x0, c.y0, (c.tw - 1) / max(c.w, 1e-6), (c.th - 1) / max(c.h, 1e-6)) for c in self.charts])
        co, cux, cuy = np.array([c.o for c in self.charts]), np.array([c.ux for c in self.charts]), np.array([c.uy for c in self.charts])
        cn, cc = np.array([c.n for c in self.charts]), np.array([c.color * (0 if c.kind == LAMP else 0.85) for c in self.charts])
        csky = np.array([c.kind == SKYLIGHT for c in self.charts])
        t1 = np.cross(nrm, np.where(np.abs(nrm[:, 1:2]) < 0.9, [[0, 1, 0]], [[1, 0, 0]]))
        t1 /= np.linalg.norm(t1, axis=1, keepdims=True)
        t2 = np.cross(nrm, t1)
        for bounce in range(bounces):
            self._fill(img, tex, light)
            acc = np.zeros_like(light)
            count = rays if bounce == 0 else rays // 2
            for s in range(count):
                r1 = (s + rng.random(len(pos))) / count
                phi = 2 * math.pi * ((s * 0.618034) % 1.0 + rng.random(len(pos)))
                sr, cr = np.sqrt(r1), np.sqrt(1 - r1)
                d = t1 * (sr * np.cos(phi))[:, None] + t2 * (sr * np.sin(phi))[:, None] + nrm * cr[:, None]
                tri = rmi.intersects_first(pos, d)
                miss = tri < 0
                acc[miss & (d[:, 1] > 0.02), 3] += 1.0
                ok = np.nonzero(~miss)[0]
                ci = owner[tri[ok]]
                dn = (d[ok] * cn[ci]).sum(1)
                front = dn < -1e-4
                ok, ci, dn = ok[front], ci[front], dn[front]
                t = ((co[ci] - pos[ok]) * cn[ci]).sum(1) / dn
                p = pos[ok] + d[ok] * t[:, None] - co[ci]
                x = np.clip(((p * cux[ci]).sum(1) - cx[ci, 2]) * cx[ci, 4], 0, 1e9) + cx[ci, 0]
                y = np.clip(((p * cuy[ci]).sum(1) - cx[ci, 3]) * cx[ci, 5], 0, 1e9) + cx[ci, 1]
                v = img[np.clip(np.rint(y).astype(int), 0, h - 1), np.clip(np.rint(x).astype(int), 0, self.width - 1)]
                acc[ok, :3] += v[:, :3] * cc[ci]
                acc[ok, 3] += np.where(csky[ci], 1.0, v[:, 3] * cc[ci].mean(1))
            light = direct + acc / count
        # Karten von leuchtenden Flächen haben kein eigenes Licht nötig
        self._fill(img, tex, light)
        self._smooth(img)
        img[0:6, 0:6] = [0.85, 0.9, 0.95, 0.0]
        self.light = img
        return img

    def _fill(self, img, tex, light):
        img[:] = 0
        have = np.zeros(img.shape[:2], bool)
        img[tex[:, 1], tex[:, 0]] = light
        have[tex[:, 1], tex[:, 0]] = True
        # Lücken und Rand mit Nachbarn füllen, aber nur innerhalb der Karte und ihres Rands
        zone = np.full(img.shape[:2], -1, np.int32)
        for i, c in enumerate(self.charts):
            zone[c.py - PAD:c.py + c.th + PAD, c.px - PAD:c.px + c.tw + PAD] = i
        self.zone = zone
        for _ in range(40):
            todo = ~have & (zone >= 0)
            if not todo.any():
                break
            total, n = np.zeros_like(img), np.zeros(have.shape, np.float32)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                hv, zn, im = np.roll(have, (dy, dx), (0, 1)), np.roll(zone, (dy, dx), (0, 1)), np.roll(img, (dy, dx), (0, 1))
                use = todo & hv & (zn == zone)
                total[use] += im[use]
                n[use] += 1
            new = n > 0
            if not new.any():
                break
            img[new] = total[new] / n[new][:, None]
            have |= new

    def _smooth(self, img, rounds=2):
        for _ in range(rounds):
            total, n = img * 4.0, np.full(img.shape[:2], 4.0, np.float32)
            for dy, dx, w in ((0, 1, 2), (0, -1, 2), (1, 0, 2), (-1, 0, 2), (1, 1, 1), (1, -1, 1), (-1, 1, 1), (-1, -1, 1)):
                same = np.roll(self.zone, (dy, dx), (0, 1)) == self.zone
                total += np.where(same[..., None], np.roll(img, (dy, dx), (0, 1)), 0) * w
                n += same * w
            img[:] = total / n[..., None]

    def save_light(self, path):
        out = np.sqrt(np.clip(self.light / LM_SCALE, 0, 1))
        rng = np.random.default_rng(1)
        out = np.clip(out * 255.0 + rng.random(out.shape) - 0.5, 0, 255).round().astype(np.uint8)      # Rauschen gegen Stufen
        Image.fromarray(out, "RGBA").save(path, optimize=True)

    # ------------------------------------------------------------------ Ausgabe
    def nodes(self):
        """Ein Netz je Abschnitt, dazu das Glas."""
        by = {}
        for c in self.charts:
            by.setdefault(c.section, []).append(c)
        out = []
        for name, charts in by.items():
            pos, nrm, col, uv, uv2, idx = [], [], [], [], [], []
            base = 0
            for c in charts:
                pts, tris = c.tris
                m = len(pts)
                pos.append(c.at(pts))
                nrm.append(np.repeat(c.n[None], m, 0) if c.vn is None or m != 4 else c.vn)
                col.append(np.concatenate([np.repeat(c.color[None], m, 0), np.full((m, 1), (c.kind + 0.5) / KINDS)], 1))
                loc = pts - [c.x0, c.y0]
                uv.append(np.asarray(c.uv, float) if c.uv is not None else pts)
                uv2.append(np.stack([(c.px + 0.5 + loc[:, 0] / max(c.w, 1e-6) * (c.tw - 1)) / self.width,
                                     (c.py + 0.5 + loc[:, 1] / max(c.h, 1e-6) * (c.th - 1)) / self.height], 1))
                idx.append(tris + base)
                base += m
            out.append(Node(name, [Primitive(MAT, np.concatenate(pos), np.concatenate(idx).ravel(), np.concatenate(nrm),
                                             np.concatenate(col), np.concatenate(uv), np.concatenate(uv2))]))
        if self.glass:
            t = np.asarray(self.glass, float)
            n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            n /= np.linalg.norm(n, axis=1, keepdims=True)
            out.append(Node("glas", [Primitive(GLAS, t.reshape(-1, 3), np.arange(len(t) * 3), np.repeat(n, 3, 0))]))
        return out
