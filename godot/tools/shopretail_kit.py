"""Baukasten für build_shop_retail.py (Auftrag 64, docs/laeden-innen.md): `R` = `Shop` aus shopkit mit Abnutzung, dazu das Sammelbild.

Abnutzung: `worn` ist die Startstufe von `wear` aus shopkit (Kratzer, blanke Kanten im Shader), `grime` legt unregelmäßig dunklere Stellen in
die Eckenfarbe, fest aus dem Namen gewürfelt. Dazu vier eigene Flächen mit tiefen Spuren:
  „altlack“ (abgeplatzt, zerkratzt), „altblech“ (Pulverlack mit Kratzern und Rost), „altleder“ (rissig, blank gesessen), „kork“.
"""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import shopkit
from shopkit import CELL, MATS, SURFACES, Shop, Sheet, arc3, disc, mix, rot, rrect, seed, srgb, tile_noise, to_linear, to_srgb  # noqa: F401

TILES = ["altlack", "altblech", "altleder", "kork"]


# ------------------------------------------------------------------------------------------------ Flächen mit Spuren
def _pic(f):
    return np.round(np.clip(f, 0, 1) * 255).astype(np.uint8)


def _wrap_draw(d, fn):
    for ox in (-CELL, 0, CELL):
        for oy in (-CELL, 0, CELL):
            fn(d, ox, oy)


def _scratches(rng, n, long, width=1):
    im = Image.new("L", (CELL, CELL), 0)
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y, a = rng.uniform(0, CELL), rng.uniform(0, CELL), rng.normal(0, 0.5) + (math.pi / 2 if rng.random() < 0.25 else 0)
        ln = rng.uniform(0.2, 1) * long
        b = int(rng.uniform(60, 220))
        for ox in (-CELL, 0, CELL):
            for oy in (-CELL, 0, CELL):
                d.line((x + ox, y + oy, x + ox + math.cos(a) * ln, y + oy + math.sin(a) * ln), fill=b, width=width)
    return np.asarray(im, float)[..., None] / 255


def tile(name):
    rng = seed("fläche " + name)
    if name == "altlack":
        base = 0.93 + (tile_noise(CELL, (3, 60), rng, 4) - 0.5)[..., None] * 0.07
        n = tile_noise(CELL, 9, rng, 6) * 0.65 + tile_noise(CELL, 60, rng, 3) * 0.35
        t = np.quantile(n, 0.9955)
        chip = np.clip((n - t) * 60, 0, 1)[..., None]
        rim = np.clip(1 - np.abs(n - t) * 90, 0, 1)[..., None]
        wood = np.array([0.72, 0.56, 0.40]) * (0.85 + 0.3 * tile_noise(CELL, (6, 160), rng, 3))[..., None]
        f = base * (1 - 0.18 * rim)
        f = f * (1 - chip) + wood * chip
        f = f * (1 - 0.22 * _scratches(rng, 50, 90) * 0.6)
    elif name == "altblech":
        base = 0.92 + (tile_noise(CELL, 70, rng, 2) - 0.5)[..., None] * 0.05 + (tile_noise(CELL, 4, rng, 4) - 0.5)[..., None] * 0.10
        n = tile_noise(CELL, 16, rng, 6) * 0.6 + tile_noise(CELL, 70, rng, 3) * 0.4
        r = np.clip((n - np.quantile(n, 0.9985)) * 40, 0, 1)[..., None]
        halo = np.clip((n - np.quantile(n, 0.985)) * 14, 0, 1)[..., None]
        rust = np.array([0.56, 0.31, 0.16]) * (0.6 + 0.8 * tile_noise(CELL, 90, rng, 3))[..., None]
        f = base * (1 - 0.09 * halo * np.array([0.4, 0.8, 1.0]))
        f = f * (1 - r) + rust * r
        s = _scratches(rng, 90, 80)
        f = f * (1 - 0.18 * s)
    elif name == "altleder":
        g = np.abs(tile_noise(CELL, 40, rng, 3) - 0.5) * 2
        crack = np.clip(1 - g * 22, 0, 1)
        big = np.abs(tile_noise(CELL, 9, rng, 5) - 0.5) * 2
        deep = np.clip(1 - big * 26, 0, 1) * np.clip((tile_noise(CELL, 3, rng, 3) - 0.55) * 5, 0, 1)
        rub = tile_noise(CELL, 4, rng, 4)
        f = (0.80 + 0.24 * (rub - 0.3) + (tile_noise(CELL, 120, rng, 2) - 0.5) * 0.10 - 0.10 * crack)[..., None] * np.ones(3)
        f = f * (1 - deep[..., None]) + np.array([0.90, 0.76, 0.60]) * deep[..., None]
    else:                                                # Kork
        n = tile_noise(CELL, 90, rng, 2)
        m = tile_noise(CELL, 45, rng, 2)
        f = np.array([0.78, 0.57, 0.36]) * (0.86 + 0.34 * (n - 0.4))[..., None]
        f = np.where((m > 0.72)[..., None], f * 0.62, f)
        d = Image.new("L", (CELL, CELL), 0)
        dd = ImageDraw.Draw(d)
        for _ in range(160):
            x, y = rng.uniform(0, CELL, 2)
            dd.ellipse((x - 2, y - 2, x + 2, y + 2), fill=255)
        f = f * (1 - 0.7 * np.asarray(d, float)[..., None] / 255)
    return _pic(f)


class RetailSheet(Sheet):
    """Sammelbild dieser Session: Oberflächen, vier Flächen mit Spuren, dann die Bilder aus build_shop_retail_images.py."""

    def pack(self):
        first = len(TILES)
        pad = 4
        pages, shelves = [], []                          # Regalreihen: [Seite, y, Höhe, x]
        top = []
        for name, im in sorted(self.items.items(), key=lambda kv: (-kv[1].height, -kv[1].width, kv[0])):
            w, h = im.width + 2 * pad, im.height + 2 * pad
            for s in shelves:
                if h <= s[2] and s[3] + w <= CELL:
                    break
            else:
                for k, y in enumerate(top):
                    if y + h <= CELL:
                        break
                else:
                    k = len(top)
                    top.append(0)
                    pages.append(Image.new("RGB", (CELL, CELL), (128, 128, 128)))
                s = [k, top[k], h, 0]
                top[k] += h
                shelves.append(s)
            big = im.resize((w, h), Image.BILINEAR)      # Rand gegen Ausbluten
            big.paste(im, (pad, pad))
            pages[s[0]].paste(big, (s[3], s[1]))
            self.where[name] = (SURFACES + first + s[0], (s[3] + pad) / CELL, (s[1] + pad) / CELL, im.width / CELL, im.height / CELL)
            s[3] += w
        self.pages = [Image.fromarray(tile(t)) for t in TILES] + pages


for _i, (_n, _r, _s) in enumerate([("altlack", 0.42, 1.3), ("altblech", 0.5, 1.7), ("altleder", 0.68, 0.55), ("kork", 0.95, 0.6)]):
    MATS[_n] = (SURFACES + _i, _r, 0, _s, 0)


shopkit.NO_EDGE = shopkit.NO_EDGE + ("altleder", "kork")          # rundes Polster hat keine Kanten, die abplatzen; die Risse stecken im Bild
MATS["blatt"] = (0, 0.66, 0, 0.3, 0)


# ------------------------------------------------------------------------------------------------ Modell mit Abnutzung
def _noise(p, f, key):
    """Glattes Rauschen 0 bis 1 an Punkten (n, 3), `f` Wellen je Meter."""
    r = seed(key)
    out = np.zeros(len(p))
    for a in (1.0, 0.6, 0.35):
        for _ in range(3):
            v = r.normal(size=3)
            out += a * np.sin(p @ (v / np.linalg.norm(v)) * f * 6.28 / a + r.uniform(0, 6.28))
    return np.clip(0.5 + out / 7.5, 0, 1)


def dreh(x=0.0, y=0.0, z=0.0):
    """Drehung in Bogenmaß um x (neigen), y (gieren), z (rollen)."""
    return rot(math.degrees(y), math.degrees(x), math.degrees(z))


class R(Shop):
    def __init__(self, name, ground=True, split=0.0, ao=0.3, worn=0.35, grime=0.10):
        super().__init__(name, ground=ground, split=split, ao=ao)
        self.wear = worn
        self.grime = grime
        self.count = 0

    def add(self, mat, pos, nrm, tri, color, uv=None, layer=None):
        pos = np.asarray(pos, float).reshape(-1, 3)
        nrm = np.asarray(nrm, float).reshape(-1, 3)
        col = np.tile(srgb(color), (len(pos), 1)) if isinstance(color, str) or np.ndim(color) == 1 else np.asarray(color, float)
        if self.grime > 0 and mat not in ("glas", "bild", "licht"):
            g = _noise(pos @ self.turn.T + self.at, 0.9, self.name + "schmutz")
            col = np.clip(col * (1 + self.grime * (0.35 - g))[:, None] * np.array([1.0, 1.0 - 0.10 * self.grime, 1.0 - 0.25 * self.grime]), 0, 1)
        if uv is None and mat in TILES + ["altholz", "nussbaum", "eiche", "kiefer"]:      # jedes Teil aus einer anderen Stelle des Feldes
            k = seed(self.name + str(self.count)).random(2)
            self.count += 1
            uv = self._project(pos, nrm, MATS[mat][3], MATS[mat][4]) + k
        super().add(mat, pos, nrm, tri, col, uv=uv, layer=layer)

    def lathe(self, *a, at=None, turn=None, **kw):
        """Wie im Baukasten, dazu Lage und Drehung für dieses eine Teil."""
        keep = (np.array(self.at, float), np.array(self.turn, float))
        if at is not None or turn is not None:
            self.place(keep[0] + keep[1] @ np.asarray((0, 0, 0) if at is None else at, float), keep[1] if turn is None else keep[1] @ turn)
        super().lathe(*a, **kw)
        self.place(*keep)

    def b(self, mat, x, y, z, sx, sy, sz, color, bevel=0.004, n=1, **kw):
        """Quader über seine UNTERkante: Mitte x/z, unten y."""
        self.rbox(mat, (x, y + sy / 2, z), (sx, sy, sz), color, bevel=bevel, n=n, **kw)

    def quad(self, cell, pts, part=(0, 0, 1, 1), mat="bild", color=(1, 1, 1), nrm=None):
        """Viereck mit Bild (Ausschnitt `part` = u0, v0, u1, v1; v von oben). Punkte: links unten, rechts unten, rechts oben, links oben."""
        lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
        p = np.asarray(pts, float)
        a, b, c, d = part
        uv = [(u0 + uw * a, v0 + vh * d), (u0 + uw * c, v0 + vh * d), (u0 + uw * c, v0 + vh * b), (u0 + uw * a, v0 + vh * b)]
        n = np.cross(p[1] - p[0], p[3] - p[0])
        self.add(mat, p, [n] * 4 if nrm is None else nrm, [(0, 1, 2), (0, 2, 3)], color, uv=uv, layer=lay)

    def round_label(self, cell, r, z, seg=28, part=1.0):
        """Rundes Bild nach +z; `part` = Durchmesser des Ausschnitts im Bild."""
        lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
        a = [2 * math.pi * k / seg for k in range(seg)]
        pos = [(0, 0, z)] + [(r * math.sin(t), r * math.cos(t), z) for t in a]
        uv = [(u0 + uw / 2, v0 + vh / 2)] + [(u0 + uw * (0.5 + part * 0.5 * math.sin(t)), v0 + vh * (0.5 - part * 0.5 * math.cos(t))) for t in a]
        self.add("bild", pos, [(0, 0, 1)] * len(pos), [(0, k + 1, (k + 1) % seg + 1) for k in range(seg)], (1, 1, 1), uv=uv, layer=lay)

    def flat4(self, mat, pts, color):
        p = np.asarray(pts, float)
        self.add(mat, p, [np.cross(p[1] - p[0], p[3] - p[0])] * 4, [(0, 1, 2), (0, 2, 3)], color)

    def blade(self, base, tip, width, color, bend=0.0, fold=0.12, mat="blatt", rows=4, wide=0.4):
        """Blatt mit Mittelrippe, beidseitig, unten dunkler; `wide` = Stelle der größten Breite."""
        base, tip = np.asarray(base, float), np.asarray(tip, float)
        d = tip - base
        s = np.cross(d, (0, 1.0, 0))
        s = s / np.linalg.norm(s) if np.linalg.norm(s) > 1e-6 else np.array([1.0, 0, 0])
        up = np.cross(s, d)
        up /= max(np.linalg.norm(up), 1e-9)
        c = np.array(srgb(color))
        pos, col = [], []
        for i in range(rows):
            t = i / (rows - 1)
            w = max(math.sin(math.pi * t ** (math.log(0.5) / math.log(wide))) if 0 < t < 1 else 0.0, 0.10 if i == 0 else 0.0)
            m = base + d * t + np.array([0, -bend * t * t, 0])
            for k in (-1, 0, 1):
                pos.append(m + s * width * 0.5 * w * k + up * (fold * width * abs(k) * w))
                col.append(np.clip(c * (0.62 + 0.45 * t) * (0.84 if k == 0 else 1.0), 0, 1))
        tri = []
        for r in range(rows - 1):
            for k in range(2):
                a = r * 3 + k
                tri += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
        for sg in (1, -1):
            self.add(mat, np.array(pos) + up * sg * 0.0007, [up * sg + (0, 0.35, 0)] * len(pos), tri, np.array(col) * (1.0 if sg > 0 else 0.85))

    def legs4(self, mat, w, d, h, t, color, splay=0.0, sides=8, y0=0.0):
        """Vier runde Beine; `splay` = so weit stehen sie unten nach außen."""
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.tube(mat, [(sx * (w / 2 + splay), y0, sz * (d / 2 + splay)), (sx * w / 2, h, sz * d / 2)], [t * 0.85, t], color, sides=sides)


_occlude = shopkit._occlude


def _occlude_ohne_bilder(p, meshes):
    """Bilder (vier Ecken, oft in einem Rahmen) würden als Ganzes dunkel: Sie behalten ihre Farbe."""
    fest = meshes.get("fest")
    if fest is None:
        return
    before = fest[3].copy()
    _occlude(p, meshes)
    pic = (fest[5][:, 0].astype(int) & 63) >= SURFACES + len(TILES) - 1       # ab „kork“
    fest[3][pic] = before[pic] * (0.96, 0.96, 0.96, 1.0)


shopkit._occlude = _occlude_ohne_bilder


def make_sheet():
    """Das gepackte Sammelbild; die Bilder zu malen dauert rund 20 s, deshalb liegt es bis zur nächsten Änderung im Zwischenspeicher."""
    import hashlib
    import importlib
    import os
    import pickle
    here = os.path.dirname(os.path.abspath(__file__))
    parts = ["build_shop_retail_images.py"] + sorted(f for f in os.listdir(here) if f.startswith("shopretail_bilder_") and f.endswith(".py"))
    key = hashlib.sha1(b"".join(open(os.path.join(here, f), "rb").read() for f in ["shop_art.py", "shopretail_kit.py", "shopkit.py"] + parts)).hexdigest()
    path = f"/tmp/handel_{key}.pickle"
    if os.path.exists(path):
        with open(path, "rb") as f:
            return pickle.load(f)
    import build_shop_retail_images as img
    fns = list(img.ALL)
    for f in parts[1:]:                                  # weitere Bilder je Räumegruppe: shopretail_bilder_*.py mit eigener Liste ALL, malen mit img.put
        fns += importlib.import_module(f[:-3]).ALL
    for fn in fns:
        fn()
    s = RetailSheet()
    for k, im in img.ITEMS.items():
        s.put(k, im)
    s.pack()
    with open(path, "wb") as f:
        pickle.dump(s, f)
    return s
