"""Bäckerei und Café: Backwaren, Torten, Brotwand, Kuchenvitrine, Ofen, Siebträger, Geschirr (Auftrag 64). Aufruf über build_shop_food.py."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import Polygon

import shopkit
from shopkit import Shop, arc3, disc, fit_text, mix, rot, rrect, seed, srgb, tile_noise

PORZELLAN = "#f1eee6"
MESSING = "#b98f4c"
DUNKEL = "#1d1f22"
OFENSTAHL = "#5a5d61"


# --------------------------------------------------------------------------------------------------- Bilder: Krusten und Torten
def _field(w, h, name, freq, octaves=5):
    n = max(w, h)
    f = tile_noise(n, freq, seed("feld " + name), octaves)
    f = (f - f.min()) / (f.max() - f.min())
    return f[:h, :w]


def _seg_dist(x, y, a, b):
    """Abstand jedes Bildpunkts zur Strecke a-b und Lage darauf (0 bis 1)."""
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    t = np.clip(((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
    return np.hypot(x - ax - t * dx, y - ay - t * dy), t


def _lerp(img, col, m):
    return img + (np.array(srgb(col)) - img) * np.clip(m, 0, 1)[..., None]


def _img(a):
    return Image.fromarray(np.uint8(np.clip(a, 0, 1) * 255))


def _disc(w):
    """Bildkoordinaten −1 bis 1, dazu Radius und Winkel."""
    y, x = np.mgrid[0:w, 0:w]
    x, y = (x + 0.5) / w * 2 - 1, (y + 0.5) / w * 2 - 1
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def crust(w, h, name, dark="#7a4218", gold="#b8742c", pale="#d8a35c", power=2.0, scores=(), score_w=0.10, crumb="#e2b878", flour=0.0, seeds=(), blister=0.5, rings=0):
    """Aufsicht auf Gebackenes: oben dunkel, zum Rand golden, ganz außen blass; Einschnitte (Koordinaten −1 bis 1), Mehl, Saaten."""
    ss = 2
    W, H = w * ss, h * ss
    y, x = np.mgrid[0:H, 0:W]
    x, y = (x + 0.5) / W * 2 - 1, (y + 0.5) / H * 2 - 1
    asp = w / h
    r = (np.abs(x) ** power + np.abs(y) ** power) ** (1 / power)
    n1, n2 = _field(W, H, name, 5), _field(W, H, name + "b", 26, 4)
    t = np.clip(r + (n1 - 0.5) * 0.35, 0, 1.2)
    img = np.ones((H, W, 3)) * np.array(srgb(dark))
    img = _lerp(img, gold, (t - 0.25) / 0.5)
    img = _lerp(img, pale, (t - 0.80) / 0.25)
    img *= (1 + (n2 - 0.5) * 0.30)[..., None]
    if blister:                                             # feine Bläschen
        img = _lerp(img, pale, (n2 - 0.72) * 6 * blister)
        img = _lerp(img, dark, (0.26 - n2) * 5 * blister)
    cut = np.full((H, W), -9.0)
    for line in scores:
        for a, b in zip(line, line[1:]):
            d, tt = _seg_dist(x * asp, y, (a[0] * asp, a[1]), (b[0] * asp, b[1]))
            half = score_w * (1 if len(line) > 2 else np.clip(4 * tt * (1 - tt), 0.12, 1) ** 0.6)
            cut = np.maximum(cut, 1 - d / np.maximum(half * (0.85 + 0.4 * n2), 1e-6))
    if flour:
        m = np.clip((n1 * 0.55 + n2 * 0.45 - (1 - flour) * 0.62) * 5, 0, 1) * np.clip((1.02 - r) * 5, 0, 1)
        if rings:                                           # Rillen vom Gärkorb
            m = m * (0.35 + 0.65 * (np.sin(np.hypot(x, y) * math.pi * 2 * rings + n1) > -0.25))
        img = _lerp(img, "#efe6d4", m * 0.8)
    if scores:
        img = _lerp(img, mix(dark, "#000000", 0.25), np.clip(1 - np.abs(cut) * 4, 0, 1) * 0.6)
        img = _lerp(img, crumb, cut * 3.0)
        img = _lerp(img, mix(crumb, gold, 0.65), (cut > 0) * (n2 > 0.55) * 0.5)
    im = _img(img)
    d = ImageDraw.Draw(im)
    rng = seed("saat " + name)
    for col, count, a, b in seeds:
        for _ in range(count):
            q = math.sqrt(rng.random()) * 0.86
            th = rng.uniform(0, 2 * math.pi)
            sx, sy = np.sign(math.cos(th)) * abs(math.cos(th)) ** (2 / power), np.sign(math.sin(th)) * abs(math.sin(th)) ** (2 / power)
            pts = _ell((q * sx + 1) / 2 * W, (q * sy + 1) / 2 * H, a * ss, b * ss, rng.uniform(0, math.pi), 9)
            c = np.array(srgb(col)) * rng.uniform(0.75, 1.15)
            d.polygon([(px + ss * 0.8, py + ss * 0.8) for px, py in pts], fill=tuple(int(v * 255) for v in np.array(srgb(dark)) * 0.55))
            d.polygon(pts, fill=tuple(int(v) for v in np.clip(c, 0, 1) * 255))
    return im.resize((w, h), Image.LANCZOS)


def _ell(cx, cy, a, b, ph, n=11):
    return [(cx + a * math.cos(k) * math.cos(ph) - b * math.sin(k) * math.sin(ph), cy + a * math.cos(k) * math.sin(ph) + b * math.sin(k) * math.cos(ph))
            for k in np.linspace(0, 2 * math.pi, n)[:-1]]


def _slashes(n, slant, x1=0.72, y1=0.62):
    """n schräge Schnitte über die Länge."""
    return [[(c - slant, y1), (c + slant, -y1)] for c in (-x1 + 2 * x1 * (k + 0.5) / n for k in range(n))]


def _rgb(c, k=1.0):
    return tuple(int(max(0, min(1, v * k)) * 255) for v in srgb(c))


def _layers(name, rows, w=110, h=80, right=None):
    """Schnittfläche einer Torte: Schichten von unten (Farbe, Anteil), rechts der Rand (Farbe)."""
    n1, n2 = _field(w, h, name, 9), _field(w, h, name + "b", 40, 3)
    img = np.zeros((h, w, 3))
    total = sum(r[1] for r in rows)
    edge = h * 1.0
    for col, part in rows:
        top = edge - h * part / total
        y = np.arange(h)[:, None] + (n1 - 0.5) * 4
        m = (y >= top - 3) & (y <= edge + 3)
        crumbly = 0.10 if srgb(col)[2] > 0.7 else 0.4
        img = np.where(m[..., None], np.array(srgb(col)) * (1 + (n2 - 0.5) * crumbly)[..., None], img)
        edge = top
    if right:
        img[:, int(w * 0.965):] = srgb(right)
    img[0:2] = np.array(srgb(rows[-1][0]))
    return _img(img)


def _paper(im, name, k=0.16):
    """Knicke und Fasern auf ein flaches Bild legen."""
    w, h = im.size
    im.paste(_img(np.asarray(im, float) / 255 * (1 - k / 2 + k * _field(w, h, name, 6, 5))[..., None]))


def cells(s):
    # Brote
    s.put("brot_oval", crust(256, 150, "oval", dark="#6e3a16", gold="#a9682a", scores=_slashes(4, 0.16), score_w=0.13, flour=0.42))
    s.put("brot_rund", crust(200, 200, "rund", dark="#5d3013", gold="#96571f", pale="#c08a4a", scores=[[(-0.6, 0.05), (0.6, -0.05)], [(-0.05, -0.6), (0.05, 0.6)]], score_w=0.10, flour=0.62, rings=5))
    s.put("brot_kasten", crust(240, 110, "kasten", dark="#7b421a", gold="#a96a2c", pale="#b57a3a", power=5, scores=[[(-0.8, 0.03), (-0.3, -0.05), (0.25, 0.05), (0.8, -0.02)]], score_w=0.13, crumb="#d3a262"))
    s.put("brot_korn", crust(240, 110, "korn", dark="#4e2a14", gold="#6f4120", pale="#8a5a30", power=5, crumb="#a07040", blister=0.2,
                             seeds=[("#d2bd8a", 210, 4.6, 2.2), ("#5a3a22", 260, 2.6, 1.4), ("#8d9a5a", 60, 5.5, 2.8), ("#e3d3a6", 170, 2.0, 1.2)]))
    s.put("baguette", crust(360, 60, "baguette", dark="#a25f22", gold="#c5853a", pale="#dcab64", power=4, scores=_slashes(5, 0.10, 0.86, 0.5), score_w=0.20, crumb="#edcf98", flour=0.25))
    # Brötchen
    s.put("br_schnitt", crust(100, 80, "schnitt", dark="#b26c28", gold="#cf924a", pale="#e0b577", scores=[[(-0.85, 0.04), (0.85, -0.04)]], score_w=0.26, crumb="#f0d6a4"))
    s.put("br_rund", crust(90, 90, "bruda", dark="#b9722c", gold="#d29a50", pale="#e2ba7e", scores=[[(0, 0), (0.75 * math.sin(a), 0.75 * math.cos(a))] for a in np.linspace(0, 2 * math.pi, 6)[:-1]],
                           score_w=0.09, crumb="#c98f4a", flour=0.2))
    s.put("br_mohn", crust(116, 116, "mohn", dark="#b56f2c", gold="#cb8e48", pale="#dfb274", seeds=[("#2b2b30", 560, 1.9, 1.5), ("#4d4d54", 180, 1.8, 1.4)]))
    s.put("br_korn", crust(116, 116, "bkorn", dark="#6b3c1a", gold="#8d5828", pale="#a9743c", seeds=[("#d8c492", 90, 3.6, 1.8), ("#54361f", 130, 2.0, 1.1), ("#7d8c4c", 26, 4.2, 2.1), ("#efe2ba", 90, 1.7, 1.0)]))
    s.put("br_kaese", crust(100, 84, "kaese", dark="#c97a22", gold="#e5a93c", pale="#dfae6a", blister=1.6, crumb="#f2c65a", seeds=[("#a5561a", 26, 3.6, 2.8), ("#f7d77e", 60, 5.0, 2.0)]))
    s.put("muffin", crust(80, 80, "muffin", dark="#4c2a18", gold="#5f361e", pale="#7a4a28", blister=0.8, seeds=[("#24130c", 34, 3.6, 2.8)]))
    s.put("muffin_hell", crust(80, 80, "muffinh", dark="#bd7a30", gold="#d7a052", pale="#e2b570", blister=0.8, seeds=[("#39406e", 22, 4.0, 3.6), ("#e9cf96", 40, 3.2, 2.2)]))
    s.put("berliner", crust(80, 80, "berliner", dark="#a3581f", gold="#a85f24", pale="#b8722f", flour=1.25, blister=0.2))
    # Streuselschnecke: Spirale, Streusel, Zuckerguss
    w = 150
    a = np.asarray(crust(w, w, "schnecke", dark="#b87430", gold="#cc8f46", pale="#dba85e", blister=0.3), float) / 255
    x, y, r, th = _disc(w)
    groove = np.abs(((r * 3.4 - th / (2 * math.pi)) % 1.0) - 0.5)
    a = _lerp(a, "#6b3a17", (0.10 - groove) * 9)
    st = _field(w, w, "streusel", 22, 3)
    a = _lerp(a, "#f1d79c", (st - 0.56) * 9 * (r < 0.9))
    im = _img(a)
    d = ImageDraw.Draw(im)
    rng = seed("guss")
    pts = [((1 + 0.8 * math.sin(t * 38.0) * (0.75 + 0.2 * rng.random())) / 2 * w, (0.08 + 0.84 * t) * w) for t in np.linspace(0, 1, 120)]
    d.line(pts, fill="#fbf6ea", width=4, joint="curve")
    s.put("schnecke", im)
    # Blechkuchen: Butterkuchen mit Mandeln, Streuselkuchen mit Kirschen
    a = np.asarray(crust(256, 176, "butter", dark="#c98a36", gold="#dda64c", pale="#e3b566", power=9, blister=0.7), float) / 255
    n = _field(256, 176, "butterloch", 13, 3)
    a = _lerp(a, "#f2d27a", (n - 0.68) * 7)
    im = _img(_lerp(a, "#a2621f", (0.22 - n) * 6))
    d = ImageDraw.Draw(im)
    rng = seed("mandel")
    for _ in range(170):
        q = _ell(rng.uniform(4, 252), rng.uniform(4, 172), 7, 3.4, rng.uniform(0, math.pi))
        d.polygon([(u + 1.2, v + 1.4) for u, v in q], fill=_rgb("#9a5f22"))
        d.polygon(q, fill=_rgb("#f3dfae", rng.uniform(0.82, 1.02)), outline=_rgb("#c98d45"))
    for _ in range(500):
        d.point((rng.uniform(0, 256), rng.uniform(0, 176)), fill="#fffaf0")
    s.put("butterkuchen", im)
    a = np.asarray(crust(256, 176, "streuselk", dark="#d29a4a", gold="#dfae62", pale="#e6bd78", power=9, blister=0.2), float) / 255
    n, q = _field(256, 176, "strk", 24, 3), _field(256, 176, "strk2", 9, 3)
    a = _lerp(a, "#7a1524", (0.40 - n) * 9)
    a = _lerp(a, "#f3dca4", (n - 0.55) * 6) * (0.92 + 0.16 * q)[..., None]
    s.put("streuselkuchen", _img(a))
    # Donuts von oben (Ringbild)
    for name, icing, sprinkle in (("donut_rosa", "#ec8fa6", ("#ffffff", "#f6d04a", "#6fc3d9", "#c93a55")), ("donut_schoko", "#3b2015", ("#f3e6cf", "#e9b75a", "#d9707f"))):
        w = 110
        x, y, r, th = _disc(w)
        a = np.ones((w, w, 3)) * np.array(srgb("#c98a42")) * (0.9 + 0.25 * _field(w, w, name, 12, 4))[..., None]
        im = _img(_lerp(a, icing, (0.90 + 0.05 * np.sin(th * 5 + 1) + 0.03 * np.sin(th * 9) - r) * 22))
        d = ImageDraw.Draw(im)
        rng = seed(name)
        for _ in range(60):
            q, t, p = rng.uniform(0.42, 0.80), rng.uniform(0, 6.28), rng.uniform(0, 3.14)
            cx, cy = (1 + q * math.cos(t)) / 2 * w, (1 + q * math.sin(t)) / 2 * w
            d.line([(cx, cy), (cx + 6 * math.cos(p), cy + 6 * math.sin(p))], fill=sprinkle[rng.integers(len(sprinkle))], width=2)
        s.put(name, im)
    # Torten: Oberseiten
    w = 150
    x, y, r, th = _disc(w)
    a = np.ones((w, w, 3)) * np.array(srgb("#f6eee0")) * (0.94 + 0.12 * _field(w, w, "sahne", 8))[..., None]
    s.put("torte_sahne", _img(_lerp(a, "#e3d4ba", 0.55 * (np.sin(r * 26 + th) > 0.7))))
    im = _img(np.ones((w, w, 3)) * np.array(srgb("#f2e9da")) * (0.94 + 0.12 * _field(w, w, "kirsch", 8))[..., None])
    d = ImageDraw.Draw(im)
    rng = seed("raspel")
    for _ in range(230):
        q, t, p = math.sqrt(rng.random()) * 0.70, rng.uniform(0, 6.28), rng.uniform(0, 3.14)
        cx, cy = (1 + q * math.cos(t)) / 2 * w, (1 + q * math.sin(t)) / 2 * w
        d.line([(cx, cy), (cx + 9 * math.cos(p), cy + 9 * math.sin(p))], fill=_rgb("#3a1d12", rng.uniform(0.7, 1.3)), width=3)
    s.put("torte_kirsch", im)
    s.put("torte_kaese", crust(150, 150, "kaesekuchen", dark="#cf9040", gold="#e9bd6c", pale="#f3d998", blister=0.2))
    im = Image.new("RGB", (w * 2, w * 2), _rgb("#e8c98a"))     # Obsttorte: Kreise aus Beeren unter Guss
    d = ImageDraw.Draw(im)
    for rr, n, cols, size in ((118, 26, ("#c2203a", "#a81630"), 17), (88, 20, ("#e7a63a", "#f0bd58"), 16), (60, 14, ("#33335f", "#26264c"), 14), (34, 8, ("#8fae3c", "#a5c04e"), 15), (0, 1, ("#c2203a",), 18)):
        for i in range(n):
            t = 2 * math.pi * i / n
            cx, cy, c = w + rr * math.cos(t), w + rr * math.sin(t), cols[i % len(cols)]
            d.ellipse((cx - size, cy - size, cx + size, cy + size), fill=_rgb(c, 0.6))
            d.ellipse((cx - size + 2, cy - size + 1, cx + size - 3, cy + size - 4), fill=_rgb(c))
            d.ellipse((cx - size * 0.55, cy - size * 0.6, cx - size * 0.1, cy - size * 0.25), fill=_rgb(mix(c, "#ffffff", 0.65)))
    s.put("torte_obst", im.resize((w, w), Image.LANCZOS))
    # Torten: Schnitte
    s.put("schnitt_sahne", _layers("ss", [("#e3bd76", 1.2), ("#d8455a", 0.3), ("#f8f1e4", 0.7), ("#e3bd76", 1.0), ("#f8f1e4", 0.7), ("#e3bd76", 0.8), ("#f8f1e4", 0.6)], right="#f8f1e4"))
    s.put("schnitt_kirsch", _layers("sk", [("#3b2014", 1.0), ("#8e1326", 0.45), ("#f6eee0", 0.7), ("#3b2014", 0.8), ("#f6eee0", 0.8), ("#3b2014", 0.7), ("#f6eee0", 0.6)], right="#f6eee0"))
    s.put("schnitt_kaese", _layers("sq", [("#b7772f", 0.5), ("#f3dfa6", 3.4), ("#c58438", 0.35)], right="#bb7a32"))
    s.put("schnitt_obst", _layers("so", [("#c48a45", 0.7), ("#f1d793", 1.4), ("#c2354a", 0.9)], right="#c48a45"))
    s.put("schnitt_hefe", _layers("hefe", [("#d9ad62", 0.3), ("#edd296", 2.0), ("#d79c45", 0.4)], w=100, h=40))
    # Schilder am Brotregal
    for k, t in enumerate(("Roggenmisch  4,60", "Bauernlaib  5,20", "Kornkruste  4,90", "Kasten  3,80", "Weizen  3,40", "Brötchen  0,45", "Mohn  0,60", "Körner  0,70", "Baguette  2,40", "Vollkorn  4,70")):
        im, d = s.cell(f"brotschild_{k}", 150, 40, "#24211e")
        d.rectangle((2, 2, 147, 37), outline="#8d7a5c")
        fit_text(d, (8, 5, 142, 35), t, "script", "#f4ead2")
    # Tüten und Papier
    im, d = s.cell("brottuete", 150, 220, "#c99c66")
    _paper(im, "tuete")
    d = ImageDraw.Draw(im)
    fit_text(d, (12, 62, 138, 100), "Brot & Brötchen", "script", "#5b3216")
    fit_text(d, (20, 104, 130, 122), "jeden Morgen frisch", "condensed", "#5b3216")
    for q in range(5):                                       # Ähre
        for sx in (-1, 1):
            d.polygon(_ell(75 + sx * 8, 146 + q * 11, 8, 4, 1.1 * sx + (0 if sx > 0 else math.pi)), fill="#5b3216")
    d.line((75, 138, 75, 212), fill="#5b3216", width=3)
    # Café: Zifferblätter, Schilder, Etiketten
    im, d = s.cell("manometer", 100, 100, "#f4f1e6")
    d.ellipse((2, 2, 98, 98), outline="#222222", width=3)
    ray = lambda a, r0, r1, c, wd: d.line([(50 + r0 * math.cos(a), 50 + r0 * math.sin(a)), (50 + r1 * math.cos(a), 50 + r1 * math.sin(a))], fill=c, width=wd)
    for k in range(13):
        ray(math.radians(140 + k * 260 / 12), 30 if k % 3 == 0 else 36, 42, "#c22a22" if k > 9 else "#222222", 4 if k % 3 == 0 else 2)
    ray(math.radians(140 + 260 * 0.6), -8, 33, "#c22a22", 4)
    d.ellipse((44, 44, 56, 56), fill="#222222")
    fit_text(d, (36, 68, 64, 80), "BAR", "condensed", "#222222")
    im, d = s.cell("maschinenschild", 260, 60, "#1c1d1f")
    fit_text(d, (10, 6, 250, 54), "Nachtschicht", "script", "#d9b36a")
    im, d = s.cell("brueh_tasten", 120, 40, "#151618")
    for k in range(5):
        d.ellipse((6 + k * 23, 12, 22 + k * 23, 28), fill="#e9e6da" if k != 1 else "#7dff9a", outline="#55585c")
    im = Image.new("RGB", (96, 96), _rgb("#7a4420"))           # Milchschaum mit Blatt
    d = ImageDraw.Draw(im)
    d.ellipse((4, 4, 92, 92), fill=_rgb("#a9693a"))
    for k in range(6):
        q = 34 - k * 5
        d.arc((48 - q, 14 + k * 9, 48 + q, 14 + k * 9 + q * 1.1), 20, 160, fill=_rgb("#f7ead4"), width=5)
    d.polygon([(48, 90), (40, 60), (48, 66), (56, 60)], fill=_rgb("#f7ead4"))
    s.put("milchschaum", im.filter(ImageFilter.GaussianBlur(1.1)))
    s.put("crema", _img(np.ones((64, 64, 3)) * np.array(srgb("#8a4d1e")) * (0.7 + 0.7 * _field(64, 64, "crema", 6, 5))[..., None]))
    im = Image.new("RGB", (128, 128), _rgb("#1c0e07"))          # Kaffeebohnen
    d = ImageDraw.Draw(im)
    rng = seed("bohnen")
    for _ in range(420):
        cx, cy, ph, c = rng.uniform(-4, 132), rng.uniform(-4, 132), rng.uniform(0, math.pi), rng.uniform(0.75, 1.25)
        d.polygon(_ell(cx + 1, cy + 1, 8, 5.4, ph), fill=_rgb("#160a05"))
        d.polygon(_ell(cx, cy, 7.6, 5, ph), fill=_rgb("#4a2814", c))
        d.polygon(_ell(cx - 1, cy - 1, 5, 2.4, ph), fill=_rgb("#6b3f22", c))
        d.line([(cx - 6 * math.cos(ph), cy - 6 * math.sin(ph)), (cx + 6 * math.cos(ph), cy + 6 * math.sin(ph))], fill=_rgb("#241208"), width=2)
    s.put("bohnen", im)
    for k, (t, sub, bg, fg) in enumerate((("Hinterhof", "Espresso · dunkel geröstet", "#22201e", "#e9d3a0"), ("Morgenrot", "Filterkaffee · mild", "#b5533a", "#fbeed6"), ("Fünf Uhr", "Hausmischung", "#d8c7a4", "#3a2a1c"))):
        im, d = s.cell(f"bohnentuete_{k}", 120, 170, bg)
        _paper(im, t, 0.10)
        d = ImageDraw.Draw(im)
        d.rectangle((14, 44, 106, 132), outline=fg, width=2)
        fit_text(d, (20, 50, 100, 84), t, "jugend", fg)
        fit_text(d, (20, 90, 100, 102), sub, "sans", fg)
        d.ellipse((50, 106, 70, 128), fill=fg)
        d.line((60, 107, 60, 127), fill=bg, width=3)
        fit_text(d, (30, 142, 90, 156), "500 g", "condensed", fg)
    for k, (t, c) in enumerate((("Vanille", "#e3c36b"), ("Karamell", "#b5662a"), ("Haselnuss", "#7a4a2a"), ("Minze", "#4f9a72"))):
        im, d = s.cell(f"sirup_{k}", 160, 90, "#f5efe0")
        d.rectangle((0, 0, 160, 16), fill=c)
        d.rectangle((0, 76, 160, 90), fill=c)
        fit_text(d, (30, 20, 130, 54), t, "serif", "#33251a")
        fit_text(d, (40, 56, 120, 70), "Kaffeesirup", "sans", c)
    im = _img(np.ones((200, 200, 3)) * np.array(srgb("#c3a470")) * (0.85 + 0.3 * _field(200, 200, "sack", 60, 2))[..., None])
    d = ImageDraw.Draw(im)
    fit_text(d, (20, 40, 180, 84), "ROHKAFFEE", "condensed", "#4a2f1c")
    fit_text(d, (40, 92, 160, 116), "60 kg  LOS 27", "condensed", "#4a2f1c")
    d.polygon(_ell(100, 154, 28, 19, 1.1), fill=_rgb("#4a2f1c"))
    d.line((90, 132, 96, 150, 104, 158, 110, 176), fill=_rgb("#c3a470"), width=5)
    s.put("sack", im)
    im, d = s.cell("ofen_anzeige", 120, 44, "#0a0c0d")
    fit_text(d, (6, 4, 66, 40), "230°", "condensed", "#ff8a3a")
    fit_text(d, (76, 8, 114, 36), "08:40", "condensed", "#ff8a3a")
    im, d = s.cell("becher_togo", 200, 90, "#2c3a34")
    fit_text(d, (60, 14, 140, 52), "Heiß!", "script", "#f0e2c4")
    fit_text(d, (62, 56, 138, 70), "zum Mitnehmen", "sans", "#f0e2c4")


# --------------------------------------------------------------------------------------------------- Formen
def loft(p, mat, rings, col=(1, 1, 1), uv=None, cell=None, caps=(False, False), up=False, away=None):
    """Haut über Ringe gleicher Punktzahl, weich gerechnet. `cell` + `uv` (0 bis 1 im Bild, v nach unten) = Bild, `up` = erster Ring ist ein Pol.
    `away` = Punkt, von dem die Normalen wegzeigen (sonst die Mitte jedes Rings)."""
    q = np.asarray(rings, float)
    m, n = q.shape[:2]
    pos = q.reshape(-1, 3)
    tri = np.array([t for i in range(m - 1) for k in range(n) for t in
                    ((i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n), (i * n + k, (i + 1) * n + (k + 1) % n, (i + 1) * n + k))])
    nrm = np.zeros_like(pos)
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    for k in range(3):
        np.add.at(nrm, tri[:, k], g)
    if up:
        nrm[:n] = nrm[:n].sum(axis=0)
    mid = np.asarray(away, float) if away is not None else (pos.mean(axis=0) if up else q.mean(axis=1).repeat(n, axis=0))
    if (nrm * (pos - mid)).sum() < 0:
        nrm = -nrm
    col = np.asarray(col, float)
    c = np.tile(col, (len(pos), 1)) if col.ndim == 1 else col.reshape(-1, 3)
    layer = uvs = None
    if cell:
        layer, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
        uvs = np.asarray(uv, float).reshape(-1, 2) * (uw, vh) + (u0, v0)
    p.add(mat, pos, nrm, tri, c, uv=uvs, layer=layer)
    for on, i, s in ((caps[0], 0, 1), (caps[1], m - 1, -1)):
        if on:
            cc = q[i].mean(axis=0)
            nn = cc - q[(i + s) % m].mean(axis=0)
            p.add(mat, np.vstack([cc[None], q[i]]), [nn] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], c.reshape(m, n, 3)[i].mean(axis=0),
                  uv=None if uvs is None else np.vstack([uvs.reshape(m, n, 2)[i].mean(axis=0)[None], uvs.reshape(m, n, 2)[i]]), layer=layer)


def _super(seg, e, off=0.0):
    """Umriss als Superellipse: e = 1 rund, kleiner = kastiger."""
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False) + off
    c, s = np.cos(a), np.sin(a)
    return np.sign(c) * np.abs(c) ** e, np.sign(s) * np.abs(s) ** e


def bun(p, cell, c, size, turn=None, tone=1.0, seg=10, rings=3, e=1.0, belly=0.38, foot=0.78, name="", rough=0.05, mat="essen"):
    """Gebackenes mit Aufsicht aus dem Bild: `size` = (Breite x, Höhe, Tiefe z), `c` = Mitte unten, `e` < 1 = kastiger."""
    rng = seed(p.name + name + str(c))
    sx, sz = _super(seg, e, 0.2)
    bump = 1 + rough * np.sin(np.arange(seg) * 2 * math.pi / seg * rng.integers(2, 5) + rng.uniform(0, 6))
    w, h, d = size[0] / 2, size[1], size[2] / 2
    prof = [(0.0, h)]
    for i in range(1, rings + 1):
        ph = math.pi / 2 * i / rings
        prof.append((math.sin(ph) ** (0.9 if e == 1.0 else 0.7), belly * h + (1 - belly) * h * math.cos(ph)))
    prof.append((foot, 0.0))
    rows = [np.column_stack([sx * bump * w * r, np.full(seg, y), sz * bump * d * r]) for r, y in prof]
    m = min(w, d)                                                # Bild nach der Länge über die Kruste verteilt: Seiten ziehen keine Schlieren
    way = np.concatenate([[0], np.cumsum([math.hypot((b[0] - a[0]) * m, b[1] - a[1]) for a, b in zip(prof, prof[1:])])])
    uvs = way / way[-1] * 0.495
    q = np.array(rows)
    if turn is not None:
        q = q @ np.asarray(turn).T
    col = np.full((rings + 2, seg, 3), float(tone))
    col[-1] *= 0.72
    loft(p, mat, q + np.asarray(c, float), np.minimum(col, 1.0), uv=[np.column_stack([0.5 + sx * u, 0.5 + sz * u]) for u in uvs], cell=cell, up=True)


def pie(p, mat, c, r, a0, a1, seg=24, cell=None, color=(1, 1, 1)):
    """Kreisausschnitt, schaut nach oben; Bild von oben."""
    n = max(3, int(round(seg * abs(a1 - a0) / 360)))
    a = np.radians(np.linspace(a0, a1, n + 1))
    pts = np.vstack([[(0, 0, 0)], np.column_stack([r * np.sin(a), np.zeros(n + 1), r * np.cos(a)])])
    layer = uv = None
    if cell:
        layer, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
        uv = np.column_stack([0.5 + pts[:, 0] / r * 0.49, 0.5 + pts[:, 2] / r * 0.49]) * (uw, vh) + (u0, v0)
    p.add(mat, pts + np.asarray(c, float), [(0, 1, 0)] * len(pts), [(0, k + 1, k + 2) for k in range(n)], color, uv=uv, layer=layer)


def strip(p, mat, prof, x0, x1, color, nx=1, flip=False):
    """Fläche aus einem Zug (z, y), der entlang x läuft; Vorderseite rechts vom Zug (unten nach oben gezogen schaut sie nach +z)."""
    pr = np.asarray(prof, float)
    d = np.gradient(pr, axis=0)
    n = np.column_stack([d[:, 1], -d[:, 0]]) * (-1 if flip else 1)
    xs = np.linspace(x0, x1, nx + 1)
    m = len(pr)
    tri = [t for i in range(nx) for k in range(m - 1) for t in ((i * m + k, i * m + k + 1, (i + 1) * m + k + 1), (i * m + k, (i + 1) * m + k + 1, (i + 1) * m + k))]
    p.add(mat, [(x, y, z) for x in xs for z, y in pr], [(0, b, a) for _ in xs for a, b in n], tri, color)


def curve(pts, n):
    """Glatte Kurve durch Punkte (Catmull-Rom)."""
    q = np.asarray(pts, float)
    q = np.vstack([2 * q[0] - q[1], q, 2 * q[-1] - q[-2]])
    out, m = [], len(q) - 3
    for t in np.linspace(0, m, n):
        i = min(int(t), m - 1)
        f = t - i
        a, b, c, d = q[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(out)


def food(name, ao):
    """Leeres Modell für Essen: keine Kratzer, kein Schmutz."""
    p = Shop(name, ao=ao)
    p.wear = 0.0
    return p


# --------------------------------------------------------------------------------------------------- Brote
BROT = {                                                     # Bild, Maße (x, y, z), Kastigkeit, Ecken, Ringe
    "a": ("brot_oval", (0.30, 0.115, 0.165), 1.0, 16, 4), "r": ("brot_rund", (0.225, 0.12, 0.225), 1.0, 16, 4),
    "b": ("brot_kasten", (0.27, 0.12, 0.125), 0.45, 16, 3), "k": ("brot_korn", (0.26, 0.105, 0.12), 0.45, 16, 3)}


def laib(p, kind, c, turn=None, tone=1.0, name="", lod=0):
    cell, size, e, seg, rings = BROT[kind]
    bun(p, cell, c, size, turn, tone, seg=seg - 4 * lod, rings=rings - lod, e=e, belly=0.42 if e == 1 else 0.62, foot=0.82 if e == 1 else 0.96, name=name, rough=0.03 if e == 1 else 0.012)


def baguette(p, c, turn=None, tone=1.0, name="", length=0.58, seg=14):
    bun(p, "baguette", c, (length, 0.052, 0.066), turn, tone, seg=seg, rings=3, e=0.75, belly=0.42, foot=0.7, name=name, rough=0.03)


def brote():
    out = []
    for n, k in (("a", "a"), ("b", "b"), ("c", None), ("rund", "r"), ("korn", "k")):
        p = food("brot_laib_" + n, ao=0.05)
        if k:
            laib(p, k, (0, 0, 0))
        else:
            baguette(p, (0, 0, 0))
        out.append(p)
    return out


ROLL = {"a": ("br_schnitt", (0.098, 0.054, 0.076)), "b": ("br_mohn", (0.084, 0.052, 0.084)), "c": ("br_korn", (0.088, 0.048, 0.08)), "r": ("br_rund", (0.088, 0.054, 0.088)),
        "k": ("br_kaese", (0.105, 0.05, 0.088))}


def roll(p, kind, c, turn=None, tone=1.0, name="", seg=10, rings=3):
    cell, size = ROLL[kind]
    bun(p, cell, c, size, turn, tone, seg=seg, rings=rings, name=name, mat="feucht" if kind == "k" else "essen")


def broetchen():
    out = []
    for n, k in (("broetchen_a", "a"), ("broetchen_b", "b"), ("broetchen_c", "c"), ("broetchen_rund", "r"), ("kaesebroetchen", "k")):
        p = food(n, ao=0.025)
        roll(p, k, (0, 0, 0), seg=12)
        if k == "k":                                          # herausgelaufener Käse, dunkel gebacken
            for a, r in ((0.5, 0.012), (2.6, 0.015), (4.4, 0.011)):
                p.blob("feucht", (0.048 * math.cos(a), 0.003, 0.04 * math.sin(a)), (r, 0.004, r), "#d98f2e", rough=0.3, name=str(a), seg=6, rings=3)
        out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Brezel, Croissant, Süßes
def pretzel(p, c=(0, 0, 0), turn=None, n=44, sides=7, tone=1.0, salt=30, s=1.0):
    """Laugenbrezel, liegt flach, Bauch vorn (+z), rund 15 cm breit."""
    half = [(0, 0.060, 0.017), (0.036, 0.055, 0.0165), (0.063, 0.030, 0.0145), (0.069, -0.006, 0.0125), (0.053, -0.036, 0.0108), (0.026, -0.041, 0.0095), (0.004, -0.022, 0.0082),
            (-0.0095, -0.004, 0.0078), (0.004, 0.013, 0.0078), (0.022, 0.030, 0.0080), (0.040, 0.047, 0.0085)]
    lift = [0.0, 0, 0, 0, 0, 0.001, 0.0085, 0.004, -0.0005, 0.006, 0.0135]
    lift2 = [0.0, 0, 0, 0, 0, 0.0, -0.001, 0.004, 0.0095, 0.006, 0.0135]
    a = [(x, r * 0.9 + l, z, r) for (x, z, r), l in zip(half, lift)]
    b = [(-x, r * 0.9 + l, z, r) for (x, z, r), l in zip(half, lift2)]
    q = curve(a[::-1] + b[1:], n)
    path, rr = q[:, :3] * s, q[:, 3] * s
    t = np.gradient(path, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    side = np.cross(t, (0, 1.0, 0))
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    up = np.cross(side, t)
    rings, cols = [], []
    dark, gold, crack = (np.array(srgb(v)) for v in ("#6b3012", "#a45c22", "#ecca94"))
    ang = np.linspace(0, 2 * math.pi, sides, endpoint=False) + math.pi / 2
    for k in range(n):
        front = path[k][2] > 0.040 * s and rr[k] > 0.0150 * s
        rings.append([path[k] + (side[k] * math.cos(x) + up[k] * math.sin(x) * 0.9) * rr[k] for x in ang])
        cols.append([np.minimum((crack if front and math.sin(x) > 0.95 else dark + (gold - dark) * max(0.0, -math.sin(x) * 0.6 + 0.35)) * tone, 1) for x in ang])
    T = np.eye(3) if turn is None else np.asarray(turn)
    c = np.asarray(c, float)
    loft(p, "lack", np.array(rings) @ T.T + c, np.array(cols), caps=(True, True))
    rng = seed(p.name + str(c) + "salz")
    for _ in range(salt):
        k = int(rng.integers(3, n - 3))
        o = path[k] + up[k] * rr[k] * 0.70 + side[k] * rr[k] * rng.uniform(-0.45, 0.45)
        r = rng.uniform(0.0011, 0.0019) * s
        pts = (np.array([(-r, 0, -r), (r, 0, -r * 0.8), (0, 0, r), (0, r * 1.7, 0)]) @ rot(rng.uniform(0, 360)).T + o) @ T.T + c
        m = pts.mean(axis=0)
        for f in ((0, 1, 3), (1, 2, 3), (2, 0, 3)):
            v = pts[list(f)]
            p.add("lack", v, [v.mean(axis=0) - m] * 3, [(0, 1, 2)], "#fbfaf6")


def brezel():
    p = food("brezel", ao=0.03)
    pretzel(p)
    return p


def crois(p, c=(0, 0, 0), turn=None, fine=True, sides=8, tone=1.0, s=1.0):
    """Croissant mit sieben gewickelten Lagen, Spitzen nach hinten."""
    rings, cols = [], []
    dark, gold, pale = (np.array(srgb(v)) for v in ("#8f4d18", "#cb8a37", "#f0cf90"))
    ang = np.linspace(0, 2 * math.pi, sides, endpoint=False) + math.pi / 2
    edge = [0.0, 0.17, 0.42, 0.68, 0.99]                         # Grenzen der Lagen von der Mitte zur Spitze
    half = []
    for i, (a, b) in enumerate(zip(edge, edge[1:])):
        for f, k in (((0.0, 1.0), (0.55, 1.02), (0.98, 0.90)) if fine else ((0.0, 1.0), (0.97, 0.9))):
            if i or f:
                half.append((a + (b - a) * f, k * (0.98 if i == 0 else 1.0) * [1.0, 0.93, 0.78, 0.55][i], f))
    for u, k, f in [(-u, k, f) for u, k, f in reversed(half)] + half:
        a = u * 1.75
        r = 0.031 * k * (1 - 0.75 * max(0.0, abs(u) - 0.68) / 0.31)
        mid = np.array([0.058 * math.sin(a) * (1 + 0.12 * abs(u)), 0, 0.050 * (math.cos(a) - 0.4)])
        side = np.array([math.sin(a), 0, math.cos(a)])
        rings.append([mid + side * math.cos(x) * r * 1.1 + np.array([0, (max(math.sin(x), -0.75) + 0.75) * r, 0]) for x in ang])
        row = []
        for x in ang:
            light = pale if fine else pale + (gold - pale) * 0.5
            v = light + (gold - light) * min(1.0, f * 3.2) if f < 0.3 else gold + (dark - gold) * (f - 0.2) * max(0.25, math.sin(x))
            row.append(np.clip((v + (pale - v) * max(0.0, -math.sin(x)) * 0.5) * tone, 0, 1))
        cols.append(row)
    q = np.array(rings) * s
    if turn is not None:
        q = q @ np.asarray(turn).T
    loft(p, "lack", q + np.asarray(c, float), np.array(cols), caps=(True, True))


def croissant():
    p = food("croissant", ao=0.03)
    crois(p, sides=10)
    return p


def donut_at(p, cell, c, turn=None, seg=14, r=0.031, t=0.0165):
    pos, nrm, uvs = [], [], []
    rows = 7
    layer, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
    for k in range(rows):
        a = math.radians(-60 + 300 * k / (rows - 1))             # von außen unten über oben nach innen unten
        rr, y = r + t * math.cos(a), t * 0.92 * math.sin(a) + t * 0.8
        f = 0.488 if math.sin(a) < -0.1 else 0.49 * rr / (r + t)
        for i in range(seg):
            b = 2 * math.pi * i / seg
            pos.append((rr * math.sin(b), y, rr * math.cos(b)))
            nrm.append((math.cos(a) * math.sin(b), math.sin(a), math.cos(a) * math.cos(b)))
            uvs.append((u0 + uw * (0.5 + f * math.sin(b)), v0 + vh * (0.5 + f * math.cos(b))))
    T = np.eye(3) if turn is None else np.asarray(turn)
    tri = [q for k in range(rows - 1) for i in range(seg) for q in
           ((k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg), (k * seg + i, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i))]
    p.add("feucht", np.array(pos) @ T.T + np.asarray(c, float), np.array(nrm) @ T.T, tri, (1, 1, 1), uv=uvs, layer=layer)


def snail(p, c, turn=None, tone=1.0, name="", seg=14):
    bun(p, "schnecke", c, (0.128, 0.030, 0.122), turn, tone, seg=seg, rings=3, belly=0.5, foot=0.95, name=name, rough=0.02, mat="feucht")


def krapfen(p, c, name="", seg=11):
    """Berliner: heller Gürtel, Puderzucker, Marmelade am Loch."""
    sx, sz = _super(seg, 1.0)
    prof = [(0.0, 0.052, 0.0), (0.021, 0.0505, 0.21), (0.036, 0.042, 0.37), (0.0405, 0.031, 0.45), (0.0395, 0.023, 0.47), (0.034, 0.006, 0.485), (0.022, 0.0, 0.495)]
    rows = np.array([np.column_stack([sx * r, np.full(seg, y), sz * r]) for r, y, _ in prof]) + np.asarray(c, float)
    loft(p, "essen", rows, uv=[np.column_stack([0.5 + sx * u, 0.5 + sz * u]) for _, _, u in prof], cell="berliner", up=True)
    p.blob("feucht", (c[0] + 0.012, c[1] + 0.0515, c[2] + 0.01), (0.006, 0.0028, 0.005), "#9b1526", seg=6, rings=3, name=name)


def cupcake(p, c, cell="muffin", paper="#6b4a34", seg=12):
    x, y, z = c
    n = seg * 2                                                  # gefaltetes Förmchen
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    fold = np.where(np.arange(n) % 2 == 0, 1, -1)
    rows = [np.column_stack([x + r * (1 + 0.045 * fold) * np.sin(a), np.full(n, y + yy), z + r * (1 + 0.045 * fold) * np.cos(a)]) for r, yy in ((0.024, 0.0), (0.034, 0.040))]
    loft(p, "papier", rows, np.clip(np.tile(np.array(srgb(paper)), (2, n, 1)) * np.where(fold > 0, 1.1, 0.72)[None, :, None], 0, 1))
    bun(p, cell, (x, y + 0.034, z), (0.082, 0.036, 0.082), seg=seg, rings=3, belly=0.35, foot=0.80, name=str(c))


def suesses():
    out = []
    for n, fn in (("streuselschnecke", lambda q: snail(q, (0, 0, 0), seg=18)), ("berliner", lambda q: krapfen(q, (0, 0, 0), seg=16)), ("muffin", lambda q: cupcake(q, (0, 0, 0))),
                  ("muffin_hell", lambda q: cupcake(q, (0, 0, 0), "muffin_hell", "#e8dcc6")), ("donut", lambda q: donut_at(q, "donut_rosa", (0, 0, 0), seg=20)),
                  ("donut_schoko", lambda q: donut_at(q, "donut_schoko", (0, 0, 0), seg=20))):
        p = food(n, ao=0.03)
        fn(p)
        out.append(p)
    return out


def belegt(p, c, turn=None, kind=0, lod=0):
    """Belegtes Brötchen: Unterteil mit Krume, Salat, Käse, Schinken oder Tomate, Deckel."""
    q = Shop(p.name + "belegt" + str(c))
    roll(q, "a" if kind == 0 else "c", (0, 0.0285, 0), rot(0, -6), name="d", seg=10 - 2 * lod, rings=3 - lod)
    n, m = 12 - 4 * lod, 18 - 6 * lod
    lo, hi = _super(n, 1.0)
    rows = [np.column_stack([lo * r, np.full(n, y), hi * r * 0.8]) for r, y in ((0.0, 0.019), (0.046, 0.018), (0.045, 0.006), (0.034, 0.0))]
    loft(q, "essen", rows, np.array([[srgb(v)] * n for v in ("#f1dcae", "#e8cd96", "#c58a42", "#a86a2c")]), up=True)
    rng = seed(q.name)
    a = np.linspace(0, 2 * math.pi, m, endpoint=False)
    wav = 1 + 0.10 * np.sin(a * 5 + rng.uniform(0, 6)) + 0.05 * np.sin(a * 9)
    r1 = np.column_stack([0.052 * wav * np.cos(a), 0.0215 + 0.004 * np.sin(a * 7), 0.044 * wav * np.sin(a)])
    leafc = np.tile(srgb("#6f9c35"), (2, m, 1)) * np.where(np.arange(m) % 2 == 0, 1.12, 0.8)[None, :, None]
    leafc[0] *= 0.7
    r0 = r1 * (0.4, 0, 0.4) + (0, 0.0225, 0)
    loft(q, "feucht", [r0, r1], leafc, up=True, away=(0, -1, 0))
    if not lod:
        loft(q, "feucht", [r0 - (0, 0.0006, 0), r1 - (0, 0.0006, 0)], leafc * 0.7, up=True, away=(0, 1, 0))
    q.box("feucht", (0.001, 0.0262, 0.001), (0.074, 0.0028, 0.066), "#eebb42" if kind == 0 else "#f0d27a", n=1 - lod, bevel=0.001, turn=rot(24))
    if kind == 0:
        q.box("feucht", (0.0, 0.0292, 0.0), (0.080, 0.0030, 0.058), "#dc8f86", n=1 - lod, bevel=0.001, turn=rot(-8, 0, 2))
    else:
        for k in range(3):
            q.lathe("feucht", [(0.019, 0.0275), (0.0195, 0.0315), (0, 0.0315)], "#c8372a", seg=9 - 2 * lod, center=(-0.026 + 0.026 * k, 0, 0.012 * (-1) ** k))
    p.include(q, c, turn)


def belegtes_broetchen():
    out = []
    for k, n in enumerate(("belegtes_broetchen", "belegtes_broetchen_b")):
        p = food(n, ao=0.03)
        belegt(p, (0, 0, 0), None, k)
        out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Torten
TORTEN = {                                                      # Oberseite, Schnitt, Rand, Höhe
    "sahne": ("torte_sahne", "schnitt_sahne", "#f4ecdd", 0.085), "kirsch": ("torte_kirsch", "schnitt_kirsch", "#efe6d7", 0.090),
    "kaese": ("torte_kaese", "schnitt_kaese", "#b97a34", 0.060), "obst": ("torte_obst", "schnitt_obst", "#c08a48", 0.045)}


def cake(p, kind, c, r=0.13, a0=0.0, a1=360.0, seg=28, deco=12):
    """Torte oder Stück: Mitte unten `c`, vom Winkel a0 bis a1 (Grad)."""
    top, cut, rim, h = TORTEN[kind]
    c = np.asarray(c, float)
    n = max(4, int(round(seg * (a1 - a0) / 360)))
    cream = kind in ("sahne", "kirsch")
    prof = [(r, 0), (r, h - 0.006), (r - 0.002, h - 0.002), (r - 0.006, h)] if cream else [(r * 0.96, 0), (r, h + 0.004), (r - 0.004, h + 0.006), (r - 0.008, h - 0.002)]
    p.lathe("lack" if cream else "essen", prof, rim, seg=n, arc=(a0, a1), center=c)
    pie(p, "feucht", c + (0, h if cream else h - 0.002, 0), r - (0.005 if cream else 0.0085), a0, a1, seg=seg, cell=top)
    if a1 - a0 < 359:
        for a, yaw, fl in ((a0, a0 - 90, False), (a1, a1 + 90, True)):
            t = math.radians(a)
            p.label(cut, c + ((r - 0.001) / 2 * math.sin(t), h / 2, (r - 0.001) / 2 * math.cos(t)), (r - 0.001, h), turn=rot(yaw), mat="feucht", flip=fl)
    if not cream:
        return
    spots = [360.0 * (k + 0.5) / deco for k in range(deco)] if deco else [(a0 + a1) / 2]
    for k, a in enumerate(spots):
        a = a if a0 < a < a1 else a + 360 if a0 < a + 360 < a1 else a - 360
        if not a0 + 6 < a < a1 - 6:
            continue
        t = math.radians(a)
        q = c + ((r - 0.024) * math.sin(t), h - 0.001, (r - 0.024) * math.cos(t))
        p.lathe("lack", [(0.0175, 0), (0.0185, 0.006), (0.0125, 0.0095), (0.0135, 0.013), (0.006, 0.018), (0, 0.019)], "#fbf5ea", seg=8, crease=50, center=q)
        if kind == "sahne":
            p.blob("lack", q + (0, 0.0245, 0), (0.0125, 0.0150, 0.0125), "#c5202c", rough=0.12, seg=7, rings=4, name=str(k), shade=-0.15, turn=rot(k * 50, 14))
        else:
            p.blob("lack", q + (0, 0.0235, 0), (0.0105, 0.010, 0.0105), "#7d0f1e", seg=7, rings=4, name=str(k))


def teller(p, c, r, col=PORZELLAN, seg=20):
    p.lathe("keramik", [(r * 0.55, 0), (r * 0.62, 0.004), (r, 0.013), (r * 0.99, 0.016), (r * 0.66, 0.008), (0, 0.0075)], col, seg=seg, crease=50, center=c)


def torten():
    out = []
    for n, kind, a1 in (("torte_a", "sahne", 285), ("torte_b", "kirsch", 240), ("kaesekuchen", "kaese", 300), ("obsttorte", "obst", 330)):
        p = food(n, ao=0.05)
        p.lathe("papier", [(0.145, 0), (0.145, 0.003), (0, 0.003)], "#f7f4ec", seg=24)
        cake(p, kind, (0, 0.003, 0), a0=25, a1=25 + a1)
        out.append(p)
    for n, kind in (("kuchenstueck", "sahne"), ("kuchenstueck_b", "kaese"), ("kuchenstueck_c", "kirsch")):
        p = food(n, ao=0.04)
        teller(p, (0, 0, 0), 0.095, seg=24)
        cake(p, kind, (-0.058, 0.008, 0.020), a0=86, a1=124, deco=0)
        rng = seed(n)
        for k in range(7):
            p.blob("essen", (rng.uniform(-0.05, 0.03), 0.0095, rng.uniform(0.035, 0.06)), (0.0016, 0.0013, 0.0018), "#d9ac62", seg=5, rings=3, name=str(k))
        gabel(p, (0.045, 0.0, 0.045))
        out.append(p)
    for n, cell, miss in (("butterkuchen_blech", "butterkuchen", (3,)), ("streuselkuchen_blech", "streuselkuchen", (2, 6))):
        p = food(n, ao=0.05)
        blech(p, 0.40, 0.29)
        slab(p, cell, (0.0, 0.004, 0.0), (0.37, 0.028, 0.26), cut=(4, 3), missing=miss)
        out.append(p)
    p = food("butterkuchen_stueck", ao=0.03)
    slab(p, "butterkuchen", (0, 0, 0), (0.09, 0.028, 0.085), cut=(1, 1), part=(0.1, 0.1, 0.35, 0.45))
    out.append(p)
    return out


def gabel(p, c):
    x, _, z = c
    p.tube("chrom", curve([(x + 0.010, 0.0165, z + 0.052), (x, 0.014, z), (x - 0.005, 0.0115, z - 0.04)], 6), [0.0028, 0.0022, 0.002, 0.002, 0.0025, 0.004], "#cfd2d4", sides=6, flat=0.5)
    for k in (-1, 0, 1):
        p.rod("chrom", (x - 0.0055 + k * 0.0028, 0.0115, z - 0.039), (x - 0.0065 + k * 0.0032, 0.013, z - 0.075), 0.0009, "#cfd2d4", sides=4)


def blech(p, w, d, h=0.018, col="#6f7276", c=(0, 0, 0)):
    """Backblech mit umgelegtem Rand und dunkler Patina."""
    old = (p.wear, p.fett)
    p.wear, p.fett = 1.0, 0.67
    sx, sz = _super(24, 0.28)
    c = np.asarray(c, float)
    row = lambda k, y: np.column_stack([sx * (w / 2 + k), np.full(24, y), sz * (d / 2 + k)]) + c
    loft(p, "stahl", [row(-0.012, 0.0), row(0.0, h), row(0.004, h + 0.002), row(0.004, h - 0.001)], srgb(col))
    q = row(-0.0135, 0.003)
    p.add("stahl", np.vstack([[c + (0, 0.003, 0)], q]), [(0, 1, 0)] * 25, [(0, k + 1, (k + 1) % 24 + 1) for k in range(24)], col)
    pos = np.vstack([q, row(-0.0015, h + 0.001)])
    nrm = np.column_stack([-(pos[:, 0] - c[0]) / w, np.full(len(pos), 0.12), -(pos[:, 2] - c[2]) / d])
    p.add("stahl", pos, nrm, [t for k in range(24) for t in ((k, (k + 1) % 24, 24 + (k + 1) % 24), (k, 24 + (k + 1) % 24, 24 + k))], col)
    p.wear, p.fett = old


def slab(p, cell, c, size, cut=(4, 3), missing=(), part=(0, 0, 1, 1)):
    """Blechkuchen in Stücken: oben Bild, Seiten Hefeteig; `missing` = fehlende Stücke."""
    lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
    nx, nz = cut
    w, h, d = size
    gap = 0.0035 if nx * nz > 1 else 0.0
    rng = seed(p.name + cell)
    a, e, b = part[2] - part[0], part[3] - part[1], 0.004
    for i in range(nx * nz):
        if i in missing:
            continue
        ix, iz = i % nx, i // nx
        cw, cd = w / nx - gap, d / nz - gap
        cx, cz = c[0] - w / 2 + (ix + 0.5) * w / nx, c[2] - d / 2 + (iz + 0.5) * d / nz
        hh = h * rng.uniform(0.94, 1.06)
        tx = [(-cw / 2, -cd / 2), (cw / 2, -cd / 2), (cw / 2, cd / 2), (-cw / 2, cd / 2)]
        uv = [(u0 + uw * (part[0] + a * (ix + 0.5 + x / (w / nx)) / nx), v0 + vh * (part[1] + e * (iz + 0.5 + z / (d / nz)) / nz)) for x, z in tx]
        top = [(cx + x * (1 - 2 * b / cw), c[1] + hh, cz + z * (1 - 2 * b / cd)) for x, z in tx]
        p.add("feucht", top, [(0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], (1, 1, 1), uv=uv, layer=lay)
        low = [(cx + x, c[1] + hh - b, cz + z) for x, z in tx]
        for k in range(4):
            j = (k + 1) % 4
            m = np.array([tx[k][0] + tx[j][0], 0.0, tx[k][1] + tx[j][1]])
            m /= np.linalg.norm(m)
            p.add("feucht", [low[k], low[j], top[j], top[k]], [m + (0, 1, 0)] * 4, [(0, 1, 2), (0, 2, 3)], (0.95, 0.9, 0.8), uv=[uv[k], uv[j], uv[j], uv[k]], layer=lay)
            p.label("schnitt_hefe", (cx + m[0] * cw / 2, c[1] + (hh - b) / 2, cz + m[2] * cd / 2), (cd if abs(m[0]) > 0.5 else cw, hh - b),
                    turn=rot(math.degrees(math.atan2(m[0], m[2]))), mat="essen")


# --------------------------------------------------------------------------------------------------- Körbe und Bleche, gefüllt
def korb(p, w, d, h, liner="#e9e2d2", color="#b98a4e", c=(0, 0, 0), e=0.45):
    """Geflochtener Korb mit Wulst und eingelegtem Tuch; gibt die Höhe des Bodens zurück."""
    c = np.asarray(c, float)
    n = 24
    sx, sz = _super(n, e)
    row = lambda k, y, q=0.0: np.column_stack([sx * (w / 2 * k + q), np.full(n, y), sz * (d / 2 * k + q)]) + c
    loft(p, "geflecht", [row(0.80, 0.0), row(0.84, 0.012), row(0.93, h * 0.55), row(1.0, h)], srgb(color))
    for y, k, r in ((h, 1.0, 0.009), (0.008, 0.83, 0.006)):
        q = row(k, y)
        p.tube("geflecht", np.vstack([q, q[:2]]), r, mix(color, "#000000", 0.12), sides=4 if r < 0.008 else 5, cap=False)
    rng = seed(p.name + "tuch")
    wav = np.column_stack([np.zeros(n), 0.004 * np.sin(np.arange(n) * 1.9) + rng.uniform(-0.003, 0.003, n), np.zeros(n)])
    out = row(1.0, h + 0.006, 0.013) + wav * 1.5
    loft(p, "stoff_fein", [row(1.0, h - 0.026, 0.0125) + wav * 3, out, row(1.0, h + 0.010, 0.004) + wav], srgb(liner))
    deep = h * 0.42                                              # Tuch hängt durch, die Ware liegt hoch
    a, b = row(1.0, h + 0.010, 0.004) + wav, row(0.90, deep, -0.004)
    pos = np.vstack([a, b])
    nrm = (pos - c) * (-1, 0, -1) + (0, 0.02, 0)
    p.add("stoff_fein", pos, nrm, [t for k in range(n) for t in ((k, (k + 1) % n, n + (k + 1) % n), (k, n + (k + 1) % n, n + k))], mix(liner, "#6b5238", 0.12))
    p.add("stoff_fein", np.vstack([[c + (0, deep, 0)], b]), [(0, 1, 0)] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], mix(liner, "#6b5238", 0.15))
    return c[1] + deep


def haufen(p, kinds, area, y0, layers, step, put, c=(0, 0, 0), jitter=0.007, size=(0.088, 0.046), holes=()):
    """Legt Stücke in versetzten Lagen (`layers` = Reihen je Lage) und lässt jedes auf die darunter sinken. `size` = Durchmesser, Höhe."""
    done = []
    rng = seed(p.name + "haufen")
    i = 0
    for l, (nx, nz) in enumerate(layers):
        for iz in range(nz):
            for ix in range(nx):
                i += 1
                if i in holes:
                    continue
                x = (ix - (nx - 1) / 2) * step[0] + rng.uniform(-1, 1) * jitter
                z = (iz - (nz - 1) / 2) * step[1] + rng.uniform(-1, 1) * jitter
                x, z = np.clip(x, -area[0] / 2, area[0] / 2), np.clip(z, -area[1] / 2, area[1] / 2)
                t = rot(rng.uniform(0, 360), rng.uniform(-9, 9), rng.uniform(-9, 9)) if l else rot(rng.uniform(0, 360))
                y = y0
                for qx, qy, qz in done:
                    far = math.hypot(x - qx, z - qz) / size[0]
                    if far < 1 and l:
                        y = max(y, qy + size[1] * math.sqrt(1 - far * far) - 0.005)
                done.append((x, y, z))
                put(kinds[int(rng.integers(len(kinds)))], (c[0] + x, y, c[2] + z), t, rng.uniform(0.86, 1.08), str(i))


def koerbe():
    out = []
    for n, layers, kinds in (("korb_broetchen", ((4, 3), (3, 3), (3, 2)), ("a",)), ("korb_broetchen_halb", ((4, 3), (2, 1)), ("b", "c")), ("korb_koerner", ((4, 3), (3, 2), (2, 1)), ("c", "b"))):
        p = Shop(n, ao=0.06)
        y = korb(p, 0.46, 0.34, 0.13, liner="#e9e2d2" if n != "korb_koerner" else "#a34c3a")
        p.wear = 0.0
        haufen(p, kinds, (0.33, 0.22), y - 0.002, layers, (0.104, 0.090), lambda k, q, t, g, m: roll(p, k, q, t, g, m, seg=9), holes=(3, 8, 10) if "halb" in n else ())
        out.append(p)
    p = Shop("korb_kaesebroetchen", ao=0.06)
    y = korb(p, 0.42, 0.32, 0.10, liner="#d9d2c0", color="#8c5f34")
    p.wear = 0.0
    haufen(p, ("k",), (0.28, 0.19), y - 0.002, ((3, 2), (2, 2), (1, 1)), (0.112, 0.094), lambda k, q, t, g, m: roll(p, k, q, t, g, m, seg=10), size=(0.098, 0.048))
    out.append(p)
    p = Shop("korb_brezeln", ao=0.06)
    y = korb(p, 0.46, 0.36, 0.09, liner="#e4dccb")
    p.wear = 0.0
    rng = seed("brezeln")
    for i, (x, z, l, yaw, tilt) in enumerate(((-0.095, 0.06, 0, 10, 0), (0.09, 0.055, 0, -20, 0), (-0.09, -0.075, 0, 200, 0), (0.095, -0.08, 0, 165, 0), (0.0, 0.0, 1, 40, 6), (-0.10, 0.02, 1.2, 95, -10),
                                              (0.11, 0.01, 1.1, -70, 9), (0.02, 0.05, 2.2, 0, 14))):
        pretzel(p, (x, y - 0.002 + l * 0.025, z), rot(yaw, tilt), n=22, sides=4, tone=rng.uniform(0.85, 1.12), salt=6)
    out.append(p)
    for n, fn in (("blech_croissants", None), ("blech_schnecken", None), ("blech_belegte", None), ("blech_donuts", None)):
        p = Shop(n, ao=0.05)
        blech(p, 0.44, 0.32)
        p.wear = 0.0
        p.box("papier", (0, 0.0042, 0), (0.40, 0.0012, 0.28), "#cdb68e", n=0)
        rng = seed(n)
        g = 0.0052
        if "crois" in n:
            for i in range(9):
                x, z = -0.135 + 0.135 * (i % 3), -0.095 + 0.09 * (i // 3)
                if i != 5:
                    crois(p, (x + rng.uniform(-0.005, 0.005), g, z), rot(rng.uniform(-14, 14)), fine=False, sides=6, tone=rng.uniform(0.86, 1.08), s=0.92)
            for k in range(14):
                p.blob("lack", (rng.uniform(0.04, 0.19), g, rng.uniform(-0.03, 0.06)), (0.003, 0.0012, 0.002), "#d9a04c", seg=5, rings=3, name=str(k))
        elif "schneck" in n:
            for i in range(6):
                if i != 2:
                    snail(p, (-0.135 + 0.135 * (i % 3), g, -0.07 + 0.14 * (i // 3)), rot(rng.uniform(0, 360)), rng.uniform(0.9, 1.08), str(i))
        elif "beleg" in n:
            for i in range(8):
                if i != 6:
                    belegt(p, (-0.15 + 0.10 * (i % 4) + rng.uniform(-0.004, 0.004), g, -0.07 + 0.13 * (i // 4)), rot(rng.uniform(-25, 25)), (i // 4) % 2, lod=1)
        else:
            for i in range(12):
                if i not in (4, 7):
                    donut_at(p, "donut_rosa" if (i // 2) % 2 else "donut_schoko", (-0.15 + 0.10 * (i % 4), g, -0.10 + 0.10 * (i // 4)), rot(rng.uniform(0, 360)), seg=11)
        out.append(p)
    p = Shop("korb_baguettes", ao=0.10)                         # Standkorb, gut 95 cm hoch
    n = 20
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    row = lambda r, y: np.column_stack([r * np.cos(a), np.full(n, y), r * np.sin(a)])
    loft(p, "geflecht", [row(0.15, 0.0), row(0.16, 0.02), row(0.175, 0.30), row(0.195, 0.50)], srgb("#a97a42"))
    loft(p, "geflecht", [row(0.190, 0.50), row(0.165, 0.28)], srgb("#6d4c28"), away=(0, 0.4, 0))
    pos = np.vstack([row(0.190, 0.50), row(0.165, 0.28)])
    p.parts["fest"].pop()
    p.add("geflecht", pos, pos * (-1, 0, -1), [t for k in range(n) for t in ((k, (k + 1) % n, n + (k + 1) % n), (k, n + (k + 1) % n, n + k))], "#7a5530")
    p.add("geflecht", np.vstack([[(0, 0.28, 0)], row(0.165, 0.28)]), [(0, 1, 0)] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], "#3a2817")
    for y, r, t in ((0.50, 0.194, 0.011), (0.25, 0.172, 0.007), (0.012, 0.158, 0.010)):
        q = row(r, y)
        p.tube("geflecht", np.vstack([q, q[:2]]), t, "#94683a", sides=6, cap=False)
    p.wear = 0.0
    rng = seed("baguettes")
    for i, (r, th) in enumerate([(0.0, 0)] + [(0.062, k * 60 + 10) for k in range(6)] + [(0.125, k * 40) for k in range(9) if k not in (2, 6)]):
        x, z = r * math.cos(math.radians(th)), r * math.sin(math.radians(th))
        lean = r / 0.125 * 7
        t = rot(-th, 0, 0) @ rot(0, 0, 90 - lean) @ rot(0, rng.uniform(0, 360))
        up = t @ np.array([1.0, 0, 0])
        L = rng.uniform(0.60, 0.72)
        baguette(p, np.array([x, 0.264, z]) + up * L / 2, t, rng.uniform(0.86, 1.06), str(i), length=L, seg=12)
    p.solid((0, 0.30, 0), (0.36, 0.60, 0.36))
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Brotwand
def _brotregal(name, rows, signs):
    """Modul von 1 m: Unterschrank, vier schräge Böden mit Holzstäben, Licht unter jedem Boden. Rücken bei z = 0, vorn +z."""
    p = Shop(name, split=0.3, ao=0.16)
    D = 0.42
    p.box("matt", (0, 0.04, D / 2 - 0.03), (1.0, 0.08, D - 0.06), "#15120f", n=0)
    p.tint = True
    p.box("eiche", (0, 0.33, D / 2 - 0.01), (0.998, 0.50, D - 0.03), "#d9d9d9", n=0)
    for x in (-0.25, 0.25):
        p.box("eiche", (x, 0.33, D - 0.016), (0.488, 0.475, 0.02), "#f4f4f4", bevel=0.005)
    p.box("eiche", (0, 0.60, D / 2 + 0.006), (1.0, 0.035, D + 0.012), "#ffffff", bevel=0.008, n=2)
    p.box("eiche", (0, 1.36, 0.012), (1.0, 1.50, 0.02), "#c9c9c9", n=0)
    p.box("eiche", (0, 2.10, 0.20), (1.0, 0.09, 0.40), "#f2f2f2", bevel=0.008, n=2)
    for x in (-0.488, 0.488):
        p.box("eiche", (x, 1.34, 0.19), (0.024, 1.46, 0.36), "#ececec", bevel=0.003)
    p.tint = False
    for x in (-0.03, 0.03):
        p.rod("messing", (x, 0.30, D + 0.012), (x, 0.42, D + 0.012), 0.005, MESSING, sides=8)
        for y in (0.31, 0.41):
            p.rod("messing", (x, y, D - 0.008), (x, y, D + 0.012), 0.0035, MESSING, sides=6, cap=False)
    tilt = 17
    for i, row in enumerate(rows):
        y = 0.70 + i * 0.355
        t = rot(0, tilt)
        base = np.array([0, y, 0.20])
        p.tint = True
        for k in range(7):                                      # Stäbe längs
            p.box("eiche", base + t @ np.array([0, 0, -0.165 + k * 0.0573]), (0.952, 0.014, 0.036), "#efefef", n=0, turn=t)
        p.box("eiche", base + t @ np.array([0, 0.018, 0.196]), (0.952, 0.055, 0.014), "#ffffff", bevel=0.004, turn=t)
        p.tint = False
        if signs:
            for j, x in enumerate((-0.24, 0.24)):
                k = signs[i][j]
                if k is not None:
                    q = base + t @ np.array([x, 0.018, 0.2045])
                    p.box("lack", q, (0.155, 0.043, 0.003), "#1b1917", n=0, turn=t)
                    p.label(f"brotschild_{k}", q + t @ np.array([0, 0, 0.0018]), (0.15, 0.040), turn=t)
        if i > 0:                                               # Licht unter dem Boden darüber
            p.glow = 2.6
            p.box("licht", base + t @ np.array([0, -0.0095, 0.115]), (0.93, 0.006, 0.016), "#ffd9a0", n=0, turn=t)
            p.glow = 0.0
        rng = seed(name + str(i))
        p.wear = 0.0
        put = lambda x, z, yaw: (base + t @ np.array([x, 0.0075, z]), t @ rot(yaw))
        if row in ("a", "r", "b", "k"):
            n, w = {"a": (5, 0.186), "r": (4, 0.232), "b": (6, 0.150), "k": (6, 0.150)}[row]
            gone = int(rng.integers(n + 2))
            for k in range(n):
                if k == gone:
                    continue
                c, q = put((k - (n - 1) / 2) * w + rng.uniform(-0.006, 0.006), 0.03 + rng.uniform(-0.012, 0.012), (90 if row != "r" else 0) + rng.uniform(-7, 7))
                laib(p, row, c, q, rng.uniform(0.84, 1.08), str((i, k)), lod=1)
        elif row == "g":                                        # Baguettes quer übereinander
            for k in range(6):
                c, q = put(rng.uniform(-0.05, 0.05) + (0.19 if k % 2 else -0.19) * 0.6, -0.12 + 0.052 * k, rng.uniform(-3, 3))
                baguette(p, c, q, rng.uniform(0.86, 1.06), str((i, k)), seg=12, length=0.62)
        else:                                                    # Brötchen in Reihen, je Hälfte eine Sorte
            for side in (0, 1):
                kind = row[1 + side]
                for k in range(12):
                    if rng.random() < 0.14:
                        continue
                    c, q = put(-0.41 + side * 0.475 + (k % 4) * 0.112, -0.10 + (k // 4) * 0.098, rng.uniform(0, 360) if kind != "a" else 90 + rng.uniform(-25, 25))
                    roll(p, kind, c, q, rng.uniform(0.86, 1.08), str((i, side, k)), seg=8)
                if side == 0:
                    p.tint = True
                    p.box("eiche", base + t @ np.array([0.0, 0.028, 0.0]), (0.012, 0.045, 0.36), "#e9e9e9", bevel=0.002, turn=t)
                    p.tint = False
        p.wear = 0.33
    p.glow = 2.6
    p.box("licht", (0, 2.052, 0.33), (0.93, 0.008, 0.018), "#ffd9a0", n=0)
    p.glow = 0.0
    p.solid((0, 1.07, D / 2), (1.0, 2.14, D))
    return p


def brotregal():
    return [_brotregal("brotregal_a", ("_ab", "a", "b", "r"), ((5, 6), (0, None), (3, None), (1, None))),
            _brotregal("brotregal_b", ("g", "k", "a", "_rc"), ((8, None), (2, None), (0, 4), (5, 7))),
            _brotregal("brotregal_c", ("r", "b", "_ca", "k"), ((1, None), (3, 4), (7, 5), (9, None)))]


# --------------------------------------------------------------------------------------------------- Kuchenvitrine (1 m, 1,3 m hoch, gehört in die Theke)
GLAS = [(0.402, 0.50), (0.402, 0.84), (0.394, 0.95), (0.372, 1.05), (0.334, 1.135), (0.280, 1.20), (0.212, 1.243), (0.150, 1.258)]      # Zug (z, y) der Frontscheibe


def _vitrine(name, fill=None):
    p = Shop(name, split=0.0, ao=0.10)
    p.box("matt", (0, 0.045, 0.0), (1.0, 0.09, 0.56), "#15161a", n=0)
    p.tint = True
    p.box("eiche", (0, 0.27, 0.0), (1.0, 0.36, 0.66), "#7d7d7d", n=0)
    p.glow = 0.045
    p.box("eiche", (0, 0.27, 0.334), (0.992, 0.35, 0.016), "#f4f4f4", bevel=0.005)
    p.glow = 0.0
    p.tint = False
    p.box("messing", (0, 0.462, 0.352), (1.0, 0.022, 0.09), MESSING, bevel=0.005)              # Kante, auf der die Scheibe steht
    p.box("stahl", (0, 0.475, 0.0), (1.0, 0.05, 0.70), "#6f7377", n=0)
    p.box("keramik", (0, 0.503, 0.02), (0.985, 0.008, 0.66), "#f3efe6", n=0)                        # Auslage
    # Dach: Steinplatte, darunter das Licht
    p.box("granit", (0, 1.282, -0.082), (1.0, 0.036, 0.52), "#4a4a4e", bevel=0.010, n=2)
    p.box("alu", (0, 1.258, -0.10), (1.0, 0.014, 0.46), "#33363a", n=0)
    p.glow = 3.0
    p.box("licht", (0, 1.248, 0.10), (0.96, 0.008, 0.024), "#ffe3b4", n=0)
    p.glow = 0.0
    for y, z1 in ((0.775, 0.315), (1.025, 0.255)):
        p.alpha = 0.16
        p.box("glas", (0, y, (z1 - 0.28) / 2), (0.985, 0.008, z1 + 0.28), "#cfe6df", n=0)
        p.box("chrom", (0, y - 0.001, z1 + 0.004), (0.985, 0.013, 0.008), "#c9ccce", n=0)
        p.glow = 2.2
        p.box("licht", (0, y - 0.010, z1 - 0.004), (0.96, 0.005, 0.010), "#ffe3b4", n=0)
        p.glow = 0.0
        for x in (-0.478, 0.478):                                # Winkel an den Säulen
            p.box("chrom", (x, y - 0.012, (z1 - 0.28) / 2), (0.010, 0.014, z1 + 0.26), "#b5b9bc", n=0)
    for x in (-0.488, 0.488):
        p.rod("chrom", (x, 0.50, -0.285), (x, 1.255, -0.285), 0.008, "#c5c8ca", sides=8, cap=False)
        p.rod("chrom", (x, 0.50, 0.20), (x, 1.255, 0.155), 0.006, "#c5c8ca", sides=8, cap=False)
    # Bedienseite: zwei Schiebetüren, eine halb offen
    for x, z in ((-0.25, -0.318), (0.10, -0.336)):
        for dx in (-0.245, 0.245):
            p.box("alu", (x + dx, 0.88, z), (0.022, 0.74, 0.014), "#a9adb0", n=0)
        for y in (0.52, 1.24):
            p.box("alu", (x, y, z), (0.51, 0.022, 0.014), "#a9adb0", n=0)
        p.alpha = 0.08
        p.box("glas", (x, 0.88, z), (0.47, 0.70, 0.004), "#d5e6e2", n=0)
        p.box("gummi", (x + 0.20, 0.90, z - 0.005), (0.020, 0.12, 0.008), "#17181a", bevel=0.003)
    for y in (0.503, 1.257):
        p.box("alu", (0, y, -0.327), (1.0, 0.016, 0.044), "#8f9396", n=0)
    # Gebogene Frontscheibe
    p.alpha = 0.07
    strip(p, "glas", GLAS, -0.497, 0.497, "#dcece8")
    strip(p, "glas", [(z - 0.007, y) for z, y in GLAS], -0.497, 0.497, "#cfe2dd", flip=True)
    for x in (-0.44, 0.44):                                     # Punkthalter
        p.lathe("chrom", [(0.011, 0), (0.011, 0.004), (0.006, 0.006), (0, 0.006)], "#c9ccce", seg=10, axis="z", center=(x, 0.53, 0.402))
    for k, y in enumerate((0.507, 0.779, 1.029)):
        p.marks[f"boden{k + 1}"] = (0, y, 0.03 - 0.02 * k)
    if fill:
        p.wear = 0.0
        p.glow = 0.16                                            # Licht der Leisten auf der Ware
        fill(p, seed(name))
        p.glow = 0.0
    p.solid((0, 0.65, 0.02), (1.0, 1.30, 0.74))
    return p


def _platte(p, c, w, d, col="#efeae0"):
    """Flache Servierplatte."""
    p.box("keramik", (c[0], c[1] + 0.005, c[2]), (w, 0.010, d), col, bevel=0.004, n=2)
    return c[1] + 0.010


def _schild(p, c, k):
    """Kleines Schild auf der Kante eines Bodens."""
    t = rot(0, -14)
    p.box("lack", np.asarray(c, float) + (0, 0.018, 0), (0.092, 0.030, 0.003), "#1b1917", bevel=0.001, turn=t)
    p.label(f"brotschild_{k}", np.asarray(c, float) + (0, 0.018, 0) + t @ np.array([0, 0, 0.0018]), (0.088, 0.0235), turn=t)


def _fuell_torten(p, rng):
    y = 0.507
    for x, kind, a in ((-0.33, "sahne", 80), (0.0, "kirsch", 60), (0.33, "obst", 95)):
        p.lathe("keramik", [(0.07, 0), (0.05, 0.008), (0.152, 0.018), (0.156, 0.022), (0, 0.022)], PORZELLAN, seg=18, center=(x, y, 0.08))
        cake(p, kind, (x, y + 0.022, 0.08), a0=a, a1=a + (250 if kind != "obst" else 300), seg=18, deco=6, r=0.135)
    y = 0.779
    p.lathe("keramik", [(0.06, 0), (0.045, 0.008), (0.140, 0.016), (0.143, 0.020), (0, 0.020)], PORZELLAN, seg=20, center=(-0.32, y, 0.05))
    cake(p, "kaese", (-0.32, y + 0.020, 0.05), a0=100, a1=310, seg=22, r=0.128)
    top = _platte(p, (0.02, y, 0.05), 0.26, 0.30)
    for i, k in enumerate(("sahne", "kirsch", "sahne")):
        cake(p, k, (-0.055, top, -0.050 + i * 0.105), a0=78, a1=108, deco=0, r=0.135)
    top = _platte(p, (0.33, y, 0.05), 0.28, 0.30)
    for i in range(6):
        if i != 4:
            krapfen(p, (0.245 + 0.088 * (i % 3), top, -0.01 + 0.10 * (i // 3)), str(i), seg=10)
    y = 1.029
    top = _platte(p, (-0.22, y, 0.02), 0.46, 0.24)
    for i in range(10):
        if i not in (3, 8):
            cupcake(p, (-0.40 + 0.090 * (i % 5), top, -0.03 + 0.10 * (i // 5)), "muffin" if i % 5 < 3 else "muffin_hell", "#6b4a34" if i % 5 < 3 else "#e8dcc6", seg=8)
    top = _platte(p, (0.27, y, 0.02), 0.38, 0.24)
    for i in range(6):
        if i != 2:
            donut_at(p, "donut_rosa" if i % 2 else "donut_schoko", (0.155 + 0.112 * (i % 3), top, -0.035 + 0.108 * (i // 3)), rot(i * 70), seg=11)


def _fuell_snacks(p, rng):
    y = 0.507
    blech(p, 0.46, 0.34, c=(-0.24, y, 0.07))
    slab(p, "butterkuchen", (-0.24, y + 0.004, 0.07), (0.42, 0.028, 0.30), cut=(4, 3), missing=(8, 11))
    blech(p, 0.46, 0.34, c=(0.24, y, 0.07))
    slab(p, "streuselkuchen", (0.24, y + 0.004, 0.07), (0.42, 0.030, 0.30), cut=(4, 3), missing=(9,))
    y = 0.779
    top = _platte(p, (-0.24, y, 0.03), 0.46, 0.32)
    for i in range(6):
        if i != 5:
            snail(p, (-0.385 + 0.145 * (i % 3), top, -0.035 + 0.145 * (i // 3)), rot(i * 77), rng.uniform(0.92, 1.08), str(i), seg=12)
    top = _platte(p, (0.24, y, 0.03), 0.46, 0.32)
    for i in range(6):
        if i != 1:
            crois(p, (0.095 + 0.150 * (i % 3), top, -0.045 + 0.13 * (i // 3)), rot(rng.uniform(-15, 15)), fine=False, sides=6, tone=rng.uniform(0.88, 1.08), s=0.95)
    y = 1.029
    top = _platte(p, (-0.02, y, 0.0), 0.90, 0.26)
    for i in range(12):
        if i not in (4, 9):
            belegt(p, (-0.40 + 0.152 * (i % 6), top, -0.055 + 0.115 * (i // 6)), rot(rng.uniform(-20, 20)), 0 if i % 6 < 3 else 1, lod=1)


def kuchenvitrine():
    out = [_vitrine("kuchenvitrine"), _vitrine("kuchenvitrine_torten", _fuell_torten), _vitrine("kuchenvitrine_snacks", _fuell_snacks)]
    p = Shop("vitrine_seite", split=0.0, ao=0.10)               # Wange am Ende, schaut nach +x
    p.tint = True
    p.box("eiche", (0.010, 0.235, 0.01), (0.022, 0.47, 0.69), "#e8e8e8", bevel=0.004)
    p.tint = False
    q = Polygon([(-z, y) for z, y in [(-0.33, 0.47)] + [(0.402, 0.47)] + GLAS + [(0.15, 1.262), (-0.33, 1.262)]])
    p.place((0.004, 0, 0), rot(90))
    p.alpha = 0.09
    p.sheet("glas", q, 0.006, "#dcece8")
    p.sheet("glas", q, 0.0, "#dcece8", back=True)
    rim = [(-z, y, 0.003) for z, y in GLAS]
    p.tube("chrom", rim, 0.005, "#c9ccce", sides=6)
    p.place()
    p.box("granit", (0.006, 1.282, -0.082), (0.024, 0.036, 0.52), "#4a4a4e", bevel=0.010, n=2)
    p.rod("chrom", (0.007, 0.47, -0.32), (0.007, 1.262, -0.32), 0.009, "#c5c8ca", sides=8)
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Geräte der Bäckerei
def brotschneidemaschine():
    """Brotschneidemaschine auf dem Rückbuffet: Haube, Messerrahmen, Ablage. Vorn +z."""
    p = Shop("brotschneidemaschine", ao=0.12)
    p.wear, p.fett = 0.67, 0.33
    for x in (-0.22, 0.22):
        for z in (-0.22, 0.22):
            p.lathe("gummi", [(0.018, 0), (0.016, 0.02)], "#111111", seg=10, center=(x, 0, z))
    side = Polygon([(-0.29, 0.02), (0.31, 0.02), (0.31, 0.10), (0.12, 0.14), (0.06, 0.40), (-0.05, 0.47), (-0.22, 0.47), (-0.29, 0.38)]).buffer(-0.02).buffer(0.02, quad_segs=3)
    for x in (-0.275, 0.235):                                    # Seitenteile, Profil in z/y
        p.place((x, 0, 0), rot(-90))
        p.plate("lack", side, -0.04, 0.0, "#ded8cb", bevel=0.007)
        p.place()
    p.box("lack", (0, 0.075, 0.0), (0.475, 0.11, 0.56), "#d2ccbf", bevel=0.006)
    p.box("stahl", (0, 0.135, 0.17), (0.468, 0.008, 0.26), "#a9adb0", bevel=0.002, turn=rot(0, 8))
    p.box("stahl", (0, 0.135, -0.14), (0.468, 0.008, 0.26), "#a9adb0", bevel=0.002)
    p.box("stahl", (0, 0.43, -0.02), (0.468, 0.035, 0.05), "#8f9498", bevel=0.006)
    for k in range(27):                                         # Messer
        x = -0.221 + k * 0.017
        p.box("chrom", (x, 0.28, 0.02 - 0.012), (0.0014, 0.29, 0.012), "#c9cdd0", n=0, turn=rot(0, -8))
    p.box("stahl", (0, 0.24, -0.20), (0.44, 0.17, 0.012), "#b4b8bb", bevel=0.004, turn=rot(0, -10))        # Schieber
    laib(p, "a", (0.0, 0.140, -0.105), rot(0), 1.0, "drin")
    p.rod("lack", (0.29, 0.13, 0.02), (0.29, 0.40, 0.17), 0.011, "#2b2d30", sides=10)                       # Hebel
    p.blob("plastik", (0.29, 0.415, 0.18), (0.022, 0.022, 0.022), "#b3261e", seg=12, rings=8)
    p.lathe("chrom", [(0.03, 0), (0.03, 0.012), (0.012, 0.02), (0, 0.02)], "#b5b9bc", seg=14, axis="x", center=(0.276, 0.125, 0.017))
    for k, c in enumerate(("#2fa056", "#b3261e")):
        p.lathe("plastik", [(0.013, 0), (0.013, 0.006), (0.010, 0.010), (0, 0.010)], c, seg=12, axis="z", center=(-0.15 + k * 0.045, 0.075, 0.281))
    p.label("brottuete", (0.12, 0.075, 0.2815), (0.055, 0.08))
    rng = seed("kruemel")
    p.wear = 0.0
    for k in range(26):
        x, z = rng.uniform(-0.21, 0.21), rng.uniform(0.07, 0.27)
        p.blob("essen", (x, 0.141 - (z - 0.17) * 0.14, z), (rng.uniform(0.0015, 0.004), 0.0016, 0.0025), "#c99350" if k % 3 else "#7d481c", seg=5, rings=3, name=str(k))
    return p


def backofen():
    """Zwei Ladenbacköfen übereinander auf fahrbarem Gestell: Glastür, Glut, Bleche mit Backwaren; vorn +z."""
    p = Shop("backofen", split=0.0, ao=0.12)
    p.wear, p.fett = 0.67, 0.67
    W, D = 0.80, 0.70
    for x in (-0.36, 0.36):
        for z in (-0.30, 0.30):
            p.rod("stahl", (x, 0.08, z), (x, 0.52, z), 0.016, "#7d8286", sides=5, cap=False)
            p.lathe("gummi", [(0.032, -0.012), (0.034, 0), (0.032, 0.012)], "#17181a", seg=9, axis="x", center=(x, 0.034, z))
            p.box("stahl", (x, 0.072, z), (0.03, 0.03, 0.05), "#7d8286", n=0)
    for y in (0.18, 0.30, 0.42):                                # Einschub unten mit leeren Blechen
        for x in (-0.345, 0.345):
            p.box("stahl", (x, y, 0), (0.02, 0.012, 0.62), "#8b9094", n=0)
        if y != 0.30:
            p.box("eisen", (0, y + 0.012, 0.0), (0.676, 0.012, 0.58), "#3c3e41", n=0)
            p.box("eisen", (0, y + 0.020, 0.29), (0.676, 0.022, 0.008), "#45474a", n=0)
    for lvl, y0 in enumerate((0.52, 1.14)):
        H = 0.60
        t = 0.045
        c = OFENSTAHL
        p.box("stahl", (0, y0 + t / 2, 0), (W, t, D), c, bevel=0.006)
        p.box("stahl", (0, y0 + H - 0.055, 0), (W, 0.11, D), c, bevel=0.006)
        for x in (-W / 2 + 0.03, W / 2 - 0.03):
            p.box("stahl", (x, y0 + H / 2, 0), (0.06, H - 0.01, D - 0.002), c, n=0)
        p.box("eisen", (0, y0 + H / 2, -D / 2 + 0.02), (W - 0.1, H - 0.1, 0.02), "#241a14", n=0)
        # Garraum: glühend
        p.glow = 0.55
        p.box("eisen", (0, y0 + t + 0.004, 0.0), (W - 0.12, 0.006, D - 0.08), "#8a4a20", n=0)
        p.box("eisen", (0, y0 + 0.27, -D / 2 + 0.034), (W - 0.12, 0.43, 0.006), "#8f4b1f", n=0)
        for x in (-W / 2 + 0.063, W / 2 - 0.063):
            p.box("eisen", (x, y0 + 0.27, 0.0), (0.006, 0.43, D - 0.08), "#7c3f1a", n=0)
        p.glow = 3.4
        p.box("licht", (W / 2 - 0.09, y0 + 0.27, 0.28), (0.012, 0.36, 0.012), "#ffb45e", n=0)
        p.glow = 2.2
        p.box("licht", (0, y0 + H - 0.1125, -0.1), (0.56, 0.006, 0.012), "#ff7a2c", n=0)
        p.glow = 0.0
        w0 = p.wear
        for k, y in enumerate((y0 + 0.12, y0 + 0.28)):
            p.box("eisen", (0, y, 0.0), (0.62, 0.010, 0.56), "#4a4745", n=0)
            for x in (-0.320, 0.320):                            # Auflage an den Seiten
                p.box("stahl", (x, y - 0.008, 0.0), (0.032, 0.010, 0.60), "#5a4a3c", n=0)
            p.wear = 0.0
            rng = seed(f"ofen{lvl}{k}")
            for i in range(10):
                x, z = -0.24 + 0.12 * (i % 5), 0.05 + 0.13 * (i // 5)
                if (lvl, k) == (1, 0):
                    if i % 5 < 4:
                        crois(p, (x + 0.06, y + 0.005, z), rot(rng.uniform(-10, 10)), fine=False, sides=4, s=0.72)
                else:
                    roll(p, "ab"[lvl], (x, y + 0.005, z), rot(rng.uniform(0, 360)), 1.0, str(i), seg=8, rings=2)
            p.wear = w0
        # Tür
        z = D / 2 + 0.018
        for dy, hh in ((0.055, 0.06), (0.455, 0.06)):
            p.box("stahl", (0, y0 + dy + 0.0, z), (W - 0.03, hh, 0.036), "#777b80", bevel=0.007)
        for x in (-0.36, 0.36):
            p.box("stahl", (x, y0 + 0.255, z), (0.05, 0.35, 0.036), "#777b80", bevel=0.007)
        p.alpha = 0.22
        p.box("glas", (0, y0 + 0.255, z + 0.004), (0.68, 0.345, 0.010), "#6b4022", n=0)
        p.rod("chrom", (-0.31, y0 + 0.465, z + 0.055), (0.31, y0 + 0.465, z + 0.055), 0.011, "#c9ccce", sides=7)
        for x in (-0.27, 0.27):
            p.rod("chrom", (x, y0 + 0.465, z + 0.012), (x, y0 + 0.465, z + 0.055), 0.008, "#b5b9bc", sides=5, cap=False)
        # Bedienung
        p.box("plastik", (0.05, y0 + 0.545, D / 2 + 0.004), (0.62, 0.078, 0.012), "#1b1c1f", bevel=0.004)
        p.glow = 1.8
        p.label("ofen_anzeige", (-0.13, y0 + 0.545, D / 2 + 0.0108), (0.15, 0.052))
        p.glow = 0.0
        for k in range(3):
            q = (0.04 + k * 0.10, y0 + 0.545, D / 2 + 0.010)
            p.lathe("plastik", [(0.026, 0), (0.024, 0.016), (0, 0.018)], "#2b2d31", seg=9, axis="z", center=q)
            p.box("lack", (q[0], q[1] + 0.012, q[2] + 0.0172), (0.003, 0.016, 0.002), "#e8e4d8", n=0)
        for k in range(5):
            p.box("matt", (-0.345, y0 + 0.53 + k * 0.010, D / 2 + 0.001), (0.06, 0.004, 0.003), "#0c0d0e", n=0)
    # Dampfhaube obenauf
    prof = Polygon([(-0.40, 0.0), (0.40, 0.0), (0.40, 0.05), (0.15, 0.17), (-0.15, 0.17), (-0.40, 0.05)])
    p.place((0, 1.74, 0))
    p.plate("stahl", prof, -0.30, 0.42, "#6c7075", bevel=0.006)
    p.place()
    p.lathe("alu", [(0.085, 1.91), (0.085, 2.35)], "#8d9195", seg=12)
    for y in (1.96, 2.15, 2.34):
        p.lathe("alu", [(0.0845, y - 0.008), (0.091, y), (0.0845, y + 0.008)], "#7a7e82", seg=12)
    p.solid((0, 0.95, 0.01), (0.82, 1.90, 0.76))
    return p


def tueten():
    out = []
    p = Shop("tuetenstapel", ao=0.04)                           # Halter mit Papiertüten
    p.box("eiche", (0, 0.008, 0), (0.24, 0.016, 0.20), "#8a5d35", bevel=0.004)
    p.box("eiche", (0, 0.10, -0.092), (0.24, 0.18, 0.016), "#8a5d35", bevel=0.004)
    rng = seed("tueten")
    for k in range(9):
        t = rot(rng.uniform(-0.6, 0.6), -16)
        c = np.array([rng.uniform(-0.004, 0.004), 0.135 + rng.uniform(-0.004, 0.006), -0.060 + k * 0.0105])
        p.box("papier", c, (0.17, 0.24, 0.0105), mix("#c99c66", "#000000", 0.04 * (k % 3)), n=0, turn=t)
    p.label("brottuete", c + t @ np.array([0, 0, 0.0055]), (0.168, 0.238), turn=t)
    p.rod("messing", (-0.12, 0.05, 0.062), (0.12, 0.05, 0.062), 0.004, MESSING, sides=6)
    for x in (-0.115, 0.115):
        p.rod("messing", (x, 0.012, 0.062), (x, 0.05, 0.062), 0.004, MESSING, sides=6, cap=False)
    out.append(p)
    p = Shop("brotpapier", ao=0.04)                             # Rolle Einschlagpapier mit Abreißkante
    for x in (-0.20, 0.20):
        p.place((x, 0, 0), rot(-90))
        p.plate("eisen", Polygon([(-0.09, 0), (0.09, 0), (0.085, 0.03), (0.03, 0.13), (-0.03, 0.13), (-0.085, 0.03)]).buffer(-0.006).buffer(0.006), -0.005, 0.005, "#2c2d2f", bevel=0.002)
        p.place()
    p.lathe("papier", [(0.018, -0.18), (0.055, -0.18), (0.055, 0.18), (0.018, 0.18)], "#cfa876", seg=22, axis="x", center=(0, 0.085, 0))
    p.rod("eisen", (-0.21, 0.085, 0), (0.21, 0.085, 0), 0.008, "#2c2d2f", sides=8)
    strip(p, "papier", [(0.052, 0.10), (0.064, 0.07), (0.075, 0.03), (0.10, 0.006), (0.17, 0.004)][::-1], -0.178, 0.178, "#d3ae7e")
    p.box("stahl", (0, 0.022, 0.092), (0.40, 0.005, 0.022), "#a9adb0", bevel=0.001, turn=rot(0, 20))
    out.append(p)
    p = Shop("tuete_gefuellt", ao=0.05)                         # Papiertüte mit herausschauendem Brot
    n = 20
    sx, sz = _super(n, 0.3)
    fold = np.where(np.arange(n) % 2 == 0, 1.0, 0.95)
    rows = [np.column_stack([sx * 0.085 * k * fold, np.full(n, y) + 0.006 * np.sin(np.arange(n) * 2.1) * (y > 0.2), sz * 0.05 * k * fold]) for y, k in ((0, 0.97), (0.10, 1.0), (0.21, 0.98), (0.26, 1.02))]
    loft(p, "papier", rows, srgb("#c99c66"))
    p.label("brottuete", (0, 0.125, 0.0503), (0.15, 0.20))
    baguette(p, (0.03, 0.195, 0.0), rot(20, 0, 82), 1.0, "x", length=0.36)
    baguette(p, (-0.03, 0.188, 0.0), rot(-10, 0, 97), 0.95, "y", length=0.36)
    out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Café: Geschirr
def kaffee(p, c, r, y, cell="crema"):
    """Oberfläche des Getränks."""
    pie(p, "feucht", (c[0], c[1] + y, c[2]), r, 0, 360, seg=14, cell=cell)


def henkel(p, c, r, y0, y1, out, col, t=0.0045, sides=6, n=8, yaw=0.0, tint=False):
    """Griff einer Tasse: Bogen nach +x (mit `yaw` gedreht)."""
    q = np.array([(r + out * math.sin(math.pi * k / (n - 1)) ** 0.8, y1 + (y0 - y1) * k / (n - 1), 0.0) for k in range(n)])
    p.tube("keramik", q @ rot(yaw).T + np.asarray(c, float), t, col, sides=sides, cap=False)


def cup(p, c, r=0.040, h=0.062, col=PORZELLAN, seg=16, fill="crema", yaw=0.0, wide=0.62, band=None):
    f = r * wide
    prof = [(f * 0.80, 0), (f * 0.86, 0.004), (f, 0.006), (r * 0.90, h * 0.42), (r, h * 0.97), (r - 0.0015, h), (r - 0.004, h * 0.97), (r * 0.86, h * 0.5), (f * 0.8, 0.012), (0, 0.010)]
    if fill:
        prof = prof[:7] + [(r - 0.006, h * 0.80)]
    elif seg < 14:                                               # in Stapeln und auf Regalen: einfacher
        prof, seg = [(f * 0.82, 0), (f, 0.005), (r * 0.90, h * 0.42), (r, h), (r - 0.004, h * 0.97), (f * 0.8, 0.012), (0, 0.010)], min(seg, 11)
    p.lathe("keramik", prof, col, seg=seg, center=c, crease=60)
    low = seg < 14 and not fill
    henkel(p, c, r * 0.93, h * 0.24, h * 0.82, 0.021, col, yaw=yaw, sides=4 if low else 6, n=5 if low else 8)
    if fill:
        kaffee(p, c, r - 0.0052, h * 0.82, fill)


def saucer(p, c, r=0.072, col=PORZELLAN, seg=20):
    p.lathe("keramik", [(r * 0.50, 0), (r * 0.54, 0.003), (r * 0.98, 0.012), (r, 0.0145), (r * 0.97, 0.015), (r * 0.48, 0.006), (0, 0.0055)], col, seg=seg, crease=50, center=c)


def loeffel(p, a, b, col="#cfd2d4"):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = (b - a) / np.linalg.norm(b - a)
    p.tube("chrom", [a, a + (b - a) * 0.5 + (0, 0.002, 0), b], [0.0024, 0.0015, 0.0018], col, sides=5, flat=0.6)
    p.blob("chrom", b + d * 0.010, (0.0072, 0.0028, 0.0125), col, seg=8, rings=4, turn=rot(math.degrees(math.atan2(d[0], d[2]))))


def geschirr():
    out = []
    for n, r, h, cell, seg in (("cafe_tasse", 0.040, 0.062, "crema", 18), ("tasse_latte", 0.055, 0.066, "milchschaum", 22)):
        p = Shop(n, ao=0.03)
        p.wear = 0.33
        saucer(p, (0, 0, 0), 0.074 if n == "cafe_tasse" else 0.086, seg=24)
        cup(p, (0, 0.006, 0), r, h, seg=seg, fill=cell, yaw=-35)
        loeffel(p, (-0.030, 0.014, 0.075), (-0.048, 0.0125, -0.005))
        if n == "cafe_tasse":                                        # Keks am Rand
            p.wear = 0.0
            p.box("essen", (0.052, 0.0165, 0.032), (0.030, 0.007, 0.018), "#c08a45", bevel=0.002, turn=rot(40, 0, 8))
        out.append(p)
    p = Shop("tasse_leer", ao=0.03)                             # ausgetrunken: Kaffeerand innen
    saucer(p, (0, 0, 0), 0.074, seg=24)
    cup(p, (0.004, 0.006, 0.002), 0.040, 0.062, seg=18, fill=None, yaw=20)
    p.lathe("feucht", [(0.0352, 0.030), (0.0337, 0.022), (0.024, 0.0195)][::-1], "#5a3218", seg=18, center=(0.004, 0.006, 0.002))
    out[-1:] = [out[-1]]
    pos, nrm, tri, col, uv, uv2 = p.parts["fest"].pop()          # Innenseite: Normalen umdrehen
    p.parts["fest"].append((pos, -nrm, tri[:, [0, 2, 1]], col, uv, uv2))
    loeffel(p, (0.030, 0.014, 0.070), (0.052, 0.0125, 0.000))
    out.append(p)
    p = Shop("becher", ao=0.03)                                 # Henkelbecher, einfärbbar
    p.tint = True
    cup(p, (0, 0, 0), 0.041, 0.092, col="#ffffff", seg=18, fill="crema", yaw=-30, wide=0.86)
    out.append(p)
    p = Shop("untertasse", ao=0.02)
    saucer(p, (0, 0, 0), 0.074, seg=24)
    out.append(p)
    p = Shop("tassen_stapel", ao=0.04)
    for x, z, n, yaw in ((0.0, 0.0, 3, -50), (0.105, 0.012, 3, 20), (0.052, 0.090, 2, 70)):
        for k in range(n):
            cup(p, (x + 0.001 * k, k * 0.040, z), 0.040, 0.060, seg=13, fill=None, yaw=yaw + k * 14)
    out.append(p)
    p = Shop("untertassen_stapel", ao=0.03)
    for k in range(9):
        saucer(p, (0.0012 * (k % 3), k * 0.0068, 0.001 * (k % 2)), 0.074, seg=16)
    out.append(p)
    p = Shop("milchkaennchen", ao=0.03)
    p.wear = 0.67
    n = 18
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    rows = []
    for r, y, lip in ((0.040, 0, 0), (0.044, 0.004, 0), (0.046, 0.045, 0), (0.036, 0.085, 0.2), (0.0355, 0.108, 0.5), (0.0375, 0.118, 1.0)):
        k = np.maximum(0, np.cos(a)) ** 8
        rows.append(np.column_stack([(r + 0.017 * lip * k) * np.sin(a + math.pi / 2), y + 0.007 * lip * k, (r + 0.017 * lip * k) * np.cos(a + math.pi / 2)]))
    loft(p, "chrom", rows, srgb("#c4c8cb"))
    inner = [rows[-1] * (0.95, 1, 0.95), rows[3] * (0.94, 1, 0.94), rows[2] * (0.94, 1, 0.94)]
    pos = np.vstack(inner)
    p.add("chrom", pos, pos * (-1, 0, -1) + (0, 0.004, 0), [t for i in range(2) for k in range(n) for t in ((i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n), (i * n + k, (i + 1) * n + (k + 1) % n, (i + 1) * n + k))], "#7d8184")
    kaffee(p, (0, 0, 0), 0.034, 0.082, "milchschaum")
    p.tube("chrom", curve([(-0.034, 0.104, 0), (-0.062, 0.100, 0), (-0.070, 0.066, 0), (-0.045, 0.030, 0)], 9), 0.0042, "#c4c8cb", sides=6, flat=0.6)
    out.append(p)
    p = Shop("wasserkaraffe", ao=0.03)
    p.alpha = 0.10
    prof = [(0.044, 0), (0.048, 0.006), (0.048, 0.12), (0.040, 0.165), (0.026, 0.195), (0.027, 0.225), (0.034, 0.245)]
    p.lathe("glas", prof, "#dceff0", seg=20)
    p.lathe("glas", [(r - 0.0025, y + 0.002) for r, y in prof][::-1], "#dceff0", seg=20)
    p.alpha = 0.28
    p.lathe("glas", [(0.044, 0.006), (0.0445, 0.118), (0.0425, 0.140), (0, 0.140)], "#bfe0e4", seg=18)
    p.lathe("glas", [(0, 0.003), (0.046, 0.003)][::-1], "#bfe0e4", seg=18)
    p.wear = 0.0
    for x, z, y, t in ((0.016, 0.008, 0.128, 24), (-0.014, -0.010, 0.120, -30)):      # Zitronenscheiben
        p.place((x, y, z), rot(t, 62))
        p.lathe("feucht", [(0.021, -0.002), (0.021, 0.002), (0.0185, 0.0022)], "#e8c92c", seg=12)
        p.lathe("feucht", [(0.0185, 0.0022), (0, 0.0022)], "#f6ea9a", seg=12)
        p.lathe("feucht", [(0, -0.002), (0.021, -0.002)], "#f6ea9a", seg=12)
        p.place()
    out.append(p)
    p = Shop("wasserglas", ao=0.03)
    p.alpha = 0.09
    prof = [(0.028, 0), (0.030, 0.004), (0.034, 0.105)]
    p.lathe("glas", prof, "#dceff0", seg=16)
    p.lathe("glas", [(r - 0.002, y + 0.004) for r, y in prof][::-1], "#dceff0", seg=16)
    p.alpha = 0.30
    p.lathe("glas", [(0.028, 0.008), (0.0305, 0.062), (0, 0.062)], "#bfe0e4", seg=14)
    out.append(p)
    p = Shop("zuckerstreuer", ao=0.03)
    p.lathe("matt", [(0.028, 0.003), (0.030, 0.010), (0.031, 0.066), (0.015, 0.072), (0, 0.075)], "#fbfaf5", seg=14)
    p.alpha = 0.07
    p.lathe("glas", [(0.031, 0), (0.034, 0.004), (0.034, 0.092), (0.030, 0.104)], "#e2f0ee", seg=16)
    p.wear = 0.67
    p.lathe("chrom", [(0.0325, 0.100), (0.0335, 0.103), (0.0335, 0.118), (0.026, 0.130), (0.010, 0.135), (0.007, 0.135)], "#c6cacc", seg=18)
    p.tube("chrom", [(0, 0.128, 0.0), (0.004, 0.148, 0.003), (0.013, 0.156, 0.010)], 0.0055, "#c6cacc", sides=8)
    out.append(p)
    p = Shop("serviettenhalter", ao=0.04)
    for z in (-0.032, 0.032):
        p.place((0, 0, z))
        ring = rrect(0.13, 0.105, 0.03, c=(0, 0.056))
        p.plate("eiche", ring, -0.004, 0.004, "#8a5d35", bevel=0.0015)
        p.place()
    p.box("eiche", (0, 0.006, 0), (0.125, 0.012, 0.07), "#8a5d35", bevel=0.002)
    rng = seed("servietten")
    for k in range(9):
        p.box("papier", (rng.uniform(-0.002, 0.002), 0.070 + rng.uniform(-0.003, 0.004), -0.0245 + k * 0.0061), (0.118, 0.118, 0.0048), "#f3eee2" if k % 2 else "#e6dfd0", n=0, turn=rot(0, rng.uniform(-2, 2), rng.uniform(-2, 2)))
    out.append(p)
    p = Shop("siruppflaschen", ao=0.05)
    p.box("eiche", (0, 0.010, 0), (0.40, 0.020, 0.115), "#6d4526", bevel=0.004)
    for k, c in enumerate(("#d9b04a", "#8a4312", "#4a260f", "#2f7d50")):
        x = -0.144 + k * 0.096
        full = (0.17, 0.12, 0.19, 0.07)[k]
        q = (x, 0.020, 0)
        body = [(0.030, 0), (0.0345, 0.004), (0.0345, 0.185), (0.026, 0.212), (0.0135, 0.236), (0.0135, 0.262)]
        p.lathe("feucht", [(0.029, 0.003), (0.0315, 0.006), (0.0315, full), (0, full)], c, seg=14, center=q)
        p.alpha = 0.07
        p.lathe("glas", body, "#e6efe8", seg=16, center=q)
        p.wrap(f"sirup_{k}", 0.0349, 0.045, 0.145, arc=(-100, 100), seg=12, center=q)
        p.lathe("plastik", [(0.015, 0.258), (0.015, 0.284), (0.006, 0.288), (0.0045, 0.318), (0.010, 0.320), (0.010, 0.330), (0, 0.331)], "#1d1e20" if k % 2 else "#e8e4da", seg=12, center=q)
        p.tube("plastik", [(x, 0.344, 0), (x, 0.346, 0.028), (x, 0.336, 0.042)], 0.0042, "#1d1e20" if k % 2 else "#e8e4da", sides=6)
    out.append(p)
    p = Shop("kuchenglocke", ao=0.05)                           # Glashaube mit Kuchen auf Fuß
    p.lathe("keramik", [(0.085, 0), (0.080, 0.006), (0.026, 0.022), (0.022, 0.07), (0.05, 0.090), (0.165, 0.100), (0.172, 0.106), (0.166, 0.108), (0, 0.104)], PORZELLAN, seg=28, crease=50)
    p.wear = 0.0
    cake(p, "kaese", (0, 0.105, 0), a0=60, a1=330, seg=26, r=0.125)
    p.wear = 0.33
    p.alpha = 0.09
    dome = [(0.150, 0.109), (0.150, 0.200), (0.140, 0.235), (0.112, 0.265), (0.070, 0.285), (0.020, 0.294)]
    p.lathe("glas", dome, "#dcece8", seg=26, crease=60)
    p.lathe("glas", [(r - 0.003, y - 0.002) for r, y in dome][::-1], "#dcece8", seg=26, crease=60)
    p.lathe("glas", [(0.153, 0.108), (0.154, 0.111), (0.151, 0.114)], "#eaf6f2", seg=26)
    p.lathe("messing", [(0.020, 0.292), (0.008, 0.298), (0.007, 0.306), (0.015, 0.316), (0.015, 0.324), (0.008, 0.332), (0, 0.334)], MESSING, seg=14)
    out.append(p)
    p = Shop("keksglas", ao=0.05)
    rng = seed("kekse")
    p.wear = 0.0
    for k in range(20):
        th, l = rng.uniform(0, 6.28), k // 4
        q = (0.032 * math.cos(th + k * 1.6), 0.014 + l * 0.031 + rng.uniform(0, 0.010), 0.032 * math.sin(th + k * 1.6))
        p.place(q, rot(rng.uniform(0, 360), rng.uniform(15, 80)))
        p.lathe("essen", [(0.025, 0), (0.028, 0.004), (0.024, 0.009), (0, 0.010)], "#c98f4a" if k % 3 else "#5b3419", seg=9)
        p.lathe("essen", [(0, 0), (0.025, 0)], "#a8713a" if k % 3 else "#4b2a14", seg=9)
        p.place()
    p.wear = 0.33
    p.alpha = 0.10
    p.lathe("glas", [(0.066, 0.006), (0, 0.006)], "#dcece8", seg=20)
    p.lathe("glas", [(0.066, 0), (0.072, 0.006), (0.074, 0.12), (0.070, 0.185), (0.056, 0.205)], "#dcece8", seg=20)
    p.lathe("nussbaum", [(0.057, 0.203), (0.061, 0.205), (0.061, 0.222), (0.056, 0.227), (0, 0.227)], "#6b452a", seg=20)
    p.lathe("nussbaum", [(0.008, 0.226), (0.014, 0.240), (0.010, 0.250), (0, 0.252)], "#6b452a", seg=12)
    out.append(p)
    p = Shop("to_go_becher", ao=0.04)                           # Becher mit Deckel und ein gestürzter Stapel
    q = (-0.052, 0, 0.02)
    p.lathe("papier", [(0.029, 0), (0.0405, 0.112)], "#f3efe6", seg=18, center=q)
    p.wrap("becher_togo", 0.0318, 0.026, 0.084, seg=18, center=q, r1=0.0378)
    p.lathe("plastik", [(0.0395, 0.1085), (0.043, 0.108), (0.0435, 0.113), (0.041, 0.116), (0.040, 0.124), (0.036, 0.126), (0.034, 0.120), (0, 0.120)], "#1d1e20", seg=18, center=q)
    q = (0.045, 0, -0.005)
    for k in range(9):
        y = k * 0.013
        p.lathe("papier", [(0.0388, y + 0.0005), (0.0425, y), (0.0425, y + 0.006), (0.0405, y + 0.007), (0.0395, y + 0.0165)], "#f3efe6" if k % 2 else "#e4ddcf", seg=16, center=q)
    y = 8 * 0.013 + 0.007
    p.lathe("papier", [(0.0405, y), (0.029, y + 0.106), (0.028, y + 0.104), (0, y + 0.103)], "#f3efe6", seg=16, center=q)
    p.wrap("becher_togo", 0.0382, y + 0.026, y + 0.080, seg=16, center=q, r1=0.0322)
    out.append(p)
    for k in range(3):
        p = Shop(f"bohnentuete_{'abc'[k]}", ao=0.04)
        bohnentuete(p, (0, 0, 0), k)
        out.append(p)
    return out


def bohnentuete(p, c, k, yaw=0.0):
    """Kaffeetüte mit Seitenfalten und umgeschlagenem Kopf."""
    n = 16
    sx, sz = _super(n, 0.25)
    pinch = 1 - 0.28 * np.exp(-((np.abs(sz)) / 0.35) ** 2) * (np.abs(sx) > 0.9)
    bg = ("#22201e", "#b5533a", "#d8c7a4")[k]
    rows = [np.column_stack([sx * w / 2 * (pinch if y > 0.03 else 1), np.full(n, y), sz * d / 2]) @ rot(yaw).T + np.asarray(c, float)
            for y, w, d in ((0.0, 0.094, 0.062), (0.03, 0.098, 0.066), (0.148, 0.098, 0.066), (0.185, 0.097, 0.030), (0.205, 0.098, 0.010))]
    loft(p, "papier", rows, srgb(bg), caps=(False, True))
    p.label(f"bohnentuete_{k}", np.asarray(c, float) + rot(yaw) @ np.array([0, 0.078, 0.0338]), (0.086, 0.122), turn=rot(yaw))
    p.box("papier", np.asarray(c, float) + rot(yaw) @ np.array([0, 0.196, 0.009]), (0.099, 0.022, 0.008), mix(bg, "#000000", 0.15), n=0, turn=rot(yaw, -10))
    p.box("messing", np.asarray(c, float) + rot(yaw) @ np.array([0, 0.196, 0.0145]), (0.10, 0.004, 0.002), MESSING, n=0, turn=rot(yaw, -10))


# --------------------------------------------------------------------------------------------------- Siebträger und Mühle
def _siebtraeger_griff(p, c, yaw=0.0, drip=True):
    """Siebträger: Ring, Holzgriff nach +z, doppelter Auslauf."""
    old = (p.at, p.turn)
    p.place(np.asarray(c, float), rot(yaw))
    p.lathe("chrom", [(0.026, -0.030), (0.034, -0.022), (0.036, 0.0), (0.039, 0.002), (0.039, 0.010), (0.034, 0.012)], "#b9bdc0", seg=14)
    p.lathe("chrom", [(0, -0.031), (0.026, -0.030)][::-1], "#8d9194", seg=14)
    p.tube("chrom", [(0, -0.008, 0.034), (0, -0.012, 0.060), (0, -0.017, 0.080)], [0.0075, 0.0065, 0.0085], "#b9bdc0", sides=8)
    p.tube("nussbaum", curve([(0, -0.016, 0.078), (0, -0.020, 0.100), (0, -0.026, 0.140), (0, -0.031, 0.172), (0, -0.032, 0.180)], 9),
           [0.0095, 0.012, 0.0135, 0.0125, 0.0115, 0.012, 0.0135, 0.013, 0.007], "#7a4a2a", sides=8)
    if drip:
        p.lathe("chrom", [(0.006, -0.044), (0.0085, -0.030)], "#b9bdc0", seg=10)
        for s in (-1, 1):
            p.tube("chrom", [(0, -0.040, 0), (s * 0.010, -0.046, 0.002), (s * 0.014, -0.058, 0.004)], 0.0048, "#b9bdc0", sides=7)
    p.at, p.turn = old


def siebtraeger():
    """Zweigruppige Siebträgermaschine, Bedienseite +z, 78 cm breit."""
    p = Shop("siebtraeger", split=0.0, ao=0.12)
    p.wear, p.fett = 0.67, 0.33
    W = 0.76
    dark, steel = "#2a2c2f", "#a7abae"
    for x in (-0.31, 0.31):
        for z in (-0.18, 0.18):
            p.lathe("chrom", [(0.024, 0), (0.024, 0.008), (0.013, 0.014), (0.013, 0.046)], "#b9bdc0", seg=14, center=(x, 0, z))
    p.box("stahl", (0, 0.078, 0.0), (W, 0.072, 0.50), dark, bevel=0.010, n=2)
    p.box("stahl", (0, 0.122, 0.135), (W - 0.03, 0.018, 0.235), "#8b8f93", bevel=0.004)          # Tropfschale mit Gitter
    p.box("matt", (0, 0.1315, 0.135), (W - 0.06, 0.002, 0.205), "#0c0d0e", n=0)
    for k in range(23):
        p.box("chrom", (-0.341 + k * 0.031, 0.1345, 0.135), (0.007, 0.005, 0.205), "#c3c7ca", n=0)
    for z in (0.06, 0.21):
        p.box("chrom", (0, 0.1325, z), (W - 0.06, 0.004, 0.006), "#c3c7ca", n=0)
    # Rückwand und Kopf als Profil, Wangen aus Nussbaum mit Messingkante
    back = Polygon([(-0.235, 0.11), (0.005, 0.11), (0.005, 0.285), (0.150, 0.300), (0.172, 0.325), (0.120, 0.425), (0.095, 0.440), (-0.235, 0.440)])
    p.place((0, 0, 0), rot(-90))
    p.plate("stahl", back.buffer(-0.008).buffer(0.008, quad_segs=2), -W / 2 + 0.018, W / 2 - 0.018, "#3a3d41", bevel=0.0)
    cheek = Polygon([(-0.250, 0.045), (0.255, 0.045), (0.262, 0.125), (0.060, 0.150), (0.052, 0.262), (0.180, 0.292), (0.192, 0.330), (0.132, 0.442), (0.100, 0.458), (-0.250, 0.458)]).buffer(-0.018).buffer(0.018, quad_segs=2)
    for x in (-W / 2, W / 2 - 0.02):
        p.plate("nussbaum", cheek, x, x + 0.02, "#6d432a", bevel=0.004, crease=40)
    p.place()
    # Schräge Blende: Tasten, Manometer, Leuchten
    n0, tl = math.degrees(math.atan2(0.052, 0.100)), None
    face = rot(0, -n0)
    o = np.array([0, 0.375, 0.1465])
    on = lambda x, y, z=0.0: o + face @ np.array([x, y, z])
    p.box("stahl", on(0, 0, 0.001), (W - 0.05, 0.098, 0.004), "#54585c", bevel=0.0015, turn=face)
    for x in (-0.18, 0.18):
        p.box("plastik", on(x, -0.022, 0.005), (0.128, 0.036, 0.008), "#141517", bevel=0.003, turn=face)
        p.glow = 0.7
        p.label("brueh_tasten", on(x, -0.022, 0.0093), (0.116, 0.031), turn=face)
        p.glow = 0.0
    for x in (-0.048, 0.048):
        old = (p.at, p.turn)
        p.place(on(x, 0.004, 0.0), face)
        p.lathe("chrom", [(0.036, 0), (0.037, 0.010), (0.034, 0.013), (0.032, 0.011)], "#c3c7ca", seg=16, axis="z")
        p.label("manometer", (0, 0, 0.0105), (0.062, 0.062), inset=0.0)
        p.alpha = 0.06
        p.lathe("glas", [(0.033, 0.012), (0.015, 0.0145), (0, 0.015)], "#ffffff", seg=16, axis="z")
        p.at, p.turn = old
    p.box("lack", on(-0.215, 0.028, 0.004), (0.17, 0.034, 0.004), "#1c1d1f", bevel=0.0015, turn=face)
    p.label("maschinenschild", on(-0.215, 0.028, 0.0065), (0.140, 0.031), turn=face)
    p.glow = 3.0
    for k, c in enumerate(("#ff5a2a", "#5dff8a")):
        p.box("licht", on(0.225 + k * 0.03, 0.028, 0.004), (0.009, 0.009, 0.004), c, n=0, turn=face)
    p.glow = 0.0
    # Brühgruppen
    for x in (-0.18, 0.18):
        q = (x, 0, 0.125)
        p.lathe("chrom", [(0.030, 0.232), (0.044, 0.236), (0.046, 0.244), (0.046, 0.262), (0.040, 0.270), (0.040, 0.300)], "#c3c7ca", seg=16, center=q)
        p.lathe("eisen", [(0, 0.234), (0.030, 0.232)][::-1], "#4a3a2c", seg=16, center=q)
    _siebtraeger_griff(p, (-0.18, 0.228, 0.125), yaw=8)
    _siebtraeger_griff(p, (0.18, 0.228, 0.125), yaw=-24)
    # Dampflanzen, Heißwasser, Drehknöpfe
    for s in (-1, 1):
        x = s * 0.325
        p.tube("chrom", curve([(x, 0.300, 0.110), (x, 0.268, 0.170), (x + s * 0.004, 0.230, 0.190), (x + s * 0.008, 0.170, 0.196), (x + s * 0.012, 0.150, 0.206)], 11), 0.0052, "#c9ccce", sides=8)
        p.tube("gummi", [(x + s * 0.0035, 0.236, 0.188), (x + s * 0.0062, 0.196, 0.1935)], 0.0092, "#17181a", sides=8)
        old = (p.at, p.turn)
        p.place(on(s * 0.325, -0.004, 0.0), face)
        p.lathe("chrom", [(0.010, 0), (0.010, 0.012)], "#b9bdc0", seg=10, axis="z")
        p.lathe("nussbaum", [(0.008, 0.010), (0.020, 0.010), (0.025, 0.013), (0.025, 0.030), (0.020, 0.035), (0, 0.036)], "#5d3921", seg=14, axis="z")
        p.at, p.turn = old
    p.tube("chrom", curve([(0, 0.300, 0.110), (0, 0.262, 0.158), (0, 0.225, 0.162)], 7), 0.0065, "#c9ccce", sides=8)
    # Gestell oben mit Tassen
    y = 0.440
    p.box("stahl", (0, y + 0.004, -0.07), (W - 0.05, 0.006, 0.30), "#8b8f93", bevel=0.002)
    rail = [(-0.345, 0.075), (0.345, 0.075), (0.345, -0.215), (-0.345, -0.215), (-0.345, 0.075)]
    p.tube("messing", [(x, y + 0.045, z) for x, z in rail], 0.005, MESSING, sides=7, cap=False)
    for x, z in rail[:4] + [(0.0, 0.075)]:
        p.rod("messing", (x, y, z), (x, y + 0.045, z), 0.004, MESSING, sides=6, cap=False)
    rng = seed("tassen oben")
    p.fett = 0.0
    p.wear = 0.33
    for i in range(12):
        x, z = -0.285 + (i % 6) * 0.105 + rng.uniform(-0.004, 0.004), 0.025 - 0.105 * (i // 6)
        if i in (4, 9):
            continue
        cup(p, (x, y + 0.007, z), 0.038, 0.056, seg=11, fill=None, yaw=rng.uniform(-80, 80))
        if i in (1, 7, 8):
            cup(p, (x + 0.001, y + 0.045, z), 0.038, 0.056, seg=11, fill=None, yaw=rng.uniform(-80, 80))
    # Zwei Tassen unter der linken Gruppe, Kännchen rechts
    for x in (-0.222, -0.138):
        cup(p, (x, 0.137, 0.135), 0.030, 0.050, seg=14, fill="crema", yaw=-60 if x < -0.2 else 60)
    # Rückseite zur Kundschaft
    p.box("lack", (0, 0.27, -0.2365), (0.36, 0.085, 0.006), "#1c1d1f", bevel=0.002)
    p.label("maschinenschild", (0, 0.27, -0.2402), (0.32, 0.074), turn=rot(180))
    p.box("messing", (0, 0.27, -0.2355), (0.372, 0.097, 0.004), MESSING, bevel=0.0015)
    for k in range(9):
        p.box("matt", (0, 0.35 + k * 0.009, -0.2355), (0.44, 0.004, 0.002), "#0c0d0e", n=0)
    p.tube("gummi", curve([(0.30, 0.15, -0.236), (0.30, 0.10, -0.262), (0.31, 0.02, -0.266), (0.36, 0.008, -0.262)], 9), 0.008, "#141517", sides=7)
    p.solid((0, 0.23, 0), (0.80, 0.46, 0.52))
    return p


def kaffeemuehle():
    p = Shop("kaffeemuehle", ao=0.08)
    p.wear, p.fett = 0.67, 0.33
    p.box("lack", (0, 0.022, 0.02), (0.17, 0.044, 0.27), DUNKEL, bevel=0.014, n=2)
    p.box("lack", (0, 0.175, -0.035), (0.145, 0.27, 0.145), DUNKEL, bevel=0.022, n=3)
    p.box("chrom", (0, 0.315, -0.030), (0.150, 0.014, 0.150), "#b9bdc0", bevel=0.005)
    p.box("chrom", (0, 0.262, 0.048), (0.052, 0.060, 0.050), "#b9bdc0", bevel=0.010, n=2)          # Auslauf
    p.lathe("chrom", [(0.012, 0.205), (0.020, 0.236)], "#9da1a4", seg=12, center=(0, 0, 0.066))
    for s in (-1, 1):                                                                             # Gabel
        p.tube("chrom", [(s * 0.030, 0.150, 0.036), (s * 0.034, 0.150, 0.075), (s * 0.028, 0.150, 0.100)], 0.004, "#b9bdc0", sides=6)
    p.box("plastik", (0, 0.200, 0.0395), (0.020, 0.030, 0.006), "#b3261e", bevel=0.003)
    p.lathe("stahl", [(0.050, 0.044), (0.056, 0.048), (0.056, 0.060), (0.052, 0.058), (0, 0.050)], "#8b8f93", seg=14, center=(0, 0, 0.090))     # Schale mit Mehl
    p.wear = 0.0
    p.blob("essen", (0.006, 0.052, 0.088), (0.034, 0.012, 0.030), "#3f2413", rough=0.3, seg=9, rings=4)
    rng = seed("mehl")
    for k in range(14):
        p.blob("essen", (rng.uniform(-0.075, 0.075), 0.0445, rng.uniform(0.05, 0.145)), (0.003, 0.0009, 0.002), "#3f2413", seg=5, rings=3, name=str(k))
    p.wear = 0.67
    p.label("maschinenschild", (0.0733, 0.20, -0.035), (0.11, 0.026), turn=rot(90))
    # Bohnenbehälter
    lay = [(0.045, 0.322), (0.050, 0.345), (0.086, 0.410), (0.088, 0.500)]
    p.lathe("feucht", [(0.047, 0.335), (0.082, 0.408), (0.084, 0.448)], "#2c170c", seg=14, center=(0, 0, -0.030))
    pie(p, "feucht", (0, 0.448, -0.030), 0.084, 0, 360, seg=14, cell="bohnen")
    p.alpha = 0.07
    p.lathe("glas", lay, "#e6ddcf", seg=16, center=(0, 0, -0.030))
    p.lathe("plastik", [(0.0865, 0.499), (0.090, 0.498), (0.091, 0.506), (0.084, 0.516), (0.020, 0.522), (0.014, 0.534), (0, 0.535)], "#1b1c1f", seg=16, center=(0, 0, -0.030))
    # Tamper daneben in der Mulde
    q = (0.055, 0.044, 0.125)
    p.lathe("chrom", [(0.0, 0.0), (0.028, 0.0), (0.028, 0.008), (0.012, 0.014), (0.010, 0.024)], "#c3c7ca", seg=12, center=q)
    p.lathe("nussbaum", [(0.010, 0.022), (0.016, 0.034), (0.017, 0.056), (0.010, 0.068), (0, 0.069)], "#7a4a2a", seg=14, center=q)
    return p


def filterkaffee():
    """Selbstbedienung: zwei Pumpkannen auf Tropfblech, Rührstäbchen, Milch."""
    p = Shop("filterkaffee", ao=0.10)
    p.wear, p.fett = 0.67, 0.33
    p.box("stahl", (0, 0.010, 0), (0.62, 0.020, 0.30), "#8b8f93", bevel=0.006)
    for k in range(20):
        p.box("matt", (-0.275 + k * 0.029, 0.0205, 0.075), (0.013, 0.001, 0.11), "#141517", n=0)
    for i, x in enumerate((-0.19, 0.0)):
        q = (x, 0.020, -0.045)
        p.lathe("stahl", [(0.074, 0), (0.078, 0.006), (0.078, 0.250), (0.070, 0.268), (0.058, 0.276)], "#b9bdc0" if i else "#3a3d41", seg=12, center=q)
        p.lathe("plastik", [(0.080, 0.0), (0.081, 0.018), (0.078, 0.020)], "#17181a", seg=12, center=q)
        p.lathe("plastik", [(0.060, 0.272), (0.064, 0.280), (0.064, 0.318), (0.050, 0.330), (0.034, 0.332), (0.034, 0.344), (0, 0.346)], "#17181a", seg=12, center=q)
        p.box("plastik", (x, 0.322, 0.035), (0.052, 0.034, 0.075), "#17181a", bevel=0.010, n=2)
        p.tube("plastik", [(x, 0.310, 0.062), (x, 0.285, 0.070), (x, 0.262, 0.070)], 0.0085, "#17181a", sides=6)
        p.tube("stahl", curve([(x - 0.063, 0.300, -0.045), (x - 0.072, 0.385, -0.060), (x, 0.420, -0.070), (x + 0.072, 0.385, -0.060), (x + 0.063, 0.300, -0.045)], 13), 0.004, "#b9bdc0", sides=6)
        p.label(f"bohnentuete_{1 + i}", (x, 0.150, 0.0345), (0.070, 0.099))
    # Stäbchenbecher, Zucker, Milch
    q = (0.155, 0.020, -0.06)
    p.lathe("keramik", [(0.034, 0), (0.038, 0.004), (0.040, 0.095), (0.037, 0.095), (0.035, 0.03), (0, 0.028)], "#3f5a4c", seg=12, center=q)
    rng = seed("stab")
    for k in range(13):
        a, l = rng.uniform(0, 6.28), rng.uniform(0.012, 0.028)
        p.rod("kiefer", (q[0] + 0.010 * math.cos(a), 0.046, q[2] + 0.010 * math.sin(a)), (q[0] + l * math.cos(a), 0.165 + rng.uniform(-0.006, 0.010), q[2] + l * math.sin(a)), 0.0026, "#d6b27c", sides=4)
    q = (0.25, 0.020, -0.065)
    p.box("eiche", (q[0], 0.050, q[2]), (0.085, 0.060, 0.12), "#8a5d35", bevel=0.004)
    for k in range(16):
        p.box("papier", (q[0] - 0.026 + 0.0175 * (k % 4), 0.086, q[2] - 0.040 + 0.024 * (k // 4)), (0.0135, 0.040, 0.0045), ("#f3eee2", "#a8543c")[k % 4 == 3], n=0, turn=rot(rng.uniform(-10, 10), rng.uniform(-14, 14)))
    q = (0.20, 0.020, 0.07)
    p.lathe("keramik", [(0.026, 0), (0.034, 0.006), (0.038, 0.040), (0.028, 0.075), (0.031, 0.092), (0.028, 0.092), (0.026, 0.074)], PORZELLAN, seg=12, center=q)
    henkel(p, q, 0.031, 0.025, 0.075, 0.018, PORZELLAN)
    p.wear = 0.0
    kaffee(p, q, 0.0265, 0.078, "milchschaum")
    return p


def bohnensack():
    """Offener Jutesack mit Rohbohnen, 55 cm."""
    p = Shop("bohnensack", ao=0.14)
    p.wear = 0.0
    n = 26
    a = np.linspace(0, 2 * math.pi, n, endpoint=False)
    rng = seed("jute")
    ph = rng.uniform(0, 6.28, 4)
    def row(r, y, k):
        q = r * (1 + k * (0.05 * np.sin(3 * a + ph[0] + y * 4) + 0.04 * np.sin(5 * a + ph[1] - y * 6) + 0.025 * np.sin(9 * a + ph[2])))
        return np.column_stack([q * np.cos(a) * 1.08, np.full(n, y) + k * 0.008 * np.sin(4 * a + ph[3]), q * np.sin(a) * 0.92])
    prof = [(0.150, 0.0, 0.4), (0.195, 0.03, 0.8), (0.215, 0.14, 1), (0.205, 0.28, 1), (0.185, 0.38, 1), (0.200, 0.43, 1), (0.222, 0.44, 1), (0.226, 0.475, 1), (0.205, 0.495, 1)]
    loft(p, "stoff", [row(*v) for v in prof], srgb("#b2925c"))
    up, low = row(0.205, 0.495, 1), row(0.182, 0.40, 1)
    pos = np.vstack([up, low])
    p.add("stoff", pos, pos * (-1, 0, -1), [t for k in range(n) for t in ((k, (k + 1) % n, n + (k + 1) % n), (k, n + (k + 1) % n, n + k))], "#8f7346")
    pts = np.vstack([[(0, 0.455, 0)], low * (0.55, 1, 0.55) + (0, 0.042, 0), low * (1.025, 1, 1.025) + (0, 0.012, 0)])
    layer, u0, v0, uw, vh = shopkit.SHEET.rect("bohnen")
    uv = np.column_stack([0.5 + pts[:, 0] / 0.42, 0.5 + pts[:, 2] / 0.42]) * (uw, vh) + (u0, v0)
    tri = [(0, k + 1, (k + 1) % n + 1) for k in range(n)] + [t for k in range(n) for t in ((1 + k, 1 + n + k, 1 + n + (k + 1) % n), (1 + k, 1 + n + (k + 1) % n, 1 + (k + 1) % n))]
    p.add("feucht", pts, np.column_stack([pts[:, 0] * 2, np.ones(len(pts)), pts[:, 2] * 2]), tri, (1, 1, 1), uv=uv, layer=layer)
    m = 9                                                        # Aufdruck folgt der Wölbung
    layer, u0, v0, uw, vh = shopkit.SHEET.rect("sack")
    b = np.linspace(math.pi / 2 + 0.62, math.pi / 2 - 0.62, m)
    pos, uv = [], []
    for j, (r, y) in enumerate(((0.212, 0.09), (0.219, 0.16), (0.212, 0.25), (0.200, 0.32))):
        q = r * (1 + 0.05 * np.sin(3 * b + ph[0] + y * 4) + 0.04 * np.sin(5 * b + ph[1] - y * 6) + 0.025 * np.sin(9 * b + ph[2])) + 0.002
        pos += list(np.column_stack([q * np.cos(b) * 1.08, np.full(m, y), q * np.sin(b) * 0.92]))
        uv += [(u0 + uw * k / (m - 1), v0 + vh * (1 - (y - 0.09) / 0.23)) for k in range(m)]
    pos = np.array(pos)
    p.add("bild", pos, pos * (1, 0, 1), [t for j in range(3) for k in range(m - 1) for t in ((j * m + k, j * m + k + 1, (j + 1) * m + k + 1), (j * m + k, (j + 1) * m + k + 1, (j + 1) * m + k))], (0.92, 0.88, 0.8), uv=uv, layer=layer)
    p.lathe("stahl", [(0.030, -0.02), (0.034, 0.03), (0, 0.032)], "#a9adb0", seg=12, axis="x", center=(0.05, 0.47, -0.02))                          # Schaufel
    p.rod("eiche", (0.075, 0.475, -0.02), (0.165, 0.515, -0.02), 0.010, "#8a5d35", sides=8)
    p.solid((0, 0.25, 0), (0.42, 0.50, 0.38))
    return p


# --------------------------------------------------------------------------------------------------- Rückbuffet (Module von 1 m, 46 cm tief, Rücken bei z = 0)
def _buffet(name, top="nussbaum", doors=True, sink=False):
    p = Shop(name, split=0.0, ao=0.12)
    D = 0.46
    p.box("matt", (0, 0.045, D / 2 - 0.03), (1.0, 0.09, D - 0.08), "#15161a", n=0)
    p.tint = True
    p.glow = 0.045
    if doors:
        p.box("eiche", (0, 0.48, D / 2 - 0.0075), (1.0, 0.78, D - 0.015), "#6f6f6f", n=0)
        for x in (-0.25, 0.25):
            p.box("eiche", (x, 0.48, D - 0.008), (0.490, 0.765, 0.016), "#f0f0f0", bevel=0.004)
    else:                                                        # offene Fächer
        for x in (-0.489, 0.0, 0.489):
            p.box("eiche", (x, 0.48, D / 2), (0.022, 0.78, D), "#e4e4e4", n=0)
        p.glow = 0.0
        p.box("eiche", (0, 0.48, 0.008), (1.0, 0.78, 0.016), "#9a9a9a", n=0)
        for y in (0.10, 0.48):
            p.box("eiche", (0, y, D / 2), (0.99, 0.022, D - 0.02), "#dcdcdc", n=0)
    p.glow = 0.0
    p.tint = False
    if doors:
        for x in (-0.035, 0.035):
            p.lathe("messing", [(0.007, 0), (0.007, 0.010), (0.013, 0.014), (0.013, 0.021), (0, 0.022)], MESSING, seg=12, axis="z", center=(x, 0.72, D))
    if not sink:
        p.box(top, (0, 0.89, D / 2 + 0.008), (1.0, 0.04, D + 0.016), "#6b452a" if top == "nussbaum" else "#d0d0d0", bevel=0.008, n=2)
        p.solid((0, 0.455, D / 2), (1.0, 0.91, D))
        return p
    return p


def cafe_buffet():
    out = [_buffet("cafe_buffet")]
    p = _buffet("cafe_buffet_offen", doors=False)                # Geschirr und Vorräte in den Fächern
    p.wear = 0.33
    for k in range(3):
        x = -0.40 + k * 0.15
        for i in range(6 - k * 2):
            teller(p, (x, 0.492 + i * 0.0075, 0.27), 0.068, seg=11)
    for k in range(6):
        cup(p, (0.09 + 0.125 * (k % 3) + 0.02, 0.492, 0.32 - 0.13 * (k // 3)), 0.041, 0.062, seg=11, fill=None, yaw=-40 + 50 * k)
        if k in (0, 2, 5):
            cup(p, (0.09 + 0.125 * (k % 3) + 0.02, 0.533, 0.32 - 0.13 * (k // 3)), 0.041, 0.062, seg=11, fill=None, yaw=10 + 50 * k)
    for k in range(3):
        bohnentuete(p, (-0.40 + 0.125 * k, 0.112, 0.30 - 0.02 * k), (k * 2) % 3, yaw=(-8, 5, 14)[k])
    p.box("karton", (0.25, 0.205, 0.24), (0.36, 0.185, 0.30), "#b08a58", bevel=0.004)
    p.box("papier", (0.25, 0.2985, 0.24), (0.05, 0.002, 0.30), "#c9b186", n=0)
    out.append(p)
    p = _buffet("spuelbecken_theke", sink=True)
    D = 0.46
    p.wear, p.fett = 0.67, 0.33
    top = Polygon([(-0.5, 0.0), (0.5, 0.0), (0.5, D + 0.016), (-0.5, D + 0.016)]).difference(rrect(0.46, 0.32, 0.05, c=(-0.12, 0.25)))
    p.place((0, 0, 0), rot(0, 90))                               # Umriss (x, z) liegt: Dicke nach unten
    p.plate("stahl", top, -0.910, -0.870, "#9da1a4", bevel=0.004)
    p.place()
    n = 24
    sx, sz = _super(n, 0.35)
    row = lambda k, y: np.column_stack([-0.12 + sx * 0.23 * k, np.full(n, y), 0.25 + sz * 0.16 * k])
    pos = np.vstack([row(1.0, 0.906), row(0.94, 0.74)])
    p.add("stahl", pos, (pos - (-0.12, 0, 0.25)) * (-1, 0, -1), [t for k in range(n) for t in ((k, (k + 1) % n, n + (k + 1) % n), (k, n + (k + 1) % n, n + k))], "#8b8f93")
    p.add("stahl", np.vstack([[(-0.12, 0.738, 0.25)], row(0.94, 0.74)]), [(0, 1, 0)] * (n + 1), [(0, k + 1, (k + 1) % n + 1) for k in range(n)], "#7d8184")
    p.lathe("chrom", [(0.024, 0.738), (0.022, 0.742), (0, 0.740)], "#5a5d60", seg=14, center=(-0.12, 0, 0.25))
    for k in range(7):                                           # Abtropfrillen
        p.box("stahl", (0.19 + k * 0.042, 0.9112, 0.25), (0.010, 0.004, 0.30), "#b4b8bb", n=0)
    p.lathe("chrom", [(0.030, 0.910), (0.028, 0.922), (0.017, 0.930), (0.016, 1.02), (0.009, 1.022)], "#c3c7ca", seg=16, center=(-0.12, 0, 0.055))
    p.tube("chrom", curve([(-0.12, 1.00, 0.055), (-0.12, 1.16, 0.055), (-0.12, 1.24, 0.110), (-0.12, 1.225, 0.185), (-0.12, 1.165, 0.205)], 14), 0.0105, "#c3c7ca", sides=10)
    p.rod("chrom", (-0.105, 0.985, 0.055), (-0.045, 1.010, 0.062), 0.0055, "#c3c7ca", sides=8)
    p.lathe("plastik", [(0.026, 0.910), (0.028, 0.914), (0.028, 1.02), (0.012, 1.04), (0.012, 1.06), (0, 1.061)], "#d8b23c", seg=14, center=(-0.40, 0, 0.08))         # Spülmittel
    p.box("plastik", (-0.32, 0.924, 0.075), (0.085, 0.026, 0.055), "#e0c23a", bevel=0.006)
    p.box("matt", (-0.32, 0.942, 0.075), (0.085, 0.010, 0.055), "#3b7a45", bevel=0.003)
    p.wear, p.fett = 0.33, 0.0
    for k, (x, z) in enumerate(((0.22, 0.16), (0.32, 0.20), (0.25, 0.30), (0.40, 0.31))):       # kopfüber zum Trocknen
        q = Shop("kopf")
        q.wear = 0.33
        cup(q, (0, 0, 0), 0.040, 0.062, seg=12, fill=None)
        p.include(q, (x, 0.913 + 0.062, z), rot(k * 70) @ np.diag([1.0, -1.0, -1.0]))
    p.solid((0, 0.455, D / 2), (1.0, 0.91, D))
    out.append(p)
    p = Shop("rueckwand_cafe", ao=0.10, ground=False)            # Zwei Wandbretter, 1,2 m, Rücken bei z = 0, unteres Brett bei y = 0
    rng = seed("wandbrett")
    for i, y in enumerate((0.0, 0.40)):
        p.box("eiche", (0, y, 0.115), (1.2, 0.032, 0.23), "#8a5d35", bevel=0.004)
        for x in (-0.45, 0.45):
            p.rod("eisen", (x, y - 0.018, 0.010), (x, y - 0.018, 0.200), 0.007, "#1d1e20", sides=6)
            p.rod("eisen", (x, y - 0.17, 0.010), (x, y - 0.022, 0.190), 0.006, "#1d1e20", sides=6)
            if i == 0:                                           # durchgehende Schiene an der Wand
                p.box("eisen", (x, 0.12, 0.004), (0.026, 0.62, 0.008), "#1d1e20", n=0)
    y = 0.016
    for k in range(4):                                           # unten: Gläser mit Bohnen und Tee
        q = (-0.52 + 0.145 * k, y, 0.115 + rng.uniform(-0.008, 0.008))
        full = (0.13, 0.075, 0.15, 0.10)[k]
        p.lathe("feucht", [(0.050, 0.004), (0.053, 0.010), (0.053, full)], ("#2c170c", "#7a4a26", "#1f3a26", "#2c170c")[k], seg=14, center=q)
        pie(p, "feucht", (q[0], y + full, q[2]), 0.053, 0, 360, seg=14, cell="bohnen", color=((1, 1, 1), (1.0, 0.95, 0.9), (0.45, 0.75, 0.45), (1, 1, 1))[k])
        p.alpha = 0.06
        p.lathe("glas", [(0.053, 0), (0.057, 0.005), (0.057, 0.165), (0.048, 0.182)], "#dcece8", seg=16, center=q)
        p.lathe("nussbaum", [(0.049, 0.180), (0.052, 0.182), (0.052, 0.198), (0, 0.200)], "#6b452a", seg=16, center=q)
    x = 0.08
    for k in range(5):
        bohnentuete(p, (x + 0.108 * k, y, 0.105 + rng.uniform(-0.01, 0.01)), (0, 0, 1, 2, 1)[k], yaw=rng.uniform(-12, 12))
    y = 0.416
    for k in range(5):
        cup(p, (-0.52 + 0.108 * k, y, 0.12), 0.042, 0.080, col=("#3f5a4c", PORZELLAN, "#b5533a", PORZELLAN, "#c9a24a")[k], seg=13, fill=None, yaw=rng.uniform(-60, 30), wide=0.84)
    for k in range(6):                                           # Trinkgläser in zwei Reihen
        q = (0.10 + 0.085 * (k % 3), y, 0.075 + 0.085 * (k // 3))
        p.alpha = 0.09
        prof = [(0.028, 0), (0.030, 0.004), (0.035, 0.120)]
        p.lathe("glas", prof, "#dceff0", seg=12, center=q)
        p.lathe("glas", [(r - 0.0013, yy + 0.0012) for r, yy in prof][::-1], "#dceff0", seg=12, center=q)
    for k in range(5):                                           # Buch und Dose
        p.box("papier", (0.40 + 0.034 * k, y + 0.095 - 0.008 * (k % 2), 0.10), (0.030, 0.19 - 0.016 * (k % 2), 0.14), ("#7a2f24", "#2f4a5a", "#c9a24a", "#3f5a4c", "#8a6a4a")[k], n=0, turn=rot(0, 0, -7 if k == 4 else 0))
    out.append(p)
    return out


BUILD = [brote, broetchen, brezel, croissant, suesses, belegtes_broetchen, torten, koerbe, brotregal, kuchenvitrine, brotschneidemaschine, backofen, tueten,
         geschirr, siebtraeger, kaffeemuehle, filterkaffee, bohnensack, cafe_buffet]
