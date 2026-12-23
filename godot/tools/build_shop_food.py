#!/usr/bin/env python3
"""Alle Modelle für Essen und Trinken und die gemeinsamen Dinge der Läden (Auftrag 64, docs/laeden-innen.md).

  python3 godot/tools/build_shop_food.py            -> assets/shops/essen.glb, essen.json, essen.jpg (fest, gleiche Eingabe = gleiche Datei)
  danach: godot --headless --path godot --import

Braucht numpy, pillow, shapely, mapbox_earcut, trimesh, embreex, fonttools, brotli. Die Formen stehen in den Teilen `shopfood_*.py`:
jeder hat `cells(sheet)` (Bilder malen) und die Liste BUILD (Funktionen, die ein `Shop` oder mehrere zurückgeben).
"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shopkit import Sheet, write_all  # noqa: E402

PARTS = ["shopfood_base", "shopfood_goods", "shopfood_cool", "shopfood_doener", "shopfood_kitchen", "shopfood_bakery", "shopfood_bar", "shopfood_market"]


def main():
    sheet = Sheet(16)
    build = []
    here = os.path.dirname(os.path.abspath(__file__))
    for name in PARTS:
        if os.path.exists(os.path.join(here, name + ".py")):
            m = importlib.import_module(name)
            m.cells(sheet)
            build += m.BUILD
    write_all("essen", build, sheet)


if __name__ == "__main__":
    main()
