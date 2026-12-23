#!/usr/bin/env python3
"""Baut die Ladenfronten der Stadt: data/shop_fronts.bin (Auftrag 56, Teil 2). build_shops.py ruft das am Ende auf.

  python3 godot/tools/shop_city.py       nur die Fronten

Eingabe: `shop_slots` in placement.json (shop_walls.py: welcher Laden an welcher Wand), data/shop_fronts.json (Aussehen) und die Dinge, die schon auf
dem Gehweg stehen. Tische, Schirme und Auslagen fallen einzeln weg, wenn sie im Weg wären: nicht auf der begehbaren Fläche, in einer Türzone,
an Bäumen, Laternen, Autos oder festen Körpern, oder wenn neben ihnen keine 1,5 m Gehweg frei blieben.
"""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import numpy as np
from shapely import points
from shapely.geometry import Point, Polygon, box
from shapely.affinity import rotate, translate
from shapely.strtree import STRtree

from build_shop_rooms import open_rooms
from check_placement import CAR_SIZE, POLES, RADIUS
from shop_fronts import CELL, DATA, DEPTH, Mesh, far_front, far_umbrella, front, gate, joined, load_fronts, outside, rgb, write
from zones import WALK_MIN, DoorZones

WALKABLE = DATA.parent / "assets" / "world" / "walkable.glb"
OUT = DATA / "shop_fronts.bin"


def glb_triangles(path: Path) -> np.ndarray:
    """Dreiecke (n, 3, 2) der ersten Fläche eines GLB in Daten-Koordinaten (x Ost, y Nord)."""
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    base = 20 + size + 8
    prim = doc["meshes"][0]["primitives"][0]

    def read(index, kinds, width):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        at = base + v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(raw, kinds[a["componentType"]], a["count"] * width, at).reshape(-1, width)
    pos = read(prim["attributes"]["POSITION"], {5126: np.float32}, 3)
    idx = read(prim["indices"], {5125: np.uint32, 5123: np.uint16}, 1).reshape(-1, 3)
    p2 = np.stack([pos[:, 0], -pos[:, 2]], 1)
    return p2[idx]


class Pavement:
    """Was auf dem Gehweg frei ist."""

    def __init__(self, placement: dict):
        tris = [Polygon(t) for t in glb_triangles(WALKABLE)]
        self.tris = STRtree(tris)
        self.zones = DoorZones(placement["doors"])
        things = [Point(p["x"], p["y"]).buffer(POLES.get(p["model"], RADIUS.get(p["model"], 0.4))) for p in placement["props"]
                  if p["model"] not in ("manhole", "drain")]
        things += [Point(t["x"], t["y"]).buffer(0.6) for t in placement["trees"]]
        things += [Polygon(list(zip(r[0::2], r[1::2]))) for r, _, _ in placement["solids"]]
        for c in placement["cars"]:
            ln, wd = CAR_SIZE[c["model"]]
            things.append(translate(rotate(box(-ln / 2, -wd / 2, ln / 2, wd / 2), c["yaw"], origin=(0, 0), use_radians=True), c["x"], c["y"]))
        self.things = STRtree(things)
        self.boxes = things

    def walkable(self, xy) -> bool:
        pts = points(np.asarray(xy, float))
        hit = self.tris.query(pts, predicate="intersects")[0]
        return len(np.unique(hit)) == len(pts)

    def free(self, x, y, r, n, door_ok=False) -> bool:
        ring = [(x + math.cos(a) * r, y + math.sin(a) * r) for a in np.linspace(0, math.tau, 8, endpoint=False)]
        if not self.walkable([q for q in ring if (q[0] - x) * n[0] + (q[1] - y) * n[1] > -0.1 * r]):
            return False
        # Danach muss man noch vorbeikommen: ein Streifen von WALK_MIN bleibt begehbar.
        out = [(x + n[0] * (r + k * WALK_MIN / 3), y + n[1] * (r + k * WALK_MIN / 3)) for k in (1, 2, 3)]
        if not self.walkable(out):
            return False
        c = Point(x, y).buffer(r)
        if not door_ok and self.zones.blocked(x, y, r):
            return False
        return not any(self.boxes[k].intersects(c) for k in self.things.query(c))


def main(placement=None) -> dict:
    placement = placement or json.loads((DATA / "placement.json").read_text())
    specs = {f["key"]: f for f in load_fronts()}
    pave = Pavement(placement)
    rooms = open_rooms()                 # Läden mit echtem Raum im Haus (Auftrag 62, tools/build_shop_rooms.py)
    placed, far, items, tables = [], [], [], []
    count = {"Auslage": [0, 0], "Tische und Schirme": [0, 0]}
    for s in placement["shop_slots"]:
        f = {**specs[s["key"]], "corner": s["corner"], "nodoor": s["side"]}
        w, yaw, (nx, ny) = s["w"], s["yaw"], s["n"]
        cx, cy = s["c"]
        x, z = cx, -cy
        cell = (math.floor(x / CELL), math.floor(z / CELL))

        def there(lx, lz):          # Laden-Koordinaten -> Daten
            return cx + math.cos(yaw) * lx + nx * lz, cy + math.sin(yaw) * lx + ny * lz
        door_x = None if s["side"] else s["door_x"]
        if s["side"]:
            f = {**f, "blade": None, "goods": [g for g in f["goods"] if g in ("fruit", "crates", "flowers")], **({} if s["street"] == "Chlodwigplatz" and s.get("turn") != 2 else {"umbrella": None, "tables": None})}
        inner = Mesh() if s["key"] in rooms and not s["side"] else None
        plan = rooms.get(s["key"])
        m, _ = front(f, w, door_x, inner, [[q - plan["door_x"] for q in span] for span in plan["spans"]] if inner is not None else ())
        placed.append((m, x, z, yaw, cell))
        fm = far_front(f, w, door_x)
        goods, out = outside(f, w, door_x)
        keep = []
        for part, lx, lz, r in goods:
            ok = pave.free(*there(lx, max(lz, DEPTH + 0.45)), min(r, 0.45), (nx, ny), door_ok=True)
            count["Auslage"][ok] += 1
            if ok:
                keep.append((part, lx, lz, r))
        for part, lx, lz, r in out:
            ok = pave.free(*there(lx, lz), r, (nx, ny))
            count["Tische und Schirme"][ok] += 1
            if ok:
                placed.append((part, x, z, yaw, cell))
                if getattr(part, "seats", None):
                    spots = [there(*q) for q in [(lx, lz), *part.seats]]
                    tables.append([*(round(v, 2) for v in (spots[0][0], -spots[0][1])), [[round(a, 2), round(-b, 2)] for a, b in spots[1:]]])
                if r < 0.5 and f["umbrella"] and f["umbrella"][2]:
                    far_umbrella(fm, lx, lz, rgb(f["umbrella"][0]))
        far.append((fm, x, z, yaw, cell))
        items.append({"key": s["key"] + (("-seite-" + s["corner"] + ("2" if s.get("turn") == 2 else "")) if s["side"] else ""), "shop": s["key"], "kind": f["kind"], "x": round(x, 3), "z": round(z, 3),
                      "yaw": yaw, "w": w, "door_x": s["door_x"], "gate": gate(f, w, door_x), "goods": joined(keep), **({"inner": inner} if inner else {})})
    info = write(OUT, placed, items, far, tables)
    info["fronten"] = len(items)
    print("Ladenfronten der Stadt:", info, {k: f"{v[1]} von {sum(v)} passen" for k, v in count.items()})
    return info


if __name__ == "__main__":
    main()
