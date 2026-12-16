#!/usr/bin/env python3
"""Exportiert die Blender-Modelle des Browser-Spiels (JSON in src/game3d/world/data/) als GLB nach godot/assets/.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/export_models.py
Braucht nur Python 3 und numpy (pip install numpy), kein Blender.

Ausgabe:
  assets/vehicles/<modell>.glb   Autos, Transporter, Bus, Stadtbahn-Wagen (Karosserie + Räder als eigene Knoten)
  assets/props/furniture.glb     Straßenmöbel: ein Knoten je Modell (Laterne, Bank, Mülltonne ...), dazu die Zweiräder
                                 veh_bike und veh_escooter aus vehicles.json
  assets/props/trees.glb         die fünf Baumarten (Knoten linde, pappel, platane, ahorn, birke)

Koordinaten: Die Modelle im Browser-Spiel haben x nach vorn, y nach oben, z nach rechts. Fahrzeuge werden hier so
gedreht, dass vorn bei -Z liegt (Konvention von Godot), alles andere bleibt, wie es ist (y nach oben).
"""
from __future__ import annotations

import base64
import json
import sys
import zlib
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from glb import Material, Node, Primitive, Writer, flat_normals, srgb_to_linear  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "src/game3d/world/data"
OUT = ROOT / "godot/assets"

# --- Fahrzeuge -----------------------------------------------------------------------------------------------------

KIND_MATERIAL = {
    "paint": dict(metallic=0.35, roughness=0.32),
    "glass": dict(metallic=0.0, roughness=0.06),     # Autoglas: dunkel und undurchsichtig (Stufe 1: vorher durchsichtig)
    "rubber": dict(metallic=0.0, roughness=0.92),
    "chrome": dict(metallic=1.0, roughness=0.18),
    "plastic": dict(metallic=0.0, roughness=0.55),
    "interior": dict(metallic=0.0, roughness=0.9),
    "light_front": dict(metallic=0.0, roughness=0.2, emissive=(1.0, 0.95, 0.8)),
    "light_rear": dict(metallic=0.0, roughness=0.3, emissive=(1.0, 0.1, 0.05)),
    "metal": dict(metallic=0.85, roughness=0.4),
    "plate": dict(metallic=0.0, roughness=0.5),
    "body": dict(metallic=0.3, roughness=0.4),
    "window_lit": dict(metallic=0.0, roughness=0.4, emissive=(1.0, 0.9, 0.7)),
    "sign": dict(metallic=0.0, roughness=0.6, emissive=(1.0, 0.55, 0.1)),
}
CAR_COLORS = {  # Lackfarbe je Modell als Voreinstellung (im Spiel wird sie je Auto neu gewürfelt)
    "klein": (0.78, 0.12, 0.1), "kombi": (0.1, 0.25, 0.5), "limousine": (0.06, 0.06, 0.07), "suv": (0.45, 0.47, 0.5),
    "van": (0.92, 0.92, 0.9), "taxi": (0.9, 0.78, 0.12),
}


def to_godot(a):
    """Browser-Modell (x vorn, y oben, z rechts) -> Godot (vorn -Z): (x, y, z) -> (z, y, -x)."""
    a = np.asarray(a, np.float32).reshape(-1, 3)
    return np.stack([a[:, 2], a[:, 1], -a[:, 0]], axis=1)


def b64(text, dtype):
    return np.frombuffer(base64.b64decode(text), dtype)


def part_primitive(part, kinds, model_name, offset=(0, 0, 0)):
    n = part["n"]
    pos = b64(part["p"], np.int16).reshape(-1, 3).astype(np.float32) / 1000.0 + np.array(offset, np.float32)
    nrm = b64(part["nm"], np.int8).reshape(-1, 3).astype(np.float32) / 127.0
    ao = b64(part["ao"], np.uint8).astype(np.float32) / 255.0
    idx = b64(part["i"], np.uint16).astype(np.uint32)
    kind = kinds[part["k"]]
    rgb = srgb_to_linear(part["c"])
    spec = dict(KIND_MATERIAL[kind])
    if kind == "paint":
        base = CAR_COLORS.get(model_name, (0.5, 0.5, 0.5))
        material = Material("paint", (*base, 1.0), **spec)
        color = np.repeat(((0.55 + 0.45 * ao)[:, None]), 3, axis=1)
    else:
        material = Material(kind, (1, 1, 1, 1.0), **spec)
        color = (rgb[None, :] * (0.55 + 0.45 * ao)[:, None]).astype(np.float32)
        if kind == "glass":
            # Scheiben: dunkles Blaugrau, voll deckend (nichts schaut durch die Karosserie), die Spiegelung macht der Himmel.
            material = Material(kind, (0.045, 0.06, 0.075, 1.0), **spec)
            color = np.repeat(((0.8 + 0.2 * ao)[:, None]), 3, axis=1)
    return Primitive(material, to_godot(pos), idx, to_godot(nrm), color)


def merge(prims):
    """Teile mit gleichem Material zu einer Primitive vereinen (weniger Surfaces in Godot)."""
    groups = {}
    for p in prims:
        groups.setdefault(p.material.key(), []).append(p)
    out = []
    for group in groups.values():
        base = 0
        pos, nrm, col, idx = [], [], [], []
        for p in group:
            pos.append(p.position)
            nrm.append(p.normal)
            col.append(p.color)
            idx.append(p.index + base)
            base += len(p.position)
        out.append(Primitive(group[0].material, np.concatenate(pos), np.concatenate(idx), np.concatenate(nrm),
                             np.concatenate(col)))
    return out


def export_vehicle(name, raw, kinds, writer_path):
    body = merge([part_primitive(p, kinds, name) for p in raw["lods"]["near"]])
    root = Node(name)
    root.add(Node("Body", body))
    if raw["lods"].get("far"):
        # Grobe Stufe (rund 700 Dreiecke, Räder eingebacken) für Autos in der Ferne
        root.add(Node("Far", merge([part_primitive(p, kinds, name) for p in raw["lods"]["far"]])))
    for wheel in raw.get("wheels", []):
        parts = raw.get("wheelParts", {}).get("near", {}).get(wheel["id"], [])
        prims = merge([part_primitive(p, kinds, name) for p in parts])
        pos = to_godot([[wheel["x"], wheel["y"], wheel["z"]]])[0]
        root.add(Node("Wheel_" + wheel["id"], prims, translation=pos))
    writer = Writer()
    size = writer.write(writer_path, [root])
    return size


def export_vehicles():
    OUT.joinpath("vehicles").mkdir(parents=True, exist_ok=True)
    vehicles = json.load(open(DATA / "vehicles.json"))
    transit = json.load(open(DATA / "transit.json"))
    kinds = vehicles["kinds"]
    wanted = {"klein": vehicles, "kombi": vehicles, "limousine": vehicles, "suv": vehicles, "van": vehicles,
              "taxi": vehicles, "bus_solo": transit, "tram_nf_cab": transit, "tram_nf_mid": transit}
    for name, source in wanted.items():
        raw = source["models"][name]
        path = OUT / "vehicles" / f"{name}.glb"
        size = export_vehicle(name, raw, kinds, path)
        wheels = [{k: raw["wheels"][i][k] for k in ("id", "r", "steer", "side")} for i in range(len(raw.get("wheels", [])))]
        print(f"  {path.name}: {size / 1024:.0f} KB, Räder {len(wheels)}")


# --- Straßenmöbel --------------------------------------------------------------------------------------------------

FURN_MATERIAL = {
    "metal": dict(metallic=0.8, roughness=0.45),
    "paint": dict(metallic=0.2, roughness=0.45),
    "glass": dict(metallic=0.0, roughness=0.08, blend=True),
    "light": dict(metallic=0.0, roughness=0.3, emissive=(1.0, 0.82, 0.55)),
    "print": dict(metallic=0.0, roughness=0.6),
    "wood": dict(metallic=0.0, roughness=0.8),
    "plastic": dict(metallic=0.0, roughness=0.5),
    "rubber": dict(metallic=0.0, roughness=0.92),
    "fabric": dict(metallic=0.0, roughness=0.95),
    "stone": dict(metallic=0.0, roughness=0.85),
}
FURNITURE = ["bin240", "litter", "glasscont", "bollard", "planter", "planter2", "planterbox", "hydrant", "mailbox",
             "litterstation", "fence", "barricade", "cone", "manhole", "drain", "bike", "bike2", "bikewreck", "scooter",
             "bench", "bikestand", "chair", "chair2", "table", "table2", "parasol", "mast", "lantern", "column",
             "sign_round", "sign_triangle", "sign_square", "sign_wide", "stopsign", "signal", "shelter", "news",
             "aframe", "ticket", "cabinet"]


def furniture_node(name, model):
    lods = model["lods"]
    level = 0 if lods[0]["tris"] <= 1500 else 1
    prims = []
    palette = srgb_to_linear([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in model["palette"]])
    for part in lods[level]["parts"]:
        raw = np.frombuffer(zlib.decompress(base64.b64decode(part["d"])), np.uint8)
        v, i = part["v"], part["i"]
        at = 0
        pos = raw[at:at + v * 6].view(np.int16).reshape(-1, 3).astype(np.float32) / 1000.0
        at += v * 6
        if part.get("slot"):
            at += v * 4
        idx = raw[at:at + i * 2].view(np.uint16).astype(np.uint32)
        at += i * 2
        nrm = raw[at:at + v * 3].view(np.int8).reshape(-1, 3).astype(np.float32) / 127.0
        at += v * 3
        col = palette[raw[at:at + v]].astype(np.float32)
        kind = part["m"]
        alpha = 0.3 if kind == "glass" else 1.0
        material = Material(kind, (1, 1, 1, alpha), **FURN_MATERIAL[kind])
        prims.append(Primitive(material, pos, idx, nrm, col))
    return Node(name, merge(prims))


def vehicle_prop_node(name, raw, kinds):
    """Fahrzeug als ein festes Möbel (kein Rad dreht sich): Karosserie, Gabel, Kurbel und Räder in einem Knoten.

    Für Zweiräder am Straßenrand (Modelle aus vehicles.json). Teile der Räder liegen relativ zur Radmitte und
    werden hier an ihre Stelle geschoben.
    """
    prims = [part_primitive(p, kinds, name) for p in raw["lods"]["near"]]
    for key in ("forkParts", "crankParts"):
        for p in raw.get(key, {}).get("near", []):
            prims.append(part_primitive(p, kinds, name))
    for wheel in raw.get("wheels", []):
        shift = to_godot([[wheel["x"], wheel["y"], wheel["z"]]])[0]
        for p in raw.get("wheelParts", {}).get("near", {}).get(wheel["id"], []):
            prim = part_primitive(p, kinds, name)
            prim.position = prim.position + shift
            prims.append(prim)
    return Node(name, merge(prims))


def export_furniture():
    OUT.joinpath("props").mkdir(parents=True, exist_ok=True)
    data = json.load(open(DATA / "furniture.json"))["models"]
    roots = [furniture_node(n, data[n]) for n in FURNITURE]
    # Zweiräder aus den Fahrzeugdaten, als Möbel (Namen mit Präfix, damit sie nicht mit den Möbeln "bike" kollidieren).
    vehicles = json.load(open(DATA / "vehicles.json"))
    for name in ("bike", "escooter"):
        roots.append(vehicle_prop_node("veh_" + name, vehicles["models"][name], vehicles["kinds"]))
    size = Writer().write(OUT / "props" / "furniture.glb", roots, separate=True)
    print(f"  furniture.glb: {size / 1024:.0f} KB, {len(roots)} Modelle")


# --- Bäume ---------------------------------------------------------------------------------------------------------

LEAF_TINT = {"linde": (0.72, 0.95, 0.5), "pappel": (0.68, 0.92, 0.46), "platane": (0.62, 0.86, 0.44),
             "ahorn": (0.78, 0.9, 0.46), "birke": (0.84, 1.0, 0.56)}


def export_trees():
    data = json.load(open(DATA / "trees.json"))
    roots = []
    for variant in data["variants"]:
        root = Node(variant["name"])
        for key, mat in (("wood", Material("bark", (1, 1, 1, 1), roughness=0.95)),
                         ("leaves", Material("leaves", (1, 1, 1, 1), roughness=0.85, double_sided=True))):
            part = variant[key]
            pos = np.array(part["position"], np.float32).reshape(-1, 3) / 1000.0
            tri_colors = np.array(part["color"], np.float32).reshape(-1, 3)
            col = np.repeat(srgb_to_linear(tri_colors * 1.0), 3, axis=0).astype(np.float32)
            if key == "leaves":  # Farbstich der Art, wie im Browser-Spiel (Laub ist dort grau-weiß und wird getönt)
                col = col * np.array(LEAF_TINT.get(variant["name"], (0.7, 0.9, 0.5)), np.float32) ** 2.2
            idx = np.arange(len(pos), dtype=np.uint32)
            root.add(Node(key.capitalize(), [Primitive(mat, pos, idx, flat_normals(pos, idx), col)]))
        roots.append(root)
    size = Writer().write(OUT / "props" / "trees.glb", roots)
    print(f"  trees.glb: {size / 1024:.0f} KB, {len(roots)} Arten")


# --- Bauteile der Fassaden -----------------------------------------------------------------------------------------

# Balkone, Schornsteine, Fallrohr und Blumenkasten aus der Bauteil-Bibliothek des Browser-Spiels (facadeParts.ts).
# Lokal: x entlang der Wand, y nach oben, z aus der Wand (wie im Browser-Spiel); die Platzierung dreht sie in place_facade.
FACADE_PARTS = ["balcony_iron_26", "balcony_slab_26", "chimney_a", "chimney_b", "pipe_1m", "flowerbox"]
PART_MATERIAL = {
    "stone": dict(metallic=0.0, roughness=0.9),
    "wood": dict(metallic=0.0, roughness=0.8),
    "accent": dict(metallic=0.0, roughness=0.7),
    "metal": dict(metallic=0.6, roughness=0.5),
    "glass": dict(metallic=0.0, roughness=0.2),
    "tile": dict(metallic=0.0, roughness=0.8),
    "roofing": dict(metallic=0.0, roughness=0.85),
    "plant": dict(metallic=0.0, roughness=0.9),
}


def facade_part_node(name, raw, colors, normals):
    prims = []
    for kind, m in raw["mats"].items():
        pos = np.asarray(m["v"], np.float32).reshape(-1, 3) / 1000.0
        nrm = np.array([normals[i] for i in m["n"]], np.float32)
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
        col = srgb_to_linear(np.array([[(colors[i] >> 16) & 255, (colors[i] >> 8) & 255, colors[i] & 255]
                                       for i in m["c"]], np.float32))
        material = Material(kind, (1, 1, 1, 1), **PART_MATERIAL[kind])
        prims.append(Primitive(material, pos, np.asarray(m["i"], np.uint32), nrm, col))
    return Node(name, merge(prims))


def export_facade_parts():
    data = json.load(open(DATA / "facade-parts.json"))
    roots = [facade_part_node(n, data["parts"][n], data["colors"], data["normals"]) for n in FACADE_PARTS]
    size = Writer().write(OUT / "props" / "facade_parts.glb", roots, separate=True)
    print(f"  facade_parts.glb: {size / 1024:.0f} KB, {len(roots)} Bauteile")


if __name__ == "__main__":
    print("Fahrzeuge")
    export_vehicles()
    print("Strassenmoebel")
    export_furniture()
    print("Baeume")
    export_trees()
    print("Fassadenteile")
    export_facade_parts()
