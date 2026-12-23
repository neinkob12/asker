"""Baut alle Dinge der Läden „Handel und Dienste“ und die Tafeln, Stühle, Tische, Regale für alle (Auftrag 64, docs/laeden-innen.md):
assets/shops/handel.glb, handel.json, handel.jpg. Danach `godot --headless --path godot --import`. Gleiche Eingabe, gleiche Dateien.

  python3 tools/build_shop_retail.py            alles
"""
import importlib
import os

import numpy as np

import shopkit
from shopretail_kit import make_sheet

MODULES = ["shopretail_base", "shopretail_buch", "shopretail_pflege", "shopretail_amt", "shopretail_mode", "shopretail_dienst", "shopretail_technik", "shopretail_garten"]


BUILDERS = []


class Job:
    """Verweis auf einen Bauer: Der Prozess-Pool kann nur Namen verschicken, keine Lambdas."""

    def __init__(self, k):
        self.k = k

    def __call__(self):
        return BUILDERS[self.k]()


def sparsam():
    """Farben, Normalen, Bildlagen und Punkte auf sinnvolle Stufen runden: Das Modell sieht gleich aus, die Datei packt git viel kleiner."""
    voll = shopkit.Primitive

    def rund(mat, pos, idx, nrm, col, uv, uv2):
        r = lambda a, n: np.round(np.asarray(a, np.float64) * n) / n
        return voll(mat, r(pos, 8192), idx, r(nrm, 64), r(col, 256), r(uv, 8192), uv2)

    shopkit.Primitive = rund


def main():
    sparsam()
    builders = BUILDERS
    for m in MODULES:
        if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), m + ".py")):
            builders += importlib.import_module(m).ALL
    sheet = make_sheet()
    imp = os.path.join(shopkit.OUT, "handel.jpg.import")
    rows = -(-len(sheet.pages) // shopkit.COLS)
    if os.path.exists(imp) and f"slices/vertical={rows}\n" not in open(imp).read():
        os.remove(imp)                                   # andere Zahl an Feldern: Import neu anlegen
    # das Bild ist schon gepackt; write_all packt sonst ein zweites Mal
    sheet.pack = lambda: None
    shopkit.write_all("handel", [Job(k) for k in range(len(builders))], sheet)


if __name__ == "__main__":
    main()
