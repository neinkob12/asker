"""Läden an die echten Straßenfronten (Auftrag 56, Teil 2): Welcher Laden der Soll-Liste steht an welcher Wand, wie breit, wo ist die Tür.

Eingabe sind die Straßenwände aus build_world.py (erster Durchgang über die Häuser) und `docs/recherche/laeden-soll.json` mit Hausnummer und
Lage. Zuerst zählt die Adresse: das Haus, in dem der Adresspunkt liegt, und dort die Wand an der genannten Straße. Nur wenn das Haus keine
passende Front hat, gilt die nächste (`REACH`). Höfe kommen nicht vor, weil `walls` nur Straßenwände enthält.

`plan(houses, walls, eaves)` gibt [(Laden je Front), {Wandschlüssel: [(t0, t1)]}] zurück. Eine Front ist ein Eintrag für placement["shop_slots"]:
  key     Schlüssel in data/shop_fronts.json (und Kennung des Ladens in shops.json)
  c, n    Mitte der Front an der Wand und Richtung nach draußen (Daten-Koordinaten, x Ost, y Nord), w = Breite
  yaw     Drehung in Godot
  x, y    Tür auf der Vorderseite der Front, door_x = ihre Lage in Laden-Koordinaten
  corner  "l"/"r": Hier läuft der Laden über Eck; side = true ist die zweite Seite eines Eckladens (ohne Tür; turn 2 = das abgeschrägte Stück danach)
  b       Nummer des Hausteils, street = Straße, dist = Abstand der Tür vom Adresspunkt, home = im Haus der Adresse
"""
from __future__ import annotations

import json
import math
from pathlib import Path

from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

from houses import _plain
from shop_fronts import DEPTH, layout, load_fronts

REACH = 24.0          # so weit darf eine Front vom Adresspunkt weg sein (m)
MIN_W = 3.2           # schmaler ist kein Laden
MAX_W = 20.0
BEVEL = 6.0           # kürzere Wandstücke an einer Ecke gelten als abgeschrägt
FILL = 2.6            # bleibt an der Wand weniger übrig, wachsen die Läden bis zum Ende
MAX_STRETCH = 1.7
SIDE_MAX = 9.0        # zweite Seite eines Eckladens höchstens so breit
EAVE_MIN = 4.3        # die Front ist 3,95 m hoch: niedrigere Häuser (Hütten) bekommen keine
WRONG_STREET = 11.0   # falsche Straße, im eigenen Haus (Eckhaus) nur halb so schlimm
WRONG_HOUSE = 8.0
DOORS_APART = 3.0     # um eine Hausecke herum liegen zwei Türen mindestens so weit auseinander, sonst kreuzen sich die Räume dahinter
# Von Hand nach den Fotos: Punkt vor der richtigen Front, wo ein Eckhaus mehrere hat (Daten-Koordinaten).
HINT = {"chlodwigplatz-5-pizzeria": (-26.6, -112.1), "chlodwigplatz-28-kneipe": (3.5, 11.7), "severinstr-2-feinkost": (-22.2, 51.2),
        "chlodwigplatz-2-pizzeria": (18.1, -126.8)}
# Breite Läden, deren Front in den Daten zu schmal steht (m).
WIDE = {"chlodwigplatz-20-drogerie": 16.1, "karolingerring-4-kaufhaus": 18.0}
SURE = {"gesichert": 0, "gut": 1, "mittel": 2, "geraten": 3}


class Chain:
    """Gerade Straßenfront eines Hauses: ein oder mehrere Wandstücke hintereinander."""

    def __init__(self, key, a, b, street, part):
        self.part, self.street, self.a, self.b = part, street, a, b
        self.members = [(key, 0.0, math.dist(a, b))]
        self.items = []

    @property
    def length(self):
        return math.dist(self.a, self.b)

    @property
    def d(self):
        ln = self.length
        return (self.b[0] - self.a[0]) / ln, (self.b[1] - self.a[1]) / ln

    def takes(self, key, a, b, part):
        if part != self.part or math.dist(self.b, a) > 0.05:
            return False
        dx, dy = self.d
        off = (b[0] - self.a[0]) * -dy + (b[1] - self.a[1]) * dx
        if abs(off) > 0.12 or (b[0] - a[0]) * dx + (b[1] - a[1]) * dy < 0:
            return False
        start = self.length
        self.b = b
        self.members.append((key, start, math.dist(a, b)))
        return True


def chains_of(walls) -> list[Chain]:
    """walls: [((Hausteil, k), p, q, Straße, Hausteil)] in der Reihenfolge der Ecken; p → q läuft von außen gesehen nach rechts."""
    out: list[Chain] = []
    for key, a, b, street, part in walls:
        if out and out[-1].takes(key, a, b, part):
            if not out[-1].street:
                out[-1].street = street
            continue
        out.append(Chain(key, a, b, street, part))
    # Fängt der Ring mitten in einer Front an, gehören letztes und erstes Stück zusammen.
    by_part: dict = {}
    for c in out:
        by_part.setdefault(c.part, []).append(c)
    for cs in by_part.values():
        if len(cs) > 1 and math.dist(cs[-1].b, cs[0].a) < 0.05:
            last, first = cs[-1], cs[0]
            trial = Chain(last.members[0][0], last.a, last.b, last.street, last.part)
            if trial.takes(first.members[0][0], first.a, first.b, first.part):
                base = last.length
                last.b = first.b
                last.members += [(k, base + s, ln) for k, s, ln in first.members]
                first.members = []
    return [c for c in out if c.members]


def _capacity(c: Chain) -> int:
    return int((c.length + 0.05) // MIN_W)


def _assign(houses, chains, eaves, specs) -> list:
    """Jeder Laden an die billigste Front mit Platz; die sichersten und die am Platz zuerst. Gibt die Läden ohne Front zurück."""
    lines = [LineString([c.a, c.b]) for c in chains]
    tree = STRtree(lines)
    left = []
    todo = [t for t in houses.targets if t["art"] and t["schluessel"] in specs]
    todo.sort(key=lambda t: (_plain(t["strasse"]) != "chlodwigplatz", not t["von_hand"], SURE[t["sicherheit"]], t["schluessel"] not in HINT, t["schluessel"]))
    for t in todo:
        p = Point(*HINT.get(t["schluessel"], t["lage"]))
        home, want = houses.part_at(t["lage"]), _plain(t["strasse"])
        best = None
        for k in tree.query(p.buffer(REACH)):
            c = chains[k]
            if len(c.items) >= _capacity(c) or eaves[c.part] < EAVE_MIN:
                continue
            dist = lines[k].distance(p)
            if dist > REACH:
                continue
            right = _plain(c.street) == want or (want == "chlodwigplatz" and c.street == "")
            cost = dist + (0.0 if right or t["schluessel"] in HINT else WRONG_STREET * (0.5 if c.part == home else 1.0)) + (0.0 if c.part == home else WRONG_HOUSE) - min(c.length, 12.0) * 0.25
            cost += 3.0 * len(c.items) if c.part != home else 0.0
            if best is None or cost < best[0]:
                best = (cost, k, c.part == home, right)
        if best is None:
            left.append(t)
            continue
        chains[best[1]].items.append({"t": t, "at": lines[best[1]].project(p), "home": best[2], "right": best[3]})
    return left


def _spread(c: Chain) -> None:
    """Verteilt die Läden einer Front nebeneinander: Reihenfolge nach Hausnummer (Lage), Breite nach der Liste."""
    c.items.sort(key=lambda i: (round(i["at"], 1), i["t"]["folge"]))
    want = [max(MIN_W, min(MAX_W, WIDE.get(i["t"]["schluessel"]) or i["t"].get("front_m") or 6.0)) for i in c.items]
    ln, total = c.length, sum(want)
    if total > ln:
        rest = ln - MIN_W * len(want)
        extra = sum(w - MIN_W for w in want) or 1.0
        want = [MIN_W + (w - MIN_W) * rest / extra for w in want]
    elif ln - total < FILL or ln / total < MAX_STRETCH and ln - total < 5.0 or c.street == "Chlodwigplatz":
        want = [w * ln / total for w in want]
    at, starts = 0.0, []
    for i, w in zip(c.items, want):         # so nah wie möglich an der Lage der Hausnummer, ohne Überlappung
        starts.append(max(at, i["at"] - w / 2))
        at = starts[-1] + w
    end = ln
    for k in range(len(starts) - 1, -1, -1):
        starts[k] = min(starts[k], end - want[k])
        if starts[k] < FILL and (k == 0 or starts[k - 1] + want[k - 1] < 0.05):
            starts[k] = max(0.0, starts[k] if k else 0.0)
        end = starts[k]
    for i, s, w in zip(c.items, starts, want):
        i["t0"], i["t1"] = max(0.0, s), min(ln, s + w)
    last = c.items[-1]                        # auch am rechten Ende keinen schmalen Rest lassen
    if ln - last["t1"] < FILL:
        last["t1"] = ln


def _slot(c: Chain, spec: dict, t0: float, t1: float, **more) -> dict:
    dx, dy = c.d
    nx, ny = dy, -dx
    w, mid = round(t1 - t0, 2), (t0 + t1) / 2
    cx, cy = c.a[0] + dx * mid, c.a[1] + dy * mid
    spec = {**spec, "nodoor": bool(more.get("side"))}
    door_x = layout(spec, w)[2]
    return {"key": spec["key"], "c": [round(cx, 3), round(cy, 3)], "n": [round(nx, 4), round(ny, 4)], "w": w, "yaw": round(math.atan2(dy, dx), 4),
            "x": round(cx + dx * door_x + nx * DEPTH, 2), "y": round(cy + dy * door_x + ny * DEPTH, 2), "door_x": round(door_x, 3),
            "b": c.part, "street": c.street, **more}


def _turn_doors(slots: list, specs: dict) -> list:
    """Zwei Läden eines Hauses mit den Türen an derselben Ecke: Einer bekommt die Tür an das andere Ende seiner Front (der schmalere zuerst)."""
    main = [s for s in slots if not s["side"]]
    turned = []
    for s in sorted(main, key=lambda s: (s["w"], s["key"])):
        def nearest(x, y, s=s):
            return min((math.hypot(x - o["x"], y - o["y"]) for o in main
                        if o is not s and o["b"] == s["b"] and o["n"][0] * s["n"][0] + o["n"][1] * s["n"][1] < 0.94), default=99.0)
        if abs(s["door_x"]) < 0.3 or nearest(s["x"], s["y"]) >= DOORS_APART:
            continue
        dx, dy = -s["n"][1], s["n"][0]
        door_x = layout(specs[s["key"]], s["w"], -s["door_x"])[2]
        x, y = (round(s["c"][i] + d * door_x + s["n"][i] * DEPTH, 2) for i, d in ((0, dx), (1, dy)))
        if min(math.hypot(x - o["x"], y - o["y"]) for o in main if o is not s) >= DOORS_APART / 2 and nearest(x, y) >= DOORS_APART:
            s.update(x=x, y=y, door_x=round(door_x, 3))
            turned.append(s["key"])
    return turned


def plan(houses, walls, eaves):
    specs = {f["key"]: f for f in load_fronts()}
    chains = chains_of(walls)
    left = _assign(houses, chains, eaves, specs)
    slots, cover = [], {}

    def covered(c, t0, t1):
        for key, start, ln in c.members:
            a, b = max(t0 - start, 0.0), min(t1 - start, ln)
            if b - a > 0.05:
                cover.setdefault(key, []).append((a, b))
    starts = {(c.part, round(c.a[0], 2), round(c.a[1], 2)): c for c in chains}
    ends = {(c.part, round(c.b[0], 2), round(c.b[1], 2)): c for c in chains}
    for c in chains:
        if c.items:
            _spread(c)
    for c in chains:
        for i in c.items:
            t = i["t"]
            spec, corner = specs[t["schluessel"]], ""
            # Eckladen: Die Nachbarwand um die Ecke gehört dazu, wenn dort kein anderer Laden ist.
            for end, at, near in (("r", c.b, i["t1"] > c.length - 0.05), ("l", c.a, i["t0"] < 0.05)):
                last, first = c, True
                while near:
                    o = (starts if end == "r" else ends).get((c.part, round(at[0], 2), round(at[1], 2)))
                    if o is None or o is c or o.items or o.length < 2.4 or getattr(o, "side", False):
                        break
                    turn = last.d[0] * o.d[1] - last.d[1] * o.d[0]
                    if (turn if end == "r" else -turn) < 0.35 or eaves[o.part] < EAVE_MIN:      # nur nach außen gehende Ecken
                        break
                    w = o.length if o.length - SIDE_MAX < FILL else SIDE_MAX
                    a, b = (0.0, w) if end == "r" else (o.length - w, o.length)
                    o.side = True
                    corner += end if first else ""
                    covered(o, a, b)
                    slots.append(_slot(o, spec, a, b, corner="l" if end == "r" else "r", side=True, turn=1 if first else 2))
                    # abgeschrägte Ecke: Schließt an die zweite Seite ein kurzes Stück an, geht der Laden auch dort weiter
                    last, at = o, (o.b if end == "r" else o.a)
                    o = (starts if end == "r" else ends).get((c.part, round(at[0], 2), round(at[1], 2)))
                    near = first and w == last.length and o is not None and o.length < BEVEL
                    first = False
            covered(c, i["t0"], i["t1"])
            s = _slot(c, spec, i["t0"], i["t1"], corner=corner, side=False, home=i["home"], right=i["right"])
            s["dist"] = round(math.dist((s["x"], s["y"]), t["lage"]), 1)
            slots.append(s)
    turned = _turn_doors(slots, specs)
    print("  Tür von der gemeinsamen Hausecke weg: " + (", ".join(turned) or "keine"))
    main = [s for s in slots if not s["side"]]
    print(f"  Läden: {len(main)} an Straßenfronten ({sum(s['home'] and s['right'] for s in main)} im Haus und an der Straße der Adresse), "
          f"{len(slots) - len(main)} zweite Seiten an Ecken, ohne Front {len(left)}: " + ", ".join(t["schluessel"] for t in left[:12]))
    return slots, cover


def free_spans(cover: list, ln: float) -> list:
    """Was an einer Wand (Länge ln) neben den Ladenfronten frei bleibt."""
    out, at = [], 0.0
    for a, b in sorted(cover):
        if a - at > 0.3:
            out.append((at, a))
        at = max(at, b)
    if ln - at > 0.3:
        out.append((at, ln))
    return out


def door_list(slots) -> list:
    return [[s["x"], s["y"], round(s["n"][0], 3), round(s["n"][1], 3)] for s in slots if not s["side"]]
