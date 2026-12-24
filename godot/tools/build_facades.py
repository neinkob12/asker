#!/usr/bin/env python3
"""Neue Hausfassaden (Auftrag 61, docs/haeuser.md): Häuser mit eigenen Höhen, Fensterformen, Rahmungen, Erkern, Balkonen und Dachaufbauten.

    python3 godot/tools/build_facades.py [--alles]       # nach build_world.py; braucht placement.json, facade_instances.bin

Ohne `--alles` nur die Probe (PROBE: Severinstraße ab der Torburg, Elsaßstraße). Ausgabe:
  assets/world/houses_neu.glb     Kacheln b_i_j wie in buildings.glb; ersetzt im Spiel die gleichnamigen
  assets/world/fassade_kit.glb    Bauteile (facade_kit.py)
  data/fassaden.bin               Wandtafel (32 float32 je Wand, siehe `row`) und Bauteile (11 float32 je Teil)
  data/fassaden.json              Namen der Teile, Zahlen, dazu die Nummern der alten Teile, die an den neuen Häusern wegfallen
  data/occluders_neu.bin          Verdeckungskörper für die neuen Höhen
Die Wände bleiben glatte Flächen: Laibung, Rahmen, Scheibe und Zimmer rechnet shaders/fassade.gdshader aus der Wandtafel. Was vorsteht, ist
echte Form. Fensterraster in Tafel und Teilen kommen aus derselben Funktion (`grids`).
"""
from __future__ import annotations

import json
import math
import random
import struct
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import build_occluders  # noqa: E402
import build_world as bw  # noqa: E402
import facade_geo as fg  # noqa: E402
import facade_kit as kit  # noqa: E402
import home_yard
import house_known  # noqa: E402
import shop_walls  # noqa: E402
from facade_plan import AB, BS, GZ, NK, NS, _hex, design, srgb  # noqa: E402
from glb import Material, Node, Writer  # noqa: E402
from houses import CHURCH, wall_seed  # noqa: E402
from meshkit import Soup, quad_facing  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
WORLD, DATA = ROOT / "assets/world", ROOT / "data"
FASSADE = Material("fassade", (1, 1, 1, 1), roughness=0.9)
ZIER = Material("zier", (1, 1, 1, 1), roughness=0.85)
ROW = 32                 # float32 je Wand
STREET, YARD, PARTY = 0, 1, 2
# Straßenstücke der Probe: Name -> Kasten (x von, y von, x bis, y bis) in Daten-Koordinaten; es zählt die Mitte des Hauses.
PROBE = {"Severinstraße": (-70.0, 18.0, 0.0, 142.0), "Elsaßstraße": (-206.0, -205.0, -62.0, -85.0)}
OUT_MAX = 1.25           # so weit ragen Erker und Balkone höchstens vor
FASCIA = 3.72            # Oberkante der Ladenfronten
OBSTACLES = {"lantern": 1.5, "mast": 1.5, "signal": 1.2}


def pack(c) -> float:
    """Farbe (linear) als sRGB-Bytes in einer Zahl unter 2^24 (float32 hält das genau)."""
    c = np.clip(np.asarray(c, np.float64), 0, 1)
    s = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
    r, g, b = (int(round(v * 255)) for v in s)
    return float(r * 65536 + g * 256 + b)


class Out:
    """Sammelt Wandtafel, Teile und Geometrie."""

    def __init__(self):
        self.rows, self.parts, self.tiles = [], [], {}
        self.names: list[str] = []
        self.count: dict[str, int] = {}

    def row(self, **v) -> int:
        """Eine Zeile der Wandtafel. Feldnamen und Lage müssen zu `lies_tafel` im Shader passen."""
        r = [v["seed"], v["eave"], v["gh"], v["fh"],
             v["bay"], v["nb"], v["off"], v.get("rows", 0),
             v["hw"], v["y0"], v["y1"], v["tief"],
             v["teilung"], v["sturz"], v.get("paar", 0.0), v["typ"],
             v.get("flags", 0), v["kind"], v.get("mat", 0), v.get("rollladen", 0.0),
             v.get("g_bay", 1.0), v.get("g_nb", 0), v.get("g_off", 0.0), v.get("g_tuer", -1),
             v.get("g_hw", 0.5), v.get("g_y0", 1.1), v.get("g_y1", 2.5), v.get("g_sturz", 0) + 4 * int(round(v.get("tuer_h", 2.7) * 100)),
             pack(v["schmuck"]), pack(v["rahmen"]), pack(v["tuer_rgb"]), v.get("masken", 0) + 0.0]
        self.rows.append(r)
        return len(self.rows) - 1

    def part(self, name, x, y, z, yaw, sx=1.0, sy=1.0, rgb=(1, 1, 1), rnd=0.5):
        if name not in self.names:
            self.names.append(name)
        self.count[name] = self.count.get(name, 0) + 1
        self.parts.append([name, x, y, z, yaw, sx, sy, *map(float, rgb), rnd])

    def tile(self, i, j):
        return self.tiles.setdefault((i, j), {"wand": bw.Bucket(FASSADE), "zier": Soup(), "dach": bw.Bucket(Material("roof", (1, 1, 1, 1), roughness=0.85))})


def col(rgb, f=1.0):
    return np.array([*np.clip(np.asarray(rgb) * f, 0, 1), 0.0], np.float32)


# --- Linien an der Hausfront --------------------------------------------------------------------------------------

def miter(pts, nrms):
    """Richtungen nach außen je Punkt einer Kette (Gehrung an Ecken)."""
    out = [np.array(nrms[0])]
    for a, b in zip(nrms, nrms[1:]):
        a, b = np.array(a), np.array(b)
        out.append((a + b) / max(1.0 + float(a @ b), 0.35))
    out.append(np.array(nrms[-1]))
    return out


def sweep(soup, chain, profile, color, caps=True, y_of=None):
    """Profil [(Abstand von der Wand, Höhe)] von unten außen herum nach oben entlang der Kette ((Punkte), (Normalen))."""
    pts, nrms = chain
    m = miter(pts, nrms)
    g = lambda i, o, y: (pts[i][0] + m[i][0] * o, y, -(pts[i][1] + m[i][1] * o))  # noqa: E731
    for i, n in enumerate(nrms):
        for (o0, y0), (o1, y1) in zip(profile, profile[1:]):
            want = (n[0] * (y1 - y0), -(o1 - o0), -n[1] * (y1 - y0))
            quad_facing(soup, ZIER, g(i, o0, y0), g(i + 1, o0, y0), g(i + 1, o1, y1), g(i, o1, y1), want, color)
    if caps:
        for i, j in ((0, 1), (len(pts) - 1, len(pts) - 2)):
            d = (pts[i][0] - pts[j][0], 0.0, -(pts[i][1] - pts[j][1]))
            base = min(o for o, _ in profile)
            for (o0, y0), (o1, y1) in zip(profile, profile[1:]):
                if abs(y1 - y0) > 1e-4:
                    quad_facing(soup, ZIER, g(i, base, y0), g(i, o0, y0), g(i, o1, y1), g(i, base, y1), d, color)


def obox(soup, p, u, n, t, o, y, size, color, skip_back=True):
    """Quader an einer Wand: Mitte bei `t` entlang, `o` von der Wand, Höhe `y`; size = (entlang, hoch, tief)."""
    c = (p[0] + u[0] * t + n[0] * o, y, -(p[1] + u[1] * t + n[1] * o))
    yaw = math.atan2(n[0], -n[1])
    soup.box(ZIER, c, size, yaw=yaw, color=color, skip=("-z",) if skip_back else ())


def wall(b, p, q, n, sign, ys, us, row, rgb, top=None):
    """Senkrechtes Wandstück von p nach q zwischen ys[0] und ys[1] (oder schräger Oberkante `top`); us = Meter entlang der Wand."""
    y0, y1 = ys
    tp, tq = top if top is not None else (y1, y1)
    v = [bw.world(*p, y0), bw.world(*q, y0), bw.world(*q, tq), bw.world(*p, tp)]
    n3 = (n[0], 0.0, -n[1])
    tri = [0, 1, 2, 0, 2, 3]
    a, e, c = (np.array(k) for k in v[:3])
    if np.dot(np.cross(e - a, c - a), n3) < 0:
        tri = [0, 2, 1, 0, 3, 2]
    b.add(v, tri, n3, col=np.array([*np.clip(rgb, 0, 1), 1.0], np.float32), uv=[(us[0], y0), (us[1], y0), (us[1], tq), (us[0], tp)],
          uv2=[(row % 128, sign * (1 + row // 128))] * 4)      # zwei kleine Zahlen: Godot speichert UV2 gerundet (15 Bit je Fläche)


HOLES = []                # Löcher in den Wänden: {"von": [x, y], "bis": [x, y], "y0": m, "y1": m} (Ost, Nord), aus data/fassaden_loecher.json


def load_holes(path) -> None:
    HOLES[:] = json.loads(path.read_text(encoding="utf-8")) if path.exists() else []


def holes_of(p, u, n, ln, y_max):
    """Löcher, deren beide Enden höchstens 40 cm vor oder hinter dieser Wand liegen: [(von, bis, unten, oben)] in Metern entlang der Wand.
    Ein Loch darf über das Ende hinausgehen: Unter dem First ist die Giebelwand geteilt, die andere Hälfte lässt dann ihren Teil aus."""
    out = []
    for h in HOLES:
        rel = [((k[0] - p[0]) * u[0] + (k[1] - p[1]) * u[1], abs((k[0] - p[0]) * n[0] + (k[1] - p[1]) * n[1])) for k in (h["von"], h["bis"])]
        a, b = sorted(r[0] for r in rel)
        flach = b - a > 0.9 * math.dist(h["von"], h["bis"])                      # läuft wie die Wand, nicht um die Ecke
        if max(r[1] for r in rel) < 0.4 and flach and min(b, ln) - max(a, 0.0) > 0.005 and h["y0"] < h["y1"] <= y_max:
            out.append((max(a, 0.0), min(b, ln), h["y0"], h["y1"]))
    return sorted(out)


def wall_open(b, p, q, n, sign, ys, ln, row, rgb, top=None):
    """Wie `wall` über die ganze Länge, lässt aber die Löcher aus. Die Meter entlang der Wand bleiben, das Muster läuft also durch."""
    u = ((q[0] - p[0]) / ln, (q[1] - p[1]) / ln)
    tp, tq = top if top is not None else (ys[1], ys[1])
    at = lambda t: (p[0] + u[0] * t, p[1] + u[1] * t)  # noqa: E731
    holes = holes_of(p, u, n, ln, min(tp, tq))
    if not holes:
        wall(b, p, q, n, sign, ys, (0, ln), row, rgb, top)
        return
    cuts = sorted({0.0, ln, *(k for h in holes for k in h[:2])})
    for t0, t1 in zip(cuts, cuts[1:]):
        if t1 - t0 < 0.005:
            continue
        y = ys[0]
        for _, _, y0, y1 in sorted((h for h in holes if h[0] < (t0 + t1) / 2 < h[1]), key=lambda h: h[2]):
            if y0 > y + 0.005:
                wall(b, at(t0), at(t1), n, sign, (y, y0), (t0, t1), row, rgb)
            y = max(y, y1)
        ends = tuple(tp + (tq - tp) * t / ln for t in (t0, t1))
        if min(ends) > y + 0.005:
            wall(b, at(t0), at(t1), n, sign, (y, 0), (t0, t1), row, rgb, ends)


# --- Raster --------------------------------------------------------------------------------------------------------

def grids(f, seed_old, ln, eave_old, covered, has_door, typ):
    """Fensterachsen einer Wand: Erdgeschoss wie bisher (Klingel, Hausnummer und Kellerfenster sitzen danach), darüber gleich oder dichter,
    wenn unten ein Laden steht. Rückgabe: ((Achse, Zahl, Rand) oben, (Achse, Zahl, Rand) unten, Paar-Abstand)."""
    g_bay, g_nb, g_off, _, _ = fg.layout(seed_old, ln, eave_old)
    want = {GZ: 1.85, NS: 2.0, BS: 1.95, AB: 1.95, NK: 2.45}[f.kind]
    edge = 0.45
    nb = max(1, int(round((ln - 2 * edge) / want))) if ln > 1.9 else 0
    bay = (ln - 2 * edge) / max(nb, 1)
    off = edge
    if f.kind == NK and nb >= 1 and bay - 2 * f.hw > 1.35 and not f.bands:
        pass
    axes = f.achsen if typ == STREET and ln > 0.7 * f.front_ln else None
    if axes:                                                        # gezählt auf einem Foto
        return ((ln - 2 * edge) / axes, axes, edge), (g_bay, g_nb, g_off), 0.0
    free = covered > 0.55 or typ != STREET or g_nb == 0
    paar = 0.0
    if not free:
        if nb % g_nb == 0 or (g_nb % 2 == 1 and nb % 2 == 1):
            pass                                                    # dichter, aber mit einer Achse genau über der Tür
        else:
            bay, nb, off = g_bay, g_nb, g_off
            if bay > 2.3 and f.kind in (GZ, BS, AB) and not f.bands:
                paar = 0.3                                          # gekuppelte Fenster: zwei schmale je Achse
    return (bay, nb, off), (g_bay, g_nb, g_off), paar


# --- Haus ----------------------------------------------------------------------------------------------------------

class Builder:
    def __init__(self, houses, plans, cover, exposed, placement, out):
        self.houses, self.plans, self.cover, self.exposed, self.out = houses, plans, cover, exposed, out
        self.slots = placement["shop_slots"]
        spots = [(Point(e["x"], e["y"]), OBSTACLES[e["model"]]) for e in placement["props"] if e["model"] in OBSTACLES]
        spots += [(Point(e["x"], e["y"]), 0.3 * float(e.get("height", 8.0)) * 0.8) for e in placement["trees"]]
        spots += [(Point(e[0][0], e[0][1]), 0.6) for e in placement["solids"] if len(e[0]) == 8 and e[2] > 2.5]
        self.spots = spots
        self.spot_tree = STRtree([s for s, _ in spots])
        self.designs = {}
        self.stats = {}

    def clear_ahead(self, part, p, u, n, t0, t1, reach):
        """Ist vor der Wand zwischen t0 und t1 Platz für einen Vorsprung (keine Laterne, kein Baum, kein anderes Haus)?"""
        zone = Polygon([(p[0] + u[0] * t + n[0] * o, p[1] + u[1] * t + n[1] * o) for t, o in ((t0, 0.15), (t1, 0.15), (t1, reach), (t0, reach))])
        for k in self.spot_tree.query(zone.buffer(4.0)):
            s, r = self.spots[k]
            if zone.distance(s) < r:
                return False
        ahead = zone.union(Polygon([(p[0] + u[0] * t + n[0] * o, p[1] + u[1] * t + n[1] * o) for t, o in ((t0, 0.3), (t1, 0.3), (t1, reach + 2.5), (t0, reach + 2.5))]))
        return not any(self.houses.parts[k] is not part and self.houses.parts[k].intersection(ahead).area > 0.02 for k in self.houses.tree.query(ahead))

    def buried(self, part, e, t):
        """Steckt ein Rohr an dieser Stelle in einem anderen Haus?"""
        spot = Point(e.p[0] + e.u[0] * t + e.n[0] * 0.12, e.p[1] + e.u[1] * t + e.n[1] * 0.12)
        ahead = LineString([(spot.x, spot.y), (spot.x + e.n[0] * 0.9, spot.y + e.n[1] * 0.9)])         # einspringende Ecke des eigenen Hauses
        return part.intersects(ahead) or any(self.houses.parts[k] is not part and self.houses.parts[k].distance(spot) < 0.08 for k in self.houses.tree.query(spot.buffer(0.1)))

    def design_all(self, numbers):
        """Entwürfe der Reihe nach: Nachbarn sehen einander."""
        for k in numbers:
            h = self.plans[k]
            near = [self.designs[o] for o in map(int, self.houses.tree.query(h.part.buffer(1.0))) if o in self.designs and o != k]
            own = self.houses.special.get(k, {}).get("rgb") and h.wall_rgb
            if hasattr(h, "known"):                                 # Steckbrief: nur Farben, die jemand gesehen hat
                own = srgb(_hex(h.known["farbe"])) if "farbe" in h.known else None
            f = self.designs[k] = design(h, own, near)
            f.front_ln = float(np.linalg.norm(h.long_e)) if hasattr(h, "folds") and h.use_gable else 0.0

    # ..................................................................................................................
    def build(self, number):
        h, f = self.plans[number], self.designs[number]
        part, rng = h.part, f.rng
        i, j = bw.tile_of(h.cx, h.cy)
        tile = self.out.tile(i, j)
        wand, zier, dach = tile["wand"], tile["zier"], tile["dach"]
        f.top = f.eave + (0.0 if h.use_gable or h.mansard is not None else 0.32)          # Flachdach: Attika
        top_of = (lambda p: f.eave + h.roof_h(p)) if h.use_gable else (lambda p: f.top)
        rings = [list(part.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in part.interiors]
        edges = []
        for ri, pts in enumerate(rings):
            pts = house_known.ring_with(pts, h)
            ccw = part.exterior.is_ccw if ri == 0 else part.interiors[ri - 1].is_ccw
            for k in range(len(pts)):
                p, q = pts[k], pts[(k + 1) % len(pts)]
                ln = math.dist(p, q)
                if ln < 0.05:
                    continue
                n = bw.wall_normal(part, p, q, ln)
                mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                street = h.fronts.get(k) if ri == 0 else None
                typ = STREET if street is not None else (YARD if ln < 1.8 or self.exposed(part, *mid, *n) else PARTY)
                u = ((q[0] - p[0]) / ln, (q[1] - p[1]) / ln)
                sign = 1.0 if (u[0] * -n[1] + u[1] * n[0]) > 0 else -1.0
                par = not h.use_gable or abs(u[0] * h.d[0] + u[1] * h.d[1]) > 0.9
                edges.append(SimpleNamespace(ri=ri, k=k, p=p, q=q, ln=ln, n=n, u=u, sign=sign, typ=typ, par=par, ccw=ccw,
                                             cover=self.cover.get((number, k), []) if ri == 0 else []))
        vor = f.vor if all(e.par for e in edges if e.typ == STREET) else 0.0
        f.vor = vor
        self.chains(edges, vor)
        base = dict(seed=f.seed, eave=f.top, gh=f.gh, fh=f.fh, rows=f.floors - 1, hw=f.hw, y0=f.y0, y1=f.y1, tief=f.tief, teilung=f.teilung,
                    sturz=f.sturz, kind=f.kind, mat=f.mat, schmuck=f.schmuck, rahmen=f.rahmen, tuer_rgb=f.tuer_rgb,
                    flags=(1 if f.bossen else 0) + (2 if f.bands else 0) + (4 if f.ecke else 0) + (8 if f.ziegel else 0), rollladen=f.laden if f.rollladen else 0.0)
        self.zwerch_done = False
        self.pipe_done = False
        for e in edges:
            self.one_wall(h, f, e, base, top_of, wand, zier)
        for ch in self.chain_list:
            self.trims(h, f, ch, zier)
        self.on_top, self.zwerch = [], []
        self.roof(h, f, edges, dach, zier)
        for piece, y in self.on_top:                    # erst jetzt stehen die Zwerchhäuser fest
            self.roof_things(h, f, piece, y)
        if h.use_gable:
            self.skylights(h, f)

    def chains(self, edges, vor):
        """Aufeinanderfolgende Straßenwände zu Ketten; jede Wand kennt ihre Verlängerung an den Ecken (Gehrung des Vorsprungs)."""
        self.chain_list = []
        for ri in {e.ri for e in edges}:
            ring = [e for e in edges if e.ri == ri]
            flags = [e.typ == STREET for e in ring]
            m = len(ring)
            if all(flags):
                groups = [ring]
            else:
                start = flags.index(False)
                groups, now = [], []
                for s in range(1, m + 1):
                    e = ring[(start + s) % m]
                    if e.typ == STREET:
                        now.append(e)
                    elif now:
                        groups.append(now)
                        now = []
                if now:
                    groups.append(now)
            for g in groups:
                pts = [e.p for e in g] + [g[-1].q]
                nr = [e.n for e in g]
                self.chain_list.append(SimpleNamespace(edges=g, pts=pts, nrms=nr))
                m_ = miter(pts, nr)
                for i, e in enumerate(g):
                    e.m0, e.m1 = m_[i], m_[i + 1]
                    e.first, e.last = i == 0, i == len(g) - 1
                    e.ext0 = -float(np.dot(m_[i], e.u)) * vor
                    e.ext1 = float(np.dot(m_[i + 1], e.u)) * vor

    # ..................................................................................................................
    def one_wall(self, h, f, e, base, top_of, wand, zier):
        p, q, n, u, ln = e.p, e.q, e.n, e.u, e.ln
        rgb = f.wall
        tp, tq = top_of(p), top_of(q)
        seed_old = wall_seed(h.seed, False)
        covered = min(1.0, sum(b - a for a, b in e.cover) / ln)
        if h.kiosk or f.floors == 1 or ln < 1.8:
            nb_ok = f.floors == 1 and ln >= 2.4 and not h.kiosk and e.typ != PARTY
            r = self.out.row(**{**base, "typ": e.typ, "bay": 2.4, "nb": 0, "off": 0.4, "rows": 0, "g_bay": 2.4, "g_nb": int((ln - 0.8) // 2.4) if nb_ok else 0,
                                "g_off": (ln - int((ln - 0.8) // 2.4) * 2.4) / 2, "g_hw": 0.45, "g_y0": 1.2, "g_y1": 2.2})
            wall_open(wand, p, q, n, e.sign, (0, 0), ln, r, rgb, (tp, tq))
            return
        (bay, nb, off), (g_bay, g_nb, g_off), paar = grids(f, seed_old, ln, h.eave, covered, True, e.typ)
        hw = f.hw
        if paar:
            hw = min(f.hw, 0.44)
            paar = hw + 0.17
        elif bay < 2 * hw + 0.5:
            hw = max((bay - 0.5) / 2, 0.3)
        e.bay, e.nb, e.off, e.hw, e.paar = bay, nb, off, hw, paar
        rows = f.floors - 1
        # Haustür: nur, wo sie bisher stand (die Mitte), und nicht unter einem Laden
        door = g_nb // 2 if g_nb >= 1 and ln >= 4.0 and e.typ == STREET else -1
        blocked = lambda t, pad=0.75: any(a - pad < t < b + pad for a, b in e.cover)  # noqa: E731
        if door >= 0 and blocked(g_off + (door + 0.5) * g_bay):
            door = -1
        if door >= 0:                                   # eine Front kann über die Ecke auf die nächste, fast gerade Wand reichen
            t = g_off + (door + 0.5) * g_bay
            x, y = p[0] + e.u[0] * t, p[1] + e.u[1] * t
            for c in self.slots:
                dx, dy = x - c["c"][0], y - c["c"][1]
                if abs(dx) < 8 and abs(dy) < 8 and abs(dx * c["n"][0] + dy * c["n"][1]) < 0.6 and abs(dy * c["n"][0] - dx * c["n"][1]) < c["w"] / 2 + 1.0:
                    door = -1
                    break
        e.door_t = g_off + (door + 0.5) * g_bay if door >= 0 else None
        erker_cols, loggia, balk = set(), 0, 0
        if e.typ == STREET:
            erker_cols, loggia, balk = self.features(h, f, e, wand, zier, base, rows)
        vor = f.vor if e.typ == STREET else 0.0
        g_hw = min(f.g_hw, g_bay / 2 - 0.35)
        table = dict(**{**base, "typ": e.typ, "bay": bay, "nb": nb, "off": off, "hw": hw, "paar": paar, "g_bay": g_bay,
                            "g_nb": 0 if covered > 0.97 or e.typ == PARTY else g_nb, "g_off": g_off, "g_tuer": door, "g_hw": g_hw, "g_y0": f.g_y0, "g_y1": f.g_y1,
                            "g_sturz": f.g_sturz, "tuer_h": f.tuer_h,
                            "masken": loggia + balk * 256 + ((1 << getattr(f, "balk_rows", 0)) - 1) * 65536 * (balk > 0)})
        r = self.out.row(**table)
        low = f.unten if f.unten is not None and e.typ == STREET else None      # Erdgeschoss (und erstes Obergeschoss) verputzt, in eigener Farbe
        r_low = self.out.row(**{**table, "kind": AB if f.kind == BS else f.kind, "flags": table["flags"] % 8}) if low is not None and (f.kind == BS or f.ziegel) else r
        if vor > 0:
            wall_open(wand, p, q, n, e.sign, (0, f.gh), ln, r_low, rgb if low is None else low[0])
            p2 = (p[0] + e.m0[0] * vor, p[1] + e.m0[1] * vor)
            q2 = (q[0] + e.m1[0] * vor, q[1] + e.m1[1] * vor)
            start = f.gh
            if low is not None and low[1] > 1 and min(tp, tq) > f.gh + f.fh + 1.0:
                start = f.gh + (low[1] - 1) * f.fh
                wall(wand, p2, q2, n, e.sign, (f.gh, start), (-e.ext0, ln + e.ext1), r_low, low[2])
            wall(wand, p2, q2, n, e.sign, (start, 0), (-e.ext0, ln + e.ext1), r, rgb, (tp, tq))
            blank = None
            for end, a, b, nn in ((e.first, p, p2, (-u[0], -u[1])), (e.last, q2, q, u)):       # schmale Seiten des Vorsprungs
                if end:
                    blank = blank if blank is not None else self.out.row(**{**base, "typ": YARD, "bay": 2.0, "nb": 0, "off": 0.0, "rows": 0})
                    wall(wand, a, b, nn, 1.0, (f.gh, f.top), (0, vor), blank, rgb)
        else:
            wall_open(wand, p, q, n, e.sign, (0, 0), ln, r, rgb, (tp, tq))
        if e.typ == STREET:
            self.windows(h, f, e, erker_cols, loggia, balk, blocked, door, g_bay, g_nb, g_off, g_hw)
        elif e.typ == YARD:
            self.yard(h, f, e)
        else:
            self.party(h, f, e)

    def at(self, e, t, o=0.0):
        return e.p[0] + e.u[0] * t + e.n[0] * o, -(e.p[1] + e.u[1] * t + e.n[1] * o)

    def yaw(self, e):
        return math.atan2(e.n[0], -e.n[1])

    def put(self, name, e, t, y, o=0.0, sx=1.0, sy=1.0, rgb=(1, 1, 1), rnd=None, turn=0.0):
        x, z = self.at(e, t, o)
        self.out.part(name, x, y, z, self.yaw(e) + turn, sx, sy, rgb, rnd if rnd is not None else (x * 7.13 + y * 3.7 + z * 5.31) % 1.0)

    # Erker, Balkone, Loggien ...........................................................................................
    def features(self, h, f, e, wand, zier, base, rows):
        nb, bay, off = e.nb, e.bay, e.off
        erker, loggia, balk = set(), 0, 0
        e.balcony = []
        if nb < 1 or rows < 2 or e.ln < 4.2 or not e.par and h.use_gable and e.ln < 6:
            return erker, loggia, balk
        rng = f.rng
        c = nb // 2
        axis = lambda k: off + (k + 0.5) * bay  # noqa: E731
        e.zwerch_at = None
        if f.erker and not getattr(f, "erker_done", False):
            if nb % 2 == 0 and 2 * bay < 4.3 and nb >= 4:
                t, w, cols = off + nb / 2 * bay, 2 * bay * 0.92, {nb // 2 - 1, nb // 2}
            else:
                k = c if nb % 2 else rng.choice([0, nb - 1]) if nb > 2 else rng.choice([0, 1])
                t, w, cols = axis(k), min(bay * 0.96, 2.5), {k}
            depth = rng.uniform(0.75, 1.0)
            if t - w / 2 > 0.4 and t + w / 2 < e.ln - 0.4 and self.clear_ahead(h.part, e.p, e.u, e.n, t - w / 2, t + w / 2, depth + 0.35):
                f.erker_done = True
                r1 = rows - 1 if rng.random() < 0.45 or rows < 3 else rows - 2
                self.bay_window(h, f, e, wand, zier, base, t, w, depth, r1, len(cols))
                for r in range(r1 + 1):
                    erker |= {(k, r) for k in cols}
                e.zwerch_at = (t, w)
        if f.loggia and nb >= 2 and not erker:
            cols = {c} if nb < 4 else {1, nb - 2}
            for k in cols:
                loggia |= 1 << k
                for r in range(rows):
                    self.put("loggia", e, axis(k), f.gh + r * f.fh, f.vor, sx=(bay - 0.3) / 1.9, rgb=f.schmuck)
        elif f.balkon:
            w = min(2.4, bay * 0.98) if f.kind != NK else min(3.0, max(1.9, bay))
            if erker:
                cols = []
            elif f.kind == NK:
                cols = [c] if nb < 4 else [0, nb - 1]
            else:
                cols = [c] if nb % 2 else [rng.randrange(nb)]
            for k in cols:
                if k > 7:
                    continue
                t = axis(k)
                w_ = min(w, 2 * (t - 0.3), 2 * (e.ln - 0.3 - t))
                if w_ < 1.5 or not self.clear_ahead(h.part, e.p, e.u, e.n, t - w_ / 2, t + w_ / 2, OUT_MAX + 0.3):
                    continue
                balk |= 1 << k
                levels = range(rows) if f.kind == NK else (range(min(2, rows)) if rng.random() < 0.6 else range(rows - 1))
                for r in levels:
                    e.balcony.append((k, r))
                    y = f.gh + r * f.fh + 0.02
                    self.put(f.balkon_art, e, t, y, f.vor, sx=w_ / 1.9, rgb=f.schmuck)
                    room = (y - 0.19 - FASCIA) / 0.62              # Platz über dem Ladenschild, sonst keine Konsolen
                    if f.balkon_art != "b_beton" and room > 0.2:
                        for sx in (-1, 1):
                            self.put("b_konsole", e, t + sx * (w_ / 2 - 0.28), y - 0.17, f.vor, sy=min(1.0, room), rgb=f.schmuck)
                    if rng.random() < 0.35:
                        self.put("blumen_balkon", e, t, y, f.vor, sx=w_ / 1.9 * 0.95)
                    if f.kind == NK and rng.random() < 0.3:
                        self.put("sat", e, t + w_ / 2 - 0.1, y + 0.9, f.vor + 0.8)
                f.balk_rows = len(list(levels))
        return erker, loggia, balk

    def bay_window(self, h, f, e, wand, zier, base, t, w, depth, r1, wide):
        """Erker: drei Wände mit Fenstern, unten Platte auf Konsolen oder Trichter, oben Blechdach oder Balkon mit Brüstung."""
        rng, vor = f.rng, f.vor
        cut = rng.choice([0.0, 0.0, 0.5]) if w > 2.0 else 0.0
        y0, y1 = f.gh + 0.02, f.gh + (r1 + 1) * f.fh - 0.02
        loc = [(t - w / 2, vor), (t - w / 2 + cut, vor + depth), (t + w / 2 - cut, vor + depth), (t + w / 2, vor)]
        pts = [(e.p[0] + e.u[0] * a + e.n[0] * o, e.p[1] + e.u[1] * a + e.n[1] * o) for a, o in loc]
        if e.sign < 0:
            pts = pts[::-1]
        nrms = []
        for a, b in zip(pts, pts[1:]):
            ln = math.dist(a, b)
            nn = ((b[1] - a[1]) / ln, -(b[0] - a[0]) / ln)
            nrms.append(nn)
        chain = (pts, nrms)
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            ln = math.dist(a, b)
            front = k == 1
            hw = min(ln / 2 - 0.24, 1.35) if front else min(ln / 2 - 0.2, 0.34)
            teil = 6 if front and hw > 0.75 else (f.teilung if front else 3)
            double = front and wide == 2
            r = self.out.row(**{**base, "typ": STREET, "bay": ln / (2 if double else 1), "nb": 2 if double else 1, "off": 0.0,
                                "hw": min(ln / 4 - 0.2, 0.75) if double else hw, "teilung": 0 if double else teil, "sturz": 0, "tief": 0.12, "flags": 0})
            wall(wand, a, b, nrms[k], 1.0, (y0, y1), (0, ln), r, f.wall)
        light = col(f.schmuck)
        # Bänder: unten, an jeder Decke, oben
        sweep(zier, chain, [(0.0, y0 - 0.12), (0.07, y0 - 0.1), (0.09, y0 + 0.06), (0.0, y0 + 0.12)], light)
        for r in range(1, r1 + 1):
            y = f.gh + r * f.fh
            sweep(zier, chain, [(0.0, y - 0.06), (0.05, y - 0.04), (0.05, y + 0.08), (0.0, y + 0.12)], light)
        sweep(zier, chain, [(0.0, y1 - 0.2), (0.06, y1 - 0.14), (0.16, y1 - 0.02), (0.16, y1 + 0.06), (0.0, y1 + 0.08)], light)
        g3 = lambda p_, y: (p_[0], y, -p_[1])  # noqa: E731
        # Unterseite
        inner = [pts[0], pts[3]]
        if cut > 0 or rng.random() < 0.3:
            foot = [((pts[0][0] * (1 - s) + pts[3][0] * s), (pts[0][1] * (1 - s) + pts[3][1] * s)) for s in (0.3, 0.7)]
            ring_low = [foot[0], foot[0], foot[1], foot[1]]
            drop = min(0.75, y0 - FASCIA - 0.16)
            for k in range(3):
                nn = nrms[k]
                quad_facing(zier, ZIER, g3(pts[k], y0 - 0.1), g3(pts[k + 1], y0 - 0.1), g3(ring_low[k + 1], y0 - drop), g3(ring_low[k], y0 - drop),
                            (nn[0], -1.0, -nn[1]), col(f.wall, 0.95))
        else:
            quad_facing(zier, ZIER, *[g3(p_, y0 - 0.12) for p_ in pts], (0, -1, 0), col(f.schmuck, 0.75))
            for s in (0.16, 0.84):
                self.put("erkerkonsole", e, t - w / 2 + w * s, y0 - 0.12, vor, sy=min(1.0, (y0 - FASCIA - 0.16) / 0.6), sx=0.9, rgb=f.schmuck)
        # Oberseite
        if r1 < f.floors - 2 and rng.random() < 0.6:
            quad_facing(zier, ZIER, *[g3(p_, y1 + 0.07) for p_ in pts], (0, 1, 0), col(f.schmuck, 0.6))
            shrink = (depth - 0.02) / 1.05
            x, z = self.at(e, t, vor)
            self.out.part("franz", x + e.n[0] * (depth - 0.18), y1 + 0.06, z - e.n[1] * (depth - 0.18), self.yaw(e), (w - 2 * cut - 0.1) / 1.36, 1.0, f.schmuck, shrink % 1.0)
            for k in (0, 2):                       # Seiten: Gitter als Rahmen
                a, b = pts[k], pts[k + 1]
                ln = math.dist(a, b)
                uu = ((b[0] - a[0]) / ln, (b[1] - a[1]) / ln)
                for s in range(int(ln / 0.14) + 1):
                    obox(zier, a, uu, nrms[k], s * 0.14 + 0.03, -0.05, y1 + 0.52, (0.018, 0.92, 0.018), kit.EISEN, False)
                obox(zier, a, uu, nrms[k], ln / 2, -0.05, y1 + 1.0, (ln, 0.05, 0.04), kit.EISEN, False)
            f.erker_top = r1
        else:
            peak = y1 + 0.62
            back = [pts[0], pts[3]]
            mid = [((back[0][0] * (1 - s) + back[1][0] * s), (back[0][1] * (1 - s) + back[1][1] * s)) for s in (0.28, 0.72)]
            m_ = miter(pts, nrms)
            eav = [(p_[0] + a[0] * 0.18, p_[1] + a[1] * 0.18) for p_, a in zip(pts, m_)]
            tops = [mid[0], mid[0], mid[1], mid[1]]
            for k in range(3):
                nn = nrms[k]
                quad_facing(zier, ZIER, g3(eav[k], y1 + 0.07), g3(eav[k + 1], y1 + 0.07), g3(tops[k + 1], peak), g3(tops[k], peak), (nn[0], 1.0, -nn[1]), col(f.metall, 0.8))
        self.count("Erker")
        return inner

    def count(self, k, n=1):
        self.stats[k] = self.stats.get(k, 0) + n

    # Fenster und Türen der Straßenseite ................................................................................
    def windows(self, h, f, e, erker, loggia, balk, blocked, door, g_bay, g_nb, g_off, g_hw):
        rng = f.rng
        rows = f.floors - 1
        height = f.y1 - f.y0
        balcony = set(getattr(e, "balcony", []))
        for k in range(e.nb):
            t = e.off + (k + 0.5) * e.bay
            for r in range(rows):
                if (k, r) in erker or loggia >> k & 1:
                    continue
                y = f.gh + r * f.fh
                if (k, r) in balcony:
                    continue
                name = f.teil if r < max(1, (rows + 1) // 2) else f.teil_oben
                if f.bands:
                    if k == 0:           # eine Bank über alle Achsen
                        self.put("f_bank", e, e.off + e.nb * e.bay / 2, y + f.y0, f.vor, sx=e.nb * e.bay / 1.2, rgb=f.schmuck)
                    continue
                for dx in ((-e.paar, e.paar) if e.paar else (0.0,)):
                    self.put(name, e, t + dx, y + f.y0, f.vor, sx=e.hw / kit.HW, sy=height / kit.WH, rgb=f.schmuck)
                if rng.random() < 0.05:
                    self.put("blumen", e, t, y + f.y0 + 0.01, f.vor, sx=e.hw * 1.8)
        for k in range(g_nb):
            t = g_off + (k + 0.5) * g_bay
            if blocked(t):
                continue
            if k == door:
                self.put(f.tuer, e, t, 0.0, 0.0, rgb=f.schmuck)
                if f.floors >= 3 and 1.6 < t < e.ln - 1.6 and f.kind in (GZ, AB) and rng.random() < 0.5:
                    self.put("wandlampe", e, t + 0.98, 2.35, 0.0)
                for sx in (-1.0, 1.0):
                    x = t + sx * 1.24
                    if g_bay > 2.38 and 0.5 < x < e.ln - 0.5 and not blocked(x, 0.45) and g_bay - g_hw - 0.2 > 1.46:
                        self.put("briefkasten", e, x, 1.0, 0.0)
                        break
                self.count("Haustür")
                continue
            name = {"f_gz_gerade": "f_gz_rahmen", "f_gz_dreieck": "f_gz_rahmen", "f_gz_bogen": "f_gz_rahmen"}.get(f.teil, f.teil)
            if f.g_sturz == 1 and f.kind == GZ:
                name = "f_bogen"
            if f.g_sturz == 2:
                name = ""
            if name:
                self.put(name, e, t, f.g_y0, 0.0, sx=g_hw / kit.HW, sy=(f.g_y1 - f.g_y0) / kit.WH, rgb=f.schmuck)
            if f.kind in (AB, BS, GZ) and rng.random() < 0.18:
                self.put("gitter", e, t, f.g_y0, 0.02, sx=g_hw / kit.HW, sy=(f.g_y1 - f.g_y0) / kit.WH)

    # Hof- und Brandwände ................................................................................................
    def yard(self, h, f, e):
        rng = f.rng
        if e.ln < 3.0:
            return
        t = 0.3 if rng.random() < 0.5 else e.ln - 0.3
        if e.par:
            if not self.buried(h.part, e, t):
                self.pipe(f, e, t, 0.0, f.eave - 0.05, 0.0)
        if rng.random() < 0.3:
            self.put("klima", e, min(e.ln - 0.6, 0.9 + rng.random() * (e.ln - 1.8)), f.gh + rng.randrange(max(f.floors - 1, 1)) * f.fh + 0.02, 0.0)
        if rng.random() < 0.35:
            self.put("sat", e, rng.uniform(0.5, e.ln - 0.5), f.eave - rng.uniform(0.6, 1.6), 0.0)
        if rng.random() < 0.16 and e.ln > 4:
            s = rng.uniform(0.9, 1.5)
            self.put("efeu", e, rng.uniform(1.4, e.ln - 1.4), 0.1, 0.0, sx=s, sy=rng.uniform(1.2, 2.6))

    def party(self, h, f, e):
        """Brandwand: nur wo sie über den Nachbarn ragt, gibt es Kleinteile."""
        rng = f.rng
        mid = (e.p[0] + e.u[0] * e.ln / 2 + e.n[0] * 1.6, e.p[1] + e.u[1] * e.ln / 2 + e.n[1] * 1.6)
        k = next((int(o) for o in self.houses.tree.query(Point(mid)) if self.houses.parts[o].contains(Point(mid))), None)
        if k is None or e.ln < 3.0:
            return
        low = self.designs[k].eave if k in self.designs else self.plans[k].eave
        if f.eave - low > 2.4:
            self.count("sichtbare Brandwand")
            if rng.random() < 0.5:
                self.put("luefter", e, rng.uniform(0.6, e.ln - 0.6), f.eave - 1.0, 0.0)

    def pipe(self, f, e, t, y0, y1, o, foot=True):
        """Fallrohr mit Kopf an der Rinne, Schellen und Standrohr."""
        rgb = f.metall
        self.put("rohr_kopf", e, t, y1 - 0.62, o, rgb=rgb)
        a = y0 + (1.1 if foot else 0.0)
        self.put("rohr", e, t, a, o, sy=y1 - 0.62 - a, rgb=rgb)
        if foot:
            self.put("rohr_fuss", e, t, y0 + 0.1, o)
        y = a + 0.7
        while y < y1 - 0.8:
            self.put("schelle", e, t, y, o)
            y += 2.4
        self.count("Fallrohr")

    # Leisten der Straßenseite ...........................................................................................
    def trims(self, h, f, ch, zier):
        rng, vor = f.rng, f.vor
        if h.kiosk or f.floors == 1:
            return
        light, wallc = col(f.schmuck), col(f.wall)
        chain = (ch.pts, ch.nrms)
        par = [e for e in ch.edges if e.par]
        # Sockel, ausgespart an Türen und Läden
        for e in ch.edges:
            holes = [(a, b) for a, b in e.cover]
            if getattr(e, "door_t", None) is not None:
                holes.append((e.door_t - 0.62, e.door_t + 0.62))
            for t0, t1 in self.gaps(holes, e.ln):
                p = (e.p[0] + e.u[0] * t0, e.p[1] + e.u[1] * t0)
                q = (e.p[0] + e.u[0] * t1, e.p[1] + e.u[1] * t1)
                sweep(zier, ([p, q], [e.n]), [(0.06, 0.0), (0.06, 0.66), (0.0, 0.72)], col(f.sockel))
        # Gurtgesims über dem Erdgeschoss, trägt den Vorsprung
        gh = f.gh
        if f.kind in (GZ, NS):
            sweep(zier, chain, [(0.0, gh - 0.3), (0.05, gh - 0.27), (0.06, gh - 0.12), (0.17, gh - 0.05), (0.17, gh + 0.03), (vor, gh + 0.08)], light)
        elif f.kind in (BS, AB):
            sweep(zier, chain, [(0.0, gh - 0.1), (0.09, gh - 0.06), (0.09, gh + 0.06), (vor, gh + 0.1)], light)
        elif vor > 0:
            sweep(zier, chain, [(0.0, gh), (vor, gh)], col(f.wall, 0.8), caps=False)
        for r in range(1, f.floors - 1):
            if f.gurt == 2 or (f.gurt == 1 and r == 1):
                y = gh + r * f.fh
                if f.kind == BS:
                    sweep(zier, chain, [(vor, y - 0.1), (vor + 0.05, y - 0.1), (vor + 0.05, y + 0.1), (vor, y + 0.1)], light)
                else:
                    sweep(zier, chain, [(vor, y - 0.12), (vor + 0.05, y - 0.08), (vor + 0.1, y), (vor + 0.1, y + 0.05), (vor, y + 0.09)], light)
        # Traufe
        if len(par) == len(ch.edges):
            o = self.cornice(h, f, chain, zier, light, wallc)
            if f.kind in (GZ, NS) and f.drempel > 0.3:
                for e in ch.edges:
                    m = max(1, int(round(e.ln / 1.5)))
                    for k in range(m):
                        self.put("fries", e, (k + 0.5) * e.ln / m, f.top - 0.24, vor, sx=e.ln / m / 1.5, rgb=f.schmuck)
            e = ch.edges[0] if rng.random() < 0.5 else ch.edges[-1]
            first = e is ch.edges[0] and (len(ch.edges) == 1 and rng.random() < 0.5 or len(ch.edges) > 1)
            t = 0.24 if first else e.ln - 0.24
            frei = lambda k: abs(k - (getattr(e, "door_t", None) or 99.0)) > 0.95 and not self.buried(h.part, e, k)  # noqa: E731
            if not frei(t):
                t = e.ln - t
            under = any(a - 0.2 < t < b + 0.2 for a, b in e.cover)
            if frei(t) and (h.use_gable or h.mansard is not None) and e.ln > 2.5:
                self.pipe(f, e, t, FASCIA + 0.05 if under else 0.0, f.top - o[1], vor, foot=not under)
        else:
            for e in ch.edges:
                self.verge(h, f, e, zier)
        # Hauskanten
        ends = [(ch.edges[0], True), (ch.edges[-1], False)]
        low, high = gh + 0.09, f.top - (0.5 if f.kind in (GZ, NS) else 0.25)
        for e, first in ends:
            if e.ln < 3.4:
                continue
            if f.ecke == "lisene":
                obox(zier, e.p, e.u, e.n, 0.17 if first else e.ln - 0.17, vor + 0.025, (low + high) / 2, (0.34, high - low, 0.05), light if f.kind == GZ else col(f.wall, 1.08))
            elif f.ecke == "quader":
                m = max(1, int(round((high - low) / 3.0)))
                sy = (high - low) / m / 3.0
                for k in range(m):
                    self.put("quader_l" if first == (e.sign > 0) else "quader", e, 0.0 if first else e.ln, low + k * sy * 3.0, vor, sy=sy, rgb=f.schmuck)

    @staticmethod
    def gaps(holes, ln):
        out, at = [], 0.0
        for a, b in sorted(holes):
            if a - at > 0.12:
                out.append((at, a))
            at = max(at, b)
        if ln - at > 0.12:
            out.append((at, ln))
        return out

    def cornice(self, h, f, chain, zier, light, wallc):
        """Traufgesims je Haustyp, dazu Rinne oder Attikablech. Gibt (Ausladung, Abstand der Rinne von der Oberkante) zurück."""
        v, y = f.vor, f.top
        flat = not h.use_gable and h.mansard is None
        if f.kind in (GZ, NS):
            o = v + 0.5
            sweep(zier, chain, [(v, y - 0.3), (v + 0.06, y - 0.26), (v + 0.08, y - 0.2), (v + 0.42, y - 0.18), (v + 0.44, y - 0.08), (o, y), (o, y + 0.05), (v - 0.1, y + 0.12)], light)
        elif f.kind == BS:
            o = v + 0.26
            sweep(zier, chain, [(v, y - 0.46), (v + 0.07, y - 0.46), (v + 0.07, y - 0.3), (v + 0.15, y - 0.3), (v + 0.15, y - 0.14), (o, y - 0.12), (o, y + 0.03), (v - 0.1, y + 0.08)], wallc)
        elif f.kind == AB:
            o = v + 0.32
            sweep(zier, chain, [(v, y - 0.26), (v + 0.05, y - 0.22), (v + 0.22, y - 0.12), (o, y - 0.08), (o, y + 0.03), (v - 0.1, y + 0.08)], light)
        elif flat:
            o = v + 0.06
            sweep(zier, chain, [(v, y - 0.22), (o, y - 0.22), (o, y + 0.06), (v - 0.3, y + 0.07)], col(f.metall))
        else:
            o = v + 0.42
            sweep(zier, chain, [(v, y - 0.2), (o, y - 0.16), (o, y + 0.02), (v - 0.1, y + 0.08)], col(kit.WEISS[:3], 0.9))
        if not flat:
            sweep(zier, chain, [(o + 0.005, y - 0.07), (o + 0.07, y - 0.1), (o + 0.13, y - 0.05), (o + 0.14, y + 0.04), (o + 0.11, y + 0.04), (o + 0.005, y - 0.02)], col(f.metall))
        return o, 0.02

    def verge(self, h, f, e, zier):
        """Giebel zur Straße: Ortgang als Brett an beiden Schrägen."""
        ys = [f.eave + h.roof_h(e.p), f.eave + h.roof_h(e.q)]
        a = np.array([*self.at(e, 0.0, 0.0), 0.0])[[0, 2, 1]]
        b = np.array([*self.at(e, e.ln, 0.0), 0.0])[[0, 2, 1]]
        a[1], b[1] = ys
        n = np.array([e.n[0], 0.0, -e.n[1]])
        up = np.array([0, 1.0, 0])
        for lo, hi, o0, o1 in ((-0.28, 0.1, 0.02, 0.26),):
            p = [a + up * lo + n * o1, b + up * lo + n * o1, b + up * hi + n * o1, a + up * hi + n * o1]
            r = [a + up * lo + n * o0, b + up * lo + n * o0, b + up * hi + n * o0, a + up * hi + n * o0]
            quad_facing(zier, ZIER, *p, n, col(kit.WEISS[:3], 0.9))
            quad_facing(zier, ZIER, p[0], p[1], r[1], r[0], (0, -1, 0), col(kit.WEISS[:3], 0.8))
            quad_facing(zier, ZIER, p[3], p[2], r[2] - n * 0.3, r[3] - n * 0.3, (0, 1, 0), col(h.roof_rgb))

    # Dach ...............................................................................................................
    def flat_roof(self, dach, piece, y, rgb):
        verts, idx = bw.triangulate(piece)
        pos = np.array([bw.world(a, b, y) for a, b in verts], np.float32)
        tri = idx.reshape(-1, 3)
        flip = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])[:, 1] < 0
        tri[flip] = tri[flip][:, [0, 2, 1]]
        dach.add(pos, tri, (0, 1, 0), col=np.array([*rgb, 0.0], np.float32), uv=[(a, b) for a, b in verts])

    def roof_things(self, h, f, piece, y):
        """Aufbauten auf dem Flachdach: Lichtkuppeln, Ausstieg, Lüfter, Solarmodule. Zahl nach der Fläche, Lage gewürfelt (eigener Strom)."""
        inner = piece.buffer(-1.3)
        if inner.is_empty or inner.area < 6 or h.style == CHURCH:
            return
        rng = random.Random(f"dach{h.cx:.1f},{h.cy:.1f},{piece.area:.0f}")
        x0, y0, x1, y1 = inner.bounds
        yaw = self.along(h)
        spots = []
        solar = inner.area > 40 and rng.random() < 0.05            # aus der Luft nicht sicher zu erkennen, deshalb nur eine Regel
        for name, share, most, room in (("solar", 0.03 if solar else 0.0, 16, 1.4), ("lichtkuppel", 1 / 55, 7, 2.2), ("dachluke", 1 / 170, 2, 2.4), ("dachrohr", 1 / 60, 6, 1.4)):
            want = min(most, int(inner.area * share + rng.random()))
            for _ in range(want * 5):
                if want <= 0:
                    break
                x, z = rng.uniform(x0, x1), rng.uniform(y0, y1)
                if not inner.contains(Point(x, z)) or self.shared(piece, x, z) or any(math.hypot(x - a, z - b) < room + r for a, b, r in spots):
                    continue
                spots.append((x, z, room * 0.5))
                self.out.part(name, x, y, -z, yaw, 1.0, 1.0, (1, 1, 1), rng.random())
                self.count("Dachaufbau")
                want -= 1

    def shared(self, piece, x, y):
        """Überlappt hier ein zweites Haus oder ein Zwerchhaus? (Sein Dach läge über unserem.)"""
        p = Point(x, y)
        if any(z.contains(p) for z in self.zwerch):
            return True
        return sum(self.houses.parts[k].distance(p) < 0.6 and self.houses.parts[k].intersection(piece).area > 0.5 for k in self.houses.tree.query(p.buffer(0.6))) > 1

    @staticmethod
    def along(h):
        """Drehung parallel zur längsten Wand."""
        pts = list(h.part.exterior.coords)
        a, b = max(zip(pts, pts[1:]), key=lambda s: math.dist(*s))
        return math.atan2(b[1] - a[1], b[0] - a[0])

    def skylights(self, h, f):
        """Dachfenster auf beiden Schrägen (auf der Straßenseite nur ohne Gauben); wenige Dächer tragen Solarmodule."""
        slope = math.degrees(math.atan2(h.rise, h.half_w))
        if h.rise < 1.6 or h.style == CHURCH or not 18 < slope < 60 or h.part.area < 45:
            return
        rng = random.Random(f"fenster{h.cx:.1f},{h.cy:.1f}")
        step = min((25, 35, 45, 55), key=lambda s: abs(s - slope))
        front = [e for e in self.chain_edges if e.par and e.typ == STREET]
        inner = h.part.buffer(-0.9)
        ts = [float(np.dot(np.array(p) - h.centre, h.d)) for p in h.part.exterior.coords]
        solar = rng.random() < 0.06
        for sgn in (1, -1):
            n = h.nrm * sgn
            if any(e.n[0] * n[0] + e.n[1] * n[1] > 0.8 for e in front) and (f.gauben_da is not False):
                continue
            yaw = math.atan2(n[0], -n[1])
            at = (0.32, 0.66) if h.half_w > 4.5 else (0.5,)
            for row, q in enumerate(at):
                t = min(ts) + 1.2 + rng.random() * 1.2
                while t < max(ts) - 1.0:
                    x, y = h.centre + h.d * t + n * h.half_w * q
                    panel = solar and row == 0 and sgn * -n[1] > -0.3
                    if inner.contains(Point(x, y)) and not self.shared(h.part, x, y) and rng.random() < (0.95 if panel else 0.62 if row else 0.3):
                        self.out.part(f"{'solar' if panel else 'dachfenster'}{step}", x, f.eave + h.roof_h((x, y)) + 0.03, -y, yaw, 1.0, 1.0, (1, 1, 1), rng.random())
                        self.count("Solarmodul" if panel else "Dachfenster")
                    t += 1.12 if panel else rng.uniform(1.7, 3.4)

    def roof(self, h, f, edges, dach, zier):
        part, rng = h.part, f.rng
        flat_rgb = getattr(h, "roof_flat", h.roof_rgb * 0.8)
        self.chain_edges = edges
        streets = sorted((e for e in edges if e.typ == STREET and e.ln > 3.4), key=lambda e: -e.ln)
        if h.use_gable:
            far = h.half_w if hasattr(h, "folds") else 400.0      # Steckbrief: Hinter der Dachfläche liegt ein flacher Anbau
            for sgn in (1, -1):
                big, along = 400.0, np.array(h.d)
                quad = [h.centre + along * big, h.centre - along * big, h.centre - along * big + h.nrm * sgn * far, h.centre + along * big + h.nrm * sgn * far]
                for piece in bw.polygons(part.intersection(Polygon([tuple(q) for q in quad]))):
                    verts, idx = bw.triangulate(piece)
                    pos = np.array([bw.world(x, y, f.eave + h.roof_h((x, y)) + 0.02) for x, y in verts], np.float32)
                    tri = idx.reshape(-1, 3)
                    nn = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
                    flip = nn[:, 1] < 0
                    tri[flip] = tri[flip][:, [0, 2, 1]]
                    cos_s = h.half_w / math.hypot(h.half_w, h.rise)
                    sn = np.array([h.nrm[0] * sgn * h.rise, h.half_w, -h.nrm[1] * sgn * h.rise], np.float32)
                    uvs = [((x - h.centre[0]) * h.d[0] + (y - h.centre[1]) * h.d[1], abs(h.tval((x, y))) / cos_s) for x, y in verts]
                    dach.add(pos, tri, sn / np.linalg.norm(sn), col=np.array([*h.roof_rgb, 1.0], np.float32), uv=uvs)
                if hasattr(h, "folds"):
                    a = h.centre + h.nrm * sgn * far
                    rest = part.intersection(Polygon([tuple(q) for q in (a + along * big, a - along * big, a - along * big + h.nrm * sgn * big, a + along * big + h.nrm * sgn * big)]))
                    for piece in bw.polygons(rest):
                        if piece.area > 0.05:
                            self.flat_roof(dach, piece, f.eave + 0.02, flat_rgb)
                            self.on_top.append((piece, f.eave + 0.02))
        else:
            top, piece_of = f.top - 0.02, part
            if h.mansard is not None:
                h2 = SimpleNamespace(**{**h.__dict__, "eave": f.eave, "fronts": {}})
                top, piece_of = bw.add_mansard(dach, h2, []), h.mansard
            for piece in bw.polygons(piece_of):
                self.flat_roof(dach, piece, top - (0.25 if h.mansard is None else 0.0), flat_rgb)
                self.on_top.append((piece, top - (0.25 if h.mansard is None else 0.0)))
        if f.floors < 3 or h.kiosk:
            return
        roofed = h.use_gable or h.mansard is not None
        # Zwerchhaus auf der breitesten Straßenwand, Gauben daneben
        for n_e, e in enumerate(streets):
            if not e.par or not roofed or not getattr(e, "nb", 0):
                continue
            taken = []
            deep = h.half_w * 1.15 if h.use_gable else 3.4
            if f.zwerch and n_e == 0 and deep > 2.4:
                at = getattr(e, "zwerch_at", None)
                t, w = at if at else (e.off + (e.nb // 2 + 0.5) * e.bay if e.nb % 2 else e.off + e.nb / 2 * e.bay, 0.0)
                w = min(max(w + 0.3, 2.6), e.ln - 1.0, 4.4)
                # schräg stehende Häuser: Reicht die Wand dort schon über die Traufe, säße der Giebel dahinter
                steigt = max(h.roof_h((e.p[0] + e.u[0] * k, e.p[1] + e.u[1] * k)) for k in (t - w / 2, t + w / 2)) if h.use_gable else 0.0
                if w >= 2.2 and t - w / 2 > 0.45 and t + w / 2 < e.ln - 0.45 and steigt < 0.3:
                    self.gable_front(h, f, e, t, w, deep, zier)
                    taken.append((t - w / 2 - 0.9, t + w / 2 + 0.9))
            step = 1 if e.bay > 2.1 else 2
            slope_ok = h.mansard is not None or h.half_w >= 3.4
            if not slope_ok or (rng.random() < 0.18 if f.gauben_da is None else not f.gauben_da):
                continue
            start = (e.nb - 1) % step // 2 if step == 2 else 0
            wide = 1.25 if f.gaube == "g_schlepp" else 0.95
            tint = f.schmuck if f.gaube_rgb is None else f.gaube_rgb
            for k in range(start, e.nb, step):
                t = e.off + (k + 0.5) * e.bay
                if t < wide + 0.2 or t > e.ln - wide - 0.2 or any(a < t < b for a, b in taken):
                    continue
                if f.gaube == "g_schlepp" and any(abs(t - s) < 2.5 for s in getattr(e, "gauben", [])):
                    continue
                e.gauben = [*getattr(e, "gauben", []), t]
                if h.mansard is not None:
                    self.put(f.gaube, e, t, f.eave + 0.75, -0.3, rgb=tint)
                else:
                    back = 0.85
                    self.put(f.gaube, e, t, f.eave + h.rise * back / h.half_w + 0.02, -back, rgb=tint)
                self.count("Gaube")
        # Schornsteine an den Brandwänden, Antennen
        inner = part.buffer(-1.0)
        if inner.is_empty:
            return
        sides = [e for e in edges if e.typ == PARTY and e.ln > 4.0] or [e for e in edges if e.typ != STREET and e.ln > 4.0]
        for e in sides[:2]:
            if rng.random() < 0.25:
                continue
            t = e.ln * rng.uniform(0.35, 0.65)
            x, y = e.p[0] + e.u[0] * t - e.n[0] * 0.45, e.p[1] + e.u[1] * t - e.n[1] * 0.45
            if not part.contains(Point(x, y)):
                continue
            z = f.eave + h.roof_h((x, y)) if h.use_gable else f.top
            if h.mansard is not None:
                z = f.eave + getattr(h, "mansard_rise", bw.MANSARD_RISE) * 0.7
            self.out.part(rng.choice(["kamin_a", "kamin_b"]), x, z + 0.1, -y, self.yaw(e), 1.0, 1.0 + (0.6 if h.use_gable else 0.2) * rng.random(), (1, 1, 1), rng.random())
            self.count("Schornstein")
        if rng.random() < 0.3:
            c = part.representative_point()
            z = f.eave + h.roof_h((c.x, c.y)) if h.use_gable else (f.top if h.mansard is None else f.eave + getattr(h, "mansard_rise", bw.MANSARD_RISE))
            self.out.part("antenne", c.x, z, -c.y, rng.random() * 3.0, 1.0, 1.0, (1, 1, 1), rng.random())

    def gable_front(self, h, f, e, t, w, deep, zier):
        """Zwerchhaus: Giebelwand bündig mit der Front, eigenes Satteldach quer in das Hauptdach."""
        wand = self.out.tile(*bw.tile_of(h.cx, h.cy))["wand"]
        rng = f.rng
        y0, hz = f.top + 0.05, rng.uniform(2.2, 2.6)
        y1, peak = y0 + hz, y0 + hz + w * rng.uniform(0.36, 0.5)
        o = f.vor - 0.02
        P = lambda a, d: (e.p[0] + e.u[0] * a + e.n[0] * d, e.p[1] + e.u[1] * a + e.n[1] * d)  # noqa: E731
        a, m, b = t - w / 2, t, t + w / 2
        self.zwerch.append(Polygon([P(a - 0.9, o), P(b + 0.9, o), P(b + 0.9, -deep - 0.9), P(a - 0.9, -deep - 0.9)]))
        n_w = 2 if w > 3.4 else 1
        hw = min(f.hw, w / n_w / 2 - 0.35)
        r = self.out.row(seed=f.seed, eave=peak + 1.0, gh=y0, fh=hz, bay=w / n_w, nb=n_w, off=0.0, rows=1, hw=hw, y0=0.55, y1=min(2.15, hz - 0.2), tief=0.18,
                         teilung=f.teilung if f.teilung != 5 else 1, sturz=f.sturz, typ=STREET, kind=f.kind, mat=f.mat, flags=8 if f.ziegel else 0, schmuck=f.schmuck, rahmen=f.rahmen, tuer_rgb=f.tuer_rgb)
        wall(wand, P(a, o), P(m, o), e.n, e.sign, (y0, 0), (0, w / 2), r, f.wall, (y1, peak))
        wall(wand, P(m, o), P(b, o), e.n, e.sign, (y0, 0), (w / 2, w), r, f.wall, (peak, y1))
        for k in range(n_w):
            self.put(f.teil_oben, e, a + (k + 0.5) * w / n_w, y0 + 0.55, o, sx=hw / kit.HW, sy=(min(2.15, hz - 0.2) - 0.55) / kit.WH, rgb=f.schmuck)
        blank = self.out.row(seed=f.seed, eave=peak + 1.0, gh=y0, fh=hz, bay=2.0, nb=0, off=0.0, hw=hw, y0=0.5, y1=2.0, tief=0.1, teilung=0, sturz=0, typ=YARD, kind=f.kind,
                             mat=f.mat, flags=8 if f.ziegel else 0, schmuck=f.schmuck, rahmen=f.rahmen, tuer_rgb=f.tuer_rgb)
        g3 = lambda p_, y: (p_[0], y, -p_[1])  # noqa: E731
        for s, side in ((a, -1), (b, 1)):
            nn = (e.u[0] * side, e.u[1] * side)
            wall(wand, P(s, o), P(s, -deep), nn, 1.0, (y0 - 0.1, y1), (0, deep), blank, f.wall)
            ov, fr = 0.22, o + 0.2
            up = (e.u[0] * side * (peak - y1), w / 2, -e.u[1] * side * (peak - y1))
            drop = ov * (peak - y1) / (w / 2)
            es = s + side * ov
            quad_facing(zier, ZIER, g3(P(es, fr), y1 - drop + 0.06), g3(P(m, fr), peak + 0.06), g3(P(m, -deep), peak + 0.06), g3(P(es, -deep), y1 - drop + 0.06), up, col(h.roof_rgb))
            front = (e.n[0], 0, -e.n[1])
            quad_facing(zier, ZIER, g3(P(es, fr), y1 - drop + 0.06), g3(P(m, fr), peak + 0.06), g3(P(m, fr), peak - 0.16), g3(P(es, fr), y1 - drop - 0.14), front, col(f.schmuck))
            quad_facing(zier, ZIER, g3(P(es, fr), y1 - drop - 0.14), g3(P(m, fr), peak - 0.16), g3(P(m, o - 0.05), peak - 0.16), g3(P(es, o - 0.05), y1 - drop - 0.14),
                        (-up[0], -up[1], -up[2]), col(f.schmuck, 0.8))
            quad_facing(zier, ZIER, g3(P(es, fr), y1 - drop + 0.06), g3(P(es, fr), y1 - drop - 0.14), g3(P(es, -deep), y1 - drop - 0.14), g3(P(es, -deep), y1 - drop + 0.06),
                        (nn[0], 0, -nn[1]), col(f.metall))
        back = (-e.n[0], 0, e.n[1])
        zier.tri_list(ZIER, [[g3(P(a, -deep), y1), g3(P(m, -deep), peak), g3(P(b, -deep), y1)]], col(f.wall))
        quad_facing(zier, ZIER, g3(P(a, -deep), y0 - 0.1), g3(P(b, -deep), y0 - 0.1), g3(P(b, -deep), y1), g3(P(a, -deep), y1), back, col(f.wall))
        self.count("Zwerchhaus")


# --- Ablauf --------------------------------------------------------------------------------------------------------

def chosen(houses, plans, everything: bool) -> list[int]:
    out = []
    for k, h in enumerate(plans):
        if home_yard.is_removed(h.part) or h.style == CHURCH:
            continue
        if everything:
            out.append(k)
            continue
        for street, (x0, y0, x1, y1) in PROBE.items():
            if x0 < h.cx < x1 and y0 < h.cy < y1 and street in h.fronts.values():
                out.append(k)
                break
    return out


def old_parts(houses, numbers, placement) -> dict:
    """Nummern der alten Teile (facade_instances.bin, placement["facade"]), die an den neuen Häusern sitzen."""
    new = set(numbers)
    kit_old, extra = [], []

    def owner(x, y):
        k = houses.part_at((x, y), 0.6)
        return k in new
    a = np.fromfile(DATA / "facade_instances.bin", np.float32).reshape(-1, 6)
    for i, (_, x, _, z, yaw, _) in enumerate(a):
        if owner(x - math.sin(yaw) * 0.35, -z + math.cos(yaw) * 0.35):
            kit_old.append(i)
    for i, it in enumerate(placement["facade"]):
        inward = 0.0 if it[0].startswith("chimney") else 0.35
        if owner(it[1] - it[6] * inward, -it[3] + it[7] * inward):
            extra.append(i)
    return {"alt_kit": kit_old, "alt_teile": extra}


def main():
    everything = "--alles" in sys.argv
    data = bw.load_kiez()
    data["buildings"] = [b for b in data["buildings"] if not bw.to_poly(b).contains(Point(-4.5, -62.5))]
    load_holes(DATA / "fassaden_loecher.json")
    skip = {"Severinstorburg"}
    bw.build_buildings(data, skip, plan_only=True)
    houses, plans, cover, exposed = bw.BUILD_EXTRAS["houses"]
    numbers = chosen(houses, plans, everything)
    print(f"{len(numbers)} Häuser bekommen neue Fassaden")
    placement = json.loads((DATA / "placement.json").read_text(encoding="utf-8"))
    out = Out()
    known = house_known.apply(houses, plans, cover, numbers)
    print(f"  {len(known)} davon nach Steckbrief (Fotos und amtliche Maße)")
    b = Builder(houses, plans, cover, exposed, placement, out)
    b.design_all(numbers)
    for k in numbers:
        b.build(k)
    print("  " + ", ".join(f"{k} {v}" for k, v in sorted(b.stats.items())))
    # Fallrohre des Nachbarhauses, die vor einer Haustür stünden
    doors = STRtree([Point(p[1], p[3]) for p in out.parts if p[0].startswith("t_")])
    out.parts = [p for p in out.parts if not (p[0].startswith("rohr") or p[0] == "schelle") or not len(doors.query(Point(p[1], p[3]), "dwithin", 0.85))]
    rest = bw.build_buildings(data, skip, without=set(numbers))
    nodes = []
    for key in sorted(out.tiles):
        t = out.tiles[key]
        prims = [m.primitive() for m in rest.get(key, {}).values()]
        prims += [t["wand"].primitive(), *t["zier"].primitives()]
        dach = t["dach"].primitive()
        prims.append(SimpleNamespace(**dach.__dict__) if dach else None)
        if dach:
            prims[-1].material = Material("dach", (1, 1, 1, 1), roughness=0.85)
        nodes.append(Node(f"b_{key[0]}_{key[1]}", [p for p in prims if p]))
    tris = sum(len(p.index) for n in nodes for p in n.mesh) // 3
    size = Writer().write(WORLD / "houses_neu.glb", nodes, separate="all")
    print(f"  houses_neu.glb {size / 1024:.0f} KB, {len(nodes)} Kacheln, {tris} Dreiecke")
    names, _ = kit.write(Writer, WORLD / "fassade_kit.glb")
    index = {n: i for i, n in enumerate(names)}
    parts = np.array([[index[p[0]], *p[1:]] for p in out.parts], np.float32)
    rows = np.array(out.rows, np.float32)
    assert rows.shape[1] == ROW
    (DATA / "fassaden.bin").write_bytes(struct.pack("<II", len(rows), len(parts)) + rows.tobytes() + parts.tobytes())
    info = {"teile": names, "waende": len(rows), "anzahl": len(parts), "haeuser": numbers, **old_parts(houses, numbers, placement)}
    (DATA / "fassaden.json").write_text(json.dumps(info, separators=(",", ":")), encoding="utf-8")
    print(f"  {len(rows)} Wände, {len(parts)} Teile: " + ", ".join(f"{k} {v}" for k, v in sorted(out.count.items())))
    if hasattr(build_occluders, "build"):
        build_occluders.build([WORLD / "buildings.glb", WORLD / "houses_neu.glb"], DATA / "occluders_neu.bin")


if __name__ == "__main__":
    main()
