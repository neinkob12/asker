"""Haltestelle der Stadtbahn, Oberleitung und Masten (Regeln wie im Browser-Spiel: life/tramView.ts).

Die zwei langen Gleise (Linien über 200 m) werden zuerst geglättet und gegeneinander ausgerichtet (`prepare_rails`): weiche Bögen
statt Knicke, ein Gleisabstand, bei dem zwei Bahnen aneinander vorbeikommen, und Geraden an den Halten.
An jedem Halt aus `STOPS` (Auftrag 56) bekommt jedes Gleis einen Bahnsteig rechts in Fahrtrichtung: 1,62 bis 3,42 m von der Achse,
so lang wie der Zug (zwei gekuppelte Wagen) plus Auslauf, mit weißer Kante und Leitstreifen am Gleis, Wartehäuschen aus Glas mit
dem Rücken vom Gleis weg, Haltestellenschild und zwei roten Automaten. Seit Auftrag 63 liegt die Kante gut einen halben Meter über dem
Gleisbett: An den Enden führen flache Rampen hinauf, von hinten zwei Stufen, wo der Gehweg Platz lässt, sonst steht ein Geländer.
Die Abfahrtstafel baut das Spiel selbst (scripts/life/tram/tram_boards.gd), hier wird nur ihr Platz frei gehalten (`displays`).
Dazu Fahrdraht in 5,5 m (Stützpunkte der Gleislinie) und Masten alle 34 m rechts vom Gleis.

Koordinaten hier: Daten (x nach Osten, y nach Norden); die Geometrie wird direkt in Godot-Koordinaten (x, hoch, z = -y) gebaut.
"""
from __future__ import annotations

import math

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from glb import Material, Node
from meshkit import Soup, quad_facing

TRAM_HALF = 1.535            # halbe Breite der breitesten Stelle der Bahn (Führerstand, assets/vehicles/tram_nf_cab.glb)
GAP = 0.085                  # Spalt zwischen Bahn und Bahnsteigkante (Soll 5 bis 10 cm)
PLATFORM_FROM = round(TRAM_HALF + GAP, 3)   # Kante des Bahnsteigs von der Gleisachse: 1,62 m
PLATFORM_TO = PLATFORM_FROM + 1.8           # Breite 1,8 m
STRAIGHT_HALF = 46.0         # das Gleis wird 46 m vor und hinter dem Haltepunkt gerade gezogen (Zug 29 m, Bahnsteig 60 m)
PLATFORM_TOP = 0.60          # Oberkante des Bahnsteigs über der Fahrbahn (Gehweg 0,14): 0,585 m über dem Gleisbett (Auftrag 63);
                             # die Bahn hat ihren Boden auf derselben Höhe (build_transit.py, LIFT)
RAMP_MAX, RAMP_MIN = 4.6, 2.4               # Rampe an jedem Ende: 10 % Steigung, kürzer nur, wo der Gehweg endet
STEPS, STEP_DEPTH = 2, 0.3                  # Stufen an der Rückseite (Steigung 15 cm)
STEPS_ROOM = 0.3             # so viel Gehweg muss hinter der untersten Stufe frei bleiben
SHELTER_SPAN = (-5.3, 3.2)   # von der Mitte des Bahnsteigs: hier stehen Automaten, Wartehäuschen und Plakat, also keine Stufen
OPENINGS = (-21.0, -10.0, 10.0, 21.0)       # Bahnsteige mit Geländer: hier führen 3 m breite Stufen hindurch
SIGN_BACK = 14.1             # Stationsschild hinter der Abfahrtstafel (tram_balance.gd, SIGN_BACK)
DISPLAY_AT, DISPLAY_OFF = 6.4, PLATFORM_TO - 0.22   # Mast der Abfahrtstafel: längs von der Mitte, quer von der Gleisachse
LAMPS = (-25.0, -12.5, 4.6, 14.5, 26.0)     # Kelchlaternen (nach Fotos des Spielers): Soll-Lage längs von der Mitte, alle 10 bis 15 m; die letzte hat zwei Kelche
LAMP_OFF, LAMP_POLE, LAMP_CUP = PLATFORM_TO - 0.2, 3.85, 0.45     # quer von der Gleisachse, Höhe des Mastes, Höhe des Kelchs darüber
BINS = (1, 3)                # neben diesen Laternen steht ein schmaler Abfallbehälter
WIRE_H = 5.5
MAST_STEP = 34.0
TRAIN_LENGTH = 9.4 + 0.55 + 8.6 + 0.55 + 9.4 + 0.5 + 9.4 + 0.55 + 8.6 + 0.55 + 9.4   # zwei gekuppelte Wagen, transit.ts
STOP = (62.0, -73.0)         # der Haupthalt (hier steht die Kulisse, hier beginnt die Geschichte)
# Alle Halte (Auftrag 56), Daten-Koordinaten. Echte Namen auf Wunsch des Spielers (OpenStreetMap; „Schönhauser Straße“ liegt in echt weiter südlich). `half`: so weit wird das Gleis vor und hinter dem Punkt gerade
# gezogen. Gewählt sind Stücke, die von selbst fast gerade sind und auf beiden Seiten Platz bis zur Fahrbahn haben.
# `rail`: Geländer an der Rückseite (Chlodwigplatz bleibt offen, dort geht man vom Gehweg direkt auf den Bahnsteig).
STOPS = [
    {"name": "Chlodwigplatz", "at": STOP, "half": STRAIGHT_HALF, "rail": False},
    {"name": "Ulrepforte", "at": (-542.0, 243.5), "half": 42.0, "rail": True},
    {"name": "Ubierring", "at": (400.0, 49.0), "half": 42.0, "rail": True},
    {"name": "Schönhauser Straße", "at": (570.5, 17.0), "half": 40.0, "rail": True},
]
SMOOTH = 6.0                 # Glättung der Gleise: Standardabweichung in Metern (Knicke der Kartendaten verschwinden)
TRACK_HALF = 1.6             # kleinster halber Abstand der Gleisachsen (zwei Bahnen, 3,07 m breit, kommen vorbei)
CURVE_EXTRA = 9.0            # in Bögen mehr Abstand: halber Zuschlag = CURVE_EXTRA / Radius (Wagenecken schwenken aus)
WIRE_STEP = 6.0              # höchstens so weit liegen zwei Stützpunkte von Gleis und Fahrdraht auseinander
RAIL_TOL = 0.012             # so genau folgen die Stützpunkte der glatten Linie
TRAM_FRONT = 4.905           # Spitze der Bahn vor dem Ursprung des vorderen Wagens (Modell tram_nf_cab, vorn bei -Z)
TRAM_REAR = 24.1             # Heck der Bahn hinter dem Ursprung (Führerstand, Mittelteil, Führerstand; 29 m lang)
CURB = 0.14

M = {
    "concrete": Material("concrete", (0.46, 0.45, 0.43, 1), roughness=0.92),
    "edge": Material("edge", (0.78, 0.76, 0.68, 1), roughness=0.8),
    "steel": Material("steel", (0.2, 0.22, 0.24, 1), metallic=0.5, roughness=0.5),
    "glass": Material("glass", (0.6, 0.72, 0.8, 0.22), roughness=0.08, blend=True),
    "wood": Material("wood", (0.34, 0.24, 0.15, 1), roughness=0.8),
    "yellow": Material("yellow", (0.95, 0.74, 0.14, 1), roughness=0.5),
    "green": Material("green", (0.06, 0.4, 0.2, 1), roughness=0.6),
    "ad": Material("ad", (0.80, 0.72, 0.58, 1), roughness=0.5, emissive=(0.5, 0.45, 0.36)),
    "ticket": Material("ticket", (0.36, 0.05, 0.045, 1), roughness=0.7),
    "dark": Material("dark", (0.05, 0.055, 0.06, 1), roughness=0.35),
    # Belag der Bahnsteige: Muster aus shaders/bahnsteig.gdshader, UV in Metern (längs, quer)
    "paver": Material("paver", (0.40, 0.395, 0.38, 1), roughness=0.9),
    "studs": Material("studs", (0.115, 0.12, 0.125, 1), roughness=0.85),
    "groove": Material("groove", (0.62, 0.50, 0.30, 1), roughness=0.85),
    "post": Material("post", (0.42, 0.44, 0.45, 1), metallic=0.4, roughness=0.5),
    "bin": Material("bin", (0.10, 0.105, 0.11, 1), roughness=0.6),
    "cup": Material("cup", (0.86, 0.90, 0.92, 1), roughness=0.4, emissive=(0.80, 0.91, 1.0)),
}


def g(x, y, h):
    return (x, h, -y)


def board(info, kind, x, y, h, dx, dy, half_thick):
    """Tafel mit Beschriftung: je eine Seite nach beiden Richtungen quer zu (dx, dy) (längs des Gleises). Godot baut daraus
    Label3D (scripts/world_builder.gd, _add_stops); Eintrag: [Art, x, Höhe, z, Normale x, Normale z] in Godot-Koordinaten."""
    nx, nz = dy, dx                       # quer zum Gleis nach rechts (Daten (dy, −dx)) in Godot-Koordinaten (x, −y)
    for sign in (1, -1):
        info["boards"].append([kind, round(x + nx * sign * (half_thick + 0.003), 3), round(h, 3),
                               round(-y + nz * sign * (half_thick + 0.003), 3), round(nx * sign, 4), round(nz * sign, 4)])


def at(line: LineString, s: float):
    s = min(max(s, 0.0), line.length)
    a = line.interpolate(s)
    b = line.interpolate(min(s + 0.5, line.length)) if s + 0.5 <= line.length else line.interpolate(max(s - 0.5, 0.0))
    dx, dy = (b.x - a.x, b.y - a.y) if s + 0.5 <= line.length else (a.x - b.x, a.y - b.y)
    ln = math.hypot(dx, dy) or 1.0
    return a.x, a.y, dx / ln, dy / ln


def long_rails(roads):
    lines = []
    for r in roads:
        if r["class"] == "rail":
            line = LineString(list(zip(r["line"][0::2], r["line"][1::2])))
            if line.length > 200:
                lines.append(line)
    return lines[:2]


def stop_span(line, stop=STOP):
    """Bahnsteig am Gleis: (Anfang, Ende, Mitte) als Strecke s längs der Linie. Der Zug (zwei gekuppelte Wagen) passt hinein."""
    stop_s = min(line.length - 5, line.project(Point(*stop)) + TRAIN_LENGTH / 2)
    frm = max(0.0, stop_s - TRAIN_LENGTH - 1.5)
    to = min(line.length, stop_s + 1.0)
    return frm, to, (frm + to) / 2


def _smooth(values, sigma):
    """Gauß-Glättung einer Spalte je Meter, die Bögen kaum schrumpfen lässt (doppelte Anwendung mit Rückgabe des Fehlers)."""
    n = int(sigma * 4)
    k = np.exp(-0.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    k /= k.sum()

    def once(v):
        # Enden gerade fortsetzen, sonst zöge die Glättung sie nach innen
        head = v[0] + (v[1] - v[0]) * np.arange(-n, 0)
        tail = v[-1] + (v[-1] - v[-2]) * np.arange(1, n + 1)
        return np.convolve(np.concatenate([head, v, tail]), k, mode="valid")
    first = once(values)
    return first + once(values - first)


def _to_edge(pts, area):
    """Verlängert die Linie an beiden Enden gerade bis an den Kartenrand und schneidet, was darüber hinausgeht, ab."""
    x0, _, x1, _ = area

    def fix(p):
        west = p[0][0] < 0
        edge = x0 if west else x1
        while len(p) > 2 and ((p[1][0] <= edge) if west else (p[1][0] >= edge)):
            p = p[1:]
        (ax, ay), (bx, by) = p[0], p[1]
        f = (edge - bx) / (ax - bx)
        return [(edge, by + (ay - by) * f)] + p[1:]
    return fix(fix(pts)[::-1])[::-1]


def prepare_rails(roads):
    """Richtet die zwei Durchgangsgleise aus: gemeinsame Mittellinie, je Meter ein Punkt, an den Halten gerade, sonst geglättet;
    die Gleise liegen im Abstand der Kartendaten (mindestens 2 x TRACK_HALF, in Bögen mehr) links und rechts davon.
    Gibt die Mittellinie zurück; ersetzt `line` der beiden Gleise."""
    from kiez_data import AREA
    rails = [r for r in roads if r["class"] == "rail"
             and LineString(list(zip(r["line"][0::2], r["line"][1::2]))).length > 200][:2]
    l0, l1 = [LineString(list(zip(r["line"][0::2], r["line"][1::2]))) for r in rails]
    n = int(l0.length)
    ctr, half = [], []
    for k in range(n + 1):
        p = l0.interpolate(l0.length * k / n)
        q = l1.interpolate(l1.project(p))
        ctr.append(((p.x + q.x) / 2, (p.y + q.y) / 2))
        half.append(p.distance(q) / 2)
    ctr, half = np.array(ctr), np.array(half)
    # am Rand endet das andere Gleis früher: dort gilt der Abstand ein Stück weiter innen
    half[:12], half[-12:] = half[12], half[-13]
    shift = ctr.copy()
    for k in list(range(12)) + list(range(n - 11, n + 1)):
        j = 12 if k < 12 else n - 12
        step = ctr[13] - ctr[12] if k < 12 else ctr[n - 12] - ctr[n - 13]
        shift[k] = ctr[j] + step * (k - j)
    ctr = shift
    mid = LineString(ctr)
    spans = []
    for st in STOPS:
        s = mid.project(Point(*st["at"]))
        i, j = int(round(s - st["half"])), int(round(s + st["half"]))
        spans.append((i, j))
        d = ctr[j] - ctr[i]
        u = d / np.hypot(*d)
        rel = ctr[i:j + 1] - ctr[i:j + 1].mean(axis=0)
        base = ctr[i:j + 1].mean(axis=0)
        ctr[i:j + 1] = base + np.outer(rel @ u, u)          # auf die Gerade durch die Mitte, in Richtung der Sehne
    ctr = np.column_stack([_smooth(ctr[:, 0], SMOOTH), _smooth(ctr[:, 1], SMOOTH)])
    tan = np.gradient(ctr, axis=0)
    tan /= np.hypot(tan[:, 0], tan[:, 1])[:, None]
    bend = np.hypot(*np.gradient(tan, axis=0).T) / np.hypot(*np.gradient(ctr, axis=0).T)      # 1 / Radius
    half = np.maximum(_smooth(half, 10.0), TRACK_HALF)
    for i, j in spans:
        half[max(i - 4, 0):j + 5] = max(half[i:j + 1].mean(), TRACK_HALF)
    half = _smooth(half, 5.0) + np.maximum(_smooth(bend, 8.0), 0.0) * CURVE_EXTRA * (bend > 0)
    nrm = np.column_stack([tan[:, 1], -tan[:, 0]])          # rechts in Fahrtrichtung von Gleis 0
    for r, sign in zip(rails, (1.0, -1.0)):
        # Rechtsverkehr: Gleis 0 liegt rechts der Mitte, Gleis 1 (Gegenrichtung) auf der anderen Seite
        side = 1.0 if sign * _right_of(l0, l1) > 0 else -1.0
        pts = LineString(ctr + nrm * (half * side)[:, None]).simplify(RAIL_TOL)
        pts = _to_edge([(x, y) for x, y in pts.coords], AREA)
        if sign < 0:
            pts = pts[::-1]
        dense = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            m = max(1, math.ceil(math.dist(a, b) / WIRE_STEP))
            dense += [(a[0] + (b[0] - a[0]) * q / m, a[1] + (b[1] - a[1]) * q / m) for q in range(1, m + 1)]
        r["line"] = [round(v, 3) for c in dense for v in c]
    return mid


def _right_of(l0, l1):
    """+1, wenn Gleis 0 rechts (in seiner Fahrtrichtung) von Gleis 1 liegt, sonst -1."""
    total = 0.0
    for f in (0.2, 0.4, 0.6, 0.8):
        x, y, dx, dy = at(l0, l0.length * f)
        q = l1.interpolate(l1.project(Point(x, y)))
        total += -((q.x - x) * dy - (q.y - y) * dx)
    return 1.0 if total > 0 else -1.0


def straighten_stop(roads):
    """Gleise ausrichten (`prepare_rails`); alle Werkzeuge rufen das vor der ersten Benutzung der Gleise auf. Gibt je Gleis
    (Mitte, Winkel in Grad) am Haupthalt zurück."""
    prepare_rails(roads)
    out = []
    for line in long_rails(roads):
        x, y, dx, dy = at(line, stop_span(line)[2])
        out.append((round(x, 2), round(y, 2), round(math.degrees(math.atan2(dy, dx)), 3)))
    return out


def build_platform(line, stop, walk, plat, furn, glass, info):
    """Ein Bahnsteig mit Ausstattung am Gleis `line` beim Halt `stop` (Eintrag aus STOPS)."""
    frm, to, mid_s = stop_span(line, stop["at"])
    info["names"].append(stop["name"])

    def side(s, off):
        x, y, dx, dy = at(line, s)
        return x + dy * off, y - dx * off          # rechts vom Gleis in Fahrtrichtung

    # --- Bahnsteig: Streifen von `frm` bis `to`, Rampen an den Enden
    steps = max(2, int((to - frm) / 1.0))
    ss = [frm + (to - frm) * k / steps for k in range(steps + 1)]
    inner = [side(s, PLATFORM_FROM) for s in ss]
    outer = [side(s, PLATFORM_TO) for s in ss]
    for k in range(len(ss) - 1):
        a0, a1, b0, b1 = inner[k], inner[k + 1], outer[k], outer[k + 1]
        up = (0, 1, 0)
        quad_facing(plat, M["concrete"], g(*a0, PLATFORM_TOP - 0.004), g(*a1, PLATFORM_TOP - 0.004), g(*b1, PLATFORM_TOP - 0.004),
                    g(*b0, PLATFORM_TOP - 0.004), up)
        # Wände: Gleisseite und Außenseite
        for (p0, p1, want) in ((a0, a1, (-1, 0, 0)), (b0, b1, (1, 0, 0))):
            x, y, dx, dy = at(line, ss[k])
            sign = -1 if p0 is a0 else 1
            nrm = (dy * sign, 0, dx * sign)        # Godot: (nx, 0, -ny) mit n = right*sign = (dy, -dx)*sign
            quad_facing(plat, M["concrete"], g(*p0, 0.0), g(*p1, 0.0), g(*p1, PLATFORM_TOP), g(*p0, PLATFORM_TOP), nrm)
    # weiße Kante am Gleis: Streifen 0,18 m breit, 1 cm über der Platte
    for k in range(len(ss) - 1):
        e0 = side(ss[k], PLATFORM_FROM + 0.02)
        e1 = side(ss[k + 1], PLATFORM_FROM + 0.02)
        f0 = side(ss[k], PLATFORM_FROM + 0.2)
        f1 = side(ss[k + 1], PLATFORM_FROM + 0.2)
        quad_facing(plat, M["edge"], g(*e0, PLATFORM_TOP + 0.008), g(*e1, PLATFORM_TOP + 0.008),
                    g(*f1, PLATFORM_TOP + 0.008), g(*f0, PLATFORM_TOP + 0.008), (0, 1, 0))
    # Belag wie auf den Fotos des Spielers: an der Kante dunkle Noppenplatten, dahinter der sandgelbe Rillenstreifen, dann Betonpflaster
    def band(mat, off0, off1, h):
        for k in range(len(ss) - 1):
            u0, u1, w = ss[k] - frm, ss[k + 1] - frm, off1 - off0
            plat.quad(M[mat], g(*side(ss[k], off1), h), g(*side(ss[k + 1], off1), h), g(*side(ss[k + 1], off0), h), g(*side(ss[k], off0), h),
                      uvs=[(u0, w), (u1, w), (u1, 0.0), (u0, 0.0)])
    band("studs", PLATFORM_FROM + 0.2, PLATFORM_FROM + 0.68, PLATFORM_TOP + 0.004)
    band("groove", PLATFORM_FROM + 0.68, PLATFORM_FROM + 0.98, PLATFORM_TOP + 0.006)
    band("paver", PLATFORM_FROM + 0.98, PLATFORM_TO, PLATFORM_TOP)
    # Sichtkante: heller Streifen oben an der Gleiswand, darunter liegt das Gleisbett gut einen halben Meter tiefer
    for k in range(len(ss) - 1):
        x, y, dx, dy = at(line, ss[k])
        e0, e1 = side(ss[k], PLATFORM_FROM - 0.004), side(ss[k + 1], PLATFORM_FROM - 0.004)
        quad_facing(plat, M["edge"], g(*e0, PLATFORM_TOP - 0.1), g(*e1, PLATFORM_TOP - 0.1), g(*e1, PLATFORM_TOP + 0.008),
                    g(*e0, PLATFORM_TOP + 0.008), (-dy, 0, -dx))

    def quad_poly(s0, s1, o0, o1):
        return Polygon([side(s0, o0), side(s1, o0), side(s1, o1), side(s0, o1)])

    def strip_poly(s0, s1, o0, o1):
        n = max(2, int(abs(s1 - s0)) + 1)
        return Polygon([side(q, o0) for q in np.linspace(s0, s1, n)] + [side(q, o1) for q in np.linspace(s1, s0, n)]).buffer(0)
    ground = walk.buffer(0.03)
    flat = lambda poly: [round(v, 2) for p in poly.exterior.coords for v in p]
    info["platforms"].append(flat(strip_poly(frm, to, PLATFORM_FROM, PLATFORM_TO)))
    # --- Rückseite: Stufen, wo der Gehweg breit genug ist, sonst Geländer
    deep = PLATFORM_TO + STEPS * STEP_DEPTH
    room = [ground.contains(quad_poly(ss[k], ss[k + 1], PLATFORM_TO + 0.05, deep + STEPS_ROOM)) for k in range(len(ss) - 1)]
    keep = [not (ss[k + 1] > mid_s + SHELTER_SPAN[0] and ss[k] < mid_s + SHELTER_SPAN[1]) for k in range(len(ss) - 1)]
    open_ = [r_ and k_ for r_, k_ in zip(room, keep)]
    if stop["rail"]:                                   # nur Durchlässe von drei Metern, verschoben bis zu einem freien Stück
        want = [False] * len(open_)
        for o in OPENINGS:
            c = int(round(mid_s + o - frm)) - 1
            for d in (0, 1, -1, 2, -2, 3, -3, 4, -4):
                if 0 <= c + d and c + d + 3 <= len(open_) and all(open_[c + d:c + d + 3]):
                    want[c + d:c + d + 3] = [True] * 3
                    break
        open_ = want
    runs, k = [], 0
    while k < len(open_):
        j = k
        while j < len(open_) and open_[j] == open_[k]:
            j += 1
        runs.append([open_[k] and j - k >= 2, k, j])
        k = j
    rise = (PLATFORM_TOP - CURB) / (STEPS + 1)
    for stairs, i, j in runs:
        s0, s1 = ss[i], ss[j]
        if stairs:
            for n_s in range(STEPS):
                h = PLATFORM_TOP - rise * (n_s + 1)
                o0, o1 = PLATFORM_TO + STEP_DEPTH * n_s, PLATFORM_TO + STEP_DEPTH * (n_s + 1)
                for q in range(i, j):
                    x, y, dx, dy = at(line, ss[q])
                    a0, a1, b0, b1 = side(ss[q], o0), side(ss[q + 1], o0), side(ss[q], o1), side(ss[q + 1], o1)
                    quad_facing(plat, M["concrete"], g(*a0, h), g(*a1, h), g(*b1, h), g(*b0, h), (0, 1, 0))
                    quad_facing(plat, M["concrete"], g(*b0, 0.0), g(*b1, 0.0), g(*b1, h), g(*b0, h), (dy, 0, dx))
                    c0, c1 = side(ss[q], o1 - 0.05), side(ss[q + 1], o1 - 0.05)      # helle Stufenkante
                    quad_facing(plat, M["edge"], g(*c0, h + 0.006), g(*c1, h + 0.006), g(*b1, h + 0.006), g(*b0, h + 0.006), (0, 1, 0))
                for q, sg in ((i, -1), (j, 1)):        # Wangen
                    x, y, dx, dy = at(line, ss[q])
                    p0, p1 = side(ss[q], o0), side(ss[q], o1)
                    quad_facing(plat, M["concrete"], g(*p0, 0.0), g(*p1, 0.0), g(*p1, h), g(*p0, h), (dx * sg, 0, -dy * sg))
            for q in range(i, j):                      # obere Kante des Bahnsteigs an den Stufen
                c0, c1, b0, b1 = side(ss[q], PLATFORM_TO - 0.05), side(ss[q + 1], PLATFORM_TO - 0.05), side(ss[q], PLATFORM_TO), side(ss[q + 1], PLATFORM_TO)
                quad_facing(plat, M["edge"], g(*c0, PLATFORM_TOP + 0.006), g(*c1, PLATFORM_TOP + 0.006), g(*b1, PLATFORM_TOP + 0.006), g(*b0, PLATFORM_TOP + 0.006), (0, 1, 0))
            info["aprons"].append(flat(strip_poly(s0, s1, PLATFORM_TO, deep)))
            info["stairs"].append([round(v, 2) for v in (*side((s0 + s1) / 2, PLATFORM_TO), *side((s0 + s1) / 2, deep), s1 - s0)])
        else:                                          # Geländer: Pfosten höchstens alle 2 m, Handlauf und Knieleiste
            off = PLATFORM_TO - 0.05
            posts = max(1, math.ceil((s1 - s0) / 2.0))
            for q in range(posts + 1):
                px_, py_ = side(s0 + (s1 - s0) * q / posts, off)
                furn.tube(M["steel"], g(px_, py_, PLATFORM_TOP), g(px_, py_, PLATFORM_TOP + 1.05), 0.025, 5)
            for h in (0.5, 1.05):
                furn.tube(M["steel"], g(*side(s0, off), PLATFORM_TOP + h), g(*side(s1, off), PLATFORM_TOP + h), 0.025, 5)
    # --- Rampen: so lang, wie der Gehweg reicht, von der Platte auf den Gehweg
    ramps = []
    for end_s, direction in ((frm, -1), (to, 1)):
        reach = RAMP_MAX
        while reach > RAMP_MIN and not ground.contains(strip_poly(end_s, end_s + direction * (reach + 0.4), PLATFORM_FROM + 0.05, PLATFORM_TO - 0.05)):
            reach -= 0.2
        foot = Point(*side(end_s + direction * (reach + 0.1), (PLATFORM_FROM + PLATFORM_TO) / 2))
        low = CURB if ground.contains(foot) else 0.0
        ramps.append((round(reach, 1), low))
        n_r = 6
        for k in range(n_r):
            f0, f1 = k / n_r, (k + 1) / n_r
            h0, h1 = PLATFORM_TOP + (low - PLATFORM_TOP) * f0, PLATFORM_TOP + (low - PLATFORM_TOP) * f1
            s0, s1 = end_s + direction * reach * f0, end_s + direction * reach * f1
            a0, a1 = side(s0, PLATFORM_FROM), side(s1, PLATFORM_FROM)
            b0, b1 = side(s0, PLATFORM_TO), side(s1, PLATFORM_TO)
            quad_facing(plat, M["concrete"], g(*a0, h0), g(*a1, h1), g(*b1, h1), g(*b0, h0), (0, 1, 0))
            for p0, p1, sgn in ((a0, a1, -1), (b0, b1, 1)):
                x, y, dx, dy = at(line, s0)
                quad_facing(plat, M["concrete"], g(*p0, 0.0), g(*p1, 0.0), g(*p1, h1), g(*p0, h0), (dy * sgn, 0, dx * sgn))
            e0, e1 = side(s0, PLATFORM_FROM + 0.02), side(s1, PLATFORM_FROM + 0.02)
            f0_, f1_ = side(s0, PLATFORM_FROM + 0.12), side(s1, PLATFORM_FROM + 0.12)
            quad_facing(plat, M["edge"], g(*e0, h0 + 0.008), g(*e1, h1 + 0.008), g(*f1_, h1 + 0.008), g(*f0_, h0 + 0.008), (0, 1, 0))
        # Handlauf an der Außenseite der Rampe
        off = PLATFORM_TO - 0.05
        rail_to = 0.75
        for h in (0.5, 1.05):
            furn.tube(M["steel"], g(*side(end_s, off), PLATFORM_TOP + h),
                      g(*side(end_s + direction * reach * rail_to, off), PLATFORM_TOP + (low - PLATFORM_TOP) * rail_to + h), 0.025, 5)
        for f in (0.0, rail_to / 2, rail_to):
            q = side(end_s + direction * reach * f, off)
            h = PLATFORM_TOP + (low - PLATFORM_TOP) * f
            furn.tube(M["steel"], g(*q, h - 0.02), g(*q, h + 1.05), 0.025, 5)
        info["aprons"].append(flat(strip_poly(end_s, end_s + direction * reach, PLATFORM_FROM, PLATFORM_TO)))
    print(f"  Bahnsteig {stop['name']}: Rampen {ramps}, Stufen " + ", ".join(f"{ss[i] - mid_s:.0f}..{ss[j] - mid_s:.0f}" for st, i, j in runs if st))

    # --- Wartehäuschen in der Mitte, Rücken vom Gleis weg
    mx, my, dx, dy = at(line, mid_s)
    yaw = math.atan2(dy, dx)                    # Drehung um Godot-Y: x-Achse des Quaders längs zum Gleis (Godot-z = -y, also Drehsinn wie atan2(dy, dx))
    # lokale Achsen: längs (dx, dy) -> Godot (dx, 0, -dy); quer nach rechts (dy, -dx) -> Godot (dy, 0, dx)
    def put(off_along, off_across, h):
        x = mx + dx * off_along + dy * off_across
        y = my + dy * off_along - dx * off_across
        return g(x, y, h)
    top = PLATFORM_TOP
    wall_off = PLATFORM_TO - 0.25
    front_off = PLATFORM_FROM + 1.0
    centre_off = (wall_off + front_off) / 2
    furn.box(M["steel"], put(0, centre_off, top + 2.45), (4.2, 0.08, 1.9), yaw)             # Dach
    for k in (-1.9, 1.9):
        furn.tube(M["steel"], put(k, wall_off, top), put(k, wall_off, top + 2.45), 0.045, 6)  # Pfosten hinten
        furn.tube(M["steel"], put(k, front_off, top), put(k, front_off, top + 2.45), 0.035, 6)   # vorn
    furn.box(M["wood"], put(0, wall_off - 0.35, top + 0.45), (2.4, 0.06, 0.38), yaw)           # Sitz
    furn.box(M["steel"], put(0, wall_off - 0.3, top + 0.3), (2.2, 0.3, 0.06), yaw)             # Stütze unter dem Sitz
    glass.box(M["glass"], put(0, wall_off, top + 1.2), (3.9, 2.1, 0.04), yaw)                  # Rückwand
    for k in (-1.9, 1.9):                                                                      # Seitenwände aus Glas
        glass.box(M["glass"], put(k, (wall_off + front_off) / 2, top + 1.2), (0.04, 2.1, wall_off - front_off), yaw)
    furn.box(M["dark"], put(0, front_off - 0.12, top + 2.55), (2.6, 0.26, 0.05), yaw)          # Band mit dem Namen des Halts
    board(info, "shelter", mx + dy * (front_off - 0.12), my - dx * (front_off - 0.12), top + 2.55, dx, dy, 0.027)
    info["boards"][-1].append(stop["name"])
    info["boards"][-2].append(stop["name"])
    furn.box(M["ad"], put(2.5, wall_off + 0.05, top + 1.25), (1.05, 1.7, 0.1), yaw)           # Werbetafel (leuchtet)
    board(info, "ad", mx + dx * 2.5 + dy * (wall_off + 0.05), my + dy * 2.5 - dx * (wall_off + 0.05), top + 1.25, dx, dy, 0.056)
    cx = mx + dy * centre_off
    cy = my - dx * centre_off
    info["taken"].append((round(cx, 2), round(-0 + cy, 2), 3.0))

    def rect(x, y, ddx, ddy, along, across):
        """Rechteck um (x, y), `along` längs (ddx, ddy), `across` quer, als flache Liste in Daten-Koordinaten."""
        pts = []
        for a_, c_ in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            pts += [round(x + ddx * a_ * along / 2 + ddy * c_ * across / 2, 3),
                    round(y + ddy * a_ * along / 2 - ddx * c_ * across / 2, 3)]
        return pts
    info["solids"].append(rect(cx, cy, dx, dy, 4.2, 1.9))      # Dach des Wartehäuschens (Glasrückwand und Pfosten darunter)

    # --- Haltestellenschild am Ende (gelbe Scheibe mit grünem H)
    sx, sy, sdx, sdy = at(line, min(line.length, to - 1.5))
    px, py = sx + sdy * (PLATFORM_TO - 0.4), sy - sdx * (PLATFORM_TO - 0.4)
    furn.tube(M["steel"], g(px, py, top), g(px, py, top + 3.1), 0.04, 6)
    syaw = math.atan2(sdy, sdx)
    furn.box(M["yellow"], g(px, py, top + 2.85), (0.03, 0.56, 0.56), syaw)
    furn.box(M["green"], g(px, py, top + 2.85), (0.035, 0.3, 0.07), syaw)
    furn.box(M["green"], g(px, py, top + 2.85), (0.035, 0.07, 0.16), syaw)
    board(info, "stopname", px, py, top + 2.64, -sdy, sdx, 0.02)        # Schild zeigt längs zum Gleis: Normale (−dy, dx)
    info["boards"][-1].append(stop["name"])
    info["boards"][-2].append(stop["name"])
    info["taken"].append((round(px, 2), round(py, 2), 0.5))

    # --- Platz für die Abfahrtstafel: Der Mast steht hinten, das Gehäuse hängt quer über dem Bahnsteig (baut tram_boards.gd)
    qs = mid_s + DISPLAY_AT
    while abs((qs - 12.0 + MAST_STEP / 2) % MAST_STEP - MAST_STEP / 2) < 1.6:      # nicht neben einem Fahrdrahtmast
        qs += 0.4
    bx, by, bdx, bdy = at(line, qs)
    qx, qy = bx + bdy * DISPLAY_OFF, by - bdx * DISPLAY_OFF
    info["displays"].append([round(v, 3) for v in (qx, -qy, bdx, -bdy, PLATFORM_TOP)])
    info["solids"].append(rect(qx, qy, bdx, bdy, 0.16, 0.16))
    info["taken"].append((round(qx, 2), round(qy, 2), 0.5))

    # --- Kelchlaternen: runder Mast hinten auf dem Bahnsteig, oben ein sechseckiger Trichter aus Milchglas mit flachem Deckel
    def in_opening(s):
        return stop["rail"] and any(st and ss[i] - 0.3 < s < ss[j] + 0.3 for st, i, j in runs)
    keep_off = [(mid_s + DISPLAY_AT, 1.1), (mid_s + DISPLAY_AT - SIGN_BACK, 1.5), (to - 1.5, 1.2), (qs, 1.1), (qs - SIGN_BACK, 1.5)]
    keep_off += [(12.0 + MAST_STEP * k, 1.2) for k in range(int(line.length / MAST_STEP) + 1)]
    for n_l, want_s in enumerate(LAMPS):
        for d in sorted(np.arange(-3.0, 3.01, 0.25), key=abs):
            s = mid_s + want_s + float(d)
            if frm + 0.8 < s < to - 0.8 and not in_opening(s) and all(abs(s - a) > r for a, r in keep_off):
                break
        else:
            continue
        x, y, ldx, ldy = at(line, s)
        lx, ly = x + ldy * LAMP_OFF, y - ldx * LAMP_OFF
        double = n_l == len(LAMPS) - 1
        lamp_yaw = math.atan2(ldy, ldx)
        furn.tube(M["post"], g(lx, ly, top), g(lx, ly, top + LAMP_POLE), 0.05, 8)
        furn.tube(M["post"], g(lx, ly, top), g(lx, ly, top + 0.7), 0.075, 8)
        furn.box(M["bin"], g(lx - ldy * 0.1, ly + ldx * 0.1, top + 1.5), (0.17, 0.3, 0.1), lamp_yaw)      # kleiner Schaltkasten
        arms = (-0.42, 0.42) if double else (0.0,)
        for a in arms:
            cx_, cy_ = lx + ldx * a, ly + ldy * a
            if double:
                furn.tube(M["post"], g(lx, ly, top + LAMP_POLE - 0.12), g(cx_, cy_, top + LAMP_POLE), 0.03, 6)
            cup(furn, (cx_, cy_), top + LAMP_POLE, lamp_yaw)
        info["lamps"].append([round(lx, 2), round(ly, 2), round(top + LAMP_POLE + LAMP_CUP * 0.6, 2), round(ldx, 3), round(ldy, 3), len(arms)])
        info["taken"].append((round(lx, 2), round(ly, 2), 0.4))
        if n_l in BINS:
            for d in (0.55, -0.55):
                if not in_opening(s + d) and all(abs(s + d - a) > r * 0.8 for a, r in keep_off):
                    bx_, by_ = lx + ldx * d, ly + ldy * d
                    furn.box(M["bin"], g(bx_, by_, top + 0.45), (0.3, 0.8, 0.26), lamp_yaw)
                    furn.box(M["post"], g(bx_, by_, top + 0.87), (0.34, 0.04, 0.3), lamp_yaw)
                    furn.box(M["dark"], g(bx_ - ldy * 0.132, by_ + ldx * 0.132, top + 0.72), (0.2, 0.1, 0.01), lamp_yaw)
                    info["solids"].append(rect(bx_, by_, ldx, ldy, 0.32, 0.28))
                    info["taken"].append((round(bx_, 2), round(by_, 2), 0.5))
                    break

    # --- zwei rote Automaten (Fahrkarten, daneben Snacks) mit dunkler Front zum Gleis
    for along, w, h_, d_ in ((-3.6, 0.62, 1.75, 0.42), (-4.6, 0.86, 1.9, 0.6)):
        tx_, ty_, tdx, tdy = at(line, mid_s + along)
        off = PLATFORM_TO - 0.32 - d_ / 2
        ux, uy = tx_ + tdy * off, ty_ - tdx * off
        tyaw = math.atan2(tdy, tdx)
        furn.box(M["ticket"], g(ux, uy, top + h_ / 2), (w, h_, d_), tyaw)
        fx, fy = ux - tdy * (d_ / 2 + 0.008), uy + tdx * (d_ / 2 + 0.008)
        furn.box(M["dark"], g(fx, fy, top + h_ * 0.64), (w - 0.14, h_ * 0.42, 0.03), tyaw)
        furn.box(M["dark"], g(fx, fy, top + h_ * 0.2), (w - 0.24, 0.16, 0.03), tyaw)
        info["solids"].append(rect(ux, uy, tdx, tdy, w, d_))
        info["taken"].append((round(ux, 2), round(uy, 2), 0.6))


def cup(furn, c, h, yaw):
    """Leuchtender Trichter: unten schmal, oben breit, sechs Flächen, flacher Deckel."""
    def ring(r, y):
        return [(c[0] + r * math.cos(yaw + math.pi / 3 * k), y, -(c[1] + r * math.sin(yaw + math.pi / 3 * k))) for k in range(6)]
    low, high = ring(0.075, h), ring(0.235, h + LAMP_CUP)
    for k in range(6):
        a, b = k, (k + 1) % 6
        mid = ((low[a][0] + low[b][0]) / 2 - c[0], -0.15, (low[a][2] + low[b][2]) / 2 + c[1])
        quad_facing(furn, M["cup"], low[a], low[b], high[b], high[a], mid)
    for r, y, up in ((0.265, h + LAMP_CUP + 0.035, 1), (0.265, h + LAMP_CUP, -1)):
        rim = ring(r, y)
        tris = [[(c[0], y, -c[1]), rim[k], rim[(k + 1) % 6]] if up > 0 else [(c[0], y, -c[1]), rim[(k + 1) % 6], rim[k]] for k in range(6)]
        furn.tri_list(M["post"], tris)
    lo, hi = ring(0.265, h + LAMP_CUP), ring(0.265, h + LAMP_CUP + 0.035)
    for k in range(6):
        a, b = k, (k + 1) % 6
        quad_facing(furn, M["post"], lo[a], lo[b], hi[b], hi[a], (lo[a][0] + lo[b][0] - 2 * c[0], 0, lo[a][2] + lo[b][2] + 2 * c[1]))


def build_stops(roads, walk, bounds):
    """Gibt (Knoten, Info) zurück. Info: Bahnsteig-Flächen, belegte Punkte, Fahrdraht, Masten (alles Daten-Koordinaten)."""
    plat = Soup()
    furn = Soup()
    glass = Soup()
    info = {"platforms": [], "taken": [], "wires": [], "masts": [], "solids": [], "boards": [], "names": [],
            "aprons": [], "stairs": [], "displays": [], "lamps": []}
    lines = long_rails(roads)
    for stop in STOPS:
        for line in lines:
            build_platform(line, stop, walk, plat, furn, glass, info)
    for line in lines:
        # --- Fahrdraht und Masten
        wire = []
        for x, y in line.coords:                 # genau die Stützpunkte des Gleises (prepare_rails: höchstens 6 m auseinander)
            wire += [round(x, 3), WIRE_H, round(-y, 3)]
        info["wires"].append(wire)
        s = 12.0
        while s < line.length - 6:
            x, y, ddx, ddy = at(line, s)
            mx2, my2 = x + ddy * 2.2, y - ddx * 2.2
            on_platform = any(Polygon(list(zip(p[0::2], p[1::2]))).contains(Point(mx2, my2)) for p in info["platforms"])
            on_ramp = any(Polygon(list(zip(p[0::2], p[1::2]))).contains(Point(mx2, my2)) for p in info["aprons"])
            if (walk.contains(Point(mx2, my2)) or on_platform or on_ramp) and bounds.contains(Point(mx2, my2)):
                base = PLATFORM_TOP if on_platform else CURB            # auf einer Rampe steckt der Fuß im Beton
                furn.tube(M["steel"], g(mx2, my2, base), g(mx2, my2, base + 6.3), 0.09, 8)
                arm_y = WIRE_H + 0.2
                furn.tube(M["steel"], g(mx2, my2, arm_y), g(x - ddy * 0.3, y + ddx * 0.3, arm_y), 0.035, 5)
                info["masts"].append((round(mx2, 2), round(my2, 2)))
                info["taken"].append((round(mx2, 2), round(my2, 2), 0.3))
            s += MAST_STEP
    nodes = [Node("Platform", plat.primitives()), Node("StopFurniture", furn.primitives()),
             Node("StopGlass", glass.primitives())]
    return nodes, info
