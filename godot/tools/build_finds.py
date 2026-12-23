"""Kleinleben (Auftrag 56, System `finds`): Modelle und Texturbogen für Straßendreck und Fundsachen.

    python3 godot/tools/build_finds.py

Schreibt assets/finds/finds.glb (je Ding ein Knoten, ein Material, eine Fläche ohne gemeinsame Ecken) und assets/finds/atlas.png
(2048 × 2048, sRGB mit Alpha). Alles aus Grundformen und gezeichnet, fester Zufall, keine fremden Dateien. Beschriftungen,
Plakate, Aufkleber und Schriftzüge sind erfunden und unpolitisch; die Scheine sind stilisiert (Farbe und Zahl, keine echten).

Ecken-Farbe: RGB (linear) mal Bild, Alpha = Glanz (0 matt, 1 Plastik). Ursprung = Bodenmitte, y nach oben. Dinge für Wände
liegen in der Ebene z = 0 und schauen nach +z.
"""
from __future__ import annotations

import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

from glb import Material, Node, Primitive, Writer, srgb_to_linear

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "finds")
SIZE = 2048
C = 128                      # Kantenlänge einer Zelle im Bogen (16 × 16 Zellen)

# Name -> (Spalte, Zeile, Breite, Höhe) in Zellen
CELLS = {
    "grime": (0, 0, 2, 2), "news": (2, 0, 2, 2), "pizza_top": (4, 0, 2, 2), "pizza_in": (6, 0, 2, 2), "card": (8, 0, 2, 2),
    "yellow": (10, 0, 2, 2), "film": (12, 0, 2, 2), "quilt": (14, 0, 2, 2),
    "chalk_hop": (0, 2, 4, 2), "chalk_sun": (4, 2, 2, 2), "chalk_cat": (6, 2, 2, 2), "wire": (8, 2, 2, 2), "sofa": (10, 2, 2, 2),
    "note_free": (12, 2, 2, 1), "note_works": (12, 3, 2, 1), "books": (14, 2, 2, 2),
    "can0": (0, 11, 1, 1), "can1": (1, 11, 1, 1), "can2": (2, 11, 1, 1), "can3": (3, 11, 1, 1), "cup": (4, 11, 1, 1),
    "pack": (5, 11, 1, 1), "napkin": (6, 11, 1, 1), "receipt": (7, 11, 1, 1), "flyer0": (8, 11, 1, 1), "flyer1": (9, 11, 1, 1),
    "flyer2": (10, 11, 1, 1), "beer": (11, 11, 1, 1), "stripe": (12, 11, 1, 1), "ticket": (13, 11, 1, 1), "foil": (14, 11, 1, 1),
    "valve": (15, 11, 1, 1),
    "leaves0": (0, 12, 2, 2), "leaves1": (2, 12, 2, 2), "leaves2": (4, 12, 2, 2), "gum": (6, 12, 2, 2), "stain0": (8, 12, 2, 2),
    "stain1": (10, 12, 2, 2), "confetti": (12, 12, 2, 2), "shadow": (14, 12, 2, 2),
    "eur5": (0, 14, 2, 1), "eur10": (2, 14, 2, 1), "eur20": (4, 14, 2, 1), "eur50": (6, 14, 2, 1), "coin_ct": (8, 14, 1, 1),
    "coin_gold": (9, 14, 1, 1), "coin_eur": (10, 14, 1, 1), "wallet": (11, 14, 1, 1), "idcard": (12, 14, 1, 1), "glint": (14, 14, 2, 2),
    "smear": (0, 15, 4, 1), "wallsmear": (4, 15, 4, 1), "caps": (8, 15, 1, 1), "shards": (9, 15, 1, 1), "crumbs": (10, 15, 2, 1),
    "chalkboard": (13, 14, 1, 2), "plate": (12, 15, 1, 1),
}
for i in range(8):
    CELLS["tag%d" % i] = ((i % 4) * 4, 4 + (i // 4) * 2, 4, 2)
    CELLS["poster%d" % i] = (i * 2, 8, 2, 2)
for i in range(16):
    CELLS["sticker%d" % i] = (i, 10, 1, 1)

FONT = "/usr/share/fonts/truetype/"


def font(size, name="dejavu/DejaVuSans-Bold.ttf"):
    return ImageFont.truetype(FONT + name, size)


# ---------------------------------------------------------------------------------------------------- Texturbogen

def noise(w, h, step, seed):
    r = np.random.default_rng(seed)
    a = r.random((max(2, h // step + 2), max(2, w // step + 2)))
    im = Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255.0


def shade(base, w, h, seed, amount=0.12, steps=(48, 16, 5)):
    n = sum(noise(w, h, s, seed + s) for s in steps) / len(steps)
    c = np.asarray(base, np.float32)[None, None, :] * (1.0 + (n[..., None] - 0.5) * 2.0 * amount)
    out = np.concatenate([np.clip(c, 0, 255), np.full((h, w, 1), 255.0)], axis=2)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def crumple(base, w, h, seed, amount=0.35, facets=60):
    """Knitterfolie: Voronoi-Facetten mit eigener Helligkeit und hellen Kanten."""
    r = np.random.default_rng(seed)
    pts = r.random((facets, 2)) * [w, h]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.stack([np.hypot(xx - p[0] + 6 * np.sin(yy / 11 + p[1]), yy - p[1]) for p in pts])
    o = np.sort(d, axis=0)
    k = np.argmin(d, axis=0)
    lum = 1.0 + (r.random(facets)[k] - 0.5) * 2 * amount
    lum += np.clip(1.0 - (o[1] - o[0]) / 3.0, 0, 1) * amount * 0.9
    c = np.clip(np.asarray(base, np.float32)[None, None, :] * lum[..., None], 0, 255)
    return Image.fromarray(np.concatenate([c, np.full((h, w, 1), 255.0)], axis=2).astype(np.uint8), "RGBA")


def lines(d, x0, y0, x1, y1, n, col, rnd, w=2):
    for i in range(n):
        y = y0 + (y1 - y0) * i / max(1, n - 1)
        d.line([(x0, y), (x0 + (x1 - x0) * (0.6 + 0.4 * rnd.random()), y)], fill=col, width=w)


def centered(d, cx, y, text, f, fill, **kw):
    b = d.textbbox((0, 0), text, font=f, **kw)
    d.text((cx - (b[2] - b[0]) / 2 - b[0], y), text, font=f, fill=fill, **kw)


def fit(text, width, start, name="dejavu/DejaVuSans-Bold.ttf"):
    s = start
    while s > 8 and font(s, name).getlength(text) > width:
        s -= 2
    return font(s, name)


def torn(im, rnd, amount=9, chew=3):
    """Unregelmäßiger Rand und herausgerissene Ecken."""
    w, h = im.size
    m = Image.new("L", (w, h), 255)
    d = ImageDraw.Draw(m)
    for side in range(4):
        pts = []
        n = 26
        for i in range(n + 1):
            t = i / n
            e = rnd.random() * amount * (2.2 if rnd.random() < 0.12 else 1.0)
            pts.append([(t * w, e), (w - e, t * h), (t * w, h - e), (e, t * h)][side])
        corner = [[(w, -9), (-9, -9)], [(w + 9, h), (w + 9, 0)], [(w, h + 9), (0, h + 9)], [(-9, h), (-9, 0)]][side]
        d.polygon(pts + corner, fill=0)
    for _ in range(chew):
        cx, cy = rnd.choice([(0, 0), (w, 0), (0, h), (w, h)])
        s = rnd.uniform(0.1, 0.3) * w
        d.polygon([(cx, cy), (cx + (s if cx == 0 else -s), cy), (cx + (s * .3 if cx == 0 else -s * .3), cy + (s * .5 if cy == 0 else -s * .5)),
                   (cx, cy + (s if cy == 0 else -s))], fill=0)
    im.putalpha(ImageChops.multiply(im.getchannel("A"), m))
    return im


def draw_tag(i, w, h, rnd):
    """Vier runde Schriftzüge mit Fläche und Umriss, vier dünne Kürzel aus einem Strich."""
    words = ["KNOLLE", "MÖÖN", "RHING", "ZOFF", "Tschö", "Kappes", "süd ist oben", "Halver 7"]
    fills = [(228, 120, 40), (70, 160, 190), (205, 70, 120), (150, 190, 70)]
    edges = [(30, 26, 30), (22, 30, 60), (250, 240, 220), (30, 40, 26)]
    im = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
    if i < 4:
        # Buchstaben einzeln gekippt, Vorschub nach ihrer Breite (leicht überlappend), dann auf die Zelle eingepasst
        word, f = words[i], font(int(h * 1.25), "freefont/FreeSansBold.ttf")
        wide = Image.new("RGBA", (w * 6, h * 2), (0, 0, 0, 0))
        x = h
        for ch in word:
            cw = f.getlength(ch)
            g = Image.new("RGBA", (h * 3, h * 2), (0, 0, 0, 0))
            gd = ImageDraw.Draw(g)
            tx = h * 1.5 - cw / 2
            gd.text((tx, h * .28), ch, font=f, fill=fills[i] + (255,), stroke_width=22, stroke_fill=edges[i] + (255,))
            gd.text((tx, h * .28), ch, font=f, fill=fills[i] + (255,), stroke_width=6, stroke_fill=fills[i] + (255,))
            gd.line([(tx + cw * .22, h * .74), (tx + cw * .3, h * .56)], fill=(255, 255, 255, 210), width=9)
            g = g.rotate(rnd.uniform(-10, 10), resample=Image.BICUBIC)
            wide.alpha_composite(g, (int(x - h * 1.5 + cw / 2), int(rnd.uniform(0, 34))))
            x += cw + 14
        wide = wide.crop(wide.getbbox())
        k = min((w * 2 - 40) / wide.width, h * 1.55 / wide.height)
        wide = wide.resize((int(wide.width * k), int(wide.height * k)), Image.LANCZOS)
        im.alpha_composite(wide, ((w * 2 - wide.width) // 2, int(h * .16)))
        d = ImageDraw.Draw(im)
        for _ in range(7):
            px = rnd.uniform(.1, .9) * w * 2
            py = rnd.uniform(.6, .75) * h * 2
            d.line([(px, py), (px, py + rnd.uniform(20, 90))], fill=edges[i] + (230,), width=6)
    else:
        col = [(20, 20, 24), (40, 60, 150), (150, 30, 40), (235, 235, 230)][i - 4]
        f = fit(words[i], w * 1.6, 260, "liberation/LiberationSerif-BoldItalic.ttf")
        g = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
        gd = ImageDraw.Draw(g)
        gd.text((w * .16, h * .45), words[i], font=f, fill=col + (235,), stroke_width=5, stroke_fill=col + (235,))
        yb = h * 1.45
        gd.line([(w * .1, yb), (w * .9, yb - 24), (w * 1.75, yb + 12), (w * 1.5, yb + 40)], fill=col + (235,), width=12, joint="curve")
        # Welle: der Schriftzug schwingt, damit er nach Hand aussieht
        a = np.asarray(g).copy()
        out = np.zeros_like(a)
        for x in range(a.shape[1]):
            out[:, x] = np.roll(a[:, x], int(16 * math.sin(x / 70.0) + 9 * math.sin(x / 23.0)), axis=0)
        im = Image.fromarray(out, "RGBA").rotate(5, resample=Image.BICUBIC)
    im = im.resize((w, h), Image.LANCZOS)
    a = np.asarray(im).copy()
    a[..., 3] = (a[..., 3] * np.clip(0.62 + 0.6 * noise(w, h, 7, 40 + i), 0, 1)).astype(np.uint8)   # auf rauem Putz gesprüht
    return Image.fromarray(a, "RGBA")


def draw_poster(i, w, h, rnd):
    specs = [
        ((232, 196, 60), (40, 30, 30), "TRÖDEL", "Samstag 9 bis 16 Uhr", "auf dem Schulhof"),
        ((38, 40, 58), (240, 120, 90), "KELLER", "KONZERT · Fr 21 Uhr", "Eintritt: was du magst"),
        ((244, 242, 234), (30, 30, 34), "KATZE WEG", "grau, heißt Pitter", "bitte im Hof schauen"),
        ((246, 246, 240), (40, 60, 140), "ZIMMER", "GESUCHT · 2 Leute, 1 Kaktus", "Zettel abreißen"),
        ((190, 60, 60), (250, 236, 210), "FLOHZIRKUS", "Theater im Hinterhof", "Do bis So · 20 Uhr"),
        ((86, 150, 130), (246, 240, 220), "PLATTEN", "BÖRSE · Vinyl & Kaffee", "Sonntag ab 11"),
        ((240, 168, 176), (70, 30, 60), "TANZTEE", "mit Kapelle", "jeden Mittwoch"),
        ((60, 90, 150), (248, 214, 90), "VEEDELSFEST", "Musik, Kuchen, Hüpfburg", "ganze Straße"),
    ]
    bg, fg, title, l1, l2 = specs[i]
    im = shade(bg, w, h, 300 + i, 0.09)
    d = ImageDraw.Draw(im)
    centered(d, w / 2, h * .07, title, fit(title, w * .86, 64), fg)
    low = .08 if i == 3 else 0.0            # Platz für die Abreißzettel
    centered(d, w / 2, h * (.72 - low), l1, fit(l1, w * .84, 26), fg)
    centered(d, w / 2, h * (.82 - low), l2, fit(l2, w * .8, 22, "dejavu/DejaVuSans.ttf"), fg)
    cx, cy, r = w / 2, h * .48, w * .2
    if i == 2:
        d.ellipse([cx - r, cy - r * .7, cx + r, cy + r], fill=(120, 120, 126))
        for s in (-1, 1):
            d.polygon([(cx + s * r * .9, cy - r * .2), (cx + s * r * .75, cy - r * 1.25), (cx + s * r * .15, cy - r * .6)], fill=(120, 120, 126))
            d.ellipse([cx + s * r * .4 - 7, cy - 6, cx + s * r * .4 + 7, cy + 8], fill=(230, 210, 90))
        d.polygon([(cx - 6, cy + 18), (cx + 6, cy + 18), (cx, cy + 26)], fill=(220, 140, 150))
    elif i == 3:
        for k in range(9):
            x = w * (.06 + k * .1)
            d.line([(x, h * .88), (x, h)], fill=fg, width=2)
        lines(d, w * .15, h * .32, w * .85, h * .58, 6, fg, rnd, 3)
    elif i == 5:
        for q, col in ((1.0, (28, 28, 30)), (.38, (220, 90, 60)), (.07, bg)):
            d.ellipse([cx - r * 1.15 * q, cy - r * 1.15 * q, cx + r * 1.15 * q, cy + r * 1.15 * q], fill=col)
    elif i in (1, 6):
        for k in range(5):
            x = w * (.22 + k * .14)
            d.line([(x, cy + 30), (x, cy - 40 - 14 * math.sin(k * 2))], fill=fg, width=7)
            d.ellipse([x - 20, cy + 18, x + 3, cy + 38], fill=fg)
    else:
        for k in range(10):
            a = k * math.tau / 10
            d.polygon([(cx, cy), (cx + math.cos(a) * r * 1.3, cy + math.sin(a) * r * 1.3), (cx + math.cos(a + .3) * r * 1.3, cy + math.sin(a + .3) * r * 1.3)],
                      fill=fg if k % 2 else tuple(int(v * .7) for v in bg))
    # Knicke und Regenspuren
    ov = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    for _ in range(5):
        x = rnd.uniform(0, w)
        od.line([(x, 0), (x + rnd.uniform(-30, 30), h)], fill=(255, 255, 255, 34) if rnd.random() < .5 else (60, 50, 40, 40), width=rnd.randint(2, 9))
    im.alpha_composite(ov)
    return torn(im, rnd, 8, 1 if i % 2 else 2)


def draw_sticker(i, w, h, rnd):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cols = [(230, 70, 60), (250, 210, 60), (60, 130, 200), (40, 40, 44), (245, 244, 238), (90, 170, 100), (240, 140, 170), (120, 80, 170)]
    bg = cols[i % 8]
    fg = (250, 248, 240) if sum(bg) < 480 else (34, 32, 38)
    texts = ["JECK", "KAFFEE", "RAD!", "MOIN?", "nix", "PLATTE", "LAUT", "SÜD", "HÄ?", "VINYL", "KÖBES", "BUDE", "TANZ", "VEEDEL", "1. FC\nKELLER", "OMA\nROCKT"]
    t = texts[i]
    if i % 3 == 0:
        d.ellipse([8, 8, w - 8, h - 8], fill=(245, 244, 238))
        d.ellipse([14, 14, w - 14, h - 14], fill=bg)
    elif i % 3 == 1:
        d.rounded_rectangle([4, 26, w - 4, h - 26], 10, fill=(245, 244, 238))
        d.rounded_rectangle([9, 31, w - 9, h - 31], 8, fill=bg)
    else:
        d.rounded_rectangle([14, 8, w - 14, h - 8], 6, fill=bg)
    if "\n" in t:
        a, b = t.split("\n")
        centered(d, w / 2, h * .28, a, fit(a, w * .6, 30), fg)
        centered(d, w / 2, h * .52, b, fit(b, w * .6, 30), fg)
    else:
        f = fit(t, w * .66, 40)
        centered(d, w / 2, h / 2 - f.size * .62, t, f, fg)
    if rnd.random() < .5:                         # halb abgekratzt
        m = Image.fromarray((np.clip((noise(w, h, 18, 500 + i) - .3) * 9, 0, 1) * 255).astype(np.uint8))
        im.putalpha(ImageChops.multiply(im.getchannel("A"), m))
    a = np.asarray(im).astype(np.float32)
    a[..., :3] *= (0.78 + 0.25 * noise(w, h, 9, 700 + i))[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def draw_leaves(i, w, h, rnd):
    im = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
    pal = [(150, 96, 40), (120, 74, 34), (176, 126, 48), (96, 66, 36), (110, 100, 44), (160, 80, 36)]
    for _ in range([26, 17, 11][i]):
        s = rnd.uniform(34, 62)
        g = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
        d = ImageDraw.Draw(g)
        col = tuple(int(c * rnd.uniform(.75, 1.15)) for c in rnd.choice(pal)) + (255,)
        if rnd.random() < .5:                     # Platane: fünf Zacken
            pts = []
            for k in range(10):
                a = -math.pi / 2 + k * math.pi / 5
                rr = s * (1.0 if k % 2 == 0 else .52)
                pts.append((80 + math.cos(a) * rr, 80 + math.sin(a) * rr))
            d.polygon(pts, fill=col)
        else:
            d.polygon([(80, 80 - s), (80 + s * .42, 80 - s * .1), (80 + s * .28, 80 + s * .55), (80, 80 + s), (80 - s * .28, 80 + s * .55), (80 - s * .42, 80 - s * .1)], fill=col)
        d.line([(80, 80 - s * .8), (80, 80 + s * 1.1)], fill=tuple(int(c * .7) for c in col[:3]) + (255,), width=4)
        g = g.rotate(rnd.uniform(0, 360), resample=Image.BICUBIC)
        # dichter in der Mitte
        ang, rad = rnd.uniform(0, math.tau), min(rnd.random(), rnd.random() + .15) * w * .82
        im.alpha_composite(g, (int(max(0, min(w * 2 - 160, w - 80 + math.cos(ang) * rad))), int(max(0, min(h * 2 - 160, h - 80 + math.sin(ang) * rad)))))
    return im.resize((w, h), Image.LANCZOS)


def blot(w, h, seed, col, alpha, soft=0.25, stretch=1.0):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.hypot((xx / w - .5) * 2 * stretch, (yy / h - .5) * 2)
    n = noise(w, h, 40, seed) * .6 + noise(w, h, 14, seed + 1) * .3 + noise(w, h, 5, seed + 2) * .15
    a = np.clip((0.95 - r - (n - .3) * .9) / soft, 0, 1) * alpha * (0.6 + .5 * noise(w, h, 10, seed + 3))
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = col
    out[..., 3] = np.clip(a * 255, 0, 255)
    return Image.fromarray(out, "RGBA")


def chalk(w, h, seed, fn):
    im = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
    fn(ImageDraw.Draw(im), w * 2, h * 2)
    im = im.resize((w, h), Image.LANCZOS)
    a = np.asarray(im).copy()
    a[..., 3] = (a[..., 3] * np.clip((noise(w, h, 3, seed) - .25) * 2.0, 0, 1) * .85).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def build_atlas():
    atlas = Image.new("RGBA", (SIZE, SIZE), (128, 124, 118, 0))
    rnd = random.Random(56)

    def put(name, im):
        c, r, w, h = CELLS[name]
        # Zellen, die ganz deckend sind, bekommen keinen Rand; die anderen haben ohnehin durchsichtige Ränder
        atlas.paste(im.resize((w * C, h * C), Image.LANCZOS) if im.size != (w * C, h * C) else im, (c * C, r * C))

    D = 2 * C
    put("grime", shade((236, 234, 230), D, D, 1, 0.07, (60, 20, 6)))
    # Zeitung
    im = shade((222, 218, 206), D, D, 2, 0.05)
    d = ImageDraw.Draw(im)
    centered(d, D / 2, 10, "VEEDELSBLATT", fit("VEEDELSBLATT", D * .88, 40, "liberation/LiberationSerif-Bold.ttf"), (30, 30, 32))
    d.line([(12, 52), (D - 12, 52)], fill=(40, 40, 40), width=2)
    d.text((14, 58), "Bahn kommt später", font=font(20, "liberation/LiberationSerif-Bold.ttf"), fill=(30, 30, 32))
    d.rectangle([14, 90, 120, 166], fill=(130, 130, 128))
    d.polygon([(14, 166), (60, 110), (90, 140), (120, 120), (120, 166)], fill=(84, 84, 84))
    for x0, x1, y0 in ((132, 184, 92), (194, 244, 92), (14, 62, 178), (72, 120, 178), (132, 184, 178), (194, 244, 178)):
        lines(d, x0, y0, x1, y0 + 62, 10, (110, 108, 104), rnd, 3)
    put("news", im)
    # Pizzakarton: Deckel und Boden innen
    im = shade((214, 186, 142), D, D, 3, 0.06)
    d = ImageDraw.Draw(im)
    d.ellipse([48, 48, D - 48, D - 48], outline=(178, 44, 36), width=7)
    centered(d, D / 2, 88, "PIZZA", font(46), (178, 44, 36))
    centered(d, D / 2, 144, "heiß & fettig", font(18, "dejavu/DejaVuSans.ttf"), (60, 110, 60))
    put("pizza_top", im)
    im = shade((200, 168, 122), D, D, 4, 0.08)
    im.alpha_composite(blot(D, D, 44, (120, 70, 30), .7, .4))
    d = ImageDraw.Draw(im)
    for a0 in (20, 140, 250):
        d.arc([44, 44, D - 44, D - 44], a0, a0 + rnd.randint(24, 60), fill=(150, 92, 40), width=16)
    d.ellipse([110, 120, 132, 140], fill=(170, 40, 30))
    put("pizza_in", im)
    im = shade((176, 136, 92), D, D, 5, 0.07)
    d = ImageDraw.Draw(im)
    for x in range(0, D, 6):
        d.line([(x, 0), (x, D)], fill=(150, 114, 74, 40), width=1)
    d.rectangle([D * .42, 0, D * .58, D], fill=(196, 160, 112, 255))        # Klebeband
    d.text((14, D - 62), "HIER OBEN", font=font(20), fill=(70, 50, 36))
    put("card", im)
    # Gelber Sack: durchscheinende bunte Verpackungen
    im = crumple((226, 196, 60), D, D, 6, .2, 70)
    ov = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for _ in range(34):
        x, y, s = rnd.uniform(0, D), rnd.uniform(0, D), rnd.uniform(12, 40)
        col = rnd.choice([(240, 240, 236), (190, 60, 50), (60, 110, 160), (90, 140, 70), (120, 90, 60), (230, 150, 60)])
        a = rnd.uniform(0, 3)
        d.polygon([(x + math.cos(a + k) * s, y + math.sin(a + k) * s * .7) for k in (0, 1.4, 3.1, 4.6)], fill=col + (92,))
    im.alpha_composite(ov.filter(ImageFilter.GaussianBlur(2.5)))
    put("yellow", im)
    put("film", crumple((214, 214, 216), D, D, 7, .42, 90))
    im = shade((206, 202, 192), D, D, 8, 0.05)
    d = ImageDraw.Draw(im)
    for k in range(-8, 16):
        d.line([(k * 32, 0), (k * 32 + D, D)], fill=(176, 172, 164), width=3)
        d.line([(k * 32 + D, 0), (k * 32, D)], fill=(176, 172, 164), width=3)
    im.alpha_composite(blot(D, D, 81, (140, 110, 60), .5, .5))
    put("quilt", im)

    # Kreide
    def hop(d, w, h):
        cols = [(240, 240, 236), (240, 170, 190), (170, 210, 240), (244, 226, 140)]
        boxes = [(0, 1), (1, 1), (2, 0.5), (2, 1.5), (3, 1), (4, 0.5), (4, 1.5), (5, 1)]
        bw, bh = w * .15, h * .3
        for k, (x, y) in enumerate(boxes):
            x0, y0 = w * .04 + x * bw, h * .05 + y * bh
            c = cols[k % 4] + (255,)
            d.line([(x0, y0), (x0 + bw, y0 + 4), (x0 + bw - 4, y0 + bh), (x0 + 3, y0 + bh - 5), (x0, y0)], fill=c, width=11)
            d.text((x0 + bw * .32, y0 + bh * .18), str(k + 1), font=font(int(bh * .5), "dejavu/DejaVuSans.ttf"), fill=c)
        d.arc([w * .92, h * .3, w * 1.06, h * .7], 90, 270, fill=cols[1] + (255,), width=11)

    def sun(d, w, h):
        y = (250, 220, 90, 255)
        d.ellipse([w * .3, h * .3, w * .7, h * .7], outline=y, width=14)
        for k in range(11):
            a = k * math.tau / 11
            d.line([(w * (.5 + .25 * math.cos(a)), h * (.5 + .25 * math.sin(a))), (w * (.5 + .42 * math.cos(a)), h * (.5 + .42 * math.sin(a)))], fill=y, width=13)
        d.arc([w * .4, h * .42, w * .6, h * .62], 20, 160, fill=(240, 130, 140, 255), width=12)
        for s in (.44, .56):
            d.ellipse([w * s - 10, h * .44, w * s + 10, h * .44 + 20], fill=(240, 240, 240, 255))

    def cat(d, w, h):
        c = (240, 160, 200, 255)
        d.ellipse([w * .2, h * .3, w * .56, h * .62], outline=c, width=13)
        d.line([(w * .24, h * .36), (w * .22, h * .16), (w * .36, h * .3)], fill=c, width=13)
        d.line([(w * .42, h * .3), (w * .54, h * .16), (w * .53, h * .38)], fill=c, width=13)
        d.arc([w * .3, h * .5, w * .86, h * .95], 180, 360, fill=(170, 220, 170, 255), width=13)
        d.line([(w * .3, h * .74), (w * .32, h * .9), (w * .84, h * .9), (w * .85, h * .72), (w * .95, h * .5)], fill=(170, 220, 170, 255), width=13)
        d.text((w * .12, h * .02), "FÜR MIA", font=font(int(h * .1)), fill=(240, 240, 240, 255))

    put("chalk_hop", chalk(4 * C, 2 * C, 90, hop))
    put("chalk_sun", chalk(D, D, 91, sun))
    put("chalk_cat", chalk(D, D, 92, cat))
    # Gitter für den Einkaufswagen
    im = Image.new("RGBA", (D, D), (190, 194, 198, 0))
    d = ImageDraw.Draw(im)
    for k in range(0, D + 1, 32):
        d.line([(k, 0), (k, D)], fill=(196, 200, 204, 255), width=7)
    for k in range(0, D + 1, 85):
        d.line([(0, k), (D, k)], fill=(210, 214, 218, 255), width=9)
    put("wire", im)
    im = shade((120, 78, 66), D, D, 9, 0.16, (40, 8, 3))
    d = ImageDraw.Draw(im)
    for k in range(0, D, 16):
        d.line([(k, 0), (k, D)], fill=(96, 60, 52, 160), width=2)
    im.alpha_composite(blot(D, D, 95, (60, 40, 30), .6, .4))
    put("sofa", im)
    for name, a, b in (("note_free", "ZU VER-", "SCHENKEN!"), ("note_works", "geht noch,", "nimm mit :)")):
        im = shade((244, 242, 232), D, C, 10, 0.04)
        d = ImageDraw.Draw(im)
        f = fit(b, D * .84, 44, "liberation/LiberationSans-BoldItalic.ttf")
        for y, t in ((14, a), (66, b)):
            centered(d, D / 2, y, t, f, (30, 40, 120) if name == "note_free" else (150, 30, 40), stroke_width=1)
        put(name, im)
    im = shade((60, 50, 46), D, D, 11, 0.1)
    d = ImageDraw.Draw(im)
    x = 4
    while x < D - 12:
        w = rnd.randint(16, 38)
        col = rnd.choice([(150, 50, 44), (60, 90, 120), (200, 180, 130), (80, 110, 70), (220, 214, 200), (190, 120, 50), (70, 60, 90)])
        top = rnd.randint(8, 60)
        d.rectangle([x, top, x + w - 3, D], fill=col)
        d.rectangle([x + 4, top + 24, x + w - 8, top + 34], fill=tuple(min(255, c + 60) for c in col))
        x += w
    put("books", im)

    for i in range(8):
        put("tag%d" % i, draw_tag(i, 4 * C, 2 * C, rnd))
        put("poster%d" % i, draw_poster(i, D, D, rnd))
    for i in range(16):
        put("sticker%d" % i, draw_sticker(i, C, C, rnd))

    # Kreidetafel vor der Kneipe und Klebeschild (Container, Leihrad, Roller)
    im = shade((36, 40, 38), C, D, 71, 0.12)
    d = ImageDraw.Draw(im)
    d.rectangle([3, 3, C - 4, D - 4], outline=(120, 84, 52), width=7)
    for y, t, col, size in ((22, "HÜCK", (240, 236, 224), 30), (62, "Halver Hahn", (246, 214, 120), 18), (90, "Himmel un Ääd", (240, 236, 224), 16), (116, "Rievkooche", (240, 236, 224), 18),
                            (150, "Kölsch", (246, 214, 120), 28), (186, "vum Faass", (240, 236, 224), 18)):
        centered(d, C / 2, y, t, fit(t, C * .8, size, "liberation/LiberationSans-BoldItalic.ttf"), col)
    d.arc([30, 210, 98, 236], 200, 340, fill=(240, 150, 130), width=3)
    put("chalkboard", im)
    im = shade((232, 230, 222), C, C, 72, 0.05)
    d = ImageDraw.Draw(im)
    d.rectangle([8, 12, C - 9, 46], fill=(40, 90, 170))
    centered(d, C / 2, 18, "RESTMÜLL", fit("RESTMÜLL", C * .76, 22), (250, 250, 250))
    lines(d, 14, 58, C - 14, C - 18, 5, (70, 70, 76), rnd, 3)
    put("plate", im)

    # Kleine deckende Bilder
    for i, (bg, fg, t) in enumerate([((186, 40, 38), (244, 240, 230), "KOLA"), ((40, 84, 150), (230, 230, 236), "WACH"), ((44, 120, 70), (240, 240, 220), "Limo"), ((210, 206, 196), (150, 40, 40), "KÖLSCH")]):
        im = shade(bg, C, C, 20 + i, .06)
        d = ImageDraw.Draw(im)
        d.rectangle([0, 0, C, 9], fill=(196, 198, 200)); d.rectangle([0, C - 9, C, C], fill=(196, 198, 200))
        d.polygon([(0, 86), (C, 60), (C, 76), (0, 102)], fill=fg)
        for x in (-34, 30, 94):
            d.text((x + 4, 28), t, font=fit(t, 58, 26), fill=fg)
        put("can%d" % i, im)
    im = shade((238, 234, 226), C, C, 30, .04)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 40, C, 100], fill=(120, 80, 56))
    for x in (8, 72):
        d.text((x, 56), "Kaffee", font=font(14), fill=(240, 230, 214))
    put("cup", im)
    im = shade((230, 226, 218), C, C, 31, .04)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, C, 58], fill=(170, 40, 44)); d.rectangle([12, 72, C - 12, 112], fill=(244, 244, 240))
    d.text((28, 16), "BLAU", font=font(26), fill=(240, 236, 226)); lines(d, 18, 80, 108, 104, 4, (40, 40, 40), rnd, 3)
    put("pack", im)
    put("napkin", crumple((232, 230, 224), C, C, 32, .14, 20))
    im = shade((240, 238, 232), C, C, 33, .03)
    d = ImageDraw.Draw(im)
    d.text((22, 6), "Danke!", font=font(20), fill=(50, 50, 52)); lines(d, 14, 38, 112, 116, 11, (120, 120, 124), rnd, 3)
    put("receipt", im)
    for i, (bg, fg, t) in enumerate([((250, 120, 60), (40, 20, 40), "PARTY"), ((70, 60, 120), (250, 220, 90), "SALE"), ((120, 190, 170), (20, 40, 50), "YOGA")]):
        im = shade(bg, C, C, 34 + i, .06)
        d = ImageDraw.Draw(im)
        centered(d, C / 2, 14, t, fit(t, 108, 40), fg); lines(d, 18, 74, 110, 112, 5, fg, rnd, 3)
        put("flyer%d" % i, im)
    im = shade((226, 214, 176), C, C, 38, .05)
    d = ImageDraw.Draw(im)
    # Etikett wie auf der großen Flasche (Auftrag 58, build_item_textures.py): rote Ränder, rotes Rund mit dem Büdchen, erfundene Marke
    d.rectangle([0, 0, C, 10], fill=(158, 30, 28)); d.rectangle([0, C - 10, C, C], fill=(158, 30, 28))
    d.ellipse([44, 14, 84, 54], fill=(158, 30, 28)); d.rectangle([54, 32, 74, 45], fill=(240, 229, 200)); d.rectangle([52, 25, 76, 32], fill=(196, 150, 62))
    centered(d, 64, 58, "Büdchenbräu", fit("Büdchenbräu", 116, 30), (158, 30, 28)); centered(d, 64, 88, "KÖLSCH", font(22), (44, 26, 20))
    put("beer", im)
    im = crumple((236, 236, 238), C, C, 39, .12, 30)
    d = ImageDraw.Draw(im)
    for x in range(0, C, 24):
        d.rectangle([x, 0, x + 7, C], fill=(190, 50, 60, 255))
    put("stripe", im)
    im = shade((236, 226, 196), C, C, 41, .04)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, C, 34], fill=(60, 120, 90)); d.text((8, 6), "FAHRSCHEIN", font=fit("FAHRSCHEIN", 112, 22), fill=(240, 240, 230)); lines(d, 10, 50, 116, 112, 6, (90, 90, 90), rnd, 4)
    put("ticket", im)
    put("foil", crumple((186, 190, 196), C, C, 42, .5, 44))
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([6, 6, C - 6, C - 6], fill=(58, 52, 48, 255)); d.ellipse([16, 16, C - 16, C - 16], fill=(84, 72, 62, 255)); d.rectangle([56, 26, 72, 102], fill=(48, 42, 40, 255))
    centered(d, 40, 46, "W", font(26), (52, 46, 42, 255)); centered(d, 90, 46, "K", font(26), (52, 46, 42, 255))
    put("valve", im)

    for i in range(3):
        put("leaves%d" % i, draw_leaves(i, D, D, rnd))
    im = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(26):
        x, y = rnd.gauss(D / 2, D * .2), rnd.gauss(D / 2, D * .2)
        r = rnd.uniform(4, 8)
        g = rnd.choice([40, 48, 60, 150])
        d.ellipse([x - r, y - r * rnd.uniform(.7, 1), x + r, y + r], fill=(g, g - 2, g - 5, 215))
    put("gum", im.filter(ImageFilter.GaussianBlur(.8)))
    put("stain0", blot(D, D, 60, (26, 22, 20), .62))
    im = blot(D, D, 66, (60, 36, 20), .5, .2)
    d = ImageDraw.Draw(im)
    for _ in range(18):
        a, r0 = rnd.uniform(0, math.tau), rnd.uniform(.3, .46) * D
        x, y, s = D / 2 + math.cos(a) * r0, D / 2 + math.sin(a) * r0, rnd.uniform(1.5, 6)
        d.ellipse([x - s, y - s, x + s, y + s], fill=(60, 36, 20, 130))
    put("stain1", im)
    im = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(230):
        x, y = rnd.gauss(D / 2, D * .21), rnd.gauss(D / 2, D * .21)
        d.ellipse([x - 3.4, y - 3.4, x + 3.4, y + 3.4], fill=rnd.choice([(230, 60, 60), (250, 210, 70), (70, 150, 220), (90, 180, 100), (240, 130, 180), (245, 245, 240)]) + (255,))
    put("confetti", im)
    yy, xx = np.mgrid[0:D, 0:D].astype(np.float32)
    r = np.hypot((xx - D / 2 + .5) / (D / 2), (yy - D / 2 + .5) / (D / 2))
    a = np.clip(1 - r, 0, 1) ** 1.25
    sh = np.zeros((D, D, 4), np.uint8); sh[..., :3] = (10, 9, 9); sh[..., 3] = np.clip(a * 1.3, 0, .92) * 255
    put("shadow", Image.fromarray(sh, "RGBA"))

    for name, bg, fg, t in (("eur5", (142, 152, 146), (56, 66, 66), "5"), ("eur10", (206, 118, 100), (110, 40, 40), "10"), ("eur20", (92, 134, 184), (30, 56, 100), "20"), ("eur50", (222, 158, 88), (130, 70, 20), "50")):
        im = shade(bg, D, C, 50 + len(t) + bg[0], .07)
        d = ImageDraw.Draw(im)
        d.rectangle([0, 0, 40, C], fill=tuple(min(255, c + 34) for c in bg))
        for k in range(3):
            d.arc([96 + k * 34, 34, 130 + k * 34, 110], 180, 360, fill=fg, width=6)
        d.line([(88, 74), (208, 74)], fill=fg, width=4)
        d.text((6, 8), t, font=font(30), fill=fg)
        d.text((214 - 18 * len(t), 78), t, font=font(44), fill=fg)
        put(name, im)
    for name, rim, core, t in (("coin_ct", (184, 104, 62), (200, 122, 76), "5"), ("coin_gold", (212, 170, 74), (226, 188, 96), "50"), ("coin_eur", (214, 178, 90), (206, 208, 210), "2")):
        im = Image.new("RGBA", (C, C), rim + (255,))
        d = ImageDraw.Draw(im)
        d.ellipse([20, 20, C - 20, C - 20], fill=core + (255,))
        d.ellipse([3, 3, C - 3, C - 3], outline=tuple(int(c * .7) for c in rim) + (255,), width=4)
        centered(d, C / 2, 32, t, font(52), tuple(int(c * .55) for c in core) + (255,))
        put(name, im)
    im = shade((92, 58, 38), C, C, 70, .14)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([7, 7, C - 7, C - 7], 8, outline=(150, 106, 70), width=2); d.rectangle([84, 46, 128, 82], fill=(70, 42, 28)); d.ellipse([92, 56, 106, 70], fill=(200, 180, 120))
    put("wallet", im)
    im = shade((190, 214, 220), C, C, 71, .04)
    d = ImageDraw.Draw(im)
    d.rectangle([12, 36, 50, 90], fill=(120, 130, 140)); lines(d, 62, 40, 116, 88, 5, (60, 80, 90), rnd, 4)
    put("idcard", im)
    # Glitzern: Stern mit weichem Kern
    x, y = (xx - D / 2 + .5) / (D / 2), (yy - D / 2 + .5) / (D / 2)
    g = np.exp(-(np.abs(x) * 26 + np.abs(y) * 3.4)) + np.exp(-(np.abs(y) * 26 + np.abs(x) * 3.4)) + .8 * np.exp(-r * r * 70)
    g = np.clip(g * np.clip(1 - r, 0, 1) * 1.3, 0, 1)
    gl = np.full((D, D, 4), 255, np.uint8); gl[..., 3] = g * 255
    put("glint", Image.fromarray(gl, "RGBA"))
    # Schmutzstreifen für Rinne (längs) und Hauskante
    W = 4 * C
    for name, seed, power in (("smear", 80, 1.0), ("wallsmear", 84, .8)):
        yy2, xx2 = np.mgrid[0:C, 0:W].astype(np.float32)
        n = noise(W, C, 60, seed) * .55 + noise(W, C, 18, seed + 1) * .35 + noise(W, C, 4, seed + 2) * .25
        env = np.clip(np.sin(np.pi * (xx2 + .5) / W) * 1.8, 0, 1)
        prof = np.clip(1 - np.abs(yy2 / C - .5) * 2, 0, 1) if name == "smear" else np.clip(1 - yy2 / C, 0, 1) ** 1.5
        a = np.clip((n - .38) * 3.2, 0, 1) * env * prof * power
        o = np.zeros((C, W, 4), np.uint8); o[..., :3] = (34, 27, 20); o[..., 3] = np.clip(a, 0, .85) * 255
        put(name, Image.fromarray(o, "RGBA"))
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k in range(7):
        x0, y0 = rnd.uniform(16, 112), rnd.uniform(16, 112)
        col = rnd.choice([(190, 160, 70), (170, 40, 40), (200, 200, 204), (50, 90, 60)])
        d.ellipse([x0 - 9, y0 - 9, x0 + 9, y0 + 9], fill=tuple(int(c * .6) for c in col) + (255,)); d.ellipse([x0 - 6, y0 - 6, x0 + 6, y0 + 6], fill=col + (255,))
    put("caps", im)
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(30):
        x0, y0, s = rnd.gauss(64, 22), rnd.gauss(64, 22), rnd.uniform(3, 10)
        a = rnd.uniform(0, 6)
        d.polygon([(x0 + math.cos(a + k) * s * q, y0 + math.sin(a + k) * s * q) for k, q in ((0, 1), (2.2, .7), (4.1, .9))], fill=rnd.choice([(150, 190, 160), (110, 76, 36), (190, 220, 200), (70, 110, 70)]) + (235,))
    put("shards", im)
    im = Image.new("RGBA", (D, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(90):
        x0, y0, s = rnd.gauss(D / 2, 46), rnd.gauss(C / 2, 22), rnd.uniform(1, 3.4)
        d.ellipse([x0 - s, y0 - s, x0 + s, y0 + s], fill=rnd.choice([(190, 160, 110), (120, 90, 60), (220, 214, 200), (60, 50, 44)]) + (230,))
    put("crumbs", im)

    # Farbe unter durchsichtigen Pixeln auffüllen, sonst saumen die Mipmaps dunkel
    a = np.asarray(atlas).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3:4] / 255.0
    acc, wsum = rgb * al, al.copy()
    for rad in (2, 6, 18):
        def bl(ch):
            for ax in (0, 1):                      # gleitendes Mittel über die Summenreihe
                k = 2 * rad + 1
                cs = np.cumsum(np.pad(ch, [(rad + 1, rad) if q == ax else (0, 0) for q in (0, 1)], mode="edge"), axis=ax, dtype=np.float64)
                ch = (np.take(cs, range(k, cs.shape[ax]), axis=ax) - np.take(cs, range(0, cs.shape[ax] - k), axis=ax)) / k
            return ch.astype(np.float32)
        b = np.stack([bl(acc[..., k]) for k in range(3)], axis=2)
        w = bl(wsum[..., 0])[..., None]
        fill = np.where(w > 1e-4, b / np.maximum(w, 1e-4), rgb)
        need = al < 0.02
        rgb = np.where(need & (wsum < 1e-3) & (w > 1e-4), fill, rgb)
        wsum = np.where((wsum < 1e-3) & (w > 1e-4), 1e-2, wsum)
        acc = rgb * wsum
    out = np.concatenate([np.clip(rgb, 0, 255), a[..., 3:4]], axis=2).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(os.path.join(OUT, "atlas.png"), optimize=True)


# ---------------------------------------------------------------------------------------------------- Modelle

def lin(c):
    return np.asarray(srgb_to_linear(c), np.float32)


class Model:
    """Dreiecks-Suppe mit Bild-Koordinaten und Farbe je Ecke."""

    def __init__(self, name):
        self.name, self.p, self.c, self.t, self.n = name, [], [], [], []
        self.crease = 48.0

    @staticmethod
    def uv(cell, u, v):
        c, r, w, h = CELLS[cell]
        e = 1.5 / C                       # halber Texel Abstand zum Nachbarn, auch in den ersten Mipmaps
        return ((c + e + u * (w - 2 * e)) / 16.0, (r + e + v * (h - 2 * e)) / 16.0)

    def tri(self, pts, col=(255, 255, 255), gloss=0.1, cell="grime", uvs=None, nrm=None):
        p = np.asarray(pts, np.float32)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        ln = np.linalg.norm(n)
        if ln < 1e-10:
            return
        if uvs is None:                    # flache Abwicklung nach Lage, damit einfarbige Teile Körnung zeigen
            k = int(np.argmax(np.abs(n)))
            ax = [(2, 1), (0, 2), (0, 1)][k]
            uvs = [((q[ax[0]] * 1.3 + 7.31) % 1.0, (q[ax[1]] * 1.3 + 3.17) % 1.0) for q in p]
        self.p.append(p)
        self.n.append(np.tile(n / ln, (3, 1)) if nrm is None else np.asarray(nrm, np.float32))
        self.c.append(np.tile(np.append(lin(col), gloss), (3, 1)))
        self.t.append(np.asarray([self.uv(cell, *q) for q in uvs], np.float32))

    def quad(self, a, b, c, d, col=(255, 255, 255), gloss=0.1, cell="grime", uvs=None):
        """a b c d gegen den Uhrzeigersinn von vorn; uvs der Reihe nach (Standard: unten links, unten rechts, oben rechts, oben links)."""
        if uvs is None and cell != "grime":
            uvs = [(0, 1), (1, 1), (1, 0), (0, 0)]
        for i, j, k in ((0, 1, 2), (0, 2, 3)):
            q = (a, b, c, d)
            self.tri([q[i], q[j], q[k]], col, gloss, cell, None if uvs is None else [uvs[i], uvs[j], uvs[k]])

    def box(self, center, size, col=(255, 255, 255), gloss=0.1, cells=None, yaw=0.0, tilt=0.0, roll=0.0, skip="", soft=None):
        """soft: Fase in Metern (Auftrag 59), ohne Angabe von selbst für alles, was kein Karton oder Papier ist.
        cells: Name für alle oder {"top": …, "side": …}. tilt um x, roll um z, dann yaw um y."""
        s = np.asarray(size, np.float32) / 2
        R = rot(yaw, tilt, roll)
        if soft is None:
            soft = 0 if skip or isinstance(cells, dict) or cells not in (None, "sofa", "quilt") else (.045 if cells else .012)
        if soft and 2 * s.min() > .02:
            return self._soft_box(np.asarray(center, np.float32), s, min(soft, float(s.min()) * .55), R, col, gloss, cells or "grime")
        def P(i, j, k):
            return np.asarray(center, np.float32) + R @ (np.array([i, j, k], np.float32) * s)
        faces = {"top": ((-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)), "bottom": ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)),
                 "front": ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)), "back": ((1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)),
                 "right": ((1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)), "left": ((-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1))}
        for f, q in faces.items():
            if f in skip:
                continue
            cell = "grime"
            if isinstance(cells, str):
                cell = cells
            elif cells:
                cell = cells.get(f, cells.get("side", "grime") if f not in ("top", "bottom") else cells.get("top" if f == "top" else "bottom", "grime"))
            self.quad(*[P(*v) for v in q], col=col, gloss=gloss, cell=cell)

    def _soft_box(self, c, s, e, R, col, gloss, cell):
        """Quader mit Fase rundum: Polster, Gehäuse, Latten."""
        i = s - e
        def P(v):
            return c + R @ np.asarray(v, np.float32)
        def out(pts, n, cl, uv=None):
            p = [P(q) for q in pts]
            if np.dot(np.cross(p[1] - p[0], p[2] - p[0]), R @ np.asarray(n, np.float32)) < 0:
                p, uv = p[::-1], None if uv is None else uv[::-1]
            if len(p) == 3:
                self.tri(p, col, gloss, cl, uv)
            else:
                self.quad(*p, col=col, gloss=gloss, cell=cl, uvs=uv if uv is not None else ([(.4, .6), (.6, .6), (.6, .4), (.4, .4)] if cl != "grime" else None))
        for a in range(3):
            u, v = [(2, 1), (0, 2), (0, 1)][a]
            for q in (-1, 1):
                pts = []
                for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = [0., 0., 0.]
                    p[a], p[u], p[v] = q * s[a], su * i[u], sv * i[v]
                    pts.append(p)
                n = [0, 0, 0]; n[a] = q
                out(pts, n, cell, [(0, 1), (1, 1), (1, 0), (0, 0)])
            for su in (-1, 1):
                for sv in (-1, 1):
                    pts = []
                    for t, w in ((-1, 0), (1, 0), (1, 1), (-1, 1)):
                        p = [0., 0., 0.]
                        p[a] = t * i[a]
                        p[u], p[v] = (su * s[u], sv * i[v]) if w == 0 else (su * i[u], sv * s[v])
                        pts.append(p)
                    n = [0, 0, 0]; n[u], n[v] = su, sv
                    out(pts, n, cell)
        for k in range(8):
            q = np.array([1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1])
            out([q * (s[0], i[1], i[2]), q * (i[0], s[1], i[2]), q * (i[0], i[1], s[2])], q, cell, [(.45, .55), (.55, .55), (.5, .45)] if cell != "grime" else None)

    def lathe(self, prof, seg=8, col=(255, 255, 255), gloss=0.3, cell="grime", cols=None, m=None, squash=None):
        """Drehkörper aus [(Radius, Höhe), …]; Bild läuft einmal herum. m: 3×4-Lage, squash(p) verbiegt."""
        if 6 <= seg <= 12 and max(r for r, _ in prof) > 0.02:
            seg = seg + 5                  # runder als früher (Auftrag 59)
        H0, H1 = prof[0][1], prof[-1][1]
        def P(i, k):
            a = math.tau * k / seg
            v = np.array([math.cos(a) * prof[i][0], prof[i][1], math.sin(a) * prof[i][0]], np.float32)
            if squash:
                v = np.asarray(squash(v), np.float32)
            return v if m is None else m[0] @ v + m[1]
        for i in range(len(prof) - 1):
            c = col if cols is None else cols[i]
            ce = cell if not isinstance(cell, (list, tuple)) else cell[i]
            for k in range(seg):
                v0, v1 = 1 - (prof[i][1] - H0) / max(1e-6, H1 - H0), 1 - (prof[i + 1][1] - H0) / max(1e-6, H1 - H0)
                v0, v1 = min(max(v0, 0), 1), min(max(v1, 0), 1)
                u0, u1 = 1 - k / seg, 1 - (k + 1) / seg          # rückwärts: Von außen gelesen stand die Schrift sonst spiegelverkehrt
                uv = None if ce == "grime" else [(u1, v0), (u0, v0), (u0, v1), (u1, v1)]
                self.quad(P(i, k + 1), P(i, k), P(i + 1, k), P(i + 1, k + 1), c, gloss, ce, uv)

    def tube(self, a, b, r, col, gloss=0.3, seg=5):
        a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
        y = (b - a) / max(1e-6, np.linalg.norm(b - a))
        ref = np.array([1, 0, 0], np.float32) if abs(y[1]) > .8 else np.array([0, 1, 0], np.float32)
        x = np.cross(ref, y); x /= np.linalg.norm(x)
        z = np.cross(x, y)
        seg = {3: 5, 4: 6, 5: 8}.get(seg, seg)
        self.lathe([(0, 0), (r, 0), (r, float(np.linalg.norm(b - a))), (0, float(np.linalg.norm(b - a)))], seg, col, gloss, m=(np.stack([x, y, z], axis=1), a))

    def flat(self, w, d, cell, col=(255, 255, 255), gloss=0.05, y=0.004, bumps=0.0, nx=1, nz=1, seed=0):
        """Liegendes Blatt mit etwas Welligkeit (Ecken heben sich)."""
        r = random.Random(seed)
        hgt = [[y + (r.random() ** 2) * bumps for _ in range(nz + 1)] for _ in range(nx + 1)]
        def P(i, k):
            return ((i / nx - .5) * w, hgt[i][k], (k / nz - .5) * d)
        for i in range(nx):
            for k in range(nz):
                uv = [(i / nx, (k + 1) / nz), ((i + 1) / nx, (k + 1) / nz), ((i + 1) / nx, k / nz), (i / nx, k / nz)]
                self.quad(P(i, k + 1), P(i + 1, k + 1), P(i + 1, k), P(i, k), col, gloss, cell, uv)

    def wall(self, w, h, cell, col=(255, 255, 255), gloss=0.05, z=0.0):
        self.quad((-w / 2, -h / 2, z), (w / 2, -h / 2, z), (w / 2, h / 2, z), (-w / 2, h / 2, z), col, gloss, cell)

    def lump(self, rx, ry, rz, col, gloss, cell, seed, rings=6, seg=10, amount=.16, flat_bottom=.55, neck=0.0, cy=None, jitter=.35):
        """Beutel-Körper: Kugel mit Dellen, unten platt, oben zum Knoten zusammengezogen."""
        r = random.Random(seed)
        ph = [r.uniform(0, 9) for _ in range(6)]
        cy = ry * (1 - (1 - flat_bottom) * .5) if cy is None else cy
        g = []
        for i in range(rings + 1):
            t = math.pi * i / rings
            row = []
            for k in range(seg):
                a = math.tau * k / seg
                s = 1 + amount * (math.sin(a * 2 + ph[0] + t * 2) * .5 + math.sin(a * 3 + ph[1] - t * 3) * .4 + math.sin(a * 5 + ph[2] + t * 5) * .35 + r.uniform(-jitter, jitter) + (.35 - jitter) * .8 * math.sin(a * 9 + ph[3] + t * 3) * math.sin(t))
                y = -math.cos(t) * ry
                rad = math.sin(t) ** .8 if i not in (0, rings) else 0
                if neck > 0 and i > rings * .55:           # Falten laufen zum Knoten zusammen
                    q = (i / rings - .55) / .45
                    rad = rad * (1 - q * .45) + neck * q * .4
                    s += .1 * q * (1 if k % 2 else -1)
                    y += q * ry * .16
                if i == rings:
                    rad, s = neck * .5, 1
                y = max(y, -ry * flat_bottom)
                row.append((math.cos(a) * rad * rx * s, y + ry * flat_bottom, math.sin(a) * rad * rz * s))
            g.append(row)
        for i in range(rings):
            for k in range(seg):
                n = (k + 1) % seg
                uv = [(1 - (k + 1) / seg, 1 - i / rings), (1 - k / seg, 1 - i / rings), (1 - k / seg, 1 - (i + 1) / rings), (1 - (k + 1) / seg, 1 - (i + 1) / rings)]
                self.quad(g[i][n], g[i][k], g[i + 1][k], g[i + 1][n], col, gloss, cell, uv)
        return g[rings][0][1]

    def add(self, other, M=None, at=(0, 0, 0)):
        M = np.eye(3, dtype=np.float32) if M is None else np.asarray(M, np.float32)
        for p, n, c, t in zip(other.p, other.n, other.c, other.t):
            self.p.append((M @ p.T).T + np.asarray(at, np.float32))
            nn = (M @ n.T).T
            self.n.append(nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9))
            self.c.append(c)
            self.t.append(t)
        return self

    def node(self, material):
        p = np.concatenate(self.p)
        return Node(self.name, [Primitive(material, p, np.arange(len(p)), smooth_normals(p, crease=self.crease), np.concatenate(self.c), np.concatenate(self.t))])


def smooth_normals(p, crease=48.0):
    """Weiche Normalen für eine Dreiecks-Suppe (Auftrag 59): je Ecke das nach Fläche gewichtete Mittel der Nachbarflächen, die weniger als
    `crease` Grad geneigt sind. Kanten von Kartons bleiben hart, Dosen und Säcke werden rund."""
    tri = p.reshape(-1, 3, 3).astype(np.float64)
    g = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    f = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
    _, key = np.unique(np.round(p.astype(np.float64) * 20000).astype(np.int64), axis=0, return_inverse=True)
    key = key.ravel()
    groups = np.split(np.argsort(key, kind="stable"), np.cumsum(np.bincount(key))[:-1])
    lim, out = math.cos(math.radians(crease)), np.empty((len(p), 3))
    for corners in groups:
        t = corners // 3
        w = (f[t] @ f[t].T > lim).astype(float)
        out[corners] = w @ g[t]
    ln = np.linalg.norm(out, axis=1, keepdims=True)
    return np.where(ln > 1e-12, out / np.maximum(ln, 1e-12), np.repeat(f, 3, axis=0)).astype(np.float32)


def rot(yaw=0.0, tilt=0.0, roll=0.0):
    cy, sy, cx, sx, cz, sz = math.cos(yaw), math.sin(yaw), math.cos(tilt), math.sin(tilt), math.cos(roll), math.sin(roll)
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]); X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]); Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return (Y @ X @ Z).astype(np.float32)


def sack(name, seed, col, cell, gloss, r=(.27, .33, .25)):
    m = Model(name)
    top = m.lump(r[0], r[1], r[2], col, gloss, cell, seed, 13, 24, .2, .6, .16, jitter=.1)
    # Knoten mit zwei Zipfeln
    m.lathe([(.035, top - .02), (.048, top + .012), (.03, top + .035)], 6, col, gloss, cell)
    rnd = random.Random(seed)
    for k in range(3):
        a = rnd.uniform(0, math.tau)
        d = np.array([math.cos(a), 0, math.sin(a)])
        s = np.array([-d[2], 0, d[0]])
        b = np.array([0, top + .02, 0])
        tip = b + d * rnd.uniform(.08, .13) + np.array([0, rnd.uniform(.03, .1), 0])
        m.tri([b - s * .02, tip + s * .05, tip - s * .05], col, gloss, cell, [(.4, .5), (.6, .2), (.3, .2)])
    return m


def can(name, i, pose):
    m = Model(name)
    c = "can%d" % i
    prof = [(0, .004), (.024, 0), (.031, .008), (.032, .108), (.026, .12), (.024, .116), (0, .117)]
    cells = ["foil", "foil", c, "foil", "foil", "foil"]
    if pose == "stand":
        m.lathe(prof, 9, cell=cells, gloss=.75)
    elif pose == "lie":
        m.lathe(prof, 9, cell=cells, gloss=.75, m=(rot(0, 0, math.pi / 2), np.array([.06, .032, 0], np.float32)))
    else:                                          # zerdrückt, liegt
        def sq(v):
            k = 1 - .62 * math.exp(-((v[1] - .06) / .03) ** 2)
            return (v[0] * k, v[1] + .012 * math.sin(v[2] * 60), v[2] * (1 + .18 * (1 - k)))
        q = [(0, .004), (.024, 0), (.031, .008), (.032, .035), (.032, .06), (.032, .085), (.032, .108), (.026, .12), (0, .117)]
        m.lathe(q, 9, cell=["foil", "foil", c, c, c, c, "foil", "foil"], gloss=.7, squash=sq, m=(rot(.0, 0, math.pi / 2), np.array([.06, .03, 0], np.float32)))
    return m


def bottle(name, col, pose, broken=False):
    m = Model(name)
    prof = [(0, .004), (.03, 0), (.034, .01), (.034, .06), (.034, .125), (.03, .15), (.014, .185), (.0125, .235), (.015, .238), (.015, .25), (0, .25)]
    cols = [col, col, col, (255, 255, 255), col, col, col, col, col, col]
    cells = ["film", "film", "film", "beer", "film", "film", "film", "film", "film", "film"]
    m.lathe(prof, 9, gloss=.95, cols=cols, cell=cells, m=None if pose == "stand" else (rot(0, 0, math.pi / 2), np.array([.125, .034, 0], np.float32)))
    return m


def stange(m, at, fill=.0):
    """Kölschglas (Stange): schlanker Zylinder, mit Rest darin."""
    R = np.eye(3, dtype=np.float32)
    beer = (222, 170, 60) if fill > 0 else (206, 214, 214)
    h = .15
    m.lathe([(0, .002), (.023, 0), (.024, max(.02, h * fill)), (.0255, h), (.022, h - .001), (.021, max(.018, h * fill))], 8, gloss=1.0,
            cols=[(200, 208, 208), beer, (212, 220, 220), (230, 236, 236), (190, 198, 198)], m=(R, np.asarray(at, np.float32)))
    if fill > 0:
        m.lathe([(.021, max(.018, h * fill)), (0, max(.018, h * fill) + .001)], 8, (244, 238, 220), .3, m=(R, np.asarray(at, np.float32)))


def heap(m, s, M, at, floor, inside, rim):
    """Sack in einer Tonne: nur was über `floor` herausschaut; unter dem Rand `rim` bleibt er innerhalb von ±inside (x, z)."""
    q = Model("t").add(s, M, at)
    for p in q.p:
        low = p[:, 1] < rim
        for a, w in ((0, inside[0]), (2, inside[1])):
            p[low, a] = np.clip(p[low, a], -w, w)
    for p, n, c, t in zip(q.p, q.n, q.c, q.t):
        if p[:, 1].max() > floor:
            m.p.append(p); m.n.append(n); m.c.append(c); m.t.append(t)


def container(m, base, lid, fill):
    """Müllcontainer, 1100 Liter, Öffnung bei +z. fill: 0 zu, 1 schwarze Säcke drücken den Deckel hoch, 2 offen mit gelben Säcken."""
    b, t = [(-.58, .2, .4), (.58, .2, .4), (.58, .2, -.36), (-.58, .2, -.36)], [(-.68, 1.12, .52), (.68, 1.12, .52), (.68, 1.12, -.5), (-.68, 1.12, -.5)]
    for i in range(4):
        j = (i + 1) % 4
        m.quad(b[i], b[j], t[j], t[i], base, .3)
    m.quad(b[3], b[2], b[1], b[0], base, .2)
    if fill:                                       # Rand als Rahmen, darin die Säcke auf einem dunklen Boden
        for c, z in (((0, 1.13, .51), (1.42, .05, .06)), ((0, 1.13, -.51), (1.42, .05, .06)), ((-.68, 1.13, 0), (.06, .05, 1.0)), ((.68, 1.13, 0), (.06, .05, 1.0))):
            m.box(c, z, base, .3)
        m.quad((-.66, 1.0, .5), (.66, 1.0, .5), (.66, 1.0, -.48), (-.66, 1.0, -.48), (20, 21, 23), .1)
        col, cell = ((44, 45, 50), "film") if fill == 1 else ((255, 255, 255), "yellow")
        for k, (x, y, z, yaw, r) in enumerate(((-.36, .96, .2, .4, (.31, .27, .27)), (.05, 1.0, .24, 1.9, (.29, .3, .25)), (.42, .95, .18, 2.9, (.28, .27, .28)), (-.2, .98, -.2, 4.0, (.31, .26, .26)), (.3, .97, -.22, 5.2, (.3, .27, .26)))):
            heap(m, sack("t", 40 + k + fill * 7, col, cell, .8 if fill == 1 else .65, r), rot(yaw, .12 * (-1) ** k), (x, y, z), 1.0, (.64, .46), 1.16)
        if fill == 1:                              # ein blauer dazwischen, sonst wirkt es wie ein Klumpen
            heap(m, sack("t", 61, (50, 86, 160), "film", .75, (.25, .28, .23)), rot(.8, .3), (-.04, 1.1, -.05), 1.0, (.64, .46), 1.16)
    else:
        m.box((0, 1.13, 0), (1.42, .05, 1.08), base, .3)
    hinge = np.array((0, 1.15, -.52), np.float32)
    T = rot(0, {0: 0.0, 1: -.62, 2: -1.75}[fill], 0)
    L = Model("t")
    lids = [(.56, 1.15), (.3, 1.29), (-.1, 1.35), (-.52, 1.27)]
    for k in range(3):
        (z0, y0), (z1, y1) = lids[k], lids[k + 1]
        L.quad((-.71, y0, z0), (.71, y0, z0), (.71, y1, z1), (-.71, y1, z1), lid, .45)
    for q in (-1, 1):
        side = [(q * .71, 1.14, -.52)] + [(q * .71, y, z) for z, y in lids[::-1]]
        for k in range(1, len(side) - 1):
            L.tri([side[0], side[k], side[k + 1]] if q > 0 else [side[0], side[k + 1], side[k]], lid, .45)
    L.quad((-.71, 1.15, -.52), (-.71, 1.27, -.52), (.71, 1.27, -.52), (.71, 1.15, -.52), lid, .4)
    m.add(L, T, hinge - T @ hinge)
    for q in (-1, 1):
        m.box((q * .74, .95, 0), (.08, .05, .5), base, .3)
        for z in (-.3, .34):
            m.lathe([(0, 0), (.09, 0), (.09, .05), (0, .05)], 9, (30, 30, 32), .3, m=(rot(0, 0, math.pi / 2), np.array([q * .48 + .025, .09, z], np.float32)))
            m.box((q * .48, .17, z), (.05, .1, .07), (150, 152, 154), .5)
    m.quad((-.2, .6, .462), (.14, .6, .462), (.14, .94, .501), (-.2, .94, .501), (255, 255, 255), .2, "plate")


def bin240(m, lid, fill):
    """Rolltonne, 240 Liter, Griff und Räder bei -z. fill: 0 zu, 1 schwarze Säcke, 2 gelbe Säcke, 3 Pappe."""
    base = (48, 50, 53)
    b, t = [(-.2, .07, .26), (.2, .07, .26), (.2, .07, -.2), (-.2, .07, -.2)], [(-.275, .98, .34), (.275, .98, .34), (.275, .98, -.32), (-.275, .98, -.32)]
    for i in range(4):
        j = (i + 1) % 4
        m.quad(b[i], b[j], t[j], t[i], base, .3)
    m.quad(b[3], b[2], b[1], b[0], base, .2)
    for c, z in (((0, .985, .35), (.6, .05, .04)), ((0, .985, -.33), (.6, .05, .04)), ((-.285, .985, .01), (.04, .05, .68)), ((.285, .985, .01), (.04, .05, .68))):
        m.box(c, z, base, .3)
    m.box((0, .5, .315), (.3, .04, .02), base, .3); m.box((0, .56, .32), (.2, .1, .012), (232, 230, 222), .2)
    if fill:
        m.quad((-.27, .9, .33), (.27, .9, .33), (.27, .9, -.31), (-.27, .9, -.31), (20, 21, 23), .1)
    if fill in (1, 2):
        (ca, cb), cell, gl = (((44, 45, 50), (50, 50, 54)), "film", .8) if fill == 1 else (((255, 255, 255), (244, 246, 236)), "yellow", .65)
        heap(m, sack("t", 69 + fill * 2, ca, cell, gl, (.25, .28, .21)), rot(.3 + fill, .1), (0, .86, .12), .9, (.26, .3), 1.01)
        heap(m, sack("t", 70 + fill * 2, cb, cell, gl, (.24, .26, .18)), rot(2.0 + fill, -.1), (.01, .92, -.12), .9, (.26, .3), 1.01)
    elif fill == 3:
        m.box((-.07, 1.06, .12), (.3, .42, .2), (240, 234, 224), .05, "card", yaw=.2, tilt=.25); m.box((.12, 1.02, -.08), (.24, .4, .06), (226, 218, 206), .05, "card", yaw=-.1, tilt=-.12)
        m.box((-.08, 1.04, -.17), (.32, .34, .03), (250, 246, 238), .05, "card", tilt=.1)
    hinge = np.array((0, 1.02, -.36), np.float32)
    T = rot(0, {0: 0.0, 1: -.85, 2: -.95, 3: -1.9}[fill], 0)
    L = Model("t")
    prof = [(.4, 1.0), (.36, 1.05), (.02, 1.09), (-.36, 1.055)]
    for k in range(3):
        (z0, y0), (z1, y1) = prof[k], prof[k + 1]
        L.quad((-.31, y0, z0), (.31, y0, z0), (.31, y1, z1), (-.31, y1, z1), lid, .4)
    for q in (-1, 1):
        side = [(q * .31, 1.0, -.36)] + [(q * .31, y, z) for z, y in prof[::-1]]
        for k in range(1, len(side) - 1):
            L.tri([side[0], side[k], side[k + 1]] if q > 0 else [side[0], side[k + 1], side[k]], lid, .4)
    L.quad((-.31, 1.0, -.36), (.31, 1.0, -.36), (.31, 1.0, .4), (-.31, 1.0, .4), tuple(int(v * .7) for v in lid), .3)
    m.add(L, T, hinge - T @ hinge)
    m.tube((-.24, 1.0, -.41), (.24, 1.0, -.41), .016, base, .3, 5)
    for q in (-1, 1):
        m.box((q * .22, .99, -.375), (.03, .04, .07), base, .3)
        m.lathe([(0, 0), (.1, 0), (.1, .05), (0, .05)], 9, (30, 30, 32), .3, m=(rot(0, 0, math.pi / 2), np.array([q * .25 + .025, .1, -.24], np.float32)))
    m.tube((-.25, .1, -.24), (.25, .1, -.24), .012, (130, 132, 134), .5, 4)


def build_models():
    out = []

    def new(name):
        m = Model(name)
        out.append(m)
        return m

    # --- Säcke, Kartons, Sperrmüll
    out.append(sack("sack_black0", 1, (44, 45, 50), "film", .8))
    out.append(sack("sack_black1", 2, (50, 50, 54), "film", .8, (.31, .28, .27)))
    out.append(sack("sack_blue", 3, (50, 86, 160), "film", .75, (.26, .31, .24)))
    out.append(sack("sack_yellow0", 4, (255, 255, 255), "yellow", .65, (.29, .34, .26)))
    out.append(sack("sack_yellow1", 5, (244, 246, 236), "yellow", .65, (.33, .27, .28)))
    out.append(sack("sack_small", 6, (228, 228, 230), "film", .6, (.15, .17, .14)))
    m = new("sack_torn")
    m.lump(.3, .13, .28, (44, 45, 50), .8, "film", 7, 9, 20, .34, .5, .5, jitter=.14)
    for k in range(9):
        r = random.Random(70 + k)
        a, d = r.uniform(0, math.tau), r.uniform(.2, .55)
        cell, col = r.choice([("napkin", (255, 255, 255)), ("foil", (255, 255, 255)), ("can0", (255, 255, 255)), ("news", (230, 225, 210)), ("card", (255, 255, 255))])
        q = Model("x")
        q.lump(.05, .035, .045, col, .2, cell, 80 + k, 4, 6, .3, .6)
        m.add(q, None, (math.cos(a) * d, 0, math.sin(a) * d))
    m = new("carton")
    m.box((0, .148, 0), (.42, .296, .32), (244, 240, 232), .05, "card")
    for s in (-1, 1):                               # zwei Deckelklappen mit Fuge, Klebeband darüber und die Seiten herunter
        m.box((0, .298, s * .0805), (.418, .004, .157), (250, 246, 238), .05, "card")
    m.box((0, .3012, 0), (.422, .0015, .05), (176, 128, 74), .7)
    for s in (-1, 1):
        m.box((s * .2108, .265, 0), (.0015, .072, .05), (176, 128, 74), .7)
    m = new("carton_open")
    m.box((0, .13, 0), (.46, .26, .34), (236, 230, 220), .05, "card", skip="top")
    for sx, sz, w, d, yaw, ang in ((0, .17, .46, .16, 0, .5), (0, -.17, .46, .16, math.pi, .9), (.23, 0, .34, .16, math.pi / 2, .2), (-.23, 0, .34, .16, -math.pi / 2, 1.0)):
        R = rot(yaw)
        a, b = np.array([-w / 2, .26, 0]), np.array([w / 2, .26, 0])
        o = np.array([0, math.sin(ang) * d, math.cos(ang) * d])
        base = np.array([sx, 0, sz])
        m.quad(R @ a + base, R @ b + base, R @ (b + o) + base, R @ (a + o) + base, (226, 218, 206), .05, "card")
    m.quad((-.23, .03, .17), (.23, .03, .17), (.23, .03, -.17), (-.23, .03, -.17), (120, 110, 100), .05, "card")
    m = new("carton_flat")
    for k in range(5):
        r = random.Random(20 + k)
        m.box((r.uniform(-.04, .04), .012 + k * .022, r.uniform(-.04, .04)), (.8, .016, .55), (240 - k * 6, 234 - k * 6, 224), .05, "card", yaw=r.uniform(-.14, .14))
    m = new("pizza_shut")
    m.box((0, .02, 0), (.33, .04, .33), (250, 246, 240), .05, {"top": "pizza_top", "side": "card"})
    m = new("pizza_open")
    m.box((0, .006, 0), (.33, .012, .33), (250, 246, 240), .05, {"top": "pizza_in", "side": "card"})
    m.box((0, .15, -.205), (.33, .012, .33), (250, 246, 240), .05, {"top": "pizza_in", "bottom": "pizza_top", "side": "card"}, tilt=1.27)
    m = new("free_box")                             # Kiste mit Büchern und Zettel
    m.box((0, .12, 0), (.46, .24, .32), (236, 230, 220), .05, "card", skip="top")
    m.quad((-.22, .2, .15), (.22, .2, .15), (.22, .2, -.15), (-.22, .2, -.15), (255, 255, 255), .1, "books")
    m.box((-.1, .235, .02), (.17, .03, .23), (150, 60, 50), .15, yaw=.4)
    m.box((.1, .24, -.02), (.15, .04, .2), (60, 90, 120), .15, yaw=-.2)
    m.quad((-.13, .05, .166), (.13, .05, .166), (.13, .19, .166), (-.13, .19, .166), (255, 255, 255), .05, "note_free")
    m = new("mattress")                             # lehnt an der Wand (Rücken bei z = 0)
    m.box((0, .52, .23), (1.95, .98, .17), (250, 248, 240), .05, "quilt", tilt=-.24)
    m.quad((.3, .5, .385), (.7, .5, .385), (.7, .7, .338), (.3, .7, .338), (255, 255, 255), .05, "note_free")
    m = new("sofa")
    body = (232, 224, 216)
    m.box((0, .24, .44), (1.75, .26, .8), body, .05, "sofa")
    m.box((0, .56, .13), (1.75, .62, .22), body, .05, "sofa", tilt=-.12)
    for s in (-1, 1):
        m.box((s * .88, .36, .42), (.2, .5, .84), (214, 206, 200), .05, "sofa")
        m.box((s * .4, .42, .5), (.74, .14, .64), (250, 240, 232), .05, "sofa", tilt=.05 * s, yaw=.03 * s)
        for z in (.12, .76):
            m.box((s * .82, .055, z), (.06, .11, .06), (60, 40, 28), .2)
    m.quad((-.17, .52, .322), (.17, .52, .322), (.17, .7, .3), (-.17, .7, .3), (255, 255, 255), .05, "note_free")
    m = new("old_tv")
    m.box((0, .25, 0), (.6, .46, .34), (52, 50, 52), .3)
    m.box((0, .24, -.24), (.4, .34, .18), (44, 42, 44), .3)
    m.quad((-.24, .09, .172), (.18, .09, .172), (.18, .43, .172), (-.24, .43, .172), (60, 72, 70), 1.0, "film")
    for y in (.14, .2, .26):
        m.box((.24, y, .172), (.035, .02, .012), (150, 150, 150), .5)
    m.quad((-.14, .16, .176), (.1, .16, .176), (.1, .29, .176), (-.14, .29, .176), (255, 255, 255), .05, "note_works")
    m = new("shelf")                                # zerlegtes Regal, Bretter an der Wand
    for k, (x, h, t) in enumerate([(-.3, 1.5, .2), (-.14, 1.35, .17), (.05, 1.6, .24), (.26, 1.1, .2)]):
        m.box((x, h / 2 * math.cos(t), .06 + h / 2 * math.sin(t) + k * .025), (.28, h, .02), [(214, 196, 164), (236, 234, 228), (150, 106, 70), (214, 196, 164)][k], .1, tilt=-t, roll=[.05, -.04, .02, -.09][k])
    m = new("chair_broken")
    wood = (140, 92, 56)
    m.box((0, .28, 0), (.42, .035, .42), wood, .2, tilt=1.35, yaw=.3)
    for x, z, dx in ((-.17, .06, .02), (.17, .1, .05), (-.15, -.28, -.05)):
        m.tube((x, .28, z), (x + dx, .02, z + .36), .018, wood, .2)
    m.tube((-.2, .3, -.04), (-.24, .03, -.5), .018, wood, .2); m.tube((.2, .3, 0), (.2, .03, -.48), .018, wood, .2)
    m.box((-.02, .14, -.42), (.44, .09, .02), wood, .2, tilt=.6, yaw=.05)
    m = new("cart")                                 # Einkaufswagen
    steel = (188, 192, 198)
    tl = [(-.25, 1.0, -.42), (.25, 1.0, -.42), (.25, .92, .42), (-.25, .92, .42)]
    bl = [(-.21, .5, -.3), (.21, .5, -.3), (.19, .55, .38), (-.19, .55, .38)]
    for i in range(4):
        j = (i + 1) % 4
        m.quad(bl[j], bl[i], tl[i], tl[j], (255, 255, 255), .7, "wire")
        m.tube(tl[i], tl[j], .011, steel, .7, 4); m.tube(bl[i], bl[j], .009, steel, .7, 4)
    m.quad(bl[3], bl[2], bl[1], bl[0], (255, 255, 255), .7, "wire")
    m.tube((-.27, 1.03, -.5), (.27, 1.03, -.5), .02, (190, 60, 50), .4, 6)
    for s in (-1, 1):
        m.tube((s * .25, 1.0, -.42), (s * .27, 1.03, -.5), .012, steel, .7, 4)
        m.tube((s * .22, .5, -.32), (s * .24, .14, -.36), .014, steel, .7, 4); m.tube((s * .24, .14, -.36), (s * .22, .14, .42), .014, steel, .7, 4)
        for z in (-.34, .4):
            m.lathe([(0, 0), (.055, 0), (.055, .03), (0, .03)], 9, (40, 40, 42), .3, m=(rot(0, 0, math.pi / 2), np.array([s * .23 + .015, .056, z], np.float32)))
    m.add(sack("t", 6, (228, 228, 230), "stripe", .5, (.14, .15, .13)), None, (.02, .56, .1))
    m = new("umbrella")                             # umgeklappter, kaputter Schirm
    R = rot(.0, 1.15, .1)
    tip = np.array([0, .3, 0])
    ribs = []
    r = random.Random(12)
    for k in range(8):
        a = math.tau * k / 8
        l = .46 * (1 if k not in (2, 3) else .62)
        ribs.append(np.array([math.cos(a) * l, .13 + r.uniform(-.05, .07) + (.2 if k in (2, 3) else 0), math.sin(a) * l]))
    P = lambda v: tuple(R @ (np.asarray(v) - np.array([0, .25, 0])) + np.array([0, .33, 0]))
    for k in range(8):
        if k == 5:
            continue
        m.tri([P(tip), P(ribs[(k + 1) % 8]), P(ribs[k])], (62, 60, 74) if k % 2 else (74, 70, 86), .45, "film", [(.5, .1), (.9, .9), (.1, .9)])
        m.tube(P(tip), P(ribs[k]), .004, (170, 172, 176), .7, 3)
    m.tube(P(tip), P(ribs[5] * [1.1, 1.6, 1.1]), .004, (170, 172, 176), .7, 3)
    m.tube(P((0, .34, 0)), P((0, -.38, 0)), .008, (170, 172, 176), .7, 4)
    m = new("kranz")                                # Kölsch-Kranz mit Stangen
    m.lathe([(0, .02), (.155, .02), (.165, .035), (.165, .055), (.155, .06), (.03, .05), (.016, .06), (.016, .26), (0, .262)], 12, (60, 62, 66), .5)
    r = random.Random(3)
    for k in range(9):
        a = math.tau * k / 9
        if k in (2, 6):
            continue
        stange(m, (math.cos(a) * .115, .045, math.sin(a) * .115), r.choice([0, 0, .12, .3]))
    m = new("dogbowl")
    m.lathe([(.12, 0), (.1, .055), (.088, .058), (.08, .02), (0, .018)], 12, (150, 156, 164), .8, cols=[(150, 156, 164), (190, 196, 202), (170, 176, 182), (150, 190, 205)])
    m = new("crate_empty")                          # leerer Kasten
    for args in (((0, .02, 0), (.4, .02, .3)), ((0, .14, .145), (.4, .26, .012)), ((0, .14, -.145), (.4, .26, .012)), ((.195, .14, 0), (.012, .26, .3)), ((-.195, .14, 0), (.012, .26, .3))):
        m.box(args[0], args[1], (150, 44, 36), .35)
    for x, z in ((-.1, .06), (.02, -.05), (.1, .07)):
        m.add(bottle("b", (96, 58, 26), "stand"), None, (x, .03, z))

    # --- Kleines
    for i in range(4):
        out.append(can("can%d_stand" % i, i, "stand")); out.append(can("can%d_lie" % i, i, "lie")); out.append(can("can%d_flat" % i, i, "crush"))
    out.append(bottle("bottle_brown_stand", (112, 66, 28), "stand")); out.append(bottle("bottle_brown_lie", (112, 66, 28), "lie"))
    out.append(bottle("bottle_green_stand", (60, 116, 66), "stand")); out.append(bottle("bottle_green_lie", (60, 116, 66), "lie"))
    m = new("bottle_pet")
    m.lathe([(0, .004), (.03, 0), (.036, .02), (.034, .1), (.036, .15), (.03, .19), (.013, .225), (.013, .245), (0, .246)], 9, gloss=.9,
            cols=[(180, 206, 214)] * 2 + [(180, 206, 214), (90, 150, 200), (190, 214, 220), (190, 214, 220), (60, 110, 180), (60, 110, 180)], cell="film",
            m=(rot(0, 0, math.pi / 2), np.array([.12, .035, 0], np.float32)))
    m = new("glass_stand"); stange(m, (0, 0, 0), .2)
    m = new("glass_lie"); q = Model("x"); stange(q, (0, 0, 0)); m.add(q, rot(0, 0, math.pi / 2), (.075, .025, 0))
    cup_prof = [(0, .003), (.027, 0), (.039, .1), (.041, .103), (.036, .106), (.034, .118), (0, .117)]
    cup_cols = [(255, 255, 255), (255, 255, 255), (245, 240, 235), (60, 50, 46), (60, 50, 46), (60, 50, 46)]
    cup_cells = ["grime", "cup", "grime", "grime", "grime", "grime"]
    m = new("cup_stand"); m.lathe(cup_prof, 9, gloss=.15, cols=cup_cols, cell=cup_cells)
    m = new("cup_lie"); m.lathe(cup_prof, 9, gloss=.15, cols=cup_cols, cell=cup_cells, m=(rot(0, 0, math.pi / 2 - .1), np.array([.058, .035, 0], np.float32)))
    m = new("cup_flat"); m.lathe([(0, .0), (.03, 0), (.036, .05), (.041, .1), (.036, .1)], 9, gloss=.15, cell=["grime", "cup", "cup", "grime"], squash=lambda v: (v[0] * 1.15, v[1], v[2] * .3), m=(rot(.3) @ rot(0, math.pi / 2, 0), np.array([0, .013, -.05], np.float32)))
    for name, cell, seed in (("bag_white", "film", 31), ("bag_stripe", "stripe", 32)):      # liegende Tüte, zwei Henkel
        m = new(name)
        m.lump(.15, .06, .12, (240, 240, 242), .5, cell, seed, 5, 9, .45, .35, .3)
        for s in (-1, 1):
            m.quad((s * .05, .05, .1), (s * .09, .05, .1), (s * .11, .02, .2), (s * .06, .015, .19), (240, 240, 242), .5, cell)
    m = new("bag_fly")                              # aufgeblähte Tüte zum Wehen
    m.lump(.13, .16, .1, (244, 244, 246), .5, "stripe", 33, 6, 9, .25, .9, .5)
    for s in (-1, 1):
        m.quad((s * .03, .28, 0), (s * .07, .28, 0), (s * .08, .38, .02), (s * .04, .38, .01), (244, 244, 246), .5, "stripe")
    m = new("news_open"); m.flat(.56, .4, "news", gloss=.02, bumps=.03, nx=4, nz=3, seed=1)
    m = new("news_fold"); m.box((0, .008, 0), (.28, .014, .2), (255, 255, 255), .02, {"top": "news", "side": "grime"})
    m.quad((-.14, .0165, .1), (.0, .0165, .1), (.02, .05, .02), (-.13, .045, .03), (240, 236, 226), .02, "news")
    m = new("news_ball"); m.lump(.07, .06, .065, (255, 255, 255), .02, "news", 41, 5, 8, .3, .7)
    for i in range(3):
        m = new("flyer%d" % i); m.flat(.105, .148, "flyer%d" % i, gloss=.25, bumps=.012, nx=2, nz=2, seed=5 + i)
    m = new("napkin"); m.lump(.05, .035, .045, (255, 255, 255), .02, "napkin", 42, 4, 7, .35, .6)
    m = new("napkin_flat"); m.flat(.16, .15, "napkin", gloss=.02, bumps=.03, nx=3, nz=3, seed=9)
    m = new("receipt"); m.flat(.06, .15, "receipt", gloss=.05, bumps=.02, nx=1, nz=4, seed=10)
    m = new("ticket"); m.flat(.055, .09, "ticket", gloss=.05, bumps=.006, nx=1, nz=2, seed=11)
    m = new("cigpack"); m.box((0, .011, 0), (.055, .022, .088), (255, 255, 255), .35, {"top": "pack", "side": "pack"})
    m = new("foil"); m.lump(.07, .035, .05, (255, 255, 255), .8, "foil", 43, 5, 8, .4, .6)
    m = new("tray")                                 # Pommesschale mit Gabel
    m.quad((-.05, .004, .035), (.05, .004, .035), (.05, .004, -.035), (-.05, .004, -.035), (244, 240, 230), .1)
    for a, b in (((-.05, .035), (.05, .035)), ((.05, .035), (.05, -.035)), ((.05, -.035), (-.05, -.035)), ((-.05, -.035), (-.05, .035))):
        m.quad((a[0], .004, a[1]), (b[0], .004, b[1]), (b[0] * 1.35, .035, b[1] * 1.4), (a[0] * 1.35, .035, a[1] * 1.4), (246, 242, 234), .1)
    m.quad((-.05, .006, .02), (.02, .006, .025), (.03, .006, -.02), (-.04, .006, -.025), (190, 50, 34), .5)
    m.box((.03, .03, 0), (.11, .003, .012), (210, 180, 130), .1, yaw=.5, roll=.2)
    for i, n in ((0, 3), (1, 5), (2, 9)):           # Kippen
        m = new("butts%d" % i)
        r = random.Random(60 + i)
        for k in range(n):
            a, d = r.uniform(0, math.tau), r.uniform(0, .03 + n * .018)
            x, z, y = math.cos(a) * d, math.sin(a) * d, r.uniform(0, math.pi)
            l = r.uniform(.022, .034)
            ux, uz = math.cos(y), math.sin(y)
            m.box((x, .005, z), (.016, .009, .009), (206, 140, 70), .05, yaw=-y)
            m.box((x + ux * l * .5, .005, z + uz * l * .5), (l - .012, .008, .008), (236, 232, 222), .05, yaw=-y)
    m = new("glove")
    m.box((0, .014, 0), (.085, .022, .1), (70, 80, 110), .02)
    m.box((0, .014, .075), (.07, .024, .05), (54, 62, 88), .02)
    for k, (x, l) in enumerate(((-.034, .06), (-.012, .075), (.011, .07), (.033, .055))):
        m.box((x, .012 + .004 * k, -.05 - l / 2), (.019, .018, l), (70, 80, 110), .02, yaw=(x * 5), tilt=.1 * (k - 1))
    m.box((.058, .012, -.01), (.05, .018, .02), (70, 80, 110), .02, yaw=.7)
    m = new("poo")
    for k, (rr, y) in enumerate(((.035, 0), (.026, .02), (.015, .038))):
        m.lathe([(0, y), (rr, y), (rr * 1.05, y + .012), (rr * .6, y + .024), (0, y + .026)], 8, (74, 50, 30), .25)
    m = new("mask"); m.flat(.16, .09, "napkin", (160, 200, 214), .05, bumps=.025, nx=3, nz=2, seed=15)

    # --- Fundsachen (etwas größer als echt, damit man sie sieht)
    for name, cell, r, h in (("coin_ct", "coin_ct", .017, .003), ("coin_gold", "coin_gold", .02, .0035), ("coin_eur", "coin_eur", .021, .004)):
        m = new(name)
        ring = [(math.cos(math.tau * k / 14), math.sin(math.tau * k / 14)) for k in range(14)]
        for k in range(14):
            (ax, az), (bx, bz) = ring[k], ring[(k + 1) % 14]
            m.tri([(0, h, 0), (bx * r, h, bz * r), (ax * r, h, az * r)], (255, 255, 255), .9, cell, [(.5, .5), (.5 + bx * .47, .5 + bz * .47), (.5 + ax * .47, .5 + az * .47)])
            m.quad((bx * r, 0, bz * r), (ax * r, 0, az * r), (ax * r, h, az * r), (bx * r, h, bz * r), (200, 170, 110), .9)
    for v in (5, 10, 20, 50):
        m = new("note%d" % v); m.flat(.15, .08, "eur%d" % v, gloss=.05, bumps=.022, nx=5, nz=2, seed=v)
    m = new("wallet")
    m.box((0, .013, 0), (.115, .024, .092), (255, 255, 255), .3, {"top": "wallet", "side": "grime"})
    m.quad((-.03, .02, -.07), (.05, .02, -.07), (.05, .018, -.03), (-.03, .018, -.03), (255, 255, 255), .5, "idcard")
    m = new("lighter")
    m.box((0, .011, 0), (.062, .02, .024), (214, 60, 50), .8); m.box((.039, .011, 0), (.017, .021, .022), (190, 192, 196), .9); m.box((.047, .019, 0), (.008, .01, .016), (40, 40, 44), .4)
    m = new("stub")
    m.lathe([(0, 0), (.005, 0), (.0068, .03), (.0068, .046), (0, .047)], 6, cols=[(200, 176, 120), (236, 230, 214), (236, 230, 214), (60, 50, 44)], gloss=.05, m=(rot(.4, 0, math.pi / 2), np.array([.022, .0075, 0], np.float32)))

    # --- Nach den Fotos vom Platz: was dauerhaft oder tagelang am Rand steht (alles low poly, Länge entlang x)
    def wheel(m, x, r, tire=(34, 34, 36), rim=(150, 152, 156), z=0.0, y=None, n=12, w=.018):
        y = r if y is None else y
        for k in range(n):
            a, b = math.tau * k / n, math.tau * (k + 1) / n
            P = lambda q, rr, dz: (x + math.cos(q) * rr, y + math.sin(q) * rr, z + dz)
            m.quad(P(a, r, -w), P(a, r, w), P(b, r, w), P(b, r, -w), tire, .15)
            for s in (-1, 1):
                q = [P(a, r - .045, s * w), P(b, r - .045, s * w), P(b, r, s * w), P(a, r, s * w)]
                m.quad(*(q if s < 0 else q[::-1]), tire, .15)
        for k in range(5):
            a = math.pi * k / 5
            c, q = math.cos(a) * (r - .03), math.sin(a) * (r - .03)
            m.quad((x - c, y - q, z - .003), (x + c, y + q, z - .003), (x + c, y + q, z + .003), (x - c, y - q, z + .003), rim, .6)

    def bike(name, frame, saddle=(40, 34, 32), basket=None, guard=None, sport=False):
        m = new(name)
        r = .33
        wheel(m, -.53, r); wheel(m, .53, r)
        bb, seat, head, fork = (-.06, .29, 0), (-.2, .78, 0), (.34, .8, 0), (.53, .33, 0)
        g = .45
        tubes = [(bb, seat, .016), (bb, (.36, .7, 0), .019), (seat if sport else (-.12, .52, 0), head, .015), (bb, (-.53, .33, 0), .011), ((-.17, .68, 0), (-.53, .33, 0), .009), (head, fork, .014), (head, (.31, .95, 0), .012)]
        for a, b, w in tubes:
            m.tube(a, b, w, frame, g, 4)
        m.box((-.22, .84, 0), (.24, .05, .13), saddle, .3); m.tube(seat, (-.21, .83, 0), .011, (170, 172, 176), .7, 4)
        m.tube((.31, .95, -.28), (.31, .95, .28), .011, (60, 60, 62), .5, 4)
        for q in (-1, 1):
            m.box((.27, .95, q * .27), (.11, .03, .03), (30, 30, 32), .2)
            m.box((-.06 + q * .1, .29 - q * .12, q * .1), (.09, .02, .07), (40, 40, 42), .2)
        m.lathe([(0, 0), (.085, 0), (.085, .012), (0, .012)], 8, (110, 112, 116), .6, m=(rot(0, math.pi / 2, 0), np.array([-.06, .29, .03], np.float32)))
        if guard:
            for x in (-.53, .53):
                for k in range(4):
                    a, b = math.radians(35 + k * 32), math.radians(35 + (k + 1) * 32)
                    m.quad((x + math.cos(a) * .36, .33 + math.sin(a) * .36, .035), (x + math.cos(a) * .36, .33 + math.sin(a) * .36, -.035), (x + math.cos(b) * .36, .33 + math.sin(b) * .36, -.035), (x + math.cos(b) * .36, .33 + math.sin(b) * .36, .035), guard, .4)
        m.box((-.56, .7, 0), (.32, .02, .13), (70, 70, 74), .4) if not sport else None
        if basket:
            m.box((.5, .84, 0), (.26, .2, .32), basket, .25, cells={"side": "wire"} if basket == (255, 255, 255) else None, skip="top")
        m.tube((-.1, .27, .02), (-.2, .01, .2), .009, (90, 92, 96), .5, 4)
        return m

    bike("bike_black", (38, 40, 44), basket=(255, 255, 255))
    bike("bike_blue", (54, 88, 120), saddle=(120, 76, 48), sport=True)
    bike("bike_green", (72, 98, 66), basket=(150, 116, 74))
    bike("bike_ochre", (196, 146, 52), saddle=(60, 40, 30), sport=True)
    bike("bike_rent", (232, 232, 230), basket=(196, 34, 36), guard=(200, 36, 38))
    m = new("escooter")                             # Leihroller
    body = (74, 190, 150)
    wheel(m, -.42, .11, n=9, w=.03); wheel(m, .44, .11, n=9, w=.03)
    m.box((-.02, .15, 0), (.78, .06, .17), (44, 46, 50), .3); m.box((-.02, .185, 0), (.6, .012, .15), (90, 92, 94), .1)
    m.box((-.42, .25, 0), (.2, .03, .1), body, .4, roll=.5)
    m.tube((.44, .12, 0), (.3, 1.08, 0), .026, body, .4, 6); m.tube((.3, 1.08, -.25), (.3, 1.08, .25), .014, (50, 52, 56), .4, 5)
    m.box((.32, 1.1, 0), (.08, .06, .09), (30, 32, 34), .6); m.quad((.4, .5, .03), (.36, .76, .03), (.36, .76, -.03), (.4, .5, -.03), (250, 250, 250), .3, "plate")
    # Der Motorroller kommt fertig aus tools/build_moped.py (`FindsModels.moped_mesh`)
    for name, base, lid, fill in (("container_blue", (48, 50, 54), (42, 84, 176), 0), ("container_black", (46, 48, 50), (58, 60, 62), 0), ("container_green", (52, 92, 62), (62, 104, 72), 0),
                                  ("container_full0", (46, 48, 50), (58, 60, 62), 1), ("container_full1", (48, 50, 54), (196, 158, 34), 2)):
        container(new(name), base, lid, fill)
    for name, lid, fill in (("bin_shut0", (52, 54, 57), 0), ("bin_shut1", (206, 166, 36), 0), ("bin_shut2", (40, 82, 164), 0),
                            ("bin_full0", (52, 54, 57), 1), ("bin_full1", (206, 166, 36), 2), ("bin_full2", (40, 82, 164), 3)):
        bin240(new(name), lid, fill)
    m = new("chalkboard")                           # Aufsteller: Kreide auf beiden Seiten
    for q in (0, math.pi):
        R = rot(q, 0, 0)
        c = [R @ np.array(v, np.float32) for v in ((-.3, .06, .27), (.3, .06, .27), (.3, 1.06, .02), (-.3, 1.06, .02))]
        m.quad(*c, (255, 255, 255), .1, "chalkboard")
        inner = R @ np.array((0, -.002, -.008), np.float32)          # Rückwand: ohne sie las man die Schrift von innen spiegelverkehrt
        m.quad(*[v + inner for v in (c[1], c[0], c[3], c[2])], (86, 62, 42), .1)
        for x in (-.28, .28):
            m.tube(R @ np.array((x, 0, .285), np.float32), R @ np.array((x, 1.07, .015), np.float32), .016, (120, 84, 52), .2, 4)
    m = new("chairs_red")                           # Klappstühle, gestapelt an der Wand (Rücken bei z = 0)
    red = (186, 38, 34)
    for k in range(6):
        z, x, tl = .1 + k * .085, (-1) ** k * .02, -.16
        for q in (-1, 1):
            m.tube((x + q * .2, 0, z + .12), (x + q * .2, .86, z - .02), .012, (170, 40, 36), .4, 4)
        for h in range(3):
            m.box((x, .8 - h * .11, z - .01 + h * .018), (.4, .07, .015), red, .4, tilt=tl)
        for h in range(3):
            m.box((x, .46 - h * .1, z + .05 + h * .016), (.4, .08, .015), red, .4, tilt=tl)
    m = new("parasol_shut")                         # zugeklappter Schirm mit Fuß
    m.tube((0, .04, 0), (0, 2.75, 0), .026, (188, 190, 192), .5, 6)
    m.lathe([(0, 0), (.3, 0), (.3, .06), (.05, .09)], 8, (120, 120, 118), .1)
    prof = [(.1, 1.02), (.17, 1.12), (.13, 1.5), (.16, 1.62), (.12, 2.2), (.03, 2.68), (0, 2.7)]
    m.lathe(prof, 9, (206, 196, 170), .08, squash=lambda v: (v[0] * (1.12 if v[2] > 0 else .86), v[1], v[2] * (1.1 if v[0] > 0 else .88)))
    m.lathe([(.14, 1.52), (.16, 1.56), (.15, 1.6)], 9, (150, 60, 50), .1)
    m = new("barrier")                              # Absperrgitter
    st = (176, 180, 184)
    for a, b in (((-1.05, .2, 0), (1.05, .2, 0)), ((-1.05, 1.08, 0), (1.05, 1.08, 0)), ((-1.05, .2, 0), (-1.05, 1.08, 0)), ((1.05, .2, 0), (1.05, 1.08, 0))):
        m.tube(a, b, .02, st, .6, 5)
    for k in range(1, 11):
        m.tube((-1.05 + k * .19, .2, 0), (-1.05 + k * .19, 1.08, 0), .008, st, .6, 3)
    for q in (-1, 1):
        m.tube((q * .8, .2, 0), (q * .8, .02, 0), .018, st, .6, 4); m.tube((q * .8, .02, -.28), (q * .8, .02, .28), .02, st, .6, 4)
    for k in range(5):
        m.box((-.4 + k * .2, .82, .012), (.2, .16, .012), (200, 40, 36) if k % 2 == 0 else (240, 240, 236), .3)
    m = new("switchbox")                            # grauer Schaltkasten
    m.box((0, .06, 0), (.98, .12, .36), (120, 120, 116), .05); m.box((0, .66, 0), (.94, 1.1, .32), (128, 136, 130), .25)
    m.box((0, 1.24, 0), (1.02, .06, .4), (112, 120, 114), .25); m.box((0, .66, .162), (.012, 1.06, .006), (70, 76, 72), .2)
    for q in (-1, 1):
        m.box((q * .07, .7, .168), (.03, .12, .02), (60, 64, 62), .5)

    # --- Auflagen (Boden: liegen flach; Wand: schauen nach +z)
    for name, w, d in (("leaves0", .95, .95), ("leaves1", .8, .8), ("leaves2", .7, .7), ("gum", 1.1, 1.1), ("stain0", .8, .8), ("stain1", .7, .7), ("confetti", 1.3, 1.3),
                       ("shadow", 1.0, 1.0), ("valve", .16, .16), ("caps", .3, .3), ("shards", .42, .42), ("crumbs", .5, .25), ("smear", 2.2, .42), ("wallsmear", 2.2, .5),
                       ("chalk_hop", 3.0, 1.5), ("chalk_sun", 1.1, 1.1), ("chalk_cat", 1.1, 1.1)):
        new("d_" + name).flat(w, d, name, gloss=.9 if name == "shards" else .03, y=0.0)
    m = new("d_leaves_up")                          # einzelne Blätter, leicht gewölbt
    m.flat(.7, .7, "leaves2", gloss=.03, y=.006, bumps=.05, nx=4, nz=4, seed=3)
    for i in range(8):
        new("w_tag%d" % i).wall(2.0 if i < 4 else 1.3, 1.0 if i < 4 else .65, "tag%d" % i)
        new("w_poster%d" % i).wall(.6, .84, "poster%d" % i)
    for i in range(16):
        m = new("w_sticker%d" % i)                   # um den Mast gebogen: drei Streifen
        s, hh = .055, .055
        zs = [-.012, .0, .0, -.012]
        xs = [-s, -s * .36, s * .36, s]
        for k in range(3):
            m.quad((xs[k], -hh, zs[k]), (xs[k + 1], -hh, zs[k + 1]), (xs[k + 1], hh, zs[k + 1]), (xs[k], hh, zs[k]), (255, 255, 255), .25, "sticker%d" % i,
                   [(k / 3, 1), ((k + 1) / 3, 1), ((k + 1) / 3, 0), (k / 3, 0)])
    m = new("glint"); m.wall(.2, .2, "glint")
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    if "--modelle" not in sys.argv:        # nur die Modelle: der Bogen bleibt, wie er ist
        build_atlas()
    mat = Material("finds", (1, 1, 1, 1), roughness=.8, double_sided=True)
    models = build_models()
    size = Writer().write(os.path.join(OUT, "finds.glb"), [m.node(mat) for m in models])
    tris = {m.name: sum(len(p) for p in m.p) // 3 for m in models}
    print("%d Modelle, %d Dreiecke, %.0f kB" % (len(models), sum(tris.values()), size / 1024))
    print("größte:", sorted(tris.items(), key=lambda t: -t[1])[:12])


if __name__ == "__main__":
    main()
