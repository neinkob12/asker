#!/usr/bin/env python3
"""Wandelt Autos aus dem Kenney „Car Kit“ (CC0) in das Format um, das `scripts/car_models.gd` erwartet:
Knoten Body, Far und Wheel_fl/fr/rl/rr; Materialien paint, glass, light_front, light_rear, trim; Front bei −Z, Räder um ihre Mitte.
Die Kenney-Modelle sind kurz und breit. Damit sie wie echte Autos proportioniert sind, wird die Mitte der Karosserie zwischen den
Achsen gedehnt, ohne die Radausschnitte zu verzerren; die Räder behalten ihre Form.

Aufruf (aus der Repo-Wurzel):
  python3 godot/tools/build_kenney_cars.py <ordner-mit-GLB-und-Textures> [--preview-dump]
Der Ordner ist `Models/GLB format/` aus kenney_car-kit_3.1.zip (https://kenney.nl/assets/car-kit, CC0).
Ausgabe: godot/assets/vehicles/kenney/<name>.glb
"""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_io

S = 1.35  # gleichmäßiger Maßstab (Breite 1,5 → rund 2,0 m)
# unser Name: (Kenney-Datei, Zielänge in m)
CARS = {
    "klein": ("hatchback-sports", 3.9),
    "kombi": ("sedan", 4.4),
    "limousine": ("sedan-sports", 4.6),
    "suv": ("suv", 4.5),
    "van": ("van", 4.9),
    "taxi": ("taxi", 4.4),
}
MATS = {
    "paint": {"name": "paint", "color": (0.6, 0.6, 0.6), "metallic": 0.0, "roughness": 0.45},
    "glass": {"name": "glass", "color": (0.16, 0.2, 0.26), "metallic": 0.2, "roughness": 0.08},
    "trim": {"name": "trim", "color": (0.09, 0.09, 0.1), "metallic": 0.0, "roughness": 0.8},
    "light_front": {"name": "light_front", "color": (1.0, 0.96, 0.82), "emissive": (0.2, 0.18, 0.12), "roughness": 0.2},
    "light_rear": {"name": "light_rear", "color": (0.75, 0.04, 0.04), "emissive": (0.15, 0.0, 0.0), "roughness": 0.3},
}


def classify(c, z, half):
    r, g, b = [float(x) for x in c]
    if b > 235 and r > 200 and g > 225:   # blassblau: Scheiben
        return "glass"
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    sat = max(r, g, b) - min(r, g, b)
    if lum < 140 and sat < 50:             # dunkles Grau: Unterboden, Kunststoff
        return "trim"
    if z > half * 0.82 and r > 235 and g > 215 and b > 120 and sat < 140:
        return "light_front"
    if z < -half * 0.82 and r > 180 and g < 90 and b < 90:
        return "light_rear"
    return "paint"


def warp_z(z, h, k):
    a = np.abs(z)
    return np.sign(z) * np.where(a <= h, a * k, a + h * (k - 1.0))


def convert(src_dir, ours, kname, length):
    js, binc = glb_io.read_glb(os.path.join(src_dir, kname + ".glb"))
    tex = np.array(Image.open(os.path.join(src_dir, "Textures", "colormap.png")).convert("RGB"))
    th, tw = tex.shape[:2]
    nodes = glb_io.nodes_with_meshes(js, binc)
    wheels_in = [n for n in nodes if n["name"].startswith("wheel-") and n["name"] != "wheel-back"]
    body_parts = [n for n in nodes if n not in wheels_in]
    # Kenney schaut nach +Z: um 180° um Y drehen (x, z → −x, −z)
    def rot(p): return p * np.array([-1.0, 1.0, -1.0])
    centers = []
    for w in wheels_in:
        pts = np.vstack([p["pos"] for p in w["parts"]])
        centers.append(rot((pts.min(axis=0) + pts.max(axis=0)) / 2))
    centers = np.array(centers)
    ax = np.abs(centers[:, 2])
    h = max(0.12, float(ax.min()) - 0.38)
    allv = np.vstack([p["pos"] for n in body_parts for p in n["parts"]])
    lo = float(allv[:, 2].max() - allv[:, 2].min())
    k = 1.0 + (length / S - lo) / (2.0 * h)
    half = lo / 2.0

    surfaces = {key: ([], [], []) for key in MATS}   # pos, nrm, idx (mit Versatz)
    counts = {key: 0 for key in MATS}
    area = {key: 0.0 for key in MATS}
    for n in body_parts:
        for p in n["parts"]:
            pos, nrm, uv, idx = p["pos"], p["nrm"], p["uv"], p["idx"]
            for t in idx:
                v = pos[t]
                cen = v.mean(axis=0)
                u = uv[t].mean(axis=0)
                col = tex[min(th - 1, max(0, int(u[1] * th))), min(tw - 1, max(0, int(u[0] * tw)))]
                key = classify(col, cen[2], half)       # vor dem Drehen: vorn = +Z
                area[key] += float(np.linalg.norm(np.cross(v[1] - v[0], v[2] - v[0])) / 2)
                P, Nn, I = surfaces[key]
                base = counts[key]
                P.append(v); Nn.append(nrm[t]); I.append(np.array([base, base + 1, base + 2])); counts[key] += 3
    def finish(key):
        P, Nn, I = surfaces[key]
        if not P:
            return {"pos": np.zeros((0, 3)), "nrm": np.zeros((0, 3)), "idx": np.zeros(0, dtype=np.int64), "material": MATS[key]}
        pos = rot(np.vstack(P)); nrm = rot(np.vstack(Nn)); idx = np.vstack(I)
        pos[:, 2] = warp_z(pos[:, 2], h, k)
        pos *= S
        return {"pos": pos, "nrm": nrm, "idx": idx.reshape(-1), "material": MATS[key]}
    body = [finish(key) for key in MATS]
    kids = [{"name": "Body", "surfaces": body}]
    wheel_surfs = []
    for w, c in zip(wheels_in, centers):
        pts_all, nrm_all, idx_all, off = [], [], [], 0
        for p in w["parts"]:
            pts_all.append(rot(p["pos"])); nrm_all.append(rot(p["nrm"])); idx_all.append((p["idx"] + off).reshape(-1)); off += len(p["pos"])
        pos = np.vstack(pts_all) - c
        pos *= S
        c2 = c.copy(); c2[2] = float(warp_z(np.array([c[2]]), h, k)[0]); c2 *= S
        side = "l" if c[0] < 0 else "r"
        fr = "f" if c[2] < 0 else "r"
        surf = {"pos": pos, "nrm": np.vstack(nrm_all), "idx": np.concatenate(idx_all), "material": MATS["trim"]}
        kids.append({"name": f"Wheel_{fr}{side}", "translation": c2, "surfaces": [surf]})
        wp = pos + c2
        wheel_surfs.append({"pos": wp, "nrm": surf["nrm"], "idx": surf["idx"], "material": MATS["trim"]})
    kids.append({"name": "Far", "surfaces": body + wheel_surfs})
    outdir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "vehicles", "kenney")
    os.makedirs(outdir, exist_ok=True)
    glb_io.write_glb(os.path.join(outdir, ours + ".glb"), ours, kids)
    tot = sum(area.values()) or 1
    print(f"{ours:10s} <- {kname:18s} k={k:4.2f} Länge {length}  Flächen " + " ".join(f"{a}={v / tot * 100:.0f}%" for a, v in area.items()))


if __name__ == "__main__":
    src = sys.argv[1]
    for ours, (kname, length) in CARS.items():
        convert(src, ours, kname, length)
