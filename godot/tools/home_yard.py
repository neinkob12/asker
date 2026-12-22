"""Hinterhof und Haus der Spielerwohnung in der Elsaßstraße (Auftrag 56, Strang `wohnung`).

Zwischen zwei Häusern der Straße wird eine Baulücke mit Tor frei, dahinter liegt ein geschlossener Hof, links im Hof das Haus mit der
Wohnung. Dieses Modul sagt build_world.py nur, was an der Karte anders ist; Tor, Mauer, Türen und Räume baut im Spiel das System `home`
(scripts/home/) aus dem Abschnitt `home` in data/placement.json.

Lokale Maße: Ursprung an der Hofecke des Hauses (Ende der Straßenseite), x am Haus entlang vom Tor weg, w in das Haus hinein (links, wenn
man vom Tor kommt). Im Spiel ist die lokale z-Achse = -w: der Hof liegt bei z > 0, das Haus bei z < 0.

Damit der Rest der Karte Stück für Stück gleich bleibt, rechnet build_world.py mit allen Häusern weiter (gleiche Würfe, gleiche Nummern)
und lässt erst am Ende weg, was hier steht.
"""
from __future__ import annotations

import math

from shapely.geometry import Point, Polygon

ORIGIN = (-179.8, -96.5)            # Hofecke des Hauses (Daten: Ost, Nord)
FAR = (-170.7, -81.9)               # anderes Ende seiner Hofwand
_LEN = math.hypot(FAR[0] - ORIGIN[0], FAR[1] - ORIGIN[1])
AX = ((FAR[0] - ORIGIN[0]) / _LEN, (FAR[1] - ORIGIN[1]) / _LEN)      # x: am Haus entlang
AW = (-AX[1], AX[0])                                                  # w: ins Haus hinein

REMOVED = [(-181.9, -108.4), (-174.0, -93.0)]    # je ein Punkt in den Häusern, die der Baulücke und dem Hof weichen
HOUSE = (-178.0, -86.0)                            # Punkt im Haus mit der Wohnung
FLAT_X = 9.30                                      # so weit (x) reicht der ausgehöhlte Teil im Erdgeschoss
FLAT_W = 5.0                                       # so tief (w)
FLOOR_TOP = 3.9                                    # Oberkante des Erdgeschosses: darüber bleibt das Haus wie vorher
# Öffnungen in der Hofwand: (x von, x bis, unten, oben). Müssen zu HomeBalance (scripts/home/home_balance.gd) passen; das System liest sie
# aus placement["home"]["openings"].
OPENINGS = {
    "house_door": (1.10, 2.15, 0.14, 2.30),
    "bath_window": (3.15, 3.65, 1.75, 2.30),
    "window_a": (5.20, 6.35, 1.05, 2.50),
    "window_b": (7.15, 8.30, 1.05, 2.50),
}
GATE_X = -16.62                                    # Achse des Tors (x), kurz hinter der Straßenflucht
GATE = (1.85, 6.95)                                # lichte Öffnung des Tors (z von, z bis)
LOT = (0.0, 8.82)                                  # Breite der Baulücke (z)
DRIVE_HALF = 2.7                                   # halbe Breite der Bordsteinabsenkung


def to_data(x: float, w: float) -> tuple[float, float]:
    return (ORIGIN[0] + AX[0] * x + AW[0] * w, ORIGIN[1] + AX[1] * x + AW[1] * w)


def to_local(px: float, py: float) -> tuple[float, float]:
    dx, dy = px - ORIGIN[0], py - ORIGIN[1]
    return dx * AX[0] + dy * AX[1], dx * AW[0] + dy * AW[1]


def is_removed(part) -> bool:
    return any(part.contains(Point(p)) for p in REMOVED)


def is_house(part) -> bool:
    return part.contains(Point(HOUSE))


def flat_poly() -> Polygon:
    return Polygon([to_data(-0.3, -0.3), to_data(FLAT_X, -0.3), to_data(FLAT_X, FLAT_W), to_data(-0.3, FLAT_W)])


def footprint(part, ring: list) -> list:
    """Grundriss für die Kollision und die Karte: leer für entfernte Häuser, ohne den ausgehöhlten Teil beim Haus mit der Wohnung."""
    if is_removed(part):
        return []
    if is_house(part):
        rest = part.difference(flat_poly())
        if rest.geom_type != "Polygon":
            rest = max(rest.geoms, key=lambda g: g.area)
        return [round(float(c), 2) for xy in list(rest.exterior.coords)[:-1] for c in xy]
    return ring


def wall_pieces(p, q, ln: float) -> list | None:
    """Hofwand des Hauses im Erdgeschoss: Stücke (t0, t1, h0, h1) entlang p→q um die Öffnungen herum. None: eine andere Wand.
    Das letzte Stück ist der Rest der Wand über dem Erdgeschoss."""
    a, b = to_local(*p), to_local(*q)
    if abs(a[1]) > 0.1 or abs(b[1]) > 0.1 or ln < 12.0:
        return None
    sign = 1.0 if b[0] > a[0] else -1.0
    out = []

    def piece(x0, x1, h0, h1):
        if x1 - x0 > 0.01 and h1 - h0 > 0.01:
            t0, t1 = sorted(((x0 - a[0]) * sign, (x1 - a[0]) * sign))
            out.append((t0, t1, h0, h1))
    x = 0.0
    for x0, x1, h0, h1 in sorted(OPENINGS.values()):
        piece(x, x0, 0.0, FLOOR_TOP)
        piece(x0, x1, 0.0, h0)
        piece(x0, x1, h1, FLOOR_TOP)
        x = x1
    piece(x, FLAT_X, 0.0, FLOOR_TOP)
    return out


def _cleared(px: float, py: float) -> bool:
    """In der Baulücke samt Streifen davor (Einfahrt) oder im Hof der entfernten Häuser?"""
    x, w = to_local(px, py)
    z = -w
    if -21.5 < x < -16.0 and LOT[0] + 0.25 < z < LOT[1] - 0.25:
        return True
    return -16.9 < x < -5.4 and -0.2 < z < LOT[1] + 0.2 or -5.4 < x < 22.0 and -0.2 < z < 9.1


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
    items = placement["shopfront"]["items"]
    placement["shopfront"]["items"] = [e for e in items if not _cleared(e[1], e[2])]
    n["shopfront"] = len(items) - len(placement["shopfront"]["items"])
    placement["home"] = {
        "x": ORIGIN[0], "y": ORIGIN[1], "ax": [round(AX[0], 5), round(AX[1], 5)], "flat": [FLAT_X, FLAT_W], "floor_top": FLOOR_TOP,
        "openings": {k: list(v) for k, v in OPENINGS.items()}, "gate_x": GATE_X, "gate": list(GATE), "lot": list(LOT)}
    return n


def driveway(road_line) -> tuple:
    """Eintrag für die Bordsteinabsenkung vor dem Tor: Fahrbahnmitte, Richtung quer zum Tor hin, halbe Fahrbahnbreite folgt in build_world."""
    mid = to_data(GATE_X, -(GATE[0] + GATE[1]) / 2)
    hit = road_line.interpolate(road_line.project(Point(mid)))
    dx, dy = mid[0] - hit.x, mid[1] - hit.y
    ln = math.hypot(dx, dy)
    return hit.x, hit.y, dx / ln, dy / ln
