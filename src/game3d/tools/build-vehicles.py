#!/usr/bin/env python3
"""Fahrzeuge für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben.

Modelle: sechs Autos (Kleinwagen, Kombi, Limousine, SUV, Lieferwagen, Taxi), Fahrrad und E-Roller (gebaut in
`road_vehicles.py`, siehe dort), Stadtbahn (Kopfteil vorn und hinten), Busse und Kinderwagen (hier). Jedes Modell in zwei
Stufen: "near" (voll detailliert) und "far" (wenige hundert Dreiecke). Bei den Straßenfahrzeugen sind die Räder eigene Teile
mit Drehpunkt in der Radmitte (`wheelParts`), beim Zweirad auch die Gabel mit Lenker (`forkParts`).

Jede Fläche trägt ein Material (Stelle im Blender-Modell). Der Browser kennt diese Arten ("kinds"):
  paint (Lack, tönbar je Fahrzeug), glass, rubber, chrome, plastic, interior (dunkel), light_front, light_rear (leuchten
  nachts), metal, plate, body (fester Lack ohne Tönung, Stadtbahn), window_lit (Fenster leuchten nachts von innen), sign
  (leuchtende Schilder)
Dazu je Ecke ein Verdeckungswert (ao, in Blender mit Strahlen gegen das ganze Modell und den Boden gerechnet).

Ausgabe:
  src/game3d/world/data/vehicles.json   je Modell und Stufe Teile je Art: Positionen in Tausendstel (Ganzzahlen, Int16,
                                        Y nach oben, +X vorn, Räder stehen auf Y = 0), Normalen als Int8, Verdeckung als
                                        Uint8, Indizes als Uint16, alles als base64 gepackt (kompakt)
  src/game3d/tools/vehicles.blend       die Modelle zum Nachbearbeiten in Blender (Gruppen "<modell>-near" und "-far")

Aufruf (Blender als Python-Paket, `pip install bpy`, braucht Python 3.13):
  python3 src/game3d/tools/build-vehicles.py            alles
  python3 src/game3d/tools/build-vehicles.py klein bike nur diese Modelle (Zwischenstand, schreibt nach /tmp)
  python3 src/game3d/tools/build-vehicles.py tram_head --write  nur diese Modelle, in die echten Dateien eingetragen

Alles ist fest gewürfelt (Zufallszahlen aus festem Startwert), neu erzeugen ergibt dieselben Modelle. Es kommen keine echten
Marken, Logos oder Schriftzüge vor; Nummernschilder und Aufschriften sind erfunden (nur "TAXI" ist erlaubt).
"""

import base64
import json
import math
import random
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # zuerst: bringt bmesh und mathutils mit
import road_vehicles  # noqa: E402  Straßenfahrzeuge (Autos, Fahrrad, Roller) mit eigenen Rädern
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT_JSON = ROOT / "world" / "data" / "vehicles.json"
OUT_TRANSIT = ROOT / "world" / "data" / "transit.json"
OUT_BLEND = Path(__file__).resolve().parent / "vehicles.blend"

# Arten, in der Reihenfolge des Index in der JSON-Datei
KINDS = [
    "paint",
    "glass",
    "rubber",
    "chrome",
    "plastic",
    "interior",
    "light_front",
    "light_rear",
    "metal",
    "plate",
    "body",
    "window_lit",
    "sign",
]

BLENDER_LOOK = {  # Farbe, Rauheit, Metall für die Ansicht in Blender
    "paint": (0.8, 0.8, 0.8, 0.3, 0.4),
    "glass": (0.05, 0.07, 0.09, 0.05, 0.4),
    "rubber": (0.03, 0.03, 0.035, 0.9, 0.0),
    "chrome": (0.8, 0.8, 0.82, 0.15, 1.0),
    "plastic": (0.05, 0.05, 0.055, 0.6, 0.0),
    "interior": (0.02, 0.02, 0.022, 0.9, 0.0),
    "light_front": (1.0, 0.95, 0.8, 0.1, 0.0),
    "light_rear": (0.8, 0.05, 0.03, 0.2, 0.0),
    "metal": (0.4, 0.4, 0.42, 0.45, 0.9),
    "plate": (0.9, 0.9, 0.85, 0.5, 0.0),
    "body": (0.8, 0.8, 0.8, 0.35, 0.2),
    "window_lit": (0.05, 0.07, 0.09, 0.05, 0.4),
    "sign": (1.0, 0.8, 0.3, 0.4, 0.0),
}


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h: int) -> tuple[int, int, int]:
    return (h >> 16 & 255, h >> 8 & 255, h & 255)


# ------------------------------------------------------------------------------------------------ Zusammenbau


class Asm:
    """Sammelt alle Teile eines Modells in einem Netz; die Fläche trägt ihr Material (Art und Farbe) als Stelle."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.slots: list[tuple[str, int]] = []

    def slot(self, kind: str, color: int = 0xFFFFFF) -> int:
        key = (kind, color)
        if key not in self.slots:
            self.slots.append(key)
        return self.slots.index(key)

    def add(self, tmp: "bmesh.types.BMesh", kind: str, color: int = 0xFFFFFF, smooth: bool = True) -> None:
        """Hängt ein fertiges Netz an und gibt ihm das Material. Das Netz wird freigegeben."""
        idx = self.slot(kind, color)
        mesh = bpy.data.meshes.new("t")
        tmp.to_mesh(mesh)
        tmp.free()
        self.add_mesh(mesh, idx)

    def add_mesh(self, mesh, idx: int) -> None:
        self.bm.faces.ensure_lookup_table()
        n0 = len(self.bm.faces)
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[n0:]:
            f.material_index = idx

    def to_object(self, location=(0.0, 0.0, 0.0)):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        for kind, color in self.slots:
            mesh.materials.append(blender_material(kind, color))
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = location
        bpy.context.scene.collection.objects.link(obj)
        return obj


_materials: dict[tuple[str, int], "bpy.types.Material"] = {}


def blender_material(kind: str, color: int):
    key = (kind, color)
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new(f"{kind}-{color:06x}")
    r, g, b, rough, metal = BLENDER_LOOK[kind]
    if color != 0xFFFFFF or kind in ("paint", "body", "plate", "light_front", "light_rear", "sign"):
        cr, cg, cb = hex_rgb(color)
        r, g, b = srgb_to_linear(cr / 255) * 0.9, srgb_to_linear(cg / 255) * 0.9, srgb_to_linear(cb / 255) * 0.9
    mat.diffuse_color = (r, g, b, 1)
    mat.roughness = rough
    mat.metallic = metal
    _materials[key] = mat
    return mat


# ------------------------------------------------------------------------------------------------ Grundformen


def new_bm():
    return bmesh.new()


def xf_verts(bm, matrix: Matrix) -> None:
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)


def basis_from_dir(d: Vector) -> Matrix:
    """Drehung, die die Z-Achse auf d legt."""
    d = d.normalized()
    return d.to_track_quat("Z", "Y").to_matrix().to_4x4()


def tube(a, b, ra: float, rb: float | None = None, sides: int = 8, caps: bool = True):
    """Rohr (Kegelstumpf) von a nach b."""
    a, b = Vector(a), Vector(b)
    rb = ra if rb is None else rb
    bm = new_bm()
    d = b - a
    mat = Matrix.Translation((a + b) / 2) @ basis_from_dir(d)
    bmesh.ops.create_cone(
        bm, cap_ends=caps, cap_tris=False, segments=sides, radius1=ra, radius2=rb, depth=d.length, matrix=mat
    )
    return bm


def polyline_tube(points, radius, sides=6, caps=True, radius_end=None):
    """Röhre durch mehrere Punkte (Gelenke bleiben rund genug: je Strecke ein Rohr, Kappen als Kugelstück)."""
    bm = new_bm()
    n = len(points) - 1
    for i in range(n):
        r0 = radius if radius_end is None else radius + (radius_end - radius) * i / n
        r1 = radius if radius_end is None else radius + (radius_end - radius) * (i + 1) / n
        t = tube(points[i], points[i + 1], r0, r1, sides, caps=False)
        merge_into(bm, t)
        if i > 0:
            s = sphere(points[i], r0, 6, 4)
            merge_into(bm, s)
    if caps:
        for p, r in ((points[0], radius), (points[-1], radius if radius_end is None else radius_end)):
            merge_into(bm, sphere(p, r, sides, max(2, sides // 2)))
    return bm


def merge_into(bm, other) -> None:
    mesh = bpy.data.meshes.new("m")
    other.to_mesh(mesh)
    other.free()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)


def sphere(center, r, u=8, v=5, scale=(1, 1, 1)):
    bm = new_bm()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * scale[0], vert.co.y * scale[1], vert.co.z * scale[2])) + Vector(center)
    return bm


def rbox(center, size, radius=0.01, segs=1, rot=None):
    """Quader mit runden Kanten (size = Länge x, Breite y, Höhe z), optional gedreht (Euler in Grad um x, y, z)."""
    bm = new_bm()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    r = min(radius, min(size) / 2 - 1e-4)
    if r > 0.0005:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segs, profile=0.5, affect="EDGES")
    place(bm, center, rot)
    return bm


def place(bm, center, rot=None, scale=None) -> None:
    m = Matrix.Translation(center)
    if rot:
        m = m @ Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
        m = m @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
    if scale:
        m = m @ Matrix.Diagonal((*scale, 1.0))
    xf_verts(bm, m)


def lathe(profile, segments, axis="Y", close=False):
    """Dreht ein Profil (Liste (radius, achsenabstand)) um die Achse; Achse Y (Räder) oder Z."""
    bm = new_bm()
    verts = []
    for r, a in profile:
        verts.append(bm.verts.new((r, a, 0) if axis == "Y" else (r, 0, a)))
    for i in range(len(verts) - 1):
        bm.edges.new((verts[i], verts[i + 1]))
    ax = (0, 1, 0) if axis == "Y" else (0, 0, 1)
    bmesh.ops.spin(
        bm,
        geom=list(bm.verts) + list(bm.edges),
        cent=(0, 0, 0),
        axis=ax,
        angle=math.tau,
        steps=segments,
        use_merge=True,
        use_normal_flip=False,
    )
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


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


def point_in_poly(x, z, poly):
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi:
            inside = not inside
        j = i
    return inside


def set_crease(bm, edges, value):
    layer = bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
    for e in edges:
        e[layer] = value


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


# ------------------------------------------------------------------------------------------------ Räder


def wheel_parts(r: float, w: float, detail: str, spokes: int = 5):
    """Rad um die Y-Achse, Außenseite nach +Y: Liste (Netz, Art, Farbe). w = halbe Reifenbreite."""
    parts = []
    rr = r * 0.64
    h = r - rr
    if detail == "near":
        segs = 16
        prof = [
            (rr * 0.9, -0.3 * w),
            (r - 0.012, -0.3 * w),
            (r, -0.1 * w),
            (r - 0.007, -0.06 * w),
            (r - 0.007, 0.06 * w),
            (r, 0.1 * w),
            (r, 0.45 * w),
            (rr + 0.62 * h, 0.97 * w),
            (rr + 0.14 * h, w),
            (rr, 0.84 * w),
        ]
        parts.append((lathe(prof, segs), "rubber", 0x141416))
        # Felge: Bett, Lippe, Nabe, Speichen, Bremsscheibe
        rim = [
            (rr + 0.006, 0.84 * w),
            (rr - 0.012, 0.9 * w),
            (rr * 0.94, 0.82 * w),
            (rr * 0.9, 0.55 * w),
            (rr * 0.5, 0.35 * w),
        ]
        parts.append((lathe(rim, segs), "metal", 0xB9BCC2))
        hub = [(0.0, 0.72 * w), (rr * 0.13, 0.72 * w), (rr * 0.17, 0.66 * w), (rr * 0.28, 0.58 * w), (rr * 0.28, 0.3 * w), (0.0, 0.3 * w)]
        parts.append((lathe(hub, 8), "chrome", 0xC9CCD2))
        sp = new_bm()
        for i in range(spokes):
            a = i / spokes * math.tau + 0.3
            spoke = rbox((0, 0, 0), (rr * 0.66, 0.05, 0.062), 0.0, 1)
            for v in spoke.verts:
                v.co.x += rr * 0.6
                v.co.y = 0.74 * w - (v.co.x - rr * 0.6) * 0.18 * 0 + v.co.y * 0
            xf_verts(spoke, Matrix.Rotation(a, 4, "Y"))
            merge_into(sp, spoke)
        parts.append((sp, "metal", 0xB9BCC2))
        disc = [(rr * 0.28, 0.2 * w), (rr * 0.8, 0.2 * w), (rr * 0.8, 0.12 * w), (rr * 0.28, 0.12 * w)]
        d = lathe(disc, 12)
        parts.append((d, "metal", 0x6A6D72))
        cal = rbox((rr * 0.6, 0.0, 0), (rr * 0.36, 0.12 * w * 2, rr * 0.28), 0.0, 1)
        place(cal, (0, 0.2 * w, 0), None)
        parts.append((cal, "metal", 0x8A2020))
    else:
        segs = 9
        prof = [(rr * 0.9, -0.2 * w), (r, -0.2 * w), (r, 0.5 * w), (rr + 0.3 * h, w), (rr, 0.85 * w)]
        parts.append((lathe(prof, segs), "rubber", 0x141416))
        face = [(0.0, 0.88 * w), (rr * 0.98, 0.84 * w)]
        parts.append((lathe(face, segs), "metal", 0xA8ACB2))
    return parts


# ------------------------------------------------------------------------------------------------ Abtasten der Karosserie


class Surface:
    """Fragt die fertige Karosserie ab (Strahlen), um Teile genau auf die Oberfläche zu setzen."""

    def __init__(self, bm):
        self.bvh = BVHTree.FromBMesh(bm)

    def hit(self, origin, direction):
        res = self.bvh.ray_cast(Vector(origin), Vector(direction).normalized())
        return res if res[0] is not None else None

    def project(self, origin, direction, offset=0.0, fallback=None):
        """Trefferpunkt plus Abstand entlang der Flächennormale; None, wenn kein Treffer."""
        res = self.hit(origin, direction)
        if not res:
            return fallback
        loc, n = res[0], res[1]
        return loc + n * offset


def orient(bm, normal) -> None:
    """Dreht die Flächen eines einseitigen Teils so, dass sie zur Oberfläche hin nach außen zeigen."""
    if not bm.faces:
        return
    bm.normal_update()
    total = Vector((0, 0, 0))
    for f in bm.faces:
        total += f.normal
    if total.dot(normal) < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))


def patch(surf, u_range, v_range, nu, nv, to_origin, direction, offset=0.0, bulge=0.0, fn=None):
    """Netz aus einem Gitter, das auf die Oberfläche projiziert wird. to_origin(u, v) -> Strahlursprung.
    Optional fn(u, v) -> bool (nur Teile des Gitters, z. B. abgerundete Formen); bulge wölbt zur Mitte hin."""
    bm = new_bm()
    grid = [[None] * (nv + 1) for _ in range(nu + 1)]
    for i in range(nu + 1):
        for j in range(nv + 1):
            u = u_range[0] + (u_range[1] - u_range[0]) * i / nu
            v = v_range[0] + (v_range[1] - v_range[0]) * j / nv
            cu = (i / nu - 0.5) * 2
            cv = (j / nv - 0.5) * 2
            edge = max(0.0, 1 - (cu * cu + cv * cv) / 2)
            p = surf.project(to_origin(u, v), direction, offset + bulge * edge)
            if p is None:
                return None
            grid[i][j] = bm.verts.new(p)
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
    mid = surf.hit(to_origin((u_range[0] + u_range[1]) / 2, (v_range[0] + v_range[1]) / 2), direction)
    orient(bm, mid[1] if mid else Vector((0, 0, 1)))
    return bm


def quad_patch(surf, corners, nu, nv, to_origin, direction, offset=0.0, bulge=0.0, grow=0.0):
    """Gitter über ein Viereck (Ecken unten-vorn, unten-hinten, oben-hinten, oben-vorn in (u, v)), auf die Fläche projiziert."""
    cu = sum(c[0] for c in corners) / 4
    cv = sum(c[1] for c in corners) / 4

    def at(s_, t):
        a, b, c, d = corners
        u = (1 - s_) * (1 - t) * a[0] + s_ * (1 - t) * b[0] + s_ * t * c[0] + (1 - s_) * t * d[0]
        v = (1 - s_) * (1 - t) * a[1] + s_ * (1 - t) * b[1] + s_ * t * c[1] + (1 - s_) * t * d[1]
        u += grow * (1 if u > cu else -1)
        v += grow * (1 if v > cv else -1)
        return to_origin(u, v)

    return patch(surf, (0, 1), (0, 1), nu, nv, at, direction, offset, bulge)


def ribbon(surf, pts, width, to_origin, direction, offset=0.002, side_axis=None):
    """Schmales Band entlang einer Linie auf der Oberfläche (Türspalte): pts = Liste (u, v)."""
    bm = new_bm()
    prev = None
    for k, (u, v) in enumerate(pts):
        a = surf.project(to_origin(u, v), direction, offset)
        if a is None:
            return None
        if k + 1 < len(pts):
            b = surf.project(to_origin(*pts[k + 1]), direction, offset)
        else:
            b = surf.project(to_origin(*pts[k - 1]), direction, offset)
        if b is None:
            return None
        tangent = (b - a) if k + 1 < len(pts) else (a - b)
        res = surf.hit(to_origin(u, v), direction)
        n = res[1]
        side = tangent.cross(n).normalized() * (width / 2)
        l = bm.verts.new(a - side)
        r = bm.verts.new(a + side)
        if prev:
            bm.faces.new((prev[0], prev[1], r, l))
        prev = (l, r)
    mid = pts[len(pts) // 2]
    ref = surf.hit(to_origin(*mid), direction)
    orient(bm, ref[1] if ref else Vector((0, 0, 1)))
    return bm


# ------------------------------------------------------------------------------------------------ Modifier


def evaluate(bm, mods):
    """Wendet Modifier auf ein Netz an (Liste (Art, Eigenschaften)); gibt ein neues Netz zurück."""
    mesh = bpy.data.meshes.new("e")
    bm.to_mesh(mesh)
    # Material-Plätze, damit Blender die Materialnummern der Flächen nicht auf 0 kappt.
    keep = bpy.data.materials.new("keep")
    for _ in range(max(1, max((f.material_index for f in bm.faces), default=0) + 1)):
        mesh.materials.append(keep)
    obj = bpy.data.objects.new("e", mesh)
    bpy.context.scene.collection.objects.link(obj)
    extra = []
    for kind, props in mods:
        mod = obj.modifiers.new(kind.lower(), kind)
        for k, v in props.items():
            if k == "object":
                v = v
            setattr(mod, k, v)
        if "object" in props:
            extra.append(props["object"])
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    out = bpy.data.meshes.new_from_object(ev)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    bpy.data.materials.remove(keep)
    res = new_bm()
    res.from_mesh(out)
    bpy.data.meshes.remove(out)
    return res


def boolean_cut(body, cutter):
    cm = bpy.data.meshes.new("cut")
    cutter.to_mesh(cm)
    co = bpy.data.objects.new("cut", cm)
    bpy.context.scene.collection.objects.link(co)
    res = evaluate(body, [("BOOLEAN", dict(operation="DIFFERENCE", object=co, solver="EXACT"))])
    bpy.data.objects.remove(co)
    bpy.data.meshes.remove(cm)
    return res


def text_mesh(text: str, size: float, depth: float):
    """Schrift als Netz, Ebene XY, Grundfläche +Z (Tiefe depth), zentriert."""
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


# ------------------------------------------------------------------------------------------------ Fahrrad, Roller, Kinderwagen


def ring_torus(radius, tube_r, segs=24, tube_segs=6, y=0.0):
    """Reifen oder Ring um die Y-Achse: Kreisprofil (Radius tube_r) im Abstand radius, um Y gedreht."""
    prof = []
    for i in range(tube_segs + 1):
        a = i / tube_segs * math.tau
        prof.append((radius + math.cos(a) * tube_r, y + math.sin(a) * tube_r))
    return lathe(prof, segs)


def make_stroller(detail):
    near = detail == "near"
    asm = Asm(f"stroller-{detail}")
    seg = 14 if near else 8
    # Wanne (Halbschale) und Verdeck, beide in Stoff (tönbar)
    tub = new_bm()
    bmesh.ops.create_uvsphere(tub, u_segments=seg, v_segments=6 if near else 4, radius=1.0)
    bmesh.ops.delete(tub, geom=[v for v in tub.verts if v.co.z > 0.0001], context="VERTS")
    for v in tub.verts:
        v.co = Vector((v.co.x * 0.41, v.co.y * 0.25, v.co.z * 0.2 + 0.0))
    xf_verts(tub, Matrix.Translation((0.0, 0, 0.78)))
    tub = evaluate(tub, [("SOLIDIFY", dict(thickness=0.012, offset=1.0))]) if near else tub
    asm.add(tub, "paint", 0xFFFFFF)
    hood = new_bm()
    bmesh.ops.create_uvsphere(hood, u_segments=seg, v_segments=6 if near else 4, radius=1.0)
    bmesh.ops.delete(hood, geom=[v for v in hood.verts if v.co.z < -0.0001 or v.co.x > 0.0001], context="VERTS")
    for v in hood.verts:
        v.co = Vector((v.co.x * 0.3, v.co.y * 0.27, v.co.z * 0.3))
    xf_verts(hood, Matrix.Translation((-0.1, 0, 0.8)))
    hood = evaluate(hood, [("SOLIDIFY", dict(thickness=0.01, offset=1.0))]) if near else hood
    asm.add(hood, "paint", 0xE8E8E8)
    # Gestell
    ts = 8 if near else 4
    for sy in (1, -1):
        z_ = sy * 0.25
        asm.add(tube((0.28, z_, 0.12), (-0.05, z_, 0.58), 0.014, 0.014, ts), "metal", 0xB0B4BA)
        asm.add(tube((-0.28, z_, 0.13), (-0.05, z_, 0.58), 0.014, 0.014, ts), "metal", 0xB0B4BA)
        asm.add(tube((-0.05, z_, 0.58), (-0.62, z_ * 1.0, 1.0), 0.014, 0.014, ts), "metal", 0xB0B4BA)
        asm.add(tube((-0.05, z_, 0.58), (0.3, z_ * 0.95, 0.68), 0.012, 0.012, ts), "metal", 0xB0B4BA)
    asm.add(tube((-0.62, -0.26, 1.0), (-0.62, 0.26, 1.0), 0.019, 0.019, ts + 2), "plastic", 0x1C1C1E)
    ring_f = polyline_tube([(0.4, -0.27, 0.7), (0.4, 0.27, 0.7)], 0.013, ts)
    asm.add(ring_f, "metal", 0xB0B4BA)
    for x, rr_ in ((0.28, 0.1), (-0.28, 0.13)):
        for sy in (1, -1):
            tyre = ring_torus(rr_ - 0.022, 0.024, 14 if near else 8, 5 if near else 4)
            xf_verts(tyre, Matrix.Translation((x, sy * 0.28, rr_)))
            asm.add(tyre, "rubber", 0x18181A)
            asm.add(tube((x, sy * 0.28 - 0.03, rr_), (x, sy * 0.28 + 0.03, rr_), 0.045 if x < 0 else 0.035, 0.045 if x < 0 else 0.035, 8 if near else 4), "metal", 0xA6AAB0)
    return asm


# ------------------------------------------------------------------------------------------------ Stadtbahn
# Ein Wagenteil (14,4 m, Führerstand vorn bei +X, Gelenk hinten bei -X). Zwei Teile bilden einen Wagen, zwei Wagen einen
# Zug in Doppeltraktion (vier Teile). `tram_head` trägt einen Stromabnehmer, `tram_tail` nicht. Ob vorn weiße Scheinwerfer
# oder hinten rote Lichter leuchten, wählt der Browser je Instanz (`aState.y`). Die Türflügel sind ein eigenes Modell
# (`tram_door`), damit sie aufgehen können; die Zielanzeigen sind Flächen mit Textur im Browser (Ort und Größe stehen in
# `signs`). Kein Logo, kein Schriftzug: Lack weiß mit rotem Band unter den Fenstern, rote Front, dunkles Fensterband.

TRAM_HALF = 7.2
TRAM_RED = 0xC4121A
TRAM_WHITE = 0xEFEFEA
TRAM_DARK = 0x16181B
TRAM_GREY = 0x8D9196
TRAM_FLOOR = 0.62
TRAM_DOORS = (-3.0, 2.9)  # Mitte der Doppeltüren im Wagenteil
TRAM_DOOR_W = 1.3
TRAM_SILL = 1.40  # Unterkante der Fenster
TRAM_WTOP = 2.34  # Oberkante der Fenster
# Querschnitt von unten nach oben: (z, halbe Breite, Material der Fläche darüber)
TRAM_ROWS = [
    (0.36, 1.12, "red"),
    (0.50, 1.30, "red"),
    (0.62, 1.325, "red"),
    (1.00, 1.332, "red"),
    (1.40, 1.335, "dark"),
    (1.90, 1.340, "dark"),
    (2.42, 1.335, "white"),
    (2.62, 1.30, "white"),
    (2.86, 1.20, "white"),
    (3.06, 1.02, "white"),
    (3.20, 0.74, "roof"),
    (3.29, 0.40, "roof"),
    (3.32, 0.0, "roof"),
]
PASSENGER_COLORS = [0x2B3544, 0x4A3A33, 0x5C2F2F, 0x2F4A3C, 0x6B6F76, 0x1D1F23, 0xA9824F, 0x3B2F5C]
SKIN_COLORS = [0xC99872, 0xE0B48F, 0x8A5A3C, 0xA97B58, 0x5E3B26]


def to_scene(v):
    """Blender (x vorn, y links, z oben) -> Szene (x vorn, y oben, z = -y)."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def tram_profiles():
    """Dachlinie, Unterkante und Breitenfaktor entlang des Wagenteils (Blender X)."""
    top = pchip([(-7.2, 3.32), (5.0, 3.32), (5.8, 3.28), (6.4, 3.17), (6.85, 2.97), (7.05, 2.72), (7.28, 2.0),
                 (7.46, 1.46), (7.58, 1.2)])
    bot = pchip([(-7.2, 0.36), (6.5, 0.36), (7.2, 0.40), (7.5, 0.5), (7.58, 0.62)])
    wid = pchip([(-7.2, 1.0), (5.6, 1.0), (6.5, 0.97), (7.0, 0.90), (7.3, 0.79), (7.5, 0.64), (7.58, 0.5)])
    return top, bot, wid


def tram_loft(near: bool, S):
    """Wagenkasten als Querschnitts-Loft (Material je Zeile), vor der Glättung."""
    top, bot, wid = tram_profiles()
    z_lo, z_hi = TRAM_ROWS[0][0], TRAM_ROWS[-1][0]
    rows = TRAM_ROWS if near else [TRAM_ROWS[i] for i in (0, 1, 3, 4, 6, 8, 10, 12)]
    xs = (
        [-7.2, -6.95, -5.0, -3.0, -1.0, 1.0, 3.0, 5.0, 5.9, 6.5, 6.85, 7.08, 7.28, 7.43, 7.53, 7.58]
        if near
        else [-7.2, -6.0, 2.0, 5.0, 6.4, 7.0, 7.4, 7.58]
    )
    bm = new_bm()
    rings = []
    for x in xs:
        zt, zb, wf = top(x), bot(x), wid(x)
        pts = [(w * wf, zb + (zt - zb) * (z - z_lo) / (z_hi - z_lo)) for (z, w, _m) in rows]
        right = [bm.verts.new((x, -w, z)) for (w, z) in pts[:-1]]
        center = bm.verts.new((x, 0, pts[-1][1]))
        left = [bm.verts.new((x, w, z)) for (w, z) in reversed(pts[:-1])]
        under = bm.verts.new((x, 0, pts[0][1]))
        rings.append(right + [center] + left + [under])
    n = len(rings[0])
    k_rows = len(rows) - 1
    for i in range(len(rings) - 1):
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k]))
            if j < k_rows:
                row = j
            elif j < 2 * k_rows:
                row = 2 * k_rows - 1 - j
            else:
                row = -1
            f.material_index = S["dark"] if row < 0 else S[rows[row][2]]
    for ring_, flip in ((rings[0], False), (rings[-1], True)):
        f = bm.faces.new(ring_ if flip else ring_[::-1])
        f.material_index = S["dark"] if not flip else S["red"]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, rings, rows


def tram_cutter():
    """Fenster- und Türöffnungen als ein Netz (durch die ganze Breite)."""
    cut = new_bm()
    for a, b in [(-6.75, -3.85), (-2.15, -0.1), (0.1, 2.12), (3.68, 5.55)]:
        merge_into(cut, rbox(((a + b) / 2, 0, (TRAM_SILL + TRAM_WTOP) / 2), (b - a, 3.2, TRAM_WTOP - TRAM_SILL), 0.07, 2))
    for dx in TRAM_DOORS:
        merge_into(cut, rbox((dx, 0, (0.60 + 2.34) / 2), (TRAM_DOOR_W, 3.2, 2.34 - 0.60), 0.04, 1))
    return cut


def tram_passengers(asm, near: bool, seed: int):
    rnd = random.Random(seed)
    seats = [(-6.5, -4.1), (-1.9, 1.9), (3.9, 5.6)]
    for sy in (1, -1):
        for a, b in seats:
            ln = b - a
            cx = (a + b) / 2
            asm.add(rbox((cx, sy * 1.02, 0.84), (ln, 0.42, 0.44), 0.04, 1), "interior", 0x25282C)
            asm.add(rbox((cx, sy * 1.02, 1.07), (ln, 0.44, 0.08), 0.03, 1), "plastic", 0x3B4E7A)
            asm.add(rbox((cx, sy * 1.235, 1.40), (ln, 0.07, 0.58), 0.03, 1), "plastic", 0x3B4E7A)
    people = []
    for sy in (1, -1):
        for a, b in seats:
            slots = max(1, int((b - a) / 0.62))
            for i in range(slots):
                if rnd.random() < 0.55:
                    px = a + 0.32 + i * (b - a - 0.64) / max(1, slots - 1) if slots > 1 else (a + b) / 2
                    people.append((px, sy * 1.0, True))
    for dx in TRAM_DOORS:
        for _ in range(2):
            if rnd.random() < 0.65:
                people.append((dx + rnd.uniform(-1.3, 1.3), rnd.uniform(-0.4, 0.4), False))
    segs = 8 if near else 5
    for (px, py, seated) in people:
        coat = rnd.choice(PASSENGER_COLORS)
        skin = rnd.choice(SKIN_COLORS)
        if seated:
            asm.add(rbox((px, py, 1.38), (0.40, 0.26, 0.62), 0.07, 1), "plastic", coat)
            asm.add(sphere((px, py, 1.83), 0.112, segs, 5), "plastic", skin)
        else:
            asm.add(rbox((px, py, 1.52), (0.42, 0.27, 0.72), 0.08, 1), "plastic", coat)
            asm.add(rbox((px, py, 0.98), (0.30, 0.22, 0.78), 0.05, 1), "plastic", 0x24262B)
            asm.add(sphere((px, py, 2.02), 0.118, segs, 5), "plastic", skin)
    for dx in TRAM_DOORS:
        for sx in (-0.78, 0.78):
            for sy in (0.62, -0.62):
                asm.add(tube((dx + sx, sy, TRAM_FLOOR), (dx + sx, sy, 2.30), 0.022, 0.022, 6), "chrome", 0xD7D3C2)
    for sy in (0.52, -0.52):
        asm.add(tube((-6.8, sy, 2.28), (6.0, sy, 2.28), 0.018, 0.018, 5), "chrome", 0xD7D3C2)


def solid_shell(smooth, S, thickness=0.06):
    """Hülle mit Wandstärke (Innenseite = Wandverkleidung), Rand dunkel."""
    mesh = bpy.data.meshes.new("shell")
    smooth.to_mesh(mesh)
    # Ohne Material-Plätze kappt Blender die Materialnummern beim Auswerten auf 0 (dann wäre alles rot).
    dummy = bpy.data.materials.new("dummy")
    for _ in range(60):
        mesh.materials.append(dummy)
    obj = bpy.data.objects.new("shell", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("solid", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = -1.0
    mod.material_offset = 20
    mod.material_offset_rim = 40
    mod.use_rim = True
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    bpy.data.materials.remove(dummy)
    shell = new_bm()
    shell.from_mesh(out)
    bpy.data.meshes.remove(out)
    for f in shell.faces:
        if f.material_index >= 40:
            f.material_index = S["rim"]
        elif f.material_index >= 20:
            f.material_index = S["lining"]
    return shell


def make_tram(pantograph: bool, detail: str):
    near = detail == "near"
    name = "tram_head" if pantograph else "tram_tail"
    asm = Asm(f"{name}-{detail}")
    S = {
        "red": asm.slot("body", TRAM_RED),
        "white": asm.slot("body", TRAM_WHITE),
        "roof": asm.slot("body", TRAM_GREY),
        "dark": asm.slot("plastic", TRAM_DARK),
        "lining": asm.slot("window_lit", 0x8A8F95),
        "rim": asm.slot("plastic", 0x25282C),
    }
    loft, rings, rows = tram_loft(near, S)
    if near:
        loft.edges.layers.float.get("crease_edge") or loft.edges.layers.float.new("crease_edge")
        loft.edges.ensure_lookup_table()
        k_rows = len(rows) - 1
        for j, val in ((1, 0.9), (3, 0.5), (4, 0.9), (6, 0.9), (2 * k_rows - 1, 0.5), (2 * k_rows - 4, 0.9)):
            for i in range(len(rings) - 1):
                e = loft.edges.get((rings[i][j], rings[i + 1][j]))
                if e:
                    set_crease(loft, [e], val)
        for ring_ in (rings[0], rings[-1]):
            for j in range(len(ring_)):
                e = loft.edges.get((ring_[j], ring_[(j + 1) % len(ring_)]))
                if e:
                    set_crease(loft, [e], 1.0)
        smooth = subsurf(loft, 1)
        loft.free()
    else:
        smooth = loft
    surf = Surface(smooth)
    if near:
        shell = solid_shell(smooth, S)
        cutter = tram_cutter()
        for f in cutter.faces:
            f.material_index = S["rim"]
        shell = boolean_cut(shell, cutter)
        cutter.free()
        merge_into(asm.bm, shell)
    else:
        merge_into(asm.bm, smooth.copy())
    extra = tram_details(asm, surf, near, pantograph)
    smooth.free()
    return asm, extra


def tram_details(asm, surf, near, pantograph):
    fx = 9.0
    front = lambda u, v: (fx, u, v)
    nu = 8 if near else 3
    # Frontscheibe: groß, leicht gewölbt, mit dunklem Rahmen
    for corners, kind, colr, lift, bulge in (
        ([(-0.98, 1.34), (0.98, 1.34), (0.9, 2.66), (-0.9, 2.66)], "plastic", 0x0C0D0F, 0.007, 0.0),
        ([(-0.93, 1.39), (0.93, 1.39), (0.85, 2.6), (-0.85, 2.6)], "glass", 0x1B2530, 0.014, 0.03),
    ):
        b = quad_patch(surf, corners, nu, 6 if near else 2, front, (-1, 0, 0), lift, bulge)
        if b:
            asm.add(b, kind, colr)
    # Scheinwerfer (weiß) und Rückleuchten (rot) in der roten Front
    for sy in (1, -1):
        for (a, b_), kind, colr in (((0.60, 0.95), "light_front", 0xFFF3D6), ((0.36, 0.56), "light_rear", 0xE01810)):
            lo, hi = sorted((sy * a, sy * b_))
            b = quad_patch(surf, [(lo, 0.74), (hi, 0.74), (hi, 0.94), (lo, 0.94)], 4 if near else 1, 2 if near else 1, front, (-1, 0, 0), 0.012)
            if b:
                asm.add(b, kind, colr)
    # Zielanzeige: dunkle Blende über der Scheibe (die Schrift legt der Browser darauf)
    signs = []
    b = quad_patch(surf, [(-0.62, 2.84), (0.62, 2.84), (0.62, 3.04), (-0.62, 3.04)], 6 if near else 2, 2 if near else 1, front, (-1, 0, 0), 0.009)
    if b:
        asm.add(b, "plastic", 0x08090A)
    hit = surf.hit(front(0, 2.94), (-1, 0, 0))
    if hit:
        loc, nrm = hit[0] + hit[1] * 0.014, hit[1]
        signs.append({"id": "front", "p": to_scene(loc), "n": to_scene(nrm), "w": 1.14, "h": 0.17})
    # Kupplung und Stoßfänger
    asm.add(rbox((7.64, 0, 0.58), (0.26, 0.38, 0.24), 0.05, 1), "metal", 0x4A4D52)
    if near:
        asm.add(rbox((7.55, 0, 0.45), (0.22, 1.9, 0.14), 0.05, 2), "plastic", 0x25282C)
        b = ribbon(surf, [(-0.5, 1.55), (0.0, 1.6), (0.55, 1.55)], 0.02, front, (-1, 0, 0), 0.02)
        if b:
            asm.add(b, "plastic", 0x08090A)
        # Spiegel
        for sy in (1, -1):
            asm.add(tube((6.5, sy * 1.30, 2.0), (6.45, sy * 1.50, 2.08), 0.02, 0.02, 6), "plastic", 0x25282C)
            asm.add(rbox((6.42, sy * 1.55, 2.12), (0.06, 0.20, 0.30), 0.02, 1), "plastic", 0x25282C)
        # Türtaster außen
        for sy in (1, -1):
            for dx in TRAM_DOORS:
                for off in (-0.82, 0.82):
                    asm.add(tube((dx + off, sy * 1.336, 1.15), (dx + off, sy * 1.362, 1.15), 0.04, 0.04, 10), "sign", 0x3CCB6A)
    # Seitenfenster und Türen als Aufkleber (nur fern)
    if not near:
        for sy in (1, -1):
            side = lambda u, v, sy=sy: (u, sy * 4, v)
            for a, b_ in [(-6.75, -3.85), (-2.15, 2.12), (3.68, 5.55)]:
                b = quad_patch(surf, [(a, TRAM_SILL), (b_, TRAM_SILL), (b_, TRAM_WTOP), (a, TRAM_WTOP)], 2, 1, side, (0, -sy, 0), 0.01)
                if b:
                    asm.add(b, "window_lit", 0x1B232B)
            for dx in TRAM_DOORS:
                b = quad_patch(surf, [(dx - 0.65, 0.6), (dx + 0.65, 0.6), (dx + 0.65, 2.34), (dx - 0.65, 2.34)], 1, 1, side, (0, -sy, 0), 0.012)
                if b:
                    asm.add(b, "window_lit", 0x242B33)
    # Dach: Aufbauten
    asm.add(rbox((-1.6, 0, 3.45), (3.6, 1.5, 0.26), 0.07, 2 if near else 1), "body", 0x9DA1A6)
    asm.add(rbox((2.2, 0, 3.40), (2.0, 1.2, 0.16), 0.05, 1), "body", 0x8D9196)
    if near:
        for k in range(5):
            asm.add(rbox((-2.9 + k * 0.62, 0, 3.595), (0.34, 1.2, 0.03), 0.01, 1), "plastic", 0x5F6368)
    if pantograph:
        base = Vector((-4.6, 0, 3.5))
        knee = Vector((-5.9, 0, 4.55))
        tip = Vector((-4.5, 0, 5.38))
        sd = 8 if near else 4
        for sy in (0.07, -0.07):
            asm.add(tube(base + Vector((0, sy, 0)), knee + Vector((0, sy, 0)), 0.04, 0.03, sd), "metal", 0x3A3D42)
            asm.add(tube(knee + Vector((0, sy, 0)), tip + Vector((0, sy, 0)), 0.03, 0.025, sd), "metal", 0x3A3D42)
        asm.add(tube(tip + Vector((0, -0.95, 0)), tip + Vector((0, 0.95, 0)), 0.03, 0.03, sd), "metal", 0x2A2C30)
        asm.add(tube(tip + Vector((-0.1, -0.85, 0.04)), tip + Vector((-0.1, 0.85, 0.04)), 0.014, 0.014, 5), "chrome", 0x55585C)
        asm.add(tube(tip + Vector((0.1, -0.85, 0.04)), tip + Vector((0.1, 0.85, 0.04)), 0.014, 0.014, 5), "chrome", 0x55585C)
        if near:
            asm.add(rbox((base.x, 0, base.z - 0.06), (0.8, 0.5, 0.1), 0.02, 1), "interior", 0x2A2C30)
            for sy in (1, -1):
                asm.add(tube((base.x, sy * 0.25, 3.45), (base.x, sy * 0.25, 3.52), 0.05, 0.05, 8), "plastic", 0xC9B58A)
            asm.add(tube(knee, (-4.6, 0.0, 4.1), 0.012, 0.012, 5), "metal", 0x3A3D42)
    # Drehgestelle
    for bx in (4.3, -6.3):
        for sy in (1, -1):
            for dx in (-0.9, 0.9):
                w_ = lathe([(0.0, 0.05), (0.31, 0.05), (0.34, 0.03), (0.34, -0.03), (0.0, -0.03)], 16 if near else 8)
                xf_verts(w_, Matrix.Translation((bx + dx, sy * 0.73, 0.34)))
                asm.add(w_, "metal", 0x4A4D52)
        asm.add(rbox((bx, 0, 0.30), (2.4, 1.2, 0.16), 0.03), "interior", 0x25272B)
        if near:
            for dx in (-0.9, 0.9):
                asm.add(tube((bx + dx, -0.73, 0.34), (bx + dx, 0.73, 0.34), 0.04, 0.04, 6), "metal", 0x3A3D42)
    # Gelenk: Faltenbalg am hinteren Ende
    asm.add(rbox((-7.38, 0, 1.78), (0.30, 2.5, 2.8), 0.06, 1), "rubber", 0x1A1A1C)
    if near:
        for k in range(4):
            asm.add(rbox((-7.27 - k * 0.075, 0, 1.78), (0.04, 2.56, 2.86), 0.015, 1), "rubber", 0x242426)
    # Innenraum
    if near:
        asm.add(rbox((-0.6, 0, TRAM_FLOOR - 0.04), (13.4, 2.5, 0.08), 0.01, 1), "interior", 0x4A4E54)
        asm.add(rbox((-0.6, 0, 2.43), (12.6, 0.34, 0.04), 0.01, 1), "window_lit", 0xFFF1CC)
        asm.add(rbox((-7.12, 0, 1.5), (0.06, 2.4, 1.9), 0.01, 1), "interior", 0x2B2D31)
        asm.add(rbox((6.1, 0, 1.2), (0.06, 2.2, 1.2), 0.01, 1), "interior", 0x2B2D31)
        tram_passengers(asm, near, 7 if pantograph else 11)
    return {
        "length": 14.4,
        "width": 2.67,
        "height": 3.32,
        "signs": signs,
        "doors": list(TRAM_DOORS),
        "doorWidth": TRAM_DOOR_W,
    }


def make_tram_door(detail: str):
    """Ein Türflügel (0,64 m breit, Mitte bei x = 0), geschlossen in der Öffnung bei y = 0."""
    near = detail == "near"
    asm = Asm(f"tram_door-{detail}")
    w, t = 0.645, 0.035
    z0, z1 = 0.60, 2.32
    zs = 1.38
    asm.add(rbox((0, 0, (z0 + zs) / 2), (w, t, zs - z0), 0.012, 1), "body", TRAM_RED)
    asm.add(rbox((0, 0, (zs + z1) / 2), (w - 0.05, t * 0.8, z1 - zs - 0.05), 0.01, 1), "glass", 0x1B2530)
    if near:
        asm.add(rbox((0, 0, z1 - 0.012), (w, t, 0.05), 0.01, 1), "plastic", 0x25282C)
        asm.add(rbox((0, 0, zs + 0.01), (w, t * 1.2, 0.05), 0.01, 1), "plastic", 0x25282C)
        for sx in (-1, 1):
            asm.add(rbox((sx * (w / 2 - 0.012), 0, (zs + z1) / 2), (0.03, t * 1.3, z1 - zs), 0.008, 1), "rubber", 0x1A1A1C)
        asm.add(rbox((0, 0, z0 + 0.03), (w, t * 1.2, 0.05), 0.008, 1), "plastic", 0x25282C)
    return asm, {"length": w, "width": t, "height": z1}



# ------------------------------------------------------------------------------------------------ Busse
# Solobus (12 m) und Gelenkbus aus zwei Teilen (`bus_front` 9 m mit Führerstand, `bus_rear` 8,1 m; dazwischen der Faltenbalg,
# zusammen 18 m): weiß mit roter Fläche unter den Fenstern, rote Front, ohne Logo und Schriftzug. Fenster und Türen sind
# aufgelegte Flächen, Räder mit dunklem Radkasten, Zielanzeige wie bei der Bahn eine Fläche mit Textur im Browser.

BUS_ROWS = [
    (0.34, 1.14, "dark"),
    (0.46, 1.25, "red"),
    (0.62, 1.275, "red"),
    (0.98, 1.28, "red"),
    (1.05, 1.28, "white"),
    (2.30, 1.272, "white"),
    (2.48, 1.255, "white"),
    (2.86, 1.18, "white"),
    (3.00, 0.92, "white"),
    (3.09, 0.5, "roof"),
    (3.12, 0.0, "roof"),
]
BUS_SPECS = {
    # Länge, Radachsen (x, Zwillingsreifen), Türen (x, Breite) an der rechten Seite, Fensterstreifen, Zielanzeige vorn/seitlich
    "bus_solo": dict(half=6.0, nose=True, tail=True, axles=[3.3, -3.0], doors=[(4.6, 1.15), (0.9, 1.25)],
                     spans=[(5.35, 5.78), (3.9, 5.15), (-0.9, 0.25), (-2.2, -0.9), (-5.7, -2.2)]),
    "bus_front": dict(half=4.5, nose=True, tail=False, axles=[3.1, -3.4], doors=[(3.2, 1.15), (-1.0, 1.25)],
                      spans=[(3.9, 4.3), (2.5, 3.7), (-0.4, 0.2), (-2.0, -1.65), (-4.2, -1.65)]),
    "bus_rear": dict(half=4.05, nose=False, tail=True, axles=[-2.1], doors=[(1.9, 1.25)],
                     spans=[(-0.4, 1.2), (-3.9, -0.4)]),
}


def bus_loft(spec, near, S):
    h = spec["half"]
    pts_top = [(-h, 3.12), (h, 3.12)]
    if spec["nose"]:
        pts_top = [(-h, 3.12), (h - 1.8, 3.12), (h - 0.9, 3.06), (h - 0.35, 2.92), (h - 0.08, 2.82), (h, 2.72)]
        bot_front = [(h - 0.4, 0.36), (h, 0.44)]
        wid_front = [(h - 1.0, 1.0), (h - 0.35, 0.975), (h - 0.06, 0.93), (h, 0.9)]
    else:
        bot_front = [(h, 0.36)]
        wid_front = [(h, 1.0)]
    if spec["tail"]:
        pts_top = [(-h, 2.92), (-h + 0.12, 3.02), (-h + 0.5, 3.1), (-h + 1.0, 3.12)] + [p for p in pts_top if p[0] > -h + 1.0]
        bot_back = [(-h, 0.4), (-h + 0.4, 0.36)]
        wid_back = [(-h, 0.93), (-h + 0.5, 0.98), (-h + 1.1, 1.0)]
    else:
        bot_back = [(-h, 0.36)]
        wid_back = [(-h, 1.0)]
    top = pchip(pts_top)
    bot = pchip(bot_back + [(-h + 1.0, 0.34), (h - 1.0, 0.34)] + bot_front)
    wid = pchip(wid_back + [(-h + 1.3, 1.0), (h - 1.3 if spec["nose"] else h - 0.3, 1.0)] + wid_front)
    z_lo, z_hi = BUS_ROWS[0][0], BUS_ROWS[-1][0]
    rows = BUS_ROWS if near else [BUS_ROWS[i] for i in (0, 1, 3, 4, 6, 7, 9, 10)]
    xs = sorted(set([-h, -h + 0.12, -h + 0.5, -h + 1.1, -h * 0.5, 0.0, h * 0.5, h - 1.6, h - 0.9, h - 0.35, h - 0.08, h] if near
                    else [-h, -h + 0.5, -h + 1.4, 0.0, h - 1.6, h - 0.6, h - 0.08, h]))
    bm = new_bm()
    rings = []
    for x in xs:
        zt, zb, wf = top(x), bot(x), wid(x)
        pts = [(w * wf, zb + (zt - zb) * (z - z_lo) / (z_hi - z_lo)) for (z, w, _m) in rows]
        right = [bm.verts.new((x, -w, z)) for (w, z) in pts[:-1]]
        center = bm.verts.new((x, 0, pts[-1][1]))
        left = [bm.verts.new((x, w, z)) for (w, z) in reversed(pts[:-1])]
        under = bm.verts.new((x, 0, pts[0][1]))
        rings.append(right + [center] + left + [under])
    n = len(rings[0])
    k_rows = len(rows) - 1
    for i in range(len(rings) - 1):
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k]))
            row = j if j < k_rows else (2 * k_rows - 1 - j if j < 2 * k_rows else -1)
            f.material_index = S["dark"] if row < 0 else S[rows[row][2]]
    for ring_, flip in ((rings[0], False), (rings[-1], True)):
        f = bm.faces.new(ring_ if flip else ring_[::-1])
        f.material_index = S["red"] if flip and spec["nose"] else S["dark"] if not flip and not spec["tail"] else S["white"]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, rings, rows


def disc_decal(surf, center, radius, to_origin, direction, offset, segs=14, floor=0.36):
    """Scheibe auf der Fläche (Radkasten); was unter dem Wagenboden läge, wird abgeflacht."""
    bm = new_bm()
    cu, cv = center
    cvert = surf.project(to_origin(cu, cv), direction, offset)
    if cvert is None:
        bm.free()
        return None
    ring = []
    for i in range(segs):
        a = i / segs * math.tau
        u, v = cu + math.cos(a) * radius, max(floor, cv + math.sin(a) * radius)
        p = surf.project(to_origin(u, v), direction, offset)
        if p is None:
            bm.free()
            return None
        ring.append(bm.verts.new(p))
    c = bm.verts.new(cvert)
    for i in range(segs):
        bm.faces.new((c, ring[i], ring[(i + 1) % segs]))
    mid = surf.hit(to_origin(cu, cv), direction)
    orient(bm, mid[1] if mid else Vector((0, 0, 1)))
    return bm


def make_bus(name: str, detail: str):
    near = detail == "near"
    spec = BUS_SPECS[name]
    h = spec["half"]
    asm = Asm(f"{name}-{detail}")
    S = {
        "red": asm.slot("body", TRAM_RED),
        "white": asm.slot("body", TRAM_WHITE),
        "roof": asm.slot("body", TRAM_GREY),
        "dark": asm.slot("plastic", TRAM_DARK),
    }
    loft, rings, rows = bus_loft(spec, near, S)
    if near:
        loft.edges.layers.float.get("crease_edge") or loft.edges.layers.float.new("crease_edge")
        loft.edges.ensure_lookup_table()
        k_rows = len(rows) - 1
        for j, val in ((1, 0.9), (3, 0.5), (4, 0.9), (6, 0.9)):
            for i in range(len(rings) - 1):
                e = loft.edges.get((rings[i][j], rings[i + 1][j]))
                if e:
                    set_crease(loft, [e], val)
        for ring_ in (rings[0], rings[-1]):
            for j in range(len(ring_)):
                e = loft.edges.get((ring_[j], ring_[(j + 1) % len(ring_)]))
                if e:
                    set_crease(loft, [e], 1.0)
        body = subsurf(loft, 1)
        loft.free()
    else:
        body = loft
    surf = Surface(body)
    merge_into(asm.bm, body.copy())
    signs = []
    fx = h + 2.0
    front = lambda u, v: (fx, u, v)
    if spec["nose"]:
        for corners, kind, colr, lift, bulge in (
            ([(-1.08, 1.10), (1.08, 1.10), (1.08, 2.58), (-1.08, 2.58)], "plastic", 0x0C0D0F, 0.007, 0.0),
            ([(-1.03, 1.15), (1.03, 1.15), (1.03, 2.53), (-1.03, 2.53)], "glass", 0x1B2530, 0.014, 0.02),
        ):
            b = quad_patch(surf, corners, 8 if near else 2, 5 if near else 1, front, (-1, 0, 0), lift, bulge)
            if b:
                asm.add(b, kind, colr)
        for sy in (1, -1):
            lo, hi = sorted((sy * 0.86, sy * 1.12))
            b = quad_patch(surf, [(lo, 0.6), (hi, 0.6), (hi, 0.82), (lo, 0.82)], 4 if near else 1, 2 if near else 1, front, (-1, 0, 0), 0.012)
            if b:
                asm.add(b, "light_front", 0xFFF3D6)
        b = quad_patch(surf, [(-0.95, 2.58), (0.95, 2.58), (0.95, 2.80), (-0.95, 2.80)], 6 if near else 2, 2 if near else 1, front, (-1, 0, 0), 0.009)
        if b:
            asm.add(b, "plastic", 0x08090A)
        hit = surf.hit(front(0, 2.69), (-1, 0, 0))
        if hit:
            signs.append({"id": "front", "p": to_scene(hit[0] + hit[1] * 0.014), "n": to_scene(hit[1]), "w": 1.8, "h": 0.2})
        asm.add(rbox((h - 0.02, 0, 0.5), (0.2, 2.2, 0.2), 0.05, 1), "plastic", 0x25282C)
        if near:
            for sy in (1, -1):
                asm.add(tube((h - 0.5, sy * 1.2, 2.2), (h - 0.55, sy * 1.42, 2.3), 0.02, 0.02, 6), "plastic", 0x25282C)
                asm.add(rbox((h - 0.55, sy * 1.46, 2.3), (0.07, 0.07, 0.5), 0.02, 1), "plastic", 0x25282C)
            b = ribbon(surf, [(-0.6, 1.55), (0.0, 1.62), (0.6, 1.55)], 0.02, front, (-1, 0, 0), 0.02)
            if b:
                asm.add(b, "plastic", 0x08090A)
    if spec["tail"]:
        rear = lambda u, v: (-h - 2.0, u, v)
        for sy in (1, -1):
            lo, hi = sorted((sy * 0.78, sy * 1.08))
            b = quad_patch(surf, [(lo, 0.7), (hi, 0.7), (hi, 1.2), (lo, 1.2)], 3 if near else 1, 3 if near else 1, rear, (1, 0, 0), 0.01)
            if b:
                asm.add(b, "light_rear", 0xE01810)
        b = quad_patch(surf, [(-0.8, 1.55), (0.8, 1.55), (0.8, 2.5), (-0.8, 2.5)], 4 if near else 1, 3 if near else 1, rear, (1, 0, 0), 0.01)
        if b:
            asm.add(b, "window_lit", 0x2B3540)
        asm.add(rbox((-h + 0.05, 0, 0.5), (0.2, 2.2, 0.2), 0.05, 1), "plastic", 0x25282C)
    # Seitenflächen: Fenster, Türen, Radkästen
    glass_col = 0x2B3540
    for sy in (1, -1):
        side = lambda u, v, sy=sy: (u, sy * 4, v)
        sdir = (0, -sy, 0)
        right_side = sy < 0
        door_xs = [d[0] for d in spec["doors"]] if right_side else []
        for a, b_ in spec["spans"]:
            if not right_side and a > h - 1.2 and spec["nose"]:
                b_ = min(b_, h - 0.9)
            b = quad_patch(surf, [(a, 1.08), (b_, 1.08), (b_, 2.28), (a, 2.28)], 3 if near else 1, 2 if near else 1, side, sdir, 0.012)
            if b:
                asm.add(b, "window_lit", glass_col)
        if right_side:
            for dx, dw in spec["doors"]:
                x0, x1 = dx - dw / 2, dx + dw / 2
                for lo, hi, kind, colr, lift in (
                    (0.36, 2.30, "plastic", 0x2E3236, 0.010),
                ):
                    b = quad_patch(surf, [(x0, lo), (x1, lo), (x1, hi), (x0, hi)], 2 if near else 1, 3 if near else 1, side, sdir, lift)
                    if b:
                        asm.add(b, kind, colr)
                for xa, xb in ((x0 + 0.05, dx - 0.015), (dx + 0.015, x1 - 0.05)):
                    b = quad_patch(surf, [(xa, 1.07), (xb, 1.07), (xb, 2.25), (xa, 2.25)], 2 if near else 1, 3 if near else 1, side, sdir, 0.016)
                    if b:
                        asm.add(b, "window_lit", 0x3A4755)
                    b = quad_patch(surf, [(xa, 0.40), (xb, 0.40), (xb, 1.03), (xa, 1.03)], 2 if near else 1, 2 if near else 1, side, sdir, 0.016)
                    if b:
                        asm.add(b, "body", TRAM_RED)
        for ax in spec["axles"]:
            b = disc_decal(surf, (ax, 0.52), 0.66, side, sdir, 0.011, 16 if near else 8)
            if b:
                asm.add(b, "interior", 0x0B0B0C)
    # Zielanzeige an der rechten Seite, über der Vordertür
    if spec["nose"]:
        dx0 = spec["doors"][0][0]
        sx = dx0 + 1.3 if dx0 + 1.3 < h - 0.3 else dx0 - 1.3
        side_r = lambda u, v: (u, -4, v)
        b = quad_patch(surf, [(sx - 0.55, 2.0), (sx + 0.55, 2.0), (sx + 0.55, 2.22), (sx - 0.55, 2.22)], 4 if near else 1, 2 if near else 1, side_r, (0, 1, 0), 0.016)
        if b:
            asm.add(b, "plastic", 0x08090A)
        hit = surf.hit(side_r(sx, 2.11), (0, 1, 0))
        if hit:
            signs.append({"id": "side", "p": to_scene(hit[0] + hit[1] * 0.02), "n": to_scene(hit[1]), "w": 1.05, "h": 0.2})
    # Räder
    for ax in spec["axles"]:
        for sy in (1, -1):
            for mesh_, kind, colr in wheel_parts(0.52, 0.17, detail, 6):
                xf_verts(mesh_, Matrix.Translation((ax, 0, 0.52)) @ Matrix.Rotation(math.pi if sy < 0 else 0, 4, "Z") @ Matrix.Translation((0, 1.12, 0)))
                asm.add(mesh_, kind, colr)
    # Dach
    if spec["nose"] or name == "bus_rear":
        asm.add(rbox((-h * 0.25, 0, 3.22), (min(3.4, h * 0.9), 1.7, 0.26), 0.07, 1), "body", 0x9DA1A6)
    # Faltenbalg
    if name == "bus_front":
        asm.add(rbox((-h - 0.25, 0, 1.7), (0.55, 2.36, 2.7), 0.07, 1), "rubber", 0x1A1A1C)
        if near:
            for k in range(5):
                asm.add(rbox((-h - 0.05 - k * 0.1, 0, 1.7), (0.04, 2.42, 2.76), 0.015, 1), "rubber", 0x242426)
    if name == "bus_rear":
        asm.add(rbox((h + 0.25, 0, 1.7), (0.55, 2.36, 2.7), 0.07, 1), "rubber", 0x1A1A1C)
        if near:
            for k in range(5):
                asm.add(rbox((h + 0.05 + k * 0.1, 0, 1.7), (0.04, 2.42, 2.76), 0.015, 1), "rubber", 0x242426)
    body.free()
    return asm, {"length": 2 * h + (0.5 if name != "bus_solo" else 0), "width": 2.56, "height": 3.12, "signs": signs}



# ------------------------------------------------------------------------------------------------ Ausgabe


def hemisphere_dirs(n: int):
    """Feste Strahlrichtungen (Kosinus-gewichtet) um die Z-Achse."""
    dirs = []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        u = (i + 0.5) / n
        r = math.sqrt(u)
        a = i * golden
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(1 - u))))
    return dirs


def export_asm(asm: Asm, rays: int = 10):
    """Dreiecke je Material: Position (Tausendstel, Y oben), Normale, Verdeckung, Indizes. Rechnet die Verdeckung."""
    mesh = bpy.data.meshes.new("x")
    asm.bm.to_mesh(mesh)
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(38))
    mesh.calc_loop_triangles()
    verts = [v.co.copy() for v in mesh.vertices]
    tris = [tuple(t.vertices) for t in mesh.loop_triangles]
    bvh = BVHTree.FromPolygons(verts, tris)
    normals = mesh.corner_normals
    dirs = hemisphere_dirs(rays)
    max_d = 0.75
    parts = {}
    for t in mesh.loop_triangles:
        key = asm.slots[t.material_index]
        part = parts.setdefault(key, dict(map={}, pos=[], nrm=[], ao=[], idx=[]))
        for loop, vi in zip(t.loops, t.vertices):
            n = normals[loop].vector
            nq = (round(n.x * 127), round(n.y * 127), round(n.z * 127))
            k = (vi, nq)
            if k not in part["map"]:
                co = verts[vi]
                nv = Vector((nq[0], nq[1], nq[2])).normalized() if any(nq) else Vector((0, 0, 1))
                # Verdeckung: Strahlen in die Halbkugel um die Normale, gegen das Netz und den Boden (z = 0)
                tx = nv.cross(Vector((0, 0, 1)) if abs(nv.z) < 0.9 else Vector((1, 0, 0))).normalized()
                ty = nv.cross(tx)
                occ = 0.0
                origin = co + nv * 0.01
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
                # Blender (x vorn, y seitlich, z oben) -> Szene (x vorn, y oben, z = -y)
                part["pos"].extend([round(co.x * 1000), round(co.z * 1000), round(-co.y * 1000)])
                part["nrm"].extend([nq[0], nq[2], -nq[1]])
                part["ao"].append(round(ao * 255))
            part["idx"].append(part["map"][k])
    mesh_tris = len(mesh.loop_triangles)
    bpy.data.meshes.remove(mesh)
    out = []
    for (kind, color), part in parts.items():
        n = len(part["pos"]) // 3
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
    return out, mesh_tris


def b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


def blender_copy(asm: Asm, location):
    """Legt das Modell in die Blender-Datei (zum Ansehen und Nachbearbeiten)."""
    obj = asm.to_object(location)
    mesh = obj.data
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(38))
    return obj


MODELS = {}


def register(name):
    def deco(fn):
        MODELS[name] = fn
        return fn

    return deco


# Autos, Taxi, Lieferwagen, Fahrrad und E-Roller baut road_vehicles.py (eigene Räder, Mulden statt aufgelegter Flächen).
for _name in road_vehicles.NAMES:
    MODELS[_name] = None
MODELS["stroller"] = make_stroller
MODELS["tram_head"] = lambda detail: make_tram(True, detail)
MODELS["tram_tail"] = lambda detail: make_tram(False, detail)
MODELS["tram_door"] = make_tram_door
for _bus in BUS_SPECS:
    MODELS[_bus] = (lambda detail, _bus=_bus: make_bus(_bus, detail))

TRANSIT = ("tram_head", "tram_tail", "tram_door", "bus_solo", "bus_front", "bus_rear")


def main(argv) -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    only = [a for a in argv if not a.startswith("-")]
    write = "--write" in argv
    names = only or list(MODELS)
    data = {"version": 1, "units": "mm", "kinds": KINDS, "models": {}}
    total = 0
    road_vehicles.configure(KINDS, BLENDER_LOOK)
    for i, name in enumerate(names):
        if name in road_vehicles.NAMES:
            data["models"][name] = road_vehicles.build_entry(name, i)
            total += sum(data["models"][name]["triangles"].values())
            continue
        entry = {"lods": {}}
        for j, detail in enumerate(("near", "far")):
            asm = MODELS[name](detail)
            if isinstance(asm, tuple):
                asm, extra = asm
                entry.update(extra)
            parts, tris = export_asm(asm, 10 if detail == "near" else 6)
            entry["lods"][detail] = parts
            blender_copy(asm, (i * 7, j * 12, 0))
            print(f"{name}-{detail}: {tris} Dreiecke, {len(parts)} Teile")
            total += tris
            asm.bm.free()
        data["models"][name] = entry
    if only and not write:
        out = Path("/tmp/vehicles-partial.json")
        out.write_text(json.dumps(data, separators=(",", ":")))
        print(f"geschrieben: {out} ({out.stat().st_size // 1024} KB), Dreiecke gesamt {total}")
        return 0
    # Autos, Räder und Kleinteile stehen in vehicles.json, Bahn und Busse in transit.json (je unter 1,5 MB).
    for path, keep in ((OUT_JSON, lambda n: n not in TRANSIT), (OUT_TRANSIT, lambda n: n in TRANSIT)):
        models = {n: m for n, m in data["models"].items() if keep(n)}
        if only:
            old = json.loads(path.read_text()) if path.exists() else {"version": 1, "units": "mm", "kinds": KINDS, "models": {}}
            old["models"].update(models)
            old["kinds"] = KINDS
            file_data = old
        else:
            file_data = dict(data, models=models)
        if not models:
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(file_data, separators=(",", ":")))
        print(f"geschrieben: {path} ({path.stat().st_size // 1024} KB)")
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"Dreiecke gesamt {total}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
