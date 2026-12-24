"""Baut die Modelle der Dienstleister und kleinen Läden (Auftrag 67, docs/laeden-grundriss.md): Schmuck, Reisen, Kosmetik, Foto, Schuhe, Spielwaren,
Schlüssel, Hotel, Kino, Post, Trödel, Geschenke. Ergebnis: assets/shops/dienste.glb, dienste.json, dienste.jpg.
Danach `godot --headless --path godot --import`. Gleiche Eingabe, gleiche Dateien.

  python3 tools/build_shop_dienste.py            alles
"""
import importlib
import os

import shopkit
import shopretail_kit  # noqa: F401  (Flächen mit Spuren)
from shopdienste_base import make_sheet

MODULES = [m for m in ["shopdienste_schmuck", "shopdienste_buero", "shopdienste_pflege", "shopdienste_werk", "shopdienste_spiel", "shopdienste_troedel"]
           if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), m + ".py"))]
BUILDERS = []


class Job:
    """Verweis auf einen Bauer: Der Prozess-Pool kann nur Namen verschicken, keine Lambdas."""

    def __init__(self, k):
        self.k = k

    def __call__(self):
        return BUILDERS[self.k]()


def main():
    for m in MODULES:
        BUILDERS.extend(importlib.import_module(m).BUILD)
    sheet = make_sheet()
    imp = os.path.join(shopkit.OUT, "dienste.jpg.import")
    rows = -(-len(sheet.pages) // shopkit.COLS)
    if os.path.exists(imp) and f"slices/vertical={rows}\n" not in open(imp).read():
        os.remove(imp)                                   # andere Zahl an Feldern: Import neu anlegen
    sheet.pack = lambda: None                            # das Bild ist schon gepackt
    shopkit.write_all("dienste", [Job(k) for k in range(len(BUILDERS))], sheet)


if __name__ == "__main__":
    main()
