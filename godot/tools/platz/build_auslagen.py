#!/usr/bin/env python3
"""Schaufenster der Läden am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): je Ladenart ein Raum und davor eine Auslage, in Cycles gerechnet.

  PYTHONPATH=<bpy> python3 tools/platz/build_auslagen.py --cache=/ordner [--nur=baeckerei,mode] [--proben=64] [--klein]
  python3 tools/platz/build_auslagen.py --packen --cache=/ordner           fügt die Bilder zu den beiden Sammelbildern zusammen

Zwei Bilder je Art, beide aus derselben Kamera (Abstand CAM vor der Scheibe, die Öffnung W x H füllt das Bild genau aus):
  raum      RGB = Raum ohne Auslage (sRGB), A = Tiefe hinter der Scheibe / DEPTH
  auslage   RGB = Dinge vorn im Fenster, A = 0 leer, sonst 0.25 + 0.75 * Tiefe / NEAR
Der Shader (shaders/platz/schaufenster.gdshader) läuft durch die Tiefe und bekommt so eine echte Verschiebung beim Vorbeigehen.
`--cache` enthält m/<modell>/ (glTF 1K von Poly Haven) und t/ (Farbkarten)."""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
W, H, DEPTH, NEAR, CAM = 4.4, 2.65, 4.6, 0.75, 2.6
TOP = 0.46                          # Oberkante der Auslagefläche über dem Boden
SIZE = (2048, 1024)
OUT = os.path.join(HERE, "..", "..", "assets", "platz", "strasse")
KINDS = ["baeckerei", "cafe", "restaurant", "kneipe", "imbiss", "kiosk", "drogerie", "apotheke", "mode", "schuhe", "buch", "haushalt", "blumen", "reise",
         "metzger", "dienst"]


def shell(s, floor, wall, back=None, tile=1.6, wall_tex=None, ceiling=(236, 234, 228)):
    f = s.color(*floor) if isinstance(floor, tuple) else floor
    s.box((0, -0.05, -DEPTH / 2), (W + 0.4, 0.1, DEPTH), f, bevel=0, size=tile)
    s.box((0, H + 0.05, -DEPTH / 2), (W + 0.4, 0.1, DEPTH), s.color(ceiling, 0.9), bevel=0)
    m = s.color(wall, 0.85, texture=wall_tex)
    for x in (-1, 1):
        s.box((x * (W / 2 + 0.05), H / 2, -DEPTH / 2), (0.1, H, DEPTH), m, bevel=0, size=2.0)
    s.box((0, H / 2, -DEPTH - 0.05), (W + 0.4, H, 0.1), back or m, bevel=0, size=2.0)
    for x in (-1, 1):                # Fußleisten
        s.box((x * (W / 2 - 0.01), 0.05, -DEPTH / 2), (0.02, 0.1, DEPTH), s.color((210, 206, 198), 0.5), bevel=0)


def ceiling_lights(s, power, color, rows=2, cols=2, panel=True, size=(1.1, 0.16)):
    for j in range(rows):
        for i in range(cols):
            x, z = W * ((i + 0.5) / cols - 0.5), -0.9 - (DEPTH - 1.4) * (j + 0.3) / rows
            if panel:
                s.box((x, H - 0.015, z), (size[0], 0.03, size[1]), s.color(tuple(int(255 * c ** 0.45) for c in color), 0.5, glow=9.0), bevel=0)
            s.lamp(x, H - 0.05, z, power, color, size)


def stage_box(s, mat, back=0.62, cloth=None):
    """Podest der Auslage direkt hinter der Scheibe."""
    s.box((0, TOP - 0.02, -0.02 - back / 2), (W, 0.04, back), mat, size=1.0)
    s.box((0, TOP / 2 - 0.02, -back), (W, TOP - 0.04, 0.03), mat, size=1.0)


def window_lights(s, power=26.0, color=(1.0, 0.86, 0.7), n=5):
    for k in range(n):
        x = W * ((k + 0.5) / n - 0.5)
        s.lamp(x, H - 0.12, -0.28, power, color, target=(x * 0.96, TOP, -0.34), spot=1.25)


def baeckerei(s):
    wood = s.color((255, 236, 210), 0.45, texture="oak_veneer_01")
    shell(s, s.color((235, 225, 210), 0.35, texture="terrazzo_tiles"), (246, 226, 190))
    for x in (-1.55, -0.52, 0.52, 1.55):
        s.put("brotregal_a" if x < 0 else "brotregal_b", x, 0, -DEPTH + 0.02)
    for x, n in ((-1.5, "kuchenvitrine"), (-0.49, "kuchenvitrine_torten"), (0.52, "kuchenvitrine")):
        s.put(n, x, 0, -DEPTH + 1.75)
    s.put("theke_holz", 1.55, 0, -DEPTH + 1.75)
    s.put("kasse", 1.5, 0.97, -DEPTH + 1.75)
    s.put("tafel_baecker", -0.6, 2.02, -DEPTH + 0.35) if "tafel_baecker" in s.info else None
    for x in (-1.2, 0.0, 1.2):
        s.put("lampe_schirm", x, H, -DEPTH + 1.75, tint=(0.25, 0.2, 0.16))
        s.lamp(x, 1.7, -DEPTH + 1.75, 40, (1.0, 0.76, 0.5), 0.3)
    ceiling_lights(s, 45, (1.0, 0.86, 0.68))
    s.near = True
    stage_box(s, wood)
    s.haven("wicker_basket_01", -1.72, TOP, -0.36, 0.3, 0.8)
    s.line(["korb_broetchen", "korb_koerner", "korb_brezeln", "korb_kaesebroetchen"], -1.4, 0.75, TOP, -0.24, 0.04, 0.0, 0.05)
    s.box((-0.35, TOP + 0.13, -0.5), (2.1, 0.26, 0.2), wood)
    s.line(["brot_laib_a", "brot_laib_rund", "brot_laib_korn", "brot_laib_b", "brot_laib_c"], -1.35, 0.7, TOP + 0.26, -0.5, 0.05, 0.1, 0.12)
    for x, n in ((1.05, "torte_a"), (1.42, "obsttorte"), (1.8, "torte_b")):
        s.box((x, TOP + 0.07, -0.3), (0.12, 0.14, 0.12), s.color((235, 235, 232), 0.3))
        s.box((x, TOP + 0.145, -0.3), (0.34, 0.012, 0.34), s.color((245, 245, 242), 0.2))
        s.put(n, x, TOP + 0.151, -0.3)
    s.haven("croissant", 0.92, TOP, -0.12, 0.5)
    s.haven("croissant", 1.1, TOP, -0.1, -0.4)
    s.near = False
    window_lights(s)


def cafe(s):
    shell(s, s.color((230, 210, 190), 0.4, texture="herringbone_parquet"), (120, 136, 122), tile=2.0)
    for x in (-1.5, -0.3):
        s.put("cafe_buffet", x + 0.0, 0, -DEPTH + 0.02)
        s.put("rueckwand_cafe", x, 1.45, -DEPTH + 0.02)
    s.line(["tassen_stapel", "bohnentuete_a", "bohnentuete_b", "siruppflaschen", "bohnentuete_c", "keksglas"], -2.0, 0.2, 0.92, -DEPTH + 0.28, 0.06)
    for x in (-1.6, -0.6):
        s.put("theke_holz", x, 0, -DEPTH + 1.7)
    s.put("kuchenvitrine_torten", 0.42, 0, -DEPTH + 1.7)
    s.put("siebtraeger", -1.5, 0.97, -DEPTH + 1.65)
    s.put("kaffeemuehle", -0.9, 0.97, -DEPTH + 1.65)
    s.put("tafel_cafe", 1.45, 1.75, -DEPTH + 0.05)
    s.haven("pachira_aquatica_01", 1.75, 0, -DEPTH + 0.5, 0, 0.9)
    for x, z in ((-1.35, -1.5), (1.3, -1.7)):
        s.put("tisch_rund", x, 0, z)
        s.put("stuhl_bistro", x - 0.55, 0, z - 0.1, -math.pi / 2 + 3.1)
        s.put("stuhl_bistro", x + 0.5, 0, z + 0.2, math.pi / 2 + 3.3)
        s.put("cafe_tasse", x, 0.75, z)
        s.lamp(x, 1.9, z, 26, (1.0, 0.7, 0.42), 0.2)
        s.put("lampe_birne", x, H, z)
    for x in (-1.5, -0.5, 0.5):
        s.put("lampe_schirm", x, H, -DEPTH + 1.7, tint=(0.1, 0.1, 0.1))
        s.lamp(x, 1.7, -DEPTH + 1.7, 34, (1.0, 0.72, 0.45), 0.25)
    ceiling_lights(s, 14, (1.0, 0.8, 0.6), panel=False)
    s.near = True
    stage_box(s, s.color((190, 160, 130), 0.4, texture="dark_wood"), 0.45)
    s.haven("potted_plant_01", -1.85, TOP, -0.26, 0.4, 0.9)
    s.haven("potted_plant_04", 1.75, TOP, -0.26, 0.0, 1.1)
    s.line(["bohnentuete_a", "bohnentuete_c", "bohnentuete_b"], -1.45, -0.55, TOP, -0.2, 0.05, 0, 0.2)
    s.put("kuchenglocke", 0.0, TOP, -0.24)
    s.haven("carrot_cake", 0.55, TOP + 0.01, -0.24, 0.5)
    s.line(["tasse_latte", "cafe_tasse", "keksglas"], 0.85, 1.4, TOP, -0.2, 0.06, 0.4, 0.2)
    s.near = False
    window_lights(s, 12)


def restaurant(s):
    shell(s, s.color((225, 200, 175), 0.4, texture="wood_floor"), (150, 74, 56), tile=1.5)
    for x in (-1.5, -0.3, 0.9):
        s.put("weinregal" if x < 0.5 else "barregal", x, 0, -DEPTH + 0.02)
    for x in (-1.6, -0.6, 0.4):
        s.put("theke_holz", x, 0, -DEPTH + 1.3)
    for x, z in ((-1.3, -1.35), (1.15, -1.25), (1.2, -2.6), (-0.2, -2.0)):
        s.put("tisch_wirt", x, 0, z)
        s.put("decke_klein", x, 0.755, z) if "decke_klein" in s.info else None
        for dx, yw in ((-0.62, -math.pi / 2), (0.62, math.pi / 2)):
            s.put("stuhl_holz", x + dx, 0, z, yw + math.pi)
        s.put("gedeck", x - 0.18, 0.77, z)
        s.put("gedeck_b", x + 0.18, 0.77, z)
        s.put("weinglas_rot", x + 0.05, 0.77, z - 0.18)
        s.put("kerze", x, 0.77, z)
        s.put("lampe_kugel", x, H, z)
        s.lamp(x, 1.62, z, 26, (1.0, 0.68, 0.4), 0.2)
    s.put("wandbild_zitronen", 1.9, 1.55, -DEPTH + 0.05)
    ceiling_lights(s, 12, (1.0, 0.74, 0.5), panel=False)
    s.near = True
    stage_box(s, s.color((150, 120, 96), 0.4, texture="dark_wood"), 0.4)
    s.haven("wine_bottles_01", -1.6, TOP, -0.22, 0.0)
    s.haven("planter_pot_clay", 1.75, TOP, -0.22, 0, 0.8)
    s.haven("potted_plant_02", 1.2, TOP, -0.22, 0.6, 1.0)
    s.line(["weinglas_rot", "weinglas_weiss", "weinglas_leer"], -1.2, -0.75, TOP, -0.2, 0.06)
    s.haven("lemon", -0.45, TOP, -0.2)
    s.haven("lemon", -0.36, TOP, -0.16, 1.2)
    s.near = False
    window_lights(s, 9, (1.0, 0.74, 0.5))


def kneipe(s):
    shell(s, s.color((150, 120, 100), 0.45, texture="wood_floor_worn" if False else "wood_floor"), (92, 60, 42), s.color((130, 96, 70), 0.5, texture="dark_wood"), tile=1.5)
    for x in (-1.5, -0.3, 0.9):
        s.put("rueckbuffet", x, 0, -DEPTH + 0.05)
        s.line(["flaschenreihe", "flaschenreihe_b", "glaeserreihe"], x - 0.55, x + 0.6, 0.95, -DEPTH + 0.35, 0.02)
    for x in (-1.6, -0.6, 0.4, 1.4):
        s.put("theke_holz", x, 0, -DEPTH + 1.5, tint=(0.35, 0.2, 0.12))
        s.put("barhocker_holz", x + 0.2, 0, -DEPTH + 2.2, 0.3 * x)
    s.put("zapfanlage", -0.4, 0.97, -DEPTH + 1.5)
    s.line(["koelsch", "koelsch_leer", "koelsch"], 0.2, 0.9, 0.97, -DEPTH + 1.6, 0.05)
    s.put("dartscheibe", 1.95, 1.6, -2.4, -math.pi / 2)
    for x in (-1.3, 1.2):
        s.put("tisch_wirt", x, 0, -1.25)
        s.put("stuhl_holz", x - 0.6, 0, -1.3, math.pi / 2)
        s.put("stuhl_holz", x + 0.6, 0, -1.2, -math.pi / 2)
        s.put("koelsch", x - 0.1, 0.76, -1.2)
        s.put("lampe_schirm", x, H, -1.25, tint=(0.1, 0.25, 0.14))
        s.lamp(x, 1.66, -1.25, 18, (1.0, 0.62, 0.32), 0.2)
    for x in (-1.4, -0.2, 1.0):
        s.put("lampe_schirm", x, H, -DEPTH + 1.5, tint=(0.1, 0.25, 0.14))
        s.lamp(x, 1.66, -DEPTH + 1.5, 24, (1.0, 0.62, 0.32), 0.2)
        s.lamp(x, 2.3, -DEPTH + 0.5, 10, (1.0, 0.6, 0.3), 0.3)
    s.near = True
    stage_box(s, s.color((130, 96, 70), 0.4, texture="dark_wood"), 0.36)
    s.haven("potted_plant_04", -1.8, TOP, -0.22, 0, 1.0)
    s.haven("lantern_chandelier_01", 9, 9, 9) if False else None
    s.line(["flasche_bier_a", "flasche_bier_b"], 1.2, 1.9, TOP, -0.2, 0.05)
    s.put("neon_bier", 0.1, 1.95, -0.12) if "neon_bier" in s.info else None
    s.near = False
    window_lights(s, 4, (1.0, 0.64, 0.36), 3)


def imbiss(s):
    tile = s.color((245, 243, 236), 0.2, texture="square_tiled_wall")
    shell(s, s.color((190, 186, 180), 0.35, texture="large_floor_tiles_02"), (240, 226, 200), tile, tile=1.4)
    s.box((0, 1.0, -DEPTH + 0.3), (W, 0.05, 0.6), s.color((200, 202, 204), 0.3, 1.0))
    s.put("doener_grill", -1.45, 0.95, -DEPTH + 0.45)
    s.put("doener_fleisch", -1.45, 1.05, -DEPTH + 0.45) if "doener_fleisch" in s.info else None
    s.put("fritteuse", -0.4, 0.0, -DEPTH + 0.4)
    s.put("dunsthaube", -0.4, 1.7, -DEPTH + 0.35)
    s.put("kuehlschrank_getraenke", 1.7, 0, -DEPTH + 0.4)
    s.put("pizzaofen", 0.65, 0, -DEPTH + 0.5)
    for x in (-1.6, -0.6, 0.4):
        s.put("theke_stahl", x, 0, -DEPTH + 1.8)
    s.put("salattheke", -1.0, 0.97, -DEPTH + 1.75) if "salattheke" in s.info else None
    s.put("vitrine_aufsatz", 0.1, 0.97, -DEPTH + 1.75)
    s.put("kasse", 0.7, 0.97, -DEPTH + 1.75)
    s.put("tafel_doener", -0.8, 2.2, -DEPTH + 1.1)
    s.put("tafel_imbiss", 0.7, 2.2, -DEPTH + 1.1)
    for x in (-1.5, 1.4):
        s.put("stehtisch", x, 0, -1.5)
        s.lamp(x, 2.3, -1.5, 22, (1.0, 0.9, 0.75), 0.4)
    ceiling_lights(s, 60, (1.0, 0.93, 0.82), 2, 2)
    s.near = True
    stage_box(s, s.color((205, 206, 208), 0.3, 1.0), 0.42)
    s.line(["flasche_limo_a", "flasche_mate", "dose_a", "flasche_limo_b", "dose_c", "becher_ayran"], -2.0, -0.7, TOP, -0.2, 0.05)
    s.put("fladen_stapel", -0.3, TOP, -0.22)
    s.haven("yellow_onion", 0.1, TOP, -0.2)
    s.line(["tomate", "paprika", "gurke", "zwiebel", "tomate", "salatkopf"], 0.3, 1.2, TOP, -0.2, 0.03, 0.3, 0.3)
    s.haven("potted_plant_04", 1.8, TOP, -0.22)
    s.near = False
    window_lights(s, 14, (1.0, 0.92, 0.8))


def kiosk(s):
    shell(s, s.color((205, 200, 190), 0.35, texture="floor_tiles_06"), (232, 226, 210), tile=1.4)
    for x in (-1.7, -1.0):
        s.put("kuehlschrank_getraenke", x, 0, -DEPTH + 0.36)
    snacks = ["reihe_chips", "reihe_chips_b", "reihe_keks", "reihe_dosen", "reihe_flaschen", "reihe_mate", "reihe_limo", "reihe_saft", "reihe_muesli"]
    for x in (-0.1, 0.92):
        s.rack("regal_weiss", snacks, x, -DEPTH + 0.02)
    s.put("tabakregal", 1.6, 1.1, -DEPTH + 0.02)
    for x in (0.9, 1.9):
        s.put("theke_lack", x, 0, -DEPTH + 1.6, tint=(0.75, 0.16, 0.12))
    s.put("kasse", 1.35, 0.97, -DEPTH + 1.6)
    s.put("riegel_reihe", 0.8, 0.97, -DEPTH + 1.75)
    s.rack("gondel", snacks, -1.5, -1.9, math.pi / 2)
    s.put("zeitungswand", 1.75, 0, -2.0, -math.pi / 2)
    s.put("eistheke", -0.2, 0, -DEPTH + 1.5)
    ceiling_lights(s, 62, (1.0, 0.97, 0.9), 2, 2)
    s.near = True
    stage_box(s, s.color((236, 234, 228), 0.4), 0.5)
    s.line(["reihe_wein", "reihe_schnaps", "reihe_limo", "reihe_chips", "reihe_mate"], -2.1, 0.3, TOP, -0.36, 0.05)
    s.line(["zeitschrift_a", "zeitschrift_b", "zeitschrift_c", "zeitschrift_d"], 0.45, 2.1, TOP, -0.3, 0.07)
    s.line(["dose_a", "dose_b", "dose_c", "dose_d"], -1.9, 0.0, TOP, -0.14, 0.05)
    s.near = False
    window_lights(s, 16, (1.0, 0.95, 0.86))


def drogerie(s):
    shell(s, s.color((225, 222, 214), 0.3, texture="large_floor_tiles_02"), (240, 240, 236), tile=1.4)
    care = ["reihe_koerper_0", "reihe_koerper_1", "reihe_koerper_2", "reihe_haar_0", "reihe_haar_1", "reihe_haar_2", "reihe_putz_0", "reihe_putz_1"]
    for x in (-1.65, -0.62, 0.41, 1.44):
        s.rack("regal_weiss", care, x, -DEPTH + 0.02)
    for x, z in ((-1.35, -2.2), (0.1, -2.5), (1.4, -2.2)):
        s.rack("gondel", care, x, z)
        s.put("haenge_pflege" if x < 0 else "haenge_koerper", x, H, z)
    ceiling_lights(s, 78, (1.0, 0.98, 0.94), 2, 2)
    s.near = True
    stage_box(s, s.color((244, 243, 239), 0.35), 0.55)
    s.box((-1.2, TOP + 0.12, -0.42), (1.5, 0.24, 0.24), s.color((214, 84, 104), 0.5))
    s.line(["pflege_00", "pflege_01", "pflege_02", "pflege_03", "pflege_04", "pflege_05"], -1.9, -0.45, TOP + 0.24, -0.42, 0.03, 0, 0, 1.5)
    s.line(["pflege_06", "pflege_07", "pflege_08", "pflege_09"], -1.9, -0.45, TOP, -0.2, 0.05, 0, 0, 1.5)
    s.line(["flakonreihe_0", "flakonreihe_1"], -0.2, 0.9, TOP, -0.24, 0.05)
    s.box((1.45, TOP + 0.2, -0.42), (0.9, 0.4, 0.24), s.color((94, 142, 180), 0.5))
    s.line(["pflege_10", "pflege_11", "pflege_12", "pflege_13", "pflege_14", "pflege_15"], 1.02, 1.95, TOP + 0.4, -0.42, 0.03, 0, 0, 1.5)
    s.line(["handtuchrollen"], 1.0, 2.0, TOP, -0.18, 0.05)
    s.near = False
    window_lights(s, 20, (1.0, 0.95, 0.88))


def apotheke(s):
    shell(s, s.color((220, 210, 195), 0.35, texture="laminate_floor_02"), (232, 238, 230), tile=1.6)
    for x in (-1.65, -0.62):
        s.put("schubladenwand", x, 0, -DEPTH + 0.02)
    for x in (0.41, 1.44):
        s.rack("regal_hell", ["medreihe_0", "medreihe_1", "medreihe_2", "medreihe_3", "medreihe_4", "medreihe_5", "reihe_gesund_0", "reihe_gesund_1"], x, -DEPTH + 0.02)
    for x in (-1.2, -0.2, 0.8):
        s.put("theke_lack", x, 0, -DEPTH + 1.6, tint=(0.92, 0.93, 0.9))
    s.put("kasse", 0.2, 0.97, -DEPTH + 1.6)
    s.put("waage", -1.3, 0.97, -DEPTH + 1.6)
    s.put("haenge_beratung", 0, H, -DEPTH + 1.7)
    s.haven("anthurium_botany_01", 1.8, 0, -2.0, 0, 1.2)
    ceiling_lights(s, 62, (1.0, 0.97, 0.92), 2, 2)
    s.near = True
    stage_box(s, s.color((240, 238, 232), 0.35), 0.5)
    s.line(["apothekerglas_0", "apothekerglas_1", "apothekerglas_2"], -1.95, -0.9, TOP, -0.32, 0.08, 0, 0, 1.7)
    s.put("moerser", -0.6, TOP, -0.24, 0.3, 1.6)
    s.box((0.3, TOP + 0.13, -0.4), (1.0, 0.26, 0.24), s.color((96, 150, 116), 0.5))
    s.line(["medreihe_1", "medreihe_3"], -0.2, 0.85, TOP + 0.26, -0.4, 0.03)
    s.line(["reihe_gesund_0", "reihe_gesund_1"], 1.0, 2.1, TOP, -0.3, 0.04)
    s.haven("potted_plant_04", 1.95, TOP, -0.2, 0, 0.8)
    s.near = False
    window_lights(s, 16, (1.0, 0.95, 0.88))


def mode(s):
    shell(s, s.color((235, 220, 200), 0.35, texture="wood_floor"), (236, 230, 222), tile=1.6)
    for x in (-1.45, 0.05, 1.5):
        s.put("wandbord" if False else "kleiderstange_%d" % (int(x + 2) % 4), x, 0, -DEPTH + 0.5)
        s.box((x, 1.85, -DEPTH + 0.16), (1.2, 0.03, 0.3), s.color((225, 200, 170), 0.45, texture="oak_veneer_01"))
        s.line(["pullistapel_0", "pullistapel_1", "pullistapel_2", "pullistapel_3"], x - 0.58, x + 0.6, 1.866, -DEPTH + 0.17, 0.04)
    s.put("thementisch", -0.9, 0, -2.4)
    s.line(["pullistapel_1", "pullistapel_4", "pullistapel_2"], -1.5, -0.3, 0.79, -2.4, 0.05)
    s.put("kleiderstange_2", 1.35, 0, -2.3, 0.5)
    s.put("spiegel_gross", 2.1, 0, -3.0, -math.pi / 2)
    s.haven("mid_century_lounge_chair", 0.4, 0, -1.7, 2.6, 0.9)
    for x in (-1.4, 0, 1.4):
        s.lamp(x, 2.5, -DEPTH + 1.2, 60, (1.0, 0.86, 0.7), target=(x, 1.2, -DEPTH + 0.3), spot=1.3)
    ceiling_lights(s, 34, (1.0, 0.9, 0.78), 2, 2, False)
    s.near = True
    stage_box(s, s.color((236, 230, 220), 0.45), 0.72)
    for k, x in enumerate((-1.55, -0.45, 0.65, 1.7)):
        s.put("puppe_%d" % k, x, TOP - 0.02, -0.4, (-0.25, 0.15, -0.1, 0.3)[k], 0.98)
    s.line(["taschenreihe_0"], -1.3, -0.2, TOP, -0.2, 0.1) if False else None
    s.near = False
    window_lights(s, 30, (1.0, 0.88, 0.74))


def schuhe(s):
    shell(s, s.color((225, 205, 185), 0.35, texture="herringbone_parquet"), (226, 216, 200), tile=2.0)
    shoes = ["schuhreihe_0", "schuhreihe_1", "schuhreihe_2"]
    for x in (-1.65, -0.62, 0.41, 1.44):
        s.rack("regal_hell", shoes, x, -DEPTH + 0.02)
    s.put("schuhkartons", 1.7, 0, -DEPTH + 1.3)
    s.put("bank_holz", -0.4, 0, -2.4)
    s.put("fussspiegel", 0.9, 0, -2.3)
    s.haven("modern_arm_chair_01", -1.6, 0, -2.2, 0.6, 0.9)
    s.haven("potted_plant_02", 1.85, 0, -1.6, 0, 1.6)
    ceiling_lights(s, 46, (1.0, 0.92, 0.82), 2, 2)
    s.near = True
    oak = s.color((240, 215, 185), 0.45, texture="oak_veneer_01")
    stage_box(s, oak, 0.62)
    s.box((0, TOP + 0.11, -0.46), (W - 0.2, 0.22, 0.28), oak)
    s.line(["schuhauslage_0", "schuhauslage_1"], -2.05, 2.1, TOP, -0.17, 0.12)
    s.line(["schuhauslage_1", "schuhauslage_0"], -1.9, 1.95, TOP + 0.22, -0.46, 0.16)
    s.line(["taschenreihe_0", "taschenreihe_1"], -1.1, 1.0, TOP + 0.55, -0.5, 0.2) if False else None
    s.near = False
    window_lights(s, 26, (1.0, 0.88, 0.74))


def buch(s):
    shell(s, s.color((210, 185, 160), 0.4, texture="wood_floor"), (236, 226, 206), tile=1.5)
    rows = ["buchreihe_%d" % k for k in range(10)]
    for x in (-1.65, -0.62, 0.41, 1.44):
        s.rack("buchregal", rows + ["buchfront_0", "buchfront_1", "buchfront_2"], x, -DEPTH + 0.02, dz=0.06)
    s.put("buechertisch", -0.8, 0, -2.3)
    s.put("buechertisch", 1.0, 0, -2.5, 0.2)
    s.haven("modern_arm_chair_01", 1.6, 0, -1.4, -0.7, 0.85)
    for x in (-1.2, 0.2, 1.4):
        s.put("lampe_schirm", x, H, -2.4, tint=(0.75, 0.6, 0.35))
        s.lamp(x, 1.66, -2.4, 40, (1.0, 0.78, 0.54), 0.25)
        s.lamp(x, 2.5, -DEPTH + 1.0, 40, (1.0, 0.82, 0.62), target=(x, 1.2, -DEPTH + 0.2), spot=1.4)
    s.near = True
    stage_box(s, s.color((225, 200, 170), 0.45, texture="oak_veneer_01"), 0.6)
    s.line(["buch_staender_%d" % k for k in range(8)], -2.05, 2.05, TOP, -0.2, 0.09, 0, 0.08, 1.1)
    s.line(["buchstapel_%d" % k for k in range(6)], -1.95, 2.0, TOP, -0.45, 0.16, 0.2, 0.3)
    s.haven("potted_plant_04", 0.0, TOP + 0.0, -0.5, 0, 0.8)
    s.near = False
    window_lights(s, 20, (1.0, 0.84, 0.66))


def haushalt(s):
    shell(s, s.color((222, 218, 210), 0.35, texture="laminate_floor_02"), (244, 238, 226), tile=1.6)
    home = ["hausreihe_" + k for k in "becher dosen glaeser kerzen koerbe pfannen schuesseln teller toepfe tuecher vasen birnen kartons".split()]
    for x in (-1.65, -0.62, 0.41, 1.44):
        s.rack("regal_weiss", home, x, -DEPTH + 0.02, dz=0.05)
    for x, z in ((-1.3, -2.3), (1.2, -2.4)):
        s.rack("gondel", home, x, z, dz=0.05)
    ceiling_lights(s, 62, (1.0, 0.95, 0.88), 2, 2)
    s.near = True
    stage_box(s, s.color((240, 236, 226), 0.4), 0.6)
    s.box((-1.2, TOP + 0.14, -0.45), (1.3, 0.28, 0.24), s.color((226, 150, 44), 0.5))
    s.line(["hausreihe_vasen", "hausreihe_becher"], -1.9, -0.4, TOP + 0.28, -0.45, 0.05)
    s.haven("ceramic_vase_01", 0.05, TOP, -0.34, 0, 0.9)
    s.haven("ceramic_vase_03", 0.42, TOP, -0.3, 0, 0.9)
    s.haven("brass_pot_01", 0.85, TOP, -0.34)
    s.haven("tea_set_01", 1.35, TOP, -0.3)
    s.haven("potted_plant_04", 1.95, TOP, -0.3)
    s.line(["hausreihe_kerzen", "hausreihe_teller"], -1.95, -0.2, TOP, -0.2, 0.08)
    s.near = False
    window_lights(s, 22, (1.0, 0.92, 0.8))


def blumen(s):
    shell(s, s.color((200, 196, 188), 0.45, texture="large_floor_tiles_02"), (206, 214, 196), tile=1.4)
    for x in (-1.5, 0.0, 1.5):
        s.put("blumentreppe", x, 0, -DEPTH + 0.1)
        for j, (y, z) in enumerate(((0.2, 0.62), (0.42, 0.36), (0.62, 0.14))):
            s.line(["topf_%d" % k for k in range(6)] + ["strauss_0", "strauss_2"], x - 0.55, x + 0.58, y, -DEPTH + 0.1 + z, 0.03, 0, 0.3)
        s.box((x, 1.55, -DEPTH + 0.14), (1.3, 0.03, 0.26), s.color((220, 196, 160), 0.5, texture="oak_veneer_01"))
        s.line(["pflanze_klein", "topf_2", "pflanze_kaktus", "strauss_vase", "topf_4"], x - 0.6, x + 0.6, 1.57, -DEPTH + 0.15, 0.06, 0, 0.4)
    s.put("bindeplatz", -1.2, 0, -2.5)
    s.haven("pachira_aquatica_01", 1.7, 0, -2.2, 0, 1.0)
    s.haven("calathea_orbifolia_01", 0.7, 0, -2.0, 0, 1.0)
    s.line(["blumeneimer_%d" % k for k in range(10)], -0.6, 2.0, 0, -1.4, 0.06, 0, 0.5)
    ceiling_lights(s, 52, (1.0, 0.95, 0.86), 2, 2)
    s.near = True
    stage_box(s, s.color((200, 180, 150), 0.5, texture="oak_veneer_01"), 0.62)
    s.line(["blumeneimer_%d" % k for k in (0, 3, 6, 1, 8, 4, 9, 2, 7, 5)], -2.1, 2.15, TOP, -0.42, 0.04, 0, 0.6)
    s.line(["topf_0", "topf_3", "pflanze_klein", "topf_5", "topf_1", "strauss_1", "topf_2", "strauss_3"], -2.1, 2.1, TOP, -0.17, 0.12, 0, 0.5)
    s.near = False
    window_lights(s, 22, (1.0, 0.94, 0.84))


def reise(s):
    shell(s, s.color((212, 208, 200), 0.4, texture="laminate_floor_02"), (238, 238, 234), tile=1.6)
    for k, x in enumerate((-1.6, -0.8, 0.0, 0.8)):
        s.put("reiseplakat_%d" % k, x, 1.6, -DEPTH + 0.03, 0, 1.15)
    s.put("weltkarte", 1.6, 1.6, -DEPTH + 0.03)
    s.put("katalogwand", 2.1, 0, -2.6, -math.pi / 2)
    for k, x in enumerate((-1.2, 0.9)):
        s.put("beratungstisch_%d" % k, x, 0, -2.9)
        s.put("buerostuhl", x, 0, -3.6)
        s.put("laptop_0", x + 0.2, 0.75, -2.9)
        s.put("stuhl_schale", x - 0.3, 0, -2.1, math.pi)
        s.put("stuhl_schale", x + 0.35, 0, -2.1, math.pi)
    s.haven("pachira_aquatica_01", -1.9, 0, -1.6, 0, 0.9)
    ceiling_lights(s, 56, (1.0, 0.98, 0.95), 2, 2)
    s.near = True
    stage_box(s, s.color((240, 240, 238), 0.35), 0.5)
    for k, x in enumerate((-1.7, -0.95, 0.95, 1.7)):
        s.put("reiseplakat_%d" % (k + 4), x, TOP + 0.55, -0.4, 0, 1.0, tilt=-0.08)
    s.haven("vintage_suitcase", 0.0, TOP, -0.3, 0.2)
    s.put("flugzeugmodell", 0.0, TOP + 0.45, -0.3, 0.6)
    s.haven("potted_plant_04", 0.5, TOP, -0.2, 0, 0.7)
    s.near = False
    window_lights(s, 18, (1.0, 0.96, 0.9))


def metzger(s):
    tile = s.color((244, 242, 236), 0.2, texture="square_tiled_wall")
    shell(s, s.color((205, 196, 186), 0.35, texture="terrazzo_tiles"), (240, 232, 218), tile, tile=1.4)
    s.put("wursthaken", -0.9, 1.9, -DEPTH + 0.2)
    s.put("wursthaken", 0.5, 1.9, -DEPTH + 0.2)
    s.put("feinkostregal", 1.6, 0, -DEPTH + 0.02)
    s.put("hackblock", -1.4, 0, -DEPTH + 0.6)
    for x in (-1.5, -0.5, 0.5, 1.5):
        s.put("vitrine_kuehl", x, 0, -DEPTH + 1.8)
        s.put({-1.5: "auslage_fleisch", -0.5: "auslage_wurst", 0.5: "auslage_kaese", 1.5: "auslage_antipasti"}[x], x, 0.86, -DEPTH + 1.85)
    s.put("aufschnitt", -0.2, 1.26, -DEPTH + 1.6)
    s.put("gtafel_metzger", -0.3, 2.1, -DEPTH + 0.05)
    ceiling_lights(s, 58, (1.0, 0.93, 0.84), 2, 2)
    s.near = True
    stage_box(s, s.color((230, 226, 218), 0.3, texture="marble_01"), 0.5)
    s.haven("CheeseBox_01", -1.65, TOP, -0.3)
    s.haven("wooden_cutting_board", -0.95, TOP, -0.28, 0.2)
    s.line(["reihe_wein", "reihe_glaeser", "reihe_konserven"], -0.6, 0.75, TOP, -0.34, 0.06)
    s.haven("wine_bottles_01", 1.2, TOP, -0.3)
    s.haven("wicker_basket_02", 1.8, TOP, -0.3, 0, 0.7)
    s.line(["glas_gurken", "eier", "dose_konserve_a"], -0.5, 0.4, TOP, -0.14, 0.08)
    s.near = False
    window_lights(s, 16, (1.0, 0.92, 0.82))


def dienst(s):
    shell(s, s.color((214, 208, 198), 0.4, texture="laminate_floor_02"), (226, 228, 226), tile=1.6)
    for x in (-1.0, 0.0, 1.0):
        s.put("theke_lack", x, 0, -DEPTH + 1.4, tint=(0.86, 0.85, 0.8))
    for x in (-1.6, 1.44):
        s.rack("regal_hell", ["ordnerreihe_0", "ordnerreihe_1", "schachteln"], x, -DEPTH + 0.02)
    s.put("bild_1", -0.4, 1.6, -DEPTH + 0.03)
    s.put("bild_4", 0.5, 1.6, -DEPTH + 0.03)
    for x in (-1.6, -1.0):
        s.put("stuhl_schale", x, 0, -1.6, 0.0)
    s.haven("round_wooden_table_01", 0.9, 0, -1.8, 0, 0.7)
    s.haven("pachira_aquatica_01", 1.8, 0, -1.7, 0, 1.0)
    ceiling_lights(s, 50, (1.0, 0.97, 0.93), 2, 2)
    s.near = True
    stage_box(s, s.color((232, 230, 224), 0.4), 0.45)
    s.haven("potted_plant_01", -1.7, TOP, -0.24)
    s.haven("calathea_orbifolia_01", 1.6, TOP, -0.26, 0, 0.7)
    s.haven("ceramic_vase_02", 1.05, TOP, -0.24, 0, 0.8)
    s.near = False
    window_lights(s, 10, (1.0, 0.94, 0.86))


def render(kind, cache, samples, small):
    import bpy
    from ladenszene import AXES, Stage
    Stage.HAVEN = {n for n in os.listdir(os.path.join(cache, "m"))}
    s = Stage(os.path.join(cache, "m"), os.path.join(cache, "felder"))
    s.reset(kind)
    globals()[kind](s)
    sc = bpy.context.scene
    s.lamp(0, 1.4, 0.6, 30, (0.75, 0.86, 1.0), (4.0, 2.4), target=(0, 1.2, -3))      # Tageslicht von der Straße
    cam = bpy.data.cameras.new("kamera")
    cam.sensor_width, cam.lens = 36.0, 36.0 * CAM / W
    ob = bpy.data.objects.new("kamera", cam)
    sc.collection.objects.link(ob)
    ob.location = AXES @ __import__("mathutils").Vector((0, H / 2, CAM))
    ob.rotation_euler = (math.pi / 2, 0, 0)
    sc.camera = ob
    k = 0.4 if small else 0.55                  # der Raum liegt weiter weg als die Auslage und braucht weniger Punkte
    r = sc.render
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y, r.resolution_percentage = int(2048 * k), int(2048 * k * H / W), 100
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.use_adaptive_sampling = samples, True, True
    sc.cycles.max_bounces, sc.cycles.diffuse_bounces, sc.cycles.transparent_max_bounces = 6, 4, 12
    sc.cycles.sample_clamp_indirect = 4.0
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("welt")
    world.color = (0, 0, 0)
    sc.world = world
    r.film_transparent = True
    r.image_settings.file_format = "OPEN_EXR"
    r.image_settings.color_depth = "32"
    r.image_settings.color_mode = "RGBA"

    def shoot(path):
        r.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path)
        px = np.empty(len(im.pixels), np.float32)
        im.pixels.foreach_get(px)
        px = px.reshape(im.size[1], im.size[0], 4)[::-1]
        bpy.data.images.remove(im)
        os.remove(path)
        return px
    deep = bpy.data.materials.new("tiefe")
    deep.use_nodes = True
    nt = deep.node_tree
    nt.nodes.clear()
    data, em, out = (nt.nodes.new(n) for n in ("ShaderNodeCameraData", "ShaderNodeEmission", "ShaderNodeOutputMaterial"))
    nt.links.new(data.outputs["View Z Depth"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    tmp = os.path.join(cache, "bild")
    os.makedirs(tmp, exist_ok=True)
    result = {}
    for near in (False, True):
        for flag in (False, True):
            for o in s.objects[flag]:
                o.visible_camera = flag == near
        if near and not small:
            r.resolution_x, r.resolution_y = 1696, int(1696 * H / W)
        color = shoot(f"{tmp}/{kind}_{near}.exr")
        bpy.context.view_layer.material_override = deep
        sc.cycles.samples, sc.cycles.use_denoising = 1, False
        sc.cycles.pixel_filter_type, width = "BOX", sc.cycles.filter_width
        sc.cycles.filter_width = 0.01
        depth = shoot(f"{tmp}/{kind}_{near}_t.exr")
        bpy.context.view_layer.material_override = None
        sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.filter_width = samples, True, width
        sc.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
        result["auslage" if near else "raum"] = (color, depth)
    np.savez_compressed(f"{tmp}/{kind}.npz", **{f"{a}_{b}": v.astype(np.float16) for a, q in result.items() for b, v in zip(("farbe", "tiefe"), q)})


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-8), 1 / 2.4) - 0.055)


def tone(c):
    """Weiche Schulter: Lampen brennen nicht aus."""
    k = 0.75
    return np.where(c < k, c, k + (1 - k) * (1 - np.exp(-(c - k) / (1 - k))))


def finish(kind, cache):
    """npz -> zwei RGBA-Bilder in SIZE."""
    from PIL import Image
    d = np.load(os.path.join(cache, "bild", kind + ".npz"))
    out = []
    room = d["raum_farbe"][..., :3].astype(np.float32)
    grey = room.mean(axis=2)
    gain = min(3.0, max(0.3, 0.30 / max(float(np.mean(np.minimum(grey, 1.5))), 1e-3)))          # alle Läden ähnlich hell belichtet
    if kind == "kneipe":
        gain *= 0.6
    for what in ("raum", "auslage"):
        color, depth = d[what + "_farbe"].astype(np.float32), d[what + "_tiefe"].astype(np.float32)
        a = color[..., 3]
        rgb = to_srgb(tone(color[..., :3] * gain))
        behind = depth[..., 0] - CAM
        if what == "raum":
            alpha = np.clip(behind / DEPTH, 0.004, 1.0)
            alpha[depth[..., 3] < 0.5] = 1.0
        else:
            alpha = np.where((depth[..., 3] > 0.5) & (a > 0.5), 0.25 + 0.75 * np.clip(behind / NEAR, 0, 1), 0.0)
            rgb = np.where(a[..., None] > 0.02, to_srgb(tone(color[..., :3] * gain / np.maximum(a[..., None], 0.02))), 0)
            for _ in range(24):          # Farbe über den Rand ziehen, sonst säumen Mipmaps die Dinge schwarz
                empty = rgb.max(axis=2) <= 0
                if not empty.any():
                    break
                acc, n = np.zeros_like(rgb), np.zeros(rgb.shape[:2] + (1,), np.float32)
                for ax, st in ((0, 1), (0, -1), (1, 1), (1, -1)):
                    q = np.roll(rgb, st, ax)
                    k = (q.max(axis=2) > 0)[..., None]
                    acc += q * k
                    n += k
                rgb = np.where(empty[..., None], acc / np.maximum(n, 1), rgb)
        rgb8 = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)).resize(SIZE, Image.LANCZOS)
        a8 = Image.fromarray((alpha * 255 + 0.5).astype(np.uint8)).resize(SIZE, Image.NEAREST if what == "auslage" else Image.BILINEAR)
        im = rgb8.convert("RGBA")
        im.putalpha(a8)
        out.append(im)
    return out


def main():
    opts = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in sys.argv[1:])
    cache = opts["cache"]
    if "packen" in opts:
        from PIL import Image
        cols, rows = 4, 4
        sheets = [Image.new("RGBA", (SIZE[0] * cols, SIZE[1] * rows)) for _ in range(2)]
        for k, kind in enumerate(KINDS):
            there = os.path.exists(os.path.join(cache, "bild", kind + ".npz"))
            if not there:
                print("fehlt noch:", kind)
            for sheet, im in zip(sheets, finish(kind if there else KINDS[0], cache)):
                sheet.paste(im, (k % cols * SIZE[0], k // cols * SIZE[1]))
        for name, sheet in zip(("schaufenster_raum", "schaufenster_auslage"), sheets):
            path = os.path.join(OUT, name + ".webp")
            sheet.save(path, quality=86, method=2, exact=True)
            print(path, os.path.getsize(path) // 1024, "KB")
        return
    for kind in opts.get("nur", ",".join(KINDS)).split(","):
        render(kind, cache, int(opts.get("proben", "64")), "klein" in opts)
        print("fertig:", kind, flush=True)


if __name__ == "__main__":
    main()
