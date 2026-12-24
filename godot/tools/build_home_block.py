#!/usr/bin/env python3
"""Häuserblock um den Hof der eigenen Wohnung (Auftrag 65, nach einem Video des Spielers): data/home_block.bin

Vorderhaus mit Laden, Erker und Stahltor, Durchfahrt, langes Ziegelhaus links, Querhaus mit der Wohnung, Garage am Ende, Ziegelhaus rechts.
Maße in den lokalen Metern der Wohnung (home_yard.py): x vom Tor in den Hof, z quer dazu (von der Straße aus nach rechts), y hoch.
Laden, Klingelnamen, Nummern und Schilder sind erfunden; das Video ist nur Vorlage und liegt nicht im Repo.

    python3 tools/build_home_block.py       # unabhängig von build_world.py, kein Import nötig

Datei: Kennung, Länge, dann gepackt (zlib) je Teil Name (24 Byte), Ecken- und Indexzahl, dann Lage, Normale (je 3 float32), Farbe (4 Byte), uv in Metern, uv2 (Art, Zusatz)
und Indizes (uint32). Es lädt `scripts/home/home_block.gd`, die Arten malt `shaders/home_block.gdshader`.
"""
from __future__ import annotations

import io
import math
import random
import struct
import zlib
from pathlib import Path

import mapbox_earcut as earcut
import numpy as np
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

import home_yard as H

OUT = Path(__file__).resolve().parent.parent / "data" / "home_block.bin"

# Arten (gleiche Reihenfolge wie im Shader)
PUTZ, ZIEGEL, GLAS, LACK, ROLLTOR, SCHIEFER, MARKISE, STEIN, DRAHTGLAS, ZIEGEL_ALT, LADEN, BETON = range(12)

CREME = (0.82, 0.76, 0.655)
STUCK = (0.75, 0.685, 0.58)
SOCKEL = (0.50, 0.51, 0.46)
WEISS = (0.90, 0.90, 0.88)
TOR = (0.42, 0.485, 0.525)
ROT = (0.47, 0.325, 0.29)
BRAUN = (0.485, 0.42, 0.36)
GROUND = 0.14


def arc_top(u0, u1, y0, y1, rise, steps=10):
    """Öffnung mit Segmentbogen: y1 = Scheitel, `rise` = Stich (0 = gerade, halbe Breite = Rundbogen)."""
    if rise <= 0.001:
        return box(u0, y0, u1, y1)
    hw = (u1 - u0) / 2
    r = (hw * hw + rise * rise) / (2 * rise)
    a = math.asin(min(hw / r, 1.0))
    if rise > hw * 0.999:
        a = math.pi / 2
    c = (u0 + u1) / 2
    top = [(c + r * math.sin(-a + 2 * a * k / steps), y1 - r + r * math.cos(-a + 2 * a * k / steps)) for k in range(steps + 1)]
    return Polygon([(u1, y0), (u0, y0)] + top)


class Mesh:
    def __init__(self):
        self.pos, self.nor, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    def add(self, pts, n, tris, kind, color, uv, extra=0.0):
        n = np.asarray(n, float)
        n = n / np.linalg.norm(n)
        base = len(self.pos)
        for p, t in zip(pts, uv):
            self.pos.append(p)
            self.nor.append(n)
            self.col.append(color)
            self.uv.append(t)
            self.uv2.append((kind, extra))
        for a, b, c in tris:
            pa, pb, pc = (np.asarray(pts[k], float) for k in (a, b, c))
            # Godot: Vorderseite im Uhrzeigersinn
            if np.dot(np.cross(pb - pa, pc - pa), n) > 0:
                b, c = c, b
            self.idx += [base + a, base + b, base + c]

    def quad(self, a, b, c, d, n, kind, color, extra=0.0, uv=None):
        if uv is None:
            w = float(np.linalg.norm(np.subtract(b, a)))
            h = float(np.linalg.norm(np.subtract(d, a)))
            uv = [(0, 0), (w, 0), (w, h), (0, h)]
        self.add([a, b, c, d], n, [(0, 1, 2), (0, 2, 3)], kind, color, uv, extra)

    def box(self, lo, hi, kind, color, extra=0.0, skip=""):
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        x0, x1, y0, y1, z0, z1 = min(x0, x1), max(x0, x1), min(y0, y1), max(y0, y1), min(z0, z1), max(z0, z1)
        for key, pts, n, uv in (
                ("X", [(x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0)], (1, 0, 0), [(z0, y0), (z1, y0), (z1, y1), (z0, y1)]),
                ("x", [(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)], (-1, 0, 0), [(z0, y0), (z1, y0), (z1, y1), (z0, y1)]),
                ("Y", [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], (0, 1, 0), [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]),
                ("y", [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], (0, -1, 0), [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]),
                ("Z", [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], (0, 0, 1), [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]),
                ("z", [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)], (0, 0, -1), [(x0, y0), (x1, y0), (x1, y1), (x0, y1)])):
            if key not in skip:
                self.quad(*pts, n, kind, color, extra, uv)

    def cyl(self, a, b, r, kind, color, sides=8, r2=None, cap=True):
        """Rohr von a nach b."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = b - a
        ln = np.linalg.norm(d)
        d = d / ln
        s = np.cross(d, (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0))
        s /= np.linalg.norm(s)
        t = np.cross(d, s)
        r2 = r if r2 is None else r2
        ring = [math.tau * k / sides for k in range(sides + 1)]
        base = len(self.pos)
        for k in ring:
            n = s * math.cos(k) + t * math.sin(k)
            for p, h in ((a + n * r, 0.0), (b + n * r2, ln)):
                self.pos.append(p)
                self.nor.append(n)
                self.col.append(color)
                self.uv.append((k * r, h))
                self.uv2.append((kind, 0.0))
        for k in range(sides):
            i = base + k * 2
            p = [np.asarray(self.pos[j]) for j in (i, i + 1, i + 2)]
            out = np.dot(np.cross(p[1] - p[0], p[2] - p[0]), self.nor[i]) > 0
            self.idx += [i, i + 2, i + 1, i + 1, i + 2, i + 3] if out else [i, i + 1, i + 2, i + 1, i + 3, i + 2]
        if cap:
            for c, rr, n in ((a, r, -d), (b, r2, d)):
                pts = [c + (s * math.cos(k) + t * math.sin(k)) * rr for k in ring[:-1]]
                self.add(pts, n, [(0, k, k + 1) for k in range(1, sides - 1)], kind, color, [(0, 0)] * sides)


class Plane:
    """Senkrechte Wandebene: Ursprung, Richtung u (beim Blick auf die Wand nach rechts), Normale nach außen. y bleibt die Höhe."""

    def __init__(self, mesh, origin, u, n, u_shift=0.0):
        self.m, self.o, self.u, self.n = mesh, np.asarray(origin, float), np.asarray(u, float), np.asarray(n, float)
        self.u /= np.linalg.norm(self.u)
        self.n /= np.linalg.norm(self.n)
        self.shift = u_shift

    def at(self, u, y, out=0.0):
        p = self.o + self.u * u + self.n * out
        return (p[0], y, p[2])

    def face(self, poly, out, kind, color, extra=0.0, back=False):
        for g in getattr(poly, "geoms", [poly]):
            if g.geom_type != "Polygon" or g.area < 1e-5:
                continue
            g = orient(g)
            rings = [list(g.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in g.interiors]
            pts = [p for r in rings for p in r]
            ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
            tri = earcut.triangulate_float64(np.asarray(pts, np.float64), ends).reshape(-1, 3)
            self.m.add([self.at(u, y, out) for u, y in pts], -self.n if back else self.n, [tuple(int(v) for v in t) for t in tri], kind, color,
                       [(u + self.shift, y) for u, y in pts], extra)

    def sides(self, poly, out0, out1, kind, color, inward=False, extra=0.0):
        """Kanten einer herausgezogenen Fläche; `inward`: Laibung eines Lochs."""
        for g in getattr(poly, "geoms", [poly]):
            if g.geom_type != "Polygon":
                continue
            g = orient(g)
            for r in [g.exterior, *g.interiors]:
                pts = list(r.coords)
                run = 0.0
                for (ua, ya), (ub, yb) in zip(pts, pts[1:]):
                    ln = math.hypot(ub - ua, yb - ya)
                    if ln < 1e-4:
                        continue
                    nu, ny = (yb - ya) / ln, -(ub - ua) / ln          # außen liegt rechts vom Umlauf
                    if inward:
                        nu, ny = -nu, -ny
                    n = self.u * nu + np.array([0, ny, 0])
                    self.m.quad(self.at(ua, ya, out0), self.at(ub, yb, out0), self.at(ub, yb, out1), self.at(ua, ya, out1), n, kind, color, extra,
                                [(run, 0), (run + ln, 0), (run + ln, abs(out1 - out0)), (run, abs(out1 - out0))])
                    run += ln

    def slab(self, poly, out0, out1, kind, color, extra=0.0, back=False):
        self.face(poly, out1, kind, color, extra)
        self.sides(poly, out0, out1, kind, color, extra=extra)
        if back:
            self.face(poly, out0, kind, color, extra, back=True)

    def window(self, u0, u1, y0, y1, rise=0.0, depth=0.16, split=2, transom=0.7, frame=WEISS, reveal=(PUTZ, CREME), sill=None, seed=0.0, glass=True,
               sash=0.0, bottom=True):
        """Fenster in seiner Öffnung: Laibung, Blendrahmen, Kämpfer und Pfosten, Scheibe. Gibt die Öffnung zurück."""
        hole = arc_top(u0, u1, y0, y1, rise)
        self.sides(hole, 0.0, -depth, *reveal, inward=True)
        f = 0.055
        inner = hole.buffer(-f, join_style=2)
        bars = []
        yk = y0 + (y1 - y0) * transom if transom else None
        if yk:
            bars.append(box(u0, yk - 0.045, u1, yk + 0.045))
        for k in range(1, split):
            u = u0 + (u1 - u0) * k / split
            bars.append(box(u - 0.045, y0, u + 0.045, yk if yk else y1))
        # Flügelrahmen: eine zweite, dünnere Linie um jede Scheibe
        solid = unary_union([hole.difference(inner)] + [b.intersection(hole) for b in bars])
        panes = hole.difference(solid)
        self.slab(solid, -depth - 0.03, -depth + 0.035, LACK, frame, back=not glass)
        ring = panes.difference(panes.buffer(-0.035, join_style=2))
        self.slab(ring, -depth - 0.03, -depth + 0.012, LACK, tuple(c * 0.96 for c in frame), back=not glass)
        if glass:
            self.face(panes, -depth, GLAS, (0.1, 0.11, 0.12), seed)
        if sill:
            self.m_sill(u0, u1, y0, *sill)
        return hole

    def m_sill(self, u0, u1, y, kind, color, out=0.07):
        self.slab(box(u0 - 0.06, y - 0.09, u1 + 0.06, y - 0.005), -0.02, out, kind, color)

    def sweep(self, path, profile, kind, color):
        """Gesims: `path` = [(u, vorspringen)], `profile` = [(weiter vor, y)] von unten nach oben; Ecken auf Gehrung."""
        pts = [np.array(p, float) for p in path]
        norms = []
        for a, b in zip(pts, pts[1:]):
            d = (b - a) / np.linalg.norm(b - a)
            norms.append(np.array([-d[1], d[0]]))
        mit = [norms[0]]
        for a, b in zip(norms, norms[1:]):
            m = a + b
            m /= np.linalg.norm(m)
            mit.append(m / max(np.dot(m, a), 0.3))
        mit.append(norms[-1])
        run = 0.0
        for k in range(len(pts) - 1):
            ln = float(np.linalg.norm(pts[k + 1] - pts[k]))
            nw = self.u * norms[k][0] + self.n * norms[k][1]
            for (o0, y0), (o1, y1) in zip(profile, profile[1:]):
                q = []
                for i, o, y in ((k, o0, y0), (k + 1, o0, y0), (k + 1, o1, y1), (k, o1, y1)):
                    u, out = pts[i] + mit[i] * o
                    q.append(self.at(u, y, out))
                dy, do = y1 - y0, o1 - o0
                n = nw * dy + np.array([0, -do, 0])
                if np.linalg.norm(n) < 1e-6:
                    continue
                self.m.quad(*q, n, kind, color, 0.0, [(run, y0), (run + ln, y0), (run + ln, y1 + abs(do)), (run, y1 + abs(do))])
            run += ln
        for i, k in ((0, 0), (len(pts) - 1, len(norms) - 1)):       # Enden schließen
            poly = Polygon([(o, y) for o, y in profile] + [(0.0, profile[-1][1]), (0.0, profile[0][1])]).buffer(0)
            for g in getattr(poly, "geoms", [poly]):
                if g.area < 1e-5:
                    continue
                g = orient(g)
                c = list(g.exterior.coords)[:-1]
                tri = earcut.triangulate_float64(np.asarray(c), np.array([len(c)], np.uint32)).reshape(-1, 3)
                base = pts[i]
                p3 = [self.at(*(base + norms[k] * o), y=None) if False else self.at((base + norms[k] * o)[0], y, (base + norms[k] * o)[1]) for o, y in c]
                self.m.add(p3, -self.u if i == 0 else self.u, [tuple(int(v) for v in t) for t in tri], kind, color, c)


def cornice(y, h, out):
    """Profil eines Gesimses: Platte, Kehle, Plättchen."""
    return [(0.0, y), (out * 0.25, y), (out * 0.3, y + h * 0.25), (out * 0.55, y + h * 0.42), (out * 0.9, y + h * 0.55), (out, y + h * 0.62), (out, y + h * 0.9), (0.0, y + h)]


def scroll_frieze(pl, u0, u1, y0, y1, color, rng, sunk=False):
    """Rankenfries: Kartusche in der Mitte, links und rechts Ranken aus Bögen mit Blättern."""
    pl.slab(box(u0, y0, u1, y1), -0.01, 0.015, PUTZ, tuple(c * 0.93 for c in color))
    cu, cy, h = (u0 + u1) / 2, (y0 + y1) / 2, y1 - y0
    parts = [affinity.scale(Point(cu, cy).buffer(h * 0.34, 6), 0.8, 1.0)]
    half = (u1 - u0) / 2 - 0.06
    n = max(int(half / (h * 0.62)), 1)
    for side in (-1, 1):
        for k in range(n):
            c = cu + side * (h * 0.42 + (k + 0.5) * (half - h * 0.42) / n)
            r = h * 0.27
            up = 1 if k % 2 else -1
            arc = LineString([(c + side * r * math.cos(a) * (1 - 0.1 * a), cy + up * r * math.sin(a) * (1 - 0.1 * a)) for a in np.linspace(-0.6, 4.3, 14)])
            parts.append(arc.buffer(h * 0.06, 2))
            for a in (0.5, 2.0, 3.6):
                parts.append(affinity.rotate(affinity.scale(Point(c + r * 1.05 * math.cos(a), cy + r * 1.05 * math.sin(a)).buffer(h * 0.13, 3), 1.0, 0.5), math.degrees(a) + 40))
    orn = unary_union(parts).intersection(box(u0 + 0.03, y0 + 0.03, u1 - 0.03, y1 - 0.03)).simplify(0.006)
    pl.slab(orn, 0.01, 0.045, PUTZ, tuple(min(c * 1.02, 1) for c in color))


def joints(poly, y0, y1, step):
    """Putzfugen: waagerechte Rillen aus einer Wandfläche schneiden."""
    lines = []
    y = y0
    while y < y1:
        lines.append(box(-50, y - 0.012, 50, y + 0.012))
        y += step
    return poly.difference(unary_union(lines))


# ====================================================================================================== Vorderhaus

def front_house(m: Mesh, rng):
    x = H.FRONT_X
    wide = 8.75
    pl = Plane(m, (x, 0, 0), (0, 0, 1), (-1, 0, 0))
    top = 13.6
    bay = [(1.75, 0.0), (2.15, 0.5), (5.05, 0.5), (5.45, 0.0)]            # Erker: [u, vor]
    y_bay = 4.05
    z0, z1 = H.GATE
    path = [(0.0, 0.0), *bay, (wide, 0.0)]
    trim = {"reveal": (PUTZ, tuple(c * 0.97 for c in CREME))}

    # --- Erdgeschoss
    ground = box(0, 0.05, wide, y_bay)
    shop = box(2.2, 1.02, 4.95, 3.3)
    door = box(0.35, 0.05, 1.4, 3.05)
    gate = box(z0, 0.05, z1, 3.12)
    vents = [box(2.45, 0.28, 3.2, 0.72), box(3.75, 0.28, 4.5, 0.72)]
    pl.face(ground.difference(unary_union([shop, door, gate, box(0, 0, wide, 0.86)])), 0.0, PUTZ, CREME)
    base = box(0, 0.05, wide, 0.86).difference(unary_union([door, gate]))
    pl.slab(base.difference(unary_union(vents)), 0.0, 0.03, STEIN, SOCKEL)
    pl.slab(box(1.4, 0.86, z0 - 0.0, 0.9), 0.0, 0.045, STEIN, tuple(c * 0.92 for c in SOCKEL))
    for v in vents:
        pl.sides(v, 0.03, -0.05, STEIN, SOCKEL, inward=True)
        u0, y0, u1, y1 = v.bounds
        pl.face(v, -0.05, LACK, (0.1, 0.06, 0.06))
        n = 11
        for k in range(n):
            y = y0 + (k + 0.5) * (y1 - y0) / n
            pl.slab(box(u0, y - 0.011, u1, y + 0.011), -0.05, 0.015, LACK, (0.36, 0.25, 0.24))
        pl.slab(v.difference(v.buffer(-0.025, join_style=2)), -0.05, 0.035, LACK, (0.42, 0.33, 0.31))
    # Putzrahmen um das Schaufenster
    ring = box(1.98, 0.95, 5.17, 3.52)
    pl.slab(ring.difference(shop), 0.0, 0.05, PUTZ, STUCK)
    pl.slab(ring.buffer(0.05, join_style=2).difference(ring.buffer(-0.015, join_style=2)), 0.0, 0.075, PUTZ, STUCK)
    pl.sides(shop, 0.05, -0.2, PUTZ, STUCK, inward=True)
    # Rollladenkasten, Rahmen, Scheibe, Fensterbank mit Zahnleiste
    pl.slab(box(2.2, 3.08, 4.95, 3.3), -0.2, -0.03, ROLLTOR, (0.72, 0.72, 0.70))
    glass = box(2.2, 1.02, 4.95, 3.08)
    pl.slab(glass.difference(glass.buffer(-0.075, join_style=2)), -0.24, -0.12, LACK, WEISS, back=True)
    pl.slab(box(2.05, 0.9, 5.1, 1.02), -0.2, 0.1, LACK, WEISS)
    for k in range(30):
        pl.slab(box(2.08 + k * 0.1, 0.872, 2.14 + k * 0.1, 0.9), 0.0, 0.09, LACK, (0.8, 0.8, 0.78))
    # Haustür des Vorderhauses links: rotbraunes Holz mit Sprossenfeld
    pl.sides(door, 0.0, -0.28, PUTZ, CREME, inward=True)
    holz = (0.36, 0.17, 0.12)
    pl.face(door, -0.28, LACK, holz)
    leaf = box(0.43, 0.2, 1.32, 2.35)
    pl.slab(door.difference(box(0.43, 0.14, 1.32, 2.97)), -0.28, -0.2, LACK, tuple(c * 0.85 for c in holz))
    pl.slab(box(0.43, 2.35, 1.32, 2.45), -0.28, -0.19, LACK, tuple(c * 0.85 for c in holz))
    pl.face(box(0.45, 2.47, 1.3, 2.95), -0.262, GLAS, (0.1, 0.1, 0.1), 0.31)
    for y0_, y1_ in ((0.3, 0.95), (1.05, 1.25)):
        pl.slab(box(0.53, y0_, 1.22, y1_), -0.28, -0.25, LACK, tuple(min(c * 1.2, 1) for c in holz))
    for a in range(2):
        for b in range(3):
            pl.face(box(0.55 + a * 0.35, 1.36 + b * 0.31, 0.85 + a * 0.35, 1.62 + b * 0.31), -0.27, GLAS, (0.12, 0.12, 0.12), 0.33)
    pl.slab(box(1.2, 1.02, 1.25, 1.3), -0.28, -0.2, LACK, (0.7, 0.6, 0.35))
    m.box((x - 0.12, 0.05, 0.3), (x + 0.3, 0.2, 1.45), STEIN, (0.6, 0.59, 0.55))
    del leaf

    # Tor: Stahlrahmen, Oberlicht aus Drahtglas, Schwelle (die Flügel hängen im Spiel daran)
    pl.sides(gate, 0.0, -0.3, PUTZ, tuple(c * 0.95 for c in CREME), inward=True)
    fr = gate.difference(box(z0 + 0.09, 0, z1 - 0.09, 3.04))
    pl.slab(fr, -0.2, -0.06, LACK, TOR, back=True)
    pl.slab(box(z0 + 0.09, 2.62, z1 - 0.09, 2.72), -0.2, -0.05, LACK, TOR, back=True)
    n = 7
    w = (z1 - z0 - 0.18) / n
    for k in range(n):
        u = z0 + 0.09 + k * w
        pl.face(box(u + 0.015, 2.72, u + w - 0.015, 3.04), -0.12, DRAHTGLAS, (0.2, 0.23, 0.25), k / 7.0)
        pl.face(box(u + 0.015, 2.72, u + w - 0.015, 3.04), -0.13, DRAHTGLAS, (0.3, 0.33, 0.35), k / 7.0, back=True)
        if k:
            pl.slab(box(u - 0.015, 2.72, u + 0.015, 3.04), -0.17, -0.08, LACK, TOR, back=True)
    m.box((x - 0.1, 0.05, z0 - 0.05), (x + 0.32, GROUND + 0.018, z1 + 0.05), STEIN, (0.72, 0.69, 0.62))

    # Klingeltafel, Hausnummern
    pl.slab(box(5.18, 1.12, 5.37, 1.78), -0.01, 0.022, LACK, (0.05, 0.05, 0.055))
    pl.slab(box(5.2, 1.64, 5.35, 1.72), 0.02, 0.026, LACK, (0.16, 0.16, 0.17))
    for k in range(10):
        for s in (0, 1):
            y = 1.56 - k * 0.042
            pl.slab(box(5.2 + s * 0.082, y - 0.014, 5.258 + s * 0.082, y + 0.014), 0.02, 0.027, LACK, (0.82, 0.66, 0.36))
    for u, y, s in ((5.305, 2.55, 0.072),):
        pl.slab(box(u - s, y - s * 0.8, u + s, y + s * 0.8), 0.0, 0.015, LACK, (0.86, 0.87, 0.88))
        pl.slab(box(u - s * 0.92, y - s * 0.72, u + s * 0.92, y + s * 0.72), 0.01, 0.018, LACK, (0.1, 0.15, 0.4))

    # Gurtgesims über dem Erdgeschoss, Erkerfuß
    pl.sweep([(0, 0), (1.75, 0)], cornice(3.78, 0.26, 0.17), PUTZ, STUCK)
    pl.sweep([(5.45, 0), (wide, 0)], cornice(3.78, 0.26, 0.17), PUTZ, STUCK)
    foot = [(0.0, 3.58), (0.06, 3.58), (0.12, 3.68), (0.3, 3.8), (0.48, 3.88), (0.58, 3.92), (0.58, 4.0), (0.66, 4.04), (0.66, 4.12), (0.5, 4.16)]
    pl.sweep([(1.7, 0), (5.5, 0)], [(o, y) for o, y in foot], PUTZ, STUCK)
    pl.sweep(bay, cornice(4.02, 0.2, 0.12), PUTZ, STUCK)
    soffit = Polygon(bay)
    m.add([pl.at(u, 4.05, o) for u, o in bay], (0, -1, 0), [(0, 1, 2), (0, 2, 3)], PUTZ, STUCK, [tuple(p) for p in bay])
    del soffit

    # Markise, halb eingerollt: gestreifter Stoff mit gewelltem Volant
    a0, a1 = 1.95, 5.2
    m.cyl(pl.at(a0, 3.56, 0.16), pl.at(a1, 3.56, 0.16), 0.055, LACK, (0.55, 0.53, 0.5), 8)
    seg = 26
    for k in range(seg):
        ua, ub = a0 + (a1 - a0) * k / seg, a0 + (a1 - a0) * (k + 1) / seg
        uv = [(ua, 0), (ub, 0), (ub, 0.6), (ua, 0.6)]
        m.quad(pl.at(ua, 3.6, 0.2), pl.at(ub, 3.6, 0.2), pl.at(ub, 3.38, 0.72), pl.at(ua, 3.38, 0.72), pl.n * 0.4 + np.array([0, 1, 0]), MARKISE, (0.78, 0.72, 0.62), 0, uv)
        m.quad(pl.at(ua, 3.585, 0.2), pl.at(ub, 3.585, 0.2), pl.at(ub, 3.365, 0.72), pl.at(ua, 3.365, 0.72), -(pl.n * 0.4 + np.array([0, 1, 0])), MARKISE, (0.6, 0.55, 0.47), 0, uv)
        ya, yb = 3.17 + 0.025 * math.sin(k * 1.9), 3.17 + 0.025 * math.sin((k + 1) * 1.9)
        for s in (1, -1):
            m.quad(pl.at(ua, 3.38, 0.72 + 0.004 * s), pl.at(ub, 3.38, 0.72 + 0.004 * s), pl.at(ub, yb, 0.73 + 0.004 * s), pl.at(ua, ya, 0.73 + 0.004 * s), pl.n * s, MARKISE,
                   (0.74, 0.68, 0.58), 0, uv)
    m.box(tuple(np.minimum(pl.at(a0, 3.36, 0.7), pl.at(a1, 3.4, 0.74))), tuple(np.maximum(pl.at(a0, 3.36, 0.7), pl.at(a1, 3.4, 0.74))), LACK, (0.7, 0.68, 0.64))
    for u in (a0 + 0.12, a1 - 0.12):
        m.cyl(pl.at(u, 3.5, 0.05), pl.at(u, 3.37, 0.7), 0.014, LACK, (0.45, 0.45, 0.45), 6)

    # --- Obergeschosse: linke Achse, Erker, rechte Achse als eigene Ebenen
    floors = [(5.05, 7.45, "bogen"), (8.62, 10.35, "gerade"), (11.55, 13.0, "gerade")]
    segs = []
    for k in range(5):
        (ua, oa), (ub, ob) = path[k], path[k + 1]
        ln = math.hypot(ub - ua, ob - oa)
        o = pl.at(ua, 0, oa)
        d = np.subtract(pl.at(ub, 0, ob), o)
        n = np.cross((0, 1, 0), d) * -1
        if np.dot(n, pl.n) < 0:
            n = -n
        segs.append((Plane(m, o, d, n, ua), ln, k))
    for q, ln, k in segs:
        wall = box(0, y_bay, ln, top)
        holes = []
        axis = {0: (0.42, 1.42), 4: (0.98, 2.12), 2: (0.32, 2.58)}.get(k)
        for f, (y0, y1, art) in enumerate(floors):
            if axis is None:
                continue
            u0, u1 = axis
            if k == 2 and f > 0:
                u0, u1 = 0.5 + 0.1 * (f - 1), 2.4 - 0.1 * (f - 1)
            hw = (u1 - u0) / 2
            rise = (min(hw, 0.98) if k != 2 else 0.92) if art == "bogen" else 0.0
            col = STUCK if art == "bogen" else CREME
            hole = q.window(u0, u1, y0, y1, rise, 0.17, 3 if k == 2 and f < 2 else 2, 0.62 if art == "bogen" else 0.68 if f == 1 else 0.0, seed=0.1 * f + 0.17 * k + 0.05,
                            **trim)
            holes.append(hole)
            if art == "bogen":
                big = arc_top(u0 - 0.1, u1 + 0.1, y0, y1 + 0.1, rise + 0.02)
                q.slab(big.difference(hole.buffer(0.0)), 0.0, 0.035, PUTZ, col)
                q.slab(big.buffer(0.045).difference(big).intersection(box(-9, y0, 9, 99)), 0.0, 0.06, PUTZ, STUCK)
            else:
                q.slab(box(u0 - 0.1, y0 - 0.02, u1 + 0.1, y1 + 0.1).difference(hole), 0.0, 0.03, PUTZ, STUCK)
                q.slab(box(u0 - 0.16, y1 + 0.1, u1 + 0.16, y1 + 0.17), 0.0, 0.09, PUTZ, STUCK)
            q.slab(box(u0 - 0.14, y0 - 0.1, u1 + 0.14, y0 - 0.02), 0.0, 0.1, PUTZ, STUCK)
        body = wall.difference(unary_union(holes)) if holes else wall
        first = joints(body.intersection(box(-9, 5.3, 99, 7.75)), 5.62, 7.7, 0.42)
        rest = body.difference(box(-9, 5.3, 99, 7.75))
        q.face(first, 0.0, PUTZ, CREME)
        q.face(body.intersection(box(-9, 5.3, 99, 7.75)), -0.012, PUTZ, tuple(c * 0.72 for c in CREME))
        q.face(rest, 0.0, PUTZ, CREME)
        # Brüstungsfeld unter dem ersten Stock: eingelassene Tafel mit gekehlten Ecken
        if ln > 0.9:
            t0, t1 = 0.14, ln - 0.14
            tafel = box(t0, 4.3, t1, 4.84)
            for cu in (t0, t1):
                for cy in (4.3, 4.84):
                    tafel = tafel.difference(Point(cu, cy).buffer(0.13, 5))
            q.slab(tafel.difference(tafel.buffer(-0.022)), 0.0, 0.016, PUTZ, tuple(c * 0.95 for c in STUCK))
            for y0, y1 in ((7.98, 8.36), (10.78, 11.16)):
                inset = 0.3 if k == 2 else 0.28
                scroll_frieze(q, inset, ln - inset, y0, y1, STUCK, rng)
    for y, h, o in ((4.92, 0.14, 0.13), (7.74, 0.18, 0.14), (8.42, 0.12, 0.08), (10.6, 0.14, 0.12), (11.2, 0.12, 0.07)):
        pl.sweep(path, cornice(y, h, o), PUTZ, STUCK)
    pl.sweep(path, cornice(13.3, 0.42, 0.36), PUTZ, STUCK)
    pl.sweep(path, [(0.37, 13.6), (0.42, 13.62), (0.44, 13.72), (0.3, 13.72)], LACK, (0.4, 0.42, 0.42))      # Rinne

    # Giebelaufsatz über dem Erker: geschwungen, mit Deckgesims
    gq = Plane(m, pl.at(0, 0, 0.42), pl.u, pl.n)
    curve = []
    for t in np.linspace(0, 1, 23):
        u = 1.85 + t * 3.5
        s = abs(t - 0.5) * 2
        curve.append((u, 14.05 + (0.95 * (1 - (s / 0.62) ** 2) ** 0.5 if s < 0.62 else 0.0) + (0.18 if s < 0.7 else 0.0)))
    g = Polygon([(1.85, 13.6), (5.35, 13.6), *reversed(curve)])
    gq.slab(g, -0.45, 0.0, PUTZ, CREME, back=True)
    cap = LineString(curve).buffer(0.075, cap_style=2, join_style=2).simplify(0.01)
    gq.slab(cap, -0.5, 0.1, PUTZ, STUCK, back=True)
    gq.slab(affinity.scale(Point(3.6, 14.32).buffer(0.26, 8), 1.35, 1.0), 0.0, 0.05, PUTZ, STUCK)
    # Dach: steile Schieferfläche mit zwei Gauben, oben flach
    ridge, back = 16.4, H.BACK_X
    dach = (0.22, 0.235, 0.25)
    sl = ridge - 13.7
    m.quad((x - 0.3, 13.7, 0), (x - 0.3, 13.7, wide), (x + 1.9, ridge, wide), (x + 1.9, ridge, 0), (-sl, 2.2, 0), SCHIEFER, dach)
    m.quad((x + 1.9, ridge, 0), (x + 1.9, ridge, wide), (back - 1.4, ridge + 0.15, wide), (back - 1.4, ridge + 0.15, 0), (0, 1, 0), BETON, (0.28, 0.28, 0.28))
    m.quad((back + 0.2, 13.7, 0), (back + 0.2, 13.7, wide), (back - 1.4, ridge + 0.15, wide), (back - 1.4, ridge + 0.15, 0), (sl, 1.6, 0), SCHIEFER, dach)
    for u in (0.95, 6.75):
        gp = Plane(m, (x + 0.55, 0, 0), (0, 0, 1), (-1, 0, 0))
        hole = gp.window(u - 0.45, u + 0.45, 14.3, 15.5, 0.0, 0.08, 2, 0.0, reveal=(LACK, WEISS), seed=0.4 + u * 0.05)
        gp.slab(box(u - 0.62, 14.1, u + 0.62, 15.65).difference(hole), -1.4, 0.0, SCHIEFER, dach)
        m.box((x + 0.45, 15.65, u - 0.72), (x + 2.0, 15.74, u + 0.72), LACK, (0.35, 0.37, 0.38))
    for z in (0.0, wide):        # Brandgiebel, falls ein Nachbar niedriger ist
        g = Plane(m, (0, 0, z), (1, 0, 0), (0, 0, -1 if z == 0 else 1))
        g.face(Polygon([(x, 0), (back, 0), (back, 13.7), (back - 1.4, ridge + 0.15), (x + 1.9, ridge), (x, 13.7)]), 0.0, ZIEGEL_ALT, BRAUN)
    for z in (0.35, wide - 0.35):
        m.box((x + 3.4, ridge - 0.3, z - 0.3), (x + 4.6, ridge + 1.1, z + 0.3), ZIEGEL_ALT, BRAUN)

    # --- Rückseite zum Hof
    b = Plane(m, (back, 0, wide), (0, 0, -1), (1, 0, 0))
    u0, u1 = wide - (H.PASSAGE[1] - 0.12), wide - (H.PASSAGE[0] + 0.12)
    tunnel = box(u0, 0.05, u1, 2.92)
    holes = [tunnel]
    for f, y0 in enumerate((4.7, 7.9, 11.0)):
        for a in (1.6, 4.35, 7.1):
            holes.append(b.window(a - 0.55, a + 0.55, y0, y0 + 1.9, 0.12, 0.14, 2, 0.7, reveal=(ZIEGEL_ALT, BRAUN), sill=(STEIN, (0.5, 0.47, 0.42)), seed=0.07 * a + f * 0.21))
    hd = arc_top(6.2, 7.2, 0.14, 2.75, 0.12)
    old_door(b, hd)
    holes.append(hd)
    holes.append(b.window(4.75, 5.05, 1.2, 2.5, 0.0, 0.12, 1, 0.0, reveal=(PUTZ, (0.6, 0.55, 0.47)), seed=0.66))
    wand = box(0, 0.0, wide, 13.7).difference(unary_union(holes))
    b.face(wand.intersection(box(0, 3.4, 99, 99)), 0.0, ZIEGEL_ALT, ROT)
    b.face(wand.intersection(box(0, 0, 99, 3.4)), 0.0, PUTZ, (0.62, 0.56, 0.47))
    b.slab(box(0, 3.34, wide, 3.44), 0.0, 0.05, STEIN, (0.5, 0.46, 0.4))
    # weiß gestrichene Ziegelpfeiler am Ende der Durchfahrt
    rahm = box(u0 - 0.26, 0.05, u1 + 0.26, 3.1).difference(tunnel)
    b.slab(rahm, 0.0, 0.04, ZIEGEL, (0.80, 0.78, 0.73))
    b.slab(box(0, 0.05, u0 - 0.26, 0.5), 0.0, 0.03, PUTZ, WEISS)
    b.slab(box(u1 + 0.26, 0.05, 6.1, 0.5), 0.0, 0.03, PUTZ, WEISS)
    m.cyl((back + 0.1, GROUND, 0.42), (back + 0.1, 13.6, 0.42), 0.05, LACK, (0.72, 0.72, 0.7), 8)
    m.box((back, 13.55, 0), (back + 0.35, 13.75, wide), LACK, (0.4, 0.42, 0.42))
    lantern(m, (back, 2.75, wide - 5.65), (1, 0, 0))
    passage(m)
    shop_inside(m, pl, rng)


def old_door(pl, hole):
    """Helle Sprossentür mit Oberlicht und Aushang (Ecke gleich hinter der Durchfahrt)."""
    u0, y0, u1, y1 = hole.bounds
    grau = (0.66, 0.64, 0.58)
    pl.sides(hole, 0.0, -0.2, PUTZ, (0.6, 0.55, 0.47), inward=True)
    pl.face(hole, -0.2, LACK, grau)
    pl.face(box(u0 + 0.08, 2.2, u1 - 0.08, y1 - 0.16), -0.19, GLAS, (0.1, 0.1, 0.1), 0.52)
    pl.slab(box(u0, 2.08, u1, 2.18), -0.2, -0.14, LACK, grau)
    c = (u0 + u1) / 2
    pl.slab(box(c - 0.03, y0, c + 0.03, 2.08), -0.2, -0.15, LACK, grau)
    for a in (u0 + 0.09, c + 0.06):
        for y in (0.98, 1.52):
            pl.face(box(a, y, a + 0.34, y + 0.46), -0.19, GLAS, (0.1, 0.1, 0.1), 0.54)
        pl.slab(box(a, 0.3, a + 0.34, 0.86), -0.2, -0.18, LACK, tuple(v * 0.93 for v in grau))
    pl.slab(box(u0 + 0.12, 1.2, u0 + 0.34, 1.52), -0.19, -0.178, LACK, (0.9, 0.9, 0.88))


def lantern(m, at, n):
    """Schwarze Wandlaterne: Arm, Gehäuse, helle Scheiben (das Licht setzt das Spiel)."""
    p, n = np.asarray(at, float), np.asarray(n, float)
    sw = (0.05, 0.05, 0.055)
    m.cyl(p, p + n * 0.28 + (0, 0.05, 0), 0.014, LACK, sw, 6)
    c = p + n * 0.3
    m.cyl(c + (0, -0.02, 0), c + (0, 0.24, 0), 0.065, GLAS, (0.8, 0.62, 0.34), 6, 0.1)
    m.cyl(c + (0, 0.24, 0), c + (0, 0.34, 0), 0.13, LACK, sw, 6, 0.02)
    m.cyl(c + (0, -0.05, 0), c + (0, -0.02, 0), 0.03, LACK, sw, 6, 0.07)
    s = np.cross(n, (0, 1, 0))
    for k in range(6):
        a = math.tau * k / 6
        d = n * math.cos(a) + s * math.sin(a)
        m.cyl(c + d * 0.066 + (0, -0.02, 0), c + d * 0.101 + (0, 0.24, 0), 0.007, LACK, sw, 4, cap=False)
    m.box(tuple(p - 0.05), tuple(p + (0.03, 0.12, 0.05)), LACK, sw)


def passage(m):
    """Durchfahrt: heller Putz, grauer Ölsockel mit Leiste, Bogen in der Mitte, runde Wandlampen."""
    x0, x1 = H.FRONT_X + 0.3, H.BACK_X
    z0, z1 = H.PASSAGE
    hell, sockel, decke = (0.88, 0.82, 0.70), (0.52, 0.47, 0.39), (0.84, 0.79, 0.69)
    mid = -11.4
    for a, b, h in ((x0, mid, 3.55), (mid + 0.35, x1, 3.35)):
        for z, n in ((z0, 1), (z1, -1)):
            q = [(a, 1.4, z), (b, 1.4, z), (b, h, z), (a, h, z)]
            m.quad(*q, (0, 0, n), PUTZ, hell, 0, [(p[0], p[1]) for p in q])
            q = [(a, 0.05, z), (b, 0.05, z), (b, 1.4, z), (a, 1.4, z)]
            m.quad(*q, (0, 0, n), LACK, sockel, 0.6, [(p[0], p[1]) for p in q])
            m.box((a, 1.38, z), (b, 1.47, z + n * 0.045), LACK, tuple(c * 0.85 for c in sockel))
            m.box((a, 0.1, z), (b, 0.26, z + n * 0.02), STEIN, (0.36, 0.35, 0.33))
        m.quad((a, h, z0), (b, h, z0), (b, h, z1), (a, h, z1), (0, -1, 0), PUTZ, decke, 0, [(a, z0), (b, z0), (b, z1), (a, z1)])
    # Unterzug mit gerundeten Ecken
    r = 0.42
    offen = box(z0 + 0.16, 0.0, z1 - 0.16, 3.0 - r).union(box(z0 + 0.16 + r, 0, z1 - 0.16 - r, 3.0)).union(
        Point(z0 + 0.16 + r, 3.0 - r).buffer(r, 12)).union(Point(z1 - 0.16 - r, 3.0 - r).buffer(r, 12)).buffer(0.001)
    wand = box(z0, 0.05, z1, 3.55).difference(offen)
    for x, n, u in ((mid, -1, 1), (mid + 0.35, 1, -1)):
        p = Plane(m, (x, 0, 0), (0, 0, u), (n, 0, 0))
        w = wand if u > 0 else affinity.scale(wand, -1, 1, origin=(0, 0))
        p.face(w.intersection(box(-99, 1.4, 99, 9)), 0.0, PUTZ, hell)
        p.face(w.intersection(box(-99, 0, 99, 1.4)), 0.0, LACK, sockel, 0.6)
    Plane(m, (mid, 0, 0), (0, 0, 1), (-1, 0, 0)).sides(offen.intersection(box(-9, 0.05, 99, 9)), 0.0, -0.35, PUTZ, hell, inward=True)
    # Laibung am Hofende und Rückseite der Torwand
    a0, a1 = z0 + 0.12, z1 - 0.12
    rest = box(z0, 0.05, z1, 3.4).difference(box(a0, 0, a1, 2.92))
    Plane(m, (x1 - 0.38, 0, 0), (0, 0, 1), (-1, 0, 0)).face(rest, 0.0, PUTZ, tuple(c * 0.92 for c in hell))
    Plane(m, (x1, 0, 0), (0, 0, 1), (-1, 0, 0)).sides(box(a0, 0.05, a1, 2.92), 0.0, 0.38, ZIEGEL, (0.80, 0.78, 0.73), inward=True)
    vorn = box(z0, 0.05, z1, 3.55).difference(box(H.GATE[0], 0, H.GATE[1], 3.12))
    Plane(m, (x0, 0, 0), (0, 0, -1), (1, 0, 0)).face(affinity.scale(vorn, -1, 1, origin=(0, 0)), 0.0, PUTZ, hell)
    m.quad((H.FRONT_X, GROUND + 0.004, z0), (x1, GROUND + 0.004, z0), (x1, GROUND + 0.004, z1), (H.FRONT_X, GROUND + 0.004, z1), (0, 1, 0), BETON, (0.41, 0.40, 0.385), 0.5,
           [(H.FRONT_X, z0), (x1, z0), (x1, z1), (H.FRONT_X, z1)])
    for x in (-13.9, -8.3):
        m.cyl((x, 2.25, z0), (x, 2.25, z0 + 0.06), 0.13, LACK, (0.3, 0.3, 0.3), 28)
        m.cyl((x, 2.25, z0 + 0.05), (x, 2.25, z0 + 0.13), 0.115, GLAS, (0.8, 0.7, 0.5), 28, 0.07)
    m.box((-9.7, 1.75, z1 - 0.12), (-9.1, 2.35, z1), LACK, (0.62, 0.61, 0.57))         # Zählerkasten
    m.cyl((x0, 3.2, z1 - 0.06), (x1 - 0.4, 3.2, z1 - 0.06), 0.03, LACK, (0.6, 0.58, 0.52), 6)


def shop_inside(m, pl, rng):
    """Schaufenster: Podest voller Pflanzen, davor Hundefiguren, Dosen und Kärtchen, hinten dunkel."""
    u0, u1, y0, y1 = 2.24, 4.91, 1.0, 3.1
    dunkel = (0.15, 0.13, 0.11)
    pl.face(box(u0, y0, u1, y1), -1.15, LADEN, dunkel)
    x = H.FRONT_X
    for z, n in ((u0, 1), (u1, -1)):
        m.quad((x + 0.2, y0, z), (x + 1.15, y0, z), (x + 1.15, y1, z), (x + 0.2, y1, z), (0, 0, n), LADEN, dunkel)
    m.quad((x + 0.2, y1, u0), (x + 1.15, y1, u0), (x + 1.15, y1, u1), (x + 0.2, y1, u1), (0, -1, 0), LADEN, dunkel)
    m.quad((x + 0.2, y0 + 0.03, u0), (x + 1.15, y0 + 0.03, u0), (x + 1.15, y0 + 0.03, u1), (x + 0.2, y0 + 0.03, u1), (0, 1, 0), LADEN, (0.45, 0.36, 0.26))
    y = y0 + 0.03
    grn = [(0.16, 0.34, 0.12), (0.22, 0.42, 0.15), (0.12, 0.27, 0.12), (0.32, 0.46, 0.18)]
    for k in range(13):          # Töpfe mit Stämmen und Blättern
        z = u0 + 0.2 + k * 0.19 + rng.uniform(-0.08, 0.08)
        px = x + rng.uniform(0.5, 0.95)
        m.cyl((px, y, z), (px, y + 0.2, z), 0.08, LADEN, (0.55, 0.28, 0.17), 8, 0.11)
        h = rng.uniform(0.8, 1.8)
        for s in range(4):
            q = np.array([px, y + 0.18, z])
            for i in range(7):
                nxt = q + (rng.uniform(-0.07, 0.07), h / 7, rng.uniform(-0.1, 0.1))
                m.cyl(q, nxt, 0.008, LADEN, (0.3, 0.24, 0.14), 4, cap=False)
                q = nxt
                for _ in range(5):
                    a, l = rng.uniform(0, math.tau), rng.uniform(0.09, 0.2)
                    d = np.array([math.cos(a), rng.uniform(-0.5, 0.5), math.sin(a)]) * l
                    w = np.cross(d, (0.2, 1, 0.1))
                    w = w / np.linalg.norm(w) * l * 0.32
                    c = rng.choice(grn)
                    n = np.cross(w, d)
                    for sgn in (1, -1):
                        m.quad(q, q + d * 0.5 + w, q + d, q + d * 0.5 - w, n * sgn, LADEN, c)
    dog_cols = [(0.88, 0.88, 0.86), (0.62, 0.74, 0.84), (0.72, 0.58, 0.38), (0.9, 0.86, 0.8), (0.25, 0.2, 0.17)]
    for k in range(8):           # Hundefiguren: Rumpf, vier Beine, Kopf mit Ohren, Schweif
        z = u0 + 0.2 + k * 0.3
        px, s, c = x + 0.34 + 0.05 * (k % 2), rng.uniform(0.75, 1.15), dog_cols[k % 5]
        f = 1 if k % 3 else -1
        m.box((px - 0.022 * s, y + 0.07 * s, z - 0.06 * s), (px + 0.022 * s, y + 0.125 * s, z + 0.06 * s), LADEN, c)
        for a in (-1, 1):
            for b in (-1, 1):
                m.cyl((px + 0.014 * a * s, y, z + 0.046 * b * s), (px + 0.014 * a * s, y + 0.08 * s, z + 0.046 * b * s), 0.009 * s, LADEN, c, 6, 0.012 * s)
        m.cyl((px, y + 0.11 * s, z + 0.05 * f * s), (px, y + 0.17 * s, z + 0.075 * f * s), 0.018 * s, LADEN, c, 6)
        m.box((px - 0.02 * s, y + 0.155 * s, z + 0.045 * f * s), (px + 0.02 * s, y + 0.2 * s, z + 0.12 * f * s), LADEN, c)
        for a in (-1, 1):
            m.box((px + a * 0.02 * s - 0.005, y + 0.15 * s, z + 0.05 * f * s), (px + a * 0.02 * s + 0.005, y + 0.2 * s, z + 0.075 * f * s), LADEN, tuple(v * 0.8 for v in c))
        m.cyl((px, y + 0.12 * s, z - 0.06 * f * s), (px, y + 0.17 * s, z - 0.09 * f * s), 0.008 * s, LADEN, c, 5)
    for k in range(9):
        z = u0 + 0.12 + k * 0.3 + rng.uniform(-0.05, 0.05)
        px = x + 0.45 + rng.uniform(0, 0.08)
        m.cyl((px, y, z), (px, y + rng.uniform(0.08, 0.17), z), 0.022, LADEN, rng.choice([(0.8, 0.5, 0.15), (0.75, 0.2, 0.2), (0.85, 0.85, 0.8), (0.3, 0.5, 0.35)]), 8)
    for u, yy, w, h, c in ((2.36, 1.95, 0.2, 0.3, (0.88, 0.88, 0.85)), (2.36, 1.6, 0.2, 0.17, (0.85, 0.85, 0.82)), (4.6, 1.55, 0.2, 0.28, (0.72, 0.72, 0.72))):       # Aushänge
        pl.face(box(u, yy, u + w, yy + h), -0.185, LACK, c)
        pl.face(box(u + 0.03, yy + h * 0.45, u + w - 0.03, yy + h * 0.85), -0.183, LACK, tuple(v * 0.55 for v in c))
    pl.face(Point(4.7, 1.42).buffer(0.085, 8), -0.185, LACK, (0.2, 0.52, 0.42))
    pl.face(Point(4.7, 1.42).buffer(0.055, 8), -0.183, LACK, (0.85, 0.88, 0.84))


# ====================================================================================================== Häuser am Hof

def brick_side(m, origin, u, n, length, eave, axes, color, kind=ZIEGEL, holes=(), base=True, first=1.0, floors=4, open_ground=(), wide=1.1, seed=0.0, blind=()):
    """Ziegelwand mit weißen Stichbogenfenstern. `axes`: Fenstermitten; `open_ground`: diese Achsen haben im Erdgeschoss keine Scheibe
    (dahinter liegt die Wohnung). `blind`: [(Achse, Stock)] ohne Fenster."""
    p = Plane(m, origin, u, n)
    fh = (eave - 0.9) / floors
    cut = [h for h in holes]
    for f in range(floors):
        y0 = first if f == 0 else 0.55 + fh * f + 0.75
        hh = [2.0, 1.95, 1.9, 1.65][min(f, 3)]
        for i, a in enumerate(axes):
            if (i, f) in blind:
                continue
            w = wide if not isinstance(a, tuple) else a[1]
            c = a if not isinstance(a, tuple) else a[0]
            cut.append(p.window(c - w / 2, c + w / 2, y0, y0 + hh, w * 0.13, 0.13, 2 if w > 0.7 else 1, 0.7, reveal=(kind, tuple(v * 0.9 for v in color)),
                                sill=(kind, tuple(v * 0.72 for v in color)), seed=(seed + i * 0.137 + f * 0.291) % 1.0, glass=not (f == 0 and i in open_ground)))
            # Sturz aus hochkant gestellten Ziegeln
            top = arc_top(c - w / 2 - 0.12, c + w / 2 + 0.12, y0 + hh - 0.35, y0 + hh + 0.22, w * 0.13 + 0.02)
            sturz = top.difference(arc_top(c - w / 2, c + w / 2, y0, y0 + hh, w * 0.13)).intersection(box(-99, y0 + hh - w * 0.13 - 0.03, 99, 99))
            p.slab(sturz, 0.0, 0.012, kind, tuple(v * 0.88 for v in color), 1.0)
    wall = box(0, 0.0, length, eave).difference(unary_union(cut)) if cut else box(0, 0, length, eave)
    p.face(wall, 0.0, kind, color)
    if base:
        doors = unary_union([h for h in holes if h.bounds[1] < 0.5]) if holes else Polygon()
        kel = [box((a[0] if isinstance(a, tuple) else a) - 0.36, 0.2, (a[0] if isinstance(a, tuple) else a) + 0.36, 0.5) for a in axes[::2] if wide > 0.8]
        kel = [k for k in kel if not k.intersects(doors)]
        s = box(0, 0.03, length, 0.62).difference(doors.buffer(0.02, join_style=2) if not doors.is_empty else doors)
        p.slab(s.difference(unary_union(kel)) if kel else s, 0.0, 0.05, PUTZ, WEISS)
        for k in kel:
            a0, b0, a1, b1 = k.bounds
            p.face(k, 0.01, LACK, (0.42, 0.44, 0.45))
            for i in range(5):
                y = b0 + (i + 0.5) * (b1 - b0) / 5
                p.slab(box(a0, y - 0.008, a1, y + 0.008), 0.01, 0.035, LACK, (0.6, 0.62, 0.63))
    p.slab(box(0, eave - 0.32, length, eave - 0.2), 0.0, 0.06, kind, tuple(v * 0.85 for v in color))
    p.slab(box(0, eave - 0.2, length, eave), 0.0, 0.14, kind, tuple(v * 0.9 for v in color))
    return p


def roof_x(m, x0, x1, z0, z1, eave, rise, gables=(ZIEGEL_ALT, BRAUN)):
    """Satteldach, First in x."""
    zc = (z0 + z1) / 2
    d = (0.24, 0.24, 0.25)
    o = 0.22
    m.quad((x0, eave, z1 + o), (x1, eave, z1 + o), (x1, eave + rise, zc), (x0, eave + rise, zc), (0, z1 - zc, rise), SCHIEFER, d)
    m.quad((x0, eave, z0 - o), (x1, eave, z0 - o), (x1, eave + rise, zc), (x0, eave + rise, zc), (0, zc - z0, -rise), SCHIEFER, d)
    for x, n in ((x0, -1), (x1, 1)):
        m.add([(x, eave, z0), (x, eave, z1), (x, eave + rise, zc)], (n, 0, 0), [(0, 1, 2)], *gables, [(z0, 0), (z1, 0), (zc, rise)])


def gutter(m, a, b):
    m.cyl(a, b, 0.07, LACK, (0.42, 0.44, 0.44), 6)


def yard(m, rng):
    eave = 14.2
    X, Z = H.YARD_X, H.YARD_Z
    # --- links: langes Ziegelhaus, am Ende der Eingang im Bogen
    d0, d1 = H.OPENINGS["house_door"][:2]
    entry = arc_top(d0, d1, 0.05, H.OPENINGS["house_door"][3], 0.16)
    axes = [1.5, 3.95, 6.4, 8.85, 11.3, 13.75, 16.2, 19.5]
    p = brick_side(m, (0, 0, 0), (1, 0, 0), (0, 0, 1), H.WING[0][0], eave, axes, ROT, holes=[entry], blind=[(7, 0)], seed=0.1)
    p.sides(entry, 0.0, -0.36, ZIEGEL, tuple(c * 0.9 for c in ROT), inward=True)
    bogen = arc_top(d0 - 0.14, d1 + 0.14, 2.45, H.OPENINGS["house_door"][3] + 0.25, 0.19).difference(entry).intersection(box(0, 2.62, 99, 9))
    p.slab(bogen, 0.0, 0.012, ZIEGEL, tuple(c * 0.85 for c in ROT), 1.0)
    lantern(m, (d0 - 0.4, 2.35, 0.0), (0, 0, 1))
    for x in (0.25, 17.4):
        m.cyl((x, GROUND, 0.09), (x, eave, 0.09), 0.045, LACK, (0.35, 0.27, 0.23), 8)
    m.cyl((20.72, GROUND, 0.07), (20.72, eave, 0.07), 0.035, LACK, (0.35, 0.27, 0.23), 8)
    m.box((20.55, 3.0, 0.02), (20.68, 3.2, 0.08), LACK, (0.8, 0.8, 0.78))
    gutter(m, (0, eave, 0.2), (21.2, eave, 0.2))
    # Rückseite und linker Giebel
    brick_side(m, (21.4, 0, -11.35), (-1, 0, 0), (0, 0, -1), 16.4, eave, [1.6, 4.1, 6.6, 9.1, 11.6, 14.1], BRAUN, ZIEGEL_ALT, base=False, seed=0.3)
    brick_side(m, (5.0, 0, -11.35), (0, 0, 1), (-1, 0, 0), 6.35, eave, [2.0, 4.6], BRAUN, ZIEGEL_ALT, base=False, seed=0.5)
    brick_side(m, (5.0, 0, -5.0), (-1, 0, 0), (0, 0, -1), 5.0, eave, [2.5], BRAUN, ZIEGEL_ALT, base=False, seed=0.6)
    brick_side(m, (0, 0, -5.0), (0, 0, 1), (-1, 0, 0), 5.0, eave, [], BRAUN, ZIEGEL_ALT, base=False)
    roof_x(m, 5.0, 21.4, -11.35, 0.0, eave, 2.3)
    m.quad((0, eave, -5), (5, eave, -5), (5, eave + 1.0, 0), (0, eave + 1.0, 0), (0, 1, -0.2), SCHIEFER, (0.24, 0.24, 0.25))

    # --- hinten: Querhaus. Neben dem Eingang eine Schräge mit dem Fenster des Zimmers, dann die Wand der Küche
    (ax, az), (bx, bz) = H.WING
    W = H.WING_X
    ln = math.hypot(bx - ax, bz - az)
    brick_side(m, (ax, 0, az), (1, 0, 1), (-1, 0, 1), ln, eave, [0.902], ROT, open_ground=(0,), seed=0.2)
    brick_side(m, (W, 0, bz), (0, 0, 1), (-1, 0, 0), 5.5 - bz, eave, [(3.35 - bz, 1.4)], ROT, open_ground=(0,), seed=0.45)
    m.cyl((W - 0.05, GROUND, bz + 0.1), (W - 0.05, eave, bz + 0.1), 0.03, LACK, (0.4, 0.32, 0.28), 6)
    brick_side(m, (W, 0, 5.5), (1, 0, 0), (0, 0, 1), 26.4 - W, eave, [1.8], BRAUN, ZIEGEL_ALT, base=False, blind=[(0, 0)], seed=0.7,
               holes=[box(-0.1, -0.1, 26.5 - W, 3.62)])          # unten liegt hier das Bad, die Wand beginnt über dem Garagendach
    # Rückseite zum Lichthof (dort kommt niemand hin)
    brick_side(m, (26.4, 0, 5.5), (0, 0, -1), (1, 0, 0), 5.22, eave, [1.6, 3.9], ROT, base=False, seed=0.8)
    brick_side(m, (26.4, 0, 0.28), (1, 0, 0), (0, 0, 1), 5.0, eave, [2.5], ROT, base=False, seed=0.45)
    brick_side(m, (31.4, 0, 0.28), (0, 0, -1), (1, 0, 0), 15.5, eave, [2.0, 4.8, 8.8, 13.0], BRAUN, ZIEGEL_ALT, base=False, seed=0.9)
    m.quad((26.4, GROUND + 0.004, 0.28), (31.4, GROUND + 0.004, 0.28), (31.4, GROUND + 0.004, 5.9), (26.4, GROUND + 0.004, 5.9), (0, 1, 0), BETON, (0.42, 0.41, 0.39), 0.3)
    # Mansarde aus Schiefer mit Kupferkante (türkis angelaufen)
    kup = (0.36, 0.55, 0.50)
    top = eave + 1.5
    d = (0.27, 0.29, 0.31)
    fuss = [(ax - 0.11, -0.15), (W - 0.15, bz - 0.04), (W - 0.15, 5.65), (26.5, 5.65), (26.5, 0.3)]          # Traufe und Kante oben, am Hof entlang
    kante = [(ax + 0.6, -0.9), (W + 0.9, bz - 0.55), (W + 0.9, 4.8), (25.5, 4.8), (25.5, 0.3)]
    for (p0, p1, q0, q1) in zip(fuss, fuss[1:], kante, kante[1:]):
        dx, dz = p1[0] - p0[0], p1[1] - p0[1]
        w = math.hypot(dx, dz)
        m.quad((p0[0], eave, p0[1]), (p1[0], eave, p1[1]), (q1[0], top, q1[1]), (q0[0], top, q0[1]), (-dz / w * 1.5, 1.0, dx / w * 1.5), SCHIEFER, d)
    m.quad((W + 0.9, top, 4.8), (25.5, top, 4.8), (25.5, top, -0.9), (W + 0.9, top, -0.9), (0, 1, 0), BETON, (0.3, 0.3, 0.3))
    m.add([(kante[0][0], top, kante[0][1]), (W + 0.9, top, bz - 0.55), (W + 0.9, top, -0.9)], (0, 1, 0), [(0, 1, 2)], BETON, (0.3, 0.3, 0.3), [(0, 0), (1, 1), (1, 0)])
    m.box((21.4, eave, -15.3), (31.4, top - 0.4, 0.28), SCHIEFER, d, skip="yZ")
    for a, b in zip([(ax - 0.1, 0.05), (W - 0.1, bz), (W - 0.1, 5.62)], [(W - 0.1, bz), (W - 0.1, 5.62), (26.5, 5.62)]):
        m.cyl((a[0], eave + 0.02, a[1]), (b[0], eave + 0.02, b[1]), 0.085, LACK, kup, 8)
    m.box((23.0, top, 1.0), (24.0, top + 1.3, 1.6), ZIEGEL_ALT, BRAUN)

    # --- Garage am Ende: weißes Rolltor, offene Bucht, Brüstung mit dunklem Blech
    gh = 3.75
    g = Plane(m, (X, 0, 0), (0, 0, 1), (-1, 0, 0))
    r0, r1 = 5.95, 8.15
    b0, b1 = 8.5, 10.7
    tor, bucht = box(r0, 0.05, r1, 2.45), box(b0, 0.05, b1, 2.45)
    alt = (0.45, 0.38, 0.32)
    wand = box(5.5, 0.0, Z, gh)
    g.face(wand.difference(unary_union([tor, bucht])).intersection(box(0, 2.75, 99, 99)), 0.0, ZIEGEL_ALT, alt)
    g.face(wand.difference(unary_union([tor, bucht])).intersection(box(0, 0, 99, 2.75)), 0.0, PUTZ, (0.66, 0.62, 0.55))
    g.slab(box(5.5, 0.03, r0 - 0.04, 1.35), 0.0, 0.06, PUTZ, WEISS)
    g.slab(box(r1 + 0.04, 0.03, b0 - 0.04, 1.35), 0.0, 0.06, PUTZ, WEISS)
    g.slab(box(5.5, 2.7, Z, 2.82), 0.0, 0.1, STEIN, (0.5, 0.47, 0.43))
    g.slab(box(5.5, gh - 0.1, Z, gh + 0.06), -0.3, 0.12, LACK, (0.13, 0.13, 0.14))
    g.sides(tor, 0.0, -0.18, PUTZ, (0.7, 0.67, 0.6), inward=True)
    g.face(tor, -0.18, ROLLTOR, (0.80, 0.82, 0.83))
    g.sides(bucht, 0.0, -0.3, PUTZ, (0.7, 0.67, 0.6), inward=True)
    m.quad((X, 0.0, 5.5), (W, 0.0, 5.5), (W, gh, 5.5), (X, gh, 5.5), (0, 0, -1), ZIEGEL_ALT, alt, 0, [(X, 0), (W, 0), (W, gh), (X, gh)])          # Seite zur Nische
    # Bucht innen: 5,6 m tief, roher Putz, Betonboden
    x2 = H.GARAGE[1] - 0.4
    bi0, bi1 = b0 - 0.2, b1 + 0.6
    roh = (0.42, 0.40, 0.37)
    m.quad((X + 0.3, 0.05, bi0), (x2, 0.05, bi0), (x2, 2.7, bi0), (X + 0.3, 2.7, bi0), (0, 0, 1), PUTZ, roh)
    m.quad((X + 0.3, 0.05, bi1), (x2, 0.05, bi1), (x2, 2.7, bi1), (X + 0.3, 2.7, bi1), (0, 0, -1), PUTZ, roh)
    m.quad((x2, 0.05, bi0), (x2, 0.05, bi1), (x2, 2.7, bi1), (x2, 2.7, bi0), (-1, 0, 0), ZIEGEL_ALT, alt)
    m.quad((X, 2.7, bi0), (x2, 2.7, bi0), (x2, 2.7, bi1), (X, 2.7, bi1), (0, -1, 0), BETON, (0.3, 0.3, 0.29))
    back = box(bi0, 0.05, bi1, 2.7).difference(bucht)
    Plane(m, (X + 0.3, 0, 0), (0, 0, -1), (1, 0, 0)).face(affinity.scale(back, -1, 1, origin=(0, 0)), 0.0, PUTZ, roh)
    m.quad((X - 0.1, GROUND + 0.008, bi0), (x2, GROUND + 0.008, bi0), (x2, GROUND + 0.008, bi1), (X - 0.1, GROUND + 0.008, bi1), (0, 1, 0), BETON, (0.33, 0.33, 0.32), 0.3,
           [(X, bi0), (x2, bi0), (x2, bi1), (X, bi1)])
    m.quad((X, gh - 0.08, 5.5), (27.0, gh - 0.08, 5.5), (27.0, gh - 0.08, 20), (X, gh - 0.08, 20), (0, 1, 0), BETON, (0.27, 0.27, 0.27))
    # Brandmauer dahinter, unten verputzt, oben dunkle Pappe
    f = Plane(m, (27.0, 0, 0), (0, 0, 1), (-1, 0, 0))
    f.face(box(5.5, 3.0, 26, 6.6), 0.0, PUTZ, (0.60, 0.53, 0.44))
    f.slab(box(5.5, 6.6, 26, 10.4), 0.0, 0.05, SCHIEFER, (0.27, 0.215, 0.215))
    m.box((27.0, 0, 5.9), (35.5, 10.4, 26.0), ZIEGEL_ALT, BRAUN, skip="xy")
    m.box((20.7, 0, 19.0), (27.0, 10.4, 26.0), ZIEGEL_ALT, BRAUN, skip="y")
    m.box((26.9, 10.4, 5.4), (35.6, 10.6, 26.1), BETON, (0.25, 0.25, 0.25))

    # --- rechts: graubraunes Ziegelhaus mit Vorsprung, rote Tür
    rt = Plane(m, (20.8, 0, Z), (-1, 0, 0), (0, 0, -1))
    del rt
    tuer = box(9.6, 0.05, 10.65, 2.65)                              # u = 20.8 - x
    q = brick_side(m, (20.8, 0, Z), (-1, 0, 0), (0, 0, -1), 22.2, eave, [2.2, (5.6, 0.55), (8.4, 0.55), 13.4, 15.9, 18.4, 20.9], BRAUN, ZIEGEL_ALT, holes=[tuer],
                   blind=[(0, 0), (4, 0), (5, 0), (6, 0)], seed=0.45)
    rot = (0.46, 0.09, 0.10)
    q.sides(tuer, 0.0, -0.16, ZIEGEL_ALT, BRAUN, inward=True)
    q.face(tuer, -0.16, LACK, rot)
    q.slab(tuer.difference(tuer.buffer(-0.08, join_style=2)), -0.16, -0.1, LACK, tuple(c * 0.8 for c in rot))
    q.slab(box(9.6, 2.08, 10.65, 2.16), -0.16, -0.1, LACK, tuple(c * 0.8 for c in rot))
    q.face(box(9.72, 2.18, 10.53, 2.55), -0.15, GLAS, (0.1, 0.1, 0.1), 0.2)
    q.face(box(9.78, 1.2, 10.47, 1.95), -0.15, GLAS, (0.12, 0.1, 0.1), 0.22)
    q.slab(box(9.74, 1.02, 9.8, 1.2), -0.16, -0.08, LACK, (0.7, 0.68, 0.6))
    q.slab(box(8.95, 1.55, 9.3, 1.78), 0.0, 0.015, LACK, (0.86, 0.84, 0.82))         # kleines Schild neben der Tür
    q.slab(box(9.4, 0.03, 10.85, 0.16), 0.0, 0.35, STEIN, (0.6, 0.58, 0.54))
    # zwei Garagen im Haus, davor ein Vordach aus Blech
    for a in (13.0, 16.1):
        t = box(a, 0.05, a + 2.6, 2.4)
        q.slab(box(a - 0.12, 0.05, a + 2.72, 2.55).difference(t), 0.0, 0.06, LACK, (0.62, 0.63, 0.63))
        q.slab(t, 0.0, 0.02, ROLLTOR, (0.80, 0.82, 0.83))
    vd = [q.at(12.7, 2.95, 0.0), q.at(19.1, 2.95, 0.0), q.at(19.1, 2.68, 1.15), q.at(12.7, 2.68, 1.15)]
    m.quad(*vd, (0, 1.15, -0.27), ROLLTOR, (0.33, 0.35, 0.37))
    m.quad(*[(p[0], p[1] - 0.04, p[2]) for p in vd], (0, -1.15, 0.27), LACK, (0.3, 0.29, 0.28))
    lo, hi = np.minimum(vd[2], vd[3]), np.maximum(vd[2], vd[3])
    m.box((lo[0], 2.6, lo[2] - 0.03), (hi[0], 2.72, lo[2] + 0.02), LACK, (0.25, 0.26, 0.27))
    for u in (12.9, 15.85, 18.9):
        m.cyl(q.at(u, 2.1, 0.02), q.at(u, 2.66, 1.0), 0.025, LACK, (0.25, 0.26, 0.27), 6)
    gutter(m, (-1.4, eave, Z - 0.2), (20.8, eave, Z - 0.2))
    for x in (20.5, 8.3):
        m.cyl((x, GROUND, Z - 0.09), (x, eave, Z - 0.09), 0.045, LACK, (0.33, 0.3, 0.28), 8)
    brick_side(m, (-1.4, 0, Z), (0, 0, 1), (-1, 0, 0), 5.1, eave, [(2.4, 0.6)], BRAUN, ZIEGEL_ALT, base=False, seed=0.35)
    roof_x(m, -1.4, 20.8, Z, 19.0, eave, 1.9)
    m.box((20.8, 0, Z), (20.82, eave, 19.0), ZIEGEL_ALT, BRAUN, skip="xyYzZ")

    # Garagenbau rechts hinten: zwei weiße Rolltore zum Hof
    gx0, gx1, gz = 16.3, X, 10.9
    v = Plane(m, (gx1, 0, gz), (-1, 0, 0), (0, 0, -1))
    tore = [box(0.25, 0.05, 2.25, 2.3), box(2.5, 0.05, 4.5, 2.3)]
    v.face(box(0, 0, gx1 - gx0, 3.0).difference(unary_union(tore)), 0.0, ZIEGEL_ALT, alt)
    for t in tore:
        v.sides(t, 0.0, -0.12, PUTZ, (0.7, 0.67, 0.6), inward=True)
        v.face(t, -0.12, ROLLTOR, (0.80, 0.82, 0.83))
    v.slab(box(0, 2.95, gx1 - gx0, 3.12), -0.3, 0.1, LACK, (0.14, 0.14, 0.15))
    m.quad((gx0, 0, gz), (gx0, 0, Z), (gx0, 3.05, Z), (gx0, 3.05, gz), (-1, 0, 0), ZIEGEL_ALT, alt)
    m.quad((gx0, 3.05, gz), (gx1, 3.05, gz), (gx1, 3.05, Z), (gx0, 3.05, Z), (0, 1, 0), BETON, (0.27, 0.27, 0.27))

    # --- vorn rechts: niedriger weißer Bau hinter den Containern
    w = Plane(m, (-1.4, 0, 14.15), (-1, 0, 0), (0, 0, -1))
    gitter = box(1.3, 2.3, 2.3, 2.72)
    w.face(box(0, 0, 4.2, 3.15).difference(gitter), 0.0, PUTZ, (0.84, 0.82, 0.77))
    w.face(gitter, -0.04, LACK, (0.08, 0.07, 0.06))
    for k in range(9):
        w.slab(box(1.34 + k * 0.11, 2.3, 1.37 + k * 0.11, 2.72), -0.04, 0.02, LACK, (0.33, 0.27, 0.2))
    w.slab(gitter.buffer(0.04, join_style=2).difference(gitter), 0.0, 0.03, LACK, (0.36, 0.3, 0.22))
    w.slab(box(-0.1, 3.1, 4.2, 3.26), -0.3, 0.16, LACK, (0.42, 0.42, 0.36))
    m.quad((-5.6, 3.2, 14.15), (-1.4, 3.2, 14.15), (-1.4, 3.2, 19), (-5.6, 3.2, 19), (0, 1, 0), BETON, (0.3, 0.3, 0.3))
    w.slab(box(0, 0.03, 4.2, 0.2), 0.0, 0.03, STEIN, (0.5, 0.5, 0.48))
    # rechter Nachbar: Wand hinter dem Vorderhaus bis zum weißen Bau
    r = Plane(m, (-5.55, 0, Z + 0.25), (0, 0, -1), (1, 0, 0))
    r.face(box(0, 0, 5.4, 3.4), 0.0, PUTZ, (0.72, 0.68, 0.60))
    r.slab(box(0, 3.4, 5.4, 3.5), -0.05, 0.05, STEIN, (0.5, 0.47, 0.43))
    # linker Nachbar: altes Mauerstück bis zur Hausecke des langen Hauses, blassgelbe Ziegel
    n = Plane(m, (H.BACK_X, 0, 0.06), (1, 0, 0), (0, 0, 1))
    n.slab(box(0, 0, 5.62, 4.1), -0.05, 0.0, ZIEGEL_ALT, (0.56, 0.49, 0.39))
    n.slab(box(-0.05, 4.1, 5.62, 4.22), -0.1, 0.06, STEIN, (0.45, 0.43, 0.4))
    n.slab(box(0, 0.03, 5.62, 0.55), 0.0, 0.03, PUTZ, WEISS)
    # Kabel an den Wänden
    for pts in ([(13.0, 3.3, 0.03), (16.0, 3.36, 0.03), (18.6, 3.3, 0.03), (20.6, 3.4, 0.03)], [(W - 0.03, 3.45, 1.8), (W - 0.03, 3.5, 3.3), (W - 0.03, 3.42, 5.3)]):
        for a, b in zip(pts, pts[1:]):
            m.cyl(a, b, 0.008, LACK, (0.7, 0.68, 0.62), 4, cap=False)
    # Rinne im Asphalt, heller Betonplatz der Tonnen, Gullydeckel
    m.box((-5.4, GROUND, 9.35), (15.8, GROUND + 0.012, 9.6), BETON, (0.17, 0.17, 0.17), 0.3, skip="y")
    m.quad((-5.5, GROUND + 0.014, 9.75), (-1.3, GROUND + 0.014, 9.75), (-0.4, GROUND + 0.014, 14.1), (-5.5, GROUND + 0.014, 14.1), (0, 1, 0), BETON, (0.68, 0.67, 0.64), 0.3,
           [(-5.5, 9.75), (-1.3, 9.75), (-0.4, 14.1), (-5.5, 14.1)])
    m.box((7.2, GROUND, 6.0), (7.75, GROUND + 0.014, 6.55), LACK, (0.14, 0.14, 0.145), skip="y")


def taper(m, c, y0, y1, a, b, kind, color):
    """Kasten, unten `a` und oben `b` halbe Maße (längs, quer): c = (Punkt, Richtung längs)."""
    (x, _, z), d = c
    d = np.array([d[0], 0, d[1]]) / math.hypot(*d)
    n = np.array([-d[2], 0, d[0]])
    o = np.array([x, 0, z])
    def ring(y, h):
        return [o + d * sx * h[0] + n * sz * h[1] + (0, y, 0) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    lo, hi = ring(y0, a), ring(y1, b)
    for k in range(4):
        j = (k + 1) % 4
        out = [-n, d, n, -d][k]
        m.quad(lo[k], lo[j], hi[j], hi[k], out, kind, color)
    m.quad(*hi, (0, 1, 0), kind, color)
    m.quad(*lo, (0, -1, 0), kind, color)


def bin240(m, x, z, front, lid, open_=0.0):
    """Mülltonne 240 l, `front` = Blickrichtung (x, z)."""
    d = np.array(front, float) / math.hypot(*front)
    side = np.array([-d[1], d[0]])
    sw = (0.075, 0.075, 0.08)
    g = GROUND
    c = ((x, 0, z), side)
    taper(m, c, g + 0.06, g + 0.95, (0.23, 0.26), (0.285, 0.345), LACK, sw)
    taper(m, c, g + 0.93, g + 0.98, (0.3, 0.36), (0.3, 0.36), LACK, tuple(v * 0.9 for v in lid))
    taper(m, c, g + 0.98, g + 1.05, (0.3, 0.36), (0.25, 0.28), LACK, lid)
    b = np.array([x, 0, z]) - np.array([d[0], 0, d[1]]) * 0.36
    s3 = np.array([side[0], 0, side[1]])
    m.cyl(b - s3 * 0.24 + (0, g + 1.0, 0), b + s3 * 0.24 + (0, g + 1.0, 0), 0.018, LACK, sw, 6)
    for k in (-1, 1):
        w = np.array([x, 0, z]) - np.array([d[0], 0, d[1]]) * 0.24 + s3 * k * 0.2 + (0, g + 0.1, 0)
        m.cyl(w, w + s3 * k * 0.05, 0.1, LACK, (0.03, 0.03, 0.03), 12)


def container(m, x, z, front):
    """Rollcontainer 1100 l, schwarz mit flachem Deckel."""
    d = np.array(front, float) / math.hypot(*front)
    side = np.array([-d[1], d[0]])
    s3, d3 = np.array([side[0], 0, side[1]]), np.array([d[0], 0, d[1]])
    sw, g, o = (0.085, 0.085, 0.09), GROUND, np.array([x, 0, z])
    c = ((x, 0, z), side)
    taper(m, c, g + 0.2, g + 0.42, (0.56, 0.36), (0.62, 0.44), LACK, sw)
    taper(m, c, g + 0.42, g + 1.18, (0.62, 0.44), (0.67, 0.5), LACK, sw)
    taper(m, c, g + 1.18, g + 1.25, (0.69, 0.53), (0.69, 0.53), LACK, tuple(v * 1.3 for v in sw))
    taper(m, c, g + 1.25, g + 1.36, (0.67, 0.5), (0.6, 0.36), LACK, tuple(v * 1.15 for v in sw))
    for k in (-0.42, -0.14, 0.14, 0.42):
        q = o + s3 * k + d3 * 0.46
        m.box(tuple(np.minimum(q - 0.02, q + 0.02) * (1, 0, 1) + (0, g + 0.5, 0)), tuple(np.maximum(q - 0.02, q + 0.02) * (1, 0, 1) + (0, g + 1.14, 0)), LACK, sw)
    m.cyl(o - s3 * 0.5 + d3 * 0.55 + (0, g + 1.02, 0), o + s3 * 0.5 + d3 * 0.55 + (0, g + 1.02, 0), 0.017, LACK, (0.35, 0.35, 0.36), 6)
    for a in (-1, 1):
        for b in (-1, 1):
            q = o + s3 * a * 0.5 + d3 * b * 0.3
            m.cyl(q - s3 * 0.03 + (0, g + 0.1, 0), q + s3 * 0.03 + (0, g + 0.1, 0), 0.1, LACK, (0.03, 0.03, 0.03), 12)
            m.cyl(q + (0, g + 0.1, 0), q + (0, g + 0.24, 0), 0.025, LACK, (0.3, 0.3, 0.3), 5)


def bike(m, x, z, yaw, color, basket=False, small=1.0, lean=0.09):
    """Fahrrad: Reifen als Ring, Speichen, Rahmen, Lenker, Sattel, Schutzbleche."""
    c, s = math.cos(yaw), math.sin(yaw)
    sw, chrom = (0.045, 0.045, 0.05), (0.55, 0.56, 0.58)

    def P(a, y, q=0.0):
        q += y * lean
        return np.array([x + (a * c - q * s) * small, GROUND + y * small, z + (a * s + q * c) * small])
    r = 0.33
    for wx in (-0.53, 0.53):
        pts = [P(wx + r * math.cos(t), r + 0.02 + r * math.sin(t)) for t in np.linspace(0, math.tau, 17)]
        for a, b in zip(pts, pts[1:]):
            m.cyl(a, b, 0.019 * small, LACK, sw, 5, cap=False)
        hub = P(wx, r + 0.02)
        for k in range(0, 16, 2):
            m.cyl(hub, pts[k], 0.0025, LACK, chrom, 3, cap=False)
        m.cyl(P(wx, r + 0.02, -0.05), P(wx, r + 0.02, 0.05), 0.02, LACK, chrom, 6)
        arc = [P(wx + (r + 0.035) * math.cos(t), r + 0.02 + (r + 0.035) * math.sin(t)) for t in np.linspace(0.5, 2.9, 8)]
        for a, b in zip(arc, arc[1:]):
            m.cyl(a, b, 0.022 * small, LACK, color if basket else sw, 4, cap=False)
    k = {"rear": (-0.53, 0.35), "crank": (-0.06, 0.29), "seat": (-0.2, 0.78), "head": (0.36, 0.84), "low": (0.4, 0.68), "front": (0.53, 0.35)}
    for a, b, w in (("rear", "crank", 0.011), ("rear", "seat", 0.01), ("crank", "seat", 0.016), ("crank", "low", 0.019), ("seat", "low" if basket else "head", 0.015),
                    ("head", "low", 0.018), ("low", "front", 0.012)):
        m.cyl(P(*k[a]), P(*k[b]), w * small, LACK, color, 6, cap=False)
    m.cyl(P(-0.2, 0.78), P(-0.235, 0.95), 0.013, LACK, chrom, 6)
    m.box(tuple(P(-0.24, 0.97) - (0.09, 0.03, 0.09)), tuple(P(-0.24, 0.97) + (0.09, 0.03, 0.09)), LACK, sw)
    m.cyl(P(0.36, 0.84), P(0.33, 1.02), 0.013, LACK, chrom, 6)
    m.cyl(P(0.3, 1.04, -0.27), P(0.3, 1.04, 0.27), 0.011, LACK, chrom, 6)
    for q in (-1, 1):
        m.cyl(P(0.3, 1.04, q * 0.27), P(0.2, 1.03, q * 0.3), 0.017, LACK, sw, 6)
        m.box(tuple(P(-0.06 + q * 0.16, 0.29 - q * 0.04, q * 0.12) - (0.045, 0.012, 0.04)), tuple(P(-0.06 + q * 0.16, 0.29 - q * 0.04, q * 0.12) + (0.045, 0.012, 0.04)), LACK, sw)
    m.cyl(P(-0.06, 0.29, 0.05), P(-0.06, 0.29, 0.07), 0.085, LACK, (0.3, 0.3, 0.31), 12)
    m.cyl(P(-0.72, 0.74), P(-0.24, 0.76), 0.03, LACK, sw, 4)
    m.cyl(P(-0.62, 0.74), P(-0.53, 0.35), 0.008, LACK, sw, 4, cap=False)
    if basket:
        o = P(0.56, 0.86)
        taper(m, ((o[0], 0, o[2]), (c, s)), o[1] - 0.02, o[1] + 0.2, (0.11, 0.14), (0.15, 0.19), LACK, (0.13, 0.13, 0.135))
    m.box(tuple(P(-0.76, 0.66) - 0.025), tuple(P(-0.76, 0.66) + 0.025), LACK, (0.7, 0.07, 0.06))


def yard_things(m, rng):
    """Räder am linken Haus, Tonnen, Container. Körper dazu: HomeBuilder._yard_solids."""
    farben = [(0.06, 0.06, 0.065), (0.1, 0.11, 0.12), (0.62, 0.63, 0.64), (0.09, 0.2, 0.14), (0.07, 0.07, 0.08), (0.2, 0.34, 0.5), (0.5, 0.51, 0.52), (0.05, 0.05, 0.06), (0.4, 0.1, 0.09)]
    for k in range(17):
        bike(m, 1.2 + k * 0.62 + rng.uniform(-0.08, 0.08), 0.98 + rng.uniform(-0.08, 0.08), -math.pi / 2 + rng.uniform(0.18, 0.42), farben[(k * 5 + k // 4) % 9], k % 4 == 1,
             rng.uniform(0.94, 1.03), rng.uniform(-0.14, 0.14))
    for x, z, yaw, col, b in ((21.8, 2.55, 0.25, (0.78, 0.07, 0.13), False), (21.8, 3.15, -0.15, (0.82, 0.1, 0.2), True), (21.85, 4.25, 0.1, (0.72, 0.1, 0.28), False),
                              (21.8, 4.95, -0.3, (0.8, 0.8, 0.79), True), (17.0, 0.95, -1.25, (0.38, 0.55, 0.72), True)):
        bike(m, x, z, math.pi + yaw, col, b)
    gelb, blau = (0.93, 0.80, 0.10), (0.07, 0.25, 0.60)
    for x, z, lid in ((-4.95, 0.75, blau), (-4.3, 0.72, blau), (-3.6, 0.7, gelb), (-2.95, 0.72, gelb)):
        bin240(m, x, z, (rng.uniform(-0.08, 0.08), 1), lid)
    for x in (-4.65, -3.1):
        container(m, x, 13.35, (0, -1))
    container(m, -1.55, 13.3, (0.08, -1))
    for z in (10.35, 11.0, 11.65):
        bin240(m, -1.05 + 0.08 * (z - 10), z, (-1, 0.05), gelb)


# Innenräume der Wohnung (x von, x bis, z von, z bis, Höhe): Zimmer vor der Schräge, Küche, Bad, Treppenhaus
ROOMS = [("Zimmer", 21.5, 25.9, -3.9, -0.4, 3.2), ("Küche", 23.25, 25.9, 1.35, 4.45, 3.0), ("Bad", 23.25, 25.9, 4.8, 6.25, 2.4), ("Treppenhaus", 17.5, 20.8, -5.8, -0.4, 3.4)]


def check_rooms(parts):
    """Nichts vom Haus darf in der Wohnung stehen (eine Ziegelwand lief einmal mitten durchs Bad)."""
    bad = {}
    for name, m in parts:
        tri = np.asarray(m.pos)[np.asarray(m.idx).reshape(-1, 3)]
        for room, x0, x1, z0, z1, h in ROOMS:
            lo, hi = np.array([x0, 0.3, z0]), np.array([x1, h, z1])
            for t in tri[(tri.min(1) < hi).all(1) & (tri.max(1) > lo).all(1)]:
                poly = list(t)
                for ax in range(3):
                    for lim, sg in ((lo[ax], 1), (hi[ax], -1)):
                        new = []
                        for a, b in zip(poly, poly[1:] + poly[:1]):
                            da, db = sg * (a[ax] - lim), sg * (b[ax] - lim)
                            if da >= 0:
                                new.append(a)
                            if da * db < 0:
                                new.append(a + (b - a) * (da / (da - db)))
                        poly = new
                if len(poly) > 2:
                    bad[(name, room)] = bad.get((name, room), 0) + 1
    if bad:
        raise SystemExit(f"Hausteile stehen in der Wohnung: {bad}")


def write(parts):
    f = io.BytesIO()
    f.write(struct.pack("<I", len(parts)))
    for name, m in parts:
        n = len(m.pos)
        f.write(name.encode().ljust(24, b"\0"))
        f.write(struct.pack("<II", n, len(m.idx)))
        f.write(np.asarray(m.pos, np.float32).tobytes())
        f.write(np.asarray(m.nor, np.float32).round(3).tobytes())
        f.write((np.clip(np.asarray([(*c[:3], 1.0) for c in m.col]), 0, 1) * 255 + 0.5).astype(np.uint8).tobytes())
        f.write(np.asarray(m.uv, np.float32).round(3).tobytes())
        f.write(np.asarray(m.uv2, np.float32).tobytes())
        f.write(np.asarray(m.idx, np.uint32).tobytes())
        print(f"  {name}: {len(m.idx) // 3} Dreiecke, {n} Ecken")
    raw = f.getvalue()
    OUT.write_bytes(struct.pack("<II", 0x31424B48, len(raw)) + zlib.compress(raw, 9))
    print(f"  {OUT.name} {OUT.stat().st_size / 1024:.0f} KB")


def main():
    rng = random.Random(65)
    front, hof, dinge = Mesh(), Mesh(), Mesh()
    front_house(front, rng)
    yard(hof, rng)
    yard_things(dinge, rng)
    parts = [("vorderhaus", front), ("hof", hof), ("dinge", dinge)]
    check_rooms(parts)
    write(parts)


if __name__ == "__main__":
    main()
