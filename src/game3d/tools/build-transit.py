#!/usr/bin/env python3
"""Stadtbahn und Busse für das 3D-Labor, modelliert in Blender (bpy), Ausgabe `world/data/transit.json`.

Vorbild ist die Kölner Niederflur-Stadtbahn (Bauart K4500, dreiteilig, rund 28,5 m lang, 2,65 m breit; Form und Farben aus
dem Gedächtnis, Stand und Belege in `docs/recherche/kvb-chlodwigplatz.md`) und der Kölner Linienbus (Solo 12 m,
Gelenkbus 18 m, Niederflur). **Kein Logo, kein Schriftzug, kein Wappen, keine Herstellernamen**: nur Form, Farben,
Liniennummern und Ziele (die Zielanzeigen legt der Browser als Flächen auf die Modelle, hier steht nur ihr Ort).

Modelle (je Stufe "near" und "far"):
  tram_cab   Kopfteil mit Führerstand (Nase bei +X, Gelenk bei -X), 9,4 m, mit Drehgestell, Frontscheibe, Lichtern, Kupplung
  tram_mid   Mittelteil, 8,6 m, mit Drehgestell und Stromabnehmer, Gelenke an beiden Enden
  tram_door  ein Türflügel (eigene Instanz, damit die Tür aufgehen kann)
  bus_solo, bus_front, bus_rear, bus_door   Busse (Gelenkbus = front + Balg + rear)

Aufbau der Hülle: Querschnitts-Loft aus Reihen (Höhe, halbe Breite) entlang X. **Fenster, Türen und Radausschnitte sind echte
Öffnungen** (die Flächen fehlen), die Hülle bekommt per Solidify eine Wandstärke, dahinter liegt der Innenraum mit Sitzen,
Haltestangen und Deckenlicht. Die Front ist eine geneigte, ebene Platte mit abgerundeter Kante (Viertelellipsen zwischen
Hülle und Platte); Scheibe, Rahmen, Lichter liegen mit mindestens 8 mm Abstand auf der Platte (kein gleiches Blech).
Material und Gestalt sind fest, neu erzeugen ergibt dasselbe.

Aufruf (Blender als Python-Paket, `pip install bpy`, Python 3.13):
  python3 src/game3d/tools/build-transit.py            alles, schreibt transit.json und transit.blend
  python3 src/game3d/tools/build-transit.py tram_cab   nur dieses Modell (Zwischenstand nach /tmp/transit-partial.json)
  python3 src/game3d/tools/build-transit.py tram_cab --write  nur dieses Modell, in transit.json eingetragen
"""

import importlib.util
import json
import math
import random
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location("build_vehicles", Path(__file__).with_name("build-vehicles.py"))
bv = importlib.util.module_from_spec(_spec)
sys.modules["build_vehicles"] = bv
_spec.loader.exec_module(bv)

bpy = bv.bpy
bmesh = bv.bmesh
from mathutils import Matrix, Vector  # noqa: E402

Asm = bv.Asm
rbox = bv.rbox
tube = bv.tube
sphere = bv.sphere
lathe = bv.lathe
merge_into = bv.merge_into
new_bm = bv.new_bm
xf_verts = bv.xf_verts


def to_scene(v):
    """Blender (x vorn, y links, z oben) -> Szene (x vorn, y oben, z = -y)."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


ROOT = Path(__file__).resolve().parents[1]
OUT_TRANSIT = ROOT / "world" / "data" / "transit.json"
OUT_BLEND = Path(__file__).resolve().parent / "transit.blend"

RED = 0xD6171F  # Verkehrsrot
WHITE = 0xEEEEE8
ROOF = 0xA9ADB1
DARK = 0x16181B
CHARCOAL = 0x25282C
GREY = 0x8D9196
AMBER_OFF = 0x08090A

# ------------------------------------------------------------------------------------------------ Kleine Helfer


def ebox(x0, x1, y0, y1, z0, z1, radius=0.01, segs=1, rot=None):
    """Quader aus Grenzen (Blender-Koordinaten)."""
    return rbox(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), radius, segs, rot)


def poly(points, flip=False):
    """Ebenes Vieleck aus Punkten (gegen den Uhrzeigersinn von der Außenseite gesehen = Normale nach außen)."""
    bm = new_bm()
    verts = [bm.verts.new(p) for p in (points[::-1] if flip else points)]
    bm.faces.new(verts)
    return bm


def lerp(a, b, t):
    return a + (b - a) * t


def lerp3(a, b, t):
    return tuple(lerp(a[i], b[i], t) for i in range(3))


def loop_sleeve(stations, outline, flip=False):
    """Röhre aus Ringen: stations = Liste (x, Skalierung), outline = Liste (y, z) um den Umfang (geschlossen)."""
    bm = new_bm()
    rings = []
    cz = sum(p[1] for p in outline) / len(outline)
    for x, s in stations:
        rings.append([bm.verts.new((x, p[0] * s, cz + (p[1] - cz) * s)) for p in outline])
    n = len(outline)
    for i in range(len(rings) - 1):
        for j in range(n):
            k = (j + 1) % n
            quad = (rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k])
            bm.faces.new(quad[::-1] if flip else quad)
    return bm


def rounded_outline(hw, z0, z1, r, steps=3):
    """Rechteck mit runden Ecken im Querschnitt (y, z), gegen den Uhrzeigersinn (von +X gesehen: y nach links, z nach oben)."""
    pts = []
    corners = [(hw - r, z0 + r, -90), (hw - r, z1 - r, 0), (-hw + r, z1 - r, 90), (-hw + r, z0 + r, 180)]
    for cy, cz, a0 in corners:
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((cy + r * math.cos(a), cz + r * math.sin(a)))
    return pts


def solidify(bm_surface, S, thickness=0.05):
    """Wandstärke nach innen; Rand und Öffnungsränder dunkel (`rim`), Innenseite `lining`."""
    mesh = bpy.data.meshes.new("shell")
    bm_surface.to_mesh(mesh)
    # Ohne Material-Plätze kappt Blender die Materialnummern beim Auswerten auf 0.
    dummy = bpy.data.materials.new("dummy")
    for _ in range(60):
        mesh.materials.append(dummy)
    obj = bpy.data.objects.new("shell", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("solid", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = -1.0
    mod.material_offset = 20
    mod.material_offset_rim = 40
    mod.use_rim = True
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    bpy.data.materials.remove(dummy)
    shell = new_bm()
    shell.from_mesh(out)
    bpy.data.meshes.remove(out)
    for f in shell.faces:
        if f.material_index >= 40:
            f.material_index = S["rim"]
        elif f.material_index >= 20:
            f.material_index = S["lining"]
    return shell


def wheel(center, radius, near, flange=True):
    """Spurkranzrad um die Y-Achse, Mitte bei center (Blender), Radunterkante = center.z - radius."""
    segs = 20 if near else 8
    prof = [(0.0, 0.07), (radius * 0.9, 0.07), (radius, 0.05), (radius, -0.05), (radius + (0.02 if flange else 0), -0.06),
            (radius * 0.9, -0.06), (0.0, -0.06)]
    if not near:
        prof = [(0.0, 0.07), (radius, 0.05), (radius, -0.05), (0.0, -0.06)]
    w = lathe(prof, segs)
    xf_verts(w, Matrix.Translation(center))
    return w


# ------------------------------------------------------------------------------------------------ Stadtbahn
# Zwei Bauarten nach Fotos des Spielers (Beschreibung in docs/recherche/kvb-chlodwigplatz.md):
#   nf  Niederflur (Boden 0,46 m), dreiteilig 28,5 m: roter, rundlicher Kopf mit sehr hoher Frontscheibe, weiße Mitte
#   hf  Hochflur (Boden 1,00 m), zweiteilig 28,5 m: roter, nach hinten geneigter Kopf mit schwarzem Band unter der Scheibe,
#       weißer Kasten mit einzelnen großen Fenstern, hellgrauer Schweller, Faltenbalg in der Mitte
# Die Rot-Weiß-Kante ist eine schräge Ebene im Hüllnetz (bisect), keine Kante zwischen Bändern.

# Niederflur: Querschnitt von unten nach oben (Höhe, halbe Breite). Schienenoberkante = 0.
NF_ROWS = [
    (0.34, 1.17),
    (0.40, 1.30),
    (0.50, 1.325),
    (0.72, 1.325),
    (1.00, 1.325),
    (1.12, 1.325),
    (2.22, 1.32),
    (2.36, 1.29),
    (2.64, 1.21),
    (2.90, 1.07),
    (3.07, 0.85),
    (3.17, 0.52),
    (3.21, 0.0),
]
NF_BANDS = ["sill", "sill", "white", "white", "white", "win", "white", "white", "white", "white", "roof", "roof"]
# Front: Schürze fast senkrecht und gewölbt, Scheibe von 1,25 bis 2,9 m geneigt, Dachkuppe
NF_PLATE = [
    (0.46, 0.84, 4.50),
    (0.55, 0.95, 4.64),
    (0.66, 1.03, 4.73),
    (0.92, 1.07, 4.77),
    (1.10, 1.07, 4.74),
    (1.24, 1.06, 4.66),
    (2.55, 0.97, 4.06),
    (2.72, 0.94, 3.96),
    (2.90, 0.89, 3.84),
    (3.00, 0.80, 3.74),
    (3.08, 0.66, 3.66),
    (3.14, 0.40, 3.60),
    (3.17, 0.0, 3.57),
]
NF_NOSE_X = 3.05
NF_FLOOR = 0.46

# Hochflur: Boden 1,00 m, Fensterband 1,50 bis 2,60 m, Schweller bis 0,78 m
HF_ROWS = [
    (0.50, 1.15),
    (0.62, 1.29),
    (0.78, 1.325),
    (1.00, 1.325),
    (1.50, 1.325),
    (2.60, 1.32),
    (2.78, 1.29),
    (3.00, 1.21),
    (3.22, 1.07),
    (3.38, 0.85),
    (3.48, 0.52),
    (3.52, 0.0),
]
HF_BANDS = ["sill", "sill", "white", "white", "win", "white", "white", "white", "roof", "roof", "roof"]
HF_PLATE = [
    (0.55, 0.88, 6.72),
    (0.66, 1.00, 6.90),
    (0.80, 1.09, 6.99),
    (1.05, 1.12, 7.00),
    (1.40, 1.12, 6.95),
    (1.80, 1.10, 6.82),
    (2.90, 1.02, 6.32),
    (3.15, 0.98, 6.14),
    (3.34, 0.90, 5.97),
    (3.44, 0.76, 5.86),
    (3.50, 0.50, 5.78),
    (3.52, 0.0, 5.72),
]
HF_NOSE_X = 4.95
HF_FLOOR = 1.00

RED_TRAM = 0xD8232A  # verkehrsrot, leicht orangestichig
WHITE_TRAM = 0xF0EEE8
SILL_DARK = 0x4B4F54
SILL_LIGHT = 0xB6B9BC
CAB_LEN = {"nf": 9.4, "hf": 13.975}
MID_LEN = 8.6


def nf_edge(z):
    """Rot-Weiß-Kante des Niederflurkopfes: x der Kante in Höhe z (schräg, unten weiter nach hinten)."""
    return 1.55 - 0.16 * (z - 0.5)


def hf_edge(z):
    """Rot-Weiß-Kante des Hochflurkopfes: schräg nach hinten unten (hinter der Führerstandstür)."""
    return 2.65 - 0.55 * (z - 0.5)


def _tram_spec(kind, role):
    """Aufbau eines Wagenteils. kind 'nf' | 'hf', role 'cab' | 'mid'."""
    if kind == "nf":
        base = dict(rows=NF_ROWS, bands=NF_BANDS, win=5, door=(2, 3, 4, 5), notch=(0, 1, 2), floor=NF_FLOOR, door_w=1.3,
                    pillar="dark", door_far="red", edge=nf_edge, roof_z=3.21)
        if role == "cab":
            half = CAB_LEN["nf"] / 2
            spec = dict(base, x0=-half, x1=half, cab=True, main=(-half, NF_NOSE_X),
                        windows_list=[(-4.4, -3.39), (-3.26, -2.25), (-2.12, -1.11), (0.5, 1.45), (1.58, 2.6)],
                        door_x=[-0.3], bogies=[2.3], glass=[], bellows=[-1],
                        front=dict(plate=NF_PLATE, nose=NF_NOSE_X), cab_wall=2.8)
        else:
            half = MID_LEN / 2
            spec = dict(base, x0=-half, x1=half, cab=False, main=(-half, half),
                        windows_list=[(-4.05, -3.08), (-1.52, -0.07), (0.07, 1.52), (3.08, 4.05)],
                        door_x=[-2.3, 2.3], bogies=[0.0], glass=[], bellows=[-1, 1], cab_wall=None)
    else:
        base = dict(rows=HF_ROWS, bands=HF_BANDS, win=4, door=(2, 3, 4), notch=(0, 1), floor=HF_FLOOR, door_w=1.3,
                    pillar="white", door_far="white", edge=hf_edge, roof_z=3.52)
        half = CAB_LEN["hf"] / 2
        doors = [-4.5, -0.1]
        blocked = door_spans(doors, 1.3)
        wins = auto_windows(-half + 0.2, 3.1, blocked, width=1.5, pillar=0.42, margin=0.2)
        spec = dict(base, x0=-half, x1=half, cab=True, main=(-half, HF_NOSE_X), windows_list=wins,
                    door_x=doors, bogies=[-5.7, 4.1], glass=[(3.45, 4.85)], bellows=[-1],
                    front=dict(plate=HF_PLATE, nose=HF_NOSE_X), cab_wall=3.25)
    spec["windows"] = dict(right=spec["windows_list"], left=spec["windows_list"])
    spec["doors"] = dict(right=spec["door_x"], left=spec["door_x"])
    spec["notches"] = [(b - 1.2, b + 1.2) for b in spec["bogies"]]
    return spec


TRAM_MODELS = {
    # Name: (Bauart, Teil, Stromabnehmer)
    "tram_nf_cab": ("nf", "cab", False),
    "tram_nf_mid": ("nf", "mid", True),
    "tram_hf_cab": ("hf", "cab", True),
    "tram_hf_cabb": ("hf", "cab", False),
}
TRAM_DOOR_W = 1.3
TRAM_SECTION_LENGTH = {"tram_nf_cab": 9.4, "tram_nf_mid": 8.6, "tram_hf_cab": 13.975, "tram_hf_cabb": 13.975}
BELLOWS_HALF = 0.275
PASSENGER_COLORS = [0x2B3544, 0x4A3A33, 0x5C2F2F, 0x2F4A3C, 0x6B6F76, 0x1D1F23, 0xA9824F, 0x3B2F5C]
SKIN_COLORS = [0xC99872, 0xE0B48F, 0x8A5A3C, 0xA97B58, 0x5E3B26]
SEAT_RED = 0xB5202B


def in_any(x, spans):
    return any(a - 1e-6 <= x <= b + 1e-6 for a, b in spans)


def door_spans(centers, width):
    return [(d - width / 2, d + width / 2) for d in centers]


def auto_windows(x0, x1, blocked, width=1.0, pillar=0.11, margin=0.1, minimum=0.45):
    """Fensterbänder zwischen x0 und x1, ohne die gesperrten Strecken (Türen); gleich breit, durch Pfosten getrennt."""
    gaps = []
    cursor = x0
    for a, b in sorted(blocked):
        if a - margin > cursor:
            gaps.append((cursor, a - margin))
        cursor = max(cursor, b + margin)
    if x1 > cursor:
        gaps.append((cursor, x1))
    out = []
    for a, b in gaps:
        if b - a < minimum:
            continue
        n = max(1, int(round((b - a + pillar) / (width + pillar))))
        w = (b - a - (n - 1) * pillar) / n
        for i in range(n):
            out.append((a + i * (w + pillar), a + i * (w + pillar) + w))
    return out


def windows_of(spec, side, near):
    """Fensterbänder einer Seite; die ferne Stufe malt ein durchgehendes Band (die Pfosten sähe dort niemand)."""
    wins = spec["windows"][side]
    if near or not wins:
        return wins
    return [(min(a for a, _ in wins), max(b for _, b in wins))]


def hull_stations(spec, near):
    """X-Orte der Ringe im geraden Teil: Anfang, Kanten aller Öffnungen, Zwischenringe."""
    x0, x1 = spec["main"]
    marks = {x0, x1}
    for side in ("right", "left"):
        for a, b in windows_of(spec, side, near):
            marks.update((a, b))
        for a, b in door_spans(spec["doors"][side], spec["door_w"]):
            marks.update((a, b))
    for a, b in spec.get("glass", []):
        marks.update((a, b))
    for a, b in spec["notches"]:
        marks.update((a, b))
    xs = sorted(m for m in marks if x0 - 1e-6 <= m <= x1 + 1e-6)
    out = [xs[0]]
    gap = 1.4 if near else 3.0
    for x in xs[1:]:
        a = out[-1]
        n = max(1, int(math.ceil((x - a) / gap)))
        for k in range(1, n + 1):
            out.append(a + (x - a) * k / n)
    return out


def build_hull(spec, near, S):
    """Hülle als offene Fläche (Querschnitts-Loft) mit echten Öffnungen und, wo es Platten gibt, abgerundeter Nase.

    spec: rows (Höhe, halbe Breite), bands (Farbe je Band), win/door/notch (Bänder der Öffnungen), main (x0, x1 des geraden
    Teils), windows/doors je Seite (right = -Y), notches, glass, front/rear = dict(plate=[(Höhe, halbe Breite, x)], nose=x).
    """
    rows = spec["rows"]
    n = len(rows)
    P = 2 * n

    def main_pt(p):
        if p < n - 1:
            z, hw = rows[p]
            return (-hw, z)
        if p == n - 1:
            return (0.0, rows[-1][0])
        if p < 2 * n - 1:
            z, hw = rows[2 * n - 2 - p]
            return (hw, z)
        return (0.0, rows[0][0])

    def plate_pt(plate, direction, p):
        if p < n - 1:
            z, hw, x = plate[p]
            return (x, -hw, z)
        if p == n - 1:
            z, hw, x = plate[-1]
            return (x, 0.0, z)
        if p < 2 * n - 1:
            z, hw, x = plate[2 * n - 2 - p]
            return (x, hw, z)
        z, hw, x = plate[0]
        return (x + direction * 0.03, 0.0, z - 0.04)

    bm = new_bm()
    rings = []  # (x oder None, Ring)

    def end_rings(end, direction):
        out = []
        steps = 6 if near else 2
        for i in range(steps - 1, -1, -1):
            a = math.pi / 2 * i / steps
            ring = []
            for p in range(P):
                px, py, pz = plate_pt(end["plate"], direction, p)
                my, mz = main_pt(p)
                ring.append(
                    bm.verts.new((px + (end["nose"] - px) * (1 - math.cos(a)), py + (my - py) * math.sin(a), pz + (mz - pz) * math.sin(a)))
                )
            out.append((None, ring))
        return out

    if "rear" in spec:
        rings.extend(end_rings(spec["rear"], -1)[::-1])
    for x in hull_stations(spec, near):
        rings.append((x, [bm.verts.new((x, *main_pt(p))) for p in range(P)]))
    if "front" in spec:
        rings.extend(end_rings(spec["front"], 1))

    def band_of(p):
        if p < n - 1:
            return p
        if p == n - 1:
            return n - 2
        if p < 2 * n - 2:
            return 2 * n - 3 - p
        return -1

    notches = spec["notches"]
    win_b, door_b, notch_b = spec["win"], spec["door"], spec["notch"]

    def material(xmid, band, p, in_nose):
        if band < 0:
            return "dark"
        kind = spec["bands"][band]
        if in_nose:
            if kind == "win":
                return "glass" if spec.get("nose_glass") else "white"
            return kind
        side = "right" if p < n - 1 else "left"
        holes_win = windows_of(spec, side, near)
        holes_door = door_spans(spec["doors"][side], spec["door_w"])
        if band == win_b:
            if in_any(xmid, holes_win) or in_any(xmid, holes_door):
                return None if near else "win"
            if in_any(xmid, spec.get("glass", [])):
                return "glass"
            return spec.get("pillar", "dark")
        if band in door_b and in_any(xmid, holes_door):
            return None if near else spec.get("door_far", "red")
        if band in notch_b and in_any(xmid, notches):
            return None if near else "dark"
        return kind

    for i in range(len(rings) - 1):
        in_nose = rings[i][0] is None or rings[i + 1][0] is None
        xmid = None if in_nose else (rings[i][0] + rings[i + 1][0]) / 2
        for p in range(P):
            q = (p + 1) % P
            band = band_of(p)
            mat = material(xmid, band, p, in_nose)
            if mat is None:
                continue
            f = bm.faces.new((rings[i][1][p], rings[i + 1][1][p], rings[i + 1][1][q], rings[i][1][q]))
            f.material_index = S[mat]

    def cap(end, ring, front):
        for b in range(n - 2):
            r0, r1 = ring[b], ring[b + 1]
            l0, l1 = ring[2 * n - 2 - b], ring[2 * n - 3 - b]
            quad = (r0, l0, l1, r1) if front else (r0, r1, l1, l0)
            f = bm.faces.new(quad)
            kind = spec["bands"][b]
            f.material_index = S["white" if kind == "win" else kind]
        r, c, l = ring[n - 2], ring[n - 1], ring[n]
        f = bm.faces.new((r, l, c) if front else (r, c, l))
        f.material_index = S["roof"]
        f = bm.faces.new((ring[0], ring[2 * n - 1], ring[2 * n - 2]) if front else (ring[0], ring[2 * n - 2], ring[2 * n - 1]))
        f.material_index = S["dark"]

    if "front" in spec:
        cap(spec["front"], rings[-1][1], True)
    if "rear" in spec:
        cap(spec["rear"], rings[0][1], False)
    if "edge_line" in spec:
        paint_red_zone(bm, spec, S)
    bm.normal_update()
    return bm


def paint_red_zone(bm, spec, S):
    """Schneidet das Hüllnetz an der schrägen Rot-Weiß-Kante (x = a + b z) und färbt alles davor rot (Fenster bleiben)."""
    a, b = spec["edge_line"]
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(a, 0.0, 0.0), plane_no=(1.0, 0.0, -b))
    repaint = {S["white"], S["roof"], S["sill"], S["dark_light"]} if "dark_light" in S else {S["white"], S["roof"], S["sill"]}
    for f in bm.faces:
        if f.material_index not in repaint:
            continue
        c = f.calc_center_median()
        if c.x > a + b * c.z:
            f.material_index = S["red"]


def plate_point(y, z, lift=0.0, plate=None, rear=False):
    """Punkt (Blender) auf der Frontplatte bei Breite y, Höhe z, um lift nach außen versetzt (Normale des Bandes)."""
    plate = plate or TRAM_PLATE
    for b in range(len(plate) - 1):
        z0, _, x0 = plate[b]
        z1, _, x1 = plate[b + 1]
        if z0 <= z <= z1 + 1e-9:
            t = (z - z0) / (z1 - z0)
            x = lerp(x0, x1, t)
            nx, nz = z1 - z0, -(x1 - x0)
            if rear:
                nx, nz = -nx, -nz
            length = math.hypot(nx, nz)
            return (x + nx / length * lift, y, z + nz / length * lift), (nx / length, 0.0, nz / length)
    raise ValueError(z)


def plate_poly(pts, lift, plate=None, rear=False):
    """Vieleck auf der Platte aus (y, z) im Gegenuhrzeigersinn von außen gesehen (vorn: von +X), versetzt um lift."""
    out = [plate_point(y, z, lift, plate, rear)[0] for y, z in pts]
    return poly(out, rear)


def plate_sign(y, z, w, h, lift, plate=None):
    p, n = plate_point(y, z, lift, plate)
    return {"id": "front", "p": to_scene(p), "n": to_scene(n), "w": w, "h": h}


def bellows(xe, direction, near, hw=1.24, z0=0.60, z1=3.02, length=BELLOWS_HALF):
    """Faltenbalg-Hälfte am Ende eines Wagenteils (außen und innen, damit man ihn auch von innen sieht)."""
    ribs = 4 if near else 1
    base = rounded_outline(hw, z0, z1, 0.30, 2 if near else 1)
    stations = []
    for k in range(ribs * 2 + 1):
        t = k / (ribs * 2)
        stations.append((xe + direction * length * t, 1.0 if k % 2 == 0 else 0.955))
    bm = loop_sleeve(stations, base, flip=direction < 0)
    inner = loop_sleeve([(x, s - 0.04) for x, s in stations], base, flip=direction > 0)
    merge_into(bm, inner)
    return bm


def tram_layout(spec, seed):
    """Sitzgruppen, Fahrgäste, Hindernisse und Sitzplätze eines Wagenteils (reine Rechnung, gleich für beide Stufen).

    Sitze stehen in Zonen zwischen den Türen: Gruppen aus zwei gegenüberliegenden Doppelsitzen (Vierer), der Rest eine
    Reihe in Fahrtrichtung. Der Mittelgang bleibt 0,7 m breit, am Gelenk bleibt der Durchgang frei.
    """
    rnd = random.Random(seed)
    lo = spec["x0"] + 0.55
    hi = (spec["cab_wall"] - 0.45) if spec["cab_wall"] is not None else spec["x1"] - 0.55
    cuts = sorted((d - spec["door_w"] / 2 - 0.3, d + spec["door_w"] / 2 + 0.3) for d in spec["door_x"])
    zones = []
    cursor = lo
    for a, b in cuts:
        if a > cursor + 0.6:
            zones.append((cursor, min(a, hi)))
        cursor = max(cursor, b)
    if hi > cursor + 0.6:
        zones.append((cursor, hi))
    units = []  # (xc, dir)
    for a, b in zones:
        length = b - a
        n = int(length // 1.79)
        x = a
        for _ in range(n):
            units.append((x + 0.30, 1))
            units.append((x + 0.30 + 1.19, -1))
            x += 1.79
        if b - x >= 0.62:
            units.append((x + 0.30, 1 if len(units) % 2 == 0 else -1))
    seats, solids, units_out = [], [], []
    for xc, d in units:
        for side in (1, -1):
            xa, xb = (xc - 0.30, xc + 0.22) if d > 0 else (xc - 0.22, xc + 0.30)
            solids.append([round(xa, 3), round(xb, 3), round(min(side * 0.33, side * 1.27), 3), round(max(side * 0.33, side * 1.27), 3)])
            units_out.append((xc, d, side))
            for off in (0.55, 0.99):
                taken = rnd.random() < 0.42
                seats.append(dict(x=round(xc, 3), y=round(side * off, 3), dir=d, taken=taken))
    return dict(zones=zones, units=units_out, seats=seats, solids=solids)


def tram_interior(asm, spec, near, seed, layout):
    rnd = random.Random(seed + 101)
    F = spec["floor"]
    x0 = spec["x0"] + 0.05
    x1 = spec["x1"] - 0.05
    cw = spec["cab_wall"]
    hw = 1.27
    cz = F + (2.30 if F < 0.8 else 2.30)
    ceil_hw = 1.14 if F < 0.8 else 0.97
    floor_end = (cw if cw is not None else x1)
    asm.add(ebox(x0, floor_end + (0.9 if cw is not None else 0), -hw, hw, F - 0.06, F, 0.005), "interior", 0x4A4E54)
    # Decke mit zwei Leuchtbändern, Seitenwände hell
    asm.add(ebox(x0, x1 if cw is None else cw, -ceil_hw, ceil_hw, cz, cz + 0.04, 0.004), "interior", 0xE6E7E4)
    top_x = x1 if cw is None else cw
    for sy in (0.40, -0.40):
        asm.add(ebox(x0 + 0.3, top_x - 0.3, sy - 0.08, sy + 0.08, cz - 0.012, cz, 0.003), "window_lit", 0xFFF1CC)
    if cw is not None:
        # Führerstandswand mit Tür zum Führerstand
        asm.add(ebox(cw, cw + 0.06, -hw, hw, F, cz, 0.004), "interior", 0xDCDDDA)
        asm.add(ebox(cw - 0.012, cw, -0.42, 0.42, F + 0.02, F + 2.05, 0.01), "interior", 0x34373C)
        asm.add(ebox(cw - 0.018, cw - 0.011, -0.20, 0.20, F + 1.25, F + 1.85, 0.005), "window_lit", 0x1C242C)
        asm.add(ebox(cw + 0.06, cw + 1.0, -0.8, 0.8, F, F + 0.95, 0.02), "interior", 0x2B2D31)
    # Sitze
    if near:
        for xc, d, side in layout["units"]:
            yc = side * 0.77
            asm.add(rbox((xc, yc, F + 0.20), (0.38, 0.80, 0.30), 0.03, 1), "interior", 0x2B2D31)
            asm.add(rbox((xc, yc, F + 0.43), (0.45, 0.88, 0.10), 0.04, 1), "plastic", SEAT_RED)
            asm.add(rbox((xc - d * 0.235, yc, F + 0.79), (0.07, 0.88, 0.56), 0.035, 1, rot=(0, d * 7, 0)), "plastic", SEAT_RED)
            asm.add(rbox((xc - d * 0.275, yc, F + 0.82), (0.035, 0.84, 0.50), 0.02, 1, rot=(0, d * 7, 0)), "interior", 0x25272B)
            asm.add(tube((xc - d * 0.285, yc - 0.18, F + 1.09), (xc - d * 0.285, yc + 0.18, F + 1.09), 0.014, 0.014, 6), "chrome", 0xCFCFCB)
            # Trennlinie zwischen den beiden Plätzen
            asm.add(ebox(xc - 0.22, xc + 0.22, yc - 0.004, yc + 0.004, F + 0.475, F + 0.49, 0.001), "interior", 0x7A1A20)
        # Fahrgäste auf besetzten Plätzen
        for seat in layout["seats"]:
            if not seat["taken"]:
                continue
            d = seat["dir"]
            x, y = seat["x"], seat["y"]
            coat = rnd.choice(PASSENGER_COLORS)
            skin = rnd.choice(SKIN_COLORS)
            for off in (-0.1, 0.1):
                asm.add(rbox((x + d * 0.14, y + off, F + 0.54), (0.34, 0.14, 0.13), 0.05, 1), "plastic", 0x24262B)
                asm.add(rbox((x + d * 0.30, y + off, F + 0.30), (0.13, 0.13, 0.46), 0.04, 1), "plastic", 0x24262B)
            asm.add(rbox((x - d * 0.04, y, F + 0.88), (0.22, 0.38, 0.55), 0.08, 1), "plastic", coat)
            asm.add(tube((x - d * 0.04, y - 0.2, F + 1.0), (x + d * 0.22, y - 0.14, F + 0.66), 0.05, 0.04, 6), "plastic", coat)
            asm.add(tube((x - d * 0.04, y + 0.2, F + 1.0), (x + d * 0.22, y + 0.14, F + 0.66), 0.05, 0.04, 6), "plastic", coat)
            asm.add(sphere((x, y, F + 1.30), 0.11, 8, 5), "plastic", skin)
            asm.add(sphere((x - d * 0.02, y, F + 1.33), 0.112, 8, 4, scale=(1, 1, 0.8)), "plastic", rnd.choice([0x1D1A18, 0x3A2A1C, 0x6B5A3E, 0x8A8A88]))
        # Haltestangen: an den Sitzgruppen zum Gang und an den Türen
        for xc, d, side in layout["units"]:
            asm.add(tube((xc - d * 0.2, side * 0.33, F), (xc - d * 0.2, side * 0.33, cz), 0.022, 0.022, 6), "chrome", 0xD7D3C2)
        for dx in spec["door_x"]:
            for sx in (-0.82, 0.82):
                for sy in (0.62, -0.62):
                    asm.add(tube((dx + sx, sy, F), (dx + sx, sy, cz), 0.022, 0.022, 6), "chrome", 0xD7D3C2)
    for sy in (0.50, -0.50):
        asm.add(tube((x0 + 0.2, sy, cz - 0.16), (top_x - 0.2, sy, cz - 0.16), 0.018, 0.018, 5), "chrome", 0xD7D3C2)
    # Durchgang am Gelenk: Rahmen mit Öffnung statt Wand, Schwelle im Faltenbalg
    for d in spec["bellows"]:
        xe = spec["x0"] if d < 0 else spec["x1"]
        for sy in (1, -1):
            asm.add(ebox(xe - 0.10 if d > 0 else xe, xe if d > 0 else xe + 0.10, min(sy * 0.60, sy * 1.2), max(sy * 0.60, sy * 1.2), F, cz, 0.004), "interior", 0xD3D4D1)
        asm.add(ebox(xe - 0.10 if d > 0 else xe, xe if d > 0 else xe + 0.10, -0.60, 0.60, F + 2.0, cz, 0.004), "interior", 0xD3D4D1)
        asm.add(ebox(xe if d > 0 else xe - 0.30, xe + 0.30 if d > 0 else xe, -0.85, 0.85, F - 0.06, F, 0.004), "metal", 0x6F7378)
    # Trittstufen innen an den Türen (nur Hochflur)
    if F > 0.8:
        for dx in spec["door_x"]:
            for sy in (1, -1):
                asm.add(ebox(dx - 0.62, dx + 0.62, min(sy * 0.95, sy * 1.30), max(sy * 0.95, sy * 1.30), F - 0.16, F - 0.12, 0.004), "plastic", 0x2B2D31)


def tram_bogie(asm, bx, near):
    """Drehgestell: vier Räder mit Unterkante auf Schienenoberkante (y = 0), Rahmen, Achsen, Motoren."""
    r = 0.34
    for dx in (-0.9, 0.9):
        for sy in (1, -1):
            asm.add(wheel((bx + dx, sy * 0.72, r), r, near, flange=False), "metal", 0x4A4D52)
        if near:
            asm.add(tube((bx + dx, -0.72, r), (bx + dx, 0.72, r), 0.045, 0.045, 8), "metal", 0x3A3D42)
    asm.add(ebox(bx - 1.15, bx + 1.15, -0.95, -0.80, 0.42, 0.56, 0.02), "interior", 0x2A2C30)
    asm.add(ebox(bx - 1.15, bx + 1.15, 0.80, 0.95, 0.42, 0.56, 0.02), "interior", 0x2A2C30)
    asm.add(ebox(bx - 0.15, bx + 0.15, -0.95, 0.95, 0.40, 0.52, 0.02), "interior", 0x2A2C30)
    if near:
        for sy in (1, -1):
            asm.add(ebox(bx - 0.35, bx + 0.35, sy * 0.4 - 0.18, sy * 0.4 + 0.18, 0.22, 0.46, 0.03), "metal", 0x3A3D42)
            for dx in (-0.9, 0.9):
                asm.add(tube((bx + dx, sy * 0.86, 0.36), (bx + dx, sy * 0.86, 0.48), 0.05, 0.05, 8), "metal", 0x5A5D62)
        asm.add(ebox(bx + 1.0, bx + 1.2, -0.3, 0.3, 0.30, 0.40, 0.02), "interior", 0x2A2C30)
    # Decke des Radausschnitts (sonst sähe man vom Ausschnitt aus in den Innenraum)
    asm.add(ebox(bx - 1.2, bx + 1.2, -1.07, 1.07, 0.70, 0.76, 0.005), "interior", 0x1A1C1F)


def tram_pantograph(asm, near, x=-1.0, z0=3.21):
    """Einholm-Stromabnehmer mit Wippe am Fahrdraht (Draht bei 5,5 m); z0 = Dachhöhe."""
    base = Vector((x, 0, z0 + 0.05))
    knee = Vector((x - 1.45, 0, z0 + 1.21))
    tip = Vector((x - 0.15, 0, 5.43))
    sd = 8 if near else 4
    for sy in (0.45, -0.45):
        asm.add(ebox(x - 0.3, x + 0.3, sy - 0.04, sy + 0.04, z0 - 0.01, z0 + 0.09, 0.01), "metal", 0x3A3D42)
        asm.add(tube((x, sy, z0 - 0.01), (x, sy, z0 + 0.09), 0.05, 0.05, 6), "plastic", 0xC9B58A)
    asm.add(tube(base + Vector((0, 0.3, 0)), knee + Vector((0, 0.04, 0)), 0.05, 0.04, sd), "metal", 0x3A3D42)
    asm.add(tube(base + Vector((0, -0.3, 0)), knee + Vector((0, -0.04, 0)), 0.05, 0.04, sd), "metal", 0x3A3D42)
    asm.add(tube(knee, tip, 0.04, 0.03, sd), "metal", 0x3A3D42)
    asm.add(tube(tip + Vector((0, -0.06, -0.04)), tip + Vector((0, 0.06, -0.04)), 0.03, 0.03, sd), "metal", 0x2A2C30)
    for dx in (-0.12, 0.12):
        asm.add(tube(tip + Vector((dx, -0.62, 0.05)), tip + Vector((dx, 0.62, 0.05)), 0.016, 0.016, 5), "chrome", 0x55585C)
    asm.add(tube(tip + Vector((0, -0.62, 0.0)), tip + Vector((0, 0.62, 0.0)), 0.02, 0.02, 5), "metal", 0x2A2C30)


def tram_roof(asm, kind, role, pantograph, near):
    if kind == "nf":
        if role == "cab":
            asm.add(ebox(-3.9, -1.0, -0.72, 0.72, 3.19, 3.44, 0.07, 2 if near else 1), "body", 0x9DA1A6)
            asm.add(ebox(-0.7, 0.55, -0.55, 0.55, 3.19, 3.34, 0.05), "body", 0x8D9196)
            if near:
                for k in range(5):
                    asm.add(ebox(-3.7 + k * 0.55, -3.5 + k * 0.55, -0.7, 0.7, 3.43, 3.46, 0.005), "plastic", 0x5F6368)
            # kleines weißes Positionslicht auf der roten Dachkuppe
            asm.add(ebox(3.46, 3.62, -0.09, 0.09, 3.14, 3.20, 0.02), "light_front", 0xFFFFFF)
        else:
            asm.add(ebox(1.0, 3.8, -0.72, 0.72, 3.19, 3.42, 0.07, 2 if near else 1), "body", 0x9DA1A6)
            asm.add(ebox(-3.6, -2.0, -0.55, 0.55, 3.19, 3.32, 0.05), "body", 0x8D9196)
            if near:
                for k in range(5):
                    asm.add(ebox(1.2 + k * 0.5, 1.4 + k * 0.5, -0.7, 0.7, 3.41, 3.44, 0.005), "plastic", 0x5F6368)
            if pantograph:
                tram_pantograph(asm, near, -1.0, 3.21)
    else:
        asm.add(ebox(-6.3, -3.1, -0.78, 0.78, 3.46, 3.72, 0.08, 2 if near else 1), "body", 0x9DA1A6)
        asm.add(ebox(-2.9, -1.6, -0.6, 0.6, 3.46, 3.64, 0.05), "body", 0x8D9196)
        if near:
            for k in range(6):
                asm.add(ebox(-6.1 + k * 0.5, -5.9 + k * 0.5, -0.76, 0.76, 3.71, 3.74, 0.005), "plastic", 0x5F6368)
        if pantograph:
            tram_pantograph(asm, near, -0.3, 3.52)


def plate_band(hw_fn, z0, z1, lift, plate, rear=False):
    """Fläche auf der Frontplatte zwischen den Höhen z0 und z1 mit halber Breite hw_fn(z); folgt jeder Reihe der Platte."""
    mids = [z for z, _, _ in plate if z0 + 1e-6 < z < z1 - 1e-6]
    zs = [z0] + mids + [z1]
    pts = [(-hw_fn(z0), z0), (hw_fn(z0), z0)]
    pts += [(hw_fn(z), z) for z in zs[1:]]
    pts += [(-hw_fn(z), z) for z in reversed(zs[1:])]
    return plate_poly(pts, lift, plate, rear)


def lerp_fn(z0, v0, z1, v1):
    return lambda z: v0 + (v1 - v0) * (z - z0) / (z1 - z0)


def tram_front(asm, kind, near, signs):
    """Front des Führerstands: Scheibe, Zielanzeige, Lichter, Kupplung, Spiegel (auf der Platte `plate`)."""
    if kind == "nf":
        plate = NF_PLATE
        frame = lerp_fn(1.32, 1.02, 2.78, 0.88)
        glass = lerp_fn(1.32, 0.98, 2.78, 0.84)
        z_lo, z_hi = 1.32, 2.78
        asm.add(plate_band(frame, z_lo - 0.04, z_hi + 0.04, 0.009, plate), "plastic", 0x0C0D0F)
        asm.add(plate_band(glass, z_lo, z_hi, 0.018, plate), "glass", 0x34414F)
        sign_z, sign_w, sign_h = 2.64, 1.2, 0.16
        # Schild mit der Kursnummer unten in der Scheibe
        asm.add(plate_band(lambda z: 0.17, 1.37, 1.53, 0.022, plate), "plastic", 0x0C0D0F)
        # Scheinwerfer in dunklen, schrägen Mulden unterhalb der Scheibe, Rücklichter daneben
        for sy in (1, -1):
            pocket = [(sy * 0.50, 0.74), (sy * 0.99, 0.84), (sy * 0.99, 1.04), (sy * 0.50, 0.92)]
            asm.add(plate_poly(pocket[::-1] if sy < 0 else pocket, 0.009, plate), "plastic", 0x121315)
            lamp = [(sy * 0.60, 0.79), (sy * 0.90, 0.855), (sy * 0.90, 0.98), (sy * 0.60, 0.90)]
            asm.add(plate_poly(lamp[::-1] if sy < 0 else lamp, 0.016, plate), "light_front", 0xFFF3D6)
            tail = [(sy * 0.30, 0.74), (sy * 0.46, 0.745), (sy * 0.46, 0.80), (sy * 0.30, 0.795)]
            asm.add(plate_poly(tail[::-1] if sy < 0 else tail, 0.012, plate), "light_rear", 0xE01810)
        # abgedeckte Kupplungsklappe unten in der Mitte, kurzer Stummel
        asm.add(plate_poly([(-0.28, 0.50), (0.28, 0.50), (0.28, 0.66), (-0.28, 0.66)], 0.010, plate), "plastic", 0x9E171C)
        p, _ = plate_point(0.0, 0.58, 0.0, plate)
        asm.add(tube((p[0] - 0.04, 0, 0.58), (p[0] + 0.24, 0, 0.58), 0.07, 0.06, 8 if near else 5), "metal", 0x3A3D42)
        if near:
            for sy in (1, -1):
                # Spiegel an Armen oben an den Scheibenecken
                asm.add(tube((3.95, sy * 0.93, 2.40), (3.86, sy * 1.40, 2.44), 0.013, 0.013, 6), "plastic", CHARCOAL)
                asm.add(rbox((3.84, sy * 1.46, 2.42), (0.06, 0.15, 0.30), 0.02, 1), "plastic", 0x0E0F11)
    else:
        plate = HF_PLATE
        frame = lerp_fn(1.95, 1.02, 3.30, 0.88)
        glass = lerp_fn(1.95, 0.98, 3.30, 0.84)
        z_lo, z_hi = 1.95, 3.30
        # schwarzes Band unter der Scheibe mit den Scheinwerfern
        asm.add(plate_band(lambda z: 1.08, 1.02, 1.90, 0.008, plate), "plastic", 0x0E0F11)
        asm.add(plate_band(frame, z_lo - 0.03, z_hi + 0.03, 0.009, plate), "plastic", 0x0C0D0F)
        asm.add(plate_band(glass, z_lo, z_hi, 0.018, plate), "glass", 0x34414F)
        sign_z, sign_w, sign_h = 3.12, 1.3, 0.17
        for sy in (1, -1):
            lamp = [(sy * 0.62, 1.30), (sy * 0.98, 1.30), (sy * 0.98, 1.50), (sy * 0.62, 1.50)]
            asm.add(plate_poly(lamp[::-1] if sy < 0 else lamp, 0.016, plate), "light_front", 0xFFF3D6)
            tail = [(sy * 0.28, 1.34), (sy * 0.50, 1.34), (sy * 0.50, 1.44), (sy * 0.28, 1.44)]
            asm.add(plate_poly(tail[::-1] if sy < 0 else tail, 0.014, plate), "light_rear", 0xE01810)
        p, _ = plate_point(0.0, 0.64, 0.0, plate)
        asm.add(plate_poly([(-0.26, 0.58), (0.26, 0.58), (0.26, 0.76), (-0.26, 0.76)], 0.010, plate), "plastic", 0xA81A20)
        asm.add(tube((p[0] - 0.04, 0, 0.66), (p[0] + 0.24, 0, 0.66), 0.07, 0.06, 8 if near else 5), "metal", 0x3A3D42)
        if near:
            for sy in (1, -1):
                asm.add(tube((6.05, sy * 0.95, 3.00), (5.95, sy * 1.46, 3.06), 0.014, 0.014, 6), "plastic", CHARCOAL)
                asm.add(rbox((5.92, sy * 1.52, 3.02), (0.07, 0.18, 0.36), 0.025, 1), "plastic", 0x0E0F11)
    # Zielanzeige: dunkle Fläche hinter dem Schild, das Schild legt der Browser darüber
    led_w = sign_w / 2 + 0.03
    asm.add(plate_poly([(-led_w, sign_z - sign_h / 2 - 0.02), (led_w, sign_z - sign_h / 2 - 0.02), (led_w, sign_z + sign_h / 2 + 0.02), (-led_w, sign_z + sign_h / 2 + 0.02)], 0.012, plate), "plastic", AMBER_OFF)
    signs.append(plate_sign(0.0, sign_z, sign_w, sign_h, 0.018, plate))


def make_tram(name: str, detail: str):
    near = detail == "near"
    kind, role, pantograph = TRAM_MODELS[name]
    spec = _tram_spec(kind, role)
    asm = Asm(f"{name}-{detail}")
    spec["nose_glass"] = True
    spec["edge_line"] = (1.55 + 0.08 + 0.0, -0.16) if kind == "nf" else (2.925, -0.55)
    S = {
        "red": asm.slot("body", RED_TRAM),
        "white": asm.slot("body", WHITE_TRAM),
        "roof": asm.slot("body", ROOF),
        "sill": asm.slot("plastic", SILL_DARK if kind == "nf" else SILL_LIGHT),
        "dark": asm.slot("plastic", DARK),
        "win": asm.slot("window_lit", 0x1B232B),
        "glass": asm.slot("glass", 0x1B2530),
        "lining": asm.slot("window_lit", 0xD5D7D8),
        "rim": asm.slot("plastic", CHARCOAL),
    }
    hull = build_hull(spec, near, S)
    if near:
        shell = solidify(hull, S, 0.05)
        hull.free()
        merge_into(asm.bm, shell)
    else:
        merge_into(asm.bm, hull)
    signs = []
    F = spec["floor"]
    for d in spec["bellows"]:
        xe = spec["x0"] if d < 0 else spec["x1"]
        z0, z1 = (0.60, 3.02) if kind == "nf" else (0.95, 3.25)
        asm.add(bellows(xe, d, near, hw=1.24, z0=z0, z1=z1), "rubber", 0x1A1A1C)
    if spec["cab"]:
        tram_front(asm, kind, near, signs)
    # Seitenanzeige über der ersten Tür (Hochflur): kleine bernsteinfarbene Fläche, dunkel getönt
    for d in spec["door_x"]:
        for sy in (1, -1):
            if kind == "hf":
                asm.add(ebox(d - 0.28, d + 0.28, sy * 1.322, sy * 1.336, 2.66, 2.74, 0.004), "sign", 0xB8761A)
            if near:
                for off in (-0.78, 0.78):
                    asm.add(tube((d + off, sy * 1.325, F + 0.66), (d + off, sy * 1.355, F + 0.66), 0.04, 0.04, 10), "sign", 0x3CCB6A)
            if kind == "nf":
                asm.add(ebox(d - 0.62, d + 0.62, sy * 1.26, sy * 1.33, F, F + 0.04, 0.01), "plastic", CHARCOAL)
            else:
                asm.add(ebox(d - 0.62, d + 0.62, min(sy * 1.18, sy * 1.45), max(sy * 1.18, sy * 1.45), 0.58, 0.62, 0.01), "plastic", CHARCOAL)
                asm.add(ebox(d - 0.62, d + 0.62, min(sy * 1.00, sy * 1.32), max(sy * 1.00, sy * 1.32), 0.82, 0.86, 0.01), "plastic", CHARCOAL)
    tram_roof(asm, kind, role, pantograph, near)
    for bx in spec["bogies"]:
        tram_bogie(asm, bx, near)
    layout = tram_layout(spec, 7 + len(name))
    if near:
        tram_interior(asm, spec, near, 7 + len(name), layout)
    ride = dict(
        floor=F,
        halfWidth=1.27,
        x0=spec["x0"],
        x1=spec["x1"],
        cabWall=spec["cab_wall"],
        joints=list(spec["bellows"]),
        seats=layout["seats"],
        solids=layout["solids"],
        ceiling=round(F + 2.3, 3),
    )
    return asm, {
        "length": TRAM_SECTION_LENGTH[name],
        "width": 2.65,
        "height": 3.46 if kind == "nf" else 3.74,
        "signs": signs,
        "doors": list(spec["door_x"]),
        "doorWidth": TRAM_DOOR_W,
        "ride": ride,
    }


def make_tram_door(kind: str, detail: str):
    """Ein Türflügel (0,645 m breit, Mitte bei x = 0), geschlossen in der Öffnung bei y = 0 (Außenfläche bei +0,02)."""
    near = detail == "near"
    asm = Asm(f"tram_{kind}_door-{detail}")
    w, t = 0.645, 0.04
    z0, z1 = (0.52, 2.20) if kind == "nf" else (0.80, 2.60)
    zs = z0 + (0.64 if kind == "nf" else 0.62)
    asm.add(rbox((0, 0, (z0 + zs) / 2), (w, t, zs - z0), 0.012, 1), "body", WHITE_TRAM)
    asm.add(rbox((0, 0, (zs + z1) / 2), (w, t * 0.8, z1 - zs), 0.01, 1), "plastic", 0x1B1E22)
    asm.add(rbox((0, 0.004, (zs + z1) / 2), (w - 0.1, t * 0.8, z1 - zs - 0.1), 0.008, 1), "window_lit", 0x2E3A46)
    if near:
        for sx in (-1, 1):
            asm.add(rbox((sx * (w / 2 - 0.01), 0, (zs + z1) / 2), (0.025, t * 1.3, z1 - zs), 0.006, 1), "rubber", 0x1A1A1C)
        asm.add(rbox((0, 0, z0 + 0.03), (w, t * 1.2, 0.05), 0.008, 1), "plastic", CHARCOAL)
    return asm, {"length": w, "width": t, "height": z1}


# ------------------------------------------------------------------------------------------------ Busse
# Niederflur-Linienbus: Solo 12 m, Gelenkbus 18,1 m (vorn 9 m + Faltenbalg 1 m + hinten 8,1 m, passt zu `BUS_SECTIONS` in
# `life/transit.ts`), 2,55 m breit, drei bzw. vier Türen, große Frontscheibe, Zielanzeige oben. Weiß mit roter Schürze.

BUS_ROWS = [
    (0.32, 1.12),
    (0.38, 1.24),
    (0.48, 1.275),
    (1.00, 1.275),
    (1.08, 1.275),
    (2.30, 1.265),
    (2.46, 1.24),
    (2.78, 1.15),
    (2.95, 0.90),
    (3.03, 0.52),
    (3.06, 0.0),
]
BUS_BANDS = ["dark", "white", "red", "red", "win", "white", "white", "white", "roof", "roof"]
BUS_FRONT_DX = [(0.50, 0.95, -0.02), (0.54, 1.08, 0.0), (0.62, 1.15, 0.0), (0.95, 1.18, -0.02), (1.05, 1.19, -0.03),
                (2.35, 1.12, -0.14), (2.45, 1.10, -0.16), (2.70, 1.0, -0.22), (2.82, 0.80, -0.28), (2.88, 0.5, -0.30),
                (2.90, 0.0, -0.31)]
BUS_REAR_DX = [(0.50, 0.95, 0.02), (0.54, 1.08, 0.0), (0.62, 1.15, 0.0), (0.95, 1.18, 0.0), (1.05, 1.19, 0.0),
               (2.35, 1.19, 0.02), (2.45, 1.15, 0.05), (2.70, 1.0, 0.10), (2.82, 0.80, 0.16), (2.88, 0.5, 0.20), (2.90, 0.0, 0.22)]
BUS_NOSE = 0.75
BUS_DOOR_W = 1.2
BUS_FLOOR = 0.38
BUS_BELLOWS_HALF = 0.5

# Länge (halb), Radachsen, Türen (Mitte, rechte Seite), Nase vorn / Heck
BUS_SPECS = {
    "bus_solo": dict(half=6.0, front=True, rear=True, axles=[2.9, -3.0], twin=[-3.0], doors=[4.45, 0.0, -4.5], bellows=[]),
    "bus_front": dict(half=4.5, front=True, rear=False, axles=[1.2, -3.75], twin=[], doors=[3.0, -1.6], bellows=[-1]),
    "bus_rear": dict(half=4.05, front=False, rear=True, axles=[-1.0], twin=[-1.0], doors=[2.3, -2.4], bellows=[1]),
}


def bus_plate(spec, kind):
    h = spec["half"]
    table = BUS_FRONT_DX if kind == "front" else BUS_REAR_DX
    sign = 1 if kind == "front" else -1
    return [(z, hw, sign * h + dx) for z, hw, dx in table]


def bus_hull_spec(name):
    sp = BUS_SPECS[name]
    h = sp["half"]
    x0 = -h + (BUS_NOSE if sp["rear"] else 0.0)
    x1 = h - (BUS_NOSE if sp["front"] else 0.0)
    doors = sp["doors"]
    blocked = door_spans(doors, BUS_DOOR_W)
    right = auto_windows(x0 + 0.1, x1 - 0.1, blocked)
    left = auto_windows(x0 + 0.1, x1 - 0.1, [])
    spec = dict(
        rows=BUS_ROWS,
        bands=BUS_BANDS,
        win=4,
        door=(1, 2, 3, 4),
        notch=(0, 1, 2, 3),
        main=(x0, x1),
        windows=dict(right=right, left=left),
        doors=dict(right=doors, left=[]),
        door_w=BUS_DOOR_W,
        notches=[(a - 0.62, a + 0.62) for a in sp["axles"]],
        glass=[],
    )
    if sp["front"]:
        spec["front"] = dict(plate=bus_plate(sp, "front"), nose=h - BUS_NOSE)
    if sp["rear"]:
        spec["rear"] = dict(plate=bus_plate(sp, "rear"), nose=-h + BUS_NOSE)
    return spec


def bus_wheel(asm, x, y, r, half, near):
    """Rad mit Reifen, Felge und Nabe, Mitte (x, y, r): Unterkante bei z = 0."""
    segs = 18 if near else 8
    tyre = lathe([(r * 0.68, -half), (r * 0.9, -half), (r, -half * 0.6), (r, half * 0.6), (r * 0.9, half), (r * 0.68, half)], segs)
    xf_verts(tyre, Matrix.Translation((x, y, r)))
    asm.add(tyre, "rubber", 0x1A1A1C)
    side = 1 if y > 0 else -1
    rim = lathe([(0.0, half * 0.9), (r * 0.62, half * 0.9), (r * 0.66, half * 0.5), (r * 0.66, -half * 0.5), (0.0, -half * 0.5)], segs)
    xf_verts(rim, Matrix.Translation((x, y + side * half * 0.1, r)))
    asm.add(rim, "metal", 0x9A9DA3)
    if near:
        hub = lathe([(0.0, half * 1.05), (r * 0.18, half * 1.05), (r * 0.2, half * 0.9), (0.0, half * 0.9)], 10)
        xf_verts(hub, Matrix.Translation((x, y + side * half * 0.1, r)))
        asm.add(hub, "metal", 0x55585C)


def bus_wheels(asm, sp, near):
    r = 0.5
    for ax in sp["axles"]:
        if ax in sp["twin"]:
            for sy in (1, -1):
                for off in (0.88, 1.14):
                    bus_wheel(asm, ax, sy * off, r, 0.115, near)
        else:
            for sy in (1, -1):
                bus_wheel(asm, ax, sy * 1.03, r, 0.15, near)
        asm.add(tube((ax, -0.9, r), (ax, 0.9, r), 0.06, 0.06, 8 if near else 5), "metal", 0x3A3D42)
        # Radhaus: dunkle Decke im Ausschnitt, damit man nicht in den Fahrgastraum sieht
        asm.add(ebox(ax - 0.62, ax + 0.62, -1.27, 1.27, 1.0, 1.08, 0.005), "interior", 0x1A1C1F)
        for sy in (1, -1):
            asm.add(ebox(ax - 0.62, ax + 0.62, sy * 1.2, sy * 1.26, 0.9, 1.08, 0.005), "interior", 0x1A1C1F)


def bus_interior(asm, name, sp, spec, near, seed):
    rnd = random.Random(seed)
    h = sp["half"]
    x0 = spec["main"][0] + 0.05
    x1 = spec["main"][1] - 0.05
    asm.add(ebox(x0 - (BUS_NOSE - 0.1 if sp["rear"] else 0), x1 + (BUS_NOSE - 0.1 if sp["front"] else 0), -1.24, 1.24, BUS_FLOOR - 0.06, BUS_FLOOR, 0.005), "interior", 0x4A4E54)
    # Sitzbänke unter den Fenstern (nicht vor den Türen), Fahrgäste
    blocked = door_spans(sp["doors"], BUS_DOOR_W + 0.4)
    seats = []
    for a, b in auto_windows(x0, x1, blocked, width=1.0, pillar=0.0, margin=0.0, minimum=0.6):
        seats.append((a, b))
    people = []
    for a, b in seats:
        cx, ln = (a + b) / 2, b - a
        for sy in (1, -1):
            asm.add(rbox((cx, sy * 1.0, 0.78), (ln, 0.46, 0.80 - BUS_FLOOR), 0.04, 1), "interior", 0x25282C)
            asm.add(rbox((cx, sy * 1.0, 0.98), (ln, 0.46, 0.07), 0.03, 1), "plastic", 0x8A3A33)
            asm.add(rbox((cx, sy * 1.22, 1.38), (ln, 0.06, 0.62), 0.03, 1), "plastic", 0x8A3A33)
            if rnd.random() < 0.55:
                people.append((cx, sy * 0.98, True))
    for d in sp["doors"]:
        if rnd.random() < 0.5:
            people.append((d + rnd.uniform(-0.5, 0.5), rnd.uniform(-0.3, 0.6), False))
    segs = 8 if near else 5
    for px, py, seated in people:
        coat = rnd.choice(PASSENGER_COLORS)
        skin = rnd.choice(SKIN_COLORS)
        if seated:
            asm.add(rbox((px, py, 1.30), (0.40, 0.26, 0.62), 0.07, 1), "plastic", coat)
            asm.add(sphere((px, py, 1.75), 0.112, segs, 5), "plastic", skin)
        else:
            asm.add(rbox((px, py, 1.45), (0.42, 0.27, 0.72), 0.08, 1), "plastic", coat)
            asm.add(rbox((px, py, 0.92), (0.30, 0.22, 0.78), 0.05, 1), "plastic", 0x24262B)
            asm.add(sphere((px, py, 1.95), 0.118, segs, 5), "plastic", skin)
    # Haltestangen
    for d in sp["doors"]:
        for sy in (0.65, -0.65):
            asm.add(tube((d + 0.0, sy, BUS_FLOOR), (d + 0.0, sy, 2.35), 0.022, 0.022, 6), "chrome", 0xD7D3C2)
    for sy in (0.45, -0.45):
        asm.add(tube((x0 + 0.1, sy, 2.40), (x1 - 0.1, sy, 2.40), 0.018, 0.018, 5), "chrome", 0xD7D3C2)
    for sy in (0.4, -0.4):
        asm.add(ebox(x0 + 0.3, x1 - 0.3, sy - 0.07, sy + 0.07, 2.72, 2.75, 0.005), "window_lit", 0xFFF1CC)
    if sp["front"]:
        asm.add(ebox(h - BUS_NOSE - 0.6, h - 0.3, -1.0, 1.0, BUS_FLOOR, 0.95, 0.03), "interior", 0x2B2D31)  # Armaturenbrett
        asm.add(ebox(h - BUS_NOSE - 1.4, h - BUS_NOSE - 1.34, -1.24, -0.2, BUS_FLOOR, 2.9, 0.005), "interior", 0x2B2D31)  # Fahrerkabine
    for d in sp["bellows"]:
        xe = -h if d < 0 else h
        asm.add(ebox(xe + d * 0.1, xe + d * 0.15, -1.0, 1.0, BUS_FLOOR, 2.8, 0.005), "interior", 0x2B2D31)


def make_bus(name: str, detail: str):
    near = detail == "near"
    sp = BUS_SPECS[name]
    h = sp["half"]
    asm = Asm(f"{name}-{detail}")
    S = {
        "red": asm.slot("body", RED),
        "white": asm.slot("body", WHITE),
        "roof": asm.slot("body", ROOF),
        "dark": asm.slot("plastic", DARK),
        "win": asm.slot("window_lit", 0x1B232B),
        "glass": asm.slot("glass", 0x1B2530),
        "lining": asm.slot("window_lit", 0x9A968C),
        "rim": asm.slot("plastic", CHARCOAL),
    }
    spec = bus_hull_spec(name)
    hull = build_hull(spec, near, S)
    if near:
        shell = solidify(hull, S, 0.045)
        hull.free()
        merge_into(asm.bm, shell)
    else:
        merge_into(asm.bm, hull)
    signs = []
    for d in sp["bellows"]:
        xe = -h if d < 0 else h
        asm.add(bellows(xe, d, near, hw=1.15, z0=0.5, z1=2.9, length=BUS_BELLOWS_HALF), "rubber", 0x1A1A1C)
    if sp["front"]:
        plate = spec["front"]["plate"]
        frame = [(-1.06, 1.12), (1.06, 1.12), (1.04, 2.22), (0.95, 2.33), (-0.95, 2.33), (-1.04, 2.22)]
        asm.add(plate_poly(frame, 0.009, plate), "plastic", 0x0C0D0F)
        glass = [(-1.0, 1.18), (1.0, 1.18), (0.99, 2.19), (0.91, 2.28), (-0.91, 2.28), (-0.99, 2.19)]
        asm.add(plate_poly(glass, 0.018, plate), "glass", 0x34414F)
        if near:
            for sy in (-1, 1):
                a, _ = plate_point(sy * 0.5, 1.2, 0.035, plate)
                b, _ = plate_point(sy * 0.5 - sy * 0.62, 1.46, 0.035, plate)
                asm.add(tube(a, b, 0.012, 0.012, 5), "plastic", 0x0C0D0F)
        led = [(-0.88, 2.48), (0.88, 2.48), (0.88, 2.67), (-0.88, 2.67)]
        asm.add(plate_poly(led, 0.008, plate), "plastic", AMBER_OFF)
        signs.append(plate_sign(0.0, 2.575, 1.7, 0.19, 0.014, plate))
        for sy in (1, -1):
            housing = [(sy * 0.70, 0.66), (sy * 1.12, 0.66), (sy * 1.12, 0.88), (sy * 0.70, 0.88)]
            asm.add(plate_poly(housing[::-1] if sy < 0 else housing, 0.008, plate), "plastic", 0x1A1C1F)
            lamp = [(sy * 0.76, 0.70), (sy * 1.08, 0.70), (sy * 1.08, 0.84), (sy * 0.76, 0.84)]
            asm.add(plate_poly(lamp[::-1] if sy < 0 else lamp, 0.016, plate), "light_front", 0xFFF3D6)
        asm.add(ebox(h - 0.08, h + 0.04, -1.1, 1.1, 0.42, 0.52, 0.03, 2), "plastic", CHARCOAL)  # Stoßfänger
        if near:
            for sy in (1, -1):
                asm.add(tube((h - 0.95, sy * 1.24, 2.2), (h - 0.85, sy * 1.46, 2.3), 0.014, 0.014, 6), "plastic", CHARCOAL)
                asm.add(rbox((h - 0.85, sy * 1.5, 2.15), (0.06, 0.12, 0.42), 0.02, 1), "plastic", CHARCOAL)
        # Zielanzeige an der rechten Seite, in den Fensterstreifen hinter der Vordertür
        sx = sp["doors"][0] - 1.5
        asm.add(ebox(sx - 0.55, sx + 0.55, -1.27, -1.22, 2.03, 2.28, 0.008), "plastic", AMBER_OFF)
        signs.append({"id": "side", "p": to_scene((sx, -1.285, 2.155)), "n": to_scene((0, -1, 0)), "w": 1.0, "h": 0.2})
    if sp["rear"]:
        plate = spec["rear"]["plate"]
        frame = [(-0.96, 1.30), (0.96, 1.30), (0.96, 2.25), (0.88, 2.32), (-0.88, 2.32), (-0.96, 2.25)]
        # von hinten gesehen läuft y gespiegelt
        asm.add(plate_poly(frame, 0.009, plate, rear=True), "plastic", 0x0C0D0F)
        glass = [(-0.90, 1.36), (0.90, 1.36), (0.90, 2.20), (0.84, 2.26), (-0.84, 2.26), (-0.90, 2.20)]
        asm.add(plate_poly(glass, 0.018, plate, rear=True), "window_lit", 0x2B3540)
        for sy in (1, -1):
            lamp = [(sy * 0.82, 0.70), (sy * 1.10, 0.70), (sy * 1.10, 1.22), (sy * 0.82, 1.22)]
            asm.add(plate_poly(lamp if sy < 0 else lamp[::-1], 0.012, plate, rear=True), "light_rear", 0xE01810)
        asm.add(ebox(-h - 0.04, -h + 0.08, -1.1, 1.1, 0.42, 0.52, 0.03, 2), "plastic", CHARCOAL)
    # Außentaster und Trittbleche an den Türen
    for d in sp["doors"]:
        if near:
            for off in (-0.7, 0.7):
                asm.add(tube((d + off, -1.27, 1.05), (d + off, -1.30, 1.05), 0.035, 0.035, 10), "sign", 0x3CCB6A)
        asm.add(ebox(d - 0.55, d + 0.55, -1.27, -1.2, 0.34, 0.38, 0.01), "plastic", CHARCOAL)
    # Dach: Klimaanlage und Lüfter
    if sp["front"] or name == "bus_rear":
        ac0 = -h * 0.2 if sp["front"] else 0.0
        asm.add(ebox(ac0 - 1.6, ac0 + 1.6, -0.8, 0.8, 3.0, 3.2, 0.06, 2 if near else 1), "body", 0x9DA1A6)
        if near:
            for k in range(4):
                asm.add(ebox(ac0 - 1.2 + k * 0.7, ac0 - 1.0 + k * 0.7, -0.78, 0.78, 3.19, 3.22, 0.005), "plastic", 0x5F6368)
    bus_wheels(asm, sp, near)
    if near:
        bus_interior(asm, name, sp, spec, near, 5 + len(name))
    length = 2 * h + (0.0 if name == "bus_solo" else BUS_BELLOWS_HALF)
    return asm, {"length": 2 * h, "width": 2.55, "height": 3.22, "signs": signs, "doors": list(sp["doors"]), "doorWidth": BUS_DOOR_W}


def make_bus_door(detail: str):
    """Ein Türflügel des Busses (0,6 m breit, Mitte bei x = 0), geschlossen in der Öffnung bei y = 0."""
    near = detail == "near"
    asm = Asm(f"bus_door-{detail}")
    w, t = 0.6, 0.04
    z0, z1 = 0.40, 2.28
    zs = 0.95
    asm.add(rbox((0, 0, (z0 + zs) / 2), (w, t, zs - z0), 0.012, 1), "body", RED)
    asm.add(rbox((0, 0, (zs + z1) / 2), (w, t * 0.8, z1 - zs), 0.01, 1), "plastic", 0x1B1E22)
    asm.add(rbox((0, 0.004, (zs + z1) / 2), (w - 0.09, t * 0.8, z1 - zs - 0.09), 0.008, 1), "window_lit", 0x2E3A46)
    if near:
        for sx in (-1, 1):
            asm.add(rbox((sx * (w / 2 - 0.01), 0, (zs + z1) / 2), (0.022, t * 1.3, z1 - zs), 0.006, 1), "rubber", 0x1A1A1C)
        asm.add(rbox((0, 0, z0 + 0.025), (w, t * 1.2, 0.05), 0.008, 1), "plastic", CHARCOAL)
    return asm, {"length": w, "width": t, "height": z1}



# ------------------------------------------------------------------------------------------------ Ausgabe

MODELS = {
    "tram_nf_cab": lambda detail: make_tram("tram_nf_cab", detail),
    "tram_nf_mid": lambda detail: make_tram("tram_nf_mid", detail),
    "tram_nf_door": lambda detail: make_tram_door("nf", detail),
    "tram_hf_cab": lambda detail: make_tram("tram_hf_cab", detail),
    "tram_hf_cabb": lambda detail: make_tram("tram_hf_cabb", detail),
    "tram_hf_door": lambda detail: make_tram_door("hf", detail),
    "bus_solo": lambda detail: make_bus("bus_solo", detail),
    "bus_front": lambda detail: make_bus("bus_front", detail),
    "bus_rear": lambda detail: make_bus("bus_rear", detail),
    "bus_door": make_bus_door,
}


def main(argv) -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    only = [a for a in argv if not a.startswith("-")]
    write = "--write" in argv
    names = only or list(MODELS)
    data = {"version": 1, "units": "mm", "kinds": bv.KINDS, "models": {}}
    total = 0
    for i, name in enumerate(names):
        entry = {"lods": {}}
        for j, detail in enumerate(("near", "far")):
            asm, extra = MODELS[name](detail)
            entry.update(extra)
            parts, tris = bv.export_asm(asm, 10 if detail == "near" else 6)
            entry["lods"][detail] = parts
            bv.blender_copy(asm, (i * 12, j * 14, 0))
            print(f"{name}-{detail}: {tris} Dreiecke, {len(parts)} Teile")
            total += tris
            asm.bm.free()
        data["models"][name] = entry
    if only and not write:
        out = Path("/tmp/transit-partial.json")
        out.write_text(json.dumps(data, separators=(",", ":")))
        print(f"geschrieben: {out} ({out.stat().st_size // 1024} KB), Dreiecke gesamt {total}")
        if "--blend" in argv:
            bpy.ops.wm.save_as_mainfile(filepath="/tmp/transit-partial.blend")
        return 0
    if only:
        old = json.loads(OUT_TRANSIT.read_text()) if OUT_TRANSIT.exists() else {"version": 1, "units": "mm", "kinds": bv.KINDS, "models": {}}
        old["models"].update(data["models"])
        old["kinds"] = bv.KINDS
        data = old
    OUT_TRANSIT.write_text(json.dumps(data, separators=(",", ":")))
    print(f"geschrieben: {OUT_TRANSIT} ({OUT_TRANSIT.stat().st_size // 1024} KB)")
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print(f"Dreiecke gesamt {total}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
