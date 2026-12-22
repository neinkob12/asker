"""Schilderbild der U-Bahn (Auftrag 62): Namen, Wegweiser, Pläne, Werbung auf einem Bild. Alles erfunden, keine Marke, kein Logo der
Verkehrsbetriebe; nur Straßennamen sind echt. Gibt je Schild die Ecken im Bild zurück.
"""
from __future__ import annotations

import math
import random
from io import BytesIO
from pathlib import Path

from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont

FONTS = Path(__file__).resolve().parent / "sign_fonts"
W, H = 2048, 3072
BLUE, WHITE, INK, OCKER, PETROL = (20, 48, 112), (238, 240, 242), (24, 26, 30), (226, 168, 40), (24, 92, 100)
_cache = {}


def font(name, size):
    if name not in _cache:
        f = TTFont(FONTS / f"{name}.woff2")
        f.flavor = None
        b = BytesIO()
        f.save(b)
        _cache[name] = b.getvalue()
    return ImageFont.truetype(BytesIO(_cache[name]), size)


class Atlas:
    def __init__(self):
        self.img = Image.new("RGB", (W, H), (60, 62, 66))
        self.x = self.y = self.row = 0
        self.at = {}

    def add(self, name, w, h, draw):
        if self.x + w > W:
            self.x, self.y, self.row = 0, self.y + self.row, 0
        assert self.y + h <= H, name
        tile = Image.new("RGB", (w, h), (0, 0, 0))
        draw(ImageDraw.Draw(tile), w, h, tile)
        self.img.paste(tile, (self.x, self.y))
        e = 1.0
        self.at[name] = [(self.x + e) / W, (self.y + e) / H, (self.x + w - e) / W, (self.y + h - e) / H]
        self.x += w
        self.row = max(self.row, h)

    def corners(self, name):
        """Ecken für `Kit.quad`: unten links, unten rechts, oben rechts, oben links."""
        u0, v0, u1, v1 = self.at[name]
        return [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]


def text(d, xy, s, f, fill, anchor="mm", spacing=6):
    d.multiline_text(xy, s, font=f, fill=fill, anchor=anchor, align="center", spacing=spacing)


def plate(s, bg=BLUE, fg=WHITE, size=0.62, name="sans"):
    def draw(d, w, h, _):
        d.rectangle((0, 0, w, h), fill=bg)
        f = font(name, int(h * size))
        while f.getlength(s) > w * 0.9:
            f = font(name, int(f.size * 0.94))
        text(d, (w / 2, h / 2), s, f, fg)
    return draw


def way(s, arrow, bg=(28, 30, 34)):
    """Wegweiser: Pfeil links, Text rechts daneben."""
    def draw(d, w, h, _):
        d.rectangle((0, 0, w, h), fill=bg)
        c, r = h / 2, h * 0.3
        a = {"hoch": -90, "links": 180, "rechts": 0, "runter": 90}[arrow]
        p = lambda t, k: (c + math.cos(math.radians(a + t)) * k, c + math.sin(math.radians(a + t)) * k)
        d.line([p(180, r), p(0, r)], fill=WHITE, width=int(h * 0.1))
        d.line([p(80, r * 0.85), p(0, r * 1.1), p(-80, r * 0.85)], fill=WHITE, width=int(h * 0.1), joint="curve")
        f = font("sans", int(h * 0.42))
        while f.getlength(s) > w - h * 1.3:
            f = font("sans", int(f.size * 0.94))
        text(d, (h * 1.05, h / 2), s, f, WHITE, "lm")
    return draw


def u_sign(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=BLUE)
    b = w * 0.13
    d.line([(w * 0.28, h * 0.18), (w * 0.28, h * 0.6)], fill=WHITE, width=int(b))
    d.line([(w * 0.72, h * 0.18), (w * 0.72, h * 0.6)], fill=WHITE, width=int(b))
    d.arc((w * 0.28 - b / 2, h * 0.36, w * 0.72 + b / 2, h * 0.86), 0, 180, fill=WHITE, width=int(b))


def net_plan(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(240, 240, 234))
    d.rectangle((0, 0, w, h * 0.1), fill=BLUE)
    text(d, (w / 2, h * 0.05), "Liniennetz", font("sans", int(h * 0.055)), WHITE)
    lines = [((196, 44, 40), [(0.12, 0.3), (0.35, 0.3), (0.55, 0.5), (0.55, 0.9)], ["Alter Hafen", "Hafenring", "Südtor", "Rheinpark"]),
             ((40, 120, 62), [(0.1, 0.75), (0.4, 0.75), (0.6, 0.55), (0.92, 0.55)], ["Ziegelei", "Volksgartenring", "", "Torwall"]),
             ((222, 150, 30), [(0.88, 0.2), (0.7, 0.36), (0.55, 0.5), (0.3, 0.92)], ["Brückenplatz", "Obermarkt", "", "Wiesental"])]
    for c, pts, names in lines:
        q = [(x * w, y * h) for x, y in pts]
        d.line(q, fill=c, width=int(w * 0.018), joint="curve")
        for (x, y), n in zip(q, names):
            d.ellipse((x - w * .014, y - w * .014, x + w * .014, y + w * .014), fill=WHITE, outline=INK, width=3)
            if n:
                right = x > w * 0.8
                text(d, (x + w * (0.03 if right else 0.02), y - h * 0.035), n, font("condensed", int(h * 0.036)), INK, "rm" if right else "lm")


def area_plan(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(228, 226, 214))
    rnd = random.Random(5)
    for k in range(70):
        x, y = rnd.random() * w, h * 0.12 + rnd.random() * h * 0.85
        d.rectangle((x, y, x + w * (0.04 + rnd.random() * 0.1), y + h * (0.03 + rnd.random() * 0.06)), fill=(206, 196, 180))
    for a, b, k in (((0.5, 0.1), (0.42, 1), 16), ((0, 0.62), (1, 0.42), 20), ((0.1, 0.1), (0.46, 0.56), 10), ((0.48, 0.55), (0.95, 0.95), 10)):
        d.line([(a[0] * w, a[1] * h), (b[0] * w, b[1] * h)], fill=(250, 250, 246), width=k)
    d.ellipse((w * .4, h * .46, w * .54, h * .6), fill=(250, 250, 246), outline=(180, 190, 150), width=8)
    d.ellipse((w * .45, h * .51, w * .49, h * .55), fill=(200, 40, 36))
    d.rectangle((0, 0, w, h * 0.1), fill=PETROL)
    text(d, (w / 2, h * 0.05), "Umgebung Südtor", font("sans", int(h * 0.055)), WHITE)


def ad(bg, title, sub, fg=WHITE, face="round", shape=None):
    def draw(d, w, h, _):
        d.rectangle((0, 0, w, h), fill=bg)
        if shape:
            shape(d, w, h)
        f = font(face, int(h * 0.2))
        while max(f.getlength(t) for t in title.split("\n")) > w * 0.88:
            f = font(face, int(f.size * 0.94))
        text(d, (w / 2, h * 0.32), title, f, fg)
        text(d, (w / 2, h * 0.87), sub, font("sans", int(h * 0.06)), fg)
    return draw


def bottle(d, w, h):
    for k in range(9):
        x = w * (0.06 + 0.11 * k)
        d.rounded_rectangle((x, h * 0.56, x + w * 0.05, h * 0.8), 8, fill=(70, 34, 12))
        d.rectangle((x + w * 0.015, h * 0.47, x + w * 0.035, h * 0.57), fill=(70, 34, 12))
        d.rectangle((x, h * 0.64, x + w * 0.05, h * 0.72), fill=(236, 226, 200))


def waves(d, w, h):
    for k in range(4):
        r = w * (0.05 + k * 0.045)
        d.arc((w * .5 - r, h * .76 - r, w * .5 + r, h * .76 + r), 200, 340, fill=(250, 206, 90), width=8)


def moon(d, w, h):
    d.ellipse((w * .68, h * .5, w * .86, h * .5 + w * .18), fill=(250, 240, 200))
    d.rounded_rectangle((w * .1, h * .62, w * .62, h * .76), 18, fill=(230, 232, 240))


def stage(d, w, h):
    for k in range(12):
        c = (150, 24, 34) if k % 2 else (110, 14, 24)
        d.rectangle((w * k / 12, 0, w * (k + 1) / 12, h), fill=c)
    d.polygon([(w * .5, h * .45), (w * .3, h * .8), (w * .7, h * .8)], fill=(214, 170, 110))
    d.rectangle((0, h * .8, w, h), fill=(40, 10, 14))


def slices(d, w, h):
    for k in range(5):
        x = w * (0.1 + 0.18 * k)
        d.polygon([(x, h * .56), (x + w * .13, h * .56), (x + w * .065, h * .8)], fill=(238, 184, 70))
        d.ellipse((x + w * .04, h * .59, x + w * .07, h * .59 + w * .03), fill=(190, 40, 30))


def screen(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(170, 26, 30))
    d.rectangle((w * .1, h * .06, w * .9, h * .13), fill=WHITE)
    text(d, (w / 2, h * .095), "FAHRKARTEN", font("sans", int(h * .045)), (170, 26, 30))
    d.rectangle((w * .14, h * .2, w * .86, h * .46), fill=(18, 60, 96))
    for k, s in enumerate(["Kurzstrecke  2,10", "Stadt  3,20", "Tag  7,90"]):
        text(d, (w * .5, h * (.25 + .075 * k)), s, font("sans", int(h * .036)), WHITE)
    d.rectangle((w * .14, h * .52, w * .5, h * .62), fill=(60, 62, 66))
    d.rectangle((w * .6, h * .52, w * .86, h * .57), fill=(20, 20, 22))
    d.rectangle((w * .2, h * .74, w * .8, h * .86), fill=(24, 24, 26))


def shelf(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(66, 44, 30))
    rnd = random.Random(9)
    cols = [(196, 40, 36), (232, 178, 40), (40, 110, 70), (36, 70, 140), (226, 226, 220), (120, 60, 130), (210, 110, 40)]
    for r in range(5):
        y = h * (r + 1) / 5
        x = 4
        while x < w - 20:
            bw, bh = rnd.randint(10, 34), rnd.randint(int(h * .07), int(h * .15))
            d.rectangle((x, y - bh - 6, x + bw, y - 6), fill=rnd.choice(cols))
            d.rectangle((x + 2, y - bh * .7 - 6, x + bw - 2, y - bh * .4 - 6), fill=(236, 232, 220))
            x += bw + rnd.randint(2, 6)
        d.rectangle((0, y - 6, w, y), fill=(120, 92, 66))


def wall_name(d, w, h, _):
    """Namensschild an der Röhre: rotes Feld, darunter weiße Zeilen mit den Ausgängen."""
    d.rectangle((0, 0, w, h), fill=(240, 240, 236))
    d.rectangle((0, 0, w, h * .56), fill=(196, 30, 32))
    text(d, (w * .05, h * .28), "Südtor", font("sans", int(h * .4)), WHITE, "lm")
    for y, s in ((.68, "Ausgang Bonner Straße"), (.87, "Ausgang Merowingerstraße")):
        text(d, (w * .13, h * y), s, font("condensed", int(h * .13)), INK, "lm")
        d.polygon([(w * .05, h * y), (w * .085, h * (y - .05)), (w * .085, h * (y + .05))], fill=INK)


def track_no(n):
    def draw(d, w, h, _):
        d.rectangle((0, 0, w, h), fill=(28, 30, 34))
        d.rectangle((w * .05, h * .04, w * .95, h * .96), fill=(240, 240, 236))
        text(d, (w / 2, h * .17), "Gleis", font("sans", int(h * .19)), INK)
        text(d, (w / 2, h * .6), str(n), font("sans", int(h * .62)), INK)
    return draw


def entrance(d, w, h, _):
    """Schild über dem Abgang: U, Name, Zeichen für Kamera und Rauchverbot."""
    d.rectangle((0, 0, w, h), fill=(236, 236, 232))
    m = h * .2
    s = h - 2 * m
    d.rectangle((m, m, m + s, m + s), fill=BLUE)
    b = int(s * .14)
    d.line([(m + s * .3, m + s * .18), (m + s * .3, m + s * .58)], fill=WHITE, width=b)
    d.line([(m + s * .7, m + s * .18), (m + s * .7, m + s * .58)], fill=WHITE, width=b)
    d.arc((m + s * .3 - b / 2, m + s * .34, m + s * .7 + b / 2, m + s * .84), 0, 180, fill=WHITE, width=b)
    text(d, (m * 1.6 + s, h / 2), "Südtor", font("sans", int(h * .42)), INK, "lm")
    x = w - m - s
    d.ellipse((x, m, x + s, m + s), fill=(200, 30, 34))
    d.ellipse((x + s * .13, m + s * .13, x + s * .87, m + s * .87), fill=(240, 240, 236))
    d.rectangle((x + s * .22, m + s * .47, x + s * .78, m + s * .56), fill=INK)
    d.line([(x + s * .2, m + s * .2), (x + s * .8, m + s * .8)], fill=(200, 30, 34), width=int(s * .11))
    x -= s * 1.2
    d.rectangle((x, m, x + s, m + s), fill=BLUE)
    d.rectangle((x + s * .2, m + s * .34, x + s * .64, m + s * .62), fill=WHITE)
    d.polygon([(x + s * .64, m + s * .48), (x + s * .84, m + s * .32), (x + s * .84, m + s * .64)], fill=WHITE)


def sos(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(238, 238, 232))
    d.rectangle((0, 0, w, h * .24), fill=(196, 30, 32))
    text(d, (w / 2, h * .12), "NOTRUF", font("sans", int(h * .12)), WHITE)
    text(d, (w / 2, h * .42), "SOS", font("sans", int(h * .2)), INK)
    d.ellipse((w * .36, h * .62, w * .64, h * .62 + w * .28), fill=(196, 30, 32))


def forbid(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(240, 206, 40))
    f = font("sans", int(h * .2))
    text(d, (w / 2, h / 2), "Betreten der Gleise\nverboten", f, INK)


def notice(d, w, h, _):
    d.rectangle((0, 0, w, h), fill=(244, 242, 232))
    text(d, (w / 2, h * .16), "Fahrgastinfo", font("sans", int(h * .09)), (180, 30, 30))
    text(d, (w / 2, h * .52), "Unregelmäßiger Zugverkehr\nwegen Bauarbeiten im Tunnel.\nBitte achten Sie auf\ndie Ansagen.", font("sans", int(h * .055)), INK, spacing=12)


def build(path):
    a = Atlas()
    a.add("name", 1024, 176, plate("Südtor"))
    a.add("weg_bonner", 1024, 128, way("Ausgang Bonner Straße", "hoch"))
    a.add("weg_mero", 1024, 128, way("Ausgang Merowingerstraße", "hoch"))
    a.add("weg_gleis", 1024, 128, way("Gleis 1 und 2", "runter"))
    a.add("weg_halle", 1024, 128, way("Ausgang · Kiosk", "hoch"))
    a.add("weg_lift", 512, 128, way("Aufzug", "hoch"))
    a.add("gleis1", 160, 200, track_no(1))
    a.add("gleis2", 160, 200, track_no(2))
    a.add("name_wand", 640, 240, wall_name)
    a.add("eingang", 768, 128, entrance)
    a.add("sos", 192, 256, sos)
    a.add("kiosk", 768, 128, plate("BÜDCHEN UNTEN", (190, 40, 34), (250, 236, 200), 0.7, "round"))
    a.add("u", 128, 128, u_sign)
    a.add("verbot", 512, 192, forbid)
    a.add("netz", 512, 512, net_plan)
    a.add("umgebung", 512, 512, area_plan)
    a.add("info", 384, 512, notice)
    a.add("automat", 256, 512, screen)
    a.add("regal", 512, 384, shelf)
    a.add("w_bier", 640, 400, ad((196, 128, 24), "Krähenpils", "Dunkel gebraut. Hell getrunken.", (60, 24, 6), "jugend", bottle))
    a.add("w_radio", 640, 400, ad((26, 34, 62), "Radio Südwind", "Nachts klingt die Stadt besser", (250, 206, 90), "condensed", waves))
    a.add("w_matratze", 640, 400, ad((60, 74, 128), "Matratzen Morgenrot", "Ausschlafen ab 99 Euro", WHITE, "round", moon))
    a.add("w_theater", 640, 400, ad((130, 20, 30), "Der letzte Zug", "Kellerbühne Süd · täglich 20 Uhr", (255, 236, 190), "serif", stage))
    a.add("w_pizza", 640, 400, ad((36, 104, 62), "Pizza Pronto Süd", "Stück 2,50 · bis 4 Uhr früh", WHITE, "brush", slices))
    a.img.save(path, optimize=True)
    return a


if __name__ == "__main__":
    build(Path("/tmp/schilder.png"))
