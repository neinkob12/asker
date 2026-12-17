"""Kleiner GLB-Leser und -Schreiber (nur numpy und PIL), für die Umwandlung der Kenney-Modelle.
Liest Meshes mit Position, Normale, UV, Index und die Knotenhierarchie; schreibt Knoten mit Meshes und einfachen Materialien."""
import json, struct
import numpy as np


def read_glb(path):
    data = open(path, "rb").read()
    magic, ver, length = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67, "keine GLB-Datei"
    off, js, binc = 12, None, None
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk)
        elif ctype == 0x004E4942:
            binc = chunk
        off += 8 + clen
    return js, binc


_COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def accessor(js, binc, idx):
    a = js["accessors"][idx]
    bv = js["bufferViews"][a["bufferView"]]
    dt = np.dtype(_COMP[a["componentType"]])
    n = _NCOMP[a["type"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", dt.itemsize * n)
    if stride == dt.itemsize * n:
        arr = np.frombuffer(binc, dtype=dt, count=a["count"] * n, offset=start).reshape(a["count"], n)
    else:
        arr = np.stack([np.frombuffer(binc, dtype=dt, count=n, offset=start + i * stride) for i in range(a["count"])])
    return arr.astype(np.float64) if dt.kind == "f" else arr.astype(np.int64)


def _trs(node):
    if "matrix" in node:
        return np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T
    t = node.get("translation", [0, 0, 0])
    q = node.get("rotation", [0, 0, 0, 1])
    s = node.get("scale", [1, 1, 1])
    x, y, z, w = q
    r = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4)
    m[:3, :3] = r * np.array(s)[None, :]
    m[:3, 3] = t
    return m


def nodes_with_meshes(js, binc):
    """Liefert [{name, parts:[{pos, nrm, uv, idx, material}]}] je Knoten mit Mesh, Punkte schon im Raum der Szenenwurzel."""
    out = []
    scene = js["scenes"][js.get("scene", 0)]

    def walk(i, parent):
        node = js["nodes"][i]
        m = parent @ _trs(node)
        if "mesh" in node:
            parts = []
            for prim in js["meshes"][node["mesh"]]["primitives"]:
                at = prim["attributes"]
                pos = accessor(js, binc, at["POSITION"])
                nrm = accessor(js, binc, at["NORMAL"]) if "NORMAL" in at else None
                uv = accessor(js, binc, at["TEXCOORD_0"]) if "TEXCOORD_0" in at else None
                idx = accessor(js, binc, prim["indices"]).reshape(-1) if "indices" in prim else np.arange(len(pos))
                pw = (np.c_[pos, np.ones(len(pos))] @ m.T)[:, :3]
                nw = None
                if nrm is not None:
                    nw = nrm @ np.linalg.inv(m[:3, :3]).T
                    nw /= np.maximum(np.linalg.norm(nw, axis=1, keepdims=True), 1e-9)
                parts.append({"pos": pw, "nrm": nw, "uv": uv, "idx": idx.reshape(-1, 3)})
            out.append({"name": node.get("name", f"node{i}"), "parts": parts, "matrix": m})
        for c in node.get("children", []):
            walk(c, m)

    for r in scene["nodes"]:
        walk(r, np.eye(4))
    return out


def write_glb(path, root_name, children):
    """children: [{name, translation, surfaces:[{pos, nrm, idx, material:{name, color, metallic, roughness, emissive?}}]}]"""
    blob = bytearray()
    views, accs, meshes, mats, nodes = [], [], [], [], []
    mat_index = {}

    def add(arr, ctype, typ, target):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes, "target": target})
        blob.extend(arr.tobytes())
        a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(arr), "type": typ}
        if typ in ("VEC3",) and ctype == 5126:
            a["min"] = [float(x) for x in arr.min(axis=0)]
            a["max"] = [float(x) for x in arr.max(axis=0)]
        accs.append(a)
        return len(accs) - 1

    def material(m):
        key = json.dumps(m, sort_keys=True)
        if key not in mat_index:
            d = {"name": m["name"], "pbrMetallicRoughness": {"baseColorFactor": list(m["color"]) + [1.0],
                 "metallicFactor": m.get("metallic", 0.0), "roughnessFactor": m.get("roughness", 0.7)}}
            if m.get("emissive"):
                d["emissiveFactor"] = list(m["emissive"])
            mats.append(d)
            mat_index[key] = len(mats) - 1
        return mat_index[key]

    child_ids = []
    for ch in children:
        prims = []
        for s in ch["surfaces"]:
            if len(s["idx"]) == 0:
                continue
            at = {"POSITION": add(s["pos"].astype(np.float32), 5126, "VEC3", 34962),
                  "NORMAL": add(s["nrm"].astype(np.float32), 5126, "VEC3", 34962)}
            prims.append({"attributes": at, "indices": add(s["idx"].astype(np.uint32).reshape(-1), 5125, "SCALAR", 34963),
                          "material": material(s["material"])})
        meshes.append({"name": ch["name"], "primitives": prims})
        nodes.append({"name": ch["name"], "mesh": len(meshes) - 1, "translation": [float(x) for x in ch.get("translation", (0, 0, 0))]})
        child_ids.append(len(nodes) - 1)
    nodes.append({"name": root_name, "children": child_ids})
    js = {"asset": {"version": "2.0", "generator": "asker build_kenney_cars.py"}, "scene": 0,
          "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes, "meshes": meshes, "materials": mats,
          "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    jb = json.dumps(js, separators=(",", ":")).encode()
    jb += b" " * (-len(jb) % 4)
    while len(blob) % 4:
        blob.append(0)
    total = 12 + 8 + len(jb) + 8 + len(blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A) + jb)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
