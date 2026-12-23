"""Folien der Fahrdienste „Rüber“ und „Flitz“ (Auftrag 66, Session H). Beide Namen und Zeichen sind frei erfunden.

    python3 tools/build_hail.py        ->  assets/vehicles/folie_rueber.png, folie_flitz.png   (danach --import)

Je Fahrdienst ein Bild 1024 x 512: oben der Schriftzug für die Türen (4:1), unten links das Zeichen für die Haube (1:1),
unten rechts das Leuchtschild hinter der Frontscheibe (3:1). Wo was auf dem Auto sitzt, steht in `hail_brand.gd`.
"""
import math
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "..", "assets", "fonts", "BarlowCondensed-ExtraBoldItalic.ttf")
OUT = os.path.join(HERE, "..", "assets", "vehicles")
S = 3                                      # so viel größer gezeichnet, dann verkleinert


def hop(d, x, y, r, col, w):
    """Zeichen von „Rüber“: ein Sprung von links nach rechts über einen Strich (die Straße)."""
    pts = [(x - r * .72 + 1.44 * r * t, y + r * .22 - math.sin(t * math.pi) * r * .8) for t in [i / 40 for i in range(41)]]
    for p, q in zip(pts, pts[1:]):
        d.line([p, q], fill=col, width=int(w))
    for p in pts[::2]:
        d.ellipse([p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2], fill=col)
    e = pts[-1]
    d.polygon([(e[0] - r * .3, e[1] - r * .16), (e[0] + r * .26, e[1] - r * .16), (e[0] - r * .0, e[1] + r * .26)], fill=col)
    d.rounded_rectangle([x - r * .8, y + r * .6, x + r * .8, y + r * .6 + w], w / 2, fill=col)


def dash(d, x, y, r, col, w):
    """Zeichen von „Flitz“: ein Rad, das drei Fahrtstriche hinter sich lässt."""
    cx = x + r * .3
    d.ellipse([cx - r * .55, y - r * .55, cx + r * .55, y + r * .55], outline=col, width=int(w * 1.25))
    d.ellipse([cx - r * .15, y - r * .15, cx + r * .15, y + r * .15], fill=col)
    for dy, a, b in ((-.42, -.72, -.28), (0, -1.0, -.4), (.42, -.8, -.28)):
        d.rounded_rectangle([x + a * r, y + dy * r - w / 2, x + b * r, y + dy * r + w / 2], w / 2, fill=col)


BRANDS = {"rueber": ("Rüber", hop, (244, 244, 240), (16, 17, 19), (250, 250, 246), (20, 21, 24)),
          "flitz": ("Flitz", dash, (18, 58, 40), (150, 224, 118), (18, 58, 40), (176, 244, 140))}


def text(d, box, s, col, fill=1.0):
    x0, y0, x1, y1 = box
    size = int((y1 - y0) * fill * 1.25)
    while True:
        f = ImageFont.truetype(FONT, size)
        b = d.textbbox((0, 0), s, font=f)
        if b[2] - b[0] <= x1 - x0 and b[3] - b[1] <= (y1 - y0) * fill:
            break
        size -= 2
    d.text(((x0 + x1 - b[2] - b[0]) / 2, (y0 + y1 - b[3] - b[1]) / 2), s, font=f, fill=col)


for key, (name, sign, ink, back, lit_ink, lit_back) in BRANDS.items():
    im = Image.new("RGBA", (1024 * S, 512 * S), ink + (0,))
    d = ImageDraw.Draw(im)
    sign(d, 118 * S, 118 * S, 92 * S, ink + (255,), 17 * S)
    text(d, (236 * S, 14 * S, 830 * S, 226 * S), name, ink + (255,))
    text(d, (850 * S, 146 * S, 1010 * S, 214 * S), "fährt.", ink + (255,), .8)
    sign(d, 128 * S, 384 * S, 100 * S, ink + (255,), 20 * S)
    d.rounded_rectangle([264 * S, 264 * S, 1016 * S, 504 * S], 26 * S, fill=lit_back + (255,))
    d.rounded_rectangle([270 * S, 270 * S, 1010 * S, 498 * S], 22 * S, outline=lit_ink + (255,), width=6 * S)
    sign(d, 384 * S, 384 * S, 82 * S, lit_ink + (255,), 16 * S)
    text(d, (490 * S, 300 * S, 985 * S, 468 * S), name, lit_ink + (255,))
    im = im.resize((1024, 512), Image.LANCZOS)
    im.save(os.path.join(OUT, "folie_%s.png" % key), optimize=True)
    print(key, os.path.getsize(os.path.join(OUT, "folie_%s.png" % key)) // 1024, "KB")
