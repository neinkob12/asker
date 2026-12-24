#!/usr/bin/env python3
"""Baut die Dienstwagen (assets/vehicles/muellwagen|kehrmaschine|koffer|abschlepper.glb) und die Teile des Stadtbetriebs (Auftrag 69).

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_betrieb.py [wagen|teile|<name> …] [--ziel=<Ordner>] [--pruefen]
  --pruefen   sucht in Wagen und Teilen lose Stücke, die in der Luft hängen (Regeln aus `check_shop_joints.py`)

Wagen: `betrieb_wagen.py`. Bewegliche Teile und Kleinteile: `betrieb_teile.py` nach assets/betrieb/betrieb.glb, je Teil ein Knoten mit dem
Drehpunkt als Ursprung; die Orte dazu (Wagenkoordinaten, Winkel, Griffe, Standplätze) nach data/betrieb_points.json. Danach `--import`.
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from build_cars import OUT, assemble  # noqa: E402


def main(argv):
    names = [a for a in argv if not a.startswith("--")]
    folder = next((Path(a[7:]) for a in argv if a.startswith("--ziel=")), None)
    check = "--pruefen" in argv
    from betrieb_wagen import WAGONS
    for name, cls in WAGONS.items():
        if names and "wagen" not in names and name not in names:
            continue
        near = cls(1)
        assemble(name, near, cls(0), cls.SPEC, folder or OUT)
        if check:
            from build_rescue import joints
            near.name = name
            joints([near])
    if not names or "teile" in names:
        from betrieb_teile import write
        write(folder, check)


if __name__ == "__main__":
    main(sys.argv[1:])
