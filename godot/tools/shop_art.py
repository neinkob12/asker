"""Zeichenwerkzeug für die Bilder in den Läden (`build_shop_retail_images.py`): Schrift, Verläufe, Alterung, kleine Illustrationen.

Alles wird doppelt so groß gezeichnet und dann verkleinert. Namen, Titel und Zeichen sind erfunden, es gibt keine Logos.
Schriften: tools/shop_fonts/ (SIL Open Font License, nur zum Zeichnen, nicht im Spiel) und Barlow aus assets/fonts/.
"""
from __future__ import annotations

import math
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SS = 2
_fonts = {}
BARLOW = {"b": "BarlowCondensed-Bold", "sb": "BarlowSemiCondensed-SemiBold", "m": "BarlowSemiCondensed-Medium", "xi": "BarlowCondensed-ExtraBoldItalic",
          "cm": "BarlowCondensed-Medium"}


def font(name, size):
    size = max(int(size), 5)
    if (name, size) not in _fonts:
        path = os.path.join(HERE, "..", "assets", "fonts", BARLOW[name] + ".ttf") if name in BARLOW else os.path.join(HERE, "shop_fonts", name + ".ttf")
        _fonts[(name, size)] = ImageFont.truetype(path, size)
    return _fonts[(name, size)]


def rgb(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))
    return tuple(int(v) for v in c[:3])


def mix(a, b, t):
    a, b = rgb(a), rgb(b)
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def dark(c, t):
    return mix(c, (0, 0, 0), t)


def light(c, t):
    return mix(c, (255, 255, 255), t)


class Art:
    """Ein Bild von w × h Punkten, gezeichnet in Punkten des fertigen Bildes."""

    def __init__(self, w, h, bg="#ffffff", seed=0):
        self.w, self.h = w, h
        self.im = Image.new("RGB", (w * SS, h * SS), rgb(bg))
        self.d = ImageDraw.Draw(self.im)
        self.r = random.Random(f"{seed}")

    def _s(self, pts):
        return [(x * SS, y * SS) for x, y in pts]

    def grad(self, c0, c1, box=None, horizontal=False):
        x0, y0, x1, y1 = [int(v * SS) for v in (box or (0, 0, self.w, self.h))]
        n = (x1 - x0) if horizontal else (y1 - y0)
        t = np.linspace(0, 1, max(n, 1))[:, None]
        line = (np.array(rgb(c0)) * (1 - t) + np.array(rgb(c1)) * t).astype(np.uint8)
        a = np.repeat(line[None], y1 - y0, 0) if horizontal else np.repeat(line[:, None], x1 - x0, 1)
        self.im.paste(Image.fromarray(a), (x0, y0))

    def rect(self, x0, y0, x1, y1, c, r=0, line=None, lw=1):
        b = [x0 * SS, y0 * SS, x1 * SS, y1 * SS]
        f = None if c is None else rgb(c)
        o = None if line is None else rgb(line)
        if r:
            self.d.rounded_rectangle(b, r * SS, f, o, int(lw * SS))
        else:
            self.d.rectangle(b, f, o, int(lw * SS))

    def oval(self, cx, cy, rx, ry, c, line=None, lw=1):
        self.d.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], None if c is None else rgb(c), None if line is None else rgb(line), int(lw * SS))

    def poly(self, pts, c):
        self.d.polygon(self._s(pts), rgb(c))

    def line(self, pts, c, w=1):
        self.d.line(self._s(pts), rgb(c), max(1, int(w * SS)), joint="curve")

    def arc(self, cx, cy, r, a0, a1, c, w=1):
        self.d.arc([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], a0, a1, rgb(c), int(w * SS))

    def tw(self, txt, name, size):
        return font(name, size * SS).getlength(txt) / SS

    def text(self, x, y, txt, name, size, c, anchor="lm", maxw=None):
        """Text; wird schmaler gesetzt, wenn er nicht in `maxw` passt."""
        if maxw:
            n = self.tw(txt, name, size)
            if n > maxw:
                size *= maxw / n
        self.d.text((x * SS, y * SS), txt, font=font(name, size * SS), fill=rgb(c), anchor=anchor)
        return size

    def para(self, x, y, txt, name, size, c, maxw, lead=1.2, center=False):
        """Umbrochener Text, gibt die Höhe darunter zurück."""
        words, line = txt.split(), ""
        lines = []
        for w in words:
            t = (line + " " + w).strip()
            if self.tw(t, name, size) > maxw and line:
                lines.append(line)
                line = w
            else:
                line = t
        lines.append(line)
        for ln in lines:
            self.text(x + (maxw / 2 if center else 0), y, ln, name, size, c, "mt" if center else "lt", maxw)
            y += size * lead
        return y

    def greek(self, x0, y0, x1, y1, c, size=3, lead=2.2):
        """Kleingedrucktes als Striche (aus der Nähe Zeilen, nie falsche Buchstaben)."""
        y = y0
        while y < y1:
            x = x0
            end = x1 if self.r.random() > 0.2 else x0 + (x1 - x0) * self.r.uniform(0.4, 0.9)
            while x < end:
                n = min(self.r.uniform(1.5, 6) * size * 0.6, end - x)
                self.rect(x, y, x + n, y + size * 0.55, c)
                x += n + size * 0.5
            y += size * lead * 0.62

    def rotated(self, other, cx, cy, deg):
        """Ein anderes Bild gedreht einsetzen, mit weichem Schatten."""
        a = other.im.convert("RGBA").rotate(deg, Image.BICUBIC, expand=True)
        sh = Image.new("RGBA", a.size, (0, 0, 0, 0))
        sh.putalpha(a.getchannel("A").point(lambda v: v * 90 // 255))
        sh = sh.filter(ImageFilter.GaussianBlur(3 * SS))
        p = (int(cx * SS - a.width / 2), int(cy * SS - a.height / 2))
        self.im.paste(sh, (p[0] + 2 * SS, p[1] + 3 * SS), sh)
        self.im.paste(a, p, a)

    def soft(self, fn, blur=4, alpha=1.0):
        """Weicher Schatten oder Schein: `fn(d)` malt weiß auf eine Maske; gibt eine Funktion zurück, die eine Farbe hineinsetzt."""
        m = Image.new("L", self.im.size, 0)
        fn(ImageDraw.Draw(m))
        m = m.filter(ImageFilter.GaussianBlur(blur * SS)).point(lambda v: int(v * alpha))

        def fill(c):
            self.im.paste(Image.new("RGB", self.im.size, rgb(c)), (0, 0), m)
        return fill

    def shadow(self, cx, cy, rx, ry, alpha=0.5, blur=5, c="#000000"):
        self.soft(lambda d: d.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], 255), blur, alpha)(c)

    def ball(self, cx, cy, rx, ry, c, hi=0.35):
        """Kugelig schattierter Körper."""
        x0, y0, x1, y1 = [int(v * SS) for v in (cx - rx, cy - ry, cx + rx, cy + ry)]
        if x1 - x0 < 2 or y1 - y0 < 2:
            return
        yy, xx = np.mgrid[-1:1:complex(0, y1 - y0), -1:1:complex(0, x1 - x0)]
        rr = xx * xx + yy * yy
        z = np.sqrt(np.clip(1 - rr, 0, 1))
        s = np.clip(0.45 + 0.7 * (z * 0.6 - xx * 0.35 - yy * 0.6), 0.25, 1.25)[..., None]
        spec = np.clip(1 - ((xx + 0.35) ** 2 + (yy + 0.45) ** 2) * 7, 0, 1)[..., None] * hi
        a = np.clip(np.array(rgb(c)) * s * (1 - spec) + 255 * spec, 0, 255).astype(np.uint8)
        m = (np.clip((1 - rr) * max(rx, ry) * 0.5 * SS, 0, 1) * 255).astype(np.uint8)
        self.im.paste(Image.fromarray(a), (x0, y0), Image.fromarray(m))

    def age(self, amount=0.4, tone="#d9c48e", folds=0, stains=0):
        """Alterung: vergilbt zum Rand, Knicke, Flecken, leichtes Korn."""
        a = np.asarray(self.im, np.float32) / 255
        h, w = a.shape[:2]
        g = np.random.default_rng(self.r.randrange(1 << 30))
        yy, xx = np.mgrid[-1:1:complex(0, h), -1:1:complex(0, w)]
        big = np.asarray(Image.fromarray((g.random((9, 9)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
        edge = np.clip(np.maximum(abs(xx), abs(yy)) ** 6 * 0.7 + big * 0.5, 0, 1) * amount
        t = np.array(rgb(tone), np.float32) / 255
        a = a * (1 - edge[..., None]) + a * t * edge[..., None]
        for _ in range(folds):
            horizontal = g.random() < 0.5
            at = g.uniform(-0.6, 0.6)
            k = (yy if horizontal else xx) - at + (xx if horizontal else yy) * g.uniform(-0.03, 0.03)
            px = 2.0 / (h if horizontal else w)
            a += (np.exp(-(k / (px * 2.2)) ** 2) * 0.16 - np.exp(-((k - px * 4) / (px * 5)) ** 2) * 0.10)[..., None] * min(amount * 2, 1)
        for _ in range(stains):
            cx, cy, r = g.uniform(-0.8, 0.8), g.uniform(-0.8, 0.8), g.uniform(0.12, 0.3)
            q = np.sqrt((xx - cx) ** 2 + ((yy - cy) * h / w) ** 2) / r + (big - 0.5) * 0.3
            ring = np.exp(-((q - 1) / 0.07) ** 2) * 0.35 + (q < 1) * 0.07
            a *= 1 - ring[..., None] * np.array([0.35, 0.55, 0.8]) * min(amount * 2, 1)
        a += (g.random((h, w, 1)) - 0.5) * 0.035
        self.im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
        self.d = ImageDraw.Draw(self.im)
        return self

    def smear(self, amount=0.5):
        """Kreidetafel: Wischspuren und Staub."""
        a = np.asarray(self.im, np.float32)
        h, w = a.shape[:2]
        g = np.random.default_rng(self.r.randrange(1 << 30))
        n = np.asarray(Image.fromarray((g.random((14, 5)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
        f = np.asarray(Image.fromarray((g.random((h // 3, w // 60 + 2)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
        dust = np.clip(n * 0.8 + f * 0.4 - 0.45, 0, 1)[..., None] * 60 * amount
        ghost = np.asarray(self.im.filter(ImageFilter.GaussianBlur(7 * SS)), np.float32) * 0.30 * amount
        grain = 0.72 + 0.56 * g.random((h, w, 1))
        base = a.min(axis=(0, 1))
        a = base + (a - base) * np.clip(grain, 0, 1.05) + dust + ghost
        self.im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
        self.d = ImageDraw.Draw(self.im)
        return self

    def out(self):
        return self.im.resize((self.w, self.h), Image.LANCZOS)


# ------------------------------------------------------------------------------------------------ Bildchen

def landscape(a, box, kind, seed=0):
    """Kleine Landschaft: berge, meer, stadt, wald, wueste, nacht, feld, rhein."""
    r = random.Random(seed)
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    sky = {"berge": ("#7fb2d9", "#f3dcc0"), "meer": ("#5fa9d8", "#dff0f2"), "stadt": ("#f0a35e", "#f7dfae"), "wald": ("#a9c9b8", "#eef0d8"),
           "wueste": ("#e9b46a", "#f7e2b8"), "nacht": ("#0d1636", "#43305c"), "feld": ("#8ec5e8", "#f4efd2"), "rhein": ("#36507f", "#f2a477")}[kind]
    a.grad(sky[0], sky[1], box)
    hor = y0 + h * 0.6
    if kind in ("berge", "stadt", "wueste", "rhein", "feld"):
        a.oval(x0 + w * r.uniform(0.25, 0.75), y0 + h * 0.3, h * 0.08, h * 0.08, light(sky[1], 0.6))
    if kind == "nacht":
        for _ in range(60):
            a.oval(x0 + r.random() * w, y0 + r.random() * h * 0.6, 0.6, 0.6, "#ffffff")
        a.oval(x0 + w * 0.72, y0 + h * 0.22, h * 0.09, h * 0.09, "#f7efcf")
    layers = {"berge": ["#8fa3bd", "#66809c", "#3f5d63", "#2d463b"], "wald": ["#8fb09a", "#5d8a6a", "#356046", "#1f3f2e"], "wueste": ["#d99a55", "#c67f40", "#a9632f"],
              "feld": ["#9dbb6a", "#7da24c", "#c9b04f"], "nacht": ["#1b2145", "#12162f"], "meer": [], "stadt": [], "rhein": ["#3c4670"]}[kind]
    for i, c in enumerate(layers):
        base = y0 + h * (0.45 + 0.14 * i)
        amp = h * (0.2 if kind == "berge" else 0.07)
        ph, pts = r.random() * 9, [(x0, y1)]
        n = 24
        for k in range(n + 1):
            t = k / n
            v = math.sin(t * 7 + ph) * 0.5 + math.sin(t * 17 + ph * 2) * 0.3
            if kind == "berge":
                v = abs(math.sin(t * 5 + ph + i)) * 1.4 - 0.6 + r.uniform(-0.12, 0.12)
            pts.append((x0 + w * t, base - amp * v))
        a.poly(pts + [(x1, y1)], c)
        if kind == "wald":
            for _ in range(26):
                tx, th = x0 + r.random() * w, h * r.uniform(0.1, 0.22)
                a.poly([(tx - th * 0.22, base + h * 0.06), (tx, base + h * 0.06 - th), (tx + th * 0.22, base + h * 0.06)], dark(c, r.uniform(0, 0.2)))
    if kind in ("meer", "rhein"):
        a.grad("#2d6f9a" if kind == "meer" else "#d98d66", "#123c5c" if kind == "meer" else "#27375c", (x0, hor, x1, y1))
        for _ in range(40):
            y = hor + r.random() ** 1.6 * (y1 - hor)
            n = (y - hor) / (y1 - hor) * w * 0.12 + 3
            x = x0 + r.random() * (w - n)
            a.line([(x, y), (x + n, y)], light(sky[1], 0.2), 0.7)
    if kind in ("stadt", "rhein", "nacht"):
        x = x0
        while x < x1:
            bw = w * r.uniform(0.04, 0.1)
            bh = h * r.uniform(0.1, 0.34)
            c = mix("#3b2f45", sky[1], r.uniform(0, 0.25))
            a.rect(x, hor - bh, min(x + bw, x1), hor + (h if kind == "stadt" else 0), c)
            for _ in range(int(bh * bw / 40)):
                wx, wy = x + r.random() * bw * 0.8 + 1, hor - bh + r.random() * bh * 0.9 + 2
                if wx < x1 - 2:
                    a.rect(wx, wy, wx + 1.2, wy + 1.8, "#ffd98a")
            x += bw


def head(a, cx, cy, s, skin, hair, style, shirt="#444444", seed=0):
    """Schlichter gezeichneter Kopf ohne echtes Vorbild (Friseurplakate, Buchtitel, Modeplakate). `s` = Kopfhöhe."""
    r = random.Random(seed)
    a.poly([(cx - s * 0.62, cy + s * 1.15), (cx - s * 0.5, cy + s * 0.72), (cx - s * 0.16, cy + s * 0.58), (cx + s * 0.16, cy + s * 0.58), (cx + s * 0.5, cy + s * 0.72), (cx + s * 0.62, cy + s * 1.15)], shirt)
    a.rect(cx - s * 0.14, cy + s * 0.3, cx + s * 0.14, cy + s * 0.64, dark(skin, 0.18), 3)
    if style in ("lang", "wellen", "bob"):
        n = {"lang": 0.95, "wellen": 0.85, "bob": 0.42}[style]
        a.poly([(cx - s * 0.42, cy - s * 0.2), (cx - s * 0.46, cy + s * n), (cx - s * 0.2, cy + s * n * 1.02), (cx + s * 0.2, cy + s * n * 1.02), (cx + s * 0.46, cy + s * n), (cx + s * 0.42, cy - s * 0.2)], dark(hair, 0.2))
    a.oval(cx - s * 0.345, cy + s * 0.04, s * 0.05, s * 0.09, dark(skin, 0.1))
    a.oval(cx + s * 0.345, cy + s * 0.04, s * 0.05, s * 0.09, dark(skin, 0.1))
    face = [(cx + s * 0.34 * math.cos(t) * (1 - 0.18 * max(math.sin(t), 0) ** 2), cy + s * (0.5 if math.sin(t) > 0 else 0.46) * math.sin(t)) for t in [k * math.pi / 24 for k in range(48)]]
    a.poly(face, skin)
    half = [(x, y) for x, y in face if x >= cx + s * 0.1]
    a.poly(half + [(cx + s * 0.14, cy + s * 0.4)], dark(skin, 0.07))
    for sx in (-1, 1):
        a.oval(cx + sx * s * 0.14, cy + s * 0.0, s * 0.055, s * 0.03, "#ffffff")
        a.oval(cx + sx * s * 0.14, cy + s * 0.0, s * 0.026, s * 0.03, "#2a201c")
        a.line([(cx + sx * s * 0.07, cy - s * 0.085), (cx + sx * s * 0.21, cy - s * 0.095)], dark(hair, 0.3), s * 0.022)
    a.line([(cx + s * 0.005, cy + s * 0.02), (cx + s * 0.035, cy + s * 0.15), (cx - s * 0.02, cy + s * 0.165)], dark(skin, 0.3), s * 0.012)
    a.line([(cx - s * 0.085, cy + s * 0.265), (cx, cy + s * 0.28), (cx + s * 0.085, cy + s * 0.262)], mix(skin, "#a03838", 0.6), s * 0.026)
    top = cy - s * 0.46
    if style == "bart":
        a.poly([(cx - s * 0.33, cy + s * 0.08), (cx - s * 0.3, cy + s * 0.36), (cx, cy + s * 0.56), (cx + s * 0.3, cy + s * 0.36), (cx + s * 0.33, cy + s * 0.08), (cx + s * 0.2, cy + s * 0.2), (cx, cy + s * 0.19), (cx - s * 0.2, cy + s * 0.2)], hair)
        a.line([(cx - s * 0.08, cy + s * 0.28), (cx + s * 0.08, cy + s * 0.28)], "#b06a5c", s * 0.03)
    if style in ("fade", "bart", "scheitel", "tolle"):
        up = {"fade": 0.1, "bart": 0.13, "scheitel": 0.12, "tolle": 0.24}[style]
        a.poly([(cx - s * 0.35, cy - s * 0.12), (cx - s * 0.36, cy - s * 0.32), (cx - s * 0.26, top - s * up * 0.6), (cx, top - s * up), (cx + s * 0.27, top - s * up * 0.5),
                (cx + s * 0.36, cy - s * 0.32), (cx + s * 0.35, cy - s * 0.12), (cx + s * 0.27, cy - s * 0.26), (cx - s * 0.1, cy - s * 0.31), (cx - s * 0.27, cy - s * 0.24)], hair)
    else:
        a.poly([(cx - s * 0.42, cy + s * 0.12), (cx - s * 0.43, cy - s * 0.3), (cx - s * 0.25, top - s * 0.1), (cx, top - s * 0.14), (cx + s * 0.25, top - s * 0.1), (cx + s * 0.43, cy - s * 0.3),
                (cx + s * 0.42, cy + s * 0.12), (cx + s * 0.31, cy - s * 0.12), (cx + s * 0.05, cy - s * 0.3), (cx - s * 0.28, cy - s * 0.12)], hair)
    for _ in range(26):
        x = cx + r.uniform(-0.3, 0.3) * s
        a.line([(x, top - s * 0.05 + abs(x - cx) * 0.35), (x + r.uniform(-0.05, 0.08) * s, top + s * 0.1 + abs(x - cx) * 0.3)], light(hair, r.uniform(0.05, 0.25)), s * 0.008)


def flower(a, cx, cy, r, c, n=7, mid="#e6b93c"):
    for ring, k in ((1.0, 0.0), (0.7, 0.5)):
        for i in range(n):
            t = 2 * math.pi * (i + k) / n
            a.oval(cx + math.cos(t) * r * 0.55 * ring, cy + math.sin(t) * r * 0.55 * ring, r * 0.4 * ring, r * 0.4 * ring, dark(c, 0.12 * (i % 2) + (0.12 if ring == 1 else 0)))
    a.oval(cx, cy, r * 0.2, r * 0.2, mid)


# --- Speisen für die Tafeln (Teller und Zutaten von schräg oben)

def plate(a, cx, cy, r, c="#f3f1ea"):
    a.shadow(cx + r * 0.06, cy + r * 0.12, r, r * 0.72, 0.55, r * 0.06)
    a.oval(cx, cy, r, r * 0.7, dark(c, 0.1))
    a.oval(cx, cy - r * 0.02, r * 0.97, r * 0.67, c)
    a.oval(cx, cy + r * 0.01, r * 0.72, r * 0.48, dark(c, 0.06))


def bits(a, cx, cy, rx, ry, cols, n, size, seed=0):
    r = random.Random(seed)
    pts = sorted([(r.random() ** 0.5, r.random() * 6.283) for _ in range(n)], key=lambda p: p[0] * math.sin(p[1]))
    for q, t in pts:
        c = r.choice(cols)
        s = size * r.uniform(0.7, 1.3)
        a.ball(cx + q * rx * math.cos(t), cy + q * ry * math.sin(t), s * r.uniform(0.8, 1.6), s * 0.7, c, 0.15)


def strips(a, cx, cy, rx, ry, cols, n, size, seed=0, curl=0.4):
    r = random.Random(seed)
    pts = sorted([(r.random() ** 0.5, r.random() * 6.283) for _ in range(n)], key=lambda p: p[0] * math.sin(p[1]))
    for q, t in pts:
        x, y, g = cx + q * rx * math.cos(t), cy + q * ry * math.sin(t), r.random() * 3.1
        ln = size * r.uniform(2, 4)
        p = [(x + math.cos(g + curl * k) * ln * (k / 4 - 0.5), y + math.sin(g + curl * k) * ln * 0.7 * (k / 4 - 0.5)) for k in range(5)]
        c = r.choice(cols)
        a.line([(u + size * 0.1, v + size * 0.3) for u, v in p], dark(c, 0.45), size * 1.05)
        a.line(p, c, size)
        a.line([(u - size * 0.1, v - size * 0.2) for u, v in p[1:4]], light(c, 0.3), size * 0.25)


GREEN = ["#5f9a35", "#7db548", "#4a8230", "#93c25a"]
MEAT = ["#8a4f2a", "#a5663a", "#6f3c1f", "#b97a48"]


def food(a, kind, cx, cy, r, seed=0):
    """Eine Speise um (cx, cy) mit Halbmesser r."""
    if kind == "doener":                              # Viertel Fladenbrot als Tasche, Füllung quillt oben heraus
        a.shadow(cx, cy + r * 0.72, r * 0.7, r * 0.16, 0.6, r * 0.08)
        q = random.Random(seed)
        back = [(cx - r * 0.95, cy - r * 0.42), (cx - r * 0.6, cy - r * 0.62), (cx + r * 0.6, cy - r * 0.62), (cx + r * 0.95, cy - r * 0.42), (cx, cy + r * 0.8)]
        a.poly(back, "#b9843f")
        strips(a, cx, cy - r * 0.42, r * 0.78, r * 0.17, GREEN, 40, r * 0.1, seed)
        strips(a, cx, cy - r * 0.45, r * 0.7, r * 0.16, MEAT, 46, r * 0.11, seed + 1)
        strips(a, cx, cy - r * 0.42, r * 0.7, r * 0.14, ["#a8326b", "#c14a82", "#f2ead8", "#ffffff"], 18, r * 0.055, seed + 2)
        for i in range(3):
            a.ball(cx + r * (-0.45 + i * 0.42), cy - r * 0.36, r * 0.17, r * 0.12, "#cf3b2b", 0.35)
        edge = [(cx + r * (-0.95 + 1.9 * t), cy - r * (0.36 - 0.13 * math.sin(t * math.pi) * -1) + r * 0.05 * math.sin(t * 19)) for t in [k / 16 for k in range(17)]]
        for k in range(12):
            t = k / 11
            sh = [(cx + (x - cx) * (1 - 0.1 * t), y + r * 0.10 * t) for x, y in edge]
            a.poly(sh + [(cx + r * 0.12 * (1 - t), cy + r * (0.82 - 0.12 * t)), (cx - r * 0.12 * (1 - t), cy + r * (0.82 - 0.12 * t))], mix("#c8924a", "#e6bd78", t))
        for _ in range(46):
            t, k = q.uniform(-0.75, 0.75), q.random()
            if abs(t) < 0.8 * (1 - k):
                a.oval(cx + r * t, cy + r * (-0.05 + 0.7 * k), r * 0.028, r * 0.02, "#f8ecd0")
        for k in range(4):
            a.line([(cx + r * (-0.5 + 0.3 * k), cy - r * 0.02), (cx + r * (-0.28 + 0.2 * k), cy + r * 0.3)], "#a8702f", r * 0.05)
        a.poly([(cx - r * 0.5, cy + r * 0.12), (cx + r * 0.5, cy + r * 0.2), (cx + r * 0.05, cy + r * 0.95), (cx - r * 0.08, cy + r * 0.95)], "#f2efe6")
        a.poly([(cx + r * 0.1, cy + r * 0.17), (cx + r * 0.5, cy + r * 0.2), (cx + r * 0.05, cy + r * 0.95)], "#d9d5c9")
        return
    if kind in ("burger", "fischbroetchen", "belegt"):
        a.shadow(cx, cy + r * 0.5, r * 0.95, r * 0.25, 0.6, r * 0.08)
        bread = {"doener": "#d9a860", "burger": "#c9853c", "fischbroetchen": "#cf9a55", "belegt": "#b97b3c"}[kind]
        a.ball(cx, cy + r * 0.28, r * 0.92, r * 0.3, dark(bread, 0.08), 0.1)
        if kind == "burger":
            a.ball(cx, cy + r * 0.16, r * 0.95, r * 0.17, "#5b3018", 0.1)
            a.poly([(cx - r * 0.9, cy + r * 0.04), (cx + r * 0.9, cy + r * 0.04), (cx + r * 0.6, cy + r * 0.2), (cx + r * 0.3, cy + r * 0.07), (cx - r * 0.1, cy + r * 0.22), (cx - r * 0.5, cy + r * 0.08)], "#f0b429")
        strips(a, cx, cy + r * 0.06, r * 0.85, r * 0.14, GREEN, 26, r * 0.09, seed)
        if kind == "doener":
            strips(a, cx, cy - r * 0.02, r * 0.8, r * 0.17, MEAT, 34, r * 0.1, seed + 1)
            strips(a, cx, cy - r * 0.1, r * 0.7, r * 0.1, ["#a8326b", "#c14a82", "#f2ead8"], 14, r * 0.06, seed + 2)
        elif kind == "fischbroetchen":
            a.ball(cx, cy + r * 0.02, r * 0.88, r * 0.13, "#aeb9bd", 0.4)
        elif kind == "belegt":
            a.ball(cx, cy + r * 0.03, r * 0.9, r * 0.09, "#f2c84b", 0.2)
        for i in range(4):
            a.ball(cx + r * (-0.55 + i * 0.36), cy + r * 0.02, r * 0.17, r * 0.09, "#cf3b2b", 0.3)
        a.ball(cx, cy - r * 0.22, r * 0.93, r * 0.36, bread, 0.25)
        if kind in ("burger", "doener"):
            q = random.Random(seed)
            for _ in range(24):
                t, k = q.random() * 6.28, q.random() ** 0.5
                a.oval(cx + math.cos(t) * k * r * 0.7, cy - r * 0.3 + math.sin(t) * k * r * 0.17, r * 0.028, r * 0.018, "#f6e7c4")
    elif kind in ("dueruem", "rolle"):
        a.shadow(cx, cy + r * 0.45, r * 0.9, r * 0.2, 0.6, r * 0.08)
        for k, dx in ((0, -0.3), (1, 0.3)) if kind == "dueruem" else ((0, -0.45), (1, 0), (2, 0.45)):
            w = 0.27 if kind == "dueruem" else 0.17
            c = "#e0bd84" if kind == "dueruem" else "#c98a3a"
            for s in range(18):
                t = s / 17
                a.ball(cx + r * (dx + 0.25 - 0.5 * t), cy + r * (-0.45 + 0.85 * t), r * w, r * w * 0.8, mix(c, "#a36a30", 0.15 * (s % 3)), 0.08)
            ex, ey = cx + r * (dx - 0.25), cy + r * 0.42
            a.oval(ex, ey, r * w * 0.95, r * w * 0.75, dark(c, 0.1))
            bits(a, ex, ey, r * w * 0.7, r * w * 0.5, MEAT + GREEN + ["#cf3b2b", "#f2ead8"], 22, r * 0.05, seed + k)
    elif kind == "teller":
        plate(a, cx, cy, r)
        strips(a, cx - r * 0.25, cy + r * 0.02, r * 0.35, r * 0.25, MEAT, 40, r * 0.09, seed)
        strips(a, cx + r * 0.3, cy - r * 0.15, r * 0.3, r * 0.2, ["#f0c04a", "#e0a532", "#f6d272"], 30, r * 0.07, seed + 1, 0.0)
        strips(a, cx + r * 0.25, cy + r * 0.2, r * 0.3, r * 0.17, GREEN + ["#cf3b2b"], 24, r * 0.07, seed + 2)
        a.ball(cx - r * 0.05, cy + r * 0.28, r * 0.16, r * 0.1, "#f7f3e6", 0.3)
    elif kind == "pommes":
        a.shadow(cx, cy + r * 0.6, r * 0.6, r * 0.18, 0.6, r * 0.08)
        q = random.Random(seed)
        for i in range(26):
            x = cx + q.uniform(-0.45, 0.45) * r
            t = q.uniform(-0.25, 0.25)
            top = cy - r * q.uniform(0.3, 0.85)
            c = q.choice(["#f0c04a", "#e3a834", "#f7d678"])
            a.line([(x, cy + r * 0.3), (x + t * r, top)], dark(c, 0.3), r * 0.12)
            a.line([(x, cy + r * 0.3), (x + t * r, top)], c, r * 0.09)
        a.poly([(cx - r * 0.55, cy - r * 0.15), (cx + r * 0.55, cy - r * 0.15), (cx + r * 0.4, cy + r * 0.65), (cx - r * 0.4, cy + r * 0.65)], "#c32a2a")
        a.poly([(cx + r * 0.2, cy - r * 0.15), (cx + r * 0.55, cy - r * 0.15), (cx + r * 0.4, cy + r * 0.65), (cx + r * 0.2, cy + r * 0.65)], "#9e1f22")
        for k in range(3):
            a.poly([(cx + r * (-0.4 + k * 0.3), cy - r * 0.15), (cx + r * (-0.28 + k * 0.3), cy - r * 0.15), (cx + r * (-0.24 + k * 0.22), cy + r * 0.65), (cx + r * (-0.31 + k * 0.22), cy + r * 0.65)], "#f2e6d4")
    elif kind == "currywurst":
        plate(a, cx, cy, r)
        for k in range(9):
            a.ball(cx + r * (-0.5 + 0.125 * k), cy + r * (0.08 * (k % 2) - 0.05), r * 0.13, r * 0.15, "#a4522a", 0.2)
        a.ball(cx - r * 0.02, cy - r * 0.02, r * 0.5, r * 0.13, "#b3261a", 0.35)
        bits(a, cx, cy - r * 0.03, r * 0.48, r * 0.12, ["#e0a32e"], 30, r * 0.018, seed)
        strips(a, cx + r * 0.1, cy + r * 0.32, r * 0.42, r * 0.1, ["#f0c04a", "#e3a834"], 14, r * 0.08, seed, 0)
    elif kind in ("suppe", "nudeln", "reis", "curry"):
        a.shadow(cx, cy + r * 0.4, r * 0.8, r * 0.3, 0.6, r * 0.08)
        bowl = {"suppe": "#24364f", "nudeln": "#8c1f1f", "reis": "#2d4a3a", "curry": "#1f2024"}[kind]
        a.ball(cx, cy + r * 0.25, r * 0.85, r * 0.55, bowl, 0.15)
        a.oval(cx, cy - r * 0.05, r * 0.95, r * 0.55, light(bowl, 0.25))
        a.oval(cx, cy - r * 0.04, r * 0.88, r * 0.49, {"suppe": "#c78a3c", "nudeln": "#7a4a22", "reis": "#e9e2cf", "curry": "#c9852b"}[kind])
        if kind in ("suppe", "nudeln"):
            strips(a, cx, cy, r * 0.75, r * 0.38, ["#ecd08a", "#e2be6c", "#f3dea6"] if kind == "suppe" else ["#c98f45", "#b87a34", "#dba85c"], 60, r * 0.05, seed, 1.1)
        if kind in ("reis",):
            bits(a, cx, cy, r * 0.8, r * 0.42, ["#fbf6e8", "#f2ead4"], 160, r * 0.03, seed)
        strips(a, cx - r * 0.35, cy - r * 0.05, r * 0.3, r * 0.18, MEAT, 12, r * 0.09, seed + 3)
        strips(a, cx + r * 0.35, cy + r * 0.05, r * 0.25, r * 0.16, GREEN, 14, r * 0.06, seed + 4)
        if kind == "suppe":
            a.ball(cx + r * 0.1, cy - r * 0.2, r * 0.2, r * 0.13, "#fbfaf2", 0.3)
            a.ball(cx + r * 0.1, cy - r * 0.2, r * 0.1, r * 0.07, "#f0a020", 0.4)
        for k in range(8):
            q = random.Random(seed + k)
            a.oval(cx + q.uniform(-0.6, 0.6) * r, cy + q.uniform(-0.3, 0.3) * r, r * 0.03, r * 0.022, "#c62b20")
    elif kind == "pizza":
        a.shadow(cx, cy + r * 0.1, r, r * 0.7, 0.55, r * 0.06)
        a.ball(cx, cy, r, r * 0.72, "#cf9145", 0.05)
        a.oval(cx, cy - r * 0.01, r * 0.86, r * 0.6, "#b93a22")
        bits(a, cx, cy, r * 0.8, r * 0.55, ["#f6dc9a", "#f2cf7e", "#fbeec4"], 70, r * 0.11, seed)
        for k in range(9):
            t = k * 2.4
            a.ball(cx + math.cos(t) * r * (0.2 + 0.06 * k), cy + math.sin(t) * r * (0.13 + 0.042 * k), r * 0.11, r * 0.08, "#a82a1c", 0.2)
        strips(a, cx, cy, r * 0.6, r * 0.4, ["#3f7a2c", "#5d963a"], 8, r * 0.07, seed)
    elif kind in ("kaffee", "milchkaffee", "tee", "kakao"):
        a.shadow(cx, cy + r * 0.45, r * 0.95, r * 0.3, 0.5, r * 0.08)
        a.oval(cx, cy + r * 0.42, r * 0.95, r * 0.36, "#dcd8cd")
        a.oval(cx, cy + r * 0.38, r * 0.93, r * 0.34, "#f6f3ea")
        a.arc(cx + r * 0.62, cy + r * 0.02, r * 0.24, -90, 100, "#e9e5da", r * 0.09)
        a.ball(cx, cy + r * 0.1, r * 0.6, r * 0.48, "#f2efe6", 0.1)
        a.oval(cx, cy - r * 0.16, r * 0.62, r * 0.24, "#ffffff")
        a.oval(cx, cy - r * 0.15, r * 0.56, r * 0.2, {"kaffee": "#3a1e0e", "milchkaffee": "#b98352", "tee": "#a8a03a", "kakao": "#5a3018"}[kind])
        if kind == "milchkaffee":
            for k in range(3):
                a.oval(cx, cy - r * (0.2 - 0.045 * k), r * (0.26 - 0.07 * k), r * 0.04, "#f4e6d0")
        else:
            a.arc(cx, cy - r * 0.05, r * 0.4, 215, 300, "#7c4a28", r * 0.025)
    elif kind in ("kuchen", "torte"):
        plate(a, cx, cy + r * 0.2, r * 0.9)
        lay = ["#e9c48a", "#f7efe0", "#e9c48a", "#f7efe0"] if kind == "kuchen" else ["#4a2614", "#f4e4cc", "#4a2614", "#6a3a1e"]
        for k, c in enumerate(lay):
            y = cy + r * (0.3 - 0.14 * k)
            a.poly([(cx - r * 0.55, y), (cx + r * 0.5, y + r * 0.12), (cx + r * 0.5, y - r * 0.03), (cx - r * 0.55, y - r * 0.15)], c)
        a.poly([(cx - r * 0.55, cy - r * 0.26), (cx + r * 0.5, cy - r * 0.14), (cx + r * 0.2, cy - r * 0.42)], light(lay[-1], 0.15))
        for k in range(3):
            a.ball(cx + r * (-0.1 + 0.18 * k), cy - r * 0.36 + r * 0.05 * k, r * 0.09, r * 0.09, "#b81f2d", 0.5)
    elif kind in ("croissant", "brezel", "broetchen", "brot"):
        a.shadow(cx, cy + r * 0.4, r * 0.9, r * 0.2, 0.55, r * 0.08)
        if kind == "croissant":
            for k in range(-4, 5):
                t = k / 4
                a.ball(cx + t * r * 0.75, cy + abs(t) ** 2 * r * 0.35, r * (0.34 - 0.2 * abs(t)), r * (0.36 - 0.18 * abs(t)), "#c9822f" if k % 2 else "#dd9a44", 0.25)
        elif kind == "brezel":
            p = [(cx + r * 0.75 * math.sin(t) * (1 - 0.25 * math.cos(2 * t)), cy - r * 0.5 * math.cos(t)) for t in [0.35 + k * 5.6 / 30 for k in range(31)]]
            for w, c in ((0.24, "#6e3512"), (0.18, "#99521e"), (0.06, "#c98443")):
                a.line([p[0]] and [(cx - r * 0.45, cy + r * 0.4)] + p + [(cx + r * 0.45, cy + r * 0.4)], c, r * w)
            bits(a, cx, cy + r * 0.3, r * 0.5, r * 0.12, ["#ffffff"], 16, r * 0.025, seed)
        elif kind == "broetchen":
            for dx, dy in ((-0.4, 0.05), (0.4, 0.05), (0, 0.28)):
                a.ball(cx + r * dx, cy + r * dy, r * 0.42, r * 0.3, "#d39a4e", 0.25)
                a.line([(cx + r * (dx - 0.2), cy + r * (dy - 0.06)), (cx + r * (dx + 0.2), cy + r * (dy - 0.1))], "#efd09a", r * 0.07)
        else:
            a.ball(cx, cy, r * 0.95, r * 0.5, "#9a5a24", 0.15)
            for k in range(4):
                a.line([(cx + r * (-0.6 + k * 0.35), cy + r * 0.05), (cx + r * (-0.4 + k * 0.35), cy - r * 0.35)], "#e7c998", r * 0.07)
    elif kind in ("dose", "glas", "flasche", "ayran", "koelsch"):
        a.shadow(cx, cy + r * 0.85, r * 0.45, r * 0.12, 0.6, r * 0.06)
        if kind == "koelsch":
            a.grad("#f2c23a", "#d99a1c", (cx - r * 0.22, cy - r * 0.6, cx + r * 0.22, cy + r * 0.85))
            a.rect(cx - r * 0.22, cy - r * 0.85, cx + r * 0.22, cy - r * 0.55, "#fdf9ec", r * 0.05)
            a.rect(cx - r * 0.15, cy - r * 0.5, cx - r * 0.1, cy + r * 0.75, "#fbe49a")
        elif kind == "dose":
            a.grad("#0a4a52", "#12907f", (cx - r * 0.34, cy - r * 0.7, cx, cy + r * 0.85), True)
            a.grad("#12907f", "#083a41", (cx, cy - r * 0.7, cx + r * 0.34, cy + r * 0.85), True)
            a.oval(cx, cy - r * 0.7, r * 0.34, r * 0.1, "#c9ccd0")
            a.text(cx, cy + r * 0.05, "Klüngel", "lobster", r * 0.4, "#ffe27a", "mm", r * 0.6)
        else:
            a.rect(cx - r * 0.28, cy - r * 0.7, cx + r * 0.28, cy + r * 0.85, "#f4f4ef" if kind == "ayran" else "#d8932a", r * 0.08)
            a.rect(cx - r * 0.28, cy - r * 0.75, cx + r * 0.28, cy - r * 0.6, "#2f7dbd", r * 0.03)
            a.text(cx, cy + r * 0.05, "Ayran" if kind == "ayran" else "Tee", "pacifico", r * 0.3, "#2f7dbd", "mm", r * 0.5)
