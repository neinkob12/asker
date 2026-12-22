"""Wie die Ladenfronten aussehen (Auftrag 56): Schild, Ausleger, Markise, Schirme, Tische, Sockel und Auslage je Laden.

PHOTO   was auf den Fotos des Spielers zu sehen ist (Beschreibung in docs/recherche/chlodwigplatz-fotos.md), Schlüssel (Straße, Nr, Art).
        Farben und Charakter, keine Logos. `foto` = Nummer des Bildes; nur die Felder in diesem Eintrag gelten als gesehen.
KIND    Vorgaben je Ladenart für alle übrigen; Abwechslung fest aus dem Schlüssel gewürfelt.
spec()  setzt beides zusammen; das Ergebnis steht in laeden-soll.json (`front`) und in godot/data/shop_fronts.json.

Felder:
  sign    (Bauart, Grund, Schrift, Schriftart); Bauart: band (Tafel), lightbox (Leuchtkasten), letters (Einzelbuchstaben auf der Wand),
          rainbow (bunte Einzelbuchstaben auf dunklem Band), bigband (hohes Leuchtband über die ganze Front), script (Leuchtschrift)
          Schriftart: Name in tools/sign_fonts
  blade   (Bauart, Grund, Schrift, Text); Bauart: box (Kasten quer zur Wand), round (Scheibe), vertical (hoher Kasten), flag (Fahnenschild)
  awning  (Bauart, [Farben der Bahnen]); Bauart: drop (Markise), canopy (festes Vordach)
  umbrella (Farbe, Zahl, offen)     tables (Farbe der Stühle, Zahl der Tische)
  base    (Bauart, Farbe): clinker, granite, stone, wood, plaster, paint (ganze Front gestrichen)
  frame   Farbe der Fensterrahmen   goods  Auslage vor dem Laden: fruit, flowers, clothes, board, papers, bargain, stack (Stuhlstapel),
          crates (Obst in grünen Kisten), socks (Drehständer), bench (Holztische am Fenster), hedge (Buchsbäume auf dem Vordach)
  shutter Rollgitter (Bauart, Farbe, wann): roll (Lamellen), grille (Scherengitter); wann: night (wenn der Laden zu hat), half (ein Fenster immer zu)
"""
from __future__ import annotations

import random

CH, SE, BO, ME, UB, KA, KW = "Chlodwigplatz", "Severinstr.", "Bonner Str.", "Merowingerstr.", "Ubierring", "Karolingerring", "Kartäuserwall"
SEEN = "gesehen (Foto, 2022)"
SEEN_OLD = "gesehen (Foto, ohne Datum)"
DATED = set(range(6, 20))       # Bilder 6 bis 19 tragen ein Datum (März bzw. Oktober 2022)

GRANITE_BROWN, GRANITE_RED, STONE = "#8a6248", "#9a5a4c", "#c8bba2"
PHOTO = {
    (CH, "26", "cafe"): dict(foto=3, sign=("band", "#1d3f78", "#e8bf5a", "sans"), awning=None, base=("plaster", "#e6e3da")),
    (CH, "24", "schuhe"): dict(foto=3, sign=("band", "#a92c2c", "#f4efe6", "sans"), blade=("box", "#b52a2a", "#ffffff", "Schuhe"), base=("stone", "#9c8a78")),
    (CH, "20", "drogerie"): dict(foto=3, sign=("letters", "#ece6cf", "#2d4a80", "round"), blade=("box", "#f4f4f0", "#2d4a80", "Drogerie"),
                                 awning=None, base=("clinker", "#a4553c"), frame="#3f4a48"),
    (CH, "16", "doener"): dict(foto=7, sign=("letters", "#cbab6c", "#b3261e", "condensed"), base=("plaster", "#cbab6c"), frame="#5a3a24"),
    (CH, "14", "baeckerei"): dict(foto=7, sign=("letters", "#6d7378", "#f2f2ee", "sans"), awning=("canopy", ["#5c6166"]), base=("stone", "#7c7a76"), frame="#2c2e30",
                                  goods=["board"]),
    (CH, "12", "baeckerei"): dict(foto=7, sign=("bigband", "#1c1a18", "#f0a22e", "jugend"), awning=None, base=("granite", "#4a3a30"), frame="#2a211b",
                                  goods=["board", "papers"], tables=("#3a3a3c", 5)),
    (UB, "1", "haushalt"): dict(foto=7, sign=("rainbow", "#17181a", "#ffffff", "round"), awning=None, base=("stone", STONE), frame="#23262b",
                                umbrella=("#e08a1e", 2, False), tables=("#2c2e32", 6), goods=["bargain"]),
    (UB, "3", "bank"): dict(foto=8, sign=("band", "#d9dad8", "#c4242a", "sans"), blade=("box", "#c4242a", "#ffffff", "Bank"), base=("stone", "#d5d2ca"), awning=None),
    (UB, "4", "foto"): dict(foto=8, sign=("lightbox", "#1d211d", "#5fd23a", "condensed"), awning=None, base=("plaster", "#5d6459"), frame="#e8e8e4"),
    (UB, "2", "apotheke"): dict(foto=8, sign=("band", "#2b221e", "#e9dcc2", "serif"), blade=("box", "#f3efe8", "#c4242a", "Apotheke"), base=("wood", "#3a2a22"),
                                frame="#3a2a22", awning=None),
    (UB, "2", "mode"): dict(foto=8, sign=("band", "#241d1b", "#e9e2d2", "serif"), base=("wood", "#2f2420"), frame="#2f2420", awning=None),
    (CH, "6", "nudel"): dict(foto=8, awning=("drop", ["#26262a"]), base=("stone", "#cdb787"), blade=("box", "#3f8d8c", "#e8c65a", "Suppen")),
    (CH, "4", "cafe"): dict(foto=5, sign=("band", "#191614", "#e7c98d", "serif"), awning=("drop", ["#1c1a1a"]), base=("wood", "#221c19"), frame="#221c19",
                            umbrella=("#2a2a2c", 4, True), tables=("#3a2c22", 12)),
    (CH, "2", "cafe"): dict(foto=5, awning=("drop", ["#e8e4d8"]), base=("plaster", "#8e9a86")),
    (CH, "2", "kiosk"): dict(foto=5, awning=("drop", ["#b0302a"]), base=("plaster", "#8e9a86"), goods=["papers", "board"]),
    (CH, "2", "pizzeria"): dict(foto=9, sign=("bigband", "#eceae4", "#1f2f6b", "serif"), awning=None, blade=None, base=("paint", "#1d2026"), frame="#1d2026", goods=[]),
    (BO, "1", "doener"): dict(foto=9, sign=("band", "#1a1a1c", "#e0b04a", "sans"), awning=("canopy", ["#1a1a1c"]), base=("paint", "#232426"), frame="#1a1a1c",
                              blade=("round", "#1a1a1c", "#e8e4da", "")),
    (BO, "3", "supermarkt"): dict(foto=9, sign=("band", "#a82026", "#f7f2ea", "sans"), blade=("box", "#a82026", "#ffffff", "Markt"), awning=("canopy", ["#a82026"]),
                                  base=("stone", "#b9b4a8"), goods=["fruit", "fruit", "flowers"]),
    (BO, "9", "buch"): dict(foto=9, blade=("flag", "#b3202c", "#f4e9e4", "Comics"), base=("paint", "#2c323b"), sign=("band", "#2c323b", "#f4e9e4", "sans"), awning=None),
    (BO, "2", "nagelstudio"): dict(foto=9, sign=("band", "#1f1c1f", "#f2e6ea", "script"), base=("stone", "#e2dac8"), frame="#7a3a2a", awning=None),
    (BO, "2", "hoerakustik"): dict(foto=9, sign=("band", "#8d9294", "#ffffff", "sans"), base=("stone", "#e2dac8"), frame="#7a3a2a", awning=None, goods=["board"]),
    (BO, "4", "schmuck"): dict(foto=9, awning=("drop", ["#4468a8"]), base=("stone", "#cdbb98"), frame="#2a2a2c"),
    (BO, "6", "cafe"): dict(foto=9, sign=("letters", "#e9e7e0", "#4a4440", "sans"), blade=("vertical", "#3a3634", "#ece6da", "CAFFÈ"), awning=("drop", ["#d8c7a6"]),
                            base=("plaster", "#e9e7e0"), tables=("#5a3a26", 3)),
    (BO, "8", "nudel"): dict(foto=9, base=("wood", "#8a4f2c"), frame="#8a4f2c", awning=None),
    (CH, "1", "handy"): dict(foto=9, blade=("round", "#1f3f9a", "#ffffff", ""), base=("stone", "#dcc492"), frame="#3a3f48", awning=None, goods=["board"]),
    (CH, "1", "schmuck"): dict(foto=9, base=("stone", "#dcc492"), frame="#3a3f48", awning=None),
    (CH, "3", "schluesseldienst"): dict(foto=10, sign=("letters", "#cbbfa8", "#d0402c", "round"), base=("stone", "#cbbfa8"), frame="#6a3226", awning=None),
    (CH, "5", "blumen"): dict(foto=10, sign=("letters", "#b9c7b0", "#2f6b46", "brush"), awning=("canopy", ["#4f7058"]), base=("plaster", "#a9bfa4"), frame="#3a2a22",
                              goods=["flowers", "flowers", "flowers"]),
    (CH, "5", "pizzeria"): dict(foto=11, sign=("band", "#2e3036", "#f0ece2", "sans"), umbrella=("#2f3a4a", 2, True), tables=("#2c2c30", 6), goods=["board"]),
    (ME, "3", "doener"): dict(foto=11, sign=("lightbox", "#2a55a8", "#f0683c", "round"), blade=("vertical", "#f0ede6", "#c4242a", "TANTUNI"),
                              awning=("drop", ["#c02a30"]), base=("granite", GRANITE_RED), frame="#2a2422", goods=["board"]),
    (ME, "5", "feinkost"): dict(foto=11, sign=None, awning=("drop", ["#2a48a0", "#f2f0ea", "#c4303a"]), base=("plaster", "#ece8de"), frame="#23201e", goods=["board"]),
    (ME, "7", "mode"): dict(foto=11, sign=("band", "#1e1c1a", "#e8e0d0", "sans"), awning=("drop", ["#201e1e"]), base=("plaster", "#ece8de"), frame="#1e1c1a",
                            goods=["clothes"]),
    (KA, "1", "baeckerei"): dict(foto=11, sign=("letters", "#dcd8cc", "#1f6f9c", "round"), base=("granite", GRANITE_BROWN), frame="#2e2723", awning=None,
                                 umbrella=("#4a4c50", 2, True), tables=("#b9bcc0", 6), goods=["board"]),
    (KA, "2", "cafe"): dict(foto=6, sign=("letters", "#efece4", "#8b8a88", "condensed"), base=("stone", "#efece4"), frame="#5a3222", awning=None,
                            umbrella=("#57585c", 3, True), tables=("#2b2c30", 10), goods=["board"]),
    (KA, "4", "kaufhaus"): dict(foto=13, base=("stone", "#6e7073"), frame="#3a4a4c", awning=None),
    (KA, "3", "handy"): dict(foto=11, sign=("band", "#f0f0ec", "#c4242a", "sans"), base=("plaster", "#d8d4c8"), awning=None),
    (CH, "7", "imbiss"): dict(foto=6, sign=("letters", "#2f9a34", "#f3d43c", "round"), blade=("box", "#2f9a34", "#f3e27a", "Brot"), base=("paint", "#2f9a34"),
                              frame="#1f6a24", awning=None),
    (CH, "9", "kiosk"): dict(foto=6, sign=("letters", "#33353a", "#f2f2ee", "sans"), base=("plaster", "#b9bbb8"), frame="#e4e4e0", awning=None, goods=["papers"]),
    (CH, "11", "pizzeria"): dict(foto=6, sign=("script", "#1c1716", "#d8322a", "script"), base=("paint", "#201a18"), frame="#201a18", awning=("canopy", ["#201a18"]),
                                 tables=("#4a3a30", 4)),
    (CH, "13", "shisha"): dict(foto=3, awning=("canopy", ["#1e1d1e"]), base=("paint", "#c99a2c"), frame="#c99a2c"),
    (CH, "15", "doener"): dict(foto=3, blade=("round", "#eab42e", "#7a2a1c", ""), base=("plaster", "#a9aec4"), awning=("canopy", ["#7a2a24"]),
                               umbrella=("#b82a2a", 2, False), tables=("#3a2c26", 4)),
    (CH, "17", "handy"): dict(foto=3, sign=("band", "#efeff1", "#c2307c", "sans"), blade=("box", "#c2307c", "#ffffff", "Handy"), base=("plaster", "#c9d2de"), awning=None),
    (KW, "1", "kneipe"): dict(foto=14, sign=("script", "#c9a86a", "#d8322a", "script"), blade=("round", "#a81f24", "#f4ecd8", ""), awning=("drop", ["#bf2a26"]),
                              base=("clinker", "#6b3a30"), frame="#2f1d18", umbrella=("#b5a88c", 3, False), tables=("#c8281e", 0), goods=["stack", "board"]),
    (KW, "3", "friseur"): dict(foto=14, sign=("band", "#2f3134", "#f0f0ea", "sans"), blade=("box", "#25a0b0", "#12302f", "Haar"), base=("plaster", "#3a3d42"),
                               frame="#22262a", awning=None),
    (KW, "7", "restaurant"): dict(foto=14, sign=("letters", "#a8a59c", "#26262a", "sans"), blade=("vertical", "#1c1c1e", "#f0eee6", "KÜCHE"),
                                  base=("plaster", "#a8a59c"), umbrella=("#ece8de", 2, True), tables=("#7a4a2c", 6)),
    (SE, "8", "kiosk"): dict(foto=4, sign=("band", "#d9d7d2", "#25a6b8", "round"), blade=("box", "#b3262a", "#ffffff", "Kiosk"), base=("stone", "#9b978e"),
                             frame="#c0322c", goods=["papers", "board"], awning=None),
    (SE, "11", "metzger"): dict(foto=4, sign=("band", "#2a2624", "#efe6d2", "script"), base=("stone", "#cfc8b8"), awning=None),
    # Severinstraße nördlich des Tors (Bilder 15 bis 19)
    (SE, "2", "feinkost"): dict(foto=15, sign=("band", "#6b4030", "#f4f0e8", "serif"), awning=("drop", ["#c4654f"]), base=("wood", "#3a2a24"), frame="#2c2422",
                                goods=["crates", "crates", "crates", "crates"]),
    (SE, "7", "sonderposten"): dict(foto=15, sign=("patch", "#f1efec", "#c8282c", "round"), awning=None, base=("plaster", "#e9e6e0"), frame="#dcdad4",
                                    goods=["socks", "bargain", "socks", "bargain"]),
    (SE, "13", "metzger"): dict(foto=15, awning=("drop", ["#201f22"])),
    (SE, "28", "kneipe"): dict(foto=16, sign=("letters", "#5d5852", "#e6b84e", "serif"), blade=("round", "#a81f24", "#f1ece2", ""), base=("plaster", "#8f8980"),
                               frame="#4a3a30", awning=None, tables=("#4a3a30", 4), tags=4),
    (SE, "28", "pizzeria"): dict(foto=16, sign=("band", "#b8252b", "#f6f1ea", "script"), base=("planks", "#9a6236"), frame="#80502c", awning=None, goods=[], tags=1),
    (SE, "31", "drogerie"): dict(foto=16, sign=("letters", "#8a5148", "#e86a9c", "round"), blade=("box", "#1c1a1c", "#f08ab4", "Duft"), base=("stone", "#a4685a"),
                                 frame="#4a2c28", awning=None, goods=["board"]),
    (SE, "33", "supermarkt"): dict(foto=16, blade=("box", "#22386e", "#ffffff", "Discount"), base=("stone", "#c9b68e"), frame="#4c5054", awning=None),
    (SE, "41", "bar"): dict(foto=17, sign=("letters", "#7f8078", "#1b1b1c", "condensed"), base=("stone", "#7f8078"), frame="#d8d6ce", awning=None, goods=["board"]),
    (SE, "43", "schmuck"): dict(foto=17, sign=("band", "#4a2e20", "#eadcc0", "serif"), awning=("drop", ["#5a3c2c"]), base=("wood", "#2c211c"), frame="#2c211c"),
    (SE, "34", "optiker"): dict(foto=17, sign=("band", "#2f5fb8", "#f4f6f8", "sans"), blade=("box", "#2f5fb8", "#f4f6f8", "Optik"), base=("plaster", "#e6ddc8"),
                                frame="#202224", awning=("drop", ["#8c9094"])),
    (SE, "36", "schmuck"): dict(foto=17, sign=("band", "#1f6a44", "#f2efe4", "sans"), blade=("flag", "#17171a", "#d8b04a", "JUWELIER"), awning=None),
    (SE, "47", "mode"): dict(foto=19, base=("paint", "#4c5659"), frame="#3c4548", awning=("canopy", ["#5a5f60"]), shutter=("roll", "#5a4a44", "half"), tags=6),
    (SE, "49", "laden"): dict(foto=19, sign=("letters", "#24282a", "#f0eee6", "condensed"), base=("paint", "#1f3a30"), frame="#24282a", awning=None, goods=["hedge"]),
    (SE, "48a", "mode"): dict(foto=19, sign=("band", "#d63a32", "#3a3234", "sans"), blade=("box", "#d63a32", "#d6d6d8", "Schuhe"), base=("plaster", "#6c6a6c"),
                              frame="#4a4a4c", awning=None, goods=[], shutter=("grille", "#a9abad", "night"), tags=2),
    (SE, "50", "cafe"): dict(foto=19, sign=("band", "#1d1a19", "#d8bd7a", "serif"), blade=("box", "#7e1f33", "#f0dfd4", "Caffè"), awning=None, base=("plaster", "#d9d4c4"),
                             frame="#d8d6cc", tables=("#5a3c28", 4), umbrella=None, goods=["board", "board"]),
    (SE, "52c", "kiosk"): dict(foto=19, sign=("lightbox", "#142a1c", "#54e07a", "condensed"), blade=("box", "#d8d23a", "#1f3a26", "Kiosk"), awning=None, goods=["papers", "board"]),
}

# Häuser nach den Fotos: (Stil, Geschosse mit Erdgeschoss, Farbe, Bild). Ergänzt HOUSES in build_shop_targets.py.
PHOTO_HOUSES = {
    (CH, "26"): ("schmales Haus, weißer Putz", 5, "#e6e4dc", 7),
    (CH, "24"): ("Nachkrieg, brauner Putz, Einzelfenster mit hellen Rahmen", 5, "#8c7462", 7),
    (CH, "20"): ("zweigeschossiger Neubau, hell (2022 grau gestrichen) mit rotbraunen Klinkerpfeilern, dahinter hohe fensterlose Giebelwand", 2, "#c9c7bd", 7),
    (CH, "18"): ("Nachkrieg, blassgelber Putz mit Steingewänden, vier Achsen, rotes Ziegeldach", 4, "#d8d2ae", 7),
    (CH, "16"): ("ockergelber Putz, weiße Fensterrahmen", 4, "#d3b273", 7),
    (CH, "14"): ("im Foto unkenntlich gemacht, Erdgeschoss dunkel mit Vordach", 4, "#b9b4a6", 7),
    (CH, "12"): ("Nachkrieg, beiger Putz, geschwungene Front mit breiten dunklen Fensterbändern, braunes Satteldach", 4, "#d6c6b2", 7),
    (UB, "1"): ("Nachkrieg, beige Natursteinplatten, quadratische Einzelfenster mit Rollläden; zur Ringseite ein weißer Abschnitt mit Stützen", 4, "#cbb893", 7),
    (UB, "3"): ("Nachkrieg, helle Platten mit Fensterbändern", 4, "#d9d6cc", 8),
    (UB, "2"): ("Gründerzeit, Denkmal-Ensemble, sandbeiger Putz mit Fenstergiebeln", 5, "#c9ae86", 8),
    (UB, "4"): ("Nachkrieg, graugrüner Rauputz, vorgesetzte weiße Fensterrahmen", 6, "#6f7768", 8),
    (CH, "6"): ("Gründerzeit, Denkmal-Ensemble, hellgelber Putz mit gelben Klinkerstreifen", 5, "#d8c48e", 8),
    (CH, "4"): ("Gründerzeit, Denkmal, sandbrauner Putz, schwarze Ladenfront", 5, "#b09a72", 5),
    (CH, "2"): ("runde Ecke zur Bonner Straße, graugrüner Putz, Sprossenfenster", 5, "#a3a896", 5),
    (BO, "1"): ("Nachkrieg, beige, zwei Reihen runder Erker", 5, "#c6bca6", 9),
    (BO, "3"): ("Nachkrieg, Fensterbänder mit blaugrauen Brüstungsplatten", 6, "#a9adb2", 9),
    (BO, "7"): ("heller Putz, Einzelfenster", 6, "#d6d4cc", 9),
    (BO, "9"): ("dunkelgraue Metallfront mit hohem rotem Fahnenschild", 6, "#3a414b", 9),
    (BO, "2"): ("beiger Putz mit weißem, kantigem Erker, Laden mit Steinpfeilern", 5, "#ddd2bc", 9),
    (BO, "4"): ("Gründerzeit, cremefarbener Stuck mit Fenstergiebeln", 5, "#d8c8a4", 9),
    (BO, "6"): ("weißer Putz, Nachkrieg", 5, "#eceae4", 9),
    (BO, "8"): ("grauer Putz, Laden in Holz", 5, "#77776f", 9),
    (BO, "10"): ("heller, leicht grünlicher Putz", 5, "#dfe6de", 9),
    (BO, "12"): ("ziegelroter Putz", 5, "#b8705a", 9),
    (CH, "1"): ("Gründerzeit, Denkmal 1081, gelb-cremefarbener Putz mit Muschelgiebeln, Mansarddach mit Ziergiebel", 4, "#dfca92", 5),
    (CH, "3"): ("Gründerzeit, Denkmal 1082, graubeiger Putz mit Fenstergiebeln, Mansarddach mit Gauben", 5, "#b5aa96", 5),
    (CH, "5"): ("Nachkrieg, hellgrauer glatter Putz, einzelne Fenster, Ecke zur Merowingerstraße", 5, "#cfcac0", 10),
    (ME, "3"): ("weinroter Putz, Sockel aus rotem Granit, runde Haustür", 5, "#8c2430", 11),
    (ME, "5"): ("cremeweißer Putz mit flachem Erker, Rundbogenfenster und ovale Fenster im 1. Obergeschoss (Nr. 5 und 7)", 5, "#e3ddcc", 11),
    (ME, "7"): ("cremeweißer Putz mit flachem Erker, Rundbogenfenster und ovale Fenster im 1. Obergeschoss (Nr. 5 und 7)", 5, "#e3ddcc", 11),
    (ME, "9"): ("grauer Putz, Balkone mit türkisen Brüstungen", 5, "#b9b8ac", 11),
    (KA, "1"): ("Nachkrieg, heller Putz mit senkrechten Lisenen, fensterlose graue Giebelwand, brauner Granit im Erdgeschoss", 6, "#dcdccb", 11),
    (KA, "3"): ("Nachkrieg, Fensterbänder mit dunkelroten Brüstungen", 6, "#8a3434", 11),
    (KA, "2"): ("Gründerzeit, cremeweißer Stuck, Rundbogenfenster im 1. Obergeschoss, Mansarddach mit geschweiftem Ziergiebel, abgeschrägte Ecke", 4, "#eee6d2", 6),
    (KA, "4"): ("Nachkrieg, weißer Putz, Erdgeschoss mit grauen Steinplatten", 5, "#e4e4e0", 13),
    (CH, "7"): ("Nachkrieg, weißes Raster mit rotbraunen Klinkerbrüstungen, vier Achsen", 4, "#e8e2dc", 6),
    (CH, "9"): ("Nachkrieg, heller Putz, schmale hohe Fenster mit Austritten", 4, "#dcdcd4", 6),
    (CH, "11"): ("Nachkrieg, brauner Klinker", 4, "#8f7050", 6),
    (CH, "13"): ("Nachkrieg, beigerosa Putz, vier Achsen, gelbe Ladenzone", 4, "#cdbfb4", 3),
    (CH, "15"): ("schmales niedriges Haus, blaulila Putz", 3, "#a9aec8", 3),
    (CH, "17"): ("heller, bläulicher Putz, am Tor", 4, "#ccd6e2", 3),
    (KW, "1"): ("fliedergrauer Rauputz mit gelben Rahmen, Klinker im Erdgeschoss", 4, "#a9a2a8", 14),
    (KW, "3"): ("Nachkrieg, brauner Putz, weiße Fensterrahmen", 4, "#9a7f64", 14),
    (KW, "7"): ("gestaffelte graue Neubauten mit Eckfenstern", 5, "#b4b3ac", 14),
    (SE, "8"): ("roter Klinker, Balkone", 4, "#9a5644", 4),
    (SE, "2"): ("Nachkrieg, cremefarbener glatter Putz, quadratische Fenster in weißem Rahmen, Ecke gleich hinter dem Tor", 4, "#ebe2c6", 15),
    (SE, "1"): ("Putz und Klinker mit roten Läden, rotes Erdgeschoss mit Säulchen", 4, "#c9a878", 15),
    (SE, "7"): ("Nachkrieg, Riemchen aus hellbraunem Naturstein, langes Fensterband mit weißen Rahmen", 5, "#a3917a", 15),
    (SE, "9"): ("Gründerzeit, weißer, reich verzierter Stuck", 5, "#e9e7e0", 15),
    (SE, "11"): ("Gründerzeit, weißer, reich verzierter Stuck", 5, "#e4e2dc", 15),
    (SE, "13"): ("Gründerzeit, weißer Putz mit Backsteinerker", 5, "#d8cfc2", 15),
    (SE, "28"): ("Altbau, grauer Putz mit Fenstergewänden, Sockel voller Graffiti", 4, "#a8a297", 16),
    (SE, "31"): ("gelber Klinker mit rotbraunem Sandstein, Säulen und Fenstergiebeln", 4, "#c9a468", 16),
    (SE, "33"): ("Neubau, heller Naturstein mit Glaserkern", 5, "#dccfa9", 16),
    (SE, "41"): ("weißer Putz, Sprossenfenster in Steingewänden, Erdgeschoss mit grauen Steinplatten", 4, "#e8e5da", 17),
    (SE, "43"): ("Gründerzeit, cremeweißer Stuck mit Konsolen", 5, "#e2dccb", 17),
    (SE, "45"): ("brauner Klinker mit hellen Fensterrahmen", 5, "#8a6448", 17),
    (SE, "34"): ("Eckhaus am Kirchplatz, cremefarbener Putz, großes ovales Brauereischild", 4, "#e8dfca", 17),
    (SE, "36"): ("Nachkrieg, roter Klinker", 5, "#8a4034", 17),
    (SE, "47"): ("ockerfarbener Klinker mit weißem Stuck und Büsten über den Fenstern, dunkle Ladenzone", 3, "#b9824e", 19),
    (SE, "49"): ("weißer Neubau mit gestaffelten Balkonen, dunkelgrüne Ladenfront, Buchsbäume auf dem Vordach", 4, "#eceae6", 19),
    (SE, "48a"): ("Nachkrieg, gelber Putz, breite Fenster in weißem Rahmen", 5, "#dfc98e", 19),
    (SE, "50"): ("weißer Putz, hohe Glasfläche im ersten Obergeschoss, Balkone", 5, "#e6e4e0", 19),
}

# Vorgaben je Art: Auslage draußen, Markisenfarben (leer = keine), Schaufenster-Bild (shop_fronts.py: DISPLAY)
KIND_GOODS = {"blumen": ["flowers", "flowers"], "gemuese": ["fruit", "fruit"], "supermarkt": ["fruit"], "feinkost": ["fruit"], "kiosk": ["papers"], "spaeti": ["papers"],
              "sonderposten": ["bargain"], "buch": ["bargain"], "mode": ["clothes"], "cafe": ["board"], "restaurant": ["board"], "pizzeria": ["board"], "doener": ["board"],
              "imbiss": ["board"], "nudel": ["board"], "baeckerei": ["board"], "eis": ["board"], "kneipe": ["board"], "bar": ["board"], "metzger": ["board"],
              "wein": ["board"], "tee": ["board"]}
KIND_AWNING = {"cafe": ["#7a2c26", "#d8c7a6", "#2f4a3a"], "eis": ["#e8a0b0", "#6ab0c0"], "restaurant": ["#5a2420", "#2f3a30", "#26262a"], "pizzeria": ["#2f6b3a", "#a82a26"],
               "doener": ["#a82a26", "#26262a"], "imbiss": ["#c4862a", "#a82a26"], "baeckerei": ["#8a4a22", "#c9a05a"], "metzger": ["#9c2a2a"], "feinkost": ["#2f5a3a", "#8a6a2a"],
               "blumen": ["#3f6b46"], "nudel": ["#8c2222", "#26262a"], "kiosk": ["#2a4a86", "#a82a26"], "tee": ["#4a6a3a"], "wein": ["#5a2036"], "schmuck": ["#26304a"]}
SCRIPTY = {"blumen", "eis", "cafe", "friseur", "nagelstudio", "kosmetik", "baeckerei", "wein"}
SERIF = {"apotheke", "buch", "schmuck", "tee", "restaurant", "kneipe", "optiker", "mode"}
BASES = [("plaster", "#cfc9bb"), ("plaster", "#b7b2a6"), ("stone", "#b8ac98"), ("stone", "#8d8980"), ("granite", "#6d5a4e"), ("granite", "#4c4a4a"),
         ("clinker", "#8a4c3c"), ("clinker", "#7a5a44"), ("wood", "#4a3628"), ("wood", "#2f4238")]
FRAMES = ["#2a2c2e", "#3a2c24", "#e6e4de", "#4a4c4e", "#23392f"]


def spec(street: str, nr: str, art: str, bg: str, fg: str, tables: int) -> dict:
    """Vollständige Beschreibung einer Front. `gesehen` nennt die Felder, die von einem Foto stammen."""
    rng = random.Random(f"front|{street}|{nr}|{art}")
    font = rng.choice(["script", "brush", "sans"]) if art in SCRIPTY else rng.choice(["serif", "sans", "jugend"]) if art in SERIF \
        else rng.choice(["sans", "condensed", "round", "sans"])
    out = {"sign": (rng.choice(["band", "band", "lightbox", "letters"]), bg, fg, font), "blade": None, "awning": None, "umbrella": None,
           "tables": None, "base": rng.choice(BASES), "frame": rng.choice(FRAMES), "goods": list(KIND_GOODS.get(art, []))}
    extra = random.Random(f"gitter|{street}|{nr}|{art}")       # eigener Strom, damit die übrigen Würfe bleiben
    out["shutter"] = (extra.choice(["roll", "roll", "roll", "grille"]) if art not in ("schmuck", "bank", "pfandhaus") else "grille",
                      extra.choice(["#8d9194", "#a7aaab", "#6c6f72", "#5a5450", "#b9b6ac"]), "night")
    out["tags"] = extra.choice([0, 0, 0, 1, 1, 1, 2, 3])          # Graffiti auf Rollgitter und Sockel
    if rng.random() < 0.3:
        out["blade"] = (rng.choice(["box", "box", "round"]), bg, fg, "")
    if art in KIND_AWNING and rng.random() < 0.6:
        c = rng.choice(KIND_AWNING[art])
        out["awning"] = ("drop", [c, "#e9e4d6"] if rng.random() < 0.4 else [c])
    if tables:
        out["tables"] = (rng.choice(["#2c2e32", "#5a3a26", "#7a2c26", "#8a8c8e"]), tables)
        if tables >= 3:
            out["umbrella"] = (rng.choice(["#ece4d2", "#2f4a3a", "#7a2c26", "#4a4c50"]), max(1, tables // 3), True)
    if out["sign"][0] == "letters":     # Einzelbuchstaben stehen auf der Front: Schriftfarbe muss sich davon abheben
        out["sign"] = ("letters", out["base"][1], fg if contrast(fg, out["base"][1]) > 2.4 else bg if contrast(bg, out["base"][1]) > 2.4 else "#231f1c", font)
    photo = PHOTO.get((street, nr, art), {})
    if photo:
        out["tags"] = min(out["tags"], 1)        # auf den Fotos sind die Sockel meist sauber
    seen = [k for k in photo if k != "foto"]
    out.update({k: photo[k] for k in seen})
    if "umbrella" not in photo and "tables" in photo:
        out["umbrella"] = None
    out["foto"], out["gesehen"] = photo.get("foto"), seen
    return out


def lum(hexa: str) -> float:
    c = [int(hexa[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def contrast(a: str, b: str) -> float:
    x, y = sorted((lum(a), lum(b)))
    return (y + 0.05) / (x + 0.05)


def certainty(photo: int) -> str:
    return SEEN if photo in DATED else SEEN_OLD
