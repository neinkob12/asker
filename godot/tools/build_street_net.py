"""Vollständiges Wegenetz für Leute (Auftrag 56): Gehweg, Fahrbahn und Gleise in Stücken mit gemeinsamen Kanten, dazu die Übergänge.

Aufruf (nach build_world.py, vor bake_navmesh.gd): python3 godot/tools/build_street_net.py

Schreibt data/street_net.json: je Art (`walk`, `cross`, `road`, `rail`) Ecken und konvexe Flächen, und data/crossings.json: Stellen, an
denen Passanten beim Schlendern hinübergehen. bake_navmesh.gd macht daraus vier Navigationsnetze. Sie liegen auf derselben Karte und
grenzen Kante an Kante aneinander; wer nur auf dem Gehweg gehen soll, sucht seinen Weg nur in `walk` (Ebene 1).
"""
from __future__ import annotations

import collections
import json
import math
from pathlib import Path

import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree

import build_world as bw
from build_occluders import read_tiles

ROOT = Path(__file__).resolve().parents[1]
TRACK_FREE = 2.0           # Gehweg erst so weit neben der Gleismitte: die Bahn ist 1,33 m halb breit und stößt sonst Leute an
MARGIN = 0.35              # Abstand der Körpermitte zu allem Festen
GRID = 0.05                # Raster der Ecken
SIMPLE = 0.3               # so weit darf eine Kante beim Vereinfachen wandern
CUT = 40.0                 # Kachel beim Zerlegen
CROSS_HALF = 1.3           # halbe Breite eines Übergangs
CROSS_MIN, CROSS_MAX, ROAD_MAX = 2.5, 32.0, 18.0     # ROAD_MAX: nur Fahrbahn (quer durch den Kreisel geht niemand)
CROSS_GAP = 9.0            # näher beieinander liegt kein zweiter Übergang
ISLAND_MIN = 60.0
FILL_EVERY = 45.0          # an Straßen ohne Übergang in der Nähe kommt alle so viele Meter einer dazu
BIG_PROPS = {"glasscont": 1.0, "cabinet": 0.5, "bollard": 0.12, "lantern": 0.12, "bin240": 0.4, "mailbox": 0.3, "planter": 0.6,
             "planter2": 0.6, "hydrant": 0.2, "planterbox": 0.55, "column": 0.75}
BOLLARDS_NEAR = 110.0      # Poller schneiden das Netz nur am Platz: 900 kleine Löcher in der ganzen Stadt machten es beim Start zu langsam,
                           # um einzelne Pfosten geht WalkBlocks (scripts/obstacles) herum


def ring(r):
    return Polygon(list(zip(r[0::2], r[1::2]))).buffer(0)


def polys(g):
    if hasattr(g, "geoms"):
        return [p for part in g.geoms for p in polys(part)]
    return [g] if g.geom_type == "Polygon" and not g.is_empty else []


def steps(a, b):
    return [a + CUT * k for k in range(1, int((b - a) // CUT) + 1)]


def convex_faces(tris):
    """Dreiecke einer Art, zu konvexen Flächen zusammengefasst (alle Ecken bleiben, damit die Kanten zum Nachbarn passen)."""
    faces = {}
    for i, t in enumerate(tris):
        t = [(round(x, 2), round(y, 2)) for x, y in t]
        if (t[1][0] - t[0][0]) * (t[2][1] - t[0][1]) - (t[1][1] - t[0][1]) * (t[2][0] - t[0][0]) < 0:
            t.reverse()
        faces[i] = t
    owner = {}
    for i, t in faces.items():
        for k in range(3):
            owner[(t[k], t[(k + 1) % 3])] = i
    inner = [e for e in owner if (e[1], e[0]) in owner and e[0] < e[1]]
    inner.sort(key=lambda e: -math.dist(*e))

    def convex(p):
        n = len(p)
        return all((p[(i + 1) % n][0] - p[i][0]) * (p[(i + 2) % n][1] - p[(i + 1) % n][1])
                   - (p[(i + 1) % n][1] - p[i][1]) * (p[(i + 2) % n][0] - p[(i + 1) % n][0]) >= -1e-9 for i in range(n))
    for a, b in inner:
        i, j = owner[(a, b)], owner[(b, a)]
        if i == j:
            continue
        p, q = faces[i], faces[j]
        ka, kb = p.index(b), q.index(a)
        merged = p[ka:] + p[:ka]                 # b ... a
        other = q[kb:] + q[:kb]                  # a ... b
        joined = merged + other[1:-1]
        if len(set(joined)) != len(joined) or len(joined) > 14 or not convex(joined):
            continue
        faces[i] = joined
        del faces[j]
        for k in range(len(joined)):
            owner[(joined[k], joined[(k + 1) % len(joined)])] = i
    return list(faces.values())


def share(face, shape):
    return face.intersection(shape).area / face.area


def main():
    data = bw.load_kiez()
    bw.straighten_stop(data["roads"])
    placement = json.loads((ROOT / "data/placement.json").read_text())
    walkable = walk_union(read_tiles([ROOT / "assets/world/walkable.glb"]))
    lines = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"]]
    rails = unary_union([ln.buffer(bw.BED_HALF + 0.3) for r, ln in lines if r["class"] == "rail"])
    tracks = unary_union([ln.buffer(TRACK_FREE - MARGIN) for r, ln in lines if r["class"] == "rail"])
    streets = unary_union([ln.buffer(r["width"] / 2 + 0.4) for r, ln in lines if r["class"] in bw.VEHICLE_CLASSES])
    area = box(*bw.AREA).buffer(-1.0)
    solid = unary_union([ring(r) for r in placement["footprints"] if len(r) >= 6] + [ring(s[0]) for s in placement["solids"]]
                        + [ring(p).buffer(0.1) for p in placement["stops"]["platforms"] + placement["stops"].get("aprons", [])] + [ring(p) for p in placement["stops"]["solids"]]
                        + [ring(w) for w in placement["water"]]
                        + [Point(t["x"], t["y"]).buffer(0.3, quad_segs=1) for t in placement["trees"]]
                        + [Point(m[0], m[1]).buffer(0.15, quad_segs=1) for m in placement["stops"]["masts"] + placement["stops"].get("lamps", [])])
    # Lücken unter 2 m zwischen parkenden Autos sind zu: da passt niemand sicher durch, und das Netz bleibt klein
    cars = unary_union([bw.car_rect(c) for c in placement["cars"]]).buffer(1.0, join_style="mitre").buffer(-1.0, join_style="mitre")
    big = [p for p in placement["props"] if p["model"] in BIG_PROPS and (p["model"] != "bollard" or math.hypot(p["x"] + 16, p["y"] + 30) < BOLLARDS_NEAR)]
    props = unary_union([Point(p["x"], p["y"]).buffer(BIG_PROPS[p["model"]], quad_segs=1) for p in big])
    ways = streets.union(rails).buffer(0.6).buffer(-0.6)
    whole = walkable.union(ways).buffer(0.3).buffer(-0.3).intersection(area).difference(solid)
    walk = walkable.intersection(area).difference(tracks).buffer(0.01).buffer(-MARGIN, join_style="mitre").simplify(SIMPLE)
    walk = unary_union([p for p in polys(walk) if p.area > 6.0])
    free = whole.difference(cars).difference(props).buffer(-MARGIN, join_style="mitre").simplify(SIMPLE)
    free = unary_union(polys(free))
    # Das Vereinfachen kann eine Kante bis an einen Pfosten rücken: Wo das passiert ist, den Abstand wieder ausschneiden
    posts = [(Point(o["x"], o["y"]), BIG_PROPS[o["model"]]) for o in big]
    posts += [(Point(t["x"], t["y"]), 0.3) for t in placement["trees"]] + [(Point(m[0], m[1]), 0.15) for m in placement["stops"]["masts"] + placement["stops"].get("lamps", [])]
    both = walk.union(free)
    shapely.prepare(both)
    edges = walk.boundary
    tight = [q.buffer((rad + MARGIN) * 1.35, quad_segs=1) for q, rad in posts if both.intersects(q.buffer(rad + MARGIN * 0.6))
             and edges.distance(q) < rad + MARGIN + 0.3]      # mitten auf dem Gehweg gleitet man daran vorbei (`Pedestrian._sidestep`)
    print(f"  Pfosten nachgeschnitten: {len(tight)} von {len(posts)}")
    walk = unary_union([q for q in polys(walk.difference(unary_union(tight))) if q.area > 1.0])
    free = unary_union(polys(free.difference(unary_union(tight))))
    # Fahrbahn nur, wo Fahrbahn oder Gleise sind (sonst blieben an jeder Hauswand Splitter), und nur an den Gehweg heran, nicht hinein
    strip = free.intersection(ways.buffer(MARGIN + 0.25, join_style="mitre")).difference(walk)
    strip = strip.buffer(-0.12, join_style="mitre").buffer(0.17, join_style="mitre").intersection(free.union(walk))
    rest = unary_union([p for p in polys(strip) if p.area > 0.5]).union(walk)
    found = crossings(lines, ways, walk, free, rails, STRtree(
        [Point(p["x"], p["y"]) for p in placement["props"] if p["model"] not in ("manhole", "drain")]))
    cross = unary_union([LineString([c["a"], c["b"]]).buffer(CROSS_HALF, cap_style="flat") for c in found])
    # Bahnsteige (Auftrag 63): Plattform, Rampen und Stufen gehören zu den Übergängen (Ebene 2): Wer ein Ziel hat, verfolgt oder flieht,
    # kommt hinauf, geschlendert wird dort nicht. Verbunden sind sie nur an den Rampenfüßen und Stufen, nie über die Kante.
    deck = decks(placement["stops"], walk)
    cross = cross.union(deck)
    rest = rest.union(deck)
    shapes = [walk, cross, rails.simplify(SIMPLE), rest]
    # Kachel für Kachel: kleine Flächen ohne Löcher, und jede Fläche wird nur mit dem verglichen, was in ihrer Kachel liegt
    grid = [LineString([(x, bw.AREA[1]), (x, bw.AREA[3])]) for x in steps(bw.AREA[0], bw.AREA[2])]
    grid += [LineString([(bw.AREA[0], y), (bw.AREA[2], y)]) for y in steps(bw.AREA[1], bw.AREA[3])]
    net = shapely.union_all([unary_union(polys(shapely.set_precision(s, GRID))).boundary for s in shapes] + grid, grid_size=GRID)
    tris = {k: [] for k in ("walk", "cross", "road", "rail")}
    cells = {}
    for f in polygonize(net):
        if f.area < 0.01:
            continue
        c = f.representative_point()
        key = (int((c.x - bw.AREA[0]) // CUT), int((c.y - bw.AREA[1]) // CUT))
        if key not in cells:
            x0, y0 = bw.AREA[0] + key[0] * CUT, bw.AREA[1] + key[1] * CUT
            cells[key] = [shapely.clip_by_rect(s, x0 - 1, y0 - 1, x0 + CUT + 1, y0 + CUT + 1).buffer(0) for s in (rest, walk, cross, rails)]
        rest_c, walk_c, cross_c, rail_c = cells[key]
        if share(f, rest_c) < 0.5:
            continue
        kind = "walk" if share(f, walk_c) > 0.5 else "cross" if share(f, cross_c) > 0.5 else "rail" if share(f, rail_c) > 0.5 else "road"
        made = [list(t.exterior.coords)[:3] for t in polys(shapely.constrained_delaunay_triangles(f))]
        assert abs(sum(Polygon(m).area for m in made) - f.area) < 0.01 * f.area + 0.05, (kind, f.area)
        tris[kind] += made
    out = {k: convex_faces(t) for k, t in tris.items()}
    # Höfe ohne Zugang und Lücken zwischen parkenden Autos weglassen
    out = drop_islands(out)
    doc = {}
    for kind, faces in out.items():
        index, verts, pol = {}, [], []
        for f in faces:
            row = []
            for v in f:
                if v not in index:
                    index[v] = len(verts) // 2
                    verts += [round(v[0], 2), round(-v[1], 2)]
                row.append(index[v])
            pol.append(row)
        doc[kind] = {"verts": verts, "polys": pol}
        print(f"  {kind}: {len(pol)} Flächen, {len(verts) // 2} Ecken")
    (ROOT / "data/street_net.json").write_text(json.dumps(doc, separators=(",", ":")))
    rows = [[round(c["a"][0], 2), round(-c["a"][1], 2), round(c["b"][0], 2), round(-c["b"][1], 2), int(c["road"]), int(c["rail"])] for c in found]
    (ROOT / "data/crossings.json").write_text(json.dumps({"felder": ["ax", "az", "bx", "bz", "Fahrbahn", "Gleise"], "crossings": rows},
                                                          ensure_ascii=False, separators=(",", ":")))
    print(f"  Übergänge: {len(rows)}, davon über Gleise {sum(r[5] for r in rows)}")


def decks(stops, walk):
    """Begehbare Fläche der Bahnsteige, eingerückt um den Körper, ohne Wartehäuschen, Automaten und Masten."""
    things = unary_union([ring(s) for s in stops["solids"]]).buffer(MARGIN, join_style="mitre")
    masts = unary_union([Point(m[0], m[1]).buffer(0.1 + MARGIN, quad_segs=1) for m in stops["masts"] + stops.get("lamps", [])])
    flats = [ring(p) for p in stops["platforms"]]
    out = []
    for k, flat in enumerate(flats):
        parts = [ring(a) for a in stops["aprons"] if ring(a).distance(flat) < 0.05]
        whole = unary_union([flat] + parts).buffer(0.03).buffer(-0.03)
        inner = [whole.buffer(-MARGIN, join_style="mitre")]
        for a in parts:                        # über den Fuß der Rampe und die unterste Stufe hinaus bis ins Netz des Gehwegs
            c = a.centroid
            box_ = a.minimum_rotated_rectangle
            cs = list(box_.exterior.coords)
            mids = [((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, math.hypot(q[0] - p[0], q[1] - p[1])) for p, q in zip(cs, cs[1:])]
            mx, my, width = max(mids, key=lambda m: flat.distance(Point(m[0], m[1])))      # Kante gegenüber dem Bahnsteig
            dx, dy = mx - c.x, my - c.y
            ln = math.hypot(dx, dy)
            dx, dy = dx / ln, dy / ln
            half = width / 2 - MARGIN
            if half > 0.1:
                out.append(LineString([(mx - dx * (ln + MARGIN), my - dy * (ln + MARGIN)), (mx + dx * (MARGIN + 0.5), my + dy * (MARGIN + 0.5))])
                           .buffer(half, cap_style="flat"))
        out += inner
    return unary_union([p for p in polys(unary_union(out).difference(things).difference(masts).difference(walk)) if p.area > 0.3])


def walk_union(triangles):
    """Grundriss aus den Dreiecken von walkable.glb (Daten: Ost, Nord)."""
    tris = [Polygon([(float(v[0]), -float(v[2])) for v in t]) for t in triangles]
    tris = [t for t in tris if t.area > 1e-6]
    return unary_union([shapely.set_precision(t, 0.001) for t in tris]).buffer(0.01, join_style="mitre").buffer(-0.01, join_style="mitre")


def crossings(lines, ways, walk, free, rails, things):
    """Übergänge: wo ein Fußweg der Karte Fahrbahn oder Gleise quert; dazu gerade hinüber, wo sonst weit und breit keiner ist."""
    out = []
    # Kein Übergang auf eine winzige Insel (Streifen neben einem Bahnsteig): wer dort ankommt, käme nicht weiter
    near = unary_union([p for p in polys(walk) if p.area > ISLAND_MIN]).buffer(0.02)
    # Auf die Insel eines Kreisels geht niemand
    loops = [q for q in polygonize(unary_union([ln for r, ln in lines if r["class"] in bw.VEHICLE_CLASSES and r["class"] != "service"]))
             if q.area < 1500 and 4 * math.pi * q.area / q.length ** 2 > 0.8]
    near = near.difference(unary_union(loops))
    print(f"  Kreisel: {[(round(q.centroid.x), round(-q.centroid.y), round(q.area)) for q in loops]}")
    shapely.prepare(near)
    room = free.buffer(0.1)
    shapely.prepare(room)
    carriage = unary_union([ln.buffer(r["width"] / 2 - 0.2, cap_style="flat") for r, ln in lines if r["class"] in bw.VEHICLE_CLASSES])

    def clear(a, b):
        """Steht nichts im Weg, auch kein Poller, der im Netz kein Loch hat?"""
        return not len(things.query(LineString([a, b]).buffer(0.75), predicate="intersects"))

    def add(ax, ay, dx, dy, half, strict=False):
        """Gerade durch (ax, ay) in Richtung (dx, dy): das Stück zwischen den beiden nächsten Gehwegen."""
        def reach(ex, ey):
            ends = []
            for sgn in (1, -1):
                ray = LineString([(ax, ay), (ax + ex * sgn * half, ay + ey * sgn * half)]).intersection(near)
                if ray.is_empty:
                    return None
                d = Point(ax, ay).distance(ray) + 0.25
                ends.append((ax + ex * sgn * d, ay + ey * sgn * d))
            return ends[1], ends[0]
        best = reach(dx, dy)
        # Schräge Fußwege: lieber auf dem kürzesten Weg hinüber
        for k in range(18):
            other = reach(math.cos(math.pi * k / 18), math.sin(math.pi * k / 18))
            if other and room.contains(LineString(other)) and (best is None or not clear(*best) or math.dist(*other) < 0.75 * math.dist(*best)) \
                    and (clear(*other) or best is None):
                best = other
        if best is None:
            return False
        a, b = best
        seg = LineString([a, b])
        if not CROSS_MIN < seg.length < CROSS_MAX or not room.contains(seg):
            return False
        if strict and not clear(a, b):
            return False
        mid = seg.interpolate(0.5, normalized=True)
        if seg.length > ROAD_MAX and not seg.intersects(rails):
            return False
        if any(mid.distance(o["seg"]) < CROSS_GAP for o in out):
            return False
        out.append({"a": a, "b": b, "seg": seg, "road": seg.intersects(carriage), "rail": seg.intersects(rails)})
        return True
    for r, ln in lines:
        if r["class"] not in ("footway", "pedestrian", "cycleway"):
            continue
        for piece in getattr(ln.intersection(ways), "geoms", [ln.intersection(ways)]):
            if piece.is_empty or piece.length < CROSS_MIN:
                continue
            m = piece.interpolate(0.5, normalized=True)
            p, q = piece.interpolate(0), piece.interpolate(piece.length)
            d = math.hypot(q.x - p.x, q.y - p.y)
            if d < CROSS_MIN or d < piece.length * 0.8 or near.contains(m):
                continue
            add(m.x, m.y, (q.x - p.x) / d, (q.y - p.y) / d, CROSS_MAX)
    print(f"  Übergänge an Fußwegen: {len(out)}")
    for r, ln in lines:
        if r["class"] not in bw.VEHICLE_CLASSES or r["class"] == "service" or ln.length < 30:
            continue
        s = 12.0
        while s < ln.length - 10.0:
            p, q = ln.interpolate(s), ln.interpolate(s + 0.5)
            if all(p.distance(o["seg"]) > FILL_EVERY for o in out):
                d = math.hypot(q.x - p.x, q.y - p.y) or 1.0
                add(p.x, p.y, -(q.y - p.y) / d, (q.x - p.x) / d, 18.0, True)
            s += 3.0
    return out


def drop_islands(out):
    """Nur, was über gemeinsame Kanten am größten Stück hängt: In einen abgeschlossenen Hof käme niemand hinein und keiner heraus."""
    faces = [(k, f) for k, fs in out.items() for f in fs]
    edge = collections.defaultdict(list)
    for i, (_, f) in enumerate(faces):
        for k in range(len(f)):
            edge[frozenset((f[k], f[(k + 1) % len(f)]))].append(i)
    parent = list(range(len(faces)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for own in edge.values():
        for o in own[1:]:
            parent[root(o)] = root(own[0])
    size = collections.Counter()
    for i, (_, f) in enumerate(faces):
        size[root(i)] += Polygon(f).area
    main_, _ = size.most_common(1)[0]
    lost = sum(Polygon(f).area for i, (k, f) in enumerate(faces) if k == "walk" and root(i) != main_)
    total = sum(Polygon(f).area for k, f in faces if k == "walk")
    print(f"  Gehweg ohne Verbindung zum großen Netz (weggelassen): {lost:.0f} von {total:.0f} m²; mehrfache Kanten: {sum(len(v) > 2 for v in edge.values())}")
    kept = {k: [] for k in out}
    for i, (k, f) in enumerate(faces):
        if root(i) == main_:
            kept[k].append(f)
    return kept


if __name__ == "__main__":
    main()
