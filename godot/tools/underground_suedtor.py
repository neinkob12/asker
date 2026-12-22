"""U-Bahnhof Südtor unter dem Chlodwigplatz (Auftrag 62, Schritt 1): Treppen, ovale Halle, Rolltreppen, Aufzugschacht, Bahnsteig, Tunnel.

    python3 godot/tools/underground_suedtor.py            (rund eine Minute; --schnell für einen Entwurf mit gröberem Licht)

Schreibt assets/underground/suedtor.glb (ein Netz je Abschnitt), suedtor_licht.png (vorausberechnetes Licht), schilder.png und
data/underground/suedtor.json (feste Körper, Rolltreppen, Aufzug, Wege, Schilder mit Text). Danach `--import` und tools/underground_nav.gd.

Örtliche Achsen: Ursprung ist die Mitte des Glaspavillons, u läuft den Bahnsteig entlang nach Norden, v quer nach Westen. Höhen in Metern
unter der Straße. Verlauf der Röhren: tools/kiez/ubahn.json. Die echte Station liegt rund 17 m tief; hier sind es 10,8 m (kürzerer Weg).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

import square
import underground_signs as signs
from glb import Writer
from underground_kit import (CONCRETE, GRANITE, LAMP, METAL, PAINT, PANEL, SIGN, SKYLIGHT, TACTILE, TERRAZZO, TILE, TRACK, WOOD, Kit, Lamp, lin)

ROOT = Path(__file__).resolve().parents[1]
FAST = "--schnell" in sys.argv

STREET = square.CURB
HALL, HALL_TOP = -5.2, -1.0               # Boden und Decke der Zwischenebene
SLAB = -5.75                              # Unterseite der Zwischenebene
PLAT, RAIL, PIT = -10.8, -11.1, -12.0     # Bahnsteig, Schienenkopf (30 cm tiefer: Türhöhe der Bahn, data/transit_layout.json), Wanne
VAULT = -1.6                              # Decke über dem offenen Nordteil des Bahnsteigs
PASS = 2.6                                # lichte Höhe der Gänge; niedrig, damit man die Stadt nur von der Treppe aus sieht
TRACK_V = 7.4                             # Gleismitte neben der Bahnsteigmitte
EDGE = TRACK_V - 1.62                     # Bahnsteigkante wie oben an der Straße
SIDE = 9.6                                # Wand gegenüber
P0, P1 = -53.0, 37.0                      # Bahnsteig: 90 m
B0, B1 = -57.0, 41.0                      # Halle der Gleise
OVAL = (-24.0, 31.0, 15.0, 2.6)           # Mitte u, halbe Länge, halbe Breite, Rundung
NORTH = 5.0                               # hier endet die Zwischenebene mit einem Fenster auf den Bahnsteig
RISE, GOING = 0.1732, 0.29
TUBE = 76.0

PETROL, PETROL_D, OCKER = lin(38, 104, 110), lin(18, 58, 66), lin(206, 150, 40)
CONC, CONC_D, PALE, FLOOR = lin(150, 150, 145), lin(104, 104, 102), lin(206, 206, 198), lin(122, 122, 118)
STEEL, DARK, BLACK, WHITE = lin(178, 182, 186), lin(38, 40, 44), lin(10, 10, 11), lin(228, 230, 230)
STEP_A, RED, DIRT = lin(132, 132, 128), lin(168, 28, 30), lin(74, 68, 62)
COOL, DIM, WARM = np.array([0.86, 0.96, 1.0]), np.array([0.8, 1.0, 0.86]), np.array([1.0, 0.74, 0.42])


class F(square.Frame):
    def d3(self, du, dv):
        return (self.c * du - self.s * dv, 0.0, -(self.s * du + self.c * dv))

    def inv(self, x, y):
        dx, dy = x - self.x, y - self.y
        return dx * self.c + dy * self.s, -dx * self.s + dy * self.c


S = F(square.PAVILION["x"], square.PAVILION["y"], math.radians(square.LIFT_AXIS + 90.0))
STAIRS = [F(f.x, f.y, f.a) for f, _, _ in square.stair_frames()]
STAIR_LEN = [ln for _, ln, _ in square.stair_frames()]
STAIR_HALF = square.STAIRS[0][2] / 2
LIFT_U, LIFT_L, LIFT_W = -square.LIFT["u"], square.LIFT["l"], square.LIFT["w"]
BANKS = [(-20.0, 1.0), (-28.0, -1.0)]     # Rolltreppen: Oberkante u, Richtung nach unten
BANK_HALF, ESC_V = 2.92, 2.08
RUN = (HALL - PLAT) / (RISE / GOING)

k = Kit(0.2 if FAST else 0.13)
meta = {"name": "Südtor", "levels": {"street": STREET, "hall": HALL, "platform": PLAT, "rail": RAIL, "pit": PIT}, "labels": [], "sounds": []}
atlas = signs.build(ROOT / "assets/underground/schilder.png")


def world(f, u, y, v):
    return [round(float(c), 3) for c in f.p3(u, y, v)]


def to_station(f, u, v):
    return S.inv(*f.at(u, v))


def oval_ring(scale=1.0, n=96):
    uc, a, b, e = OVAL
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        out.append((uc + a * scale * math.copysign(abs(c) ** (2 / e), c), b * scale * math.copysign(abs(s) ** (2 / e), s)))
    return out


def sign(f, u, y, v, face, w, h, name, back=False, board=True):
    """Schild: Mitte (u, y, v), Blickrichtung `face` örtlich (du, dv), Breite, Höhe; hinten Blech oder dasselbe Schild."""
    n = np.asarray(f.d3(*face), float)
    n /= np.linalg.norm(n)
    right = np.cross([0, 1, 0], n)
    m = np.asarray(f.p3(u, y, v), float)
    up = np.array([0, h / 2, 0])
    for s in ((1, -1) if (back or board) else (1,)):
        c, r = m + n * 0.035 * s, right * (w / 2) * s
        if s == 1 or back:
            k.quad(c - r - up, c + r - up, c + r + up, c - r + up, SIGN, WHITE, uv=atlas.corners(name))
        else:
            k.quad(c - r - up, c + r - up, c + r + up, c - r + up, PAINT, DARK, res=0.5)
    if board:
        a, b = m - right * w / 2, m + right * w / 2
        for p, q, d in ((a, b, up), (b, a, -up)):
            k.quad(p + d + n * 0.035, q + d + n * 0.035, q + d - n * 0.035, p + d - n * 0.035, PAINT, DARK, res=1.0)
        for p, s in ((a, -1), (b, 1)):
            k.quad(p - up + n * .035 * s, p - up - n * .035 * s, p + up - n * .035 * s, p + up + n * .035 * s, PAINT, DARK, res=1.0)


def poster(f, u, y, v, face, w, h, name, frame=STEEL):
    """Plakat an der Wand mit Rahmen."""
    n = np.asarray(f.d3(*face), float)
    n /= np.linalg.norm(n)
    right = np.cross([0, 1, 0], n)
    m = np.asarray(f.p3(u, y, v), float)
    up = np.array([0, 1.0, 0])
    c = m + n * 0.03
    k.quad(c - right * w / 2 - up * h / 2, c + right * w / 2 - up * h / 2, c + right * w / 2 + up * h / 2, c - right * w / 2 + up * h / 2,
           SIGN, WHITE, uv=atlas.corners(name))
    for a, b in ((-1, 1), (1, -1)):
        k.bar(m + n * .03 + right * a * (w / 2 + .03) - up * (h / 2 + .06), m + n * .03 + right * a * (w / 2 + .03) + up * (h / 2 + .06), .07, .07, METAL, frame, res=.6)
        k.bar(m + n * .03 - right * w / 2 + up * b * (h / 2 + .03), m + n * .03 + right * w / 2 + up * b * (h / 2 + .03), .07, .07, METAL, frame, res=.6)


def lines_of(g):
    if g.is_empty:
        return []
    return [p for q in getattr(g, "geoms", [g]) for p in ([q] if q.geom_type == "LineString" else [])]


def wall_run(f, p, q, y0, y1, band=2.5, base=PANEL, color=PETROL, hull=True, upper=CONC):
    """Wand mit Sockel, farbigem Band, heller Leiste und Beton darüber; p nach q, der Raum liegt links."""
    top = min(y0 + band, y1)
    k.wall(f, p, q, y0, y0 + 0.12, PAINT, DARK, res=0.4)
    k.wall(f, p, q, y0 + 0.12, top, base, color)
    if y1 > top + 0.12:
        k.wall(f, p, q, top, top + 0.1, PAINT, OCKER, res=0.4)
        k.wall(f, p, q, top + 0.1, y1, CONCRETE, upper)
    if hull:
        wall_hull(f, p, q, y0, y1)


def wall_hull(f, p, q, y0, y1, thick=0.35):
    du, dv = q[0] - p[0], q[1] - p[1]
    ln = math.hypot(du, dv)
    if ln < 0.02:
        return
    n = (dv / ln * thick, -du / ln * thick)          # nach außen (rechts der Laufrichtung)
    e = (du / ln * 0.05, dv / ln * 0.05)
    p, q = (p[0] - e[0], p[1] - e[1]), (q[0] + e[0], q[1] + e[1])
    k.prism_hull(f, [p, q, (q[0] + n[0], q[1] + n[1]), (p[0] + n[0], p[1] + n[1])], y0 - 0.3, y1)


def floor_hulls(region, holes, y0, y1, cuts=()):
    """Boden als gewölbte Platten: in Streifen quer zur Achse zerlegt, an Öffnungen genau geschnitten."""
    u0, v0, u1, v1 = region.bounds
    marks = sorted({u0, u1, *[c for c in cuts if u0 < c < u1], *np.arange(math.ceil(u0 / 4) * 4, u1, 4.0).tolist()})
    free = region.difference(holes)
    for a, b in zip(marks, marks[1:]):
        if b - a < 0.01:
            continue
        part = free.intersection(box(a, v0 - 1, b, v1 + 1))
        for p in getattr(part, "geoms", [part]):
            if p.geom_type == "Polygon" and p.area > 0.01:
                h = p.convex_hull
                assert h.intersection(holes).area < 0.05, "Boden würde eine Öffnung zudecken"
                k.prism_hull(S, list(h.exterior.coords)[:-1], y0, y1)


# ------------------------------------------------------------------------------------------------------------------ Grundrisse
OPEN = [box(*sorted((a + d * -0.3, a + d * (RUN + 0.75)))[:1], -BANK_HALF, sorted((a + d * -0.3, a + d * (RUN + 0.75)))[1], BANK_HALF) for a, d in BANKS]
SHAFT = box(LIFT_U - LIFT_L / 2, -LIFT_W / 2, LIFT_U + LIFT_L / 2, LIFT_W / 2)
oval = Polygon(oval_ring()).intersection(box(-99, -99, NORTH, 99))
pit_a = Polygon([to_station(STAIRS[0], s, v) for s, v in ((0, -STAIR_HALF), (STAIR_LEN[0], -STAIR_HALF), (STAIR_LEN[0], STAIR_HALF), (0, STAIR_HALF))])
pit_b = Polygon([to_station(STAIRS[1], s, v) for s, v in ((0, -STAIR_HALF), (STAIR_LEN[1], -STAIR_HALF), (STAIR_LEN[1], STAIR_HALF), (0, STAIR_HALF))])
pass_a = Polygon([to_station(STAIRS[0], STAIR_LEN[0] + s, v) for s, v in ((0, -1.7), (9, -1.7), (9, 1.7), (0, 1.7))]).difference(oval)
pass_b = Polygon([to_station(STAIRS[1], STAIR_LEN[1], -1.6), to_station(STAIRS[1], STAIR_LEN[1], 1.6), (-48.4, 9.0), (-44.0, 9.0)]).convex_hull.difference(oval)
KIOSK = (-24.0, 13.0)
hall_all = unary_union([oval, pass_a, pass_b, pit_a, pit_b])


# ------------------------------------------------------------------------------------------------------------------ Treppen
def flight(f, half, s0, y0, n, color_a, color_b, out=1.0):
    """n Stufen ab s0 abwärts; gibt das Ende zurück."""
    for i in range(n):
        y = y0 - (i + 1) * RISE
        s = s0 + out * i * GOING
        e = s + out * GOING
        # Setzstufe schaut bergab
        a, b = f.p3(s, y, -half * out), f.p3(s, y, half * out)
        c, d = f.p3(s, y + RISE, half * out), f.p3(s, y + RISE, -half * out)
        k.quad(a, b, c, d, GRANITE, color_b, res=0.2)
        if i < n - 1:
            r0, r1 = sorted((s, e))
            k.flat(box(r0, -half, r1, half), f, y, True, GRANITE, color_a, res=0.2)
            # helle Kante vorn
            t0, t1 = sorted((e - out * 0.05, e))
            k.flat(box(t0, -half, t1, half), f, y + 0.004, True, PAINT, PALE, res=0.4)
    s1, y1 = s0 + out * n * GOING, y0 - n * RISE
    k.hull([f.p3(s, y + dy, v) for s, y in ((s0, y0), (s1, y1)) for dy in (0, -0.6) for v in (-half, half)])
    return s1, y1


def handrail(f, pts, v):
    for (s0, y0), (s1, y1) in zip(pts, pts[1:]):
        k.bar(f.p3(s0, y0 + 0.92, v), f.p3(s1, y1 + 0.92, v), 0.05, 0.05, METAL, STEEL, res=0.6)


def street_stair(i, flights):
    f, ln, h = STAIRS[i], STAIR_LEN[i], STAIR_HALF
    k.section = "zugang"
    s, y = 0.0, STREET
    line = [(0.0, STREET)]
    for j, n in enumerate(flights):
        s, y = flight(f, h, s, y, n, STEP_A, lin(104, 104, 100))
        line.append((s, y))
        if j < len(flights) - 1:
            k.flat(box(s, -h, s + 1.4, h), f, y, True, GRANITE, STEP_A)
            k.hull([f.p3(a, y + d, v) for a in (s, s + 1.4) for d in (0, -0.6) for v in (-h, h)])
            s += 1.4
            line.append((s, y))
    assert abs(y - HALL) < 0.03 and s < ln - 0.2, (y, s, ln)
    k.flat(box(s, -h, ln, h), f, HALL, True, TERRAZZO, FLOOR)
    # Wände: der Raum liegt links der Laufrichtung
    for p, q in (((0, -h), (ln, -h)), ((ln, h), (0, h))):
        k.wall(f, p, q, HALL, STREET - 0.4, TILE, PALE)
        k.wall(f, p, q, STREET - 0.4, STREET, CONCRETE, CONC)
        wall_hull(f, p, q, HALL, STREET - 0.12)
        handrail(f, line, (h - 0.09) * (1 if p[1] > 0 else -1))
    # Sturz über dem Gang, darauf der Name
    k.wall(f, (ln, -h), (ln, h), HALL + PASS, STREET, CONCRETE, CONC)
    k.hull([f.p3(a, y_, v) for a in (ln, ln + 0.3) for y_ in (HALL + PASS, STREET - 0.02) for v in (-h, h)])
    sign(f, ln - 0.04, HALL + PASS + 0.36, 0, (-1, 0), 2.3, 0.4, "name", board=False)
    # Licht an der Wand, schräg entlang der Treppe
    for t in (0.35, 0.72):
        for v in (-h + 0.05, h - 0.05):
            y_ = np.interp(ln * t, [a for a, _ in line], [b for _, b in line]) + 2.25
            if y_ < STREET - 0.45:
                k.lamp(f, f.p3(ln * t, y_, v), (1, 0), 1.1, 0.12, f.d3(0, -math.copysign(1, v)), COOL * 15)
    meta.setdefault("stairs", []).append({"top": world(f, -0.9, STREET, 0), "foot": world(f, s + 0.6, HALL, 0), "mid": world(f, ln / 2, HALL / 2, 0),
                                          "end": world(f, ln, HALL, 0), "len": round(ln, 2), "dir": [round(c, 4) for c in f.d3(1, 0)], "half": h})


street_stair(0, [16, 15])
street_stair(1, [31])


# ------------------------------------------------------------------------------------------------------------------ Halle
def room_walls(poly, others, y0, y1, open_side=None, **kw):
    """Außenwände eines Raums; wo er an einen anderen stößt, nur der Sturz bis zu dessen Decke."""
    p = Polygon(poly.exterior)
    ring = list(p.exterior.coords)
    if not p.exterior.is_ccw:
        ring = ring[::-1]
    for a, b in zip(ring, ring[1:]):
        seg = LineString([a, b])
        rest = seg
        for other, top in others:
            hit = seg.intersection(other.buffer(0.03))
            rest = rest.difference(other.buffer(0.03))
            for h in lines_of(hit):
                if h.length > 0.05 and top is not None and top < y1 - 0.02:
                    c = list(h.coords)
                    if (c[-1][0] - c[0][0]) * (b[0] - a[0]) + (c[-1][1] - c[0][1]) * (b[1] - a[1]) < 0:
                        c = c[::-1]
                    k.wall(S, c[0], c[-1], top, y1, CONCRETE, CONC)
                    wall_hull(S, c[0], c[-1], top + 0.3, y1)
        for h in lines_of(rest):
            c = list(h.coords)
            if h.length < 0.03:
                continue
            if (c[-1][0] - c[0][0]) * (b[0] - a[0]) + (c[-1][1] - c[0][1]) * (b[1] - a[1]) < 0:
                c = c[::-1]
            if open_side and open_side(c):
                continue
            wall_run(S, c[0], c[-1], y0, y1, **kw)


k.section = "halle"
floor_all = unary_union([oval, pass_a, pass_b]).difference(unary_union(OPEN + [SHAFT]))
k.flat(floor_all.simplify(0.01), S, HALL, True, TERRAZZO, FLOOR)
cuts = [c for o in OPEN + [SHAFT] for c in (o.bounds[0], o.bounds[2])]
floor_hulls(hall_all.difference(unary_union([pit_a, pit_b])).union(unary_union([pit_a, pit_b]).intersection(box(-61.8, -9, 99, 99))), unary_union(OPEN + [SHAFT]), SLAB, HALL, cuts)
sky = Point(*S.inv(*square.ISLAND)).buffer(3.4, quad_segs=6)
k.flat(oval.difference(unary_union([sky, SHAFT])), S, HALL_TOP, False, CONCRETE, PALE)
for part, other in ((pass_a, pit_a), (pass_b, pit_b)):
    k.flat(part, S, HALL + PASS, False, CONCRETE, PALE)
    room_walls(part, [(oval, None), (other, None)], HALL, HALL + PASS, base=TILE, color=PALE, band=2.6)
    k.prism_hull(S, list(part.convex_hull.exterior.coords)[:-1], HALL + PASS, HALL + PASS + 0.4)
room_walls(oval, [(pass_a, HALL + PASS), (pass_b, HALL + PASS)], HALL, HALL_TOP, open_side=lambda c: abs(c[0][0] - NORTH) < 0.02 and abs(c[-1][0] - NORTH) < 0.02)
# Decke fest, nur der Aufzugschacht ist offen
for ring in ([(-56, -15.2), (SHAFT.bounds[0], -15.2), (SHAFT.bounds[0], 15.2), (-56, 15.2)], [(SHAFT.bounds[2], -9.8), (NORTH + 0.4, -9.8), (NORTH + 0.4, 9.8), (SHAFT.bounds[2], 9.8)],
             [(SHAFT.bounds[0], -12), (SHAFT.bounds[2], -12), (SHAFT.bounds[2], SHAFT.bounds[1]), (SHAFT.bounds[0], SHAFT.bounds[1])],
             [(SHAFT.bounds[0], SHAFT.bounds[3]), (SHAFT.bounds[2], SHAFT.bounds[3]), (SHAFT.bounds[2], 12), (SHAFT.bounds[0], 12)]):
    k.prism_hull(S, ring, HALL_TOP, HALL_TOP + 0.5)

# Nordfenster: Blick auf den Bahnsteig
nv = max(abs(v) for u, v in oval.exterior.coords if abs(u - NORTH) < 0.02)
WIN = 6.0
for a, b in ((-nv, -WIN), (WIN, nv)):
    wall_run(S, (NORTH, a), (NORTH, b), HALL, HALL_TOP)
k.wall(S, (NORTH, -WIN), (NORTH, WIN), VAULT, HALL_TOP, CONCRETE, CONC)
for j in range(5):
    v = -WIN + j * WIN / 2
    k.box(S, NORTH, HALL, v, (0.12, VAULT - HALL, 0.1), METAL, STEEL, res=0.5)
    if j < 4:
        k.pane(S.p3(NORTH, HALL + 0.1, v), S.p3(NORTH, HALL + 0.1, v + WIN / 2), S.p3(NORTH, VAULT, v + WIN / 2), S.p3(NORTH, VAULT, v))
k.box(S, NORTH, HALL, 0, (0.14, 0.1, 2 * WIN), METAL, STEEL, res=0.6)
k.box(S, NORTH - 0.1, HALL + 1.0, 0, (0.06, 0.06, 2 * WIN), METAL, STEEL, res=0.6)
k.hull([S.p3(u, y, v) for u in (NORTH - 0.1, NORTH + 0.15) for y in (HALL - 0.2, VAULT) for v in (-WIN, WIN)])

# Pilzstützen
CAP = [(0.5, HALL), (0.42, HALL + 0.12), (0.42, -3.1), (0.5, -2.6), (0.78, -2.05), (1.25, -1.55), (1.85, -1.2), (2.15, HALL_TOP)]
COLUMNS = [(u, v) for u in (-46.0, -35.0, -24.0, -13.0, -2.0) for v in (-7.6, 7.6)]
for u, v in COLUMNS:
    k.lathe(S, u, v, CAP[1:], 18, CONCRETE, PALE)
    k.lathe(S, u, v, [(0.46, HALL), (0.46, HALL + 0.14)], 18, PAINT, DARK)
    k.lathe(S, u, v, [(0.435, HALL + 1.0), (0.435, HALL + 1.25)], 18, PAINT, OCKER, res=0.5)
    k.prism_hull(S, [(u + 0.44 * math.cos(t), v + 0.44 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 9)[:-1]], HALL, HALL_TOP)

# Oberlicht unter der Mitte des Kreisels: tags Himmel, nachts der Schein der Röhren am Rand
sc = S.inv(*square.ISLAND)
k.lathe(S, sc[0], sc[1], [(3.4, HALL_TOP), (3.4, 0.05)][::-1], 24, PAINT, WHITE)
k.flat(sky, S, 0.05, False, SKYLIGHT, WHITE, res=0.5)
for a in range(6):
    t = a * math.pi / 6
    d = (math.cos(t) * 3.4, math.sin(t) * 3.4)
    k.bar(S.p3(sc[0] - d[0], -0.02, sc[1] - d[1]), S.p3(sc[0] + d[0], -0.02, sc[1] + d[1]), 0.07, 0.12, METAL, STEEL, res=0.6)
for a in range(-2, 3):
    w = 2 * math.sqrt(3.2 ** 2 - (a * 1.3) ** 2)
    k.lamps.append(Lamp(S.p3(sc[0] + a * 1.3, 0.0, sc[1]), S.d3(0, 1), w, 1.3, (0, -1, 0), (1.0, 1.0, 1.0), day=True))
for a in range(12):
    t = (a + 0.5) * math.pi / 6
    n = S.d3(-math.cos(t), -math.sin(t))
    k.lamp(S, S.p3(sc[0] + math.cos(t) * 3.34, -0.55, sc[1] + math.sin(t) * 3.34), (-math.sin(t), math.cos(t)), 1.3, 0.1, n, COOL * 11)
k.section = "zugang"
k.lathe(S, sc[0], sc[1], [(3.7, 0.0), (3.7, 0.5), (3.4, 0.55)], 24, CONCRETE, CONC)
k.flat(Point(*sc).buffer(3.42, quad_segs=6), S, 0.52, True, SKYLIGHT, WHITE, res=0.6)
for a in range(6):
    t = a * math.pi / 6
    d = (math.cos(t) * 3.4, math.sin(t) * 3.4)
    k.bar(S.p3(sc[0] - d[0], 0.55, sc[1] - d[1]), S.p3(sc[0] + d[0], 0.55, sc[1] + d[1]), 0.07, 0.07, METAL, STEEL, res=0.6)
k.prism_hull(S, [(sc[0] + 3.7 * math.cos(t), sc[1] + 3.7 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 13)[:-1]], 0.0, 0.56)
k.section = "halle"

# Lichtbänder: zwei Ringe aus Röhren unter der Decke
busy = unary_union([sky.buffer(0.7), SHAFT.buffer(0.8)] + [Point(u, v).buffer(2.25) for u, v in COLUMNS])
n_lamp = 0
for scale, off in ((0.88, 0.0), (0.5, 1.2)):
    ring = LineString([*oval_ring(scale, 240), oval_ring(scale, 240)[0]])
    m = round(ring.length / 3.0)
    for j in range(m):
        p, q = ring.interpolate((j + 0.22) * ring.length / m), ring.interpolate((j + 0.78) * ring.length / m)
        mid = ((p.x + q.x) / 2, (p.y + q.y) / 2)
        if mid[0] > NORTH - 1.0 or busy.intersects(LineString([p, q])):
            continue
        n_lamp += 1
        ln = math.hypot(q.x - p.x, q.y - p.y)
        ang = math.atan2(q.y - p.y, q.x - p.x)
        k.box(S, mid[0], HALL_TOP - 0.09, mid[1], (ln + 0.1, 0.09, 0.24), METAL, STEEL, skip="t", turn=ang, res=0.8)
        dead, sick = n_lamp in (9, 23), n_lamp in (17,)
        k.lamp(S, S.p3(mid[0], HALL_TOP - 0.1, mid[1]), (q.x - p.x, q.y - p.y), ln, 0.15, (0, -1, 0), np.zeros(3) if dead else (DIM * 13 if sick else COOL * 21))
for part in (pass_a, pass_b):
    c = part.centroid
    d = (oval.centroid.x - c.x, oval.centroid.y - c.y) if part is pass_a else (0.1, -1.0)
    for t in (-0.32, 0.32):
        b = part.bounds
        ln = max(b[2] - b[0], b[3] - b[1])
        dn = math.hypot(*d)
        k.lamp(S, S.p3(c.x + d[0] / dn * ln * t, HALL + PASS - 0.05, c.y + d[1] / dn * ln * t), d, 1.6, 0.16, (0, -1, 0), COOL * 13)


# ------------------------------------------------------------------------------------------------------------------ Rolltreppen
meta["escalators"] = []
k.section = "halle"
for bi, (top, d) in enumerate(BANKS):
    def at(t, y, v):
        return S.p3(top + d * t, y, v)
    slope = (HALL - PLAT) / RUN
    n = round((HALL - PLAT) / RISE)
    # feste Treppe in der Mitte
    rise = (HALL - PLAT) / n
    G = F(*S.at(top, 0), S.a + (0 if d > 0 else math.pi))
    old = RISE
    globals()["RISE"], go = rise, RUN / n
    globals()["GOING"] = go
    flight(G, 1.28, 0.0, HALL, n, STEP_A, lin(104, 104, 100))
    globals()["RISE"], globals()["GOING"] = old, 0.29
    for v in (-ESC_V, ESC_V):
        # Fahrbahn unter den Stufen, Kammplatten, Balustraden
        for (t0, y0), (t1, y1) in (((-0.55, HALL - 0.3), (0.2, HALL - 0.3)), ((0.2, HALL - 0.3), (RUN + 0.2, PLAT - 0.3))):
            a, b = at(t0, y0, v - 0.52), at(t0, y0, v + 0.52)
            c, e = at(t1, y1, v + 0.52), at(t1, y1, v - 0.52)
            k.quad(*((a, e, c, b) if d > 0 else (b, c, e, a)), PAINT, BLACK, res=0.8)
        for t0, y in ((-1.75, HALL), (RUN + 0.55, PLAT)):
            u0, u1 = sorted((top + d * t0, top + d * (t0 + 1.2)))
            k.box(S, (u0 + u1) / 2, y, v, (u1 - u0, 0.012, 1.3), METAL, STEEL, skip="b", res=0.4)
            e0 = t0 + (1.2 if t0 < 0 else 0.0)
            k.box(S, top + d * e0, y + 0.012, v, (0.05, 0.006, 1.0), PAINT, OCKER, skip="b", res=0.6)
        prof = [(-0.75, HALL), (0.0, HALL), (RUN, PLAT), (RUN + 0.75, PLAT)]
        for sv in (-0.62, 0.62):
            for (t0, y0), (t1, y1) in zip(prof, prof[1:]):
                for lo, hi, th, kind, col in ((-0.32 if t0 < 0 or t0 == 0.0 else 0.0, 0.22, 0.16, METAL, STEEL),):
                    lo = -0.32 if t0 == 0.0 else 0.0
                    k.bar(at(t0, y0 + (lo + hi) / 2, v + sv), at(t1, y1 + (lo + hi) / 2, v + sv), th, hi - lo, kind, col, res=0.4)
                k.bar(at(t0, y0 + 0.98, v + sv), at(t1, y1 + 0.98, v + sv), 0.09, 0.07, PAINT, BLACK, res=0.8)
                k.pane(at(t0, y0 + 0.2, v + sv), at(t1, y1 + 0.2, v + sv), at(t1, y1 + 0.95, v + sv), at(t0, y0 + 0.95, v + sv))
                k.hull([at(t, y + h, v + sv + w) for t, y in ((t0, y0), (t1, y1)) for h in (-0.2, 1.0) for w in (-0.07, 0.07)])
            for t, y in ((-0.75, HALL), (RUN + 0.75, PLAT)):
                k.bar(at(t, y, v + sv), at(t, y + 1.01, v + sv), 0.09, 0.09, PAINT, BLACK, res=0.8)
        down = (v < 0) == (d > 0)
        ramp = [at(t, y + h, v + w) for t, y in ((0.0, HALL), (RUN, PLAT)) for h in (0, -0.5) for w in (-0.54, 0.54)]
        flats = [[at(t, y + h, v + w) for t in tt for h in (0.0, -0.4) for w in (-0.54, 0.54)] for tt, y in (((-0.55, 0.0), HALL), ((RUN, RUN + 0.55), PLAT))]
        meta["escalators"].append({
            "top": world(S, top, HALL, v), "bottom": world(S, top + d * RUN, PLAT, v), "flat": 0.55, "width": 1.0, "down": down,
            "dir": [round(c, 4) for c in S.d3(d, 0)], "ramp": [[round(float(c), 3) for c in p] for p in ramp],
            "flats": [[[round(float(c), 3) for c in p] for p in q] for q in flats]})
        # Pfeil am Anfang: gelb hinauf, blau hinunter
    # Verkleidung außen und am hohen Ende, darunter ist alles zu
    for v in (-BANK_HALF, BANK_HALF):
        pts = [(-0.3, PLAT), (RUN + 0.35, PLAT), (RUN + 0.35, PLAT + 0.16), (RUN, PLAT + 0.2), (0.0, HALL + 0.2), (-0.3, HALL + 0.2)]
        o, ux = at(0, 0, v), np.asarray(S.d3(d, 0))
        out = 1 if v > 0 else -1
        # Richtung so wählen, dass die Fläche nach außen schaut
        right = d * out < 0
        k.face([(t if right else -t, y) for t, y in pts], o, ux if right else -ux, (0, 1, 0), PANEL, PETROL)
        k.hull([at(t, y, v + w) for t, y in ((-0.3, PLAT), (RUN + 0.35, PLAT), (-0.3, HALL + 0.2)) for w in (0, -0.1 * out)])
        # Handlauf auf der Außenwand der Öffnung
    e = -1 if d > 0 else 1
    a, b = (top - d * 0.3, -BANK_HALF * e), (top - d * 0.3, BANK_HALF * e)
    k.wall(S, a, b, PLAT, SLAB + 0.02, PANEL, PETROL)
    wall_hull(S, a, b, PLAT, SLAB, thick=0.25)
    poster(S, top - d * 0.34, PLAT + 1.75, 0, (-d, 0), 3.6, 2.25, "w_bier" if d > 0 else "w_theater")
    # Stirnen der Öffnung in der Decke des Bahnsteigs
    ob = OPEN[bi].bounds
    ring = [(ob[0], ob[1]), (ob[0], ob[3]), (ob[2], ob[3]), (ob[2], ob[1])]      # im Uhrzeigersinn: der Raum ist innen, die Stirn schaut hinein
    ring = [(ob[0], ob[1]), (ob[2], ob[1]), (ob[2], ob[3]), (ob[0], ob[3])]
    for p, q in zip(ring, ring[1:] + ring[:1]):
        k.wall(S, p, q, SLAB, HALL + 0.02, CONCRETE, CONC)
    # Brüstung aus Glas um die Öffnung (drei Seiten)
    far = top + d * (RUN + 0.75)
    for p, q in (((top - d * 0.3, BANK_HALF + 0.1), (far + d * 0.1, BANK_HALF + 0.1)), ((top - d * 0.3, -BANK_HALF - 0.1), (far + d * 0.1, -BANK_HALF - 0.1)),
                 ((far + d * 0.1, -BANK_HALF - 0.1), (far + d * 0.1, BANK_HALF + 0.1))):
        k.bar(S.p3(p[0], HALL + 0.05, p[1]), S.p3(q[0], HALL + 0.05, q[1]), 0.1, 0.12, METAL, STEEL, res=0.6)
        k.bar(S.p3(p[0], HALL + 1.08, p[1]), S.p3(q[0], HALL + 1.08, q[1]), 0.07, 0.06, METAL, STEEL, res=0.6)
        k.pane(S.p3(p[0], HALL + 0.1, p[1]), S.p3(q[0], HALL + 0.1, q[1]), S.p3(q[0], HALL + 1.05, q[1]), S.p3(p[0], HALL + 1.05, p[1]))
        k.hull([S.p3(u + a, y, v + a) for (u, v) in (p, q) for y in (HALL - 0.1, HALL + 1.12) for a in (-0.04, 0.04)])
        ln = math.hypot(q[0] - p[0], q[1] - p[1])
        for j in range(int(ln / 1.6) + 1):
            t = j / int(ln / 1.6)
            k.box(S, p[0] + (q[0] - p[0]) * t, HALL, p[1] + (q[1] - p[1]) * t, (0.05, 1.08, 0.05), METAL, STEEL, res=0.8)
    # Schilder über dem Abgang
    y = HALL_TOP - 1.05
    sign(S, top - d * 0.5, y, 0, (-d, 0), 4.0, 0.5, "weg_gleis")
    sign(S, top - d * 0.45, y, 0, (d, 0), 4.0, 0.5, "weg_bonner" if d > 0 else "weg_halle", board=False)
    for v in (-1.7, 1.7):
        k.bar(S.p3(top - d * 0.48, y + 0.25, v), S.p3(top - d * 0.48, HALL_TOP, v), 0.04, 0.04, METAL, DARK, res=1.0)


# ------------------------------------------------------------------------------------------------------------------ Aufzugschacht
su0, sv0, su1, sv1 = SHAFT.bounds
meta["lift"] = {"center": world(S, LIFT_U, 0, 0), "yaw": round(S.a, 5), "len": LIFT_L, "width": LIFT_W, "stops": [STREET + 0.03, HALL, PLAT],
                "door_dir": [round(c, 4) for c in S.d3(-1, 0)], "wait": [world(S, su0 - 1.5, y, 0) for y in (STREET, HALL, PLAT)]}
for name, y0, y1 in (("halle", HALL, HALL_TOP), ("bahnsteig", PLAT, SLAB)):
    k.section = name
    for u in (su0 - 0.05, su1 + 0.05):
        for v in (sv0 - 0.05, sv1 + 0.05):
            k.box(S, u, y0, v, (0.12, y1 - y0, 0.12), METAL, DARK, res=0.6)
    for y in np.arange(y0 + 2.45, y1, 2.45).tolist() + [y1 - 0.12]:
        for v in (sv0 - 0.05, sv1 + 0.05):
            k.bar(S.p3(su0, y, v), S.p3(su1, y, v), 0.1, 0.1, METAL, DARK, res=0.8)
        for u in (su0 - 0.05, su1 + 0.05):
            k.bar(S.p3(u, y, sv0), S.p3(u, y, sv1), 0.1, 0.1, METAL, DARK, res=0.8)
    for v in (sv0 - 0.05, sv1 + 0.05):
        k.pane(S.p3(su0, y0, v), S.p3(su1, y0, v), S.p3(su1, y1, v), S.p3(su0, y1, v))
        k.prism_hull(S, [(su0, v - 0.05), (su1, v - 0.05), (su1, v + 0.05), (su0, v + 0.05)], y0, y1)
    k.pane(S.p3(su1 + 0.05, y0, sv0), S.p3(su1 + 0.05, y0, sv1), S.p3(su1 + 0.05, y1, sv1), S.p3(su1 + 0.05, y1, sv0))
    k.prism_hull(S, [(su1, sv0), (su1 + 0.1, sv0), (su1 + 0.1, sv1), (su1, sv1)], y0, y1)
    k.pane(S.p3(su0 - 0.05, y0 + 2.45, sv0), S.p3(su0 - 0.05, y0 + 2.45, sv1), S.p3(su0 - 0.05, y1, sv1), S.p3(su0 - 0.05, y1, sv0))
    k.prism_hull(S, [(su0 - 0.1, sv0), (su0, sv0), (su0, sv1), (su0 - 0.1, sv1)], y0 + 2.3, y1)
    for a, b in ((sv0, -0.6), (0.6, sv1)):
        k.box(S, su0 - 0.05, y0, (a + b) / 2, (0.08, 2.35, b - a), METAL, STEEL, res=0.4)
        k.prism_hull(S, [(su0 - 0.1, a), (su0, a), (su0, b), (su0 - 0.1, b)], y0, y0 + 2.35)
    k.box(S, su0 - 0.05, y0 + 2.25, 0, (0.08, 0.15, 1.2), METAL, STEEL, res=0.4)
    sign(S, su0 - 0.16, y0 + 2.62, 0, (-1, 0), 1.6, 0.4, "weg_lift")
# Schacht zwischen den Ebenen und unter der Straße, Boden des Schachts
k.section = "halle"
ring = [(su0, sv0), (su1, sv0), (su1, sv1), (su0, sv1)]
for y0, y1 in ((SLAB, HALL), (HALL_TOP, STREET - 0.1)):
    for p, q in zip(ring, ring[1:] + ring[:1]):
        k.wall(S, p, q, y0, y1, CONCRETE, CONC_D)
for p, q in zip(ring, ring[1:] + ring[:1]):
    wall_hull(S, p, q, HALL_TOP, STREET - 0.1, thick=0.2)
k.section = "bahnsteig"


# ------------------------------------------------------------------------------------------------------------------ Bahnsteig
opens = unary_union(OPEN)
plat = box(P0, -EDGE, P1, EDGE)
blocks = [box(*sorted((a - d * 0.3, a + d * RUN))[:1], -BANK_HALF + 0.05, sorted((a - d * 0.3, a + d * RUN))[1], BANK_HALF - 0.05) for a, d in BANKS]
k.flat(plat.difference(unary_union(blocks)).difference(box(P0 - 1, -99, P1 + 1, -EDGE + 1.0)).difference(box(P0 - 1, EDGE - 1.0, P1 + 1, 99)), S, PLAT, True, TERRAZZO, FLOOR)
for s in (-1, 1):
    v0, v1 = sorted((s * EDGE, s * (EDGE - 0.34)))
    k.flat(box(P0, v0, P1, v1), S, PLAT, True, GRANITE, PALE)
    v0, v1 = sorted((s * (EDGE - 0.34), s * (EDGE - 0.72)))
    k.flat(box(P0, v0, P1, v1), S, PLAT, True, TERRAZZO, FLOOR)
    v0, v1 = sorted((s * (EDGE - 0.72), s * (EDGE - 1.0)))
    k.flat(box(P0, v0, P1, v1), S, PLAT, True, TACTILE, WHITE)
    # Kante und Wange zum Gleis
    p, q = ((P1, s * EDGE), (P0, s * EDGE)) if s > 0 else ((P0, s * EDGE), (P1, s * EDGE))
    k.wall(S, q, p, PLAT - 0.14, PLAT, PAINT, WHITE, res=0.3)
    k.wall(S, q, p, PIT, PLAT - 0.14, TRACK, CONC_D)
for u, s in ((P0, -1), (P1, 1)):
    k.wall(S, (u, s * EDGE), (u, -s * EDGE), PIT, PLAT, TRACK, CONC_D)
k.prism_hull(S, [(P0, -EDGE), (P1, -EDGE), (P1, EDGE), (P0, EDGE)], PIT - 0.4, PLAT)
# Wanne mit Gleisen
trough = box(B0, -SIDE, B1, SIDE).difference(plat)
k.flat(trough, S, PIT, True, TRACK, DIRT)
k.prism_hull(S, [(B0 - 1, -SIDE - 0.5), (B1 + 1, -SIDE - 0.5), (B1 + 1, SIDE + 0.5), (B0 - 1, SIDE + 0.5)], PIT - 1.0, PIT)
for s in (-1, 1):
    for g in (-0.72, 0.72):
        v = s * TRACK_V + g
        k.bar(S.p3(B0, (PIT + RAIL - 0.16) / 2, v), S.p3(B1, (PIT + RAIL - 0.16) / 2, v), 0.52, RAIL - 0.16 - PIT, TRACK, CONC_D, res=0.25)
        k.bar(S.p3(B0, RAIL - 0.08, v), S.p3(B1, RAIL - 0.08, v), 0.07, 0.16, METAL, lin(120, 112, 104), res=0.4)
        k.hull([S.p3(u, y, v + w) for u in (B0, B1) for y in (PIT - 0.1, RAIL - 0.05) for w in (-0.26, 0.26)])
    # Wand gegenüber
    p, q = ((B0, -SIDE), (B1, -SIDE)) if s < 0 else ((B1, SIDE), (B0, SIDE))
    for a, b, top in ((B0, NORTH, SLAB), (NORTH, B1, VAULT)):
        p, q = ((a, -SIDE), (b, -SIDE)) if s < 0 else ((b, SIDE), (a, SIDE))
        k.wall(S, p, q, PIT, PLAT + 0.1, TRACK, CONC_D)
        k.wall(S, p, q, PLAT + 0.1, PLAT + 2.75, PANEL, PETROL)
        k.wall(S, p, q, PLAT + 2.75, PLAT + 2.9, PAINT, OCKER, res=0.4)
        k.wall(S, p, q, PLAT + 2.9, top, CONCRETE, CONC)
    wall_hull(S, *(((B0, -SIDE), (B1, -SIDE)) if s < 0 else ((B1, SIDE), (B0, SIDE))), PIT, VAULT)
    ads = ["w_radio", "w_matratze", "w_pizza", "w_bier", "w_theater"]
    j = 0
    for u in np.arange(P0 + 4, P1 - 1, 9.4):
        if j % 2 == (0 if s > 0 else 1):
            sign(S, u, PLAT + 2.05, s * (SIDE - 0.03), (0, -s), 4.2, 0.72, "name", board=False)
        else:
            poster(S, u, PLAT + 1.45, s * (SIDE - 0.02), (0, -s), 3.5, 2.19, ads[(j + (2 if s > 0 else 0)) % 5])
        j += 1
# Decken: niedrig unter der Halle, hoch im Norden
low = box(B0, -SIDE, NORTH, SIDE).difference(unary_union([opens, SHAFT]))
k.flat(low, S, SLAB, False, CONCRETE, CONC)
k.flat(box(NORTH, -SIDE, B1, SIDE), S, VAULT, False, CONCRETE, PALE)
k.hull([S.p3(u, y, v) for u in (NORTH + 0.2, B1) for y in (VAULT, VAULT + 0.5) for v in (-SIDE, SIDE)])
for part in ([(B0, -SIDE), (NORTH, -SIDE), (NORTH, -BANK_HALF), (B0, -BANK_HALF)], [(B0, BANK_HALF), (NORTH, BANK_HALF), (NORTH, SIDE), (B0, SIDE)],
             [(B0, -BANK_HALF), (OPEN[1].bounds[0], -BANK_HALF), (OPEN[1].bounds[0], BANK_HALF), (B0, BANK_HALF)]):
    k.prism_hull(S, part, SLAB, SLAB + 0.2)
# Stirn der Zwischenebene über dem Bahnsteig
k.wall(S, (NORTH, SIDE), (NORTH, -SIDE), SLAB, HALL, CONCRETE, CONC)
k.quad(S.p3(NORTH + 0.03, SLAB + 0.1, -SIDE), S.p3(NORTH + 0.03, SLAB + 0.1, SIDE), S.p3(NORTH + 0.03, SLAB + 0.28, SIDE), S.p3(NORTH + 0.03, SLAB + 0.28, -SIDE), PAINT, OCKER, res=0.5)
for a, b in ((SIDE, WIN), (-WIN, -SIDE)):
    k.wall(S, (NORTH, a), (NORTH, b), HALL, VAULT, CONCRETE, CONC)
    k.hull([S.p3(u, y, v) for u in (NORTH, NORTH + 0.3) for y in (SLAB, VAULT) for v in (a, b)])
# Unterzüge im hohen Teil
for u in np.arange(NORTH + 6, B1 - 1, 6.0):
    k.box(S, u, VAULT - 0.7, 0, (0.5, 0.7, 2 * SIDE), CONCRETE, PALE, skip="tns")
# Stirnwände mit Tunnelmund
PROFILE = [(-2.15, PIT), (2.15, PIT), (2.15, -9.1), (1.62, -8.05), (0.75, -7.55), (-0.75, -7.55), (-1.62, -8.05), (-2.15, -9.1)]
for u, face, top in ((B0, 1, SLAB), (B1, -1, VAULT)):
    whole = box(-SIDE, PIT, SIDE, top)
    holes = unary_union([Polygon([(c + a, y) for a, y in PROFILE]) for c in (-TRACK_V, TRACK_V)])
    o, ux = S.p3(u, 0, 0), np.asarray(S.d3(0, 1))
    rest = whole.difference(holes)
    if face > 0:
        k.face(rest, o, ux, (0, 1, 0), CONCRETE, CONC_D)
    else:
        for p in getattr(rest, "geoms", [rest]):
            k.face(Polygon([(-a, b) for a, b in p.exterior.coords], [[(-a, b) for a, b in r.coords] for r in p.interiors]), o, -ux, (0, 1, 0), CONCRETE, CONC_D)
    back = -0.4 * face
    for a, b in ((-SIDE, -TRACK_V - 2.15), (-TRACK_V + 2.15, TRACK_V - 2.15), (TRACK_V + 2.15, SIDE)):
        k.hull([S.p3(u + t, y, v) for t in (0, back) for y in (PIT, top) for v in (a, b)])
    for c in (-TRACK_V, TRACK_V):
        k.hull([S.p3(u + t, y, c + v) for t in (0, back) for y in (-7.6, top) for v in (-2.15, 2.15)])
        # gelb-schwarzer Rand am Tunnelmund
        for (a0, y0), (a1, y1) in zip(PROFILE[1:], PROFILE[2:]):
            k.bar(S.p3(u + face * 0.05, y0, c + a0), S.p3(u + face * 0.05, y1, c + a1), 0.12, 0.12, PAINT, OCKER, res=0.6)
        # Signal
        sv = c - math.copysign(1.75, c)
        k.box(S, u + face * 0.35, PLAT + 0.3, sv, (0.16, 0.9, 0.32), PAINT, BLACK, res=0.5)
        k.bar(S.p3(u + face * 0.35, PIT, sv), S.p3(u + face * 0.35, PLAT + 0.3, sv), 0.07, 0.07, METAL, DARK, res=0.8)
        k.lamp(S, S.p3(u + face * 0.44, PLAT + 0.95, sv), (0, 1), 0.15, 0.15, S.d3(face, 0), np.array([1.0, 0.06, 0.03]) * 22)
# Sperren und Schild an den Bahnsteigenden
for u, s in ((P0 + 0.25, 1), (P1 - 0.25, -1)):
    for v in (-4.2, 4.2):
        k.box(S, u, PLAT, v, (0.06, 1.1, 2.0), METAL, STEEL, res=0.6, solid=True)
    k.box(S, u, PLAT, 0, (0.06, 1.1, 6.4), METAL, STEEL, res=0.6, solid=True)
    sign(S, u + s * 0.08, PLAT + 0.75, 0, (s, 0), 1.6, 0.6, "verbot", board=False)

# Stützen auf dem Bahnsteig
for u, top in ((-49.5, SLAB), (-43.5, SLAB), (12.0, VAULT), (22.0, VAULT), (32.0, VAULT)):
    prof = [(0.34, PLAT + 0.12), (0.34, top - 1.7), (0.42, top - 1.2), (0.7, top - 0.7), (1.2, top - 0.3), (1.6, top)]
    k.lathe(S, u, 0, prof, 16, CONCRETE, PALE)
    k.lathe(S, u, 0, [(0.38, PLAT), (0.38, PLAT + 0.14)], 16, PAINT, DARK)
    k.lathe(S, u, 0, [(0.355, PLAT + 1.0), (0.355, PLAT + 1.25)], 16, PAINT, OCKER, res=0.5)
    k.prism_hull(S, [(u + 0.36 * math.cos(t), 0.36 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 9)[:-1]], PLAT, top)

# Röhren über beiden Kanten, im hohen Teil an Stangen
n_lamp = 0
for s in (-1, 1):
    v = s * 4.35
    for u in np.arange(P0 + 1.5, P1 - 0.5, 2.9):
        high = u > NORTH - 1.0
        y = SLAB - 0.06
        n_lamp += 1
        k.box(S, u, y, v, (2.35, 0.08, 0.26), METAL, STEEL, res=0.8, skip="" if high else "t")
        if high:
            for t in (-0.9, 0.9):
                k.bar(S.p3(u + t, y + 0.08, v), S.p3(u + t, VAULT, v), 0.03, 0.03, METAL, DARK, res=1.5)
        dead, sick = n_lamp in (5, 27, 52), n_lamp in (14, 41)
        k.lamp(S, S.p3(u, y - 0.012, v), (1, 0), 2.2, 0.16, (0, -1, 0), np.zeros(3) if dead else (DIM * 9 if sick else COOL * 15))
# große Leuchtfelder an der hohen Decke
for u in np.arange(NORTH + 3, B1 - 2, 6.0):
    k.lamp(S, S.p3(u, VAULT - 0.03, 0), (0, 1), 5.0, 0.5, (0, -1, 0), COOL * 13)

# Bänke, Eimer, Tafeln
BENCH = [(-46.5, 0), (-24.0, 0), (17.0, 0), (27.0, 0)]
meta["benches"] = []
for u, v in BENCH:
    for s in (-1, 1):
        for j in range(4):
            x = u + (j - 1.5) * 0.62
            k.box(S, x, PLAT + 0.43, v + s * 0.34, (0.52, 0.05, 0.46), WOOD if u > 0 else METAL, lin(120, 78, 44) if u > 0 else STEEL, res=0.4)
            k.box(S, x, PLAT + 0.5, v + s * 0.1, (0.52, 0.42, 0.05), WOOD if u > 0 else METAL, lin(120, 78, 44) if u > 0 else STEEL, res=0.4)
            meta["benches"].append(world(S, x, PLAT + 0.45, v + s * 0.36) + [round(math.atan2(*[-c for c in (S.d3(0, s)[0], S.d3(0, s)[2])]), 3)])
    k.box(S, u, PLAT + 0.36, v, (2.6, 0.07, 0.12), METAL, DARK, res=0.6)
    for t in (-1.0, 1.0):
        k.box(S, u + t, PLAT, v, (0.08, 0.38, 0.5), METAL, DARK, res=0.6)
    k.prism_hull(S, [(u - 1.3, v - 0.58), (u + 1.3, v - 0.58), (u + 1.3, v + 0.58), (u - 1.3, v + 0.58)], PLAT, PLAT + 0.48)
    k.prism_hull(S, [(u - 1.3, v - 0.12), (u + 1.3, v - 0.12), (u + 1.3, v + 0.12), (u - 1.3, v + 0.12)], PLAT + 0.4, PLAT + 0.92)


def bin_(u, v, y):
    k.lathe(S, u, v, [(0.2, y + 0.12), (0.23, y + 0.85), (0.25, y + 0.9)], 10, METAL, DARK, res=0.4)
    k.lathe(S, u, v, [(0.25, y + 0.9), (0.14, y + 0.94)], 10, PAINT, OCKER, res=0.6)
    k.lathe(S, u, v, [(0.24, y), (0.2, y + 0.12)], 10, PAINT, BLACK, res=0.6)
    k.prism_hull(S, [(u - 0.2, v - 0.2), (u + 0.2, v - 0.2), (u + 0.2, v + 0.2), (u - 0.2, v + 0.2)], y, y + 0.9)


for u, v in ((-44.6, 0.0), (-26.2, 0), (14.6, 0), (24.6, 0), (34.0, 0)):
    bin_(u, v, PLAT)
for u in (-21.8,):
    k.box(S, u, PLAT, 0, (0.24, 2.1, 1.3), PAINT, PETROL_D, res=0.4, solid=True)
for u, s in ((-51.4, 1), (9.0, -1)):
    k.box(S, u, PLAT, 0, (0.2, 2.15, 2.5), PAINT, DARK, res=0.4, solid=True)
    for f_ in (1, -1):
        poster(S, u + f_ * 0.1, PLAT + 1.25, 0.6, (f_, 0), 1.05, 1.05, "netz")
        poster(S, u + f_ * 0.1, PLAT + 1.2, -0.6, (f_, 0), 0.9, 1.2, "info")
# hängende Schilder: Gleise, Namen, Ausgang; Tafeln und Uhren bekommen ihren Text im Spiel
for u in (-46.5, -6.5, 17.0):
    for s in (-1, 1):
        sign(S, u, PLAT + 2.95, s * 3.35, (1, 0), 1.35, 0.45, "gleis1" if s > 0 else "gleis2", back=True)
        k.bar(S.p3(u, PLAT + 3.18, s * 3.35), S.p3(u, SLAB if u < NORTH else VAULT, s * 3.35), 0.04, 0.04, METAL, DARK, res=1.5)
for u in (-39.6, 14.5):
    sign(S, u, PLAT + 2.95, 0, (1, 0), 3.4, 0.6, "name", back=True)
    for t in (-1.4, 1.4):
        k.bar(S.p3(u, PLAT + 3.25, t), S.p3(u, SLAB if u < NORTH else VAULT, t), 0.04, 0.04, METAL, DARK, res=1.5)
for u, d in ((-9.0, -1), (-39.2, 1)):
    sign(S, u, PLAT + 3.55, 0, (1 if d < 0 else -1, 0), 3.4, 0.43, "weg_halle")


def board(u, y, v, face, w, h, kind, ceil):
    k.box(S, u, y - h / 2, v, (0.16, h, w), PAINT, BLACK, res=0.5)
    for t in (-w * 0.4, w * 0.4):
        k.bar(S.p3(u, y + h / 2, v + t), S.p3(u, ceil, v + t), 0.04, 0.04, METAL, DARK, res=1.5)
    for f_ in face:
        meta["labels"].append({"kind": kind, "pos": world(S, u + f_ * 0.09, y, v), "dir": [round(c, 4) for c in S.d3(f_, 0)], "w": w, "h": h})


board(-24.0, HALL_TOP - 1.0, 0, (1, -1), 3.2, 0.95, "tafel", HALL_TOP)
for u in (-3.5, 7.6):
    for s in (-1, 1):
        board(u, PLAT + 2.95, s * 3.6 if u > 0 else s * 3.6, (1, -1), 2.2, 0.62, "gleis1" if s > 0 else "gleis2", SLAB if u < NORTH else VAULT)
for u in (-41.8, -12.5 + 14.8 + 17.4):
    board(u, PLAT + 3.0, 0, (1, -1), 0.72, 0.72, "uhr", SLAB if u < NORTH else VAULT)

# ------------------------------------------------------------------------------------------------------------------ Einrichtung der Halle
k.section = "halle"
# Büdchen an der Westwand
ku, kv = KIOSK
W, D, HK = 5.2, 2.3, 2.75
v0, v1 = kv - D / 2 - 0.2, kv + D / 2 + 0.6
k.box(S, ku, HALL + HK, (v0 + v1) / 2, (W + 0.4, 0.16, v1 - v0 + 0.3), PAINT, lin(70, 46, 40), res=0.3)
for t in (-W / 2, W / 2):
    k.box(S, ku + t, HALL, (v0 + v1) / 2, (0.12, HK, v1 - v0), PANEL, lin(196, 188, 168), res=0.3, solid=True)
k.box(S, ku, HALL, v0 + 0.25, (W - 0.1, 1.05, 0.5), WOOD, lin(112, 72, 42), res=0.25)
k.box(S, ku, HALL + 1.05, v0 + 0.22, (W, 0.05, 0.66), METAL, STEEL, res=0.3)
k.prism_hull(S, [(ku - W / 2, v0), (ku + W / 2, v0), (ku + W / 2, v1), (ku - W / 2, v1)], HALL, HALL + 1.1)
k.hull([S.p3(ku + a, y, v) for a in (-W / 2, W / 2) for y in (HALL + HK, HALL + HK + 0.2) for v in (v0, v1)])
k.quad(S.p3(ku - W / 2, HALL + 0.9, v1 - 0.55), S.p3(ku + W / 2, HALL + 0.9, v1 - 0.55), S.p3(ku + W / 2, HALL + HK, v1 - 0.55), S.p3(ku - W / 2, HALL + HK, v1 - 0.55),
       SIGN, WHITE, uv=atlas.corners("regal"))
sign(S, ku, HALL + HK + 0.36, v0 - 0.08, (0, -1), 3.9, 0.6, "kiosk")
k.lamp(S, S.p3(ku, HALL + HK - 0.02, (v0 + v1) / 2 - 0.2), (1, 0), 4.2, 0.18, (0, -1, 0), WARM * 15)
rng = np.random.default_rng(3)
for j in range(16):
    x = ku - W / 2 + 0.3 + j * 0.31
    c = [RED, OCKER, PETROL, WHITE, lin(60, 110, 60)][rng.integers(5)]
    k.box(S, x, HALL + 1.1, v0 + 0.2 + rng.random() * 0.15, (0.12 + rng.random() * 0.12, 0.08 + rng.random() * 0.2, 0.14), PAINT, c, res=0.5)
meta["kiosk"] = {"stand": world(S, ku, HALL, v0 - 1.1), "seller": world(S, ku - 0.7, HALL, v0 + 1.0), "yaw": round(math.atan2(-S.d3(0, -1)[0], -S.d3(0, -1)[2]), 4), "counter": world(S, ku, HALL + 1.1, v0)}

# Fahrkartenautomaten an der Ostwand
meta["machines"] = []
for j in range(3):
    u, v = -27.4 + j * 1.35, -14.35
    k.box(S, u, HALL, v, (0.95, 1.95, 0.62), PAINT, RED, res=0.3, solid=True, skip="b")
    c = S.p3(u, 0, v + 0.312)
    r = np.asarray(S.d3(1, 0)) * 0.42
    a = np.asarray(c)
    k.quad(a - r + [0, HALL + .25, 0], a + r + [0, HALL + .25, 0], a + r + [0, HALL + 1.88, 0], a - r + [0, HALL + 1.88, 0], SIGN, WHITE, uv=atlas.corners("automat")) if False else \
        k.quad(a + r + [0, HALL + .25, 0], a - r + [0, HALL + .25, 0], a - r + [0, HALL + 1.88, 0], a + r + [0, HALL + 1.88, 0], SIGN, WHITE, uv=atlas.corners("automat"))
    meta["machines"].append({"pos": world(S, u, HALL + 1.2, v + 0.3), "stand": world(S, u, HALL, v + 1.1)})
k.lamp(S, S.p3(-26.0, HALL + 2.35, -14.1), (1, 0), 3.6, 0.12, (0, -1, 0), COOL * 12)
k.box(S, -26.0, HALL + 2.36, -14.35, (4.3, 0.12, 0.8), METAL, STEEL, res=0.4)


# Wandschmuck: Pläne und Plakate; Punkt und Richtung vom Oval
def on_wall(t_u, side):
    ring = [p for p in oval_ring(1.0, 720)]
    best = min((p for p in ring if p[1] * side > 0), key=lambda p: abs(p[0] - t_u))
    i = ring.index(best)
    a, b = ring[i - 4], ring[(i + 4) % 720]
    tx, ty = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(tx, ty)
    return best, (-ty / ln, tx / ln)


for t_u, side, w, h, name, y in ((-36.0, -1, 3.4, 2.1, "w_radio", 1.45), (-15.5, -1, 3.4, 2.1, "w_matratze", 1.45), (-9.5, -1, 1.7, 1.7, "netz", 1.5), (-7.2, -1, 1.7, 1.7, "umgebung", 1.5),
                                 (-36.5, 1, 1.7, 1.7, "netz", 1.5), (-34.2, 1, 1.7, 1.7, "umgebung", 1.5), (-13.5, 1, 3.4, 2.1, "w_pizza", 1.45), (-31.8, 1, 1.1, 1.5, "info", 1.5), (-32.0, -1, 1.1, 1.5, "info", 1.5)):
    (u, v), n = on_wall(t_u, side)
    poster(S, u + n[0] * 0.05, HALL + y, v + n[1] * 0.05, n, w, h, name)
# Wegweiser zu den Ausgängen
sign(S, -50.4, HALL_TOP - 1.0, -2.9, (1, 0), 3.6, 0.45, "weg_bonner")
sign(S, -43.8, HALL_TOP - 1.0, 8.9, (0.25, -1), 3.6, 0.45, "weg_mero")
for u, v, du, dv in ((-50.4, -2.9, 0, 1), (-43.8, 8.9, 1, 0.25)):
    for t in (-1.5, 1.5):
        k.bar(S.p3(u + du * t, HALL_TOP - 0.78, v + dv * t), S.p3(u + du * t, HALL_TOP, v + dv * t), 0.04, 0.04, METAL, DARK, res=1.5)
for u, v in ((-31.0, 6.4), (-17.0, -6.4), (-5.5, 6.6), (-44.0, -8.6)):
    bin_(u, v, HALL)
# Bänke in der Halle
for u, v in ((-18.6, 12.6), (-29.6, 12.9)):
    k.box(S, u, HALL + 0.42, v, (2.2, 0.07, 0.5), WOOD, lin(120, 78, 44), res=0.3)
    for t in (-0.8, 0.8):
        k.box(S, u + t, HALL, v, (0.1, 0.42, 0.42), METAL, DARK, res=0.5)
    k.prism_hull(S, [(u - 1.1, v - 0.25), (u + 1.1, v - 0.25), (u + 1.1, v + 0.25), (u - 1.1, v + 0.25)], HALL, HALL + 0.48)


# ------------------------------------------------------------------------------------------------------------------ Tunnel
def real_tracks():
    doc = json.loads((ROOT / "tools/kiez/ubahn.json").read_text())
    out = []
    for ln in doc["lines"]:
        pts = [S.inv(*p) for p in zip(ln["line"][0::2], ln["line"][1::2])]
        if ln["class"] != "planned" and LineString(pts).distance(Point(0, 0)) < 12.0 and "Nord" in str(ln.get("name")):
            out.append(sorted(pts))
    assert len(out) == 2
    return sorted(out, key=lambda q: np.interp(0.0, [p[0] for p in q], [p[1] for p in q]))


k.section = "tunnel"
meta["tracks"] = []
real = real_tracks()
for ti, c in enumerate((-TRACK_V, TRACK_V)):
    us, vs = [p[0] for p in real[ti]], [p[1] for p in real[ti]]
    whole = []
    for end, s in ((B0, -1), (B1, 1)):
        path = []
        for j in range(int(TUBE / 4) + 1):
            t = j * 4.0
            w = min(1.0, max(0.0, t - 4.0) / 60.0)
            w = w * w * (3 - 2 * w)
            path.append((end + s * t, c * (1 - w) + float(np.interp(end + s * t, us, vs)) * w))
        whole.append(path)
        rings = []
        for j, (u, v) in enumerate(path):
            a, b = path[max(j - 1, 0)], path[min(j + 1, len(path) - 1)]
            tu, tv = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(tu, tv)
            if j == 0:
                tu, tv, ln = s, 0.0, 1.0
            nu, nv = -tv / ln * s, tu / ln * s          # immer nach +v
            rings.append([S.p3(u + nu * o, y, v + nv * o) for o, y in PROFILE])
            rings[-1].append((u, v, nu, nv))
        for j in range(len(rings) - 1):
            r0, r1 = rings[j], rings[j + 1]
            far = max(0.25, 1.0 - j / len(rings))
            for m in range(8):
                n = (m + 1) % 8
                q = (r0[m], r0[n], r1[n], r1[m]) if s < 0 else (r0[n], r0[m], r1[m], r1[n])
                k.quad(*q, TRACK, (DIRT if m == 0 else CONC_D) * far, res=0.35)
            (u0, v0_, nu0, nv0), (u1, v1_, nu1, nv1) = r0[8], r1[8]
            for g in (-0.72, 0.72):
                a, b = (u0 + nu0 * g, v0_ + nv0 * g), (u1 + nu1 * g, v1_ + nv1 * g)
                k.bar(S.p3(a[0], (PIT + RAIL - .16) / 2, a[1]), S.p3(b[0], (PIT + RAIL - .16) / 2, b[1]), 0.52, RAIL - .16 - PIT, TRACK, CONC_D * far, res=0.5)
                k.bar(S.p3(a[0], RAIL - .08, a[1]), S.p3(b[0], RAIL - .08, b[1]), 0.07, 0.16, METAL, lin(120, 112, 104) * far, res=0.8)
            k.hull([p for p in (*r0[:2], *r1[:2])] + [(p[0], p[1] - 0.6, p[2]) for p in (*r0[:2], *r1[:2])])
            for m, n in ((1, 2), (7, 0)):
                o = 0.35 if m == 1 else -0.35
                k.hull([(p[0] + S.d3(q[2] * o, q[3] * o)[0] * e, p[1], p[2] + S.d3(q[2] * o, q[3] * o)[2] * e) for r, q in ((r0, r0[8]), (r1, r1[8])) for p in (r[m], r[n]) for e in (0, 1)])
            k.hull([(p[0], y, p[2]) for r in (r0, r1) for p in (r[3], r[6]) for y in (-8.0, -7.4)])
            # Kabelpritsche und Laterne an der Wand
            side = -1 if c > 0 else 1
            a, b = r0[8], r1[8]
            pa, pb = S.p3(a[0] + a[2] * 2.05 * side, PLAT + 1.0, a[1] + a[3] * 2.05 * side), S.p3(b[0] + b[2] * 2.05 * side, PLAT + 1.0, b[1] + b[3] * 2.05 * side)
            k.bar(pa, pb, 0.14, 0.07, METAL, DARK * far, res=1.5)
            if j % 4 == 2 and j < 14:
                k.lamp(S, S.p3(a[0] + a[2] * 2.12 * side, PLAT + 1.7, a[1] + a[3] * 2.12 * side), (1, 0), 0.4, 0.14, S.d3(-a[2] * side, -a[3] * side), WARM * (26 if j < 5 else 12))
        last = rings[-1]
        k.quad(last[0], last[1], last[2], last[7], PAINT, BLACK * 0, res=2.0) if s < 0 else k.quad(last[1], last[0], last[7], last[2], PAINT, BLACK * 0, res=2.0)
        k.quad(last[7], last[2], last[3], last[6], PAINT, BLACK * 0, res=2.0) if s < 0 else k.quad(last[2], last[7], last[6], last[3], PAINT, BLACK * 0, res=2.0)
        k.hull([(p[0] + S.d3(s * e, 0)[0], p[1], p[2] + S.d3(s * e, 0)[2]) for p in (last[0], last[1], last[2], last[7], last[3], last[6]) for e in (-1.0, 0.3)])
        # Absperrung 12 m vor dem Ende: weiter geht es erst mit dem Zug
    line = [world(S, u, RAIL, v) for u, v in reversed(whole[0])] + [world(S, u, RAIL, v) for u, v in whole[1]]
    meta["tracks"].append({"gleis": 2 if c < 0 else 1, "line": line})

# ------------------------------------------------------------------------------------------------------------------ Wege, Zonen, Klang
meta["zones"] = {
    "hall": [world(S, u, HALL, v)[0::2] for u, v in list(oval.exterior.coords)[:-1:3]],
    "box": [world(S, u, 0, v)[0::2] for u, v in ((B0 - TUBE - 2, -SIDE - 6), (B1 + TUBE + 2, -SIDE - 6), (B1 + TUBE + 2, SIDE + 6), (B0 - TUBE - 2, SIDE + 6))]}
meta["frame"] = {"origin": world(S, 0, 0, 0), "u": [round(c, 5) for c in S.d3(1, 0)], "v": [round(c, 5) for c in S.d3(0, 1)]}
pt = lambda u, v, y: world(S, u, y, v)
A_foot, B_foot = to_station(STAIRS[0], STAIR_LEN[0] + 1.5, 0), to_station(STAIRS[1], STAIR_LEN[1] + 1.2, 0)
meta["nodes"] = {"passA": pt(*A_foot, HALL), "passB": pt(*B_foot, HALL), "inA": pt(-49.0, -2.6, HALL), "inB": pt(-46.0, 7.0, HALL), "west": pt(-34.0, 4.9, HALL), "east": pt(-34.0, -4.9, HALL),
                 "mid": pt(-24.0, 1.5, HALL), "midE": pt(-24.0, -4.9, HALL), "midW": pt(-24.0, 4.9, HALL), "north": pt(-7.5, 4.9, HALL), "window": pt(3.6, 3.2, HALL),
                 "kiosk": meta["kiosk"]["stand"], "tickets": meta["machines"][1]["stand"]}
meta["links"] = [["passA", "inA"], ["passB", "inB"], ["inA", "inB"], ["inA", "east"], ["inB", "west"], ["inA", "west"], ["west", "midW"], ["east", "midE"], ["midW", "mid"], ["midE", "mid"],
                 ["midW", "north"], ["north", "window"], ["midW", "kiosk"], ["midE", "tickets"]]
meta["banks"] = [{"top": pt(a - d * 2.4, 0, HALL), "foot": pt(a + d * (RUN + 2.2), 0, PLAT), "stair_top": pt(a - d * 0.2, 0, HALL), "stair_foot": pt(a + d * (RUN + 0.3), 0, PLAT)} for a, d in BANKS]
meta["wait_spots"] = [pt(u, s * v, PLAT) + [s] for u, v in ((-50, 3.6), (-47.5, 3.9), (-41, 3.5), (-33, 4.1), (-25.5, 3.4), (-22, 3.8), (-15, 4.1), (-7, 3.5), (-4, 4.0), (5, 3.4), (11, 3.8), (15.5, 3.4), (20, 3.9), (25, 3.4), (30, 3.8), (34, 3.5)) for s in (-1, 1)]
meta["sounds"] = {"vent": [pt(-40, 0, HALL + 3.6), pt(-6, 0, PLAT + 4.5), pt(28, 0, PLAT + 8)], "tunnel": [pt(B0 - 20, -TRACK_V, PLAT), pt(B1 + 20, TRACK_V, PLAT)], "gong": [pt(-24, 0, HALL + 3.6), pt(-30, 0, PLAT + 4.6), pt(18, 0, PLAT + 6)]}
MIRROR = (-58.0, -16.0, 100.0, 32.0)          # u, v, Länge, Breite des Spiegelbilds


def mirror(path, px=16):
    """Alles Leuchtende an den Decken von unten gesehen: R Halle, G Bahnsteig, B Tageslicht. Der blanke Boden spiegelt darin (Shader)."""
    from PIL import Image, ImageDraw
    img = [Image.new("L", (int(MIRROR[2] * px), int(MIRROR[3] * px)), 12) for _ in range(3)]
    for lp in k.lamps:
        u, v = S.inv(lp.mid[0], -lp.mid[2])
        d = np.array([lp.along[0] * S.d3(1, 0)[0] + lp.along[2] * S.d3(1, 0)[2], lp.along[0] * S.d3(0, 1)[0] + lp.along[2] * S.d3(0, 1)[2]])
        if lp.normal[1] > -0.9 and not (lp.mid[1] > -1 and not lp.day):
            continue
        n = np.array([-d[1], d[0]])
        w = max(lp.width, 0.2)
        c = [(u + d[0] * lp.length / 2 * a + n[0] * w / 2 * b, v + d[1] * lp.length / 2 * a + n[1] * w / 2 * b) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        if lp.mid[1] > HALL and lp.mid[1] < HALL + PASS + 0.05 and not lp.day:
            pass
        ch = 2 if lp.day else (0 if lp.mid[1] > HALL else 1)
        val = 255 if lp.day else int(min(255, 255 * (max(lp.power) / 21.0)))
        ImageDraw.Draw(img[ch]).polygon([((x - MIRROR[0]) * px, (y - MIRROR[1]) * px) for x, y in c], fill=val)
    Image.merge("RGB", img).save(path, optimize=True)


meta["mirror"] = {"rect": MIRROR, "hall": HALL_TOP - 0.1, "platform": SLAB - 0.08}
meta["skylight"] = pt(*sc, HALL_TOP)
meta["hulls"] = k.hulls

if __name__ == "__main__":
    k.bake(rays=24 if FAST else 128, bounces=2)
    k.save_light(ROOT / "assets/underground/suedtor_licht.png")
    mirror(ROOT / "assets/underground/suedtor_spiegel.png")
    size = Writer().write(ROOT / "assets/underground/suedtor.glb", k.nodes())
    (ROOT / "data/underground/suedtor.json").write_text(json.dumps(meta, separators=(",", ":"), ensure_ascii=False))
    print(f"  suedtor.glb {size / 1024:.0f} KB, {sum(len(c.tris[1]) for c in k.charts)} Dreiecke, {len(k.hulls)} feste Körper, {len(k.lamps)} Lampen")
