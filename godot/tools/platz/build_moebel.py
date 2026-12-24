#!/usr/bin/env python3
"""Neue Formen am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): Auslagen, Tische, Stühle, Bänke, Poller und das, was an kahlen Wänden hängt.

  PYTHONPATH=<bpy> python3 tools/platz/build_moebel.py --cache=/ordner [--ohne-bild]      danach `godot --headless --path godot --import`

Schreibt assets/platz/strasse/moebel_farbe.webp und moebel_flaeche.webp (Felder zu 1K) und data/platz_moebel.bin (Netze, Ursprung am Boden, x längs,
y hoch, z zur Straße; Format wie platz_fronten.bin). Die alten Netze bleiben, wie sie sind; scripts/platz/strasse/moebel.gd stellt die neuen an
ihre Stelle. `--cache` enthält m/<modell>/ (glTF 1K von Poly Haven, CC0).

Je Ecke: COLOR = Farbton (sRGB) über der Karte, UV = Lage im Feld, UV2.x = Feld, UV2.y = 1 bei Teilen mit durchsichtigem Rand (Schrift, Blätter)."""
import glob
import json
import math
import os
import re
import random
import struct
import sys

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(GODOT, "assets", "platz", "strasse")
SIZE, COLS = 1024, 6
CACHE = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--cache=")), "")
POP = [(196, 44, 40), (34, 92, 150), (230, 178, 40), (52, 128, 84), (214, 108, 40), (240, 236, 226), (60, 62, 70), (150, 60, 104)]

LAYERS = ["lack", "druck", "holz", "stoff"]          # eigene Felder, danach die der Modelle
IMAGES = {}                                         # Feld -> (Farbe, Normale, Rauheit/Metall)


def layer(name):
    if name not in LAYERS:
        LAYERS.append(name)
    return LAYERS.index(name)


# --- Netze --------------------------------------------------------------------------------------------------------------------------

class Net:
    def __init__(self):
        self.v, self.n, self.uv, self.f, self.c, self.l = [], [], [], [], [], []
        self.count = 0

    def add(self, v, n, uv, f, lay, col=(255, 255, 255), cut=0.0):
        v = np.asarray(v, np.float32)
        self.v.append(v)
        self.n.append(np.asarray(n, np.float32))
        self.uv.append(np.asarray(uv, np.float32))
        self.f.append(np.asarray(f, np.int64) + self.count)
        c = np.asarray(col, np.float32)
        self.c.append(np.broadcast_to(c, (len(v), 3)) if c.ndim == 1 else c)
        lay = lay if isinstance(lay, np.ndarray) else np.full(len(v), layer(lay) if isinstance(lay, str) else lay)
        self.l.append(np.stack([lay, np.full(len(v), cut)], 1))
        self.count += len(v)

    def put(self, other, at=(0, 0, 0), yaw=0.0, scale=1.0, tilt=0.0, roll=0.0, col=None):
        """Ein anderes Netz hineinstellen: erst rollen (z), kippen (x), drehen (y), dann verschieben."""
        v, n, uv, l, c, f = other if isinstance(other, tuple) else other.parts()
        cr, sr, ct, st, cy, sy = math.cos(roll), math.sin(roll), math.cos(tilt), math.sin(tilt), math.cos(yaw), math.sin(yaw)
        m = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, ct, -st], [0, st, ct]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
        self.v.append((v * scale @ m.T + np.array(at)).astype(np.float32))
        nn = n / np.asarray(scale if not np.isscalar(scale) else 1.0) @ m.T
        self.n.append((nn / np.maximum(np.linalg.norm(nn, axis=1), 1e-9)[:, None]).astype(np.float32))
        self.uv.append(uv)
        self.l.append(l)
        self.c.append(c if col is None else c * np.asarray(col, np.float32) / 255.0)
        self.f.append(f + self.count)
        self.count += len(v)
        return self

    def parts(self):
        return tuple(np.concatenate(x) for x in (self.v, self.n, self.uv, self.l, self.c, self.f))

    # --- einfache Formen mit weichen Kanten ---

    def box(self, c, s, col=(255, 255, 255), lay="lack", bevel=0.004, yaw=0.0, tilt=0.0, size=1.0):
        """Quader mit schmaler Fase: Die sechs Flächen sind eingerückt, dazwischen laufen Schrägen mit weicher Normale."""
        h = np.array(s, float) / 2
        b = min(bevel, float(h.min()) * 0.6)
        pts, nrm, uv, faces = [], [], [], []
        for ax in range(3):
            i, j = (ax + 1) % 3, (ax + 2) % 3
            for sg in (-1, 1):
                k = len(pts)
                for a, d in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3)
                    p[ax], p[i], p[j] = sg * h[ax], a * (h[i] - b), d * (h[j] - b)
                    pts.append(p)
                    nn = np.zeros(3)
                    nn[ax] = sg
                    nrm.append(nn)
                    uv.append((p[i] / size, -p[j] / size) if ax != 0 else (p[j] / size, -p[i] / size))
                faces += [(k, k + 1, k + 2), (k, k + 2, k + 3)] if sg > 0 else [(k, k + 2, k + 1), (k, k + 3, k + 2)]
        if b > 0:                                               # Schrägen zwischen den Flächen, sie teilen deren Ecken und Normalen
            idx = {}
            for q, (p, nn) in enumerate(zip(pts, nrm)):
                idx[(int(np.abs(nn).argmax()), tuple(np.sign(p).astype(int)))] = q
            for ax in range(3):
                i, j = (ax + 1) % 3, (ax + 2) % 3
                for si in (-1, 1):
                    for sj in (-1, 1):
                        def at(face, along):
                            sg = [0, 0, 0]
                            sg[ax], sg[i], sg[j] = along, si, sj
                            return idx[(face, tuple(sg))]
                        a, b2, c2, d2 = at(i, -1), at(i, 1), at(j, 1), at(j, -1)
                        q = [(a, b2, c2), (a, c2, d2)]
                        want = nrm[a] + nrm[d2]
                        if np.cross(pts[b2] - pts[a], pts[c2] - pts[a]) @ want < 0:
                            q = [(x, z, y) for x, y, z in q]
                        faces += q
        tmp = Net()
        # Blender-Ausrichtung: Dreiecke hier gegen den Uhrzeigersinn, `write` dreht sie für Godot
        tmp.add(pts, nrm, np.array(uv) + 0.5, faces, lay, col)
        return self.put(tmp, c, yaw, tilt=tilt)

    def tube(self, a, b, r, col=(255, 255, 255), n=8, r2=None, lay="lack", caps=False):
        a, b = np.array(a, float), np.array(b, float)
        r2 = r if r2 is None else r2
        d = b - a
        ln = np.linalg.norm(d)
        d /= ln
        s = np.cross(d, (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0))
        s /= np.linalg.norm(s)
        t = np.cross(d, s)
        ang = np.linspace(0, math.tau, n + 1)
        ring = np.cos(ang)[:, None] * s + np.sin(ang)[:, None] * t
        v = np.concatenate([a + ring * r, b + ring * r2])
        uv = np.concatenate([np.stack([ang * r, np.zeros(n + 1)], 1), np.stack([ang * r, np.full(n + 1, -ln)], 1)])
        f = []
        for i in range(n):
            f += [(i, n + 1 + i, i + 1), (i + 1, n + 1 + i, n + 2 + i)]
        self.add(v, np.concatenate([ring, ring]), uv, f, lay, col)
        if caps:
            for p, rr, sg in ((a, r, -1), (b, r2, 1)):
                v = np.concatenate([[p], p + ring * rr])
                g = [(0, i + 1, i + 2) if sg < 0 else (0, i + 2, i + 1) for i in range(n)]
                self.add(v, np.broadcast_to(d * sg, v.shape), np.stack([v[:, 0], v[:, 2]], 1), g, lay, col)
        return self

    def path(self, pts, r, col, n=6, lay="lack"):
        for a, b in zip(pts, pts[1:]):
            self.tube(a, b, r, col, n, lay=lay)
        return self

    def lathe(self, prof, col, n=16, lay="lack", at=(0, 0, 0)):
        """Drehkörper: prof = [(Radius, Höhe)] von unten nach oben, Normale weich, außer an Punkten, die doppelt stehen."""
        prof = np.array(prof, float)
        ang = np.linspace(0, math.tau, n + 1)
        d = np.diff(prof, axis=0)
        ok = np.linalg.norm(d, axis=1) > 1e-6
        seg = np.stack([d[:, 1], -d[:, 0]], 1) / np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None]
        nr = np.zeros_like(prof)
        for i in range(len(prof)):
            for j in (i - 1, i):
                if 0 <= j < len(seg) and ok[j]:
                    nr[i] += seg[j]
        nr /= np.maximum(np.linalg.norm(nr, axis=1), 1e-9)[:, None]
        v = np.concatenate([np.stack([np.cos(ang) * r, np.full(n + 1, y), np.sin(ang) * r], 1) for r, y in prof]) + np.array(at)
        nn = np.concatenate([np.stack([np.cos(ang) * a, np.full(n + 1, b), np.sin(ang) * a], 1) for a, b in nr])
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(d, axis=1))])
        uv = np.concatenate([np.stack([ang * max(prof[:, 0].max(), 0.01), np.full(n + 1, -q)], 1) for q in ln])
        f = []
        for i in range(len(prof) - 1):
            if ok[i]:
                for k in range(n):
                    a, b = i * (n + 1) + k, (i + 1) * (n + 1) + k
                    f += [(a, b, a + 1), (a + 1, b, b + 1)]
        self.add(v, nn, uv, f, lay, col)
        return self

    def card(self, at, w, h, cell, yaw=0.0, tilt=0.0, roll=0.0, lay="druck", cut=1.0, col=(255, 255, 255), both=False):
        """Bild auf einer Fläche: cell = (x0, y0, x1, y1) im Feld, 0..1 von oben links."""
        x0, y0, x1, y1 = cell
        for back in ((False, True) if both else (False,)):
            t = Net()
            p = [(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)]
            t.add(p, [(0, 0, -1 if back else 1)] * 4, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)], [(0, 2, 1), (0, 3, 2)] if back else [(0, 1, 2), (0, 2, 3)], lay, col, cut)
            self.put(t, at, yaw, tilt=tilt, roll=roll)
        return self


# --- Modelle von Poly Haven ---------------------------------------------------------------------------------------------------------

_DOCS = {}


def doc(model):
    if model not in _DOCS:
        path = glob.glob(os.path.join(CACHE, "m", model, "*.gltf"))[0]
        _DOCS[model] = (path, json.load(open(path)))
    return _DOCS[model]


def images_of(model, material):
    path, d = doc(model)
    m = next(x for x in d["materials"] if x["name"] == material)
    pbr = m.get("pbrMetallicRoughness", {})

    def pic(t):
        if not t:
            return None
        return os.path.join(os.path.dirname(path), d["images"][d["textures"][t["index"]]["source"]]["uri"])
    IMAGES[f"{model}/{material}"] = (pic(pbr.get("baseColorTexture")), pic(m.get("normalTexture")), pic(pbr.get("metallicRoughnessTexture")))


def ph(model, tris, only=None, drop=(), center=True, spin=0.0):
    """Modell laden, auf etwa `tris` Dreiecke vereinfachen, Ursprung unten in der Mitte. Nur Teile, deren Name mit `only` beginnt."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path, _ = doc(model)
    bpy.ops.import_scene.gltf(filepath=path)
    obs = [o for o in bpy.data.objects if o.type == "MESH" and (only is None or o.name.startswith(only)) and not any(o.name.startswith(d) for d in drop)]
    have = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
    net = Net()
    for o in obs:
        if have > tris:
            o.modifiers.new("d", "DECIMATE").ratio = tris / have
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = e.to_mesh()
        me.calc_loop_triangles()
        mw = np.array(o.matrix_world)
        nw = np.linalg.inv(mw[:3, :3]).T
        co = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3]
        lv = np.array([t.vertices for t in me.loop_triangles])
        ll = np.array([t.loops for t in me.loop_triangles])
        lm = np.array([t.material_index for t in me.loop_triangles])
        cn = np.array([c.vector for c in me.corner_normals]) @ nw.T
        uvl = np.empty(len(me.loops) * 2)
        me.uv_layers[0].data.foreach_get("uv", uvl)
        uvl = uvl.reshape(-1, 2)
        for mi in np.unique(lm):
            mat = me.materials[mi].name.split(".")[0]
            images_of(model, mat)
            sel = lm == mi
            vi, li = lv[sel].reshape(-1), ll[sel].reshape(-1)
            rows = np.concatenate([co[vi], cn[li], uvl[li]], 1).round(5)
            u, inv = np.unique(rows, axis=0, return_inverse=True)
            v, n = u[:, [0, 2, 1]] * [1, 1, -1], u[:, [3, 5, 4]] * [1, 1, -1]
            net.add(v, n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None], np.stack([u[:, 6], 1 - u[:, 7]], 1), inv.reshape(-1, 3), f"{model}/{mat}")
        e.to_mesh_clear()
    v, n, uv, l, c, f = net.parts()
    if center:
        lo, hi = v.min(0), v.max(0)
        v = v - np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2], np.float32)
    out = Net()
    out.put((v, n, uv, l, c, f), yaw=spin)
    got = out.parts()
    print(f"  {model}{'/' + str(only) if only else ''}: {have} -> {len(got[5])} Dreiecke, Maße {(got[0].max(0) - got[0].min(0)).round(2)}")
    return got


def size_of(part):
    return part[0].max(0) - part[0].min(0)


# --- Eigene Felder ------------------------------------------------------------------------------------------------------------------

FONTS = ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]


def font(size, serif=False):
    names = ["/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"] if serif else FONTS
    return ImageFont.truetype(next(f for f in names + FONTS if os.path.exists(f)), size)


def noise(rng, size, step):
    """Kachelbares weiches Rauschen 0..1."""
    small = rng.random((size // step, size // step)).astype(np.float32)
    im = Image.fromarray(np.tile(small, (3, 3)), "F").resize((size * 3, size * 3), Image.BICUBIC)
    return np.clip(np.asarray(im)[size:2 * size, size:2 * size], 0, 1)


def normal_of(h, strong):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strong
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strong
    z = np.sqrt(1 + dx * dx + dy * dy)
    return np.dstack([-dx / z * 0.5 + 0.5, dy / z * 0.5 + 0.5])


def blur(a, r):
    """Kastenfilter mit Halbmesser r."""
    for ax in (0, 1):
        c = np.cumsum(np.pad(a, [(r + 1, r) if k == ax else (0, 0) for k in (0, 1)]), ax, dtype=np.float64)
        a = (np.take(c, range(2 * r + 1, c.shape[ax]), ax) - np.take(c, range(0, c.shape[ax] - 2 * r - 1), ax)) / (2 * r + 1)
    return a


CELLS = {}


def bushes(plants, u, count=16):
    """Volle Stauden aus den gerenderten Pflanzen: mehrere übereinander, bei den meisten Blüten (aus dem Bild des Sauerklees) in einer Farbe."""
    import colorsys
    rng = random.Random(12)
    pics = []
    for p in plants:
        t = Image.open(p).convert("RGBA")
        a = np.asarray(t).astype(np.float32)
        g = a[:, :, :3].mean(2, keepdims=True)
        a[:, :, :3] = np.clip((g + (a[:, :, :3] - g) * 1.55) * 1.3, 0, 255)       # der helle Himmel beim Rendern hat die Blätter grau gemacht
        t = Image.fromarray(a.astype(np.uint8), "RGBA")
        pics.append(t.crop(t.getchannel("A").point(lambda v: 255 * (v > 90)).getbbox()))
    clover = Image.open(plants[-1]).convert("RGBA")
    x0, y0, x1, y1 = clover.getchannel("A").point(lambda v: 255 * (v > 90)).getbbox()
    head = clover.crop((x0 + int((x1 - x0) * 0.45), y0, x1, y0 + int((y1 - y0) * 0.17)))
    base = np.asarray(head).astype(np.float32)
    hues = [(0.98, 0.85, 0.85), (0.0, 0.0, 1.05), (0.13, 0.85, 1.0), (0.78, 0.6, 0.8), (0.93, 0.45, 1.0), (0.05, 0.85, 1.0)]
    for i in range(count):
        t = Image.new("RGBA", (u, u), (0, 0, 0, 0))
        green = [0, 2, 4, 6, 7, 11, 5, 11][i % 8]
        for k in range(7):
            q = pics[green]
            w = int(u * rng.uniform(0.42, 0.62))
            h = min(int(w * q.height / q.width), int(u * 0.75))
            q = q.resize((w, h), Image.LANCZOS)
            if k % 2:
                q = q.transpose(Image.FLIP_LEFT_RIGHT)
            light = 0.62 + 0.38 * k / 6
            q = Image.merge("RGBA", [c.point(lambda v, f=light: int(v * f)) for c in q.split()[:3]] + [q.getchannel("A")])
            t.alpha_composite(q, (int((u - w) / 2 + rng.uniform(-0.17, 0.17) * u), int(u - h - rng.uniform(0, 0.2) * u * (6 - k) / 6)))
        if i % 8 not in (1, 6):
            hue, sat, val = hues[i % 6]
            lum = base[:, :, :3].max(2, keepdims=True) / 255
            tint = np.array(colorsys.hsv_to_rgb(hue, sat, 1.0)) * 255 * val
            heads = Image.fromarray(np.dstack([np.clip(lum * tint, 0, 255), base[:, :, 3]]).astype(np.uint8), "RGBA")
            mask = np.asarray(t.getchannel("A")) > 120
            cols = [x for x in range(u) if mask[:, x].sum() > u * 0.12]
            for _ in range(26):
                w = int(u * rng.uniform(0.12, 0.19))
                q = heads.resize((w, int(w * heads.height / heads.width)), Image.LANCZOS).rotate(rng.uniform(-40, 40), expand=True)
                x = rng.choice(cols)
                top = int(np.argmax(mask[:, x]))                          # auf den Blättern sitzen sie, nicht in der Luft
                y = top + rng.uniform(-0.05, 0.22) * u
                t.alpha_composite(q, (int(np.clip(x - w / 2, 0, u - w * 1.4)), int(max(y - w / 2, 0))))
        yield t


def paint_print(plants):
    """Feld `druck`: Tafeln, Zeitungen, Preisschilder, Socken, Drahtgitter und Pflanzen, 8 x 8 Zellen zu 128 Pixel."""
    im = Image.new("RGBA", (SIZE * 2, SIZE * 2), (0, 0, 0, 0))
    u = SIZE * 2 // 8
    rng = random.Random(4)

    def cell(name, x, y, w, h, paint, bg=(0, 0, 0, 0)):
        t = Image.new("RGBA", (w * u, h * u), bg)
        paint(ImageDraw.Draw(t), w * u, h * u, t)
        im.paste(t, (x * u, y * u))
        e = 0.003
        CELLS[name] = (x / 8 + e, y / 8 + e, (x + w) / 8 - e, (y + h) / 8 - e)

    def chalk(title, lines):
        def paint(d, w, h, t):
            d.rectangle((0, 0, w, h), (30, 33, 32, 255))
            for _ in range(60):                                  # weggewischte Kreide
                x, y = rng.uniform(0, w), rng.uniform(0, h)
                d.ellipse((x - 60, y - 14, x + 60, y + 14), (38, 41, 40, 255))
            f = font(int(w * 0.13), True)
            d.text((w / 2, h * 0.09), title, (238, 232, 214, 255), f, "mm")
            d.line((w * 0.2, h * 0.16, w * 0.8, h * 0.155), (226, 178, 74, 255), 5)
            for i, (a, b) in enumerate(lines):
                y = h * (0.26 + i * 0.125)
                g = font(int(w * 0.078), True)
                col = [(236, 232, 220, 255), (240, 206, 110, 255), (178, 214, 204, 255)][i % 3]
                d.text((w * 0.08, y), a, col, g, "lm")
                d.text((w * 0.93, y), b, (236, 232, 220, 255), g, "rm")
            n = np.asarray(t).astype(np.float32)
            grain = np.random.default_rng(3).random((h, w, 1)) * 0.35 + 0.65       # Kreide ist körnig
            n[:, :, :3] = 32 + (n[:, :, :3] - 32) * grain
            t.paste(Image.fromarray(n.astype(np.uint8), "RGBA"))
        return paint
    cell("tafel0", 0, 0, 2, 3, chalk("Heute", [("Linsensuppe", "5,90"), ("Reibekuchen", "7,50"), ("Bauernsalat", "8,20"), ("Kaffee", "2,80"), ("Kuchen", "3,60")]))
    cell("tafel1", 2, 0, 2, 3, chalk("Frisch", [("Brot 1 kg", "4,40"), ("Croissant", "1,90"), ("Brezel", "1,20"), ("Käsekuchen", "3,40"), ("Kakao", "3,10")]))
    cell("tafel2", 4, 0, 2, 3, chalk("Angebot", [("Kölsch 0,2", "2,20"), ("Frikadelle", "3,50"), ("Halver Hahn", "5,80"), ("Limo", "2,60"), ("Heute", "ab 17 h")]))

    def paper(title, col):
        def paint(d, w, h, t):
            d.rectangle((0, 0, w, h), (222, 217, 203, 255))
            d.rectangle((0, 0, w, h * 0.17), col)
            d.text((w / 2, h * 0.085), title, (245, 242, 232, 255), font(int(w * 0.125), True), "mm")
            d.rectangle((w * 0.06, h * 0.22, w * 0.94, h * 0.3), (40, 40, 42, 255))
            d.rectangle((w * 0.06, h * 0.34, w * 0.62, h * 0.66), (120 + rng.randrange(60), 126, 128, 255))
            d.polygon([(w * 0.06, h * 0.66), (w * 0.3, h * 0.46), (w * 0.45, h * 0.6), (w * 0.62, h * 0.5), (w * 0.62, h * 0.66)], (70, 84, 74, 255))
            for i in range(11):
                d.line((w * 0.66, h * (0.35 + i * 0.03), w * 0.94, h * (0.35 + i * 0.03)), (130, 126, 118, 255), 3)
            for c in range(3):
                for i in range(9):
                    d.line((w * (0.06 + c * 0.305), h * (0.71 + i * 0.03), w * (0.33 + c * 0.305), h * (0.71 + i * 0.03)), (130, 126, 118, 255), 3)
        return paint
    for i, (t, c) in enumerate((("Veedels-Kurier", (150, 28, 30, 255)), ("Südstadt-Bote", (24, 52, 98, 255)), ("Torblatt", (34, 34, 38, 255)), ("Rhein-Woche", (30, 92, 72, 255)))):
        cell(f"zeitung{i}", 6 + i % 2, i // 2, 1, 1, paper(t, c))

    def price(txt, small, bg, fg):
        def paint(d, w, h, t):
            d.rounded_rectangle((4, 4, w - 4, h - 4), 12, bg)
            d.text((w / 2, h * 0.25), small, fg, font(int(min(h * 0.2, w * 0.86 / len(small) / 0.66))), "mm")
            d.text((w / 2, h * 0.64), txt, fg, font(int(w * 0.92 / max(len(txt), 3) / 0.62)), "mm")
        return paint
    cell("preis0", 6, 2, 1, 1, lambda d, w, h, t: [price("2,99", "jedes Teil", (240, 206, 50, 255), (170, 24, 24, 255))(d, w, h, t)])
    cell("preis1", 7, 2, 1, 1, lambda d, w, h, t: [price("5 €", "3 Paar", (196, 34, 32, 255), (250, 244, 226, 255))(d, w, h, t)])

    def wire(d, w, h, t):
        for i in range(0, w, 32):
            d.line((i, 0, i, h), (190, 194, 196, 255), 4)
            d.line((0, i, w, i), (190, 194, 196, 255), 4)
    cell("draht", 0, 3, 1, 1, wire)

    def sock(col, band, dots):
        def paint(d, w, h, t):
            for off, k in ((w * 0.1, 0.82), (0, 1.0)):
                c = tuple(int(v * k) for v in col) + (255,)
                x = w * 0.2 + off
                d.rounded_rectangle((x, h * 0.06, x + w * 0.3, h * 0.72), 20, c)
                d.rounded_rectangle((x, h * 0.54, x + w * 0.58, h * 0.8), 46, c)
                d.rectangle((x, h * 0.06, x + w * 0.3, h * 0.17), tuple(int(v * k) for v in band) + (255,))
                for i in range(5):
                    if dots:
                        d.ellipse((x + w * 0.06 + (i % 2) * w * 0.12, h * (0.24 + i * 0.09), x + w * 0.12 + (i % 2) * w * 0.12, h * (0.24 + i * 0.09) + w * 0.06), band + (255,))
                    else:
                        d.rectangle((x, h * (0.24 + i * 0.1), x + w * 0.3, h * (0.27 + i * 0.1)), band + (255,))
            d.rounded_rectangle((w * 0.16, 0, w * 0.64, h * 0.12), 8, (232, 228, 216, 255))
            d.text((w * 0.4, h * 0.06), "3 PAAR", (50, 50, 54, 255), font(int(h * 0.07)), "mm")
        return paint
    socks = [((44, 48, 60), (196, 60, 50), 0), ((206, 200, 186), (60, 84, 120), 0), ((150, 44, 48), (232, 220, 200), 1), ((48, 96, 84), (226, 190, 70), 1),
             ((54, 56, 60), (120, 124, 130), 0), ((206, 140, 50), (60, 50, 46), 1)]
    for i, s in enumerate(socks):
        cell(f"socke{i}", 1 + i, 3, 1, 1, sock(*s))

    def label(name, col, col2):
        def paint(d, w, h, t):
            d.rectangle((0, 0, w, h), col)
            d.ellipse((w * 0.12, h * 0.36, w * 0.88, h * 0.94), col2)
            d.text((w / 2, h * 0.2), name, (246, 242, 230, 255), font(int(w * 0.15)), "mm")
            d.rectangle((0, h * 0.95, w, h), (240, 236, 220, 255))
        return paint
    packs = [("PUTZI", (32, 88, 156, 255), (236, 196, 60, 255)), ("Glanz+", (196, 48, 42, 255), (244, 240, 228, 255)), ("Leuchti", (52, 136, 88, 255), (240, 224, 120, 255)),
             ("Kerzen", (112, 54, 96, 255), (230, 190, 200, 255)), ("SPIEL", (226, 138, 34, 255), (60, 110, 170, 255)), ("Seife", (92, 150, 170, 255), (240, 240, 236, 255))]
    for i, p in enumerate(packs):
        cell(f"pack{i}", i, 4, 1, 1, label(*p))
    for i, t in enumerate(bushes(plants, u)):
        x, y = i % 8, 5 + i // 8
        im.paste(t, (x * u, y * u))
        CELLS[f"pflanze{i}"] = (x / 8 + 0.002, y / 8 + 0.002, (x + 1) / 8 - 0.002, (y + 1) / 8 - 0.002)
    # Farbe über den Rand hinausziehen, sonst haben Blätter in der Ferne dunkle Säume
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[:, :, :3] * (a[:, :, 3:] / 255), a[:, :, 3] / 255
    fill, w = rgb.copy(), al.copy()
    for r in (2, 4, 8, 16):
        bw = blur(w, r)
        bc = np.dstack([blur(fill[:, :, k], r) for k in range(3)])
        use = (w < 0.02) & (bw > 1e-4)
        fill[use], w[use] = (bc / np.maximum(bw, 1e-6)[:, :, None])[use], 1.0
    solid = al > 0.02
    fill[solid] = a[:, :, :3][solid]
    return Image.fromarray(np.dstack([fill, a[:, :, 3]]).clip(0, 255).astype(np.uint8), "RGBA").resize((SIZE, SIZE), Image.LANCZOS)


def own_layers(plants):
    """Feld -> (Farbe RGBA, Fläche RGBA: Normale x/y, Rauheit, Metall)."""
    rng = np.random.default_rng(6)
    out = {}
    fine, mid, big = noise(rng, SIZE, 2), noise(rng, SIZE, 16), noise(rng, SIZE, 128)
    grey = 236 * (0.9 + 0.1 * mid) * (0.96 + 0.04 * fine)
    scratch = np.zeros((SIZE, SIZE), np.float32)
    im = Image.new("L", (SIZE, SIZE))
    d = ImageDraw.Draw(im)
    r = random.Random(2)
    for _ in range(260):
        x, y, a, ln = r.uniform(0, SIZE), r.uniform(0, SIZE), r.uniform(0, 6.3), r.uniform(6, 60)
        d.line((x, y, x + math.cos(a) * ln, y + math.sin(a) * ln), r.randrange(40, 200), 1)
    scratch = np.asarray(im, np.float32) / 255
    one = np.full((SIZE, SIZE), 255.0)
    col = grey * (1 - 0.3 * scratch) * (0.9 + 0.1 * big)
    out["lack"] = (np.dstack([col, col, col, one]), np.dstack([normal_of(mid * 0.6 + fine * 0.2, 0.5) * 255, (0.42 + 0.2 * mid + 0.25 * scratch) * 255, one * 0]))
    d_im = np.asarray(paint_print(plants)).astype(np.float32)
    out["druck"] = (d_im, np.dstack([one * 0.5, one * 0.5, one * 0.75, one * 0]))
    # Holz: Maserung längs u
    y = np.linspace(0, 1, SIZE, endpoint=False)[:, None]
    wave = noise(rng, SIZE, 64) * 0.05
    grain = 0.5 + 0.5 * np.sin((y + wave) * math.tau * 34)
    streak = np.asarray(Image.fromarray(rng.random((SIZE, 16)).astype(np.float32), "F").resize((SIZE, SIZE), Image.BICUBIC))
    h = 0.5 * grain ** 3 + 0.5 * streak
    k = (0.72 + 0.28 * h)[:, :, None] * np.array([232, 214, 186])
    out["holz"] = (np.dstack([k, one]), np.dstack([normal_of(h, 1.2) * 255, (0.62 + 0.2 * streak) * 255, one * 0]))
    # Stoff: Strickmaschen
    x = np.linspace(0, 1, SIZE, endpoint=False)[None, :]
    m = np.abs(np.sin(x * math.tau * 64)) * (0.6 + 0.4 * np.abs(np.sin((y + 0.004 * np.sign(np.sin(x * math.tau * 128))) * math.tau * 80)))
    k = 238 * (0.74 + 0.26 * m) * (0.92 + 0.08 * mid)
    out["stoff"] = (np.dstack([k, k, k, one]), np.dstack([normal_of(m, 1.5) * 255, one * 0.92, one * 0]))
    return out


# --- Stücke -------------------------------------------------------------------------------------------------------------------------

STEEL, DARK = (158, 162, 164), (52, 54, 58)


def board(k):
    n = Net()
    b = ph("standing_chalkboard_01", 700)
    s = 1.02 / size_of(b)[1]
    n.put(b, scale=s * np.array([0.92, 1.0, 0.8]))
    v = b[0] * s * np.array([0.92, 1.0, 0.8])
    top = v[v[:, 1] > 0.9 * v[:, 1].max()][:, 2]
    foot = v[v[:, 1] < 0.1][:, 2]
    lean = math.atan2(foot.max() - top.max(), 0.9)
    for s in (1, -1):
        y = 0.56
        z = foot.max() - math.tan(lean) * y + 0.004
        n.card((0, y, s * z), 0.44, 0.7, CELLS[f"tafel{k}"], yaw=0 if s > 0 else math.pi, tilt=-lean, cut=0.0)
    return n


def bargain():
    n, rng = Net(), random.Random(5)
    for x in (-0.44, 0.44):
        for a in (-0.38, 0.38):
            for b in (-0.29, 0.29):
                n.tube((x + a, 0, b), (x + a, 0.72, b), 0.011, STEEL)
                n.lathe([(0.0, 0.0), (0.018, 0.0), (0.018, 0.03), (0.011, 0.04)], DARK, 8, at=(x + a, 0, b))
        for y in (0.36, 0.72):
            n.path([(x - 0.38, y, -0.29), (x + 0.38, y, -0.29), (x + 0.38, y, 0.29), (x - 0.38, y, 0.29), (x - 0.38, y, -0.29)], 0.009, STEEL)
        c = CELLS["draht"]
        for at, w, yaw in (((x, 0.54, 0.29), 0.76, 0), ((x, 0.54, -0.29), 0.76, math.pi), ((x - 0.38, 0.54, 0), 0.58, -math.pi / 2), ((x + 0.38, 0.54, 0), 0.58, math.pi / 2)):
            for i in range(2):
                dx = (i - 0.5) * w / 2
                n.card((at[0] + math.cos(yaw) * dx, at[1], at[2] - math.sin(yaw) * dx), w / 2, 0.36, c, yaw, both=True)
        n.box((x, 0.4, 0), (0.74, 0.02, 0.56), (120, 122, 124))
        for i in range(34):                                      # die Ware liegt kreuz und quer
            px, pz = x + rng.uniform(-0.28, 0.28), rng.uniform(-0.19, 0.19)
            py = 0.62 + 0.12 * math.cos(px * 0) * (1 - ((px - x) / 0.38) ** 2) * (1 - (pz / 0.3) ** 2) + rng.uniform(-0.05, 0.04)
            yaw, tilt, roll = rng.uniform(0, 6.3), rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5)
            t = Net()
            if x < 0:
                w, h, d = rng.uniform(0.11, 0.17), rng.uniform(0.13, 0.19), rng.uniform(0.035, 0.06)
                t.box((0, 0, 0), (w, d, h), rng.choice(POP), bevel=0.003)
                t.card((0, d / 2 + 0.001, 0), w * 0.96, h * 0.96, CELLS[f"pack{rng.randrange(6)}"], tilt=-math.pi / 2, cut=0.0)
                t.card((0, -d / 2 - 0.001, 0), w * 0.96, h * 0.96, CELLS[f"pack{rng.randrange(6)}"], tilt=math.pi / 2, cut=0.0)
            else:
                folded(t, rng.choice(POP), rng)
            n.put(t, (px, py, pz), yaw, tilt=tilt, roll=roll)
    n.tube((0, 0.0, -0.05), (0, 1.02, -0.05), 0.01, STEEL)
    n.box((0, 1.12, -0.05), (0.33, 0.27, 0.012), (250, 248, 240))
    for s in (1, -1):
        n.card((0, 1.12, -0.05 + s * 0.008), 0.32, 0.26, CELLS["preis0"], 0 if s > 0 else math.pi, cut=0.0)
    return n


def folded(n, col, rng):
    """Zusammengelegter Stoff: weiches Kissen mit Falten."""
    g = 6
    v, nn, uv, f = [], [], [], []
    w, d, p = 0.2, 0.15, rng.uniform(0, 6)
    for s in (1, -1):
        k = len(v)
        for i in range(g + 1):
            for j in range(g + 1):
                a, b = i / g * 2 - 1, j / g * 2 - 1
                h = 0.028 * (1 - a ** 4) ** 0.5 * (1 - b ** 4) ** 0.5 + 0.006 * math.sin(a * 5 + b * 3 + p) * (1 - a * a) * (1 - b * b)
                v.append((a * w / 2, s * h, b * d / 2))
                nn.append((a ** 3 * 0.9, s, b ** 3 * 0.9))
                uv.append((a * 0.3, b * 0.24))
        for i in range(g):
            for j in range(g):
                q = k + i * (g + 1) + j
                f += [(q, q + 1, q + g + 1), (q + 1, q + g + 2, q + g + 1)]
    nn = np.array(nn) / np.linalg.norm(nn, axis=1)[:, None]
    n.add(v, nn, uv, f, "stoff", col)


def sock_stand():
    n, rng = Net(), random.Random(8)
    n.lathe([(0.0, 0.06), (0.06, 0.06), (0.24, 0.03), (0.25, 0.02), (0.25, 0.0)][::-1], DARK, 24)
    n.tube((0, 0.03, 0), (0, 1.74, 0), 0.016, STEEL, 10)
    for r in range(4):
        y = 0.64 + r * 0.36
        for k in range(12):
            a = math.tau * k / 12 + r * 0.26
            dx, dz = math.sin(a), math.cos(a)
            n.tube((0, y, 0), (dx * 0.27, y + 0.01, dz * 0.27), 0.003, STEEL, 5)
            for q in (0.25, 0.2):
                n.card((dx * q, y - 0.145, dz * q), 0.19, 0.29, CELLS[f"socke{rng.randrange(6)}"], a + rng.uniform(-0.12, 0.12), tilt=rng.uniform(-0.07, 0.05), both=True)
    n.box((0, 1.84, 0), (0.34, 0.24, 0.014), (210, 206, 196))
    for s in (1, -1):
        n.card((0, 1.84, s * 0.009), 0.33, 0.23, CELLS["preis1"], 0 if s > 0 else math.pi, cut=0.0)
    return n


def papers():
    n, rng = Net(), random.Random(3)
    n.box((0, 0.62, -0.03), (0.92, 1.24, 0.03), (62, 66, 72), bevel=0.008)
    for x in (-0.44, 0.44):
        n.tube((x, 0, 0.02), (x, 1.3, 0.02), 0.014, STEEL)
    for r in range(4):
        y = 0.2 + r * 0.28
        n.path([(-0.44, y - 0.05, 0.02), (-0.44, y - 0.05, 0.1), (0.44, y - 0.05, 0.1), (0.44, y - 0.05, 0.02)], 0.005, STEEL)
        for k in range(4):
            x, c = -0.33 + k * 0.22, CELLS[f"zeitung{rng.randrange(4)}"]
            for q in range(3):
                n.card((x + rng.uniform(-0.006, 0.006), y + 0.07 + q * 0.006, 0.05 + 0.012 * (2 - q)), 0.2, 0.25, c, tilt=-0.14, cut=0.0)
            n.box((x, y + 0.06, 0.038), (0.19, 0.24, 0.02), (206, 200, 186), tilt=-0.14)
    n.box((0, 1.31, 0.0), (0.94, 0.16, 0.07), (170, 40, 36), bevel=0.012)
    return n


def garment(n, x, top, length, col, rng, coat):
    """Kleidungsstück auf dem Bügel, quer zur Stange: vorn und hinten je ein gewelltes Tuch, dazu Ärmel."""
    g, m = 14, 12
    p, amp = rng.uniform(0, 6), rng.uniform(0.008, 0.016)
    v, nn, uv, f = [], [], [], []
    for s in (1, -1):
        k = len(v)
        P = np.zeros((m + 1, g + 1, 3))
        for i in range(m + 1):
            t = i / m
            half = 0.19 + 0.03 * t if t > 0.12 else 0.05 + 0.14 * (t / 0.12) ** 0.6
            for j in range(g + 1):
                a = j / g * 2 - 1
                z = a * half
                y = top - 0.02 - t * length - 0.05 * abs(a) * (1 - t) * (0.6 if t < 0.12 else 1)
                bulge = (0.03 + 0.012 * t) * max(1 - a * a, 0) ** 0.5
                P[i, j] = (x + s * bulge + amp * (0.2 + t) * math.sin(a * 9 + p + t * 1.5) * (1 - a ** 6), y, z)
        N = np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0))
        N /= np.maximum(np.linalg.norm(N, axis=2), 1e-9)[:, :, None]
        N[N[:, :, 0] * s < 0] *= -1
        for i in range(m + 1):
            for j in range(g + 1):
                v.append(P[i, j])
                nn.append(N[i, j])
                uv.append((P[i, j][2] * 2.2, -P[i, j][1] * 2.2))
        for i in range(m):
            for j in range(g):
                q = k + i * (g + 1) + j
                f += [(q, q + 1, q + g + 1), (q + 1, q + g + 2, q + g + 1)]
    n.add(v, nn, uv, f, "stoff", col)
    arm = 0.5 if coat else 0.24
    for s in (-1, 1):
        pts = [(x, top - 0.06, s * 0.17), (x + 0.004, top - 0.17, s * 0.215), (x + 0.012, top - 0.06 - arm, s * 0.222)]
        for (a, r), (b, r2) in zip(zip(pts, (0.045, 0.05, 0.04)), zip(pts[1:], (0.05, 0.04))):
            t = Net()
            t.tube(a, b, r, tuple(int(c * 0.94) for c in col), 9, r2, lay="stoff")
            w = t.parts()
            w[0][:, 0] = x + (w[0][:, 0] - x) * 0.55
            n.put(w)
    n.tube((x, top - 0.03, 0), (x, top + 0.05, 0), 0.0025, STEEL, 5)
    n.tube((x, top - 0.035, -0.17), (x, top - 0.02, 0.17), 0.008, (150, 118, 80), 6, lay="holz")


def clothes():
    n, rng = Net(), random.Random(11)
    for x in (-0.57, 0.57):
        n.tube((x, 0.07, 0), (x, 1.5, 0), 0.014, STEEL, 10)
        n.tube((x, 0.07, -0.25), (x, 0.07, 0.25), 0.014, STEEL, 10)
        for z in (-0.23, 0.23):
            n.lathe([(0.0, 0.0), (0.024, 0.008), (0.028, 0.028), (0.02, 0.05), (0.0, 0.055)], DARK, 10, at=(x, 0, z))
    n.tube((-0.58, 1.5, 0), (0.58, 1.5, 0), 0.014, STEEL, 10)
    n.tube((-0.57, 0.16, 0), (0.57, 0.16, 0), 0.01, STEEL, 8)
    tones = [(38, 42, 52), (176, 166, 146), (112, 44, 42), (58, 76, 104), (196, 190, 178), (70, 78, 60), (44, 44, 46), (164, 120, 72), (90, 96, 104), (134, 56, 68), (48, 62, 58)]
    for k in range(13):
        coat = k % 3 == 0
        garment(n, -0.5 + k * 0.083, 1.44, rng.uniform(0.8, 0.98) if coat else rng.uniform(0.58, 0.72), tones[k % len(tones)], rng, coat or rng.random() < 0.5)
    n.card((0.0, 1.62, 0.0), 0.24, 0.2, CELLS["preis0"], both=True, cut=0.0)
    n.tube((0, 1.5, 0), (0, 1.53, 0), 0.006, STEEL, 6)
    return n


def flowers(count):
    n, rng = Net(), random.Random(9)
    wood = (150, 122, 88)
    for r in range(3):
        y, z = 0.14 + r * 0.3, 0.24 - r * 0.24
        for q in range(3):
            n.box((0, y, z + (q - 1) * 0.08), (1.6, 0.022, 0.07), wood, "holz", bevel=0.003, size=0.6)
        for x in (-0.76, 0, 0.76):
            n.box((x, y / 2 - 0.005, z), (0.04, y - 0.02, 0.2), tuple(int(c * 0.8) for c in wood), "holz", size=0.6)
        for k in range(6):
            x = -0.66 + k * 0.264 + rng.uniform(-0.02, 0.02)
            col = rng.choice([(168, 98, 66), (168, 98, 66), (78, 82, 86), (196, 188, 172), (70, 92, 84)])
            rr = rng.uniform(0.066, 0.08)
            n.lathe([(rr * 0.7, 0), (rr * 0.94, 0.12), (rr * 1.1, 0.12), (rr * 1.12, 0.15), (rr * 1.0, 0.15), (rr * 0.95, 0.135)], col, 14, at=(x, y + 0.011, z))
            n.lathe([(rr * 0.97, 0.136), (0.0, 0.142)], (52, 40, 32), 10, at=(x, y + 0.011, z))
            c, s, a = CELLS[f"pflanze{rng.randrange(count)}"], rng.uniform(0.3, 0.38), rng.uniform(0, 3)
            for q in range(3):
                n.card((x, y + 0.135 + s * 0.47, z), s * 1.05, s, c, a + q * math.pi / 3, tilt=0.0, both=True, col=(255, 255, 255))
    return n


FRUIT = {"apfel": ("food_apple_01", 0.075, (255, 255, 255)), "orange": ("food_lime_01", 0.078, (255, 150, 40)), "zitrone": ("lemon", 0.075, (255, 255, 255)),
         "limette": ("food_lime_01", 0.06, (255, 255, 255)), "granat": ("food_pomegranate_01", 0.088, (255, 255, 255)), "avocado": ("food_avocado_01", 0.075, (255, 255, 255))}


def crate(kind, look, wide):
    """Holzkiste mit Obst, Ursprung im Kistenboden (wie `crate_frame` in tools/shop_fronts.py)."""
    n, rng = Net(), random.Random(kind)
    w, h, d = wide
    wood = (206, 176, 132)
    for z in (-d / 2, d / 2):
        for y in (-h * 0.24, h * 0.24):
            n.box((0, y, z), (w, h * 0.38, 0.009), wood, "holz", bevel=0.0015, size=0.5)
    for x in (-w / 2, w / 2):
        for y in (-h * 0.24, h * 0.24):
            n.box((x, y, 0), (0.009, h * 0.38, d), wood, "holz", bevel=0.0015, size=0.5)
        for z in (-d / 2 + 0.014, d / 2 - 0.014):
            n.box((x - math.copysign(0.014, x), 0.008, z), (0.022, h + 0.03, 0.022), wood, "holz", bevel=0.002, size=0.5)
    n.box((0, -h / 2 + 0.006, 0), (w - 0.01, 0.01, d - 0.01), (150, 124, 90), "holz", size=0.5)
    n.box((0, 0.0, 0), (w - 0.03, h * 0.5, d - 0.03), (70, 50, 38), "lack", bevel=0.0)
    model, big, tint = FRUIT[kind]
    s = big / float(size_of(look)[[0, 2]].max())
    nx, nz = int((w - 0.03) / (big * 0.93)), int((d - 0.03) / (big * 0.93))
    for layer_ in range(2):
        for i in range(nx - layer_):
            for j in range(nz - layer_):
                x = (i - (nx - 1 - layer_) / 2) * big * 0.96 + rng.uniform(-0.006, 0.006)
                z = (j - (nz - 1 - layer_) / 2) * big * 0.96 + rng.uniform(-0.006, 0.006)
                if layer_ and rng.random() < 0.25:
                    continue
                t = tuple(int(c * rng.uniform(0.86, 1.0)) for c in tint)
                n.put(look, (x, h * 0.25 - 0.01 + layer_ * big * 0.62, z), rng.uniform(0, 6.3), s, tilt=rng.uniform(-0.7, 0.7), roll=rng.uniform(-0.7, 0.7), col=t)
    n.tube((w * 0.2, h * 0.3, -d * 0.42), (w * 0.2, h * 0.5 + 0.13, -d * 0.44), 0.004, wood, 5)
    n.card((w * 0.2, h * 0.5 + 0.16, -d * 0.43), 0.17, 0.12, CELLS["preis0"], cut=0.0)
    n.card((w * 0.2, h * 0.5 + 0.16, -d * 0.434), 0.17, 0.12, CELLS["preis1"], math.pi, cut=0.0)
    return n


def crate_base(kind):
    """Unterbau der Obstauslage: umgedrehte grüne Kisten (`crates`) oder ein Holzgestell (`fruit`)."""
    n = Net()
    if kind == "crates":
        c = ph("plastic_crate_02", 380)
        sz = size_of(c)
        for k in range(3):
            for r in range(2):
                z, h = 0.2 - r * 0.44, 0.34 + r * 0.2
                rows = 1 if r == 0 else 2
                for q in range(rows):
                    hh = h / rows
                    n.put(c, ((k - 1) * 0.62, hh * (q + 1), z), 0, np.array([0.57 / sz[0], hh / sz[1], 0.41 / sz[2]]), tilt=math.pi, col=(90, 190, 110))
    else:
        for x in (-0.86, 0, 0.86):
            n.box((x, 0.18, 0.3), (0.045, 0.36, 0.045), (170, 136, 92), "holz", size=0.5)
            n.box((x, 0.29, -0.3), (0.045, 0.58, 0.045), (170, 136, 92), "holz", size=0.5)
            n.box((x, 0.44, 0.0), (0.035, 0.05, 0.86), (150, 118, 78), "holz", tilt=0.42, size=0.5)
    return n


def table(kind):
    """Bistrotisch: runde Platte mit Metallrand, Säule, gegossener Fuß; Tasse oder Glas, Speisekarte, Aschenbecher."""
    n = Net()
    top = {"holz": ((186, 142, 96), "holz"), "hell": ((226, 222, 212), "lack"), "dunkel": ((74, 62, 54), "holz")}[kind]
    n.lathe([(0.0, 0.0), (0.2, 0.0), (0.21, 0.012), (0.19, 0.022), (0.05, 0.05), (0.03, 0.08), (0.026, 0.12), (0.026, 0.66), (0.05, 0.695), (0.06, 0.7)], DARK, 20)
    n.lathe([(0.33, 0.702), (0.346, 0.704), (0.35, 0.712), (0.35, 0.724), (0.346, 0.731), (0.338, 0.732)], STEEL, 32)
    a = np.linspace(0, math.tau, 33)[:-1]
    for y, s in ((0.7315, 1), (0.703, -1)):
        v = np.concatenate([[(0, y, 0)], np.stack([np.cos(a) * 0.34, np.full(32, y), np.sin(a) * 0.34], 1)])
        f = [(0, i + 1, (i + 1) % 32 + 1) for i in range(32)]
        n.add(v, np.broadcast_to((0, s, 0), v.shape), v[:, [0, 2]] / 0.7 + 0.5, f, top[1], top[0])
    n.lathe([(0.0, 0.734), (0.035, 0.735), (0.045, 0.742), (0.048, 0.756), (0.044, 0.756), (0.038, 0.744), (0.0, 0.742)], (70, 72, 76), 14, at=(0.02, 0, -0.17))        # Aschenbecher
    n.box((-0.16, 0.785, 0.02), (0.1, 0.1, 0.008), (112, 40, 36), tilt=-0.12)
    n.box((-0.16, 0.738, 0.02), (0.11, 0.012, 0.035), (112, 40, 36))
    if kind != "hell":
        n.lathe([(0.0, 0.734), (0.05, 0.736), (0.072, 0.746), (0.07, 0.748), (0.0, 0.741)], (236, 232, 222), 18, at=(0.14, 0, 0.1))
        n.lathe([(0.0, 0.742), (0.022, 0.743), (0.036, 0.77), (0.04, 0.797), (0.037, 0.797), (0.033, 0.782)], (236, 232, 222), 14, at=(0.14, 0, 0.1))
        n.lathe([(0.034, 0.784), (0.0, 0.785)], (64, 38, 24), 12, at=(0.14, 0, 0.1))
    return n


def plant_pictures(out):
    """Pflanzen einmal von der Seite rendern (Cycles, durchsichtiger Grund): Auf gekreuzten Karten sehen sie neben dem Topf echt aus."""
    os.makedirs(out, exist_ok=True)
    jobs = [("anthurium_botany_01", "anthurium_botany_01_a"), ("anthurium_botany_01", "anthurium_botany_04_d"), ("calathea_orbifolia_01", "calathea_orbifolia_01_a"), ("calathea_orbifolia_01", "calathea_orbifolia_01_c"),
            ("fern_02", "fern_02_a"), ("fern_02", "fern_02_b"), ("potted_plant_01", "potted_plant_01_leaves"), ("potted_plant_02", "potted_plant_02_leaves"),
            ("potted_plant_04", "potted_plant_04_plant"), ("shrub_03", "shrub_03_a"), ("flower_empodium", "flower_empodium_a"), ("shrub_sorrel_01", "shrub_sorrel_01_a")]
    paths = []
    for i, (m, part) in enumerate(jobs):
        p = os.path.join(out, f"{i:02d}.png")
        paths.append(p)
        if os.path.exists(p):
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=doc(m)[0])
        keep = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(part)]
        for o in bpy.data.objects:
            o.hide_render = o not in keep
        pts = np.concatenate([np.array([(o.matrix_world @ v.co)[:] for v in o.data.vertices]) for o in keep])
        lo, hi = pts.min(0), pts.max(0)
        half = max(hi[2] - lo[2], hi[0] - lo[0]) / 2 * 1.03
        sc = bpy.context.scene
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = half * 2
        tilt = 0.3
        mid = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2] + half])
        cam.location = tuple(mid + np.array([0, -5 * math.cos(tilt), 5 * math.sin(tilt)]))
        cam.rotation_euler = (math.pi / 2 - tilt, 0, 0)
        world = bpy.data.worlds.new("w")
        sc.world = world
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
        sc.render.film_transparent = True
        sc.render.engine = "CYCLES"
        sc.cycles.samples = 24
        sc.cycles.use_denoising = False
        sc.view_settings.view_transform = "Standard"
        sc.render.resolution_x = sc.render.resolution_y = 256
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
    return paths


def write(nets, path, side_table=False):
    """`side_table`: unter `<name>@` steht, wo der Ursprung des Netzes in der Welt liegt."""
    import brotli
    body, heads = bytearray(), []
    for name, net in nets.items():
        if name.endswith("@"):
            continue
        origin = [round(float(x), 4) for x in nets[name + "@"]] if side_table else [0, 0, 0]
        v, n, uv, l, c, f = net.parts() if isinstance(net, Net) else net
        t = v[f]
        fn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        good = np.linalg.norm(fn, axis=1) > 1e-10
        f, fn = f[good], fn[good]
        flip = (fn * n[f].sum(1)).sum(1) < 0                 # jede Fläche schaut dahin, wohin ihre Normalen zeigen
        f[flip] = f[flip][:, ::-1]
        lo, hi = v.min(0), v.max(0)
        if not side_table:
            print(f"{name:14s} {len(f):6d} Dreiecke  {(hi - lo).round(2)}  unten {lo[1]:.2f}")
        heads.append({"name": name, "at": origin, "von": len(body), "n": len(v), "i": int(f.size), "glas": False})
        col = np.column_stack([np.clip(c, 0, 255), np.full(len(v), 255)]).astype(np.uint8)
        for a in (v.astype(np.float32), n.astype(np.float32), uv.astype(np.float32), l.astype(np.float32), col, f[:, ::-1].reshape(-1).astype(np.int32)):
            body += np.ascontiguousarray(a).tobytes()
    head = json.dumps({"roh": len(body), "netze": heads}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as h:
        h.write(struct.pack("<I", len(head)) + head + brotli.compress(bytes(body), quality=9, lgwin=24))
    print(path, os.path.getsize(path) // 1024, "KB")


def sheets(own):
    rows = -(-len(LAYERS) // COLS)
    color, surf = Image.new("RGBA", (SIZE * COLS, SIZE * rows)), Image.new("RGBA", (SIZE * COLS, SIZE * rows))
    for i, name in enumerate(LAYERS):
        if name in own:
            c, s = (Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA") for a in own[name])
        else:
            d, nor, arm = IMAGES[name]
            c = Image.open(d).convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS)
            n = np.asarray(Image.open(nor).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)) if nor else np.full((SIZE, SIZE, 3), 128, np.uint8)
            a = np.asarray(Image.open(arm).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)) if arm else np.full((SIZE, SIZE, 3), (255, 200, 0), np.uint8)
            s = Image.fromarray(np.dstack([n[:, :, 0], n[:, :, 1], a[:, :, 1], a[:, :, 2]]), "RGBA")
        color.paste(c, (i % COLS * SIZE, i // COLS * SIZE))
        surf.paste(s, (i % COLS * SIZE, i // COLS * SIZE))
    for key, im in (("moebel_farbe", color), ("moebel_flaeche", surf)):
        p = os.path.join(OUT, key + ".webp")
        im.save(p, quality=82, method=3, exact=True)
        print(p, os.path.getsize(p) // 1024, "KB", im.size, f"slices {COLS} x {rows}")
        meta = p + ".import"                       # sonst schneidet Godot das Bild falsch auf und alle Felder verrutschen
        if os.path.exists(meta):
            text = re.sub(r"slices/horizontal=\d+", f"slices/horizontal={COLS}", open(meta).read())
            open(meta, "w").write(re.sub(r"slices/vertical=\d+", f"slices/vertical={rows}", text))
    print("Felder:", LAYERS)


def main():
    plants = plant_pictures(os.path.join(CACHE, "pflanzen"))
    own = own_layers(plants)
    nets = {}
    for k in range(3):
        nets[f"board{k}"] = board(k)
    nets["bargain"], nets["socks"], nets["papers"], nets["clothes"], nets["flowers"] = bargain(), sock_stand(), papers(), clothes(), flowers(16)
    looks = {}
    for kind, (model, _, _) in FRUIT.items():
        looks[kind] = looks.get(model) or ph(model, 70)
        looks[model] = looks[kind]
        nets[f"kiste_{kind}"] = crate(kind, looks[kind], (0.6, 0.15, 0.42))
    nets["unter_crates"], nets["unter_fruit"] = crate_base("crates"), crate_base("fruit")
    for kind in ("holz", "hell", "dunkel"):
        nets[f"tisch_{kind}"] = table(kind)
    nets["stuhl"], nets["stuhl_fern"] = chair()
    walls(nets)
    write(nets, os.path.join(GODOT, "data", "platz_moebel.bin"))
    sheets(own)


def chair():
    """Klappstuhl, Lehne bei -z wie der alte (front_models.gd); die Vorlage steht schräg im Raum. Dazu eine einfache Form für Ferne und Schatten."""
    a = ph("outdoor_table_chair_set_01", 1500, "outdoor_table_chair_set_01_chair_01")
    turned = Net().put(a, yaw=math.radians(159.9)).parts()[0]
    mid = (turned.min(0) + turned.max(0)) / 2
    near = Net().put(a, at=(-mid[0], 0, -mid[2]), yaw=math.radians(159.9))
    far, wood, iron = Net(), (192, 128, 78), (46, 46, 48)

    def block(c, size, col, tilt=0.0):
        far.box(c, size, col, bevel=0.0, tilt=tilt)
    for x in (-0.195, 0.195):
        far.tube((x, 0, 0.26), (x, 0.86, -0.27), 0.013, iron, 4)
        far.tube((x, 0, -0.17), (x, 0.38, 0.26), 0.013, iron, 4)
    block((0, 0.385, 0.1), (0.38, 0.018, 0.34), wood)
    for y in (0.58, 0.68, 0.81):
        block((0, y, 0.26 - 0.616 * y), (0.39, 0.07, 0.014), wood, tilt=-0.55)
    return near, far


def walls(nets):
    """Was an kahlen Wänden hängt: Klimageräte (aufgehängt von build_waende.py)."""
    for i, part in enumerate(("exterior_aircon_unit", "exterior_aircon_unit_rusted")):
        a = ph("exterior_aircon_unit", 900, part, drop=() if i else ("exterior_aircon_unit_rusted",))
        nets[f"klima{i}"] = Net().put(a)


if __name__ == "__main__":
    main()
