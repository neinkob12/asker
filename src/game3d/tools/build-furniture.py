#!/usr/bin/env python3
"""Straßenmöbel für das 3D-Labor, modelliert in Blender (bpy) und für den Browser ausgegeben (Auftrag 53).

Rund vierzig Modelle (Mülltonnen, Bänke, Stühle, Fahrräder, Laternen, Ampeln, Schilder, Wartehäuschen …) mit Fasen,
Schrauben, Rippen und Griffen, je in vier Detailstufen (nah, ab ca. 25 m, ab ca. 60 m, ab ca. 120 m), getrennt nach
Material (metal, paint, glass, wood, plastic, rubber, light, fabric, stone, print) mit glatten Normalen aus Blender
(`mesh.corner_normals`, harte Kanten ab 52 Grad) und Vertexfarben.

Ausgabe:
  src/game3d/world/data/furniture.json   je Modell und Stufe Teile je Material: Positionen in Millimetern (int16), Normalen
                                         (int8), Farbe als Palettenindex plus Schattierung (uint8), UVs der bedruckten
                                         Flächen (uint16), Indizes (uint16), alles als Base64 (siehe world/furniture.ts)
  src/game3d/tools/furniture.blend       alle Modelle und Stufen zum Nachbearbeiten (Reihen nach Modell, Spalten nach Stufe)

Aufruf (Blender als Python-Paket, `pip install bpy`, Python 3.13), im Ordner src/game3d/tools:
  python3 build-furniture.py            alle Modelle
  python3 build-furniture.py bin240 bench   nur diese (schreibt trotzdem alles, was gebaut wurde)

Alles ist fest gewürfelt (Zufall aus festen Startwerten), neu erzeugen ergibt dieselben Modelle.
"""

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
from furniture_geo import MATERIALS, Geo, export_geo, hexrgb, s2l  # noqa: E402
import furniture_models as A  # noqa: E402

try:
    import furniture_models2 as B  # noqa: E402
except ImportError:
    B = None
try:
    import furniture_models3 as C  # noqa: E402
except ImportError:
    C = None

ROOT = Path(__file__).resolve().parents[1]
OUT_JSON = ROOT / "world" / "data" / "furniture.json"
OUT_BLEND = Path(__file__).resolve().parent / "furniture.blend"

# Modell -> (Funktion, letzte Stufe). Kleine Dinge entfallen in der Ferne ganz.
REGISTRY: dict = {}


def reg(module):
    for name, (fn, last) in module.MODELS.items():
        REGISTRY[name] = (fn, last)


for mod in (A, B, C):
    if mod is not None and hasattr(mod, "MODELS"):
        reg(mod)

COLORS = {
    "metal": (0.55, 0.57, 0.6),
    "paint": (0.7, 0.2, 0.15),
    "glass": (0.1, 0.2, 0.25),
    "wood": (0.45, 0.3, 0.18),
    "plastic": (0.5, 0.5, 0.5),
    "rubber": (0.05, 0.05, 0.05),
    "light": (1.0, 0.8, 0.5),
    "fabric": (0.3, 0.5, 0.25),
    "stone": (0.6, 0.58, 0.54),
    "print": (0.9, 0.9, 0.9),
}


def blender_materials():
    out = {}
    for i, m in enumerate(MATERIALS):
        mat = bpy.data.materials.new(m)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "col"
        if bsdf:
            mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
            bsdf.inputs["Metallic"].default_value = 0.9 if m == "metal" else 0.0
            bsdf.inputs["Roughness"].default_value = 0.35 if m in ("metal", "paint") else 0.7
            if m == "glass":
                bsdf.inputs["Roughness"].default_value = 0.05
        r, g, b = COLORS[m]
        mat.diffuse_color = (r, g, b, 1)
        out[i] = mat
    return out


def main(names: list[str]) -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    materials = blender_materials()
    models = {}
    todo = [n for n in REGISTRY if not names or n in names]
    total_tris = [0, 0, 0, 0]
    for row, name in enumerate(todo):
        fn, last = REGISTRY[name]
        palette: dict[int, int] = {}
        lods = []
        coll = bpy.data.collections.new(name)
        scene.collection.children.link(coll)
        for lod in range(last + 1):
            g = Geo(lod, name)
            fn(g)
            mesh = g.to_mesh()
            # Material je Fläche (Blender) für die Ansicht
            for m in MATERIALS:
                mesh.materials.append(materials[MATERIALS.index(m)])
            mats = mesh.attributes["mat"].data
            for pi, poly in enumerate(mesh.polygons):
                poly.material_index = mats[pi].value
            mesh.color_attributes.active_color = mesh.color_attributes["col"] if "col" in mesh.color_attributes else None
            obj = bpy.data.objects.new(f"{name}-L{lod}", mesh)
            # Szene: Y oben -> Blender Z oben
            obj.rotation_euler = (math.pi / 2, 0, 0)
            obj.location = (lod * 3.2, row * 3.2, 0)
            coll.objects.link(obj)
            exported = export_geo(g, mesh, palette)
            lods.append({"parts": exported["parts"], "tris": exported["tris"], "verts": exported["verts"]})
            total_tris[lod] += exported["tris"]
            g.bm.free()
        if len(palette) > 255:
            raise ValueError(f"{name}: Palette zu groß")
        hexes = [f"{h:06x}" for h in sorted(palette, key=palette.get)]
        models[name] = {"lods": lods, "palette": hexes}
        print(f"{name:14s} " + "  ".join(f"L{i}: {l['tris']:5d} Dreiecke {l['verts']:5d} Ecken" for i, l in enumerate(lods)))
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps({"version": 1, "models": models}, separators=(",", ":")))
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print("Summe je Stufe:", total_tris)
    print(f"geschrieben: {OUT_JSON} ({OUT_JSON.stat().st_size // 1024} KB), {OUT_BLEND} ({OUT_BLEND.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
