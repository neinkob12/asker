#!/usr/bin/env python3
"""Baut die feineren Ego-Hände (Auftrag 66): `data/hand_glatt.json`, `data/hand_natur.json` und `data/hand_kante.json`.

Aufruf (aus der Repo-Wurzel, braucht `bpy` und `numpy`):  python3 godot/tools/build_hands_fine.py [--mh=<Ordner>] [--nur=glatt,natur,kante]

glatt: der heutige Arm (`data/hand_arm.json`, CC0), einmal verfeinert und geglättet, mit Nägeln.
natur: Hand und Unterarm aus dem Grundkörper von MakeHuman (CC0, `base.obj`, `default.mhskel`, `weights.mhw`; Herkunft in
       `assets/LIZENZ.md`), Gelenk für Gelenk auf die Gelenke der heutigen Hand gelegt. Alle Griffe passen deshalb weiter.
kante: dieselbe Form, auf wenige Flächen vereinfacht (kantig wie die Leute auf der Straße).

Format wie `build_hands.py`, dazu `c` (je Ecke Abdunklung und Nagelmaske) und `radii` (Dicke der Glieder für den Griffrechner).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[1]
BASE = json.loads((ROOT / "data/hand_arm.json").read_text())
CH = np.array(BASE["chains"], float)          # 5 Ketten (4 Finger, Daumen) mit je 3 Gelenken und Spitze
ELBOW = float(BASE["elbow_z"])
THICK = 1.2                                   # Dicke der MakeHuman-Hand über dem Maßstab ihrer Länge
UP = np.array([0.0, 1.0, 0.0])


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def swing(a, b):
    """Kürzeste Drehung von Richtung a nach b."""
    a, b = unit(a), unit(b)
    v = np.cross(a, b)
    c = float(a @ b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1.0 + c)


def frame(x_hint, z):
    z = unit(z)
    y = unit(np.cross(z, x_hint))
    return np.stack([np.cross(y, z), y, z], 1)


# ------------------------------------------------------------------------------------------------ MakeHuman

def load_mh(folder: Path):
    verts, faces, group = [], [], ""
    for line in (folder / "base.obj").read_text().splitlines():
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            verts.append([float(x) for x in p[1:4]])
        elif p[0] == "g":
            group = p[1]
        elif p[0] == "f" and group == "body":
            faces.append([int(q.split("/")[0]) - 1 for q in p[1:]])
    skel = json.loads((folder / "default.mhskel").read_text())
    weights = json.loads((folder / "weights.mhw").read_text())["weights"]
    v = np.array(verts, float)
    joint = lambda n: v[skel["joints"][n]].mean(0)
    return v, faces, skel, weights, joint


def mh_hand(folder: Path):
    """Ecken, Flächen, Gewichte (n x 17, 16 = Unterarm nur zum Formen) und die Rückenrichtung des Daumenendglieds."""
    v, faces, skel, weights, joint = load_mh(folder)
    order = [2, 3, 4, 5, 1]                                  # unsere Kette -> Finger bei MakeHuman (1 = Daumen)
    n = len(v)
    w = np.zeros((n, 17))
    slot = {"wrist.R": 0, "metacarpal1.R": 0, "metacarpal2.R": 0, "metacarpal3.R": 0, "metacarpal4.R": 0, "lowerarm01.R": 16, "lowerarm02.R": 16}
    for ci, f in enumerate(order):
        for j in range(3):
            slot["finger%d-%d.R" % (f, j + 1)] = 1 + 3 * ci + j
    for bone, k in slot.items():
        for i, x in weights.get(bone, []):
            w[int(i), k] += x
    total = w.sum(1)
    keep_v = total > 0.35
    faces = [f for f in faces if all(keep_v[i] for i in f)]
    head = lambda b: joint(skel["bones"][b]["head"])
    tail = lambda b: joint(skel["bones"][b]["tail"])
    wrist = head("wrist.R")
    src = np.array([[head("finger%d-%d.R" % (f, j + 1)) for j in range(3)] + [tail("finger%d-3.R" % f)] for f in order])
    # Rahmen der Handfläche: Finger nach −Z, quer von Zeige- zu kleinem Finger +X
    fs = frame(src[3, 0] - src[0, 0], -(src[1, 0] + src[2, 0] - 2 * wrist))
    ft = frame(CH[3, 0] - CH[0, 0], -(CH[1, 0] + CH[2, 0]))
    palm = ft @ fs.T
    size = np.linalg.norm(CH[1, 0]) / np.linalg.norm(src[1, 0] - wrist)
    width = np.linalg.norm(CH[3, 0] - CH[0, 0]) / np.linalg.norm(src[3, 0] - src[0, 0])
    print("Maßstab Länge %.4f, Breite %.4f" % (size, width))
    thick = size * THICK
    sq = lambda ax, along, across: across * np.eye(3) + (along - across) * np.outer(ax, ax)
    xf = {}
    hs = np.stack([ft[:, 0] * width, ft[:, 1] * thick, ft[:, 2] * size], 1) @ fs.T
    xf[0] = (hs, wrist, np.zeros(3))
    elbow = head("lowerarm01.R")
    r = swing(palm @ (elbow - wrist), np.array([0, 0, 1.0])) @ palm
    xf[16] = (sq(np.array([0, 0, 1.0]), ELBOW / np.linalg.norm(elbow - wrist), thick) @ r, wrist, np.zeros(3))
    dorsal = None
    for c in range(5):
        for j in range(3):
            ds, dt = src[c, j + 1] - src[c, j], CH[c, j + 1] - CH[c, j]
            r = swing(palm @ ds, dt) @ palm
            t = unit(dt)
            xf[1 + 3 * c + j] = (sq(t, np.linalg.norm(dt) / np.linalg.norm(ds), thick) @ r, src[c, j], CH[c, j])
            if c == 4 and j == 2:
                # Beugeebene des Daumens: Nagel gegenüber der Beugeseite
                bend = np.cross(src[4, 1] - src[4, 0], src[4, 3] - src[4, 1])
                d = unit(np.cross(bend, ds))
                if d @ (src[4, 3] - src[1, 1]) < 0:
                    d = -d
                dorsal = unit(swing(palm @ ds, dt) @ palm @ d)
    wn = w / np.maximum(total, 1e-9)[:, None]
    out = np.zeros((n, 3))
    for k, (m, o, t) in xf.items():
        out += wn[:, k:k + 1] * ((v - o) @ m.T + t)
    faces = [f for f in faces if any(out[i][2] < ELBOW + 0.03 for i in f)]
    return out, faces, wn, dorsal


# ------------------------------------------------------------------------------------------------ Netz über Blender

def to_bpy(v, faces, w):
    used = sorted({i for f in faces for i in f})
    remap = {o: k for k, o in enumerate(used)}
    me = bpy.data.meshes.new("hand")
    me.from_pydata([tuple(v[i]) for i in used], [], [[remap[i] for i in f] for f in faces])
    ob = bpy.data.objects.new("hand", me)
    bpy.context.scene.collection.objects.link(ob)
    for k in range(w.shape[1]):
        g = ob.vertex_groups.new(name=str(k))
        for i in used:
            if w[i, k] > 0.001:
                g.add([remap[i]], float(w[i, k]), "REPLACE")
    return ob


def modify(ob, kind, **kw):
    m = ob.modifiers.new(kind, kind)
    for k, x in kw.items():
        setattr(m, k, x)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)


def from_bpy(ob):
    me = ob.data
    v = np.array([x.co[:] for x in me.vertices])
    w = np.zeros((len(v), 17))
    for x in me.vertices:
        for g in x.groups:
            w[x.index, int(ob.vertex_groups[g.group].name)] = g.weight
    tris = []
    for p in me.polygons:
        ids = list(p.vertices)
        tris += [[ids[0], ids[k], ids[k + 1]] for k in range(1, len(ids) - 1)]
    return v, np.array(tris), w


def normals(v, tris):
    fn = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, tris[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]


def shade(v, tris, n):
    """Mulden (Falten, Zwischenräume, Beugefalten) dunkler, Kuppen hell: aus der Krümmung, über zwei Ringe gemittelt."""
    nb = [set() for _ in v]
    for a, b, c in tris:
        nb[a] |= {b, c}; nb[b] |= {a, c}; nb[c] |= {a, b}
    c = np.array([((v[list(s)] - v[i]) @ n[i] / np.maximum(np.linalg.norm(v[list(s)] - v[i], axis=1), 1e-6)).mean() if s else 0.0 for i, s in enumerate(nb)])
    c = np.array([0.6 * c[i] + 0.4 * c[list(s)].mean() if s else 0.0 for i, s in enumerate(nb)])
    return 1.0 - np.clip((c - 0.02) * 1.1, 0.0, 0.32)


def nail(v, tris, c, dorsal, half):
    """Nagelplatte über dem Endglied: ein Netz, das knapp über der Haut liegt. Gibt Ecken, Normalen, Dreiecke zurück."""
    tree = BVHTree.FromPolygons([Vector(x) for x in v], [tuple(int(i) for i in t) for t in tris])
    a, b = CH[c, 2], CH[c, 3]
    t = unit(b - a)
    d = unit(dorsal - t * (dorsal @ t))
    side = np.cross(d, t)
    ln = np.linalg.norm(b - a)
    top = tree.ray_cast(Vector(a + t * ln * 2.2), Vector(-t))[0]
    tip = ln if top is None else float((np.array(top) - a) @ t)       # echtes Ende der Fingerkuppe
    nu, nv = 5, 6
    pts, nor = [], []
    for iv in range(nv):
        q = iv / (nv - 1)
        along = tip - 0.0015 - 0.0155 * (1.0 - q) * (1.15 if c == 4 else 1.0)
        for iu in range(nu):
            u = iu / (nu - 1) * 2 - 1
            wide = half * (1.0 - 0.18 * (1 - q) ** 2) * (1.0 - 0.25 * max(q - 0.75, 0.0) * 4 * u * u)
            p = a + t * (along - 0.0022 * u * u * (1 if q > 0.5 else -0.6)) + side * u * wide
            hit = tree.ray_cast(Vector(p + d * 0.04), Vector(-d))
            if hit[0] is None:
                return None
            pts.append(np.array(hit[0]))
            nor.append(unit(np.array(hit[1])))
    pts = np.array(pts); nor = np.array(nor)
    mid = pts.reshape(nv, nu, 3)
    # glätten, dann über die Haut heben: in der Mitte mehr als am Rand
    sm = mid.copy()
    sm[1:-1] = (mid[:-2] + 2 * mid[1:-1] + mid[2:]) / 4
    for iv in range(nv):
        for iu in range(nu):
            e = 1.0 - abs(iu / (nu - 1) * 2 - 1) ** 3
            sm[iv, iu] = np.maximum((sm[iv, iu] - a) @ d, (mid[iv, iu] - a) @ d) * d + a + (sm[iv, iu] - a) - ((sm[iv, iu] - a) @ d) * d
            sm[iv, iu] += d * (0.00025 + 0.0006 * e * (0.4 if iv == 0 else 1.0))
    idx = []
    for iv in range(nv - 1):
        for iu in range(nu - 1):
            q = iv * nu + iu
            idx += [[q, q + 1, q + nu], [q + 1, q + nu + 1, q + nu]]
    pts = sm.reshape(-1, 3)
    n = normals(pts, np.array(idx))
    if (n @ d).mean() < 0:
        idx = [[i, k, j] for i, j, k in idx]
        n = -n
    return pts, n, idx


def measure(v, w):
    """Halbe Dicke (Mittel quer und hoch) der Fingerglieder."""
    out = []
    for c in range(5):
        row = []
        for j in range(3):
            a, b = CH[c, j], CH[c, j + 1]
            t = unit(b - a); ln = np.linalg.norm(b - a)
            q = (v - a) @ t
            sel = (q > ln * 0.3) & (q < ln * 0.8) & (w[:, 1 + 3 * c:4 + 3 * c].sum(1) > 0.7)
            r = np.linalg.norm((v[sel] - a) - np.outer(q[sel], t), axis=1) if sel.any() else np.array([0.01])
            row.append(round(float(np.percentile(r, 60)), 5))
        out.append(row)
    return out


def write(name, v, tris, w, source, thumb_dorsal, nails=True):
    # Außenseite prüfen: Summe des Volumens muss positiv sein
    vol = np.einsum("ij,ij->i", v[tris[:, 0]], np.cross(v[tris[:, 1]], v[tris[:, 2]])).sum()
    if vol < 0:
        tris = tris[:, [0, 2, 1]]
    n = normals(v, tris)
    sh = shade(v, tris, n)
    w = w.copy(); w[:, 0] += w[:, 16]; w = w[:, :16]
    w /= np.maximum(w.sum(1), 1e-9)[:, None]
    radii = measure(v, w)
    V, N, C, T, W = [v], [n], [np.stack([sh, np.zeros(len(v))], 1)], [tris], [w]
    base = len(v)
    if nails:
        for c in range(5):
            half = radii[c][2] * (0.74 if c < 4 else 0.8)
            r = nail(v, tris, c, UP if c < 4 else thumb_dorsal, half)
            if r is None:
                print("  kein Nagel an Kette", c)
                continue
            p, pn, idx = r
            V.append(p); N.append(pn); C.append(np.stack([np.ones(len(p)), np.ones(len(p))], 1))
            T.append(np.array(idx) + base)
            ww = np.zeros((len(p), 16)); ww[:, 3 + 3 * c] = 1.0
            W.append(ww); base += len(p)
    V, N, C, T, W = map(np.concatenate, (V, N, C, T, W))
    prof = []
    for k in range(9):
        z = ELBOW * k / 8
        sel = (v[:, 2] > 0.004) & (np.abs(v[:, 2] - z) < 0.03)
        prof.append([round(z, 4), round(float(np.linalg.norm(v[sel][:, :2], axis=1).max()), 4) if sel.any() else 0.0])
    top = [sorted([(i, x) for i, x in enumerate(row) if x > 0.01], key=lambda q: -q[1])[:3] for row in W]      # drei: der Unterarm kommt im Spiel dazu
    out = {"source": source, "elbow_z": BASE["elbow_z"], "chains": BASE["chains"], "profile": prof, "radii": radii,
           "v": np.round(V, 5).tolist(), "n": np.round(N, 3).tolist(), "c": np.round(C, 3).tolist(),
           "b": [[i for i, _ in t] for t in top], "w": [[round(x / sum(y for _, y in t), 4) for _, x in t] for t in top],
           "i": T[:, [0, 2, 1]].reshape(-1).tolist()}            # Godot: Vorderseite im Uhrzeigersinn
    (ROOT / ("data/hand_%s.json" % name)).write_text(json.dumps(out, separators=(",", ":")))
    print(name, "Ecken", len(V), "Dreiecke", len(T), "Radien", radii, "Umriss", prof)


def main() -> None:
    opt = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if "=" in a)
    only = opt.get("nur", "glatt,natur,kante").split(",")
    v, faces, w, dorsal = mh_hand(Path(opt.get("mh", str(ROOT / "tools/hands_src/makehuman"))))
    print("Daumenrücken", dorsal)
    mh = "MakeHuman base mesh, CC0"
    if "natur" in only:
        ob = to_bpy(v, faces, w)
        write("natur", *from_bpy(ob), mh, dorsal)
    if "kante" in only:
        ob = to_bpy(v, faces, w)
        modify(ob, "TRIANGULATE")
        modify(ob, "DECIMATE", ratio=float(opt.get("anteil", "0.38")))
        write("kante", *from_bpy(ob), mh, dorsal)
    if "glatt" in only:
        bv = np.array(BASE["v"]); bw = np.zeros((len(bv), 17))
        for k, (b, x) in enumerate(zip(BASE["b"], BASE["w"])):
            for i, y in zip(b, x):
                bw[k, int(i)] += y
        ob = to_bpy(bv, np.array(BASE["i"]).reshape(-1, 3).tolist(), bw)
        modify(ob, "SUBSURF", levels=1, render_levels=1)
        write("glatt", *from_bpy(ob), BASE["source"], dorsal)


if __name__ == "__main__":
    main()
