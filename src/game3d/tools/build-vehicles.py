#!/usr/bin/env python3
"""Fahrzeuge für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben.

Modelle: sechs Autos (Kleinwagen, Kombi, Limousine, SUV, Lieferwagen, Taxi), Fahrrad und E-Roller (gebaut in
`road_vehicles.py`, siehe dort), Kinderwagen (hier); Stadtbahn und Busse baut `build-transit.py`. Jedes Modell in zwei
Stufen: "near" (voll detailliert) und "far" (wenige hundert Dreiecke). Bei den Straßenfahrzeugen sind die Räder eigene Teile
mit Drehpunkt in der Radmitte (`wheelParts`), beim Zweirad auch die Gabel mit Lenker (`forkParts`).

Jede Fläche trägt ein Material (Stelle im Blender-Modell). Der Browser kennt diese Arten ("kinds"):
  paint (Lack, tönbar je Fahrzeug), glass, rubber, chrome, plastic, interior (dunkel), light_front, light_rear (leuchten
  nachts), metal, plate, body (fester Lack ohne Tönung, Stadtbahn und Bus), window_lit (Fenster leuchten nachts von innen), sign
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
  python3 src/game3d/tools/build-vehicles.py klein --write  nur diese Modelle, in vehicles.json eingetragen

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

EXTRA = {
    "klein": dict(length=3.9, width=1.74),
}


# Stadtbahn und Busse baut `build-transit.py` (nutzt die Helfer dieser Datei, schreibt transit.json).
TRANSIT = ()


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
