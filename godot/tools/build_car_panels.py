#!/usr/bin/env python3
"""Wo Türen, Haube und Klappe eines Autos sitzen (Auftrag 67, docs/details-autos.md): liest dieselben Maße, aus denen `build_cars.py` die Fugen
zeichnet, und schreibt sie nach `data/car_panels.json`. Danach nach jeder Änderung an `car_specs.py` laufen lassen (und nach `build_cars.py`).

    python3 tools/build_car_panels.py

Je Modell (Meter, vorn −Z, rechte Seite; die linke ist gespiegelt):
  doors  [{"front": [[z, y] …], "back": [[z, y] …], "low": y, "slide": bool,
          "window": [z unten, z oben] Ende der Scheibe}], Fugen von unten nach oben; erste = vorn
  belt   Höhe der Kante unter den Fenstern je Ende [[z, y] …]
  hood   {"rim": [[x, z] …] von der Mitte vorn bis zum Scharnier, "front": Vorderkante fein, "y": Höhe der Vorderkante, "hinge": [y, z]}
  back   {"kind": "lid" | "hatch" | "doors", "rim": [[x, z] …] (nur lid), "face": [[x, y] …] Umriss am Heck, "low": y, "hinge": [y, z]}
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import Car  # noqa: E402
from car_kit import lerp  # noqa: E402
from car_specs import SPECS  # noqa: E402

OUT = Path(__file__).resolve().parent.parent / "data" / "car_panels.json"
R_LIP = 1


def r3(v):
    return [round(float(q), 3) for q in v]


def panels(c):
    s = c.s
    out = {"doors": []}
    seams = s["seams"]
    low_v = c.v_row(1 + 0.14)
    lines = []
    for z0, z1, r0, r1 in seams:
        pts = []
        for t in np.linspace(0, 1, 6):
            p = c.shell(c.s_z(lerp(z0, z1, t)), min(c.v_row(lerp(r0, r1, t)), c.v_top))
            pts.append(r3((p[2], p[1])))
        lines.append(pts)
    zmid = (seams[0][0] + seams[1][0]) / 2
    low = float(c.shell(c.s_z(zmid), low_v)[1])
    h = s.get("handles", [])
    for i in range(len(lines) - 1):
        slide = i == 1 and len(h) > 1 and h[1] < seams[1][0] + 0.3
        near = [p for p in s.get("pillars", ()) if abs((p[0] + p[1]) / 2 - seams[i + 1][1]) < 0.3]
        win = r3(near[0][:2]) if near else [lines[i + 1][-1][0]] * 2
        out["doors"].append({"window": win, "front": lines[i], "back": lines[i + 1], "low": round(low, 3), "slide": bool(slide)})
    out["belt"] = [r3((z, c.top_edge(z))) for z in np.linspace(c.z_cowl, c.z_tail, 7)]
    f = s["face"].get("hood", 0.62)
    if f and hasattr(c, "_hood_s"):
        s1 = c.s_front * f
        rim = [c.edge(u, w) for u, w in ((0.0, 0.35), (s1 * 0.6, 0.35), (s1, 0.6), (s1 * 1.06, 1.0))]
        rim = [np.maximum(p, (0, -9, -9)) for p in rim]
        y = min(p[1] for p in rim)
        uw = [(0.0, 0.35), (s1 * 0.6, 0.35), (s1, 0.6), (s1 * 1.06, 1.0)]
        front = [c.edge(lerp(a[0], b[0], t), lerp(a[1], b[1], t)) for a, b in zip(uw, uw[1:]) for t in np.linspace(0, 1, 7)[:-1]] + [c.edge(*uw[-1])]
        rim += [np.array(p) for p in [(q[0], 0, q[1]) for q in c._deck_seams([])[0][1:]]]
        out["hood"] = {"rim": [r3((p[0], p[2])) for p in rim], "front": [r3((max(p[0], 0), p[2])) for p in front], "y": round(float(y), 3), "hinge": r3((c.deck_y(0.4, c.z_cowl), c.z_cowl))}
    face = []
    for poly in s["back"].get("lines", []):
        for u, v in c.qr(poly, True):
            p = c.shell(u, min(v, c.v_top))
            face.append(r3((max(p[0], 0), p[1])))
    b = {"face": face, "low": min((p[1] for p in face), default=0.5)}
    if s.get("rear_doors"):
        b["kind"] = "doors"
        b["hinge"] = r3((0.0, c.rear_z))
    elif s.get("hatch") or c.rear_z - c.z_tail <= 0.2:
        b["kind"] = "hatch"
        top = s["roof"][-2]
        b["hinge"] = r3((top[1], top[0]))
    else:
        b["kind"] = "lid"
        lid = c._deck_seams([])[-1]
        b["rim"] = [r3(p) for p in lid]
        b["hinge"] = r3((c.deck_y(0.3, lid[0][1]), lid[0][1]))
    out["back"] = b
    return out


def main():
    data = {}
    for name in SPECS:
        data[name] = panels(Car(name, SPECS[name], 1).build())
        print(name, data[name]["back"]["kind"], len(data[name]["doors"]), "hood" in data[name])
    OUT.write_text(json.dumps(data, separators=(",", ":")) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
