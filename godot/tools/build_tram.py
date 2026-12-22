#!/usr/bin/env python3
"""Gleisdaten der fahrenden Stadtbahn (Auftrag 54, Teil Bahn): schreibt godot/data/tram.json.

  python3 godot/tools/build_tram.py

Je Gleis die Mittellinie als Linienzug (Godot-Koordinaten, Höhe = Schienenkopf) mit Bogenlänge, Fahrtrichtung, dem Haltepunkt
(Strecke s der Zugspitze, so dass der Zug längs am Bahnsteig steht), einer Tempo-Grenze je 2 m (in Kurven langsamer) und
einem Auslauf von EXT Metern an beiden Enden (gerade verlängert), in dem Züge erscheinen und verschwinden (hinter dem Kartenrand).

Die Linien sind dieselben wie beim Bau der Welt: `straighten_stop` zieht die Gleise am Halt gerade (wie in build_world.py),
`long_rails` nimmt die beiden langen Gleise. Der Fahrdraht (placement["stops"]["wires"]) liegt auf denselben Linien; das Skript
misst die größte Abweichung von Linie und Draht und den Abstand der stehenden Bahn zum Bahnsteig.

Deterministisch: gleiche Eingabe, gleiche Ausgabe. Alle Maße in Metern, Koordinaten wie `WorldBuilder.at` (x, Höhe, z = -y).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kiez_data import load_kiez  # noqa: E402
from stops import STOP, TRAM_HALF, long_rails, stop_span, straighten_stop  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data" / "tram.json"
PLACEMENT = ROOT / "data" / "placement.json"

RAIL_Y = 0.045               # Schienenkopf (RAIL_H in build_world.py)
EXT = 75.0                   # Auslauf hinter dem Kartenrand, länger als der Zug (58,5 m)
VMAX = 12.0                  # Höchsttempo auf der Geraden (m/s, 43 km/h; gerafft wie im Browser-Spiel, transit/tramPlan)
A_LAT = 1.1                  # größte Querbeschleunigung in Kurven (m/s²): v <= sqrt(A_LAT * R)
V_MIN = 3.0                  # nie langsamer als das in einer Kurve
CURV_WINDOW = 9.0            # Abstand der drei Punkte für den Kurvenradius (m)
SPEED_STEP = 2.0             # Abstand der Tempo-Grenzen (m)
TRAIN_LEN = 58.5             # zwei Wagen mit Kupplung: 2 x 29,0 + 0,5 (data/transit_layout.json)


def unit(dx: float, dy: float) -> tuple[float, float]:
    n = math.hypot(dx, dy) or 1.0
    return dx / n, dy / n


def extend(line: LineString, ext: float) -> list[tuple[float, float]]:
    """Linienzug mit geraden Verlängerungen an beiden Enden."""
    pts = list(line.coords)
    sx, sy = unit(pts[0][0] - pts[1][0], pts[0][1] - pts[1][1])
    ex, ey = unit(pts[-1][0] - pts[-2][0], pts[-1][1] - pts[-2][1])
    head = (pts[0][0] + sx * ext, pts[0][1] + sy * ext)
    tail = (pts[-1][0] + ex * ext, pts[-1][1] + ey * ext)
    return [head] + pts + [tail]


def radius(line: LineString, s: float) -> float:
    a = line.interpolate(max(s - CURV_WINDOW, 0.0))
    b = line.interpolate(s)
    c = line.interpolate(min(s + CURV_WINDOW, line.length))
    ab, bc, ca = a.distance(b), b.distance(c), c.distance(a)
    area2 = abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y))
    if area2 < 1e-6 or ab * bc * ca < 1e-9:
        return 1e9
    return ab * bc * ca / (2 * area2)


def speed_limits(line: LineString) -> list[float]:
    """Tempo-Grenze je SPEED_STEP: aus dem Kurvenradius, dann so geglättet, dass sich die Grenze nicht sprunghaft ändert."""
    n = int(line.length // SPEED_STEP) + 1
    lim = []
    for i in range(n):
        r = radius(line, i * SPEED_STEP)
        lim.append(max(V_MIN, min(VMAX, math.sqrt(A_LAT * r))))
    # Mit Tempo-Anpassung (Bremsen vor langsameren Stücken) rechnet die Simulation selbst; hier nur ein Minimum über ±4 m.
    out = [min(lim[max(0, i - 2): i + 3]) for i in range(n)]
    return [round(v, 2) for v in out]


def all_stops(line: LineString, polys: list[Polygon], names: list[str], main_head: float) -> list[dict]:
    """Alle Halte eines Gleises (Auftrag 56): jede Bahnsteigfläche, deren Kante am Gleis liegt, wird auf die Linie projiziert;
    Flächen, die sich längs berühren (Lücke unter 6 m), sind ein Halt. Der Haupthalt behält seinen Haltepunkt."""
    spans = []
    for k, p in enumerate(polys):
        if p.area < 5.0 or p.distance(line) > TRAM_HALF + 0.6:
            continue
        ps = [line.project(Point(c)) for c in p.exterior.coords if line.distance(Point(c)) < 9.0]
        if ps:
            m = (min(ps) + max(ps)) * 0.5
            q0, q1 = line.interpolate(m), line.interpolate(m + 0.5)
            c = p.centroid
            cross = (q1.x - q0.x) * (c.y - q0.y) - (q1.y - q0.y) * (c.x - q0.x)
            spans.append([min(ps), max(ps), names[k] if k < len(names) else "", -1 if cross > 0 else 1])   # +1 = rechts der Fahrtrichtung
    spans.sort()
    groups: list[list] = []
    for sp in spans:
        if groups and sp[0] - groups[-1][1] < 6.0 and sp[3] == groups[-1][3]:
            groups[-1][1] = max(groups[-1][1], sp[1])
            groups[-1][2] = groups[-1][2] or sp[2]
        else:
            groups.append(list(sp))
    out = []
    for a, b, name, side in groups:
        main = a - 1.0 <= main_head <= b + 1.5
        # Spitze 1 m vor dem Bahnsteigende; auf langen Bahnsteigen steht der Zug in der Mitte
        head = main_head if main else min(b - 1.0, (a + b) * 0.5 + TRAIN_LEN * 0.5)
        if b - a < 20.0:
            continue                       # zu kurz für einen Halt (Rest einer Rampe)
        out.append({"s": round(head + EXT, 3), "platform": [round(a + EXT, 2), round(b + EXT, 2)], "name": name, "side": side, "main": main})
    if not any(o["main"] for o in out):
        out.append({"s": round(main_head + EXT, 3), "platform": [0.0, 0.0], "name": "", "side": 1, "main": True})
        out.sort(key=lambda o: o["s"])
    return out


def main() -> None:
    data = load_kiez()
    axes = straighten_stop(data["roads"])
    lines = long_rails(data["roads"])
    placement = json.loads(PLACEMENT.read_text(encoding="utf-8"))
    wires = placement["stops"]["wires"]
    plat_polys = [Polygon(list(zip(p[0::2], p[1::2]))) for p in placement["stops"]["platforms"]]
    plat_union = unary_union([p.buffer(0) for p in plat_polys if p.area > 0])

    tracks = []
    report = []
    for ti, line in enumerate(lines):
        frm, to, mid = stop_span(line)
        ext_pts = extend(line, EXT)
        eline = LineString(ext_pts)
        # Spitze des Zuges am Bahnsteigende (1 m vor dem Ende); der Zug steht dahinter bis fast zum Anfang des Bahnsteigs
        head_s = to - 1.0
        stop_s = head_s + EXT
        points = []
        s_list = []
        for x, y in ext_pts:
            points.append([round(x, 3), RAIL_Y, round(-y, 3)])
            s_list.append(round(eline.project(Point(x, y)), 3))
        limits = speed_limits(eline)
        # Abweichung des Fahrdrahts (6-m-Sehnen) von der Linie
        wire = wires[ti]
        wpts = [(wire[k * 3], -wire[k * 3 + 2]) for k in range(len(wire) // 3)]
        dev_wire = max(eline.distance(Point(p)) for p in wpts)
        # Abweichung der Wirkstrecke zur Wirklinie: die Sehne zwischen Drahtpunkten zur Linie
        wl = LineString(wpts)
        dev_chord = max(Point(c).distance(wl) for c in line.coords if wl.project(Point(c)) < wl.length - 0.1)
        # stehender Zug: Rechteck entlang der Linie (Spitze bei head_s, Länge TRAIN_LEN, halbe Breite TRAM_HALF)
        n = 40
        left, right = [], []
        for k in range(n + 1):
            s = head_s - TRAIN_LEN * k / n
            a = line.interpolate(max(s, 0.0))
            b = line.interpolate(min(max(s, 0.0) + 0.5, line.length))
            dx, dy = unit(b.x - a.x, b.y - a.y)
            left.append((a.x - dy * TRAM_HALF, a.y + dx * TRAM_HALF))
            right.append((a.x + dy * TRAM_HALF, a.y - dx * TRAM_HALF))
        body = Polygon(left + right[::-1])
        gap = body.distance(plat_union)
        # Bahnsteig (nur die Fläche in Fahrtrichtung rechts) längs des Gleises: von wo bis wo
        near = [p for p in plat_polys if p.distance(Point(*[line.interpolate(mid).x, line.interpolate(mid).y])) < 4.0]
        spans = []
        for p in near:
            ps = [line.project(Point(c)) for c in p.exterior.coords]
            spans.append((min(ps), max(ps)))
        plat_from = min(sp[0] for sp in spans) if spans else frm
        plat_to = max(sp[1] for sp in spans) if spans else to
        tail_s = head_s - TRAIN_LEN
        halts = all_stops(line, plat_polys, placement["stops"].get("names", []), head_s)
        tracks.append({
            "id": ti,
            "name": ["west", "ost"][ti] if len(lines) == 2 else str(ti),
            "length": round(eline.length, 3),
            "ext": EXT,
            "points": points,
            "s": s_list,
            "stop_s": round(stop_s, 3),
            "platform": [round(plat_from + EXT, 2), round(plat_to + EXT, 2)],
            "stops": halts,
            "speed_step": SPEED_STEP,
            "vlim": limits,
        })
        report.append(
            f"  Gleis {ti}: {len(points)} Punkte, Länge {eline.length:.1f} m (davon {2 * EXT:.0f} m Auslauf), "
            f"Haltepunkt s={stop_s:.1f} (Spitze), Bahnsteig {plat_from:.1f}..{plat_to:.1f}, Zug {tail_s:.1f}..{head_s:.1f}, "
            f"Abweichung Fahrdraht {dev_wire * 100:.1f} cm (Sehnen {dev_chord * 100:.1f} cm), Spalt Zug-Bahnsteig {gap * 100:.1f} cm, "
            f"Tempo {min(limits):.1f}..{max(limits):.1f} m/s, {len(halts)} Halt(e)")
        if tail_s < plat_from - 0.5 or head_s > plat_to + 0.5:
            report.append(f"  WARNUNG Gleis {ti}: Zug steht über den Bahnsteig hinaus ({tail_s:.1f}..{head_s:.1f} gegen {plat_from:.1f}..{plat_to:.1f})")
        if abs(gap - 0.085) > 0.04:
            report.append(f"  WARNUNG Gleis {ti}: Spalt zum Bahnsteig {gap * 100:.1f} cm, Soll 5 bis 12 cm")

    out = {
        "version": 1,
        "rail_y": RAIL_Y,
        "half_width": TRAM_HALF,
        "train_length": TRAIN_LEN,
        "vmax": VMAX,
        "stop_point": list(STOP),
        "tracks": tracks,
    }
    OUT.write_text(json.dumps(out, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{OUT.relative_to(ROOT.parent)}: {len(tracks)} Gleise, {OUT.stat().st_size / 1024:.1f} KB")
    print("\n".join(report))
    print("Gleise gerade gezogen: " + "; ".join(f"Mitte ({x}, {y}) Richtung {a}°" for x, y, a in axes))


if __name__ == "__main__":
    main()
