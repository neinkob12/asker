"""Bauteile an den Hausfassaden: Balkone, Schornsteine, Fallrohre (aus der Bauteil-Bibliothek des Browser-Spiels).

Ausgabe in data/placement.json unter "facade": je Teil [Name, x, y, z, tx, tz, nx, nz] in Godot-Koordinaten
(x nach Osten, y hoch, z = -y_daten). (tx, tz) ist die Richtung entlang der Wand, (nx, nz) die Richtung aus der
Wand heraus. scripts/world_builder.gd baut daraus die Drehung Basis(Wandrichtung, hoch, heraus).

Die Geschosse und die Traufhöhe rechnen wie `build_buildings` in build_world.py (gleicher Zufall je Haus), damit
ein Balkon immer auf einem echten Geschoss sitzt.
"""
from __future__ import annotations

import math
import random

from shapely.geometry import Point
from shapely.strtree import STRtree

from clutter import Clutter

BALCONY_SHARE = 0.35     # Anteil der Straßenfronten (ab drei Geschossen) mit einem Balkon
CHIMNEY_SHARE = 0.5      # Anteil der großen Häuser mit einem Schornstein
PIPE_SHARE = 0.12        # Anteil der Straßenfronten mit einem Fallrohr an einer Ecke
BALCONY_WIDTH = 2.6      # balcony_iron_26 ist 2,6 m breit


def house_eave(item: dict, part, index: int, ground: float, floor: float) -> tuple[int, float]:
    """Geschosse und Traufhöhe eines Hausteils, genau wie in build_buildings (gleiche Zufallsfolge)."""
    cx, cy = part.centroid.x, part.centroid.y
    rng = random.Random(int(cx * 10) * 100003 + int(cy * 10) * 7 + index)
    area = part.area
    kind = item.get("kind", "")
    if item.get("floors"):
        floors = int(item["floors"])
    elif item.get("height"):
        floors = max(1, round((item["height"] - 0.8) / floor))
    elif kind in ("garages", "garage", "shed") or area < 40:
        floors = 1
    elif kind == "church":
        floors = 7
    else:
        floors = rng.choice([4, 4, 5, 5, 5, 6])
    if floors == 1:
        eave = 3.2 if area < 60 else ground
    else:
        eave = ground + (floors - 1) * floor
    return floors, eave + 0.2


def place_facade(data_buildings: list, skip_names: set, to_poly, polygons, walkable, roads: list, rails: list,
                 building_polys: list, ground: float, floor: float) -> tuple[list, dict]:
    rng = random.Random(53)
    # Hausteile in derselben Reihenfolge und mit denselben Filtern wie build_buildings.
    parts = []
    for index, item in enumerate(data_buildings):
        if item.get("name") in skip_names:
            continue
        poly = to_poly(item)
        if poly.is_empty or poly.area < 4:
            continue
        for part in polygons(poly):
            parts.append((index, item, part))
    tree = STRtree([p for _, _, p in parts])

    def part_at(x: float, y: float):
        best = None
        for k in tree.query(Point(x, y).buffer(0.3)):
            d = parts[k][2].distance(Point(x, y))
            if d < 0.3 and (best is None or d < best[0]):
                best = (d, k)
        return None if best is None else parts[best[1]]

    out: list[list] = []
    counts = {"balkon": 0, "fallrohr": 0, "schornstein": 0}

    def emit(name, gx, gy, gz, t, n):
        """Ein Teil: Ursprung in Godot-Koordinaten, t und n in Daten-Koordinaten (Wandrichtung, heraus)."""
        tx, tz = t[0], -t[1]
        nx, nz = n[0], -n[1]
        # Rechtssystem: x (Wandrichtung) × y (hoch) muss in z (heraus) zeigen; sonst x umdrehen.
        if -tz * nx + tx * nz < 0.0:
            tx, tz = -tx, -tz
        out.append([name, round(gx, 2), round(gy, 2), round(gz, 2), round(tx, 4), round(tz, 4),
                    round(nx, 4), round(nz, 4)])

    # Balkone und Fallrohre an den Straßenfronten (Klinker- und Altbaufronten).
    for f in Clutter(walkable, building_polys, roads, rails, []).fronts(rng):
        hit = part_at(f["mid"][0], f["mid"][1])
        if hit is None:
            continue
        index, item, part = hit
        floors, eave = house_eave(item, part, index, ground, floor)
        if floors < 3:
            continue
        (ax, ay), (bx, by) = f["a"], f["b"]
        length = f["length"]
        tx, ty = f["t"]
        nx, ny = f["n"]
        if rng.random() < BALCONY_SHARE and length >= BALCONY_WIDTH + 3.0:
            s = rng.uniform(1.6 + BALCONY_WIDTH / 2, length - 1.6 - BALCONY_WIDTH / 2)
            k = rng.randrange(1, floors)  # Geschoss 1 bis floors-1
            wx, wy = ax + tx * s, ay + ty * s
            name = "balcony_iron_26" if rng.random() < 0.6 else "balcony_slab_26"
            emit(name, wx, ground + (k - 1) * floor + 0.02, -wy, (tx, ty), (nx, ny))
            counts["balkon"] += 1
        if rng.random() < PIPE_SHARE and eave > 4.0:
            if rng.random() < 0.5:
                cx, cy, dx, dy = ax, ay, tx, ty
            else:
                cx, cy, dx, dy = bx, by, -tx, -ty
            px, py = cx + dx * 0.25, cy + dy * 0.25
            for k in range(int(eave - 0.6)):
                emit("pipe_1m", px, k * 1.0 + 0.05, -py, (dx, dy), (nx, ny))
                counts["fallrohr"] += 1

    # Schornsteine auf den Dächern größerer Häuser (ein Stück im Inneren, zufällige Richtung).
    seen = set()
    for index, item, part in parts:
        if id(part) in seen or part.area < 60:
            continue
        seen.add(id(part))
        floors, eave = house_eave(item, part, index, ground, floor)
        if floors < 3 or rng.random() > CHIMNEY_SHARE:
            continue
        inner = part.buffer(-2.0)
        if inner.is_empty:
            continue
        minx, miny, maxx, maxy = inner.bounds
        spot = None
        for _ in range(30):
            x, y = rng.uniform(minx, maxx), rng.uniform(miny, maxy)
            if inner.contains(Point(x, y)):
                spot = (x, y)
                break
        if spot is None:
            continue
        ang = rng.uniform(0, 2 * math.pi)
        t = (math.cos(ang), math.sin(ang))
        n = (-math.sin(ang), math.cos(ang))
        emit("chimney_a" if rng.random() < 0.5 else "chimney_b", spot[0], eave + 0.1, -spot[1], t, n)
        counts["schornstein"] += 1
    return out, counts
