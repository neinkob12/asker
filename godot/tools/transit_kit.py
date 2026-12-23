"""Bausteine für Stadtbahn und Bus (`build_transit.py`): Netz mit Leuchtkennung, Seitenwände mit Fenstern und Türöffnungen, Dach und Decke,
gewölbte Front, Türblätter, Sitze, Haltestangen. Auf `car_kit.py` aufgebaut: Alle Normalen sind gerechnet, runde Teile sehen rund aus.

Farbe je Ecke mit vier Werten; Alpha trägt das Leuchten (Shader `transit_body.gdshader`): 0 außen, 0,3 innen (leuchtet nachts mit),
0,5 Lampe, 0,6 Scheinwerfer, 0,7 Rücklicht, 0,8 Türlicht, 0,9 Bremslicht. Weiß außen (`WHITE`, Alpha 0) wird bei Vollwerbung umgefärbt.
Vorn ist −z, rechts +x, y hoch. Maße stehen in `Spec`; was man betreten kann, sammelt `Fit` für `data/transit_layout.json`.
"""
from __future__ import annotations

import math

import numpy as np
from shapely.geometry import Polygon, box as rect

from bike_kit import cbox, disc_face, slab, turned
from car_kit import FLIP, Curve, Mesh, Patch, catmull, facing, rbox, revolve, triangulate, tube, unit
from glb import Material, Primitive, srgb_to_linear

A_OUT, A_IN, A_LAMP, A_HEAD, A_REAR, A_DOOR, A_BRAKE = 0.0, 0.3, 0.5, 0.6, 0.7, 0.8, 0.9


def col(r, g, b, a=A_OUT):
    lin = srgb_to_linear((r, g, b))
    return (float(lin[0]), float(lin[1]), float(lin[2]), a)


RED, RED_D = col(196, 24, 30), col(128, 14, 20)
WHITE, GREY, ROOF = col(236, 236, 232), col(176, 180, 184), col(158, 162, 166)
UNIT, UNIT2 = col(200, 203, 205), col(172, 176, 180)
DARK, BLACK, FRAME = col(42, 44, 48), col(14, 15, 18), col(38, 42, 50)
SEAM = col(120, 122, 124)
BELLOW_L, BELLOW_D = col(196, 194, 186), col(150, 148, 141)
RUBBER, STEEL, ALU, RUST = col(20, 20, 22), col(120, 124, 128), col(168, 172, 176), col(92, 80, 72)
MIRROR, ORANGE = col(150, 165, 175), col(230, 140, 20)
# Innen: der einfache Innenraum für die mittlere Entfernung; die Farben passen zum genauen aus transit_inside.py
I_WALL, I_CEIL = col(218, 217, 210, A_IN), col(232, 232, 228, A_IN)
I_FLOOR, I_FLOOR2 = col(86, 94, 101, A_IN), col(90, 98, 105, A_IN)
I_DARK, I_SHELL = col(48, 50, 56, A_IN), col(150, 154, 160, A_IN)
I_CUSH, I_CUSH2, I_SEAT = col(128, 40, 38, A_IN), col(30, 78, 86, A_IN), col(88, 106, 113, A_IN)
I_LEAF = col(52, 58, 64, A_IN)
I_POLE, I_YEL, I_RED = col(232, 180, 40, A_IN), col(240, 200, 40, A_IN), col(200, 30, 30, A_IN)
LAMP, HEAD = col(255, 246, 226, A_LAMP), col(255, 246, 226, A_HEAD)
REAR, BRAKE, DOORLAMP = col(200, 16, 16, A_REAR), col(220, 20, 16, A_BRAKE), col(255, 150, 30, A_DOOR)
FAR_WIN, FAR_FRONT = col(26, 32, 40, 0.16), col(20, 26, 32, 0.10)

BODY = Material("transit_body", roughness=0.5)
GLASS = Material("glass", color=(0.05, 0.075, 0.095, 0.42), roughness=0.08, metallic=0.1, blend=True)
G = (1.0, 1.0, 1.0, 1.0)


# ------------------------------------------------------------------------------------------------ Netz

class Skin(Mesh):
    """Wie `Mesh`, nur mit vier Farbwerten je Ecke (Alpha = Leuchtkennung) und ein paar Kurzformen.

    `Skin(True)` trennt innen und außen: Alles mit Innenkennung und alles, was gezeichnet wird, solange `indoor` gilt, landet in `room` (Knoten
    „Mitte“, die einfache Innenausstattung für mittlere Entfernung). `log` merkt sich, was wo steht; daraus baut `transit_inside.py` den genauen
    Innenraum für die Nähe. So stehen beide immer an derselben Stelle."""

    def __init__(self, room=False):
        super().__init__()
        self.room = Skin() if room else None
        self.indoor = False
        self.log = []

    def note(self, what, *data):
        self.log.append((what, *data))

    def raw(self, material, pos, nrm, color, mirror=False):
        if self.room is not None and material is BODY:
            a = float(np.asarray(color, np.float64).reshape(-1, 4)[0, 3])
            if self.indoor or abs(a - A_IN) < 0.02 or abs(a - A_LAMP) < 0.02:
                self.room.raw(material, pos, nrm, color, mirror)
                return
        pos = np.asarray(pos, np.float64).reshape(-1, 3, 3)
        if len(pos) == 0:
            return
        nrm = np.asarray(nrm, np.float64).reshape(-1, 3, 3)
        c = np.broadcast_to(np.asarray(color, np.float64), (len(pos), 3, 4))
        s = self._slot(material)
        s["pos"].append(pos)
        s["nrm"].append(nrm)
        s["col"].append(c)
        if mirror:
            s["pos"].append((pos * FLIP)[:, ::-1])
            s["nrm"].append((nrm * FLIP)[:, ::-1])
            s["col"].append(c)

    def primitives(self):
        out = []
        for s in self.mats.values():
            pos = np.concatenate(s["pos"]).reshape(-1, 3)
            nrm = np.concatenate(s["nrm"]).reshape(-1, 3)
            c = np.concatenate(s["col"]).reshape(-1, 4)
            nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
            key = np.hstack([np.round(pos * 20000), np.round(nrm * 60), np.round(c * 400)]).astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            rank = np.argsort(np.argsort(first))
            order = np.sort(first)
            idx = rank[inv.reshape(-1)].reshape(-1, 3)
            good = (idx[:, 0] != idx[:, 1]) & (idx[:, 1] != idx[:, 2]) & (idx[:, 0] != idx[:, 2])
            out.append(Primitive(s["m"], pos[order], idx[good].reshape(-1), nrm[order], c[order]))
        return out

    def add(self, tris, color, angle=42.0, mirror=False):
        self.tris(BODY, tris, color, angle, mirror)

    def face(self, pts, want, color, back=None, mat=BODY):
        """Viereck (oder Dreieck) mit Blick nach `want`; `back` = Farbe der Rückseite, wenn man sie sieht."""
        p = [np.asarray(v, np.float64) for v in pts]
        t = [[p[0], p[1], p[2]]] + ([[p[0], p[2], p[3]]] if len(p) == 4 else [])
        t = facing(t, want)
        self.tris(mat, t, color, 0)
        if back is not None:
            self.tris(mat, [q[::-1] for q in t], back, 0)

    def box(self, x0, x1, y0, y1, z0, z1, color, skip=()):
        """Schlichter Quader; `skip` lässt verdeckte Seiten weg ('+y', '-x' …)."""
        lo, hi = np.minimum((x0, y0, z0), (x1, y1, z1)), np.maximum((x0, y0, z0), (x1, y1, z1))
        out = []
        for ax, name in enumerate("xyz"):
            o1, o2 = (ax + 1) % 3, (ax + 2) % 3
            for sg, tag in ((-1, "-"), (1, "+")):
                if tag + name in skip:
                    continue
                q = []
                for a, b in ((lo[o1], lo[o2]), (hi[o1], lo[o2]), (hi[o1], hi[o2]), (lo[o1], hi[o2])):
                    v = np.zeros(3)
                    v[ax], v[o1], v[o2] = (hi if sg > 0 else lo)[ax], a, b
                    q.append(v)
                n = np.zeros(3)
                n[ax] = sg
                out += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], n)
        self.tris(BODY, out, color, 0)

    def soft(self, x0, x1, y0, y1, z0, z1, color, bevel=0.012, axis=None, mirror=False):
        """Quader mit gebrochenen Kanten: ganz (`axis=None`, 44 Dreiecke) oder nur längs einer Achse (28)."""
        c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        s = (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))
        self.add(rbox(c, s, bevel) if axis is None else cbox(c, s, bevel, axis=axis), color, 50, mirror)

    def tube(self, path, r, color, sides=6, caps=True, n=0, mirror=False):
        self.add(tube(catmull(path, n) if n else path, r, sides, caps), color, 75, mirror)

    def panel(self, poly, at, normal, color, mat=BODY, both=None):
        """Ebenes Vieleck: `at(u, v)` legt es in den Raum. Alle Ecken bekommen dieselbe Normale."""
        for p in ([poly] if isinstance(poly, Polygon) else [g for g in getattr(poly, "geoms", []) if isinstance(g, Polygon)]):
            if p.area < 1e-7:
                continue
            v, idx = triangulate(p)
            t = facing([[np.asarray(at(*v[k]), np.float64) for k in tri] for tri in idx], normal)
            n = np.broadcast_to(np.asarray(normal, np.float64), (len(t), 3, 3))
            self.raw(mat, t, n, color)
            if both is not None:
                self.raw(mat, [q[::-1] for q in t], -n, both)

    def strip(self, rows, color, mat=BODY):
        """Band aus Reihen [(Punkt, Normale), …] gleicher Länge."""
        P, N = [], []
        for r0, r1 in zip(rows, rows[1:]):
            for (a, na), (b, nb), (c, nc), (d, nd) in zip(r0, r0[1:], r1[1:], r1):
                for t, n in (((a, b, c), (na, nb, nc)), ((a, c, d), (na, nc, nd))):
                    t = [np.asarray(q, np.float64) for q in t]
                    f = np.cross(t[1] - t[0], t[2] - t[0])
                    if np.linalg.norm(f) < 1e-10:
                        continue
                    if float(f @ (np.asarray(n[0]) + n[1] + n[2])) < 0:
                        t, n = t[::-1], n[::-1]
                    P.append(t)
                    N.append([np.asarray(q, np.float64) for q in n])
        self.raw(mat, P, N, color)

    def take_back(self, other, color, mat=BODY):
        """Die Rückseite eines anderen Netzes übernehmen (Innenhaut, zweite Seite einer Scheibe)."""
        for s in other.mats.values():
            for p, n in zip(s["pos"], s["nrm"]):
                self.raw(mat, p[:, ::-1], -n[:, ::-1], color)


def ring_rect(z0, z1, y0, y1, r, seg=2):
    """Rechteck mit runden Ecken als Punktliste (z, y); gleiche `seg` geben gleich viele Punkte (für Rahmen aus zwei Ringen)."""
    out = []
    for cz, cy, a0 in ((z1 - r, y1 - r, 0.0), (z0 + r, y1 - r, 0.5), (z0 + r, y0 + r, 1.0), (z1 - r, y0 + r, 1.5)):
        for k in range(seg + 1):
            a = math.pi * (a0 + 0.5 * k / seg)
            out.append((cz + r * math.cos(a), cy + r * math.sin(a)))
    return out


def ring_band(m, r0, x0, r1, x1, color, angle=60.0, want=None):
    """Band zwischen zwei Ringen in (z, y) bei x0 und x1; zeigt nach außen (von der Ringmitte aus gesehen zur Mitte hin, wenn `want` < 0)."""
    n = len(r0)
    c = np.mean(np.asarray(r0), axis=0)
    t = []
    for k in range(n):
        j = (k + 1) % n
        q = [np.array([x0, r0[k][1], r0[k][0]]), np.array([x0, r0[j][1], r0[j][0]]), np.array([x1, r1[j][1], r1[j][0]]), np.array([x1, r1[k][1], r1[k][0]])]
        mid = sum(q) / 4
        w = want if want is not None else (0, c[1] - mid[1], c[0] - mid[2])
        t += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], w)
    m.add(t, color, angle)


# ------------------------------------------------------------------------------------------------ Maße und Begehbarkeit

class Spec:
    """Querschnitt eines Fahrzeugs."""

    def __init__(self, **k):
        self.__dict__.update(k)

    def arc(self, t):
        """Dachrundung: t 0 (senkrechte Wand) .. 1 (flaches Dach) → x, y, nx, ny."""
        a = t * math.pi / 2
        rx, ry = self.hw - self.roof_x, self.roof - self.shoulder
        n = unit((math.cos(a) / rx, math.sin(a) / ry))
        return self.roof_x + rx * math.cos(a), self.shoulder + ry * math.sin(a), n[0], n[1]


class Fit:
    """Sammelt Sitze, Stehplätze und Hindernisse eines Teils in Teil-Koordinaten."""

    def __init__(self):
        self.seats, self.stands, self.solids, self.doors = [], [], [], []


# ------------------------------------------------------------------------------------------------ Seitenwand

def side_wall(m, sp, side, z0, z1, wins=(), low=WHITE, band=WHITE, skirt=WHITE, arch=None, far=False, posts=()):
    """Seitenwand von z0 bis z1: Schürze mit Rundung, Brüstung, Fensterband, Voute; außen und innen. `wins` = Fenster [(z0, z1), …],
    `arch` = Radausschnitt (zMitte, halbe Breite, Höhe)."""
    x, xi = side * sp.hw, side * sp.inner
    out, inn = (side, 0, 0), (-side, 0, 0)

    def ex(lift=0.0):
        return lambda z, y: (x + side * lift, y, z)

    def ix(lift=0.0):
        return lambda z, y: (xi - side * lift, y, z)

    holes = []
    for a, b in wins:
        holes.append(ring_rect(a, b, sp.belt + sp.win_lo, sp.wtop - sp.win_hi, sp.win_r, sp.win_seg) if not far else
                     [(a, sp.belt), (b, sp.belt), (b, sp.wtop), (a, sp.wtop)])
    cut = None
    if arch is not None:
        zc, half, top = arch
        n = 6 if far else 10
        pts = [(zc - half * math.cos(math.pi * k / n), sp.skirt + (top - sp.skirt) * math.sin(math.pi * k / n) ** 0.72) for k in range(n + 1)]
        cut = Polygon(pts)
    # Außenhaut: eine Fläche je Farbe
    fields = [(sp.floor, sp.belt, low), (sp.belt, sp.wtop, band), (sp.wtop, sp.shoulder, WHITE)]
    if low == band:
        fields = [(sp.floor, sp.shoulder, low)]
    for y0, y1, c in fields:
        p = rect(z0, y0, z1, y1)
        if cut is not None:
            p = p.difference(cut)
        for h in holes:
            p = p.difference(Polygon(h))
        m.panel(p, ex(), out, c)
    spans = [(z0, z1)] if cut is None else [(z0, arch[0] - arch[1]), (arch[0] + arch[1], z1)]
    drop = sp.floor - sp.skirt
    sec = [(0.0, sp.floor, 0.0), (0.012, sp.floor - drop * 0.55, 0.35), (sp.tuck, sp.skirt, 0.62)]
    for a, b in spans:
        if b - a > 0.01:
            m.strip([[((side * (sp.hw - dx), y, z), unit((side, -s, 0))) for z in (a, b)] for dx, y, s in (sec[::2] if far else sec)], skirt)
            if sp.apron:
                m.face([(side * (sp.hw - 0.06), 0.10, a), (side * (sp.hw - 0.06), 0.10, b), (side * (sp.hw - 0.06), 0.22, b), (side * (sp.hw - 0.06), 0.22, a)], out, BLACK)
    if far:
        for h in holes:
            m.panel(Polygon(h), ex(), out, FAR_WIN)
        for zp in posts:
            m.panel(rect(zp - 0.05, sp.belt, zp + 0.05, sp.wtop), ex(0.004), out, BLACK)
    if cut is not None:
        _arch(m, sp, side, pts, arch, low, far)
    if far:
        return
    m.note("wall", side, z0, z1, list(wins), arch)
    for h, (a, b) in zip(holes, wins):
        window(m, sp, side, a, b)
    # Innenhaut
    p = rect(z0, sp.floor, z1, sp.wall_top)
    for h in holes:
        p = p.difference(Polygon(h))
    m.panel(p, ix(), inn, I_WALL)
    # Sockel mit Hohlkehle, damit Wand und Boden nicht hart aufeinanderstoßen
    m.strip([[((xi - side * 0.005, sp.floor + 0.13, z), (-side, 0, 0)) for z in (z0, z1)],
             [((xi - side * 0.005, sp.floor + 0.045, z), unit((-side, 0.25, 0))) for z in (z0, z1)],
             [((xi - side * 0.04, sp.floor + 0.006, z), (0, 1, 0)) for z in (z0, z1)]], I_DARK)


def _arch(m, sp, side, pts, arch, low, far):
    """Radkasten: Lippe außen, schwarze Laibung, Rückwand."""
    zc = arch[0]
    x, xd = side * (sp.hw + (0.0 if far else 0.012)), side * (sp.hw - 0.42)
    lip = [(zc + (z - zc) * 1.05, sp.skirt + (y - sp.skirt) * 1.05) for z, y in pts]
    t = []
    for (za, ya), (zb, yb) in zip(pts, pts[1:]):
        want = (0, sp.skirt - (ya + yb) / 2 - 0.01, zc - (za + zb) / 2)
        t += facing([[(x, ya, za), (x, yb, zb), (xd, yb, zb)], [(x, ya, za), (xd, yb, zb), (xd, ya, za)]], want)
    m.add(t, BLACK, 60)
    m.panel(Polygon(pts), lambda z, y: (xd, y, z), (side, 0, 0), BLACK)
    if not far:
        xo, x = x, side * sp.hw
        n = (side, 0, 0)
        m.strip([[((xo, y, z), n) for z, y in pts], [((x, y, z), unit((side, (y - sp.skirt) * 0.9, (z - zc) * 0.9))) for z, y in lip]], RUBBER)


def window(m, sp, side, a, b):
    """Ein Seitenfenster: Gummi mit runder Kante, Scheibe, Laibung, Kippflügel mit Leiste und Griff."""
    x, xi, xg = side * sp.hw, side * sp.inner, side * (sp.hw - 0.014)
    y0, y1, r = sp.belt + sp.win_lo, sp.wtop - sp.win_hi, sp.win_r

    def ring(f):
        return ring_rect(a + f, b - f, y0 + f, y1 - f, max(r - f, 0.012), sp.win_seg)

    out = (side, 0, 0)
    ring_band(m, ring(0.0), x + side * 0.005, ring(0.036), xg, RUBBER, 80, out)
    ring_band(m, ring(0.030), xg - side * 0.004, ring(0.0), xi, I_DARK, 60)
    m.panel(Polygon(ring(0.034)), lambda z, y: (xg, y, z), out, G, GLASS, G)
    if b - a > 0.9:
        m.box(side * (sp.hw - 0.034), side * (sp.hw - 0.006), y1 - 0.31, y1 - 0.28, a + 0.034, b - 0.034, RUBBER, ("-z", "+z", "-y", "+y"))


def bead(m, side, x, h, y0, y1, z0, z1, color):
    """Leiste auf einer Wand mit weichen Längskanten: steht `h` über `x` hinaus, Rückseite offen (14 Dreiecke). Innen: `side` und `x` umdrehen."""
    b = min(h, (y1 - y0) * 0.3)
    prof = [(x, y0), (x + h - b * 0.4, y0), (x + h, y0 + b), (x + h, y1 - b), (x + h - b * 0.4, y1), (x, y1)]
    t = []
    for (a, ya), (c, yb) in zip(prof, prof[1:]):
        q = [np.array([side * a, ya, z0]), np.array([side * a, ya, z1]), np.array([side * c, yb, z1]), np.array([side * c, yb, z0])]
        t += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], (side * (yb - ya), a - c, 0))
    m.add(t, color, 70)
    m.panel(Polygon(prof), lambda u, v: (side * u, v, z0), (0, 0, -1), color)
    m.panel(Polygon(prof), lambda u, v: (side * u, v, z1), (0, 0, 1), color)


def door_frame(m, sp, side, z0, z1, skirt, far=False):
    """Türöffnung: Laibung rundum, gelbe Trittkante, Sturz mit Laufschiene und Türlicht. Die Blätter zeichnet `leaf`."""
    x, xi = side * sp.hw, side * sp.inner
    out, inn = (side, 0, 0), (-side, 0, 0)
    zc = (z0 + z1) / 2
    xs = side * (sp.hw - 0.05)
    m.note("door", side, z0, z1)
    if far:
        m.panel(rect(z0, sp.skirt, z1, sp.shoulder), lambda z, y: (x, y, z), out, WHITE)
        for a, b in ((z0 + 0.03, zc - 0.03), (zc + 0.03, z1 - 0.03)):
            m.panel(rect(a, sp.floor, b, sp.door_top), lambda z, y: (x + side * 0.004, y, z), out, FAR_WIN)
        return
    m.face([(xs, sp.skirt, z0), (xs, sp.skirt, z1), (x, sp.floor - 0.05, z1), (x, sp.floor - 0.05, z0)], out, skirt)
    m.box(side * (sp.inner - 0.05), side * (sp.hw + 0.012), sp.floor - 0.05, sp.floor + 0.004, z0, z1, I_YEL, ("-y",))
    for k in (0.045, 0.10):                                    # Rillen der Trittkante
        m.box(side * (sp.hw - k), side * (sp.hw - k - 0.018), sp.floor + 0.002, sp.floor + 0.0055, z0 + 0.03, z1 - 0.03, I_DARK, ("-y", "-z", "+z", "-x", "+x"))
    for z, d in ((z0, 1), (z1, -1)):
        m.face([(x, sp.floor, z), (xi, sp.floor, z), (xi, sp.door_top, z), (x, sp.door_top, z)], (0, 0, d), RUBBER)
    m.face([(x, sp.door_top, z0), (xi, sp.door_top, z0), (xi, sp.door_top, z1), (x, sp.door_top, z1)], (0, -1, 0), RUBBER)
    m.panel(rect(z0, sp.door_top, z1, sp.shoulder), lambda z, y: (x, y, z), out, WHITE)
    m.panel(rect(z0, sp.door_top, z1, sp.wall_top), lambda z, y: (xi, y, z), inn, I_WALL)
    # Dichtung um die Öffnung: flaches Profil auf der Außenhaut
    e, w = 0.007, 0.030
    path = [(z0, sp.floor), (z0, sp.door_top), (z1, sp.door_top), (z1, sp.floor)]
    wide = [(z0 - w, sp.floor), (z0 - w, sp.door_top + w), (z1 + w, sp.door_top + w), (z1 + w, sp.floor)]
    for (p0, p1), (q0, q1) in zip(zip(path, path[1:]), zip(wide, wide[1:])):
        m.face([(x + side * e, p0[1], p0[0]), (x + side * e, p1[1], p1[0]), (x + side * e, q1[1], q1[0]), (x + side * e, q0[1], q0[0])], out, RUBBER)
        s = (0, q0[1] - p0[1] if p0[1] == p1[1] else 0, q0[0] - p0[0] if p0[0] == p1[0] else 0)
        m.face([(x + side * e, q0[1], q0[0]), (x + side * e, q1[1], q1[0]), (x, q1[1] + s[1] * 0.2, q1[0] + s[2] * 0.2), (x, q0[1] + s[1] * 0.2, q0[0] + s[2] * 0.2)], s, RUBBER)
    # Laufschiene, Warnleuchten außen und innen, Türantrieb innen
    bead(m, side, sp.hw, 0.035, sp.door_top + 0.035, sp.door_top + 0.09, z0 - 0.5, z1 + 0.5, DARK)
    bead(m, side, sp.hw, 0.018, sp.door_top + 0.110, sp.door_top + 0.230, zc - 0.19, zc + 0.19, DARK)
    bead(m, side, sp.hw + 0.016, 0.024, sp.door_top + 0.135, sp.door_top + 0.205, zc - 0.16, zc + 0.16, DOORLAMP)
    bead(m, -side, -sp.inner, 0.09, sp.door_top + 0.02, sp.door_top + 0.17, z0 + 0.05, z1 - 0.05, I_SHELL)
    m.indoor = True
    bead(m, -side, -sp.inner + 0.085, 0.03, sp.door_top + 0.065, sp.door_top + 0.125, zc - 0.14, zc + 0.14, DOORLAMP)
    m.indoor = False


# ------------------------------------------------------------------------------------------------ Dach, Decke, Boden

def shell(m, sp, z0, z1, far=False, z_in=None, gaps=()):
    """Dach, Decke, Boden und Unterseite von z0 bis z1; `gaps` = Bereiche in z, in denen Dachgeräte die Sicken verdecken."""
    n = 2 if far else 4
    for side in (-1, 1):
        rows = []
        for k in range(n + 1):
            x, y, nx, ny = sp.arc(k / n)
            rows.append([((side * x, y, z), (side * nx, ny, 0)) for z in (z0, z1)])
        cut = 1 if far else 2
        m.strip(rows[:cut + 1], WHITE)
        m.strip(rows[cut:], ROOF)
        if far:
            continue
        # Regenrinne über den Fenstern
        x = side * sp.hw
        m.strip([[((x, sp.shoulder - 0.012, z), (side * 0.5, -0.85, 0)) for z in (z0, z1)], [((x + side * 0.014, sp.shoulder - 0.004, z), (side, 0, 0)) for z in (z0, z1)],
                 [((x - side * 0.001, sp.shoulder + 0.012, z), (side * 0.5, 0.85, 0)) for z in (z0, z1)]], SEAM)
        # Voute innen, Leuchtband mit Fassung
        rows = []
        for k in range(4):
            a = math.pi / 2 * k / 3
            rows.append([((side * (sp.inner - 0.32 * (1 - math.cos(a))), sp.wall_top - 0.07 - (sp.wall_top - 0.07 - sp.ceil - 0.02) * math.sin(a), z),
                          unit((-side * math.cos(a), -math.sin(a) - 0.05, 0))) for z in (z0, z1)])
        m.strip(rows, I_CEIL)
        yl = sp.ceil + 0.002
        for x0, x1, c, y in ((0.40, 0.56, LAMP, yl), (0.375, 0.40, I_SHELL, yl - 0.006), (0.56, 0.585, I_SHELL, yl - 0.006)):
            m.panel(rect(min(side * x0, side * x1), z0 + 0.1, max(side * x0, side * x1), z1 - 0.1), lambda u, v, y=y: (u, y, v), (0, -1, 0), c)
        # Sicken auf dem Dach
        for xs in (0.30, 0.95):
            for za, zb in gaps or [(z0, z1)]:
                m.strip([[((side * (xs + dx), sp.roof + dy, z), nn) for z in (za, zb)] for dx, dy, nn in
                         ((-0.03, 0.0, (-0.6 * side, 0.8, 0)), (0.0, 0.014, (0, 1, 0)), (0.03, 0.0, (0.6 * side, 0.8, 0)))], ROOF)
    m.panel(rect(-sp.roof_x, z0, sp.roof_x, z1), lambda u, v: (u, sp.roof, v), (0, 1, 0), ROOF)
    b = sp.hw - 0.05
    m.panel(rect(-b, z0, b, z1), lambda u, v: (u, sp.skirt, v), (0, -1, 0), BLACK)
    if far:
        return
    m.note("shell", z0, z1)
    c = sp.inner - 0.31
    m.panel(rect(-c, z0, c, z1), lambda u, v: (u, sp.ceil + 0.02, v), (0, -1, 0), I_CEIL)
    m.panel(rect(-sp.inner, z0, sp.inner, z1), lambda u, v: (u, sp.floor, v), (0, 1, 0), I_FLOOR)
    m.panel(rect(-0.42, z0, 0.42, z1), lambda u, v: (u, sp.floor + 0.004, v), (0, 1, 0), I_FLOOR2)
    z = z0 + 0.7
    while z < z1 - 0.7:                                       # Lüftungsgitter in der Deckenmitte
        for k in range(3):
            m.panel(rect(-0.16, z + k * 0.07, 0.16, z + k * 0.07 + 0.035), lambda u, v: (u, sp.ceil + 0.016, v), (0, -1, 0), I_DARK)
        z += 1.7


# ------------------------------------------------------------------------------------------------ gewölbte Front (und Heck)

class Front:
    """Gewölbte Stirnseite als Funktion (a, b): a läuft im Grundriss `plan` [(x-Anteil, Tiefe)] von der Mitte zur Seite, b steigt vom Boden
    bis zum Dach. `back` = [(y, Rücksetzung)]. Passt am Ende genau an Wand und Dachrundung. `way` −1 vorn, +1 hinten."""

    def __init__(self, m, sp, plan, back, tip, way, us, vs):
        self.sp, self.tip, self.way = sp, tip, way
        self.n = len(plan) - 1
        self.depth = plan[-1][1]
        k = list(range(len(plan)))
        self.px, self.pd = Curve(k, [p[0] for p in plan]), Curve(k, [p[1] for p in plan])
        self.end = self.depth - plan[-2][1]
        self.low = back[0][0]
        self.top = sp.shoulder + 0.5
        bs = [self.b_of(y) for y, _ in back]
        self.back = Curve(bs, [v for _, v in back])
        low = [(self.low, sp.hw - 0.07)] if self.low < sp.skirt - 0.01 else []
        w = [*low, (sp.skirt, sp.hw - sp.tuck), (sp.floor, sp.hw), (sp.floor + 0.3, sp.hw)]
        self.wid = Curve([p[0] for p in w], [p[1] for p in w])
        self.patch = Patch(m, self.at, us, vs, lambda p: np.array([p[0] * 0.4, (p[1] - 1.2) * 0.6, way * 1.5]))
        self.mesh = m

    def b_of(self, y):
        s = self.sp
        return y if y <= s.shoulder else s.shoulder + 0.5 * math.asin(min(1.0, (y - s.shoulder) / (s.roof - s.shoulder))) * 2 / math.pi

    def at(self, a, b):
        sg = -1.0 if a < 0 else 1.0
        a = abs(a)
        over = max(a - self.n, 0.0)
        a = min(a, self.n)
        s = self.sp
        if b > s.shoulder:
            t = (b - s.shoulder) / 0.5 * math.pi / 2
            y, w = s.shoulder + (s.roof - s.shoulder) * math.sin(t), s.roof_x + (s.hw - s.roof_x) * math.cos(t)
        else:
            y, w = b, float(self.wid(max(b, self.low)))
        d = float(self.pd(a))
        d = d + float(self.back(min(max(b, self.low), self.top))) * (1 - d / self.depth) + over * self.end
        return np.array([sg * float(self.px(a)) * w, y, self.tip - self.way * d])

    def domain(self):
        return rect(0, self.low, self.n, self.top)

    def inside(self, region, us, vs, depth=0.035):
        """Innenverkleidung hinter `region`, mit gröberem Gitter."""
        t = Skin()
        p = Patch(t, self.at, us, vs, self.patch.out)
        p.fill(BODY, region, I_DARK, -depth)
        self.mesh.take_back(t, I_DARK)
        self.mesh.note("skin", t)

    def glass(self, region, off=-0.010):
        t = Skin()
        p = Patch(t, self.at, self.patch.us, self.patch.vs, self.patch.out)
        p.fill(GLASS, region, G, off)
        self.mesh.extend(t)
        self.mesh.take_back(t, G, GLASS)

    def roof(self, color):
        """Dachfläche von der Oberkante der Rundung bis zum geraden Kasten."""
        us = self.patch.us
        ze = self.tip - self.way * self.depth
        for u0, u1 in zip(us, us[1:]):
            p, q = self.at(u0, self.top), self.at(u1, self.top)
            for sg in (1, -1):
                f = np.array([sg, 1, 1])
                if abs(p[2] - ze) + abs(q[2] - ze) > 1e-4:
                    self.mesh.face([p * f, q * f, (sg * q[0], q[1], ze), (sg * p[0], p[1], ze)], (0, 1, 0), color)

    def lamp(self, a, b, r, color, rim=DARK, seg=10, lift=0.004):
        """Runde Leuchte mit Fassung und gewölbtem Glas, beidseitig."""
        n = self.patch.normal(a, b)
        p = self.at(a, b) + n * lift
        self.mesh.add(turned([(-0.006, r * 1.32), (0.010, r)], p, n, seg), rim, 50, True)
        self.mesh.add(disc_face(p + n * 0.008, r, n, seg), color, 60, True)

    def on(self, a, b, off):
        return self.patch.lift(a, b, off)


# ------------------------------------------------------------------------------------------------ Türblätter

def leaf(m, sp, x, side, z0, z1, rubber_at):
    """Ein Türblatt: schmaler dunkler Rahmen, hohe Scheibe mit runden Ecken in Gummi, Gummikante an der Schließkante (`rubber_at` = z),
    heller Warnstreifen, Griffstange innen, Taster außen."""
    y0, y1 = sp.floor + 0.025, sp.door_top - 0.02
    t, fr = 0.045, 0.065
    xo, xi, xg = x, x - side * t, x - side * t / 2
    ys = sp.floor + 0.24
    out, inn = (side, 0, 0), (-side, 0, 0)
    hole = ring_rect(z0 + fr, z1 - fr, ys, y1 - fr, 0.05, 2)
    body = rect(z0, y0, z1, y1).difference(Polygon(hole))
    m.panel(body, lambda z, y: (xo, y, z), out, FRAME)
    m.panel(body, lambda z, y: (xi, y, z), inn, I_LEAF)
    m.face([(xi - side * 0.0015, ys - 0.075, z0 + fr), (xi - side * 0.0015, ys - 0.075, z1 - fr), (xi - side * 0.0015, ys - 0.069, z1 - fr), (xi - side * 0.0015, ys - 0.069, z0 + fr)],
           inn, I_DARK)                                        # Fuge über dem Trittblech
    m.box(xo, xi, y0, y1, z0, z1, FRAME, ("-x", "+x"))
    seal = ring_rect(z0 + fr + 0.018, z1 - fr - 0.018, ys + 0.018, y1 - fr - 0.018, 0.034, 2)
    ring_band(m, hole, xo + side * 0.002, seal, xg, RUBBER, 60, out)
    ring_band(m, hole, xi, seal, xg, RUBBER, 60, inn)
    m.panel(Polygon(seal), lambda z, y: (xg, y, z), out, G, GLASS, G)
    d = 0.028 if rubber_at > (z0 + z1) / 2 else -0.028
    m.box(xo + side * 0.006, xi - side * 0.006, y0, y1, rubber_at - d, rubber_at + math.copysign(0.002, d), RUBBER, ("-y", "-z" if d > 0 else "+z"))
    zc = (z0 + z1) / 2
    ya = sp.floor + 1.18
    m.panel(rect(z0 + fr + 0.05, ya, z1 - fr - 0.05, ya + 0.10), lambda z, y: (xg + side * 0.004, y, z), out, WHITE)
    m.panel(rect(z0 + fr + 0.05, ya, z1 - fr - 0.05, ya + 0.10), lambda z, y: (xg - side * 0.004, y, z), inn, WHITE)
    zt = rubber_at - d * 1.9
    m.add(turned([(0.0, 0.050), (0.012, 0.040), (0.012, 0.0)], (xo, sp.floor + 0.97, zt), (side, 0, 0), 6), col(40, 150, 70), 30)
    xh = xi - side * 0.05
    m.tube([(xg, sp.floor + 0.78, zc), (xh, sp.floor + 0.82, zc), (xh, sp.floor + 1.33, zc), (xg, sp.floor + 1.37, zc)], [0.014, 0.017, 0.017, 0.014], I_POLE, 7, False)
    for y in (sp.floor + 0.78, sp.floor + 1.37):               # Teller, mit denen die Stange an der Scheibe sitzt
        m.add(turned([(0.0, 0.0), (0.0, 0.036), (0.012, 0.034), (0.020, 0.018)], (xg - side * 0.002, y, zc), (-side, 0, 0), 9), I_SEAT, 40)
    m.box(xi + side * 0.002, xi - side * 0.012, sp.floor + 0.91, sp.floor + 1.03, zt - 0.034, zt + 0.034, I_YEL, ("+x",) if side > 0 else ("-x",))
    m.add(turned([(0.0, 0.026), (0.006, 0.024), (0.006, 0.0)], (xi - side * 0.012, sp.floor + 0.97, zt), (-side, 0, 0), 9), I_DARK, 30)


def shut_doors(sp, side, zs):
    m = Skin()
    for zc in zs:
        w = sp.door_w / 2
        leaf(m, sp, side * (sp.hw - 0.005), side, zc - w + 0.005, zc - 0.002, zc - 0.002)
        leaf(m, sp, side * (sp.hw - 0.005), side, zc + 0.002, zc + w - 0.005, zc + 0.002)
    return m


def single_leaf(sp):
    """Das Blatt vor (−z) der Türmitte an der rechten Seite; Ursprung: Türmitte, Außenhaut. Das andere entsteht durch Spiegeln."""
    m = Skin()
    leaf(m, sp, 0.0, 1, -sp.door_w / 2 + 0.005, -0.002, -0.002)
    return m


# ------------------------------------------------------------------------------------------------ Innenausbau

SEAT = [(-0.21, 0.365), (0.17, 0.365), (0.245, 0.40), (0.268, 0.50), (0.262, 1.10), (0.226, 1.105), (0.212, 0.47), (-0.21, 0.41)]


def pad(m, x0, x1, pts, color):
    """Polster aus einem Seitenriss (z, y) ohne die verdeckte Seite: der Zug läuft offen von Kante zu Kante, die Flanken sind geschlossen."""
    c = np.mean(np.asarray(pts), axis=0)
    t = []
    for a, b in zip(pts, pts[1:]):
        q = [np.array([x0, a[1], a[0]]), np.array([x1, a[1], a[0]]), np.array([x1, b[1], b[0]]), np.array([x0, b[1], b[0]])]
        t += facing([[q[0], q[1], q[2]], [q[0], q[2], q[3]]], (0, (a[1] + b[1]) / 2 - c[1], (a[0] + b[0]) / 2 - c[0]))
    m.add(t, color, 60)
    t = []
    for x, d in ((x0, -1), (x1, 1)):
        for k in range(1, len(pts) - 1):
            t += facing([[np.array([x, p[1], p[0]]) for p in (pts[0], pts[k], pts[k + 1])]], (d * (1 if x1 > x0 else -1), 0, 0))
    m.add(t, color, 0)


def seat(m, fit, sp, x, z, facing_=1, tint=I_CUSH, base=0.0):
    """Ein Sitz: Schale in einem Stück, zwei Polster, Kragarm. `facing_` +1 schaut nach vorn (−z); (x, z) ist die Mitte der Sitzfläche."""
    f = sp.floor + base
    w = 0.43
    m.note("seat", x, z, facing_, tint is I_CUSH, base)
    m.add(slab([(z + facing_ * a, f + b) for a, b in SEAT], x - w / 2, x + w / 2, 0.0), I_SEAT, 50)
    x0, x1 = x - w / 2 + 0.03, x + w / 2 - 0.03
    pad(m, x0, x1, [(z + facing_ * a, f + b) for a, b in ((-0.205, 0.41), (-0.20, 0.445), (-0.175, 0.46), (0.18, 0.46))], tint)
    pad(m, x0, x1, [(z + facing_ * a, f + b) for a, b in ((0.212, 0.50), (0.182, 0.52), (0.18, 1.00), (0.215, 1.045))], tint)
    m.box(x - 0.05, x + 0.05, f, f + 0.367, z - 0.12, z + 0.12, I_DARK, ("+y", "-y"))
    fit.seats.append((x, z, facing_, base))


def row(m, fit, sp, side, z, facing_=1, tint=I_CUSH, n=2, base=0.0):
    """Reihe an der Wand mit Haltegriff am Gang; Hindernis bis zum Gang."""
    x_wall = side * (sp.inner - 0.02)
    for k in range(n):
        seat(m, fit, sp, x_wall - side * (0.225 + 0.44 * k), z, facing_, tint, base)
    x_edge = x_wall - side * 0.44 * n
    m.note("row", side, x_wall, x_edge, z, facing_, base)
    zb = z + facing_ * 0.24
    y = sp.floor + base
    m.tube([(x_edge + side * 0.035, y + 1.06, zb), (x_edge + side * 0.035, y + 1.145, zb), (x_edge + side * 0.20, y + 1.145, zb), (x_edge + side * 0.20, y + 1.06, zb)],
           [0.016, 0.021, 0.021, 0.016], I_POLE, 4, False)
    fit.solids.append((min(x_wall, x_edge), max(x_wall, x_edge), z - 0.24, z + 0.27) if facing_ > 0 else
                      (min(x_wall, x_edge), max(x_wall, x_edge), z - 0.27, z + 0.24))


def pole(m, sp, x, z, button=False):
    """Haltestange mit Rosette am Boden, auf Wunsch mit Haltewunschtaste (rot in Gelb, vorn und hinten)."""
    y0 = sp.floor
    m.note("pole", x, z, button)
    m.tube([(x, y0, z), (x, sp.ceil + 0.02, z)], 0.02, I_POLE, 6, False)
    m.add(turned([(0.0, 0.045), (0.028, 0.021)], (x, y0 + 0.002, z), (0, 1, 0), 6), I_SHELL, 40)
    if button:
        y = sp.floor + 1.28
        m.box(x - 0.032, x + 0.032, y - 0.055, y + 0.055, z - 0.034, z + 0.034, I_YEL, ("-y",))
        for d in (-1, 1):
            m.panel(Polygon([(0.02, 0), (0, 0.03), (-0.02, 0), (0, -0.03)]), lambda u, v: (x + u, y + v, z + d * 0.0355), (0, 0, d), I_RED)


def rail(m, sp, x, z0, z1, straps=True):
    """Haltestange unter der Decke mit Trägern und Schlaufen."""
    y = sp.floor + 1.88
    m.note("rail", x, z0, z1, straps)
    m.tube([(x, y, z0), (x, y, z1)], 0.018, I_POLE, 6)
    n = max(2, int((z1 - z0) / 1.6))
    for k in range(n + 1):
        z = z0 + (z1 - z0) * k / n
        m.tube([(x, y, z), (x, sp.ceil + 0.02, z)], 0.014, I_POLE, 4, False)
    if straps:
        c = int((z1 - z0) / 1.15)
        hoop = [(0.0, -0.18), (0.052, -0.258), (0.040, -0.280), (-0.040, -0.280), (-0.052, -0.258)]
        grip = Polygon(hoop).difference(Polygon([(0.0, -0.203), (0.034, -0.261), (-0.034, -0.261)]))
        for k in range(c):
            z = z0 + (k + 0.5) * (z1 - z0) / c
            m.box(x - 0.006, x + 0.006, y - 0.19, y + 0.02, z - 0.015, z + 0.015, I_DARK, ("+y", "-y"))
            m.panel(grip, lambda u, v: (x, y + v, z + u), (1, 0, 0), I_DARK, BODY, I_DARK)


def screen(m, fit, sp, side, z, reach=0.62):
    """Windfang neben der Tür: Glasscheibe mit runder Ecke, Sockelplatte, Handlauf und Stange."""
    x0, x1 = side * sp.inner, side * (sp.inner - reach)
    y0, y1 = sp.floor + 0.35, sp.floor + 1.45
    a, b = min(x0, x1), max(x0, x1)
    m.note("screen", side, z, reach)
    m.panel(rect(a, y0, b, y1), lambda u, v: (u, v, z), (0, 0, 1), G, GLASS, G)
    m.box(a, b, sp.floor + 0.02, y0, z - 0.015, z + 0.015, I_SHELL)
    m.tube([(x0, y1, z), (x1, y1, z)], 0.014, I_POLE, 5, False)
    pole(m, sp, x1, z, True)
    fit.solids.append((a, b, z - 0.03, z + 0.03))


# ------------------------------------------------------------------------------------------------ Dachgeräte, Räder

def roof_unit(m, sp, x, z0, z1, h, color, fans=0, slots=True, far=False):
    """Klimagerät oder Kasten auf dem Dach: gebrochene Kanten, Lamellen an den Seiten, Lüfter mit Ring."""
    y0, y1 = sp.roof - 0.02, sp.roof + h
    if far:
        m.box(-x, x, y0, y1, z0, z1, color, ("-y",))
        return
    b = 0.07
    ring = [[(-x + i, y, z0 + i), (x - i, y, z0 + i), (x - i, y, z1 - i), (-x + i, y, z1 - i)] for y, i in ((y0, 0.0), (y1 - b, 0.012), (y1, b))]
    t = []
    for r0, r1 in zip(ring, ring[1:]):
        for k in range(4):
            j = (k + 1) % 4
            c = (np.array(r0[k]) + r0[j]) / 2 - np.array([0, y0, (z0 + z1) / 2])
            c[1] = 0.1
            t += facing([[r0[k], r0[j], r1[j]], [r0[k], r1[j], r1[k]]], c)
    r = ring[-1]
    t += facing([[r[0], r[1], r[2]], [r[0], r[2], r[3]]], (0, 1, 0))
    m.add(t, color, 15)
    if slots:
        z = z0 + 0.18
        while z < z1 - 0.3:
            for sd in (-1, 1):
                xs = sd * (x - 0.004)
                y = y0 + 0.07
                m.face([(xs, y, z), (xs, y, z + 0.30), (xs - sd * 0.003, y + 0.07, z + 0.30), (xs - sd * 0.003, y + 0.07, z)], (sd, 0.05, 0), DARK)
            z += 0.42
    for k in range(fans):
        c = np.array([0.0, y1, z0 + (z1 - z0) * (k + 0.5) / fans])
        rr = min(0.27, x * 0.42)
        m.add(turned([(0.0, rr + 0.03), (0.022, rr + 0.015), (0.004, rr - 0.01)], c, (0, 1, 0), 11), STEEL, 50)
        m.add(disc_face(c + np.array([0, 0.003, 0]), rr, (0, 1, 0), 11), DARK, 10)
        m.add(turned([(0.045, 0.07), (0.055, 0.0)], c, (0, 1, 0), 6), STEEL, 50)


def bus_wheel(r=0.48, seg=18):
    """Rad des Busses, sichtbare Seite +x: Reifen mit runden Schultern, Stahlfelge mit Handlöchern, Nabe und Radmuttern."""
    m = Skin()
    w = 0.14
    m.add(revolve([(-w, r * 0.60), (-w, r * 0.95), (-w + 0.03, r), (w - 0.03, r), (w, r * 0.93), (w - 0.008, r * 0.66)], seg), RUBBER, 40)
    m.add(revolve([(w - 0.008, r * 0.66), (w - 0.030, r * 0.61), (w - 0.085, r * 0.55), (w - 0.065, r * 0.33)], seg), ALU, 40)
    m.add(revolve([(w - 0.065, r * 0.33), (w - 0.040, r * 0.29), (w - 0.020, r * 0.17), (w, 0.0)], seg // 2), STEEL, 40)
    m.add(revolve([(-w + 0.02, 0.0), (-w + 0.02, r * 0.60)], seg // 2, inward=False), DARK, 40)
    for k in range(8):                                        # Handlöcher
        a = 2 * math.pi * k / 8
        c = np.array([w - 0.0745, math.sin(a) * r * 0.44, math.cos(a) * r * 0.44])
        n = unit((1, -math.sin(a) * 0.19, -math.cos(a) * 0.19))
        m.add(disc_face(c + n * 0.003, r * 0.062, n, 5), BLACK, 10)
    for k in range(10):                                       # Radmuttern
        a = 2 * math.pi * (k + 0.5) / 10
        m.add(turned([(0.0, 0.018), (0.024, 0.0)], (w - 0.038, math.sin(a) * r * 0.25, math.cos(a) * r * 0.25), (1, 0, 0), 4), ALU, 30)
    return m


def rail_wheel(m, x, y, z, r, width, side, seg=12):
    """Eisenbahnrad mit Spurkranz innen."""
    w = width / 2
    m.add(revolve([(-w, 0.0), (-w, r * 1.0), (-w + 0.03, r * 1.0), (w, r * 0.94), (w - 0.03, r * 0.72), (w + 0.01, 0.0)], seg,
                  "x", (x, y, z), side), RUST if seg < 10 else STEEL, 40)
