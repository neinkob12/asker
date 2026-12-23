#!/usr/bin/env python3
"""Baut die aufgenommenen Bewegungen der Figuren (Auftrag 59): 100STYLE, EMM, Läufer und Quaternius 2 -> assets/characters/people/mocap.res

    python3 godot/tools/build_mocap.py [--cache=ORDNER] [--nur=Walk_Neutral,Run_Strong] [--godot=godot] [--out=res://…]

Holt nur die gebrauchten Aufnahmen (Teilabruf, rund 150 MB), überträgt sie (mocap_retarget.py, mocap_clips.py), schreibt eine
Zwischendatei und lässt `pack_mocap.gd` daraus die Animationen packen. Welche Aufnahme welcher Clip wird, steht in mocap_specs.py.
Der Ordner `--cache` liegt außerhalb des Repos und kann danach weg. Braucht numpy, ffmpeg nicht.
"""
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import mocap_clips as mc
import mocap_run as mr
import mocap_specs as ms
import mocap_source as src
from mocap_retarget import FPS, Rig

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT_DIR = os.path.dirname(HERE)
FIGURE = os.path.join(GODOT_DIR, "assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf")


def opt(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--%s=" % name):
            return a.split("=", 1)[1]
    return default


CACHE = opt("cache", os.path.join(tempfile.gettempdir(), "mocap-cache"))


def finger_poses(fig):
    """Finger locker, Faust und halb offen aus der Bibliothek der Figur"""
    out = {}
    for key, clip, t in (("loose", "Walk_Formal_Loop", 0.0), ("fist", "Sprint_Loop", 0.0), ("open", "Idle_Loop", 0.0)):
        s = fig.sample(clip, np.array([t]))
        out[key] = {n: v[0] for (n, p), v in s.items() if p == "rotation" and (n.startswith("DEF-f_") or n.startswith("DEF-thumb"))}
    half = {n: src.qslerp(out["loose"][n][None], out["fist"][n][None], [0.45])[0] for n in out["loose"]}
    out["half"] = half
    return out


def build(job):
    name, spec = job
    fig = src.Gltf(FIGURE)
    rig = Rig(fig)
    f = spec["file"]
    kind = spec["kind"]
    if kind == "runner":
        with np.load(os.path.join(CACHE, f + ".npz")) as z:
            bvh, cut = {k: z[k].astype(float) for k in z.files}, None
    else:
        bvh = src.Bvh(os.path.join(CACHE, f + ".bvh"))
        cut = src.cuts(CACHE).get(f, (0, len(bvh.pos)))
        cut = (cut[0], min(cut[1], len(bvh.pos)))
        if spec.get("mirror"):
            mc.mirror(bvh)
    r = {"runner": lambda: mr.runner(rig, bvh, spec), "gait": lambda: mc.gait(rig, bvh, cut, spec), "stand": lambda: mc.stand(rig, bvh, cut, spec), "once": lambda: mc.once(rig, bvh, spec)}[kind]()
    if r is None:
        return name, None, None
    body, con, info = r
    rot, hips = body.locals(finger_poses(fig)[spec.get("fingers", "loose")])
    if "arms" in spec:                             # Arme aus einer anderen Aufnahme, gleicher Takt (beide: linker Fuß zuerst)
        other = build((name, {k: v for k, v in {**spec, **spec["arms"]}.items() if k != "arms"}))[2]
        for n in other["rot"]:
            if n[4:].split(".")[0] in ("shoulder", "upper_arm", "forearm", "hand"):
                assert len(other["rot"][n]) == len(rot[n])
                rot[n] = other["rot"][n]
    info.update({"loop": kind != "once", "length": body.n / FPS, "source": f, "contact": {s: [int(x) for x in con[s]] for s in con}})
    if kind not in ("gait", "runner"):
        info.pop("stride", None)
    if kind in ("once", "gait", "runner"):
        info["stance"] = mc.stance(body)
    if "travel" in info:
        info["travel"] = np.round(info["travel"], 4).tolist()
    return name, info, {"rot": rot, "hips": hips}


def quaternius(cache):
    """Clips der zweiten Quaternius-Bibliothek: gleiches Skelett, nur andere Knochennamen"""
    g = src.Gltf(src.fetch_ual2(cache))
    names = {"pelvis": "DEF-hips", "neck_01": "DEF-neck", "Head": "DEF-head"}
    for i in (1, 2, 3):
        names["spine_0%d" % i] = "DEF-spine.00%d" % i
    for s in "lr":
        S = s.upper()
        for a, b in (("clavicle", "shoulder"), ("upperarm", "upper_arm"), ("lowerarm", "forearm"), ("hand", "hand"), ("thigh", "thigh"),
                     ("calf", "shin"), ("foot", "foot"), ("ball", "toe")):
            names["%s_%s" % (a, s)] = "DEF-%s.%s" % (b, S)
        for k in (1, 2, 3):
            names["thumb_0%d_%s" % (k, s)] = "DEF-thumb.0%d.%s" % (k, S)
            for f in ("index", "middle", "ring", "pinky"):
                names["%s_0%d_%s" % (f, k, s)] = "DEF-f_%s.0%d.%s" % (f, k, S)
    out = []
    for clip in ms.UAL2:
        length = g.length(clip)
        n = max(2, int(round(length * FPS)))
        t = np.arange(n + 1) / n * length
        s = g.sample(clip, t)
        rot = {names[a]: v for (a, p), v in s.items() if p == "rotation" and a in names}
        for k, q in rot.items():
            rot[k] = q * np.cumprod(np.concatenate([[1.0], np.where(np.sum(q[1:] * q[:-1], 1) < 0, -1.0, 1.0)]))[:, None]
        out.append((clip.replace("_Loop", ""), {"loop": clip.endswith("_Loop"), "length": length, "source": "UAL2/" + clip, "closed": True},
                    {"rot": rot, "hips": s[("pelvis", "translation")]}))
    return out


def main():
    only = [x for x in opt("nur", "").split(",") if x]
    jobs = [(n, s) for n, s in ms.CLIPS.items() if not only or n in only]
    print("hole Aufnahmen nach", CACHE)
    src.fetch_styles(CACHE, sorted({f for _, s in jobs for f in (s["file"], s.get("arms", s)["file"]) if not f.startswith(("emm_", "run_"))}))
    src.fetch_runners(CACHE, sorted({int(s["file"][4:]) for _, s in jobs if s["file"].startswith("run_")}))
    src.fetch_emm(CACHE, sorted({s["file"][4:] for _, s in jobs if s["file"].startswith("emm_")}))
    clips = []
    with ProcessPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as ex:
        for name, info, data in ex.map(build, jobs):
            if info is None:
                print("%-22s KEINE passende Stelle" % name)
                continue
            clips.append((name, info, data))
            print("%-22s %-20s %5.2f s%s  Bilder %s" % (name, info["source"], info["length"], "".join(
                "  %s %.2f" % (k, info[k]) for k in ("stride", "speed", "cadence", "duty", "turn", "cost", "drop", "close") if k in info), info["frames"]))
    by = {n: i for n, i, _ in clips}
    for name, info, _ in clips:                    # an welcher Stelle des Doppelschritts steht die Figur in jedem Bild?
        ref = by.get(ms.PHASE_OF.get(ms.CLIPS[name].get("pace", "")))
        if "travel" in info and ref is not None:
            info["phase"] = mc.phases(info["stance"], ref["stance"], max(1, round(ref["length"])))
    if not only:
        clips += quaternius(CACHE)
    tmp = os.path.join(CACHE, "mocap_raw")
    head, off = [], 0
    with open(tmp + ".bin", "wb") as f:
        for name, info, data in clips:
            e = {"name": name, **{k: v for k, v in info.items() if k in ("loop", "length", "source", "stride", "travel", "closed", "contact", "phase")}, "tracks": []}
            for n, q in list(data["rot"].items()) + [("hips", data["hips"])]:
                b = np.asarray(q, "<f4")
                e["tracks"].append([n, off, len(b)])
                f.write(b.tobytes())
                off += b.nbytes
            head.append(e)
    with open(tmp + ".json", "w") as f:
        json.dump({"fps": FPS, "clips": head, "about": ms.ABOUT}, f)
    r = subprocess.run([opt("godot", "godot"), "--headless", "--path", GODOT_DIR, "--script", "res://tools/pack_mocap.gd", "--",
                        "--in=" + tmp, "--out=" + opt("out", "res://assets/characters/people/mocap.res")], timeout=300)
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
