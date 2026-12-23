"""Einrichtung für Supermarkt, Kiosk und Späti (Auftrag 64): Obststand, Kassenband, Einkaufswagen, Zeitungen, Tabak, Pfand, Kästen, Kleinkram.
Alle Namen erfunden."""
import functools
import math
import os

import numpy as np
from PIL import ImageFont
from shapely.geometry import Polygon, box as sbox

import shopkit
from shopkit import Shop, mix, rot, rrect, seed
import shopfood_goods as G
from shopfood_goods import Pen, item
from shopfood_cool import extrude, grille

STEEL = "#b9bec2"
HAND = os.path.join(os.path.dirname(os.path.abspath(__file__)), "shop_fonts", "hand.ttf")
CARDS = [("Boskop", "1,99", "kg"), ("Zitronen", "0,45", "Stück"), ("Orangen", "2,49", "kg"), ("Tomaten", "2,99", "kg"), ("Gurken", "0,79", "Stück"), ("Paprika", "3,49", "kg"),
         ("Kopfsalat", "1,19", "Stück"), ("Bananen", "1,49", "kg"), ("Zwiebeln", "0,99", "kg"), ("Kartoffeln", "1,29", "kg"), ("Granny", "2,29", "kg")]
PACKS = [("#a3241f", "#f3e6c8", "Dampfer"), ("#20406e", "#e8edf2", "Kontor"), ("#e9e4d6", "#8c2a20", "Leyhof"), ("#23574a", "#e2c36a", "Nordwest"), ("#d9a72c", "#2a2118", "Wüstwind"),
         ("#1b1c1f", "#c9ccd0", "Schwarz"), ("#7b2d58", "#f0d6e4", "Rosalie"), ("#d8dde0", "#2c5fa0", "Polar")]


class Card(Pen):
    """Wie Pen, dazu Handschrift („hand“) aus den Ladenschriften."""

    def text(self, x0, y0, x1, y1, t, font="sans", c="#222222", stroke=0, sc=None):
        if font != "hand":
            return super().text(x0, y0, x1, y1, t, font, c, stroke, sc)
        k = G.SS
        size = int((y1 - y0) * k * 1.25)
        while True:
            f = ImageFont.truetype(HAND, size)
            a, b, w, h = self.d.textbbox((0, 0), t, font=f)
            if (w - a <= (x1 - x0) * k and h - b <= (y1 - y0) * k) or size < 8:
                break
            size = int(size * 0.94)
        self.d.text(((x0 + x1) / 2 * k - (a + w) / 2, (y0 + y1) / 2 * k - (b + h) / 2), t, font=f, fill=c)


def cells(s):
    for k, (n, pr, unit) in enumerate(CARDS):                       # handgeschriebene Preiskarten
        with Card(s, "m_karte_%d" % k, 100, 66, ["#fffbe8", "#fdf3c0", "#ffffff"][k % 3]) as p:
            p.rect(2, 2, 98, 64, None, 4, "#3a7a36", 1.6)
            p.text(6, 5, 94, 28, n, "hand", "#23301f")
            p.text(8, 28, 68, 62, pr, "hand", "#b3231f")
            p.text(68, 44, 95, 60, unit, "hand", "#444444")
    for k, (a, b, t) in enumerate(PACKS):
        with Card(s, "m_pack_%d" % k, 40, 62, a) as p:
            p.rect(0, 0, 40, 13, mix255(a, "#ffffff", 0.25))
            p.ell(20, 27, 10, 8, b)
            p.text(3, 20, 37, 34, t, ["jugend", "script", "serif"][k % 3], a if k != 2 else "#e9e4d6")
            p.rect(0, 40, 40, 62, "#f0ede4")
            p.fine(4, 44, 32, 4, "#1c1c1c", 4.3)
    with Card(s, "m_presse", 420, 70, "#16335c") as p:
        p.text(20, 6, 260, 64, "Presse", "jugend", "#ffffff")
        p.text(270, 20, 408, 50, "täglich frisch gedruckt", "sans", "#ffd35a")
    with Card(s, "m_tabak", 420, 46, "#2b1a12") as p:
        p.text(16, 4, 260, 42, "Tabakwaren", "jugend", "#e9c987")
        p.rect(352, 6, 406, 40, "#e9e4d6", 17)
        p.text(358, 10, 400, 36, "ab 18", "condensed", "#a3241f")
    with Card(s, "m_pfand", 300, 120) as p:
        p.grad("#2f8f4e", "#176038")
        p.text(16, 8, 204, 84, "Pfand", "brush", "#ffffff", 1.5, "#0d3f22")
        p.text(20, 88, 200, 110, "Flaschen und Dosen", "round", "#d7f3c5")
        for k in range(3):                                          # drei Pfeile im Kreis
            a = k * 120
            p.arc(248, 58, 32, a, a + 84, "#d7f3c5", 9)
            e = math.radians(a + 84)
            x, y = 248 + 32 * math.cos(e), 58 + 32 * math.sin(e)
            t, n = (-math.sin(e), math.cos(e)), (math.cos(e), math.sin(e))
            p.poly([(x + n[0] * 14, y + n[1] * 14), (x - n[0] * 14, y - n[1] * 14), (x + t[0] * 18, y + t[1] * 18)], "#d7f3c5")
    with Card(s, "m_pfand_schirm", 150, 100, "#0d2a3a") as p:
        p.text(8, 8, 142, 30, "Bitte Flasche einlegen", "round", "#bfe9ff")
        p.text(8, 38, 92, 66, "14 Stück", "condensed", "#ffffff")
        p.text(8, 68, 92, 94, "3,50 €", "condensed", "#7df08a")
        p.rect(100, 52, 142, 92, "#2fa352", 6)
        p.text(104, 62, 138, 82, "BON", "condensed", "#ffffff")
    with Card(s, "m_backen", 420, 80) as p:
        p.rect(0, 0, 420, 80, "#5a3a22")
        for k in range(8):
            p.rect(0, k * 10 + 9, 420, k * 10 + 10, "#4b2f1a")
        p.text(20, 6, 290, 74, "Backstübchen", "script", "#ffe7b8")
        p.text(300, 26, 408, 54, "ab 6 Uhr ofenwarm", "hand", "#f3cf94")
    with Card(s, "m_lotto", 260, 360) as p:
        p.grad("#f6c422", "#e07b12")
        p.burst(130, 150, 330, 28, "#f9d75c")
        p.text(14, 12, 246, 78, "Jecke Sechs", "brush", "#b3151f", 2, "#fff4cf")
        for k, (x, y, c) in enumerate(((70, 130, "#c8202a"), (130, 112, "#1f5fae"), (192, 134, "#2b8a43"), (84, 194, "#7a2f8f"), (146, 180, "#d85a12"), (200, 200, "#1b1c1f"))):
            p.ell(x, y, 29, 29, "#ffffff")
            p.ell(x, y, 26, 26, c)
            p.ell(x, y, 15, 15, "#ffffff")
            p.text(x - 11, y - 10, x + 11, y + 10, ["7", "11", "19", "23", "33", "48"][k], "condensed", "#1b1c1f")
        p.rect(24, 250, 236, 306, "#b3151f", 8)
        p.text(34, 254, 226, 302, "4 Mio. €", "condensed", "#ffffff")
        p.text(20, 314, 240, 348, "Annahme bis 19 Uhr · ab 18", "round", "#5a2606")
    with Card(s, "m_los", 80, 110) as p:
        p.grad("#c23b9a", "#6a1f78")
        p.text(5, 6, 75, 34, "Rubbel-\nfritz", "brush", "#ffe14a")
        for k in range(6):
            p.rect(8 + (k % 3) * 22, 42 + (k // 3) * 24, 27 + (k % 3) * 22, 62 + (k // 3) * 24, "#c9ccd0", 3)
        p.text(8, 92, 72, 107, "1 €", "condensed", "#ffffff")
    with Card(s, "m_schein", 60, 84, "#fffdf4") as p:
        p.rect(0, 0, 60, 14, "#d85a12")
        for k in range(49):
            x, y = 5 + (k % 7) * 7.2, 19 + (k // 7) * 7.2
            p.rect(x, y, x + 5.6, y + 5.6, None, 1, "#d85a12", 0.6)
        p.fine(6, 72, 46, 3, "#777777")
    for k, (t, a) in enumerate((("Obst & Gemüse", "#2f7a3a"), ("Kühlregal", "#1f6ea8"), ("Getränke", "#8c2a20"), ("Brot & Kuchen", "#9a6420"), ("Vorrat", "#4a4f8a"), ("Kasse 1", "#a3241f"))):
        with Card(s, "m_tafel_%d" % k, 360, 90, a) as p:
            p.rect(0, 74, 360, 90, mix255(a, "#000000", 0.25))
            p.text(76, 10, 348, 68, t, "round", "#ffffff")
            p.ell(38, 38, 28, 28, "#ffffff")
            if k == 0:
                p.fruit("apfel", 38, 42, 17)
            elif k == 1:
                for q in range(3):
                    c, d = math.cos(q * math.pi / 3) * 20, math.sin(q * math.pi / 3) * 20
                    p.line([(38 - c, 38 - d), (38 + c, 38 + d)], a, 4)
            elif k == 2:
                p.rect(32, 14, 44, 30, a, 2)
                p.rect(26, 28, 50, 62, a, 5)
            elif k == 3:
                p.ell(38, 38, 21, 13, "#c98a3c")
                for q in (-9, 0, 9):
                    p.line([(38 + q - 3, 31), (38 + q + 3, 45)], "#f0cf94", 2.5)
            elif k == 4:
                p.rect(24, 20, 52, 57, a, 3)
                p.rect(24, 28, 52, 46, "#ffd35a")
            else:
                p.rect(20, 28, 56, 50, a, 3)
                p.text(24, 30, 52, 48, "€", "condensed", "#ffffff")
    with Card(s, "m_angebot", 170, 120, "#ffe14a") as p:
        p.rect(3, 3, 167, 117, None, 5, "#c0211c", 4)
        p.text(12, 8, 158, 44, "KNALLER!", "condensed", "#c0211c")
        p.text(12, 46, 120, 108, "9,99", "condensed", "#1b1c1f")
        p.text(122, 66, 160, 104, "Kiste\n+ Pfand", "sans", "#1b1c1f")
    with Card(s, "m_schirm", 180, 120, "#10202c") as p:
        p.rect(0, 0, 180, 20, "#a3241f")
        p.text(6, 2, 110, 18, "Kasse 1", "round", "#ffffff")
        for k in range(5):
            p.rect(8, 28 + k * 11, 60 + (k * 23) % 40, 33 + k * 11, "#8fb0c2")
            p.rect(150, 28 + k * 11, 172, 33 + k * 11, "#8fb0c2")
        p.text(60, 86, 174, 116, "17,38 €", "condensed", "#7df08a")
    with Card(s, "m_nasch", 260, 60) as p:
        p.grad("#e8457c", "#b01d55")
        p.text(10, 4, 250, 56, "Naschstation", "script", "#fff2b0", 1, "#7a0f38")
    with Card(s, "m_kaffee", 160, 90) as p:
        p.grad("#3a2418", "#1d110a")
        p.text(8, 6, 152, 52, "Wachmacher", "script", "#f0cf94")
        p.text(20, 56, 140, 80, "Kaffee 1,80 · Kakao 2,00", "round", "#e9dcc6")
    with Card(s, "m_kasten_mate", 250, 100, "#f0c02a") as p:
        p.rect(5, 5, 245, 95, None, 6, "#23574a", 4)
        p.text(16, 12, 234, 66, "Eulenmate", "jugend", "#23574a")
        p.text(50, 68, 200, 88, "20 × 0,5 l MEHRWEG", "condensed", "#7a3a10")
    with Card(s, "m_kasten_wasser", 250, 100, "#e7f4fa") as p:
        p.rect(5, 5, 245, 95, None, 6, "#1f6ea8", 4)
        p.text(16, 12, 234, 66, "Siebenquell", "serif", "#123f63")
        p.text(50, 68, 200, 88, "12 × 0,7 l MEHRWEG", "condensed", "#1f6ea8")
    with Card(s, "m_kasten_nacht", 250, 100, "#13253f") as p:
        p.rect(5, 5, 245, 95, None, 6, "#e2b64a", 4)
        p.text(16, 12, 234, 66, "Nachtfähre", "script", "#f4ead0")
        p.text(50, 68, 200, 88, "20 × 0,5 l MEHRWEG", "condensed", "#e2b64a")

    for k, (t, pr) in enumerate((("Hausbrot", "3,20"), ("Stange", "1,10"), ("Brötchen", "0,35"), ("Kasten", "2,49"))):
        with Card(s, "m_preis_%d" % k, 90, 55, "#23211d") as p:
            p.rect(2, 2, 88, 53, None, 3, "#8a6a3a", 1.5)
            p.text(6, 5, 84, 24, t, "hand", "#efe6d0")
            p.text(12, 25, 78, 51, pr, "hand", "#ffd35a")
    with Card(s, "m_feuer", 160, 42, "#1b1c1f") as p:
        p.text(6, 3, 110, 39, "Fünkchen", "brush", "#ffb52e")
        p.text(112, 8, 154, 34, "1,50", "condensed", "#ffffff")


def mix255(a, b, t):
    return tuple(int(v * 255) for v in mix(a, b, t))


def card(p, k, at, turn=None, s=1.0):
    """Preiskarte auf einem Stab, der im Kistenboden steckt. `at` = Fuß des Stabs."""
    t = np.eye(3) if turn is None else turn
    a = np.asarray(at, float)
    p.rod("stahl", a, a + t @ np.array([0, 0.150, 0]), 0.0016, "#8d9296", sides=4, cap=False)
    c = a + t @ np.array([0, 0.155, 0.0022])
    p.box("papier", c, (0.112 * s, 0.076 * s, 0.0024), "#e9e4d2", n=0, turn=t)
    p.label("m_karte_%d" % k, c + t @ np.array([0, 0, 0.0016]), (0.110 * s, 0.0726 * s), turn=t)


# --------------------------------------------------------------------------------------------------- Obst und Gemüse
def kartoffel(p, l, at, turn, rng):
    p.blob("leder", at, (0.046, 0.028, 0.034), mix("#b08a4e", "#8f6a38", rng.random()), rough=0.10, name=str(at), seg=7, rings=4, turn=turn)


def fill(p, kind, rng, front):
    """Kiste (0,5 x 0,32) mit Ware füllen: dunkler Grund und eine unregelmäßige Lage obenauf."""
    base = {"apfel": "#5d1a14", "granny": "#4b6a1c", "zitrone": "#a5830f", "orange": "#a0540c", "tomate": "#6e160e", "gurke": "#1d3a14", "paprika": "#651410", "paprika_gelb": "#9a6a0a",
            "salat": "#2f5320", "banane": "#8a6b12", "zwiebel": "#7a4a1c", "kartoffel": "#4d3820"}[kind]
    p.box("matt", (0, 0.036, 0), (0.488, 0.060, 0.308), base, n=0)
    y = 0.040
    grid = {"apfel": (6, 4), "granny": (6, 4), "orange": (6, 4), "zitrone": (7, 3), "tomate": (6, 4), "gurke": (2, 6), "paprika": (5, 4), "paprika_gelb": (5, 4), "salat": (3, 2), "banane": (3, 2),
            "zwiebel": (6, 4), "kartoffel": (6, 4)}[kind]
    nx, nz = grid
    for i in range(nx):
        for j in range(nz):
            x = -0.236 + 0.472 * (i + 0.5) / nx + float(rng.uniform(-0.006, 0.006))
            z = -0.146 + 0.292 * (j + 0.5) / nz + float(rng.uniform(-0.005, 0.005))
            h = y + float(rng.uniform(-0.010, 0.003))
            yaw = float(rng.uniform(0, 360))
            l = 1 if front and j >= nz - 2 or kind == "zwiebel" and j == nz - 1 else 0
            if kind == "apfel":
                G.apfel(p, l, at=(x, h, z), turn=rot(yaw, float(rng.uniform(-25, 25))))
            elif kind == "granny":
                G.apfel(p, l, "#7fa82c", "#b9cf4c", at=(x, h, z), turn=rot(yaw, float(rng.uniform(-25, 25))))
            elif kind == "orange":
                G.orange(p, l, at=(x, h, z))
            elif kind == "zitrone":
                G.zitrone(p, l, at=(x, h, z), turn=rot(float(rng.uniform(-40, 40)) + 90 * (j % 2)))
            elif kind == "tomate":
                G.tomate(p, l, at=(x, h + 0.008, z), turn=rot(yaw, float(rng.uniform(-18, 18))))
            elif kind == "gurke":
                G.gurke(p, 0, at=(x * 0.86, h + 0.004, z), turn=rot(float(rng.uniform(-4, 4))))
            elif kind in ("paprika", "paprika_gelb"):
                G.paprika(p, 1 if j == nz - 1 else 0, at=(x, h + 0.030, z - 0.03), turn=rot(yaw % 100 - 50, 62), a="#c4201a" if kind == "paprika" else "#eaa512")
            elif kind == "zwiebel":
                G.zwiebel(p, l, at=(x, h + 0.004, z), turn=rot(yaw, float(rng.uniform(-16, 16))))
            elif kind == "kartoffel":
                kartoffel(p, l, (x, h + 0.022, z), rot(yaw), rng)
            elif kind == "salat":
                p.include(item("salatkopf", 0), (x, h, z), rot(yaw), 0.98)
            elif kind == "banane":
                p.include(item("banane", 1), (x, h + 0.018, z), rot(float(rng.uniform(-14, 14))))


def obststand(name, kinds, cards):
    """Schräge Holzauslage, 1 m breit, vier Kisten in zwei Stufen. Rückseite z = −0,36, Vorderkante +0,42, 1,02 m hoch."""
    p = Shop(name, ao=0.22, split=0.3)
    p.wear = 0.67
    prof = Polygon([(-0.36, 0.0), (0.36, 0.0), (0.40, 0.50), (0.06, 0.645), (0.06, 0.755), (-0.28, 0.90), (-0.30, 1.02), (-0.36, 1.02)])
    for x in (-0.5, 0.476):
        extrude(p, "kiefer", prof, x, x + 0.024, "#8a5f36", bevel=0.003)
    for k in range(4):                                              # Front aus Brettern, leicht verschieden
        y = 0.095 + k * 0.103
        a = math.degrees(math.atan2(0.04, 0.50))
        p.box("kiefer", (0, y + 0.05, 0.362 + (y + 0.05) * 0.08 - 0.004), (0.954, 0.099, 0.020), ["#a5763f", "#97693a", "#ad7e47", "#9c6e3c"][k], bevel=0.003, turn=rot(0, a))
    p.box("matt", (0, 0.045, 0.335), (0.95, 0.09, 0.016), "#15120f", n=0)
    p.box("kiefer", (0, 0.51, -0.352), (0.954, 1.0, 0.014), "#6e4a2a", n=0)
    p.box("kiefer", (0, 1.005, -0.335), (1.0, 0.030, 0.050), "#a5763f", bevel=0.005)
    rng = seed(name)
    a = 23.1
    for row, (zc, yc) in enumerate(((0.230, 0.5725), (-0.110, 0.8275))):
        t = rot(0, a)
        p.place((0, yc - 0.0125, zc), t)
        p.box("kiefer", (0, 0, 0), (0.954, 0.016, 0.352), "#7a5430", n=0)
        p.box("kiefer", (0, 0.014, 0.174), (0.954, 0.044, 0.016), "#a5763f", bevel=0.003)
        p.place()
        for s in (0, 1):
            k = row * 2 + s
            at = np.array([-0.2385 + 0.477 * s, yc - 0.0125, zc]) + t @ np.array([0, 0.0082, -0.002])
            p.place(at, t @ rot(float(rng.uniform(-0.6, 0.6))))
            q = Shop("kiste" + str(k) + name, ao=0.0)
            G.steige(q, 0.468, 0.085, 0.318, label=row == 0, fine=False)
            p.include(q)
            p.place(at + t @ np.array([0, 0, 0]), t)
            f = Shop(name + kinds[k], ao=0.0)
            fill(f, kinds[k], rng, row == 0)
            p.include(f, (0, 0, 0), None, 0.94)
            p.place()
            card(p, cards[k], at + t @ np.array([(-0.10, 0.12, 0.08, -0.13)[k], 0.03, -0.12]), rot(float(rng.uniform(-9, 9)), -10))
    p.solid((0, 0.30, 0.02), (1.0, 0.60, 0.80))
    p.solid((0, 0.55, -0.15), (1.0, 1.0, 0.42))
    return p


# --------------------------------------------------------------------------------------------------- Kasse
def kassenband():
    """Kassentisch 2,3 m: links Band, Mitte Scanner, rechts Ablage. Kundenseite +z, 0,86 m hoch. Punkt „kasse“ = Platte für die Kasse."""
    p = Shop("kassenband", ao=0.2, split=0.3)
    p.wear = 0.67
    p.fett = 0.33
    H = 0.86
    p.box("matt", (0, 0.05, 0), (2.24, 0.10, 0.52), "#141518", n=0)
    p.box("matt", (0, 0.42, -0.02), (2.27, 0.70, 0.54), "#2a2c2f", n=0)
    p.glow = 0.045
    p.tint = True
    for k in range(3):
        p.box("lack", (-0.765 + k * 0.765, 0.43, 0.265), (0.757, 0.64, 0.022), "#7a241c", n=0)
    p.tint = False
    p.box("blech", (-1.1505, 0.43, 0), (0.022, 0.66, 0.55), "#3a3d41", n=0)
    p.box("blech", (1.1505, 0.43, 0), (0.022, 0.66, 0.55), "#3a3d41", n=0)
    p.glow = 0.0
    p.box("gummi", (0, 0.135, 0.283), (2.32, 0.07, 0.018), "#1a1b1d", bevel=0.006)
    p.box("stahl", (0, 0.795, 0.283), (2.32, 0.10, 0.040), STEEL, bevel=0.008, n=2)
    p.box("stahl", (0, H - 0.004, 0.300), (2.32, 0.030, 0.050), STEEL, bevel=0.010, n=2)
    p.box("stahl", (0, 0.815, -0.29), (2.32, 0.09, 0.022), STEEL, bevel=0.005)
    p.glow = 0.045
    # Band
    for x in (-1.135, 0.030):
        p.lathe("stahl", [(0, -0.25), (0.024, -0.25), (0.024, 0.25), (0, 0.25)], "#8d9296", seg=12, axis="z", center=(x, H - 0.034, 0))
    p.box("gummi", (-0.5525, H - 0.022, 0), (1.165, 0.026, 0.50), "#1c1e20", bevel=0.005)
    p.box("gummi", (-0.62, H - 0.0087, 0.05), (0.006, 0.0006, 0.40), "#3a3d40", n=0)          # Naht im Band
    for z in (-0.265, 0.265):
        p.box("stahl", (-0.5525, H - 0.012, z), (1.19, 0.040, 0.030), STEEL, bevel=0.004)
    p.box("stahl", (-1.158, H - 0.030, 0), (0.014, 0.05, 0.55), STEEL, bevel=0.004)
    p.glow = 0.0
    # Warentrenner und Ware auf dem Band
    p.place((-0.86, H + 0.0035, 0.03), rot(4))
    p.box("plastik", (0, 0.004, 0), (0.030, 0.034, 0.40), "#c0211c", bevel=0.007)
    p.place()
    rng = seed("band")
    for key, x, z, a in (("tetra_milch", -0.62, 0.10, 20), ("packung_nudeln", -0.45, -0.02, -30), ("joghurt", -0.52, 0.17, 10), ("joghurt", -0.44, 0.18, 60), ("banane", -0.24, 0.06, 15), ("brot_verpackt", -0.66, -0.12, 6),
                         ("packung_keks", -1.02, 0.02, 80), ("dose_a", -1.05, 0.15, 0)):
        p.include(item(key, 2 if key != "brot_verpackt" else 1), (x, H - 0.0092, z), rot(a))
    p.glow = 0.045                                                  # große glatte Bleche ohne gerechnete Verdeckung
    # Scanner
    p.box("stahl", (0.20, H - 0.018, 0), (0.30, 0.036, 0.53), STEEL, bevel=0.004)
    p.box("lack", (0.20, H + 0.0014, 0.02), (0.24, 0.004, 0.26), "#0c0e10", n=0)
    p.glow = 1.6
    for z in (-0.03, 0.07):
        p.box("licht", (0.20, H + 0.0036, z), (0.16, 0.001, 0.004), "#ff3a2a", n=0)
    p.glow = 0.045
    p.box("lack", (0.20, H + 0.115, -0.235), (0.28, 0.23, 0.05), "#26292c", bevel=0.010, n=2)
    p.box("lack", (0.20, H + 0.120, -0.2085), (0.20, 0.13, 0.004), "#0a0b0d", n=0)
    # Ablage: schräges Blech mit Mittelleiste
    p.box("stahl", (0.755, H - 0.055, 0), (0.80, 0.012, 0.53), "#a8adb1", n=0, turn=rot(0, 0, -3))
    p.box("stahl", (0.355, H - 0.026, 0), (0.014, 0.060, 0.53), STEEL, bevel=0.003)
    p.box("stahl", (1.150, H - 0.030, 0), (0.024, 0.070, 0.55), STEEL, bevel=0.005)
    for z in (-0.268, 0.268):
        p.box("stahl", (0.755, H - 0.035, z), (0.80, 0.070, 0.012), STEEL, n=0)
    p.glow = 0.0
    p.place((0.76, H - 0.030, 0.09), rot(-14))
    p.box("plastik", (0, 0.0, 0), (0.56, 0.05, 0.014), "#3c4044", bevel=0.005)
    p.place()
    p.include(item("flasche_mate", 1), (0.98, H - 0.0625, 0.17), rot(40))
    p.include(item("tetra_saft", 1), (0.90, H - 0.0585, -0.10), rot(-70))
    # Platte für die Kasse auf der Bedienseite, Monitor am Arm
    p.box("lack", (0.60, H + 0.018, -0.36), (0.46, 0.030, 0.36), "#2b2e31", bevel=0.006)
    p.box("blech", (0.60, H - 0.10, -0.36), (0.36, 0.21, 0.26), "#1d1f21", bevel=0.004)
    p.marks["kasse"] = (0.60, H + 0.033, -0.36)
    p.tube("stahl", [(0.96, H - 0.03, -0.29), (0.96, H + 0.42, -0.29), (0.94, H + 0.46, -0.26)], 0.016, "#5b6064", sides=8)
    p.place((0.93, H + 0.50, -0.24), rot(-14, -8))
    p.box("lack", (0, 0, 0), (0.24, 0.17, 0.030), "#1a1c1e", bevel=0.007, n=2)
    p.glow = 0.7
    p.label("m_schirm", (0, 0, 0.0154), (0.215, 0.145))
    p.glow = 0.0
    p.place()
    p.solid((0, 0.43, 0), (2.32, 0.86, 0.60))
    p.solid((0.6, 0.45, -0.36), (0.46, 0.90, 0.36))
    return p


# --------------------------------------------------------------------------------------------------- Wagen und Körbe
def _wagen(p, seat=True, grip="#1f6ea8"):
    """Einkaufswagen, Griff bei +z, fährt nach −z."""
    wire, W = "#a9aeb2", 0.0032
    # Korb: oben 0,54 x 0,88, unten schmaler; vorn (−z) schmaler
    def pt(u, v, s):                                                # u = Länge 0 hinten … 1 vorn, v = Höhe 0 … 1, s = Seite
        y0, y1 = 0.46 + 0.10 * u, 0.98 - 0.06 * u
        half = (0.215 - 0.045 * u) + 0.055 * v * (1 - 0.35 * u)
        return (s * half, y0 + (y1 - y0) * v, 0.40 - 0.05 * (1 - v) - (0.80 - 0.10 * (1 - v)) * u)
    for s in (-1, 1):
        for k in range(13):
            u = k / 12
            p.rod("chrom", pt(u, 0, s), pt(u, 1, s), W, wire, sides=4, cap=False)
        for v in (0.25, 0.5, 0.75):
            p.rod("chrom", pt(0, v, s), pt(1, v, s), W, wire, sides=4, cap=False)
        p.rod("chrom", pt(0, 1, s), pt(1, 1, s), 0.0065, wire, sides=6, cap=False)
        p.rod("chrom", pt(0, 0, s), pt(1, 0, s), 0.0055, wire, sides=6, cap=False)
    for u in (0, 1):
        for v in (0, 0.33, 0.66, 1):
            p.rod("chrom", pt(u, v, -1), pt(u, v, 1), 0.0055 if v in (0, 1) else W, wire, sides=4, cap=False)
        a, b = pt(u, 0, -1), pt(u, 0, 1)
        c, d = pt(u, 1, -1), pt(u, 1, 1)
        for k in range(1, 9):
            p.rod("chrom", tuple(np.array(a) + (np.array(b) - a) * k / 9), tuple(np.array(c) + (np.array(d) - c) * k / 9), W, wire, sides=4, cap=False)
    for k in range(1, 8):
        x = -1 + 2 * k / 8
        p.rod("chrom", tuple(np.array(pt(0, 0, 1)) * (x, 1, 1)), tuple(np.array(pt(1, 0, 1)) * (x, 1, 1)), W, wire, sides=4, cap=False)
    for u in (0.33, 0.66):
        p.rod("chrom", pt(u, 0, -1), pt(u, 0, 1), W, wire, sides=4, cap=False)
    # Gestell: zwei Holme vom Griff über den Boden nach vorn, Quersteg, Rollen
    for s in (-1, 1):
        p.tube("chrom", [(s * 0.262, 1.02, 0.50), (s * 0.262, 0.98, 0.42), (s * 0.225, 0.47, 0.36), (s * 0.245, 0.17, 0.36), (s * 0.235, 0.145, 0.30), (s * 0.175, 0.145, -0.40)], 0.011, "#b4b9bd", sides=6)
        p.rod("chrom", (s * 0.178, 0.145, -0.34), (s * 0.170, 0.555, -0.26), 0.009, "#b4b9bd", sides=6)
        for z in (0.30, -0.34):
            x = s * (0.235 if z > 0 else 0.180)
            p.box("blech", (x, 0.112, z), (0.034, 0.058, 0.040), "#7c8185", bevel=0.004)
            p.lathe("gummi", [(0, -0.011), (0.050, -0.011), (0.055, -0.006), (0.055, 0.006), (0.050, 0.011), (0, 0.011)], "#2a2c2e", seg=12, axis="x", center=(x + s * 0.026, 0.055, z + 0.01))
            p.lathe("chrom", [(0, -0.016), (0.010, -0.016), (0.010, 0.016), (0, 0.016)], "#8d9296", seg=6, axis="x", center=(x + s * 0.026, 0.055, z + 0.01))
            p.rod("blech", (x, 0.088, z + 0.004), (x + s * 0.016, 0.055, z + 0.01), 0.008, "#7c8185", sides=5)
    p.rod("chrom", (-0.178, 0.145, -0.34), (0.178, 0.145, -0.34), 0.008, "#b4b9bd", sides=6)
    p.rod("chrom", (-0.235, 0.145, 0.28), (0.235, 0.145, 0.28), 0.008, "#b4b9bd", sides=6)
    p.rod("plastik", (-0.275, 1.02, 0.50), (0.275, 1.02, 0.50), 0.0165, grip, sides=8)
    p.box("plastik", (0.17, 1.018, 0.485), (0.075, 0.050, 0.060), "#2a2c2e", bevel=0.008)
    if seat:
        p.box("plastik", (0, 0.80, 0.383), (0.40, 0.18, 0.008), mix(grip, "#ffffff", 0.1), bevel=0.003, turn=rot(0, 5.5))


def einkaufswagen():
    p = Shop("einkaufswagen", ao=0.0, split=0.4)
    p.wear = 0.67
    _wagen(p)
    p.solid((0, 0.52, 0), (0.56, 1.04, 0.95))
    return p


def wagenreihe():
    """Drei Wagen ineinandergeschoben, 1,6 m lang, Griffe bei +z."""
    p = Shop("wagenreihe", ao=0.0, split=0.4)
    p.wear = 0.67
    for k in range(3):
        q = Shop("w")
        q.wear = 0.67
        _wagen(q, k == 2)
        p.include(q, (0.004 * (k - 1), 0, -0.27 + k * 0.27))
    p.solid((0, 0.52, 0), (0.56, 1.04, 1.5))
    return p


def _wall(p, w0, w1, h, off0, off1, yaw, color, holes):
    """Leicht schräge Korbwand mit Schlitzen, oder nur ihr oberes Band."""
    tilt = math.degrees(math.atan2(off1 - off0, h))
    full = Polygon([(-w0 / 2, 0), (w0 / 2, 0), (w1 / 2, h), (-w1 / 2, h)])
    poly = full if holes else full.intersection(sbox(-1, h - 0.085, 1, h))
    if holes:
        n = max(int(w0 / 0.045), 2)
        for i in range(n):
            x = -w0 / 2 + w0 * (i + 0.5) / n
            for y0, y1 in ((0.03, h * 0.48), (h * 0.55, h - 0.035)):
                poly = poly.difference(sbox(x - 0.011, y0, x + 0.011, y1))
    t = rot(yaw)
    p.place(t @ np.array([0, 0, off0]), t @ rot(0, tilt))
    p.plate("plastik", poly, -0.0035, 0.0, color, side=mix(color, "#000000", 0.3))
    p.place()


def korb_stapel():
    """Fünf Einkaufskörbe ineinander auf einem Rollbrett, Bügel liegen auf dem Rand."""
    p = Shop("korb_stapel", ao=0.15)
    p.wear = 0.67
    c, dark = "#b3231f", "#7d1512"
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.lathe("gummi", [(0, -0.010), (0.022, -0.010), (0.022, 0.010), (0, 0.010)], "#1c1d1f", seg=10, axis="x", center=(sx * 0.15, 0.022, sz * 0.09))
    p.box("plastik", (0, 0.045, 0), (0.40, 0.020, 0.27), "#2f3236", bevel=0.006)
    w0, d0, w1, d1, h = 0.37, 0.24, 0.45, 0.31, 0.22
    for k in range(5):
        y = 0.055 + k * 0.062
        top = k == 4
        q = Shop("korb%d" % k)
        q.wear = 0.67
        for yaw, a, b, o0, o1 in ((0, w0, w1, d0 / 2, d1 / 2), (180, w0, w1, d0 / 2, d1 / 2), (90, d0, d1, w0 / 2, w1 / 2), (-90, d0, d1, w0 / 2, w1 / 2)):
            _wall(q, a, b, h, o0, o1, yaw, c, k in (0, 4))          # dazwischen sieht man nur die Ränder
        if k in (0, 4):
            q.box("plastik", (0, 0.003, 0), (w0, 0.006, d0), dark, n=0)
        ring = rrect(w1 + 0.022, d1 + 0.022, 0.03, q=3).difference(rrect(w1 - 0.022, d1 - 0.022, 0.02, q=2))
        q.place((0, 0, 0), rot(0, -90))
        q.plate("plastik", ring, h - 0.012, h + 0.004, c if k % 2 else mix(c, "#000000", 0.08), side=dark)
        q.place()
        if top:
            q.tube("plastik", [(-w1 / 2 - 0.002, h + 0.006, 0.0), (-w1 / 2 + 0.01, h + 0.012, 0.10), (-0.14, h + 0.014, 0.148), (0.14, h + 0.014, 0.148), (w1 / 2 - 0.01, h + 0.012, 0.10), (w1 / 2 + 0.002, h + 0.006, 0.0)], 0.0065, "#26282a", sides=6)
            q.tube("plastik", [(-w1 / 2 - 0.002, h + 0.006, 0.0), (-w1 / 2 + 0.01, h + 0.012, -0.10), (-0.14, h + 0.014, -0.148), (0.14, h + 0.014, -0.148), (w1 / 2 - 0.01, h + 0.012, -0.10), (w1 / 2 + 0.002, h + 0.006, 0.0)], 0.0065, "#26282a", sides=6)
            q.rod("plastik", (-0.06, h + 0.014, 0.148), (0.06, h + 0.014, 0.148), 0.0105, "#26282a", sides=6)
        p.include(q, (0, y, 0), rot(float(seed("korb%d" % k).uniform(-1.2, 1.2))))
    p.solid((0, 0.28, 0), (0.47, 0.56, 0.33))
    return p


# --------------------------------------------------------------------------------------------------- Ständer
def suesswarenstaender():
    """Naschregal an der Kasse: 0,62 breit, 1,32 hoch, vier schräge Fächer."""
    p = Shop("suesswarenstaender", ao=0.18)
    p.wear = 0.67
    c = "#3a3d42"
    for s in (-1, 1):
        extrude(p, "blech", Polygon([(-0.17, 0), (0.19, 0), (0.19, 0.12), (0.05, 1.20), (-0.17, 1.20)]), s * 0.303 - 0.007, s * 0.303 + 0.007, c)
    p.box("blech", (0, 0.60, -0.164), (0.60, 1.18, 0.010), "#6d7378", n=0)
    p.box("blech", (0, 0.055, 0.180), (0.60, 0.11, 0.012), c, n=0)
    rng = seed("naschen")
    rows = [(0.20, 0.31), (0.50, 0.275), (0.78, 0.24), (1.04, 0.205)]
    for k, (y, d) in enumerate(rows):
        t = rot(0, 14)
        z = -0.155 + d / 2
        p.place((0, y, z), t)
        p.box("blech", (0, 0, 0), (0.594, 0.008, d), "#8d9398", n=0)
        p.box("plastik", (0, 0.024, d / 2 - 0.002), (0.594, 0.046, 0.006), "#e8457c" if k % 2 == 0 else "#f0b428", n=0)
        if k == 3:                                                  # Kaugummi, dicht an dicht
            for i in range(7):
                for j in range(6):
                    if (i, j) != (4, 5):
                        p.include(item("kaugummi", 0), (-0.255 + i * 0.085, 0.004, -d / 2 + 0.020 + j * 0.026), rot(float(rng.uniform(-3, 3))))
        elif k == 0:
            for i, key in enumerate(("packung_keks", "chips_b", "chips_c")):
                for j in range(3):
                    p.include(item(key, 1 if j == 2 else 0), (-0.195 + i * 0.195, 0.004, -d / 2 + 0.075 + j * 0.075), rot(float(rng.uniform(-4, 4)), -8), 0.86)
        else:
            for i in range(4):
                key = ("riegel_a", "riegel_b", "riegel_c")[(i + k) % 3]
                for j in range(int(d / 0.042)):
                    for q in range(2 if rng.random() < 0.6 or j > 1 else 1):
                        p.include(item(key, 1), (-0.2175 + i * 0.145, 0.004 + q * 0.0175, -d / 2 + 0.024 + j * 0.041), rot(float(rng.uniform(-3, 3))))
            for i in range(3):
                p.box("plastik", (-0.145 + i * 0.145, 0.02, 0), (0.003, 0.036, d - 0.01), "#b9c4ca", n=0)
        p.place()
    p.box("blech", (0, 1.255, -0.155), (0.62, 0.13, 0.026), "#8e1444", bevel=0.005)
    p.glow = 0.2
    p.label("m_nasch", (0, 1.255, -0.1412), (0.53, 0.1223))
    p.glow = 0.0
    p.solid((0, 0.60, 0), (0.62, 1.2, 0.36))
    return p


def zeitungsstaender():
    """Zeitungen und Hefte in vier Stufen, 0,92 breit, 1,52 hoch, Kopf mit „Presse“."""
    p = Shop("zeitungsstaender", ao=0.18)
    p.wear = 0.67
    c = "#2c2f33"
    side = Polygon([(-0.21, 0), (0.24, 0), (0.24, 0.24), (-0.05, 1.34), (-0.21, 1.34)])
    for s in (-1, 1):
        extrude(p, "blech", side, s * 0.452 - 0.008, s * 0.452 + 0.008, c, bevel=0.002)
    p.box("blech", (0, 0.68, -0.200), (0.89, 1.34, 0.012), "#4a4e53", n=0)
    p.box("blech", (0, 0.055, 0.225), (0.89, 0.11, 0.012), c, n=0)
    p.box("blech", (0, 0.115, 0.015), (0.89, 0.012, 0.43), "#5a5f64", n=0)
    p.box("blech", (0, 0.140, 0.225), (0.89, 0.07, 0.010), c, n=0)
    p.include(item("zeitung", 1), (-0.27, 0.121, 0.08), rot(2))
    p.include(item("zeitung", 1), (0.09, 0.121, 0.09), rot(-3))
    for i, key in enumerate(("zeitschrift_c", "zeitschrift_a")):
        p.include(item(key, 1), (0.335, 0.124 + 0.005 * i, 0.10 + 0.145), rot(4 * i) @ rot(0, -90))
    rng = seed("presse")
    keys = ["zeitschrift_a", "zeitschrift_b", "zeitschrift_c", "zeitschrift_d"]
    for r, (y, z) in enumerate(((0.42, 0.10), (0.72, 0.02), (1.02, -0.06))):
        p.box("blech", (0, y, z - 0.055), (0.89, 0.008, 0.16), "#5a5f64", n=0)
        p.box("blech", (0, y + 0.022, z + 0.024), (0.89, 0.050, 0.005), c, n=0)
        for i in range(4):
            k = keys[(i + r) % 4]
            for j in range(2 if (r, i) != (1, 2) else 1):
                p.include(item(k, 1), (-0.331 + i * 0.2205 + float(rng.uniform(-0.004, 0.004)), y + 0.002, z - 0.012 - j * 0.014 + 0.012), rot(0, -11) @ rot(0, 0, float(rng.uniform(-1.5, 1.5))))
    p.box("blech", (0, 1.43, -0.175), (0.92, 0.18, 0.060), "#10243f", bevel=0.006)
    p.glow = 0.55
    p.label("m_presse", (0, 1.43, -0.1442), (0.89, 0.148))
    p.glow = 0.0
    p.solid((0, 0.72, 0.0), (0.92, 1.44, 0.46))
    return p


def tabakregal():
    """Wandregal hinter der Kasse, 1 m breit, 1,08 hoch, 0,17 tief. Ursprung unten an der Wand (z = 0 hinten)."""
    p = Shop("tabakregal", ground=False, ao=0.12)
    p.wear = 0.33
    wood = "#3a2418"
    p.box("nussbaum", (0, 0.54, 0.008), (1.0, 1.08, 0.016), "#2b1a12", n=0)
    for s in (-1, 1):
        p.box("nussbaum", (s * 0.489, 0.54, 0.085), (0.022, 1.08, 0.17), wood, bevel=0.003)
    p.box("nussbaum", (0, 0.011, 0.085), (0.958, 0.022, 0.17), wood, bevel=0.003)
    p.box("nussbaum", (0, 1.012, 0.090), (0.958, 0.135, 0.18), wood, bevel=0.004)
    p.glow = 0.35
    p.label("m_tabak", (0, 1.012, 0.1806), (0.94, 0.103))
    p.glow = 1.8
    p.box("licht", (0, 0.9425, 0.150), (0.92, 0.006, 0.012), "#ffdfae", n=0)
    p.glow = 0.0
    rng = seed("tabak")
    for r in range(8):
        y = 0.024 + r * 0.114
        if r:
            p.box("alu", (0, y - 0.004, 0.090), (0.956, 0.006, 0.148), "#55504a", n=0)
        p.box("plastik", (0, y + 0.004, 0.1655), (0.956, 0.018, 0.004), "#d8d2c2", n=0)
        x, kind = -0.468, int(rng.integers(8))
        while x < 0.42:
            n = min(int(rng.integers(2, 6)), int((0.474 - x) / 0.058))
            if n < 1:
                break
            kind = (kind + 1 + int(rng.integers(3))) % 8
            front = 0.150 - (0.03 if rng.random() < 0.18 else 0.0)
            if rng.random() > 0.08:
                p.box("papier", (x + n * 0.029, y + 0.0435, front / 2 + 0.008), (n * 0.058 - 0.002, 0.088, front - 0.016), shopkit.SHEET.mean("m_pack_%d" % kind), n=0)
                for i in range(n):
                    p.label("m_pack_%d" % kind, (x + 0.029 + i * 0.058, y + 0.0435, front + 0.0006), (0.0555, 0.086))
            x += n * 0.058
    return p


def lotto_aufsteller():
    """Aufsteller „Jecke Sechs“ mit Scheinfächern und Stift an der Kette, 0,5 x 1,42 x 0,42."""
    p = Shop("lotto_aufsteller", ao=0.15)
    p.wear = 0.67
    p.box("blech", (0, 0.012, 0), (0.50, 0.024, 0.42), "#2c2f33", bevel=0.005)
    p.box("blech", (0, 0.44, -0.06), (0.42, 0.84, 0.22), "#b3151f", bevel=0.008)
    p.box("blech", (0, 0.875, 0.02), (0.48, 0.020, 0.38), "#e9e4d6", bevel=0.005, turn=rot(0, 9))
    p.place((-0.11, 0.8765, 0.08), rot(6, 9))
    for k in range(3):
        p.box("papier", (0, k * 0.002, 0), (0.12, 0.002, 0.168), "#f4f0e2", n=0, turn=rot(k * 4))
    p.label("m_schein", (0, 0.0052, 0), (0.118, 0.165), turn=rot(8) @ rot(0, -90))
    p.place()
    p.rod("plastik", (0.05, 0.8712, 0.13), (0.15, 0.8775, 0.09), 0.004, "#1f5fae", sides=6)
    p.tube("chrom", [(0.15, 0.8775, 0.09), (0.19, 0.883, 0.04), (0.20, 0.8942, -0.03), (0.20, 0.901, -0.07), (0.19, 0.93, -0.138)], 0.0014, "#c9cdd0", sides=3, cap=False)
    for k in range(3):                                              # Fächer mit Scheinen in der Front
        y = 0.24 + k * 0.20
        p.box("plastik", (0, y, 0.062), (0.36, 0.10, 0.026), "#8e0f18", bevel=0.004)
        for i in range(3):
            if (k, i) != (1, 2):
                p.box("papier", (-0.115 + i * 0.115, y + 0.052, 0.060), (0.088, 0.09, 0.012), "#efe9d8", n=0)
                p.label("m_schein", (-0.115 + i * 0.115, y + 0.0385, 0.0666), (0.086, 0.12))
    p.box("blech", (0, 1.21, -0.150), (0.42, 0.56, 0.030), "#8e0f18", bevel=0.006)
    p.glow = 0.4
    p.label("m_lotto", (0, 1.21, -0.1342), (0.385, 0.533))
    p.glow = 0.0
    p.solid((0, 0.46, 0), (0.5, 0.92, 0.42))
    p.solid((0, 1.14, -0.15), (0.42, 0.56, 0.05))
    return p


def los_spender():
    """Rubbellose im Thekenkasten, 0,28 x 0,2 x 0,16."""
    p = Shop("los_spender", ao=0.08)
    p.wear = 0.33
    p.box("plastik", (0, 0.010, 0), (0.28, 0.020, 0.16), "#6a1f78", bevel=0.004)
    p.box("plastik", (0, 0.105, -0.070), (0.28, 0.19, 0.014), "#6a1f78", bevel=0.004)
    for k in range(3):
        x = -0.088 + k * 0.088
        p.box("plastik", (x, 0.062, -0.010), (0.080, 0.092, 0.108), "#8f3a9c", n=0)
        p.box("papier", (x, 0.115, 0.012), (0.070, 0.10, 0.004), "#e9e4d6", n=0, turn=rot(0, -14))
        p.label("m_los", (x, 0.1155, 0.0146), (0.070, 0.096), turn=rot(0, -14))
        p.label("m_los", (x, 0.062, 0.0446), (0.064, 0.088))
    return p


# --------------------------------------------------------------------------------------------------- Pfand, Brot, Kästen
def pfandautomat():
    """Rücknahmeautomat 0,78 x 1,82 x 0,66, Bedienseite +z."""
    p = Shop("pfandautomat", ao=0.18, split=0.3)
    p.wear = 1.0
    p.fett = 0.67
    p.box("matt", (0, 0.04, -0.01), (0.72, 0.08, 0.58), "#121315", n=0)
    p.glow = 0.045
    p.box("blech", (0, 0.94, 0), (0.78, 1.74, 0.62), "#9ba2a6", bevel=0.014, n=2)
    p.box("lack", (0, 1.00, 0.312), (0.70, 1.00, 0.014), "#24282b", n=0)
    p.box("blech", (0, 0.30, 0.312), (0.70, 0.36, 0.014), "#868d92", n=0)
    p.glow = 0.0
    for x in (-0.31, 0.31):
        for y in (0.15, 0.45):
            p.screw((x, y, 0.3195), 0.007)
    p.box("lack", (0.30, 0.30, 0.322), (0.020, 0.055, 0.010), "#1b1d1f", bevel=0.003)
    p.glow = 0.5
    p.label("m_pfand", (0, 1.655, 0.3112), (0.70, 0.28))
    p.glow = 0.0
    # Einwurf: Ring, dunkles Rohr, Rollen
    p.lathe("stahl", [(0.118, 0), (0.150, 0.0), (0.156, 0.006), (0.150, 0.026), (0.128, 0.034), (0.112, 0.022), (0.106, 0.002)], STEEL, seg=28, axis="z", center=(-0.13, 1.17, 0.317))
    p.lathe("matt", [(0.112, 0.0), (0, 0.0)], "#050607", seg=20, axis="z", center=(-0.13, 1.17, 0.3205))
    for s in (-1, 1):
        p.rod("gummi", (-0.13 + s * 0.055, 1.115, 0.324), (-0.13 + s * 0.055, 1.225, 0.324), 0.012, "#34383b", sides=8)
    p.glow = 1.6
    for k in range(3):
        p.box("licht", (-0.16 + k * 0.03, 1.345, 0.3205), (0.018, 0.010, 0.004), "#58e07a", n=0)
    p.glow = 0.9
    p.label("m_pfand_schirm", (0.195, 1.235, 0.3205), (0.21, 0.14))
    p.glow = 0.0
    p.box("stahl", (0.195, 1.235, 0.317), (0.236, 0.166, 0.004), "#7c8286", n=0)
    p.lathe("plastik", [(0.030, 0), (0.030, 0.010), (0.024, 0.016), (0, 0.018)], "#2fa352", seg=16, axis="z", center=(0.195, 1.06, 0.318))
    p.box("stahl", (0.195, 0.94, 0.321), (0.15, 0.055, 0.012), STEEL, bevel=0.004)
    p.box("matt", (0.195, 0.945, 0.3275), (0.11, 0.012, 0.002), "#050607", n=0)
    p.box("papier", (0.195, 0.910, 0.333), (0.080, 0.075, 0.0016), "#efece2", n=0, turn=rot(0, -10))
    # Kistenschacht mit Streifenvorhang
    p.box("matt", (-0.12, 0.72, 0.3195), (0.40, 0.30, 0.002), "#070809", n=0)
    for x, y, w, h in ((-0.12, 0.877, 0.44, 0.018), (-0.12, 0.563, 0.44, 0.018), (-0.329, 0.72, 0.018, 0.33), (0.089, 0.72, 0.018, 0.33)):
        p.box("stahl", (x, y, 0.324), (w, h, 0.018), STEEL, bevel=0.004)
    for k in range(7):
        p.box("gummi", (-0.291 + k * 0.057, 0.735, 0.3235), (0.054, 0.27 - 0.02 * (k % 3), 0.004), "#3a3f42", n=0, turn=rot(0, 0, 1.2 * ((k * 3) % 5 - 2)))
    p.solid((0, 0.91, 0), (0.78, 1.82, 0.64))
    return p


def laib(p, at, turn, c, s=1.0, long=1.0, name=""):
    p.blob("essen", at, (0.075 * s, 0.050 * s, 0.075 * s * long), c, rough=0.05, name=name, seg=10, rings=6, turn=turn, flat=0.55, shade=0.35)


def brotregal_markt():
    """Backregal 1 m breit, 1,92 hoch: schräge Lattenböden mit Broten, unten Körbe. Rückseite z = −0,25."""
    p = Shop("brotregal_markt", ao=0.2, split=0.3)
    p.wear = 0.67
    wood = ["#8f6238", "#9a6c40", "#855a32"]
    for s in (-1, 1):
        p.box("eiche", (s * 0.485, 0.90, -0.0), (0.030, 1.80, 0.50), wood[0], bevel=0.004)
    p.box("eiche", (0, 0.90, -0.242), (0.942, 1.80, 0.014), "#5c3e22", n=0)
    p.box("eiche", (0, 0.10, 0.235), (0.942, 0.20, 0.018), wood[1], n=0)
    p.box("eiche", (0, 1.855, -0.08), (1.0, 0.13, 0.34), "#4a2f1a", bevel=0.006)
    p.glow = 0.45
    p.label("m_backen", (0, 1.855, 0.0908), (0.66, 0.1257))
    p.glow = 2.2
    p.box("licht", (0, 1.787, 0.04), (0.90, 0.006, 0.02), "#ffd79a", n=0)
    p.glow = 0.0
    rng = seed("brotregal")
    for r, (y, d) in enumerate(((0.32, 0.46), (0.74, 0.40), (1.12, 0.36), (1.47, 0.32))):
        t = rot(0, 13)
        z = -0.235 + d / 2
        p.place((0, y, z), t)
        for k in range(6):
            p.box("eiche", (0, 0, -d / 2 + d * (k + 0.5) / 6), (0.942, 0.014, d / 6 - 0.010), wood[k % 3], n=0)
        p.box("eiche", (0, 0.022, d / 2), (0.942, 0.058, 0.014), wood[1], bevel=0.003)
        base = 0.007
        if r == 0:
            for i in range(3):                                      # verpackte Brote
                for j in range(2):
                    p.include(item("brot_verpackt", 1), (-0.30 + i * 0.30, base, -0.10 + j * 0.17), rot(float(rng.uniform(-5, 5))))
        elif r == 1:
            for i in range(4):
                for j in range(2):
                    laib(p, (-0.345 + i * 0.23 + float(rng.uniform(-0.01, 0.01)), base + 0.0262, -0.085 + j * 0.17), rot(float(rng.uniform(-14, 14)) + 90), ["#8a5424", "#7a451c", "#a0682e"][(i + r) % 3], 1.0, 1.35, "a%d%d" % (i, j))
        elif r == 2:
            for i in range(9):                                      # Stangen
                if i != 6:
                    p.blob("essen", (-0.40 + i * 0.10, base + 0.0165, 0.0), (0.034, 0.032, 0.165), mix("#b8772e", "#94591f", rng.random()), rough=0.05, name="s%d" % i, seg=8, rings=8, turn=rot(float(rng.uniform(-4, 4))), flat=0.55, shade=0.35)
        else:
            for i in range(9):
                for j in range(3):
                    if rng.random() > 0.08:
                        laib(p, (-0.41 + i * 0.102, base + 0.0145, -0.095 + j * 0.095), rot(float(rng.uniform(0, 360))), mix("#b8772e", "#c98f45", rng.random()), 0.58, 1.12, "b%d%d" % (i, j))
        p.place()
        t2 = np.array([0, y, z]) + rot(0, 13) @ np.array([0.0, 0.022, d / 2 + 0.0078])
        for i in range(2):
            p.label("m_preis_%d" % ((r * 2 + i) % 4), t2 + np.array([-0.24 + i * 0.48, 0, 0]), (0.075, 0.046), turn=rot(0, 13))
    p.solid((0, 0.95, 0), (1.0, 1.9, 0.52))
    return p


CRATES = {"bier": ("w_kasten", "#8e2a26", "flasche_bier_a"), "nacht": ("m_kasten_nacht", "#1d3a5e", "flasche_bier_b"), "mate": ("m_kasten_mate", "#c98a12", "flasche_mate"), "wasser": ("m_kasten_wasser", "#2f7aa8", "flasche_wasser")}


def _zu(p, kind, at, yaw):
    """Kasten im Stapel: nur Hülle, von oben steht einer drauf."""
    label, color, _ = CRATES[kind]
    t = rot(yaw)
    q = Shop("zu")
    q.wear = 0.67
    dark = mix(color, "#000000", 0.35)
    q.glow = 0.045
    q.box("plastik", (0, 0.1225, 0), (0.388, 0.235, 0.288), color, n=0)
    for y, h in ((0.012, 0.024), (0.232, 0.018)):
        q.box("plastik", (0, y, 0), (0.40, h, 0.30), color, n=0)
    for s in (0, 180):
        r = rot(s)
        q.box("matt", r @ np.array([0, 0.190, 0.1442]), (0.13, 0.034, 0.002), "#0c0c0d", n=0, turn=r)
        q.label(label, r @ np.array([0, 0.107, 0.1451]), (0.24, 0.096), turn=r)
        for x in (-0.17, 0.17):
            q.box("plastik", r @ np.array([x, 0.12, 0.147]), (0.014, 0.235, 0.010), color, n=0, turn=r)
    p.include(q, at, t)


def kasten_offen(kind, gaps=(), lvl=1):
    label, color, goods = CRATES[kind]
    return G.kasten("kasten_" + kind, [goods], color, gaps, label, lvl)


def kiste_mate():
    p = kasten_offen("mate", ((1, 2), (4, 3)))
    p.name = "kiste_mate"
    return p


def getraenkewand():
    """Kastenstapel, 1,24 breit, 0,32 tief, bis 1,28 hoch: drei Türme, oben offen."""
    p = Shop("getraenkewand", ao=0.2, split=0.35)
    p.wear = 0.67
    rng = seed("kaesten")
    for i, (stack, x) in enumerate(((("nacht", "nacht", "bier", "bier"), -0.412), (("wasser", "wasser", "mate"), 0.0), (("mate", "bier", "bier", "bier", "nacht"), 0.412))):
        for k, kind in enumerate(stack):
            at = (x + float(rng.uniform(-0.005, 0.005)), k * 0.2405, float(rng.uniform(-0.008, 0.008)))
            yaw = float(rng.uniform(-1.2, 1.2))
            if k < len(stack) - 1:
                _zu(p, kind, at, yaw)
            else:
                p.include(kasten_offen(kind, ((2, 3), (3, 3)) if i == 1 else (), 0), at, rot(yaw))
    p.place((0.05, 0.795, 0.1553), rot(-2) @ rot(0, 0, -2))
    p.box("karton", (0, -0.07, 0.003), (0.27, 0.19, 0.004), "#e9c93a", n=0)
    p.label("m_angebot", (0, -0.07, 0.0056), (0.262, 0.185))
    p.place()
    p.solid((0, 0.55, 0), (1.24, 1.1, 0.32))
    return p


def klappkiste():
    p = Shop("klappkiste", ao=0.15)
    p.wear = 0.67
    c = "#2f6b8f"
    p.tint = True
    for yaw, ln, off in ((0, 0.52, 0.18), (180, 0.52, 0.18), (90, 0.352, 0.26), (-90, 0.352, 0.26)):
        poly = sbox(-ln / 2, 0, ln / 2, 0.24)
        n = int(ln / 0.085)
        for i in range(n):
            x = -ln / 2 + 0.03 + (ln - 0.06) * (i + 0.5) / n
            for y0, y1 in ((0.035, 0.10), (0.12, 0.185)):
                poly = poly.difference(sbox(x - 0.027, y0, x + 0.027, y1))
        t = rot(yaw)
        p.place(t @ np.array([0, 0, off - 0.006]), t)
        p.plate("plastik", poly, 0, 0.006, c, side=mix(c, "#000000", 0.3))
        p.box("plastik", (0, 0.232, 0.006), (ln, 0.018, 0.012), c, bevel=0.003)
        p.place()
    p.box("plastik", (0, 0.004, 0), (0.51, 0.008, 0.35), mix(c, "#000000", 0.25), n=0)
    p.tint = False
    p.solid((0, 0.12, 0), (0.52, 0.24, 0.36))
    return p


def leergut():
    """Zurückgebrachtes: ein halb leerer Kasten auf einem vollen, daneben ein blauer Sack und einzelne Flaschen."""
    p = Shop("leergut", ao=0.18)
    p.wear = 1.0
    _zu(p, "bier", (-0.22, 0, 0), 3)
    p.include(G.kasten("leer", ["flasche_bier_a", "flasche_bier_b", "flasche_mate"], "#1d3a5e", ((0, 0), (1, 0), (1, 2), (2, 1), (3, 3), (4, 0), (0, 3), (3, 1)), "m_kasten_nacht"), (-0.215, 0.2405, 0.005), rot(-2))
    p.blob("plastik", (0.20, 0.21, -0.01), (0.19, 0.24, 0.17), "#1f4f9a", rough=0.16, name="sack", seg=16, rings=11, flat=0.88)
    p.tube("plastik", [(0.20, 0.41, -0.01), (0.202, 0.465, -0.008), (0.215, 0.515, 0.004)], [0.06, 0.022, 0.045], "#1f4f9a", sides=9)
    p.lathe("plastik", [(0.026, -0.006), (0.030, 0), (0.026, 0.006)], "#e9c93a", seg=9, center=(0.202, 0.465, -0.008))
    for key, x, z, a in (("flasche_bier_a", 0.06, 0.19, 0), ("flasche_limo_b", 0.155, 0.215, 30), ("dose_b", 0.25, 0.20, 80)):
        p.include(item(key, 1), (x, 0, z), rot(a))
    p.solid((-0.02, 0.25, 0.02), (0.8, 0.5, 0.40))
    return p


def sackkarre():
    p = Shop("sackkarre", ao=0.1)
    p.wear = 1.0
    c = "#a3241f"
    t = rot(0, -9)                                                  # lehnt nach hinten
    p.place((0, 0.03, 0.0), t)
    for s in (-1, 1):
        p.tube("lack", [(s * 0.135, 0.0, 0), (s * 0.135, 0.98, 0), (s * 0.125, 1.08, -0.02), (s * 0.115, 1.14, -0.09), (s * 0.115, 1.16, -0.16)], 0.0125, c, sides=8)
        p.tube("gummi", [(s * 0.115, 1.148, -0.10), (s * 0.115, 1.162, -0.19)], 0.0165, "#1b1c1e", sides=8)
        p.rod("lack", (s * 0.135, 0.42, 0), (s * 0.150, 0.085, -0.128), 0.009, c, sides=6)
    for y in (0.16, 0.44, 0.72, 0.95):
        p.rod("lack", (-0.135, y, 0), (0.135, y, 0), 0.010, c, sides=6)
    p.rod("lack", (0, 0.16, 0), (0, 0.95, 0), 0.008, c, sides=6)
    p.box("blech", (0, 0.10, 0.004), (0.30, 0.20, 0.006), "#8d1c18", n=0)
    p.place()
    p.box("blech", (0, 0.006, 0.115), (0.34, 0.006, 0.23), "#5b6064", bevel=0.002, turn=rot(0, 0))
    p.box("blech", (0, 0.020, 0.001), (0.30, 0.040, 0.008), "#5b6064", n=0)
    axis = np.array([0, 0.03, 0.0]) + t @ np.array([0, 0.085, -0.128])
    axis[1] = 0.10
    p.rod("stahl", axis + (-0.20, 0, 0), axis + (0.20, 0, 0), 0.008, "#8d9296", sides=8)
    for s in (-1, 1):
        p.lathe("gummi", [(0.062, -0.026), (0.090, -0.026), (0.100, -0.014), (0.100, 0.014), (0.090, 0.026), (0.062, 0.026)], "#1b1c1e", seg=18, axis="x", center=axis + (s * 0.185, 0, 0))
        p.lathe("blech", [(0, -0.020), (0.064, -0.012), (0.064, 0.012), (0, 0.020)], "#d8dadb", seg=14, axis="x", center=axis + (s * 0.185, 0, 0))
    p.solid((0, 0.55, -0.05), (0.42, 1.1, 0.4))
    return p


# --------------------------------------------------------------------------------------------------- Theke und Decke
def feuerzeug_box():
    """Aufsteller mit bunten Feuerzeugen, 0,17 x 0,13 x 0,13."""
    p = Shop("feuerzeug_box", ao=0.08)
    p.box("karton", (0, 0.010, 0), (0.17, 0.020, 0.13), "#1b1c1f", n=0)
    p.box("karton", (0, 0.065, -0.063), (0.17, 0.13, 0.004), "#1b1c1f", n=0)
    p.label("m_feuer", (0, 0.108, -0.0606), (0.16, 0.042))
    rng = seed("feuerzeuge")
    cols = ["#d8322a", "#2a6fd0", "#e8b51c", "#2b9a4c", "#ec7ab0", "#1b1c1f", "#e9e4d6", "#e0701c"]
    for i in range(6):
        for j in range(4):
            if (i, j) in ((4, 3), (1, 3)):
                continue
            x, z, y = -0.068 + i * 0.0272, -0.045 + j * 0.028, 0.018 + float(rng.uniform(0, 0.002))
            p.box("plastik", (x, y + 0.026, z), (0.023, 0.052, 0.012), cols[int(rng.integers(8))], n=0)
            p.box("chrom", (x, y + 0.059, z), (0.021, 0.014, 0.011), "#c9cdd0", n=0)
            p.box("plastik", (x - 0.006, y + 0.068, z), (0.009, 0.005, 0.009), "#222428", n=0)
    return p


def kaffeeautomat():
    """Kaffeevollautomat auf der Theke, 0,34 x 0,56 x 0,44, mit Bechern."""
    p = Shop("kaffeeautomat", ao=0.14)
    p.wear = 0.33
    p.fett = 0.67
    c = "#1c1d20"
    p.box("lack", (0, 0.035, 0), (0.34, 0.070, 0.44), c, bevel=0.008, n=2)
    p.box("lack", (0, 0.27, -0.10), (0.34, 0.42, 0.24), c, bevel=0.008, n=2)
    p.box("lack", (0, 0.405, 0.05), (0.34, 0.17, 0.30), "#232529", bevel=0.012, n=2)
    p.glow = 0.5
    p.label("m_kaffee", (0, 0.425, 0.2008), (0.21, 0.118))
    p.glow = 1.5
    for k in range(3):
        for s in (-1, 1):
            p.lathe("licht", [(0.008, 0), (0.007, 0.003), (0, 0.003)], "#ffd79a", seg=8, axis="z", center=(s * 0.135, 0.465 - k * 0.036, 0.1985))
    p.glow = 0.0
    p.box("chrom", (0, 0.305, 0.10), (0.085, 0.040, 0.060), "#b9bec2", bevel=0.007)
    for s in (-1, 1):
        p.lathe("chrom", [(0.0055, 0), (0.0075, 0.03)], "#b9bec2", seg=8, center=(s * 0.018, 0.262, 0.105))
    p.box("stahl", (0, 0.0715, 0.12), (0.24, 0.006, 0.17), "#6d7276", n=0)
    for k in range(6):
        p.box("matt", (0, 0.0752, 0.055 + k * 0.026), (0.21, 0.001, 0.010), "#08090a", n=0)
    becher = lambda at: (p.lathe("papier", [(0.026, 0), (0.037, 0.092), (0.0385, 0.094), (0.036, 0.094)], "#a5713c", seg=12, center=at), p.lathe("matt", [(0.034, 0.078), (0, 0.078)], "#2b1609", seg=10, center=at))
    becher((0.0, 0.0745, 0.105))
    p.alpha = 0.22
    p.lathe("glas", [(0.080, 0), (0.105, 0.085), (0.105, 0.09)], "#e8ddcc", seg=14, center=(-0.04, 0.478, -0.09))
    p.lathe("eiche", [(0, 0.003), (0.080, 0.003), (0.099, 0.060), (0.05, 0.068), (0, 0.070)], "#2e1a0e", seg=14, center=(-0.04, 0.478, -0.09))
    for k in range(5):
        p.lathe("papier", [(0.026, 0) if k in (0, 4) else (0.033, 0.064), (0.037, 0.092), (0.0385, 0.094), (0.0345, 0.094)], mix("#a5713c", "#8a5a2c", 0.3 * (k % 2)), seg=12, center=(0.112, 0.4795 + k * 0.012, -0.10))
    return p


def markt_tafel(k):
    """Schild an zwei Stangen von der Decke (Ursprung = Decke), 1,28 breit, Unterkante −0,78."""
    p = Shop("markt_tafel_" + ("obst", "kuehl", "getraenke", "brot", "vorrat", "kasse")[k], ground=False, ao=0.0)
    p.wear = 0.33
    for s in (-1, 1):
        p.rod("stahl", (s * 0.48, 0, 0), (s * 0.48, -0.47, 0), 0.006, "#6d7276", sides=6)
        p.lathe("stahl", [(0, -0.010), (0.030, -0.008), (0.030, 0)], "#6d7276", seg=10, center=(s * 0.48, 0, 0))
    p.box("eiche", (0, -0.62, 0), (1.28, 0.33, 0.030), "#3a2a1c", bevel=0.005)
    p.glow = 0.12
    for y in (0, 180):
        t = rot(y)
        p.label("m_tafel_%d" % k, t @ np.array([0, -0.62, 0.0158]), (1.24, 0.31), turn=t)
    return p


BUILD = [functools.partial(obststand, "obststand_a", ("apfel", "orange", "granny", "zitrone"), (0, 2, 10, 1)),
         functools.partial(obststand, "obststand_b", ("tomate", "paprika", "salat", "gurke"), (3, 5, 6, 4)),
         functools.partial(obststand, "obststand_c", ("kartoffel", "banane", "zwiebel", "paprika_gelb"), (9, 7, 8, 5)),
         kassenband, einkaufswagen, wagenreihe, korb_stapel, suesswarenstaender, zeitungsstaender, tabakregal, lotto_aufsteller, los_spender, pfandautomat, brotregal_markt, kiste_mate, getraenkewand,
         klappkiste, leergut, sackkarre, feuerzeug_box, kaffeeautomat] + [functools.partial(markt_tafel, k) for k in range(6)]
