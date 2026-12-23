"""Sammelbild für den Innenraum von Bahn und Bus (Auftrag 65, docs/bahn.md „Innenraum“): Sitzstoffe, Aushänge, Linienplan, Werbung, Schilder,
Anzeigen im Pult. Alles hier gezeichnet und erfunden; die vier Halte heißen wie in echt, sonst keine echten Marken, Linien oder Personen.

Seite 0 und 1 sind kachelbare Stoffe (je 0,30 m), dahinter liegen die einzelnen Bilder. Benutzt von `transit_inside.py`.
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from shopkit import CELL, SURFACES, Sheet, fit_text, seed, srgb, tile_noise

STOPS = ["Schönhauser Straße", "Ubierring", "Chlodwigplatz", "Ulrepforte"]
PETROL, MESSING, CREME, ROT, NACHT = "#17474f", "#c99c45", "#efe8d6", "#b3262b", "#14262b"
SCHRIFT = "#1c2427"


class Bilder(Sheet):
    """Sammelbild mit zwei kachelbaren Seiten vorn; packt dichter als `Sheet` (freie Rechtecke statt Reihen)."""

    def pack(self):
        pad = 4
        self.pages = [Image.new("RGB", (CELL, CELL), (128, 128, 128)) for _ in range(self.fields)]
        free = [(p, 0, 0, CELL, CELL) for p in range(self.fields)]
        for name, im in sorted(self.items.items(), key=lambda kv: (-max(kv[1].size), -kv[1].width * kv[1].height, kv[0])):
            w, h = im.width + 2 * pad, im.height + 2 * pad
            fits = [f for f in free if f[3] >= w and f[4] >= h]
            if not fits:
                raise SystemExit(f"Sammelbild voll ({name}): mehr Felder in sheet()")
            page, x, y, fw, fh = min(fits, key=lambda f: (f[0], min(f[3] - w, f[4] - h), f[1:]))
            big = Image.new("RGB", (w, h))                        # Rand aus den Randpixeln, sonst laufen Nachbarn hinein
            big.paste(im.resize((w, h), Image.BILINEAR), (0, 0))
            big.paste(im, (pad, pad))
            self.pages[page].paste(big, (x, y))
            self.where[name] = (SURFACES + page, (x + pad) / CELL, (y + pad) / CELL, im.width / CELL, im.height / CELL)
            rest = []
            for q in free:                                        # die belegte Stelle aus allen freien Rechtecken schneiden
                qp, qx, qy, qw, qh = q
                if qp != page or qx >= x + w or qx + qw <= x or qy >= y + h or qy + qh <= y:
                    rest.append(q)
                    continue
                rest += [(qp, qx, qy, x - qx, qh)] * (x > qx) + [(qp, x + w, qy, qx + qw - x - w, qh)] * (qx + qw > x + w)
                rest += [(qp, qx, qy, qw, y - qy)] * (y > qy) + [(qp, qx, y + h, qw, qy + qh - y - h)] * (qy + qh > y + h)
            free = [a for a in rest if not any(a != b and a[0] == b[0] and a[1] >= b[1] and a[2] >= b[2] and a[1] + a[3] <= b[1] + b[3]
                                               and a[2] + a[4] <= b[2] + b[4] for b in rest)]
            free = sorted(set(free))
        self.pages = [Image.fromarray(stoff("a")), Image.fromarray(stoff("b"))] + self.pages
        self.where = {k: (v[0] + 2, *v[1:]) for k, v in self.where.items()}


def _rgb(c):
    return tuple(int(v * 255 + 0.5) for v in srgb(c))


def stoff(which):
    """Sitzstoff: grober Flor mit Bögen (wie Brücken), Strichen und Punkten. „a“ petrol, „b“ rostrot für die Vorrangplätze."""
    base, tones = {"a": ("#1a4a53", ["#2f7f86", "#c49a48", "#0f3038", "#d8d2c0"]),
                   "b": ("#7e2a28", ["#b4503f", "#d9a84e", "#531a1b", "#ead9bd"])}[which]
    rng = seed("stoff" + which)
    big = 2
    n = CELL * big
    im = Image.new("RGB", (n, n), _rgb(base))
    d = ImageDraw.Draw(im)

    def all_round(fn):
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                fn(ox, oy)

    k = 4                                                     # versetztes Raster, damit nichts klumpt
    step = n / k
    for j in range(k):
        for i in range(k):
            x = (i + 0.5 * (j % 2) + rng.uniform(0.25, 0.75)) * step
            y = (j + rng.uniform(0.3, 0.7)) * step
            a0 = float(rng.choice([0, 90, 180, 270])) + rng.uniform(-12, 12)
            r = step * rng.uniform(0.30, 0.42)
            w = int(step * 0.085)
            c1, c2 = _rgb(tones[0]), _rgb(tones[1 if (i + j) % 3 == 0 else 2])
            all_round(lambda ox, oy: d.arc((x + ox - r, y + oy - r, x + ox + r, y + oy + r), a0, a0 + 150, fill=c1, width=w))
            r2 = r * 0.66
            all_round(lambda ox, oy: d.arc((x + ox - r2, y + oy - r2, x + ox + r2, y + oy + r2), a0 + 8, a0 + 128, fill=c2, width=int(w * 0.7)))
            for _ in range(2):
                px, py, l, a = x + rng.uniform(-0.6, 0.6) * step, y + rng.uniform(0.35, 0.65) * step, step * rng.uniform(0.07, 0.16), rng.uniform(0, math.pi)
                c = _rgb(tones[int(rng.integers(0, 4))])
                all_round(lambda ox, oy: d.line((px + ox, py + oy, px + ox + math.cos(a) * l, py + oy + math.sin(a) * l), fill=c, width=int(w * 0.6)))
            px, py, q = x + rng.uniform(-0.5, 0.5) * step, y - rng.uniform(0.3, 0.5) * step, w * 0.42
            all_round(lambda ox, oy: d.ellipse((px + ox - q, py + oy - q, px + ox + q, py + oy + q), fill=_rgb(tones[3])))
    f = np.asarray(im.resize((CELL, CELL), Image.LANCZOS), float) / 255
    # Flor: Reihen von Schlingen, dazu unruhiger Faserton
    y, x = np.mgrid[0:CELL, 0:CELL] / CELL
    rows = 128
    loop = np.abs(np.sin(np.pi * (y * rows))) ** 0.6 * (0.72 + 0.28 * np.sin(2 * np.pi * (x * rows + 0.5 * (np.floor(y * rows) % 2))))
    f = f * (0.70 + 0.42 * loop)[..., None] * (1 + (tile_noise(CELL, 128, rng, 2) - 0.5) * 0.30)[..., None] * (1 + (tile_noise(CELL, 5, rng, 3) - 0.5) * 0.14)[..., None]
    return np.round(np.clip(f, 0, 1) * 255).astype(np.uint8)


# ------------------------------------------------------------------------------------------------ Aushänge
def linienplan(s):
    """Streifen über den Türen: eine Linie, vier Halte."""
    w, h = 1000, 112
    im, d = s.cell("linienplan", w, h, "#f4f3ee")
    d.rectangle((0, 0, 118, h), fill=_rgb(PETROL))
    for x, t in ((12, "15"), (62, "16")):
        d.rounded_rectangle((x, 20, x + 44, 62), 7, fill=_rgb(CREME))
        fit_text(d, (x + 5, 23, x + 39, 59), t, "sans", PETROL)
    fit_text(d, (8, 74, 110, 98), "Stadtbahn", "sans", CREME)
    y = 74
    d.line((180, y, 950, y), fill=_rgb(PETROL), width=12)
    for i, name in enumerate(STOPS):
        x = 190 + i * 250
        big = name == "Chlodwigplatz"
        r = 17 if big else 13
        d.ellipse((x - r, y - r, x + r, y + r), fill=_rgb("#ffffff"), outline=_rgb(PETROL), width=6)
        x0 = min(max(x - 90, 130), w - 186)
        fit_text(d, (x0, 14, x0 + 180, 48), name, "sans", SCHRIFT, 30)
        if big:                                               # Umstieg zum Bus
            d.rounded_rectangle((x + 26, y + 10, x + 78, y + 32), 5, fill=_rgb(MESSING))
            fit_text(d, (x + 28, y + 11, x + 76, y + 31), "Bus 31", "sans", "#ffffff")


def fahrplan(s):
    im, d = s.cell("fahrplan", 280, 400, "#f6f5f0")
    d.rectangle((0, 0, 280, 54), fill=_rgb(PETROL))
    fit_text(d, (14, 8, 200, 46), "Linien 15, 16", "sans", CREME)
    d.rectangle((222, 12, 264, 42), fill=_rgb(MESSING))
    fit_text(d, (14, 60, 266, 82), "Schönhauser Straße – Ubierring – Chlodwigplatz – Ulrepforte", "sans", SCHRIFT)
    rng = seed("fahrplan")
    for k in range(15):
        y = 92 + k * 18
        if k % 2:
            d.rectangle((10, y, 270, y + 17), fill=(228, 230, 226))
        fit_text(d, (14, y + 1, 36, y + 16), f"{5 + k}", "sans", PETROL)
        m = int(rng.integers(0, 6))
        step = 10 if 1 < k < 14 else 20
        fit_text(d, (46, y + 2, 46 + 34 * (60 // step), y + 15), "   ".join(f"{(m + q * step) % 60:02d}" for q in range(60 // step)), "condensed", SCHRIFT)
    d.rectangle((10, 370, 270, 372), fill=_rgb(MESSING))
    fit_text(d, (14, 376, 266, 392), "Gilt täglich. Änderungen möglich.", "sans", "#5a6466")


def preise(s):
    im, d = s.cell("preise", 280, 400, "#fbf7ea")
    d.rectangle((0, 0, 280, 62), fill=_rgb(MESSING))
    fit_text(d, (14, 10, 266, 52), "Fahrpreise", "sans", "#ffffff")
    for k, (a, b) in enumerate((("Kurzstrecke", "2,10"), ("Einzelfahrt", "3,20"), ("Kind", "1,60"), ("Tagesticket", "8,40"), ("Fahrrad", "2,40"))):
        y = 78 + k * 40
        fit_text(d, (14, y, 160, y + 28), a, "sans", SCHRIFT, 22)
        fit_text(d, (190, y, 266, y + 28), b + " €", "sans", PETROL, 24)
        d.line((14, y + 34, 266, y + 34), fill=(200, 196, 180), width=1)
    d.rounded_rectangle((14, 290, 266, 380), 8, fill=_rgb(ROT))
    fit_text(d, (26, 298, 254, 340), "Ohne Ticket?", "sans", "#ffffff")
    fit_text(d, (26, 342, 254, 372), "Das kostet 60 €.", "sans", "#ffffff")


def hinweis(s):
    im, d = s.cell("hinweis", 280, 400, "#f3f4f1")
    d.rectangle((0, 0, 280, 6), fill=_rgb(PETROL))
    fit_text(d, (16, 20, 264, 60), "Gemeinsam fahren", "sans", PETROL)
    for k, t in enumerate(("Erst aussteigen lassen.", "Rucksack absetzen.", "Musik nur für dich.", "Füße vom Polster.", "Plätze anbieten.")):
        y = 78 + k * 40
        d.ellipse((18, y + 6, 34, y + 22), fill=_rgb(MESSING))
        fit_text(d, (46, y, 264, y + 28), t, "sans", SCHRIFT, 20)
    d.rectangle((16, 290, 264, 292), fill=_rgb(PETROL))
    fit_text(d, (16, 300, 264, 326), "Etwas verloren?", "sans", SCHRIFT, 20)
    fit_text(d, (16, 328, 264, 352), "Fundbüro am Chlodwigplatz", "sans", PETROL, 20)
    fit_text(d, (16, 358, 264, 380), "Mo bis Fr, 9 bis 17 Uhr", "sans", "#5a6466", 16)


def konzert(s):
    im, d = s.cell("konzert", 280, 400, "#22333a")
    for k in range(9):
        r = 210 - k * 22
        d.ellipse((140 - r, 250 - r, 140 + r, 250 + r), outline=_rgb(MESSING if k % 2 else "#3f6a70"), width=9)
    d.rectangle((0, 262, 280, 400), fill=_rgb(ROT))
    fit_text(d, (16, 20, 264, 92), "Hafen-\nklänge", "sans", CREME)
    fit_text(d, (16, 276, 264, 318), "Blasmusik am Kai", "sans", CREME)
    fit_text(d, (16, 324, 264, 354), "jeden ersten Sonntag", "sans", "#f0c9a6")
    fit_text(d, (16, 362, 264, 386), "Alter Hafen · Eintritt frei", "sans", CREME)


def werbung(s):
    """Streifen in der Deckenrundung, je 0,9 m lang."""
    def neu(name, c):
        return s.cell(name, 720, 208, c)

    im, d = neu("ad_kluengel", "#c9452f")
    for k in range(26):
        x, y, r = 40 + (k * 97) % 660, 20 + (k * 61) % 170, 5 + k % 4 * 4
        d.ellipse((x - r, y - r, x + r, y + r), outline=(236, 150, 110), width=3)
    fit_text(d, (30, 20, 470, 130), "Klüngel", "script", CREME)
    fit_text(d, (36, 140, 470, 184), "Die Brause vom Rhein", "sans", "#ffe2b0")
    d.rounded_rectangle((560, 16, 640, 196), 16, fill=(250, 210, 120))
    d.rectangle((584, 2, 616, 22), fill=(240, 236, 220))
    d.rounded_rectangle((566, 80, 634, 146), 4, fill=_rgb(CREME))
    fit_text(d, (570, 92, 630, 134), "Klüngel", "script", "#c9452f")

    im, d = neu("ad_kaffee", "#e8dcc4")
    d.rectangle((0, 160, 720, 208), fill=_rgb("#5a3a26"))
    fit_text(d, (28, 26, 460, 90), "Rheinblick", "serif", "#5a3a26")
    fit_text(d, (28, 94, 460, 148), "Röstkaffee", "serif", "#8a5a34")
    fit_text(d, (28, 166, 460, 200), "Kleine Rösterei, großer Morgen.", "sans", CREME)
    d.rounded_rectangle((540, 70, 650, 160), 24, fill=(250, 248, 240))
    d.arc((630, 86, 684, 136), -90, 90, fill=(250, 248, 240), width=12)
    d.ellipse((548, 62, 642, 84), fill=_rgb("#3a2418"))
    for k in range(3):
        d.arc((560 + k * 26, 14, 580 + k * 26, 54), 90 + 180 * (k % 2), 270 + 180 * (k % 2), fill=(190, 170, 140), width=5)

    im, d = neu("ad_wasser", "#dcecee")
    for k in range(5):
        pts = [(x, 150 + k * 14 + 9 * math.sin(x / 38 + k)) for x in range(0, 721, 10)]
        d.line(pts, fill=_rgb(["#2f7f86", "#4b9aa0", "#7fbcc0", "#a9d3d5", "#c4e2e3"][k]), width=9)
    fit_text(d, (28, 22, 480, 96), "Siebenquell", "round", PETROL)
    fit_text(d, (30, 100, 480, 134), "Wasser. Mehr nicht.", "sans", "#2f7f86")
    d.polygon([(600, 20), (650, 100), (640, 128), (600, 142), (560, 128), (550, 100)], fill=_rgb("#4b9aa0"))
    d.arc((568, 66, 632, 130), 20, 110, fill=(230, 244, 245), width=7)

    im, d = neu("ad_kiosk", "#1d3f46")
    fit_text(d, (28, 20, 500, 100), "Südtor-Kiosk", "sans", MESSING)
    fit_text(d, (28, 108, 500, 146), "Kaffee, Brötchen, Tratsch.", "sans", CREME)
    fit_text(d, (28, 156, 500, 188), "Offen, bis der Letzte heimgeht.", "sans", "#9fc0c2")
    d.rectangle((560, 70, 690, 180), fill=_rgb(CREME))
    for k in range(5):
        d.rectangle((552 + k * 29, 40, 581 + k * 29, 76), fill=_rgb(ROT if k % 2 else "#ffffff"))
    d.rectangle((580, 96, 670, 146), fill=(250, 206, 120))
    d.rectangle((560, 146, 690, 154), fill=_rgb("#7a5a34"))


# ------------------------------------------------------------------------------------------------ Schilder, Geräte
def schilder(s):
    def rund(name, ring=ROT, quer=True):
        im, d = s.cell(name, 128, 128, "#f6f6f2")
        return im, d, (lambda: (d.ellipse((8, 8, 120, 120), outline=_rgb(ring), width=11), d.line((26, 26, 102, 102), fill=_rgb(ring), width=11) if quer else None))

    im, d, zu = rund("kein_rauch")
    d.rectangle((28, 62, 84, 74), fill=(30, 30, 30))
    d.rectangle((88, 62, 98, 74), fill=(200, 80, 40))
    d.arc((82, 36, 106, 58), 90, 300, fill=(90, 90, 90), width=4)
    zu()
    im, d, zu = rund("kein_essen")
    d.polygon([(42, 54), (74, 54), (68, 100), (48, 100)], fill=(30, 30, 30))
    d.line((62, 54, 74, 32), fill=(30, 30, 30), width=5)
    d.ellipse((78, 74, 104, 98), fill=(30, 30, 30))
    zu()
    im, d = s.cell("kamera", 128, 128, "#1f4f8c")
    d.rounded_rectangle((26, 46, 82, 82), 6, fill=(255, 255, 255))
    d.polygon([(84, 58), (106, 46), (106, 84), (84, 70)], fill=(255, 255, 255))
    d.rectangle((44, 82, 54, 104), fill=(255, 255, 255))
    im, d = s.cell("vorrang", 128, 128, "#1f4f8c")               # Platz bitte anbieten: sitzende Figur mit Stock
    d.ellipse((46, 14, 68, 36), fill=(255, 255, 255))
    d.line((56, 40, 56, 78, 86, 78, 90, 110), fill=(255, 255, 255), width=14, joint="curve")
    d.line((56, 52, 80, 60, 98, 60), fill=(255, 255, 255), width=8)
    d.line((102, 54, 102, 112), fill=(255, 255, 255), width=6)
    d.line((38, 44, 38, 92, 74, 92), fill=(255, 255, 255), width=6)
    im, d = s.cell("wagenplatz", 128, 128, "#1f4f8c")            # Kinderwagen
    d.pieslice((28, 24, 96, 92), 90, 360, fill=(255, 255, 255))
    d.ellipse((34, 92, 52, 110), fill=(255, 255, 255))
    d.ellipse((74, 92, 92, 110), fill=(255, 255, 255))
    d.line((94, 58, 114, 34), fill=(255, 255, 255), width=7)
    im, d = s.cell("hammer", 128, 160, "#f6f6f2")
    d.rectangle((0, 0, 128, 104), fill=_rgb("#0f7a46"))
    d.line((34, 86, 82, 34), fill=(255, 255, 255), width=10)
    d.line((66, 20, 100, 52), fill=(255, 255, 255), width=18)
    fit_text(d, (6, 108, 122, 132), "Scheibe im Notfall", "sans", SCHRIFT)
    fit_text(d, (6, 132, 122, 154), "einschlagen", "sans", SCHRIFT)
    im, d = s.cell("loescher", 128, 128, ROT)
    d.rounded_rectangle((44, 42, 78, 108), 10, fill=(255, 255, 255))
    d.rectangle((54, 30, 68, 42), fill=(255, 255, 255))
    d.line((66, 34, 92, 40, 96, 74), fill=(255, 255, 255), width=6)
    im, d = s.cell("nothahn", 160, 224, ROT)
    fit_text(d, (10, 10, 150, 50), "Nothahn", "sans", "#ffffff")
    d.rounded_rectangle((18, 60, 142, 176), 8, fill=_rgb("#8c1a1e"))
    fit_text(d, (10, 184, 150, 214), "Tür von Hand", "sans", "#ffffff")
    im, d = s.cell("notruf", 160, 320, "#d9dbd8")
    d.rectangle((0, 0, 160, 56), fill=_rgb(ROT))
    fit_text(d, (12, 8, 148, 48), "Notruf", "sans", "#ffffff")
    for j in range(5):                                         # Sprechgitter
        for i in range(7):
            d.ellipse((34 + i * 14, 74 + j * 13, 42 + i * 14, 82 + j * 13), fill=(40, 44, 46))
    fit_text(d, (12, 262, 148, 284), "Taste drücken,", "sans", SCHRIFT)
    fit_text(d, (12, 286, 148, 308), "dann sprechen", "sans", SCHRIFT)
    im, d = s.cell("halt", 96, 96, ROT)
    fit_text(d, (8, 24, 88, 72), "STOP", "sans", "#ffffff")
    im, d = s.cell("tuerhand", 128, 128, "#f6f6f2")               # Vorsicht, Tür schließt
    d.polygon([(64, 6), (122, 116), (6, 116)], fill=(248, 200, 40), outline=(20, 20, 20))
    d.line((64, 10, 118, 114, 10, 114, 64, 10), fill=(20, 20, 20), width=7)
    d.rectangle((34, 60, 56, 104), fill=(20, 20, 20))
    d.rectangle((72, 60, 94, 104), fill=(20, 20, 20))
    im, d = s.cell("nicht_sprechen", 512, 72, "#eceae2")
    fit_text(d, (16, 10, 496, 62), "Bitte während der Fahrt nicht mit dem Fahrpersonal sprechen", "sans", SCHRIFT)
    for name, text in (("nummer_bahn", "2417"), ("nummer_bus", "831")):
        im, d = s.cell(name, 160, 64, "#e9e8e2")
        fit_text(d, (12, 6, 148, 58), text, "sans", PETROL)
    im, d = s.cell("schild_plaetze", 256, 96, "#e9e8e2")
    fit_text(d, (10, 8, 246, 44), "56 Sitzplätze", "sans", SCHRIFT)
    fit_text(d, (10, 48, 246, 86), "96 Stehplätze", "sans", SCHRIFT)
    im, d = s.cell("schild_plaetze_bus", 256, 96, "#e9e8e2")
    fit_text(d, (10, 8, 246, 44), "19 Sitzplätze", "sans", SCHRIFT)
    fit_text(d, (10, 48, 246, 86), "61 Stehplätze", "sans", SCHRIFT)


def geraete(s):
    im, d = s.cell("entwerter", 160, 128, "#1d2b22")
    fit_text(d, (12, 12, 148, 52), "Ticket hier", "sans", "#b8f0a0")
    fit_text(d, (12, 56, 148, 90), "entwerten", "sans", "#b8f0a0")
    d.polygon([(64, 98), (96, 98), (80, 118)], fill=(184, 240, 160))
    im, d = s.cell("pult_tacho", 320, 200, "#0c1416")
    d.arc((60, 20, 260, 220), 160, 380, fill=(200, 220, 220), width=6)
    for k in range(9):
        a = math.radians(160 + k * 27.5)
        d.line((160 + math.cos(a) * 84, 120 + math.sin(a) * 84, 160 + math.cos(a) * 98, 120 + math.sin(a) * 98), fill=(220, 230, 230), width=4)
    d.line((160, 120, 92, 78), fill=(240, 120, 60), width=6)
    d.ellipse((150, 110, 170, 130), fill=(220, 230, 230))
    fit_text(d, (120, 138, 200, 178), "km/h", "sans", "#9fc4c4", 26)
    d.rectangle((10, 10, 44, 24), fill=(80, 200, 110))
    d.rectangle((10, 32, 44, 46), fill=(220, 170, 60))
    im, d = s.cell("pult_plan", 320, 200, "#10272c")
    d.rectangle((0, 0, 320, 34), fill=_rgb("#2f7f86"))
    fit_text(d, (10, 4, 200, 30), "Fahrplan", "sans", CREME)
    fit_text(d, (230, 4, 310, 30), "+1 min", "sans", "#b8f0a0")
    for k, t in enumerate(STOPS):
        y = 44 + k * 38
        d.ellipse((14, y + 8, 28, y + 22), fill=_rgb(MESSING if k == 1 else CREME))
        fit_text(d, (42, y, 240, y + 30), t, "sans", MESSING if k == 1 else CREME, 24)
        d.line((21, y + 24, 21, y + 44), fill=(140, 170, 170), width=3) if k < 3 else None
    im, d = s.cell("pult_tueren", 320, 200, "#0f1a1c")
    d.rounded_rectangle((20, 70, 300, 130), 12, outline=(190, 205, 205), width=5)
    for k in range(4):
        x = 48 + k * 64
        d.rectangle((x, 62, x + 34, 78), fill=(90, 210, 120))
        d.rectangle((x, 122, x + 34, 138), fill=(90, 210, 120))
    fit_text(d, (20, 14, 300, 46), "Türen zu", "sans", "#b8f0a0", 28)
    fit_text(d, (20, 156, 300, 186), "Bremse gelöst", "sans", "#9fc4c4", 22)
    im, d = s.cell("pult_bus", 512, 160, "#0d1315")                # Rundinstrumente des Busses
    for cx, v in ((90, 200), (256, 235), (422, 180)):
        d.ellipse((cx - 68, 12, cx + 68, 148), fill=(18, 24, 26), outline=(120, 130, 132), width=4)
        for k in range(11):
            a = math.radians(140 + k * 26)
            d.line((cx + math.cos(a) * 50, 80 + math.sin(a) * 50, cx + math.cos(a) * 60, 80 + math.sin(a) * 60), fill=(225, 230, 226), width=3)
        a = math.radians(v)
        d.line((cx, 80, cx + math.cos(a) * 48, 80 + math.sin(a) * 48), fill=(235, 110, 50), width=5)
        d.ellipse((cx - 8, 72, cx + 8, 88), fill=(60, 66, 68))
    im, d = s.cell("pult_tasten", 384, 192, "#3a3f43")              # Tastenfeld
    rng = seed("tasten")
    col = ["#d8d8d2", "#d8d8d2", "#d8d8d2", "#2f8f55", "#c8302c", "#d9a53a", "#3f74b0"]
    for j in range(4):
        for i in range(8):
            x, y = 14 + i * 46, 12 + j * 44
            c = _rgb(col[int(rng.integers(0, len(col)))])
            d.rounded_rectangle((x, y + 3, x + 34, y + 33), 5, fill=(18, 20, 22))
            d.rounded_rectangle((x + 1, y, x + 33, y + 28), 5, fill=c)
            d.rounded_rectangle((x + 5, y + 4, x + 29, y + 12), 3, fill=tuple(min(255, v + 24) for v in c))
    im, d = s.cell("kasse", 256, 160, "#10272c")
    fit_text(d, (12, 10, 244, 44), "Einzelfahrt", "sans", CREME)
    fit_text(d, (12, 50, 244, 110), "3,20 €", "sans", MESSING)
    for k in range(4):
        d.rounded_rectangle((12 + k * 60, 120, 62 + k * 60, 150), 5, fill=_rgb("#2f7f86"))
    im, d = s.cell("gitter", 128, 128, "#8f9496")                   # Lautsprecher
    for j in range(13):
        for i in range(13):
            x, y = 10 + i * 9 + (j % 2) * 4.5, 10 + j * 9
            if (x - 64) ** 2 + (y - 64) ** 2 < 56 ** 2:
                d.ellipse((x - 2.8, y - 2.8, x + 2.8, y + 2.8), fill=(26, 28, 30))
    im, d = s.cell("lochblech", 512, 64, "#a4a8a9")                 # Heizleiste
    for i in range(36):
        d.rounded_rectangle((6 + i * 14, 12, 13 + i * 14, 52), 3, fill=(30, 32, 34))
        d.line((14 + i * 14, 14, 14 + i * 14, 50), fill=(196, 199, 199), width=1)


def riffel(s):
    """Riffelblech der Gelenkplatte: schräge Stege, hell oben und dunkel unten."""
    n = 384
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    st = 32
    for j in range(-1, n // st + 1):
        for i in range(-1, n // st + 1):
            cx, cy, a = i * st + st / 2, j * st + st / 2, 45 if (i + j) % 2 else -45
            r = math.radians(a)
            dx, dy = math.cos(r) * 12, math.sin(r) * 12
            d.line((cx - dx, cy - dy, cx + dx, cy + dy), fill=255, width=7)
    h = np.asarray(im.filter(ImageFilter.GaussianBlur(1.6)), float) / 255
    g = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * 0.9 + (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * 0.5
    f = 0.56 + 0.10 * h - 0.55 * g + (tile_noise(n, 60, seed("riffel"), 3) - 0.5) * 0.10
    s.put("riffel", Image.fromarray(np.round(np.clip(f, 0, 1)[..., None] * np.array([250, 253, 255])).clip(0, 255).astype(np.uint8)))


def sheet():
    s = Bilder(2)
    for fn in (linienplan, fahrplan, preise, hinweis, konzert, werbung, schilder, geraete, riffel):
        fn(s)
    for name, im in s.items.items():                          # groß gezeichnet, kleiner abgelegt
        k = 0.8 if name.startswith("ad_") else (0.75 if name.startswith("pult_") else 1.0)
        if k < 1.0:
            s.items[name] = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    return s


STOFF_A, STOFF_B = SURFACES, SURFACES + 1


if __name__ == "__main__":
    import sys
    b = sheet()
    b.pack()
    for i, p in enumerate(b.pages):
        p.save(f"{sys.argv[1]}/seite{i}.png")
