"""Einrichtung des Zimmers der eigenen Wohnung (Auftrag 67, docs/wohnung.md): sammelt die Teile, gebaut mit build_home_models.py zimmer.

  home_zimmer_bett.py     Bett mit Decke und Kissen          home_zimmer_schrank.py  Schrankwand, Kommode, Spiegel, Klappstühle, Tritt
  home_zimmer_tisch.py    Schreibtisch, Rechner, Drehstuhl   home_zimmer_klein.py    Regal, Kiste, Schuhe, Rucksack, Lampe, Steckdosen
  home_zimmer_wand.py     Vorhänge, Heizkörper, Fensterbank  home_zimmer_kleider.py  Klamottenhaufen (Stoffrechnung: home_zimmer_stoff.py)
"""
import importlib
import os

TEILE = ["bett", "tisch", "schrank", "wand", "klein", "kleider"]
MODULE = [importlib.import_module("home_zimmer_" + t) for t in TEILE if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "home_zimmer_%s.py" % t))]
BUILD = [fn for m in MODULE for fn in m.BUILD]


def cells(s):
    for m in MODULE:
        if hasattr(m, "cells"):
            m.cells(s)
