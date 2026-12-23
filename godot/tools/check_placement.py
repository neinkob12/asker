#!/usr/bin/env python3
"""Prüft alle aufgestellten Dinge der Welt gegen Fahrbahn, Gleis, Wiese, Bahnsteig, Hauswände und gegeneinander.

Aufruf:  python3 godot/tools/check_placement.py      (baut die Welt neu, schreibt nichts außer den üblichen Dateien)
Wird auch am Ende von build_world.py aufgerufen. Meldet je Regel die Zahl der Verstöße und die ersten Beispiele; Fehlercode 1,
wenn es welche gibt. Regeln (Daten-Koordinaten, Meter):

  Auto        Rechteck (Länge, 1,85 m breit): nicht in Haus, nicht im Gleiskörper, nicht auf dem Gehweg, nicht auf anderem Auto,
              auf einer Fahrbahn, nicht im Bahnsteig
  Mast/Pfosten (Laterne, Poller, Hydrant, Briefkasten, Schilder): auf Gehweg oder Wiese, nicht im Gleiskörper, nicht auf der
              Fahrbahn, 0,3 m von Hauswänden, nicht in Baumstamm (1,0 m) oder Sonnenschirm
  Möbel       Kreis je Art: nicht auf der Fahrbahn, nicht im Gleis, nicht im Haus, Abstand zu anderen Dingen
  Baum        Stamm: nicht im Gleiskörper, nicht auf der Fahrbahn, 1,2 m von Hauswänden
  Bahn        Umriss der Bahn (3,07 m breit) entlang beider Gleise: schneidet keinen Bahnsteig, kein Wartehäuschen, keinen
              Mast, kein Haus, kein Ding; die stehende Bahn hat 5 bis 10 cm Spalt zur Bahnsteigkante; Kante und Gleis
              weichen höchstens 1 Grad voneinander ab (am Halt, wo das Gleis gerade gezogen ist)
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from zones import DoorZones, WALK_MIN, free_width, EXEMPT  # noqa: E402
from stops import GAP, PLATFORM_FROM, TRAM_FRONT, TRAM_HALF, TRAM_REAR  # noqa: E402
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

CAR_SIZE = {"klein": (3.9, 1.7), "kombi": (4.65, 1.85), "limousine": (4.7, 1.85), "suv": (4.5, 1.95), "van": (5.4, 2.0),
            "taxi": (4.7, 1.85), "minivan": (4.77, 1.95)}
POLES = {"lantern": 0.2, "bollard": 0.15, "hydrant": 0.2, "mailbox": 0.25, "signal": 0.2, "sign_round": 0.1, "sign_square": 0.1, "sign_triangle": 0.1, "ticket": 0.3,
         "stopsign": 0.1, "column": 0.75, "bin240": 0.3, "litter": 0.3, "glasscont": 0.7}
RADIUS = {"bench": 0.85, "table": 0.45, "chair": 0.25, "planter": 0.45, "planter2": 0.45, "planterbox": 0.5,
          "bikestand": 0.4, "cabinet": 0.45, "veh_bike": 0.5, "parasol": 0.3}
ON_ROAD_OK = {"manhole", "drain", "bikewreck"}
VEHICLE_ROADS = ("primary", "secondary", "tertiary", "residential", "living_street", "service")
# Paare, die sich überlappen dürfen (Tisch mit Stuhl und Schirm, Mülleimer an Laterne wird getrennt geprüft)
PAIR_OK = {("table", "chair"), ("table", "parasol"), ("chair", "parasol"), ("chair", "chair"), ("chair", "table"),
           ("parasol", "table"), ("parasol", "chair")}


def crown_radius(tree):
    """Krone eines Straßenbaums: Radius in Metern (Modell auf Höhe skaliert, 80 % Breite)."""
    return 2.2 + 0.12 * (tree["height"] - 8.0)


def check(placement, data, walk, track, building_polys, to_poly):
    roads = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"]]
    carriage = [(r, line.buffer(r["width"] / 2, cap_style="flat")) for r, line in roads if r["class"] in VEHICLE_ROADS]
    carriage_u = unary_union([p for _, p in carriage])
    ctree = STRtree([p for _, p in carriage])
    walk_u = walk
    btree = STRtree(building_polys)
    stops = placement.get("stops", {})
    platforms = [Polygon(list(zip(p[0::2], p[1::2]))) for p in stops.get("platforms", [])]
    aprons = [Polygon(list(zip(p[0::2], p[1::2]))) for p in stops.get("aprons", [])]      # Rampen und Stufen
    plat_u = unary_union(platforms + aprons) if platforms else Polygon()
    problems: dict[str, list] = {}

    def bad(rule, text):
        problems.setdefault(rule, []).append(text)

    def near_building(p, dist):
        return any(building_polys[k].distance(p) < dist for k in btree.query(p.buffer(dist + 0.5)))

    # --- Autos
    boxes = []
    for i, c in enumerate(placement["cars"]):
        ln, wd = CAR_SIZE[c["model"]]
        cx, cy, yaw = c["x"], c["y"], c["yaw"]
        ux, uy = math.cos(yaw), math.sin(yaw)
        vx, vy = -uy, ux
        poly = Polygon([(cx + ux * ln / 2 + vx * wd / 2, cy + uy * ln / 2 + vy * wd / 2),
                        (cx + ux * ln / 2 - vx * wd / 2, cy + uy * ln / 2 - vy * wd / 2),
                        (cx - ux * ln / 2 - vx * wd / 2, cy - uy * ln / 2 - vy * wd / 2),
                        (cx - ux * ln / 2 + vx * wd / 2, cy - uy * ln / 2 + vy * wd / 2)])
        boxes.append(poly)
        tag = f"Auto {i} {c['model']} ({cx:.1f},{cy:.1f})"
        if any(building_polys[k].intersects(poly) for k in btree.query(poly)):
            bad("Auto im Haus", tag)
        if track.intersects(poly):
            bad("Auto im Gleiskörper", tag)
        if plat_u.intersects(poly):
            bad("Auto auf Bahnsteig", tag)
        if poly.intersection(walk_u).area > 0.15 * poly.area:
            bad("Auto auf Gehweg", tag)
        # „bay“: Parkbucht im Gehweg (Taxistand), liegt neben der Fahrbahn
        if not c.get("bay") and poly.intersection(carriage_u).area < 0.85 * poly.area:
            bad("Auto nicht auf Fahrbahn", tag)
    tree = STRtree(boxes)
    for i, poly in enumerate(boxes):
        for k in tree.query(poly):
            if k > i and boxes[k].intersection(poly).area > 0.05:
                bad("Auto auf Auto", f"Auto {i} und {k} ({placement['cars'][i]['x']:.1f},{placement['cars'][i]['y']:.1f})")
    for key in ("tram", "bus"):
        item = placement.get(key)
        if item and key == "bus":
            ln, wd = 12.08, 3.12                    # Netz mit Ursprung in der Mitte (assets/vehicles/bus_solo.glb)
            ux, uy = math.cos(item["yaw"]), math.sin(item["yaw"])
            vx, vy = -uy, ux
            cx, cy = item["x"], item["y"]
            bus = Polygon([(cx + ux * ln / 2 + vx * wd / 2, cy + uy * ln / 2 + vy * wd / 2),
                           (cx + ux * ln / 2 - vx * wd / 2, cy + uy * ln / 2 - vy * wd / 2),
                           (cx - ux * ln / 2 - vx * wd / 2, cy - uy * ln / 2 - vy * wd / 2),
                           (cx - ux * ln / 2 + vx * wd / 2, cy - uy * ln / 2 + vy * wd / 2)])
            for k in tree.query(bus):
                if boxes[k].intersects(bus):
                    bad("Bus auf Auto", f"Bus ({item['x']:.1f},{item['y']:.1f}) und Auto {k}")
            if bus.intersection(walk_u).area > 0.02:
                bad("Bus auf Gehweg", f"Bus ({item['x']:.1f},{item['y']:.1f}) {bus.intersection(walk_u).area:.2f} m2")
            if track.intersects(bus):
                bad("Bus im Gleiskörper", f"Bus ({item['x']:.1f},{item['y']:.1f})")
            if plat_u.intersects(bus):
                bad("Bus auf Bahnsteig", f"Bus ({item['x']:.1f},{item['y']:.1f})")
            if any(building_polys[k].intersects(bus) for k in btree.query(bus)):
                bad("Bus im Haus", f"Bus ({item['x']:.1f},{item['y']:.1f})")
            for p in placement["props"]:
                if p["model"] not in ON_ROAD_OK and bus.distance(Point(p["x"], p["y"])) < POLES.get(p["model"], RADIUS.get(p["model"], 0.4)):
                    bad("Bus im Ding", f"Bus und {p['model']} ({p['x']:.1f},{p['y']:.1f})")

    check_tram(placement, data, roads, platforms, building_polys, btree, bad)

    # --- Dinge (Pfosten und Möbel) und Bäume
    items = []   # (art, x, y, r)
    for p in placement["props"]:
        m = p["model"]
        if m in ON_ROAD_OK:
            continue
        r = POLES.get(m, RADIUS.get(m, 0.4))
        items.append((m, p["x"], p["y"], r))
    for t in placement["trees"]:
        items.append(("baum", t["x"], t["y"], 0.4))
    for x, y, r in stops.get("taken", []):
        items.append(("haltestelle", x, y, min(r, 0.6)))
    points = [Point(x, y) for _, x, y, _ in items]
    for (m, x, y, r), pt in zip(items, points):
        tag = f"{m} ({x:.1f},{y:.1f})"
        if m == "haltestelle":
            continue
        circle = pt.buffer(r)
        if track.intersects(circle):
            bad("Ding im Gleiskörper", tag)
        if plat_u.intersects(circle):
            bad("Ding auf Bahnsteig", tag)
        if carriage_u.intersects(pt.buffer(max(r - 0.1, 0.05))) and not walk_u.buffer(0.01).contains(pt):
            bad("Ding auf der Fahrbahn", tag)
        if m != "baum" and not walk_u.buffer(0.1).contains(pt):
            bad("Ding nicht auf Gehweg/Wiese", tag)
        dist_limit = 1.2 if m == "baum" else 0.3
        if m not in ("table", "chair", "parasol", "veh_bike", "cabinet") and near_building(pt, dist_limit):
            bad("Ding an der Hauswand", tag)
        if m in ("table", "chair", "veh_bike", "cabinet", "parasol") and any(building_polys[k].intersects(pt.buffer(0.2))
                                                                    for k in btree.query(pt.buffer(0.3))):
            bad("Ding im Haus", tag)
    tree_idx = STRtree(points)
    for i, (m, x, y, r) in enumerate(items):
        for k in tree_idx.query(points[i].buffer(r + 1.5)):
            if k <= i:
                continue
            m2, x2, y2, r2 = items[k]
            if "haltestelle" in (m, m2):
                if m == "haltestelle" and m2 == "haltestelle":
                    continue
                if math.hypot(x - x2, y - y2) < r + r2:
                    bad("Ding an der Haltestelle", f"{m} ({x:.1f},{y:.1f}) und {m2} ({x2:.1f},{y2:.1f})")
                continue
            if (m, m2) in PAIR_OK:
                # Schirm gegen Pfosten und Bäume prüft unten
                continue
            gap = math.hypot(x - x2, y - y2) - (r + r2)
            if gap < 0.0:
                bad("Ding auf Ding", f"{m} und {m2} ({x:.1f},{y:.1f})")
    # Türzonen und freie Gehwegbreite (zones.py)
    zones = DoorZones(placement.get("doors", []))
    roadside = carriage_u.union(track)
    walls = unary_union(building_polys)
    for p in placement["props"]:
        m = p["model"]
        if m in EXEMPT:
            continue
        r = POLES.get(m, RADIUS.get(m, 0.4))
        tag = f"{m} ({p['x']:.1f},{p['y']:.1f})"
        if zones.blocked(p["x"], p["y"], r):
            bad("Ding in der Türzone", tag)
        if m not in ("chair", "parasol") and free_width(p["x"], p["y"], r, roadside, walls) < WALK_MIN - 1e-6:
            bad("Gehweg schmaler als 1,5 m", tag)
        if m == "bench":
            # Bank an der Wand: schaut von der Wand weg, parallel zu ihr; sonst auf dem Platz (weit von jeder Wand)
            pt = Point(p["x"], p["y"])
            near = walls.distance(pt)
            if near < 1.2:
                from shapely.ops import nearest_points
                q = nearest_points(walls, pt)[0]
                nx, ny = pt.x - q.x, pt.y - q.y
                nl = math.hypot(nx, ny) or 1.0
                if (nx * math.cos(p["yaw"]) + ny * math.sin(p["yaw"])) / nl < 0.97:
                    bad("Bank schaut nicht von der Wand weg", tag)
    # Ladenfronten (shopfront.py): Dinge auf dem Boden gelten wie Möbel, Wandteile nur gegen die Türzone
    sf = placement.get("shopfront", {})
    for kind_i, x, y, h, yaw in sf.get("items", []):
        kind = sf["kinds"][kind_i]
        tag = f"{kind} ({x:.1f},{y:.1f})"
        ground = sf["ground"].get(kind)
        if ground is None:
            if kind not in ("mat",) and zones.blocked(x, y, 0.05):
                bad("Wandteil in der Türzone", tag)
            continue
        r, off = ground
        pt = Point(x, y)
        if zones.blocked(x, y, r):
            bad("Ladendetail in der Türzone", tag)
        if free_width(x, y, r, roadside, walls) < WALK_MIN - 1e-6:
            bad("Gehweg schmaler als 1,5 m (Ladendetail)", tag)
        if carriage_u.intersects(pt.buffer(r)) or track.intersects(pt.buffer(r)):
            bad("Ladendetail auf Fahrbahn/Gleis", tag)
        if walls.distance(pt) < off - 0.06:
            bad("Ladendetail in der Wand", tag)
    for t in placement["trees"]:
        if zones.blocked(t["x"], t["y"], 0.5):
            bad("Baum in der Türzone", f"({t['x']:.1f},{t['y']:.1f})")
    for i, poly in enumerate(boxes):
        if zones.hits(poly):
            bad("Auto in der Türzone", f"Auto {i}")
    # Laternenköpfe und Masten nicht im Baumkopf (Krone ab 2,6 m Höhe, Radius je nach Baumhöhe)
    for t in placement["trees"]:
        crown = crown_radius(t)
        for m, x, y, r in items:
            if m in ("lantern", "signal", "column") and math.hypot(x - t["x"], y - t["y"]) < crown:
                bad("Laterne im Baumkopf", f"{m} ({x:.1f},{y:.1f}) bei Baum ({t['x']:.1f},{t['y']:.1f})")
    # Schirme (Kronen 1,25 m) gegen Pfosten und Bäume
    for m, x, y, r in items:
        if m != "parasol":
            continue
        for m2, x2, y2, r2 in items:
            if m2 in ("lantern", "baum", "hydrant", "bollard", "mailbox", "signal") and math.hypot(x - x2, y - y2) < 1.25 + r2:
                bad("Schirm über Mast/Baum", f"Schirm ({x:.1f},{y:.1f}) und {m2} ({x2:.1f},{y2:.1f})")
    return problems


def tram_rails(roads):
    """Die zwei langen Gleise (wie stops.long_rails), als Linien."""
    out = []
    for r, line in roads:
        if r["class"] == "rail" and line.length > 200:
            out.append(line)
    return out[:2]


def check_tram(placement, data, roads, platforms, building_polys, btree, bad):
    """Umriss der Bahn gegen Bahnsteig, Häuschen, Masten, Häuser; Spalt und Winkel am Halt."""
    stops = placement.get("stops", {})
    rails = tram_rails(roads)
    solids = [Polygon(list(zip(p[0::2], p[1::2]))) for p in stops.get("solids", [])]
    masts = [Point(x, y).buffer(0.09) for x, y in stops.get("masts", [])]
    for li, line in enumerate(rails):
        sweep = line.buffer(TRAM_HALF, cap_style="flat")      # Umriss der Bahn über die ganze Strecke
        for k, plat in enumerate(platforms):
            # Der Bahnsteig des anderen Gleises liegt auf der anderen Seite; zum eigenen Gleis gilt der Spalt unten.
            d = sweep.distance(plat)
            if d < 0.049:
                bad("Bahn im Bahnsteig", f"Gleis {li} und Bahnsteig {k}: Abstand {d * 100:.1f} cm")
        for what, objs in (("Wartehäuschen/Tafel/Automat", solids), ("Mast", masts)):
            for o in objs:
                if sweep.intersects(o):
                    bad(f"Bahn im {what}", f"Gleis {li} bei ({o.centroid.x:.1f},{o.centroid.y:.1f})")
        for k in btree.query(sweep):
            if building_polys[k].intersects(sweep):
                bad("Bahn im Haus", f"Gleis {li}, Haus {k}")
        for p in placement["props"]:
            m = p["model"]
            if m in ON_ROAD_OK:
                continue
            pt = Point(p["x"], p["y"])
            if sweep.distance(pt) < POLES.get(m, RADIUS.get(m, 0.3)) - 0.02 and sweep.distance(pt) < 0.3:
                bad("Ding im Bahnumriss", f"{m} ({p['x']:.1f},{p['y']:.1f}) am Gleis {li}")
    # Die stehende Bahn und ihr Bahnsteig: Spalt 5 bis 10 cm, Kante parallel zum Gleis.
    tram = placement.get("tram")
    if tram and platforms:
        ux, uy = math.cos(tram["yaw"]), math.sin(tram["yaw"])
        vx, vy = -uy, ux
        a, b = TRAM_FRONT, -TRAM_REAR
        body = Polygon([(tram["x"] + ux * a + vx * TRAM_HALF, tram["y"] + uy * a + vy * TRAM_HALF),
                        (tram["x"] + ux * a - vx * TRAM_HALF, tram["y"] + uy * a - vy * TRAM_HALF),
                        (tram["x"] + ux * b - vx * TRAM_HALF, tram["y"] + uy * b - vy * TRAM_HALF),
                        (tram["x"] + ux * b + vx * TRAM_HALF, tram["y"] + uy * b + vy * TRAM_HALF)])
        near = min(platforms, key=lambda p: body.distance(p))
        gap = body.distance(near)
        if not 0.05 <= gap <= 0.10:
            bad("Bahnsteig-Spalt", f"Spalt zwischen Bahn und Bahnsteig {gap * 100:.1f} cm (Soll 5 bis 10 cm)")
        # Die Bahn steht ganz am Bahnsteig: sein Stück längs der Bahn ist länger als sie
        along = lambda pt: (pt[0] - tram["x"]) * ux + (pt[1] - tram["y"]) * uy
        cs = list(near.exterior.coords)
        lo, hi = min(along(c) for c in cs), max(along(c) for c in cs)
        if not (lo <= -TRAM_REAR and hi >= TRAM_FRONT):
            bad("Bahn ragt über den Bahnsteig", f"Bahnsteig von {lo:.1f} bis {hi:.1f} m, Bahn von {-TRAM_REAR:.1f} bis {TRAM_FRONT:.1f} m")
    # Winkel: innere Kante jedes Bahnsteigs gegen das Gleis, an dem er liegt
    import numpy as np
    for k, plat in enumerate(platforms):
        pts = np.array(plat.exterior.coords)[:-1]
        line = min(rails, key=lambda l: l.distance(plat))
        # innere Kante = die Punkte, die dem Gleis am nächsten liegen (erste Hälfte des Rings)
        inner = pts[: len(pts) // 2]
        ds = np.array([line.distance(Point(p)) for p in inner])
        inner = inner[np.abs(ds - PLATFORM_FROM) < 0.02]
        if len(inner) < 3:
            bad("Bahnsteig ohne Kante", f"Bahnsteig {k}")
            continue
        centred = inner - inner.mean(axis=0)
        _, _, vt = np.linalg.svd(centred)
        edge = math.atan2(vt[0][1], vt[0][0])
        s_mid = line.project(Point(inner.mean(axis=0)))
        a_, b_ = line.interpolate(max(s_mid - 1, 0)), line.interpolate(min(s_mid + 1, line.length))
        rail = math.atan2(b_.y - a_.y, b_.x - a_.x)
        diff = abs(math.degrees(math.atan2(math.sin(edge - rail), math.cos(edge - rail))))
        diff = min(diff, 180 - diff)
        if diff > 1.0:
            bad("Bahnsteig schief", f"Bahnsteig {k}: Kante weicht {diff:.2f} Grad vom Gleis ab")


def report(problems, limit=4):
    total = sum(len(v) for v in problems.values())
    for rule, lst in sorted(problems.items()):
        print(f"  [{len(lst):3d}] {rule}: " + "; ".join(lst[:limit]) + (" ..." if len(lst) > limit else ""))
    print(f"  Prüfung der Aufstellung: {total} Verstöße")
    return total


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).parent))
    import build_world
    build_world.main()
