"""Kleinkram auf dem Gehweg: Fahrräder, Blumenkübel, Tische vor Gastronomie, Stromkästen, Mülleimer an Laternen,
Wartehäuschen an den Gleisen.

Wird von build_world.py aufgerufen (`place_clutter`) und hängt die Möbel an `placement["props"]`. Die Regeln folgen
dem Browser-Spiel (src/game3d/world/street.ts, props.ts): nichts auf der Fahrbahn, nichts im Gleis, Abstand zu den
Häusern, Gänge frei lassen. Die Läden kennt das Godot-Projekt nicht; eine Hausfront gilt als Laden, wenn ihr
Erdgeschoss an einer Straße liegt und eine feste Auswürfelung (Schlüssel = Index des Hauses) so entscheidet.

Türen sind in den Daten nicht markiert. Deshalb steht nichts dicht an einer Gebäudeecke (1,5 m).
"""
from __future__ import annotations

import math
import random

from shapely.geometry import LineString, Point
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree

STREET_CLASSES = ("primary", "secondary", "tertiary", "residential", "living_street", "service")
GASTRO_SHARE = 0.5     # Anteil der Läden mit Außenbestuhlung
SHOP_SHARE = 0.3        # Anteil der Hausfronten, die als Laden gelten
CABINET_SHARE = 0.25    # Stromkästen an nicht-Laden-Fronten
BIKE_SHARE = 0.5        # Fahrrad vor einem Laden
PLANTER_SHARE = 0.5     # Pflanzkübel vor einem Laden
LITTER_NEAR_LAMP = 0.4  # Mülleimer neben einer Laterne
SHELTER_SPACING = 150.0 # Abstand der möglichen Wartehäuschen entlang der Gleise (Meter)
SHELTER_MAX = 0         # Wartehäuschen stehen nur an den Bahnsteigen (stops.py), nie frei im Gleisbereich
BENCH_SHARE = 0.18      # Anteil der langen Hausfronten mit einer Bank an der Wand
BENCH_DEPTH = 0.6
BENCH_OFFSET = 0.7       # Mitte der Bank von der Wand (die begehbare Fläche beginnt 0,35 m vor der Wand)
PLAZA = (-16.2, 0.6)    # Mitte des Platzes (Daten-Koordinaten)
PLAZA_GASTRO_RADIUS = 120.0  # Außenbestuhlung nur am Platz und in seiner Nähe

# Halbe Breite (Kreis) je Art für die Abstandsprüfung, in Metern.
RADIUS = {"bike": 0.55, "planter": 0.45, "planter2": 0.45, "planterbox": 0.5, "table": 0.45, "chair": 0.25,
          "parasol": 0.25, "cabinet": 0.45, "litter": 0.3, "shelter": 1.1, "bench": 0.9}


class Clutter:
    def __init__(self, walkable, building_polys, roads, rails, existing):
        self.walk = walkable.buffer(-0.25)
        self.buildings = building_polys
        self.btree = STRtree(building_polys)
        self.street = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in roads
                       if r["class"] in STREET_CLASSES]
        self.street_tree = STRtree([l for _, l in self.street])
        self.rail_lines = rails
        self.rail_union = unary_union(rails) if rails else None
        self.items: list[dict] = []
        self.occupied: list[tuple[float, float, float]] = []
        for p in existing:
            self.occupied.append((p["x"], p["y"], 0.3))

    # --- Prüfung ---------------------------------------------------------------------------------------------------

    def free(self, x: float, y: float, r: float) -> bool:
        p = Point(x, y)
        if not self.walk.contains(p):
            return False
        for k in self.btree.query(p.buffer(r + 1.2)):
            if self.buildings[k].distance(p) < r + 0.25:
                return False
        for k in self.street_tree.query(p.buffer(r + 1.5)):
            if self.street[k][1].distance(p) < r + 0.3:
                return False
        if self.rail_union is not None and self.rail_union.distance(p) < r + 2.0:
            return False
        for ox, oy, orad in self.occupied:
            if math.hypot(ox - x, oy - y) < r + orad + 0.2:
                return False
        return True

    def put(self, model: str, x: float, y: float, yaw: float, r: float | None = None) -> bool:
        r = RADIUS.get(model, 0.4) if r is None else r
        if not self.free(x, y, r):
            return False
        self.items.append({"model": model, "x": round(x, 2), "y": round(y, 2), "yaw": round(yaw, 3)})
        self.occupied.append((x, y, r))
        return True

    # --- Hausfronten -----------------------------------------------------------------------------------------------

    def fronts(self, rng: random.Random, max_gap: float = 3.0):
        """Je Haus an einer Straße: (Mitte der Front, Tangente, Richtung zur Straße, Länge)."""
        out = []
        for k, poly in enumerate(self.buildings):
            if poly.area < 25:
                continue
            best = None
            for j in self.street_tree.query(poly.buffer(6.0)):
                road, line = self.street[j]
                d = poly.distance(line)
                gap = d - road["width"] / 2.0
                if 0.6 <= gap <= max_gap and (best is None or d < best[0]):
                    best = (d, road, line)
            if best is None:
                continue
            _, road, line = best
            ring = list(poly.exterior.coords)
            seg = None
            for a, b in zip(ring[:-1], ring[1:]):
                length = math.hypot(b[0] - a[0], b[1] - a[1])
                if length < 3.0:
                    continue
                mid = Point((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                dist = mid.distance(line)
                if seg is None or dist < seg[0]:
                    seg = (dist, a, b, mid)
            if seg is None:
                continue
            _, a, b, mid = seg
            q = nearest_points(mid, line)[1]
            nx, ny = q.x - mid.x, q.y - mid.y
            nl = math.hypot(nx, ny)
            if nl < 0.01:
                continue
            tx, ty = (b[0] - a[0]), (b[1] - a[1])
            tl = math.hypot(tx, ty)
            out.append({"house": k, "mid_gap": mid.distance(line) - road["width"] / 2.0, "mid": (mid.x, mid.y), "t": (tx / tl, ty / tl), "n": (nx / nl, ny / nl),
                        "length": tl, "a": a, "b": b, "road": road, "rng": rng.random()})
        return out


def place_clutter(placement: dict, roads: list, rails: list, walkable, building_polys: list, zones=None) -> dict:
    """Stellt das Kleinkram auf, hängt es an placement["props"] und gibt Zählungen zurück."""
    rng = random.Random(31)
    existing = list(placement["props"])
    c = Clutter(walkable, building_polys, roads, rails, existing)
    counts: dict[str, int] = {}

    def count(model):
        counts[model] = counts.get(model, 0) + 1

    def yaw_of(dx, dy):
        return math.atan2(dy, dx)

    # 1. Hausfronten: Läden mit Fahrrad, Pflanzkübel, Außenbestuhlung und Stromkasten an den übrigen.
    for f in c.fronts(rng):
        mx, my = f["mid"]
        tx, ty = f["t"]
        nx, ny = f["n"]
        shop = f["rng"] < SHOP_SHARE
        if not shop:
            if rng.random() < CABINET_SHARE:
                s = rng.uniform(0.2, 0.8) * f["length"] - f["length"] / 2
                x, y = mx + tx * s + nx * 0.75, my + ty * s + ny * 0.75
                if c.put("cabinet", x, y, yaw_of(tx, ty)):
                    count("cabinet")
            continue
        s_bike = rng.uniform(-0.25, 0.25) * f["length"]
        if rng.random() < BIKE_SHARE:
            x, y = mx + tx * s_bike + nx * 0.85, my + ty * s_bike + ny * 0.85
            if c.put("veh_bike", x, y, yaw_of(tx, ty), r=0.55):
                count("veh_bike")
        if rng.random() < PLANTER_SHARE:
            s_pl = -s_bike if rng.random() < 0.5 else rng.uniform(-0.4, 0.4) * f["length"]
            model = "planter" if rng.random() < 0.5 else "planter2"
            x, y = mx + tx * s_pl + nx * 0.75, my + ty * s_pl + ny * 0.75
            if c.put(model, x, y, yaw_of(nx, ny)):
                count(model)
        near_plaza = math.hypot(mx - PLAZA[0], my - PLAZA[1]) < PLAZA_GASTRO_RADIUS
        if near_plaza and rng.random() < GASTRO_SHARE and f["length"] > 4.0:
            # Tisch mit zwei Stühlen je Abstand von 2,4 Metern, die Schirme bei der Hälfte der Tische.
            umbrella = rng.random() < 0.5
            s = -f["length"] / 2 + 1.2
            while s < f["length"] / 2 - 0.8:
                x, y = mx + tx * s + nx * 1.4, my + ty * s + ny * 1.4
                if c.put("table", x, y, yaw_of(nx, ny), r=0.3):
                    # Zwei Stühle seitlich am Tisch, die Schirme nur über einem Teil der Tische.
                    placed = [c.put("chair", x - tx * 0.72, y - ty * 0.72, yaw_of(tx, ty), r=0.22),
                              c.put("chair", x + tx * 0.72, y + ty * 0.72, yaw_of(-tx, -ty), r=0.22)]
                    count("table")
                    for ok in placed:
                        if ok:
                            count("chair")
                    if umbrella and rng.random() < 0.5:
                        # Schirm über dem Tisch (ohne eigene Prüfung, er steht auf dem Tisch).
                        c.items.append({"model": "parasol", "x": round(x, 2), "y": round(y, 2),
                                        "yaw": round(rng.uniform(0, 6.28), 3)})
                        count("parasol")
                s += 2.4

    # 1b. Bänke stehen an der Wand und schauen zur Straße (parallel zur Wand), nur wo der Gehweg danach noch 1,5 m frei
    # lässt, nie vor einer Tür (zones.py). Die Zufallsfolge ist eigen, damit sie die übrigen Dinge nicht verschiebt.
    brng = random.Random(77)
    for f in c.fronts(brng, 6.0):
        if f["length"] < 7.0 or brng.random() > BENCH_SHARE:
            continue
        mx, my = f["mid"]
        tx, ty = f["t"]
        nx, ny = f["n"]
        gap = f["mid_gap"]
        if gap < BENCH_OFFSET + BENCH_DEPTH / 2 + 1.5 + 0.1:
            continue
        for _ in range(6):
            s = brng.uniform(-0.5, 0.5) * (f["length"] - 3.0)
            x, y = mx + tx * s + nx * BENCH_OFFSET, my + ty * s + ny * BENCH_OFFSET
            if zones is not None and zones.blocked(x, y, 1.1):
                continue
            # Die Bank sitzt dicht an der Wand (Rückenlehne), deshalb eigene Prüfung statt Clutter.free.
            if c.walk.contains(Point(x, y)) and not any(math.hypot(ox - x, oy - y) < orad + 1.0 for ox, oy, orad in c.occupied):
                c.items.append({"model": "bench", "x": round(x, 2), "y": round(y, 2), "yaw": round(yaw_of(nx, ny), 3)})
                c.occupied.append((x, y, 0.9))
                count("bench")
                break

    # 2. Mülleimer neben Laternen.
    for p in existing:
        if p["model"] != "lantern" or rng.random() > LITTER_NEAR_LAMP:
            continue
        for _ in range(6):
            ang = rng.uniform(0, 2 * math.pi)
            x, y = p["x"] + 0.8 * math.cos(ang), p["y"] + 0.8 * math.sin(ang)
            if c.put("litter", x, y, 0.0):
                count("litter")
                break

    # 3. Wartehäuschen an den Gleisen, mindestens 2 m vom Gleis (Mittelpunkt 3,1 m, Haus 1,1 m tief).
    shelters = 0
    for line in rails:
        if line.length < 60 or shelters >= SHELTER_MAX:
            continue
        s = SHELTER_SPACING / 2
        while s < line.length - 20 and shelters < SHELTER_MAX:
            p = line.interpolate(s)
            q = line.interpolate(s + 1.0)
            tx, ty = q.x - p.x, q.y - p.y
            tl = math.hypot(tx, ty) or 1.0
            tx, ty = tx / tl, ty / tl
            for side in (1, -1):
                x, y = p.x - ty * side * 3.1, p.y + tx * side * 3.1
                if c.put("shelter", x, y, yaw_of(tx, ty)):
                    count("shelter")
                    shelters += 1
                    break
            s += SHELTER_SPACING

    placement["props"] = existing + c.items
    return counts
