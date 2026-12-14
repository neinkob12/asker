#!/usr/bin/env python3
"""Bauteil-Bibliothek für die Häuser des 3D-Labors, modelliert in Blender (bpy) und für den Browser ausgegeben.

Fenster (je Baustil zwei Varianten, mit Rahmen, Flügeln und Sprossen), Stuck-Faschen mit Verdachungen und
Schlusssteinen, Fensterbänke, Haustüren mit Portal und Stufen, Tore, Balkone (Gusseisen und Beton), Erker, Gauben,
Dachfenster, Schornsteine, Klimageräte, Satellitenschüsseln, Schaufenster-Rahmen, Markisen-Arme, Ausleger,
Eckquader, Kellerfenster, Fallrohr-Teile. Dazu Profile (Gesimse, Sockel, Dachrinne, First, Ortgang), die der Browser
entlang der Hauskanten zieht.

Alle Teile liegen im Koordinatensystem der Szene: x entlang der Fassade (von außen gesehen nach rechts), y nach oben,
z aus der Wand heraus; z = 0 ist die Wandebene, Fenster und Türen sitzen bei negativem z in ihrer Nische. Jedes Teil
besteht aus Material-Klassen (stone, wood, accent, metal, glass, tile, roofing, plant); der Browser färbt sie je Haus
ein (Farbe je Ecke wird mit der Farbe der Instanz mal genommen). Flache Normalen, Zylinder sind weich.

Ausgabe:
  src/game3d/world/data/facade-parts.json   kompakt: Positionen in Millimetern (ganze Zahlen), Normalen und Farben als
                                            Indizes in Tabellen, Dreiecksindizes je Material
  src/game3d/tools/facade-parts.blend       alle Teile nebeneinander zum Ansehen und Weiterbauen in Blender

Aufruf (Blender als Python-Paket, `pip install bpy`, braucht Python 3.13):
  python3 src/game3d/tools/build-facade-parts.py            schreibt JSON und .blend
  python3 src/game3d/tools/build-facade-parts.py --preview <ordner>   dazu Bilder der Teile (Workbench-Renderer)

Alles ist fest gebaut (keine Zufallszahlen), neu erzeugen ergibt dieselben Teile.
"""

import json
import math
import sys
from pathlib import Path

import bpy  # zuerst: bringt bmesh und mathutils mit
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT_JSON = ROOT / "world" / "data" / "facade-parts.json"
OUT_BLEND = Path(__file__).resolve().parent / "facade-parts.blend"

# ------------------------------------------------------------------------------------------------------------ Farben
# Grundfarben der Material-Klassen (sRGB). Weiß heißt: Der Browser färbt das Teil je Haus ein.
STONE = (0.95, 0.93, 0.90)
PLASTER = (0.96, 0.95, 0.92)
WHITE = (0.96, 0.95, 0.92)
IRON = (0.17, 0.18, 0.19)
ZINC = (0.58, 0.61, 0.64)
STEEL = (0.50, 0.52, 0.55)
ALU = (0.22, 0.23, 0.25)
GLASS = (0.10, 0.15, 0.20)
BRICK = (0.55, 0.30, 0.23)
CONCRETE = (0.66, 0.66, 0.63)
TERRA = (0.62, 0.34, 0.24)
LEAF = (0.22, 0.42, 0.18)
SOIL = (0.28, 0.20, 0.14)
BRASS = (0.72, 0.60, 0.30)

KINDS = ("stone", "wood", "accent", "metal", "glass", "tile", "roofing", "plant")

PALETTE: list[int] = []
NORMALS: list[tuple[int, int, int]] = []


def pack(c):
    return (round(c[0] * 255) << 16) | (round(c[1] * 255) << 8) | round(c[2] * 255)


def V(p):
    """Szene (x rechts, y oben, z heraus) nach Blender (x, -z, y): Die Wand liegt in der Blender-Frontansicht."""
    return Vector((p[0], -p[2], p[1]))


class Part:
    def __init__(self, name, note=""):
        self.name = name
        self.note = note
        self.bms: dict[str, bmesh.types.BMesh] = {}
        self.layers = {}
        self.stack = []

    # Transformationen für Unterbaugruppen (gedreht um y, verschoben)
    def push(self, rot_y=0.0, tx=0.0, ty=0.0, tz=0.0):
        self.stack.append((rot_y, tx, ty, tz))

    def pop(self):
        self.stack.pop()

    def tf(self, p):
        x, y, z = p
        for rot, tx, ty, tz in reversed(self.stack):
            c, s = math.cos(rot), math.sin(rot)
            x, z = x * c + z * s, -x * s + z * c
            x, y, z = x + tx, y + ty, z + tz
        return (x, y, z)

    def tn(self, n):
        x, y, z = n
        for rot, *_ in reversed(self.stack):
            c, s = math.cos(rot), math.sin(rot)
            x, z = x * c + z * s, -x * s + z * c
        return (x, y, z)

    def bm(self, kind):
        if kind not in self.bms:
            bm = bmesh.new()
            self.bms[kind] = bm
        return self.bms[kind]

    def lay(self, kind):
        bm = self.bm(kind)
        if kind not in self.layers:
            self.layers[kind] = (bm.faces.layers.int.new("col"), bm.faces.layers.int.new("smooth"))
        return self.layers[kind]

    # --------------------------------------------------------------------------------------------- Grundformen
    def hull(self, kind, color, pts, drop="b", smooth_below=None):
        """Konvexer Körper aus Punkten. drop: Seiten, die wegfallen (b hinten/Wand, u unten, t oben, l, r, f vorn)."""
        bm = self.bm(kind)
        col, sm = self.lay(kind)
        verts = [bm.verts.new(V(self.tf(p))) for p in pts]
        res = bmesh.ops.convex_hull(bm, input=verts)
        if res.get("geom_unused"):
            bmesh.ops.delete(bm, geom=res["geom_unused"], context="VERTS")
        faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
        kill = []
        for f in faces:
            f[col] = pack(color)
            n = self.scene_normal(f)
            if (
                ("b" in drop and n[2] < -0.9)
                or ("f" in drop and n[2] > 0.9)
                or ("u" in drop and n[1] < -0.9)
                or ("t" in drop and n[1] > 0.9)
                or ("l" in drop and n[0] < -0.9)
                or ("r" in drop and n[0] > 0.9)
            ):
                kill.append(f)
            elif smooth_below is not None and abs(n[1]) < smooth_below:
                f[sm] = 1
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="FACES")
        return faces

    @staticmethod
    def scene_normal(face):
        n = face.normal
        return (n.x, n.z, -n.y)

    def box(self, kind, color, x0, x1, y0, y1, z0, z1, drop="b"):
        self.hull(
            kind,
            color,
            [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)],
            drop,
        )

    def frustum(self, kind, color, x0, x1, y0, y1, z0, z1, inset, drop="b"):
        """Quader, dessen Vorderseite (z1) ringsum um inset kleiner ist: Fase, Verdachung, Füllung."""
        pts = [(x, y, z0) for x in (x0, x1) for y in (y0, y1)]
        pts += [(x, y, z1) for x, y in ((x0 + inset, y0 + inset), (x1 - inset, y0 + inset), (x0 + inset, y1 - inset), (x1 - inset, y1 - inset))]
        self.hull(kind, color, pts, drop)

    def cyl(self, kind, color, cx, cz, r, y0, y1, n=8, r_top=None, drop="", smooth=True):
        r_top = r if r_top is None else r_top
        pts = []
        for i in range(n):
            a = i / n * math.tau + math.pi / n
            pts.append((cx + math.cos(a) * r, y0, cz + math.sin(a) * r))
            pts.append((cx + math.cos(a) * r_top, y1, cz + math.sin(a) * r_top))
        self.hull(kind, color, pts, drop, smooth_below=0.5 if smooth else None)

    def cyl_x(self, kind, color, x0, x1, cy, cz, r, n=8, drop="", smooth=True):
        """Zylinder entlang x (Rohr, Stange)."""
        pts = []
        for i in range(n):
            a = i / n * math.tau + math.pi / n
            for x in (x0, x1):
                pts.append((x, cy + math.cos(a) * r, cz + math.sin(a) * r))
        # glatt: Seitenflächen haben kleine x-Anteile der Normalen; wir markieren alles außer den Kappen
        bm = self.bm(kind)
        col, sm = self.lay(kind)
        verts = [bm.verts.new(V(self.tf(p))) for p in pts]
        res = bmesh.ops.convex_hull(bm, input=verts)
        for f in [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]:
            f[col] = pack(color)
            if abs(self.scene_normal(f)[0]) < 0.5 and smooth:
                f[sm] = 1

    def prism_x(self, kind, color, profile, x0, x1, drop_caps=False):
        """Profil (Liste (z, y)) entlang x von x0 bis x1 gezogen: Gesimse, Leisten, Rinnen."""
        bm = self.bm(kind)
        col, sm = self.lay(kind)
        rings = []
        for x in (x0, x1):
            rings.append([bm.verts.new(V(self.tf((x, y, z)))) for z, y in profile])
        faces = []
        n = len(profile)
        for i in range(n):
            j = (i + 1) % n
            faces.append(bm.faces.new((rings[0][i], rings[1][i], rings[1][j], rings[0][j])))
        if not drop_caps:
            faces.append(bm.faces.new(rings[0]))
            faces.append(bm.faces.new(list(reversed(rings[1]))))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        for f in faces:
            f[col] = pack(color)

    def extrude_y(self, kind, color, outline, y0, y1, drop="u"):
        """Grundriss (Liste (x, z)) von y0 bis y1 hochgezogen: Platten, Erkerteile."""
        bm = self.bm(kind)
        col, sm = self.lay(kind)
        rings = []
        for y in (y0, y1):
            rings.append([bm.verts.new(V(self.tf((x, y, z)))) for x, z in outline])
        faces = []
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            faces.append(bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i])))
        faces.append(bm.faces.new(rings[0]))
        faces.append(bm.faces.new(list(reversed(rings[1]))))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        kill = []
        for f in faces:
            f[col] = pack(color)
            nn = self.scene_normal(f)
            if ("u" in drop and nn[1] < -0.9) or ("b" in drop and nn[2] < -0.9) or ("t" in drop and nn[1] > 0.9):
                kill.append(f)
        if kill:
            bmesh.ops.delete(bm, geom=kill, context="FACES")

    # --------------------------------------------------------------------------------------------- Ausgabe
    def to_export(self):
        out = {}
        stats = 0
        for kind, bm in self.bms.items():
            work = bm.copy()
            col_l, sm_l = work.faces.layers.int.get("col"), work.faces.layers.int.get("smooth")
            faces = [f for f in work.faces if f.is_valid]
            if not faces:
                work.free()
                continue
            # weiche Normalen: je Punkt (gerundet) der Mittelwert der weichen Flächen
            accum = {}
            for f in faces:
                if f[sm_l]:
                    for v in f.verts:
                        key = tuple(round(c, 4) for c in v.co)
                        a = accum.setdefault(key, Vector((0, 0, 0)))
                        a += f.normal * f.calc_area()
            tri = bmesh.ops.triangulate(work, faces=faces, quad_method="BEAUTY", ngon_method="EAR_CLIP")
            pos, nor, cols, idx = [], [], [], []
            lookup = {}
            for f in [f for f in work.faces if f.is_valid]:
                cidx = PALETTE_INDEX(f[col_l])
                base_n = f.normal
                for loop in f.loops:
                    v = loop.vert
                    key = tuple(round(c, 4) for c in v.co)
                    n = base_n
                    if f[sm_l] and key in accum and accum[key].length > 1e-9:
                        n = accum[key].normalized()
                    sn = (n.x, n.z, -n.y)
                    nidx = NORMAL_INDEX(sn)
                    p = (round(v.co.x * 1000), round(v.co.z * 1000), round(-v.co.y * 1000))
                    k = (p, nidx, cidx)
                    if k not in lookup:
                        lookup[k] = len(pos) // 3
                        pos.extend(p)
                        nor.append(nidx)
                        cols.append(cidx)
                    idx.append(lookup[k])
            stats += len(idx) // 3
            out[kind] = {"v": pos, "n": nor, "c": cols, "i": idx}
            work.free()
        return out, stats


def PALETTE_INDEX(c):
    if c not in PALETTE:
        PALETTE.append(c)
    return PALETTE.index(c)


def NORMAL_INDEX(n):
    q = tuple(max(-127, min(127, round(c * 127))) for c in n)
    if q not in NORMALS:
        NORMALS.append(q)
    return NORMALS.index(q)


PARTS: dict[str, Part] = {}
PROFILES: dict[str, dict] = {}


def part(name, note=""):
    p = Part(name, note)
    PARTS[name] = p
    return p


def profile(name, kind, color, pts, smooth=False):
    PROFILES[name] = {"kind": kind, "color": PALETTE_INDEX(pack(color)), "pts": [[round(z * 1000), round(y * 1000)] for z, y in pts], "smooth": smooth}


def arc(cx, cy, r, a0, a1, n):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, cy + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


# ======================================================================================================== Profile
# Je Profil Liste (z, y): z aus der Wand heraus, y nach oben, y = 0 ist die Unterkante des Bauteils.
profile("cornice_altbau", "stone", STONE, [  # Hauptgesims mit Kehle und Platte (Höhe 0,46)
    (0, 0), (0.10, 0), (0.10, 0.05), (0.16, 0.05), (0.16, 0.08), (0.14, 0.10), (0.20, 0.13), (0.26, 0.19), (0.29, 0.25),
    (0.30, 0.30), (0.34, 0.31), (0.34, 0.37), (0.30, 0.40), (0.30, 0.43), (0.0, 0.46),
])
profile("cornice_floor", "stone", STONE, [  # Stockwerksgesims
    (0, 0), (0.07, 0), (0.07, 0.03), (0.10, 0.045), (0.10, 0.12), (0.115, 0.14), (0.115, 0.17), (0, 0.17),
])
profile("cornice_fifties", "stone", STONE, [(0, 0), (0.16, 0), (0.2, 0.05), (0.2, 0.26), (0.23, 0.3), (0, 0.3)])
profile("plinth", "stone", CONCRETE, [(0, 0), (0.05, 0), (0.05, 0.5), (0.025, 0.56), (0, 0.56)])
profile("sill", "stone", STONE, [(0, 0), (0.13, 0), (0.13, 0.025), (0.105, 0.045), (0, 0.075)])
profile("sill_zinc", "metal", ZINC, [(0, 0), (0.11, 0), (0.11, 0.012), (0.10, 0.03), (0, 0.045)])
profile("string_course", "stone", STONE, [(0, 0), (0.05, 0), (0.05, 0.12), (0, 0.12)])
profile("parapet_cap", "metal", ZINC, [(0, 0), (0.12, 0), (0.12, 0.02), (0.1, 0.035), (0, 0.04)])
profile("fascia", "wood", WHITE, [(0, 0), (0.035, 0), (0.035, 0.18), (0, 0.18)])
profile("verge", "wood", WHITE, [(0, 0), (0.035, 0), (0.035, 0.2), (0, 0.2)])
profile("ridge", "tile", (0.82, 0.82, 0.82), [(-0.15, 0), (-0.12, 0.05), (0, 0.11), (0.12, 0.05), (0.15, 0), (0.12, 0.0), (0, 0.075), (-0.12, 0.0)])
profile("sign_trim", "stone", STONE, [(0, 0), (0.1, 0), (0.1, 0.03), (0.06, 0.06), (0, 0.06)])
# Dachrinne: Halbrund (Radius 6,5 cm) mit Wulst, die Öffnung zeigt nach oben; z = Abstand von der Wand, y = 0 Oberkante
_o = arc(0.1, 0.0, 0.065, 180, 360, 6)
_i = arc(0.1, 0.0, 0.055, 360, 180, 6)
profile("gutter", "metal", ZINC, [(z, y) for z, y in _o + _i], smooth=True)

# ========================================================================================================= Fenster
# Maße je Baustil: Öffnung w × h, Tiefe der Nische d (wie in textures/tiles.ts, UPPER_WINDOW / GROUND_OPENINGS)
WIN = {
    "altbau": (1.1875, 2.125, 0.22),
    "fifties": (1.75, 1.375, 0.14),
    "klinker": (1.25, 1.625, 0.18),
    "modern": (3.0, 1.5, 0.12),
    "ground": (1.5, 1.75, 0.2),
}


def ring(p, kind, color, x0, x1, y0, y1, z0, z1, bar, sides="lrtu"):
    """Rechteckiger Rahmen aus vier Leisten; sides: welche Außenseiten sichtbar bleiben (alle: lrtu)."""
    p.box(kind, color, x0, x1, y1 - bar, y1, z0, z1, drop="b" + ("" if "t" in sides else "t"))  # oben
    p.box(kind, color, x0, x1, y0, y0 + bar, z0, z1, drop="b" + ("" if "u" in sides else "u"))  # unten
    p.box(kind, color, x0, x0 + bar, y0 + bar, y1 - bar, z0, z1, drop="btu" + ("" if "l" in sides else "l"))
    p.box(kind, color, x1 - bar, x1, y0 + bar, y1 - bar, z0, z1, drop="btu" + ("" if "r" in sides else "r"))


def handle(p, x, y, z, vertical=True):
    p.box("metal", BRASS, x - 0.012, x + 0.012, y - 0.05, y + 0.05, z, z + 0.035, drop="b")


def window(name, style, variant):
    w, h, d = WIN[style]
    p = part(name, f"Fenster {style} {variant}: Rahmen, Flügel, Sprossen")
    hw = w / 2
    z0 = -d + 0.004
    metal = style == "modern"
    kind, col = ("metal", ALU) if metal else ("wood", WHITE)
    fw = {"altbau": 0.065, "fifties": 0.06, "klinker": 0.06, "modern": 0.04, "ground": 0.06}[style]
    th = {"altbau": 0.09, "fifties": 0.075, "klinker": 0.08, "modern": 0.06, "ground": 0.085}[style]
    z1 = z0 + th
    ring(p, kind, col, -hw, hw, 0, h, z0, z1, fw)
    sb = 0.045  # Flügelholz
    sz0, sz1 = z0 + 0.012, z0 + th - 0.012

    def sash(x0, x1, y0, y1, glaz_h=0, glaz_v=0):
        ring(p, kind, col, x0, x1, y0, y1, sz0, sz1, sb)
        for k in range(1, glaz_v + 1):
            gx = x0 + (x1 - x0) * k / (glaz_v + 1)
            p.box(kind, col, gx - 0.011, gx + 0.011, y0 + sb, y1 - sb, sz0 + 0.012, sz1 - 0.004)
        for k in range(1, glaz_h + 1):
            gy = y0 + (y1 - y0) * k / (glaz_h + 1)
            p.box(kind, col, x0 + sb, x1 - sb, gy - 0.011, gy + 0.011, sz0 + 0.012, sz1 - 0.004)

    inner0, inner1 = fw, h - fw
    if style == "altbau":
        tr = h - h * 0.28  # Kämpfer wie im gemalten Fenster
        p.box(kind, col, -hw + fw, hw - fw, tr - 0.03, tr + 0.03, z0, z1)
        p.box(kind, col, -0.03, 0.03, inner0, tr - 0.03, z0, z1)
        sash(-hw + fw, -0.03, inner0, tr - 0.03, glaz_h=1 if variant == "b" else 0, glaz_v=1 if variant == "b" else 0)
        sash(0.03, hw - fw, inner0, tr - 0.03, glaz_h=1 if variant == "b" else 0, glaz_v=1 if variant == "b" else 0)
        # Oberlicht: zwei Sprossen wie gemalt
        for f in (0.33, 0.66):
            gx = -hw + w * f
            p.box(kind, col, gx - 0.012, gx + 0.012, tr + 0.03, h - fw, z0 + 0.012, z1 - 0.01)
        if variant == "b":
            p.box(kind, col, -hw + fw, hw - fw, tr + (h - tr) / 2 - 0.012, tr + (h - tr) / 2 + 0.012, z0 + 0.012, z1 - 0.01)
        handle(p, -0.045, tr * 0.5 + 0.1, z1)
        handle(p, 0.045, tr * 0.5 + 0.1, z1)
        # Wetterschenkel unten
        p.box(kind, col, -hw + fw, hw - fw, inner0, inner0 + 0.07, z1 - 0.015, z1 + 0.015)
    elif style == "fifties":
        mx = -hw + w * 0.64
        p.box(kind, col, mx - 0.03, mx + 0.03, inner0, inner1, z0, z1)
        sash(-hw + fw, mx - 0.03, inner0, inner1, glaz_h=1 if variant == "b" else 0)
        sash(mx + 0.03, hw - fw, inner0, inner1, glaz_v=1 if variant == "b" else 0)
        handle(p, mx - 0.05, h * 0.5, z1)
    elif style == "klinker":
        tr = h - h * 0.3
        p.box(kind, col, -hw + fw, hw - fw, tr - 0.03, tr + 0.03, z0, z1)
        p.box(kind, col, -0.03, 0.03, inner0, tr - 0.03, z0, z1)
        if variant == "a":
            sash(-hw + fw, -0.03, inner0, tr - 0.03)
            sash(0.03, hw - fw, inner0, tr - 0.03)
        else:
            sash(-hw + fw, -0.03, inner0, tr - 0.03, glaz_h=1, glaz_v=0)
            sash(0.03, hw - fw, inner0, tr - 0.03, glaz_h=1, glaz_v=0)
        p.box(kind, col, -0.03, 0.03, tr + 0.03, inner1, z0, z1)
        if variant == "b":
            gx = -hw + w * 0.25
            p.box(kind, col, gx - 0.012, gx + 0.012, tr + 0.03, inner1, z0 + 0.012, z1 - 0.01)
            gx = hw - w * 0.25
            p.box(kind, col, gx - 0.012, gx + 0.012, tr + 0.03, inner1, z0 + 0.012, z1 - 0.01)
        handle(p, -0.045, tr * 0.5, z1)
    elif style == "modern":
        n = 3 if variant == "a" else 4
        step = (w - 2 * fw) / n
        for k in range(1, n):
            mx = -hw + fw + step * k
            p.box(kind, col, mx - 0.02, mx + 0.02, inner0, inner1, z0, z1)
        if variant == "b":
            p.box(kind, col, -hw + fw, hw - fw, h * 0.72 - 0.02, h * 0.72 + 0.02, z0, z1)
        # ein Kippflügel steht etwas vor
        k = 1
        x0 = -hw + fw + step * k + 0.02
        ring(p, kind, col, x0, x0 + step - 0.04, inner0 + 0.02, inner1 - 0.02, z1 - 0.005, z1 + 0.03, 0.03)
        p.box("metal", STEEL, x0 + 0.1, x0 + 0.1 + 0.16, h * 0.5 - 0.01, h * 0.5 + 0.01, z1 + 0.03, z1 + 0.05)
    else:  # ground
        tr = h - 0.45
        p.box(kind, col, -hw + fw, hw - fw, tr - 0.03, tr + 0.03, z0, z1)
        p.box(kind, col, -0.03, 0.03, inner0, tr - 0.03, z0, z1)
        sash(-hw + fw, -0.03, inner0, tr - 0.03)
        sash(0.03, hw - fw, inner0, tr - 0.03)
        handle(p, -0.045, tr * 0.5, z1)
        if variant == "b":
            # Schutzgitter aus Eisenstäben vor der Nische
            zg = z1 + 0.02
            for k in range(7):
                gx = -hw + 0.1 + (w - 0.2) * k / 6
                p.box("metal", IRON, gx - 0.011, gx + 0.011, 0.12, h - 0.1, zg, zg + 0.022, drop="btu")
            for gy in (0.12, h * 0.5, h - 0.1):
                p.box("metal", IRON, -hw + 0.08, hw - 0.08, gy - 0.015, gy + 0.015, zg - 0.005, zg + 0.03, drop="b")


for _s in ("altbau", "fifties", "klinker", "modern"):
    for _v in ("a", "b"):
        window(f"win_{_s}_{_v}", _s, _v)
for _v in ("a", "b"):
    window(f"win_ground_{_v}", "ground", _v)


# ====================================================================================== Faschen, Stürze, Fensterbänke
def pediment(p, kind, color, x0, x1, y0, rise, z1, thick=0.07, mode="tri"):
    """Giebelfeld über einer Verdachung: Dreieck oder Segmentbogen, Vorderseite bei z1."""
    if mode == "tri":
        pts = [(x0, y0, 0), (x1, y0, 0), ((x0 + x1) / 2, y0 + rise, 0), (x0, y0, z1), (x1, y0, z1), ((x0 + x1) / 2, y0 + rise, z1)]
        p.hull(kind, color, pts, drop="bu")
    else:
        cx = (x0 + x1) / 2
        r = ((x1 - x0) / 2) ** 2 / (2 * rise) + rise / 2
        cy = y0 + rise - r
        pts = []
        for i in range(0, 9):
            a = math.asin(((x1 - x0) / 2) / r)
            ang = -a + 2 * a * i / 8
            pts.append((cx + math.sin(ang) * r, cy + math.cos(ang) * r))
        for z in (0, z1):
            p.hull(kind, color, [(x, y, z) for x, y in pts] + [(x0, y0, z), (x1, y0, z)], drop="bu") if z == z1 else None
        p.hull(kind, color, [(x, y, zz) for x, y in pts for zz in (0, z1)] + [(x0, y0, 0), (x1, y0, 0), (x0, y0, z1), (x1, y0, z1)], drop="bu")


def sill_part(p, kind, color, w, d, z_out=0.12, console=True):
    hw = w / 2
    p.box(kind, color, -hw - 0.07, hw + 0.07, -0.06, 0.012, -d + 0.01, z_out, drop="b")
    if console:
        for sx in (-1, 1):
            cx = sx * (hw - 0.08)
            p.hull("stone", STONE, [(cx - 0.05, -0.06, 0), (cx + 0.05, -0.06, 0), (cx - 0.05, -0.06, z_out - 0.01), (cx + 0.05, -0.06, z_out - 0.01), (cx - 0.04, -0.27, 0), (cx + 0.04, -0.27, 0)], drop="bu")


def surround_altbau(name, w, h, d, variant):
    p = part(name, f"Stuck-Fasche {variant}, Verdachung, Schlussstein und Fensterbank mit Konsolen")
    hw = w / 2
    fb = 0.13
    for sx in (-1, 1):
        x0, x1 = (hw, hw + fb) if sx > 0 else (-hw - fb, -hw)
        p.frustum("stone", STONE, x0, x1, -0.0, h + 0.0, 0, 0.05, 0.015, drop="bu")
    # Sturz mit Gesims
    p.frustum("stone", STONE, -hw - fb, hw + fb, h, h + 0.15, 0, 0.055, 0.015, drop="bu")
    p.box("stone", STONE, -hw - fb - 0.07, hw + fb + 0.07, h + 0.15, h + 0.21, 0, 0.12)
    p.box("stone", STONE, -hw - fb - 0.1, hw + fb + 0.1, h + 0.21, h + 0.25, 0, 0.14)
    for sx in (-1, 1):  # Konsolen unter der Verdachung
        cx = sx * (hw + fb + 0.0)
        p.hull("stone", STONE, [(cx - 0.05, h + 0.15, 0), (cx + 0.05, h + 0.15, 0), (cx - 0.05, h + 0.15, 0.115), (cx + 0.05, h + 0.15, 0.115), (cx - 0.04, h - 0.1, 0), (cx + 0.04, h - 0.1, 0)], drop="bu")
    if variant == "b":
        pediment(p, "stone", STONE, -hw - fb - 0.1, hw + fb + 0.1, h + 0.25, 0.32, 0.075, mode="tri")
    elif variant == "c":
        pediment(p, "stone", STONE, -hw - fb - 0.1, hw + fb + 0.1, h + 0.25, 0.24, 0.075, mode="seg")
    # Schlussstein
    p.hull("stone", STONE, [(-0.06, h - 0.08, 0), (0.06, h - 0.08, 0), (-0.09, h + 0.21, 0), (0.09, h + 0.21, 0), (-0.05, h - 0.08, 0.085), (0.05, h - 0.08, 0.085), (-0.08, h + 0.21, 0.09), (0.08, h + 0.21, 0.09)], drop="b")
    sill_part(p, "stone", STONE, w, d)


def surround_klinker(name, w, h, d, variant):
    p = part(name, "Sturz aus Werkstein mit Schlussstein und Fensterbank")
    hw = w / 2
    p.box("stone", STONE, -hw - 0.12, hw + 0.12, h, h + 0.17, 0, 0.045, drop="bu")
    p.box("stone", STONE, -hw - 0.05, -hw, 0, h, -0.0, 0.03, drop="bu")
    p.box("stone", STONE, hw, hw + 0.05, 0, h, 0.0, 0.03, drop="bu")
    p.hull("stone", STONE, [(-0.05, h - 0.02, 0), (0.05, h - 0.02, 0), (-0.07, h + 0.17, 0), (0.07, h + 0.17, 0), (-0.04, h - 0.02, 0.07), (0.04, h - 0.02, 0.07), (-0.06, h + 0.17, 0.07), (0.06, h + 0.17, 0.07)])
    sill_part(p, "stone", STONE, w, d, 0.1, console=False)


def surround_fifties(name, w, h, d, variant):
    p = part(name, "Betonrahmen schlicht mit Fensterbank")
    hw = w / 2
    p.box("stone", STONE, -hw - 0.1, hw + 0.1, h, h + 0.1, 0, 0.07, drop="bu")
    p.box("stone", STONE, -hw - 0.1, -hw, -0.0, h, 0, 0.03, drop="bu")
    p.box("stone", STONE, hw, hw + 0.1, -0.0, h, 0, 0.03, drop="bu")
    sill_part(p, "stone", STONE, w, d, 0.1, console=False)


def surround_modern(name, w, h, d, variant):
    p = part(name, "Fensterbank aus Zink")
    hw = w / 2
    p.box("metal", ZINC, -hw - 0.02, hw + 0.02, -0.04, 0.012, -d + 0.01, 0.07)


for _v in ("a", "b", "c"):
    surround_altbau(f"sur_altbau_{_v}_up", WIN["altbau"][0], WIN["altbau"][1], WIN["altbau"][2], _v)
    surround_altbau(f"sur_altbau_{_v}_gr", WIN["ground"][0], WIN["ground"][1], WIN["ground"][2], _v)
surround_klinker("sur_klinker_up", WIN["klinker"][0], WIN["klinker"][1], WIN["klinker"][2], "a")
surround_klinker("sur_klinker_gr", WIN["ground"][0], WIN["ground"][1], WIN["ground"][2], "a")
surround_fifties("sur_fifties_up", WIN["fifties"][0], WIN["fifties"][1], WIN["fifties"][2], "a")
surround_fifties("sur_fifties_gr", WIN["ground"][0], WIN["ground"][1], WIN["ground"][2], "a")
surround_modern("sur_modern_up", WIN["modern"][0], WIN["modern"][1], WIN["modern"][2], "a")
surround_modern("sur_modern_gr", WIN["ground"][0], WIN["ground"][1], WIN["ground"][2], "a")


# ====================================================================================== Läden, Rollkästen, Gitter
def shutters(name, style, leaf):
    w, h, d = WIN[style]
    p = part(name, "Fensterläden offen, an die Wand geklappt, mit Lamellen")
    hw = w / 2
    for sx in (-1, 1):
        x0 = sx * (hw + 0.03) if sx > 0 else -(hw + 0.03) - leaf
        x1 = x0 + leaf
        ring(p, "wood", WHITE, x0, x1, 0.02, h - 0.02, 0.0, 0.035, 0.05)
        n = int((h - 0.2) / 0.075)
        for k in range(n):
            y = 0.07 + k * ((h - 0.16) / n)
            p.hull("wood", WHITE, [(x0 + 0.045, y, 0.0), (x1 - 0.045, y, 0.0), (x0 + 0.045, y + 0.055, 0.0), (x1 - 0.045, y + 0.055, 0.0), (x0 + 0.045, y + 0.02, 0.03), (x1 - 0.045, y + 0.02, 0.03), (x0 + 0.045, y + 0.06, 0.012), (x1 - 0.045, y + 0.06, 0.012)])


shutters("shutters_altbau", "altbau", 0.58)
shutters("shutters_klinker", "klinker", 0.62)
shutters("shutters_ground", "ground", 0.72)


def rollbox(name, w):
    p = part(name, "Rollladenkasten über dem Fenster mit Führungsschienen")
    hw = w / 2 + 0.05
    p.frustum("wood", WHITE, -hw, hw, 0, 0.24, 0, 0.12, 0.02, drop="bu")
    for sx in (-1, 1):
        p.box("metal", ALU, sx * (w / 2 - 0.0) - 0.02, sx * (w / 2 - 0.0) + 0.02, -1.0, 0, -0.02, 0.012, drop="btu")


rollbox("rollbox_fifties", WIN["fifties"][0])
rollbox("rollbox_klinker", WIN["klinker"][0])
rollbox("rollbox_modern", WIN["modern"][0])


def french_rail(name, w):
    p = part(name, "Französischer Balkon: Geländer vor dem Fenster")
    hw = w / 2 + 0.06
    z0 = 0.01
    p.box("metal", IRON, -hw, hw, 0.9, 0.95, z0, z0 + 0.04)
    p.box("metal", IRON, -hw, hw, 0.12, 0.16, z0, z0 + 0.03)
    n = int((2 * hw) / 0.11)
    for k in range(n + 1):
        x = -hw + (2 * hw) * k / n
        p.box("metal", IRON, x - 0.009, x + 0.009, 0.16, 0.9, z0 + 0.005, z0 + 0.023, drop="btu")
        if k % 2 == 0:
            p.cyl("metal", IRON, x, z0 + 0.016, 0.035, 0.46, 0.5, n=6)
    for sx in (-1, 1):
        p.box("metal", IRON, sx * hw - 0.02, sx * hw + 0.02, 0.1, 0.97, z0, z0 + 0.05)


french_rail("french_up_altbau", WIN["altbau"][0])
french_rail("french_up_fifties", WIN["fifties"][0])
french_rail("french_up_ground", WIN["ground"][0])


def cellar(name):
    p = part(name, "Kellerfenster mit Gitter in einer Nische des Sockels")
    w, h = 0.8, 0.46
    p.box("stone", STONE, -w / 2 - 0.07, w / 2 + 0.07, 0, h + 0.07, 0, 0.035, drop="bu")
    p.box("glass", GLASS, -w / 2, w / 2, 0.035, h, 0.0, 0.01, drop="b")
    ring(p, "wood", WHITE, -w / 2, w / 2, 0.035, h, 0.012, 0.045, 0.04)
    for k in range(5):
        x = -w / 2 + 0.06 + (w - 0.12) * k / 4
        p.box("metal", IRON, x - 0.008, x + 0.008, 0.04, h - 0.005, 0.05, 0.066, drop="btu")
    p.box("metal", IRON, -w / 2, w / 2, 0.2, 0.22, 0.045, 0.07)


cellar("cellar_grate")


# ==================================================================================================== Haustüren
def door_altbau(name, variant):
    w, h, d = 1.3125, 2.625, 0.34
    hw = w / 2
    p = part(name, f"Gründerzeit-Flügeltür {variant}: Füllungen, Oberlicht mit Gitter, Portal, Stufen")
    zb = -d + 0.04
    leaf_top = 2.02
    # Türblätter
    for sx in (-1, 1):
        x0, x1 = (0.005, hw - 0.04) if sx > 0 else (-hw + 0.04, -0.005)
        ring(p, "accent", WHITE, x0, x1, 0.0, leaf_top, zb, zb + 0.055, 0.1)
        mid = 1.0 if variant == "a" else 0.8
        p.box("accent", WHITE, x0 + 0.1, x1 - 0.1, mid - 0.05, mid + 0.05, zb, zb + 0.055)
        ys = [(0.12, mid - 0.05), (mid + 0.05, leaf_top - 0.1)] if variant == "a" else [(0.12, 0.75), (0.85, 1.35), (1.45, leaf_top - 0.1)]
        for y0, y1 in ys:
            p.frustum("accent", WHITE, x0 + 0.1, x1 - 0.1, y0, y1, zb, zb + 0.07, 0.035, drop="b")
    p.box("accent", WHITE, -hw, hw, leaf_top - 0.06, leaf_top + 0.06, zb, zb + 0.06)  # Kämpfer
    p.box("glass", GLASS, -hw + 0.04, hw - 0.04, leaf_top + 0.06, h - 0.04, zb + 0.02, zb + 0.03, drop="b")
    ring(p, "accent", WHITE, -hw, hw, leaf_top + 0.06, h, zb, zb + 0.06, 0.05)
    for k in range(1, 6):  # Gitter im Oberlicht
        x = -hw + w * k / 6
        p.box("metal", IRON, x - 0.008, x + 0.008, leaf_top + 0.1, h - 0.04, zb + 0.06, zb + 0.075, drop="btu")
    p.cyl_x("metal", IRON, -hw + 0.04, hw - 0.04, leaf_top + 0.34, zb + 0.07, 0.012, n=5)
    p.box("metal", BRASS, 0.07, 0.095, 0.9, 1.15, zb + 0.055, zb + 0.08)  # Griffstange
    p.box("metal", BRASS, -0.095, -0.07, 0.9, 1.15, zb + 0.055, zb + 0.08)
    # Schwelle und Stufen
    p.box("stone", STONE, -hw - 0.15, hw + 0.15, 0, 0.05, -d, 0.0, drop="b")
    p.box("stone", STONE, -hw - 0.35, hw + 0.35, 0, 0.12, 0.0, 0.3, drop="b")
    p.box("stone", STONE, -hw - 0.5, hw + 0.5, 0, 0.06, 0.3, 0.52, drop="b")
    # Portal: Pilaster, Kämpfer, Gebälk, Verdachung
    for sx in (-1, 1):
        x0, x1 = (hw, hw + 0.2) if sx > 0 else (-hw - 0.2, -hw)
        p.frustum("stone", STONE, x0 - (0 if sx < 0 else 0), x1, 0.0, h + 0.02, 0, 0.09, 0.02, drop="bu")
        cx = (x0 + x1) / 2
        p.box("stone", STONE, cx - 0.14, cx + 0.14, 0.05, 0.3, 0, 0.13)  # Sockel
        p.box("stone", STONE, cx - 0.13, cx + 0.13, h - 0.14, h + 0.1, 0, 0.12)  # Kapitell
    p.box("stone", STONE, -hw - 0.3, hw + 0.3, h + 0.1, h + 0.3, 0, 0.14)
    p.box("stone", STONE, -hw - 0.36, hw + 0.36, h + 0.3, h + 0.38, 0, 0.26)
    if variant == "b":
        pediment(p, "stone", STONE, -hw - 0.36, hw + 0.36, h + 0.38, 0.3, 0.12, mode="tri")
    p.hull("stone", STONE, [(-0.07, h - 0.02, 0), (0.07, h - 0.02, 0), (-0.1, h + 0.3, 0), (0.1, h + 0.3, 0), (-0.06, h - 0.02, 0.1), (0.06, h - 0.02, 0.1), (-0.09, h + 0.3, 0.14), (0.09, h + 0.3, 0.14)])


door_altbau("door_altbau_a", "a")
door_altbau("door_altbau_b", "b")


def door_plain(name, kind):
    w, h, d = 1.3125, 2.625, 0.34
    hw = w / 2
    p = part(name, f"Haustür {kind}: Blatt, Zarge, Vordach")
    zb = -d + 0.04
    if kind == "modern":
        ring(p, "metal", ALU, -hw + 0.02, hw - 0.02, 0.0, h - 0.02, zb, zb + 0.07, 0.06)
        p.box("glass", GLASS, -hw + 0.08, hw - 0.08, 0.06, h - 0.08, zb + 0.025, zb + 0.035, drop="b")
        p.box("metal", STEEL, hw - 0.2, hw - 0.17, 0.85, 1.55, zb + 0.07, zb + 0.12)
        p.box("metal", ALU, -hw + 0.08, hw - 0.08, 1.0, 1.04, zb + 0.015, zb + 0.05)
    else:
        ring(p, "wood", WHITE, -hw + 0.02, hw - 0.02, 0.0, h - 0.02, zb, zb + 0.08, 0.07)
        p.frustum("accent", WHITE, -hw + 0.09, hw - 0.09, 0.1, 1.5 if kind == "fifties" else 1.15, zb, zb + 0.07, 0.03)
        p.box("glass", GLASS, -0.22, 0.22, 1.62, h - 0.12, zb + 0.02, zb + 0.04, drop="b")
        ring(p, "accent", WHITE, -0.26, 0.26, 1.6, h - 0.1, zb + 0.02, zb + 0.075, 0.035)
        if kind == "klinker":
            p.frustum("accent", WHITE, -hw + 0.09, hw - 0.09, 1.2, 1.55, zb, zb + 0.07, 0.03)
        p.box("metal", BRASS, hw - 0.17, hw - 0.14, 0.95, 1.2, zb + 0.07, zb + 0.11)
    p.box("stone", CONCRETE, -hw - 0.1, hw + 0.1, 0, 0.05, -d, 0.0, drop="b")
    p.box("stone", CONCRETE, -hw - 0.3, hw + 0.3, 0, 0.1, 0.0, 0.4, drop="b")
    if kind == "klinker":
        for sx in (-1, 1):
            x0, x1 = (hw, hw + 0.12) if sx > 0 else (-hw - 0.12, -hw)
            p.box("stone", STONE, x0, x1, 0, h + 0.05, 0, 0.05, drop="bu")
        p.box("stone", STONE, -hw - 0.12, hw + 0.12, h, h + 0.18, 0, 0.06, drop="bu")
        p.frustum("roofing", ZINC, -hw - 0.25, hw + 0.25, h + 0.2, h + 0.26, 0, 0.8, 0.01, drop="b")
        for sx in (-1, 1):
            p.box("metal", IRON, sx * (hw + 0.2) - 0.012, sx * (hw + 0.2) + 0.012, h + 0.0, h + 0.2, 0.7, 0.72, drop="")
    else:
        cw = hw + (0.55 if kind == "fifties" else 0.45)
        p.box("stone" if kind == "fifties" else "glass", CONCRETE if kind == "fifties" else GLASS, -cw, cw, h + 0.14, h + (0.26 if kind == "fifties" else 0.17), 0, 1.05, drop="b")
        if kind == "modern":
            p.box("metal", ALU, -cw, cw, h + 0.12, h + 0.14, 0, 1.05)
            p.box("metal", ALU, -cw, cw, h + 0.1, h + 0.2, 1.03, 1.06, drop="b")
            for sx in (-1, 1):
                p.box("metal", STEEL, sx * (cw - 0.1) - 0.012, sx * (cw - 0.1) + 0.012, h + 0.12, h + 0.55, 0.0, 0.02, drop="b")
                p.cyl("metal", STEEL, sx * (cw - 0.05), 1.0, 0.012, h + 0.02, h + 0.14, n=5)
        else:
            for sx in (-1, 1):
                p.cyl("metal", IRON, sx * (cw - 0.06), 0.96, 0.014, h + 0.0, h + 0.14, n=5)


door_plain("door_fifties", "fifties")
door_plain("door_modern", "modern")
door_plain("door_klinker", "klinker")


def gate_wood(name):
    w, h, d = 2.5, 2.8125, 0.24
    hw = w / 2
    p = part(name, "Holztor mit Bohlen, Querstreben und Bändern")
    zb = -d + 0.04
    for sx in (-1, 1):
        x0, x1 = (0.01, hw - 0.04) if sx > 0 else (-hw + 0.04, -0.01)
        n = 6
        bw = (x1 - x0) / n
        for k in range(n):
            p.box("accent", WHITE, x0 + k * bw + 0.004, x0 + (k + 1) * bw - 0.004, 0.0, h - 0.04, zb, zb + 0.05, drop="btu")
        for y in (0.3, h - 0.45):
            p.box("accent", WHITE, x0, x1, y, y + 0.14, zb + 0.05, zb + 0.08)
        p.hull("accent", WHITE, [(x0, 0.3, zb + 0.08), (x1, h - 0.45 + 0.14, zb + 0.08), (x0, 0.44, zb + 0.08), (x1, h - 0.45, zb + 0.08), (x0, 0.3, zb + 0.05), (x1, h - 0.45 + 0.14, zb + 0.05), (x0, 0.44, zb + 0.05), (x1, h - 0.45, zb + 0.05)], drop="b")
        hx = 0.0 if sx > 0 else 0.0
        for y in (0.36, h - 0.38):
            p.box("metal", IRON, x0 if sx > 0 else x1 - 0.5, x0 + 0.5 if sx > 0 else x1, y - 0.03, y + 0.03, zb + 0.08, zb + 0.095)
    p.box("metal", IRON, -0.06, -0.04, 1.0, 1.35, zb + 0.05, zb + 0.09)
    p.box("metal", IRON, 0.04, 0.06, 1.0, 1.35, zb + 0.05, zb + 0.09)
    for sx in (-1, 1):
        x0, x1 = (hw, hw + 0.18) if sx > 0 else (-hw - 0.18, -hw)
        p.box("stone", STONE, x0, x1, 0, h + 0.1, 0, 0.06, drop="bu")
    p.box("stone", STONE, -hw - 0.18, hw + 0.18, h, h + 0.2, 0, 0.08, drop="bu")


gate_wood("gate_wood")


# ====================================================================================================== Balkone
def balcony_iron(name, w, lo=False):
    p = part(name, "Gusseisen-Balkon: Steinplatte mit Konsolen, Geländer mit Stäben")
    hw = w / 2
    dep = 0.9
    p.frustum("stone", STONE, -hw, hw, -0.14, 0.0, 0, dep, 0.0, drop="b")
    p.box("stone", STONE, -hw - 0.02, hw + 0.02, -0.14, 0.0, dep - 0.0, dep + 0.0)
    for cx in (-hw + 0.18, 0.0, hw - 0.18):
        p.hull("stone", STONE, [(cx - 0.06, -0.14, 0), (cx + 0.06, -0.14, 0), (cx - 0.06, -0.14, dep - 0.15), (cx + 0.06, -0.14, dep - 0.15), (cx - 0.05, -0.55, 0), (cx + 0.05, -0.55, 0)], drop="bu")
    top, bot = 1.0, 0.07
    # Handlauf und Fußleiste rundum
    p.box("metal", IRON, -hw, hw, top - 0.04, top + 0.01, dep - 0.04, dep + 0.01, drop="bt")
    p.box("metal", IRON, -hw, hw, bot, bot + 0.04, dep - 0.04, dep)
    for sx in (-1, 1):
        x = sx * (hw - 0.02)
        p.box("metal", IRON, x - 0.02, x + 0.02, top - 0.04, top + 0.01, 0.0, dep, drop="bt")
        p.box("metal", IRON, x - 0.02, x + 0.02, bot, bot + 0.04, 0.0, dep)
    if lo:
        for k in range(5):
            x = -hw + 0.04 + (w - 0.08) * k / 4
            p.box("metal", IRON, x - 0.012, x + 0.012, bot, top - 0.04, dep - 0.03, dep, drop="btu")
        for sx in (-1, 1):
            p.box("metal", IRON, sx * (hw - 0.02) - 0.01, sx * (hw - 0.02) + 0.01, bot, top - 0.04, 0.0, dep, drop="btu")
        return
    n = int((w - 0.08) / 0.11)
    for k in range(n + 1):
        x = -hw + 0.04 + (w - 0.08) * k / n
        p.box("metal", IRON, x - 0.008, x + 0.008, bot + 0.04, top - 0.04, dep - 0.025, dep - 0.009, drop="btu")
        if k % 3 == 1:
            p.cyl("metal", IRON, x, dep - 0.017, 0.035, 0.46, 0.5, n=6)
    m = int((dep - 0.04) / 0.11)
    for sx in (-1, 1):
        x = sx * (hw - 0.02)
        for k in range(1, m + 1):
            z = 0.0 + (dep - 0.04) * k / m
            p.box("metal", IRON, x - 0.008, x + 0.008, bot + 0.04, top - 0.04, z - 0.008, z + 0.008, drop="tu")


for _w in (2.0, 2.6, 3.2):
    balcony_iron(f"balcony_iron_{int(_w * 10)}", _w)
    balcony_iron(f"balcony_iron_{int(_w * 10)}_lo", _w, lo=True)


def balcony_slab(name, w):
    p = part(name, "Beton-Balkon: Platte mit aufgekantetem Rand, Stahlgeländer mit Glas")
    hw = w / 2
    dep = 1.2
    p.box("stone", CONCRETE, -hw, hw, -0.2, -0.0, 0, dep)
    p.box("stone", CONCRETE, -hw, hw, 0.0, 0.1, dep - 0.08, dep, drop="bu")
    p.box("glass", GLASS, -hw + 0.04, hw - 0.04, 0.12, 1.02, dep - 0.035, dep - 0.025, drop="b")
    for sx in (-1, 1):
        p.box("glass", GLASS, sx * (hw - 0.035) - 0.005, sx * (hw - 0.035) + 0.005, 0.12, 1.02, 0.0, dep - 0.08, drop="")
        p.box("metal", STEEL, sx * hw - 0.02, sx * hw + 0.02, 0.1, 1.06, dep - 0.05, dep, drop="b")
        p.box("metal", STEEL, sx * (hw - 0.035) - 0.015, sx * (hw - 0.035) + 0.015, 1.02, 1.06, 0.0, dep - 0.05, drop="b")
    p.box("metal", STEEL, -hw, hw, 1.02, 1.06, dep - 0.05, dep)


for _w in (2.0, 2.6, 3.2):
    balcony_slab(f"balcony_slab_{int(_w * 10)}", _w)


# ======================================================================================================== Erker
def erker(name):
    p = part(name, "Erker: dreiseitig, Brüstung, Fenster mit Rahmen, Zinkdach")
    fw, dep = 1.5, 0.75
    outline = [(-fw / 2, dep), (fw / 2, dep), (fw / 2 + 0.5, 0.0), (-fw / 2 - 0.5, 0.0)]
    base_y, par_h, top_y = 0.0, 0.8, 3.15
    # Konsole unter dem Erker
    p.extrude_y("stone", STONE, [(x * 0.96, z) for x, z in outline], -0.0, 0.0 + 0.001, drop="")
    p.hull("stone", STONE, [(-fw / 2 - 0.5, 0, 0), (fw / 2 + 0.5, 0, 0), (-fw / 2, 0, dep), (fw / 2, 0, dep), (-0.15, -0.45, 0.05), (0.15, -0.45, 0.05)], drop="bt")
    # Körper: Brüstung (Putz), Pfeiler, Fenster, Gesims
    facets = [((-fw / 2, dep), (fw / 2, dep)), ((fw / 2, dep), (fw / 2 + 0.5, 0.0)), ((-fw / 2 - 0.5, 0.0), (-fw / 2, dep))]
    for (ax, az), (bx, bz) in facets:
        ln = math.hypot(bx - ax, bz - az)
        ang = math.atan2(-(bz - az), bx - ax)  # Drehung um y, die x auf die Seite legt
        cx, cz = (ax + bx) / 2, (az + bz) / 2
        p.push(ang, cx, 0.0, cz)
        hl = ln / 2
        p.frustum("stone", STONE, -hl, hl, 0.02, par_h, -0.02, 0.05, 0.0, drop="")
        p.box("stone", STONE, -hl, -hl + 0.09, par_h, top_y - 0.1, -0.0, 0.07, drop="")
        p.box("stone", STONE, hl - 0.09, hl, par_h, top_y - 0.1, -0.0, 0.07, drop="")
        p.box("glass", GLASS, -hl + 0.09, hl - 0.09, par_h + 0.04, top_y - 0.14, 0.005, 0.015, drop="")
        ring(p, "wood", WHITE, -hl + 0.09, hl - 0.09, par_h, top_y - 0.1, 0.0, 0.07, 0.055)
        p.box("wood", WHITE, -0.025, 0.025, par_h + 0.05, top_y - 0.15, 0.0, 0.07)
        ty = par_h + (top_y - par_h) * 0.72
        p.box("wood", WHITE, -hl + 0.09, hl - 0.09, ty - 0.025, ty + 0.025, 0.0, 0.07)
        p.box("stone", STONE, -hl, hl, top_y - 0.1, top_y + 0.05, 0.0, 0.13, drop="")
        p.pop()
    # Dach: flache Haube aus Zink
    pts = [(x, top_y + 0.05, z) for x, z in [(-fw / 2 - 0.55, -0.05), (fw / 2 + 0.55, -0.05), (fw / 2 + 0.05, dep + 0.1), (-fw / 2 - 0.05, dep + 0.1)]]
    roof = [(0, top_y + 0.62, 0.35)]
    p.hull("roofing", ZINC, pts + [(x, top_y + 0.05 + 0.0, z) for x, _, z in pts] + roof, drop="bu")
    p.box("metal", ZINC, -0.1, 0.1, top_y + 0.6, top_y + 0.8, 0.31, 0.39, drop="")


erker("erker_altbau")


# =============================================================================================== Läden und Schilder
def shopfront(name, style):
    p = part(name, f"Schaufenster-Rahmen {style}: Pfosten, Sturz, Sockel, Mittelpfosten")
    ow, oh, ox, oy, d = 2.75, 2.375, 0.0, 0.125, 0.14
    hw = ow / 2
    kind, col = ("wood", WHITE) if style == "wood" else ("metal", ALU)
    z0 = -d + 0.005
    ring(p, kind, col, -hw, hw, oy, oy + oh, z0, z0 + 0.075, 0.07)
    p.box(kind, col, -0.03, 0.03, oy + 0.07, oy + oh - 0.07, z0, z0 + 0.07)
    if style == "wood":
        p.frustum("accent", WHITE, -hw + 0.07, hw - 0.07, oy + 0.07, oy + 0.62, z0, z0 + 0.075, 0.04)
        p.box("metal", ZINC, -hw, hw, oy + 0.62, oy + 0.65, z0, z0 + 0.09, drop="b")
    else:
        p.box(kind, col, -hw + 0.07, hw - 0.07, oy + 0.07, oy + 0.3, z0, z0 + 0.06)
    p.box("metal", STEEL, 0.17, 0.2, 0.9, 1.5, z0 + 0.075, z0 + 0.13)  # Türgriff-Platz (nur an Türfeldern genutzt)
    # Rollladenschiene als Sturzleiste
    p.box("stone", STONE, -hw - 0.0, hw + 0.0, oy + oh, oy + oh + 0.09, -0.01, 0.06, drop="bu")


shopfront("shopfront_wood", "wood")
shopfront("shopfront_alu", "alu")


def awning_arm(name):
    p = part(name, "Markisen-Gelenkarm mit Wandplatte")
    p.box("metal", IRON, -0.03, 0.03, -0.12, 0.06, 0.0, 0.025)
    for dx in (-0.012, 0.012):
        # zwei Streben vom Kasten (y 0, z 0.03) zur Vorderkante (y -0.55, z 1.5), mit Knick
        p.hull("metal", IRON, [(dx - 0.006, 0.0, 0.02), (dx + 0.006, 0.0, 0.02), (dx - 0.006, -0.01, 0.8), (dx + 0.006, -0.01, 0.8), (dx - 0.006, -0.03, 0.8), (dx + 0.006, -0.03, 0.8)], drop="")
        p.hull("metal", IRON, [(dx - 0.006, -0.01, 0.78), (dx + 0.006, -0.01, 0.78), (dx - 0.006, -0.56, 1.5), (dx + 0.006, -0.56, 1.5), (dx - 0.006, -0.58, 1.5), (dx + 0.006, -0.58, 1.5)], drop="")
    p.cyl_x("metal", IRON, -0.0, 0.0, -0.57, 1.5, 0.02, n=5)


awning_arm("awning_arm")


def sign_bracket(name):
    p = part(name, "Ausleger: Wandplatte mit zwei Armen und Schnörkel für ein Schild")
    p.box("metal", IRON, -0.05, 0.05, -0.15, 0.7, 0.0, 0.02)
    for y in (0.05, 0.55):
        p.box("metal", IRON, -0.012, 0.012, y - 0.012, y + 0.012, 0.0, 0.8, drop="b")
    for pts in ([arc(0.4, 0.3, 0.25, 90, 270, 6)],):
        pass
    p.hull("metal", IRON, [(-0.01, 0.05, 0.02), (0.01, 0.05, 0.02), (-0.01, 0.35, 0.02), (0.01, 0.35, 0.02), (-0.01, 0.05, 0.35), (0.01, 0.05, 0.35)], drop="b")
    for y in (0.05, 0.55):
        p.cyl("metal", IRON, 0.0, 0.8, 0.018, y - 0.0, y + 0.0 + 0.0, n=5, drop="")
        p.hull("metal", IRON, [(-0.012, y - 0.07, 0.8), (0.012, y - 0.07, 0.8), (-0.012, y + 0.07, 0.8), (0.012, y + 0.07, 0.8)], drop="")


sign_bracket("sign_bracket")


def sign_lamp(name):
    p = part(name, "Schwanenhals-Leuchte über dem Ladenschild")
    p.box("metal", IRON, -0.03, 0.03, -0.02, 0.1, 0.0, 0.015)
    p.hull("metal", IRON, [(-0.01, 0.05, 0.01), (0.01, 0.05, 0.01), (-0.01, 0.2, 0.2), (0.01, 0.2, 0.2), (-0.01, 0.16, 0.2), (0.01, 0.16, 0.2)], drop="")
    p.hull("metal", ZINC, [(-0.07, 0.12, 0.2), (0.07, 0.12, 0.2), (-0.035, 0.2, 0.2), (0.035, 0.2, 0.2), (-0.07, 0.12, 0.34), (0.07, 0.12, 0.34), (-0.035, 0.2, 0.3), (0.035, 0.2, 0.3)], drop="")


sign_lamp("sign_lamp")


# =============================================================================================== Fassadenkleinteile
def quoin(name, long_first):
    p = part(name, "Eckquader: L-Stück, das um die Ecke greift (Ursprung: Eckpunkt am Ende der Kante)")
    a, b = (0.58, 0.32) if long_first else (0.32, 0.58)
    hgt = 0.34
    p.box("stone", STONE, -a, 0.04, 0.0, hgt, 0.0, 0.04, drop="bu")
    p.box("stone", STONE, 0.0, 0.04, 0.0, hgt, -b, 0.0, drop="bu")


quoin("quoin_a", True)
quoin("quoin_b", False)


def ac_wall():
    p = part("ac_wall", "Klimagerät an der Wand mit Lüfter und Leitung")
    p.frustum("accent", (0.9, 0.9, 0.87), -0.39, 0.39, -0.26, 0.26, 0.0, 0.28, 0.02)
    # Lüfter: Ring und drei Streben auf der Vorderseite
    for k in range(10):
        a0, a1 = k / 10 * math.tau, (k + 1) / 10 * math.tau
        r0, r1 = 0.17, 0.2
        p.hull("metal", IRON, [(-0.1 + math.cos(a0) * r0, math.sin(a0) * r0, 0.275), (-0.1 + math.cos(a1) * r0, math.sin(a1) * r0, 0.275), (-0.1 + math.cos(a0) * r1, math.sin(a0) * r1, 0.275), (-0.1 + math.cos(a1) * r1, math.sin(a1) * r1, 0.275), (-0.1 + math.cos(a0) * r0, math.sin(a0) * r0, 0.292), (-0.1 + math.cos(a1) * r0, math.sin(a1) * r0, 0.292), (-0.1 + math.cos(a0) * r1, math.sin(a0) * r1, 0.292), (-0.1 + math.cos(a1) * r1, math.sin(a1) * r1, 0.292)], drop="")
    for i in range(3):
        a = i / 3 * math.pi + 0.3
        c, s = math.cos(a), math.sin(a)
        p.hull("metal", IRON, [(-0.1 + c * 0.19, s * 0.19, 0.28), (-0.1 - c * 0.19, -s * 0.19, 0.28), (-0.1 + c * 0.19, s * 0.19 + 0.012, 0.29), (-0.1 - c * 0.19, -s * 0.19 + 0.012, 0.29)], drop="")
    p.box("metal", IRON, 0.18, 0.34, -0.2, 0.2, 0.28, 0.292)
    p.box("metal", IRON, 0.28, 0.32, -0.62, -0.25, 0.0, 0.05, drop="b")


ac_wall()


def dish(name):
    p = part(name, "Satellitenschüssel mit Arm und Empfangskopf")
    n = 14
    r = 0.34
    for i in range(n):
        a0, a1 = i / n * math.tau, (i + 1) / n * math.tau
        # flache Schale: Rand tiefer als die Mitte (Öffnung zeigt nach +z)
        p.hull("accent", (0.9, 0.9, 0.86), [(0, 0, 0.0), (math.cos(a0) * r, math.sin(a0) * r, 0.06), (math.cos(a1) * r, math.sin(a1) * r, 0.06), (0, 0, 0.012), (math.cos(a0) * r * 0.97, math.sin(a0) * r * 0.97, 0.072), (math.cos(a1) * r * 0.97, math.sin(a1) * r * 0.97, 0.072)], drop="")
    p.hull("metal", IRON, [(-0.012, 0, 0.0), (0.012, 0, 0.0), (-0.012, 0.0, 0.3), (0.012, 0.0, 0.3), (-0.012, -r * 0.5, 0.12), (0.012, -r * 0.5, 0.12)], drop="")
    p.box("metal", IRON, -0.03, 0.03, -0.42, -0.36, 0.28, 0.34, drop="")
    p.box("metal", IRON, -0.02, 0.02, -0.3, 0.0, -0.1, -0.06, drop="")


dish("dish")


def flowerbox(name, w):
    p = part(name, "Blumenkasten mit Erde und Pflanzen")
    p.frustum("wood", (0.55, 0.36, 0.24), -w / 2, w / 2, 0.0, 0.17, 0.0, 0.2, 0.0, drop="bt")
    p.box("plant", SOIL, -w / 2 + 0.02, w / 2 - 0.02, 0.15, 0.17, 0.02, 0.18, drop="bu")
    n = int(w / 0.22)
    for k in range(n):
        x = -w / 2 + 0.12 + (w - 0.24) * k / max(1, n - 1)
        col = (0.78, 0.18, 0.22) if k % 3 == 0 else ((0.9, 0.78, 0.2) if k % 3 == 1 else (0.9, 0.9, 0.92))
        p.hull("plant", LEAF, [(x - 0.1, 0.17, 0.1), (x + 0.1, 0.17, 0.1), (x - 0.12, 0.3, 0.1), (x + 0.12, 0.3, 0.1), (x, 0.4, 0.1), (x, 0.28, 0.0), (x, 0.28, 0.2)], drop="u")
        p.hull("plant", col, [(x - 0.05, 0.36, 0.1), (x + 0.05, 0.36, 0.1), (x, 0.43, 0.1), (x, 0.38, 0.05), (x, 0.38, 0.15)], drop="u")


flowerbox("flowerbox", 1.0)


def wall_lamp(name):
    p = part(name, "Wandleuchte am Hauseingang")
    p.box("metal", IRON, -0.03, 0.03, -0.05, 0.05, 0.0, 0.02, drop="b")
    p.box("metal", IRON, -0.012, 0.012, -0.012, 0.012, 0.02, 0.1, drop="b")
    p.hull("metal", IRON, [(-0.07, 0.0, 0.1), (0.07, 0.0, 0.1), (-0.07, 0.0, 0.2), (0.07, 0.0, 0.2), (-0.09, 0.2, 0.09), (0.09, 0.2, 0.09), (-0.09, 0.2, 0.21), (0.09, 0.2, 0.21)], drop="")
    p.box("glass", (0.95, 0.9, 0.7), -0.06, 0.06, 0.02, 0.18, 0.11, 0.19, drop="")


wall_lamp("wall_lamp")


def bell_plate(name):
    p = part(name, "Klingeltafel mit sechs Knöpfen")
    p.box("metal", STEEL, -0.07, 0.07, 0.0, 0.34, 0.0, 0.02, drop="b")
    for k in range(6):
        y = 0.04 + k * 0.052
        p.box("metal", BRASS, -0.02, 0.02, y, y + 0.03, 0.02, 0.03, drop="b")
        p.box("accent", (0.9, 0.9, 0.86), 0.025, 0.06, y + 0.005, y + 0.025, 0.02, 0.024, drop="b")


bell_plate("bell_plate")


def pipe_parts():
    p = part("pipe_1m", "Fallrohr, ein Meter (wird in der Höhe gestreckt)")
    p.cyl("metal", ZINC, 0.0, 0.0, 0.045, 0.0, 1.0, n=8)
    p = part("pipe_clamp", "Rohrschelle mit Wandhalter")
    p.cyl("metal", IRON, 0.0, 0.0, 0.056, 0.0, 0.035, n=8)
    p.box("metal", IRON, -0.012, 0.012, 0.0, 0.035, -0.09, -0.04, drop="")
    p = part("pipe_knee", "Fallrohr-Knie am Boden mit Auslauf")
    p.cyl("metal", ZINC, 0.0, 0.0, 0.048, 0.0, 0.18, n=8)
    p.hull("metal", ZINC, [(-0.048, 0.0, 0.0), (0.048, 0.0, 0.0), (-0.048, 0.0, 0.13), (0.048, 0.0, 0.13), (-0.048, 0.1, 0.0), (0.048, 0.1, 0.0), (-0.048, 0.1, 0.0), (-0.048, 0.0, 0.0)], drop="")
    p = part("pipe_head", "Wasserfangkasten am Rinnenende")
    p.hull("metal", ZINC, [(-0.1, -0.2, -0.0), (0.1, -0.2, 0.0), (-0.1, 0.0, 0.0), (0.1, 0.0, 0.0), (-0.07, -0.2, 0.11), (0.07, -0.2, 0.11), (-0.1, 0.0, 0.14), (0.1, 0.0, 0.14)], drop="b")
    p = part("gutter_hook", "Rinnenhalter")
    p.box("metal", IRON, -0.012, 0.012, -0.01, 0.0, -0.0, 0.14, drop="")
    p.box("metal", IRON, -0.012, 0.012, -0.075, -0.06, 0.0, 0.14, drop="")
    p.box("metal", IRON, -0.012, 0.012, -0.075, 0.0, 0.126, 0.14, drop="")


pipe_parts()


# ========================================================================================================== Dach
def chimney(name, kind):
    p = part(name, f"Schornstein {kind}: Backstein oder Putz, Kappe, Topf, Bleieinfassung")
    if kind == "a":
        p.hull("stone", BRICK, [(x, y, z) for x in (-0.27, 0.27) for y in (-0.2, 1.0) for z in (-0.35, 0.35)], drop="u")
        for y0, y1, e in ((0.84, 0.92, 0.04), (0.92, 1.0, 0.07)):
            p.box("stone", BRICK, -0.27 - e, 0.27 + e, y0, y1, -0.35 - e, 0.35 + e, drop="u")
        p.box("stone", CONCRETE, -0.36, 0.36, 1.0, 1.08, -0.44, 0.44, drop="u")
        p.cyl("stone", TERRA, 0.0, 0.0, 0.11, 1.08, 1.32, n=8, r_top=0.1)
        p.cyl("stone", TERRA, 0.0, 0.0, 0.135, 1.3, 1.34, n=8)
        p.box("roofing", ZINC, -0.33, 0.33, -0.03, 0.03, -0.42, 0.42, drop="u")
    elif kind == "b":
        p.hull("stone", BRICK, [(x, y, z) for x in (-0.55, 0.55) for y in (-0.2, 1.1) for z in (-0.3, 0.3)], drop="u")
        p.box("stone", CONCRETE, -0.62, 0.62, 1.1, 1.18, -0.37, 0.37, drop="u")
        for cx in (-0.28, 0.28):
            p.cyl("stone", TERRA, cx, 0.0, 0.1, 1.18, 1.4, n=8)
            p.cyl("stone", TERRA, cx, 0.0, 0.125, 1.38, 1.42, n=8)
        p.box("roofing", ZINC, -0.6, 0.6, -0.03, 0.03, -0.38, 0.38, drop="u")
    else:
        p.hull("stone", (0.84, 0.82, 0.76), [(x, y, z) for x in (-0.3, 0.3) for y in (-0.2, 1.05) for z in (-0.3, 0.3)], drop="u")
        p.box("stone", CONCRETE, -0.36, 0.36, 1.05, 1.1, -0.36, 0.36, drop="u")
        p.hull("metal", ZINC, [(-0.26, 1.1, -0.26), (0.26, 1.1, -0.26), (-0.26, 1.1, 0.26), (0.26, 1.1, 0.26), (0.0, 1.42, 0.0)], drop="u")
        p.cyl("metal", ZINC, 0.0, 0.0, 0.035, 1.4, 1.5, n=6)
        p.box("roofing", ZINC, -0.34, 0.34, -0.03, 0.03, -0.34, 0.34, drop="u")


chimney("chimney_a", "a")
chimney("chimney_b", "b")
chimney("chimney_c", "c")


def dormer_altbau(name):
    p = part(name, "Stuck-Gaube auf der Mansarde: Fensterrahmen, Faschen, Giebel mit Zinkkappe (liegt über der gemalten Gaube)")
    gw, gh = 1.05, 1.375
    hw = gw / 2
    # Maße der gemalten Gaube: Fenster gw x gh, Rahmen 0.055
    zb = 0.012
    ring(p, "wood", WHITE, -hw, hw, 0.0, gh, zb, zb + 0.07, 0.055)
    p.box("wood", WHITE, -0.025, 0.025, 0.055, gh - 0.055, zb, zb + 0.065)
    ty = gh * 0.7
    p.box("wood", WHITE, -hw + 0.055, hw - 0.055, ty - 0.025, ty + 0.025, zb, zb + 0.065)
    for sx in (-1, 1):
        p.frustum("stone", STONE, sx * hw + (0 if sx > 0 else -0.14), sx * hw + (0.14 if sx > 0 else 0), -0.12, gh + 0.08, 0, 0.09, 0.02, drop="bu")
    p.frustum("stone", STONE, -hw - 0.14, hw + 0.14, gh, gh + 0.14, 0, 0.11, 0.02, drop="bu")
    p.hull("stone", STONE, [(-hw - 0.2, gh + 0.12, 0.0), (hw + 0.2, gh + 0.12, 0.0), (0.0, gh + 0.46, 0.0), (-hw - 0.2, gh + 0.12, 0.13), (hw + 0.2, gh + 0.12, 0.13), (0.0, gh + 0.46, 0.13)], drop="bu")
    p.hull("roofing", ZINC, [(-hw - 0.28, gh + 0.1, 0.0), (hw + 0.28, gh + 0.1, 0.0), (0.0, gh + 0.5, 0.0), (-hw - 0.28, gh + 0.1, 0.2), (hw + 0.28, gh + 0.1, 0.2), (0.0, gh + 0.5, 0.2), (0.0, gh + 0.55, 0.1), (-hw - 0.28, gh + 0.06, 0.2), (hw + 0.28, gh + 0.06, 0.2)], drop="bu")
    sill_part(p, "stone", STONE, gw, 0.0, 0.1, console=False)
    p.hull("stone", STONE, [(-0.06, gh - 0.02, 0), (0.06, gh - 0.02, 0), (-0.08, gh + 0.14, 0), (0.08, gh + 0.14, 0), (-0.05, gh - 0.02, 0.09), (0.05, gh - 0.02, 0.09), (-0.07, gh + 0.14, 0.12), (0.07, gh + 0.14, 0.12)])


dormer_altbau("dormer_altbau")


def dormer_roof(name):
    p = part(name, "Giebelgaube für Ziegeldächer (Ursprung: Vorderkante auf der Dachfläche; Neigung 35 Grad)")
    w, h, depth = 1.3, 1.2, 1.1
    hw = w / 2
    slope = math.tan(math.radians(35))
    # Vorderwand
    p.box("stone", PLASTER, -hw, hw, -0.05, h, -0.06, 0.0, drop="bu")
    zf = 0.0
    ring(p, "wood", WHITE, -0.48 / 2 * 1.6, 0.48 / 2 * 1.6, 0.18, h - 0.15, zf, zf + 0.06, 0.05)
    p.box("glass", GLASS, -0.38, 0.38, 0.23, h - 0.2, zf - 0.005, zf + 0.005, drop="b")
    p.box("wood", WHITE, -0.025, 0.025, 0.23, h - 0.2, zf, zf + 0.055)
    p.box("stone", STONE, -0.43, 0.43, 0.14, 0.18, zf, zf + 0.1, drop="b")
    # Wangen (Dreiecke bis zur Dachfläche)
    for sx in (-1, 1):
        x = sx * hw
        p.hull("stone", PLASTER, [(x - 0.03 * sx, -0.05, 0), (x, -0.05, 0), (x - 0.03 * sx, h + 0.0, 0), (x, h, 0), (x - 0.03 * sx, -0.05 + depth * slope + 0.0, -depth), (x, -0.05 + depth * slope, -depth), (x - 0.03 * sx, h, -depth * 0.0 - 0.02), (x, h, -0.02)], drop="")
    # Dach: Sattel mit Ziegeln, Überstand vorn
    rise = 0.5
    p.hull("tile", (0.85, 0.85, 0.85), [(-hw - 0.12, h, 0.2), (hw + 0.12, h, 0.2), (-hw - 0.12, h, -depth - 0.2), (hw + 0.12, h, -depth - 0.2), (0.0, h + rise, 0.2), (0.0, h + rise, -depth - 0.2)], drop="bu")
    p.hull("wood", WHITE, [(-hw - 0.12, h - 0.08, 0.2), (hw + 0.12, h - 0.08, 0.2), (-hw - 0.12, h, 0.2), (hw + 0.12, h, 0.2), (-hw - 0.12, h - 0.08, 0.17), (hw + 0.12, h - 0.08, 0.17)], drop="bu")
    p.hull("stone", PLASTER, [(-hw, h, 0), (hw, h, 0), (0.0, h + rise - 0.04, 0), (-hw, h, -0.06), (hw, h, -0.06), (0.0, h + rise - 0.04, -0.06)], drop="bu")


dormer_roof("dormer_roof")


def skylight(name):
    p = part(name, "Dachfenster (flach, Ursprung: Mitte unten, z nach außen)")
    w, h = 0.78, 1.18
    p.box("metal", ZINC, -w / 2 - 0.08, w / 2 + 0.08, -0.08, h + 0.08, 0.0, 0.025, drop="b")
    p.box("glass", GLASS, -w / 2, w / 2, 0.0, h, 0.025, 0.045, drop="b")
    ring(p, "metal", ALU, -w / 2, w / 2, 0.0, h, 0.025, 0.06, 0.035)
    p.box("metal", ALU, -w / 2, w / 2, h / 2 - 0.015, h / 2 + 0.015, 0.025, 0.05)


skylight("skylight")


def roof_misc():
    p = part("vent_pipe", "Entlüftungsrohr mit Haube")
    p.cyl("metal", ZINC, 0, 0, 0.055, 0.0, 0.7, n=8)
    p.cyl("metal", ZINC, 0, 0, 0.12, 0.7, 0.74, n=8, r_top=0.03)
    p = part("roof_hatch", "Dachluke")
    p.hull("accent", (0.85, 0.85, 0.82), [(-0.45, 0, -0.45), (0.45, 0, -0.45), (-0.45, 0, 0.45), (0.45, 0, 0.45), (-0.4, 0.45, -0.4), (0.4, 0.45, -0.4), (-0.4, 0.45, 0.4), (0.4, 0.45, 0.4)], drop="u")
    p.box("metal", ZINC, -0.45, 0.45, 0.45, 0.48, -0.45, 0.45, drop="u")
    p = part("ac_roof", "Lüftungsgerät auf dem Dach mit zwei Ventilatoren")
    p.frustum("accent", (0.78, 0.8, 0.8), -0.9, 0.9, 0.0, 0.7, -0.5, 0.5, 0.0, drop="u") if False else p.box("accent", (0.78, 0.8, 0.8), -0.9, 0.9, 0.0, 0.7, -0.5, 0.5, drop="u")
    for cx in (-0.45, 0.45):
        p.cyl("metal", IRON, cx, 0.0, 0.3, 0.7, 0.74, n=10)
        p.cyl("metal", STEEL, cx, 0.0, 0.05, 0.74, 0.78, n=6)
    p.box("metal", ZINC, 0.6, 0.9, 0.7, 1.05, -0.5, 0.5, drop="u")
    p = part("antenna", "Antennenmast mit drei Querstäben")
    p.cyl("metal", ZINC, 0, 0, 0.025, 0.0, 2.6, n=6)
    for k, (y, ln) in enumerate(((1.7, 0.9), (2.0, 1.1), (2.3, 1.2))):
        p.box("metal", ZINC, -ln / 2, ln / 2, y - 0.012, y + 0.012, -0.012, 0.012, drop="")
    p.box("metal", ZINC, -0.35, 0.35, 0.0, 0.03, -0.35, 0.35, drop="u")


roof_misc()


# ======================================================================================================= Ausgabe
def layout_blend():
    """Alle Teile in einer Reihe in einer Blender-Datei, Materialien nach Klasse, Vertexfarben zum Ansehen."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    mats = {}
    for kind in KINDS:
        m = bpy.data.materials.new(kind)
        m.use_nodes = False
        mats[kind] = m
    names = sorted(PARTS)
    cols = 12
    for i, name in enumerate(names):
        p = PARTS[name]
        coll = bpy.data.collections.new(name)
        scene.collection.children.link(coll)
        for kind, bm in p.bms.items():
            work = bm.copy()
            col_l = work.faces.layers.int.get("col")
            sm_l = work.faces.layers.int.get("smooth")
            bmesh.ops.triangulate(work, faces=[f for f in work.faces], quad_method="BEAUTY", ngon_method="EAR_CLIP")
            work.normal_update()
            mesh = bpy.data.meshes.new(f"{name}-{kind}")
            attr = None
            work.to_mesh(mesh)
            attr = mesh.color_attributes.new("farbe", "BYTE_COLOR", "FACE")
            for poly, f in zip(mesh.polygons, work.faces):
                c = f[col_l]
                rgb = (((c >> 16) & 255) / 255, ((c >> 8) & 255) / 255, (c & 255) / 255)
                n = f.normal
                shade = 0.72 + 0.28 * (n.z * 0.5 + 0.5)
                attr.data[poly.index].color = (rgb[0] * shade, rgb[1] * shade, rgb[2] * shade, 1.0)
                poly.use_smooth = bool(f[sm_l])
            mesh.materials.append(mats[kind])
            obj = bpy.data.objects.new(f"{name}:{kind}", mesh)
            obj.location = ((i % cols) * 4.0, (i // cols) * -5.0, 0)
            coll.objects.link(obj)
            work.free()
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))


def export():
    parts_out = {}
    total_tris = 0
    for name in sorted(PARTS):
        mats, tris = PARTS[name].to_export()
        total_tris += tris
        parts_out[name] = {"mats": mats, "tris": tris}
    return {"version": 1, "colors": PALETTE, "normals": [list(n) for n in NORMALS], "profiles": PROFILES, "parts": parts_out}, total_tris


def preview(folder):
    """Rendert jedes Teil von vorn und schräg (Workbench) in einen Ordner, zum Prüfen."""
    import mathutils

    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "VERTEX"
    scene.render.resolution_x = 1100
    scene.render.resolution_y = 800
    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam_data.type = "ORTHO"
    names = sorted(PARTS)
    groups = [names[i : i + 8] for i in range(0, len(names), 8)]
    for gi, group in enumerate(groups):
        idx = [names.index(n) for n in group]
        # eine Gruppe: nur sichtbar, was dazugehört
        for coll in bpy.data.collections:
            coll.hide_render = coll.name not in group
        xs = [(i % 12) * 4.0 for i in idx]
        ys = [(i // 12) * -5.0 for i in idx]
        cx = (min(xs) + max(xs)) / 2
        cy = (min(ys) + max(ys)) / 2
        span = max(max(xs) - min(xs), 6) + 5
        cam_data.ortho_scale = span
        cam.location = (cx + (span * 0.05), cy - 40, 3.0)
        cam.rotation_euler = (math.radians(86), 0, 0)
        scene.render.filepath = str(folder / f"teile-{gi:02d}.png")
        bpy.ops.render.render(write_still=True)
    return len(groups)


def main():
    data, tris = export()
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(data, separators=(",", ":")))
    for name, entry in sorted(data["parts"].items(), key=lambda kv: -kv[1]["tris"])[:12]:
        print(f"  {name}: {entry['tris']} Dreiecke")
    print(f"{len(PARTS)} Teile, {len(PROFILES)} Profile, {tris} Dreiecke, {len(PALETTE)} Farben, {len(NORMALS)} Normalen")
    layout_blend()
    print(f"geschrieben: {OUT_JSON} ({OUT_JSON.stat().st_size // 1024} KB), {OUT_BLEND}")
    if "--preview" in sys.argv:
        folder = sys.argv[sys.argv.index("--preview") + 1]
        print(f"{preview(folder)} Bilder nach {folder}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
