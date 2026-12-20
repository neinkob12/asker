#!/usr/bin/env python3
"""Baut die Daten der Ego-Hand (data/hand_arm.json) aus einem frei nutzbaren Low-Poly-Armmodell.

Aufruf (aus der Repo-Wurzel, braucht das Python-Paket `bpy`):  python3 godot/tools/build_hands.py

Quelle: `tools/hands_src/arms_low_poly.blend` ("Low Poly Arms Rigged" von DevMops, OpenGameArt, CC0; Herkunft in
`assets/LIZENZ.md`). Das Modell ist von Hand modelliert (265 Ecken je Arm) und hat genau die Form, die man aus Low-Poly-Spielen
in Ego-Sicht kennt. Aus der Datei wird nur der rechte Arm bis zum Ellbogen gelesen; die linke Hand spiegelt `HandMesh`.

Ausgabe im Maß und in der Lage der Hände des Spiels: Ursprung am Handgelenk, Finger nach -Z, Handrücken +Y, Daumen der
rechten Hand bei -X. Die Gewichte des Modells (Rigify, Gruppen `DEF-…`) werden auf die 16 Knochen von `HandMesh` gelegt:
0 Handgelenk (dazu Unterarm und Mittelhand), je Finger drei (Zeige-, Mittel-, Ring-, kleiner Finger), Daumen drei.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools/hands_src/arms_low_poly.blend"
OUT = ROOT / "data/hand_arm.json"

SCALE = 0.66           # Modell-Einheit -> Meter: Hand rund 22 cm lang (bewusst etwas groß), Unterarm rund 33 cm
ELBOW_MARGIN = 0.05    # so weit hinter dem Ellbogen (Modell-Einheiten) bleibt der Arm, den Rest verdeckt der Oberarm des Spiels
FINGERS = ["f_index", "f_middle", "f_ring", "f_pinky"]


def main() -> None:
    bpy.ops.wm.open_mainfile(filepath=str(SRC))
    arm = bpy.data.objects["Arm"]
    rig = bpy.data.objects["rig"]
    bones = rig.data.bones
    wrist = bones["DEF-hand.R"].head_local.copy()
    elbow_y = bones["DEF-forearm.R"].head_local.y

    def conv(p) -> list[float]:
        return [round(-(p.x - wrist.x) * SCALE, 5), round((p.z - wrist.z) * SCALE, 5), round((p.y - wrist.y) * SCALE, 5)]

    def conv_n(n) -> list[float]:
        return [round(-n.x, 4), round(n.z, 4), round(n.y, 4)]

    bone_of: dict[str, int] = {}
    chains: list[list[list[float]]] = []      # je Kette (4 Finger, Daumen) vier Punkte: drei Gelenke und die Spitze
    for fi, name in enumerate(FINGERS + ["thumb"]):
        pts = []
        for j in range(3):
            b = bones["DEF-%s.%02d.R" % (name, j + 1)]
            bone_of[b.name] = 1 + 3 * fi + j
            pts.append(conv(b.head_local))
            if j == 2:
                pts.append(conv(b.tail_local))
        chains.append(pts)

    mesh = arm.data
    groups = {g.index: g.name for g in arm.vertex_groups}
    weights: list[dict[int, float]] = []
    for v in mesh.vertices:
        acc: dict[int, float] = {}
        for g in v.groups:
            if g.weight <= 0.0:
                continue
            idx = bone_of.get(groups[g.group], 0)
            acc[idx] = acc.get(idx, 0.0) + g.weight
        if not acc:
            acc = {0: 1.0}
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        total = sum(w for _, w in top)
        weights.append({i: w / total for i, w in top})

    verts = [conv(v.co) for v in mesh.vertices]
    norms = [conv_n(v.normal) for v in mesh.vertices]
    tris: list[list[int]] = []
    for poly in mesh.polygons:
        ids = list(poly.vertices)
        if all(mesh.vertices[i].co.y > elbow_y + ELBOW_MARGIN for i in ids):
            continue
        for k in range(1, len(ids) - 1):
            tris.append([ids[0], ids[k + 1], ids[k]])      # Godot: Vorderseite im Uhrzeigersinn
    used = sorted({i for t in tris for i in t})
    remap = {old: new for new, old in enumerate(used)}

    # Umriss des Unterarms: größter Abstand von der Armachse je Scheibe, damit der Ärmel des Spiels außen herum passt
    elbow_z = (elbow_y - wrist.y) * SCALE
    profile = []
    steps = 8
    for k in range(steps + 1):
        z = elbow_z * k / steps
        r = 0.0
        for i in used:
            p = verts[i]
            if p[2] > 0.012 and abs(p[2] - z) <= elbow_z / steps:
                r = max(r, (p[0] ** 2 + p[1] ** 2) ** 0.5)
        profile.append([round(z, 4), round(r, 4)])
    known = [k for k, pr in enumerate(profile) if pr[1] > 0.0]
    for k, pr in enumerate(profile):          # das Modell hat am Unterarm nur wenige Ringe: Lücken aus den Nachbarn füllen
        if pr[1] <= 0.0:
            lo = max([j for j in known if j < k], default=known[0])
            hi = min([j for j in known if j > k], default=known[-1])
            t = 0.0 if hi == lo else (k - lo) / (hi - lo)
            pr[1] = round(profile[lo][1] + (profile[hi][1] - profile[lo][1]) * t, 4)

    out = {
        "source": "Low Poly Arms Rigged, DevMops, OpenGameArt, CC0",
        "elbow_z": round(elbow_z, 4),
        "chains": chains,
        "profile": profile,
        "v": [verts[i] for i in used],
        "n": [norms[i] for i in used],
        "b": [[b for b, _ in sorted(weights[i].items(), key=lambda kv: -kv[1])] for i in used],
        "w": [[round(w, 4) for _, w in sorted(weights[i].items(), key=lambda kv: -kv[1])] for i in used],
        "i": [remap[i] for t in tris for i in t],
    }
    OUT.write_text(json.dumps(out, separators=(",", ":")))
    print("Ecken", len(used), "Dreiecke", len(tris), "Ellbogen z", out["elbow_z"])
    print("Umriss", profile)
    for c in chains:
        print("Kette", c)
    lo = [min(v[a] for v in out["v"]) for a in range(3)]
    hi = [max(v[a] for v in out["v"]) for a in range(3)]
    print("Kasten", lo, hi)


if __name__ == "__main__":
    main()
