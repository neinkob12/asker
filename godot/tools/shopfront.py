"""Ladenfronten und Feinheiten an den Erdgeschossen: Aufsteller, Obst- und Getränkekisten, Zeitungsständer, Müllsäcke,
Kartons, Stehtische, Fußmatten, Klingelschilder, Hausnummern, Kellerfenster, Lüftungsgitter, Stromkästen, Plakate und
Ausleger-Schilder (alles erfunden, keine echten Marken).

Zwei Teile:
  build_models()  die Modelle als GLB-Knoten (ein Knoten je Art, ein Material mit Vertex-Farben; die Alpha-Farbe trägt den
                  Lichtschein vom Schaufenster, siehe shaders/shopfront.gdshader). Modell-Achsen: +z zeigt aus der Wand
                  heraus, y nach oben, Ursprung auf dem Boden (Wandteile: an der Wandfläche).
  place(...)      stellt sie an die Erdgeschosswände (BUILD_EXTRAS["walls"] aus build_world.py), fest ausgewürfelt je Wand,
                  nie in einer Türzone, mit 1,5 m freiem Gehweg neben jedem Ding auf dem Boden (zones.py).

Ausgabe: assets/props/shopfront.glb, data/shopfront.bin (je Teil 6 Zahlen: Art, x, Höhe, z, Drehung, Maßstab; Godot-Lage),
placement["shopfront"] = {"kinds": [...], "count": n}. scripts/shopfront.gd baut daraus MultiMeshes je Art und Zelle.
"""
from __future__ import annotations

import math
import random

import numpy as np
from shapely.geometry import Point
from shapely.strtree import STRtree

from glb import Material, Node
from meshkit import Soup
from zones import WALK_MIN, free_width

CURB = 0.14
PLINTH = 0.065      # der Sockel der Häuser steht 6 cm vor der Wand (0 bis 0,6 m hoch): Wandteile darunter sitzen davor
MAT = Material("shopfront", (1, 1, 1, 1), roughness=0.85)

# Art -> (Gewicht in kg für bewegliche Dinge oder 0, Kreisradius für die Abstandsprüfung, Abstand der Mitte von der Wand)
GROUND = {
    "board": (6.0, 0.32, 0.32),
    "crates_fruit": (14.0, 0.45, 0.30),
    "crates_drinks": (22.0, 0.45, 0.32),
    "newspaper": (0.0, 0.30, 0.25),
    "trashbags": (8.0, 0.32, 0.30),
    "cartons": (5.0, 0.35, 0.30),
    "bistro": (0.0, 0.75, 0.45),
    "flowers": (4.0, 0.42, 0.30),
    "wallbox": (0.0, 0.30, PLINTH + 0.004),
}
WALL = ["mat", "bell", "number_a", "number_b", "number_c", "cellar", "vent", "poster_a", "poster_b", "poster_c",
        "sign_a", "sign_b", "sign_c"]
KINDS = list(GROUND) + [k for k in WALL if k not in GROUND]
MOVABLE = {k: v[0] for k, v in GROUND.items() if v[0] > 0}


# Ladenart je Wand: Die Art kommt aus data/shops.json (build_shops.py) und die Auslage dazu aus data/shop_kinds.json ("front").
# Eine Schaufenster-Wand ohne echten Laden (kind None) steht leer: keine Auslage, kein Ausleger.
FRONT_RULES = {
    "gemuese": [("crates_fruit", 1.0, 6), ("crates_fruit", 0.5, 4), ("board", 0.5, 4)],
    "blumen": [("flowers", 1.0, 6), ("flowers", 0.7, 6)],
    "getraenke": [("crates_drinks", 1.0, 6), ("crates_drinks", 0.4, 4), ("board", 0.3, 4)],
    "kiosk": [("newspaper", 1.0, 5), ("crates_drinks", 0.4, 4), ("board", 0.4, 4)],
    "cafe": [("bistro", 1.0, 6), ("bistro", 0.5, 6), ("board", 0.5, 4)],
    "gastro": [("bistro", 0.7, 6), ("board", 0.6, 4)],
    "imbiss": [("board", 0.9, 4), ("bistro", 0.4, 5), ("trashbags", 0.15, 3)],
    "bistro": [("bistro", 0.9, 6), ("bistro", 0.4, 6), ("board", 0.4, 4)],
    "bar": [("board", 0.5, 4)],
    "baeckerei": [("board", 0.8, 4), ("bistro", 0.3, 5)],
    "metzger": [("board", 0.6, 4)],
    "fein": [("board", 0.4, 4)],           # Apotheke, Optik, Juwelier, Schuhe, Bücher, Friseur ...: höchstens ein Aufsteller
    "leer": [],
}
_FRONT_OF_KIND: dict | None = None


def _front_of_kind() -> dict:
    global _FRONT_OF_KIND
    if _FRONT_OF_KIND is None:
        import json
        from pathlib import Path
        data = json.loads((Path(__file__).resolve().parents[1] / "data" / "shop_kinds.json").read_text(encoding="utf-8"))
        _FRONT_OF_KIND = {k["id"]: k["front"] for k in data["kinds"]}
        unknown = {v for v in _FRONT_OF_KIND.values() if v not in FRONT_RULES}
        if unknown:
            raise SystemExit(f"shop_kinds.json: unbekannte Auslage {sorted(unknown)} (FRONT_RULES in shopfront.py)")
    return _FRONT_OF_KIND


def shop_type(kind):
    """Auslage-Art (Schlüssel in FRONT_RULES) für die Ladenart; None = kein Laden an der Wand."""
    return "leer" if kind is None else _front_of_kind()[kind]


def C(r, g, b, a=0.0):
    """sRGB 0 bis 255 -> linear; a = Anteil des Lichtscheins vom Schaufenster (0 = keiner)."""
    c = np.asarray([r, g, b], np.float64) / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return np.array([*lin, a], np.float32)


# --- Modelle ---------------------------------------------------------------------------------------------------------

def _stack(parts):
    """Zusammenfassen: parts ist eine Liste von Funktionen (soup) -> None."""
    s = Soup()
    for p in parts:
        p(s)
    return s


def _board(rng):
    """Kundenstopper: zwei Platten gegeneinander gestellt, vorn die Tafel mit Kreide."""
    s = Soup()
    wood = C(150, 112, 70, 1.0)
    chalk_bg = C(32, 36, 34, 1.0)
    chalk = C(232, 228, 214, 1.0)
    a = math.asin(0.2 / 0.94)
    back = Soup()
    back.box(MAT, (0, 0.47, 0), (0.56, 0.94, 0.03), color=wood)
    _transform(back, s, rotx=a, shift=(0, 0, -0.2))
    front = Soup()
    front.box(MAT, (0, 0.47, 0), (0.56, 0.94, 0.03), color=wood)
    front.box(MAT, (0, 0.47, 0.022), (0.46, 0.72, 0.012), color=chalk_bg)
    for i in range(4):
        w = rng.uniform(0.22, 0.38)
        front.box(MAT, (rng.uniform(-0.03, 0.03), 0.70 - i * 0.14, 0.032), (w, 0.03, 0.006), color=chalk)
    front.box(MAT, (0, 0.30, 0.032), (0.18, 0.14, 0.006), color=C(210, 90, 70, 1.0))
    _transform(front, s, rotx=-a, shift=(0, 0, 0.2))
    return s


def _transform(src, dst, rotx=0.0, shift=(0, 0, 0), scale=1.0, roty=0.0):
    """Kopiert die Dreiecke von src nach dst, gedreht um die x-Achse (am Boden), dann um y, dann verschoben."""
    cx, sx = math.cos(rotx), math.sin(rotx)
    cy, sy = math.cos(roty), math.sin(roty)
    for slot in src.mats.values():
        pos = np.concatenate(slot["pos"]).astype(np.float64) * scale
        col = np.concatenate([np.asarray(c).reshape(len(p), -1) for c, p in zip(slot["col"], slot["pos"])]) \
            if all(c is not None for c in slot["col"]) else None
        y = pos[:, 1] * cx - pos[:, 2] * sx
        z = pos[:, 1] * sx + pos[:, 2] * cx
        x = pos[:, 0]
        x2 = x * cy + z * sy
        z2 = -x * sy + z * cy
        out = np.stack([x2 + shift[0], y + shift[1], z2 + shift[2]], axis=1).astype(np.float32)
        tris = out.reshape(-1, 3, 3)
        # Winkel (Drehung ohne Spiegelung) bewahrt die Umlaufrichtung
        dst.tri_list(slot["m"], tris, col)


def _crate(s, cx, y0, cz, w, h, d, body, rim, fruit_rng=None, fruit_cols=None, yaw=0.0):
    """Kiste: Boden, vier Wände (Latten angedeutet durch eine dunklere Kante), optional Früchte oben."""
    t = 0.02
    s.box(MAT, (cx, y0 + h / 2, cz), (w, h, d), color=body, yaw=yaw)
    s.box(MAT, (cx, y0 + h - 0.015, cz), (w + 0.008, 0.03, d + 0.008), color=rim, yaw=yaw, skip=("-y",))
    if fruit_rng is not None:
        for _ in range(7):
            fx = cx + fruit_rng.uniform(-w / 2 + 0.07, w / 2 - 0.07)
            fz = cz + fruit_rng.uniform(-d / 2 + 0.07, d / 2 - 0.07)
            col = fruit_cols[fruit_rng.randrange(len(fruit_cols))]
            s.box(MAT, (fx, y0 + h + 0.02, fz), (0.09, 0.08, 0.09), color=col, yaw=fruit_rng.uniform(0, 3))


def _crates_fruit(rng):
    s = Soup()
    wood = C(158, 118, 68, 1.0)
    rim = C(120, 88, 50, 1.0)
    fr = [C(190, 40, 34, 1.0), C(226, 130, 30, 1.0), C(214, 196, 60, 1.0), C(120, 160, 50, 1.0)]
    _crate(s, -0.27, 0.0, 0.0, 0.5, 0.26, 0.34, wood, rim, rng, fr)
    _crate(s, 0.27, 0.0, 0.0, 0.5, 0.26, 0.34, wood, rim, rng, fr)
    _crate(s, 0.27, 0.28, 0.0, 0.5, 0.26, 0.34, wood, rim, rng, fr)
    return s


def _crates_drinks(rng):
    s = Soup()
    cols = [C(176, 40, 36, 1.0), C(36, 80, 150, 1.0), C(46, 120, 60, 1.0)]
    rim = C(30, 30, 32, 1.0)
    bottle_cols = [C(96, 64, 30, 1.0), C(60, 120, 60, 1.0), C(200, 210, 200, 1.0)]
    for col_i, x in enumerate((-0.23, 0.23)):
        body = cols[(col_i + rng.randrange(3)) % 3]
        for level in range(3):
            y0 = level * 0.3
            _crate(s, x, y0, 0.0, 0.40, 0.28, 0.30, body, rim)
        for _ in range(6):
            bx = x + rng.uniform(-0.15, 0.15)
            bz = rng.uniform(-0.1, 0.1)
            bc = bottle_cols[rng.randrange(3)]
            s.tube(MAT, (bx, 0.9, bz), (bx, 1.08, bz), 0.032, sides=5, color=bc)
    return s


def _newspaper(rng):
    s = Soup()
    metal = C(60, 62, 66, 1.0)
    for x in (-0.22, 0.22):
        s.tube(MAT, (x, 0.0, -0.05), (x, 0.95, -0.05), 0.018, sides=5, color=metal)
    s.box(MAT, (0, 0.5, 0.0), (0.54, 0.55, 0.03), color=C(90, 92, 98, 1.0))
    tilted = Soup()
    for i in range(3):
        paper = C(226, 222, 206, 1.0) if i != 1 else C(214, 206, 188, 1.0)
        tilted.box(MAT, (-0.17 + i * 0.17, 0.32, 0.03), (0.15, 0.4, 0.012), color=paper)
        tilted.box(MAT, (-0.17 + i * 0.17, 0.46, 0.039), (0.12, 0.05, 0.006), color=C(150, 36, 32, 1.0))
        tilted.box(MAT, (-0.17 + i * 0.17, 0.30, 0.039), (0.12, 0.14, 0.006), color=C(110, 112, 118, 1.0))
    _transform(tilted, s, rotx=math.radians(-10), shift=(0, 0.2, 0.0))
    s.box(MAT, (0, 1.0, -0.02), (0.56, 0.12, 0.05), color=C(170, 40, 34, 1.0))
    return s


def _trashbags(rng):
    s = Soup()
    bags = [C(24, 24, 28, 1.0), C(24, 24, 28, 1.0), C(230, 200, 40, 1.0)]
    n = 3
    for i in range(n):
        cx = -0.25 + i * 0.25 + rng.uniform(-0.04, 0.04)
        cz = rng.uniform(-0.05, 0.05)
        col = bags[rng.randrange(3)]
        r0 = rng.uniform(0.17, 0.22)
        ring0 = [(cx + r0 * math.cos(a * math.pi / 4), cz + r0 * math.sin(a * math.pi / 4)) for a in range(8)]
        s.prism(MAT, ring0, 0.0, 0.2, color=col)
        ring1 = [(cx + r0 * 0.75 * math.cos(a * math.pi / 4), cz + r0 * 0.75 * math.sin(a * math.pi / 4)) for a in range(8)]
        s.prism(MAT, ring1, 0.2, 0.34, color=col)
        s.box(MAT, (cx, 0.38, cz), (0.07, 0.07, 0.07), color=col, yaw=rng.uniform(0, 3))
    return s


def _cartons(rng):
    s = Soup()
    card = C(168, 132, 90, 1.0)
    dark = C(140, 108, 72, 1.0)
    tape = C(200, 170, 120, 1.0)
    s.box(MAT, (0, 0.1, 0.0), (0.62, 0.2, 0.42), color=card, yaw=rng.uniform(-0.1, 0.1))
    s.box(MAT, (0, 0.205, 0.0), (0.08, 0.012, 0.42), color=tape, yaw=0)
    s.box(MAT, (0.03, 0.34, 0.0), (0.44, 0.16, 0.34), color=dark, yaw=rng.uniform(-0.25, 0.25))
    # flach gelegte Kartons an der Wand
    flat = Soup()
    flat.box(MAT, (0.0, 0.0, 0.0), (0.7, 0.55, 0.012), color=card)
    _transform(flat, s, rotx=math.radians(-80), shift=(-0.1, 0.0, -0.13), roty=0.0)
    return s


def _bistro(rng):
    s = Soup()
    metal = C(46, 48, 52, 1.0)
    top = C(190, 184, 170, 1.0)
    s.prism(MAT, [(0.3 * math.cos(a * math.pi / 5), 0.3 * math.sin(a * math.pi / 5)) for a in range(10)], 0.98, 1.02, color=top)
    s.tube(MAT, (0, 0.04, 0), (0, 0.98, 0), 0.025, sides=5, color=metal)
    s.prism(MAT, [(0.18 * math.cos(a * math.pi / 3), 0.18 * math.sin(a * math.pi / 3)) for a in range(6)], 0.0, 0.04, color=metal)
    for sign in (-1, 1):
        cx = sign * 0.62
        wood = C(130, 96, 60, 1.0)
        s.box(MAT, (cx, 0.45, 0.0), (0.38, 0.035, 0.38), color=wood)
        s.box(MAT, (cx, 0.70, 0.17), (0.38, 0.30, 0.03), color=wood)
        for lx in (-0.16, 0.16):
            for lz in (-0.16, 0.16):
                s.tube(MAT, (cx + lx, 0.0, lz), (cx + lx, 0.44, lz), 0.015, sides=4, color=metal)
    return s


def _flowers(rng):
    """Drei Zinkeimer mit Schnittblumen (Blumenladen)."""
    s = Soup()
    zinc = C(122, 128, 134, 1.0)
    water = C(60, 86, 92, 1.0)
    stem = C(60, 120, 52, 1.0)
    blooms = [C(200, 40, 56, 1.0), C(236, 150, 170, 1.0), C(240, 210, 60, 1.0), C(236, 232, 226, 1.0), C(130, 70, 160, 1.0)]
    for x in (-0.3, 0.02, 0.32):
        z = rng.uniform(-0.04, 0.04)
        ring = [(x + 0.12 * math.cos(a * math.pi / 4), z + 0.12 * math.sin(a * math.pi / 4)) for a in range(8)]
        s.prism(MAT, ring, 0.0, 0.3, color=zinc)
        s.prism(MAT, [(x + 0.1 * math.cos(a * math.pi / 4), z + 0.1 * math.sin(a * math.pi / 4)) for a in range(8)], 0.29, 0.31, color=water)
        col = blooms[rng.randrange(len(blooms))]
        for _ in range(7):
            fx = x + rng.uniform(-0.08, 0.08)
            fz = z + rng.uniform(-0.08, 0.08)
            top = rng.uniform(0.55, 0.78)
            s.tube(MAT, (fx, 0.3, fz), (fx + rng.uniform(-0.04, 0.04), top, fz), 0.01, sides=4, color=stem)
            s.box(MAT, (fx, top + 0.03, fz), (0.09, 0.07, 0.09), color=col, yaw=rng.uniform(0, 3))
    return s


def _mat(rng):
    s = Soup()
    s.box(MAT, (0, 0.015, 0.34), (0.86, 0.03, 0.56), color=C(54, 44, 36, 0.3), skip=("-y",))
    for i in range(5):
        s.box(MAT, (0, 0.037, 0.12 + i * 0.1), (0.76, 0.014, 0.04), color=C(78, 64, 50, 0.3), skip=("-y",))
    return s


def _bell(rng):
    s = Soup()
    s.box(MAT, (0, 0.0, 0.0125), (0.14, 0.34, 0.025), color=C(176, 178, 182, 0.3), skip=("-z",))
    for i in range(4):
        y = 0.12 - i * 0.075
        s.box(MAT, (-0.03, y, 0.032), (0.04, 0.035, 0.014), color=C(40, 42, 46, 0.3), skip=("-z",))
        s.box(MAT, (0.03, y, 0.0305), (0.05, 0.022, 0.011), color=C(236, 230, 214, 0.3), skip=("-z",))
    return s


_DIGITS = {  # sieben Segmente: oben, oben links, oben rechts, Mitte, unten links, unten rechts, unten
    "1": (0, 0, 1, 0, 0, 1, 0), "2": (1, 0, 1, 1, 1, 0, 1), "3": (1, 0, 1, 1, 0, 1, 1), "4": (0, 1, 1, 1, 0, 1, 0),
    "5": (1, 1, 0, 1, 0, 1, 1), "6": (1, 1, 0, 1, 1, 1, 1), "7": (1, 0, 1, 0, 0, 1, 0), "8": (1, 1, 1, 1, 1, 1, 1),
    "9": (1, 1, 1, 1, 0, 1, 1), "0": (1, 1, 1, 0, 1, 1, 1),
}


def _number(text, plate_col):
    def build(rng):
        s = Soup()
        s.box(MAT, (0, 0.0, 0.01), (0.24, 0.19, 0.02), color=C(236, 232, 222, 0.3), skip=("-z",))
        s.box(MAT, (0, 0.0, 0.026), (0.22, 0.17, 0.012), color=plate_col, skip=("-z",))
        w, t = 0.034, 0.012
        for di, ch in enumerate(text):
            ox = (di - (len(text) - 1) / 2) * 0.075
            segs = _DIGITS[ch]
            spec = [(0, 0.055, 0.045, t), (-0.025, 0.028, t, 0.05), (0.025, 0.028, t, 0.05), (0, 0.0, 0.045, t),
                    (-0.025, -0.028, t, 0.05), (0.025, -0.028, t, 0.05), (0, -0.055, 0.045, t)]
            for on, (dx, dy, sw, sh) in zip(segs, spec):
                if on:
                    s.box(MAT, (ox + dx * 0.9, dy * 0.8, 0.036), (sw, sh * 0.8, 0.008), color=C(240, 238, 230, 0.3), skip=("-z",))
        return s
    return build


def _cellar(rng):
    s = Soup()
    z0 = PLINTH
    s.box(MAT, (0, 0.2, z0 + 0.02), (0.96, 0.46, 0.04), color=C(96, 94, 90, 0.2), skip=("-z",))
    s.box(MAT, (0, 0.2, z0 + 0.046), (0.84, 0.34, 0.012), color=C(14, 18, 24, 0.2), skip=("-z",))
    for i in range(4):
        s.box(MAT, (-0.315 + i * 0.21, 0.2, z0 + 0.06), (0.018, 0.34, 0.016), color=C(40, 42, 46, 0.2), skip=("-z",))
    return s


def _vent(rng):
    s = Soup()
    z0 = PLINTH
    s.box(MAT, (0, 0.2, z0 + 0.0125), (0.44, 0.28, 0.025), color=C(150, 150, 150, 0.2), skip=("-z",))
    for i in range(5):
        s.box(MAT, (0, 0.09 + i * 0.055, z0 + 0.03), (0.36, 0.022, 0.014), color=C(48, 50, 54, 0.2), skip=("-z",))
    return s


def _wallbox(rng):
    s = Soup()
    body = C(120, 130, 116, 0.5)
    s.box(MAT, (0, 0.45, 0.11), (0.46, 0.9, 0.22), color=body, skip=("-z",))
    s.box(MAT, (0, 0.45, 0.223), (0.36, 0.78, 0.006), color=C(100, 110, 98, 0.5), skip=("-z",))
    s.box(MAT, (0.12, 0.5, 0.232), (0.03, 0.1, 0.014), color=C(40, 42, 46, 0.5), skip=("-z",))
    s.box(MAT, (0, 0.92, 0.12), (0.5, 0.04, 0.26), color=C(92, 102, 90, 0.5), skip=("-z",))
    return s


def _poster(variant):
    def build(rng):
        s = Soup()
        bg = [C(232, 214, 120, 0.3), C(70, 110, 160, 0.3), C(214, 90, 80, 0.3)][variant]
        fg = [C(40, 40, 46, 0.3), C(240, 236, 224, 0.3), C(250, 220, 90, 0.3)][variant]
        s.box(MAT, (0, 0.0, 0.006), (0.62, 0.86, 0.012), color=bg, skip=("-z",))
        s.box(MAT, (0, 0.3, 0.016), (0.5, 0.16, 0.008), color=fg, skip=("-z",))
        s.box(MAT, (0, -0.07, 0.016), (0.34, 0.34, 0.008), color=fg, yaw=0.0, skip=("-z",))
        s.box(MAT, (0, -0.07, 0.022), (0.2, 0.2, 0.008), color=bg, skip=("-z",))
        s.box(MAT, (0, -0.33, 0.016), (0.5, 0.05, 0.008), color=fg, skip=("-z",))
        return s
    return build


def _sign(variant):
    def build(rng):
        s = Soup()
        iron = C(40, 42, 46, 0.2)
        body = [C(150, 40, 36, 0.2), C(36, 90, 60, 0.2), C(40, 66, 130, 0.2)][variant]
        sym = [C(240, 220, 130, 0.2), C(240, 236, 224, 0.2), C(240, 170, 60, 0.2)][variant]
        # Ausleger: Rohr aus der Wand, zwei Ketten, Tafel quer zur Wand (Fläche zeigt längs der Wand)
        s.tube(MAT, (0, 0.0, 0.0), (0, 0.0, 0.62), 0.016, sides=5, color=iron)
        s.tube(MAT, (0, 0.0, 0.14), (0, -0.22, 0.28), 0.010, sides=4, color=iron)
        for z in (0.26, 0.58):
            s.tube(MAT, (0, 0.0, z), (0, -0.14, z), 0.008, sides=4, color=iron)
        s.box(MAT, (0, -0.37, 0.42), (0.04, 0.4, 0.56), color=body)
        s.box(MAT, (0, -0.37, 0.42), (0.052, 0.26, 0.36), color=sym)
        s.box(MAT, (0, -0.37, 0.42), (0.064, 0.14, 0.2), color=body)
        return s
    return build


def build_models() -> list[Node]:
    rng = random.Random(5150)
    builders = {
        "board": _board, "crates_fruit": _crates_fruit, "crates_drinks": _crates_drinks, "newspaper": _newspaper,
        "trashbags": _trashbags, "cartons": _cartons, "bistro": _bistro, "flowers": _flowers, "wallbox": _wallbox, "mat": _mat,
        "bell": _bell, "number_a": _number("12", C(30, 60, 130)), "number_b": _number("7", C(30, 60, 130)),
        "number_c": _number("34", C(30, 60, 130)), "cellar": _cellar, "vent": _vent,
        "poster_a": _poster(0), "poster_b": _poster(1), "poster_c": _poster(2),
        "sign_a": _sign(0), "sign_b": _sign(1), "sign_c": _sign(2),
    }
    nodes = []
    for kind in KINDS:
        nodes.append(Node(kind, builders[kind](random.Random(rng.random())).primitives()))
    return nodes


# --- Aufstellen ------------------------------------------------------------------------------------------------------

def place(walls: list, zones, roadside, building_walls, walk, props: list, trees: list) -> tuple[list, dict]:
    """Gibt (Liste [Art, x, y_daten, Höhe, Drehung], Zählung) zurück. Ground-Teile prüfen Türzone, Gehweg, Straße, Nachbarn."""
    items: list = []
    counts: dict = {}
    taken = [(p["x"], p["y"], 0.4) for p in props if p["model"] not in ("manhole", "drain")]
    taken += [(t["x"], t["y"], 0.6) for t in trees]
    tree = STRtree([Point(x, y).buffer(r) for x, y, r in taken])

    def free_spot(x, y, r, off):
        pt = Point(x, y)
        circle = pt.buffer(r)
        if not walk.contains(pt) or roadside.intersects(circle) or building_walls.intersects(pt.buffer(max(off - 0.05, 0.05))):
            return False
        if zones.blocked(x, y, r):
            return False
        if free_width(x, y, r, roadside, building_walls) < WALK_MIN + 0.05:
            return False
        for k in tree.query(circle):
            ox, oy, orad = taken[k]
            if math.hypot(ox - x, oy - y) < r + orad:
                return False
        return True

    def put(kind, x, y, nx, ny, h=0.0, ground=True):
        yaw = math.atan2(nx, -ny)
        if not ground and kind != "mat" and zones.blocked(x, y, 0.05):
            return False
        if ground:
            _, r, off = GROUND[kind]
            if not free_spot(x, y, r, off):
                return False
            taken.append((x, y, r))
        items.append([kind, round(x, 3), round(y, 3), round(h, 3), round(yaw, 4)])
        counts[kind] = counts.get(kind, 0) + 1
        return True

    for w in walls:
        px, py = w["p"]
        qx, qy = w["q"]
        nx, ny = w["n"]
        ln = math.hypot(qx - px, qy - py)
        if ln < 2.4:
            continue
        ux, uy = (qx - px) / ln, (qy - py) / ln
        rng = random.Random(int(px * 100) * 1000003 + int(py * 100) * 7919 + int(qx * 100))

        def pos(t, off):
            return px + ux * t + nx * off, py + uy * t + ny * off

        doors = w["door"]
        door_t = doors[0] if doors else None

        def clear_of_door(t, half):
            return door_t is None or abs(t - door_t) > 0.6 + half + 0.35

        def ground_item(kind, t_lo=0.5, t_hi=None, tries=5):
            _, _, off = GROUND[kind]
            t_hi = ln - 0.5 if t_hi is None else t_hi
            half = GROUND[kind][1]
            for _ in range(tries):
                t = rng.uniform(t_lo + half, t_hi - half) if t_hi - t_lo > 2 * half else (t_lo + t_hi) / 2
                if not clear_of_door(t, half):
                    continue
                x, y = pos(t, off)
                if put(kind, x, y, nx, ny):
                    return True
            return False

        if w["shop"]:
            # Die Ladenart bestimmt die Auslage (Rückmeldung 16.12.2026: Blumenladen mit zwei Aufstellern, Juwelier mit
            # Getränkekästen). Regeln in FRONT_RULES: (Art, Wahrscheinlichkeit, Versuche).
            for item, prob, tries in FRONT_RULES[shop_type(w.get("kind"))]:
                if rng.random() < prob:
                    ground_item(item, tries=tries)
            # Ausleger-Schild an der Ecke der Front (nur an Läden: leere Schaufenster haben keins)
            if w.get("kind") is not None and rng.random() < 0.55:
                t = 0.45 if rng.random() < 0.5 else ln - 0.45
                x, y = pos(t, 0.0)
                put(rng.choice(["sign_a", "sign_b", "sign_c"]), x, y, nx, ny, h=3.0, ground=False)
        else:
            if door_t is not None:
                # Fußmatte auf der Stufe (Oberkante der Stufe 0,19 m)
                x, y = pos(door_t, 0.0)
                put("mat", x, y, nx, ny, h=0.19, ground=False)
                side = 1 if rng.random() < 0.5 else -1
                if rng.random() < 0.9:
                    x, y = pos(door_t + side * 0.88, 0.0)
                    put("bell", x, y, nx, ny, h=1.35, ground=False)
                if rng.random() < 0.7:
                    x, y = pos(door_t - side * 0.88, 0.0)
                    put(rng.choice(["number_a", "number_b", "number_c"]), x, y, nx, ny, h=1.85, ground=False)
            for t in w["windows"]:
                if rng.random() < 0.4:
                    x, y = pos(t, 0.0)
                    put("cellar", x, y, nx, ny, h=CURB, ground=False)
            if door_t is not None and rng.random() < 0.25:
                t = door_t + rng.choice([-1, 1]) * 1.5
                if 0.5 < t < ln - 0.5:
                    x, y = pos(t, 0.0)
                    put("vent", x, y, nx, ny, h=CURB + 0.1, ground=False)
            # Plakat auf einem Pfeiler zwischen zwei Fenstern
            wins = sorted(w["windows"])
            for a, b in zip(wins, wins[1:]):
                if b - a < 3.4 and rng.random() < 0.35:
                    x, y = pos((a + b) / 2, 0.0)
                    put(rng.choice(["poster_a", "poster_b", "poster_c"]), x, y, nx, ny, h=1.3, ground=False)
                    break
            if rng.random() < 0.04:                       # Auftrag 65: Säcke stehen in den Tonnen, nicht vor jedem fünften Haus
                ground_item("trashbags")
            elif rng.random() < 0.03:
                ground_item("cartons")
            if rng.random() < 0.12:
                t = 0.6 if rng.random() < 0.5 else ln - 0.6
                _, _, off = GROUND["wallbox"]
                x, y = pos(t, off)
                put("wallbox", x, y, nx, ny)
    return items, counts
