#!/usr/bin/env python3
"""Mülleimer der Stadt aufstellen (Auftrag 67, docs/wiesen.md): silberner Straßeneimer `litter`, grüner Parkeimer `litter_park`.

    python3 tools/litter_bins.py [--cache=<Ordner>]      nach tools/park_benches.py; schreibt data/litter_bins.json, danach build_wiese.py --nur=daten

Wie bei den Parkbänken muss die Welt dafür nicht neu gebaut werden: `WorldBuilder` nimmt die Eimer aus `weg` heraus und stellt die aus `props` dazu.

  1. Eimer, die auf Straßenfotos zu sehen sind (tools/kiez/muelleimer-gesehen.json, von Hand sortiert, mit Modell)
  2. Eimer aus OpenStreetMap (ODbL)
  3. einzelne grüne neben Parkbänken, wo im Umkreis von GAP Metern keiner steht (erfunden)
Eimer, die der Weltbau nach Regel verteilt hat, verschwinden, wo im Umkreis von NEAR_REAL Metern ein echter steht; sonst bleiben sie.
Im Grünen steht das grüne Modell, außer ein Foto zeigt dort das silberne.
"""
from __future__ import annotations

import json
import math
import os
import sys

import shapely
from shapely.geometry import Point
from shapely.ops import nearest_points

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_wiese as wiese  # noqa: E402
import geo_sources as geo  # noqa: E402
import park_benches as parks  # noqa: E402

OUT = os.path.join(wiese.ROOT, "data", "litter_bins.json")
SEEN = os.path.join(wiese.ROOT, "tools", "kiez", "muelleimer-gesehen.json")
SAME = 8.0                                  # so nah gelten zwei Angaben als derselbe Eimer
NEAR_REAL = 40.0
GAP = 45.0
REACH = 6.0
DOOR_WAY = 2.6                              # so weit bleibt es vor jeder Ladentür frei
EDGE = 0.45                                 # Abstand der Mitte zum Bordstein
FOOT = {"litter": 0.30, "litter_park": 0.44}


class Town(parks.Ground):
    def __init__(self):
        super().__init__()
        tops = wiese.ground()
        p = json.load(open(os.path.join(wiese.ROOT, "data", "placement.json")))
        self.world = [q for q in p["props"] if q["model"] == "litter"]
        benches = json.load(open(parks.OUT))["props"]
        self.benches = [(q["x"], -q["y"], -q["yaw"]) for q in benches]
        self.walk = wiese.area_of(tops["sidewalk"])
        self.walk = shapely.unary_union([self.walk] + [wiese.area_of(tops[k]) for k in ("slabs", "plaza", "cobbles")]).buffer(0.03).buffer(-0.03)
        whole = shapely.unary_union([self.walk, self.lawn]).buffer(0.12).buffer(-0.12)
        houses = [wiese.ring(r) for r in p["footprints"] if r and isinstance(r[0], (int, float))]
        self.edge = whole.boundary.difference(shapely.unary_union(houses).buffer(0.8))          # Bordstein, nicht die Hauswand
        for g in (self.walk, self.edge):
            shapely.prepare(g)
        solid = houses + [wiese.ring(e[0]) for e in p["solids"]]
        solid += [Point(t["x"], -t["y"]).buffer(0.55) for t in p["trees"]]
        solid += [Point(q["x"], -q["y"]).buffer({"bench": 1.0, "glasscont": 0.8, "column": 0.8}.get(q["model"], 0.4)) for q in p["props"] if q["model"] != "litter"]
        solid += [parks.box(x, z, a, 1.02, 0.36, 0.45) for x, z, a in self.benches]
        solid += [parks.box(c["x"], -c["y"], -c["yaw"], 1.0, 2.5, 2.5) for c in p["cars"]]
        solid += [Point(d[0], -d[1]).buffer(1.1) if isinstance(d, list) else Point(d["x"], -d["y"]).buffer(1.1) for d in p["doors"]]
        for s in json.load(open(os.path.join(wiese.ROOT, "data", "shops.json")))["shops"]:          # wer aus dem Laden kommt, läuft geradeaus
            (x, y), (nx, ny) = s["door"], s["facing"]
            solid.append(shapely.LineString([(x, -y), (x + nx * DOOR_WAY, -y - ny * DOOR_WAY)]).buffer(0.8, cap_style="flat"))
        for s in p["shop_slots"]:                                         # dort stellt PhysProps den Aufsteller neben die Tür
            nx, nz = s["n"][0], -s["n"][1]
            solid += [Point(s["x"] + nx * 0.9 - nz * 1.3 * k, -s["y"] + nz * 0.9 + nx * 1.3 * k).buffer(0.45) for k in (-1, 1)]
        cross = json.load(open(os.path.join(wiese.ROOT, "data", "crossings.json")))
        self.solid = shapely.STRtree([s for s in solid if not s.is_empty])
        self.cross = shapely.unary_union([shapely.LineString([c[:2], c[2:4]]) for c in cross["crossings"]])
        self.mine = []

    def free(self, q, model):
        return not len(self.solid.query(q.buffer(FOOT[model]), predicate="intersects")) and self.cross.distance(q) > 1.2 \
            and all(math.hypot(q.x - e[0], q.y - e[1]) > 1.5 for e in self.mine)

    def green(self, x, z):
        return self.big.distance(Point(x, z)) < 2.5

    def put(self, x, z, model, source):
        """Bester freier Platz: auf dem Gehweg an der Bordsteinkante, der grüne auf dem Rasen neben dem Weg."""
        best = None
        for i in range(0, 13):
            r = i * REACH / 12
            for k in range(1 if i == 0 else 8 + 2 * i):
                t = 2 * math.pi * k / (8 + 2 * i)
                q = Point(x + r * math.cos(t), z + r * math.sin(t))
                foot = q.buffer(FOOT[model])
                if model == "litter_park":
                    if not self.lawn.contains(foot) or self.path.intersects(foot):
                        continue
                    d = min(self.path.distance(q), 3.0) if not self.path.is_empty else 0.0
                    cost = r + 0.8 * abs(d - 0.6)
                else:
                    if not self.walk.contains(foot):
                        continue
                    cost = r + 1.5 * min(abs(self.edge.distance(q) - EDGE), 1.5)
                if (best is None or cost < best[0]) and self.free(q, model):
                    best = (cost, q)
        if best is None:
            return False
        q = best[1]
        if model == "litter_park":
            a = self.facing(q)
        else:
            n = nearest_points(self.edge, q)[0]
            a = math.atan2(q.y - n.y, q.x - n.x)                         # Einwurf zum Gehweg
        self.mine.append((q.x, q.y, a, model, source))
        return True


def main():
    cache = geo.Path(next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), geo.CACHE))
    g = Town()
    seen = [(x, -y, kind) for x, y, kind in json.load(open(SEEN))["eimer"]]
    osm = [(n["x"], -n["y"]) for n in geo.osm(geo.Frame(), parks.AREA, cache)["nodes"] if n["tags"].get("amenity") == "waste_basket"]
    x0, y0, x1, y1 = parks.AREA
    real = [(x, z, "litter_park" if k == "park" else "litter", "foto") for x, z, k in seen]
    for x, z in osm:
        if x0 < x < x1 and y0 < -z < y1 and all(math.hypot(x - e[0], z - e[1]) > SAME for e in real):
            real.append((x, z, "litter_park" if g.green(x, z) else "litter", "osm"))
    count = {}
    for x, z, model, s in real:
        ok = g.put(x, z, model, s) or g.put(x, z, "litter" if model == "litter_park" else "litter_park", s)
        key = s if ok else s + " (kein Platz)"
        count[key] = count.get(key, 0) + 1
    away, stay = [], 0
    for q in g.world:
        x, z = q["x"], -q["y"]
        near = min((math.hypot(x - e[0], z - e[1]) for e in g.mine), default=1e9)
        if near < NEAR_REAL:
            away.append([q["x"], q["y"]])
        elif g.green(x, z) and g.put(x, z, "litter_park", "regel"):
            away.append([q["x"], q["y"]])
        else:
            stay += 1
            g.old.append((x, z))
    kept = [(q["x"], -q["y"]) for q in g.world if [q["x"], q["y"]] not in away]
    for x, z, a in g.benches:
        if any(math.hypot(x - u, z - v) < GAP for u, v, *_ in g.mine + kept):
            continue
        for side in (1.65, -1.65):
            if g.put(x - math.sin(a) * side, z + math.cos(a) * side, "litter_park", "bank"):
                count["bank"] = count.get("bank", 0) + 1
                break
    props = []
    for x, z, a, model, s in sorted(g.mine):
        e = {"model": model, "x": round(x, 2), "y": round(-z, 2), "yaw": round(-a, 3)}
        if model == "litter_park":
            e["h"] = parks.H
        props.append({**e, "source": s})
    with open(OUT, "w") as f:
        f.write('{"props": [\n' + ",\n".join(json.dumps(q) for q in props) + '\n],\n"weg": ' + json.dumps(away) + "}\n")
    print(f"  {len(props)} Eimer, {sum(q['model'] == 'litter_park' for q in props)} davon grün: {count}; vom Weltbau weg {len(away)}, bleiben {stay}")


if __name__ == "__main__":
    main()
