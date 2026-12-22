"""Rheinufer (Auftrag 56, zweite Runde): Promenade am Wasser mit Baumreihe, Bänken, Laternen und Wiesenstreifen, an der Kaimauer Poller,
Leitern, Treppen zum Wasser und ein angelegtes Ausflugsschiff. Bänke, Laternen und Bäume gehen als gewöhnliche Dinge in placement.json (MultiMesh
je Zelle, Laden nach Bedarf); Mauer-Zubehör und Schiff schreibt `build` nach assets/world/shore.glb (je 64 m ein Knoten).
"""
from __future__ import annotations

import math
import random

from shapely import prepare
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from glb import Node
from meshkit import Soup
from square import CURB, DARK, GLASS, KIT, PALE, STEEL, Frame, lin

WATER = -2.4
CELL = 64.0
SHIP_AT = 118.0          # Meter am Ufer entlang (von Süden): Mitte des angelegten Schiffs
SHIP_LEN = 46.0
STAIRS_AT = (52.0, 176.0, 300.0, 424.0)
STAIR_LEN = 7.0
LAMP_STEP, BENCH_STEP, TREE_STEP = 26.0, 13.0, 13.0


def shore_line(data, area):
    """Uferlinie in der Karte von Süden nach Norden, links davon liegt das Land (Daten-Koordinaten)."""
    x0, y0, x1, y1 = area
    ring = data["water"][0]["ring"]
    pts = list(zip(ring[0::2], ring[1::2]))

    def rim(p):
        return min(abs(p[0] - x0), abs(p[0] - x1), abs(p[1] - y0), abs(p[1] - y1)) < 0.2
    best = []
    for k in range(len(pts)):
        run = [pts[k]]
        while len(run) < len(pts) and not (rim(run[-1]) and rim(pts[(k + len(run)) % len(pts)])):
            run.append(pts[(k + len(run)) % len(pts)])
        if len(run) > len(best):
            best = run
    return LineString(best if best[0][1] < best[-1][1] else best[::-1])


def frame_at(line, s, off=0.0):
    """Punkt am Ufer, `off` Meter landeinwärts; das Kreuz läuft am Ufer entlang, `side` zeigt ins Land."""
    a, b = line.interpolate(max(s - 0.5, 0.0)), line.interpolate(min(s + 0.5, line.length))
    f = Frame((a.x + b.x) / 2, (a.y + b.y) / 2, math.atan2(b.y - a.y, b.x - a.x))
    x, y = f.at(0.0, off)
    return Frame(x, y, f.a)


def lawns(data, area, to_poly):
    """Wiesenstreifen zwischen Promenade und Häusern, wo Platz ist."""
    line = shore_line(data, area)
    houses = unary_union([to_poly(b).buffer(6.0) for b in data["buildings"] if to_poly(b).distance(line) < 60.0])
    ways = unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2 + 1.0)
                        for r in data["roads"]])
    band = line.buffer(30.0, single_sided=True, cap_style="flat").difference(line.buffer(9.5)).difference(houses).difference(ways)
    out = []
    for p in getattr(band.buffer(-2.0).buffer(2.0), "geoms", [band]):
        p = p.simplify(0.5)
        if p.area > 160.0:
            out.append({"name": "", "kind": "park", "ring": [round(v, 2) for xy in list(p.exterior.coords)[:-1] for v in xy]})
    return out


def place(placement, data, area, walkable, buildings, lamp_points):
    """Laternen, Bänke, Mülleimer und eine Baumreihe an der Promenade."""
    rng = random.Random(5607)
    line = shore_line(data, area)
    ok = walkable.buffer(-0.4)
    prepare(ok)
    houses = unary_union([b for b in buildings if b.distance(line) < 40.0])
    items = [Point(p["x"], p["y"]) for p in placement["props"] if line.distance(Point(p["x"], p["y"])) < 25.0]
    n = {"Laternen": 0, "Bänke": 0, "Bäume": 0}

    def put(model, f, yaw, gap):
        p = Point(f.x, f.y)
        if not ok.contains(p) or any(p.distance(q) < gap for q in items):
            return False
        placement["props"].append({"model": model, "x": round(f.x, 2), "y": round(f.y, 2), "yaw": round(yaw, 3)})
        items.append(p)
        return True

    s = 8.0
    while s < line.length - 6.0:
        f = frame_at(line, s, 1.6)
        if put("lantern", f, f.a + math.pi / 2, 3.0):
            lamp_points.append((round(f.x, 2), round(f.y, 2)))
            n["Laternen"] += 1
        s += LAMP_STEP
    k, s = 0, 14.5
    while s < line.length - 6.0:
        f = frame_at(line, s, 4.4)
        if k % 5 == 4:
            put("litter", f, 0.0, 1.2)
        elif put("bench", f, f.a - math.pi / 2, 2.2):
            n["Bänke"] += 1
        k, s = k + 1, s + BENCH_STEP
    s = 21.0
    while s < line.length - 6.0:
        f = frame_at(line, s, 6.4)
        p = Point(f.x, f.y)
        if ok.contains(p) and houses.distance(p) > 3.4 and not any(p.distance(q) < 2.0 for q in items) \
                and not any(math.hypot(t["x"] - f.x, t["y"] - f.y) < 6.0 for t in placement["trees"]):
            placement["trees"].append({"x": round(f.x, 2), "y": round(f.y, 2), "variant": rng.choice([2, 5, 0]),
                                       "height": round(rng.uniform(8.0, 10.5), 2), "yaw": round(rng.uniform(0, 6.283), 2)})
            items.append(p)
            n["Bäume"] += 1
        s += TREE_STEP
    print("  Rheinufer: " + ", ".join(f"{a} {b}" for a, b in n.items()))


def build(data, area):
    line = shore_line(data, area)
    cells = {}

    def soup(f):
        return cells.setdefault((int(f.x // CELL), int(-f.y // CELL)), Soup())
    iron, stone, dark = lin((40, 44, 48)), lin((150, 142, 130)), lin((104, 98, 90))
    busy = [(s - 1.5, s + STAIR_LEN + 1.5) for s in STAIRS_AT]
    # Poller auf der Mauerkante vor dem Geländer, Reifen und Leitern an der Wand
    s, k = 6.0, 0
    while s < line.length - 4.0:
        f = frame_at(line, s)
        if not any(a < s < b for a, b in busy):
            m = soup(f)
            f.box(m, KIT, 0, CURB, 0.12, (0.5, 0.06, 0.4), iron)
            x, y, z = f.p3(0, CURB, 0.12)
            m.tube(KIT, (x, y, z), (x, y + 0.42, z), 0.13, 7, iron)
            m.tube(KIT, (x, y + 0.42, z), (x, y + 0.54, z), 0.2, 7, iron)
            if k % 3 == 1:
                for v in (-0.22, 0.22):
                    f.box(m, KIT, v, WATER - 0.6, -0.1, (0.05, -WATER + 0.7, 0.05), STEEL)
                for h in range(8):
                    f.box(m, KIT, 0, WATER - 0.4 + h * 0.36, -0.1, (0.44, 0.04, 0.05), STEEL)
            else:
                f.box(m, KIT, 0, WATER + 0.5, -0.12, (0.75, 0.75, 0.22), lin((24, 24, 26)))
        s, k = s + 11.0, k + 1
    # Treppen zum Wasser: laufen an der Mauer entlang hinab zu einem Absatz knapp über dem Wasser; oben ein Tor im Geländer
    for s in STAIRS_AT:
        if s + STAIR_LEN > line.length:
            continue
        f = frame_at(line, s + STAIR_LEN / 2)
        m, steps = soup(f), 13
        drop, run = CURB - WATER - 0.25, STAIR_LEN - 2.4
        for i in range(steps):
            top = CURB - (i + 1) * drop / (steps + 1)
            f.box(m, KIT, -STAIR_LEN / 2 + 1.2 + (i + 0.5) * run / steps, WATER - 0.8, -0.95, (run / steps, top - WATER + 0.8, 1.7), stone if i % 2 else dark)
        f.box(m, KIT, -STAIR_LEN / 2 + 0.6, WATER - 0.8, -0.95, (1.2, CURB - WATER + 0.8, 1.7), stone)
        f.box(m, KIT, STAIR_LEN / 2 - 0.6, WATER - 0.8, -0.95, (1.2, 1.05, 1.7), stone)
        for u in (-STAIR_LEN / 2 + 0.1, -STAIR_LEN / 2 + 1.1):
            f.box(m, KIT, u, CURB, 0.35, (0.14, 1.35, 0.14), iron)
        for h in (0.25, 0.55, 0.85, 1.15):
            f.box(m, KIT, -STAIR_LEN / 2 + 0.6, CURB + h, 0.35, (1.0, 0.05, 0.05), lin((176, 60, 44)))
    nodes = [Node(f"kai_{i}_{j}", m.primitives()) for (i, j), m in sorted(cells.items())]
    nodes.append(_ship(frame_at(line, SHIP_AT, -6.2)))
    return nodes


def _ship(f):
    """Ausflugsschiff: weißer Rumpf mit blauem Streifen, zwei Decks mit Fensterband, Sonnendeck mit Geländer, Gangway zur Mauer."""
    s = Soup()
    white, blue, deck = lin((226, 226, 220)), lin((34, 62, 112)), lin((136, 104, 74))
    hl = SHIP_LEN / 2
    outline = [(-hl, -3.6), (-hl + 1.2, -4.2), (hl - 9, -4.2), (hl - 3, -2.4), (hl, 0.0), (hl - 3, 2.4), (hl - 9, 4.2), (-hl + 1.2, 4.2), (-hl, 3.6)]

    def ring(grow_u, grow_v):
        return [(f.p3(u * grow_u, 0, v * grow_v)[0], f.p3(u * grow_u, 0, v * grow_v)[2]) for u, v in outline]
    s.prism(KIT, ring(0.96, 0.9), WATER - 0.5, WATER + 0.35, color=blue)
    s.prism(KIT, ring(1.0, 1.0), WATER + 0.35, WATER + 1.7, color=white)
    s.prism(KIT, ring(1.005, 1.01), WATER + 1.45, WATER + 1.7, color=blue)
    base = WATER + 1.7
    for lvl, (u0, u1, half) in enumerate(((-20.5, 13.5, 3.5), (-18.0, 9.0, 3.1))):
        h = base + lvl * 2.5
        mid, ln = (u0 + u1) / 2, u1 - u0
        f.box(s, KIT, mid, h, 0, (ln, 0.8, half * 2), white)
        f.box(s, GLASS, mid, h + 0.8, 0, (ln - 0.1, 1.15, half * 2 - 0.1), None)
        f.box(s, KIT, mid, h + 1.95, 0, (ln + 0.8, 0.5, half * 2 + 0.7), white)
        n = int(ln // 2.4)
        for k in range(n + 1):
            for v in (-half, half):
                f.box(s, KIT, u0 + k * ln / n, h + 0.8, v, (0.22, 1.2, 0.08), white)
    top = base + 5.0
    f.box(s, KIT, -5.0, top - 0.05, 0, (24.0, 0.08, 5.6), deck)
    for v in (-3.0, 3.0):
        for h in (0.5, 0.95):
            f.box(s, KIT, -4.5, top + h, v, (27.0, 0.05, 0.05), STEEL)
        for k in range(10):
            f.box(s, KIT, -18.0 + k * 3.0, top, v, (0.06, 1.0, 0.06), STEEL)
    for k in range(5):
        for v in (-1.5, 1.5):
            f.box(s, KIT, -14.0 + k * 3.6, top + 0.35, v, (1.3, 0.1, 1.0), lin((190, 150, 90)))
            f.box(s, KIT, -14.0 + k * 3.6, top, v, (0.1, 0.35, 0.1), DARK)
    f.box(s, KIT, 11.5, base + 2.5, 0, (3.4, 0.9, 4.4), white)                      # Brücke
    f.box(s, GLASS, 11.5, base + 3.4, 0, (3.3, 1.0, 4.3), None)
    f.box(s, KIT, 11.5, base + 4.4, 0, (3.9, 0.2, 4.9), white)
    f.box(s, KIT, 11.0, base + 4.6, 0, (0.12, 2.6, 0.12), STEEL)
    f.box(s, KIT, -16.0, top + 0.4, 0, (1.6, 1.8, 1.4), blue)                        # Schornstein
    f.box(s, KIT, -hl + 0.5, base, 0, (0.08, 2.2, 0.08), PALE)
    f.box(s, KIT, -hl + 0.1, base + 1.5, 0, (0.9, 0.6, 0.04), lin((190, 40, 36)))
    # Gangway und Leinen (die Wand am Ufer hält den Spieler zurück)
    x, y, z = f.p3(4.0, 0, 5.1)
    s.box(KIT, (x, (base + 0.4 + CURB) / 2, z), (1.3, 0.1, 3.0), yaw=f.a, color=STEEL)
    for u in (3.4, 4.6):
        f.box(s, KIT, u, CURB + 0.55, 5.1, (0.05, 0.05, 3.0), iron_rail())
    for u, w in ((-hl + 1.0, -hl - 6.0), (hl - 5.0, hl + 3.0)):
        s.tube(KIT, f.p3(u, base + 0.2, 3.4), f.p3(w, CURB + 0.4, 6.3), 0.035, 4, lin((190, 180, 150)))
    return Node("schiff", s.primitives())


def iron_rail():
    return lin((60, 64, 68))
