"""Türzonen und freie Gehwegbreite (Regeln der Aufstellung, wie src/game3d/world/doorZones.ts).

Eine Türzone ist ein Rechteck vor einer Tür: halbe Breite DOOR_CLEAR/2 (1,2 m lichte Breite), von 0,2 m hinter der
Fassade bis 2,6 m davor. In der Zone steht nichts (Möbel, Bäume, Laternen) und parkt kein Auto. Der Gehweg bleibt
neben jedem Ding mindestens 1,5 m breit frei (`free_width`).

Wird von build_world.py (Aufstellen und Filtern) und check_placement.py (Prüfen) benutzt.
"""
from __future__ import annotations

import math

from shapely.geometry import Point, Polygon
from shapely.strtree import STRtree

DOOR_APPROACH = 2.6
DOOR_CLEAR = 1.2
BEHIND = 0.2
WALK_MIN = 1.5          # freie Gehwegbreite neben einem Ding (Meter)


class DoorZones:
    def __init__(self, doors: list):
        """doors: [x, y, nx, ny] in Daten-Koordinaten (Mitte der Tür, Richtung aus der Wand heraus)."""
        self.polys = []
        for x, y, nx, ny in doors:
            tx, ty = -ny, nx
            h = DOOR_CLEAR / 2
            a, b = -BEHIND, DOOR_APPROACH
            self.polys.append(Polygon([(x + tx * h + nx * a, y + ty * h + ny * a), (x + tx * h + nx * b, y + ty * h + ny * b),
                                       (x - tx * h + nx * b, y - ty * h + ny * b), (x - tx * h + nx * a, y - ty * h + ny * a)]))
        self.tree = STRtree(self.polys) if self.polys else None

    def hits(self, geom, margin: float = 0.0) -> bool:
        """Schneidet die Fläche (mit Abstand `margin`) eine Türzone?"""
        if self.tree is None:
            return False
        g = geom.buffer(margin) if margin else geom
        return any(self.polys[k].intersects(g) for k in self.tree.query(g))

    def blocked(self, x: float, y: float, r: float = 0.0) -> bool:
        return self.hits(Point(x, y), r)


def free_width(x: float, y: float, r: float, roadside, walls) -> float:
    """Breite des freien Gehwegs neben einem Ding (Kreis r): der größere Streifen zwischen dem Ding und der Fahrbahn
    (bzw. dem Gleis) oder zwischen dem Ding und der nächsten Hauswand."""
    p = Point(x, y)
    to_road = max(0.0, p.distance(roadside) - r)
    to_wall = max(0.0, p.distance(walls) - r)
    return max(to_road, to_wall)


# Dinge, für die die Regeln gelten (alles, was auf dem Gehweg steht); Gullis und Abflüsse liegen auf der Fahrbahn.
EXEMPT = {"manhole", "drain", "bikewreck", "shelter"}


def enforce(placement: dict, zones: DoorZones, roadside, walls, radius_of, car_size) -> dict:
    """Wirft Dinge heraus, die in einer Türzone stehen oder den Gehweg auf weniger als WALK_MIN verengen.

    Gibt Zählungen je Regel zurück. Tische fallen mit ihren Stühlen und Schirmen zusammen heraus.
    """
    dropped = {"Tür": 0, "Gehweg": 0, "Auto": 0, "Baum": 0, "Busch": 0}
    keep = []
    gone_tables = []
    for p in placement["props"]:
        m = p["model"]
        if m in EXEMPT:
            keep.append(p)
            continue
        r = radius_of(m)
        if m in ("chair", "parasol"):
            keep.append(p)           # folgt dem Tisch (unten)
            continue
        if zones.blocked(p["x"], p["y"], r):
            dropped["Tür"] += 1
            if m == "table":
                gone_tables.append((p["x"], p["y"]))
            continue
        if free_width(p["x"], p["y"], r, roadside, walls) < WALK_MIN:
            dropped["Gehweg"] += 1
            dropped[m] = dropped.get(m, 0) + 1
            if m == "table":
                gone_tables.append((p["x"], p["y"]))
            continue
        keep.append(p)
    tables = [(p["x"], p["y"]) for p in keep if p["model"] == "table"]
    out = []
    for p in keep:
        if p["model"] in ("chair", "parasol"):
            if not any(math.hypot(p["x"] - tx, p["y"] - ty) < 1.3 for tx, ty in tables):
                dropped["Tür"] += 1
                continue
            if zones.blocked(p["x"], p["y"], radius_of(p["model"])):
                dropped["Tür"] += 1
                continue
        out.append(p)
    placement["props"] = out
    trees = []
    for t in placement["trees"]:
        if zones.blocked(t["x"], t["y"], 0.5):
            dropped["Baum"] += 1
        else:
            trees.append(t)
    placement["trees"] = trees
    placement["bushes"] = [b for b in placement.get("bushes", []) if not zones.blocked(b[0], b[1], 0.3)]
    cars = []
    for c in placement["cars"]:
        ln, wd = car_size[c["model"]]
        ux, uy = math.cos(c["yaw"]), math.sin(c["yaw"])
        vx, vy = -uy, ux
        poly = Polygon([(c["x"] + ux * ln / 2 + vx * wd / 2, c["y"] + uy * ln / 2 + vy * wd / 2),
                        (c["x"] + ux * ln / 2 - vx * wd / 2, c["y"] + uy * ln / 2 - vy * wd / 2),
                        (c["x"] - ux * ln / 2 - vx * wd / 2, c["y"] - uy * ln / 2 - vy * wd / 2),
                        (c["x"] - ux * ln / 2 + vx * wd / 2, c["y"] - uy * ln / 2 + vy * wd / 2)])
        if zones.hits(poly):
            dropped["Auto"] += 1
        else:
            cars.append(c)
    placement["cars"] = cars
    return dropped
