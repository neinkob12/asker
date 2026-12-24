"""Freier Durchgang auf dem Gehweg (Auftrag 66): Neben jedem Ding bleibt eine Gasse von mindestens `WIDTH` m offen. Benutzt von build_world.py
(räumt weg, was die Gasse schließt) und von check_streets.py (prüft das Ergebnis). Alles in Daten-Koordinaten (x Ost, y Nord).

Geprüft wird örtlich: Fläche des Gehwegs im Umkreis `REACH`, davon ab alles Feste, eingeschrumpft um die halbe Breite eines Menschen. Zerfällt ein
Stück, das vorher durchging, durch das Ding in zwei Teile oder verschwindet es, versperrt das Ding den Weg. Wo schon ohne das Ding niemand
durchkommt (sehr schmaler Gehweg), ist es nicht schuld.
"""
from __future__ import annotations

from shapely.geometry import Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

WIDTH = 0.9
REACH = 4.0
SMALL = 0.35          # kleinere Restflächen zählen nicht als Weg
# Halbe Breite der Dinge. Reihenfolge = was zuerst weicht (Deko vor dem, was in den Kartendaten steht).
MOVABLE = {"planterbox": 0.55, "planter": 0.5, "planter2": 0.5, "bench": 0.6, "column": 0.75, "cabinet": 0.45, "veh_bike": 0.5, "bikestand": 0.4,
           "ticket": 0.25, "litter": 0.25, "mailbox": 0.3, "bin240": 0.35, "glasscont": 0.8}
POSTS = {"lantern": 0.1, "bollard": 0.1, "hydrant": 0.15, "sign_round": 0.05, "sign_square": 0.05, "sign_triangle": 0.05}     # schmal, bleiben stehen
SIZE = {**MOVABLE, **POSTS}


def _ring(r):
    return Polygon(list(zip(r[0::2], r[1::2]))).buffer(0)


def fixed_shapes(placement, stops, car_rect):
    """Was feststeht: Bäume, Autos, Masten und Einbauten der Haltestellen, feste Körper der Welt."""
    out = [Point(t["x"], t["y"]).buffer(0.25) for t in placement["trees"]] + [car_rect(c) for c in placement["cars"]]
    out += [Point(m[0], m[1]).buffer(0.12) for m in stops["masts"] + stops["lamps"]] + [_ring(p) for p in stops["solids"]]
    out += [_ring(s[0]) for s in placement.get("solids", [])]
    return [f for f in out if not f.is_empty]


def _parts(g):
    if hasattr(g, "geoms"):
        return [p for q in g.geoms for p in _parts(q)]
    return [g] if g.geom_type == "Polygon" and g.area > SMALL else []


def _shuts(open_, blob, ring):
    for part in _parts(open_):
        if not part.intersects(blob) or part.distance(ring) > 0.05:
            continue
        rest = [p for p in _parts(part.difference(blob)) if p.distance(ring) < 0.05]
        if len(rest) != 1:
            return True
    return False


def blocking(walk, fixed, props):
    """Nummern der Dinge in `props`, die weichen müssen, damit überall `WIDTH` m frei bleiben. `fixed`: Formen, die feststehen (Bäume, Masten …)."""
    half = WIDTH / 2
    fixed_tree = STRtree(fixed)
    spots = [Point(p["x"], p["y"]) for p in props]
    tree = STRtree(spots)
    walks = _parts(walk)
    walk_tree = STRtree(walks)
    order = {m: i for i, m in enumerate(MOVABLE)}
    gone = set()
    for k in sorted((k for k, p in enumerate(props) if p["model"] in MOVABLE), key=lambda k: (order[props[k]["model"]], k)):
        disc = spots[k].buffer(REACH)
        near = [walks[i] for i in walk_tree.query(disc, predicate="intersects")]
        if not near:
            continue
        things = [fixed[i] for i in fixed_tree.query(disc.buffer(1.0), predicate="intersects")]
        things += [spots[i].buffer(SIZE[props[i]["model"]], quad_segs=4) for i in tree.query(disc.buffer(1.0), predicate="intersects")
                   if i != k and i not in gone and props[i]["model"] in SIZE]
        ground = unary_union(near).intersection(disc.buffer(1.0)).difference(unary_union(things)).buffer(-half).intersection(disc)
        if _shuts(ground, spots[k].buffer(SIZE[props[k]["model"]] + half, quad_segs=6), disc.exterior):
            gone.add(k)
    return sorted(gone)
