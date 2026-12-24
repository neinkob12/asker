#!/usr/bin/env python3
"""Weiche Kanten am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): sagt den Shadern, wie weit es zur nächsten scharfen Kante ist.

  python3 tools/platz/build_kanten.py        schreibt data/platz_kanten.bin

Liest nur (houses_neu.glb, fassade_kit.glb, fassaden.bin), die Häuser selbst bleiben, wie sie sind. In der Datei stehen
  1. je Wand der Wandtafel die Lage ihrer beiden Ecken in Metern entlang der Wand, sofern dort eine Hausecke nach außen steht (sonst weit weg)
  2. je Netz (Leisten der Kacheln am Platz und alle Bauteile) dieselben Dreiecke, jedes mit eigenen Ecken, und je Ecke der Abstand zu den drei
     Kanten seines Dreiecks; 9 = diese Kante ist keine (die Fläche geht dort weiter oder stößt in eine Kehle)
Die Shader biegen damit die Normale auf den letzten Zentimetern um die Ecke und reiben die Farbe ab: Es sieht aus wie eine Fase, kostet aber
kein Dreieck mehr. Nach jedem `build_facades.py` neu laufen lassen."""
import json
import struct
from collections import defaultdict
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
CENTER, REACH = (-3.0, 18.0), 105.0
FAR = 9.0
KINDS = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Glb:
    def __init__(self, path):
        b = path.read_bytes()
        n = struct.unpack_from("<I", b, 12)[0]
        self.doc, self.buf = json.loads(b[20:20 + n]), b[28 + n:]

    def get(self, i):
        a = self.doc["accessors"][i]
        v = self.doc["bufferViews"][a["bufferView"]]
        t, k = np.dtype(KINDS[a["componentType"]]), WIDE[a["type"]]
        off, stride = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or t.itemsize * k
        raw = np.frombuffer(self.buf, np.uint8, count=stride * (a["count"] - 1) + t.itemsize * k, offset=off)
        out = np.lib.stride_tricks.as_strided(raw, (a["count"], t.itemsize * k), (stride, 1)).copy().view(t).reshape(-1, k)
        return out.astype(np.float32) / np.iinfo(t).max if a.get("normalized") else out

    def meshes(self):
        for node in self.doc["nodes"]:
            if "mesh" in node:
                yield node["name"], np.array(node.get("translation", (0, 0, 0))), self.doc["meshes"][node["mesh"]]["primitives"]

    def material(self, prim):
        return self.doc["materials"][prim["material"]]["name"]


def edges(tri):
    """tri: (n, 3, 3). Je Ecke der Abstand zu den Kanten gegenüber von Ecke 0, 1, 2."""
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(n, axis=1)
    nr = n / np.maximum(area, 1e-12)[:, None]
    key = np.round(tri * 2000).astype(np.int64)
    ids = {}
    v = np.array([[ids.setdefault(tuple(p), len(ids)) for p in t] for t in key])
    share = defaultdict(list)
    for t in range(len(tri)):
        for k in range(3):
            a, b = v[t][(k + 1) % 3], v[t][(k + 2) % 3]
            if a != b:
                share[(min(a, b), max(a, b))].append((t, k))
    out = np.full((len(tri), 3, 3), FAR, np.float32)
    sharp = 0
    for (a, b), users in share.items():
        if len(users) != 2:
            continue                                     # offener Rand (liegt an der Wand) oder drei Flächen an einer Naht
        (t0, k0), (t1, k1) = users
        if nr[t0] @ nr[t1] > 0.9 or area[t0] < 1e-9 or area[t1] < 1e-9:
            continue
        if (tri[t1][k1] - tri[t0][(k0 + 1) % 3]) @ nr[t0] > -1e-5:
            continue                                     # Kehle
        sharp += 1
        for t, k in users:
            p, q = tri[t][(k + 1) % 3], tri[t][(k + 2) % 3]
            high = area[t] / max(np.linalg.norm(q - p), 1e-9)
            out[t, :, k] = 0.0
            out[t, k, k] = min(high, FAR - 1)
    return out, sharp


def main():
    houses, kit = Glb(ROOT / "assets/world/houses_neu.glb"), Glb(ROOT / "assets/world/fassade_kit.glb")
    head, blobs, at = {"netze": []}, [], 0

    def push(a):
        nonlocal at
        b = a.tobytes()
        blobs.append(b)
        at += len(b)

    raw = (ROOT / "data/fassaden.bin").read_bytes()
    rows = struct.unpack_from("<I", raw)[0]
    corner = np.full((rows, 2), 999.0, np.float32)
    corner[:, 0] = -999.0
    # 1. Hausecken: Enden der Wände mit ihrer Normale; steht die Nachbarwand hinter dieser Ebene, ist es eine Ecke nach außen
    ends = defaultdict(list)
    for name, off, prims in houses.meshes():
        for p in prims:
            if houses.material(p) != "fassade":
                continue
            at_ = p["attributes"]
            pos, nrm = houses.get(at_["POSITION"]) + off, houses.get(at_["NORMAL"])
            uv, uv2 = houses.get(at_["TEXCOORD_0"]), houses.get(at_["TEXCOORD_1"])
            nr = (uv2[:, 0] + 0.5).astype(int) + 128 * ((np.abs(uv2[:, 1]) + 0.5).astype(int) - 1)
            for r in np.unique(nr):
                m = nr == r
                for u in (uv[m, 0].min(), uv[m, 0].max()):
                    e = np.nonzero(m & (np.abs(uv[:, 0] - u) < 0.004))[0]
                    k = e[pos[e, 1].argmin()]
                    other = np.nonzero(m)[0]
                    far = other[np.abs(uv[other, 0] - u).argmax()]
                    ends[(round(float(pos[k, 0]) * 20), round(float(pos[k, 2]) * 20))].append(
                        (int(r), float(u), pos[k, [0, 2]], nrm[k, [0, 2]], pos[far, [0, 2]]))
    count = 0
    for (i, j), here in list(ends.items()):
        near = [e for a in (-1, 0, 1) for b in (-1, 0, 1) for e in ends.get((i + a, j + b), ())]
        for r, u, p, n, far in here:
            for r2, _, p2, n2, far2 in near:
                if r2 != r and np.hypot(*(p2 - p)) < 0.03 and n @ n2 < 0.92 and (far2 - p) @ n < -0.05 and (far - p) @ n2 < -0.05:
                    corner[r, 0 if u < 0.01 else 1] = u          # u beginnt an jeder Wand bei 0
                    count += 1
                    break
    push(corner)
    head["waende"] = rows
    # 2. Leisten am Platz und Bauteile
    def net(name, glb, p, off):
        a = p["attributes"]
        pos = glb.get(a["POSITION"])
        idx = glb.get(p["indices"]).reshape(-1)
        col = glb.get(a["COLOR_0"])
        col = np.concatenate([col, np.ones((len(col), 1), np.float32)], 1) if col.shape[1] == 3 else col
        tri = pos[idx].reshape(-1, 3, 3)
        ctr = tri.mean(1)[:, [0, 2]] + np.asarray(off)[[0, 2]]
        near = np.ones(len(tri), bool) if off is NONE else np.hypot(*(ctr - np.array(CENTER)).T) < REACH
        if not near.any():
            return 0
        d, sharp = edges(tri.astype(np.float64))
        idx, d = idx.reshape(-1, 3)[:, ::-1].reshape(-1), d[:, ::-1]      # glTF wickelt andersherum als Godot; der Abstand wandert mit seiner Ecke
        head["netze"].append({"name": name, "von": at, "n": len(tri) * 3})
        push(pos[idx].astype(np.float32))
        push(np.round(np.clip(col[idx], 0, 1) * 255).astype(np.uint8))
        push(glb.get(a["NORMAL"])[idx].astype(np.float32))      # der Schattenabstand der Lichter rechnet mit ihnen
        half = np.zeros((len(tri) * 3, 4), np.float16)
        half[:, :3] = d.reshape(-1, 3)
        half[:, 3] = 2.0                                 # Merkmal: dieses Netz kennt seine Kanten
        push(half)
        print(f"  {name}: {len(tri)} Dreiecke, {sharp} Kanten")
        return len(tri)

    total = 0
    for name, off, prims in houses.meshes():
        for p in prims:
            if houses.material(p) == "zier":
                total += net(name, houses, p, off)
    for name, _, prims in kit.meshes():
        if not name.endswith("_m"):
            total += net("teil:" + name, kit, prims[0], NONE)
    import brotli
    body = b"".join(blobs)
    head["roh"] = len(body)
    h = json.dumps(head, separators=(",", ":")).encode()
    h += b" " * (-len(h) % 4)
    out = ROOT / "data/platz_kanten.bin"
    out.write_bytes(struct.pack("<I", len(h)) + h + brotli.compress(body, quality=9))
    print(f"{out.name}: {out.stat().st_size // 1024} KB, {count} Hausecken, {total} Dreiecke")


NONE = np.zeros(3)
if __name__ == "__main__":
    main()
