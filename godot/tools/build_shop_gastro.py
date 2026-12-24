#!/usr/bin/env python3
"""Modelle für Restaurants, Bars, Clubs, Eisdielen, Feinkost, Metzger, Wein, Tee und Shisha (docs/laeden-grundriss.md, docs/laeden-innen.md).

  python3 godot/tools/build_shop_gastro.py            -> assets/shops/gastro.glb, gastro.json, gastro.jpg (fest, gleiche Eingabe = gleiche Datei)
  danach: godot --headless --path godot --import, dann python3 godot/tools/check_shop_joints.py gastro

Braucht dasselbe wie build_shop_food.py. Die Formen stehen in `shopgastro_*.py`: jeder Teil hat `cells(sheet)` (Bilder malen) und die Liste BUILD.
"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shopkit import Sheet, write_all  # noqa: E402

PARTS = ["shopgastro_base", "shopgastro_theke", "shopgastro_nacht"]
FIELDS = 9


def main():
    sheet = Sheet(FIELDS)
    build = []
    for name in PARTS:
        m = importlib.import_module(name)
        m.cells(sheet)
        build += m.BUILD
    write_all("gastro", build, sheet)


if __name__ == "__main__":
    main()
