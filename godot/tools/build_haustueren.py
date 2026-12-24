#!/usr/bin/env python3
"""Farbe und Höhe der gemalten Haustüren für das System `hausleben` (Auftrag 69, docs/hausleben.md).

Die Türen zeichnet der Shader der Wand; ihre Farbe steht in der Wandtafel (data/fassaden.bin), nicht am Bauteil. Dieses Skript sucht zu jedem
Türrahmen (Bauteil `t_*`) die Wand dahinter in houses_neu.glb und schreibt data/hausleben_tueren.bin: je Tür Nummer des Bauteils (uint32),
Farbe (uint32 rgb) und Öffnungshöhe in cm (uint32). Es liest nur. Nach jedem `build_facades.py` neu laufen lassen (vor `--import`).
"""
import json
import os
import struct

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
KINDS = {5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def main():
    raw = open(os.path.join(ROOT, "data/fassaden.bin"), "rb").read()
    names = json.load(open(os.path.join(ROOT, "data/fassaden.json")))["teile"]
    rows, parts = struct.unpack("<II", raw[:8])
    table = np.frombuffer(raw, np.float32, rows * 32, 8).reshape(rows, 32)
    part = np.frombuffer(raw, np.float32, parts * 11, 8 + rows * 128).reshape(parts, 11)
    glb = open(os.path.join(ROOT, "assets/world/houses_neu.glb"), "rb").read()
    n = struct.unpack("<I", glb[12:16])[0]
    j = json.loads(glb[20:20 + n])
    blob = glb[28 + n:]

    def read(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        w = WIDE[a["type"]]
        return np.frombuffer(blob, KINDS[a["componentType"]], a["count"] * w, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)

    tri, row, uv = [], [], []
    for node in j["nodes"]:
        if "mesh" not in node:
            continue
        for p in j["meshes"][node["mesh"]]["primitives"]:
            if j["materials"][p["material"]]["name"] != "fassade":
                continue
            at = read(p["attributes"]["POSITION"]) + np.array(node.get("translation", (0, 0, 0)), np.float32)
            u = read(p["attributes"]["TEXCOORD_0"])
            w = read(p["attributes"]["TEXCOORD_1"])
            idx = read(p["indices"]).reshape(-1, 3)
            nr = np.rint(w[idx[:, 0], 0]).astype(int) + 128 * (np.rint(np.abs(w[idx[:, 0], 1])).astype(int) - 1)
            tri.append(at[idx])
            uv.append(u[idx])
            row.append(nr)
    tri, uv, row = np.concatenate(tri), np.concatenate(uv), np.concatenate(row)
    keep = table[row, 23] >= 0
    tri, uv, row = tri[keep], uv[keep], row[keep]
    a, ab, ac = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    nor = np.cross(ab, ac)
    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
    d00, d01, d11 = (ab * ab).sum(1), (ab * ac).sum(1), (ac * ac).sum(1)
    den = np.maximum(d00 * d11 - d01 * d01, 1e-9)
    out, miss = [], 0
    for i in range(parts):
        if not names[int(part[i, 0])].startswith("t_"):
            continue
        q = part[i, 1:4] + (0, 1.0, 0) - a
        far = np.abs((q * nor).sum(1))
        d20, d21 = (q * ab).sum(1), (q * ac).sum(1)
        v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        ok = np.where((far < 0.4) & (v > -0.01) & (w > -0.01) & (v + w < 1.01))[0]
        best, least = -1, 0.25
        for k in ok:
            t = table[row[k]]
            x = uv[k, 0, 0] + v[k] * (uv[k, 1, 0] - uv[k, 0, 0]) + w[k] * (uv[k, 2, 0] - uv[k, 0, 0])
            off = abs(x - (t[22] + (t[23] + 0.5) * t[20]))
            if off < least:
                best, least = row[k], off
        if best < 0:
            miss += 1
            continue
        out.append((i, int(table[best, 30]), int(table[best, 27]) // 4))
    with open(os.path.join(ROOT, "data/hausleben_tueren.bin"), "wb") as f:
        f.write(np.array(out, np.uint32).tobytes())
    print(len(out), "Türen,", miss, "ohne Wand;", len({c for _, c, _ in out}), "Farben; Höhen", sorted({h for _, _, h in out})[:12])


main()
