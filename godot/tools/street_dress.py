"""Straßen einrichten wie am Platz und in der Severinstraße (Auftrag 65): Parkbuchten mit Bäumen dazwischen, Fahrradbügel, Bänke, Kästen
mit Grün, Parkscheinautomaten, Schilder, Poller an den Ecken und Markierungen. Alles aus Profilen je Straße (`PROFILE_OF`), nichts von Hand
gestreut. Was `tools/measure_streets.py` je 100 m zählt, sind die Zielwerte hier.

Kein Abbild der Wirklichkeit: Lage und Breite der Straßen sind echt (Overture), was darauf steht, folgt diesen Regeln.

  parking_bays(...)   vor dem Boden: Flächen, die aus dem Gehweg geschnitten werden, samt Autos, Bäumen und Laternen dazwischen
  dress(...)          nach dem Aufstellen des Bestands: Möbel (die Türzonen und 1,5 m freier Gehweg gelten danach wie für alles)
  marks(...)          Querstriche der Parkstreifen, Wartelinien, „30“ auf der Fahrbahn
"""
from __future__ import annotations

import math
import random
import zlib

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

import street_known

DRIVE = ("primary", "secondary", "tertiary", "residential", "living_street")
PLAZA = (-16.2, -30.0)          # hier und in der Severinstraße ist alles schon gesetzt
PLAZA_R = 78.0
ROUND = (3.0, -92.0)            # der Kreisel daneben: Wer dort neuen Möbeln ausweicht, gerät an die Bordsteinkante und wird angefahren
ROUND_R = 62.0


def at_plaza(x, y):
    return math.hypot(x - PLAZA[0], y - PLAZA[1]) < PLAZA_R or math.hypot(x - ROUND[0], y - ROUND[1]) < ROUND_R

# Stück je 100 m Straße (beide Seiten zusammen)
PROFILES = {
    "laden": {"buegel": 2.4, "bench": 1.2, "planterbox": 1.4, "ticket": 0.7, "litter": 0.7, "mailbox": 0.25, "column": 0.15, "ecke": 1.0},
    "ring": {"buegel": 1.3, "bench": 1.3, "planterbox": 0.4, "ticket": 0.45, "litter": 0.6, "mailbox": 0.15, "column": 0.4, "ecke": 0.6},
    "wohn": {"buegel": 1.7, "bench": 0.5, "planterbox": 0.8, "ticket": 0.45, "litter": 0.2, "mailbox": 0.15, "column": 0.0, "ecke": 0.7},
    "ufer": {"buegel": 0.7, "bench": 1.6, "planterbox": 0.0, "ticket": 0.0, "litter": 0.4, "mailbox": 0.0, "column": 0.15, "ecke": 0.0},
    "gasse": {"buegel": 1.0, "bench": 0.4, "planterbox": 1.2, "ticket": 0.0, "litter": 0.2, "mailbox": 0.0, "column": 0.0, "ecke": 0.5},
}
PROFILE_OF = {"Severinstraße": None, "Chlodwigplatz": "laden", "Bonner Straße": "laden", "Merowingerstraße": "laden", "Karolingerring": "ring",
              "Ubierring": "ring", "Sachsenring": "ring", "Agrippinaufer": "ufer", "Bayenstraße": "ufer", "Am Bayenturm": "ufer", "Ulrichgasse": "ring"}
STREET_TREES = ("Elsaßstraße", "Lothringer Straße", "Kartäuserwall", "Maternusstraße", "Severinswall", "Vondelstraße", "Kurfürstenstraße",
                "Darmstädter Straße", "Loreleystraße", "Dreikönigenstraße", "An der Bottmühle", "Zugweg", "Metzer Straße", "Karl-Korn-Straße")

BAY = 2.1               # Tiefe einer Parkbucht (m)
BAY_BEHIND = 2.9        # so viel Gehweg bleibt dahinter mindestens
BAY_CARS = (2, 3)       # Autos je Bucht, dann kommt eine Insel mit Baum oder Laterne
CAR_LEN = 5.7
ISLE = 3.4
BAY_FULL = 0.74         # belegte Plätze
JUNCTION = 9.0          # Abstand der Buchten zur nächsten Einmündung
RADIUS = {"bikestand": 0.4, "bench": 0.85, "planterbox": 0.5, "ticket": 0.3, "litter": 0.3, "mailbox": 0.3, "column": 0.75, "bollard": 0.15,
          "sign_round": 0.12, "sign_square": 0.12, "sign_triangle": 0.12}


def line_of(r):
    return LineString(list(zip(r["line"][0::2], r["line"][1::2])))


def profile(road):
    name = road.get("name")
    if not name or road["class"] not in DRIVE:
        return None
    if name in PROFILE_OF:
        return PROFILE_OF[name]
    return "gasse" if road["width"] < 5.0 or road["class"] == "living_street" else "wohn"


def seed_of(*parts):
    return random.Random(zlib.crc32("|".join(str(p) for p in parts).encode()))


def frame(line, s):
    """Punkt bei s und Richtung (Einheitsvektor) der Linie."""
    a, b = line.interpolate(max(s - 0.4, 0.0)), line.interpolate(min(s + 0.4, line.length))
    ln = math.hypot(b.x - a.x, b.y - a.y) or 1.0
    p = line.interpolate(s)
    return p.x, p.y, (b.x - a.x) / ln, (b.y - a.y) / ln


def quad(line, s0, s1, side, d0, d1):
    """Streifen neben der Linie (side +1 rechts): von s0 bis s1, d0 bis d1 von der Mitte."""
    n = max(2, int((s1 - s0) / 3.0) + 1)
    inner, outer = [], []
    for s in np.linspace(s0, s1, n):
        x, y, ux, uy = frame(line, s)
        inner.append((x + uy * side * d0, y - ux * side * d0))
        outer.append((x + uy * side * d1, y - ux * side * d1))
    return Polygon(inner + outer[::-1])


def beside(roads, x, y, off, walk, reach=16.0):
    """Eine kartierte Stelle auf den Gehweg der Spielwelt gerückt, `off` hinter die Bordsteinkante: (x, y, nach außen x, y) oder None."""
    p = Point(x, y)
    if min((l.distance(p) for r, l in roads if r["class"] in DRIVE), default=99.0) > reach:
        return None
    r, line = min(((r, l) for r, l in roads if r["class"] in DRIVE), key=lambda e: e[1].distance(p) - e[0]["width"] / 2)
    s = line.project(p)
    for shift in (0.0, 1.0, -1.0, 2.0, -2.0, 3.5, -3.5):
        if not 1.0 < s + shift < line.length - 1.0:
            continue
        cx, cy, ux, uy = frame(line, s + shift)
        side = 1 if (x - cx) * uy - (y - cy) * ux >= 0 else -1
        nx, ny = uy * side, -ux * side
        for extra in (0.0, BAY):
            q = (cx + nx * (r["width"] / 2 + extra + off), cy + ny * (r["width"] / 2 + extra + off))
            if walk.contains(Point(q)):
                return q[0], q[1], nx, ny
    return None


class Net:
    """Straßen zum Nachfragen: Einmündungen, Fußwege."""

    def __init__(self, roads):
        self.roads = [(r, line_of(r)) for r in roads]
        self.drive = [(r, l) for r, l in self.roads if r["class"] in DRIVE + ("service",)]
        self.dtree = STRtree([l for _, l in self.drive])
        foot = [l for r, l in self.roads if r["class"] in ("footway", "cycleway", "path", "steps")]
        self.foot = unary_union(foot) if foot else LineString()
        shapely.prepare(self.foot)

    def side_road(self, x, y, own, dist):
        """Liegt eine Straße, die nicht zur eigenen Linie gehört, näher als dist an der Stelle? Fortsetzungen der eigenen zählen nicht."""
        p = Point(x, y)
        for k in self.dtree.query(p.buffer(dist + 6)):
            r, l = self.drive[k]
            if l is own or (r.get("name") and r.get("name") == self._name and self._along(l, own)):
                continue
            if l.distance(p) < dist + r["width"] / 2 - 3.0:
                return True
        return False

    def _along(self, l, own):
        a, b = l.coords[0], l.coords[-1]
        c, d = own.coords[0], own.coords[-1]
        la, lb = math.hypot(b[0] - a[0], b[1] - a[1]) or 1, math.hypot(d[0] - c[0], d[1] - c[1]) or 1
        return abs((b[0] - a[0]) * (d[0] - c[0]) + (b[1] - a[1]) * (d[1] - c[1])) / la / lb > 0.93

    def for_street(self, name):
        self._name = name
        return self


# ------------------------------------------------------------------------------------------------------------------ Parkbuchten

def parking_bays(data, blocks, houses, avoid, sides_of, bus_lines, inside, car_models, car_paints):
    """Schneidet Buchten in breite Gehwege. `blocks` = Gehweg ohne Wiese, `avoid` = wo nichts hin darf (Gleise, Haltestellen, Platz)."""
    net = Net(data["roads"])
    wide = blocks.difference(houses).buffer(0.05)
    shapely.prepare(wide)
    shapely.prepare(avoid)
    trees = STRtree([Point(x, y) for x, y in zip(data["trees"][0::2], data["trees"][1::2])])
    out = {"polys": [], "cars": [], "isles": []}
    for r, line in net.roads:
        name = r.get("name")
        if profile(r) in (None, "ufer", "gasse") or r["width"] < 5.4 or line.length < 26:
            continue
        net.for_street(name)
        rng = seed_of("bucht", name, *r["line"][:2])
        known = street_known.parking(r)
        for side in (1, -1):
            if known[side] == "nein" or side in sides_of(r):
                continue                                  # kein Parken kartiert, oder dort parken die Autos schon auf der Fahrbahn
            hw = r["width"] / 2
            s = 5.0
            chain = 0
            while s < line.length - 10.0:
                n = rng.choice(BAY_CARS)
                ln = n * CAR_LEN + 0.6
                fits = None
                while n >= 2 and fits is None:
                    ln = n * CAR_LEN + 0.6
                    if s + ln < line.length - 5.0:
                        q = quad(line, s, s + ln, side, hw - 0.3, hw + BAY)
                        room = quad(line, s - 0.8, s + ln + 0.8, side, hw + 0.25, hw + BAY + BAY_BEHIND)
                        mids = [frame(line, s + ln * f) for f in (0.0, 0.5, 1.0)]
                        if wide.contains(room) and inside.contains(room) and not avoid.intersects(room) and net.foot.distance(q) > 2.4 \
                                and not any(net.side_road(m[0] + m[3] * side * hw, m[1] - m[2] * side * hw, line, JUNCTION) for m in mids) \
                                and not len(trees.query(q.buffer(0.9), predicate="intersects")) \
                                and not any(b.distance(q) < 0.5 for b in bus_lines):
                            fits = q
                    if fits is None:
                        n -= 1
                if fits is None:
                    s += 2.0
                    chain = 0
                    continue
                out["polys"].append(fits)
                if chain:                                 # Insel zwischen zwei Buchten: Baum, jede dritte eine Laterne
                    x, y, ux, uy = frame(line, s - ISLE / 2)
                    off = hw + 1.05
                    out["isles"].append(("lampe" if chain % 3 == 2 else "baum", x + uy * side * off, y - ux * side * off, ux * side, uy * side, name))
                for k in range(n):
                    if rng.random() > BAY_FULL:
                        continue
                    x, y, ux, uy = frame(line, s + 0.3 + CAR_LEN * (k + 0.5) + rng.uniform(-0.15, 0.15))
                    off = hw + BAY / 2 - 0.02
                    yaw = math.atan2(uy, ux) + (0.0 if side > 0 else math.pi) + rng.uniform(-0.015, 0.015)
                    yaw = (yaw + math.pi) % (2 * math.pi) - math.pi
                    model = rng.choices([m for m, _ in car_models], [w for _, w in car_models])[0]
                    out["cars"].append({"model": model, "x": round(x + uy * side * off, 2), "y": round(y - ux * side * off, 2), "yaw": round(yaw, 3),
                                        "paint": list(rng.choice(car_paints)), "bay": True})
                s += ln + ISLE
                chain += 1
    print(f"  Parkbuchten: {len(out['polys'])} mit {len(out['cars'])} Autos, dazwischen {len(out['isles'])} Inseln")
    return out


def isle_things(isles, name_kind):
    """Bäume und Laternen auf den Inseln zwischen den Buchten."""
    trees, lamps = [], []
    for kind, x, y, ux, uy, name in isles:
        rng = seed_of("insel", round(x, 1), round(y, 1))
        if kind == "baum":
            trees.append({"x": round(x, 2), "y": round(y, 2), "variant": name_kind(name), "height": round(rng.uniform(7.0, 9.5), 2),
                          "yaw": round(rng.uniform(0, 6.283), 2)})
        else:
            lamps.append({"model": "lantern", "x": round(x, 2), "y": round(y, 2), "yaw": round(math.atan2(ux, -uy), 3)})
    return trees, lamps


# ------------------------------------------------------------------------------------------------------------------ Möbel

class Spots:
    def __init__(self, placement, walkable, zones, roadside, houses, foot):
        self.walk = walkable
        self.zones, self.road, self.houses, self.foot = zones, roadside, houses, foot
        self.rails = placement["_rails"]                   # Gleiskörper: lange Dinge ragen sonst mit der Ecke hinein
        shapely.prepare(self.walk)
        self.grid = {}
        for p in placement["props"]:
            if p["model"] not in ("manhole", "drain"):
                self.take(p["x"], p["y"], RADIUS.get(p["model"], 0.45))
        for t in placement["trees"]:
            self.take(t["x"], t["y"], 0.95)
        for x, y, r in placement.get("_taken", []):
            self.take(x, y, r)

    def take(self, x, y, r):
        self.grid.setdefault((int(x // 6), int(y // 6)), []).append((x, y, r))

    def clear(self, x, y, r):
        cx, cy = int(x // 6), int(y // 6)
        return all(math.hypot(x - a, y - b) > r + q for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b, q in self.grid.get((cx + i, cy + j), []))

    def ok(self, x, y, r, gap=0.12, pass_by=1.6, deep=None):
        """`deep`: halbe Tiefe quer zum Bordstein, wenn das Ding länger als tief ist (Bank)."""
        p = Point(x, y)
        if not self.walk.contains(p.buffer(min(r, deep or r))) or not self.clear(x, y, r + gap) or self.zones.blocked(x, y, r) or self.foot.distance(p) < r + 1.5 or self.rails.distance(p) < r + 0.15:
            return False
        return max(p.distance(self.road), p.distance(self.houses)) - (deep or r) >= pass_by


def dress(placement, data, walkable, zones, roadside, houses, sides_of):
    net = Net(data["roads"])
    spots = Spots(placement, walkable, zones, roadside, houses, net.foot)
    counts = {}

    def put(model, x, y, yaw):
        placement["props"].append({"model": model, "x": round(x, 2), "y": round(y, 2), "yaw": round((yaw + math.pi) % (2 * math.pi) - math.pi, 3)})
        spots.take(x, y, RADIUS[model])
        counts[model] = counts.get(model, 0) + 1

    streets = {}
    for r, line in net.roads:
        if profile(r) and line.length > 14:
            streets.setdefault(r["name"], []).append((r, line))

    def edge(r, line, s, side, off):
        """Stelle hinter der Bordsteinkante (auch hinter einer Bucht): x, y, Fahrtrichtung, nach außen."""
        x, y, ux, uy = frame(line, s)
        nx, ny = uy * side, -ux * side
        hw = r["width"] / 2
        for extra in (0.0, BAY):
            q = (x + nx * (hw + extra + off), y + ny * (hw + extra + off))
            if walkable.contains(Point(x + nx * (hw + extra + 0.35), y + ny * (hw + extra + 0.35))):
                return q[0], q[1], ux * side, uy * side, nx, ny
        return None

    def rack(r, line, s, side, rng):
        n = rng.randint(3, 5)
        for across in (True, False):
            step, off, reach = (0.95, 1.05, 0.95) if across else (2.0, 0.5, 0.4)
            m = n if across else 2
            pts = [edge(r, line, s + k * step, side, off) for k in range(m)] if s + m * step < line.length - 3 else [None]
            if any(p is None or at_plaza(p[0], p[1]) for p in pts):
                continue
            if any(math.hypot(p[0] - q[0], p[1] - q[1]) < 0.88 for i, p in enumerate(pts) for q in pts[:i]):
                continue                                  # in einer Kurve rücken sie zu eng zusammen
            if all(spots.ok(p[0], p[1], 0.4, 0.45, 1.6 + (reach - 0.4)) for p in pts):
                for x, y, ux, uy, nx, ny in pts:
                    # Der Bügel steht längs seiner x-Achse: quer zum Bordstein oder, wo es eng ist, längs
                    put("bikestand", x, y, math.atan2(uy, ux) if across else math.atan2(ny, nx))
                counts["Bügelreihen"] = counts.get("Bügelreihen", 0) + 1
                return True
        return False

    def single(model, off, facing, extra_gap=0.0, pass_by=1.6, deep=None):
        def make(r, line, s, side, rng):
            e = edge(r, line, s, side, off)
            if e is None or not spots.ok(e[0], e[1], RADIUS[model], 0.25 + extra_gap, pass_by, deep):
                return False
            x, y, ux, uy, nx, ny = e
            yaw = {"haus": math.atan2(ny, nx), "strasse": math.atan2(-ny, -nx)}[facing]
            put(model, x, y, yaw)
            return True
        return make

    makers = {"buegel": rack, "bench": single("bench", 0.62, "haus", 0.2, 1.6, 0.34), "planterbox": single("planterbox", 0.62, "haus", 0.3, 1.6, 0.35),
              "ticket": single("ticket", 0.45, "haus"), "litter": single("litter", 0.5, "haus", 0.3), "mailbox": single("mailbox", 0.5, "haus"),
              "column": single("column", 1.1, "haus", 0.6, 2.2)}
    placed = _mapped(net, streets, makers, counts)
    for name in sorted(streets):
        parts = streets[name]
        total = sum(l.length for _, l in parts)
        prof = PROFILES[profile(parts[0][0])]
        for what, make in makers.items():
            rng = seed_of(name, what)
            want = prof[what] * total / 100.0
            want = int(want) + (1 if rng.random() < want - int(want) else 0) - placed.get((name, what), 0)
            for k in range(want):
                for _ in range(14):
                    at = (k + rng.random()) * total / want           # gleichmäßig über die Straße, mit etwas Streuung
                    for r, line in parts:
                        if at < line.length:
                            break
                        at -= line.length
                    x, y, _, _ = frame(line, at)
                    if at_plaza(x, y) or at < 4 or at > line.length - 4:
                        continue
                    if make(r, line, at, rng.choice((1, -1)), rng):
                        break

    bays = STRtree([Point(c["x"], c["y"]) for c in placement["cars"] if c.get("bay")])
    _signs(net, streets, edge, spots, put, sides_of, bays)
    _corners(net, spots, put, counts)
    return counts


MAPPED = {"buegel": "buegel", "bench": "bank", "ticket": "automat", "litter": "papierkorb", "mailbox": "briefkasten", "column": "litfass"}


def _mapped(net, streets, makers, counts):
    """Zuerst, was vor Ort kartiert ist, an seiner Stelle (±4 m, damit es niemandem im Weg steht). {(Straße, Ding): Stück}"""
    out = {}
    for what, kind in MAPPED.items():
        for x, y, _, name in street_known.things(kind):
            p = Point(x, y)
            if name not in streets or at_plaza(x, y):
                continue
            r, line = min(streets[name], key=lambda e: e[1].distance(p))
            if line.distance(p) > r["width"] / 2 + 14.0:
                continue
            s = line.project(p)
            cx, cy, ux, uy = frame(line, s)
            side = 1 if (x - cx) * uy - (y - cy) * ux >= 0 else -1
            rng = seed_of("kartiert", what, x, y)
            for shift in (0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0):
                if 4.0 < s + shift < line.length - 4.0 and makers[what](r, line, s + shift, side, rng):
                    out[(name, what)] = out.get((name, what), 0) + 1
                    counts["an kartierter Stelle"] = counts.get("an kartierter Stelle", 0) + 1
                    break
    return out


def _signs(net, streets, edge, spots, put, sides_of, bays):
    """Parkschild am Anfang der Parkstreifen, Halteverbot, wo keiner ist, Vorfahrt gewähren vor größeren Straßen."""
    rank = {"living_street": 0, "residential": 1, "tertiary": 2, "secondary": 3, "primary": 4}
    for name in sorted(streets):
        for r, line in streets[name]:
            rng = seed_of("schild", name, *r["line"][:2])
            for side in ((1,) if r.get("oneway") and rng.random() < 0.5 else (1, -1)):
                if line.length < 30:
                    continue
                parked = side in sides_of(r)
                s = 7.0 if side > 0 else line.length - 7.0
                step = 1.0 if side > 0 else -1.0
                for k in range(8):
                    e = edge(r, line, s + step * k, side, 0.38)
                    if e and not at_plaza(e[0], e[1]) and spots.ok(e[0], e[1], 0.12, 0.3, 1.2):
                        parked = parked or len(bays.query(Point(e[0], e[1]).buffer(26.0), predicate="intersects")) > 0
                        drive = 1.0 if r.get("oneway") else side        # so fährt man auf dieser Seite, das Schild schaut entgegen
                        ux, uy = e[2] * side, e[3] * side
                        put("sign_square" if parked else "sign_round", e[0], e[1], math.atan2(-uy * drive, -ux * drive))
                        break
            # Vorfahrt gewähren: Ende (Einbahn) bzw. beide Enden an einer Straße mit höherem Rang
            for end, d in ((line.length, 1), (0.0, -1)):
                if d < 0 and r.get("oneway"):
                    continue
                p = line.interpolate(end)
                big = [q for q in net.dtree.query(p.buffer(9.0)) if net.drive[q][1].distance(p) < 8.0 and rank.get(net.drive[q][0]["class"], 0) >= 3]
                if not big or rank.get(r["class"], 0) >= 3 or line.length < 25:
                    continue
                for k in range(8):
                    e = edge(r, line, end - d * (5.0 + k), d, 0.38)
                    if e and not at_plaza(e[0], e[1]) and spots.ok(e[0], e[1], 0.12, 0.3, 1.2):
                        put("sign_triangle", e[0], e[1], math.atan2(-e[3], -e[2]))
                        break


def _corners(net, spots, put, counts):
    """Poller an Einmündungen, damit niemand auf der Ecke parkt: vier je Ecke, entlang der Bordsteinkante."""
    seen = {}
    for r, line in net.drive:
        for c in (line.coords[0], line.coords[-1]):
            seen.setdefault((round(c[0]), round(c[1])), []).append((r, line))
    rim = spots.walk.boundary
    shapely.prepare(rim)
    for key in sorted(seen):
        roads = seen[key]
        prof = [profile(r) for r, _ in roads if profile(r)]
        if len(roads) < 3 or not prof or at_plaza(*key):
            continue
        rng = seed_of("ecke", *key)
        share = max(PROFILES[p]["ecke"] for p in prof)
        p = Point(key)
        near = rim.intersection(p.buffer(12.0))
        for g in (list(near.geoms) if hasattr(near, "geoms") else [near]):
            if g.geom_type != "LineString" or g.length < 6.0 or rng.random() > share:
                continue
            # nur das gebogene Stück an der Ecke: der Punkt, der der Kreuzung am nächsten liegt, und je zwei Poller zu beiden Seiten
            mid = g.project(p)
            for k in (-1.5, -0.5, 0.5, 1.5):
                s = mid + k * 1.6
                if not 0.5 < s < g.length - 0.5:
                    continue
                x, y, ux, uy = frame(g, s)
                for q in (1, -1):
                    a, b = x + uy * q * 0.32, y - ux * q * 0.32
                    if spots.road.distance(Point(a, b)) < 1.2 and spots.ok(a, b, 0.12, 0.35, 1.3):
                        put("bollard", a, b, 0.0)
                        break


# ------------------------------------------------------------------------------------------------------------------ Markierungen

DIGITS = {"3": [(0, 0, 1, 0), (1, 0, 1, 2), (0, 1, 1, 1), (0, 2, 1, 2)], "0": [(0, 0, 1, 0), (1, 0, 1, 2), (1, 2, 0, 2), (0, 2, 0, 0)]}


def marks(roads, sides_of, curb_gap, free, inside):
    """Flächen für die Farbe auf der Fahrbahn. `free` = Fahrbahn ohne Gleise und Gehweg."""
    net = Net(roads)
    out = []
    n = {"Querstriche": 0, "Wartelinien": 0, "Tempo 30": 0, "Radstreifen": 0}
    for r, line in net.roads:
        if r["class"] not in DRIVE or line.length < 24:
            continue
        net.for_street(r.get("name"))
        hw = r["width"] / 2
        for side in sides_of(r):                                       # kurze Querstriche alle 5,7 m: ein Stellplatz
            for s in np.arange(7.0, line.length - 7.0, CAR_LEN):
                x, y, ux, uy = frame(line, s)
                nx, ny = uy * side, -ux * side
                a, b = hw - curb_gap - 2.0, hw - curb_gap - 1.35
                if not net.side_road(x + nx * hw, y + ny * hw, line, 5.0):
                    out.append(LineString([(x + nx * a, y + ny * a), (x + nx * b, y + ny * b)]).buffer(0.05, cap_style="flat"))
                    n["Querstriche"] += 1
        bike = street_known.bike(r)
        for side in (1, -1):                                           # Radstreifen: Striche 1 m lang, 1 m Lücke, 1,6 m neben dem Bordstein
            if not bike[side] or side in sides_of(r) or hw < 4.2:
                continue
            for s in np.arange(6.0, line.length - 7.0, 2.0):
                (ax, ay, ux, uy), (bx, by, vx, vy) = frame(line, s), frame(line, s + 1.0)
                d = hw - 1.6
                if not net.side_road(ax + uy * side * hw, ay - ux * side * hw, line, 4.0):
                    out.append(LineString([(ax + uy * side * d, ay - ux * side * d), (bx + vy * side * d, by - vx * side * d)]).buffer(0.06, cap_style="flat"))
                    n["Radstreifen"] += 1
        if r["class"] in ("primary", "secondary") or r["width"] < 5.0:
            continue
        lanes = [(0.0, hw - 0.5)] if r.get("oneway") else [(0.3, hw - 0.4)]
        for end, d in ((line.length, 1), (0.0, -1)):
            if d < 0 and r.get("oneway"):
                continue
            p = line.interpolate(end)
            big = [net.drive[q] for q in net.dtree.query(p.buffer(9.0)) if net.drive[q][0]["class"] in ("primary", "secondary") and net.drive[q][1].distance(p) < 3.0]
            if big:                                                    # Wartelinie: Striche 50 cm lang, 25 cm Lücke
                s = end - d * (big[0][0]["width"] / 2 + 0.9)
                if 2 < s < line.length - 2:
                    x, y, ux, uy = frame(line, s)
                    lo = -(hw - 0.5) if r.get("oneway") else 0.3
                    for t in np.arange(lo, hw - 0.9, 0.75):
                        q = [(x + (uy * (t + e)) * d, y - (ux * (t + e)) * d) for e in (0.0, 0.5)]
                        out.append(LineString(q).buffer(0.15, cap_style="flat"))
                    n["Wartelinien"] += 1
        if r["class"] == "residential" and line.length > 45 and r.get("name"):       # „30“ in der Einfahrt der Straße
            entry = [q for q in net.dtree.query(line.interpolate(0).buffer(9.0)) if net.drive[q][0]["class"] in ("primary", "secondary")]
            if entry:
                x, y, ux, uy = frame(line, 16.0)
                park = [q for q in sides_of(r)]
                shift = (0.0 if r.get("oneway") else hw * 0.5) - (1.0 if park == [1] else 0.0)
                for k, ch in enumerate("30"):
                    for x0, y0, x1, y1 in DIGITS[ch]:
                        pts = [((k - 1) * 0.8 + 0.13 + u * 0.54, v * 0.9) for u, v in ((x0, y0), (x1, y1))]
                        out.append(LineString([(x + uy * (u + shift) + ux * v, y - ux * (u + shift) + uy * v) for u, v in pts]).buffer(0.07, cap_style="square"))
                n["Tempo 30"] += 1
    print("  Markierungen: " + ", ".join(f"{k} {v}" for k, v in n.items()))
    return unary_union(out).intersection(free).intersection(inside)
