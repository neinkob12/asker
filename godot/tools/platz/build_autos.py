#!/usr/bin/env python3
"""Feine Fassung der Pkw für den Vorzeige-Platz (Auftrag 68, docs/platz/natur.md): dieselben Flächen wie `tools/build_cars.py`, aber fünfmal so dicht
abgetastet, mit Fugen als Rillen, Leuchten als Gehäuse mit Tiefe unter einer klaren Abdeckung, runden Rädern mit Profil und einer gerechneten
Verdeckung je Ecke. Umriss und Maße sind gleich, deshalb darf die alte Stufe in der Ferne einspringen.

Aufruf (aus godot/):  python3 tools/platz/build_autos.py [modell …] [--ziel=<Ordner>]
Schreibt `assets/platz/natur/auto_<modell>.glb` mit einem Knoten (Räder eingebacken, für die geparkten Autos). UV2.x = Verdeckung (0 dunkel bis 1 frei),
UV = Meter auf Reifen und Schild. Keine Marken, keine echten Kennzeichen.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, Polygon

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import build_cars as bc  # noqa: E402
import car_kit as ck  # noqa: E402
from car_kit import Mesh, Patch, facing, lerp, loft, plain_box, polys, revolve, smooth01, tube, unary_union, unit  # noqa: E402
from car_specs import SPECS  # noqa: E402
from glb import Material, Node, Primitive, Writer  # noqa: E402

OUT = HERE.parents[1] / "assets/platz/natur"
WHITE = (1.0, 1.0, 1.0)

M = {
    "deckel": Material("deckel", (1, 1, 1, 0.12), roughness=0.03, blend=True),
    "deckel_rot": Material("deckel_rot", (0.42, 0.004, 0.006, 0.62), roughness=0.04, blend=True),
    "linse": Material("linse", (1, 1, 1, 1), roughness=0.05),
    "reflektor": Material("reflektor", (1, 1, 1, 1), metallic=1.0, roughness=0.1),
    "gummi": Material("gummi", (1, 1, 1, 1), roughness=0.8),
    "felge": Material("felge", (1, 1, 1, 1), metallic=0.8, roughness=0.3),
    "schild": Material("schild", (1, 1, 1, 1), roughness=0.4),
}


# ------------------------------------------------------------------ feinere Werkzeuge
class FinePatch(Patch):
    """Wie `Patch`, aber die Gitterlinien quer liegen höchstens `DV` Meter auseinander (die Längslinien sind schon dicht)."""
    DV = 0.055

    def __init__(self, mesh, f, us, vs, out, creases=(), shade=None, mirror=True, step=0.004):
        us, vs = np.asarray(us, np.float64), np.asarray(vs, np.float64)
        um = us[:: max(1, len(us) // 6)]

        def refine(lines, at):
            new = [lines[0]]
            for a, b in zip(lines, lines[1:]):
                d = max(float(np.linalg.norm(np.asarray(at(o, b)) - np.asarray(at(o, a)))) for o in um)
                n = max(1, int(math.ceil(min(d, 0.9) / self.DV)))
                new += [a + (b - a) * k / n for k in range(1, n + 1)]
            return new
        vs = refine(vs, lambda o, v: f(o, v))
        super().__init__(mesh, f, us, vs, out, creases, shade, mirror, step)


class FineField(bc.Field):
    """Schmale schwarze Felder werden Rillen: Boden 11 mm tief, Wände in Lack."""
    groove = 0.011

    def put(self, region, material, color, off=0.0, walls=None):
        if region.area < 7e-5:
            return Polygon()
        if material is not None and material.name == "metal" and not off:      # Zierrahmen stehen 4 mm vor dem Blech
            got = super().put(region, material, color, 0.004)
            raised(self.patch, material, got, 0.004, color)
            return got
        thin = material is not None and material.name == "plastic" and color == bc.BLACK and not off and not walls and self.groove
        if thin:
            return super().put(region, material, color, -self.groove, (PAINT_WALL, (0.30, 0.30, 0.30), None))
        return super().put(region, material, color, off, walls)


def raised(pt, m, region, h, color):
    """Seitenflächen eines erhabenen Feldes."""
    t = []
    for g in polys(region):
        for n, ring in enumerate(pt.outline(g)):
            left = (ck.ring_area(ring[:-1]) > 0) == (n == 0)
            for a, b in zip(ring, ring[1:]):
                d = b - a
                if np.linalg.norm(d) < 1e-7:
                    continue
                out = np.array([d[1], -d[0]]) if left else np.array([-d[1], d[0]])
                mid = (a + b) / 2
                want = np.asarray(pt.f(*(mid + unit(out) * 0.003))) - np.asarray(pt.f(*mid))
                p0, p1, q0, q1 = pt.lift(*a), pt.lift(*b), pt.lift(*a, h), pt.lift(*b, h)
                t += facing([[p0, p1, q1], [p0, q1, q0]], want)
    if t:
        pt.mesh.tris(m, t, color, 40, pt.mirror)


PAINT_WALL = Material("paint", (0.5, 0.5, 0.5, 1.0), metallic=0.35, roughness=0.32)


def spline(points, n):
    """Glatte geschlossene Linie durch wenige Punkte (für Gehäuse mit rundem Querschnitt)."""
    p = np.asarray(points, np.float64)
    out = []
    k = len(p)
    for i in range(k):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % k], p[(i + 2) % k]
        for j in range(n):
            t = j / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


class Fein(bc.Car):
    def __init__(self, name, spec):
        super().__init__(name, spec, 1)

    def mat(self, m):
        return self.paint if m == "paint" else (M[m] if m in M else bc.MATS[m])

    def shade(self, p):                            # Verdeckung ist gerechnet (UV2), der Lack bleibt gleich hell
        return WHITE

    def columns(self):
        cols = super().columns()
        out = [cols[0]]
        for a, b in zip(cols, cols[1:]):
            n = max(1, int(math.ceil((b - a) / 0.055)))
            out += [a + (b - a) * k / n for k in range(1, n + 1)]
        return out

    def arch(self, hub, grow=0.0):
        n, r = 56, self.arch_r + grow
        pts = [(hub - r * math.cos(math.pi * k / n), self.r + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
        pts = [(hub - r * 0.985, -0.3)] + pts + [(hub + r * 0.985, -0.3)]
        return Polygon([(self.s_z(z), self.v_y(self.s_z(z), y)) for z, y in pts])

    def lines(self, region_lines, w=0.0055):
        return unary_union([LineString(p).buffer(w / 2, cap_style=2, join_style=1) for p in region_lines])

    def _side_seams(self):
        """Türfugen als weiche Linie statt als Streckenzug."""
        out = []
        for ln in super()._side_seams():
            out.append(ck.catmull(ln, 5) if len(ln) > 2 and abs(ln[0][0] - ln[-1][0]) < 0.6 else ln)
        return out

    def _wells(self):
        """Radkästen: umgelegte Kante, Laibung und Rückwand, fein geteilt."""
        s = self.s
        depth, n, r = s["tire"] + 0.15, 56, self.arch_r
        for hub in (self.zf, self.zr):
            prof = [(hub - r * math.cos(math.pi * k / n), self.r + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
            s0, s1 = self.s_z(hub - r * 0.985), self.s_z(hub + r * 0.985)
            prof = [(hub - r * 0.985, self.yr[int(s0 / self.S * 899)][0])] + prof + [(hub + r * 0.985, self.yr[int(s1 / self.S * 899)][0])]
            rim = [self.shell(self.s_z(z), self.v_y(self.s_z(z), y)) for z, y in prof]
            c = np.array([0, self.r, hub])
            rows = [rim]
            for dx, dr in ((0.003, 0.0035), (0.010, 0.006), (0.024, 0.006), (0.030, -0.02)):       # gebördelte Kante, dann springt die Laibung zurück
                rows.append([p + np.array([-dx, 0, 0]) - unit(np.array([0, p[1] - c[1], p[2] - c[2]])) * dr for p in rim])
            inner = [np.array([p[0] - depth, p[1], p[2]]) for p in rows[-1]]
            t0, t1 = [], []
            for k in range(len(rim) - 1):
                want = c - (rim[k] + rim[k + 1]) / 2
                want[0] = 0
                for a, b in zip(rows, rows[1:]):
                    w = want + (np.array([0.4, 0, 0]) if a is rows[0] else 0)
                    t0 += facing([[a[k], a[k + 1], b[k + 1]], [a[k], b[k + 1], b[k]]], w)
                a, b = rows[-1], inner
                t1 += facing([[a[k], a[k + 1], b[k + 1]], [a[k], b[k + 1], b[k]]], want)
            clad = s.get("cladding")
            self.add("plastic" if clad else "paint", t0, bc.GREY if clad else WHITE, 50)
            self.add("plastic", [facing([[inner[0], inner[k], inner[k + 1]]], (1, 0, 0))[0] for k in range(1, len(inner) - 1)], bc.BLACK, 0)
            self.add("plastic", t1, bc.DARK, 60)
        y = self.vref[0] + 0.03 + s.get("lift", 0.0) * 0.4
        x0 = self.hw - s["tire"] - 0.13
        skip = [(self.zf - r, self.zf + r), (self.zr - r, self.zr + r)]
        t = []
        for a, b in zip(self.us, self.us[1:]):
            p, q = self.shell(a, self.vref[0]), self.shell(b, self.vref[0])
            if any(z0 - 0.02 < (p[2] + q[2]) / 2 < z1 + 0.02 for z0, z1 in skip):
                continue
            i, j = (int(round(v / self.S * 899)) for v in (a, b))
            pi = p - np.array([self.nx[i], 0, self.nz[i]]) * 0.16 + (0, 0.03, 0)
            qi = q - np.array([self.nx[j], 0, self.nz[j]]) * 0.16 + (0, 0.03, 0)
            pi[0], qi[0] = max(pi[0], 0), max(qi[0], 0)
            t += facing([[p, q, qi], [p, qi, pi]], (0, -1, 0))
        for za, zb, xa in ((self.front_z + 0.16, self.zf - r, self.hw * 0.86), (self.zf - r, self.zf + r, x0), (self.zf + r, self.zr - r, self.hw * 0.93),
                           (self.zr - r, self.zr + r, x0), (self.zr + r, self.rear_z - 0.14, self.hw * 0.86)):
            t += facing([[(0, y, za), (xa, y, za), (xa, y, zb)], [(0, y, za), (xa, y, zb), (0, y, zb)]], (0, -1, 0))
        self.add("plastic", t, bc.BLACK, 0)

    # -------------------------------------------------------------- Leuchten
    def disc(self, patch, s, v, r, seg=36):
        return super().disc(patch, s, v, r, seg)

    def housing(self, fld, lamp, depth, floor_color, cover, rim=0.0035):
        """Gehäuse: Fuge außen herum, Wände, Boden; darüber bleibt die Abdeckung bündig mit dem Blech."""
        pt = fld.patch
        got = fld.put(lamp, None, None)
        fld.put(got.buffer(rim, join_style=1), bc.MATS["plastic"], bc.BLACK)
        pt.fill(bc.MATS["gloss"], got, floor_color, -depth)
        pt.walls(bc.MATS["gloss"], got, depth, floor_color, skip=self.axis)
        pt.fill(M[cover], got.buffer(-0.0008), WHITE, 0.0012)
        return got

    def bowl_at(self, pt, s, v, r, depth):
        """Linsenscheinwerfer: Tubus, verspiegelter Ring, gewölbte Glaslinse."""
        ring = [pt.lift(a, b, -depth) for a, b in np.array(self.disc(None, s, v, r).exterior.coords)[:-1]]
        n = pt.normal(s, v)
        ax = unit(n * np.array([0.30, 0.2, 1.0]))
        c = sum(ring) / len(ring)
        u = unit(np.cross((0, 1, 0), ax))
        w = np.cross(ax, u)
        seg = 28

        def circ(rad, h):
            return [c + ax * h + (u * math.cos(k * math.tau / seg) + w * math.sin(k * math.tau / seg)) * rad for k in range(seg)]

        def skin(m, prof, col, ang=40):
            t = []
            for (r0, h0), (r1, h1) in zip(prof, prof[1:]):
                a, b = circ(r0, h0), circ(r1, h1)
                nn = (h1 - h0, -(r1 - r0)) if h1 < h0 or r1 < r0 else (h1 - h0, -(r1 - r0))
                for k in range(seg):
                    j = (k + 1) % seg
                    rad = unit((a[k] + a[j]) / 2 - c - ax * h0)
                    want = rad * nn[0] + ax * nn[1]
                    t += facing([[a[k], a[j], b[j]], [a[k], b[j], b[k]]], want)
            self.add(m, t, col, ang)
        d = depth
        skin("gloss", [(r * 1.12, -0.004), (r * 1.12, d * 0.45), (r * 1.02, d * 0.52), (r * 0.98, d * 0.50)], bc.PIANO)            # Tubus
        skin("reflektor", [(r * 0.98, d * 0.50), (r * 0.90, d * 0.40), (r * 0.78, d * 0.10)], (0.75, 0.77, 0.80))
        skin("linse", [(r * 0.80 * math.cos(a), d * 0.12 + r * 0.34 * math.sin(a)) for a in np.linspace(0, math.pi / 2 - 0.01, 8)], (0.30, 0.33, 0.38), 60)

    def strip(self, pt, pts, w, lamp, depth, m, color, high=0.007):
        """Lichtleiter: Leiste im Gehäuse, vorn gewölbt."""
        ln = LineString(pts)
        reg = ln.buffer(w / 2, cap_style=1, join_style=1).intersection(lamp.buffer(-0.002))
        for g in polys(reg):
            pt.fill(self.mat(m), g, color, -depth)
            pt.walls(self.mat(m), g.buffer(0.0), 0.0, color)
            out = []
            for ring in pt.outline(g):
                for a, b in zip(ring, ring[1:]):
                    p0, p1 = pt.lift(*a, -depth), pt.lift(*b, -depth)
                    q0, q1 = pt.lift(*a, -depth - high), pt.lift(*b, -depth - high)
                    mid = np.array(g.centroid.coords[0])
                    away = (p0 + p1) / 2 - pt.lift(*mid, -depth)
                    out += facing([[p0, p1, q1], [p0, q1, q0]], away)
            self.add(m, out, color, 30)

    def _front(self, fld):
        g = self.s["face"]
        lamp = ck.rounded(self.qr(g["lamp"]), 0.014, 6)
        dep = 0.05
        got = self.housing(fld, lamp, dep, bc.PIANO, "deckel")
        pt = fld.patch
        for q, r, rad in g.get("bowls", ()):
            (a, b), = self.qr([(q, r)])
            if got.contains(self.disc(None, a, b, rad * 0.7)):
                self.bowl_at(pt, a, b, rad, dep)
        for pts, w in g.get("drl", ()):
            self.strip(pt, self.qr(pts), w, got, 0.013, "linse", (0.78, 0.81, 0.85))
        for pts, w in g.get("blink", ()):
            self.strip(pt, self.qr(pts), w, got, 0.016, "linse", (0.55, 0.22, 0.03))
        x0, y0, x1, y1 = got.bounds                 # Zierrippen am Boden des Gehäuses
        for k in range(1, 7):
            v = lerp(y0, y1, k / 7)
            seg = LineString([(x0, v), (x1, v)]).intersection(got.buffer(-0.006))
            for part in (seg.geoms if hasattr(seg, "geoms") else [seg]):
                if part.length > 0.03:
                    c = np.array(part.coords)
                    pt.ribbon(bc.MATS["plastic"], [lerp(c[0], c[-1], j / 8) for j in range(9)], 0.004, (0.05, 0.052, 0.056), -dep * 0.86, thick=0.006)
        keep = {k: g[k] for k in ("lamp", "bowls", "drl", "blink") if k in g}
        g2 = {k: v for k, v in g.items() if k not in keep}
        g2["lamp"] = [(0.9, 3.0), (0.9001, 3.0), (0.9, 3.0001)]
        self.s = {**self.s, "face": g2}
        super()._front(fld)
        self.s = {**self.s, "face": g}

    def _rear(self, fld):
        g = self.s["back"]
        reg = lambda pts, r=0.0: ck.rounded([(self.S + 0.2 if abs(a - self.S) < 1e-9 else a, b) for a, b in self.qr(pts, True)], r, 6)  # noqa: E731
        lamp = unary_union([reg(p, 0.014) for p in g["lamp"]])
        got = self.housing(fld, lamp, 0.034, (0.10, 0.012, 0.012), "deckel_rot")
        pt = fld.patch
        for pts, c in g.get("cells", ()):
            for cell in polys(reg(pts, 0.004).intersection(got.buffer(-0.004))):
                col = {"reverse": (0.75, 0.75, 0.75), "amber": (0.62, 0.24, 0.03), "lit": (0.6, 0.05, 0.04), "dark": (0.16, 0.012, 0.012)}[c]
                pt.fill(M["reflektor"], cell, col, -0.018)
        for pts, w in g.get("strips", ()):
            ln = [(self.S + 0.05 if abs(a - self.S) < 1e-9 else a, b) for a, b in self.qr(pts, True)]
            self.strip(pt, ln, w, got, 0.008, "linse", (0.80, 0.10, 0.08))
        g2 = {k: v for k, v in g.items() if k not in ("lamp", "cells", "strips")}
        g2["lamp"] = [[(0.9, 3.0), (0.9001, 3.0), (0.9, 3.0001)]]
        self.s = {**self.s, "back": g2}
        super()._rear(fld)
        self.s = {**self.s, "back": g}

    def mesh_in(self, region, off, kind, n, color, m="plastic"):
        """Grill und Gitter mit Tiefe: die Leisten stehen 14 mm hoch in der Öffnung."""
        pt = self.shell_patch
        old = pt.ribbon
        pt.ribbon = lambda mat, path, w, col, o=0.0015, mirror=None, thick=0.0: old(mat, path, w * 0.8, col, o, mirror, 0.014)
        super().mesh_in(region, off, kind, n, color, m)
        del pt.ribbon

    def _sensor(self, a, b):
        pt = self.shell_patch
        n, c = pt.normal(a, b), pt.lift(a, b, 0.0012)
        u = unit(np.cross((0, 1, 0), n))
        v = np.cross(n, u)
        ring = [c + (u * math.cos(k * math.tau / 20) + v * math.sin(k * math.tau / 20)) * 0.0085 for k in range(20)]
        rim = [p + (p - c) * 0.16 - n * 0.001 for p in ring]
        self.add("paint", facing([[c, ring[k], ring[(k + 1) % 20]] for k in range(20)], n), (0.82, 0.82, 0.82), 0)
        self.add("plastic", facing([t for k in range(20) for t in ([ring[k], ring[(k + 1) % 20], rim[(k + 1) % 20]], [ring[k], rim[(k + 1) % 20], rim[k]])], n), bc.BLACK, 0)

    @staticmethod
    def _sheet(rings, want):
        """Lippen und Spoiler: zwischen den wenigen Querschnitten weich weiterrechnen."""
        r = [np.array([np.asarray(p, np.float64) for p in ring]) for ring in rings]
        fine = [r[0]]
        for i in range(len(r) - 1):
            a, b, c, d = r[max(i - 1, 0)], r[i], r[i + 1], r[min(i + 2, len(r) - 1)]
            for j in range(1, 7):
                t = j / 6
                fine.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
        for ring in fine:
            ring[:, 0] = np.maximum(ring[:, 0], 0.0)
        return bc.Car._sheet([list(x) for x in fine], want)

    # -------------------------------------------------------------- Kleinteile
    def _plate_at(self, y, z, sg):
        """Kennzeichen als Bild (UV: 0..1), geprägt; die Nummer wählt der Shader je Auto aus dem Bogen."""
        self.add("plastic", ck.rbox((0, y, z), (0.535, 0.125, 0.020), 0.006), bc.DARK, 30, False)
        zf = z + sg * 0.0118
        w, h = 0.26, 0.055
        q = [(-w * sg, y - h, zf), (w * sg, y - h, zf), (w * sg, y + h, zf), (-w * sg, y + h, zf)]
        self.plates.append((q, sg))

    def _handles(self):
        s = self.s
        pt = self.shell_patch
        chrome = s.get("trim") == "chrome"
        row = s.get("handle_row", 4.35)
        for z in s["handles"]:
            mid = np.array([self.s_z(z), self.v_row(row)])
            n = pt.normal(*mid)
            for k in range(20):                      # Mulde: dunkler werdende Schale hinter dem Griff
                pass
            ring = [pt.lift(mid[0] + 0.058 * math.cos(k * math.tau / 28), mid[1] - 0.003 + 0.027 * math.sin(k * math.tau / 28), 0.0010) for k in range(28)]
            c = pt.lift(mid[0], mid[1] - 0.003, 0.0010)
            self.add("paint", facing([[c, ring[k], ring[(k + 1) % 28]] for k in range(28)], n), (0.20, 0.20, 0.20), 0)
            rings = []
            for f in np.linspace(0, 1, 13):
                dz = lerp(-0.092, 0.092, f)
                lift = 0.030 * float(smooth01(f / 0.22)) * float(smooth01((1 - f) / 0.22))
                h = 0.0115 * (0.55 + 0.45 * math.sin(math.pi * min(max(f, 0.04), 0.96)) ** 0.5)
                q = pt.lift(self.s_z(z + dz), mid[1], 0.0)
                m = pt.normal(self.s_z(z + dz), mid[1])
                rings.append([q + m * (lift + 0.0055 * math.cos(a) + 0.003) + np.array([0, 1, 0]) * h * math.sin(a) for a in np.linspace(0, math.tau, 12, endpoint=False)])
            self.add("metal" if chrome else "paint", loft(rings), bc.SILVER if chrome else WHITE, 60)

    def _mirror(self):
        s = self.s
        z, y = s["mirror"]
        w, h, l = s.get("mirror_size", (0.18, 0.125, 0.15))
        bx = self.cab_x(z, y) if y > self.base_line(z)[1] else self.shell(self.s_z(z), self.v_top)[0]
        x0 = bx + 0.040
        cx, cy = x0 + w * 0.52, y + h * 0.02
        base = ((-1, -0.55), (-0.72, -1), (0.70, -0.92), (1, -0.45), (0.96, 0.50), (0.66, 0.96), (-0.70, 1), (-1, 0.62))
        rings = []
        for f in np.linspace(0, 1, 12):
            k = math.sqrt(max(1 - (1 - f) ** 2.4, 0.0))
            k = 0.10 + 0.90 * k
            rings.append(np.array([(cx + ax * w / 2 * k, cy + ay * h / 2 * k, z - l * 0.35 + l * f + ax * 0.018) for ax, ay, _ in spline([(a, b, 0) for a, b in base], 4)]))
        self.add("paint", loft(rings, True, False), WHITE, 60)
        last = rings[-1]
        c = last.mean(axis=0)
        n = len(last)
        i1 = c + (last - c) * 0.95 + (0, 0, 0.002)
        i2 = c + (last - c) * 0.90 + (0, 0, -0.008)
        t = []
        for a, b in ((last, i1), (i1, i2)):
            for k in range(n):
                j = (k + 1) % n
                t += facing([[a[k], a[j], b[j]], [a[k], b[j], b[k]]], (0, 0, 1))
        self.add("plastic", t, bc.DARK, 30)
        self.add("reflektor", facing([[c + (0, 0, -0.008), i2[k], i2[(k + 1) % n]] for k in range(n)], (0, 0, 1)), (0.62, 0.66, 0.70), 0)
        yh = cy - h * 0.10                          # Blinker als Band um das Gehäuse
        band = []
        for r in rings[3:9]:
            side = r[(r[:, 0] > cx)]
            order = side[np.argsort(side[:, 1])]
            px = np.interp(yh, order[:, 1], order[:, 0])
            band.append((px, r[0][2] * 0 + float(np.interp(yh, order[:, 1], order[:, 2]))))
        t = []
        for (xa, za), (xb, zb) in zip(band, band[1:]):
            a0, a1 = np.array([xa + 0.002, yh - 0.005, za - 0.001]), np.array([xa + 0.002, yh + 0.005, za - 0.001])
            b0, b1 = np.array([xb + 0.002, yh - 0.005, zb - 0.001]), np.array([xb + 0.002, yh + 0.005, zb - 0.001])
            t += facing([[a0, b0, b1], [a0, b1, a1]], (1, 0, -0.6))
        self.add("linse", t, (0.62, 0.30, 0.07), 60)
        yb = y - h * 0.34
        a = [(bx - 0.03, yb - 0.022, z - 0.03), (bx - 0.03, yb - 0.022, z + 0.05), (bx - 0.03, yb + 0.016, z + 0.05), (bx - 0.03, yb + 0.016, z - 0.03)]
        b = [(x0 + 0.045, yb - 0.006, z - 0.02), (x0 + 0.045, yb - 0.006, z + 0.04), (x0 + 0.045, yb + 0.030, z + 0.04), (x0 + 0.045, yb + 0.030, z - 0.02)]
        self.add("plastic", loft([spline(a, 4), spline(b, 4)], False, False), bc.DARK, 60)

    def _pipe(self, x, y, z, r, seg=36):
        prof = [(-0.16, r * 0.97), (-0.004, r), (0.002, r * 0.985), (0.004, r * 0.95), (0.001, r * 0.915), (-0.07, r * 0.90)]
        self.add("metal", revolve(prof, seg, "z", (x, y, z), inward=True), bc.SILVER, 50)
        self.add("plastic", revolve([(-0.07, r * 0.90), (-0.07, 0.0)], seg, "z", (x, y, z), inward=True), bc.BLACK, 0)


# ------------------------------------------------------------------ Räder
def tire(prims, r, w, rim, side, c):
    """Reifen mit runder Schulter und UV in Metern (u Umfang, v quer von der Außenflanke zur Innenflanke); das Profil zeichnet der Shader."""
    h = r - rim
    prof = [(0.440, rim - 0.006), (0.462, rim + 0.004), (0.470, rim + h * 0.10), (0.492, rim + h * 0.30), (0.500, rim + h * 0.48), (0.496, rim + h * 0.66),
            (0.478, rim + h * 0.82), (0.452, rim + h * 0.92), (0.415, r - 0.0025), (0.360, r), (0.18, r), (0.0, r), (-0.18, r), (-0.36, r), (-0.415, r - 0.0025),
            (-0.47, rim + h * 0.85), (-0.50, rim + h * 0.5), (-0.455, rim - 0.004)]
    p = np.array([(x * w, q) for x, q in prof])
    tan = np.gradient(p, axis=0)
    nrm = np.stack([-tan[:, 1], tan[:, 0]], axis=1)
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
    if nrm[10, 1] < 0:
        nrm = -nrm
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    arc -= arc[11]                                  # 0 = Mitte der Lauffläche
    seg = 64
    a = np.linspace(0, math.tau, seg + 1)
    P = np.array([[(side * x, math.sin(q) * rr, math.cos(q) * rr) for q in a] for x, rr in p]) + c
    N = np.array([[(side * nx, math.sin(q) * nr, math.cos(q) * nr) for q in a] for nx, nr in nrm])
    U = np.array([[(q * r, v) for q in a] for v in arc])
    i = np.arange((len(p)) * (seg + 1)).reshape(len(p), seg + 1)
    q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], axis=-1).reshape(-1, 4)
    tri = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    pp, nn = P.reshape(-1, 3), N.reshape(-1, 3)
    fn = np.cross(pp[tri[:, 1]] - pp[tri[:, 0]], pp[tri[:, 2]] - pp[tri[:, 0]])
    flip = np.einsum("ij,ij->i", fn, nn[tri[:, 0]]) < 0
    tri[flip] = tri[flip][:, ::-1]
    flank = np.clip((r - np.hypot(pp[:, 1] - c[1], pp[:, 2] - c[2])) / h, 0, 1)      # Farbe.r: 0 Lauffläche bis 1 Wulst
    prims.append(Primitive(M["gummi"], pp, tri.reshape(-1), nn, np.stack([flank, flank * 0, flank * 0], axis=1), U.reshape(-1, 2)))


def wheel(mesh, prims, spec, side, center):
    r, w = spec["radius"], spec["tire"]
    rim = r - spec.get("sidewall", 0.085)
    col = np.array(spec.get("rim_color", bc.SILVER))
    lip = spec.get("lip_color", tuple(np.minimum(col * 1.5, 0.75)))
    c = np.asarray(center, np.float64)
    tire(prims, r, w, rim, side, c)

    def rev(m, prof, color, seg=48, angle=40, inward=False):
        mesh.tris(m, revolve(prof, seg, "x", c, side, inward=inward), color, angle)
    F, B = M["felge"], bc.MATS["plastic"]
    # Horn mit Wulst, dann das Bett nach innen
    rev(F, [(w * 0.445, rim - 0.006), (w * 0.468, rim - 0.003), (w * 0.476, rim - 0.008), (w * 0.470, rim - 0.015), (w * 0.452, rim - 0.018), (w * 0.44, rim * 0.925)], lip, 56, 60)
    rev(F, [(w * 0.44, rim * 0.925), (w * 0.10, rim * 0.90), (-w * 0.12, rim * 0.88)], tuple(col * 0.55), 40, 60)
    rev(B, [(-w * 0.12, rim * 0.88), (-w * 0.12, 0.0)], bc.BLACK, 28)
    disc = rim * 0.72
    rev(M["reflektor"], [(w * 0.030, disc), (w * 0.030, rim * 0.36)], (0.36, 0.35, 0.34), 40)
    rev(B, [(w * 0.030, rim * 0.36), (w * 0.05, rim * 0.33), (w * 0.05, 0.0)], (0.09, 0.085, 0.08), 28)
    rev(B, [(-w * 0.03, disc), (w * 0.03, disc)], (0.10, 0.095, 0.09), 40, 0)
    cal = spec.get("caliper", (0.10, 0.10, 0.11)) or (0.10, 0.10, 0.11)
    rings = []                                       # Bremssattel: Bogen über der Scheibe
    for a in np.linspace(0.10, 1.05, 9):
        e = math.sin(math.pi * (a - 0.10) / 0.95) ** 0.35
        sec = [(w * 0.02, disc * 0.66), (w * 0.17 * e, disc * 0.68), (w * 0.20 * e, disc * 0.86), (w * 0.16 * e, disc * 1.05), (w * 0.02, disc * 1.09)]
        rings.append([c + np.array([side * x, math.sin(a) * q, math.cos(a) * q]) for x, q in sec])
    mesh.tris(bc.MATS["gloss"], loft(rings), cal, 45)
    # Speichen: gerundeter Querschnitt, an Nabe und Horn weich angebunden
    from car_wheels import RIMS
    st = RIMS[spec.get("rim", "fuenf")]
    n, split, k_r = st["n"], st["split"], rim / 0.26
    wi, wo = st["w"][0] * k_r, st["w"][1] * k_r
    x_rim, x_hub = w * 0.446, w * 0.446 - st["dish"]
    out_r, hub_r = rim * 0.935, rim * 0.15
    fork = st.get("fork", 0.0)
    sec = [(-1.0, -0.030), (-1.0, -0.006), (-0.86, -0.0015), (-0.55, 0.0004), (0.0, 0.0), (0.55, 0.0004), (0.86, -0.0015), (1.0, -0.006), (1.0, -0.030), (0.45, -0.040), (-0.45, -0.040)]
    for k in range(n):
        base = math.tau * k / n
        for o in ((-split / 2, split / 2) if split else (0.0,)):
            rings = []
            for f in (0.0, 0.06, 0.16, 0.30, 0.45, 0.60, 0.75, 0.87, 0.95, 1.0):
                rad = hub_r + (out_r - hub_r) * f
                ang = base + (o * max(0.0, f - fork * 0.5) / (1 - fork * 0.5) if fork else o * (0.35 + 0.65 * f) + st["twist"] * f)
                x = x_hub + (x_rim - x_hub) * f * f + 0.007 * math.sin(math.pi * f)
                hw = (wi + (wo - wi) * f) * (1.0 + 0.55 * (1 - f) ** 6 + 0.45 * float(smooth01((f - 0.8) / 0.2)))
                ta = np.array([0, math.cos(ang), -math.sin(ang)])
                ra = np.array([0, math.sin(ang), math.cos(ang)])
                rings.append([c + np.array([side * (x + dx), 0, 0]) + ra * rad + ta * hw * u * (1.0 if dx > -0.02 else 1.12) for u, dx in sec])
            mesh.tris(F, loft(rings, False, True), tuple(col), 38)
    # Nabe, Kappe, Schrauben in Senkungen
    rev(F, [(x_hub - 0.03, rim * 0.25), (x_hub - 0.004, rim * 0.245), (x_hub + 0.003, rim * 0.225), (x_hub + 0.0035, rim * 0.115)], tuple(col), 36, 50, True)
    rev(bc.MATS["gloss"], [(x_hub + 0.0035, rim * 0.115), (x_hub + 0.009, rim * 0.110), (x_hub + 0.012, rim * 0.095), (x_hub + 0.0135, 0.0)], bc.PIANO, 28, 50, True)
    for k in range(st["nuts"]):
        a = math.tau * (k + 0.5) / st["nuts"]
        p = np.array([side * (x_hub + 0.0045), math.sin(a) * rim * 0.172, math.cos(a) * rim * 0.172]) + c
        ring = [p + np.array([0, math.sin(b), math.cos(b)]) * 0.0125 for b in np.linspace(0, math.tau, 12, endpoint=False)]
        mesh.tris(B, facing([[p, ring[i], ring[(i + 1) % 12]] for i in range(12)], (side, 0, 0)), bc.BLACK, 0)
        hexa = [p + np.array([side * 0.004, math.sin(b) * 0.0088, math.cos(b) * 0.0088]) for b in np.linspace(0, math.tau, 6, endpoint=False)]
        low = [q - np.array([side * 0.004, 0, 0]) for q in hexa]
        mesh.tris(M["reflektor"], loft([low, hexa], False, True), (0.42, 0.42, 0.43), 20)


# ------------------------------------------------------------------ Verdeckung
def occlusion(prims, rays=72, reach=0.55):
    """Je Ecke: Anteil der Halbkugel, der bis `reach` Meter frei ist (dazu der Boden bei y = 0). Durchsichtiges zählt nicht."""
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    V, F, o = [], [], 0
    for p in prims:
        if p.material.blend:
            continue
        V.append(p.position)
        F.append(p.index.reshape(-1, 3) + o)
        o += len(p.position)
    g = np.array([(-9, 0, -9), (9, 0, -9), (9, 0, 9), (-9, 0, 9)], np.float32)
    V.append(g)
    F.append(np.array([[0, 1, 2], [0, 2, 3]]) + o)
    ray = RayMeshIntersector(trimesh.Trimesh(np.concatenate(V), np.concatenate(F), process=False))
    k = np.arange(rays) + 0.5
    ph, z = k * math.pi * (3 - math.sqrt(5)), np.sqrt(1 - k / rays)                     # cosinus-gewichtet
    loc = np.stack([np.cos(ph) * np.sqrt(1 - z * z), np.sin(ph) * np.sqrt(1 - z * z), z], axis=1)
    for p in prims:
        n = p.normal.astype(np.float64)
        up = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1, 0]], [[1.0, 0, 0]])
        t = np.cross(up, n)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        b = np.cross(n, t)
        d = (loc[None, :, 0:1] * t[:, None] + loc[None, :, 1:2] * b[:, None] + loc[None, :, 2:3] * n[:, None]).reshape(-1, 3)
        s = np.repeat(p.position + n * 0.0025, rays, axis=0)
        ao = np.ones(len(s))
        for i in range(0, len(s), 400000):
            hit, idx, _tri = ray.intersects_location(s[i:i + 400000], d[i:i + 400000], multiple_hits=False)
            if len(hit):
                dist = np.linalg.norm(hit - s[i:i + 400000][idx], axis=1)
                ao[i + idx] = np.clip(dist / reach, 0, 1) ** 0.6
        ao = ao.reshape(-1, rays).mean(axis=1)
        p.uv2 = np.stack([ao, np.zeros(len(ao))], axis=1).astype(np.float32)
        if p.uv is None:
            p.uv = np.zeros((len(ao), 2), np.float32)


def build(name, folder):
    global PAINT_WALL
    spec = SPECS[name]
    bc.Patch, bc.Field = FinePatch, FineField
    bc.rounded = lambda pts, r, seg=6: ck.rounded(pts, r, 6)
    car = Fein(name, spec)
    PAINT_WALL = car.paint
    car.plates = []
    car.build()
    tires = []
    for (x, z) in car.wheel_specs().values():
        wheel(car.mesh, tires, spec, 1 if x > 0 else -1, (x, spec["radius"], z))
    prims = car.mesh.primitives() + tires
    for q, sg in car.plates:
        idx = [0, 1, 2, 0, 2, 3]
        prims.append(Primitive(M["schild"], q, idx, [(0, 0, sg)] * 4, [WHITE] * 4, [(0, 1), (1, 1), (1, 0), (0, 0)]))
    occlusion(prims)
    # Reifen und Schilder je zu einem Teil zusammenlegen
    out = {}
    for p in prims:
        out.setdefault(p.material.key(), []).append(p)
    merged = []
    for ps in out.values():
        off = np.cumsum([0] + [len(p.position) for p in ps[:-1]])
        cat = lambda k: np.concatenate([getattr(p, k) for p in ps])  # noqa: E731, B023
        merged.append(Primitive(ps[0].material, cat("position"), np.concatenate([p.index + o for p, o in zip(ps, off)]), cat("normal"), cat("color"), cat("uv"), cat("uv2")))
    w = Writer()
    w.compact = True
    size = w.write(Path(folder) / f"auto_{name}.glb", [Node("Auto", merged)])
    tris = {p.material.name: len(p.index) // 3 for p in merged}
    print(f"  {name}: {size / 1024:.0f} KB, {sum(tris.values())} Dreiecke {tris}")


if __name__ == "__main__":
    folder, names = OUT, []
    for a in sys.argv[1:]:
        if a.startswith("--ziel="):
            folder = Path(a[7:])
        else:
            names.append(a)
    for nm in names or ("limousine", "kombi", "klein"):
        build(nm, folder)
