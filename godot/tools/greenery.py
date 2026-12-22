"""Grün und Gullydeckel für den Godot-Versuch: Grasbüschel und Büsche auf der Wiese, Hecken am Wiesenrand, Gullys
auf der Fahrbahn. Ausgabe in data/placement.json:

  tufts    [x, y, Drehung, Größe, Ton]          Grasbüschel (GDScript baut die Form, scripts/greenery.gd)
  bushes   [x, y, Drehung, sx, sy, sz, Ton]     Büsche, Hecken und Efeu (Halbkugel, Maße in Metern)

Die Gullydeckel stehen als Möbel mit "h": 0.0 in placement["props"] (auf der Fahrbahn, nicht auf dem Bordstein).
"""
from __future__ import annotations

import math
import random

from shapely.geometry import LineString, Point
from shapely import prepare
from shapely.ops import unary_union

from kiez_data import AREA, in_area

TUFT_MAX = 14000
BUSH_COUNT = 34
HEDGE_SEGMENTS = 7
GULLY_SPACING = 45.0


def place_greenery(placement: dict, roads: list, walkable, bounds, green_polys: list, building_polys: list) -> dict:
    rng = random.Random(41)
    trees = placement["trees"]
    lawn = walkable.intersection(unary_union(green_polys).intersection(bounds))
    polys = [lawn] if lawn.geom_type == "Polygon" else list(lawn.geoms)
    counts = {}

    # Grasbüschel: gleichmäßig über die Wiese (innen, 25 cm vom Rand).
    inner = lawn.buffer(-0.25)
    minx, miny, maxx, maxy = lawn.bounds
    target = min(TUFT_MAX, int(inner.area * 1.1))
    tufts = []
    tries = 0
    while len(tufts) < target and tries < target * 30:
        tries += 1
        x, y = rng.uniform(minx, maxx), rng.uniform(miny, maxy)
        if inner.contains(Point(x, y)):
            tufts.append([round(x, 2), round(y, 2), round(rng.uniform(0, 6.28), 2),
                          round(rng.uniform(0.7, 1.3), 2), rng.randrange(3)])
    placement["tufts"] = tufts
    counts["tufts"] = len(tufts)

    # Büsche: einzeln auf der Wiese, mindestens 4 m voneinander und 2 m von den Bäumen.
    bushes = []
    spots = []
    core = lawn.buffer(-1.2)
    tries = 0
    while len(spots) < BUSH_COUNT and tries < 20000:
        tries += 1
        x, y = rng.uniform(minx, maxx), rng.uniform(miny, maxy)
        if not core.contains(Point(x, y)):
            continue
        if any(math.hypot(x - sx, y - sy) < 4.0 for sx, sy in spots):
            continue
        if any(math.hypot(x - t["x"], y - t["y"]) < 2.0 for t in trees):
            continue
        spots.append((x, y))
        size = rng.uniform(0.8, 1.5)
        bushes.append([round(x, 2), round(y, 2), round(rng.uniform(0, 6.28), 2), round(size, 2),
                       round(size * rng.uniform(0.7, 0.95), 2), round(size * rng.uniform(0.9, 1.1), 2),
                       rng.randrange(3)])
    counts["bushes"] = len(spots)

    # Hecken: an einigen Wiesenkanten entlang, innen, eine Reihe aus Büschen je 1,3 m.
    edges = []
    for poly in polys:
        ring = list(poly.exterior.coords)
        for a, b in zip(ring[:-1], ring[1:]):
            length = math.hypot(b[0] - a[0], b[1] - a[1])
            if 6.0 <= length <= 30.0:
                edges.append((a, b, length))
    rng.shuffle(edges)
    hedges = 0
    for a, b, length in edges[:HEDGE_SEGMENTS]:
        ux, uy = (b[0] - a[0]) / length, (b[1] - a[1]) / length
        nx, ny = uy, -ux  # Richtung nach innen hängt von der Ringrichtung ab; wir prüfen es unten
        pos = 1.0
        placed_here = 0
        while pos < length - 1.0:
            cx, cy = a[0] + ux * pos, a[1] + uy * pos
            for sign in (1, -1):
                x, y = cx + nx * 0.6 * sign, cy + ny * 0.6 * sign
                if inner.contains(Point(x, y)) and not any(math.hypot(x - sx, y - sy) < 1.0 for sx, sy in spots) \
                        and not any(math.hypot(x - t["x"], y - t["y"]) < 1.8 for t in trees):
                    spots.append((x, y))
                    bushes.append([round(x, 2), round(y, 2), round(rng.uniform(0, 6.28), 2), 1.0,
                                   round(rng.uniform(0.75, 0.95), 2), 1.0, rng.randrange(3)])
                    placed_here += 1
                    break
            pos += 1.3
        hedges += 1 if placed_here else 0
    counts["hedges"] = hedges

    # Efeu-Flecken an Hauswänden: flache Büsche direkt am Mauerfuß, wo der Gehweg an der Wand liegt.
    ivy = 0
    for poly in rng.sample(building_polys, min(len(building_polys), 260)):
        if poly.area < 25 or rng.random() > 0.35:
            continue
        ring = list(poly.exterior.coords)
        a, b = rng.choice(list(zip(ring[:-1], ring[1:])))
        length = math.hypot(b[0] - a[0], b[1] - a[1])
        if length < 3.0:
            continue
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        nx, ny = (b[1] - a[1]) / length, -(b[0] - a[0]) / length
        if poly.contains(Point(mx + nx * 0.1, my + ny * 0.1)):
            nx, ny = -nx, -ny
        x, y = mx + nx * 0.5, my + ny * 0.5
        if not walkable.contains(Point(x, y)):
            continue
        if any(math.hypot(x - sx, y - sy) < 1.5 for sx, sy in spots):
            continue
        # sx liegt längs der Wand (Richtung der Kante), sz ist die Tiefe.
        bushes.append([round(x, 2), round(y, 2), round(math.atan2(b[1] - a[1], b[0] - a[0]), 2),
                       round(min(length, 3.0) * 0.8, 2), 1.3, 0.25, 2])
        spots.append((x, y))
        ivy += 1
    counts["efeu"] = ivy
    placement["bushes"] = bushes

    # Gullydeckel auf der Fahrbahn, nahe dem Bordstein (flach, ohne Kollision).
    gullies = 0
    for road in roads:
        if road["class"] not in ("residential", "service", "living_street", "tertiary", "secondary", "primary"):
            continue
        if road["width"] < 5.5:
            continue
        line = LineString(list(zip(road["line"][0::2], road["line"][1::2])))
        d = 20.0
        while d < line.length - 10:
            a = line.interpolate(d)
            b = line.interpolate(min(d + 0.5, line.length))
            ln = math.hypot(b.x - a.x, b.y - a.y)
            if ln > 0.01:
                ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
                side = rng.choice([-1, 1])
                off = side * (road["width"] / 2 - 0.7)
                x, y = a.x + uy * off, a.y - ux * off
                if in_area(x, y, 5.0):
                    placement["props"].append({"model": "manhole", "x": round(x, 2), "y": round(y, 2),
                                               "yaw": 0.0, "h": 0.0})
                    gullies += 1
            d += GULLY_SPACING + rng.uniform(-8, 8)
    counts["gullies"] = gullies
    return counts
