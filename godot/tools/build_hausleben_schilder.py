#!/usr/bin/env python3
"""Türschilder „Offen / Geschlossen“ (Auftrag 69): ein Bild mit vier Ausführungen untereinander, links die offene, rechts die geschlossene Seite.
Eigene Entwürfe, Schriften aus tools/sign_fonts (Lizenz dort). Aufruf: python3 tools/build_hausleben_schilder.py, danach --import."""
import io
from pathlib import Path
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np

HERE = Path(__file__).parent
OUT = HERE.parent / "assets/hausleben/tuerschilder.png"
W, H = 512, 256


def font(name, size):
    f = TTFont(HERE / "sign_fonts" / f"{name}.woff2")
    f.flavor = None
    b = io.BytesIO()
    f.save(b)
    b.seek(0)
    return ImageFont.truetype(b, size)


def fit(d, text, name, width, size):
    f = font(name, size)
    while d.textlength(text, font=f) > width:
        size -= 4
        f = font(name, size)
    return f


STYLES = [
    ("script", ("Offen", "Komm rein!"), ("Zu", "Bis morgen!"), (46, 40, 34), (244, 238, 222), (244, 238, 222)),
    ("condensed", ("OFFEN", ""), ("GESCHLOSSEN", ""), (242, 240, 233), (30, 104, 58), (166, 30, 28)),
    ("serif", ("Geöffnet", "Bitte eintreten"), ("Geschlossen", "Wir freuen uns auf Sie"), (120, 82, 46), (250, 240, 214), (250, 240, 214)),
    ("round", ("Wir haben offen", ""), ("Wir haben zu", ""), (38, 92, 110), (252, 244, 224), (246, 214, 150)),
]
sheet = Image.new("RGB", (W * 2, H * 4))
r = np.random.default_rng(69)
for k, (face, on, off, bg, c_on, c_off) in enumerate(STYLES):
    for side, (words, col) in enumerate(((on, c_on), (off, c_off))):
        im = Image.new("RGB", (W, H), bg)
        d = ImageDraw.Draw(im)
        edge = tuple(int(a * 0.6 + b * 0.4) for a, b in zip(bg, col))
        d.rounded_rectangle((14, 14, W - 15, H - 15), 22, outline=edge, width=5)
        big = fit(d, words[0], face, W - 90, 104 if words[1] else 130)
        y = H * (0.38 if words[1] else 0.5)
        d.text((W / 2, y), words[0], font=big, fill=col, anchor="mm")
        if words[1]:
            d.text((W / 2, H * 0.80), words[1], font=fit(d, words[1], face, W - 140, 46), fill=edge if k != 0 else col, anchor="mm")
        a = np.asarray(im).astype(float)
        if k == 2:                                           # Holz: Maserung
            yy, xx = np.mgrid[0:H, 0:W]
            a *= (1 + 0.07 * np.sin(yy / 5.0 + 2.2 * np.sin(xx / 90.0 + side)) + 0.03 * np.sin(yy / 1.7))[..., None]
        wear = np.asarray(Image.fromarray((r.random((H // 8, W // 8)) * 255).astype("uint8")).resize((W, H), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))).astype(float) / 255
        a = a * (0.95 + 0.07 * wear[..., None])
        sheet.paste(Image.fromarray(np.clip(a, 0, 255).astype("uint8")), (W * side, H * k))
sheet.save(OUT, optimize=True)
print("ok", OUT, sheet.size)
