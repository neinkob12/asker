#!/usr/bin/env python3
"""Baut das Löschfahrzeug (assets/vehicles/firetruck.glb) und seine Fächer (firetruck_innen.glb), ohne Blender; Werkzeuge aus `car_kit.py`, Räder aus `car_wheels.py`.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_firetruck.py [--ziel=<Ordner>]

Hohes Fahrerhaus mit schräger Frontscheibe, Aufbau mit eingelassenen Rollläden, Radkästen, Leiter und Kästen auf dem Dach. Maße: 8,0 m
lang, 2,5 m breit (ohne Spiegel), 3,0 m hoch. Vorn ist -Z, y zeigt nach oben. Fahrerhaus und Aufbau sind je ein `Prism`: ein
Seitenprofil, quer gezogen, mit runden Kanten; Fenster, Leuchten, Fugen und Rollläden sind Felder in seinen Flächen.

Knoten wie bei den anderen Fahrzeugen: "Body", "Far" (grob, Räder eingebacken), "Wheel_fl/fr/rl/rr". Materialnamen für `CarModels`
(paint, glass, light_front, light_rear …), dazu "shutter" und "marking". Die Aufschrift kommt vom Verkehrssystem (`TrafficEmergency`).
Zwei Rollläden sind eigene Flächen mit einem echten Loch dahinter (Auftrag 66): "hatch_rear" am Heck und "hatch_side" rechts (+X). Blendet das
Spiel sie aus, zeigt `firetruck_innen.glb` (Wagenkoordinaten) die Fächer "FachHeck" (Pumpenstand) und "FachSeite" (Geräte) und davor die
Vorhänge "RolloHeck" und "RolloSeite" (Material "shutter_roll"): nach oben schieben, über der Oberkante im Shader abschneiden.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import AMBER, ANTHRA, BLACK, DARK, DRL, GREY, LENS, MATS, OUT, PIANO, RED, RED_LIT, REVERSE, SILVER, WHITE, Field, assemble  # noqa: E402
from car_kit import LineString, Mesh, Patch, Polygon, box, facing, lerp, loft, rbox, rounded, smooth01, tube, unary_union  # noqa: E402
from build_rescue import MATS as KIT_MATS, P, cone, coupling, extinguisher, hose_roll, joints, lin, report, save_points, strap  # noqa: E402
from car_kit import catmull, plain_box, rot_x, rot_y, rot_z  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402

M = dict(MATS)
M["paint"] = Material("paint", (0.72, 0.1, 0.08, 1.0), metallic=0.35, roughness=0.32)
M["shutter"] = Material("shutter", (0.74, 0.76, 0.78, 1.0), metallic=0.6, roughness=0.45)
M["marking"] = Material("marking", (0.93, 0.93, 0.9, 1.0), metallic=0.0, roughness=0.5)
for _n in ("hatch_rear", "hatch_side", "shutter_roll"):
    M[_n] = Material(_n, (0.74, 0.76, 0.78, 1.0), metallic=0.6, roughness=0.45)
YELLOW = (0.80, 0.62, 0.05)

HW = 1.25
FRONT, REAR = -2.45, 1.6
SHUT_Z = 3.72                              # Heckblech
SHUT_IN = 0.035                            # so tief liegen die Rollläden
BACK = {"x": (-0.78, 0.78), "y": (1.12, 2.36), "z": 3.14}          # Fach am Heck: Öffnung und Rückwand
FLANK = {"z": (-0.14, 0.90), "y": (1.0, 2.20), "x": 0.70}          # Fach rechts
RADIUS = 0.5
ARCH = 0.62
WHEEL_X = 1.0
SPEC = {"radius": RADIUS, "tire": 0.40, "sidewall": 0.19, "rim": "stahl", "rim_color": (0.50, 0.51, 0.53)}


class Prism:
    """Seitenprofil (z, y) von vorn unten über das Dach bis hinten unten, quer auf ±hw gezogen. `round`: Radius je innerem Eckpunkt."""

    def __init__(self, mesh, prof, radii, hw, fil, bow=0.0, detail=1, shade=None, split=False, paint=None):
        self.mesh, self.hw, self.fil, self.bow, self.detail = mesh, hw, fil, bow, detail
        self.shade = shade
        self.paint = paint or M["paint"]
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
        inner = Polygon([self._in(t, fil) for t in self.ts]).buffer(0)
        zs = [self.pts[:, 0].min() - 1, self.pts[:, 0].max() + 1]
        self.side = Patch(mesh, lambda z, y: np.array([hw, y, z]), zs, [0, 1.2, 1.9, 4], (1, 0, 0), shade=shade, mirror=not split)
        self.side_f = Field(self.side, inner)
        self.sides = [self.side_f]
        if split:                            # beide Seiten für sich (rechts, links): `side_f` ist dann nur die rechte
            left = Patch(mesh, lambda z, y: np.array([-hw, y, z]), zs, [0, 1.2, 1.9, 4], (-1, 0, 0), shade=shade, mirror=False)
            self.sides.append(Field(left, inner))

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
        self.top_f.finish(self.paint)
        for f in self.sides:
            f.finish(self.paint)
        e = Patch(self.mesh, self.edge, self.ts, [0, 0.5, 1] if self.detail else [0, 1], lambda q: np.array([1.0, (q[1] - 1.6) * 0.6, (q[2] - self.z_mid) * 0.5]), shade=self.shade)
        e.fill(self.paint, box(0, 0, self.T, 1))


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

    def box_side(self, sf, arch):
        """Eine Seite des Aufbaus: Rollläden und Leuchtbänder. Rechts ist der zweite Rollladen eine eigene Fläche ("hatch_side")."""
        d = self.d
        sg = 1 if sf.patch.lift(0, 1)[0] > 0 else -1
        sf.put(arch, None, None)
        for z0, z1, y0 in ((-1.40, -0.30, 1.0), (*FLANK["z"], FLANK["y"][0]), (1.02, 2.30, 1.30), (2.44, 3.58, 1.0)):
            y1 = FLANK["y"][1]
            own = sg > 0 and z0 == FLANK["z"][0]
            hole = rounded([(z0, y0), (z1, y0), (z1, y1), (z0, y1)], 0.02 if d else 0)
            if d:
                m = "hatch_side" if own else "shutter"
                sf.put(hole, M[m], WHITE, -SHUT_IN, (M["hatch_side" if own else "plastic"], DARK, None))
                n = int((y1 - y0) / 0.105)
                for k in range(1, n):
                    y = lerp(y0, y1, k / n)
                    sf.patch.ribbon(M["hatch_side" if own else "plastic"], [(z0 + 0.03, y), (z1 - 0.03, y)], 0.012, GREY, -0.032)
                sf.put(hole.buffer(0.022, join_style=2), M["metal"], (0.40, 0.41, 0.43))
                zm = (z0 + z1) / 2
                self.add("hatch_side" if own else "metal", tube([(sg * (HW - 0.03), y0 + 0.09, zm - 0.22), (sg * (HW + 0.012), y0 + 0.09, zm - 0.19), (sg * (HW + 0.012), y0 + 0.09, zm + 0.19),
                                                                (sg * (HW - 0.03), y0 + 0.09, zm + 0.22)], 0.012, 5, False), SILVER, 50)
            else:
                sf.put(hole, M["shutter"], WHITE)
        sf.put(box(-1.48, 2.29, 3.66, 2.39), M["marking"], WHITE)
        sf.put(box(-1.48, 0.84, 3.66, 0.92), M["marking"], WHITE)

    def box_body(self):
        d = self.d
        b = Prism(self.mesh, [(-1.54, 0.80), (-1.54, 2.70), (3.72, 2.70), (3.72, 0.80)], [0.05, 0.05], HW, 0.035, 0.0, d, self.shade, True)
        tf = b.top_f
        _, a = self.arch(REAR)
        for sf in b.sides:
            self.box_side(sf, a)
        t = b.t_back
        if d:
            door = rounded([(t(2.36), -0.4), (t(2.36), 0.78), (t(1.12), 0.78), (t(1.12), -0.4)], 0.02)
            tf.put(door, M["hatch_rear"], WHITE, -SHUT_IN, (M["hatch_rear"], DARK, lambda p, q: p[1] < 1e-6 and q[1] < 1e-6))
            for k in range(1, 12):
                y = lerp(1.12, 2.36, k / 12)
                b.top.ribbon(M["hatch_rear"], [(t(y), 0.0), (t(y), 0.76)], 0.012, GREY, -0.032)
            self.add("hatch_rear", handle_bar((0, BACK["y"][0] + 0.09, SHUT_Z), (1, 0, 0), (0, 0, 1)), SILVER, 50)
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


def handle_bar(c, along, out):
    """Griffbügel eines Rollladens (Mitte auf der Blechebene)."""
    c, a, o = (np.asarray(v, float) for v in (c, along, out))
    return tube([c - a * 0.22 - o * 0.03, c - a * 0.19 + o * 0.012, c + a * 0.19 + o * 0.012, c + a * 0.22 - o * 0.03], 0.012, 5, False)


# ------------------------------------------------------------------ Fächer hinter den Rollläden
IM = dict(KIT_MATS)
IM["light"] = Material("inside_light", (0.95, 0.97, 1.0, 1.0), roughness=0.4, emissive=(0.9, 0.95, 1.0))
IM["shutter_roll"] = M["shutter_roll"]
SHEET, SHEET_D = lin("#aeb4b8"), lin("#7f868b")
RIM = lin("#5a6065")


def tray(p, a, b, u0, u1, y0, y1, w0, w1):
    """Blechkasten: offen bei w1. `a` Achse der Breite, `b` Achse der Tiefe (nach außen); Rand etwas heller, hinten dunkler."""
    a, b, up = np.asarray(a, float), np.asarray(b, float), np.array([0, 1.0, 0])
    at = lambda u, y, w: a * u + up * y + b * w  # noqa: E731

    def wall(q, want, shade_):
        t = facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], want)
        deep = [[shade_ if float(np.asarray(v) @ b) > w0 + 0.05 else tuple(0.45 * c for c in shade_) for v in tri] for tri in t]
        p.mesh.tris(IM["metal"], t, np.array(deep), 0)
    wall([at(u0, y0, w0), at(u1, y0, w0), at(u1, y1, w0), at(u0, y1, w0)], b, tuple(1.6 * c for c in SHEET_D))
    wall([at(u0, y0, w0), at(u0, y1, w0), at(u0, y1, w1), at(u0, y0, w1)], a, SHEET)
    wall([at(u1, y0, w0), at(u1, y1, w0), at(u1, y1, w1), at(u1, y0, w1)], -a, SHEET)
    wall([at(u0, y0, w0), at(u1, y0, w0), at(u1, y0, w1), at(u0, y0, w1)], up, SHEET)
    wall([at(u0, y1, w0), at(u1, y1, w0), at(u1, y1, w1), at(u0, y1, w1)], -up, SHEET)


OUTLET = (-0.36, 1.35)


def pump_bay():
    """Pumpenstand am Heck: Tafel mit Manometern und Handrädern, Abgang mit Kupplung, rechts die Schnellangriffs-Haspel."""
    p = P("FachHeck", IM)
    (x0, x1), (y0, y1), z0 = BACK["x"], BACK["y"], BACK["z"]
    tray(p, (1, 0, 0), (0, 0, 1), x0, x1, y0, y1, z0, SHUT_Z - 0.001)
    zp = 3.40
    xr = 0.10
    red, steel = lin("#b8160e"), lin("#c3c8cd")
    p.box("metal", ((x0 + xr) / 2 + 0.004, (y0 + y1) / 2, zp - 0.10), (xr - x0 - 0.007, y1 - y0 - 0.001, 0.20), lin("#b9bec2"), 0.010)
    p.box("plastic", ((x0 + xr) / 2 + 0.004, 1.98, zp + 0.003), (0.80, 0.52, 0.010), lin("#202327"), 0.004)
    for x in (-0.54, -0.18):                                       # Manometer
        c = (x, 2.075, zp + 0.006)
        p.rev("metal", [(0, 0.098), (0.030, 0.098), (0.036, 0.092), (0.036, 0.084), (0.028, 0.082)], c, "z", steel, 20, 30)
        p.rev("plastic", [(0.028, 0.083), (0.0281, 0.0)], c, "z", WHITE, 20, 30)
        for k in range(11):
            a = math.radians(-130 + 26 * k)
            col = red if k > 7 else BLACK
            q = np.array(c) + (math.sin(a) * 0.068, math.cos(a) * 0.068, 0.0284)
            p.box("plastic", q, (0.004, 0.018, 0.0014), col, 0, rot_z(-a))
        a = math.radians(-60 if x < -0.3 else 10)
        p.box("plastic", np.array(c) + (math.sin(a) * 0.028, math.cos(a) * 0.028, 0.0300), (0.006, 0.066, 0.004), red, 0, rot_z(-a))
        p.rev("metal", [(0.026, 0.010), (0.034, 0.008), (0.0345, 0)], c, "z", BLACK, 8, 30)
    for k, c in enumerate(("#3f8f55", "#efb916", "#d8301a", "#e9ecec", "#e9ecec")):       # Leuchttaster
        p.rev("metal", [(0, 0.022), (0.008, 0.021), (0.009, 0)], (-0.58 + 0.11 * k, 1.875, zp + 0.007), "z", steel, 10, 30)
        p.rev("gloss", [(0.008, 0.015), (0.016, 0.013), (0.0165, 0)], (-0.58 + 0.11 * k, 1.875, zp + 0.007), "z", lin(c), 10, 30)
    for k in range(2):
        p.box("plastic", (-0.54 + 0.36 * k, 1.785, zp + 0.009), (0.24, 0.030, 0.003), WHITE, 0)
    for x in (-0.60, -0.12):                                       # Handräder
        c = np.array([x, 1.60, zp])
        p.rev("metal", [(0, 0.026), (0.03, 0.022), (0.03, 0.011), (0.115, 0.011), (0.115, 0)], c, "z", steel, 10, 30)
        ring = [c + (0.072 * math.sin(math.tau * k / 16), 0.072 * math.cos(math.tau * k / 16), 0.108) for k in range(17)]
        p.add("gloss", tube(ring, 0.0115, 6, False), red, 60)
        for k in range(3):
            a = math.tau * k / 3
            p.add("gloss", tube([c + (0, 0, 0.100), c + (0.070 * math.sin(a), 0.070 * math.cos(a), 0.108)], 0.008, 5), red, 50)
        p.rev("gloss", [(0.090, 0.020), (0.116, 0.017), (0.118, 0)], c, "z", red, 10, 30)
    # Abgänge: in der Mitte offen mit Kupplung, daneben mit Blindkappe
    for x, cap in ((-0.64, True), (OUTLET[0], False), (-0.08, True)):
        c = (x, OUTLET[1], zp)
        p.rev("metal", [(0, 0.075), (0.012, 0.075), (0.016, 0.050), (0.110, 0.040), (0.110, 0.034)], c, "z", red if not cap else steel, 16, 35)
        if cap:
            p.rev("metal", [(0.095, 0.030), (0.095, 0.046), (0.130, 0.046), (0.138, 0.038), (0.140, 0)], c, "z", lin("#aab0b5"), 16, 35)
            p.box("metal", (x, OUTLET[1], zp + 0.143), (0.075, 0.014, 0.014), steel, 0)
        else:
            p.merge(coupling(), (x, OUTLET[1], zp + 0.110), rot_y(math.pi))        # Knaggen nach außen, Stutzen steckt im Rohr
    p.box("metal", (OUTLET[0] + 0.115, 1.42, zp + 0.030), (0.020, 0.150, 0.016), steel, 0.004, rot_x(-0.25))      # Schalthebel
    p.rev("gloss", [(0, 0), (0.004, 0.015), (0.020, 0.019), (0.036, 0.015), (0.040, 0)], (OUTLET[0] + 0.115, 1.490, zp + 0.010), "y", red, 10, 60)
    p.rev("metal", [(0, 0.018), (0.040, 0.018), (0.041, 0)], (OUTLET[0] + 0.115, 1.355, zp), "z", steel, 10, 30)
    # Haspel
    cx, cy, cz, r = 0.445, 1.83, 3.40, 0.245
    for s_ in (-1, 1):
        prof = [(-0.008, 0.0), (-0.008, r - 0.012), (0.0, r), (0.008, r - 0.012), (0.008, 0.0)]
        p.rev("metal", prof, (cx + s_ * 0.235, cy, cz), "x", steel, 22, 40)
        p.box("metal", (cx + s_ * 0.2535, (y0 + cy) / 2 + 0.02, cz), (0.022, cy - y0 + 0.04, 0.10), SHEET_D, 0.004)
    n, w = 9, 0.454
    prof = []
    for k in range(n):
        x = -w / 2 + w * k / n
        prof += [(x + 0.002, 0.196), (x + w / n * 0.25, 0.212), (x + w / n * 0.75, 0.212)]
    prof[0] = (-w / 2 - 0.002, 0.196)
    prof.append((w / 2 + 0.002, 0.196))
    p.rev("rubber", prof, (cx, cy, cz), "x", lin("#c2281c"), 20, 50)
    p.tube("rubber", catmull([(cx + 0.10, cy - 0.10, cz + 0.180), (cx + 0.10, cy - 0.26, cz + 0.200), (cx + 0.08, 1.45, cz + 0.17), (cx + 0.03, 1.33, cz + 0.12)], 4), 0.021, lin("#c2281c"), 8)
    p.box("metal", (cx, 1.255, cz), (0.50, 0.012, 0.46), SHEET, 0.003)                                       # Ablage für das Strahlrohr
    p.box("metal", (cx, 1.285, cz + 0.225), (0.50, 0.060, 0.010), SHEET, 0.003)
    p.rev("metal", [(-0.05, 0.0), (-0.05, 0.026), (0.03, 0.026), (0.03, 0.022)], (cx + 0.03, 1.33, cz + 0.10), "z", steel, 12, 30)
    p.box("cloth", (cx, y0 + 0.050, cz), (0.44, 0.100, 0.36), lin("#3a4148"), 0.012)                               # Tasche darunter
    p.box("reflect", (cx, y0 + 0.055, cz + 0.181), (0.43, 0.022, 0.003), WHITE, 0)
    p.box("light", (0, y1 - 0.007, SHUT_Z - 0.10), (1.44, 0.014, 0.035), WHITE, 0)                              # Fachleuchte
    return p


def side_bay():
    """Gerätefach rechts: zwei Halterungen für Feuerlöscher (die hintere ist leer), Schlauchrollen, Kegel, Kisten."""
    p = P("FachSeite", IM)
    (z0, z1), (y0, y1), x0 = FLANK["z"], FLANK["y"], FLANK["x"]
    tray(p, (0, 0, 1), (1, 0, 0), z0, z1, y0, y1, x0, HW - 0.001)
    shelf = 1.580
    p.box("metal", ((x0 + 1.19) / 2, shelf, (z0 + z1) / 2), (1.19 - x0, 0.014, z1 - z0), SHEET, 0)
    p.box("metal", (1.186, shelf + 0.014, (z0 + z1) / 2), (0.012, 0.040, z1 - z0), RIM, 0)
    zm = 0.330
    p.box("metal", ((x0 + 1.19) / 2, (y0 + shelf) / 2, zm), (1.19 - x0, shelf - y0, 0.012), SHEET, 0)
    ext = extinguisher("x", 12)
    for k, z in enumerate((-0.035, 0.185)):
        x = 1.06
        p.rev("plastic", [(0, 0.0), (0, 0.092), (0.030, 0.092), (0.030, 0.082), (0.012, 0.080), (0.012, 0)], (x, y0, z), "y", BLACK, 14, 30)        # Fußschale
        p.box("metal", (x - 0.115, y0 + 0.24, z), (0.020, 0.48, 0.060), RIM, 0.004)                                                                  # Rückenschiene
        p.box("metal", ((x - 0.115 + x0) / 2, y0 + 0.24, z), (x - 0.115 - x0, 0.05, 0.03), RIM, 0)
        r = 0.0805
        clip = [(x + r * math.cos(a), y0 + 0.36, z + r * math.sin(a)) for a in np.linspace(math.pi - 2.15, math.pi + 2.15, 11)]
        p.add("metal", strap(clip, 0.035, 0.005, (0, 1, 0)), lin("#d8301a") if k else SILVER, 60)
        p.box("metal", (x - r - 0.013, y0 + 0.36, z), (0.030, 0.034, 0.04), RIM, 0)
        if k == 0:
            p.merge(ext, (x, y0 + 0.012, z), rot_y(math.pi / 2))
    roll = hose_roll(18)
    p.merge(roll, (1.125, y0 + 0.222, 0.610), rot_x(0.4))
    p.merge(hose_roll(12, "x", lin("#b8c4a8"), False), (1.031, y0 + 0.222, 0.616))
    for z in (0.39, 0.83):                                          # Keile, damit nichts rollt
        p.box("metal", (1.06, y0 + 0.016, z), (0.24, 0.032, 0.05), RIM, 0)
    p.box("metal", (1.06, y0 + 0.006, 0.61), (0.24, 0.012, 0.44), SHEET_D, 0)
    c = cone("x", 14)
    for k in range(3):
        p.merge(c, (1.03, shelf + 0.007 + 0.045 * k, 0.020))
    # Kisten
    for z, w, h, col, y in ((0.375, 0.32, 0.24, "#33475c", 0), (0.375, 0.30, 0.20, "#d8301a", 0.241), (0.715, 0.30, 0.34, "#d29a1a", 0)):
        yb = shelf + 0.007 + y
        p.box("plastic", (0.99, yb + h / 2 - 0.012, z), (0.36, h - 0.024, w), lin(col), 0.012)
        p.box("plastic", (0.99, yb + h - 0.014, z), (0.375, 0.028, w + 0.014), lin("#2a2d31"), 0.006)
        p.add("plastic", tube([(1.168, yb + h * 0.55, z - 0.06), (1.186, yb + h * 0.55, z - 0.05), (1.186, yb + h * 0.55, z + 0.05), (1.168, yb + h * 0.55, z + 0.06)], 0.007, 5), BLACK, 50)
        p.box("plastic", (1.1705, yb + h * 0.25, z), (0.002, 0.035, 0.12), WHITE, 0)
    p.box("light", (HW - 0.09, y1 - 0.008, (z0 + z1) / 2), (0.035, 0.014, z1 - z0 - 0.08), WHITE, 0)
    return p


def curtain(name, a, b, u0, u1, y0, y1, w, slats):
    """Rollladen in geschlossener Lage: Lamellen mit dunkler Fuge, unten die Griffleiste. Alles ein Material ("shutter_roll")."""
    p = P(name, IM)
    a, b, up = np.asarray(a, float), np.asarray(b, float), np.array([0, 1.0, 0])
    at = lambda u, y, o=0.0: a * u + up * y + b * (w + o)  # noqa: E731
    h = (y1 - y0) / slats
    rows = []
    for k in range(slats):
        ya = y0 + h * k
        rows += [(ya + (0.006 if k else 0), 0.0, WHITE), (ya + h * 0.5, 0.0025, WHITE), (ya + h - 0.006, 0.0, WHITE)]
    for (ya, oa, ca), (yb, ob, _) in zip(rows, rows[1:]):
        groove = yb - ya < 0.013
        p.add("shutter_roll", facing([[at(u0, ya, oa), at(u1, ya, oa), at(u1, yb, ob)], [at(u0, ya, oa), at(u1, yb, ob), at(u0, yb, ob)]], b), GREY if groove else ca, 0)
    um = (u0 + u1) / 2
    size = np.abs(a) * (u1 - u0) + up * 0.045 + np.abs(b) * 0.022
    p.add("shutter_roll", plain_box(at(um, y0 + 0.0225, -0.006), size), (0.55, 0.56, 0.58), 0)
    p.add("shutter_roll", handle_bar(at(um, y0 + 0.09, SHUT_IN), a, b), SILVER, 50)
    return p


def inside(folder):
    (bx0, bx1), (by0, by1) = BACK["x"], BACK["y"]
    (sz0, sz1), (sy0, sy1) = FLANK["z"], FLANK["y"]
    parts = [pump_bay(), side_bay(), curtain("RolloHeck", (1, 0, 0), (0, 0, 1), bx0 + 0.004, bx1 - 0.004, by0, by1, SHUT_Z - SHUT_IN, 12),
             curtain("RolloSeite", (0, 0, 1), (1, 0, 0), sz0 + 0.004, sz1 - 0.004, sy0, sy1, HW - SHUT_IN, 11)]
    root = Node("firetruck_innen")
    for p in parts:
        root.add(p.node())
    size = Writer().write(Path(folder) / "firetruck_innen.glb", [root])
    print(f"  firetruck_innen: {size / 1024:.0f} KB, {sum(p.count() for p in parts)} Dreiecke")
    report(parts)
    lift = lambda y0, y1: y1 - y0 - 0.14  # noqa: E731
    zm = (sz0 + sz1) / 2
    save_points("firetruck", {
        "heck": {"unterkante": by0, "oberkante": by1, "x": [bx0, bx1], "ebene_z": SHUT_Z - SHUT_IN, "rueckwand_z": BACK["z"], "hub": lift(by0, by1),
                 "griff_zu": [0, by0 + 0.09, SHUT_Z + 0.012], "griff_offen": [0, by0 + 0.09 + lift(by0, by1), SHUT_Z + 0.012], "griff_richtung": [1, 0, 0]},
        "seite": {"unterkante": sy0, "oberkante": sy1, "z": [sz0, sz1], "ebene_x": HW - SHUT_IN, "rueckwand_x": FLANK["x"], "hub": lift(sy0, sy1),
                  "griff_zu": [HW + 0.012, sy0 + 0.09, zm], "griff_offen": [HW + 0.012, sy0 + 0.09 + lift(sy0, sy1), zm], "griff_richtung": [0, 0, 1]},
        "pumpe": {"abgang": [OUTLET[0], OUTLET[1], 3.540], "abgang_richtung": [0, 0, 1], "kupplung_radius": 0.045, "schalthebel": [OUTLET[0] + 0.115, 1.51, 3.41],
                  "handraeder": [[-0.60, 1.60, 3.508], [-0.12, 1.60, 3.508]], "manometer": [[-0.54, 2.075, 3.43], [-0.18, 2.075, 3.43]], "strahlrohr_ablage": [0.445, 1.262, 3.42]},
        "loescher": {"halter_voll": [1.06, sy0 + 0.012, -0.035], "halter_leer": [1.06, sy0 + 0.012, 0.185], "dreh_y_grad": 90}, "kegel_stapel": [1.03, 1.587, 0.020], "kegel_oben": [1.03, 2.177, 0.020],
        "schlauchrolle": [1.125, sy0 + 0.222, 0.610], "stand_heck": [0, 0, 4.55], "stand_seite": [1.95, 0, zm]})
    if "--pruefen" in sys.argv:
        joints(parts)


def main(folder=OUT):
    assemble("firetruck", Truck(1), Truck(0), SPEC, folder)
    inside(folder)


if __name__ == "__main__":
    main(next((Path(a[7:]) for a in sys.argv[1:] if a.startswith("--ziel=")), OUT))
