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
from shapely import affinity
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
from glb import Material, Node, Primitive, Writer  # noqa: E402
from clutter import place_clutter  # noqa: E402
from greenery import place_greenery  # noqa: E402
from facade_extras import place_facade  # noqa: E402
from kiez_data import load_kiez, load_plaza  # noqa: E402
from burg import FILL_HEIGHT, burg_geometry  # noqa: E402
from shopfront import GROUND as SHOP_GROUND, KINDS as SHOP_KINDS, MOVABLE as SHOP_MOVABLE, build_models as shop_models, place as shop_place  # noqa: E402
from zones import DoorZones, enforce  # noqa: E402
from check_placement import CAR_SIZE, POLES, RADIUS as FURN_RADIUS  # noqa: E402
from stops import TRAM_REAR, TRAM_FRONT, build_stops, long_rails, stop_span, straighten_stop  # noqa: E402
from meshkit import Soup  # noqa: E402
import facade_geo as fg  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT_ASSETS = ROOT / "godot/assets/world"
OUT_DATA = ROOT / "godot/data"

CURB = 0.14          # Höhe des Bordsteins
TILE = 110.0         # Kantenlänge einer Kachel (Kulling und Kollision je Kachel)
HALF = 220.0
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
        return Primitive(self.material, np.concatenate(self.pos), np.concatenate(self.idx), np.concatenate(self.nrm),
                         color, uv, uv2)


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
    i = int(min(max((x + HALF) // TILE, 0), 3))
    j = int(min(max((y + HALF) // TILE, 0), 3))
    return i, j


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
    return p


# --- Boden ---------------------------------------------------------------------------------------------------------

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
    blocks = blocks.intersection(bounds)
    green = unary_union([to_poly(g) for g in data["green"]]).intersection(bounds)

    # Gleiskörper: Streifen um die Gleislinien, bündig mit der Fahrbahn.
    rails = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    # Doppelgleise (Abstand 3,1 m) werden ein Streifen: kleine Lücken zwischen den Streifen schließen.
    track = unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails]).buffer(0.4).buffer(-0.4).intersection(bounds)

    walk = blocks.difference(track)
    lawn_area = walk.intersection(green)
    paving = walk.difference(green)

    print(f"  Gehweg {paving.area:.0f} m2, Wiese {lawn_area.area:.0f} m2, Gleise {track.area:.0f} m2")
    DEBUG_GEOM.update(paving=paving, lawn=lawn_area, track=track, blocks=blocks, plaza_floor=plaza_floor)

    for i in range(4):
        for j in range(4):
            x0, y0 = -HALF + i * TILE, -HALF + j * TILE
            cell = box(x0, y0, x0 + TILE, y0 + TILE)
            # Fahrbahn: ein Quad je Kachel auf Höhe 0
            corners = [(x0, y0), (x0 + TILE, y0), (x0 + TILE, y0 + TILE), (x0, y0 + TILE)]
            flat_top(bucket(i, j, asphalt), Polygon(corners), 0.0, 1.0)
            flat_top(bucket(i, j, sidewalk), paving.intersection(cell), CURB)
            flat_top(bucket(i, j, lawn), lawn_area.intersection(cell), CURB + 0.02)
            flat_top(bucket(i, j, trackbed), track.intersection(cell), TRACK_H)

    # Bordsteine: senkrechte Wände entlang der Ränder von Gehweg + Wiese.
    def wall_ring(area, h0, h1, inward=False):
        """Senkrechte Wände entlang der Ränder einer Fläche von Höhe h0 bis h1 (Normale nach außen, `inward` nach innen)."""
        for poly in polygons(area):
            for ring in [poly.exterior, *poly.interiors]:
                pts = np.asarray(ring.coords)
                for k in range(len(pts) - 1):
                    (ax, ay), (bx, by) = pts[k], pts[k + 1]
                    if abs(ax) > HALF - 0.01 and abs(bx) > HALF - 0.01 and abs(ax - bx) < 0.01:
                        continue
                    if abs(ay) > HALF - 0.01 and abs(by) > HALF - 0.01 and abs(ay - by) < 0.01:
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
        for i in range(4):
            for j in range(4):
                x0, y0 = -HALF + i * TILE, -HALF + j * TILE
                flat_top(bucket(i, j, curb), ring_area.intersection(box(x0, y0, x0 + TILE, y0 + TILE)), top_h)
        wall_ring(lawn_area, CURB, top_h)
        if not inner_lawn.is_empty:
            wall_ring(inner_lawn, CURB + 0.02, top_h, inward=True)

    # Rinne: ein dunkler Streifen von 42 cm an jedem Bordstein (Entwässerung), flach auf der Fahrbahn.
    gutter_zone = raised.buffer(GUTTER).difference(raised).difference(track.buffer(0.05)).intersection(bounds)
    for i in range(4):
        for j in range(4):
            x0, y0 = -HALF + i * TILE, -HALF + j * TILE
            flat_top(bucket(i, j, gutter_m), gutter_zone.intersection(box(x0, y0, x0 + TILE, y0 + TILE)), GUTTER_H)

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
                    if max(abs(ax), abs(ay), abs(bx), abs(by)) > HALF + 0.5:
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
            if near or abs(mid.x) > HALF - 3 or abs(mid.y) > HALF - 3:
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
                strip = sub.buffer(0.05, cap_style="flat").difference(raised.buffer(0.05)).difference(track.buffer(0.2))
                strip = strip.intersection(box(-HALF + 1, -HALF + 1, HALF - 1, HALF - 1))
                for i in range(4):
                    for j in range(4):
                        x0, y0 = -HALF + i * TILE, -HALF + j * TILE
                        flat_top(bucket(i, j, marking), strip.intersection(box(x0, y0, x0 + TILE, y0 + TILE)), MARK_H)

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
            if hit.is_empty or hit.geom_type != "Point" or abs(hit.x) > HALF - 3 or abs(hit.y) > HALF - 3:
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
    for hx_, hy_, vx, vy, half in zebra_spots:
        for sgn in (-1, 1):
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
            w = 1.2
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

    inlays = []
    for inl in plaza["inlays"]:
        if inl["shape"] == "rect":
            inlays.append(Polygon([at(inl["s"][0], inl["t"][0]), at(inl["s"][0], inl["t"][1]),
                                   at(inl["s"][1], inl["t"][1]), at(inl["s"][1], inl["t"][0])]))
        else:
            c = at(*inl["at"])
            inlays.append(Point(c).buffer(inl["radius"], 32))
    inlay = unary_union(inlays).intersection(walk)
    for i in range(4):
        for j in range(4):
            x0, y0 = -HALF + i * TILE, -HALF + j * TILE
            flat_top(bucket(i, j, plaza_mat), inlay.intersection(box(x0, y0, x0 + TILE, y0 + TILE)), CURB + INLAY_H)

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
SHOPS_JSON = OUT_DATA / "shops.json"


def load_shops_by_door() -> dict:
    """Die Läden aus data/shops.json (macht tools/build_shops.py), je Tür: {(x, y): Laden}. Fehlt die Datei, gibt es
    keine Schilder (und keine Auslage vor den Läden). Türen sind in Daten-Koordinaten (x Ost, y Nord), auf 2 Stellen gerundet."""
    if not SHOPS_JSON.exists():
        return {}
    return {(round(s["door"][0], 2), round(s["door"][1], 2)): s for s in json.loads(SHOPS_JSON.read_text())["shops"]}

GATE = {"x": -17.5, "y": 6.5, "angle_deg": 12.4, "width": 15.0, "depth": 11.0,
        "wing": {"x": -17.4, "z": -3.9, "length": 18.5, "depth": 3.4, "height": 6.4, "rot_deg": -21.7}}


def build_buildings(data, skip_names):
    facade = Material("facade", (1, 1, 1, 1), roughness=0.9)
    roof_m = Material("roof", (1, 1, 1, 1), roughness=0.85)
    trim_m = Material("trim", (1, 1, 1, 1), roughness=0.9)
    tiles = {}
    footprints = []
    instances = []      # Fenster, Türen, Gauben: (Art, x, y, z, Drehung, Breitenfaktor)
    shops = []          # Schilder: [Name, x, y, z, nx, nz, Breite, Schriftfarbe, Schildfarbe]
    shop_by_door = load_shops_by_door()
    all_parts = []
    for it in data["buildings"]:
        if it.get("name") in skip_names:
            continue
        pl = to_poly(it)
        if not pl.is_empty and pl.area >= 4:
            all_parts.extend(polygons(pl))
    part_tree = STRtree(all_parts)
    shop_rng = random.Random(77)

    def exposed(part, mx, my, nx, ny):
        """Wand mit freiem Blick nach außen (nicht an ein Nachbarhaus gebaut)."""
        probe = Point(mx + nx * 1.6, my + ny * 1.6)
        for k in part_tree.query(probe):
            if all_parts[k].contains(probe) and not all_parts[k].equals_exact(part, 1e-6):
                return False
        return True

    def bucket(i, j, mat):
        return tiles.setdefault((i, j), {}).setdefault(mat.name, Bucket(mat))

    stats = {"gable": 0, "flat": 0}
    for index, item in enumerate(data["buildings"]):
        if item.get("name") in skip_names:
            continue
        poly = to_poly(item)
        if poly.is_empty or poly.area < 4:
            continue
        for part in polygons(poly):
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
            if floors == 1:
                eave = 3.2 if area < 60 else GROUND_FLOOR
            else:
                eave = GROUND_FLOOR + (floors - 1) * FLOOR
            eave += 0.2
            footprints.append(list(map(float, np.round(np.asarray(part.exterior.coords)[:-1].flatten(), 2))))

            wall_rgb = srgb(WALL_COLORS[rng.randrange(len(WALL_COLORS))]) * rng.uniform(0.9, 1.05)
            roof_rgb = srgb(ROOF_COLORS[rng.randrange(len(ROOF_COLORS))])
            seed = (math.floor(rng.random() * 1024.0) + 0.5) / 1024.0   # Mitte eines Stücks von 1/1024: stabil gegen Rundung im Shader
            kiosk = area < 30 and not item.get("floors") and not item.get("height")
            if kiosk:
                wall_rgb = srgb((92, 112, 98))
                roof_rgb = srgb((58, 62, 60))
            house_variant = int(seed * 1000) % 6
            roof_type = item.get("roof") or rng.choice(["gabled", "flat", "gabled", "mansard", "flat"])
            if roof_type in ("hipped", "mansard", "gabled"):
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
                top_flat = eave + 0.3
                top_of = lambda p: top_flat  # noqa: E731

            i, j = tile_of(cx, cy)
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
                    wall_b.add(verts, tri, n3, col=col,
                               uv=[(u, 0), (u + ln, 0), (u + ln, tq), (u, tp)],
                               uv2=[(seed, round(ln, 3))] * 4)
                    # Echte Geometrie nur an freien Außenwänden
                    if ri == 0 and ln >= 1.8 and exposed(part, (p[0] + q[0]) / 2, (p[1] + q[1]) / 2, nx, ny):
                        out_g = (nx, -ny)
                        found, is_shop = fg.wall_instances(p, q, round(ln, 3), out_g, seed, eave, house_variant, kiosk)
                        instances.extend(found)
                        # Türen für die Türzonen (zones.py): echte Türen, bei Läden die mittlere Achse als Eingang.
                        door_kinds = (fg.KIND["door_a"], fg.KIND["door_b"])
                        shop_kinds = (fg.KIND["shop_a"], fg.KIND["shop_b"], fg.KIND["shop_c"])
                        ground = [f for f in found if f[2] == 0.0]
                        entrances = [f for f in ground if f[0] in door_kinds]
                        if is_shop and ground:
                            entrances = [f for f in ground if f[0] in shop_kinds][len([f for f in ground if f[0] in shop_kinds]) // 2:][:1]
                        for f in entrances:
                            BUILD_EXTRAS["doors"].append([round(f[1], 2), round(-f[3], 2), round(nx, 3), round(ny, 3)])
                        # Erdgeschoss-Wände für die Ladenfronten (shopfront.py): Lage der Tür und der Fenster längs der Wand.
                        ux_, uy_ = (q[0] - p[0]) / ln, (q[1] - p[1]) / ln
                        along = lambda f: (f[1] - p[0]) * ux_ + (-f[3] - p[1]) * uy_
                        # Der Laden an dieser Tür (shops.json: echte Lage, erfundener Name). Ohne Eintrag: kein Schild, keine Auslage.
                        door_xy = (round(entrances[0][1], 2), round(-entrances[0][3], 2)) if entrances else None
                        found_shop = shop_by_door.get(door_xy)
                        if door_xy is not None:
                            # Jede Wand mit Tür ist ein möglicher Platz für einen Laden (build_shops.py liest das aus placement.json).
                            BUILD_EXTRAS["slots"].append({"x": door_xy[0], "y": door_xy[1], "n": [round(nx, 3), round(ny, 3)],
                                                          "ln": round(ln, 2), "shop": bool(is_shop), "kiosk": bool(kiosk)})
                        BUILD_EXTRAS["walls"].append({
                            "p": (round(p[0], 2), round(p[1], 2)), "q": (round(q[0], 2), round(q[1], 2)), "n": (nx, ny),
                            "shop": bool(is_shop), "name": found_shop["name"] if found_shop else None,
                            "kind": found_shop["kind"] if found_shop else None, "kiosk": bool(kiosk),
                            "door": [round(along(f), 2) for f in entrances],
                            "windows": [round(along(f), 2) for f in ground if f[0] in (fg.KIND["win_gr_w"], fg.KIND["win_gr_d"])]})
                        if found_shop:
                            # Schild: über der Tür; an Schaufenster-Wänden im Schildband (3,37 m), sonst zwischen Erdgeschoss
                            # und erstem Stock (3,0 m).
                            shops.append([found_shop["name"], round(door_xy[0] + nx * 0.24, 2), 3.37 if is_shop else 3.0,
                                          round(-(door_xy[1] + ny * 0.24), 2), round(nx, 3), round(-ny, 3), round(ln - 1.0, 1),
                                          found_shop["sign"]["text"], found_shop["sign"]["bg"]])
                        par = False
                        if use_gable:
                            par = abs((q[0] - p[0]) * d[0] + (q[1] - p[1]) * d[1]) / ln > 0.9
                        if ln >= 3.0 and (par or not use_gable):
                            for c_, sz_, yaw_, col_ in fg.trim_boxes(None, p, q, ln, out_g, eave, wall_rgb, par,
                                                                     not use_gable):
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
                for piece in polygons(part):
                    verts, idx = triangulate(piece)
                    pos = np.array([world(x, y, top_flat) for x, y in verts], np.float32)
                    tri = idx.reshape(-1, 3)
                    a_, b_, c_ = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
                    flip = np.cross(b_ - a_, c_ - a_)[:, 1] < 0
                    tri[flip] = tri[flip][:, [0, 2, 1]]
                    roof_b.add(pos, tri, (0, 1, 0), col=np.array([*(roof_rgb * 0.8), 0.0], np.float32),
                               uv=[(x, y) for x, y in verts])
                stats["flat"] += 1

    nodes = []
    for (i, j), mats in sorted(tiles.items()):
        prims = [b.primitive() for b in mats.values()]
        nodes.append(Node(f"b_{i}_{j}", [p for p in prims if p]))
    arr = np.asarray(instances, np.float32).reshape(-1, 6)
    (OUT_DATA / "facade_instances.bin").write_bytes(arr.tobytes())
    fg.write_kit(Writer, OUT_ASSETS / "facade_kit.glb")
    BUILD_EXTRAS["shops"] = shops
    print(f"  Fassadenteile: {len(arr)} Instanzen, {len(shops)} Schilder")
    size = Writer().write(OUT_ASSETS / "buildings.glb", nodes, separate="all")
    print(f"  buildings.glb {size / 1024:.0f} KB, {len(footprints)} Häuser, {stats}")
    return footprints


# --- Begehbare Fläche ----------------------------------------------------------------------------------------------

def build_walkable(walk, buildings_union, blocked):
    area = walk.difference(buildings_union.buffer(0.35)).difference(blocked).buffer(-0.01).buffer(0.01)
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
    if road["width"] - 2 * depth >= need:
        return [1, -1]
    if road["width"] - depth >= need:
        return [1]
    return []


def build_placement(data, plaza, walk, walkable, building_polys, tree_rng, stops):
    rng = random.Random(7)
    paint_rng = random.Random(4711)   # eigener Strom: neue Farben verschieben die Lage der Autos nicht
    roads = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"]]
    all_lines = STRtree([l for _, l in roads])
    bounds = box(-HALF + 2, -HALF + 2, HALF - 2, HALF - 2)
    buildings_u = unary_union(building_polys)
    btree = STRtree(building_polys)
    ax_, ay_, ang = plaza["axis"]["x"], plaza["axis"]["y"], math.radians(plaza["axis"]["angle_deg"])

    def at(s, t):
        return (ax_ + math.sin(ang) * s + math.cos(ang) * t, ay_ - math.cos(ang) * s + math.sin(ang) * t)

    placement = {"cars": [], "props": [], "trees": []}
    rails = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    rail_zone = unary_union([r.buffer(3.2) for r in rails])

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
                    if walkable.buffer(-0.2).contains(p) and bounds.contains(p) \
                            and all(math.hypot(x - lx, y - ly) > 14 for lx, ly in lamp_points):
                        lamp_points.append((x, y))
                        placement["props"].append({"model": "lantern", "x": round(x, 2), "y": round(y, 2),
                                                   "yaw": round(math.atan2(-uy * s, -ux * s) , 3)})
                flip = -flip
            d += step

    # Platz: Bänke, Mülleimer, Kübel, Fahrradbügel, Poller, Laternen aus den Plänen des Browser-Spiels.
    for bench in plaza["benches"]:
        x, y = at(*bench["at"])
        fx, fy = at(*bench["face"])
        placement["props"].append({"model": "bench", "x": round(x, 2), "y": round(y, 2),
                                   "yaw": round(math.atan2(fy - y, fx - x), 3)})
    for s, t in plaza["bins"]:
        x, y = at(s, t)
        placement["props"].append({"model": "litter", "x": round(x, 2), "y": round(y, 2), "yaw": 0})
    for pl in plaza["planters"]:
        x, y = at(*pl["at"])
        placement["props"].append({"model": pl["model"], "x": round(x, 2), "y": round(y, 2),
                                   "yaw": round(ang, 3)})
    for row in plaza["bike_rows"] + plaza["bollard_rows"]:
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
        placement["props"].append({"model": "lantern", "x": round(x, 2), "y": round(y, 2), "yaw": 0})
        lamp_points.append((x, y))

    # Verteilte Kleinigkeiten auf dem Gehweg nahe Straßen: Mülleimer, Poller, Hydranten, Briefkästen, Bänke.
    extras = [("litter", 14, 0.5), ("bin240", 6, 0.4), ("hydrant", 6, 0.4), ("mailbox", 3, 0.4),
              ("glasscont", 2, 1.5), ("bikestand", 10, 0.6)]
    placed = []
    for model, count, wall_gap in extras:
        tries = 0
        n = 0
        while n < count and tries < 4000:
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
            if not walkable.buffer(-0.4).contains(p) or not bounds.contains(p):
                continue
            if any(math.hypot(x - qx, y - qy) < 6 for qx, qy in placed + lamp_points[:0]):
                continue
            if any(building_polys[k].distance(p) < 0.9 for k in btree.query(p.buffer(1.2))):
                continue
            placed.append((x, y))
            placement["props"].append({"model": model, "x": round(x, 2), "y": round(y, 2),
                                       "yaw": round(math.atan2(uy * s * -1, ux * s * -1) + (math.pi if model == "bench" else 0), 3)})
            n += 1

    # Bäume aus den Kartendaten.
    tr = data["trees"]
    for k in range(0, len(tr), 2):
        x, y = tr[k], tr[k + 1]
        p = Point(x, y)
        if not bounds.contains(p):
            continue
        if any(building_polys[m].distance(p) < 1.5 for m in btree.query(p.buffer(2.5))):
            continue
        if not walkable.buffer(0.2).contains(p):
            continue
        if any(math.hypot(x - lx, y - ly) < 2.2 for lx, ly in lamp_points):
            continue
        # Höhe in Metern (8 bis 14 m, Stadtbäume); world_builder rechnet daraus den Maßstab je Art.
        placement["trees"].append({"x": x, "y": y, "variant": tree_rng.randrange(5),
                                   "height": round(tree_rng.uniform(8.0, 14.0), 2),
                                   "yaw": round(tree_rng.uniform(0, 6.283), 2)})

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
    placement["props"] = [p for p in placement["props"] if all(r.distance(Point(p["x"], p["y"])) > 1.535 + 0.35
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
    gcounts = place_greenery(placement, data["roads"], walkable, box(-HALF, -HALF, HALF, HALF),
                             [to_poly(g) for g in data["green"]], building_polys)
    print("  Grün: " + ", ".join(f"{k} {v}" for k, v in sorted(gcounts.items())))
    # Regeln: nichts in Türzonen, der Gehweg bleibt neben jedem Ding mindestens 1,5 m frei (zones.py).
    carriage_u = unary_union([line.buffer(r["width"] / 2, cap_style="flat") for r, line in roads
                              if r["class"] in ("primary", "secondary", "tertiary", "residential", "living_street", "service")])
    roadside = carriage_u.union(unary_union([r.buffer(BED_HALF, cap_style="flat") for r in rails]))
    dropped = enforce(placement, zones, roadside, buildings_u, lambda m: POLES.get(m, FURN_RADIUS.get(m, 0.4)), CAR_SIZE)
    print("  Regeln (Türzone, Gehweg 1,5 m): entfernt " + ", ".join(f"{k} {v}" for k, v in dropped.items()))
    placement["doors"] = BUILD_EXTRAS["doors"]
    # Ladenfronten und Feinheiten an den Erdgeschossen (shopfront.py), nach den Regeln oben.
    shop_items, shop_counts = shop_place(BUILD_EXTRAS["walls"], zones, roadside, buildings_u, walk, placement["props"], placement["trees"])
    placement["shopfront"] = {"kinds": SHOP_KINDS, "movable": SHOP_MOVABLE,
                              "ground": {k: [v[1], v[2]] for k, v in SHOP_GROUND.items()},
                              "items": [[SHOP_KINDS.index(k), x, y, h, yaw] for k, x, y, h, yaw in shop_items]}
    print("  Ladenfronten: " + ", ".join(f"{k} {v}" for k, v in sorted(shop_counts.items())))
    placement["plaza"] = {"axis": plaza["axis"], "fountain": plaza["fountain"],
                          "fountain_world": [round(v, 2) for v in at(*plaza["fountain"]["at"])]}
    placement["spawn"] = {"x": round(at(34, 5)[0], 2), "y": round(at(34, 5)[1], 2),
                          "yaw_look_at": [round(at(0, 0)[0], 2), round(at(0, 0)[1], 2)]}
    placement["gate"] = dict(GATE)
    placement["gate"]["fill"] = [[round(v, 2) for xy in list(g.exterior.coords)[:-1] for v in xy] for g in BUILD_EXTRAS["burg"]["fill"]]
    placement["gate"]["fill_height"] = FILL_HEIGHT
    placement["gate"]["arch"] = [round(v, 2) for xy in list(BUILD_EXTRAS["burg"]["arch"].exterior.coords)[:-1] for v in xy]
    placement["gate"]["block"] = [[round(v, 2) for xy in list(g.exterior.coords)[:-1] for v in xy]
                                  for g in (BUILD_EXTRAS["burg"]["block"].geoms if hasattr(BUILD_EXTRAS["burg"]["block"], "geoms") else [BUILD_EXTRAS["burg"]["block"]])]
    placement["bounds"] = HALF
    placement["stops"] = {"platforms": stops["platforms"], "wires": stops["wires"], "masts": stops["masts"],
                          "taken": stops["taken"], "solids": stops["solids"], "boards": stops["boards"]}
    return placement


def main():
    OUT_ASSETS.mkdir(parents=True, exist_ok=True)
    OUT_DATA.mkdir(parents=True, exist_ok=True)
    data = load_kiez()
    plaza = load_plaza()
    bounds = box(-HALF, -HALF, HALF, HALF)
    axes = straighten_stop(data["roads"])
    print("Haltestelle: Gleise gerade gezogen, " + "; ".join(f"Mitte ({x}, {y}), Richtung {a} Grad" for x, y, a in axes))
    print("Boden")
    walk, track = build_ground(data, plaza, bounds)
    print("Haltestelle")
    stop_nodes, stops = build_stops(data["roads"], walk, bounds)
    size = Writer().write(OUT_ASSETS / "stops.glb", stop_nodes, separate="all")
    print(f"  stops.glb {size / 1024:.0f} KB, Bahnsteige {len(stops['platforms'])}, Masten {len(stops['masts'])}")
    print("Haeuser")
    footprints = build_buildings(data, {"Severinstorburg"})
    building_polys = [to_poly(b) for b in data["buildings"] if b.get("name") != "Severinstorburg"]
    building_polys = [p for p in building_polys if not p.is_empty and p.area >= 4]
    print("Begehbare Flaeche")
    blocked = unary_union([Polygon(list(zip(p[0::2], p[1::2]))).buffer(0.25) for p in stops["platforms"]]
                          + [Point(x, y).buffer(r + 0.1) for x, y, r in stops["taken"]])
    # Severinstorburg: Grundriss der Daten plus Torbau sind nicht begehbar, nur die Durchfahrt (burg.py).
    burg_poly = [to_poly(b) for b in data["buildings"] if b.get("name") == "Severinstorburg"][0]
    burg = burg_geometry(GATE, burg_poly)
    BUILD_EXTRAS["burg"] = burg
    solid_burg = burg["block"].difference(burg["arch"])
    walkable = build_walkable(walk, unary_union(building_polys + [solid_burg]), blocked)
    print("Platzierung")
    placement = build_placement(data, plaza, walk, walkable, building_polys, random.Random(11), stops)
    placement["footprints"] = footprints
    size = Writer().write(OUT_ASSETS.parent / "props" / "shopfront.glb", shop_models(), separate=True)
    print(f"  shopfront.glb {size / 1024:.0f} KB")
    placement["shops"] = BUILD_EXTRAS["shops"]
    placement["shop_slots"] = BUILD_EXTRAS["slots"]
    # Fassaden: Balkone, Schornsteine, Fallrohre (facade_extras.py), Geschosse wie in build_buildings.
    rail_lines = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in data["roads"] if r["class"] == "rail"]
    facade, fcounts = place_facade(data["buildings"], {"Severinstorburg"}, to_poly, polygons, walkable, data["roads"],
                                   rail_lines, building_polys, GROUND_FLOOR, FLOOR)
    placement["facade"] = facade
    print("  Fassaden: " + ", ".join(f"{k} {v}" for k, v in sorted(fcounts.items())))
    print("Pruefung")
    from check_placement import check, report
    problems = check(placement, data, walk, track, building_polys, to_poly)
    report(problems)
    with open(OUT_DATA / "placement.json", "w") as f:
        json.dump(placement, f, separators=(",", ":"))
    print(f"  placement.json: {len(placement['cars'])} Autos, {len(placement['props'])} Dinge, "
          f"{len(placement['trees'])} Bäume")


if __name__ == "__main__":
    main()
