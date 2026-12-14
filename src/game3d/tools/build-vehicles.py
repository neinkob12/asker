#!/usr/bin/env python3
"""Fahrzeuge für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben.

Modelle: sechs Autos (Kleinwagen, Kombi, Limousine, SUV, Lieferwagen, Taxi), Fahrrad, E-Roller, Stadtbahn (Kopfteil vorn
und hinten) und Kinderwagen. Jedes Modell in zwei Stufen: "near" (voll detailliert: glatte Karosserie aus einem
Querschnitts-Loft mit Subdivision Surface, Radkästen per Boolean, Scheibenrahmen und Dichtungen, Türspalte, Griffe,
Spiegel, Scheinwerfer mit Linse, Rückleuchten, Grill, Stoßfänger, Auspuff, Kennzeichen, Räder mit Reifenprofil, Felgen und
Bremsscheibe) und "far" (400 bis 900 Dreiecke, ohne Kleinteile).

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
  python3 src/game3d/tools/build-vehicles.py klein bike nur diese Modelle (Zwischenstand, schreibt die Datei nicht)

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

import bpy  # zuerst: bringt bmesh und mathutils mit
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT_JSON = ROOT / "world" / "data" / "vehicles.json"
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


# ------------------------------------------------------------------------------------------------ Autos

CARS = {
    # length, width, wheel radius, axle x (front), clearance; Profile von hinten (-x) nach vorn (+x)
    "klein": dict(
        length=3.9, width=1.74, r=0.30, axle=1.2, clear=0.17, belt=0.93, tumble=0.17, roof=1.47,
        top=[(-1.95, 0.86), (-1.9, 0.98), (-1.7, 1.18), (-1.4, 1.38), (-1.0, 1.455), (0.0, 1.47), (0.45, 1.40),
             (0.82, 0.97), (1.2, 0.93), (1.65, 0.85), (1.88, 0.73), (1.95, 0.63)],
        bot=[(-1.95, 0.36), (-1.78, 0.22), (-1.3, 0.17), (1.3, 0.17), (1.75, 0.22), (1.95, 0.33)],
        wind=(0.82, 0.08), rear=(-1.1, -1.83),  # (Fuß der Frontscheibe, Dachvorderkante), (Dachhinterkante, Fuß Heck)
        body="hatch", nose=0.70, win_b=-0.08, plate_z=0.42, deck=0.9, hood_top=0.93,
    ),
    "kombi": dict(
        length=4.65, width=1.80, r=0.32, axle=1.4, clear=0.17, belt=0.96, tumble=0.17, roof=1.47,
        top=[(-2.325, 0.98), (-2.28, 1.12), (-2.15, 1.34), (-1.95, 1.455), (-1.0, 1.47), (0.15, 1.46), (0.55, 1.36),
             (0.98, 0.99), (1.4, 0.95), (2.0, 0.85), (2.25, 0.73), (2.325, 0.62)],
        bot=[(-2.325, 0.36), (-2.1, 0.22), (-1.5, 0.17), (1.5, 0.17), (2.05, 0.22), (2.325, 0.34)],
        wind=(0.98, 0.15), rear=(-1.95, -2.26),
        body="wagon", nose=0.72, win_b=-0.1, plate_z=0.45, deck=0.98, hood_top=0.96,
    ),
    "limousine": dict(
        length=4.7, width=1.82, r=0.32, axle=1.4, clear=0.17, belt=0.95, tumble=0.18, roof=1.44,
        top=[(-2.35, 0.90), (-2.3, 0.98), (-1.95, 1.0), (-1.62, 0.99), (-1.25, 1.18), (-0.85, 1.40), (-0.2, 1.445),
             (0.25, 1.43), (0.6, 1.30), (0.98, 0.98), (1.5, 0.94), (2.1, 0.83), (2.32, 0.72), (2.35, 0.66)],
        bot=[(-2.35, 0.38), (-2.15, 0.22), (-1.5, 0.17), (1.5, 0.17), (2.1, 0.22), (2.35, 0.34)],
        wind=(0.98, 0.18), rear=(-0.95, -1.5),
        body="sedan", nose=0.74, win_b=-0.12, plate_z=0.45, deck=1.0, hood_top=0.96,
    ),
    "suv": dict(
        length=4.5, width=1.86, r=0.37, axle=1.38, clear=0.24, belt=1.1, tumble=0.13, roof=1.66,
        top=[(-2.25, 1.10), (-2.2, 1.28), (-2.05, 1.58), (-1.8, 1.66), (-0.8, 1.675), (0.1, 1.66), (0.5, 1.5),
             (0.88, 1.13), (1.3, 1.1), (1.9, 1.03), (2.2, 0.93), (2.25, 0.82)],
        bot=[(-2.25, 0.40), (-2.05, 0.28), (-1.5, 0.24), (1.5, 0.24), (2.0, 0.28), (2.25, 0.38)],
        wind=(0.9, 0.12), rear=(-2.0, -2.2),
        body="suv", nose=0.95, win_b=-0.1, plate_z=0.52, deck=1.1, hood_top=1.1,
    ),
    "van": dict(
        length=5.4, width=2.0, r=0.34, axle=1.65, clear=0.22, belt=1.28, tumble=0.04, roof=2.38,
        top=[(-2.7, 2.30), (-2.64, 2.36), (-2.4, 2.39), (-0.5, 2.40), (1.1, 2.39), (1.45, 2.3), (1.95, 1.34),
             (2.1, 1.22), (2.45, 1.05), (2.65, 0.9), (2.7, 0.8)],
        bot=[(-2.7, 0.50), (-2.5, 0.34), (-2.0, 0.24), (2.0, 0.24), (2.5, 0.3), (2.7, 0.4)],
        wind=(1.95, 1.25), rear=(-2.4, -2.66),
        body="van", nose=1.02, win_b=0.4, plate_z=0.62, deck=2.3, hood_top=1.22,
    ),
}
CARS["taxi"] = dict(CARS["limousine"], body="taxi")


def car_stations(p, detail):
    L = p["length"] / 2
    keys = [p["wind"][0], p["wind"][1], p["rear"][0], p["rear"][1], p["wind"][0] - 0.15, p["rear"][0] + 0.15]
    ends = [L, L - 0.05, L - 0.16, L - 0.36, -L, -L + 0.05, -L + 0.16, -L + 0.36]
    xs = set(round(v, 3) for v in keys + ends)
    step = 0.4 if detail == "near" else 0.6
    x = -L + 0.5
    while x < L - 0.5:
        xs.add(round(x, 3))
        x += step
    xs = sorted(xs)
    out = [xs[0]]
    gap = 0.1 if detail == "near" else 0.14
    for x in xs[1:]:
        if x - out[-1] >= gap or x in (L, -L):
            out.append(x)
    return out


def car_body(p, S, detail="near"):
    """Karosserie als Loft aus Querschnitten (Blender: X vorn, Y seitlich, Z oben). Gibt (bmesh, funktionen) zurück."""
    L = p["length"] / 2
    W = p["width"] / 2
    top = pchip(p["top"])
    bot = pchip(p["bot"])
    wind0, wind1 = p["wind"]
    rear0, rear1 = p["rear"]

    def cab(x):
        # 0 vor der Frontscheibe und hinter der Heckscheibe, 1 im Dach
        front = smoothstep(wind0, wind1, x) if wind0 > wind1 else smoothstep(wind0, wind1, x)
        back = smoothstep(rear1, rear0, x)
        return min(front, back)

    nose = pchip([(-L, 0.8), (-L + 0.25, 0.96), (-L + 0.7, 1.0), (L - 0.7, 1.0), (L - 0.25, 0.95), (L, 0.8)])
    van = p["body"] == "van"

    def width(x):
        return W * nose(x)

    def belt_z(x):
        c = cab(x)
        zt = top(x)
        return zt - 0.09 + (p["belt"] - (zt - 0.09)) * c if not van else (zt - 0.09) + (p["belt"] - (zt - 0.09)) * min(1, c * 1.0)

    ring_defs = []

    def ring(x):
        zt, zb, wv, c = top(x), bot(x), width(x), cab(x)
        zbelt = min(belt_z(x), zt - 0.04)
        edge_drop = 0.035 + 0.04 * c
        zedge = zt - edge_drop
        tum = p["tumble"]
        w_belt = wv * 0.975
        w_mid = wv * (0.975 - 0.35 * tum * c)
        w_edge = wv * (0.94 - tum * c)
        w_q = w_edge * 0.5
        pts = [
            (0.0, zb),
            (wv * 0.78, zb),
            (wv * 0.965, zb + (zbelt - zb) * 0.1),
            (wv, zb + (zbelt - zb) * 0.52),
            (w_belt, zbelt),
            (w_mid, (zbelt + zedge) / 2),
            (w_edge, zedge),
            (w_q, zt - 0.004),
            (0.0, zt),
        ]
        return pts

    xs = car_stations(p, detail)
    rings = [ring(x) for x in xs]
    if detail == "far":
        # weniger Punkte: Unterseite, Seite, Gürtel, Dachkante, Mitte
        rings = [[r[0], r[1], r[3], r[4], r[6], r[8]] for r in rings]
    bm = new_bm()
    n_half = len(rings[0])
    grid = []
    for x, r in zip(xs, rings):
        verts = []
        # rechts (Y negativ in Blender = rechts, wir bauen symmetrisch): von unten Mitte nach oben Mitte, dann links zurück
        for (y, z) in r:
            verts.append(bm.verts.new((x, -y, z)))
        for (y, z) in reversed(r[1:-1]):
            verts.append(bm.verts.new((x, y, z)))
        grid.append(verts)
    m = len(grid[0])
    near = detail == "near"
    clad = p.get("clad", 1)

    def seg(j):
        return j if j < n_half - 1 else 2 * n_half - 3 - j

    for i in range(len(grid) - 1):
        at_end = abs((xs[i] + xs[i + 1]) / 2) > L - 0.42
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
    # Stirnflächen als Leiter aus Vierecken (damit der untere Stoßfänger ein eigenes Material bekommen kann)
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
    # Kanten für Creases: Schulterlinie und Kappenränder
    funcs = dict(top=top, bot=bot, width=width, cab=cab, belt=belt_z)
    return bm, funcs, grid, n_half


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


def mirror_y(bm):
    xf_verts(bm, Matrix.Scale(-1, 4, (0, 1, 0)))
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return bm


def body_pane_polys(p):
    """Seitenscheiben als Vierecke im Seitenriss (x, z), Ecken unten vorn, unten hinten, oben hinten, oben vorn."""
    w0, w1 = p["wind"]
    r0, r1 = p["rear"]
    belt, roof = p["belt"], p["roof"]
    ztop = roof - 0.105
    zb = belt + 0.025
    t = (ztop - belt) / (roof - belt)
    xa_top = w0 + (w1 - w0) * t - 0.06
    xa_bot = w0 - 0.05
    xb = w0 - 0.95
    body = p["body"]
    if body == "van":
        return [[(w0 - 0.07, zb), (w0 - 0.95, zb), (w0 - 0.95, 2.18), (w0 - 0.38, 2.18)]], xb
    panes = [[(xa_bot, zb), (xb + 0.02, zb), (xb + 0.02, ztop), (xa_top, ztop)]]
    if body in ("sedan", "taxi"):
        back_b, back_t = r1 + 0.2, r0 + 0.05
    elif body == "wagon":
        back_b, back_t = r1 + 0.1, r0 + 0.04
    else:
        back_b, back_t = r1 + 0.12, r0 + 0.05
    panes.append([(xb - 0.05, zb), (back_b, zb), (back_t, ztop), (xb - 0.05, ztop)])
    return panes, xb


def lift_decal(bm, surf, direction, extra):
    """Schiebt ein auf die Fläche projiziertes Teil um extra weiter entlang seiner eigenen Normalen nach außen."""
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * extra


def make_car(name: str, p: dict, detail: str):
    near = detail == "near"
    asm = Asm(f"{name}-{detail}")
    L, W = p["length"] / 2, p["width"] / 2
    r, axle = p["r"], p["axle"]
    clear = p["clear"]
    body_type = p["body"]
    w0, w1 = p["wind"]
    r0, r1 = p["rear"]
    belt, roof = p["belt"], p["roof"]
    S = {
        k: asm.slot(*v)
        for k, v in dict(
            paint=("paint", 0xFFFFFF),
            glass=("glass", 0x10161C),
            plastic=("plastic", 0x151618),
            interior=("interior", 0x0B0B0C),
        ).items()
    }
    sub, funcs, grid, n_half = car_body(p, S, detail)
    m = len(grid[0])
    top, bot, width, cab = funcs["top"], funcs["bot"], funcs["width"], funcs["cab"]
    if near:
        sub.edges.layers.float.get("crease_edge") or sub.edges.layers.float.new("crease_edge")
        sub.edges.ensure_lookup_table()
        for j, val in ((4, 0.6), (m - 4, 0.6), (1, 1.0), (m - 1, 1.0), (2, 0.35), (m - 2, 0.35)):
            for i in range(len(grid) - 1):
                e = sub.edges.get((grid[i][j], grid[i + 1][j]))
                if e:
                    set_crease(sub, [e], val)
        for ring_ in (grid[0], grid[-1]):
            for j in range(m):
                e = sub.edges.get((ring_[j], ring_[(j + 1) % m]))
                if e:
                    set_crease(sub, [e], 1.0)
        body = subsurf(sub, 1)
        sub.free()
        cut = new_bm()
        for sx in (1, -1):
            for sy in (1, -1):
                merge_into(cut, tube((sx * axle, sy * (W - 0.42), r), (sx * axle, sy * (W + 0.2), r), r + 0.085, r + 0.085, 28))
        body = boolean_cut(body, cut)
        cut.free()
        bmesh.ops.recalc_face_normals(body, faces=body.faces)
        # Radkästen: Schnittflächen des Ausschnitts dunkel
        body.faces.ensure_lookup_table()
        for f in body.faces:
            c = f.calc_center_median()
            ay = abs(c.y)
            if ay < W - 0.56:
                continue
            for wx in (axle, -axle):
                d = math.hypot(c.x - wx, c.z - r)
                if d < r + 0.1 and ((abs(f.normal.y) < 0.6 and abs(d - (r + 0.085)) < 0.03) or ay < W - 0.37):
                    f.material_index = S["interior"]
    else:
        body = sub
    surf = Surface(body)

    # ---- Scheiben: auf die Karosserie projiziert, mit schwarzer Dichtung darunter
    corners_side, xb = body_pane_polys(p)
    tum = p["tumble"]

    def inner_w(x):
        return width(x) * (0.94 - tum * cab(x)) - 0.09

    def glass_decal(corners, to_origin, direction, grow=0.0):
        cx = sum(c[0] for c in corners) / 4
        cz = sum(c[1] for c in corners) / 4

        def at(u, v):
            a, b, c_, d = corners
            x = (1 - u) * (1 - v) * a[0] + u * (1 - v) * b[0] + u * v * c_[0] + (1 - u) * v * d[0]
            z = (1 - u) * (1 - v) * a[1] + u * (1 - v) * b[1] + u * v * c_[1] + (1 - u) * v * d[1]
            x += grow * (1 if x > cx else -1)
            z += grow * (1 if z > cz else -1)
            return to_origin(x, z)

        return patch(surf, (0, 1), (0, 1), 9 if near else 3, 3 if near else 1, at, direction, 0.0)

    def add_glass(corners, to_origin, direction):
        if near:
            b = glass_decal(corners, to_origin, direction, 0.018)
            if b:
                lift_decal(b, surf, direction, 0.006)
                asm.add(b, "plastic", 0x08090A)
        g = glass_decal(corners, to_origin, direction, 0.0)
        if g:
            lift_decal(g, surf, direction, 0.011 if near else 0.006)
            asm.add(g, "glass", 0x10161C)

    for corners in corners_side:
        for sy in (1, -1):
            add_glass(corners, lambda x, z, sy=sy: (x, sy * (W + 1), z), (0, -sy, 0))
    wsh = [(w0 - 0.025, -inner_w(w0 - 0.025)), (w0 - 0.025, inner_w(w0 - 0.025)), (w1 + 0.05, inner_w(w1 + 0.05)), (w1 + 0.05, -inner_w(w1 + 0.05))]
    add_glass(wsh, lambda x, y: (x, y, 4.0), (0, 0, -1))
    if p["body"] != "van":
        rg = [(r1 + 0.05, -inner_w(r1 + 0.05)), (r1 + 0.05, inner_w(r1 + 0.05)), (r0 - 0.05, inner_w(r0 - 0.05)), (r0 - 0.05, -inner_w(r0 - 0.05))]
        add_glass(rg, lambda x, y: (x, y, 4.0), (0, 0, -1))
    bm_mesh = bpy.data.meshes.new("b")
    body.to_mesh(bm_mesh)
    asm.bm.from_mesh(bm_mesh)  # Materialstellen stimmen mit den Stellen von asm überein
    bpy.data.meshes.remove(bm_mesh)

    # ---- Räder
    wcenters = []
    for sx in (1, -1):
        for sy in (1, -1):
            wy = sy * (W - 0.165)
            for k, (wb, kind, color) in enumerate(wheel_parts(r, 0.105 if r < 0.34 else 0.12, detail)):
                if sy < 0:
                    mirror_y(wb)
                xf_verts(wb, Matrix.Translation((sx * axle, wy, r)) @ Matrix.Rotation(0.35 * (sx + 2), 4, "Y"))
                asm.add(wb, kind, color)
            wcenters.append((sx * axle, wy, r))

    # ---- Lichter
    zt_f, zt_r = top(L), top(-L)
    zb_f, zb_r = bot(L), bot(-L)
    if body_type == "van":
        lf = [(0.52 * W, zb_f + 0.3), (0.78 * W, zb_f + 0.3), (0.78 * W, zb_f + 0.46), (0.52 * W, zb_f + 0.44)]
        lr = [(0.62 * W, 0.85), (0.8 * W, 0.85), (0.8 * W, 1.55), (0.62 * W, 1.55)]
    elif body_type == "suv":
        lf = [(0.42 * W, zt_f - 0.2), (0.75 * W, zt_f - 0.2), (0.75 * W, zt_f - 0.03), (0.42 * W, zt_f - 0.075)]
        lr = [(0.5 * W, zt_r - 0.34), (0.77 * W, zt_r - 0.34), (0.77 * W, zt_r - 0.07), (0.5 * W, zt_r - 0.1)]
    else:
        lf = [(0.4 * W, zt_f - 0.185), (0.75 * W, zt_f - 0.165), (0.75 * W, zt_f - 0.03), (0.4 * W, zt_f - 0.07)]
        lr = [(0.45 * W, zt_r - 0.3), (0.77 * W, zt_r - 0.3), (0.77 * W, zt_r - 0.065), (0.45 * W, zt_r - 0.1)]

    def lamp(corners, front, kind, color, off, bulge, grow=0.0, nu=8, nv=3):
        direction = (-1, 0, 0) if front else (1, 0, 0)
        xo = L + 1 if front else -L - 1
        for sy in (1, -1):
            cs = [(sy * c[0], c[1]) for c in corners]
            if sy < 0:
                cs = [cs[1], cs[0], cs[3], cs[2]]
            b = quad_patch(surf, cs, nu if near else 2, nv if near else 1, lambda u, v: (xo, u, v), direction, off, bulge if near else 0.0, grow)
            if b is not None:
                asm.add(b, kind, color)

    if near:
        lamp(lf, True, "plastic", 0x151618, 0.0015, 0.0, 0.02)
        lamp(lr, False, "plastic", 0x151618, 0.0015, 0.0, 0.018)
    lamp(lf, True, "light_front", 0xFFF3D6, 0.004, 0.012)
    lamp(lr, False, "light_rear", 0xE01810, 0.004, 0.01)

    if near:
        # Grill, Lufteinlässe
        gz0 = zt_f - 0.2 if body_type != "van" else zb_f + 0.46
        gz1 = gz0 + (0.1 if body_type != "van" else 0.26)
        gw = 0.27 * W
        for sy in (0,):
            b = patch(surf, (-gw, gw), (gz0, gz1), 8, 2, lambda u, v: (L + 1, u, v), (-1, 0, 0), 0.003)
            if b:
                asm.add(b, "plastic", 0x0C0D0E)
            for k in range(3):
                zc = gz0 + (k + 1) * (gz1 - gz0) / 4
                b = patch(surf, (-gw + 0.02, gw - 0.02), (zc - 0.006, zc + 0.006), 8, 1, lambda u, v: (L + 1, u, v), (-1, 0, 0), 0.009)
                if b:
                    asm.add(b, "chrome", 0xB8BCC2)
            fr = patch(surf, (-gw - 0.015, gw + 0.015), (gz0 - 0.012, gz1 + 0.012), 8, 2, lambda u, v: (L + 1, u, v), (-1, 0, 0), 0.0015)
            if fr:
                asm.add(fr, "chrome", 0x9A9EA4)
        iz0, iz1 = zb_f + 0.07, zb_f + 0.17
        for sy in (1, -1):
            ya, yb = sorted((sy * 0.30 * W, sy * 0.6 * W))
            b = patch(surf, (ya, yb), (iz0, iz1), 6, 2, lambda u, v: (L + 1, u, v), (-1, 0, 0), 0.003)
            if b:
                asm.add(b, "plastic", 0x08090A)
        # Kennzeichen
        for front in (True, False):
            sgn = 1 if front else -1
            pz = p["plate_z"] + (0 if front else 0.12)
            res = surf.hit((sgn * (L + 1), 0, pz), (-sgn, 0, 0))
            if res:
                px = res[0].x + sgn * 0.011
                asm.add(rbox((px, 0, pz), (0.012, 0.52, 0.11), 0.0), "plate", 0xE8E8E0)
                asm.add(rbox((px + sgn * 0.002, -0.2375, pz), (0.014, 0.045, 0.11), 0.0), "plate", 0x1F3FA0)
                rng = random.Random(f"{name}-{front}")
                for k in range(6):
                    cx = -0.16 + k * 0.062 + (0.03 if k > 2 else 0)
                    asm.add(rbox((px + sgn * 0.003, cx, pz), (0.012, 0.038, rng.choice((0.062, 0.062, 0.05))), 0.0), "plate", 0x1A1A1C)
        # Spiegel
        xm = w0 - 0.2 + (0.05 if body_type == "van" else 0)
        zm = belt + 0.07
        wside = width(xm) * 0.975
        for sy in (1, -1):
            big = body_type == "van"
            housing = rbox((xm - 0.02, sy * (wside + (0.14 if big else 0.1)), zm), (0.12, 0.17 if not big else 0.12, 0.13 if not big else 0.3), 0.035, 2)
            asm.add(housing, "paint", 0xFFFFFF)
            face = rbox((xm - 0.085, sy * (wside + (0.14 if big else 0.1)), zm), (0.012, 0.14 if not big else 0.1, 0.095 if not big else 0.24), 0.004)
            asm.add(face, "glass", 0x23272D)
            asm.add(rbox((xm + 0.03, sy * (wside + 0.03), zm - 0.05), (0.07, 0.1, 0.05), 0.012), "plastic", 0x151618)
        # Türgriffe und Türspalte
        hz = belt - 0.075
        handles = [xb + 0.28]
        if body_type != "van":
            handles.append(xb - 0.62)
        for hx in handles:
            for sy in (1, -1):
                res = surf.hit((hx, sy * (W + 1), hz), (0, -sy, 0))
                if res:
                    asm.add(rbox((hx, res[0].y + sy * 0.01, hz), (0.17, 0.028, 0.032), 0.01, 1), "paint", 0xFFFFFF)
        x_f0 = w0 - 0.3
        x_r0 = max(xb - 0.95, -axle + r + 0.1)
        seams = [x_f0, xb] + ([x_r0] if body_type != "van" else [])
        if body_type == "van":
            seams = [x_f0, xb, -0.9]
        for sx_ in seams:
            for sy in (1, -1):
                b = ribbon(surf, [(sx_, clear + 0.17 + 0.04 * k) for k in range(0)] + [(sx_, z) for z in (clear + 0.17, (clear + belt) / 2, belt - 0.0)], 0.007,
                           lambda u, v, sy=sy: (u, sy * (W + 1), v), (0, -sy, 0), 0.0015)
                if b:
                    asm.add(b, "plastic", 0x0A0A0B)
        # Haube
        for sy in (1, -1):
            b = ribbon(surf, [(x, 0.0) for x in (w0 + 0.04, L - 0.5)], 0.007, lambda u, v, sy=sy: (u, sy * 0.66 * W, 3.0), (0, 0, -1), 0.0015)
            if b:
                asm.add(b, "plastic", 0x0A0A0B)
        b = ribbon(surf, [(y, 0.0) for y in [-0.66 * W + 0.0 + k * (1.32 * W) / 5 for k in range(6)]], 0.007, lambda u, v: (w0 + 0.04, u, 3.0), (0, 0, -1), 0.0015)
        if b:
            asm.add(b, "plastic", 0x0A0A0B)
        # Heckklappe
        if body_type in ("klein", "hatch", "wagon", "suv", "van"):
            zlo = bot(-L) + 0.2
            b = ribbon(surf, [(y, zlo) for y in [-0.7 * W + k * 1.4 * W / 6 for k in range(7)]], 0.007, lambda u, v: (-L - 1, u, v), (1, 0, 0), 0.0015)
            if b:
                asm.add(b, "plastic", 0x0A0A0B)
            for sy in (1, -1):
                b = ribbon(surf, [(sy * 0.7 * W, z) for z in (zlo, (zlo + top(-L)) / 2, top(-L) - 0.02)], 0.007, lambda u, v: (-L - 1, u, v), (1, 0, 0), 0.0015)
                if b:
                    asm.add(b, "plastic", 0x0A0A0B)
        if body_type == "van":
            b = ribbon(surf, [(0.0, z) for z in (0.55, 1.2, 1.9, 2.25)], 0.01, lambda u, v: (-L - 1, u, v), (1, 0, 0), 0.0015)
            if b:
                asm.add(b, "plastic", 0x0A0A0B)
        # Scheibenwischer
        for sy in (1, -1):
            a = surf.project((w0 - 0.07, sy * 0.1 * W, 3.0), (0, 0, -1), 0.005)
            e = surf.project((w0 - 0.2, sy * 0.58 * W, 3.0), (0, 0, -1), 0.005)
            if a and e:
                asm.add(tube(a, e, 0.006, 0.006, 4), "plastic", 0x08080A)
        # Auspuff
        asm.add(tube((-L + 0.12, 0.32 * W, 0.26), (-L - 0.03, 0.32 * W, 0.26), 0.034, 0.034, 12), "chrome", 0xB8BCC2)
        # Dachreling (Kombi, SUV) und Antenne
        if body_type in ("wagon", "suv"):
            for sy in (1, -1):
                ya = sy * 0.36 * W
                a = surf.project((r0 + 0.3, ya, 4.0), (0, 0, -1), 0.045)
                e = surf.project((w1 - 0.15, ya, 4.0), (0, 0, -1), 0.045)
                if a and e:
                    asm.add(tube(a, e, 0.015, 0.015, 8), "metal", 0xA0A4AA)
                    for x in (a.x + 0.1, e.x - 0.1):
                        q = surf.project((x, ya, 4.0), (0, 0, -1), 0.0)
                        if q:
                            asm.add(tube(q, (q.x, q.y, q.z + 0.045), 0.012, 0.012, 6), "metal", 0xA0A4AA)
        if body_type in ("sedan", "taxi", "klein", "hatch", "suv"):
            q = surf.project((r0 + 0.15, 0.0, 4.0), (0, 0, -1), 0.0)
            if q:
                asm.add(rbox((q.x, 0, q.z + 0.025), (0.13, 0.05, 0.05), 0.015, 1), "plastic", 0x151618)
        # Taxi: Dachschild mit Aufschrift
        if body_type == "taxi":
            xs_ = (w1 + r0) / 2 + 0.1
            q = surf.project((xs_, 0.0, 4.0), (0, 0, -1), 0.0)
            if q:
                zc = q.z + 0.1
                asm.add(rbox((xs_, 0, q.z + 0.03), (0.2, 0.46, 0.03), 0.008), "plastic", 0x151618)
                asm.add(rbox((xs_, 0, zc + 0.02), (0.17, 0.52, 0.1), 0.03, 2), "sign", 0xFFE9A8)
                for sgn in (1, -1):
                    txt = text_mesh("TAXI", 0.07, 0.004)
                    rot = Matrix(((0, 0, sgn), (sgn, 0, 0), (0, 1, 0))) if sgn == 1 else Matrix(((0, 0, -1), (-1, 0, 0), (0, 1, 0)))
                    xf_verts(txt, Matrix.Translation((xs_ + sgn * 0.0855, 0, zc + 0.02)) @ rot.to_4x4())
                    asm.add(txt, "plastic", 0x151618)
        # Lieferwagen: Trittbrett, Schiebetür-Schiene, Seitenschutz
        if body_type == "van":
            asm.add(rbox((-L - 0.04, 0, 0.5), (0.1, W * 1.5, 0.1), 0.02, 1), "plastic", 0x151618)
            for sy in (1, -1):
                res = surf.hit((-1.2, sy * (W + 1), 1.4), (0, -sy, 0))
                if res:
                    for z in (1.0, 1.15):
                        pass
                    b = ribbon(surf, [(x, 0.62) for x in (-2.2, -1.5, -0.9, -0.3)], 0.016, lambda u, v, sy=sy: (u, sy * (W + 1), v), (0, -sy, 0), 0.002)
                    if b:
                        asm.add(b, "plastic", 0x151618)
                    b = ribbon(surf, [(x, 1.55) for x in (-2.2, -1.5, -0.9, -0.3)], 0.014, lambda u, v, sy=sy: (u, sy * (W + 1), v), (0, -sy, 0), 0.002)
                    if b:
                        asm.add(b, "plastic", 0x151618)
    body.free()
    return asm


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


def spoked_wheel(asm, center, r_out, tube_r, spokes, near, rim_color=0xB9BCC2, tyre_color=0x1A1A1C):
    """Speichenrad um die Y-Achse an center (Blender-Koordinaten)."""
    cx, cy, cz = center
    segs = 26 if near else 12
    tyre = ring_torus(r_out - tube_r, tube_r, segs, 6 if near else 4)
    xf_verts(tyre, Matrix.Translation(center))
    asm.add(tyre, "rubber", tyre_color)
    rim = ring_torus(r_out - tube_r * 2 - 0.004, 0.0075, segs, 4)
    xf_verts(rim, Matrix.Translation(center))
    asm.add(rim, "metal", rim_color)
    hub = tube((cx, cy - 0.045, cz), (cx, cy + 0.045, cz), 0.022, 0.022, 10 if near else 5)
    asm.add(hub, "metal", 0xA0A4AA)
    if near:
        sp = new_bm()
        r_rim = r_out - tube_r * 2 - 0.004
        for i in range(spokes):
            a = i / spokes * math.tau
            off = 0.03 if i % 2 == 0 else -0.03
            p0 = Vector((cx + math.cos(a) * 0.02, cy + off, cz + math.sin(a) * 0.02))
            p1 = Vector((cx + math.cos(a + 0.18) * r_rim, cy, cz + math.sin(a + 0.18) * r_rim))
            merge_into(sp, tube(p0, p1, 0.0028, 0.0028, 3, caps=False))
        asm.add(sp, "metal", 0xC8CBD0)


def make_bike(detail):
    near = detail == "near"
    asm = Asm(f"bike-{detail}")
    r = 0.34
    rear, front = Vector((-0.53, 0, r)), Vector((0.53, 0, r))
    bb = Vector((-0.06, 0, 0.30))
    seat = Vector((-0.2, 0, 0.8))
    head_top = Vector((0.4, 0, 0.86))
    head_low = Vector((0.45, 0, 0.64))
    fr = 0.0235 if near else 0.03
    sides = 8 if near else 4
    fr_parts = [
        (bb, seat), (seat, head_top), (bb, head_low), (head_low, head_top),
    ]
    for a_, b_ in fr_parts:
        asm.add(tube(a_, b_, fr, fr, sides), "paint", 0xFFFFFF)
    for sy in (1, -1):
        asm.add(tube(bb + Vector((0, sy * 0.05, 0)), rear + Vector((0, sy * 0.055, 0)), fr * 0.7, fr * 0.7, sides), "paint", 0xFFFFFF)
        asm.add(tube(seat + Vector((0, sy * 0.02, 0)), rear + Vector((0, sy * 0.055, 0)), fr * 0.6, fr * 0.6, sides), "paint", 0xFFFFFF)
        asm.add(tube(head_low + Vector((0, sy * 0.03, 0)), front + Vector((0, sy * 0.05, 0)), fr * 0.65, fr * 0.55, sides), "metal", 0xA6AAB0)
    asm.add(tube((0.4, -0.03, 0.74), (0.4, 0.03, 0.74), 0.02, 0.02, 8), "metal", 0xA6AAB0)
    spoked_wheel(asm, rear, r, 0.028, 16, near)
    spoked_wheel(asm, front, r, 0.028, 16, near)
    # Sattel, Sattelstütze
    asm.add(tube(seat, (-0.2, 0, 0.88), 0.014, 0.014, 6), "metal", 0xB0B4BA)
    asm.add(rbox((-0.22, 0, 0.905), (0.27, 0.13, 0.045), 0.02, 2 if near else 1), "plastic", 0x2A2420)
    # Lenker mit Griffen, Vorbau
    asm.add(tube((0.4, 0, 0.86), (0.36, 0, 0.98), 0.014, 0.014, 6), "metal", 0xB0B4BA)
    bar = polyline_tube([(0.31, -0.29, 0.965), (0.345, -0.22, 0.99), (0.36, 0, 0.995), (0.345, 0.22, 0.99), (0.31, 0.29, 0.965)], 0.0105, 6 if near else 4)
    asm.add(bar, "metal", 0xB0B4BA)
    for sy in (1, -1):
        asm.add(tube((0.31, sy * 0.2, 0.975), (0.285, sy * 0.3, 0.963), 0.0165, 0.0165, 8 if near else 4), "rubber", 0x1C1C1E)
        if near:
            asm.add(tube((0.335, sy * 0.19, 0.99), (0.27, sy * 0.19, 0.96), 0.006, 0.004, 4), "plastic", 0x151618)
    # Kurbel, Pedale, Kettenblatt, Kette
    cr = new_bm()
    merge_into(cr, tube((bb.x, -0.08, bb.z + 0.0), (bb.x, 0.08, bb.z), 0.015, 0.015, 8))
    asm.add(cr, "metal", 0x8A8E94)
    if near:
        for sy, dz in ((1, 0.17), (-1, -0.17)):
            asm.add(tube((bb.x, sy * 0.085, bb.z), (bb.x, sy * 0.085, bb.z + dz), 0.011, 0.011, 6), "metal", 0x8A8E94)
            asm.add(rbox((bb.x, sy * 0.13, bb.z + dz), (0.1, 0.07, 0.02), 0.005), "plastic", 0x151618)
        ring_ = lathe([(0.075, 0.07), (0.075, 0.075), (0.02, 0.075)], 14)
        xf_verts(ring_, Matrix.Translation((bb.x, 0, bb.z)))
        asm.add(ring_, "metal", 0x9A9EA4)
        chain = polyline_tube([(bb.x, 0.072, bb.z + 0.075), (rear.x, 0.072, rear.z + 0.032), (rear.x, 0.072, rear.z - 0.032), (bb.x, 0.072, bb.z - 0.075)] + [(bb.x, 0.072, bb.z + 0.075)], 0.006, 4)
        asm.add(chain, "plastic", 0x25272B)
        # Schutzblech vorn und hinten (Bögen)
        for ctr, sgn in ((rear, 1), (front, 1)):
            pts = []
            for k in range(11):
                a = math.radians(30 + k * 12) if ctr is rear else math.radians(60 + k * 12)
                a = math.radians(20 + k * 15) if ctr is rear else math.radians(25 + k * 15)
                pts.append((ctr.x + math.cos(a) * (r + 0.015), 0, ctr.z + math.sin(a) * (r + 0.015)))
            asm.add(polyline_tube(pts, 0.032, 4, caps=False), "paint", 0xFFFFFF)
        # Gepäckträger hinten
        asm.add(rbox((-0.62, 0, 0.62), (0.3, 0.12, 0.012), 0.004), "metal", 0x8A8E94)
        for sy in (1, -1):
            asm.add(tube((-0.55, sy * 0.05, 0.62), rear + Vector((0, sy * 0.05, 0)), 0.006, 0.006, 4), "metal", 0x8A8E94)
    # Lichter
    asm.add(sphere((0.43, 0, 0.84), 0.04, 10 if near else 5, 6 if near else 3, (1.3, 1, 1)), "light_front", 0xFFF1CF)
    asm.add(rbox((-0.62, 0, 0.5), (0.05, 0.05, 0.03), 0.008), "light_rear", 0xE01810)
    return asm


def make_scooter(detail):
    near = detail == "near"
    asm = Asm(f"escooter-{detail}")
    r = 0.11
    asm.add(rbox((-0.02, 0, 0.13), (0.78, 0.17, 0.05), 0.02, 2 if near else 1), "paint", 0xFFFFFF)
    asm.add(rbox((-0.02, 0, 0.158), (0.6, 0.14, 0.012), 0.004), "plastic", 0x1C1D20)
    # Räder: Reifen (Gummi), Felge, Motornabe hinten
    for x, big in ((-0.45, True), (0.46, False)):
        tyre = ring_torus(r - 0.03, 0.032, 16 if near else 8, 6 if near else 4)
        xf_verts(tyre, Matrix.Translation((x, 0, r)))
        asm.add(tyre, "rubber", 0x18181A)
        hub = tube((x, -0.05, r), (x, 0.05, r), 0.052, 0.052, 12 if near else 6)
        asm.add(hub, "metal", 0xA6AAB0)
        for sy in (1, -1):
            asm.add(tube((x, sy * 0.04, r), (x, sy * 0.065, r), 0.015, 0.015, 8 if near else 4), "plastic", 0x151618)
    # Lenkstange
    asm.add(tube((0.4, 0, 0.14), (0.36, 0, 1.04), 0.0205, 0.0205, 10 if near else 5), "paint", 0xFFFFFF)
    asm.add(tube((0.385, 0, 0.55), (0.382, 0, 0.59), 0.03, 0.03, 8 if near else 4), "metal", 0xA6AAB0)
    asm.add(tube((0.36, -0.25, 1.05), (0.36, 0.25, 1.05), 0.0165, 0.0165, 8 if near else 4), "metal", 0xB0B4BA)
    for sy in (1, -1):
        asm.add(tube((0.36, sy * 0.19, 1.05), (0.36, sy * 0.27, 1.05), 0.021, 0.021, 8 if near else 4), "rubber", 0x1C1C1E)
    asm.add(rbox((0.37, 0, 1.075), (0.07, 0.12, 0.03), 0.01), "plastic", 0x151618)
    asm.add(rbox((0.395, 0, 0.19), (0.06, 0.08, 0.06), 0.015), "paint", 0xFFFFFF)
    if near:
        # Schutzblech hinten, Bremsscheibe, Ständer, Lichter
        pts = [(-0.45 + math.cos(math.radians(a)) * (r + 0.02), 0, r + math.sin(math.radians(a)) * (r + 0.02)) for a in range(15, 166, 15)]
        asm.add(polyline_tube(pts, 0.05, 4, caps=False), "paint", 0xFFFFFF)
        asm.add(tube((-0.2, 0.0, 0.09), (-0.28, 0.0, 0.02), 0.01, 0.01, 6), "metal", 0x8A8E94)
        asm.add(rbox((0.405, 0, 0.9), (0.03, 0.07, 0.03), 0.008), "plastic", 0x151618)
    asm.add(sphere((0.42, 0, 0.96), 0.03, 8 if near else 5, 5 if near else 3, (0.7, 1.3, 1.3)), "light_front", 0xFFF1CF)
    asm.add(rbox((-0.5, 0, 0.19), (0.03, 0.07, 0.025), 0.008), "light_rear", 0xE01810)
    return asm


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

TRAM_HALF = 7.2
TRAM_W = 1.2
TRAM_RED = 0xC8202A
TRAM_WHITE = 0xEEEEEA
TRAM_ROWS = [  # (z, halbe Breite) von unten nach oben
    (0.38, 1.11),
    (0.56, 1.185),
    (1.02, 1.2),
    (1.32, 1.2),
    (2.45, 1.2),
    (2.62, 1.2),
    (2.78, 1.185),
    (3.12, 1.05),
    (3.25, 0.82),
    (3.285, 0.0),
]


def make_tram(tail: bool, detail: str):
    near = detail == "near"
    name = "tram_tail" if tail else "tram_head"
    asm = Asm(f"{name}-{detail}")
    half = TRAM_HALF
    top = pchip([(-half, 3.285), (half - 1.2, 3.285), (half - 0.5, 3.12), (half - 0.05, 2.5), (half + 0.1, 2.0)])
    bot = pchip([(-half, 0.38), (half - 0.9, 0.38), (half - 0.25, 0.46), (half + 0.1, 0.8)])
    nose = pchip([(-half, 1.0), (half - 1.6, 1.0), (half - 0.7, 0.93), (half, 0.8), (half + 0.1, 0.74)])
    zs = [r[0] for r in TRAM_ROWS]
    xs = sorted(set([-half, -half + 0.3, -half + 1.0, half - 3.8, half - 2.8, half - 2.0, half - 1.2, half - 0.7, half - 0.35, half - 0.1, half + 0.1]
                    + [-half + 0.7 * k * 2 for k in range(1, 9)]))
    if not near:
        xs = [-half, -half + 1.0, half - 3.0, half - 1.2, half - 0.5, half + 0.1]
    S = {
        "red": asm.slot("body", TRAM_RED), "white": asm.slot("body", TRAM_WHITE), "roof": asm.slot("body", 0x8D9196),
        "dark": asm.slot("interior", 0x1A1C1F),
    }
    rows = TRAM_ROWS if near else [TRAM_ROWS[i] for i in (0, 2, 4, 6, 7, 9)]
    bm = new_bm()
    grid = []
    for x in xs:
        zt, zb, wf = top(x), bot(x), nose(x)
        # Zeilenhöhen: untere Zeilen ab Boden, obere bis Dach mit der Dachkurve gestaucht
        col = []
        z_lo, z_hi = TRAM_ROWS[0][0], TRAM_ROWS[-1][0]
        for (z, w) in rows:
            t = (z - z_lo) / (z_hi - z_lo)
            zz = zb + (zt - zb) * t if x > half - 1.3 else z
            col.append((w * wf, zz))
        grid.append(col)
    vv = []
    for x, col in zip(xs, grid):
        right = [bm.verts.new((x, -w, z)) for (w, z) in col[:-1]]
        center = bm.verts.new((x, 0, col[-1][1]))
        left = [bm.verts.new((x, w, z)) for (w, z) in reversed(col[:-1])]
        bot_c = bm.verts.new((x, 0, col[0][1]))
        vv.append((bot_c, right, center, left))
    # Ring: unten-Mitte, rechts hoch, Mitte oben, links runter
    rings = [[v[0]] + v[1] + [v[2]] + v[3] for v in vv]
    n = len(rings[0])
    row_mat = []
    for k in range(len(rows) - 1):
        z = rows[k][0]
        row_mat.append(S["red"] if z < 1.0 or (2.6 < z < 2.78) else S["white"])
    for i in range(len(rings) - 1):
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            # Zeile bestimmen: rechts j = 0 (Boden) .. ; Index 0 = unten Mitte
            seg_ = j - 1 if j <= len(rows) - 1 else (n - 1 - j)
            if j == 0 or j == n - 1:
                f.material_index = S["dark"]
            elif j >= len(rows) - 1 and j <= len(rows):
                f.material_index = S["roof"]
            else:
                kk = j - 1 if j < len(rows) else (n - 1 - j) - 0
                kk = min(max(kk, 0), len(row_mat) - 1)
                f.material_index = row_mat[kk] if kk < len(rows) - 2 else S["roof"]
    for ring_, flip in ((rings[0], False), (rings[-1], True)):
        f = bm.faces.new(ring_[::-1] if not flip else ring_)
        f.material_index = S["white"]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if near:
        body = subsurf(bm, 1)
    else:
        body = bm
    if near:
        bm.free()
    surf = Surface(body)
    mesh = bpy.data.meshes.new("b")
    body.to_mesh(mesh)
    asm.bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    W = TRAM_W
    flat = (4, 2) if near else (1, 1)
    # Seitenfenster und Türen (auf die Wand projiziert)
    door_x = [-half + 2.6, half - 4.6]
    windows = []
    x = -half + 0.9
    while x < half - 1.4:
        windows.append(x)
        x += 2.0
    segments = []
    spans = [(-half + 0.45, door_x[0] - 0.85), (door_x[0] + 0.85, door_x[1] - 0.85), (door_x[1] + 0.85, half - 1.3)]
    for a0, a1 in spans:
        n_w = max(1, round((a1 - a0) / 2.0))
        wd = (a1 - a0) / n_w
        for k in range(n_w):
            segments.append((a0 + k * wd + 0.09, a0 + (k + 1) * wd - 0.09))
    glass_kind = "window_lit"
    for sy in (1, -1):
        for x0, x1 in segments:
            for grow, kind, colr, lift in ((0.02, "plastic", 0x0C0D0F, 0.004), (0.0, glass_kind, 0x161D24, 0.009)):
                corners = [(x0 - grow, 1.4 - grow), (x1 + grow, 1.4 - grow), (x1 + grow, 2.4 + grow), (x0 - grow, 2.4 + grow)]
                b = quad_patch(surf, corners, flat[0], flat[1], lambda u, v, sy=sy: (u, sy * (W + 2), v), (0, -sy, 0), lift)
                if b:
                    asm.add(b, kind, colr)
        for dx in door_x:
            for off in (-0.45, 0.45):
                x0, x1 = dx + off - 0.38, dx + off + 0.38
                corners = [(x0, 0.5), (x1, 0.5), (x1, 2.42), (x0, 2.42)]
                b = quad_patch(surf, corners, flat[0], flat[1], lambda u, v, sy=sy: (u, sy * (W + 2), v), (0, -sy, 0), 0.01)
                if b:
                    asm.add(b, "plastic", 0x30353B)
                if near:
                    corners = [(x0 + 0.06, 1.3), (x1 - 0.06, 1.3), (x1 - 0.06, 2.3), (x0 + 0.06, 2.3)]
                    b = quad_patch(surf, corners, flat[0], flat[1], lambda u, v, sy=sy: (u, sy * (W + 2), v), (0, -sy, 0), 0.013)
                    if b:
                        asm.add(b, glass_kind, 0x161D24)
            # Mittelfuge
            b = ribbon(surf, [(dx, z) for z in (0.5, 1.4, 2.42)], 0.02, lambda u, v, sy=sy: (u, sy * (W + 2), v), (0, -sy, 0), 0.012)
            if b:
                asm.add(b, "plastic", 0x8D9196)
    # Frontscheibe, Lampen, Zielanzeige, Stoßfänger
    fx = half + 2.0
    wf = lambda u, v: (fx, u, v)
    for corners, kind, colr, lift in (
        ([(-0.85, 1.32), (0.85, 1.32), (0.85, 2.55), (-0.85, 2.55)], "glass", 0x161D24, 0.012),
        ([(-0.9, 1.26), (0.9, 1.26), (0.9, 2.62), (-0.9, 2.62)], "plastic", 0x0C0D0F, 0.007),
    ):
        b = quad_patch(surf, corners, 8 if near else 2, 5 if near else 1, wf, (-1, 0, 0), lift)
        if b:
            asm.add(b, kind, colr)
    for sy in (1, -1):
        lamp_kind = "light_rear" if tail else "light_front"
        colr = 0xE01810 if tail else 0xFFF3D6
        b = quad_patch(surf, [(sy * 0.72, 0.72), (sy * 0.95, 0.72), (sy * 0.95, 0.9), (sy * 0.72, 0.9)] if sy > 0 else [(-0.95, 0.72), (-0.72, 0.72), (-0.72, 0.9), (-0.95, 0.9)], 4, 2, wf, (-1, 0, 0), 0.01)
        if b:
            asm.add(b, lamp_kind, colr)
    b = quad_patch(surf, [(-0.7, 2.66), (0.7, 2.66), (0.7, 2.82), (-0.7, 2.82)], 6 if near else 2, 2 if near else 1, wf, (-1, 0, 0), 0.01)
    if b:
        asm.add(b, "sign", 0xFFA53A)
    if near:
        asm.add(rbox((half + 0.06, 0, 0.47), (0.2, 2.0, 0.22), 0.05, 2), "plastic", 0x25282C)
        # Scheibenwischer
        b = ribbon(surf, [(-0.5, 1.55), (0.0, 1.6), (0.55, 1.55)], 0.02, wf, (-1, 0, 0), 0.016)
        if b:
            asm.add(b, "plastic", 0x08090A)
    # Dach: Aufbauten und Stromabnehmer
    asm.add(rbox((-1.0, 0, 3.4), (5.0, 1.0, 0.22), 0.06, 2 if near else 1), "body", 0x9DA1A6)
    asm.add(rbox((2.4, 0, 3.37), (2.2, 1.3, 0.14), 0.05, 1), "body", 0x8D9196)
    base = Vector((0.3, 0, 3.52))
    knee = Vector((-0.55, 0, 4.7))
    tip = Vector((0.2, 0, 5.62))
    for sy in (1, -1):
        sd = 8 if near else 4
        asm.add(tube(base + Vector((0, sy * 0.3, 0)), knee + Vector((0, sy * 0.3, 0)), 0.026, 0.02, sd), "metal", 0x3A3D42)
        asm.add(tube(knee + Vector((0, sy * 0.3, 0)), tip + Vector((0, sy * 0.3, 0)), 0.02, 0.016, sd), "metal", 0x3A3D42)
    asm.add(tube(tip + Vector((0, -0.65, 0)), tip + Vector((0, 0.65, 0)), 0.03, 0.03, 8 if near else 4), "metal", 0x2A2C30)
    if near:
        asm.add(tube(tip + Vector((0, -0.55, 0.0)), tip + Vector((0, 0.55, 0.0)), 0.014, 0.014, 6), "chrome", 0x55585C)
        for sy in (1, -1):
            asm.add(rbox((base.x, sy * 0.3, base.z - 0.04), (0.5, 0.14, 0.1), 0.02), "interior", 0x2A2C30)
    # Drehgestelle mit Rädern unter dem Boden
    for bx in (half - 3.0, -half + 3.0):
        for sy in (1, -1):
            for dx in (-0.9, 0.9):
                w_ = lathe([(0.0, 0.05), (0.31, 0.05), (0.34, 0.03), (0.34, -0.03), (0.0, -0.03)], 16 if near else 8)
                xf_verts(w_, Matrix.Translation((bx + dx, sy * 0.73, 0.34)))
                asm.add(w_, "metal", 0x4A4D52)
        asm.add(rbox((bx, 0, 0.3), (2.4, 1.2, 0.16), 0.03), "interior", 0x25272B)
    # Übergang (Balg) am hinteren Ende, damit zwei Teile als ein Zug wirken
    asm.add(rbox((-half - 0.3, 0, 1.8), (0.6, 2.0, 2.5), 0.06, 1), "interior", 0x2B2D31)
    body.free()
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


def car_model(name):
    def build(detail):
        p = CARS[name]
        return make_car(name, p, detail)

    return build


for _name in CARS:
    MODELS[_name] = car_model(_name)
MODELS["bike"] = make_bike
MODELS["escooter"] = make_scooter
MODELS["stroller"] = make_stroller
MODELS["tram_head"] = lambda detail: make_tram(False, detail)
MODELS["tram_tail"] = lambda detail: make_tram(True, detail)

EXTRA = {
    "klein": dict(length=3.9, width=1.74),
}


def main(argv) -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    only = [a for a in argv if not a.startswith("-")]
    names = only or list(MODELS)
    data = {"version": 1, "units": "mm", "kinds": KINDS, "models": {}}
    total = 0
    for i, name in enumerate(names):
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
        if name in CARS:
            p = CARS[name]
            entry.update(length=p["length"], width=p["width"], height=p["roof"], wheels=[[p["axle"], p["r"]], [-p["axle"], p["r"]]])
        data["models"][name] = entry
    if only:
        out = Path("/tmp/vehicles-partial.json")
    else:
        out = OUT_JSON
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, separators=(",", ":")))
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"geschrieben: {out} ({out.stat().st_size // 1024} KB), Dreiecke gesamt {total}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
