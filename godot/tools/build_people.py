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
import multiprocessing
import os
import struct
import sys

import bpy  # noqa: F401  (muss vor bmesh kommen)
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import people_body as body  # noqa: E402
import people_hair as hair  # noqa: E402
import people_hand as hand  # noqa: E402
import people_head as head  # noqa: E402
import people_refine as refine  # noqa: E402
import people_work as work  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.dirname(HERE)
GLTF = os.path.join(GODOT, "assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf")
OUT = os.path.join(GODOT, "assets/characters/people")

REF_DEFAULT = Vector((0, 1.7, 0.01))

# Detailstufe: True baut die Teile für ferne Figuren (weniger Seiten, jeder zweite Ring, keine kleinen Kästchen)
LOD = [False]
LOD_SIDES = 0.5
LOD_MIN_BOX = 0.045

# Farb-Plätze: je Person gibt es eine Palette mit diesen Einträgen (scripts/person_look.gd)
SLOTS = ["skin", "hair", "top", "top2", "bottom", "shoes", "sole", "eyewhite", "iris", "lip", "frame", "hat", "hat2",
         "brow", "stubble", "bottom2", "lens", "badge",
         # Auftrag 55 (figures): neue Plätze nur hinten dran
         "layer", "layer2", "acc", "acc2", "metal",
         # Auftrag 64 (Mitarbeiter): Namensschild und Knöpfe, sein Streifen und Stifte
         "tag", "tag2"]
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
HANG_ALL = np.array([np.array(hang_of(b)) if hang_of(b) is not None else np.eye(4) for b in BONES])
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
        self.hard = None # harte Teile (Auftrag 64, people_work.Hard), kommen erst nach der Verfeinerung dazu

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

    def coarse(self):
        """Grobes Netz in der hängenden Haltung für people_refine: Dreiecke nach außen, Gewichte dicht (Punkte x Knochen)."""
        self.orient()
        w = np.zeros((len(self.verts), len(BONES)))
        for i, (_, ws, _) in enumerate(self.verts):
            for b, k in ws:
                w[i, BONE_INDEX[b]] += k
        vs = [v for v, _, _ in self.verts]
        tri = np.array([[v.index for v in f.verts] for f in self.bm.faces], int)
        pos = np.array([tuple(v.co) for v in vs])
        keep = np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1) > 1e-10
        m = dict(pos=pos, nrm=refine.normals(pos, tri[keep]), tri=tri[keep], w=w, slot=np.array([v[self.slot_l] for v in vs]), shade=np.array([v[self.shade_l] for v in vs]),
                 au=np.zeros(len(vs)), av=np.ones(len(vs)), det=np.zeros(len(vs)))
        self.bm.free()
        return m

    def orient(self):
        """Umlaufsinn je Band nach außen, dann Dreiecke."""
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

    def finish(self):
        self.orient()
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
# Alle Teile
# ---------------------------------------------------------------------------------------------------------------

HAT_HAIR = ("crop", "short", "medium", "bob", "long", "ponytail", "buzz", "sidepart")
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


# Stufen: "" nah, "@1" mittel, "@2" fern. Je Art der Anteil am groben Netz und die Obergrenze (Dreiecke)
NEAR = {"skin": (1.3, 760), "top": (1.4, 1400), "under": (1.2, 360), "bottom": (1.75, 1250), "layer": (1.25, 1400), "acc": (1.0, 900)}
MID = {"skin": (0.42, 260), "top": (0.28, 290), "under": (0.45, 110), "bottom": (0.32, 210), "layer": (0.26, 300), "acc": (0.35, 180)}
KNIT = {"top_sweater", "top_hoodie", "top_bomber", "under_sweater", "bottom_joggers"}
HAIR_HATS = ("hood_up", "scarf")


NEAR["extra"], MID["extra"] = (1.6, 460), (0.5, 90)      # Auftrag 64
refine.CLOTH.update(work.CLOTH)


def work_jobs():
    """Arbeitskleidung der Mitarbeiter (Auftrag 64): steht hinter allen anderen Teilen in der Datei."""
    for b in body.BUILDS:
        for art, kinds in (("top", work.TOPS), ("under", work.UNDERS), ("layer", work.LAYERS), ("extra", work.EXTRAS)):
            for kind in kinds:
                yield ("work", (art, (kind,), b))
    for kind in work.HATS:
        yield ("head", ("hat", kind))


def run_work(job):
    """Wie `run_body`, dazu die harten Teile. Beiwerk gibt es nur nah und mittel."""
    art, args, bname = job
    B = dict(body.BUILDS[bname])
    res = []
    for far in (False, True):
        if far and art == "extra":
            break
        LOD[0] = far
        P = Part("_".join((art,) + args + (bname,)))
        P.hard = work.Hard(SLOT, BONE_INDEX)
        if art == "extra":
            work.build_extra(P, args[0], B, far)
        elif art == "layer":
            work.build_layer(P, args[0], B, far)
        else:
            work.build_top(P, args[0], B, far, art == "under")
        LOD[0] = False
        if far:
            F = P.finish()
            F["det"] = np.zeros(len(F["pos"]))
            res.append((P.name + "@2", F))
        else:
            out = refine.build(P.coarse(), args[0] if art != "extra" else "", HANG_ALL, (NEAR[art], MID[art]))
            for i, d in enumerate(out):
                d = work.joined(d, P.hard, i)
                if i == 0 and P.hard.tag:
                    d["tag"] = P.hard.tag
                res.append((P.name + ("@%d" % i if i else ""), d))
    return res


def body_jobs():
    for b in body.BUILDS:
        for t in SKIN_TOPS:
            for lg in SKIN_LEGS:
                yield ("skin", (t, lg), b)
        for kind in TOP_KINDS:
            yield ("top", (kind,), b)
        for kind in UNDER_KINDS:
            yield ("under", (kind,), b)
        for kind in BOTTOM_KINDS:
            yield ("bottom", (kind,), b)
        for kind in LAYER_KINDS:
            yield ("layer", (kind,), b)
        for kind in ACC_KINDS:
            yield ("acc", (kind,), b)


def make_part(art, args, bname, far):
    P = Part("_".join((art,) + args + (bname,)))
    B = dict(body.BUILDS[bname])
    if art == "skin":
        body.build_skin(P, B, args[0], args[1], far)
    elif art in ("top", "under"):
        body.build_top(P, args[0], B, far, art == "under")
    else:
        {"bottom": body.build_bottom, "layer": body.build_layer, "acc": body.build_acc}[art](P, args[0], B, far)
    return P


def ribs(m, name):
    """Gestrickte Bünde: Rippen laufen quer zum Umfang, `det` misst um Rumpf, Arm, Bein oder Hals herum (m)."""
    if name.rsplit("_", 2)[0] not in KNIT:
        return
    r = m["pos"]
    s = (m["slot"] == SLOT["top2"]) | (m["slot"] == SLOT["bottom2"])
    ax = np.abs(r[:, 0])
    arm = (ax > 0.25) & (r[:, 1] > 1.2)
    leg = r[:, 1] < 0.4
    neck = (r[:, 1] > 1.45) & ~arm
    det = 0.15 * np.arctan2(r[:, 0], r[:, 2] + 0.03)
    det = np.where(neck, 0.075 * np.arctan2(r[:, 0], r[:, 2] + 0.01), det)
    det = np.where(arm, 0.036 * np.arctan2(r[:, 1] - 1.441, r[:, 2] + 0.068), det)
    det = np.where(leg, 0.045 * np.arctan2(ax - 0.089, r[:, 2] + 0.036), det)
    m["det"] = np.where(s, det, m["det"])
    m["au"] = np.where(s & ~((name.startswith("top_hoodie")) & neck), 1.0, m["au"])


def run_body(job):
    """Ein Körper- oder Kleidungsteil in allen drei Stufen."""
    art, args, bname = job
    LOD[0] = False
    P = make_part(art, args, bname, False)
    m = P.coarse()
    out = refine.build(m, args[0] if art in ("top", "under", "bottom", "layer") else ("skin_" + bname[0] if art == "skin" else ""), HANG_ALL, (NEAR[art], MID[art]))
    for d in out:
        ribs(d, P.name)
        if P.name.startswith("bottom_jeans"):
            d["au"] = np.where((d["slot"] == SLOT["bottom"]) | (d["slot"] == SLOT["bottom2"]), 0.5, d["au"])
    LOD[0] = True
    F = make_part(art, args, bname, True).finish()
    F["det"] = np.zeros(len(F["pos"]))
    LOD[0] = False
    res = [(P.name, out[0]), (P.name + "@1", out[1]), (P.name + "@2", F)]
    if art == "skin":
        for i in (0, 1):
            res[i][1]["with"] = "hand_%s" % bname + ("@1" if i else "")
    return res


def hair_weights(p):
    return np.array([[dict(normalize(chain_w(y, ["DEF-spine.003", "DEF-neck", "DEF-head"], [1.44, 1.56], 0.05))).get(b, 0.0) for b in BONES] for y in p[:, 1]])


def run_head(job):
    """Kopf, Frisur, Hut, Bart oder Brille in allen Stufen (schon in der Ruhelage)."""
    art, kind = job
    res = []
    for lv in (0, 1, 2):
        if lv == 2 and art in ("beard", "glasses"):
            continue
        name = "%s_%s" % (art, kind)
        if art == "head":
            d = head.bake_head(kind, lv)
        elif art == "hair":
            d = hair.build_hair(kind[:-2] if kind.endswith("_h") else kind, lv, kind.endswith("_h"))
        else:
            d = {"hat": work.build_hat if kind in work.HATS else hair.build_hat, "beard": hair.build_beard, "glasses": hair.build_glasses}[art](kind, lv)
        d = {k: np.asarray(v) for k, v in d.items()}
        n = len(d["pos"])
        if art == "hair" or (art == "hat" and kind in HAIR_HATS) or (art == "beard" and kind == "long"):
            d["w"] = hair_weights(d["pos"])
            if art == "beard":
                d["w"][:] = 0
                d["w"][:, BONE_INDEX["DEF-head"]] = 1
        else:
            d["w"] = np.zeros((n, len(BONES)))
            d["w"][:, BONE_INDEX["DEF-head"]] = 1.0
        res.append((name + ("@%d" % lv if lv else ""), d))
    return res


def foot_weights(p):
    out = np.zeros((len(p), len(BONES)))
    for i, q in enumerate(p):
        s = "L" if q[0] >= 0 else "R"
        up = smooth(0.10, 0.17, q[1])
        for b, v in w_foot(Vector(q)).items():
            out[i, BONE_INDEX[b]] += v * (1 - up)
        out[i, BONE_INDEX["DEF-shin." + s]] += up
    return out


def run_shoes(kind):
    out = hand.bake_shoes(kind, (560, 120, 30), BONE_INDEX, SLOT["shoes"], SLOT["sole"], foot_weights)
    return [("shoes_%s" % kind + ("@%d" % i if i else ""), d) for i, d in enumerate(out)]


def run_hand(bname):
    B = body.BUILDS[bname]
    k = 0.90 + 0.10 * B["arm"] if B["arm"] >= 1 else 0.80 + 0.20 * B["arm"]
    out = hand.bake_hand(REST, k * 0.985, bname.startswith("f"), (540, 90), BONE_INDEX)
    return [("hand_%s" % bname + ("@1" if i else ""), d) for i, d in enumerate(out)]


def run(job):
    return {"work": run_work, "body": run_body, "head": run_head, "shoes": run_shoes, "hand": run_hand}[job[0]](job[1])


def all_jobs():
    # Hände zuerst: die Haut verweist auf sie
    jobs = [("hand", b) for b in body.BUILDS]
    jobs += [("body", j) for j in body_jobs()]
    jobs += [("shoes", k) for k in SHOE_KINDS]
    jobs += [("head", ("head", k)) for k in FACE_KINDS]
    jobs += [("head", ("hair", k)) for k in HAIR_KINDS] + [("head", ("hair", k + "_h")) for k in HAT_HAIR]
    jobs += [("head", ("hat", k)) for k in HAT_KINDS] + [("head", ("beard", k)) for k in BEARD_KINDS] + [("head", ("glasses", k)) for k in GLASSES_KINDS]
    return jobs


def pack(d):
    """Felder eines Teils als Bytes (Reihenfolge wie PersonModel._part liest). Gerundet, damit sich die Datei gut packen lässt."""
    n = len(d["pos"])
    pos = (np.round(np.asarray(d["pos"], float) * 8192) / 8192).astype("<f4")
    nrm = np.asarray(d["nrm"], float)
    nrm = (np.round(nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9) * 64) / 64).astype("<f4")
    if "w" in d:
        o = np.argsort(-d["w"], axis=1, kind="stable")[:, :4]
        w = np.take_along_axis(d["w"], o, 1)
        w = np.round(w / w.sum(1, keepdims=True) * 64) * 4
        w[:, 0] += 256 - w.sum(1)
        o = np.where(w > 0, o, 0)
    else:
        w, o = np.round(d["weights"] * 256), d["joints"]
        w[:, 0] += 256 - w.sum(1)
        d = dict(d, idx=np.asarray(d["idx"]).reshape(-1, 3)[:, ::-1])
    col = np.stack([d["slot"] / 255.0, np.round(np.clip(d["shade"], 0, 1) * 255) / 255, np.round(np.clip(d["au"], 0, 1) * 255) / 255, np.round(np.clip(d["av"], 0, 1) * 255) / 255], 1)
    det = np.round(np.asarray(d["det"], float) * 8192) / 8192
    uv2 = np.stack([pos[:, 2], det], 1)
    # Godot zeichnet im Uhrzeigersinn: Reihenfolge umdrehen
    idx = np.asarray(d["idx"]).reshape(-1, 3)[:, ::-1]
    assert idx.max() < n and np.isfinite(pos).all() and np.isfinite(nrm).all()
    return b"".join((pos.tobytes(), nrm.tobytes(), (w / 256).astype("<f4").tobytes(), o.astype("<i4").tobytes(), col.astype("<f4").tobytes(), pos[:, :2].tobytes(),
                     uv2.astype("<f4").tobytes(), idx.astype("<i4").tobytes()))


def make_all(jobs, workers=None):
    done = {}
    with multiprocessing.get_context("fork").Pool(workers or os.cpu_count()) as pool:
        for i, res in enumerate(pool.imap(run, jobs, chunksize=1)):
            for name, d in res:
                done[name] = d
            if i % 50 == 0:
                print("…", i, res[0][0], flush=True)
    return done


def append(index, blob, done):
    """Hängt die Teile hinten an: erst alle nahen, dann mittel, dann fern."""
    for name in [n for s in ("", "@1", "@2") for n in done if n[-2:] == s or (not s and "@" not in n)]:
        d = done[name]
        e = dict(off=len(blob), v=len(d["pos"]), t=np.asarray(d["idx"]).size // 3)
        if "with" in d:
            e["with"] = [d["with"]]
        if "tag" in d:
            e["tag"] = d["tag"]
        blob += pack(d)
        index[name] = e


def main():
    """`--arbeit` baut nur die Arbeitskleidung (people_work.py) neu; alle anderen Teile bleiben, wie sie in der Datei stehen."""
    index = {}
    blob = bytearray()
    extra = list(work_jobs())
    if "--arbeit" in sys.argv:
        old = json.load(open(os.path.join(OUT, "parts.json")))
        raw = gzip.decompress(open(os.path.join(OUT, "parts.bin"), "rb").read())
        ours = lambda n: any(n.split("@")[0].startswith(p) for p in ["%s_%s_" % (a, k) for a, ks in (("top", work.TOPS), ("under", work.UNDERS), ("layer", work.LAYERS), ("extra", work.EXTRAS)) for k in ks] + ["hat_" + k for k in work.HATS])
        index = {n: e for n, e in old["parts"].items() if not ours(n)}
        # die alten Teile stehen am Stück vorn, die Arbeitskleidung dahinter
        end = min([e["off"] for n, e in old["parts"].items() if ours(n)] + [len(raw)])
        assert all(e["off"] < end for e in index.values())
        blob += raw[:end]
    else:
        append(index, blob, make_all(all_jobs()))
    append(index, blob, make_all(extra, 2 if "--arbeit" in sys.argv else None))
    os.makedirs(OUT, exist_ok=True)
    # gepackt (mtime 0: gleiche Teile geben dieselben Bytes); Godot packt die Datei beim ersten Zugriff aus
    packed = gzip.compress(bytes(blob), 9, mtime=0)
    open(os.path.join(OUT, "parts.bin"), "wb").write(packed)
    json.dump(dict(size=len(blob), uv=True, bones=BONES, slots=SLOTS, parts=index), open(os.path.join(OUT, "parts.json"), "w"), indent=0)
    print("Teile:", len(index), "Dreiecke gesamt:", sum(e["t"] for e in index.values()), "Bytes:", len(blob), "gepackt:", len(packed))
    for n in ("skin_long_long_m_norm", "skin_none_short_m_norm", "hand_m_norm", "top_tee_m_norm", "top_hoodie_m_norm", "top_coat_f_norm", "bottom_jeans_m_norm", "shoes_sneakers", "head_m",
              "hair_long", "layer_kittel_m_norm", "layer_bib_f_norm", "top_chef_m_norm", "extra_tie_m_norm", "layer_jacket_m_norm", "layer_puffer_m_norm", "under_tee_m_norm", "acc_backpack_m_norm"):
        print(" ", n, [index[n + s]["t"] for s in ("", "@1", "@2") if n + s in index], "Dreiecke")


if __name__ == "__main__":
    main()
