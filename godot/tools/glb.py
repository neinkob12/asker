"""Minimaler GLB-Schreiber (glTF 2.0 binär) nur mit numpy, ohne Blender.

Reicht für das, was der Godot-Versuch braucht: Meshes mit Positionen, Normalen, Vertex-Farben, UVs,
PBR-Materialien (auch durchsichtig und leuchtend), Knoten mit Lage und Kindern.
"""
from __future__ import annotations

import json
import struct

import numpy as np


class Material:
    def __init__(self, name, color=(1, 1, 1, 1), metallic=0.0, roughness=0.8, emissive=None, blend=False,
                 double_sided=False):
        self.name = name
        self.color = tuple(float(c) for c in color)
        self.metallic = float(metallic)
        self.roughness = float(roughness)
        self.emissive = emissive
        self.blend = blend
        self.double_sided = double_sided

    def key(self):
        return (self.name, self.color, self.metallic, self.roughness, self.emissive, self.blend, self.double_sided)


class Primitive:
    """Ein Teilstück eines Meshes mit einem Material."""

    def __init__(self, material, position, index, normal=None, color=None, uv=None, uv2=None):
        self.material = material
        self.position = np.asarray(position, np.float32).reshape(-1, 3)
        self.index = np.asarray(index, np.uint32).reshape(-1)
        n = len(self.position)
        self.normal = None if normal is None else np.asarray(normal, np.float32).reshape(n, 3)
        self.color = None if color is None else np.asarray(color, np.float32).reshape(n, -1)
        self.uv = None if uv is None else np.asarray(uv, np.float32).reshape(n, 2)
        self.uv2 = None if uv2 is None else np.asarray(uv2, np.float32).reshape(n, 2)


class Node:
    def __init__(self, name, mesh=None, translation=None, rotation=None, scale=None):
        self.name = name
        self.mesh = mesh  # Liste von Primitive oder None
        self.translation = translation
        self.rotation = rotation  # Quaternion x, y, z, w
        self.scale = scale
        self.children: list[Node] = []

    def add(self, child):
        self.children.append(child)
        return child


def weld(p):
    """Ecken, die in allem gleich sind, nur einmal: gibt ein neues Primitive zurück (Farben schon als 8-Bit-Werte)."""
    col = None if p.color is None else np.round(np.clip(p.color, 0, 1) * 255).astype(np.uint8)
    if col is not None and col.shape[1] == 3:
        col = np.column_stack([col, np.full(len(col), 255, np.uint8)])       # vier Byte: Ecken liegen auf Viererschritten
    rows = [a for a in (p.position, p.normal, col, p.uv, p.uv2) if a is not None]
    raw = np.concatenate([(a + 0.0 if a.dtype == np.float32 else a).view(np.uint8).reshape(len(a), -1) for a in rows], axis=1)      # + 0.0: keine −0
    _, first, inv = np.unique(np.ascontiguousarray(raw).view(f"V{raw.shape[1]}").reshape(-1), return_index=True, return_inverse=True)
    keep = np.sort(first)                                                    # Reihenfolge der Ecken bleibt
    new = np.searchsorted(keep, first)[inv.reshape(-1)]
    take = lambda a: None if a is None else a[keep]
    out = Primitive(p.material, p.position[keep], new[p.index], take(p.normal), None, take(p.uv), take(p.uv2))
    out.color = take(col)
    return out


class Writer:
    compact = False         # True: gleiche Ecken zusammenlegen, Farben mit 8 Bit, Indizes mit 16 Bit (Godot rechnet Farben ohnehin mit 8 Bit)

    def __init__(self):
        self.buffer = bytearray()
        self.views = []
        self.accessors = []
        self.meshes = []
        self.materials = []
        self.material_index = {}
        self.nodes = []

    def _align(self):
        while len(self.buffer) % 4:
            self.buffer.append(0)

    def _view(self, data: bytes, target=None):
        self._align()
        offset = len(self.buffer)
        self.buffer += data
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        self.views.append(view)
        return len(self.views) - 1

    def _accessor(self, array, ctype, kind, target=None, minmax=False, normalized=False):
        view = self._view(array.tobytes(), target)
        acc = {"bufferView": view, "componentType": ctype, "count": int(len(array)), "type": kind}
        if normalized:
            acc["normalized"] = True
        if minmax:
            acc["min"] = [float(v) for v in array.min(axis=0)]
            acc["max"] = [float(v) for v in array.max(axis=0)]
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def _material(self, m: Material):
        key = m.key()
        if key in self.material_index:
            return self.material_index[key]
        mat = {
            "name": m.name,
            "pbrMetallicRoughness": {
                "baseColorFactor": list(m.color),
                "metallicFactor": m.metallic,
                "roughnessFactor": m.roughness,
            },
        }
        if m.emissive:
            mat["emissiveFactor"] = [float(v) for v in m.emissive]
        if m.blend:
            mat["alphaMode"] = "BLEND"
        if m.double_sided:
            mat["doubleSided"] = True
        self.materials.append(mat)
        self.material_index[key] = len(self.materials) - 1
        return self.material_index[key]

    def _mesh(self, name, prims):
        out = []
        for p in prims:
            if len(p.index) == 0:
                continue
            if self.compact:
                p = weld(p)
            attrs = {"POSITION": self._accessor(p.position, 5126, "VEC3", 34962, True)}
            if p.normal is not None:
                attrs["NORMAL"] = self._accessor(p.normal, 5126, "VEC3", 34962)
            if p.color is not None:
                kind = "VEC4" if p.color.shape[1] == 4 else "VEC3"
                byte = p.color.dtype == np.uint8
                attrs["COLOR_0"] = self._accessor(p.color, 5121 if byte else 5126, kind, 34962, normalized=byte)
            if p.uv is not None:
                attrs["TEXCOORD_0"] = self._accessor(p.uv, 5126, "VEC2", 34962)
            if p.uv2 is not None:
                attrs["TEXCOORD_1"] = self._accessor(p.uv2, 5126, "VEC2", 34962)
            short = self.compact and len(p.position) < 65535
            idx = self._accessor(p.index.astype(np.uint16 if short else np.uint32), 5123 if short else 5125, "SCALAR", 34963)
            out.append({"attributes": attrs, "indices": idx, "material": self._material(p.material), "mode": 4})
        self.meshes.append({"name": name, "primitives": out})
        return len(self.meshes) - 1

    def _separate(self, nodes):
        """Schiebt koplanare, sich überdeckende Dreiecke auseinander (coplanar.py), gegen Z-Fighting. Alle Knoten einer
        Datei zusammen (`separate="all"`: Welt, deren Kacheln aneinanderstoßen) oder je Knoten (Modelle, die alle am Ursprung stehen)."""
        from coplanar import separate
        flat = []

        def collect(ns):
            for n in ns:
                if n.mesh and not getattr(n, "layered", False):     # `layered`: Schichten schon mit Abstand gezeichnet (build_props.py)
                    flat.append(n)
                collect(n.children)

        collect(nodes)
        groups = [flat] if self.pool else [[n] for n in flat]
        for group in groups:
            prims, owner = [], []
            for n in group:
                prims += list(n.mesh)
                owner += [n] * len(n.mesh)
            new, moved = separate(prims)
            self.moved += moved
            for n in group:
                n.mesh = []
            for p, n in zip(new, owner):
                n.mesh.append(p)

    def _node(self, node: Node):
        entry = {"name": node.name}
        if node.mesh:
            entry["mesh"] = self._mesh(node.name, node.mesh)
        if node.translation is not None:
            entry["translation"] = [float(v) for v in node.translation]
        if node.rotation is not None:
            entry["rotation"] = [float(v) for v in node.rotation]
        if node.scale is not None:
            entry["scale"] = [float(v) for v in node.scale]
        index = len(self.nodes)
        self.nodes.append(entry)
        kids = [self._node(c) for c in node.children]
        if kids:
            entry["children"] = kids
        return index

    def write(self, path, roots: list[Node], separate=False):
        if separate:
            self.moved = 0
            self.pool = separate == "all"      # "all": Knoten einer Welt-Datei zusammen; True: jeder Knoten für sich (Modelle)
            self._separate(roots)
        scene_nodes = [self._node(r) for r in roots]
        doc = {
            "asset": {"version": "2.0", "generator": "koeln-tycoon godot/tools/glb.py"},
            "scene": 0,
            "scenes": [{"nodes": scene_nodes}],
            "nodes": self.nodes,
            "meshes": self.meshes,
            "materials": self.materials,
            "accessors": self.accessors,
            "bufferViews": self.views,
            "buffers": [{"byteLength": len(self.buffer)}],
        }
        js = json.dumps(doc, separators=(",", ":")).encode()
        while len(js) % 4:
            js += b" "
        self._align()
        total = 12 + 8 + len(js) + 8 + len(self.buffer)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total))
            f.write(struct.pack("<II", len(js), 0x4E4F534A))
            f.write(js)
            f.write(struct.pack("<II", len(self.buffer), 0x004E4942))
            f.write(bytes(self.buffer))
        return total


def srgb_to_linear(c):
    c = np.asarray(c, np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def flat_normals(position, index):
    """Normalen je Dreieck (für Dreiecks-Suppen ohne gemeinsame Ecken)."""
    p = position.reshape(-1, 3)
    t = index.reshape(-1, 3)
    a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
    n = np.cross(b - a, c - a)
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    n = n / np.where(ln == 0, 1, ln)
    out = np.zeros_like(p)
    for k in range(3):
        out[t[:, k]] = n
    return out
