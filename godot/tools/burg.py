"""Severinstorburg: Grundriss aus den Daten gegen das, was scripts/gate.gd baut.

Das Tor (gate.gd) deckt nur einen Teil des Grundrisses der Daten ab (Torbau, Flankentürme, ein Mauerflügel). Der Rest
des Grundrisses war früher begehbar: man lief in die Burg. Hier wird der Rest berechnet:

  block   Grundriss der Daten vereinigt mit allem, was das Tor baut (nichts davon ist begehbar, außer der Durchfahrt)
  fill    Rest des Grundrisses, den das Tor nicht deckt: gate.gd baut daraus einen Mauerblock mit Kollision
  arch    die Durchfahrt (4,4 m breit, quer durch den Torbau): bleibt offen und begehbar

Alles in Daten-Koordinaten (x nach Osten, y nach Norden). Die Lage des Tors: Mitte (x, y), Drehung angle_deg um die
Hochachse in Godot (z = -y_daten); lokale Achse x quer zur Durchfahrt, z entlang.
"""
from __future__ import annotations

import math

from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

ARCH_WIDTH = 4.4
ARCH_REACH = 9.0        # die Durchfahrt wird so weit nach beiden Seiten freigehalten (der Grundriss der Daten ragt davor weiter vor als das Tor)
FILL_HEIGHT = 7.0       # Höhe des Mauerblocks (Mauerflügel: 6,4 m)
MIN_PIECE = 0.05        # auch kleine Reste füllen, sonst bleiben Nischen, in die man hineinlaufen kann


def local_to_data(gate: dict, lx: float, lz: float) -> tuple[float, float]:
    th = math.radians(gate["angle_deg"])
    c, s = math.cos(th), math.sin(th)
    return gate["x"] + lx * c + lz * s, gate["y"] + lx * s - lz * c


def _rect(gate: dict, cx: float, cz: float, w: float, d: float, rot_deg: float = 0.0) -> Polygon:
    r = math.radians(rot_deg)
    cr, sr = math.cos(r), math.sin(r)
    pts = []
    for ax, az in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)):
        pts.append(local_to_data(gate, cx + ax * cr + az * sr, cz - ax * sr + az * cr))
    return Polygon(pts)


def burg_geometry(gate: dict, footprint: Polygon) -> dict:
    w, d = gate["width"], gate["depth"]
    wing = gate["wing"]
    solids = [_rect(gate, 0, 0, w, d), _rect(gate, wing["x"], wing["z"], wing["length"], wing["depth"], wing["rot_deg"])]
    solids += [Point(*local_to_data(gate, sx * (w / 2 + 0.4), d / 2 - 0.3)).buffer(2.7, 20) for sx in (-1, 1)]
    gate_solid = unary_union(solids)
    arch = _rect(gate, 0, 0, ARCH_WIDTH, 2 * ARCH_REACH)
    fill = footprint.difference(gate_solid.buffer(0.02)).difference(arch)
    pieces = [g for g in (fill.geoms if hasattr(fill, "geoms") else [fill]) if g.area >= MIN_PIECE]
    block = unary_union([footprint, gate_solid])
    return {"block": block, "arch": arch, "fill": pieces, "gate_solid": gate_solid}
