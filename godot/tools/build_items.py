#!/usr/bin/env python3
"""Formen der kleinen Gegenstände (Auftrag 58): Pistole, Messer, Bierflasche, Handy, Warentütchen als assets/items/gegenstaende.glb.
Die übrigen Waffen, Wurfdinge, Kasten, Geld und Tasche stehen in build_items_more.py.

  pip install bpy numpy          (Blender als Python-Paket)
  python3 godot/tools/build_items.py && godot --headless --path godot --import

Alle Maße in Metern, Achsen wie im Spiel (Waffen: Lauf und Klinge siehe weapon_models.gd, Ursprung = Mitte der Faust). Die groben Formen
für den Griff-Rechner bleiben die aus weapon_models.gd und hands.gd; die Modelle hier füllen dieselben Umrisse.

Je Ecke: COLOR = Farbton (sRGB) und Verdeckung (a), UV = Lage auf dem Stoff, UV2 = (Feld im Sammelbild, Abrieb der Kante 0..1).
Die Felder heißen wie in build_item_textures.py.
"""
import math
import os
import sys

import bpy  # muss vor bmesh und mathutils stehen
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb import Material, Node, Primitive, Writer  # noqa: E402
from build_item_textures import NAMES  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "items", "gegenstaende.glb")
L = {n: float(i) for i, n in enumerate(NAMES)}
SCALE = {"stahl": 0.11, "klinge": 0.06, "griff": 0.026, "kunststoff": 0.06, "holz": 0.07, "gummi": 0.05, "handyglas": 0.1, "harz": 0.05, "krume": 0.03, "bluete": 0.03,
         "rohholz": 0.16, "ziegel": 0.12, "stein": 0.10, "stoff": 0.075, "leder": 0.08}
RAY_LEN = 0.022


# --- Körper aus Blender ---

class Solid:
    """Ein Körper mit Fasen und Ausschnitten. `bevel` merkt sich die Fasenflächen (Material 1), daraus wird der Abrieb."""

    def __init__(self, bm, recalc=True):
        me = bpy.data.meshes.new("s")
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(bpy.data.materials.new("a"))
        me.materials.append(bpy.data.materials.new("b"))
        self.ob = bpy.data.objects.new("s", me)
        bpy.context.scene.collection.objects.link(self.ob)

    def _apply(self):
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(self.ob.evaluated_get(dg))
        self.ob.modifiers.clear()
        self.ob.data = me
        return self

    def cut(self, *others):
        for o in others:
            m = self.ob.modifiers.new("c", "BOOLEAN")
            m.operation = "DIFFERENCE"
            m.solver = "EXACT"
            m.object = o.ob
            self._apply()
            bpy.data.objects.remove(o.ob)
        return self

    def bevel(self, width, segs=2, angle=30.0):
        m = self.ob.modifiers.new("b", "BEVEL")
        m.width = width
        m.segments = segs
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(angle)
        m.material = 1
        m.use_clamp_overlap = True
        return self._apply()

    def move(self, mat):
        self.ob.data.transform(mat)
        return self


def plate(outline, x0, x1):
    """Umriss in der Y-Z-Ebene, zwischen x0 und x1 ausgezogen."""
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in outline]
    b = [bm.verts.new((x1, y, z)) for y, z in outline]
    n = len(outline)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    return Solid(bm)


def bar(section, z0, z1):
    """Querschnitt in X-Y, entlang Z ausgezogen."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y, z0)) for x, y in section]
    b = [bm.verts.new((x, y, z1)) for x, y in section]
    n = len(section)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    return Solid(bm)


def block(c, size, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c) @ (rot or Matrix.Identity(4)) @ Matrix.Diagonal((*size, 1.0)))
    return Solid(bm)


def rod(c, axis, r, length, segs=12, r2=None):
    bm = bmesh.new()
    turn = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(-math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[axis]
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=length, matrix=Matrix.Translation(c) @ turn)
    return Solid(bm)


def sweep(path, w, t, bevel=0.0012):
    """Band entlang eines Pfads in Y-Z: Breite w in X, Dicke t in der Ebene (Abzugsbügel, Abzug)."""
    pts = [Vector((0, y, z)) for y, z in path]
    left, right = [], []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        nrm = Vector((0, -d.z, d.y))
        tt = t[i] if isinstance(t, (list, tuple)) else t
        left.append(p + nrm * tt / 2)
        right.append(p - nrm * tt / 2)
    out = [(v.y, v.z) for v in left] + [(v.y, v.z) for v in right[::-1]]
    return plate(out, -w / 2, w / 2).bevel(bevel, 1, 50)


def rx(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


# --- Netze sammeln ---

class Net:
    """Dreiecke mit Normalen, Farbe, UV und Stoff; am Ende ein Primitive."""

    def __init__(self):
        self.p, self.n, self.c, self.u, self.m = [], [], [], [], []

    def add(self, solid, stoff, tint, wear=1.0, pick=None, smooth=38.0):
        """Körper übernehmen. `pick(mitte, normale) -> (stoff, tint) | None` färbt einzelne Flächen anders."""
        bm = bmesh.new()
        bm.from_mesh(solid.ob.data)
        bpy.data.objects.remove(solid.ob)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.normal_update()
        cosl = math.cos(math.radians(smooth))
        rub = {v: 1.0 if v.link_faces and all(f.material_index == 1 for f in v.link_faces) else 0.0 for v in bm.verts}
        single = not any(rub.values())
        for f in bm.faces:
            if f.calc_area() < 1e-12:
                continue
            fn = f.normal
            ps, ns, ws = [], [], []
            for v in f.verts:
                nn = Vector((0, 0, 0))
                for g in v.link_faces:
                    if g.normal.dot(fn) > cosl:
                        nn += g.normal * (g.calc_area() ** 0.5)
                ps.append(v.co.copy())
                ns.append(nn.normalized() if nn.length > 1e-9 else fn)
                ws.append((1.0 if single and f.material_index == 1 else rub[v]) * wear)
            s, t = stoff, tint
            if pick:
                got = pick(f.calc_center_median(), fn)
                if got:
                    s, t = got
            self.tri(ps, ns, t, s, ws)
        bm.free()
        return self

    def tri(self, ps, ns, tint, stoff, ws=(0, 0, 0), uv=None):
        n = sum((Vector(q) for q in ns), Vector((0, 0, 0)))
        a, b, c = (Vector(q) for q in ps)
        order = (0, 1, 2) if (b - a).cross(c - a).dot(n) >= 0 else (0, 2, 1)       # glTF: Vorderseite gegen den Uhrzeigersinn
        k = max(range(3), key=lambda i: abs(n[i]))
        sc = SCALE.get(stoff, 0.05)
        for i in order:
            q = ps[i]
            if uv is not None:
                w = uv[i]
            else:
                w = ((q[2] / sc, q[1] / sc), (q[0] / sc, q[2] / sc), (q[0] / sc, q[1] / sc))[k]
            col = tint[i] if isinstance(tint[0], (tuple, list)) else tint
            self.p.append(tuple(q))
            self.n.append(tuple(ns[i]))
            self.c.append((*col, 1.0))
            self.u.append(w)
            self.m.append((L[stoff], ws[i]))

    def lathe(self, prof, segs, stoff, tint, wear=0.0, wave=None, a0=0.0, a1=math.tau, uv=None, sharp=40.0):
        """Drehkörper um Y aus (y, r); `wave(k, i)` verschiebt den Radius, `uv(anteil, y)` legt das Bild."""
        rows = []
        for i, (y, r) in enumerate(prof):
            row = []
            for k in range(segs + 1):
                a = a0 + (a1 - a0) * k / segs
                rr = r + (wave(k % segs, i) if wave else 0.0)
                row.append(Vector((math.sin(a) * rr, y, math.cos(a) * rr)))
            rows.append(row)
        sl = []
        for i in range(len(prof) - 1):
            dy, dr = prof[i + 1][0] - prof[i][0], prof[i + 1][1] - prof[i][1]
            q = math.hypot(dy, dr) or 1.0
            sl.append((dy / q, -dr / q, q))
        cosl = math.cos(math.radians(sharp))

        def nrm(i, seg, k):
            """Normale am Ring i, gesehen vom Abschnitt seg."""
            r0, y0, _ = sl[seg]
            rr, yy = 0.0, 0.0
            for j in (i - 1, i):
                if 0 <= j < len(sl) and sl[j][0] * r0 + sl[j][1] * y0 > cosl:
                    rr += sl[j][0]
                    yy += sl[j][1]
            a = a0 + (a1 - a0) * k / segs
            return Vector((math.sin(a) * rr, yy, math.cos(a) * rr)).normalized()

        for i in range(len(prof) - 1):
            for k in range(segs):
                q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]
                pts = [rows[a][b] for a, b in q]
                ns = [nrm(a, i, b) for a, b in q]
                us = [uv(b / segs, prof[a][0]) for a, b in q] if uv else None
                tc = tint[i] if isinstance(tint[0], (tuple, list)) else tint
                for t in ((0, 1, 2), (0, 2, 3)):
                    if (pts[t[1]] - pts[t[0]]).cross(pts[t[2]] - pts[t[0]]).length < 1e-12:
                        continue
                    self.tri([pts[j] for j in t], [ns[j] for j in t], tc, stoff, [wear] * 3, [us[j] for j in t] if us else None)
        return self

    def arrays(self):
        return np.array(self.p, np.float32), np.array(self.n, np.float32), np.array(self.c, np.float32), np.array(self.u, np.float32), np.array(self.m, np.float32)

    def count(self):
        return len(self.p) // 3


def bake_ao(nets, offsets=None, strength=0.75):
    """Verdeckung je Ecke: Strahlen über der Halbkugel gegen alle Netze zusammen (Teile am Platz `offsets`)."""
    offsets = offsets or [(0, 0, 0)] * len(nets)
    vs = [Vector(p) + Vector(o) for n, o in zip(nets, offsets) for p in n.p]
    tree = BVHTree.FromPolygons(vs, [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    dirs = []
    for i in range(40):
        z = 1 - (i + 0.5) / 40
        a = i * 2.399963
        r = math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    cache = {}
    for n, o in zip(nets, offsets):
        for i, (p, nn) in enumerate(zip(n.p, n.n)):
            key = tuple(round(v, 5) for v in (*p, *nn, *o))
            if key not in cache:
                nv = Vector(nn)
                q = nv.to_track_quat("Z", "Y")
                start = Vector(p) + Vector(o) + nv * 0.0004
                hit = 0.0
                for d in dirs:
                    h = tree.ray_cast(start, q @ d, RAY_LEN)
                    if h[0] is not None:
                        hit += (1 - h[3] / RAY_LEN) * d.z
                cache[key] = 1 - strength * min(hit / sum(d.z for d in dirs) * 1.6, 1.0)
            n.c[i] = (*n.c[i][:3], cache[key])


# --- Pistole ---

BLUED = (0.20, 0.21, 0.235)
STEEL = (0.62, 0.63, 0.65)
DARK = (0.10, 0.10, 0.11)
POLY = (0.135, 0.135, 0.145)
PANEL = (0.17, 0.165, 0.165)
BORE = (0.015, 0.015, 0.018)
WHITE = (0.92, 0.92, 0.84)
BRASS = (0.78, 0.58, 0.28)


def tube_end(net, y, z, r, length, segs, stoff="klinge", tint=STEEL):
    """Laufende mit Loch, Achse Z, Mündung bei z."""
    a = Net()
    a.lathe([(-length, r), (-0.0008, r), (0.0, r - 0.0008), (0.0, r * 0.66), (-0.006, r * 0.62)], segs, stoff, [tint, tint, tint, BORE], wear=0.0)
    for i in range(0, len(a.p), 3):
        ps = [Vector((p[0], y + p[2], z - p[1])) for p in a.p[i:i + 3]]
        ns = [Vector((p[0], p[2], -p[1])) for p in a.n[i:i + 3]]
        net.tri(ps, ns, a.c[i][:3], stoff, [0.0] * 3)
    rod_cap = [Vector((math.cos(t) * r * 0.62, y + math.sin(t) * r * 0.62, z + 0.005)) for t in np.linspace(0, math.tau, segs, endpoint=False)]
    for i in range(1, segs - 1):
        net.tri([rod_cap[0], rod_cap[i], rod_cap[i + 1]], [Vector((0, 0, -1))] * 3, BORE, "gummi")


def pistole(fine):
    """Körper, Schlitten (Ursprung bei y = 0,077) und Magazin. `fine` = Fassung in der Hand, sonst die einfache für Beamte."""
    segs = 2 if fine else 1
    tilt = rx(-15.0)
    body = Net()
    grip = [(0.049, -0.0215), (0.036, -0.0205), (0.022, -0.0222), (0.006, -0.0214), (-0.010, -0.0224), (-0.028, -0.0214), (-0.0478, -0.0228),
            (-0.049, 0.0222), (-0.030, 0.0212), (-0.008, 0.0228), (0.012, 0.0222), (0.030, 0.0190), (0.049, 0.0205)]
    if not fine:
        grip = [grip[i] for i in (0, 2, 6, 7, 9, 12)]
    body.add(plate(grip, -0.0152, 0.0152).bevel(0.0062, segs, 40).move(tilt), "kunststoff", POLY, 0.25)
    if fine:
        panel = [(0.029, -0.0135), (0.020, -0.0162), (-0.038, -0.0155), (-0.043, -0.010), (-0.043, 0.012), (-0.036, 0.0158), (0.004, 0.0165), (0.021, 0.0125), (0.029, 0.004)]
        body.add(plate(panel, -0.0164, 0.0164).bevel(0.0007, 1, 40).move(tilt), "griff", PANEL, 0.2)
        for y0, y1, zz in ((-0.040, 0.026, -0.0222),):                       # Riffelung vorn
            body.add(block((0, (y0 + y1) / 2, zz), (0.0165, y1 - y0, 0.0016)).bevel(0.0005, 1).move(tilt), "griff", PANEL, 0.2)
    frame = block((0, 0.0518, -0.052), (0.0262, 0.0195, 0.152))
    if fine:
        for z in (-0.121, -0.111, -0.101):                                   # Schiene unter dem Lauf
            frame.cut(block((0, 0.0415, z), (0.03, 0.0045, 0.0046)))
    body.add(frame.bevel(0.0021, segs, 40), "kunststoff", POLY, 0.45)
    guard = [(0.047, -0.0845), (0.036, -0.0838), (0.0255, -0.0795), (0.0198, -0.0705), (0.0185, -0.056), (0.0190, -0.041), (0.0225, -0.0295), (0.030, -0.0225)]
    body.add(sweep(guard if fine else guard[::2] + guard[-1:], 0.0098, 0.0052), "kunststoff", POLY, 0.5)
    trig = [(0.0455, -0.0478), (0.038, -0.0502), (0.0305, -0.0505), (0.0235, -0.0545)]
    body.add(sweep(trig, 0.0066, [0.0068, 0.0056, 0.0046, 0.0034], 0.0009), "stahl", (0.36, 0.36, 0.38), 1.0)
    # Hahn, Schlittenfang, Zerlegehebel, Magazinhalter, Stifte
    body.add(plate([(0.050, 0.020), (0.064, 0.0215), (0.0665, 0.0275), (0.0615, 0.0305), (0.050, 0.0285)], -0.0045, 0.0045).bevel(0.001, 1), "stahl", BLUED, 1.0)
    if fine:
        body.add(plate([(0.0585, -0.034), (0.0600, -0.012), (0.0560, -0.006), (0.0545, -0.013), (0.0535, -0.036)], -0.0148, -0.0128).bevel(0.0005, 1), "stahl", BLUED, 1.0)
        body.add(rod((-0.0136, 0.0515, -0.0705), "x", 0.0042, 0.0026, 12).bevel(0.0005, 1), "stahl", BLUED, 1.0)
        body.add(rod((-0.0148, 0.0345, -0.0145), "x", 0.0044, 0.0032, 12).bevel(0.0006, 1), "stahl", BLUED, 1.0)
        for z, y in ((-0.042, 0.0508), (0.0085, 0.0508)):
            body.add(rod((0, y, z), "x", 0.0018, 0.0268, 8), "klinge", (0.4, 0.4, 0.42), 0.0)

    # Schlitten: Querschnitt mit schrägen Schultern, vorn verjüngt
    sl = Net()
    sec = [(-0.0145, -0.0148), (0.0145, -0.0148), (0.0145, 0.0062), (0.0098, 0.0166), (-0.0098, 0.0166), (-0.0145, 0.0062)]
    s = bar(sec, -0.1575, 0.0272)
    if fine:
        for sx in (-1, 1):                                                  # Nase läuft schmal zu
            s.cut(block((sx * 0.0205, 0.0, -0.1585), (0.0135, 0.05, 0.022), Matrix.Rotation(sx * math.radians(-9), 4, "Y")))
        s.cut(block((0.0125, 0.0125, -0.0455), (0.0145, 0.0165, 0.0475)))     # Auswurffenster
    s.bevel(0.0014, segs, 25)
    if fine:
        slant = rx(-14.0)
        for i in range(7):                                                  # Griffrillen hinten und vorn, schräg
            for sx in (-1, 1):
                s.cut(block((sx * 0.0150, -0.0035, 0.0205 - i * 0.0050), (0.0022, 0.0205, 0.0021), slant))
        for i in range(4):
            for sx in (-1, 1):
                s.cut(block((sx * 0.0150, -0.0035, -0.1210 - i * 0.0050), (0.0022, 0.0205, 0.0021), slant))
    sl.add(s, "stahl", BLUED, 1.0, smooth=30)
    if fine:
        sl.add(block((0.0045, 0.0068, -0.0455), (0.0145, 0.0175, 0.0462)).bevel(0.0014, 1), "klinge", (0.56, 0.57, 0.6), 1.0)     # Patronenlager
        sl.add(plate([(0.0045, -0.0175), (0.0075, -0.0175), (0.0075, 0.0010), (0.0045, 0.0010)], 0.0138, 0.0151).bevel(0.0004, 1), "stahl", (0.3, 0.3, 0.32), 1.0)
        sl.add(rod((0, -0.0108, -0.1575), "z", 0.0036, 0.004, 10), "stahl", (0.34, 0.34, 0.36), 1.0)
    tube_end(sl, -0.0020, -0.1736, 0.0074, 0.020, 14 if fine else 8)
    rear = plate([(0.0160, 0.0165), (0.0225, 0.0195), (0.0225, 0.0275), (0.0160, 0.0290)], -0.0125, 0.0125)
    rear.cut(block((0, 0.0215, 0.022), (0.0062, 0.0075, 0.03)))
    sl.add(rear.bevel(0.0005, 1), "stahl", DARK, 1.0)
    sl.add(plate([(0.0160, -0.1490), (0.0228, -0.1470), (0.0228, -0.1430), (0.0160, -0.1395)], -0.0022, 0.0022).bevel(0.0004, 1), "stahl", DARK, 1.0)
    if fine:
        for x, y, z in ((-0.0078, 0.0195, 0.02815), (0.0078, 0.0195, 0.02815), (0, 0.0203, -0.1420)):
            sl.add(rod((x, y, z), "z", 0.00135, 0.0011, 8), "gummi", WHITE, 0.0)

    mag = Net()
    mag.add(block((0, -0.013, 0), (0.0232, 0.082, 0.0342)).bevel(0.003, 1).move(tilt), "stahl", (0.26, 0.265, 0.28), 1.0)
    base = [(-0.0545, -0.0212), (-0.0535, 0.0270), (-0.0605, 0.0285), (-0.0640, 0.0245), (-0.0632, -0.0195), (-0.0600, -0.0225)]
    mag.add(plate(base, -0.0166, 0.0166).bevel(0.0018, segs, 30).move(tilt), "kunststoff", POLY, 0.6)
    if fine:
        mag.add(rod(tuple(tilt @ Vector((0, 0.0285, -0.002))), "z", 0.0042, 0.026, 8, 0.0042).move(Matrix.Identity(4)), "klinge", BRASS, 0.0)
    nets = [body, sl, mag]
    bake_ao(nets, [(0, 0, 0), (0, 0.077, 0), (0, 0, 0)])
    return nets


# --- Messer ---

def messer():
    n = Net()
    # Klinge: Rücken, flache Seite, Hohlschliff, Schneide. Stationen entlang Y: (y, Rücken z, Schneide z, halbe Dicke am Rücken)
    st = [(0.084, 0.0078, -0.0128, 0.0019), (0.0925, 0.0078, -0.0130, 0.0019), (0.0955, 0.0078, -0.0165, 0.0019), (0.125, 0.0078, -0.0176, 0.0019), (0.160, 0.0077, -0.0183, 0.0018),
          (0.190, 0.0074, -0.0181, 0.0017), (0.215, 0.0066, -0.0171, 0.0015), (0.235, 0.0052, -0.0152, 0.0013), (0.250, 0.0034, -0.0123, 0.0010), (0.261, 0.0014, -0.0085, 0.0007), (0.268, -0.0012, -0.0032, 0.0003)]
    rows = []
    for i, (y, zs, ze, t) in enumerate(st):
        blunt = i < 2
        zg = zs + (ze - zs) * 0.40
        zb = ze + (0.0022 if i < len(st) - 1 else 0.0004)
        rows.append([(t * 0.55, zs), (t, zs - 0.0009 * min(t / 0.0015, 1)), (t, zg), (t if blunt else 0.00075 * min(t / 0.0013, 1), zb), (t if blunt else 0.0, ze)])
    tone = [(0.52, 0.53, 0.55), (0.40, 0.41, 0.43), (0.66, 0.67, 0.69), (0.95, 0.96, 0.98)]
    for sx in (-1, 1):
        pts = [[Vector((sx * x, st[i][0], z)) for x, z in r] for i, r in enumerate(rows)]
        for b in range(4):
            ns = []
            for i in range(len(st)):                                       # Normale je Band, entlang der Klinge weich
                lo, hi = max(i - 1, 0), min(i + 1, len(st) - 1)
                along = pts[hi][b] - pts[lo][b]
                across = pts[i][b + 1] - pts[i][b]
                m = along.cross(across)
                m = m.normalized() if m.length > 1e-12 else Vector((sx, 0, 0))
                ns.append(m if m.x * sx >= 0 else -m)
            for i in range(len(st) - 1):
                q = [pts[i][b], pts[i][b + 1], pts[i + 1][b + 1], pts[i + 1][b]]
                m = [ns[i], ns[i], ns[i + 1], ns[i + 1]]
                w = 1.0 if b == 3 and i >= 2 else 0.0
                for t in ((0, 1, 2), (0, 2, 3)):
                    if (q[t[1]] - q[t[0]]).cross(q[t[2]] - q[t[0]]).length > 1e-13:
                        n.tri([q[j] for j in t], [m[j] for j in t], tone[b] if i >= 2 or b < 3 else tone[1], "klinge", [w] * 3)
    for i in range(len(st) - 1):                                           # Rücken
        a, b = rows[i][0], rows[i + 1][0]
        q = [Vector((-a[0], st[i][0], a[1])), Vector((a[0], st[i][0], a[1])), Vector((b[0], st[i + 1][0], b[1])), Vector((-b[0], st[i + 1][0], b[1]))]
        for t in ((0, 1, 2), (0, 2, 3)):
            n.tri([q[j] for j in t], [Vector((0, 0.1, 1)).normalized()] * 3, tone[0], "klinge", [0.3] * 3)
    # Griff: Erl aus Stahl zwischen zwei Schalen aus Nussholz, Backen und Nieten
    out = [(0.0765, 0.0112), (0.050, 0.0118), (0.020, 0.0128), (-0.015, 0.0120), (-0.040, 0.0132), (-0.0515, 0.0118), (-0.0535, -0.0020), (-0.0500, -0.0130), (-0.034, -0.0128),
           (-0.008, -0.0112), (0.022, -0.0136), (0.050, -0.0118), (0.0765, -0.0130)]
    n.add(plate([(y, z * 1.01) for y, z in out], -0.0017, 0.0017), "klinge", (0.5, 0.5, 0.52), 0.0)
    for sx in (-1, 1):
        a, b = sorted((sx * 0.0014, sx * 0.0112))
        s = plate(out, a, b)
        m = s.ob.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.material, m.limit_method, m.offset_type = 0.0050, 3, 1, "WEIGHT", "OFFSET"
        me = s.ob.data
        at = me.attributes.new("bevel_weight_edge", "FLOAT", "EDGE")
        for e in me.edges:                                                 # nur die äußere Kante runden, innen liegt der Erl
            v = [me.vertices[i].co.x for i in e.vertices]
            at.data[e.index].value = 1.0 if all(abs(x) > 0.01 for x in v) else 0.0
        s._apply()
        n.add(s, "holz", (0.40, 0.235, 0.135), 0.35, smooth=50)
    n.add(plate([(0.0755, 0.0130), (0.0850, 0.0118), (0.0850, -0.0150), (0.0755, -0.0165)], -0.0080, 0.0080).bevel(0.0022, 2), "stahl", (0.50, 0.50, 0.52), 1.0)
    for y in (-0.034, 0.012, 0.056):
        n.add(rod((0, y, -0.0002), "x", 0.0031, 0.0230, 8).bevel(0.0005, 1), "klinge", BRASS, 0.0)
    bake_ao([n], strength=0.7)
    return n


# --- Bierflasche ---

GLASS = [(0.0035, 0.0), (0.0015, 0.024), (0.0, 0.031), (0.0022, 0.0348), (0.007, 0.036), (0.080, 0.036), (0.151, 0.036), (0.163, 0.0350), (0.175, 0.0312), (0.186, 0.0252), (0.197, 0.0190),
         (0.207, 0.0149), (0.217, 0.0134), (0.2375, 0.0129), (0.2390, 0.0146), (0.2450, 0.0146), (0.2470, 0.0130), (0.2520, 0.0126)]


def flasche():
    glas = Net()
    glas.lathe(GLASS, 22, "fingerabdruck", (1.0, 1.0, 1.0), uv=lambda f, y: (f * 2.0, y / 0.113), sharp=60)
    pap = Net()
    r = 0.0364
    h = 0.076
    half = h / r / 2
    pap.lathe([(0.046, r), (0.046 + h, r)], 9, "etikett", (1, 1, 1), a0=-half, a1=half, uv=lambda f, y: (0.004 + f * 0.992, 1 - (0.004 + (y - 0.046) / h * 0.992)))
    hb = 0.042
    half = hb * 2 / r / 2
    pap.lathe([(0.064, r), (0.064 + hb, r)], 9, "rueckseite", (1, 1, 1), a0=math.pi - half, a1=math.pi + half, uv=lambda f, y: (0.004 + f * 0.992, 0.996 - (y - 0.064) / hb * 0.49))
    pap.lathe([(0.2155, 0.0141), (0.2360, 0.0135)], 14, "rueckseite", (1, 1, 1), uv=lambda f, y: (f, 0.375 - (y - 0.2155) / 0.0205 * 0.25))
    # Kronkorken: 21 Zacken, Deckel leicht gewölbt
    teeth = 21

    def wave(k, i):
        return (0.0011 if k % 2 == 0 else -0.0004) * (1.0, 0.7, 0.0, 0.0, 0.0)[i]
    pap.lathe([(0.2455, 0.0152), (0.2495, 0.0150), (0.2550, 0.0143), (0.2565, 0.0128)], teeth * 2, "stahl", [(0.80, 0.62, 0.28)] * 3, wear=0.0, wave=wave, sharp=70)
    pap.lathe([(0.2565, 0.0128), (0.2574, 0.0)], 14, "kronkorken", (1, 1, 1), sharp=80,
              uv=lambda f, y: (0.5, 0.5) if y > 0.257 else (0.5 + math.sin(f * math.tau) * 0.46, 0.5 + math.cos(f * math.tau) * 0.46))
    bake_ao([glas, pap], strength=0.5)
    for i in range(len(glas.c)):
        glas.c[i] = (1, 1, 1, 1)
    # Von weitem: ein undurchsichtiger Körper. Rot-Kanal > 0,99 = hier färbt das Spiel das Glas (Sorte der Flasche)
    fern = Net()
    g = (1.0, 1.0, 1.0)
    fern.lathe([(0.0, 0.0), (0.0, 0.034), (0.046, 0.036), (0.046, 0.0364), (0.122, 0.0364), (0.122, 0.036), (0.153, 0.036), (0.186, 0.0252), (0.212, 0.0136), (0.244, 0.0132)], 8, "gummi",
               [g, g, g, (0.90, 0.84, 0.70), g, g, g, g, (0.60, 0.12, 0.11)], sharp=50)
    fern.lathe([(0.244, 0.0155), (0.2565, 0.0138), (0.2570, 0.0)], 8, "gummi", (0.72, 0.55, 0.25))
    return glas, pap, fern


# --- Handy ---

def rounded(w, h, r, segs):
    """Rechteck mit runden Ecken (Breite w, Höhe h) gegen den Uhrzeigersinn."""
    out = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(segs + 1):
            a = math.radians(a0 + 90 * i / segs)
            out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return out


def handy(fine):
    """X quer, Y hoch, der Bildschirm schaut nach +Z. Maße wie HandsBalance.PHONE_SIZE (0,09 x 0,19 x 0,011)."""
    w, h, t = 0.09, 0.19, 0.011
    n = Net()
    seg = 5 if fine else 2
    frame = (0.42, 0.40, 0.385)
    black = (0.028, 0.029, 0.034)
    back = (0.105, 0.145, 0.165)
    # Rahmen: Ringe von hinten nach vorn (Einzug, z), dahinter und davor Glas
    prof = [(0.0022, -0.0055), (0.0005, -0.0045), (0.0, -0.0030), (0.0, 0.0030), (0.0005, 0.0045), (0.0022, 0.0055)] if fine else [(0.001, -0.0055), (0.001, 0.0055)]
    rings = [[Vector((x, y, z)) for x, y in rounded(w - 2 * e, h - 2 * e, 0.0135 - e, seg)] for e, z in prof]
    cnt = len(rings[0])
    outn = []
    for i in range(cnt):
        a, b = rings[0][i - 1], rings[0][(i + 1) % cnt]
        d = (b - a).normalized()
        outn.append(Vector((d.y, -d.x, 0)))
    tilt = [-0.75, -0.45, -0.12, 0.12, 0.45, 0.75] if fine else [-0.2, 0.2]
    for j in range(len(rings) - 1):
        for i in range(cnt):
            k = (i + 1) % cnt
            q = [rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]]
            m = [(outn[i] + Vector((0, 0, tilt[j]))).normalized(), (outn[k] + Vector((0, 0, tilt[j]))).normalized(),
                 (outn[k] + Vector((0, 0, tilt[j + 1]))).normalized(), (outn[i] + Vector((0, 0, tilt[j + 1]))).normalized()]
            glass = fine and j in (0, 4)
            col = (black if j == 4 else back) if glass else frame
            for tr in ((0, 1, 2), (0, 2, 3)):
                n.tri([q[x] for x in tr], [m[x] for x in tr], col, "handyglas" if glass else ("klinge" if fine else "gummi"), (0, 0, 0))
    for ring, z, col in ((rings[0], -1, back), (rings[-1], 1, black)):
        c = Vector((0, 0, ring[0].z))
        for i in range(cnt):
            n.tri([c, ring[i], ring[(i + 1) % cnt]], [Vector((0, 0, z))] * 3, col, "handyglas" if fine else "gummi")
    if not fine:
        return n
    # Tasten rechts, Trennfugen der Antenne
    for y, hh in ((0.036, 0.020), (0.005, 0.011)):
        n.add(block((0.0452, y, 0), (0.0012, hh, 0.0034)).bevel(0.0005, 1), "klinge", (0.50, 0.48, 0.46), 0.0)
    n.add(block((-0.0452, 0.03, 0), (0.0012, 0.026, 0.0034)).bevel(0.0005, 1), "klinge", (0.50, 0.48, 0.46), 0.0)
    for x, y in ((-0.04476, -0.055), (0.04476, -0.055)):
        n.add(block((x, y, 0), (0.0006, 0.0012, 0.0084)), "gummi", (0.16, 0.16, 0.17), 0.0)
    # Hörschlitz vorn
    n.add(block((0, 0.0905, 0.0055), (0.014, 0.0011, 0.0003)), "gummi", (0.10, 0.10, 0.11), 0.0)
    # Kamerainsel hinten (von hinten gesehen links oben) mit drei Linsen und Blitz
    cx, cy = 0.0216, 0.0684
    bm = bmesh.new()
    pts = rounded(0.036, 0.038, 0.009, 4)
    a = [bm.verts.new((cx + x, cy + y, -0.0053)) for x, y in pts]
    b = [bm.verts.new((cx + x, cy + y, -0.0071)) for x, y in pts]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(len(pts)):
        k = (i + 1) % len(pts)
        bm.faces.new((a[i], a[k], b[k], b[i]))
    n.add(Solid(bm).bevel(0.0005, 1, 50), "handyglas", (0.13, 0.17, 0.19), 0.0, pick=lambda c, f: ("klinge", frame) if abs(f.z) < 0.5 else None)
    for x, y in ((0.0082, 0.0086), (0.0082, -0.0086), (-0.0082, 0.0)):
        n.add(rod((cx + x, cy + y, -0.0078), "z", 0.0069, 0.0018, 14).bevel(0.0005, 1, 50), "klinge", (0.55, 0.53, 0.50), 0.0,
              pick=lambda c, f: ("handyglas", (0.02, 0.022, 0.03)) if f.z < -0.9 else None)
        n.add(rod((cx + x, cy + y, -0.00885), "z", 0.0030, 0.0004, 10), "handyglas", (0.10, 0.13, 0.26), 0.0)
    n.add(rod((cx - 0.0090, cy + 0.0125, -0.0072), "z", 0.0020, 0.0004, 8), "gummi", (0.86, 0.80, 0.62), 0.0)
    bake_ao([n], strength=0.4)
    return n


def schirm():
    """Bildschirm: ein Rechteck mit runden Ecken knapp vor dem Glas."""
    n = Net()
    w, h = 0.083, 0.181
    pts = rounded(w, h, 0.0100, 4)
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        ps = [Vector((0, 0, 0)), Vector((*a, 0)), Vector((*b, 0))]
        n.tri(ps, [Vector((0, 0, 1))] * 3, (1, 1, 1), "bildschirm", uv=[uv_schirm(q, w, h) for q in ps])
    return n




def uv_schirm(q, w, h):
    return (0.004 + (q.x / w + 0.5) * 0.992, 0.996 - (q.y / h + 0.5) * 0.992)


# --- Warentütchen ---

BAG_W, BAG_H = 0.058, 0.070


def kissen(u, v, seed=0.0):
    """Dicke der Folie (halbe) an Stelle u, v (je -1..1): unten bauchig, oben flach am Verschluss, zerknittert."""
    full = max(0.0, 1 - abs(u) ** 2.6) ** 0.6 * max(0.0, 1 - max(0.0, -(v + 0.15) / 0.85) ** 3.0) ** 0.6
    top = 1.0 if v < 0.1 else max(0.0, 1 - ((v - 0.1) / 0.72)) ** 0.8 if v < 0.82 else 0.0
    fold = 0.0009 * (math.sin(u * 7.3 + v * 5.1 + seed) + math.sin(u * 3.1 - v * 9.7 + seed * 2.0) + 0.7 * math.sin(u * 12.0 + v * 2.0 - seed))
    return 0.0007 + full * top * (0.0088 + fold)


def folie():
    n = Net()
    nx, ny = 9, 11
    for side in (1, -1):
        grid = []
        for j in range(ny + 1):
            row = []
            v = -1 + 2 * j / ny
            for i in range(nx + 1):
                u = -1 + 2 * i / nx
                wob = 1 + 0.012 * math.sin(v * 9.0 + 1.0) * abs(u)
                z = kissen(u, v, 0.0 if side > 0 else 2.2) if abs(u) < 0.999 and j > 0 else 0.0003
                row.append(Vector((u * BAG_W / 2 * wob, v * BAG_H / 2, z * side)))
            grid.append(row)

        def nrm(i, j):
            a = grid[j][min(i + 1, nx)] - grid[j][max(i - 1, 0)]
            b = grid[min(j + 1, ny)][i] - grid[max(j - 1, 0)][i]
            q = a.cross(b).normalized()
            return q if q.z * side > 0 else -q
        for j in range(ny):
            for i in range(nx):
                ids = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                turn = (i + j) % 2
                for tr in (((0, 1, 2), (0, 2, 3)) if turn else ((0, 1, 3), (1, 2, 3))):
                    ps = [grid[ids[t][1]][ids[t][0]] for t in tr]
                    ns = [nrm(*ids[t]) for t in tr]
                    n.tri(ps, ns, (1, 1, 1), "folie", uv=None)
    return n


def verschluss():
    """Druckverschluss: zwei Leisten, vorn mit rotem Streifen (undurchsichtig)."""
    n = Net()
    for y, h, col in ((0.0262, 0.0022, (0.80, 0.13, 0.12)), (0.0298, 0.0014, (0.88, 0.89, 0.88))):
        n.add(block((0, y, 0), (BAG_W - 0.0012, h, 0.0032)).bevel(0.0005, 1), "gummi", col, 0.0)
    return n


def inhalt(art):
    """Ware im Tütchen; das Spiel färbt sie je Sorte. Blüten, eine gepresste Platte oder lose Krümel."""
    n = Net()
    r = np.random.default_rng({"bluete": 3, "harz": 5, "krume": 7}[art])
    if art == "harz":
        s = block((0.001, -0.012, 0), (0.036, 0.030, 0.0100), Matrix.Rotation(math.radians(7), 4, "Z")).bevel(0.0014, 2)
        n.add(s, "harz", (0.62, 0.60, 0.58), 0.0)
        for x, y in ((-0.019, -0.029), (0.016, -0.0305), (0.006, -0.0310)):
            n.add(block((x, y, 0.001), (0.004, 0.003, 0.004), Matrix.Rotation(float(r.random()) * 3, 4, "Z")).bevel(0.0008, 1), "harz", (0.56, 0.54, 0.52), 0.0)
    elif art == "krume":
        # Haufen: ein flacher Berg, der die untere Hälfte füllt, mit unruhiger Oberfläche
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
        for v in bm.verts:
            c = v.co
            x, y = c.x * 0.0245, -0.0165 + c.y * (0.0165 if c.y < 0 else 0.0150 + 0.004 * math.sin(c.x * 5 + 1))
            z = c.z * 0.0062
            j = r.normal(0, 0.00055, 3)
            v.co = Vector((x + j[0], y + j[1], z + j[2]))
        n.add(Solid(bm, False), "krume", (0.66, 0.66, 0.64), 0.0, smooth=25)
    else:
        # drei Blüten aus gestauchten, höckrigen Kugeln
        for cx, cy, sx, sy, sz, a in ((-0.0100, -0.0170, 0.0125, 0.0145, 0.0072, 0.4), (0.0122, -0.0195, 0.0112, 0.0125, 0.0070, -0.5), (0.0030, 0.0010, 0.0120, 0.0105, 0.0060, 1.1)):
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
            ph = r.random(3) * 6.28
            for v in bm.verts:
                c = v.co.copy()
                bump = 1 + 0.13 * math.sin(c.x * 6 + ph[0]) * math.sin(c.y * 7 + ph[1]) + 0.10 * math.sin(c.z * 8 + c.y * 5 + ph[2]) + float(r.normal(0, 0.035))
                x, y = c.x * sx * bump, c.y * sy * bump
                v.co = Vector((cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a), c.z * sz * bump))
            n.add(Solid(bm, False), "bluete", (0.66, 0.66, 0.65), 0.0, smooth=30)
    bake_ao([n], strength=0.6)
    return n


def prim(net):
    p, n, c, u, m = net.arrays()
    # gleiche Ecken zusammenlegen
    key = np.round(np.hstack([p * 1e5, n * 200, c * 250, u * 2000, m * 200])).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return Primitive(Material("gegenstand"), p[first], inv.reshape(-1), n[first], c[first], u[first], m[first])


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    nets = {}
    for tag, fine in (("", True), ("_fern", False)):
        for name, net in zip(("koerper", "schlitten", "magazin"), pistole(fine)):
            nets["pistole_%s%s" % (name, tag)] = net
    nets["messer"] = messer()
    nets["flasche_glas"], nets["flasche_papier"], nets["flasche_fern"] = flasche()
    nets["handy"], nets["handy_fern"], nets["handy_schirm"] = handy(True), handy(False), schirm()
    nets["tuete_folie"], nets["tuete_verschluss"] = folie(), verschluss()
    for art in ("bluete", "harz", "krume"):
        nets["ware_" + art] = inhalt(art)
    from build_items_more import more                                      # erst hier: die Datei holt sich die Helfer von oben
    more(nets)
    w = Writer()
    nodes = []
    for name, net in nets.items():
        nodes.append(Node(name, [prim(net)]))
        p = np.array(net.p)
        print("%-24s %5d Dreiecke, %5d Ecken   %s bis %s" % (name, net.count(), len(nodes[-1].mesh[0].position), p.min(axis=0).round(4), p.max(axis=0).round(4)))
    w.write(OUT, nodes)
    print(OUT, os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main()
