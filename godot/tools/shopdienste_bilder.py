"""Bilder für build_shop_dienste.py (Auftrag 67): Reiseplakate, Filmplakate, Gemälde, Fotos, Spielkartons, Paketzettel, Etiketten, Tafeln.

Alle Orte auf den Plakaten, Titel, Marken und Preise sind erfunden oder allgemein; keine Logos, keine echten Personen, keine Fotos.
Dunkle Regel der Läden: benutzt, aber geputzt; deshalb nur wenig Alterung."""
import math
import random

from shop_art import Art, dark, flower, head, landscape, light

ITEMS = {}
SKIN = ["#f0c6a0", "#d9a27a", "#a86f4a", "#7a4a2e"]


def put(name, a, k=1.0):
    im = a.im
    from PIL import Image
    ITEMS[name] = im.resize((round(a.w * k), round(a.h * k)), Image.LANCZOS)


def reisen():
    for i, (kind, title, line, c) in enumerate([
            ("meer", "INSELTAGE", "eine Woche Sonne", "#f2b134"), ("berge", "HOCH HINAUS", "Hütten und Gipfel", "#d8452e"), ("wueste", "SANDMEER", "mit dem Zelt durch die Dünen", "#7a2a1c"),
            ("nacht", "NORDLICHT", "Winter am Polarkreis", "#57c7b0"), ("stadt", "WOCHENENDE", "Städte mit dem Nachtzug", "#2a3a6a"), ("wald", "WALDBADEN", "Ruhe unter Tannen", "#f4e8c8"),
            ("rhein", "FLUSSFAHRT", "vom Berg bis ans Meer", "#ffd06a"), ("feld", "LANDLUFT", "Ferien auf dem Hof", "#2f6b3a")]):
        a = Art(210, 300, "#f3ecdc", i)
        landscape(a, (10, 10, 200, 216), kind, i * 7 + 2)
        if kind == "meer":
            a.poly([(120, 150), (170, 150), (160, 160), (130, 160)], "#ffffff")
            a.poly([(145, 146), (145, 104), (168, 146)], c)
        if kind == "wueste":
            for x in (60, 84, 108):
                a.oval(x, 168, 8, 5, "#4a2a18")
                a.line([(x + 6, 166), (x + 11, 156)], "#4a2a18", 2)
                for q in (-5, 4):
                    a.line([(x + q, 170), (x + q, 182)], "#4a2a18", 1.6)
        if kind == "nacht":
            for q in range(5):
                a.soft(lambda d, q=q: d.line([(20 + q * 90, 60 + 20 * q), (180 + q * 30, 180), (380, 90 + q * 16)], fill=255, width=18), 9, 0.35)("#5de0b0")
        if kind == "nacht":
            a.poly([(10, 216), (10, 150), (60, 118), (104, 152), (150, 110), (200, 146), (200, 216)], "#c8dce8")
            a.poly([(10, 216), (10, 186), (90, 166), (200, 192), (200, 216)], "#eef4f6")
            a.poly([(130, 184), (146, 160), (162, 184)], "#a02a2a")
        a.rect(10, 216, 200, 290, "#20303c" if i % 2 else c)
        ink = "#f6efdf" if i % 2 or sum(int(c[k:k + 2], 16) for k in (1, 3, 5)) < 380 else "#20242a"
        a.text(105, 242, title, ["bebas", "anton", "deco", "abril"][i % 4], 40, ink, "mm", 176)
        a.text(105, 270, line, "sb", 15, ink, "mm", 176)
        put("reise%d" % i, a.age(0.1) or a)
    a = Art(520, 280, "#a9cfe0", 3)                                                    # Weltkarte, Umrisse frei gezeichnet
    r = random.Random(4)
    for x in range(0, 521, 40):
        a.line([(x, 0), (x, 280)], "#97c0d3", 0.8)
    for y in range(0, 281, 40):
        a.line([(0, y), (520, y)], "#97c0d3", 0.8)
    lands = [([(40, 40), (120, 28), (170, 50), (150, 90), (120, 110), (112, 140), (88, 118), (60, 96), (36, 66)], "#d8c06a"), ([(112, 146), (150, 150), (172, 178), (152, 214), (132, 262), (120, 232), (112, 188)], "#7fae5a"),
             ([(232, 48), (262, 34), (300, 44), (296, 78), (268, 92), (238, 88)], "#c9785a"), ([(234, 100), (286, 98), (318, 124), (302, 160), (286, 214), (268, 222), (256, 164), (232, 138)], "#e0a64c"),
             ([(300, 40), (380, 24), (470, 40), (488, 74), (440, 92), (420, 128), (392, 146), (372, 112), (336, 118), (306, 88)], "#9a8ac0"), ([(424, 184), (470, 176), (494, 206), (468, 232), (430, 220)], "#d8705a"),
             ([(180, 14), (214, 12), (206, 40), (186, 42)], "#eef2f0")]
    for pts, c in lands:
        rough = []
        for k, (x, y) in enumerate(pts):
            x1, y1 = pts[(k + 1) % len(pts)]
            for t in (0, 0.25, 0.5, 0.75):
                rough.append((x + (x1 - x) * t + r.uniform(-4, 4), y + (y1 - y) * t + r.uniform(-4, 4)))
        a.poly(rough, c)
        a.line(rough + [rough[0]], dark(c, 0.35), 1)
    for _ in range(16):
        x, y = r.choice(lands)[0][r.randint(0, 3)]
        a.oval(x + r.uniform(-12, 12), y + r.uniform(8, 20), 3, 3, "#c22a2a")
    a.rect(0, 0, 520, 280, None, 0, "#5a3a22", 5)
    put("weltkarte", a.age(0.15) or a)
    for i in range(10):                                                                # Kataloge
        a = Art(84, 118, "#ffffff", i)
        landscape(a, (0, 0, 84, 118), ["meer", "berge", "stadt", "feld", "wueste", "rhein", "wald", "meer", "nacht", "berge"][i], i + 60)
        c = ["#e8552e", "#1f6aa0", "#f0b52e", "#2f7a4a", "#a02a4a"][i % 5]
        a.rect(0, 0, 84, 26, c)
        a.text(42, 13, ["Sommer", "Berge", "Städte", "Familie", "Fernreise", "Fluss", "Aktiv", "Strand", "Winter", "Wandern"][i], "b", 18, "#ffffff", "mm", 78)
        a.rect(48, 96, 84, 118, "#ffffff")
        a.text(66, 107, "%d9 €" % (19 + i * 7), "b", 13, c, "mm")
        put("katalog%d" % i, a)


def filme():
    for i, (t, u, k, c, ink) in enumerate([
            ("DER LETZTE NACHTBUS", "Ein Krimi in einer Schicht", 0, "#0f1c3a", "#f6d56a"), ("GLASHERZ", "Eine Liebe auf Umwegen", 1, "#c23a5a", "#fff2ea"), ("TIEFENRAUSCH", "Da unten ist jemand", 2, "#0a4a5a", "#d6f5ee"),
            ("PLANET 9", "Niemand kommt zurück", 3, "#20123a", "#ff9a4a"), ("OMA FÄHRT SCHNELL", "Die Komödie des Jahres", 4, "#f0b52e", "#a01f1f"), ("STAUB", "Ein Western vom Rhein", 5, "#c8783a", "#2a140a"),
            ("DAS HAUS IM NEBEL", "Mach die Tür nicht auf", 6, "#26302a", "#e8e4d4"), ("KATER KARLO", "Sieben Leben, ein Fisch", 7, "#3aa0a8", "#ffffff")]):
        a = Art(240, 340, c, i)
        a.grad(light(c, 0.18), dark(c, 0.35))
        r = random.Random(i)
        if k == 0:
            landscape(a, (0, 60, 240, 250), "nacht", 3)
            a.rect(50, 190, 200, 244, "#c9302c", 8)
            for q in range(4):
                a.rect(60 + q * 34, 198, 88 + q * 34, 218, "#ffe9a0", 3)
            for x in (80, 168):
                a.oval(x, 246, 13, 13, "#101010")
        elif k == 1:
            head(a, 84, 150, 96, SKIN[0], "#3a1c12", "lang", "#f3dfd2", 3)
            head(a, 166, 162, 96, SKIN[2], "#17110d", "fade", "#33405a", 5)
        elif k == 2:
            for q in range(7):
                a.oval(120, 180, 120 - q * 15, 120 - q * 15, light("#0a4a5a", q * 0.07))
            a.oval(120, 180, 16, 24, "#0b1a20")
            a.line([(120, 156), (120, 40)], "#0b1a20", 2)
        elif k == 3:
            for _ in range(80):
                a.oval(r.random() * 240, r.random() * 260, 0.9, 0.9, "#ffffff")
            a.ball(130, 170, 74, 74, "#d8602a", 0.5)
            a.line([(20, 210), (240, 128)], "#f6c98a", 7)
        elif k == 4:
            a.oval(120, 196, 88, 52, "#d23a2a")
            a.oval(64, 236, 22, 22, "#1a1a1a")
            a.oval(176, 236, 22, 22, "#1a1a1a")
            head(a, 118, 130, 70, SKIN[0], "#d8d8d4", "bob", "#6a4a8a", 8)
        elif k == 5:
            a.oval(170, 110, 34, 34, "#f6e0a8")
            a.poly([(0, 250), (60, 200), (130, 232), (200, 190), (240, 220), (240, 340), (0, 340)], "#7a3a1c")
            a.poly([(100, 250), (108, 150), (132, 150), (140, 250)], "#1c100a")
            a.oval(120, 140, 14, 14, "#1c100a")
            a.oval(120, 132, 30, 6, "#1c100a")
        elif k == 6:
            a.poly([(60, 250), (60, 150), (120, 96), (180, 150), (180, 250)], "#101613")
            for x, y in ((84, 176), (140, 176), (112, 214)):
                a.rect(x, y, x + 16, y + 22, "#e8c25a")
            for q in range(4):
                a.soft(lambda d, q=q: d.ellipse([q * 80 - 60, 420 + q * 14, q * 80 + 340, 500 + q * 16], fill=255), 20, 0.4)("#aab4ac")
        else:
            a.oval(120, 182, 60, 54, "#e08a30")
            for s in (-1, 1):
                a.poly([(120 + s * 54, 160), (120 + s * 44, 104), (120 + s * 16, 134)], "#e08a30")
                a.oval(120 + s * 22, 172, 11, 14, "#ffffff")
                a.oval(120 + s * 20, 174, 5, 9, "#16240f")
            a.poly([(112, 192), (128, 192), (120, 200)], "#7a2a2a")
        a.para(12, 268, t, ["bebas", "abril", "anton", "monoton", "lobster", "slab", "crimson", "gloria"][k], 34, ink, 216, 0.98, True)
        a.text(120, 24, u, "sb", 16, ink, "mm", 214)
        a.greek(30, 326, 210, 334, light(c, 0.4), 2.4)
        put("film%d" % i, a)
    a = Art(400, 210, "#16161a", 1)
    a.text(200, 26, "HEUTE", "bebas", 38, "#f6c94a", "mm")
    for i, (t, s, z) in enumerate([("Der letzte Nachtbus", "Saal 1", "17:30  20:15"), ("Glasherz", "Saal 2", "18:00  20:45"), ("Oma fährt schnell", "Saal 1", "15:00"), ("Tiefenrausch", "Saal 2", "22:45")]):
        y = 66 + i * 34
        a.text(20, y, t, "sb", 24, "#f5f0e2", "lm", 186)
        a.text(216, y, s, "m", 18, "#9aa0a8", "lm")
        a.text(384, y, z, "b", 24, "#f6c94a", "rm")
        a.line([(20, y + 17), (384, y + 17)], "#3a3a42", 1)
    put("programm", a)
    a = Art(300, 230, "#7a1a22", 1)
    a.text(150, 28, "POPCORN & CO.", "bebas", 36, "#ffe7a8", "mm")
    for i, (t, z) in enumerate([("Popcorn süß", "4,50"), ("Popcorn salzig", "4,50"), ("Nachos mit Dip", "4,80"), ("Limo", "3,80"), ("Kaffee", "2,60")]):
        a.text(22, 70 + i * 32, t, "sb", 23, "#ffffff", "lm")
        a.text(278, 70 + i * 32, z, "b", 24, "#ffe7a8", "rm")
    put("kinopreise", a)


def malerei():
    for i, kind in enumerate(["berge", "meer", "feld", "rhein", "wald", None, None, None]):
        a = Art(280, 200, "#e8dfc8", i)
        r = random.Random(i + 11)
        if kind:
            landscape(a, (0, 0, 280, 200), kind, i + 21)
            for _ in range(260):                                                       # Pinselstriche
                x, y = r.random() * 280, r.random() * 200
                c = a.im.getpixel((int(x * 2), int(y * 2)))
                a.line([(x, y), (x + r.uniform(4, 16), y + r.uniform(-3, 3))], light("#%02x%02x%02x" % c, r.uniform(0, 0.25)), r.uniform(1.5, 4))
        elif i == 5:
            a.grad("#5a4a3a", "#2c221a")
            a.oval(140, 176, 120, 18, "#7a5a3a")
            for x, c in ((104, "#b8402a"), (136, "#d8a03a"), (166, "#7a9a3a")):
                a.ball(x, 150, 22, 21, c)
            a.poly([(190, 160), (188, 84), (196, 70), (196, 48), (208, 48), (208, 70), (216, 84), (214, 160)], "#2c4a34")
        elif i == 6:
            a.rect(0, 0, 280, 200, "#efe8da")
            for _ in range(9):
                x, y, w = r.random() * 260, r.random() * 180, r.uniform(20, 90)
                a.rect(x, y, x + w, y + r.uniform(16, 90), r.choice(["#c23a2a", "#e8b53a", "#22508a", "#1c1c20", "#e6dac4"]))
        else:
            a.grad("#d8e0dc", "#9ab0b8")
            for _ in range(14):
                flower(a, 60 + r.random() * 160, 50 + r.random() * 80, r.uniform(12, 26), r.choice(["#d9576a", "#f0c25a", "#f6f2e8", "#8a5ab0"]))
            a.poly([(110, 196), (104, 140), (176, 140), (170, 196)], "#4a6a8a")
        put("gemaelde%d" % i, a.age(0.15) or a)
    for i in range(12):
        a = Art(120, 88, "#ffffff", i)
        if i % 3 == 2:
            a.grad(["#e8d8c0", "#c8d8e0", "#dcc8d8", "#cfe0c8"][i // 3], "#8a9098")
            head(a, 44, 46, 36, SKIN[i % 4], ["#2a1a10", "#8a5a2a", "#d8b86a", "#17110d"][i // 3], ["lang", "fade", "bob", "wellen"][i // 3], ["#a03a3a", "#3a5a8a", "#4a7a4a", "#e0a030"][i // 3], i)
            head(a, 82, 50, 34, SKIN[(i + 1) % 4], "#3a2416", ["bart", "lang", "fade", "bob"][i // 3], "#444a5a", i + 9)
        else:
            landscape(a, (0, 0, 120, 88), ["rhein", "berge", "", "meer", "stadt", "", "wald", "feld", "", "nacht", "wueste"][i], i + 90)
        put("foto%02d" % i, a)
    for i in range(6):
        c = ["#1c1c22", "#d8a03a", "#a02a3a", "#2a5a6a", "#e8dfc8", "#5a3a7a"][i]
        a = Art(92, 92, c, i)
        r = random.Random(i)
        if i % 3 == 0:
            for q in range(6):
                a.oval(46, 52, 38 - q * 6, 38 - q * 6, [light(c, 0.35), c][q % 2])
        elif i % 3 == 1:
            head(a, 46, 46, 40, SKIN[i % 4], "#1a120e", "wellen", light(c, 0.3), i)
        else:
            for q in range(7):
                a.line([(0, 30 + q * 9), (92, 24 + q * 9 + r.uniform(-6, 6))], light(c, 0.1 * q), 4)
        a.text(46, 11, ["NACHTZUG", "Mina Holt", "DREI AKKORDE", "Kellerjazz", "Alte Lieder", "Rheinfunk"][i], "bebas", 16, "#f4ecda" if i != 4 else "#2a2018", "mm", 84)
        put("platte%d" % i, a)


def waren():
    for i, (t, c, u) in enumerate([("Drachenberg", "#7a2430", "Brettspiel"), ("Turmbau", "#e0902a", "ab 6 Jahren"), ("Seefahrer", "#1f5a8a", "2–4 Spieler"), ("Puzzle 500", "#2f8a5a", "Teile"), ("Zugbahn", "#c8302a", "Holz"), ("Zauberkasten", "#4a2a7a", "20 Tricks"),
                                  ("Wer war's?", "#e8c03a", "Ratespiel"), ("Forscherbox", "#1a8a9a", "Experimente"), ("Knetstudio", "#e06a9a", "6 Farben"), ("Rennstrecke", "#2a2c34", "mit Looping"), ("Tierlotto", "#6aa03a", "Merkspiel"), ("Burg", "#8a7a6a", "120 Steine")]):
        a = Art(132, 96, c, i)
        a.grad(light(c, 0.25), dark(c, 0.12))
        r = random.Random(i)
        if i == 3:
            landscape(a, (0, 0, 132, 96), "berge", 5)
            for x in range(0, 132, 18):
                a.line([(x, 0), (x + 4, 96)], "#ffffff", 0.7)
            for y in range(0, 96, 18):
                a.line([(0, y), (132, y + 3)], "#ffffff", 0.7)
        elif i % 4 == 0:
            for _ in range(5):
                a.poly([(r.random() * 132, 96), (r.random() * 132, r.uniform(30, 60)), (r.random() * 132, 96)], light(c, r.uniform(0.1, 0.5)))
            a.oval(104, 30, 13, 13, "#ffe28a")
        elif i % 4 == 1:
            for q in range(5):
                a.rect(80 + (q % 2) * 7, 78 - q * 13, 112 + (q % 2) * 7, 90 - q * 13, ["#d83a2a", "#f0c03a", "#2a7ac0", "#3aa05a", "#f4f0e4"][q])
        else:
            a.ball(104, 62, 24, 24, light(c, 0.4))
            for s in (-1, 1):
                a.oval(104 + s * 8, 58, 3, 4, "#1a1a1a")
            a.arc(104, 62, 12, 20, 160, "#1a1a1a", 2)
        a.text(8, 24, t, ["lobster", "bebas", "gloria", "anton", "slab"][i % 5], 28, "#ffffff", "lm", 116)
        a.text(8, 84, u, "sb", 13, "#ffffff", "lm", 70)
        put("spiel%02d" % i, a)
    for i in range(6):                                                                 # Schuhkartons, Stirnseite
        c = ["#c8bda6", "#20242a", "#b5472e", "#e9e5da", "#2f5a78", "#8a7a3a"][i]
        a = Art(112, 48, c, i)
        ink = "#22201c" if i in (0, 3) else "#f4efe2"
        a.text(8, 16, ["Sohle", "KANTE", "Laufgut", "Fein & Fest", "Regenzeit", "Wander"][i], ["serif", "bebas", "lobster", "crimson", "slab", "anton"][i], 22, ink, "lm", 62)
        a.rect(74, 6, 106, 42, "#ffffff")
        a.text(90, 15, str(36 + i * 2), "b", 18, "#111111", "mm")
        for x in range(12):
            a.rect(77 + x * 2.2, 26, 77 + x * 2.2 + 1.1, 38, "#111111")
        put("schuhkarton%d" % i, a)
    for i in range(3):                                                                 # Paketzettel
        a = Art(96, 66, "#fbfaf4", i)
        a.rect(0, 0, 96, 14, ["#e0a02a", "#2a6a8a", "#a03a2a"][i])
        a.text(6, 7, ["PAKET", "EILIG", "RÜCKSENDUNG"][i], "b", 12, "#ffffff", "lm")
        a.greek(6, 18, 52, 40, "#333333", 3)
        for x in range(26):
            if (x * 5 + i) % 3:
                a.rect(6 + x * 3.2, 44, 6 + x * 3.2 + 1.7, 61, "#111111")
        put("paket%d" % i, a)
    for i in range(10):                                                                # Tiegel, Dosen, Tee
        c = ["#f3d9d2", "#cfe0d4", "#e9e2d0", "#d8cfe4", "#c9dde6", "#7a4a2a", "#3f6b45", "#c98a2e", "#8a2f3a", "#2f4a5a"][i]
        a = Art(100, 56, c, i)
        ink = "#3a2c28" if i < 5 else "#f6eeda"
        a.text(50, 20, ["Rosenblatt", "Aloe", "Hafermilch", "Lavendel", "Meersalz", "Assam", "Kräutergarten", "Rooibos", "Früchte", "Earl Blau"][i], ["crimson", "pacifico", "serif", "brush", "abril"][i % 5], 20, ink, "mm", 88)
        a.line([(20, 34), (80, 34)], ink, 1)
        a.text(50, 44, "Creme 50 ml" if i < 5 else "loser Tee 100 g", "m", 11, ink, "mm")
        flower(a, 12, 12, 7, light(c, 0.5) if i > 4 else dark(c, 0.25), 5)
        put("tiegel%d" % i, a)
    for i in range(6):                                                                 # Hefte und Karten
        c = ["#2a4a7a", "#d8553a", "#3a7a5a", "#e8c24a", "#7a3a6a", "#f0ece0"][i]
        a = Art(60, 84, c, i)
        r = random.Random(i)
        if i % 2:
            for q in range(9):
                a.oval(r.random() * 60, r.random() * 84, r.uniform(3, 9), r.uniform(3, 9), light(c, r.uniform(0.2, 0.7)))
        a.rect(12, 14, 48, 34, "#ffffff")
        a.greek(16, 18, 44, 32, "#7a7a7a", 2.4)
        put("heft%d" % i, a)
    for i in range(8):
        a = Art(66, 92, ["#fff7ea", "#f6d8d0", "#d8e8e0", "#f4e4a8", "#e0d8ee", "#2c3a52", "#c8e0f0", "#f2efe6"][i], i)
        if i % 2 == 0:
            for q in range(5):
                flower(a, 14 + (q * 23) % 44, 34 + (q * 17) % 40, 9, ["#d9576a", "#f0a03a", "#5a8ac0", "#a05ab0"][(q + i) % 4])
        else:
            a.ball(33, 58, 17, 17, ["#d9576a", "#f0b53a", "#5ab0a0", "#e8e0c8"][i // 2])
            a.line([(33, 75), (30, 90)], "#7a6a5a", 1)
        a.text(33, 14, ["Danke", "Alles Gute", "Für dich", "Hurra!", "Glückwunsch", "Gute Reise", "Willkommen", "Alles Liebe"][i], "brush", 18, "#2a2420" if i != 5 else "#f4ecd8", "mm", 60)
        put("gruss%d" % i, a)
    for i in range(4):                                                                 # Zifferblätter
        a = Art(100, 100, ["#f6f2e6", "#1c2430", "#f0e2c0", "#ffffff"][i], i)
        ink = "#f0e8d0" if i == 1 else "#1c1814"
        a.oval(50, 50, 48, 48, None, ink, 2)
        for q in range(12):
            t = math.radians(q * 30)
            if i in (0, 2):
                a.text(50 + 38 * math.sin(t), 50 - 38 * math.cos(t), ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"][q] if i == 0 else str(q or 12), "serif", 12, ink, "mm")
            else:
                a.line([(50 + 36 * math.sin(t), 50 - 36 * math.cos(t)), (50 + 44 * math.sin(t), 50 - 44 * math.cos(t))], ink, 2.4)
        for ang, ln, wd in ((300 + 7 * i, 22, 3.4), (60, 33, 2.2)):
            t = math.radians(ang)
            a.line([(50, 50), (50 + ln * math.sin(t), 50 - ln * math.cos(t))], ink, wd)
        a.oval(50, 50, 3, 3, ink)
        put("zifferblatt%d" % i, a)


def tafeln():
    def liste(name, titel, rows, bg, fg, ton, w=220, h=300, f="abril"):
        a = Art(w, h, bg, 1)
        a.text(w / 2, 34, titel, f, 32, ton, "mm", w - 24)
        a.line([(24, 56), (w - 24, 56)], ton, 1.4)
        st = (h - 78) / len(rows)
        for i, (t, z) in enumerate(rows):
            a.text(16, 74 + i * st, t, "sb", min(20, st * 0.62), fg, "lm", w - 78)
            a.text(w - 16, 74 + i * st, z, "b", min(21, st * 0.66), ton, "rm")
        put(name, a)
    liste("preise_kosmetik", "Verwöhnzeit", [("Gesicht klassisch", "48"), ("Gesicht intensiv", "72"), ("Maniküre", "26"), ("Fußpflege", "34"), ("Brauen formen", "14"), ("Kurze Massage", "18"), ("Rücken 40 Min.", "45")], "#faf3ec", "#4a3a36", "#a8566a")
    liste("preise_nagel", "Nägel", [("Maniküre", "22"), ("Lack", "12"), ("Gel natur", "38"), ("Auffüllen", "29"), ("Muster je Nagel", "3"), ("Fußpflege", "32")], "#2c2230", "#f2e6ee", "#e88ab0", f="pacifico")
    liste("preise_schluessel", "Sofort-Dienst", [("Schlüssel", "8,50"), ("Sicherheitsschl.", "24"), ("Absätze", "14"), ("Sohlen", "36"), ("Gravur", "12"), ("Batterie Uhr", "9"), ("Stempel", "22")], "#f2d24a", "#1c1a16", "#a01f1f", f="anton")
    liste("preise_sonne", "Sonnenzeit", [("10 Minuten", "6"), ("15 Minuten", "8"), ("20 Minuten", "10"), ("Dusche 8 Min.", "9"), ("Zehnerkarte", "69")], "#e8782a", "#fff6e2", "#ffe27a", f="lobster")
    liste("preise_druck", "Kopie und Druck", [("A4 schwarzweiß", "0,10"), ("A4 farbig", "0,60"), ("A3 farbig", "1,20"), ("Plakat A1", "14"), ("Passbild", "12"), ("Bindung", "4,50"), ("Tasse bedruckt", "11")], "#eef4ea", "#20302a", "#2f8a3a", f="bebas")
    liste("preise_waesche", "Reinigung", [("Hemd", "2,90"), ("Hose", "6,50"), ("Mantel", "16"), ("Kleid", "12"), ("Bettwäsche", "9"), ("Eilig +50 %", "")], "#eaf2f8", "#22384a", "#2a5a8a", f="serif")
    a = Art(120, 60, "#101014", 1)
    a.text(60, 32, "SAAL 1", "bebas", 44, "#f6c94a", "mm")
    put("saal", a)
    for i in range(3):
        a = Art(176, 100, "#e8eef2", i)
        a.rect(0, 0, 176, 12, ["#22628c", "#7a4a2a", "#2f6b49"][i])
        if i == 0:
            landscape(a, (6, 18, 84, 66), "meer", 2)
            for q in range(6):
                a.rect(90, 18 + q * 12, 170, 27 + q * 12, "#ffffff" if q % 2 else "#d6e4ee")
                a.greek(94, 20 + q * 12, 150, 25 + q * 12, "#5a6a76", 2.4)
        else:
            for q in range(7):
                a.rect(6, 18 + q * 11, 170, 27 + q * 11, "#ffffff" if q % 2 else "#dfe6ea")
                a.greek(10, 20 + q * 11, 120, 25 + q * 11, "#5a6a76", 2.4)
        put("schirm%d" % i, a)
    a = Art(150, 52, "#1c2228", 1)
    a.rect(6, 6, 84, 46, "#9ad0e0", 3)
    a.greek(12, 12, 76, 40, "#24506a", 3)
    for q in range(8):
        a.rect(92 + (q % 4) * 14, 10 + (q // 4) * 18, 102 + (q % 4) * 14, 20 + (q // 4) * 18, ["#e8e8e4", "#e8e8e4", "#3aa05a", "#c83a2a"][q % 4], 2)
    put("bedienfeld", a)
    a = Art(330, 430, "#14181c", 1)                                                    # Schacht des Snackautomaten
    r = random.Random(5)
    cols = ["#c8302a", "#e8b53a", "#2a6ab0", "#3a8a4a", "#7a3a8a", "#e0702a", "#f0ece0", "#4a2a1a"]
    for y in range(6):
        for x in range(6):
            c = cols[(x // (1 + (y > 3)) + y * 3) % 8]
            bx, by = 10 + x * 53, 14 + y * 70
            a.rect(bx, by, bx + 45, by + 54, c, 5)
            a.rect(bx + 5, by + 16, bx + 40, by + 32, light(c, 0.75), 2)
            a.greek(bx + 9, by + 20, bx + 36, by + 29, dark(c, 0.4), 3)
            a.arc(bx + 22, by + 56, 16, 0, 180, "#8a9298", 2)
        a.rect(0, 70 + y * 70 - 4, 330, 76 + y * 70, "#aeb6ba")
        for x in range(6):
            a.text(32 + x * 53, 73 + y * 70, "%d%d" % (y + 1, x + 1), "b", 8, "#101010", "mm")
    put("snackschacht", a)
    a = Art(200, 200, "#f4efe2", 1)                                                    # Ohr im Schnitt
    a.oval(70, 100, 52, 76, "#e8b893")
    a.oval(74, 104, 34, 54, "#d99a78")
    a.oval(80, 112, 16, 24, "#a8604a")
    a.line([(90, 112), (150, 104)], "#a8604a", 11)
    a.oval(160, 98, 20, 20, "#c8a0c0")
    a.arc(160, 98, 11, 0, 300, "#7a4a8a", 4)
    for x, y, x1, y1 in ((60, 40, 120, 16), (100, 108, 130, 170), (164, 96, 176, 40)):
        a.line([(x, y), (x1, y1)], "#3a3a3a", 1)
        a.greek(x1 - 14, y1 - 4, x1 + 22, y1 + 4, "#3a3a3a", 3)
    a.text(100, 188, "So hören wir", "serif", 18, "#2a3a42", "mm")
    put("ohr", a)
    a = Art(200, 260, "#f6f2e8", 1)
    for i, c in enumerate(["#c8302a", "#e06a2a", "#e8b53a", "#b8c23a", "#3a9a4a", "#2a9a9a", "#2a6ab0", "#3a3a9a", "#7a3a9a", "#b03a7a", "#7a4a2a", "#1c1c20"]):
        for q in range(4):
            a.rect(10 + q * 46, 10 + i * 20, 52 + q * 46, 27 + i * 20, light(c, q * 0.2))
    put("farbkarte", a)


ALL = [reisen, filme, malerei, waren, tafeln]
