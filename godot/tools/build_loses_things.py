#!/usr/bin/env python3
"""Bilder für Kleckse und Bälle (Auftrag 69, System `loses`) nach assets/loses/. Alles gerechnet, kein fremdes Material.

  python3 godot/tools/build_loses_things.py       danach einmal `godot --headless --path godot --import`

kleckse.png (1024×512, 4×2 Felder): R Dicke, G Kern (Dotter, Schaum, Stückchen), A Deckung. 0–3 Spritzer, 4–5 Pfützen, 6 Scherben, 7 Krümel/Erde.
ball.png (1024×512): Fußball als Zylinderkarte, ball_n.png dazu die Nähte als Normale. dose.png (512×256): Banderole der Farbdose (grau, wird eingefärbt).
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "loses")
N = 256


def grid(n=N):
    y, x = np.mgrid[0:n, 0:n]
    return (x + .5) / n * 2 - 1, (y + .5) / n * 2 - 1


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def blob_field(x, y, balls):
    f = np.zeros_like(x)
    for cx, cy, r in balls:
        f += (r * r / ((x - cx) ** 2 + (y - cy) ** 2 + 1e-4)) ** 2          # vierte Potenz: Die Arme bleiben schlank
    return f


def splat(seed):
    r = np.random.default_rng(seed)
    x, y = grid()
    balls = [(r.uniform(-.06, .06), r.uniform(-.06, .06), .2) for _ in range(5)]
    for _ in range(r.integers(11, 16)):                   # Strahlen: Kette kleiner werdender Tropfen nach außen
        a, ln = r.uniform(0, 2 * np.pi), r.uniform(.34, .86)
        d = .2
        while d < ln:
            s = .075 * (1 - d / 1.05) * r.uniform(.6, 1.15)
            balls.append((np.cos(a) * d, np.sin(a) * d, max(s, .012)))
            d += r.uniform(.05, .11)
        if r.random() < .7:
            balls.append((np.cos(a) * ln, np.sin(a) * ln, r.uniform(.03, .05)))
    f = blob_field(x, y, balls)
    cover = smooth(f, .85, 1.1) * smooth(-np.hypot(x, y), -.98, -.9)
    height = np.clip(1 - np.exp(-(f - .8) * .5), 0, 1) * cover
    height = nd.gaussian_filter(height, 1.6) * (.75 + .25 * nd.gaussian_filter(r.random((N, N)), 6) * 2)
    core = np.zeros_like(x)
    for _ in range(3):
        cx, cy = r.uniform(-.16, .16, 2)
        core = np.maximum(core, smooth(-np.hypot((x - cx) * r.uniform(.8, 1.2), y - cy), -r.uniform(.12, .24), -.05))
    return height, core * cover, cover


def puddle(seed):
    r = np.random.default_rng(seed)
    x, y = grid()
    balls = [(r.uniform(-.3, .3), r.uniform(-.25, .25), r.uniform(.16, .3)) for _ in range(7)]
    balls += [(np.cos(a) * d, np.sin(a) * d, r.uniform(.025, .05)) for a, d in zip(r.uniform(0, 6.28, 14), r.uniform(.6, .86, 14))]
    f = blob_field(x, y, balls)
    cover = smooth(f, 1.0, 1.2) * smooth(-np.hypot(x, y), -.98, -.88)
    height = np.clip(nd.gaussian_filter(cover, 5) * 1.3 - .25, 0, 1) * .55 + cover * .2
    bub = np.zeros_like(x)
    for _ in range(420):                                  # Schaumbläschen, dicht am Rand
        a, d, s = r.uniform(0, 6.28), abs(r.normal(.3, .22)), r.uniform(.008, .032)
        q = np.hypot(x - np.cos(a) * d, y - np.sin(a) * d)
        bub = np.maximum(bub, smooth(-abs(q - s), -.007, 0) * .9 + smooth(-q, -s, -s * .6) * .5)
    return height, np.clip(bub, 0, 1) * cover, cover


def pieces(seed, count, lo, hi, corners):
    r = np.random.default_rng(seed)
    big = N * 4
    a, h, c = Image.new("L", (big, big)), Image.new("L", (big, big)), Image.new("L", (big, big))
    da, dh, dc = ImageDraw.Draw(a), ImageDraw.Draw(h), ImageDraw.Draw(c)
    for _ in range(count):
        ang, d, s = r.uniform(0, 6.28), min(abs(r.normal(0, .42)), .9), r.uniform(lo, hi)
        cx, cy = np.cos(ang) * d, np.sin(ang) * d
        t = np.sort(r.uniform(0, 6.28, r.integers(*corners)))
        pts = [((cx + np.cos(q) * s * r.uniform(.6, 1.1)) * .5 + .5, (cy + np.sin(q) * s * r.uniform(.6, 1.1)) * .5 + .5) for q in t]
        pts = [(p[0] * big, p[1] * big) for p in pts]
        da.polygon(pts, fill=255)
        dh.polygon(pts, fill=int(r.uniform(90, 255)))
        dc.polygon(pts, fill=int(r.uniform(0, 255)))
        dh.line(pts + [pts[0]], fill=255, width=5)        # helle Bruchkante
    f = lambda im: np.asarray(im.resize((N, N), Image.LANCZOS), float) / 255
    return f(h), f(c), f(a)


def football():
    """Zwölf Fünfecke, zwanzig Sechsecke: jede Richtung gehört zur nächsten Fläche."""
    w, h = 1024, 512
    p = (1 + 5 ** .5) / 2
    v = np.array([(0, s1, s2 * p) for s1 in (1, -1) for s2 in (1, -1)] + [(s1, s2 * p, 0) for s1 in (1, -1) for s2 in (1, -1)] + [(s2 * p, 0, s1) for s1 in (1, -1) for s2 in (1, -1)], float)
    v /= np.linalg.norm(v[0])
    edge = np.min([np.linalg.norm(v[0] - q) for q in v[1:]])
    hexes = []
    for i in range(12):
        for j in range(i):
            for k in range(j):
                if max(np.linalg.norm(v[i] - v[j]), np.linalg.norm(v[j] - v[k]), np.linalg.norm(v[i] - v[k])) < edge * 1.05:
                    q = v[i] + v[j] + v[k]
                    hexes.append(q / np.linalg.norm(q))
    y, x = np.mgrid[0:h, 0:w]
    lon, lat = (x + .5) / w * 2 * np.pi, np.pi / 2 - (y + .5) / h * np.pi
    d = np.stack([np.cos(lat) * np.sin(lon), np.sin(lat), np.cos(lat) * np.cos(lon)], -1)
    faces = np.concatenate([v * 1.0, np.array(hexes) * 1.0267])      # Kehrwert der Flächenabstände: Fünfecke liegen weiter außen
    dots = d @ faces.T
    srt = np.sort(dots, -1)
    who = np.argmax(dots, -1)
    gap = srt[..., -1] - srt[..., -2]
    seam = 1 - smooth(gap, .0, .028)
    r = np.random.default_rng(5)
    grain = nd.gaussian_filter(r.random((h, w)), 1.2, mode="wrap")
    grain = (grain - grain.mean()) / grain.std()
    dirt = nd.gaussian_filter(r.random((h, w)), 26, mode="wrap")
    dirt = smooth((dirt - dirt.min()) / (dirt.max() - dirt.min()), .45, .9)
    col = np.where((who < 12)[..., None], [.055, .06, .07], [.86, .85, .81])
    col = col * (1 + .025 * grain[..., None])
    col = col * (1 - .75 * seam[..., None]) + np.array([.08, .075, .07]) * .75 * seam[..., None]
    col = col * (1 - .42 * dirt[..., None]) + np.array([.36, .30, .22]) * .42 * dirt[..., None] * .8
    Image.fromarray((np.clip(col, 0, 1) * 255).astype("u1")).save(os.path.join(OUT, "ball.png"), optimize=True)
    hgt = nd.gaussian_filter(-seam * 1.0 + .03 * grain, 1.0, mode="wrap")
    gx, gy = np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1), np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)
    n = np.stack([-gx * 3, gy * 3, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype("u1")).save(os.path.join(OUT, "ball_n.png"), optimize=True)


def label():
    from PIL import ImageFont
    im = Image.new("RGB", (512, 256), (236, 234, 228))
    d = ImageDraw.Draw(im)
    font = lambda s: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", s)
    for x in (0, 256):
        d.rectangle((x, 92, x + 256, 176), fill=(120, 120, 120))
        d.text((x + 128, 46), "WANDFROH", font=font(30), fill=(40, 42, 46), anchor="mm")
        d.text((x + 128, 134), "Buntlack", font=font(34), fill=(250, 250, 250), anchor="mm")
        d.text((x + 128, 206), "seidenmatt · 750 ml", font=font(15), fill=(70, 72, 76), anchor="mm")
    im.filter(ImageFilter.GaussianBlur(.4)).save(os.path.join(OUT, "dose.png"), optimize=True)


def main():
    sheet = np.zeros((2 * N, 4 * N, 4), "u1")
    cells = [splat(3), splat(14), splat(25), splat(36), puddle(4), puddle(9), pieces(5, 60, .02, .13, (3, 6)), pieces(6, 260, .012, .06, (5, 8))]
    for i, (h, c, a) in enumerate(cells):
        y, x = i // 4 * N, i % 4 * N
        edge = np.ones((N, N))
        edge[:3], edge[-3:], edge[:, :3], edge[:, -3:] = 0, 0, 0, 0
        sheet[y:y + N, x:x + N] = (np.clip(np.stack([h, c, np.zeros_like(h), a * edge], -1), 0, 1) * 255).astype("u1")
    Image.fromarray(sheet, "RGBA").save(os.path.join(OUT, "kleckse.png"), optimize=True)
    football()
    label()
    for f in ("kleckse.png", "ball.png", "ball_n.png", "dose.png"):
        print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")


main()
