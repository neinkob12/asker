#!/usr/bin/env python3
"""Exportiert Fahrrad und E-Roller aus den Daten des Browser-Spiels als GLB mit beweglichen Teilen.

ÜBERHOLT: `build_two_wheelers.py` baut die Datei seitdem neu und feiner. Dieses Skript schreibt nur noch mit `--alt`, sonst überschriebe es sie.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/export_two_wheelers.py
Ausgabe: godot/assets/vehicles/two_wheelers.glb mit den Wurzeln `bike` und `escooter`, je mit den Knoten
  Frame      Rahmen (fest); beim E-Roller heißen die Knoten WheelF2, WheelR2, Fork2, Frame2 (Godot macht doppelte Namen eindeutig)
  WheelF     Vorderrad (Ursprung in der Radmitte, dreht um X)
  WheelR     Hinterrad
  Fork       Gabel mit Lenker (Ursprung am Lenkkopf, dreht um die Lenkachse), Vorderrad hängt nicht daran (siehe Skript)
  Crank      Kurbel mit Pedalen (nur Fahrrad, Ursprung an der Tretlagerachse, dreht um X)
Vorn liegt bei -Z, y nach oben (wie die Autos). Die Räder bekommen als Kind der Gabel ihren Platz in Spielcode (`two_wheeler.gd`).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import export_models as em  # noqa: E402
from glb import Node, Writer  # noqa: E402

em.CAR_COLORS["bike"] = (0.13, 0.34, 0.5)
em.CAR_COLORS["escooter"] = (0.86, 0.86, 0.84)


def parts(raw_parts, kinds, name, shift=(0, 0, 0)):
    """Teile eines Modells, um `shift` (Browser-Koordinaten) verschoben."""
    return em.merge([em.part_primitive(p, kinds, name, offset=tuple(-s for s in shift)) for p in raw_parts])


def build(name, raw, kinds):
    root = Node(name)
    root.add(Node("Frame", parts(raw["lods"]["near"], kinds, name)))
    for wheel in raw["wheels"]:
        centre = (wheel["x"], wheel["y"], wheel["z"])
        prims = parts(raw["wheelParts"]["near"].get(wheel["id"], []), kinds, name)
        node_name = "WheelF" if wheel["id"] == "front" else "WheelR"
        root.add(Node(node_name, prims, translation=em.to_godot([centre])[0]))
    pivot = raw["steer"]["pivot"]
    axis = raw["steer"]["axis"]
    root.add(Node("Fork", parts(raw["forkParts"]["near"], kinds, name, shift=pivot), translation=em.to_godot([pivot])[0]))
    if raw.get("crankParts"):
        c = raw["crank"]
        centre = (c["x"], c["y"], c["z"])
        # Die Teile der Kurbel liegen schon relativ zur Tretlagerachse (wie die der Räder zur Radmitte): nicht verschieben
        root.add(Node("Crank", parts(raw["crankParts"]["near"], kinds, name), translation=em.to_godot([centre])[0]))
    info = {
        "length": raw["length"], "wheelbase": raw["wheelbase"], "wheel_radius": raw["wheelRadius"],
        "pivot": em.to_godot([pivot])[0].tolist(), "axis": em.to_godot([axis])[0].tolist(),
    }
    return root, info


def main():
    if "--alt" not in sys.argv:
        sys.exit("Überholt: tools/build_two_wheelers.py benutzen (oder --alt für die alte Fassung).")
    vehicles = json.load(open(em.DATA / "vehicles.json"))
    kinds = vehicles["kinds"]
    roots, infos = [], {}
    for name in ("bike", "escooter"):
        root, info = build(name, vehicles["models"][name], kinds)
        roots.append(root)
        infos[name] = info
    out = em.OUT / "vehicles" / "two_wheelers.glb"
    size = Writer().write(out, roots)
    print(f"  {out.name}: {size / 1024:.0f} KB")
    print(json.dumps(infos))


if __name__ == "__main__":
    main()
