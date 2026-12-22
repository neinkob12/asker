#!/usr/bin/env python3
"""Baut alle Pkw und den Transporter (assets/vehicles/<modell>.glb) aus Grundformen, ohne Blender (Auftrag 56, Strang `autos`).

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_cars.py [modell …] [--ziel=<Ordner>]

Bis Auftrag 55 kamen diese Modelle aus dem Browser-Spiel (`export_models.py`); für das Godot-Spiel sind sie jetzt eigene, flachere,
breitere Autos mit Keilform. Low Poly bleibt, keine echten Marken, keine Schriftzüge.

So entsteht ein Auto (vorn ist -Z, y hoch, rechts +X, nur die rechte Hälfte wird gerechnet und gespiegelt):

* **Mantel**: ein Gitter aus Spalten (einmal herum, von der Mitte vorn über die Ecke und die Seite bis zur Mitte hinten) und sieben
  Reihen (Unterkante, Schwellerkante, Stoßfänger, Sicke, zwei Lichtkanten, Schulter). Über den Rädern folgen die unteren Reihen dem
  Radausschnitt und stehen als Kotflügel heraus. Grill, Lufteinlass, Leuchten und Kennzeichen sind Felder dieses Gitters.
* **Deckel**: Haube, Schulterfläche und Heckklappe zwischen den Schulterkanten.
* **Kabine**: Seitenprofil aus wenigen Punkten, Scheiben als dunkles Glas, Säulen und Rahmen in Wagenfarbe.
* **Räder** einzeln (Knoten `Wheel_fl …`), Nabe im Ursprung.

Knoten: "Body", "Far" (grobe Stufe, Räder eingebacken), "Wheel_fl/fr/rl/rr". Material-Namen wie in `CarModels` erwartet: paint, glass
(nur echte Scheiben: `CarDamage` liest daran ab, wo die Haube endet), light_front, light_rear, metal, plastic, sign.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import mapbox_earcut as earcut
import numpy as np
from shapely.geometry import LineString, MultiPolygon, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, str(Path(__file__).parent))
from glb import Material, Node, Writer  # noqa: E402
from meshkit import Soup  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets/vehicles"

WHITE = (1.0, 1.0, 1.0)
DARK = (0.022, 0.024, 0.027)        # Kunststoff: Gitter, Lippen, Schweller (linear)
BLACK = (0.008, 0.009, 0.010)       # tiefe Öffnungen, Fugen
RUBBER = (0.012, 0.012, 0.013)
PIANO = (0.014, 0.015, 0.018)
SILVER = (0.62, 0.64, 0.67)
ANTHRA = (0.10, 0.105, 0.115)
PLATE = (0.80, 0.80, 0.76)
LENS = (0.80, 0.83, 0.88)           # Linsen
BROW = (0.50, 0.53, 0.58)           # Tagfahrlicht, die helle Braue
RED = (0.30, 0.006, 0.006)          # Rückleuchten, oben hell und unten dunkel
RED_DARK = (0.11, 0.004, 0.004)
PLATE_BLUE = (0.01, 0.05, 0.35)

EMIT = dict(roughness=0.2)
MATS = {
    "glass": Material("glass", (0.045, 0.06, 0.075, 1.0), metallic=0.0, roughness=0.06),
    "plastic": Material("plastic", (1, 1, 1, 1.0), metallic=0.0, roughness=0.55),
    "metal": Material("metal", (1, 1, 1, 1.0), metallic=0.8, roughness=0.32),
    "light_front": Material("light_front", (1, 1, 1, 1.0), roughness=0.2, emissive=(1.0, 0.95, 0.8)),
    "light_rear": Material("light_rear", (1, 1, 1, 1.0), roughness=0.3, emissive=(1.0, 0.035, 0.02)),
    "sign": Material("sign", (1.0, 0.86, 0.35, 1.0), roughness=0.6, emissive=(1.0, 0.55, 0.1)),
}

ROWS = 7                            # Unterkante, Lippe, Stoßfänger, Sicke, Licht unten/oben, Schulter
R_LOW, R_LIP, R_MID, R_CREASE, R_L1, R_L2, R_TOP = range(ROWS)
FRONT_X = [0.0, 0.24, 0.47, 0.74, 0.91]      # Spalten der Frontmaske als Anteil der halben Breite
DECK_K = [0.0, 0.25, 0.5, 0.74, 0.91, 1.0]   # Teilung der Haube quer (gleich viele Punkte wie die Front bis zur Ecke)


def lerp(a, b, t):
    return a + (b - a) * t


class Car:
    def __init__(self, name, spec, detail=1):
        self.name = name
        self.s = spec
        self.detail = detail
        self.soup = Soup()
        self.paint = Material("paint", (*spec.get("color", (0.5, 0.5, 0.5)), 1.0), metallic=0.35, roughness=0.32)
        self.L = spec["length"]
        self.hw = spec["half_width"]
        self.zf, self.zr = spec["axles"]
        self.r = spec["radius"]
        self.arch_r = self.r + spec.get("arch_gap", 0.055)
        self.front_z = -self.L / 2
        self.rear_z = self.L / 2
        self._columns()

    # ------------------------------------------------------------------ Flächen ausgeben (rechts und gespiegelt links)
    def mat(self, m):
        return self.paint if m == "paint" else MATS[m]

    def _shade(self, tris, color):
        """Farbe je Ecke: Lack bekommt eine leichte Verdunkelung nach unten (Verdeckung), der Rest seine Farbe."""
        n = len(tris) * 3
        if color is None:
            y = np.asarray(tris, np.float32).reshape(-1, 3)[:, 1]
            t = np.clip((y - 0.12) / 0.5, 0, 1)
            g = 0.62 + 0.38 * t * t * (3 - 2 * t)
            return np.repeat(g[:, None], 3, axis=1).astype(np.float32)
        return np.tile(np.asarray(color, np.float32), (n, 1))

    def tris(self, m, tris, want=None, color=None, mirror=True):
        out = []
        for t in tris:
            a, b, c = (np.asarray(v, np.float64) for v in t)
            n = np.cross(b - a, c - a)
            ln = np.linalg.norm(n)
            if ln < 1e-7:
                continue
            if want is not None and float(np.dot(n, want)) < 0:
                b, c = c, b
            out.append([a, b, c])
        if not out:
            return
        if mirror:
            flip = np.array([-1.0, 1.0, 1.0])
            out += [[a * flip, c * flip, b * flip] for a, b, c in out]
        self.soup.tri_list(self.mat(m), out, self._shade(out, color))

    def quad(self, m, a, b, c, d, want, color=None, mirror=True):
        self.tris(m, [[a, b, c], [a, c, d]], want, color, mirror)

    def hexa(self, m, p, color=None, mirror=True):
        """Achteck-Körper: p[0..3] unten (umlaufend), p[4..7] oben; Flächen zeigen von der Mitte weg."""
        p = [np.asarray(v, np.float64) for v in p]
        mid = sum(p) / 8.0
        for f in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            q = [p[i] for i in f]
            self.quad(m, *q, want=sum(q) / 4.0 - mid, color=color, mirror=mirror)

    def box(self, m, c, size, color=None, mirror=True):
        x, y, z = (v / 2 for v in size)
        self.hexa(m, [(c[0] + i * x, c[1] + j * y, c[2] + k * z) for j in (-1, 1) for i, k in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                  color, mirror)

    # ------------------------------------------------------------------ Mantel: Spalten und Reihen
    def plan_x(self, z):
        """Halbe Breite in der Draufsicht (an der Sicke), nach vorn und hinten eingezogen, Taille in der Mitte."""
        pts = self.s["plan"]
        return self.hw * float(np.interp(z, [self.front_z + p[0] if p[0] >= 0 else self.rear_z + p[0] for p in pts], [p[1] for p in pts]))

    def row_y(self, z):
        s = self.s
        zs = [self.front_z, self.front_z + s.get("nose", 0.45), self.zf + self.arch_r + 0.1, self.zr - self.arch_r - 0.1,
              self.rear_z - s.get("tail", 0.35), self.rear_z]
        front, cowl, mid_f, mid_r, tail, rear = (s["rows"][k] for k in ("front", "corner", "mid_f", "mid_r", "tail", "rear"))
        return np.array([np.interp(z, zs, [front[i], cowl[i], mid_f[i], mid_r[i], tail[i], rear[i]]) for i in range(ROWS)])

    def _columns(self):
        s = self.s
        d = self.detail
        cols = []                                  # (x, z, nx, nz) am breitesten Punkt
        depth = s["front_curve"]                   # Rücksprung der Front bei FRONT_X
        for f, dz in zip(FRONT_X, depth):
            cols.append([f * self.hw, self.front_z + dz])
        z_side0 = self.front_z + s["corner_f"]     # ab hier Seite
        side = [z_side0]
        seg = 9 if d else 3
        for hub in (self.zf, self.zr):
            side.append(hub - self.arch_r - 0.03)
            for k in range(seg + 1):
                a = math.radians(-8 + 196 * k / seg)
                side.append(hub - self.arch_r * math.cos(a))
            side.append(hub + self.arch_r + 0.03)
        mid = [self.zf + self.arch_r + 0.03, self.zr - self.arch_r - 0.03]
        if d:
            side += [lerp(mid[0], mid[1], 0.33), lerp(mid[0], mid[1], 0.66)]
        side.append(self.rear_z - s["corner_r"])
        # Bogen: Endspalten knapp außerhalb liegen innen, deshalb nach Lage sortieren und zu enge Paare trennen
        side = sorted(side)
        clean = [side[0]]
        for z in side[1:]:
            if z - clean[-1] > 0.006:
                clean.append(z)
        self.side_z = clean
        for z in clean:
            cols.append([self.plan_x(z), z])
        for f, dz in zip(FRONT_X[::-1], s["rear_curve"][::-1]):
            cols.append([f * self.hw, self.rear_z - dz])
        self.n_front = len(FRONT_X)
        self.i_side0 = self.n_front
        self.i_side1 = self.n_front + len(clean) - 1
        self.cols = np.array(cols)
        n = len(cols)
        # Normalen im Grundriss
        nrm = np.zeros((n, 2))
        for i in range(n):
            a, b = self.cols[max(i - 1, 0)], self.cols[min(i + 1, n - 1)]
            t = b - a
            v = np.array([t[1], -t[0]])
            nrm[i] = v / max(np.linalg.norm(v), 1e-6)
        nrm[0] = (0, -1)
        nrm[-1] = (0, 1)
        self.nrm = nrm
        self.grid = np.zeros((ROWS, n, 3))
        for i in range(n):
            self.grid[:, i] = self._column_points(i)

    def arch_y(self, z):
        """Höhe des Radausschnitts an der Stelle z, None außerhalb."""
        for hub in (self.zf, self.zr):
            u = (z - hub) / self.arch_r
            if abs(u) < 1.0:
                return self.r + math.sqrt(1 - u * u) * self.arch_r * self.s.get("arch_flat", 1.0), abs(u), hub
        return None

    def _column_points(self, i):
        s = self.s
        x, z = self.cols[i]
        nx, nz = self.nrm[i]
        side = self.i_side0 <= i <= self.i_side1
        y = self.row_y(z).copy()
        if not side:
            f = x / self.hw
            slant = s.get("light_slant_f" if nz < 0 else "light_slant_r", 0.0)
            y[R_CREASE] += slant * f * f
            y[R_L1] += slant * f * f * 0.9
            y[R_L2] += slant * f * f * 0.75
        wz = nz * nz
        wx = 1.0 - wz
        inset = np.array(s["inset_front" if nz < 0 else "inset_rear"]) * wz + np.array(s["inset_side"]) * wx
        flare = np.zeros(ROWS)
        a = self.arch_y(z) if side else None
        if side:
            # Kotflügel: über dem Rad stehen die unteren Reihen heraus, nach vorn und hinten läuft das weich aus
            u = min(abs(z - hub) for hub in (self.zf, self.zr)) / self.arch_r
            w = float(np.clip((1.32 - u) / 0.42, 0.0, 1.0))
            w = w * w * (3 - 2 * w)
            flare = np.array([1.0, 1.0, 0.66, 0.36, 0.16, 0.05, 0.0]) * s["flare"] * w
            inset = lerp(inset, np.minimum(inset, [0, 0, 0.01, 0.01, 0.02, 0.04, 9]), w)
        if a is not None:
            ay, u, _hub = a
            gap = s.get("lip", 0.045)
            y[R_LOW] = max(ay, y[R_LOW])
            y[R_LIP] = max(y[R_LOW] + gap, y[R_LIP] if u > 0.97 else 0)
            y[R_TOP] = max(y[R_TOP], y[R_LIP] + 0.065)       # der Kotflügel wölbt sich notfalls über die Haubenlinie
            room = y[R_TOP] - y[R_LIP]
            for k, share in ((R_MID, 0.18), (R_CREASE, 0.40), (R_L1, 0.62), (R_L2, 0.80)):
                y[k] = max(y[k], y[R_LIP] + room * share)
        pts = np.zeros((ROWS, 3))
        for r in range(ROWS):
            off = flare[r] - inset[r]
            pts[r] = (max(x + nx * off, 0.0) if i not in (0, len(self.cols) - 1) else 0.0, y[r], z + nz * off)
        return pts

    def cell(self, r, i):
        g = self.grid
        return g[r, i], g[r, i + 1], g[r + 1, i + 1], g[r + 1, i]

    def want(self, i):
        n = (self.nrm[i] + self.nrm[i + 1]) / 2
        return np.array([n[0], 0.05, n[1]])

    def region(self, r0, r1, i0, i1, m, color=None, depth=0.0, wall=None):
        """Feld des Gitters mit eigenem Material, auf Wunsch eingelassen (Wände ringsum)."""
        for r in range(r0, r1):
            for i in range(i0, i1):
                self.taken.add((r, i))
        g = self.grid.copy()
        if depth:
            for i in range(i0, i1 + 1):
                g[r0:r1 + 1, i, 0] -= self.nrm[i][0] * depth
                g[r0:r1 + 1, i, 2] -= self.nrm[i][1] * depth
        for r in range(r0, r1):
            for i in range(i0, i1):
                self.quad(m, g[r, i], g[r, i + 1], g[r + 1, i + 1], g[r + 1, i], self.want(i), color)
        if depth and self.detail:
            wm, wc = wall or ("plastic", DARK)
            for i in range(i0, i1):
                self.quad(wm, self.grid[r0, i], self.grid[r0, i + 1], g[r0, i + 1], g[r0, i], (0, 1, 0), wc)
                self.quad(wm, self.grid[r1, i], self.grid[r1, i + 1], g[r1, i + 1], g[r1, i], (0, -1, 0), wc)
            for i, sg in ((i0, 1), (i1, -1)):
                if self.cols[i][0] < 0.01:
                    continue
                t = self.cols[min(i + 1, len(self.cols) - 1)] - self.cols[max(i - 1, 0)]
                for r in range(r0, r1):
                    self.quad(wm, self.grid[r, i], self.grid[r + 1, i], g[r + 1, i], g[r, i], (sg * t[0], 0, sg * t[1]), wc)
        return g

    def at(self, col, row):
        """Punkt auf dem Mantel mit gebrochener Spalte und Reihe."""
        i = int(min(max(col, 0), len(self.cols) - 1.001))
        r = int(min(max(row, 0), ROWS - 1.001))
        u, v = col - i, row - r
        g = self.grid
        return (g[r, i] * (1 - u) + g[r, i + 1] * u) * (1 - v) + (g[r + 1, i] * (1 - u) + g[r + 1, i + 1] * u) * v

    def col_at_z(self, z):
        zs = self.cols[self.i_side0:self.i_side1 + 1, 1]
        return self.i_side0 + float(np.interp(z, zs, range(len(zs))))

    def seam(self, z0, z1, row0, row1, w=0.012):
        """Senkrechte Fuge auf der Seite (dunkler Strich, 3 mm vor dem Lack), von (z0, row0) nach (z1, row1)."""
        n = max(2, int(round((row1 - row0) * 2)))
        pts = []
        for k in range(n + 1):
            t = k / n
            c = self.col_at_z(lerp(z0, z1, t))
            pts.append(self.at(c, lerp(row0, row1, t)) + np.array([0.003, 0, 0]))
        for a, b in zip(pts, pts[1:]):
            dz = np.array([0, 0, w])
            self.quad("plastic", a, a + dz, b + dz, b, (1, 0, 0), BLACK)

    def hseam(self, z0, z1, row, h=0.010, m="plastic", color=BLACK, off=0.003):
        """Waagerechte Linie auf der Seite entlang einer Reihe."""
        c0, c1 = self.col_at_z(z0), self.col_at_z(z1)
        stops = [c0] + [float(c) for c in range(int(math.ceil(c0 + 1e-6)), int(math.floor(c1 - 1e-6)) + 1)] + [c1]
        o = np.array([off, 0, 0])
        up = np.array([0, h, 0])
        for a, b in zip(stops, stops[1:]):
            p, q = self.at(a, row) + o, self.at(b, row) + o
            self.quad(m, p, q, q + up, p + up, (1, 0, 0), color)

    # ------------------------------------------------------------------ Aufbau
    def build_shell(self):
        s = self.s
        self.taken = set()
        last = len(self.cols) - 1
        i0, i1 = self.i_side0, self.i_side1
        low = s.get("low", "plastic")
        self._front()
        self._rear()
        clad = s.get("cladding", False)
        for i in range(last):
            for r in range(ROWS - 1):
                if (r, i) in self.taken:
                    continue
                a, b, c, d = self.cell(r, i)
                za = (self.cols[i][1] + self.cols[i + 1][1]) / 2
                in_arch = i0 <= i < i1 and self.arch_y(za) is not None
                m, col = "paint", None
                if r == R_LOW and (not in_arch or clad):
                    m, col = ("plastic", DARK) if low == "plastic" else ("paint", None)
                self.quad(m, a, b, c, d, self.want(i), col)
        # Radkästen: Laibung und Rückwand
        for hub in (self.zf, self.zr):
            idx = [i for i in range(i0, i1 + 1) if abs(self.cols[i][1] - hub) <= self.arch_r + 0.001]
            depth = s["tire"] + 0.16
            ins = [self.grid[R_LOW, i] - np.array([depth, 0, 0]) for i in idx]
            for k in range(len(idx) - 1):
                a, b = self.grid[R_LOW, idx[k]], self.grid[R_LOW, idx[k + 1]]
                mid = (a + b) / 2
                self.quad("plastic", a, b, ins[k + 1], ins[k], (0, self.r - mid[1], hub - mid[2]), BLACK)
            if not self.detail:
                continue
            for k in range(1, len(idx) - 1):
                self.tris("plastic", [[ins[0], ins[k], ins[k + 1]]], (1, 0, 0), BLACK)
        # Unterboden
        if not self.detail:
            return
        ys = [0.19 + s.get("lift", 0.0)] * 2
        x0 = self.hw - s["tire"] - 0.14
        for za, zb, xa in ((self.front_z + 0.18, self.zf - self.arch_r, self.hw * 0.86), (self.zf - self.arch_r, self.zf + self.arch_r, x0),
                           (self.zf + self.arch_r, self.zr - self.arch_r, self.hw * 0.95), (self.zr - self.arch_r, self.zr + self.arch_r, x0),
                           (self.zr + self.arch_r, self.rear_z - 0.18, self.hw * 0.86)):
            self.quad("plastic", (0, ys[0], za), (xa, ys[0], za), (xa, ys[1], zb), (0, ys[1], zb), (0, -1, 0), BLACK)

    def _front(self):
        s = self.s
        d = self.detail
        n = self.n_front
        g = s["face"]
        # unterer Lufteinlass
        i_in = g.get("intake", 3)
        self.region(R_LIP, R_MID, 0, i_in, "plastic", BLACK, 0.05 if d else 0)
        if d:
            for k in range(1, 3):       # zwei Lamellen
                row = lerp(R_LIP, R_MID, k / 3)
                self._bar(0, i_in, row, 0.012, 0.03, "plastic", DARK)
            # Einlass außen (Luftschlitz vor dem Rad)
            if g.get("side_intake", True):
                self.region(R_LIP, R_MID, 3, 4, "plastic", BLACK, 0.045)
                self._bar(3, 4, R_LIP + 0.55, 0.012, 0.02, "paint", None)
        # Grill
        gi = g.get("grille", 2)
        if gi:
            top = g.get("grille_top", R_L2)
            self.region(R_CREASE, top, 0, gi, "plastic", BLACK, 0.035 if d else 0)
            if g.get("grille_low", False):
                self.region(R_MID, R_CREASE, 0, gi, "plastic", BLACK, 0.035 if d else 0)
            if d:
                r0 = R_MID if g.get("grille_low", False) else R_CREASE
                bars = g.get("bars", 3)
                for k in range(1, bars + 1):
                    self._bar(0, gi, lerp(r0, top, k / (bars + 1)), 0.010, 0.018, "metal" if g.get("chrome") else "plastic",
                              SILVER if g.get("chrome") else DARK)
        # Scheinwerfer: dunkles Gehäuse, helle Braue oben, zwei Linsen
        li0, li1 = g.get("light", (2, n))
        lg = self.region(R_CREASE, R_L1, li0, li1, "plastic", PIANO, 0.02 if d else 0)
        self.region(R_L1, R_L2, li0, li1 + (1 if g.get("wrap", False) else 0), "light_front", BROW, 0.0)
        if d:
            for col in g.get("lenses", (2.5, 3.5)):
                i = int(col)
                p = [lerp(lerp(lg[R_CREASE, i], lg[R_CREASE, i + 1], u), lerp(lg[R_L1, i], lg[R_L1, i + 1], u), v)
                     for u, v in ((0.2, 0.18), (0.8, 0.18), (0.8, 0.86), (0.2, 0.86))]
                o = np.array([self.nrm[i][0], 0, self.nrm[i][1]]) * 0.008
                self.quad("light_front", *(q + o for q in p), want=self.want(i), color=LENS)
            # Kennzeichen vorn
            y = (self.grid[R_MID, 0, 1] + self.grid[R_CREASE, 0, 1]) / 2 if not g.get("grille_low") else self.grid[R_MID, 0, 1]
            zf = self.grid[R_MID, 0, 2] - 0.012
            self._plate(y, zf, -1)

    def _plate(self, y, z, sg):
        """Kennzeichen: dunkler Halter, helles Schild, blaues Feld, angedeutete Zeichen (kein lesbarer Text). `sg`: +1 hinten, −1 vorn."""
        self.box("plastic", (0, y, z), (0.53, 0.125, 0.014), DARK, mirror=False)
        self.box("plastic", (0, y, z + sg * 0.008), (0.50, 0.105, 0.010), PLATE, mirror=False)
        zf = z + sg * 0.0145

        def field(x0, x1, h, color):
            self.quad("plastic", (x0 * sg, y - h, zf), (x1 * sg, y - h, zf), (x1 * sg, y + h, zf), (x0 * sg, y + h, zf), (0, 0, sg), color, mirror=False)

        field(-0.25, -0.215, 0.05, PLATE_BLUE)
        for x in (-0.17, -0.02, 0.06, 0.13, 0.20):
            field(x - 0.022, x + 0.018, 0.031, BLACK)

    def _bar(self, i0, i1, row, h, out, m, color):
        """Schmale Leiste quer über ein Feld der Maske (steht `out` hinter der Oberfläche)."""
        for i in range(i0, i1):
            p, q = self.at(i, row), self.at(i + 0.999, row)
            for v, k in ((p, i), (q, i + 1)):
                v[0] -= self.nrm[k][0] * out
                v[2] -= self.nrm[k][1] * out
            u = np.array([0, h, 0])
            self.quad(m, p - u, q - u, q + u, p + u, self.want(i), color)

    def _rear(self):
        s = self.s
        d = self.detail
        t = s["back"]
        last = len(self.cols) - 1
        n = self.n_front
        # Diffusor
        self.region(R_LOW, R_LIP, last - (n - 1), last, "plastic", DARK, 0.0)
        if t.get("diffuser", True):
            self.region(R_LIP, R_MID, last - 3, last, "plastic", DARK, 0.05 if d else 0)
            if d:
                for x in t.get("fins", (0.12, 0.34)):
                    z = self.rear_z - s["inset_rear"][R_LIP]
                    self.box("plastic", (x, (self.grid[R_LOW, last, 1] + self.grid[R_MID, last, 1]) / 2, z - 0.05),
                             (0.018, self.grid[R_MID, last, 1] - self.grid[R_LOW, last, 1] - 0.02, 0.12), BLACK)
        # Rückleuchten: außen Leuchte über zwei Reihen, um die Ecke gezogen; auf Wunsch Lichtband
        lo = t.get("light", 3)                     # Spalten von der Mitte nach außen, ab der die Leuchte beginnt
        a, b = last - n - (1 if t.get("wrap", True) else 0), last - lo
        self.region(R_CREASE, R_L1, a, b, "plastic" if t.get("split", False) else "light_rear", PIANO if t.get("split", False) else RED_DARK)
        self.region(R_L1, R_L2, a, b, "light_rear", RED)
        if t.get("tall", False):
            self.region(R_L2, R_TOP, a, b, "light_rear", RED_DARK)
        if t.get("band", False):
            self.region(R_L1, R_L2, b, last, "light_rear", RED)
            self.region(R_CREASE, R_L1, b, last, "plastic", PIANO)
        if d:
            y = lerp(self.grid[R_MID, last, 1], self.grid[R_CREASE, last, 1], 0.5)
            zc = max(self.grid[R_MID, last, 2], self.grid[R_CREASE, last, 2]) + 0.008
            self._plate(y, zc, 1)
            for x in t.get("exhaust", (0.55,)):
                y = lerp(self.grid[R_LOW, last, 1], self.grid[R_MID, last, 1], 0.42)
                z = self.rear_z - s["inset_rear"][R_LIP] * 0.5
                self._pipe(x, y, z, t.get("pipe_r", 0.042))

    def _pipe(self, x, y, z, r, seg=8):
        ring = [(math.cos(2 * math.pi * k / seg), math.sin(2 * math.pi * k / seg)) for k in range(seg)]
        for k in range(seg):
            (c0, s0), (c1, s1) = ring[k], ring[(k + 1) % seg]
            out0 = [(x + c * r, y + s * r) for c, s in ((c0, s0), (c1, s1))]
            in0 = [(x + c * r * 0.78, y + s * r * 0.78) for c, s in ((c0, s0), (c1, s1))]
            want = (c0 + c1, s0 + s1, 0)
            self.quad("metal", (*out0[0], z - 0.16), (*out0[1], z - 0.16), (*out0[1], z), (*out0[0], z), want, SILVER)
            self.quad("metal", (*out0[0], z), (*out0[1], z), (*in0[1], z), (*in0[0], z), (0, 0, 1), SILVER)
            self.tris("plastic", [[(x, y, z - 0.03), (*in0[0], z - 0.03), (*in0[1], z - 0.03)]], (0, 0, 1), BLACK)

    # ------------------------------------------------------------------ Deckel (Haube, Schulter, Heck)
    def deck_y(self, z, k, edge_y):
        """Höhe der Deckfläche bei Anteil k der Breite: Wölbung, dazu die Haubensicke."""
        s = self.s
        c = float(np.interp(z, [self.front_z, self.front_z + 0.5, self.cowl(0)[2], self.tail_base()[2], self.rear_z],
                            [0.0, s["crown"] * 0.8, s["crown"], s["crown"] * 0.7, 0.0]))
        prof = float(np.interp(k, DECK_K, s.get("deck_profile", [1.0, 1.0, 0.92, 1.12, 0.42, 0.0])))
        return edge_y + c * prof

    def cowl(self, _k):
        z, y = self.s["roof"][0]
        return np.array([0, y, z])

    def tail_base(self):
        z, y = self.s["roof"][-1]
        return np.array([0, y, z])

    def build_deck(self):
        g = self.grid[R_TOP]
        i0, i1 = self.i_side0, self.i_side1
        zc, zt = self.cowl(0)[2], self.tail_base()[2]
        rows = []
        keep = list(range(i0, i1 + 1))
        for i in keep:
            edge = g[i]
            rows.append([np.array([k * edge[0], self.deck_y(edge[2], k, edge[1]), edge[2]]) for k in DECK_K])
        up = np.array([0, 1.0, 0])
        vent = self.s.get("vents", False)

        def cells(a, b, za, zb):
            for k in range(len(DECK_K) - 1):
                inside = k < 3 and za > zc + 0.12 and zb < zt - 0.12
                if inside:
                    continue                     # liegt unter der Kabine
                self.quad("paint", a[k], a[k + 1], b[k + 1], b[k], up)

        n = self.n_front
        # vorn und hinten: Streifen zwischen Maske und erstem Querschnitt
        for face, sec in (([g[i] for i in range(n)], rows[0]), ([g[len(self.cols) - 1 - i] for i in range(n)], rows[-1])):
            for k in range(n - 1):
                self.quad("paint", face[k], face[k + 1], sec[k + 1], sec[k], up)
            self.tris("paint", [[face[n - 1], sec[n], sec[n - 1]]], up)
        for a, b in zip(rows, rows[1:]):
            cells(a, b, a[0][2], b[0][2])
        self.deck_rows = rows
        if self.detail:
            self._deck_lines(rows, zc, zt, vent)

    def _deck_point(self, z, k):
        rows = self.deck_rows
        zs = [r[0][2] for r in rows]
        j = int(np.clip(np.searchsorted(zs, z) - 1, 0, len(zs) - 2))
        t = (z - zs[j]) / (zs[j + 1] - zs[j])
        kk = float(np.interp(k, DECK_K, range(len(DECK_K))))
        a = int(min(kk, len(DECK_K) - 1.001))
        u = kk - a
        p = rows[j][a] * (1 - u) + rows[j][a + 1] * u
        q = rows[j + 1][a] * (1 - u) + rows[j + 1][a + 1] * u
        return p * (1 - t) + q * t

    def _deck_strip(self, path, w, across, m="plastic", color=BLACK, off=0.005):
        """Dunkler Strich auf dem Deckel entlang von (z, k)-Punkten; `across`: Breite quer (x) oder längs (z)."""
        pts = [self._deck_point(z, k) + np.array([0, off, 0]) for z, k in path]
        dv = np.array([w, 0, 0]) if across == "x" else np.array([0, 0, w])
        for a, b in zip(pts, pts[1:]):
            self.quad(m, a, a + dv, b + dv, b, (0, 1, 0), color)

    def _deck_lines(self, rows, zc, zt, vent):
        z0, z1 = rows[0][0][2], rows[-1][0][2]
        # Fuge der Haube, längs
        zs = [r[0][2] for r in rows if z0 <= r[0][2] < zc]
        self._deck_strip([(z, 0.91) for z in zs + [zc]], -0.009, "x")
        if z1 - zt > 0.25 and not self.s.get("hatch", False):
            zs = [zt + 0.02] + [r[0][2] for r in rows if zt + 0.02 < r[0][2]]
            self._deck_strip([(z, 0.91) for z in zs], -0.009, "x")
        if vent:                                 # Lufthutzen auf der Haube
            for z in (lerp(z0, zc, 0.50), lerp(z0, zc, 0.60)):
                self._deck_strip([(z, 0.30), (z + 0.03, 0.62)], 0.035, "z", off=0.006)

    # ------------------------------------------------------------------ Kabine
    def base_line(self, z):
        """Fußpunkt der Kabinenseite auf dem Deckel (x, y)."""
        i = self.col_at_z(z)
        e = self.at(i, R_TOP)
        k = self.s["cabin_k"]
        zt = self.tail_base()[2]
        if z > zt - 0.9 and "cabin_k_rear" in self.s:
            k = lerp(k, self.s["cabin_k_rear"], np.clip((z - (zt - 0.9)) / 0.9, 0, 1))
        return e[0] * k, self.deck_y(z, k, e[1])

    def cab_x(self, z, y):
        bx, by = self.base_line(z)
        tumble = self.s["tumble"]
        return bx - max(y - by, -0.05) * tumble

    def side_pt(self, z, y, off=0.0):
        return np.array([self.cab_x(z, y) + off, y, z])

    def _tri_poly(self, poly):
        """Dreiecke (z, y) eines shapely-Polygons mit Löchern."""
        out = []
        polys = poly.geoms if isinstance(poly, MultiPolygon) else [poly]
        for p in polys:
            if p.is_empty or p.geom_type != "Polygon" or p.area < 1e-4:
                continue
            rings = [np.array(p.exterior.coords)[:-1]] + [np.array(h.coords)[:-1] for h in p.interiors]
            verts = np.concatenate(rings)
            ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
            idx = earcut.triangulate_float64(verts[:, :2].astype(np.float64), ends)
            out += [verts[idx[k:k + 3]] for k in range(0, len(idx), 3)]
        return out

    def side_poly(self, m, poly, color=None, off=0.0):
        self.tris(m, [[self.side_pt(v[0], v[1], off) for v in t] for t in self._tri_poly(poly)], (1, 0.2, 0), color)

    def build_cabin(self):
        s = self.s
        d = self.detail
        roof = [list(p) for p in s["roof"]]                    # (z, y) von der Haube bis zum Heck
        # Fußpunkte liegen auf dem Deckel
        for p in (roof[0], roof[-1]):
            p[1] = self.base_line(p[0])[1] - 0.004
        prof = roof
        base = []
        zs = np.linspace(prof[-1][0], prof[0][0], 7 if d else 3)[1:-1]
        for z in zs:
            base.append((z, self.base_line(z)[1] - 0.004))
        side = Polygon([tuple(p) for p in prof] + base)
        m = s.get("frame", 0.05)
        # Fenster: Seite ohne Rahmen, unten knapp über der Schulter
        win = side.buffer(-m, join_style=2)
        belt = Polygon([(prof[0][0] - 1, 0)] + [(z, self.base_line(z)[1] + s.get("belt", 0.03)) for z in np.linspace(prof[0][0], prof[-1][0], 9)]
                       + [(prof[-1][0] + 1, 0)])
        win = side.buffer(-m * 0.9, join_style=2).difference(belt)
        blocks = {"paint": [], "plastic": []}
        for zb, zt, w, mat in s["pillars"]:
            y0, y1 = 0.5, 3.0
            yb, yt = s["win_y"]
            sl = (zt - zb) / (yt - yb)
            a0, a1 = zb + sl * (y0 - yb), zb + sl * (y1 - yb)
            w2 = 5.0 if w is None else w
            blocks[mat].append(Polygon([(a0, y0), (a0 + w2, y0), (a1 + w2, y1), (a1, y1)]))
        paint_b = unary_union(blocks["paint"]) if blocks["paint"] else Polygon()
        win = win.difference(paint_b)
        if isinstance(win, MultiPolygon):
            win = unary_union([p for p in win.geoms if p.area > 0.01])
        win = win.buffer(-0.012, join_style=1, quad_segs=2).buffer(0.012, join_style=1, quad_segs=2).simplify(0.004)
        dark_b = unary_union(blocks["plastic"]).intersection(win) if blocks["plastic"] else Polygon()
        self.side_poly("paint", side.difference(win))
        self.side_poly("glass", win.difference(dark_b), WHITE)
        if not dark_b.is_empty:
            self.side_poly("plastic", dark_b, PIANO)
        if d and s.get("trim", True):
            # Zierleiste an der Unterkante der Scheiben
            polys = win.geoms if isinstance(win, MultiPolygon) else [win]
            for p in polys:
                z0, _, z1, _ = p.bounds
                stops = np.linspace(z0 + 0.02, z1 - 0.02, 6)
                for a, b in zip(stops, stops[1:]):
                    ya, yb2 = (self.base_line(z)[1] + s.get("belt", 0.03) - 0.008 for z in (a, b))
                    tm, tc = ("metal", SILVER) if s.get("trim") == "chrome" else ("plastic", PIANO)
                    self.quad(tm, self.side_pt(a, ya, 0.004), self.side_pt(b, yb2, 0.004), self.side_pt(b, yb2 + 0.016, 0.004),
                              self.side_pt(a, ya + 0.016, 0.004), (1, 0, 0), tc)
        # Frontscheibe, Dach, Heckscheibe: Querschnitte an den Profilpunkten
        fr = [0.0, 0.45, 0.86, 1.0]
        crown = s.get("roof_crown", 0.035)
        bow_f, bow_r = s.get("bow", (0.09, 0.05))
        n = len(prof)

        def section(j):
            z, y = prof[j]
            x = self.cab_x(z, y)
            out = []
            for f in fr:
                c = 1 - f * f
                bow = -bow_f * c * (1.0 if j == 0 else 0.55) if j <= 1 else (bow_r * c * (1.0 if j == n - 1 else 0.5) if j >= n - 2 else 0.0)
                up = crown * c if 0 < j < n - 1 else 0.0
                zz = z + bow
                if j in (0, n - 1):              # Fuß der Scheibe liegt auf dem Deckel
                    yy = self._deck_point(zz, f * s["cabin_k"])[1] - 0.004 if hasattr(self, "deck_rows") else y
                else:
                    yy = y + up
                out.append(np.array([f * x, yy, zz]))
            return out

        secs = [section(j) for j in range(n)]
        self.roof_secs = secs
        roof_m = ("plastic", PIANO) if s.get("roof_black") else ("paint", None)
        for j in range(n - 1):
            a, b = secs[j], secs[j + 1]
            want = np.array([0, 1.0, -0.6 if j == 0 else (0.6 if j == n - 2 else 0.0)])
            if j in (0, n - 2) and not (j == n - 2 and s.get("no_rear_glass")):
                lo, hi = (a, b) if j == 0 else (b, a)
                t0, t1 = s.get("screen", (0.05, 0.95)) if j == 0 else s.get("rear_screen", (0.10, 0.94))
                w0 = [lerp(p, q, t0) for p, q in zip(lo, hi)]
                w1 = [lerp(p, q, t1) for p, q in zip(lo, hi)]
                edge = 0.93
                eo = [lerp(p[0], p[1], 0) for p in ()]
                for k in range(3):
                    self.quad("plastic" if j == 0 else "paint", lo[k], lo[k + 1], w0[k + 1], w0[k], want, DARK if j == 0 else None)
                    self.quad(roof_m[0], w1[k], w1[k + 1], hi[k + 1], hi[k], want, roof_m[1])
                e0, e1 = lerp(w0[2], w0[3], edge - 0.35), lerp(w1[2], w1[3], edge - 0.35)
                for k in range(2):
                    self.quad("glass", w0[k], w0[k + 1], w1[k + 1], w1[k], want, WHITE)
                self.quad("glass", w0[2], e0, e1, w1[2], want, WHITE)
                self.quad("paint", e0, w0[3], w1[3], e1, want)
                if d and j == 0:                 # Scheibenwischer
                    for x0, x1 in ((0.08, 0.62),):
                        p, q = lerp(w0[0], w0[2], x0), lerp(w0[1], w0[2], x1)
                        o = np.array([0, 0.006, -0.012])
                        self.quad("plastic", p + o, q + o, q + o + (0, 0.022, 0.018), p + o + (0, 0.022, 0.018), want, BLACK)
            else:
                for k in range(3):
                    self.quad(roof_m[0], a[k], a[k + 1], b[k + 1], b[k], want, roof_m[1])

    # ------------------------------------------------------------------ Anbauteile
    def build_trim(self):
        s = self.s
        # Türfugen
        for z0, z1, r0, r1 in s["seams"]:
            self.seam(z0, z1, r0, r1)
        z_a, z_b = s["door_low"]
        self.hseam(z_a, z_b, R_LIP + 0.12, 0.010)
        # Fugen in der Kabinenwand (Transporter) und Scheuerleiste
        for z in s.get("cabin_seams", ()):
            ya = self.base_line(z)[1]
            yb = float(np.interp(z, [p[0] for p in s["roof"]], [p[1] for p in s["roof"]])) - 0.03
            a, b = self.side_pt(z, ya, 0.004), self.side_pt(z, yb, 0.004)
            w = np.array([0, 0, 0.012])
            self.quad("plastic", a, a + w, b + w, b, (1, 0, 0), BLACK)
        if s.get("rear_doors", False):           # Fuge zwischen den Hecktüren
            zr = self.rear_z + 0.004
            yb = self.grid[R_TOP, len(self.cols) - 1, 1]
            top, low = self.roof_secs[-2][0], self.roof_secs[-1][0]
            o = np.array([0, 0, 0.004])
            self.quad("plastic", (0, 0.40, zr), (0.008, 0.40, zr), (0.008, yb, zr), (0, yb, zr), (0, 0, 1), BLACK)
            self.quad("plastic", low + o, low + o + (0.008, 0, 0), top + o + (0.008, 0, 0), top + o, (0, 0, 1), BLACK)
            self.box("plastic", (0.10, yb - 0.06, zr + 0.008), (0.14, 0.03, 0.02), DARK, mirror=False)
        if s.get("rub", False):
            self.hseam(self.zf + self.arch_r + 0.06, self.zr - self.arch_r - 0.06, R_MID + 0.1, 0.075, "plastic", DARK, 0.008)
        # Griffe
        for z in s["handles"]:
            p = self.at(self.col_at_z(z), R_L1 + 0.1)
            self.hexa("metal" if s.get("trim") == "chrome" else "paint",
                      [p + v for v in ((-0.01, -0.012, -0.09), (0.028, -0.008, -0.08), (0.028, -0.008, 0.08), (-0.01, -0.012, 0.09),
                                       (-0.01, 0.018, -0.09), (0.024, 0.014, -0.08), (0.024, 0.014, 0.08), (-0.01, 0.018, 0.09))],
                      SILVER if s.get("trim") == "chrome" else None)
        # Spiegel
        z, y = s["mirror"]
        bx = self.cab_x(z, y)
        w, h, l = s.get("mirror_size", (0.17, 0.115, 0.15))
        x0 = bx + 0.045
        self.hexa("paint", [(x0, y - h * 0.35, z - l * 0.25), (x0 + w, y - h * 0.4, z + l * 0.05), (x0 + w, y - h * 0.4, z + l * 0.5), (x0, y - h * 0.5, z + l * 0.5),
                            (x0 + 0.02, y + h * 0.35, z - l * 0.1), (x0 + w * 0.94, y + h * 0.3, z + l * 0.15), (x0 + w * 0.94, y + h * 0.42, z + l * 0.5), (x0, y + h * 0.5, z + l * 0.5)])
        self.quad("metal", (x0 + 0.015, y - h * 0.38, z + l * 0.51), (x0 + w - 0.015, y - h * 0.3, z + l * 0.51),
                  (x0 + w * 0.92, y + h * 0.33, z + l * 0.51), (x0 + 0.012, y + h * 0.4, z + l * 0.51), (0, 0, 1), (0.35, 0.4, 0.45))
        self.hexa("plastic", [(bx - 0.03, y - h * 0.62, z), (x0 + 0.05, y - h * 0.45, z), (x0 + 0.05, y - h * 0.45, z + 0.06), (bx - 0.03, y - h * 0.62, z + 0.06),
                              (bx - 0.03, y - h * 0.40, z), (x0 + 0.05, y - h * 0.25, z), (x0 + 0.05, y - h * 0.25, z + 0.06), (bx - 0.03, y - h * 0.40, z + 0.06)], DARK)
        # Frontlippe
        if s.get("splitter", 0) > 0:
            o = s["splitter"]
            for i in range(self.n_front):
                a, b = self.grid[R_LOW, i], self.grid[R_LOW, i + 1]
                ao = a + np.array([self.nrm[i][0], 0, self.nrm[i][1]]) * (s["inset_front"][R_LOW] + o)
                bo = b + np.array([self.nrm[i + 1][0], 0, self.nrm[i + 1][1]]) * ((s["inset_front"][R_LOW] + o) if i + 1 < self.n_front else 0.02)
                ao[0] = max(ao[0], 0.0) if i else 0.0
                t = np.array([0, 0.022, 0])
                self.quad("plastic", a + t, b + t, bo + t, ao + t, (0, 1, 0), DARK)
                self.quad("plastic", a, b, bo, ao, (0, -1, 0), BLACK)
                self.quad("plastic", ao, bo, bo + t, ao + t, self.want(i), DARK)
        # Schwellerleiste
        if s.get("skirt", 0) > 0:
            o = s["skirt"]
            z0, z1 = self.zf + self.arch_r + 0.05, self.zr - self.arch_r - 0.05
            a, b = self.at(self.col_at_z(z0), R_LOW), self.at(self.col_at_z(z1), R_LOW)
            self.hexa("plastic", [a + (-0.05, 0, 0), a + (o * 0.6, 0, 0), b + (o, 0, 0), b + (-0.05, 0, 0),
                                  a + (-0.02, 0.05, 0.04), a + (o * 0.4, 0.03, 0.04), b + (o * 0.8, 0.04, -0.04), b + (-0.02, 0.05, -0.04)], DARK)
        self._spoiler()
        if s.get("rails"):
            secs = self.roof_secs
            for j in range(1, len(secs) - 2):
                a, b = secs[j][2], secs[j + 1][2]
                self.hexa("metal", [a + (0.0, 0.0, 0.05 if j == 1 else 0), a + (0.035, 0.0, 0.05 if j == 1 else 0), b + (0.035, 0.0, 0), b + (0, 0.0, 0),
                                    a + (0.0, 0.035, 0.11 if j == 1 else 0), a + (0.03, 0.035, 0.11 if j == 1 else 0), b + (0.03, 0.035, 0), b + (0, 0.035, 0)], ANTHRA)
        if s.get("taxi"):
            j = 1
            top = max(p[1] for sec in self.roof_secs for p in sec)
            z = (self.roof_secs[1][0][2] + self.roof_secs[2][0][2]) / 2 + 0.1
            self.box("plastic", (0, top + 0.012, z), (0.50, 0.04, 0.17), DARK, mirror=False)
            self.hexa("sign", [(-0.23, top + 0.03, z - 0.075), (0.23, top + 0.03, z - 0.075), (0.23, top + 0.03, z + 0.075), (-0.23, top + 0.03, z + 0.075),
                               (-0.20, top + 0.15, z - 0.045), (0.20, top + 0.15, z - 0.045), (0.20, top + 0.15, z + 0.045), (-0.20, top + 0.15, z + 0.045)], WHITE, mirror=False)

    def _spoiler(self):
        sp = self.s.get("spoiler")
        if not sp:
            return
        if sp["kind"] == "roof":                 # Dachkantenspoiler
            sec = self.roof_secs[-2]
            ln, th = sp["length"], 0.03
            for k in range(3):
                a, b = sec[k], sec[k + 1] * (np.array([1.0 if k < 2 else 0.97, 1, 1]))
                drop = np.array([0, -sp.get("drop", 0.03), ln])
                self.hexa("paint", [a - (0, th, 0.03), b - (0, th, 0.03), b + drop - (0, 0.012, 0.03 * k), a + drop - (0, 0.012, 0),
                                    a + (0, 0.008, -0.05), b + (0, 0.008, -0.05), b + drop + (0, 0.012, -0.03 * k), a + drop + (0, 0.012, 0)])
        else:                                    # Abrisskante auf der Heckklappe
            g = self.grid[R_TOP]
            last = len(self.cols) - 1
            for i in range(last - 3, last):
                a, b = g[i], g[i + 1]
                h, ln = sp["height"], sp["length"]
                self.hexa("paint" if not sp.get("black") else "plastic",
                          [a + (0, -0.02, -ln), b + (0, -0.02, -ln), b + (0, -0.01, 0.01), a + (0, -0.01, 0.01),
                           a + (0, 0.0, -ln), b + (0, 0.012, -ln), b + (0, h, 0.03), a + (0, h * 0.85, 0.03)],
                          DARK if sp.get("black") else None)

    # ------------------------------------------------------------------ Räder
    def wheel_specs(self):
        x = self.hw + self.s["flare"] - self.s["tire"] / 2 - self.s.get("wheel_in", 0.012)
        return {"fl": (-x, self.zf), "fr": (x, self.zf), "rl": (-x, self.zr), "rr": (x, self.zr)}

    def wheel(self, soup, side, center=(0, 0, 0), detail=1):
        """Rad mit Nabe in `center`; `side` +1 rechts (außen +X), −1 links."""
        s = self.s
        r, w = self.r, s["tire"]
        rim = r - s.get("sidewall", 0.085)
        seg = 24 if detail else 8
        c = np.asarray(center, np.float64)

        def pt(x, rad, a):
            return c + np.array([side * x, math.sin(a) * rad, math.cos(a) * rad])

        def put(m, tris, want, color):
            out = []
            for t in tris:
                a, b, d = (np.asarray(v, np.float64) for v in t)
                n = np.cross(b - a, d - a)
                if np.linalg.norm(n) < 1e-8:
                    continue
                if float(np.dot(n, want)) < 0:
                    b, d = d, b
                out.append([a, b, d])
            if out:
                soup.tri_list(MATS[m], out, np.tile(np.asarray(color, np.float32), (len(out) * 3, 1)))

        ang = [2 * math.pi * k / seg for k in range(seg + 1)]
        if detail:
            prof = [(-w * 0.5, rim * 0.9), (-w * 0.5, r * 0.94), (-w * 0.38, r), (w * 0.38, r), (w * 0.5, r * 0.94), (w * 0.5, rim + 0.012), (w * 0.47, rim)]
        else:
            prof = [(-w * 0.5, r), (w * 0.5, r)]
        for k in range(seg):
            a0, a1 = ang[k], ang[k + 1]
            am = (a0 + a1) / 2
            rad = np.array([0, math.sin(am), math.cos(am)])
            for (x0, r0), (x1, r1) in zip(prof, prof[1:]):
                nx = -(r1 - r0) * side * np.sign(1)
                want = rad * abs(x1 - x0) + np.array([side * (1 if x0 + x1 > 0 else -1), 0, 0]) * abs(r1 - r0)
                if detail and (x0, r0) == prof[-2]:
                    want = np.array([side, 0, 0]) - rad * 0.2
                put("plastic", [[pt(x0, r0, a0), pt(x1, r1, a0), pt(x1, r1, a1)], [pt(x0, r0, a0), pt(x1, r1, a1), pt(x0, r0, a1)]], want, RUBBER)
            if not detail:
                put("metal", [[pt(w * 0.5, 0, 0), pt(w * 0.505, rim, a0), pt(w * 0.505, rim, a1)]], (side, 0, 0), s.get("rim_color", SILVER))
                put("plastic", [[pt(w * 0.5, rim, a0), pt(w * 0.5, r, a0), pt(w * 0.5, r, a1)], [pt(w * 0.5, rim, a0), pt(w * 0.5, r, a1), pt(w * 0.5, rim, a1)]], (side, 0, 0), RUBBER)
                continue
            # Felgenhorn, Bett (dunkel) und Innenscheibe
            col = s.get("rim_color", SILVER)
            put("metal", [[pt(w * 0.47, rim, a0), pt(w * 0.47, rim, a1), pt(w * 0.44, rim * 0.93, a1)], [pt(w * 0.47, rim, a0), pt(w * 0.44, rim * 0.93, a1), pt(w * 0.44, rim * 0.93, a0)]], (side, 0, 0), s.get("lip_color", col))
            put("plastic", [[pt(w * 0.44, rim * 0.93, a0), pt(w * 0.44, rim * 0.93, a1), pt(0.0, rim * 0.88, a1)], [pt(w * 0.44, rim * 0.93, a0), pt(0.0, rim * 0.88, a1), pt(0.0, rim * 0.88, a0)]], -rad, DARK)
            put("plastic", [[pt(0.0, 0, 0), pt(0.0, rim * 0.88, a0), pt(0.0, rim * 0.88, a1)]], (side, 0, 0), BLACK)
            put("metal", [[pt(0.012, 0, 0), pt(0.012, rim * 0.62, a0), pt(0.012, rim * 0.62, a1)]], (side, 0, 0), (0.22, 0.22, 0.23))      # Bremsscheibe
            put("plastic", [[pt(-w * 0.5, 0, 0), pt(-w * 0.5, rim * 0.9, a0), pt(-w * 0.5, rim * 0.9, a1)]], (-side, 0, 0), BLACK)
        if not detail:
            return
        # Speichen: Keile von der Nabe zum Horn, leicht nach innen gewölbt
        n = s.get("spokes", 5)
        twin = s.get("twin", False)
        col = s.get("rim_color", SILVER)
        wi, wo = s.get("spoke_w", (0.045, 0.03))
        for k in range(n):
            base = 2 * math.pi * k / n
            offs = (-0.16, 0.16) if twin else (0.0,)
            for o in offs:
                a = base + o
                ai = base + o * 0.45
                hub_r, out_r = rim * 0.14, rim * 0.95
                ta = np.array([0, math.cos(a), -math.sin(a)])
                p0, p1 = pt(w * 0.33, hub_r, ai), pt(w * 0.45, out_r, a)
                pm = pt(w * 0.36, rim * 0.55, (a + ai) / 2)
                back = np.array([-side * 0.035, 0, 0])
                for (q0, w0), (q1, w1) in (((p0, wi), (pm, (wi + wo) / 2)), ((pm, (wi + wo) / 2), (p1, wo))):
                    f = [q0 - ta * w0, q0 + ta * w0, q1 + ta * w1, q1 - ta * w1]
                    put("metal", [[f[0], f[1], f[2]], [f[0], f[2], f[3]]], (side, 0, 0), col)
                    for (u, v, sg) in ((f[0], f[3], -1), (f[1], f[2], 1)):
                        dark = tuple(c2 * 0.55 for c2 in col)
                        put("metal", [[u, v, v + back], [u, v + back, u + back]], ta * sg, dark)
        for k in range(8):
            a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
            put("metal", [[pt(w * 0.36, 0, 0), pt(w * 0.34, rim * 0.2, a0), pt(w * 0.34, rim * 0.2, a1)]], (side, 0, 0), col)
            put("plastic", [[pt(w * 0.37, 0, 0), pt(w * 0.365, rim * 0.09, a0), pt(w * 0.365, rim * 0.09, a1)]], (side, 0, 0), BLACK)

    # ------------------------------------------------------------------ Zusammenbau
    def build(self):
        self.build_shell()
        self.build_deck()
        self.build_cabin()
        if self.detail:
            self.build_trim()
        return self


from car_specs import SPECS  # noqa: E402


def build_model(name, folder=OUT):
    spec = SPECS[name]
    near = Car(name, spec, 1).build()
    far = Car(name, spec, 0).build()
    for _id, (x, z) in far.wheel_specs().items():
        far.wheel(far.soup, 1 if x > 0 else -1, (x, far.r, z), 0)
    root = Node(name)
    root.add(Node("Body", near.soup.primitives()))
    root.add(Node("Far", far.soup.primitives()))
    wheels = 0
    for wid, (x, z) in near.wheel_specs().items():
        ws = Soup()
        near.wheel(ws, 1 if x > 0 else -1)
        prims = ws.primitives()
        wheels += sum(len(p.index) // 3 for p in prims)
        root.add(Node("Wheel_" + wid, prims, translation=(x, near.r, z)))
    size = Writer().write(Path(folder) / f"{name}.glb", [root])
    t = [sum(len(p.index) // 3 for p in n.mesh) for n in root.children[:2]]
    pos = np.concatenate([p.position for p in root.children[0].mesh])
    ext = pos.max(axis=0) - pos.min(axis=0)
    print(f"  {name}: {size / 1024:.0f} KB, Karosserie {t[0]}, Räder {wheels}, fern {t[1]} Dreiecke, Maße {ext[0]:.2f} × {ext[1]:.2f} × {ext[2]:.2f} m, unten {pos[:, 1].min():.2f}")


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
