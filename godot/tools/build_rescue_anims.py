#!/usr/bin/env python3
"""Baut die Bewegungen für Rettungsdienst und Feuerwehr aus freien Aufnahmen -> assets/characters/people/rescue.res

    python3 godot/tools/build_rescue_anims.py [--cache=ORDNER] [--nur=Kneel_Down,Lift_Up] [--godot=godot] [--out=res://…]

Gleiches Format und gleiche Metas wie mocap.res (build_mocap.py, pack_mocap.gd), aber eine eigene Datei. Welche Aufnahme welcher Clip wird,
steht in rescue_specs.py. Geholt werden nur die gebrauchten Aufnahmen (Teilabruf); der Ordner `--cache` liegt außerhalb des Repos.
Die Aufnahmen von AndyData haben dasselbe Skelett wie 100STYLE (Xsens), nur 240 Bilder/s; gerechnet wird mit 60.
"""
import io
import json
import os
import subprocess
import sys
import zipfile
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import build_mocap as bm
import mocap_clips as mc
import mocap_source as src
import rescue_specs as rs
from mocap_retarget import FPS, SIDES, Body, Rig, clean, smooth
from mocap_source import qaxis, qinv, qmul, qrot, qslerp

ARCHIVES = {"andy": "https://zenodo.org/records/3254403/files/xsens_bvh.zip",
            "shoes": "https://zenodo.org/records/1472122/files/AndyData-lab-onePersonWithShoes.zip"}
KNEE_Y = 0.062                    # so hoch liegt das Kniegelenk, wenn das Knie aufliegt (Größe 1)


def fetch(cache, names):
    """AndyData-Aufnahmen einzeln aus den großen Archiven holen und auf 60 Bilder/s verkleinert ablegen (.npz)"""
    os.makedirs(cache, exist_ok=True)
    for kind, url in ARCHIVES.items():
        want = [n for n in names if n.startswith(kind + "_") and not os.path.exists(os.path.join(cache, n + ".npz"))]
        if not want:
            continue
        with zipfile.ZipFile(io.BufferedReader(src._Remote(url), 1 << 20)) as z:
            files = {os.path.basename(i): i for i in z.namelist()}
            for n in want:
                raw = os.path.join(cache, n + ".bvh")
                if not os.path.exists(raw):
                    data = z.read(files["Participant_%s.xsens.bvh" % n.split("_", 1)[1]])
                    with open(raw, "wb") as f:
                        f.write(data)
                b = src.Bvh(raw)
                k = max(1, round(1 / 60 / b.dt))
                np.savez_compressed(os.path.join(cache, n + ".npz"), rot=b.rot[::k].astype("f4"), pos=b.pos[::k].astype("f4"), offsets=b.offsets,
                                    parents=b.parents, names=b.names)
                os.remove(raw)
                print("  geholt:", n)


class Take:
    """Aufnahme aus der kleinen Datei, gleiche Felder wie mocap_source.Bvh"""

    def __init__(self, path):
        with np.load(path) as z:
            self.rot, self.pos, self.offsets = z["rot"].astype(float), z["pos"].astype(float), z["offsets"]
            self.parents, self.names = [int(x) for x in z["parents"]], [str(x) for x in z["names"]]
        self.rot /= np.linalg.norm(self.rot, axis=-1, keepdims=True)
        self.dt = 1 / 60
        self.idx = {n: i for i, n in enumerate(self.names)}


def take(name, mirror=False):
    p = os.path.join(bm.CACHE, name)
    b = Take(p + ".npz") if name.startswith(tuple(ARCHIVES)) else src.Bvh(p + ".bvh")
    if mirror:
        mc.mirror(b)
    return b


def facing(g, rig):
    """Blickrichtung aus beiden Füßen (Winkel um die Hochachse), weil sich Becken und Rumpf beim Arbeiten drehen"""
    f = sum(qrot(g["DEF-foot." + s], qrot(qinv(rig.grot[rig.idx["DEF-foot." + s]]), np.array([0, 0, 1.0]))) for s in SIDES)
    return np.arctan2(f[:, 0], f[:, 2])


def unturn(rig, g, hips, yaw, s, calm):
    """Dreht sich die Person beim Aufstehen weg, wird das um den stehenden Fuß `s` zurückgedreht; dieser Fuß selbst bleibt, wie er steht."""
    pivot = Body(rig, g, hips, False, np.zeros((len(hips), 3))).leg_points(s)[2] * np.array([1, 0, 1])
    q = qaxis([0, 1, 0], -smooth((yaw - np.median(yaw[calm]))[:, None], 3.0, False)[:, 0])
    out = {k: v if k.endswith((f"foot.{s}", f"toe.{s}")) else qmul(q, v) for k, v in g.items()}
    return out, qrot(q, hips - pivot) + pivot


def steady(body, keep):
    """Rumpf ruhig halten: In der Aufnahme schaukelt er weit vor und zurück, an einer Last bleibt er fast stehen. `keep` = Anteil, der bleibt."""
    legs = ("DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe")
    old = {s: body.leg_points(s) for s in SIDES}
    for k, v in body.g.items():
        if not k.startswith(legs):
            v = v * np.where(np.sum(v * v[:1], 1, keepdims=True) < 0, -1, 1)
            mid = v.mean(0) / np.linalg.norm(v.mean(0))
            body.g[k] = qslerp(np.broadcast_to(mid, v.shape), v, np.full(len(v), keep))
    for s in SIDES:
        body._reach(s, old[s][2], old[s][1])
    body.twist()


def piece(rig, b, a, z, spec):
    """Bilder a..z übertragen, Blick nach +Z gedreht, Ursprung mittig zwischen den Knöcheln (bzw. unter der Hüfte bei `path` oder `knee`)"""
    g, hips, sc = mc.fetch(rig, b, a, z)
    yaw = facing(g, rig) if "knee" not in spec else np.unwrap(mc.heading(b, 8))[a:z]
    calm = slice(None) if "knee" not in spec else spec["calm"]                   # kniend zählt die ruhige Haltung, nicht der Weg dahin
    q = qaxis([0, 1, 0], np.full(z - a, -np.median(np.unwrap(yaw)[calm]) + np.radians(spec.get("turn", 0))))
    g = {k: qmul(q, v) for k, v in g.items()}
    hips = qrot(q, hips)
    con = mc.contacts(b, a, z)
    con = {s: (np.ones(z - a, bool) if spec.get("still") else con[s][a:z]) for s in SIDES}
    if "unturn" in spec:
        g, hips = unturn(rig, g, hips, yaw, spec["unturn"], calm)
    body = Body(rig, g, hips, False, np.zeros((z - a, 3)))
    if "knee" in spec and not spec.get("still"):        # Der Fuß des knienden Beins steht auf der Spitze: allein das Tempo zählt, die Höhe ist ungenau
        s = spec["knee"]
        ball = body.sole(s, body.leg_points(s)[2])[1][:, [0, 2]]
        con[s] = np.linalg.norm(np.gradient(smooth(ball, 2.0, False), axis=0), axis=1) / b.dt < 0.3
    if "knee" in spec:
        mid = hips[calm].mean(0)
    else:
        w = np.array([con[s] for s in SIDES], float) + 1e-6
        pts = np.array([body.leg_points(s)[2] for s in SIDES])
        mid = np.mean([(pts[i] * w[i][:, None]).sum(0) / w[i].sum() for i in (0, 1)], 0)
        mid[2] -= rig.gpos[rig.idx["DEF-foot.L"]][2]
    hips = hips - mid * np.array([1, 0, 1])
    knee = b.pos[a:z, b.idx[mc.FULL[spec["knee"]] + "Knee"], 1] * sc if "knee" in spec else None
    if knee is not None:
        knee = knee - np.percentile(b.pos[:, [b.idx["LeftToe"], b.idx["RightToe"]], 1], 3) * sc
    return g, hips, con, knee


def kneel(body, side, height, raw):
    """Das kniende Bein aufsetzen: Der Oberschenkel behält seine Richtung aus der Aufnahme, das Knie liegt auf, der Unterschenkel liegt flach dahinter.
    Daraus folgen die Höhe der Hüfte und der Platz des Fußes; der Fuß bleibt über die ganze Bewegung an diesem Platz stehen."""
    w = np.clip((0.19 - height) / 0.10, 0, 1)
    w = smooth((w * w * (3 - 2 * w))[:, None], 2.0, body.loop)[:, 0]
    now = {s: body.leg_points(s) for s in SIDES}
    old = {s: now[s][1] for s in SIDES}
    ankle, rig = body.ankle[side], body.rig
    dk, shin = raw[1] - raw[0], raw[2] - raw[1]                  # Knie ab Hüftgelenk und Unterschenkel, wie aufgenommen
    knee = now[side][0] + dk
    lay = shin * np.array([1, 0, 1])
    lay /= np.linalg.norm(lay, axis=1, keepdims=True)
    lay *= np.sqrt(np.maximum(rig.dist("DEF-shin.L", "DEF-foot.L") ** 2 - (ankle[:, 1] - KNEE_Y) ** 2, 0))[:, None]
    shift = ((knee + lay - ankle) * w[:, None]).sum(0) / max(w.sum(), 1e-6)
    body.ankle[side] = ankle + shift * np.array([1, 0, 1])
    body.hips[:, 1] -= (now[side][0][:, 1] + dk[:, 1] - KNEE_Y) * w
    old[side] = body.leg_points(side)[0] + dk
    for i in range(10):
        for s in SIDES:
            body._reach(s, body.ankle[s], old[s])
        if i < 9:
            body.hips[:, 1] -= smooth(((body.leg_points(side)[1][:, 1] - KNEE_Y) * w)[:, None], 1.0, body.loop)[:, 0] * 0.6


def tiptoe(body, side, con):
    """Zehen unter dem senkrecht stehenden Fuß: Aus seiner Richtung lässt sich keine Blickrichtung lesen (sie springt um), also gilt die des übrigen Clips."""
    r, foot, toe = body.rig, "DEF-foot." + side, "DEF-toe." + side
    fw = qrot(body.g[foot], qrot(qinv(r.grot[r.idx[foot]]), np.array([0, 0, 1.0])))
    pitch = np.arctan2(-fw[:, 1], fw[:, 2])                     # > 0: Ferse oben, über 90° hinaus stetig
    lay = -fw[:, 1] < 0.8
    yaw = np.median(np.arctan2(fw[lay, 0], fw[lay, 2])) if lay.any() else 0.0
    stiff = qmul(body.g[foot], qmul(qinv(r.grot[r.idx[foot]]), r.grot[r.idx[toe]]))
    flat = np.broadcast_to(qmul(qaxis([0, 1, 0], yaw), r.grot[r.idx[toe]]), stiff.shape)
    body.g[toe] = qslerp(stiff, flat, smooth((con * np.clip(pitch / 0.3, 0, 1) * 0.85)[:, None], 1.5, body.loop)[:, 0])


def finish(body, con, spec, knee):
    rig, g = body.rig, body.g
    if "pose" in spec:
        mc.repose(rig, g, spec["pose"])
    if spec.get("gaze") is not None:
        mc.gaze(rig, g, spec["gaze"])
    raw = body.leg_points(spec.get("knee", "L"))
    body.plant(con)
    if knee is not None:
        kneel(body, spec["knee"], knee, raw)
    body.toes(con)
    if knee is not None:
        tiptoe(body, spec["knee"], con[spec["knee"]])
    body.twist()
    return body


def loop(rig, b, spec):
    """Schleife an der Stelle: Anfang und Ende möglichst gleich in Haltung und Bewegung, der Rest über `m` Bilder verblendet"""
    lo, hi = (int(t * 60) for t in spec["range"])
    n, m = int(spec["length"] * 60), int(spec.get("fade", 0.6) * 60)
    rel = b.pos - b.pos[:, :1] * np.array([1, 0, 1])
    vel = np.gradient(rel, axis=0) * 20
    cost = [(np.linalg.norm(rel[a] - rel[a + n], axis=1).mean() + np.linalg.norm(vel[a] - vel[a + n], axis=1).mean(), a) for a in range(lo + m, hi - n, 2)]
    close, a = min(cost)
    sp = {**spec, "still": True, "calm": slice(None)}
    g, hips, con, knee = piece(rig, b, a - m, a + n + 1, sp)
    idx = np.arange(m, m + n, 2)
    k = m // 2
    w = np.zeros(len(idx))
    u = (np.arange(k) + 0.5) / k
    w[-k:] = u * u * (3 - 2 * u)

    def close_up(x, quat):
        head = x[idx]
        tail = np.concatenate([head[:-k], x[np.arange(0, m, 2)][:k]])
        return qslerp(head, tail, w) if quat else head + (tail - head) * w.reshape((-1,) + (1,) * (x.ndim - 1))

    gl = {q: close_up(v, True) for q, v in g.items()}
    body = Body(rig, gl, close_up(hips, False), True, np.zeros((len(idx), 3)))
    body.step = np.zeros(3)
    con = {s: np.ones(len(idx), bool) for s in SIDES}
    finish(body, con, spec, None if knee is None else close_up(knee, False))
    return body, con, {"length": len(idx) / FPS, "close": close, "at": a / 60, "drop": body.drop}


def act(rig, b, spec):
    """Einmalige Bewegung, auch aus mehreren Stücken"""
    parts = [(b, *spec["range"])] + [(take(f), t0, t1) for f, t0, t1 in spec.get("join", [])]
    got = []
    for i, (t, t0, t1) in enumerate(parts):
        a, z = int(round(t0 * 60)), int(round(t1 * 60))
        sp = dict(spec)
        if "knee" in spec:                              # Bezug ist die kniende Haltung
            h = t.pos[a:z, t.idx[mc.FULL[spec["knee"]] + "Knee"], 1]
            sp["calm"] = h < h.min() + 0.03
        got.append(piece(rig, t, a, z, sp))
    g, hips, con, knee = got[0]
    m = int(spec.get("mix", 0.3) * 60)
    u = (np.arange(m) + 0.5) / m
    u = u * u * (3 - 2 * u)
    for g2, h2, c2, _ in got[1:]:
        fade = lambda p, q, quat: np.concatenate([p[:-m], qslerp(p[-m:], q[:m], u) if quat else p[-m:] + (q[:m] - p[-m:]) * u[:, None], q[m:]])
        g = {k: fade(g[k], g2[k], True) for k in g}
        hips = fade(hips, h2, False)
        con = {s: np.concatenate([con[s], c2[s][m:]]) for s in SIDES}
    n60 = len(hips)
    warp = spec.get("warp", 1.0)
    t = np.arange(0, n60 - 1, 2.0 / warp)
    gr = {k: mc.resample(v, t, True) for k, v in g.items()}
    hr = mc.resample(hips, t, False)
    if "arms" in spec:
        pass
    con = {s: clean(np.interp(t, np.arange(n60), con[s].astype(float)) > 0.5, False, 3, 4) for s in SIDES}
    kn = None if knee is None else np.interp(t, np.arange(n60), knee)
    path = np.zeros((len(t), 3))
    if spec.get("path") == "hips":                      # Ursprung wandert mit der Hüfte, im Knien steht er still
        pad = np.pad(hr * np.array([1, 0, 1]), ((20, 20), (0, 0)), mode="reflect", reflect_type="odd")
        path = smooth(pad, 5.0, False)[20:-20]
    body = Body(rig, gr, hr, False, path)
    finish(body, con, spec, kn)
    info = {"length": len(t) / FPS, "drop": body.drop}
    if spec.get("path") == "hips":
        info["travel"] = np.round(np.stack([path[:, 0] - path[0, 0], path[:, 2] - path[0, 2], path[:, 0] * 0], 1), 4).tolist()
    return body, con, info


def build(job):
    name, spec = job
    fig = src.Gltf(bm.FIGURE)
    rig = Rig(fig)
    b = take(spec["file"], spec.get("mirror"))
    if spec["kind"] == "gait":
        cut = src.cuts(bm.CACHE).get(spec["file"], (0, len(b.pos)))
        r = mc.gait(rig, b, (cut[0], min(cut[1], len(b.pos))), spec)
        if r is None:
            return name, None, None
        if "steady" in spec:
            steady(r[0], spec["steady"])
    else:
        r = (loop if spec["kind"] == "loop" else act)(rig, b, spec)
    body, con, info = r
    rot, hips = body.locals(bm.finger_poses(fig)[spec.get("fingers", "loose")])
    if "arms" in spec:                                  # Arme aus einer anderen Aufnahme, bei Gangarten im gleichen Takt
        arms = dict(spec["arms"])
        sides = arms.pop("sides", "LR")
        other = build((name, {k: v for k, v in {**spec, **arms}.items() if k != "arms"}))[2]["rot"]
        for n in other:
            if n[-1] in sides and n[4:].split(".")[0] in ("shoulder", "upper_arm", "forearm", "hand"):
                rot[n] = other[n][np.arange(len(rot[n])) % len(other[n])]
    info.update({"loop": spec["kind"] != "act", "length": body.n / FPS, "source": spec["file"], "contact": {s: [int(x) for x in con[s]] for s in con}})
    return name, info, {"rot": rot, "hips": hips}


def main():
    only = [x for x in bm.opt("nur", "").split(",") if x]
    jobs = [(n, s) for n, s in rs.CLIPS.items() if not only or n in only]
    files = {f for _, s in jobs for f in [s["file"], s.get("arms", s)["file"]] + [j[0] for j in s.get("join", [])]}
    print("hole Aufnahmen nach", bm.CACHE)
    fetch(bm.CACHE, sorted(f for f in files if f.startswith(tuple(ARCHIVES))))
    src.fetch_styles(bm.CACHE, sorted(f for f in files if not f.startswith(tuple(ARCHIVES))))
    head, off = [], 0
    tmp = os.path.join(bm.CACHE, "rescue_raw")
    with ProcessPoolExecutor(max_workers=2) as ex, open(tmp + ".bin", "wb") as f:
        for name, info, data in ex.map(build, jobs):
            if info is None:
                print("%-14s KEINE passende Stelle" % name)
                continue
            print("%-14s %-38s %5.2f s%s" % (name, info["source"], info["length"], "".join(
                "  %s %.2f" % (k, info[k]) for k in ("stride", "speed", "duty", "turn", "cost", "drop", "close", "at") if k in info)), info.get("frames", ""))
            e = {"name": name, **{k: v for k, v in info.items() if k in ("loop", "length", "source", "stride", "travel", "contact")}, "tracks": []}
            for n, q in list(data["rot"].items()) + [("hips", data["hips"])]:
                raw = np.asarray(q, "<f4")
                e["tracks"].append([n, off, len(raw)])
                f.write(raw.tobytes())
                off += raw.nbytes
            head.append(e)
    with open(tmp + ".json", "w") as f:
        json.dump({"fps": FPS, "clips": head, "about": rs.ABOUT}, f)
    return subprocess.run([bm.opt("godot", "godot"), "--headless", "--path", bm.GODOT_DIR, "--script", "res://tools/pack_mocap.gd", "--", "--in=" + tmp,
                           "--out=" + bm.opt("out", "res://assets/characters/people/rescue.res")], timeout=300).returncode


if __name__ == "__main__":
    sys.exit(main())
