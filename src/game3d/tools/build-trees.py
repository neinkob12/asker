#!/usr/bin/env python3
"""Straßenbäume für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben.

Fünf Baumarten (Linde, Pappel, Platane, Ahorn, Birke) als echte Low-Poly-Modelle: verzweigter Stamm mit Wurzelanlauf
und Ästen, Krone aus mehreren verbeulten Ikosphären, die nach innen ausgehöhlt sind (verdeckte Flächen fallen weg),
jede Fläche mit eigener Farbe (heller oben und außen, dunkler unten und innen), flach schattiert.

Ausgabe:
  src/game3d/world/data/trees.json   Dreiecke je Art (Stamm und Laub getrennt), Positionen in Tausendstel
                                     (Y nach oben, Baumhöhe etwa 2,6; der Browser skaliert), eine Farbe je Dreieck
  src/game3d/tools/trees.blend       die Modelle zum Nachbearbeiten in Blender (Gruppen "linde" ... "birke")

Aufruf (Blender als Python-Paket, `pip install bpy`, braucht Python 3.13):
  python3 src/game3d/tools/build-trees.py

Alles ist fest gewürfelt (Zufallszahlen aus festem Startwert), neu erzeugen ergibt dieselben Bäume.
"""

import json
import math
import random
import sys
from pathlib import Path

import bpy  # zuerst: bringt bmesh und mathutils mit
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT_JSON = ROOT / "world" / "data" / "trees.json"
OUT_BLEND = Path(__file__).resolve().parent / "trees.blend"


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h: int) -> tuple[float, float, float]:
    return ((h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255)


# --------------------------------------------------------------------------------------------------- Stamm und Äste


def tube(bm, points, radii, sides=7, cap=True):
    """Röhre durch Punkte (Blender: Z oben) mit je einem Radius pro Punkt. Gibt die neuen Flächen zurück."""
    rings = []
    prev_u = None
    for i, (p, r) in enumerate(zip(points, radii)):
        if i < len(points) - 1:
            d = (points[i + 1] - p).normalized()
        else:
            d = (p - points[i - 1]).normalized()
        helper = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
        u = d.cross(helper).normalized() if prev_u is None else (prev_u - d * prev_u.dot(d)).normalized()
        v = d.cross(u).normalized()
        prev_u = u
        ring = []
        for s in range(sides):
            a = s / sides * math.tau
            ring.append(bm.verts.new(p + (u * math.cos(a) + v * math.sin(a)) * r))
        rings.append(ring)
    faces = []
    for a, b in zip(rings, rings[1:]):
        for s in range(sides):
            t = (s + 1) % sides
            faces.append(bm.faces.new((a[s], a[t], b[t], b[s])))
    if cap and len(rings) > 1:
        faces.append(bm.faces.new(rings[-1]))
    return faces


def trunk(bm, rng, height, base, top, lean, flare=1.7):
    """Stamm mit Wurzelanlauf, leicht gebogen. Gibt die Spitze zurück."""
    n = 6
    pts, rad = [], []
    bend = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized() * lean
    for i in range(n + 1):
        t = i / n
        z = height * t
        w = bend * (t * t)
        pts.append(Vector((w.x, w.y, z)))
        r = (base + (top - base) * t) * 1.35
        if i == 0:
            r *= flare
        elif i == 1:
            r *= 1 + (flare - 1) * 0.35
        rad.append(r)
    tube(bm, pts, rad, sides=8)
    return pts[-1]


def limb(bm, rng, start, direction, length, r0, r1, bend=0.25, segs=3, sides=5):
    """Ast: gebogene Röhre, die sich gegen Ende verjüngt. Gibt die Spitze zurück."""
    d = direction.normalized()
    pts, rad = [start.copy()], [r0]
    p = start.copy()
    for i in range(segs):
        d = (d + Vector((rng.uniform(-bend, bend), rng.uniform(-bend, bend), rng.uniform(-bend * 0.3, bend))) ).normalized()
        p = p + d * (length / segs)
        pts.append(p.copy())
        rad.append(r0 + (r1 - r0) * (i + 1) / segs)
    tube(bm, pts, [x * 1.3 for x in rad], sides=sides)
    return pts[-1]


# ------------------------------------------------------------------------------------------------------------ Krone


def blob(bm, rng, c, r, subdiv=2, bumps=0.13):
    """Verbeulte Ikosphäre (Radien r = (rx, ry, rz)), Unterseite etwas abgeflacht. Gibt die Flächen zurück."""
    geo = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    verts = geo["verts"]
    for v in verts:
        n = v.co.normalized()
        k = 1 + rng.uniform(-bumps, bumps)
        co = Vector((n.x * r[0], n.y * r[1], n.z * r[2])) * k
        if co.z < -r[2] * 0.35:
            co.z = -r[2] * 0.35 - (-co.z - r[2] * 0.35) * 0.45
        v.co = co + c
    return list({f for v in verts for f in v.link_faces})


def inside(p, blobs, skip, shrink=0.9):
    for i, (c, r) in enumerate(blobs):
        if i == skip:
            continue
        q = p - c
        if (q.x / r[0]) ** 2 + (q.y / r[1]) ** 2 + (q.z / r[2]) ** 2 < shrink**2:
            return True
    return False


def crown(bm, rng, clusters, subdiv=2, bumps=0.13):
    """Mehrere Ikosphären; Flächen im Inneren einer anderen Kugel fallen weg. Gibt (Flächen, Mitte, Radius) zurück."""
    # Etwas größer, damit die Kugeln ineinander übergehen und die Krone als eine Masse liest.
    blobs = [(Vector(c), tuple(x * 1.22 for x in r)) for c, r in clusters]
    faces_by = []
    for c, r in blobs:
        faces_by.append(blob(bm, rng, c, r, subdiv, bumps))
    dead = []
    for i, faces in enumerate(faces_by):
        for f in faces:
            if inside(f.calc_center_median(), blobs, i):
                dead.append(f)
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    return [f for f in bm.faces if f.is_valid]


# --------------------------------------------------------------------------------------------------------- Baumarten


def leaf_colors(faces, rng, centre, top_z, bottom_z, warm=0.0, edge=0.0):
    """Eine Farbe je Fläche (als Faktor 0..1 mit leichtem Farbstich): oben und außen hell, unten und innen dunkel."""
    out = {}
    span = max(top_z - bottom_z, 0.001)
    for f in faces:
        p = f.calc_center_median()
        h = (p.z - bottom_z) / span
        out_k = (p - centre).length
        lum = 0.52 + 0.42 * h + rng.uniform(-0.07, 0.07)
        lum = max(0.3, min(1.0, lum))
        # Stich: oben ins Gelbliche, unten ins Bläuliche, dazu etwas Zufall
        g = 1.0
        r = 0.9 + 0.1 * h + warm + rng.uniform(-0.04, 0.04)
        b = 0.78 + 0.1 * (1 - h) + rng.uniform(-0.04, 0.04)
        out[f] = (min(1, r * lum), min(1, g * lum), min(1, b * lum))
    return out


def bark_colors(faces, rng, base, white=False):
    out = {}
    for f in faces:
        p = f.calc_center_median()
        k = 0.85 + rng.uniform(-0.1, 0.1) - 0.1 * max(0.0, 0.6 - p.z)
        if white and rng.random() < 0.28:
            c = hex_rgb(0x2a2622)  # dunkle Birkenflecken
        else:
            c = hex_rgb(base)
        out[f] = tuple(max(0.0, min(1.0, x * k)) for x in c)
    return out


def species(name, seed):
    rng = random.Random(f"tree:{name}:{seed}")
    wood = bmesh.new()
    leaf = bmesh.new()
    info = {"name": name}

    if name == "linde":
        top = trunk(wood, rng, 1.25, 0.075, 0.05, 0.08)
        tips = []
        for i in range(5):
            a = i / 5 * math.tau + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, rng.uniform(0.6, 1.0)))
            tips.append(limb(wood, rng, top + Vector((0, 0, -rng.uniform(0, 0.25))), d, rng.uniform(0.55, 0.8), 0.036, 0.012))
        clusters = [((0, 0, 1.95), (0.85, 0.85, 0.72))]
        for i in range(7):
            a = i / 7 * math.tau + rng.uniform(-0.2, 0.2)
            clusters.append(((math.cos(a) * 0.7, math.sin(a) * 0.7, 1.7 + rng.uniform(-0.1, 0.25)), (0.58, 0.58, 0.5)))
        for i in range(3):
            a = i / 3 * math.tau + rng.uniform(0, 1)
            clusters.append(((math.cos(a) * 0.3, math.sin(a) * 0.3, 2.45 + rng.uniform(-0.05, 0.1)), (0.5, 0.5, 0.4)))
        faces = crown(leaf, rng, clusters)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.95)), 2.85, 1.2)
    elif name == "pappel":
        top = trunk(wood, rng, 0.9, 0.06, 0.045, 0.04)
        for i in range(4):
            a = i / 4 * math.tau + rng.uniform(0, 1)
            limb(wood, rng, top + Vector((0, 0, rng.uniform(0, 0.4))), Vector((math.cos(a) * 0.35, math.sin(a) * 0.35, 1)), 0.55, 0.03, 0.01, 0.15)
        clusters = []
        for i in range(8):
            z = 1.1 + i * 0.27
            t = i / 7
            radius = 0.42 + 0.34 * math.sin(math.pi * min(1, t * 0.95 + 0.12))
            for k in range(2):
                a = rng.uniform(0, math.tau)
                off = rng.uniform(0.05, 0.2)
                clusters.append(((math.cos(a) * off, math.sin(a) * off, z), (radius * 0.9, radius * 0.9, 0.34)))
        clusters.append(((0, 0, 3.25), (0.3, 0.3, 0.3)))
        faces = crown(leaf, rng, clusters, bumps=0.1)
        cols = leaf_colors(faces, rng, Vector((0, 0, 2.1)), 3.5, 1.0, warm=0.0)
    elif name == "platane":
        top = trunk(wood, rng, 1.15, 0.09, 0.06, 0.1, flare=1.9)
        tips = []
        for i in range(6):
            a = i / 6 * math.tau + rng.uniform(-0.25, 0.25)
            d = Vector((math.cos(a) * 1.0, math.sin(a) * 1.0, rng.uniform(0.35, 0.7)))
            tips.append(limb(wood, rng, top + Vector((0, 0, -rng.uniform(0, 0.15))), d, rng.uniform(0.7, 1.0), 0.045, 0.014, 0.3, 4, 6))
        clusters = []
        for t in tips:
            clusters.append(((t.x * 1.05, t.y * 1.05, t.z + 0.1), (0.62, 0.62, 0.42)))
        clusters.append(((0, 0, 1.85), (0.7, 0.7, 0.45)))
        for i in range(3):
            a = i / 3 * math.tau + rng.uniform(0, 1)
            clusters.append(((math.cos(a) * 0.4, math.sin(a) * 0.4, 2.2), (0.5, 0.5, 0.35)))
        faces = crown(leaf, rng, clusters)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.8)), 2.6, 1.15, warm=0.02)
    elif name == "ahorn":
        top = trunk(wood, rng, 1.05, 0.06, 0.04, 0.15)
        for i in range(4):
            a = i / 4 * math.tau + rng.uniform(-0.3, 0.3)
            limb(wood, rng, top + Vector((0, 0, -0.1)), Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.9)), 0.5, 0.03, 0.01)
        clusters = [((0, 0, 1.7), (0.72, 0.7, 0.62))]
        for i in range(5):
            a = i / 5 * math.tau + rng.uniform(-0.3, 0.3)
            clusters.append(((math.cos(a) * 0.58, math.sin(a) * 0.58, 1.55 + rng.uniform(-0.1, 0.3)), (0.5, 0.5, 0.45)))
        clusters.append(((0.1, 0.05, 2.2), (0.45, 0.42, 0.38)))
        faces = crown(leaf, rng, clusters, bumps=0.16)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.7)), 2.55, 1.1, warm=0.04)
    else:  # birke
        top = trunk(wood, rng, 1.5, 0.05, 0.032, 0.18, flare=1.4)
        for i in range(4):
            a = i / 4 * math.tau + rng.uniform(0, 1)
            limb(wood, rng, top + Vector((0, 0, -rng.uniform(0, 0.5))), Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 1)), 0.5, 0.022, 0.008, 0.3)
        clusters = [((0.05, 0, 2.15), (0.5, 0.5, 0.6))]
        for i in range(6):
            a = i / 6 * math.tau + rng.uniform(-0.3, 0.3)
            clusters.append(((math.cos(a) * 0.42, math.sin(a) * 0.42, 1.8 + rng.uniform(0, 0.7)), (0.34, 0.34, 0.34)))
        clusters.append(((0, 0, 2.8), (0.32, 0.32, 0.32)))
        faces = crown(leaf, rng, clusters, bumps=0.15)
        cols = leaf_colors(faces, rng, Vector((0, 0, 2.2)), 3.1, 1.3, warm=0.05)

    wfaces = list(wood.faces)
    base = {"linde": 0x5a4a3c, "pappel": 0x5c5246, "platane": 0x8a8274, "ahorn": 0x4f4338, "birke": 0xd8d4c8}[name]
    wcols = bark_colors(wfaces, rng, base, white=name == "birke")
    return wood, leaf, wcols, cols, info


# ----------------------------------------------------------------------------------------------------------- Ausgabe


def triangles(bm, face_colors):
    """Dreiecke (Y nach oben, Tausendstel) und eine Farbe (sRGB 0..255) je Dreieck; Flächen als Fächer zerlegt."""
    pos, col = [], []
    for f, c in zip(bm.faces, face_colors):
        vs = list(f.verts)
        rgb = [round(max(0, min(1, x)) * 255) for x in c]
        for k in range(1, len(vs) - 1):
            # Blender Z oben → Y oben, Y → -Z (Blickrichtung wie die Szene); Umlaufsinn bleibt erhalten
            for v in (vs[0], vs[k], vs[k + 1]):
                pos.extend([round(v.co.x * 1000), round(v.co.z * 1000), round(-v.co.y * 1000)])
            col.extend(rgb)
    return pos, col


def main() -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    variants = []
    scene = bpy.context.scene
    for i, name in enumerate(["linde", "pappel", "platane", "ahorn", "birke"]):
        wood, leaf, wcols, lcols, _ = species(name, 1)
        data = {}
        for tag, bm, cols in (("wood", wood, wcols), ("leaves", leaf, lcols)):
            bm.faces.index_update()
            bm.faces.ensure_lookup_table()
            fc = [cols.get(f, (0.5, 0.5, 0.5)) for f in bm.faces]
            # Blender-Objekt mit Flächenfarben (zum Ansehen und Weiterarbeiten)
            mesh = bpy.data.meshes.new(f"{name}-{tag}")
            bm.to_mesh(mesh)
            attr = mesh.color_attributes.new("farbe", "FLOAT_COLOR", "FACE")
            for j, c in enumerate(fc):
                attr.data[j].color = (srgb_to_linear(c[0]), srgb_to_linear(c[1]), srgb_to_linear(c[2]), 1.0)
            for poly in mesh.polygons:
                poly.use_smooth = False
            obj = bpy.data.objects.new(f"{name}-{'stamm' if tag == 'wood' else 'laub'}", mesh)
            obj.location = (i * 3.5, 0, 0)
            scene.collection.objects.link(obj)
            pos, col = triangles(bm, fc)
            data[tag] = {"position": pos, "color": col}
            bm.free()
        variants.append({"name": name, **data})
        print(f"{name}: Stamm {len(data['wood']['position']) // 9} Dreiecke, Laub {len(data['leaves']['position']) // 9} Dreiecke")
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps({"variants": variants}, separators=(",", ":")))
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"geschrieben: {OUT_JSON} ({OUT_JSON.stat().st_size // 1024} KB), {OUT_BLEND}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
