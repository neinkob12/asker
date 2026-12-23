"""Hinterhof und Haus der Spielerwohnung in der Elsaßstraße (Auftrag 56, Strang `wohnung`).

Vorderhaus mit Laden und Tor, Durchfahrt, langer Ziegelhof, hinten links der Eingang und im Querhaus die Wohnung (Runde 3: nach einem Video
des Spielers; die Grundrisse der Kartendaten passen dazu). Dieses Modul sagt build_world.py nur, was an der Karte anders ist: Der Block selbst
ist ein eigenes Modell (build_home_block.py), Tor, Türen und Räume baut im Spiel das System `home` (scripts/home/) aus dem Abschnitt `home`
in data/placement.json.

Lokale Maße: Ursprung an der linken vorderen Ecke des Hofs, x am Haus entlang vom Tor weg, w in das Haus hinein (links, wenn
man vom Tor kommt). Im Spiel ist die lokale z-Achse = -w: der Hof liegt bei z > 0, das Haus bei z < 0.

Damit der Rest der Karte Stück für Stück gleich bleibt, rechnet build_world.py mit allen Häusern weiter (gleiche Würfe, gleiche Nummern)
und lässt erst am Ende weg, was hier steht.
"""
from __future__ import annotations

import math

from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

ORIGIN = (-179.8, -96.5)            # Hofecke des Hauses (Daten: Ost, Nord)
FAR = (-170.7, -81.9)               # anderes Ende seiner Hofwand
_LEN = math.hypot(FAR[0] - ORIGIN[0], FAR[1] - ORIGIN[1])
AX = ((FAR[0] - ORIGIN[0]) / _LEN, (FAR[1] - ORIGIN[1]) / _LEN)      # x: am Haus entlang
AW = (-AX[1], AX[0])                                                  # w: ins Haus hinein

# Der ganze Häuserblock um den Hof kommt nicht aus build_world.py, sondern als eigenes Modell (build_home_block.py, Runde 3, nach einem
# Video des Spielers): je ein Punkt (lokal x, z) in jedem Hausteil. Name -> Punkt.
BLOCK = {
    "vorderhaus": (-11.0, 4.0),         # Haus an der Straße mit Laden und Durchfahrt zum Hof
    "hof": (18.0, 7.0),                 # überbauter Hof der Kartendaten: hier frei
    "hof_links": (10.0, 3.0),           # dasselbe entlang des langen Hauses: auch frei
    "lang_a": (12.0, -8.0),             # langes Ziegelhaus links am Hof ...
    "lang_b": (19.4, -8.0),             # ... und sein Ende mit dem Treppenhaus
    "quer": (25.0, -8.0),               # Querhaus hinten, im Erdgeschoss die Wohnung
    "rechts": (9.0, 16.0),              # Ziegelhaus rechts
    "garagen": (18.5, 11.5),            # Garagen rechts hinten
    "ende": (30.0, 9.0),                # Garage und Brandmauer am Ende des Hofs
}
FRONT_X = -17.0                         # Straßenflucht des Vorderhauses
BACK_X = -5.6                           # seine Rückwand am Hof
YARD_X = 21.05                          # Wand am Ende des Hofs (Querhaus und Garage)
WING_X = 22.84                          # ... und die der Küche: dazwischen die Schräge mit dem Fenster des Zimmers
WING = ((21.225, 0.0), (22.84, 1.615))  # diese Schräge (x, z) von der Hausecke bis zur Küchenwand
YARD_Z = 13.9                           # rechte Hofwand
PASSAGE = (5.35, 8.25)                  # Durchfahrt (z von, z bis)
HALL = (17.35, 20.95, -6.0)             # Treppenhaus: x von, x bis, Rückwand z
FLAT = (21.05, 26.3, -4.2, 6.6)         # Wohnung im Erdgeschoss: x von, x bis, z von, z bis
GARAGE = (21.05, 27.0, 5.5, 13.9)       # Garage am Ende: offene Bucht rechts
OPENINGS = {                            # x bzw. z von, bis, unten, oben (das Spiel liest sie aus placement["home"]["openings"])
    "house_door": (18.75, 20.25, 0.14, 2.85),     # Hofwand z = 0
    "room": (0.454, 1.554, 1.0, 3.0),             # Schräge des Zimmers, entlang ihrer Innenseite (HomeBuilder.slant_frame)
    "kitchen": (26.65, 28.05, 1.05, 2.95),        # Küche, in den Maßen der Wohnung (HomeBalance.FLAT): im Hof z 2,65 bis 4,05 an x = WING_X
}
GATE_X = -16.85                                    # Achse des Tors (x), kurz hinter der Straßenflucht
GATE = (5.4, 8.2)                                  # lichte Öffnung des Tors (z von, z bis)
LOT = (0.0, 13.9)                                  # Hof (z von, z bis)
DRIVE_HALF = 1.9                                   # halbe Breite der Bordsteinabsenkung


def to_data(x: float, w: float) -> tuple[float, float]:
    return (ORIGIN[0] + AX[0] * x + AW[0] * w, ORIGIN[1] + AX[1] * x + AW[1] * w)


def to_local(px: float, py: float) -> tuple[float, float]:
    dx, dy = px - ORIGIN[0], py - ORIGIN[1]
    return dx * AX[0] + dy * AX[1], dx * AW[0] + dy * AW[1]


def block_name(part) -> str:
    """Welcher Teil des eigenen Blocks ist das ("" = keiner)?"""
    return next((k for k, (x, z) in BLOCK.items() if part.contains(Point(to_data(x, -z)))), "")


def is_removed(part) -> bool:
    """Hausteile, die build_world.py und build_facades.py nicht zeichnen (sie stehen in build_home_block.py)."""
    return block_name(part) != ""


def _rect(x0, x1, z0, z1) -> Polygon:
    return Polygon([to_data(x0, -z0), to_data(x1, -z0), to_data(x1, -z1), to_data(x0, -z1)])


def footprint(part, ring: list) -> list:
    """Grundriss für Kollision und Karte: der eigene Block ohne Durchfahrt, Hof, Treppenhaus, Wohnung und offene Garage."""
    name = block_name(part)
    if name == "":
        return ring
    if name in ("hof", "hof_links"):
        return []
    if name == "vorderhaus":
        keep = _rect(FRONT_X, BACK_X, 0.0, PASSAGE[0])
    else:
        keep = part.difference(unary_union([
            _rect(-5.0, YARD_X, -0.05, YARD_Z), _rect(HALL[0], HALL[1] + 0.4, HALL[2], 0.5), _rect(FLAT[0] - 0.4, FLAT[1] + 0.6, FLAT[2], FLAT[3]),
            _rect(GARAGE[0] - 1.0, GARAGE[1], GARAGE[2] - 0.2, GARAGE[3])]))
        if name == "garagen":
            keep = _rect(16.3, YARD_X, 10.3, YARD_Z)
    if keep.geom_type != "Polygon":
        keep = max(keep.geoms, key=lambda g: g.area)
    return [round(float(c), 2) for xy in list(keep.exterior.coords)[:-1] for c in xy]


def _cleared(px: float, py: float) -> bool:
    """Vor dem Tor (Einfahrt) oder im Hof, in der Durchfahrt und in der Wohnung?"""
    x, w = to_local(px, py)
    z = -w
    if -21.5 < x < -16.0 and GATE[0] - 0.9 < z < GATE[1] + 0.9:
        return True
    return -16.9 < x < 28.4 and -0.2 < z < LOT[1] or 17.0 < x < 31.6 and -6.0 < z < 0.5


def _own_front(px: float, py: float) -> bool:
    """Am Vorderhaus selbst (Türen, Fassadenteile und Tafeln des alten Hauses)?"""
    x, w = to_local(px, py)
    return -18.6 < x < -5.0 and 0.05 < -w < 8.75


def clear(placement: dict) -> dict:
    """Räumt Einfahrt und Hof und legt den Abschnitt `home` an. Reihenfolge und Werte aller übrigen Einträge bleiben."""
    n = {}

    def keep(key, xy):
        old = placement[key]
        placement[key] = [e for e in old if not _cleared(*xy(e))]
        n[key] = len(old) - len(placement[key])
    for key in ("props", "trees", "cars", "shop_slots"):
        keep(key, lambda e: (e["x"], e["y"]))
    for key in ("tufts", "bushes", "doors"):
        keep(key, lambda e: (e[0], e[1]))
    keep("facade", lambda e: (e[1], -e[3]))
    for key, xy in (("doors", lambda e: (e[0], e[1])), ("facade", lambda e: (e[1], -e[3]))):
        placement[key] = [e for e in placement[key] if not _own_front(*xy(e))]
    items = placement["shopfront"]["items"]
    placement["shopfront"]["items"] = [e for e in items if not _cleared(e[1], e[2]) and not _own_front(e[1], e[2])]
    n["shopfront"] = len(items) - len(placement["shopfront"]["items"])
    placement["home"] = {
        "x": ORIGIN[0], "y": ORIGIN[1], "ax": [round(AX[0], 5), round(AX[1], 5)], "flat": list(FLAT), "hall": list(HALL), "garage": list(GARAGE),
        "openings": {k: list(v) for k, v in OPENINGS.items()}, "gate_x": GATE_X, "gate": list(GATE), "lot": list(LOT)}
    return n


def driveway(road_line) -> tuple:
    """Eintrag für die Bordsteinabsenkung vor dem Tor: Fahrbahnmitte, Richtung quer zum Tor hin, halbe Fahrbahnbreite folgt in build_world."""
    mid = to_data(GATE_X, -(GATE[0] + GATE[1]) / 2)
    hit = road_line.interpolate(road_line.project(Point(mid)))
    dx, dy = mid[0] - hit.x, mid[1] - hit.y
    ln = math.hypot(dx, dy)
    return hit.x, hit.y, dx / ln, dy / ln
