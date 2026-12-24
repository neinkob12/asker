"""Gemeinsames für die Dienstwagen (`betrieb_wagen.py`) und ihre Teile (`betrieb_teile.py`), aufgerufen von `build_betrieb.py`.

`Hull` ist das `Prism` des Löschfahrzeugs mit eigener Außenrichtung (gilt auch für niedrige und eingezogene Profile). `Wagon` trägt die
Bausteine, die alle Wagen teilen: Radkästen, Kotflügel, Rahmen, Seitenschutz, Heckleuchten, Spiegel, Fahrerhaus und offene Fächer.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import AMBER, ANTHRA, BLACK, DARK, DRL, GREY, LENS, MATS, PIANO, RED, RED_LIT, REVERSE, SILVER, WHITE, Field  # noqa: E402,F401
from build_firetruck import Prism  # noqa: E402
from build_rescue import MATS as KIT_MATS, P, lin, pipe, softbox, strap  # noqa: E402,F401
from car_kit import (LineString, Mesh, Patch, Polygon, box, catmull, facing, lerp, loft, plain_box, polys, rbox, revolve, rot_x, rot_y, rot_z,  # noqa: E402,F401
                     rounded, smooth01, triangulate, tube, unary_union)
from glb import Material, Node, Writer  # noqa: E402,F401

M = dict(MATS)
M["paint"] = Material("paint", (0.8, 0.8, 0.8, 1.0), metallic=0.35, roughness=0.32)
M["marking"] = Material("marking", (0.93, 0.93, 0.9, 1.0), metallic=0.0, roughness=0.45)
M["rubber"] = Material("rubber", (1, 1, 1, 1), 0.0, 0.85)
PANEL = (0.86, 0.87, 0.88)
WARN_RED = lin("#b3140d")
SIGNAL = lin("#ea5a12")
FRAME = (0.020, 0.021, 0.023)
STEEL = lin("#8d9398")


class Hull(Prism):
    """Seitenprofil, quer gezogen. Außen ist links vom Weg vorn unten → Dach → hinten unten, an jeder Stelle des Profils."""

    def __init__(self, mesh, prof, radii, hw, fil, bow=0.0, detail=1, shade=None, paint=None):
        super().__init__(mesh, prof, radii, hw, fil, bow, detail, shade, False, paint)
        self.top.out = self.out

    def out(self, q, side=0.0):
        a, b = self.pts[:-1], self.pts[1:]
        d = b - a
        ln = np.maximum((d * d).sum(1), 1e-12)
        p = np.array([q[2], q[1]])
        k = np.clip(((p - a) * d).sum(1) / ln, 0, 1)
        i = int(np.argmin(np.linalg.norm(a + d * k[:, None] - p, axis=1)))
        n = np.array([-d[i][1], d[i][0]]) / math.sqrt(ln[i])
        return np.array([side, n[1], n[0]])

    def _in(self, t, a):
        """Rand der Seitenfläche. Bei gewölbter Front um die Wölbung zurückgesetzt, sonst schlägt die runde Ecke um (Zacken an der A-Säule)."""
        z, y = super()._in(t, a)
        if self.bow and 0 <= t <= self.T:
            z += float(smooth01((self.z_mid - self.at(t)[0]) / 0.6)) * self.bow
        return z, y

    def edge(self, t, w):
        p1, b = self._in(t, self.fil), self.skin(t, self.hw - self.fil)
        return (1 - w) ** 2 * np.array([self.hw, p1[1], p1[0]]) + 2 * w * (1 - w) * self.skin(t, self.hw) + w * w * b

    def finish(self):
        self.top_f.finish(self.paint)
        for f in self.sides:
            f.finish(self.paint)
        e = Patch(self.mesh, self.edge, self.ts, [0, 0.5, 1] if self.detail else [0, 1], lambda q: self.out(q, 1.0), shade=self.shade)
        e.fill(self.paint, box(0, 0, self.T, 1))


class Wagon:
    HW, R, ARCH, AXLES, WX = 1.225, 0.42, 0.52, (-2.7, 1.8), 1.0
    SPEC: dict = {}

    def __init__(self, detail):
        self.d = detail
        self.mesh = Mesh()
        self.build()

    def wheel_specs(self):
        (f, r), x = self.AXLES, self.WX
        return {"fl": (-x, f), "fr": (x, f), "rl": (-x, r), "rr": (x, r)}

    @staticmethod
    def shade(p):
        g = 0.72 + 0.28 * float(smooth01((p[1] - 0.5) / 0.9))
        return (g, g, g)

    def m(self, name):
        return M[name if self.d or name not in ("gloss", "rubber") else "plastic"]

    def add(self, m, tris, color=WHITE, angle=35, mirror=False):
        self.mesh.tris(self.m(m), tris, color, angle, mirror)

    def rb(self, m, c, size, bevel=0.01, color=WHITE, mirror=False, rot=None):
        self.add(m, rbox(c, size, bevel, rot) if self.d and bevel else plain_box(c, size, rot), color, 35 if self.d else 0, mirror)

    def chip(self, m, c, size, axis, color=WHITE, mirror=False, taper=0.82):
        """Kleines aufgesetztes Teil (Leuchte, Öse) mit schrägen Flanken, ohne Rückseite: 10 Dreiecke. `axis` 0/1/2 (x, y, z), -3 = nach -z."""
        k, sg = (2, -1) if axis == -3 else (axis, 1)
        o1, o2 = (k + 1) % 3, (k + 2) % 3
        c, h = np.asarray(c, float), np.asarray(size, float) / 2
        rings = []
        for q, f in ((-1, 1.0), (1, taper)):
            ring = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v = np.zeros(3)
                v[k], v[o1], v[o2] = sg * q * h[k], a * h[o1] * f, b * h[o2] * f
                ring.append(c + v)
            rings.append(ring)
        self.add(m, loft(rings, False, True), color, 20, mirror)

    def pipe(self, m, path, r, color=SILVER, sides=6, mirror=False, caps=True):
        if self.d:
            self.add(m, pipe(path, r, sides, caps), color, 50, mirror)

    def quad(self, m, a, b, c, d, want, color=WHITE, mirror=False):
        self.add(m, facing([[a, b, c], [a, c, d]], want), color, 0, mirror)

    # ------------------------------------------------------------------ Räder und Rahmen
    def arch(self, z):
        n = 14 if self.d else 5
        a, r = self.ARCH, self.R
        pts = [(z - a * math.cos(math.pi * k / n), r + a * math.sin(math.pi * k / n)) for k in range(n + 1)]
        return pts, Polygon([(z - a, 0)] + pts + [(z + a, 0)])

    def well(self, z, y0, hw=None, deep=0.55, lip=True):
        """Radkasten in einer Flanke bei ±hw."""
        hw = hw or self.HW
        a, r = self.ARCH, self.R
        pts, _ = self.arch(z)
        pts = [(z - a, y0)] + [p for p in pts if p[1] > y0] + [(z + a, y0)]
        t, rim = [], []
        for (za, ya), (zb, yb) in zip(pts, pts[1:]):
            c = np.array([0, r, z]) - np.array([0, (ya + yb) / 2, (za + zb) / 2])
            i = hw - deep
            t += facing([[(hw, ya, za), (hw, yb, zb), (i, yb, zb)], [(hw, ya, za), (i, yb, zb), (i, ya, za)]], c)
            if self.d and lip:
                o = lambda zz, yy, q: np.array((hw + 0.016, r + (yy - r) * q, z + (zz - z) * q))  # noqa: E731,B023
                rim += facing([[o(za, ya, 1), o(zb, yb, 1), o(zb, yb, 1.09)], [o(za, ya, 1), o(zb, yb, 1.09), o(za, ya, 1.09)]], (1, 0, 0))
                p, q = o(za, ya, 1.09), o(zb, yb, 1.09)
                rim += facing([[p, q, q - (0.018, 0, 0)], [p, q - (0.018, 0, 0), p - (0.018, 0, 0)]], -c)
        self.add("plastic", t, BLACK, 50, True)
        if rim:
            self.add("plastic", rim, DARK, 40, True)

    def fender(self, z, x0, x1, a0=8, a1=172, gap=0.055, color=DARK):
        """Freistehender Kotflügel über einem Hinterrad: gebogenes Blech mit Rand und Halter zum Rahmen."""
        r0 = self.R + gap
        n = 12 if self.d else 4
        rings = []
        for k in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * k / n)
            u = np.array([0, math.sin(a), -math.cos(a)])
            c = np.array([0, self.R, z])
            rings.append([c + u * r0 + (x0, 0, 0), c + u * r0 + (x1, 0, 0), c + u * (r0 + 0.018) + (x1, 0, 0), c + u * (r0 + 0.018) + (x0, 0, 0)])
        self.add("plastic", loft(rings), color, 40, True)

    def frame(self, z0, z1, y=0.72, h=0.22, x=0.42):
        """Leiterrahmen mit Querträgern, Achsen und Kardanwelle."""
        if not self.d:
            self.rb("plastic", (0, y - 0.06, (z0 + z1) / 2), (1.1, h + 0.1, z1 - z0), 0, FRAME)
            return
        self.rb("plastic", (x, y, (z0 + z1) / 2), (0.08, h, z1 - z0), 0.01, FRAME, True)
        for z in np.linspace(z0 + 0.15, z1 - 0.15, 6):
            self.add("plastic", plain_box((0, y, z), (2 * x, h * 0.7, 0.07)), FRAME, 0)
        for z in self.AXLES:
            self.pipe("plastic", [(-self.WX + 0.05, self.R, z), (self.WX - 0.05, self.R, z)], 0.065, FRAME, 8)
            self.rb("plastic", (x + 0.02, (self.R + y) / 2, z), (0.07, y - self.R, 0.9), 0, FRAME, True)
        self.add("plastic", revolve([(-0.17, 0), (-0.15, 0.13), (0, 0.17), (0.15, 0.13), (0.17, 0)], 8, "x", (0, self.R, self.AXLES[1])), FRAME, 50)
        self.pipe("plastic", [(0, y - 0.05, self.AXLES[0] + 0.5), (0, self.R + 0.03, self.AXLES[1])], 0.045, FRAME, 6)

    def guard(self, z0, z1, x=None, ys=(0.46, 0.72)):
        """Seitlicher Unterfahrschutz: zwei Leisten an Pfosten."""
        x = x or self.HW - 0.05
        for y in ys:
            self.rb("metal", (x, y, (z0 + z1) / 2), (0.03, 0.085, z1 - z0), 0, (0.42, 0.44, 0.46), True)
        if self.d:
            for z in (z0 + 0.12, z1 - 0.12):
                self.rb("plastic", (0, 0.80, z), (1.9, 0.05, 0.05), 0, FRAME)                 # Träger quer durch den Rahmen
                self.rb("plastic", (x - 0.035, 0.68, z), (0.04, 0.54, 0.05), 0, FRAME, True)
                self.rb("plastic", (x - 0.30, 0.90, z), (0.56, 0.05, 0.05), 0, FRAME, True)

    def lamps(self, x, y, z, w=0.36, h=0.13):
        """Heckleuchte: Gehäuse mit Blinker außen, Rückleuchte, Rückfahrlicht innen."""
        self.rb("plastic", (x, y, z - 0.03), (w + 0.03, h + 0.03, 0.08), 0.012, DARK, True)
        zz = z + 0.012
        for f0, f1, m, col in ((0.0, 0.24, "gloss", REVERSE), (0.26, 0.72, "light_rear", RED), (0.74, 1.0, "gloss", AMBER)):
            xa, xb = x - w / 2 + w * f0, x - w / 2 + w * f1
            if self.d:
                self.chip(m, ((xa + xb) / 2, y, zz), (xb - xa, h, 0.024), 2, col, True, 0.9)
            elif m == "light_rear":
                self.quad(m, (x - w / 2, y - h / 2, zz), (x + w / 2, y - h / 2, zz), (x + w / 2, y + h / 2, zz), (x - w / 2, y + h / 2, zz), (0, 0, 1), col, True)

    def plate(self, y, z, s, w=0.52, x=0.0):
        if self.d:
            self.chip("marking", (x, y, z - s * 0.024), (w, 0.11, 0.05), 2 if s > 0 else -3, WHITE, False, 0.985)

    def beacon(self, c, r=0.075):
        """Gehäuse einer Rundumkennleuchte (Sockel und gelbe Haube)."""
        c = np.asarray(c, float)
        if self.d:
            self.add("plastic", revolve([(-0.01, r * 1.15), (0.035, r * 1.1), (0.045, r)], 9, "y", c), DARK, 40)
            self.add("gloss", revolve([(0.04, r), (0.12, r * 0.96), (0.15, r * 0.75), (0.165, 0)], 9, "y", c), AMBER, 60)
        else:
            self.add("plastic", plain_box(c + (0, 0.075, 0), (r * 1.7, 0.16, r * 1.7)), AMBER, 0)

    def stripes(self, field, region, pitch=0.14, lean=1.0, colors=(WARN_RED,), m="plastic"):
        """Schräge Warnstreifen in einem Feld (Koordinaten der Fläche); der Rest wird weiß."""
        a0, b0, a1, b1 = region.bounds
        k = b0 - (a1 - a0) * abs(lean) - pitch * 2
        bars = []
        while k < b1 + (a1 - a0) * abs(lean) + pitch * 2:
            bars.append(Polygon([(a0, k), (a0, k + pitch / 2), (a1, k + pitch / 2 + (a1 - a0) * lean), (a1, k + (a1 - a0) * lean)]))
            k += pitch
        if self.d:
            field.put(unary_union(bars).intersection(region), self.m(m), colors[0])
        field.put(region, self.m("marking"), WHITE)

    # ------------------------------------------------------------------ offenes Fach (Laderaum, Einfüllwanne)
    def cavity(self, path, hw, color, wall, m="plastic", end=None):
        """Innenhaut: `path` (z, y) läuft von der Unterkante der Öffnung innen herum zur Oberkante, quer ±hw; dazu die Seitenwände."""
        t, cols = [], []
        n = len(path)
        mid = np.mean(path, axis=0)
        for k, ((za, ya), (zb, yb)) in enumerate(zip(path, path[1:])):
            d = np.array([zb - za, yb - ya])
            nn = np.array([-d[1], d[0]])
            c = np.array([(za + zb) / 2, (ya + yb) / 2])
            if nn @ (mid - c) < 0:
                nn = -nn
            t += facing([[(0, ya, za), (hw, ya, za), (hw, yb, zb)], [(0, ya, za), (hw, yb, zb), (0, yb, zb)]], (0, nn[1], nn[0]))
            q = color(c[0], c[1]) if callable(color) else color
            cols += [[q] * 3] * 2
        self.add(m, t, np.array(cols, float), 40 if self.d else 0, True)
        v, idx = triangulate(Polygon(path).buffer(0))
        side = facing([[(hw, v[i][1], v[i][0]) for i in tri] for tri in idx], (-1, 0, 0))
        col = np.array([[wall(p[2], p[1]) if callable(wall) else wall for p in tri] for tri in side], float)
        self.add(m, side, col, 0, True)
        del n, end

    # ------------------------------------------------------------------ Fahrerhaus
    def mirrors(self, c, z, y, hw, drop=0.36):
        if not self.d:
            self.rb("plastic", (hw + 0.10, y, z), (0.18, drop, 0.10), 0, DARK, True)
            return
        self.add("plastic", pipe([(hw - 0.03, y + drop * 0.62, z + 0.20), (hw + 0.09, y + drop * 0.66, z + 0.02), (hw + 0.10, y + drop * 0.4, z)], 0.015, 5), DARK, 50, True)
        self.add("plastic", pipe([(hw - 0.03, y - drop * 0.62, z + 0.10), (hw + 0.09, y - drop * 0.64, z + 0.01), (hw + 0.10, y - drop * 0.4, z)], 0.013, 5), DARK, 50, True)
        self.add("gloss", softbox((hw + 0.10, y, z), (0.18, drop, 0.10), 0.035, 1), PIANO, 60, True)
        zz = z + 0.0515
        for y0, y1 in ((y - drop * 0.42, y - drop * 0.12), (y - drop * 0.08, y + drop * 0.42)):
            self.quad("metal", (hw + 0.03, y0, zz), (hw + 0.17, y0, zz), (hw + 0.17, y1, zz), (hw + 0.03, y1, zz), (0, 0, 1), (0.42, 0.47, 0.53), True)

    def cab(self, zf, zb, yb, ys, yt, hw, rake=0.24, glass=None, side_y=None, doors=(), wins=(), grille=None, lamp_y=None, band=None, bow=0.09, wipe=2, fil=0.075):
        """Fahrerhaus: `zf`/`zb` vorn/hinten, `yb` Unterkante, `ys` Knick unter der Scheibe, `yt` Dach. `wins` Vielecke der Seitenfenster, `doors` Fugen."""
        d = self.d
        c = Hull(self.mesh, [(zf, yb), (zf, ys), (zf + rake, yt - 0.13), (zf + rake + 0.17, yt), (zb, yt), (zb, yb)], [0.20, 0.10, 0.08, 0.07], hw, fil, bow, d, self.shade)
        tf, sf, t = c.top_f, c.side_f, c.t_front
        g0, g1 = glass
        w0, w1 = hw - 0.12, hw - 0.16
        pane = rounded([(t(g0), -0.4), (t(g0), w0), (t(g1), w1), (t(g1), -0.4)], 0.07 if d else 0)
        tf.put(pane, M["glass"], WHITE)
        if d:
            tf.put(pane.buffer(0.022), M["plastic"], BLACK)
        if grille:
            y0, y1, x0, bars = grille
            gr = rounded([(t(y0), -0.4), (t(y0), x0), (t(y1), x0 + 0.05), (t(y1), -0.4)], 0.03 if d else 0)
            if d:
                tf.put(gr, M["plastic"], BLACK, -0.045, (M["plastic"], DARK, lambda a, b: a[1] < 1e-6 and b[1] < 1e-6))
                for k in range(1, bars + 1):
                    q = t(lerp(y0, y1, k / (bars + 1)))
                    c.top.ribbon(M["gloss"], [(q, 0.0), (q, x0)], 0.026, PIANO, -0.010, thick=0.03)
                tf.put(gr.buffer(0.014), M["metal"], (0.35, 0.36, 0.38))
            else:
                tf.put(gr, M["plastic"], BLACK)
        if lamp_y:
            y0, y1, x0, x1 = lamp_y
            ym = (y0 + y1) / 2
            unit = rounded([(t(y0), x0), (t(y0), x1), (t(y1), x1 + 0.0), (t(y1 - 0.03), x0)], 0.03 if d else 0)
            if d:
                r = (y1 - y0) * 0.33
                for x in (lerp(x0, x1, 0.27), lerp(x0, x1, 0.72)):
                    ring = Polygon([(t(ym - 0.01) + r * math.sin(k * math.tau / 12), x + r * math.cos(k * math.tau / 12)) for k in range(12)])
                    tf.put(ring.buffer(-0.020), M["light_front"], LENS)
                    tf.put(ring, M["metal"], (0.55, 0.57, 0.62))
                tf.put(box(t(y0) + 0.012, x0 + 0.03, t(y0) + 0.034, x1 - 0.03), M["light_front"], DRL)
                tf.put(box(t(y1) - 0.045, x0 + 0.05, t(y1) - 0.022, x1 - 0.03), M["gloss"], AMBER)
                tf.put(unit, M["gloss"], PIANO)
                tf.put(unit.buffer(0.008), M["plastic"], BLACK)
            else:
                tf.put(unit, M["light_front"], (0.6, 0.62, 0.66))
        if d and band:                                   # Fuge der Frontklappe
            tf.put(box(t(band) - 0.004, -0.1, t(band) + 0.004, hw - 0.09), M["plastic"], BLACK)
        for ax in self.AXLES:
            if zf - 0.3 < ax < zb + 0.3:
                sf.put(self.arch(ax)[1], None, None)
        for w in wins:
            q = rounded(w, 0.05 if d else 0)
            sf.put(q, M["glass"], WHITE)
            if d:
                sf.put(q.buffer(0.020), M["plastic"], BLACK)
        if d and doors:
            sf.put(unary_union([LineString(q).buffer(0.005, cap_style=2, join_style=2) for q in doors]), M["plastic"], BLACK)
        if d:                                            # Wischer
            for k in range(wipe):
                xa = -w0 + 0.06 + k * (w0 * 0.98)
                xb = xa + w0 * 0.84
                pt = lambda y, x: c.skin(t(y), x) + np.array([0, 0.004, -0.015])  # noqa: E731
                self.add("plastic", tube([pt(g0 - 0.05, lerp(xa, xb, 0.75)), pt(g0 + 0.10, lerp(xa, xb, 0.45))], (0.012, 0.008), 4), DARK, 50)
                self.add("plastic", tube([pt(g0 + 0.05, xa), pt(g0 + 0.15, xb)], 0.009, 4), BLACK, 50)
        return c

    def handle(self, hw, y, z, w=0.18):
        """Türgriff mit Mulde."""
        if not self.d:
            return
        p = np.array([hw, y, z])
        self.add("plastic", rbox(p, (0.010, 0.085, w + 0.03), 0.004), BLACK, 30, True)
        self.add("plastic", pipe([p + (0.0, 0.01, -w * 0.45), p + (0.034, 0.01, -w * 0.34), p + (0.034, 0.01, w * 0.34), p + (0, 0.01, w * 0.45)], 0.011, 6, False), DARK, 50, True)

    def rail(self, m, a, b, off, r=0.013, color=SILVER, mirror=True):
        """Haltestange von a nach b, um `off` vor dem Blech."""
        if self.d:
            a, b, off = (np.asarray(v, float) for v in (a, b, off))
            u = (b - a) / np.linalg.norm(b - a) * 0.04
            self.add(m, pipe([a - off * 0.1, a + off * 0.8 + u * 0.3, a + off + u, b + off - u, b + off * 0.8 - u * 0.3, b - off * 0.1], r, 5, False), color, 50, mirror)
