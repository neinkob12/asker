"""Grüne Straßen (Auftrag 65): Grasstreifen am Bordstein, grüne Mittelstreifen und dichte Baumreihen am Rheinufer.

Vorlage waren freie Straßenfotos (Panoramax, CC BY-SA 4.0, nur angesehen, nichts davon übernommen): Am Ufer liegt zwischen Fahrbahn und Weg ein
3 bis 4 m breiter Grasstreifen mit großen Bäumen alle 7 bis 8 m, dahinter läuft der Weg unter einer zweiten Reihe, und der Mittelstreifen ist Wiese
mit jungen Bäumen. Welche Straße wie viel davon bekommt, steht in `VERGES`; wo Häuser, Läden, Übergänge, Haltestellen oder Gleise sind, bleibt Pflaster.
"""
from __future__ import annotations

import math

import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

from street_dress import DRIVE, frame, line_of, quad, seed_of

# wide: Breite des Streifens am Bordstein, path: Weg dahinter, der frei bleibt, second: zweite Baumreihe hinter dem Weg, gap: Baumabstand
VERGES = {
    "Agrippinaufer": {"wide": 3.4, "path": 3.4, "second": True, "gap": 7.5},
    "Am Bayenturm": {"wide": 3.0, "path": 3.0, "second": True, "gap": 8.0},
    "Bayenstraße": {"wide": 3.0, "path": 3.0, "second": True, "gap": 8.0},
}
MEDIAN_MAX = 13.0           # so breit darf ein Mittelstreifen sein, der ganz grün wird
RIM = 0.45                  # Pflasterrand am Bordstein
STEP = 4.0                  # in solchen Stücken wird geprüft, ob Platz ist


def _rings(shape, least):
    shape = shape.buffer(-0.5).buffer(0.5)
    for g in getattr(shape, "geoms", [shape]):
        if g.geom_type == "Polygon" and g.area > least:
            g = g.simplify(0.08)
            flat = lambda ring: [round(v, 2) for p in list(ring.coords)[:-1] for v in p]
            yield {"ring": flat(shapely.geometry.polygon.orient(g).exterior), "holes": [flat(h) for h in g.interiors]}


def verges(data, blocks, houses, keep_out):
    """Grasstreifen als Einträge für data["green"] und die Bäume dazu. `keep_out`: Haltestellen, Gleise, Platz."""
    roads = [(r, line_of(r)) for r in data["roads"]]
    drive = [(r, l) for r, l in roads if r["class"] in DRIVE + ("service",)]
    tree = STRtree([l for _, l in drive])
    foot = unary_union([l.buffer(r["width"] / 2 + 0.9) for r, l in roads if r["class"] in ("footway", "cycleway", "path", "steps", "pedestrian")])
    ways = unary_union([l.buffer(1.7) for r, l in roads if r["class"] in ("footway", "path", "steps")])
    # nur die Umgebung der grünen Straßen, sonst rechnet das Skript Minuten an der ganzen Stadt
    near = unary_union([l for r, l in roads if r.get("name") in VERGES]).simplify(2.0).buffer(28.0)
    pick = lambda shape: unary_union([g for g in getattr(shape, "geoms", [shape]) if g.intersects(near)]).intersection(near)
    blocks, houses, foot, ways, keep_out = pick(blocks), pick(houses), pick(foot), pick(ways), pick(keep_out)
    free = blocks.difference(houses.buffer(2.6)).difference(keep_out).difference(ways)
    floor = blocks.difference(houses.buffer(0.4)).difference(keep_out)       # hier darf der Weg hinter dem Streifen liegen
    shapely.prepare(free)
    shapely.prepare(floor)
    wheels = unary_union([l.buffer(r["width"] / 2, cap_style="flat") for r, l in drive if l.intersects(near)])
    for shape in (foot, wheels, houses, keep_out):
        shapely.prepare(shape)
    own = [t for t in zip(data["trees"][0::2], data["trees"][1::2]) if near.contains(Point(t))]
    patches, trees = [], []

    def side_road(x, y, name):
        p = Point(x, y)
        return any(drive[k][0].get("name") != name and drive[k][1].distance(p) < drive[k][0]["width"] / 2 + 4.0 for k in tree.query(p.buffer(12.0)))

    def plant(x, y, gap, size, kind):
        p = Point(x, y)
        if foot.distance(p) < 0.6 or wheels.distance(p) < 0.75 or houses.distance(p) < 3.2 or keep_out.distance(p) < 1.0:
            return
        if any(math.hypot(x - a, y - b) < gap - 1.2 for a, b in own):
            return
        rng = seed_of("allee", round(x, 1), round(y, 1))
        own.append((x, y))
        trees.append({"x": round(x, 2), "y": round(y, 2), "variant": kind, "height": round(rng.uniform(*size), 2), "yaw": round(rng.uniform(0, 6.283), 2)})

    for r, line in roads:
        v = VERGES.get(r.get("name"))
        if v is None or r["class"] not in DRIVE or line.length < 12:
            continue
        name, hw = r["name"], r["width"] / 2
        for side in (1, -1):
            s, run = 2.0, 0.0
            while s + STEP < line.length - 1.0:
                x, y, ux, uy = frame(line, s + STEP / 2)
                nx, ny = uy * side, -ux * side
                # Mittelstreifen: gegenüber liegt gleich die andere Fahrbahn derselben Straße
                across = LineString([(x + nx * (hw + 0.5), y + ny * (hw + 0.5)), (x + nx * (hw + MEDIAN_MAX), y + ny * (hw + MEDIAN_MAX))]).intersection(wheels)
                median = not across.is_empty and across.distance(Point(x + nx * hw, y + ny * hw)) < MEDIAN_MAX
                wide = min(v["wide"], 99.0) if not median else across.distance(Point(x + nx * hw, y + ny * hw)) / 2 + 0.05
                strip = None
                for w in ([wide] if median else [wide, wide * 0.72, wide * 0.5]):        # ein Weg im Pflaster: der Streifen wird schmaler
                    if w < 0.9:
                        continue
                    q = quad(line, s - 0.05, s + STEP + 0.05, side, hw + RIM, hw + w)
                    if free.contains(q.buffer(-0.06)) and (median or floor.contains(quad(line, s, s + STEP, side, hw + RIM, hw + w + v["path"] - 0.4))):
                        strip, wide = q, w
                        break
                if strip is None or side_road(x + nx * hw, y + ny * hw, name):
                    s += STEP / 2
                    run = 0.0
                    continue
                patches.append(strip)
                if run <= 0.0:
                    t = s + STEP / 2
                    tx, ty, tux, tuy = frame(line, t)
                    kind = sum(map(ord, name)) % 5
                    d = hw + (wide if median else wide * 0.55)
                    plant(tx + tuy * side * d, ty - tux * side * d, v["gap"], (5.0, 7.0) if median else (10.5, 14.0), kind)
                    if v["second"] and not median:
                        d = hw + wide + v["path"] + 0.9
                        q = Point(tx + tuy * side * d, ty - tux * side * d)
                        if free.contains(q.buffer(0.8)):
                            plant(q.x, q.y, v["gap"], (9.5, 13.0), kind)
                    run = v["gap"]
                run -= STEP
                s += STEP
    area = unary_union(patches).buffer(0.1).intersection(blocks) if patches else Polygon()
    out = list(_rings(area, 6.0))
    print(f"  Grüne Straßen: {len(out)} Grasstreifen mit {area.area:.0f} m2, {len(trees)} Bäume")
    return out, trees
