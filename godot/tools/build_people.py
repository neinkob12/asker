#!/usr/bin/env python3
"""Baukasten für die Leute im Godot-Spiel: Körper, Kleidung, Köpfe, Haare, Hüte, Bärte, Brillen als Teile,
alle auf dem Skelett der Quaternius-Bibliothek (Universal Animation Library) gewichtet.

Aufruf (aus der Repo-Wurzel), braucht Blender als Python-Paket (pip install bpy numpy):
    python3 godot/tools/build_people.py

Ergebnis: godot/assets/characters/people/parts.bin und parts.json (Teile mit Eckpunkten, Dreiecken, Knochengewichten
und einem Farb-Platz je Eckpunkt). Godot setzt daraus zur Laufzeit pro Person ein Mesh zusammen (scripts/person_model.gd).

Alles ist deterministisch (kein Zufall). Das Skelett wird nur gelesen (Ruhelage aus der glTF), nicht verändert,
so laufen die Animationen der Bibliothek unverändert auf den neuen Körpern.
"""
import gzip
import json
import math
import os
import struct
import sys

import bpy  # noqa: F401  (muss vor bmesh kommen)
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import people_body as body  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.dirname(HERE)
GLTF = os.path.join(GODOT, "assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf")
OUT = os.path.join(GODOT, "assets/characters/people")

REF_DEFAULT = Vector((0, 1.7, 0.01))

# Detailstufe: True baut die Teile für ferne Figuren (weniger Seiten, jeder zweite Ring, keine kleinen Kästchen)
LOD = [False]
LOD_SIDES = 0.5
LOD_MIN_BOX = 0.045

# Kopf, Haar, Hut, Bart und Brille sind in einem größeren Maß modelliert (aus der ersten Fassung) und werden beim Schreiben
# um das Kinn herum verkleinert: ein Kopf von 24 cm auf 1,82 m Körper sind rund 7,5 Köpfe, wie bei einem Menschen.
HEAD_PARTS = ("head_", "hair_", "hat_", "beard_", "glasses_")
HEAD_SCALE = (0.82, 0.865, 0.85)
HEAD_PIVOT = Vector((0, 1.575, 0.0))

# Farb-Plätze: je Person gibt es eine Palette mit diesen Einträgen (scripts/person_look.gd)
SLOTS = ["skin", "hair", "top", "top2", "bottom", "shoes", "sole", "eyewhite", "iris", "lip", "frame", "hat", "hat2",
         "brow", "stubble", "bottom2", "lens", "badge",
         # Auftrag 55 (figures): neue Plätze nur hinten dran
         "layer", "layer2", "acc", "acc2", "metal"]
SLOT = {n: i for i, n in enumerate(SLOTS)}

# ---------------------------------------------------------------------------------------------------------------
# Skelett lesen: nur die Gelenkpositionen der Ruhelage
# ---------------------------------------------------------------------------------------------------------------


def load_rest():
    g = json.load(open(GLTF))
    nodes = g["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i

    def mat(n):
        t = np.array(n.get("translation", [0, 0, 0]))
        x, y, z, w = n.get("rotation", [0, 0, 0, 1])
        s = n.get("scale", [1, 1, 1])
        R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        M = np.eye(4)
        M[:3, :3] = R * np.array(s)
        M[:3, 3] = t
        return M

    def glob(i):
        M = mat(nodes[i])
        while i in parent:
            i = parent[i]
            M = mat(nodes[i]) @ M
        return M

    pos = {}
    for i, n in enumerate(nodes):
        if n["name"].startswith("DEF-"):
            pos[n["name"]] = Vector(glob(i)[:3, 3])
    joints = [nodes[j]["name"] for j in g["skins"][0]["joints"]]
    return pos, joints


REST, SKIN_JOINTS = load_rest()
BONES = sorted(REST.keys())
BONE_INDEX = {n: i for i, n in enumerate(BONES)}
# Wichtige Höhen (aus dem Skelett)
Y_THIGH = REST["DEF-thigh.L"].y
Y_KNEE = REST["DEF-shin.L"].y
Y_ANKLE = REST["DEF-foot.L"].y
X_SHOULDER = REST["DEF-upper_arm.L"].x
X_ELBOW = REST["DEF-forearm.L"].x
X_WRIST = REST["DEF-hand.L"].x
Z_ARM = REST["DEF-upper_arm.L"].z

# ---------------------------------------------------------------------------------------------------------------
# Hänge-Haltung der Arme: mittlere Haltung aus dem Gehen der Bibliothek, gemessen gegen den oberen Rumpf (`spine.003`).
# In dieser Haltung wird modelliert (siehe people_body.py), `Part.finish` rechnet in die Ruhelage zurück.
# ---------------------------------------------------------------------------------------------------------------

HANG_CLIP = "Walk_Formal_Loop"


def load_hang():
    g = json.load(open(GLTF))
    raw = open(os.path.join(os.path.dirname(GLTF), g["buffers"][0]["uri"]), "rb").read()
    nodes = g["nodes"]
    idx = {n["name"]: i for i, n in enumerate(nodes)}
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}

    def acc(k):
        a = g["accessors"][k]
        v = g["bufferViews"][a["bufferView"]]
        n = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(raw, dtype=np.float32, count=a["count"] * n, offset=off).reshape(a["count"], n)

    anim = [x for x in g["animations"] if x["name"] == HANG_CLIP][0]
    rot = {}
    for c in anim["channels"]:
        if c["target"]["path"] == "rotation":
            sm = anim["samplers"][c["sampler"]]
            rot[c["target"]["node"]] = (acc(sm["input"])[:, 0], acc(sm["output"]))

    def local(i, t):
        n = nodes[i]
        q = n.get("rotation", [0, 0, 0, 1])
        if t is not None and i in rot:
            tt, qq = rot[i]
            q = qq[int(np.argmin(np.abs(tt - t)))]
        M = Quaternion((q[3], q[0], q[1], q[2])).normalized().to_matrix().to_4x4()
        M.translation = Vector(n.get("translation", [0, 0, 0]))
        return M

    def glob(name, t):
        i = idx[name]
        M = local(i, t)
        while i in parent:
            i = parent[i]
            M = local(i, t) @ M
        return M

    dur = max(float(v[0][-1]) for v in rot.values())
    out = {}
    flip = Matrix.Diagonal((-1, 1, 1, 1))
    for b in ("DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand"):
        qs, ps = [], []
        for side in "LR":
            for k in range(16):
                t = dur * k / 16
                trunk = glob("DEF-spine.003", t) @ glob("DEF-spine.003", None).inverted()
                M = trunk.inverted() @ glob(b + "." + side, t) @ glob(b + "." + side, None).inverted()
                if side == "R":
                    M = flip @ M @ flip
                q = M.to_quaternion()
                if qs and q.dot(qs[0]) < 0:
                    q.negate()
                qs.append(q)
                ps.append(M @ REST[b + ".L"])
        q = Quaternion((sum(x.w for x in qs), sum(x.x for x in qs), sum(x.y for x in qs), sum(x.z for x in qs))).normalized()
        p = sum(ps, Vector()) / len(ps)
        M = q.to_matrix().to_4x4()
        M.translation = p - q @ REST[b + ".L"]
        out[b + ".L"] = M
        out[b + ".R"] = flip @ M @ flip
    # Gelenke genau aneinander: Oberarm sitzt auf der Schulter, Unterarm am Ellbogen, Hand am Handgelenk
    for s in "LR":
        for a, c in (("DEF-shoulder.", "DEF-upper_arm."), ("DEF-upper_arm.", "DEF-forearm."), ("DEF-forearm.", "DEF-hand.")):
            want = out[a + s] @ REST[c + s]
            M = out[c + s]
            M.translation = M.translation + want - (M @ REST[c + s])
    return out


HANG = load_hang()


def hang_of(bone):
    if bone in HANG:
        return HANG[bone]
    if bone.startswith(("DEF-f_", "DEF-thumb")):
        return HANG["DEF-hand." + bone[-1]]
    return None


body.setup_rig(REST, HANG)
smooth = body.smooth
w_torso = lambda p: body.w_trunk(p.y)


def chain_w(s, bones, bounds, w):
    """Gewichte entlang einer Knochenkette: bounds[i] ist die Grenze zwischen bones[i] und bones[i+1]."""
    ts = [smooth(b - w, b + w, s) for b in bounds]
    out = {}
    prev = 1.0
    for i, b in enumerate(bones):
        nxt = ts[i] if i < len(ts) else 0.0
        v = prev - nxt
        if v > 1e-4:
            out[b] = out.get(b, 0.0) + v
        prev = nxt
    return out


def w_foot(p):
    side = "L" if p.x >= 0 else "R"
    return chain_w(p.z, ["DEF-foot." + side, "DEF-toe." + side], [0.10], 0.035)


def w_head(p):
    return {"DEF-head": 1.0}


def normalize(w):
    # Höchstens vier Knochen, Summe 1
    items = sorted(w.items(), key=lambda kv: -kv[1])[:4]
    s = sum(v for _, v in items)
    if s <= 0:
        return [("DEF-hips", 1.0)]
    return [(b, v / s) for b, v in items]


# ---------------------------------------------------------------------------------------------------------------
# Teile bauen
# ---------------------------------------------------------------------------------------------------------------


class Part:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.slot_l = self.bm.verts.layers.int.new("slot")
        self.shade_l = self.bm.verts.layers.float.new("shade")
        self.au_l = self.bm.verts.layers.float.new("au")     # örtliche Koordinate (blau/alpha der Eckpunktfarbe), nur Augen
        self.av_l = self.bm.verts.layers.float.new("av")
        self.wts = {}  # Vert-Index -> Liste (Knochen, Gewicht)
        self.verts = []  # (bmvert, weights)
        self.inward = set()   # Bänder, deren Vorderseite nach innen zeigt
        self.grps = {}   # Fläche -> Kennung des Bands
        self.refs = {}   # Fläche -> Bezugspunkt (die Normale zeigt von ihm weg)

    def vert(self, p, wf, slot, shade=1.0, aux=(0.0, 1.0), rest=False):
        """`wf`: Gewichte als dict oder Funktion des Ortes. `rest`: Punkt steht schon in der Ruhelage (Hände)."""
        v = self.bm.verts.new(Vector(p))
        v[self.slot_l] = SLOT[slot] if isinstance(slot, str) else slot
        v[self.shade_l] = shade
        v[self.au_l] = aux[0]
        v[self.av_l] = aux[1]
        v.index = len(self.verts)
        self.verts.append((v, normalize(wf if isinstance(wf, dict) else wf(Vector(p))), rest))
        return v

    def copy(self, v, p, shade, slot):
        """Neuer Punkt mit den Gewichten eines vorhandenen (Saum, Bündchen, Dicke)."""
        old = self.verts[v.index]
        return self.vert(p, dict(old[1]), slot, shade, rest=old[2])

    def cord(self, path, r, wf, slot, flat=1.0, shade=0.95):
        """Band oder Schnur entlang eines Wegs: halbe Breite r, Dicke r * flat, flache Seite zum Körper."""
        rows = []
        n = len(path)
        for i, p in enumerate(path):
            p = Vector(p)
            t = (Vector(path[min(i + 1, n - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
            out = Vector((p.x, 0.0, p.z + 0.01))
            if p.y > 1.485:
                out += Vector((0, 0.12, 0))
            out = (out - t * out.dot(t)).normalized()
            wd = t.cross(out).normalized()
            y = p.y
            w = wf(y) if wf is body.w_trunk else wf(p)
            rows.append([self.vert(p + wd * r * a + out * r * flat * b, w, slot, shade) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
        for i in range(n - 1):
            ref = (Vector(path[i]) + Vector(path[i + 1])) / 2
            for k in range(4):
                if k == 2 and flat < 1.0:
                    continue             # die Unterseite liegt am Körper
                self.quad(rows[i][k], rows[i][(k + 1) % 4], rows[i + 1][(k + 1) % 4], rows[i + 1][k], ref)

    def quad(self, a, b, c, d, ref=None, grp=None):
        """`grp`: Flächen mit derselben Kennung haben denselben Umlaufsinn, die Mehrheit bestimmt außen (auch in Mulden)."""
        try:
            f = self.bm.faces.new((a, b, c, d))
            self.refs[f] = ref
            self.grps[f] = grp
        except ValueError:
            pass

    def tri(self, a, b, c, ref=None, grp=None):
        try:
            f = self.bm.faces.new((a, b, c))
            self.refs[f] = ref
            self.grps[f] = grp
        except ValueError:
            pass

    def loft(self, rings, wf, slot, sides=8, cap0=False, cap1=False, shade=1.0, shade_fn=None):
        """rings: Liste (Mitte, Halbachse a, Halbachse b); Querschnitt Ellipse; Seiten entlang der Ringe."""
        if LOD[0]:
            sides = max(4, int(round(sides * LOD_SIDES)))
            if len(rings) > 4:
                keep = list(range(0, len(rings), 3 if len(rings) >= 9 else 2))
                if keep[-1] != len(rings) - 1:
                    keep.append(len(rings) - 1)
                rings = [rings[i] for i in keep]
        rv = []
        for ri, (c, a, b) in enumerate(rings):
            row = []
            for k in range(sides):
                ang = (k + 0.5) * 2 * math.pi / sides
                p = Vector(c) + Vector(a) * math.cos(ang) + Vector(b) * math.sin(ang)
                sh = shade_fn(p) if shade_fn else shade
                row.append(self.vert(p, wf, slot, sh))
            rv.append(row)
        for i in range(len(rv) - 1):
            ref = Vector(rings[i][0]).lerp(Vector(rings[i + 1][0]), 0.5)
            for k in range(sides):
                self.quad(rv[i][k], rv[i][(k + 1) % sides], rv[i + 1][(k + 1) % sides], rv[i + 1][k], ref)
        for end, cap in ((0, cap0), (1, cap1)):
            if not cap:
                continue
            row = rv[0] if end == 0 else rv[-1]
            c = Vector(rings[0 if end == 0 else -1][0])
            cv = self.vert(c, wf, slot, shade_fn(c) if shade_fn else shade)
            ref = Vector(rings[1 if end == 0 else -2][0])
            for k in range(sides):
                self.tri(row[k], row[(k + 1) % sides], cv, ref)
        return rv

    def box(self, c, size, wf, slot, shade=1.0, rot=None, aux=False):
        if LOD[0] and max(size) < LOD_MIN_BOX:
            return []
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        pts = []
        for i in range(8):
            x = sx if i & 1 else -sx
            y = sy if i & 2 else -sy
            z = sz if i & 4 else -sz
            p = Vector((x, y, z))
            if rot is not None:
                p = rot @ p
            pts.append(self.vert(Vector(c) + p, wf, slot, shade, (1.0 if i & 1 else 0.0, 1.0 if i & 2 else 0.0) if aux else (0.0, 1.0)))
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.quad(*[pts[i] for i in f], ref=Vector(c))
        return pts

    def finish(self):
        if self.name.startswith(HEAD_PARTS):
            for v, _, _ in self.verts:
                v.co = Vector((v.co.x * HEAD_SCALE[0], HEAD_PIVOT.y + (v.co.y - HEAD_PIVOT.y) * HEAD_SCALE[1], HEAD_PIVOT.z + (v.co.z - HEAD_PIVOT.z) * HEAD_SCALE[2]))
            for f, r in self.refs.items():
                if r is not None:
                    self.refs[f] = Vector((r.x * HEAD_SCALE[0], HEAD_PIVOT.y + (r.y - HEAD_PIVOT.y) * HEAD_SCALE[1], HEAD_PIVOT.z + (r.z - HEAD_PIVOT.z) * HEAD_SCALE[2]))
        self.bm.normal_update()
        votes = {}
        for f in self.bm.faces:
            ref = self.refs.get(f)
            if ref is None:
                ref = REF_DEFAULT
            mid = sum((v.co for v in f.verts), Vector()) / len(f.verts)
            g = self.grps.get(f) or f
            votes[g] = votes.get(g, 0.0) + f.normal.dot(mid - ref) * f.calc_area()
        for f in self.bm.faces:
            g = self.grps.get(f) or f
            if (votes[g] < 0) != (g in self.inward):
                f.normal_flip()
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        bm = self.bm
        # Weiche Normalen: nach Fläche gewichtet, über Nähte hinweg (gleicher Ort = gleiche Normale)
        acc = {}
        at = {}
        for f in bm.faces:
            a, b, c = [v.co for v in f.verts]
            fn = (b - a).cross(c - a)
            for v in f.verts:
                k = at.get(v.index)
                if k is None:
                    k = at[v.index] = (round(v.co.x * 5000), round(v.co.y * 5000), round(v.co.z * 5000))
                acc[k] = acc.get(k, Vector()) + fn
        bm.verts.ensure_lookup_table()
        used = {}
        order = []
        for f in bm.faces:
            for v in f.verts:
                if v.index not in used:
                    used[v.index] = len(order)
                    order.append(v)
        out = {k: [] for k in ("pos", "nrm", "shade", "slot", "au", "av", "joints", "weights")}
        for v in order:
            _, ws, rest = self.verts[v.index]
            p = v.co.copy()
            n = acc[at[v.index]]
            n = n.normalized() if n.length > 1e-12 else Vector((0, 1, 0))
            if not rest and any(hang_of(b) is not None for b, _ in ws):
                # Umkehrung der Gewichtung: aus der Hänge-Haltung in die Ruhelage
                M = Matrix.Diagonal((0, 0, 0, 0))
                for b, w in ws:
                    H = hang_of(b)
                    M = M + (H if H is not None else Matrix.Identity(4)) * w
                inv = M.inverted()
                p = (inv @ p.to_4d()).to_3d()
                n = (inv.to_3x3() @ n).normalized()
            out["pos"].append(tuple(p))
            out["nrm"].append(tuple(n))
            out["shade"].append(v[self.shade_l])
            out["slot"].append(v[self.slot_l])
            out["au"].append(v[self.au_l])
            out["av"].append(v[self.av_l])
            out["joints"].append([BONE_INDEX[b] for b, _ in ws] + [0] * (4 - len(ws)))
            out["weights"].append([w for _, w in ws] + [0.0] * (4 - len(ws)))
        idx = []
        for f in bm.faces:
            # Godot zeichnet im Uhrzeigersinn: Reihenfolge umdrehen
            for v in reversed(list(f.verts)):
                idx.append(used[v.index])
        bm.free()
        ints = ("slot", "joints")
        d = {k: np.array(v, dtype=np.int32 if k in ints else np.float32) for k, v in out.items()}
        d["idx"] = np.array(idx, dtype=np.int32)
        return d


# ---------------------------------------------------------------------------------------------------------------
# Schuhe (Körper, Kleidung und Taschen: people_body.py)
# ---------------------------------------------------------------------------------------------------------------


def vgrad(lo, hi):
    return lambda p: 0.84 + 0.16 * smooth(lo, hi, p.y)


def build_shoes(kind):
    P = Part("shoes_%s" % kind)
    boot = kind == "boots"
    high = kind == "hightop"
    dress = kind == "dress"
    for side in "LR":
        sg = 1 if side == "L" else -1
        # Stationen von der Ferse zur Spitze: (z, halbe Breite an der Sohle, Höhe des Oberleders)
        prof = [(-0.101, 0.020, 0.062), (-0.086, 0.034, 0.088), (-0.020, 0.039, 0.096), (0.040, 0.043, 0.082), (0.100, 0.049, 0.057), (0.158, 0.043, 0.046), (0.188, 0.022, 0.036)]
        if dress:
            # schmaler, spitzer, flacher
            prof = [(-0.099, 0.018, 0.058), (-0.084, 0.031, 0.080), (-0.020, 0.035, 0.086), (0.045, 0.039, 0.070), (0.110, 0.043, 0.048), (0.175, 0.031, 0.037), (0.210, 0.013, 0.029)]
        if boot:
            prof = [(z, w + 0.002, h + 0.006) for z, w, h in prof]
        # Querschnitt: steil von der Sohle hoch, oben rund über den Spann
        sect = [(-1.0, 0.0), (-1.02, 0.45), (-0.66, 0.86), (0.0, 1.0), (0.66, 0.86), (1.02, 0.45), (1.0, 0.0)]
        if LOD[0]:
            prof = [prof[0], prof[2], prof[4], prof[6]]
            sect = [sect[0], sect[2], sect[4], sect[6]]
        wf = lambda p: w_foot(p)
        rows = []
        for i, (z, w, h) in enumerate(prof):
            row = []
            for u, t in sect:
                y = 0.016 + (h - 0.016) * t
                q = Vector((sg * 0.089 + u * w, y, z + (0.008 * (1 - t) if i == len(prof) - 1 else (-0.004 * (1 - t) if i == 0 else 0.0))))
                row.append(P.vert(q, wf, "shoes", 0.86 + 0.14 * smooth(0.02, 0.07, y)))
            rows.append(row)
        for i in range(len(rows) - 1):
            mid = Vector((sg * 0.089, 0.02, (prof[i][0] + prof[i + 1][0]) / 2))
            for k in range(len(sect) - 1):
                P.quad(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], mid)
        for row, z in ((rows[0], prof[0][0]), (rows[-1], prof[-1][0])):
            c = P.vert(Vector((sg * 0.089, 0.016, z)), wf, "shoes", 0.86)
            for k in range(len(sect) - 1):
                P.tri(row[k], row[k + 1], c, Vector((sg * 0.089, 0.02, 0.04)))
        if not LOD[0]:
            # Sohle: steht rundum etwas über, an der Spitze leicht hochgezogen
            rings_s = [(Vector((sg * 0.089, 0.011 + (0.004 if i == len(prof) - 1 else 0.0), z + (0.007 if i == len(prof) - 1 else (-0.005 if i == 0 else 0.0)))), Vector((w + 0.006, 0, 0)), Vector((0, 0.0125, 0)))
                       for i, (z, w, h) in enumerate(prof)]
            P.loft(rings_s, wf, "sole", sides=4 if dress else 6, cap0=True, cap1=True, shade=0.9)
            if kind == "sneakers":
                # Schnürung auf dem Spann
                for z, h in ((0.030, 0.0865), (0.050, 0.0795), (0.070, 0.0725)):
                    P.box((sg * 0.089, h, z), (0.040, 0.004, 0.007), wf, "sole", shade=0.95, rot=Matrix.Rotation(0.38, 3, 'X'))
        if high:
            shaft = [(Vector((sg * 0.089, 0.07, -0.03)), Vector((0.046, 0, 0)), Vector((0, 0, 0.058))),
                     (Vector((sg * 0.089, 0.13, -0.034)), Vector((0.038, 0, 0)), Vector((0, 0, 0.044))),
                     (Vector((sg * 0.089, 0.155, -0.035)), Vector((0.038, 0, 0)), Vector((0, 0, 0.042)))]
            P.loft(shaft, lambda p: chain_w(-p.y, ["DEF-foot." + side, "DEF-shin." + side], [-0.15], 0.05), "shoes", sides=8, cap1=True, shade_fn=vgrad(0.05, 0.2))
            # Schnürung als heller Streifen vorn
            P.box((sg * 0.089, 0.082, 0.048), (0.026, 0.006, 0.075), wf, "sole", shade=0.95, rot=Matrix.Rotation(0.38, 3, 'X'))
        if not boot and not high and not LOD[0]:
            sock = [(Vector((sg * 0.089, 0.06, -0.034)), Vector((0.037, 0, 0)), Vector((0, 0, 0.042))),
                    (Vector((sg * 0.089, 0.135, -0.034)), Vector((0.037, 0, 0)), Vector((0, 0, 0.038)))]
            P.loft(sock, lambda p: chain_w(-p.y, ["DEF-foot." + side, "DEF-shin." + side], [-0.11], 0.04), "sole", sides=8, shade=0.85)
        if boot:
            shaft = [(Vector((sg * 0.089, 0.06, -0.030)), Vector((0.041, 0, 0)), Vector((0, 0, 0.050))),
                     (Vector((sg * 0.089, 0.12, -0.035)), Vector((0.037, 0, 0)), Vector((0, 0, 0.043))),
                     (Vector((sg * 0.089, 0.185, -0.034)), Vector((0.036, 0, 0)), Vector((0, 0, 0.040))),
                     (Vector((sg * 0.089, 0.192, -0.034)), Vector((0.037, 0, 0)), Vector((0, 0, 0.041)))]
            P.loft(shaft, lambda p: chain_w(-p.y, ["DEF-foot." + side, "DEF-shin." + side], [-0.15], 0.05), "shoes", sides=8, cap1=True, shade_fn=vgrad(0.05, 0.25))
    return P


# ---------------------------------------------------------------------------------------------------------------
# Kopf
# ---------------------------------------------------------------------------------------------------------------

HS = 1.10                       # Kopf etwas größer als natürlich (Figuren-Stil)
HRY = 0.128 * HS
HC = Vector((0, 1.575 + HRY, 0.012))  # Kopfmitte
# (v, rx, rz): v = Höhe in HRY von -1 bis 1
HPROF = [(-1.0, 0.040, 0.050), (-0.80, 0.066, 0.082), (-0.50, 0.086, 0.102), (-0.15, 0.097, 0.112), (0.25, 0.099, 0.113),
         (0.60, 0.090, 0.104), (0.85, 0.068, 0.082), (0.97, 0.036, 0.046)]


def head_r(v):
    vs = [p[0] for p in HPROF]
    return float(np.interp(v, vs, [p[1] for p in HPROF])) * HS, float(np.interp(v, vs, [p[2] for p in HPROF])) * HS


def head_y(v):
    return HC.y + v * HRY


def face_z(v):
    return HC.z + head_r(v)[1]


# Gesichtsformen (Auftrag 55): je Geschlecht drei. jaw = Breite des Unterkiefers, point = Spitze des Kinns, cheek = Wangen,
# nose = (Breite, Länge, Vorsprung), eye_x = Augenabstand, eye_s = Augengröße, brow = (Höhe, Dicke), ear = Ohrengröße,
# lip = (Breite, Höhe), chin = zusätzliches Kinn nach vorn (m)
FACES = {
    "m":  dict(jaw=1.0, point=1.0, cheek=1.0, nose=(0.011, 0.028, 0.024), eye_x=0.037, eye_s=1.0, brow=(0.036, 0.008), ear=1.0, lip=(0.050, 0.009), chin=0.0),
    "m2": dict(jaw=1.09, point=1.06, cheek=1.03, nose=(0.017, 0.022, 0.020), eye_x=0.040, eye_s=0.92, brow=(0.033, 0.012), ear=1.1, lip=(0.056, 0.010), chin=0.012),
    "m3": dict(jaw=0.94, point=0.80, cheek=0.97, nose=(0.009, 0.034, 0.031), eye_x=0.033, eye_s=1.06, brow=(0.039, 0.007), ear=1.3, lip=(0.045, 0.008), chin=0.0),
    "f":  dict(jaw=1.0, point=1.0, cheek=1.0, nose=(0.009, 0.028, 0.024), eye_x=0.037, eye_s=1.0, brow=(0.036, 0.006), ear=0.9, lip=(0.046, 0.013), chin=0.0),
    "f2": dict(jaw=1.05, point=1.04, cheek=1.04, nose=(0.008, 0.017, 0.018), eye_x=0.041, eye_s=1.16, brow=(0.034, 0.006), ear=0.85, lip=(0.050, 0.017), chin=0.0),
    "f3": dict(jaw=0.97, point=0.78, cheek=0.96, nose=(0.010, 0.033, 0.029), eye_x=0.035, eye_s=0.9, brow=(0.040, 0.005), ear=0.95, lip=(0.044, 0.012), chin=0.0),
}


# Kopfhaut: (v, Halbbreite, Tiefe vorn, Tiefe hinten) in Einheiten vor HS. Hinten läuft der Schädel in den Nacken zurück, vorn steht
# das Kinn vor (die Haare nehmen weiter HPROF als Hülle).
SKULL = [(-1.0, 0.030, 0.066, 0.000), (-0.88, 0.050, 0.094, 0.022), (-0.70, 0.070, 0.102, 0.050), (-0.50, 0.082, 0.104, 0.076), (-0.28, 0.092, 0.106, 0.096),
         (-0.05, 0.096, 0.107, 0.108), (0.14, 0.097, 0.106, 0.112), (0.34, 0.096, 0.108, 0.112), (0.60, 0.088, 0.100, 0.103), (0.82, 0.068, 0.078, 0.082), (0.96, 0.036, 0.042, 0.046)]


def head_point(F, f, v, th):
    """Punkt der Gesichts- und Schädelhaut (th = 0 vorn, + links)."""
    vs = [q[0] for q in SKULL]
    rx, zf, zb = [float(np.interp(v, vs, [q[i] for q in SKULL])) * HS for i in (1, 2, 3)]
    s, c = math.sin(th), math.cos(th)
    k = 1.0
    if v < -0.2:
        kk = smooth(-0.2, -0.55, v) if False else 1.0 - smooth(-0.55, -0.2, v)
        k *= 1.0 + ((0.92 if f else 1.03) * F["jaw"] - 1.0) * kk
    if v < -0.6:
        k *= 1.0 + (F["point"] - 1.0) * (1.0 - smooth(-0.9, -0.6, v))
    if -0.55 < v < 0.15:
        k *= 1.0 + (F["cheek"] - 1.0) * bell(-0.2, 0.25, v)
    e = 0.90
    x = rx * k * math.copysign(abs(s) ** e, s)
    z = (zf if c >= 0 else zb) * math.copysign(abs(c) ** (0.80 if c > 0 else 1.0), c)
    if c > 0:
        ax = abs(x)
        z -= 0.008 * bell(0.10, 0.13, v) * bell(0.040, 0.026, ax)                 # Augenhöhlen
        z += (0.002 if f else 0.005) * bell(0.33, 0.10, v) * (1 - smooth(0.05, 0.08, ax))   # Brauenwulst
        z += 0.004 * bell(-0.18, 0.16, v) * bell(0.062, 0.022, ax)                # Wangenknochen
        z += 0.004 * bell(-0.52, 0.16, v) * bell(0.0, 0.030, ax)                  # Mundpartie
        z += (0.004 + F["chin"] * 0.6) * bell(-0.90, 0.12, v) * bell(0.0, 0.035, ax)   # Kinn
    return Vector((x, head_y(v), HC.z + z))


def skin_z(F, f, v, x):
    """Tiefe der Gesichtshaut an der Stelle (v, x)."""
    best = None
    for i in range(0, 80):
        q = head_point(F, f, v, math.radians(i))
        if best is None or abs(q.x - abs(x)) < best[0]:
            best = (abs(q.x - abs(x)), q.z)
    return best[1]


def build_head(face):
    P = Part("head_" + face)
    F = FACES[face]
    f = face[0] == "f"
    n = 16 if not LOD[0] else 8
    vs = [q[0] for q in SKULL] if not LOD[0] else [-1.0, -0.70, -0.28, 0.14, 0.60, 0.96]
    rows = []
    for v in vs:
        row = []
        for k in range(n):
            p = head_point(F, f, v, 2 * math.pi * k / n)
            sh = 0.90 + 0.10 * smooth(-0.8, -0.2, v)
            if abs(p.x) < 0.07 and p.z > HC.z:
                sh -= 0.10 * bell(0.10, 0.12, v) * bell(0.040, 0.03, abs(p.x))
            row.append(P.vert(p, w_head, "skin", sh))
        rows.append(row)
    for i in range(len(rows) - 1):
        for k in range(n):
            P.quad(rows[i][k], rows[i][(k + 1) % n], rows[i + 1][(k + 1) % n], rows[i + 1][k], HC, "skull")
    for row, y in ((rows[0], head_y(-1.0) - 0.002), (rows[-1], head_y(1.0))):
        m = P.vert(Vector((0, y, HC.z + (0.03 if y < HC.y else 0.0))), w_head, "skin", 0.85 if y < HC.y else 1.0)
        for k in range(n):
            P.tri(row[k], row[(k + 1) % n], m, HC)
    if LOD[0]:
        ye = head_y(0.12)
        for sg in (1, -1):
            P.box((sg * F["eye_x"], ye, skin_z(F, f, 0.12, F["eye_x"]) + 0.002), (0.030, 0.012, 0.05), w_head, "brow", shade=0.8)
        return P
    # Ohren: flache Muscheln, hinten leicht abstehend
    for sg in (1, -1):
        es = F["ear"]
        x0 = head_point(F, f, -0.02, math.radians(92)).x
        ring = [(Vector((sg * (x0 - 0.004), head_y(-0.04), HC.z - 0.006)), Vector((0, 0.030 * es, 0)), Vector((0, 0, 0.016 * es))),
                (Vector((sg * (x0 + 0.010), head_y(0.0), HC.z - 0.014)), Vector((0, 0.037 * es, 0)), Vector((sg * -0.004, 0, 0.022 * es))),
                (Vector((sg * (x0 + 0.013), head_y(0.0), HC.z - 0.013)), Vector((0, 0.024 * es, 0)), Vector((sg * -0.003, 0, 0.013 * es)))]
        P.loft(ring, w_head, "skin", sides=7, cap1=True, shade=0.88)
    # Nase: Rücken, Spitze, Flügel
    nw, nl, npj = F["nose"]
    drop = (nl - 0.028) * 1.6
    z1, z2, z3 = skin_z(F, f, 0.16, 0.0), skin_z(F, f, -0.22, 0.0), skin_z(F, f, -0.34, 0.0)
    tip_y = head_y(-0.22) - drop
    pt = {}
    for sg in (1, -1):
        pt["b", sg] = P.vert((sg * nw * 0.55, head_y(0.18), z1 - 0.003), w_head, "skin", 1.0)
        pt["s", sg] = P.vert((sg * nw * 1.25, head_y(-0.02), z1 - 0.006), w_head, "skin", 0.95)
        pt["t", sg] = P.vert((sg * nw * 0.55, tip_y + 0.004, z2 + npj * 0.95), w_head, "skin", 1.02 if f else 1.0)
        pt["u", sg] = P.vert((sg * nw * 0.50, tip_y - 0.009, z2 + npj * 0.80), w_head, "skin", 0.82)
        pt["w", sg] = P.vert((sg * nw * 1.65, tip_y - 0.007, z2 + npj * 0.12), w_head, "skin", 0.92)
    base = P.vert((0, tip_y - 0.014, z3 - 0.002), w_head, "skin", 0.75)
    r = Vector((0, head_y(-0.1), z2 - 0.02))
    P.quad(pt["b", 1], pt["b", -1], pt["t", -1], pt["t", 1], r)
    P.quad(pt["t", 1], pt["t", -1], pt["u", -1], pt["u", 1], r)
    P.tri(pt["u", 1], pt["u", -1], base, r)
    for sg in (1, -1):
        P.tri(pt["b", sg], pt["s", sg], pt["t", sg], r)
        P.tri(pt["s", sg], pt["w", sg], pt["t", sg], r)
        P.tri(pt["t", sg], pt["w", sg], pt["u", sg], r)
        P.tri(pt["u", sg], pt["w", sg], base, r)
    # Augen, Brauen und Mund liegen auf der Haut auf (gedreht wie die Wange)
    ye = head_y(0.12)
    ex, es = F["eye_x"], F["eye_s"]
    ze = skin_z(F, f, 0.12, ex)
    for sg in (1, -1):
        # Auge und Braue liegen so schräg wie die Wange darunter, sonst steht der äußere Rand von der Seite gesehen ab
        slope = math.atan2(skin_z(F, f, 0.12, ex - 0.015) - skin_z(F, f, 0.12, ex + 0.015), 0.030)
        rot = Matrix.Rotation(sg * slope * 0.9, 3, 'Y')
        P.box((sg * ex, ye, ze + 0.0035), (0.034 * es, (0.020 if not f else 0.022) * es, 0.006), w_head, "eyewhite", shade=1.0, aux=True, rot=rot)
        P.box((sg * ex + sg * 0.0005, ye, ze + 0.006), (0.0155 * es, 0.0165 * es, 0.006), w_head, "iris", shade=1.0, aux=True, rot=rot)
        bh, bt = F["brow"]
        P.box((sg * ex * 1.03, ye + bh * 0.86, skin_z(F, f, 0.36, ex) + 0.001), (0.042, bt, 0.007), w_head, "brow", shade=1.0, rot=rot @ Matrix.Rotation(sg * -0.10, 3, 'Z'))
        P.box((sg * ex, ye + 0.0115 * es, ze + 0.005), (0.036 * es, 0.0035 if f else 0.0025, 0.007), w_head, "brow", shade=1.0 if f else 0.9, rot=rot)
    lw, lh = F["lip"]
    P.box((0, head_y(-0.53), skin_z(F, f, -0.53, 0.0) - 0.0005), (lw, lh, 0.008), w_head, "lip", shade=1.0, aux=True)
    return P


def curtain(P, rows, a0, wf, slot="hair", n=13, thick=0.012, jag=0.0, shade=0.95):
    """Offener Haarvorhang um Seiten und Hinterkopf: rows = (y, rx, rz, Mitte z); vorn bleibt der Winkel ±a0 frei."""
    if LOD[0]:
        n = 7
        jag = 0.0
    if UNDER_HAT[0]:
        rows = [(min(y, head_y(-0.02)), min(rx, 0.120) if y > 1.6 else rx, min(rz, 0.124) if y > 1.6 else rz, cz) for y, rx, rz, cz in rows]
    out, inn = [], []
    for i, (y, rx, rz, cz) in enumerate(rows):
        ro, ri = [], []
        for k in range(n):
            a = math.radians(a0 + (360 - 2 * a0) * k / (n - 1))
            yy = y - (jag * (k % 2) if i == len(rows) - 1 else 0.0)
            sh = shade * (0.90 + 0.10 * (k % 2)) * (0.88 if i == len(rows) - 1 else 1.0)
            ro.append(P.vert(Vector((rx * math.sin(a), yy, cz + rz * math.cos(a))), wf, slot, sh))
            ri.append(P.vert(Vector(((rx - thick) * math.sin(a), yy, cz + (rz - thick) * math.cos(a))), wf, slot, sh * 0.7))
        out.append(ro)
        inn.append(ri)
    for i in range(len(rows) - 1):
        c = Vector((0, (rows[i][0] + rows[i + 1][0]) / 2, rows[i][3]))
        for k in range(n - 1):
            P.quad(out[i][k], out[i][k + 1], out[i + 1][k + 1], out[i + 1][k], c, "cur%d" % id(out))
            P.quad(inn[i][k + 1], inn[i][k], inn[i + 1][k], inn[i + 1][k + 1], c * 1.0 + Vector((0, 0, 0)), "curi%d" % id(out))
        for k in (0, n - 1):
            m = (out[i][k].co + inn[i][k].co + out[i + 1][k].co + inn[i + 1][k].co) / 4
            P.quad(out[i][k], inn[i][k], inn[i + 1][k], out[i + 1][k], m - Vector((0, 0, 1)))
    for k in range(n - 1):
        P.quad(out[-1][k], out[-1][k + 1], inn[-1][k + 1], inn[-1][k], Vector((0, rows[-1][0] + 0.3, rows[-1][3])))
    # innen: Umlaufsinn umgekehrt zur Außenseite
    P.inward.add("curi%d" % id(out))


W_HAIR = lambda p: chain_w(p.y, ["DEF-spine.003", "DEF-neck", "DEF-head"], [1.44, 1.56], 0.05)


# Frisuren unter Mütze und Hut: der Schopf liegt an, nur was darunter hervorschaut, bleibt (`hair_<frisur>_h`)
UNDER_HAT = [False]
HAT_HAIR = ("crop", "short", "medium", "bob", "long", "ponytail", "buzz", "sidepart")


def dome(P, wf, slot, off, edge_fn, rings_n=5, sides=14, top=0.99, rx_s=1.0, rz_s=1.0, y_s=1.0, shade=1.0, cz=0.0, cy=0.0, jag=0.0):
    """Kuppel über dem Schädel; edge_fn(winkel) = Polarwinkel (Grad) des unteren Rands (0 = Scheitel, 90 = Äquator).
    `off` darf eine Funktion (Winkel ab vorn in Grad mit Vorzeichen, Anteil 0 Scheitel .. 1 Rand) sein: Volumen, Tolle, Scheitel.
    `jag` lässt den Rand in Strähnen auslaufen (Grad)."""
    if LOD[0]:
        rings_n = max(2, rings_n // 2)
        sides = max(7, int(round(sides * LOD_SIDES)))
        jag = 0.0
    if UNDER_HAT[0]:
        off, jag = 0.006, 0.0
    of = off if callable(off) else (lambda a, u: off)
    rv = []
    o0 = of(0.0, 0.0)
    apex = P.vert(Vector((0, head_y(1.0) + o0 * 1.2 * y_s + cy, HC.z + cz)), wf, slot, shade)
    for i in range(1, rings_n + 1):
        row = []
        u = i / rings_n
        for k in range(sides):
            th = (k + 0.5) * 2 * math.pi / sides
            deg = (math.degrees(th) + 180.0) % 360.0 - 180.0
            o = of(deg, u)
            phi_max = math.radians(edge_fn(th) + (jag * (1 if k % 2 else -1) if i == rings_n else 0.0))
            v = math.cos(phi_max * u)
            v = min(v, 0.985)
            rx, rz = head_r(v)
            x = (rx + o) * rx_s * math.sin(th)
            z = (rz + o) * rz_s * math.cos(th)
            y = head_y(v) + o * max(v, 0.0) * y_s + cy
            sh = shade * (0.88 + 0.12 * (k % 2)) if jag else shade
            row.append(P.vert(Vector((x, y, HC.z + z + cz)), wf, slot, sh * (0.86 if i == rings_n else 1.0)))
        rv.append(row)
    for k in range(sides):
        P.tri(apex, rv[0][(k + 1) % sides], rv[0][k], HC)
    for i in range(len(rv) - 1):
        for k in range(sides):
            P.quad(rv[i][k], rv[i + 1][k], rv[i + 1][(k + 1) % sides], rv[i][(k + 1) % sides], HC)
    return rv


def bell(c, w, x):
    return math.exp(-((x - c) / w) ** 2)


def vol(base, top=0.0, front=0.0, side=0.0, part=0.0, back=0.0):
    """Haarfülle: überall `base`, oben `top`, Tolle über der Stirn `front`, an den Seiten `side`, `part` eine Scheitelseite höher."""
    def f(a, u):
        h = max(1.0 - u, 0.0)
        o = base * (1.0 - 0.45 * max(u - 0.8, 0.0) / 0.2) + top * h ** 0.7
        o += front * bell(0, 42, a) * bell(0.62, 0.34, u)
        o += side * bell(90, 34, abs(a)) * (1 - abs(2 * u - 1.2))
        o += back * bell(180, 50, abs(a)) * bell(0.6, 0.35, u)
        if part:
            o += part * h * (1.0 if a > 15 else (-0.5 if a > -20 else 0.0))
        return max(o, 0.007)
    return f


def edge_const(deg):
    return lambda th: deg


def edge_hairline(back=105, side=88, front=62):
    """Haaransatz: vorn hoch (Stirn frei), an der Schläfe Koteletten vor dem Ohr, über dem Ohr ein Bogen, tief in den Nacken.
    Ohne diese Kante sah jede Frisur aus wie eine Badekappe."""
    pts = [(0, front - 6), (24, front - 5), (44, front + 1), (60, front + 14), (74, side + 16), (86, side + 14), (97, side - 2), (112, side + 6), (126, back + 4), (150, back + 14), (180, back + 16)]
    xs = [q[0] for q in pts]
    ys = [q[1] for q in pts]

    def f(th):
        a = abs((math.degrees(th) + 180.0) % 360.0 - 180.0)
        return float(np.interp(a, xs, ys))
    return f


def build_hair(style):
    P = Part("hair_" + style)
    wf = w_head
    if style == "crop":
        dome(P, wf, "hair", vol(0.006, 0.010, 0.006), edge_hairline(98, 78, 55), 5, sides=16, jag=2.5)
    elif style == "short":
        dome(P, wf, "hair", vol(0.010, 0.016, 0.014, 0.004, 0.0, 0.008), edge_hairline(102, 84, 60), 6, sides=18, jag=5.0)
    elif style == "quiff":
        dome(P, wf, "hair", vol(0.007, 0.030, 0.042, 0.0), edge_hairline(100, 80, 52), 6, sides=18, jag=3.0)
    elif style == "curly":
        dome(P, wf, "hair", lambda a, u: 0.022 + 0.018 * (1 - u) + 0.009 * math.sin(math.radians(a * 7) + u * 9.0), edge_hairline(100, 82, 58), 6, sides=20, jag=5.0)
    elif style == "medium":
        dome(P, wf, "hair", vol(0.013, 0.012, 0.010, 0.004, 0.012), edge_hairline(112, 96, 60), 6, sides=18, jag=2.0)
        curtain(P, [(head_y(0.10), 0.122, 0.124, 0.0), (head_y(-0.45), 0.124, 0.126, -0.004), (head_y(-0.95), 0.112, 0.112, -0.016)], 84, wf, jag=0.016)
    elif style == "bob":
        dome(P, wf, "hair", vol(0.015, 0.012, 0.004, 0.004, 0.010), edge_hairline(112, 98, 58), 6, sides=18)
        curtain(P, [(head_y(0.25), 0.124, 0.126, 0.002), (head_y(-0.35), 0.132, 0.130, 0.000), (head_y(-0.90), 0.128, 0.122, -0.004)], 62, wf, jag=0.006)
    elif style == "long":
        dome(P, wf, "hair", vol(0.013, 0.010, 0.0, 0.004, 0.008), edge_hairline(112, 98, 56), 6, sides=18)
        curtain(P, [(head_y(0.25), 0.122, 0.124, 0.002), (head_y(-0.45), 0.128, 0.128, -0.006), (1.53, 0.128, 0.118, -0.022), (1.42, 0.125, 0.105, -0.050), (1.32, 0.105, 0.085, -0.075)], 72, W_HAIR, jag=0.022)
    elif style == "ponytail":
        dome(P, wf, "hair", vol(0.009, 0.006, 0.004), edge_hairline(106, 82, 54), 6, sides=18, jag=1.5)
        rings = [(Vector((0, 1.77, -0.108)), Vector((0.022, 0, 0)), Vector((0, 0.022, 0.0))),
                 (Vector((0, 1.775, -0.150)), Vector((0.030, 0, 0)), Vector((0, 0.026, -0.012))),
                 (Vector((0, 1.70, -0.190)), Vector((0.036, 0, 0)), Vector((0, 0.010, 0.030))),
                 (Vector((0, 1.58, -0.195)), Vector((0.034, 0, 0)), Vector((0, 0, 0.028))),
                 (Vector((0, 1.47, -0.180)), Vector((0.012, 0, 0)), Vector((0, 0, 0.010)))]
        P.loft(rings, w_head, "hair", sides=6, cap1=True, shade=0.95)
    elif style == "bun":
        dome(P, wf, "hair", vol(0.009, 0.006, 0.004), edge_hairline(106, 82, 54), 6, sides=18, jag=1.5)
        P.loft([(Vector((0, 1.84, -0.07)), Vector((0.05, 0, 0)), Vector((0, 0, 0.05))),
                (Vector((0, 1.88, -0.07)), Vector((0.058, 0, 0)), Vector((0, 0, 0.058))),
                (Vector((0, 1.93, -0.07)), Vector((0.04, 0, 0)), Vector((0, 0, 0.04)))], wf, "hair", sides=8, cap0=True, cap1=True, shade=1.0)
    elif style == "afro":
        dome(P, wf, "hair", lambda a, u: 0.050 * (1.0 - smooth(0.62, 1.0, u) * 0.86) + 0.004 * math.sin(math.radians(a * 5) + u * 8.0) + 0.010 * bell(0.6, 0.25, u),
             edge_hairline(102, 88, 58), 7, sides=20)
    elif style == "buzz":
        dome(P, wf, "hair", 0.007, edge_hairline(98, 78, 56), 4, sides=16)
    elif style == "slick":
        dome(P, wf, "hair", vol(0.009, 0.010, 0.006, 0.0, 0.0, 0.016), edge_hairline(108, 84, 50), 6, sides=18, jag=2.0)
    elif style == "sidepart":
        dome(P, wf, "hair", vol(0.009, 0.014, 0.012, 0.003, 0.022), edge_hairline(104, 84, 56), 6, sides=18, jag=3.5)
    elif style == "undercut":
        dome(P, wf, "stubble", 0.009, edge_hairline(100, 80, 56), 4, sides=16)
        dome(P, wf, "hair", vol(0.014, 0.018, 0.030, 0.0, 0.010), lambda th: 58 + 6 * math.cos(th), 5, sides=16, jag=4.0)
    elif style == "braids":
        dome(P, wf, "hair", vol(0.010, 0.008, 0.0, 0.002, 0.008), edge_hairline(110, 88, 56), 6, sides=18, jag=2.0)
        for sg in (1, -1):
            br = [(Vector((sg * (0.085 + 0.012 * (i / 8) - 0.0), 1.67 - i * 0.045, -0.085 - 0.075 * smooth(0, 4, i))), Vector((0.021 if i % 2 else 0.015, 0, 0)), Vector((0, 0, 0.020 if i % 2 else 0.014))) for i in range(9)]
            P.loft(br, W_HAIR, "hair", sides=6, cap0=True, cap1=True, shade=0.95)
    elif style == "wavy":
        dome(P, wf, "hair", vol(0.018, 0.012, 0.0, 0.006, 0.012), edge_hairline(114, 100, 58), 6, sides=18)
        curtain(P, [(head_y(0.25), 0.128, 0.130, 0.002), (head_y(-0.20), 0.140, 0.136, -0.002), (head_y(-0.75), 0.130, 0.128, -0.010), (1.52, 0.142, 0.124, -0.024), (1.43, 0.130, 0.108, -0.046), (1.37, 0.130, 0.100, -0.060)],
                66, W_HAIR, jag=0.020)
    elif style == "pigtails":
        dome(P, wf, "hair", vol(0.009, 0.006, 0.004), edge_hairline(106, 82, 54), 6, sides=18, jag=1.5)
        for sg in (1, -1):
            tail = [(Vector((sg * 0.12, 1.74, -0.03)), Vector((0.025, 0, 0)), Vector((0, 0, 0.025))),
                    (Vector((sg * 0.15, 1.62, -0.04)), Vector((0.028, 0, 0)), Vector((0, 0, 0.028))),
                    (Vector((sg * 0.16, 1.50, -0.05)), Vector((0.02, 0, 0)), Vector((0, 0, 0.02))),
                    (Vector((sg * 0.16, 1.43, -0.05)), Vector((0.01, 0, 0)), Vector((0, 0, 0.01)))]
            P.loft(tail, w_head, "hair", sides=6, cap1=True, shade=0.95)
    elif style == "balding":
        # nur ein Kranz: Schläfen, ein Bogen um das Ohr, tief in den Nacken; oben läuft er flach auf der Haut aus
        angs = [64, 76, 88, 102, 118, 138, 160, 180] if not LOD[0] else [66, 100, 140, 180]
        angs = angs + [360 - a for a in reversed(angs[:-1])]
        xs = [64, 76, 88, 102, 118, 140, 180]
        rows = []
        for u, o in ((0.0, 0.002), (0.18, 0.011), (0.7, 0.012), (1.0, 0.004)):
            row = []
            for a in angs:
                b = 180.0 - abs(180.0 - a)
                lo = float(np.interp(b, xs, [-0.22, -0.12, 0.24, 0.20, -0.30, -0.62, -0.70]))
                hi = float(np.interp(b, xs, [0.24, 0.46, 0.50, 0.50, 0.50, 0.46, 0.42]))
                v = hi + (lo - hi) * u
                rx, rz = head_r(v)
                th = math.radians(a)
                k = 0.4 if b < 70 else 1.0
                row.append(P.vert(Vector(((rx + o * k) * math.sin(th), head_y(v), HC.z + (rz + o * k) * math.cos(th))), wf, "hair", 0.86 if u in (0.0, 1.0) else 0.96))
            rows.append(row)
        for i in range(len(rows) - 1):
            for k in range(len(angs) - 1):
                P.quad(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], HC)
    elif style == "manbun":
        dome(P, wf, "hair", vol(0.009, 0.006, 0.004), edge_hairline(102, 82, 54), 6, sides=18, jag=1.5)
        P.loft([(Vector((0, 1.80, -0.10)), Vector((0.05, 0, 0)), Vector((0, 0, 0.05))),
                (Vector((0, 1.85, -0.11)), Vector((0.058, 0, 0)), Vector((0, 0, 0.058))),
                (Vector((0, 1.90, -0.10)), Vector((0.04, 0, 0)), Vector((0, 0, 0.04)))], wf, "hair", sides=8, cap0=True, cap1=True, shade=1.0)
    elif style == "curly_long":
        dome(P, wf, "hair", lambda a, u: 0.028 + 0.016 * (1 - u) + 0.008 * math.sin(math.radians(a * 7) + u * 9.0), edge_hairline(114, 100, 60), 6, sides=20)
        curtain(P, [(head_y(0.35), 0.138, 0.138, 0.000), (head_y(-0.15), 0.158, 0.150, -0.004), (head_y(-0.70), 0.150, 0.146, -0.010), (1.52, 0.160, 0.140, -0.020), (1.42, 0.140, 0.118, -0.045)],
                62, W_HAIR, n=17, jag=0.028, thick=0.02)
    return P


def hat_edge(front, side, back):
    """Rand einer Kopfbedeckung: vorn über den Brauen, seitlich über dem Ohr, hinten tiefer."""
    return lambda th: float(np.interp(abs((math.degrees(th) + 180.0) % 360.0 - 180.0), [0, 40, 90, 140, 180], [front, front + 1, side, back - 2, back]))


def build_hat(kind):
    P = Part("hat_" + kind)
    wf = w_head
    if kind == "cap":
        dome(P, wf, "hat", 0.022, hat_edge(62, 74, 88), 5)
        # Schirm
        rings = [(Vector((0, head_y(0.52), HC.z + 0.098)), Vector((0.080, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.44), HC.z + 0.185)), Vector((0.062, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(rings, wf, "hat2", sides=4, cap0=True, cap1=True, shade=1.0)
        P.box((0, head_y(0.95), HC.z + 0.0), (0.012, 0.012, 0.012), wf, "hat2", shade=0.9)
    elif kind == "capback":
        dome(P, wf, "hat", 0.022, hat_edge(62, 74, 88), 5)
        rings = [(Vector((0, head_y(0.38), HC.z - 0.10)), Vector((0.075, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.32), HC.z - 0.18)), Vector((0.06, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(rings, wf, "hat2", sides=4, cap0=True, cap1=True, shade=1.0)
    elif kind == "beanie":
        dome(P, wf, "hat", 0.026, hat_edge(66, 82, 98), 5, top=1.02, y_s=1.0)
        rings = [(Vector((0, head_y(0.40), HC.z)), Vector((0.114, 0, 0)), Vector((0, 0.030, 0.128))),
                 (Vector((0, head_y(0.18), HC.z)), Vector((0.116, 0, 0)), Vector((0, 0.030, 0.130)))]
        P.loft(rings, wf, "hat2", sides=14, shade=0.92)
    elif kind == "flatcap":
        dome(P, wf, "hat", 0.028, hat_edge(64, 74, 88), 5, rx_s=1.05, rz_s=1.1)
        rings = [(Vector((0, head_y(0.50), HC.z + 0.105)), Vector((0.074, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.43), HC.z + 0.165)), Vector((0.055, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(rings, wf, "hat", sides=4, cap0=True, cap1=True, shade=0.95)
    elif kind == "scarf":
        # Kopftuch: Kuppel, die bis über die Stirn und tief in den Nacken reicht, Knoten im Nacken
        dome(P, wf, "hat", 0.020, lambda th: 72 + 40 * max(-math.cos(th), 0.0) + 12 * abs(math.sin(th)), 5)
        P.loft([(Vector((0, 1.62, -0.12)), Vector((0.04, 0, 0)), Vector((0, 0, 0.03))),
                (Vector((0, 1.57, -0.15)), Vector((0.05, 0, 0)), Vector((0, 0, 0.03))),
                (Vector((0, 1.52, -0.14)), Vector((0.02, 0, 0)), Vector((0, 0, 0.02)))], wf, "hat2", sides=6, cap0=True, cap1=True)
        # Band über der Stirn
        rings = [(Vector((0, head_y(0.55), HC.z)), Vector((0.106, 0, 0)), Vector((0, 0, 0.12))),
                 (Vector((0, head_y(0.46), HC.z)), Vector((0.106, 0, 0)), Vector((0, 0, 0.12)))]
        P.loft(rings, wf, "hat2", sides=14, shade=0.95)
    elif kind == "police_cap":
        rings = [(Vector((0, head_y(0.45), HC.z)), Vector((0.116, 0, 0)), Vector((0, 0, 0.130))),
                 (Vector((0, head_y(1.00), HC.z)), Vector((0.112, 0, 0)), Vector((0, 0, 0.118))),
                 (Vector((0, head_y(1.12), HC.z + 0.004)), Vector((0.126, 0, 0)), Vector((0, 0, 0.138)))]
        P.loft(rings, wf, "hat", sides=14, cap1=True, shade=1.0)
        band = [(Vector((0, head_y(0.34), HC.z)), Vector((0.119, 0, 0)), Vector((0, 0, 0.133))),
                (Vector((0, head_y(0.58), HC.z)), Vector((0.119, 0, 0)), Vector((0, 0, 0.133)))]
        P.loft(band, wf, "hat2", sides=14, shade=0.95)
        vis = [(Vector((0, head_y(0.52), HC.z + 0.115)), Vector((0.085, 0, 0)), Vector((0, 0.004, 0))),
               (Vector((0, head_y(0.46), HC.z + 0.185)), Vector((0.07, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(vis, wf, "hat2", sides=4, cap0=True, cap1=True, shade=0.95)
        P.box((0, head_y(0.70), HC.z + 0.125), (0.034, 0.034, 0.008), wf, "badge", shade=1.0)
    elif kind == "driver_cap":
        # Dienstmütze ohne Abzeichen, flacher Deckel
        rings = [(Vector((0, head_y(0.45), HC.z)), Vector((0.116, 0, 0)), Vector((0, 0, 0.130))),
                 (Vector((0, head_y(0.98), HC.z)), Vector((0.108, 0, 0)), Vector((0, 0, 0.118))),
                 (Vector((0, head_y(1.07), HC.z + 0.006)), Vector((0.122, 0, 0)), Vector((0, 0, 0.134)))]
        P.loft(rings, wf, "hat", sides=14, cap1=True, shade=1.0)
        band = [(Vector((0, head_y(0.34), HC.z)), Vector((0.119, 0, 0)), Vector((0, 0, 0.133))),
                (Vector((0, head_y(0.56), HC.z)), Vector((0.119, 0, 0)), Vector((0, 0, 0.133)))]
        P.loft(band, wf, "hat2", sides=14, shade=0.95)
        vis = [(Vector((0, head_y(0.50), HC.z + 0.115)), Vector((0.08, 0, 0)), Vector((0, 0.004, 0))),
               (Vector((0, head_y(0.45), HC.z + 0.18)), Vector((0.066, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(vis, wf, "hat2", sides=4, cap0=True, cap1=True, shade=0.95)
    elif kind == "hood_up":
        # Kapuze auf: Kuppel bis tief in den Nacken, vorn ein Rand um das Gesicht
        dome(P, wf, "hat", 0.040, lambda th: 74 + 40 * max(-math.cos(th), 0.0) + 14 * abs(math.sin(th)), 5, rz_s=1.04)
        rim = [(Vector((0, head_y(0.62), HC.z + 0.01)), Vector((0.118, 0, 0)), Vector((0, 0, 0.13))),
               (Vector((0, head_y(0.50), HC.z + 0.015)), Vector((0.118, 0, 0)), Vector((0, 0, 0.135)))]
        P.loft(rim, wf, "hat2", sides=14, shade=0.92)
        P.loft([(Vector((0, 1.56, -0.11)), Vector((0.10, 0, 0)), Vector((0, 0, 0.05))),
                (Vector((0, 1.47, -0.10)), Vector((0.11, 0, 0)), Vector((0, 0, 0.055)))], w_torso, "hat", sides=10, shade=0.9)
    elif kind == "bucket":
        dome(P, wf, "hat", 0.022, hat_edge(64, 78, 88), 5, rx_s=1.02, rz_s=1.02)
        brim = [(Vector((0, head_y(0.44), HC.z)), Vector((0.12, 0, 0)), Vector((0, 0, 0.13))),
                (Vector((0, head_y(0.30), HC.z + 0.01)), Vector((0.19, 0, 0)), Vector((0, 0, 0.20)))]
        P.loft(brim, wf, "hat2", sides=14, shade=0.95)
    elif kind == "beret":
        dome(P, wf, "hat", 0.026, edge_const(74), 5, rx_s=1.16, rz_s=1.16, y_s=0.55, cz=-0.008)
        P.box((0, head_y(1.0) + 0.012, HC.z - 0.008), (0.014, 0.016, 0.014), wf, "hat2", shade=0.9)
    elif kind == "hardhat":
        dome(P, wf, "hat", 0.032, hat_edge(64, 76, 84), 5)
        P.box((0, head_y(1.0) + 0.028, HC.z), (0.026, 0.014, 0.17), wf, "hat", shade=0.88)
        peak = [(Vector((0, head_y(0.50), HC.z + 0.10)), Vector((0.085, 0, 0)), Vector((0, 0.005, 0))),
                (Vector((0, head_y(0.44), HC.z + 0.17)), Vector((0.065, 0, 0)), Vector((0, 0.005, 0)))]
        P.loft(peak, wf, "hat", sides=4, cap0=True, cap1=True, shade=1.0)
        rim = [(Vector((0, head_y(0.50), HC.z)), Vector((0.118, 0, 0)), Vector((0, 0, 0.13))),
               (Vector((0, head_y(0.44), HC.z)), Vector((0.13, 0, 0)), Vector((0, 0, 0.14)))]
        P.loft(rim, wf, "hat", sides=14, shade=0.9)
    elif kind == "headphones":
        yc = head_y(-0.02)
        ry = head_y(1.0) + 0.032 - yc
        R = 0.113
        arc = []
        for i in range(9):
            th = math.pi * i / 8.0
            c = Vector((R * math.cos(th), yc + ry * math.sin(th), HC.z - 0.004))
            arc.append((c, Vector((math.cos(th) * 0.006, math.sin(th) * 0.006, 0)), Vector((0, 0, 0.013))))
        P.loft(arc, wf, "hat2", sides=6, cap0=True, cap1=True, shade=0.95)
        for sg in (1, -1):
            cup = [(Vector((sg * 0.108, yc, HC.z - 0.004)), Vector((0, 0.05, 0)), Vector((0, 0, 0.044))),
                   (Vector((sg * 0.124, yc, HC.z - 0.004)), Vector((0, 0.054, 0)), Vector((0, 0, 0.048))),
                   (Vector((sg * 0.138, yc, HC.z - 0.004)), Vector((0, 0.04, 0)), Vector((0, 0, 0.036)))]
            P.loft(cup, wf, "hat", sides=10, cap0=True, cap1=True, shade=0.95)
    return P


def beard_patch(P, angs, lo, hi, off, n=3, shade=0.95, slot="hair"):
    """Haar auf der Haut: Feld über die Winkel `angs` (Grad ab vorn) zwischen den Höhen lo(a) und hi(a); am Rand läuft es flach aus."""
    males = [FACES[k] for k in ("m", "m2", "m3")]
    rows = []
    for i in range(n + 1):
        u = i / n
        row = []
        for k, a in enumerate(angs):
            v = lo(a) + (hi(a) - lo(a)) * u
            q = max((head_point(F, False, v, math.radians(a)) for F in males), key=lambda q: (q - HC).length)
            d = Vector((q.x, 0.0, q.z - HC.z)).normalized()
            edge = k in (0, len(angs) - 1) or i == n
            row.append(P.vert(q + d * (0.002 if edge else off), w_head, slot, shade * (1.0 if k % 2 else 0.92)))
        rows.append(row)
    for i in range(n):
        for k in range(len(angs) - 1):
            P.quad(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], HC)
    for k in range(len(angs) - 1):
        m = (rows[0][k].co + rows[0][k + 1].co) / 2
        P.tri(rows[0][k], rows[0][k + 1], P.vert(Vector((m.x * 0.6, m.y - 0.002, HC.z + (m.z - HC.z) * 0.6)), w_head, slot, 0.8), HC)


def moustache(P, wide=0.042, high=0.013, droop=0.18):
    z = skin_z(FACES["m"], False, -0.36, 0.0)
    for sg in (1, -1):
        P.box((sg * wide * 0.45, head_y(-0.375) - droop * 0.004, z + 0.004), (wide, high, 0.012), w_head, "hair", shade=1.0,
              rot=Matrix.Rotation(sg * -droop, 3, 'Z') @ Matrix.Rotation(sg * 0.25, 3, 'Y'))


def build_beard(kind):
    P = Part("beard_" + kind)
    wf = w_head
    if kind in ("stubble", "beard"):
        angs = [-98, -80, -62, -44, -30, -16, 0, 16, 30, 44, 62, 80, 98]
        # vorn endet er unter dem Mund, an der Wange steigt er schräg bis vor das Ohr
        beard_patch(P, angs, lambda a: -0.99 + 0.18 * smooth(60, 98, abs(a)), lambda a: -0.66 + 0.30 * smooth(12, 36, abs(a)) + 0.42 * smooth(36, 90, abs(a)),
                    0.0035 if kind == "stubble" else 0.011, slot="stubble" if kind == "stubble" else "hair")
        if kind == "beard":
            moustache(P)
    elif kind == "mustache":
        moustache(P, 0.046, 0.016, 0.24)
    elif kind == "goatee":
        beard_patch(P, [-26, -15, 0, 15, 26], lambda a: -0.99, lambda a: -0.70 + abs(a) * 0.002, 0.012)
    elif kind == "sideburns":
        for sg in (1, -1):
            beard_patch(P, [sg * 68, sg * 78, sg * 90], lambda a: -0.36, lambda a: 0.32, 0.007, n=2)
    elif kind == "vandyke":
        moustache(P, 0.044, 0.012, 0.22)
        beard_patch(P, [-22, -12, 0, 12, 22], lambda a: -1.0, lambda a: -0.68 + abs(a) * 0.002, 0.017)
    elif kind == "chinstrap":
        beard_patch(P, [-94, -80, -62, -44, -26, -10, 10, 26, 44, 62, 80, 94], lambda a: -0.99 + 0.55 * smooth(30, 90, abs(a)), lambda a: -0.80 + 0.95 * smooth(40, 90, abs(a)), 0.008, n=2)
    elif kind == "long":
        moustache(P)
        beard_patch(P, [-96, -78, -58, -38, -20, 0, 20, 38, 58, 78, 96], lambda a: -0.98, lambda a: -0.66 + 0.62 * smooth(18, 60, abs(a)), 0.013)
        rings = [(Vector((0, head_y(-0.90), face_z(-0.80) - 0.04)), Vector((0.075, 0, 0)), Vector((0, 0, 0.055))),
                 (Vector((0, 1.53, 0.065)), Vector((0.062, 0, 0)), Vector((0, 0, 0.045))),
                 (Vector((0, 1.46, 0.090)), Vector((0.046, 0, 0)), Vector((0, 0, 0.032))),
                 (Vector((0, 1.40, 0.105)), Vector((0.020, 0, 0)), Vector((0, 0, 0.016)))]
        P.loft(rings, lambda p: chain_w(p.y, ["DEF-spine.003", "DEF-neck", "DEF-head"], [1.40, 1.52], 0.05), "hair", sides=8, cap1=True, shade=0.95)
    return P


def build_glasses(kind):
    P = Part("glasses_" + kind)
    wf = w_head
    ye = head_y(0.12)
    ze = face_z(0.12) + 0.007
    for sg in (1, -1):
        cx = sg * 0.037
        if kind == "shades":
            P.box((cx, ye, ze), (0.052, 0.040, 0.008), wf, "lens", shade=1.0)
        elif kind == "aviator":
            P.box((cx, ye - 0.004, ze), (0.054, 0.050, 0.006), wf, "lens", shade=1.0)
            t = 0.004
            P.box((cx, ye + 0.025 - 0.004, ze), (0.058, t, t), wf, "metal")
            P.box((cx, ye - 0.029, ze), (0.050, t, t), wf, "metal")
        elif kind == "thick":
            w, h, t = 0.048, 0.040, 0.009
            P.box((cx, ye + h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx, ye - h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx + w / 2, ye, ze), (t, h, t), wf, "frame")
            P.box((cx - w / 2, ye, ze), (t, h, t), wf, "frame")
        elif kind == "cateye":
            w, h, t = 0.046, 0.034, 0.005
            P.box((cx, ye + h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx, ye - h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx + w / 2, ye, ze), (t, h, t), wf, "frame")
            P.box((cx - w / 2, ye, ze), (t, h, t), wf, "frame")
            P.box((cx + sg * (w / 2 + 0.006), ye + h / 2 + 0.008, ze), (0.016, 0.012, t), wf, "frame")
        else:
            w, h = (0.046, 0.040) if kind == "square" else (0.042, 0.042)
            t = 0.005
            P.box((cx, ye + h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx, ye - h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx + w / 2, ye, ze), (t, h, t), wf, "frame")
            P.box((cx - w / 2, ye, ze), (t, h, t), wf, "frame")
        # Bügel
        P.cord([Vector((sg * 0.060, ye + 0.010, ze)), Vector((sg * (head_r(0.12)[0] + 0.004), ye + 0.006, HC.z + 0.035)), Vector((sg * (head_r(0.0)[0] + 0.004), ye - 0.004, HC.z - 0.012))],
               0.0028, wf, "frame")
    P.box((0, ye + 0.008, ze), (0.02, 0.006, 0.006), wf, "frame")
    return P


# ---------------------------------------------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------------------------------------------


LAYER_KINDS = ("jacket", "puffer", "apron", "hivis")
TOP_KINDS = ("tee", "sweater", "hoodie", "bomber", "coat", "vest", "police", "shirt", "tank")
BOTTOM_KINDS = ("jeans", "trousers", "joggers", "shorts", "skirt", "cargo", "leggings")
SHOE_KINDS = ("sneakers", "boots", "hightop", "dress")
FACE_KINDS = ("m", "m2", "m3", "f", "f2", "f3")
HAIR_KINDS = ("crop", "short", "quiff", "curly", "medium", "bob", "long", "ponytail", "bun", "afro",
              "buzz", "slick", "sidepart", "undercut", "braids", "wavy", "pigtails", "balding", "manbun", "curly_long")
HAT_KINDS = ("cap", "capback", "beanie", "flatcap", "scarf", "police_cap", "driver_cap", "hood_up", "bucket", "beret", "hardhat", "headphones")
BEARD_KINDS = ("stubble", "beard", "mustache", "goatee", "sideburns", "vandyke", "chinstrap", "long")
GLASSES_KINDS = ("round", "square", "shades", "aviator", "thick", "cateye")
ACC_KINDS = ("scarf", "backpack", "satchel")
# Für ferne Figuren fehlen diese Teile ganz (zu klein, um sie zu sehen)
LOD_SKIP = ("beard_", "glasses_", "acc_scarf")


SKIN_TOPS = ("long", "short", "none")
SKIN_LEGS = ("long", "knee", "short")
UNDER_KINDS = ("tee", "sweater", "shirt", "hoodie", "tank")


def build_set():
    parts = []
    far = LOD[0]

    def add(name, fn, *args):
        P = Part(name)
        fn(P, *args)
        parts.append(P)

    for bname, params in body.BUILDS.items():
        B = dict(params)
        for t in SKIN_TOPS:
            for lg in SKIN_LEGS:
                add("skin_%s_%s_%s" % (t, lg, bname), body.build_skin, B, t, lg, far)
        for kind in TOP_KINDS:
            add("top_%s_%s" % (kind, bname), body.build_top, kind, B, far)
        for kind in UNDER_KINDS:
            add("under_%s_%s" % (kind, bname), body.build_top, kind, B, far, True)
        for kind in BOTTOM_KINDS:
            add("bottom_%s_%s" % (kind, bname), body.build_bottom, kind, B, far)
        for kind in LAYER_KINDS:
            add("layer_%s_%s" % (kind, bname), body.build_layer, kind, B, far)
        for kind in ACC_KINDS:
            add("acc_%s_%s" % (kind, bname), body.build_acc, kind, B, far)
    for kind in SHOE_KINDS:
        parts.append(build_shoes(kind))
    for fc in FACE_KINDS:
        parts.append(build_head(fc))
    for st in HAIR_KINDS:
        parts.append(build_hair(st))
    UNDER_HAT[0] = True
    for st in HAT_HAIR:
        P = build_hair(st)
        P.name += "_h"
        parts.append(P)
    UNDER_HAT[0] = False
    for k in HAT_KINDS:
        parts.append(build_hat(k))
    for k in BEARD_KINDS:
        parts.append(build_beard(k))
    for k in GLASSES_KINDS:
        parts.append(build_glasses(k))
    return parts


def main():
    parts = build_set()
    # Detailstufe 2 (fern): gleiche Teile mit weniger Seiten und Ringen, Name mit "@2"
    LOD[0] = True
    for P in build_set():
        if P.name.startswith(LOD_SKIP):
            P.bm.free()
            continue
        P.name = P.name + "@2"
        parts.append(P)
    LOD[0] = False

    index = {}
    blob = bytearray()
    total_tris = 0
    for P in parts:
        d = P.finish()
        n = len(d["pos"])
        t = len(d["idx"]) // 3
        total_tris += t
        off = len(blob)
        blob += d["pos"].tobytes()
        blob += d["nrm"].tobytes()
        blob += d["weights"].tobytes()
        blob += d["joints"].tobytes()
        # Farb-Platz und Schatten: Platz in der Roten, Schatten in der Grünen Farbe (0..255)
        col = np.zeros((n, 4), dtype=np.float32)
        col[:, 0] = d["slot"] / 255.0
        col[:, 1] = np.clip(d["shade"], 0, 1)
        col[:, 2] = d["au"]      # blau und alpha: örtliche Koordinate der Augen (0..1), sonst 0 und 1
        col[:, 3] = d["av"]
        blob += col.tobytes()
        blob += d["idx"].tobytes()
        index[P.name] = dict(off=off, v=n, t=t)
    os.makedirs(OUT, exist_ok=True)
    # gepackt (mtime 0: gleiche Teile geben dieselben Bytes); Godot packt die Datei beim ersten Zugriff aus
    open(os.path.join(OUT, "parts.bin"), "wb").write(gzip.compress(bytes(blob), 9, mtime=0))
    json.dump(dict(size=len(blob), bones=BONES, slots=SLOTS, parts=index), open(os.path.join(OUT, "parts.json"), "w"), indent=0)
    print("Teile:", len(parts), "Dreiecke gesamt:", total_tris, "Bytes:", len(blob))
    for n in ("skin_long_long_m_norm", "skin_none_short_m_norm", "skin_long_long_m_norm@2", "top_tee_m_norm", "top_hoodie_m_norm", "top_hoodie_m_norm@2", "top_coat_f_norm",
              "bottom_jeans_m_norm", "bottom_jeans_m_norm@2", "shoes_boots", "shoes_sneakers@2", "head_m", "head_m@2", "hair_long", "layer_jacket_m_norm", "layer_puffer_m_norm",
              "under_tee_m_norm", "acc_backpack_m_norm"):
        print(" ", n, index[n]["v"], "Punkte", index[n]["t"], "Dreiecke")


main()
