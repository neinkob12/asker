"""Kulisse hinter dem Kartenrand (Auftrag 56, zweite Runde): Häuserzeilen, die die Straßen draußen fortsetzen und abschließen, das andere
Rheinufer mit Bäumen und Häusern und je eine Brücke in der Ferne. Nur Netze für assets/world/far.glb: ohne Kollision, ohne Schatten.

Eine Hauswand ist ein einziges Viereck mit dem Fassaden-Shader (Fenster und Licht am Abend kommen aus dem Shader), ein Haus kostet
14 Dreiecke. Je Kartenseite ein Knoten, damit der Blickkegel ganze Seiten weglässt.
"""
from __future__ import annotations

import math
import random

import numpy as np
from shapely import prepare
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

from glb import Node, Primitive
from meshkit import Soup
from square import DARK, KIT, PALE, STEEL, lin

START = 9.0          # so weit hinter dem Rand beginnt die Kulisse
REACH = 250.0        # so weit laufen die Straßen draußen weiter; dahinter schließt eine Zeile die Sicht ab
ROWS = (START, 70.0)
DEEP = 11.0          # Haustiefe
SEED = 5606

LEAF = [lin((66, 104, 52)), lin((78, 116, 56)), lin((56, 92, 50)), lin((96, 122, 60))]


class Houses:
    """Sammelt Häuser je Kartenseite und schreibt sie mit den Materialien der echten Häuser (facade, roof)."""

    def __init__(self, make_bucket, colors, roofs, srgb):
        self.make, self.colors, self.roofs, self.srgb = make_bucket, colors, roofs, srgb
        self.parts = {}

    def add(self, side, ring, floors, rng, gable=True, base=0.0):
        """ring: vier Ecken gegen den Uhrzeigersinn; die Seite 0-1 liegt an der Straße, der First läuft parallel dazu."""
        walls, roof = self.parts.setdefault(side, (self.make("facade"), self.make("roof")))
        eave = 3.9 + (floors - 1) * 3.1 + 0.2
        rise = min(DEEP / 2 * 0.72, 4.4) if gable else 0.0
        rgb = self.srgb(rng.choice(self.colors)) * rng.uniform(0.88, 1.02)
        tint = self.srgb(rng.choice(self.roofs))
        style = rng.choice([0, 0, 2, 2, 1, 3]) if floors > 3 else 0
        if style == 3:
            rgb = self.srgb(rng.choice([(140, 74, 58), (122, 66, 54), (110, 72, 62)]))
        code = style + (math.floor(rng.random() * 1024.0) + 0.5) / 1024.0
        col = np.array([*rgb, min(eave / 32.0, 1.0)], np.float32)
        p = [np.array((x, base, -y), np.float32) for x, y in ring]
        up = np.array((0, eave, 0), np.float32)
        for k in range(4):
            a, b = p[k], p[(k + 1) % 4]
            ln = round(float(np.linalg.norm(b - a)), 3)
            n = np.cross(b - a, up)
            n = n / np.linalg.norm(n)
            walls.add([a, b, b + up, a + up], [0, 1, 2, 0, 2, 3], tuple(n), col=col,
                      uv=[(0, 0), (ln, 0), (ln, eave), (0, eave)], uv2=[(code, ln)] * 4)
        rc = np.array([*tint, 1.0], np.float32)
        a, b, c, d = (v + up for v in p)
        if not gable:
            roof.add([a, b, c, d], [0, 1, 2, 0, 2, 3], (0, 1, 0), col=np.array([*(tint * 0.8), 0.0], np.float32),
                     uv=[(v[0], v[2]) for v in (a, b, c, d)])
            return
        lift = np.array((0, rise, 0), np.float32)
        r0, r1 = (a + d) / 2 + lift, (b + c) / 2 + lift
        ln = float(np.linalg.norm(b - a))
        for q in ((a, b, r1, r0), (c, d, r0, r1)):
            n = np.cross(q[1] - q[0], q[2] - q[0])
            slope = float(np.linalg.norm(q[3] - q[0]))
            roof.add(q, [0, 1, 2, 0, 2, 3], tuple(n / np.linalg.norm(n)), col=rc, uv=[(0, slope), (ln, slope), (ln, 0), (0, 0)])
        for q in ((b, c, r1), (d, a, r0)):
            n = np.cross(q[1] - q[0], q[2] - q[0])
            w = float(np.linalg.norm(q[1] - q[0]))
            walls.add(q, [0, 1, 2], tuple(n / np.linalg.norm(n)), col=col, uv=[(0, eave), (w, eave), (w / 2, eave + rise)],
                      uv2=[(code, round(w, 3))] * 3)


def crown(soup, x, h, y, r, tall, color, rng):
    """Baum der Ferne: ein eckiger Doppelkegel ohne Stamm (20 Dreiecke)."""
    n, t = 5, rng.uniform(0, 1.2)
    lo = [(x + math.cos(t + k * math.tau / n) * r, h + tall * 0.3, -y + math.sin(t + k * math.tau / n) * r) for k in range(n)]
    hi = [(x + math.cos(t + 0.6 + k * math.tau / n) * r * 0.72, h + tall * 0.76, -y + math.sin(t + 0.6 + k * math.tau / n) * r * 0.72)
          for k in range(n)]
    top, foot = (x, h + tall, -y), (x, h, -y)
    tris = []
    for k in range(n):
        m = (k + 1) % n
        tris += [[foot, lo[k], lo[m]], [lo[k], hi[k], lo[m]], [hi[k], hi[m], lo[m]], [hi[k], top, hi[m]]]
    soup.tri_list(KIT, tris, color * np.array([*[rng.uniform(0.85, 1.12)] * 3, 1.0], np.float32))


def _exits(data, area):
    """Straßen, die den Kartenrand erreichen: (Punkt, Richtung nach draußen, Breite)."""
    x0, y0, x1, y1 = area
    out = []
    for r in data["roads"]:
        ln = r["line"]
        for (x, y), (px, py) in ((ln[:2], ln[2:4]), (ln[-2:], ln[-4:-2])):
            if min(abs(x - x0), abs(x - x1), abs(y - y0), abs(y - y1)) > 1.5 or r["class"] in ("steps", "footway"):
                continue
            d = math.hypot(x - px, y - py) or 1.0
            out.append(((x, y), ((x - px) / d, (y - py) / d), 9.0 if r["class"] == "rail" else r["width"], r["class"]))
    return out


def side_of(x, y, area):
    x0, y0, x1, y1 = area
    gaps = {"west": x0 - x, "ost": x - x1, "sued": y0 - y, "nord": y - y1}
    return max(gaps, key=gaps.get)


def backdrop(data, area, building_polys, river, houses):
    rng = random.Random(SEED)
    x0, y0, x1, y1 = area
    inner = box(x0 - 2.0, y0 - 2.0, x1 + 2.0, y1 + 2.0)
    exits = _exits(data, area)
    lanes = unary_union([LineString([p, (p[0] + d[0] * REACH, p[1] + d[1] * REACH)]).buffer(w / 2 + 3.0, cap_style="flat")
                         for p, d, w, _ in exits])
    keep = unary_union([inner, river.buffer(14.0)] + [b for b in building_polys if not inner.contains(b)])
    prepare(keep)
    prepare(lanes)
    placed = []
    trees = Soup()

    def put(cx, cy, ux, uy, width, floors, over_lanes=False):
        """Haus mit der Straßenseite bei (cx, cy); (ux, uy) läuft an der Straße entlang, das Haus liegt links davon."""
        vx, vy = -uy, ux
        ring = [(cx - ux * width / 2, cy - uy * width / 2), (cx + ux * width / 2, cy + uy * width / 2)]
        ring += [(ring[1][0] + vx * DEEP, ring[1][1] + vy * DEEP), (ring[0][0] + vx * DEEP, ring[0][1] + vy * DEEP)]
        poly = Polygon(ring).buffer(-0.2)
        if poly.intersects(keep) or (not over_lanes and poly.intersects(lanes)):
            return False
        if any(poly.intersects(q) for q in placed if abs(q.bounds[0] - poly.bounds[0]) < 40 and abs(q.bounds[1] - poly.bounds[1]) < 40):
            return False
        placed.append(poly)
        houses.add(side_of(cx, cy, area), ring, floors, rng, gable=rng.random() < 0.72)
        return True

    # Zeilen links und rechts der Straßen, die hinausführen: der Blick durch die Lücke im Bauzaun geht in eine Straße
    for (x, y), (dx, dy), width, kind in exits:
        if kind == "rail":
            continue
        for s in (1, -1):
            d = START + rng.uniform(0.0, 3.0)
            while d < REACH - 8.0:
                w = rng.uniform(11.0, 17.0)
                off = width / 2 + 3.4
                m = d + w / 2
                # die Straßenseite zeigt zur Straße: für die rechte Seite läuft das Haus rückwärts
                put(x + dx * m - dy * off * s, y + dy * m + dx * off * s, dx * s, dy * s, w, rng.choice([4, 4, 5, 5, 6]))
                d += w + 0.1
    # Zeilen am Rand entlang, Front zur Karte; die letzte schließt auch die Straßen ab
    edges = [((x0, y0), (1, 0), x1 - x0), ((x1, y0), (0, 1), y1 - y0), ((x1, y1), (-1, 0), x1 - x0), ((x0, y1), (0, -1), y1 - y0)]
    for depth in (*ROWS, REACH):
        for (ex, ey), (ux, uy), length in edges:
            nx, ny = uy, -ux                                    # nach draußen
            s = -depth
            while s < length + depth:
                w = rng.uniform(12.0, 19.0)
                m = s + w / 2
                # Die Front zeigt zur Karte: entlang laufen wir rückwärts, dann liegt das Haus außen
                put(ex + ux * m + nx * depth, ey + uy * m + ny * depth, -ux, -uy, w, rng.choice([4, 5, 5, 6]) + (1 if depth == REACH else 0),
                    over_lanes=depth == REACH)
                s += w + 0.1
    tree = STRtree(placed)
    count = 0
    for _ in range(2600):
        depth = rng.uniform(4.0, 150.0)
        (ex, ey), (ux, uy), length = rng.choice(edges)
        m = rng.uniform(-depth, length + depth)
        x, y = ex + ux * m + uy * depth, ey + uy * m - ux * depth
        p = Point(x, y)
        if count >= 240 or p.intersects(keep) or p.intersects(lanes) or len(tree.query(p.buffer(4.0), predicate="intersects")):
            continue
        trees.tube(KIT, (x, 0.0, -y), (x, 3.4, -y), 0.22, 4, lin((72, 58, 46)))
        crown(trees, x, 2.2, y, rng.uniform(2.6, 4.0), rng.uniform(6.5, 10.0), rng.choice(LEAF), rng)
        count += 1
    print(f"  Kulisse: {len(placed)} Häuser, {count} Bäume")
    return [Node("kulisse_gruen", trees.primitives())]


def far_bank(shore, houses, area):
    """Das andere Ufer: Wiesenstreifen, Baumreihe, dahinter Häuser. `shore`: Uferlinie drüben von Norden nach Süden."""
    rng = random.Random(SEED + 1)
    s = Soup()
    line = LineString(shore)
    grass = lin((74, 98, 52))
    d = 0.0
    pts = [line.interpolate(v) for v in np.arange(0.0, line.length, 40.0)] + [line.interpolate(line.length)]
    for a, b in zip(pts, pts[1:]):
        ln = math.hypot(b.x - a.x, b.y - a.y)
        nx, ny = -(b.y - a.y) / ln, (b.x - a.x) / ln            # nach Osten, weg vom Wasser
        s.quad(KIT, (a.x, 0.16, -a.y), (b.x, 0.16, -b.y), (b.x + nx * 46, 0.9, -b.y - ny * 46), (a.x + nx * 46, 0.9, -a.y - ny * 46), color=grass)
    while d < line.length:
        a, b = line.interpolate(d), line.interpolate(min(d + 1.0, line.length))
        ln = math.hypot(b.x - a.x, b.y - a.y) or 1.0
        nx, ny = -(b.y - a.y) / ln, (b.x - a.x) / ln
        off = rng.uniform(5.0, 34.0)
        crown(s, a.x + nx * off, 0.1, a.y + ny * off, rng.uniform(3.4, 5.6), rng.uniform(9.0, 15.0), rng.choice(LEAF), rng)
        d += rng.uniform(4.0, 11.0)
    d = 0.0
    while d < line.length - 30.0:
        w = rng.uniform(16.0, 34.0)
        a, b = line.interpolate(d), line.interpolate(d + w)
        ln = math.hypot(b.x - a.x, b.y - a.y)
        ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
        nx, ny = -uy, ux
        off = rng.uniform(50.0, 62.0)
        p, q = (a.x + nx * off, a.y + ny * off), (b.x + nx * off, b.y + ny * off)
        ring = [p, q, (q[0] + nx * 12, q[1] + ny * 12), (p[0] + nx * 12, p[1] + ny * 12)]
        houses.add("ufer", ring, rng.choice([4, 5, 5, 6, 7, 11 if rng.random() < 0.3 else 6]), rng, gable=rng.random() < 0.5)
        d += w + rng.choice([0.2, 0.2, 8.0, 14.0])
    return [Node("ufer_gruen", s.primitives())]


def _beam(s, a, b, thick, color):
    """Träger zwischen zwei Punkten (Godot-Koordinaten) mit rechteckigem Querschnitt."""
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    ln = math.hypot(b[0] - a[0], b[2] - a[2])
    yaw, pitch = math.atan2(-(b[2] - a[2]), b[0] - a[0]), math.atan2(b[1] - a[1], ln)
    s.box(KIT, tuple((a + b) / 2), (float(np.linalg.norm(b - a)), thick, thick), yaw=yaw, pitch=pitch, color=color)


def cable_bridge(west, east):
    """Schrägseilbrücke im Norden: ein A-förmiger Pylon näher am rechten Ufer, grün wie das Original, Seile zu beiden Seiten."""
    s = Soup()
    green, lane = lin((72, 112, 92)), lin((86, 90, 92))
    (x0, y0), (x1, y1) = west, east
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    yaw = math.atan2(uy, ux)

    def p(t, h, v=0.0):
        return (x0 + ux * t - uy * v, h, -(y0 + uy * t + ux * v))
    deck = 11.0
    s.box(KIT, p(ln / 2, deck), (ln + 260.0, 2.6, 24.0), yaw=yaw, color=green)
    s.box(KIT, p(ln / 2, deck + 1.5), (ln + 260.0, 0.4, 20.0), yaw=yaw, color=lane)
    at = ln * 0.66
    for v in (-13.0, 13.0):
        _beam(s, p(at, -3.0, v), p(at, 70.0, v * 0.08), 4.2, green)
    s.box(KIT, p(at, 72.0), (4.4, 8.0, 5.0), yaw=yaw, color=green)
    for reach, h in ((150.0, 69.0), (100.0, 61.0), (52.0, 52.0)):
        for d in (-1, 1):
            for v in (-9.0, 9.0):
                _beam(s, p(at, h, v * (1.0 - h / 76.0)), p(at + d * reach, deck + 1.0, v), 0.7, green)
    for t in (ln * 0.05, ln * 0.3, ln * 0.97):
        s.box(KIT, p(t, 3.0), (5.0, 16.0, 18.0), yaw=yaw, color=PALE)
    return Node("bruecke_nord", s.primitives())


def arch_bridge(west, east):
    """Eisenbahnbrücke im Süden: drei Fachwerkbögen aus Stahl auf Steinpfeilern."""
    s = Soup()
    steel = lin((96, 104, 104))
    (x0, y0), (x1, y1) = west, east
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    yaw = math.atan2(uy, ux)

    def p(t, h, v=0.0):
        return (x0 + ux * t - uy * v, h, -(y0 + uy * t + ux * v))
    deck = 9.5
    s.box(KIT, p(ln / 2, deck), (ln + 260.0, 1.8, 11.0), yaw=yaw, color=steel)
    edges = [0.0, ln * 0.3, ln * 0.7, ln]
    for a, b in zip(edges, edges[1:]):
        rise, n = (b - a) * 0.17, 10
        for v in (-5.0, 5.0):
            top = [(a + (b - a) * k / n, deck + 1.0 + rise * math.sin(math.pi * k / n)) for k in range(n + 1)]
            for (t0, h0), (t1, h1) in zip(top, top[1:]):
                _beam(s, p(t0, h0, v), p(t1, h1, v), 1.3, steel)
            for t, h in top[1:-1]:
                _beam(s, p(t, deck, v), p(t, h, v), 0.5, steel)
    stone = lin((128, 116, 100))
    for t in edges:
        s.box(KIT, p(t, 2.0), (7.0, 14.0, 13.0), yaw=yaw, color=stone)
        for v in (-6.0, 6.0):
            s.box(KIT, p(t, 13.0, v), (5.0, 9.0, 4.0), yaw=yaw, color=stone)
            s.box(KIT, p(t, 18.0, v), (5.6, 1.2, 4.6), yaw=yaw, color=lin((72, 66, 62)))
    return Node("bruecke_sued", s.primitives())


def barge(x, y, angle):
    """Frachtschiff auf dem Strom: niedriger Rumpf, Ladung, Steuerhaus hinten."""
    s = Soup()
    c, n = math.cos(angle), math.sin(angle)

    def at(u, h, v):
        return (x + c * u - n * v, h, -(y + n * u + c * v))
    hull, red, white = lin((36, 44, 52)), lin((120, 40, 34)), lin((222, 222, 216))
    outline = [(-42, -5), (34, -5), (42, -1.5), (42, 1.5), (34, 5), (-42, 5)]
    for h0, h1, col, grow in ((-3.0, -1.9, red, 1.0), (-1.9, -0.4, hull, 1.0)):
        s.prism(KIT, [(at(u * grow, 0, v)[0], at(u * grow, 0, v)[2]) for u, v in outline], h0, h1, color=col)
    for k in range(5):
        s.box(KIT, at(-20 + k * 11.5, 0.1, 0), (10.6, 1.4, 8.0), yaw=angle, color=[lin((150, 84, 48)), lin((62, 88, 110)), lin((120, 112, 96))][k % 3])
    s.box(KIT, at(-35, 0.9, 0), (9.0, 2.6, 8.4), yaw=angle, color=white)
    s.box(KIT, at(-34, 3.2, 0), (4.6, 2.2, 5.0), yaw=angle, color=white)
    s.box(KIT, at(-34, 3.4, 0), (4.7, 1.0, 5.1), yaw=angle, color=DARK)
    s.box(KIT, at(-39, 4.0, 0), (0.2, 4.0, 0.2), yaw=angle, color=STEEL)
    return Node("frachter", s.primitives())
