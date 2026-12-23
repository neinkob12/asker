#!/usr/bin/env python3
"""Verdeckungskörper der Häuser (Auftrag 56, Leistung): data/occluders.bin

Was hinter einer Häuserzeile liegt, muss die Grafikkarte nicht zeichnen. Dafür braucht Godot grobe, geschlossene Körper, die überall
*kleiner* sind als das, was man sieht: Grundrisse aus placement.json, zusammenhängende Zeilen verschmolzen (sonst blitzt durch die
Fugen, was verdeckt sein sollte), rundum INSET nach innen, in Stufen bis unter die niedrigste Stelle des Dachs. Die Höhe misst das
Skript an den fertigen Häusern (assets/world/buildings.glb), auch Höfe ohne Haus darüber werden ausgespart.

    python3 tools/build_occluders.py        # nach build_world.py (docs/karte.md)

Datei: uint32 Eckenzahl, uint32 Indexzahl, float32 x y z je Ecke, uint32 je Index (Godot-Koordinaten).
"""
import json
import math
import pathlib
import struct

import numpy as np
import shapely
from shapely.geometry import Polygon, box
from shapely.ops import unary_union

ROOT = pathlib.Path(__file__).resolve().parent.parent
INSET = 0.7          # so weit liegen die Wände hinter der sichtbaren Fassade (Nischen, Schaufenster, Erker)
SLACK = 0.4          # und so weit die Oberkante unter dem Dach
GRID = 1.5           # Raster, in dem die Dachhöhe gemessen wird
LAYERS = [5.0, 9.0, 13.0, 17.0]
MIN_AREA = 14.0
FLOOR = -0.5


def read_tiles(paths):
    tiles = {}
    for p in paths:
        tiles.update(read_glb(p))
    return np.concatenate(list(tiles.values()))


def read_glb(path):
    """Dreiecke je Kachel (Weltlage: die Knoten tragen nur Verschiebungen)."""
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    head = json.loads(raw[20:20 + n])
    data = raw[20 + n + 8:]
    kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}

    def access(i, width):
        a = head["accessors"][i]
        v = head["bufferViews"][a["bufferView"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        t = np.dtype(kinds[a["componentType"]])
        assert v.get("byteStride", t.itemsize * width) == t.itemsize * width
        return np.frombuffer(data, t, a["count"] * width, at).reshape(-1, width)

    tiles = {}
    for node in head["nodes"]:
        if "mesh" not in node:
            continue
        assert "rotation" not in node and "matrix" not in node and "scale" not in node
        shift = np.array(node.get("translation", [0, 0, 0]), np.float64)
        out = []
        for p in head["meshes"][node["mesh"]]["primitives"]:
            v = access(p["attributes"]["POSITION"], 3).astype(np.float64) + shift
            out.append(v[access(p["indices"], 1).ravel().astype(np.int64)].reshape(-1, 3, 3))
        tiles[node["name"]] = np.concatenate(out)
    return tiles


def height_map(tris):
    """Oberste Dachhöhe je Rasterpunkt (nan: kein Haus)."""
    lo = np.floor(tris[:, :, [0, 2]].min((0, 1)) / GRID).astype(int) - 1
    hi = np.ceil(tris[:, :, [0, 2]].max((0, 1)) / GRID).astype(int) + 1
    top = np.full(hi - lo + 1, -1.0)
    a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
    det = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
    for t in np.nonzero(np.abs(det) > 0.002)[0]:
        x0, x1 = np.ceil(tris[t, :, 0].min() / GRID), np.floor(tris[t, :, 0].max() / GRID)
        z0, z1 = np.ceil(tris[t, :, 2].min() / GRID), np.floor(tris[t, :, 2].max() / GRID)
        if x1 < x0 or z1 < z0:
            continue
        ix, iz = np.meshgrid(np.arange(x0, x1 + 1), np.arange(z0, z1 + 1), indexing="ij")
        x, z = ix * GRID, iz * GRID
        u = ((b[t, 2] - c[t, 2]) * (x - c[t, 0]) + (c[t, 0] - b[t, 0]) * (z - c[t, 2])) / det[t]
        v = ((c[t, 2] - a[t, 2]) * (x - c[t, 0]) + (a[t, 0] - c[t, 0]) * (z - c[t, 2])) / det[t]
        w = 1 - u - v
        ok = (u > -1e-6) & (v > -1e-6) & (w > -1e-6)
        y = u * a[t, 1] + v * b[t, 1] + w * c[t, 1]
        i, j = ix[ok].astype(int) - lo[0], iz[ok].astype(int) - lo[1]
        np.maximum.at(top, (i, j), y[ok])
    return top, lo


def polygons(g):
    if g.is_empty:
        return []
    return [p for p in getattr(g, "geoms", [g]) if isinstance(p, Polygon)]


def shop_rooms():
    """Räume aus data/shop_rooms.json mit 60 cm Luft, zur Straße hin offen (x, z)."""
    path = ROOT / "data/shop_rooms.json"
    out = []
    for r in json.loads(path.read_text(encoding="utf-8"))["rooms"] if path.exists() else []:
        c, s, x1, z0, z1 = math.cos(r["yaw"]), math.sin(r["yaw"]), r["w"] / 2 + 0.6, -r["d"] / 2 - 0.6, r["d"] / 2 + 2.0
        out.append(Polygon([(r["x"] + c * x + s * z, r["z"] - s * x + c * z) for x, z in ((-x1, z0), (x1, z0), (x1, z1), (-x1, z1))]))
    return out


def main():
    build([ROOT / "assets/world/buildings.glb"], ROOT / "data/occluders.bin")


def build(paths, out):
    """`paths`: Häuser; spätere Dateien ersetzen gleichnamige Kacheln der früheren (neue Fassaden, build_facades.py)."""
    top, lo = height_map(read_tiles(paths))
    place = json.loads((ROOT / "data/placement.json").read_text())
    houses, holes, skipped = [], [], 0
    for f in place["footprints"]:
        poly = Polygon([(f[i], -f[i + 1]) for i in range(0, len(f) - 1, 2)]).buffer(0)
        inner = poly.buffer(-INSET)
        if inner.is_empty:
            skipped += 1
            continue
        x0, z0, x1, z1 = inner.bounds
        gx, gz = np.meshgrid(np.arange(np.ceil(x0 / GRID), np.floor(x1 / GRID) + 1), np.arange(np.ceil(z0 / GRID), np.floor(z1 / GRID) + 1), indexing="ij")
        gx, gz = gx.ravel(), gz.ravel()
        hit = shapely.contains_xy(inner, gx * GRID, gz * GRID)
        gx, gz = gx[hit].astype(int), gz[hit].astype(int)
        if gx.size == 0:
            skipped += 1
            continue
        y = top[np.clip(gx - lo[0], 0, top.shape[0] - 1), np.clip(gz - lo[1], 0, top.shape[1] - 1)]
        gap = y < 1.0
        for px, pz in zip(gx[gap], gz[gap]):
            holes.append(box((px - 1) * GRID, (pz - 1) * GRID, (px + 1) * GRID, (pz + 1) * GRID))
        if gap.all():
            skipped += 1
            continue
        houses.append((poly, float(y[~gap].min()) - SLACK))
    void = unary_union(holes)
    rooms = unary_union(shop_rooms()) if "neu" in out.name else Polygon()
    verts, index = [], []

    def quad(a, b, y0, y1):
        n = len(verts)
        verts.extend([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])])
        index.extend([n, n + 1, n + 2, n, n + 2, n + 3])

    below = FLOOR
    shapes = []
    for level in LAYERS:
        area = unary_union([p.buffer(0.06, join_style="mitre") for p, h in houses if h >= level])
        area = area.buffer(-0.06 - INSET, join_style="mitre").difference(void).simplify(0.45)
        if level == LAYERS[0]:              # Läden mit echtem Raum (Auftrag 62): unten bleibt die Stelle bis zur Straße frei
            area = area.difference(rooms)
        shapes.append([p for p in polygons(area) if p.area >= MIN_AREA])
    for k, level in enumerate(LAYERS):
        above = unary_union(shapes[k + 1]) if k + 1 < len(LAYERS) else Polygon()
        for p in shapes[k]:
            for ring in [p.exterior, *p.interiors]:
                pts = list(ring.coords)
                for a, b in zip(pts, pts[1:]):
                    quad(a, b, below, level)
        for p in polygons(unary_union(shapes[k]).difference(above)) if shapes[k] else []:
            for t in shapely.constrained_delaunay_triangles(p).geoms:
                n = len(verts)
                verts.extend([(x, level, z) for x, z in list(t.exterior.coords)[:3]])
                index.extend([n, n + 1, n + 2])
        below = level
    v = np.round(np.array(verts, np.float32), 2)
    v, back = np.unique(v, axis=0, return_inverse=True)
    i = back.ravel()[np.array(index)].astype(np.uint32)
    out.write_bytes(struct.pack("<II", len(v), len(i)) + v.astype("<f4").tobytes() + i.astype("<u4").tobytes())
    print(f"{out.name}: {len(houses)} Häuser ({skipped} ausgelassen, {len(holes)} Hofpunkte), {len(i) // 3} Dreiecke, {out.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
