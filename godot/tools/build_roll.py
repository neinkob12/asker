#!/usr/bin/env python3
"""Baut das Wälzen am Boden (Auftrag 66, brennende Personen): CMU-Aufnahme 111_21 „Roll over“ -> assets/characters/people/roll.res

    python3 godot/tools/build_roll.py --in=ORDNER/111_21.bvh [--godot=godot] [--zeigen=1]

Quelle: Carnegie Mellon University Graphics Lab Motion Capture Database (mocap.cs.cmu.edu, frei verwendbar, Nennung erbeten), als BVH von
B. Hahne (github.com/una-dinosauria/cmu-mocap, data/111/111_21.bvh). Die Datei liegt nicht im Repo. Der Clip liegt mit der Hüfte bei
x = z = 0, Kopf nach −Z wie die Schlüsselpose „back“ (`PoseLib`); der Weg zur Seite steht in `travel`.
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np

import mocap_clips as mc
import mocap_source as src
from mocap_retarget import FPS, Body, Rig, smooth
from mocap_source import qaxis, qmul, qrot

HERE = os.path.dirname(os.path.abspath(__file__))
FIGURE = os.path.join(HERE, "../assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf")
NAMES = {"Hips": "Hips", "LowerBack": "Chest", "Spine": "Chest2", "Spine1": "Chest3", "Neck": "Chest4", "Neck1": "Neck", "Head": "Head"}
for side in ("Left", "Right"):
    for a, b in (("UpLeg", "Hip"), ("Leg", "Knee"), ("Foot", "Ankle"), ("ToeBase", "Toe"), ("Shoulder", "Collar"), ("Arm", "Shoulder"),
                 ("ForeArm", "Elbow"), ("Hand", "Wrist"), ("HandIndex1", "Wrist_End")):
        NAMES[side + a] = side + b
CUT = (430, 1200)                # von der linken Seite über den Rücken auf die rechte; der Rückweg ist dieselbe Drehung rückwärts
ONE_WAY = 1.05                   # s: wer brennt, wälzt sich schneller als im Studio
LOW = 0.075                      # so hoch liegen Gelenke mindestens über dem Boden (halbe Dicke eines Arms)


def opt(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--%s=" % name):
            return a.split("=", 1)[1]
    return default


class Cmu:
    """Wie `mocap_source.Bvh`, für die Gelenknamen und die Kanalfolge (Z Y X) der CMU-Dateien"""

    def __init__(self, path):
        names, parents, offs, stack = [], [], [], []
        with open(path) as f:
            for line in f:
                w = line.split()
                if not w:
                    continue
                if w[0] in ("ROOT", "JOINT", "End"):
                    parents.append(stack[-1] if stack else -1)
                    names.append(w[1] if w[0] != "End" else names[stack[-1]] + "#")
                    offs.append([0, 0, 0])
                elif w[0] == "{":
                    stack.append(len(names) - 1)
                elif w[0] == "}":
                    stack.pop()
                elif w[0] == "OFFSET":
                    offs[len(names) - 1] = [float(x) * 0.05644 for x in w[1:4]]       # Einheit der CMU-Dateien: 1/0,45 Zoll
                elif w[0] == "Frame" and w[1] == "Time:":
                    break
            data = np.array(f.read().split(), float)
        chan = [n for n in names if not n.endswith("#")]
        data = data.reshape(-1, 3 + 3 * len(chan))
        n = len(data)
        self.offsets, self.parents = np.array(offs), parents
        self.rot, self.pos = np.zeros((n, len(names), 4)), np.zeros((n, len(names), 3))
        rad = np.radians(data[:, 3:]).reshape(n, len(chan), 3)
        k = 0
        for i, nm in enumerate(names):
            loc = np.tile([0.0, 0, 0, 1], (n, 1))
            if not nm.endswith("#"):
                z, y, x = rad[:, k, 0], rad[:, k, 1], rad[:, k, 2]
                loc = qmul(qmul(qaxis([0, 0, 1], z), qaxis([0, 1, 0], y)), qaxis([1, 0, 0], x))
                k += 1
            p = parents[i]
            self.rot[:, i] = loc if p < 0 else qmul(self.rot[:, p], loc)
            self.pos[:, i] = data[:, :3] * 0.05644 if p < 0 else self.pos[:, p] + qrot(self.rot[:, p], self.offsets[i])
        self.names = [NAMES.get(x, x) for x in names]
        self.idx = {nm: i for i, nm in enumerate(self.names)}


def main():
    rig = Rig(src.Gltf(FIGURE))
    b = Cmu(opt("in", ""))
    if opt("zeigen", ""):
        for i in range(0, len(b.pos), 60):
            up = qrot(b.rot[i:i + 1, b.idx["Chest3"]], np.array([[0, 0, 1.0]]))[0]
            ax = b.pos[i, b.idx["Head"]] - b.pos[i, 0]
            print("%5d Bauch zeigt (%.2f %.2f %.2f)  Kopf %4.0f°  Hüfte %s  tiefster %.2f" % (
                i, *up, np.degrees(np.arctan2(ax[0], ax[2])), np.round(b.pos[i, 0], 2), b.pos[i, :, 1].min()))
        return 0
    a, z = CUT
    g, hips, _ = mc.fetch(rig, b, a, z)
    head = (b.pos[a:z, b.idx["Head"]] - b.pos[a:z, 0]).mean(0)
    q = qaxis([0, 1, 0], np.full(z - a, np.pi - np.arctan2(head[0], head[2])))           # Kopf nach −Z
    g = {k: qmul(q, v) for k, v in g.items()}
    hips = qrot(q, hips)
    # Zeit: gleichmäßig in der Drehung (im Studio liegt die Person zwischendurch still), an den Umkehrstellen weich
    belly = qrot(b.rot[a:z, b.idx["Chest3"]], np.tile([0, 0, 1.0], (z - a, 1)))
    ang = smooth(np.unwrap(np.arctan2(belly[:, 1], belly[:, 0]))[:, None], 12.0, False)[:, 0]
    way = np.cumsum(np.abs(np.gradient(ang))) / np.abs(np.gradient(ang)).sum() * 0.75 + np.linspace(0, 1, z - a) * 0.25
    way = (way - way[0]) / (way[-1] - way[0])
    m = int(round(ONE_WAY * FPS))
    u = np.arange(m) / m
    at = np.interp(0.5 - 0.5 * np.cos(np.pi * u), way, np.arange(z - a))
    at = np.concatenate([at, np.interp(0.5 + 0.5 * np.cos(np.pi * u), way, np.arange(z - a))])
    out = {k: mc.resample(v, np.minimum(at, z - a - 1.001), True) for k, v in g.items()}
    hips = mc.resample(hips, np.minimum(at, z - a - 1.001), False)
    hips = smooth(hips, 1.0, True)
    path = hips * np.array([1, 0, 1])
    keep = len(at)
    # nichts im Boden: ganze Figur heben, wo ein Gelenk zu tief liegt
    probe = Body(rig, out, hips - path, True, np.zeros_like(hips))
    lrot, h = probe.locals(poses(rig))
    lr = np.stack([lrot[n] if n in lrot else np.tile(rig.lrot[i], (keep, 1)) for i, n in enumerate(rig.names)], 1)
    joints = rig.fk(lr, h)[1]
    use = [i for i, n in enumerate(rig.names) if n.startswith("DEF-") and not n.startswith(("DEF-f_", "DEF-thumb"))]
    deep = joints[:, use, 1].min(1)
    lift = smooth(np.maximum(LOW - deep, 0.0)[:, None], 2.0, True)[:, 0]
    local = hips - path
    local[:, 1] += lift
    print("tiefstes Gelenk %.2f m, gehoben um höchstens %.2f m" % (deep.min(), lift.max()))
    body = Body(rig, out, local, True, np.zeros_like(local))
    body.twist()
    rot, h = body.locals(poses(rig))
    travel = path - path[0]
    print("%d Bilder, %.2f s, Weg zur Seite %.2f bis %.2f m, Hüfte %.2f bis %.2f m" % (keep, keep / FPS, travel[:, 0].min(), travel[:, 0].max(), local[:, 1].min(), local[:, 1].max()))
    tmp = os.path.join(tempfile.mkdtemp(), "roll_raw")
    e = {"name": "Roll", "loop": True, "length": keep / FPS, "source": "CMU 111_21", "travel": np.round(np.stack([travel[:, 0], travel[:, 2], travel[:, 0] * 0], 1), 4).tolist(), "tracks": []}
    off = 0
    with open(tmp + ".bin", "wb") as f:
        for name, v in list(rot.items()) + [("hips", h)]:
            raw = np.asarray(v, "<f4").tobytes()
            e["tracks"].append([name, off, len(v)])
            f.write(raw)
            off += len(raw)
    with open(tmp + ".json", "w") as f:
        json.dump({"fps": FPS, "clips": [e], "about": "CMU Graphics Lab Motion Capture Database, Aufnahme 111_21, uebertragen und angepasst"}, f)
    return subprocess.run([opt("godot", "godot"), "--headless", "--path", os.path.dirname(HERE), "--script", "res://tools/pack_mocap.gd", "--",
                           "--in=" + tmp, "--out=res://assets/characters/people/roll.res"], timeout=100).returncode


def poses(rig):
    s = src.Gltf(FIGURE).sample("Idle_Loop", np.array([0.0]))
    return {n: v[0] for (n, p), v in s.items() if p == "rotation" and (n.startswith("DEF-f_") or n.startswith("DEF-thumb"))}


if __name__ == "__main__":
    sys.exit(main())
