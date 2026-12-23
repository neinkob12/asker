"""Was hat welche Straße? (Auftrag 65) Zählt je Straße und je 100 m, was in der gebauten Welt steht, damit man sieht, wo der Rest der
Karte hinter dem Platz und der Severinstraße zurückliegt. Liest nur, baut nichts.
  python3 tools/measure_streets.py [--csv=datei] [--min=60]
Zugeordnet wird jedes Ding der nächsten benannten Straße (höchstens 22 m entfernt).
"""
import collections
import csv
import json
import math
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import build_world as bw  # noqa: E402

DATA = Path(__file__).resolve().parents[1] / "data"
ORDER = ["Chlodwigplatz", "Severinstraße", "Bonner Straße", "Karolingerring", "Ubierring", "Merowingerstraße", "Elsaßstraße", "Alteburger Straße"]
COLUMNS = ["laeden", "baum", "auto", "laterne", "tonne", "bank", "kuebel", "raeder", "kasten", "poller", "sonst", "zier", "kleinteil"]
GROUP = {"lantern": "laterne", "litter": "tonne", "bench": "bank", "planter": "kuebel", "planter2": "kuebel", "planterbox": "kuebel", "bikestand": "raeder",
         "veh_bike": "raeder", "cabinet": "kasten", "bollard": "poller", "manhole": ""}


def measure(least=60.0):
    """Zeilen [Straße, Länge, Werte je 100 m in der Reihenfolge von COLUMNS]."""
    data = bw.load_kiez()
    pl = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    area = box(*bw.AREA)
    lines, names, length = [], [], collections.Counter()
    for r in data["roads"]:
        if not r.get("name") or r["class"] not in bw.VEHICLE_CLASSES + ("pedestrian",):
            continue
        line = LineString(list(zip(r["line"][0::2], r["line"][1::2]))).intersection(area)
        if line.is_empty:
            continue
        lines.append(line)
        names.append(r["name"])
        length[r["name"]] += line.length
    tree = STRtree(lines)

    def street(x, y):
        near = tree.query_nearest(Point(x, y), max_distance=22.0)
        return names[near[0]] if len(near) else None
    n = collections.defaultdict(collections.Counter)

    def add(x, y, col):
        s = street(x, y)
        if s and col:
            n[s][col] += 1
    for p in pl["props"]:
        add(p["x"], p["y"], GROUP.get(p["model"], "sonst"))
    for p in pl["trees"]:
        add(p["x"], p["y"], "baum")
    for p in pl["cars"]:
        add(p["x"], p["y"], "auto")
    for p in pl["shop_slots"]:
        add(p["x"], p["y"], "laeden")
    for p in pl["facade"]:
        add(p[1], -p[3], "zier")
    for _, x, y, *_ in pl["shopfront"]["items"]:
        s = street(x, y)
        if s:
            n[s]["kleinteil"] += 1
    rows = [s for s in ORDER if s in length] + [s for s, l in length.most_common() if s not in ORDER and l >= least]
    return [[s, length[s]] + [n[s][c] / length[s] * 100.0 for c in COLUMNS] for s in rows]


def main():
    opts = dict(a.lstrip("-").split("=", 1) for a in sys.argv[1:] if "=" in a)
    rows = measure(float(opts.get("min", 60)))
    print("Dinge je 100 m Straße\n%-26s %6s " % ("Straße", "Länge") + " ".join("%9s" % c for c in COLUMNS))
    out = []
    for s, ln, *vals in rows:
        out.append([s, round(ln)] + [round(v, 1) for v in vals])
        print("%-26s %6.0f " % (s, ln) + " ".join("%9.1f" % v for v in vals))
    if "csv" in opts:
        with open(opts["csv"], "w", newline="", encoding="utf-8") as f:
            csv.writer(f).writerows([["strasse", "laenge"] + COLUMNS] + out)


if __name__ == "__main__":
    main()
