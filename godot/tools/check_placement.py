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
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

CAR_SIZE = {"klein": (3.9, 1.7), "kombi": (4.65, 1.85), "limousine": (4.7, 1.85), "suv": (4.5, 1.95), "van": (5.4, 2.0),
            "taxi": (4.7, 1.85)}
POLES = {"lantern": 0.2, "bollard": 0.15, "hydrant": 0.2, "mailbox": 0.25, "signal": 0.2, "sign_round": 0.1,
         "stopsign": 0.1, "column": 0.3, "bin240": 0.3, "litter": 0.3, "glasscont": 0.7}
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
    plat_u = unary_union(platforms) if platforms else Polygon()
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
        if poly.intersection(carriage_u).area < 0.85 * poly.area:
            bad("Auto nicht auf Fahrbahn", tag)
    tree = STRtree(boxes)
    for i, poly in enumerate(boxes):
        for k in tree.query(poly):
            if k > i and boxes[k].intersection(poly).area > 0.05:
                bad("Auto auf Auto", f"Auto {i} und {k} ({placement['cars'][i]['x']:.1f},{placement['cars'][i]['y']:.1f})")
    for key in ("tram", "bus"):
        item = placement.get(key)
        if item and key == "bus":
            ln, wd = 12.0, 2.55
            ux, uy = math.cos(item["yaw"]), math.sin(item["yaw"])
            vx, vy = -uy, ux
            cx, cy = item["x"] + ux * ln / 2, item["y"] + uy * ln / 2
            bus = Polygon([(cx + ux * ln / 2 + vx * wd / 2, cy + uy * ln / 2 + vy * wd / 2),
                           (cx + ux * ln / 2 - vx * wd / 2, cy + uy * ln / 2 - vy * wd / 2),
                           (cx - ux * ln / 2 - vx * wd / 2, cy - uy * ln / 2 - vy * wd / 2),
                           (cx - ux * ln / 2 + vx * wd / 2, cy - uy * ln / 2 + vy * wd / 2)])
            for k in tree.query(bus):
                if boxes[k].intersects(bus):
                    bad("Bus auf Auto", f"Bus ({item['x']:.1f},{item['y']:.1f}) und Auto {k}")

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
