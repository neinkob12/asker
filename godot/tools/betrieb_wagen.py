"""Die vier Dienstwagen: Müllwagen, Kehrmaschine, Kofferwagen, Abschleppwagen (Form je Klasse, `build` setzt sie zusammen).

Meter, y hoch, vorn -Z, Ursprung am Boden in der Mitte der Standfläche. Punkte, die auch die beweglichen Teile brauchen, stehen als
Konstanten in `PT`; `build_betrieb.py` schreibt sie nach `data/betrieb_points.json`.
"""
from __future__ import annotations

import math

import numpy as np

from betrieb_base import (AMBER, ANTHRA, BLACK, DARK, DRL, FRAME, GREY, LENS, M, PANEL, PIANO, RED, RED_LIT, SIGNAL, SILVER, STEEL, WARN_RED, WHITE, Field, Hull,  # noqa: F401
                          LineString, Patch, Polygon, Wagon, box, catmull, facing, lerp, lin, loft, pipe, plain_box, rbox, revolve, rot_x, rot_y, rot_z, rounded,
                          softbox, strap, triangulate, tube, unary_union)

RIM = {"rim": "stahl", "rim_color": (0.50, 0.51, 0.53)}
# Drehpunkte und Öffnungen in Wagenkoordinaten
MW_HINGE = (0.0, 1.26, 3.50)
MW_OPEN = (1.20, 2.52, 1.06)          # Unterkante, Oberkante, halbe Breite der Einfüllöffnung
MW_STEP = (0.99, 0.46, 3.62)
KM_BRUSH = (0.50, 0.0, -1.70)
KO_FLOOR, KO_TOP, KO_OPEN = 1.05, 3.08, 1.08
KO_DOOR_Z = 3.500
KO_HINGE = (0.0, KO_FLOOR, 3.625)
AB_DECK, AB_BASE = 1.00, (-1.04, 1.02, -1.68)


class Muellwagen(Wagon):
    HW, R, ARCH, AXLES, WX = 1.23, 0.48, 0.575, (-2.06, 1.35), 1.02
    SPEC = {"radius": 0.48, "tire": 0.36, "sidewall": 0.17, **RIM}
    Z0, Z1 = -1.36, 2.18               # Presskasten

    def build(self):
        self.frame(-2.75, 3.10, 0.80, 0.24)
        self.front()
        self.press()
        self.tail()
        self.below()

    def front(self):
        d, hw = self.d, 1.20
        zf, zb, yb = -3.80, -1.46, 0.40
        c = self.cab(zf, zb, yb, 1.18, 2.78, hw, 0.20, (1.16, 2.52), None,
                     doors=[[(-3.62, 0.40), (-3.62, 1.15), (-3.47, 2.60), (-2.70, 2.60), (-2.70, 0.40)]],
                     wins=[[(-3.52, 1.22), (-2.80, 1.22), (-2.80, 2.50), (-3.40, 2.50)], [(-2.58, 1.72), (-1.62, 1.72), (-1.62, 2.50), (-2.58, 2.50)]],
                     grille=(0.74, 0.90, 0.60, 2), lamp_y=(0.68, 0.90, 0.70, 1.08), band=1.03, bow=0.10)
        sf, tf = c.side_f, c.top_f
        if d:
            tf.put(box(c.t_front(0.40) - 0.01, -0.1, c.t_front(0.63), hw - 0.08), M["plastic"], DARK)
            sf.put(box(-9, 0.0, 9, 0.60), M["plastic"], DARK)
            sf.put(box(-3.80, 0.92, -2.40, 1.02), M["marking"], WHITE)
            self.handle(hw, 1.10, -2.86)
            self.rail("metal", (hw, 1.25, -2.66), (hw, 2.15, -2.66), (0.05, 0, 0))
            self.rb("plastic", (0, 0.36, -3.62), (2.20, 0.10, 0.30), 0.03, BLACK)
            for x in (0.55, 0.0):
                self.chip("gloss", c.skin(c.t_front(2.70), x) + (0, 0, -0.004), (0.12, 0.03, 0.045), -3, AMBER, x > 0)
            self.rb("plastic", (0, 2.76, -1.62), (0.9, 0.12, 0.22), 0.03, ANTHRA)               # Luftansaugung hinten auf dem Dach
        else:
            tf.put(box(0, -0.1, c.t_front(0.63), hw), M["plastic"], DARK)
            sf.put(box(-9, 0.0, 9, 0.60), M["plastic"], DARK)
        c.finish()
        self.well(self.AXLES[0], yb, hw, 0.5)
        self.mirrors(c, -3.72, 2.02, hw, 0.44)
        self.plate(0.52, -3.808, -1)
        self.rb("plastic", (0, 2.795, -3.05), (1.94, 0.03, 0.16), 0.01, DARK)                          # Träger der Rundumleuchten
        for x in (-0.86, 0.86):
            self.beacon((x, 2.805, -3.05))

    # ------------------------------------------------------------------ Presskasten: gewölbter Querschnitt, längs gezogen
    def section(self):
        low = [(0.92, 0.98), (1.10, 1.02), (1.19, 1.16)]
        c = catmull([(1.19, 1.16), (1.225, 1.75), (1.215, 2.40), (1.13, 2.92), (0.93, 3.14), (0.50, 3.19), (0.0, 3.20)], 2 if self.d else 1)
        return np.array([*low[:-1], *c]) if self.d else np.array([low[0], *c])

    def press(self):
        d = self.d
        s = self.section()
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(s, axis=0), axis=1))])
        z0, z1 = self.Z0, self.Z1

        def f(z, v):
            v2 = min(max(v, 0), ln[-1])
            x, y = np.interp(v2, ln, s[:, 0]), np.interp(v2, ln, s[:, 1])
            if v < 0 or v > ln[-1]:
                k = 0 if v < 0 else -2
                e = (s[k + 1] - s[k]) / (ln[k + 1] - ln[k]) * (v - v2)
                x, y = x + e[0], y + e[1]
            return np.array([x, y, z])
        mid = np.array([0, 2.05, 0])
        p = Patch(self.mesh, f, [z0, (z0 + z1) / 2, z1], ln, lambda q: (q - mid) * (1, 1, 0), shade=self.shade)
        fl = Field(p, box(z0, 0, z1, ln[-1]))
        v_at = lambda y: float(np.interp(y, s[:, 1], ln))  # noqa: E731
        fl.put(Polygon([(z, v_at(y) if y > s[0][1] else -1.0) for z, y in self.arch(self.AXLES[1])[0]]), None, None)
        fl.put(box(z0, v_at(1.30), z1, v_at(1.42)), M["paint"], WHITE)
        fl.finish(M["marking"], PANEL)
        # Stirn- und Rückwand
        ring = [*s, *[(-x, y) for x, y in s[::-1][1:]]]
        for z, w in ((z0, -1), (z1, 1)):
            v, idx = triangulate(Polygon(ring))
            self.add("marking", facing([[(*v[i], z) for i in t] for t in idx], (0, 0, w)), PANEL, 0)
        self.rb("plastic", (0, 0.985, (z0 + z1) / 2), (1.9, 0.03, z1 - z0 - 0.01), 0, FRAME)
        # Rippen
        if d:
            n = 5
            for k in range(n):
                z = lerp(z0 + 0.05, z1 - 0.05, k / (n - 1))
                t = []
                w, h, e = 0.055, 0.032, np.array([0, 0, 1.0])               # runde Sicke: zwei Flanken, über den Grat weich
                nn = np.array([p.normal(z, v) for v in ln])
                a = np.array([f(z, v) for v in ln])
                for i in range(len(ln) - 1):
                    if abs(z - self.AXLES[1]) < self.ARCH + w and a[i][1] < self.R + self.ARCH + 0.05:
                        continue
                    q0, q1 = a[i] + nn[i] * h, a[i + 1] + nn[i + 1] * h
                    for sg in (-1, 1):
                        l0, l1 = a[i] + e * w * sg - nn[i] * 0.004, a[i + 1] + e * w * sg - nn[i + 1] * 0.004
                        t += facing([[l0, q0, q1], [l0, q1, l1]], e * sg + nn[i])
                self.add("marking", t, PANEL, 75, True)
            self.rb("marking", (0.60, 3.19, (z0 + z1) / 2), (0.05, 0.05, z1 - z0 - 0.02), 0, PANEL, True)
        # Radkästen und Seitenteile darunter
        self.well(self.AXLES[1], 0.98, 1.185, 0.55, False)

    # ------------------------------------------------------------------ Heckteil mit Einfüllwanne
    def tail(self):
        d, hw = self.d, 1.21
        y0, y1, ow = MW_OPEN
        prof = [(2.16, 0.86), (2.16, 3.13), (2.98, 3.13), (3.46, 2.62), (3.46, 1.12), (3.14, 0.72), (2.50, 0.72)]
        c = Hull(self.mesh, prof, [0.05, 0.12, 0.10, 0.06, 0.08], hw, 0.05, 0.0, d, self.shade)
        self.tail_hull = c
        tf, sf, t = c.top_f, c.side_f, c.t_back
        hole = box(t(y1), -0.4, t(y0), ow)
        tf.put(hole, None, None)
        self.stripes(tf, box(t(y1 + 0.01), ow + 0.004, t(y0 - 0.02), hw - 0.052), 0.30, 1.0)
        if d:
            tf.put(box(t(2.60), 0.10, t(2.535), 0.34), M["light_rear"], RED_LIT)
            sf.put(LineString([(2.30, 1.0), (2.30, 2.98), (2.92, 2.98), (3.34, 2.54), (3.34, 1.16), (3.08, 0.84), (2.60, 0.84)]).buffer(0.006, join_style=2), M["plastic"], BLACK)
            sf.put(box(2.36, 1.55, 3.28, 1.67), M["marking"], WHITE)
        c.finish()
        # Unterseite
        self.quad("plastic", (-hw, 0.86, 2.16), (hw, 0.86, 2.16), (hw, 0.72, 2.50), (-hw, 0.72, 2.50), (0, -1, -0.4), FRAME)
        self.quad("plastic", (-hw, 0.72, 2.50), (hw, 0.72, 2.50), (hw, 0.72, 3.14), (-hw, 0.72, 3.14), (0, -1, 0), FRAME)
        # Wanne: innen dunkler Stahl, vorn die Pressplatte
        z = 3.46
        path = [(z, y0), (z - 0.05, y0), (3.30, 1.00), (3.08, 0.86), (2.80, 0.84), (2.52, 0.96), (2.36, 1.22), (2.30, 1.60), (2.30, y1 + 0.16), (z - 0.12, y1 + 0.16), (z, y1)]
        dark = lambda zz, y: tuple(v * (0.35 + 0.65 * float(np.clip((zz - 2.3) / 1.1, 0, 1))) for v in (0.105, 0.10, 0.095))  # noqa: E731
        self.cavity(path, ow, dark, dark, "metal" if d else "plastic")
        if d:
            r = rot_x(0.42)
            self.rb("metal", (0, 1.93, 2.66), (2 * ow - 0.03, 1.05, 0.07), 0, (0.10, 0.10, 0.10), rot=r)
            self.rb("metal", (0, 1.44, 2.46), (2 * ow - 0.02, 0.10, 0.12), 0, (0.20, 0.20, 0.20), rot=r)
            for x in (-0.55, 0.55):
                self.rb("metal", (x, 1.95, 2.72), (0.07, 0.95, 0.09), 0, (0.07, 0.07, 0.07), rot=r)
            self.rb("metal", (0, y0 - 0.005, z - 0.01), (2 * ow + 0.08, 0.055, 0.075), 0.02, (0.45, 0.46, 0.47))    # Ladekante
            # Zylinder außen an den Flanken
            self.add("metal", pipe([(hw + 0.035, 2.90, 2.26), (hw + 0.035, 1.95, 2.26)], 0.045, 8), (0.05, 0.05, 0.055), 50, True)
            self.add("metal", pipe([(hw + 0.035, 1.95, 2.26), (hw + 0.035, 1.30, 2.26)], 0.022, 6), SILVER, 50, True)
            for y in (2.92, 1.28):
                self.chip("metal", (hw + 0.03, y, 2.26), (0.12, 0.10, 0.12), 0, FRAME, True)
            for x in (0.10, 0.80):
                self.chip("metal", (x, 3.14, 2.24), (0.10, 0.10, 0.22), 1, FRAME, True)                              # Scharniere des Heckteils
            for x in (0.55,):                                                                                    # Arbeitsscheinwerfer
                self.rb("light_front", (x, 2.60, z + 0.02), (0.14, 0.09, 0.05), 0, LENS, True)
            self.rb("plastic", (1.13, 1.50, z + 0.03), (0.10, 0.24, 0.07), 0.015, lin("#e0b010"), True)           # Bedienkasten
            for k, col in enumerate(("#2f8a48", "#c4170f", "#1c1d1f")):
                self.add("gloss", revolve([(0, 0.018), (0.018, 0.016), (0.018, 0)], 6, "z", (1.13, 1.57 - 0.065 * k, z + 0.064)), lin(col), 40, True)
        # Lager der Schüttung am Wagen
        hx, hy, hz = MW_HINGE
        for x in (0.80,):
            self.rb("metal", (x, hy - 0.08, (z + hz) / 2 + 0.005), (0.06, 0.24, hz - z + 0.12), 0.02, (0.06, 0.06, 0.065), True)
        for x in (-0.86, 0.86):
            self.beacon((x, 3.13, 2.75), 0.07)

    def below(self):
        d = self.d
        sx, sy, sz = MW_STEP
        # Trittbretter mit Bügeln
        if d:
            self.rb("metal", (sx, sy - 0.02, sz), (0.40, 0.04, 0.34), 0.01, (0.30, 0.31, 0.32), True)
            for k in range(4):
                self.rb("metal", (sx, sy + 0.004, sz - 0.12 + 0.08 * k), (0.36, 0.012, 0.018), 0, (0.45, 0.46, 0.47), True)
            for x in (sx - 0.15, sx + 0.15):
                self.pipe("metal", [(x, sy - 0.03, sz + 0.10), (x, sy - 0.03, sz - 0.20), (x, 0.80, 3.12)], 0.022, FRAME, 5, True)
            self.quad("plastic", (sx - 0.2, sy - 0.04, sz + 0.171), (sx + 0.2, sy - 0.04, sz + 0.171), (sx + 0.2, sy, sz + 0.171), (sx - 0.2, sy, sz + 0.171), (0, 0, 1), WARN_RED, True)
            for a, b, off in (((1.21, 1.35, 3.40), (1.21, 2.15, 3.40), (0.055, 0, 0.09)), ((1.12, 1.72, 3.46), (1.12, 2.30, 3.46), (0, 0, 0.09))):
                self.rail("metal", a, b, off, 0.016, lin("#e0b010"))
        # Leuchtenträger unter der Wanne
        self.rb("plastic", (0, 0.60, 3.26), (1.50, 0.16, 0.10), 0.02, FRAME)
        self.lamps(0.52, 0.60, 3.325)
        self.plate(0.60, 3.312, 1)
        if d:
            for x in (0.55,):
                self.rb("plastic", (x, 0.69, 3.20), (0.06, 0.16, 0.08), 0, FRAME, True)
            # Kästen und Seitenschutz zwischen den Achsen
            self.rb("plastic", (0.98, 0.70, -1.02), (0.40, 0.52, 0.58), 0.05, ANTHRA, True)
            self.add("metal", pipe([(0.96, 0.66, -0.64), (0.96, 0.66, 0.20)], 0.20, 11), SILVER, 50, True)
            self.guard(-0.68, 0.72, 1.18, (0.44, 0.88))
            for zz, w in ((-1.02, 1.9), (-0.42, 1.7), (0.0, 1.7)):                                  # Halter der Kästen und Kessel
                self.rb("plastic", (0, 0.74, zz), (w, 0.10, 0.10), 0, FRAME)
        else:
            self.rb("plastic", (0.95, 0.70, -0.4), (0.45, 0.45, 1.9), 0, ANTHRA, True)


class Kehrmaschine(Wagon):
    HW, R, ARCH, AXLES, WX = 0.70, 0.31, 0.375, (-0.72, 1.22), 0.585
    SPEC = {"radius": 0.31, "tire": 0.21, "sidewall": 0.10, **RIM}

    def build(self):
        d, hw = self.d, self.HW
        self.rb("plastic", (0, 0.44, 0.25), (0.80, 0.20, 3.4), 0.02, FRAME)
        for z in self.AXLES:
            self.pipe("plastic", [(-0.5, self.R, z), (0.5, self.R, z)], 0.06, FRAME, 8)
        # Fahrerhaus: Glas bis fast zum Boden
        c = self.cab(-2.02, -0.30, 0.50, 0.92, 2.04, hw, 0.18, (0.72, 1.86), None,
                     doors=[[(-1.86, 0.62), (-1.86, 0.92), (-1.74, 1.93), (-1.02, 1.93), (-1.02, 1.02), (-1.16, 0.74), (-1.16, 0.62), (-1.86, 0.62)]],
                     wins=[[(-1.82, 0.74), (-1.22, 0.74), (-1.08, 1.06), (-1.08, 1.86), (-1.70, 1.86), (-1.81, 1.00)], [(-0.95, 1.10), (-0.40, 1.10), (-0.40, 1.86), (-0.95, 1.86)]],
                     lamp_y=(0.545, 0.665, 0.34, 0.60), bow=0.13, wipe=1, fil=0.085)
        if d:
            c.top_f.put(box(0, -0.1, c.t_front(0.60), 0.30), M["plastic"], DARK)
            self.handle(hw, 1.02, -1.13, 0.10)
            self.rail("metal", (hw, 1.15, -0.985), (hw, 1.75, -0.985), (0.035, 0, 0), 0.010)
            self.rb("plastic", (0, 2.045, -1.05), (0.62, 0.05, 0.60), 0.02, ANTHRA)                         # Klimagerät
            for k in range(4):
                self.rb("plastic", (0, 2.072, -1.24 + 0.12 * k), (0.50, 0.008, 0.05), 0, BLACK)
        c.finish()
        self.well(self.AXLES[0], 0.50, hw, 0.32)
        self.mirrors(c, -1.92, 1.45, hw, 0.26)
        self.beacon((0, 2.04, -0.56), 0.065)
        # Innen: Sitz und Lenkrad hinter dem Glas (dunkel, nur die Form)
        # Behälter hinten, oben leicht nach vorn geneigt
        b = Hull(self.mesh, [(-0.24, 0.56), (-0.24, 1.88), (1.72, 1.94), (2.13, 1.62), (2.13, 0.56)], [0.10, 0.22, 0.16], hw, 0.07, 0.0, d, self.shade)
        tf, sf, t = b.top_f, b.side_f, b.t_back
        sf.put(self.arch(self.AXLES[1])[1], None, None)
        if d:
            flap = rounded([(t(1.60), -0.4), (t(1.60), 0.54), (t(0.92), 0.54), (t(0.92), -0.4)], 0.05)
            tf.put(flap.difference(flap.buffer(-0.012)).union(box(t(1.60), -0.4, t(1.588), 0.5)).intersection(box(t(1.60), 0, t(0.92), 1)), M["plastic"], BLACK)
            self.stripes(tf, box(t(0.86), 0.0, t(0.72), hw - 0.072), 0.24, 1.0)
            sf.put(LineString([(0.60, 0.60), (0.60, 1.86)]).buffer(0.006, cap_style=2), M["plastic"], BLACK)
            sf.put(box(-0.24, 1.18, 2.2, 1.27), M["marking"], WHITE)
            for k in range(6):                                                                           # Lüftungsschlitze des Motorraums
                sf.put(rounded([(-0.10, 1.42 + 0.055 * k), (0.46, 1.42 + 0.055 * k), (0.46, 1.448 + 0.055 * k), (-0.10, 1.448 + 0.055 * k)], 0.010), M["plastic"], BLACK, -0.02, (M["plastic"], DARK, None))
            sf.put(rounded([(0.78, 1.36), (1.90, 1.36), (1.90, 1.72), (0.78, 1.72)], 0.05).boundary.buffer(0.005), M["plastic"], BLACK)
        b.finish()
        self.well(self.AXLES[1], 0.56, hw, 0.32)
        if d:
            self.add("plastic", pipe(catmull([(0.0, 0.42, -0.98), (0.0, 0.52, -0.62), (0.0, 0.60, -0.28), (0, 0.66, 0.0)], 4), 0.115, 12), DARK, 50)       # Saugrohr
            self.rail("metal", (0.36, 1.30, 2.13), (-0.36, 1.30, 2.13), (0, 0, 0.05), 0.014, SILVER, False)
            self.pipe("metal", [(0.62, 1.70, 1.86), (0.70, 1.82, 1.92)], 0.03, DARK, 8)
            self.add("rubber", pipe(catmull([(0.34, 1.905, -0.20), (0.34, 1.99, 0.15), (0.34, 2.0, 0.9), (0.34, 1.93, 1.55)], 4), 0.055, 10), (0.03, 0.03, 0.032), 50)   # Handsaugschlauch
            for z in (0.2, 1.1):
                self.rb("plastic", (0.34, 1.935, z), (0.16, 0.07, 0.05), 0.01, FRAME)
        # Saugmund mit Gummischürze, Rollen
        self.rb("plastic", (0, 0.20, -1.12), (0.92, 0.20, 0.36), 0.04, ANTHRA)
        self.rb("plastic", (0, 0.075, -1.12), (0.96, 0.09, 0.40), 0.01, BLACK)
        if d:
            for x in (0.50,):
                self.add("rubber", revolve([(-0.02, 0), (-0.02, 0.055), (0.02, 0.055), (0.02, 0)], 10, "x", (x, 0.055, -1.12)), BLACK, 40, True)
            self.rb("plastic", (0, 0.36, -1.02), (0.16, 0.20, 0.10), 0.02, FRAME)
            bx, _, bz = KM_BRUSH
            self.add("metal", pipe([(0.20, 0.42, -1.22), (0.34, 0.40, -1.40), (bx, 0.36, bz)], 0.032, 8), lin("#d8a40e"), 50, True)             # Arme der Tellerbesen
            self.add("plastic", revolve([(0.27, 0.0), (0.27, 0.065), (0.36, 0.07), (0.38, 0.05), (0.38, 0.0)], 12, "y", (bx, 0, bz)), ANTHRA, 40, True)
            self.pipe("rubber", [(0.24, 0.45, -1.22), (0.40, 0.47, -1.45), (bx, 0.38, bz + 0.02)], 0.010, BLACK, 5, True)
        # Heck: Leuchten, Stoßfänger, Schild
        self.rb("plastic", (0, 0.48, 2.056), (1.36, 0.18, 0.18), 0.03, DARK)
        self.lamps(0.50, 0.64, 2.14, 0.24, 0.08)
        self.plate(0.48, 2.152, 1, 0.46)
        self.plate(0.565, c.skin(c.t_front(0.565), 0)[2] - 0.004, -1, 0.46)


def truck_cab(w, zf, zb, hw, yt=2.58):
    """Fahrerhaus eines 7,5-Tonners (Koffer und Abschlepper)."""
    d = w.d
    c = w.cab(zf, zb, 0.66, 1.50, yt, hw, 0.30, (1.56, yt - 0.18), None,
              doors=[[(zf + 0.18, 0.66), (zf + 0.18, 1.50), (zf + 0.41, yt - 0.13), (zb - 0.22, yt - 0.13), (zb - 0.22, 1.05), (zb - 0.34, 0.90)], [(zf, 0.985), (zf + 0.18, 0.985)]],
              wins=[[(zf + 0.27, 1.50), (zb - 0.32, 1.50), (zb - 0.32, yt - 0.23), (zf + 0.47, yt - 0.23)]],
              grille=(1.02, 1.30, 0.62, 3), lamp_y=(0.76, 0.96, 0.66, hw - 0.10), band=1.42, bow=0.10)
    if d:
        c.top_f.put(box(c.t_front(0.66) - 0.01, -0.1, c.t_front(0.735), hw - 0.08), M["plastic"], DARK)
        low = rounded([(c.t_front(0.77), -0.4), (c.t_front(0.77), 0.58), (c.t_front(0.93), 0.60), (c.t_front(0.93), -0.4)], 0.02)
        c.top_f.put(low, M["plastic"], BLACK, -0.03, (M["plastic"], DARK, lambda a, b: a[1] < 1e-6 and b[1] < 1e-6))
        w.handle(hw, 1.36, zb - 0.34)
        w.rail("plastic", (hw, 1.55, zb - 0.17), (hw, 2.10, zb - 0.17), (0.045, 0, 0), 0.013, DARK)
        for x in (0.5, 0.0):
            w.chip("gloss", c.skin(c.t_front(yt - 0.09), x) + (0, 0, -0.004), (0.11, 0.028, 0.05), -3, AMBER, x > 0)
        w.chip("gloss", (hw + 0.004, 1.12, zf + 0.21), (0.02, 0.05, 0.09), 0, AMBER, True)
    c.finish()
    w.well(w.AXLES[0], 0.66, hw, 0.5)
    w.mirrors(c, zf + 0.12, 1.90, hw, 0.40)
    w.rb("plastic", (0, 0.55, zf + 0.20), (2 * hw - 0.10, 0.24, 0.42), 0.05, DARK)
    w.plate(0.845, zf - 0.006, -1)
    if d:                                                       # Tritt vor dem Rad und Sonnenblende
        w.rb("plastic", (hw - 0.09, 0.44, zf + 0.22), (0.24, 0.05, 0.30), 0.015, GREY, True)
        w.rb("plastic", (hw - 0.03, 0.50, zf + 0.22), (0.03, 0.16, 0.34), 0.01, DARK, True)
    return c


class Koffer(Wagon):
    HW, R, ARCH, AXLES, WX = 1.225, 0.42, 0.50, (-2.72, 1.72), 0.93
    SPEC = {"radius": 0.42, "tire": 0.30, "sidewall": 0.155, **RIM}
    Z0, Z1 = -1.82, 3.52

    def build(self):
        d, hw = self.d, self.HW
        truck_cab(self, -3.60, -1.98, 1.09)
        self.frame(-3.30, 3.40, 0.76, 0.20)
        z0, z1, yb, yt = self.Z0, self.Z1, 0.95, 3.30
        b = Hull(self.mesh, [(z0, yb), (z0, yt), (z1, yt), (z1, yb)], [0.05, 0.03], hw, 0.03, 0.0, d, self.shade, M["marking"])
        tf, sf, t = b.top_f, b.side_f, b.t_back
        hole = box(t(KO_TOP), -0.4, t(KO_FLOOR), KO_OPEN)
        tf.put(hole, None, None)
        alu = (0.46, 0.48, 0.50)
        if d:
            tf.put(box(t(yt - 0.03), -0.4, t(yb), hw), M["metal"], alu)                                    # Portalrahmen am Heck
            tf.put(box(0, hw - 0.12, b.t_front(yt - 0.03), hw), M["metal"], alu)
            tf.put(box(0, -0.4, b.t_front(yb + 0.10), hw), M["metal"], alu)
            sf.put(box(z0 + 0.03, 0, z1, yb + 0.11), M["metal"], alu)
            sf.put(box(z0 + 0.03, yt - 0.12, z1, yt), M["metal"], alu)
            sf.put(box(z0, 0, z0 + 0.11, 9), M["metal"], alu)
            sf.put(box(z1 - 0.12, 0, z1 + 0.1, 9), M["metal"], alu)
            sf.put(unary_union([LineString([(z, yb), (z, yt)]).buffer(0.003, cap_style=2) for z in np.linspace(z0 + 0.11, z1 - 0.12, 5)[1:-1]]), M["plastic"], (0.30, 0.31, 0.32))
        # Farbkeil auf der Flanke (Lack des Wagens), kein Schriftzug
        sf.put(Polygon([(z1, 1.06), (z1, 2.05), (z1 - 1.35, 1.06)]).intersection(box(z0 + 0.12, 1.06, z1 - 0.12, 3.17)), M["paint"], WHITE)
        sf.put(box(z0 + 0.11, 1.06, z1 - 0.12, 1.20), M["paint"], WHITE)
        b.finish()
        self.quad("plastic", (-hw, yb, z0), (hw, yb, z0), (hw, yb, z1), (-hw, yb, z1), (0, -1, 0), FRAME)
        # Laderaum
        wood, wall = lin("#8c6f4e"), (0.62, 0.63, 0.62)
        zi = z0 + 0.06
        path = [(z1, KO_FLOOR), (zi, KO_FLOOR), (zi, KO_TOP), (z1, KO_TOP)]

        def tone(z, y):
            if y < KO_FLOOR + 0.02:
                return wood
            return tuple(v * (0.62 if z < zi + 0.05 else 1.0) for v in wall)
        self.cavity(path, KO_OPEN, tone, lambda z, y: tuple(v * (0.62 + 0.38 * (z - zi) / (z1 - zi)) for v in wall))
        if d:
            for y in (1.35, 1.95, 2.55):                                                                    # Zurrleisten
                self.rb("metal", (KO_OPEN - 0.012, y, 0.9), (0.024, 0.07, 5.0), 0, (0.5, 0.51, 0.52), True)
            for k in range(1, 5):                                                                           # Bretterfugen
                x = KO_OPEN * k / 5
                self.quad("plastic", (x - 0.004, KO_FLOOR + 0.002, zi), (x + 0.004, KO_FLOOR + 0.002, zi), (x + 0.004, KO_FLOOR + 0.002, z1), (x - 0.004, KO_FLOOR + 0.002, z1), (0, 1, 0), lin("#4d3a26"), True)
            for z in (-0.6, 1.0, 2.6):                                                                      # Deckenleuchten
                self.rb("light_front", (0, KO_TOP - 0.012, z), (0.10, 0.022, 0.50), 0.008, LENS)
            self.rb("plastic", (KO_OPEN + 0.0, 2.07, KO_DOOR_Z - 0.05), (0.035, KO_TOP - KO_FLOOR, 0.03), 0, (0.2, 0.2, 0.21), True)          # Führung des Rolltors
            for x in (0.0, 0.5, 1.10):
                self.chip("light_rear", (x, 3.215, z1 + 0.006), (0.10, 0.035, 0.022), 2, RED_LIT, x > 0)
                self.chip("gloss", (x, 3.215, z0 - 0.006), (0.10, 0.03, 0.022), -3, AMBER, x > 0)
            for z in np.linspace(z0 + 0.4, z1 - 0.4, 4):
                self.chip("gloss", (hw + 0.004, 0.99, z), (0.02, 0.035, 0.09), 0, AMBER, True)
            self.rb("plastic", (0, 2.85, z0 - 0.10), (1.10, 0.42, 0.22), 0.05, PANEL)                       # Kühlgerät/Lüfter über dem Fahrerhaus
            self.rb("plastic", (0, 2.85, z0 - 0.212), (0.84, 0.26, 0.012), 0, DARK)
            for k in range(5):
                self.rb("plastic", (0, 2.75 + 0.05 * k, z0 - 0.220), (0.84, 0.014, 0.012), 0, GREY)
            for z in np.linspace(z0 + 0.25, z1 - 0.25, 7):                                                  # Querträger unter dem Kasten
                self.rb("plastic", (0, yb - 0.045, z), (2.30, 0.09, 0.05), 0, FRAME)
        # Säulen der Ladebühne: Schienen links und rechts am Heck
        self.rb("metal", (1.145, 1.24, z1 + 0.035), (0.11, 2.10, 0.09), 0.012, (0.36, 0.37, 0.39), True)
        if d:
            self.rb("plastic", (1.145, 1.24, z1 + 0.081), (0.035, 2.04, 0.006), 0, BLACK, True)
            self.rb("metal", (0, 0.30, z1 + 0.02), (2.20, 0.10, 0.05), 0.01, (0.20, 0.205, 0.21))
            self.rb("plastic", (1.145, 0.215, z1 + 0.035), (0.13, 0.05, 0.11), 0.01, DARK, True)
        self.rear(3.36)

    def rear(self, z):
        d = self.d
        self.fender(self.AXLES[1], 0.70, 1.17, 14, 166, 0.050)
        self.rb("plastic", (0, 0.46, z), (2.06, 0.12, 0.10), 0.02, DARK)                                    # Unterfahrschutz
        self.lamps(0.80, 0.68, z + 0.075, 0.34, 0.11)
        self.plate(0.68, z + 0.052, 1)
        if d:
            self.rb("plastic", (0, 0.68, z), (2.0, 0.13, 0.05), 0.01, FRAME)
            for x in (0.44,):
                self.rb("plastic", (x, 0.60, z - 0.02), (0.07, 0.34, 0.06), 0, FRAME, True)
            self.guard(-1.90, 1.10, 1.15, (0.44, 0.72))
            self.add("metal", softbox((0.86, 0.60, -1.25), (0.46, 0.44, 0.90), 0.09, 3), SILVER, 60)          # Tank
            for zz in (-1.5, -1.0):
                self.rb("metal", (0.86, 0.60, zz), (0.475, 0.455, 0.05), 0.09, (0.12, 0.12, 0.13))
            for zz in (-1.45, -1.05, -0.5):
                self.rb("plastic", (0, 0.70, zz), (1.7, 0.08, 0.08), 0, FRAME)
            self.rb("plastic", (-0.86, 0.60, -1.35), (0.44, 0.42, 0.60), 0.03, ANTHRA)                        # Batteriekasten
            self.rb("plastic", (-0.86, 0.60, -0.55), (0.44, 0.42, 0.70), 0.03, GREY)


class Abschlepper(Wagon):
    HW, R, ARCH, AXLES, WX = 1.225, 0.42, 0.50, (-2.82, 1.62), 0.93
    SPEC = {"radius": 0.42, "tire": 0.30, "sidewall": 0.155, **RIM}

    def build(self):
        d, hw, y = self.d, self.HW, AB_DECK
        truck_cab(self, -3.70, -2.10, 1.09)
        self.frame(-3.40, 3.45, 0.74, 0.20)
        # Warnbalken: Sockel, dunkles Mittelteil, gelbe Hauben
        zc = -2.95
        self.rb("plastic", (0, 2.60, zc), (1.50, 0.05, 0.20), 0.015, DARK)
        self.rb("gloss", (0.55, 2.672, zc), (0.50, 0.10, 0.24), 0.035, AMBER, True)
        self.rb("plastic", (0, 2.668, zc), (0.58, 0.09, 0.23), 0.02, PIANO)
        # Kranbühne zwischen Fahrerhaus und Plattform, Sockel links
        bx, by, bz = AB_BASE
        self.rb("metal", (0, 0.925, -1.68), (2.40, 0.11, 0.60), 0.015, (0.10, 0.105, 0.115))
        self.rb("metal", (0, 0.84, -1.68), (1.10, 0.10, 0.40), 0, FRAME)
        if d:
            self.add("metal", revolve([(0.0, 0.27), (0.02, 0.27), (0.04, 0.24), (0.04, 0)], 18, "y", (bx + 0.0, by - 0.04, bz)), (0.16, 0.165, 0.18), 35)
            for k in range(8):
                a = math.tau * k / 8
                self.add("metal", revolve([(0, 0.016), (0.018, 0.015), (0.02, 0)], 6, "y", (bx + 0.215 * math.cos(a), by - 0.004, bz + 0.215 * math.sin(a))), SILVER, 30)
            self.rb("plastic", (0.30, 1.09, -1.80), (0.90, 0.22, 0.28), 0.03, ANTHRA)                          # Werkzeugkasten
            self.rb("metal", (0.30, 1.13, -1.655), (0.10, 0.05, 0.02), 0.006, SILVER)
            self.rb("plastic", (0.93, 1.13, -1.72), (0.22, 0.30, 0.34), 0.03, lin("#c4170f"))                   # Steuerstand
            for k in range(4):
                self.pipe("metal", [(0.86 + 0.045 * k, 1.27, -1.70), (0.86 + 0.045 * k, 1.37, -1.67)], 0.007, SILVER, 5)
                self.add("gloss", revolve([(0, 0), (0.004, 0.012), (0.018, 0.014), (0.026, 0)], 8, "y", (0.86 + 0.045 * k, 1.365, -1.67)), BLACK, 60)
        # Plattform
        z0, z1 = -1.34, 3.70
        zm, zl = (z0 + z1) / 2, z1 - z0
        self.rb("metal", (0, y - 0.03, zm), (2 * hw - 0.14, 0.06, zl - 0.02), 0, (0.33, 0.34, 0.36))
        self.rb("paint", (hw - 0.04, y - 0.045, zm), (0.08, 0.16, zl), 0.02, WHITE, True)                       # Randprofil
        self.rb("paint", (0, y - 0.045, z1 - 0.045), (2 * hw - 0.10, 0.16, 0.09), 0.02, WHITE)
        # Stirnwand
        if d:
            for x in (-1.10, 1.10):
                self.rb("paint", (x, y + 0.30, z0 + 0.05), (0.08, 0.62, 0.08), 0.015, WHITE)
            for yy in (y + 0.58, y + 0.32):
                self.rb("paint", (0, yy, z0 + 0.05), (2.2, 0.06, 0.06), 0.012, WHITE)
            self.rb("metal", (0, y + 0.16, z0 + 0.05), (2.16, 0.24, 0.02), 0, (0.25, 0.26, 0.27))
            for k in range(-4, 5):
                self.rb("metal", (0.24 * k, y + 0.45, z0 + 0.05), (0.018, 0.24, 0.018), 0, (0.25, 0.26, 0.27))
            for x in (0.40, 0.98):                                                                              # Fahrspuren aus Lochblech
                for z in np.arange(z0 + 0.3, z1 - 0.15, 0.22):
                    self.quad("metal", (x - 0.16 if x < 0.5 else x - 0.22, y + 0.0015, z), (x + 0.10, y + 0.0015, z), (x + 0.10, y + 0.0015, z + 0.05), (x - 0.16 if x < 0.5 else x - 0.22, y + 0.0015, z + 0.05), (0, 1, 0), (0.14, 0.145, 0.15), True)
            for z in np.linspace(z0 + 0.5, z1 - 0.5, 5):                                                        # Zurrösen
                self.chip("metal", (hw - 0.115, y + 0.006, z), (0.05, 0.02, 0.09), 1, SILVER, True)
            for z in np.linspace(z0 + 0.3, z1 - 0.3, 6):
                self.chip("gloss", (hw + 0.004, y - 0.05, z), (0.02, 0.035, 0.09), 0, AMBER, True)
                self.rb("plastic", (0, y - 0.11, z), (2.24, 0.12, 0.06), 0, FRAME)
            k0 = np.linspace(-1.1, 1.1, 9)
            for i, (a, b) in enumerate(zip(k0, k0[1:])):                                                       # Warnfolie hinten
                m, col = ("plastic", WARN_RED) if i % 2 else ("marking", WHITE)
                self.quad(m, (a, y - 0.10, z1 + 0.001), (b, y - 0.10, z1 + 0.001), (b, y + 0.005, z1 + 0.001), (a, y + 0.005, z1 + 0.001), (0, 0, 1), col)
            for x in (0.62,):                                                                                   # Auffahrrampen, hochkant hinter dem Unterfahrschutz
                self.rb("metal", (x, 0.80, z1 - 0.75), (0.34, 0.05, 1.3), 0.01, STEEL, True)
            self.rb("plastic", (0.92, 0.62, -0.75), (0.44, 0.48, 1.0), 0.03, ANTHRA, True)
            self.rb("metal", (1.142, 0.62, -0.75), (0.012, 0.36, 0.90), 0.004, (0.30, 0.31, 0.32), True)
            self.rb("plastic", (1.152, 0.70, -0.75), (0.018, 0.05, 0.14), 0.005, BLACK, True)
            self.rb("plastic", (0.92, 0.62, 0.35), (0.44, 0.48, 0.9), 0.03, ANTHRA, True)
            self.rb("metal", (1.142, 0.62, 0.35), (0.012, 0.36, 0.80), 0.004, (0.30, 0.31, 0.32), True)
        else:
            self.rb("paint", (0, y + 0.30, z0 + 0.05), (2.28, 0.62, 0.05), 0, WHITE)
            self.rb("plastic", (0.92, 0.62, -0.2), (0.44, 0.46, 2.0), 0, ANTHRA, True)
        # Stützen der Kranbühne (eingefahren)
        self.rb("metal", (1.10, 0.62, -1.68), (0.13, 0.62, 0.13), 0.015, (0.30, 0.31, 0.32), True)
        if d:
            self.add("metal", revolve([(0.0, 0.0), (0.0, 0.11), (0.03, 0.10), (0.06, 0.04), (0.10, 0.04)], 12, "y", (1.10, 0.25, -1.68)), SILVER, 40, True)
        Koffer.rear(self, 3.50) if not d else self._rear(3.50)

    def _rear(self, z):
        self.fender(self.AXLES[1], 0.70, 1.17, 20, 160, 0.030)
        self.rb("plastic", (0, 0.46, z), (2.06, 0.12, 0.10), 0.02, DARK)
        self.lamps(0.80, 0.68, z + 0.075, 0.34, 0.11)
        self.plate(0.68, z + 0.052, 1)
        self.rb("plastic", (0, 0.68, z), (2.0, 0.13, 0.05), 0.01, FRAME)
        self.rb("plastic", (0.44, 0.60, z - 0.02), (0.07, 0.34, 0.06), 0, FRAME, True)
        self.guard(2.25, 3.35, 1.15, (0.46, 0.70))


WAGONS = {"muellwagen": Muellwagen, "kehrmaschine": Kehrmaschine, "koffer": Koffer, "abschlepper": Abschlepper}
