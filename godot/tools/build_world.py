#!/usr/bin/env python3
"""Baut aus den Kiez-Daten (Overture Maps, ODbL) die Welt für den Godot-Versuch.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_world.py
Braucht Python 3 mit numpy, shapely und mapbox-earcut:  pip install numpy shapely mapbox-earcut

Ausgabe:
  godot/assets/world/ground.glb      Fahrbahn, Gehwege, Bordsteine, Wiese, Gleiskörper, Markierungen (Kacheln t_i_j)
  godot/assets/world/buildings.glb   Häuser als extrudierte Körper mit Dach (Kacheln b_i_j); Fenster macht der Shader
  godot/assets/world/walkable.glb    begehbare Fläche für die Wegfindung der Passanten
  godot/data/placement.json          Autos, Laternen, Bänke, Bäume, Bahn und Bus, Platz, Tor, Startpunkt

Koordinaten: Daten x nach Osten, y nach Norden. In Godot: x = x, z = -y, hoch = y (wie im Browser-Spiel).
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

import mapbox_earcut as earcut
import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).parent))
from glb import Material, Node, Primitive, Writer  # noqa: E402
from clutter import place_clutter  # noqa: E402
from greenery import place_greenery  # noqa: E402
from facade_extras import place_facade  # noqa: E402
import square  # noqa: E402
from trees import YOUNG  # noqa: E402
import skyline  # noqa: E402
import riverside  # noqa: E402
import street_signs  # noqa: E402
from houses import BAND_STYLES, BRICK, CHURCH, PLAIN, Houses, guess_style, wall_seed  # noqa: E402
from kiez_data import AREA, in_area, load_kiez, load_plaza  # noqa: E402
from burg import FILL_HEIGHT, burg_geometry  # noqa: E402
import shop_walls  # noqa: E402
from shopfront import GROUND as SHOP_GROUND, KINDS as SHOP_KINDS, MOVABLE as SHOP_MOVABLE, build_models as shop_models, place as shop_place  # noqa: E402
from zones import DoorZones, enforce  # noqa: E402
from check_placement import CAR_SIZE, POLES, RADIUS as FURN_RADIUS  # noqa: E402
from stops import TRAM_REAR, TRAM_FRONT, build_stops, long_rails, stop_span, straighten_stop  # noqa: E402
from meshkit import Soup  # noqa: E402
import facade_geo as fg  # noqa: E402
import passage  # noqa: E402
import street_dress  # noqa: E402
import street_known  # noqa: E402
import verges  # noqa: E402
from stops import STOPS  # noqa: E402
import home_yard  # noqa: E402
import curbs  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT_ASSETS = ROOT / "godot/assets/world"
OUT_DATA = ROOT / "godot/data"

CURB = 0.14          # Höhe des Bordsteins
TILE = 110.0         # Kantenlänge einer Kachel (Kulling und Kollision je Kachel)
COLS = int(math.ceil((AREA[2] - AREA[0]) / TILE - 1e-6))      # Kacheln von Westen nach Osten (i) ...
ROWS = int(math.ceil((AREA[3] - AREA[1]) / TILE - 1e-6))      # ... und von Süden nach Norden (j)
BOUNDS = box(*AREA)
GROUND_FLOOR = 3.9   # Höhe des Erdgeschosses
FLOOR = 3.1          # Höhe jedes weiteren Geschosses
BED_HALF = 1.45      # halbe Breite des Gleiskörpers (Lichtraum der Bahn, wie trackbed.ts)
EDGING = 0.07        # Einfassung von Rasen: Stein steht so viel über dem Gehweg
GUTTER = 0.42        # Breite der Rinne an jedem Bordstein
# Höhen der Bodenauflagen über der Fahrbahn: jede Lage mindestens 1,5 cm über der darunter, sonst flimmert es (Z-Fighting,
# tools/check_flicker.py). Auch die Fahrzeuge sehen davon nichts: Die Kollision bleibt die der Fahrbahn.
GUTTER_H = 0.015     # Rinne
TRACK_H = 0.015      # Gleiskörper
MARK_H = 0.03        # Markierungen und Zebrastreifen
GROOVE_H = 0.03      # Rille der Schiene
RAIL_H = 0.045       # Schienenkopf
INLAY_H = 0.025      # Granit-Einlage über dem Gehweg


VEHICLE_CLASSES = ("primary", "secondary", "tertiary", "residential", "living_street", "service")
CLOSE_GAP = 0.6      # Schlitze im Gehweg, die schmaler als das Doppelte sind, werden geschlossen
DEBUG_GEOM: dict = {}   # Zwischenstände des Bodens für tools/plot_ground.py


BUS_SIZE = (12.08, 3.12)   # Länge und Breite des Busnetzes (assets/vehicles/bus_solo.glb, Ursprung in der Mitte)


def oriented_rect(cx, cy, ux, uy, length, width):
    """Rechteck um (cx, cy), `length` längs (ux, uy), `width` quer."""
    vx, vy = -uy, ux
    return Polygon([(cx + ux * length / 2 + vx * width / 2, cy + uy * length / 2 + vy * width / 2),
                    (cx + ux * length / 2 - vx * width / 2, cy + uy * length / 2 - vy * width / 2),
                    (cx - ux * length / 2 - vx * width / 2, cy - uy * length / 2 - vy * width / 2),
                    (cx - ux * length / 2 + vx * width / 2, cy - uy * length / 2 + vy * width / 2)])


def car_rect(c):
    ln, wd = CAR_SIZE[c["model"]]
    return oriented_rect(c["x"], c["y"], math.cos(c["yaw"]), math.sin(c["yaw"]), ln, wd)


def world(x, y, h):
    return (x, h, -y)


# --- Hilfen für Dreiecke -------------------------------------------------------------------------------------------

class Bucket:
    """Sammelt Dreiecke je Material und je Kachel."""

    def __init__(self, material):
        self.material = material
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []
        self.base = 0

    def add(self, pos, idx, nrm, col=None, uv=None, uv2=None):
        pos = np.asarray(pos, np.float32).reshape(-1, 3)
        n = len(pos)
        self.pos.append(pos)
        self.nrm.append(np.asarray(nrm, np.float32).reshape(-1, 3) if np.ndim(nrm) > 1 else np.tile(nrm, (n, 1)))
        self.col.append(None if col is None else (np.tile(col, (n, 1)) if np.ndim(col) == 1 else np.asarray(col)))
        self.uv.append(None if uv is None else np.asarray(uv, np.float32).reshape(-1, 2))
        self.uv2.append(None if uv2 is None else np.asarray(uv2, np.float32).reshape(-1, 2))
        self.idx.append(np.asarray(idx, np.uint32).reshape(-1) + self.base)
        self.base += n

    def primitive(self):
        if not self.pos:
            return None
        cols = [c for c in self.col]
        color = None
        if all(c is not None for c in cols):
            color = np.concatenate([np.asarray(c, np.float32).reshape(len(p), -1) for c, p in zip(cols, self.pos)])
        uv = np.concatenate(self.uv) if all(u is not None for u in self.uv) else None
        uv2 = np.concatenate(self.uv2) if all(u is not None for u in self.uv2) else None
        pos = np.concatenate(self.pos)
        return Primitive(self.material, pos, no_slivers(pos, np.concatenate(self.idx)), np.concatenate(self.nrm),
                         color, uv, uv2)


def no_slivers(pos, idx, least=0.001):
    """Dreiecke, die dünner als 1 mm sind, weglassen: Fast genau von der Kante gesehen liefern sie beim Zeichnen ungültige Werte, und das
    Leuchten macht daraus einen weißen Ball (Türspalt der Korea-Küche, Auftrag 62)."""
    tri = idx.reshape(-1, 3)
    a, b, c = (pos[tri[:, k]].astype(np.float64) for k in range(3))
    longest = np.max([np.linalg.norm(b - a, axis=1), np.linalg.norm(c - b, axis=1), np.linalg.norm(a - c, axis=1)], axis=0)
    return tri[np.linalg.norm(np.cross(b - a, c - a), axis=1) > least * np.maximum(longest, 1e-6)].reshape(-1)


def polygons(geom):
    if geom.is_empty:
        return []
    if isinstance(geom, Polygon):
        return [geom]
    if isinstance(geom, MultiPolygon):
        return list(geom.geoms)
    return [g for g in getattr(geom, "geoms", []) if isinstance(g, (Polygon, MultiPolygon)) for g in polygons(g)]


def triangulate(poly: Polygon):
    """Dreiecke einer Fläche mit Löchern: (Ecken (N,2), Indizes (M*3))."""
    rings = [np.asarray(poly.exterior.coords)[:-1]] + [np.asarray(r.coords)[:-1] for r in poly.interiors]
    verts = np.concatenate(rings).astype(np.float64)
    ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    idx = earcut.triangulate_float64(verts, ends)
    return verts, np.asarray(idx, np.uint32)


def flat_top(bucket, poly, height, uv_scale=1.0):
    """Waagerechte Fläche mit Normale nach oben."""
    for p in polygons(poly):
        if p.area < 0.01:
            continue
        verts, idx = triangulate(p)
        pos = np.array([world(x, y, height) for x, y in verts], np.float32)
        tri = idx.reshape(-1, 3)
        a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
        normal_y = np.cross(b - a, c - a)[:, 1]
        flip = normal_y < 0
        tri[flip] = tri[flip][:, [0, 2, 1]]
        bucket.add(pos, tri, (0, 1, 0), uv=np.stack([pos[:, 0], pos[:, 2]], axis=1) * uv_scale)


def tile_of(x, y):
    i = int(min(max((x - AREA[0]) // TILE, 0), COLS - 1))
    j = int(min(max((y - AREA[1]) // TILE, 0), ROWS - 1))
    return i, j


def cells():
    """Alle Kacheln: (i, j, Rechteck)."""
    for i in range(COLS):
        for j in range(ROWS):
            x0, y0 = AREA[0] + i * TILE, AREA[1] + j * TILE
            yield i, j, box(x0, y0, x0 + TILE, y0 + TILE)


def on_rim(ax, ay, bx, by):
    """Liegt die Kante auf dem Kartenrand? Dort gibt es weder Bordstein noch Mauer."""
    for v, w, lo, hi in ((ax, bx, AREA[0], AREA[2]), (ay, by, AREA[1], AREA[3])):
        for edge in (lo, hi):
            if abs(v - edge) < 0.02 and abs(w - edge) < 0.02:
                return True
    return False


def ring_area(ring):
    xs = ring[0::2]
    ys = ring[1::2]
    return 0.5 * sum(xs[i] * ys[(i + 1) % len(xs)] - xs[(i + 1) % len(xs)] * ys[i] for i in range(len(xs)))


def to_poly(item):
    ring = list(zip(item["ring"][0::2], item["ring"][1::2]))
    holes = [list(zip(h[0::2], h[1::2])) for h in item.get("holes", [])]
    p = Polygon(ring, holes)
    if not p.is_valid:
        p = p.buffer(0)
    if any(not g.exterior.is_ccw for g in polygons(p)):       # buffer(0) dreht um; shop_walls.py braucht den Außenring links herum
        p = MultiPolygon([orient(g) for g in polygons(p)]) if len(polygons(p)) > 1 else orient(polygons(p)[0])
    return p


# --- Boden ---------------------------------------------------------------------------------------------------------

SEVERIN_HALF = 2.3                       # halbe Breite der Fahrspur auf der Severinstraße
CHURCH_SQUARE = (-66.0, 148.0, -22.0, 206.0)      # Severinskirchplatz (x0, y0, x1, y1)
TAXI_RANK = 7                            # so viele Taxis stehen am Karolingerring


def street_line(data, name):
    """Alle Mittellinien einer Straße als eine Geometrie."""
    return unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"]
                        if r.get("name") == name and r["class"] in VEHICLE_CLASSES + ("pedestrian",)])


def lawn_free(lawn):
    return BOUNDS.difference(lawn)


def plane_trees(data, plaza):
    """Die zwei Reihen Platanen auf dem Platz (Lage aus den Kartendaten)."""
    ax, ay, ang = plaza["axis"]["x"], plaza["axis"]["y"], math.radians(plaza["axis"]["angle_deg"])
    out = []
    for x, y in zip(data["trees"][0::2], data["trees"][1::2]):
        s = (x - ax) * math.sin(ang) - (y - ay) * math.cos(ang)
        t = (x - ax) * math.cos(ang) + (y - ay) * math.sin(ang)
        if 5 < s < 66 and abs(t) < 20:
            out.append((x, y))
    return out


AVENUES = street_dress.STREET_TREES + ("Ubierring", "Sachsenring", "Karolingerring", "Bonner Straße", "Alteburger Straße", "Volksgartenstraße",
           "Rolandstraße", "Titusstraße", "Vorgebirgstraße", "Agrippinaufer", "Trajanstraße", "Mainzer Straße",
           "Merowingerstraße", "Bayenstraße", "Martin-Luther-Platz", "Annostraße")


def more_trees(data, roads, buildings_u, walk, taken, lamps):
    """Bäume, die in den Kartendaten fehlen: locker in den Grünanlagen, in Reihen auf breiten Gehwegen der Ringe und Alleen."""
    rng = random.Random(56)
    wheels = unary_union([l.buffer(r["width"] / 2 + 0.6, cap_style="flat") for r, l in roads if r["class"] in VEHICLE_CLASSES])
    paths = unary_union([l.buffer(r["width"] / 2 + 0.9) for r, l in roads if r["class"] not in VEHICLE_CLASSES + ("rail",)])
    rails = unary_union([l.buffer(3.6) for r, l in roads if r["class"] == "rail"])
    blocked = unary_union([wheels, rails, buildings_u.buffer(3.0), box(-60.0, -100.0, 50.0, 40.0)])
    shapely.prepare(blocked)
    shapely.prepare(paths)
    out, all_pts = [], list(taken)

    def free(x, y, gap):
        return all(abs(x - a) > gap or abs(y - b) > gap or math.hypot(x - a, y - b) > gap for a, b in all_pts)

    def put(x, y, kind, lo, hi):
        out.append({"x": round(x, 2), "y": round(y, 2), "variant": kind, "height": round(rng.uniform(lo, hi), 2),
                    "yaw": round(rng.uniform(0, 6.283), 2)})
        all_pts.append((x, y))

    inside = BOUNDS.buffer(-3, join_style="mitre")
    for g in data["green"]:
        poly = Polygon(list(zip(g["ring"][0::2], g["ring"][1::2]))).buffer(0).buffer(-2.2).intersection(inside)
        if poly.is_empty or poly.area < 120:
            continue
        x0, y0, x1, y1 = poly.bounds
        kinds = rng.sample(range(5), 3)                    # je Anlage drei Arten, das wirkt gepflanzt
        for i in range(int((x1 - x0) / 9.5) + 1):
            for j in range(int((y1 - y0) / 9.5) + 1):
                x, y = x0 + (i + rng.uniform(0.1, 0.9)) * 9.5, y0 + (j + rng.uniform(0.1, 0.9)) * 9.5
                q = Point(x, y)
                if rng.random() > 0.62 or not poly.contains(q) or blocked.intersects(q) or paths.intersects(q) or not free(x, y, 6.5):
                    continue
                if any(math.hypot(x - a, y - b) < 4.0 for a, b in lamps):
                    continue
                put(x, y, rng.choice(kinds), 8.0, 14.0)
    broad = walk.buffer(-0.7)
    shapely.prepare(broad)
    for r, line in roads:
        if r.get("name") not in AVENUES or r["class"] not in VEHICLE_CLASSES or line.length < 24:
            continue
        kind = sum(map(ord, r["name"])) % 5
        s = 9.0
        while s < line.length - 8.0:
            a, b = line.interpolate(s - 0.5), line.interpolate(s + 0.5)
            ux, uy = b.x - a.x, b.y - a.y
            for side in (-1, 1):
                off = r["width"] / 2 + 1.0
                if not broad.contains(Point((a.x + b.x) / 2 - uy * side * off, (a.y + b.y) / 2 + ux * side * off)):
                    off += street_dress.BAY                               # hinter der Parkbucht
                x, y = (a.x + b.x) / 2 - uy * side * off, (a.y + b.y) / 2 + ux * side * off
                x2, y2 = x - uy * side * 2.2, y + ux * side * 2.2         # dahinter bleibt Platz zum Gehen
                q = Point(x, y)
                if not inside.contains(q) or not broad.contains(q) or not broad.contains(Point(x2, y2)) or blocked.intersects(q):
                    continue
                if not free(x, y, 9.0) or any(math.hypot(x - c, y - d) < 4.5 for c, d in lamps):
                    continue
                put(x, y, kind, 8.0, 11.5)
            s += 13.0
    return out


def taxi_lane(data):
    """Mittellinie der südlichen Fahrbahn des Karolingerrings neben dem Taxistand."""
    for r in data["roads"]:
        if r.get("name") == "Karolingerring" and r["line"][:2] == [-214.9, 14.0]:
            line = LineString(list(zip(r["line"][0::2], r["line"][1::2])))
            return line, line.project(Point(-112.0, -51.5)), r["width"]
    raise SystemExit("Karolingerring nicht gefunden")


def taxi_bay(data):
    """Bucht im Gehweg, in der die Taxis stehen (2,1 m tief)."""
    line, s0, width = taxi_lane(data)
    part = LineString([line.interpolate(s0 + k) for k in np.arange(0.0, TAXI_RANK * 5.6 + 1.5, 1.0)])
    return part.buffer(-(width / 2 + 2.1), single_sided=True, cap_style="flat")


BUS_HALTS = [(-89.9, -68.8), (15.1, -160.7), (60.0, -61.2)]      # Bushaltestellen (BUS_STOPS in build_lanes.py): dort keine Buchten


def bays_for(data, blocks, houses, green, track):
    """Parkbuchten (Auftrag 65, street_dress.py): Flächen, Autos und Inseln. Haltestellen, Platz, Kirchplatz und Rheinufer bleiben frei."""
    lines = {n: street_line(data, n) for n in ("Severinstraße",)}
    keep = [track.buffer(1.0), square.stair_holes().buffer(2.0), taxi_bay(data).buffer(5.0), box(*CHURCH_SQUARE), Point(-16.2, -30.0).buffer(85.0),
            lines["Severinstraße"].buffer(9.0), Point(*home_yard.to_data(home_yard.GATE_X, -4.4)).buffer(9.0), Point(244.0, 102.0).buffer(22.0)]
    keep += [Point(s["at"]).buffer(46.0) for s in STOPS] + [Point(x, y).buffer(22.0) for x, y in BUS_HALTS]
    return street_dress.parking_bays(data, blocks.difference(green), houses, unary_union(keep), parking_sides, [], BOUNDS.buffer(-6, join_style="mitre"),
                                     CAR_MODELS, CAR_PAINTS)


def build_ground(data, plaza, bounds):
    asphalt = Material("asphalt", (1, 1, 1, 1), roughness=0.95)
    sidewalk = Material("sidewalk", (1, 1, 1, 1), roughness=0.9)
    curb = Material("curb", (1, 1, 1, 1), roughness=0.85)
    lawn = Material("lawn", (1, 1, 1, 1), roughness=1.0)
    trackbed = Material("trackbed", (1, 1, 1, 1), roughness=0.9)
    rail = Material("rail", (1, 1, 1, 1), metallic=0.7, roughness=0.4)
    marking = Material("marking", (1, 1, 1, 1), roughness=0.7)
    plaza_mat = Material("plaza", (1, 1, 1, 1), roughness=0.8)
    gutter_m = Material("gutter", (1, 1, 1, 1), roughness=0.9)
    groove_m = Material("groove", (1, 1, 1, 1), roughness=0.9)
    setts_m = Material("setts", (1, 1, 1, 1), roughness=0.9)         # Granit-Großpflaster (Band am Kreisel, Fahrbahn am Severinskirchplatz)
    ballast_m = Material("ballast", (1, 1, 1, 1), roughness=1.0)     # Schotter zwischen den Gleisen
    cobbles_m = Material("cobbles", (1, 1, 1, 1), roughness=0.9)     # Kleinpflaster in Bögen
    slabs_m = Material("slabs", (1, 1, 1, 1), roughness=0.9)         # dunkle Betonplatten (Severinstraße, Kartäuserwall)

    tiles = {}

    def bucket(i, j, mat):
        return tiles.setdefault((i, j), {}).setdefault(mat.name, Bucket(mat))

    # Der Platz ist in den Daten Fahrbahn-Fläche: Wir legen ihn als erhöhten Platz (Rechteck um die Achse) und die
    # Fußgängerzonen ("pedestrian") als Gehweg darüber.
    ax0, ay0, ang0 = plaza["axis"]["x"], plaza["axis"]["y"], math.radians(plaza["axis"]["angle_deg"])

    def at0(s_, t_):
        return (ax0 + math.sin(ang0) * s_ + math.cos(ang0) * t_, ay0 - math.cos(ang0) * s_ + math.sin(ang0) * t_)

    plaza_floor = Polygon([at0(1.0, -16.0), at0(1.0, 16.0), at0(66.0, 16.0), at0(66.0, -16.0)])
    # Fußgängerzonen: flache Enden und nie auf einer befahrenen Straße. Mit runden Enden ragte der Fußweg als „Zunge“ in die
    # Fahrbahn (Rückmeldung 16.12.2026: Asphalt-Tropfen mit Bögen im Platzpflaster, Bordsteine ohne Sinn).
    vehicle_ways = unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2, cap_style="flat")
                                for r in data["roads"] if r["class"] in VEHICLE_CLASSES])
    ped = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2 + 0.3, cap_style="flat")
           .difference(vehicle_ways) for r in data["roads"] if r["class"] == "pedestrian"]
    building_union = unary_union([to_poly(b) for b in data["buildings"]])
    blocks = unary_union([to_poly(b) for b in data["blocks"]] + [plaza_floor.difference(building_union)] + ped)
    # Platzrand glätten: schmale Schlitze (unter 1,2 m) und Spitzen schließen, Kanten vereinfachen.
    blocks = blocks.buffer(CLOSE_GAP).buffer(-CLOSE_GAP).buffer(-0.2).buffer(0.2).simplify(0.05)
    water = unary_union([to_poly(w) for w in data["water"]] + [Polygon()])
    # Am Ufer: Die Daten legen die Promenade als Block bis über das Wasser; der Boden endet an der Kaimauer.
    blocks = blocks.intersection(bounds).difference(water)
    # Severinstraße: eine schmale Spur, der Plattengehweg rückt bis auf 2,3 m an die Mitte heran (Fotos 15 bis 19).
    lane = street_line(data, "Severinstraße")
    others = unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2 + 1.5, cap_style="flat")
                          for r in data["roads"] if r["class"] in VEHICLE_CLASSES and r.get("name") != "Severinstraße"])
    widen = lane.buffer(5.0, cap_style="flat").difference(lane.buffer(SEVERIN_HALF)).difference(others).difference(building_union)
    blocks = blocks.union(widen.intersection(box(-200, 122, 0, 440))).buffer(0.15).buffer(-0.15).intersection(bounds)
    # Taxistand: eine Parkbucht am Karolingerring; Treppen zur U-Bahn: Öffnungen im Gehweg
    blocks = blocks.difference(taxi_bay(data)).difference(square.stair_holes())
    green = unary_union([to_poly(g) for g in data["green"]]).intersection(bounds).difference(water)

    # Gleiskörper: Streifen um die Gleislinien, bündig mit der Fahrbahn.
    rails = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    # Doppelgleise (Abstand 3,1 m) werden ein Streifen: kleine Lücken zwischen den Streifen schließen.
    track = unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails]).buffer(0.4).buffer(-0.4).intersection(bounds)

    bays = bays_for(data, blocks, building_union, green, track)
    BUILD_EXTRAS["bays"] = bays
    bay_area = unary_union(bays["polys"])
    blocks = blocks.difference(bay_area)
    blocks = curbs.round_corners(blocks, bounds.buffer(-1.0, join_style="mitre"))      # Auftrag 66: Ecken und Inseln mit Radius
    walk = blocks.difference(track)
    lawn_area = walk.intersection(green)
    paving = walk.difference(green)

    print(f"  Gehweg {paving.area:.0f} m2, Wiese {lawn_area.area:.0f} m2, Gleise {track.area:.0f} m2")
    DEBUG_GEOM.update(paving=paving, lawn=lawn_area, track=track, blocks=blocks, plaza_floor=plaza_floor)

    # Dunkle Platten entlang Severinstraße, Kartäuserwall und Severinswall
    dark = unary_union([lane, street_line(data, "Kartäuserwall"), street_line(data, "Severinswall")]).buffer(11.0)
    dark = dark.difference(plaza_floor.buffer(1.0))
    dark_paving = paving.intersection(dark)
    # Gleise: im Rasen über der Insel, im Schotter außerhalb der Kreuzungen, sonst Pflaster
    island = Point(*square.ISLAND).buffer(square.ISLAND_R - 0.6)
    crossings = unary_union([vehicle_ways.buffer(0.6)] + [LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(1.6)
                                                          for r in data["roads"] if r["class"] == "footway"])
    track_lawn = track.intersection(island)
    track_ballast = track.difference(island).difference(crossings)
    track_paved = track.difference(island).intersection(crossings)
    holes = square.stair_holes().union(water)
    kerb_top = curbs.band(unary_union([paving, lawn_area]).buffer(0.001).buffer(-0.001), paving)      # Auftrag 66: dort liegt der Bordstein
    for i, j, cell in cells():
        # Fahrbahn: ein Quad je Kachel auf Höhe 0, am Rhein bis zur Kaimauer
        flat_top(bucket(i, j, asphalt), cell.difference(holes), 0.0, 1.0)
        flat_top(bucket(i, j, sidewalk), paving.difference(dark).difference(kerb_top).intersection(cell), CURB)
        flat_top(bucket(i, j, slabs_m), dark_paving.difference(kerb_top).intersection(cell), CURB)
        flat_top(bucket(i, j, curb), kerb_top.intersection(cell), CURB)
        flat_top(bucket(i, j, lawn), lawn_area.intersection(cell), CURB + 0.02)
        flat_top(bucket(i, j, trackbed), track_paved.intersection(cell), TRACK_H)
        flat_top(bucket(i, j, ballast_m), track_ballast.intersection(cell), TRACK_H)
        flat_top(bucket(i, j, lawn), track_lawn.intersection(cell), TRACK_H)

    # Bordsteine: senkrechte Wände entlang der Ränder von Gehweg + Wiese.
    def wall_ring(area, h0, h1, inward=False):
        """Senkrechte Wände entlang der Ränder einer Fläche von Höhe h0 bis h1 (Normale nach außen, `inward` nach innen)."""
        for poly in polygons(area):
            for ring in [poly.exterior, *poly.interiors]:
                pts = np.asarray(ring.coords)
                for k in range(len(pts) - 1):
                    (ax, ay), (bx, by) = pts[k], pts[k + 1]
                    if on_rim(ax, ay, bx, by):
                        continue
                    dx, dy = bx - ax, by - ay
                    ln = math.hypot(dx, dy)
                    if ln < 0.02:
                        continue
                    nx, ny = dy / ln, -dx / ln
                    mx, my = (ax + bx) / 2, (ay + by) / 2
                    if poly.contains(Point(mx + nx * 0.05, my + ny * 0.05)):
                        nx, ny = -nx, -ny
                    if inward:
                        nx, ny = -nx, -ny
                    i, j = tile_of(mx, my)
                    p = [world(ax, ay, h0), world(bx, by, h0), world(bx, by, h1), world(ax, ay, h1)]
                    n3 = (nx, 0, -ny)
                    tri = [0, 1, 2, 0, 2, 3]
                    a_, b_, c_ = (np.array(p[t]) for t in tri[:3])
                    if np.dot(np.cross(b_ - a_, c_ - a_), n3) < 0:
                        tri = [0, 2, 1, 0, 3, 2]
                    bucket(i, j, curb).add(p, tri, n3, uv=[(0, 0), (ln, 0), (ln, h1 - h0), (0, h1 - h0)])

    raised = unary_union([paving, lawn_area]).buffer(0.001).buffer(-0.001)
    wall_ring(raised, 0, CURB)

    # Rasen mit Einfassung: ein Steinband von 16 cm um jede Wiese, 7 cm über dem Gehweg (wie die Insel am Kreisel im Browser).
    if not lawn_area.is_empty:
        inner_lawn = lawn_area.buffer(-0.16)
        ring_area = lawn_area.difference(inner_lawn)
        top_h = CURB + EDGING
        for i, j, cell in cells():
            flat_top(bucket(i, j, curb), ring_area.intersection(cell), top_h)
        wall_ring(lawn_area, CURB, top_h)
        if not inner_lawn.is_empty:
            wall_ring(inner_lawn, CURB + 0.02, top_h, inward=True)

    # Rinne: ein dunkler Streifen von 42 cm an jedem Bordstein (Entwässerung), flach auf der Fahrbahn.
    gutter_zone = curbs.mainland(raised).buffer(GUTTER).difference(raised).difference(track.buffer(0.05)).intersection(bounds).difference(water).difference(square.stair_holes())
    # Am Kreisel statt der Rinne ein Band aus Großpflaster (1,1 m), innen um die Insel und außen am Platz
    ring = Point(*square.ISLAND).buffer(square.RING_R)
    setts = raised.buffer(1.1).difference(raised).difference(track.buffer(0.05)).intersection(ring).intersection(bounds)
    gutter_zone = gutter_zone.difference(ring)
    # Severinskirchplatz: ganz aus Kleinpflaster, die Fahrbahn dort aus Kopfsteinen
    church_square = box(*CHURCH_SQUARE).difference(building_union)
    setts = setts.union(bay_area.difference(raised.buffer(0.02)))               # Parkbuchten in Großpflaster
    setts = setts.union(church_square.intersection(lane.buffer(4.0)).difference(raised.buffer(0.02)))
    for i, j, cell in cells():
        flat_top(bucket(i, j, gutter_m), gutter_zone.difference(setts).intersection(cell), GUTTER_H)
        flat_top(bucket(i, j, setts_m), setts.intersection(cell), GUTTER_H)

    # Gleise: zwei Rillenschienen je Linie (Normalspur 1,435 m), bündig im Pflaster: dunkle Rille, schmaler Stahlkopf.
    for line in rails:
        for side in (-0.7175, 0.7175):
            ls = line.offset_curve(side)
            if ls.is_empty:
                continue
            geoms = list(ls.geoms) if hasattr(ls, "geoms") else [ls]
            for g_ in geoms:
                pts = np.asarray(g_.coords)
                for k in range(len(pts) - 1):
                    (ax, ay), (bx, by) = pts[k], pts[k + 1]
                    if not in_area(ax, ay, -0.5) or not in_area(bx, by, -0.5):
                        continue
                    add_rail_strip(bucket, tile_of, groove_m, ax, ay, bx, by, 0.065, GROOVE_H)
                    add_rail_strip(bucket, tile_of, rail, ax, ay, bx, by, 0.034, RAIL_H)

    # Mittellinien: gestrichelt auf Straßen mit zwei Richtungen.
    road_lines = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"]]
    tree = STRtree([l for _, l in road_lines])
    for r, line in road_lines:
        if r["class"] not in ("primary", "secondary", "tertiary") or r.get("oneway") or r["width"] < 6:
            continue
        d = 1.0
        while d < line.length - 1:
            a = line.interpolate(d)
            b = line.interpolate(min(d + 3.0, line.length))
            d += 7.0
            mid = Point((a.x + b.x) / 2, (a.y + b.y) / 2)
            near = [k for k in tree.query(mid.buffer(9.0)) if road_lines[k][1] is not line
                    and road_lines[k][1].distance(mid) < 9.0 and road_lines[k][0]["class"] != "rail"]
            if near or not in_area(mid.x, mid.y, 3):
                continue
            dx, dy = b.x - a.x, b.y - a.y
            ln = math.hypot(dx, dy)
            if ln < 0.5:
                continue
            ux, uy, w = dx / ln, dy / ln, 0.06
            nx, ny = -uy * w, ux * w
            quad = [world(a.x + nx, a.y + ny, MARK_H), world(b.x + nx, b.y + ny, MARK_H),
                    world(b.x - nx, b.y - ny, MARK_H), world(a.x - nx, a.y - ny, MARK_H)]
            i, j = tile_of(mid.x, mid.y)
            bucket(i, j, marking).add(quad, [0, 2, 1, 0, 3, 2], (0, 1, 0), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])

    # Parkstreifen: eine durchgehende weiße Linie (10 cm) an der Kante des Parkstreifens, nur auf der Fahrbahn.
    raised_wide, track_wide = raised.buffer(0.05), track.buffer(0.2)
    for r, line in road_lines:
        for side in parking_sides(r):
            if line.length < 24:
                continue
            lateral = side * (r["width"] / 2 - PARK_CURB_GAP - 2.0)
            try:
                off = line.offset_curve(-lateral)      # shapely: positiv = links
            except Exception:
                continue
            if off.is_empty:
                continue
            for g_ in (list(off.geoms) if hasattr(off, "geoms") else [off]):
                if g_.length < 18:
                    continue
                sub = LineString([g_.interpolate(d) for d in np.arange(6.0, g_.length - 6.0, 1.0)]) \
                    if g_.length > 14 else None
                if sub is None or sub.length < 2:
                    continue
                strip = sub.buffer(0.05, cap_style="flat").difference(raised_wide).difference(track_wide)
                strip = strip.intersection(BOUNDS.buffer(-1, join_style="mitre"))
                for i, j, cell in cells():
                    if cell.intersects(strip):
                        flat_top(bucket(i, j, marking), strip.intersection(cell), MARK_H)

    # Querstriche der Parkplätze, Wartelinien, Tempo 30 (street_dress.py)
    paint = street_dress.marks(data["roads"], parking_sides, PARK_CURB_GAP, bounds.difference(raised_wide).difference(track_wide), BOUNDS.buffer(-1, join_style="mitre"))
    for i, j, cell in cells():
        if cell.intersects(paint):
            flat_top(bucket(i, j, marking), paint.intersection(cell), MARK_H)

    # Zebrastreifen: wo ein Fußweg eine Nebenstraße quert (ohne Ampel), vier Balken quer über die Fahrbahn.
    # Die Furt an Hauptstraßen mit Ampel bleibt weg. Der Fußweg sagt, wo; die Richtung ergibt sich aus der Fahrbahn.
    zebra_count = 0
    zebra_spots = []
    for fw_r in data["roads"]:
        if fw_r["class"] != "footway":
            continue
        fw = LineString(list(zip(fw_r["line"][0::2], fw_r["line"][1::2])))
        for r, line in road_lines:
            if r["class"] not in ("residential", "service", "living_street", "tertiary") or r["width"] < 5.5:
                continue
            hit = fw.intersection(line)
            if hit.is_empty or hit.geom_type != "Point" or not in_area(hit.x, hit.y, 3):
                continue
            s_ = line.project(hit)
            a_, b_ = line.interpolate(max(s_ - 0.5, 0)), line.interpolate(min(s_ + 0.5, line.length))
            ul = math.hypot(b_.x - a_.x, b_.y - a_.y)
            if ul < 0.2:
                continue
            ux, uy = (b_.x - a_.x) / ul, (b_.y - a_.y) / ul          # Richtung der Fahrbahn
            vx, vy = -uy, ux                                          # quer über die Fahrbahn
            half = r["width"] / 2 - 0.35
            for k in (-1.5, -0.5, 0.5, 1.5):
                cx, cy = hit.x + ux * k, hit.y + uy * k
                corners = [(cx - ux * 0.25 - vx * half, cy - uy * 0.25 - vy * half),
                           (cx + ux * 0.25 - vx * half, cy + uy * 0.25 - vy * half),
                           (cx + ux * 0.25 + vx * half, cy + uy * 0.25 + vy * half),
                           (cx - ux * 0.25 + vx * half, cy - uy * 0.25 + vy * half)]
                quad = [world(x, y, MARK_H) for x, y in corners]
                i, j = tile_of(cx, cy)
                bucket(i, j, marking).add(quad, [0, 2, 1, 0, 3, 2], (0, 1, 0), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])
            zebra_count += 1
            zebra_spots.append((hit.x, hit.y, vx, vy, half))
    print(f"  Zebrastreifen: {zebra_count}")

    # Bordsteinabsenkungen: an jedem Ende eines Zebrastreifens eine Rampe (2,4 m breit, 0,8 m lang) vom Gehweg auf die Fahrbahn.
    raised_edge = raised.boundary
    ramps = 0
    # Auftrag 56 (`wohnung`): breite Absenkung vor dem Tor zum Hinterhof, nur auf der Torseite (home_yard.py)
    elsass = [(r, ln_) for r, ln_ in road_lines if r.get("name") == "Elsaßstraße"]
    gate_road = min(elsass, key=lambda e: e[1].distance(Point(home_yard.to_data(home_yard.GATE_X, -6.8))))
    zebra_spots.append((*home_yard.driveway(gate_road[1]), gate_road[0]["width"] / 2 - 0.35, home_yard.DRIVE_HALF))
    for hx_, hy_, vx, vy, half, *drive in zebra_spots:
        for sgn in ((1,) if drive else (-1, 1)):
            qx, qy = hx_ + vx * sgn * (half + 0.4), hy_ + vy * sgn * (half + 0.4)
            q = Point(qx, qy)
            if raised_edge.distance(q) > 1.6:
                continue
            bx_, by_ = nearest_points(q, raised_edge)[0].x, nearest_points(q, raised_edge)[0].y
            ox, oy = qx - bx_, qy - by_
            ol = math.hypot(ox, oy)
            if ol < 0.01:
                ox, oy = vx * sgn, vy * sgn
                ol = 1.0
            ox, oy = ox / ol, oy / ol           # nach außen auf die Fahrbahn
            tx, ty = -oy, ox
            w = drive[0] if drive else 1.2
            top_l, top_r = (bx_ + tx * w, by_ + ty * w), (bx_ - tx * w, by_ - ty * w)
            bot_l, bot_r = (top_l[0] + ox * 0.8, top_l[1] + oy * 0.8), (top_r[0] + ox * 0.8, top_r[1] + oy * 0.8)
            pts = [world(*top_l, CURB), world(*top_r, CURB), world(*bot_r, GUTTER_H), world(*bot_l, GUTTER_H)]
            n3 = np.cross(np.array(pts[1]) - np.array(pts[0]), np.array(pts[3]) - np.array(pts[0]))
            if n3[1] < 0:
                n3 = -n3
            n3 = n3 / np.linalg.norm(n3)
            tri = [0, 1, 2, 0, 2, 3]
            a_, b_, c_ = (np.array(pts[t]) for t in tri[:3])
            if np.dot(np.cross(b_ - a_, c_ - a_), n3) < 0:
                tri = [0, 2, 1, 0, 3, 2]
            i, j = tile_of(bx_, by_)
            bucket(i, j, sidewalk).add(pts, tri, n3, uv=[(0, 0)] * 4)
            ramps += 1
    print(f"  Bordsteinabsenkungen: {ramps}")

    # Platz vor dem Tor: helles Granitpflaster als Einlage.
    ax_, ay_, ang = plaza["axis"]["x"], plaza["axis"]["y"], math.radians(plaza["axis"]["angle_deg"])

    def at(s, t):
        return (ax_ + math.sin(ang) * s + math.cos(ang) * t, ay_ - math.cos(ang) * s + math.sin(ang) * t)

    # Große graubeige Platten auf der ganzen Fläche, Kleinpflaster in der Mitte und um die Platanen (Fotos 3, 6, 7).
    wide = Polygon([at(2.0, -24.0), at(2.0, 24.0), at(68.0, 24.0), at(68.0, -24.0)])
    middle = Polygon([at(9.0, -3.2), at(9.0, 3.2), at(54.0, 3.2), at(54.0, -3.2)])
    spots = unary_union([Point(x, y).buffer(3.1, 10) for x, y in plane_trees(data, plaza)])
    cobbles = middle.union(spots).intersection(paving).union(church_square.intersection(paving).intersection(lawn_free(lawn_area)))
    cobbles = cobbles.difference(kerb_top)
    inlay = wide.intersection(paving).difference(cobbles).difference(kerb_top)
    for i, j, cell in cells():
        flat_top(bucket(i, j, plaza_mat), inlay.intersection(cell), CURB + INLAY_H)
        flat_top(bucket(i, j, cobbles_m), cobbles.intersection(cell), CURB + INLAY_H)

    nodes = []
    for (i, j), mats in sorted(tiles.items()):
        prims = [b.primitive() for b in mats.values()]
        nodes.append(Node(f"t_{i}_{j}", [p for p in prims if p]))
    size = Writer().write(OUT_ASSETS / "ground.glb", nodes, separate="all")
    print(f"  ground.glb {size / 1024:.0f} KB")
    return walk, track


def add_rail_strip(bucket, tile_of, material, ax, ay, bx, by, half_w, h):
    """Flacher Streifen (Breite 2*half_w) auf Höhe h entlang a-b."""
    dx, dy = bx - ax, by - ay
    ln = math.hypot(dx, dy)
    if ln < 0.05:
        return
    ux, uy = dx / ln, dy / ln
    nx, ny = -uy * half_w, ux * half_w
    quad = [world(ax + nx, ay + ny, h), world(bx + nx, by + ny, h), world(bx - nx, by - ny, h), world(ax - nx, ay - ny, h)]
    i, j = tile_of((ax + bx) / 2, (ay + by) / 2)
    bucket(i, j, material).add(quad, [0, 2, 1, 0, 3, 2], (0, 1, 0), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])


# --- Umland --------------------------------------------------------------------------------------------------------

WATER_LEVEL = -2.4       # Wasserspiegel des Rheins unter der Straße (wie WorldBounds.WATER_LEVEL)
RIVER_WIDTH = 340.0
FAR = 3000.0


NORTH_BRIDGE, SOUTH_BRIDGE = 740.0, -520.0      # Lage der Brücken (y): im Dunst, aber von der Promenade noch zu sehen
BARGE_RUN = 1500.0                             # so weit fährt das Frachtschiff, bevor es von vorn beginnt


def build_far(data, building_polys):
    """far.glb: alles hinter dem Kartenrand. Dunkle Fläche knapp unter der Straße, der Rhein (über den Rand hinaus verlängert) mit
    Kaimauern an beiden Ufern. Der Rhein liegt tiefer, deshalb hat die Fläche dort ein Loch."""
    ground = Bucket(Material("asphalt", (1, 1, 1, 1), roughness=0.95))
    river_b = Bucket(Material("river", (0.05, 0.07, 0.06, 1), roughness=0.2))
    wall_b = Bucket(Material("quay", (0.30, 0.285, 0.265, 1), roughness=0.95))
    shores = []
    extra = []
    houses = skyline.Houses(lambda name: Bucket(Material(name, (1, 1, 1, 1), roughness=0.9)), WALL_COLORS, ROOF_COLORS, srgb)
    for w in data["water"]:
        pts = list(to_poly(w).exterior.coords)[:-1]
        n = len(pts)
        # Uferlinie: die Kanten, die nicht auf dem Kartenrand liegen, am Stück
        start = next(k for k in range(n) if on_rim(*pts[k - 1], *pts[k]) and not on_rim(*pts[k], *pts[(k + 1) % n]))
        line = [pts[start]]
        k = start
        while not on_rim(*pts[k % n], *pts[(k + 1) % n]):
            line.append(pts[(k + 1) % n])
            k += 1
        if line[0][1] < line[-1][1]:
            line.reverse()                                   # von Norden nach Süden
        shores.append(line)
    river = Polygon()
    for line in shores:
        def beyond(p, q, reach=FAR):
            d = math.hypot(p[0] - q[0], p[1] - q[1])
            return p[0] + (p[0] - q[0]) / d * reach, p[1] + (p[1] - q[1]) / d * reach
        mid = line[len(line) // 2]
        full = [beyond(line[0], mid), *line, beyond(line[-1], mid)]
        other = [(x + RIVER_WIDTH, y) for x, y in full]
        river = river.union(Polygon(full + other[::-1]))
        # Gegenüber und Brücken (skyline.py): nur so weit, wie der Dunst sehen lässt
        span = LineString(full)

        def bank_at(y, span=span):
            hit = span.intersection(LineString([(-FAR, y), (FAR, y)]))
            return (hit.x, hit.y)
        north, south = bank_at(NORTH_BRIDGE), bank_at(SOUTH_BRIDGE)
        across = [bank_at(y) for y in np.arange(NORTH_BRIDGE, SOUTH_BRIDGE - 1.0, -30.0)]
        extra += skyline.far_bank([(x + RIVER_WIDTH, y) for x, y in across], houses, AREA)
        extra.append(skyline.cable_bridge(north, (north[0] + RIVER_WIDTH, north[1])))
        extra.append(skyline.arch_bridge(south, (south[0] + RIVER_WIDTH, south[1])))
        way = (north[0] - south[0], north[1] - south[1])
        run = BARGE_RUN / math.hypot(*way)
        a_x, a_y = south[0] + RIVER_WIDTH * 0.52, south[1] - 60.0
        extra.append(skyline.barge(a_x, a_y, math.atan2(way[1], way[0])))
        BUILD_EXTRAS["barge"] = [round(way[0] * run, 1), round(-way[1] * run, 1)]
        for bank, sign in ((full, 1), (other, -1)):
            for (ax, ay), (bx, by) in zip(bank, bank[1:]):
                ln = math.hypot(bx - ax, by - ay)
                nx, ny = -(by - ay) / ln * sign, (bx - ax) / ln * sign           # zeigt zum Wasser (Osten bzw. Westen)
                p = [world(ax, ay, WATER_LEVEL - 1), world(bx, by, WATER_LEVEL - 1), world(bx, by, CURB), world(ax, ay, CURB)]
                a_, b_, c_ = (np.array(v) for v in p[:3])
                tri = [0, 1, 2, 0, 2, 3] if np.dot(np.cross(b_ - a_, c_ - a_), (nx, 0, -ny)) > 0 else [0, 2, 1, 0, 3, 2]
                wall_b.add(p, tri, (nx, 0, -ny))
    land = box(-FAR, -FAR, FAR, FAR).difference(river).difference(BOUNDS.buffer(-6, join_style="mitre"))
    flat_top(ground, land, -0.05)
    flat_top(river_b, river.intersection(box(-FAR, -FAR, FAR, FAR)), WATER_LEVEL)
    extra += skyline.backdrop(data, AREA, building_polys, river, houses)
    for side, parts in sorted(houses.parts.items()):
        extra.append(Node("haus_" + side, [b.primitive() for b in parts]))
    nodes = [Node("land", [ground.primitive()])] + ([Node("rhein", [river_b.primitive()]), Node("kai", [wall_b.primitive()])] if shores else []) + extra
    size = Writer().write(OUT_ASSETS / "far.glb", nodes, separate="all")
    print(f"  far.glb {size / 1024:.0f} KB")


# --- Häuser --------------------------------------------------------------------------------------------------------

WALL_COLORS = [  # sRGB: gebrochenes Weiß, Ocker, Sand, helles Rosa, Ziegelrot, Graugrün, Hellgrau
    (232, 222, 200), (222, 196, 140), (214, 200, 168), (222, 188, 170), (176, 104, 82), (176, 186, 168),
    (200, 198, 192), (236, 214, 176), (160, 120, 96), (210, 170, 120),
]
# Gedeckte Ziegel und Schiefer: dunkel genug, dass die tiefe Abendsonne sie nicht orange aufleuchten lässt.
ROOF_COLORS = [(70, 62, 62), (84, 52, 44), (66, 68, 74), (92, 60, 50), (54, 58, 64), (76, 56, 52)]


def srgb(c):
    c = np.asarray(c, np.float32) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def insert_crossings(ring_pts, tfun):
    """Fügt in den Ring dort Punkte ein, wo t(p) das Vorzeichen wechselt (First-Linie)."""
    out = []
    n = len(ring_pts)
    for k in range(n):
        p, q = ring_pts[k], ring_pts[(k + 1) % n]
        out.append(p)
        tp, tq = tfun(p), tfun(q)
        if tp * tq < 0:
            f = tp / (tp - tq)
            out.append((p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f))
    return out


BUILD_EXTRAS = {"doors": [], "walls": [], "slots": []}
GATE = {"x": -17.5, "y": 6.5, "angle_deg": 12.4, "width": 15.0, "depth": 11.0,
        "wing": {"x": -17.4, "z": -3.9, "length": 18.5, "depth": 3.4, "height": 6.4, "rot_deg": -21.7}}


MANSARD_INSET = 1.25     # die Mansarde weicht so weit zurück ...
MANSARD_RISE = 2.9       # ... und ist so hoch


def wall_normal(part, p, q, ln):
    """Richtung aus dem Haus heraus an der Wand p-q des Außenrings."""
    nx, ny = (q[1] - p[1]) / ln, -(q[0] - p[0]) / ln
    mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
    return (-nx, -ny) if part.contains(Point(mx + nx * 0.05, my + ny * 0.05)) else (nx, ny)


def main_front(part, houses):
    """Richtung (Einheitsvektor) der längsten Wand, die auf eine Straße schaut, oder None."""
    pts = list(part.exterior.coords)[:-1]
    best = None
    for k in range(len(pts)):
        a, b = pts[k], pts[(k + 1) % len(pts)]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        if ln < 3.0 or (best is not None and ln <= best[0]):
            continue
        n = wall_normal(part, a, b, ln)
        if houses.street_of(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), n) is not None:
            best = (ln, np.array([(b[0] - a[0]) / ln, (b[1] - a[1]) / ln]))
    return None if best is None else best[1]


def plan_house(item, part, index, houses, number):
    """Maße, Farben, Dach und Stil eines Hausteils (ohne Geometrie)."""
    cx, cy = part.centroid.x, part.centroid.y
    rng = random.Random(int(cx * 10) * 100003 + int(cy * 10) * 7 + index)
    area = part.area
    kind = item.get("kind", "")
    if item.get("floors"):
        floors = int(item["floors"])
    elif item.get("height"):
        floors = max(1, round((item["height"] - 0.8) / FLOOR))
    elif kind in ("garages", "garage", "shed") or area < 40:
        floors = 1
    elif kind == "church":
        floors = 7
    else:
        floors = rng.choice([4, 4, 5, 5, 5, 6])
    special = houses.special.get(number, {})
    floors = special.get("floors", floors)
    if floors == 1:
        eave = 3.2 if area < 60 else GROUND_FLOOR
    else:
        eave = GROUND_FLOOR + (floors - 1) * FLOOR
    eave += 0.2

    wall_rgb = srgb(WALL_COLORS[rng.randrange(len(WALL_COLORS))]) * rng.uniform(0.9, 1.05)
    roof_rgb = srgb(ROOF_COLORS[rng.randrange(len(ROOF_COLORS))])
    seed = (math.floor(rng.random() * 1024.0) + 0.5) / 1024.0   # Mitte eines Stücks von 1/1024: stabil gegen Rundung im Shader
    kiosk = area < 30 and not item.get("floors") and not item.get("height")
    if kiosk:
        wall_rgb = srgb((92, 112, 98))
        roof_rgb = srgb((58, 62, 60))
    house_variant = int(seed * 1000) % 6
    roof_type = item.get("roof") or rng.choice(["gabled", "flat", "gabled", "mansard", "flat"])
    roof_type = special.get("roof", roof_type)
    if "rgb" in special:
        wall_rgb = srgb(special["rgb"])
    style = PLAIN if kiosk else CHURCH if kind == "church" else special.get("style", guess_style(rng, floors, roof_type))
    if style == BRICK and "rgb" not in special:
        wall_rgb = srgb(rng.choice([(140, 74, 58), (122, 66, 54), (156, 92, 66), (110, 72, 62)]))
    # Mansarde: steile dunkle Dachfläche rundum, oben flach. Nur auf Grundrissen, die nach innen versetzt noch ein Stück bleiben.
    inner = part.buffer(-MANSARD_INSET, join_style="mitre") if roof_type in ("mansard", "gambrel") else None
    mansard = inner is not None and inner.geom_type == "Polygon" and inner.area > 20.0 and floors >= 3 and not part.interiors \
        and not inner.interiors
    if roof_type in ("hipped", "gabled") or (roof_type in ("mansard", "gambrel") and not mansard):
        roof_type = "gabled"
    else:
        roof_type = "flat"

    obb = part.minimum_rotated_rectangle
    rect_ratio = area / max(obb.area, 1e-6)
    use_gable = roof_type == "gabled" and rect_ratio > 0.7 and area > 30 and floors >= 2
    if not use_gable:
        roof_type = "flat"
    ring_pts = list(part.exterior.coords)[:-1]
    if use_gable:
        oc = np.asarray(obb.exterior.coords)[:-1]
        e0, e1 = oc[1] - oc[0], oc[2] - oc[1]
        long_e, short_e = (e0, e1) if np.linalg.norm(e0) >= np.linalg.norm(e1) else (e1, e0)
        # In der Zeile läuft der First an der Straße entlang, auch wenn das Haus tiefer als breit ist.
        street = main_front(part, houses)
        if street is not None and floors >= 3:
            along_long = abs(float(np.dot(long_e, street))) / float(np.linalg.norm(long_e))
            if along_long < 0.6:
                long_e, short_e = short_e, long_e
        d = long_e / np.linalg.norm(long_e)           # Firstrichtung
        nrm = np.array([-d[1], d[0]])
        centre = oc.mean(axis=0)
        half_w = np.linalg.norm(short_e) / 2
        rise = min(half_w * math.tan(math.radians(36)), 5.2)
        rise = max(rise, 1.6)

        def tval(p, centre=centre, nrm=nrm):
            return float((p[0] - centre[0]) * nrm[0] + (p[1] - centre[1]) * nrm[1])

        def roof_h(p, tval=tval, half_w=half_w, rise=rise):
            return rise * max(0.0, 1 - abs(tval(p)) / half_w)
        top_of = lambda p: eave + roof_h(p)  # noqa: E731
        top_flat = None
    else:
        rise = 0.0
        top_flat = eave + (0.05 if mansard else 0.3)
        top_of = lambda p: top_flat  # noqa: E731
    h = SimpleNamespace(item=item, part=part, index=index, floors=floors, eave=eave, cx=cx, cy=cy, rng=rng, kind=kind, area=area,
                        wall_rgb=wall_rgb, roof_rgb=roof_rgb, seed=seed, kiosk=kiosk, variant=house_variant, use_gable=use_gable,
                        mansard=inner if mansard else None, style=style, top_of=top_of, top_flat=top_flat, rise=rise, fronts={})
    if use_gable:
        h.tval, h.roof_h, h.half_w, h.centre, h.nrm, h.d, h.long_e = tval, roof_h, half_w, centre, nrm, d, long_e
    return h


def add_mansard(roof_b, h, instances):
    """Steile Dachfläche zwischen Traufe und dem nach innen versetzten Umriss, Gauben über den Straßenwänden. Gibt die Höhe oben zurück."""
    low, high = h.eave + 0.05, h.eave + 0.05 + getattr(h, "mansard_rise", MANSARD_RISE)
    inset = getattr(h, "mansard_inset", MANSARD_INSET)      # beides nur bei Häusern mit Steckbrief (house_known.py)
    outer = h.part.exterior
    for piece in polygons(h.part.difference(h.mansard)):
        verts, idx = triangulate(piece)
        pos = np.array([world(x, y, low if outer.distance(Point(x, y)) < inset * 0.5 else high) for x, y in verts], np.float32)
        for t in idx.reshape(-1, 3):
            a, b, c = pos[t]
            n = np.cross(b - a, c - a)
            if np.linalg.norm(n) < 1e-6:
                continue
            if n[1] < 0:
                t, n = t[[0, 2, 1]], -n
            n = n / np.linalg.norm(n)
            side = np.array([-n[2], 0.0, n[0]])
            side = side / max(np.linalg.norm(side), 1e-6)
            roof_b.add(pos[t], [0, 1, 2], tuple(n), col=np.array([*h.roof_rgb, 1.0], np.float32),
                       uv=[(float(np.dot(pos[k], side)), float(pos[k][1])) for k in t])
    pts = list(outer.coords)[:-1]
    for k, _street in h.fronts.items():
        a, b = pts[k], pts[(k + 1) % len(pts)]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        if ln < 5.0:
            continue
        nx, ny = wall_normal(h.part, a, b, ln)
        count = int((ln - 2.0) // 2.9)
        for m in range(count):
            f = (m + 0.5) / count
            f = (1.0 + (ln - 2.0) * f) / ln
            x, y = a[0] + (b[0] - a[0]) * f - nx * 0.4, a[1] + (b[1] - a[1]) * f - ny * 0.4
            instances.append((fg.KIND["dormer"], x, low + 0.75, -y, math.atan2(nx, -ny), 1.0))
    return high


def build_buildings(data, skip_names, plan_only=False, without=None):
    """`plan_only`: nur Maße, Dach und Stil (BUILD_EXTRAS["houses"]). `without`: Nummern der Hausteile, die build_facades.py selbst baut;
    dann entstehen nur die Kacheln der übrigen Häuser als Rückgabe {(i, j): {Material: Bucket}}, ohne Dateien zu schreiben."""
    facade = Material("facade", (1, 1, 1, 1), roughness=0.9)
    roof_m = Material("roof", (1, 1, 1, 1), roughness=0.85)
    trim_m = Material("trim", (1, 1, 1, 1), roughness=0.9)
    tiles = {}
    footprints = []
    instances = []      # Fenster, Türen, Gauben: (Art, x, y, z, Drehung, Breitenfaktor)
    all_parts = []
    for it in data["buildings"]:
        if it.get("name") in skip_names:
            continue
        pl = to_poly(it)
        if not pl.is_empty and pl.area >= 4:
            all_parts.extend(polygons(pl))
    part_tree = STRtree(all_parts)

    def exposed(part, mx, my, nx, ny):
        """Wand mit freiem Blick nach außen (nicht an ein Nachbarhaus gebaut)."""
        probe = Point(mx + nx * 1.6, my + ny * 1.6)
        for k in part_tree.query(probe):
            if all_parts[k].contains(probe) and not all_parts[k].equals_exact(part, 1e-6):
                return False
        return True

    def bucket(i, j, mat):
        return tiles.setdefault((i, j), {}).setdefault(mat.name, Bucket(mat))

    # Erster Durchgang: Maße, Dach und Stil je Haus und welche Wand an welcher Straße liegt; dann die Läden der Soll-Liste auf die
    # Straßenwände verteilen (houses.py). Zweiter Durchgang: die Geometrie.
    stats = {"gable": 0, "flat": 0, "mansard": 0}
    houses = Houses(all_parts, data["roads"])
    plans, front_walls = [], []
    for index, item in enumerate(data["buildings"]):
        if item.get("name") in skip_names:
            continue
        poly = to_poly(item)
        if poly.is_empty or poly.area < 4:
            continue
        for part in polygons(poly):
            h = plan_house(item, part, index, houses, len(plans))
            pts = list(part.exterior.coords)[:-1]
            if h.use_gable:
                pts = insert_crossings(pts, h.tval)
            for k in range(len(pts)):
                a, b = pts[k], pts[(k + 1) % len(pts)]
                ln = math.hypot(b[0] - a[0], b[1] - a[1])
                if ln < 1.8:
                    continue
                n = wall_normal(part, a, b, ln)
                mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                if not exposed(part, *mid, *n):
                    continue
                hit = houses.street_of(mid, n)
                if hit is not None:
                    h.fronts[k] = hit[0]
                    front_walls.append(((len(plans), k), a, b, hit[0], len(plans)))
            footprints.append(home_yard.footprint(part, list(map(float, np.round(np.asarray(part.exterior.coords)[:-1].flatten(), 2)))))
            plans.append(h)
    # Welcher Laden an welcher Wand steht, rechnet shop_walls.py (Auftrag 56, Teil 2): Unter den fertigen Ladenfronten gibt es keine
    # Schaufenster, Türen und Kleinteile aus dem Fassadenbausatz. `cover`: Wand -> [(von, bis)] in Metern.
    shop_slots, cover = shop_walls.plan(houses, [w for w in front_walls if not home_yard.is_removed(plans[w[0][0]].part)], [h.eave for h in plans])
    BUILD_EXTRAS["slots"] = shop_slots
    BUILD_EXTRAS["doors"] = shop_walls.door_list(shop_slots)
    BUILD_EXTRAS["eaves"] = [(h.floors, h.eave) for h in plans]
    BUILD_EXTRAS["houses"] = (houses, plans, cover, exposed)       # für die neuen Fassaden (build_facades.py, Auftrag 61)
    if plan_only:
        return []
    print(f"  {len(plans)} Hausteile, {len(front_walls)} Straßenwände")
    for number, h in enumerate(plans):
        if True:
            item, part, index, floors, eave = h.item, h.part, h.index, h.floors, h.eave
            cx, cy, rng, kind, area = h.cx, h.cy, h.rng, h.kind, h.area
            wall_rgb, roof_rgb, seed, kiosk, house_variant = h.wall_rgb, h.roof_rgb, h.seed, h.kiosk, h.variant
            use_gable, mansard, style = h.use_gable, h.mansard, h.style
            top_of, top_flat, rise = h.top_of, h.top_flat, h.rise
            if use_gable:
                tval, roof_h, half_w, centre, nrm, d, long_e = h.tval, h.roof_h, h.half_w, h.centre, h.nrm, h.d, h.long_e

            i, j = tile_of(cx, cy)
            # Auftrag 56 (`wohnung`): Baulücke und Hof. Alles wird gerechnet (gleiche Würfe), aber nicht in die Karte geschrieben.
            gone = home_yard.is_removed(part) or (without is not None and number in without)
            kept_instances = len(instances)
            if gone:
                i, j = "gone", 0
            wall_b = bucket(i, j, facade)
            roof_b = bucket(i, j, roof_m)

            rings = [list(part.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in part.interiors]
            for ri, pts in enumerate(rings):
                if use_gable:
                    pts = insert_crossings(pts, tval)
                n = len(pts)
                u = 0.0   # je Wandstück von 0 an: der Shader rastert Fenster je Wandstück
                for k in range(n):
                    p, q = pts[k], pts[(k + 1) % n]
                    dx, dy = q[0] - p[0], q[1] - p[1]
                    ln = math.hypot(dx, dy)
                    if ln < 0.05:
                        continue
                    nx, ny = dy / ln, -dx / ln  # für den Außenring (gegen den Uhrzeigersinn) nach außen
                    if ri == 0 and not part.exterior.is_ccw:
                        nx, ny = -nx, -ny
                    if ri > 0 and part.interiors[ri - 1].is_ccw:
                        nx, ny = -nx, -ny
                    if ri > 0 and not part.interiors[ri - 1].is_ccw:
                        nx, ny = nx, ny
                    # Innenringe: nach außen heißt in den Hof hinein, also zum Loch hin (vom Gebäude weg)
                    if ri > 0:
                        # Loch: Normale vom Körper weg = ins Loch
                        mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
                        if part.contains(Point(mx + nx * 0.05, my + ny * 0.05)):
                            nx, ny = -nx, -ny
                    else:
                        mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
                        if part.contains(Point(mx + nx * 0.05, my + ny * 0.05)):
                            nx, ny = -nx, -ny
                    tp, tq = top_of(p), top_of(q)
                    verts = [world(p[0], p[1], 0.0), world(q[0], q[1], 0.0), world(q[0], q[1], tq),
                             world(p[0], p[1], tp)]
                    n3 = (nx, 0.0, -ny)
                    tri = [0, 1, 2, 0, 2, 3]
                    a, b, c = (np.array(verts[t]) for t in tri[:3])
                    if np.dot(np.cross(b - a, c - a), n3) < 0:
                        tri = [0, 2, 1, 0, 3, 2]
                    col = np.array([*wall_rgb, min(eave / 32.0, 1.0)], np.float32)
                    # Wände mit Laden malt der Shader wie eine gewöhnliche Hauswand; die Front davor bringt alles mit.
                    street = h.fronts.get(k) if ri == 0 else None
                    fronts_here = cover.get((number, k), []) if ri == 0 else []
                    seed = wall_seed(h.seed, False)
                    wall_b.add(verts, tri, n3, col=col,
                               uv=[(u, 0), (u + ln, 0), (u + ln, tq), (u, tp)],
                               uv2=[(style + seed, round(ln, 3))] * 4)
                    # Echte Geometrie nur an freien Außenwänden
                    if ri == 0 and ln >= 1.8 and (street is not None or exposed(part, (p[0] + q[0]) / 2, (p[1] + q[1]) / 2, nx, ny)):
                        out_g = (nx, -ny)
                        ux_, uy_ = (q[0] - p[0]) / ln, (q[1] - p[1]) / ln
                        along = lambda f: (f[1] - p[0]) * ux_ + (-f[3] - p[1]) * uy_
                        found, _ = fg.wall_instances(p, q, round(ln, 3), out_g, seed, eave, house_variant, kiosk, bands=style in BAND_STYLES)
                        found = [f for f in found if f[2] > 0.0 or not any(a_ - 0.75 < along(f) < b_ + 0.75 for a_, b_ in fronts_here)]
                        if street is not None and style != CHURCH:
                            instances.extend(found)      # Hofwände und Seiten malt der Shader, ohne eigene Rahmen
                            ground = [f for f in found if f[2] == 0.0]
                            for f in ground:             # Haustüren für die Türzonen (zones.py); Ladentüren stehen schon in der Liste
                                if f[0] in (fg.KIND["door_a"], fg.KIND["door_b"]):
                                    BUILD_EXTRAS["doors"].append([round(f[1], 2), round(-f[3], 2), round(nx, 3), round(ny, 3)])
                            for t0, t1 in shop_walls.free_spans(fronts_here, ln):        # Kleinteile nur neben den Ladenfronten
                                here = [f for f in ground if t0 <= along(f) < t1]
                                BUILD_EXTRAS["walls"].append({
                                    "p": (round(p[0] + ux_ * t0, 2), round(p[1] + uy_ * t0, 2)),
                                    "q": (round(p[0] + ux_ * t1, 2), round(p[1] + uy_ * t1, 2)), "n": (nx, ny),
                                    "shop": False, "kind": None, "kiosk": bool(kiosk),
                                    "door": [round(along(f) - t0, 2) for f in here if f[0] in (fg.KIND["door_a"], fg.KIND["door_b"])],
                                    "windows": [round(along(f) - t0, 2) for f in here if f[0] in (fg.KIND["win_gr_w"], fg.KIND["win_gr_d"])]})
                        par = False
                        if use_gable:
                            par = abs((q[0] - p[0]) * d[0] + (q[1] - p[1]) * d[1]) / ln > 0.9
                        if ln >= 3.0 and (street is not None or ln >= 6.0) and (par or not use_gable):
                            for c_, sz_, yaw_, col_ in fg.trim_boxes(None, p, q, ln, out_g, eave, wall_rgb, par or mansard is not None,
                                                                     not use_gable and mansard is None):
                                tb = Soup()
                                tb.box(trim_m, c_, sz_, yaw=yaw_, color=col_, skip=("-y",))
                                for pr in tb.primitives():
                                    trim_b = bucket(i, j, trim_m)
                                    trim_b.add(pr.position, pr.index, pr.normal, col=pr.color)

            # Dach
            if use_gable:
                for sign in (1, -1):
                    half = Polygon(part.exterior, [r for r in part.interiors])
                    # Hälfte entlang der Firstlinie: halber Raum t >= 0 bzw. t <= 0
                    big = 400.0
                    along = np.array(d)
                    quad = [centre + along * big + nrm * 0, centre - along * big + nrm * 0,
                            centre - along * big + nrm * sign * big, centre + along * big + nrm * sign * big]
                    for piece in polygons(half.intersection(Polygon([tuple(q) for q in quad]))):
                        verts, idx = triangulate(piece)
                        pos = np.array([world(x, y, eave + roof_h((x, y)) + 0.02) for x, y in verts], np.float32)
                        tri = idx.reshape(-1, 3)
                        a_, b_, c_ = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
                        # Normale aus der Fläche (nach oben)
                        nn = np.cross(b_ - a_, c_ - a_)
                        flip = nn[:, 1] < 0
                        tri[flip] = tri[flip][:, [0, 2, 1]]
                        cos_s = half_w / math.hypot(half_w, rise)
                        slope_n = np.array([nrm[0] * sign * rise, half_w, -nrm[1] * sign * rise], np.float32)
                        slope_n /= np.linalg.norm(slope_n)
                        uvs = []
                        for x, y in verts:
                            along_d = (x - centre[0]) * d[0] + (y - centre[1]) * d[1]
                            uvs.append((along_d, abs(tval((x, y))) / cos_s))
                        roof_b.add(pos, tri, slope_n, col=np.array([*roof_rgb, 1.0], np.float32), uv=uvs)
                stats["gable"] += 1
                long_len = float(np.linalg.norm(long_e))
                if floors >= 3 and long_len >= 7.0 and half_w >= 3.0 and not kiosk:
                    cnt = min(int((long_len - 3.0) // 3.4), 5)
                    sign = 1 if rng.random() < 0.5 else -1
                    tf = half_w * 0.5
                    for n_ in range(cnt):
                        sdist = -long_len / 2 + (long_len / (cnt + 1)) * (n_ + 1)
                        pxy = centre + d * sdist + nrm * sign * tf
                        if part.contains(Point(float(pxy[0]), float(pxy[1]))) and rng.random() < 0.85:
                            out_x, out_z = float(nrm[0] * sign), float(-nrm[1] * sign)
                            instances.append((fg.KIND["dormer"], float(pxy[0]), eave + rise * 0.5, float(-pxy[1]),
                                              math.atan2(out_x, out_z), 1.0))
            else:
                if mansard is not None:
                    top_flat = add_mansard(roof_b, h, instances)
                for piece in polygons(part if mansard is None else mansard):
                    verts, idx = triangulate(piece)
                    pos = np.array([world(x, y, top_flat) for x, y in verts], np.float32)
                    tri = idx.reshape(-1, 3)
                    a_, b_, c_ = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
                    flip = np.cross(b_ - a_, c_ - a_)[:, 1] < 0
                    tri[flip] = tri[flip][:, [0, 2, 1]]
                    roof_b.add(pos, tri, (0, 1, 0), col=np.array([*(roof_rgb * 0.8), 0.0], np.float32),
                               uv=[(x, y) for x, y in verts])
                stats["flat" if mansard is None else "mansard"] += 1
            if gone:
                del instances[kept_instances:]

    nodes = []
    tiles.pop(("gone", 0), None)
    if without is not None:
        return tiles
    for (i, j), mats in sorted(tiles.items()):
        prims = [b.primitive() for b in mats.values()]
        nodes.append(Node(f"b_{i}_{j}", [p for p in prims if p]))
    arr = np.asarray(instances, np.float32).reshape(-1, 6)
    (OUT_DATA / "facade_instances.bin").write_bytes(arr.tobytes())
    fg.write_kit(Writer, OUT_ASSETS / "facade_kit.glb")
    print(f"  Fassadenteile: {len(arr)} Instanzen")
    size = Writer().write(OUT_ASSETS / "buildings.glb", nodes, separate="all")
    print(f"  buildings.glb {size / 1024:.0f} KB, {len(footprints)} Häuser, {stats}")
    return footprints


# --- Begehbare Fläche ----------------------------------------------------------------------------------------------

def build_walkable(walk, buildings_union, blocked, min_part=0.0):
    area = walk.difference(buildings_union.buffer(0.35)).difference(blocked).buffer(-0.01).buffer(0.01)
    if min_part > 0.0:
        area = unary_union([p for p in polygons(area) if p.area >= min_part]).simplify(0.08)
    mat = Material("walkable", (1, 1, 1, 1))
    b = Bucket(mat)
    flat_top(b, area, CURB)
    prim = b.primitive()
    size = Writer().write(OUT_ASSETS / "walkable.glb", [Node("walkable", [prim])])
    print(f"  walkable.glb {size / 1024:.0f} KB")
    return area


# --- Platzierung ---------------------------------------------------------------------------------------------------

PARK_CURB_GAP = 0.22
CAR_MODELS = [("klein", 0.28), ("kombi", 0.24), ("limousine", 0.12), ("suv", 0.16), ("van", 0.1), ("taxi", 0.03)]
# Lacke wie im Browser-Spiel (cars.ts PAINTS): viel Grau, Schwarz, Weiß und Silber, dazu ein paar Farben (sRGB).
CAR_PAINT_HEX = [0xb9bcc0, 0x1d1f23, 0xe6e6e2, 0x24344e, 0x7a1f1f, 0x565a60, 0x2f4a3a, 0x8a8f96, 0xc7b68a, 0x3a3f46,
                 0x15171a, 0xd8d8d4, 0x5a2430, 0x2a5a8a]
CAR_PAINTS = [(round(((h >> 16) & 255) / 255, 3), round(((h >> 8) & 255) / 255, 3), round((h & 255) / 255, 3))
              for h in CAR_PAINT_HEX]


def parking_sides(road):
    """Auf welchen Seiten (+1 rechts, -1 links) einer Straße Autos längs parken (Regel wie roadSpace.ts: Fahrbahn minus
    Parkstreifen muss für den Verkehr reichen)."""
    if road["class"] not in ("secondary", "tertiary", "residential", "living_street") or road["width"] < 5.5:
        return []
    need = 0 if road["class"] == "living_street" else (3.1 if road.get("oneway") else 5.2)
    depth = PARK_CURB_GAP + 2.0
    return street_known.lane_sides(road, road["width"] - 2 * depth >= need, road["width"] - depth >= need)      # kartiert schlägt die Regel (Auftrag 66)


def tidy_up(placement, track, carriage, walls):
    """Reste, die die Regeln beim Aufstellen nicht sehen: Parker aufeinander (Straßenecken) oder im Gleis, Bäume auf der Fahrbahn
    (Lage aus den Kartendaten), Bänke an einer Hausecke, die nicht von der Wand wegschauen."""
    kept, rects = [], []
    for c in placement["cars"]:
        rect = car_rect(c)
        if rect.intersects(track) or any(rect.intersects(o) for o in rects if o.distance(rect) < 0.01):
            continue
        kept.append(c)
        rects.append(rect)
    trunks = STRtree([Point(t["x"], t["y"]) for t in placement["trees"]])
    placement["props"] = [p for p in placement["props"] if p["model"] in ("lantern", "drain", "manhole")
                          or not len(trunks.query(Point(p["x"], p["y"]).buffer(0.95), predicate="intersects"))]
    poles = STRtree([Point(p["x"], p["y"]) for p in placement["props"] if p["model"] == "lantern"])
    placement["props"] = [p for p in placement["props"] if p["model"] != "bikestand"
                          or not len(poles.query(Point(p["x"], p["y"]).buffer(0.75), predicate="intersects"))]
    trees = [t for t in placement["trees"] if not carriage.intersects(Point(t["x"], t["y"]).buffer(0.4))]

    def bench_ok(p):
        if p["model"] != "bench":
            return True
        pt = Point(p["x"], p["y"])
        if walls.distance(pt) >= 1.2:
            return True
        q = nearest_points(walls, pt)[0]
        nl = math.hypot(pt.x - q.x, pt.y - q.y) or 1.0
        return ((pt.x - q.x) * math.cos(p["yaw"]) + (pt.y - q.y) * math.sin(p["yaw"])) / nl >= 0.97
    props = [p for p in placement["props"] if bench_ok(p)]
    print(f"  Aufgeräumt: {len(placement['cars']) - len(kept)} Autos, {len(placement['trees']) - len(trees)} Bäume, "
          f"{len(placement['props']) - len(props)} Bänke")
    placement["cars"], placement["trees"], placement["props"] = kept, trees, props


def build_placement(data, plaza, walk, walkable, building_polys, tree_rng, stops):
    rng = random.Random(7)
    paint_rng = random.Random(4711)   # eigener Strom: neue Farben verschieben die Lage der Autos nicht
    roads = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"]]
    all_lines = STRtree([l for _, l in roads])
    bounds = BOUNDS.buffer(-2, join_style="mitre")
    size_factor = BOUNDS.area / (440.0 * 440.0)      # Stückzahlen je Fläche, geeicht am ersten Ausschnitt
    walk_lamp, walk_item, walk_tree = walkable.buffer(-0.2), walkable.buffer(-0.4), walkable.buffer(0.2)
    for g_ in (walk_lamp, walk_item, walk_tree):
        shapely.prepare(g_)
    buildings_u = unary_union(building_polys)
    btree = STRtree(building_polys)
    ax_, ay_, ang = plaza["axis"]["x"], plaza["axis"]["y"], math.radians(plaza["axis"]["angle_deg"])

    def at(s, t):
        return (ax_ + math.sin(ang) * s + math.cos(ang) * t, ay_ - math.cos(ang) * s + math.sin(ang) * t)

    placement = {"cars": [], "props": [], "trees": []}
    rails = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    rail_zone = unary_union([r.buffer(3.2) for r in rails])

    def lane_gap(x, y):
        """Abstand zur nächsten Fahrbahnkante (negativ: auf der Fahrbahn)."""
        p = Point(x, y)
        near = [roads[k] for k in all_lines.query(p.buffer(12.0)) if roads[k][0]["class"] in VEHICLE_CLASSES]
        return min((ln.distance(p) - r["width"] / 2 for r, ln in near), default=9.0)

    # Parkende Autos entlang der Straßen mit Parkstreifen. yaw ist die Fahrtrichtung in Daten-Koordinaten (Radiant).
    def car_ok(x, y):
        if not bounds.contains(Point(x, y)):
            return False
        if rail_zone.contains(Point(x, y)):
            return False
        if any(building_polys[k].distance(Point(x, y)) < 1.4 for k in btree.query(Point(x, y).buffer(2.5))):
            return False
        return True

    for road, line in roads:
        if road["class"] not in ("secondary", "tertiary", "residential", "living_street"):
            continue
        if road["width"] < 5.5 or line.length < 24:
            continue
        for side in parking_sides(road):
            d = 9.0 + rng.uniform(0, 2)
            while d < line.length - 9.0:
                a = line.interpolate(d)
                b = line.interpolate(min(d + 0.5, line.length))
                ln = math.hypot(b.x - a.x, b.y - a.y)
                if ln < 0.01:
                    d += 5
                    continue
                ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
                lateral = side * (road["width"] / 2 - PARK_CURB_GAP - 0.92)
                x, y = a.x + uy * lateral, a.y - ux * lateral
                name = rng.choices([m for m, _ in CAR_MODELS], [w for _, w in CAR_MODELS])[0]
                length = {"klein": 3.9, "kombi": 4.65, "limousine": 4.7, "suv": 4.5, "van": 5.4, "taxi": 4.7}[name]
                too_close_road = any(k for k in all_lines.query(Point(x, y).buffer(8.5))
                                     if roads[k][1] is not line and roads[k][0]["class"] != "rail"
                                     and roads[k][0]["class"] in ("primary", "secondary", "tertiary", "residential",
                                                                  "living_street", "service")
                                     and roads[k][1].distance(Point(x, y)) < 6.0)
                if rng.random() < 0.62 and car_ok(x, y) and not too_close_road:
                    heading = math.atan2(uy, ux) if side > 0 else math.atan2(-uy, -ux)
                    heading += rng.uniform(-0.02, 0.02)
                    placement["cars"].append({"model": name, "x": round(x, 2), "y": round(y, 2),
                                              "yaw": round(heading, 3), "paint": list(paint_rng.choice(CAR_PAINTS))})
                d += length + rng.uniform(0.7, 1.6)

    # Laternen entlang der Straßen auf dem Gehweg.
    lamp_points = []
    for x, y, _, _ in street_known.things("laterne"):                  # zuerst die wirklich kartierten, die Regel füllt nur die Lücken
        spot = street_dress.beside(roads, x, y, 0.55, walk_lamp)
        if spot and bounds.contains(Point(spot[0], spot[1])) and all(math.hypot(spot[0] - a, spot[1] - b) > 9 for a, b in lamp_points):
            lamp_points.append(spot[:2])
            placement["props"].append({"model": "lantern", "x": round(spot[0], 2), "y": round(spot[1], 2), "yaw": round(math.atan2(-spot[3], -spot[2]), 3)})
    known_lamps = len(lamp_points)
    for road, line in roads:
        if road["class"] not in ("primary", "secondary", "tertiary", "residential", "living_street"):
            continue
        step = 26.0 if road["class"] in ("primary", "secondary") else 30.0
        d = 6.0 + rng.uniform(0, 8)
        flip = 1
        while d < line.length - 3:
            a = line.interpolate(d)
            b = line.interpolate(min(d + 0.5, line.length))
            ln = math.hypot(b.x - a.x, b.y - a.y)
            if ln > 0.01:
                ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
                off = road["width"] / 2 + 0.55
                for s in (flip, -flip) if road["class"] in ("primary", "secondary") else (flip,):
                    x, y = a.x + uy * off * s, a.y - ux * off * s
                    p = Point(x, y)
                    if walk_lamp.contains(p) and bounds.contains(p) \
                            and all(math.hypot(x - lx, y - ly) > 14 for lx, ly in lamp_points):
                        lamp_points.append((x, y))
                        placement["props"].append({"model": "lantern", "x": round(x, 2), "y": round(y, 2),
                                                   "yaw": round(math.atan2(ux * s, -uy * s), 3)})      # zur Straße
                flip = -flip
            d += step

    print(f"  Laternen: {known_lamps} an kartierter Stelle, {len(lamp_points) - known_lamps} nach Regel")
    # Platz: Bänke, Mülleimer, Kübel, Fahrradbügel, Poller, Laternen aus den Plänen des Browser-Spiels.
    for s, t in plaza["bins"]:
        x, y = at(s, t)
        placement["props"].append({"model": "litter", "x": round(x, 2), "y": round(y, 2), "yaw": 0})
    for row in plaza["bike_rows"]:
        model = "bikestand" if row in plaza["bike_rows"] else "bollard"
        (s0, t0), (s1, t1) = row["from"], row["to"]
        n = max(1, int(round(math.hypot(s1 - s0, t1 - t0) / row["step"])))
        for k in range(n + 1):
            f = k / n
            x, y = at(s0 + (s1 - s0) * f, t0 + (t1 - t0) * f)
            placement["props"].append({"model": model, "x": round(x, 2), "y": round(y, 2),
                                       "yaw": round(ang + math.pi / 2 if model == "bikestand" else 0, 3)})
    for s, t in plaza["lamps"]:
        x, y = at(s, t)
        if not walk_lamp.contains(Point(x, y)):
            continue
        tx, ty = at(s, 0.0)
        placement["props"].append({"model": "lantern", "x": round(x, 2), "y": round(y, 2), "yaw": round(math.atan2(ty - y, tx - x), 3)})
        lamp_points.append((x, y))
    # Poller: am Rand zum Kreisel alle 3 m, an der Severinstraße beidseitig am Fahrbahnrand
    cx, cy = square.ISLAND
    for k in range(120):
        t = 2 * math.pi * k / 120 * 2.6 / 2.4
        if t > 2 * math.pi:
            break
        for r in (22.9, 23.5, 24.3):
            x, y = cx + math.cos(t) * r, cy + math.sin(t) * r
            if walk_item.contains(Point(x, y)) and 0.35 < math.sin(t) and lane_gap(x, y) > 0.35:
                placement["props"].append({"model": "bollard", "x": round(x, 2), "y": round(y, 2), "yaw": 0})
                break
    severin = [ln for r, ln in roads if r.get("name") == "Severinstraße"]
    for line in severin:
        for side, step in ((1, 5.0), (-1, 7.5)):
            for d in np.arange(2.5, line.length - 1.0, step):
                a, b = line.interpolate(d), line.interpolate(min(d + 0.5, line.length))
                ln = math.hypot(b.x - a.x, b.y - a.y) or 1.0
                off = (SEVERIN_HALF + 0.45) * side
                x, y = a.x - (b.y - a.y) / ln * off, a.y + (b.x - a.x) / ln * off
                if y > 122 and walk_item.contains(Point(x, y)):
                    placement["props"].append({"model": "bollard", "x": round(x, 2), "y": round(y, 2), "yaw": 0})
    # Taxistand
    t_line, t_s, t_width = taxi_lane(data)
    for k in range(TAXI_RANK):
        a, b = t_line.interpolate(t_s + 3.6 + k * 5.5), t_line.interpolate(t_s + 4.1 + k * 5.5)
        ln = math.hypot(b.x - a.x, b.y - a.y)
        ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
        lat = t_width / 2 + 1.02
        placement["cars"].append({**placement["cars"][0], "model": "taxi", "bay": True, "x": round(a.x + uy * lat, 2), "y": round(a.y - ux * lat, 2),
                                  "yaw": round(math.atan2(uy, ux), 3)})

    # Parkbuchten (Auftrag 65): Autos, dazwischen Bäume und Laternen auf den Inseln
    bays = BUILD_EXTRAS["bays"]
    placement["cars"] += bays["cars"]
    bay_trees, bay_lamps = street_dress.isle_things(bays["isles"], lambda name: (0, 3, 7, 0, 3)[sum(map(ord, name)) % 5])
    bay_trees = [t for t in bay_trees if walk_tree.contains(Point(t["x"], t["y"])) and all(math.hypot(t["x"] - a, t["y"] - b) > 5.0 for a, b in lamp_points)]
    for p in bay_lamps:
        if walk_lamp.contains(Point(p["x"], p["y"])) and all(math.hypot(p["x"] - a, p["y"] - b) > 14 for a, b in lamp_points):
            lamp_points.append((p["x"], p["y"]))
            placement["props"].append(p)

    # Verteilte Kleinigkeiten auf dem Gehweg nahe Straßen: Mülleimer, Poller, Hydranten, Briefkästen, Bänke.
    extras = [("litter", 14, 0.5), ("bin240", 6, 0.4), ("hydrant", 6, 0.4), ("mailbox", 3, 0.4),
              ("glasscont", 2, 1.5), ("bikestand", 10, 0.6)]
    placed = []
    for model, count, wall_gap in extras:
        tries = 0
        n = 0
        while n < round(count * size_factor) and tries < 4000 * size_factor:
            tries += 1
            road, line = rng.choice(roads)
            if road["class"] not in ("secondary", "primary", "tertiary", "residential", "living_street"):
                continue
            d = rng.uniform(2, max(2.1, line.length - 2))
            a = line.interpolate(d)
            b = line.interpolate(min(d + 0.5, line.length))
            ln = math.hypot(b.x - a.x, b.y - a.y)
            if ln < 0.01:
                continue
            ux, uy = (b.x - a.x) / ln, (b.y - a.y) / ln
            s = rng.choice([-1, 1])
            off = road["width"] / 2 + 1.0
            x, y = a.x + uy * off * s, a.y - ux * off * s
            p = Point(x, y)
            if not walk_item.contains(p) or not bounds.contains(p):
                continue
            if any(math.hypot(x - qx, y - qy) < 6 for qx, qy in placed) or any(math.hypot(x - qx, y - qy) < 1.2 for qx, qy in lamp_points):
                continue
            if any(building_polys[k].distance(p) < 0.9 for k in btree.query(p.buffer(1.2))):
                continue
            placed.append((x, y))
            placement["props"].append({"model": model, "x": round(x, 2), "y": round(y, 2),
                                       "yaw": round(math.atan2(uy * s * -1, ux * s * -1) + (math.pi if model == "bench" else 0), 3)})
            n += 1

    # Bäume aus den Kartendaten.
    tr = data["trees"]
    planes = set(plane_trees(data, plaza))
    bay = taxi_bay(data)
    ring_north = LineString([(-44.0, -78.5), (-75.4, -58.4), (-118.6, -29.8), (-159.7, -1.9), (-199.7, 31.7)])
    for k in range(0, len(tr), 2):
        x, y = tr[k], tr[k + 1]
        kind = tree_rng.randrange(5)
        tall = round(tree_rng.uniform(8.0, 14.0), 2)
        if (x, y) in planes:
            kind, tall = (2, 5)[k // 2 % 2], round(13.0 + tall * 0.25, 2)                       # Platanen am Platz
        elif ring_north.distance(Point(x, y)) < 16 and (x + 100) * 0.55 + (y + 42) * 0.83 > 0:
            kind, tall = 1, round(11.0 + tall * 0.45, 2)                       # Säulenpappeln am Karolingerring, Nordseite
        elif bay.distance(Point(x, y)) < 0.8:
            x, y = round(x - 0.565 * 2.9, 2), round(y - 0.825 * 2.9, 2)         # hinter die Taxis
        elif box(*CHURCH_SQUARE).contains(Point(x, y)):
            kind = 0                                                            # Linden am Severinskirchplatz
        p = Point(x, y)
        if not bounds.contains(p):
            continue
        if any(building_polys[m].distance(p) < 1.5 for m in btree.query(p.buffer(2.5))):
            continue
        if not walk_tree.contains(p):
            continue
        if any(math.hypot(x - lx, y - ly) < 2.2 for lx, ly in lamp_points):
            continue
        # Höhe in Metern (8 bis 14 m, Stadtbäume); world_builder rechnet daraus den Maßstab je Art.
        placement["trees"].append({"x": x, "y": y, "variant": kind,
                                   "height": tall,
                                   "yaw": round(tree_rng.uniform(0, 6.283), 2)})

    placement["trees"] += [t for t in BUILD_EXTRAS["verge_trees"] if all(math.hypot(t["x"] - a, t["y"] - b) > 2.6 for a, b in lamp_points)
                           and all(math.hypot(t["x"] - o["x"], t["y"] - o["y"]) > 5.0 for o in placement["trees"])]
    placement["trees"] += [t for t in bay_trees if all(math.hypot(t["x"] - o["x"], t["y"] - o["y"]) > 5.5 for o in placement["trees"])]
    extra = more_trees(data, roads, buildings_u, walk, [(t["x"], t["y"]) for t in placement["trees"]], lamp_points)
    placement["trees"] += extra
    # Bäume nicht im Turm der Bottmühle und nicht direkt davor
    placement["trees"] = [t for t in placement["trees"] if math.hypot(t["x"] - 244.0, t["y"] - 102.0) > 19.0]
    riverside.place(placement, data, AREA, walkable, building_polys, lamp_points)
    # Säulenpappeln nur, wo sie geplant sind (Karolingerring Nordseite); an Straßen mischen sich Robinien und junge Bäume darunter
    vary = random.Random(77)
    for t in placement["trees"]:
        pick, short = vary.random(), vary.uniform(4.6, 6.2)
        at_ring = ring_north.distance(Point(t["x"], t["y"])) < 17
        if t["variant"] == 1 and not at_ring:
            t["variant"] = 7
        if t["variant"] not in (2, 5) and not at_ring and pick < 0.14:
            t["variant"], t["height"] = YOUNG, round(short, 2)
    print(f"  Bäume: {len(placement['trees'])}, davon {len(extra)} in Grünanlagen und Alleen ergänzt")

    # Laternen nicht in Baumkronen (Lichtkegel und Mast): zu nahe Laternen entfallen.
    def crown(t):
        return 2.2 + 0.12 * (t["height"] - 8.0)
    placement["props"] = [p for p in placement["props"] if p["model"] != "lantern" or not any(
        math.hypot(p["x"] - t["x"], p["y"] - t["y"]) < crown(t) for t in placement["trees"])]
    lamp_points = [(p["x"], p["y"]) for p in placement["props"] if p["model"] == "lantern"]
    # Bänke und Kübel nicht auf Laternen, Bäumen oder Masten der Haltestelle.
    placement["props"] = [p for p in placement["props"] if not (
        p["model"] == "bench" and (any(math.hypot(p["x"] - lx, p["y"] - ly) < 1.1 for lx, ly in lamp_points)
                                   or any(math.hypot(p["x"] - t["x"], p["y"] - t["y"]) < 1.3 for t in placement["trees"])))]

    # Nichts im Umriss der Bahn (1,535 m von der Achse) und nicht näher als 0,35 m daneben.
    placement["props"] = [p for p in placement["props"] if all(r.distance(Point(p["x"], p["y"])) > 1.535 + 0.35 + (0.8 if p["model"] == "glasscont" else 0.0)
                                                              for r in rails)]

    # Tram als Kulisse: am Halt auf dem ersten langen Gleis, die Mitte des Zugs am Haltepunkt (Spitze vorn, Zug dahinter).
    # Die Bahn steht in der Mitte des Bahnsteigs auf dem Gleis (Ursprung des vorderen Wagens vor der Mitte des Zugs).
    stop_line = long_rails(data["roads"])[0]
    head_s = stop_span(stop_line)[2] + (TRAM_REAR - TRAM_FRONT) / 2
    a = stop_line.interpolate(head_s)
    b = stop_line.interpolate(head_s + 1.0)
    placement["tram"] = {"x": round(a.x, 2), "y": round(a.y, 2), "yaw": round(math.atan2(b.y - a.y, b.x - a.x), 3)}
    # Bus als Kulisse: steht an der Bonner Straße auf der Fahrbahn. Sein Netz liegt mit dem Ursprung in der Mitte (12,08 x 3,12 m
    # mit Spiegeln); die Lage wird so gesucht, dass das Rechteck samt Rinne (0,5 m) nicht auf dem Gehweg liegt, nicht im Gleis
    # und von keiner Laterne, keinem Baum und keinem Ding berührt wird. Autos darunter fallen weg.
    placement.pop("bus", None)
    bus_len, bus_wid = BUS_SIZE
    bus_blockers = [Point(p["x"], p["y"]).buffer(POLES.get(p["model"], FURN_RADIUS.get(p["model"], 0.4)) + 0.3)
                    for p in placement["props"] if p["model"] not in ("manhole", "drain")]
    bus_blockers += [Point(t["x"], t["y"]).buffer(0.8) for t in placement["trees"]]
    bus_avoid = unary_union([walk.buffer(0.5), unary_union([r.buffer(BED_HALF + 0.4, cap_style="flat") for r in rails])]
                            + bus_blockers)
    for road, line in roads:
        if road.get("name") != "Bonner Straße" or placement.get("bus"):
            continue
        for frac in (0.55, 0.45, 0.65, 0.35, 0.75, 0.25):
            p = line.interpolate(line.length * frac)
            q = line.interpolate(line.length * frac + 1)
            yaw = math.atan2(q.y - p.y, q.x - p.x)
            ux, uy = math.cos(yaw), math.sin(yaw)
            for lat in (road["width"] / 2 - 1.7, road["width"] / 2 - 2.1, road["width"] / 2 - 2.5, 0.8, 0.0):
                cx, cy = p.x + uy * lat, p.y - ux * lat
                rect = oriented_rect(cx, cy, ux, uy, bus_len + 0.4, bus_wid + 0.4)
                if not rect.intersects(bus_avoid):
                    placement["bus"] = {"x": round(cx, 2), "y": round(cy, 2), "yaw": round(yaw, 3)}
                    break
            if "bus" in placement:
                break
    if "bus" in placement:
        bus = placement["bus"]
        zone = oriented_rect(bus["x"], bus["y"], math.cos(bus["yaw"]), math.sin(bus["yaw"]), bus_len + 1.0, bus_wid + 1.0)
        placement["cars"] = [c for c in placement["cars"] if not zone.intersects(car_rect(c))]
    # Kleinkram: Fahrräder, Kübel, Außenbestuhlung, Stromkästen, Mülleimer, Wartehäuschen (eigene Regeln in clutter.py).
    zones = DoorZones(BUILD_EXTRAS["doors"])
    counts = place_clutter(placement, data["roads"], rails, walkable, building_polys, zones)
    print("  Kleinkram: " + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))
    # Grün: Grasbüschel, Büsche, Hecken, Efeu, dazu Gullydeckel auf der Fahrbahn (greenery.py).
    gcounts = place_greenery(placement, data["roads"], walkable, BOUNDS,
                             [to_poly(g) for g in data["green"]], building_polys)
    print("  Grün: " + ", ".join(f"{k} {v}" for k, v in sorted(gcounts.items())))
    # Straßen einrichten wie am Platz (Auftrag 65, street_dress.py): Fahrradbügel, Bänke, Schilder, Automaten, Poller an den Ecken
    road_u = unary_union([line.buffer(r["width"] / 2, cap_style="flat") for r, line in roads if r["class"] in VEHICLE_CLASSES]
                         + [r.buffer(BED_HALF, cap_style="flat") for r in rails] + bays["polys"])
    placement["_taken"] = stops["taken"]
    placement["_rails"] = unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails])
    dcounts = street_dress.dress(placement, data, walkable, zones, road_u, buildings_u, parking_sides)
    placement.pop("_taken"), placement.pop("_rails")
    print("  Straßen eingerichtet: " + ", ".join(f"{k} {v}" for k, v in sorted(dcounts.items())))
    # Regeln: nichts in Türzonen, der Gehweg bleibt neben jedem Ding mindestens 1,5 m frei (zones.py).
    carriage_u = unary_union([line.buffer(r["width"] / 2, cap_style="flat") for r, line in roads
                              if r["class"] in ("primary", "secondary", "tertiary", "residential", "living_street", "service")] + bays["polys"])
    roadside = carriage_u.union(unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails]))
    dropped = enforce(placement, zones, roadside, buildings_u, lambda m: POLES.get(m, FURN_RADIUS.get(m, 0.4)), CAR_SIZE)
    print("  Regeln (Türzone, Gehweg 1,5 m): entfernt " + ", ".join(f"{k} {v}" for k, v in dropped.items()))
    tidy_up(placement, unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails]), carriage_u, buildings_u)
    placement["doors"] = BUILD_EXTRAS["doors"]
    # Ladenfronten und Feinheiten an den Erdgeschossen (shopfront.py), nach den Regeln oben.
    shop_items, shop_counts = shop_place(BUILD_EXTRAS["walls"], zones, roadside, buildings_u, walk, placement["props"], placement["trees"])
    placement["shopfront"] = {"kinds": SHOP_KINDS, "movable": SHOP_MOVABLE,
                              "ground": {k: [v[1], v[2]] for k, v in SHOP_GROUND.items()},
                              "items": [[SHOP_KINDS.index(k), x, y, h, yaw] for k, x, y, h, yaw in shop_items]}
    print("  Ladenfronten: " + ", ".join(f"{k} {v}" for k, v in sorted(shop_counts.items())))
    placement["plaza"] = {"axis": plaza["axis"]}
    placement["spawn"] = {"x": round(at(34, 5)[0], 2), "y": round(at(34, 5)[1], 2),
                          "yaw_look_at": [round(at(0, 0)[0], 2), round(at(0, 0)[1], 2)]}
    placement["gate"] = dict(GATE)
    placement["gate"]["fill"] = [[round(v, 2) for xy in list(g.exterior.coords)[:-1] for v in xy] for g in BUILD_EXTRAS["burg"]["fill"]]
    placement["gate"]["fill_height"] = FILL_HEIGHT
    placement["gate"]["arch"] = [round(v, 2) for xy in list(BUILD_EXTRAS["burg"]["arch"].exterior.coords)[:-1] for v in xy]
    placement["gate"]["block"] = [[round(v, 2) for xy in list(g.exterior.coords)[:-1] for v in xy]
                                  for g in (BUILD_EXTRAS["burg"]["block"].geoms if hasattr(BUILD_EXTRAS["burg"]["block"], "geoms") else [BUILD_EXTRAS["burg"]["block"]])]
    # Kartenfläche in Godot-Koordinaten (x0, z0, x1, z1); `bounds` ist die größte halbe Kante (für alte Werkzeuge).
    placement["area"] = [AREA[0], -AREA[3], AREA[2], -AREA[1]]
    placement["bounds"] = max(abs(v) for v in AREA)
    placement["water"] = [[round(v, 2) for xy in list(p.exterior.coords)[:-1] for v in xy]
                          for p in (to_poly(w) for w in data["water"])]
    placement["stops"] = {"platforms": stops["platforms"], "wires": stops["wires"], "masts": stops["masts"],
                          "taken": stops["taken"], "solids": stops["solids"], "boards": stops["boards"], "names": stops["names"],
                          "aprons": stops["aprons"], "stairs": stops["stairs"], "displays": stops["displays"], "lamps": stops["lamps"]}
    return placement


def main():
    OUT_ASSETS.mkdir(parents=True, exist_ok=True)
    OUT_DATA.mkdir(parents=True, exist_ok=True)
    data = load_kiez()
    plaza = load_plaza()
    bounds = BOUNDS
    # Das kleine Gebäude am Kreisel ist der Glaspavillon der U-Bahn: kommt als eigenes Modell (square.py)
    data["buildings"] = [b for b in data["buildings"] if not to_poly(b).contains(Point(-4.5, -62.5))]
    axes = straighten_stop(data["roads"])
    print("Haltestelle: Gleise gerade gezogen, " + "; ".join(f"Mitte ({x}, {y}), Richtung {a} Grad" for x, y, a in axes))
    print("Boden")
    data["green"] += riverside.lawns(data, AREA, to_poly)          # Wiesenstreifen am Rhein
    # Grasstreifen und Baumreihen am Ufer (verges.py)
    strips, BUILD_EXTRAS["verge_trees"] = verges.verges(
        data, unary_union([to_poly(b) for b in data["blocks"]]).intersection(BOUNDS.buffer(-3, join_style="mitre")), unary_union([to_poly(b) for b in data["buildings"]]),
        unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(3.4) for r in data["roads"] if r["class"] == "rail"]
                    + [Point(s["at"]).buffer(46.0) for s in STOPS] + [Point(244.0, 102.0).buffer(22.0)]))
    data["green"] += strips
    walk, track = build_ground(data, plaza, bounds)
    print("Haltestelle")
    # Rampen und Stufen der Bahnsteige reichen auf den Gehweg, aber nie in ein Haus
    houses = unary_union([to_poly(b).buffer(0.3) for b in data["buildings"]])
    stop_nodes, stops = build_stops(data["roads"], walk.difference(houses), bounds)
    size = Writer().write(OUT_ASSETS / "stops.glb", stop_nodes, separate="all")
    print(f"  stops.glb {size / 1024:.0f} KB, Bahnsteige {len(stops['platforms'])}, Masten {len(stops['masts'])}")
    print("Haeuser")
    footprints = build_buildings(data, {"Severinstorburg"})
    building_polys = [to_poly(b) for b in data["buildings"] if b.get("name") != "Severinstorburg"]
    building_polys = [p for p in building_polys if not p.is_empty and p.area >= 4]
    build_far(data, building_polys)
    print("Begehbare Flaeche")
    blocked = unary_union([Polygon(list(zip(p[0::2], p[1::2]))).buffer(0.25) for p in stops["platforms"] + stops["aprons"]]
                          + [Point(x, y).buffer(r + 0.1) for x, y, r in stops["taken"]])
    # Platz und Wahrzeichen (square.py): eigene Modelle mit festen Körpern
    solids = []
    axis = plaza["axis"]["angle_deg"]
    bench_node, bench_blocks = square.build_benches(plane_trees(data, plaza), axis, solids)
    wall_green = [to_poly(g) for g in data["green"] if to_poly(g).contains(Point(-30.0, -1.0))][0]
    wall_node, wall_blocks = square.build_low_wall(wall_green, solids, unary_union(building_polys + [
        to_poly(b).buffer(0.6) for b in data["buildings"] if b.get("name") == "Severinstorburg"]))
    square_nodes = [square.build_pavilion(axis, solids), square.build_stairs(solids), bench_node, wall_node,
                    square.build_arc_lamp()] + square.build_landmarks(solids)
    size = Writer().write(OUT_ASSETS / "square.glb", square_nodes, separate="all")
    print(f"  square.glb {size / 1024:.0f} KB, {len(solids)} feste Körper")
    blocked = blocked.union(unary_union([square.stair_blocks(), square.pavilion_poly(axis).buffer(0.35)]
                                        + [b.buffer(0.2) for b in bench_blocks + wall_blocks]))
    # Severinstorburg: Grundriss der Daten plus Torbau sind nicht begehbar, nur die Durchfahrt (burg.py).
    burg_poly = [to_poly(b) for b in data["buildings"] if b.get("name") == "Severinstorburg"][0]
    burg = burg_geometry(GATE, burg_poly)
    BUILD_EXTRAS["burg"] = burg
    solid_burg = burg["block"].difference(burg["arch"])
    walkable = build_walkable(walk, unary_union(building_polys + [solid_burg]), blocked)
    print("Platzierung")
    placement = build_placement(data, plaza, walk, walkable, building_polys, random.Random(11), stops)
    placement["footprints"] = footprints
    placement["solids"] = [[r, round(y0, 2), round(h, 2)] for r, y0, h in solids]
    size = Writer().write(OUT_ASSETS.parent / "props" / "shopfront.glb", shop_models(), separate=True)
    print(f"  shopfront.glb {size / 1024:.0f} KB")
    placement["shop_slots"] = BUILD_EXTRAS["slots"]
    # Fassaden: Balkone, Schornsteine, Fallrohre (facade_extras.py), Geschosse wie in build_buildings.
    rail_lines = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    facade, fcounts = place_facade(data["buildings"], {"Severinstorburg"}, to_poly, polygons, walkable, data["roads"],
                                   rail_lines, building_polys, GROUND_FLOOR, FLOOR, BUILD_EXTRAS["eaves"])
    placement["facade"] = facade
    print("  Fassaden: " + ", ".join(f"{k} {v}" for k, v in sorted(fcounts.items())))
    # Rheinufer und Straßenschilder (riverside.py, street_signs.py)
    Writer().write(OUT_ASSETS / "shore.glb", riverside.build(data, AREA), separate="all")
    placement["barge"] = BUILD_EXTRAS["barge"]
    carriage = unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2, cap_style="flat")
                            for r in data["roads"] if r["class"] in VEHICLE_CLASSES])
    sign_posts = street_signs.write(data, walkable, carriage, building_polys, placement, rail_lines,
                                    Path(__file__).parent / "sign_fonts/condensed.woff2", OUT_ASSETS / "street_signs.png",
                                    OUT_ASSETS / "street_signs.glb", Writer())
    for x, y in sign_posts:
        placement["solids"].append([[x - 0.05, y - 0.05, x + 0.05, y - 0.05, x + 0.05, y + 0.05, x - 0.05, y + 0.05], CURB, 3.0])
    # Netz der Gehwege erst jetzt schreiben, damit die Baumstämme ausgespart sind
    trunks = [Point(t["x"], t["y"]).buffer(0.35, quad_segs=1) for t in placement["trees"]] + [Point(p).buffer(0.2, quad_segs=1) for p in sign_posts]
    # und nur, wo jemand etwas zu suchen hat: an Straßen und Wegen, in Parks, auf dem Platz. Höfe hinter den Häusern sieht niemand; sie
    # machten das Netz fünfmal so groß, und jede Wegsuche geht alle seine Flächen durch.
    streets = unary_union([LineString(list(zip(r["line"][0::2], r["line"][1::2]))).buffer(r["width"] / 2 + 7.5)
                           for r in data["roads"] if r["class"] != "rail"]
                          + [to_poly(g).buffer(1.0) for g in data["green"]]
                          + [Polygon(list(zip(p[0::2], p[1::2]))).buffer(12) for p in stops["platforms"] + stops["aprons"]]
                          + [box(-60.0, -100.0, 50.0, 60.0), box(*CHURCH_SQUARE)])
    ground = build_walkable(walk.intersection(streets), unary_union(building_polys + [solid_burg]), unary_union([blocked] + trunks), 20.0)
    # Durchgang (passage.py): Was eine Gasse von 0,9 m schließt, kommt weg. Zuletzt, damit sich sonst nichts verschiebt.
    shut = passage.blocking(ground, passage.fixed_shapes(placement, placement["stops"], car_rect), placement["props"])
    print("  Durchgang 0,9 m: entfernt " + (", ".join(f"{placement['props'][k]['model']} ({placement['props'][k]['x']}, {placement['props'][k]['y']})" for k in shut) or "nichts"))
    placement["props"] = [q for k, q in enumerate(placement["props"]) if k not in shut]
    print("Pruefung")
    from check_placement import check, report
    problems = check(placement, data, walk, track, building_polys, to_poly)
    report(problems)
    cleared = home_yard.clear(placement)      # Auftrag 56 (`wohnung`): Einfahrt und Hof räumen, erst nach allen Würfen
    print("  Hinterhof der Wohnung geräumt: " + ", ".join(f"{k} {v}" for k, v in cleared.items() if v))
    with open(OUT_DATA / "placement.json", "w") as f:
        json.dump(placement, f, separators=(",", ":"))
    print(f"  placement.json: {len(placement['cars'])} Autos, {len(placement['props'])} Dinge, "
          f"{len(placement['trees'])} Bäume")


if __name__ == "__main__":
    main()
