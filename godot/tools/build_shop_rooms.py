#!/usr/bin/env python3
"""Läden ohne Ladebild (Auftrag 62 Teil B, 67): Welche Räume stehen wirklich im Haus, welche Form haben sie und wo genau?

    python3 tools/build_shop_rooms.py [--liste] [--blatt=/tmp/raeume.png]     # nach build_shops.py, vor shop_city.py und build_facades.py --alles

Jeder Laden bekommt einen Grundriss aus Ecken (`poly`): So viel vom eigenen Haus hinter der Front, wie die Art braucht (`KINDS`: Breite, Fläche), an
schiefen Wänden entlang und ohne einen anderen Laden zu berühren. Danach bekommt er eine Form (`SHAPES`: L, Nische, abgeschrägte Ecke, Hinterraum,
Trennwand, breiter nach hinten …). Reihum je Art, damit zwei gleiche Läden nicht gleich aussehen, und fest aus der Kennung gewürfelt.
Nichts ist von Hand eingetragen: Ändert sich die Karte, rechnet das Skript neu.

Ein Fenster ist entweder ganz offen, oder es behält seine Auslage mit Rückwand (shop_fronts.py), dann steht dahinter die Wand des Raums.
Schreibt data/shop_rooms.json (liest scripts/shops/room_plan.gd) und data/fassaden_loecher.json (Öffnungen in den Hauswänden).

Raumkoordinaten: Mitte 0/0 (Mitte des umschließenden Rechtecks w × d), +z zur Straße, +x nach rechts, wenn man von der Straße auf die Front schaut.
Die Vorderwand (WALL dick) liegt bei z = +d/2, reicht von front[0] bis front[1] und endet genau an der Hauswand.
"""
import json
import math
import random
import sys

from shapely import affinity
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

from shop_fronts import DATA, HEAD, SILL, WALK, layout, load_fronts

WALL = 0.2               # Vorderwand des Raums
SIDE = 0.1               # Seiten- und Rückwand
HOLE_TOP = HEAD + 0.05   # Oberkante der Öffnung in der Hauswand
SLACK = 0.12             # so viel darf eine Seitenwand in die Brandmauer ragen (m)
CLEAR = 0.02             # Abstand der Innenseite zu jeder Hauswand
DOOR_SIDE = 0.12         # so viel Wand bleibt mindestens neben der Tür
STEP = 0.2
DEEP = 12.5              # tiefer als das wird kein Raum
RESERVE = 3.4            # so tief gehört jeder Front ihr eigener Streifen
PARTITION = 0.14         # Dicke einer Trennwand im Raum

# Raumart -> kleinste und größte Breite, kleinste und größte Fläche (m²), Höhe, Formen der Reihe nach
KINDS = {
    "apotheke": (3.4, 7.0, 16, 34, 3.1, "schraege nische rechteck l lager"), "baeckerei": (3.0, 7.2, 14, 32, 3.1, "rechteck l nische schraege lager"),
    "baeckerei_cafe": (5.6, 10.5, 36, 66, 3.1, "l trennwand nische breit"), "bank": (4.2, 8.4, 24, 48, 3.1, "nische schraege lager rechteck"),
    "blumen": (3.0, 6.6, 14, 32, 2.9, "schraege l rechteck nische"), "buecher": (3.2, 7.4, 20, 48, 3.1, "trennwand l nische schlauch hinten"),
    "cafe": (3.4, 8.4, 24, 56, 3.1, "l trennwand schraege breit hinten"), "doener": (2.9, 6.4, 14, 32, 2.9, "schlauch rechteck l schraege"),
    "drogerie": (5.0, 9.6, 36, 66, 3.1, "l rechteck nische breit"), "elektro": (3.0, 7.0, 14, 34, 3.1, "nische rechteck schraege lager l"),
    "fahrrad": (4.0, 7.6, 26, 48, 3.1, "hinten l trennwand"), "friseur": (3.0, 7.2, 18, 40, 3.1, "schlauch l nische rechteck schraege hinten"),
    "haushalt": (4.4, 10.4, 32, 70, 3.2, "l breit trennwand nische rechteck"), "imbiss": (2.9, 7.4, 16, 42, 3.0, "l schlauch schraege rechteck nische hinten"),
    "kiosk": (2.8, 5.0, 10, 20, 2.8, "schraege l rechteck nische"), "kleidung": (3.2, 8.2, 20, 54, 3.1, "nische l schraege trennwand breit rechteck hinten"),
    "kneipe": (4.0, 9.4, 32, 72, 3.0, "hinten l nische schraege trennwand breit"), "nudel": (3.4, 8.2, 24, 54, 3.0, "l schraege schlauch trennwand"),
    "optiker": (3.2, 6.8, 16, 34, 3.1, "nische schraege l rechteck lager"), "spaeti": (2.9, 5.6, 13, 26, 2.8, "schlauch l schraege"),
    "supermarkt": (5.6, 11.0, 50, 96, 3.1, "l rechteck breit nische"), "waschsalon": (4.0, 7.6, 32, 58, 3.1, "schlauch l"),
    # Auftrag 67: neue Räume
    "restaurant": (3.8, 9.4, 32, 76, 3.0, "l nische trennwand schraege breit hinten schlauch"), "bar": (3.4, 8.0, 26, 56, 3.0, "schlauch l schraege nische hinten breit"),
    "club": (5.0, 10.5, 46, 96, 3.2, "breit l nische trennwand"), "eis": (3.0, 6.4, 15, 34, 3.0, "schraege l nische rechteck"),
    "feinkost": (3.0, 6.4, 14, 32, 3.0, "l nische rechteck schraege"), "metzger": (3.4, 6.8, 16, 32, 3.0, "lager rechteck schraege"),
    "wein": (3.2, 6.6, 18, 38, 3.0, "nische hinten l"), "tee": (3.0, 5.6, 13, 26, 3.0, "nische l schraege"), "shisha": (4.0, 8.0, 32, 58, 3.0, "l trennwand"),
    "schmuck": (3.0, 6.0, 13, 28, 3.0, "nische schraege rechteck l lager"), "reisebuero": (3.4, 6.8, 18, 36, 3.0, "l rechteck nische schraege"),
    "kosmetik": (3.0, 6.6, 18, 38, 3.0, "trennwand hinten l nische"), "foto": (3.0, 6.4, 16, 34, 3.0, "trennwand nische l"),
    "schuhe": (3.4, 7.2, 20, 44, 3.1, "schraege nische l rechteck"), "spielwaren": (3.4, 7.2, 20, 46, 3.1, "l nische breit"),
    "hoerakustik": (3.2, 6.2, 16, 32, 3.0, "trennwand nische"), "schluesseldienst": (2.8, 5.0, 10, 20, 2.9, "schlauch l"),
    "hotel": (4.4, 9.0, 30, 60, 3.1, "nische l"), "kino": (5.0, 10.0, 40, 80, 3.2, "nische l"), "pfandhaus": (3.2, 6.0, 16, 32, 3.0, "l"),
    "post": (3.6, 7.0, 22, 42, 3.0, "l"), "laden": (3.0, 7.0, 16, 40, 3.0, "l trennwand schraege nische rechteck schlauch breit hinten"),
    "reformhaus": (3.4, 7.0, 20, 40, 3.0, "nische l"), "sonnenstudio": (4.0, 7.6, 30, 56, 3.0, "schlauch"),
    "praxis": (3.4, 6.6, 18, 36, 3.0, "trennwand l"), "studio": (3.8, 8.0, 26, 56, 3.1, "nische l schraege"), "buero": (3.4, 6.6, 18, 38, 3.0, "l nische"),
}
COLUMNS = {"supermarkt", "drogerie", "haushalt", "kleidung", "buecher", "cafe", "restaurant", "kneipe", "bar", "club", "baeckerei_cafe", "laden", "fahrrad", "spielwaren", "studio"}


def openings(spec, slot):
    """Türmitte, Türbreite und Fenster der Front (Front-Koordinaten)."""
    _, _, dx, dw, spans = layout({**spec, "nodoor": False}, slot["w"], slot["door_x"])
    return dx, dw, spans


def biggest(geom, at):
    """Das Stück der Fläche, das diesen Punkt enthält."""
    parts = [geom] if geom.geom_type == "Polygon" else [g for g in getattr(geom, "geoms", []) if g.geom_type == "Polygon"]
    return next((Polygon(g.exterior) if not g.interiors else g for g in parts if g.distance(at) < 0.05), Polygon())


def tidy(p, at):
    """Schmale Zipfel und winzige Absätze weg: Übrig bleiben Wände, an die man Möbel stellen kann."""
    q = biggest(p.buffer(-0.55, join_style="mitre").buffer(0.55, join_style="mitre", mitre_limit=2.0).intersection(p), at)
    q = q.simplify(0.05)
    return biggest(q.intersection(p), at) if not q.is_empty else q


def walkable(p):
    """Kommt man überall hin (Durchgänge mindestens 1 m breit)?"""
    q = p.buffer(-0.48)
    return q.geom_type == "Polygon" and not q.is_empty


def candidates(kind, rng, dx, dw, spans, hard):
    """Mögliche Fronten als (Kosten, links, rechts, offene Fenster, Wunschbreite) in Front-Koordinaten, die billigsten zuerst."""
    lo, hi = KINDS[kind][:2]
    lo = max(2.0, lo - (1.6 if hard else 0.0))
    want = rng.uniform(lo, hi)
    out = []
    left, right = [s for s in spans if s[1] <= dx][::-1], [s for s in spans if s[0] >= dx]
    edge = dw / 2 + (0.03 if hard else DOOR_SIDE)
    for k in range(len(left) + 1):
        for n in range(len(right) + 1):
            a_max = min(dx - edge, left[k - 1][0] - 0.03 if k else dx)
            b_min = max(dx + edge, right[n - 1][1] + 0.03 if n else dx)
            lost = sum(s[1] - s[0] for s in left[k:] + right[n:])
            seen = sum(s[1] - s[0] for s in left[:k] + right[:n])
            for i in range(int(hi / STEP) + 1):
                for j in range(int(hi / STEP) + 1):
                    a, b = a_max - i * STEP, b_min + j * STEP
                    if not lo <= b - a <= hi:
                        continue
                    cost = abs(b - a - want) / want * 0.9 + (0.8 * lost / max(lost + seen, 0.1) if spans else 0.0) + (0.8 if spans and seen < 0.8 else 0.0)
                    out.append((round(cost, 4), round(a, 3), round(b, 3), sorted(left[:k] + right[:n])))
    return sorted(out)


# ------------------------------------------------------------------------------------------------ Formen

def shaped(shape, p, rng, dx, a, b, free, least):
    """(neuer Umriss, Türstürze) oder None. z läuft von −WALL nach hinten ins Negative."""
    x0, z0, x1, z1 = p.bounds
    w, d = x1 - x0, z1 - z0
    door = box(dx - 0.8, z1 - 1.9, dx + 0.8, z1)
    s = 1 if dx < (x0 + x1) / 2 else -1                     # die Seite, die der Tür gegenüberliegt
    lintels = []
    corner = lambda side, cw, cd: box(x1 - cw, z0 - 1, x1 + 1, z0 + cd) if side > 0 else box(x0 - 1, z0 - 1, x0 + cw, z0 + cd)
    if shape == "rechteck":
        return p, []
    if shape == "schlauch":                                  # schmal und tief: eine Seite weg, so weit es Tür und Fenster zulassen
        return (p, []) if d > 1.5 * w else None
    if shape == "l":
        cw, cd = w * rng.uniform(0.32, 0.46), d * rng.uniform(0.3, 0.46)
        q = p.difference(corner(s if rng.random() < 0.6 else -s, cw, cd))
    elif shape == "nische":                                  # hinten ein schmalerer Teil in der Mitte oder an der Seite
        cw, cd = w * rng.uniform(0.17, 0.26), rng.uniform(0.9, 1.7)
        q = p.difference(corner(1, max(cw, 0.7), cd)).difference(corner(-1, max(cw, 0.7), cd * rng.choice([1.0, 1.0, 0.6])))
    elif shape == "schraege":
        c = rng.uniform(0.9, 1.6)
        q = p
        for side in ([s, -s] if rng.random() < 0.4 else [rng.choice([s, -s])]):
            xe = x1 if side > 0 else x0
            q = q.difference(Polygon([(xe + side, z0 - 1), (xe - side * c, z0 - 1), (xe - side * c, z0), (xe, z0 + c), (xe + side, z0 + c)]))
    elif shape == "lager":                                   # hinten quer ein Streifen, den nur das Personal kennt
        q = p.difference(box(x0 - 1, z0 - 1, x1 + 1, z0 + min(d * 0.22, 1.4)))
    elif shape in ("trennwand", "hinten"):                   # quer eine Wand mit Durchgang; „hinten“: der Raum dahinter ist schmaler
        back = d * rng.uniform(0.34, 0.44)
        if back < 2.3 or d - back < 3.2 or w < 3.0:
            return None
        gap = min(rng.uniform(1.15, 1.7), w * 0.45)
        z = z0 + back
        side = rng.choice([s, s, -s])
        g0 = (x1 - 0.35 - gap) if side > 0 else x0 + 0.35
        if w > 6.0 and rng.random() < 0.4:
            g0 = (x0 + x1 - gap) / 2
        q = p.difference(box(x0 - 1, z, g0, z + PARTITION)).difference(box(g0 + gap, z, x1 + 1, z + PARTITION))
        if shape == "hinten":
            cw = w * rng.uniform(0.2, 0.34)
            q = q.difference(box(x0 - 1, z0 - 1, x0 + cw, z + 0.01) if side > 0 else box(x1 - cw, z0 - 1, x1 + 1, z + 0.01))
        lintels = [[g0, z, g0 + gap, z + PARTITION]]
    elif shape == "breit":                                   # hinter dem Nachbarn oder dem Hausflur weiter
        q = None
        for side in (s, -s):
            for e in (2.8, 2.0, 1.4):
                zt = z1 - rng.uniform(1.8, 2.6)
                extra = box(x1 - 0.01, z0, x1 + e, zt) if side > 0 else box(x0 - e, z0, x0 + 0.01, zt)
                if extra.difference(free).area < 0.01 * extra.area and zt - z0 > 2.4:
                    q = p.union(extra)
                    break
            if q is not None:
                break
        if q is None:
            return None
    else:
        return None
    mid = Point(dx, z1 - 0.5)
    q = biggest(q, mid)
    if q.is_empty or q.interiors or not q.buffer(0.01).contains(door.intersection(p)) or q.area < least or not walkable(q):
        return None
    if q.intersection(box(a, z1 - 0.9, b, z1)).area < (b - a) * 0.9 * 0.97:       # vorn bleibt alles offen
        return None
    return q, lintels


def corners_of(p):
    """Ecken gegen den Uhrzeigersinn, ohne Punkte mitten auf einer Wand."""
    pts = [(round(x, 3), round(z, 3)) for x, z in list(p.exterior.coords)[:-1]]
    if p.exterior.is_ccw is False:
        pts.reverse()
    out = []
    for i, q in enumerate(pts):
        o, n = pts[i - 1], pts[(i + 1) % len(pts)]
        if math.dist(q, n) < 0.03:
            continue
        cross = (q[0] - o[0]) * (n[1] - q[1]) - (q[1] - o[1]) * (n[0] - q[0])
        if abs(cross) > 0.004 * max(math.dist(o, q), 0.1) * max(math.dist(q, n), 0.1):
            out.append(q)
    return out


def columns(p, rng, dx):
    x0, z0, x1, z1 = p.bounds
    inner = p.buffer(-1.45)
    if p.area < 34 or inner.is_empty or rng.random() > 0.55:
        return []
    for _ in range(12):
        x, z = rng.uniform(x0, x1), rng.uniform(z0, z1 - 2.0)
        if inner.contains(Point(x, z)) and abs(x - dx) > 0.95:
            return [[round(x, 2), round(z, 2), rng.choice([0.16, 0.19, 0.22])]]
    return []


# ------------------------------------------------------------------------------------------------ Suche

def plan():
    """Alle Räume. Findet ein Laden an einer Hausecke keinen Platz, weil der Nachbar sie schon hat, weicht der Nachbar, und es geht von vorn los."""
    fair = set()
    while True:
        rooms, why = search(fair)
        more = {key for key, reason in why if "kein Platz" in reason} - fair
        if not more:
            return rooms, why
        fair |= more


def search(fair):
    placement = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    kinds = {k["id"]: k for k in json.loads((DATA / "shop_kinds.json").read_text(encoding="utf-8"))["kinds"]}
    shops = json.loads((DATA / "shops.json").read_text(encoding="utf-8"))["shops"]
    slots = {s["key"]: s for s in placement["shop_slots"] if not s["side"]}
    specs = {f["key"]: f for f in load_fronts()}
    houses = [Polygon(list(zip(r[0::2], r[1::2]))).buffer(0) for r in placement["footprints"]]
    todo, why = [], []
    for s in shops:
        kind = s.get("interior", kinds[s["kind"]].get("interior", ""))
        if not s.get("enterable") or kind not in KINDS:
            continue
        if s["id"] not in slots:
            why.append((s["id"], "keine Ladenfront in der Karte"))
            continue
        todo.append((math.hypot(*s["door"]), s["id"], kind, slots[s["id"]]))
    todo.sort(key=lambda t: (t[0], t[1]))

    def local(slot, g):                                      # Karte -> Front (x längs der Wand, z nach draußen)
        c, s, (nx, ny), (cx, cy) = math.cos(slot["yaw"]), math.sin(slot["yaw"]), slot["n"], slot["c"]
        det = c * ny - s * nx
        return affinity.affine_transform(g, [ny / det, -nx / det, -s / det, c / det, -(ny * cx - nx * cy) / det, -(-s * cx + c * cy) / det])

    def world(slot, x, z):
        (nx, ny), (cx, cy) = slot["n"], slot["c"]
        return cx + math.cos(slot["yaw"]) * x + nx * z, cy + math.sin(slot["yaw"]) * x + ny * z

    def world_poly(slot, g):
        return Polygon([world(slot, x, z) for x, z in g.exterior.coords])

    def share(k, mine):                                       # der Streifen, den `mine` dem Laden `k` lassen muss: An Hausecken weicht, wer mehr Platz hat
        return (own[k] if k in fair and mine not in fair else own[k].difference(own[mine].buffer(0.02))).buffer(-0.02)

    own = {key: world_poly(slot, box(-slot["w"] / 2, -(WALL + RESERVE), slot["w"] / 2, 0.0)) for _, key, _, slot in todo}
    done, rooms, turn, placed = [], [], {}, set()
    for far, key, kind, slot in todo:
        dx, dw, spans = openings(specs[key], slot)
        rng = random.Random("raum|" + key)
        mouth = world_poly(slot, box(-slot["w"] / 2, -1.5, slot["w"] / 2, 0.0))
        house = max(houses, key=lambda h, m=mouth: h.intersection(m).area)
        wmin, wmax, amin, amax, h, shapes = KINDS[kind]
        reach = Point(slot["c"]).buffer(26)
        best = None
        for hard in (False, True):
            others = [b for b in done if b.intersects(reach)]
            others += [share(k, key) for k, q in own.items() if k != key and k not in placed and q.intersects(reach)]
            near = [q for q in houses if q is not house and q.distance(mouth) < 14.0]
            free = house.buffer(-CLEAR).intersection(house.buffer(SLACK, join_style="mitre").buffer(-SIDE, join_style="mitre"))
            if others:
                free = free.difference(unary_union(others).buffer(SIDE + 0.02, join_style="mitre"))
            if near:
                free = free.difference(unary_union(near).buffer(CLEAR, join_style="mitre"))
            free = local(slot, free).intersection(box(-30, -DEEP - WALL, 30, -WALL)).buffer(0)
            goal = rng.uniform(amin, amax)
            tries = 0
            for cost, a, b, inside in candidates(kind, rng, dx, dw, spans, hard):
                sill = box(a, -WALL - 1.0, b, -WALL)
                if sill.difference(free).area > 0.004:
                    continue
                depth = min(max(goal / (b - a), 2.8 if hard else 4.1), DEEP)
                at = Point(dx, -WALL - 0.4)
                p = tidy(biggest(free.intersection(box(a, -WALL - depth, b, -WALL)), at), at)
                least = 6.0 if hard else amin
                if p.is_empty or p.interiors or not walkable(p) or p.intersection(sill).area < sill.area * 0.985:
                    continue
                cost += max(0.0, least - p.area) / least * 3.0
                if best is None or cost < best[0]:
                    best = (cost, a, b, inside, p, free, least)
                tries += 1
                if tries > 14:
                    break
            if best is not None and best[4].area >= (6.0 if hard else amin * 0.72):
                break
        if best is None:
            why.append((key, f"{kind}: kein Platz ({house.area:.0f} m², Front {slot['w']:.1f} m)"))
            continue
        _, a, b, inside, p, free, least = best
        order = shapes.split()
        n = turn.get(kind, 0)
        shape, lintels = "rechteck", []
        for i in range(len(order)):
            got = shaped(order[(n + i) % len(order)], p, rng, dx, a, b, free, min(least, p.area) * 0.8)
            if got is not None:
                shape, (p, lintels) = order[(n + i) % len(order)], got
                break
        turn[kind] = n + 1
        placed.add(key)
        done.append(world_poly(slot, p.buffer(SIDE, join_style="mitre")).union(world_poly(slot, box(a - SIDE, -WALL, b + SIDE, 0.0))))
        x0, z0, x1, z1 = p.bounds
        mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
        ox, oy = world(slot, mx, mz)
        ends = [dx - dw / 2, dx + dw / 2, *(k for q in inside for k in q)]
        q = affinity.translate(p, -mx, -mz)
        poly = corners_of(q)
        r3 = lambda v: round(v, 3)
        rooms.append({"id": key, "kind": kind, "shape": shape, "x": r3(ox), "z": r3(-oy), "y": WALK, "yaw": round(slot["yaw"], 5), "w": r3(x1 - x0), "d": r3(z1 - z0), "h": h,
                      "area": round(q.area, 1), "front": [r3(a - mx), r3(b - mx)], "door_x": r3(dx - mx), "door_w": dw, "frame": specs[key]["frame"],
                      "salt": 0, "sill": r3(SILL + 0.03 - WALK), "head": r3(HEAD - WALK), "spans": [[r3(u - mx), r3(v - mx)] for u, v in inside],
                      "poly": poly, "var": n, "outer": corners_of(biggest(Polygon(poly).buffer(SIDE, join_style="mitre", mitre_limit=3.0).union(box(a - mx - SIDE, z1 - mz - 0.05, b - mx + SIDE, z1 - mz + WALL)).buffer(0), Point(dx - mx, z1 - mz - 0.5))),
                      "lintels": [[r3(u - mx), r3(t - mz), r3(v - mx), r3(e - mz)] for u, t, v, e in lintels],
                      "columns": columns(q, rng, dx - mx) if kind in COLUMNS else [],
                      "hole": [[r3(k) for k in world(slot, min(ends) - 0.02, 0)], [r3(k) for k in world(slot, max(ends) + 0.02, 0)]]})
        if "--liste" in sys.argv:
            print(f"{far:4.0f} {key:38} {kind:12} {shape:10} {x1 - x0:4.1f} x {z1 - z0:4.1f} {q.area:5.1f} m², Tür {dx - mx:+.2f}, Fenster {len(inside)}/{len(spans)}, Ecken {len(poly)}")
    return rooms, why


def sheet(rooms, path):
    """Alle Grundrisse auf einem Blatt, zum Ansehen."""
    from PIL import Image, ImageDraw
    cols, cell, k = 20, 150, 10.5
    img = Image.new("RGB", (cols * cell, (len(rooms) + cols - 1) // cols * cell), "#f4f1ea")
    d = ImageDraw.Draw(img)
    for i, r in enumerate(sorted(rooms, key=lambda r: r["kind"])):
        ox, oy = i % cols * cell + cell / 2, i // cols * cell + cell / 2 - 4
        d.polygon([(ox + x * k, oy + z * k) for x, z in r["poly"]], fill="#d8c9a8", outline="#333333")
        for x, z, s in r["columns"]:
            d.rectangle((ox + (x - s) * k, oy + (z - s) * k, ox + (x + s) * k, oy + (z + s) * k), fill="#333333")
        z = r["d"] / 2 * k + oy
        d.line((ox + (r["door_x"] - r["door_w"] / 2) * k, z, ox + (r["door_x"] + r["door_w"] / 2) * k, z), fill="#c0392b", width=4)
        for a, b in r["spans"]:
            d.line((ox + a * k, z, ox + b * k, z), fill="#2980b9", width=3)
        d.text((ox - cell / 2 + 4, oy + cell / 2 - 10), f"{r['kind'][:10]} {r['shape'][:6]} {r['area']:.0f}", fill="#222222")
    img.save(path)


def main():
    rooms, why = plan()
    before = open_rooms()                                     # Wurf und Laufweg (tools/plan_shops.py) bleiben, solange sich am Raum nichts ändert
    for r in rooms:
        was = before.get(r["id"], {})
        if "nav" in was and all(json.dumps(r[k]) == json.dumps(was.get(k)) for k in ("kind", "poly", "var", "door_x", "spans", "columns")):
            r["salt"], r["nav"] = was["salt"], was["nav"]
    holes = [{"von": r["hole"][0], "bis": r["hole"][1], "y0": 0.0, "y1": round(HOLE_TOP, 2)} for r in rooms]
    text = ",\n".join("  " + json.dumps({k: v for k, v in r.items() if k != "hole"}, ensure_ascii=False) for r in rooms)
    (DATA / "shop_rooms.json").write_text(f'{{"wall": {WALL}, "side": {SIDE}, "rooms": [\n{text}\n]}}\n', encoding="utf-8")
    (DATA / "fassaden_loecher.json").write_text("[\n" + ",\n".join("  " + json.dumps(h) for h in holes) + "\n]\n", encoding="utf-8")
    print(f"{len(rooms)} Läden mit Raum im Haus, {len(why)} ohne")
    for key, reason in why:
        print(f"  {key}: {reason}")
    blatt = next((a[8:] for a in sys.argv if a.startswith("--blatt=")), "")
    if blatt:
        sheet(rooms, blatt)


def open_rooms():
    """Ladenkennung -> Raum, für alle Läden mit echtem Raum im Haus."""
    path = DATA / "shop_rooms.json"
    return {r["id"]: r for r in json.loads(path.read_text(encoding="utf-8"))["rooms"]} if path.exists() else {}


if __name__ == "__main__":
    main()
