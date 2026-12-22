#!/usr/bin/env python3
"""Baut alle Pkw, den Transporter und den Minivan (assets/vehicles/<modell>.glb) aus Flächenfunktionen, ohne Blender.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_cars.py [modell …] [--ziel=<Ordner>]
Danach im Editor oder mit `--import` neu einlesen. Maße und Form stehen in `car_specs.py`, die Werkzeuge in `car_kit.py`, die Räder in
`car_wheels.py`. Keine echten Marken, keine Schriftzüge, kein Zufall.

So entsteht ein Auto (vorn ist -Z, y hoch, rechts +X, nur die rechte Hälfte wird gerechnet und gespiegelt):

* **Mantel** `shell(s, v)`: eine glatte Fläche einmal herum (s = Weg im Grundriss von der Mitte vorn bis zur Mitte hinten, v = Höhe, verzerrt
  auf die sieben Reihen aus `rows`). Kotflügel wölben sich nach dem Abstand zum Rad, die Sicke läuft weich aus. Grill,
  Leuchten, Lufteinlässe, Fugen und Radläufe sind Vielecke darin, angegeben als (q, Reihe): q = 0 Mitte, 1 = Ecke, darüber die Seite.
* **Deckel** `deck(x, z)`: Haube, Schulter und Heckklappe; die Kante zum Mantel ist gerundet.
* **Kabine**: Seitenwand `side(z, y)` und Dachfläche `roof(t, x)` (Scheibe, Dach, Heckscheibe in einem Zug), dazwischen eine Rundung.
* **Räder** einzeln (Knoten `Wheel_fl …`), Nabe im Ursprung.

Knoten: "Body", "Far" (grobe Stufe, Räder eingebacken), "Wheel_fl/fr/rl/rr". Material-Namen wie in `CarModels` erwartet: paint, glass
(nur echte Scheiben: `CarDamage` liest daran ab, wo die Haube endet), light_front, light_rear, metal, plastic, gloss (Klavierlack,
Abdeckung der Leuchten), sign. Die Normalen sind gerechnet, der Lack-Shader benutzt sie.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from car_kit import (Curve, LineString, Mesh, Patch, Polygon, box, catmull, facing, lerp, loft, pchip_slopes, plain_box, polys, rbox,  # noqa: E402
                     revolve, rounded, smooth01, tube, unary_union, unit)
from car_wheels import wheel as build_wheel  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets/vehicles"

WHITE = (1.0, 1.0, 1.0)
DARK = (0.022, 0.024, 0.027)        # Kunststoff: Gitter, Lippen, Schweller (linear)
GREY = (0.05, 0.053, 0.058)
BLACK = (0.006, 0.007, 0.008)       # tiefe Öffnungen, Fugen
PIANO = (0.014, 0.015, 0.018)
SILVER = (0.62, 0.64, 0.67)
ANTHRA = (0.10, 0.105, 0.115)
PLATE = (0.80, 0.80, 0.76)
LENS = (0.80, 0.83, 0.88)           # Linsen
DRL = (0.86, 0.89, 0.94)            # Tagfahrlicht
AMBER = (0.60, 0.20, 0.02)          # Blinker
RED = (0.34, 0.006, 0.006)          # Rückleuchten: Grund, helle Bänder, dunkle Felder
RED_LIT = (0.62, 0.02, 0.016)
RED_DARK = (0.10, 0.004, 0.004)
REVERSE = (0.46, 0.47, 0.50)
PLATE_BLUE = (0.01, 0.05, 0.35)

MATS = {
    "glass": Material("glass", (0.045, 0.06, 0.075, 1.0), metallic=0.0, roughness=0.06),
    "plastic": Material("plastic", (1, 1, 1, 1.0), metallic=0.0, roughness=0.6),
    "gloss": Material("gloss", (1, 1, 1, 1.0), metallic=0.0, roughness=0.12),
    "metal": Material("metal", (1, 1, 1, 1.0), metallic=0.8, roughness=0.3),
    "light_front": Material("light_front", (1, 1, 1, 1.0), roughness=0.12, emissive=(1.0, 0.95, 0.8)),
    "light_rear": Material("light_rear", (1, 1, 1, 1.0), roughness=0.15, emissive=(1.0, 0.035, 0.02)),
    "sign": Material("sign", (1.0, 0.86, 0.35, 1.0), roughness=0.6, emissive=(1.0, 0.55, 0.1)),
}

ROWS = 7                            # Unterkante, Lippe, Stoßfänger, Sicke, Licht unten/oben, Schulter
R_LOW, R_LIP, R_MID, R_CREASE, R_L1, R_L2, R_TOP = range(ROWS)
FRONT_X = [0.0, 0.24, 0.47, 0.74, 0.91]      # Stützpunkte der Front als Anteil der halben Breite
DECK_K = [0.0, 0.25, 0.5, 0.74, 0.91, 1.0]   # Stützpunkte der Haubenwölbung quer
SEAM = 0.008                       # Breite der Fugen


class Field:
    """Eine Fläche, auf der Felder nacheinander Platz nehmen; was übrig bleibt, wird Lack."""

    def __init__(self, patch, domain):
        self.patch = patch
        self.rest = domain

    def put(self, region, material, color, off=0.0, walls=None):
        if region.is_empty:
            return region
        r = region.intersection(self.rest)
        if r.is_empty:
            return r
        self.rest = self.rest.difference(r)
        if material is not None:
            self.patch.fill(material, r, color, off)
        if walls:
            wm, wc, axis = walls
            self.patch.walls(wm, r, -off, wc, skip=axis)
        return r

    def finish(self, material, color=None):
        self.patch.fill(material, self.rest.simplify(0.0012), color)


class Car:
    def __init__(self, name, spec, detail=1):
        self.name = name
        self.s = spec
        self.detail = detail
        self.mesh = Mesh()
        self.paint = Material("paint", (*spec.get("color", (0.5, 0.5, 0.5)), 1.0), metallic=0.35, roughness=0.32)
        self.L = spec["length"]
        self.hw = spec["half_width"]
        self.zf, self.zr = spec["axles"]
        self.r = spec["radius"]
        self.arch_r = self.r + spec.get("arch_gap", 0.055)
        self.front_z = -self.L / 2
        self.rear_z = self.L / 2
        self._base_curve()
        self._deck_setup()

    def mat(self, m):
        return self.paint if m == "paint" else MATS["plastic" if m == "gloss" and not self.detail else m]

    def shade(self, p):
        """Lack bekommt eine leichte Verdunkelung nach unten (Verdeckung)."""
        g = 0.62 + 0.38 * float(smooth01((p[1] - 0.12) / 0.5))
        return (g, g, g)

    def add(self, m, tris, color=None, angle=42, mirror=True):
        if color is None:
            t = np.asarray(tris, np.float64).reshape(-1, 3)
            color = np.array([self.shade(p) for p in t]).reshape(-1, 3, 3)
        self.mesh.tris(self.mat(m), tris, color, angle, mirror)

    # ------------------------------------------------------------------ Mantel
    def _base_curve(self):
        s = self.s
        ctl = [(f * self.hw, self.front_z + d) for f, d in zip(FRONT_X, s["front_curve"])]
        pl = [(self.front_z + p[0] if p[0] >= 0 else self.rear_z + p[0], p[1] * self.hw) for p in s["plan"]]
        plan = Curve([p[0] for p in pl], [p[1] for p in pl])
        self.plan_x = plan
        z0, z1 = self.front_z + s["corner_f"], self.rear_z - s["corner_r"]
        n = max(4, int(round((z1 - z0) / 0.35)))
        ctl += [(plan(z), z) for z in np.linspace(z0, z1, n + 1)]
        ctl += [(f * self.hw, self.rear_z - d) for f, d in zip(FRONT_X[::-1], s["rear_curve"][::-1])]
        pts = catmull(ctl, 24)
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        self.S = float(ln[-1])
        ds = np.linspace(0, self.S, 900)
        x, z = np.interp(ds, ln, pts[:, 0]), np.interp(ds, ln, pts[:, 1])
        t = np.stack([np.gradient(x, ds), np.gradient(z, ds)], axis=1)
        for _ in range(8):                          # Grundriss-Normalen etwas glätten
            t[1:-1] = (t[:-2] + 2 * t[1:-1] + t[2:]) / 4
        t[0], t[-1] = (1, 0), (-1, 0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        self.ds, self.bx, self.bz = ds, x, z
        self.nx, self.nz = t[:, 1].copy(), -t[:, 0]
        self.s_front = float(np.interp(z0, z, ds))
        self.s_rear = float(np.interp(z1, z, ds))
        # Höhen und Rücksprünge der Reihen an jeder Stelle
        rw = s["rows"]
        zs = [self.front_z, self.front_z + s.get("nose", 0.45), self.zf + self.arch_r + 0.1, self.zr - self.arch_r - 0.1,
              self.rear_z - s.get("tail", 0.35), self.rear_z]
        tab = np.array([rw[k] for k in ("front", "corner", "mid_f", "mid_r", "tail", "rear")])
        self.row_curve = Curve(zs, tab)
        yr = np.array([self.row_curve(q) for q in z])
        wz = self.nz ** 2
        f = x / self.hw
        for side, key in ((self.nz < 0, "light_slant_f"), (self.nz > 0, "light_slant_r")):
            sl = s.get(key, 0.0) * f * f * wz * side
            yr[:, R_CREASE] += sl
            yr[:, R_L1] += sl * 0.9
            yr[:, R_L2] += sl * 0.75
        self.yr = yr
        front = np.array(s["inset_front"])[None] * ((self.nz < 0) * wz)[:, None] + np.array(s["inset_rear"])[None] * ((self.nz >= 0) * wz)[:, None]
        self.ir = front + np.array(s["inset_side"])[None] * (1 - wz)[:, None]
        self.vref = (tab[2] + tab[3]) / 2
        self.v_top = self.vref[R_TOP] - 0.045

    def _coef(self, i):
        """Formtreue Kurven des Rücksprungs über die Höhe, an Schweller und Sicke gebrochen."""
        if not hasattr(self, "_slopes"):
            self._slopes = {}
        if i not in self._slopes:
            y, d = self.yr[i], self.ir[i]
            self._slopes[i] = [(a, b, pchip_slopes(y[a:b + 1], d[a:b + 1])) for a, b in ((R_LOW, R_LIP), (R_LIP, R_CREASE), (R_CREASE, R_TOP))]
        return self._slopes[i]

    def _inset(self, i, y):
        yr, dr = self.yr[i], self.ir[i]
        seg = self._coef(i)
        a, b, m = seg[0] if y < yr[R_LIP] else (seg[1] if y < yr[R_CREASE] else seg[2])
        from car_kit import hermite
        return hermite(yr[a:b + 1], dr[a:b + 1], m, y)

    def fender(self, z, y):
        """0..1: wie weit der Kotflügel an dieser Stelle heraussteht."""
        best = 0.0
        for hub in (self.zf, self.zr):
            rr = math.hypot(z - hub, max(y - self.r, 0.0)) - self.arch_r
            best = max(best, 1.0 - float(smooth01((rr - 0.02) / self.s.get("flare_reach", 0.22))))
        return best

    def shell(self, s, v):
        g = min(max(s / self.S, 0.0), 1.0) * (len(self.ds) - 1)
        i = min(int(g), len(self.ds) - 2)
        t = g - i
        x, z = lerp(self.bx[i], self.bx[i + 1], t), lerp(self.bz[i], self.bz[i + 1], t)
        nx, nz = lerp(self.nx[i], self.nx[i + 1], t), lerp(self.nz[i], self.nz[i + 1], t)
        if s < 0:                                   # knapp über die Mitte hinaus: gespiegelt weiter (für die Ableitung)
            q = self.shell(-s, v)
            return np.array([-q[0], q[1], q[2]])
        if s > self.S:
            q = self.shell(2 * self.S - s, v)
            return np.array([-q[0], q[1], q[2]])
        yr = lerp(self.yr[i], self.yr[i + 1], t)
        y = float(np.interp(v, self.vref, yr))
        if v > self.vref[-1]:
            y = yr[-1] + (v - self.vref[-1])
        elif v < self.vref[0]:
            y = yr[0] + (v - self.vref[0])
        d = lerp(self._inset(i, y), self._inset(i + 1, y), t)
        w = self.fender(z, y) * nx * nx
        off = self.s["flare"] * w - lerp(d, min(d, 0.004), w)
        return np.array([x + nx * off, y, z + nz * off])

    def s_z(self, z):
        return float(np.interp(z, self.bz, self.ds))

    def v_y(self, s, y):
        i = min(int(s / self.S * (len(self.ds) - 1)), len(self.ds) - 1)
        yr = self.yr[i]
        if y < yr[0]:
            return self.vref[0] + (y - yr[0])
        return float(np.interp(y, yr, self.vref))

    def v_row(self, r):
        return float(np.interp(r, range(ROWS), self.vref))

    def qr(self, pts, back=False):
        """(q, Reihe) -> (s, v); q = 0 in der Mitte, 1 an der Ecke, darüber auf der Seite (1 = Ecke, 2 = 0,5 m weiter)."""
        out = []
        for q, r in pts:
            if back:
                s = self.S - (q * (self.S - self.s_rear) if q <= 1 else (self.S - self.s_rear) + (q - 1) * 0.5)
            else:
                s = q * self.s_front if q <= 1 else self.s_front + (q - 1) * 0.5
            out.append((s, self.v_row(r)))
        return out

    def zr_pts(self, pts):
        """(z, Reihe) auf der Seite -> (s, v)."""
        return [(self.s_z(z), self.v_row(r)) for z, r in pts]

    # ------------------------------------------------------------------ Deckel
    def _deck_setup(self):
        s = self.s
        zc = np.linspace(self.front_z, self.rear_z, 160)
        z0, z1 = self.front_z + s["corner_f"], self.rear_z - s["corner_r"]
        self.v_edge = self.vref[R_TOP]
        ws = [self.shell(self.s_z(min(max(z, z0), z1)), self.v_edge)[0] for z in zc]
        self.w_curve = Curve(zc, ws)
        roof = s["roof"]
        self.z_cowl, self.z_tail = roof[0][0], roof[-1][0]
        k = [self.front_z, self.front_z + 0.5, max(self.z_cowl, self.front_z + 0.55), min(self.z_tail, self.rear_z - 0.05), self.rear_z]
        self.crown = Curve(k, [0.0, s["crown"] * 0.8, s["crown"], s["crown"] * 0.7, 0.0])
        self.hood_k = Curve(DECK_K, s.get("deck_profile", [1.0, 1.0, 0.94, 1.04, 0.46, 0.0]))
        self.top_edge = lambda z: float(self.row_curve(min(max(z, self.front_z), self.rear_z))[R_TOP])

    def deck_y(self, x, z):
        k = abs(x) / max(self.w_curve(z), 0.05)
        return self.top_edge(z) + max(float(self.crown(z)), 0.0) * float(self.hood_k(min(k, 1.0)))

    def deck(self, x, z):
        return np.array([x, self.deck_y(x, z), z])

    def edge(self, s, w):
        """Runde Kante zwischen Mantel (w = 0) und Deckel (w = 1)."""
        p1 = self.shell(s, self.v_top)
        c = self.shell(s, self.v_edge)
        c[1] = self.deck_y(c[0], c[2])
        if s < 0 or s > self.S:
            q = self.edge(-s if s < 0 else 2 * self.S - s, w)
            return np.array([-q[0], q[1], q[2]])
        g = min(max(s / self.S, 0.0), 1.0) * (len(self.ds) - 1)
        i = int(round(g))
        b = self.s.get("shoulder", 0.055)
        x2, z2 = max(c[0] - self.nx[i] * b, 0.0) if 0 < s < self.S else 0.0, c[2] - self.nz[i] * b
        p2 = np.array([x2, self.deck_y(x2, z2), z2])
        t = min(max(w, 0.0), 1.0)
        q = (1 - t) ** 2 * p1 + 2 * t * (1 - t) * c + t * t * p2
        if w != t:                                   # außerhalb gerade weiter (für die Ableitung)
            q = q + (2 * (c - p1) * w if w < 0 else 2 * (p2 - c) * (w - 1))
        return q

    # ------------------------------------------------------------------ Aufbau Mantel und Deckel
    def columns(self):
        s = self.s
        if self.detail:
            f = [0, 0.20, 0.40, 0.58, 0.73, 0.88, 1.0]
            cols = [q * self.s_front for q in f]
            cols += [self.S - q * (self.S - self.s_rear) for q in f]
            na = 7
        else:
            cols = [0.0, 0.62 * self.s_front, self.s_front, self.S, self.S - 0.62 * (self.S - self.s_rear), self.s_rear]
            na = 4
        for hub in (self.zf, self.zr):
            for k in range(na + 1):
                cols.append(self.s_z(hub - (self.arch_r + (0.12 if self.detail else 0.0)) * math.cos(math.pi * k / na)))
        a, b = self.zf + self.arch_r + 0.12, self.zr - self.arch_r - 0.12
        n = max(2, int(round((b - a) / 0.5))) if self.detail else 1
        cols += [self.s_z(z) for z in np.linspace(a, b, n + 1)[1:-1]]
        z0, z1 = self.zf - self.arch_r - 0.12, self.zr + self.arch_r + 0.12
        if self.detail:
            if z0 - (self.front_z + s["corner_f"]) > 0.25:
                cols.append(self.s_z((z0 + self.front_z + s["corner_f"]) / 2))
            if self.rear_z - s["corner_r"] - z1 > 0.25:
                cols.append(self.s_z((z1 + self.rear_z - s["corner_r"]) / 2))
        out = []
        for c in sorted(cols):
            if not out or c - out[-1] > 0.02:
                out.append(c)
        out[-1] = self.S
        return out

    def arch(self, hub, grow=0.0):
        """Radausschnitt als Vieleck (s, v)."""
        n = 16 if self.detail else 6
        r = self.arch_r + grow
        pts = [(hub - r * math.cos(math.pi * k / n), self.r + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
        pts = [(hub - r * 0.985, -0.3)] + pts + [(hub + r * 0.985, -0.3)]
        return Polygon([(self.s_z(z), self.v_y(self.s_z(z), y)) for z, y in pts])

    def lines(self, region_lines, w=SEAM):
        return unary_union([LineString(p).buffer(w / 2, cap_style=2, join_style=2) for p in region_lines])

    def build_shell(self):
        s, d = self.s, self.detail
        us = self.columns()
        self.us = us
        v = self.vref
        vs = [v[0], v[1], lerp(v[1], v[2], 0.55), lerp(v[2], v[3], 0.25), v[3], v[4], self.v_top] if d else [v[0], v[1], v[2], v[3], self.v_top]
        out = lambda p: np.array([p[0] / self.hw, 0.0, p[2] / (self.L / 2)])  # noqa: E731
        patch = Patch(self.mesh, self.shell, us, vs, out, creases=(v[R_LIP],), shade=self.shade)          # die Sicke läuft weich aus: harte Kante sähe wie zweifarbiger Lack aus
        self.shell_patch = patch
        dom = box(0, v[0], self.S, self.v_top)
        for hub in (self.zf, self.zr):
            dom = dom.difference(self.arch(hub))
        fld = Field(patch, dom)
        self.fld = fld
        axis = lambda a, b: (abs(a[0]) < 1e-6 and abs(b[0]) < 1e-6) or (abs(a[0] - self.S) < 1e-6 and abs(b[0] - self.S) < 1e-6)  # noqa: E731
        self.axis = axis
        self._front(fld)
        self._rear(fld)
        if s.get("cladding"):
            clad = unary_union([self.arch(h, 0.055) for h in (self.zf, self.zr)])
            fld.put(clad, self.mat("plastic"), GREY)
        band = box(0, v[0] - 0.01, self.S, v[1] + (0.02 if s.get("cladding") else 0.0))
        fld.put(band, self.mat("plastic"), DARK)
        if s.get("rub") and d:
            fld.put(Polygon(self.zr_pts([(self.zf + self.arch_r + 0.10, 2.05), (self.zr - self.arch_r - 0.10, 2.05), (self.zr - self.arch_r - 0.10, 2.42),
                                         (self.zf + self.arch_r + 0.10, 2.42)])), self.mat("plastic"), DARK)
        if d:
            fld.put(self.lines(self._side_seams()), self.mat("plastic"), BLACK)
        for z0, y0, z1, y1, m, c in s.get("bands", ()):               # Folien auf dem Mantel; z1 = None: ums Heck herum bis zur Mitte
            ss = np.linspace(self.s_z(z0), self.S if z1 is None else self.s_z(z1), 9)
            fld.put(Polygon([(u, self.v_y(u, y0)) for u in ss] + [(u, self.v_y(u, y1)) for u in ss[::-1]]), m, c)
        fld.finish(self.paint)
        self._edge_and_deck()
        self._wells()

    def _side_seams(self):
        s = self.s
        L = []
        for z0, z1, r0, r1 in s["seams"]:
            n = 5
            L.append([(self.s_z(lerp(z0, z1, t)), min(self.v_row(lerp(r0, r1, t)), self.v_top + 0.01)) for t in np.linspace(0, 1, n)])
        za, zb = s["door_low"]
        L.append([(self.s_z(z), self.v_row(R_LIP + 0.14)) for z in np.linspace(za, zb, 6)])
        L += [self.zr_pts(p) for p in s.get("side_lines", ())]
        L += [self.qr(p) for p in s["face"].get("lines", [[(1.06, 3.3), (1.10, 2.4), (1.0 + (self.zf - self.arch_r - self.front_z - s["corner_f"]) / 0.5 + 0.05, 2.1)]])]
        L += [self.qr(p, True) for p in s["back"].get("lines", [])]
        return L

    def _edge_and_deck(self):
        s, d = self.s, self.detail
        us = self.us
        ws = [0.0, 0.5, 1.0] if d else [0.0, 1.0]
        out = lambda p: np.array([p[0] / self.hw * 0.6, 1.0, p[2] / self.L])  # noqa: E731
        ep = Patch(self.mesh, self.edge, us, ws, out, shade=self.shade)
        ef = Field(ep, box(0, 0, self.S, 1))
        zc, zt = self.z_cowl, self.z_tail
        marks = []
        if d:
            for z0, z1, _r0, r1 in s["seams"]:
                if r1 >= 5.9:
                    m = self.s_z(z1)
                    ef.put(box(m - SEAM / 2, 0, m + SEAM / 2, 1), self.mat("plastic"), BLACK)
                    marks.append(z1)
        self._hood_edge(ef)
        ef.finish(self.paint)
        rim = [self.edge(u, 1.0) for u in us]
        dom = Polygon([(p[0], p[2]) for p in rim] + [(0.0, rim[-1][2]), (0.0, rim[0][2])]).buffer(0)
        # unter der Kabine bleibt der Deckel offen
        bf, br = s.get("bow", (0.09, 0.05))
        zz = np.linspace(zc + 0.16, zt - 0.14, 8)
        hole = Polygon([(-0.1, zc - bf + 0.10), (0.35, zc - bf * 0.6 + 0.12)] + [(self.base_line(z)[0] - 0.07, z) for z in zz] + [(0.35, zt - 0.12), (-0.1, zt - 0.12)]).buffer(0)
        dom = dom.difference(hole)
        xs = [0.0, 0.2, 0.4, 0.58, 0.72, self.hw + 0.1] if d else [0.0, 0.45, self.hw + 0.1]
        zs = [self.front_z - 0.1]
        nf = 5 if d else 2
        zs += list(np.linspace(self.front_z + 0.24, zc, nf)) + list(np.linspace(zc, zt, 6 if d else 2)[1:])
        if self.rear_z - zt > 0.12:
            zs += list(np.linspace(zt, self.rear_z - 0.02, max(2, int((self.rear_z - zt) / 0.12)) if d else 2)[1:])
        zs.append(self.rear_z + 0.1)
        dp = Patch(self.mesh, self.deck, xs, zs, (0, 1, 0), shade=self.shade)
        self.deck_patch = dp
        df = Field(dp, dom)
        if d:
            df.put(self.lines(self._deck_seams(marks)), self.mat("plastic"), BLACK)
            for z, w in s.get("vents", ()):          # Lufthutzen auf der Haube
                wd = self.w_curve(z)
                df.put(rounded([(wd * 0.34, z), (wd * 0.60, z + 0.05), (wd * 0.60, z + 0.05 + w), (wd * 0.34, z + w)], 0.012), self.mat("plastic"), BLACK)
        df.finish(self.paint)

    def _hood_edge(self, ef):
        """Vordere Haubenfuge läuft auf der Rundung."""
        f = self.s["face"].get("hood", 0.62)
        if self.detail and f:
            s1 = self.s_front * f
            ef.put(LineString([(0, 0.35), (s1 * 0.6, 0.35), (s1, 0.6), (s1 * 1.06, 1.0)]).buffer(0.0045 * 2, cap_style=2), self.mat("plastic"), BLACK)
            self._hood_s = s1 * 1.06

    def _deck_seams(self, marks):
        s = self.s
        L = []
        zc, zt = self.z_cowl, self.z_tail
        f = self.s["face"].get("hood", 0.62)
        if f:
            p = self.edge(self._hood_s, 1.0)
            zs = np.linspace(p[2], zc + 0.02, 8)
            x1 = self.w_curve(zc) * 0.875
            L.append([(lerp(p[0], x1, float(smooth01((z - p[2]) / max(zc - p[2], 0.1) * 1.6))), z) for z in zs])
        if self.rear_z - zt > 0.2 and not s.get("hatch"):
            zs = np.linspace(zt + 0.03, self.rear_z - 0.09, 6)
            L.append([(0.0, zt + 0.045), (self.w_curve(zt) * 0.70, zt + 0.035)] + [(self.w_curve(z) * 0.80, z) for z in zs[1:]] + [(self.w_curve(self.rear_z) * 0.78, self.rear_z + 0.05)])
        for z in marks:
            if zc < z < zt:
                x0 = self.base_line(z)[0]
                L.append([(x0 - 0.01, z), (self.hw + 0.05, z)])
        return L

    def _wells(self):
        """Radkästen: umgelegte Kante, Laibung, Rückwand; dazu Unterkante und Boden."""
        s, d = self.s, self.detail
        depth = s["tire"] + 0.15
        n = 16 if d else 6
        for hub in (self.zf, self.zr):
            r = self.arch_r
            prof = [(hub - r * math.cos(math.pi * k / n), self.r + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
            s0, s1 = self.s_z(hub - r * 0.985), self.s_z(hub + r * 0.985)
            prof = [(hub - r * 0.985, self.yr[int(s0 / self.S * 899)][0])] + prof + [(hub + r * 0.985, self.yr[int(s1 / self.S * 899)][0])]
            rim = [self.shell(self.s_z(z), self.v_y(self.s_z(z), y)) for z, y in prof]
            lip, inner = [], []
            for p in rim:
                q = p - np.array([0.022, 0, 0])
                lip.append(q)
                inner.append(np.array([p[0] - depth, p[1], p[2]]))
            c = np.array([0, self.r, hub])
            t0, t1 = [], []
            for k in range(len(rim) - 1):
                want = c - (rim[k] + rim[k + 1]) / 2
                want[0] = 0
                if d:
                    t0 += facing([[rim[k], rim[k + 1], lip[k + 1]], [rim[k], lip[k + 1], lip[k]]], want)
                a, b = (lip, inner) if d else (rim, inner)
                t1 += facing([[a[k], a[k + 1], b[k + 1]], [a[k], b[k + 1], b[k]]], want)
            if d:
                self.add("plastic" if s.get("cladding") else "paint", t0, GREY if s.get("cladding") else (0.55, 0.55, 0.55))
                w = [facing([[inner[0], inner[k], inner[k + 1]]], (1, 0, 0))[0] for k in range(1, len(inner) - 1)]
                self.add("plastic", w, BLACK, 0)
            self.add("plastic", t1, BLACK, 60)
        # Unterkante nach innen und Boden
        skip = [(self.zf - self.arch_r, self.zf + self.arch_r), (self.zr - self.arch_r, self.zr + self.arch_r)]
        t = []
        for a, b in zip(self.us, self.us[1:]):
            p, q = self.shell(a, self.vref[0]), self.shell(b, self.vref[0])
            if any(z0 - 0.02 < (p[2] + q[2]) / 2 < z1 + 0.02 for z0, z1 in skip) or not d:
                continue
            i, j = (int(round(v / self.S * 899)) for v in (a, b))
            pi = p - np.array([self.nx[i], 0, self.nz[i]]) * 0.16 + (0, 0.03, 0)
            qi = q - np.array([self.nx[j], 0, self.nz[j]]) * 0.16 + (0, 0.03, 0)
            pi[0], qi[0] = max(pi[0], 0), max(qi[0], 0)
            t += facing([[p, q, qi], [p, qi, pi]], (0, -1, 0))
        if t:
            self.add("plastic", t, BLACK, 0)
        y = self.vref[0] + 0.03 + s.get("lift", 0.0) * 0.4
        x0 = self.hw - s["tire"] - 0.13
        t = []
        for za, zb, xa in ((self.front_z + 0.16, self.zf - self.arch_r, self.hw * 0.86), (self.zf - self.arch_r, self.zf + self.arch_r, x0),
                           (self.zf + self.arch_r, self.zr - self.arch_r, self.hw * 0.93), (self.zr - self.arch_r, self.zr + self.arch_r, x0),
                           (self.zr + self.arch_r, self.rear_z - 0.14, self.hw * 0.86)):
            t += facing([[(0, y, za), (xa, y, za), (xa, y, zb)], [(0, y, za), (xa, y, zb), (0, y, zb)]], (0, -1, 0))
        self.add("plastic", t, BLACK, 0)

    # ------------------------------------------------------------------ Gesicht
    def disc(self, patch, s, v, r, seg=10):
        """Kreis in (s, v), grob auf Meter bezogen (die Reihen sind vorn enger als in `vref`)."""
        i = min(int(s / self.S * 899), 899)
        dy = abs(self.shell(s, v + 0.02)[1] - self.shell(s, v - 0.02)[1]) / 0.04
        k = 1.0 / max(dy, 0.2)
        del i
        return Polygon([(s + r * math.cos(2 * math.pi * j / seg), v + r * k * math.sin(2 * math.pi * j / seg)) for j in range(seg)])

    def bowl(self, fld, s, v, r, depth=0.03, lens=LENS, m="light_front"):
        """Scheinwerfer-Topf: Loch im Gehäuse, heller Kegel, gewölbte Linse."""
        ring = self.disc(None, s, v, r)
        got = fld.put(ring, None, None)
        if got.area < ring.area * 0.7:
            return
        pt = fld.patch
        rim = [pt.lift(a, b) for a, b in np.array(ring.exterior.coords)[:-1]]
        n = pt.normal(s, v)
        c = sum(rim) / len(rim)
        ax = unit(n * np.array([0.35, 0.2, 1.0]))          # der Topf zeigt nach vorn, nicht quer
        inner = [c - ax * depth + (p - c) * 0.72 for p in rim]
        t = []
        for a, b, a1, b1 in zip(rim, rim[1:] + rim[:1], inner, inner[1:] + inner[:1]):
            t += facing([[a, b, b1], [a, b1, a1]], c + ax * 0.05 - (a + b) / 2)
        self.add("metal", t, (0.55, 0.57, 0.62), 60)
        dome = [c - ax * depth * 0.45 + (p - c) * 0.40 for p in rim]
        tip = c - ax * depth * 0.10
        t = []
        for a, b, a1, b1 in zip(inner, inner[1:] + inner[:1], dome, dome[1:] + dome[:1]):
            t += facing([[a, b, b1], [a, b1, a1]], ax)
        for a, b in zip(dome, dome[1:] + dome[:1]):
            t += facing([[a, b, tip]], ax)
        self.add(m, t, lens, 80)

    def mesh_in(self, region, off, kind, n, color, m="plastic"):
        """Muster in einer eingelassenen Öffnung: waagerechte Rippen, Gitter oder senkrechte Stäbe, als Leisten auf der Fläche."""
        pt = self.shell_patch
        x0, y0, x1, y1 = region.bounds
        L = []
        if kind in ("bars", "grid"):
            L += [LineString([(x0 - 0.1, lerp(y0, y1, k / (n + 1))), (x1 + 0.1, lerp(y0, y1, k / (n + 1)))]) for k in range(1, n + 1)]
        if kind in ("slats", "grid"):
            m2 = max(2, int((x1 - x0) / (0.055 if kind == "slats" else 0.10)))
            L += [LineString([(x0 + (x1 - x0) * (k - 0.5) / m2, y0 - 0.1), (x0 + (x1 - x0) * (k - 0.5) / m2, y1 + 0.1)]) for k in range(1, m2 + 1)]
        if kind == "mesh":
            st = (y1 - y0) / n
            k = -int((y1 - y0) / st) - 1
            while x0 + k * st * 1.6 < x1:
                a = x0 + k * st * 1.6
                L.append(LineString([(a, y0), (a + (y1 - y0) * 1.6, y1)]))
                L.append(LineString([(a, y1), (a + (y1 - y0) * 1.6, y0)]))
                k += 1
        for ln in L:
            g = ln.intersection(region)
            for part in (g.geoms if hasattr(g, "geoms") else [g]):
                if part.is_empty or part.geom_type != "LineString" or part.length < 0.03:
                    continue
                c = np.array(part.coords)
                k = max(1, int(round(part.length / 0.22)))
                p = [lerp(c[0], c[-1], j / k) for j in range(k + 1)]
                pt.ribbon(self.mat(m), p, 0.013 if kind != "mesh" else 0.007, color, off)

    def _front(self, fld):
        s, d = self.s, self.detail
        g = s["face"]
        axis = self.axis
        opening = lambda pts, r: rounded([(-0.2 if a == 0 else a, b) for a, b in self.qr(pts)], r)  # noqa: E731
        # Leuchten zuerst: Sie schneiden den Grill
        lamp = rounded(self.qr(g["lamp"]), 0.012 if d else 0)
        if d:
            for q, r, rad in g.get("bowls", ()):
                (a, b), = self.qr([(q, r)])
                self.bowl(fld, a, b, rad)
            for pts, w in g.get("drl", ()):
                fld.put(LineString(self.qr(pts)).buffer(w / 2, cap_style=2, join_style=2).intersection(lamp.buffer(0.001)), MATS["light_front"], DRL)
            for pts, w in g.get("blink", ()):
                fld.put(LineString(self.qr(pts)).buffer(w / 2, cap_style=2, join_style=2).intersection(lamp.buffer(0.001)), self.mat("gloss"), AMBER)
            fld.put(lamp, self.mat("gloss"), PIANO)
            fld.put(lamp.buffer(0.004, join_style=2), self.mat("plastic"), BLACK)
        else:
            fld.put(lamp, MATS["light_front"], (0.6, 0.62, 0.66))
        for key, dep in (("grille", 0.04), ("intake", 0.05), ("side_intake", 0.045)):
            if key not in g:
                continue
            reg = opening(g[key], 0.018 if d else 0)
            if d:
                fr = g.get(key + "_frame")
                if fr:
                    m, c, w = fr
                    ring = reg.buffer(w, join_style=2).difference(reg)
                    fld.put(ring, self.mat(m), c)
                got = fld.put(reg, self.mat("plastic"), BLACK, -dep, (self.mat("plastic"), DARK, axis))
                kind, n, m, c = g.get(key + "_fill", ("bars", 3, "plastic", GREY))
                self.mesh_in(got, -dep * 0.35, kind, n, c, m)
            else:
                fld.put(reg, self.mat("plastic"), BLACK)
        if d:
            for pts, m, c in g.get("inserts", ()):
                fld.put(opening(pts, 0.008), self.mat(m), c)
            q, r, rad = g.get("badge", (0, 0, 0))
            if rad:                                  # Zeichen ohne Marke: schlichter Ring
                p = self.shell(0, self.v_row(r))
                n = self.shell_patch.normal(0, self.v_row(r))
                self.mesh.tris(MATS["metal"], [[p + n * 0.012 + self._z_turn(v, n) for v in t] for t in
                                               revolve([(0.0, rad), (0.006, rad * 0.88), (0.0, rad * 0.62)], 12, "z", side=-1.0, inward=True)], SILVER, 50)
            py = self.v_row(g.get("plate", 2.45))
            p = self.shell(0, py)
            zmin = min(self.shell(0, py + o)[2] for o in (-0.05, 0.0, 0.05))
            self._plate(p[1], zmin - 0.008, -1)
            for q, r in g.get("sensors", ((0.38, 2.2), (0.93, 2.35))):
                (a, b), = self.qr([(q, r)])
                self._sensor(a, b)

    def _z_turn(self, v, n):
        """Dreht einen um die z-Achse gebauten Punkt so, dass +/-z nach n zeigt (nur Neigung um x)."""
        a = math.atan2(n[1], -n[2])
        c, sn = math.cos(a), math.sin(a)
        return np.array([v[0], v[1] * c - v[2] * sn, v[1] * sn + v[2] * c])

    def _sensor(self, a, b):
        pt = self.shell_patch
        n = pt.normal(a, b)
        c = pt.lift(a, b, 0.002)
        u = unit(np.cross((0, 1, 0), n))
        v = np.cross(n, u)
        ring = [c + (u * math.cos(k * math.tau / 6) + v * math.sin(k * math.tau / 6)) * 0.011 for k in range(6)]
        self.add("plastic", facing([[ring[0], ring[k], ring[k + 1]] for k in range(1, 5)], n), GREY, 0)

    def _plate(self, y, z, sg):
        if self.s.get("no_plate"):
            return
        self._plate_at(y, z, sg)

    def _plate_at(self, y, z, sg):
        """Kennzeichen: dunkler Halter, helles Schild, blaues Feld, angedeutete Zeichen (kein lesbarer Text). `sg`: +1 hinten, −1 vorn."""
        self.add("plastic", rbox((0, y, z), (0.545, 0.128, 0.022), 0.006), DARK, 30, False)
        zf = z + sg * 0.0125

        def field(x0, x1, h, color, o=0.0, y0=0.0):
            zz = zf + sg * o
            self.add("plastic", facing([[(x0 * sg, y + y0 - h, zz), (x1 * sg, y + y0 - h, zz), (x1 * sg, y + y0 + h, zz)],
                                        [(x0 * sg, y + y0 - h, zz), (x1 * sg, y + y0 + h, zz), (x0 * sg, y + y0 + h, zz)]], (0, 0, sg)), color, 0, False)

        field(-0.215, 0.255, 0.052, PLATE)
        field(-0.255, -0.215, 0.052, PLATE_BLUE)
        for x in (-0.17, -0.02, 0.055, 0.125, 0.195):
            field(x - 0.022, x + 0.018, 0.031, BLACK, 0.0012)

    # ------------------------------------------------------------------ Heck
    def _rear(self, fld):
        s, d = self.s, self.detail
        g = s["back"]
        reg = lambda pts, r=0.0: rounded([(self.S + 0.2 if abs(a - self.S) < 1e-9 else a, b) for a, b in self.qr(pts, True)], r if d else 0)  # noqa: E731
        lamp = unary_union([reg(p, 0.012) for p in g["lamp"]])
        if d:
            for pts, c in g.get("cells", ()):
                m = "gloss" if c == "reverse" or c == "amber" else "light_rear"
                fld.put(reg(pts, 0.004).intersection(lamp), self.mat(m), {"reverse": REVERSE, "amber": AMBER, "lit": RED_LIT, "dark": RED_DARK}[c])
            for pts, w in g.get("strips", ()):
                fld.put(LineString([(self.S + 0.05 if abs(a - self.S) < 1e-9 else a, b) for a, b in self.qr(pts, True)]).buffer(w / 2, cap_style=2, join_style=2)
                        .intersection(lamp), MATS["light_rear"], RED_LIT)
            fld.put(lamp, MATS["light_rear"], RED)
        else:
            fld.put(lamp, MATS["light_rear"], RED)
        if "band" in g:
            fld.put(reg(g["band"], 0.004), self.mat("gloss"), PIANO)
        if "lower" in g:                             # Diffusor
            low = fld.put(reg(g["lower"], 0.02), self.mat("plastic"), DARK, -0.03 if d else 0.0, (self.mat("plastic"), DARK, self.axis) if d else None)
            if d:
                y0, y1 = self.v_row(0.1), self.v_row(g.get("fin_top", 1.7))
                for x in g.get("fins", (0.12, 0.34)):
                    p0, p1 = self.shell(self.S - x, y0), self.shell(self.S - x, y1)
                    self.add("plastic", plain_box((x, (p0[1] + p1[1]) / 2, min(p0[2], p1[2]) - 0.03), (0.016, p1[1] - p0[1], 0.11)), GREY, 0)
                del low
        if not d:
            return
        if "plate_field" in g:                       # Mulde für das Kennzeichen
            fld.put(reg(g["plate_field"], 0.02), self.paint, (0.36, 0.36, 0.36), -0.022, (self.paint, (0.26, 0.26, 0.26), self.axis))
        r = g.get("plate", 2.6)
        zc = max(self.shell(self.S, self.v_row(r) + o)[2] for o in (-0.05, 0, 0.05)) + (0.010 if "plate_field" not in g else -0.008)
        self._plate(self.shell(self.S, self.v_row(r))[1], zc, 1)
        for q, r in g.get("sensors", ((0.42, 1.75), (0.90, 1.9))):
            (a, b), = self.qr([(q, r)], True)
            self._sensor(a, b)
        for x in g.get("exhaust", (0.55,)):
            y = float(self.shell(self.S - x, self.v_row(g.get("pipe_row", 0.75)))[1])
            z = float(self.shell(self.S - x, self.v_row(1.0))[2])
            self._pipe(x, y, z + 0.024, g.get("pipe_r", 0.042))
        for x0, x1, r0 in g.get("grip", ()):          # Griffleiste der Klappe
            pt = self.shell_patch
            pt.ribbon(self.mat("metal" if s.get("trim") == "chrome" else "gloss"), [(self.S - x0, self.v_row(r0)), (self.S - x1, self.v_row(r0))], 0.022,
                      SILVER if s.get("trim") == "chrome" else PIANO, 0.012, thick=0.014)

    def _pipe(self, x, y, z, r, seg=12):
        self.add("metal", revolve([(-0.16, r * 0.96), (0.0, r), (0.004, r * 0.9), (-0.05, r * 0.82)], seg, "z", (x, y, z), inward=True), SILVER, 40)
        self.add("plastic", revolve([(-0.05, r * 0.85), (-0.05, 0.0)], seg, "z", (x, y, z), inward=True), BLACK, 0)

    # ------------------------------------------------------------------ Kabine
    def base_line(self, z):
        """Fußpunkt der Kabinenseite auf dem Deckel (x, y); ohne die Beulen der Kotflügel."""
        s = self.s
        e = float(self.plan_x(z)) - s["inset_side"][R_TOP]
        k = s["cabin_k"]
        zt = self.z_tail
        if "cabin_k_rear" in s:
            k = lerp(k, s["cabin_k_rear"], float(smooth01((z - (zt - 0.95)) / 0.95)))
        return e * k, self.deck_y(e * k, z)

    def cab_x(self, z, y):
        bx, by = self.base_line(z)
        h = max(y - by, -0.06)
        full = max(self.y_roof - by, 0.2)
        u = min(max(h / full, 0.0), 1.0)
        return bx - h * self.s["tumble"] + self.s.get("bulge", 0.014) * 4 * u * (1 - u)

    def side(self, z, y):
        return np.array([self.cab_x(z, y), y, z])

    def _profile(self):
        """Seitenprofil mit runden Übergängen als Kurve über die Bogenlänge t."""
        s = self.s
        roof = [np.array(p, np.float64) for p in s["roof"]]
        self.y_roof = max(p[1] for p in roof)
        roof[0][1] = self.base_line(roof[0][0])[1] - 0.004
        roof[-1][1] = self.base_line(roof[-1][0])[1] - 0.004
        rad = s.get("roof_round", 0.20)
        pts = [roof[0]]
        marks = [0]
        for a, b, c in zip(roof, roof[1:], roof[2:]):
            la, lc = np.linalg.norm(b - a), np.linalg.norm(c - b)
            k = min(0.48 * la, 0.48 * lc, rad)
            p, q = b + (a - b) / la * k, b + (c - b) / lc * k
            for j in range(9):
                t = j / 8
                pts.append((1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q)
            marks.append(len(pts) - 5)
        pts.append(roof[-1])
        marks.append(len(pts) - 1)
        pts = np.array(pts)
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        self.pt, self.pz, self.py = ln, pts[:, 0], pts[:, 1]
        self.t_node = [float(ln[m]) for m in marks]
        self.T = float(ln[-1])
        self.t_flat0 = float(ln[1])                  # bis hier ist die Frontscheibe gerade
        self.t_flat1 = float(ln[-2])                 # ab hier die Heckscheibe
        n = len(roof)
        bf, br = s.get("bow", (0.09, 0.05))
        cr = s.get("roof_crown", 0.035)
        tn = self.t_node
        self.bow = Curve(tn, [-bf, -bf * 0.55] + [0.0] * (n - 4) + [br * 0.5, br])
        self.arc = Curve(tn, [0.0] + [cr] * (n - 2) + [0.0])

    def prof(self, t):
        if t <= 0:
            return self.pz[0] + t * 0.8, self.py[0] + t * 0.5
        if t >= self.T:
            d = t - self.T
            v = unit((self.pz[-1] - self.pz[-2], self.py[-1] - self.py[-2]))
            return self.pz[-1] + v[0] * d, self.py[-1] + v[1] * d
        return float(np.interp(t, self.pt, self.pz)), float(np.interp(t, self.pt, self.py))

    def half(self, t):
        return self.cab_x(*self.prof(t))

    def roof(self, t, x):
        z, y = self.prof(t)
        X = self.half(t)
        f = min(abs(x) / X, 1.2)
        c = 1 - f * f
        zz, yy = z + float(self.bow(t)) * c, y + float(self.arc(t)) * c
        for tn, t0, sg in ((0.0, self.t_flat0, 1), (self.T, self.t_flat1, -1)):       # Fuß der Scheiben liegt auf dem Deckel
            u = (t0 - t) * sg / abs(t0 - tn)
            if u > 0:
                zf, yf = self.prof(tn)
                z1 = zf + float(self.bow(tn)) * c
                fx = f * self.half(tn)
                yy += (self.deck_y(fx, z1) - 0.008 - yf - float(self.arc(tn)) * c) * min(u, 1.0) ** 2
        return np.array([x, yy, zz])

    def rail(self, t, w):
        """Runde Kante zwischen Seitenwand (w = 0) und Dachfläche (w = 1)."""
        a, b = self.fil
        z, y = self.prof(t)
        X = self.cab_x(z, y)
        c = np.array([X, y, z])
        p1 = self.side(*self._in(t, a))
        p2 = self.roof(t, X - b)
        k = min(max(w, 0.0), 1.0)
        q = (1 - k) ** 2 * p1 + 2 * k * (1 - k) * c + k * k * p2
        if w != k:
            q = q + (2 * (c - p1) * w if w < 0 else 2 * (p2 - c) * (w - 1))
        return q

    def _in(self, t, a):
        """Punkt der Profilkurve, um a nach innen gerückt (z, y)."""
        z0, y0 = self.prof(max(t - 0.02, 0.0))
        z1, y1 = self.prof(min(t + 0.02, self.T))
        d = unit((z1 - z0, y1 - y0))
        z, y = self.prof(t)
        return z + d[1] * a, y - d[0] * a

    def build_cabin(self):
        s, d = self.s, self.detail
        self._profile()
        self.fil = (0.022, 0.034)
        f0, f1 = self.t_flat0, self.t_flat1
        if d:
            ts = list(np.linspace(0, f0, 4)) + list(np.linspace(f0, 2 * self.t_node[1] - f0, 4)[1:])
            mid0, mid1 = 2 * self.t_node[1] - f0, 2 * self.t_node[-2] - f1
            ts += list(np.linspace(mid0, mid1, max(3, int(round((mid1 - mid0) / 0.38)) + 1))[1:]) + list(np.linspace(mid1, f1, 4)[1:]) + list(np.linspace(f1, self.T, 4)[1:])
        else:
            ts = [0.0, self.t_node[1]] + list(np.linspace(self.t_node[1], self.t_node[-2], 3)[1:]) + [self.T]
        ts = sorted(set(round(t, 5) for t in ts))
        ts = [t for k, t in enumerate(ts) if k == 0 or t - ts[k - 1] > 0.004]
        self.ts = ts
        roof_m = (self.mat("gloss"), PIANO) if s.get("roof_black") else (self.paint, None)
        # Dachfläche mit Scheiben
        b = self.fil[1]
        xmax = max(self.half(t) for t in ts)
        xs = [0.0, 0.2, 0.42, xmax * 0.84, xmax + 0.1] if d else [0.0, 0.45, xmax + 0.1]
        rp = Patch(self.mesh, self.roof, ts, xs, lambda p: np.array([0, 1.0, 0.35 * p[2] / self.L * 4]), shade=self.shade)
        self.roof_patch = rp
        dom = Polygon([(ts[0], 0)] + [(t, self.half(t) - b) for t in ts] + [(ts[-1], 0)])
        rf = Field(rp, dom)
        t0, t1 = s.get("screen", (0.05, 0.95))
        L0 = f0
        q0, q1 = L0 * t0 / 0.95, L0 * min(t1 / 0.95, 1.0) + 0.02
        rim = 0.035

        def screen(a, c, inset):
            aa = np.linspace(a, c, 5)
            return rounded([(a, -0.3)] + [(t, self.half(t) - inset) for t in aa] + [(c, -0.3)], 0.045 if d else 0)

        front = screen(q0, q1, b + rim)
        if d:
            rf.put(front.buffer(-0.022), MATS["glass"], WHITE)
            rf.put(front, self.mat("gloss"), PIANO)               # schwarzer Rand der Scheibe
        else:
            rf.put(front, MATS["glass"], WHITE)
        rf.put(box(-1, -1, q0 + 0.012, 5), self.mat("plastic"), DARK)      # Wasserkasten
        if not s.get("no_rear_glass"):
            Lr = self.T - f1
            r0, r1 = s.get("rear_screen", (0.10, 0.94))
            a, c = self.T - Lr * r1, self.T - Lr * r0
            back = screen(a, c, b + s.get("rear_rim", 0.055))
            if d:
                rf.put(back.buffer(-0.02), MATS["glass"], WHITE)
                rf.put(back, self.mat("gloss"), PIANO)
                ln = LineString([(a - 0.03, -0.1), (a - 0.03, 0.15)]).buffer(0.008, cap_style=2)     # dritte Bremsleuchte
                rf.put(ln, MATS["light_rear"], RED_LIT)
            else:
                rf.put(back, MATS["glass"], WHITE)
        if d:
            for tt in s.get("roof_lines", ()):       # Fugen quer (Schiebedach, Klappe): Anteil des Dachs
                t = lerp(self.t_node[1], self.t_node[-2], tt)
                rf.put(box(t - SEAM / 2, -1, t + SEAM / 2, 5), self.mat("plastic"), BLACK)
            pano = s.get("panorama")
            if pano:
                a, c = (lerp(self.t_node[1], self.t_node[-2], q) for q in pano)
                rf.put(rounded([(a, -0.3), (a, self.half(a) - 0.16), (c, self.half(c) - 0.16), (c, -0.3)], 0.05), self.mat("gloss"), PIANO)
        rf.finish(*roof_m)
        # Rundung Dachkante und Säulen
        ws = [0.0, 0.5, 1.0] if d else [0.0, 1.0]
        ep = Patch(self.mesh, self.rail, ts, ws, lambda p: np.array([0.7, 0.7, 0]), shade=self.shade)
        ep.fill(self.paint, box(ts[0], 0, ts[-1], 1))
        self._cabin_side(ts)

    def windows(self):
        """Fensterflächen (z, y) aus Profil, Rahmenbreite und Säulen."""
        s = self.s
        zz = np.linspace(self.pz[-1], self.pz[0], 9)
        outline = Polygon([(z, y) for z, y in zip(self.pz, self.py)] + [(z, self.base_line(z)[1] - 0.004) for z in zz[1:-1]]).buffer(0)
        m = s.get("frame", 0.05)
        belt = Polygon([(self.pz[0] - 1, 0)] + [(z, self.base_line(z)[1] + s.get("belt", 0.03)) for z in np.linspace(self.pz[0], self.pz[-1], 9)] + [(self.pz[-1] + 1, 0)])
        win = outline.buffer(-m, join_style=2).difference(belt)
        blocks = {"paint": [], "plastic": []}
        for zb, zt, w, mat in s["pillars"]:
            y0, y1 = 0.3, 3.2
            yb, yt = s["win_y"]
            sl = (zt - zb) / (yt - yb)
            a0, a1 = zb + sl * (y0 - yb), zb + sl * (y1 - yb)
            w2 = 5.0 if w is None else w
            blocks[mat].append(Polygon([(a0, y0), (a0 + w2, y0), (a1 + w2, y1), (a1, y1)]))
        if blocks["paint"]:
            win = win.difference(unary_union(blocks["paint"]))
        win = unary_union([p for p in polys(win) if p.area > 0.012])
        r = 0.03 if self.detail else 0.0
        win = win.buffer(-r, join_style=1, quad_segs=2).buffer(r, join_style=1, quad_segs=2).simplify(0.003) if r else win
        dark = unary_union(blocks["plastic"]).intersection(win) if blocks["plastic"] else Polygon()
        return outline, win, dark

    def _cabin_side(self, ts):
        s, d = self.s, self.detail
        outline, win, dark = self.windows()
        a = self.fil[0]
        inner = [self._in(t, a) for t in ts]
        zz = np.linspace(self.pz[-1] + 0.02, self.pz[0] - 0.02, 10 if d else 5)
        base = Polygon([(z, self.base_line(z)[1] - 0.005) for z in zz] + [(self.pz[0] - 0.02, 9), (self.pz[-1] + 0.02, 9)])
        dom = unary_union(polys(Polygon([(self.pz[0] - 0.0, 0.2)] + inner + [(self.pz[-1], 0.2)]).buffer(0).intersection(base)))
        y0, y1 = min(self.py) - 0.1, max(self.py) + 0.05
        z0, z1 = self.pz[0] - 0.1, self.pz[-1] + 0.1
        gz = np.linspace(z0, z1, max(4, int((z1 - z0) / (0.42 if d else 1.4))))
        gy = [y0, lerp(y0, y1, 0.42), lerp(y0, y1, 0.7), y1] if d else [y0, y1]
        sp = Patch(self.mesh, self.side, gz, gy, (1.0, 0.2, 0), shade=self.shade)
        self.side_patch = sp
        sf = Field(sp, dom)
        for z0b, y0b, z1b, y1b, m, c in s.get("side_bands", ()):
            sf.put(box(z0b, y0b, z1b, y1b), m, c)
        if d:
            for z in s.get("cabin_seams", ()):
                cut = box(z - SEAM / 2, 0, z + SEAM / 2, 5)
                win_c = cut.difference(win.buffer(0.02))
                sf.put(win_c, self.mat("plastic"), BLACK)
            for pts in s.get("cabin_lines", ()):
                sf.put(LineString(pts).buffer(SEAM / 2, cap_style=2, join_style=2).difference(win.buffer(0.02)), self.mat("plastic"), BLACK)
        # Glas, dunkle Säulen, Dichtung, Zierleiste unten
        sf.put(win.difference(dark).buffer(-0.004 if d else 0), MATS["glass"], WHITE)
        sf.put(dark, self.mat("gloss"), PIANO)
        if d:
            seal = win.buffer(0.010, join_style=1, quad_segs=1)
            trim = s.get("trim", True)
            if trim == "chrome":
                sf.put(seal.difference(win).intersection(Polygon([(z0, 0)] + [(z, self.base_line(z)[1] + s.get("belt", 0.03) + 0.004) for z in np.linspace(z0 + 0.1, z1 - 0.1, 9)]
                                                                 + [(z1, 0)])), self.mat("metal"), SILVER)
            sf.put(seal, self.mat("plastic"), BLACK)
        sf.finish(self.paint)

    # ------------------------------------------------------------------ Anbauteile
    def build_trim(self):
        s = self.s
        self._mirror()
        self._handles()
        self._wipers()
        self._lips()
        self._spoiler()
        if s.get("rails"):
            t0, t1 = self.t_node[1] + 0.10, self.t_node[-2] - 0.06
            path = []
            for k, t in enumerate(np.linspace(t0, t1, 6)):
                p = self.rail(t, 0.8)
                up = 0.004 if k in (0, 5) else 0.034
                path.append(p + np.array([-0.012, up, 0]))
            path.insert(1, lerp(path[0], path[1], 0.35) + np.array([0, 0.016, 0]))
            path.insert(-1, lerp(path[-1], path[-2], 0.35) + np.array([0, 0.016, 0]))
            self.add("metal", tube(path, 0.013, 6), s.get("rail_color", ANTHRA), 60)
        if s.get("fin", True):                       # Flosse der Antenne, nie höher als das Dach
            t = self.t_node[-2] - 0.10
            p = self.roof(t, 0)
            h = min(0.055, max(self.roof(lerp(self.t_node[1], self.t_node[-2], 0.5), 0)[1] + 0.012 - p[1], 0.03))
            q = self.roof(t + 0.10, 0)
            self.mesh.tris(self.mat("gloss"), loft([[p + (-0.022, -0.004, -0.09), p + (0.022, -0.004, -0.09), q + (0.022, -0.004, 0), q + (-0.022, -0.004, 0)],
                                                    [p + (-0.004, h, 0.035), p + (0.004, h, 0.035), p + (0.004, h, 0.085), p + (-0.004, h, 0.085)]], False, True), PIANO, 50)
        if s.get("fuel", True):                      # Tankklappe rechts hinten
            zq, rq = s.get("fuel_at", (self.zr + 0.06, 4.75))
            c = np.array([self.s_z(zq), self.v_row(rq)])
            w, h = 0.07, 0.045
            pts = [(-w, -h * 0.6), (-w * 0.7, -h), (w * 0.7, -h), (w, -h * 0.6), (w, h * 0.6), (w * 0.7, h), (-w * 0.7, h), (-w, h * 0.6), (-w, -h * 0.6)]
            y_top = self.shell(c[0], c[1] + h)[1]
            if y_top < self.shell(c[0], self.v_top)[1] - 0.005:
                self.shell_patch.ribbon(self.mat("plastic"), [c + p for p in pts], 0.005, BLACK, 0.0012, mirror=False)
        for z0, z1, r0 in s.get("slide_rail", ()):   # Laufschiene der Schiebetür
            self.shell_patch.ribbon(self.mat("plastic"), [(self.s_z(z), self.v_row(r0)) for z in np.linspace(z0, z1, 6)], 0.022, BLACK, 0.003, thick=0.004)
            self.shell_patch.ribbon(self.mat("metal"), [(self.s_z(z), self.v_row(r0)) for z in np.linspace(z0, z1, 6)], 0.006, SILVER, 0.005)
        if s.get("rear_doors"):
            self._rear_doors()
        if s.get("taxi"):
            top = self.y_top()
            z = self.roof(lerp(self.t_node[1], self.t_node[2], 0.62), 0)[2]
            self.add("plastic", rbox((0, top + 0.012, z), (0.50, 0.04, 0.17), 0.008), DARK, 30, False)
            sec = lambda y, w, l: [(-w, y, z - l), (w, y, z - l), (w, y, z + l), (-w, y, z + l)]  # noqa: E731
            self.add("sign", loft([sec(top + 0.03, 0.225, 0.070), sec(top + 0.045, 0.232, 0.077), sec(top + 0.135, 0.205, 0.050), sec(top + 0.15, 0.195, 0.042)], False, True), WHITE, 40, False)

    def y_top(self):
        return max(self.roof(t, 0)[1] for t in np.linspace(self.t_node[1], self.t_node[-2], 12))

    def _mirror(self):
        s = self.s
        z, y = s["mirror"]
        w, h, l = s.get("mirror_size", (0.18, 0.125, 0.15))
        bx = self.cab_x(z, y) if y > self.base_line(z)[1] else self.shell(self.s_z(z), self.v_top)[0]
        x0 = bx + 0.040
        # Gehäuse: Ringe von vorn (−z) nach hinten, jeder Ring ein gerundetes Rechteck
        rings = []
        for f, kx, ky in ((0.0, 0.46, 0.42), (0.25, 0.80, 0.80), (0.62, 0.98, 0.98), (1.0, 1.0, 1.0)):
            cx, cy = x0 + w * 0.52, y + h * 0.02
            r = []
            for ax, ay in ((-1, -0.55), (-0.72, -1), (0.70, -0.92), (1, -0.45), (0.96, 0.50), (0.66, 0.96), (-0.70, 1), (-1, 0.62)):
                r.append((cx + ax * w / 2 * kx, cy + ay * h / 2 * ky, z - l * 0.35 + l * f + ax * 0.018))
            rings.append(r)
        self.add("paint", loft(rings, True, False), None, 55)
        last = [np.array(p) for p in rings[-1]]
        c = sum(last) / 8
        ins = [c + (p - c) * 0.90 + (0, 0, -0.008) for p in last]
        self.add("plastic", facing([t for k in range(8) for t in ([last[k], last[(k + 1) % 8], ins[(k + 1) % 8]], [last[k], ins[(k + 1) % 8], ins[k]])], (0, 0, 1)), BLACK, 0)
        self.add("metal", facing([[ins[0], ins[k], ins[k + 1]] for k in range(1, 7)], (0, 0, 1)), (0.42, 0.47, 0.53), 0)
        # Blinker im Gehäuse, Fuß
        yh = y - h * 0.06

        def at(ring, yy, o):                       # Außenkante des Gehäuses auf Höhe yy
            q = [np.array(ring[k]) for k in (2, 3, 4, 5)]
            for a, b in zip(q, q[1:]):
                if a[1] <= yy <= b[1]:
                    return lerp(a, b, (yy - a[1]) / (b[1] - a[1])) + o
            return q[-1] + o
        strip = []
        for yy in (yh - 0.006, yh + 0.006):
            p = [at(rings[0], yy, (0, 0, -0.0025)), at(rings[1], yy, (0.0025, 0, -0.0025)), at(rings[2], yy, (0.003, 0, 0))]
            strip.append([np.array([x0 + w * 0.50, yy, rings[0][0][2] * 0.5 + rings[0][3][2] * 0.5 - 0.0025]), *p])
        self.add("gloss", [t for k in range(3) for t in facing([[strip[0][k], strip[0][k + 1], strip[1][k + 1]], [strip[0][k], strip[1][k + 1], strip[1][k]]], (0.8, 0, -1))], AMBER, 0)
        yb = y - h * 0.34
        self.add("plastic", loft([[(bx - 0.03, yb - 0.022, z - 0.03), (bx - 0.03, yb - 0.022, z + 0.05), (bx - 0.03, yb + 0.016, z + 0.05), (bx - 0.03, yb + 0.016, z - 0.03)],
                                  [(x0 + 0.045, yb - 0.006, z - 0.02), (x0 + 0.045, yb - 0.006, z + 0.04), (x0 + 0.045, yb + 0.030, z + 0.04), (x0 + 0.045, yb + 0.030, z - 0.02)]],
                                 False, False), DARK, 40)

    def _handles(self):
        s = self.s
        pt = self.shell_patch
        chrome = s.get("trim") == "chrome"
        row = s.get("handle_row", 4.35)
        for z in s["handles"]:
            sv = [np.array([self.s_z(z + dz), self.v_row(row)]) for dz in (-0.075, -0.045, 0.045, 0.075)]
            # Griffmulde
            c = (sv[1] + sv[2]) / 2
            ring = [pt.lift(c[0] + 0.055 * math.cos(k * math.tau / 8), c[1] - 0.004 + 0.026 * math.sin(k * math.tau / 8), 0.0012) for k in range(8)]
            self.add("plastic", facing([[ring[0], ring[k], ring[k + 1]] for k in range(1, 7)], (1, 0, 0)), BLACK if not s.get("light_cups") else GREY, 0)
            rings = []
            for p, o in zip(sv, (0.0, 0.026, 0.026, 0.0)):
                q = pt.lift(p[0], p[1], 0.0)
                n = pt.normal(p[0], p[1])
                rings.append([q + n * (o + 0.004) + (0, -0.010, 0), q + n * (o + 0.012) + (0, 0, 0), q + n * (o + 0.004) + (0, 0.010, 0), q + n * (o - 0.006)])
            self.add("metal" if chrome else "paint", loft(rings), SILVER if chrome else None, 50)

    def _wipers(self):
        """Zwei Wischer nebeneinander (nicht gespiegelt), Arm und Blatt."""
        L0 = self.t_flat0
        t0 = L0 * self.s.get("screen", (0.05, 0.95))[0] / 0.95
        rp = self.roof_patch
        for x0, x1 in ((-0.52, 0.02), (0.06, 0.60)):
            a, b = (t0 - 0.005, x0 + (x1 - x0) * 0.62), (t0 + 0.075, x0 + (x1 - x0) * 0.36)
            sgn = lambda t, x: (self.roof(t, x), rp.normal(t, abs(x)) * (1 if x >= 0 else np.array([-1, 1, 1])))  # noqa: E731
            pa, na = sgn(*a)
            pb, nb = sgn(*b)
            self.add("plastic", tube([pa + na * 0.012, pb + nb * 0.018], (0.008, 0.005), 4), DARK, 50, False)
            blade = []
            for f in (0.0, 0.5, 1.0):
                t, x = t0 + lerp(0.055, 0.10, f), lerp(x0, x1, f)
                p, n = sgn(t, x)
                blade.append(p + n * 0.007)
            self.add("plastic", tube(blade, 0.0055, 4), BLACK, 50, False)
        if self.s.get("hatch") and not self.s.get("rear_doors"):
            a = self.T - (self.T - self.t_flat1) * self.s.get("rear_screen", (0.1, 0.9))[0]
            pts = [(a + 0.02, 0.0), (a - 0.045, 0.16), (a - 0.055, 0.30)]
            self.add("plastic", tube([self.roof(t, x) + rp.normal(t, x) * 0.010 for t, x in pts], (0.011, 0.006, 0.005), 4), BLACK, 50, False)

    def _lips(self):
        s = self.s
        o = s.get("splitter", 0)
        if o > 0:                                    # Frontlippe: Leiste mit gerundeter Vorderkante
            rings = []
            for u in [0.0, 0.2, 0.4, 0.6, 0.76, 0.88, 0.97, 1.0]:
                sv = u * self.s_front
                p = self.shell(sv, self.vref[0])
                i = int(sv / self.S * 899)
                n = np.array([self.nx[i] if u else 0.0, 0, self.nz[i]])
                out = lerp(s["inset_front"][0] + o, 0.012, float(smooth01((u - 0.72) / 0.28)))
                rings.append([p - n * 0.05 + (0, 0.024, 0), p + n * (out - 0.008) + (0, 0.022, 0), p + n * out + (0, 0.012, 0), p + n * (out - 0.008), p - n * 0.05])
                for q in rings[-1]:
                    q[0] = max(q[0], 0.0) if u else 0.0
            self.add("plastic", self._sheet(rings, lambda m, c: m - c), DARK, 45)
        o = s.get("skirt", 0)
        if o > 0:                                    # Schwellerleiste
            z0, z1 = self.zf + self.arch_r + 0.04, self.zr - self.arch_r - 0.04
            rings = []
            for z, k in ((z0, 0.35), (z0 + 0.08, 0.9), ((z0 + z1) / 2, 1.0), (z1 - 0.08, 0.95), (z1, 0.4)):
                p = self.shell(self.s_z(z), self.vref[0])
                q = self.shell(self.s_z(z), lerp(self.vref[0], self.vref[1], 0.75))
                e = max(p[0], q[0]) + o * 0.55 * k
                rings.append([(p[0] - 0.06, p[1] - 0.002, z), (e - 0.014, p[1] - 0.004, z), (e, p[1] + 0.012, z), (e - 0.004, p[1] + 0.034, z), (q[0] - 0.004, q[1], z)])
            self.add("plastic", self._sheet([[np.asarray(p, np.float64) for p in r] for r in rings], lambda m, c: m - c), DARK, 40)

    @staticmethod
    def _sheet(rings, want):
        """Offene Haut über gleich lange Punktreihen; Außenrichtung vom Mittelpunkt des Rings weg."""
        out = []
        for a, b in zip(rings, rings[1:]):
            c = (sum(a) + sum(b)) / (2 * len(a))
            for k in range(len(a) - 1):
                m = (a[k] + a[k + 1] + b[k] + b[k + 1]) / 4
                out += facing([[a[k], a[k + 1], b[k + 1]], [a[k], b[k + 1], b[k]]], want(m, c))
        return out

    def _spoiler(self):
        sp = self.s.get("spoiler")
        if not sp:
            return
        col = (self.mat("gloss"), PIANO) if sp.get("black") else (self.paint, None)
        name = "gloss" if sp.get("black") else "paint"
        del col
        if sp["kind"] == "roof":                     # Dachkantenspoiler: Flügel, der das Dach verlängert
            t = 2 * self.t_node[-2] - self.t_flat1
            X = self.half(t) - self.fil[1] * 0.4
            ln, dr = sp["length"], sp.get("drop", 0.03)
            rings = []
            for f in (0.0, 0.35, 0.7, 0.92, 1.0):
                p = self.roof(t, f * X)
                e = ln * (1.0 - 0.35 * max(0.0, (f - 0.7) / 0.3) ** 2)
                tilt = (self.roof(t, f * X) - self.roof(t - 0.06, f * X)) / 0.06
                q = p + np.array([0, tilt[1] * e - dr * 0.5, e])
                rings.append([p + (0, 0.001, -0.03), lerp(p, q, 0.6) + (0, 0.010, 0), q + (0, 0.004, -0.008), q + (0, -0.006, 0), lerp(p, q, 0.55) + (0, -0.026, 0), p + (0, -0.05, 0.02)])
            self.add(name, self._sheet(rings, lambda m, c: m - c), None if name == "paint" else PIANO, 40)
            side = [np.asarray(v) for v in rings[-1]]
            self.add(name, facing([[side[0], side[k], side[k + 1]] for k in range(1, 5)], (1, 0, 0)), None if name == "paint" else PIANO, 0)
        else:                                        # Abrisskante auf der Heckklappe
            h, ln = sp["height"], sp["length"]
            rings = []
            for q in (0.0, 0.3, 0.55, 0.75, 0.88):
                sv = self.S - q * (self.S - self.s_rear)
                p = self.edge(sv, 0.75)
                i = int(sv / self.S * 899)
                n = np.array([self.nx[i], 0, self.nz[i]]) if q else np.array([0, 0, 1.0])
                k = 1.0 if q < 0.8 else 0.35
                a = p - n * ln
                a[1] = self.deck_y(max(a[0], 0), a[2]) + 0.001
                m = p - n * ln * 0.4
                rings.append([a, m + (0, h * 0.45 * k, 0), p + n * 0.012 + (0, h * k, 0), p + n * 0.018 + (0, h * k - 0.008, 0), p + n * 0.004 + (0, -0.012, 0)])
                for v in rings[-1]:
                    v[0] = max(v[0], 0.0) if q else 0.0
            self.add(name, self._sheet(rings, lambda m, c: np.array([0, m[1] - c[1] + 0.02, m[2] - c[2]])), None if name == "paint" else PIANO, 40)

    def _rear_doors(self):
        """Hecktüren eines Kastenwagens: Fuge in der Mitte, Scharniere, Griff."""
        pt, rp = self.shell_patch, self.roof_patch
        pt.ribbon(self.mat("plastic"), [(self.S, v) for v in np.linspace(self.v_row(1.35), self.v_top, 5)], 0.010, BLACK, 0.0015, mirror=False)
        rp.ribbon(self.mat("plastic"), [(t, 0.0) for t in np.linspace(self.T - 0.005, self.t_flat1, 6)], 0.010, BLACK, 0.0015, mirror=False)
        self.edge_line = None
        yb = self.v_row(5.0)
        self.add("plastic", rbox(self.shell(self.S - 0.10, yb) + (0, 0, 0.012), (0.15, 0.032, 0.026), 0.006), DARK, 30, False)
        for r in (1.9, 4.6):
            sv = self.S - 0.80 * (self.S - self.s_rear)
            self.add("plastic", rbox(pt.lift(sv, self.v_row(r), 0.006), (0.03, 0.055, 0.05), 0.008), DARK, 30)

    # ------------------------------------------------------------------ Räder und Zusammenbau
    def wheel_specs(self):
        x = self.hw + self.s["flare"] - self.s["tire"] / 2 - self.s.get("wheel_in", 0.012)
        return {"fl": (-x, self.zf), "fr": (x, self.zf), "rl": (-x, self.zr), "rr": (x, self.zr)}

    def build(self):
        self._profile_early()
        self.build_shell()
        self.build_cabin()
        if self.detail:
            self.build_trim()
            for fn in self.s.get("extras", ()):
                fn(self)
        return self

    def _profile_early(self):
        """Die Dachhöhe braucht schon der Fuß der Kabine."""
        self.y_roof = max(p[1] for p in self.s["roof"])


from car_specs import SPECS  # noqa: E402


def assemble(name, near, far, spec, folder, extra=None):
    """Knoten Body, Far und Räder schreiben; `extra`: weitere Wurzeln der Datei."""
    for (x, z) in far.wheel_specs().values():
        build_wheel(far.mesh, MATS, spec, 1 if x > 0 else -1, (x, spec["radius"], z), 0)
    root = Node(name)
    root.add(Node("Body", near.mesh.primitives()))
    root.add(Node("Far", far.mesh.primitives()))
    wheels = 0
    for wid, (x, z) in near.wheel_specs().items():
        wm = Mesh()
        build_wheel(wm, MATS, spec, 1 if x > 0 else -1)
        wheels = max(wheels, wm.count())
        root.add(Node("Wheel_" + wid, wm.primitives(), translation=(x, spec["radius"], z)))
    size = Writer().write(Path(folder) / f"{name}.glb", [root, *(extra or [])])
    lo, hi = near.mesh.bounds()
    ext = hi - lo
    verts = sum(len(p.position) for p in root.children[0].mesh)
    n, f = near.mesh.count(), far.mesh.count()
    note = "".join(f"  ÜBER DEM BUDGET ({k})" for k, v, m in (("Karosserie", n, 7000), ("Rad", wheels, 1100), ("fern", f, 1299)) if v > m)
    print(f"  {name}: {size / 1024:.0f} KB, Karosserie {n} Dreiecke / {verts} Ecken, Rad {wheels}, fern {f}, Maße {ext[0]:.2f} × {ext[1]:.2f} × {ext[2]:.2f} m, unten {lo[1]:.2f}{note}")
    return root


def build_model(name, folder=OUT):
    spec = SPECS[name]
    near = Car(name, spec, 1).build()
    far = Car(name, spec, 0).build()
    return assemble(name, near, far, spec, folder)


if __name__ == "__main__":
    folder = OUT
    names = []
    for a in sys.argv[1:]:
        if a.startswith("--ziel="):
            folder = Path(a[7:])
        else:
            names.append(a)
    for nm in names or SPECS:
        build_model(nm, folder)
