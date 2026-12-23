#!/usr/bin/env python3
"""Läden ohne Ladebild (Auftrag 62, Teil B): Welche Räume stehen wirklich im Haus, und wo genau?

    python3 tools/build_shop_rooms.py       # nach build_shops.py, vor shop_city.py und build_facades.py --alles (docs/laeden.md)

Schreibt data/shop_rooms.json (Lage, Breite, Tür und Fenster je Raum; liest scripts/shops/room_plan.gd) und data/fassaden_loecher.json
(Öffnungen in den Hauswänden). Prüft, dass jeder Raum in seinen eigenen Grundriss passt; sonst bricht es ab.

Raumkoordinaten wie bisher: Mitte 0/0, +z zur Straße, +x nach rechts, wenn man von der Straße auf die Front schaut. Der Raum hat dieselbe
Drehung wie die Ladenfront (tools/shop_fronts.py). Seine Vorderwand (WALL dick) endet genau an der Hauswand.
"""
import json
import math

from shapely.geometry import Polygon

from shop_fronts import DATA, HEAD, SILL, WALK, layout, load_fronts

WALL = 0.2               # Vorderwand des Raums
SIDE = 0.1               # Seiten- und Rückwand
HOLE_TOP = HEAD + 0.05   # Oberkante der Öffnung in der Hauswand
SLACK = 0.12             # so viel darf eine Seitenwand in die Brandmauer ragen (m)

# Laden -> Raum: Breite, Tiefe und Höhe (müssen zur Datei in scripts/shops/interiors/kinds/ passen), Tür (Raumkoordinate).
# Die Breite deckt alle Fenster der Front ab, sonst sähe man durch die Scheibe auf eine Wand.
ROOMS = {
    "chlodwigplatz-9-kiosk": {"w": 4.9, "d": 4.0, "h": 2.8, "door_x": -1.67, "lane_z": 0.5, "lane_x": [-2.0, 1.1]},
    "chlodwigplatz-14-baeckerei": {"w": 6.3, "d": 5.8, "h": 3.1, "door_x": 0.0, "lane_z": 0.25, "lane_x": [-1.3, 1.4]},
    "chlodwigplatz-26-cafe": {"w": 7.4, "d": 6.6, "h": 3.1, "door_x": 0.0, "lane_z": -0.75, "lane_x": [-2.0, 2.0]},
}


def main():
    placement = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    slots = {s["key"]: s for s in placement["shop_slots"] if not s["side"]}
    specs = {f["key"]: f for f in load_fronts()}
    houses = [Polygon(list(zip(r[0::2], r[1::2]))).buffer(0) for r in placement["footprints"]]
    rooms, holes = [], []
    for key, r in ROOMS.items():
        s, f = slots[key], specs[key]
        w, _, dx, dw, spans = layout({**f, "nodoor": False}, s["w"], s["door_x"])
        cx, cy = s["c"]
        yaw, (nx, ny) = s["yaw"], s["n"]
        ax, ay = math.cos(yaw), math.sin(yaw)

        def there(lx, lz):          # Front-Koordinaten -> Daten (Ost, Nord)
            return cx + ax * lx + nx * lz, cy + ay * lx + ny * lz

        mid = dx - r["door_x"]                      # Raummitte in Front-Koordinaten
        back = -(WALL + r["d"])
        body = Polygon([there(mid + a, z) for a, z in ((-r["w"] / 2 - SIDE, 0), (r["w"] / 2 + SIDE, 0), (r["w"] / 2 + SIDE, back - SIDE), (-r["w"] / 2 - SIDE, back - SIDE))])
        house = max(houses, key=lambda h: h.intersection(body).area)
        over = body.difference(house.buffer(SLACK, join_style="mitre")).area
        if over > 0.02:
            raise SystemExit(f"{key}: Raum ragt {over:.2f} m² aus dem Haus")
        for a, b in spans:
            if a - mid < -r["w"] / 2 - 0.03 or b - mid > r["w"] / 2 + 0.03:
                raise SystemExit(f"{key}: Fenster {a:.2f} bis {b:.2f} breiter als der Raum")
        ox, oy = there(mid, -(WALL + r["d"] / 2))
        rooms.append({"id": key, "x": round(ox, 3), "z": round(-oy, 3), "y": WALK, "yaw": round(yaw, 5), "w": r["w"], "d": r["d"], "h": r["h"],
                      "door_x": r["door_x"], "lane_z": r["lane_z"], "lane_x": r["lane_x"], "door_w": dw, "frame": f["frame"], "sill": round(SILL + 0.03 - WALK, 3), "head": round(HEAD - WALK, 3),
                      "spans": [[round(a - mid, 3), round(b - mid, 3)] for a, b in spans]})
        ends = [dx - dw / 2, dx + dw / 2, *(k for q in spans for k in q)]
        p, q = there(min(ends) - 0.02, 0), there(max(ends) + 0.02, 0)
        holes.append({"von": [round(k, 3) for k in p], "bis": [round(k, 3) for k in q], "y0": 0.0, "y1": round(HOLE_TOP, 2)})
        print(f"{key}: {r['w']} x {r['d']} m, Öffnung {math.dist(p, q):.2f} m, Haus {house.area:.0f} m²")
    text = ",\n".join("  " + json.dumps(r, ensure_ascii=False) for r in rooms)
    (DATA / "shop_rooms.json").write_text(f'{{"wall": {WALL}, "side": {SIDE}, "rooms": [\n{text}\n]}}\n', encoding="utf-8")
    (DATA / "fassaden_loecher.json").write_text("[\n" + ",\n".join("  " + json.dumps(h) for h in holes) + "\n]\n", encoding="utf-8")


def open_keys():
    path = DATA / "shop_rooms.json"
    return {r["id"] for r in json.loads(path.read_text(encoding="utf-8"))["rooms"]} if path.exists() else set()


if __name__ == "__main__":
    main()
