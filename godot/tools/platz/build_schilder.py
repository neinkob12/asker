#!/usr/bin/env python3
"""Bogen mit 32 erfundenen Kennzeichen für die geparkten Autos (Auftrag 68). Die Nummern beginnen mit einer Null: Solche gibt es nicht.
Aufruf: python3 tools/platz/build_schilder.py  ->  assets/platz/natur/schilder.webp"""
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
W, H = 512, 108
rng = random.Random(68)
font = ImageFont.truetype(str(ROOT / "assets/fonts/BarlowCondensed-SemiBold.ttf"), 104)
small = ImageFont.truetype(str(ROOT / "assets/fonts/BarlowCondensed-Bold.ttf"), 24)
sheet = Image.new("RGB", (W * 4, H * 8), (20, 20, 22))
for i in range(32):
    im = Image.new("RGB", (W * 2, H * 2), (24, 24, 26))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((3, 3, W * 2 - 4, H * 2 - 4), 16, fill=(236, 236, 230))
    d.rounded_rectangle((8, 8, W * 2 - 9, H * 2 - 9), 13, outline=(18, 18, 20), width=5)
    d.rounded_rectangle((12, 12, 88, H * 2 - 13), 10, fill=(12, 52, 140))
    d.text((50, 160), "D", font=ImageFont.truetype(str(ROOT / "assets/fonts/BarlowCondensed-Bold.ttf"), 56), fill=(240, 240, 240), anchor="mm")
    text = "K", "".join(rng.choice("BCDFGHKLMNPRTVWXZ") for _ in range(2)), "0" + str(rng.randint(10, 999))
    big = ImageFont.truetype(str(ROOT / "assets/fonts/BarlowCondensed-SemiBold.ttf"), 196)
    x = 128
    d.text((x, 108), text[0], font=big, fill=(16, 16, 18), anchor="lm")
    x += d.textlength(text[0], font=big) + 16
    for y, c in ((66, (200, 120, 40)), (150, (150, 156, 160))):                 # Plaketten ohne Schrift
        d.ellipse((x, y - 32, x + 64, y + 32), fill=c, outline=(90, 90, 90), width=3)
    x += 84
    d.text((x, 108), text[1], font=big, fill=(16, 16, 18), anchor="lm")
    x += d.textlength(text[1], font=big) + 34
    d.text((x, 108), text[2], font=big, fill=(16, 16, 18), anchor="lm")
    im = im.resize((W, H), Image.LANCZOS)
    px = im.load()
    for _ in range(260):                                                       # Fliegen und Straßenschmutz
        a, b = rng.randrange(W), rng.randrange(H)
        k = rng.uniform(0.75, 0.95)
        px[a, b] = tuple(int(v * k) for v in px[a, b])
    sheet.paste(im, ((i % 4) * W, (i // 4) * H))
out = ROOT / "assets/platz/natur/schilder.webp"
sheet.save(out, quality=88)
print(out, sheet.size, out.stat().st_size // 1024, "KB")
