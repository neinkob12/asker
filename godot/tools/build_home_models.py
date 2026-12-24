"""Baut die Einrichtung der eigenen Wohnung (Auftrag 67, docs/wohnung.md): assets/home/<quelle>.glb, .json, .jpg. Danach
`godot --headless --path godot --import`. Baukasten ist shopkit.py, dieselben Oberflächen wie in den Läden. Gleiche Eingabe, gleiche Dateien.

  python3 tools/build_home_models.py [zimmer|kueche|bau]        ohne Angabe alle drei
"""
import importlib
import os
import sys

import shopkit

OUT = os.path.join(shopkit.HERE, "..", "assets", "home")
SOURCES = {"zimmer": ["home_zimmer"], "kueche": ["home_kueche", "home_bad"], "bau": ["home_bau"]}
FIELDS = {"zimmer": 4, "kueche": 4, "bau": 4}
BUILDERS = []


class Job:
    """Verweis auf einen Bauer: Der Prozess-Pool kann nur Namen verschicken, keine Lambdas."""

    def __init__(self, k):
        self.k = k

    def __call__(self):
        return BUILDERS[self.k]()


def load(src):
    """(Sammelbild, Bauer) einer Quelle. Jedes Modul hat `cells(sheet)` und die Liste `BUILD`."""
    sheet = shopkit.Sheet(FIELDS[src])
    build = []
    for m in SOURCES[src]:
        if not os.path.exists(os.path.join(shopkit.HERE, m + ".py")):
            continue
        mod = importlib.import_module(m)
        mod.cells(sheet)
        build += mod.BUILD
    return sheet, build


def main():
    for src in sys.argv[1:] or SOURCES:
        sheet, build = load(src)
        if build:
            BUILDERS[:] = build
            shopkit.write_all(src, [Job(k) for k in range(len(build))], sheet, out=OUT)


if __name__ == "__main__":
    main()
