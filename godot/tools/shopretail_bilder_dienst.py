"""Bilder für Waschsalon, Friseur, Fahrrad, Elektro und Haushalt (Auftrag 64): Lochblech, Bedienfelder, Spiegelbild, Bildschirme, Hüllen, Kartons.

Alle Namen und Zeichen sind erfunden."""
import math
import random

from PIL import ImageDraw, ImageFilter

import build_shop_retail_images as img
from shop_art import SS, Art, dark, flower, landscape, light, mix


def blur(a, r):
    a.im = a.im.filter(ImageFilter.GaussianBlur(r * SS))
    a.d = ImageDraw.Draw(a.im)


def trommel():
    a = Art(512, 150, "#8f9599", 1)                                                  # Trommelwand: u rundum, oben = Türseite
    a.grad("#b3b9bd", "#5c6266")
    for q in range(3):                                                               # Glanz an drei Stellen
        x = 60 + q * 180
        a.soft(lambda d, x=x: d.rectangle([(x - 12) * SS, 0, (x + 12) * SS, 150 * SS], fill=255), 12, 0.5)("#e4e9ec")
    for y in range(9):
        for x in range(43):
            cx, cy = x * 12 + (6 if y % 2 else 0), 14 + y * 15
            a.oval(cx, cy + 0.8, 3.4, 3.4, "#c6ccd0")
            a.oval(cx, cy, 3.1, 3.1, "#24282b")
    img.put("wm_trommel", a)
    a = Art(260, 260, "#7f8589", 2)
    a.ball(130, 130, 190, 190, "#868c90", 0.0)
    for r in range(3, 13):
        n = int(6.2 * r)
        for k in range(n):
            t = 2 * math.pi * k / n + r * 0.3
            a.oval(130 + math.cos(t) * r * 10, 130 + math.sin(t) * r * 10, 2.9, 2.9, "#1f2326")
    a.oval(130, 130, 24, 24, "#a9afb3", "#5a6064", 2)
    a.oval(130, 130, 9, 9, "#5a6064")
    for k in range(3):
        t = 2 * math.pi * k / 3
        a.line([(130 + math.cos(t) * 26, 130 + math.sin(t) * 26), (130 + math.cos(t) * 126, 130 + math.sin(t) * 126)], "#6d7377", 7)
        a.line([(130 + math.cos(t) * 26, 128 + math.sin(t) * 26), (130 + math.cos(t) * 126, 128 + math.sin(t) * 126)], "#c0c6ca", 1.5)
    img.put("wm_boden", a)


def felder():
    a = Art(560, 120, "#24303a", 3)                                                  # Waschmaschine: Knopf bei x = 330, Tasten rechts, Münzen ganz rechts
    a.grad("#2c3a46", "#1e2830")
    a.rect(6, 6, 554, 114, None, 5, "#51636f", 1)
    cx, cy = 300, 64
    for k, t in enumerate(("aus", "90", "60", "40", "30", "kalt", "fein", "Wolle", "kurz")):
        an = math.radians(-90 + k * 40)
        x, y = cx + math.cos(an) * 47, cy + math.sin(an) * 43
        a.line([(cx + math.cos(an) * 31, cy + math.sin(an) * 31), (cx + math.cos(an) * 36, cy + math.sin(an) * 36)], "#e8eef0", 1.5)
        a.text(x + (4 if math.cos(an) > 0.2 else -4 if math.cos(an) < -0.2 else 0), y, t, "sb", 13, "#e8eef0" if k else "#ff9a6a", "mm")
    for k, t in enumerate(("Start", "Vorw.", "Spülen", "Tür")):
        a.text(386 + k * 32, 92, t, "m", 11, "#b8c6ce", "mm")
    a.text(434, 26, "bitte erst Münzen", "m", 13, "#b8c6ce", "mm")
    a.text(532, 24, "4,00", "b", 20, "#ffd060", "mm")
    a.text(84, 24, "I  Vorwäsche   II  Hauptwäsche", "m", 11, "#b8c6ce", "mm")
    a.text(192, 34, "Kraftwerk 7", "xi", 19, "#e8eef0", "mm")
    a.greek(165, 52, 222, 104, "#6d8290", 3)
    img.put("wm_feld", a.age(0.12))
    a = Art(560, 120, "#d8d6cf", 4)                                                  # Trockner
    a.grad("#e2e0d8", "#c4c2ba")
    a.rect(0, 100, 560, 120, "#c8582a")
    for k, t in enumerate(("heiß", "warm", "schonend")):
        a.oval(210 + k * 56, 44, 16, 16, None, "#6a6a66", 1.5)
        a.text(210 + k * 56, 76, t, "sb", 14, "#33353a", "mm")
    a.text(86, 40, "Trockner 15 min", "xi", 24, "#33353a", "mm")
    a.greek(24, 62, 146, 86, "#8a8a84", 3)
    a.text(500, 26, "2,00", "b", 24, "#c02a1a", "mm")
    img.put("tr_feld", a.age(0.15))
    a = Art(640, 64, "#ffffff", 5)
    for k in range(10):
        a.rect(k * 64, 0, k * 64 + 64, 64, "#f2f0e8")
        a.oval(k * 64 + 32, 32, 29, 29, "#2a5f8a")
        a.text(k * 64 + 32, 32, str(k + 1), "b", 44, "#ffffff", "mm")
    img.put("nummern", a)
    a = Art(400, 110, "#f5c52a", 6)
    a.grad("#ffd84a", "#eaa81c")
    a.text(200, 46, "Waschmittel", "lobster", 60, "#1f4a7a", "mm")
    a.text(200, 88, "Nummer drücken, Münze rein", "sb", 20, "#1f4a7a", "mm")
    for k in range(8):
        a.oval([20, 44, 26, 372, 384, 356, 60, 338][k], [30, 18, 80, 24, 66, 92, 92, 14][k], 7 + k % 3 * 3, 7 + k % 3 * 3, "#fff2b8")
    img.put("automat_kopf", a)
    a = Art(220, 300, "#2f353b", 7)                                                  # Geldwechsler
    a.rect(12, 12, 208, 74, "#f0c030", 5)
    a.text(110, 43, "Wechselgeld", "b", 40, "#1c1e20", "mm", 180)
    a.text(110, 100, "Scheine 5, 10, 20", "sb", 20, "#e8eaec", "mm")
    a.poly([(100, 114), (120, 114), (110, 126)], "#f0c030")
    a.text(110, 196, "gibt nur Münzen", "m", 17, "#aab2b8", "mm")
    a.text(110, 286, "keine Fremdwährung", "m", 13, "#8a9298", "mm")
    img.put("wechsler", a.age(0.12))


def spiegel():
    """Was der Spiegel zeigt: verschwommen die andere Seite des Ladens, Fenster, Lampen, Regal; nach unten dunkler."""
    a = Art(300, 380, "#8f8a84", 8)
    a.grad("#b9b2a8", "#7d766e", (0, 0, 300, 250))
    a.rect(0, 0, 300, 44, "#c9c4bc")                                                 # Decke
    a.poly([(0, 250), (300, 235), (300, 380), (0, 380)], "#3f3a38")                  # Boden
    for k in range(6):
        a.line([(150 + (k - 2.5) * 40, 240), (150 + (k - 2.5) * 130, 380)], "#6a645f", 8)
    a.rect(16, 86, 92, 210, "#dfe9ee")                                               # Fenster
    a.rect(50, 86, 56, 210, "#4a443e")
    a.rect(104, 74, 146, 246, "#4a3528")                                             # Tür
    a.rect(110, 90, 140, 170, "#cfdce2")
    a.rect(196, 96, 296, 246, "#5a4332")                                             # Regal
    r = random.Random(5)
    for y in range(3):
        for x in range(9):
            a.rect(201 + x * 10.5, 108 + y * 46, 209 + x * 10.5, 136 + y * 46, r.choice(["#c9a04a", "#8a3a4a", "#d8d2c4", "#3f6a7a", "#a87a90"]))
    blur(a, 4.5)
    a.soft(lambda d: d.ellipse([120 * SS, 14 * SS, 190 * SS, 60 * SS], fill=255), 9, 0.8)("#fff0cc")
    a.soft(lambda d: d.polygon([(200 * SS, 0), (262 * SS, 0), (90 * SS, 380 * SS), (28 * SS, 380 * SS)], fill=255), 10, 0.13)("#ffffff")
    a.soft(lambda d: d.rectangle([0, 0, 7 * SS, 380 * SS], fill=255), 5, 0.5)("#e4f0f2")
    img.put("spiegel", a)


def schirme():
    for i in range(2):                                                               # Laptops
        a = Art(320, 200, "#20242c", i)
        if i == 0:
            landscape(a, (0, 0, 320, 200), "berge", 77)
            a.rect(40, 34, 214, 140, "#f4f5f6", 5)
            a.rect(40, 34, 214, 48, "#d4d8dc", 5)
            a.greek(52, 60, 200, 128, "#6a7278", 4)
        else:
            a.grad("#3a2458", "#c8587a")
            for k in range(5):
                a.oval(250 - k * 30, 60 + k * 22, 60 - k * 9, 60 - k * 9, mix("#f0a050", "#3a2458", k / 5))
        a.rect(0, 184, 320, 200, "#14161a")
        for k in range(7):
            a.rect(106 + k * 16, 187, 117 + k * 16, 197, ["#e8503a", "#3a9ae8", "#48b858", "#f0b030", "#9a5ae0", "#e8e8e8", "#30b8b0"][k], 2)
        img.put("laptop%d" % i, a)
    a = Art(320, 180, "#5ab0e0", 9)                                                  # Spiel: ein Funke schwebt über Plattformen
    a.grad("#3a2a5c", "#e88a5a")
    for x, y in ((40, 34), (150, 22), (250, 44)):
        for k in range(4):
            a.oval(x + k * 11, y - (k % 2) * 5, 11, 9, "#c87a8a")
    for x, y, w in ((0, 150, 110), (134, 128, 60), (216, 150, 104), (96, 92, 44), (240, 84, 50)):
        a.rect(x, y, x + w, 180 if y > 140 else y + 14, "#2a2440")
        a.rect(x, y, x + w, y + 5, "#7a5ac0")
    for x, y in ((108, 78), (122, 78), (254, 70), (268, 70), (160, 112)):
        a.poly([(x, y - 7), (x + 5, y), (x, y + 7), (x - 5, y)], "#6ae0c0")
    a.oval(157, 69, 10, 11, "#f0e0a0")
    a.rect(152, 65, 155, 70, "#20202a")
    a.rect(160, 65, 163, 70, "#20202a")
    a.text(10, 14, "PUNKTE 0480", "b", 17, "#ffffff", "lm")
    a.text(310, 14, "x3", "b", 17, "#ffffff", "rm")
    img.put("spiel", a)
    a = Art(170, 350, "#1b1d20", 10)                                                 # offenes Handy: Akku, Platine, Schrauben, Flachbandkabel
    a.rect(4, 4, 166, 346, "#3a3f44", 14)
    a.rect(14, 14, 156, 120, "#1f4a3a", 5)
    r = random.Random(8)
    for k in range(22):
        x, y = r.uniform(18, 136), r.uniform(18, 108)
        w, h = r.choice([(14, 14), (8, 5), (20, 12), (5, 8)])
        a.rect(x, y, min(x + w, 153), min(y + h, 117), r.choice(["#15181a", "#b8bcc0", "#c9a040", "#2a2e32"]), 1)
    a.rect(26, 134, 118, 282, "#16181a", 4, "#5a6066", 1)
    a.text(72, 180, "3.200 mAh", "b", 18, "#c8ccd0", "mm")
    a.greek(38, 200, 106, 250, "#7a8086", 4)
    a.poly([(126, 116), (146, 116), (146, 290), (126, 290)], "#c98a30")
    a.rect(20, 294, 150, 336, "#24282c", 4)
    a.oval(120, 314, 14, 14, "#4a4f54", "#8a9096", 1.5)
    for x, y in ((12, 126), (158, 126), (12, 288), (158, 288), (12, 340), (158, 340)):
        a.oval(x, y, 3.4, 3.4, "#d0d4d8")
    img.put("handy_innen", a)


def huellen():
    pal = [("#e4566a", "#f8c0c8"), ("#1f3a5c", "#e8b040"), ("#2f8a6a", "#e8f0d8"), ("#1c1c20", "#6a6e76"), ("#f0b840", "#c8502a"), ("#7a5ac0", "#e4d8f8"), ("#dfe3e6", "#4a90c0"), ("#8a4a2a", "#e0b080")]
    for i, (c, k) in enumerate(pal):
        a = Art(110, 220, c, i)
        r = random.Random(40 + i)
        if i == 0:
            for q in range(26):
                a.oval(r.uniform(0, 110), r.uniform(50, 220), 7, 7, k)
        elif i == 1:
            for q in range(6):
                a.poly([(0, 90 + q * 24), (55, 70 + q * 24), (110, 90 + q * 24), (110, 98 + q * 24), (55, 78 + q * 24), (0, 98 + q * 24)], k)
        elif i == 2:
            for q in range(12):
                flower(a, r.uniform(8, 102), r.uniform(66, 214), 13, k)
        elif i == 3:
            for q in range(30):
                a.line([(0, 8 + q * 8), (110, -20 + q * 8)], "#2c2c32", 2)
        elif i == 4:
            for q in range(6):
                a.oval(55, 170, 78 - q * 13, 78 - q * 13, [k, c][q % 2])
        elif i == 5:
            a.grad(c, "#e87ab0")
            for q in range(20):
                a.oval(r.uniform(0, 110), r.uniform(0, 220), 1.6, 1.6, "#ffffff")
        elif i == 6:
            landscape(a, (0, 60, 110, 220), "meer", 3)
        a.rect(12, 10, 52, 56, dark(c, 0.55), 9)
        for x, y in ((24, 23), (40, 23), (24, 43)):
            a.oval(x, y, 6.5, 6.5, "#0c0d10", "#8a9096", 1.2)
        img.put("huelle%d" % i, a)


def kartons():
    """Schachteln für Haushaltswaren, Fahrradschläuche und Zubehör, Teller mit Rand, Dosen-Etiketten."""
    r = random.Random(3)
    items = [("Bratfein 28", "Pfanne", "#c8402a", "pfanne"), ("Großer Pott", "Topf 5 Liter", "#2a5a7a", "topf"), ("Klirr", "6 Wassergläser", "#4aa0b8", "glas"), ("Wachsweich", "Duftkerze Vanille", "#d8a860", "kerze"),
             ("Heller Kopf", "LED, warm, 2 Stück", "#f0c028", "birne"), ("Teekessel Rudi", "pfeift", "#8a3a5a", "kessel"), ("Fix & Fest", "Schrauben, 120 Teile", "#3a4148", "werk"), ("Tante Käthe", "Kaffeeservice", "#6a9a6a", "tasse")]
    for i, (n, s, c, k) in enumerate(items):
        a = Art(260, 200, c, i)
        a.grad(light(c, 0.12), dark(c, 0.12))
        a.oval(178, 118, 74, 74, light(c, 0.72))
        a.text(14, 32, n, ["b", "right", "lobster", "abril"][i % 4], 40, "#ffffff", "lm", 232)
        a.text(14, 62, s, "sb", 20, "#ffffff", "lm", 110)
        a.greek(14, 150, 84, 186, light(c, 0.5), 3)
        x, y, d = 178, 122, dark(c, 0.55)
        if k in ("pfanne", "topf", "kessel"):
            if k == "pfanne":
                a.oval(x, y, 44, 44, "#2a2c2f", "#6a6e72", 4)
                a.rect(x - 90, y - 7, x - 44, y + 7, "#2a2c2f", 5)
            else:
                a.rect(x - 42, y - 18, x + 42, y + 38, "#aab2b8", 8)
                a.rect(x - 46, y - 24, x + 46, y - 16, "#7a8288", 3)
                a.oval(x, y - 32, 8, 7, "#3a3e42")
                a.rect(x - 56, y - 8, x - 42, y + 2, "#5a6066", 3)
                a.rect(x + 42, y - 8, x + 56, y + 2, "#5a6066", 3)
        elif k == "glas":
            for q in (-1, 0, 1):
                a.poly([(x + q * 34 - 14, y - 30), (x + q * 34 + 14, y - 30), (x + q * 34 + 11, y + 32), (x + q * 34 - 11, y + 32)], "#d4ecf4")
                a.rect(x + q * 34 - 12, y, x + q * 34 + 12, y + 28, "#8ac8dc")
        elif k == "kerze":
            a.rect(x - 24, y - 16, x + 24, y + 42, "#f6ecd4", 4)
            a.poly([(x - 7, y - 24), (x, y - 50), (x + 7, y - 24)], "#f0902a")
        elif k == "birne":
            a.ball(x, y - 10, 32, 34, "#fff4c0", 0.5)
            a.rect(x - 13, y + 20, x + 13, y + 44, "#9aa0a6", 3)
        elif k == "werk":
            for q in range(14):
                qx, qy = x - 48 + r.random() * 96, y - 40 + r.random() * 80
                a.line([(qx, qy), (qx + 14, qy + 10)], "#5a6268", 4)
                a.oval(qx, qy, 5, 5, "#8a9298")
        else:
            a.oval(x, y + 28, 50, 12, "#ffffff")
            a.poly([(x - 34, y - 20), (x + 34, y - 20), (x + 20, y + 26), (x - 20, y + 26)], "#ffffff")
            a.arc(x + 34, y - 2, 13, -90, 90, "#ffffff", 6)
        img.put("haus%d" % i, a.age(0.08))
    for i, (z, c) in enumerate((("28", "#c8402a"), ("26", "#2a6a9a"), ("20", "#3a8a4a"))):
        a = Art(160, 120, c, i)
        a.rect(0, 0, 160, 30, "#f4f2ea")
        a.text(80, 16, "Luftikus", "right", 27, c, "mm")
        a.oval(44, 76, 32, 32, None, "#1c1c1e", 9)
        a.text(112, 66, z, "b", 54, "#ffffff", "mm")
        a.text(112, 102, "Zoll Schlauch", "sb", 14, "#ffffff", "mm")
        img.put("schlauch%d" % i, a.age(0.1))
    for i, (bg, c) in enumerate((("#f4f1e8", "#2a5a8a"), ("#f0e4cc", "#c0603a"), ("#e8eee8", "#4a7a5a"))):
        a = Art(180, 180, bg, i)
        for q in range(24 if i == 0 else 16):
            t = 2 * math.pi * q / (24 if i == 0 else 16)
            if i == 0:
                a.oval(90 + math.cos(t) * 74, 90 + math.sin(t) * 74, 6, 6, c)
            elif i == 1:
                flower(a, 90 + math.cos(t) * 72, 90 + math.sin(t) * 72, 13, c, 5, "#e8c060")
        a.oval(90, 90, 88, 88, None, c, 3 if i != 2 else 9)
        a.oval(90, 90, 56, 56, None, mix(bg, "#000000", 0.18), 1.5)
        a.soft(lambda d: d.ellipse([36 * SS, 36 * SS, 144 * SS, 144 * SS], fill=255), 6, 0.10)("#8a8478")
        img.put("teller%d" % i, a)
    a = Art(480, 90, "#e8e2d0", 12)
    for k, (t, c) in enumerate((("Kaffee", "#6a3a22"), ("Zucker", "#2a6a8a"), ("Mehl", "#b0482a"), ("Tee", "#3f6a3a"))):
        a.rect(k * 120, 0, k * 120 + 120, 90, light(c, 0.05))
        a.rect(k * 120 + 12, 14, k * 120 + 108, 76, "#f4ead0", 10)
        a.text(k * 120 + 60, 46, t, "lobster", 34, c, "mm", 86)
    img.put("dosen", a.age(0.15))


ALL = [trommel, felder, spiegel, schirme, huellen, kartons]
