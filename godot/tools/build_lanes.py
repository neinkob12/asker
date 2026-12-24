"""Baut das Spurnetz für den Straßenverkehr: godot/data/lanes.json (Auftrag 54, Teil Verkehr).

Aufruf:  python3 godot/tools/build_lanes.py          (deterministisch, druckt eine kurze Statistik)

Vorbild ist das Browserspiel (src/game3d/life/lanes.ts, curves.ts, clearance.ts, railZones.ts, busPlan.ts und
world/roadSpace.ts); die Regeln sind portiert, nicht Zeile für Zeile:
  * Spuren aus den Straßen der Klassen primary/secondary/tertiary/residential, Rechtsverkehr, Einbahnstraßen auf der rechten
    Hälfte der freien Fahrbahn. Die freie Fahrbahn ist Straßenbreite minus Parkstreifen (`roadSpace`), die Spur liegt mittig.
  * Wo Straßen sich treffen, verbinden Bögen mit stetiger Krümmung (quintische Hermite-Kurven, die Kreuzung wird ausgefahren,
    bis die Wagenecken auf der Fahrbahn bleiben) das Ende einer Spur mit dem Anfang der nächsten.
  * Je Bogen: Vorrang (Rang der Straße, Kreisel, Einfädeln), Konflikte mit anderen Bögen, Haltelinie.
  * Buslinien (Weg über die Spuren, Haltepunkte), Gleiszonen (wo eine Spur den Lichtraum der Bahn berührt), Ein- und Ausfahrten
    am Kartenrand.
  * Prüfung gegen die echten parkenden Autos (placement.json): keine Spur darf ein parkendes Auto streifen.
Koordinaten: gerechnet wird in Daten-Koordinaten (x Osten, y Norden), geschrieben wird in Godot-Koordinaten (x, z = -y).
"""
from __future__ import annotations

import json
import math
import multiprocessing
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lane_curves as lc  # noqa: E402
import numpy as np  # noqa: E402
import street_known  # noqa: E402
from kiez_data import AREA, in_area, load_kiez  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "lanes.json"
PLACEMENT = ROOT / "data" / "placement.json"
GROUND = ROOT / "assets" / "world" / "ground.glb"

DRIVE_CLASSES = {"primary", "secondary", "tertiary", "residential"}
PARKING_CLASSES = {"secondary", "tertiary", "residential", "living_street"}
CARRIAGEWAY = {"primary", "secondary", "tertiary", "residential", "living_street", "service"}
CRUISE = {"primary": 12.5, "secondary": 11.0, "tertiary": 10.0, "residential": 7.5}
RANK = {"primary": 5, "secondary": 4, "tertiary": 3, "residential": 2}
BUS_ROAD_NAMES = ["Bonner Straße"]

# roadSpace.ts
PARK_CURB_GAP = 0.22
PARK_CAR_WIDTH = 2.0
PARK_DEPTH = PARK_CURB_GAP + PARK_CAR_WIDTH
LANE_STRIP_MIN = 2.6
ONEWAY_STRIP_MIN = 3.1
PARK_MIN_LENGTH = 24.0
BIKE_CURB_GAP = 0.55
BIKE_DOOR_GAP = 0.9

# lanes.ts
SNAP = 2.5
CORNER_RADIUS = 10.0
CORNER_CUT = 0.25
TRIM_MIN = 5.0            # so weit vor dem Knoten endet eine Spur mindestens (geradeaus) ...
TRIM_MAX = 9.0            # ... und höchstens
TRIM_RADIUS = 9.0         # dazwischen so weit, dass ein Kreis mit diesem Radius in die Kurve passt
TRIM_SHARE = 0.40         # von einer kurzen Straße bleibt wenigstens ein kleines Stück Spur übrig
MIN_HOLD = 0.6
HOLD_CLEAR = 3.0
HOLD_MAX = 12.0
STOP_BACK = 2.0
RING_MAX = 150.0
LATERAL_ACCEL = 2.5
CURVE_STEP = 0.5
PATH_WIDTH = 3.4
LEAVE_CLEAR = 2.0

# Maße (Hälfte) der Fahrzeuge für die Prüfungen; stehen so auch in traffic_balance.gd
CAR_HL = 2.35
CAR_HW = 0.91
CURB_MARGIN = 0.12
ZONE_REACH = 2.55
TRACK_PAD = 4.0
RESAMPLE = 1.0

# Parker: halbe Länge und Breite je Modell (aus den GLB, ohne Spiegel)
PARKER = {
    "klein": (1.965, 0.95), "kombi": (2.34, 0.97), "limousine": (2.365, 0.98),
    "suv": (2.265, 1.0), "van": (2.74, 1.1), "taxi": (2.365, 0.98),
    "minivan": (2.375, 1.0),          # nur Tabelle: der Minivan ersetzt geparkte Kombis und Limousinen erst im Spiel (`CarModels.parked_model`)
}


def wrap(a):
    while a > math.pi:
        a -= 2 * math.pi
    while a < -math.pi:
        a += 2 * math.pi
    return a


def angle_delta(a, b):
    return wrap(b - a)


def hyp(x, y):
    return math.hypot(x, y)


# ------------------------------------------------------------------------------------------------------ Linienzüge
class Poly:
    def __init__(self, pts):
        self.p = [float(v) for v in pts]
        self.cum = [0.0]
        t = 0.0
        for i in range(2, len(self.p), 2):
            t += hyp(self.p[i] - self.p[i - 2], self.p[i + 1] - self.p[i - 1])
            self.cum.append(t)
        self.length = t

    def at(self, s):
        n = len(self.cum)
        if n < 2:
            return self.p[0], self.p[1], 1.0, 0.0
        t = max(0.0, min(self.length, s))
        lo, hi = 0, n - 1
        while hi - lo > 1:
            mid = (lo + hi) >> 1
            if self.cum[mid] <= t:
                lo = mid
            else:
                hi = mid
        ln = (self.cum[hi] - self.cum[lo]) or 1e-9
        f = (t - self.cum[lo]) / ln
        ax, ay, bx, by = self.p[lo * 2], self.p[lo * 2 + 1], self.p[hi * 2], self.p[hi * 2 + 1]
        return ax + (bx - ax) * f, ay + (by - ay) * f, (bx - ax) / ln, (by - ay) / ln

    def project(self, x, y):
        best = (0.0, 1e18)
        for i in range(0, len(self.p) - 3, 2):
            ax, ay, bx, by = self.p[i], self.p[i + 1], self.p[i + 2], self.p[i + 3]
            d, t = seg_dist(x, y, ax, ay, bx, by)
            if d < best[1]:
                best = (self.cum[i // 2] + t * (self.cum[i // 2 + 1] - self.cum[i // 2]), d)
        return best


def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / l2)) if l2 > 0 else 0.0
    return hyp(px - (ax + dx * t), py - (ay + dy * t)), t


def segs_cross(ax, ay, bx, by, cx, cy, dx, dy):
    def cr(ax_, ay_, bx_, by_, px, py):
        return (bx_ - ax_) * (py - ay_) - (by_ - ay_) * (px - ax_)
    d1, d2 = cr(cx, cy, dx, dy, ax, ay), cr(cx, cy, dx, dy, bx, by)
    d3, d4 = cr(ax, ay, bx, by, cx, cy), cr(ax, ay, bx, by, dx, dy)
    return d1 * d2 <= 0 and d3 * d4 <= 0 and not (d1 == 0 and d2 == 0)


def offset_line(line, offset):
    n = len(line) // 2
    out = []
    for i in range(n):
        prev, nxt = max(0, i - 1), min(n - 1, i + 1)

        def normal(a, b):
            dx, dy = line[b * 2] - line[a * 2], line[b * 2 + 1] - line[a * 2 + 1]
            l = hyp(dx, dy) or 1.0
            return dy / l, -dx / l
        n0 = normal(prev, i) if i > 0 else normal(i, nxt)
        n1 = normal(i, nxt) if i < n - 1 else n0
        mx, my = n0[0] + n1[0], n0[1] + n1[1]
        ml = hyp(mx, my)
        if ml < 1e-6:
            mx, my = n1
        else:
            mx, my = mx / ml, my / ml
        cos_half = mx * n1[0] + my * n1[1]
        scale = min(2.0, 1.0 / max(0.5, cos_half))
        out += [line[i * 2] + mx * offset * scale, line[i * 2 + 1] + my * offset * scale]
    return out


def reverse_line(line):
    out = []
    for i in range(len(line) - 2, -1, -2):
        out += [line[i], line[i + 1]]
    return out


def line_length(line):
    return sum(hyp(line[i + 2] - line[i], line[i + 3] - line[i + 1]) for i in range(0, len(line) - 3, 2))


# ------------------------------------------------------------------------------------------------------ curves.ts
def quintic_bend(ax, ay, adx, ady, bx, by, bdx, bdy, k=1.0, step=CURVE_STEP):
    chord = hyp(bx - ax, by - ay)
    if chord < 0.05:
        return [ax, ay, bx, by]
    scale = chord * k
    t0x, t0y, t1x, t1y = adx * scale, ady * scale, bdx * scale, bdy * scale
    n = max(2, math.ceil(chord * 1.15 / step))
    out = []
    for i in range(n + 1):
        t = i / n
        t2, t3 = t * t, t * t * t
        t4, t5 = t3 * t, t3 * t * t
        h0 = 1 - 10 * t3 + 15 * t4 - 6 * t5
        h1 = t - 6 * t3 + 8 * t4 - 3 * t5
        h4 = -4 * t3 + 7 * t4 - 3 * t5
        h5 = 10 * t3 - 15 * t4 + 6 * t5
        out += [h0 * ax + h1 * t0x + h4 * t1x + h5 * bx, h0 * ay + h1 * t0y + h4 * t1y + h5 * by]
    out[0], out[1], out[-2], out[-1] = ax, ay, bx, by
    return out


def min_radius(line):
    best = 1e18
    for i in range(4, len(line), 2):
        a = math.atan2(line[i - 2] - line[i - 4], line[i - 3] - line[i - 5])
        b = math.atan2(line[i] - line[i - 2], line[i + 1] - line[i - 1])
        turn = abs(angle_delta(a, b))
        ln = (hyp(line[i] - line[i - 2], line[i + 1] - line[i - 1]) + hyp(line[i - 2] - line[i - 4], line[i - 1] - line[i - 3])) / 2
        if turn > 1e-6:
            best = min(best, ln / turn)
    return best


def smooth_bend(ax, ay, adx, ady, bx, by, bdx, bdy, minimum=3.0):
    best, best_r = [], -1.0
    for k in (1, 0.85, 0.7, 0.55, 0.4):
        line = quintic_bend(ax, ay, adx, ady, bx, by, bdx, bdy, k)
        r = min_radius(line)
        if r >= minimum:
            return line
        if r > best_r:
            best_r, best = r, line
    return best


def dedupe(line):
    out = [line[0], line[1]]
    for i in range(2, len(line), 2):
        if hyp(line[i] - out[-2], line[i + 1] - out[-1]) > 1e-3:
            out += [line[i], line[i + 1]]
    return out


def fillet_line(line, radius):
    n = len(line) // 2
    if n < 3:
        return list(line)
    out = [line[0], line[1]]
    ln, dirs = [], []
    for i in range(n - 1):
        dx, dy = line[i * 2 + 2] - line[i * 2], line[i * 2 + 3] - line[i * 2 + 1]
        l = hyp(dx, dy)
        ln.append(l)
        dirs.append((dx / l, dy / l) if l > 1e-9 else (1.0, 0.0))
    for i in range(1, n - 1):
        ix, iy = dirs[i - 1]
        ox, oy = dirs[i]
        turn = abs(angle_delta(math.atan2(iy, ix), math.atan2(oy, ox)))
        px, py = line[i * 2], line[i * 2 + 1]
        if turn < 0.004 or turn > 2.6:
            out += [px, py]
            continue
        wide = CORNER_CUT / (1 / math.cos(turn / 2) - 1)              # flache Ecken dürfen weiter werden: Es fallen höchstens 25 cm weg
        want = max(radius, min(wide, 90.0)) * math.tan(turn / 2)
        reach_in = ln[i - 1] * (0.9 if i == 1 else 0.45)
        reach_out = ln[i] * (0.9 if i == n - 2 else 0.45)
        t = min(want, reach_in, reach_out)
        out += quintic_bend(px - ix * t, py - iy * t, ix, iy, px + ox * t, py + oy * t, ox, oy, 1.0)
    out += [line[(n - 1) * 2], line[(n - 1) * 2 + 1]]
    return dedupe(out)


def cut_line(poly: Poly, frm, to):
    total = poly.length
    a, b = max(0.0, frm), min(total, total - to)
    if b - a < 0.5:
        keep = min(total, 0.5)
        mid = (a + b) / 2
        a = max(0.0, min(total - keep, mid - keep / 2))
        b = a + keep
    out = []
    x, y, _, _ = poly.at(a)
    out += [x, y]
    for i in range(1, len(poly.cum) - 1):
        if a + 1e-3 < poly.cum[i] < b - 1e-3:
            out += [poly.p[i * 2], poly.p[i * 2 + 1]]
    x, y, _, _ = poly.at(b)
    out += [x, y]
    return out


def resample(line, step=RESAMPLE):
    """Gleichmäßiger machen: Punkte höchstens `step` auseinander, die Eckpunkte bleiben."""
    out = [line[0], line[1]]
    for i in range(2, len(line), 2):
        ax, ay, bx, by = out[-2], out[-1], line[i], line[i + 1]
        d = hyp(bx - ax, by - ay)
        k = max(1, math.ceil(d / step))
        for j in range(1, k + 1):
            out += [ax + (bx - ax) * j / k, ay + (by - ay) * j / k]
    return out


# ------------------------------------------------------------------------------------------------------ clearance.ts
CORNERS = [(1, 1), (1, -1), (-1, 1), (-1, -1), (0, 1), (0, -1)]


def soft_bend(job):
    """Bogen über eine Kreuzung (Auftrag 63): weiche Krümmung, so weit, wie Bordsteine und parkende Autos es zulassen."""
    ax, ay, adx, ady, bx, by, bdx, bdy = job
    seed = smooth_bend(ax, ay, adx, ady, bx, by, bdx, bdy)
    bend = lc.best_bend((ax, ay), (adx, ady), (bx, by), (bdx, bdy), WALLS, seed)
    return dedupe([float(v) for v in lc.rounded(bend).reshape(-1)])


TIGHT = -0.1            # so weit darf der Lieferwagen auf dem Papier in einen Parker ragen (m); darunter biegt dort niemand ab


def drop_tight(lanes, targets, curves):
    """Spitze Abzweige, an deren Ende ein Lieferwagen einen Parker streifen würde, fallen weg, wenn es an beiden Enden andere Wege gibt."""
    for (i, j), curve in curves.items():
        a, b = lanes[i].poly, lanes[j].poly
        before = [a.at(a.length - 1.5)[:2], a.at(a.length)[:2]]
        after = [b.at(s)[:2] for s in (0.0, 2.0, 4.0, 7.0) if s < b.length]
        room = lc.parked_room(before, np.array(curve).reshape(-1, 2), after, WALLS)
        if room < TIGHT:
            others = len(targets[i]) > 1 and sum(j in t for t in targets) > 1
            print(f"Bogen {lanes[i].id} nach {lanes[j].id}: Lieferwagen {-room:.2f} m im Parker" + (", fällt weg" if others else ", bleibt (einziger Weg)"))
            if others:
                targets[i] = [t for t in targets[i] if t != j]


WALLS = None            # Kanten für `soft_bend` (in jedem Prozess einmal)


# ------------------------------------------------------------------------------------------------------ roadSpace.ts
def is_bus_road(road):
    # In der Godot-Welt parken auch Bus-Straßen beidseitig (tools/build_world.py `parking_sides` kennt keine Ausnahme):
    # die Spuren richten sich nach den echten Parkern, nicht nach der Regel des Browserspiels.
    return False


def parking_of(road, bus):
    none = (False, False)
    if road["class"] not in PARKING_CLASSES or road["width"] < 5.5 or line_length(road["line"]) < PARK_MIN_LENGTH:
        return none
    need = 0 if road["class"] not in DRIVE_CLASSES else (ONEWAY_STRIP_MIN if road.get("oneway") else 2 * LANE_STRIP_MIN)
    both = (not bus) and road["width"] - 2 * PARK_DEPTH >= need
    sides = street_known.lane_sides(road, both, road["width"] - PARK_DEPTH >= need)      # wie build_world.parking_sides
    return (1 in sides, -1 in sides)


def road_space(road, bus):
    half = road["width"] / 2
    pr, pl = parking_of(road, bus)
    lo = -half + (PARK_DEPTH if pl else 0)
    hi = half - (PARK_DEPTH if pr else 0)
    free = hi - lo
    mid = (lo + hi) / 2
    two_way = road.get("oneway") is not True and free >= 2 * LANE_STRIP_MIN
    if not two_way:
        return {"fwd": {"center": mid, "strip": free, "parked_right": pr, "evade": max(0.0, free / 2 - 1.1)}, "bwd": None}
    strip = free / 2
    return {"fwd": {"center": (mid + hi) / 2, "strip": strip, "parked_right": pr, "evade": 2.1},
            "bwd": {"center": (lo + mid) / 2, "strip": strip, "parked_right": pl, "evade": 2.1}}


def bike_side(space, half_width=0.3):
    gap = BIKE_DOOR_GAP if space["parked_right"] else BIKE_CURB_GAP
    return max(0.0, space["strip"] / 2 - half_width - gap)


# ------------------------------------------------------------------------------------------------------ Netz
class Lane:
    def __init__(self, **kw):
        self.__dict__.update(kw)


def build(data, placement):
    roads = data["roads"]
    nodes = []  # [x, y, set(roads)]

    def node_at(x, y, road):
        for i, nd in enumerate(nodes):
            if hyp(nd[0] - x, nd[1] - y) < SNAP:
                nd[2].add(road)
                return i
        nodes.append([x, y, {road}])
        return len(nodes) - 1

    lanes = []
    for index, road in enumerate(roads):
        if road["class"] not in DRIVE_CLASSES or len(road["line"]) < 4:
            continue
        ln = road["line"]
        a = node_at(ln[0], ln[1], index)
        b = node_at(ln[-2], ln[-1], index)
        speed = CRUISE.get(road["class"], 8.0)
        space = road_space(road, is_bus_road(road))

        def add(line, frm, to, sp):
            lanes.append(Lane(id=len(lanes), poly=Poly(fillet_line(line, CORNER_RADIUS)), road=index, frm=frm, to=to, next=[],
                              speed=speed, width=road["width"], strip=sp["strip"], bike_side=bike_side(sp), evade=sp["evade"],
                              exit=False, entry=False, hold=STOP_BACK, cls=road["class"], name=road.get("name", ""),
                              oneway=bool(road.get("oneway"))))
        add(offset_line(ln, space["fwd"]["center"]), a, b, space["fwd"])
        if space["bwd"]:
            add(offset_line(reverse_line(ln), -space["bwd"]["center"]), b, a, space["bwd"])
    road_count = len(lanes)

    # Haltelinien: so weit zurück, dass ein Wartender nicht in fremde Spuren am Knoten ragt
    for i in range(road_count):
        lane = lanes[i]
        others = [o for j, o in enumerate(lanes) if j < road_count and o.road != lane.road and (o.frm == lane.to or o.to == lane.to)]
        if not others:
            continue
        length = lane.poly.length
        hold = STOP_BACK
        while hold < min(HOLD_MAX, length - 1):
            x, y, _, _ = lane.poly.at(length - hold)
            if all(o.poly.project(x, y)[1] >= HOLD_CLEAR for o in others):
                break
            hold += 0.5
        lane.hold = hold

    def roadlanes_from(node):
        return [j for j in range(road_count) if lanes[j].frm == node]

    # Einbahnstraßen, die im Innern enden, ohne dass dort jemand weiterfahren darf (die Fortsetzung ist etwa eine Spielstraße): keine Spur,
    # sonst staut sich der Verkehr an ihrem Ende (Auftrag 56). Mehrmals, weil dahinter neue Sackgassen entstehen können.
    dropped = set()
    while True:
        found = {j for j in range(road_count) if j not in dropped and in_area(*lanes[j].poly.at(lanes[j].poly.length)[:2], 1.0)
                 and not [k for k in roadlanes_from(lanes[j].to) if k not in dropped]}
        if not found:
            break
        dropped |= found
    if dropped:
        print("Spuren ohne Ausweg weggelassen:", ", ".join(sorted({lanes[j].name or "?" for j in dropped})))
        keep = [j for j in range(road_count) if j not in dropped]
        for new, j in enumerate(keep):
            lanes[j].id = new
        lanes = [lanes[j] for j in keep]
        road_count = len(lanes)

    targets, has_pred = [], set()
    for i in range(road_count):
        lane = lanes[i]
        allr = roadlanes_from(lane.to)
        others = [j for j in allr if lanes[j].road != lane.road]
        ex, ey, _, _ = lane.poly.at(lane.poly.length)
        # Am Kartenrand wendet niemand: Dort fährt der Verkehr hinaus (und aus dem Gegenüber herein). In echten Sackgassen
        # bleibt nur die eigene Straße zurück.
        targets.append(others if others else (allr if in_area(ex, ey, 1.0) else []))
        for j in targets[-1]:
            has_pred.add(j)
    # Je schärfer die Kurve, desto früher beginnt der Bogen (Auftrag 63: vorher fest 7 m bzw. 3,5 m, das ergab Radien um 3 m)
    trim_end, trim_start = {}, {}
    for i in range(road_count):
        _, _, ax, ay = lanes[i].poly.at(lanes[i].poly.length - 6.0)
        for j in targets[i]:
            _, _, bx, by = lanes[j].poly.at(6.0)
            turn = min(abs(angle_delta(math.atan2(ay, ax), math.atan2(by, bx))), math.radians(110))
            want = max(TRIM_MIN, min(TRIM_MAX, TRIM_RADIUS * math.tan(turn / 2) + 1.5))
            trim_end[i] = max(trim_end.get(i, 0.0), want)
            trim_start[j] = max(trim_start.get(j, 0.0), want)
    for i in range(road_count):
        lane = lanes[i]
        room = lane.poly.length * TRIM_SHARE
        cut_end = min(room, trim_end.get(i, 0.0))
        cut_start = min(room, trim_start.get(i, 0.0))
        if cut_end + cut_start > lane.poly.length - 1.5:
            cut_end = cut_start = max(0.0, lane.poly.length / 2 - 0.75)
        if cut_start + cut_end > 0:
            lane.poly = Poly(cut_line(lane.poly, cut_start, cut_end))
        lane.hold = max(MIN_HOLD, lane.hold - cut_end)

    global WALLS
    WALLS = lc.Walls(lc.kerb_segments(GROUND), lc.car_segments(placement["cars"], PARKER))
    jobs = {(i, j): lanes[i].poly.at(lanes[i].poly.length) + lanes[j].poly.at(0) for i in range(road_count) for j in targets[i]}
    with multiprocessing.get_context("fork").Pool() as pool:                # die Bögen hängen nicht voneinander ab
        curves = dict(zip(jobs, pool.map(soft_bend, jobs.values(), 8)))
    drop_tight(lanes, targets, curves)
    for i in range(road_count):
        lane = lanes[i]
        ex, ey, edx, edy = lane.poly.at(lane.poly.length)
        if not targets[i]:
            lane.exit = not in_area(ex, ey, 8)
            continue
        for j in targets[i]:
            tgt = lanes[j]
            sx, sy, sdx, sdy = tgt.poly.at(0)
            curve = curves[(i, j)]
            entry = bool(roads[tgt.road].get("oneway")) and (roads[tgt.road].get("name", tgt.road) != roads[lane.road].get("name", lane.road))
            jl = Lane(id=len(lanes), poly=Poly(curve), road=-1, frm=-1, to=-1, next=[j], speed=min(lane.speed, tgt.speed),
                      width=min(lane.width, tgt.width), strip=min(lane.strip, tgt.strip), bike_side=0.0, evade=0.0, exit=False,
                      entry=entry, hold=0.0, cls="junction", name="", oneway=False, source=i, node=lane.to)
            lanes.append(jl)
            lane.next.append(jl.id)
    return lanes, nodes, road_count


# ------------------------------------------------------------------------------------------------------ Kreisel, Vorrang
def find_rings(lanes):
    ring_of = [-1] * len(lanes)
    ring_len = []
    for lane in lanes:
        if not lane.entry:
            continue
        target = lane.next[0] if lane.next else None
        if target is None or ring_of[target] >= 0:
            continue
        path = [target]
        found = [False]

        def walk(i, length, start):
            f = False
            for nx in lanes[i].next:
                if nx == start:
                    for p in path:
                        ring_of[p] = len(ring_len)
                    f = True
                    continue
                total = length + lanes[nx].poly.length
                if total > RING_MAX or nx in path:
                    continue
                path.append(nx)
                if walk(nx, total, start):
                    f = True
                path.pop()
            return f
        if walk(target, lanes[target].poly.length, target):
            ring = len(ring_len)
            ring_len.append(sum(lanes[i].poly.length for i in range(len(lanes)) if ring_of[i] == ring))
    return ring_of, ring_len


def junction_paths(lanes):
    paths = {}
    for lane in lanes:
        if lane.road >= 0:
            continue
        frm = lanes[lane.source]
        tgt = lanes[lane.next[0]]
        pts = []
        s = max(0.0, frm.poly.length - frm.hold - 0.5)
        while s < frm.poly.length:
            x, y, _, _ = frm.poly.at(s)
            pts += [x, y]
            s += 1
        pts += lane.poly.p
        s = 1.0
        while s <= LEAVE_CLEAR + 1 and s < tgt.poly.length:
            x, y, _, _ = tgt.poly.at(s)
            pts += [x, y]
            s += 1
        paths[lane.id] = pts
    return paths


def paths_touch(a, b):
    for i in range(2, len(a), 2):
        for j in range(2, len(b), 2):
            if segs_cross(a[i - 2], a[i - 1], a[i], a[i + 1], b[j - 2], b[j - 1], b[j], b[j + 1]):
                return True
    for i in range(0, len(a), 2):
        for j in range(2, len(b), 2):
            if seg_dist(a[i], a[i + 1], b[j - 2], b[j - 1], b[j], b[j + 1])[0] < PATH_WIDTH:
                return True
    return False


BUS_HL = 6.04
BUS_HW = 1.45


def sweep(lanes, jl, back=14.0, ahead=14.0, step=1.5):
    """Haltungen (x, y, dx, dy) eines langen Wagens, der den Bogen durchfährt: ein Stück davor, der Bogen, ein Stück dahinter."""
    out = []
    src, tgt = lanes[jl.source], lanes[jl.next[0]]
    fine = step / 3
    s = max(0.0, src.poly.length - back)
    while s < src.poly.length:
        out.append(src.poly.at(s))
        s += fine
    s = 0.0
    while s < jl.poly.length:
        out.append(jl.poly.at(s))
        s += fine
    out.append(jl.poly.at(jl.poly.length))
    s = 0.0
    while s < min(ahead, tgt.poly.length):
        out.append(tgt.poly.at(s))
        s += fine
    # Die Hinterachse läuft der Mitte nach (Auftrag 63, wie `TrafficSim._roll`): So steht der Wagen im Spiel wirklich in der Kurve
    dirs = lc.headings(np.array([o[:2] for o in out]), out[0][2:4], BUS_HL * lc.AXLE)
    return [(o[0], o[1], float(d[0]), float(d[1])) for o, d in zip(out, dirs)][::3]


def big_conflicts(lanes, juncs, conflicts):
    """Wie `conflicts`, aber mit der Standfläche eines Busses (12 m × 2,9 m), die den ganzen Weg durch die Kreuzung überstreicht."""
    sw = {l.id: sweep(lanes, l) for l in juncs}
    out = {l.id: set(conflicts[l.id]) for l in juncs}
    for ia in range(len(juncs)):
        for ib in range(ia + 1, len(juncs)):
            la, lb = juncs[ia], juncs[ib]
            if la.source == lb.source or la.next[0] == lb.source or lb.next[0] == la.source:
                continue
            ca, cb = la.poly.at(la.poly.length / 2), lb.poly.at(lb.poly.length / 2)
            if hyp(ca[0] - cb[0], ca[1] - cb[1]) > 60:
                continue
            hit = False
            for pa in sw[la.id]:
                for pb in sw[lb.id]:
                    if hyp(pa[0] - pb[0], pa[1] - pb[1]) > 14:
                        continue
                    if obb_gap(pa[0], pa[1], pa[2], pa[3], BUS_HL, BUS_HW + 0.15, pb[0], pb[1], pb[2], pb[3], BUS_HL, BUS_HW + 0.15) < 0.0:
                        hit = True
                        break
                if hit:
                    break
            if hit:
                out[la.id].add(lb.id)
                out[lb.id].add(la.id)
    return {k: sorted(v) for k, v in out.items()}


def turn_of(lanes, jl):
    _, _, d0x, d0y = lanes[jl.source].poly.at(lanes[jl.source].poly.length)
    _, _, d1x, d1y = lanes[jl.next[0]].poly.at(0)
    return math.degrees(angle_delta(math.atan2(d0y, d0x), math.atan2(d1y, d1x)))  # >0 links (Daten: y Norden)


def analyse_junctions(lanes, road_count):
    ring_of, ring_len = find_rings(lanes)
    paths = junction_paths(lanes)
    juncs = [l for l in lanes if l.road < 0]
    centers = {l.id: l.poly.at(l.poly.length / 2)[:2] for l in juncs}
    conflicts = {l.id: [] for l in juncs}
    for ia in range(len(juncs)):
        for ib in range(ia + 1, len(juncs)):
            la, lb = juncs[ia], juncs[ib]
            ca, cb = centers[la.id], centers[lb.id]
            if hyp(ca[0] - cb[0], ca[1] - cb[1]) > 45:
                continue
            if la.source == lb.source:
                continue
            if la.next[0] == lb.source or lb.next[0] == la.source:
                continue
            if la.next[0] == lb.next[0] or paths_touch(paths[la.id], paths[lb.id]):
                conflicts[la.id].append(lb.id)
                conflicts[lb.id].append(la.id)
    # Rang und Vorfahrt
    for l in juncs:
        src, tgt = lanes[l.source], lanes[l.next[0]]
        src_ring, tgt_ring = ring_of[src.id] >= 0, ring_of[tgt.id] >= 0
        l.turn = turn_of(lanes, l)
        if src_ring:
            l.prio = 10                      # im Kreisel und aus dem Kreisel hinaus: Vorfahrt
        elif tgt_ring:
            l.prio = 1                       # Einfädeln in den Kreisel: warten
        else:
            l.prio = RANK.get(src.cls, 2)
        l.ring = ring_of[tgt.id] if tgt_ring else (ring_of[src.id] if src_ring else -1)
    # Wer muss wem weichen: höherer Rang, sonst rechts vor links, dazu Linksabbieger vor Gegenverkehr
    for l in juncs:
        l.yield_to = []
        sx, sy, sdx, sdy = lanes[l.source].poly.at(lanes[l.source].poly.length)
        for cid in conflicts[l.id]:
            o = lanes[cid]
            if o.prio > l.prio:
                l.yield_to.append(cid)
                continue
            if o.prio < l.prio:
                continue
            if l.entry and o.entry:
                pass
            ox, oy, odx, ody = lanes[o.source].poly.at(lanes[o.source].poly.length)
            same_target = l.next[0] == o.next[0]
            right = (sdx * (oy - sy) - sdy * (ox - sx)) < 0       # o steht rechts von l (Daten: y Norden)
            opposed = (sdx * odx + sdy * ody) < -0.6
            if opposed and l.turn > 35 and o.turn <= 35:
                l.yield_to.append(cid)                                # Linksabbieger weicht dem Gegenverkehr
            elif not opposed and right and not same_target:
                l.yield_to.append(cid)                                # rechts vor links
            elif same_target and (l.id > o.id):
                l.yield_to.append(cid)                                # Zusammenführen: Reißverschluss entscheidet der Abstand
    big = big_conflicts(lanes, juncs, conflicts)
    return ring_of, ring_len, conflicts, big


# ------------------------------------------------------------------------------------------------------ Bus
BUS_STOPS = {"ring": (-89.9, -68.8, 0.82, -0.57), "bonner": (15.1, -160.7, -0.19, 0.98), "ubier": (60.0, -61.2, -0.97, -0.23)}
# Ein- und Ausfahrten der Linien am Kartenrand: Sachsenring, Bonner Straße, Agrippinaufer, Bayenstraße (x, y, Richtung)
WEST_IN, WEST_OUT = (-655, 308, 0.83, -0.56), (-655, 363, -0.83, 0.56)
SOUTH_IN, SOUTH_OUT = (46.5, -325, -0.19, 0.98), (41.5, -325, 0.19, -0.98)
RIVER_IN, NORTH_OUT = (652, -325, -0.31, 0.95), (367, 435, -0.49, 0.87)
BUS_LINES = [
    {"id": "31", "dest": "Kiesgrube", "route": [WEST_IN, (-206.4, 8.4, 0.89, -0.45), (-32.6, -100.6, 1, 0), (19.6, -209, 0.19, -0.98), SOUTH_OUT], "stops": ["ring"],
     "headway": [150, 420], "offset": 20},
    {"id": "33", "dest": "Marktplatz", "route": [SOUTH_IN, (25.7, -211.6, -0.19, 0.98), (-183.8, 17.9, -0.72, 0.7), WEST_OUT], "stops": ["bonner"],
     "headway": [170, 450], "offset": 95},
    {"id": "36", "dest": "Villenring", "route": [RIVER_IN, (142.5, -40.6, -0.97, -0.22), (19.6, -209, 0.19, -0.98), SOUTH_OUT], "stops": ["ubier"],
     "headway": [190, 480], "offset": 60},
    {"id": "42", "dest": "Hafentor", "route": [WEST_IN, (-206.4, 8.4, 0.89, -0.45), (-32.6, -100.6, 1, 0), (128, -65.3, 0.96, 0.28), NORTH_OUT], "stops": ["ubier" if False else "ring"],
     "headway": [200, 500], "offset": 130},
]


def find_lane(lanes, wp, tol=4.5):
    x, y, dx, dy = wp
    best = None
    for lane in lanes:
        if lane.road < 0:
            continue
        s, d = lane.poly.project(x, y)
        if d > tol:
            continue
        _, _, ldx, ldy = lane.poly.at(s)
        if ldx * dx + ldy * dy < 0.3:
            continue
        if best is None or d < best[2]:
            best = (lane.id, s, d)
    return best


def shortest(lanes, frm, to):
    if frm == to:
        return []
    import heapq
    cost = {frm: 0.0}
    via = {}
    heap = [(0.0, frm)]
    while heap:
        c, i = heapq.heappop(heap)
        if i == to:
            break
        if c > cost.get(i, 1e18):
            continue
        for j in lanes[i].next:
            for t in lanes[j].next:
                if lanes[t].road < 0:
                    continue
                nc = c + lanes[j].poly.length + lanes[t].poly.length
                if nc < cost.get(t, 1e18):
                    cost[t] = nc
                    via[t] = (i, j)
                    heapq.heappush(heap, (nc, t))
    if to not in via:
        return None
    chain = []
    t = to
    while t != frm:
        i, j = via[t]
        chain = [j, t] + chain
        t = i
    return chain


def build_bus(lanes):
    out = []
    for line in BUS_LINES:
        found = [find_lane(lanes, wp) for wp in line["route"]]
        if any(f is None for f in found):
            print("  Buslinie", line["id"], "findet ihre Spur nicht:", found)
            continue
        seq = [found[0][0]]
        ok = True
        for f in found[1:]:
            leg = shortest(lanes, seq[-1], f[0])
            if leg is None:
                ok = False
                print("  Buslinie", line["id"], "findet keinen Weg")
                break
            seq += leg
        if not ok:
            continue
        for _ in range(4):
            last = lanes[seq[-1]]
            x, y, _, _ = last.poly.at(last.poly.length)
            if last.exit or not last.next or not in_area(x, y, 10):
                break
            j = last.next[0]
            t = lanes[j].next[0]
            if t in seq:
                break
            seq += [j, t]
        starts, total = [], 0.0
        for i in seq:
            starts.append(total)
            total += lanes[i].poly.length
        stops = []
        for name in line["stops"]:
            hit = find_lane(lanes, BUS_STOPS[name])
            if hit and hit[0] in seq:
                stops.append(starts[seq.index(hit[0])] + hit[1])
        out.append({"id": line["id"], "dest": line["dest"], "lanes": seq, "begin": found[0][1], "stops": sorted(stops),
                    "length": total, "headway": line["headway"], "offset": line["offset"]})
    return out


# ------------------------------------------------------------------------------------------------------ Gleise
def rail_zones(lanes, tracks):
    """Je Spur die Abschnitte, in denen sie den Lichtraum eines Gleises berührt: s0, s1 und je Gleis das Stück darauf."""
    out = {}
    for lane in lanes:
        arc = lane.road < 0
        zones = []
        open_ = None

        def close():
            nonlocal open_
            if open_ is None:
                return
            crossings = []
            for ti, span in enumerate(open_["spans"]):
                if span[0] <= span[1]:
                    crossings.append({"track": ti, "t0": span[0] - TRACK_PAD, "t1": span[1] + TRACK_PAD})
            zones.append({"s0": open_["s0"], "s1": open_["s1"], "crossings": crossings})
            open_ = None
        s = 0.0
        step = 0.5
        while s <= lane.poly.length + 1e-6:
            x, y, _, _ = lane.poly.at(s)
            hit = False
            spans = [[1e18, -1e18] for _ in tracks]
            for ti, tr in enumerate(tracks):
                ts, d = tr.project(x, y)
                if d < ZONE_REACH:
                    hit = True
                    spans[ti] = [ts, ts]
            if not hit:
                close()
                s += step
                continue
            if open_ is None:
                open_ = {"s0": max(0.0, s - step), "s1": s, "spans": [[1e18, -1e18] for _ in tracks]}
            open_["s1"] = min(lane.poly.length, s + step)
            for ti, sp in enumerate(spans):
                if sp[0] <= sp[1]:
                    into = open_["spans"][ti]
                    into[0] = min(into[0], sp[0])
                    into[1] = max(into[1], sp[1])
            s += step
        close()
        if arc and zones:
            merged = {"s0": 0.0, "s1": zones[-1]["s1"], "crossings": []}
            for z in zones:
                for c in z["crossings"]:
                    f = next((m for m in merged["crossings"] if m["track"] == c["track"]), None)
                    if f:
                        f["t0"] = min(f["t0"], c["t0"])
                        f["t1"] = max(f["t1"], c["t1"])
                    else:
                        merged["crossings"].append(dict(c))
            zones = [merged]
        if zones:
            out[lane.id] = zones
    return out


# ------------------------------------------------------------------------------------------------------ Prüfung gegen Parker
def audit_parkers(lanes, placement, margin=0.35, hl_hw=(CAR_HL, 0.95)):
    """Keine Spur darf so nah an einem parkenden Auto liegen, dass ein fahrendes es streift (Wagenrechteck gegen Parkerrechteck). In Bögen schwingen Autos etwas aus, daher 0,35 m."""
    cars = []
    for c in placement["cars"]:
        hl, hw = PARKER[c["model"]]
        cars.append((c["x"], c["y"], math.cos(c["yaw"]), math.sin(c["yaw"]), hl, hw))
    grid = {}
    for k, c in enumerate(cars):
        grid.setdefault((math.floor(c[0] / 12), math.floor(c[1] / 12)), []).append(k)
    bad = []
    hl_v, hw_v = hl_hw
    for lane in lanes:
        worst = None
        s = 0.0
        while s <= lane.poly.length:
            x, y, dx, dy = lane.poly.at(s)
            cx, cy = math.floor(x / 12), math.floor(y / 12)
            for gx in (cx - 1, cx, cx + 1):
                for gy in (cy - 1, cy, cy + 1):
                    for k in grid.get((gx, gy), []):
                        px, py, pdx, pdy, phl, phw = cars[k]
                        if hyp(px - x, py - y) > 8:
                            continue
                        gap = obb_gap(x, y, dx, dy, hl_v, hw_v, px, py, pdx, pdy, phl, phw)
                        if gap < margin and (worst is None or gap < worst[0]):
                            worst = (gap, s, k)
            s += 1.0
        if worst:
            bad.append((lane.id, lane.road, worst))
    return bad


def obb_gap(ax, ay, adx, ady, ahl, ahw, bx, by, bdx, bdy, bhl, bhw):
    """Kleinster Abstand zweier Rechtecke (negativ = überlappen) über die Trennachsen (untere Schranke)."""
    best = -1e18
    for (ux, uy) in ((adx, ady), (-ady, adx), (bdx, bdy), (-bdy, bdx)):
        d = abs((bx - ax) * ux + (by - ay) * uy)
        ra = ahl * abs(adx * ux + ady * uy) + ahw * abs(-ady * ux + adx * uy)
        rb = bhl * abs(bdx * ux + bdy * uy) + bhw * abs(-bdy * ux + bdx * uy)
        best = max(best, d - ra - rb)
    return best


def clear_bus_way(lanes, buses, gap=0.2, most=7.0):
    """Autos warten so weit vor der Kreuzung, dass ein Linienbus auf seinem Weg an ihnen vorbeikommt (er holt weit aus). Ändert `hold`."""
    moved = {}
    for b in buses:
        path = [int(k) for k in b["lanes"]]
        for a in (lanes[k] for k in path if lanes[k].road < 0):
            way = sweep(lanes, a)
            mid = a.poly.at(a.poly.length / 2)
            for l in lanes:
                if l.road < 0 or not l.next or l.id in path:
                    continue
                ex, ey, _, _ = l.poly.at(l.poly.length)
                if hyp(ex - mid[0], ey - mid[1]) > 30:
                    continue
                more = 0.0
                while more <= most and l.hold + more < l.poly.length - 1.0:
                    x, y, dx, dy = l.poly.at(max(0.0, l.poly.length - l.hold - more - CAR_HL))
                    if all(hyp(p[0] - x, p[1] - y) > 11 or obb_gap(x, y, dx, dy, CAR_HL, CAR_HW, *p, BUS_HL, 1.30) > gap for p in way):
                        break
                    more += 0.5
                else:
                    continue                                  # ganz frei wird es nicht: dann bleibt die Linie, wo sie ist
                if more > 0.0:
                    l.hold += more
                    moved[l.id] = round(moved.get(l.id, 0.0) + more, 1)
    return moved


def bus_hold_extras(lanes):
    """Wie viel weiter vor der Haltelinie ein Bus warten muss, damit sein langer Körper keinen fremden Bogen streift."""
    arcs = [l for l in lanes if l.road < 0]
    pts = {a.id: sweep(lanes, a, back=0.0, ahead=4.0) for a in arcs}
    res = {}
    for l in lanes:
        if l.road < 0 or not l.next:
            continue
        others = [a for a in arcs if a.source != l.id and a.next[0] != l.id and a.source not in (l.id,)]
        e = 0.0
        while e < 2.01:
            s = l.poly.length - l.hold - e - BUS_HL
            cx, cy, dx, dy = l.poly.at(max(0.0, s))
            hit = False
            for a in others:
                for (px, py, qx, qy) in pts[a.id]:
                    if hyp(px - cx, py - cy) > 14:
                        continue
                    if obb_gap(cx, cy, dx, dy, BUS_HL, BUS_HW, px, py, qx, qy, BUS_HL, BUS_HW) < 0.0:
                        hit = True
                        break
                if hit:
                    break
            if not hit:
                break
            e += 0.5
        if e > 0.0:
            res[l.id] = round(min(e, 2.0), 1)
    return res


# ------------------------------------------------------------------------------------------------------ Ausgabe
def limits(poly: Poly):
    """Tempogrenze je Meter aus der Querbeschleunigung. Gezählt wird, wie schnell sich ein Auto dreht, dessen Hinterräder der Spur nachlaufen
    (Auftrag 63): Ein kurzer Knick der Linie bremst dann nicht mehr, als er am Lenkrad ausmacht."""
    fine = max(2, math.ceil(poly.length / 0.25))
    step = poly.length / fine
    pts = np.array([poly.at(step * k)[:2] for k in range(fine + 1)])
    yaw = np.unwrap(np.arctan2(*lc.headings(pts, poly.at(0.0)[2:4]).T[::-1]))
    rate = np.abs(np.diff(yaw)) / max(step, 1e-6)
    reach = max(1, round(0.75 / max(step, 1e-6)))
    count = max(2, math.ceil(poly.length) + 1)
    lim = []
    for i in range(count):
        k = round(min(poly.length, float(i)) / max(step, 1e-6))
        worst = float(rate[max(0, k - reach):k + reach + 1].max(initial=0.0))
        lim.append(99.0 if worst < 0.004 else min(99.0, math.sqrt(LATERAL_ACCEL / worst)))
    return [round(v, 1) for v in lim]


GAPS = ROOT / "data" / "edge_gaps.json"
GAP_ROAD, GAP_TRACK = 11.0, 6.5         # Breite der Lücke im Bauzaun für eine Straße bzw. ein Gleis (Meter)


def write_edge_gaps(out):
    """Lücken im Zaun am Kartenrand, wo Straßen und Gleise hinausführen (scripts/world_bounds.gd). Eigene kleine Datei, damit
    das Spiel beim Start nicht für ein paar Zahlen das ganze Straßennetz liest."""
    x0, z0, x1, z1 = out["area"]
    spots = [(out["lanes"][i]["pts"][0:2], GAP_ROAD) for i in out["sources"]]
    spots += [(out["lanes"][i]["pts"][-2:], GAP_ROAD) for i in out["sinks"]]
    for t in out["tracks"]:
        spots += [(t[0:2], GAP_TRACK), (t[-2:], GAP_TRACK)]
    gaps = []
    for (x, z), width in spots:
        side, dist = min(enumerate((x1 - x, x - x0, z1 - z, z - z0)), key=lambda e: e[1])      # 0 = +X, 1 = -X, 2 = +Z, 3 = -Z
        if dist > 8.0:
            continue
        at = z if side < 2 else x
        near = next((g for g in gaps if g["side"] == side and abs(g["at"] - at) < 4.0), None)
        if near:
            near["width"] = max(near["width"], width)
        else:
            gaps.append({"side": side, "at": round(at, 2), "width": width})
    GAPS.write_text(json.dumps({"gaps": gaps}, separators=(",", ":")), encoding="utf-8")
    print(f"Lücken im Zaun: {len(gaps)}")


BUS_BAY = (-36.0, 20.0, 6.5)            # längs vor und hinter dem Haltepunkt (Bug des Busses), Tiefe nach rechts


def clear_bus_bays(lanes, buses, placement):
    """An einer Bushaltestelle parkt niemand (Auftrag 56): Parker neben Anfahrt und Halt verschwinden, damit der Bus an den Bordstein
    ziehen kann und die Türen am Gehweg stehen."""
    keep = []
    spots = []
    for bus in buses:
        for stop in bus["stops"]:
            s = stop
            for k in bus["lanes"]:
                if s < lanes[k].poly.length:
                    break
                s -= lanes[k].poly.length
            spots.append(lanes[k].poly.at(s))
    for c in placement["cars"]:
        for x, y, dx, dy in spots:
            along = (c["x"] - x) * dx + (c["y"] - y) * dy
            right = (c["x"] - x) * dy - (c["y"] - y) * dx
            if BUS_BAY[0] < along < BUS_BAY[1] and 0.0 < right < BUS_BAY[2]:
                break
        else:
            keep.append(c)
    gone = len(placement["cars"]) - len(keep)
    if gone:
        placement["cars"] = keep
        PLACEMENT.write_text(json.dumps(placement, separators=(",", ":")))
        print(f"Parker an Bushaltestellen entfernt: {gone}")


def drop_grazed(lanes, placement):
    """Parker, die ein fahrendes Auto streifen würde, verschwinden aus data/placement.json (Kurven enger Straßen)."""
    gone = 0
    for _ in range(8):
        bad = audit_parkers(lanes, placement)
        if not bad:
            break
        hit = {k for _, _, (_, _, k) in bad}
        placement["cars"] = [c for k, c in enumerate(placement["cars"]) if k not in hit]
        gone += len(hit)
    if gone:
        PLACEMENT.write_text(json.dumps(placement, separators=(",", ":")))
        print(f"Geparkte Autos entfernt, die der Verkehr streifen würde: {gone}")


def main():
    data = load_kiez()
    placement = json.loads(PLACEMENT.read_text())
    lanes, nodes, road_count = build(data, placement)
    ring_of, ring_len, conflicts, big = analyse_junctions(lanes, road_count)
    buses = build_bus(lanes)
    tracks = []
    for w in placement["stops"]["wires"]:
        tracks.append(Poly([v for i in range(0, len(w), 3) for v in (w[i], -w[i + 2])]))
    zones = rail_zones(lanes, tracks)

    # Ein- und Ausfahrten am Kartenrand
    has_pred = set()
    for l in lanes:
        for j in l.next:
            for t in lanes[j].next:
                has_pred.add(t)
    sources = []
    sinks = []
    for l in lanes:
        if l.road < 0:
            continue
        x, y, _, _ = l.poly.at(0)
        if l.id not in has_pred and not in_area(x, y, 14):
            sources.append(l.id)
        if l.exit:
            sinks.append(l.id)

    print(f"Haltelinien zurückgesetzt, damit die Busse vorbeikommen: {clear_bus_way(lanes, buses)}")
    extras = bus_hold_extras(lanes)
    print(f"Bus hält weiter zurück vor {len(extras)} Haltelinien: {extras}")
    out_lanes = []
    for l in lanes:
        pts = resample(l.poly.p)
        flat = []
        for i in range(0, len(pts), 2):
            flat += [round(pts[i], 3), round(-pts[i + 1], 3)]
        d = {"id": l.id, "kind": "road" if l.road >= 0 else "junction", "road": l.road, "cls": l.cls, "name": l.name,
             "speed": l.speed, "width": round(l.width, 2), "strip": round(l.strip, 2), "bike_side": round(l.bike_side, 2),
             "evade": round(l.evade, 2), "hold": round(l.hold, 2), "bus_hold": extras.get(l.id, 0.0), "exit": l.exit, "entry": l.entry,
             "next": l.next, "length": round(Poly(pts).length, 2), "limit": limits(Poly(pts)), "pts": flat,
             "ring": ring_of[l.id]}
        if l.road >= 0:
            d["oneway"] = l.oneway
        else:
            d.update({"source": l.source, "node": l.node, "prio": l.prio, "turn": round(l.turn, 1), "arc_ring": l.ring,
                      "conflicts": conflicts[l.id], "conflicts_big": big[l.id], "yield_to": l.yield_to})
        if l.id in zones:
            d["zones"] = [{"s0": round(z["s0"], 2), "s1": round(z["s1"], 2),
                           "crossings": [{"track": c["track"], "t0": round(c["t0"], 1), "t1": round(c["t1"], 1)} for c in z["crossings"]]}
                          for z in zones[l.id]]
        out_lanes.append(d)
    out = {"half": max(abs(v) for v in AREA), "area": [AREA[0], -AREA[3], AREA[2], -AREA[1]], "lanes": out_lanes, "sources": sources, "sinks": sinks, "buses": buses,
           "rings": ring_len, "tracks": [[round(v, 2) for v in t.p] for t in tracks]}
    # Tracks in Godot-Koordinaten
    out["tracks"] = [[round(tr.p[i], 2) if i % 2 == 0 else round(-tr.p[i], 2) for i in range(len(tr.p))] for tr in tracks]
    OUT.write_text(json.dumps(out, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")

    write_edge_gaps(out)
    n_road = sum(1 for l in lanes if l.road >= 0)
    total = sum(l.poly.length for l in lanes if l.road >= 0)
    print(f"Spuren: {n_road} auf Straßen ({total:.0f} m), {len(lanes) - n_road} Bögen; Kreisel: {len(ring_len)} {[round(v) for v in ring_len]}")
    print(f"Einfahrten am Rand: {len(sources)}, Ausfahrten: {len(sinks)}; Buslinien: {len(buses)} "
          f"({', '.join(b['id'] + ':' + str(len(b['stops'])) + ' Halt, ' + str(round(b['length'])) + ' m' for b in buses)})")
    print(f"Gleiszonen auf {len(zones)} Spuren; Konflikte je Bogen im Mittel "
          f"{sum(len(v) for v in conflicts.values()) / max(1, len(conflicts)):.1f} (mit Bus {sum(len(v) for v in big.values()) / max(1, len(big)):.1f}); "
          f"Datei {OUT.stat().st_size // 1024} KB")
    clear_bus_bays(lanes, buses, placement)
    drop_grazed(lanes, placement)
    bad = audit_parkers(lanes, placement)
    print(f"Prüfung gegen {len(placement['cars'])} parkende Autos: {len(bad)} Spuren mit Streifen")
    for lane_id, road, (gap, s, k) in bad[:20]:
        print(f"   Spur {lane_id} (Straße {road}, {lanes[lane_id].name}) bei s={s:.0f}: Abstand {gap:.2f} m zu Auto {k}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
