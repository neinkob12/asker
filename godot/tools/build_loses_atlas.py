#!/usr/bin/env python3
"""Bilderbogen der losen Blätter (Auftrag 69, System `loses`): assets/loses/papier.png, 8 × 4 Zellen zu 256 Punkten.

  python3 godot/tools/build_loses_atlas.py [vorschau.png]        danach einmal `godot --headless --path godot --import`

Reihenfolge der Zellen = `LosesBalance.CELL`. Alles gezeichnet, alle Namen und Termine erfunden. Blätter von Bäumen haben Alpha.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "loses")
C = 256
S = 3                                        # gezeichnet in dreifacher Größe, dann verkleinert
W = C * S
FD = os.path.join(HERE, "..", "assets", "fonts")
BOLD, HEAVY = os.path.join(FD, "BarlowCondensed-Bold.ttf"), os.path.join(FD, "BarlowCondensed-ExtraBoldItalic.ttf")
MED = os.path.join(FD, "BarlowSemiCondensed-Medium.ttf")
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"

NAMES = ["flyer_club", "flyer_floh", "flyer_pizza", "flyer_konzert", "flyer_umzug", "flyer_kurs", "flyer_back", "zeitung",
         "zeitung_innen", "bon", "fahrschein", "serviette", "baecker", "brief", "strafzettel", "folie",
         "blatt_ahorn", "blatt_platane", "blatt_linde", "blatt_eiche", "blatt_birke", "blatt_braun", "bon_back", "eur5",
         "eur10", "eur20", "eur50", "plakat", "verkohlt", "pappe", "abreisser", "blanko"]


def font(path, size):
    return ImageFont.truetype(path, int(size))


def fit(text, path, width, start):
    s = start
    while s > 10 and font(path, s).getlength(text) > width:
        s -= 4
    return font(path, s)


def mid(d, y, text, f, fill, cx=W / 2):
    b = d.textbbox((0, 0), text, font=f)
    d.text((cx - (b[2] - b[0]) / 2 - b[0], y - b[1]), text, font=f, fill=fill)
    return y + b[3] - b[1]


def paper(col, seed, grain=6):
    r = np.random.default_rng(seed)
    a = np.asarray(col, np.float32)[None, None, :] + r.normal(0, grain, (W, W, 1))
    low = np.asarray(Image.fromarray((r.random((7, 7)) * 255).astype(np.uint8)).resize((W, W), Image.BICUBIC), np.float32)
    a *= 1 + (low[..., None] / 255 - .5) * .1
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def body(d, x0, y0, x1, y1, step, col, rnd, w=5):
    y = y0
    while y < y1:
        end = x1 if rnd.random() < .82 else x0 + (x1 - x0) * rnd.uniform(.3, .8)
        x = x0
        while x < end:                        # Wörter statt durchgehender Striche
            n = rnd.randint(14, 52)
            d.line([(x, y), (min(x + n, end), y)], fill=col, width=w)
            x += n + 9
        y += step


def flyer_club():
    im = paper((22, 16, 40), 1, 3)
    d = ImageDraw.Draw(im)
    for i in range(26):
        a = i * math.tau / 26
        d.polygon([(W / 2, 300), (W / 2 + 900 * math.cos(a), 300 + 900 * math.sin(a)),
                   (W / 2 + 900 * math.cos(a + .1), 300 + 900 * math.sin(a + .1))], fill=(36, 26, 74))
    for r, c in ((190, (232, 62, 92)), (150, (22, 16, 40)), (118, (250, 196, 64)), (70, (22, 16, 40))):
        d.ellipse([W / 2 - r, 300 - r, W / 2 + r, 300 + r], fill=c)
    mid(d, 40, "KELLERLICHT", fit("KELLERLICHT", HEAVY, 690, 190), (250, 240, 226))
    mid(d, 520, "FREITAG · AB 23 UHR", fit("FREITAG · AB 23 UHR", BOLD, 660, 120), (250, 196, 64))
    mid(d, 620, "Eintritt frei bis Mitternacht", font(MED, 46), (226, 220, 236))
    mid(d, 690, "Hinterhof, zweite Tür links", font(MED, 40), (170, 160, 200))
    return im


def flyer_floh():
    im = paper((247, 206, 70), 2)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 250], fill=(28, 92, 84))
    mid(d, 60, "FLOHMARKT", fit("FLOHMARKT", BOLD, 690, 230), (250, 240, 214))
    mid(d, 285, "Trödel, Platten, Räder", font(MED, 66), (40, 40, 36))
    rnd = random.Random(3)
    for i in range(6):
        x, c = 90 + i * 116, rnd.choice([(196, 62, 44), (28, 92, 84), (240, 238, 226), (52, 74, 120)])
        d.rectangle([x - 42, 410, x + 42, 540], fill=c)
        d.ellipse([x - 25, 430, x + 25, 480], fill=(247, 206, 70))
        d.line([x - 42, 405, x + 42, 405], fill=(40, 40, 36), width=8)
    mid(d, 575, "SONNTAG 10–16 UHR", fit("SONNTAG 10–16 UHR", BOLD, 680, 130), (196, 62, 44))
    mid(d, 690, "Standplatz 12 €, Kuchen gegen Spende", font(MED, 38), (40, 40, 36))
    return im


def flyer_pizza():
    im = paper((244, 238, 224), 4)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 150], fill=(176, 34, 30))
    mid(d, 30, "PIZZA NANDO", fit("PIZZA NANDO", HEAVY, 640, 130), (255, 246, 226))
    cx, cy = W / 2, 350
    d.ellipse([cx - 175, cy - 175, cx + 175, cy + 175], fill=(196, 134, 62))
    d.ellipse([cx - 152, cy - 152, cx + 152, cy + 152], fill=(232, 172, 70))
    rnd = random.Random(5)
    for i in range(17):
        a, r = rnd.random() * math.tau, 128 * math.sqrt(rnd.random())
        x, y, q = cx + r * math.cos(a), cy + r * math.sin(a), rnd.randint(16, 27)
        d.ellipse([x - q, y - q, x + q, y + q], fill=rnd.choice([(178, 44, 30), (178, 44, 30), (250, 232, 190), (62, 104, 44)]))
    d.ellipse([540, 170, 740, 370], fill=(24, 104, 62))
    mid(d, 205, "2 für", font(BOLD, 62), (255, 255, 240), 640)
    mid(d, 270, "15 €", font(BOLD, 84), (255, 255, 240), 640)
    y = 555
    for a, b in (("Margherita", "7,50"), ("Salami", "8,50"), ("Artischocke", "9,20")):
        d.text((60, y), a, font=font(MED, 44), fill=(50, 44, 40))
        d.text((600, y), b, font=font(BOLD, 48), fill=(176, 34, 30))
        d.line([(300, y + 40), (580, y + 40)], fill=(170, 160, 146), width=3)
        y += 56
    return im


def flyer_konzert():
    im = paper((214, 76, 40), 6)
    d = ImageDraw.Draw(im)
    for i in range(11):
        d.rectangle([0, 230 + i * 26, W, 230 + i * 26 + 13], fill=(238, 206, 158))
    d.ellipse([200, 180, 570, 550], fill=(28, 28, 34))
    for r in range(160, 60, -14):
        d.ellipse([385 - r, 365 - r, 385 + r, 365 + r], outline=(62, 62, 72), width=3)
    d.ellipse([325, 305, 445, 425], fill=(238, 206, 158))
    d.ellipse([375, 355, 395, 375], fill=(28, 28, 34))
    mid(d, 40, "Die Nachtschicht", fit("Die Nachtschicht", HEAVY, 690, 160), (28, 28, 34))
    mid(d, 590, "LIVE IM HINTERZIMMER", fit("LIVE IM HINTERZIMMER", BOLD, 680, 110), (250, 236, 210))
    mid(d, 690, "Einlass 20 Uhr, Hut geht rum", font(MED, 44), (28, 28, 34))
    return im


def flyer_umzug():
    im = paper((66, 132, 178), 7)
    d = ImageDraw.Draw(im)
    mid(d, 50, "UMZUG?", fit("UMZUG?", BOLD, 600, 250), (255, 255, 255))
    d.rectangle([110, 330, 480, 540], fill=(250, 246, 236))
    d.polygon([(480, 390), (600, 390), (660, 470), (660, 540), (480, 540)], fill=(232, 176, 52))
    d.polygon([(510, 410), (590, 410), (628, 466), (510, 466)], fill=(40, 62, 84))
    for x in (200, 570):
        d.ellipse([x - 46, 495, x + 46, 587], fill=(30, 32, 36))
        d.ellipse([x - 20, 521, x + 20, 561], fill=(190, 190, 186))
    mid(d, 385, "HAU RUCK", font(HEAVY, 88), (66, 132, 178), 295)
    mid(d, 620, "Zwei Mann, ein Wagen, ab 49 €", font(MED, 50), (255, 255, 255))
    mid(d, 690, "auch nachts, auch schnell", font(MED, 42), (214, 232, 244))
    return im


def flyer_kurs():
    im = paper((240, 240, 234), 8)
    d = ImageDraw.Draw(im)
    d.polygon([(0, 0), (W, 0), (W, 190), (0, 300)], fill=(116, 52, 118))
    mid(d, 55, "SALSA", fit("SALSA", HEAVY, 480, 210), (252, 236, 214))
    for x, c in ((290, (214, 62, 72)), (450, (40, 40, 48))):
        d.ellipse([x - 32, 320, x + 32, 384], fill=c)
        d.line([(x, 384), (x + (30 if x < 370 else -30), 500)], fill=c, width=52)
        d.line([(x + 20, 500), (x - 50, 600)], fill=c, width=26)
        d.line([(x, 500), (x + 70, 590)], fill=c, width=26)
        d.line([(x, 410), (370, 440)], fill=c, width=20)
    mid(d, 625, "Dienstags, ohne Partner", font(MED, 54), (60, 50, 62))
    mid(d, 690, "Probestunde kostenlos", font(BOLD, 56), (116, 52, 118))
    return im


def flyer_back():
    im = paper((236, 232, 222), 9)
    d = ImageDraw.Draw(im)
    rnd = random.Random(10)
    d.rectangle([60, 60, 700, 330], fill=(222, 226, 214))
    for i in range(8):
        d.line([(60 + rnd.random() * 640, 60), (60 + rnd.random() * 640, 330)], fill=(255, 255, 255), width=14)
        y = 60 + rnd.random() * 270
        d.line([(60, y), (700, min(330, max(60, y + rnd.uniform(-70, 70))))], fill=(255, 255, 255), width=12)
    d.ellipse([350, 170, 390, 210], fill=(200, 44, 40))
    body(d, 60, 390, 700, 700, 24, (110, 106, 100), rnd)
    return im


def zeitung(inner):
    im = paper((214, 208, 194), 11 + inner, 8)
    d = ImageDraw.Draw(im)
    ink, rnd = (46, 44, 44), random.Random(12 + inner)
    top = 40
    if not inner:
        mid(d, 34, "Veedelsbote", font(SERIF, 104), ink)
        d.line([(36, 158), (W - 36, 158)], fill=ink, width=5)
        mid(d, 172, "Streit um den Bordstein", font(SERIF, 46), ink)
        top = 240
    ph = Image.new("RGB", (330, 220))
    q = np.asarray(Image.fromarray((np.random.default_rng(13 + inner).random((6, 8)) * 255).astype(np.uint8)).resize((330, 220), Image.BICUBIC))
    ph = Image.fromarray(np.clip(60 + q * .5 + np.linspace(50, -30, 220)[:, None], 0, 255).astype(np.uint8)).convert("RGB")
    pd = ImageDraw.Draw(ph)
    for i in range(7):
        x = i * 50
        pd.rectangle([x, 60 + rnd.randint(0, 50), x + 44, 220], fill=(50 + rnd.randint(0, 40),) * 3)
    im.paste(ph, (396, top))
    for col in range(4):
        x0 = 36 + col * 180
        y0 = top if col < 2 else top + 240
        if col % 2 == 0 or inner:
            d.rectangle([x0, y0, x0 + 150, y0 + 14], fill=ink)
            d.rectangle([x0, y0 + 24, x0 + 110, y0 + 38], fill=ink)
            y0 += 58
        body(d, x0, y0, x0 + 158, W - 36, 15, (112, 108, 104), rnd, 4)
    return im


def bon(back):
    im = paper((242, 242, 240), 15, 3)
    if back:
        return im
    d = ImageDraw.Draw(im)
    f, g = font(MONO, 40), font(MONO, 54)
    mid(d, 30, "BÜDCHEN AM ECK", fit("BÜDCHEN AM ECK", MONO, 640, 70), (40, 40, 60))
    mid(d, 110, "Danke, bis morgen", f, (80, 80, 100))
    y = 190
    for a, b in (("Kaffee", "1,80"), ("Brötchen", "0,70"), ("Kippen", "8,90"), ("Kaugummi", "1,20"), ("Pfand", "0,25")):
        d.text((60, y), a, font=f, fill=(60, 60, 84))
        d.text((560, y), b, font=f, fill=(60, 60, 84))
        y += 56
    d.line([(60, y + 6), (700, y + 6)], fill=(60, 60, 84), width=5)
    d.text((60, y + 26), "SUMME", font=g, fill=(30, 30, 50))
    d.text((500, y + 26), "12,85", font=g, fill=(30, 30, 50))
    r, x = random.Random(4), 120
    while x < 640:
        w = r.choice([4, 7, 11])
        d.rectangle([x, 620, x + w, 720], fill=(40, 40, 60))
        x += w + r.choice([5, 9])
    return im


def fahrschein():
    im = paper((238, 226, 196), 16, 4)
    d = ImageDraw.Draw(im)
    for i in range(0, W, 34):
        d.line([(i, 0), (i - 200, W)], fill=(230, 208, 170), width=8)
    d.rectangle([0, 0, W, 150], fill=(186, 60, 48))
    mid(d, 34, "EINZELTICKET", fit("EINZELTICKET", BOLD, 640, 130), (255, 246, 226))
    mid(d, 220, "Stadtgebiet", font(MED, 96), (50, 46, 44))
    mid(d, 350, "gültig 90 Minuten", font(MED, 70), (50, 46, 44))
    d.rectangle([80, 480, 688, 640], outline=(60, 60, 120), width=8)
    mid(d, 520, "24 12  17:42", font(MONO, 84), (60, 60, 120))
    return im


def serviette():
    im = paper((236, 234, 228), 17, 4)
    d = ImageDraw.Draw(im)
    for i in range(24, W, 40):
        for r in (10, W - 10):
            d.ellipse([i - 5, r - 5, i + 5, r + 5], fill=(206, 202, 196))
            d.ellipse([r - 5, i - 5, r + 5, i + 5], fill=(206, 202, 196))
    d.line([(W / 2, 0), (W / 2, W)], fill=(212, 208, 202), width=5)
    d.line([(0, W / 2), (W, W / 2)], fill=(212, 208, 202), width=5)
    st = Image.new("L", (W, W), 0)
    sd = ImageDraw.Draw(st)
    sd.ellipse([430, 150, 640, 330], fill=150)
    sd.ellipse([380, 250, 500, 350], fill=110)
    im.paste(Image.new("RGB", (W, W), (186, 96, 40)), (0, 0), st.filter(ImageFilter.GaussianBlur(9)))
    return im


def baecker():
    im = paper((196, 158, 108), 18, 7)
    d = ImageDraw.Draw(im)
    for i in range(0, W, 26):
        d.line([(i, 0), (i, W)], fill=(188, 149, 99), width=3)
    ink = (92, 52, 28)
    mid(d, 120, "Backstube", font(SERIF, 104), ink)
    mid(d, 240, "Morgenrot", font(SERIF, 104), ink)
    d.arc([184, 390, 584, 790], 180, 360, fill=ink, width=16)
    for i in range(9):
        a = math.pi + i * math.pi / 8
        d.line([(384 + 225 * math.cos(a), 590 + 225 * math.sin(a)), (384 + 280 * math.cos(a), 590 + 280 * math.sin(a))], fill=ink, width=12)
    d.line([(90, 594), (680, 594)], fill=ink, width=12)
    return im


def brief():
    im = paper((244, 243, 238), 19, 3)
    d = ImageDraw.Draw(im)
    for i in range(0, W, 48):
        d.line([(i, 0), (i, W)], fill=(196, 212, 230), width=2)
        d.line([(0, i), (W, i)], fill=(196, 212, 230), width=2)
    r = random.Random(20)
    for row in range(9):                      # Handschrift: unleserliche Schwünge
        x, y, pts = 60, 110 + row * 66, []
        end = 690 if row not in (0, 8) else 330
        while x < end:
            pts.append((x, y + r.uniform(-17, 13)))
            x += r.uniform(7, 14)
            if r.random() < .13:
                d.line(pts, fill=(40, 52, 120), width=5, joint="curve")
                pts, x = [], x + 26
        if len(pts) > 1:
            d.line(pts, fill=(40, 52, 120), width=5, joint="curve")
    return im


def strafzettel():
    im = paper((244, 244, 236), 21, 3)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 130], fill=(222, 208, 80))
    mid(d, 30, "VERWARNUNG", fit("VERWARNUNG", BOLD, 620, 110), (40, 40, 40))
    y = 180
    for t in ("Parken auf dem Gehweg", "Kennzeichen", "Ort", "Uhrzeit"):
        d.text((50, y), t, font=font(MED, 34), fill=(70, 70, 70))
        d.rectangle([420, y + 6, 710, y + 52], outline=(120, 120, 120), width=3)
        y += 84
    d.rectangle([444, 200, 480, 226], fill=(40, 52, 130))
    mid(d, 560, "55,00 €", font(BOLD, 150), (40, 40, 40))
    return im


def folie():
    r = np.random.default_rng(22)
    p = r.random((70, 2)) * W
    yy, xx = np.mgrid[0:W:3, 0:W:3].astype(np.float32)
    k = np.argmin(np.stack([np.hypot(xx - q[0], yy - q[1]) for q in p]), axis=0)
    lum = (.55 + .45 * r.random(70)[k])[..., None]
    a = np.clip(np.array([210, 40, 60], np.float32) * lum * 1.15, 0, 255).astype(np.uint8)
    im = Image.fromarray(a).resize((W, W), Image.BILINEAR)
    d = ImageDraw.Draw(im)
    mid(d, 270, "KNUSPER", fit("KNUSPER", HEAVY, 640, 250), (252, 232, 120))
    return im


def leaf(shape, col, seed):
    r = np.random.default_rng(seed)
    pts = shape()
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).polygon([(W / 2 + x * W * .47, W * .5 - y * W * .47) for x, y in pts], fill=255)
    low = np.asarray(Image.fromarray((r.random((9, 9)) * 255).astype(np.uint8)).resize((W, W), Image.BICUBIC), np.float32)[..., None] / 255
    a = np.asarray(col[0], np.float32) * (1 - low) + np.asarray(col[1], np.float32) * low
    a = a + r.normal(0, 5, (W, W, 1))
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    vein = tuple(int(v * .66) for v in col[0])
    d.line([(W / 2, W * .97), (W / 2, W * .08)], fill=vein, width=9)
    for i in range(6):
        y = W * (.8 - i * .11)
        for s in (-1, 1):
            d.line([(W / 2, y), (W / 2 + s * W * .34, y - W * .2)], fill=vein, width=5)
    for _ in range(9):
        x, y, q = r.random() * W, r.random() * W, r.integers(6, 20)
        d.ellipse([x - q, y - q, x + q, y + q], fill=tuple(int(v * .5) for v in col[0]))
    st = ImageDraw.Draw(m)
    st.line([(W / 2, W * .7), (W / 2 + 12, W * .995)], fill=255, width=12)
    im.putalpha(m)
    return im


def star(tips, depth, teeth=0):
    def f():
        out = []
        for i, (a, ln) in enumerate(tips):
            b, l2 = tips[(i + 1) % len(tips)]
            out.append((ln * math.sin(a), ln * math.cos(a)))
            if teeth:
                t = a + (b - a) * .16
                out += [(ln * .74 * math.sin(t), ln * .74 * math.cos(t)), (ln * .72 * math.sin(t + .05), ln * .72 * math.cos(t + .05))]
            m = (a + (b if b > a else b + math.tau)) / 2
            q = depth * min(ln, l2)
            out.append((q * math.sin(m), q * math.cos(m)))
        return out
    return f


def oval(width, notch=0.0, waves=0):
    def f():
        n, out = 90, []
        for i in range(n):
            a = i * math.tau / n
            y = math.cos(a)
            x = math.sin(a) * width * (1 - .28 * y) * (1 + notch * math.cos(waves * a))
            out.append((x, y * .95))
        return out
    return f


def euro(value, col, seed):
    """Spielgeld: erkennbar an Farbe und Zahl, bewusst kein Nachbau eines echten Scheins."""
    im = paper(col, seed, 3)
    d = ImageDraw.Draw(im)
    dark = tuple(int(c * .55) for c in col)
    d.rectangle([24, 24, W - 24, W - 24], outline=dark, width=10)
    for i in range(9):
        d.arc([330 - i * 14, 120 - i * 14, 660 + i * 14, 700 + i * 14], 180, 360, fill=tuple(int(c * .8) for c in col), width=5)
    d.rectangle([400, 420, 430, 700], fill=dark)
    d.rectangle([560, 420, 590, 700], fill=dark)
    d.text((50, 40), str(value), font=font(BOLD, 250), fill=dark)
    d.text((540, 500), str(value), font=font(BOLD, 170), fill=(250, 250, 244))
    return im


def plakat():
    im = paper((206, 196, 176), 40, 10)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 420], fill=(186, 58, 44))
    mid(d, 90, "SOMMER", fit("SOMMER", HEAVY, 730, 300), (246, 232, 206))
    d.polygon([(0, 560), (W, 380), (W, 520), (0, 720)], fill=(38, 74, 92))
    m = Image.new("L", (W, W), 0)
    r = random.Random(41)
    pts = [(W / 2 + math.cos(i * math.tau / 40) * W * r.uniform(.36, .52), W / 2 + math.sin(i * math.tau / 40) * W * r.uniform(.36, .52)) for i in range(40)]
    ImageDraw.Draw(m).polygon(pts, fill=255)
    edge = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(15)))
    im.paste(Image.new("RGB", (W, W), (236, 232, 222)), (0, 0), edge)
    im.putalpha(m)
    return im


def verkohlt():
    im = ImageEnhance.Brightness(zeitung(True)).enhance(.75)
    r = np.random.default_rng(42)
    low = np.asarray(Image.fromarray((r.random((9, 9)) * 255).astype(np.uint8)).resize((W, W), Image.BICUBIC), np.float32) / 255
    yy, xx = np.mgrid[0:W, 0:W] / W - .5
    e = np.maximum(np.abs(xx), np.abs(yy)) * 2 + (low - .5) * .8
    burn = np.clip((e - .35) / .4, 0, 1)[..., None]
    a = np.asarray(im, np.float32) * (1 - burn) + np.array([18, 14, 12]) * burn
    im = Image.fromarray(a.astype(np.uint8))
    im.putalpha(Image.fromarray(((e < .92) * 255).astype(np.uint8)))
    return im


def pappe():
    im = paper((168, 128, 84), 43, 8)
    d = ImageDraw.Draw(im)
    for i in range(0, W, 18):
        d.line([(0, i), (W, i)], fill=(160, 121, 78), width=4)
    d.polygon([(300, 200), (384, 90), (468, 200), (420, 200), (420, 330), (348, 330), (348, 200)], fill=(80, 58, 40))
    mid(d, 420, "NICHT WERFEN", fit("NICHT WERFEN", BOLD, 640, 140), (80, 58, 40))
    return im


def abreisser():
    im = paper((244, 242, 234), 44, 3)
    d = ImageDraw.Draw(im)
    mid(d, 60, "Katze weg!", font(SERIF, 100), (40, 40, 40))
    d.ellipse([264, 220, 504, 440], fill=(196, 128, 62))
    for s in (-1, 1):
        d.polygon([(384 + s * 110, 290), (384 + s * 96, 180), (384 + s * 30, 240)], fill=(196, 128, 62))
        d.ellipse([384 + s * 52 - 16, 300, 384 + s * 52 + 16, 340], fill=(40, 60, 30))
    d.polygon([(370, 366), (398, 366), (384, 382)], fill=(120, 60, 60))
    mid(d, 470, "Hört auf Mirabelle", font(MED, 58), (60, 60, 60))
    for i in range(8):
        d.line([(i * 96, 580), (i * 96, W)], fill=(120, 120, 120), width=4)
        body(d, i * 96 + 26, 600, i * 96 + 74, 740, 18, (90, 90, 110), random.Random(i), 5)
    return im


def main():
    t = math.tau
    ahorn = star([(0, 1.0), (.75, .95), (1.65, .8), (t - 1.65, .8), (t - .75, .95)], .42, 1)
    platane = star([(0, .95), (.95, .92), (2.0, .62), (t - 2.0, .62), (t - .95, .92)], .6, 1)
    cells = [flyer_club(), flyer_floh(), flyer_pizza(), flyer_konzert(), flyer_umzug(), flyer_kurs(), flyer_back(), zeitung(False),
             zeitung(True), bon(False), fahrschein(), serviette(), baecker(), brief(), strafzettel(), folie(),
             leaf(ahorn, ((206, 128, 32), (170, 62, 26)), 50), leaf(platane, ((176, 142, 62), (134, 96, 44)), 51),
             leaf(oval(.78), ((196, 166, 54), (150, 134, 48)), 52), leaf(oval(.5, .2, 7), ((132, 90, 46), (104, 66, 34)), 53),
             leaf(oval(.6), ((214, 176, 46), (186, 140, 40)), 54), leaf(oval(.62, .05, 9), ((104, 70, 42), (74, 50, 32)), 55),
             bon(True), euro(5, (168, 172, 170), 60), euro(10, (206, 128, 110), 61), euro(20, (112, 146, 184), 62), euro(50, (222, 152, 78), 63),
             plakat(), verkohlt(), pappe(), abreisser(), paper((238, 236, 228), 45, 4)]
    assert len(cells) == len(NAMES) == 32
    sheet = Image.new("RGBA", (C * 8, C * 4))
    for i, im in enumerate(cells):
        im = im.convert("RGBA")
        a = im.getchannel("A")
        if a.getextrema()[0] < 255:           # Farbe unter den ausgestanzten Rand ziehen, sonst säumt es beim Verkleinern schwarz
            rgb = im.convert("RGB")
            blur = rgb.copy()
            blur.paste(Image.new("RGB", rgb.size, tuple(int(v) for v in np.asarray(rgb)[np.asarray(a) > 128].mean(axis=0))), (0, 0), ImageChops.invert(a))
            im = blur.convert("RGBA")
            im.putalpha(a)
        sheet.paste(im.resize((C, C), Image.LANCZOS), ((i % 8) * C, (i // 8) * C))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "papier.png"), optimize=True)
    print("papier.png", os.path.getsize(os.path.join(OUT, "papier.png")) // 1024, "KB")
    if len(sys.argv) > 1:
        bg = Image.new("RGBA", sheet.size, (90, 90, 96, 255))
        bg.alpha_composite(sheet)
        bg.convert("RGB").save(sys.argv[1])


main()
