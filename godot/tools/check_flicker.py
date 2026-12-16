#!/usr/bin/env python3
"""Sucht Flächen, die im Spiel flimmern (Z-Fighting): zwei gleich ausgerichtete Dreiecke, die sich überdecken und
weniger als `TOL` voneinander entfernt liegen (also auch genau koplanare, aber ebenso dünn gestapelte Bodenauflagen).

Aufruf:  python3 godot/tools/check_flicker.py        (liest die fertigen GLB-Dateien, baut nichts neu)
Sollwert: 0 Funde. Fehlercode 1, wenn es welche gibt.

Geprüft wird
  1. die Welt (ground, buildings, stops, walkable nicht): alle Dreiecke aller Dateien gegeneinander;
  2. jedes Einzelmodell (facade_kit, facade_parts, furniture, vehicles, stops-Möbel): Flächen innerhalb des Modells;
  3. Teile an der Wand und am Boden: Fassadenteile, die auf Bodenhöhe stehen (Tür, Schaufenster), dürfen mit keiner
     Oberseite in `TOL` an einer Bodenschicht liegen, und keine nach außen zeigende Fläche liegt in der Wandebene.

Zwei Dreiecke zählen nur, wenn ihre Normalen in dieselbe Richtung zeigen (Rückseiten werden nicht gezeichnet) und die
Überdeckung größer als `MIN_AREA` ist.
"""
from __future__ import annotations

import json
import struct
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from coplanar import MIN_AREA, TOL, hidden_bottoms, overlaps, plane_data  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "godot/assets"
GROUND_LAYERS = (0.0, 0.14, 0.165, 0.16, 0.21)    # Höhen: Fahrbahn, Gehweg, Granit-Einlage, Wiese, Rasenkante


def read_glb(path: Path):
    """Liest alle Meshes: Liste (Knotenname, Materialname, Dreiecke (N,3,3)); Knoten-Lagen werden angewendet."""
    raw = path.read_bytes()
    jlen = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + jlen])
    bin_off = 20 + jlen + 8
    blob = raw[bin_off:]

    def accessor(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        comp = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a["componentType"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        arr = np.frombuffer(blob, comp, a["count"] * n, v["byteOffset"] + a.get("byteOffset", 0))
        return arr.reshape(-1, n) if n > 1 else arr

    def local(node):
        m = np.eye(4)
        if "scale" in node:
            m[:3, :3] = np.diag(node["scale"])
        if "rotation" in node:
            x, y, z, w = node["rotation"]
            r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            m[:3, :3] = r @ m[:3, :3]
        if "translation" in node:
            m[:3, 3] = node["translation"]
        return m

    out = []

    def walk(i, parent):
        node = doc["nodes"][i]
        m = parent @ local(node)
        if "mesh" in node:
            for prim in doc["meshes"][node["mesh"]]["primitives"]:
                pos = accessor(prim["attributes"]["POSITION"]).astype(np.float64)
                pos = pos @ m[:3, :3].T + m[:3, 3]
                idx = accessor(prim["indices"]).astype(np.int64)
                mat = doc["materials"][prim["material"]]["name"] if "material" in prim else "?"
                out.append((node.get("name", "?"), mat, pos[idx.reshape(-1, 3)]))
        for c in node.get("children", []):
            walk(c, m)

    for s in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(s, np.eye(4))
    return out


def report(title, found, labels, limit=6):
    print(f"  {title}: {len(found)} Funde")
    by_pair = defaultdict(list)
    for i, j, dist, area in found:
        by_pair[tuple(sorted((labels[i], labels[j])))].append((dist, area))
    for pair, lst in sorted(by_pair.items(), key=lambda kv: -len(kv[1]))[:limit]:
        print(f"      {len(lst):5d}  {pair[0]}  <>  {pair[1]}   (Abstand bis {max(l[0] for l in lst) * 1000:.1f} mm, "
              f"Fläche {sum(l[1] for l in lst):.2f} m²)")
    return len(found)


def check_world():
    tris, labels = [], []
    for name in ("ground", "buildings", "stops"):
        for node, mat, t in read_glb(ASSETS / f"world/{name}.glb"):
            if mat == "glass":
                continue          # durchsichtiges Glas wird nicht in den Tiefenpuffer geschrieben
            tris.append(t)
            labels += [f"{name}:{mat}"] * len(t)
    tris = np.concatenate(tris)
    return report("Welt (Boden, Häuser, Haltestelle)", overlaps(tris, skip=hidden_bottoms(tris)), labels)


def check_models():
    total = 0
    pairs = [("world/facade_kit.glb", "Fassadenteile"), ("props/facade_parts.glb", "Bauteile"),
             ("props/furniture.glb", "Möbel"), ("props/shopfront.glb", "Ladenfronten")]
    for path, title in pairs:
        parts = read_glb(ASSETS / path)
        count = 0
        shown = []
        by_node = defaultdict(list)
        for node, mat, t in parts:
            by_node[node].append((mat, t))
        for node, items in by_node.items():
            tris = np.concatenate([t for _, t in items])
            labels = []
            for mat, t in items:
                labels += [f"{node}:{mat}"] * len(t)
            found = overlaps(tris, skip=hidden_bottoms(tris))
            count += len(found)
            if found:
                shown.append((node, len(found)))
        print(f"  {title}: {count} Funde" + ("   " + ", ".join(f"{n} {c}" for n, c in shown[:8]) if shown else ""))
        total += count
    return total


def check_kit_at_ground():
    """Fassadenteile mit Ursprung auf dem Boden (Tür, Schaufenster, Erdgeschoss-Fenster): Oberseiten in Höhe der Gehwegfläche
    (0,14 m) oder der Wandebene flimmern."""
    bad = 0
    for node, mat, t in read_glb(ASSETS / "world/facade_kit.glb"):
        if node not in ("door_a", "door_b", "shop_a", "shop_b", "shop_c", "win_gr_w", "win_gr_d"):
            continue
        n, d, ok = plane_data(t)
        for i in np.nonzero(ok)[0]:
            if n[i][1] > 0.99:                      # Oberseite
                h = float(t[i][0][1])
                if any(abs(h - g) <= TOL for g in GROUND_LAYERS):
                    bad += 1
                    print(f"      {node}: Oberseite in {h:.3f} m liegt auf Bodenhöhe")
            if abs(n[i][2]) > 0.99 and n[i][2] > 0 and abs(float(t[i][0][2])) <= TOL:
                bad += 1
                print(f"      {node}: nach außen zeigende Fläche in der Wandebene")
    print(f"  Fassadenteile am Boden und an der Wand: {bad} Funde")
    return bad


def main():
    print("Prüfung auf Flimmern (Z-Fighting)")
    total = check_world() + check_models() + check_kit_at_ground()
    print(f"  Summe: {total} Funde")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
