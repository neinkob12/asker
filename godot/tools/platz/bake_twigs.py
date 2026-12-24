"""Zweigbilder der neuen Bäume (Auftrag 68): baut kleine Zweige aus fotografierten Blättern (ambientCG, CC0) und rechnet sie in Blender von oben
zu einem Bogen aus vier Feldern (Farbe mit Freistellung, Normale). Aufruf:
  blender -b --python tools/platz/bake_twigs.py -- <Quellordner mit 2k_LeafSet…> <Zielordner> [art,art]
Danach macht tools/platz/build_trees.py daraus die fertigen Texturen."""
import math
import random
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
ONLY = args[2].split(",") if len(args) > 2 else []
RES = 1024

# Blattfoto: Ausschnitte (x0, y0, x1, y1 in Anteilen, y nach oben), Stielfuß unten in der Mitte (x)
def grid(nx, ny, pad=0.0):
    return [(i / nx + pad, j / ny + pad, (i + 1) / nx - pad, (j + 1) / ny - pad) for j in range(ny) for i in range(nx)]

# Art: Blattset, Felder, Blattlänge (m samt Stiel), Zahl der Seitentriebe, Abstand der Blätter (m), Farbe (Faktor), Hängen, Fiederblatt
KINDS = {
    "platane": dict(set="LeafSet010", boxes=grid(2, 2), size=0.24, step=0.043, tint=(0.80, 0.86, 0.72), droop=0.30, pinnate=False),
    "ahorn": dict(set="LeafSet010", boxes=grid(2, 2), size=0.17, step=0.05, tint=(0.62, 0.74, 0.62), droop=0.2, pinnate=False),
    "linde": dict(set="LeafSet024", boxes=grid(3, 3)[3:], size=0.125, step=0.036, tint=(0.80, 0.86, 0.66), droop=0.3, pinnate=False),
    "birke": dict(set="LeafSet014", boxes=grid(3, 2), size=0.085, step=0.027, tint=(0.62, 0.68, 0.50), droop=0.75, pinnate=False),
    "robinie": dict(set="LeafSet024", boxes=grid(3, 3)[3:], size=0.05, step=0.075, tint=(0.86, 0.95, 0.72), droop=0.2, pinnate=True),
}


def leaf(rng, k, at, yaw, pitch, roll, size, verts, faces, uvs):
    """Blatt als Gitter 4 x 5, am Mittelnerv geknickt und zur Spitze gebogen. Der Stielfuß liegt in `at`."""
    x0, y0, x1, y1 = rng.choice(k["boxes"])
    w = (x1 - x0) / (y1 - y0) * size
    fold, curl = rng.uniform(0.05, 0.35), rng.uniform(-0.15, 0.9)
    wave = rng.uniform(0, 6.28)
    cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
    base = len(verts)
    NX, NY = 6, 7
    ang, py, pz = 0.0, 0.0, 0.0
    rows = []
    for j in range(NY + 1):
        rows.append((py, pz, ang))
        ang -= curl / NY
        py += math.cos(ang) * size / NY
        pz += math.sin(ang) * size / NY
    for j, (ry, rz, _) in enumerate(rows):
        for i in range(NX + 1):
            s = (i / NX - 0.5)
            x = s * w
            y = ry
            z = rz + abs(s) * w * fold + 0.018 * size * math.sin(9 * s + wave + j)
            x, z = x * cr + z * sr, -x * sr + z * cr
            y, z = y * cp - z * sp, y * sp + z * cp
            x, y = x * cy - y * sy, x * sy + y * cy
            verts.append((at[0] + x, at[1] + y, at[2] + z))
            uvs.append((x0 + (x1 - x0) * i / NX, y0 + (y1 - y0) * j / NY))
    for j in range(NY):
        for i in range(NX):
            a = base + j * (NX + 1) + i
            faces.append((a, a + 1, a + NX + 2, a + NX + 1))


def tube(pts, r0, r1, verts, faces, uvs):
    base, n = len(verts), 6
    for i, p in enumerate(pts):
        r = r0 + (r1 - r0) * i / (len(pts) - 1)
        for a in range(n):
            w = a / n * 6.283
            verts.append((p[0] + r * math.cos(w), p[1], p[2] + r * math.sin(w)))
            uvs.append((0, 0))
    for i in range(len(pts) - 1):
        for a in range(n):
            q = base + i * n
            faces.append((q + a, q + (a + 1) % n, q + n + (a + 1) % n, q + n + a))


def twig(name, k, seed):
    """Ein Trieb, 1 m lang (y nach oben im Bild), Seitentriebe links und rechts, Blätter wechselständig."""
    rng = random.Random(f"{name}{seed}")
    lv, lf, lu, wv, wf, wu = [], [], [], [], [], []

    def shoot(start, angle, length, r, level):
        pts, a, p = [start], angle, start
        n = max(5, int(length / 0.05))
        bend = rng.uniform(-0.5, 0.5)
        for i in range(n):
            a += bend / n + rng.uniform(-0.06, 0.06)
            p = (p[0] - math.sin(a) * length / n, p[1] + math.cos(a) * length / n, p[2] + rng.uniform(-0.006, 0.006))
            pts.append(p)
        tube(pts, r, r * 0.35, wv, wf, wu)
        side = rng.choice((-1, 1))
        d = 0.06 if level else 0.14
        while d <= length + 0.001:
            t = d / length * n
            i = min(int(t), n - 1)
            f = t - i
            q = tuple(pts[i][c] + (pts[i + 1][c] - pts[i][c]) * f for c in range(3))
            side = -side
            size = k["size"] * rng.uniform(0.62, 1.08) * (0.72 + 0.28 * min(1.0, (length - d) / 0.25 + 0.3))
            yaw = a * 0.4 + angle * 0.6 + side * rng.uniform(0.6, 1.5)
            if k["pinnate"]:
                L = rng.uniform(0.17, 0.27)
                e = (q[0] - math.sin(yaw) * L, q[1] + math.cos(yaw) * L, q[2] - 0.03)
                tube([q, e], 0.0015, 0.0008, wv, wf, wu)
                m = rng.randint(6, 9)
                for j in range(1, m + 1):
                    s = j / m
                    c = tuple(q[x] + (e[x] - q[x]) * s for x in range(3))
                    for sd in (-1, 1):
                        leaf(rng, k, c, yaw + sd * 1.25, rng.uniform(-0.6, 0.2), rng.uniform(-0.5, 0.5), k["size"] * rng.uniform(0.85, 1.15), lv, lf, lu)
                leaf(rng, k, e, yaw, -0.2, 0, k["size"], lv, lf, lu)
            else:
                leaf(rng, k, (q[0], q[1], q[2] + rng.uniform(-0.03, 0.05)), yaw, rng.uniform(-0.75, 0.45) - k["droop"] * 0.5, rng.uniform(-0.75, 0.75), size, lv, lf, lu)
            d += k["step"] * rng.uniform(0.75, 1.25)
        if not k["pinnate"]:
            leaf(rng, k, pts[-1], a, rng.uniform(-0.4, 0.2), rng.uniform(-0.4, 0.4), k["size"] * 0.7, lv, lf, lu)
        if level == 0:
            m = 6
            sd = rng.choice((-1, 1))
            for j in range(m):
                i = int((0.16 + 0.62 * j / m) * n)
                shoot(pts[i], angle + sd * rng.uniform(0.55, 1.0), length * rng.uniform(0.32, 0.5) * (1.1 - 0.5 * j / m), r * 0.6, 1)
                sd = -sd
    shoot((0.0, -0.5, 0.0), rng.uniform(-0.08, 0.08), 0.8 if k["size"] > 0.15 else 0.9, 0.007, 0)
    return (lv, lf, lu), (wv, wf, wu)


def image(path, data=False):
    im = bpy.data.images.load(path)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def material(name, k, mode, wood):
    """mode: farbe (Foto mal Verdeckung) oder normale (Normale in der Bildebene)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new
    out = N("ShaderNodeOutputMaterial")
    em = N("ShaderNodeEmission")
    base = f"{SRC}/2k_{k['set']}/{k['set']}_2K-JPG_"
    if mode == "farbe":
        ao = N("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = 0.09
        ao.samples = 8
        ramp = N("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value = 0.0
        ramp.inputs["From Max"].default_value = 0.85
        ramp.inputs["To Min"].default_value = 0.32
        L(ao.outputs["AO"], ramp.inputs["Value"])
        mul = N("ShaderNodeMix")
        mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
        mul.inputs["Factor"].default_value = 1.0
        if wood:
            mul.inputs[6].default_value = (0.105, 0.085, 0.05, 1)
        else:
            t = N("ShaderNodeTexImage")
            t.image = image(base + "Color.jpg")
            hue = N("ShaderNodeHueSaturation")                 # jedes Blatt ein wenig anders
            info = N("ShaderNodeAttribute")
            info.attribute_name = "zufall"
            L(info.outputs["Fac"], hue.inputs["Value"])
            hue.inputs["Saturation"].default_value = 0.86
            L(t.outputs["Color"], hue.inputs["Color"])
            tint = N("ShaderNodeMix")
            tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
            tint.inputs["Factor"].default_value = 1.0
            tint.inputs[7].default_value = (*k["tint"], 1)
            L(hue.outputs["Color"], tint.inputs[6])
            L(tint.outputs[2], mul.inputs[6])
        L(ramp.outputs["Result"], mul.inputs[7])
        L(mul.outputs[2], em.inputs["Color"])
    else:
        geo = N("ShaderNodeNewGeometry")
        nm = geo.outputs["Normal"]
        if not wood:
            t = N("ShaderNodeTexImage")
            t.image = image(base + "NormalGL.jpg", True)
            nmap = N("ShaderNodeNormalMap")
            nmap.inputs["Strength"].default_value = 1.0
            L(t.outputs["Color"], nmap.inputs["Color"])
            nm = nmap.outputs["Normal"]
        flip = N("ShaderNodeVectorMath")                       # immer zur Kamera
        flip.operation = "DOT_PRODUCT"
        L(nm, flip.inputs[0])
        flip.inputs[1].default_value = (0, 0, 1)
        sign = N("ShaderNodeMath")
        sign.operation = "SIGN"
        L(flip.outputs["Value"], sign.inputs[0])
        sc = N("ShaderNodeVectorMath")
        sc.operation = "SCALE"
        L(nm, sc.inputs[0])
        L(sign.outputs[0], sc.inputs["Scale"])
        ma = N("ShaderNodeVectorMath")
        ma.operation = "MULTIPLY_ADD"
        L(sc.outputs[0], ma.inputs[0])
        ma.inputs[1].default_value = (0.5, 0.5, 0.5)
        ma.inputs[2].default_value = (0.5, 0.5, 0.5)
        L(ma.outputs[0], em.inputs["Color"])
    if wood:
        L(em.outputs[0], out.inputs["Surface"])
    else:
        a = N("ShaderNodeTexImage")
        a.image = image(base + "Opacity.jpg", True)
        cut = N("ShaderNodeMath")
        cut.operation = "GREATER_THAN"
        cut.inputs[1].default_value = 0.6                      # knapp innen: ohne hellen Saum des Fotos
        L(a.outputs["Color"], cut.inputs[0])
        tr = N("ShaderNodeBsdfTransparent")
        mix = N("ShaderNodeMixShader")
        L(cut.outputs[0], mix.inputs[0])
        L(tr.outputs[0], mix.inputs[1])
        L(em.outputs[0], mix.inputs[2])
        L(mix.outputs[0], out.inputs["Surface"])
    return m


def mesh(name, data, mats, quads):
    v, f, u = data
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    uv = me.uv_layers.new()
    idx = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", idx)
    uv.data.foreach_set("uv", np.array(u, np.float32)[idx].ravel())
    at = me.attributes.new("zufall", "FLOAT", "FACE")
    rng = random.Random(name)
    vals = np.repeat([rng.uniform(0.72, 1.12) for _ in range(len(f) // quads + 1)], quads)[:len(f)]
    at.data.foreach_set("value", vals.astype(np.float32))
    me.polygons.foreach_set("use_smooth", [True] * len(f))
    ob = bpy.data.objects.new(name, me)
    for m in mats:
        me.materials.append(m)
    bpy.context.collection.objects.link(ob)
    return ob


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.use_denoising = False
sc.cycles.transparent_max_bounces = 64
sc.cycles.max_bounces = 0
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = RES
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
cam = bpy.data.objects.new("K", bpy.data.cameras.new("K"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 1.06
cam.location = (0, 0, 3)
bpy.context.collection.objects.link(cam)
sc.camera = cam
for name, k in KINDS.items():
    if ONLY and name not in ONLY:
        continue
    fm = {m: (material(name + m, k, m, False), material(name + m + "h", k, m, True)) for m in ("farbe", "normale")}
    for n in range(4):
        leaves, wood = twig(name, k, n)
        a = mesh(f"{name}{n}", leaves, [fm["farbe"][0]], 42)
        b = mesh(f"{name}{n}h", wood, [fm["farbe"][1]], 6)
        for mode in ("farbe", "normale"):
            a.data.materials[0], b.data.materials[0] = fm[mode]
            sc.view_settings.view_transform = "Standard" if mode == "farbe" else "Raw"
            sc.render.filepath = f"{OUT}/{name}_{n}_{mode}.png"
            bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(a)
        bpy.data.objects.remove(b)
