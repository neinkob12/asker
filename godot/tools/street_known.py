"""Bekanntes statt Regeln für die Straßen (Auftrag 66, docs/strassenfotos.md): liest tools/kiez/<name>-strassen.json (street_facts.py).

  parking(road)   {1: rechts, -1: links} in Zeichenrichtung der Straße im Spiel: "bucht", "fahrbahn", "nein" oder None (nicht kartiert)
  bike(road)      {1: …, -1: …}: True, wo ein Radstreifen auf der Fahrbahn markiert ist
  things(kind)    Lage der kartierten Dinge ("laterne", "papierkorb", "bank", "buegel", "automat", "litfass", "briefkasten", "poller")

Straßen, die schon nach Fotos und Plänen des Spielers gebaut sind (KEEP), bleiben, wie sie sind.
"""
from __future__ import annotations

import functools
import json
import math
from pathlib import Path

KIEZ = Path(__file__).resolve().parent / "kiez"
NAME = "suedstadt"
KEEP = ("Severinstraße", "Chlodwigplatz")
KIND = {"no": "nein", "street_side": "bucht", "separate": "bucht", "lane": "fahrbahn", "yes": "fahrbahn", "half_on_kerb": "fahrbahn", "on_kerb": "fahrbahn"}
BAY_ROOM = 5.2          # Bucht 2,1 m und 2,9 m Gehweg dahinter (street_dress.py)
NEAR = 6.0              # so weit darf ein kartierter Abschnitt neben der Linie liegen


@functools.lru_cache(maxsize=None)
def _book():
    path = KIEZ / f"{NAME}-strassen.json"
    return dict(json.loads(path.read_text(encoding="utf-8"))["strassen"]) if path.exists() else {}


def _at(line, d):
    for (ax, ay), (bx, by) in zip(line, line[1:]):
        ln = math.hypot(bx - ax, by - ay)
        if d <= ln and ln > 0:
            return ax + (bx - ax) * d / ln, ay + (by - ay) * d / ln, (bx - ax) / ln, (by - ay) / ln
        d -= ln
    return None


def _nearest(parts, x, y, ux, uy):
    """(Abschnitt, gleiche Richtung?) am nächsten zur Stelle, nur wenn er etwa parallel liegt."""
    best = (NEAR, None, True)
    for part in parts:
        for (ax, ay), (bx, by) in zip(part["linie"], part["linie"][1:]):
            ln = math.hypot(bx - ax, by - ay)
            if ln < 0.01:
                continue
            vx, vy = (bx - ax) / ln, (by - ay) / ln
            along = vx * ux + vy * uy
            t = min(max((x - ax) * vx + (y - ay) * vy, 0.0), ln)
            d = math.hypot(x - ax - vx * t, y - ay - vy * t)
            if d < best[0] and abs(along) > 0.85:
                best = (d, part, along > 0)
    return best[1], best[2]


@functools.lru_cache(maxsize=None)
def _sides(name, line):
    """Je Seite gezählt, was entlang der Linie alle 4 m kartiert ist: ({Parken: Meter}, Meter Radstreifen, Meter gesamt)."""
    street = _book().get(name)
    pts = list(zip(line[0::2], line[1::2]))
    out = {1: ({}, 0.0), -1: ({}, 0.0)}
    total = sum(math.dist(p, q) for p, q in zip(pts, pts[1:]))
    if street is None or name in KEEP:
        return out, total
    step = min(4.0, total / 2)
    d = step / 2
    while d < total and step > 0:
        here = _at(pts, d)
        d += step
        if here is None:
            break
        part, same = _nearest(street["abschnitte"], *here)
        if part is None:
            continue
        for side in (1, -1):
            e = part.get("rechts" if (side > 0) == same else "links") or {}
            count, lane = out[side]
            kind = KIND.get(e.get("parken"))
            if kind:
                count[kind] = count.get(kind, 0.0) + step
            out[side] = (count, lane + (step if e.get("rad") == "lane" else 0.0))
    return out, total


def parking(road):
    sides, total = _sides(road.get("name"), tuple(road["line"]))
    out = {}
    for side, (count, _) in sides.items():
        kind = max(count, key=count.get) if count else None
        out[side] = kind if kind and count[kind] > 0.5 * total else None
    return out


def bike(road):
    sides, total = _sides(road.get("name"), tuple(road["line"]))
    return {side: lane > 0.6 * total for side, (_, lane) in sides.items()}


@functools.lru_cache(maxsize=1)
def _houses():
    from kiez_data import load_kiez
    from shapely.geometry import Polygon
    from shapely.strtree import STRtree
    return STRtree([Polygon(list(zip(b["ring"][0::2], b["ring"][1::2]))) for b in load_kiez()["buildings"] if len(b["ring"]) >= 8])


@functools.lru_cache(maxsize=None)
def _bay_fits(line, width, side):
    """Ist neben der Fahrbahn Platz für Bucht und Gehweg dahinter? Gemessen bis zur Hauswand, alle 5 m."""
    from shapely.geometry import Point
    pts = list(zip(line[0::2], line[1::2]))
    total = sum(math.dist(p, q) for p, q in zip(pts, pts[1:]))
    good = count = 0
    d = 2.0
    while d < total:
        here = _at(pts, d)
        d += 5.0
        if here is None:
            break
        x, y, ux, uy = here
        off = side * (width / 2 + BAY_ROOM)
        count += 1
        good += not len(_houses().query(Point(x + uy * off, y - ux * off), predicate="intersects"))
    return good > 0.5 * count


def lane_sides(road, both, one):
    """Seiten (+1 rechts, -1 links), auf denen auf der Fahrbahn geparkt wird. `both`/`one`: Die Breite reicht für beide bzw. eine Seite.
    Eine kartierte Bucht, für die der Gehweg der Spielwelt zu schmal ist, wird zum Parken am Fahrbahnrand: Autos stehen dort ja wirklich."""
    known = parking(road)
    for side in (1, -1):
        if known[side] == "bucht" and not _bay_fits(tuple(road["line"]), road["width"], side):
            known[side] = "fahrbahn"
    free = [s for s in (1, -1) if known[s] in (None, "fahrbahn")]
    if both:
        return free
    if one:
        free.sort(key=lambda s: known[s] != "fahrbahn")            # wo es kartiert ist, zuerst; sonst rechts
        return free[:1]
    return []


def things(kind):
    return [(p[0], p[1], p[2] if len(p) > 2 else None, name) for name, s in _book().items() if name not in KEEP for p in s["dinge"].get(kind, [])]
