"""Baut ein Low-Poly-Auto in Blender (läuft in Blender-Skripten und mit dem Python-Paket `bpy`) und exportiert es als GLB im Format von
scripts/car_models.gd: Knoten Body, Far, Wheel_fl/fr/rl/rr (Ursprung in der Radmitte), Materialien paint, glass, trim, light_front,
light_rear. Vorn ist in Blender +Y (wird beim glTF-Export zu −Z). Maße in Metern.

In Blender: Scripting-Tab, Datei öffnen, „Skript ausführen“. Mit STAGE (1 bis 4) siehst du den Aufbau Stufe für Stufe.
Mit bpy:  python build_car.py <modell> <stufe> <bild.png> [glb]
"""
import math, sys
import bpy, bmesh
from mathutils import Vector

# ---- Modelle (Daten): Stationen entlang der Länge ------------------------------------------------------------------------------
# (y, halbe Breite, Unterkante, Gürtellinie, Dach, Kabinenanteil 0..1)   Länge von y=-L/2 (hinten) bis +L/2 (vorn)
MODELS = {
    "kombi": {
        "length": 4.45, "width": 1.80, "wheel_r": 0.33, "wheel_w": 0.22, "axle": (1.32, -1.30), "track": 0.77,
        "stations": [
            (-2.225, 0.62, 0.42, 0.78, 0.78, 0.0),   # Heck unten (Stoßfänger)
            (-2.20, 0.82, 0.30, 0.86, 0.86, 0.0),
            (-2.05, 0.88, 0.28, 0.95, 0.95, 0.0),    # Heckklappe
            (-1.85, 0.90, 0.26, 1.00, 1.00, 0.0),
            (-1.80, 0.90, 0.26, 1.02, 1.48, 1.0),    # Heckscheibe unten -> Dach
            (-0.35, 0.90, 0.24, 1.02, 1.48, 1.0),
            (0.30, 0.90, 0.24, 1.00, 1.46, 1.0),
            (0.85, 0.90, 0.24, 0.98, 1.00, 0.0),     # Windschutzscheibe unten (Haubenende)
            (1.40, 0.88, 0.25, 0.94, 0.94, 0.0),
            (1.95, 0.85, 0.30, 0.82, 0.82, 0.0),
            (2.20, 0.80, 0.36, 0.70, 0.70, 0.0),
            (2.225, 0.66, 0.40, 0.60, 0.60, 0.0),    # Front
        ],
    },
}
RING = 9   # Punkte je Querschnittshälfte


def ring_points(w, zb, zbelt, zroof, c):
    """Querschnitt (Hälfte, von unten Mitte nach oben Mitte) als Liste (x, z)."""
    h = zroof - zbelt
    tumble = 0.12 * c            # Kabine schmaler nach oben
    pts = [
        (0.0, zb),
        (w * 0.78, zb),
        (w * 0.97, zb + 0.07),
        (w, zb + (zbelt - zb) * 0.45),
        (w, zbelt),
        (w - 0.03 - tumble * 0.4, zbelt + h * 0.10 + 0.02 * (1 - c)),
        (w - 0.07 - tumble, zbelt + h * 0.80 + 0.02 * (1 - c)),
        (w * 0.62 - tumble, zbelt + h * 0.98 + 0.03 * (1 - c)),
        (0.0, zbelt + h + 0.035 + 0.035 * (1 - c)),
    ]
    return pts


def mat(name, color, metallic=0.0, rough=0.6, emit=None, strength=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*color, 1)
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


def materials():
    return {
        "paint": mat("paint", (0.68, 0.08, 0.07), 0.3, 0.35),
        "glass": mat("glass", (0.10, 0.14, 0.19), 0.1, 0.05),
        "trim": mat("trim", (0.05, 0.05, 0.055), 0.0, 0.8),
        "light_front": mat("light_front", (1.0, 0.95, 0.8), 0.0, 0.2, (1, 0.9, 0.7), 3.0),
        "light_rear": mat("light_rear", (0.7, 0.03, 0.03), 0.0, 0.3, (1, 0.05, 0.03), 2.0),
        "tire": mat("tire", (0.025, 0.025, 0.03), 0.0, 0.9),
        "rim": mat("rim", (0.72, 0.74, 0.78), 0.9, 0.3),
        "chrome": mat("chrome", (0.8, 0.82, 0.85), 1.0, 0.2),
    }


def idx_of(mats, name):
    return list(mats.keys()).index(name)


def build_body(spec, mats):
    me = bpy.data.meshes.new("BodyMesh")
    bm = bmesh.new()
    rings = []
    for (y, w, zb, zbelt, zroof, c) in spec["stations"]:
        half = ring_points(w, zb, zbelt, zroof, c)
        pts = [(x, y, z) for (x, z) in half] + [(-x, y, z) for (x, z) in reversed(half[1:-1])]
        rings.append([bm.verts.new(p) for p in pts])
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b = rings[i][j], rings[i][(j + 1) % n]
            c2, d = rings[i + 1][(j + 1) % n], rings[i + 1][j]
            try:
                bm.faces.new((a, b, c2, d))
            except ValueError:
                pass
    # Enden schließen
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Body", me)
    bpy.context.collection.objects.link(ob)
    for m in mats.values():
        me.materials.append(m)
    for p in me.polygons:
        p.material_index = idx_of(mats, "paint")
        p.use_smooth = True
    return ob


def classify_glass(ob, mats, spec):
    """Seitenscheiben, Front- und Heckscheibe: Flächen oberhalb der Gürtellinie, die nicht das flache Dach sind."""
    me = ob.data
    for p in me.polygons:
        cz = p.center.z
        belt = spec["stations"][0][3]
        if cz > 1.04 and abs(p.normal.z) < 0.80 and abs(p.center.y) < 2.0:
            p.material_index = idx_of(mats, "glass")


def stage_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)


def render(path, res=(1100, 620), view="front"):
    scn = bpy.context.scene
    # Boden
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    floor = bpy.context.object
    fm = bpy.data.materials.new("floor"); fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.2, 0.22, 1)
    floor.data.materials.append(fm)
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.7, 0.9, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scn.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    bpy.context.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    bpy.context.collection.objects.link(cam)
    cam.data.lens = 50
    pos = {"front": (4.6, 6.0, 1.9), "back": (-4.6, -6.0, 1.9), "side": (7.5, 0.0, 1.3)}[view]
    cam.location = pos
    d = Vector((0, 0, 0.7)) - Vector(pos)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    scn.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "CYCLES"
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 24
    scn.cycles.use_denoising = False
    scn.render.resolution_x, scn.render.resolution_y = res
    scn.render.filepath = path
    scn.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    model, stage, png = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    stage_scene()
    spec = MODELS[model]
    mats = materials()
    body = build_body(spec, mats)
    if stage >= 2:
        classify_glass(body, mats, spec)
    render(png, view=sys.argv[4] if len(sys.argv) > 4 else "front")
