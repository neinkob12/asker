"""Echte Geometrie an den Hausfronten: Fensterrahmen mit Sims und Sturz, Schaufenster mit Schild und Markise, Türen mit
Stufe, Gauben, dazu Sockel, Gesims, Traufrinne und Attika als Leisten an den Wänden.

Die Fenster-Raster rechnen wie `shaders/facade.gdshader` (gleiche Achsbreite, gleiche Erdgeschoss- und Geschosshöhe),
damit Rahmen genau um das Glas liegen, das der Shader malt. Wiederkehrende Teile (Fenster, Türen, Gauben) sind kleine
Modelle in `assets/world/facade_kit.glb`; ihre Lage steht binär in `data/facade_instances.bin`
(je Teil sechs float32: Art, x, y, z, Drehung um Y, Breitenfaktor). Das Spiel macht daraus MultiMeshes je Zelle mit
Sichtweite. Die Leisten (Sockel, Gesims, Rinne, Attika) sind Teil der Hauskacheln.
"""
from __future__ import annotations

import math

import numpy as np

from glb import Material, Node
from meshkit import Soup

GH = 3.9     # Höhe des Erdgeschosses (wie im Shader)
FH = 3.1     # Höhe jedes weiteren Geschosses

KINDS = ["win_up_w", "win_up_d", "win_gr_w", "win_gr_d", "shop_a", "shop_b", "shop_c", "door_a", "door_b", "dormer"]
KIND = {name: i for i, name in enumerate(KINDS)}

SHOP_NAMES = [
    "Bäckerei Hellwig", "Kiosk am Eck", "Apotheke Südstadt", "Weinhaus Rheinblick", "Café Lichtblick",
    "Blumen Rosengarten", "Schuhe Kranz", "Friseur Haarscharf", "Buchhandlung Seitenweise", "Metzgerei Brandt",
    "Tabak & Zeitung", "Gemüse Fleißig", "Eiscafé Dolomiti", "Fahrräder Speiche", "Optik Klarsicht",
    "Schreibwaren Tintenfass", "Reinigung Frisch", "Uhren & Schmuck Ziffer", "Brauhaus Zum Dom", "Getränke Kaiser",
    "Teestube Jasmin", "Änderungsschneiderei Nadel", "Spielwaren Knopf", "Lotto & Post",
]


def _srgb(c):
    c = np.asarray(c, np.float32) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


FRAME_WHITE = Material("frame_w", (0.62, 0.6, 0.55, 1), roughness=0.6)
FRAME_DARK = Material("frame_d", (0.12, 0.09, 0.07, 1), roughness=0.6)
STONE = Material("sill", (0.42, 0.4, 0.38, 1), roughness=0.9)
VCOL = Material("kit", (1, 1, 1, 1), roughness=0.8)   # Farbe je Ecke (Schild, Markise, Tür)
GLASS = Material("kit_glass", (0.03, 0.04, 0.05, 1), roughness=0.3)


def _window(s: Soup, frame, hw, y0, y1, depth=0.07, fw=0.11, sill=True, lintel=True, cross=True):
    """Fensterrahmen mit Kreuz; Ursprung auf dem Geschossboden, Wand bei z = 0, +z heraus."""
    h = y1 - y0
    cy = (y0 + y1) / 2
    s.box(frame, (-hw + fw / 2, cy, depth / 2), (fw, h, depth), skip=("-z", "-y"))
    s.box(frame, (hw - fw / 2, cy, depth / 2), (fw, h, depth), skip=("-z", "-y"))
    s.box(frame, (0, y1 - fw / 2, depth / 2), (2 * hw - 2 * fw, fw, depth), skip=("-z", "+y", "+x", "-x"))
    s.box(frame, (0, y0 + fw / 2, depth / 2), (2 * hw - 2 * fw, fw, depth), skip=("-z", "-y", "+x", "-x"))
    if cross:
        s.box(frame, (0, cy, depth * 0.35), (0.05, h - 2 * fw, depth * 0.7), skip=("-z", "-y", "+y", "+x", "-x"))
        s.box(frame, (0, y0 + h * 0.62, depth * 0.35), (2 * hw - 2 * fw, 0.04, depth * 0.7),
              skip=("-z", "-y", "+y", "+x", "-x"))
    if sill:
        s.box(STONE, (0, y0 - 0.05, 0.08), (2 * hw + 0.2, 0.1, 0.16), skip=("-z",))
    if lintel:
        s.box(STONE, (0, y1 + 0.06, 0.04), (2 * hw + 0.16, 0.12, 0.08), skip=("-z", "-y"))


def _kit_nodes() -> list:
    """Die kleinen Modelle als GLB-Knoten; Name = Art."""
    nodes = []

    def add(name, soup):
        nodes.append(Node(name, soup.primitives()))

    for v, fr in (("w", FRAME_WHITE), ("d", FRAME_DARK)):
        s = Soup()
        _window(s, fr, 0.62, 0.85, 2.4)
        add(f"win_up_{v}", s)
        s = Soup()
        _window(s, fr, 0.55, 1.1, 2.55)
        add(f"win_gr_{v}", s)

    # Schaufenster: Breite 2 m (wird in x skaliert), Brüstung, Rahmen, Schild und Markise mit Farbe je Art
    palette = [((0.04, 0.12, 0.08), (0.45, 0.14, 0.12)), ((0.2, 0.04, 0.04), (0.14, 0.2, 0.34)),
               ((0.05, 0.07, 0.16), (0.7, 0.62, 0.4))]
    for v, (sign_c, awn_c) in zip("abc", palette):
        s = Soup()
        hw = 1.0
        _window(s, FRAME_DARK, hw, 0.35, 2.62, depth=0.08, fw=0.09, sill=False, lintel=False, cross=False)
        s.box(FRAME_DARK, (0, 0.5, 0.06), (2 * hw - 0.1, 0.3, 0.12), skip=("-z",))      # Brüstung
        s.box(FRAME_DARK, (0, 1.6, 0.03), (0.05, 2.0, 0.06), skip=("-z",))              # Pfosten in der Mitte
        sc = np.array([*sign_c, 1.0], np.float32)
        s.box(VCOL, (0, 3.37, 0.1), (2.0 + 0.1, 0.5, 0.2), color=sc, skip=("-z",))     # Schild
        ac = np.array([*awn_c, 1.0], np.float32)
        light = np.array([0.78, 0.74, 0.64, 1.0], np.float32)
        # Markise: schräg von der Wand (y 3.05) nach vorn (y 2.62, z 0.95), gestreift in vier Bahnen
        n = 5
        for k in range(n):
            x0, x1 = -hw + 2 * hw * k / n, -hw + 2 * hw * (k + 1) / n
            col = ac if k % 2 == 0 else light
            s.quad(VCOL, (x0, 3.05, 0.2), (x0, 2.66, 0.95), (x1, 2.66, 0.95), (x1, 3.05, 0.2), color=col)
        s.quad(VCOL, (-hw, 2.66, 0.95), (-hw, 2.6, 0.95), (hw, 2.6, 0.95), (hw, 2.66, 0.95), color=ac)
        add(f"shop_{v}", s)

    # Türen: 1,1 m breit, Rahmen, Blatt zurückgesetzt, Stufe und Oberlicht
    for v, leaf in (("a", (0.14, 0.2, 0.16)), ("b", (0.3, 0.1, 0.08))):
        s = Soup()
        _window(s, FRAME_WHITE, 0.55, 0.0, 2.3, depth=0.1, fw=0.1, sill=False, lintel=True, cross=False)
        lc = np.array([*leaf, 1.0], np.float32)
        s.box(VCOL, (0, 1.1, 0.03), (1.0, 2.2, 0.06), color=lc, skip=("-z",))
        s.box(GLASS, (0, 1.8, 0.07), (0.5, 0.7, 0.02), skip=("-z",))
        s.box(STONE, (0, 0.095, 0.35), (1.5, 0.19, 0.6), skip=("-z",))     # Stufe: Oberkante 5 cm über dem Gehweg (0,14 m)
        s.box(FRAME_DARK, (0.38, 1.0, 0.1), (0.04, 0.14, 0.04), skip=("-z",))           # Klinke
        add(f"door_{v}", s)

    # Gaube: Ursprung vorn unten auf der Dachfläche, +z = nach vorn (zur Traufe), Körper reicht in den Dachraum
    s = Soup()
    hw, hh, dp = 0.7, 1.45, 1.3
    cheek = np.array([*_srgb((200, 196, 188)), 1.0], np.float32)
    s.box(VCOL, (0, hh / 2, -dp / 2), (2 * hw, hh, dp), color=cheek, skip=("-y", "+z"))
    # Front mit Fensteröffnung: vier Streifen um das Fenster
    fx, fy0, fy1 = 0.38, 0.28, 1.2
    for a, b, c, d in (((-hw, 0, 0), (-fx, 0, 0), (-fx, hh, 0), (-hw, hh, 0)),
                       ((fx, 0, 0), (hw, 0, 0), (hw, hh, 0), (fx, hh, 0)),
                       ((-fx, 0, 0), (fx, 0, 0), (fx, fy0, 0), (-fx, fy0, 0)),
                       ((-fx, fy1, 0), (fx, fy1, 0), (fx, hh, 0), (-fx, hh, 0))):
        s.quad(VCOL, a, b, c, d, color=cheek)
    s.quad(GLASS, (-fx, fy0, -0.03), (fx, fy0, -0.03), (fx, fy1, -0.03), (-fx, fy1, -0.03))
    s.box(FRAME_WHITE, (0, (fy0 + fy1) / 2, 0.02), (2 * fx + 0.1, fy1 - fy0 + 0.1, 0.05), skip=("-z", "+z"))
    s.quad(GLASS, (-fx, fy0, 0.026), (fx, fy0, 0.026), (fx, fy1, 0.026), (-fx, fy1, 0.026))
    # Satteldächlein (zwei Flächen, Dreieck vorn)
    roof = np.array([*_srgb((78, 74, 76)), 1.0], np.float32)
    ov = 0.18
    ridge_y = hh + 0.55
    s.quad(VCOL, (-hw - ov, hh, ov), (0, ridge_y, ov), (0, ridge_y, -dp), (-hw - ov, hh, -dp), color=roof)
    s.quad(VCOL, (0, ridge_y, ov), (hw + ov, hh, ov), (hw + ov, hh, -dp), (0, ridge_y, -dp), color=roof)
    s.tri_list(VCOL, [[(-hw, hh, 0), (hw, hh, 0), (0, ridge_y, 0)]], cheek)
    add("dormer", s)
    return nodes


def write_kit(writer_cls, path) -> None:
    writer_cls().write(path, _kit_nodes(), separate=True)


def layout(seed: float, wlen: float, eave: float):
    """Achsen einer Wand wie im Shader: (Achsbreite, Anzahl, Rand, Laden?, Geschossreihen)."""
    s32 = np.float32(seed)
    bay = 2.05 + math.floor(float(s32 * np.float32(3.0))) * 0.4
    usable = max(wlen - 1.5, 0.0)
    nb = int(usable // bay)
    off = (wlen - nb * bay) * 0.5
    frac = float(np.float32(s32 * np.float32(13.7)) % np.float32(1.0))
    shop = frac > 0.5 and wlen > 6.5 and eave > 3.95
    rows = []
    r = 0
    while GH + r * FH + 2.5 < eave:
        rows.append(r)
        r += 1
    return bay, nb, off, shop, rows


def wall_instances(p, q, ln, out_g, seed, eave, house_variant, kiosk=False):
    """Fenster, Schaufenster und Türen einer Wand. p, q in Daten-Koordinaten, out_g = Richtung heraus in Godot (x, z)."""
    bay, nb, off, shop, rows = layout(seed, ln, eave)
    if kiosk:
        shop, rows = False, []
    ux, uy = (q[0] - p[0]) / ln, (q[1] - p[1]) / ln       # Wandrichtung (Daten)
    yaw = math.atan2(out_g[0], out_g[1])
    out = []
    door_bay = nb // 2 if (not shop and nb >= 1 and ln >= 4.0) else -1
    if kiosk:
        door_bay, nb = 0, 1
        off = ln / 2 - bay / 2
    for bi in range(nb):
        t = off + (bi + 0.5) * bay
        x, y = p[0] + ux * t, p[1] + uy * t
        gx, gz = x, -y
        if shop:
            kind = KIND["shop_a"] + house_variant % 3
            out.append((kind, gx, 0.0, gz, yaw, (bay - 0.44) / 2.0))
        elif bi == door_bay:
            out.append((KIND["door_a"] + house_variant % 2, gx, 0.0, gz, yaw, 1.0))
        elif not kiosk:
            out.append((KIND["win_gr_w"] + (house_variant % 2), gx, 0.0, gz, yaw, 1.0))
        for r in rows:
            out.append((KIND["win_up_w"] + (house_variant % 2), gx, GH + r * FH, gz, yaw, 1.0))
    return out, shop


def trim_boxes(bucket_add, p, q, ln, out_g, eave, wall_rgb, gabled_parallel, flat):
    """Sockel, Gesims, Rinne, Attika als Quader entlang der Wand. bucket_add(soup-Quader) bekommt Positionen."""
    yaw = math.atan2(q[1] - p[1], q[0] - p[0])
    mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
    ox, oz = out_g
    boxes = []

    def put(depth, y0, y1, color, inset=False):
        sign = -1.0 if inset else 1.0
        cx = mid[0] + ox * depth / 2 * sign
        cz = -mid[1] + oz * depth / 2 * sign
        boxes.append(((cx, (y0 + y1) / 2, cz), (ln + (0.0 if inset else 0.1), y1 - y0, depth), yaw, color))

    plinth = np.array([*(wall_rgb * 0.45), 1.0], np.float32)
    light = np.array([*np.clip(wall_rgb * 1.12, 0, 1), 1.0], np.float32)
    put(0.06, 0.0, 0.6, plinth)
    if flat:
        put(0.3, eave - 0.3, eave + 0.1, light)
        put(0.25, eave + 0.3, eave + 0.85, light * np.array([0.92, 0.92, 0.92, 1], np.float32), inset=True)
    elif gabled_parallel:
        put(0.3, eave - 0.3, eave + 0.08, light)
        put(0.14, eave - 0.04, eave + 0.12, np.array([0.1, 0.1, 0.11, 1.0], np.float32))
    return boxes
