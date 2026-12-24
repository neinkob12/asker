#!/usr/bin/env python3
"""Baut die Geräte von Rettungsdienst und Feuerwehr (assets/rescue/geraete.glb), ohne Blender; Formen aus `car_kit.py`.

Aufruf (aus der Repo-Wurzel):  python3 godot/tools/build_rescue.py [--ziel=<Datei>] [--pruefen]
  --pruefen   sucht in jedem Gerät Teile, die in der Luft hängen (Regeln aus `check_shop_joints.py`)

Je Gerät ein Knoten (Kennung in `BUILD`), Meter, y hoch, vorn -Z. Farben stehen linear in den Ecken, die Materialien tragen nur Glanz und
Metall. Aus demselben Baukasten (`P`, `softbox`, `rev` …) bestehen der Innenraum des Rettungswagens (`build_ambulance.py`) und die Fächer des
Löschfahrzeugs (`build_firetruck.py`). Alle drei schreiben ihre Punkte (Griffe, Mündungen, Scharniere …) in `data/rescue_points.json`.
Keine Marken, keine Wappen, keine Hilfszeichen: Rucksack und Defibrillator tragen nur Reflexstreifen.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from car_kit import FLIP, Mesh, Patch, Polygon, box, catmull, facing, loft, plain_box, rbox, revolve, rot_x, rot_y, rot_z, rounded  # noqa: E402,F401
from glb import Material, Node, Writer  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/rescue/geraete.glb"
POINTS = ROOT / "data/rescue_points.json"


def lin(h):
    """#rrggbb -> linear."""
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


MATS = {
    "plastic": Material("plastic", (1, 1, 1, 1), 0.0, 0.55),
    "gloss": Material("gloss", (1, 1, 1, 1), 0.0, 0.2),
    "metal": Material("metal", (1, 1, 1, 1), 0.8, 0.32),
    "rubber": Material("rubber", (1, 1, 1, 1), 0.0, 0.85),
    "cloth": Material("cloth", (1, 1, 1, 1), 0.0, 0.92),
    "sheet": Material("sheet", (1, 1, 1, 1), 0.0, 0.92, double_sided=True),
    "foil": Material("foil", (1, 1, 1, 1), 0.25, 0.5, double_sided=True),
    "reflect": Material("reflect", (1, 1, 1, 1), 0.35, 0.28),
    "screen": Material("screen", (0.004, 0.008, 0.010, 1), 0.0, 0.15, emissive=(0.001, 0.010, 0.012)),
    "screen_line": Material("screen_line", (0.1, 0.9, 0.3, 1), 0.0, 0.4, emissive=(0.08, 0.8, 0.25)),
}
WHITE = lin("#eceeee")
LIGHT = lin("#c9cdd0")
MID = lin("#8b9196")
DARK = lin("#2a2d31")
BLACK = lin("#141518")
STEEL = lin("#c3c8cd")
ALU = lin("#b4b9be")
YELLOW = lin("#efb916")
ORANGE = lin("#ea5a12")
RED = lin("#c4170f")
SIGNAL = lin("#d8301a")
SILVERTAPE = lin("#dfe4e8")
BLUE = lin("#2d5f9e")
GREEN = lin("#3f8f55")
BRASS = lin("#c9a04a")
HOSE = lin("#d9d3c2")


class P:
    """Ein Teil (= ein Knoten): sammelt Dreiecke. `at(...)` schaltet eine Lage davor (Drehung, Verschiebung)."""

    def __init__(self, name, mats=None):
        self.name = name
        self.mesh = Mesh()
        self.mats = mats or MATS
        self.r, self.t = np.eye(3), np.zeros(3)

    def at(self, t=(0, 0, 0), r=None):
        self.r, self.t = np.eye(3) if r is None else np.asarray(r, float), np.asarray(t, float)
        return self

    def add(self, m, tris, color=WHITE, angle=42, mirror=False):
        t = np.asarray(tris, float).reshape(-1, 3, 3)
        if mirror:
            t = np.concatenate([t, (t * FLIP)[:, ::-1]])
        self.mesh.tris(self.mats[m] if isinstance(m, str) else m, t @ self.r.T + self.t, color, angle)
        return self

    def box(self, m, c, size, color=WHITE, bevel=0.006, rot=None, mirror=False):
        return self.add(m, rbox(c, size, bevel, rot) if bevel else plain_box(c, size, rot), color, 35, mirror)

    def soft(self, m, c, size, color=WHITE, r=0.03, seg=2, rot=None, mirror=False):
        return self.add(m, softbox(c, size, r, seg, rot), color, 60, mirror)

    def tube(self, m, path, radius, color=WHITE, sides=8, caps=True, mirror=False):
        return self.add(m, pipe(path, radius, sides, caps), color, 50, mirror)

    def rev(self, m, prof, c, axis="y", color=WHITE, seg=16, angle=40, mirror=False, a0=0.0, a1=2 * math.pi):
        return self.add(m, revolve(prof, seg, axis, c, 1.0, a0, a1), color, angle, mirror)

    def merge(self, other, t=(0, 0, 0), r=None):
        """Fertiges Teil mit Lage übernehmen."""
        r = np.eye(3) if r is None else np.asarray(r, float)
        for s in other.mesh.mats.values():
            for p, n, c in zip(s["pos"], s["nrm"], s["col"]):
                self.mesh.raw(s["m"], p @ r.T + np.asarray(t, float), n @ r.T, c)
        return self

    def count(self):
        return self.mesh.count()

    def node(self, translation=None):
        return Node(self.name, self.mesh.primitives(), translation=translation)


# ------------------------------------------------------------------ Formen
def rrect_ring(w, d, r, seg):
    """Rechteck mit runden Ecken in (x, z), `seg` Stücke je Ecke."""
    r = max(min(r, w / 2 - 1e-4, d / 2 - 1e-4), 1e-4)
    out = []
    for cx, cz, a0 in ((w / 2 - r, d / 2 - r, 0), (-w / 2 + r, d / 2 - r, 90), (-w / 2 + r, -d / 2 + r, 180), (w / 2 - r, -d / 2 + r, 270)):
        for k in range(seg + 1):
            a = math.radians(a0 + 90 * k / seg)
            out.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    return out


def softbox(c, size, r=0.03, seg=2, rot=None):
    """Weicher Quader (Polster, Tasche): rundum mit Radius r."""
    w, h, d = size
    r = min(r, h / 2 - 1e-4)
    rings = []
    for sg in (-1, 1):
        for k in range(seg + 1):
            a = math.radians(90 * k / seg)
            a = math.pi / 2 - a if sg < 0 else a
            inset = r * (1 - math.cos(a))
            y = sg * (h / 2 - r + r * math.sin(a))
            rings.append([(x, y, z) for x, z in rrect_ring(w - 2 * inset, d - 2 * inset, max(r * 1.2 - inset, 0.002), seg)])
    t = np.asarray(loft(rings), float)
    return t @ (np.eye(3) if rot is None else np.asarray(rot, float)).T + np.asarray(c, float)


def pipe(path, radius, sides=8, caps=True):
    """Rohr entlang von Punkten mit mitgeführtem Rahmen (verdreht sich nicht, auch nicht in Schleifen)."""
    p = [np.asarray(v, float) for v in path]
    rad = [radius] * len(p) if np.isscalar(radius) else list(radius)
    rings, u = [], None
    for i, q in enumerate(p):
        a, b = p[max(i - 1, 0)], p[min(i + 1, len(p) - 1)]
        d0, d1 = q - a, b - q
        d = (d0 / (np.linalg.norm(d0) or 1)) + (d1 / (np.linalg.norm(d1) or 1))
        d /= np.linalg.norm(d)
        if u is None:
            ref = np.array([0, 1.0, 0]) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])
            u = np.cross(d, ref)
        u = u - d * (u @ d)
        u /= np.linalg.norm(u)
        v = np.cross(u, d)
        rings.append([q + rad[i] * (math.cos(math.tau * k / sides) * u + math.sin(math.tau * k / sides) * v) for k in range(sides)])
    return loft(rings, caps, caps)


def strap(path, width, thick, wdir=(0, 0, 1)):
    """Flaches Band: Querschnitt width × thick, Breite zeigt nach `wdir`."""
    p = [np.asarray(v, float) for v in path]
    w = np.asarray(wdir, float) * width / 2
    rings = []
    for i, q in enumerate(p):
        d = p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]
        n = np.cross(d, w)
        n = n / np.linalg.norm(n) * thick / 2
        rings.append([q - w - n, q + w - n, q + w + n, q - w + n])
    return loft(rings)


def quad(a, b, c, d, want):
    return facing([[a, b, c], [a, c, d]], want)


def grid_sheet(pts, want=(0, 1, 0)):
    """Haut über ein Punktgitter (n, m, 3), Vorderseite überwiegend nach `want`."""
    a, b, c, d = pts[:-1, :-1], pts[1:, :-1], pts[1:, 1:], pts[:-1, 1:]
    t = np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]).sum(0)
    return t[:, ::-1] if n @ np.asarray(want, float) < 0 else t


def save_points(section, data):
    """Abschnitt der gemeinsamen Punkte-Datei ersetzen (die anderen Skripte schreiben ihre eigenen)."""
    def clean(v):
        if isinstance(v, dict):
            return {k: clean(q) for k, q in v.items()}
        if isinstance(v, (list, tuple, np.ndarray)):
            return [clean(q) for q in v]
        return round(float(v), 4) if isinstance(v, (int, float, np.floating)) and not isinstance(v, bool) else v
    all_ = json.loads(POINTS.read_text()) if POINTS.exists() else {}
    all_["_hinweis"] = "Erzeugt von tools/build_rescue.py, build_ambulance.py und build_firetruck.py; Meter, y hoch, vorn -Z. Nicht von Hand ändern."
    all_[section] = clean(data)
    POINTS.write_text(json.dumps(all_, ensure_ascii=False, indent=1, sort_keys=True) + "\n")


# ------------------------------------------------------------------ Körper unter Decke und Tuch
def body_height(x, z, feet=0.25):
    """Höhe eines auf dem Rücken Liegenden über seiner Unterlage (Kopf bei -z, 1,78 m)."""
    def dome(cx, cz, rx, rz, h):
        q = ((x - cx) / rx) ** 2 + ((z - cz) / rz) ** 2
        return h * np.sqrt(np.clip(1 - q, 0, 1))

    def limb(cx, z0, z1, r0, r1, h0, h1):
        t = np.clip((z - z0) / (z1 - z0), 0, 1)
        over = np.maximum(np.maximum(z0 - z, z - z1), 0) / 0.08
        q = ((x - cx) / (r0 + (r1 - r0) * t)) ** 2 + over ** 2
        return (h0 + (h1 - h0) * t) * np.sqrt(np.clip(1 - q, 0, 1))
    h = np.maximum(dome(0, -0.76, 0.10, 0.12, 0.22), limb(0, -0.48, 0.02, 0.225, 0.205, 0.250, 0.250))
    for s in (-1, 1):
        h = np.maximum(h, limb(s * 0.25, -0.44, 0.10, 0.06, 0.05, 0.13, 0.09))
        h = np.maximum(h, limb(s * 0.10, 0.02, 0.76, 0.100, 0.06, 0.20, 0.12))
        h = np.maximum(h, dome(s * 0.11, 0.84, 0.055, 0.075, feet))
    return h


def drape(xs, zs, sigma, feet=0.25):
    """Weich darüber liegendes Tuch: Höhe auf dem Gitter xs × zs."""
    from scipy.ndimage import gaussian_filter, grey_closing, map_coordinates, maximum_filter
    st = 0.01
    gx, gz = np.arange(-0.6, 0.6 + st, st), np.arange(-1.2, 1.2 + st, st)
    X, Z = np.meshgrid(gx, gz, indexing="ij")
    h = body_height(X, Z, feet)
    h = 0.35 * h + 0.65 * grey_closing(np.pad(h, 40), size=(31, 25))[40:-40, 40:-40]          # Stoff spannt zwischen Füßen und Beinen
    h = gaussian_filter(maximum_filter(h, size=(5, 7)), (sigma[0] / st, sigma[1] / st))
    XX, ZZ = np.meshgrid(xs, zs, indexing="ij")
    return map_coordinates(h, [(XX - gx[0]) / st, (ZZ - gz[0]) / st], order=1)


# ------------------------------------------------------------------ Trage
BED_LEN, GRIP_X, GRIP_Z, RAIL_R = 1.95, 0.24, 1.12, 0.016
HEAD_TILT, HEAD_HINGE = 9.0, -0.62
LEG, LEG_AX, LEG_BX, WHEEL_X, WHEEL_R = 0.65, 0.22, 0.18, 0.262, 0.075
TRACK_Y = -0.040          # Mitte der Laufschiene unter dem Rahmen: dort gleiten die Enden der Beine


def bed():
    p = P("Trage_Bett")
    frame = YELLOW
    p.tube("plastic", [(GRIP_X, 0, -1.06), (GRIP_X, 0, 1.06)], RAIL_R, frame, 8, mirror=True)
    for s in (-1, 1):                                   # Griffholme mit Gummigriff
        prof = [(0, 0), (0.0, 0.017), (0.008, 0.0205), (0.132, 0.0205), (0.14, 0.016), (0.14, 0)]
        p.rev("rubber", prof, (GRIP_X, 0, GRIP_Z - 0.07 if s > 0 else -GRIP_Z - 0.07), "z", BLACK, 8, mirror=True)
        z = s * 0.985
        p.tube("plastic", [(-GRIP_X, 0, z), (GRIP_X, 0, z)], 0.013, frame, 6)
    for z in (-0.60, -0.2, 0.22, 0.62):                 # Querrohre
        p.tube("metal", [(-GRIP_X, 0, z), (GRIP_X, 0, z)], 0.011, ALU, 5)
    for x in (LEG_AX - 0.0, LEG_BX):                      # Laufschienen der Beine
        p.box("metal", (x, TRACK_Y + 0.017, 0), (0.026, 0.012, 1.40), ALU, 0, mirror=True)
    for z in (-0.60, 0.62):                             # Halter Schiene-Rahmen
        p.box("metal", (0.205, -0.012, z), (0.09, 0.012, 0.04), MID, 0, mirror=True)
    # Polster in vier Feldern; das Kopfteil steht leicht hoch
    blue, piping = lin("#26394d"), lin("#1a2836")
    for z0, z1 in ((HEAD_HINGE + 0.006, -0.10), (-0.088, 0.40), (0.412, 0.975)):
        p.soft("cloth", (0, 0.055, (z0 + z1) / 2), (0.50, 0.07, z1 - z0), blue, 0.022, 2)
    a = math.radians(HEAD_TILT)
    r = rot_x(a)                                        # hebt das Ende bei -z
    hl = -0.975 - HEAD_HINGE
    c = np.array([0, 0.055, HEAD_HINGE - 0.02]) + r @ np.array([0, 0.0, hl / 2 + 0.018])
    p.soft("cloth", c, (0.50, 0.07, -hl), blue, 0.022, 2, r)
    p.soft("cloth", c + r @ np.array([0, 0.044, -0.045]), (0.36, 0.035, 0.22), WHITE, 0.016, 1, r)      # flaches Kissen
    p.box("metal", (0, 0.017, 0.18), (0.44, 0.012, 1.58), MID, 0)                                       # Bodenblech
    p.tube("metal", [(0.15, 0.0, -0.60), (0.15, 0.082, -0.93)], 0.009, STEEL, 6, mirror=True)               # Stütze Kopfteil
    for z in (0.156,):
        p.box("cloth", (0, 0.0905, z), (0.49, 0.002, 0.010), piping, 0)
    # Seitenbügel (hochgeklappt) mit Gelenk am Rahmen
    x = 0.272
    path = catmull([(x, 0.0, -0.56), (x, 0.13, -0.55), (x, 0.172, -0.50), (x, 0.175, -0.33), (x, 0.172, -0.17), (x, 0.13, -0.12), (x, 0.0, -0.11)], 2)
    p.tube("metal", path, 0.0085, STEEL, 5, mirror=True)
    p.tube("metal", [(x, 0.085, -0.553), (x, 0.085, -0.117)], 0.006, STEEL, 4, mirror=True)
    for z in (-0.56, -0.11):
        p.box("plastic", (0.262, 0.0, z), (0.032, 0.036, 0.045), DARK, 0, mirror=True)
    # Reflexfelder am Rahmen und roter Auslöser am Fußende
    for z in (-0.80, 0.80):
        p.rev("reflect", [(0, 0.0170), (0.10, 0.0170)], (GRIP_X, 0, z - 0.05), "z", SILVERTAPE, 8, mirror=True)
    p.box("plastic", (0, -0.018, 0.985), (0.13, 0.026, 0.045), SIGNAL, 0.008)
    p.box("plastic", (0, -0.018, -0.985), (0.13, 0.026, 0.045), SIGNAL, 0.008)
    return p


def leg(name, x, s):
    """Ein Beinpaar, liegt waagerecht längs z: Räder bei s·z, das andere Ende trägt das Gleitstück."""
    p = P(name)
    p.tube("metal", [(x, 0, s * LEG), (x, 0, -s * LEG)], 0.0135, STEEL, 8, mirror=True)
    p.tube("metal", [(-WHEEL_X - 0.026, 0, s * LEG), (WHEEL_X + 0.026, 0, s * LEG)], 0.0085, STEEL, 5)     # Achse
    p.tube("metal", [(-x, 0, s * 0.42), (x, 0, s * 0.42)], 0.011, ALU, 6)
    p.tube("metal", [(-x, 0, -s * 0.50), (x, 0, -s * 0.50)], 0.011, ALU, 6)
    p.box("plastic", (x, 0, -s * LEG), (0.030, 0.036, 0.075), DARK, 0, mirror=True)                    # Gleitstück
    p.box("plastic", (x, 0, s * 0.42), (0.036, 0.036, 0.05), DARK, 0, mirror=True)
    p.rev("metal", [(0, 0), (0, 0.021), (0.006, 0.023), (0.012, 0.021), (0.012, 0)], (x - (0.006 if name.endswith("A") else 0.006), 0, 0), "x", MID, 10, mirror=True)
    if name.endswith("A"):                                                                                  # Scherenbolzen durch beide Paare
        p.tube("metal", [(LEG_BX - 0.012, 0, 0), (LEG_AX + 0.022, 0, 0)], 0.0085, ALU, 8, mirror=True)
    p.rev("plastic", [(0, 0.0150), (0.16, 0.0150)], (x, 0, s * 0.25 - 0.08), "z", YELLOW, 8, mirror=True)      # gelbe Hülse
    return p


def castor():
    p = P("Trage_Rad")
    r = WHEEL_R
    p.rev("rubber", [(-0.014, r - 0.018), (-0.012, r - 0.002), (0.0, r), (0.012, r - 0.002), (0.014, r - 0.018)], (0, 0, 0), "x", BLACK, 12, 50)
    p.rev("plastic", [(-0.013, 0), (-0.008, 0.026), (-0.0125, r - 0.018)], (0, 0, 0), "x", LIGHT, 12, 30)
    p.rev("plastic", [(0.0125, r - 0.018), (0.008, 0.026), (0.013, 0)], (0, 0, 0), "x", LIGHT, 12, 30)
    for s in (-1, 1):                                   # Gabelplatten
        ring = [(s * 0.019, y, z) for y, z in ((-0.014, -0.010), (-0.014, 0.010), (0.0, 0.017), (0.086, 0.026), (0.086, -0.026), (0.0, -0.017))]
        p.add("metal", loft([[(x + s * 0.0035, y, z) for x, y, z in ring], ring]), STEEL, 30)
    p.tube("metal", [(-0.024, 0, 0), (0.024, 0, 0)], 0.007, MID, 5)
    p.box("metal", (0, 0.087, 0), (0.046, 0.008, 0.054), STEEL, 0)
    p.rev("metal", [(0.0895, 0.020), (0.103, 0.018), (0.103, 0)], (0, 0, 0), "y", MID, 8)
    p.box("plastic", (0, 0.079, 0.038), (0.030, 0.012, 0.050), SIGNAL, 0, rot_x(0.5))                # Feststeller
    return p


def belt_path(over=0.0):
    pts = [(0.262, -0.012), (0.262, 0.05), (0.262, 0.15), (0.238, 0.250), (0.16, 0.322), (0.06, 0.349), (0.0, 0.353)]
    pts = [(x, y + over * min(1, max(0, (y - 0.05) / 0.2))) for x, y in pts]
    half = catmull([(x, y, 0) for x, y in pts], 2)
    return np.concatenate([half * FLIP, half[::-1][1:]])


def blanket_top(xs, zs):
    return 0.094 + drape(xs, zs, (0.035, 0.055), 0.215)


def belts():
    """Zwei Gurte: der vordere liegt auf der Brust, der hintere über der Decke auf den Oberschenkeln."""
    p = P("Trage_Gurte")
    red = lin("#c8261c")
    xs = np.linspace(0, 0.27, 7)
    top = blanket_top(xs, np.array([0.24]))[:, 0] + 0.013
    half = [(0.262, -0.026, 0), (0.300, -0.010, 0), (0.306, 0.05, 0), (0.302, 0.115, 0)] + [(x, y, 0) for x, y in zip(xs[::-1], top[::-1])]
    half = np.array(half)
    thigh = np.concatenate([half * FLIP, half[::-1][1:]])
    for z, path, y in ((-0.33, belt_path(), 0.353), (0.24, thigh, float(top[0]))):
        p.add("cloth", strap(path + (0, 0, z), 0.050, 0.004), red, 50)
        p.box("metal", (0.05, y + 0.002, z), (0.050, 0.012, 0.062), STEEL, 0, rot_z(-0.10))
        p.box("plastic", (0.05, y + 0.0095, z), (0.024, 0.008, 0.026), SIGNAL, 0, rot_z(-0.10))
        p.box("plastic", (-0.035, y + 0.002, z), (0.060, 0.013, 0.058), DARK, 0, rot_z(0.06))
        for s in (-1, 1):
            p.box("metal", (s * 0.256, -0.012, z), (0.018, 0.038, 0.058), MID, 0)
    return p


def blanket():
    """Decke über Bauch und Beinen; liegt auf dem Polster (y = 0,09) und hängt seitlich über den Rahmen."""
    p = P("Trage_Decke")
    zs = np.linspace(-0.13, 0.955, 25)
    xs = np.linspace(-0.27, 0.27, 11)
    top = blanket_top(xs, zs)
    top[:, -1] = 0.094
    top[:, -2] = np.minimum(top[:, -2], 0.15)
    rows = []
    for i, z in enumerate(zs):
        up = [(x, top[k, i] + 0.004 * math.sin(z * 23 + x * 14) + 0.003 * math.sin(z * 41 - x * 30), z) for k, x in enumerate(xs)]
        side = []
        ye = top[-1, i]
        for d, (fx, fy) in enumerate(((0.284, 0.35), (0.295, 0.68), (0.298, 1.0), (0.300, 1.34))):
            wave = 0.016 * (d / 3) * min(1, abs(z - 0.24) / 0.12) * (math.sin(z * 25 + 0.6) + 0.5 * math.sin(z * 57))
            side.append((fx + max(wave, -0.004) , ye - (ye + 0.095) * fy * 0.78 * (1 - 0.45 * max(0.0, (z - 0.74) / 0.215) ** 2) - (0.0 if d < 3 else 0.012 * math.sin(z * 9)), z))
        left = [(-x - 0.006 * math.sin(zz * 19 + 2), y + 0.004, zz) for x, y, zz in side]
        rows.append(left[::-1] + up + side)
    pts = np.array(rows)
    wool, band = lin("#6d7a86"), lin("#c9ccc6")
    p.add("sheet", grid_sheet(pts), wool, 80)
    e = pts[0:2].copy()                                 # umgeschlagener heller Rand am Bauch
    e[0] += (0, 0.006, -0.010)
    e[1] = pts[1] + (0, 0.005, 0.030)
    e[:, :5, 0] -= 0.005
    e[:, -5:, 0] += 0.005
    roll = np.stack([pts[0] + (0, -0.002, -0.004), e[0], e[1]])
    p.add("sheet", grid_sheet(roll), band, 80)
    return p


def shroud():
    """Abdecktuch am Boden: Kopf, Brust und Füße zeichnen sich nur sanft ab."""
    p = P("Tuch")
    zs = np.linspace(-1.0, 1.0, 34)
    xs = np.linspace(-0.425, 0.425, 19)
    h = drape(xs, zs, (0.05, 0.07), 0.29) * 1.10
    pts = np.zeros((len(xs), len(zs), 3))
    for i, x in enumerate(xs):
        for k, z in enumerate(zs):
            edge = min(0.425 - abs(x), 1.0 - abs(z))
            ex = max(0.0, 1 - edge / 0.16)
            fold = ex * (0.010 + 0.010 * math.sin(z * 21 + 3 * x) + 0.008 * math.sin(z * 37 + 1.3) + 0.012 * math.sin(x * 30 + 0.7) * (abs(z) > 0.86))
            crease = 0.006 * math.sin(z * 15 + x * 22) * min(1, h[i, k] / 0.08) + 0.004 * math.sin(z * 34 - x * 17)
            y = 0.005 + h[i, k] + max(0.0, fold) + max(-0.004, crease)
            out = 0.012 * ex * math.sin(z * 13 + 0.5)
            pts[i, k] = (x + math.copysign(out, x) if abs(x) > 0.3 else x, max(0.004, y if edge > 1e-6 else 0.003 + max(0.0, fold * 0.4)), z + (0.012 * math.sin(x * 17) if abs(z) > 0.93 else 0))
    p.add("foil", grid_sheet(pts), lin("#ccd1d6"), 80)
    return p


# ------------------------------------------------------------------ Rucksack und Material
def backpack():
    p = P("Rucksack")
    red, dk = lin("#d13a14"), lin("#7e1f0c")
    p.soft("cloth", (0, 0.245, -0.012), (0.32, 0.47, 0.165), red, 0.045, 2)
    p.soft("cloth", (0, 0.165, 0.082), (0.25, 0.25, 0.070), red, 0.028, 2)                                       # Fronttasche
    p.soft("cloth", (0, 0.375, 0.074), (0.22, 0.12, 0.045), red, 0.020, 2)
    p.soft("cloth", (0.158, 0.17, -0.010), (0.036, 0.24, 0.12), dk, 0.016, 1, mirror=True)                       # Seitentaschen
    p.box("rubber", (0, 0.011, -0.004), (0.27, 0.022, 0.15), BLACK, 0.008)                                        # Boden
    for y, z, w in ((0.215, 0.1175, 0.208), (0.10, 0.1175, 0.208), (0.375, 0.0970, 0.188)):                        # Reflexstreifen
        p.box("reflect", (0, y, z), (w, 0.030, 0.004), SILVERTAPE, 0)
    for y in (0.315, 0.0705 + 0.385):                                                                              # Reißverschlüsse
        p.box("plastic", (0, y, 0.0705 if y < 0.4 else 0.0665), (0.25 if y < 0.4 else 0.24, 0.007, 0.010), BLACK, 0)
    p.add("cloth", strap(catmull([(-0.1615, 0.33, -0.055), (-0.1615, 0.33, 0.010), (-0.157, 0.33, 0.038), (-0.146, 0.33, 0.056)], 3), 0.032, 0.004, (0, 1, 0)), BLACK, 50, mirror=True)
    # Tragegriff oben, Mitte bei y = 0,508
    p.tube("rubber", catmull([(-0.075, 0.470, -0.012), (-0.062, 0.498, -0.012), (0, 0.508, -0.012), (0.062, 0.498, -0.012), (0.075, 0.470, -0.012)], 3), 0.0105, BLACK, 6)
    # Schultergurte (zum Rücken hin, -z)
    p.add("cloth", strap(catmull([(0.085, 0.455, -0.075), (0.088, 0.44, -0.112), (0.095, 0.32, -0.124), (0.105, 0.18, -0.118), (0.115, 0.075, -0.088)], 3), 0.052, 0.012, (1, 0, 0)), BLACK, 50, mirror=True)
    p.soft("cloth", (0, 0.21, -0.097), (0.22, 0.10, 0.018), BLACK, 0.008, 1)
    return p


def pouch(p, c, size, col, label=True):
    p.soft("cloth", c, size, col, min(size) * 0.28, 1)
    top = c[1] + size[1] / 2
    if label:
        p.box("plastic", (c[0], top + 0.0005, c[2]), (size[0] * 0.62, 0.002, min(0.03, size[2] * 0.4)), WHITE, 0)


def backpack_open():
    """Aufgeklappt am Boden: links (-x) die Hälfte mit Modultaschen, rechts der Deckel mit Schlaufen."""
    p = P("Rucksack_Offen")
    red, inner = lin("#d13a14"), lin("#3a4148")
    for x, h in ((-0.172, 0.115), (0.172, 0.075)):
        p.soft("cloth", (x, 0.014, 0), (0.325, 0.028, 0.485), red, 0.012, 1)                                         # Boden
        p.box("cloth", (x, 0.0288, 0), (0.296, 0.003, 0.456), inner, 0)
        for s in (-1, 1):
            p.soft("cloth", (x + s * 0.154, h / 2 + 0.004, 0), (0.018, h, 0.482), red, 0.008, 1)
            p.soft("cloth", (x, h / 2 + 0.004, s * 0.233), (0.322, h, 0.018), red, 0.008, 1)
    p.box("cloth", (0, 0.018, 0), (0.05, 0.020, 0.44), BLACK, 0)                                                 # Rücken (Scharnier)
    for z in (-0.075, 0.085):
        p.box("cloth", (-0.172, 0.062, z), (0.292, 0.068, 0.006), inner, 0)
    p.box("cloth", (-0.185, 0.062, 0.156), (0.006, 0.068, 0.138), inner, 0)
    y = 0.064
    pouch(p, (-0.245, y, -0.150), (0.130, 0.070, 0.125), RED)
    pouch(p, (-0.100, y, -0.150), (0.130, 0.070, 0.125), BLUE)
    pouch(p, (-0.172, y, 0.005), (0.270, 0.070, 0.120), YELLOW)
    pouch(p, (-0.255, y, 0.155), (0.110, 0.070, 0.115), GREEN)
    for k, x in enumerate((-0.150, -0.110, -0.070)):                                                                 # Verbände
        p.rev("cloth", [(0, 0.016), (0.10, 0.016), (0.10, 0)], (x, 0.0455, 0.105), "z", WHITE if k != 1 else HOSE, 10)
    # Deckel: Schlaufen mit Ampullen, Schere, Handschuhe, Blutdruckmanschette
    p.box("cloth", (0.172, 0.036, -0.155), (0.27, 0.014, 0.085), BLACK, 0)
    for k in range(7):
        p.rev("gloss", [(0, 0.008), (0.052, 0.008), (0.066, 0)], (0.064 + k * 0.036, 0.049, -0.188), "z", (WHITE, lin("#c98f3a"), lin("#9fc4d8"))[k % 3], 6)
    p.box("cloth", (0.172, 0.0545, -0.158), (0.262, 0.004, 0.018), BLACK, 0)
    p.soft("cloth", (0.108, 0.047, -0.015), (0.135, 0.036, 0.13), BLUE, 0.014, 1)
    p.add("rubber", pipe(catmull([(0.108, 0.060, 0.03), (0.13, 0.070, 0.07), (0.17, 0.060, 0.075), (0.20, 0.045, 0.05)], 3), 0.004, 4), BLACK, 50)
    p.rev("rubber", [(-0.030, 0), (-0.024, 0.014), (0, 0.021), (0.024, 0.014), (0.030, 0)], (0.225, 0.050, 0.02), "z", BLACK, 8, 60)
    pouch(p, (0.172, 0.055, 0.155), (0.272, 0.052, 0.125), RED)
    p.box("plastic", (0.238, 0.0365, -0.060), (0.075, 0.014, 0.05), WHITE, 0)
    return p


def defi():
    """Monitor mit Defibrillator, Bildschirm nach +z, Griff oben (Mitte bei y = 0,268)."""
    p = P("Defi")
    body, trim = lin("#d8dcdc"), lin("#3b4147")
    p.soft("plastic", (0, 0.118, 0), (0.30, 0.222, 0.165), body, 0.030, 2)
    p.soft("rubber", (0, 0.020, 0), (0.312, 0.040, 0.180), trim, 0.016, 2)
    p.soft("rubber", (0, 0.214, -0.004), (0.306, 0.034, 0.172), trim, 0.015, 2)
    tilt = 0.0
    z = 0.0835
    p.box("plastic", (-0.040, 0.128, z), (0.196, 0.128, 0.010), BLACK, 0.004, rot_x(tilt))
    f = [(-0.128, 0.074), (0.048, 0.074), (0.048, 0.182), (-0.128, 0.182)]
    p.add("screen", quad(*[(x, y, z + 0.0056) for x, y in f], (0, 0, 1)), WHITE, 0)
    # EKG, Pulskurve
    ecg = [(0, 0), (0.10, 0), (0.13, 0.10), (0.16, 0), (0.20, -0.10), (0.225, 1.0), (0.25, -0.28), (0.28, 0), (0.36, 0.22), (0.42, 0), (0.5, 0)]
    line = [(-0.124 + 0.168 * (u + o) * 0.98, 0.143 + 0.026 * v) for o in (0, 0.5) for u, v in ecg]
    wave = [(-0.124 + 0.168 * k / 16, 0.100 + 0.010 * max(0, math.sin(k / 16 * math.tau * 2)) ** 0.7) for k in range(17)]
    for pts, w in ((line, 0.0016), (wave, 0.0014)):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            d = np.array([x1 - x0, y1 - y0])
            ln = np.linalg.norm(d)
            if ln < 1e-6:
                continue
            n = np.array([-d[1], d[0]]) / ln * w / 2
            q = [(x0 - n[0], y0 - n[1]), (x1 - n[0], y1 - n[1]), (x1 + n[0], y1 + n[1]), (x0 + n[0], y0 + n[1])]
            p.add("screen_line", quad(*[(a, b, z + 0.0066) for a, b in q], (0, 0, 1)), WHITE, 0)
    for k, col in enumerate((GREEN, YELLOW, SIGNAL)):                                                               # Tasten rechts
        p.rev("gloss", [(0, 0.017 if k == 2 else 0.013), (0.007, 0.015 if k == 2 else 0.011), (0.008, 0)], (0.103, 0.178 - 0.046 * k, 0.0815), "z", col, 12, 30)
    for k in range(5):
        p.box("rubber", (-0.115 + k * 0.037, 0.053, 0.0835), (0.026, 0.012, 0.008), LIGHT, 0)
    p.box("reflect", (0, 0.2145, 0.0826), (0.17, 0.014, 0.003), SILVERTAPE, 0)
    p.soft("cloth", (0.158, 0.115, -0.005), (0.030, 0.130, 0.125), SIGNAL, 0.012, 1, mirror=True)                       # Kabeltaschen
    p.tube("rubber", catmull([(-0.092, 0.222, -0.004), (-0.084, 0.258, -0.004), (-0.05, 0.268, -0.004), (0.05, 0.268, -0.004), (0.084, 0.258, -0.004), (0.092, 0.222, -0.004)], 3), 0.012, BLACK, 6)
    p.tube("rubber", catmull([(0.166, 0.165, 0.02), (0.178, 0.19, 0.03), (0.172, 0.215, 0.0), (0.150, 0.205, -0.03)], 4), 0.0045, BLACK, 4)
    return p


def pad():
    p = P("Elektrode")
    p.add("cloth", softbox((0, 0.0025, 0), (0.10, 0.005, 0.10), 0.0024, 2), WHITE, 60)
    p.box("plastic", (0, 0.0052, 0), (0.066, 0.0012, 0.066), lin("#c4d3dc"), 0.0005)
    p.rev("metal", [(0.005, 0.011), (0.009, 0.009), (0.0095, 0)], (0, 0, 0), "y", STEEL, 10)
    p.tube("rubber", catmull([(0, 0.008, 0.0), (0, 0.010, 0.03), (0.008, 0.006, 0.07), (-0.006, 0.004, 0.12)], 4), 0.0025, SIGNAL, 6)
    return p


def bvm():
    """Beatmungsbeutel längs z: Maske unten bei -z (zeigt nach -y), Beutel nach +z."""
    p = P("Beutel")
    blue, clear = lin("#4f8fc0"), lin("#cfdde4")
    prof = [(-0.105, 0), (-0.105, 0.018), (-0.085, 0.026), (-0.062, 0.052), (-0.030, 0.064), (0.030, 0.064), (0.062, 0.052), (0.085, 0.026), (0.105, 0.020), (0.105, 0)]
    p.rev("rubber", prof, (0, 0, 0.02), "z", blue, 16, 60)
    for z in (-0.02, 0.0, 0.02, 0.04, 0.06):
        p.rev("rubber", [(-0.003, 0.0630), (0, 0.0660), (0.003, 0.0630)], (0, 0, z), "z", blue, 16, 60)
    p.rev("plastic", [(-0.055, 0), (-0.055, 0.017), (0.0, 0.017), (0.0, 0.0)], (0, 0, -0.082), "z", clear, 12)
    p.rev("plastic", [(-0.045, 0), (-0.045, 0.015), (0.022, 0.018), (0.022, 0)], (0, 0, -0.118), "y", clear, 12)
    p.rev("gloss", [(-0.085, 0.050), (-0.066, 0.040), (-0.046, 0.017), (-0.040, 0.015)], (0, 0, -0.118), "y", clear, 16, 60)
    p.rev("rubber", [(-0.100, 0.034), (-0.103, 0.046), (-0.094, 0.057), (-0.082, 0.052), (-0.080, 0.040)], (0, 0, -0.118), "y", blue, 16, 60)
    p.rev("gloss", [(0.10, 0.022), (0.115, 0.042), (0.165, 0.046), (0.205, 0.030), (0.215, 0)], (0, 0, 0.02), "z", clear, 12, 60)
    p.tube("rubber", [(0, 0.012, 0.115), (0, 0.045, 0.125), (0.02, 0.055, 0.16)], 0.004, GREEN, 6)
    return p


def bandage():
    p = P("Verband")
    prof = [(-0.035, 0.0)] + [(-0.035 + (0.0012 if k % 2 else 0), 0.006 + 0.004 * k) for k in range(5)] + [(-0.033, 0.0265), (0.033, 0.0265)] + [(0.035 - (0.0012 if k % 2 else 0), 0.022 - 0.004 * k) for k in range(5)] + [(0.035, 0)]
    p.rev("cloth", prof, (0, 0.0265, 0), "x", WHITE, 16, 35)
    p.add("cloth", strap(catmull([(0, 0.0525, 0.004), (0, 0.042, 0.024), (0, 0.016, 0.032), (0, 0.003, 0.050), (0, 0.0025, 0.085)], 3), 0.066, 0.0015, (1, 0, 0)), WHITE, 50)
    return p


def infusion():
    """Beutel hängt am Aufhänger (Ursprung), Schlauch nach unten."""
    p = P("Infusion")
    clear = lin("#d5e2e8")
    p.soft("gloss", (0, -0.112, 0), (0.095, 0.165, 0.030), clear, 0.014, 3)
    p.box("gloss", (0, -0.020, 0), (0.085, 0.030, 0.004), clear, 0.0015)
    p.tube("plastic", [(math.cos(a) * 0.010, 0.0 + math.sin(a) * 0.010 - 0.002, 0) for a in np.linspace(-0.6, math.pi + 0.6, 9)], 0.0022, LIGHT, 5)
    p.box("plastic", (0, -0.105, 0.0152), (0.066, 0.080, 0.0012), WHITE, 0.0005)
    p.box("plastic", (0, -0.078, 0.0160), (0.060, 0.014, 0.0008), BLUE, 0.0003)
    for k in range(3):
        p.box("plastic", (-0.006, -0.100 - 0.012 * k, 0.0160), (0.044, 0.003, 0.0008), MID, 0.0003)
    p.rev("plastic", [(-0.030, 0), (-0.030, 0.006), (0.0, 0.008), (0.006, 0.008), (0.006, 0)], (0, -0.198, 0), "y", BLUE, 10)
    p.rev("gloss", [(-0.050, 0), (-0.048, 0.007), (-0.044, 0.010), (0.0, 0.010), (0.004, 0.004), (0.004, 0)], (0, -0.232, 0), "y", clear, 10)
    p.tube("gloss", catmull([(0, -0.278, 0), (0.004, -0.33, 0.004), (-0.008, -0.40, 0.0), (0.006, -0.48, 0.006), (0.0, -0.56, 0.0)], 4), 0.0028, clear, 6)
    return p


# ------------------------------------------------------------------ Feuerwehr
NOZZLE_Y = 0.105


def branchpipe():
    """Hohlstrahlrohr: Ursprung im Pistolengriff, das Rohr liegt 10,5 cm darüber und zeigt nach -z."""
    p = P("Strahlrohr")
    y = NOZZLE_Y
    a = rot_x(-0.20)
    p.at((0, 0, 0), a)
    p.soft("rubber", (0, -0.004, 0), (0.034, 0.125, 0.046), BLACK, 0.014, 2)
    for k in range(3):                                                                                             # Fingermulden
        p.box("rubber", (0, 0.030 - 0.028 * k, -0.0215), (0.030, 0.008, 0.010), DARK, 0)
    p.at()
    p.box("metal", (0, 0.066, 0.008), (0.032, 0.030, 0.052), DARK, 0)
    # Rohr von hinten (+z) nach vorn: Kupplungsstutzen, Gehäuse, Verstellring, Zahnkranz
    prof = [(-0.215, 0.0), (-0.200, 0.022), (-0.205, 0.040), (-0.212, 0.047), (-0.205, 0.052), (-0.150, 0.052), (-0.142, 0.045), (-0.118, 0.043), (-0.112, 0.034),
            (-0.050, 0.030), (-0.042, 0.037), (0.044, 0.037), (0.052, 0.027), (0.085, 0.025), (0.090, 0.0)]
    cols = [("metal", ALU, prof[8:]), ("rubber", BLACK, prof[2:9]), ("rubber", DARK, prof[:3])]
    for m, c, pr in cols:
        p.rev(m, pr, (0, y, 0), "z", c, 14, 35)
    for k in range(9):                                                                                             # Griffnocken am Verstellring
        an = math.tau * k / 9
        c = np.array([math.sin(an) * 0.0525, math.cos(an) * 0.0525, -0.177])
        p.box("rubber", c + (0, y, 0), (0.010, 0.007, 0.046), BLACK, 0, rot_z(-an))
    p.rev("plastic", [(-0.006, 0.0465), (0.006, 0.0465)], (0, y, -0.130), "z", SIGNAL, 14, 30)
    # Kupplung hinten
    p.rev("metal", [(0.080, 0.0), (0.080, 0.036), (0.086, 0.044), (0.106, 0.044), (0.112, 0.036), (0.112, 0.0)], (0, y, 0), "z", STEEL, 14, 30)
    p.rev("rubber", [(0.1126, 0.027), (0.1127, 0.0)], (0, y, 0), "z", BLACK, 14, 30)
    for s in (-1, 1):
        p.box("metal", (s * 0.043, y, 0.098), (0.018, 0.020, 0.016), STEEL, 0)
    # Schalthebel (Bügel) über dem Rohr
    p.tube("plastic", catmull([(0.041, y, -0.002), (0.047, y + 0.03, 0.012), (0.044, y + 0.068, 0.035), (0.020, y + 0.080, 0.043), (-0.020, y + 0.080, 0.043), (-0.044, y + 0.068, 0.035),
                               (-0.047, y + 0.03, 0.012), (-0.041, y, -0.002)], 3), 0.0075, SIGNAL, 6)
    p.rev("metal", [(-0.048, 0), (-0.048, 0.013), (0.048, 0.013), (0.048, 0)], (0, y, -0.002), "x", STEEL, 8)
    return p


def coupling(name="Kupplung", seg=18):
    """Schlauchkupplung, Achse z, Ø 0,09, Mitte im Ursprung."""
    p = P(name)
    p.rev("metal", [(-0.028, 0.028), (-0.028, 0.041), (-0.022, 0.045), (-0.006, 0.045), (0.0, 0.041), (0.004, 0.032), (0.034, 0.029), (0.036, 0.024)], (0, 0, 0), "z", ALU, seg, 30)
    p.rev("rubber", [(-0.020, 0.0), (-0.020, 0.020), (-0.0285, 0.021), (-0.0285, 0.029)], (0, 0, 0), "z", BLACK, seg, 30)
    p.add("rubber", facing([[(0, 0, 0.0355), (math.sin(math.tau * k / 14) * 0.0245, math.cos(math.tau * k / 14) * 0.0245, 0.0355),
                             (math.sin(math.tau * (k + 1) / 14) * 0.0245, math.cos(math.tau * (k + 1) / 14) * 0.0245, 0.0355)] for k in range(14)], (0, 0, 1)), HOSE, 0)
    for a in (0, math.pi):
        p.box("metal", (0.036 * math.cos(a), 0.036 * math.sin(a), -0.032), (0.014, 0.018, 0.014), ALU, 0.003 if seg > 12 else 0)
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        p.box("metal", (0.0435 * math.cos(a), 0.0435 * math.sin(a), -0.014), (0.008, 0.016, 0.014), ALU, 0, rot_z(a))
    return p


ROLL_R, ROLL_W = 0.21, 0.09


def hose_roll(seg=20, name="Schlauchrolle", color=HOSE, fitting=True):
    """Gerollter C-Schlauch, Achse x, Mitte im Ursprung."""
    p = P(name)
    n, r0 = 5, 0.0445
    dr = (ROLL_R - 0.004 - r0) / n
    side = []
    for k in range(n):
        a = r0 + dr * k
        side += [(0.0385, a), (0.045, a + dr * 0.5)] + ([(0.0385, a + dr)] if k == n - 1 else [])
    prof = [(-x, r) for x, r in side] + [(-0.034, ROLL_R), (0.034, ROLL_R)] + side[::-1]
    p.rev("cloth", prof, (0, 0, 0), "x", color, seg, 31)
    p.rev("cloth", [(0.0385, r0 + 0.001), (-0.0385, r0 + 0.001)], (0, 0, 0), "x", color, seg, 45)                                    # Loch in der Mitte
    p.rev("cloth", [(-0.012, ROLL_R + 0.0012), (0.012, ROLL_R + 0.0012)], (0, 0, 0), "x", lin("#a5261a"), seg, 45)  # roter Kennfaden
    if fitting:
        p.merge(coupling(seg=10), (-0.004, 0.0, 0.0), rot_y(math.pi / 2))                                                    # Kupplung steckt in der Mitte
    p.add("cloth", strap(catmull([(0, ROLL_R - 0.004, 0.02), (0, ROLL_R - 0.004, -0.03), (0, ROLL_R - 0.024, -0.09)], 2), 0.066, 0.008, (1, 0, 0)), color, 40)      # Schlauchende
    return p


EXT_R = 0.075


def extinguisher(name="Loescher", seg=18):
    """Feuerlöscher, 0,55 m hoch; Griff und Hebel oben, Abgang des Schlauchs rechts (+x)."""
    p = P(name)
    r = EXT_R
    red = lin("#c01810")
    p.rev("rubber", [(0, 0), (0, r - 0.004), (0.004, r + 0.002), (0.030, r + 0.002), (0.034, r - 0.001)], (0, 0, 0), "y", BLACK, seg, 40)
    p.rev("gloss", [(0.030, r), (0.375, r), (0.405, r * 0.93), (0.428, r * 0.72), (0.442, r * 0.40), (0.448, 0.021), (0.462, 0.021)], (0, 0, 0), "y", red, seg, 45)
    # Aufschrift nur als Flächen: weißes Feld, Flammen, Balken
    def field(y0, y1, a0, a1, col, off, n=6):
        p.rev("plastic", [(y0, r + off), (y1, r + off)], (0, 0, 0), "y", col, n, 60, a0=a0, a1=a1)
    f = -0.0
    field(0.15, 0.335, f - 0.75, f + 0.75, WHITE, 0.0009, 8)
    field(0.300, 0.325, f - 0.68, f + 0.68, red, 0.0017, 8)
    for k, col in enumerate((ORANGE, ORANGE, lin("#2f6fb0"))):
        a = f - 0.42 + 0.42 * k
        field(0.232, 0.285, a - 0.15, a + 0.15, col, 0.0017, 2)
        field(0.240, 0.262, a - 0.06, a + 0.06, WHITE, 0.0025, 1)
    for k in range(3):
        field(0.163 + 0.020 * k, 0.171 + 0.020 * k, f - 0.62, f + 0.62 - 0.2 * k, MID, 0.0017, 6)
    # Armatur
    p.rev("metal", [(0.455, 0), (0.455, 0.024), (0.466, 0.026), (0.474, 0.019), (0.500, 0.017), (0.504, 0)], (0, 0, 0), "y", BRASS, 12, 30)
    p.box("metal", (0, 0.487, -0.030), (0.022, 0.014, 0.110), DARK, 0.004)                                            # fester Griff
    p.box("plastic", (0, 0.533, -0.036), (0.022, 0.013, 0.122), BLACK, 0.005, rot_x(0.10))                             # Hebel
    p.box("metal", (0, 0.512, 0.012), (0.018, 0.046, 0.018), STEEL, 0.004)
    p.rev("metal", [(0.0, 0), (0.0, 0.017), (0.010, 0.017), (0.011, 0)], (0, 0.486, 0.016), "z", STEEL, 12, 30)         # Druckanzeige
    p.rev("plastic", [(0.0115, 0.013), (0.0116, 0)], (0, 0.486, 0.016), "z", GREEN, 12, 30)
    p.tube("metal", [(0.012, 0.484, 0), (0.042, 0.484, 0)], 0.009, BRASS, 8)                                            # Abgang
    p.box("plastic", (0.010, 0.503, -0.012), (0.012, 0.022, 0.010), YELLOW, 0.003)                                      # Sicherung
    return p


def ext_nozzle():
    """Düse mit kurzem Schlauch: Ursprung in der Düse, sprüht nach -z."""
    p = P("Loescher_Duese")
    p.rev("rubber", [(-0.075, 0.0), (-0.060, 0.007), (-0.078, 0.013), (-0.080, 0.017), (-0.074, 0.018), (-0.020, 0.012), (0.018, 0.012), (0.024, 0.009), (0.045, 0.009), (0.045, 0)], (0, 0, 0), "z", BLACK, 12, 40)
    p.tube("rubber", catmull([(0, 0, 0.040), (0, -0.004, 0.10), (0.0, -0.035, 0.18), (0.0, -0.10, 0.235), (0, -0.17, 0.25)], 4), 0.0085, BLACK, 8)
    p.rev("metal", [(-0.004, 0), (-0.004, 0.0115), (0.022, 0.0115), (0.022, 0)], (0, -0.186, 0.25), "y", BRASS, 10, 30)
    return p


def cone(name="Kegel", seg=18, base=True):
    p = P(name)
    org = lin("#e8480e")
    p.box("rubber", (0, 0.014, 0), (0.27, 0.028, 0.27), BLACK if base else org, 0.010)
    rr = lambda y: 0.098 + (0.020 - 0.098) * (y - 0.028) / 0.472  # noqa: E731
    p.rev("plastic", [(0.024, 0.112), (0.034, 0.104), (0.046, rr(0.046)), (0.488, rr(0.488)), (0.5, 0.017), (0.5, 0.010), (0.44, 0.010)], (0, 0, 0), "y", org, seg, 40)
    for y0, y1 in ((0.17, 0.25), (0.33, 0.40)):
        p.rev("reflect", [(y0, rr(y0) + 0.0012), (y1, rr(y1) + 0.0012)], (0, 0, 0), "y", WHITE, seg, 40)
    p.add("rubber", facing([[(0, 0.441, 0), (0.0105 * math.sin(math.tau * k / 8), 0.441, 0.0105 * math.cos(math.tau * k / 8)),
                             (0.0105 * math.sin(math.tau * (k + 1) / 8), 0.441, 0.0105 * math.cos(math.tau * (k + 1) / 8))] for k in range(8)], (0, 1, 0)), BLACK, 0)
    return p


BUILD = {
    "Trage_Bett": bed, "Trage_BeinA": lambda: leg("Trage_BeinA", LEG_AX, -1), "Trage_BeinB": lambda: leg("Trage_BeinB", LEG_BX, 1), "Trage_Rad": castor,
    "Trage_Gurte": belts, "Trage_Decke": blanket, "Tuch": shroud, "Rucksack": backpack, "Rucksack_Offen": backpack_open, "Defi": defi, "Elektrode": pad,
    "Beutel": bvm, "Verband": bandage, "Infusion": infusion, "Strahlrohr": branchpipe, "Schlauchrolle": hose_roll, "Kupplung": coupling,
    "Loescher": extinguisher, "Loescher_Duese": ext_nozzle, "Kegel": cone,
}

DATA = {
    "Trage_Bett": {"griffe": {f"{e}_{s}": [sx * GRIP_X, 0, sz * GRIP_Z] for e, sz in (("kopf", -1), ("fuss", 1)) for s, sx in (("links", -1), ("rechts", 1))},
                   "griff_richtung": [0, 0, 1], "griff_durchmesser": 0.041, "griff_laenge": 0.14, "polster_oben": 0.09, "polster_halbe_breite": 0.25,
                   "kopfteil_scharnier": [0, 0.055, HEAD_HINGE - 0.02], "kopfteil_grad": HEAD_TILT, "kopf_z": -0.76, "laufschiene_y": TRACK_Y,
                   "aussen_halbe_breite": 0.281, "aussen_halbe_laenge": GRIP_Z + 0.07},
    "Trage_BeinA": {"gelenk": [0, 0, 0], "rad": [[-WHEEL_X, 0, -LEG], [WHEEL_X, 0, -LEG]], "gleitstueck": [[-LEG_AX, 0, LEG], [LEG_AX, 0, LEG]], "drehung": "-a um x (Räder bei -z gehen nach unten)"},
    "Trage_BeinB": {"gelenk": [0, 0, 0], "rad": [[-WHEEL_X, 0, LEG], [WHEEL_X, 0, LEG]], "gleitstueck": [[-LEG_BX, 0, -LEG], [LEG_BX, 0, -LEG]], "drehung": "+a um x (Räder bei +z gehen nach unten)"},
    "Trage_Rad": {"radius": WHEEL_R, "achse": [0, 0, 0], "gabel_oben": [0, 0.103, 0]},
    "Trage": {"rahmen_ueber_gelenk": "LEG * sin(a) - laufschiene_y", "gelenk_ueber_boden": "LEG * sin(a) + radius", "halbe_laenge": LEG,
              "hoehe_bei_grad": {str(d): 2 * LEG * math.sin(math.radians(d)) + WHEEL_R - TRACK_Y for d in (0, 10, 20, 30, 35, 40)}},
    "Trage_Gurte": {"brust_z": -0.33, "schenkel_z": 0.24, "hoehe": [0.353, 0.31]},
    "Trage_Decke": {"z": [-0.14, 0.955], "halbe_breite": 0.31, "haengt_bis_y": -0.06},
    "Tuch": {"groesse": [0.85, 2.0], "kopf_z": -0.76},
    "Rucksack": {"griff": [0, 0.508, -0.012], "griff_richtung": [1, 0, 0], "gurte": [[-0.095, 0.32, -0.124], [0.095, 0.32, -0.124]], "vorderseite": [0, 0, 1], "groesse": [0.35, 0.52, 0.25]},
    "Rucksack_Offen": {"groesse": [0.67, 0.12, 0.485], "entnahme": [[-0.172, 0.10, 0.005], [0.172, 0.08, 0.155]]},
    "Defi": {"griff": [0, 0.268, -0.004], "griff_richtung": [1, 0, 0], "bildschirm": [-0.040, 0.128, 0.089], "bildschirm_richtung": [0, 0, 1], "kabel": [0.17, 0.2, 0.02]},
    "Elektrode": {"kabel": [-0.006, 0.004, 0.12]},
    "Beutel": {"griff": [0, 0, 0.02], "maske": [0, -0.103, -0.118], "maske_richtung": [0, -1, 0], "maske_halten": [0, -0.055, -0.118], "sauerstoff": [0.02, 0.055, 0.16]},
    "Verband": {"griff": [0, 0.0265, 0], "ende": [0, 0.0025, 0.085]},
    "Infusion": {"haken": [0, 0.008, 0], "griff": [0, -0.112, 0], "schlauch_ende": [0, -0.56, 0]},
    "Strahlrohr": {"griff": [0, 0, 0], "griff_neigung_grad": 11.5, "muendung": [0, NOZZLE_Y, -0.212], "anschluss": [0, NOZZLE_Y, 0.112], "hebel": [0, NOZZLE_Y + 0.08, 0.043],
                   "zweite_hand": [0, NOZZLE_Y, -0.177]},
    "Schlauchrolle": {"radius": ROLL_R, "breite": ROLL_W, "achse": [1, 0, 0]},
    "Kupplung": {"radius": 0.045, "schlauch": [0, 0, 0.036], "gegenseite": [0, 0, -0.030]},
    "Loescher": {"griff": [0, 0.487, -0.045], "hebel": [0, 0.533, -0.045], "griff_richtung": [0, 0, 1], "schlauch": [0.042, 0.484, 0], "radius": EXT_R, "hoehe": 0.55, "schild_richtung": [0, 0, 1]},
    "Loescher_Duese": {"muendung": [0, 0, -0.080], "griff": [0, 0, 0], "schlauch": [0, -0.190, 0.25]},
    "Kegel": {"griff": [0, 0.47, 0], "hoehe": 0.5, "stapel_abstand": 0.055},
}


def report(parts):
    for p in parts:
        lo, hi = p.mesh.bounds()
        print(f"  {p.name:16s} {p.count():5d} Dreiecke, x {lo[0]:.3f}…{hi[0]:.3f}  y {lo[1]:.3f}…{hi[1]:.3f}  z {lo[2]:.3f}…{hi[2]:.3f}")


def joints(parts, ground=()):
    """Hängt etwas in der Luft? Regeln aus check_shop_joints.py. `ground`: Knoten, deren Teile auch auf y = 0 stehen dürfen."""
    from check_shop_joints import loose

    class Q:
        pass
    bad = 0
    for p in parts:
        q = Q()
        q.ground = p.name in ground
        q.parts = {k: [(m.position, None, m.index.reshape(-1, 3))] for k, m in enumerate(p.mesh.primitives())}
        for c, s, d, m in sorted(loose(q), key=lambda v: -v[1].sum())[:8]:
            print("  LOSE %-16s bei (%.3f %.3f %.3f), Maße %.3f %.3f %.3f, Lücke %s mm" % (p.name, *c, *s, "%.1f" % (d * 1000) if d < 0.05 else ">50"))
            bad += 1
    print("  lose Teile:", bad)
    return bad


def main(path=OUT):
    parts = []
    for name, f in BUILD.items():
        p = f()
        p.name = name
        parts.append(p)
    root = Node("geraete")
    for p in parts:
        root.add(p.node())
    path.parent.mkdir(parents=True, exist_ok=True)
    size = Writer().write(path, [root])
    print(f"geraete.glb: {size / 1024:.0f} KB")
    report(parts)
    save_points("geraete", DATA)
    if "--pruefen" in sys.argv:
        sys.exit(joints(parts) > 0)


if __name__ == "__main__":
    main(next((Path(a[7:]) for a in sys.argv[1:] if a.startswith("--ziel=")), OUT))
