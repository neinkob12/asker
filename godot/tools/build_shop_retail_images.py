#!/usr/bin/env python3
"""Der Bilderbogen „Handel“ für die Läden (Auftrag 64): Buchrücken, Einbände, Packungen, Plakate, Bildschirme, Tafeln, Aushänge, Uhren.

Gemalt wird hier, gepackt in shopretail_kit.py (`RetailSheet`), aufgerufen von build_shop_retail.py.


Alle Marken, Titel, Autoren, Preise und Zeichen sind erfunden; es gibt keine Logos und keine echten Personen.
"""
from __future__ import annotations

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image  # noqa: E402

from shop_art import Art, dark, flower, food, head, landscape, light, mix  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "shops")
SIZE = 4096
PAD = 4
ITEMS = {}


SCALE = {"plakat": 0.82, "frisur": 0.82, "bild": 0.85, "sehtafel": 0.9, "zettel": 0.85, "care": 0.82, "box": 0.82, "cover": 0.88, "mag": 0.88, "zeiten": 0.85}


def put(name, art):
    im = art.im if isinstance(art, Art) else art
    f = SCALE.get(name.rstrip("0123456789"), 0.93 if isinstance(art, Art) else 1.0) * (0.5 if isinstance(art, Art) else 1.0)
    ITEMS[name] = im.resize((round(im.width * f), round(im.height * f)), Image.LANCZOS) if f != 1.0 else im


# ------------------------------------------------------------------------------------------------ Bücher

TITLES = [("Der letzte Zug nach Deutz", "M. Harff"), ("Südwind", "Ada Quell"), ("Das Haus am Bach", "T. Lohmar"), ("Nebel über Nippes", "R. Vell"), ("Rote Tinte", "J. Osk"),
          ("Kleine Geschichte des Regens", "P. Anders"), ("Mord am Rheinufer", "K. Selbach"), ("Die Uhrmacherin", "L. Brand"), ("Hundert Tage Meer", "S. Oller"), ("Nachtschicht", "D. Kurz"),
          ("Tante Gretes Garten", "H. Blum"), ("Der stille Kellner", "V. Moos"), ("Glaswasser", "I. Reeb"), ("Vierzehn Stufen", "O. Daan"), ("Kochen ohne Eile", "Fine Pütz"), ("Brot", "E. Mahl"),
          ("Vögel der Stadt", "N. Specht"), ("Alles über Brücken", "G. Bogen"), ("Der Kartenzeichner", "W. Lind"), ("Winterkinder", "A. Thal"), ("Schwarzes Salz", "F. Grau"), ("Die Farbe Blau", "C. Ries"),
          ("Lob der Pause", "B. Still"), ("Am Ende der Allee", "U. Kerpen"), ("Zwölf Monde", "Y. Asel"), ("Das leise Radio", "R. Funk"), ("Fremde im Hof", "M. Eck"), ("Papierflieger", "J. Weiss"),
          ("Wer klopft da?", "S. Dorn"), ("Tiefe Wasser", "L. Aal"), ("Unter Platanen", "T. Schatt"), ("Der Zirkus bleibt", "P. Manege")]
CLOTH = ["#7a2020", "#1f3a5c", "#2f5a3c", "#c9a24a", "#e8dcc2", "#26262a", "#8a4a2a", "#4a2e52", "#b5512c", "#dfe3e0", "#5c7a86", "#a8233a", "#2b4a4a", "#d8842c", "#6a6a40", "#f0e9da",
         "#345e8c", "#7c8c5a", "#c26a6a", "#3a3a48"]
FACES = ["serif", "bebas", "abril", "sb", "crimson", "right", "anton", "deco", "slab", "serifi"]


def spines():
    """64 Buchrücken, 52 x 384: Titel längs, Verlagszeichen als einfache Form, abgestoßene Köpfe, bei Taschenbüchern Leseknicke."""
    for i in range(64):
        r = random.Random(900 + i)
        w = r.choice([36, 40, 44, 48, 52, 56])
        c = CLOTH[i % len(CLOTH)] if r.random() < 0.8 else r.choice(CLOTH)
        fg = "#f3ead6" if sum(mix(c, c, 0)) < 380 else r.choice(["#22201e", "#7a1f1f", "#1f3a5c"])
        a = Art(384, w, c, i)
        title, author = TITLES[i % len(TITLES)]
        f = FACES[(i * 3 + i // 10) % len(FACES)]
        style = i % 5
        if style == 0:
            for x in (22, 26, 300, 304):
                a.rect(x, 0, x + 1.6, w, mix(fg, "#c9a24a", 0.6))
        elif style == 1:
            b = r.choice(CLOTH)
            a.rect(0, 0, 60, w, b)
            a.rect(320, 0, 384, w, b)
        elif style == 2:
            a.rect(70, 0, 290, w, light(c, 0.75) if fg == "#f3ead6" else dark(c, 0.7))
            fg = "#26221e" if fg == "#f3ead6" else "#f3ead6"
        elif style == 3:
            a.grad(c, r.choice(CLOTH), None, True)
        a.text(80, w * 0.5, title.upper() if f in ("bebas", "anton", "deco") else title, f, w * (0.62 if f in ("bebas", "anton") else 0.5), fg, "lm", 165)
        a.text(255, w * 0.5, author, "m", w * 0.36, fg, "lm", 55)
        cx = 350
        [lambda: a.oval(cx, w / 2, w * 0.2, w * 0.2, None, fg, 1.5), lambda: a.poly([(cx - w * 0.2, w * 0.7), (cx, w * 0.28), (cx + w * 0.2, w * 0.7)], fg),
         lambda: a.rect(cx - w * 0.16, w * 0.32, cx + w * 0.16, w * 0.68, None, 0, fg, 1.5)][i % 3]()
        if r.random() < 0.5:                                                        # Leseknicke
            for _ in range(r.randint(1, 4)):
                y = w * r.uniform(0.15, 0.85)
                a.line([(0, y), (384, y + r.uniform(-1, 1))], light(c, 0.35), 0.6)
        for x0, s in ((0, 1), (384, -1)):                                            # abgestoßene Enden
            for _ in range(14):
                y = r.random() * w
                a.poly([(x0, y - r.uniform(1, 3)), (x0 + s * r.uniform(1, 7), y), (x0, y + r.uniform(1, 3))], light(c, 0.45))
        a.age(0.18)
        put("spine%02d" % i, a.out().rotate(-90, expand=True))                      # Kopf oben, liest sich von oben nach unten


def seiten():
    """Schnitt eines Buchblocks: feine, ungleiche Linien längs."""
    r = random.Random(77)
    a = Art(256, 96, "#e9dcbd", 3)
    y = 0.0
    while y < 96:
        a.rect(0, y, 256, y + r.uniform(0.5, 1.4), mix("#e9dcbd", r.choice(["#b39c6c", "#cdbb90", "#fbf4e0", "#9a8458"]), r.uniform(0.3, 0.8)))
        y += r.uniform(1.4, 3.2)
    put("seiten", a)


def covers():
    for i in range(28):
        r = random.Random(3000 + i)
        title, author = TITLES[(i * 5 + 3) % len(TITLES)]
        c = CLOTH[(i * 7 + 2) % len(CLOTH)]
        f = FACES[(i * 7) % len(FACES)]
        a = Art(240, 352, c, i)
        fg = "#f7efdd" if sum(mix(c, c, 0)) < 380 else "#201d1b"
        k = i % 7
        if k == 0:
            landscape(a, (0, 0, 240, 352), ["nacht", "rhein", "wald", "berge"][i // 7], i)
            fg = "#ffffff"
        elif k == 1:
            landscape(a, (24, 120, 216, 300), ["meer", "stadt", "feld", "wueste"][i // 7], i)
        elif k == 2:
            for j in range(7):
                a.oval(120, 230, 100 - j * 14, 100 - j * 14, [light(c, 0.25), dark(c, 0.25)][j % 2])
        elif k == 3:
            for j in range(9):
                a.poly([(r.uniform(0, 240), r.uniform(130, 352)) for _ in range(3)], mix(c, r.choice(CLOTH), 0.6))
        elif k == 4:
            head(a, 120, 215, 130, "#d9a27a", dark(c, 0.6), ["lang", "fade", "bob", "bart"][i // 7], dark(c, 0.4), i)
        elif k == 5:
            for j in range(9):
                flower(a, 30 + r.random() * 180, 160 + r.random() * 160, r.uniform(16, 34), r.choice(["#d9576a", "#f0c25a", "#f2efe6", "#9a6ac0"]))
        else:
            a.poly([(0, 352), (0, 220), (90, 170), (150, 240), (240, 180), (240, 352)], dark(c, 0.35))
            a.oval(170, 150, 26, 26, "#e9c25a")
        if k == 0:
            a.soft(lambda d: d.rectangle([0, 0, 480, 270], fill=255), 30, 0.45)("#000000")
        y = a.para(18, 26, title.upper() if f in ("bebas", "anton", "deco") else title, f, 38, fg, 204, 1.05)
        a.text(18, max(y + 8, 96) if k != 1 else 326, author, "sb", 17, fg, "lt")
        if i % 6 == 0:
            a.oval(196, 306, 30, 30, "#c62828")
            a.text(196, 300, "NEU", "b", 19, "#ffffff", "mm")
            a.text(196, 316, "9,90", "b", 14, "#ffffff", "mm")
        a.line([(9, 0), (9, 352)], dark(c, 0.3), 1)
        put("cover%02d" % i, a.age(0.12, folds=1 if r.random() < 0.4 else 0))


MAGS = [("RADWEG", "#d43a2a", "Zehn Touren am Fluss"), ("Küche&Topf", "#e8a020", "Suppen für kalte Tage"), ("STIL", "#111111", "Mäntel, die bleiben"), ("Gleis 7", "#2a5a8a", "Nachtzüge kehren zurück"),
        ("Laube", "#3f7a3a", "Tomaten auf dem Balkon"), ("KLANG", "#6a2a7a", "Platten vom Trödel"), ("Technikheft", "#0f7a8a", "Alte Radios retten"), ("Kiezblatt", "#c22a4a", "Wer kennt die Taube?"),
        ("Fernweh", "#e06a20", "Drei Tage Porto"), ("Rätselfuchs", "#f0c020", "100 Gitter für zwischendurch")]


def papers():
    for i, (name, c, line) in enumerate(MAGS):
        a = Art(248, 332, "#ffffff", i)
        if i % 3 == 0:
            landscape(a, (0, 0, 248, 332), ["rhein", "berge", "meer", "feld"][i // 3], i + 40)
        elif i % 3 == 1 and i != 1:
            a.grad(light(c, 0.5), c)
            head(a, 124, 180, 150, ["#e8b893", "#a86f4a"][i % 2], "#2a1c14", ["wellen", "fade", "bob"][i // 3 % 3], dark(c, 0.5), i)
        else:
            a.grad(light(c, 0.7), light(c, 0.2))
            if i == 1:
                food(a, "suppe", 124, 200, 90, 3)
            else:
                head(a, 124, 190, 150, "#e8b893", "#7a4a22", "lang", dark(c, 0.3), i)
        a.text(124, 32, name, ["anton", "lobster", "abril", "right"][i % 4], 62, "#ffffff" if i % 3 == 0 else c, "mm", 226)
        a.rect(0, 268, 248, 332, c)
        a.para(12, 276, line, "sb", 21, "#ffffff", 180, 1.05)
        a.rect(196, 280, 238, 322, "#ffffff")
        for x in range(14):
            a.rect(200 + x * 2.6, 284, 200 + x * 2.6 + (1.6 if (x * 7) % 3 else 0.8), 316, "#111111")
        put("mag%d" % i, a.age(0.1, folds=1))
    heads = [("Südstadt-Anzeiger", "Bahn hält wieder am Platz", "Nach acht Monaten rollen die Wagen"), ("Rheinblick", "Streit um das Büdchen", "Anwohner sammeln Stimmen"), ("Frühausgabe", "Regen, und dann noch mehr Regen", "Der Sommer kommt vielleicht")]
    for i, (n, h, u) in enumerate(heads):
        a = Art(300, 400, "#ece6d6", 70 + i)
        a.text(150, 26, n, ["serif", "abril", "crimson"][i], 40, "#1a1a1a", "mm", 280)
        a.line([(12, 48), (288, 48)], "#1a1a1a", 1.4)
        a.greek(12, 52, 120, 56, "#555555", 3)
        y = a.para(12, 64, h, "serif", 34, "#141414", 276, 1.0)
        a.text(12, y + 2, u, "m", 14, "#444444", "lt")
        landscape(a, (12, y + 26, 190, y + 140), ["stadt", "rhein", "feld"][i], i)
        a.greek(200, y + 26, 288, 390, "#6a665e", 3.4)
        a.greek(12, y + 150, 98, 390, "#6a665e", 3.4)
        a.greek(106, y + 150, 190, 390, "#6a665e", 3.4)
        put("news%d" % i, a.age(0.35, folds=2))
    a = Art(180, 330, "#2a5a8a", 5)                                                 # Stadtplan
    a.text(90, 36, "Köln", "slab", 52, "#ffffff", "mm")
    a.text(90, 70, "Stadtplan 1:20.000", "sb", 18, "#ffe28a", "mm")
    streetmap(a, (14, 92, 166, 300), 4)
    put("plan", a.age(0.15, folds=2))


def streetmap(a, box, seed):
    r = random.Random(seed)
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    m = Art(int(w), int(h), "#efe8d6", seed)
    for _ in range(7):
        m.poly([(r.random() * w, r.random() * h) for _ in range(4)], "#cfe0b4")
    pts = [(w * (0.72 + 0.12 * math.sin(k / 3)), h * k / 14) for k in range(-1, 17)]
    m.line(pts, "#8fbfe0", w * 0.13)
    for k in range(26):
        t = r.random() * 3.14
        cx, cy = r.random() * w, r.random() * h
        n = r.uniform(0.2, 0.9) * w
        m.line([(cx - math.cos(t) * n, cy - math.sin(t) * n), (cx, cy), (cx + math.cos(t + 0.2) * n, cy + math.sin(t + 0.2) * n)], "#ffffff", r.choice([1.5, 2, 3]))
    for k in (0.5, 0.33):
        m.arc(w * 0.72, h * 0.45, w * k, 95, 265, "#f0b840", 3.5)
    m.line([(0, h * 0.2), (w * 0.5, h * 0.5), (w, h * 0.55)], "#d8553a", 3)
    a.im.paste(m.im, (int(x0 * 2), int(y0 * 2)))


# ------------------------------------------------------------------------------------------------ Packungen

PHARMA = [("Kopfklar", "400 mg", "Schmerztabletten", "#c62f3a"), ("Hustelfix", "Saft", "bei Husten", "#2a8a4a"), ("Fiebolin", "500", "Fieber und Schmerz", "#e07a1a"), ("Näschenfrei", "Spray", "freie Nase", "#2a6ab0"),
          ("Wadenruh", "300", "Magnesium", "#7a3a9a"), ("Vitasprudel", "C + Zink", "Brausetabletten", "#f0a010"), ("Pflastrix", "20 Strips", "elastisch, hautfreundlich", "#d9a27a"), ("Verbandin", "steril", "Verbandpäckchen", "#1f6a8a"),
          ("Kompressella", "10 x 10 cm", "Kompressen", "#3a9aa8"), ("Pollenruh", "akut", "Heuschnupfen", "#5aa02a"), ("Schlafgut", "Kräuter", "zur Nacht", "#2f2f6a"), ("Knieweich", "Gel 100 g", "Gelenke und Rücken", "#b01f5a"),
          ("Bauchwohl", "20", "Magen", "#1f7a6a"), ("Augentrost", "Tropfen", "trockene Augen", "#4a90c0"), ("Lippenwohl", "Creme", "Lippenherpes", "#c04a6a"), ("Erkältin", "Tee", "wohltuend", "#8a6a2a")]


def packs():
    """Arzneischachteln 300 x 140 und Tiegel-, Flaschen- und Kartonetiketten."""
    for i, (n, s, u, c) in enumerate(PHARMA):
        a = Art(300, 140, "#f8f8f5", i)
        k = i % 4
        if k == 0:
            a.poly([(0, 0), (120, 0), (70, 140), (0, 140)], c)
            a.poly([(126, 0), (136, 0), (86, 140), (76, 140)], light(c, 0.5))
        elif k == 1:
            a.grad(light(c, 0.75), "#ffffff", None, True)
            a.rect(0, 100, 300, 140, c)
        elif k == 2:
            a.rect(0, 0, 300, 44, c)
            a.oval(250, 92, 34, 34, light(c, 0.6))
            a.oval(250, 92, 20, 20, c)
        else:
            a.grad(c, dark(c, 0.25), (0, 0, 300, 140))
            a.oval(40, 70, 90, 90, light(c, 0.14))
        x = {0: 134, 1: 16, 2: 16, 3: 92}[k]
        ty = {0: 48, 1: 40, 2: 74, 3: 52}[k]
        fg = "#ffffff" if k == 3 else dark(c, 0.35)
        a.text(x, ty, n, "b", 46, fg, "lm", 280 - x)
        a.text(x, ty + 32, s, "sb", 22, fg if k != 1 else dark(c, 0.2), "lm")
        a.text(x, 122, u, "m", 17, "#ffffff" if k in (1, 3) else "#4a4a4a", "lm", 290 - x)
        a.greek(238, 10 if k != 2 else 16, 290, 30, "#aab0b4" if k in (0, 1) else light(c, 0.55), 3)
        put("med%02d" % i, a.age(0.05))
    care = [("Seidenglanz", "Shampoo", "#7ac0d8"), ("Bergkräuter", "Duschbad", "#4a9a5a"), ("Mandelmilch", "Lotion", "#e8c8a8"), ("Klarwasser", "Spülmittel", "#58b0e0"), ("Zitronia", "Reiniger", "#f0d030"), ("Sauberfein", "Waschmittel", "#2a5ab0"),
            ("Rosenholz", "Seife", "#d87a90"), ("Frische Brise", "Deo", "#3a4a6a"), ("Kinderschaum", "Bad", "#f08a50"), ("Meersalz", "Peeling", "#5ab8b0"), ("Haarwerk", "Wachs", "#26262a"), ("Bartgold", "Öl", "#6a4420"),
            ("Vitaprall", "Tabletten", "#f07a20"), ("Zahnweiß", "Zahncreme", "#e04040"), ("Buntkraft", "Waschmittel", "#b02a8a"), ("Müsli Max", "Riegel", "#a8742a")]
    for i, (n, s, c) in enumerate(care):
        a = Art(200, 260, light(c, 0.12), i)
        k = i % 4
        fg = "#ffffff" if sum(mix(c, c, 0)) < 470 else dark(c, 0.65)
        if k == 0:
            a.grad(light(c, 0.55), c)
            for j in range(6):
                a.oval(30 + j * 30, 220 - (j % 3) * 22, 9 + j % 3 * 6, 9 + j % 3 * 6, light(c, 0.65))
        elif k == 1:
            a.rect(0, 0, 200, 260, "#fbf8ef")
            a.rect(0, 70, 200, 170, c)
            for j in range(5):
                a.poly([(30 + j * 34, 60), (44 + j * 34, 22), (58 + j * 34, 60)], light(c, 0.3))
        elif k == 2:
            a.grad(c, dark(c, 0.2))
            flower(a, 100, 200, 44, light(c, 0.55))
        else:
            a.rect(0, 0, 200, 260, c)
            a.oval(100, 205, 70, 70, light(c, 0.35))
            a.oval(100, 205, 46, 46, light(c, 0.7))
        a.text(100, 108, n, ["lobster", "right", "serif", "anton"][k], 42, fg, "mm", 180)
        a.text(100, 144, s.upper(), "sb", 20, fg, "mm")
        a.greek(60, 164, 140, 176, mix(fg, c, 0.4), 3)
        put("care%02d" % i, a.age(0.06))
    boxes = [("Ladekabel", "2 m, schnell", "#1f2a34", "#38c0d8"), ("Ohrwurm", "Kopfhörer", "#f2f2ef", "#e0482f"), ("Kraftpaket", "10.000 mAh", "#20262c", "#8fd04a"), ("Leuchtkäfer", "LED-Lampe", "#f0c020", "#1a1a1a"), ("Hülle Nr. 5", "stoßfest", "#e8e8ea", "#7a4ac0"),
             ("Klingeling", "Fahrradklingel", "#d8402a", "#ffffff"), ("Nachtlicht", "Set vorn und hinten", "#1a2a4a", "#f0d050"), ("Dickes Ding", "Bügelschloss", "#2a2a2c", "#f08a20"), ("Flicken", "Flickzeug", "#3a7a3a", "#f4efdc"), ("Glühwürmchen", "Birne 8 W", "#ffffff", "#f0a020"),
             ("Speicher 64", "Karte", "#0f5a7a", "#ffffff"), ("Rahmen A4", "Buche", "#e6d3ae", "#5a3a1a")]
    for i, (n, s, c, k2) in enumerate(boxes):
        a = Art(220, 280, c, i)
        a.rect(0, 0, 220, 84, k2 if i % 2 else light(c, 0.12))
        a.text(110, 34, n, ["b", "right", "anton"][i % 3], 40, c if i % 2 else k2, "mm", 200)
        a.text(110, 66, s, "sb", 18, c if i % 2 else light(k2, 0.2), "mm", 200)
        icon(a, ["kabel", "kopfhoerer", "akku", "lampe", "handy", "klingel", "licht", "schloss", "flick", "birne", "karte", "rahmen"][i], 110, 180, 62, k2, c)
        put("box%02d" % i, a.age(0.05))


def icon(a, k, cx, cy, r, c, bg):
    d = dark(c, 0.3)
    if k == "kabel":
        a.arc(cx, cy, r * 0.7, 20, 340, c, 6)
        a.arc(cx, cy, r * 0.5, 0, 360, c, 6)
        a.rect(cx + r * 0.55, cy - r * 0.6, cx + r * 0.85, cy - r * 0.15, d, 3)
    elif k == "kopfhoerer":
        a.arc(cx, cy, r * 0.75, 180, 360, c, 9)
        for s in (-1, 1):
            a.rect(cx + s * r * 0.75 - 11, cy - 6, cx + s * r * 0.75 + 11, cy + r * 0.7, d, 8)
    elif k == "akku":
        a.rect(cx - r * 0.45, cy - r * 0.8, cx + r * 0.45, cy + r * 0.8, d, 10)
        a.poly([(cx + 6, cy - 30), (cx - 18, cy + 6), (cx - 2, cy + 6), (cx - 8, cy + 32), (cx + 18, cy - 6), (cx + 2, cy - 6)], light(c, 0.4))
    elif k in ("lampe", "licht"):
        a.poly([(cx - r * 0.2, cy - 12), (cx + r, cy - r * 0.6), (cx + r, cy + r * 0.6), (cx - r * 0.2, cy + 12)], mix(c, bg, 0.65))
        a.rect(cx - r * 0.95, cy - 13, cx - r * 0.2, cy + 13, d, 5)
        a.rect(cx - r * 0.3, cy - 20, cx, cy + 20, c, 4)
    elif k == "handy":
        a.rect(cx - 30, cy - 58, cx + 30, cy + 58, c, 10)
        a.rect(cx - 24, cy - 50, cx + 24, cy + 48, light(c, 0.3), 5)
        a.oval(cx + 8, cy - 38, 7, 7, d)
    elif k == "klingel":
        a.ball(cx, cy, r * 0.75, r * 0.6, "#c9ccd0", 0.8)
        a.rect(cx - 40, cy + r * 0.45, cx + 40, cy + r * 0.6, "#55585c", 3)
    elif k == "schloss":
        a.arc(cx, cy - 10, r * 0.5, 180, 360, c, 11)
        a.rect(cx - r * 0.65, cy - 8, cx + r * 0.65, cy + r * 0.7, d, 6)
        a.oval(cx, cy + 14, 7, 7, bg)
    elif k == "flick":
        for j in range(4):
            a.rect(cx - 50 + j * 27, cy - 20 + (j % 2) * 24, cx - 28 + j * 27, cy + 2 + (j % 2) * 24, c, 5)
        a.rect(cx - 40, cy + 34, cx + 40, cy + 52, d, 8)
    elif k == "birne":
        a.ball(cx, cy - 12, 40, 42, "#fff0b8", 0.5)
        a.rect(cx - 15, cy + 28, cx + 15, cy + 54, "#9a9ca0", 3)
    elif k == "karte":
        a.poly([(cx - 34, cy - 46), (cx + 18, cy - 46), (cx + 34, cy - 28), (cx + 34, cy + 46), (cx - 34, cy + 46)], c)
        for j in range(5):
            a.rect(cx - 26 + j * 10, cy - 40, cx - 20 + j * 10, cy - 22, "#d8b040")
    else:
        a.rect(cx - 46, cy - 54, cx + 46, cy + 54, d)
        landscape(a, (cx - 36, cy - 44, cx + 36, cy + 44), "meer", 2)


# ------------------------------------------------------------------------------------------------ Tafeln der Imbisse und Cafés

def panel(name, title, rows, foods, bg, fg, hot, size=(640, 420), head_font="lobster", photo=0.46):
    """Leuchttafel mit Bildern und Preisen."""
    w, h = size
    a = Art(w, h, bg, name)
    a.grad(light(bg, 0.10), dark(bg, 0.25))
    a.rect(0, 0, w, 62, hot)
    a.text(24, 32, title, head_font, 44, "#ffffff", "lm", w * 0.7)
    n = len(foods)
    x0 = w * (1 - photo)
    cols = 1 if n <= 2 else 2
    for i, k in enumerate(foods):
        rr = math.ceil(n / cols)
        cw, ch = (w - x0) / cols, (h - 62) / rr
        cx, cy = x0 + cw * (i % cols + 0.5), 62 + ch * (i // cols + 0.5)
        a.soft(lambda d: d.ellipse([(cx - cw * 0.45) * 2, (cy - ch * 0.4) * 2, (cx + cw * 0.45) * 2, (cy + ch * 0.45) * 2], fill=255), 18, 0.35)(light(hot, 0.35))
        food(a, k, cx, cy, min(cw, ch) * 0.42, i)
    y = 84
    step = (h - 84) / max(len(rows), 1)
    for i, row in enumerate(rows):
        yy = y + step * (i + 0.38)
        if len(row) == 1:
            a.text(24, yy, row[0], "b", step * 0.62, light(hot, 0.35), "lm", x0 - 40)
            continue
        f = min(step * 0.62, 34)
        a.text(24, yy, row[0], "sb", f, fg, "lm", x0 - 130)
        a.text(x0 - 14, yy, row[1], "b", f * 1.12, light(hot, 0.45), "rm")
        a.line([(24, yy + step * 0.42), (x0 - 14, yy + step * 0.42)], mix(bg, fg, 0.2), 0.7)
    r = random.Random(name)
    if r.random() < 0.7:                                                             # überklebter Preis
        k = r.choice([i for i, q in enumerate(rows) if len(q) > 1])
        yy = y + step * (k + 0.38)
        s = Art(84, 34, "#f6f3e4", 3)
        s.text(42, 18, rows[k][1], "hand", 28, "#1f2a6a", "mm")
        a.rotated(s, x0 - 48, yy, r.uniform(-5, 5))
    put(name, a.age(0.10))


def chalk(name, title, rows, size=(420, 560), sub="", tone="#23282a", draw=None, seed=0):
    """Kreidetafel mit Handschrift."""
    w, h = size
    a = Art(w, h, tone, name)
    cols = ["#f4f1e6", "#f2d98a", "#f0a8a0", "#a8d8e8", "#bfe0a0"]
    r = random.Random(name)
    a.text(w / 2, h * 0.09, title, "sketch", h * 0.105, cols[(seed + 1) % 5], "mm", w * 0.86)
    a.line([(w * 0.12, h * 0.155), (w * 0.5, h * 0.162), (w * 0.88, h * 0.153)], cols[0], 2)
    y0 = h * 0.2
    if sub:
        a.text(w / 2, h * 0.195, sub, "gloria", h * 0.04, cols[3], "mm", w * 0.86)
        y0 = h * 0.25
    y1 = h * (0.68 if draw else 0.94)
    step = (y1 - y0) / max(len(rows), 1)
    for i, (n, p) in enumerate(rows):
        yy = y0 + step * (i + 0.5)
        f = min(step * 0.72, h * 0.075)
        a.text(w * 0.07, yy + r.uniform(-1, 1), n, "brush" if i % 2 else "hand", f, cols[0], "lm", w * 0.64)
        a.text(w * 0.93, yy, p, "brush", f * 1.05, cols[1], "rm")
    if draw:
        draw(a, w, h, cols)
    put(name, a.smear(0.6))


def chalk_cup(a, w, h, c):
    x, y, s = w / 2, h * 0.83, h * 0.085
    a.line([(x - s, y - s * 0.6), (x - s * 0.75, y + s * 0.8), (x + s * 0.75, y + s * 0.8), (x + s, y - s * 0.6), (x - s, y - s * 0.6)], c[0], 2.5)
    a.arc(x + s * 1.05, y, s * 0.42, -80, 110, c[0], 2.5)
    a.line([(x - s * 1.6, y + s), (x + s * 1.6, y + s)], c[0], 2.5)
    for k in (-0.4, 0.1, 0.6):
        a.line([(x + s * k + 5 * math.sin(t), y - s * 0.8 - t * 7) for t in range(6)], c[3], 2)


def chalk_glass(a, w, h, c):
    x, y, s = w / 2, h * 0.82, h * 0.1
    a.rect(x - s * 0.4, y - s, x + s * 0.4, y + s, None, 0, c[0], 2.5)
    for k in range(9):
        a.line([(x - s * 0.36, y - s * 0.6 + k * s * 0.18), (x + s * 0.36, y - s * 0.62 + k * s * 0.18)], c[1], 3)
    a.line([(x - s * 0.45 + k * s * 0.1, y - s * (1.0 if k % 2 else 1.15)) for k in range(10)], c[0], 5)


def chalk_flower(a, w, h, c):
    for k, x in enumerate((0.28, 0.5, 0.72)):
        x, y = w * x, h * (0.8 + 0.02 * (k % 2))
        a.line([(x, y), (x + 4, h * 0.96)], c[4], 3)
        for j in range(7):
            t = j * 6.283 / 7
            a.oval(x + math.cos(t) * h * 0.035, y + math.sin(t) * h * 0.035, h * 0.022, h * 0.022, None, c[(k + 1) % 5], 2)
        a.oval(x, y, h * 0.014, h * 0.014, c[1])


def chalk_scissors(a, w, h, c):
    x, y, s = w / 2, h * 0.83, h * 0.1
    a.line([(x - s, y - s * 0.8), (x + s * 0.6, y + s * 0.5)], c[0], 4)
    a.line([(x + s, y - s * 0.8), (x - s * 0.6, y + s * 0.5)], c[0], 4)
    a.oval(x + s * 0.8, y + s * 0.72, s * 0.28, s * 0.28, None, c[2], 3.5)
    a.oval(x - s * 0.8, y + s * 0.72, s * 0.28, s * 0.28, None, c[2], 3.5)


def chalk_bike(a, w, h, c):
    x, y, s = w / 2, h * 0.84, h * 0.085
    for k in (-1, 1):
        a.oval(x + k * s * 1.25, y, s * 0.8, s * 0.8, None, c[0], 3)
    a.line([(x - s * 1.25, y), (x - s * 0.3, y - s * 0.05), (x + s * 0.8, y - s), (x - s * 0.6, y - s), (x - s * 0.3, y - s * 0.05)], c[3], 3)
    a.line([(x - s * 1.25, y), (x - s * 0.6, y - s)], c[3], 3)
    a.line([(x + s * 1.25, y), (x + s * 0.7, y - s * 1.3), (x + s * 0.3, y - s * 1.35)], c[3], 3)


def boards():
    panel("menu_doener0", "Döner & Dürüm", [("Döner", "6,00"), ("Dürüm", "7,00"), ("Döner mit Käse", "6,80"), ("Vegetarisch", "5,50"), ("Dönerteller", "9,50"), ("Extra scharf", "0,00")], ["doener", "dueruem"], "#241512", "#f7ead2", "#c2321f")
    panel("menu_doener1", "Teller & Box", [("Dönerteller", "9,50"), ("Dönerbox", "5,50"), ("Pommes", "3,50"), ("Pommes groß", "4,50"), ("Salatteller", "6,00"), ("Lahmacun", "5,00")], ["teller", "pommes"], "#241512", "#f7ead2", "#d98a1c")
    panel("menu_doener2", "Getränke", [("Ayran", "2,00"), ("Brause", "2,50"), ("Wasser", "1,80"), ("Tee", "1,50"), ("Limo", "2,50")], ["ayran", "dose"], "#141f2c", "#eaf3f8", "#1f7a9a")
    panel("menu_imbiss0", "Vom Grill", [("Currywurst", "3,80"), ("Currywurst Pommes", "6,50"), ("Burger", "7,50"), ("Käseburger", "8,00"), ("Pommes rot-weiß", "4,00"), ("Frikadelle", "3,00")], ["currywurst", "burger", "pommes"], "#1c2a20", "#f5efdc", "#c8421f")
    panel("menu_imbiss1", "Pizza aus dem Ofen", [("Margherita", "8,00"), ("Salami", "9,00"), ("Funghi", "9,00"), ("Verdura", "9,50"), ("Pizzabrötchen", "4,00"), ("Limo", "2,50")], ["pizza"], "#2a1a14", "#f7ead2", "#3a7a32")
    panel("menu_nudel0", "Suppen", [("1  Nudelsuppe", "9,00"), ("2  mit Ente", "11,50"), ("3  mit Tofu", "9,50"), ("4  scharf", "10,00"), ("5  Wan-Tan", "8,50")], ["suppe"], "#2a0f10", "#f7e9c9", "#b3231f")
    panel("menu_nudel1", "Wok & Reis", [("6  Gebr. Nudeln", "10,00"), ("7  Gebr. Reis", "9,00"), ("8  Rotes Curry", "11,00"), ("9  Frühlingsrollen", "4,50"), ("10 Grüner Tee", "3,00")], ["nudeln", "reis", "curry", "rolle"], "#2a0f10", "#f7e9c9", "#c98a1c")
    panel("menu_baecker", "Frisch vom Blech", [("Käsebrötchen", "2,80"), ("Laugenbrezel", "1,80"), ("Croissant", "1,90"), ("Butterkuchen", "3,00"), ("Kaffee", "2,80"), ("Milchkaffee", "3,40")], ["brezel", "croissant", "broetchen", "kaffee"], "#4a2c18", "#f8ead0", "#a8682a")
    panel("menu_cafe", "Heißes & Süßes", [("Kaffee", "3,20"), ("Milchkaffee", "3,80"), ("Kakao", "3,60"), ("Kuchen", "4,20"), ("Belegtes Brötchen", "4,50")], ["milchkaffee", "torte", "kuchen", "belegt"], "#2c2420", "#f4e9d8", "#8a5a3a")
    chalk("kreide_cafe", "Heute", [("Kaffee", "3,20"), ("Milchkaffee", "3,80"), ("Apfelkuchen", "4,20"), ("Brötchen", "4,50"), ("Suppe", "6,00")], draw=chalk_cup)
    chalk("kreide_kneipe", "Vom Fass", [("Kölsch 0,2", "2,40"), ("Halve Hahn", "4,50"), ("Bockwurst", "3,50"), ("Mettbrötchen", "3,00"), ("Wasser", "2,00")], sub="Deckel wird bezahlt", draw=chalk_glass, seed=1)
    chalk("kreide_baecker", "Brot des Tages", [("Roggenlaib", "4,20"), ("Krustenbrot", "4,60"), ("Rosinenstuten", "3,90"), ("Baguette", "2,20")], sub="bis alles weg ist", seed=2)
    chalk("kreide_blumen", "Frisch!", [("Rose", "3,00"), ("Strauß", "12,00"), ("Topfpflanze", "9,00"), ("Tulpen 10er", "6,50")], draw=chalk_flower, seed=2)
    chalk("kreide_friseur", "Preise", [("Haarschnitt", "15,00"), ("Rasur", "9,00"), ("Waschen", "6,00"), ("Bart stutzen", "8,00"), ("Kinder", "10,00")], sub="ohne Termin", draw=chalk_scissors)
    chalk("kreide_fahrrad", "Werkstatt", [("Platter Reifen", "12,00"), ("Bremsen", "18,00"), ("Kette neu", "25,00"), ("Durchsicht", "45,00")], sub="fertig bis morgen (meist)", draw=chalk_bike, seed=3)
    chalk("kreide_buch", "Lesung", [("Do 19 Uhr", ""), ("Ada Quell liest", ""), ("„Südwind“", ""), ("Eintritt", "5,00")], sub="Platz ist knapp", seed=3)
    chalk("kreide_haushalt", "Aktion", [("Becher", "6,00"), ("Kerzen", "8,00"), ("Taschen", "9,00")], (420, 420), sub="solange der Vorrat reicht", seed=4)
    a = Art(640, 420, "#e8f0f4", 9)                                                 # Waschsalon
    a.rect(0, 0, 640, 78, "#1f6a9a")
    a.text(24, 40, "So geht's", "right", 48, "#ffffff", "lm")
    steps = [("1", "Trommel füllen, Tür zu"), ("2", "Waschmittel in Fach II"), ("3", "Nummer am Automaten wählen"), ("4", "Münzen einwerfen, Start")]
    for i, (n, t) in enumerate(steps):
        a.oval(46, 118 + i * 50, 19, 19, "#1f6a9a")
        a.text(46, 118 + i * 50, n, "b", 28, "#ffffff", "mm")
        a.text(78, 118 + i * 50, t, "sb", 27, "#1c2c38", "lm")
    for i, (n, p) in enumerate((("Waschen 7 kg", "4,00"), ("Trocknen 15 min", "2,00"), ("Waschmittel", "1,00"))):
        a.rect(20 + i * 205, 310, 215 + i * 205, 402, ["#1f6a9a", "#c8621f", "#3a8a4a"][i], 8)
        a.text(117 + i * 205, 334, n, "sb", 21, "#ffffff", "mm", 180)
        a.text(117 + i * 205, 372, p + " €", "b", 40, "#ffffff", "mm")
    put("wasch_tafel", a.age(0.45, folds=0, stains=1))


# ------------------------------------------------------------------------------------------------ Plakate und Bilder

def posters():
    a = Art(300, 440, "#fbfaf4", 1)                                                  # Sehtafel
    for i, (row, s) in enumerate((("E", 96), ("F P", 68), ("T O Z", 50), ("L P E D", 38), ("P E C F D", 29), ("E D F C Z P", 22), ("F E L O P Z D", 16), ("D E F P O T E C", 12))):
        a.text(150, 62 + [0, 82, 143, 191, 230, 262, 288, 308][i], row, "slab", s, "#111111", "mm")
        a.text(282, 62 + [0, 82, 143, 191, 230, 262, 288, 308][i], str(i + 1), "m", 11, "#888888", "mm")
    a.rect(40, 330, 260, 334, "#c62f2f")
    a.rect(40, 344, 260, 348, "#2f8a4a")
    a.text(150, 392, "Bitte 5 m Abstand", "sb", 20, "#555555", "mm")
    put("sehtafel", a.age(0.2))
    for i, st in enumerate(["fade", "bart", "tolle", "wellen", "bob", "lang"]):       # Friseur
        c = ["#1f2a3a", "#c9b28a", "#7a1f2a", "#d8cfc4", "#2f4a44", "#e0a890"][i]
        a = Art(300, 420, c, i)
        a.grad(light(c, 0.25), dark(c, 0.25))
        head(a, 150, 205, 190, ["#e8b893", "#8a5a3c", "#f1cdb0", "#a86f4a", "#efc4a4", "#c98d66"][i], ["#1c1412", "#2a1c14", "#c08a40", "#3a2418", "#1a1a1e", "#8a4a22"][i], st, dark(c, 0.55), i)
        a.text(150, 34, ["SAUBERER ÜBERGANG", "Bartkultur", "Die Tolle", "Natürlich Welle", "KURZ & KLAR", "Länge zeigen"][i], ["bebas", "lobster", "right", "serifi", "deco", "abril"][i], 38, "#ffffff" if i not in (1, 3) else "#2a2320", "mm", 276)
        put("frisur%d" % i, a.age(0.3, folds=1))
    big = [("Durchblick", "Zwei Gläser, ein Preis", "brille", "#1f4a6a"), ("Sparen mit Ruhe", "Fragen Sie am Schalter", "sparen", "#23405e"), ("Baufinanzierung", "Wir rechnen gern vor", "haus", "#4a6a8a"), ("Grippe?", "Jetzt vorbeugen", "med", "#2a7a4a"),
           ("Blutdruck messen", "kostenlos, dauert 5 Minuten", "herz", "#b0303a"), ("Herbst im Kiez", "Neue Mäntel, neue Farben", "mode", "#8a5a2a"), ("50 %", "auf alles mit rotem Punkt", "sale", "#c4242a"), ("Neues Handy?", "Altes mitbringen", "handy", "#5a2a9a"),
           ("Tour am Rhein", "Sonntag 10 Uhr, Treff am Tor", "rad", "#2f6a3a"), ("Vergiss sie nicht", "Blumen gehen immer", "blume", "#a83a6a"), ("Lesenacht", "Freitag bis Mitternacht", "buch", "#2a2440"), ("Weich & sauber", "Waschmittel am Automaten", "wasch", "#2a7aa8")]
    for i, (t, u, k, c) in enumerate(big):
        a = Art(300, 440, c, i)
        a.grad(light(c, 0.35), dark(c, 0.2))
        x, y = 150, 240
        a.oval(x, y, 104, 104, light(c, 0.22))
        if k == "brille":
            for s in (-1, 1):
                a.oval(x + s * 50, y, 42, 36, light(c, 0.75), "#1a1a1c", 7)
                a.line([(x + s * 30, y - 14), (x + s * 46, y - 22)], "#ffffff", 4)
            a.arc(x, y - 2, 12, 180, 360, "#1a1a1c", 6)
        elif k == "sparen":
            for j, n in enumerate((2, 4, 6, 9)):
                for q in range(n):
                    a.oval(x - 72 + j * 48, y + 68 - q * 12, 21, 8, "#a8781c")
                    a.oval(x - 72 + j * 48, y + 65 - q * 12, 21, 8, "#e8bc48")
        elif k == "haus":
            a.rect(x - 60, y - 15, x + 60, y + 68, "#f2ead8")
            a.poly([(x - 78, y - 12), (x, y - 78), (x + 78, y - 12)], "#b5442c")
            a.rect(x - 14, y + 20, x + 14, y + 68, "#5a3a24")
            a.rect(x + 26, y + 8, x + 48, y + 32, "#8ec0dc")
            a.rect(x - 48, y + 8, x - 26, y + 32, "#8ec0dc")
        elif k == "med":
            a.rect(x - 20, y - 66, x + 20, y + 66, "#ffffff", 6)
            a.rect(x - 66, y - 20, x + 66, y + 20, "#ffffff", 6)
        elif k == "herz":
            a.oval(x - 30, y - 22, 36, 36, "#ffffff")
            a.oval(x + 30, y - 22, 36, 36, "#ffffff")
            a.poly([(x - 63, y - 6), (x + 63, y - 6), (x, y + 70)], "#ffffff")
            a.line([(x - 70, y), (x - 26, y), (x - 10, y - 34), (x + 8, y + 32), (x + 22, y), (x + 70, y)], c, 6)
        elif k == "mode":
            a.poly([(x - 46, y - 62), (x - 86, y + 40), (x - 62, y + 50), (x - 46, y), (x - 56, y + 96), (x + 56, y + 96), (x + 46, y), (x + 62, y + 50), (x + 86, y + 40), (x + 46, y - 62), (x, y - 40)], "#b88a4a")
            a.line([(x, y - 40), (x, y + 96)], "#7a5424", 3)
            for q in range(4):
                a.oval(x + 9, y - 12 + q * 26, 4, 4, "#4a3014")
        elif k == "sale":
            a.oval(x, y, 96, 96, "#ffffff")
            a.text(x, y, "50 %", "anton", 82, c, "mm")
        elif k == "handy":
            a.rect(x - 44, y - 88, x + 44, y + 88, "#16161a", 14)
            landscape(a, (x - 37, y - 76, x + 37, y + 76), "nacht", 4)
        elif k == "rad":
            for s in (-1, 1):
                a.oval(x + s * 56, y + 26, 38, 38, None, "#ffffff", 5)
            a.line([(x - 56, y + 26), (x - 12, y + 24), (x + 36, y - 24), (x - 26, y - 24), (x - 12, y + 24)], "#f0c040", 6)
            a.line([(x - 56, y + 26), (x - 28, y - 32)], "#f0c040", 6)
            a.line([(x + 56, y + 26), (x + 32, y - 40), (x + 14, y - 42)], "#f0c040", 6)
        elif k == "blume":
            for q in range(9):
                an = q * 2.4
                flower(a, x + math.cos(an) * 14 * q ** 0.62, y - 20 + math.sin(an) * 12 * q ** 0.62, 34, ["#e85a72", "#f4d060", "#ffffff"][q % 3])
            a.poly([(x - 46, y + 20), (x + 46, y + 20), (x + 8, y + 104), (x - 8, y + 104)], "#d8b98a")
        elif k == "buch":
            a.oval(x + 40, y - 40, 34, 34, "#f4e6b0")
            a.poly([(x - 88, y + 10), (x, y + 30), (x, y + 90), (x - 88, y + 66)], "#f4ecd8")
            a.poly([(x + 88, y + 10), (x, y + 30), (x, y + 90), (x + 88, y + 66)], "#ded2b8")
        else:
            a.oval(x, y, 84, 84, "#e8eef2")
            a.oval(x, y, 62, 62, "#4a90b8")
            for q in range(14):
                a.oval(x - 46 + (q * 37) % 92, y + 6 + (q * 23) % 40, 9 + q % 5 * 2, 9 + q % 5 * 2, "#dff0f8")
        a.para(16, 30, t, ["b", "right", "abril", "anton"][i % 4], 46, "#ffffff", 268, 1.0, True)
        a.text(150, 402, u, "sb", 21, "#ffffff", "mm", 270)
        put("plakat%02d" % i, a.age(0.22, folds=1 if i % 3 == 0 else 0))
    for i in range(8):                                                               # gerahmte Bilder
        a = Art(360, 270, "#efe9dc", i)
        if i < 5:
            landscape(a, (0, 0, 360, 270), ["rhein", "berge", "wald", "stadt", "meer"][i], i + 11)
        elif i == 5:
            for q in range(7):
                a.oval(60 + q * 40, 135 + 30 * math.sin(q * 1.7), 44, 44, ["#d8553a", "#2f4a6a", "#e9b84a", "#4a7a6a"][q % 4])
        elif i == 6:
            a.grad("#c9b48e", "#8a6f4a")
            a.rect(0, 190, 360, 270, "#4a3524")
            for q, c in enumerate(("#c8402a", "#e0a030", "#7a9a3a")):
                a.ball(120 + q * 58, 178, 32, 32, c, 0.5)
            a.ball(262, 150, 26, 60, "#2f5a4a", 0.4)
        else:
            for q in range(9):
                a.line([(0, 20 + q * 30), (120, 40 + q * 26), (240, 8 + q * 32), (360, 30 + q * 28)], ["#23405e", "#c2543a", "#d8a84a"][q % 3], 12)
        put("bild%d" % i, a.age(0.15))


# ------------------------------------------------------------------------------------------------ Bildschirme

def screens():
    for i, (k, t) in enumerate((("rhein", "Natur in voller Schärfe"), ("berge", "Heute: Bergwelten"), ("stadt", "Abendlicht 4K"), ("nacht", "Schwarz wie die Nacht"))):
        a = Art(480, 270, "#000000", i)
        landscape(a, (0, 0, 480, 270), k, i + 20)
        a.rect(0, 226, 480, 270, "#101418")
        a.text(16, 248, t, "sb", 24, "#ffffff", "lm")
        a.rect(392, 234, 466, 262, ["#c8321f", "#2a7ab0", "#d8901c", "#6a3ac0"][i], 4)
        a.text(429, 248, ["399 €", "449 €", "599 €", "349 €"][i], "b", 24, "#ffffff", "mm")
        put("tv%d" % i, a)
    for i in range(6):
        a = Art(120, 250, "#000000", i)
        landscape(a, (0, 0, 120, 250), ["berge", "meer", "nacht", "wueste", "wald", "rhein"][i], i + 30)
        a.text(60, 48, ["9:36", "10:08", "23:15", "14:20", "7:30", "18:55"][i], "m", 40, "#ffffff", "mm")
        for q in range(8):
            a.rect(12 + q % 4 * 26, 150 + q // 4 * 28 if q < 4 else 212, 30 + q % 4 * 26, 168 + q // 4 * 28 if q < 4 else 230, ["#e8503a", "#3a9ae8", "#48b858", "#f0b030", "#9a5ae0", "#e85a9a", "#30b8b0", "#888c94"][q], 5)
        put("handy%d" % i, a)
    a = Art(320, 240, "#0f3a5e", 1)                                                  # Geldautomat
    a.grad("#17507e", "#0b2a46")
    a.text(160, 34, "Willkommen", "sb", 32, "#ffffff", "mm")
    a.text(160, 66, "Bitte wählen Sie", "m", 20, "#a8d0ec", "mm")
    for q, t in enumerate(("Auszahlung", "Kontostand", "Einzahlung", "Karte zurück")):
        x, y = 14 + q % 2 * 150, 92 + q // 2 * 66
        a.rect(x, y, x + 142, y + 54, "#2f7ab0", 6)
        a.text(x + 71, y + 27, t, "sb", 21, "#ffffff", "mm")
    put("atm", a)
    a = Art(320, 200, "#10181e", 2)                                                  # Wartenummer
    a.text(160, 34, "Nummer", "m", 28, "#9ab0bc", "mm")
    a.text(160, 112, "047", "b", 130, "#ffb030", "mm")
    a.text(160, 180, "Schalter 1", "sb", 26, "#ffffff", "mm")
    put("nummer", a)
    a = Art(320, 200, "#e8edf0", 3)                                                  # Rechner im Büro
    a.rect(0, 0, 320, 24, "#2f5a7a")
    a.rect(0, 24, 74, 200, "#d0d8de")
    for q in range(7):
        a.greek(10, 36 + q * 20, 62, 40 + q * 20, "#6a7a86", 5)
        a.rect(86, 60 + q * 18, 308, 61 + q * 18, "#b8c4cc")
        a.greek(90, 48 + q * 18, 290, 52 + q * 18, "#4a5a66", 5)
    put("rechner", a)
    a = Art(300, 90, "#0a0f0c", 4)                                                   # Laufschrift
    a.text(150, 47, "WASCHEN 4,00  *  TROCKNEN 2,00", "b", 40, "#ff4a2a", "mm", 284)
    put("lauf", a)


# ------------------------------------------------------------------------------------------------ Schilder, Preise, Zettel, Uhren

def signs():
    words = [("kasse", "Kasse", "#b5281f", "#ffffff", "sb"), ("umkleide", "Umkleide", "#26262a", "#f0e6d2", "deco"), ("sale", "SALE", "#d0202a", "#ffffff", "anton"), ("neu", "NEU", "#f0b820", "#1a1a1a", "anton"),
             ("beratung", "Beratung", "#23405e", "#ffffff", "sb"), ("abholung", "Abholung", "#2a7a4a", "#ffffff", "sb"), ("reparatur", "Reparatur", "#2a2a2c", "#f0a030", "bebas"), ("wc", "WC", "#1f4a8a", "#ffffff", "b"),
             ("romane", "Romane", "#4a2e1c", "#f0dcb0", "serif"), ("krimi", "Krimi", "#4a2e1c", "#f0dcb0", "serif"), ("reise", "Reise", "#4a2e1c", "#f0dcb0", "serif"), ("kinder", "Kinder", "#4a2e1c", "#f0dcb0", "serif"),
             ("kochen", "Kochen", "#4a2e1c", "#f0dcb0", "serif"), ("pflege", "Pflege", "#7a2a6a", "#ffffff", "right"), ("haushalt", "Haushalt", "#2a6a9a", "#ffffff", "right"), ("gesund", "Gesundheit", "#2f8a4a", "#ffffff", "right"),
             ("koerper", "Körper", "#c8622a", "#ffffff", "right"), ("rezept", "Rezepte", "#2f6b49", "#ffffff", "sb"), ("damen", "Damen", "#efe8da", "#2a2622", "deco"), ("herren", "Herren", "#efe8da", "#2a2622", "deco"),
             ("diskret", "Bitte Abstand halten", "#f0f0ea", "#8a1f1f", "sb"), ("alarm", "Ware ist gesichert", "#f0c420", "#1a1a1a", "sb"), ("personal", "Nur Personal", "#f4f2ea", "#a02020", "sb"), ("defekt", "DEFEKT", "#f7f3e0", "#c01f1f", "rock2")]
    for i, (k, t, bg, fg, f) in enumerate(words):
        a = Art(300, 84, bg, i)
        a.rect(4, 4, 296, 80, None, 0, mix(bg, fg, 0.45), 1.5)
        a.text(150, 43, t, "gloria" if f == "rock2" else f, 54, fg, "mm", 270)
        put("schild_" + k, a.age(0.15))
    for i in range(4):                                                               # Öffnungszeiten
        bg, fg = [("#23262a", "#f0ece0"), ("#f4f1e6", "#26221e"), ("#1f4a3a", "#f0e8c8"), ("#5a1f24", "#f6e6cc")][i]
        a = Art(240, 300, bg, i)
        a.text(120, 34, ["Geöffnet", "Öffnungszeiten", "Wir sind da", "Offen"][i], ["bebas", "serif", "lobster", "right"][i], 40, fg, "mm", 216)
        for q, (d, z) in enumerate((("Mo", "9 bis 19"), ("Di", "9 bis 19"), ("Mi", "9 bis 19"), ("Do", "9 bis 20"), ("Fr", "9 bis 20"), ("Sa", "10 bis 18"), ("So", "zu"))):
            a.text(28, 78 + q * 28, d, "sb", 23, fg, "lm")
            a.text(212, 78 + q * 28, z, "m", 23, fg, "rm")
        a.text(120, 282, "Feiertags meistens auch zu", "hand", 16, mix(fg, bg, 0.25), "mm")
        put("zeiten%d" % i, a.age(0.25))
    prices = ["2,20", "9,90", "4,00", "3,50", "6,00", "8,00", "7,00", "12,00", "25,00", "35,00", "1,20", "2,80", "4,50", "15,00", "18,00", "5,00", "9,00", "28,00", "3,00", "20,00", "0,99", "49,00", "79,00", "149,-"]
    for i, p in enumerate(prices):                                                    # Preisschilder
        k = i % 4
        bg, fg = [("#fbfaf2", "#1a1a1a"), ("#f6d020", "#c01818"), ("#ffffff", "#c01818"), ("#23282a", "#f4f1e6")][k]
        a = Art(120, 76, bg, i)
        if k == 0:
            a.rect(0, 0, 120, 16, "#2f6b8a")
        a.text(60, 45, p, "brush" if k == 3 else "b", 50, fg, "mm", 108)
        if k != 3:
            a.greek(8, 66, 70, 70, "#888888", 3)
        put("preis%02d" % i, a.age(0.12))
    for i in range(6):                                                               # Preisschiene am Regal, 1 m
        a = Art(1000, 36, "#f1f1ec", i)
        r = random.Random(i)
        x = 14
        while x < 940:
            c = r.choice(["#ffffff", "#ffffff", "#ffffff", "#f7d722", "#ffffff"])
            y = r.uniform(-1.5, 1.5)
            a.rect(x, 3 + y, x + 66, 33 + y, c, 1, "#b8b8b0", 0.6)
            a.text(x + 62, 20 + y, r.choice(prices[:20]), "b", 25, "#c01818" if c != "#ffffff" else "#161616", "rm")
            a.greek(x + 4, 8 + y, x + 24, 28 + y, "#8a8a84", 3)
            x += r.uniform(84, 190)
        put("schiene%d" % i, a.age(0.15))
    notes = [("Katze weg!", "grau, dick, hört auf Moritz", "#fbfaf2"), ("Zimmer frei", "14 m2, Altbau, ohne Raucher", "#f6e9a0"), ("Gitarre", "Unterricht, auch für Alte", "#fbfaf2"), ("Umzugshilfe", "zwei Mann, ein Transporter", "#cfe4f0"),
             ("Flohmarkt", "Samstag ab 8 am Platz", "#f4c8b8"), ("Babysitter", "Studentin, ruhig, geduldig", "#d8ecc8"), ("Fahrrad", "Damenrad, 26 Zoll, 80 €", "#fbfaf2"), ("Chor", "sucht Tenor. Dringend.", "#f6e9a0")]
    for i, (t, u, c) in enumerate(notes):                                            # Aushänge mit Abreißzetteln
        a = Art(190, 250, c, i)
        a.text(95, 34, t, ["brush", "b", "gloria", "slab"][i % 4], 38, "#1c2a5a" if i % 2 else "#1a1a1a", "mm", 170)
        if i in (0, 6):
            a.rect(35, 60, 155, 146, "#9a9a96")
            if i == 0:
                a.ball(95, 116, 30, 24, "#6a6a6e", 0.1)
                a.ball(95, 92, 17, 15, "#74747a", 0.1)
                a.poly([(80, 86), (84, 70), (92, 80)], "#6a6a6e")
                a.poly([(110, 86), (106, 70), (98, 80)], "#6a6a6e")
            else:
                for s in (-1, 1):
                    a.oval(95 + s * 28, 116, 18, 18, None, "#222222", 2.5)
                a.line([(67, 116), (90, 114), (112, 90), (82, 90), (90, 114)], "#222222", 3)
            y = 156
        else:
            y = 66
        y = a.para(14, y, u, "hand", 21, "#2a2a2a", 162, 1.05)
        a.greek(14, y + 6, 176, 198, "#8a8a86", 4)
        for q in range(8):
            if (q * 5 + i) % 8 > 1:
                a.rect(q * 23.75 + 1, 206, q * 23.75 + 23, 250, light(c, 0.3), 0, "#9a9a94", 0.6)
                a.greek(q * 23.75 + 6, 214, q * 23.75 + 18, 244, "#6a6a66", 4)
            else:
                a.rect(q * 23.75, 208, q * 23.75 + 24, 250, "#7a5c3c")
        put("zettel%d" % i, a.age(0.45, folds=2, stains=1 if i % 3 == 0 else 0))
    a = Art(200, 260, "#fbfaf4", 3)                                                  # Abreißkalender
    a.rect(0, 0, 200, 70, "#b8241f")
    a.text(100, 36, "SEPTEMBER", "sb", 34, "#ffffff", "mm")
    a.text(100, 160, "23", "b", 150, "#1a1a1a", "mm")
    a.text(100, 244, "Dienstag", "m", 24, "#6a6a6a", "mm")
    put("kalender", a.age(0.25))
    for i in range(4):                                                               # Zifferblätter ohne Zeiger
        bg, fg = [("#f7f5ec", "#151515"), ("#efe3c4", "#3a2a1a"), ("#1d2023", "#f0f0ea"), ("#ffffff", "#b8241f")][i]
        a = Art(256, 256, bg, i)
        a.oval(128, 128, 122, 122, bg, mix(bg, fg, 0.35), 2)
        for q in range(60):
            t = q * math.pi / 30
            r0 = 104 if q % 5 == 0 else 112
            a.line([(128 + math.sin(t) * r0, 128 - math.cos(t) * r0), (128 + math.sin(t) * 118, 128 - math.cos(t) * 118)], fg, 4 if q % 5 == 0 else 1.3)
        if i != 2:
            for q in range(1, 13):
                t = q * math.pi / 6
                a.text(128 + math.sin(t) * 86, 128 - math.cos(t) * 86, str(q), ["b", "serif", "b", "sb"][i], 30, fg, "mm")
        put("uhr%d" % i, a.age(0.2 if i != 1 else 0.5))
    for i in range(6):                                                               # Sprühdosen-Werkzeug, Kleiderbügel-Etiketten, Aufkleber
        c = ["#d8402a", "#2a6ab0", "#f0c020", "#2a8a5a", "#1a1a1c", "#e87aa0"][i]
        a = Art(120, 120, "#f4f2ea", i)
        a.oval(60, 60, 57, 57, c)
        a.oval(60, 60, 48, 48, None, "#ffffff", 2)
        a.text(60, 60, ["TOP", "DO IT", "HALLO", "ÖKO", "NEIN", "KIEZ"][i], ["anton", "right", "brush", "bebas", "slab", "lobster"][i], 40, "#ffffff" if i != 2 else "#1a1a1a", "mm", 84)
        put("kleber%d" % i, a.age(0.3))


# ------------------------------------------------------------------------------------------------ Bogen

ALL = [spines, seiten, covers, papers, packs, boards, posters, screens, signs]


if __name__ == "__main__":
    for fn in ALL:
        fn()
    print("%d Bilder" % len(ITEMS))
