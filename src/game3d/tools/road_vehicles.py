"""Straßenfahrzeuge für das 3D-Labor, sauber gebaut (Auftrag 53, achte Runde): Autos, Taxi, Lieferwagen, Fahrrad, E-Roller.

Die Karosserie ist ein einziger geschlossener Körper (Querschnitts-Loft mit Subdivision Surface). Alles, was in sie
eingelassen ist, wird als Aussparung hineingeschnitten (Boolean, genaue Rechnung), statt als Fläche obenauf zu liegen:

* Fenster, Leuchten, Kühlergrill, Kennzeichen und Lufteinlass sind Mulden von 11 mm Tiefe. Der Boden der Mulde IST das
  Glas (bzw. die Linse): Er liegt nie in der Ebene des Blechs, nichts durchstößt etwas, nichts liegt doppelt.
* Türfugen, Hauben- und Klappenfugen sind schmale Rillen (6 mm breit, 6 mm tief) mit dunklem Boden.
* Radkästen sind ausgeschnittene Zylinder; ihre Wand und der Boden bleiben als Radhaus stehen (dunkel).
* Anbauteile (Spiegel, Griffe, Dachreling, Auspuff, Taxischild) werden mit dem Körper vereinigt, nicht nur hineingesteckt.

Die Räder sind eigene Teile mit dem Drehpunkt in der Radmitte (nah): vorne links, vorne rechts, hinten links, hinten rechts;
beim Zweirad vorn und hinten, dazu Gabel und Lenker als eigener Teil mit Drehpunkt am Steuerrohr. Die ferne Stufe hat die
Räder fest im Körper. Alle Maße in Metern (Blender: X vorn, Y links, Z oben; im Browser Y oben, Z rechts), Radunterkante bei
Z = 0, Ursprung in der Fahrzeugmitte am Boden. Keine Marken, Logos oder Aufschriften außer "TAXI" und erfundenen Kennzeichen.

Aufruf: `python3 road_vehicles.py klein suv --check` baut die Modelle, schreibt `/tmp/road-vehicles.json` und prüft sie.
Die Datei `build-vehicles.py` ruft dasselbe Modul für `vehicles.json` auf.
"""

from __future__ import annotations

import base64
import json
import math
import random
import struct
import sys
from pathlib import Path

import bpy  # zuerst: bringt bmesh und mathutils mit
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

KINDS = [
    "paint", "glass", "rubber", "chrome", "plastic", "interior", "light_front", "light_rear", "metal", "plate",
    "body", "window_lit", "sign",
]  # build-vehicles.py setzt die gültige Liste mit configure()
BLENDER_LOOK: dict[str, tuple] = {}

NAMES = ("klein", "kombi", "limousine", "suv", "van", "taxi", "bike", "escooter")

SHARP = math.radians(38)
GLASS_DEPTH = 0.011  # Glas liegt so tief unter dem Blech (mindestens 8 mm gefordert)
GROOVE_DEPTH = 0.006
GROOVE_WIDTH = 0.0065
FENDER_GAP = 0.025  # Außenflanke des Reifens liegt so weit innerhalb der breitesten Stelle der Karosserie
ARCH_CLEAR = 0.065  # Abstand der Radkastenkante vom Reifen (Lenkeinschlag 32 Grad bleibt frei, siehe roadVehicles.test.ts)


def configure(kinds: list[str], look: dict) -> None:
    global KINDS, BLENDER_LOOK
    KINDS = kinds
    BLENDER_LOOK = look


def hex_rgb(h: int) -> tuple[int, int, int]:
    return (h >> 16 & 255, h >> 8 & 255, h & 255)


def b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


# ------------------------------------------------------------------------------------------------ Zusammenbau


class Asm:
    """Sammelt die Flächen eines Teils; jede Fläche trägt ihr Material (Art und Farbe) als Stelle in `slots`."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.slots: list[tuple[str, int]] = []

    def slot(self, kind: str, color: int = 0xFFFFFF) -> int:
        key = (kind, color)
        if key not in self.slots:
            self.slots.append(key)
        return self.slots.index(key)

    def add(self, tmp, kind: str, color: int = 0xFFFFFF) -> None:
        """Hängt ein fertiges Netz an und gibt ihm das Material. Das Netz wird freigegeben."""
        idx = self.slot(kind, color)
        mesh = bpy.data.meshes.new("t")
        tmp.to_mesh(mesh)
        tmp.free()
        self.bm.faces.ensure_lookup_table()
        n0 = len(self.bm.faces)
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[n0:]:
            f.material_index = idx

    def free(self) -> None:
        self.bm.free()


_materials: dict = {}


def blender_material(kind: str, color: int):
    key = (kind, color)
    if key in _materials:
        return _materials[key]

    def lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    mat = bpy.data.materials.new(f"{kind}-{color:06x}")
    look = BLENDER_LOOK.get(kind, (0.5, 0.5, 0.5, 0.5, 0.0))
    r, g, b, rough, metal = look
    if color != 0xFFFFFF or kind in ("paint", "body", "plate", "light_front", "light_rear", "sign"):
        cr, cg, cb = hex_rgb(color)
        r, g, b = lin(cr / 255) * 0.9, lin(cg / 255) * 0.9, lin(cb / 255) * 0.9
    mat.diffuse_color = (r, g, b, 1)
    mat.roughness = rough
    mat.metallic = metal
    _materials[key] = mat
    return mat


def to_blender_object(asm: Asm, location=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(asm.name)
    asm.bm.to_mesh(mesh)
    for kind, color in asm.slots:
        mesh.materials.append(blender_material(kind, color))
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=SHARP)
    obj = bpy.data.objects.new(asm.name, mesh)
    obj.location = location
    bpy.context.scene.collection.objects.link(obj)
    return obj


# ------------------------------------------------------------------------------------------------ Grundformen


def new_bm():
    return bmesh.new()


def xf_verts(bm, matrix: Matrix) -> None:
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)


def merge_into(bm, other) -> None:
    mesh = bpy.data.meshes.new("m")
    other.to_mesh(mesh)
    other.free()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)


def basis_from_dir(d: Vector) -> Matrix:
    return d.normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()


def tube(a, b, ra: float, rb: float | None = None, sides: int = 8, caps: bool = True):
    a, b = Vector(a), Vector(b)
    rb = ra if rb is None else rb
    bm = new_bm()
    d = b - a
    mat = Matrix.Translation((a + b) / 2) @ basis_from_dir(d)
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=sides, radius1=ra, radius2=rb, depth=d.length, matrix=mat)
    return bm


def polyline_tube(points, radius, sides=6, caps=True):
    """Röhre durch mehrere Punkte: je Strecke ein Rohr, die Gelenke und Enden sind kleine Kugeln."""
    bm = new_bm()
    for i in range(len(points) - 1):
        merge_into(bm, tube(points[i], points[i + 1], radius, radius, sides, caps=False))
        if i > 0:
            merge_into(bm, sphere(points[i], radius, sides, max(3, sides // 2)))
    if caps:
        for p in (points[0], points[-1]):
            merge_into(bm, sphere(p, radius, sides, max(3, sides // 2)))
    return bm


def arc_sweep(cx, cz, r_in, r_out, half, a0, a1, steps):
    """Schutzblech: Kasten-Querschnitt (Breite 2 * half, Dicke r_out - r_in) entlang eines Bogens um die Achse Y, geschlossen."""
    bm = new_bm()
    rings = []
    for k in range(steps + 1):
        a = math.radians(a0 + (a1 - a0) * k / steps)
        c, sn = math.cos(a), math.sin(a)
        rings.append([bm.verts.new((cx + c * ro, y, cz + sn * ro)) for ro, y in ((r_in, -half), (r_out, -half), (r_out, half), (r_in, half))])
    for k in range(steps):
        for i in range(4):
            bm.faces.new((rings[k][i], rings[k][(i + 1) % 4], rings[k + 1][(i + 1) % 4], rings[k + 1][i]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def sphere(center, r, u=8, v=5, scale=(1, 1, 1)):
    bm = new_bm()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * scale[0], vert.co.y * scale[1], vert.co.z * scale[2])) + Vector(center)
    return bm


def place(bm, center, rot=None) -> None:
    m = Matrix.Translation(center)
    if rot:
        m = m @ Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
        m = m @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
    xf_verts(bm, m)


def rbox(center, size, radius=0.01, segs=1, rot=None):
    """Quader mit runden Kanten (size = Länge x, Breite y, Höhe z)."""
    bm = new_bm()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    r = min(radius, min(size) / 2 - 1e-4)
    if r > 0.0005:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segs, profile=0.5, affect="EDGES")
    place(bm, center, rot)
    return bm


def lathe(profile, segments, axis="Y"):
    """Dreht ein Profil (Liste (Radius, Abstand auf der Achse)) um die Achse Y (Räder) oder Z."""
    bm = new_bm()
    verts = [bm.verts.new((r, a, 0) if axis == "Y" else (r, 0, a)) for r, a in profile]
    for i in range(len(verts) - 1):
        bm.edges.new((verts[i], verts[i + 1]))
    ax = (0, 1, 0) if axis == "Y" else (0, 0, 1)
    bmesh.ops.spin(bm, geom=list(bm.verts) + list(bm.edges), cent=(0, 0, 0), axis=ax, angle=math.tau, steps=segments, use_merge=True, use_normal_flip=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def ring_torus(radius, tube_r, segs=24, tube_segs=6):
    """Reifen um die Y-Achse: Kreisprofil (Radius tube_r) im Abstand radius."""
    prof = [(radius + math.cos(i / tube_segs * math.tau) * tube_r, math.sin(i / tube_segs * math.tau) * tube_r) for i in range(tube_segs + 1)]
    return lathe(prof, segs)


def pchip(points):
    """Glatte Kurve durch Punkte (x aufsteigend), ohne Überschwingen (monotones kubisches Hermite)."""
    pts = sorted(points)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    for i in range(1, n - 1):
        if d[i - 1] * d[i] > 0:
            w1 = 2 * h[i] + h[i - 1]
            w2 = h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def end(h0, h1, d0, d1):
        v = ((2 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
        if v * d0 <= 0:
            return 0.0
        if d0 * d1 <= 0 and abs(v) > 3 * abs(d0):
            return 3 * d0
        return v

    if n == 2:
        m = [d[0], d[0]]
    else:
        m[0] = end(h[0], h[1], d[0], d[1])
        m[-1] = end(h[-1], h[-2], d[-1], d[-2])

    def f(x):
        x = max(xs[0], min(xs[-1], x))
        i = 0
        while i < n - 2 and x > xs[i + 1]:
            i += 1
        t = (x - xs[i]) / h[i]
        h00 = 2 * t**3 - 3 * t**2 + 1
        h10 = t**3 - 2 * t**2 + t
        h01 = -2 * t**3 + 3 * t**2
        h11 = t**3 - t**2
        return h00 * ys[i] + h10 * h[i] * m[i] + h01 * ys[i + 1] + h11 * h[i] * m[i + 1]

    return f


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------------------------------------ Boolean


def _object_of(bm, name: str, slots: int):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    keep = bpy.data.materials.new("keep")
    for _ in range(max(slots, 1)):
        mesh.materials.append(keep)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj, mesh, keep


def boolean(body, cutter, operation: str, slots: int = 40, use_self: bool = False, tidy: float = 1e-4):
    """Boolean mit der genauen Rechnung; die Materialnummern der Flächen bleiben erhalten (beide Netze nutzen dieselben Stellen)."""
    obj, mesh, keep = _object_of(body, "b", slots)
    cobj, cmesh, _ = _object_of(cutter, "c", slots)
    mod = obj.modifiers.new("bool", "BOOLEAN")
    mod.operation = operation
    mod.operand_type = "OBJECT"
    mod.object = cobj
    mod.solver = "EXACT"
    mod.use_self = use_self
    mod.material_mode = "INDEX"
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    out = bpy.data.meshes.new_from_object(ev)
    res = new_bm()
    res.from_mesh(out)
    for o in (obj, cobj):
        bpy.data.objects.remove(o)
    for m in (mesh, cmesh, out):
        bpy.data.meshes.remove(m)
    bpy.data.materials.remove(keep)
    bmesh.ops.remove_doubles(res, verts=res.verts, dist=tidy)
    bmesh.ops.dissolve_degenerate(res, dist=tidy, edges=res.edges)
    bmesh.ops.recalc_face_normals(res, faces=res.faces)
    return res


def open_edge_count(bm) -> int:
    return sum(1 for e in bm.edges if len(e.link_faces) != 2)


SKIPPED: list = []


def safe_cut(body, piece, slots, label=""):
    """Schneidet eine Mulde; ergibt die Rechnung ein offenes oder zusammengefallenes Netz, bleibt der Körper unverändert."""
    vol = signed_volume(body)
    before = open_edge_count(body)
    res = boolean(body, piece, "DIFFERENCE", slots)
    if open_edge_count(res) > before or not (0.9 * vol < signed_volume(res) < 1.001 * vol):
        res.free()
        SKIPPED.append(label)
        return body
    body.free()
    return res


def subsurf(bm, levels):
    mesh = bpy.data.meshes.new("loft")
    bm.to_mesh(mesh)
    obj = bpy.data.objects.new("loft", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("sub", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    mod.quality = 3
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    out = bpy.data.meshes.new_from_object(ev)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    res = new_bm()
    res.from_mesh(out)
    bpy.data.meshes.remove(out)
    return res


# ------------------------------------------------------------------------------------------------ Abtasten und Mulden


class Surface:
    """Fragt den fertigen Körper mit Strahlen ab, damit Mulden und Anbauteile genau auf der Oberfläche sitzen.

    Die Normale am Treffer ist aus den Normalen der Ecken der getroffenen Fläche gemittelt (nicht die Flächennormale):
    So liegen Mulden und ihr Boden glatt, ohne Kantenmuster der Unterteilung.
    """

    def __init__(self, bm):
        bm.normal_update()
        bm.faces.ensure_lookup_table()
        self.bm = bm
        self.bvh = BVHTree.FromBMesh(bm)

    def hit(self, origin, direction):
        res = self.bvh.ray_cast(Vector(origin), Vector(direction).normalized())
        if res[0] is None:
            return None
        loc, face_normal, index = res[0], res[1], res[2]
        face = self.bm.faces[index]
        total = Vector((0, 0, 0))
        weight = 0.0
        for v in face.verts:
            w = 1.0 / (1e-6 + (v.co - loc).length_squared)
            total += v.normal * w
            weight += w
        smooth = (total / weight).normalized() if weight else face_normal
        if smooth.dot(face_normal) < 0.5:
            smooth = face_normal
        return loc, smooth, index, res[3]


def _inside(poly, pt) -> bool:
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > pt[1]) != (yj > pt[1]) and pt[0] < (xj - xi) * (pt[1] - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def _edge_distance(poly, pt) -> float:
    best = 1e9
    p = Vector(pt)
    for i in range(len(poly)):
        a, b = Vector(poly[i]), Vector(poly[(i + 1) % len(poly)])
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-12)))
        best = min(best, (p - (a + ab * t)).length)
    return best


def tessellate(outline, spacing: float):
    """Zerlegt ein Vieleck (u, v) in gleichmäßige Dreiecke (eingeschränkte Delaunay-Zerlegung): Randpunkte alle `spacing`, innen
    ein Gitter. Gibt (Punkte, Dreiecke) zurück."""
    from mathutils import geometry

    ring = []
    for a, b in zip(outline, list(outline[1:]) + [outline[0]]):
        d = Vector(b) - Vector(a)
        n = max(1, math.ceil(d.length / spacing))
        for j in range(n):
            ring.append(tuple(Vector(a) + d * (j / n)))
    pts = [Vector(p) for p in ring]
    us = [p[0] for p in ring]
    vs = [p[1] for p in ring]
    inner = []
    u = min(us) + spacing / 2
    while u < max(us):
        v = min(vs) + spacing / 2
        while v < max(vs):
            if _inside(ring, (u, v)) and _edge_distance(ring, (u, v)) >= 0.6 * spacing:
                inner.append(Vector((u, v)))
            v += spacing
        u += spacing
    verts = [Vector(p) for p in pts] + inner
    n_ring = len(ring)
    edges = [(i, (i + 1) % n_ring) for i in range(n_ring)]
    out_verts, _e, out_faces, _ov, _oe, _of = geometry.delaunay_2d_cdt(verts, edges, [list(range(n_ring))], 1, 1e-7)
    return [(v.x, v.y) for v in out_verts], [tuple(f) for f in out_faces if len(f) == 3]


def rounded(poly, radius: float, n: int = 4):
    """Rundet die Ecken eines Vielecks (Liste (u, v)) mit einer quadratischen Kurve."""
    pts = [Vector(p) for p in poly]
    out = []
    k = len(pts)
    for i in range(k):
        p, a, b = pts[i], pts[i - 1], pts[(i + 1) % k]
        d1, d2 = a - p, b - p
        trim = min(radius, 0.45 * d1.length, 0.45 * d2.length)
        q0 = p + d1.normalized() * trim
        q1 = p + d2.normalized() * trim
        for j in range(n + 1):
            t = j / n
            out.append(tuple((1 - t) ** 2 * q0 + 2 * (1 - t) * t * p + t * t * q1))
    return out


def polygon_strip(polyline, width: float, step: float):
    """Schmales Vieleck um eine Linie (für Rillen): Punkte alle `step` Meter links, dann rechts zurück."""
    pts = [Vector(p) for p in polyline]
    dense = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        count = max(1, int((b - a).length / step))
        for j in range(1, count + 1):
            dense.append(a + (b - a) * (j / count))
    left, right = [], []
    for i, p in enumerate(dense):
        t = (dense[min(i + 1, len(dense) - 1)] - dense[max(i - 1, 0)]).normalized()
        nrm = Vector((-t.y, t.x))
        left.append(tuple(p + nrm * width / 2))
        right.append(tuple(p - nrm * width / 2))
    return left + right[::-1]


def pocket(surf, outline, to_origin, direction, depth, floor_idx, rim_idx, edge=0.12, over=0.02):
    """Schneidkörper einer Mulde: Boden `depth` unter der Oberfläche (folgt ihr), Kappe `over` darüber.

    `outline` ist ein Vieleck in (u, v); `to_origin(u, v)` gibt den Ursprung des Strahls auf die Oberfläche, `direction` seine
    Richtung. Die Fläche wird in Dreiecke der Kantenlänge `edge` zerlegt, damit der Boden der Krümmung folgt. Gibt ein
    geschlossenes Netz zurück: Boden (floor_idx), Wände und Kappe (rim_idx).
    """
    pts, tris = tessellate(outline, edge)
    cu = sum(q[0] for q in outline) / len(outline)
    cv = sum(q[1] for q in outline) / len(outline)
    cache: dict = {}

    def probe(u, v):
        key = (round(u, 7), round(v, 7))
        if key not in cache:
            res = surf.hit(to_origin(u, v), direction)
            # Am Rand kann der Strahl knapp danebengehen (grobe Querschnitte): Punkt schrittweise zur Mitte ziehen
            for k in range(1, 25):
                if res is not None:
                    break
                res = surf.hit(to_origin(u + (cu - u) * 0.02 * k, v + (cv - v) * 0.02 * k), direction)
            if res is None:
                raise RuntimeError(f"Mulde: kein Treffer bei {u:.3f}, {v:.3f}")
            cache[key] = (res[0], res[1].normalized())
        return cache[key]

    # Eine Sehne über eine Wölbung liegt unter dem Blech: Die Kappe darf nirgends unter die Oberfläche tauchen, sonst bleibt
    # eine Insel Lack im Fenster stehen (Fehler am Kombi, 14.12.2026), und der Boden nirgends flacher als 8 mm unter sie.
    # Je Dreieck werden mehrere Stellen abgetastet; fehlt Abstand, wandert die betroffene Ecke nach (höchstens 8 Durchgänge).
    lows = []
    highs = []
    for u, v in pts:
        loc, nrm = probe(u, v)
        lows.append(loc - nrm * depth)
        highs.append(loc + nrm * over)
    weights = [(1 / 3, 1 / 3, 1 / 3), (0.5, 0.5, 0.0), (0.0, 0.5, 0.5), (0.5, 0.0, 0.5), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6)]
    samples = []
    for tri in tris:
        for w in weights:
            uu = sum(w[k] * pts[tri[k]][0] for k in range(3))
            vv = sum(w[k] * pts[tri[k]][1] for k in range(3))
            res = surf.hit(to_origin(uu, vv), direction)
            if res is not None:
                samples.append((tri, w, res[0], res[1].normalized()))
    for _ in range(8):
        moved = False
        for tri, w, loc, nrm in samples:
            hi = sum((highs[tri[k]] * w[k] for k in range(3)), Vector((0, 0, 0)))
            lo = sum((lows[tri[k]] * w[k] for k in range(3)), Vector((0, 0, 0)))
            gap_hi = (hi - loc).dot(nrm)  # Kappe über dem Blech (mindestens 6 mm)
            gap_lo = (loc - lo).dot(nrm)  # Boden unter dem Blech (mindestens 0,8 · depth)
            if gap_hi < 0.006:
                for k in range(3):
                    highs[tri[k]] = highs[tri[k]] + nrm * (0.006 - gap_hi + 0.002)
                moved = True
            if gap_lo < 0.8 * depth:
                for k in range(3):
                    lows[tri[k]] = lows[tri[k]] - nrm * (0.8 * depth - gap_lo + 0.001)
                moved = True
        if not moved:
            break
    solid = new_bm()
    low, high = [], []
    for k in range(len(pts)):
        low.append(solid.verts.new(lows[k]))
        high.append(solid.verts.new(highs[k]))
    count: dict = {}
    for tri in tris:
        for a, b in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
            key = (min(a, b), max(a, b))
            count[key] = count.get(key, 0) + 1
        ff = solid.faces.new([low[i] for i in tri][::-1])
        ff.material_index = floor_idx
        fc = solid.faces.new([high[i] for i in tri])
        fc.material_index = rim_idx
    for (a, b), c in count.items():
        if c == 1:
            w = solid.faces.new((low[a], low[b], high[b], high[a]))
            w.material_index = rim_idx
    bmesh.ops.recalc_face_normals(solid, faces=solid.faces)
    return solid


def union_all(parts: list):
    """Vereint Netze zu einem (ohne Boolean; die Teile dürfen sich überlappen, `boolean` löst das danach auf)."""
    out = new_bm()
    for part in parts:
        merge_into(out, part)
    return out


# ------------------------------------------------------------------------------------------------ Autos

CARS = {
    # Länge, Breite, Radradius, Achsabstand (vorn), Bodenfreiheit; Profile von hinten (-x) nach vorn (+x)
    "klein": dict(
        tire=0.195, length=3.9, width=1.74, r=0.30, axle=1.2, clear=0.17, belt=0.93, tumble=0.17, roof=1.47,
        top=[(-1.95, 0.86), (-1.9, 0.98), (-1.7, 1.18), (-1.4, 1.38), (-1.0, 1.455), (0.0, 1.47), (0.45, 1.40),
             (0.82, 0.97), (1.2, 0.93), (1.65, 0.85), (1.88, 0.73), (1.95, 0.63)],
        bot=[(-1.95, 0.36), (-1.78, 0.22), (-1.3, 0.17), (1.3, 0.17), (1.75, 0.22), (1.95, 0.33)],
        wind=(0.82, 0.08), rear=(-1.1, -1.83),
        body="hatch", nose=0.70, plate_z=0.42,
    ),
    "kombi": dict(
        tire=0.215, length=4.65, width=1.80, r=0.32, axle=1.4, clear=0.17, belt=0.96, tumble=0.17, roof=1.47,
        top=[(-2.325, 0.98), (-2.28, 1.12), (-2.15, 1.34), (-1.95, 1.455), (-1.0, 1.47), (0.15, 1.46), (0.55, 1.36),
             (0.98, 0.99), (1.4, 0.95), (2.0, 0.85), (2.25, 0.73), (2.325, 0.62)],
        bot=[(-2.325, 0.36), (-2.1, 0.22), (-1.5, 0.17), (1.5, 0.17), (2.05, 0.22), (2.325, 0.34)],
        wind=(0.98, 0.15), rear=(-1.95, -2.26),
        body="wagon", nose=0.72, plate_z=0.45,
    ),
    "limousine": dict(
        tire=0.215, length=4.7, width=1.82, r=0.32, axle=1.4, clear=0.17, belt=0.95, tumble=0.18, roof=1.44,
        top=[(-2.35, 0.90), (-2.3, 0.98), (-1.95, 1.0), (-1.62, 0.99), (-1.25, 1.18), (-0.85, 1.40), (-0.2, 1.445),
             (0.25, 1.43), (0.6, 1.30), (0.98, 0.98), (1.5, 0.94), (2.1, 0.83), (2.32, 0.72), (2.35, 0.66)],
        bot=[(-2.35, 0.38), (-2.15, 0.22), (-1.5, 0.17), (1.5, 0.17), (2.1, 0.22), (2.35, 0.34)],
        wind=(0.98, 0.18), rear=(-0.95, -1.5),
        body="sedan", nose=0.74, plate_z=0.45,
    ),
    "suv": dict(
        tire=0.245, length=4.5, width=1.86, r=0.37, axle=1.38, clear=0.24, belt=1.1, tumble=0.13, roof=1.66,
        top=[(-2.25, 1.10), (-2.2, 1.28), (-2.05, 1.58), (-1.8, 1.66), (-0.8, 1.675), (0.1, 1.66), (0.5, 1.5),
             (0.88, 1.13), (1.3, 1.1), (1.9, 1.03), (2.2, 0.93), (2.25, 0.82)],
        bot=[(-2.25, 0.40), (-2.05, 0.28), (-1.5, 0.24), (1.5, 0.24), (2.0, 0.28), (2.25, 0.38)],
        wind=(0.9, 0.12), rear=(-2.0, -2.2),
        body="suv", nose=0.95, plate_z=0.52,
    ),
    "van": dict(
        tire=0.225, length=5.4, width=2.0, r=0.34, axle=1.65, clear=0.22, belt=1.28, tumble=0.04, roof=2.38,
        top=[(-2.7, 2.30), (-2.64, 2.36), (-2.4, 2.39), (-0.5, 2.40), (1.1, 2.39), (1.45, 2.3), (1.95, 1.34),
             (2.1, 1.22), (2.45, 1.05), (2.65, 0.9), (2.7, 0.8)],
        bot=[(-2.7, 0.50), (-2.5, 0.34), (-2.0, 0.24), (2.0, 0.24), (2.5, 0.3), (2.7, 0.4)],
        wind=(1.95, 1.25), rear=(-2.4, -2.66),
        body="van", nose=1.02, plate_z=0.62,
    ),
}
CARS["taxi"] = dict(CARS["limousine"], body="taxi")


def car_stations(p, detail):
    L = p["length"] / 2
    keys = [p["wind"][0], p["wind"][1], p["rear"][0], p["rear"][1], p["wind"][0] - 0.15, p["rear"][0] + 0.15]
    ends = [L, L - 0.05, L - 0.16, L - 0.36, -L, -L + 0.05, -L + 0.16, -L + 0.36]
    if detail != "near":
        ends = [L, L - 0.2, -L, -L + 0.2]
    xs = set(round(v, 3) for v in keys + ends)
    step = 0.4 if detail == "near" else 0.9
    x = -L + 0.5
    while x < L - 0.5:
        xs.add(round(x, 3))
        x += step
    xs = sorted(xs)
    out = [xs[0]]
    gap = 0.1 if detail == "near" else 0.25
    for x in xs[1:]:
        if x - out[-1] >= gap or x in (L, -L):
            out.append(x)
    # Keine Querschnitte dicht an der Kante der Radkästen: Schnittkanten, die fast auf einem Netzring liegen, geben Splitter
    rim = p["axle"] + p["r"] + ARCH_CLEAR
    avoid = (rim, -rim, p["axle"] - p["r"] - ARCH_CLEAR, -(p["axle"] - p["r"] - ARCH_CLEAR))
    for i, x in enumerate(out):
        for a in avoid:
            if abs(x - a) < 0.04 and x not in (L, -L):
                out[i] = a + (0.04 if x >= a else -0.04)
    return sorted(set(out))


def set_crease(bm, edge, value):
    layer = bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
    edge[layer] = value


def car_skin(p, S, detail):
    """Karosserie als Loft aus Querschnitten (Blender: X vorn, Y links, Z oben). Gibt (Netz, Funktionen) zurück."""
    near = detail == "near"
    L = p["length"] / 2
    W = p["width"] / 2
    top = pchip(p["top"])
    bot = pchip(p["bot"])
    wind0, wind1 = p["wind"]
    rear0, rear1 = p["rear"]

    def cab(x):
        return min(smoothstep(wind0, wind1, x), smoothstep(rear1, rear0, x))

    nose = pchip([(-L, 0.8), (-L + 0.25, 0.96), (-L + 0.7, 1.0), (L - 0.7, 1.0), (L - 0.25, 0.95), (L, 0.8)])
    van = p["body"] == "van"

    def width(x):
        return W * nose(x)

    def belt_z(x):
        c = cab(x)
        zt = top(x)
        return (zt - 0.09) + (p["belt"] - (zt - 0.09)) * (min(1, c) if van else c)

    def ring(x):
        zt, zb, wv, c = top(x), bot(x), width(x), cab(x)
        zbelt = min(belt_z(x), zt - 0.04)
        zedge = zt - (0.035 + 0.04 * c)
        tum = p["tumble"]
        w_belt = wv * 0.975
        w_mid = wv * (0.975 - 0.35 * tum * c)
        w_edge = wv * (0.94 - tum * c)
        return [
            (0.0, zb),
            (wv * 0.78, zb),
            (wv * 0.965, zb + (zbelt - zb) * 0.1),
            (wv, zb + (zbelt - zb) * 0.52),
            (w_belt, zbelt),
            (w_mid, (zbelt + zedge) / 2),
            (w_edge, zedge),
            (w_edge * 0.5, zt - 0.004),
            (0.0, zt),
        ]

    xs = car_stations(p, detail)
    rings = [ring(x) for x in xs]
    if detail == "far":
        rings = [[r[0], r[1], r[3], r[4], r[6], r[8]] for r in rings]
    bm = new_bm()
    n_half = len(rings[0])
    grid = []
    for x, r in zip(xs, rings):
        verts = [bm.verts.new((x, -y, z)) for (y, z) in r]
        verts += [bm.verts.new((x, y, z)) for (y, z) in reversed(r[1:-1])]
        grid.append(verts)
    m = len(grid[0])
    clad = 1

    def seg(j):
        return j if j < n_half - 1 else 2 * n_half - 3 - j

    for i in range(len(grid) - 1):
        for j in range(m):
            k = (j + 1) % m
            f = bm.faces.new((grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]))
            sg = seg(j)
            mat = S["paint"]
            if sg == 0:
                mat = S["interior"]
            elif near and sg == 1:
                mat = S["plastic"]
            elif near and sg == 2 and clad >= 2:
                mat = S["plastic"]
            f.material_index = mat
    for g, flip in ((grid[0], False), (grid[-1], True)):
        faces = []
        top_i = n_half - 1
        for kk in range(1, top_i - 1):
            quad = [g[kk], g[kk + 1], g[m - kk - 1], g[m - kk]]
            faces.append((bm.faces.new(quad[::-1] if flip else quad), kk))
        tri = [g[top_i - 1], g[top_i], g[top_i + 1]]
        faces.append((bm.faces.new(tri[::-1] if flip else tri), top_i - 1))
        base = [g[0], g[m - 1], g[1]]
        faces.append((bm.faces.new(base[::-1] if flip else base), 0))
        for f, kk in faces:
            f.material_index = S["plastic"] if near and 1 <= kk <= 2 else (S["interior"] if kk == 0 else S["paint"])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if near:
        bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
        bm.edges.ensure_lookup_table()
        for j, val in ((4, 0.6), (m - 4, 0.6), (1, 1.0), (m - 1, 1.0), (2, 0.35), (m - 2, 0.35)):
            for i in range(len(grid) - 1):
                e = bm.edges.get((grid[i][j], grid[i + 1][j]))
                if e:
                    set_crease(bm, e, val)
        for ring_ in (grid[0], grid[-1]):
            for j in range(m):
                e = bm.edges.get((ring_[j], ring_[(j + 1) % m]))
                if e:
                    set_crease(bm, e, 1.0)
        out = subsurf(bm, 1)
        bm.free()
    else:
        out = bm
    return out, dict(top=top, bot=bot, width=width, cab=cab, belt=belt_z)


# ------------------------------------------------------------------------------------------------ Räder


def closed_lathe(profile, segments):
    """Dreht ein geschlossenes Profil (Liste (Radius, Abstand auf der Achse), Ende läuft zum Anfang zurück) um die Achse Y."""
    return lathe(list(profile) + [profile[0]], segments)


def wheel_geometry(r: float, b: float, detail: str, spokes: int = 5):
    """Ein Rad um die Y-Achse, Reifen mittig um y = 0, Außenseite nach +Y: Liste (Netz, Art, Farbe). b = ganze Reifenbreite.

    Der Reifen ist ein geschlossener Körper mit runder Schulter, zwei Längsrillen im Profil und geschlossener Innenseite.
    Die Felge sitzt mit Tiefe darin: Horn (Lippe) außen, Felgenbett zurückgesetzt, Speichen und Nabe dahinter, ein dunkler
    Teller (Bremsscheibe) schließt den Raum. Das Rad dreht sich um y = 0, der Reifenradius `r` bleibt das Maß fürs Fahrmodell.
    """
    parts = []
    rr = r * 0.64
    h = r - rr
    if detail == "near":
        segs = 16
        side = [(rr + 0.014, 0.42 * b), (rr + 0.45 * h, 0.5 * b), (r - 0.012, 0.43 * b)]
        tread = [(r, 0.33 * b), (r, 0.07 * b)]
        outer = side + tread
        inner = [(rad, -y) for rad, y in reversed(outer)]
        # Mitte: eine Längsrille (V-Profil, 7 mm tief); die Schulter ist gerundet (Flanke, Fase, Lauffläche)
        parts.append((closed_lathe(outer + [(r - 0.007, 0.0)] + inner, segs), "rubber", 0x141416))
        rim = [(rr + 0.004, 0.45 * b), (rr * 0.88, 0.24 * b), (rr * 0.8, -0.38 * b), (rr + 0.02, -0.4 * b)]
        parts.append((closed_lathe(rim, segs), "metal", 0xB9BCC2))
        hub = [(0.0, 0.26 * b), (rr * 0.17, 0.24 * b), (rr * 0.26, 0.2 * b), (rr * 0.26, 0.1 * b)]
        parts.append((lathe(hub, 8), "chrome", 0xC9CCD2))
        sp = new_bm()
        for i in range(spokes):
            a = i / spokes * math.tau + 0.3
            spoke = rbox((0, 0, 0), (rr * 0.66, 0.035, 0.06), 0.0, 1)
            for v in spoke.verts:
                v.co.x += rr * 0.6
                v.co.y = 0.21 * b
            xf_verts(spoke, Matrix.Rotation(a, 4, "Y"))
            merge_into(sp, spoke)
        parts.append((sp, "metal", 0xB9BCC2))
        # Zwei Teller schließen den Raum hinter den Speichen (vorn die dunkle Bremsscheibe, hinten die Innenseite)
        for y, sign, color in ((0.1 * b, 1, 0x4A4D52), (-0.38 * b, -1, 0x2A2C30)):
            plate = lathe([(0.0, y), (rr * 0.8, y)], 16)
            for f in plate.faces:
                if f.normal.y * sign < 0:
                    f.normal_flip()
            parts.append((plate, "metal", color))
        cal = rbox((rr * 0.6, 0.0, 0), (rr * 0.36, 0.05 * b, rr * 0.28), 0.0, 1)
        place(cal, (0, 0.14 * b, 0), None)
        parts.append((cal, "metal", 0x8A2020))
    else:
        segs = 8
        prof = [(r, -0.4 * b), (r, 0.4 * b), (rr * 0.9, 0.45 * b)]
        parts.append((closed_lathe(prof, segs), "rubber", 0x141416))
        parts.append((lathe([(0.0, 0.46 * b), (rr * 0.96, 0.44 * b)], segs), "metal", 0xA8ACB2))
    return parts


def mirror_y(bm):
    xf_verts(bm, Matrix.Scale(-1, 4, (0, 1, 0)))
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return bm


def text_mesh(text: str, size: float, depth: float):
    """Schrift als Netz, Ebene XY, zentriert."""
    curve = bpy.data.curves.new("txt", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth / 2
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    obj = bpy.data.objects.new("txt", curve)
    bpy.context.scene.collection.objects.link(obj)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    mesh = bpy.data.meshes.new_from_object(ev)
    bpy.data.objects.remove(obj)
    bpy.data.curves.remove(curve)
    bm = new_bm()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    return bm


# ------------------------------------------------------------------------------------------------ Auto bauen


class Built:
    """Ergebnis eines Modells: Körper (Asm), Räder (Liste (Asm, Mitte, Seite)), Zusatzangaben und Prüfwerte."""

    def __init__(self, body: Asm):
        self.body = body
        self.wheels: list[dict] = []
        self.extra: dict = {}
        self.checks: dict = {}
        self.reference = None  # Körper vor den Mulden (für die Tiefenprüfung)


def side_panes(p, top):
    """Seitenscheiben als Vielecke im Seitenriss (x, z): vorn zuerst. Zwischen den Scheiben bleibt die B-Säule (0,12 m)."""
    w0, w1 = p["wind"]
    r0, r1 = p["rear"]
    belt, roof = p["belt"], p["roof"]
    ztop = roof - 0.115
    zb = belt + 0.04
    t = (ztop - belt) / (roof - belt)
    xa_top = w0 + (w1 - w0) * t - 0.07
    xa_bot = w0 - 0.07
    body = p["body"]
    if body == "van":
        xb = w0 - 0.95
        xf = w1 + 0.45
        return [[(xa_bot - 0.14, zb), (xb, zb), (xb, top(xb) - 0.2), (xf, top(xf) - 0.24)]]
    xb = w0 - 0.95
    gap = 0.06
    front = [(xa_bot, zb), (xb + gap, zb), (xb + gap, ztop), (xa_top, ztop)]
    if body in ("sedan", "taxi"):
        back_b, back_t = r1 + 0.22, r0 + 0.06
    elif body == "wagon":
        back_b, back_t = r1 + 0.12, r0 + 0.06
    else:
        back_b, back_t = r1 + 0.14, r0 + 0.06
    rear = [(xb - gap, zb), (back_b, zb), (back_t, ztop), (xb - gap, ztop)]
    return [front, rear]


def decimate(bm, target: int, slots: int = 48):
    """Vereinfacht ein geschlossenes Netz auf etwa `target` Dreiecke (Kanten zusammenziehen, spiegelsymmetrisch in Y)."""
    obj, mesh, keep = _object_of(bm, "d", slots)
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max(0.02, min(1.0, target / max(1, sum(len(f.verts) - 2 for f in bm.faces))))
    mod.use_collapse_triangulate = True
    mod.use_symmetry = True
    mod.symmetry_axis = "Y"
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    res = new_bm()
    res.from_mesh(out)
    bpy.data.objects.remove(obj)
    for m in (mesh, out):
        bpy.data.meshes.remove(m)
    bpy.data.materials.remove(keep)
    bmesh.ops.remove_doubles(res, verts=res.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(res, dist=1e-4, edges=res.edges)
    res.verts.index_update()
    seen = set()
    extra = []
    for f in res.faces:
        key = tuple(sorted(v.index for v in f.verts))
        if key in seen:
            extra.append(f)
        seen.add(key)
    if extra:
        bmesh.ops.delete(res, geom=extra, context="FACES_ONLY")
    bmesh.ops.recalc_face_normals(res, faces=res.faces)
    return res


FAR_BODY_TRIANGLES = 520


def make_car(name: str, p: dict, detail: str) -> Built:
    """Auto. Die ferne Stufe ist der vereinfachte nahe Körper (Fenster, Lichter und Kennzeichen bleiben als Farbflächen)."""
    if detail == "near":
        return _make_car(name, p, "near", "near")
    out = _make_car(name, p, "near", "far")
    out.body.bm = _simplified(out.body.bm)
    out.reference = None
    return out


def _simplified(bm):
    res = decimate(bm, FAR_BODY_TRIANGLES)
    bm.free()
    return res


def _make_car(name: str, p: dict, detail: str, wheels_detail: str) -> Built:
    near = detail == "near"
    asm = Asm(f"{name}-{detail}")
    L, W = p["length"] / 2, p["width"] / 2
    r, axle, clear = p["r"], p["axle"], p["clear"]
    body_type = p["body"]
    w0, w1 = p["wind"]
    r0, r1 = p["rear"]
    belt = p["belt"]
    S = {
        "paint": asm.slot("paint", 0xFFFFFF),
        "plastic": asm.slot("plastic", 0x151618),
        "interior": asm.slot("interior", 0x0B0B0C),
        "seal": asm.slot("plastic", 0x0A0A0B),
        "glass": asm.slot("glass", 0x10161C),
        "lens_f": asm.slot("light_front", 0xFFF3D6),
        "lens_r": asm.slot("light_rear", 0xE01810),
        "grille": asm.slot("plastic", 0x0C0D0E),
        "plate": asm.slot("plate", 0xE8E8E0),
        "glyph": asm.slot("plate", 0x1A1A1C),
        "chrome": asm.slot("chrome", 0xB8BCC2),
        "metal": asm.slot("metal", 0xA0A4AA),
        "blue": asm.slot("plate", 0x1F3FA0),
    }
    skin, funcs = car_skin(p, S, detail)
    top, bot, width, cab = funcs["top"], funcs["bot"], funcs["width"], funcs["cab"]
    edge = 0.3 if near else 1.2
    nslots = 48

    # ---- Radkästen: Zylinder ausschneiden, Wand und Boden des Radhauses bleiben stehen (dunkel)
    cut = new_bm()
    for sx in (1, -1):
        for sy in (1, -1):
            tb = tube((sx * axle, sy * (W - 0.42), r), (sx * axle, sy * (W + 0.2), r), r + ARCH_CLEAR, r + ARCH_CLEAR, 28 if near else 8)
            for f in tb.faces:
                f.material_index = S["interior"]
            merge_into(cut, tb)
    for f in cut.faces:
        f.material_index = S["interior"]
    if near:
        body = boolean(skin, cut, "DIFFERENCE", nslots, tidy=1.2e-3)
        skin.free()
    else:
        bmesh.ops.triangulate(skin, faces=skin.faces)
        bmesh.ops.remove_doubles(skin, verts=skin.verts, dist=1.2e-3)
        bmesh.ops.dissolve_degenerate(skin, dist=1.2e-3, edges=skin.edges)
        bmesh.ops.recalc_face_normals(skin, faces=skin.faces)
        body = skin  # ferne Stufe ohne Radkästen: die Räder sitzen als dunkle Scheiben im Blech (spart etwa 250 Dreiecke)
    cut.free()
    surf = Surface(body)
    ref = body.copy()  # Körper vor den Mulden: Maßstab für die Tiefenprüfung

    # ---- Mulden: Fenster, Leuchten, Grill, Kennzeichen, Rillen
    cutters = []
    glyphs = []
    blues = []
    grooves = []
    tum = p["tumble"]

    def inner_w(x):
        return width(x) * (0.94 - tum * cab(x)) - 0.10

    def side_to(sy):
        return lambda u, v: (u, sy * (W + 1), v)

    def top_to(u, v):
        return (u, v, 4.0)

    def front_to(u, v):
        return (L + 1, u, v)

    def rear_to(u, v):
        return (-L - 1, u, v)

    glass_depth = GLASS_DEPTH if near else 0.014
    # Gewölbte Scheiben brauchen feine Dreiecke: Eine Sehne über eine Wölbung (Haubenkante, Dachbogen) stünde sonst aus dem Blech
    fine = 0.11 if near else 0.45
    for poly in side_panes(p, top):
        for sy in (1, -1):
            cutters.append(pocket(surf, rounded(poly, 0.07, 2 if near else 1), side_to(sy), (0, -sy, 0), glass_depth, S["glass"], S["seal"], 0.24 if body_type == "van" and near else (0.15 if near else edge)))
    xw_a, xw_b = w0 - 0.045, w1 + 0.07
    wsh = [(xw_a, -(inner_w(xw_a) - 0.02)), (xw_a, inner_w(xw_a) - 0.02), (xw_b, inner_w(xw_b) - 0.02), (xw_b, -(inner_w(xw_b) - 0.02))]
    cutters.append(pocket(surf, rounded(wsh, 0.08, 2 if near else 1), top_to, (0, 0, -1), glass_depth, S["glass"], S["seal"], fine))
    if body_type != "van":
        xr_a, xr_b = r1 + 0.07, r0 - 0.07
        rg = [(xr_a, -(inner_w(xr_a) - 0.02)), (xr_a, inner_w(xr_a) - 0.02), (xr_b, inner_w(xr_b) - 0.02), (xr_b, -(inner_w(xr_b) - 0.02))]
        cutters.append(pocket(surf, rounded(rg, 0.08, 2 if near else 1), top_to, (0, 0, -1), glass_depth, S["glass"], S["seal"], fine))
    else:
        # Fenster in den Hecktüren
        for sy in (1, -1):
            y0, y1 = sorted((sy * 0.1 * W, sy * 0.86 * W))
            rg = [(y0, 1.5), (y1, 1.5), (y1, 2.05), (y0, 2.05)]
            cutters.append(pocket(surf, rounded(rg, 0.06, 2 if near else 1), rear_to, (1, 0, 0), glass_depth, S["glass"], S["seal"], fine))

    zt_f, zt_r = top(L), top(-L)
    zb_f = bot(L)
    if body_type == "van":
        lf = [(0.52 * W, zb_f + 0.3), (0.78 * W, zb_f + 0.3), (0.78 * W, zb_f + 0.46), (0.52 * W, zb_f + 0.44)]
        lr = [(0.62 * W, 0.85), (0.8 * W, 0.85), (0.8 * W, 1.55), (0.62 * W, 1.55)]
    elif body_type == "suv":
        lf = [(0.42 * W, zt_f - 0.2), (0.75 * W, zt_f - 0.2), (0.75 * W, zt_f - 0.03), (0.42 * W, zt_f - 0.075)]
        lr = [(0.5 * W, zt_r - 0.34), (0.77 * W, zt_r - 0.34), (0.77 * W, zt_r - 0.07), (0.5 * W, zt_r - 0.1)]
    else:
        lf = [(0.4 * W, zt_f - 0.185), (0.75 * W, zt_f - 0.165), (0.75 * W, zt_f - 0.03), (0.4 * W, zt_f - 0.07)]
        lr = [(0.45 * W, zt_r - 0.3), (0.77 * W, zt_r - 0.3), (0.77 * W, zt_r - 0.065), (0.45 * W, zt_r - 0.1)]

    def lamp(poly, front, floor):
        for sy in (1, -1):
            cs = [(sy * c[0], c[1]) for c in poly]
            if sy < 0:
                cs = cs[::-1]
            cutters.append(
                pocket(surf, rounded(cs, 0.035, 2 if near else 1), front_to if front else rear_to, (-1, 0, 0) if front else (1, 0, 0), 0.013, floor, S["seal"], 0.1 if near else 0.3)
            )

    lamp(lf, True, S["lens_f"])
    lamp(lr, False, S["lens_r"])

    gw = 0.27 * W
    gz0 = zt_f - 0.2 if body_type != "van" else zb_f + 0.46
    gz1 = gz0 + (0.1 if body_type != "van" else 0.26)
    slats: list = []
    if near:
        grille = [(-gw, gz0), (gw, gz0), (gw, gz1), (-gw, gz1)]
        cutters.append(pocket(surf, rounded(grille, 0.012, 2), front_to, (-1, 0, 0), 0.012, S["grille"], S["seal"], 0.1))
        # Kennzeichen: Mulde mit weißem Boden, die Zeichen sind kleine dunkle Mulden darin
        rng = random.Random(f"{name}-plate")
        for front in (True, False):
            pz = p["plate_z"] + (0 if front else 0.12)
            to = front_to if front else rear_to
            d = (-1, 0, 0) if front else (1, 0, 0)
            plate_poly = [(-0.26, pz - 0.055), (0.26, pz - 0.055), (0.26, pz + 0.055), (-0.26, pz + 0.055)]
            cutters.append(pocket(surf, rounded(plate_poly, 0.008, 2), to, d, 0.007, S["plate"], S["seal"], 0.6))
            blue = [(-0.26, pz - 0.055), (-0.215, pz - 0.055), (-0.215, pz + 0.055), (-0.26, pz + 0.055)]
            blues.append(pocket(surf, blue, to, d, 0.0085, S["blue"], S["seal"], 0.5))
            for k in range(5):
                cx = -0.15 + k * 0.075 + (0.04 if k > 1 else 0)
                hgt = rng.choice((0.062, 0.062, 0.05))
                gl = [(cx - 0.02, pz - hgt / 2), (cx + 0.02, pz - hgt / 2), (cx + 0.02, pz + hgt / 2), (cx - 0.02, pz + hgt / 2)]
                glyphs.append(pocket(surf, gl, to, d, 0.0085, S["glyph"], S["glyph"], 0.5, over=0.02))

        # Türfugen und Klappenfugen: schmale Rillen auf dem Blech
        z_lo, z_hi = clear + 0.2, belt + 0.0
        xb = w0 - 0.95
        x_f0 = w0 - 0.3
        x_r0 = max(xb - 0.95, -axle + r + 0.17)
        seams = [x_f0, xb] + ([x_r0] if body_type != "van" else [-0.9])
        for sx_ in seams:
            for sy in (1, -1):
                line = polygon_strip([(sx_, z_lo), (sx_, z_hi)], GROOVE_WIDTH, 0.35)
                grooves.append(pocket(surf, line, side_to(sy), (0, -sy, 0), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        for sy in (1, -1):
            line = polygon_strip([(w0 + 0.1, sy * 0.66 * W), (L - 0.5, sy * 0.66 * W)], GROOVE_WIDTH, 0.35)
            grooves.append(pocket(surf, line, top_to, (0, 0, -1), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        line = polygon_strip([(L - 0.5, -0.66 * W), (L - 0.5, 0.66 * W)], GROOVE_WIDTH, 0.35)
        grooves.append(pocket(surf, line, top_to, (0, 0, -1), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        line = polygon_strip([(w0 + 0.1, -0.66 * W), (w0 + 0.1, 0.66 * W)], GROOVE_WIDTH, 0.35)
        grooves.append(pocket(surf, line, top_to, (0, 0, -1), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        # Heckklappe
        if body_type in ("hatch", "wagon", "suv", "van"):
            zlo = bot(-L) + 0.22
            ztp = top(-L) - 0.04
            line = polygon_strip([(-0.7 * W, ztp), (-0.7 * W, zlo), (0.7 * W, zlo), (0.7 * W, ztp)], GROOVE_WIDTH, 0.35)
            grooves.append(pocket(surf, line, rear_to, (1, 0, 0), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        elif body_type in ("sedan", "taxi"):
            line = polygon_strip([(-0.7 * W, top(-L) - 0.02), (0.7 * W, top(-L) - 0.02)], GROOVE_WIDTH, 0.35)
            grooves.append(pocket(surf, line, rear_to, (1, 0, 0), GROOVE_DEPTH, S["seal"], S["seal"], 0.3, over=0.03))
        # Grillstäbe
        for k in range(3):
            zc = gz0 + (k + 1) * (gz1 - gz0) / 4
            slats.append((zc, gw))
    # Einzeln nacheinander: Sammelschnitte mit überlappenden Körpern geben bei der genauen Rechnung Doppelflächen
    for k, piece in enumerate(cutters + blues + glyphs + grooves):
        body = safe_cut(body, piece, nslots, f"{body_type}:{k}")
        piece.free()
    surf = Surface(body)

    # ---- Anbauteile: werden mit dem Körper vereinigt
    attach = []
    mirrors: list[list[float]] = []  # Mitten der Außenspiegel (Szenenkoordinaten): Die Prüfung "kein Lack im Fenster" nimmt sie aus
    if near:
        xm = w0 - 0.2 + (0.05 if body_type == "van" else 0)
        zm = belt + 0.07
        wside = width(xm) * 0.975
        for sy in (1, -1):
            big = body_type == "van"
            yc = sy * (wside + (0.14 if big else 0.1))
            mirrors.append(scene_pos(Vector((xm - 0.02, yc, zm))))
            housing = rbox((xm - 0.02, yc, zm), (0.12, 0.17 if not big else 0.12, 0.13 if not big else 0.3), 0.035, 2)
            for f in housing.faces:
                f.material_index = S["paint"]
            attach.append(housing)
            face = rbox((xm - 0.077, yc, zm), (0.012, 0.14 if not big else 0.1, 0.095 if not big else 0.24), 0.004)
            for f in face.faces:
                f.material_index = S["glass"]
            attach.append(face)
            stalk = rbox((xm + 0.03, sy * (wside + 0.015), zm - 0.05), (0.07, 0.1, 0.05), 0.012)
            for f in stalk.faces:
                f.material_index = S["plastic"]
            attach.append(stalk)
        hz = belt - 0.075
        handles = [xb + 0.3]
        if body_type != "van":
            handles.append(xb - 0.65)
        for hx in handles:
            for sy in (1, -1):
                res = surf.hit((hx, sy * (W + 1), hz), (0, -sy, 0))
                if res:
                    hb = rbox((hx, res[0].y + sy * 0.006, hz), (0.17, 0.03, 0.032), 0.01, 1)
                    for f in hb.faces:
                        f.material_index = S["paint"]
                    attach.append(hb)
        ex = tube((-L + 0.12, 0.32 * W, 0.26), (-L - 0.03, 0.32 * W, 0.26), 0.034, 0.034, 12)
        for f in ex.faces:
            f.material_index = S["chrome"]
        attach.append(ex)
        if body_type in ("wagon", "suv"):
            for sy in (1, -1):
                ya = sy * 0.36 * W
                a = surf.hit((r0 + 0.3, ya, 4.0), (0, 0, -1))
                e = surf.hit((w1 - 0.15, ya, 4.0), (0, 0, -1))
                if a and e:
                    pa, pe = a[0] + Vector((0, 0, 0.045)), e[0] + Vector((0, 0, 0.045))
                    rail = tube(pa, pe, 0.015, 0.015, 8)
                    for f in rail.faces:
                        f.material_index = S["metal"]
                    attach.append(rail)
                    for q in (a[0] + Vector((0.1, 0, 0)), e[0] - Vector((0.1, 0, 0))):
                        res = surf.hit((q.x, ya, 4.0), (0, 0, -1))
                        if res:
                            post = tube(res[0] - Vector((0, 0, 0.004)), res[0] + Vector((0, 0, 0.047)), 0.012, 0.012, 6)
                            for f in post.faces:
                                f.material_index = S["metal"]
                            attach.append(post)
        if body_type in ("sedan", "taxi", "hatch", "suv"):
            res = surf.hit((r0 + 0.15, 0.0, 4.0), (0, 0, -1))
            if res:
                fin = rbox((res[0].x, 0, res[0].z + 0.02), (0.13, 0.05, 0.05), 0.015, 1)
                for f in fin.faces:
                    f.material_index = S["plastic"]
                attach.append(fin)
        if body_type == "taxi":
            xs_ = (w1 + r0) / 2 + 0.1
            res = surf.hit((xs_, 0.0, 4.0), (0, 0, -1))
            if res:
                z0 = res[0].z
                base = rbox((xs_, 0, z0 + 0.02), (0.2, 0.46, 0.04), 0.008)
                for f in base.faces:
                    f.material_index = S["plastic"]
                attach.append(base)
                sign = rbox((xs_, 0, z0 + 0.085), (0.17, 0.52, 0.1), 0.03, 2)
                sign_slot = asm.slot("sign", 0xFFE9A8)
                for f in sign.faces:
                    f.material_index = sign_slot
                attach.append(sign)
        if body_type == "van":
            bump = rbox((-L - 0.03, 0, 0.5), (0.1, W * 1.5, 0.1), 0.02, 1)
            for f in bump.faces:
                f.material_index = S["plastic"]
            attach.append(bump)
        for k, piece in enumerate(attach):
            vol = signed_volume(body)
            before = open_edge_count(body)
            res = boolean(body, piece, "UNION", nslots)
            if open_edge_count(res) > before or not (0.98 * vol < signed_volume(res) < 1.2 * vol):
                res.free()
                SKIPPED.append(f"union:{body_type}:{k}")
            else:
                body.free()
                body = res
            piece.free()
    bmesh.ops.remove_doubles(body, verts=body.verts, dist=1e-6)
    bmesh.ops.dissolve_degenerate(body, dist=1e-6, edges=body.edges)
    bmesh.ops.recalc_face_normals(body, faces=body.faces)
    surf = Surface(body)

    # ---- Dinge, die nur aufliegen und nichts berühren: Grillstäbe, Schrift
    for zc, half in slats:
        sl = rbox((0, 0, 0), (0.008, 2 * half - 0.04, 0.012), 0.0)
        res = surf.hit((L + 1, 0.0, zc), (-1, 0, 0))
        if res:
            place(sl, (res[0].x - 0.004, 0, zc))
            asm.add(sl, "chrome", 0xB8BCC2)
        else:
            sl.free()
    if near and body_type == "taxi":
        xs_ = (w1 + r0) / 2 + 0.1
        res = surf.hit((xs_, 0.0, 4.0), (0, 0, -1))
        if res:
            zc = res[0].z + 0.085
            for sgn in (1, -1):
                txt = text_mesh("TAXI", 0.07, 0.004)
                bmesh.ops.remove_doubles(txt, verts=txt.verts, dist=1e-5)
                rot = Matrix(((0, 0, sgn), (sgn, 0, 0), (0, 1, 0)))
                xf_verts(txt, Matrix.Translation((xs_ + sgn * 0.0865, 0, zc)) @ rot.to_4x4())
                asm.add(txt, "plastic", 0x151618)

    tmp_mesh = _to_mesh(body)
    asm.bm.from_mesh(tmp_mesh)
    bpy.data.meshes.remove(tmp_mesh)
    body.free()
    out = Built(asm)
    out.reference = ref

    # ---- Räder
    tw = p["tire"]  # ganze Reifenbreite (m)
    wy = W - FENDER_GAP - tw / 2  # Außenflanke 25 mm hinter der Kotflügelkante
    spec = []
    for sx, fid in ((1, "f"), (-1, "r")):
        for sy, sid in ((1, "l"), (-1, "r")):
            spec.append(dict(id=fid + sid, x=sx * axle, y=sy * wy, z=r, r=r, steer=sx > 0, side=sid))
    for w in spec:
        parts = wheel_geometry(r, tw, wheels_detail)
        wasm = Asm(f"wheel-{w['id']}-{wheels_detail}")
        for wb, kind, color in parts:
            if w["y"] < 0:
                mirror_y(wb)
            xf_verts(wb, Matrix.Rotation(math.pi / 8 * (1 if w["x"] > 0 else 3), 4, "Y"))
            wasm.add(wb, kind, color)
        out.wheels.append(dict(spec=w, asm=wasm))
    out.extra = dict(length=p["length"], width=p["width"], height=p["roof"], wheelbase=2 * axle, track=2 * wy, wheelRadius=r, tireWidth=tw, mirrors=mirrors)
    return out


def _to_mesh(bm):
    mesh = bpy.data.meshes.new("tmp")
    bm.to_mesh(mesh)
    return mesh


# ------------------------------------------------------------------------------------------------ Fahrrad und Roller
# Zweiräder: Rahmen fest, Vorderrad und Hinterrad als eigene Teile (Drehpunkt in der Radmitte), Gabel mit Lenker als
# eigener Teil (Drehpunkt am Steuerrohr, Achse entlang des Rohres).


def spoked_wheel(r_out, tube_r, spokes, near, rim_color=0xB9BCC2, tyre_color=0x1A1A1C):
    """Speichenrad um die Y-Achse, Mitte im Ursprung. Gibt Liste (Netz, Art, Farbe) zurück."""
    out = []
    segs = 24 if near else 12
    out.append((ring_torus(r_out - tube_r, tube_r, segs, 6 if near else 4), "rubber", tyre_color))
    out.append((ring_torus(r_out - tube_r * 2 - 0.004, 0.0075, segs, 4), "metal", rim_color))
    out.append((tube((0, -0.045, 0), (0, 0.045, 0), 0.022, 0.022, 10 if near else 5), "metal", 0xA0A4AA))
    if near:
        sp = new_bm()
        r_rim = r_out - tube_r * 2 - 0.004
        for i in range(spokes):
            a = i / spokes * math.tau
            off = 0.03 if i % 2 == 0 else -0.03
            p0 = Vector((math.cos(a) * 0.02, off, math.sin(a) * 0.02))
            p1 = Vector((math.cos(a + 0.18) * r_rim, 0, math.sin(a + 0.18) * r_rim))
            merge_into(sp, tube(p0, p1, 0.0028, 0.0028, 3, caps=False))
        out.append((sp, "metal", 0xC8CBD0))
    return out


def make_bike(detail: str) -> Built:
    near = detail == "near"
    asm = Asm(f"bike-{detail}")
    fork = Asm(f"bike-fork-{detail}")
    crank = Asm(f"bike-crank-{detail}")
    r = 0.34
    rear, front = Vector((-0.53, 0, r)), Vector((0.53, 0, r))
    bb = Vector((-0.06, 0, 0.30))
    # Sattelhöhe passend zur Beinlänge der Figur (Hüfte ~0,94 m, Bein 0,77 m bis zum Knöchel): Sattel oben bei 0,85 m
    seat = Vector((-0.2, 0, 0.72))
    head_top = Vector((0.4, 0, 0.86))
    head_low = Vector((0.45, 0, 0.64))
    fr = 0.0235 if near else 0.03
    sides = 8 if near else 4
    for a_, b_ in ((bb, seat), (seat, head_top), (bb, head_low)):
        asm.add(tube(a_, b_, fr, fr, sides), "paint", 0xFFFFFF)
    for sy in (1, -1):
        asm.add(tube(bb + Vector((0, sy * 0.05, 0)), rear + Vector((0, sy * 0.055, 0)), fr * 0.7, fr * 0.7, sides), "paint", 0xFFFFFF)
        asm.add(tube(seat + Vector((0, sy * 0.02, 0)), rear + Vector((0, sy * 0.055, 0)), fr * 0.6, fr * 0.6, sides), "paint", 0xFFFFFF)
        # Gabel: eigener Teil
        fork.add(tube(head_low + Vector((0, sy * 0.03, 0)), front + Vector((0, sy * 0.05, 0)), fr * 0.65, fr * 0.55, sides), "metal", 0xA6AAB0)
    fork.add(tube(head_low + Vector((0, -0.03, 0)), head_low + Vector((0, 0.03, 0)), fr * 0.65, fr * 0.65, sides), "metal", 0xA6AAB0)
    fork.add(tube(head_low, head_top, 0.017, 0.017, 6), "metal", 0xB0B4BA)
    # Sattel, Stütze
    asm.add(tube(seat, (-0.2, 0, 0.80), 0.014, 0.014, 6), "metal", 0xB0B4BA)
    asm.add(rbox((-0.22, 0, 0.825), (0.27, 0.13, 0.045), 0.02, 2 if near else 1), "plastic", 0x2A2420)
    # Lenker (an der Gabel)
    fork.add(tube((0.4, 0, 0.86), (0.36, 0, 0.98), 0.014, 0.014, 6), "metal", 0xB0B4BA)
    bar = polyline_tube([(0.31, -0.29, 0.965), (0.345, -0.22, 0.99), (0.36, 0, 0.995), (0.345, 0.22, 0.99), (0.31, 0.29, 0.965)], 0.0105, 6 if near else 4)
    fork.add(bar, "metal", 0xB0B4BA)
    for sy in (1, -1):
        fork.add(tube((0.31, sy * 0.2, 0.975), (0.285, sy * 0.3, 0.963), 0.0165, 0.0165, 8 if near else 4), "rubber", 0x1C1C1E)
        if near:
            fork.add(tube((0.335, sy * 0.19, 0.99), (0.27, sy * 0.19, 0.96), 0.006, 0.004, 4), "plastic", 0x151618)
    fork.add(sphere((0.43, 0, 0.84), 0.04, 10 if near else 5, 6 if near else 3, (1.3, 1, 1)), "light_front", 0xFFF1CF)
    # Kurbel, Pedale, Kettenblatt, Kette
    asm.add(tube((bb.x, -0.08, bb.z), (bb.x, 0.08, bb.z), 0.015, 0.015, 8), "metal", 0x8A8E94)
    if near:
        # Kurbeln mit Pedalen: eigener Teil um die Tretlagerachse (Ursprung des Teils = Tretlager), Ruhelage waagerecht
        # (rechts vorn, links hinten); der Browser dreht sie mit der Fahrt.
        for sy, dx in ((1, -0.17), (-1, 0.17)):
            crank.add(tube((0, sy * 0.085, 0), (dx, sy * 0.085, 0), 0.011, 0.011, 6), "metal", 0x8A8E94)
            crank.add(rbox((dx, sy * 0.13, 0), (0.1, 0.07, 0.02), 0.005), "plastic", 0x151618)
        ring_ = lathe([(0.075, 0.07), (0.075, 0.075), (0.02, 0.075)], 14)
        xf_verts(ring_, Matrix.Translation((bb.x, 0, bb.z)))
        asm.add(ring_, "metal", 0x9A9EA4)
        chain = polyline_tube([(bb.x, 0.072, bb.z + 0.075), (rear.x, 0.072, rear.z + 0.032), (rear.x, 0.072, rear.z - 0.032), (bb.x, 0.072, bb.z - 0.075), (bb.x, 0.072, bb.z + 0.075)], 0.006, 4)
        asm.add(chain, "plastic", 0x25272B)
        asm.add(arc_sweep(rear.x, rear.z, r + 0.012, r + 0.03, 0.04, 20, 170, 10), "paint", 0xFFFFFF)
        asm.add(rbox((-0.62, 0, 0.62), (0.3, 0.12, 0.012), 0.004), "metal", 0x8A8E94)
        for sy in (1, -1):
            asm.add(tube((-0.55, sy * 0.05, 0.62), rear + Vector((0, sy * 0.05, 0)), 0.006, 0.006, 4), "metal", 0x8A8E94)
    asm.add(rbox((-0.62, 0, 0.5), (0.05, 0.05, 0.03), 0.008), "light_rear", 0xE01810)
    out = Built(asm)
    out.extra = dict(length=1.8, width=0.6, height=1.0, wheelbase=1.06, track=0.0, wheelRadius=r)
    for wid, ctr in (("front", front), ("rear", rear)):
        wasm = Asm(f"bike-wheel-{wid}-{detail}")
        for mesh, kind, color in spoked_wheel(r, 0.028, 16, near):
            wasm.add(mesh, kind, color)
        out.wheels.append(dict(spec=dict(id=wid, x=ctr.x, y=0.0, z=ctr.z, r=r, steer=(wid == "front"), side="c"), asm=wasm))
    out.fork = fork
    out.crank = crank
    out.crank_at = bb
    out.extra["steer"] = dict(pivot=[head_low.x, head_low.z, 0.0], axis=[head_top.x - head_low.x, head_top.z - head_low.z, 0.0])
    return out


def make_scooter(detail: str) -> Built:
    near = detail == "near"
    asm = Asm(f"escooter-{detail}")
    fork = Asm(f"escooter-fork-{detail}")
    r = 0.11
    asm.add(rbox((-0.02, 0, 0.13), (0.78, 0.17, 0.05), 0.02, 2 if near else 1), "paint", 0xFFFFFF)
    asm.add(rbox((-0.02, 0, 0.158), (0.6, 0.14, 0.012), 0.004), "plastic", 0x1C1D20)
    for x in (-0.45, 0.46):
        for sy in (1, -1):
            asm.add(tube((x, sy * 0.04, r), (x, sy * 0.065, r), 0.015, 0.015, 8 if near else 4), "plastic", 0x151618)
    fork.add(tube((0.4, 0, 0.14), (0.36, 0, 1.04), 0.0205, 0.0205, 10 if near else 5), "paint", 0xFFFFFF)
    fork.add(tube((0.385, 0, 0.55), (0.382, 0, 0.59), 0.03, 0.03, 8 if near else 4), "metal", 0xA6AAB0)
    fork.add(tube((0.36, -0.25, 1.05), (0.36, 0.25, 1.05), 0.0165, 0.0165, 8 if near else 4), "metal", 0xB0B4BA)
    for sy in (1, -1):
        fork.add(tube((0.36, sy * 0.19, 1.05), (0.36, sy * 0.27, 1.05), 0.021, 0.021, 8 if near else 4), "rubber", 0x1C1C1E)
    fork.add(rbox((0.37, 0, 1.075), (0.07, 0.12, 0.03), 0.01), "plastic", 0x151618)
    fork.add(rbox((0.395, 0, 0.19), (0.06, 0.08, 0.06), 0.015), "paint", 0xFFFFFF)
    fork.add(sphere((0.42, 0, 0.96), 0.03, 8 if near else 5, 5 if near else 3, (0.7, 1.3, 1.3)), "light_front", 0xFFF1CF)
    if near:
        asm.add(arc_sweep(-0.45, r, r + 0.012, r + 0.034, 0.05, 15, 165, 10), "paint", 0xFFFFFF)
        asm.add(tube((-0.2, 0.0, 0.09), (-0.28, 0.0, 0.02), 0.01, 0.01, 6), "metal", 0x8A8E94)
        asm.add(rbox((0.405, 0, 0.9), (0.03, 0.07, 0.03), 0.008), "plastic", 0x151618)
    asm.add(rbox((-0.5, 0, 0.19), (0.03, 0.07, 0.025), 0.008), "light_rear", 0xE01810)
    out = Built(asm)
    out.extra = dict(length=1.2, width=0.55, height=1.1, wheelbase=0.91, track=0.0, wheelRadius=r)
    for wid, x in (("front", 0.46), ("rear", -0.45)):
        wasm = Asm(f"escooter-wheel-{wid}-{detail}")
        wasm.add(ring_torus(r - 0.03, 0.03, 16 if near else 8, 6 if near else 4), "rubber", 0x18181A)
        wasm.add(tube((0, -0.05, 0), (0, 0.05, 0), 0.052, 0.052, 12 if near else 6), "metal", 0xA6AAB0)
        out.wheels.append(dict(spec=dict(id=wid, x=x, y=0.0, z=r, r=r, steer=(wid == "front"), side="c"), asm=wasm))
    out.fork = fork
    out.extra["steer"] = dict(pivot=[0.4, 0.14, 0.0], axis=[-0.04, 0.9, 0.0])
    return out


# ------------------------------------------------------------------------------------------------ Ausgabe


def hemisphere_dirs(n: int):
    dirs = []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        u = (i + 0.5) / n
        r = math.sqrt(u)
        a = i * golden
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(1 - u))))
    return dirs


class Prepared:
    """Ein Teil, bereit zum Ausgeben: Netz mit geglätteten Normalen, Lage im Gesamtmodell."""

    def __init__(self, asm: Asm, offset: Vector):
        self.asm = asm
        self.offset = offset
        mesh = bpy.data.meshes.new("x")
        asm.bm.to_mesh(mesh)
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=SHARP)
        mesh.calc_loop_triangles()
        self.mesh = mesh
        self.verts = [v.co + offset for v in mesh.vertices]
        self.tris = [tuple(t.vertices) for t in mesh.loop_triangles]


def export_prepared(prepared: list[Prepared], rays: int, local: Prepared):
    """Dreiecke je Material für ein Teil. Die Verdeckung rechnet gegen alle Teile des Modells und den Boden."""
    verts, tris, base = [], [], 0
    for pr in prepared:
        verts.extend(pr.verts)
        tris.extend((a + base, b + base, c + base) for a, b, c in pr.tris)
        base += len(pr.verts)
    bvh = BVHTree.FromPolygons(verts, tris)
    mesh = local.mesh
    off = local.offset
    normals = mesh.corner_normals
    dirs = hemisphere_dirs(rays)
    max_d = 0.75
    parts: dict = {}
    dropped = 0
    for t in mesh.loop_triangles:
        key = local.asm.slots[t.material_index]
        part = parts.setdefault(key, dict(map={}, pos=[], nrm=[], ao=[], idx=[]))
        tri = []
        for loop, vi in zip(t.loops, t.vertices):
            n = normals[loop].vector
            nq = (round(n.x * 127), round(n.y * 127), round(n.z * 127))
            k = (vi, nq)
            if k not in part["map"]:
                co = mesh.vertices[vi].co
                world = co + off
                nv = Vector(nq).normalized() if any(nq) else Vector((0, 0, 1))
                tx = nv.cross(Vector((0, 0, 1)) if abs(nv.z) < 0.9 else Vector((1, 0, 0))).normalized()
                ty = nv.cross(tx)
                occ = 0.0
                origin = world + nv * 0.01
                for d in dirs:
                    w = tx * d.x + ty * d.y + nv * d.z
                    hit = bvh.ray_cast(origin, w, max_d)
                    dist = hit[3] if hit[0] is not None else None
                    if w.z < -1e-4:
                        g = -origin.z / w.z
                        if g > 0 and (dist is None or g < dist) and g < max_d:
                            dist = g
                    if dist is not None:
                        occ += 1 - dist / max_d
                ao = max(0.0, 1 - occ / len(dirs) * 1.15)
                part["map"][k] = len(part["pos"]) // 3
                part["pos"].extend([round(co.x * 1000), round(co.z * 1000), round(-co.y * 1000)])
                part["nrm"].extend([nq[0], nq[2], -nq[1]])
                part["ao"].append(round(ao * 255))
            tri.append(part["map"][k])
        # Dreiecke, die auf ganze Millimeter gerundet zu einer Linie werden, fliegen raus
        pos = part["pos"]
        pts = [Vector(pos[i * 3 : i * 3 + 3]) for i in tri]
        if len(set(tri)) < 3 or (pts[1] - pts[0]).cross(pts[2] - pts[0]).length < 0.5:
            dropped += 1
            continue
        part["idx"].extend(tri)
    out = []
    for (kind, color), part in parts.items():
        n = len(part["pos"]) // 3
        if n == 0 or not part["idx"]:
            continue
        if n >= 65535:
            raise RuntimeError("zu viele Ecken")
        out.append(
            {
                "k": KINDS.index(kind),
                "c": list(hex_rgb(color)),
                "n": n,
                "p": b64(struct.pack(f"<{n * 3}h", *part["pos"])),
                "nm": b64(struct.pack(f"<{n * 3}b", *part["nrm"])),
                "ao": b64(bytes(part["ao"])),
                "i": b64(struct.pack(f"<{len(part['idx'])}H", *part["idx"])),
            }
        )
    return out, len(mesh.loop_triangles) - dropped


def scene_pos(v: Vector) -> list[float]:
    """Blender (x vorn, y links, z oben) nach Szene (x vorn, y oben, z rechts)."""
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def build_entry(name: str, index: int = 0, log=print) -> dict:
    """Baut ein Modell in beiden Stufen und gibt den Eintrag für vehicles.json zurück."""
    entry: dict = {"lods": {}}
    stats = {}
    for j, detail in enumerate(("near", "far")):
        built = make_car(name, CARS[name], detail) if name in CARS else (make_bike(detail) if name == "bike" else make_scooter(detail))
        separate = detail == "near"
        prepared_body = Prepared(built.body, Vector((0, 0, 0)))
        prepared_fork = Prepared(built.fork, Vector((0, 0, 0))) if getattr(built, "fork", None) else None
        crank_asm = getattr(built, "crank", None)
        prepared_crank = Prepared(crank_asm, Vector(built.crank_at)) if crank_asm is not None and crank_asm.slots else None
        wheel_prep = []
        for w in built.wheels:
            spec = w["spec"]
            center = Vector((spec["x"], spec["y"], spec["z"]))
            wheel_prep.append(Prepared(w["asm"], center))
        everything = [prepared_body] + ([prepared_fork] if prepared_fork else []) + ([prepared_crank] if prepared_crank else []) + wheel_prep
        rays = 10 if detail == "near" else 6
        body_parts, body_tris = export_prepared(everything, rays, prepared_body)
        total_tris = body_tris
        if prepared_fork:
            fork_parts, ft = export_prepared(everything, rays, prepared_fork)
            total_tris += ft
        else:
            fork_parts = []
        if prepared_crank:
            crank_parts, ct = export_prepared(everything, rays, prepared_crank)
            total_tris += ct
        else:
            crank_parts = []
        wheel_parts = []
        for pr in wheel_prep:
            parts, wt = export_prepared(everything, rays, pr)
            wheel_parts.append(parts)
            total_tris += wt
        if separate:
            entry["lods"]["near"] = body_parts
            entry["wheelParts"] = {"near": {}}
            for w, parts in zip(built.wheels, wheel_parts):
                spec = w["spec"]
                key = spec["id"]
                entry["wheelParts"]["near"][key] = parts
            if fork_parts:
                entry["forkParts"] = {"near": fork_parts}
            if crank_parts:
                entry["crankParts"] = {"near": crank_parts}
                entry["crank"] = dict(x=built.crank_at.x, y=built.crank_at.z, z=0.0, length=0.17)
        else:
            # Ferne Stufe: Räder (und Gabel) fest im Körper, Lage in Szenenkoordinaten
            merged = _merge_far(built, body_parts, fork_parts, wheel_prep, wheel_parts)
            entry["lods"]["far"] = merged
        stats[detail] = total_tris
        if detail == "near":
            entry["checks"] = run_checks(built)
            entry["wheels"] = [
                dict(id=w["spec"]["id"], x=w["spec"]["x"], y=w["spec"]["z"], z=-w["spec"]["y"], r=w["spec"]["r"], steer=bool(w["spec"]["steer"]), side=w["spec"]["side"])
                for w in built.wheels
            ]
            entry.update(built.extra)
            entry["wheelRadius"] = built.extra["wheelRadius"]
        _blender_copy(built, (index * 7, 0 if detail == "near" else 12, 0))
        log(f"{name}-{detail}: {total_tris} Dreiecke")
        built.body.free()
        if built.reference is not None:
            built.reference.free()
        for w in built.wheels:
            w["asm"].free()
        if getattr(built, "fork", None):
            built.fork.free()
        if getattr(built, "crank", None):
            built.crank.free()
        for pr in everything:
            bpy.data.meshes.remove(pr.mesh)
    entry["triangles"] = stats
    return entry


def _merge_far(built, body_parts, fork_parts, wheel_prep, wheel_parts):
    """Hängt die Räder in ihrer Lage an die Teile des Körpers (ferne Stufe)."""
    by_key = {(p["k"], tuple(p["c"])): [p] for p in body_parts}
    for parts_list in ([fork_parts] if fork_parts else []):
        for p in parts_list:
            by_key.setdefault((p["k"], tuple(p["c"])), []).append(p)
    for pr, parts in zip(wheel_prep, wheel_parts):
        c = pr.offset
        sc = (round(c.x * 1000), round(c.z * 1000), round(-c.y * 1000))
        for p in parts:
            shifted = _shift_part(p, sc)
            by_key.setdefault((p["k"], tuple(p["c"])), []).append(shifted)
    out = []
    for (k, c), plist in by_key.items():
        out.append(_concat_parts(k, list(c), plist))
    return out


def _shift_part(p, delta):
    n = p["n"]
    raw = list(struct.unpack(f"<{n * 3}h", base64.b64decode(p["p"])))
    for i in range(n):
        raw[i * 3] += delta[0]
        raw[i * 3 + 1] += delta[1]
        raw[i * 3 + 2] += delta[2]
    q = dict(p)
    q["p"] = b64(struct.pack(f"<{n * 3}h", *raw))
    return q


def _concat_parts(k, c, plist):
    pos, nrm, ao, idx, base = [], [], [], [], 0
    for p in plist:
        n = p["n"]
        pos += struct.unpack(f"<{n * 3}h", base64.b64decode(p["p"]))
        nrm += struct.unpack(f"<{n * 3}b", base64.b64decode(p["nm"]))
        ao += list(base64.b64decode(p["ao"]))
        ii = struct.unpack(f"<{len(base64.b64decode(p['i'])) // 2}H", base64.b64decode(p["i"]))
        idx += [i + base for i in ii]
        base += n
    n = base
    return {
        "k": k,
        "c": c,
        "n": n,
        "p": b64(struct.pack(f"<{n * 3}h", *pos)),
        "nm": b64(struct.pack(f"<{n * 3}b", *nrm)),
        "ao": b64(bytes(ao)),
        "i": b64(struct.pack(f"<{len(idx)}H", *idx)),
    }


def _blender_copy(built: Built, location) -> None:
    to_blender_object(built.body, location)
    for w in built.wheels:
        spec = w["spec"]
        to_blender_object(w["asm"], (location[0] + spec["x"], location[1] + spec["y"], location[2] + spec["z"]))
    if getattr(built, "fork", None):
        to_blender_object(built.fork, location)
    if getattr(built, "crank", None) and built.crank.slots:
        to_blender_object(built.crank, (location[0] + built.crank_at.x, location[1] + built.crank_at.y, location[2] + built.crank_at.z))


# ------------------------------------------------------------------------------------------------ Prüfungen


def signed_volume(bm) -> float:
    total = 0.0
    for f in bm.faces:
        vs = [v.co for v in f.verts]
        for i in range(1, len(vs) - 1):
            total += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return total


def run_checks(built: Built) -> dict:
    """Prüft das Blender-Netz des Körpers: geschlossen, nach außen gerichtet, ohne entartete oder doppelte Flächen, Glastiefe."""
    bm = built.body.bm
    bm.verts.index_update()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    seen = set()
    duplicates = 0
    for f in bm.faces:
        key = tuple(sorted(v.index for v in f.verts))
        if key in seen:
            duplicates += 1
        seen.add(key)
    res = dict(openEdges=open_edges, degenerate=degenerate, duplicates=duplicates, volume=round(signed_volume(bm), 4))
    glass = [i for i, (kind, _c) in enumerate(built.body.slots) if kind in ("glass", "light_front", "light_rear")]
    min_depth = None
    if built.reference is not None and glass:
        ref = built.reference
        ref.verts.ensure_lookup_table()
        ref.faces.ensure_lookup_table()
        ref_bvh = BVHTree.FromBMesh(ref)
        mind = 1e9
        for f in bm.faces:
            if f.material_index in glass:
                for v in f.verts:
                    near = ref_bvh.find_nearest(v.co)
                    if near[0] is not None:
                        mind = min(mind, near[3])
        min_depth = round(mind, 4)
    res["minGlassDepth"] = min_depth
    lowest = 1e9
    for w in built.wheels:
        spec = w["spec"]
        for v in w["asm"].bm.verts:
            lowest = min(lowest, v.co.z + spec["z"])
    res["wheelBottom"] = round(lowest, 4)
    return res


# ------------------------------------------------------------------------------------------------ Einstieg


def main(argv) -> int:
    names = [a for a in argv if not a.startswith("-")] or list(NAMES)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    data = {"version": 1, "units": "mm", "kinds": KINDS, "models": {}}
    for i, name in enumerate(names):
        data["models"][name] = build_entry(name, i)
        print(name, json.dumps(data["models"][name]["checks"]), data["models"][name]["triangles"])
    out = Path("/tmp/road-vehicles.json")
    out.write_text(json.dumps(data, separators=(",", ":")))
    print(f"geschrieben: {out} ({out.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
