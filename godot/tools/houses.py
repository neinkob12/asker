"""Häuser nach der Wirklichkeit (Auftrag 56): Stil, Geschosse, Wandfarbe und welche Wand an der Straße liegt.

Quellen: `docs/recherche/laeden-soll.json` (Soll-Liste nach Hausnummern, daraus nur Adresse, Lage, Geschosse, Farbe, Stil; nie der echte
Name) und `HAND` unten (die Häuser am Chlodwigplatz nach den Fotos des Spielers, `docs/recherche/chlodwigplatz-fotos.md`). Alles andere
würfelt je Haus fest aus der Lage. Fehlt die Soll-Liste, gibt es nur die gewürfelten Häuser.

Der Stil steht in UV2.x der Wand (ganze Zahl) und steuert `shaders/facade.gdshader`; die Zahlen müssen dort übereinstimmen.
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[2]
TARGETS = ROOT / "docs" / "recherche" / "laeden-soll.json"

PLAIN, BANDS, STUCCO, BRICK, BANDS_RUST, BANDS_BLUE, STONE, CHURCH = range(8)
BAND_STYLES = (BANDS, BANDS_RUST, BANDS_BLUE)

# Häuser am Platz nach den Fotos: Punkt im Haus (Daten-Koordinaten) -> Geschosse, Wandfarbe (sRGB), Stil, Dach.
HAND = [
    # Westseite, vom Kreisel nach Norden
    ((-32.0, -67.0), {"floors": 4, "rgb": (236, 228, 208), "style": STUCCO, "roof": "mansard"}),      # Eckhaus zum Karolingerring
    ((-33.0, -59.5), {"floors": 4, "rgb": (214, 204, 188), "style": BANDS_RUST, "roof": "flat"}),
    ((-34.0, -50.5), {"floors": 4, "rgb": (226, 222, 210), "style": BANDS, "roof": "flat"}),
    ((-35.0, -41.0), {"floors": 4, "rgb": (143, 112, 80), "style": BRICK, "roof": "flat"}),
    ((-36.0, -34.0), {"floors": 4, "rgb": (205, 191, 180), "style": PLAIN, "roof": "gabled"}),
    ((-40.0, -28.0), {"floors": 3, "rgb": (169, 174, 200), "style": PLAIN, "roof": "gabled"}),
    ((-41.0, -21.0), {"floors": 4, "rgb": (204, 214, 226), "style": PLAIN, "roof": "gabled"}),
    ((-53.0, -53.5), {"floors": 4, "rgb": (226, 214, 188), "style": STUCCO, "roof": "mansard"}),      # Karolingerring, neben dem Eckhaus
    # Ostseite
    ((31.0, -55.0), {"floors": 4, "rgb": (188, 170, 142), "style": STONE, "roof": "gabled"}),         # Eckhaus zum Ubierring, Natursteinplatten
    ((21.0, -50.0), {"floors": 4, "rgb": (214, 198, 170), "style": BANDS, "roof": "flat"}),           # Bäckerei-Café, Fensterbänder
    ((18.0, -42.0), {"floors": 4, "rgb": (224, 216, 200), "style": PLAIN, "roof": "gabled"}),
    ((17.0, -33.5), {"floors": 4, "rgb": (211, 178, 115), "style": PLAIN, "roof": "gabled"}),
    ((15.0, -24.0), {"floors": 4, "rgb": (224, 216, 176), "style": PLAIN, "roof": "gabled"}),
    ((13.0, -13.0), {"floors": 2, "rgb": (214, 212, 206), "style": BANDS_RUST, "roof": "flat"}),
    ((12.0, -1.0), {"floors": 5, "rgb": (140, 116, 98), "style": PLAIN, "roof": "flat"}),
    ((10.0, 6.5), {"floors": 5, "rgb": (232, 230, 222), "style": PLAIN, "roof": "gabled"}),
    ((12.0, 17.5), {"floors": 3, "rgb": (176, 92, 58), "style": BRICK, "roof": "gabled"}),            # Brauhaus gegenüber der Burg
    # Ubierring
    ((52.0, -40.0), {"floors": 5, "rgb": (218, 210, 194), "style": BANDS, "roof": "flat"}),
    ((40.0, -99.0), {"floors": 5, "rgb": (206, 184, 146), "style": STUCCO, "roof": "mansard"}),
    ((51.0, -98.0), {"floors": 5, "rgb": (122, 136, 120), "style": PLAIN, "roof": "flat"}),           # graugrünes Nachkriegshaus
    ((60.0, -98.0), {"floors": 5, "rgb": (226, 216, 194), "style": STUCCO, "roof": "gabled"}),
    ((66.0, -96.0), {"floors": 5, "rgb": (218, 204, 178), "style": STUCCO, "roof": "gabled"}),
    # Südostecke zur Bonner Straße
    ((34.0, -106.0), {"floors": 5, "rgb": (228, 217, 193), "style": STUCCO, "roof": "mansard"}),
    ((29.0, -114.0), {"floors": 5, "rgb": (212, 196, 164), "style": STUCCO, "roof": "mansard"}),
    ((24.0, -121.0), {"floors": 5, "rgb": (198, 192, 180), "style": PLAIN, "roof": "flat"}),
    ((24.0, -131.0), {"floors": 5, "rgb": (214, 200, 172), "style": BANDS, "roof": "flat"}),
    ((27.0, -139.0), {"floors": 6, "rgb": (206, 206, 200), "style": BANDS_BLUE, "roof": "flat"}),
    ((28.0, -147.0), {"floors": 5, "rgb": (212, 210, 202), "style": BANDS_BLUE, "roof": "flat"}),
    # Südwestecke
    ((-12.0, -128.0), {"floors": 5, "rgb": (230, 216, 180), "style": STUCCO, "roof": "mansard"}),
    ((-22.0, -120.0), {"floors": 5, "rgb": (206, 178, 136), "style": STUCCO, "roof": "mansard"}),
    ((-34.0, -117.0), {"floors": 5, "rgb": (200, 200, 194), "style": PLAIN, "roof": "mansard"}),
    ((-11.0, -138.0), {"floors": 5, "rgb": (232, 222, 196), "style": STUCCO, "roof": "gabled"}),
    ((-6.0, -145.0), {"floors": 5, "rgb": (236, 234, 226), "style": PLAIN, "roof": "flat"}),
    # Merowingerstraße
    ((-46.0, -119.0), {"floors": 5, "rgb": (126, 40, 48), "style": PLAIN, "roof": "gabled"}),         # weinrotes Haus
    ((-53.0, -122.0), {"floors": 5, "rgb": (234, 230, 220), "style": STUCCO, "roof": "gabled"}),
    ((-60.0, -124.0), {"floors": 5, "rgb": (234, 230, 220), "style": STUCCO, "roof": "gabled"}),
    ((-70.0, -127.0), {"floors": 5, "rgb": (112, 138, 112), "style": PLAIN, "roof": "gabled"}),
    ((-70.0, -97.0), {"floors": 5, "rgb": (206, 206, 202), "style": PLAIN, "roof": "flat"}),          # Nachkriegsbau mit Granitsockel
    # Severinstraße am Tor
    ((-37.0, 24.5), {"floors": 4, "rgb": (150, 82, 62), "style": BRICK, "roof": "gabled"}),
]


# Wahrzeichen: Mauerwerk mit hohen Spitzbogenfenstern (CHURCH) bzw. niedriger Sockelbau; Türme und Dächer baut square.py.
HAND += [
    ((10.0, 182.0), {"floors": 5, "rgb": (158, 134, 106), "style": CHURCH, "roof": "flat"}),          # St. Severin
    ((-478.0, -216.0), {"floors": 4, "rgb": (176, 160, 132), "style": CHURCH, "roof": "gabled"}),     # Lutherkirche
    ((-575.0, 90.0), {"floors": 5, "rgb": (196, 186, 166), "style": CHURCH, "roof": "flat"}),         # St. Paul
    ((-281.0, 304.0), {"floors": 4, "rgb": (196, 186, 166), "style": CHURCH, "roof": "flat"}),        # Kartäuserkirche
    ((244.0, 102.0), {"floors": 1, "rgb": (112, 104, 96), "style": CHURCH, "roof": "flat"}),          # Bottmühle
    ((515.0, 206.0), {"floors": 1, "rgb": (190, 180, 162), "style": CHURCH, "roof": "flat"}),         # Bayenturm
    ((-460.0, 256.0), {"floors": 2, "rgb": (112, 104, 96), "style": CHURCH, "roof": "flat"}),         # Ulrepforte
    ((-598.5, 358.0), {"floors": 1, "rgb": (112, 104, 96), "style": CHURCH, "roof": "flat"}),         # Sachsenturm
    ((345.0, 375.0), {"floors": 5, "rgb": (146, 84, 64), "style": BRICK, "roof": "flat"}),            # Fabrikbau Stollwerck
    # Severinstraße nördlich des Tors (Fotos 15 bis 19)
    ((-1.0, 38.0), {"floors": 4, "rgb": (232, 224, 200), "style": PLAIN, "roof": "flat"}),
    ((-40.0, 31.0), {"floors": 5, "rgb": (206, 200, 186), "style": BANDS, "roof": "flat"}),
]


def _hex(c: str):
    return tuple(int(c[k:k + 2], 16) for k in (1, 3, 5))


def _style_of(text: str):
    t = text.lower()
    if "gelber backstein" in t or ("backstein" in t and "stuck" not in t):
        return BRICK
    if "nachkrieg" in t:
        return PLAIN
    if any(w in t for w in ("gründerzeit", "stuck", "jugendstil", "historismus", "renaissance", "um 190")):
        return STUCCO
    return None


class Houses:
    """`parts` sind die Hausteile in der Reihenfolge von build_buildings; `roads` die Straßen der Kartendaten."""

    def __init__(self, parts: list, roads: list):
        self.parts = parts
        self.tree = STRtree(parts)
        self.lines = []
        for r in roads:
            named = r.get("name") and r["class"] not in ("rail", "steps")
            if named or r["class"] in ("residential", "living_street", "pedestrian", "tertiary", "secondary", "primary"):
                self.lines.append((LineString(list(zip(r["line"][0::2], r["line"][1::2]))), r.get("name") or "", r["width"]))
        self.line_tree = STRtree([ln for ln, _, _ in self.lines])
        self.special = {}
        self.targets = json.loads(TARGETS.read_text(encoding="utf-8"))["laeden"] if TARGETS.exists() else []
        for t in self.targets:
            k = self.part_at(t["lage"])
            f = t["fassade"]
            if k is None:
                continue
            s = self.special.setdefault(k, {})
            if f.get("geschosse"):
                s["floors"] = int(f["geschosse"])
            if f.get("farbe"):
                s["rgb"] = _hex(f["farbe"])
            st = _style_of(f.get("stil") or "")
            if st is not None:
                s["style"] = st
        for at, spec in HAND:
            k = self.part_at(at)
            if k is not None:
                self.special.setdefault(k, {}).update(spec)

    def part_at(self, at, reach: float = 6.0):
        p = Point(*at)
        best, best_d = None, reach
        for k in self.tree.query(p.buffer(reach)):
            d = self.parts[k].distance(p)
            if d < best_d:
                best, best_d = int(k), d
                if d == 0.0:
                    break
        return best

    def number(self, part) -> int:
        """Nummer eines Hausteils in `parts` (dasselbe Objekt)."""
        c = part.representative_point()
        for k in self.tree.query(c):
            if self.parts[k] is part or self.parts[k].equals(part):
                return int(k)
        return -1

    def street_of(self, m, n):
        """(Straßenname, Abstand der Straßenachse), wenn die Wandmitte `m` mit Normale `n` frei auf eine Straße schaut, sonst None."""
        here = Point(m[0] + n[0] * 0.3, m[1] + n[1] * 0.3)
        best = None
        for k in self.line_tree.query(here.buffer(30.0)):
            line, name, width = self.lines[k]
            hits = [line.interpolate(line.project(here))]
            ray = LineString([(here.x, here.y), (here.x + n[0] * 30.0, here.y + n[1] * 30.0)]).intersection(line)
            if ray.geom_type == "Point":
                hits.append(ray)
            for q in hits:
                d = here.distance(q)
                if d < 0.2 or d > width / 2 + 17.0:
                    continue
                if ((q.x - here.x) * n[0] + (q.y - here.y) * n[1]) / d < 0.5:
                    continue
                score = d + (0.0 if name else 6.0)
                if best is not None and score >= best[2]:
                    continue
                sight = LineString([(here.x, here.y), (q.x, q.y)])
                if any(self.parts[j].intersection(sight).length > 0.4 for j in self.tree.query(sight)):
                    continue
                best = (name, d, score)
        return None if best is None else (best[0], best[1])


def _plain(name: str) -> str:
    return name.lower().replace("straße", "str").replace("str.", "str").replace("-", " ").replace("ß", "ss").strip()


def guess_style(rng: random.Random, floors: int, roof: str | None) -> int:
    """Stil eines Hauses ohne Angaben: die Südstadt ist je etwa zur Hälfte Gründerzeit und Nachkrieg, dazwischen Klinker."""
    if floors < 3:
        return PLAIN
    r = rng.random()
    if roof in ("mansard", "hipped"):
        return STUCCO if r < 0.8 else PLAIN
    if r < 0.34:
        return STUCCO
    if r < 0.44:
        return BRICK
    if r < 0.6:
        return BANDS
    return PLAIN


def wall_seed(seed: float, shop: bool) -> float:
    """Zufallszahl einer Wand (Raster 1/1024 wie im Shader), bei der die Ladenregel `frac(seed * 13.7) > 0.5` zu `shop` passt; gleiche
    Achsbreite wie der Rest des Hauses."""
    base = int(seed * 1024.0)
    for k in range(200):
        for s in (base + k, base - k):
            if not 0 <= s < 1024:
                continue
            v = (s + 0.5) / 1024.0
            frac = math.fmod(v * 13.7, 1.0)
            if math.floor(v * 3.0) == math.floor(seed * 3.0) and 0.02 < abs(frac - 0.5) and (frac > 0.5) == shop:
                return v
    return seed
