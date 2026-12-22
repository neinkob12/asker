#!/usr/bin/env python3
"""Baut die Vektorkarte für Minikarte, große Karte, Straßennamen und Wegsuche (Auftrag 56, Strang hud).

    pip install shapely mapbox_earcut numpy
    python3 godot/tools/build_map_vector.py      # schreibt godot/data/map_view.bin und godot/data/map_net.json

Nach jeder Änderung an den Straßen oder Häusern (`build_world.py`) neu laufen lassen, wie `build_map.py`.

map_view.bin: "KMAP", u32 Länge des JSON-Kopfs, Kopf, dann je Ebene die Punkte (float32 x, z in Godot-Koordinaten) und die
Dreiecke (int32). Der Kopf nennt je Ebene `name`, `verts`, `idx` (Anzahl). Die Farben stehen im Spiel (`scripts/ui/map_view.gd`).
map_net.json: Straßennamen, Wegenetz (Punkte, Kanten mit Klasse und Name) und Beschriftungen der großen Karte.
"""
from __future__ import annotations

import json
import math
import struct
import sys
from collections import defaultdict
from pathlib import Path

import mapbox_earcut as earcut
import numpy as np
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from kiez_data import AREA, load_kiez  # noqa: E402

DATA = HERE.parent / "data"
FRAME = box(*AREA)
MAJOR = ("primary", "secondary")
MINOR = ("residential", "living_street")
SMALL = ("service",)
FOOT = ("footway", "steps", "cycleway", "pedestrian")
DRIVE = MAJOR + MINOR + SMALL
MIN_WIDTH = {"footway": 1.8, "steps": 1.8, "cycleway": 1.8, "service": 3.4, "pedestrian": 3.4}
CLASS_ID = {c: i for i, c in enumerate(MAJOR + MINOR + SMALL + FOOT)}


def join_islands(pts: list[float], edges: list[int]) -> tuple[list[float], list[int], int]:
    """Wegstücke ohne Verbindung (Höfe, Ränder) bekommen die kürzeste Brücke zum großen Netz (als Fußweg), damit jede Route ankommt."""
    n = len(pts) // 2
    root = list(range(n))

    def find(i: int) -> int:
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for e in range(0, len(edges), 4):
        root[find(edges[e])] = find(edges[e + 1])
    added = 0
    while True:
        groups: dict[int, list[int]] = {}
        for i in range(n):
            groups.setdefault(find(i), []).append(i)
        if len(groups) < 2:
            return pts, edges, added
        big = max(groups.values(), key=len)
        best = min(((pts[2 * a] - pts[2 * b]) ** 2 + (pts[2 * a + 1] - pts[2 * b + 1]) ** 2, a, b)
                   for g in groups.values() if g is not big for a in g for b in big)
        edges += [best[1], best[2], CLASS_ID["footway"] if "footway" in CLASS_ID else len(CLASS_ID) - 1, -1]
        root[find(best[1])] = find(best[2])
        added += 1


def poly(ring) -> Polygon | None:
    pts = [(ring[i], ring[i + 1]) for i in range(0, len(ring) - 1, 2)]
    if len(pts) < 3:
        return None
    p = Polygon(pts)
    return p if p.is_valid else p.buffer(0)


def polys(geom):
    if geom is None or geom.is_empty:
        return
    if geom.geom_type == "Polygon":
        yield geom
    elif hasattr(geom, "geoms"):
        for g in geom.geoms:
            yield from polys(g)


def triangulate(geom) -> tuple[np.ndarray, np.ndarray]:
    vs, ix, base = [], [], 0
    for p in polys(geom):
        if p.area < 0.5:
            continue
        rings = [list(p.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in p.interiors]
        flat = np.array([(x, y) for r in rings for x, y in r], dtype=np.float64)
        ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
        tri = earcut.triangulate_float64(flat, ends)
        vs.append(np.stack([flat[:, 0], -flat[:, 1]], axis=1))
        ix.append(tri.astype(np.int64) + base)
        base += len(flat)
    if not vs:
        return np.zeros((0, 2), np.float32), np.zeros(0, np.int32)
    return np.concatenate(vs).astype(np.float32), np.concatenate(ix).astype(np.int32)


def main() -> None:
    kiez = load_kiez()
    placement = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    roads = [r for r in kiez["roads"] if len(r["line"]) >= 4]
    lines = [LineString([(r["line"][i], r["line"][i + 1]) for i in range(0, len(r["line"]) - 1, 2)]) for r in roads]

    def band(classes, extra=0.0):
        out = []
        for r, ln in zip(roads, lines):
            if r["class"] in classes:
                w = max(r.get("width", 4.0), MIN_WIDTH.get(r["class"], 5.0))
                out.append(ln.buffer(w / 2 + extra, quad_segs=4, join_style="round"))
        return unary_union(out).intersection(FRAME)

    major, minor, small, foot = band(MAJOR), band(MINOR), band(SMALL), band(FOOT)
    minor = minor.difference(major)
    small = small.difference(unary_union([major, minor]))
    streets = unary_union([major, minor, small])
    foot = foot.difference(streets)
    casing = unary_union([band(MAJOR, 1.3), band(MINOR, 1.0), band(SMALL, 0.7)]).difference(streets)
    green = unary_union([p for g in kiez.get("green", []) if (p := poly(g["ring"]))]).intersection(FRAME).difference(streets)
    water = unary_union([p for w in kiez.get("water", []) if (p := poly(w["ring"]))]).intersection(FRAME)
    houses = [p.simplify(0.25) for fp in placement["footprints"] if (p := poly(fp)) and p.intersects(FRAME)]
    houses = unary_union(houses).simplify(0.15)
    rail = []
    for wire in placement.get("stops", {}).get("wires", []):
        rail.append(LineString([(wire[i], -wire[i + 2]) for i in range(0, len(wire) - 2, 3)]))
    rail += [ln for r, ln in zip(roads, lines) if r["class"] == "rail"]
    rails = unary_union([ln.buffer(0.55, cap_style="flat") for ln in rail]).simplify(0.1).intersection(FRAME)
    gate = unary_union([p for g in placement.get("gate", {}).get("fill", []) if (p := poly(g))])

    layers = [("green", green.simplify(0.3)), ("water", water), ("foot", foot.simplify(0.15)), ("casing", casing.simplify(0.1)),
              ("small", small.simplify(0.1)), ("minor", minor.simplify(0.1)), ("major", major.simplify(0.1)), ("rail", rails),
              ("houses", houses), ("gate", gate)]
    head, blobs = [], []
    for name, geom in layers:
        v, i = triangulate(geom)
        head.append({"name": name, "verts": len(v), "idx": len(i)})
        blobs += [v.tobytes(), i.tobytes()]
        print(f"  {name:8s} {len(v):6d} Punkte {len(i) // 3:6d} Dreiecke")
    js = json.dumps({"layers": head}).encode()
    js += b" " * (-len(js) % 4)
    (DATA / "map_view.bin").write_bytes(b"KMAP" + struct.pack("<I", len(js)) + js + b"".join(blobs))

    # --- Wegenetz: alle Linien an ihren Kreuzungen geteilt; Klasse und Name von der nächsten Ausgangslinie ---
    keep = [(r, ln) for r, ln in zip(roads, lines) if r["class"] != "rail"]
    tree = STRtree([ln for _, ln in keep])
    noded = unary_union([ln.intersection(FRAME) for _, ln in keep])
    names: list[str] = []
    index: dict[tuple, int] = {}
    pts: list[float] = []
    edges: list[int] = []

    def node(p):
        key = (round(p[0], 1), round(p[1], 1))
        if key not in index:
            index[key] = len(index)
            pts.extend([key[0], round(-key[1], 1)])
        return index[key]

    for seg in noded.geoms:
        mid = seg.interpolate(0.5, normalized=True)
        best = min(tree.query(mid.buffer(0.6)), key=lambda k: (round(keep[k][1].distance(mid), 2), CLASS_ID[keep[k][0]["class"]]), default=None)
        if best is None:
            continue
        r = keep[best][0]
        nm = r.get("name") or ""
        if nm and nm not in names:
            names.append(nm)
        co = list(seg.simplify(0.4).coords)
        for a, b in zip(co, co[1:]):
            ia, ib = node(a), node(b)
            if ia != ib:
                edges += [ia, ib, CLASS_ID[r["class"]], names.index(nm) if nm else -1]

    # --- Beschriftungen: je Straße auf ihren längsten geraden Stücken, mindestens 170 m auseinander ---
    labels = []
    by_name = defaultdict(list)
    for r, ln in keep:
        if r.get("name") and r["class"] in MAJOR + MINOR + ("pedestrian",):
            by_name[r["name"]].append((r, ln))
    from shapely.ops import linemerge
    for nm, items in sorted(by_name.items()):
        merged = linemerge([ln for _, ln in items]) if len(items) > 1 else items[0][1]
        parts = sorted(merged.geoms if hasattr(merged, "geoms") else [merged], key=lambda g: -g.length)
        rank = min(CLASS_ID[r["class"]] for r, _ in items)
        width = len(nm) * 3.6
        placed = []
        for g in parts:
            n = max(1, int(g.length // 260))
            for k in range(n):
                s = g.length * (k + 0.5) / n
                a, b = g.interpolate(max(0, s - width / 2)), g.interpolate(min(g.length, s + width / 2))
                m = g.interpolate(s)
                if not FRAME.buffer(-12).contains(m) or a.distance(b) < min(width * 0.55, 26) or any(m.distance(q) < 170 for q in placed):
                    continue
                ang = math.degrees(math.atan2(-(b.y - a.y), b.x - a.x))
                ang = ang - 180 if ang > 90 else (ang + 180 if ang <= -90 else ang)
                placed.append(m)
                labels.append([nm, round(m.x, 1), round(-m.y, 1), round(ang, 1), rank, round(a.distance(b), 1)])
    pts, edges, bridged = join_islands(pts, edges)
    print(f"  Inseln angebunden: {bridged}")
    net = {"hinweis": "Von tools/build_map_vector.py erzeugt.", "classes": list(CLASS_ID), "drive": len(DRIVE), "names": names, "points": pts,
           "edges": edges, "labels": labels}
    (DATA / "map_net.json").write_text(json.dumps(net, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"  Netz: {len(index)} Punkte, {len(edges) // 4} Kanten, {len(names)} Namen, {len(labels)} Beschriftungen")
    print("  Größe:", (DATA / "map_view.bin").stat().st_size // 1024, "KB und", (DATA / "map_net.json").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
