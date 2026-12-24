#!/usr/bin/env python3
"""Findet die Markisen in den fertigen Ladenfronten (Auftrag 69, docs/hausleben.md) und schreibt data/hausleben_markisen.bin.

  python3 godot/tools/build_markisen.py          nach build_shops.py / shop_city.py; liest nur, die Welt bleibt, wie sie ist

Die alten Markisen sind fest in die Netze der Zellen gebacken (data/shop_fronts.bin). Damit das Spiel bewegliche an ihre Stelle setzen kann,
steht hier je Markise: Lage und Maße in Laden-Koordinaten, Farben, der Schriftzug des Volants als Netz und die Ecken im Netz der Zelle
(nah und fern), die dafür verschwinden. Gesucht wird nach Ort, Farbe und Normale der Flächen, die `awning` in shop_fronts.py baut:
Passt etwas nicht zusammen, bricht das Werkzeug ab statt Löcher in Fronten zu schneiden.

Am Vorzeige-Platz (Auftrag 68) stehen neue Fronten mit eigenen festen Markisen (data/platz_fronten.bin). Auch deren Ecken stehen hier, je Netz
unter "platz"; gefunden mit derselben Funktion, die sie gebaut hat (tools/platz/build_fronten.py). Nach dessen Lauf also auch dieses neu starten.

Dateiform: 4 Byte Länge, JSON {"summe": Länge der shop_fronts.bin, "markisen": [{"key", "shop", "kind", "x", "z", "yaw", "a", "b", "top", "corner",
"farben", "zelle", "nah": [[erste, Anzahl]], "fern": […], "schrift": [von, Ecken]}]}, dann float32 x, y je Schrift-Ecke (Dreiecke).
"""
from __future__ import annotations

import json
import math
import random
import struct
import sys
from collections import defaultdict
from pathlib import Path

import brotli
import numpy as np

from shop_fronts import CELL, DATA, DEPTH, Mesh, awning, far_front, load_fronts, rgb, sign, text

OUT = DATA / "hausleben_markisen.bin"
OUTREACH, DROP, VALANCE = 1.35, 0.5, 0.2       # wie in `awning`


def read_fronts():
    raw = (DATA / "shop_fronts.bin").read_bytes()
    n = struct.unpack_from("<I", raw)[0]
    return json.loads(raw[4:4 + n]), raw, 4 + n


def unpack(raw, base, h):
    n = h["n"]
    data = np.frombuffer(brotli.decompress(raw[base + h["at"]:base + h["at"] + h["len"]]), np.uint8)
    pos = data[:n * 8].view(np.uint16).reshape(n, 4)[:, :3].astype(np.float64)
    attr = data[n * 8:n * 16].reshape(n, 8)
    box = np.array(h["box"])
    return box[:3] + pos / 65535.0 * box[3:], attr


class Finder:
    """Ecken eines Netzes nach Ort (2 mm genau) und Farbe."""

    def __init__(self, pos, attr):
        self.pos, self.attr, self.grid = pos, attr, defaultdict(list)
        for i, k in enumerate(map(tuple, np.floor(pos * 50).astype(int))):
            self.grid[k].append(i)

    def find(self, p, col):
        c = np.floor(p * 50).astype(int)
        out = []
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for i in self.grid.get((c[0] + dx, c[1] + dy, c[2] + dz), ()):
                        if np.abs(self.pos[i] - p).max() < 0.0025 and tuple(self.attr[i, :4]) == col:
                            out.append(i)
        return out


def runs(idx):
    out = []
    for i in sorted(idx):
        if out and out[-1][0] + out[-1][1] == i:
            out[-1][1] += 1
        else:
            out.append([i, 1])
    return out


def placed(mesh, x, z, yaw, cell):
    v = np.asarray(mesh.v, float)
    c, s = math.cos(yaw), math.sin(yaw)
    return np.stack([v[:, 0] * c + v[:, 2] * s + x - (cell[0] + 0.5) * CELL, v[:, 1], -v[:, 0] * s + v[:, 2] * c + z - (cell[1] + 0.5) * CELL], 1)


def platz():
    """Netz der neuen Fronten am Platz -> Ecken der festen Markisen."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "platz"))
    import build_fronten as bf
    from scipy.spatial import cKDTree
    raw = (DATA / "platz_fronten.bin").read_bytes()
    n = struct.unpack_from("<I", raw)[0]
    head = json.loads(raw[4:4 + n])
    body = brotli.decompress(raw[4 + n:])
    nets = {d["name"]: d for d in head["netze"]}
    info = json.loads((DATA / "platz_fronten.json").read_text())["fronten"]
    known = {f["key"] for f in info}
    specs = {f["key"]: f for f in load_fronts()}
    found, lost = defaultdict(set), 0
    for s in json.loads((DATA / "placement.json").read_text())["shop_slots"]:
        key = s["key"] + (("-seite-" + s["corner"] + ("2" if s.get("turn") == 2 else "")) if s["side"] else "")
        f = {**specs[s["key"]], "corner": s["corner"]}
        if key not in known or not f["awning"] or f["awning"][0] != "drop":
            continue
        x, z = s["c"][0], -s["c"][1]
        m = bf.Rich()
        bf.awning(m, f, s["w"], bf.sign(bf.Rich(), f, s["w"], random.Random("x")), None)
        m.sync()
        v, _n, _uv, uv2, col, _f = bf.turned(bf.pack_mesh(m), s["yaw"])
        cell = (math.floor(x / bf.CELL), math.floor(z / bf.CELL))
        name = f"wand_{cell[0]}_{cell[1]}"
        d = nets[name]
        pos = np.frombuffer(body, np.float32, d["n"] * 3, d["von"]).reshape(-1, 3)
        have = np.frombuffer(body, np.uint8, d["n"] * 4, d["von"] + d["n"] * 40).reshape(-1, 4)
        mat = np.frombuffer(body, np.float32, d["n"] * 2, d["von"] + d["n"] * 32).reshape(-1, 2)
        want = v + np.array([x - (cell[0] + 0.5) * bf.CELL, 0, z - (cell[1] + 0.5) * bf.CELL])
        for i, near in enumerate(cKDTree(pos).query_ball_point(want, 0.0015)):
            hit = [k for k in near if (have[k] == col[i]).all() and abs(mat[k, 0] - uv2[i, 0]) < 0.01]
            lost += not hit
            found[name].update(hit)
    if lost:
        raise SystemExit(f"{lost} Ecken der Markisen am Platz nicht gefunden: platz_fronten.bin passt nicht zu build_fronten.py")
    print(f"Platz: {len(found)} Netze, {sum(map(len, found.values()))} Ecken in {sum(len(runs(q)) for q in found.values())} Stücken")
    return {k: runs(q) for k, q in found.items()}


def main():
    head, raw, base = read_fronts()
    cells = {(round(c["x"] / CELL - 0.5), round(c["z"] / CELL - 0.5)): i for i, c in enumerate(head["cells"])}
    placement = json.loads((DATA / "placement.json").read_text())
    specs = {f["key"]: f for f in load_fronts()}
    finders, out, letters, missing = {}, [], [], 0
    for s in placement["shop_slots"]:
        f = {**specs[s["key"]], "corner": s["corner"], "nodoor": s["side"]}
        if not f["awning"] or f["awning"][0] != "drop":
            continue
        w, yaw = s["w"], s["yaw"]
        x, z = s["c"][0], -s["c"][1]
        cell = (math.floor(x / CELL), math.floor(z / CELL))
        top = sign(Mesh(), f, w, random.Random("x"))
        m = Mesh()
        awning(m, f, w, top, None)
        plain = Mesh()                       # ohne Schrift: so viele Ecken sind Tuch und Gestänge
        real = {"n": 0}
        hits = {}
        far = Mesh()
        both, bare = far_front(f, w, None if s["side"] else s["door_x"]), far_front({**f, "awning": None}, w, None if s["side"] else s["door_x"])
        assert both.n - bare.n == 12, s["key"]
        for a in ("v", "c", "e"):
            setattr(far, a, getattr(both, a)[bare.n:])
        for level, mesh in (("near", m), ("far", far)):
            k = (cell, level)
            if k not in finders:
                finders[k] = Finder(*unpack(raw, base, head["cells"][cells[cell]][level]))
            finder, found, lost = finders[k], set(), 0
            for p, c in zip(placed(mesh, x, z, yaw, cell), mesh.c):
                got = finder.find(p, tuple(c))
                lost += not got
                found.update(got)
            if lost:
                missing += lost
                print("  fehlt:", s["key"], level, lost, "von", len(mesh.v))
            hits[level] = runs(found)
        corner = f["corner"] or ""
        a, b = -w / 2 if "l" in corner else -w / 2 + 0.1, w / 2 if "r" in corner else w / 2 - 0.1
        cols = f["awning"][1]
        stripes = len(cols) if len(cols) == 3 else max(1, round((b - a) / 0.42)) if len(cols) > 1 else 1
        dark = sum(q * k for q, k in zip(rgb(cols[0]), (0.299, 0.587, 0.114))) < 140
        start = len(letters)
        if w > 3.2:                          # Schriftzug flach, Mitte des Volants bei 0/0
            t = Mesh()
            text(t, "sans" if f["sign"] else "round", f["name"], (0, 0, 0), 0.085, (b - a) * (0.9 if stripes == 1 else 1 / 1.05), (1, 1, 1), 0.0, 0.0)
            for i in t.i:
                letters.append(t.v[i][:2])
        out.append({"key": s["key"] + (("-seite-" + s["corner"] + ("2" if s.get("turn") == 2 else "")) if s["side"] else ""), "shop": s["key"], "kind": f["kind"],
                    "x": round(x, 3), "z": round(z, 3), "yaw": yaw, "a": round(a, 3), "b": round(b, 3), "top": round(top, 3), "corner": corner, "farben": cols,
                    "streifen": stripes, "hell": dark, "zelle": cells[cell], "nah": hits["near"], "fern": hits["far"], "schrift": [start, len(letters) - start]})
    if missing:
        raise SystemExit(f"{missing} Ecken nicht gefunden: shop_fronts.bin passt nicht zu shop_fronts.py")
    h = json.dumps({"summe": len(raw), "platz": platz(), "markisen": out}, ensure_ascii=False, separators=(",", ":")).encode()
    h += b" " * (-len(h) % 4)
    OUT.write_bytes(struct.pack("<I", len(h)) + h + np.asarray(letters, np.float32).tobytes())
    print(f"{len(out)} Markisen, {sum(len(q['nah']) for q in out)} Stücke, {len(letters)} Schrift-Ecken, {OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
