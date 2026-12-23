"""Chlodwigplatz und Wahrzeichen der Südstadt als eigene Modelle (Auftrag 56, nach den Fotos des Spielers und den Kartendaten).

Schreibt `assets/world/square.glb` (Knoten: pavilion, stairs, benches, wall, lm_<name>, lantern_arc) und liefert für placement.json:
  solids   [Ring in Daten-Koordinaten, y0, Höhe] (feste Körper, scripts/world_builder.gd `_add_square`)
Dazu die Bodenflächen: Treppenöffnungen, Pflasterband am Kreisel, Kleinpflaster.

Alle Lagen in Daten-Koordinaten (x Ost, y Nord). Namen der Wahrzeichen sind echte Orte; Schilder gibt es hier keine außer dem U.
"""
from __future__ import annotations

import math

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from glb import Material, Node
from meshkit import Soup

CURB = 0.14
ISLAND = (2.8, -92.0)            # Mitte des Kreisels
ISLAND_R = 14.6
RING_R = 25.5                    # bis hier zählt eine Bordsteinkante zum Kreisel

KIT = Material("square_kit", (1, 1, 1, 1), roughness=0.85)
GLASS = Material("glass", (0.05, 0.09, 0.1, 1), roughness=0.12)
PANE = Material("pane", (0.035, 0.06, 0.07, 0.5), roughness=0.1, blend=True, double_sided=True)

# Treppen zur U-Bahn: Anfang (oben) und Ende (unten) der Mittellinie, Breite. Seit Auftrag 62 offen: Hier entstehen nur Loch, Brüstung und
# Schild; Stufen, Wände und alles darunter baut tools/underground_suedtor.py.
STAIRS = [
    ((13.4, -131.0), (10.9, -117.5), 2.6),          # Bonner Straße, östlicher Gehweg
    ((-23.4, -106.6), (-14.4, -112.1), 2.6),        # Südwestecke zur Merowingerstraße
]
# Torbau der Ulrepforte (Grundriss der Daten): Mitte, Richtung in Grad, halbe Dicke
ULRE_WALL = (-464.0, 247.2, 55.8)
ULRE_HALF = 7.35
PAVILION = {"x": -4.6, "y": -61.6, "w": 4.4, "l": 6.6}
LIFT = {"u": -1.45, "w": 2.3, "l": 2.1}                 # Aufzugschacht im Pavillon (u zählt nach Süden zur Tür), Breite quer, Länge
LIFT_AXIS = 12.4                                        # Achse des Platzes in Grad (placement["plaza"]["axis"]), für den Schacht vor dem Weltbau


def lin(rgb, a=1.0):
    c = np.asarray(rgb, np.float32) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return np.array([*c, a], np.float32)


STEEL, DARK, PALE, WOOD = lin((150, 154, 158)), lin((46, 48, 52)), lin((214, 210, 200)), lin((92, 72, 54))
RAIL = lin((96, 100, 104))
TUFF, TUFF_DARK, SLATE = lin((158, 134, 106)), lin((70, 64, 60)), lin((62, 66, 76))
BASALT, BRICK, LIME = lin((112, 104, 96)), lin((150, 82, 62)), lin((196, 186, 166))


class Frame:
    """Örtliches Achsenkreuz: `along` in Richtung `angle` (Daten), `side` links davon."""

    def __init__(self, x, y, angle):
        self.x, self.y, self.a = x, y, angle
        self.c, self.s = math.cos(angle), math.sin(angle)

    def at(self, u, v):
        return self.x + self.c * u - self.s * v, self.y + self.s * u + self.c * v

    def p3(self, u, h, v):
        x, y = self.at(u, v)
        return (x, h, -y)

    def box(self, soup, mat, u, h0, v, size, color):
        """Quader mit Unterkante h0; size = (entlang, hoch, quer)."""
        x, y = self.at(u, v)
        soup.box(mat, (x, h0 + size[1] / 2, -y), size, yaw=self.a, color=color)

    def rect(self, u0, u1, v0, v1):
        return Polygon([self.at(u0, v0), self.at(u1, v0), self.at(u1, v1), self.at(u0, v1)])


def ring_of(poly):
    return [round(v, 2) for xy in list(poly.exterior.coords)[:-1] for v in xy]


def stair_frames():
    out = []
    for (x0, y0), (x1, y1), width in STAIRS:
        ln = math.hypot(x1 - x0, y1 - y0)
        out.append((Frame(x0, y0, math.atan2(y1 - y0, x1 - x0)), ln, width))
    return out


def lift_hole(grow=0.0):
    f = pavilion_frame(LIFT_AXIS)
    return f.rect(LIFT["u"] - LIFT["l"] / 2 - grow, LIFT["u"] + LIFT["l"] / 2 + grow, -LIFT["w"] / 2 - grow, LIFT["w"] / 2 + grow)


def stair_holes():
    """Öffnungen im Boden: Treppen und Aufzugschacht der U-Bahn."""
    return unary_union([f.rect(0.0, ln, -w / 2, w / 2) for f, ln, w in stair_frames()] + [lift_hole()])


def stair_blocks():
    return unary_union([f.rect(-0.3, ln + 0.3, -w / 2 - 0.3, w / 2 + 0.3) for f, ln, w in stair_frames()])


def pavilion_frame(axis_deg):
    return Frame(PAVILION["x"], PAVILION["y"], math.radians(axis_deg) - math.pi / 2)


def pavilion_poly(axis_deg):
    f = pavilion_frame(axis_deg)
    return f.rect(-PAVILION["l"] / 2, PAVILION["l"] / 2, -PAVILION["w"] / 2, PAVILION["w"] / 2)


def build_stairs(solids):
    s = Soup()
    for f, ln, w in stair_frames():
        for side in (-1, 1):
            v = side * (w / 2 + 0.12)
            f.box(s, KIT, ln / 2, CURB, v, (ln + 0.5, 0.24, 0.26), PALE)                            # Sockel
            f.box(s, KIT, ln / 2, CURB + 1.22, v, (ln + 0.5, 0.06, 0.08), RAIL)                     # Handlauf
            n = max(2, int(ln // 1.7))
            for m in range(n + 1):
                f.box(s, KIT, m * ln / n, CURB + 0.24, v, (0.06, 1.0, 0.06), RAIL)
            a, b = f.p3(0, CURB + 0.28, v), f.p3(ln, CURB + 0.28, v)
            c, d = f.p3(ln, CURB + 1.2, v), f.p3(0, CURB + 1.2, v)
            s.quad(PANE, a, b, c, d)
            solids.append([ring_of(f.rect(-0.25, ln + 0.25, v - 0.14, v + 0.14)), CURB, 1.3])
        # Stirnseite über dem unteren Ende
        f.box(s, KIT, ln + 0.05, CURB, 0.0, (0.26, 0.24, w + 0.5), PALE)
        f.box(s, KIT, ln + 0.05, CURB + 1.22, 0.0, (0.08, 0.06, w + 0.4), RAIL)
        a, b = f.p3(ln + 0.05, CURB + 0.28, -w / 2), f.p3(ln + 0.05, CURB + 0.28, w / 2)
        c, d = f.p3(ln + 0.05, CURB + 1.2, w / 2), f.p3(ln + 0.05, CURB + 1.2, -w / 2)
        s.quad(PANE, a, b, c, d)
        solids.append([ring_of(f.rect(ln, ln + 0.18, -w / 2 - 0.25, w / 2 + 0.25)), CURB, 1.3])
        # blaues Schild mit weißem U auf einem Mast
        post = (-0.1, w / 2 + 0.45)
        f.box(s, KIT, post[0], CURB, post[1], (0.09, 3.0, 0.09), DARK)
        _u_sign(s, f, post[0], CURB + 3.0, post[1], 0.8)
    return Node("stairs", s.primitives())


def _u_sign(s, f, u, h, v, size):
    f.box(s, KIT, u, h, v, (0.12, size, size), lin((28, 66, 150)))
    white = lin((236, 238, 240))
    t = size * 0.13
    for sx in (-1, 1):
        f.box(s, KIT, u, h + size * 0.22, v + sx * size * 0.2, (0.15, size * 0.6, t), white)
    f.box(s, KIT, u, h + size * 0.16, v, (0.15, t, size * 0.4 + t), white)


def build_pavilion(axis_deg, solids):
    """Glaspavillon über dem Aufzug: offene Tür zum Kreisel (u = +hl), Vorraum, hinten der Schacht (Kabine und Türen: scripts/underground)."""
    assert abs(axis_deg - LIFT_AXIS) < 0.05, "LIFT_AXIS nachziehen"
    s = Soup()
    f = pavilion_frame(axis_deg)
    hl, hw = PAVILION["l"] / 2, PAVILION["w"] / 2
    door, su, sl, sw = 0.95, LIFT["u"], LIFT["l"] / 2, LIFT["w"] / 2
    # Boden rund um den Schacht, bündig mit dem Pflaster
    floor = lin((120, 120, 118))
    for u0, u1, v0, v1 in ((su + sl, hl, -hw, hw), (-hl, su - sl, -hw, hw), (su - sl, su + sl, -hw, -sw), (su - sl, su + sl, sw, hw)):
        f.box(s, KIT, (u0 + u1) / 2, CURB - 0.1, (v0 + v1) / 2, (u1 - u0, 0.13, v1 - v0), floor)
    def pane(u0, v0, u1, v1, h0=CURB + 0.06, h1=CURB + 2.9):
        s.quad(PANE, f.p3(u0, h0, v0), f.p3(u1, h0, v1), f.p3(u1, h1, v1), f.p3(u0, h1, v0))
    def wall(u0, u1, v0, v1, h=2.95):
        solids.append([ring_of(f.rect(u0, u1, v0, v1)), CURB - 0.05, h])
    e = 0.06
    for v in (-hw + e, hw - e):
        pane(-hl, v, hl, v)
        wall(-hl, hl, v - 0.05, v + 0.05)
    pane(-hl + e, -hw, -hl + e, hw)
    wall(-hl, -hl + 0.12, -hw, hw)
    for v0, v1 in ((-hw, -door), (door, hw)):
        pane(hl - e, v0, hl - e, v1)
        wall(hl - 0.12, hl, v0, v1)
    pane(hl - e, -door, hl - e, door, CURB + 2.35)
    for u in np.linspace(-hl + e, hl - e, 6):
        for v in (-hw + 0.05, hw - 0.05):
            f.box(s, KIT, u, CURB, v, (0.09, 2.96, 0.09), STEEL)
    for u, v in [(-hl + 0.05, k) for k in (-0.75, 0.75)] + [(hl - 0.05, -door), (hl - 0.05, door)]:
        f.box(s, KIT, u, CURB, v, (0.09, 2.96, 0.09), STEEL)
    f.box(s, KIT, hl - 0.05, CURB + 2.3, 0, (0.09, 0.08, 2 * door), STEEL)
    # Schacht: Rahmen und Seiten aus Glas, Tür zum Vorraum bleibt frei
    for u in (su - sl - 0.05, su + sl + 0.05):
        for v in (-sw - 0.05, sw + 0.05):
            f.box(s, KIT, u, CURB, v, (0.1, 2.96, 0.1), DARK)
    f.box(s, KIT, su + sl + 0.05, CURB + 2.25, 0, (0.1, 0.71, 2 * sw), DARK)
    for v in (-sw - 0.05, sw + 0.05):
        pane(su - sl, v, su + sl, v)
        wall(su - sl, su + sl, v - 0.05, v + 0.05)
    pane(su - sl - 0.05, -sw, su - sl - 0.05, sw)
    wall(su - sl - 0.1, su - sl, -sw, sw)
    for v0, v1 in ((-sw, -0.6), (0.6, sw)):
        f.box(s, KIT, su + sl + 0.05, CURB, (v0 + v1) / 2, (0.08, 2.3, v1 - v0), STEEL)
        wall(su + sl, su + sl + 0.1, v0, v1)
    # flaches Dach mit hellem Lamellenrand
    f.box(s, KIT, 0, CURB + 2.95, 0, (2 * hl + 0.7, 0.12, 2 * hw + 0.7), DARK)
    for k in range(4):
        grow = 0.62 - 0.05 * k
        f.box(s, KIT, 0, CURB + 3.07 + k * 0.13, 0, (2 * hl + grow, 0.08, 2 * hw + grow), PALE)
    f.box(s, KIT, 0, CURB + 3.55, 0, (2 * hl + 0.3, 0.1, 2 * hw + 0.3), lin((120, 122, 124)))
    solids.append([ring_of(f.rect(-hl - 0.3, hl + 0.3, -hw - 0.3, hw + 0.3)), CURB + 2.95, 0.7])
    _u_sign(s, f, hl + 0.3, CURB + 3.05, hw - 0.6, 0.85)
    _u_sign(s, f, -hl - 0.3, CURB + 3.05, -hw + 0.6, 0.85)
    return Node("pavilion", s.primitives())


def build_benches(trees, axis_deg, solids):
    """Lange geschwungene Bänke um die Platanen: ein Bogen zur Platzmitte hin, dunkle Latten auf hellen Füßen."""
    s = Soup()
    a = math.radians(axis_deg)
    nx, ny = math.cos(a), math.sin(a)                  # quer über den Platz
    ax, ay = -16.2, 0.6
    blocks = []
    for i, (x, y) in enumerate(trees):
        side = 1.0 if (x - ax) * nx + (y - ay) * ny > -1.0 else -1.0
        mid = math.atan2(-ny * side, -nx * side) + (0.35 if i % 2 else -0.35)
        r, half = 2.15, math.radians(74)
        n = 9
        for k in range(n):
            t0, t1 = mid - half + 2 * half * k / n, mid - half + 2 * half * (k + 1) / n
            tm = (t0 + t1) / 2
            seg = 2 * r * math.sin((t1 - t0) / 2) + 0.04
            f = Frame(x + math.cos(tm) * r, y + math.sin(tm) * r, tm + math.pi / 2)
            for lane in (-0.17, 0.0, 0.17):
                f.box(s, KIT, 0, CURB + 0.42, lane, (seg, 0.05, 0.14), WOOD)
            if k % 2 == 0:
                f.box(s, KIT, 0, CURB, 0, (0.12, 0.42, 0.4), lin((120, 118, 112)))
            quad = f.rect(-seg / 2, seg / 2, -0.26, 0.26)
            blocks.append(quad)
            solids.append([ring_of(quad), CURB, 0.47])
    return Node("benches", s.primitives()), blocks


def build_low_wall(green, solids, blocked_by):
    """Niedrige Sitzmauer aus dunklen Steinen mit hellen Platten vor dem Grün an der Stadtmauer (Kartäuserwall)."""
    s = Soup()
    blocks = []
    ring = list(green.buffer(0.45).simplify(0.25).exterior.coords)
    for a, b in zip(ring, ring[1:]):
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        if ln < 0.4:
            continue
        f = Frame(a[0], a[1], math.atan2(b[1] - a[1], b[0] - a[0]))
        quad = f.rect(-0.1, ln + 0.1, -0.2, 0.2)
        if quad.intersects(blocked_by):
            continue
        f.box(s, KIT, ln / 2, CURB, 0, (ln + 0.2, 0.42, 0.34), lin((86, 80, 74)))
        f.box(s, KIT, ln / 2, CURB + 0.42, 0, (ln + 0.3, 0.07, 0.46), PALE)
        solids.append([ring_of(quad), CURB, 0.5])
        blocks.append(quad)
    return Node("wall", s.primitives()), blocks


def build_arc_lamp():
    """Bogenlampe der Ringe: grüner Gussmast mit Bogen und Glockenschirm. Der Schirm hängt bei (0, 4,9, 1,0); +z zeigt zur Straße."""
    s = Soup()
    iron = lin((44, 58, 52))
    s.tube(KIT, (0, 0, 0), (0, 0.5, 0), 0.17, 8, iron)
    s.tube(KIT, (0, 0.5, 0), (0, 0.62, 0), 0.13, 8, iron)
    s.tube(KIT, (0, 0.62, 0), (0, 5.2, 0), 0.065, 7, iron)
    pts = [(0, 5.2, 0)]
    for k in range(1, 8):
        t = math.pi * k / 7
        pts.append((0, 5.2 + math.sin(t) * 0.55, 0.5 - math.cos(t) * 0.5))
    for a, b in zip(pts, pts[1:]):
        s.tube(KIT, a, b, 0.04, 6, iron)
    s.tube(KIT, (0, 5.22, 1.0), (0, 5.1, 1.0), 0.09, 8, iron)
    # Glockenschirm: Kegelstumpf
    n = 10
    for k in range(n):
        t0, t1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        lo, hi = 0.34, 0.1
        s.quad(KIT, (math.sin(t0) * lo, 4.86, 1 + math.cos(t0) * lo), (math.sin(t1) * lo, 4.86, 1 + math.cos(t1) * lo),
               (math.sin(t1) * hi, 5.12, 1 + math.cos(t1) * hi), (math.sin(t0) * hi, 5.12, 1 + math.cos(t0) * hi), color=iron)
    lamp = Material("light", (1.0, 0.9, 0.7, 1), roughness=0.5, emissive=(1.0, 0.82, 0.55))
    s.tube(lamp, (0, 4.9, 1.0), (0, 4.78, 1.0), 0.17, 8, None)
    return Node("lantern_arc", s.primitives())


# --- Wahrzeichen ----------------------------------------------------------------------------------------------------

def _cone(s, f, u, v, r, h0, h1, sides, color, r1=0.0, turn=0.0):
    pts = [(math.cos(turn + 2 * math.pi * k / sides), math.sin(turn + 2 * math.pi * k / sides)) for k in range(sides)]
    for k in range(sides):
        (c0, s0), (c1, s1) = pts[k], pts[(k + 1) % sides]
        a, b = f.p3(u + c0 * r, h0, v + s0 * r), f.p3(u + c1 * r, h0, v + s1 * r)
        c, d = f.p3(u + c1 * r1, h1, v + s1 * r1), f.p3(u + c0 * r1, h1, v + s0 * r1)
        if r1 > 0:
            s.quad(KIT, a, b, c, d, color=color)
        else:
            s.tri_list(KIT, [[a, b, c]], color)
    if r1 > 0:
        top = [f.p3(u + c_ * r1, h1, v + s_ * r1) for c_, s_ in pts]
        for k in range(1, sides - 1):
            s.tri_list(KIT, [[top[0], top[k], top[k + 1]]], color)


def _battlements(s, f, u, v, r, h, sides, color, w=0.9):
    for k in range(sides):
        t = 2 * math.pi * (k + 0.5) / sides
        x, y = f.at(u + math.cos(t) * (r - 0.25), v + math.sin(t) * (r - 0.25))
        s.box(KIT, (x, h + 0.45, -y), (0.5, 0.9, w), yaw=f.a + t, color=color)


def _pointed(s, f, u, v, h0, h1, w, face, color, off=0.08):
    """Spitzbogenfeld an der Wand: `face` = Richtung (1/-1 entlang u, 2/-2 entlang v)."""
    spring = h1 - w * 0.9
    prof = [(-w / 2, h0), (w / 2, h0), (w / 2, spring)]
    prof += [(w / 2 - w / 2 * (k / 4) ** 1.6, spring + (h1 - spring) * math.sin(k / 4 * math.pi / 2)) for k in range(1, 5)]
    prof += [(-w / 2 + w / 2 * (k / 4) ** 1.6, spring + (h1 - spring) * math.sin(k / 4 * math.pi / 2)) for k in range(3, -1, -1)]
    sgn = 1 if face > 0 else -1
    pts = []
    for t, h in prof:
        if abs(face) == 1:
            pts.append(f.p3(u + sgn * off, h, v + t))
        else:
            pts.append(f.p3(u + t, h, v + sgn * off))
    want = np.array(f.p3(sgn if abs(face) == 1 else 0, 0, 0 if abs(face) == 1 else sgn)) - np.array(f.p3(0, 0, 0))
    for k in range(1, len(pts) - 1):
        tri = [pts[0], pts[k], pts[k + 1]]
        n = np.cross(np.subtract(tri[1], tri[0]), np.subtract(tri[2], tri[0]))
        if np.dot(n, want) < 0:
            tri = [tri[0], tri[2], tri[1]]
        s.tri_list(KIT, [tri], color)


def square_tower(s, f, u, v, w, h, body, trim, spire=0.0, sides=4, west=-1, gallery=True, windows=True):
    """Quadratischer Kirchturm: Ecklisenen, Portal und großes Spitzbogenfenster an der Westseite, Schallfenster oben, Brüstung, Fialen, Helm."""
    f.box(s, KIT, u, 0, v, (w, h, w), body)
    hw = w / 2
    for su in (-1, 1):
        for sv in (-1, 1):
            f.box(s, KIT, u + su * (hw - 0.4), 0, v + sv * (hw - 0.4), (1.5, h, 1.5), trim)
    for band in (0.42, 0.7, 0.98):
        f.box(s, KIT, u, h * band - 0.25, v, (w + 0.6, 0.5, w + 0.6), trim)
    glass = lin((40, 52, 64))
    if windows:
        for face in (2, -2, -west):
            for off in (-0.24, 0.0, 0.24):
                du, dv = (math.copysign(hw, face), off * w) if abs(face) == 1 else (off * w, math.copysign(hw, face))
                _pointed(s, f, u + du, v + dv, h * 0.47, h * 0.66, w * 0.17, face, trim, 0.06)
                _pointed(s, f, u + du, v + dv, h * 0.48, h * 0.645, w * 0.11, face, glass if off == 0.0 else body * 0.8, 0.1)
        for off in (-0.24, 0.0, 0.24):
            _pointed(s, f, u + west * hw, v + off * w, h * 0.47, h * 0.66, w * 0.17, west, trim, 0.06)
            _pointed(s, f, u + west * hw, v + off * w, h * 0.48, h * 0.645, w * 0.11, west, glass if off == 0.0 else body * 0.8, 0.1)
        _pointed(s, f, u + west * hw, v, 0.2, 4.6, w * 0.32, west, lin((74, 48, 34)))
        _pointed(s, f, u + west * hw, v, h * 0.17, h * 0.4, w * 0.4, west, trim, 0.06)
        _pointed(s, f, u + west * hw, v, h * 0.18, h * 0.385, w * 0.33, west, glass, 0.12)
        for face in (1, -1, 2, -2):
            for off in (-0.2, 0.2):
                du, dv = (math.copysign(hw, face), off * w) if abs(face) == 1 else (off * w, math.copysign(hw, face))
                _pointed(s, f, u + du, v + dv, h * 0.74, h * 0.94, w * 0.2, face, glass)
    if gallery:
        for side in (-1, 1):
            f.box(s, KIT, u, h, v + side * hw, (w + 0.5, 1.1, 0.3), trim)
            f.box(s, KIT, u + side * hw, h, v, (0.3, 1.1, w + 0.5), trim)
        for su in (-1, 1):
            for sv in (-1, 1):
                f.box(s, KIT, u + su * hw, h, v + sv * hw, (0.9, 2.2, 0.9), trim)
                _cone(s, f, u + su * hw, v + sv * hw, 0.7, h + 2.2, h + 4.6, 4, trim, turn=math.pi / 4)
    if spire > 0:
        r = (hw - 0.7) / math.cos(math.pi / sides)
        _cone(s, f, u, v, r, h + 0.1, h + spire, sides, SLATE, turn=math.pi / sides)


def gable_roof(s, f, u0, u1, v, w, h0, rise, color, wall):
    """Satteldach (Firstrichtung u) mit Giebeldreiecken."""
    hw = w / 2
    a0, a1 = f.p3(u0, h0, v - hw), f.p3(u1, h0, v - hw)
    b0, b1 = f.p3(u0, h0, v + hw), f.p3(u1, h0, v + hw)
    r0, r1 = f.p3(u0, h0 + rise, v), f.p3(u1, h0 + rise, v)
    s.quad(KIT, a0, a1, r1, r0, color=color)
    s.quad(KIT, b1, b0, r0, r1, color=color)
    s.tri_list(KIT, [[a1, b1, r1], [b0, a0, r0]], wall)


def build_landmarks(solids):
    nodes = []

    def add(name, x, y, deg, fn):
        s = Soup()
        fn(s, Frame(x, y, math.radians(deg)))
        nodes.append(Node("lm_" + name, s.primitives()))

    def block(f, u0, u1, v0, v1, h):
        solids.append([ring_of(f.rect(u0, u1, v0, v1)), 0.0, h])

    # St. Severin: Langhaus mit First, hoher Westturm aus Tuff mit dunklen Ecken, Maßwerk-Brüstung und Schieferhelm
    def severin(s, f):
        gable_roof(s, f, 6, 52, 0, 13, 15.0, 9.0, SLATE, TUFF)
        gable_roof(s, f, 52, 62, 0, 9, 13.0, 7.0, SLATE, TUFF)
        square_tower(s, f, 0.5, 0, 11.5, 40.0, TUFF, TUFF_DARK, spire=21.0, sides=8)
        for sv in (-5.2, 5.2):
            f.box(s, KIT, 55, 0, sv * 1.25, (4.4, 24, 4.4), TUFF)
            _cone(s, f, 55, sv * 1.25, 3.1, 24, 33, 4, SLATE, turn=math.pi / 4)
        block(f, -5.3, 6.3, -5.8, 5.8, 40)
    add("severin", -18.0, 171.5, 17.0, severin)

    def luther(s, f):
        square_tower(s, f, 0, 0, 8.4, 30.0, lin((176, 160, 132)), lin((128, 112, 92)), spire=15.0)
        # Langhaus mit steilem Dach und Dachreiter, Querhaus
        gable_roof(s, f, 3.6, 20.6, -1.3, 15.6, 13.35, 8.0, SLATE, lin((176, 160, 132)))
        f.box(s, KIT, 14.0, 20.6, -1.3, (1.2, 2.2, 1.2), SLATE)
        _cone(s, f, 14.0, -1.3, 1.1, 22.8, 28.0, 6, SLATE)
        block(f, -4.2, 4.2, -4.2, 4.2, 30)
    add("lutherkirche", -473.5, -210.0, -123.0, luther)

    def paul(s, f):
        gable_roof(s, f, -48, -6, 0, 13, 15.5, 9.0, SLATE, LIME)
        square_tower(s, f, 0, 0, 10.5, 36.0, LIME, lin((150, 140, 122)), spire=9.0, west=1)
        block(f, -5.3, 5.3, -5.3, 5.3, 36)
    add("st_paul", -560.5, 110.0, 54.0, paul)

    def kartaeuser(s, f):
        gable_roof(s, f, -19, 19, 0, 10.5, 12.6, 9.5, SLATE, LIME)
        f.box(s, KIT, 4, 20.5, 0, (1.5, 3.6, 1.5), SLATE)
        _cone(s, f, 4, 0, 1.4, 24.0, 32.0, 6, SLATE)
    add("kartaeuserkirche", -281.5, 304.5, -16.0, kartaeuser)

    def opening(s, f, r, t, h0, h1, w, trim, pane=DARK):
        """Spitzbogenöffnung mit Gewände an einer runden oder schrägen Wand: Richtung `t`, Abstand `r` von der Mitte."""
        x, y = f.at(math.cos(t) * r, math.sin(t) * r)
        g = Frame(x, y, f.a + t)
        _pointed(s, g, 0, 0, h0 - 0.18, h1 + 0.22, w + 0.44, 1, trim, 0.06)
        _pointed(s, g, 0, 0, h0, h1, w, 1, pane, 0.12)

    def round_tower(color, r, h, roof, crown=True, sides=14, gate=None, levels=(0.35, 0.65)):
        trim = np.clip(color * np.array([1.45, 1.42, 1.36, 1.0], np.float32), 0, 1)

        def fn(s, f):
            _cone(s, f, 0, 0, r * 1.05, 0, h, sides, color, r1=r * 0.97)
            _cone(s, f, 0, 0, r * 1.05 + 0.25, 0, 0.9, sides, trim, r1=r * 1.05 + 0.1)
            for lvl in levels:
                _cone(s, f, 0, 0, r * 1.02 + 0.12, h * lvl - 1.5, h * lvl - 1.2, sides, trim, r1=r * 1.02 + 0.12)
            top = r + 0.35 if crown else r + 0.12
            if crown:
                # Kragsteine unter dem Zinnenkranz
                for k in range(sides * 2):
                    t = math.pi * k / sides
                    x, y = f.at(math.cos(t) * (r + 0.12), math.sin(t) * (r + 0.12))
                    s.box(KIT, (x, h - 1.55, -y), (0.5, 0.7, 0.34), yaw=f.a + t, color=trim)
                _cone(s, f, 0, 0, top, h - 1.2, h, sides, color, r1=top)
                _battlements(s, f, 0, 0, r + 0.3, h, sides, color)
            if roof > 0:
                # Traufe: ein Ring unter dem Kegel, damit kein Himmel durchscheint; oben eine Kugel mit Fahne
                eave = r * 0.92 if crown else r + 0.55
                _cone(s, f, 0, 0, r * 0.8, h - 0.5, h + 0.12, sides, trim, r1=eave)
                _cone(s, f, 0, 0, eave, h + 0.12, h + roof, sides, SLATE)
                f.box(s, KIT, 0, h + roof - 0.3, 0, (0.09, 1.7, 0.09), DARK)
                f.box(s, KIT, 0.4, h + roof + 0.9, 0, (0.7, 0.35, 0.05), lin((176, 142, 60)))
            for i, lvl in enumerate(levels):
                for k in range(6):
                    opening(s, f, r * (1.05 - 0.08 * lvl), k * math.pi / 3 + i * math.pi / 6, h * lvl, h * lvl + 1.9, 0.8, trim)
            if gate is not None:
                opening(s, f, r * 1.05, math.radians(gate), 0.1, 3.6, 2.0, trim, lin((74, 48, 34)))
            solids.append([ring_of(Point(f.x, f.y).buffer(r, 4)), 0.0, h])
        return fn
    add("bottmuehle", 244.0, 102.0, 0, round_tower(BASALT, 5.4, 15.5, 5.5, levels=(0.42, 0.68)))
    add("ulrepforte", -453.0, 262.0, 0, round_tower(BASALT, 4.6, 14.5, 6.0, levels=(0.68,)))
    add("ulrepforte_tor", -466.0, 247.0, 0, round_tower(lin((132, 118, 104)), 3.2, 11.5, 5.0, crown=False, levels=(0.83,)))
    add("sachsenturm", -598.5, 358.0, 0, round_tower(BASALT, 3.4, 10.5, 4.0, gate=-90.0))

    # Ulrepforte: Torbogen und Fenster auf beiden Seiten des Torbaus
    def ulre_wall(s, f):
        trim = lin((150, 138, 122))
        for side in (1, -1):
            for u, h0, h1, w, pane in ((0.0, 0.1, 4.8, 3.2, lin((58, 42, 32))), (-4.2, 3.0, 5.0, 1.0, DARK), (4.2, 3.0, 5.0, 1.0, DARK)):
                _pointed(s, f, u, 0, h0 - 0.1, h1 + 0.3, w + 0.6, 2 * side, trim, ULRE_HALF + 0.06)
                _pointed(s, f, u, 0, h0, h1, w, 2 * side, pane, ULRE_HALF + 0.12)
    add("ulrepforte_mauer", *ULRE_WALL, ulre_wall)

    def bayen(s, f):
        light, trim, pane = lin((186, 176, 158)), lin((142, 130, 114)), lin((40, 44, 50))
        f.box(s, KIT, 0, 0, 0, (11.0, 18.0, 11.0), light)
        f.box(s, KIT, 0, 0, 0, (11.8, 1.2, 11.8), trim)
        for h in (5.0, 10.6, 16.6):
            f.box(s, KIT, 0, h, 0, (11.5, 0.35, 11.5), trim)
        for su in (-1, 1):                                                    # Eckquader
            for sv in (-1, 1):
                for k in range(9):
                    f.box(s, KIT, su * 5.35, 1.4 + k * 1.75, sv * 5.35, (0.9 if k % 2 else 1.3, 0.8, 1.3 if k % 2 else 0.9), trim)
        for side in (-1, 1):                                                  # Kragsteine und Zinnenkranz
            for k in range(8):
                f.box(s, KIT, side * 5.7, 16.9, -4.9 + k * 1.4, (0.7, 0.7, 0.5), trim)
                f.box(s, KIT, -4.9 + k * 1.4, 16.9, side * 5.7, (0.5, 0.7, 0.7), trim)
            f.box(s, KIT, side * 5.9, 17.6, 0, (0.5, 1.1, 12.3), light)
            f.box(s, KIT, 0, 17.6, side * 5.9, (12.3, 1.1, 0.5), light)
            for k in range(6):
                f.box(s, KIT, side * 5.9, 18.7, -5.0 + k * 2.0, (0.5, 0.9, 1.1), light)
                f.box(s, KIT, -5.0 + k * 2.0, 18.7, side * 5.9, (1.1, 0.9, 0.5), light)
        for su in (-1, 1):                                                    # Ecktürmchen
            for sv in (-1, 1):
                _cone(s, f, su * 5.9, sv * 5.9, 0.5, 15.2, 17.4, 6, trim, r1=1.15)
                _cone(s, f, su * 5.9, sv * 5.9, 1.15, 17.4, 20.4, 6, light, r1=1.15)
                _cone(s, f, su * 5.9, sv * 5.9, 1.35, 20.4, 22.8, 6, SLATE)
        _cone(s, f, 0, 0, 4.6, 18.0, 29.0, 8, light, r1=4.6, turn=math.pi / 8)
        for h in (22.0, 27.4):
            _cone(s, f, 0, 0, 4.85, h, h + 0.35, 8, trim, r1=4.85, turn=math.pi / 8)
        _cone(s, f, 0, 0, 5.0, 28.2, 29.2, 8, light, r1=5.0, turn=math.pi / 8)
        _battlements(s, f, 0, 0, 5.0, 29.2, 8, light)
        for k in range(8):
            opening(s, f, 4.6 * math.cos(math.pi / 8), k * math.pi / 4, 23.2, 26.4, 1.1, trim, pane)
        for face in (1, -1, 2, -2):
            for off in (-2.6, 0.0, 2.6):
                for h0, h1, w in ((6.4, 9.2, 1.2), (12.0, 14.8, 1.2)):
                    du, dv = (math.copysign(5.5, face), off) if abs(face) == 1 else (off, math.copysign(5.5, face))
                    _pointed(s, f, du, dv, h0 - 0.18, h1 + 0.25, w + 0.45, face, trim, 0.06)
                    _pointed(s, f, du, dv, h0, h1, w, face, pane, 0.12)
        _pointed(s, f, 5.5, 0, 0.1, 4.2, 3.0, 1, trim, 0.32)
        _pointed(s, f, 5.5, 0, 0.1, 3.8, 2.3, 1, lin((74, 48, 34)), 0.38)
        block(f, -5.5, 5.5, -5.5, 5.5, 18)
    add("bayenturm", 521.0, 205.5, 0, bayen)

    def chimney(s, f):
        _cone(s, f, 0, 0, 2.1, 0, 17.0, 10, BRICK, r1=1.6)
        _cone(s, f, 0, 0, 1.9, 16.2, 17.0, 10, lin((110, 62, 50)), r1=1.9)
        solids.append([ring_of(Point(f.x, f.y).buffer(2.0, 3)), 0.0, 17.0])
    add("schornstein", 170.0, 264.0, 0, chimney)
    return nodes
