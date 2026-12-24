"""Klamottenhaufen und verstreute Kleider (Auftrag 67): Jedes Teil ist ausgeschnitten und gefallen (home_zimmer_stoff.falle)."""
from functools import partial

from home_zimmer_stoff import Hoehenfeld, falle, hoodie, jeans, shirt, stueck
from shopkit import Shop, seed

SCHWARZ, WEISS, ROT, BLAU, GRAU = "#222225", "#dbd8d0", "#a8262a", "#27375e", "#4e5054"
ART = {"shirt": (shirt, "stoff_fein"), "hoodie": (hoodie, "strick"), "jeans": (jeans, "jeans")}


def _legen(p, liste, key, streu):
    h, rng = Hoehenfeld(), seed(key)
    for k, (art, c) in enumerate(liste):
        form, mat = ART[art]
        a, r = rng.uniform(0, 6.28), rng.uniform(0.2, 1) * streu
        import math
        teil = falle(p, "%s%d" % (key, k), form(), "%s%d" % (key, k), h, (r * math.cos(a), r * math.sin(a)), float(rng.uniform(0, 6.28)), step=0.044, knauf=0.42 if streu > 0.02 else 0.30 if streu else 0.6)
        stueck(p, mat, teil, c)


def haufen():
    p = Shop("wz_kleiderhaufen", ao=0.14)
    p.wear = 0.0
    _legen(p, [("jeans", BLAU), ("shirt", WEISS), ("hoodie", GRAU), ("shirt", ROT), ("shirt", SCHWARZ), ("jeans", SCHWARZ), ("shirt", WEISS)], "haufen", 0.12)
    return p


def einzeln(name, liste, streu=0.0):
    p = Shop(name, ao=0.10)
    p.wear = 0.0
    _legen(p, liste, name, streu)
    return p


BUILD = [haufen, partial(einzeln, "wz_shirt_paar", [("shirt", ROT), ("shirt", WEISS)], 0.05), partial(einzeln, "wz_shirt_schwarz", [("shirt", SCHWARZ)], 0.01)]
