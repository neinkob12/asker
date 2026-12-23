"""Innenraum von Stadtbahn und Bus für die Nähe (Auftrag 65, docs/bahn.md „Innenraum“). Aufgerufen von `build_transit.py`.

`build(name, sp, log, lift, bus)` liest das Protokoll aus `transit_kit.py` (welche Wand, Tür, Sitzreihe, Stange steht wo) und baut an genau diese
Stellen die ausgearbeiteten Stücke: Sitzschale mit Polster, Stangen mit Schellen, Fenster mit Gummi und Kippklappe, Decke mit Lichtband,
Boden mit Türbereich, Portal am Gelenk, Fahrerraum. Form und Oberfläche kommen aus dem Baukasten der Läden (`shopkit.py`: Verdeckung je Ecke,
gemeinsame Oberflächen), die Bilder aus `transit_bilder.py`. Eine Fläche je Teil, Material `transit_inside.gdshader`.

Koordinaten wie im Fahrzeugteil: vorn −z, rechts +x, y hoch. Farben sind sRGB. „Farbe vom Platzieren“ (`tint`) hat hier eine andere Bedeutung:
an leuchtenden Ecken = Türlicht (blinkt beim Schließen), sonst = Fahrerraum (kaum Licht von der Decke).
"""
from __future__ import annotations

import math

import numpy as np
from shapely.geometry import Polygon, box as rect

import shopkit
from bike_kit import cbox, turned
from car_kit import rbox, rounded, triangulate, tube, unit
from propkit import rot
from shopkit import MATS, NO_EDGE, Shop, seed
from transit_bilder import STOFF_A, STOFF_B
from transit_kit import Skin, ring_rect

MATS.update({"stoff_a": (STOFF_A, 0.95, 0, 0.42, 0), "stoff_b": (STOFF_B, 0.95, 0, 0.42, 0), "belag": (5, 0.55, 0, 0.7, 0), "wand": (14, 0.5, 0, 0.5, 0),
             "schale": (14, 0.42, 0, 0.35, 0), "balg": (6, 0.85, 0, 0.35, 0)})
for _m in ("stoff_a", "stoff_b", "balg", "belag", "gummi"):
    if _m not in NO_EDGE:
        shopkit.NO_EDGE = (*shopkit.NO_EDGE, _m)

WAND, WAND_U, DECKE, FUGE = "#d9d7cd", "#9aa8a9", "#ebebe6", "#6d7274"
BODEN, BODEN_T, KANTE = "#5f686f", "#3c454b", "#e2b32c"
GELB, STAHL, ALU, GRAPHIT, GUMMI, SCHALE = "#e0a41e", "#c3c7ca", "#b4b9bc", "#33383c", "#17191a", "#556a72"
ROT, PULT = "#b3262b", "#2b3034"


class In(Shop):
    def __init__(self, name, sp, lift):
        super().__init__(name, ground=False, split=0.34, ao=0.42)
        self.sp, self.wear, self.fett = sp, 0.33, 0.0
        self.place((0, lift, 0))

    # ------------------------------------------------------------------------------------------ Grundformen
    def skin(self, mat, color, sk, back=False):
        """Netz aus dem Fahrzeug-Baukasten übernehmen (Lage und gerechnete Normalen), gleiche Ecken zusammengelegt. `back` = seine Rückseite."""
        for s in sk.mats.values():
            pos, nrm = np.concatenate(s["pos"]).reshape(-1, 3), np.concatenate(s["nrm"]).reshape(-1, 3)
            key = np.hstack([np.round(pos * 20000), np.round(nrm * 60)]).astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            t = inv.reshape(-1, 3)
            self.add(mat, pos[first], -nrm[first] if back else nrm[first], t[:, ::-1] if back else t, color)

    def tris(self, mat, color, t, angle=50):
        sk = Skin()
        sk.add(t, (1, 1, 1, 1), angle)
        self.skin(mat, color, sk)

    def b(self, mat, x0, x1, y0, y1, z0, z1, color, bevel=0.006, axis=None):
        """Quader mit gebrochenen Kanten zwischen zwei Ecken (`axis` = nur längs dieser Achse, `bevel=0` = glatt)."""
        c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        s = (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))
        if bevel <= 0:
            self.rbox(mat, c, s, color, n=0)
        else:
            self.tris(mat, color, rbox(c, s, bevel) if axis is None else cbox(c, s, bevel, axis=axis))

    def turn_(self, mat, color, prof, base, direction, seg=10):
        self.tris(mat, color, turned(prof, base, direction, seg))

    def bar(self, path, r=0.0165, mat="blech", color=GELB, sides=8, caps=True):
        sk = Skin()
        sk.add(tube(path, r, sides, caps), (1, 1, 1, 1), 75)
        self.skin(mat, color, sk)

    def panel(self, poly, at, normal, mat, color, cell=0.34):
        """Ebene Fläche, in Kästchen von `cell` geteilt, damit die Verdeckung weiche Verläufe zeigt."""
        for p in [poly] if isinstance(poly, Polygon) else list(getattr(poly, "geoms", [])):
            if not isinstance(p, Polygon) or p.area < 1e-7:
                continue
            u0, v0, u1, v1 = p.bounds
            nu, nv = max(1, round((u1 - u0) / cell)), max(1, round((v1 - v0) / cell))
            P, T = [], []
            for i in range(nu):
                for j in range(nv):
                    q = p.intersection(rect(u0 + (u1 - u0) * i / nu, v0 + (v1 - v0) * j / nv, u0 + (u1 - u0) * (i + 1) / nu, v0 + (v1 - v0) * (j + 1) / nv))
                    for g in [q] if isinstance(q, Polygon) else list(getattr(q, "geoms", [])):
                        if isinstance(g, Polygon) and g.area > 1e-8:
                            v, idx = triangulate(g)
                            T += [(a + len(P), b + len(P), c + len(P)) for a, b, c in idx.tolist()]
                            P += [at(*w) for w in v]
            if P:
                self.add(mat, P, [normal] * len(P), T, color)

    def strip(self, mat, color, prof, z0, z1, cell=0.34):
        """Längsprofil: `prof` = [(x, y, nx, ny)] quer, gezogen von z0 bis z1."""
        n = max(1, round((z1 - z0) / cell))
        P, N, T = [], [], []
        w = len(prof)
        for k in range(n + 1):
            for x, y, nx, ny in prof:
                P.append((x, y, z0 + (z1 - z0) * k / n))
                N.append((nx, ny, 0))
        for k in range(n):
            for i in range(w - 1):
                a = k * w + i
                T += [(a, a + 1, a + w + 1), (a, a + w + 1, a + w)]
        self.add(mat, P, N, T, color)

    def rail_(self, mat, color, side, pts, z0, z1, ends=True):
        """Leiste mit Querschnitt `pts` (x, y) an der Seite `side`, von z0 bis z1, weich gerundet, mit Stirnflächen."""
        q = [np.array([side * x, y]) for x, y in pts]
        c = sum(q) / len(q)
        t = []
        for a, b in zip(q, q[1:]):
            n = np.array([b[1] - a[1], a[0] - b[0]])
            f = [(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)]
            if float(n @ ((a + b) / 2 - c)) < 0:
                f = f[::-1]
            f = [np.array(v) for v in f]
            g = np.cross(f[1] - f[0], f[2] - f[0])[:2]
            if float(g @ ((a + b) / 2 - c)) < 0:
                f = f[::-1]
            t += [[f[0], f[1], f[2]], [f[0], f[2], f[3]]]
        self.tris(mat, color, t, 40)
        if ends:
            p = Polygon([(v[0], v[1]) for v in q]).buffer(0)
            for z, d in ((z0, -1), (z1, 1)):
                self.panel(p, lambda u, v: (u, v, z), (0, 0, d), mat, color, 9)

    def ring(self, mat, color, side, rings, angle=70):
        """Umlaufendes Profil um ein Fenster: `rings` = [(Punkte (z, y), x), …] von innen nach außen."""
        P = [np.array([[side * x, y, z] for z, y in r]) for r, x in rings]
        n = len(P[0])
        mid = np.mean(P[0], axis=0)
        t = []
        for a, b in zip(P, P[1:]):
            for k in range(n):
                j = (k + 1) % n
                q = [a[k], a[j], b[j], b[k]]
                g = np.cross(q[1] - q[0], q[2] - q[0])
                want = (mid - sum(q) / 4) * (0.0, 1.0, 1.0)
                want = want / max(np.linalg.norm(want), 1e-9) * 0.5 + np.array([-side, 0, 0]) * 1.0
                if float(g @ want) < 0:
                    q = q[::-1]
                t += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        self.tris(mat, color, t, angle)

    def sign(self, cell, at, size, yaw, glow=0.0, frame=None):
        """Bild oder Schild, flach auf einer Wand (`yaw` 0 schaut nach +z, 90 nach +x); `frame` = Rahmenfarbe."""
        t = rot(yaw)
        n = t @ np.array([0, 0, 1.0])
        if frame:
            old = (self.at, self.turn)
            self.at, self.turn = self.turn @ np.asarray(at, float) + self.at, self.turn @ t
            w, h = size
            self.rbox("alu", (0, 0, 0.004), (w + 0.024, h + 0.024, 0.008), frame, n=0)
            self.at, self.turn = old
            at = np.asarray(at, float) + n * 0.0065
        g, self.glow = self.glow, glow
        self.label(cell, np.asarray(at, float) + n * 0.0022, size, turn=t)
        self.glow = g

    def screws(self, pts, normal, r=0.0045):
        for q in pts:
            self.turn_("chrom", "#a9adb0", [(0.0, r), (0.0016, r * 0.7), (0.0018, 0.0)], q, normal, 6)


# ------------------------------------------------------------------------------------------------ Wände und Fenster

def wall(p, side, z0, z1, wins, arch, doors, cab_end=None):
    sp = p.sp
    x, f = side * sp.inner, sp.floor
    inn = (-side, 0, 0)
    y_low, y_top = f + 0.03, vault_y(sp)
    split = sp.belt - 0.035
    holes = [Polygon(ring_rect(a, b, sp.belt + sp.win_lo, sp.wtop - sp.win_hi, sp.win_r, sp.win_seg)) for a, b in wins]
    p.panel(rect(z0, y_low, z1, split), lambda z, y: (x, y, z), inn, "wand", WAND_U)
    up = rect(z0, split, z1, y_top)
    for h in holes:
        up = up.difference(h)
    p.panel(up, lambda z, y: (x, y, z), inn, "wand", WAND)
    # Stoßleiste an der Fensterkante, Plattenfugen darunter
    p.rail_("alu", ALU, side, [(sp.inner + 0.002, split - 0.016), (sp.inner - 0.009, split - 0.013), (sp.inner - 0.012, split), (sp.inner - 0.009, split + 0.010), (sp.inner + 0.002, split + 0.013)],
            z0 + 0.002, z1 - 0.002)
    n = max(1, round((z1 - z0) / 1.15))
    for k in range(1, n):
        z = z0 + (z1 - z0) * k / n
        p.panel(rect(z - 0.002, y_low + 0.14, z + 0.002, split - 0.016), lambda u, v: (x - side * 0.0012, v, u), inn, "matt", FUGE, 9)
        p.screws([(x, y, z + d) for y in (f + 0.26, split - 0.06) for d in (-0.03, 0.03)], inn)
    # Hohlkehle: der Belag läuft an der Wand hoch
    p.strip("belag", BODEN, [(x - side * 0.05, f + 0.001, 0, 1), (x - side * 0.022, f + 0.006, -side * 0.4, 0.9), (x - side * 0.006, f + 0.022, -side * 0.9, 0.4), (x - side * 0.002, f + 0.05, -side, 0)], z0, z1)
    # Heizleiste mit Lochblech, dort wo keine Radkästen sind
    spans = [(z0 + 0.03, z1 - 0.03)] if arch is None else [(z0 + 0.03, arch[0] - 0.66), (arch[0] + 0.66, z1 - 0.03)]
    for a, b in spans:
        if b - a > 0.35:
            p.rail_("blech", "#a9adae", side, [(sp.inner + 0.002, f + 0.052), (sp.inner - 0.030, f + 0.055), (sp.inner - 0.034, f + 0.062), (sp.inner - 0.034, f + 0.150),
                                               (sp.inner - 0.026, f + 0.162), (sp.inner + 0.002, f + 0.168)], a, b)
            u = a + 0.02
            while u + 0.30 < b:
                l = min(0.62, b - 0.02 - u)
                p.sign("lochblech", (side * (sp.inner - 0.034), f + 0.106, u + l / 2), (l, 0.074), -90 * side)
                u += l + 0.02
    for a, b in wins:
        window(p, side, a, b)


def window(p, side, a, b):
    """Gummi mit runder Lippe, Laibung bis zur Scheibe, oben die Kippklappe mit Rahmen, Riegel und Scharnieren."""
    sp = p.sp
    xi, xg = sp.inner, sp.hw - 0.016
    y0, y1, r = sp.belt + sp.win_lo, sp.wtop - sp.win_hi, sp.win_r

    def ring(f):
        return ring_rect(a + f, b - f, y0 + f, y1 - f, max(r - f, 0.012), 3)

    p.ring("wand", "#4a5054", side, [(ring(0.012), xi - 0.004), (ring(0.030), xg - 0.012), (ring(0.034), xg - 0.002)], 40)
    p.ring("gummi", GUMMI, side, [(ring(0.016), xi + 0.004), (ring(0.010), xi - 0.008), (ring(-0.002), xi - 0.010), (ring(-0.012), xi - 0.005), (ring(-0.014), xi + 0.001)])
    if b - a > 0.9:
        x0, x1 = side * (xg - 0.004), side * (xg - 0.026)
        yk = y1 - 0.31
        za, zb = a + 0.036, b - 0.036
        p.b("schale", x0, x1, yk, yk + 0.032, za, zb, "#4b5256", 0.006, 2)
        p.b("schale", x0, x1, y1 - 0.060, y1 - 0.036, za + 0.02, zb - 0.02, "#4b5256", 0.005, 2)
        for z in (za, zb - 0.024):
            p.b("schale", x0, x1, yk + 0.030, y1 - 0.052, z, z + 0.024, "#4b5256", 0.005, 1)
        for z in (a + (b - a) * 0.25, a + (b - a) * 0.75):                      # Scharniere unten
            p.b("gummi", x1, x1 - side * 0.010, yk + 0.004, yk + 0.028, z - 0.03, z + 0.03, GUMMI, 0.003)
        zc = (a + b) / 2
        p.b("gummi", x1, x1 - side * 0.010, y1 - 0.066, y1 - 0.030, zc - 0.045, zc + 0.045, GUMMI, 0.004)          # Riegel mit Griff
        p.b("chrom", x1 - side * 0.008, x1 - side * 0.022, y1 - 0.090, y1 - 0.040, zc - 0.011, zc + 0.011, "#c9cdd0", 0.005)


def door(p, side, z0, z1, k, cell):
    """Türbereich: Einfassung, Trittkante mit Rippen, Klappe über der Tür mit Linienplan und Türlicht, Nothahn."""
    sp = p.sp
    f, x, xi = sp.floor, side * sp.hw, side * sp.inner
    xl = side * (sp.hw - 0.054)                                              # Innenseite der Türblätter
    top = sp.door_top
    zc = (z0 + z1) / 2
    # Laibung und Sturz bis an die Blätter, Fingerschutz aus Gummi
    for z, d in ((z0, 1), (z1, -1)):
        p.panel(rect(min(xl, xi), f, max(xl, xi), top), lambda u, v: (u, v, z + d * 0.0015), (0, 0, d), "alu", ALU, 0.5)
        p.b("gummi", xl, xl - side * 0.012, f + 0.006, top - 0.002, z, z + d * 0.014, GUMMI, 0.003, 1)
        p.b("alu", xi + side * 0.001, xi - side * 0.007, f + 0.05, top + 0.02, z - d * 0.034, z + d * 0.002, ALU, 0.003, 1)
    p.panel(rect(min(xl, xi), z0, max(xl, xi), z1), lambda u, v: (u, top - 0.0015, v), (0, -1, 0), "alu", ALU, 0.5)
    # Trittkante: Alu mit Rippen, gelbe Nase, Warnstreifen davor
    x_out, x_in = side * (sp.hw + 0.012), side * (sp.inner - 0.05)
    p.b("alu", x_out, x_in, f - 0.03, f + 0.004, z0 + 0.001, z1 - 0.001, "#9aa0a4", 0.003, 2)
    p.b("lack", x_out + side * 0.0015, x_out - side * 0.034, f - 0.031, f + 0.0055, z0 + 0.002, z1 - 0.002, KANTE, 0.003, 2)
    for i in range(6):
        u = side * (sp.hw - 0.036 - i * 0.017)
        p.b("alu", u, u - side * 0.007, f + 0.003, f + 0.0066, z0 + 0.02, z1 - 0.02, "#c4c9cc", 0)
    p.panel(rect(min(x_in - side * 0.055, x_in), z0 + 0.0, max(x_in - side * 0.055, x_in), z1), lambda u, v: (u, f + 0.0022, v), (0, 1, 0), "belag", KANTE)
    # Verkleidung über der Tür
    d, y0 = 0.105, top + 0.006
    lid = [(sp.inner + 0.002, y0), (sp.inner - d + 0.020, y0), (sp.inner - d + 0.004, y0 + 0.006), (sp.inner - d, y0 + 0.020), (sp.inner - d - 0.012, sp.ceil - 0.055),
           (sp.inner - d - 0.022, sp.ceil - 0.035), (sp.inner - 0.10 - d, sp.ceil + 0.004), (sp.inner - 0.02, sp.ceil + 0.004)]
    p.rail_("wand", "#d5d6d1", side, lid, z0 - 0.02, z1 + 0.02)
    a, b = np.array([sp.inner - d, y0 + 0.020]), np.array([sp.inner - d - 0.012, sp.ceil - 0.055])
    tilt = math.degrees(math.atan2(b[0] - a[0], b[1] - a[1]))
    mid, h = (a + b) / 2, float(np.linalg.norm(b - a))
    hh = min(h - 0.012, 0.115)
    w = hh * 1000 / 112
    w = min(w, z1 - z0 - 0.25)
    turn = rot(-90 * side) @ rot(0, -tilt)
    n = turn @ np.array([0, 0, 1.0])
    c = np.array([side * mid[0], mid[1], zc])
    if cell:
        p.label(cell, c + n * 0.002, (w, w * 0.112), turn=turn)
    for s in (-1, 1):                                                         # Vierkantschlösser
        p.turn_("chrom", "#a9adb0", [(0.0, 0.013), (0.003, 0.012), (0.003, 0.006), (0.001, 0.0)], c + np.array([0, 0, s * ((z1 - z0) / 2 - 0.055)]), n, 8)
    # Türlicht unter der Klappe, blinkt beim Schließen
    p.glow, p.tint = 1.6, True
    p.b("licht", side * (sp.inner - 0.030), side * (sp.inner - 0.075), y0 - 0.012, y0 + 0.002, zc - 0.16, zc + 0.16, "#ff9a2e", 0.004, 2)
    p.glow, p.tint = 0.0, False


def emergency(p, side, z):
    """Nothahn der Tür: rotes Kästchen mit Hebel unter klarer Kappe."""
    x, y = side * p.sp.inner, p.sp.floor + 1.63
    p.b("lack", x + side * 0.001, x - side * 0.016, y - 0.062, y + 0.062, z - 0.044, z + 0.044, ROT, 0.005)
    p.sign("nothahn", (x - side * 0.0162, y, z), (0.080, 0.112), -90 * side)
    p.bar([(x - side * 0.016, y + 0.012, z), (x - side * 0.034, y + 0.012, z), (x - side * 0.036, y - 0.034, z)], 0.0065, "lack", "#f0e6dc", 6)


# ------------------------------------------------------------------------------------------------ Decke und Boden

def vault_y(sp):
    """Hier geht die Wand in die Deckenrundung über (knapp über Fenster und Tür)."""
    return max(sp.wtop, sp.door_top) + 0.01


def shell(p, z0, z1, doors, ads, holes=()):
    sp = p.sp
    f, c, xi, yv = sp.floor, sp.ceil, sp.inner, vault_y(sp)
    n = 5
    prof = []
    rx, ry = 0.30, c - yv
    for k in range(n + 1):
        a = math.pi / 2 * k / n
        prof.append((xi - rx * (1 - math.cos(a)), yv + ry * math.sin(a), *(-v for v in unit((math.cos(a) / rx, math.sin(a) / ry, 0))[:2])))
    for side in (-1, 1):
        p.strip("wand", DECKE, [(side * x, y, side * nx, ny) for x, y, nx, ny in prof], z0, z1)
        # Lichtband: Alufassung, gewölbte Scheibe
        yl = c + 0.002
        p.panel(rect(min(side * 0.0, side * (xi - rx)), z0, max(0.0, side * (xi - rx)), z1).difference(rect(-0.56, z0 - 1, -0.40, z1 + 1)).difference(rect(0.40, z0 - 1, 0.56, z1 + 1)),
                lambda u, v: (u, c, v), (0, -1, 0), "wand", DECKE)
        za, zb = z0 + 0.10, z1 - 0.10
        for x0, x1 in ((0.386, 0.408), (0.552, 0.574)):
            p.b("alu", side * x0, side * x1, c - 0.010, c + 0.004, z0, z1, ALU, 0.004, 2)
        for a, b in ((z0, za), (zb, z1)):
            p.panel(rect(0.40, a, 0.56, b), lambda u, v: (side * u, yl - 0.004, v), (0, -1, 0), "alu", ALU, 9)
        p.glow = 2.4
        lens = [(0.406, c - 0.001, -0.5, -0.8), (0.44, c - 0.011, -0.25, -1), (0.48, c - 0.014, 0, -1), (0.52, c - 0.011, 0.25, -1), (0.554, c - 0.001, 0.5, -0.8)]
        p.strip("licht", "#fff4e0", [(side * x, y, side * nx, ny) for x, y, nx, ny in lens], za, zb, 1.2)
        p.glow = 0.0
        m = max(1, round((zb - za) / 1.25))
        for k in range(m + 1):                                                # Stoßstücke
            z = za + (zb - za) * k / m
            p.b("alu", side * 0.404, side * 0.556, c - 0.0165, c + 0.002, z - 0.008, z + 0.008, ALU, 0.003, 0)
        # Luftschlitz neben dem Lichtband
        p.panel(rect(0.352, z0 + 0.05, 0.366, z1 - 0.05), lambda u, v: (side * u, c - 0.0012, v), (0, -1, 0), "matt", "#25292b", 9)
    # Klappen in der Deckenmitte, abwechselnd mit Gitter und Lautsprecher
    m = max(1, round((z1 - z0 - 0.2) / 1.28))
    for k in range(m):
        a, b = z0 + 0.10 + (z1 - z0 - 0.2) * k / m, z0 + 0.10 + (z1 - z0 - 0.2) * (k + 1) / m
        p.b("wand", -0.325, 0.325, c - 0.0065, c + 0.004, a + 0.012, b - 0.012, "#e4e5e0", 0.005)
        p.panel(rect(-0.33, a + 0.004, 0.33, b - 0.004).difference(rect(-0.324, a + 0.013, 0.324, b - 0.013)), lambda u, v: (u, c - 0.001, v), (0, -1, 0), "matt", "#4c5153", 9)
        for sx in (-1, 1):
            for z in (a + 0.09, b - 0.09):
                p.turn_("chrom", "#a9adb0", [(0.0, 0.012), (0.003, 0.011), (0.003, 0.005), (0.001, 0.0)], (sx * 0.275, c - 0.0063, z), (0, -1, 0), 8)
        zc = (a + b) / 2
        if k % 2 == 0:
            p.panel(rect(-0.20, zc - 0.17, 0.20, zc + 0.17), lambda u, v: (u, c - 0.0075, v), (0, -1, 0), "matt", "#1c1f21", 9)
            for x0, x1, a0, a1 in ((-0.215, 0.215, zc - 0.185, zc - 0.168), (-0.215, 0.215, zc + 0.168, zc + 0.185), (-0.215, -0.198, zc - 0.17, zc + 0.17), (0.198, 0.215, zc - 0.17, zc + 0.17)):
                p.b("alu", x0, x1, c - 0.0145, c - 0.006, a0, a1, "#c5c9ca", 0)
            for i in range(9):
                z = zc - 0.144 + i * 0.036
                q = [(-0.198, c - 0.007, z - 0.010), (0.198, c - 0.007, z - 0.010), (0.198, c - 0.0135, z + 0.012), (-0.198, c - 0.0135, z + 0.012)]
                nn = unit((0, -1, -0.3))
                p.add("alu", q, [nn] * 4, [(0, 1, 2), (0, 2, 3)], "#c5c9ca")
        else:
            p.label("gitter", (0.0, c - 0.0078, zc), (0.17, 0.17), turn=rot(0, 90))
            p.turn_("schale", "#2a2d30", [(0.0, 0.055), (0.012, 0.052), (0.014, 0.043)], (0.21, c - 0.006, zc), (0, -1, 0), 14)      # Kamera
            p.turn_("lack", "#0d0f10", [(0.012, 0.042), (0.030, 0.034), (0.042, 0.018), (0.046, 0.0)], (0.21, c - 0.006, zc), (0, -1, 0), 14)
    # Werbung in der Rundung
    for side, z, cell in ads:
        advert(p, side, z, cell, prof)
    # Boden: gesprenkelter Belag, dunkler Türbereich mit Aluschiene
    floor = rect(-xi + 0.05, z0, xi - 0.05, z1)
    for h in holes:
        floor = floor.difference(h)
    zones = [(max(z0, a - 0.09), min(z1, b + 0.09)) for a, b in doors]
    for a, b in zones:
        z_ = rect(-xi + 0.05, a, xi - 0.05, b).intersection(floor)
        floor = floor.difference(z_)
        p.panel(z_, lambda u, v: (u, f, v), (0, 1, 0), "belag", BODEN_T, 0.27)
        for z in (a, b):
            if z0 + 0.02 < z < z1 - 0.02:
                q = rect(-xi + 0.05, z - 0.012, xi - 0.05, z + 0.012)
                for h in holes:
                    q = q.difference(h)
                p.panel(q, lambda u, v: (u, f + 0.0016, v), (0, 1, 0), "alu", ALU, 1.0)
    p.panel(floor, lambda u, v: (u, f, v), (0, 1, 0), "belag", BODEN, 0.27)


def advert(p, side, z, cell, prof, w=0.72):
    """Werbestreifen, biegt sich mit der Deckenrundung; schmale Klemmleisten oben und unten."""
    lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
    q = prof[1:5]
    ln = np.concatenate([[0], np.cumsum([math.dist(a[:2], b[:2]) for a, b in zip(q, q[1:])])])
    w = ln[-1] * 720 / 208
    pos, nrm, uv, tri = [], [], [], []
    for (x, y, nx, ny), l in zip(q, ln):
        for k, zz in ((0, z - w / 2), (1, z + w / 2)):
            pos.append((side * (x + nx * 0.004), y + ny * 0.004, zz))
            nrm.append((side * nx, ny, 0))
            uv.append((u0 + uw * (k if side > 0 else 1 - k), v0 + vh * (1 - l / ln[-1])))
    for i in range(len(q) - 1):
        a = i * 2
        tri += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    p.add("bild", pos, nrm, tri, (1, 1, 1), uv=uv, layer=lay)
    for (x, y, nx, ny) in (q[0], q[-1]):
        p.bar([(side * (x + nx * 0.004), y + ny * 0.004, z - w / 2 - 0.01), (side * (x + nx * 0.004), y + ny * 0.004, z + w / 2 + 0.01)], 0.006, "alu", ALU, 5)


# ------------------------------------------------------------------------------------------------ Sitze

PAN = [(-0.214, 0.372), (-0.216, 0.392), (-0.204, 0.408), (-0.10, 0.410), (0.08, 0.402), (0.160, 0.405), (0.200, 0.430), (0.218, 0.50), (0.2245, 0.655), (0.2253, 0.672), (0.2365, 0.985), (0.2372, 1.002), (0.2395, 1.045), (0.2415, 1.075), (0.2430, 1.098), (0.2436, 1.108)]
HALF = [0.176, 0.196, 0.208, 0.214, 0.214, 0.214, 0.214, 0.214, 0.214, 0.213, 0.213, 0.213, 0.209, 0.197, 0.172, 0.140]


def seat(p, x, z, facing, stoff, base, legs=False):
    """Schale in einem Stück mit hochgezogenen Rändern, darin Sitz- und Rückenpolster mit Keder."""
    f = p.sp.floor + base
    us = (-1.0, -0.90, -0.62, 0.62, 0.90, 1.0)
    path = np.array(PAN)
    d = np.gradient(path, axis=0)
    nn = np.column_stack([-d[:, 1], d[:, 0]])
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)                           # zeigt nach oben bzw. nach vorn
    P = lambda u, q: np.array([x + u, f + q[1], z + facing * q[0]])           # noqa: E731
    rows, back = [], []
    for k, (q, n, h) in enumerate(zip(path, nn, HALF)):
        lift = [0.018 if abs(u) == 1 else (0.012 if abs(u) == 0.9 else 0.0) for u in us]
        lift = [v * (0.35 if k < 2 else 1.0) for v in lift]
        rows.append([P(u * h, q + n * v) for u, v in zip(us, lift)])
        deep = 0.009 if 0.66 < q[1] < 1.0 else 0.0                                 # hinten ein flaches Feld, damit der Rücken nicht glatt ist
        back.append([P(u * h, q + n * (v - (0.012 if abs(u) == 1 else (0.024 if abs(u) == 0.9 else 0.026 - deep)))) for u, v in zip(us, lift)])
    front, rear = [], []

    def quad(out, a, b, c, e, want):
        g = np.cross(b - a, c - a)
        q = [a, b, c, e] if float(g @ want) >= 0 else [e, c, b, a]
        for t in ([q[0], q[1], q[2]], [q[0], q[2], q[3]]):
            if np.linalg.norm(np.cross(t[1] - t[0], t[2] - t[0])) > 1e-9:
                out.append(t)

    for k in range(len(path) - 1):
        w = nn[k] + nn[k + 1]
        want = np.array([0, w[1], facing * w[0]])
        for i in range(len(us) - 1):
            quad(front, rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i], want)
            quad(rear, back[k][i], back[k][i + 1], back[k + 1][i + 1], back[k + 1][i], -want)
        for i, s in ((0, -1), (len(us) - 1, 1)):
            quad(rear, rows[k][i], back[k][i], back[k + 1][i], rows[k + 1][i], np.array([s, 0, 0]))
    for k, want in ((0, np.array([0, -0.3, -facing])), (len(path) - 1, np.array([0, 1.0, 0]))):
        for i in range(len(us) - 1):
            quad(rear, rows[k][i], rows[k][i + 1], back[k][i + 1], back[k][i], want)
    p.tris("schale", SCHALE, front + rear, 48)
    # Polster: flaches Kissen auf der Sitzfläche, hohes am Rücken
    cushion(p, stoff, lambda u, v, h: P(u, np.array([-0.022 + v, 0.407 + h])), 0.186, 0.168, 0.052, facing, 0)
    lean = math.atan2(0.244 - 0.218, 1.105 - 0.50)
    cs, sn = math.cos(lean), math.sin(lean)
    cushion(p, stoff, lambda u, v, h: P(u, np.array([0.2235 + v * sn - h * cs, 0.785 + v * cs + h * sn])), 0.184, 0.262, 0.040, facing, 1)


def cushion(p, stoff, at, hw, hl, h, facing, kind):
    """Kissen mit runden Ecken und weicher Wölbung; unten ein dunkler Keder."""
    r = 0.055
    def outline(g):
        a = max(r - g, 0.02)
        return [(cx + a * math.cos(t), cy + a * math.sin(t)) for cx, cy, t0 in ((hw - g - a, hl - g - a, 0), (-hw + g + a, hl - g - a, 90), (-hw + g + a, -hl + g + a, 180), (hw - g - a, -hl + g + a, 270))
                for t in (math.radians(t0 + 90 * k / 2) for k in range(3))]
    layers = [(outline(0.0), 0.0), (outline(0.0), h * 0.52), (outline(0.010), h * 0.82), (outline(0.034), h * 0.97), (outline(0.095), h * 1.0)]
    R = [[at(u, v, y) for u, v in o] for o, y in layers]
    c = at(0, 0, h * 0.97)
    up = at(0, 0, 1.0) - at(0, 0, 0.0)
    n = len(R[0])
    t = []
    for a, b in zip(R, R[1:]):
        for k in range(n):
            j = (k + 1) % n
            q = [a[k], a[j], b[j], b[k]]
            w = (q[0] + q[1]) / 2 - c + up * 0.02
            g = np.cross(q[1] - q[0], q[2] - q[0])
            if float(g @ w) < 0:
                q = q[::-1]
            t += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    for k in range(n):
        q = [R[-1][k], R[-1][(k + 1) % n], c]
        if float(np.cross(q[1] - q[0], q[2] - q[0]) @ up) < 0:
            q = q[::-1]
        t.append(q)
    p.tris(stoff, "#ffffff", t, 62)


def seat_row(p, side, x_wall, x_edge, z, facing, base):
    """Was zu einer Doppelreihe gehört: Traverse zur Wand, Standfuß, Haltegriff am Gang."""
    f = p.sp.floor + base
    xi = side * p.sp.inner
    zz = z + facing * 0.02
    p.b("blech", xi, x_edge + side * 0.10, f + 0.335, f + 0.385, zz - 0.025, zz + 0.025, GRAPHIT, 0.006, 0)
    p.b("blech", xi + side * 0.001, xi - side * 0.010, f + 0.29, f + 0.40, zz - 0.07, zz + 0.07, GRAPHIT, 0.004)
    xf = x_edge + side * 0.24
    p.b("blech", xf - 0.022, xf + 0.022, f + 0.006, f + 0.34, zz - 0.045, zz + 0.045, GRAPHIT, 0.010, 1)
    p.b("blech", xf - 0.055, xf + 0.055, f - 0.001, f + 0.010, zz - 0.085, zz + 0.085, GRAPHIT, 0.004)
    p.screws([(xf + sx * 0.040, f + 0.010, zz + sz * 0.066) for sx in (-1, 1) for sz in (-1, 1)], (0, 1, 0), 0.007)
    for k in range(2):                                                        # Halter unter jeder Schale
        xs = x_wall - side * (0.225 + 0.44 * k)
        p.b("blech", xs - 0.07, xs + 0.07, f + 0.380, f + 0.3885, zz - 0.09, zz + 0.09, GRAPHIT, 0)
    zb, x0, x1 = z + facing * 0.232, x_edge + side * 0.050, x_edge + side * 0.21
    y = f + 1.06
    p.bar([(x0, y - 0.09, zb), (x0, y + 0.045, zb), (x0 + side * 0.012, y + 0.075, zb), (x0 + side * 0.040, y + 0.088, zb), (x1 - side * 0.040, y + 0.088, zb),
           (x1 - side * 0.012, y + 0.075, zb), (x1, y + 0.045, zb), (x1, y - 0.09, zb)], 0.0125, sides=7)


# ------------------------------------------------------------------------------------------------ Stangen, Schlaufen, Windfang

def clamp(p, x, y, z, axis, r=0.0165, along=0.022):
    """Schelle: Hülse um die Stange."""
    d = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis]
    b = np.array([x, y, z]) - np.array(d) * along
    p.turn_("alu", "#8f9599", [(0.0, r + 0.0005), (0.0, r + 0.007), (along * 2, r + 0.007), (along * 2, r + 0.0005)], b, d, 9)


def pole(p, x, z, button, rails, knob=None):
    sp = p.sp
    y0, y1 = sp.floor, sp.ceil
    p.bar([(x, y0, z), (x, y1 + 0.004, z)], 0.0165, sides=10, caps=False)
    for y, d in ((y0, 1), (y1, -1)):
        p.turn_("alu", "#8f9599", [(0.0, 0.046), (0.005, 0.045), (0.011, 0.024), (0.032, 0.0175)], (x, y + d * 0.0005, z), (0, d, 0), 10)
    for xr, a, b in rails:                                                    # Querstück zur Deckenstange
        if a < z < b and 0.02 < abs(abs(xr) - abs(x)) < 0.30 and xr * x > 0:
            y = sp.floor + 1.88
            p.bar([(x, y, z), (xr, y, z)], 0.013, sides=8, caps=False)
            clamp(p, x, y, z, "y")
            clamp(p, xr, y, z, "z")
    if button:
        y = sp.floor + 1.28
        p.b("lack", x - 0.030, x + 0.030, y - 0.062, y + 0.062, z - 0.029, z + 0.029, "#e9b21f", 0.010)
        for d in (-1, 1):
            p.turn_("schale", "#2a2d30", [(0.0, 0.0225), (0.003, 0.0215), (0.003, 0.018)], (x, y + 0.014, z + d * 0.029), (0, 0, d), 12)
            p.turn_("lack", ROT, [(0.0, 0.018), (0.006, 0.0175), (0.0085, 0.013), (0.009, 0.0)], (x, y + 0.014, z + d * 0.029), (0, 0, d), 12)
            p.sign("halt", (x, y - 0.034, z + d * 0.0292), (0.030, 0.030), 0 if d > 0 else 180)


def rail(p, x, z0, z1, straps, poles):
    """Deckenstange: Enden im Bogen zur Decke, Träger mit Schellen, Schlaufen."""
    sp = p.sp
    y, r = sp.floor + 1.88, 0.0165
    c = sp.ceil
    k = min(0.09, (c - y) * 0.6)
    path = [(x, c + 0.003, z0), (x, y + k, z0), (x, y + k * 0.35, z0 + k * 0.12), (x, y + k * 0.10, z0 + k * 0.42), (x, y, z0 + k)]
    path += [(x, y, z1 - k), (x, y + k * 0.10, z1 - k * 0.42), (x, y + k * 0.35, z1 - k * 0.12), (x, y + k, z1), (x, c + 0.003, z1)]
    p.bar(path, r, sides=10, caps=False)
    n = max(2, int((z1 - z0) / 1.6))
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n
        if 0 < i < n:
            p.bar([(x, y, z), (x, c + 0.003, z)], 0.011, sides=8, caps=False)
            clamp(p, x, y, z, "z")
        p.turn_("alu", "#8f9599", [(0.0, 0.036), (0.004, 0.035), (0.010, 0.020)], (x, c, z), (0, -1, 0), 10)
    if not straps:
        return
    m = int((z1 - z0) / 1.15)
    rng = seed(p.name + "schlaufen" + str(x))
    for i in range(m):
        z = z0 + (i + 0.5) * (z1 - z0) / m
        if any(abs(z - q) < 0.09 for q in poles):
            z += 0.12
        strap(p, x, y, z, math.radians(rng.uniform(-5, 5)))


def strap(p, x, y, z, swing):
    """Halteschlaufe: Klemme, Gurt um die Stange, runder Dreiecksgriff (pendelt ein wenig in Fahrtrichtung)."""
    def q(a, b, w=0.0):                                                       # a = längs, b = nach unten
        return np.array([x + w, y - b * math.cos(swing) - a * math.sin(swing), z + a * math.cos(swing) - b * math.sin(swing)])
    p.turn_("schale", "#24282a", [(0.0, 0.0175), (0.0, 0.022), (0.036, 0.022), (0.036, 0.0175)], (x, y, z - 0.018), (0, 0, 1), 10)
    t = []
    for w in (-1, 1):
        a = [q(-0.014, 0.018, w * 0.004), q(0.014, 0.018, w * 0.004), q(0.014, 0.186, w * 0.004), q(-0.014, 0.186, w * 0.004)]
        g = np.cross(a[1] - a[0], a[2] - a[0])
        a = a if g[0] * w > 0 else a[::-1]
        t += [[a[0], a[1], a[2]], [a[0], a[2], a[3]]]
    for s in (-1, 1):
        a = [q(s * 0.014, 0.018, -0.004), q(s * 0.014, 0.018, 0.004), q(s * 0.014, 0.186, 0.004), q(s * 0.014, 0.186, -0.004)]
        g = np.cross(a[1] - a[0], a[2] - a[0])
        a = a if g[2] * s > 0 else a[::-1]
        t += [[a[0], a[1], a[2]], [a[0], a[2], a[3]]]
    p.tris("stoff_fein", "#3a4044", t, 0)
    p.tris("schale", "#24282a", cbox(q(0, 0.190), (0.018, 0.026, 0.040), 0.005, axis=0), 50)
    hoop = [(0.0, 0.192), (0.012, 0.196), (0.052, 0.256), (0.054, 0.268), (0.044, 0.278), (0.0, 0.280), (-0.044, 0.278), (-0.054, 0.268), (-0.052, 0.256), (-0.012, 0.196), (0.0, 0.192)]
    p.bar([q(a, b) for a, b in hoop], 0.0085, "schale", "#24282a", 5, False)


def screen(p, side, z, reach, bin_=None):
    """Windfang: Glas in Klemmen, unten eine Platte, Handlauf mit Bogen zur Stange (die Scheibe selbst liegt im Glasnetz)."""
    sp = p.sp
    f = sp.floor
    x0, x1 = side * sp.inner, side * (sp.inner - reach)
    y0, y1 = f + 0.35, f + 1.45
    p.b("wand", x0, x1 + side * 0.018, f + 0.03, y0, z - 0.012, z + 0.012, "#9da4a7", 0.004)
    p.b("alu", x0, x1 + side * 0.016, y0 - 0.006, y0 + 0.016, z - 0.015, z + 0.015, ALU, 0.004, 0)
    p.b("alu", x0, x1 + side * 0.016, f + 0.018, f + 0.036, z - 0.015, z + 0.015, ALU, 0.004, 0)
    p.b("alu", x0, x0 - side * 0.013, y0 + 0.014, y1 - 0.012, z - 0.011, z + 0.011, ALU, 0.003, 1)
    p.bar([(x0, y1, z), (x1, y1, z)], 0.0135, sides=8, caps=False)
    p.turn_("alu", "#8f9599", [(0.0, 0.032), (0.005, 0.031), (0.012, 0.018)], (x0, y1, z), (-side, 0, 0), 10)
    clamp(p, x1, y1, z, "y")
    for y in (f + 0.60, f + 1.18):                                            # Glasklemmen an der Stange
        p.b("alu", x1 + side * 0.010, x1 + side * 0.052, y - 0.022, y + 0.022, z - 0.011, z + 0.011, "#8f9599", 0.004)
        p.screws([(x1 + side * 0.036, y, z + d * 0.011) for d in (-1,)], (0, 0, -1), 0.007)


def lean(p, side, z0, z1, cell):
    """Mehrzweckfläche: gepolsterte Anlehnfläche mit Bügel und Schild."""
    sp = p.sp
    f = sp.floor
    xi = sp.inner
    a, b = z0 + 0.05, z1 - 0.05
    p.b("schale", side * (xi + 0.001), side * (xi - 0.030), f + 0.700, f + 0.950, a, b, SCHALE, 0.010)
    n = max(1, round((b - a) / 0.72))
    for k in range(n):
        q0, q1 = a + 0.02 + (b - a - 0.04) * k / n, a + 0.02 + (b - a - 0.04) * (k + 1) / n
        zc = (q0 + q1) / 2
        cushion(p, "stoff_a", lambda u, v, h: np.array([side * (xi - 0.028 - h), f + 0.825 + v, zc + u]), (q1 - q0) / 2 - 0.006, 0.108, 0.060, 1, 1)
    y, x = f + 1.05, side * (xi - 0.072)
    p.bar([(side * xi, y, z0), (side * (xi - 0.045), y, z0 + 0.008), (x, y, z0 + 0.045), (x, y, z1 - 0.045), (side * (xi - 0.045), y, z1 - 0.008), (side * xi, y, z1)], 0.0165, sides=10, caps=False)
    for z in (z0, z1):
        p.turn_("alu", "#8f9599", [(0.0, 0.036), (0.005, 0.035), (0.012, 0.021)], (side * xi, y, z), (-side, 0, 0), 10)
    p.sign(cell, (side * xi, f + 0.46, (z0 + z1) / 2), (0.16, 0.16), -90 * side)


def validator(p, x, z, facing):
    """Entwerter an der Stange: Gehäuse mit Schlitz, Anzeige und Lampe."""
    f = p.sp.floor
    d = facing
    c = z + d * 0.062
    p.b("lack", x - 0.068, x + 0.068, f + 0.93, f + 1.18, c - 0.046, c + 0.046, "#d99a1c", 0.014)
    for y in (f + 0.97, f + 1.14):
        clamp(p, x, y, z, "y", along=0.012)
        p.b("alu", x - 0.02, x + 0.02, y - 0.012, y + 0.012, min(z + d * 0.012, c - d * 0.044), max(z + d * 0.012, c - d * 0.044), "#8f9599", 0)
    zf = c + d * 0.046
    p.b("schale", x - 0.054, x + 0.054, f + 1.045, f + 1.155, zf - d * 0.002, zf + d * 0.004, "#1d2122", 0.003)
    p.sign("entwerter", (x, f + 1.10, zf + d * 0.004), (0.096, 0.077), 0 if d > 0 else 180, 0.8)
    p.b("schale", x - 0.046, x + 0.046, f + 0.985, f + 1.020, zf - d * 0.002, zf + d * 0.016, "#1d2122", 0.006)
    p.b("matt", x - 0.036, x + 0.036, f + 1.001, f + 1.006, zf + d * 0.0155, zf + d * 0.0166, "#000000", 0)


def bin_(p, x, y, z, normal):
    """Kleiner Mülleimer mit Klappe, hängt mit dem Rücken an einer Wand; (x, y, z) = Mitte hinten."""
    old = (p.at, p.turn)
    yaw = math.degrees(math.atan2(normal[0], normal[2]))
    p.at, p.turn = p.turn @ np.array([x, y, z], float) + p.at, p.turn @ rot(yaw)
    p.b("blech", -0.105, 0.105, -0.17, 0.10, 0.0, 0.105, "#5d666b", 0.012, 1)
    p.b("schale", -0.110, 0.110, 0.085, 0.135, -0.001, 0.112, "#2a2f32", 0.012)
    p.b("matt", -0.075, 0.075, 0.095, 0.120, 0.111, 0.1135, "#0a0b0c", 0)
    p.b("schale", -0.080, 0.080, 0.112, 0.128, 0.108, 0.120, "#3a4044", 0.004)
    p.at, p.turn = old


def hammer(p, side, z, y):
    """Nothammer in roter Halterung mit Schild darüber."""
    x = side * p.sp.inner
    p.sign("hammer", (x, y + 0.115, z), (0.076, 0.095), -90 * side)
    p.b("lack", x + side * 0.001, x - side * 0.014, y - 0.085, y + 0.055, z - 0.032, z + 0.032, ROT, 0.005)
    p.b("lack", x - side * 0.013, x - side * 0.030, y - 0.035, y - 0.015, z - 0.026, z + 0.026, ROT, 0.004)
    p.bar([(x - side * 0.024, y - 0.120, z), (x - side * 0.024, y + 0.030, z)], 0.0095, "lack", "#d8362f", 8)
    p.turn_("chrom", STAHL, [(0.0, 0.0), (0.010, 0.007), (0.012, 0.012), (0.052, 0.012), (0.054, 0.007), (0.064, 0.0)], (x - side * 0.024, y + 0.030, z - 0.032), (0, 0, 1), 8)


def intercom(p, side, z):
    """Notruf: Sprechstelle mit Gitter und roter Taste."""
    x, y = side * p.sp.inner, p.sp.floor + 1.30
    p.b("wand", x + side * 0.001, x - side * 0.016, y - 0.155, y + 0.155, z - 0.080, z + 0.080, "#cfd2cf", 0.006)
    p.sign("notruf", (x - side * 0.0162, y, z), (0.145, 0.290), -90 * side)
    n = (-side, 0, 0)
    p.turn_("alu", ALU, [(0.0, 0.034), (0.004, 0.032), (0.004, 0.026)], (x - side * 0.0185, y - 0.040, z), n, 14)
    p.turn_("lack", "#d42a26", [(0.0, 0.026), (0.010, 0.025), (0.014, 0.019), (0.015, 0.0)], (x - side * 0.0185, y - 0.040, z), n, 14)


# ------------------------------------------------------------------------------------------------ Portal am Gelenk

HOLE = (0.98, 2.30, 0.12)


def portal(p, z, side):
    """Stirnwand am Gelenk: Einfassung um den Durchgang, Wandfelder mit Aushang, Feuerlöscher und Mülleimer. `side` = Richtung zum Balg."""
    sp = p.sp
    f, c, xi = sp.floor, sp.ceil, sp.inner
    n = (0, 0, -side)
    w, h, r = HOLE
    hole = rounded([(-w, -1), (w, -1), (w, h), (-w, h)], r)
    out = rect(-xi, f + 0.03, xi, c)
    p.panel(out.difference(hole), lambda u, v: (u, v, z), n, "wand", WAND)
    # Einfassung: dunkles Profil um die Öffnung, steht 2 cm vor
    ring = [(w, f)] + [(w, h - r)] + [(w - r + r * math.cos(a), h - r + r * math.sin(a)) for a in (math.pi / 8, math.pi / 4, math.pi * 3 / 8)] + [(w - r, h)]
    ring = ring + [(-u, v) for u, v in ring[::-1]]
    prof = [(0.052, 0.0), (0.050, 0.014), (0.042, 0.020), (0.008, 0.020), (0.0, 0.014), (-0.002, -0.030)]
    mid = np.array([0.0, f + 1.1])
    t = []
    R = []
    pts = [np.array(q) for q in ring]
    for k, q in enumerate(pts):
        d = pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]
        o = np.array([d[1], -d[0]])
        o = o / np.linalg.norm(o)
        if float(o @ (q - mid)) < 0:
            o = -o
        R.append([np.array([*(q + o * a), z - side * b]) for a, b in prof])
    for a, b in zip(R, R[1:]):
        for i in range(len(prof) - 1):
            q = [a[i], a[i + 1], b[i + 1], b[i]]
            g = np.cross(q[1] - q[0], q[2] - q[0])
            m = sum(q) / 4
            want = np.array([0, 0, -side]) * (1.0 if i < 4 else 0.0) + (np.array([-m[0], 1.4 - m[1], 0]) if i >= 3 else np.array([m[0], m[1] - 1.4, 0])) * 0.4
            if float(g @ want) < 0:
                q = q[::-1]
            t += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    p.tris("wand", "#4a5155", t, 40)
    return n


# ------------------------------------------------------------------------------------------------ Fahrerraum

def driver_seat(p, x, z, arms=True):
    f = p.sp.floor
    p.turn_("gummi", GUMMI, [(0.0, 0.13), (0.06, 0.12), (0.08, 0.10), (0.12, 0.115), (0.16, 0.095), (0.20, 0.11), (0.24, 0.09), (0.31, 0.10), (0.34, 0.12)], (x, f, z + 0.18), (0, 1, 0), 12)
    p.b("schale", x - 0.23, x + 0.23, f + 0.335, f + 0.395, z - 0.05, z + 0.445, GRAPHIT, 0.02)
    p.b("schale", x - 0.215, x + 0.215, f + 0.380, f + 1.13, z + 0.425, z + 0.475, GRAPHIT, 0.02)
    cushion(p, "stoff_a", lambda u, v, h: np.array([x + u, f + 0.39 + h, z + 0.17 + v]), 0.225, 0.215, 0.085, 1, 0)
    cushion(p, "stoff_a", lambda u, v, h: np.array([x + u, f + 0.79 + v, z + 0.43 - h]), 0.215, 0.315, 0.060, 1, 1)
    cushion(p, "stoff_a", lambda u, v, h: np.array([x + u, f + 1.20 + v, z + 0.455 - h]), 0.13, 0.085, 0.055, 1, 1)
    p.b("schale", x - 0.13, x + 0.13, f + 1.12, f + 1.285, z + 0.450, z + 0.475, GRAPHIT, 0.01)
    if arms:
        for s in (-1, 1):
            p.b("leder", x + s * 0.245, x + s * 0.295, f + 0.60, f + 0.645, z + 0.10, z + 0.40, "#22262a", 0.012)
            p.b("blech", x + s * 0.200, x + s * 0.262, f + 0.57, f + 0.63, z + 0.385, z + 0.445, GRAPHIT, 0.004)


def loft(p, mat, color, prof, x0, x1, z0, f, angle=28):
    """Pult: Seitenriss (z, y) zwischen x0 und x1, geschlossen."""
    q = [np.array(v) for v in prof]
    t = []
    for a, b in zip(q, q[1:] + q[:1]):
        r = [np.array([x0, f + a[1], z0 + a[0]]), np.array([x1, f + a[1], z0 + a[0]]), np.array([x1, f + b[1], z0 + b[0]]), np.array([x0, f + b[1], z0 + b[0]])]
        d = b - a
        n = np.array([-d[1], d[0]])
        ring = Polygon(prof)
        from shapely.geometry import Point
        if ring.contains(Point(*((a + b) / 2 + n / np.linalg.norm(n) * 0.004))):
            n = -n
        if float(np.cross(r[1] - r[0], r[2] - r[0]) @ np.array([0, n[1], n[0]])) < 0:
            r = r[::-1]
        t += [[r[0], r[1], r[2]], [r[0], r[2], r[3]]]
    p.tris(mat, color, t, angle)
    for x, s in ((x0, -1), (x1, 1)):
        p.panel(Polygon(prof), lambda u, v: (x, f + v, z0 + u), (s, 0, 0), mat, color)


def nose_floor(p, skins, x, z1):
    """Boden im Bug: vorn genau an der Unterkante der Verkleidung entlang, hinten bis `z1`; dazu eine Sockelleiste aus Gummi."""
    f = p.sp.floor
    v = np.concatenate([np.concatenate(m["pos"]).reshape(-1, 3) for s in skins for m in s.mats.values()])
    low = v[v[:, 1] < v[:, 1].min() + 0.03]
    front = {}
    for a, _, c in low.astype(float).round(4):
        if c < z1:
            front[a] = min(c, front.get(a, 9.0))
    line = sorted(front.items())
    p.panel(Polygon([(-x + 0.01, z1), *line, (x - 0.01, z1)]).buffer(0.004, join_style=2), lambda a, b: (a, f + 0.001, b), (0, 1, 0), "belag", BODEN_T)
    t = []
    for (xa, za), (xb, zb) in zip(line, line[1:]):
        h = 0.045
        q = [np.array(w) for w in ((xa, f, za + 0.006), (xb, f, zb + 0.006), (xb, f + h, zb + 0.006), (xa, f + h, za + 0.006), (xb, f + h, zb - 0.01), (xa, f + h, za - 0.01))]
        t += [[q[1], q[0], q[3]], [q[1], q[3], q[2]], [q[2], q[3], q[5]], [q[2], q[5], q[4]]]
    for i, r in enumerate(t):                                                 # nach innen (zum Heck) bzw. nach oben gerichtet
        n = np.cross(r[1] - r[0], r[2] - r[0])
        if n[2] + n[1] < 0:
            t[i] = r[::-1]
    p.tris("gummi", GUMMI, t, 40)


def nose_ceiling(p, skins, z1):
    """Decke im Bug bis an die Verkleidung (deren Schnitt auf Deckenhöhe), hinten bis `z1`."""
    y = p.sp.ceil
    cut = []
    for s in skins:
        for m in s.mats.values():
            for tri in np.concatenate(m["pos"]).reshape(-1, 3, 3).astype(float):
                for a, b in ((0, 1), (1, 2), (2, 0)):
                    da, db = tri[a][1] - y, tri[b][1] - y
                    if da * db < 0:
                        q = tri[a] + (tri[b] - tri[a]) * da / (da - db)
                        cut.append((round(q[0], 3), q[2]))
    front = {}
    for a, c in cut:
        front[a] = min(c, front.get(a, 9.0))
    line = [w for w in sorted(front.items()) if w[1] < z1]
    q = Polygon([(line[0][0], z1), *line, (line[-1][0], z1)]).buffer(0.004, join_style=2)
    p.panel(q, lambda a, b: (a, y - 0.001, b), (0, -1, 0), "wand", "#3a4247")


def tram_cabin(p, zp, zseat, z0, skins, zs):
    """Trennwand mit Tür, Fenstern und Aushängen, dahinter Pult, Bildschirme, Fahrhebel, Sitz."""
    sp = p.sp
    x, f, c = sp.inner, sp.floor, sp.ceil
    top = c + 0.004
    door_ = rounded([(-0.33, f + 0.98), (0.37, f + 0.98), (0.37, f + 1.72), (-0.33, f + 1.72)], 0.05)
    left = rounded([(-x + 0.06, f + 0.98), (-0.42, f + 0.98), (-0.42, f + 1.72), (-x + 0.06, f + 1.72)], 0.05)
    right = rounded([(0.46, f + 0.98), (x - 0.06, f + 0.98), (x - 0.06, f + 1.72), (0.46, f + 1.72)], 0.05)
    full = rect(-x, f, x, top)
    leaf = rounded([(-0.375, f + 0.02), (0.415, f + 0.02), (0.415, f + 1.775), (-0.375, f + 1.775)], 0.03)
    for col, reg, off in ((WAND, full.difference(leaf), 0.0), ("#cfd3d1", leaf, 0.006)):
        q = reg.difference(door_).difference(left).difference(right)
        p.panel(q, lambda u, v: (u, v, zp + off), (0, 0, 1), "wand", col)
        p.tint = True
        p.panel(q, lambda u, v: (u, v, zp - 0.006), (0, 0, -1), "wand", "#3a4044")
        p.tint = False
    edge = leaf.exterior.buffer(0.007)
    p.panel(edge.difference(rect(-1, f - 1, 1, f + 0.02)), lambda u, v: (u, v, zp + 0.0066), (0, 0, 1), "gummi", GUMMI, 9)
    p.b("gummi", -0.385, 0.425, f, f + 0.020, zp, zp + 0.012, GUMMI, 0.003, 0)
    for g, off in ((door_, 0.006), (left, 0.0), (right, 0.0)):                 # Gummi um die Scheiben
        ring3(p, g, zp + off, 1)
    for y in (f + 0.30, f + 1.05, f + 1.62):                                   # Bänder
        p.turn_("alu", ALU, [(0.0, 0.0), (0.0, 0.010), (0.07, 0.010), (0.07, 0.0)], (-0.378, y, zp + 0.014), (0, 1, 0), 8)
    p.b("alu", 0.330, 0.366, f + 0.82, f + 0.95, zp + 0.005, zp + 0.012, ALU, 0.004)                    # Drückergarnitur
    p.turn_("chrom", STAHL, [(0.0, 0.0085), (0.034, 0.0085), (0.036, 0.0)], (0.348, f + 0.915, zp + 0.011), (0, 0, 1), 8)
    p.bar([(0.348, f + 0.915, zp + 0.040), (0.240, f + 0.915, zp + 0.042)], 0.0085, "chrom", STAHL, 8)
    p.turn_("chrom", STAHL, [(0.0, 0.010), (0.004, 0.009), (0.004, 0.0)], (0.348, f + 0.852, zp + 0.011), (0, 0, 1), 8)
    p.sign("nicht_sprechen", (0.02, f + 0.90, zp + 0.006), (0.50, 0.070), 0)
    p.sign("fahrplan", (-0.72, f + 0.61, zp), (0.42, 0.60), 0, 0, ALU)
    p.sign("preise", (0.76, f + 0.61, zp), (0.42, 0.60), 0, 0, ALU)
    p.sign("nummer_bahn", (0.98, f + 1.87, zp), (0.15, 0.06), 0)
    p.sign("kamera", (-0.98, f + 1.87, zp), (0.09, 0.09), 0)
    p.sign("schild_plaetze", (-0.80, f + 1.87, zp), (0.18, 0.068), 0)
    # Anzeige „nächster Halt“: Gehäuse mit Blende; die Schrift setzt transit_vehicle.gd 1 cm davor
    p.b("schale", -0.68, 0.68, f + 1.80, f + 2.06, zp - 0.002, zp + 0.046, "#1f2325", 0.012)
    p.b("lack", -0.645, 0.645, f + 1.835, f + 2.025, zp + 0.040, zp + 0.049, "#050607", 0.003)
    # ------------- Fahrerraum
    p.tint = True
    for s in skins:
        p.skin("wand", PULT, s, True)
    nose_floor(p, skins, x, zp)
    nose_ceiling(p, skins, zs + 0.004)
    prof = [(0.36, 0.0), (0.62, 0.0), (0.66, 0.50), (0.86, 0.60), (0.895, 0.645), (0.885, 0.685), (0.62, 0.745), (0.545, 0.905), (0.44, 0.925), (0.36, 0.80)]
    loft(p, "wand", PULT, prof, -0.95, 0.95, z0, f)
    p.b("alu", -0.95, 0.95, f + 0.625, f + 0.665, z0 + 0.880, z0 + 0.902, "#70777a", 0.006, 0)
    tl = math.degrees(math.atan2(0.62 - 0.545, 0.905 - 0.745))
    tn = rot(0, -tl)
    for i, cell in enumerate(("pult_tueren", "pult_tacho", "pult_plan")):
        cc = np.array([-0.32 + i * 0.30, f + 0.832, z0 + 0.580])
        n = tn @ np.array([0, 0, 1.0])
        p.rbox("schale", cc + n * 0.006, (0.270, 0.172, 0.024), "#141718", n=0, turn=tn)
        p.glow = 0.9
        p.label(cell, cc + n * 0.0195, (0.244, 0.146), turn=tn)
        p.glow = 0.0
    slope = math.degrees(math.atan2(0.745 - 0.685, 0.885 - 0.62))
    tn = rot(0, -90 + slope)
    n = tn @ np.array([0, 0, 1.0])
    for xx, w in ((-0.62, 0.34), (0.0, 0.34)):
        p.label("pult_tasten", np.array([xx, f + 0.717, z0 + 0.745]) + n * 0.002, (w, w * 0.5), turn=tn)
    lev = np.array([0.42, f + 0.712, z0 + 0.76])
    p.b("schale", 0.36, 0.48, f + 0.700, f + 0.728, z0 + 0.67, z0 + 0.85, "#16191a", 0.006)
    p.bar([lev, lev + (0, 0.085, -0.02)], 0.009, "chrom", STAHL, 8)
    p.b("lack", 0.375, 0.465, f + 0.785, f + 0.820, z0 + 0.720, z0 + 0.765, ROT, 0.012)
    p.b("schale", 0.60, 0.66, f + 0.705, f + 0.745, z0 + 0.64, z0 + 0.82, "#16191a", 0.010)                # Funkhörer
    p.bar([(0.63, f + 0.72, z0 + 0.64), (0.70, f + 0.70, z0 + 0.62), (0.78, f + 0.715, z0 + 0.66), (0.82, f + 0.70, z0 + 0.72)], 0.005, "gummi", GUMMI, 5)
    driver_seat(p, 0.0, zseat)
    p.b("stoff_fein", -0.80, 0.80, c - 0.24, c + 0.003, z0 + 0.93, z0 + 0.945, "#3e4a4f", 0.004)             # Rollo
    p.bar([(-0.82, c - 0.24, z0 + 0.937), (0.82, c - 0.24, z0 + 0.937)], 0.010, "alu", ALU, 6)
    p.tint = False


def ring3(p, poly, z, d):
    """Gummiprofil um eine Scheibe in einer Querwand."""
    o, i, m = poly.buffer(0.012), poly.buffer(-0.010), poly
    p.panel(o.difference(m), lambda u, v: (u, v, z + d * 0.004), (0, 0, d), "gummi", GUMMI, 9)
    p.panel(m.buffer(0.008).difference(i), lambda u, v: (u, v, z + d * 0.002), (0, 0, d), "gummi", "#2a2d2f", 9)


def bus_inside(p, z0, ze, zn, doors, axles, skins, zs):
    sp = p.sp
    x, f, c = sp.inner, sp.floor, sp.ceil
    w = sp.door_w / 2
    d1, d2, d3 = doors
    pz, pb, zi = z0 + 10.75, 0.42, ze - 0.34
    # Heck: Podest mit Stufenkante, Rückwand, dunkle Scheibe
    p.panel(rect(-x, pz + 0.05, x, zi), lambda u, v: (u, f + pb, v), (0, 1, 0), "belag", BODEN)
    p.panel(rect(-x, f, x, f + pb - 0.03), lambda u, v: (u, v, pz), (0, 0, -1), "belag", BODEN)
    p.b("alu", -x, x, f + pb - 0.045, f + pb + 0.003, pz - 0.006, pz + 0.055, ALU, 0.006, 0)
    p.b("lack", -x, x, f + pb - 0.044, f + pb + 0.0045, pz - 0.0075, pz + 0.022, KANTE, 0.005, 0)
    back = rounded([(-0.9, 1.50), (0.9, 1.50), (0.9, 2.2), (-0.9, 2.2)], 0.08)
    p.panel(rect(-x, f, x, c).difference(back), lambda u, v: (u, v, zi), (0, 0, -1), "wand", WAND)
    p.panel(back, lambda u, v: (u, v, zi - 0.002), (0, 0, -1), "lack", "#0b0f12")
    p.panel(back.buffer(0.014).difference(back.buffer(-0.012)), lambda u, v: (u, v, zi - 0.006), (0, 0, -1), "gummi", GUMMI, 9)
    p.b("wand", -x, x, f + pb, f + pb + 0.392, zi - 0.10, zi - 0.001, "#70787c", 0.01, 0)
    p.b("wand", -x + 0.01, x - 0.01, f + pb, f + pb + 0.389, zi - 0.46, zi - 0.10, "#5d656a", 0.012, 0)          # Kasten unter der Bank
    # Radkästen: oben weich gerundet, Belag oben
    for a in axles:
        for side in (-1, 1):
            xk, h, l = x - 0.44, f + 0.70, 0.62
            r = 0.07
            prof = [(x + 0.001, h), (xk + r, h)] + [(xk + r - r * math.sin(q), h - r + r * math.cos(q)) for q in (math.pi / 8, math.pi / 4, math.pi * 3 / 8)] + [(xk, h - r), (xk, f)]
            p.rail_("schale", "#79828a", side, prof, a - l, a + l)
            p.b("alu", side * (xk - 0.001), side * (xk + 0.012), f + 0.001, f + 0.05, a - l - 0.001, a + l + 0.001, "#8f9599", 0.003, 2)
            p.panel(rect(a - l + 0.05, xk + r + 0.02, a + l - 0.05, x - 0.03), lambda u, v: (side * v, h + 0.0015, u), (0, 1, 0), "gummi", "#3a4044")
    bin_(p, -(x - 0.16), f + 0.875, axles[0] + 0.30, (0, 0, -1))
    # Fahrerplatz
    p.tint = True
    for s in skins:
        p.skin("wand", PULT, s, True)
    p.tint = False
    zp, xd = z0 + 2.02, -0.30
    low = rect(-x, f, xd, f + 1.25)
    p.panel(low, lambda u, v: (u, v, zp + 0.012), (0, 0, 1), "wand", "#aeb4b4")
    p.panel(low, lambda u, v: (u, v, zp - 0.012), (0, 0, -1), "wand", "#565e63")
    p.b("alu", -x, xd, f + 1.236, f + 1.262, zp - 0.016, zp + 0.016, ALU, 0.004, 0)
    p.b("alu", -x, xd, f + 1.885, f + 1.910, zp - 0.012, zp + 0.012, ALU, 0.004, 0)
    p.b("gummi", -x, -x + 0.02, f + 1.26, f + 1.89, zp - 0.010, zp + 0.010, GUMMI, 0.003, 1)
    p.sign("preise", (-0.52, f + 0.78, zp + 0.012), (0.36, 0.515), 0, 0, ALU)
    p.sign("hinweis", (-0.95, f + 0.78, zp + 0.012), (0.36, 0.515), 0, 0, ALU)
    p.b("wand", xd - 0.045, xd, f, f + 0.95, z0 + 0.95, zp - 0.012, "#565e63", 0.008)
    p.b("alu", xd - 0.050, xd + 0.004, f + 0.94, f + 0.965, z0 + 0.95, zp - 0.012, ALU, 0.006)
    p.b("chrom", xd, xd + 0.018, f + 0.70, f + 0.72, z0 + 1.10, z0 + 1.24, STAHL, 0.006)
    p.sign("nummer_bus", (xd, f + 0.50, z0 + 1.60), (0.16, 0.064), 90)
    # Zahltisch mit Drucker und Münzschale
    p.b("lackholz", -1.12, xd + 0.05, f + 0.955, f + 0.995, z0 + 0.62, z0 + 0.98, "#2f3437", 0.012)
    p.b("schale", -0.66, -0.34, f + 0.994, f + 1.17, z0 + 0.64, z0 + 0.82, "#3b4246", 0.018)
    p.sign("kasse", (-0.50, f + 1.095, z0 + 0.82), (0.24, 0.115), 0, 0.9)
    p.b("chrom", -0.62, -0.38, f + 0.993, f + 1.004, z0 + 0.850, z0 + 0.965, STAHL, 0.005)
    p.b("matt", -0.585, -0.415, f + 1.0035, f + 1.0052, z0 + 0.870, z0 + 0.945, "#3a3f42", 0)
    # Pult
    p.tint = True
    prof = [(0.25, 0.0), (0.46, 0.0), (0.50, 0.60), (0.60, 0.685), (0.615, 0.72), (0.595, 0.755), (0.46, 0.80), (0.42, 0.925), (0.34, 0.935), (0.25, 0.76)]
    loft(p, "wand", PULT, prof, -1.12, -0.32, z0, f)
    loft(p, "wand", PULT, [(0.25, 0.0), (0.46, 0.0), (0.48, 0.66), (0.46, 0.69), (0.25, 0.72)], -0.32, 0.2, z0, f)
    tl = math.degrees(math.atan2(0.46 - 0.42, 0.925 - 0.80))
    tn = rot(0, -tl)
    n = tn @ np.array([0, 0, 1.0])
    p.glow = 0.8
    p.label("pult_bus", np.array([-0.72, f + 0.862, z0 + 0.440]) + n * 0.003, (0.36, 0.1125), turn=tn)
    p.glow = 0.0
    p.label("pult_tasten", np.array([-1.01, f + 0.862, z0 + 0.440]) + n * 0.003, (0.19, 0.095), turn=tn)
    p.label("pult_tasten", np.array([-0.43, f + 0.862, z0 + 0.440]) + n * 0.003, (0.19, 0.095), turn=tn)
    cc = np.array([-0.72, f + 0.88, z0 + 0.72])
    u, v = np.array([1.0, 0, 0]), np.array([0, 0.35, 0.93])
    ring = [cc + 0.23 * (math.cos(2 * math.pi * k / 20) * u + math.sin(2 * math.pi * k / 20) * v) for k in range(21)]
    p.bar(ring, 0.0155, "leder", "#17191a", 8, False)
    for a in (0.15, math.pi - 0.15, math.pi * 1.5):
        p.bar([cc - (0, 0.015, 0.0), cc + 0.226 * (math.cos(a) * u + math.sin(a) * v)], 0.011, "schale", "#22262a", 6, False)
    p.turn_("schale", "#22262a", [(-0.035, 0.05), (0.010, 0.068), (0.020, 0.055), (0.024, 0.0)], cc, np.cross(v, u) * (1 if np.cross(v, u)[1] > 0 else -1), 12)
    p.bar([cc - (0, 0.02, 0), (-0.72, f + 0.55, z0 + 0.52)], 0.034, "schale", "#22262a", 8, False)
    driver_seat(p, -0.72, z0 + 1.12, False)
    p.b("stoff_fein", -1.05, -0.35, c - 0.20, c + 0.003, z0 + 0.66, z0 + 0.675, "#3e4a4f", 0.004)
    p.tint = False
    nose_floor(p, skins, x, zn)
    nose_ceiling(p, skins, zs + 0.004)
    # Anzeige „nächster Halt“
    p.b("schale", -0.54, 0.54, c - 0.275, c + 0.002, z0 + 2.085, z0 + 2.155, "#1f2325", 0.012)
    p.b("lack", -0.505, 0.505, c - 0.235, c - 0.045, z0 + 2.150, z0 + 2.161, "#050607", 0.003)


# ------------------------------------------------------------------------------------------------ Zusammenbau

def build(name, sp, log, lift, bus=False):
    p = In(name, sp, lift)
    by = {}
    for what, *data in log:
        by.setdefault(what, []).append(data)
    skins = [d[0] for d in by.get("skin", [])]
    doors = sorted({(a, b) for _, a, b in by.get("door", [])})
    rails = [(x, a, b) for x, a, b, _ in by.get("rail", [])]
    f, xi = sp.floor, sp.inner
    z_poles = {}
    for x, z, _ in by.get("pole", []):
        z_poles.setdefault(x > 0, []).append(z)
    for side, z0, z1, wins, arch in by.get("wall", []):
        wall(p, side, z0, z1, wins, arch, doors)
    for k, (side, a, b) in enumerate(by.get("door", [])):
        door(p, side, a, b, k, None if bus else "linienplan")
    (z0, z1), = by["shell"]
    holes = []
    if bus:
        b0, be, zn, _, axles = by["bus"][0]
        z1 = b0 + 10.75
        for a in axles:
            for s in (-1, 1):
                holes.append(rect(min(s * (xi - 0.44), s * xi), a - 0.62, max(s * (xi - 0.44), s * xi), a + 0.62))
    # Werbung: in den Lücken zwischen den Türen
    ads, names = [], ["ad_kaffee", "ad_kluengel", "ad_wasser", "ad_kiosk"]
    k = 0
    for side in (-1, 1):
        k = (0 if side < 0 else 2) + (len(name) % 2)
        z = z0 + 0.75
        while z < z1 - 0.6:
            if all(z + 0.62 < a or z - 0.62 > b for s, a, b in by.get("door", []) if s == side) and not (bus and z < b0 + 2.6):
                ads.append((side, z, names[k % 4]))
                k += 1
                z += 1.42
            else:
                z += 0.1
    zc0 = by["cabin"][0][0] if "cabin" in by else z0
    shell(p, z0, z1, doors, [a for a in ads if a[1] - 0.6 > zc0], holes)
    if bus:                                                                   # Decke und Wand über dem Podest
        shell_top(p, z1, be - 0.34)
    if "cabin" in by:
        zp, zseat, zz = by["cabin"][0]
        tram_cabin(p, zp, zseat, zz, skins, z0)
    if bus:
        bus_inside(p, b0, be, zn, doors, axles, skins, z0)
    for x, z, facing, red, base in by.get("seat", []):
        seat(p, x, z, facing, "stoff_b" if red else "stoff_a", base)
    for side, xw, xe, z, facing, base in by.get("row", []):
        seat_row(p, side, xw, xe, z, facing, base)
    for x, z, button in by.get("pole", []):
        pole(p, x, z, button, rails)
    for x, a, b, straps in by.get("rail", []):
        rail(p, x, a, b, straps, z_poles.get(x > 0, []))
    for side, z, reach in by.get("screen", []):
        screen(p, side, z, reach)
    for side, a, b in by.get("lean", []):
        lean(p, side, a, b, "wagenplatz")
    for x, z, d in by.get("validator", []):
        validator(p, x, z, d)
    for z, side in by.get("ring", []):
        portal(p, z, side)
    (extras_bus if bus else extras_mid if "cabin" not in by else extras_cab)(p, by, doors)
    return p


def shell_top(p, z0, z1):
    """Decke, Rundung und Wandstreifen über der Rückbank des Busses (der Boden dort ist das Podest)."""
    sp = p.sp
    keep = p.panel

    def no_floor(poly, at, normal, mat, color, cell=0.34):
        if normal != (0, 1, 0):
            keep(poly, at, normal, mat, color, cell)
    p.panel = no_floor
    shell(p, z0, z1, [], [])
    del p.panel


def extras_cab(p, by, doors):
    """Kleinteile im langen Wagenteil der Bahn."""
    f, xi = p.sp.floor, p.sp.inner
    (a1, b1), (a2, b2) = doors
    zr = by["ring"][0][0]
    for side in (-1, 1):
        wins = sorted(w for s, _, _, ws, _ in by["wall"] if s == side for w in ws)
        gap = [(b + c) / 2 for (_, b), (c, _) in zip(wins, wins[1:]) if c - b < 0.3]
        hammer(p, side, gap[-1], f + 1.36)
        emergency(p, side, b1 + 0.040 + 0.052)
        emergency(p, side, b2 + 0.040 + 0.052)
        p.sign("vorrang", (side * xi, f + 1.32, gap[0]), (0.11, 0.11), -90 * side)
        for z, cell in ((a1 - 0.095, "tuerhand"), (a2 - 0.095, "tuerhand")):
            p.sign(cell, (side * xi, f + 1.62, z), (0.095, 0.095), -90 * side)
    intercom(p, -1, b2 + 0.10)
    # Felder neben dem Durchgang: links Löscher und Verbote, rechts Mülleimer und Aushang
    p.sign("hinweis", (1.185, f + 1.42, zr), (0.265, 0.378), 180, 0, ALU)
    bin_(p, 1.19, f + 0.62, zr, (0, 0, -1))
    p.sign("konzert", (-1.185, f + 1.42, zr), (0.265, 0.378), 180, 0, ALU)
    p.sign("loescher", (-1.19, f + 1.10, zr), (0.10, 0.10), 180)
    extinguisher(p, -1.19, f + 0.42, zr - 0.058)
    p.sign("kein_rauch", (1.26, f + 1.10, zr), (0.10, 0.10), 180)
    p.sign("kein_essen", (1.12, f + 1.10, zr), (0.10, 0.10), 180)


def extinguisher(p, x, y, z):
    p.turn_("lack", "#c0231f", [(0.0, 0.0), (0.0, 0.045), (0.008, 0.050), (0.36, 0.050), (0.40, 0.040), (0.425, 0.022), (0.44, 0.020)], (x, y, z), (0, 1, 0), 16)
    p.turn_("messing", "#c9a24a", [(0.0, 0.018), (0.03, 0.018), (0.032, 0.0)], (x, y + 0.44, z), (0, 1, 0), 8)
    p.b("matt", x - 0.012, x + 0.012, y + 0.465, y + 0.482, z - 0.050, z + 0.02, "#17191a", 0.003)
    p.bar([(x + 0.018, y + 0.455, z), (x + 0.055, y + 0.44, z - 0.01), (x + 0.070, y + 0.36, z - 0.012), (x + 0.068, y + 0.16, z - 0.012)], 0.008, "gummi", GUMMI, 6)
    for yy in (0.10, 0.32):
        p.turn_("blech", GRAPHIT, [(0.0, 0.0505), (0.0, 0.0525), (0.022, 0.0525), (0.022, 0.0505)], (x, y + yy, z), (0, 1, 0), 16)
        p.b("blech", x - 0.03, x + 0.03, y + yy, y + yy + 0.022, z + 0.044, z + 0.060, GRAPHIT, 0)


def extras_mid(p, by, doors):
    f, xi = p.sp.floor, p.sp.inner
    for side in (-1, 1):
        x = side * xi
        p.b("lackholz", x, x - side * 0.13, f + 0.700, f + 0.722, -0.21, 0.21, "#8a6a48", 0.008)          # Ablage unter dem Fenster
        for z in (-0.15, 0.15):
            p.b("blech", x, x - side * 0.11, f + 0.655, f + 0.701, z - 0.006, z + 0.006, GRAPHIT, 0)
        bin_(p, x, f + 0.48, 0.0, (-side, 0, 0))
        p.sign("konzert" if side > 0 else "fahrplan", (x, f + 1.36, -0.80), (0.27, 0.386), -90 * side, 0, ALU)
        hammer(p, side, 0.52, f + 1.36)


def extras_bus(p, by, doors):
    f, xi = p.sp.floor, p.sp.inner
    z0 = by["bus"][0][0]
    for a, b in doors[1:]:
        emergency(p, 1, b + 0.040 + 0.052)
    # Schilder auf dem Streifen über den Fenstern bzw. unter der Fensterkante
    y = f + 0.52
    for side, z, cell in ((-1, z0 + 5.05, "vorrang"), (1, z0 + 3.62, "vorrang")):
        p.sign(cell, (side * xi, y, z), (0.12, 0.12), -90 * side)
    p.sign("schild_plaetze_bus", (-xi, f + 0.52, z0 + 2.09 + 1.45), (0.17, 0.064), 90)


def bellows(sp, lift, half):
    """Gelenk von innen: Wellenbalg um den Durchgang, Bodenplatte aus Riffelblech mit Kämmen. Knickt im Shader wie die Außenhaut."""
    p = In("Innen", sp, lift)
    p.split = 0.0
    f = sp.floor
    w, h, r = HOLE
    ring = [(w, f)] + [(w, f + (h - r - f) * k / 5) for k in range(1, 6)] + [(w - r + r * math.cos(a), h - r + r * math.sin(a)) for a in (math.pi / 6, math.pi / 3)]
    ring += [(w - r, h)] + [(w * 0.45, h)]
    ring = ring + [(-u, v) for u, v in ring[::-1]]
    L = half
    folds = 6
    n = folds * 4
    mid = np.array([0.0, f + 1.1])
    P, T = [], []
    pts = [np.array(q) for q in ring]
    nor = []
    for k, q in enumerate(pts):
        d = pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]
        o = np.array([d[1], -d[0]]) / np.linalg.norm(d)
        nor.append(o if float(o @ (q - mid)) > 0 else -o)
    for i in range(n + 1):
        t = i / n
        wave = 0.5 - 0.5 * math.cos(2 * math.pi * folds * t)
        for q, o in zip(pts, nor):
            v = q + o * (0.010 + 0.050 * wave)
            P.append((v[0], v[1], -L + 2 * L * t))
    m = len(pts)
    tri = []
    for i in range(n):
        for k in range(m - 1):
            a = i * m + k
            q = [np.array(P[a]), np.array(P[a + 1]), np.array(P[a + m + 1]), np.array(P[a + m])]
            c = sum(q) / 4
            if float(np.cross(q[1] - q[0], q[2] - q[0]) @ np.array([-c[0], 1.4 - c[1], 0])) < 0:
                q = q[::-1]
            tri += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    p.tris("balg", "#80868a", tri, 80)
    # Bodenplatte
    lay, u0, v0, uw, vh = shopkit.SHEET.rect("riffel")
    nx, nz = 6, 4
    for i in range(nx):
        for k in range(nz):
            a, b = -0.96 + 1.92 * i / nx, -0.96 + 1.92 * (i + 1) / nx
            c, d = -L + 0.03 + (2 * L - 0.06) * k / nz, -L + 0.03 + (2 * L - 0.06) * (k + 1) / nz
            su = [(u0 + uw * s, v0 + vh * t) for s, t in ((0, 0), (0.86, 0), (0.86, 0.47), (0, 0.47))]
            p.add("bild", [(a, f + 0.004, c), (b, f + 0.004, c), (b, f + 0.004, d), (a, f + 0.004, d)], [(0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], "#c9cdd0", uv=su, layer=lay)
    for s in (-1, 1):
        p.b("alu", -0.965, 0.965, f - 0.004, f + 0.0065, s * (L - 0.036), s * (L + 0.012), KANTE, 0.003, 0)
    p.b("matt", -1.05, 1.05, f - 0.03, f - 0.002, -L, L, "#101213", 0)
    return p


# So viel Licht bleibt im dunkelsten Winkel, je Oberfläche (Feld): große helle Wände nur sanft, Stangen fast gar nicht
KEEP = {MATS["wand"][0]: 0.60, MATS["blech"][0]: 0.78}


def occlude(p, fest):
    """Verdeckung je Ecke wie im Laden-Baukasten, aber weich: Die Strahlen starten auf einem Ring von 6 cm um die Ecke und 1,2 cm vor der
    Fläche. Sonst zeichnet jede Leiste und jeder Fensterrand einen Stern in die Wand."""
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    pos, nrm, tri, col, _, uv2 = fest
    reach = p.ao
    ray = RayMeshIntersector(trimesh.Trimesh(pos, tri, process=False))
    n, m = 14, 5
    k = np.arange(n) + 0.5
    r, th = np.sqrt(k / n), math.pi * (1 + 5 ** 0.5) * k
    dirs = np.column_stack([r * np.cos(th), r * np.sin(th), np.sqrt(1 - r * r)])
    up = np.where(np.abs(nrm[:, 1:2]) < 0.9, [[0, 1.0, 0]], [[1.0, 0, 0]])
    t = np.cross(up, nrm)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    b = np.cross(nrm, t)
    feld = uv2[:, 0].astype(int) & 63
    big = np.isin(feld, [MATS["wand"][0], MATS["belag"][0]])
    total = np.zeros(len(pos))
    for q in range(m):
        a = 2 * math.pi * q / m
        d = np.einsum("nk,vki->vni", dirs @ np.array([[math.cos(a), math.sin(a), 0], [-math.sin(a), math.cos(a), 0], [0, 0, 1]]), np.stack([t, b, nrm], axis=1))
        o = pos + nrm * np.where(big, 0.012, 0.0025)[:, None] + (t * math.cos(a) + b * math.sin(a)) * np.where(big, 0.06, 0.0)[:, None]
        o = np.repeat(o, n, axis=0)
        hit, idx, _ = ray.intersects_location(o, d.reshape(-1, 3), multiple_hits=False)
        occ = np.zeros(len(o))
        occ[idx] = np.clip(1 - np.linalg.norm(hit - o[idx], axis=1) / reach, 0, 1) ** 0.8
        total += occ.reshape(-1, n).mean(axis=1)
    a = 1 - total / m
    low = np.full(len(pos), 0.40)
    for f, v in KEEP.items():
        low[feld == f] = v
    col[:, :3] *= np.where(col[:, 3:4] > 0.01, 1.0, (low + (1 - low) * a)[:, None])


def primitives(p):
    """Verdeckung rechnen, freie Kanten kennzeichnen, runden: eine Fläche für den GLB-Schreiber."""
    from glb import Material
    meshes = {"fest": p.merged()["fest"]}
    if p.split:
        meshes["fest"] = shopkit._split(meshes["fest"], p.split)
    shopkit._edges(meshes)
    occlude(p, meshes["fest"])
    v = meshes["fest"]
    return [shopkit._rund(Material("innen"), v[0], v[2], v[1], v[3], v[4], v[5])]
