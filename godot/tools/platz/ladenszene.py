"""Szenenbaukasten für Cycles (Auftrag 68): Ladenmodelle des Spiels (assets/shops/*.glb) und Poly-Haven-Modelle in einen Raum stellen.
Koordinaten wie in Godot: x rechts, y oben, z zur Straße; die Scheibe liegt bei z = 0. Braucht das Python-Paket `bpy` (Blender 5.3)."""
import json
import math
import os
import random
import struct

import bpy
import numpy as np
from mathutils import Matrix, Vector

GODOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SHOPS = os.path.join(GODOT, "assets", "shops")
SOURCES = {"essen": (4, 4), "handel": (4, 6), "dienste": (4, 2), "gastro": (4, 3)}
# Godot (x, y, z) -> Blender (x, -z, y)
AXES = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def lin(c):
    c = np.asarray(c, np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


class Stage:
    def __init__(self, cache, work):
        self.cache, self.work = cache, work
        self.docs, self.meshes, self.mats, self.images = {}, {}, {}, {}
        self.info = {}
        os.makedirs(work, exist_ok=True)
        for s in SOURCES:
            for name, d in json.load(open(os.path.join(SHOPS, s + ".json"))).items():
                self.info[name] = (s, d)
        self.reset()

    # --- Grundlagen ---

    def reset(self, seed="0"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.meshes, self.mats, self.images, self.ph = {}, {}, {}, {}
        self.scene = bpy.context.scene
        self.near = False
        self.objects = {False: [], True: []}
        self.rng = random.Random(seed)

    def add(self, mesh, matrix):
        ob = bpy.data.objects.new(mesh.name, mesh)
        ob.matrix_world = AXES @ matrix
        self.scene.collection.objects.link(ob)
        self.objects[self.near].append(ob)
        return ob

    @staticmethod
    def place(x, y, z, yaw=0.0, scale=1.0, tilt=0.0, roll=0.0):
        s = scale if isinstance(scale, tuple) else (scale,) * 3
        return Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(roll, 4, "Z") @ Matrix.Diagonal((*s, 1))

    # --- Modelle des Spiels ---

    def _doc(self, src):
        if src not in self.docs:
            raw = open(os.path.join(SHOPS, src + ".glb"), "rb").read()
            n = struct.unpack_from("<I", raw, 12)[0]
            doc = json.loads(raw[20:20 + n])
            self.docs[src] = (doc, raw[20 + n + 8:], {x["name"]: x["mesh"] for x in doc["nodes"] if "mesh" in x})
        return self.docs[src]

    def _read(self, src, index):
        doc, body, _ = self._doc(src)
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(body, kind, a["count"] * wide, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, wide)

    def _field(self, src, field):
        key = ("oberflaechen", field) if field < 16 else (src, field - 16)
        if key not in self.images:
            from PIL import Image
            path = os.path.join(self.work, f"{key[0]}_{key[1]}.png")
            if not os.path.exists(path):
                im = Image.open(os.path.join(SHOPS, key[0] + ".jpg"))
                cols, rows = SOURCES.get(key[0], (4, 4))
                w, h = im.width // cols, im.height // rows
                x, y = key[1] % cols * w, key[1] // cols * h
                im.crop((x, y, x + w, y + h)).save(path)
            self.images[key] = bpy.data.images.load(path)
        return self.images[key]

    def _shop_mat(self, src, field, metal, rough, tint, glass):
        key = (src if field >= 16 else "", field, metal, rough, tint, glass)
        if key in self.mats:
            return self.mats[key]
        m = bpy.data.materials.new("laden")
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        col = nt.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Farbe"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = self._field(src, field)
        mul = nt.nodes.new("ShaderNodeVectorMath")
        mul.operation = "MULTIPLY"
        nt.links.new(col.outputs["Color"], mul.inputs[0])
        nt.links.new(tex.outputs["Color"], mul.inputs[1])
        k = nt.nodes.new("ShaderNodeVectorMath")
        k.operation = "MULTIPLY"
        f = 2.0 if field < 16 else 1.0
        t = tint or (1, 1, 1)
        k.inputs[1].default_value = (f * t[0], f * t[1], f * t[2])
        nt.links.new(mul.outputs[0], k.inputs[0])
        nt.links.new(k.outputs[0], b.inputs["Base Color"])
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = max(rough, 0.08)
        em = nt.nodes.new("ShaderNodeMath")
        em.operation = "MULTIPLY"
        em.inputs[1].default_value = 4.0
        nt.links.new(col.outputs["Alpha"], em.inputs[0])
        nt.links.new(k.outputs[0], b.inputs["Emission Color"])
        nt.links.new(em.outputs[0], b.inputs["Emission Strength"])
        if glass:
            b.inputs["Alpha"].default_value = 0.16
            b.inputs["Roughness"].default_value = 0.05
        self.mats[key] = m
        return m

    def mesh(self, name, tint=None):
        key = (name, tint)
        if key in self.meshes:
            return self.meshes[key]
        src, _ = self.info[name]
        doc, _, nodes = self._doc(src)
        vs, uvs, cols, fs, slots, at = [], [], [], [], [], 0
        me = bpy.data.meshes.new(name)
        index = {}
        for p in doc["meshes"][nodes[name]]["primitives"]:
            glass = p.get("material", 0) == 1
            at_ = p["attributes"]
            v, uv, u2 = (self._read(src, at_[k]) for k in ("POSITION", "TEXCOORD_0", "TEXCOORD_1"))
            c = self._read(src, at_["COLOR_0"]).astype(np.float64) / 255.0
            f = self._read(src, p["indices"]).reshape(-1, 3).astype(np.int64)
            code = u2[f[:, 0], 0]
            art = np.floor(code + 1e-4).astype(int)
            for a, r in {(int(a), round(float(q) / 0.98 * 8) / 8) for a, q in zip(art, np.clip(code - art, 0, 1))}:
                pick = (art == a) & (np.round(np.clip(code - art, 0, 1) / 0.98 * 8) / 8 == r)
                mk = (a & 63, (a >> 6) & 1, r, tint if (a >> 7) & 1 else None, glass)
                if mk not in index:
                    index[mk] = len(index)
                    me.materials.append(self._shop_mat(src, *mk))
                fs.append(f[pick] + at)
                slots.append(np.full(int(pick.sum()), index[mk]))
            c = np.column_stack([lin(c[:, :3]), c[:, 3]])
            vs.append(v), uvs.append(uv), cols.append(c)
            at += len(v)
        v, uv, c, f, s = np.vstack(vs), np.vstack(uvs), np.vstack(cols), np.vstack(fs), np.concatenate(slots)
        me.from_pydata(v.tolist(), [], f.tolist())
        me.polygons.foreach_set("material_index", s.astype(np.int32))
        loops = f.ravel()
        layer = me.uv_layers.new(name="UV")
        layer.data.foreach_set("uv", np.column_stack([uv[loops, 0], 1.0 - uv[loops, 1]]).astype(np.float32).ravel())
        attr = me.color_attributes.new("Farbe", "FLOAT_COLOR", "CORNER")
        attr.data.foreach_set("color", c[loops].astype(np.float32).ravel())
        me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
        me.update()
        me.set_sharp_from_angle(angle=math.radians(40))
        self.meshes[key] = me
        return me

    def size(self, name):
        d = self.info[name][1]
        return d["min"], d["max"]

    def put(self, name, x, y, z, yaw=0.0, scale=1.0, tint=None, **k):
        return self.add(self.mesh(name, tint), self.place(x, y, z, yaw, scale, **k))

    def shelves(self, name):
        """Höhen der Böden eines Regals: nach oben zeigende Flächen."""
        src, d = self.info[name]
        doc, _, nodes = self._doc(src)
        found = {}
        for p in doc["meshes"][nodes[name]]["primitives"]:
            v = self._read(src, p["attributes"]["POSITION"])
            f = self._read(src, p["indices"]).reshape(-1, 3)
            t = v[f].astype(np.float64)
            n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            area = np.linalg.norm(n, axis=1) / 2
            flat = np.abs(n[:, 1]) > 0.98 * np.maximum(area * 2, 1e-12)
            for y, a, s in zip(t[flat, 0, 1], area[flat], n[flat, 1]):
                if s > 0:
                    k = round(float(y), 2)
                    found[k] = found.get(k, 0.0) + a
        w = (d["max"][0] - d["min"][0]) * (d["max"][2] - d["min"][2])
        out = []
        for y in sorted(k for k, a in found.items() if a > 0.35 * w):
            if not out or y - out[-1] > 0.08:
                out.append(y)
        return [y for y in out if y < d["max"][1] - 0.02 or len(out) == 1]

    def rack(self, name, goods, x, z, yaw=0.0, y=0.0, dz=0.0, tint=None):
        """Regal mit Ware auf jedem Boden (`goods`: Namen, reihum gewürfelt)."""
        self.put(name, x, y, z, yaw, tint=tint)
        lo, hi = self.size(name)
        base = self.place(x, y, z, yaw)
        levels = self.shelves(name)
        for k, h in enumerate(levels):
            room = (levels[k + 1] if k + 1 < len(levels) else hi[1] + 0.35) - h
            fit = [g for g in goods if self.size(g)[1][1] < room - 0.02]
            if not fit:
                continue
            cx = lo[0] + 0.03
            while True:
                g = self.rng.choice(fit)
                a, b = self.size(g)
                if cx + b[0] - a[0] > hi[0] - 0.01:
                    break
                p = base @ Matrix.Translation((cx - a[0], h, lo[2] + 0.02 - a[2] + dz))
                self.add(self.mesh(g), p)
                cx += b[0] - a[0] + 0.015

    def line(self, goods, x0, x1, y, z, gap=0.03, yaw=0.0, jitter=0.0, scale=1.0, tint=None):
        """Waren nebeneinander von x0 bis x1 (reihum), mittig auf z."""
        x, k = x0, self.rng.randrange(len(goods))
        while True:
            g = goods[k % len(goods)]
            k += 1
            wide = self.width(g) * scale
            if x + wide > x1 + 1e-3:
                break
            t = yaw + self.rng.uniform(-jitter, jitter)
            (self.haven if g in self.HAVEN else self.put)(g, x + wide / 2, y, z + self.rng.uniform(-jitter, jitter) * 0.08, t, scale)
            x += wide + gap

    def width(self, g):
        if g in self.HAVEN:
            self.haven_mesh(g)
            return self.ph[g][1]
        a, b = self.size(g)
        return b[0] - a[0]

    # --- Poly Haven ---
    HAVEN = set()

    def haven_mesh(self, name):
        if name not in self.ph:
            before = set(bpy.data.objects)
            folder = os.path.join(self.cache, name)
            bpy.ops.import_scene.gltf(filepath=os.path.join(folder, name + "_1k.gltf"))
            obs = [o for o in bpy.data.objects if o not in before]
            parts = [(o.data, AXES.inverted() @ o.matrix_world) for o in obs if o.type == "MESH"]
            pts = np.vstack([np.asarray([m @ v.co for v in me.vertices]) for me, m in parts])
            lo, hi = pts.min(0), pts.max(0)
            shift = Matrix.Translation((-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2))
            for o in obs:
                bpy.data.objects.remove(o)
            self.ph[name] = ([(me, shift @ m) for me, m in parts], float(hi[0] - lo[0]), float(hi[1] - lo[1]), float(hi[2] - lo[2]))
        return self.ph[name]

    def haven(self, name, x, y, z, yaw=0.0, scale=1.0, **k):
        """Poly-Haven-Modell, Mitte unten bei (x, y, z)."""
        parts = self.haven_mesh(name)[0]
        for me, m in parts:
            self.add(me, self.place(x, y, z, yaw, scale, **k) @ m)

    # --- Gebautes ---

    def color(self, rgb, rough=0.6, metal=0.0, glow=0.0, texture=None, size=1.0):
        """Einfaches Material; `texture`: Name einer Poly-Haven-Farbkarte (1K), `size` in Metern."""
        key = ("frei", tuple(rgb), rough, metal, glow, texture, size)
        if key in self.mats:
            return self.mats[key]
        m = bpy.data.materials.new("frei")
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        c = tuple(lin(np.asarray(rgb) / 255.0)) + (1.0,)
        b.inputs["Base Color"].default_value = c
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        if glow:
            b.inputs["Emission Color"].default_value = c
            b.inputs["Emission Strength"].default_value = glow
        if texture:
            path = texture if os.path.isabs(texture) else os.path.join(self.cache, "..", "t", f"{texture}_Diffuse_1k.jpg")
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(path, check_existing=True)
            mul = nt.nodes.new("ShaderNodeVectorMath")
            mul.operation = "MULTIPLY"
            mul.inputs[1].default_value = c[:3]
            nt.links.new(tex.outputs["Color"], mul.inputs[0])
            nt.links.new(mul.outputs[0], b.inputs["Base Color"])
            if glow:
                nt.links.new(mul.outputs[0], b.inputs["Emission Color"])
        self.mats[key] = m
        return m

    def box(self, c, s, mat, yaw=0.0, bevel=0.004, size=1.0, tilt=0.0):
        """Kasten mit gebrochenen Kanten; Texturen liegen in Metern (`size` je Kachel)."""
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=s, verts=bm.verts)
        if bevel and min(s) > bevel * 3:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.6)
        uv = bm.loops.layers.uv.new("UV")
        for f in bm.faces:
            n = [abs(q) for q in f.normal]
            a, b = (0, 2) if n[1] == max(n) else ((2, 1) if n[0] == max(n) else (0, 1))
            for lp in f.loops:
                p = lp.vert.co
                lp[uv].uv = ((p[a] + c[a]) / size, (p[b] + c[b]) / size)
        me = bpy.data.meshes.new("kasten")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        return self.add(me, self.place(*c, yaw, tilt=tilt))

    def card(self, image, x, y, z, w, h, yaw=0.0, glow=0.0, tilt=0.0, rough=0.5):
        """Bild auf einer Platte (Plakat, Menütafel)."""
        me = bpy.data.meshes.new("bild")
        me.from_pydata([(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)], [], [(0, 1, 2, 3)])
        layer = me.uv_layers.new(name="UV")
        for k, q in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
            layer.data[k].uv = q
        me.materials.append(self.color((255, 255, 255), rough, 0.0, glow, image))
        return self.add(me, self.place(x, y, z, yaw, tilt=tilt))

    def lamp(self, x, y, z, power, color=(1.0, 0.8, 0.6), size=0.2, target=None, spot=0.0):
        """Flächenlicht nach unten bzw. Strahler auf ein Ziel (unsichtbar für die Kamera)."""
        d = bpy.data.lights.new("lampe", "SPOT" if spot else "AREA")
        d.energy, d.color = power, color
        if spot:
            d.spot_size, d.spot_blend, d.shadow_soft_size = spot, 0.6, 0.03
        else:
            d.shape = "RECTANGLE" if isinstance(size, tuple) else "SQUARE"
            if isinstance(size, tuple):
                d.size, d.size_y = size
            else:
                d.size = size
        ob = bpy.data.objects.new("lampe", d)
        at = AXES @ Vector((x, y, z))
        aim = AXES @ Vector(target) - at if target else Vector((0, 0, -1))
        ob.location = at
        ob.rotation_euler = aim.to_track_quat("-Z", "Y").to_euler()
        self.scene.collection.objects.link(ob)
        ob.visible_camera = False
        return ob
