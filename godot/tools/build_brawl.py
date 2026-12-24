#!/usr/bin/env python3
"""Schläge der Leute (Auftrag 67): CMU-Boxaufnahmen -> assets/characters/people/kampf.res

    python3 godot/tools/build_brawl.py --cache=/ordner [--godot=godot]

Dieselben Aufnahmen wie deine eigenen Fäuste (`build_punches.py`), auf das Skelett der Leute übertragen: nur Wirbelsäule aufwärts, die Beine
gehören weiter dem Gehen und Stehen. Der Treffer liegt immer bei HIT Sekunden (`FIGHT_WINDUP` + `FIGHT_IMPACT` in balance.gd); davor läuft die
Aufnahme langsamer, damit man das Ausholen sieht. Ausgesucht und gestartet wird in `scripts/figures/ped_box.gd`. Beschreibung: docs/schlaegerei.md.
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np

import mocap_clips as mc
import mocap_source as src
from build_punches import fetch, opt
from build_roll import Cmu, FIGURE, HERE
from mocap_retarget import Body, Rig, smooth
from mocap_source import qaxis, qbetween, qinv, qmul, qrot, qslerp

FPS = 60
HIT = 0.59                       # s: hier trifft die Faust (0,27 + 0,32)
FAST = 0.2                       # so lange vor dem Treffer läuft die Aufnahme in echtem Tempo …
SLOW = 0.62                      # … davor in diesem
AFTER = 0.62                     # s nach dem Treffer
FACE = 1.5                       # m: so hoch trifft die Faust (Gesicht des Gegenübers)
LOAD = 0.3                       # rad: so viel mehr dreht sich die Brust beim Ausholen auf (sonst sieht man einen guten Schlag nicht kommen)
CLIPS = {                        # Name: Aufnahme, Hand, Bild des Treffers wie in build_punches.py
    "Jab1": ("14_01", "L", 5335), "Jab2": ("14_02", "L", 753), "Jab3": ("14_03", "L", 5392), "HookL": ("14_02", "L", 1987),
    "Cross1": ("14_01", "R", 2607), "Cross2": ("14_02", "R", 2820), "Cross3": ("14_02", "R", 3533),
    "HookR1": ("14_01", "R", 4486), "HookR2": ("14_02", "R", 1796)}
GUARD = ("Cross1", 0.48)          # hier steht der Boxer ruhig in der Deckung (Clip, s nach dem Treffer)
KEEP = {"arm": (-0.44, -0.24, 0.24, 0.44), "off": 0.2, "chest": 0.55}     # Schlagarm: so lange gilt die Aufnahme, sonst die Deckung (die Boxer schlagen Serien)
SPINE = (("DEF-spine.001", 0.3), ("DEF-spine.002", 0.65), ("DEF-spine.003", 1.0))


def bump(t, a, m, b):
    """0 bei a, 1 bei m, 0 bei b, weich"""
    s = lambda u: np.clip(u, 0, 1) ** 2 * (3 - 2 * np.clip(u, 0, 1))
    return s((t - a) / (m - a)) * (1 - s((t - m) / (b - m)))


def arm(rig, g, hips, s):
    """Schulter, Ellbogen, Handgelenk, Knöchel im Raum aus den Drehungen"""
    r = rig
    off = lambda a, b: qrot(qinv(r.grot[r.idx[a]]), r.gpos[r.idx[b]] - r.gpos[r.idx[a]])
    p, last = hips, "DEF-hips"
    out = []
    for n in ("DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-shoulder." + s, "DEF-upper_arm." + s, "DEF-forearm." + s, "DEF-hand." + s, "DEF-f_middle.01." + s):
        p = p + qrot(g[last], off(last, n))
        out.append(p)
        last = n
    return out[-4:]


def alone(rig, g, t, hand, guard):
    """Nur dieser eine Schlag: Vorher, nachher und an der anderen Hand steht die Deckung statt des nächsten Schlags der Serie"""
    n = len(t)
    a, b, c, d = KEEP["arm"]
    ramp = lambda u: np.clip(u, 0, 1) ** 2 * (3 - 2 * np.clip(u, 0, 1))
    w = ramp((t - a) / (b - a)) * (1 - ramp((t - c) / (d - c)))
    was = g["DEF-spine.003"].copy()
    chest = qslerp(np.tile(guard["DEF-spine.003"], (n, 1)), was, 1 - (1 - w) * KEEP["chest"])
    for k in g:
        if k in ("DEF-spine.003", "DEF-neck", "DEF-head") or k[4:-2] in ("shoulder", "upper_arm", "forearm", "hand"):
            moved = qmul(qmul(chest, qinv(was)), g[k])
            if k[-2:] in (".L", ".R"):
                rel = qmul(chest, np.tile(qmul(qinv(guard["DEF-spine.003"]), guard[k]), (n, 1)))
                moved = qslerp(rel, moved, w if k[-1] == hand else np.full(n, KEEP["off"]))
            g[k] = moved


def clip(rig, cache, stand, stand_hips, guard, name, hand, hit):
    b = Cmu(fetch(cache, name))
    t = np.arange(int(round((HIT + AFTER) * FPS)) + 1) / FPS - HIT
    rec = np.where(t > -FAST, t, -FAST + (t + FAST) * SLOW)
    rec = smooth(rec[:, None], 2.0, False)[:, 0]
    lo, hi = hit - 90, hit + 110
    g, _, _ = mc.fetch(rig, b, lo, hi)
    at = (rec * 120 + hit + 1 - lo).clip(0, hi - lo - 1.001)
    g = {k: mc.resample(np.apply_along_axis(lambda c: np.convolve(np.pad(c, 2, "edge"), [0.1, 0.2, 0.4, 0.2, 0.1], "valid"), 0, v), at, True) for k, v in g.items()}
    g = {k: v / np.linalg.norm(v, axis=1, keepdims=True) for k, v in g.items()}
    n, h = len(t), int(round(HIT * FPS))
    hips = np.tile(stand_hips, (n, 1))
    calm(rig, g, n)
    # Blick: Die Faust trifft genau vor der Mitte der Hüfte
    g["DEF-hips"] = np.tile(stand, (n, 1))
    for _ in range(3):
        k = arm(rig, g, hips, hand)[3][h] - hips[h]
        q = qaxis([0, 1, 0], np.full(n, -np.arctan2(k[0], k[2])))
        g = {a: (qmul(q, v) if a != "DEF-hips" else v) for a, v in g.items()}
        spread(rig, g, stand, n)
    if guard is None:
        k = int(round((HIT + GUARD[1]) * FPS))
        return {a: v[k] for a, v in g.items()}
    alone(rig, g, t, hand, guard)
    spread(rig, g, stand, n)
    # Ausholen deutlicher: Brust dreht gegen den Schlag auf
    more = qaxis([0, 1, 0], (-LOAD if hand == "R" else LOAD) * bump(t, -0.56, -0.24, -0.04))
    for a in g:
        if a not in ("DEF-hips", "DEF-head", "DEF-neck"):
            g[a] = qmul(more, g[a])
    spread(rig, g, stand, n)
    # Höhe: der schlagende Arm hebt oder senkt sich bis zum Gesicht
    w = bump(t, -0.2, 0.0, 0.3)
    was = arm(rig, g, hips, hand)[3][h][1]
    for _ in range(4):
        sh, _, _, kn = (x[h] for x in arm(rig, g, hips, hand))
        d = kn - sh
        ln = np.linalg.norm(d)
        flat = np.array([d[0], 0, d[2]]) / np.linalg.norm(d[[0, 2]])
        y = np.clip(FACE - sh[1], -ln * 0.9, ln * 0.9)
        q = qbetween(d, flat * np.sqrt(ln ** 2 - y ** 2) + np.array([0, y, 0]))
        part = qslerp(np.tile([0, 0, 0, 1.0], (n, 1)), np.tile(q, (n, 1)), w)
        for a in ("DEF-upper_arm.", "DEF-forearm.", "DEF-hand."):
            g[a + hand] = qmul(part, g[a + hand])
    kn = arm(rig, g, hips, hand)[3]
    v = np.linalg.norm(np.diff(kn, axis=0), axis=1) * FPS
    fw = lambda a: np.degrees(np.arcsin(np.clip(-qrot(g[a], np.tile(qrot(qinv(rig.grot[rig.idx[a]]), np.array([0, 0, 1.0])), (n, 1)))[:, 1], -1, 1)))
    print("%s %s %5d  Faust %s (vorher %.2f hoch)  weiteste %.2f m bei %+.2f s  schnellste %.1f m/s bei %+.2f s  Brust %3.0f°, Blick %3.0f° nach unten" % (
        name, hand, hit, np.round(kn[h], 2), was, kn[:, 2].max(), t[kn[:, 2].argmax()], v.max(), t[v.argmax()], fw("DEF-spine.003")[h], fw("DEF-head")[h]))
    body = Body(rig, g, hips, False, np.zeros((n, 3)))
    body.twist()
    return body


def fist(rig):
    """Geschlossene Faust für die Hand der Leute (`people_hand.py`): Fingerspitzen an der Handfläche, der Daumen liegt quer über Zeige- und Mittelfinger.
    Die Faust der Bibliothek lässt bei diesen Händen eine Lücke, sie sieht aus wie ein „O“."""
    out = {}
    for s, sx in (("L", 1.0), ("R", -1.0)):
        for f, bend in (("index", (90, 122, 38)), ("middle", (94, 124, 40)), ("ring", (96, 124, 40)), ("pinky", (98, 118, 30))):
            for i, a in enumerate(bend):
                n = "DEF-f_%s.0%d.%s" % (f, i + 1, s)
                out[n] = qmul(rig.lrot[rig.idx[n]], qaxis([1, 0, 0], np.radians([a]))[0])
        last = rig.grot[rig.idx["DEF-hand." + s]]
        rest = np.array([[24, -20, 28], [61.5, -42, 51.3], [100.5, -63.9, 71.5], [120, -74.8, 81]])      # THUMB in people_hand.py
        want = np.array([[42, -22, 8], [32, 0, -36], [-2, 8, -23]], float)
        for i in range(3):
            n = "DEF-thumb.0%d.%s" % (i + 1, s)
            m = np.array([sx, 1, 1])
            q = qmul(qbetween((rest[i + 1] - rest[i]) * m, want[i] * m), rig.grot[rig.idx[n]])
            out[n] = qmul(qinv(last), q)
            last = q
    return out


def calm(rig, g, n):
    """Weniger Verdrehung an der Schulter: Das Netz hat dort nur einen Knochen, zu viel Drehung macht den Ärmel eckig"""
    r = rig
    loc = lambda a, b: qmul(qinv(r.grot[r.idx[a]]), r.grot[r.idx[b]])
    for s in "LR":
        c, u, f = "DEF-shoulder." + s, "DEF-upper_arm." + s, "DEF-forearm." + s
        still = qmul(g["DEF-spine.003"], np.tile(loc("DEF-spine.003", c), (n, 1)))
        g[c] = qslerp(still, g[c], np.full(n, 0.5))
        base = qmul(g[c], np.tile(loc(c, u), (n, 1)))
        d = qrot(qinv(r.grot[r.idx[u]]), r.gpos[r.idx[f]] - r.gpos[r.idx[u]])
        a, b = qrot(base, np.tile(d, (n, 1))), qrot(g[u], np.tile(d, (n, 1)))
        g[u] = qslerp(qmul(np.array([qbetween(x, y) for x, y in zip(a, b)]), base), g[u], np.full(n, 0.35))


def spread(rig, g, stand, n):
    """Die Beine bleiben stehen, also verteilt sich die ganze Drehung der Brust auf die Wirbel darunter"""
    chest = qmul(g["DEF-spine.003"], qinv(np.tile(rig.grot[rig.idx["DEF-spine.003"]], (n, 1))))
    base = np.tile(qmul(stand, qinv(rig.grot[rig.idx["DEF-hips"]])), (n, 1))
    for a, w in SPINE[:-1]:
        g[a] = qmul(qslerp(base, chest, np.full(n, w)), np.tile(rig.grot[rig.idx[a]], (n, 1)))


def main():
    rig = Rig(src.Gltf(FIGURE))
    gl = src.Gltf(FIGURE)
    pose = {k: v[0] for k, v in gl.sample("Idle_Loop", np.array([0.0])).items()}
    lrot = rig.lrot.copy()
    for (n, p), v in pose.items():
        if p == "rotation" and n in rig.idx:
            lrot[rig.idx[n]] = v
    g, p = rig.fk(lrot[None], np.asarray(pose[("DEF-hips", "translation")])[None])
    i = rig.idx["DEF-hips"]
    clips, blob = [], b""
    guard = clip(rig, opt("cache", "/tmp/cmu"), g[0, i], p[0, i], None, *CLIPS[GUARD[0]])
    for name, spec in CLIPS.items():
        body = clip(rig, opt("cache", "/tmp/cmu"), g[0, i], p[0, i], guard, *spec)
        rot, _ = body.locals(fist(rig))
        e = {"name": name, "loop": False, "length": (body.n - 1) / FPS, "source": "CMU " + spec[0], "tracks": []}
        for bone, v in rot.items():
            if bone.startswith(("DEF-spine", "DEF-neck", "DEF-head", "DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-f_", "DEF-thumb")):
                e["tracks"].append([bone, len(blob), len(v)])
                blob += np.asarray(v, "<f4").tobytes()
        clips.append(e)
    tmp = os.path.join(tempfile.mkdtemp(), "kampf_raw")
    with open(tmp + ".bin", "wb") as f:
        f.write(blob)
    with open(tmp + ".json", "w") as f:
        json.dump({"fps": FPS, "clips": clips, "about": "CMU Graphics Lab Motion Capture Database, Boxen (14_01, 14_02), uebertragen und angepasst"}, f)
    return subprocess.run([opt("godot", "godot"), "--headless", "--path", os.path.dirname(HERE), "--script", "res://tools/pack_mocap.gd", "--",
                           "--in=" + tmp, "--out=res://assets/characters/people/kampf.res"], timeout=100).returncode


if __name__ == "__main__":
    sys.exit(main())
