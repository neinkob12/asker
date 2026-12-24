"""Steckbrief je Haus aus amtlichen Daten, Karte und Fotos (Auftrag 66, docs/strassenfotos.md).

  python3 tools/house_facts.py [--name=suedstadt] [--strasse="Merowingerstraße"]     mit --strasse nur anzeigen

Für jedes Haus der Karte (dieselben Hausteile wie in build_world.py) schreibt das Skript, was wirklich bekannt ist, nach
tools/kiez/<name>-haeuser.json. Jede Angabe ist [Wert, Sicherheit, Quelle]:

  gemessen    LoD2 von Geobasis NRW: Traufhöhe an der Straße, Firsthöhe, Dachform (aus den echten Dachflächen)
  gesehen     von Hand nach einem Foto eingetragen, steht in tools/kiez/<name>-gesehen.json (Farbe, Material, Achsen, Erker, Erdgeschoss …)
  kartiert    OpenStreetMap (Geschosse)
  geschätzt   aus einer gemessenen Angabe gerechnet (Geschosse aus der Traufhöhe)

Was fehlt, steht nicht da: Dort gelten weiter die erfundenen Regeln aus houses.py und facade_plan.py.
"""
from __future__ import annotations

import collections
import json
import math
import re
import statistics
import sys
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry import Point, Polygon
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import geo_sources as geo  # noqa: E402

KIEZ = Path(__file__).resolve().parent / "kiez"
FLAT, STEEP = 9.0, 57.0         # Grad: darunter Flachdach, darüber die steile Fläche einer Mansarde
GRID = 0.8                      # Raster der Messpunkte im Grundriss
SHARE = 0.55                    # so viel des Hauses muss unter einem amtlichen Dach liegen


class Roofs:
    """Dachflächen aus LoD2: Höhe über dem Boden und Neigung an einem Punkt."""

    def __init__(self, buildings):
        self.polys, self.planes = [], []
        for b in buildings:
            for r in b["roofs"]:
                pts = np.array(r)
                p = Polygon(pts[:, :2])
                if not p.is_valid:
                    p = p.buffer(0)
                if p.area < 0.3:
                    continue
                c = pts.mean(axis=0)
                _, _, vt = np.linalg.svd(pts - c)
                n = vt[2] * (1 if vt[2][2] >= 0 else -1)
                if n[2] < 0.05:
                    continue
                self.polys.append(p)
                self.planes.append((*c, *n))
        self.planes = np.array(self.planes)
        self.tree = STRtree(self.polys)

    def at(self, pts):
        """Je Punkt (Höhe, Neigung in Grad, Gefälle als Richtung x, y); NaN, wo kein Dach ist."""
        out = np.full((len(pts), 4), np.nan)
        if not len(pts):
            return out
        i, k = self.tree.query(shapely.points(pts), predicate="within")
        pl = self.planes[k]
        z = pl[:, 2] - ((pts[i, 0] - pl[:, 0]) * pl[:, 3] + (pts[i, 1] - pl[:, 1]) * pl[:, 4]) / pl[:, 5]
        order = np.argsort(z)                              # liegen zwei Dächer übereinander, zählt das obere
        i, z, pl = i[order], z[order], pl[order]
        h = np.hypot(pl[:, 3], pl[:, 4])
        out[i] = np.stack([z, np.degrees(np.arctan2(h, pl[:, 5])), pl[:, 3] / np.maximum(h, 1e-9), pl[:, 4] / np.maximum(h, 1e-9)], axis=1)
        return out


def _inside(part):
    x0, y0, x1, y1 = part.bounds
    xs, ys = np.meshgrid(np.arange(x0 + GRID / 2, x1, GRID), np.arange(y0 + GRID / 2, y1, GRID))
    pts = np.stack([xs.ravel(), ys.ravel()], axis=1)
    return pts[shapely.contains_xy(part.buffer(-0.35), pts[:, 0], pts[:, 1])]


def measure(part, fronts, roofs):
    """Dachform und Höhen eines Hausteils. `fronts`: [(p, q, n)] Wände zur Straße (n nach außen). None, wenn das Dach nicht amtlich bekannt ist."""
    pts = _inside(part)
    if len(pts) < 6:
        return None
    all_ = roofs.at(pts)
    ok = ~np.isnan(all_[:, 0])
    if ok.mean() < SHARE:
        return None
    got, where = all_[ok], pts[ok]
    out = {"decke": round(float(ok.mean()), 2), "hoch": round(float(np.percentile(got[:, 0], 98)), 2)}
    slope = got[:, 1]
    flat = float((slope < FLAT).mean())
    if not fronts:
        out["first"] = out["hoch"]
        out["traufe"] = round(float(np.percentile(got[:, 0], 8 if flat < 0.6 else 50)), 2)
        out["dach"] = "flat" if flat > 0.6 else "gabled"
        return out
    p, q, n = max(fronts, key=lambda f: math.dist(f[0], f[1]))
    ln = math.dist(p, q)
    ts = np.arange(0.4, ln - 0.3, 0.5) if ln > 1.2 else np.array([ln / 2])

    def row(d):
        """Dach in der Tiefe d hinter der Front: Median der Höhe, Neigung, Gefälle zur Straße (+1) oder weg (-1)."""
        line = np.stack([p[0] + (q[0] - p[0]) * ts / ln - n[0] * d, p[1] + (q[1] - p[1]) * ts / ln - n[1] * d], axis=1)
        line = line[shapely.contains_xy(part, line[:, 0], line[:, 1])]
        r = roofs.at(line)
        r = r[~np.isnan(r[:, 0])]
        if len(r) < max(1, len(ts) * 0.3):
            return None
        fall = float(np.median(np.where(r[:, 1] < FLAT, 0.0, r[:, 2] * n[0] + r[:, 3] * n[1])))
        return float(np.median(r[:, 0])), float(np.median(r[:, 1])), fall

    prof = [(d, row(d)) for d in np.arange(0.4, 16.0, 0.5)]
    prof = [(d, r) for d, r in prof if r]
    if not prof:
        return None
    d0, (z0, s0, f0) = prof[0]
    if d0 > 2.0:
        return None
    eave = z0 - d0 * math.tan(math.radians(min(s0, 80))) * (1 if f0 > 0.5 else 0)
    front = [r for d, r in prof if d < 6.0]
    steep = [r for r in front[:6] if r[1] > STEEP and r[2] > 0.5]
    fall = [r for r in front if r[1] >= FLAT and r[2] > 0.5]
    side = [r for r in front if r[1] >= FLAT and abs(r[2]) <= 0.5]
    # Staffelgeschoss: vorn niedrig und flach, dahinter ein Sprung nach oben
    jump = [(d, r[0] - z0) for d, r in prof if s0 < FLAT and 0.9 < d < 5.0 and r[0] - z0 > 2.0]
    if steep and len(steep) < len(front):
        dach = "mansard"
        knee = steep[-1][0]
        out["knick"] = round(knee - eave, 2)
    elif s0 < FLAT and jump:
        dach = "flat"
        out["staffel"] = [round(float(jump[0][0]), 1), round(float(jump[0][1]), 1)]
    elif flat > 0.6 and len(fall) < 3:
        dach = "flat"
    elif len(fall) >= max(2, len(front) * 0.34):
        dach = "gabled"
    elif len(side) >= len(front) * 0.5:
        dach = "giebel"                                    # Giebel zur Straße
        eave = float(np.percentile(got[:, 0], 6))
    else:
        dach = "flat" if flat > 0.4 else "gabled"
    if fall and dach in ("gabled", "mansard"):
        out["neigung"] = round(statistics.median(r[1] for r in fall))
        out["first"] = round(max(r[0] for _, r in prof), 2)
    if dach == "giebel":
        out["first"] = out["hoch"]
    out["traufe"] = round(eave, 2)
    out["dach"] = dach
    return out


GROUND = 4.4                    # Erdgeschoss mit Drempel


def floors_of(eave, storey=3.2):
    """Geschosse aus der Traufhöhe; `storey` ist die Geschosshöhe der Nachbarn, deren Geschosse gesehen oder kartiert sind."""
    return 1 if eave < 4.6 else max(2, round((eave - GROUND) / storey) + 1)


def guess_floors(out):
    """Fehlende Geschosse schätzen: hohe Altbau-Geschosse stehen selten allein, also zählt der Median der bekannten Häuser derselben Straße."""
    known = collections.defaultdict(list)
    for h in out:
        if "geschosse" in h and "traufe" in h and h["geschosse"][0] >= 3 and h["traufe"][1] == "gemessen":
            step = (h["traufe"][0] - GROUND) / (h["geschosse"][0] - 1)
            if 2.6 < step < 4.3:
                for s in h["strasse"]:
                    known[s].append(step)
    for h in out:
        if "geschosse" not in h and "traufe" in h:
            steps = [statistics.median(known[s]) for s in h["strasse"] if len(known[s]) >= 3]
            h["geschosse"] = [floors_of(h["traufe"][0], statistics.mean(steps) if steps else 3.2), "geschätzt", "lod2"]


def known_fronts(houses):
    """Was die Soll-Liste der Läden und die Fotos des Spielers schon über Häuser sagen: Nummer des Hausteils -> Angaben."""
    import houses as hs
    out = collections.defaultdict(dict)
    for t in houses.targets:
        k, f = houses.part_at(t["lage"]), t["fassade"]
        if k is not None:
            if "gesehen" not in (f.get("sicherheit") or ""):
                continue                                   # der Rest der Liste ist aus Karten oder geraten
            if f.get("geschosse"):
                out[k]["geschosse"] = [int(f["geschosse"]), "gesehen", "laeden-soll"]
            if f.get("farbe"):
                out[k]["farbe"] = [f["farbe"], "gesehen", "laeden-soll"]
    for at, spec in hs.HAND:
        k = houses.part_at(at)
        if k is not None:
            out[k]["geschosse"] = [spec["floors"], "gesehen", "spielerfoto"]
            out[k]["farbe"] = ["#%02x%02x%02x" % spec["rgb"], "gesehen", "spielerfoto"]
    return out


def collect(name, frame, area, cache):
    import build_world as bw
    data = bw.load_kiez(name)
    data["buildings"] = [b for b in data["buildings"] if not bw.to_poly(b).contains(Point(-4.5, -62.5))]
    bw.build_buildings(data, {"Severinstorburg"}, plan_only=True)
    houses, plans, _, _ = bw.BUILD_EXTRAS["houses"]
    grown = (area[0] - 40, area[1] - 40, area[2] + 40, area[3] + 40)
    roofs = Roofs(geo.buildings(frame, grown, cache))
    osm = geo.osm(frame, area, cache)
    addr = geo.addresses(frame, area, cache)
    seen_file = KIEZ / f"{name}-gesehen.json"
    seen = json.loads(seen_file.read_text(encoding="utf-8"))["haeuser"] if seen_file.exists() else {}
    shapes = [(Polygon(w["line"]), w["tags"]) for w in osm["ways"] if ("building" in w["tags"] or "building:part" in w["tags"]) and len(w["line"]) > 3]
    shapes = [(s if s.is_valid else s.buffer(0), t) for s, t in shapes]
    otree = STRtree([s for s, _ in shapes])
    listed = {(d["street"], d["nr"]): d for d in geo.denkmaeler(DISTRICTS.get(name, []), addr, cache)}
    by_house = collections.defaultdict(list)
    for a in addr:
        k = houses.part_at((a["x"], a["y"]), 3.0)
        if k is not None:
            by_house[k].append(a)
    soll = known_fronts(houses)
    out = []
    for k, h in enumerate(plans):
        ring = list(h.part.exterior.coords)[:-1]
        if h.use_gable:
            ring = bw.insert_crossings(ring, h.tval)      # dieselbe Zählung der Wände wie in build_world.py
        fronts = []
        for i, street in h.fronts.items():
            p, q = ring[i], ring[(i + 1) % len(ring)]
            fronts.append((p, q, bw.wall_normal(h.part, p, q, math.dist(p, q))))
        facts = {}
        m = measure(h.part, fronts, roofs)
        if m:
            for key in ("traufe", "dach", "first", "knick", "neigung", "staffel"):
                if key in m:
                    facts[key] = [m[key], "gemessen", "lod2"]
        for i in otree.query(h.part):
            s, t = shapes[i]
            if s.intersection(h.part).area > 0.6 * h.part.area and str(t.get("building:levels", "")).isdigit():
                facts["geschosse"] = [int(t["building:levels"]), "kartiert", "osm"]
        for key, v in soll.get(k, {}).items():
            facts[key] = v
        nrs = sorted({(a["street"], a["nr"]) for a in by_house[k]})
        for street, nr in nrs:
            if (street, nr) in listed and WOHNHAUS.search(listed[(street, nr)]["art"]):
                facts["denkmal"] = [listed[(street, nr)]["jahr"] or 0, "kartiert", "denkmalliste"]
            hit = seen.get(f"{street} {nr}")
            if hit:
                for key, v in hit.items():
                    if key not in ("quelle", "notiz") and not (hit.get("teil") and key in facts and facts[key][1] == "gesehen"):      # Fotos des Spielers gehen vor
                        facts[key] = [v, "gesehen", hit["quelle"]]
        if facts:
            c = h.part.representative_point()
            out.append({"x": round(c.x, 1), "y": round(c.y, 1), "adresse": [f"{s} {n}" for s, n in nrs], "strasse": sorted(set(h.fronts.values())), **facts})
    guess_floors(out)
    return out, plans


# Denkmallisten dieser Stadtteile; nur Wohn- und Geschäftshäuser sagen etwas über eine Fassade (keine Tore, Mauern, Alleen)
DISTRICTS = {"suedstadt": ["Neustadt-Süd", "Altstadt-Süd"]}
WOHNHAUS = re.compile(r"wohn|geschäft|miets|haus", re.I)


def main():
    opts = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
    name = opts.get("name", "suedstadt")
    path = KIEZ / f"{name}-haeuser.json"
    if "strasse" in opts:
        for h in json.loads(path.read_text(encoding="utf-8"))["haeuser"]:
            if opts["strasse"] in h["strasse"]:
                print(", ".join(h["adresse"]) or "ohne Nummer", {k: v[0] for k, v in h.items() if isinstance(v, list) and k not in ("adresse", "strasse")})
        return
    from kiez_data import AREA
    out, plans = collect(name, geo.Frame(), AREA, opts.get("cache", geo.CACHE))
    head = {"source": "Geobasis NRW LoD2 und Gebäudereferenzen (dl-de/zero-2-0), © OpenStreetMap-Mitwirkende (ODbL 1.0), Denkmallisten der Wikipedia (CC BY-SA 4.0), Fotos nur angesehen (docs/strassenfotos.md)",
            "form": "[Wert, Sicherheit, Quelle]"}
    path.write_text(json.dumps(head, ensure_ascii=False)[:-1] + ',\n"haeuser":[\n' + ",\n".join(json.dumps(h, ensure_ascii=False, separators=(",", ":")) for h in out) + "\n]}\n", encoding="utf-8")
    street = [h for h in out if h["strasse"]]
    front_total = sum(1 for p in plans if p.fronts)
    sure = collections.Counter(v[1] for h in street for k, v in h.items() if isinstance(v, list) and k not in ("adresse", "strasse"))
    print(f"{len(out)} von {len(plans)} Hausteilen mit Angaben, davon {len(street)} von {front_total} an einer Straße")
    print("  Angaben an der Straße:", dict(sure))
    print("  Dach:", dict(collections.Counter(h["dach"][0] for h in street if "dach" in h)))
    old = [(p.eave, p.floors) for p in plans if p.fronts]
    print("  Geschosse gemessen:", sorted(collections.Counter(h["geschosse"][0] for h in street if "geschosse" in h).items()), "bisher:", sorted(collections.Counter(f for _, f in old).items()))


if __name__ == "__main__":
    main()
