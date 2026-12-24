#!/usr/bin/env python3
"""Parkbänke in die Grünflächen stellen (Auftrag 67, docs/wiesen.md): das Kölner Gittermodell `bench_grid` aus build_props.py.

    python3 tools/park_benches.py [--cache=<Ordner>]      schreibt data/park_benches.json, danach tools/build_wiese.py --nur=daten

Die Welt muss dafür nicht neu gebaut werden: `WorldBuilder` hängt die Liste an die Möbel aus placement.json. Nach einem Neubau der Welt noch
einmal laufen lassen, sonst steht vielleicht ein Baum in einer Bank (`check_wiesen` merkt es).

Quellen, in dieser Reihenfolge:
  1. Bänke mit Lehne aus OpenStreetMap (ODbL)
  2. Bänke, die Mapillary auf Straßenfotos erkannt hat (nur Ort und Datum; die Bilder bleiben draußen)
  3. einzelne an Parkwegen, wo im Umkreis von GAP Metern keine steht (erfunden)
Jede rückt auf den nächsten freien Platz (höchstens REACH) und schaut zum Weg, ohne Weg in die Wiese. In den Parks aus RED sind sie weinrot,
so wie auf den Fotos vom Park im Nordosten, sonst dunkelgrün.
"""
from __future__ import annotations

import json
import math
import os
import sys

import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points, unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_wiese as wiese  # noqa: E402
import geo_sources as geo  # noqa: E402

OUT = os.path.join(wiese.ROOT, "data", "park_benches.json")
AREA = [-660, -330, 660, 440]               # x, y (Norden) in Metern
WIDE, DEEP = 1.02, 0.36                     # halbe Breite, halbe Tiefe
H = 0.148                                   # Rasen liegt bei 0,16, der Weltbau legt 12 mm dazu
REACH = 7.0
GAP = 34.0
MIN_LAWN = 900.0                            # m2: nur dort kommen erfundene dazu
RED = [(195, 310, 350, 440)]
NOT = [(0, -91, 20.0)]                      # x, y, Radius: Lüftungsschächte auf dem Kreisel sehen für die Bilderkennung wie Bänke aus


def known(cache):
    f = geo.Frame()
    out = [(n["x"], n["y"], "osm") for n in geo.osm(f, AREA, cache)["nodes"] if n["tags"].get("amenity") == "bench" and n["tags"].get("backrest") != "no"]
    for b in geo.tiles(f.bbox(AREA), 0.004, 0.003):
        url = f"{geo.MAPILLARY}/map_features?fields=id,geometry&object_values=object--bench&limit=500&bbox={geo.fmt(b)}"
        for q in json.loads(geo.get(url, cache, False))["data"]:
            out.append((*f.to_m(*q["geometry"]["coordinates"][:2]), "foto"))
    seen, res = set(), []
    for x, y, s in sorted(out, key=lambda e: (e[2] != "osm", e[0], e[1])):
        k = (round(x, 1), round(y, 1))
        if k not in seen and not any(math.hypot(x - a, y - b) < r for a, b, r in NOT):
            seen.add(k)
            res.append((x, -y, s))
    return res


def box(x, z, a, side, front, back):
    """Grundriss in Weltlage, `a` = Blickrichtung (x, z)."""
    fx, fz = math.cos(a), math.sin(a)
    return Polygon([(x + fx * u - fz * v, z + fz * u + fx * v) for u, v in ((front, -side), (front, side), (-back, side), (-back, -side))])


class Ground:
    def __init__(self):
        from kiez_data import load_kiez
        tops = wiese.ground()
        p = json.load(open(os.path.join(wiese.ROOT, "data", "placement.json")))
        high = tops["lawn"][tops["lawn"][:, 0, 1] >= 0.1]
        self.lawn = wiese.area_of(high).buffer(0.05).buffer(-0.05)
        shapely.prepare(self.lawn)
        self.big = unary_union([g for g in getattr(self.lawn, "geoms", [self.lawn]) if g.area > MIN_LAWN])
        lines = []
        for r in load_kiez()["roads"]:
            if r["class"] in ("footway", "path", "cycleway", "pedestrian"):
                lines.append(LineString([(x, -y) for x, y in zip(r["line"][0::2], r["line"][1::2])]))
        self.lines = [g for q in lines for g in getattr(q.intersection(self.lawn.buffer(1.5)), "geoms", [q.intersection(self.lawn.buffer(1.5))]) if g.length > 4.0]
        self.ways = unary_union(self.lines)
        self.path = self.ways.buffer(wiese.PATH_HALF)
        solid = [wiese.ring(r) for r in p["footprints"] if r and isinstance(r[0], (int, float))] + [wiese.ring(e[0]) for e in p["solids"]]
        solid += [Point(t["x"], -t["y"]).buffer(0.75) for t in p["trees"]]
        solid += [Point(q["x"], -q["y"]).buffer(1.5 if q["model"] == "bench" else 0.7) for q in p["props"]]
        solid += [Point(q[0], -q[1]).buffer(1.3) for q in p["bushes"]]
        self.solid = shapely.STRtree([s for s in solid if not s.is_empty])
        self.old = [(q["x"], -q["y"]) for q in p["props"] if q["model"] == "bench"]
        self.mine = []

    def facing(self, q):
        """Blick zum Weg, wenn einer nah ist, sonst in die Wiese."""
        if not self.ways.is_empty and self.ways.distance(q) < 9.0:
            n = nearest_points(self.ways, q)[0]
        else:
            part = min(getattr(self.lawn, "geoms", [self.lawn]), key=lambda g: g.distance(q))
            edge = part.exterior.interpolate(part.exterior.project(q))
            if part.contains(q):
                return math.atan2(q.y - edge.y, q.x - edge.x)
            n = part.representative_point()
        return math.atan2(n.y - q.y, n.x - q.x)

    def fits(self, x, z, a):
        body = box(x, z, a, WIDE + 0.1, DEEP + 0.05, DEEP + 0.15)
        if not self.lawn.contains(body) or self.path.intersects(body):
            return False
        room = box(x, z, a, WIDE + 0.1, DEEP + 0.75, DEEP + 0.2)          # Platz für die Beine
        if len(self.solid.query(room, predicate="intersects")):
            return False
        return all(math.hypot(x - u, z - v) > 3.0 for u, v, _ in self.mine)

    def put(self, x, z, source):
        q0 = Point(x, z)
        if self.lawn.distance(q0) > 4.0:
            return False
        spots = [(0.0, 0.0)] + [(r, k * math.pi / 8) for r in (0.7, 1.4, 2.1, 2.8, 3.5, 4.5, 5.5, REACH) for k in range(16)]
        for r, t in spots:
            q = Point(x + r * math.cos(t), z + r * math.sin(t))
            if not self.lawn.contains(q):
                continue
            a = self.facing(q)
            if self.fits(q.x, q.y, a):
                self.mine.append((q.x, q.y, (a, source)))
                return True
        return False


def main():
    cache = geo.Path(next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), geo.CACHE))
    g = Ground()
    count = {}
    for x, z, s in known(cache):
        if any(math.hypot(x - u, z - v) < 3.0 for u, v in g.old):
            continue
        done = g.put(x, z, s)
        count[s if done else s + " (nicht im Grünen oder kein Platz)"] = count.get(s if done else s + " (nicht im Grünen oder kein Platz)", 0) + 1
    # Einzelne an den Parkwegen: eine alle paar Dutzend Meter, abwechselnd links und rechts
    side = 1
    for ln in sorted(g.lines, key=lambda q: (-round(q.length, 2), q.coords[0])):
        s = 7.0
        while s < ln.length - 5.0:
            c, d = ln.interpolate(s), ln.interpolate(s + 0.5)
            ux, uz = (d.x - c.x) / 0.5, (d.y - c.y) / 0.5
            s += 4.0
            if not g.big.contains(c) or any(math.hypot(c.x - u, c.y - v) < GAP for u, v, *_ in g.mine + g.old):
                continue
            off = wiese.PATH_HALF + DEEP + 0.22
            for k in (side, -side):
                x, z = c.x - uz * off * k, c.y + ux * off * k
                a = math.atan2(c.y - z, c.x - x)
                if g.fits(x, z, a):
                    g.mine.append((x, z, (a, "weg")))
                    count["weg"] = count.get("weg", 0) + 1
                    side = -k
                    break
    props = []
    for x, z, (a, s) in sorted(g.mine, key=lambda e: (e[0], e[1])):
        red = any(x0 <= x <= x1 and y0 <= -z <= y1 for x0, y0, x1, y1 in RED)
        props.append({"model": "bench_grid_red" if red else "bench_grid", "x": round(x, 2), "y": round(-z, 2), "yaw": round(-a, 3), "h": H, "source": s})
    with open(OUT, "w") as f:
        f.write('{"props": [\n' + ",\n".join(json.dumps(q) for q in props) + "\n]}\n")
    print(f"  {len(props)} Parkbänke, {sum(q['model'] == 'bench_grid_red' for q in props)} davon weinrot: {count}")


if __name__ == "__main__":
    main()
