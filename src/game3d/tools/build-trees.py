#!/usr/bin/env python3
"""Straßenbäume für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben.

Fünf Baumarten (Linde, Pappel, Platane, Ahorn, Birke) als echte Low-Poly-Modelle: verzweigter Stamm mit Wurzelanlauf
und Ästen, Hauptästen, die in die Krone führen, und einer Krone aus mehreren verbeulten Laubballen, die per exakter
Boolean-Vereinigung zu EINEM geschlossenen Körper verschmolzen und eingedampft werden (wasserdicht, Normalen nach
außen: man sieht nirgends durch). Jede Fläche hat eine eigene Farbe (oben und außen hell, unten dunkler), flach schattiert.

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
        faces.append(bm.faces.new(rings[-1]))  # Spitze: Umlaufsinn zeigt entlang der Röhre nach außen
        faces.append(bm.faces.new(rings[0][::-1]))  # Fuß: umgekehrt, damit auch er nach außen zeigt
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


def branch_to(bm, rng, start, target, r0, r1, bend=0.12, segs=3, sides=5):
    """Ast von `start` bis (fast) `target`: so führen die Hauptäste in die Krone hinein. Gibt die Spitze zurück."""
    d = target - start
    return limb(bm, rng, start, d, d.length, r0, r1, bend, segs, sides)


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


def blob_object(name, rng, c, r, subdiv, bumps):
    """Verbeulte Ikosphäre (Radien r = (rx, ry, rz)) als Blender-Objekt; die Unterseite ist etwas abgeflacht."""
    bm = bmesh.new()
    geo = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in geo["verts"]:
        n = v.co.normalized()
        k = 1 + rng.uniform(-bumps, bumps)
        co = Vector((n.x * r[0], n.y * r[1], n.z * r[2])) * k
        if co.z < -r[2] * 0.35:
            co.z = -r[2] * 0.35 - (-co.z - r[2] * 0.35) * 0.45
        v.co = co + Vector(c)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return bpy.data.objects.new(name, mesh)


def evaluated_bmesh(obj):
    """Das Ergebnis der Modifikatoren eines Objekts als bmesh (ohne die Modifikatoren anzuwenden)."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    return bm


def crown(bm, rng, lobes, tufts=0, target=380, bumps=0.13):
    """Krone als EIN geschlossener Körper: Laubballen (Ikosphären) werden per exakter Boolean-Vereinigung verschmolzen.

    Vorher ließ der Bau die inneren Flächen einzeln weg; dabei fielen auch Flächen weg, die von außen sichtbar bleiben,
    und die Krone hatte Löcher. Jetzt entsteht eine wasserdichte Hülle (jede Kante gehört zu genau zwei Dreiecken, die
    Normalen zeigen nach außen), anschließend wird sie auf `target` Dreiecke eingedampft.

    lobes: Liste (Mitte, Radien, Unterteilung), die Radien werden etwas vergrößert, damit die Ballen ineinander
    übergehen. tufts: einzelne kleine Blattbüschel am Rand der Ballen. Gibt (Flächen, Mitte, Radius) zurück.
    """
    objs = []
    for i, (c, r, sub) in enumerate(lobes):
        objs.append(blob_object(f"lobe{i}", rng, c, tuple(x * 1.2 for x in r), sub, bumps))
    for i in range(tufts):
        c, r, _ = lobes[rng.randrange(len(lobes))]
        # Richtung: seitlich und eher nach oben; die Büschel sitzen halb in der Kugel, halb davor.
        a = rng.uniform(0, math.tau)
        e = rng.uniform(-0.1, 0.9)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        centre = Vector(c) + Vector((d.x * r[0], d.y * r[1], d.z * r[2])) * 1.18
        s = rng.uniform(0.13, 0.2)
        objs.append(blob_object(f"tuft{i}", rng, centre, (s, s, s * 0.9), 1, 0.16))
    # Alle Objekte in die Szene, das erste trägt den Modifikator, die übrigen liegen in einer Sammlung als Operanden.
    scene = bpy.context.scene
    group = bpy.data.collections.new("union")
    base, rest = objs[0], objs[1:]
    scene.collection.objects.link(base)
    for o in rest:
        group.objects.link(o)
    mod = base.modifiers.new("union", "BOOLEAN")
    mod.operation = "UNION"
    mod.operand_type = "COLLECTION"
    mod.collection = group
    mod.solver = "EXACT"
    bpy.context.view_layer.update()
    hull = evaluated_bmesh(base)
    scene.collection.objects.unlink(base)
    for o in objs:
        bpy.data.objects.remove(o)
    bpy.data.collections.remove(group)

    bmesh.ops.remove_doubles(hull, verts=hull.verts, dist=1e-4)
    bmesh.ops.triangulate(hull, faces=hull.faces[:])
    bmesh.ops.recalc_face_normals(hull, faces=hull.faces[:])
    hull = decimate(hull, target)
    # In den Baum-bmesh übernehmen
    mesh = bpy.data.meshes.new("hull")
    hull.to_mesh(mesh)
    hull.free()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    bm.normal_update()
    return list(bm.faces)


def decimate(hull, target):
    """Dampft eine geschlossene Hülle mit dem Decimate-Modifikator (Kanten zusammenziehen) auf etwa `target` Dreiecke ein."""
    count = len(hull.faces)
    if count <= target:
        return hull
    mesh = bpy.data.meshes.new("pre")
    hull.to_mesh(mesh)
    hull.free()
    obj = bpy.data.objects.new("pre", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = target / count
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.update()
    out = evaluated_bmesh(obj)
    bpy.context.scene.collection.objects.unlink(obj)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    bmesh.ops.recalc_face_normals(out, faces=out.faces[:])
    return out


# --------------------------------------------------------------------------------------------------------- Baumarten


def leaf_colors(faces, rng, centre, top_z, bottom_z, warm=0.0):
    """Eine Farbe je Fläche: oben und außen hell, unten und innen dunkel; Flächen, die nach unten zeigen, besonders dunkel."""
    out = {}
    span = max(top_z - bottom_z, 0.001)
    for f in faces:
        p = f.calc_center_median()
        h = max(0.0, min(1.0, (p.z - bottom_z) / span))
        n = f.normal
        # Verlauf: Höhe, dazu Neigung der Fläche (Dach hell, Unterseite dunkel)
        lum = 0.5 + 0.34 * h + 0.2 * n.z + rng.uniform(-0.06, 0.06)
        if n.z < -0.25:
            lum = max(lum, 0.4) * 0.85  # Unterseite der Krone: dunkler als das Dach, aber nicht schwarz (unten fehlt das Licht)
        lum = max(0.3, min(1.0, lum))
        r = 0.9 + 0.1 * h + warm + rng.uniform(-0.04, 0.04)
        g = 1.0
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


def ring_lobes(rng, n, radius, z, size, jitter_z=0.2, spread=0.25, sub=1):
    """n Laubballen im Kreis um die Mitte: Größe, Höhe und Abstand leicht gewürfelt (mehr Formvielfalt)."""
    out = []
    phase = rng.uniform(0, math.tau)
    for i in range(n):
        a = phase + i / n * math.tau + rng.uniform(-spread, spread)
        k = rng.uniform(0.82, 1.18)
        rr = radius * rng.uniform(0.85, 1.12)
        s = tuple(x * k for x in size)
        out.append(((math.cos(a) * rr, math.sin(a) * rr, z + rng.uniform(-jitter_z, jitter_z)), s, sub))
    return out


def species(name, seed):
    rng = random.Random(f"tree:{name}:{seed}")
    wood = bmesh.new()
    leaf = bmesh.new()
    info = {"name": name}

    def hold(top, lobes, k0=0.0, k1=0.55, r0=0.034, r1=0.012, every=1, lift=-0.08):
        """Hauptäste vom Stamm zu den Laubballen (enden darin, von unten sieht man sie in die Krone laufen)."""
        for i, (c, r, _) in enumerate(lobes):
            if i % every:
                continue
            start = top + Vector((0, 0, -rng.uniform(0.0, 0.2)))
            end = Vector(c) + Vector((0, 0, r[2] * lift))
            branch_to(wood, rng, start, start.lerp(end, 1.0), r0, r1)

    if name == "linde":
        top = trunk(wood, rng, 1.25, 0.075, 0.05, 0.08)
        lobes = [((0, 0, 1.95), (0.85, 0.85, 0.72), 2)]
        lobes += ring_lobes(rng, 6, 0.72, 1.7, (0.56, 0.56, 0.48), 0.2, sub=2)
        lobes += ring_lobes(rng, 3, 0.32, 2.5, (0.5, 0.5, 0.4), 0.06, 0.6, sub=1)
        hold(top, lobes[1:7], r0=0.036)
        faces = crown(leaf, rng, lobes, tufts=7, target=470)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.95)), 2.9, 1.2)
    elif name == "pappel":
        top = trunk(wood, rng, 0.9, 0.06, 0.045, 0.04)
        lobes = []
        for i in range(7):
            z = 1.15 + i * 0.3
            t = i / 6
            radius = 0.4 + 0.34 * math.sin(math.pi * min(1, t * 0.95 + 0.12))
            a = rng.uniform(0, math.tau)
            off = rng.uniform(0.04, 0.16)
            k = rng.uniform(0.9, 1.1)
            lobes.append(((math.cos(a) * off, math.sin(a) * off, z), (radius * 0.9 * k, radius * 0.9 * k, 0.36), 1 if i in (0, 6) else 2))
        lobes.append(((0, 0, 3.3), (0.28, 0.28, 0.3), 1))
        # Zentraler Stamm läuft als Ast bis in die Krone
        branch_to(wood, rng, top, Vector((0, 0, 2.2)), 0.04, 0.02, 0.05, 4, 6)
        for c, r, _ in lobes[1:5:2]:
            branch_to(wood, rng, top + Vector((0, 0, 0.1)), Vector((c[0] * 0.8, c[1] * 0.8, c[2])), 0.026, 0.01, 0.1)
        faces = crown(leaf, rng, lobes, tufts=6, target=460, bumps=0.1)
        cols = leaf_colors(faces, rng, Vector((0, 0, 2.2)), 3.55, 1.0)
    elif name == "platane":
        top = trunk(wood, rng, 1.15, 0.09, 0.06, 0.1, flare=1.9)
        lobes = [((0, 0, 1.9), (0.72, 0.72, 0.46), 2)]
        arms = []
        for i in range(5):
            a = i / 5 * math.tau + rng.uniform(-0.25, 0.25)
            reach = rng.uniform(0.85, 1.1)
            arms.append(((math.cos(a) * reach, math.sin(a) * reach, rng.uniform(1.65, 2.05)), (0.62, 0.62, 0.42), 2))
        lobes += arms
        lobes += ring_lobes(rng, 3, 0.4, 2.3, (0.5, 0.5, 0.35), 0.05, 0.5, sub=1)
        for c, r, _ in arms:
            start = top + Vector((0, 0, -rng.uniform(0, 0.15)))
            branch_to(wood, rng, start, Vector(c) * 0.9 + Vector((0, 0, -0.05)), 0.045, 0.016, 0.2, 4, 6)
        faces = crown(leaf, rng, lobes, tufts=7, target=470)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.85)), 2.7, 1.15, warm=0.02)
    elif name == "ahorn":
        top = trunk(wood, rng, 1.05, 0.06, 0.04, 0.15)
        lobes = [((0, 0, 1.7), (0.72, 0.7, 0.62), 2)]
        lobes += ring_lobes(rng, 5, 0.6, 1.6, (0.5, 0.5, 0.46), 0.18, sub=2)
        lobes.append(((0.1, 0.05, 2.25), (0.45, 0.42, 0.38), 1))
        hold(top, lobes[1:6], r0=0.03)
        faces = crown(leaf, rng, lobes, tufts=6, target=430, bumps=0.16)
        cols = leaf_colors(faces, rng, Vector((0, 0, 1.7)), 2.6, 1.1, warm=0.04)
    else:  # birke
        top = trunk(wood, rng, 1.5, 0.05, 0.032, 0.18, flare=1.4)
        lobes = [((0.05, 0, 2.2), (0.5, 0.5, 0.6), 2)]
        lobes += ring_lobes(rng, 5, 0.42, 1.95, (0.33, 0.33, 0.36), 0.38, sub=1)
        lobes.append(((0, 0, 2.85), (0.32, 0.32, 0.32), 1))
        hold(top, lobes[1:6], r0=0.022, r1=0.008)
        branch_to(wood, rng, top, Vector((0.05, 0, 2.1)), 0.026, 0.012, 0.05, 3, 5)
        faces = crown(leaf, rng, lobes, tufts=6, target=420, bumps=0.15)
        cols = leaf_colors(faces, rng, Vector((0, 0, 2.2)), 3.15, 1.3, warm=0.05)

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
