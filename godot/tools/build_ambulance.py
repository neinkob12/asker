#!/usr/bin/env python3
"""Baut den Rettungswagen (assets/vehicles/rettungswagen.glb) und sein Inneres (rettungswagen_innen.glb), ohne Blender (Auftrag 66).

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_ambulance.py [--ziel=<Ordner>] [--pruefen]

Vorn ein Transporter-Fahrerhaus (`Car` aus `build_cars.py`, hinter der B-Säule abgeschnitten), dahinter ein breiterer Koffer mit runden Kanten
(`Prism` aus `build_firetruck.py`). Maße: 6,08 m lang, 2,1 m breit (Blech), 2,75 m hoch ohne Lichtbalken. Vorn ist -Z, y zeigt nach oben.

`rettungswagen.glb`: Knoten wie überall ("Body", "Far", "Wheel_…"). Material "paint" ist der Lack, "stripe" das Leuchtband. Die Öffnung der
beiden Hecktüren (1,70 m breit, y 0,66 bis 2,42) ist mit genau EINER Fläche geschlossen, Material "hatch": Blendet das Spiel sie aus, liegt
dahinter ein echtes Loch. Lack ist dort weiß in den Ecken, sie kann also denselben Lack bekommen wie die Karosserie (`Mats.paint`).
`rettungswagen_innen.glb` (gleiche Wagenkoordinaten): "Raum", "TuerL" und "TuerR". Der Ursprung der Türen ist ihre Scharnierachse,
das Material "door" zeigt außen dasselbe Bild wie "hatch". Offen: TuerL dreht mit -Winkel um y, TuerR mit +Winkel.
Kein Wappen, kein Hilfszeichen, kein Kennzeichen; die Aufschrift kommt vom Verkehrssystem.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import AMBER, BLACK, DARK, DRL, GREY, LENS, MATS, OUT, RED, RED_LIT, REVERSE, SILVER, WHITE, Car, Field, assemble  # noqa: E402
from build_firetruck import Prism  # noqa: E402
from build_rescue import MATS as KIT_MATS, P, joints, lin, report, save_points, softbox, strap  # noqa: E402
from build_teamvan import SPEC as VAN  # noqa: E402
from car_kit import LineString, Mesh, Patch, Polygon, box, catmull, facing, plain_box, polys, rbox, rounded, smooth01, triangulate, tube, unary_union  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402

PAINT = Material("paint", (0.90, 0.90, 0.86, 1.0), metallic=0.25, roughness=0.32)
HATCH = Material("hatch", (0.90, 0.90, 0.86, 1.0), metallic=0.1, roughness=0.32)
DOOR = Material("door", (0.90, 0.90, 0.86, 1.0), metallic=0.1, roughness=0.32)
STRIPE = Material("stripe", (0.80, 0.075, 0.012, 1.0), metallic=0.0, roughness=0.35)
INSIDE_LIGHT = Material("inside_light", (0.95, 0.97, 1.0, 1.0), roughness=0.4, emissive=(0.9, 0.95, 1.0))
FROST = Material("frost", (0.42, 0.47, 0.50, 1.0), metallic=0.0, roughness=0.35)       # Milchglas
SIGNAL = (0.80, 0.075, 0.012)
FLUOR = (0.75, 0.72, 0.04)                 # gelbe Warnfolie

HW = 1.05
Z0, ZR = -0.92, 2.90                       # Koffer vorn und hinten
Y0, Y1 = 0.40, 2.75
CUT = -0.86                                # hier endet das Fahrerhaus im Koffer
AXLE, RADIUS, ARCH = 1.85, 0.37, 0.45
WHEEL_X = 0.895
OPEN_X, OPEN_Y = 0.85, (0.66, 2.42)
HINGE_OUT = 0.012                          # die Scharnierachse liegt so weit vor dem Heck
THICK = 0.040
BAND = (0.98, 1.30)
THIN = (0.90, 0.935)

SPEC = dict(VAN)
SPEC.update(
    color=(0.90, 0.90, 0.86), length=6.02, half_width=0.99, tire=0.24,
    roof=[(-2.30, 1.33), (-1.50, 2.24), (-0.98, 2.375), (0.8, 2.38), (2.70, 2.36), (2.935, 1.37)], win_y=(1.48, 2.06), cabin_seams=(), rear_doors=False,
    pillars=[(-1.00, -1.00, 0.26, "paint"), (0.23, 0.23, 0.28, "paint"), (1.52, 1.52, 0.16, "paint"), (2.72, 2.66, None, "paint")],
    seams=[(-1.94, -1.94, 1.9, 6.0), (-1.02, -1.02, 0.9, 6.0)], handles=[-1.18], slide_rail=[], mirror=(-1.86, 1.56),
    bands=[(-2.42, BAND[0], None, BAND[1], STRIPE, WHITE), (-1.50, THIN[0], -0.80, THIN[1], STRIPE, WHITE)], extras=())
SPEC["face"] = dict(VAN["face"])
SPEC["face"].update(grille=[(0, 2.85), (0.44, 2.85), (0.52, 3.4), (0.50, 4.9), (0, 5.0)], grille_fill=("bars", 3, "plastic", GREY))


def shade(p):
    g = 0.74 + 0.26 * float(smooth01((p[1] - 0.4) / 0.9))
    return (g, g, g)


def clip_z(mesh, z1):
    """Alles hinter z1 abschneiden (Normalen und Farben laufen mit)."""
    for s in mesh.mats.values():
        pos, nrm, col = (np.concatenate(s[k]) for k in ("pos", "nrm", "col"))
        z = pos[:, :, 2]
        keep = (z <= z1).all(axis=1)
        out = [[pos[keep]], [nrm[keep]], [col[keep]]]
        for i in np.flatnonzero(~keep & (z < z1).any(axis=1)):
            poly = []
            v = [np.concatenate([pos[i, k], nrm[i, k], col[i, k]]) for k in range(3)]
            for a, b in zip(v, v[1:] + v[:1]):
                if a[2] <= z1:
                    poly.append(a)
                if (a[2] < z1) != (b[2] < z1):
                    poly.append(a + (b - a) * ((z1 - a[2]) / (b[2] - a[2])))
            for k in range(1, len(poly) - 1):
                t = np.array([poly[0], poly[k], poly[k + 1]])
                for o, j in zip(out, (0, 3, 6)):
                    o.append(t[None, :, j:j + 3])
        s["pos"], s["nrm"], s["col"] = ([np.concatenate(o)] for o in out)


def doors_image():
    """Bild der Hecktüren, rechte Hälfte: (Vieleck in (x, y), Farbe oder None = Lack), das Erste liegt oben. Gilt für "hatch" und "door"."""
    y0, y1 = OPEN_Y
    out = [(box(-0.1, y0, 0.0045, y1), BLACK), (box(OPEN_X - 0.007, y0, OPEN_X, y1), BLACK), (box(0, y0, OPEN_X, y0 + 0.007), BLACK), (box(0, y1 - 0.007, OPEN_X, y1), BLACK)]
    win = rounded([(0.13, 1.62), (0.71, 1.62), (0.71, 2.24), (0.13, 2.24)], 0.05)
    out += [(win, (0.05, 0.065, 0.08)), (win.buffer(0.020), BLACK)]
    out.append((rounded([(0.045, 1.33), (0.185, 1.33), (0.185, 1.52), (0.045, 1.52)], 0.02), DARK))                 # Griffmulde
    field = box(0.0, 0.70, OPEN_X - 0.03, 1.24)
    step = 0.155
    for k in range(-1, 14):                                                                                         # Schraffur: steigt zur Mitte hin an
        c = 0.70 + k * step
        poly = Polygon([(0, c), (0, c + step), (2, c + step - 2), (2, c - 2)]).intersection(field)
        if not poly.is_empty:
            out.append((poly, SIGNAL if k % 2 else FLUOR))
    out.append((box(0.0, 1.245, OPEN_X - 0.03, BAND[1]), SIGNAL))
    return out


class Ambulance:
    def __init__(self, detail):
        self.d = detail
        cab = Car("rettungswagen", SPEC, detail).build()
        cab.paint = PAINT
        self.mesh = cab.mesh
        clip_z(self.mesh, CUT)
        old = [k for k in self.mesh.mats if k[0] == "paint"]
        for k in old:                      # ein einziger Lack für Fahrerhaus und Koffer
            s = self.mesh.mats.pop(k)
            s["m"] = PAINT
            self.mesh.mats[PAINT.key()] = s
        fx = next(abs(x) for x, z in cab.wheel_specs().values() if z < 0)
        self.front = (fx, SPEC["axles"][0])
        self.box_body()
        self.under()

    def wheel_specs(self):
        x, z = self.front
        return {"fl": (-x, z), "fr": (x, z), "rl": (-WHEEL_X, AXLE), "rr": (WHEEL_X, AXLE)}

    def add(self, m, tris, color=WHITE, angle=35, mirror=False):
        self.mesh.tris(MATS["plastic" if m == "gloss" and not self.d else m] if isinstance(m, str) else m, tris, color, angle, mirror)

    def rb(self, m, c, size, bevel=0.01, color=WHITE, mirror=False):
        self.add(m, rbox(c, size, bevel) if self.d else plain_box(c, size), color, 35 if self.d else 0, mirror)

    # ------------------------------------------------------------------ Koffer
    def box_body(self):
        d = self.d
        b = Prism(self.mesh, [(Z0, Y0), (Z0, 2.28), (-0.56, Y1), (ZR, Y1), (ZR, Y0)], [0.10, 0.16, 0.10], HW, 0.075, 0.0, d, shade, True, PAINT)
        self.b = b
        tf = b.top_f
        n = 11 if d else 5
        arch = [(AXLE - ARCH * math.cos(math.pi * k / n), RADIUS + ARCH * math.sin(math.pi * k / n)) for k in range(n + 1)]
        well = Polygon([(AXLE - ARCH, 0)] + arch + [(AXLE + ARCH, 0)])
        for i, sf in enumerate(b.sides):
            right = i == 0
            sf.put(well, None, None)
            pa = sf.patch
            if d:
                seams = [LineString([(-0.72, 0.52), (2.70, 0.52)])]
                if right:                                        # Schiebetür
                    door = rounded([(-0.62, 0.52), (0.46, 0.52), (0.46, 2.34), (-0.62, 2.34)], 0.05)
                    seams = [door.exterior, LineString([(0.62, 0.52), (1.30, 0.52)]), rounded([(0.62, 0.56), (1.30, 0.56), (1.30, 0.86), (0.62, 0.86)], 0.03).exterior]
                    win = rounded([(-0.46, 1.56), (0.30, 1.56), (0.30, 2.16), (-0.46, 2.16)], 0.06)
                    sf.put(box(0.50, 1.405, 1.66, 1.435), MATS["plastic"], BLACK, -0.012, (MATS["plastic"], BLACK, None))       # Laufschiene
                else:                                            # Klappen der Außenfächer
                    seams = [rounded([(z0, y0), (z1, y0), (z1, y1), (z0, y1)], 0.03).exterior for z0, z1, y0, y1 in
                             ((-0.72, -0.10, 0.52, 2.30), (0.02, 1.28, 0.52, 0.86), (2.36, 2.76, 0.52, 0.86))]
                    win = rounded([(0.34, 1.62), (1.00, 1.62), (1.00, 2.16), (0.34, 2.16)], 0.06)
                sf.put(unary_union([s.buffer(0.005, cap_style=2) for s in seams]), MATS["plastic"], BLACK)
                sf.put(win, FROST, WHITE)
                sf.put(win.buffer(0.018), MATS["plastic"], BLACK)
                sg = 1 if right else -1
                for z, y in ((((0.33, 1.44)),) if right else ((-0.20, 1.44), (0.65, 0.80), (2.56, 0.80))):                      # Griffe
                    sf.put(rounded([(z - 0.085, y - 0.045), (z + 0.085, y - 0.045), (z + 0.085, y + 0.045), (z - 0.085, y + 0.045)], 0.02), MATS["plastic"], DARK, -0.014,
                           (MATS["plastic"], BLACK, None))
                    self.add("metal", rbox((sg * (HW + 0.002), y + 0.005, z), (0.016, 0.026, 0.150), 0.006), SILVER, 40)
                for z in (-0.35, 0.95, 2.35):                    # Umfeldleuchten unter der Dachkante
                    self.add("plastic", plain_box((sg * (HW + 0.004), 2.52, z), (0.030, 0.085, 0.27)), DARK, 0)
                    self.add("light_front", plain_box((sg * (HW + 0.014), 2.52, z), (0.020, 0.055, 0.235)), LENS, 0)
                for z in (-0.80, 1.36, 2.78):                    # gelbe Seitenmarkierung
                    self.add("gloss", plain_box((sg * (HW + 0.002), 0.47, z), (0.016, 0.035, 0.09)), AMBER, 0)
            else:
                win = box(-0.46, 1.56, 0.30, 2.16) if right else box(0.34, 1.62, 1.00, 2.16)
                sf.put(win, FROST, WHITE)
            sf.put(box(-2, BAND[0], ZR - 0.075, BAND[1]), STRIPE, WHITE)
            sf.put(box(-2, THIN[0], ZR - 0.075, THIN[1]), STRIPE, WHITE)
            del pa
        self.rear(tf, b.t_back)
        b.finish()
        self.well(arch)

    def rear(self, tf, t):
        d = self.d

        def on(poly):                      # (x, y) am Heck -> (t, x) der Fläche
            return Polygon([(t(y), x) for x, y in poly.exterior.coords])

        hole = box(0, OPEN_Y[0], OPEN_X, OPEN_Y[1])
        if d:
            opening = Field(tf.patch, on(hole))
            tf.rest = tf.rest.difference(on(hole))
            for poly, col in doors_image():
                for q in polys(poly):
                    opening.put(on(q), HATCH, col)
            opening.finish(HATCH)
            self.add(HATCH, rbox((0.115, 1.425, ZR + 0.013), (0.022, 0.150, 0.026), 0.007), SILVER, 40, True)                        # Griffe
            tf.put(on(hole.buffer(0.014, join_style=2).intersection(box(0, 0, 2, 3))), MATS["plastic"], BLACK)
            for y in (0.86, 1.56, 2.24):                                                                                             # Scharniere auf der Achse
                self.add("metal", tube([(OPEN_X + 0.004, y - 0.05, ZR + 0.010), (OPEN_X + 0.004, y + 0.05, ZR + 0.010)], 0.010, 5), SILVER, 50, True)
        else:
            win = box(0.13, 1.62, 0.71, 2.24)
            tf.put(on(win), MATS["glass"], WHITE)
            for k in range(4):
                tf.put(on(box(0, 0.70 + 0.15 * k, 0.82, 0.85 + 0.15 * k)), STRIPE if k % 2 else PAINT, WHITE)
        # Leuchten neben und über den Türen
        for y0, y1, m, col in ((0.72, 0.84, "gloss", AMBER), (0.845, 1.10, "light_rear", RED), (1.105, 1.20, "gloss", REVERSE)):
            tf.put(on(box(0.880, y0, 0.965, y1)), MATS[m if d or m != "gloss" else "plastic"], col)
        if d:
            tf.put(on(box(0.900, 0.88, 0.945, 1.065)), MATS["light_rear"], RED_LIT)
            tf.put(on(box(0.872, 0.70, 0.973, 1.22)), MATS["plastic"], DARK)
            for x0, x1, m, col in ((0.70, 0.93, "light_rear", RED_LIT), (0.45, 0.68, "gloss", AMBER), (-0.1, 0.17, "light_front", LENS)):
                tf.put(on(box(x0, 2.51, x1, 2.59)), MATS[m], col)
            tf.put(on(box(0.43, 2.495, 0.95, 2.605)), MATS["plastic"], DARK)
            tf.put(on(box(-0.1, 2.495, 0.185, 2.605)), MATS["plastic"], DARK)
            field = box(0, 0.555, 0.97, 0.645)                                                                                       # Warnfolie unter den Türen
            for k in range(-2, 12):
                q = Polygon([(k * 0.11, 0.555), (k * 0.11 + 0.055, 0.555), (k * 0.11 + 0.1, 0.645), (k * 0.11 + 0.045, 0.645)]).intersection(field)
                if polys(q):
                    tf.put(on(q), STRIPE, WHITE)
            f0, f1 = self.b.t_front(2.44), self.b.t_front(2.50)                                                                     # Begrenzungsleuchten vorn oben
            tf.put(box(f0, 0.74, f1, 0.88), MATS["light_front"], DRL)

    def well(self, arch):
        t, lip = [], []
        pts = [(AXLE - ARCH, Y0)] + [p for p in arch if p[1] > Y0] + [(AXLE + ARCH, Y0)]
        for (za, ya), (zb, yb) in zip(pts, pts[1:]):
            c = np.array([0, RADIUS, AXLE]) - np.array([0, (ya + yb) / 2, (za + zb) / 2])
            t += facing([[(HW, ya, za), (HW, yb, zb), (0.62, yb, zb)], [(HW, ya, za), (0.62, yb, zb), (0.62, ya, za)]], c)
            if self.d:
                o = lambda zz, yy, r: np.array((HW + 0.016, RADIUS + (yy - RADIUS) * r, AXLE + (zz - AXLE) * r))  # noqa: E731
                p, q, p1, q1 = o(za, ya, 1.0), o(zb, yb, 1.0), o(za, ya, 1.09), o(zb, yb, 1.09)
                s = np.array((0.016, 0, 0))
                lip += facing([[p, q, q1], [p, q1, p1]], (1, 0, 0)) + facing([[p1, q1, q1 - s], [p1, q1 - s, p1 - s]], -c) + facing([[p, q, q - s], [p, q - s, p - s]], c)
        if self.d:                         # Innenwand des Radkastens
            inner = Polygon([(z, y) for z, y in pts])
            v, idx = triangulate(inner)
            t += facing([[(0.62, *v[k][::-1]) for k in tri] for tri in idx], (1, 0, 0))
        self.add("plastic", t, BLACK, 50, True)
        if lip:
            self.add("plastic", lip, DARK, 40, True)

    def under(self):
        d = self.d
        self.add("plastic", plain_box((0, 0.42, 0.85), (1.16, 0.26, 3.5)), BLACK, 0)                                     # Rahmen
        self.rb("plastic", (0, 0.462, ZR + 0.055), (1.98, 0.135, 0.19), 0.03, DARK)                              # Heckstoßstange mit Tritt
        if not d:
            self.rb("plastic", (0, 0.40, -0.78), (1.96, 0.14, 0.20), 0.02, DARK)
            return
        self.add("metal", rbox((0, 0.531, ZR + 0.062), (1.20, 0.012, 0.135), 0.004), GREY, 30)                   # Riffelblech
        for k in range(9):
            self.add("metal", plain_box((-0.52 + 0.13 * k, 0.5385, ZR + 0.062), (0.075, 0.005, 0.10)), SILVER, 0)
        self.add("light_rear", plain_box((0.86, 0.462, ZR + 0.149), (0.12, 0.045, 0.010)), RED, 0, True)
        self.add("plastic", rbox((0, 0.40, Z0 + 0.03), (2.02, 0.12, 0.10), 0.02), DARK, 35)                       # Übergang Fahrerhaus-Koffer
        for z0, z1 in ((-0.60, 0.44),):                                                                           # Tritt unter der Schiebetür
            self.add("plastic", rbox((HW - 0.116, 0.355, (z0 + z1) / 2), (0.26, 0.055, z1 - z0), 0.014), DARK, 35)
            self.add("metal", rbox((HW - 0.05, 0.3855, (z0 + z1) / 2), (0.13, 0.008, z1 - z0 - 0.08), 0.003), SILVER, 35)
        for z0, z1 in ((0.56, 1.30), (2.40, 2.78)):
            self.add("plastic", plain_box((HW - 0.075, 0.385, (z0 + z1) / 2), (0.13, 0.07, z1 - z0)), DARK, 0, True)
        self.add("metal", tube([(-0.66, 0.31, 1.0), (-0.70, 0.30, 2.5), (-0.72, 0.29, 2.96)], 0.030, 6), (0.25, 0.26, 0.28), 50)       # Auspuff


# ------------------------------------------------------------------ innen
RX, RY, RZ = 0.95, (0.66, 2.50), (0.0, 2.82)
IM = dict(KIT_MATS)
IM.update(light=INSIDE_LIGHT, frost=FROST)
WALL, FLOOR = lin("#dfe2e0"), lin("#5b6670")
CAB_W, CAB_D = lin("#eff0ec"), lin("#c5cacc")
TOP = lin("#3a4148")
YELL = lin("#efb916")


def corner_dark(p, extra=1.0):
    """Ecken und Kanten des Raums etwas dunkler."""
    k = 1.0
    for e, w in ((p[1] - RY[0], 0.42), (RY[1] - p[1], 0.20), (RX - abs(p[0]), 0.30), (p[2] - RZ[0], 0.35)):
        k *= 1 - w * math.exp(-max(e, 0) / 0.16)
    return k * extra


class Room(P):
    def plane(self, mat, f, us, vs, out, color, hole=None):
        """Wandfläche mit Verlauf zu den Ecken; f(u, v) -> Punkt."""
        pa = Patch(self.mesh, f, us, vs, out, shade=lambda p: tuple(c * corner_dark(p) for c in color), mirror=False)
        reg = box(us[0], vs[0], us[-1], vs[-1])
        pa.fill(self.mats[mat], reg if hole is None else reg.difference(hole))
        return pa


def room():
    p = Room("Raum", IM)
    x1, (y0, y1), (z0, z1) = RX, RY, RZ
    ox, oy = OPEN_X, OPEN_Y[1]
    zs, ys = [z0, 0.15, 0.6, 1.4, 2.3, z1], [y0, 0.78, 1.1, 1.8, 2.35, y1]
    xs = [-x1, -0.8, -0.4, 0.4, 0.8, x1]
    p.plane("rubber", lambda x, z: np.array([x, y0, z]), xs, zs, (0, 1, 0), FLOOR)
    p.plane("plastic", lambda x, z: np.array([x, y1, z]), xs, zs, (0, -1, 0), WALL)
    p.plane("plastic", lambda x, y: np.array([x, y, z0]), xs, ys, (0, 0, 1), WALL)
    for s in (-1, 1):
        p.plane("plastic", lambda z, y, s=s: np.array([s * x1, y, z]), zs, ys, (-s, 0, 0), WALL)
    p.plane("plastic", lambda x, y: np.array([x, y, z1]), xs, ys, (0, 0, -1), WALL, box(-ox, 0, ox, oy))
    # Laibung der Öffnung
    e = ZR - 0.001
    for s in (-1, 1):
        p.add("plastic", facing([[(s * ox, y0, z1), (s * ox, y0, e), (s * ox, oy, e)], [(s * ox, y0, z1), (s * ox, oy, e), (s * ox, oy, z1)]], (-s, 0, 0)), lin("#565c61"), 0)
    p.add("plastic", facing([[(-ox, oy, z1), (ox, oy, z1), (ox, oy, e)], [(-ox, oy, z1), (ox, oy, e), (-ox, oy, e)]], (0, -1, 0)), lin("#565c61"), 0)
    p.add("rubber", facing([[(-ox, y0, z1), (ox, y0, z1), (ox, y0, e)], [(-ox, y0, z1), (ox, y0, e), (-ox, y0, e)]], (0, 1, 0)), FLOOR, 0)
    p.box("metal", (0, y0 + 0.001, 2.855), (1.66, 0.006, 0.07), lin("#aab0b5"), 0.002)                          # Ladekante
    # Schienen für die Trage
    for x in (-0.262, 0.262):
        p.box("metal", (x, y0 + 0.002, 1.45), (0.070, 0.006, 2.64), lin("#9aa1a7"), 0)
        for s in (-1, 1):
            p.box("metal", (x + s * 0.036, y0 + 0.007, 1.45), (0.007, 0.016, 2.64), lin("#c3c8cd"), 0)
    p.box("metal", (0, y0 + 0.009, 0.42), (0.36, 0.018, 0.12), lin("#8b9196"), 0.004)                           # Verriegelung
    p.box("plastic", (0, y0 + 0.018, 0.42), (0.10, 0.010, 0.05), lin("#d8301a"), 0.003)
    left_side(p)
    right_side(p)
    # Trennwand: Fenster zum Fahrerhaus, Schalttafel
    win = rounded([(-0.36, 1.48), (0.36, 1.48), (0.36, 1.98), (-0.36, 1.98)], 0.05)
    pa = Patch(p.mesh, lambda x, y: np.array([x, y, 0.004]), [-1, 1], [0, 3], (0, 0, 1), mirror=False)
    pa.fill(IM["gloss"], win, (0.012, 0.016, 0.02))
    pa.fill(IM["rubber"], win.buffer(0.025).difference(win), BLACK, 0.003)
    pa.walls(IM["rubber"], win.buffer(0.025), 0.004, BLACK)
    p.box("plastic", (0.0, 2.17, 0.010), (0.42, 0.16, 0.022), CAB_D, 0.006)
    for k, c in enumerate(("#3f8f55", "#efb916", "#2d5f9e", "#d8301a")):
        p.box("gloss", (-0.12 + 0.08 * k, 2.17, 0.023), (0.035, 0.035, 0.010), lin(c), 0.003)
    p.box("plastic", (0, 1.05, 0.006), (0.74, 0.66, 0.014), CAB_D, 0.005)
    # Decke: zwei Lichtleisten, Haltestange, Haken für die Infusion
    for s in (-1, 1):
        p.box("plastic", (s * 0.34, y1 - 0.008, 1.42), (0.145, 0.018, 2.36), WALL, 0.005)
        p.box("light", (s * 0.34, y1 - 0.018, 1.42), (0.100, 0.012, 2.28), WHITE, 0.004)
    p.tube("plastic", [(0.10, y1, 0.42), (0.10, y1 - 0.075, 0.42), (0.10, y1 - 0.085, 0.46), (0.10, y1 - 0.085, 2.36), (0.10, y1 - 0.075, 2.40), (0.10, y1, 2.40)], 0.014, YELL, 8)
    p.tube("plastic", [(0.10, y1, 1.41), (0.10, y1 - 0.085, 1.41)], 0.010, YELL, 6)
    p.box("plastic", (-0.13, y1 - 0.004, 1.00), (0.09, 0.010, 0.09), CAB_D, 0.003)
    p.tube("metal", [(-0.13, y1, 1.0), (-0.13, y1 - 0.06, 1.0), (-0.13, y1 - 0.078, 1.012), (-0.13, y1 - 0.075, 1.03), (-0.13, y1 - 0.055, 1.034)], 0.004, SILVER, 5)
    return p


def left_side(p):
    """Links (-x): Schubladenblock, Arbeitsplatte mit Monitor, offene Hängefächer; vorn ein hoher Schrank."""
    d = 0.40
    xf = -RX + d                                                    # Vorderkante
    z0, z1 = 0.44, 2.46
    y0, y1 = RY[0], 1.42
    p.box("plastic", (-RX + d / 2 - 0.006, (y0 + 0.05 + y1) / 2, (z0 + z1) / 2), (d - 0.012, y1 - y0 - 0.05, z1 - z0), CAB_D, 0.006)
    p.box("plastic", (-RX + d / 2 - 0.03, y0 + 0.03, (z0 + z1) / 2), (d - 0.06, 0.06, z1 - z0 - 0.02), BLACK, 0)                  # Sockel
    p.box("plastic", (-RX + d / 2 + 0.006, y1 + 0.015, (z0 + z1) / 2), (d + 0.014, 0.030, z1 - z0 + 0.02), TOP, 0.008)
    p.tube("metal", [(xf + 0.018, y1 + 0.048, z0 + 0.03), (xf + 0.018, y1 + 0.048, z1 - 0.03)], 0.007, SILVER, 6)                  # Reling
    for z in np.linspace(z0 + 0.05, z1 - 0.05, 4):
        p.box("metal", (xf + 0.012, y1 + 0.035, z), (0.012, 0.030, 0.014), SILVER, 0)
    rows = [(0.725, 0.945), (0.955, 1.115), (1.125, 1.255), (1.265, 1.400)]
    tags = ["#2d5f9e", "#d8301a", "#3f8f55", "#efb916", "#2d5f9e", "#3f8f55", "#efb916", "#d8301a", "#d8301a", "#2d5f9e", "#efb916", "#3f8f55"]
    n = 3
    for c in range(n):
        a, b = z0 + (z1 - z0) * c / n + 0.006, z0 + (z1 - z0) * (c + 1) / n - 0.006
        for r, (ya, yb) in enumerate(rows):
            p.box("plastic", (xf - 0.004, (ya + yb) / 2, (a + b) / 2), (0.022, yb - ya, b - a), CAB_W, 0.005)
            p.box("metal", (xf + 0.012, yb - 0.028, (a + b) / 2), (0.014, 0.012, (b - a) * 0.42), SILVER, 0)
            p.box("plastic", (xf + 0.0075, (ya + yb) / 2 - 0.020, a + 0.085), (0.002, 0.034, 0.10), lin(tags[(c * 4 + r) % 12]), 0)
    # Rückwand über der Platte: Schiene mit Anschlüssen, Monitor
    p.box("metal", (-RX + 0.010, 1.66, 1.75), (0.018, 0.045, 1.20), lin("#aab0b5"), 0.004)
    for k, c in enumerate(("#e9ecec", "#2d2f33", "#efb916", "#e9ecec")):
        p.rev("plastic", [(0.0, 0.021), (0.022, 0.018), (0.024, 0.0)], (-RX + 0.016, 1.66, 1.30 + 0.17 * k), "x", lin(c), 10, 30)
    p.box("plastic", (-RX + 0.075, 1.605, 0.78), (0.085, 0.24, 0.32), TOP, 0.012)
    p.box("plastic", (-RX + 0.030, 1.605, 0.78), (0.060, 0.10, 0.10), BLACK, 0)
    xs = -RX + 0.1185
    p.add("screen", facing([[(xs, 1.512, 0.65), (xs, 1.698, 0.65), (xs, 1.698, 0.87)], [(xs, 1.512, 0.65), (xs, 1.698, 0.87), (xs, 1.512, 0.87)]], (1, 0, 0)), WHITE, 0)
    pts = [(0, 0), (0.08, 0), (0.11, 0.02), (0.13, -0.005), (0.15, 0.055), (0.17, -0.02), (0.19, 0), (0.21, 0)]
    for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
        w = 0.0025
        q = [(xs + 0.001, 1.63 + v0 - w, 0.865 - u0), (xs + 0.001, 1.63 + v1 - w, 0.865 - u1), (xs + 0.001, 1.63 + v1 + w, 0.865 - u1), (xs + 0.001, 1.63 + v0 + w, 0.865 - u0)]
        p.add("screen_line", facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], (1, 0, 0)), WHITE, 0)
    p.box("screen_line", (xs + 0.0005, 1.555, 0.80), (0.002, 0.020, 0.09), WHITE, 0)
    for k, c in enumerate(("#3f8f55", "#efb916", "#d8301a")):
        p.box("gloss", (xs, 1.67 - 0.05 * k, 0.905), (0.008, 0.026, 0.026), lin(c), 0.003)
    p.box("cloth", (-0.76, y1 + 0.075, 2.20), (0.16, 0.09, 0.24), WHITE, 0.012)                                  # Handschuhe, Desinfektion
    p.box("plastic", (-0.76, y1 + 0.121, 2.20), (0.06, 0.003, 0.14), lin("#2d5f9e"), 0)
    p.rev("gloss", [(0.0, 0.032), (0.12, 0.032), (0.135, 0.014), (0.16, 0.012), (0.165, 0)], (-0.76, y1 + 0.028, 1.93), "y", lin("#7fb6d6"), 10, 40)
    # Hängefächer, offen, mit Kisten
    ya, yb, dd = 1.84, 2.44, 0.30
    xb = -RX + dd
    t = 0.018
    za, zb = 0.44, 2.46
    for y in (ya, 2.13, yb):
        p.box("plastic", (-RX + dd / 2, y, (za + zb) / 2), (dd, t, zb - za), CAB_W, 0)
    cells = 5
    for k in range(cells + 1):
        p.box("plastic", (-RX + dd / 2 - 0.002, (ya + yb) / 2, za + t / 2 + (zb - za - t) * k / cells), (dd - 0.004, yb - ya, t), CAB_W, 0)
    p.plane("plastic", lambda z, y: np.array([-RX + 0.002, y, z]), [za, zb], [ya, yb], (1, 0, 0), lin("#7c8489"))
    for y in (ya + 0.045, 2.13 + 0.045):                            # Haltekante
        p.box("plastic", (xb - 0.004, y - 0.010, (za + zb) / 2), (0.006, 0.055, zb - za), lin("#9fb4c0"), 0)
    stock = [("#d8301a", 0.8), ("#2d5f9e", 0.6), ("#efb916", 0.7), ("#e9ecec", 0.85), ("#3f8f55", 0.6), ("#e9ecec", 0.7), ("#2d5f9e", 0.8), ("#d8301a", 0.55), ("#3f8f55", 0.8), ("#efb916", 0.6)]
    w = (zb - za) / cells
    for k, (c, h) in enumerate(stock):
        y = (ya if k < 5 else 2.13) + t / 2
        z = za + w * (k % 5 + 0.5)
        hh = 0.25 * h
        p.box("plastic", (-RX + 0.15, y + hh / 2, z - 0.045), (0.22, hh, w * 0.58), lin(c), 0.010)
        p.box("plastic", (-RX + 0.2605, y + hh * 0.62, z - 0.045), (0.002, 0.045, w * 0.34), WHITE, 0)
        if k % 2:
            p.box("cloth", (-RX + 0.13, y + 0.055, z + 0.128), (0.18, 0.11, 0.075), WHITE, 0)
        else:
            p.rev("cloth", [(0, 0), (0, 0.036), (0.10, 0.036), (0.10, 0)], (-RX + 0.20, y, z + 0.130), "y", WHITE, 10, 35)
    # hoher Schrank vorn
    p.box("plastic", (-RX + 0.19, (RY[0] + 2.44) / 2, 0.225), (0.38, 2.44 - RY[0], 0.41), CAB_D, 0.008)
    for ya2, yb2 in ((0.72, 1.40), (1.42, 2.42)):
        p.box("plastic", (-RX + 0.388, (ya2 + yb2) / 2, 0.225), (0.018, yb2 - ya2, 0.385), CAB_W, 0.006)
        p.box("metal", (-RX + 0.402, 1.33 if ya2 < 1 else 1.52, 0.375), (0.014, 0.11, 0.014), SILVER, 0.003)
    p.box("plastic", (-RX + 0.3985, 1.92, 0.225), (0.003, 0.13, 0.13), lin("#3f8f55"), 0)


def right_side(p):
    """Rechts (+x): Sauerstoff, Stellplatz für den Rucksack, Sitzbank mit Lehne, Hängeschränke."""
    # Sauerstoffflasche im Halter
    c = (0.80, RY[0] + 0.03, 0.135)
    p.box("plastic", (0.80, RY[0] + 0.015, 0.135), (0.26, 0.030, 0.25), TOP, 0.006)
    prof = [(0, 0.075), (0.012, 0.085), (0.66, 0.085)]
    p.rev("gloss", prof, c, "y", lin("#2b5a86"), 14, 40)
    p.rev("gloss", [(0.66, 0.085), (0.71, 0.078), (0.755, 0.050), (0.775, 0.026), (0.80, 0.024), (0.80, 0)], c, "y", WHITE, 14, 50)
    p.rev("metal", [(0.79, 0), (0.79, 0.018), (0.85, 0.018), (0.85, 0)], c, "y", lin("#c9a04a"), 10, 30)
    p.rev("plastic", [(0.85, 0), (0.85, 0.034), (0.875, 0.034), (0.88, 0)], c, "y", TOP, 10, 30)
    p.tube("metal", [(0.80, RY[0] + 0.845, 0.135), (0.71, RY[0] + 0.845, 0.135)], 0.013, lin("#c9a04a"), 8)
    p.rev("gloss", [(-0.010, 0), (-0.010, 0.028), (0.010, 0.028), (0.012, 0)], (0.72, RY[0] + 0.885, 0.140), "z", WHITE, 12, 30)
    p.tube("metal", [(0.72, RY[0] + 0.845, 0.135), (0.72, RY[0] + 0.87, 0.139)], 0.006, lin("#c9a04a"), 6)
    p.tube("rubber", catmull([(0.71, RY[0] + 0.845, 0.135), (0.66, RY[0] + 0.86, 0.15), (0.70, RY[0] + 1.0, 0.10), (0.80, RY[0] + 1.18, 0.04), (0.80, RY[0] + 1.25, 0.0)], 4), 0.007, lin("#3f8f55"), 6)
    for y in (0.86, 1.22):
        p.box("metal", (0.80, y, 0.020), (0.19, 0.035, 0.045), SILVER, 0.004)
        ring = [(0.80 + 0.0885 * math.sin(a), y, 0.135 + 0.0885 * math.cos(a)) for a in np.linspace(-2.6, 2.6, 10)]
        p.add("cloth", strap(ring, 0.032, 0.005, (0, 1, 0)), lin("#d8301a"), 50)
    # Stellplatz Rucksack: Gummimatte, Bügel an der Wand
    p.box("rubber", (0.735, RY[0] + 0.006, 0.555), (0.40, 0.012, 0.48), lin("#2a2d31"), 0.004)
    p.tube("plastic", catmull([(RX, 1.10, 0.36), (RX - 0.035, 1.10, 0.36), (RX - 0.045, 1.10, 0.40), (RX - 0.045, 1.10, 0.71), (RX - 0.035, 1.10, 0.75), (RX, 1.10, 0.75)], 2), 0.010, YELL, 6)
    # Sitzbank
    z0, z1, x0 = 0.86, 2.50, 0.515
    p.box("plastic", ((x0 + RX) / 2 + 0.012, (RY[0] + 1.03) / 2, (z0 + z1) / 2), (RX - x0 - 0.024, 1.03 - RY[0], z1 - z0), CAB_D, 0.008)
    vinyl = lin("#33475c")
    for k in range(3):
        a, b = z0 + (z1 - z0) * k / 3 + 0.005, z0 + (z1 - z0) * (k + 1) / 3 - 0.005
        p.box("plastic", (x0 + 0.010, 0.845, (a + b) / 2), (0.020, 0.30, b - a - 0.02), CAB_W, 0.005)              # Klappen
        p.box("metal", (x0 - 0.002, 0.955, (a + b) / 2), (0.012, 0.014, 0.16), SILVER, 0)
        p.add("cloth", softbox((x0 + 0.215, 1.068, (a + b) / 2), (0.43, 0.085, b - a), 0.026, 2), vinyl, 60)
        p.add("cloth", softbox((RX - 0.040, 1.42, (a + b) / 2), (0.080, 0.48, b - a - 0.05), 0.026, 1), vinyl, 60)
        p.add("cloth", softbox((RX - 0.050, 1.745, (a + b) / 2), (0.070, 0.13, 0.26), 0.024, 1), vinyl, 60)
        for z in (a + 0.10, b - 0.10):                                                                           # Gurte
            p.add("cloth", strap(catmull([(RX - 0.083, 1.18, z), (RX - 0.115, 1.118, z), (RX - 0.24, 1.1135, z)], 2), 0.045, 0.004), BLACK, 50)
        p.box("plastic", (RX - 0.25, 1.119, a + 0.10), (0.055, 0.014, 0.05), lin("#d8301a"), 0)
        p.box("metal", (RX - 0.25, 1.119, b - 0.10), (0.050, 0.010, 0.045), SILVER, 0)
    # Hängeschränke
    za, zb, ya, yb, dd = 0.30, 2.50, 1.98, 2.44, 0.24
    p.box("plastic", (RX - dd / 2 + 0.006, (ya + yb) / 2, (za + zb) / 2), (dd - 0.012, yb - ya, zb - za), CAB_D, 0.008)
    for k in range(4):
        a, b = za + (zb - za) * k / 4 + 0.006, za + (zb - za) * (k + 1) / 4 - 0.006
        p.box("plastic", (RX - dd + 0.006, (ya + yb) / 2, (a + b) / 2), (0.020, yb - ya - 0.03, b - a), CAB_W, 0.006)
        p.box("metal", (RX - dd - 0.007, ya + 0.055, (a + b) / 2), (0.012, 0.014, 0.17), SILVER, 0)
        p.box("plastic", (RX - dd - 0.0045, yb - 0.09, a + 0.085), (0.002, 0.045, 0.10), lin(("#d8301a", "#2d5f9e", "#efb916", "#3f8f55")[k]), 0)
    p.box("rubber", (RX - 0.012, 1.905, 1.68), (0.024, 0.05, 1.50), TOP, 0.006)


def leaf(name, s):
    """Türblatt; Ursprung = Scharnierachse bei x = s·0,85, y = 0, z = Heck + 1,2 cm. Außen das Bild von `doors_image`."""
    p = P(name, IM)
    zf = -HINGE_OUT                        # Außenseite bündig mit dem Heck
    zi = zf - THICK
    gap = 0.004
    reg = box(gap, OPEN_Y[0] + gap, OPEN_X - gap, OPEN_Y[1] - gap)
    pa = Patch(p.mesh, lambda x, y: np.array([s * (x - OPEN_X), y, zf]), [-0.2, 1.2], [0, 1.2, 1.9, 4], (0, 0, 1), shade=shade, mirror=False)
    f = Field(pa, reg)
    for poly, col in doors_image():
        for q in polys(poly):
            f.put(q, DOOR, col)
    f.finish(DOOR)
    pa.walls(IM["rubber"], reg, THICK, BLACK)                                         # Kante; die Wände zeigen nach innen, deshalb gedreht:
    for sl in p.mesh.mats[IM["rubber"].key()]["pos"], p.mesh.mats[IM["rubber"].key()]["nrm"]:
        sl[-1] = sl[-1][:, ::-1] * (1 if sl is p.mesh.mats[IM["rubber"].key()]["pos"] else -1)
    p.add(DOOR, rbox((s * (0.115 - OPEN_X), 1.425, zf + 0.013), (0.022, 0.150, 0.026), 0.007), SILVER, 40)
    # innen: Verkleidung, Fenster, Griffe, Reflexstreifen
    inn = Patch(p.mesh, lambda x, y: np.array([s * (x - OPEN_X), y, zi]), [-0.2, 1.2], [0, 1.2, 1.9, 4], (0, 0, -1), mirror=False)
    g = Field(inn, reg)
    win = rounded([(0.13, 1.62), (0.71, 1.62), (0.71, 2.24), (0.13, 2.24)], 0.05)
    g.put(win, IM["gloss"], (0.05, 0.065, 0.08))
    g.put(win.buffer(0.022), IM["rubber"], BLACK)
    panel = rounded([(0.07, 0.74), (0.78, 0.74), (0.78, 1.54), (0.07, 1.54)], 0.04)
    for k in range(9):
        g.put(Polygon([(0.12 + 0.072 * k, 0.80), (0.156 + 0.072 * k, 0.80), (0.192 + 0.072 * k, 0.86), (0.156 + 0.072 * k, 0.86)]).intersection(box(0.10, 0, 0.75, 3)), IM["reflect"], SIGNAL)
    g.put(box(0.10, 0.80, 0.75, 0.86), IM["reflect"], WHITE)
    g.put(panel, IM["plastic"], lin("#cdd2d2"))
    g.put(panel.buffer(0.006), IM["plastic"], lin("#6f777c"))
    g.finish(IM["plastic"], lin("#dfe2e0"))
    x = lambda q: s * (q - OPEN_X)  # noqa: E731
    p.tube("plastic", catmull([(x(0.115), 1.06, zi + 0.002), (x(0.115), 1.08, zi - 0.045), (x(0.115), 1.14, zi - 0.055), (x(0.115), 1.38, zi - 0.055), (x(0.115), 1.44, zi - 0.045), (x(0.115), 1.46, zi + 0.002)], 2), 0.013, YELL, 8)
    p.box("plastic", (x(0.30), 1.36, zi - 0.008), (0.13, 0.055, 0.018), TOP, 0.006)                           # Entriegelung
    p.box("metal", (x(0.32), 1.36, zi - 0.024), (0.10, 0.020, 0.016), SILVER, 0.005)
    for y in (0.86, 1.56, 2.24):                                                                           # Scharnierband
        p.box("metal", (x(0.815), y, zi - 0.002), (0.05, 0.085, 0.006), SILVER, 0)
    return p


def main(folder=OUT):
    folder = Path(folder)
    near, far = Ambulance(1), Ambulance(0)
    assemble("rettungswagen", near, far, SPEC, folder)
    print("  davon hatch:", sum(len(q) for k, s in near.mesh.mats.items() if k[0] == "hatch" for q in s["pos"]))
    r, dl, dr = room(), leaf("TuerL", -1), leaf("TuerR", 1)
    root = Node("rettungswagen_innen")
    zh = ZR + HINGE_OUT
    root.add(r.node())
    root.add(dl.node((-OPEN_X, 0, zh)))
    root.add(dr.node((OPEN_X, 0, zh)))
    size = Writer().write(folder / "rettungswagen_innen.glb", [root])
    print(f"  rettungswagen_innen: {size / 1024:.0f} KB, {r.count() + dl.count() + dr.count()} Dreiecke")
    report([r, dl, dr])
    save_points("rettungswagen", {
        "ladeboden_y": RY[0], "oeffnung": {"x": [-OPEN_X, OPEN_X], "y": list(OPEN_Y), "z": ZR}, "heck_z": ZR, "tritt": {"y": 0.541, "z": [ZR, ZR + 0.13], "x": [-0.6, 0.6]},
        "licht": {"breite": 2 * RX, "mitte_frei": 0.75, "y": list(RY), "z": [RZ[0], ZR]},
        "scharnier_l": [-OPEN_X, 0, zh], "scharnier_r": [OPEN_X, 0, zh], "tuer_richtung": {"l": -1, "r": 1},
        "griff_aussen_zu": {"l": [-0.115, 1.425, ZR + 0.026], "r": [0.115, 1.425, ZR + 0.026]},
        "griff_aussen_knoten": {"l": [OPEN_X - 0.115, 1.425, 0.014], "r": [0.115 - OPEN_X, 1.425, 0.014]},
        "griff_aussen_offen_105": {k: turn(s, 105, (0.115, 1.425, 0.014)) for k, s in (("l", -1), ("r", 1))},
        "griff_aussen_offen_180": {k: turn(s, 180, (0.115, 1.425, 0.014)) for k, s in (("l", -1), ("r", 1))},
        "griff_innen_knoten": {"l": [OPEN_X - 0.115, 1.26, -0.107], "r": [0.115 - OPEN_X, 1.26, -0.107]},
        "griff_innen_offen_105": {k: turn(s, 105, (0.115, 1.26, -0.107)) for k, s in (("l", -1), ("r", 1))},
        "breite_frei_bei_offenen_tueren": 2 * (OPEN_X - HINGE_OUT - THICK),
        "schienen_x": [-0.262, 0.262], "schiene_y": RY[0] + 0.005, "trage_z": 1.52, "rucksack": [0.735, RY[0] + 0.012, 0.555], "infusion_haken": [-0.13, RY[1] - 0.077, 1.012],
        "sitze": [[0.72, 1.11, z] for z in (1.13, 1.68, 2.23)], "sauerstoff": [0.80, RY[0] + 0.85, 0.135], "innenlicht": [[-0.34, 2.47, 1.42], [0.34, 2.47, 1.42]],
        "schiebetuer_rechts": {"z": [-0.62, 0.46], "y": [0.52, 2.34]}, "dach_y": Y1, "lichtbalken": [0, Y1, 0.0], "aufschrift": {"y": sum(BAND) / 2, "z": 1.55, "x": HW}})
    if "--pruefen" in sys.argv:
        joints([r, dl, dr])


def turn(s, deg, q):
    """Punkt der rechten Tür (x von der Mitte, y, z ab Scharnier) nach dem Öffnen, in Wagenkoordinaten."""
    a = math.radians(deg) * s
    x, z = s * (q[0] - OPEN_X), q[2]
    return [s * OPEN_X + math.cos(a) * x + math.sin(a) * z, q[1], ZR + HINGE_OUT - math.sin(a) * x + math.cos(a) * z]


if __name__ == "__main__":
    main(next((Path(a[7:]) for a in sys.argv[1:] if a.startswith("--ziel=")), OUT))
