"""Gastronomie, Teil 1: Tafeln, Wandbilder, Leuchtschriften, Tische, Stühle, Bänke, Gedecke und Speisen. Aufruf über build_shop_gastro.py."""
import math

import numpy as np
from shapely.geometry import Polygon

from propkit import disc
from shopfood_doener import STEEL
from shopkit import Shop, arc3, fit_text, mix, rot, rrect, seed, srgb

WHITE = "#f4f1ea"
BLACK = "#1c1c1e"

# Tafeln über der Theke und an der Wand: (Kennung, Titel, Grund, Schrift, Titelschrift, Zeilen, Farbe der Preise). Alles erfunden.
BOARDS = [
    ("eis", "Eiskarte", "#fdf0e6", "#5a2f3a", "brush", [("Kugel", "1,60"), ("Drei im Becher", "4,50"), ("Spaghetti-Eis", "7,20"), ("Heiße Himbeeren", "7,90"), ("Eiskaffee", "5,80"), ("Sahne dazu", "0,80")], "#d2486a"),
    ("eis_b", "Unsere Sorten", "#173f46", "#f2ead6", "jugend", [("Vanille · Schoko", ""), ("Mohn · Pflaume", ""), ("Zitrone · Basilikum", ""), ("Pistazie · Haselnuss", ""), ("Milchreis mit Zimt", ""), ("Tagessorte", "fragen")], "#f0b64a"),
    ("pizza", "Pizza aus dem Ofen", "#1f2622", "#f3ecd9", "brush", [("Margherita", "8,50"), ("Salami", "9,50"), ("Vier Käse", "10,50"), ("Spinat & Knobi", "9,90"), ("Scharfer Willi", "11,00"), ("Pizzabrötchen", "4,00")], "#e8a23c"),
    ("pizza_b", "La Carta", "#f5ecd8", "#3a2a1c", "serif", [("Pizza Rossa", "8,00"), ("Pizza Funghi", "9,50"), ("Pizza Tonno", "10,00"), ("Calzone", "10,50"), ("Insalata", "6,50"), ("Limo", "3,00")], "#b2321f"),
    ("tageskarte", "Heute", "#20241f", "#efe8d6", "script", [("Linsensuppe", "6,50"), ("Schmorbraten, Klöße", "15,90"), ("Kabeljau, Senfsoße", "17,50"), ("Pilzrisotto", "13,80"), ("Apfelküchle", "6,20"), ("Hauslimo", "3,80")], "#e6bf62"),
    ("brauhaus", "Us d'r Köch", "#2a1a10", "#f0e2c0", "jugend", [("Himmel un Ääd", "12,90"), ("Halver Hahn", "6,80"), ("Rievkooche", "9,50"), ("Suurbrode", "17,90"), ("Hämmche", "18,50"), ("Kölsch 0,2", "2,40")], "#d9a441"),
    ("bar", "Drinks", "#141318", "#e9e2f2", "condensed", [("Rheinnebel", "9,50"), ("Südwind Sour", "10,00"), ("Letzte Bahn", "10,50"), ("Gurken-Fizz", "9,00"), ("Ohne: Holunder", "7,00"), ("Kölsch", "2,60")], "#ff7a5c"),
    ("metzger", "Frisch heute", "#f7f2e6", "#5a1a16", "serif", [("Mett, je 100 g", "1,29"), ("Frikadelle", "2,20"), ("Kochwurst", "1,80"), ("Rouladen", "2,49"), ("Bratwurst", "1,39"), ("Eintopf, Portion", "4,90")], "#b3261c"),
    ("feinkost", "Von der Theke", "#20352b", "#f2ead2", "brush", [("Oliven, 100 g", "2,20"), ("Schafskäse", "2,60"), ("Gef. Paprika", "2,90"), ("Fladenbrot", "1,80"), ("Hummus", "1,90"), ("Vorspeisenteller", "8,50")], "#e9b84c"),
    ("wein", "Offene Weine", "#2a1418", "#f1e6da", "serif", [("Riesling, trocken", "4,80"), ("Grauburgunder", "5,20"), ("Rosé vom Hang", "4,90"), ("Spätburgunder", "5,60"), ("Probe, 3 Gläser", "9,00"), ("Salzgebäck", "2,00")], "#d6a55a"),
    ("tee", "Teehaus", "#efe7d3", "#33402f", "jugend", [("Assam", "kräftig"), ("Darjeeling", "blumig"), ("Sencha", "grasig"), ("Rooibos", "mild"), ("Früchte", "rot"), ("Hausmischung", "geheim")], "#8a5a2a"),
    ("shisha", "Sorten", "#1a1226", "#f0e3ff", "round", [("Doppelapfel", ""), ("Minze", ""), ("Traube-Minze", ""), ("Melone", ""), ("Zitrone-Ingwer", ""), ("Minztee, Kanne", "6,50")], "#ffb54a"),
    ("club", "Garderobe 2 €", "#101014", "#f2f2f5", "condensed", [("Kölsch", "3,00"), ("Mate", "3,50"), ("Wasser", "2,00"), ("Schnaps", "3,00"), ("Pfand", "1,00"), ("Ohrstöpsel", "gratis")], "#5ce0d0"),
]

# Wandbilder, 1,40 x 0,90, gemalt
MURALS = ["fluss", "zitronen", "bambus", "berge", "formen", "wellen", "hopfen", "nacht"]


def _mural(d, k, w, h, rng):
    if k == "fluss":
        for y in range(h):
            t = y / h
            d.line((0, y, w, y), fill=tuple(int(255 * v) for v in mix("#e8c9a0", "#c98a6a", min(1.0, t * 1.6))))
        for x in range(0, w, 14):                                        # Häuserzeile, frei erfunden
            hh = 40 + int(rng.integers(0, 46))
            d.rectangle((x, 150 - hh, x + 13, 160), fill=["#6a4a3e", "#8a5f4a", "#54413e", "#a57a5c"][int(rng.integers(4))])
            for j in range(3):
                d.rectangle((x + 4, 158 - hh + j * 13, x + 9, 164 - hh + j * 13), fill="#f3d79a")
        d.rectangle((0, 160, w, h), fill="#7d8f92")
        for j in range(60):
            x, y = rng.uniform(0, w), rng.uniform(166, h)
            d.line((x, y, x + rng.uniform(10, 50), y), fill=["#a9b7b4", "#5f7377", "#dcb98c"][j % 3], width=2)
    elif k == "zitronen":
        d.rectangle((0, 0, w, h), fill="#2f6d74")
        for j in range(46):
            x, y, a = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0, 3.14)
            p = [(x + 26 * math.cos(a), y + 26 * math.sin(a)), (x + 8 * math.cos(a + 1.57), y + 8 * math.sin(a + 1.57)), (x - 26 * math.cos(a), y - 26 * math.sin(a)), (x - 8 * math.cos(a + 1.57), y - 8 * math.sin(a + 1.57))]
            d.polygon(p, fill=["#4d8f57", "#3b7a4c", "#7aa860"][j % 3])
        for j in range(17):
            x, y = 26 + (j * 151) % (w - 50), 22 + (j * 67) % (h - 42)
            d.ellipse((x - 19, y - 14, x + 19, y + 14), fill="#f0c33c")
            d.ellipse((x - 11, y - 10, x + 4, y - 2), fill="#f8dc78")
    elif k == "bambus":
        d.rectangle((0, 0, w, h), fill="#e9dfc2")
        d.ellipse((w * 0.62, 26, w * 0.62 + 90, 116), fill="#cf4a32")
        for j in range(13):
            x, ww = rng.uniform(4, w - 8), rng.uniform(5, 11)
            c = ["#40553a", "#5d7347", "#2f4230"][j % 3]
            for y in range(-20, h, 48):
                d.rectangle((x, y + 2, x + ww, y + 46), fill=c)
            for q in range(5):
                y = rng.uniform(10, h - 30)
                d.polygon([(x + ww / 2, y), (x + 34, y + 12), (x + 16, y + 9)], fill=c)
    elif k == "berge":
        d.rectangle((0, 0, w, h), fill="#dfe6e2")
        for j, c in enumerate(("#a9bcc0", "#7f9aa1", "#54747d", "#2f4c52")):
            pts = [(0, h)]
            for x in range(0, w + 30, 30):
                pts.append((x, 70 + j * 40 + 34 * math.sin(x * 0.021 + j * 2.1) + rng.uniform(-12, 12)))
            d.polygon(pts + [(w, h)], fill=c)
    elif k == "formen":
        d.rectangle((0, 0, w, h), fill="#eadfd0")
        for j in range(9):
            x, y, r = rng.uniform(20, w - 20), rng.uniform(20, h - 20), rng.uniform(26, 74)
            c = ["#c2563a", "#2f4f4a", "#e0a84a", "#8fa59a", "#33302e"][j % 5]
            (d.ellipse if j % 2 else d.rounded_rectangle)((x - r, y - r * 0.7, x + r, y + r * 0.7), fill=c)
        for j in range(5):
            d.arc((40 + j * 60, 60, 160 + j * 60, 220), 180, 360, fill="#33302e", width=4)
    elif k == "wellen":
        d.rectangle((0, 0, w, h), fill="#f0ead8")
        for y in range(h + 40, 10, -22):
            for x in range(-20 + (y // 22 % 2) * 22, w + 30, 44):
                for q, c in ((22, "#23506a"), (16, "#f0ead8"), (11, "#3f7c94"), (5, "#f0ead8")):
                    d.ellipse((x - q, y - q, x + q, y + q), fill=c)
    elif k == "hopfen":
        d.rectangle((0, 0, w, h), fill="#caa871")
        for j in range(24):
            x, y = 26 + (j * 71) % (w - 40), 22 + (j * 53) % (h - 60)
            for q in range(5):
                d.ellipse((x - 13 + q * 1.8, y + q * 9, x + 13 - q * 1.8, y + 14 + q * 9), fill="#5f7a34", outline="#3f5522")
            d.line((x, y, x + 9, y - 18), fill="#3f5522", width=3)
    else:
        for y in range(h):
            d.line((0, y, w, y), fill=tuple(int(255 * v) for v in mix("#1b1440", "#a02f6a", y / h)))
        for x in range(0, w, 22):
            hh = 30 + int(rng.integers(0, 110))
            d.rectangle((x, h - hh, x + 20, h), fill="#0d0b18")
            for j in range(hh // 12):
                if rng.random() < 0.5:
                    d.rectangle((x + 4, h - hh + 4 + j * 12, x + 8, h - hh + 9 + j * 12), fill="#ffd27a")
        d.ellipse((w - 100, 24, w - 44, 80), fill="#ffe9c0")


def cells(s):
    for key, title, bg, ink, face, rows, price in BOARDS:
        im, d = s.cell("gt_" + key, 300, 270, bg)
        rng = seed(key)
        for _ in range(60):                                              # gewischte Tafel
            x, y = rng.uniform(0, 300), rng.uniform(0, 270)
            c = tuple(int(255 * v) for v in mix(bg, "#8a8a84", 0.10))
            d.line((x, y, x + rng.uniform(20, 70), y + rng.uniform(-3, 3)), fill=c, width=2)
        d.rectangle((6, 6, 294, 264), outline=price, width=2)
        fit_text(d, (22, 14, 278, 62), title, face, price)
        for k, (a, b) in enumerate(rows):
            y = 72 + k * 31
            d.text((20, y), a, font=_font("condensed", 25), fill=ink)
            if b:
                f = _font("condensed", 24)
                d.text((282 - d.textlength(b, font=f), y + 1), b, font=f, fill=price)
    rng = seed("wandbild")
    for k in MURALS:
        im, d = s.cell("wb_" + k, 420, 270, "#ffffff")
        _mural(d, k, 420, 270, rng)
    im, d = s.cell("karo", 160, 160, "#f6f1e6")
    for i in range(8):
        for j in range(8):
            c = ("#b8261e", "#d9807a", "#f6f1e6")[(i % 2) + (j % 2)]
            d.rectangle((i * 20, j * 20, i * 20 + 19, j * 20 + 19), fill=c)
    im, d = s.cell("speisekarte", 100, 140, "#5a2320")
    d.rectangle((7, 7, 92, 132), outline="#d9b25a", width=2)
    fit_text(d, (16, 40, 84, 66), "Speisen", "serif", "#e8cf8c")
    fit_text(d, (16, 72, 84, 90), "& Getränke", "script", "#e8cf8c")
    im, d = s.cell("reserviert", 110, 60, "#f7f3e8")
    fit_text(d, (8, 12, 102, 46), "Reserviert", "script", "#4a2a20")


def _font(name, size):
    from shopkit import font
    return font(name, size)


# --------------------------------------------------------------------------------------------------- Tafeln und Bilder
def tafeln():
    """Tafel 0,98 x 0,88 im Rahmen; Ursprung unten an der Wand, Rücken −z."""
    out = []
    for k, (key, *_rest) in enumerate(BOARDS):
        p = Shop("gtafel_" + key, ground=False, ao=0.0)
        col = ["#3a2417", "#1d1d1f", "#6a4426", "#c9bfa8"][k % 4]
        p.plate("nussbaum" if k % 4 != 1 else "lack", rrect(0.98, 0.88, 0.006, (0, 0.44)).difference(rrect(0.915, 0.815, 0.003, (0, 0.44))), 0.0, 0.034, col, bevel=0.005)
        p.box("matt", (0, 0.44, 0.011), (0.93, 0.83, 0.020), "#1a1a1a", n=0)
        p.label("gt_" + key, (0, 0.44, 0.0225), (0.915, 0.815))
        out.append(p)
    return out


def wandbilder():
    """Großes Wandbild 1,46 x 0,96; Ursprung in der Mitte, Rücken −z."""
    out = []
    for k, key in enumerate(MURALS):
        p = Shop("wandbild_" + key, ground=False, ao=0.0)
        col = ["#c9a56a", "#e8e2d4", "#2b2623", "#8a5f3a"][k % 4]
        p.plate("lackholz", rrect(1.46, 0.96, 0.004).difference(rrect(1.39, 0.89, 0.002)), 0.0, 0.032, col, bevel=0.005)
        p.box("matt", (0, 0, 0.010), (1.42, 0.92, 0.018), "#1a1a1a", n=0)
        p.label("wb_" + key, (0, 0, 0.0205), (1.40, 0.90))
        out.append(p)
    return out


NEON = {
    "glas": ("#ff4f9a", [[(-0.2, 0.22), (0.2, 0.22), (0.0, 0.0), (-0.2, 0.22)], [(0, 0), (0, -0.24)], [(-0.13, -0.24), (0.13, -0.24)]], ("#ffd24a", [[(0.06, 0.12), (0.26, 0.34)]])),
    "eis": ("#7fe6ff", [[(-0.13, 0.0), (0.0, -0.32), (0.13, 0.0), (-0.13, 0.0)]], ("#ff8fb8", [[(0.15 * math.cos(math.radians(a)), 0.02 + 0.19 * math.sin(math.radians(a))) for a in range(0, 181, 15)]])),
    "pizza": ("#ffb03a", [[(-0.24, 0.16), (0.24, 0.16), (0.0, -0.28), (-0.24, 0.16)]], ("#ff4a3a", [[(x + 0.045 * math.cos(math.radians(a)), y + 0.045 * math.sin(math.radians(a))) for a in range(0, 361, 45)] for x, y in ((-0.08, 0.07), (0.09, 0.05), (0.0, -0.09))])),
    "herz": ("#ff3a55", [[(0.017 * 16 * math.sin(t) ** 3, 0.017 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))) for t in np.linspace(0, 2 * math.pi, 26)]], None),
    "blitz": ("#5cf0d8", [[(0.06, 0.32), (-0.16, -0.02), (-0.01, -0.02), (-0.08, -0.32), (0.17, 0.06), (0.02, 0.06), (0.06, 0.32)]], None),
    "bier": ("#ffc24a", [[(-0.14, 0.18), (-0.12, -0.24), (0.1, -0.24), (0.12, 0.18)], [(0.12, 0.1), (0.24, 0.08), (0.24, -0.1), (0.11, -0.12)]], ("#fff3dc", [[(-0.16, 0.18), (-0.1, 0.27), (-0.02, 0.21), (0.05, 0.28), (0.14, 0.2), (0.12, 0.17), (-0.16, 0.18)]])),
}


def neon():
    """Leuchtzeichen aus Glasrohr, rund 0,55 m; Ursprung in der Mitte, Rücken −z."""
    out = []
    for key, (col, lines, more) in NEON.items():
        p = Shop("neon_" + key, ground=False, ao=0.0)
        p.plate("lack", rrect(0.62, 0.78, 0.05), 0.0, 0.014, "#141416", bevel=0.004)
        for c, ls in ((col, lines),) + ((more,) if more else ()):
            for ln in ls:
                q = [(x, y, 0.035) for x, y in ln]
                for x, y, _z in (q[0], q[len(q) // 2]):
                    p.rod("lack", (x, y, 0.012), (x, y, 0.034), 0.006, "#2a2a2c", sides=6)
                p.glow = 3.4
                for a, b in zip(q, q[1:]):
                    p.rod("licht", a, b, 0.0085, c, sides=7)
                p.glow = 0.0
        out.append(p)
    return out


# --------------------------------------------------------------------------------------------------- Tische
def tisch_marmor():
    """Runder Kaffeehaustisch, Marmor auf Gusseisen, 0,70 m."""
    p = Shop("tisch_marmor", ao=0.2)
    p.wear = 0.5
    p.lathe("eisen", [(0.24, 0), (0.245, 0.012), (0.2, 0.03), (0.07, 0.06), (0.035, 0.12), (0.028, 0.35), (0.04, 0.39), (0.028, 0.43), (0.03, 0.62), (0.06, 0.68), (0.16, 0.715), (0.16, 0.722)], "#22211f", seg=24)
    p.lathe("messing", [(0.338, 0.722), (0.35, 0.726), (0.35, 0.744), (0.342, 0.748)], "#b98f3c", seg=32)
    p.lathe("marmor", [(0.0, 0.721), (0.34, 0.721), (0.342, 0.7495), (0.336, 0.752), (0, 0.752)], "#e9e6df", seg=32)
    p.solid((0, 0.37, 0), (0.62, 0.75, 0.62))
    return p


def tisch_wirt():
    """Quadratischer Wirtstisch 0,80 x 0,80 mit gedrechseltem Fußkreuz und Ablagekante."""
    p = Shop("tisch_wirt", split=0.3, ao=0.22)
    p.wear = 0.67
    for a in (0, 90):
        p.place((0, 0, 0), rot(a + 45))
        p.box("nussbaum", (0, 0.045, 0), (0.78, 0.07, 0.075), "#4a2c19", bevel=0.012, n=2)
        p.place()
    p.lathe("nussbaum", [(0.055, 0.07), (0.06, 0.12), (0.035, 0.18), (0.05, 0.3), (0.055, 0.42), (0.034, 0.52), (0.055, 0.62), (0.055, 0.70)], "#5a3620", seg=18)
    p.box("nussbaum", (0, 0.69, 0), (0.62, 0.05, 0.62), "#4a2c19", bevel=0.005)
    p.box("eiche", (0, 0.732, 0), (0.80, 0.036, 0.80), "#8a5a34", bevel=0.010, n=2)
    p.solid((0, 0.37, 0), (0.74, 0.75, 0.74))
    return p


def tisch_schmal():
    """Moderner Tisch 0,70 x 0,70: helle Platte (einfärbbar) auf schwarzem Stahlgestell."""
    p = Shop("tisch_schmal", ao=0.18)
    p.wear = 0.4
    for s in (-1, 1):
        for q in (-1, 1):
            p.box("lack", (s * 0.30, 0.355, q * 0.30), (0.026, 0.71, 0.026), "#1d1e20", bevel=0.003)
        p.box("lack", (s * 0.30, 0.70, 0), (0.026, 0.026, 0.60), "#1d1e20", bevel=0.003)
        p.box("lack", (0, 0.70, s * 0.30), (0.60, 0.026, 0.026), "#1d1e20", bevel=0.003)
    p.tint = True
    p.box("lackholz", (0, 0.731, 0), (0.70, 0.038, 0.70), "#d8b98a", bevel=0.006, n=2)
    p.tint = False
    p.solid((0, 0.37, 0), (0.66, 0.75, 0.66))
    return p


def tisch_lang():
    """Langer Wirtshaustisch 1,60 x 0,75, dicke Platte auf Wangen."""
    p = Shop("tisch_lang", split=0.3, ao=0.22)
    p.wear = 0.8
    side = Polygon([(-0.32, 0), (-0.2, 0), (-0.16, 0.05), (0.16, 0.05), (0.2, 0), (0.32, 0), (0.24, 0.12), (0.16, 0.35), (0.24, 0.60), (0.32, 0.696), (-0.32, 0.696), (-0.24, 0.60), (-0.16, 0.35), (-0.24, 0.12)])
    for s in (-1, 1):
        p.place((s * 0.62, 0, 0), rot(90))
        p.plate("eiche", side, -0.025, 0.025, "#6b4426", bevel=0.005)
        p.place()
    p.box("eiche", (0, 0.34, 0), (1.28, 0.09, 0.035), "#6b4426", bevel=0.005)
    for k in range(3):
        p.box("eiche", (0, 0.72, -0.25 + 0.25 * k), (1.60, 0.055, 0.2485), ("#94633a", "#8c5c35", "#996940")[k], bevel=0.007, n=2)
    p.solid((0, 0.37, 0), (1.5, 0.75, 0.70))
    return p


def bank_lang():
    """Wirtshausbank 1,60 m ohne Lehne, Sitz 0,47."""
    p = Shop("bank_lang", split=0.3, ao=0.18)
    p.wear = 0.8
    for s in (-1, 1):
        p.place((s * 0.6, 0, 0), rot(90))
        p.plate("eiche", Polygon([(-0.15, 0), (-0.09, 0), (0, 0.06), (0.09, 0), (0.15, 0), (0.11, 0.43), (-0.11, 0.43)]), -0.02, 0.02, "#6b4426", bevel=0.004)
        p.place()
    p.box("eiche", (0, 0.24, 0), (1.2, 0.07, 0.028), "#6b4426", bevel=0.004)
    p.box("eiche", (0, 0.448, 0), (1.60, 0.042, 0.30), "#94633a", bevel=0.010, n=2)
    p.solid((0, 0.23, 0), (1.55, 0.47, 0.28))
    return p


def fass_tisch():
    """Stehtisch: Fass mit runder Platte, 1,08 hoch."""
    p = Shop("fass_tisch", split=0.3, ao=0.2)
    p.wear = 0.67
    prof = [(0.235, 0), (0.262, 0.14), (0.285, 0.32), (0.292, 0.47), (0.285, 0.62), (0.262, 0.80), (0.235, 0.94)]
    p.lathe("eiche", prof, "#7a4c2a", seg=26)
    p.lathe("eiche", [(0.235, 0.94), (0.0, 0.94)], "#6a4124", seg=26)
    for y in (0.07, 0.24, 0.69, 0.86):
        r = float(np.interp(y, [q[1] for q in prof], [q[0] for q in prof]))
        p.lathe("eisen", [(r + 0.001, y - 0.022), (r + 0.006, y - 0.02), (r + 0.006, y + 0.02), (r + 0.001, y + 0.022)], "#3a3835", seg=26)
    p.lathe("messing", [(0.0, 0.0), (0.022, 0.0), (0.02, 0.02), (0.0, 0.022)], "#b98f3c", seg=12, axis="z", center=(0, 0.47, 0.286))
    p.box("eiche", (0, 0.995, 0), (0.10, 0.12, 0.10), "#5c3820", bevel=0.004)
    p.lathe("eiche", [(0, 1.05), (0.33, 1.05), (0.34, 1.058), (0.34, 1.078), (0.333, 1.085), (0, 1.085)], "#94633a", seg=32)
    p.solid((0, 0.54, 0), (0.58, 1.08, 0.58))
    return p


# --------------------------------------------------------------------------------------------------- Stühle und Bänke
def stuhl_kaffeehaus():
    """Bugholzstuhl mit rundem Sitz und zwei Bögen in der Lehne; schaut nach +z."""
    p = Shop("stuhl_kaffeehaus", ao=0.14)
    p.wear = 0.5
    col = "#3b2115"
    for x, z, tx, tz in ((-0.15, 0.15, -0.19, 0.2), (0.15, 0.15, 0.19, 0.2)):
        p.tube("nussbaum", [(tx, 0, tz), (x * 1.08, 0.25, z * 1.1), (x, 0.455, z)], [0.012, 0.015, 0.016], col, sides=8)
    back = [(-0.2, 0, -0.23), (-0.175, 0.25, -0.18), (-0.165, 0.46, -0.165), (-0.178, 0.68, -0.205), (-0.168, 0.78, -0.222), (-0.13, 0.855, -0.236), (-0.07, 0.894, -0.243), (0, 0.906, -0.245), (0.07, 0.894, -0.243), (0.13, 0.855, -0.236), (0.168, 0.78, -0.222), (0.178, 0.68, -0.205), (0.165, 0.46, -0.165), (0.175, 0.25, -0.18), (0.2, 0, -0.23)]
    p.tube("nussbaum", back, 0.0145, col, sides=8)
    inner = [(-0.095, 0.462, -0.16), (-0.105, 0.62, -0.19), (-0.095, 0.70, -0.206), (-0.055, 0.757, -0.218), (0, 0.777, -0.222), (0.055, 0.757, -0.218), (0.095, 0.70, -0.206), (0.105, 0.62, -0.19), (0.095, 0.462, -0.16)]
    p.tube("nussbaum", inner, 0.010, col, sides=7)
    p.tube("nussbaum", [(0, 0.775, -0.222), (0, 0.9, -0.244)], 0.009, col, sides=6)
    p.tube("nussbaum", [(0.155 * math.cos(a), 0.22, 0.155 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 22)], 0.009, col, sides=6, cap=False)
    for x, z in ((-0.155, 0.155), (0.155, 0.155), (-0.172, -0.175), (0.172, -0.175)):
        p.rod("nussbaum", (x * 0.7, 0.22, z * 0.7), (x * 1.02, 0.225, z * 1.02), 0.008, col, sides=6)
    p.lathe("nussbaum", [(0.0, 0.448), (0.195, 0.448), (0.208, 0.458), (0.208, 0.474), (0.196, 0.482), (0.18, 0.480)], col, seg=28)
    p.lathe("geflecht", [(0.181, 0.480), (0.09, 0.476), (0, 0.475)], "#c9a468", seg=28)
    p.solid((0, 0.24, 0), (0.38, 0.48, 0.38))
    p.solid((0, 0.68, -0.21), (0.36, 0.44, 0.05))
    return p


def stuhl_polster():
    """Gepolsterter Stuhl, Bezug einfärbbar, dunkle Holzbeine; schaut nach +z."""
    p = Shop("stuhl_polster", ao=0.16)
    p.wear = 0.33
    for s in (-1, 1):
        p.rod("nussbaum", (s * 0.19, 0, 0.19), (s * 0.165, 0.40, 0.165), 0.014, "#2e1c12", sides=8)
        p.rod("nussbaum", (s * 0.19, 0, -0.21), (s * 0.165, 0.40, -0.165), 0.014, "#2e1c12", sides=8)
    p.box("nussbaum", (0, 0.395, 0), (0.42, 0.05, 0.42), "#2e1c12", bevel=0.01)
    p.tint = True
    p.box("stoff_fein", (0, 0.455, 0.005), (0.46, 0.085, 0.45), "#6d3b34", bevel=0.032, n=3)
    p.place((0, 0.46, -0.195), rot(0, -9))
    p.box("stoff_fein", (0, 0.20, 0), (0.44, 0.42, 0.065), "#6d3b34", bevel=0.030, n=3)
    p.place()
    p.tint = False
    p.solid((0, 0.24, 0), (0.44, 0.48, 0.44))
    p.solid((0, 0.68, -0.22), (0.44, 0.42, 0.08))
    return p


def barhocker_polster():
    """Barhocker mit Polstersitz (einfärbbar), kleiner Lehne und Fußring; Sitz 0,76."""
    p = Shop("barhocker_polster", ao=0.12)
    p.wear = 0.5
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.rod("eisen", (sx * 0.19, 0, sz * 0.19), (sx * 0.12, 0.70, sz * 0.12), 0.0125, "#1c1c1e", sides=8)
    q = 0.162
    p.tube("eisen", [(-q, 0.27, -q), (q, 0.27, -q), (q, 0.27, q), (-q, 0.27, q), (-q, 0.27, -q)], 0.009, "#1c1c1e", sides=6)
    p.lathe("eisen", [(0, 0.695), (0.17, 0.695), (0.17, 0.708), (0, 0.708)], "#1c1c1e", seg=20)
    p.tint = True
    p.lathe("leder", [(0.0, 0.706), (0.175, 0.706), (0.19, 0.722), (0.19, 0.742), (0.172, 0.76), (0.10, 0.767), (0, 0.768)], "#8a3b2a", seg=26, crease=60)
    arc = [(0.183 * math.sin(math.radians(a)), 0.855, -0.183 * math.cos(math.radians(a))) for a in range(-66, 67, 12)]
    p.tube("leder", arc, 0.024, "#8a3b2a", sides=10, flat=2.0)
    p.tint = False
    for a in (-50, 50):
        x, z = 0.185 * math.sin(math.radians(a)), -0.185 * math.cos(math.radians(a))
        p.rod("eisen", (x * 0.8, 0.703, z * 0.8), (x, 0.845, z), 0.008, "#1c1c1e", sides=6)
    p.solid((0, 0.38, 0), (0.36, 0.76, 0.36))
    return p


def _polster(p, w, back, col, y=0.0, d=0.56, mat="leder", chan=6, seat=0.47):
    """Bank mit Sockel, Sitz und gesteppter Lehne; Rücken bei z=0, Sitz nach +z."""
    p.box("matt", (0, 0.05, d * 0.5 - 0.02), (w - 0.06, 0.10, d - 0.10), "#141210", n=0)
    p.box("nussbaum", (0, 0.215, d * 0.5 - 0.005), (w, 0.25, d - 0.035), "#2f1c12", bevel=0.006)
    p.tint = True
    old, p.wear = p.wear, 0.0
    p.box(mat, (0, (0.33 + seat) / 2, d * 0.5 + 0.03), (w - 0.008, seat - 0.33, d - 0.06), col, bevel=0.035, n=3)
    n = max(2, round(w * chan / 1.2))
    s = (w - 0.008) / n
    for k in range(n):
        p.box(mat, (-(w - 0.008) / 2 + s * (k + 0.5), (seat - 0.02 + back) / 2, 0.075), (s, back - seat + 0.02, 0.10), col, bevel=0.032, n=3)
    p.tint = False
    p.wear = old
    p.box("nussbaum", (0, (0.09 + back) / 2, 0.018), (w, back - 0.09, 0.036), "#2f1c12", bevel=0.004)
    p.box("nussbaum", (0, back + 0.012, 0.055), (w, 0.03, 0.11), "#3b2417", bevel=0.008, n=2)


def nischenbank():
    """Sitzbank für die Nische, 1,20 m, Sitz 0,47, Lehne 1,10; Rücken an der Wand, Bezug einfärbbar."""
    p = Shop("nischenbank", split=0.3, ao=0.2)
    p.wear = 0.4
    _polster(p, 1.2, 1.08, "#7a2c25")
    p.solid((0, 0.24, 0.28), (1.2, 0.48, 0.56))
    p.solid((0, 0.70, 0.06), (1.2, 0.80, 0.12))
    return p


def nischenbank_kurz():
    p = Shop("nischenbank_kurz", split=0.3, ao=0.2)
    p.wear = 0.4
    _polster(p, 0.7, 1.08, "#7a2c25")
    p.solid((0, 0.24, 0.28), (0.7, 0.48, 0.56))
    p.solid((0, 0.70, 0.06), (0.7, 0.80, 0.12))
    return p


def bank_eckig():
    """Holzbank mit hoher Bretterlehne für Brauhaus und Kneipe, 1,20 m, mit losem Kissen."""
    p = Shop("bank_eckig", split=0.3, ao=0.2)
    p.wear = 0.67
    p.box("eiche", (0, 0.215, 0.27), (1.18, 0.43, 0.03), "#5c3820", bevel=0.004)
    for s in (-1, 1):
        p.place((s * 0.585, 0, 0), rot(-90))
        p.plate("eiche", Polygon([(0.0, 0), (0.44, 0), (0.44, 0.44), (0.12, 0.47), (0.10, 1.12), (0.0, 1.12)]), -0.015, 0.015, "#6b4426", bevel=0.004)
        p.place()
    p.box("eiche", (0, 0.445, 0.235), (1.16, 0.035, 0.45), "#7c5130", bevel=0.006, n=2)
    for k in range(8):
        p.box("eiche", (-0.5075 + 0.145 * k, 0.79, 0.022), (0.1435, 0.66, 0.022), mix("#6b4426", "#84572f", (k * 5 % 8) / 8), bevel=0.004)
    p.box("eiche", (0, 1.125, 0.045), (1.2, 0.035, 0.10), "#5c3820", bevel=0.008, n=2)
    p.tint = True
    p.box("stoff_fein", (0, 0.478, 0.25), (1.08, 0.04, 0.38), "#6a2a26", bevel=0.018, n=2)
    p.tint = False
    p.solid((0, 0.24, 0.23), (1.2, 0.48, 0.46))
    p.solid((0, 0.80, 0.05), (1.2, 0.66, 0.10))
    return p


def sofa():
    """Zweisitzer 1,55 m, Bezug einfärbbar; Rücken −z, Mitte im Ursprung."""
    p = Shop("sofa", split=0.3, ao=0.2)
    for s in (-1, 1):
        for z in (-0.3, 0.3):
            p.rod("nussbaum", (s * 0.68, 0, z), (s * 0.68, 0.13, z), 0.02, "#2e1c12", sides=8)
    p.tint = True
    p.box("stoff", (0, 0.22, 0), (1.50, 0.20, 0.76), "#3f5a5c", bevel=0.03, n=2)
    for s in (-1, 1):
        p.box("stoff", (s * 0.315, 0.39, 0.055), (0.625, 0.17, 0.66), "#3f5a5c", bevel=0.05, n=3)
        p.box("stoff", (s * 0.705, 0.38, 0.0), (0.16, 0.46, 0.80), "#3f5a5c", bevel=0.06, n=3)
        p.place((s * 0.315, 0.42, -0.255), rot(0, -10))
        p.box("stoff", (0, 0.21, 0), (0.625, 0.44, 0.16), "#3f5a5c", bevel=0.06, n=3)
        p.place()
    p.box("stoff", (0, 0.46, -0.35), (1.42, 0.62, 0.10), "#3f5a5c", bevel=0.04, n=2)
    p.tint = False
    p.solid((0, 0.24, 0), (1.55, 0.48, 0.80))
    p.solid((0, 0.62, -0.32), (1.5, 0.42, 0.18))
    return p


# --------------------------------------------------------------------------------------------------- Tischdecken und Gedeck
def _decke(name, w, d, cell=None):
    p = Shop(name, ground=False, ao=0.0)
    p.wear = 0.0
    p.tint = cell is None
    if cell:
        for i in range(-2, 2) if w > 1 else range(-1, 1):
            for j in (-1, 0):
                n = 4 if w > 1 else 2
                p.label(cell, ((i + 0.5) * w / n, 0.0035, (j + 0.5) * d / 2), (w / n, d / 2), turn=rot(0, -90))
    else:
        p.box("stoff_fein", (0, 0.002, 0), (w, 0.004, d), "#f4f1ea", n=0)
    # Überhang mit sanften Falten: vier Bahnen, oben an der Kante
    pts = [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
    for k in range(4):
        a, b = np.array(pts[k]), np.array(pts[(k + 1) % 4])
        n = max(8, int(np.linalg.norm(b - a) / 0.05))
        t = (b - a) / np.linalg.norm(b - a)
        out = np.array([t[1], -t[0]])
        pos, nrm, tri = [], [], []
        for i in range(n + 1):
            f = i / n
            q = a + (b - a) * f
            for lv, y in enumerate((0.0035, -0.09, -0.19)):
                o = lv * (0.008 + 0.006 * math.sin(f * n * 1.3))
                e = q + out * o + t * 0.007 * lv * (2 * f - 1)
                pos.append((e[0], y, e[1]))
                nrm.append((out[0] + t[0] * 0.35 * math.cos(f * n * 1.3), 0.05, out[1] + t[1] * 0.35 * math.cos(f * n * 1.3)))
        for i in range(n):
            for lv in range(2):
                m = i * 3 + lv
                tri += [(m, m + 1, m + 4), (m, m + 4, m + 3)]
        col = "#d98a84" if cell else "#f4f1ea"
        p.add("stoff_fein", pos, nrm, tri, col)
        p.add("stoff_fein", pos, -np.array(nrm), tri, col)
    return p


def decken():
    """Tischdecken: Ursprung in der Mitte der Tischplatte (Oberkante). Passend zu tisch_klein/tisch_schmal (0,70), tisch_wirt (0,80) und tisch_holz (1,20)."""
    return [_decke("decke_klein", 0.71, 0.71), _decke("decke_lang", 1.21, 0.76), _decke("decke_karo", 0.71, 0.71, "karo"), _decke("decke_karo_lang", 1.21, 0.76, "karo")]


def _teller(p, r=0.13, col=WHITE, y=0.0, c=(0, 0)):
    p.lathe("keramik", [(r * 0.55, y), (r * 0.6, y + 0.006), (r * 0.98, y + 0.018), (r, y + 0.021), (r * 0.96, y + 0.021), (r * 0.62, y + 0.0095), (0, y + 0.009)], col, seg=26, center=(c[0], 0, c[1]))


def _besteck(p, x0=0.165):
    for s, kind in ((-1, "g"), (1, "m")):
        x = s * x0
        p.box("chrom", (x, 0.003, 0.03), (0.011, 0.004, 0.115), "#cfd2d4", bevel=0.0015)
        if kind == "g":
            p.box("chrom", (x, 0.0035, -0.045), (0.022, 0.003, 0.04), "#cfd2d4", bevel=0.001)
            for k in range(3):
                p.box("chrom", (x - 0.008 + 0.008 * k, 0.0035, -0.08), (0.004, 0.0025, 0.04), "#cfd2d4", n=0)
        else:
            p.box("chrom", (x, 0.0035, -0.065), (0.016, 0.0022, 0.10), "#dadcde", bevel=0.001)


def weinkelch(p, c, fill=None, k=1.0, seg=16):
    x, y, z = c
    p.alpha = 0.14
    p.lathe("glas", [(0.0, y + 0.001), (0.033 * k, y + 0.001), (0.008, y + 0.007), (0.0042, y + 0.02), (0.0042, y + 0.085 * k), (0.022, y + 0.10 * k), (0.037 * k, y + 0.135 * k), (0.036 * k, y + 0.165 * k), (0.030 * k, y + 0.20 * k)], "#e6efef", seg=seg, center=(x, 0, z), crease=60)
    if fill:
        p.lathe("lack", [(0.004, y + 0.0895 * k), (0.0205, y + 0.101 * k), (0.035 * k, y + 0.133 * k), (0, y + 0.1335 * k)], fill, seg=seg, center=(x, 0, z), crease=60)


def gedecke():
    """Gedeck für eine Person: Teller, Besteck, gefaltete Serviette, Weinglas. Platz vorn bei +z."""
    out = []
    for name, nap in (("gedeck", "#7a2c25"), ("gedeck_b", "#5f7a6a")):
        p = Shop(name, ao=0.05)
        p.wear = 0.0
        _teller(p)
        _besteck(p)
        p.plate("stoff_fein", Polygon([(-0.05, 0.0095), (0.05, 0.0095), (0.0, 0.105)]), -0.012, 0.012, nap, bevel=0.004)
        weinkelch(p, (0.125, 0, -0.135))
        out.append(p)
    return out


def _bits(p, name, n, area, cols, y, size=(0.022, 0.008, 0.014), mat="feucht"):
    rng = seed(p.name + name)
    for _ in range(n):
        a, q = rng.uniform(0, 6.28), math.sqrt(rng.random()) * area
        k = rng.uniform(0.7, 1.3)
        p.rbox(mat, (q * math.sin(a), y + rng.uniform(-0.002, 0.004), q * math.cos(a)), (size[0] * k, size[1], size[2] * k), cols[int(rng.integers(len(cols)))], n=0, turn=rot(rng.uniform(0, 180), rng.uniform(-20, 20)))


def speisen():
    """Volle Teller: Braten mit Klößen, Schnitzel, Nudeln, Suppe, Sushi, Salat."""
    out = []
    p = Shop("teller_braten", ao=0.04)
    _teller(p, 0.135)
    p.blob("feucht", (0, 0.012, 0), (0.095, 0.009, 0.09), "#5a2e14", rough=0.2, seg=16)
    for k in range(3):
        p.box("feucht", (-0.04 + 0.018 * k, 0.026 + 0.004 * k, 0.02), (0.075, 0.012, 0.055), "#7a4426", bevel=0.005, turn=rot(20, 0, 14))
    for k in range(2):
        p.blob("essen", (0.04, 0.036, -0.03 + 0.055 * k), (0.028, 0.026, 0.028), "#ecd9a6", seg=14, rings=8)
    _bits(p, "kohl", 26, 0.03, ["#8a2f5a", "#a33f6a", "#6a2348"], 0.024)
    out.append(p)
    p = Shop("teller_schnitzel", ao=0.04)
    _teller(p, 0.14)
    p.blob("essen", (-0.02, 0.021, 0.015), (0.092, 0.012, 0.065), "#c8842e", rough=0.35, seg=18, rings=8)
    rng = seed("pommes am schnitzel")
    for k in range(22):
        p.rbox("essen", (0.055 + rng.uniform(-0.03, 0.03), 0.018 + 0.012 * rng.random(), -0.05 + rng.uniform(-0.03, 0.03)), (0.055, 0.008, 0.008), mix("#e8b84c", "#d79a34", rng.random()), n=0, turn=rot(rng.uniform(0, 180), rng.uniform(-10, 10)))
    p.box("feucht", (-0.03, 0.034, 0.0), (0.035, 0.006, 0.02), "#f0d94a", bevel=0.002, turn=rot(30))
    out.append(p)
    p = Shop("teller_nudeln", ao=0.04)
    p.lathe("keramik", [(0.06, 0), (0.065, 0.004), (0.10, 0.03), (0.135, 0.038), (0.134, 0.041), (0.10, 0.035), (0.07, 0.012), (0, 0.010)], WHITE, seg=26)
    rng = seed("spaghetti")
    for k in range(20):
        a, r = rng.uniform(0, 6.28), rng.uniform(0.025, 0.065)
        c = (rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02))
        p.tube("feucht", [(c[0] + r * math.cos(a + t), 0.024 + 0.022 * (1 - r / 0.08) + 0.006 * math.sin(3 * t + a), c[1] + r * math.sin(a + t)) for t in np.linspace(0, 4.6, 11)], 0.0032, "#ecc873", sides=4)
    p.blob("feucht", (0, 0.022, 0), (0.07, 0.016, 0.07), "#e2b862", seg=14)
    p.blob("feucht", (0, 0.045, 0), (0.04, 0.012, 0.04), "#b2321f", rough=0.3, seg=14)
    p.leaf("blatt", (0, 0.055, 0), (0.03, 0.062, 0.01), 0.022, "#3f7a34")
    out.append(p)
    p = Shop("teller_suppe", ao=0.04)
    p.lathe("keramik", [(0.05, 0), (0.055, 0.005), (0.085, 0.04), (0.092, 0.062), (0.088, 0.062), (0.080, 0.045), (0, 0.044)], "#e9e2d0", seg=26)
    p.lathe("feucht", [(0.0805, 0.0462), (0, 0.0465)], "#c86a24", seg=26)
    _bits(p, "suppe", 14, 0.06, ["#e8d9a0", "#4f8a34", "#d98a2a"], 0.047, (0.012, 0.004, 0.012))
    out.append(p)
    p = Shop("teller_sushi", ao=0.04)
    p.wear = 0.0
    p.box("lackholz", (0, 0.016, 0), (0.27, 0.014, 0.15), "#2a1a12", bevel=0.003)
    for s in (-1, 1):
        p.box("lackholz", (s * 0.10, 0.005, 0), (0.02, 0.010, 0.13), "#2a1a12", n=0)
    for k in range(5):
        x = -0.10 + 0.045 * k
        p.box("essen", (x, 0.034, 0.03), (0.026, 0.022, 0.055), "#f4f1e6", bevel=0.008, n=2)
        p.box("feucht", (x, 0.047, 0.03), (0.028, 0.009, 0.064), ("#f0874a", "#d94a3a", "#f0874a", "#f3d9c4", "#d94a3a")[k], bevel=0.004, n=2)
    for k in range(6):
        c = (-0.105 + 0.036 * k, 0, -0.04)
        p.lathe("matt", [(0.0155, 0.023), (0.0155, 0.045)], "#1a2a20", seg=12, center=c)
        p.lathe("essen", [(0.0155, 0.045), (0.006, 0.0455)], "#f4f1e6", seg=12, center=c)
        p.lathe("feucht", [(0.006, 0.0455), (0, 0.046)], ("#f0874a", "#6aa03a")[k % 2], seg=8, center=c)
    out.append(p)
    p = Shop("teller_salat", ao=0.04)
    p.lathe("keramik", [(0.05, 0), (0.055, 0.005), (0.09, 0.04), (0.11, 0.055), (0.107, 0.056), (0.085, 0.036), (0, 0.030)], "#dfe4df", seg=26)
    p.blob("feucht", (0, 0.034, 0), (0.08, 0.022, 0.08), "#4a7a30", rough=0.3, seg=14)
    _bits(p, "salat", 46, 0.075, ["#6fa03e", "#8fbb55", "#3f6f2c", "#d63a24", "#eceed2"], 0.051, (0.034, 0.003, 0.022))
    out.append(p)
    return out


def tischdinge():
    """Kleines auf dem Tisch: Salz und Pfeffer, Speisekarte, Brotkorb, Öl und Essig, Reserviert-Schild, Gläser."""
    out = []
    p = Shop("menage", ao=0.03)
    p.box("eiche", (0, 0.012, 0), (0.15, 0.024, 0.07), "#7a4c2a", bevel=0.005)
    for s, col in ((-1, "#f2efe6"), (1, "#3a2a20")):
        p.lathe("keramik", [(0.017, 0.022), (0.019, 0.05), (0.013, 0.07)], col, seg=14, center=(s * 0.022 - 0.035, 0, 0))
        p.lathe("chrom", [(0.0145, 0.068), (0.0145, 0.080), (0.008, 0.088), (0, 0.089)], "#c9cdd0", seg=14, center=(s * 0.022 - 0.035, 0, 0))
    p.lathe("glas", [(0.018, 0.022), (0.018, 0.10), (0.007, 0.12), (0.007, 0.14)], "#dfeae4", seg=14, center=(0.045, 0, 0))
    p.lathe("feucht", [(0.0, 0.0225), (0.0165, 0.023), (0.0165, 0.085), (0, 0.0855)], "#c9a52a", seg=14, center=(0.045, 0, 0))
    p.lathe("chrom", [(0.0085, 0.137), (0.0085, 0.150), (0.003, 0.168), (0, 0.168)], "#c9cdd0", seg=10, center=(0.045, 0, 0))
    out.append(p)
    p = Shop("speisekarte", ao=0.02)
    for s in (-1, 1):
        p.place((0, 0.0, s * 0.032), rot(0 if s > 0 else 180, -13))
        p.label("speisekarte", (0, 0.105, 0.003), (0.15, 0.21))
        p.box("karton", (0, 0.105, 0.0), (0.15, 0.21, 0.004), "#5a2320", n=0)
        p.place()
    p.box("karton", (0, 0.205, 0), (0.15, 0.006, 0.030), "#5a2320", n=0)
    out.append(p)
    p = Shop("brotkorb", ao=0.05)
    p.lathe("geflecht", [(0.075, 0), (0.09, 0.012), (0.115, 0.065), (0.12, 0.068), (0.114, 0.070), (0.088, 0.018), (0, 0.014)], "#b98a4e", seg=24)
    p.lathe("stoff_fein", [(0.09, 0.022), (0.112, 0.066), (0.06, 0.05), (0, 0.045)], "#f2ead8", seg=12)
    rng = seed("brotkorb")
    for k in range(6):
        a = k * 1.05
        p.box("essen", (0.05 * math.sin(a), 0.066, 0.05 * math.cos(a)), (0.085, 0.016, 0.055), mix("#d9a864", "#b97a3a", rng.random()), bevel=0.006, turn=rot(rng.uniform(0, 180), rng.uniform(-24, 24), rng.uniform(-20, 20)))
    out.append(p)
    p = Shop("reserviert", ao=0.0)
    p.place((0, 0.0, 0.0), rot(0, -14))
    p.box("karton", (0, 0.036, 0), (0.11, 0.062, 0.002), "#f7f3e8", n=0)
    p.label("reserviert", (0, 0.036, 0.0014), (0.108, 0.059))
    p.place()
    p.box("nussbaum", (0, 0.006, 0), (0.12, 0.012, 0.04), "#4a2c19", bevel=0.003)
    out.append(p)
    for name, fill in (("weinglas_rot", "#4a0f18"), ("weinglas_weiss", "#dcc36a"), ("weinglas_leer", None)):
        p = Shop(name, ao=0.0)
        weinkelch(p, (0, 0, 0), fill)
        out.append(p)
    p = Shop("teller_stapel", ao=0.04)
    for k in range(9):
        _teller(p, 0.13, mix(WHITE, "#d9d4c8", (k * 3 % 5) / 8), y=0.008 * k)
    out.append(p)
    return out


BUILD = [tafeln, wandbilder, neon, tisch_marmor, tisch_wirt, tisch_schmal, tisch_lang, bank_lang, fass_tisch, stuhl_kaffeehaus, stuhl_polster, barhocker_polster,
         nischenbank, nischenbank_kurz, bank_eckig, sofa, decken, gedecke, speisen, tischdinge]
