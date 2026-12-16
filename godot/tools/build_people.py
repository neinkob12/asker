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
import json
import math
import os
import struct
import sys

import bpy  # noqa: F401  (muss vor bmesh kommen)
import bmesh
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.dirname(HERE)
GLTF = os.path.join(GODOT, "assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf")
OUT = os.path.join(GODOT, "assets/characters/people")

REF_DEFAULT = Vector((0, 1.7, 0.01))

# Farb-Plätze: je Person gibt es eine Palette mit diesen Einträgen (scripts/person_look.gd)
SLOTS = ["skin", "hair", "top", "top2", "bottom", "shoes", "sole", "eyewhite", "iris", "lip", "frame", "hat", "hat2",
         "brow", "stubble", "bottom2", "lens", "badge"]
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
# Gewichte aus der Lage
# ---------------------------------------------------------------------------------------------------------------


def smooth(a, b, x):
    if b <= a:
        return 1.0 if x >= b else 0.0
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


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


TORSO_BONES = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
TORSO_BOUNDS = [REST["DEF-spine.001"].y, REST["DEF-spine.002"].y, REST["DEF-spine.003"].y, REST["DEF-neck"].y, REST["DEF-head"].y]


def w_torso(p):
    return chain_w(p.y, TORSO_BONES, TORSO_BOUNDS, 0.045)


def w_arm(p):
    side = "L" if p.x >= 0 else "R"
    s = abs(p.x)
    bones = ["DEF-spine.003", "DEF-upper_arm." + side, "DEF-forearm." + side, "DEF-hand." + side]
    return chain_w(s, bones, [X_SHOULDER + 0.01, X_ELBOW, X_WRIST], 0.04)


def w_leg(p):
    side = "L" if p.x >= 0 else "R"
    bones = ["DEF-hips", "DEF-thigh." + side, "DEF-shin." + side, "DEF-foot." + side, "DEF-toe." + side]
    return chain_w(-p.y, bones, [-Y_THIGH - 0.01, -Y_KNEE, -Y_ANKLE, -0.05], 0.04)


def w_foot(p):
    side = "L" if p.x >= 0 else "R"
    return chain_w(p.z, ["DEF-foot." + side, "DEF-toe." + side], [0.115], 0.04)


def w_hand(p):
    return {"DEF-hand." + ("L" if p.x >= 0 else "R"): 1.0}


def w_head(p):
    return {"DEF-head": 1.0}


def w_coat(p):
    """Mantel und Rock: oben wie der Rumpf, unten hängt der Stoff und folgt den Beinen nur zum Teil."""
    t = w_torso(p)
    k = 0.30 * smooth(Y_THIGH - 0.05, Y_THIGH - 0.35, p.y)
    if k <= 0.001:
        return t
    leg = w_leg(p)
    out = {}
    for b, v in t.items():
        out[b] = out.get(b, 0.0) + v * (1 - k)
    for b, v in leg.items():
        out[b] = out.get(b, 0.0) + v * k
    return out


def w_pelvis(p):
    """Becken-Stück der Hosen: Hüfte, unten zur Hälfte auf die Oberschenkel verteilt."""
    t = w_torso(p)
    k = 0.5 * smooth(0.90, 0.82, p.y)
    if k <= 0.001:
        return t
    leg = w_leg(p)
    out = {}
    for b, v in t.items():
        out[b] = out.get(b, 0.0) + v * (1 - k)
    for b, v in leg.items():
        out[b] = out.get(b, 0.0) + v * k
    return out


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
        self.wts = {}  # Vert-Index -> Liste (Knochen, Gewicht)
        self.verts = []  # (bmvert, weights)
        self.refs = {}   # Fläche -> Bezugspunkt (die Normale zeigt von ihm weg)

    def vert(self, p, wf, slot, shade=1.0):
        v = self.bm.verts.new(Vector(p))
        v[self.slot_l] = SLOT[slot] if isinstance(slot, str) else slot
        v[self.shade_l] = shade
        v.index = len(self.verts)
        self.verts.append((v, normalize(wf(Vector(p)))))
        return v

    def quad(self, a, b, c, d, ref=None):
        try:
            f = self.bm.faces.new((a, b, c, d))
            self.refs[f] = ref
        except ValueError:
            pass

    def tri(self, a, b, c, ref=None):
        try:
            f = self.bm.faces.new((a, b, c))
            self.refs[f] = ref
        except ValueError:
            pass

    def loft(self, rings, wf, slot, sides=8, cap0=False, cap1=False, shade=1.0, shade_fn=None):
        """rings: Liste (Mitte, Halbachse a, Halbachse b); Querschnitt Ellipse; Seiten entlang der Ringe."""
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

    def box(self, c, size, wf, slot, shade=1.0, rot=None):
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        pts = []
        for i in range(8):
            x = sx if i & 1 else -sx
            y = sy if i & 2 else -sy
            z = sz if i & 4 else -sz
            p = Vector((x, y, z))
            if rot is not None:
                p = rot @ p
            pts.append(self.vert(Vector(c) + p, wf, slot, shade))
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.quad(*[pts[i] for i in f], ref=Vector(c))
        return pts

    def finish(self):
        self.bm.normal_update()
        for f in self.bm.faces:
            ref = self.refs.get(f)
            if ref is None:
                ref = REF_DEFAULT
            mid = sum((v.co for v in f.verts), Vector()) / len(f.verts)
            if f.normal.dot(mid - ref) < 0:
                f.normal_flip()
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        bm = self.bm
        bm.verts.ensure_lookup_table()
        used = {}
        order = []
        for f in bm.faces:
            for v in f.verts:
                if v.index not in used:
                    used[v.index] = len(order)
                    order.append(v)
        pos = []
        shade = []
        slot = []
        joints = []
        weights = []
        for v in order:
            pos.append(tuple(v.co))
            shade.append(v[self.shade_l])
            slot.append(v[self.slot_l])
            ws = self.verts[v.index][1]
            js = [BONE_INDEX[b] for b, _ in ws] + [0] * (4 - len(ws))
            wv = [w for _, w in ws] + [0.0] * (4 - len(ws))
            joints.append(js)
            weights.append(wv)
        idx = []
        for f in bm.faces:
            # Godot zeichnet im Uhrzeigersinn: Reihenfolge umdrehen
            for v in reversed(list(f.verts)):
                idx.append(used[v.index])
        bm.free()
        return dict(pos=np.array(pos, dtype=np.float32), shade=np.array(shade, dtype=np.float32),
                    slot=np.array(slot, dtype=np.int32), joints=np.array(joints, dtype=np.int32),
                    weights=np.array(weights, dtype=np.float32), idx=np.array(idx, dtype=np.int32))


# ---------------------------------------------------------------------------------------------------------------
# Körperbau
# ---------------------------------------------------------------------------------------------------------------

BUILDS = {
    #            Schulter Hüfte Bauch Brust Glied Taille
    "m_slim":  dict(sh=0.94, hip=0.92, belly=0.0, bust=0.0, limb=0.9, waist=0.96),
    "m_norm":  dict(sh=1.0, hip=1.0, belly=0.01, bust=0.0, limb=1.0, waist=1.0),
    "m_heavy": dict(sh=1.08, hip=1.14, belly=0.055, bust=0.0, limb=1.18, waist=1.2),
    "f_slim":  dict(sh=0.84, hip=0.92, belly=0.0, bust=0.012, limb=0.82, waist=0.8),
    "f_norm":  dict(sh=0.88, hip=1.04, belly=0.0, bust=0.02, limb=0.9, waist=0.86),
    "f_heavy": dict(sh=0.95, hip=1.2, belly=0.035, bust=0.035, limb=1.06, waist=1.1),
}

# Rumpf: Höhe, Halbbreite x, Halbtiefe z, Mittelpunkt z
T_Y = [0.84, 0.90, 0.96, 1.04, 1.12, 1.20, 1.28, 1.35, 1.41, 1.45, 1.49]
T_RX = [0.105, 0.150, 0.165, 0.158, 0.148, 0.150, 0.162, 0.170, 0.168, 0.135, 0.058]
T_RZ = [0.085, 0.098, 0.106, 0.100, 0.094, 0.098, 0.106, 0.108, 0.100, 0.072, 0.052]
T_ZC = [-0.040, -0.040, -0.035, -0.030, -0.025, -0.010, 0.0, 0.0, -0.01, -0.01, -0.012]


def torso_params(B, y):
    rx = float(np.interp(y, T_Y, T_RX))
    rz = float(np.interp(y, T_Y, T_RZ))
    zc = float(np.interp(y, T_Y, T_ZC))
    k_sh = smooth(1.15, 1.35, y)
    k_hip = 1.0 - smooth(0.96, 1.10, y)
    rx *= 1.0 + (B["sh"] - 1.0) * k_sh + (B["hip"] - 1.0) * k_hip
    k_waist = smooth(1.00, 1.08, y) * (1.0 - smooth(1.12, 1.22, y))
    rx *= 1.0 + (B["waist"] - 1.0) * 0.4 * k_waist
    belly = B["belly"] * smooth(0.95, 1.08, y) * (1.0 - smooth(1.18, 1.30, y))
    bust = B["bust"] * smooth(1.18, 1.26, y) * (1.0 - smooth(1.34, 1.40, y))
    rz += belly * 0.8 + bust * 0.8
    zc += belly * 0.6 + bust * 0.6
    rx += belly * 0.6
    rz *= 1.0 + (B["limb"] - 1.0) * 0.4
    return rx, rz, zc


def torso_rings(B, y0, y1, off=0.0, flare=0.0, steps=None):
    ys = [y for y in T_Y if y0 < y < y1]
    ys = [y0] + ys + [y1]
    rings = []
    for y in ys:
        rx, rz, zc = torso_params(B, y)
        f = flare * smooth(1.0, 0.8, y)
        rings.append((Vector((0, y, zc)), Vector((rx + off + f, 0, 0)), Vector((0, 0, rz + off + f * 0.6))))
    return rings


A_X = [0.160, X_SHOULDER, 0.26, 0.33, 0.40, X_ELBOW, 0.53, 0.60, 0.68, X_WRIST]
A_R = [0.030, 0.040, 0.046, 0.046, 0.043, 0.039, 0.038, 0.035, 0.031, 0.027]


def arm_rings(B, side, x0, x1, off=0.0):
    sg = 1 if side == "L" else -1
    xs = [x for x in A_X if x0 < x < x1]
    xs = [x0] + xs + [x1]
    rings = []
    k = B["limb"]
    for x in xs:
        r = float(np.interp(x, A_X, A_R)) * (1.0 + (k - 1.0) * 0.8) + off
        z = Z_ARM - 0.003 * (x - X_SHOULDER)
        rings.append((Vector((sg * x, 1.441, z)), Vector((0, r, 0)), Vector((0, 0, r * 0.95))))
    return rings


L_Y = [0.985, Y_THIGH, 0.85, 0.75, 0.65, Y_KNEE, 0.46, 0.36, 0.26, 0.17, 0.12]
L_R = [0.066, 0.080, 0.082, 0.076, 0.068, 0.058, 0.056, 0.050, 0.041, 0.036, 0.034]
L_Z = [-0.02, -0.012, -0.004, 0.0, 0.0, -0.004, -0.018, -0.022, -0.026, -0.034, -0.036]


def leg_rings(B, side, y0, y1, off=0.0, flare=0.0):
    sg = 1 if side == "L" else -1
    ys = [y for y in L_Y if y1 < y < y0]
    ys = [y0] + ys + [y1]
    rings = []
    k = B["limb"]
    hipk = 1.0 + (B["hip"] - 1.0) * 0.5
    for y in ys:
        r = float(np.interp(y, L_Y[::-1], L_R[::-1])) * (1.0 + (k - 1.0) * 0.8) * (hipk if y > 0.7 else 1.0 + (hipk - 1.0) * smooth(0.5, 0.7, y)) + off
        z = float(np.interp(y, L_Y[::-1], L_Z[::-1]))
        fl = flare * smooth(0.5, 0.1, y)
        rings.append((Vector((sg * 0.089, y, z)), Vector((r + fl, 0, 0)), Vector((0, 0, r + fl))))
    return rings


def pelvis_rings(B, off):
    """Becken der Hosen: bis über die Oberschenkelansätze breit, damit der Körper nicht durch die Naht scheint."""
    rings = []
    for y in (0.80, 0.84, 0.90, 0.96, 1.0):
        rx, rz, zc = torso_params(B, max(y, 0.84))
        wide = 0.158 * (1.0 + (B["hip"] - 1.0) * 0.6)
        k = smooth(0.96, 0.84, y)
        rx = rx + (max(rx, wide) - rx) * k
        rings.append((Vector((0, y, zc - 0.005 * k)), Vector((rx + off, 0, 0)), Vector((0, 0, max(rz, 0.104) + off))))
    return rings


def vgrad(lo, hi):
    return lambda p: 0.84 + 0.16 * smooth(lo, hi, p.y)


def build_body(name, B):
    P = Part(name)
    P.loft(torso_rings(B, 0.84, 1.49), w_torso, "skin", sides=10, cap0=True, cap1=True, shade_fn=vgrad(0.8, 1.4))
    # Hals
    neck = [(Vector((0, y, z)), Vector((0.052, 0, 0)), Vector((0, 0, 0.05))) for y, z in [(1.44, -0.012), (1.52, -0.005), (1.60, 0.005)]]
    P.loft(neck, w_torso, "skin", sides=8, cap1=False, shade=0.95)
    for side in "LR":
        P.loft(arm_rings(B, side, 0.16, X_WRIST + 0.005), w_arm, "skin", sides=8, cap0=True, shade_fn=lambda p: 1.0)
        P.loft(leg_rings(B, side, 0.985, 0.115), w_leg, "skin", sides=8, cap0=True, cap1=True, shade_fn=vgrad(0.1, 0.9))
        build_hand(P, side)
    return P


def build_hand(P, side):
    sg = 1 if side == "L" else -1
    z = -0.07
    rings = [(Vector((sg * X_WRIST, 1.441, z)), Vector((0, 0.024, 0)), Vector((0, 0, 0.033))),
             (Vector((sg * 0.775, 1.441, z + 0.004)), Vector((0, 0.021, 0)), Vector((0, 0, 0.044))),
             (Vector((sg * 0.84, 1.441, z + 0.006)), Vector((0, 0.020, 0)), Vector((0, 0, 0.046))),
             (Vector((sg * 0.905, 1.439, z + 0.005)), Vector((0, 0.017, 0)), Vector((0, 0, 0.040))),
             (Vector((sg * 0.945, 1.435, z + 0.004)), Vector((0, 0.011, 0)), Vector((0, 0, 0.028)))]
    P.loft(rings, w_hand, "skin", sides=6, cap1=True, shade=1.0)
    thumb = [(Vector((sg * 0.775, 1.425, z + 0.04)), Vector((0, 0.016, 0)), Vector((0, 0, 0.016))),
             (Vector((sg * 0.815, 1.402, z + 0.058)), Vector((0, 0.014, 0)), Vector((0, 0, 0.014))),
             (Vector((sg * 0.845, 1.390, z + 0.066)), Vector((0, 0.011, 0)), Vector((0, 0, 0.011)))]
    P.loft(thumb, w_hand, "skin", sides=5, cap1=True, shade=1.0)


# ---------------------------------------------------------------------------------------------------------------
# Oberteile
# ---------------------------------------------------------------------------------------------------------------


def sleeves(P, B, x_end, off, slot="top", cuff=None, cuff_slot="top2"):
    for side in "LR":
        P.loft(arm_rings(B, side, 0.16, x_end, off), w_arm, slot, sides=8, cap0=True, shade_fn=lambda p: 1.0)
        if cuff:
            sg = 1 if side == "L" else -1
            r = float(np.interp(x_end, A_X, A_R)) * (1 + (B["limb"] - 1) * 0.8) + off + 0.004
            rings = [(Vector((sg * (x_end - cuff), 1.441, Z_ARM - 0.003 * (x_end - X_SHOULDER))), Vector((0, r, 0)), Vector((0, 0, r * 0.95))),
                     (Vector((sg * (x_end + 0.004), 1.441, Z_ARM - 0.003 * (x_end - X_SHOULDER))), Vector((0, r, 0)), Vector((0, 0, r * 0.95)))]
            P.loft(rings, w_arm, cuff_slot, sides=8, shade=0.92)


def hem(P, B, y, h, off, slot, wf=w_torso, flare=0.0):
    rings = torso_rings(B, y, y + h, off, flare)
    P.loft([rings[0], rings[-1]], wf, slot, sides=10, shade=0.9)


def build_top(kind, B):
    P = Part("top_%s_%s" % (kind, B["name"]))
    if kind == "tee":
        P.loft(torso_rings(B, 0.90, 1.455, 0.02, 0.0), w_torso, "top", sides=10, cap1=False, shade_fn=vgrad(0.85, 1.35))
        sleeves(P, B, 0.36, 0.016)
        collar(P, B, 1.44, 0.02, "top2")
    elif kind == "sweater":
        P.loft(torso_rings(B, 0.90, 1.455, 0.016, 0.0), w_torso, "top", sides=10, shade_fn=vgrad(0.85, 1.35))
        sleeves(P, B, X_WRIST - 0.015, 0.018, cuff=0.03)
        hem(P, B, 0.90, 0.045, 0.019, "top2")
        collar(P, B, 1.44, 0.018, "top2", tall=0.05)
    elif kind == "hoodie":
        P.loft(torso_rings(B, 0.88, 1.455, 0.028, 0.012), w_torso, "top", sides=10, shade_fn=vgrad(0.85, 1.35))
        sleeves(P, B, X_WRIST - 0.012, 0.028, cuff=0.035)
        hem(P, B, 0.88, 0.05, 0.034, "top2", flare=0.012)
        collar(P, B, 1.43, 0.03, "top")
        # Kapuze im Nacken
        for i, (y, z, rx) in enumerate([(1.47, -0.07, 0.085), (1.53, -0.105, 0.095), (1.585, -0.10, 0.07)]):
            pass
        hood = [(Vector((0, 1.44, -0.06)), Vector((0.075, 0, 0)), Vector((0, 0, 0.04))),
                (Vector((0, 1.50, -0.105)), Vector((0.098, 0, 0)), Vector((0, 0, 0.055))),
                (Vector((0, 1.575, -0.115)), Vector((0.085, 0, 0)), Vector((0, 0, 0.05))),
                (Vector((0, 1.605, -0.09)), Vector((0.05, 0, 0)), Vector((0, 0, 0.03)))]
        P.loft(hood, w_torso, "top", sides=8, cap1=True, shade=0.92)
        # Kängurutasche
        P.box((0, 1.0, torso_params(B, 1.0)[1] + torso_params(B, 1.0)[2] + 0.028), (0.2, 0.085, 0.014), w_torso, "top", shade=0.9)
    elif kind == "bomber":
        P.loft(torso_rings(B, 0.92, 1.455, 0.03, 0.0), w_torso, "top", sides=10, shade_fn=vgrad(0.9, 1.35))
        sleeves(P, B, X_WRIST - 0.012, 0.03, cuff=0.04)
        hem(P, B, 0.90, 0.055, 0.032, "top2")
        collar(P, B, 1.43, 0.032, "top2", tall=0.06)
        zip_y0, zip_y1 = 0.95, 1.44
        P.box((0, (zip_y0 + zip_y1) / 2, torso_params(B, 1.2)[1] + torso_params(B, 1.2)[2] + 0.03), (0.012, zip_y1 - zip_y0, 0.006), w_torso, "top2", shade=1.0)
    elif kind == "coat":
        P.loft(torso_rings(B, 0.50, 1.455, 0.034, 0.0, ), w_coat, "top", sides=10, shade_fn=vgrad(0.5, 1.4))
        # untere Ringe breiter: Rock über beide Beine
        sleeves(P, B, X_WRIST - 0.012, 0.034, cuff=0.03)
        collar(P, B, 1.43, 0.034, "top2", tall=0.075)
        hem(P, B, 0.50, 0.05, 0.05, "top2", wf=w_coat)
    elif kind == "vest":
        # Hemd mit langen Ärmeln plus Weste darüber
        P.loft(torso_rings(B, 0.92, 1.455, 0.02, 0.0), w_torso, "top", sides=10, shade_fn=vgrad(0.85, 1.35))
        sleeves(P, B, X_WRIST - 0.012, 0.016, cuff=0.025, cuff_slot="top")
        collar(P, B, 1.44, 0.02, "top", tall=0.04)
        P.loft(torso_rings(B, 0.94, 1.38, 0.028, 0.0), w_torso, "top2", sides=10, shade_fn=vgrad(0.9, 1.35))
    elif kind == "police":
        P.loft(torso_rings(B, 0.92, 1.455, 0.02, 0.0), w_torso, "top", sides=10, shade_fn=vgrad(0.85, 1.35))
        sleeves(P, B, X_WRIST - 0.012, 0.022, cuff=0.03, cuff_slot="top")
        collar(P, B, 1.44, 0.022, "top", tall=0.045)
        # Gürtel, Schulterklappen, Brusttaschen: nur Formen
        hem(P, B, 0.96, 0.05, 0.027, "top2")
        for sg in (1, -1):
            P.box((sg * 0.10, 1.452, -0.01), (0.08, 0.014, 0.1), w_torso, "top2", shade=0.95)
            zc = torso_params(B, 1.28)
            P.box((sg * 0.075, 1.27, zc[1] + zc[2] + 0.024), (0.07, 0.07, 0.01), w_torso, "top", shade=0.9)
            P.box((sg * 0.075, 1.30, zc[1] + zc[2] + 0.026), (0.07, 0.014, 0.012), w_torso, "top2", shade=0.95)
    return P


def collar(P, B, y, off, slot, tall=0.03):
    rx, rz, zc = torso_params(B, 1.46)
    rings = [(Vector((0, y, zc * 0.5 - 0.005)), Vector((0.072 + off, 0, 0)), Vector((0, 0, 0.062 + off))),
             (Vector((0, y + tall, -0.006)), Vector((0.062 + off, 0, 0)), Vector((0, 0, 0.056 + off)))]
    P.loft(rings, w_torso, slot, sides=10, shade=0.92)


# ---------------------------------------------------------------------------------------------------------------
# Unterteile und Schuhe
# ---------------------------------------------------------------------------------------------------------------


def build_bottom(kind, B):
    P = Part("bottom_%s_%s" % (kind, B["name"]))
    if kind in ("jeans", "trousers", "joggers"):
        top = 0.985
        off = {"jeans": 0.010, "trousers": 0.012, "joggers": 0.022}[kind]
        yend = 0.115
        # Becken/Bund: Rumpfstück
        P.loft(pelvis_rings(B, off + 0.004), w_pelvis, "bottom", sides=10, cap0=True, shade=0.95)
        for side in "LR":
            P.loft(leg_rings(B, side, top, yend + (0.0 if kind != "joggers" else 0.06), off, flare=0.012 if kind == "jeans" else 0.0),
                   w_leg, "bottom", sides=8, cap0=False, shade_fn=vgrad(0.1, 0.9))
            if kind == "joggers":
                rings = leg_rings(B, side, yend + 0.07, yend, off - 0.004)
                P.loft(rings, w_leg, "bottom2", sides=8, shade=0.9)
            if kind == "jeans":
                rings = leg_rings(B, side, yend + 0.02, yend, off + 0.012, flare=0.012)
                P.loft(rings, w_leg, "bottom2", sides=8, shade=0.9)
        # Bund
        hem(P, B, 0.96, 0.04, off + 0.008, "bottom2")
    elif kind == "shorts":
        P.loft(pelvis_rings(B, 0.012), w_pelvis, "bottom", sides=10, cap0=True, shade=0.95)
        for side in "LR":
            P.loft(leg_rings(B, side, 0.985, 0.55, 0.020), w_leg, "bottom", sides=8, shade_fn=vgrad(0.5, 0.9))
        hem(P, B, 0.96, 0.04, 0.02, "bottom2")
    elif kind == "skirt":
        P.loft(torso_rings(B, 0.92, 1.0, 0.006), w_torso, "bottom", sides=10, shade=0.95)
        rings = []
        for y, r in [(1.0, 0.0), (0.9, 0.03), (0.78, 0.07), (0.66, 0.10)]:
            rx, rz, zc = torso_params(B, max(y, 0.9))
            rings.append((Vector((0, y, zc)), Vector((rx + 0.012 + r, 0, 0)), Vector((0, 0, rz + 0.012 + r * 0.8))))
        P.loft(rings, w_coat, "bottom", sides=10, shade_fn=vgrad(0.6, 1.0))
        hem(P, B, 0.97, 0.035, 0.022, "bottom2")
    return P


def build_shoes(kind):
    P = Part("shoes_%s" % kind)
    boot = kind == "boots"
    for side in "LR":
        sg = 1 if side == "L" else -1
        # Querschnitt nach z: (z, Halbbreite, y unten, y oben)
        prof = [(-0.095, 0.036, 0.0, 0.085), (-0.07, 0.044, 0.0, 0.09), (0.0, 0.046, 0.0, 0.088), (0.08, 0.050, 0.0, 0.072),
                (0.14, 0.050, 0.0, 0.052), (0.19, 0.036, 0.0, 0.034)]
        rings_u, rings_s = [], []
        for z, w, y0, y1 in prof:
            c = Vector((sg * 0.089, (y0 + y1) / 2 + 0.012, z))
            rings_u.append((c, Vector((w, 0, 0)), Vector((0, (y1 - y0) / 2 + 0.002, 0))))
        wf = lambda p: w_foot(p)
        P.loft(rings_u, wf, "shoes", sides=8, cap0=True, cap1=True, shade_fn=lambda p: 0.85 + 0.15 * smooth(0.0, 0.09, p.y))
        # Sohle
        rings_s = []
        for z, w, y0, y1 in prof:
            c = Vector((sg * 0.089, 0.011, z))
            rings_s.append((c, Vector((w + 0.004, 0, 0)), Vector((0, 0.012, 0))))
        P.loft(rings_s, wf, "sole", sides=6, cap0=True, cap1=True, shade=0.9)
        if boot:
            shaft = [(Vector((sg * 0.089, 0.07, -0.03)), Vector((0.046, 0, 0)), Vector((0, 0, 0.058))),
                     (Vector((sg * 0.089, 0.17, -0.034)), Vector((0.047, 0, 0)), Vector((0, 0, 0.052))),
                     (Vector((sg * 0.089, 0.235, -0.036)), Vector((0.054, 0, 0)), Vector((0, 0, 0.058))),
                     (Vector((sg * 0.089, 0.245, -0.036)), Vector((0.054, 0, 0)), Vector((0, 0, 0.058)))]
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


def build_head(sex):
    P = Part("head_" + sex)
    f = sex == "f"
    rings = []
    for v, rx, rz in HPROF:
        k = 0.93 if (f and v < -0.2) else 1.0
        rings.append((Vector((0, head_y(v), HC.z)), Vector((rx * k * HS, 0, 0)), Vector((0, 0, rz * HS))))
    P.loft(rings, w_head, "skin", sides=10, cap0=True, cap1=True, shade_fn=lambda p: 0.9 + 0.1 * smooth(1.58, 1.75, p.y))
    # Ohren
    for sg in (1, -1):
        P.box((sg * 0.100, head_y(-0.05), HC.z - 0.004), (0.014, 0.042, 0.03), w_head, "skin", shade=0.88)
    # Nase
    zf = face_z(-0.12)
    nose = [(Vector((0, head_y(-0.12), zf - 0.002)), Vector((0.011 if not f else 0.009, 0, 0)), Vector((0, 0.028, 0))),
            (Vector((0, head_y(-0.20), zf + 0.016)), Vector((0.016 if not f else 0.013, 0, 0)), Vector((0, 0.020, 0))),
            (Vector((0, head_y(-0.27), zf + 0.024)), Vector((0.017 if not f else 0.014, 0, 0)), Vector((0, 0.010, 0)))]
    P.loft(nose, w_head, "skin", sides=4, cap1=True, shade=1.0)
    # Augen
    ye = head_y(0.12)
    ze = face_z(0.12)
    for sg in (1, -1):
        P.box((sg * 0.037, ye, ze - 0.001), (0.032, 0.020 if not f else 0.022, 0.006), w_head, "eyewhite", shade=1.0)
        P.box((sg * 0.037 + sg * 0.001, ye, ze + 0.002), (0.014, 0.016, 0.006), w_head, "iris", shade=1.0)
        # Brauen
        P.box((sg * 0.037, ye + 0.036, ze - 0.001), (0.042, 0.008 if not f else 0.006, 0.008), w_head, "brow", shade=1.0)
        if f:
            P.box((sg * 0.037, ye + 0.011, ze + 0.0), (0.034, 0.004, 0.007), w_head, "brow", shade=1.0)
    # Mund
    ym = head_y(-0.52)
    zm = face_z(-0.52)
    P.box((0, ym, zm - 0.001), (0.050 if not f else 0.046, 0.009 if not f else 0.013, 0.008), w_head, "lip", shade=1.0)
    return P


def dome(P, wf, slot, off, edge_fn, rings_n=5, sides=14, top=0.99, rx_s=1.0, rz_s=1.0, y_s=1.0, shade=1.0, cz=0.0, cy=0.0):
    """Kuppel über dem Schädel; edge_fn(winkel) = Polarwinkel (Grad) des unteren Rands (0 = Scheitel, 90 = Äquator)."""
    rv = []
    apex = P.vert(Vector((0, head_y(1.0) + off * 1.2 * y_s + cy, HC.z + cz)), wf, slot, shade)
    for i in range(1, rings_n + 1):
        row = []
        for k in range(sides):
            th = (k + 0.5) * 2 * math.pi / sides
            phi_max = math.radians(edge_fn(th))
            v = math.cos(phi_max * i / rings_n)
            v = min(v, 0.985)
            rx, rz = head_r(v)
            x = (rx + off) * rx_s * math.sin(th)
            z = (rz + off) * rz_s * math.cos(th)
            y = head_y(v) + off * max(v, 0.0) * y_s + cy
            row.append(P.vert(Vector((x, y, HC.z + z + cz)), wf, slot, shade))
        rv.append(row)
    for k in range(sides):
        P.tri(apex, rv[0][(k + 1) % sides], rv[0][k], HC)
    for i in range(len(rv) - 1):
        for k in range(sides):
            P.quad(rv[i][k], rv[i + 1][k], rv[i + 1][(k + 1) % sides], rv[i][(k + 1) % sides], HC)
    return rv


def edge_const(deg):
    return lambda th: deg


def edge_hairline(back=105, side=88, front=62):
    """Haaransatz: vorn hoch (Stirn frei), an den Seiten über dem Ohr, hinten tief."""
    def f(th):
        c = math.cos(th)   # 1 = vorn (+z)
        s = abs(math.sin(th))
        base = side + (front - side) * max(c, 0.0) ** 1.5 + (back - side) * max(-c, 0.0) ** 1.2
        return base
    return f


def build_hair(style):
    P = Part("hair_" + style)
    wf = w_head
    if style == "crop":
        dome(P, wf, "hair", 0.007, edge_hairline(100, 80, 55), 4)
    elif style == "short":
        dome(P, wf, "hair", 0.014, edge_hairline(104, 86, 58), 5)
    elif style == "quiff":
        dome(P, wf, "hair", 0.016, edge_hairline(104, 86, 56), 5)
        P.box((0, head_y(0.88), HC.z + 0.075), (0.11, 0.045, 0.08), wf, "hair", shade=1.0, rot=None)
    elif style == "curly":
        dome(P, wf, "hair", 0.026, edge_hairline(100, 84, 58), 5, sides=14)
    elif style == "medium":
        dome(P, wf, "hair", 0.016, edge_hairline(118, 100, 60), 5)
        # Seiten bis zum Kinn: zwei Blenden
        back = [(Vector((0, head_y(-0.35), HC.z - 0.09)), Vector((0.098, 0, 0)), Vector((0, 0, 0.03))),
                (Vector((0, head_y(-0.85), HC.z - 0.085)), Vector((0.09, 0, 0)), Vector((0, 0, 0.025)))]
        P.loft(back, wf, "hair", sides=10, shade=0.95)
    elif style == "bob":
        dome(P, wf, "hair", 0.018, edge_hairline(122, 112, 60), 5)
        ring = [(Vector((0, head_y(-0.30), HC.z - 0.01)), Vector((0.118, 0, 0)), Vector((0, 0, 0.118))),
                (Vector((0, head_y(-0.80), HC.z - 0.02)), Vector((0.112, 0, 0)), Vector((0, 0, 0.108)))]
        P.loft(ring, wf, "hair", sides=14, shade=0.95)
    elif style == "long":
        dome(P, wf, "hair", 0.018, edge_hairline(112, 100, 58), 5)
        rings = [(Vector((0, 1.66, -0.07)), Vector((0.115, 0, 0)), Vector((0, 0, 0.05))),
                 (Vector((0, 1.50, -0.095)), Vector((0.120, 0, 0)), Vector((0, 0, 0.045))),
                 (Vector((0, 1.34, -0.115)), Vector((0.105, 0, 0)), Vector((0, 0, 0.04))),
                 (Vector((0, 1.28, -0.112)), Vector((0.085, 0, 0)), Vector((0, 0, 0.032)))]
        P.loft(rings, lambda p: chain_w(p.y, ["DEF-spine.003", "DEF-neck", "DEF-head"], [1.40, 1.52], 0.05), "hair", sides=8, cap1=True, shade=0.95)
        for sg in (1, -1):
            side = [(Vector((sg * 0.105, 1.66, 0.0)), Vector((0.016, 0, 0)), Vector((0, 0, 0.05))),
                    (Vector((sg * 0.108, 1.52, -0.04)), Vector((0.018, 0, 0)), Vector((0, 0, 0.05))),
                    (Vector((sg * 0.10, 1.40, -0.07)), Vector((0.016, 0, 0)), Vector((0, 0, 0.04)))]
            P.loft(side, lambda p: chain_w(p.y, ["DEF-spine.003", "DEF-neck", "DEF-head"], [1.40, 1.52], 0.05), "hair", sides=6, cap1=True, shade=0.95)
    elif style == "ponytail":
        dome(P, wf, "hair", 0.014, edge_hairline(108, 90, 58), 5)
        rings = [(Vector((0, 1.73, -0.12)), Vector((0.03, 0, 0)), Vector((0, 0, 0.03))),
                 (Vector((0, 1.62, -0.17)), Vector((0.03, 0, 0)), Vector((0, 0, 0.03))),
                 (Vector((0, 1.50, -0.18)), Vector((0.025, 0, 0)), Vector((0, 0, 0.025))),
                 (Vector((0, 1.43, -0.17)), Vector((0.012, 0, 0)), Vector((0, 0, 0.012)))]
        P.loft(rings, w_head, "hair", sides=6, cap1=True, shade=0.95)
    elif style == "bun":
        dome(P, wf, "hair", 0.014, edge_hairline(108, 90, 58), 5)
        P.loft([(Vector((0, 1.84, -0.07)), Vector((0.05, 0, 0)), Vector((0, 0, 0.05))),
                (Vector((0, 1.88, -0.07)), Vector((0.058, 0, 0)), Vector((0, 0, 0.058))),
                (Vector((0, 1.93, -0.07)), Vector((0.04, 0, 0)), Vector((0, 0, 0.04)))], wf, "hair", sides=8, cap0=True, cap1=True, shade=1.0)
    elif style == "afro":
        dome(P, wf, "hair", 0.055, edge_hairline(100, 88, 62), 6, sides=16, cy=0.012)
    return P


def build_hat(kind):
    P = Part("hat_" + kind)
    wf = w_head
    if kind == "cap":
        dome(P, wf, "hat", 0.022, edge_const(80), 5)
        # Schirm
        rings = [(Vector((0, head_y(0.42), HC.z + 0.105)), Vector((0.075, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.36), HC.z + 0.185)), Vector((0.06, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(rings, wf, "hat2", sides=4, cap0=True, cap1=True, shade=1.0)
        P.box((0, head_y(0.95), HC.z + 0.0), (0.012, 0.012, 0.012), wf, "hat2", shade=0.9)
    elif kind == "capback":
        dome(P, wf, "hat", 0.022, edge_const(82), 5)
        rings = [(Vector((0, head_y(0.38), HC.z - 0.10)), Vector((0.075, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.32), HC.z - 0.18)), Vector((0.06, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(rings, wf, "hat2", sides=4, cap0=True, cap1=True, shade=1.0)
    elif kind == "beanie":
        dome(P, wf, "hat", 0.026, edge_const(98), 5, top=1.02, y_s=1.0)
        rings = [(Vector((0, head_y(0.40), HC.z)), Vector((0.112, 0, 0)), Vector((0, 0, 0.125))),
                 (Vector((0, head_y(0.18), HC.z)), Vector((0.112, 0, 0)), Vector((0, 0, 0.125)))]
        P.loft(rings, wf, "hat2", sides=14, shade=0.92)
    elif kind == "flatcap":
        dome(P, wf, "hat", 0.028, edge_const(82), 5, rx_s=1.05, rz_s=1.1)
        rings = [(Vector((0, head_y(0.42), HC.z + 0.10)), Vector((0.07, 0, 0)), Vector((0, 0.004, 0))),
                 (Vector((0, head_y(0.38), HC.z + 0.16)), Vector((0.055, 0, 0)), Vector((0, 0.004, 0)))]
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
        rings = [(Vector((0, head_y(0.45), HC.z)), Vector((0.112, 0, 0)), Vector((0, 0, 0.122))),
                 (Vector((0, head_y(0.88), HC.z)), Vector((0.108, 0, 0)), Vector((0, 0, 0.118))),
                 (Vector((0, head_y(0.98), HC.z + 0.004)), Vector((0.126, 0, 0)), Vector((0, 0, 0.138)))]
        P.loft(rings, wf, "hat", sides=14, cap1=True, shade=1.0)
        band = [(Vector((0, head_y(0.40), HC.z)), Vector((0.114, 0, 0)), Vector((0, 0, 0.125))),
                (Vector((0, head_y(0.58), HC.z)), Vector((0.114, 0, 0)), Vector((0, 0, 0.125)))]
        P.loft(band, wf, "hat2", sides=14, shade=0.95)
        vis = [(Vector((0, head_y(0.52), HC.z + 0.115)), Vector((0.085, 0, 0)), Vector((0, 0.004, 0))),
               (Vector((0, head_y(0.46), HC.z + 0.185)), Vector((0.07, 0, 0)), Vector((0, 0.004, 0)))]
        P.loft(vis, wf, "hat2", sides=4, cap0=True, cap1=True, shade=0.95)
        P.box((0, head_y(0.70), HC.z + 0.125), (0.034, 0.034, 0.008), wf, "badge", shade=1.0)
    return P


def build_beard(kind):
    P = Part("beard_" + kind)
    wf = w_head
    if kind in ("stubble", "beard"):
        off = 0.004 if kind == "stubble" else 0.014
        slot = "stubble" if kind == "stubble" else "hair"
        rv = []
        vs = [-0.95, -0.80, -0.62, -0.42, -0.22]
        for v in vs:
            rx, rz = head_r(v)
            row = []
            for k in range(11):
                th = math.radians(-100 + k * 20)   # vorn und seitlich (von Ohr zu Ohr), hinten offen
                xx = (rx + off) * math.sin(th)
                zz = HC.z + (rz + off) * math.cos(th)
                yy = head_y(v)
                if kind == "beard" and v <= -0.8 and abs(math.sin(th)) < 0.5:
                    yy -= 0.012
                    zz += 0.012
                row.append(P.vert(Vector((xx, yy, zz)), wf, slot, 1.0))
            rv.append(row)
        for i in range(len(rv) - 1):
            for k in range(10):
                P.quad(rv[i][k], rv[i][k + 1], rv[i + 1][k + 1], rv[i + 1][k], HC)
        # oben Rand: Backenansatz bis zum Ohr
        if kind == "beard":
            P.box((0, head_y(-0.55), face_z(-0.55) + 0.006), (0.06, 0.012, 0.01), wf, "hair", shade=1.0)
    elif kind == "mustache":
        P.box((0, head_y(-0.37), face_z(-0.37) + 0.018), (0.07, 0.016, 0.014), wf, "hair", shade=1.0)
        for sg in (1, -1):
            P.box((sg * 0.034, head_y(-0.42), face_z(-0.42) + 0.012), (0.024, 0.014, 0.012), wf, "hair", shade=1.0)
    elif kind == "goatee":
        P.box((0, head_y(-0.37), face_z(-0.37) + 0.014), (0.05, 0.012, 0.012), wf, "hair", shade=1.0)
        P.box((0, head_y(-0.72), face_z(-0.72) + 0.012), (0.036, 0.05, 0.014), wf, "hair", shade=1.0)
    return P


def build_glasses(kind):
    P = Part("glasses_" + kind)
    wf = w_head
    ye = head_y(0.12)
    ze = face_z(0.12) + 0.014
    for sg in (1, -1):
        cx = sg * 0.037
        if kind == "shades":
            P.box((cx, ye, ze), (0.052, 0.040, 0.008), wf, "lens", shade=1.0)
        else:
            w, h = (0.046, 0.040) if kind == "square" else (0.042, 0.042)
            t = 0.005
            P.box((cx, ye + h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx, ye - h / 2, ze), (w + t, t, t), wf, "frame")
            P.box((cx + w / 2, ye, ze), (t, h, t), wf, "frame")
            P.box((cx - w / 2, ye, ze), (t, h, t), wf, "frame")
        # Bügel
        P.box((sg * 0.098, ye, ze - 0.05), (0.005, 0.005, 0.1), wf, "frame")
    P.box((0, ye + 0.008, ze), (0.02, 0.006, 0.006), wf, "frame")
    return P


# ---------------------------------------------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------------------------------------------


def main():
    parts = []
    for bname, params in BUILDS.items():
        B = dict(params)
        B["name"] = bname
        parts.append(build_body("body_" + bname, B))
        for kind in ("tee", "sweater", "hoodie", "bomber", "coat", "vest", "police"):
            parts.append(build_top(kind, B))
        for kind in ("jeans", "trousers", "joggers", "shorts", "skirt"):
            parts.append(build_bottom(kind, B))
    for kind in ("sneakers", "boots"):
        parts.append(build_shoes(kind))
    for sx in ("m", "f"):
        parts.append(build_head(sx))
    for st in ("crop", "short", "quiff", "curly", "medium", "bob", "long", "ponytail", "bun", "afro"):
        parts.append(build_hair(st))
    for k in ("cap", "capback", "beanie", "flatcap", "scarf", "police_cap"):
        parts.append(build_hat(k))
    for k in ("stubble", "beard", "mustache", "goatee"):
        parts.append(build_beard(k))
    for k in ("round", "square", "shades"):
        parts.append(build_glasses(k))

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
        blob += d["weights"].tobytes()
        blob += d["joints"].tobytes()
        # Farb-Platz und Schatten: Platz in der Roten, Schatten in der Grünen Farbe (0..255)
        col = np.zeros((n, 4), dtype=np.float32)
        col[:, 0] = d["slot"] / 255.0
        col[:, 1] = np.clip(d["shade"], 0, 1)
        col[:, 3] = 1.0
        blob += col.tobytes()
        blob += d["idx"].tobytes()
        index[P.name] = dict(off=off, v=n, t=t)
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, "parts.bin"), "wb").write(bytes(blob))
    json.dump(dict(bones=BONES, slots=SLOTS, parts=index), open(os.path.join(OUT, "parts.json"), "w"), indent=0)
    print("Teile:", len(parts), "Dreiecke gesamt:", total_tris, "Bytes:", len(blob))
    for n in ("body_m_norm", "top_hoodie_m_norm", "top_coat_f_norm", "bottom_jeans_m_norm", "shoes_boots", "head_m", "hair_long"):
        print(" ", n, index[n]["v"], "Punkte", index[n]["t"], "Dreiecke")


main()
