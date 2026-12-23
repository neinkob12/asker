#!/usr/bin/env python3
"""Läden ohne Ladebild (Auftrag 62 Teil B, Auftrag 65): Welche Räume stehen wirklich im Haus, wie groß sind sie und wo genau?

    python3 tools/build_shop_rooms.py [--bis=100] [--liste]     # nach build_shops.py, vor shop_city.py und build_facades.py --alles

Für jeden betretbaren Laden sucht das Skript den besten Raum: so nah wie möglich an der Größe, für die die Einrichtung seiner Art gemacht ist
(`KINDS`), ganz im eigenen Haus, ohne einen anderen Raum zu berühren, die echte Tür und möglichst alle Fenster davor. Ein Fenster ist
entweder ganz offen, oder es behält seine Auslage mit Rückwand (shop_fronts.py), dann steht dahinter die Wand des Raums. Nichts ist fest eingetragen: Ändert sich
die Karte, rechnet das Skript neu. Läden, für die sich nichts findet, bleiben bei der Taste E und stehen mit Grund in der Ausgabe.

Schreibt data/shop_rooms.json (liest scripts/shops/room_plan.gd) und data/fassaden_loecher.json (Öffnungen in den Hauswänden).

Raumkoordinaten: Mitte 0/0, +z zur Straße, +x nach rechts, wenn man von der Straße auf die Front schaut. Der Raum hat dieselbe Drehung wie die
Ladenfront. Seine Vorderwand (WALL dick) endet genau an der Hauswand.
"""
import json
import math
import sys

from shapely.geometry import Polygon
from shapely.ops import unary_union

from shop_fronts import DATA, HEAD, SILL, WALK, layout, load_fronts

WALL = 0.2               # Vorderwand des Raums
SIDE = 0.1               # Seiten- und Rückwand
HOLE_TOP = HEAD + 0.05   # Oberkante der Öffnung in der Hauswand
SLACK = 0.12             # so viel darf eine Seitenwand in die Brandmauer ragen (m)
CLEAR = 0.02             # Abstand der Innenseite zu jeder Hauswand
DOOR_SIDE = 0.12         # so viel Wand bleibt mindestens neben der Tür
STEP = 0.1

# Raumart -> Breite und Tiefe, für die sie eingerichtet ist (`RoomKit.width`, `RoomKit.depth`), kleinste und größte Breite, kleinste Tiefe,
# Höhe, Querweg vor der Theke (z, von der Mitte aus; die Räume halten ihn frei).
KINDS = {
    "apotheke": (4.8, 5.4, 3.6, 6.6, 4.6, 3.1, -0.15), "baeckerei": (5.6, 5.8, 4.0, 7.6, 4.8, 3.1, 0.25), "baeckerei_cafe": (9.0, 7.6, 8.2, 10.8, 6.6, 3.1, -0.4),
    "bank": (5.6, 6.4, 4.4, 7.8, 5.2, 3.1, -0.7), "blumen": (5.0, 5.4, 3.8, 6.8, 4.6, 2.9, -0.8), "buecher": (5.0, 5.8, 3.8, 7.0, 5.0, 3.1, -1.1),
    "cafe": (5.6, 6.6, 3.8, 7.8, 5.4, 3.1, -0.75), "doener": (4.6, 5.4, 3.9, 6.6, 4.8, 2.9, 0.0), "drogerie": (7.0, 7.2, 5.6, 9.4, 5.0, 3.1, -0.9),
    "elektro": (5.0, 5.4, 3.8, 7.2, 4.6, 3.1, -0.5), "fahrrad": (5.8, 6.4, 4.2, 7.6, 5.4, 3.1, -1.3), "friseur": (5.0, 5.8, 3.8, 7.2, 5.0, 3.1, -1.1),
    "haushalt": (7.4, 7.4, 5.4, 10.4, 6.0, 3.2, -1.0), "imbiss": (6.0, 7.0, 3.7, 7.8, 5.6, 3.0, -0.6), "kiosk": (3.8, 4.0, 3.4, 5.2, 3.8, 2.8, 0.5),
    "kleidung": (5.6, 6.2, 3.8, 7.8, 5.2, 3.1, -1.1), "kneipe": (7.0, 9.0, 4.6, 9.4, 6.0, 3.0, -1.6), "nudel": (6.5, 7.5, 3.7, 8.4, 6.0, 3.0, -1.0),
    "optiker": (4.6, 5.2, 3.8, 6.6, 4.6, 3.1, -0.3), "spaeti": (3.8, 4.6, 3.4, 5.4, 4.2, 2.8, -0.15), "supermarkt": (8.0, 9.0, 5.4, 10.4, 7.0, 3.1, 1.6),
    "waschsalon": (6.0, 8.0, 5.0, 8.0, 6.4, 3.1, -0.3),
}
# Auf welcher Seite die Tür die Einrichtung am wenigsten stört (+1 rechts, von der Straße gesehen). Sitzt sie deutlich auf der anderen, steht der
# Raum seitenverkehrt (`flip`, RoomKit.flipped). Gemessen mit tools/plan_shops.gd --spiegel=0|1.
DOOR_BEST = {"bank": 1, "doener": 1, "elektro": -1, "kiosk": -1, "kleidung": -1, "apotheke": 1, "friseur": 1, "nudel": 1, "baeckerei": -1, "kneipe": 1,
             "supermarkt": 1, "imbiss": -1, "blumen": 1, "spaeti": -1, "optiker": -1, "buecher": 1, "fahrrad": 1}
FLIP_FROM = 0.4
# Läden, die bei der Taste E bleiben, obwohl ein Raum passte: id -> Grund
KEEP_OLD = {}


def strip(there, a, b, back, front=0.0):
    return Polygon([there(a, front), there(b, front), there(b, back), there(a, back)])


def openings(spec, slot):
    """Türmitte, Türbreite und Fenster der Front (Front-Koordinaten)."""
    _, _, dx, dw, spans = layout({**spec, "nodoor": False}, slot["w"], slot["door_x"])
    return dx, dw, spans


def candidates(kind, dx, dw, spans, lo, hi):
    """Mögliche Räume als (Kosten, links, rechts, Tiefe, offene Fenster) in Front-Koordinaten, die billigsten zuerst."""
    w0, d0, wmin, wmax, dmin, _, _ = KINDS[kind]
    out = []
    # k Fenster links und n rechts der Tür sind offen, die übrigen behalten ihre Auslage
    left, right = [s for s in spans if s[1] <= dx][::-1], [s for s in spans if s[0] >= dx]
    edge = dw / 2 + DOOR_SIDE
    for k in range(len(left) + 1):
        for n in range(len(right) + 1):
            a_max = min(dx - edge, left[k - 1][0] - 0.03 if k else dx)
            b_min = max(dx + edge, right[n - 1][1] + 0.03 if n else dx)
            lost = sum(s[1] - s[0] for s in left[k:] + right[n:])
            seen = sum(s[1] - s[0] for s in left[:k] + right[:n])
            a = a_max
            while a >= lo - 1e-6:
                b = b_min
                while b <= hi + 1e-6:
                    w = b - a
                    if wmin <= w <= wmax:
                        off = abs(dx - (a + b) / 2)
                        wide = (w - w0) / w0
                        cost = (abs(wide) * (1.6 if wide < 0 else 0.5) + 0.06 * off + 0.35 * (off > w / 2 - 1.0)
                                + (0.7 * lost / max(lost + seen, 0.1) if spans else 0.0) + (0.8 if spans and seen < 0.8 else 0.0))
                        for q in range(round((d0 - dmin) / 0.2) + 1):
                            out.append((cost + q * 0.2 / d0 * 2.2, round(a, 3), round(b, 3), round(d0 - q * 0.2, 2), sorted(left[:k] + right[:n])))
                    b += STEP
                a -= STEP
    return sorted(out)


def plan():
    placement = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    kinds = {k["id"]: k for k in json.loads((DATA / "shop_kinds.json").read_text(encoding="utf-8"))["kinds"]}
    shops = json.loads((DATA / "shops.json").read_text(encoding="utf-8"))["shops"]
    slots = {s["key"]: s for s in placement["shop_slots"] if not s["side"]}
    specs = {f["key"]: f for f in load_fronts()}
    houses = [Polygon(list(zip(r[0::2], r[1::2]))).buffer(0) for r in placement["footprints"]]
    limit = next((float(a[6:]) for a in sys.argv if a.startswith("--bis=")), math.inf)
    todo, why = [], []
    for s in shops:
        kind = s.get("interior", kinds[s["kind"]].get("interior", ""))
        far = math.hypot(*s["door"])
        if not s.get("enterable") or kind not in KINDS or far > limit:
            continue
        if s["id"] not in slots or s["id"] in KEEP_OLD:
            why.append((s["id"], KEEP_OLD.get(s["id"], "keine Ladenfront in der Karte")))
            continue
        slot = slots[s["id"]]
        cx, cy = slot["c"]
        nx, ny = slot["n"]
        ax, ay = math.cos(slot["yaw"]), math.sin(slot["yaw"])
        todo.append((far, s["id"], kind, slot, lambda lx, lz, cx=cx, cy=cy, nx=nx, ny=ny, ax=ax, ay=ay: (cx + ax * lx + nx * lz, cy + ay * lx + ny * lz)))
    todo.sort(key=lambda t: t[0])
    # Hinter jeder Front ist ihr eigener Streifen reserviert, erst was übrig ist, darf der Nachbar nehmen
    own = {}
    for _, key, kind, slot, there in todo:
        own[key] = strip(there, -slot["w"] / 2, slot["w"] / 2, -(WALL + KINDS[kind][4]))
    done, rooms = [], []
    for far, key, kind, slot, there in todo:
        dx, dw, spans = openings(specs[key], slot)
        mouth = strip(there, -slot["w"] / 2, slot["w"] / 2, -1.5)
        house = max(houses, key=lambda h, m=mouth: h.intersection(m).area)
        free = house.buffer(SLACK, join_style="mitre")
        others = [b for b in done if b.intersects(free)] + [p.difference(own[key].buffer(0.02)).buffer(-0.02) for k, p in own.items() if k != key and k not in {r["id"] for r in rooms} and p.intersects(free)]
        blocked = unary_union(others) if others else Polygon()
        near = [h.buffer(CLEAR, join_style="mitre") for h in houses if h is not house and h.distance(mouth) < 14.0]
        best = None
        for cost, a, b, d, inside in candidates(kind, dx, dw, spans, dx - KINDS[kind][3], dx + KINDS[kind][3]):
            body = strip(there, a - SIDE, b + SIDE, -(WALL + d + SIDE))
            if body.difference(free).area > 0.02 or body.intersection(blocked).area > 0.02:
                continue
            # Innen gar nichts: Schon 1 cm Hauswand stünde als heller Streifen im Raum
            inner = strip(there, a, b, -(WALL + d), -WALL)
            if inner.difference(house.buffer(-CLEAR)).area > 0.001 or any(inner.intersects(h) for h in near):
                continue
            best = (cost, a, b, d, inside, body)
            break
        if best is None:
            why.append((key, f"{kind}: Haus zu klein oder zu schmal ({house.area:.0f} m², Front {slot['w']:.1f} m)"))
            continue
        cost, a, b, d, inside, body = best
        done.append(body)
        mid = (a + b) / 2
        ox, oy = there(mid, -(WALL + d / 2))
        ends = [dx - dw / 2, dx + dw / 2, *(k for q in inside for k in q)]
        w0, d0, _, _, _, h, lane = KINDS[kind]
        rooms.append({"id": key, "kind": kind, "x": round(ox, 3), "z": round(-oy, 3), "y": WALK, "yaw": round(slot["yaw"], 5), "w": round(b - a, 3), "d": d, "h": h,
                      "door_x": round(dx - mid, 3), "lane_z": round(lane + (d0 - d) / 2, 3), "door_w": dw, "frame": specs[key]["frame"],
                      "sill": round(SILL + 0.03 - WALK, 3), "head": round(HEAD - WALK, 3), "flip": abs(dx - mid) > FLIP_FROM and (dx - mid) * DOOR_BEST.get(kind, 0) < 0,
                      "spans": [[round(p - mid, 3), round(q - mid, 3)] for p, q in inside],
                      "hole": [[round(k, 3) for k in there(min(ends) - 0.02, 0)], [round(k, 3) for k in there(max(ends) + 0.02, 0)]]})
        if "--liste" in sys.argv:
            print(f"{far:4.0f} {key:38} {kind:12} {b - a:4.1f} x {d:3.1f} (Muster {w0} x {d0}), Tür {dx - mid:+.2f}, Fenster {len(inside)}/{len(spans)}, Kosten {cost:.2f}")
    return rooms, why


def main():
    rooms, why = plan()
    holes = [{"von": r["hole"][0], "bis": r["hole"][1], "y0": 0.0, "y1": round(HOLE_TOP, 2)} for r in rooms]
    text = ",\n".join("  " + json.dumps({k: v for k, v in r.items() if k != "hole"}, ensure_ascii=False) for r in rooms)
    (DATA / "shop_rooms.json").write_text(f'{{"wall": {WALL}, "side": {SIDE}, "rooms": [\n{text}\n]}}\n', encoding="utf-8")
    (DATA / "fassaden_loecher.json").write_text("[\n" + ",\n".join("  " + json.dumps(h) for h in holes) + "\n]\n", encoding="utf-8")
    print(f"{len(rooms)} Läden mit Raum im Haus, {len(why)} bleiben bei der Taste E")
    for key, reason in why:
        print(f"  {key}: {reason}")


def open_rooms():
    """Ladenkennung -> Raum, für alle Läden mit echtem Raum im Haus."""
    path = DATA / "shop_rooms.json"
    return {r["id"]: r for r in json.loads(path.read_text(encoding="utf-8"))["rooms"]} if path.exists() else {}


if __name__ == "__main__":
    main()
