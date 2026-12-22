"""Straßennamen-Schilder an den Ecken (Auftrag 56, zweite Runde): ein Mast mit zwei Schildern, jedes in Richtung seiner Straße, weiße Schrift
auf Blau. Straßennamen sind echt. Alle Namen stehen auf einem Bild (assets/world/street_signs.png), Mast und Schilder einer Zelle sind ein
Netz mit einem Material (assets/world/street_signs.glb): eine Zelle kostet einen Zeichenaufruf und ist nur aus der Nähe zu sehen.
"""
from __future__ import annotations

import math

from PIL import Image, ImageDraw, ImageFont
from shapely import prepare
from shapely.geometry import LineString, Point
from shapely.ops import unary_union

from glb import Material, Node
from meshkit import Soup
from square import CURB

CELL = 64.0
ROW, HALF, WIDTH = 48, 512, 1024
PLATE_H = 0.3
SIGN = Material("street_signs", (1, 1, 1, 1), roughness=0.6)
BLUE = (22, 52, 122)
MIN_ANGLE = math.radians(25.0)
REACH = 17.0                 # so weit von der Kreuzung darf der Mast stehen
SAME_GAP = 45.0              # dieselbe Paarung nicht noch einmal in der Nähe (geteilte Fahrbahnen)


CLOSE = 9.0                  # näher stehen keine zwei Masten, die eine Straße gemeinsam haben (Severinstor: drei auf 3,6 m)


def atlas(names, font_path, out):
    """Schriftbild; gibt je Name (u0, v0, u1, v1, Breite in Metern) zurück und einen grauen Fleck für den Mast."""
    rows = (len(names) + 1) // 2 + 1
    height = 1
    while height < rows * ROW:
        height *= 2
    img = Image.new("RGB", (WIDTH, height), BLUE)
    d = ImageDraw.Draw(img)
    boxes = {}
    for k, name in enumerate(names):
        x0, y0 = (k % 2) * HALF, (k // 2) * ROW
        size = 33
        font = ImageFont.truetype(str(font_path), size)
        while font.getlength(name) > HALF - 30:
            size -= 1
            font = ImageFont.truetype(str(font_path), size)
        w = min(int(font.getlength(name)) + 30, HALF)
        d.rectangle((x0 + 3, y0 + 3, x0 + w - 4, y0 + ROW - 4), outline=(236, 238, 242), width=2)
        d.text((x0 + w / 2, y0 + ROW / 2 - 1), name, font=font, fill=(240, 242, 246), anchor="mm")
        boxes[name] = (x0 / WIDTH, y0 / height, (x0 + w) / WIDTH, (y0 + ROW) / height, PLATE_H * w / ROW)
    y0 = height - ROW
    d.rectangle((0, y0, WIDTH, height), fill=(120, 124, 128))
    img.save(out)
    return boxes, (0.5, (y0 + ROW / 2) / height)


def corners(data, walkable, carriage, buildings, taken, rails):
    """Kreuzungen benannter Straßen mit einem freien Platz an der Ecke: (x, y, Name A, Winkel A, Name B, Winkel B)."""
    streets = {}
    for r in data["roads"]:
        if r.get("name") and r["class"] not in ("footway", "steps", "rail"):
            streets.setdefault(r["name"], []).append(LineString(list(zip(r["line"][0::2], r["line"][1::2]))))
    names = sorted(streets)
    ok = walkable.difference(carriage.buffer(0.45)).difference(buildings.buffer(0.7)).difference(rails.buffer(2.6))
    prepare(ok)

    def direction(line, p):
        s = line.project(p)
        a, b = line.interpolate(max(s - 6.0, 0.0)), line.interpolate(min(s + 6.0, line.length))
        return math.atan2(b.y - a.y, b.x - a.x)
    out, used = [], []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            for la in streets[a]:
                for lb in streets[b]:
                    if la.distance(lb) > 0.6:
                        continue
                    hit = la.intersection(lb)
                    p = Point(hit.coords[0]) if hit.geom_type == "Point" else la.interpolate(la.project(lb.interpolate(lb.project(la.centroid))))
                    if hit.is_empty:
                        ends = [Point(c) for c in (la.coords[0], la.coords[-1], lb.coords[0], lb.coords[-1])]
                        p = min(ends, key=lambda e: la.distance(e) + lb.distance(e))
                    wa, wb = direction(la, p), direction(lb, p)
                    turn = abs((wa - wb + math.pi / 2) % math.pi - math.pi / 2)
                    if turn < MIN_ANGLE or any(u[0] == a and u[1] == b and math.hypot(u[2] - p.x, u[3] - p.y) < SAME_GAP for u in used):
                        continue
                    best = None
                    for ring in range(3, int(REACH / 0.7)):
                        for k in range(24):
                            t = math.tau * k / 24
                            q = Point(p.x + math.cos(t) * ring * 0.7, p.y + math.sin(t) * ring * 0.7)
                            if not ok.contains(q) or any(abs(q.x - x) < 1.1 and abs(q.y - y) < 1.1 for x, y in taken):
                                continue
                            score = max(la.distance(q), lb.distance(q)) + 0.4 * abs(carriage.distance(q) - 0.7)
                            if best is None or score < best[0]:
                                best = (score, q)
                    if best is None:
                        continue
                    q = best[1]
                    if any({a, b} & {o[2], o[4]} and math.hypot(o[0] - q.x, o[1] - q.y) < CLOSE for o in out):
                        continue
                    used.append((a, b, p.x, p.y))
                    taken.append((q.x, q.y))
                    out.append((round(q.x, 2), round(q.y, 2), a, wa, b, wb))
    return out


def build(spots, boxes, gray):
    cells = {}
    flat = [gray] * 4
    for x, y, a, wa, b, wb in spots:
        s = cells.setdefault((int(x // CELL), int(-y // CELL)), Soup())
        r = 0.035
        top = CURB + 3.0
        ring = [(x + math.cos(t) * r, -y + math.sin(t) * r) for t in (0.4 + k * math.tau / 5 for k in range(5))]
        for k in range(5):
            (x0, z0), (x1, z1) = ring[k], ring[(k + 1) % 5]
            s.quad(SIGN, (x1, CURB, z1), (x0, CURB, z0), (x0, top, z0), (x1, top, z1), uvs=flat)
        for name, ang, h in ((a, wa, CURB + 2.62), (b, wb, CURB + 2.28)):
            u0, v0, u1, v1, w = boxes[name]
            c, n = math.cos(ang), math.sin(ang)
            for side in (1, -1):
                def p(t, up, side=side):
                    # Schildfläche 4 cm vor dem Mast, von beiden Seiten lesbar
                    return (x + c * t * side + n * 0.045 * side, h + up, -(y + n * t * side - c * 0.045 * side))
                s.quad(SIGN, p(-w / 2, 0.0), p(w / 2, 0.0), p(w / 2, PLATE_H), p(-w / 2, PLATE_H),
                       uvs=[(u0, v1), (u1, v1), (u1, v0), (u0, v0)])
    return [Node(f"schild_{i}_{j}", s.primitives()) for (i, j), s in sorted(cells.items())]


def write(data, walkable, carriage, buildings, placement, rails, font_path, png, glb, writer):
    taken = [(p["x"], p["y"]) for p in placement["props"] if p["model"] not in ("manhole", "drain")]
    taken += [(t["x"], t["y"]) for t in placement["trees"]]
    spots = corners(data, walkable, carriage, unary_union(buildings), taken, unary_union(rails))
    names = sorted({n for s in spots for n in (s[2], s[4])})
    boxes, gray = atlas(names, font_path, png)
    nodes = build(spots, boxes, gray)
    size = writer.write(glb, nodes, separate="all")
    print(f"  Straßenschilder: {len(spots)} Ecken, {len(names)} Namen, {len(nodes)} Zellen, {size / 1024:.0f} KB")
    return [(s[0], s[1]) for s in spots]
