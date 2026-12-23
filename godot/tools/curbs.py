#!/usr/bin/env python3
"""Bordsteine als einzelne Steine (Auftrag 66, H).

Zwei Teile:
1. `round_corners` und `band` für build_world.py: Ecken und Inseln bekommen einen Radius, und der Gehwegbelag endet 15 cm vor der Kante. Dort liegt
   der Stein. In der Ferne sind Wand und Band einfache Flächen (Material "curb"), die Kollision bleibt 0,14 m hoch mit senkrechter Kante.
2. Als Skript nach build_world.py:  python3 godot/tools/curbs.py
   Liest die Bordsteinwände aus assets/world/ground.glb, teilt sie in Steine und schreibt data/curbs.bin. Daraus baut scripts/curb_stones.gd in der
   Nähe des Spielers die echten Steine. Fehlt die Datei, bleibt es überall bei der einfachen Kante.

data/curbs.bin (little endian): u32 Kennung, u32 Zellen, u32 Steine, f32 Zellgröße; je Zelle i16 cx, i16 cz, u32 erster Stein, u32 Anzahl;
je Stein 16 Byte: i16 x0, z0, x1, z1 (2 mm, ab Zellmitte), i16 Winkel der Normalen am Anfang und Ende (1/10000 rad), u8 Gehrung x 100, u8 dasselbe am
Ende, u8 Marken, u8 Würfel.
"""
from __future__ import annotations

import json
import math
import struct
import sys
import zlib
from pathlib import Path

import numpy as np
import shapely
from scipy.spatial import cKDTree
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[1]
GROUND = ROOT / "assets/world/ground.glb"
OUT = ROOT / "data/curbs.bin"

WIDTH = 0.15                # Breite des Steins (Oberseite)
RADIUS = 0.5                # Rundung der Ecken
ISLAND_AREA = 60.0          # kleinere Flächen sind Inseln: Radius nach ihrer Breite
ISLAND_RADIUS = 1.0
CELL = 32.0
LENGTH = 1.0                # Länge eines Steins, in Kurven kürzer
JOIN = 0.16                 # so weit dürfen zwei Wandstücke auseinanderliegen (kurze Stücke fehlen im Modell)
ISLAND_RING = 30.0          # kürzere geschlossene Züge sind Inseln in der Fahrbahn: Asphalt bis an den Stein, keine Rinne
CORNER = math.radians(14)   # ab hier liegt an der Ecke eine Fuge
MAGIC = 0x31425543          # "CUB1"

GUTTER, LAWN, RAMP, CURVE = 1, 2, 4, 8


def _parts(geom):
    return [g for g in (geom.geoms if hasattr(geom, "geoms") else [geom]) if isinstance(g, Polygon) and not g.is_empty]


def _open(poly, r):
    """Ausspringende Ecken mit Radius r; schmale Stücke, die dabei verloren gingen, bleiben, wie sie waren."""
    soft = poly.buffer(-r, quad_segs=5).buffer(r, quad_segs=5)
    keep = [p for p in _parts(poly.difference(soft)) if p.area > 3.0 * r * r]
    return unary_union([soft] + keep) if keep else soft


def round_corners(blocks, inside):
    """`inside`: Bereich ohne Kartenrand, nur dort wird gerundet (am Rand gibt es keinen Bordstein)."""
    out = []
    for p in _parts(blocks):
        r = RADIUS
        if p.area < ISLAND_AREA:
            wide = shapely.maximum_inscribed_circle(p, tolerance=0.05).length
            r = min(ISLAND_RADIUS, 0.6 * wide)
        if r > 0.05:
            out.append(_open(p, r).simplify(0.008))
        else:
            out.append(p)
    soft = unary_union(out)
    return unary_union([soft, blocks.difference(inside)]).buffer(0.001).buffer(-0.001)


def mainland(raised):
    """Ohne die kleinen Inseln in der Fahrbahn: Um sie liegt keine Rinne, der Asphalt geht bis an den Stein."""
    return unary_union([p for p in _parts(raised) if p.exterior.length >= ISLAND_RING])


def band(raised, paving):
    """Streifen des Bordsteins auf der Oberseite des Gehwegs."""
    return paving.difference(raised.buffer(-WIDTH, join_style="mitre", mitre_limit=2.0))


# ---- Steine ----------------------------------------------------------------------------------------------------------

def read_ground(path=GROUND):
    raw = path.read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + n])
    blob = raw[28 + n:]

    def read(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        width = {"VEC3": 3, "SCALAR": 1}[a["type"]]
        return np.frombuffer(blob, kind, a["count"] * width, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)

    out = {}
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            name = doc["materials"][prim["material"]]["name"]
            if name in ("curb", "gutter", "lawn", "sidewalk"):
                pos, nor = read(prim["attributes"]["POSITION"]), read(prim["attributes"]["NORMAL"])
                tri = read(prim["indices"]).reshape(-1, 3)
                out.setdefault(name, []).append((pos[tri], nor[tri[:, 0]]))
    return {k: (np.concatenate([a for a, _ in v]), np.concatenate([b for _, b in v])) for k, v in out.items()}


def walls(curb):
    """Untere Kanten der Wände als Strecken a -> b (Daten: y Norden), die Fahrbahn liegt rechts."""
    tri, nor = curb
    pick = ((tri[:, :, 1] < 0.01).sum(1) == 2) & (np.abs(nor[:, 1]) < 0.3)
    tri, nor = tri[pick], nor[pick]
    low = tri[:, :, 1] < 0.01
    ab = tri[low].reshape(-1, 2, 3)
    a, b = ab[:, 0][:, [0, 2]] * (1, -1), ab[:, 1][:, [0, 2]] * (1, -1)
    n = nor[:, [0, 2]] * (1, -1)
    d = b - a
    turn = d[:, 1] * n[:, 0] - d[:, 0] * n[:, 1] < 0
    a[turn], b[turn] = b[turn].copy(), a[turn].copy()
    return a.astype(float), b.astype(float)


def chains(a, b):
    """Strecken zu Zügen verbinden: jedes Ende sucht den nächsten Anfang."""
    n = len(a)
    dist, idx = cKDTree(a).query(b, k=min(6, n), distance_upper_bound=JOIN)
    pairs = sorted((dist[i, k], i, idx[i, k]) for i in range(n) for k in range(dist.shape[1]) if idx[i, k] < n and idx[i, k] != i)
    nxt, prev = np.full(n, -1), np.full(n, -1)
    for _, i, j in pairs:
        if nxt[i] < 0 and prev[j] < 0:
            nxt[i], prev[j] = j, i
    done = np.zeros(n, bool)
    out = []
    for start in [i for i in range(n) if prev[i] < 0] + list(range(n)):
        if done[start]:
            continue
        run, i = [], start
        while i >= 0 and not done[i]:
            done[i] = True
            run.append(i)
            i = nxt[i]
        closed = i == start
        pts = []
        for k in run:
            for p in (a[k], b[k]):
                if pts and math.dist(pts[-1], p) < 0.03:
                    pts[-1] = (pts[-1] + p) / 2
                else:
                    pts.append(p.copy())
        if closed and len(pts) > 3:
            if math.dist(pts[0], pts[-1]) < 0.03:
                pts.pop()
            pts.append(pts[0].copy())
        if len(pts) >= 2 and sum(math.dist(p, q) for p, q in zip(pts, pts[1:])) > 0.25:
            out.append((np.array(pts), closed and len(pts) > 3))
    return out


def joints(pts, closed, phase):
    """Lage der Fugen entlang des Zugs: an jeder scharfen Ecke eine, dazwischen gleich lange Steine; in Bögen kurze Kurvensteine."""
    d = np.diff(pts, axis=0)
    ln = np.hypot(d[:, 0], d[:, 1])
    s = np.concatenate([[0], np.cumsum(ln)])
    ang = np.arctan2(d[:, 1], d[:, 0])
    turn = np.abs((np.diff(ang) + math.pi) % (2 * math.pi) - math.pi)
    # Krümmung je Ecke: Drehung durch die halben Längen daneben
    bend = np.concatenate([[0], turn / np.maximum((ln[:-1] + ln[1:]) / 2, 0.05), [0]])
    hard = np.concatenate([[False], (turn > CORNER) & ((ln[:-1] + ln[1:]) / 2 > 0.6), [False]])
    cuts, bent = [], []
    run = [0] + [k for k in range(1, len(pts) - 1) if hard[k]] + [len(pts) - 1]
    for i, j in zip(run, run[1:]):
        x = s[i]
        while True:
            # Radius in den nächsten 60 cm
            near = (s[i:j + 1] > x - 0.3) & (s[i:j + 1] < x + 0.7)
            inner = np.where(near, bend[i:j + 1], 0.0)
            if len(inner) > 1:
                inner[0] = inner[-1] = 0.0
            k = float(inner.max()) if len(inner) else 0.0
            want = LENGTH * (0.86 + 0.28 * ((phase * 7919 + len(cuts) * 0.618) % 1.0)) if k < 0.04 else min(LENGTH, max(0.24, 0.34 / k))
            left = s[j] - x
            if left < want * 1.45:
                cuts.append(x)
                bent.append(k >= 0.04)
                break
            cuts.append(x)
            bent.append(k >= 0.04)
            x += want
    cuts.append(s[-1])
    return s, np.array(cuts), bent


def stones(ground):
    a, b = walls(ground["curb"])
    gutter = shapely.STRtree(shapely.polygons(ground["gutter"][0][:, :, [0, 2]] * (1, -1)))
    lawn = shapely.STRtree(shapely.polygons(ground["lawn"][0][:, :, [0, 2]] * (1, -1)))
    slope = ground["sidewalk"][1][:, 1] < 0.995
    ramp = shapely.STRtree(shapely.polygons(ground["sidewalk"][0][slope][:, :, [0, 2]] * (1, -1)))
    rows = []
    for pts, closed in chains(a, b):
        s, cut, bent = joints(pts, closed, zlib.crc32(np.round(pts[0], 1).tobytes()) % 1000 / 1000.0)
        p = np.stack([np.interp(cut, s, pts[:, 0]), np.interp(cut, s, pts[:, 1])], 1)
        d = np.diff(p, axis=0)
        ln = np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)
        n = np.stack([d[:, 1], -d[:, 0]], 1) / ln[:, None]           # Fahrbahn rechts
        before, after = np.vstack([n[-1:] if closed else n[:1], n]), np.vstack([n, n[:1] if closed else n[-1:]])
        mid = before + after
        size = np.maximum(np.hypot(mid[:, 0], mid[:, 1]), 1e-6)
        mid /= size[:, None]
        miter = np.clip(1.0 / np.maximum((mid * after).sum(1), 0.4), 1.0, 2.5)
        for k in range(len(d)):
            if ln[k] < 0.04:
                continue
            c = (p[k] + p[k + 1]) / 2
            marks = (CURVE if bent[k] else 0)
            if not (closed and s[-1] < ISLAND_RING) and len(gutter.query(Point(c + n[k] * 0.2), predicate="intersects")):
                marks |= GUTTER
            if len(lawn.query(Point(c - n[k] * 0.3), predicate="intersects")):
                marks |= LAWN
            if len(ramp.query(Point(c + n[k] * 0.12), predicate="intersects")):
                marks |= RAMP
            rows.append((p[k], p[k + 1], mid[k], mid[k + 1], miter[k], miter[k + 1], marks))
    return rows


def pack(rows):
    cells = {}
    for r in rows:
        c = (r[0] + r[1]) / 2
        cells.setdefault((math.floor(c[0] / CELL), math.floor(-c[1] / CELL)), []).append(r)
    head = struct.pack("<IIIf", MAGIC, len(cells), len(rows), CELL)
    table, body, at = b"", bytearray(), 0
    for (cx, cz), list_ in sorted(cells.items()):
        table += struct.pack("<hhII", cx, cz, at, len(list_))
        at += len(list_)
        mx, mz = (cx + 0.5) * CELL, (cz + 0.5) * CELL
        q = lambda v: int(round(max(-32.0, min(32.0, v)) * 500))
        for p0, p1, n0, n1, m0, m1, marks in list_:
            dice = zlib.crc32(struct.pack("<ff", round(p0[0], 1), round(p0[1], 1))) & 255
            body += struct.pack("<hhhhhhBBBB", q(p0[0] - mx), q(-p0[1] - mz), q(p1[0] - mx), q(-p1[1] - mz),
                                int(math.atan2(-n0[1], n0[0]) * 10000), int(math.atan2(-n1[1], n1[0]) * 10000),
                                int(m0 * 100), int(m1 * 100), marks, dice)
    return head + table + bytes(body)


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else GROUND
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT
    rows = stones(read_ground(src))
    data = pack(rows)
    out.write_bytes(data)
    ln = np.array([math.dist(r[0], r[1]) for r in rows])
    m = np.array([r[6] for r in rows])
    print(f"curbs.bin: {len(rows)} Steine, {ln.sum() / 1000:.1f} km, {len(data) / 1024:.0f} KB; Kurvensteine {(m & CURVE > 0).sum()}, "
          f"mit Rinne {(m & GUTTER > 0).sum()}, an Wiesen {(m & LAWN > 0).sum()}, an Absenkungen {(m & RAMP > 0).sum()}, längster {ln.max():.2f} m")


if __name__ == "__main__":
    main()
