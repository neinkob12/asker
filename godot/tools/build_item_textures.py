#!/usr/bin/env python3
"""Sammelbild der kleinen Gegenstände (Auftrag 58): Metall, Griff, Holz, Etiketten, Handy, Folie, Ware in zwei Bildern mit 4 x 6 Feldern.

  python3 godot/tools/build_item_textures.py [--cache=/tmp/ph]     (braucht Pillow und numpy, danach `godot --headless --path godot --import`)

  assets/items/farbe.png     Farbe. Stoffe (Metall, Holz, Gummi …) sind ein Faktor um MEAN, Bilder (Etikett, Bildschirm …) echte Farben.
  assets/items/flaeche.png   R, G = Neigung der Normalen, B = Rauheit

Alles ist gerechnet, nur Hölzer, Leder und die Grundstruktur des Metalls kommen von Poly Haven (CC0, siehe assets/items/LIZENZ.md).
Die Reihenfolge der Felder steht auch in shaders/gegenstand.gdshaderinc (G_*) und tools/build_items.py, alle drei müssen übereinstimmen.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_materials import fetch, to_linear, to_srgb  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "items")
FONTS = os.path.join(HERE, "..", "assets", "fonts")
S = 512
MEAN = 0.5
NAMES = ["stahl", "klinge", "griff", "kunststoff", "holz", "gummi", "etikett", "rueckseite", "kronkorken", "handyglas",
         "bildschirm", "fingerabdruck", "folie", "bluete", "harz", "krume",
         "rohholz", "ziegel", "stein", "dose", "geld", "stoff", "leder", "kasten"]
rng = np.random.default_rng(58)


# --- Werkzeug ---

def noise(cx, cy=None, octaves=1, seed=0):
    """Kachelbares Rauschen 0..1 mit cx mal cy Zellen."""
    cy = cy or cx
    r = np.random.default_rng(seed)
    out = np.zeros((S, S), np.float32)
    amp, total = 1.0, 0.0
    for _ in range(octaves):
        g = r.random((cy, cx), np.float32)
        g = np.pad(g, ((0, 1), (0, 1)), mode="wrap")
        y = np.linspace(0, cy, S, endpoint=False)
        x = np.linspace(0, cx, S, endpoint=False)
        yi, xi = y.astype(int), x.astype(int)
        fy, fx = y - yi, x - xi
        fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
        a = g[yi][:, xi] * (1 - fx) + g[yi][:, xi + 1] * fx
        b = g[yi + 1][:, xi] * (1 - fx) + g[yi + 1][:, xi + 1] * fx
        out += amp * (a * (1 - fy) + b * fy)
        total += amp
        amp *= 0.5
        cx, cy = min(cx * 2, S), min(cy * 2, S)
    return out / total


def slope(h, strength):
    """Höhe (0..1) zu Neigung der Normalen (RG, 0.5 = eben), v zeigt nach oben."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * strength
    n = np.sqrt(1 + dx * dx + dy * dy)
    return np.dstack([0.5 - 0.5 * dx / n, 0.5 - 0.5 * dy / n])


def scratches(count, seed, angle=0.0, spread=3.2, length=(30, 200)):
    """Feine Kratzer (0..1), kachelbar durch neunfaches Malen."""
    r = np.random.default_rng(seed)
    im = Image.new("L", (S * 2, S * 2), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random(2) * S * 2
        a = angle + (r.random() - 0.5) * spread
        n = r.uniform(*length) * 2
        v = int(r.uniform(60, 230))
        bend = (r.random() - 0.5) * 0.3
        for ox in (-2 * S, 0, 2 * S):
            for oy in (-2 * S, 0, 2 * S):
                p = [(x + ox + np.cos(a + bend * t) * n * t, y + oy + np.sin(a + bend * t) * n * t) for t in np.linspace(0, 1, 6)]
                d.line(p, fill=v, width=2)
    return np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255.0


def grey(v):
    return np.dstack([v, v, v])


def factor(v):
    """Stoff als Faktor: Mittelwert auf MEAN (linear)."""
    v = v if v.ndim == 3 else grey(v)
    return np.clip(v / v.mean() * MEAN, 0, 1)


def pack(lin, nrm, rough):
    rough = np.broadcast_to(np.asarray(rough, np.float32), (S, S))
    return np.clip(to_srgb(lin), 0, 1), np.dstack([nrm, np.clip(rough, 0.03, 1)])


FLAT = np.full((S, S, 2), 0.5, np.float32)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, "Barlow%s.ttf" % name), size)


def center(d, x, y, text, f, fill, spacing=0):
    if spacing:
        w = sum(d.textlength(c, font=f) + spacing for c in text) - spacing
        cx = x - w / 2
        for c in text:
            d.text((cx, y), c, font=f, fill=fill, anchor="lm")
            cx += d.textlength(c, font=f) + spacing
    else:
        d.text((x, y), text, font=f, fill=fill, anchor="mm")


# --- Felder ---

def stahl(cache):
    """Brünierter Stahl: feines Korn, wolkige Brünierung, wenige Kratzer."""
    diff = fetch(cache, "metal_plate_02", "diff").mean(axis=2)
    diff = np.asarray(Image.fromarray((diff * 255).astype(np.uint8)).resize((S, S), Image.LANCZOS), np.float32) / 255
    diff = diff / diff.mean()
    grain = noise(256, seed=1)
    cloud = noise(5, octaves=3, seed=2)
    scr = scratches(70, 3)
    col = 0.75 + 0.2 * (diff - 1) + 0.3 * (cloud - 0.5) + 0.16 * (grain - 0.5) + 1.0 * scr ** 1.5
    rough = 0.33 + 0.2 * (cloud - 0.5) + 0.12 * (grain - 0.5) - 0.12 * scr
    return pack(factor(col), slope(grain * 0.25 + scr * 0.6, 0.5), rough)


def klinge(_):
    """Klinge: quer geschliffen (Riefen laufen entlang u), ein paar Kratzer längs."""
    lines = noise(6, 256, seed=11) * 0.6 + noise(3, 512, seed=12) * 0.4
    scr = scratches(45, 13, np.pi / 2, 1.0)
    cloud = noise(4, octaves=3, seed=14)
    col = 0.8 + 0.35 * (lines - 0.5) + 0.2 * (cloud - 0.5) + 0.25 * scr
    return pack(factor(col), slope(lines * 0.5 + scr * 0.5, 0.7), 0.26 + 0.16 * (lines - 0.5) + 0.16 * (cloud - 0.5))


def griff(_):
    """Griffstück: versetzte kleine Pyramiden, oben etwas blank gegriffen."""
    n = 16
    y, x = np.mgrid[0:S, 0:S] / S * n
    a, b = (x + y) % 1.0, (x - y) % 1.0
    h = np.minimum(np.minimum(a, 1 - a), np.minimum(b, 1 - b)) * 2
    h = np.clip(h * 1.5, 0, 0.9)
    wear = noise(4, octaves=3, seed=21)
    col = 0.55 + 0.5 * h + 0.2 * (wear - 0.5) + 0.08 * noise(256, seed=22)
    return pack(factor(col), slope(h, 3.2), 0.78 - 0.24 * h * (0.4 + wear))


def kunststoff(_):
    """Matter Kunststoff mit feiner Narbung."""
    h = noise(170, seed=31) * 0.6 + noise(90, seed=32) * 0.4
    cloud = noise(4, octaves=3, seed=33)
    scr = scratches(30, 34)
    return pack(factor(0.7 + 0.2 * (h - 0.5) + 0.2 * (cloud - 0.5) + 0.3 * scr), slope(h, 0.8), 0.56 + 0.16 * (cloud - 0.5) - 0.1 * scr)


def holz(cache):
    """Geöltes Nussholz (Poly Haven, CC0), Maserung entlang v."""
    name = "black_walnut_veneer_01"
    diff, rough = (np.asarray(Image.fromarray((fetch(cache, name, k) * 255).astype(np.uint8)).resize((S, S), Image.LANCZOS), np.float32) / 255
                   for k in ("diff", "rough"))
    diff, rough = np.rot90(diff), np.rot90(rough)
    lin = to_linear(diff)
    lin = (lin / lin.mean(axis=(0, 1))) ** 1.7
    pores = noise(200, 8, seed=41)
    dark = np.clip(pores - 0.6, 0, 1) * 2.5
    lin = lin * (1 - 0.5 * np.clip(dark, 0, 1))[:, :, None]
    return pack(factor(lin), slope(lin.mean(axis=2) * 0.4 - dark * 0.3, 0.8), 0.34 + 0.5 * (rough[:, :, 1] - rough[:, :, 1].mean()) + 0.3 * dark)


def gummi(_):
    h = noise(128, seed=51)
    return pack(factor(0.7 + 0.12 * (h - 0.5) + 0.2 * (noise(5, octaves=3, seed=52) - 0.5)), slope(h, 0.6), 0.82)


CREAM, RED, INK, GOLD = (240, 229, 200), (158, 30, 28), (44, 26, 20), (196, 150, 62)


def paper(im, seed, wear=0.12):
    """Papier: Fasern, leichte Flecken; liefert (Farbe linear, Neigung, Rauheit)."""
    a = np.asarray(im.convert("RGB").resize((S, S), Image.LANCZOS), np.float32) / 255
    f = noise(220, 90, seed=seed)
    c = noise(5, octaves=4, seed=seed + 1)
    a = np.clip(a * (1 - wear * 0.5 * (f - 0.5) - wear * np.clip(c - 0.45, 0, 1) * 1.6)[:, :, None], 0, 1)
    return a, slope(f * 0.4 + c * 2.0, 0.4), 0.62 + 0.2 * (f - 0.5)


def gold_rough(a, rough):
    """Goldfarbe glänzt, Papier nicht."""
    d = np.abs(a - np.array(GOLD, np.float32) / 255).sum(axis=2)
    return np.where(d < 0.25, 0.3, rough)


def etikett(_):
    """Etikett der erfundenen Brauerei „Büdchenbräu“ (steht auch auf dem Getränkekasten)."""
    k = 2
    im = Image.new("RGB", (S * k, S * k), CREAM)
    d = ImageDraw.Draw(im)
    w = S * k
    d.rectangle([0, 0, w, 40 * k], fill=RED)
    d.rectangle([0, w - 40 * k, w, w], fill=RED)
    for y in (46, S - 50):
        d.rectangle([0, y * k, w, (y + 4) * k], fill=GOLD)
    # Büdchen mit Markise, darüber zwei schlichte Giebel
    cx, cy = w / 2, 150 * k
    d.ellipse([cx - 92 * k, cy - 92 * k, cx + 92 * k, cy + 92 * k], fill=GOLD)
    d.ellipse([cx - 86 * k, cy - 86 * k, cx + 86 * k, cy + 86 * k], fill=RED)
    d.ellipse([cx - 78 * k, cy - 78 * k, cx + 78 * k, cy + 78 * k], outline=CREAM, width=2 * k)
    b = [cx - 46 * k, cy - 8 * k, cx + 46 * k, cy + 44 * k]
    d.rectangle(b, fill=CREAM)
    d.rectangle([cx - 36 * k, cy + 2 * k, cx + 12 * k, cy + 26 * k], fill=INK)
    d.rectangle([cx + 20 * k, cy + 2 * k, cx + 38 * k, cy + 44 * k], fill=INK)
    for i in range(3):
        d.rectangle([cx - (32 - i * 14) * k, cy + 10 * k, cx - (24 - i * 14) * k, cy + 25 * k], fill=GOLD)
    n = 8
    for i in range(n):
        x0 = cx - 54 * k + i * 108 * k / n
        x1 = x0 + 108 * k / n
        col = CREAM if i % 2 else GOLD
        d.rectangle([x0, cy - 32 * k, x1, cy - 10 * k], fill=col)
        d.pieslice([x0, cy - 17 * k, x1, cy - 3 * k], 0, 180, fill=col)
    d.polygon([(cx - 54 * k, cy - 32 * k), (cx + 54 * k, cy - 32 * k), (cx + 40 * k, cy - 46 * k), (cx - 40 * k, cy - 46 * k)], fill=CREAM)
    center(d, cx, 290 * k, "Büdchenbräu", font("Condensed-ExtraBoldItalic", 88 * k), RED)
    d.line([(60 * k, 338 * k), (452 * k, 338 * k)], fill=GOLD, width=3 * k)
    center(d, cx, 376 * k, "KÖLSCH", font("Condensed-Bold", 62 * k), INK, 14 * k)
    center(d, cx, 426 * k, "AUS DER SÜDSTADT · FRISCH VOM ECK", font("Condensed-SemiBold", 21 * k), INK, 2 * k)
    a, n2, r = paper(im, 61)
    return pack(to_linear(a), n2, gold_rough(a, r))


def rueckseite(_):
    """Oben Halsetikett (0..0.5), unten Rückenetikett mit Kleingedrucktem."""
    k = 2
    im = Image.new("RGB", (S * k, S * k), CREAM)
    d = ImageDraw.Draw(im)
    w = S * k
    h = S * k // 2
    d.rectangle([0, 0, w, h], fill=RED)                    # der Hals zeigt nur die mittlere Hälfte (Zeile 64 bis 192)
    d.rectangle([0, 72 * k, w, 77 * k], fill=GOLD)
    d.rectangle([0, 179 * k, w, 184 * k], fill=GOLD)
    for x in (128, 384):
        center(d, x * k, h / 2, "Büdchenbräu", font("Condensed-ExtraBoldItalic", 49 * k), CREAM)
    y0 = h
    d.rectangle([0, y0, w, y0 + 22 * k], fill=RED)
    center(d, w / 2, y0 + 48 * k, "Büdchenbräu Kölsch", font("Condensed-Bold", 34 * k), RED)
    f = font("SemiCondensed-Medium", 17 * k)
    for i, t in enumerate(["Zutaten: Wasser, Gerstenmalz, Hopfen.", "Kühl und stehend lagern, nicht lange.", "Pfandflasche. Bring se zoröck."]):
        d.text((30 * k, y0 + (78 + i * 24) * k), t, font=f, fill=INK)
    x = 40 * k
    r = np.random.default_rng(7)
    while x < 200 * k:
        b = int(r.integers(2, 7)) * k // 2
        d.rectangle([x, y0 + 164 * k, x + b, y0 + 224 * k], fill=INK)
        x += b + int(r.integers(2, 7)) * k // 2
    d.ellipse([400 * k, y0 + 160 * k, 464 * k, y0 + 224 * k], outline=INK, width=3 * k)
    center(d, 432 * k, y0 + 192 * k, "PFAND", font("Condensed-Bold", 20 * k), INK)
    a, n2, rr = paper(im, 71)
    return pack(to_linear(a), n2, gold_rough(a, rr))


def kronkorken(_):
    """Deckel des Kronkorkens: Lack in Rot und Gold, K in der Mitte, Kratzer vom Kasten."""
    k = 2
    w = S * k
    im = Image.new("RGB", (w, w), GOLD)
    d = ImageDraw.Draw(im)
    c = w / 2
    d.ellipse([c - 200 * k, c - 200 * k, c + 200 * k, c + 200 * k], fill=RED)
    d.ellipse([c - 180 * k, c - 180 * k, c + 180 * k, c + 180 * k], outline=CREAM, width=8 * k)
    center(d, c, c - 6 * k, "B", font("Condensed-ExtraBoldItalic", 300 * k), CREAM)
    a = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255
    scr = scratches(40, 81)
    a = np.clip(a * 0.92 + scr[:, :, None] * 0.4, 0, 1)
    return pack(to_linear(a), slope(scr, 0.5), 0.3 + 0.1 * noise(6, octaves=3, seed=82))


def smudge(seed, prints):
    """Fingerabdrücke und Wischer auf Glas: 0 sauber .. 1 fettig."""
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    out = np.zeros((S, S), np.float32)
    warp = noise(9, octaves=3, seed=seed + 1)
    for (px, py, rot, size, v) in prints:
        dx, dy = (x - px) / size, (y - py) / size
        c, s = np.cos(rot), np.sin(rot)
        u, w = dx * c + dy * s, (-dx * s + dy * c) * 0.72
        rad = np.sqrt(u * u + w * w)
        # Papillarlinien: verzerrte Ringe um einen Kern unterhalb der Mitte
        ring = np.sqrt(u * u + (w * 1.35 + 0.18) ** 2) + 0.12 * np.sin(np.arctan2(w, u) * 2 + 1.0) + 0.1 * (warp - 0.5)
        lines = 0.5 + 0.5 * np.sin(ring * 62.0)
        mask = np.clip((1 - rad) * 4, 0, 1) * (0.45 + 0.55 * noise(14, octaves=2, seed=int(px * 7 + py)))
        out = np.maximum(out, mask * (0.25 + 0.75 * lines) * v)
    im = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(im)
    for _ in range(9):                                    # Wischer
        px, py = r.random(2) * S
        a = r.uniform(-0.9, -0.3)
        ln = r.uniform(90, 230)
        d.line([(px, py), (px + np.cos(a) * ln, py + np.sin(a) * ln)], fill=int(r.uniform(40, 95)), width=int(r.uniform(16, 40)))
    wipe = np.asarray(im.filter(ImageFilter.GaussianBlur(9)), np.float32) / 255
    wipe *= 0.4 + 0.6 * noise(3, 90, seed=seed + 5)
    haze = np.clip(noise(4, octaves=4, seed=seed + 6) - 0.45, 0, 1) * 0.5
    return np.clip(np.maximum(out, wipe) + haze, 0, 1)


PRINTS = [(150, 360, 0.3, 46, 0.9), (330, 300, -0.2, 44, 0.8), (240, 430, 0.1, 48, 1.0), (390, 420, 0.5, 42, 0.6), (120, 120, -0.4, 44, 0.55), (300, 140, 0.2, 40, 0.5)]


def handyglas(_):
    """Rückseite des Handys: dunkles Mattglas mit Fingerabdrücken (Farbe ist ein Faktor)."""
    s = smudge(91, PRINTS)
    g = noise(256, seed=92)
    return pack(factor(0.8 + 0.42 * s + 0.08 * g), FLAT, 0.2 + 0.4 * s + 0.05 * g)


def bildschirm(_):
    """Startbildschirm: Uhr, zwei Nachrichten, Symbole, in den Farben der Anzeige (Petrol und Messing, `ui_style.gd`). Gemalt für 0,083 x 0,181 m, im Feld gestaucht."""
    w, h = 560, 1220
    im = Image.new("RGB", (w, h))
    t = np.linspace(0, 1, h)[:, None, None]
    top, mid, bot = (np.array(c, np.float32) for c in ((7, 20, 22), (18, 92, 90), (199, 159, 110)))
    g = np.where(t < 0.6, top + (mid - top) * t / 0.6, mid + (bot - mid) * (t - 0.6) / 0.4)
    im = Image.fromarray(np.broadcast_to(g, (h, w, 3)).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    # Dächer der Stadt vor dem Abendhimmel, erfunden
    x = 0
    r = np.random.default_rng(5)
    while x < w:
        b = int(r.integers(46, 90))
        y = h - int(r.integers(190, 330))
        d.polygon([(x, h), (x, y), (x + b / 2, y - int(r.integers(10, 46))), (x + b, y), (x + b, h)], fill=(8, 26, 29, 255))
        for k in range(3):
            if r.random() < 0.6:
                d.rectangle([x + 12, y + 20 + k * 40, x + 24, y + 38 + k * 40], fill=(255, 196, 110, 255))
        x += b
    white = (255, 255, 255, 255)
    d.text((40, 42), "21:47", font=font("SemiCondensed-SemiBold", 34), fill=white, anchor="lm")
    d.rounded_rectangle([w - 92, 30, w - 44, 54], 6, outline=white, width=3)
    d.rectangle([w - 87, 35, w - 62, 49], fill=white)
    for i in range(4):
        d.rectangle([w - 150 + i * 11, 54 - 6 - i * 6, w - 143 + i * 11, 54], fill=white)
    d.ellipse([w / 2 - 15, 27, w / 2 + 15, 57], fill=(0, 0, 0, 255))
    d.text((w / 2, 200), "21:47", font=font("Condensed-Bold", 190), fill=white, anchor="mm")
    d.text((w / 2, 312), "Freitag, Südstadt", font=font("SemiCondensed-Medium", 42), fill=(255, 255, 255, 235), anchor="mm")
    for i, (name, msg, col) in enumerate([("Hein", "Komm ens vorbei.", (199, 159, 110)), ("Kunde, Eck", "Bes du noch do?", (157, 186, 182))]):
        y = 400 + i * 150
        d.rounded_rectangle([28, y, w - 28, y + 130], 30, fill=(7, 20, 22, 212))
        d.ellipse([50, y + 28, 124, y + 102], fill=col + (255,))
        d.text((87, y + 65), name[0], font=font("Condensed-Bold", 50), fill=(7, 20, 22, 255), anchor="mm")
        d.text((146, y + 42), name, font=font("SemiCondensed-SemiBold", 40), fill=white, anchor="lm")
        d.text((146, y + 90), msg, font=font("SemiCondensed-Medium", 38), fill=(255, 255, 255, 225), anchor="lm")
    for i, col in enumerate([(26, 163, 159), (15, 106, 105), (199, 159, 110), (36, 73, 74)]):
        x0 = 44 + i * 122
        d.rounded_rectangle([x0, h - 170, x0 + 100, h - 70], 26, fill=col + (255,))
        cx, cy = x0 + 50, h - 120
        if i == 0:
            d.rounded_rectangle([cx - 28, cy - 22, cx + 28, cy + 14], 12, fill=white)
            d.polygon([(cx - 14, cy + 10), (cx - 18, cy + 28), (cx + 4, cy + 12)], fill=white)
        elif i == 1:
            d.ellipse([cx - 20, cy - 28, cx + 20, cy + 12], fill=white)
            d.polygon([(cx - 17, cy + 2), (cx + 17, cy + 2), (cx, cy + 32)], fill=white)
            d.ellipse([cx - 7, cy - 15, cx + 7, cy - 1], fill=col + (255,))
        elif i == 2:
            d.rounded_rectangle([cx - 26, cy - 18, cx + 26, cy + 24], 6, fill=white)
            d.arc([cx - 13, cy - 32, cx + 13, cy - 4], 180, 360, fill=white, width=6)
        else:
            d.text((cx, cy), "€", font=font("Condensed-Bold", 70), fill=white, anchor="mm")
    d.rounded_rectangle([w / 2 - 80, h - 26, w / 2 + 80, h - 18], 4, fill=white)
    a = np.asarray(im.convert("RGB").resize((S, S), Image.LANCZOS), np.float32) / 255
    return pack(to_linear(a), FLAT, 0.06 + 0.45 * smudge(95, [(90, 330, 0.2, 40, 0.5), (300, 395, -0.1, 44, 0.8), (420, 250, 0.4, 40, 0.6)]))


def fingerabdruck(_):
    """Für klares Glas (Flasche): Farbe trägt nur die Maske, Rauheit ebenso."""
    s = smudge(101, PRINTS)
    drops = np.zeros((S, S), np.float32)
    r = np.random.default_rng(102)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    for _ in range(150):                                  # Kondenswasser: kleine Tropfen, zum Rand kachelbar gefaltet
        px, py, rad = r.random() * S, r.random() * S, r.uniform(2.5, 9) ** 1.0
        dx = np.abs((x - px + S / 2) % S - S / 2)
        dy = np.abs((y - py + S / 2) % S - S / 2)
        drops = np.maximum(drops, np.sqrt(np.clip(1 - (dx * dx + dy * dy * 0.7) / (rad * rad), 0, 1)) * min(rad / 7, 1))
    lin = np.dstack([s, drops, np.zeros_like(s)])
    return np.clip(lin, 0, 1), np.dstack([slope(drops, 2.2), np.clip(0.05 + 0.5 * s, 0, 1)])


def folie(_):
    """Zerknitterte Folie: lange, dünne Falten kreuz und quer, dazwischen leicht gekippte Flächen (kachelbar)."""
    r = np.random.default_rng(111)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S
    wx, wy = noise(4, octaves=2, seed=113) - 0.5, noise(4, octaves=2, seed=114) - 0.5
    h = np.zeros((S, S), np.float32)
    ridge = np.zeros((S, S), np.float32)
    for k in range(30):                                   # jede Falte: Sägezahn quer zu einer ganzzahligen Richtung, nur stellenweise da
        a, b = 0, 0
        while a == 0 and b == 0:
            a, b = (int(v) for v in r.integers(-4, 5, 2))
        q = (a * x + b * y + r.random() + 0.10 * (wx + wy) * r.uniform(0.5, 2.0)) % 1.0
        cut = r.uniform(0.08, 0.35)
        f = np.where(q < cut, q / cut, (1 - q) / (1 - cut)) / np.hypot(a, b)
        px, py = r.random(2)
        dx, dy = np.abs((x - px + 0.5) % 1 - 0.5), np.abs((y - py + 0.5) % 1 - 0.5)
        m = np.clip(1.25 - (dx * dx + dy * dy) / r.uniform(0.02, 0.12), 0, 1)
        h += f * m * r.uniform(0.4, 1.0)
        ridge = np.maximum(ridge, np.clip(1 - np.abs(q - cut) * np.hypot(a, b) ** -1 * S / 2.2, 0, 1) * m)
    fine = noise(26, octaves=3, seed=112)
    lin = np.dstack([ridge * (0.35 + 0.65 * fine), fine, h / h.max()])
    return np.clip(lin, 0, 1), np.dstack([slope(h * 7.0 + fine * 0.2, 1.1), 0.12 + 0.12 * fine])


def bluete(_):
    """Blüte: kleine Blättchen in versetzten Schuppen, orange Fäden, heller Reif. Farbe ist ein Faktor (die Sorte färbt)."""
    r = np.random.default_rng(121)
    im = Image.new("RGB", (S, S), (70, 78, 60))
    d = ImageDraw.Draw(im)
    for i in range(1500):
        x, y = r.random(2) * S
        a = r.uniform(0, 6.28)
        n = r.uniform(14, 34)
        w = n * r.uniform(0.25, 0.4)
        v = r.uniform(0.55, 1.25)
        col = tuple(int(np.clip(c * v, 0, 255)) for c in (130, 146, 112))
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                X, Y = x + ox, y + oy
                if -40 < X < S + 40 and -40 < Y < S + 40:
                    c, s = np.cos(a), np.sin(a)
                    d.polygon([(X - c * n / 2, Y - s * n / 2), (X - s * w / 2, Y + c * w / 2), (X + c * n / 2, Y + s * n / 2), (X + s * w / 2, Y - c * w / 2)], fill=col)
                    d.line([(X - c * n / 2, Y - s * n / 2), (X + c * n / 2, Y + s * n / 2)], fill=tuple(int(q * 0.7) for q in col), width=1)
    for i in range(90):
        x, y = r.random(2) * S
        a = r.uniform(0, 6.28)
        p = [(x, y)]
        for _ in range(5):
            a += r.uniform(-0.7, 0.7)
            p.append((p[-1][0] + np.cos(a) * 9, p[-1][1] + np.sin(a) * 9))
        d.line(p, fill=(226, 138, 60), width=3)
    a = np.asarray(im, np.float32) / 255
    h = a.mean(axis=2)
    frost = (r.random((S, S)) > 0.965).astype(np.float32)
    frost = np.asarray(Image.fromarray((frost * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255
    lin = to_linear(a) + frost[:, :, None] * 0.7
    return pack(np.clip(lin / lin.mean() * 0.4, 0, 1), slope(h * 1.6, 1.6), 0.75 - 0.4 * frost)


def harz(_):
    """Gepresste Platte: glatt mit Schnittkanten und Bröseln."""
    n = noise(7, octaves=5, seed=131)
    f = noise(140, seed=132)
    cr = scratches(26, 133, 0.0, 0.5, (60, 260))
    return pack(factor(0.7 + 0.5 * (n - 0.5) + 0.3 * (f - 0.5) - 0.35 * cr), slope(n * 1.2 + f * 0.25 - cr * 0.5, 1.4), 0.55 + 0.25 * (n - 0.5))


def krume(_):
    """Mischung: Krümel verschiedener Größe."""
    r = np.random.default_rng(141)
    im = Image.new("RGB", (S, S), (54, 52, 36))
    d = ImageDraw.Draw(im)
    pal = [(132, 134, 84), (106, 112, 66), (150, 136, 92), (92, 78, 52), (168, 160, 118)]
    for i in range(2600):
        x, y = r.random(2) * S
        n = r.uniform(3, 11)
        c = np.array(pal[int(r.integers(0, 5))]) * r.uniform(0.7, 1.2)
        ang = np.sort(r.random(5)) * 6.28
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                if -12 < x + ox < S + 12 and -12 < y + oy < S + 12:
                    d.polygon([(x + ox + np.cos(q) * n, y + oy + np.sin(q) * n * 0.7) for q in ang], fill=tuple(int(np.clip(v, 0, 255)) for v in c))
    a = np.asarray(im, np.float32) / 255
    lin = to_linear(a)
    return pack(np.clip(lin / lin.mean() * 0.4, 0, 1), slope(a.mean(axis=2), 2.4), 0.85)


# --- Zweite Runde: Holzlatte, Ziegel, Stein, Dose, Geld, Tasche, Leder, Kasten ---

def rohholz(cache):
    """Sägeraues, verwittertes Holz (Poly Haven, CC0), Maserung entlang v."""
    diff = fetch(cache, "rough_wood", "diff")
    diff = np.asarray(Image.fromarray((diff * 255).astype(np.uint8)).resize((S, S), Image.LANCZOS), np.float32) / 255
    lin = to_linear(diff)
    lin = (lin / lin.mean(axis=(0, 1))) ** 1.25
    gx = np.abs(np.diff(lin.mean(axis=2), axis=1)).mean()
    gy = np.abs(np.diff(lin.mean(axis=2), axis=0)).mean()
    if gy > gx:                                           # Maserung läuft quer: aufrecht stellen
        lin = np.rot90(lin)
    fibre = noise(180, 6, seed=161)
    lin = lin * (0.8 + 0.4 * fibre)[:, :, None]
    return pack(factor(lin), slope(lin.mean(axis=2) * 0.5 + fibre * 0.4, 1.3), 0.82)


def ziegel(_):
    """Gebrannter Ton: Sandkorn, dunkle Brandflecken, kleine Löcher."""
    grain = noise(230, seed=171) * 0.6 + noise(120, seed=172) * 0.4
    cloud = noise(5, octaves=4, seed=173)
    pits = np.clip(noise(48, octaves=2, seed=174) - 0.66, 0, 1) * 3
    h = np.clip(0.6 + 0.35 * (grain - 0.5) - pits, 0, 1)
    v = 0.7 + 0.35 * (grain - 0.5) + 0.7 * (cloud - 0.5) - 0.5 * np.clip(pits, 0, 1)
    col = np.dstack([v, v * (1 - 0.10 * (cloud - 0.5)), v * (1 - 0.25 * (cloud - 0.5))])
    return pack(factor(col), slope(h, 1.5), 0.9)


def stein(_):
    """Rheinkiesel und Pflasterbruch: Grauwacke mit hellen Adern."""
    grain = noise(200, seed=181) * 0.5 + noise(90, seed=182) * 0.5
    cloud = noise(4, octaves=5, seed=183)
    vein = np.clip(1 - np.abs(noise(3, octaves=3, seed=184) - 0.5) * 70, 0, 1) * np.clip(noise(5, octaves=2, seed=185) * 3 - 1.6, 0, 1)
    v = 0.6 + 0.3 * (grain - 0.5) + 0.6 * (cloud - 0.5) + 0.13 * vein
    return pack(factor(np.dstack([v * 1.02, v, v * 0.95])), slope(grain * 0.5 + cloud * 1.4, 0.9), 0.78 - 0.15 * vein)


def dose(_):
    """Getränkedose der erfundenen „Büdchen-Limo“, einmal rundherum (zwei Schauseiten)."""
    k = 2
    w = S * k
    top, low = (14, 92, 88), (242, 178, 40)
    im = Image.new("RGB", (w, w), top)
    d = ImageDraw.Draw(im)
    for i in range(2):
        cx = (128 + i * 256) * k
        d.ellipse([cx - 118 * k, 250 * k, cx + 118 * k, 486 * k], fill=low)                # Zitronenscheibe
        d.ellipse([cx - 104 * k, 264 * k, cx + 104 * k, 472 * k], fill=(252, 226, 120))
        for j in range(8):
            a = j * np.pi / 4 + 0.2
            p = [(cx + np.cos(a + q) * r0 * k, 368 * k + np.sin(a + q) * r0 * k) for q, r0 in ((0.0, 14), (-0.30, 92), (0.0, 97), (0.30, 92))]
            d.polygon(p, fill=low)
        center(d, cx, 116 * k, "Büdchen", font("Condensed-ExtraBoldItalic", 74 * k), CREAM)
        center(d, cx, 184 * k, "LIMO", font("Condensed-ExtraBoldItalic", 84 * k), low)
        d.line([(cx - 84 * k, 236 * k), (cx + 84 * k, 236 * k)], fill=CREAM, width=3 * k)
    d.rectangle([0, 0, w, 26 * k], fill=(200, 203, 206))
    d.rectangle([0, w - 18 * k, w, w], fill=(200, 203, 206))
    a = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255
    scr = scratches(30, 191)
    a = np.clip(a * (0.96 + 0.08 * noise(200, seed=192))[:, :, None] + scr[:, :, None] * 0.3, 0, 1)
    return pack(to_linear(a), slope(scr, 0.4), 0.24 + 0.1 * noise(6, octaves=3, seed=193))


def geld(_):
    """Spielgeld, kein echter Schein: oben ein Phantasieschein (Zeile 0..256), unten die Kante eines Bündels und die Banderole."""
    k = 2
    w = S * k
    im = Image.new("RGB", (w, w), (196, 206, 178))
    d = ImageDraw.Draw(im)
    dark, mid = (52, 92, 70), (126, 158, 124)
    h = 256 * k
    d.rectangle([12 * k, 12 * k, w - 12 * k, h - 12 * k], outline=dark, width=4 * k)
    for i in range(26):                                   # Guilloche
        p = [(x, h / 2 + np.sin(x / w * np.pi * 6 + i * 0.24) * (20 + i * 3.2) * k) for x in range(24 * k, w - 24 * k, 4 * k)]
        d.line(p, fill=mid, width=k)
    cx = w * 0.5
    d.ellipse([cx - 84 * k, 44 * k, cx + 84 * k, 212 * k], fill=(210, 218, 192), outline=dark, width=4 * k)
    d.rectangle([cx - 44 * k, 118 * k, cx + 44 * k, 176 * k], fill=dark)                    # Büdchen statt Kopf
    d.polygon([(cx - 56 * k, 118 * k), (cx + 56 * k, 118 * k), (cx + 42 * k, 88 * k), (cx - 42 * k, 88 * k)], fill=dark)
    d.rectangle([cx - 32 * k, 130 * k, cx + 14 * k, 154 * k], fill=(210, 218, 192))
    for x in (82, S - 82):
        center(d, x * k, 128 * k, "50", font("Condensed-ExtraBoldItalic", 104 * k), dark)
    center(d, cx, 28 * k, "SPIELGELD", font("Condensed-Bold", 22 * k), dark, 5 * k)
    r = np.random.default_rng(201)
    y = h
    while y < (256 + 170) * k:                            # Schnittkante: viele dünne Lagen
        t = int(r.integers(2, 6))
        v = int(r.integers(120, 226))
        d.rectangle([0, y, w, y + t], fill=(v - 8, v, v - 26))
        y += t
    d.rectangle([0, 426 * k, w, w], fill=(232, 224, 204))
    d.rectangle([0, 434 * k, w, 442 * k], fill=RED)
    d.rectangle([0, 496 * k, w, 504 * k], fill=RED)
    a, n2, rr = paper(im, 202, 0.3)
    return pack(to_linear(a), n2, rr)


def stoff(_):
    """Dichtes Nylongewebe: Leinwandbindung."""
    n = 64
    y, x = np.mgrid[0:S, 0:S] / S * n
    over = (np.floor(x) + np.floor(y)) % 2
    warp = np.sin((x % 1) * np.pi) * (0.5 + 0.5 * np.sin((y % 1) * np.pi))
    weft = np.sin((y % 1) * np.pi) * (0.5 + 0.5 * np.sin((x % 1) * np.pi))
    h = np.where(over > 0.5, warp, weft)
    cloud = noise(4, octaves=4, seed=211)
    return pack(factor(0.45 + 0.45 * h + 0.3 * (cloud - 0.5)), slope(h, 0.9), 0.74 - 0.12 * h)


def leder(cache):
    """Genarbtes Leder (Poly Haven, CC0)."""
    diff, rough = (np.asarray(Image.fromarray((fetch(cache, "leather_white", q) * 255).astype(np.uint8)).resize((S, S), Image.LANCZOS), np.float32) / 255
                   for q in ("diff", "rough"))
    lin = to_linear(diff)
    lin = lin / lin.mean(axis=(0, 1))
    g = lin.mean(axis=2)
    return pack(factor(lin), slope(np.clip(g * 0.5, 0, 1), 1.6), 0.5 + 0.6 * (rough[:, :, 1] - rough[:, :, 1].mean()))


def kasten(_):
    """Schild des Getränkekastens (obere Hälfte), darunter verkratzter roter Kunststoff als Farbe."""
    k = 2
    w = S * k
    im = Image.new("RGB", (w, w), RED)
    d = ImageDraw.Draw(im)
    d.ellipse([8 * k, 8 * k, w - 8 * k, 248 * k], fill=CREAM)
    d.ellipse([20 * k, 18 * k, w - 20 * k, 238 * k], outline=RED, width=5 * k)
    d.ellipse([30 * k, 26 * k, w - 30 * k, 230 * k], outline=GOLD, width=3 * k)
    center(d, w / 2, 116 * k, "Büdchenbräu", font("Condensed-ExtraBoldItalic", 88 * k), RED)
    center(d, w / 2, 182 * k, "KÖLSCH", font("Condensed-Bold", 38 * k), INK, 10 * k)
    center(d, w / 2, 58 * k, "SÜDSTADT", font("Condensed-SemiBold", 24 * k), INK, 6 * k)
    a = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255
    scr = scratches(80, 221)
    cloud = noise(5, octaves=4, seed=222)
    a = np.clip(a * (0.88 + 0.24 * cloud)[:, :, None] + scr[:, :, None] * 0.22, 0, 1)
    return pack(to_linear(a), slope(scr * 0.6 + noise(150, seed=223) * 0.2, 0.7), 0.46 + 0.14 * (cloud - 0.5))


def main():
    cache = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), "/tmp/ph")
    os.makedirs(cache, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    # `--nur=bildschirm` malt nur dieses Feld neu und lässt die anderen Byte für Byte stehen (braucht dann auch keinen Download)
    only = next((a.split("=", 1)[1].split(",") for a in sys.argv[1:] if a.startswith("--nur=")), [])
    color = np.zeros((S * 6, S * 4, 3), np.float32)
    surface = np.zeros((S * 6, S * 4, 3), np.float32)
    if only:
        color, surface = (np.asarray(Image.open(os.path.join(OUT, n + ".png")).convert("RGB"), np.float32) / 255 for n in ("farbe", "flaeche"))
        color, surface = color.copy(), surface.copy()
    for i, name in enumerate(NAMES):
        if only and name not in only:
            continue
        c, f = globals()[name](cache)
        y, x = i // 4 * S, i % 4 * S
        color[y:y + S, x:x + S] = c
        surface[y:y + S, x:x + S] = f
        print("%2d %-14s Mittel (linear) %.2f  Rauheit %.2f" % (i, name, to_linear(c).mean(), f[:, :, 2].mean()))
    for name, data in (("farbe", color), ("flaeche", surface)):
        path = os.path.join(OUT, name + ".png")
        Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)
        print(path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
