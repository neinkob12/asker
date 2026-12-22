"""Räder der Fahrzeuge (`build_cars.py`, `build_teamvan.py`, `build_firetruck.py`): Reifen mit Profil und Flankenlinie, Felge je Modell anders.

`wheel(mesh, mats, spec, side, center, detail)`: Nabe in `center`, `side` +1 rechts (außen +X), −1 links. Aus `spec` zählen `radius`, `tire`,
`sidewall`, `rim_color`, `lip_color`, `caliper` und `rim` (siehe `RIMS`). Der Radius ist genau `radius` (die Physik misst ihn am Modell).
"""
from __future__ import annotations

import math

import numpy as np

from car_kit import facing, plain_box, revolve, rot_x

RUBBER = (0.016, 0.016, 0.017)
RUBBER_TREAD = (0.011, 0.011, 0.012)
RUBBER_LINE = (0.045, 0.045, 0.047)
BLACK = (0.006, 0.006, 0.007)
DARK = (0.022, 0.024, 0.027)
SILVER = (0.62, 0.64, 0.67)

# Felgen: n Speichen, je Speiche ein oder zwei Arme (`split` = Winkel dazwischen am Rand), Breite an Nabe und Rand (m), `dish` = wie tief
# die Nabe gegen den Rand liegt (m), `twist` = Winkel, um den die Speiche schräg läuft, `nuts` Zahl der Radmuttern, `cover` = Radkappe
RIMS = {
    "fuenf": {"n": 5, "split": 0.0, "w": (0.034, 0.030), "dish": 0.030, "twist": 0.0, "nuts": 5},
    "doppel": {"n": 5, "split": 0.36, "w": (0.020, 0.015), "dish": 0.035, "twist": 0.0, "nuts": 5},
    "ypsilon": {"n": 5, "split": 0.62, "w": (0.022, 0.014), "dish": 0.045, "twist": 0.0, "nuts": 5, "fork": 0.45},
    "viele": {"n": 13, "split": 0.0, "w": (0.011, 0.010), "dish": 0.030, "twist": 0.0, "nuts": 5},
    "turbine": {"n": 9, "split": 0.0, "w": (0.015, 0.022), "dish": 0.028, "twist": 0.30, "nuts": 5},
    "sechs": {"n": 6, "split": 0.0, "w": (0.036, 0.040), "dish": 0.022, "twist": 0.0, "nuts": 6},
    "stern": {"n": 7, "split": 0.0, "w": (0.026, 0.018), "dish": 0.034, "twist": 0.10, "nuts": 5},
    "stahl": {"n": 8, "split": 0.0, "w": (0.030, 0.052), "dish": 0.012, "twist": 0.0, "nuts": 5},
}


def wheel(mesh, mats, spec, side, center=(0, 0, 0), detail=1):
    r, w = spec["radius"], spec["tire"]
    rim = r - spec.get("sidewall", 0.085)
    col = spec.get("rim_color", SILVER)
    lip = spec.get("lip_color", col)
    c = np.asarray(center, np.float64)

    def rev(m, prof, color, seg, angle=42, inward=False):
        mesh.tris(mats[m], revolve(prof, seg, "x", c, side, inward=inward), color, angle)

    if not detail:
        seg = 8
        rev("plastic", [(w * 0.5, rim), (w * 0.5, r), (-w * 0.5, r)], RUBBER, seg, inward=True)
        rev("metal", [(w * 0.49, 0.0), (w * 0.505, rim)], tuple(v * 0.7 for v in col), seg, inward=True)
        return

    seg = 24
    # Reifen von außen nach innen: Wulst, Flanke mit Linie, Schulter, Lauffläche mit zwei Rillen, Innenflanke
    prof = [(w * 0.455, rim - 0.004), (w * 0.49, rim + (r - rim) * 0.30), (w * 0.5, rim + (r - rim) * 0.52), (w * 0.485, r - (r - rim) * 0.20), (w * 0.41, r),
            (w * 0.20, r), (w * 0.17, r - 0.009), (w * 0.14, r), (-w * 0.14, r), (-w * 0.17, r - 0.009), (-w * 0.20, r), (-w * 0.41, r),
            (-w * 0.5, r - (r - rim) * 0.4), (-w * 0.455, rim - 0.004)]
    t = np.asarray(revolve(prof, seg, "x", c, side, inward=True))
    # Farbe je Dreieck: Flankenlinie, Profilblöcke an der Schulter (jedes zweite Feld dunkler), Rillen schwarz
    bands = len(prof) - 1
    per = len(t) // bands
    color = np.empty((len(t), 3, 3))
    for b in range(bands):
        for k in range(per):
            v = RUBBER
            if b == 1:
                v = RUBBER_LINE
            elif b in (3, 11):
                v = RUBBER if (k // 2) % 2 else BLACK
            elif b in (5, 6, 8, 9):
                v = BLACK
            elif 4 <= b <= 10:
                v = RUBBER_TREAD
            color[b * per + k] = v
    mesh.tris(mats["plastic"], t, color, 42)
    # Felge: Horn, Bett, Rückwand, Bremsscheibe
    rev("metal", [(w * 0.455, rim - 0.004), (w * 0.47, rim - 0.008), (w * 0.44, rim * 0.93)], lip, seg, inward=False)
    rev("plastic", [(w * 0.44, rim * 0.93), (-w * 0.12, rim * 0.86)], DARK, 14)
    rev("plastic", [(-w * 0.12, rim * 0.86), (-w * 0.12, 0.0)], BLACK, 14)
    disc = rim * 0.70
    rev("metal", [(w * 0.03, disc), (w * 0.03, rim * 0.30)], (0.30, 0.30, 0.31), 14)
    rev("metal", [(w * 0.03, disc), (-w * 0.03, disc)], (0.16, 0.16, 0.17), 14, inward=True)
    # Bremssattel hinter der Achse (Vorderrad) oder davor: immer oben hinten, fest am Rad gezeichnet wäre falsch, deshalb klein und dunkel
    cal = spec.get("caliper", (0.10, 0.10, 0.11))
    for a in ((0.5,) if cal else ()):
        q = np.array([side * w * 0.10, math.sin(a) * disc * 0.86, math.cos(a) * disc * 0.86])
        mesh.tris(mats["plastic"], plain_box(c + q, (w * 0.16, disc * 0.30, disc * 0.52), rot_x(-a)), cal, 30)
    # Speichen
    st = RIMS[spec.get("rim", "fuenf")]
    n, split = st["n"], st["split"]
    wi, wo = st["w"]
    k_r = rim / 0.26                                       # Breiten gelten für eine 26-cm-Felge
    wi, wo = wi * k_r, wo * k_r
    x_rim, x_hub = w * 0.445, w * 0.445 - st["dish"]
    back = 0.030
    out_r, hub_r = rim * 0.945, rim * 0.17
    face, flank = [], []

    def at(x, rad, a):
        return c + np.array([side * x, math.sin(a) * rad, math.cos(a) * rad])

    for k in range(n):
        base = 2 * math.pi * k / n
        for o in ((-split / 2, split / 2) if split else (0.0,)):
            fork = st.get("fork", 0.0)
            stations = []
            for f in (0.0, 0.5, 1.0):
                rad = hub_r + (out_r - hub_r) * f
                if fork:
                    ang = base + o * max(0.0, f - fork * 0.5) / (1 - fork * 0.5)
                else:
                    ang = base + o * (0.35 + 0.65 * f) + st["twist"] * f
                x = x_hub + (x_rim - x_hub) * f * f + 0.006 * math.sin(math.pi * f)
                hw = wi + (wo - wi) * f
                ta = np.array([0, math.cos(ang), -math.sin(ang)])
                p = at(x, rad, ang)
                b = np.array([-side * back, 0, 0])
                stations.append((p - ta * hw, p + ta * hw, p - ta * hw * 1.35 + b, p + ta * hw * 1.35 + b, ta))
            for a, b in zip(stations, stations[1:]):
                face += facing([[a[0], a[1], b[1]], [a[0], b[1], b[0]]], (side, 0, 0))
                flank += facing([[a[0], b[0], b[2]], [a[0], b[2], a[2]]], -a[4])
                flank += facing([[a[1], b[1], b[3]], [a[1], b[3], a[3]]], a[4])
    mesh.tris(mats["metal"], face, col, 42)
    mesh.tris(mats["metal"], flank, tuple(v * 0.5 for v in col), 42)
    # Nabe mit Kappe und Radmuttern
    rev("metal", [(x_hub - 0.02, rim * 0.235), (x_hub + 0.004, rim * 0.215), (x_hub + 0.004, rim * 0.09)], col, 12, 35, True)
    rev("metal", [(x_hub + 0.004, rim * 0.09), (x_hub + 0.012, rim * 0.075), (x_hub + 0.014, 0.0)], tuple(v * 0.45 for v in col), 10, 35, True)
    for k in range(st["nuts"]):
        a = 2 * math.pi * (k + 0.5) / st["nuts"]
        p = at(x_hub + 0.012, rim * 0.155, a)
        ring = [at(x_hub + 0.004, 0, 0) - c + p - np.array([side * (x_hub + 0.012), 0, 0]) + np.array([side * 0.0, math.sin(b) * 0.009, math.cos(b) * 0.009])
                for b in (0.0, math.tau / 4, math.tau / 2, 3 * math.tau / 4)]
        tip = p
        mesh.tris(mats["plastic"], facing([[ring[i], ring[(i + 1) % 4], tip] for i in range(4)], (side, 0, 0)), DARK, 0)
