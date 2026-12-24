"""Vorzeige-Platz, Leute: setzt einen Menschen mit Kleidung, Augen, Brauen und Haar zu fertigen Netzen in drei Stufen zusammen.

Ausgabe je Person: `<name>.bin` (Zahlenfelder hintereinander) und `<name>.json` (was wo steht); `build_people_echt.gd` macht daraus `.res`.
Flächen je Stufe: skin, eye, brow (Brauen und Wimpern), hair, dann die Kleidungsstücke von innen nach außen.
Eckpunkte: Ort und Normale in der Ruhelage, Tangente, UV, Farbe (R = Schatten aus der Umgebung, G/B je Fläche), Knochen (4), Lidschlag (CUSTOM0).
"""
import ctypes
import glob
import json
import os

import bpy
import meshoptimizer as mo
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from mathutils import Vector
from PIL import Image
from mathutils.bvhtree import BVHTree
from scipy.spatial import cKDTree

import haar
import haut
import leute
import mh
import zeug

EYE_SEG, EYE_RING = 22, 9

# Mienen: Verformungen je Punkt (Formen von MakeHuman, je Volk eigene), in dieser Reihenfolge in CUSTOM0..3 hinter dem Lidschlag; dieselbe
# Reihenfolge hat `miene` in shaders/platz/leute.gdshaderinc. Name mit `*` gilt links und rechts.
MIENEN = [
    ("offen", {"mouth-open": 1.0}),
    ("froh", {"mouth-corner-puller": 1.0, "eye-*-slit": 0.22, "mouth-part-later": 0.05}),
    ("wut", {"eyebrows-*-down": 1.0, "eye-*-slit": 0.30, "nose-compression": 0.4, "mouth-compression": 0.35}),
    ("angst", {"eyebrows-*-inner-up": 1.0, "eyebrows-*-up": 0.45, "eye-*-opened-up": 0.9, "mouth-depression": 0.45, "mouth-retraction": 0.3}),
]


def tri(faces):
    """Flächen als Listen (Punkt, UV) -> Dreiecke: Punkte (n,3), UV (n,3)."""
    a, b = [], []
    for f in faces:
        for k in range(1, len(f) - 1):
            a.append((f[0][0], f[k][0], f[k + 1][0]))
            b.append((f[0][1], f[k][1], f[k + 1][1]))
    return np.array(a, int).reshape(-1, 3), np.array(b, int).reshape(-1, 3)


def normals(v, t):
    n = np.zeros_like(v)
    c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(n, t[:, k], c)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def bvh(v, t):
    return BVHTree.FromPolygons([Vector(p) for p in v], [tuple(int(i) for i in q) for q in t])


def subdivide(v, faces, vt, levels=1):
    """Catmull-Clark; Kachelung bleibt an den Nähten stehen. Gibt (Punkte, Flächen (Punkt, UV), UV)."""
    me = bpy.data.meshes.new("s")
    me.from_pydata([tuple(p) for p in v], [], [[a[0] for a in f] for f in faces])
    uv = me.uv_layers.new(name="u")
    flat = [a[1] for f in faces for a in f]
    if len(flat) != len(uv.data):
        raise RuntimeError("Flächen verworfen")
    uv.data.foreach_set("uv", vt[flat].astype(np.float32).ravel())
    ob = bpy.data.objects.new("s", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("s", "SUBSURF")
    m.levels = levels
    m.uv_smooth = "PRESERVE_BOUNDARIES"
    m.boundary_smooth = "PRESERVE_CORNERS"
    e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    V = np.empty(len(e.vertices) * 3, np.float32)
    e.vertices.foreach_get("co", V)
    L = np.empty(len(e.loops), np.int32)
    e.loops.foreach_get("vertex_index", L)
    U = np.empty(len(e.loops) * 2, np.float32)
    e.uv_layers[0].data.foreach_get("uv", U)
    U = U.reshape(-1, 2)
    F = [[(int(L[i]), i) for i in p.loop_indices] for p in e.polygons]
    ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return V.reshape(-1, 3).astype(float), F, U.astype(float)


def bary(p, a, b, c):
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-18:
        return np.array([1.0, 0, 0])
    v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    q = np.clip([1 - v - w, v, w], 0, 1)
    return q / q.sum()


def carry(src_v, src_t, val, pts):
    """Werte von einer Fläche auf nahe Punkte übertragen."""
    b = bvh(src_v, src_t)
    out = np.zeros((len(pts), val.shape[1]))
    for i, p in enumerate(pts):
        q, _, f, _ = b.find_nearest(Vector(p))
        if f is None:
            continue
        t = src_t[f]
        out[i] = bary(np.array(q), *src_v[t]) @ val[t]
    return out


class Surf:
    """Eine Fläche: eindeutige Eckpunkte (Ort und UV) in der hängenden Haltung."""

    def __init__(self, kind, v, n, uv, t, w, col=None, blink=None, tan=None, seam=None):
        self.kind, self.v, self.n, self.uv, self.t, self.w = kind, v, n, uv, t, w
        self.col = np.ones((len(v), 4)) if col is None else col
        self.blink = np.zeros((len(v), 3 * (1 + len(MIENEN)))) if blink is None else blink
        self.tan = tan
        self.seam = seam


def weld(v, faces_v, faces_uv, vt):
    """(Punkt, UV)-Paare zu eigenen Eckpunkten machen: (Index des Punkts, UV, Dreiecke)."""
    _, same = np.unique(np.round(vt, 5), axis=0, return_inverse=True)      # gleiche Orte im Bild sind derselbe Punkt
    first = np.zeros(same.max() + 1, int)
    first[same.ravel()] = np.arange(len(vt))
    faces_uv = first[same.ravel()[faces_uv]]
    key = np.stack([faces_v.ravel(), faces_uv.ravel()], 1)
    u, inv = np.unique(key, axis=0, return_inverse=True)
    return u[:, 0], vt[u[:, 1]], inv.reshape(-1, 3)


def tangents(s):
    v, uv, t = s.v, s.uv, s.t
    e1, e2 = v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]
    d1, d2 = uv[t[:, 1]] - uv[t[:, 0]], uv[t[:, 2]] - uv[t[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(det) > 1e-14, 1 / np.where(np.abs(det) > 1e-14, det, 1), 0)[:, None]
    T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * r
    B = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * r
    tt, bb = np.zeros_like(v), np.zeros_like(v)
    for k in range(3):
        np.add.at(tt, t[:, k], T)
        np.add.at(bb, t[:, k], B)
    n = s.n
    q = tt - n * (tt * n).sum(1, keepdims=True)
    ln = np.linalg.norm(q, axis=1, keepdims=True)
    q = np.where(ln > 1e-9, q / np.maximum(ln, 1e-9), np.cross(n, [0.0, 1.0, 0.0]))
    # Godot: UV läuft nach unten, die Bitangente zeigt nach oben im Bild
    h = np.where((np.cross(n, q) * -bb).sum(1) < 0, -1.0, 1.0)
    return q, h


def smooth(v, t, val, k=1):
    """Werte über Kanten mitteln."""
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    for _ in range(k):
        s, c = np.zeros_like(val), np.zeros(len(v))
        np.add.at(s, e[:, 0], val[e[:, 1]])
        np.add.at(c, e[:, 0], 1)
        c = np.maximum(c, 1)
        val = 0.5 * val + 0.5 * s / (c[:, None] if val.ndim > 1 else c)
    return val


def shade(points, nors, tree, reach=0.28, rays=26):
    """Schatten aus der Umgebung 0..1 (1 = frei)."""
    k = np.arange(rays) + 0.5
    z = np.sqrt(1 - k / rays)
    a = np.pi * (1 + 5 ** 0.5) * k
    r = np.sqrt(1 - z * z)
    local = np.stack([r * np.cos(a), r * np.sin(a), z], 1)
    out = np.ones(len(points))
    for i in range(len(points)):
        n = nors[i]
        u = np.cross(n, [0.0, 1.0, 0.0] if abs(n[1]) < 0.9 else [1.0, 0, 0])
        u /= np.linalg.norm(u)
        D = local @ np.stack([u, np.cross(n, u), n])
        o = Vector(points[i] + n * 0.0035)
        s = 0.0
        for d in D:
            h = tree.ray_cast(o, Vector(d), reach)
            s += 1.0 if h[0] is None else min(1.0, (h[3] / reach)) ** 0.8
        out[i] = s / rays
    return out


def eyeballs(H, F):
    """Zwei Kugeln (vordere Hälfte) am Ort der Augen; UV = Ort auf der Vorderseite (-1..1 -> 0..1), G: Seite."""
    B = mh.Base.get()
    out = []
    head = F.A[mh.BI["DEF-head"]]
    for s, k in (("l", 0.0), ("r", 1.0)):
        ix = sorted({a[0] for f in B.groups["helper-%s-eye" % s] for a in f})
        p = H.v[ix]
        c = (p.max(0) + p.min(0)) / 2
        r = np.linalg.norm(p - c, axis=1).mean()
        c = head[:3, :3] @ c + head[:3, 3]
        r *= head[0, 0]
        out.append((c, r, k))
    V, N, U, T, C = [], [], [], [], []
    base = 0
    for c, r, k in out:
        for i in range(EYE_RING + 1):
            th = i / EYE_RING * np.radians(100)
            for j in range(EYE_SEG):
                ph = j / EYE_SEG * 2 * np.pi
                d = np.array([np.sin(th) * np.cos(ph), np.sin(th) * np.sin(ph), np.cos(th)])
                bulge = 0.055 * np.clip(1 - (th / np.radians(29)) ** 2, 0, 1)          # Hornhaut steht etwas vor
                V.append(c + d * r * (1 + bulge))
                N.append(d)
                U.append([0.5 + 0.5 * d[0], 0.5 - 0.5 * d[1]])
                C.append([1, k, max(d[2], 0), 1])
        for i in range(EYE_RING):
            for j in range(EYE_SEG):
                a, b = base + i * EYE_SEG + j, base + i * EYE_SEG + (j + 1) % EYE_SEG
                d, e = a + EYE_SEG, b + EYE_SEG
                T += [(a, d, b), (b, d, e)]
        base += (EYE_RING + 1) * EYE_SEG
    V = np.array(V)
    w = np.zeros((len(V), len(mh.BONES)))
    w[:, mh.BI["DEF-head"]] = 1
    return Surf("eye", V, np.array(N), np.array(U), np.array(T), w, np.array(C)), out


def outward(t, v, n):
    """Dreiecke so drehen, dass sie zur Normale passen."""
    c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    return (c * n[t].mean(1)).sum(1)


def simplify(dst, idx, v, at, weights, target, err):
    """`meshopt_simplifyWithAttributes` direkt (die Hülle des Pakets kennt die Zahlenarten nicht)."""
    from meshoptimizer._loader import lib
    f, u, z = ctypes.POINTER(ctypes.c_float), ctypes.POINTER(ctypes.c_uint), ctypes.c_size_t
    p = lambda a, t: a.ctypes.data_as(t)
    fn = lib.meshopt_simplifyWithAttributes
    fn.restype = z
    fn.argtypes = [u, u, z, f, z, z, f, z, f, z, ctypes.c_void_p, z, ctypes.c_float, ctypes.c_uint, f]
    return fn(p(dst, u), p(idx, u), len(idx), p(v, f), len(v), 12, p(at, f), at.shape[1] * 4, p(weights, f), at.shape[1], None, target, err, 0, None)


def reduce(s, target, err=0.02):
    """Weniger Dreiecke; Nähte bleiben zu, Kachelung und Normalen zählen mit."""
    if len(s.t) <= target:
        return s
    idx = s.t.astype(np.uint32).ravel()
    dst = np.zeros(len(idx), np.uint32)
    # Lider und Mund bewegen sich: Wo die Mienen ziehen, bleiben die Punkte stehen
    at = np.concatenate([s.n, s.uv * 2.0, s.col[:, :1], s.blink[:, [1, 4]] * 40], 1).astype(np.float32).copy()
    n = simplify(dst, idx, s.v.astype(np.float32).copy(), at, np.array([0.5, 0.5, 0.5, 0.6, 0.6, 0.2, 0.8, 0.8], np.float32), int(target) * 3, err)
    if n > target * 3 * 1.35:
        d2 = np.zeros(len(idx), np.uint32)
        n2 = mo.simplify(d2, idx, s.v.astype(np.float32).copy(), target_index_count=int(target) * 3, target_error=0.2)
        if n2 < n:
            dst, n = d2, n2
    return Surf(s.kind, s.v, s.n, s.uv, dst[:n].reshape(-1, 3).astype(int), s.w, s.col, s.blink, s.tan, s.seam)


def join(a, b):
    return Surf(a.kind, *[np.concatenate([getattr(a, f), getattr(b, f)]) for f in ("v", "n", "uv")], np.concatenate([a.t, b.t + len(a.v)]),
                *[np.concatenate([getattr(a, f), getattr(b, f)]) for f in ("w", "col", "blink")])


def compact(s):
    used = np.unique(s.t)
    m = np.full(len(s.v), -1)
    m[used] = np.arange(len(used))
    q = Surf(s.kind, s.v[used], s.n[used], s.uv[used], m[s.t], s.w[used], s.col[used], s.blink[used])
    q.tan = None if s.tan is None else (s.tan[0][used], s.tan[1][used])
    q.uv2 = None if getattr(s, "uv2", None) is None else s.uv2[used]
    return q


def build(key, person, bp, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = leute.body_of(person)
    B = mh.Base.get()
    rest = {b: np.array(v) for b, v in bp.REST.items()}
    hang = {b: np.array(bp.hang_of(b)) for b in mh.BONES if bp.hang_of(b) is not None}
    H = mh.Human(body)
    F = mh.Fit(H, rest, hang)
    # Lidschluss: derselbe Mensch mit geschlossenen Augen
    race = max(body["race"], key=lambda r: body["race"][r])
    faces = []
    for _, units in [("lid", {"eye-*-closure": 1.0})] + MIENEN:
        C = mh.Human(body)
        for u, k in units.items():
            for q in ([u.replace("*", sd) for sd in ("left", "right")] if "*" in u else [u]):
                i, d = B.target("expression/units/%s/%s" % (race, q))
                C.v_dm[i] += d * k
        C.v = C.v_dm * mh.DM
        faces.append(C)
    Mh = F.A[mh.BI["DEF-head"]][:3, :3]
    vh = F.to_hang(H.v, B.w)
    lid = np.concatenate([(C.v - H.v) @ Mh.T for C in faces], 1)

    # --- Kleidung
    coats = []
    dele = set()
    for name in person["clothes"]:
        spec = leute.CLOTHES[name]
        cl = mh.Cloth(mh.find(name))
        v, w = cl.fit(H)
        v = F.to_hang(v, w)
        dele |= cl.delete
        t0, _ = tri(cl.faces)
        if spec.get("sub", 1):
            v2, f2, vt = subdivide(v, cl.faces, cl.vt, spec.get("sub", 1))
            w2 = carry(v, t0, w, v2)
            w2 /= np.maximum(w2.sum(1, keepdims=True), 1e-9)
        else:
            v2, f2, vt, w2 = v, cl.faces, cl.vt, w
        t, tu = tri(f2)
        coats.append(dict(name=name, spec=spec, v=v2, t=t, tu=tu, vt=np.stack([vt[:, 0], 1 - vt[:, 1]], 1), w=w2, lay=spec["lay"]))
    coats.sort(key=lambda c: c["lay"])
    # äußere Lagen über die inneren schieben, danach verdeckte innere Dreiecke weglassen
    for i, c in enumerate(coats):
        for o in coats[:i]:
            if o["lay"] == c["lay"]:
                continue
            tr = bvh(o["v"], o["t"])
            on = normals(o["v"], o["t"])
            for _ in range(2):
                mv = np.zeros(len(c["v"]))
                nn = np.zeros_like(c["v"])
                for k, p in enumerate(c["v"]):
                    q, n, f, d = tr.find_nearest(Vector(p), 0.045)
                    if f is None:
                        continue
                    m = on[o["t"][f]].mean(0)
                    m /= max(np.linalg.norm(m), 1e-9)
                    s = float((p - np.array(q)) @ m)
                    if s < 0.007:
                        mv[k] = 0.007 - s
                        nn[k] = m
                push = smooth(c["v"], c["t"], nn * mv[:, None], 2)
                full = nn * mv[:, None]
                big = np.linalg.norm(push, axis=1) < np.linalg.norm(full, axis=1)
                push[big] = full[big]
                c["v"] = c["v"] + push
    for i, c in enumerate(coats):
        hid = np.zeros(len(c["v"]), bool)
        n = normals(c["v"], c["t"])
        for o in coats[i + 1:]:
            tr = bvh(o["v"], o["t"])
            for k, p in enumerate(c["v"]):
                if not hid[k]:
                    h = tr.ray_cast(Vector(p - n[k] * 0.002), Vector(n[k]), 0.05)
                    hid[k] = h[0] is not None
        # Gürtelschlaufen und Knöpfe, die durch den Pullover stachen: kleine sichtbare Inseln mitten im Verdeckten gelten auch als verdeckt
        if i + 1 < len(coats):
            e = np.concatenate([c["t"][:, [0, 1]], c["t"][:, [1, 2]]])
            edge = np.zeros(len(hid), bool)
            edge[e[hid[e].any(1)]] = True
            e = e[~hid[e].any(1)]
            part = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(hid),) * 2), directed=False)[1]
            size = np.bincount(part)
            hid |= (size[part] < max(size) * 0.12) & (np.bincount(part, weights=edge)[part] > 0)
        # am Rand der Verdeckung zwei Reihen stehen lassen
        for _ in range(3):
            show = ~hid
            show[np.unique(c["t"][show[c["t"]].any(1)])] = True
            hid = ~show
        c["keep"] = ~hid[c["t"]].all(1)

    # --- Haut
    head = haut.head_islands(B)
    bt, bu = tri(B.body)
    isl = np.repeat(head, [len(f) - 2 for f in B.body])
    nb = normals(vh, bt)
    hidv = np.zeros(len(vh), bool)
    if dele:
        hidv[list(dele)] = True
    used = np.unique(bt)
    for c in coats:
        tr = bvh(c["v"], c["t"])
        for k in used:
            if not hidv[k]:
                hidv[k] = tr.ray_cast(Vector(vh[k] - nb[k] * 0.012), Vector(nb[k]), 0.06)[0] is not None
    for _ in range(2):
        show = ~hidv
        show[np.unique(bt[show[bt]].ravel() if False else bt[show[bt].any(1)])] = True
        hidv = ~show
    if dele:
        hidv[list(dele)] = True
    keep = ~hidv[bt].any(1)
    # Haut unter der Kleidung etwas zurücknehmen (keine Haut, die durch den Stoff sticht)
    pull = np.zeros(len(vh))
    for c in coats:
        tr = bvh(c["v"], c["t"])
        cn = normals(c["v"], c["t"])
        for k in np.unique(bt[keep]):
            q, _, f, d = tr.find_nearest(Vector(vh[k]), 0.012)
            if f is None:
                continue
            m = cn[c["t"][f]].mean(0)
            s = float((vh[k] - np.array(q)) @ m) / max(np.linalg.norm(m), 1e-9)
            edge = tr.ray_cast(Vector(vh[k] - nb[k] * 0.012), Vector(nb[k]), 0.06)[0] is not None
            if edge and s > -0.004:
                pull[k] = max(pull[k], s + 0.004)
    vh = vh - nb * pull[:, None]
    vt = B.vt.copy()
    uvh, uvr = haut.map_uv(vt, True), haut.map_uv(vt, False)
    vt2 = np.concatenate([uvr, uvh])
    ix, uv, t = weld(vh, bt[keep], bu[keep] + np.where(isl[keep], len(vt), 0)[:, None], vt2)
    skin = Surf("skin", vh[ix], nb[ix], uv, t, B.w[ix], None, lid[ix])
    mask = np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "masken.npz"))

    def look(m, uv):
        a = mask[m]
        x = np.clip((uv[:, 0] * a.shape[1]).astype(int), 0, a.shape[1] - 1)
        y = np.clip((uv[:, 1] * a.shape[0]).astype(int), 0, a.shape[0] - 1)
        return a[y, x] / 255.0
    skin.col[:, 1] = look("scalp", uv)
    skin.col[:, 2] = look("beard", uv)

    eye, balls = eyeballs(H, F)
    eye_y = (balls[0][0][1] + balls[1][0][1]) / 2

    # --- Brauen und Wimpern
    small = haut.small_names()
    parts = []
    for k in ("brow", "lash"):
        cl = mh.Cloth(mh.find(body[k]))
        v, w = cl.fit(H)
        d = np.concatenate([(cl.fit(C)[0] - v) @ Mh.T for C in faces], 1)
        p = F.to_hang(v, w)
        a, b = tri(cl.faces)
        n = normals(p, a)
        i = small.index(body[k])
        ux = np.stack([(cl.vt[:, 0] % 1.0001 + i % 2) / 2, (1 - cl.vt[:, 1] % 1.0001 + i // 2) / 4], 1)
        q, uv, t = weld(p, a, b, ux)
        s = Surf("brow", p[q], n[q], uv, t, w[q], None, d[q])
        s.col[:, 1] = 0.0 if k == "brow" else 1.0
        parts.append(s)
    n0 = len(parts[0].v)
    brow = Surf("brow", *[np.concatenate([getattr(p, f) for p in parts]) for f in ("v", "n", "uv")], np.concatenate([parts[0].t, parts[1].t + n0]),
                *[np.concatenate([getattr(p, f) for p in parts]) for f in ("w", "col", "blink")])

    # --- Zähne und Zunge: hängen an der Fläche der Augen (kein eigener Zeichenaufruf), Farbe je Punkt, COLOR.a = 0
    for name in ("teeth_shape01", "tongue01"):
        cl = mh.Cloth(mh.find(name))
        v, w = cl.fit(H)
        d = np.concatenate([(cl.fit(C)[0] - v) @ Mh.T for C in faces], 1)
        p = F.to_hang(v, w)
        a, b = tri(cl.faces)
        q, uv, t = weld(p, a, b, cl.vt)
        im = np.asarray(Image.open(glob.glob(cl.dir + "/t*e*h*.png")[0] if name[0:2] == "te" else cl.dir + "/tongue01_diffuse.png").convert("RGB"), np.float32) / 255
        y = np.clip(((1 - uv[:, 1] % 1.0) * im.shape[0]).astype(int), 0, im.shape[0] - 1)
        x = np.clip((uv[:, 0] % 1.0 * im.shape[1]).astype(int), 0, im.shape[1] - 1)
        ws = np.zeros((len(q), len(mh.BONES)))
        ws[:, mh.BI["DEF-head"]] = 1
        s = Surf("eye", p[q], normals(p, a)[q], uv * 0 + 0.5, t, ws, np.concatenate([im[y, x], np.zeros((len(q), 1))], 1), d[q])
        mund = s if name[0:2] == "te" else join(mund, s)
    eye_near = join(eye, reduce(mund, 1500, 0.03))

    # --- Kleidung als Flächen
    fab = []
    for c in coats:
        n = normals(c["v"], c["t"])
        q, uv, t = weld(c["v"], c["t"][c["keep"]], c["tu"][c["keep"]], c["vt"])
        s = Surf(c["spec"]["tex"], c["v"][q], n[q], uv, t, c["w"][q])
        s.tris = c["spec"]["tris"]
        fab.append(s)

    # --- Zubehör und Uniform (Mütze, Weste, Schürze …): eine Fläche
    full_t = bt[isl]
    z = None
    if person.get("gear"):
        av, at, aw, o = [vh], [bt], [B.w], len(vh)
        for c in coats:
            av.append(c["v"])
            at.append(c["t"] + o)
            aw.append(c["w"])
            o += len(c["v"])
        kv = np.unique(full_t)
        z = zeug.Zeug(F.dst, np.concatenate(av), np.concatenate(at), np.concatenate(aw), vh, full_t[np.isin(full_t, kv).all(1)], eye_y)
        z.hc[2] = (vh[kv][:, 2].max() + vh[kv][:, 2].min()) / 2 - 0.008
        z.coats = {c["name"]: (c["v"], c["t"][c["keep"]], c["w"]) for c in coats}
        z.outer = coats[-1]["name"]
        z.legs = next((c["name"] for c in coats if c["lay"] == 1), z.outer)
        z.wear(person["gear"], H, F)
        q = z.parts()
        t = q["t"]
        t = np.where((outward(t, q["v"], q["n"]) < 0)[:, None], t[:, ::-1], t)
        s = Surf("zeug", q["v"], q["n"], q["uv"], t, q["w"] / np.maximum(q["w"].sum(1, keepdims=True), 1e-9), q["col"])
        s.tris = 9000
        fab.append(s)

    # --- Haar
    dens = np.zeros(len(vh))
    dens[ix] = skin.col[:, 1]
    # Dichte auch für verdeckte Stellen: von allen Kopfpunkten
    allix, alluv, _ = weld(vh, full_t, bu[isl], uvh)
    dens[allix] = look("scalp", alluv)
    # Haaransatz nach vorn holen (die Vorlage hat eine hohe Stirn): alles, was bis `front` Meter vor dem gemalten Haar liegt, über den Brauen
    front = body.get("front", 0.012)
    kopf = np.unique(full_t)
    hair_v = kopf[dens[kopf] > 0.55]
    dd, _ = cKDTree(vh[hair_v]).query(vh[kopf])
    up = np.clip((vh[kopf][:, 1] - (eye_y + 0.040)) / 0.012, 0, 1)
    new = np.clip(1.25 - dd / max(front, 1e-4), 0, 1) * up
    dens[kopf] = np.maximum(dens[kopf], new)
    # ganz oben wächst immer Haar (außer bei Glatzen); der Ansatz ist nicht schnurgerade
    if body.get("crown", True):
        q = vh[kopf]
        line = eye_y + body.get("line", 0.080) + 0.004 * np.sin(q[:, 0] * 190 + 1.0) + 0.05 * np.abs(q[:, 0])
        dens[kopf] = np.maximum(dens[kopf], np.clip((q[:, 1] - line) / 0.010 + 0.5, 0, 1))
    # im Nacken und am Hals wächst nichts
    dens *= np.clip((vh[:, 1] - (eye_y - 0.085)) / 0.012, 0, 1)
    # hinter und unter den Ohren auch nicht (dort standen einzelne Büschel ab)
    dens *= 1 - np.clip((eye_y - 0.035 - vh[:, 1]) / 0.010, 0, 1) * np.clip((np.abs(vh[:, 0]) - 0.046) / 0.006, 0, 1)
    skin.col[:, 1] = dens[ix]
    bd = np.zeros(len(vh))
    bd[allix] = look("beard", alluv)
    solid_v = np.concatenate([vh] + [c["v"] for c in coats])
    so = [bt[~isl]]
    o = len(vh)
    for c in coats:
        so.append(c["t"] + o)
        o += len(c["v"])
    cards = []
    hd = None
    if body["hair"]:
        hd = haar.Head(vh, full_t, dens, eye_y, solid_v, np.concatenate(so))
        cards = zeug.cut_hair(haar.grow(hd, body["hair"], 7 + sum(map(ord, key))), z)
    center = np.array([0, eye_y + 0.02, balls[0][0][2] - 0.075])
    if body.get("beard", 0) > 0.02:
        cards = cards + haar.beard(vh, full_t, bd, 11, length=0.005 + 0.014 * body["beard"], n=6500)

    def hair_surf(thin):
        m = haar.mesh(cards, center, thin)
        w = np.zeros((len(m["v"]), len(mh.BONES)))
        w[:, mh.BI["DEF-head"]] = 1
        low = m["v"][:, 1] < eye_y - 0.10
        if low.any():
            # langes Haar hängt weich zwischen Kopf, Hals und Brust
            y = m["v"][:, 1]
            k = np.clip((eye_y - 0.10 - y) / 0.13, 0, 1)
            w[:, mh.BI["DEF-head"]] = 1 - k
            w[:, mh.BI["DEF-neck"]] = k * np.clip(1 - (k - 0.4) / 0.6, 0, 1)
            w[:, mh.BI["DEF-spine.003"]] = 1 - w[:, mh.BI["DEF-head"]] - w[:, mh.BI["DEF-neck"]]
        col = np.stack([np.ones(len(w)), m["c"], np.zeros(len(w)), np.ones(len(w))], 1)
        s = Surf("hair", m["v"], m["n"], m["uv"], m["f"], w, col)
        s.tan = (m["t"], np.ones(len(w)))
        if thin > 0.2 and body.get("beard", 0) > 0.02:          # der Bart geht mit dem Kiefer
            d, i = cKDTree(skin.v).query(s.v)
            s.blink = skin.blink[i] * np.clip((0.030 - d) / 0.012, 0, 1)[:, None] * np.clip((eye_y - 0.015 - s.v[:, 1]) / 0.02, 0, 1)[:, None]
            s.blink[:, :3] = 0
        return s

    # --- Schatten aus der Umgebung
    av = np.concatenate([skin.v] + [f.v for f in fab])
    at, o = [skin.t], len(skin.v)
    for f in fab:
        at.append(f.t + o)
        o += len(f.v)
    tree = bvh(av, np.concatenate(at))
    for s in [skin] + fab:
        a = shade(s.v, s.n, tree)
        s.col[:, 0] = np.clip(smooth(s.v, s.t, a, 1), 0, 1)
    if hd is not None and STY(body)["len"][0] > 0.03:
        # Haar beschattet Kopfhaut, Stirn und Hals
        pts = np.concatenate([c[0][1:] for c in cards])
        kd = cKDTree(pts)
        d, _ = kd.query(skin.v)
        skin.col[:, 0] *= 0.62 + 0.38 * np.clip((d - 0.004) / 0.018, 0, 1)
    hs = hair_surf(1.0) if cards else None

    # --- Stufen
    lods = []
    for lv, (sk, cf, thin) in enumerate(((0.85, 1.0, 1.0), (0.30, 0.28, 0.36), (0.07, 0.11, 0.09))):
        L = []
        s = reduce(skin, max(500, int(len(skin.t) * sk)), (0.004, 0.02, 0.06)[lv])
        L.append(s)
        if lv < 2:
            L.append(eye_near if lv == 0 else eye)
            L.append(brow)
        if hs is not None:
            L.append(hs if lv == 0 else hair_surf(thin))
        for f in fab:
            n = min(len(f.t), f.tris) if lv == 0 else int(min(len(f.t), f.tris) * cf)
            L.append(reduce(f, n, 0.004 if lv == 0 else (0.02 if lv == 1 else 0.07)))
        if lv == 1:
            shadow = [solid([x for x in L if x.kind not in ("eye", "brow", "hair")])] + [x for x in L if x.kind == "hair"]
        if lv == 2:
            L = [far(L, body)]
        lods.append([finish(compact(x), F) for x in L])
    lods.append([finish(compact(x), F) for x in shadow])          # vierte Datei: nur für Schatten
    write(key, person, lods, out, balls)
    return {"tris": [[(s["kind"], len(s["t"])) for s in l] for l in lods]}


def solid(parts):
    """Haut und Kleidung als eine Fläche (nur für Schatten: ein Zeichenaufruf statt sechs)."""
    out = parts[0]
    for p in parts[1:]:
        out = join(out, p)
    out.kind = "solid"
    out.blink = out.blink * 0
    return out


IMG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/platz/leute")
SMALL = {}


def small(name):
    """Bild auf 128 Punkte gemittelt (Farbe eines Punkts aus der Ferne)."""
    if name not in SMALL:
        SMALL[name] = np.asarray(Image.open(os.path.join(IMG, name + ".webp")).convert("RGB").resize((128, 128), Image.BOX), np.float32) / 255
    return SMALL[name]


def far(parts, body):
    """Ferne Stufe: alles in einer Fläche. COLOR = Farbe aus dem Bild (rgb) und Schatten (a), UV = Strähnenbild (nur Haar),
    UV2 = (Teil: 0 Haut, 1 Haar, 2.. Kleidung in der Reihenfolge der Stücke; Haaransatz)."""
    out, no = None, 2
    for s in parts:
        idx = {"skin": 0, "hair": 1}.get(s.kind, no)
        no += (idx == no) * (2 if s.kind == "zeug" else 1)          # Zubehör hat zwei Farben: Teil k und k + 1
        col = np.ones((len(s.v), 4))
        uv2 = np.zeros((len(s.v), 2))
        uv2[:, 0] = idx
        if idx == 1:
            col[:, 1] = s.col[:, 1]
        else:
            im = small("haut_" + body["skin"] if idx == 0 else "stoff_" + s.kind)
            x = np.clip((s.uv[:, 0] % 1.0001 * 128).astype(int), 0, 127)
            y = np.clip((s.uv[:, 1] % 1.0001 * 128).astype(int), 0, 127)
            col[:, :3] = im[y, x]
            col[:, 3] = s.col[:, 0]
            uv2[:, 1] = s.col[:, 1] if idx == 0 or s.kind == "zeug" else 1
            if s.kind == "zeug":
                uv2[:, 0] += (s.col[:, 2] > 0.5) & (s.col[:, 1] > 0.5)
                s.v = s.v + s.n * ((s.col[:, 2] > 0.5) & (s.col[:, 1] < 0.5))[:, None] * 0.009          # Aufnäher über den groben Stoff
        t = s.tan if s.tan is not None else tangents(s)
        q = Surf("fern", s.v, s.n, s.uv if idx == 1 else s.uv * 0, s.t, s.w, col, s.blink * 0)
        q.tan, q.uv2 = t, uv2
        if out is None:
            out = q
        else:
            a = out
            out = join(a, q)
            out.tan = (np.concatenate([a.tan[0], np.asarray(t[0])]), np.concatenate([a.tan[1], np.asarray(t[1])]))
            out.uv2 = np.concatenate([a.uv2, uv2])
    return out


def STY(body):
    return haar.STYLES[body["hair"]] if body["hair"] else {"len": (0, 0, 0)}


def coarse(n, k):
    """Richtungen auf k Schritte der Achteck-Abbildung runden, mit der Godot sie speichert (kleinere Dateien, unter 0,5 Grad Abweichung)."""
    q = n / np.maximum(np.abs(n).sum(1, keepdims=True), 1e-9)
    sg = np.where(q >= 0, 1.0, -1.0)
    xy = np.where(q[:, 2:3] >= 0, q[:, :2], (1 - np.abs(q[:, [1, 0]])) * sg[:, :2])
    xy = np.round((xy * 0.5 + 0.5) * k) / k * 2 - 1
    z = 1 - np.abs(xy).sum(1)
    f = np.maximum(-z, 0)[:, None]
    out = np.concatenate([xy + np.where(xy >= 0, -f, f), z[:, None]], 1)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)


def finish(s, F):
    """Hängende Haltung -> Ruhelage, vier Knochen je Punkt."""
    ix = np.argsort(-s.w, axis=1)[:, :4]
    w4 = np.take_along_axis(s.w, ix, 1)
    w4 = np.where(w4 < 0.004, 0, w4)
    w4 /= w4.sum(1, keepdims=True)
    W = np.zeros_like(s.w)
    np.put_along_axis(W, ix, w4, 1)
    tan, h = s.tan if s.tan is not None else tangents(s)
    v, n, t = F.to_rest(s.v, W, (s.n, tan))
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    # nie eine leere oder zur Normale parallele Tangente (sonst rechnet der Shader mit ungültigen Zahlen: schwarze Kästchen)
    bad = np.linalg.norm(n, axis=1) < 0.5
    n[bad] = [0.0, 0.0, 1.0]
    t = t - n * (t * n).sum(1, keepdims=True)
    ln = np.linalg.norm(t, axis=1)
    alt = np.cross(n, np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))
    t = np.where(ln[:, None] < 1e-3, alt, t)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    # auf 0,06 mm und 1/8192 Bild gerundet: kleinere Dateien, gleiche Ecken bleiben gleich
    fine = s.kind in ("skin", "eye", "brow")
    g = 16384 if fine else (4096 if s.kind in ("fern", "solid") else 8192)
    v = np.round(v * g) / g
    n, t = coarse(n, 511 if fine else (127 if g == 8192 else 63)), coarse(t, 63 if g == 4096 else 127)
    w4 = np.round(w4 * 85) / 85
    w4[:, 0] = 1 - w4[:, 1:].sum(1)
    # Godot zeichnet Vorderseiten im Uhrzeigersinn
    tr = s.t[:, ::-1]
    cr = np.cross(v[s.t[:, 1]] - v[s.t[:, 0]], v[s.t[:, 2]] - v[s.t[:, 0]])
    ok = np.linalg.norm(cr, axis=1) > 1e-12
    tr = tr[ok]
    flat = tr.astype(np.uint32).ravel()
    opt = np.zeros_like(flat)
    if s.kind == "hair":                # Bänder liegen schon der Reihe nach
        opt = flat
    else:
        mo.optimize_vertex_cache(opt, flat, len(flat), len(v))
    out = dict(kind=s.kind, v=v, n=n, tan=np.concatenate([t, h[:, None]], 1), uv=np.round(s.uv * 4096) / 4096, uv2=s.uv2 if getattr(s, "uv2", None) is not None else s.uv * 0, col=np.clip(s.col, 0, 1), blink=s.blink, b=ix, w=w4)
    # Punkte in der Reihenfolge, in der die Dreiecke sie brauchen: schneller zu lesen und deutlich kleiner gepackt
    seen, first = np.unique(opt, return_index=True)
    order = seen[np.argsort(first)]
    new = np.zeros(len(v), int)
    new[order] = np.arange(len(order))
    out = {k: (q[order] if isinstance(q, np.ndarray) else q) for k, q in out.items()}
    out["t"] = new[opt].reshape(-1, 3)
    return out


def write(key, person, lods, out, balls):
    blob, idx = bytearray(), []
    for lv in lods:
        L = []
        for s in lv:
            L.append(dict(kind=s["kind"], v=len(s["v"]), t=len(s["t"]), off=len(blob)))
            for k, ty in (("v", "<f4"), ("n", "<f4"), ("tan", "<f4"), ("uv", "<f4"), ("uv2", "<f4"), ("col", "<f4"), ("blink", "<f4"), ("b", "<i4"), ("w", "<f4"), ("t", "<i4")):
                blob += s[k].astype(ty).tobytes()
        idx.append(L)
    open(os.path.join(out, key + ".bin"), "wb").write(bytes(blob))
    json.dump(dict(bones=mh.BONES, lods=idx, body=person["body"], clothes=person["clothes"]), open(os.path.join(out, key + ".json"), "w"))
