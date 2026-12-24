"""Baukasten für alles in den Läden (Auftrag 64, docs/laeden-innen.md). Benutzt von build_shop_food.py und build_shop_retail.py.

  from shopkit import Shop, Sheet, write_all
  p = Shop("hocker")                                   # Maße in Metern, y hoch, vorn ist +z, steht auf y = 0
  p.lathe("chrom", [(0.2, 0), (0.2, 0.02)], "#c8ccd0") # alle Formen aus propkit.Prop: lathe, rbox, tube, sheet, plate, leaf
  p.solid((0, 0.35, 0), (0.4, 0.7, 0.4))               # Kollisionskasten (Mitte, Maße)
  p.label("cola", (0, 0.1, 0.03), (0.05, 0.08))# Bild aus dem Sammelbild
  write_all("handel", [p, ...], sheet)                 # -> assets/shops/handel.glb, handel.json, handel.jpg

Eine Ecke trägt: COLOR = Farbe (sRGB) und Leuchten (Alpha, 0 bis 1 = 0 bis 4), UV = Lage im Feld, UV2.x = gepackt
(Feld + 64 Metall + 128 „Farbe kommt vom Platzieren“ + 256 * Abnutzung 0 bis 3 + 1024 * Fett 0 bis 3 + Rauheit * 0,98), UV2.y = freie Kante 0 oder 1. So reicht EIN Material je Sammelbild. Glas ist eine zweite Fläche (Material „glas“, Alpha = Deckung).
Danach rechnet `finish` die Verdeckung (Ecken, Fugen, unter Kanten dunkler) in die Eckenfarbe und eine einfache ferne Stufe (`<name>~fern`).
"""
from __future__ import annotations

import io
import json
import math
import os
import re
import urllib.request
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from glb import Material, Node, Primitive, Writer
from propkit import Prop, arc3, disc, rot, rrect  # noqa: F401  (für die Bauskripte mit)

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "shops")

# --------------------------------------------------------------------------------------------------- Oberflächen
CELL = 1024
COLS = 4
MEAN = 0.5                      # linearer Mittelwert der Oberflächen-Felder (Farbe der Ecke * Feld / MEAN)
SURFACES = 16                   # so viele Felder sind Oberflächen (gemeinsam, oberflaechen*.jpg), danach kommen eigene Bilder je Quelle
# Feld: Name bei Poly Haven oder ambientCG (beide CC0, ambientCG = große Anfangsbuchstaben) oder gerechnet
BASE = ["Plastic013A", "oak_veneer_01", "black_walnut_veneer_01", "Metal009", "marmor", "terrazzo", "gewebe", "leather_white",
        "geflecht", "wood_table_worn", "karton", "granit", "plywood", "strick", "Plastic018A", "kruste"]
# Poly Haven: Buntheit, Kontrast, Maserung im Foto senkrecht (dann drehen), Stärke des Reliefs
HAVEN = {"Plastic013A": (0.0, 1.0, False, 0.2), "Metal009": (0.0, 1.3, False, 1.0), "Plastic018A": (0.0, 1.0, False, 1.0),
         "oak_veneer_01": (0.7, 0.65, True, 1.0), "black_walnut_veneer_01": (0.9, 1.5, False, 1.0), "leather_white": (0.2, 2.2, False, 1.0),
         "wood_table_worn": (0.8, 0.8, False, 1.0), "plywood": (0.7, 1.0, False, 1.0)}
# Gerechnet: Stärke des Reliefs aus der Höhe (Steigung), Schwankung der Rauheit
RELIEF = {"marmor": (0.0, 0.2), "terrazzo": (0.0, 0.2), "gewebe": (4.0, 0.1), "geflecht": (7.0, 0.3),
          "karton": (1.0, 0.1), "granit": (0.0, 0.2), "strick": (5.0, 0.1), "kruste": (5.0, 0.5)}

# Material: Feld, Rauheit, Metall, Meter je Kachel, Maserung (0 = egal, 1 = längs der langen Achse der Form)
MATS = {
    "lack": (0, 0.32, 0, 1.0, 0), "matt": (14, 0.75, 0, 0.6, 0), "plastik": (14, 0.42, 0, 0.4, 0), "plastik_alt": (14, 0.6, 0, 0.4, 0), "gummi": (14, 0.9, 0, 0.4, 0),
    "keramik": (0, 0.14, 0, 1.0, 0), "emaille": (0, 0.2, 0, 1.0, 0), "papier": (10, 0.9, 0, 0.9, 0), "karton": (10, 0.92, 0, 0.5, 0),
    "eiche": (1, 0.5, 0, 1.1, 1), "nussbaum": (2, 0.42, 0, 1.1, 1), "altholz": (9, 0.7, 0, 1.0, 1), "kiefer": (12, 0.65, 0, 1.0, 1), "lackholz": (12, 0.42, 0, 1.6, 1),
    "stahl": (3, 0.34, 1, 0.8, 1), "chrom": (0, 0.12, 1, 1.0, 0), "messing": (0, 0.26, 1, 1.0, 0), "alu": (3, 0.42, 1, 0.6, 1), "eisen": (14, 0.55, 1, 0.3, 0),
    "blech": (14, 0.38, 0, 0.3, 0),                                  # pulverbeschichtet: Farbe über Metall
    "marmor": (4, 0.2, 0, 1.4, 0), "terrazzo": (5, 0.3, 0, 1.0, 0), "granit": (11, 0.25, 0, 0.8, 0), "terrakotta": (15, 0.85, 0, 0.6, 0),
    "stoff": (6, 0.95, 0, 0.5, 0), "stoff_fein": (6, 0.92, 0, 0.22, 0), "strick": (13, 0.95, 0, 0.3, 0), "jeans": (6, 0.9, 0, 0.16, 0),
    "leder": (7, 0.5, 0, 0.6, 0), "geflecht": (8, 0.8, 0, 0.35, 0), "blatt": (0, 0.5, 0, 0.3, 0),
    "essen": (15, 0.6, 0, 0.22, 0), "feucht": (15, 0.2, 0, 0.3, 0), "licht": (0, 0.6, 0, 1.0, 0), "bild": (16, 0.5, 0, 1.0, 0),
    "glas": (0, 0.05, 0, 1.0, 0),
}
NO_EDGE = ("essen", "feucht", "licht", "bild", "stoff", "stoff_fein", "strick", "jeans", "blatt", "glas", "papier", "karton")


def srgb(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return tuple(int(c[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return tuple(c)


def mix(a, b, t):
    a, b = srgb(a), srgb(b)
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def seed(name):
    """Würfel, fest aus einem Namen (nie hash(): der ist je Lauf anders)."""
    return np.random.default_rng(zlib.crc32(name.encode()))


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-8), 1 / 2.4) - 0.055)


def tile_noise(n, freq, rng, octaves=4):
    """Kachelbares Rauschen 0 bis 1 (n x n), `freq` Wellen je Kachel (x, y)."""
    fx, fy = (freq, freq) if np.isscalar(freq) else freq
    out, amp, total = np.zeros((n, n)), 1.0, 0.0
    for _ in range(octaves):
        g = rng.random((fy, fx))
        y, x = np.mgrid[0:n, 0:n] / n
        gx, gy = x * fx, y * fy
        ix, iy = gx.astype(int), gy.astype(int)
        tx, ty = gx - ix, gy - iy
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = g[iy % fy, ix % fx] * (1 - tx) + g[iy % fy, (ix + 1) % fx] * tx
        b = g[(iy + 1) % fy, ix % fx] * (1 - tx) + g[(iy + 1) % fy, (ix + 1) % fx] * tx
        out += amp * (a * (1 - ty) + b * ty)
        total += amp
        amp *= 0.5
        fx, fy = min(fx * 2, n // 2), min(fy * 2, n // 2)
    return out / total


def _ambient(name, cache="/tmp/ph"):
    """Farbe, (1, Rauheit, 0) und Normale einer Oberfläche von ambientCG (CC0)."""
    import zipfile
    os.makedirs(cache, exist_ok=True)
    path = os.path.join(cache, name + ".zip")
    if not os.path.exists(path):
        with urllib.request.urlopen(urllib.request.Request(f"https://ambientcg.com/get?file={name}_1K-JPG.zip", headers={"User-Agent": "asset-fetch/1.0"}), timeout=60) as r, open(path, "wb") as f:
            f.write(r.read())
    out = []
    with zipfile.ZipFile(path) as z:
        for kind in ("Color", "Roughness", "NormalGL"):
            im = Image.open(io.BytesIO(z.read(f"{name}_1K-JPG_{kind}.jpg"))).convert("RGB").resize((CELL, CELL), Image.LANCZOS)
            out.append(np.asarray(im, np.float64) / 255.0)
    out[1] = np.stack([np.ones((CELL, CELL)), out[1][..., 0], np.zeros((CELL, CELL))], axis=-1)
    return out


def _haven(name, cache="/tmp/ph"):
    if name[0].isupper():
        return _ambient(name, cache)
    os.makedirs(cache, exist_ok=True)
    out = []
    for kind in ("diff", "arm", "nor_gl"):
        path = os.path.join(cache, f"{name}_{kind}.jpg")
        if not os.path.exists(path):
            url = f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{name}/{name}_{kind}_1k.jpg"
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"}), timeout=60) as r, open(path, "wb") as f:
                f.write(r.read())
        out.append(np.asarray(Image.open(path).convert("RGB").resize((CELL, CELL), Image.LANCZOS), np.float64) / 255.0)
    return out


def _load_cells(path):
    im = np.asarray(Image.open(path).convert("RGB"), np.uint8)
    return [im[(k // COLS) * CELL:(k // COLS + 1) * CELL, (k % COLS) * CELL:(k % COLS + 1) * CELL] for k in range(SURFACES)]


def _relief(h, k):
    """Normale (R, G, Grün zeigt nach oben) aus einer kachelbaren Höhe 0 bis 1."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * k
    n = np.stack([-gx, -gy, np.ones_like(h)], axis=-1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def _array_import(path, rows, high=True):
    if os.path.exists(path + ".import"):                                # mehr Bildreihen: Angabe nachziehen, sonst liegen alle Bilder falsch
        text = open(path + ".import").read()
        new = re.sub(r"slices/vertical=\d+", f"slices/vertical={rows}", text)
        if new != text:
            with open(path + ".import", "w") as f:
                f.write(new)
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w") as f:
            f.write("[remap]\n\nimporter=\"2d_array_texture\"\ntype=\"CompressedTexture2DArray\"\n\n[params]\n\ncompress/mode=2\n"
                    f"compress/high_quality={'true' if high else 'false'}\ncompress/lossy_quality=0.9\ncompress/hdr_compression=1\ncompress/channel_pack=0\n"
                    f"mipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal={COLS}\nslices/vertical={rows}\n")


def surfaces():
    """Die sechzehn Oberflächen für beide Quellen. oberflaechen.jpg: Farbe als Faktor um MEAN (die Farbe selbst kommt von der Ecke),
    oberflaechen_relief.jpg: R, G = Normale, B = Rauheit als Faktor um 0,5. Dazu spuren.png (siehe `traces`). Einmal gerechnet, dann gelesen."""
    path, rel = os.path.join(OUT, "oberflaechen.jpg"), os.path.join(OUT, "oberflaechen_relief.jpg")
    if os.path.exists(path) and os.path.exists(rel) and os.path.exists(os.path.join(OUT, "spuren.png")):
        return _load_cells(path)
    fields, reliefs = [], []
    for name in BASE:
        rng = seed(name)
        h = None
        if name == "kruste":                              # Brot, Fleisch, Ton: Poren und Flecken
            h = tile_noise(CELL, 18, rng, 6)
            pore = np.clip((0.40 - tile_noise(CELL, 60, rng, 3)) * 8, 0, 1)
            blotch = tile_noise(CELL, 7, rng, 5)
            f = (1.0 + (h - 0.5) * 0.9 + (blotch - 0.5) * 0.7 - 0.35 * pore)[..., None] * (1 + (blotch - 0.5)[..., None] * np.array([-0.1, 0.0, 0.2]))
            h = h - pore * 0.3
        elif name == "strick":
            y, x = np.mgrid[0:CELL, 0:CELL] / CELL
            k = 32
            u, v = x * k % 1.0, (y * k + 0.5 * np.abs(((x * k) % 1.0) - 0.5) * 2) % 1.0
            h = np.sin(np.pi * v) * (0.35 + 0.65 * np.sin(np.pi * ((u * 2) % 1.0)))
            f = (0.45 + 0.8 * h + (tile_noise(CELL, 128, rng, 2) - 0.5) * 0.35)[..., None] * np.ones(3)
        elif name == "karton":
            f = 1.0 + ((tile_noise(CELL, (160, 40), rng, 3) - 0.5) * 0.22 + (tile_noise(CELL, 7, rng, 4) - 0.5) * 0.14)[..., None] * np.ones(3)
        elif name == "marmor":
            warp = tile_noise(CELL, 4, rng, 5) * 1.6
            y, x = np.mgrid[0:CELL, 0:CELL] / CELL
            vein = np.abs(np.sin(np.pi * (x + 2 * y + warp * 2)))
            fine = np.abs(np.sin(np.pi * (3 * x - y + tile_noise(CELL, 7, rng, 5) * 3)))
            f = (1.05 - 0.42 * np.exp(-vein * 16) - 0.16 * np.exp(-fine * 22) + (tile_noise(CELL, 5, rng, 5) - 0.5) * 0.25)[..., None] * np.array([1.0, 0.995, 0.985])
        elif name == "terrazzo":
            f = np.ones((CELL, CELL, 3)) * 1.0 + (tile_noise(CELL, 90, rng, 2) - 0.5)[..., None] * 0.12
            im = Image.fromarray(np.full((CELL, CELL, 3), 128, np.uint8))
            d = ImageDraw.Draw(im)
            for _ in range(2600):
                cx, cy, r = rng.uniform(0, CELL), rng.uniform(0, CELL), rng.choice([3, 5, 8, 13], p=[0.45, 0.33, 0.17, 0.05])
                pts = [(math.cos(a) * r * rng.uniform(0.6, 1.1), math.sin(a) * r * rng.uniform(0.6, 1.1)) for a in np.sort(rng.uniform(0, 6.28, 6))]
                c = tuple(int(v * 128) for v in np.array([(0.55, 0.52, 0.5), (1.5, 1.45, 1.35), (1.1, 0.8, 0.62), (0.75, 0.8, 0.85)][rng.integers(4)]))
                for ox in (-CELL, 0, CELL):
                    for oy in (-CELL, 0, CELL):
                        if -20 < cx + ox < CELL + 20 and -20 < cy + oy < CELL + 20:
                            d.polygon([(cx + ox + px, cy + oy + py) for px, py in pts], fill=c)
            f = f * np.asarray(im, float) / 128
        elif name == "gewebe":
            y, x = np.mgrid[0:CELL, 0:CELL] / CELL * 128
            over = ((x.astype(int) + y.astype(int)) % 2) == 0
            u, v = np.where(over, y % 1, x % 1), np.where(over, x % 1, y % 1)
            f = (0.55 + 0.6 * np.sin(np.pi * u) * (0.75 + 0.25 * np.sin(np.pi * v)) + (tile_noise(CELL, 128, rng, 2) - 0.5) * 0.3 + (tile_noise(CELL, 5, rng, 4) - 0.5) * 0.2)[..., None] * np.ones(3)
        elif name == "granit":
            g = tile_noise(CELL, 128, rng, 3)
            q = tile_noise(CELL, 60, rng, 3)
            f = (1.0 + (g - 0.5) * 1.1 - 0.5 * (q > 0.66) + 0.5 * (q < 0.33) + (tile_noise(CELL, 5, rng, 4) - 0.5) * 0.2)[..., None] * np.array([1.0, 0.985, 0.96])
        elif name == "geflecht":
            y, x = np.mgrid[0:CELL, 0:CELL] / CELL * 12
            over = ((x.astype(int) + y.astype(int)) % 2) == 0
            fx, fy = x % 1.0, y % 1.0
            u, v = np.where(over, fy, fx), np.where(over, fx, fy)
            body = np.sqrt(np.clip(1 - ((u - 0.5) / 0.46) ** 2, 0, 1)) * (0.72 + 0.28 * np.sin(np.pi * v))
            strand = 0.9 + 0.1 * np.cos(u * np.pi * 8)
            f = (0.18 + 1.15 * body * strand)[..., None] * (1 + (tile_noise(CELL, 24, rng, 2) - 0.5)[..., None] * 0.35) * np.ones(3)
        else:
            diff, arm, nor = _haven(name)
            chroma, contrast, turned, strength = HAVEN[name]
            nor = (nor * 2 - 1) * (strength, strength, 1.0)
            if turned:                                      # Maserung waagerecht wie bei den übrigen
                diff, arm = diff.transpose(1, 0, 2), arm.transpose(1, 0, 2)
                nor = nor.transpose(1, 0, 2)
                nor = np.stack([-nor[..., 1], -nor[..., 0], nor[..., 2]], axis=-1)
            f = to_linear(diff) * (0.5 + 0.5 * arm[:, :, :1])
            grey = f @ np.array([0.2126, 0.7152, 0.0722])
            f = grey[..., None] + (f - grey[..., None]) * chroma
            f = np.power(np.maximum(f / f.mean(axis=(0, 1)), 1e-4), contrast)
        f = np.clip(f / f.mean(axis=(0, 1)) * MEAN, 0, 1)
        fields.append(np.round(to_srgb(f) * 255).astype(np.uint8))
        if name in RELIEF:
            k, dr = RELIEF[name]
            g = f @ np.array([0.2126, 0.7152, 0.0722]) / MEAN
            nor = _relief(g if h is None else h, k)
            rough = np.clip(0.5 * (1 + (tile_noise(CELL, 9, rng, 5) - 0.5) * 2 * dr + (1 - g) * 0.25), 0, 1)
        else:
            rough = np.clip(arm[..., 1] / arm[..., 1].mean() * 0.5, 0, 1)
        reliefs.append(np.round(np.stack([nor[..., 0] * 0.5 + 0.5, nor[..., 1] * 0.5 + 0.5, rough], axis=-1) * 255).clip(0, 255).astype(np.uint8))
    os.makedirs(OUT, exist_ok=True)
    for where, group in ((path, fields), (rel, reliefs)):
        im = np.zeros((CELL * 4, CELL * COLS, 3), np.uint8)
        for k, f in enumerate(group):
            im[(k // COLS) * CELL:(k // COLS + 1) * CELL, (k % COLS) * CELL:(k % COLS + 1) * CELL] = f
        Image.fromarray(im).save(where, quality=88, subsampling=0)
        _array_import(where, 4)
    traces()
    return _load_cells(path)


def traces():
    """spuren.png, kachelbar, 1 m: R = Kratzer, G = Fingerabdrücke, Wischer, Ringe, B = Flecken (für Abplatzer und Schmutz, volle Spanne 0 bis 1)."""
    rng = seed("spuren")
    big = 2

    def draw(fn):
        im = Image.new("L", (CELL * big, CELL * big), 0)
        d = ImageDraw.Draw(im)
        fn(d)
        return np.asarray(im.resize((CELL, CELL), Image.LANCZOS), float) / 255

    def wrapped(pts, call):
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                q = [(x + ox * CELL * big, y + oy * CELL * big) for x, y in pts]
                if max(x for x, _ in q) > 0 and min(x for x, _ in q) < CELL * big and max(y for _, y in q) > 0 and min(y for _, y in q) < CELL * big:
                    call(q)

    def scratches(d):
        for i in range(420):
            n = CELL * big
            x, y = rng.uniform(0, n), rng.uniform(0, n)
            a = rng.normal(0.35, 0.5) if rng.random() < 0.7 else rng.uniform(0, math.pi)
            ln, bend = float(rng.choice([25, 60, 140, 380], p=[0.45, 0.33, 0.17, 0.05])) * big * rng.uniform(0.6, 1.3), rng.normal(0, 0.25)
            pts = [(x + math.cos(a + bend * t) * ln * t, y + math.sin(a + bend * t) * ln * t) for t in np.linspace(0, 1, 8)]
            tone, w = int(rng.uniform(70, 255)), 1 if rng.random() < 0.85 else 3
            wrapped(pts, lambda q: d.line(q, fill=tone, width=w))

    def prints(d):
        n = CELL * big
        for i in range(46):                                             # Fingerkuppen, oft zu mehreren
            x, y, a = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(-0.6, 0.6)
            for k in range(int(rng.integers(1, 5))):
                cx, cy = x + k * 19 * big * math.cos(a) + rng.normal(0, 6), y + k * 19 * big * math.sin(a) + rng.normal(0, 14)
                tone = int(rng.uniform(70, 170))
                for r in range(8, 0, -2):
                    wrapped([(cx - r * big * 0.75, cy - r * big), (cx + r * big * 0.75, cy + r * big)], lambda q: d.ellipse((*q[0], *q[1]), outline=tone, width=1))
        for i in range(7):                                              # Ringe von Tassen und Gläsern
            x, y, r = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(30, 42) * big
            a0, tone = rng.uniform(0, 360), int(rng.uniform(120, 230))
            wrapped([(x - r, y - r), (x + r, y + r)], lambda q: d.arc((*q[0], *q[1]), a0, a0 + float(210 + 60 * (i % 3)), fill=tone, width=3 * big))
        for i in range(130):                                            # Tropfen
            x, y, r = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(1, 4) * big
            tone = int(rng.uniform(80, 220))
            wrapped([(x - r, y - r), (x + r, y + r)], lambda q: d.ellipse((*q[0], *q[1]), fill=tone))

    wipe = np.clip((tile_noise(CELL, (4, 70), rng, 3) - 0.5) * 2.2, 0, 1) * np.clip((tile_noise(CELL, 4, rng, 4) - 0.42) * 4, 0, 1)
    smear = np.clip(draw(prints) + wipe * 0.45, 0, 1)
    b = tile_noise(CELL, 9, rng, 7)
    b = np.argsort(np.argsort(b.ravel())).reshape(b.shape) / b.size            # gleich verteilt: Schwelle = Flächenanteil
    im = np.stack([np.clip(draw(scratches), 0, 1), smear, b], axis=-1)
    Image.fromarray(np.round(im * 255).astype(np.uint8)).save(os.path.join(OUT, "spuren.png"), optimize=True)


# --------------------------------------------------------------------------------------------------- Sammelbild (Etiketten, Packungen, Essen)
_fonts = {}


def font(name, size):
    """Schrift aus tools/sign_fonts: sans, condensed, round, serif, brush, script, jugend."""
    key = (name, int(size))
    if key not in _fonts:
        from fontTools.ttLib import TTFont
        f = TTFont(os.path.join(HERE, "sign_fonts", f"{name}.woff2"))
        f.flavor = None
        buf = io.BytesIO()
        f.save(buf)
        buf.seek(0)
        _fonts[key] = ImageFont.truetype(buf, int(size))
    return _fonts[key]


def fit_text(d, box, text, name, color, size=400, anchor="mm", stroke=0, stroke_fill=None):
    """Schreibt Text so groß wie möglich in den Kasten (x0, y0, x1, y1)."""
    w, h = box[2] - box[0], box[3] - box[1]
    size = min(size, 400)
    probe = font(name, 100)
    l, t, r, b = d.multiline_textbbox((0, 0), text, font=probe, align="center")
    s = max(5, int(min(size, 100 * w / max(r - l, 1), 100 * h / max(b - t, 1))))
    f = font(name, s)
    l, t, r, b = d.multiline_textbbox((0, 0), text, font=f, align="center", stroke_width=stroke)
    d.multiline_text(((box[0] + box[2] - (r + l)) / 2, (box[1] + box[3] - (b + t)) / 2), text, font=f, fill=color, align="center",
                     stroke_width=stroke, stroke_fill=stroke_fill)


class Sheet:
    """Eigene Bilder hinter den zwölf Oberflächen. `cell(name, w, h)` gibt (Bild, Zeichner) zum Malen; gepackt wird in Regalreihen."""

    def __init__(self, fields=4):
        self.fields = fields
        self.items = {}
        self.where = {}

    def cell(self, name, w, h, color="#ffffff"):
        im = Image.new("RGB", (w, h), tuple(int(v * 255 + 0.5) for v in srgb(color)))
        self.items[name] = im
        return im, ImageDraw.Draw(im)

    def put(self, name, im):
        self.items[name] = im.convert("RGB")

    def pack(self):
        self.pages = [Image.new("RGB", (CELL, CELL), (128, 128, 128)) for _ in range(self.fields)]
        pad = 4
        page, x, y, row = 0, 0, 0, 0
        for name, im in sorted(self.items.items(), key=lambda kv: (-kv[1].height, -kv[1].width, kv[0])):
            w, h = im.width + 2 * pad, im.height + 2 * pad
            if x + w > CELL:
                x, y, row = 0, y + row, 0
            if y + h > CELL:
                page, x, y, row = page + 1, 0, 0, 0
            if page >= self.fields:
                raise SystemExit(f"Sammelbild voll ({name}): mehr Felder in Sheet(fields=…)")
            big = Image.new("RGB", (w, h))                          # Rand aus den Randpixeln, sonst laufen Nachbarn hinein
            big.paste(im.resize((w, h), Image.BILINEAR), (0, 0))
            big.paste(im, (pad, pad))
            self.pages[page].paste(big, (x, y))
            self.where[name] = (SURFACES + page, (x + pad) / CELL, (y + pad) / CELL, im.width / CELL, im.height / CELL)
            x += w
            row = max(row, h)

    def rect(self, name):
        if not self.where:
            self.pack()
        return self.where[name]

    def mean(self, name):
        return tuple(np.asarray(self.items[name], float).mean(axis=(0, 1)) / 255.0)

    def save(self, path):
        surfaces()
        if not self.where and self.items:
            self.pack()
        pages = [np.asarray(p) for p in self.pages] if self.items else [np.full((CELL, CELL, 3), 128, np.uint8)]
        rows = math.ceil(len(pages) / COLS)
        im = np.full((rows * CELL, COLS * CELL, 3), 128, np.uint8)
        for k, f in enumerate(pages):
            im[(k // COLS) * CELL:(k // COLS + 1) * CELL, (k % COLS) * CELL:(k % COLS + 1) * CELL] = f
        Image.fromarray(im).save(path, quality=90, subsampling=0)
        _array_import(path, rows, False)
        return rows


SHEET: Sheet | None = None


def use_sheet(sheet):
    global SHEET
    SHEET = sheet


# --------------------------------------------------------------------------------------------------- Formen
class Shop(Prop):
    """Ein Modell. Farben sind sRGB (Hex oder Tupel 0 bis 1). `glow` und `tint` gelten für alles, was danach kommt."""

    def __init__(self, name, ground=True, split=0.0, ao=0.35):
        super().__init__(name)
        self.solids = []
        self.glow = 0.0             # Eigenleuchten 0 bis 4
        self.tint = False           # True: Diese Teile bekommen ihre Farbe beim Platzieren (`tint`), die eigene ist der Ersatz
        self.ground = ground        # steht auf etwas: bekommt einen weichen Schatten darunter
        self.split = split          # große Flächen so fein teilen (m), damit die Verdeckung Verläufe zeigt
        self.ao = ao                # Reichweite der Verdeckung (m), 0 = keine
        self.alpha = 0.18           # Deckung von Glas
        self.wear = 0.33            # Abnutzung 0 bis 1 (Kratzer, blanke Kanten, Abplatzer), gilt wie glow und tint für alles danach
        self.fett = 0.0             # Fett, Ruß, Fingerabdrücke 0 bis 1
        self.marks = {}             # benannte Punkte (z. B. Lage der Lampe)

    # propkit rechnet mit linearen Farben; hier bleibt alles sRGB, dazu Feld, Rauheit und Lage im Feld
    def add(self, mat, pos, nrm, tri, color, uv=None, layer=None):
        pos = np.asarray(pos, float).reshape(-1, 3)
        nrm = np.asarray(nrm, float).reshape(-1, 3)
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
        tri = np.asarray(tri, np.int64).reshape(-1, 3)
        a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
        g = np.cross(b - a, c - a)
        keep = np.linalg.norm(g, axis=1) > 1e-10
        tri, g = tri[keep], g[keep]
        flip = np.einsum("ij,ij->i", g, nrm[tri].sum(axis=1)) < 0
        tri[flip] = tri[flip][:, [0, 2, 1]]
        col = np.tile(srgb(color), (len(pos), 1)) if isinstance(color, str) or np.ndim(color) == 1 else np.asarray(color, float)
        lay, rough, metal, size, grain = MATS[mat]
        if uv is None:
            uv = self._project(pos, nrm, size, grain)
        else:
            uv = np.asarray(uv, float).reshape(-1, 2)
        if layer is not None:
            lay = layer
        a4 = np.full(len(pos), self.alpha if mat == "glas" else min(self.glow / 4.0, 1.0))
        code = lay + 64 * metal + 128 * bool(self.tint) + 256 * round(self.wear * 3) + 1024 * round(self.fett * 3) + rough * 0.98
        self.parts.setdefault("glas" if mat == "glas" else "fest", []).append((
            pos @ self.turn.T + self.at, nrm @ self.turn.T, tri, np.column_stack([col, a4]), uv, np.tile((code, 0.0 if mat not in NO_EDGE else -1.0), (len(pos), 1))))

    @staticmethod
    def _project(pos, nrm, size, grain):
        ext = pos.max(axis=0) - pos.min(axis=0)
        long_axis = int(np.argmax(ext)) if grain else 0
        ax = np.argmax(np.abs(nrm) + np.array([0.0, 0.01, 0.005]), axis=1)
        uv = np.zeros((len(pos), 2))
        for k in range(3):
            m = ax == k
            u, v = {0: (2, 1), 1: (0, 2), 2: (0, 1)}[k]
            if grain and long_axis == v:                    # Maserung läuft im Feld waagerecht
                u, v = v, u
            uv[m] = pos[m][:, [u, v]]
        uv = uv / size
        return uv - np.floor(uv.min(axis=0))

    def label(self, cell, c, size, turn=None, mat="bild", flip=False, inset=0.0):
        """Ebenes Bild aus dem Sammelbild: Mitte `c`, Größe (Breite, Höhe), schaut nach +z (mit `turn` gedreht)."""
        lay, u0, v0, uw, vh = SHEET.rect(cell)
        w, h = size[0] / 2, size[1] / 2
        q = np.array([(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], float)
        n = np.array([0, 0, 1.0])
        i = inset
        uv = np.array([(i, 1 - i), (1 - i, 1 - i), (1 - i, i), (i, i)], float)
        if flip:
            uv[:, 0] = 1 - uv[:, 0]
        uv = uv * (uw, vh) + (u0, v0)
        if turn is not None:
            q, n = q @ turn.T, turn @ n
        self.add(mat, q + np.asarray(c, float), [n] * 4, [(0, 1, 2), (0, 2, 3)], (1, 1, 1), uv=uv, layer=lay)

    def wrap(self, cell, r, y0, y1, arc=(-180, 180), seg=16, center=(0, 0, 0), r1=None, mat="bild"):
        """Etikett rund um eine Flasche oder Dose: Radius unten `r`, oben `r1`; Mitte des Bildes zeigt nach +z."""
        lay, u0, v0, uw, vh = SHEET.rect(cell)
        r1 = r if r1 is None else r1
        pos, nrm, uv, tri = [], [], [], []
        for i in range(seg + 1):
            t = i / seg
            a = math.radians(arc[0] + (arc[1] - arc[0]) * t)
            s, c = math.sin(a), math.cos(a)
            for rr, y, v in ((r, y0, 1), (r1, y1, 0)):
                pos.append((rr * s, y, rr * c))
                nrm.append((s, (r - r1) / max(y1 - y0, 1e-6), c))
                uv.append((u0 + uw * t, v0 + vh * v))
        for i in range(seg):
            k = i * 2
            tri += [(k, k + 2, k + 3), (k, k + 3, k + 1)]
        self.add(mat, np.array(pos) + np.asarray(center, float), nrm, tri, (1, 1, 1), uv=uv, layer=lay)

    def pack_box(self, front, c, size, side=None, top=None, back=None, bevel=0.0):
        """Schachtel mit Bildern: vorn `front`, seitlich `side`, oben `top` (ohne Angabe die mittlere Farbe der Vorderseite)."""
        x, y, z = (v / 2 for v in size)
        c = np.asarray(c, float)
        col = SHEET.mean(front)
        self.label(front, c + (0, 0, z), (2 * x, 2 * y))
        for cell, off, w, yaw in ((back or front, (0, 0, -z), 2 * x, 180), (side, (x, 0, 0), 2 * z, 90), (side, (-x, 0, 0), 2 * z, -90)):
            if cell:
                self.label(cell, c + off, (w, 2 * y), turn=rot(yaw))
            else:
                self._flat(c + off, (w, 2 * y), rot(yaw), col)
        if top:
            self.label(top, c + (0, y, 0), (2 * x, 2 * z), turn=rot(0, -90))
        else:
            self._flat(c + (0, y, 0), (2 * x, 2 * z), rot(0, -90), col)
        self._flat(c - (0, y, 0), (2 * x, 2 * z), rot(0, 90), col)

    def _flat(self, c, size, turn, color, mat="papier"):
        w, h = size[0] / 2, size[1] / 2
        q = np.array([(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], float) @ turn.T
        self.add(mat, q + np.asarray(c, float), [turn @ np.array([0, 0, 1.0])] * 4, [(0, 1, 2), (0, 2, 3)], color)

    def blob(self, mat, c, radii, color, rough=0.0, name="", seg=10, rings=6, turn=None, flat=None, shade=0.0):
        """Kugelige Form mit unregelmäßiger Oberfläche (Brot, Obst, Fleisch). `rough` = Beulen (Anteil), `flat` = unten abgeflacht ab diesem Anteil,
        `shade` = obere Hälfte dunkler (gebräunt)."""
        rng = seed(self.name + name + str(c))
        bumps = [(rng.normal(size=3), rng.uniform(0, 6.28), rng.uniform(2, 5)) for _ in range(5)]
        pos, uvr = [], []
        for i in range(rings + 1):
            ph = math.pi * i / rings
            for k in range(seg + 1):
                th = 2 * math.pi * k / seg
                pos.append((math.sin(ph) * math.sin(th), math.cos(ph), math.sin(ph) * math.cos(th)))
        unit = np.array(pos)
        f = np.ones(len(unit))
        for v, ph, fr in bumps:
            f += rough * 0.4 * np.sin(unit @ v * fr + ph)
        p = unit * f[:, None]
        if flat is not None:
            p[:, 1] = np.maximum(p[:, 1], -flat)
        p = p * np.asarray(radii, float)
        tri = []
        for i in range(rings):
            for k in range(seg):
                a = i * (seg + 1) + k
                tri += [(a, a + seg + 1, a + seg + 2), (a, a + seg + 2, a + 1)]
        tri = np.array(tri)
        n = np.zeros_like(p)
        g = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
        for k in range(3):
            np.add.at(n, tri[:, k], g)
        for i in range(rings + 1):                              # Naht und Pole schließen
            a, b = i * (seg + 1), i * (seg + 1) + seg
            n[a] = n[b] = n[a] + n[b]
        n[:seg + 1] = n[:seg + 1].sum(axis=0)
        n[-seg - 1:] = n[-seg - 1:].sum(axis=0)
        if (n * unit).sum() < 0:
            n = -n
        col = np.tile(srgb(color), (len(p), 1))
        if shade:
            col = col * (1 - shade * np.clip(unit[:, 1:2], 0, 1))
        if turn is not None:
            p, n = p @ turn.T, n @ turn.T
        self.add(mat, p + np.asarray(c, float), n, tri, col)

    def box(self, mat, c, size, color, bevel=0.006, n=1, **kw):
        self.rbox(mat, c, size, color, bevel=bevel, n=n, **kw)

    def rod(self, mat, a, b, r, color, sides=8, cap=True):
        self.tube(mat, [a, b], r, color, sides=sides, cap=cap)

    def screw(self, c, r=0.004, turn=None, color="#9a9da0"):
        """Schraubenkopf mit Schlitz, schaut nach +z."""
        t = np.eye(3) if turn is None else turn
        old = (self.at, self.turn)
        self.at, self.turn = self.turn @ np.asarray(c, float) + self.at, self.turn @ t
        self.lathe("chrom", [(r, 0), (r, r * 0.3), (r * 0.7, r * 0.55), (0, r * 0.6)], color, seg=8, axis="z")
        self.rbox("matt", (0, 0, r * 0.62), (r * 1.4, r * 0.22, r * 0.06), "#222222", n=0)
        self.at, self.turn = old

    def include(self, other, at=(0, 0, 0), turn=None, scale=1.0):
        """Ein anderes Modell mit hineinnehmen (z. B. Flaschen im Regal)."""
        t = np.eye(3) if turn is None else turn
        for m, items in other.parts.items():
            for p, n, tri, col, uv, uv2 in items:
                q = (p * scale) @ t.T + np.asarray(at, float)
                self.parts.setdefault(m, []).append((q @ self.turn.T + self.at, n @ t.T @ self.turn.T, tri, col.copy(), uv, uv2))      # Farbe kopieren: `lit` ändert sie

    def solid(self, c, size):
        """Kollisionskasten (Mitte, Maße)."""
        self.solids.append([round(float(v), 4) for v in (*c, *size)])

    # ----------------------------------------------------------------------------------------------- Ausgabe
    def merged(self):
        out = {}
        for m, items in self.parts.items():
            at, tri = 0, []
            for it in items:
                tri.append(it[2] + at)
                at += len(it[0])
            out[m] = [np.concatenate([i[0] for i in items]), np.concatenate([i[1] for i in items]), np.concatenate(tri),
                      np.concatenate([i[3] for i in items]), np.concatenate([i[4] for i in items]), np.concatenate([i[5] for i in items])]
        return out


def _split(mesh, limit):
    """Teilt lange Kanten, bis keine mehr länger als `limit` ist; gemeinsame Kanten werden gleich geteilt (keine Risse)."""
    pos, nrm, tri, col, uv, uv2 = mesh
    for _ in range(7):
        e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
        ln = np.linalg.norm(pos[e[:, 0]] - pos[e[:, 1]], axis=1)
        area = np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1)
        ln = np.where(np.tile(area / np.maximum(ln.reshape(3, -1).max(axis=0), 1e-9), 3) < limit * 0.45, 0.0, ln)      # schmale Streifen (Fasen) bleiben
        if ln.max() <= limit:
            break
        key = np.sort(e, axis=1)
        long = ln > limit
        uq, inv = np.unique(key[long], axis=0, return_inverse=True)
        mid = len(pos) + np.arange(len(uq))
        pos, nrm, col, uv, uv2 = (np.concatenate([v, (v[uq[:, 0]] + v[uq[:, 1]]) / 2]) for v in (pos, nrm, col, uv, uv2))
        em = np.full(len(e), -1)
        em[long] = mid[inv.reshape(-1)]
        m = em.reshape(3, -1).T
        new = []
        for (a, b, c), (ab, bc, ca) in zip(tri.tolist(), m.tolist()):
            if ab < 0 and bc < 0 and ca < 0:
                new.append((a, b, c))
            elif ab >= 0 and bc >= 0 and ca >= 0:
                new += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
            else:
                poly = [a] + ([ab] if ab >= 0 else []) + [b] + ([bc] if bc >= 0 else []) + [c] + ([ca] if ca >= 0 else [])
                k = 1 if ab >= 0 else (3 if bc >= 0 and ab < 0 and ca < 0 else 0)
                k = poly.index(next(v for v in (ab, bc, ca) if v >= 0)) if k >= len(poly) else poly.index(next(v for v in (ab, bc, ca) if v >= 0))
                poly = poly[k:] + poly[:k]
                new += [(poly[0], poly[i], poly[i + 1]) for i in range(1, len(poly) - 1)]
        tri = np.array(new)
    nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
    return [pos, nrm, tri, col, uv, uv2]


def _edges(meshes):
    """Freie Kanten (Fasen, Ränder, dünne Griffe) bekommen eigene Ecken mit UV2.y = 1: Dort platzt Lack ab und wird Metall blank."""
    fest = meshes.get("fest")
    if fest is None:
        return
    pos, nrm, tri, col, uv, uv2 = fest
    hit = np.zeros(len(tri), bool)
    ln = np.zeros((len(tri), 3))
    for k in range(3):
        a, b = tri[:, k], tri[:, (k + 1) % 3]
        dp, dn = pos[b] - pos[a], nrm[b] - nrm[a]
        ln[:, k] = np.linalg.norm(dp, axis=1)
        hit |= (np.einsum("ij,ij->i", nrm[a], nrm[b]) < 0.978) & (np.einsum("ij,ij->i", dp, dn) > 0)
    area = np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1)
    hit &= (area / np.maximum(ln.max(axis=1), 1e-9) < 0.016) & (uv2[tri[:, 0], 1] >= 0)
    uv2[:, 1] = 0.0
    if hit.any():
        old = np.unique(tri[hit])
        new = np.zeros(len(pos), int)
        new[old] = len(pos) + np.arange(len(old))
        tri = tri.copy()
        tri[hit] = new[tri[hit]]
        extra = uv2[old].copy()
        extra[:, 1] = 1.0
        parts = [np.concatenate([v, v[old]]) for v in (pos, nrm)] + [None] + [np.concatenate([v, v[old]]) for v in (col, uv)] + [np.concatenate([uv2, extra])]
        used = np.unique(tri)
        re = np.zeros(len(parts[0]), int)
        re[used] = np.arange(len(used))
        for k in (0, 1, 3, 4, 5):
            fest[k] = parts[k][used]
        fest[2] = re[tri]


def _occlude(p, meshes):
    """Verdeckung je Ecke mit 40 Strahlen; der Boden zählt mit, wenn das Modell darauf steht."""
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    fest = meshes.get("fest")
    if fest is None or p.ao <= 0:
        return
    v, f = fest[0], fest[2]
    ext = v.max(axis=0) - v.min(axis=0)
    reach = min(p.ao, float(ext.max()) * 0.6)
    if p.ground:
        lo, hi = v.min(axis=0) - 1, v.max(axis=0) + 1
        g = np.array([(lo[0], v[:, 1].min() - 0.0005, lo[2]), (hi[0], v[:, 1].min() - 0.0005, lo[2]), (hi[0], v[:, 1].min() - 0.0005, hi[2]), (lo[0], v[:, 1].min() - 0.0005, hi[2])])
        f = np.concatenate([f, np.array([(0, 1, 2), (0, 2, 3)]) + len(v)])
        v = np.concatenate([v, g])
    ray = RayMeshIntersector(trimesh.Trimesh(v, f, process=False))
    n = 40
    k = np.arange(n) + 0.5
    r, th = np.sqrt(k / n), math.pi * (1 + 5 ** 0.5) * k
    dirs = np.column_stack([r * np.cos(th), r * np.sin(th), np.sqrt(1 - r * r)])
    pos, nrm = fest[0], fest[1]
    up = np.where(np.abs(nrm[:, 1:2]) < 0.9, [[0, 1.0, 0]], [[1.0, 0, 0]])
    t = np.cross(up, nrm)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    b = np.cross(nrm, t)
    d = np.einsum("nk,vki->vni", dirs, np.stack([t, b, nrm], axis=1))
    o = np.repeat(pos + nrm * max(0.0008, reach * 0.004), n, axis=0)
    hit, idx, _ = ray.intersects_location(o, d.reshape(-1, 3), multiple_hits=False)
    occ = np.zeros(len(o))
    dist = np.linalg.norm(hit - o[idx], axis=1)
    occ[idx] = np.clip(1 - dist / reach, 0, 1) ** 0.7
    a = 1 - occ.reshape(-1, n).mean(axis=1)
    lit = fest[3][:, 3:4] > 0.01
    fest[3][:, :3] *= np.where(lit, 1.0, (0.36 + 0.64 * a[:, None]))


def _far(p, meshes):
    """Einfache ferne Stufe: Ecken in ein grobes Gitter gezogen, Farbe gemittelt, ohne Bilder und Glas-Kleinkram."""
    fest = meshes.get("fest")
    if fest is None or len(fest[2]) < 60:
        return None
    pos, nrm, tri, col, uv, uv2 = fest
    ext = pos.max(axis=0) - pos.min(axis=0)
    col = col.copy()
    layer = uv2[:, 0].astype(int) % 64
    pic = layer >= SURFACES
    if pic.any():
        pages = [np.asarray(q, float) / 255 for q in SHEET.pages]
        small = [np.asarray(Image.fromarray((q * 255).astype(np.uint8)).resize((64, 64), Image.BOX), float) / 255 for q in pages]
        ix = np.clip((uv[pic] * 64).astype(int), 0, 63)
        col[pic, :3] *= np.array([small[int(l) - SURFACES][y, x] for l, (x, y) in zip(layer[pic], ix)])
    size = max(float(ext.max()) / 9.0, 0.012)
    for _ in range(4):
        # Zelle nach Lage und grober Normale, damit Ober- und Vorderseite getrennt bleiben
        q = np.floor((pos - pos.min(axis=0)) / size + 0.5).astype(int)
        face = np.argmax(np.abs(nrm), axis=1) * 2 + (np.take_along_axis(nrm, np.argmax(np.abs(nrm), axis=1)[:, None], 1)[:, 0] > 0)
        key = np.column_stack([q, face, (uv2[:, 0].astype(int) // 128 % 2)])
        uq, inv = np.unique(key, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        t = inv[tri]
        ok = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
        t = t[ok]
        _, first = np.unique(np.sort(t, axis=1), axis=0, return_index=True)
        t = t[np.sort(first)]
        if len(t) <= max(60, len(tri) * 0.12):
            break
        size *= 1.5
    if len(t) < 4 or len(t) > len(tri) * 0.6:
        return None
    cnt = np.bincount(inv, minlength=len(uq))[:, None].astype(float)
    mean = lambda v: np.column_stack([np.bincount(inv, weights=v[:, k], minlength=len(uq)) for k in range(v.shape[1])]) / cnt
    pp, nn, cc = mean(pos), mean(nrm), mean(col)
    snap = {}
    for k, (cell, i) in enumerate(zip(map(tuple, uq[:, :3]), range(len(uq)))):    # gleiche Zelle, gleiche Lage: keine Löcher
        snap.setdefault(cell, []).append(i)
    for ids in snap.values():
        pp[ids] = pp[ids].mean(axis=0)
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
    g = np.cross(pp[t[:, 1]] - pp[t[:, 0]], pp[t[:, 2]] - pp[t[:, 0]])
    fl = np.einsum("ij,ij->i", g, nn[t].sum(axis=1)) < 0
    t[fl] = t[fl][:, [0, 2, 1]]
    used = np.unique(t)
    re = np.full(len(uq), -1)
    re[used] = np.arange(len(used))
    code = np.zeros(len(uq))
    code[inv] = uv2[:, 0].astype(int) // 64 % 4 * 64 + uv2[:, 0] % 1.0            # Feld 0, keine Spuren
    return [pp[used], nn[used], re[t], cc[used], np.zeros((len(used), 2)), np.column_stack([code[used], np.zeros(len(used))])]


def _rund(mat, pos, idx, nrm, col, uv, uv2):
    """Punkte (0,12 mm), Normalen und Bildlagen auf sinnvolle Stufen: sieht gleich aus, mehr Ecken fallen zusammen, git packt kleiner."""
    r = lambda a, n: np.round(np.asarray(a, np.float64) * n) / n
    return Primitive(mat, r(pos, 8192), idx, r(nrm, 64), np.clip(col, 0, 1), r(uv, 8192), uv2)


def finish(p):
    """Verdeckung und ferne Stufe eines Modells; gibt (Knoten, Angaben) zurück."""
    meshes = p.merged()
    if p.split and "fest" in meshes:
        meshes["fest"] = _split(meshes["fest"], p.split)
    _edges(meshes)
    _occlude(p, meshes)
    nodes = []
    far = _far(p, meshes)
    for name, group in ((p.name, meshes), (p.name + "~fern", {"fest": far} if far else {})):
        prims = [_rund(Material(m, (1, 1, 1, 1), blend=m == "glas"), v[0], v[2], v[1], v[3], v[4], v[5]) for m, v in sorted(group.items())]
        if prims:
            n = Node(name, prims)
            n.layered = True
            nodes.append(n)
    allp = np.concatenate([v[0] for v in meshes.values()])
    lo, hi = allp.min(axis=0), allp.max(axis=0)
    info = {"min": [round(float(v), 4) for v in lo], "max": [round(float(v), 4) for v in hi], "tris": int(sum(len(v[2]) for v in meshes.values())),
            "far": int(len(far[2])) if far else 0}
    if p.solids:
        info["solids"] = p.solids
    if p.ground:
        info["ground"] = 1
        base = allp[allp[:, 1] < lo[1] + max(0.02, 0.06 * (hi[1] - lo[1]))]
        info["foot"] = [round(float(v), 4) for v in (*base.min(axis=0)[[0, 2]], *base.max(axis=0)[[0, 2]])]
    if p.marks:
        info["marks"] = {k: [round(float(x), 4) for x in v] for k, v in p.marks.items()}
    return nodes, info


def _job(fn):
    p = fn() if callable(fn) else fn
    return [(q.name, *finish(q)) for q in (p if isinstance(p, (list, tuple)) else [p])]


def write_all(name, builders, sheet=None, only=None, out=OUT):
    """Schreibt assets/shops/<name>.glb, .json und .jpg. `builders`: Funktionen, die ein `Shop` (oder eine Liste davon) zurückgeben.
    Gerechnet wird auf allen Kernen, die Reihenfolge bleibt fest (gleiche Eingabe, gleiche Datei). `out`: anderer Ordner (Wohnung)."""
    import multiprocessing as mp
    use_sheet(sheet or Sheet(0))
    if sheet and sheet.items:
        sheet.pack()
    os.makedirs(out, exist_ok=True)
    rows = SHEET.save(os.path.join(out, f"{name}.jpg"))
    with mp.get_context("fork").Pool() as pool:
        done = [r for group in pool.map(_job, builders, chunksize=1) for r in group]
    nodes, info = [], {}
    for key, ns, i in done:
        if key in info:
            raise SystemExit(f"Modell doppelt: {key}")
        nodes += ns
        info[key] = i
    w = Writer()
    w.compact = True
    size = w.write(os.path.join(out, f"{name}.glb"), nodes)
    with open(os.path.join(out, f"{name}.json"), "w") as f:
        json.dump(info, f, indent=0, sort_keys=True)
    imp = os.path.join(out, f"{name}.glb.import")
    if not os.path.exists(imp):
        with open(imp, "w") as f:
            f.write("[remap]\n\nimporter=\"scene\"\ntype=\"PackedScene\"\n\n[params]\n\nnodes/root_type=\"\"\nnodes/root_name=\"\"\nmeshes/ensure_tangents=false\n"
                    "meshes/generate_lods=true\nmeshes/create_shadow_meshes=false\nmeshes/light_baking=0\nmeshes/force_disable_compression=true\nanimation/import=false\n")
    total = sum(i["tris"] for i in info.values())
    print(f"{name}: {len(info)} Modelle, {total} Dreiecke, {size / 1e6:.1f} MB, Sammelbild {COLS} x {rows} Felder")
    big = sorted(info.items(), key=lambda kv: -kv[1]["tris"])[:6]
    print("  größte: " + ", ".join(f"{k} {v['tris']}" for k, v in big))
    return info
