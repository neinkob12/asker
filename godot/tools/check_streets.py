"""Prüft, ob jede wichtige Straße eingerichtet ist und nichts im Weg steht (Auftrag 65, Regeln in street_dress.py). Liest nur die gebaute Welt.
  python3 tools/check_streets.py          Fehlercode 1, wenn etwas nicht stimmt
"""
import json
import math
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import build_street_net as net  # noqa: E402
import build_world as bw  # noqa: E402
import measure_streets as ms  # noqa: E402
import passage  # noqa: E402
import street_dress as sd  # noqa: E402

# Mindestens so viel je 100 m Straße (Auftrag 65: „wie am Platz und in der Severinstraße“)
WANTED = {
    "Bonner Straße": {"baum": 2.5, "auto": 8, "raeder": 3, "laterne": 2},
    "Karolingerring": {"baum": 3.5, "auto": 2, "raeder": 2, "laterne": 2},
    "Ubierring": {"baum": 3, "auto": 1.2, "raeder": 2, "laterne": 2},
    "Merowingerstraße": {"baum": 2.5, "auto": 4, "raeder": 3, "laterne": 1.5},
    "Elsaßstraße": {"baum": 1.5, "auto": 5, "raeder": 2, "laterne": 1.5},
    "Alteburger Straße": {"baum": 2.5, "auto": 5, "raeder": 2.5, "laterne": 1.5},
    "Agrippinaufer": {"baum": 4, "raeder": 1, "laterne": 2},
}
BOLLARDS_MAX = 1300             # jeder Poller ist ein fester Körper
bad = good = 0


def check(ok, text):
    global bad, good
    good, bad = good + bool(ok), bad + (not ok)
    if not ok:
        print("  FEHLER " + text)


def car_box(c, grow=0.0):
    ln, wd = bw.CAR_SIZE[c["model"]]
    ux, uy = math.cos(c["yaw"]), math.sin(c["yaw"])
    a = LineString([(c["x"] - ux * (ln / 2 + grow), c["y"] - uy * (ln / 2 + grow)), (c["x"] + ux * (ln / 2 + grow), c["y"] + uy * (ln / 2 + grow))])
    return a.buffer(wd / 2 + grow, cap_style="flat")


def main():
    rows = {r[0]: dict(zip(ms.COLUMNS, r[2:]), laenge=r[1]) for r in ms.measure(100.0)}
    for name, wanted in WANTED.items():
        for col, least in wanted.items():
            check(rows[name][col] >= least, f"{name}: {col} {rows[name][col]:.1f} je 100 m, gewollt mindestens {least}")
    empty = [n for n, r in rows.items() if r["laenge"] > 150 and r["baum"] + r["auto"] + r["raeder"] < 2.0 and n not in ("Severinstraße",)]
    check(len(empty) <= 3, "kahle Straßen (kaum Baum, Auto, Rad): " + ", ".join(empty))
    pl = json.loads((ms.DATA / "placement.json").read_text(encoding="utf-8"))
    props = [p for p in pl["props"] if p["model"] not in ("manhole", "drain")]
    things = [Point(p["x"], p["y"]) for p in props] + [Point(t["x"], t["y"]) for t in pl["trees"]]
    names = [p["model"] for p in props] + ["Baum"] * len(pl["trees"])
    tree = STRtree(things)
    for c in pl["cars"]:
        if c.get("bay"):
            hit = [names[k] for k in tree.query(car_box(c), predicate="intersects")]
            check(not hit, f"Auto in der Bucht ({c['x']:.1f}, {c['y']:.1f}) steht in: {hit}")
    data = bw.load_kiez()
    roads = [(r, LineString(list(zip(r["line"][0::2], r["line"][1::2])))) for r in data["roads"] if r["class"] in sd.DRIVE]
    rtree = STRtree([l.buffer(r["width"] / 2 - 0.05, cap_style="flat") for r, l in roads])
    area = box(*bw.AREA)
    count = {}
    for p in props:
        count[p["model"]] = count.get(p["model"], 0) + 1
        if p["model"] in ("sign_round", "sign_square", "sign_triangle", "ticket", "column", "planterbox", "bikestand", "bench"):
            q = Point(p["x"], p["y"])
            check(not len(rtree.query(q, predicate="intersects")), f"{p['model']} ({p['x']:.1f}, {p['y']:.1f}) steht auf der Fahrbahn")
            check(area.contains(q), f"{p['model']} ({p['x']:.1f}, {p['y']:.1f}) steht außerhalb der Karte")
    for m, least in (("bikestand", 500), ("planterbox", 60), ("ticket", 30), ("column", 8), ("sign_square", 40), ("sign_round", 80), ("sign_triangle", 10)):
        check(count.get(m, 0) >= least, f"nur {count.get(m, 0)} mal {m}, gewollt mindestens {least}")
    check(count.get("bollard", 0) <= BOLLARDS_MAX, f"{count.get('bollard', 0)} Poller, höchstens {BOLLARDS_MAX}")
    sacks = sum(1 for i in pl["shopfront"]["items"] if pl["shopfront"]["kinds"][i[0]] == "trashbags")
    check(sacks <= 90, f"{sacks} Müllhaufen an Hauswänden, höchstens 90")
    # Durchgang: Neben jedem Ding bleibt auf dem Gehweg eine Gasse von 0,9 m (passage.py)
    walk = net.walk_union(net.read_tiles([net.ROOT / "assets/world/walkable.glb"]))
    for k in passage.blocking(walk, passage.fixed_shapes(pl, pl["stops"], bw.car_rect), pl["props"]):
        check(False, f"{pl['props'][k]['model']} ({pl['props'][k]['x']:.1f}, {pl['props'][k]['y']:.1f}) versperrt den Gehweg, frei bleiben müssen {passage.WIDTH} m")
    check(True, "Durchgang")
    # Übergänge (Spielachsen: z = -y) bleiben frei; einer war schon vorher von einem Eimer verstellt
    crossings = json.loads((ms.DATA / "crossings.json").read_text(encoding="utf-8"))["crossings"]
    ptree = STRtree([Point(p["x"], p["y"]) for p in props])
    shut = [(round(a), round(-b)) for a, b, c, d, *_ in crossings if len(ptree.query(LineString([(a, -b), (c, -d)]).buffer(0.75, cap_style="flat"), predicate="intersects"))]
    check(len(shut) <= 3, f"{len(shut)} Übergänge verstellt: {shut[:8]}")
    check(len(crossings) >= 200, f"nur {len(crossings)} Übergänge")
    print(f"check_streets: {good + bad} Prüfungen, {bad} Fehler")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
