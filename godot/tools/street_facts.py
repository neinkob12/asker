"""Steckbrief je Straße aus OpenStreetMap (Auftrag 66, docs/strassenfotos.md): Parken, Radweg, Belag, Bäume, Laternen, Bügel, Papierkörbe.

  python3 tools/street_facts.py [--name=suedstadt] [--strasse="Bonner Straße"]      mit --strasse nur anzeigen

Schreibt tools/kiez/<name>-strassen.json: je Straße die Abschnitte der Fahrbahn mit ihren Angaben (links und rechts in Zeichenrichtung) und die
Lage der Dinge, die jemand vor Ort kartiert hat. Alles ist „kartiert“; was fehlt, steht nicht da. Fehlende Dinge heißen nur „nicht
eingetragen“, nicht „gibt es nicht“ (`dicht` sagt, ob die Straße überhaupt gründlich erfasst ist).
"""
from __future__ import annotations

import collections
import json
import sys
from pathlib import Path

from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import geo_sources as geo  # noqa: E402

KIEZ = Path(__file__).resolve().parent / "kiez"
ROADS = ("primary", "secondary", "tertiary", "residential", "living_street", "pedestrian", "unclassified")
THINGS = {("natural", "tree"): "baum", ("highway", "street_lamp"): "laterne", ("amenity", "bicycle_parking"): "buegel", ("amenity", "waste_basket"): "papierkorb",
          ("amenity", "bench"): "bank", ("barrier", "bollard"): "poller", ("amenity", "vending_machine"): "automat", ("amenity", "post_box"): "briefkasten",
          ("highway", "crossing"): "uebergang", ("highway", "traffic_signals"): "ampel", ("advertising", "column"): "litfass"}
REACH = 14.0


def sided(tags, base, side, sub=""):
    """OSM schreibt Angaben für beide Seiten (`:both`) oder je Seite."""
    for key in (f"{base}:{side}{sub}", f"{base}:both{sub}", f"{base}{sub}" if base != "parking" else ""):
        if key and key in tags:
            return tags[key]
    return None


def section(w):
    t = w["tags"]
    out = {"linie": [[round(x, 1), round(y, 1)] for x, y in w["line"]], "klasse": t["highway"]}
    for src, dst in (("surface", "belag"), ("width", "breite"), ("lanes", "spuren"), ("maxspeed", "tempo"), ("oneway", "einbahn"), ("lit", "licht")):
        if src in t:
            out[dst] = t[src]
    for side, name in (("left", "links"), ("right", "rechts")):
        s = {}
        for key, val in (("parken", sided(t, "parking", side)), ("aufstellung", sided(t, "parking", side, ":orientation")), ("rad", sided(t, "cycleway", side)),
                         ("radart", sided(t, "cycleway", side, ":lane")), ("gehweg", sided(t, "sidewalk", side, ":surface"))):
            if val:
                s[key] = val
        if s:
            out[name] = s
    return out


def collect(frame, area, cache):
    osm = geo.osm(frame, area, cache)
    roads = collections.defaultdict(list)
    for w in osm["ways"]:
        if w["tags"].get("highway") in ROADS and w["tags"].get("name") and len(w["line"]) > 1:
            roads[w["tags"]["name"]].append(w)
    lines = [(LineString(w["line"]), n) for n, ws in roads.items() for w in ws]
    tree = STRtree([ln for ln, _ in lines])
    things = collections.defaultdict(lambda: collections.defaultdict(list))
    for n in osm["nodes"]:
        kind = next((v for (k, t), v in THINGS.items() if n["tags"].get(k) == t), None)
        if not kind:
            continue
        p = Point(n["x"], n["y"])
        i = int(tree.nearest(p))
        if lines[i][0].distance(p) < REACH:
            at = [round(n["x"], 1), round(n["y"], 1)]
            if kind == "buegel" and str(n["tags"].get("capacity", "")).isdigit():
                at.append(int(n["tags"]["capacity"]))
            things[lines[i][1]][kind].append(at)
    out = {}
    for name in sorted(roads):
        length = sum(LineString(w["line"]).length for w in roads[name])
        found = {k: sorted(v) for k, v in sorted(things[name].items())}
        out[name] = {"laenge": round(length), "dicht": round(sum(len(v) for v in found.values()) * 100 / max(length, 1), 1),
                     "abschnitte": [section(w) for w in sorted(roads[name], key=lambda w: (w["line"][0][0], w["line"][0][1]))], "dinge": found}
    return out


def share(street, side_key):
    """Anteil der Straßenlänge je Angabe, über beide Seiten."""
    c, total = collections.Counter(), 0.0
    for a in street["abschnitte"]:
        ln = LineString(a["linie"]).length
        for side in ("links", "rechts"):
            c[a.get(side, {}).get(side_key, "?")] += ln
            total += ln
    return {k: round(v / total, 2) for k, v in c.most_common()}


def main():
    opts = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
    name = opts.get("name", "suedstadt")
    path = KIEZ / f"{name}-strassen.json"
    if "strasse" not in opts:
        from kiez_data import AREA
        data = collect(geo.Frame(), AREA, opts.get("cache", geo.CACHE))
        rows = ",\n".join(f"{json.dumps(k, ensure_ascii=False)}:{json.dumps(v, ensure_ascii=False, separators=(',', ':'))}" for k, v in data.items())
        path.write_text('{"source":"© OpenStreetMap-Mitwirkende (ODbL 1.0)","strassen":{\n' + rows + "\n}}\n", encoding="utf-8")
    streets = json.loads(path.read_text(encoding="utf-8"))["strassen"]
    known = 0
    for k, v in streets.items():
        if "strasse" in opts and k != opts["strasse"]:
            continue
        p = share(v, "parken")
        known += p.get("?", 0) < 0.5
        if "strasse" in opts or v["laenge"] > 250:
            print(f"{k:24s} {v['laenge']:5d} m  Parken {p}  Rad {share(v, 'rad')}  " + ", ".join(f"{a} {len(b)}" for a, b in v["dinge"].items()))
    print(f"{len(streets)} Straßen, bei {known} ist das Parken überwiegend kartiert")


if __name__ == "__main__":
    main()
