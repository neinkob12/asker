"""Bekanntes statt Erfundenes (Auftrag 66, docs/strassenfotos.md): trägt die Steckbriefe aus tools/kiez/<name>-haeuser.json in die Hauspläne ein.

`build_facades.py` ruft `apply` nach dem Planen der Häuser und vor dem Entwerfen auf. Gemessen sind Traufe, First und Dachform, gesehen sind Farbe,
Material, Achsen und Einzelteile. Was nicht bekannt ist, würfelt weiter facade_plan.py. Der alte Stand der Häuser (buildings.glb) bleibt unverändert.
"""
from __future__ import annotations

import json
import math
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from houses import CHURCH
from shapely.geometry import Point
from shapely.strtree import STRtree

import home_yard

KIEZ = Path(__file__).resolve().parent / "kiez"
# Nur diese Straßen nach Steckbrief bauen (für eine Probe). None: die ganze Karte.
STREETS = None
FH_MIN, FH_MAX = 2.5, 4.25           # so hoch darf ein Obergeschoss sein; sonst stimmt die Zahl der Geschosse nicht
GH_MIN = 3.86                        # die Ladenfronten reichen bis 3,72 m
RIDGE_MIN = 1.0


def load(name="suedstadt"):
    path = KIEZ / f"{name}-haeuser.json"
    return json.loads(path.read_text(encoding="utf-8"))["haeuser"] if path.exists() else []


def roof_tone(c):
    """Aus der Farbe im Luftbild (Mittagssonne im Juli) die Eigenfarbe des Dachs."""
    from facade_plan import _hex, srgb
    c = srgb(_hex(c))
    grey = c.mean()
    return (grey + (c - grey) * 0.85) * (0.6 if grey > 0.1 else 0.72)


def ring_with(pts, h):
    """Außenring mit Zusatzpunkten dort, wo die Dachfläche knickt."""
    import build_world as bw
    for tfun in getattr(h, "folds", [h.tval] if h.use_gable else []):
        pts = bw.insert_crossings(pts, tfun)
    return pts


def roofs(name="suedstadt"):
    path = KIEZ / f"{name}-daecher.json"
    return json.loads(path.read_text(encoding="utf-8"))["daecher"] if path.exists() else []


def _front(part, ring, fronts):
    """(p, q, Normale nach außen) der längsten Straßenwand und ob das Haus an eine zweite, anders gerichtete Straße grenzt."""
    import build_world as bw
    walls = []
    for k in fronts or range(len(ring)):                # Hofhaus: die längste Wand gibt die Richtung vor
        p, q = ring[k], ring[(k + 1) % len(ring)]
        walls.append((math.dist(p, q), p, q, bw.wall_normal(part, p, q, math.dist(p, q))))
    walls.sort(key=lambda w: -w[0])
    main = walls[0]
    corner = bool(fronts) and sum(w[0] for w in walls if w[3][0] * main[3][0] + w[3][1] * main[3][1] < 0.8) > 3.0
    return main, corner


def adapt(h, facts, cover):
    """Kopie des Hausplans mit den bekannten Maßen. Rückgabe (Plan, {Wand: Ladenfronten}) mit neu gezählten Wänden."""
    val = {k: v[0] for k, v in facts.items() if isinstance(v, list) and k not in ("adresse", "strasse")}
    val["geraten"] = facts.get("bau", [0, ""])[1] == "geschätzt"      # nach den Nachbarn eingerichtet: Erker und Balkone würfelt weiter das Haus
    raw = list(h.part.exterior.coords)[:-1]
    old = ring_with(raw, h)
    main, corner = _front(h.part, old, h.fronts)
    n = SimpleNamespace(**h.__dict__)
    n.known = val
    if "dachfarbe" in val and not hasattr(h, "deckung"):
        from facade_plan import _hex, srgb
        n.roof_rgb = srgb(_hex(val["dachfarbe"]))
    eave = val.get("traufe")
    if eave is None:
        return n, cover
    floors = val.get("geschosse", h.floors)
    while floors > 2 and (eave - GH_MIN - 0.2) / (floors - 1) < FH_MIN:
        floors -= 1                                     # das Dachgeschoss war mitgezählt
    while floors > 1 and (eave - 4.6) / (floors - 1) > FH_MAX:
        floors += 1
    if floors > 1 and eave < GH_MIN + FH_MIN + 0.2 or eave < 4.6:
        floors, eave = 1, max(eave, GH_MIN + 0.1 if cover else 2.6)
    n.floors, n.known_eave = floors, eave
    rise = val.get("first", eave) - eave
    roof = val.get("dach", "flat")
    out = np.array(main[3])
    n.use_gable, n.mansard, n.rise, n.folds = False, None, 0.0, []
    n.top_flat = eave + 0.3
    if (floors >= 2 or not h.fronts) and not h.kiosk and rise > RIDGE_MIN and roof != "flat":
        depth = max(np.dot(np.array(main[1]) - np.array(p), out) for p in raw)
        if roof == "giebel":
            axis, half = np.array([-out[1], out[0]]), None
            ts = [float(np.dot(np.array(p), axis)) for p in (main[1], main[2])]
            half = abs(ts[0] - ts[1]) / 2
            nrm, centre = axis, (np.array(main[1]) + np.array(main[2])) / 2
        elif roof == "mansard" or corner:
            for inset in (1.4, 1.0, 0.7):
                inner = h.part.buffer(-inset, join_style="mitre")
                if inner.geom_type == "Polygon" and inner.area > 15.0 and not h.part.interiors and not inner.interiors:
                    n.mansard, n.mansard_inset, n.mansard_rise = inner, inset, min(max(rise, 1.8), 3.6)
                    n.top_flat = eave + 0.05
                    break
            half = 0.0
        else:
            pitch = math.radians(min(max(val.get("neigung", 40), 12), 58))
            half = min(max(rise / math.tan(pitch), 2.4), max(depth, 3.0))
            nrm, centre = -out, np.array(main[1]) - out * half
        if half > 1.8:
            nrm, centre = np.array(nrm), np.array(centre)
            n.use_gable, n.rise, n.half_w, n.nrm, n.centre = True, rise, half, nrm, centre
            n.d = np.array([-nrm[1], nrm[0]])
            n.long_e = n.d * math.dist(main[1], main[2])
            n.tval = lambda p, shift=0.0: float((p[0] - centre[0]) * nrm[0] + (p[1] - centre[1]) * nrm[1]) - shift
            n.roof_h = lambda p: rise * max(0.0, 1.0 - abs(n.tval(p)) / half)
            n.folds = [n.tval]
            for shift in (-half, half):                 # nur, wo das Haus wirklich ein Stück über die Dachfläche hinausragt
                if any(n.tval(p, shift) * shift > abs(shift) * 0.5 for p in raw):
                    n.folds.append(lambda p, s=shift: n.tval(p, s))
    # Wände neu zählen: Welcher alten Wand gehört die neue?
    new = ring_with(raw, n)
    fronts, shops = {}, {}
    for k in range(len(new)):
        p, q = new[k], new[(k + 1) % len(new)]
        ln = math.dist(p, q)
        if ln < 0.05:
            continue
        cuts, best = [], 0.0
        for j in range(len(old)):                       # eine neue Wand kann mehrere alte überdecken (und umgekehrt)
            a, b = old[j], old[(j + 1) % len(old)]
            la = math.dist(a, b)
            if la < 0.05:
                continue
            u = ((b[0] - a[0]) / la, (b[1] - a[1]) / la)
            if (q[0] - p[0]) / ln * u[0] + (q[1] - p[1]) / ln * u[1] < 0.99 or abs((p[0] - a[0]) * u[1] - (p[1] - a[1]) * u[0]) > 0.01:
                continue
            off = (p[0] - a[0]) * u[0] + (p[1] - a[1]) * u[1]
            share = min(la, off + ln) - max(0.0, off)
            if share < 0.02:
                continue
            if j in h.fronts and share > best:
                fronts[k], best = h.fronts[j], share
            cuts += [(max(0.0, s - off), min(ln, e - off)) for s, e in cover.get(j, [])]
        cuts = sorted(c for c in cuts if c[1] - c[0] > 0.02)
        merged = []
        for c in cuts:                                  # an der alten Nahtstelle wieder zusammenfügen
            if merged and c[0] - merged[-1][1] < 0.05:
                merged[-1] = (merged[-1][0], max(merged[-1][1], c[1]))
            else:
                merged.append(c)
        if merged:
            shops[k] = merged
    n.fronts = fronts
    return n, shops


def apply(houses, plans, cover, numbers, streets=STREETS, name="suedstadt"):
    """Ersetzt in `plans` und `cover` die Häuser, für die es einen Steckbrief gibt. Rückgabe: Nummern der geänderten Häuser."""
    book = load(name)
    if not book:
        return []
    top = roofs(name)
    top_tree = STRtree([Point(b["x"], b["y"]) for b in top])
    tree = STRtree([Point(b["x"], b["y"]) for b in book])
    done = []
    by_house = {}
    for (k, wall), spans in cover.items():
        by_house.setdefault(k, {})[wall] = spans
    for k in numbers:
        h = plans[k]
        if h.style == CHURCH or home_yard.is_removed(h.part):
            continue
        if streets is not None and not set(streets) & set(h.fronts.values()):
            continue
        c = h.part.representative_point()
        for i in top_tree.query(c, "dwithin", 0.3) if top else ():      # Dachfarben aus dem Luftbild, auch für Hofhäuser
            h.roof_rgb, h.deckung = roof_tone(top[i]["farbe"]), top[i]["deckung"]
            h.roof_flat = roof_tone(top[i].get("flach", top[i]["farbe"]))
        if h.kiosk:
            continue
        hit = [book[i] for i in tree.query(c, "dwithin", 0.3)]
        if not hit:
            continue
        own = by_house.get(k, {})
        plans[k], shops = adapt(h, hit[0], own)
        for wall in own:
            del cover[(k, wall)]
        for wall, spans in shops.items():
            cover[(k, wall)] = spans
        done.append(k)
    return done


__all__ = ["apply", "ring_with", "load", "STREETS"]
