#!/usr/bin/env python3
"""Kleinkram am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): Laub an Kanten und unter Bäumen, Unkraut an Hauswänden, Kippen und Papier,
Aufkleber an Masten und Automaten, Pappplakate an Laternen. Alles flach und ohne Kollision, nichts davon steht im Wegenetz.

  python3 godot/tools/platz/build_kleinkram.py --cache=<ordner mit l/>     danach --import
  <cache>/l: LeafSet016, LeafSet022, Foliage001 von ambientCG (CC0), je `…_1K-JPG_Color.jpg` und `…_Opacity.jpg`

  assets/platz/strasse/kleinkram.webp   Sammelbild 2048 x 2048 (8 x 8 Felder)
  data/platz_kleinkram.bin              Netze `laub_<i>_<j>` und `klein_<i>_<j>` je Zelle, `kleb_<i>_<j>` für Aufkleber und Plakate
UV2.x = 1: weht im Wind (Unkraut)"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent), str(HERE)]
from build_fronten import Pack                                  # noqa: E402

ROOT = HERE.parent.parent
CENTER, REACH = (-3.0, 18.0), 112.0
CELL = 20.0
F = 256                                                         # ein Feld im Sammelbild
STEP = 0.1                                                      # Raster der Bodenhöhe


# --- Sammelbild -------------------------------------------------------------------------------------------------------------------
def font(name, size):
    from io import BytesIO
    from fontTools.ttLib import TTFont
    f = TTFont(HERE.parent / "sign_fonts" / f"{name}.woff2")
    f.flavor = None
    b = BytesIO()
    f.save(b)
    b.seek(0)
    return ImageFont.truetype(b, size)


def cut(cache, name):
    col = Image.open(cache / "l" / f"{name}_1K-JPG_Color.jpg").convert("RGB")
    a = Image.open(cache / "l" / f"{name}_1K-JPG_Opacity.jpg").convert("L")
    col.putalpha(a)
    return col


def tint(im, rgb, k):
    a = np.asarray(im, np.float32).copy()
    g = a[..., :3].mean(-1, keepdims=True) / 128
    a[..., :3] = a[..., :3] * (1 - k) + np.clip(g, 0.2, 1.5) * np.array(rgb, np.float32) * k
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")


def soft(a, r):
    """Kastenfilter mit Halbmesser r"""
    for ax in (0, 1):
        c = np.cumsum(np.pad(a, [(r + 1, r) if k == ax else (0, 0) for k in range(3)], mode="edge").astype(np.float64), ax)
        n = c.shape[ax]
        a = (np.take(c, range(2 * r + 1, n), ax) - np.take(c, range(0, n - 2 * r - 1), ax)) / (2 * r + 1)
    return a.astype(np.float32)


def middle(d, xy, text, f, fill, w, spacing=4, h=999):
    while f.size > 8 and (d.multiline_textbbox((0, 0), text, font=f, spacing=spacing)[2] > w or d.multiline_textbbox((0, 0), text, font=f, spacing=spacing)[3] > h):
        f = f.font_variant(size=int(f.size * 0.93))
    d.multiline_text(xy, text, font=f, fill=fill, anchor="mm", align="center", spacing=spacing)


def worn(im, rng, strength=1.0):
    """abgeriebene Ecken, Kratzer, vergilbt"""
    w, h = im.size
    a = np.asarray(im.convert("RGBA"), np.float32).copy()
    n = np.asarray(Image.fromarray(np.random.default_rng(rng.randint(0, 9999)).integers(0, 255, (h // 8 + 1, w // 8 + 1), np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    fine = np.random.default_rng(rng.randint(0, 9999)).random((h, w))
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) / 14.0
    a[..., :3] = a[..., :3] * (1 - 0.2 * strength + 0.2 * strength * n[..., None]) * np.array([1.0, 0.97, 0.9]) + 8
    rub = (n * 0.75 + fine * 0.35 + (1 - np.clip(edge, 0, 1)) * 0.28 * strength) > 0.98
    a[rub, :3] = a[rub, :3] * 0.35 + 205 * 0.65
    a[(n + (1 - np.clip(edge, 0, 1)) * 0.42 * strength) > 1.12, 3] = 0
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")


def atlas(cache):
    rng = random.Random("klein")
    out = Image.new("RGBA", (8 * F, 8 * F), (0, 0, 0, 0))

    def put(i, im, wide=1, high=1):
        out.paste(im.resize((F * wide, F * high), Image.LANCZOS), (i % 8 * F, i // 8 * F))

    oak, bay, gras = cut(cache, "LeafSet016"), cut(cache, "LeafSet022"), cut(cache, "Foliage001")
    boxes = [(30, 25, 290, 490), (335, 25, 625, 490), (665, 25, 965, 490), (25, 545, 340, 985), (380, 545, 650, 985), (695, 545, 955, 985)]
    browns = [((150, 104, 48), 0.75), ((120, 78, 40), 0.85), ((168, 130, 52), 0.7), ((104, 70, 44), 0.9), ((140, 128, 60), 0.6), ((92, 66, 46), 0.95)]
    bays = [(75, 20, 330, 480), (400, 20, 640, 490), (755, 40, 980, 480), (60, 530, 330, 1000), (405, 530, 650, 1000), (720, 520, 980, 990)]
    for i in range(6):
        put(i, tint(oak.crop(boxes[i]), *browns[i]))
        put(6 + i, tint(bay.crop(bays[i]), *browns[(i + 2) % 6]))
    # Unkraut: aus einzelnen Halmen gefächert
    blades = [gras.crop((int(x), 40, int(x) + 84, 940)) for x in (75, 185, 300, 440, 545, 640, 725, 830)]
    for i in range(4):
        t = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        for k in range(17 + 5 * i):
            b = tint(blades[rng.randrange(8)], rng.choice([(86, 108, 46), (104, 116, 58), (140, 128, 74), (70, 94, 40)]), 0.6)
            h = int(rng.uniform(190, 460))
            b = b.resize((max(14, int(h * rng.uniform(0.06, 0.12))), h), Image.LANCZOS)
            pad = Image.new("RGBA", (h * 2, h * 2), (0, 0, 0, 0))
            pad.paste(b, (h - b.width // 2, 0))
            pad = pad.rotate(rng.gauss(0, 26), resample=Image.BICUBIC)
            lay = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
            lay.paste(pad, (256 + int(rng.gauss(0, 40)) - h, 508 - h))
            t = Image.alpha_composite(t, lay)
        put(12 + i, t)
    # Aufkleber: Formen und erfundene Worte
    texts = [("SÜD\nBLEIBT\nLAUT", (228, 222, 206), (24, 24, 26), "condensed", 0), ("NACHT\nSCHICHT", (18, 18, 20), (238, 60, 44), "condensed", 0),
             ("PAPP\nSATT", (240, 196, 40), (20, 20, 20), "round", 1), ("keine\nWerbung\nbitte", (236, 236, 230), (40, 60, 120), "sans", 0),
             ("RAD\nSTATT\nSTAU", (30, 120, 92), (240, 236, 220), "condensed", 1), ("Tanz\nim Hof", (196, 48, 92), (250, 236, 220), "brush", 0),
             ("BLEIB\nWACH", (232, 232, 232), (20, 20, 24), "round", 1), ("WO IST\nMEIN RAD?", (244, 240, 226), (170, 30, 26), "sans", 0)]
    for i, (t, bg, fg, fo, form) in enumerate(texts):
        im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        if form:
            d.ellipse((6, 6, 506, 506), fill=(*bg, 255), outline=(*fg, 255), width=14)
        else:
            d.rounded_rectangle((4, 4, 508, 508), 26, fill=(*bg, 255))
            d.rounded_rectangle((26, 26, 486, 486), 16, outline=(*fg, 255), width=8)
        middle(d, (256, 256), t, font(fo, 150), (*fg, 255), 370, 10, 350)
        put(16 + i, worn(im, rng))
    # Kippe, Papierschnipsel, Kassenbon, Kronkorken, Bahnticket, Folie, Kippe 2, Serviette
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 90, 96, 166), fill=(196, 134, 70, 255))
    d.rectangle((96, 90, 214, 166), fill=(226, 222, 212, 255))
    d.rectangle((214, 92, 252, 164), fill=(58, 54, 52, 255))
    put(24, im)
    put(30, tint(im, (150, 132, 108), 0.5))
    for i, c in ((25, (214, 208, 194)), (31, (232, 230, 224))):
        im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        q = [(128 + math.cos(a / 14 * math.tau) * rng.uniform(80, 124), 128 + math.sin(a / 14 * math.tau) * rng.uniform(70, 124)) for a in range(14)]
        d = ImageDraw.Draw(im)
        d.polygon(q, fill=(*c, 255))
        for _ in range(7):
            a, b = rng.choice(q), rng.choice(q)
            d.line((*a, *b), fill=tuple(int(v * 0.82) for v in c) + (255,), width=3)
        put(i, im)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((60, 4, 196, 252), fill=(230, 228, 220, 255))
    for y in range(20, 236, 14):
        d.line((72, y, 72 + rng.randint(40, 108), y), fill=(110, 108, 112, 255), width=4)
    put(26, im)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((14, 14, 242, 242), fill=(170, 40, 34, 255), outline=(190, 186, 176, 255), width=22)
    put(27, im)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((8, 60, 248, 196), 10, fill=(226, 214, 188, 255))
    d.rectangle((8, 60, 248, 92), fill=(176, 40, 44, 255))
    for y in (112, 132, 152, 172):
        d.line((26, y, 26 + rng.randint(90, 190), y), fill=(92, 88, 86, 255), width=5)
    put(28, im)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(20, 60), (120, 30), (236, 70), (220, 200), (110, 226), (34, 180)], fill=(66, 120, 74, 255))
    d.polygon([(120, 30), (236, 70), (150, 128)], fill=(196, 200, 204, 255))
    put(29, im)
    # Plakate, je 512 x 512 im Bild, 0,59 x 0,84 m an der Laterne
    posters = [("FLOHMARKT\nAM UFER", "jeden 1. Sonntag\n9 bis 16 Uhr", (238, 200, 60), (28, 34, 60)), ("SÜDSTADT\nTANZT", "Hinterhof-Fest\nSamstag ab 18 Uhr", (206, 56, 48), (246, 236, 214)),
               ("DIE\nNACHT-\nSCHICHT", "live im Keller\nEintritt frei", (20, 22, 26), (238, 96, 60)), ("KATER\nENTLAUFEN", "hört auf „Schäng“\ngrau, ein Ohr weiß", (240, 238, 228), (30, 30, 30)),
               ("WINTER-\nTHEATER", "Drei Männer\nim Aufzug", (34, 92, 96), (240, 226, 190)), ("RADBÖRSE", "Schulhof\n10 bis 14 Uhr", (232, 232, 224), (22, 110, 74))]
    for i, (head, sub, bg, fg) in enumerate(posters):
        im = Image.new("RGBA", (590, 840), (*bg, 255))
        d = ImageDraw.Draw(im)
        shade = tuple(int(b * 0.72 + f * 0.28) for b, f in zip(bg, fg))
        if i % 3 == 0:
            for k in range(9):
                d.pieslice((-250, 380, 840, 1470), 180 + k * 20, 190 + k * 20, fill=(*shade, 255))
        elif i % 3 == 1:
            d.ellipse((120, 360, 700, 940), fill=(*shade, 255))
            d.ellipse((230, 470, 590, 830), fill=(*bg, 255))
        else:
            for k in range(7):
                d.rectangle((0, 470 + k * 52, 590, 494 + k * 52), fill=(*shade, 255))
        middle(d, (295, 215), head, font(["condensed", "round", "sans"][i % 3], 170), (*fg, 255), 510, 6)
        d.rectangle((40, 596, 550, 780), fill=(*bg, 255))
        middle(d, (295, 688), sub, font("sans", 64), (*fg, 255), 480, 10)
        n = 32 + i % 4 * 2 + i // 4 * 16
        put(n, worn(im, rng, 0.15), 2, 2)
    # Schmierereien: vier Kürzel, je 512 x 256, an der Stelle der letzten beiden Plakate
    for i, (word, col) in enumerate((("Zwek", (22, 22, 26)), ("OMPF7", (176, 34, 40)), ("Krak", (232, 232, 236)), ("lumi", (52, 66, 150)))):
        im = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        middle(d, (512, 230), word, font("brush", 330), (*col, 255), 880, 4, 420)
        d.line([(120 + k * 80, 400 + 18 * math.sin(k * 1.3 + i)) for k in range(10)], fill=(*col, 255), width=20, joint="curve")
        for _ in range(5):                                           # Nasen, die herunterlaufen
            x = rng.randint(180, 840)
            d.line((x, 260, x, 260 + rng.randint(80, 230)), fill=(*col, 255), width=7)
        im = im.transform(im.size, Image.AFFINE, (1, 0.22, -56, rng.uniform(-0.06, 0.06), 1, 0), Image.BICUBIC)
        a = np.asarray(im.filter(ImageFilter.GaussianBlur(3)), np.float32).copy()
        a[..., :3] = col
        a[..., 3] = np.clip(a[..., 3] * 1.5, 0, 255)
        out.paste(Image.fromarray(a.astype(np.uint8), "RGBA").resize((512, 256), Image.LANCZOS), (1024 + i % 2 * 512, 1536 + i // 2 * 256))
    # Farbe unter die durchsichtigen Ränder ziehen, sonst helle Säume in den Mip-Stufen
    a = np.asarray(out, np.float32)
    base, alpha = a[..., :3] * (a[..., 3:] > 128), (a[..., 3:] > 128).astype(np.float32)
    fill = a[..., :3].copy()
    for r in (4, 16, 60):
        bl = lambda q: soft(q, r)
        b, w = bl(base), bl(alpha)
        hole = (alpha[..., 0] < 0.5) & (w[..., 0] > 0.002)
        if r == 4:
            done = alpha[..., 0] > 0.5
        hole &= ~done
        fill[hole] = b[hole] / w[hole]
        done |= hole
    out = Image.fromarray(np.dstack([fill, a[..., 3]]).clip(0, 255).astype(np.uint8), "RGBA")
    path = ROOT / "assets" / "platz" / "strasse" / "kleinkram.webp"
    out.save(path, quality=86, method=4, exact=True)
    print(path.name, path.stat().st_size // 1024, "KB")
    return out


# --- Boden -----------------------------------------------------------------------------------------------------------------------
def ground():
    """Bodenhöhe im Raster (m), NaN = nichts; dazu, wo Gleise liegen."""
    import struct as st
    b = (ROOT / "assets" / "world" / "ground.glb").read_bytes()
    n = st.unpack("<I", b[12:16])[0]
    d, buf = json.loads(b[20:20 + n]), b[28 + n:]
    kinds = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}
    size = {"SCALAR": 1, "VEC3": 3}

    def acc(i):
        a = d["accessors"][i]
        v = d["bufferViews"][a["bufferView"]]
        t, k = np.dtype(kinds[a["componentType"]]), size[a["type"]]
        off, stride = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or t.itemsize * k
        raw = np.frombuffer(buf, np.uint8, count=stride * (a["count"] - 1) + t.itemsize * k, offset=off)
        return np.lib.stride_tricks.as_strided(raw, (a["count"], t.itemsize * k), (stride, 1)).copy().view(t).reshape(-1, k)

    m = int(2 * REACH / STEP)
    high, rail = np.full((m, m), np.nan, np.float32), np.zeros((m, m), bool)
    for node in d["nodes"]:
        if "mesh" not in node:
            continue
        off = np.array(node.get("translation", (0, 0, 0)))
        for p in d["meshes"][node["mesh"]]["primitives"]:
            name = d["materials"][p["material"]]["name"]
            v = acc(p["attributes"]["POSITION"]) + off
            t = v[acc(p["indices"]).reshape(-1, 3)]
            nr = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            t = t[np.abs(nr[:, 1]) > 0.5 * np.linalg.norm(nr, axis=1)]
            g = (t[..., [0, 2]] - np.array([CENTER[0] - REACH, CENTER[1] - REACH])) / STEP
            ok = (g.max(1) > 0).all(1) & (g.min(1) < m).all(1)
            for q, y in zip(g[ok], t[ok][..., 1]):
                x0, z0 = np.maximum(np.floor(q.min(0)).astype(int), 0)
                x1, z1 = np.minimum(np.ceil(q.max(0)).astype(int) + 1, m)
                if x1 <= x0 or z1 <= z0:
                    continue
                X, Z = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(z0, z1) + 0.5)
                (ax, az), (bx, bz), (cx, cz) = q
                det = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz)
                if abs(det) < 1e-9:
                    continue
                l1 = ((bz - cz) * (X - cx) + (cx - bx) * (Z - cz)) / det
                l2 = ((cz - az) * (X - cx) + (ax - cx) * (Z - cz)) / det
                hit = (l1 >= -0.01) & (l2 >= -0.01) & (l1 + l2 <= 1.01)
                y3 = l1 * y[0] + l2 * y[1] + (1 - l1 - l2) * y[2]
                s = high[z0:z1, x0:x1]
                up = hit & ~(s > y3)
                s[up] = y3[up]
                if name in ("rail", "groove", "ballast", "trackbed"):
                    rail[z0:z1, x0:x1] |= hit
    return high, rail


class Net:
    def __init__(self):
        self.v, self.n, self.uv, self.uv2, self.c, self.f = [], [], [], [], [], []

    def quad(self, pts, nr, cell, col=(255, 255, 255), wide=1, sway=(0, 0, 0, 0), inset=3):
        k = len(self.v)
        self.v += pts
        self.n += [nr] * 4
        u0, v0, e = cell % 8 / 8, cell // 8 / 8, inset / (8 * F)
        s = wide / 8
        self.uv += [(u0 + e, v0 + s - e), (u0 + s - e, v0 + s - e), (u0 + s - e, v0 + e), (u0 + e, v0 + e)]
        self.uv2 += [(q, 0) for q in sway]
        self.c += [(*col, 255)] * 4
        self.f += [(k, k + 1, k + 2), (k, k + 2, k + 3)]

    def parts(self):
        return (np.array(self.v, np.float32), np.array(self.n, np.float32), np.array(self.uv, np.float32), np.array(self.uv2, np.float32),
                np.array(self.c, np.uint8), np.array(self.f))


def main():
    cache = Path(next(a.split("=", 1)[1] for a in sys.argv if a.startswith("--cache=")))
    if "--netze" not in sys.argv:
        atlas(cache)
    if "--bild" in sys.argv:
        return
    rng = random.Random("kleinkram")
    place = json.loads((ROOT / "data" / "placement.json").read_text())
    lanes = json.loads((ROOT / "data" / "lanes.json").read_text())["lanes"]
    fronts = json.loads((ROOT / "data" / "platz_fronten.json").read_text())["fronten"]
    high, rail = ground()
    m = high.shape[0]
    walls, houses = [], []
    for q in place["footprints"]:
        ring = [(q[i], -q[i + 1]) for i in range(0, len(q), 2)]
        if len(ring) > 2 and min(math.dist(p, CENTER) for p in ring) < REACH + 10:
            houses.append(Polygon(ring).buffer(0))
            walls += list(zip(ring, ring[1:] + ring[:1]))
    tree_h = STRtree(houses)
    drive = STRtree([LineString([(q[i], q[i + 1]) for i in range(0, len(q) - 1, 2)]) for q in (la["pts"] for la in lanes) if len(q) >= 4])
    nets: dict = {}

    def cell(kind, x, z):
        i, j = math.floor(x / CELL), math.floor(z / CELL)
        return nets.setdefault((kind, i, j), Net()), (i + 0.5) * CELL, (j + 0.5) * CELL

    def floor(x, z):
        i, j = int((x - CENTER[0] + REACH) / STEP), int((z - CENTER[1] + REACH) / STEP)
        if not (1 <= i < m - 1 and 1 <= j < m - 1) or rail[j, i] or math.dist((x, z), CENTER) > REACH - 2:
            return None
        s = high[j - 1:j + 2, i - 1:i + 2]
        if np.isnan(s).any() or s.max() - s.min() > 0.02:
            return None
        return float(high[j, i])

    def free(x, z, lane=0.0):
        p = Point(x, z)
        if len(tree_h.query(p, "intersects")):
            return False
        return not (lane and len(drive.query(p, "dwithin", distance=lane)))

    def shop(x, z, deep):
        for f in fronts:
            dx, dz = x - f["x"], z - f["z"]
            if abs(dx) + abs(dz) < f["w"] + 3:
                c, s = math.cos(f["yaw"]), math.sin(f["yaw"])
                if abs(dx * c - dz * s) < f["w"] / 2 + 0.1 and -0.5 < dx * s + dz * c < deep:
                    return True
        return False

    count = dict.fromkeys(("laub", "kraut", "kippen", "papier", "kleber", "plakate", "tags", "seile"), 0)

    def flat(kind, x, z, size, ch, col, lift, curl):
        y = floor(x, z)
        if y is None:
            return False
        net, cx, cz = cell(kind, x, z)
        a = rng.uniform(0, math.tau)
        c, s = math.cos(a), math.sin(a)
        w, h = size
        hs = [rng.uniform(0, curl) for _ in range(4)]
        pts = [(x - cx + (px * c - pz * s), y + lift + e, z - cz + (px * s + pz * c)) for (px, pz), e in zip(((-w / 2, h / 2), (w / 2, h / 2), (w / 2, -h / 2), (-w / 2, -h / 2)), hs)]
        net.quad(pts, (0, 1, 0), ch, col)
        return True

    def leaf(x, z):
        k = rng.uniform(0.6, 1.15)
        ch = rng.randrange(12)
        g = rng.randint(150, 255)
        s = rng.uniform(0.055, 0.105)
        if free(x, z, 1.1) and flat("laub", x, z, (s * (0.62 if ch < 6 else 0.5), s), ch, (g, int(g * min(1, k)), int(g * 0.9)), 0.006 + rng.random() * 0.006, 0.02):
            count["laub"] += 1

    # Laub: unter Bäumen, in Nestern an Kanten (dort, wo der Boden eine Stufe macht) und an Hauswänden
    for t in place["trees"]:
        x, z = t["x"], -t["y"]
        if math.dist((x, z), CENTER) < REACH:
            for _ in range(60):
                r, a = abs(rng.gauss(0, 3.2)) + 0.5, rng.uniform(0, math.tau)
                leaf(x + r * math.cos(a), z + r * math.sin(a))
    step = np.zeros_like(high, bool)
    for ax in (0, 1):
        d = np.abs(np.roll(high, -2, ax) - high)
        step |= (d > 0.05) & (d < 0.25)
    js, is_ = np.nonzero(step)
    pick = [(is_[k], js[k]) for k in rng.sample(range(len(js)), min(1500, len(js)))]
    for i, j in pick:
        x, z = CENTER[0] - REACH + (i + 0.5) * STEP, CENTER[1] - REACH + (j + 0.5) * STEP
        if rng.random() < 0.35:
            for _ in range(rng.randint(2, 9)):
                leaf(x + rng.gauss(0, 0.28), z + rng.gauss(0, 0.28))
        for _ in range(rng.randint(0, 2)):
            if free(x, z) and flat("klein", x + rng.gauss(0, 0.25), z + rng.gauss(0, 0.25), (0.028, 0.012), rng.choice((24, 30)), (rng.randint(170, 240),) * 3, 0.004, 0.002):
                count["kippen"] += 1
    for a, b in walls:
        long = math.dist(a, b)
        if long < 0.3:
            continue
        ux, uz = (b[0] - a[0]) / long, (b[1] - a[1]) / long
        for _ in range(int(long * 0.8) + 1):
            t = rng.uniform(0, long)
            x, z = a[0] + ux * t, a[1] + uz * t
            if math.dist((x, z), CENTER) > REACH - 3:
                continue
            side = 1 if free(x - uz * 0.12, z + ux * 0.12) else -1
            nx, nz = -uz * side, ux * side
            if not free(x + nx * 0.12, z + nz * 0.12):
                continue
            if rng.random() < 0.25:                                    # Laubnest in der Ecke
                for _ in range(rng.randint(2, 8)):
                    leaf(x + nx * rng.uniform(0.05, 0.4) + ux * rng.gauss(0, 0.35), z + nz * rng.uniform(0.05, 0.4) + uz * rng.gauss(0, 0.35))
            if rng.random() < 0.3 and not shop(x, z, 0.8):             # Unkraut aus der Fuge, über Kreuz
                y = floor(x + nx * 0.14, z + nz * 0.14)
                if y is None:
                    continue
                h = rng.choice((0.07, 0.1, 0.13, 0.2))
                net, cx, cz = cell("klein", x, z)
                g = rng.randint(150, 235)
                px, pz = x + nx * 0.03 - cx, z + nz * 0.03 - cz
                for w in (rng.uniform(-0.4, 0.4), rng.uniform(1.0, 1.7)):
                    dx, dz = (ux * math.cos(w) + nx * math.sin(w)) * h * 0.55, (uz * math.cos(w) + nz * math.sin(w)) * h * 0.55
                    net.quad([(px - dx, y, pz - dz), (px + dx, y, pz + dz), (px + dx, y + h, pz + dz), (px - dx, y + h, pz - dz)], (nx * 0.5, 0.86, nz * 0.5),
                             12 + rng.randrange(4), (g, g, int(g * 0.9)), sway=(0, 0, 1, 1))
                count["kraut"] += 1
            door = any(math.dist((x, z), (q[0], -q[1])) < 1.3 for q in place["doors"])
            if rng.random() < 0.05 and long > 3 and 0.6 < t < long - 0.6 and not door and not shop(x, z, 0.8):
                y = floor(x + nx * 0.3, z + nz * 0.3)
                if y is not None:                                      # Schmiererei am Sockel, unter den Fenstern
                    w = rng.uniform(0.55, 0.95)
                    y += rng.uniform(0.12, 0.3)
                    net, cx, cz = cell("kleb", x, z)
                    px, pz, tx, tz = x + nx * 0.014 - cx, z + nz * 0.014 - cz, nz * w / 2, -nx * w / 2
                    i, k = rng.randrange(4), len(net.v)
                    net.quad([(px - tx, y, pz - tz), (px + tx, y, pz + tz), (px + tx, y + w / 2, pz + tz), (px - tx, y + w / 2, pz - tz)], (nx, 0, nz), 0)
                    u0, v0, e = 0.5 + i % 2 * 0.25, 0.75 + i // 2 * 0.125, 0.002
                    net.uv[k:] = [(u0 + e, v0 + 0.125 - e), (u0 + 0.25 - e, v0 + 0.125 - e), (u0 + 0.25 - e, v0 + e), (u0 + e, v0 + e)]
                    count["tags"] += 1
            if rng.random() < 0.06 and flat("klein", x + nx * 0.2, z + nz * 0.2, (0.1, 0.1), rng.choice((25, 26, 28, 29, 31)), (215, 212, 205), 0.006, 0.012):
                count["papier"] += 1

    # Aufkleber und Plakate an Masten: gebogene Flächen knapp vor dem Mast (Radius je Höhe am Modell gemessen)
    def patch(x, z, y, r, yaw, w, h, ch, col=(255, 255, 255), parts=3):
        net, cx, cz = cell("kleb", x, z)
        for k in range(parts):
            a0, a1 = yaw + (k / parts - 0.5) * w / r, yaw + ((k + 1) / parts - 0.5) * w / r
            p = [(x - cx + math.sin(a) * r, q, z - cz + math.cos(a) * r) for a, q in ((a0, y), (a1, y), (a1, y + h), (a0, y + h))]
            mid = (a0 + a1) / 2
            i = len(net.v)
            net.quad(p, (math.sin(mid), 0, math.cos(mid)), ch, col)
            for q, u in zip(range(i, i + 4), (k, k + 1, k + 1, k)):
                net.uv[q] = (ch % 8 / 8 + (3 + (F - 6) * u / parts) / (8 * F), net.uv[q][1])
        count["kleber"] += 1

    for q in place["props"]:
        x, z, yaw = q["x"], -q["y"], q.get("yaw", 0.0)
        if math.dist((x, z), CENTER) > REACH:
            continue
        y = high[int((z - CENTER[1] + REACH) / STEP), int((x - CENTER[0] + REACH) / STEP)]
        if np.isnan(y):
            continue
        y = float(y)
        if q["model"] == "lantern":
            for _ in range(rng.randint(1, 6)):
                s = rng.choice((0.07, 0.08, 0.1))
                patch(x, z, y + rng.uniform(1.42, 2.0), 0.083, rng.uniform(0, math.tau), s, s * rng.uniform(0.8, 1.0), 16 + rng.randrange(8))
            if rng.random() < 0.4:                                     # Pappplakat, zwei Seiten mit Kabelbindern am Mast
                n, a, w, h, up = rng.randrange(6), rng.uniform(0, math.tau), 0.59, 0.84, y + 2.15
                ch = 32 + n % 4 * 2 + n // 4 * 16
                net, cx, cz = cell("kleb", x, z)
                for side in (0, math.pi):
                    s, c = math.sin(a + side), math.cos(a + side)
                    ox, oz = x - cx + s * 0.085, z - cz + c * 0.085
                    pts = [(ox + c * e * w / 2 - s * 0.0, up + f * h, oz - s * e * w / 2) for e, f in ((-1, 0), (1, 0), (1, 1), (-1, 1))]
                    net.quad(pts, (s, 0, c), ch, (235, 232, 226), 2)
                count["plakate"] += 1
        elif q["model"] in ("ticket", "mailbox", "litter"):
            w, d, lo, hi = {"ticket": (0.29, 0.221, 0.3, 1.0), "mailbox": (0.16, 0.161, 0.8, 1.05), "litter": (0.21, 0.262, 0.3, 0.6)}[q["model"]]
            for _ in range(rng.randint(1, 3) if q["model"] == "ticket" else 0):
                s = rng.uniform(0.06, 0.1)
                net, cx, cz = cell("kleb", x, z)
                lx, ly = rng.uniform(-w + 0.08, w - 0.08), rng.uniform(lo, hi)
                c, sn = math.cos(yaw), math.sin(yaw)
                pts = [(x - cx + (lx + e * s / 2) * -c + -(d + 0.002) * sn, y + ly + f * s, z - cz - (lx + e * s / 2) * -sn - (d + 0.002) * c) for e, f in ((-1, 0), (1, 0), (1, 1), (-1, 1))]
                net.quad(pts, (-sn, 0, -c), 16 + rng.randrange(8))
                count["kleber"] += 1
    # Drahtseile quer über schmale Straßen, wie überall in der Südstadt (Halt für Leuchten und Schmuck)
    street = [la for la in lanes if la.get("cls") == "residential"]
    used: list = []
    for la in street:
        q = la["pts"]
        pts = [(q[i], q[i + 1]) for i in range(0, len(q) - 1, 2)]
        for a, b in zip(pts, pts[1:]):
            long = math.dist(a, b)
            for k in range(int(long // 2) + 1):
                x, z = a[0] + (b[0] - a[0]) * k * 2 / max(long, 0.01), a[1] + (b[1] - a[1]) * k * 2 / max(long, 0.01)
                if long < 0.2 or math.dist((x, z), CENTER) > REACH or any(math.dist((x, z), o) < 24 for o in used):
                    continue
                nx, nz = -(b[1] - a[1]) / long, (b[0] - a[0]) / long
                ends = []
                for side in (1, -1):
                    ray = LineString([(x, z), (x + nx * side * 15, z + nz * side * 15)])
                    hits = [ray.intersection(houses[int(h)]) for h in tree_h.query(ray, "intersects")]
                    if hits:
                        ends.append(min((h.distance(Point(x, z)) for h in hits)) * side)
                if len(ends) != 2 or not 7 < ends[0] - ends[1] < 24:
                    continue
                used.append((x, z))
                net, cx, cz = cell("seil", x, z)
                y0, y1, n = rng.uniform(6.6, 7.4), rng.uniform(6.6, 7.4), 14
                line = []
                for i in range(n + 1):
                    t = i / n
                    d = ends[0] + (ends[1] - ends[0]) * t
                    line.append((x + nx * d - cx, y0 + (y1 - y0) * t - 0.45 * 4 * t * (1 - t), z + nz * d - cz))
                r = 0.011
                fx, fz = (b[0] - a[0]) / long * r, (b[1] - a[1]) / long * r
                for p, o in zip(line, line[1:]):
                    ring = [((v[0] + ox, v[1] + oy, v[2] + oz)) for v in (p, o) for ox, oy, oz in ((fx, -r * 0.7, fz), (-fx, -r * 0.7, -fz), (0, r, 0))]
                    for i, j in ((0, 1), (1, 2), (2, 0)):
                        k = len(net.v)
                        e = [((ring[i][c] + ring[j][c]) / 2 - p[c]) / r for c in range(3)]
                        net.quad([ring[i], ring[j], ring[j + 3], ring[i + 3]], tuple(e), 17)
                        net.uv[k:] = [(1.12 / 8, 2.12 / 8)] * 4
                count["seile"] += 1
    out = Pack()
    tris = 0
    for (kind, i, j), net in sorted(nets.items()):
        out.node(f"{kind}_{i}_{j}", net.parts(), 0, ((i + 0.5) * CELL, 0, (j + 0.5) * CELL))
        tris += len(net.f)
    path = ROOT / "data" / "platz_kleinkram.bin"
    out.write(path)
    print(count, tris, "Dreiecke", len(nets), "Netze", path.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
