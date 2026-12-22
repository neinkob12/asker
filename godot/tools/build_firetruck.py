#!/usr/bin/env python3
"""Baut das Löschfahrzeug (assets/vehicles/firetruck.glb), ohne Blender; Werkzeuge aus `car_kit.py`, Räder aus `car_wheels.py`.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_firetruck.py [--ziel=<Ordner>]

Hohes Fahrerhaus mit schräger Frontscheibe, Aufbau mit eingelassenen Rollläden, Radkästen, Leiter und Kästen auf dem Dach. Maße: 8,0 m
lang, 2,5 m breit (ohne Spiegel), 3,0 m hoch. Vorn ist -Z, y zeigt nach oben. Fahrerhaus und Aufbau sind je ein `Prism`: ein
Seitenprofil, quer gezogen, mit runden Kanten; Fenster, Leuchten, Fugen und Rollläden sind Felder in seinen Flächen.

Knoten wie bei den anderen Fahrzeugen: "Body", "Far" (grob, Räder eingebacken), "Wheel_fl/fr/rl/rr". Materialnamen für `CarModels`
(paint, glass, light_front, light_rear …), dazu "shutter" und "marking". Die Aufschrift kommt vom Verkehrssystem (`TrafficEmergency`).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import AMBER, ANTHRA, BLACK, DARK, DRL, GREY, LENS, MATS, OUT, PIANO, RED, RED_LIT, REVERSE, SILVER, WHITE, Field, assemble  # noqa: E402
from car_kit import LineString, Mesh, Patch, Polygon, box, facing, lerp, loft, rbox, rounded, smooth01, tube, unary_union  # noqa: E402
from glb import Material  # noqa: E402

M = dict(MATS)
M["paint"] = Material("paint", (0.72, 0.1, 0.08, 1.0), metallic=0.35, roughness=0.32)
M["shutter"] = Material("shutter", (0.74, 0.76, 0.78, 1.0), metallic=0.6, roughness=0.45)
M["marking"] = Material("marking", (0.93, 0.93, 0.9, 1.0), metallic=0.0, roughness=0.5)
YELLOW = (0.80, 0.62, 0.05)

HW = 1.25
FRONT, REAR = -2.45, 1.6
RADIUS = 0.5
ARCH = 0.62
WHEEL_X = 1.0
SPEC = {"radius": RADIUS, "tire": 0.40, "sidewall": 0.19, "rim": "stahl", "rim_color": (0.50, 0.51, 0.53)}


class Prism:
    """Seitenprofil (z, y) von vorn unten über das Dach bis hinten unten, quer auf ±hw gezogen. `round`: Radius je innerem Eckpunkt."""

    def __init__(self, mesh, prof, radii, hw, fil, bow=0.0, detail=1, shade=None):
        self.mesh, self.hw, self.fil, self.bow, self.detail = mesh, hw, fil, bow, detail
        self.shade = shade
        p = [np.array(q, np.float64) for q in prof]
        pts = [p[0]]
        for a, b, c, r in zip(p, p[1:], p[2:], radii):
            u, v = (a - b) / np.linalg.norm(a - b), (c - b) / np.linalg.norm(c - b)
            n = 5 if detail else 1
            for j in range(n + 1):
                t = j / n
                pts.append((1 - t) ** 2 * (b + u * r) + 2 * t * (1 - t) * b + t * t * (b + v * r))
        pts.append(p[-1])
        self.pts = np.array(pts)
        self.t = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.pts, axis=0), axis=1))])
        self.T = float(self.t[-1])
        self.z_mid = (self.pts[:, 0].min() + self.pts[:, 0].max()) / 2
        ts = list(self.t)
        self.ts = [t for k, t in enumerate(ts) if k == 0 or t - ts[k - 1] > 1e-4]
        out = lambda q: np.array([0, (q[1] - 1.6) * 0.9, q[2] - self.z_mid])  # noqa: E731
        xs = [0.0, hw * 0.45, hw * 0.8, hw] if detail and bow else [0.0, hw]
        self.top = Patch(mesh, self.skin, self.ts, xs, out, shade=shade)
        self.top_f = Field(self.top, box(0, 0, self.T, hw - fil))
        self.side = Patch(mesh, lambda z, y: np.array([hw, y, z]), [self.pts[:, 0].min() - 1, self.pts[:, 0].max() + 1], [0, 1.2, 1.9, 4], (1, 0, 0), shade=shade)
        inner = [self._in(t, fil) for t in self.ts]
        self.side_f = Field(self.side, Polygon(inner).buffer(0))

    def at(self, t):
        t = min(max(t, 0.0), self.T)
        return float(np.interp(t, self.t, self.pts[:, 0])), float(np.interp(t, self.t, self.pts[:, 1]))

    def _in(self, t, a):
        if t < 0 or t > self.T:              # über das Ende hinaus gerade weiter (für die Ableitung)
            e = 0.0 if t < 0 else self.T
            p, q = self._in(e, a), self._in(e + (0.01 if t < 0 else -0.01), a)
            k = abs(t - e) / 0.01
            return (p[0] + (p[0] - q[0]) * k, p[1] + (p[1] - q[1]) * k)
        z0, y0 = self.at(t - 0.004)
        z1, y1 = self.at(t + 0.004)
        d = np.array([z1 - z0, y1 - y0])
        d /= np.linalg.norm(d)
        z, y = self.at(t)
        q = np.array([z + d[1] * a, y - d[0] * a])
        if t <= 0 or t >= self.T:
            q[1] = y
        return tuple(q)

    def skin(self, t, x):
        z, y = self.at(t)
        if t < 0 or t > self.T:
            a, b = (self.pts[0], self.pts[1]) if t < 0 else (self.pts[-1], self.pts[-2])
            d = (a - b) / np.linalg.norm(a - b) * (abs(t) if t < 0 else t - self.T)
            z, y = z + d[0], y + d[1]
        k = float(smooth01((self.z_mid - z) / 0.6)) * self.bow
        return np.array([x, y, z + k * (x / self.hw) ** 2])

    def edge(self, t, w):
        z, y = self.at(t)
        a, b = self._in(t, self.fil), self.skin(t, self.hw - self.fil)
        p1 = np.array([self.hw, a[1], a[0]])
        c = np.array([self.hw, y, z]) + (self.skin(t, self.hw) - np.array([self.hw, y, z])) * 0.9
        return (1 - w) ** 2 * p1 + 2 * w * (1 - w) * c + w * w * b

    def t_front(self, y):
        """t zur Höhe y auf der Vorderseite."""
        k = int(np.argmax(self.pts[:, 1] > self.pts[:, 1].max() - 1e-6))
        return float(np.interp(y, self.pts[: k + 1, 1], self.t[: k + 1]))

    def t_back(self, y):
        k = len(self.pts) - int(np.argmax(self.pts[::-1, 1] > self.pts[:, 1].max() - 1e-6)) - 1
        return float(np.interp(-y, -self.pts[k:, 1], self.t[k:]))

    def finish(self):
        self.top_f.finish(M["paint"])
        self.side_f.finish(M["paint"])
        e = Patch(self.mesh, self.edge, self.ts, [0, 0.5, 1] if self.detail else [0, 1], lambda q: np.array([1.0, (q[1] - 1.6) * 0.6, (q[2] - self.z_mid) * 0.5]), shade=self.shade)
        e.fill(M["paint"], box(0, 0, self.T, 1))


class Truck:
    def __init__(self, detail):
        self.d = detail
        self.mesh = Mesh()
        self.build()

    def wheel_specs(self):
        return {"fl": (-WHEEL_X, FRONT), "fr": (WHEEL_X, FRONT), "rl": (-WHEEL_X, REAR), "rr": (WHEEL_X, REAR)}

    @staticmethod
    def shade(p):
        g = 0.70 + 0.30 * float(smooth01((p[1] - 0.6) / 0.9))
        return (g, g, g)

    def add(self, m, tris, color=WHITE, angle=35, mirror=False):
        self.mesh.tris(M[m if self.d or m != "gloss" else "plastic"], tris, color, angle, mirror)

    def rb(self, m, c, size, bevel, color=WHITE, mirror=False):
        if self.d:
            self.add(m, rbox(c, size, bevel), color, 35, mirror)
        else:
            from car_kit import plain_box
            self.add(m, plain_box(c, size), color, 0, mirror)

    def arch(self, z):
        n = 14 if self.d else 5
        pts = [(z - ARCH * math.cos(math.pi * k / n), RADIUS + ARCH * math.sin(math.pi * k / n)) for k in range(n + 1)]
        return pts, Polygon([(z - ARCH, 0)] + pts + [(z + ARCH, 0)])

    def well(self, z, y0):
        pts, _ = self.arch(z)
        pts = [(z - ARCH, y0)] + [p for p in pts if p[1] > y0] + [(z + ARCH, y0)]
        t, lip = [], []
        for (za, ya), (zb, yb) in zip(pts, pts[1:]):
            c = np.array([0, RADIUS, z]) - np.array([0, (ya + yb) / 2, (za + zb) / 2])
            t += facing([[(HW, ya, za), (HW, yb, zb), (0.62, yb, zb)], [(HW, ya, za), (0.62, yb, zb), (0.62, ya, za)]], c)
            if self.d:                       # Kotflügelrand aus Gummi
                o = lambda zz, yy, r: (HW + 0.018, RADIUS + (yy - RADIUS) * r, z + (zz - z) * r)  # noqa: E731,B023
                lip += facing([[o(za, ya, 1.0), o(zb, yb, 1.0), o(zb, yb, 1.07)], [o(za, ya, 1.0), o(zb, yb, 1.07), o(za, ya, 1.07)]], (1, 0, 0))
                p, q = np.array(o(za, ya, 1.07)), np.array(o(zb, yb, 1.07))
                lip += facing([[p, q, q - (0.018, 0, 0)], [p, q - (0.018, 0, 0), p - (0.018, 0, 0)]], -c)
        self.add("plastic", t, BLACK, 50, True)
        if lip:
            self.add("plastic", lip, DARK, 40, True)

    def build(self):
        self.chassis()
        self.cab()
        self.box_body()
        self.roof()

    def chassis(self):
        d = self.d
        self.rb("plastic", (0, 0.70, -0.1), (1.3, 0.34, 6.8), 0.02, BLACK)
        self.rb("plastic", (0, 0.62, -3.665), (2.5, 0.42, 0.34), 0.06, DARK)            # Stoßstange
        self.rb("plastic", (0, 0.61, -3.80), (1.46, 0.34, 0.20), 0.05, GREY)
        self.rb("plastic", (0, 0.55, 3.9), (2.4, 0.30, 0.40), 0.04, DARK)
        self.rb("plastic", (0, 0.735, 3.74), (2.3, 0.17, 0.12), 0.02, BLACK)
        self.add("marking", facing([[(-0.62, 0.56, -3.902), (0.62, 0.56, -3.902), (0.62, 0.66, -3.902)], [(-0.62, 0.56, -3.902), (0.62, 0.66, -3.902), (-0.62, 0.66, -3.902)]], (0, 0, -1)), WHITE, 0)
        self.add("marking", facing([[(-1.0, 0.50, 4.102), (1.0, 0.50, 4.102), (1.0, 0.60, 4.102)], [(-1.0, 0.50, 4.102), (1.0, 0.60, 4.102), (-1.0, 0.60, 4.102)]], (0, 0, 1)), WHITE, 0)
        if not d:
            return
        for x in (1.10,):                    # Nebelleuchten, Trittmulde
            self.add("light_front", rbox((x, 0.62, -3.833), (0.16, 0.11, 0.03), 0.012), LENS, 35, True)
        for z0, z1 in ((-1.52, -0.80), (2.32, 3.0)):          # Staukästen unter dem Aufbau
            self.add("plastic", rbox((1.02, 0.66, (z0 + z1) / 2), (0.36, 0.30, z1 - z0), 0.03), GREY, 35, True)
        self.add("metal", tube([(0.9, 0.56, -0.6), (0.9, 0.56, 0.4)], 0.13, 10), SILVER, 50, True)      # Kessel
        self.add("metal", tube([(1.02, 0.50, 0.50), (1.20, 0.50, 0.62)], 0.05, 8), ANTHRA, 50)

    def cab(self):
        d = self.d
        c = Prism(self.mesh, [(-3.60, 0.80), (-3.60, 1.84), (-3.28, 2.84), (-3.12, 2.98), (-1.60, 2.98), (-1.60, 0.80)], [0.22, 0.10, 0.07, 0.06], HW, 0.07, 0.10, d, self.shade)
        self.cab_p = c
        tf, sf = c.top_f, c.side_f
        t0, t1 = c.t_front(1.98), c.t_front(2.78)
        glass = rounded([(t0, -0.4), (t0, 1.10), (t1, 1.06), (t1, -0.4)], 0.06 if d else 0)
        if d:
            tf.put(glass, M["glass"], WHITE)
            tf.put(glass.buffer(0.02), M["plastic"], BLACK)
            gr = rounded([(c.t_front(1.18), -0.4), (c.t_front(1.18), 0.58), (c.t_front(1.66), 0.66), (c.t_front(1.66), -0.4)], 0.03)
            got = tf.put(gr, M["plastic"], BLACK, -0.05, (M["plastic"], DARK, lambda a, b: a[1] < 1e-6 and b[1] < 1e-6))
            for k in range(1, 6):
                t = c.t_front(1.18 + 0.48 * k / 6)
                c.top.ribbon(M["gloss"], [(t, 0.0), (t, 0.57)], 0.030, PIANO, -0.012)
            c.top.ribbon(M["metal"], [(c.t_front(1.71), 0.0), (c.t_front(1.71), 0.66)], 0.02, SILVER, 0.006)
            del got
            lamp = rounded([(c.t_front(1.20), 0.70), (c.t_front(1.20), 1.12), (c.t_front(1.58), 1.16), (c.t_front(1.52), 0.74)], 0.03)
            for x, r in ((0.82, 0.075), (1.01, 0.075)):
                ring = Polygon([(c.t_front(1.37) + r * math.sin(k * math.tau / 12), x + r * math.cos(k * math.tau / 12)) for k in range(12)])
                tf.put(ring.buffer(-0.022), M["light_front"], LENS)
                tf.put(ring, M["metal"], (0.55, 0.57, 0.62))
            tf.put(LineString([(c.t_front(1.24), 0.73), (c.t_front(1.24), 1.09)]).buffer(0.012, cap_style=2), M["light_front"], DRL)
            tf.put(LineString([(c.t_front(1.50), 0.77), (c.t_front(1.54), 1.11)]).buffer(0.012, cap_style=2), M["gloss"], AMBER)
            tf.put(lamp, M["gloss"], PIANO)
            tf.put(box(c.t_front(0.92), -0.1, c.t_front(1.02), 1.05), M["marking"], WHITE)
            tf.put(box(c.t_front(1.74) - 0.004, -0.1, c.t_front(1.74) + 0.004, 1.17), M["plastic"], BLACK)
        else:
            tf.put(glass, M["glass"], WHITE)
            tf.put(box(c.t_front(1.18), -0.4, c.t_front(1.66), 0.62), M["plastic"], BLACK)
            tf.put(box(c.t_front(1.22), 0.72, c.t_front(1.54), 1.12), M["light_front"], (0.6, 0.62, 0.66))
        # Seite: Fenster, Türen, Radlauf
        _, a = self.arch(FRONT)
        sf.put(a, None, None)
        sf.put(box(-9, 0, 9, 0.80), None, None)
        w1 = rounded([(-3.24, 2.02), (-2.40, 2.02), (-2.40, 2.72), (-3.13, 2.72), (-3.30, 2.20)], 0.05 if d else 0)
        w2 = rounded([(-2.26, 2.02), (-1.74, 2.02), (-1.74, 2.72), (-2.26, 2.72)], 0.05 if d else 0)
        for w in (w1, w2):
            sf.put(w, M["glass"], WHITE)
            if d:
                sf.put(w.buffer(0.018), M["plastic"], BLACK)
        if d:
            lines = [[(-3.36, 0.80), (-3.36, 1.90), (-3.20, 2.80), (-2.33, 2.80), (-2.33, 0.80)], [(-2.33, 2.80), (-1.67, 2.80), (-1.67, 0.80)], [(-3.36, 1.10), (-1.67, 1.10)]]
            sf.put(unary_union([LineString(q).buffer(0.005, cap_style=2, join_style=2) for q in lines]), M["plastic"], BLACK)
            sf.put(box(-3.33, 1.20, -1.62, 1.29), M["marking"], WHITE)
            for z in (-2.50, -1.84):
                p = np.array([HW, 1.82, z])
                self.add("plastic", rbox(p, (0.012, 0.09, 0.20), 0.004), BLACK, 30, True)
                self.add("metal", tube([p + (0.0, 0.01, -0.08), p + (0.035, 0.01, -0.06), p + (0.035, 0.01, 0.06), p + (0, 0.01, 0.08)], 0.011, 5, False), SILVER, 50, True)
            for z in (-3.40, -2.29):                 # Haltestangen
                y1 = 1.80 if z < -3 else 2.65
                self.add("metal", tube([(HW, y1 - 0.62, z), (HW + 0.045, y1 - 0.58, z), (HW + 0.045, y1, z), (HW, y1 + 0.04, z)], 0.013, 5, False), SILVER, 50, True)
            for y in (0.52, 0.86):                   # Tritte hinter dem Rad
                self.add("plastic", rbox((HW - 0.10, y, -1.70), (0.26, 0.05, 0.18), 0.012), GREY, 35, True)
        c.finish()
        self.well(FRONT, 0.80)
        # Spiegel: Arm, Gehäuse, Glas
        mz = -3.42
        if d:
            self.add("plastic", tube([(HW - 0.03, 2.62, -3.20), (HW + 0.08, 2.64, mz), (HW + 0.09, 2.45, mz)], 0.016, 6), DARK, 50, True)
            self.add("plastic", tube([(HW - 0.03, 2.05, -3.38), (HW + 0.08, 2.05, mz), (HW + 0.09, 2.15, mz)], 0.014, 6), DARK, 50, True)
            self.add("gloss", rbox((HW + 0.075, 2.30, mz), (0.18, 0.40, 0.11), 0.035), PIANO, 40, True)
            self.add("metal", facing([[(HW + 0.0, 2.13, mz + 0.056), (HW + 0.15, 2.13, mz + 0.056), (HW + 0.15, 2.47, mz + 0.056)],
                                      [(HW + 0.0, 2.13, mz + 0.056), (HW + 0.15, 2.47, mz + 0.056), (HW + 0.0, 2.47, mz + 0.056)]], (0, 0, 1)), (0.42, 0.47, 0.53), 0, True)
            for x0, x1 in ((-0.90, -0.10), (0.08, 0.88)):          # Wischer
                pt = lambda y, x: c.skin(c.t_front(y), x) + np.array([0, 0.004, -0.014])  # noqa: E731
                self.add("plastic", tube([pt(1.92, (x0 + x1) / 2), pt(2.06, lerp(x0, x1, 0.4))], (0.012, 0.008), 4), DARK, 50)
                self.add("plastic", tube([pt(2.02, x0), pt(2.10, x1)], 0.009, 4), BLACK, 50)
            for x in (0.55, 0.0):                                    # Begrenzungsleuchten unter der Dachkante
                q = c.skin(c.t_front(2.90), x)
                self.add("gloss", rbox(q, (0.12, 0.03, 0.04), 0.008), AMBER, 30, x > 0)
        else:
            self.rb("plastic", (HW + 0.075, 2.30, mz), (0.18, 0.40, 0.11), 0, DARK, True)

    def box_body(self):
        d = self.d
        b = Prism(self.mesh, [(-1.54, 0.80), (-1.54, 2.70), (3.72, 2.70), (3.72, 0.80)], [0.05, 0.05], HW, 0.035, 0.0, d, self.shade)
        tf, sf = b.top_f, b.side_f
        _, a = self.arch(REAR)
        sf.put(a, None, None)
        for z0, z1, y0 in ((-1.40, -0.30, 1.0), (-0.14, 0.90, 1.0), (1.02, 2.30, 1.30), (2.44, 3.58, 1.0)):
            y1 = 2.20
            hole = rounded([(z0, y0), (z1, y0), (z1, y1), (z0, y1)], 0.02 if d else 0)
            if d:
                sf.put(hole, M["shutter"], WHITE, -0.035, (M["plastic"], DARK, None))
                n = int((y1 - y0) / 0.105)
                for k in range(1, n):
                    y = lerp(y0, y1, k / n)
                    b.side.ribbon(M["plastic"], [(z0 + 0.03, y), (z1 - 0.03, y)], 0.012, GREY, -0.032)
                sf.put(hole.buffer(0.022, join_style=2), M["metal"], (0.40, 0.41, 0.43))
                self.add("metal", tube([(HW - 0.03, y0 + 0.09, (z0 + z1) / 2 - 0.22), (HW + 0.012, y0 + 0.09, (z0 + z1) / 2 - 0.19), (HW + 0.012, y0 + 0.09, (z0 + z1) / 2 + 0.19),
                                        (HW - 0.03, y0 + 0.09, (z0 + z1) / 2 + 0.22)], 0.012, 5, False), SILVER, 50, True)
            else:
                sf.put(hole, M["shutter"], WHITE)
        sf.put(box(-1.48, 2.29, 3.66, 2.39), M["marking"], WHITE)
        sf.put(box(-1.48, 0.84, 3.66, 0.92), M["marking"], WHITE)
        t = b.t_back
        if d:
            door = rounded([(t(2.36), -0.4), (t(2.36), 0.78), (t(1.12), 0.78), (t(1.12), -0.4)], 0.02)
            tf.put(door, M["shutter"], WHITE, -0.035, (M["plastic"], DARK, lambda p, q: p[1] < 1e-6 and q[1] < 1e-6))
            for k in range(1, 12):
                y = lerp(1.12, 2.36, k / 12)
                b.top.ribbon(M["plastic"], [(t(y), 0.0), (t(y), 0.76)], 0.012, GREY, -0.032)
            tf.put(door.buffer(0.022, join_style=2), M["metal"], (0.40, 0.41, 0.43))
            for y0, y1, m, col in ((1.10, 1.32, "gloss", AMBER), (1.33, 1.78, "light_rear", RED), (1.79, 1.95, "gloss", REVERSE), (2.42, 2.56, "light_rear", RED_LIT)):
                tf.put(box(t(y1), 0.96, t(y0), 1.12), M[m], col)
            tf.put(box(t(1.97), 0.94, t(1.08), 1.14), M["plastic"], DARK)
            tf.put(box(t(2.58), 0.94, t(2.40), 1.14), M["plastic"], DARK)
            # Warnmarkierung: schräge Streifen links und rechts unten
            field = box(t(1.05), 0.0, t(0.83), 1.18)
            k = 0
            while k * 0.22 < 1.5:
                x = k * 0.22
                tf.put(Polygon([(t(1.05), x), (t(1.05), x + 0.11), (t(0.83), x - 0.11), (t(0.83), x - 0.22)]).intersection(field), M["marking"], YELLOW)
                k += 1
            for x in (0.86,):                        # Aufstiegsleiter
                self.add("metal", tube([(x + 0.02, 0.95, 3.74), (x + 0.02, 0.95, 3.80), (x + 0.02, 2.72, 3.80), (x + 0.02, 2.80, 3.60)], 0.016, 6), SILVER, 50)
                self.add("metal", tube([(x + 0.32, 0.95, 3.74), (x + 0.32, 0.95, 3.80), (x + 0.32, 2.72, 3.80), (x + 0.32, 2.80, 3.60)], 0.016, 6), SILVER, 50)
                for y in np.arange(1.05, 2.7, 0.27):
                    self.add("metal", tube([(x + 0.02, y, 3.80), (x + 0.32, y, 3.80)], 0.012, 4, False), SILVER, 50)
            # Umfeldlampen unter der Dachkante
            for z in (-0.85, 0.40, 1.66, 3.0):
                self.add("light_front", rbox((HW + 0.004, 2.62, z), (0.03, 0.05, 0.22), 0.008), LENS, 35, True)
        else:
            tf.put(box(t(2.36), -0.4, t(1.12), 0.78), M["shutter"], WHITE)
            tf.put(box(t(1.95), 0.96, t(1.10), 1.12), M["light_rear"], RED)
        b.finish()
        self.well(REAR, 0.80)

    def roof(self):
        d = self.d
        y = 2.70
        for zc, zl in ((2.7, 1.5), (-0.9, 1.15)):
            self.rb("metal", (0.93, y + 0.08, zc), (0.58, 0.17, zl), 0.02, (0.58, 0.60, 0.62), True)
            if d:
                self.add("metal", rbox((0.93, y + 0.168, zc), (0.61, 0.022, zl + 0.03), 0.008), SILVER, 35, True)
                for z in (zc - zl * 0.3, zc + zl * 0.3):
                    self.add("plastic", rbox((0.632, y + 0.12, z), (0.02, 0.05, 0.09), 0.006), DARK, 30, True)
        z0, z1 = -1.25, 3.35
        if d:                                # Schiebeleiter in zwei Zügen auf Böcken
            for x, yy in ((0.36, y + 0.075), (0.29, y + 0.135)):
                self.add("metal", rbox((x, yy, (z0 + z1) / 2), (0.028, 0.06, z1 - z0), 0.008), SILVER, 35, True)
            for z in np.arange(z0 + 0.2, z1, 0.42):
                self.add("metal", tube([(-0.36, y + 0.075, z), (0.36, y + 0.075, z)], 0.014, 4, False), SILVER, 50)
            for z in (-0.8, 1.05, 2.9):
                self.add("plastic", rbox((0, y + 0.02, z), (0.90, 0.045, 0.07), 0.01), DARK, 35)
        else:
            self.rb("metal", (0.36, y + 0.07, (z0 + z1) / 2), (0.05, 0.09, z1 - z0), 0, SILVER, True)
            for z in np.arange(z0 + 0.2, z1, 0.9):
                self.rb("metal", (0, y + 0.07, z), (0.72, 0.03, 0.05), 0, SILVER)


def main(folder=OUT):
    assemble("firetruck", Truck(1), Truck(0), SPEC, folder)


if __name__ == "__main__":
    main(next((Path(a[7:]) for a in sys.argv[1:] if a.startswith("--ziel=")), OUT))
