#!/usr/bin/env python3
"""Baut die Soll-Liste der Läden (Auftrag 56): welcher Laden an welcher Hausnummer liegt, statt „nächste Tür“.

    python3 godot/tools/fetch_places.py        Orte (Overture Places)
    python3 godot/tools/fetch_addresses.py     Hausnummern (Overture addresses, Land NRW)
    python3 godot/tools/build_shop_targets.py  schreibt docs/recherche/laeden-soll.json und die Tabellen in laeden-suedstadt.md

Zwei Teile: CURATED ist von Hand geprüft (der Platz lückenlos, dann die Straßen nach Nähe), alles Weitere kommt nach fester
Regel aus den Orten mit Hausnummer (pick). RECHERCHE: Echte Namen stehen nur in `echt`, die Datei wird vom Spiel nicht geladen.
Von Hand ergänzen: eine Zeile in CURATED, HOUSES (Haus) oder EXTRA (Zeiten, Außentische); danach dieses Skript laufen lassen.
"""
from __future__ import annotations

import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path

from build_shops import Namer, classify, fold, load_kinds
from front_specs import PHOTO_HOUSES, certainty, spec
from kiez_data import load_kiez

ROOT = Path(__file__).resolve().parents[2]
REF = ROOT / "docs" / "recherche"
OUT = REF / "laeden-soll.json"
SHEET = REF / "laeden-suedstadt.md"
FRONTS = ROOT / "godot" / "data" / "shop_fronts.json"
FRONT_FIELDS = ("sign", "blade", "awning", "umbrella", "tables", "base", "frame", "goods", "shutter", "tags")
PLAZA = (0.0, -65.0)        # Mitte des Platzes in Daten-Metern

SOURCES = {
    "foto": "Fotos des Spielers, beschrieben in docs/recherche/chlodwigplatz-fotos.md",
    "ov": "Overture Places 2026-12-16.0 (laeden-chlodwigplatz.json), Zuordnung über die Hausnummer",
    "adr": "Overture addresses 2026-12-16.0 (Land NRW, adressen-suedstadt.json)",
    "geb": "Overture buildings 2026-12-16.0 (OpenStreetMap, ODbL): Geschosse, Fassadenmaterial",
    # Aus dem Netz: gelesen wurde nur der Auszug der Suchmaschine, die Seiten selbst sind von hier gesperrt.
    "satzung": "https://www.stadt-koeln.de/mediaasset/content/satzungen/werbesatzung-koelner-ringstrassen-chlodwigplatz-2024-05-03.pdf",
    "bk2400": "http://www.bilderbuch-koeln.de/Denkmale/2400", "bk2367": "http://www.bilderbuch-koeln.de/Denkmale/2367",
    "bk874": "http://www.bilderbuch-koeln.de/Denkmale/874", "bk2406": "http://www.bilderbuch-koeln.de/Denkmale/2406",
    "bk2531": "http://www.bilderbuch-koeln.de/Denkmale/2531", "bk2272": "http://www.bilderbuch-koeln.de/Denkmale/2272",
    "bk7257": "http://www.bilderbuch-koeln.de/Denkmale/7257", "bk2575": "http://www.bilderbuch-koeln.de/Denkmale/2575",
    "bk2849": "http://www.bilderbuch-koeln.de/Denkmale/2849", "bk3549": "http://www.bilderbuch-koeln.de/Denkmale/3549",
    "bk1540": "http://www.bilderbuch-koeln.de/Denkmale/1540", "bk1656": "http://www.bilderbuch-koeln.de/Denkmale/1656",
    "bk762": "http://www.bilderbuch-koeln.de/Denkmale/762", "bk2326": "http://www.bilderbuch-koeln.de/Denkmale/2326",
    "frueh": "https://www.fruehemveedel.de/historische-gaststaette-severinsviertel.html",
    "frueh_w": "https://de.wikipedia.org/wiki/Fr%C3%BCh_em_Veedel",
    "frueh_z": "https://www.koeln.de/branchen/eintrag/11203/restaurants-deutsch/frueh-em-veedel",
    "kult": "https://www.yelp.com/biz/caf%C3%A9-kult-k%C3%B6ln", "kult_t": "https://www.koeln.de/leben/ll/beliebte-koelner-strassencafes/cafe-kult/",
    "lap": "https://rollingpin.com/news/lap-coffee-schliesst-zwei-standorte",
    "bw14": "https://www.yelp.de/biz/backwerk-k%C3%B6ln-14", "bw1": "https://www.gelbeseiten.de/gsbiz/f7b432bc-0ff0-4fb5-bc83-ed378bc071fe",
    "merz": "https://www.golocal.de/koeln/baeckereien/merzenich-baeckereien-gmbh-tKwT/",
    "merz_z": "https://www.oeffnungszeitenbuch.de/filiale/Koeln-Baeckerei%2520Merzenich-139700B.html",
    "lalem": "https://www.ubereats.com/de/store/lalem-restaurant-i-holzkohlegrill-und-hausgemachte-doner/85MmYTKRWPOdM6TGrpMTpQ",
    "kozet": "https://www.ubereats.com/de/store/my-kozet-restaurant/_sCQZG4TWgCDh5t6EGQZig",
    "sha": "https://www.mr-sha.de/", "haehn": "https://www.suedstadt-haehnchen.de/kontakt-impressum/", "pep": "https://peperino-chlodwigplatz.de/",
    "eppus": "https://www.neueroeffnung.info/koeln/eppus-soup-suppenbar", "eppus_z": "https://wolt.com/en/deu/cologne/restaurant/eppus-soup",
    "o2": "https://www.tiendeo.de/Filialen/koeln/o2-chlodwigplatz/328288", "zk": "https://www.yelp.com/biz/zentrum-kiosk-k%C3%B6ln",
    "sub": "https://branchenbuch.meinestadt.de/koeln/company/9131899", "maz": "https://www.facebook.com/mazakalounge/",
    "ork": "https://www.dasoertliche.de/Themen/Chlodwigplatz/K%C3%B6ln-Altstadt--S%C3%BCd.htm",
    "wool": "https://woolworth.de/stores/store/1967-koeln-karolingerring-4-8", "rewe": "https://www.11880.com/branchenbuch/koeln/180885107B40238152/rewe.html",
    "butl": "https://web2.cylex.de/firma-home/butlers-13936469.html", "spk": "https://frass-koeln.de/content/referenzen/",
    "thal": "https://www.thalia.de/buchhandlung/5334", "tee": "https://www.teeladen-am-chlodwigplatz.de/index.html",
    "coff": "https://www.coffee-fellows.com/en/locations/koeln-karolingerring", "dm": "https://onlinestreet.de/poi/REFxeHRSVWRTRndjMENHK1BBUk9xZz09",
    "voigt": "https://onlinestreet.de/poi/U0FNZ2JIaVdIcXNzNWtmOWlVTWxnZz09", "wurst": "https://www.neueroeffnung.info/koeln/das-wurstamt-restaurant",
    "broch": "https://web2.cylex.de/firma-home/baeckerei-konditorei-brochmann-1535147.html",
    "mvsev": "https://koeln.mitvergnuegen.com/2026/severinstrasse-suedstadt/", "mvmero": "https://koeln.mitvergnuegen.com/2026/merowingerstrasse-suedstadt/",
    "mvcafe": "https://koeln.mitvergnuegen.com/2026/cafes-suedstadt/", "mvbar": "https://koeln.mitvergnuegen.com/2026/bars-kneipen-suedstadt/",
    "pitter": "https://www.meinesuedstadt.de/branchenverzeichnis/zum-pitter/", "abc": "https://www.abcsuedstadt.de/files/abcsuedstadt/images/Entdecker%20Guide/S%C3%BCdstadt%20Guide%20Juli%202023.pdf",
    "sale": "https://www.sale-koeln.de/gesch%C3%A4fte/s%C3%BCdstadt", "kio11": "https://web2.cylex.de/firma-home/kiosk-chlodwigplatz-16776153.html",
    "markt": "https://www.sponties.de/spots/koeln-chlodwigplatz/", "kurf": "https://koeln.mitvergnuegen.com/2020/veedeltour-suedstadt/",
}
CH, SE, BO, ME, UB, KA = "Chlodwigplatz", "Severinstr.", "Bonner Str.", "Merowingerstr.", "Ubierring", "Karolingerring"
KW = "Kartäuserwall"

# Straße | Nr | Art | echt | Name im Spiel | Sicherheit | Quellen | Schild (Grund, Schrift)
#   Sicherheit: gesichert (zwei unabhängige Quellen), gut (Overture ≥ 0,85 mit Hausnummer), mittel, geraten
CURATED = [
    # Der Platz im Uhrzeigersinn, ab der Severinstraße (Nordost) bis zum Tor. „-“ = Erdgeschoss unbekannt, kein Laden.
    (CH, "28", "kneipe", "Früh em Veedel", "Brauhaus Zum Brennkessel", "gesichert", "ov frueh frueh_z", "#3a2317 #e9cf8f"),
    (CH, "26", "cafe", "Tchibo", "Kaffeekontor Bohnenfass", "gut", "ov", "#1f3a5c #f1e3c2"),
    (CH, "24", "schuhe", "Rieker-Store", "Schuhhaus Sohlenglück", "gut", "ov", "#7c2230 #f4efe6"),
    (CH, "20", "drogerie", "dm (20–22)", "Drogerie Seifenblase", "gesichert", "ov dm", "#e9eef3 #2d4a80"),
    (CH, "18", "-", "", "", "geraten", "ov ork", ""),
    (CH, "16", "doener", "Lalem (Holzkohlegrill)", "Grillhaus Glutnest", "gesichert", "ov lalem", "#5a1f18 #f2d9a0"),
    (CH, "14", "baeckerei", "BackWerk", "Backstation Knusperkruste", "mittel", "bw14", "#f0ead9 #3f6a34"),
    (CH, "12", "baeckerei", "Bäckerei Merzenich", "Bäckerei Ährenkranz", "gesichert", "ov merz", "#7a2320 #f5e4c0"),
    (UB, "1", "haushalt", "Butlers", "Haushaltswaren Tafelfreude", "gesichert", "ov butl", "#23262b #f2efe9"),
    (UB, "3", "bank", "Sparkasse KölnBonn", "Stadtbank am Kreisel", "gesichert", "ov spk", "#9c2a2a #f6f1ea"),
    (UB, "4", "foto", "Photobox Digitaldruck", "Druckladen Farbpatrone", "gesichert", "ov foto", ""),
    (UB, "2", "apotheke", "Ubier Apotheke", "Apotheke Mörserstößel", "gut", "ov", "#2f6b49 #eef5ec"),
    (UB, "2", "mode", "Strumpfhaus", "Strumpfwaren Laufmasche", "gut", "ov", "#e8dfd2 #5b2a3f"),
    (CH, "6", "nudel", "Eppus Soup", "Suppenküche Löffelglück", "gesichert", "ov eppus", "#1f2f2b #f0c35a"),
    (CH, "4", "cafe", "Café Kult", "Café Plüschsofa", "gesichert", "ov kult", "#26211f #e7c98d"),
    (CH, "2", "cafe", "LAP Coffee", "Kaffeeluke Kurzer Schwarzer", "gesichert", "ov lap", "#2a4f8f #f3f3ee"),
    (CH, "2", "kiosk", "Tabakwaren/Kiosk", "Tabakwaren Pfeifenkopp", "mittel", "ov voigt", "#25423b #fbe9a8"),
    (CH, "2", "pizzeria", "Montebello (Schild auf Foto 2022, Seite Bonner Straße)", "Trattoria Mezzaluna", "mittel", "foto", ""),
    (BO, "1", "doener", "Mangal Döner", "Döner Spießgeselle", "gut", "ov", "#1d1d1f #e0b04a"),
    (BO, "3", "supermarkt", "REWE City (3–5)", "Veedelsmarkt Korbvoll", "gesichert", "ov rewe", "#8f2326 #f7f2ea"),
    (BO, "2", "nagelstudio", "Nagelstudio", "Nagelstudio Perlmutt", "gut", "ov", "#efdfe4 #7b3a5a"),
    (BO, "2", "hoerakustik", "Köttgen Hörakustik", "Hörakustik Lauschangriff", "gesichert", "ov foto", ""),
    (CH, "1", "handy", "o2 Shop (1–3)", "Mobilfunk Funkloch", "gesichert", "ov o2", "#1c2f5e #eaf1f8"),
    (CH, "1", "schmuck", "Juwelier", "Juwelier Goldtropfen", "mittel", "ov", "#2b2419 #ecd592"),
    (CH, "3", "schluesseldienst", "Schlüssel- und Schuhdienst", "Schlüsseldienst Schlüsselbart", "mittel", "ov", "#d9b52f #1f1f1f"),
    (CH, "5", "blumen", "Blumenladen (Foto 2022, heute nicht mehr in den Daten)", "Blumen Pusteblume", "mittel", "foto", ""),
    (CH, "5", "pizzeria", "Peperino", "Ristorante Tramonto", "gesichert", "ov pep", "#3b1d18 #f0dfbd"),
    (CH, "5", "doener", "Mr. Sha (Schawarma)", "Schawarma Drehmoment", "gesichert", "ov sha", "#22242a #e7a33c"),
    (CH, "5", "imbiss", "Südstadt-Hähnchen", "Hähnchenbude Knusperflügel", "gesichert", "ov haehn", "#c28a1e #3a1c10"),
    (ME, "3", "doener", "Mersin Tantuni", "Tantuni Pfannenrührer", "gut", "ov", "#6e2a1c #f4e3c1"),
    (KA, "1", "baeckerei", "BackWerk", "Backstube Krümelmacher", "gesichert", "ov bw1", "#f0ead9 #3f6a34"),
    (KA, "2", "cafe", "Coffee Fellows", "Kaffeehaus Fensterplatz", "gesichert", "ov coff", "#3a2a22 #f0dcc0"),
    (CH, "7", "imbiss", "Subway", "Sandwichtheke Langbrot", "gesichert", "ov sub", "#2d5e3a #f0d44c"),
    (CH, "7", "nudel", "CHi.NOO's (7 oder 9)", "Korea-Küche Gochujang", "mittel", "ov ork", "#f2ede2 #a5302b"),
    (CH, "9", "kiosk", "Zentrum Kiosk / Kiosk Nr. 1", "Kiosk Zum letzten Groschen", "gesichert", "ov zk", "#1f3d6b #f8e27a"),
    (CH, "9", "doener", "Döner Burger", "Dönerbude Nachtschwärmer", "gut", "ov", "#a5241f #ffe9a8"),
    (CH, "11", "pizzeria", "In Piazza", "Trattoria Campanile", "gut", "ov", "#27472f #f1e6cf"),
    (CH, "13", "shisha", "Shisha-Lounge", "Shisha-Bar Nebelschwaden", "gesichert", "ov maz", "#17151f #b08be0"),
    (CH, "15", "doener", "My Közet", "Ocakbasi Kohlenglut", "gesichert", "ov kozet", "#201a17 #e6bf6a"),
    (CH, "17", "handy", "Telekom Partner", "Telefonladen Klingelton", "gut", "ov", "#efeff1 #8e2f63"),
    (CH, "17", "reisebuero", "TUI ReiseCenter", "Reisebüro Fernweh", "geraten", "ov", "#cfe3ee #a3262b"),
    (KW, "1", "kneipe", "Torburg", "Kneipe Zur Zugbrücke", "gesichert", "ov foto", "#2a2320 #e8c27a"),
    (CH, "19", "-", "Severinstorburg (Veranstaltungen)", "", "gesichert", "ov geb", ""),
    # Severinstraße nördlich des Tors
    (SE, "1", "-", "", "", "geraten", "bk2400", ""),
    (SE, "2", "feinkost", "Südländische Feinkost", "Feinkost Olivenkorb", "gut", "ov", ""),
    (SE, "3", "restaurant", "Das Wurstamt (seit Mai 2026, vorher Tapas)", "Wirtschaft Pellkopp", "mittel", "wurst", ""),
    (SE, "5", "baeckerei", "Bäckerei Brochmann", "Bäckerei Röggelche", "gesichert", "ov broch mvsev", "#6b3a1c #f6e3b5"),
    (SE, "7", "sonderposten", "EuroShop", "Sonderposten Pfennigfuchser", "gut", "ov", "#d8c02c #2b2b2b"),
    (SE, "8", "kiosk", "Kiosk", "Kiosk Kurzstopp", "geraten", "ov", ""),
    (SE, "9", "blumen", "Florist", "Blumen Blütenstaub", "geraten", "ov", ""),
    (SE, "10", "restaurant", "Casita Mexicana", "Cantina Kaktusfeige", "gut", "ov", "#b5562a #fbe9c0"),
    (SE, "11", "metzger", "Wild und Geflügel", "Wildhandlung Fasanenfeder", "gut", "ov", ""),
    (SE, "13", "metzger", "Metzgerei", "Metzgerei Rollbraten", "mittel", "ov", ""),
    (SE, "14", "sanitaetshaus", "Sanitätshaus", "Sanitätshaus Rückenwind", "gut", "ov", ""),
    (SE, "16", "reformhaus", "Reformhaus Bacher", "Reformhaus Haferkorn", "gut", "ov", "#3f6b35 #f3f2de"),
    (SE, "19", "eis", "Eismanufaktur und Eiscafé", "Eismanufaktur Cremoso", "gut", "ov", ""),
    (SE, "20", "metzger", "Natur-Metzgerei Hennes", "Natur-Metzgerei Weideglück", "gut", "ov", ""),
    (SE, "21", "mode", "Hutgeschäft Diefenthal", "Hutmacherei Krempe", "gut", "ov", ""),
    (SE, "22", "mode", "Helenmode", "Damenmode Knopfloch", "gut", "ov", ""),
    (SE, "23", "mode", "Aïe Fashion", "Boutique Saumpfad", "gut", "ov", ""),
    (SE, "28", "kneipe", "Brauhaus Severin", "Brauhaus Zum Fässchenwirt", "gut", "ov", ""),
    (SE, "28", "doener", "LIM Falafel", "Falafel Kichererbse", "gut", "ov", ""),
    (SE, "28", "pizzeria", "Pizzeria (2022; laut Orten inzwischen zu)", "Pizzeria Schiefer Ofen", "mittel", "foto ov", ""),
    (SE, "31", "drogerie", "Parfümerie", "Parfümerie Duftwolke", "gut", "ov", ""),
    (SE, "33", "supermarkt", "ALDI SÜD", "Discount Sparbüchse", "gut", "ov", "#23396b #f2f2ee"),
    (SE, "34", "optiker", "Apollo-Optik", "Optik Adlerauge", "gut", "ov", ""),
    (SE, "35", "supermarkt", "Alnatura", "Bio-Markt Löwenzahn", "gut", "ov", "#e8a43a #2f4a26"),
    (SE, "36", "schmuck", "Juwelier", "Juwelier Vierundzwanzig Karat", "gut", "ov", ""),
    (SE, "40", "cafe", "Van Dyck Espressobar", "Espressobar Siebträger", "gesichert", "ov mvsev", ""),
    (SE, "41", "bar", "La Esquina (Tapas)", "Tapasbar Rinconcito", "gut", "ov", ""),
    (SE, "43", "schmuck", "Uhren und Schmuck", "Uhren & Schmuck Pendelschlag", "gut", "ov", ""),
    (SE, "44", "blumen", "Blumen Risse", "Blumen Tausendschön", "gut", "ov", ""),
    (SE, "45", "pizzeria", "Peperoni Pizza", "Pizza Holzscheit", "gut", "ov", ""),
    (SE, "47", "mode", "Keep Loving (47, andere Quelle: 50)", "Fair-Mode Baumwollfeld", "mittel", "ov mvsev", ""),
    (SE, "48", "optiker", "Ace & Tate", "Brillen Nasenfahrrad", "gut", "ov", ""),
    (SE, "48a", "mode", "Schuh- und Modeladen", "Schuhe & Mode Absatzwechsel", "mittel", "foto ov", ""),
    (SE, "50", "cafe", "Italienisches Café (Hausnummer aus dem Bild geschätzt)", "Caffè Schiuma", "mittel", "foto", ""),
    (SE, "50", "mode", "Damenmode", "Damenmode Faltenwurf", "gut", "ov", ""),
    (SE, "52c", "kiosk", "Kiosk mit grüner Leuchtschrift (Hausnummer geschätzt)", "Kiosk Nachtfalter", "mittel", "foto ov", ""),
    (SE, "49", "laden", "Insel – Laden für Gutes (auch: Fahrradladen)", "Laden Herzensding", "mittel", "mvsev ov", ""),
    (SE, "51", "kneipe", "Zum alten Brauhaus", "Brauhaus Zum Malzsack", "gut", "ov", ""),
    (SE, "52c", "restaurant", "Hayati", "Levanteküche Granatapfel", "gesichert", "ov mvsev", ""),
    (SE, "53", "eis", "Eisdiele", "Eisdiele Waffelhorn", "gut", "ov", ""),
    (SE, "54a", "cafe", "Löwen Café", "Café Mähnenpracht", "gesichert", "ov mvsev", ""),
    (SE, "57b", "nudel", "Ramen Kagetsu", "Ramentheke Schlürfgenuss", "gesichert", "ov mvsev", ""),
    (SE, "59", "cafe", "Katzentempel", "Katzencafé Schnurrhaar", "gut", "ov", ""),
    (SE, "61", "eis", "Eis Ecke", "Eisdiele Kugelrund", "gut", "ov", ""),
    (SE, "62", "kneipe", "Irish Pub", "Irish Pub Kleeblatt", "gut", "ov", "#1f4a2e #e9d28a"),
    (SE, "81", "kino", "Odeon", "Filmtheater Flimmerkiste", "mittel", "mvsev", ""),
    # Bonner Straße
    (BO, "4", "schmuck", "Juwelier", "Juwelier Ponte Vecchio", "gut", "ov", ""),
    (BO, "6", "cafe", "Café Qup / Il Barista", "Caffè Al Banco", "gut", "ov", ""),
    (BO, "7", "mode", "S.A.L.E.", "Restposten-Mode Schnäppchenjagd", "gesichert", "ov sale", ""),
    (BO, "8", "nudel", "Umibar (Sushi)", "Sushi-Bar Wasabi", "gut", "ov", ""),
    (BO, "9", "buch", "Cologne Comic House", "Comicladen Sprechblase", "gut", "ov", "#e2c02f #a02020"),
    (BO, "10", "eis", "Ais Eismanufaktur", "Eismanufaktur Nordpol", "gut", "ov", ""),
    (BO, "11", "kiosk", "Kiosk Chlodwigplatz (Pakete)", "Büdchen Paketschnur", "gesichert", "ov kio11", ""),
    (BO, "12", "optiker", "Optiker", "Optik Scharfblick", "gut", "ov", ""),
    (BO, "13", "cafe", "Einspänner (13, Overture: 19)", "Kaffeebar Kutschbock", "mittel", "mvcafe ov", ""),
    (BO, "15", "spielwaren", "Kinderwelt (15–17)", "Kinderladen Purzelbaum", "mittel", "abc", ""),
    (BO, "16", "optiker", "Optiker", "Optik Lupenrein", "gut", "ov", ""),
    (BO, "18", "doener", "Türkischer Grill", "Grillstube Fladenbrot", "gut", "ov", ""),
    (BO, "19", "nudel", "Akémi (Sushi)", "Sushi Reisblüte", "gut", "ov", ""),
    (BO, "21", "kneipe", "Kurfürstenhof", "Gaststätte Zum Zepter", "gesichert", "ov kurf", ""),
    (BO, "26", "bar", "TapaVinho", "Tapasbar Korkenzieher", "gut", "ov", ""),
    (BO, "28", "apotheke", "Apotheke", "Apotheke Silberwaage", "gut", "ov", ""),
    (BO, "30", "imbiss", "Asia-Imbiss", "Asia-Imbiss Glasnudel", "gut", "ov", ""),
    (BO, "32", "imbiss", "einBURGERung", "Burgerladen Doppeldecker", "gut", "ov", ""),
    (BO, "34", "pizzeria", "485Grad", "Pizza Steinofenhitze", "gut", "ov", "#17181a #f1efe9"),
    (BO, "38", "cafe", "Einbrand Rösterei", "Kaffeerösterei Trommelröster", "gesichert", "ov mvcafe", ""),
    # Merowingerstraße
    (ME, "2", "kneipe", "Zum Pitter", "Kneipe Zum Sparkästchen", "gesichert", "ov pitter", "#2f2119 #ecd08a"),
    (ME, "4", "sonnenstudio", "Sonnenstudio", "Sonnenstudio Bräunungsgrad", "gut", "ov", ""),
    (ME, "5", "feinkost", "Eier- und Käseladen", "Käse & Eier Lochblick", "gesichert", "ov mvmero", ""),
    (ME, "6", "mode", "green guerillas", "Grüne Mode Brennnessel", "gut", "ov", ""),
    (ME, "9", "eis", "Schmelzpunkt", "Eisladen Tautropfen", "gesichert", "ov mvmero", ""),
    (ME, "9", "friseur", "Friseur", "Friseur Scheitelpunkt", "gut", "ov", ""),
    (ME, "9", "hoerakustik", "Hörgeräte", "Hörakustik Ohrmuschel", "gut", "ov", ""),
    (ME, "10", "mode", "Alpakawelt (auch: Goldkant Interior)", "Strickwaren Alpenlama", "mittel", "ov mvmero", ""),
    (ME, "14", "imbiss", "Griechischer Grill", "Grill Ägäis", "gut", "ov", ""),
    (ME, "16", "optiker", "Augenoptiker", "Augenoptik Sehprobe", "gut", "ov", ""),
    (ME, "20", "cafe", "Café mit Plattenladen", "Plattencafé Rillentanz", "gesichert", "ov mvcafe", ""),
    (ME, "21", "post", "Post, Lotto, Zeitschriften", "Post & Lotto Briefschlitz", "gut", "ov", "#d9b52f #2a2a2a"),
    (ME, "23", "imbiss", "Kaltpresse (Säfte)", "Saftladen Fruchtpresse", "gut", "ov", ""),
    (ME, "25", "wein", "Weinhandlung", "Weinkontor Rebstock", "gut", "ov", ""),
    (ME, "29", "imbiss", "Bánh-Mì-Imbiss, vorher Grill", "Banh-Mi-Stube Knusperbaguette", "mittel", "mvmero ov", ""),
    (ME, "31", "bar", "Caña Tapas", "Tapasbar Mantilla", "gut", "ov", ""),
    (ME, "33", "cafe", "Café Armer Ritter", "Café Eischnee", "gesichert", "ov mvcafe", ""),
    (ME, "33", "hotel", "Hotel am Platz", "Hotel Reisekoffer", "gut", "ov", ""),
    (ME, "33a", "supermarkt", "PENNY", "Discount Kleingeld", "gut", "ov", "#a3241f #f3d23a"),
    (ME, "35", "kosmetik", "Kosmetik", "Kosmetik Puderquaste", "gut", "ov", ""),
    (ME, "37", "spielwaren", "Hampelmann", "Spielwaren Brummkreisel", "gut", "ov", ""),
    (ME, "37", "feinkost", "3 CL", "Delikatessen Kapernstrauch", "gut", "ov", ""),
    (ME, "39", "laden", "Künstlerbedarf Traumfarben", "Künstlerbedarf Farbtupfer", "gut", "ov", ""),
    (ME, "41", "mode", "Kinder- und Damenmode", "Kindermode Ringelsocke", "gut", "ov", ""),
    (ME, "42", "buch", "Antiquariat Schatzkiste", "Antiquariat Stockfleck", "gesichert", "ov mvmero", ""),
    (ME, "43", "restaurant", "Taqueria / Crêperie", "Taqueria Maisfladen", "gut", "ov mvmero", ""),
    (ME, "65", "kneipe", "KRAUTIs", "Fußballkneipe Abseitsfalle", "gesichert", "ov mvbar", ""),
    # Ubierring
    (UB, "6", "buch", "Thalia Mayersche (6–8)", "Bücherhaus Lesebändchen", "gesichert", "ov thal", "#2f5b46 #f2efe4"),
    (UB, "6", "tee", "Teeladen", "Teehaus Kandiszucker", "gesichert", "ov tee", ""),
    (UB, "13", "club", "Lichtung", "Musikbar Halbschatten", "gut", "ov", ""),
    (UB, "15", "restaurant", "Koreanischer Grill", "Korea-Grill Tischfeuer", "gut", "ov", ""),
    (UB, "17", "apotheke", "Apotheke", "Apotheke Heilkraut", "gut", "ov", ""),
    (UB, "18", "imbiss", "Veedel Vital (Salate)", "Salatbar Knackfrisch", "gut", "ov", ""),
    (UB, "19", "kneipe", "Ubier-Schänke", "Schankwirtschaft Zum Zapfhahn", "gesichert", "ov mvbar", "#33241a #e6cb8c"),
    (UB, "21", "waschsalon", "Waschsalon", "Waschsalon Schleudergang", "mittel", "ov", ""),
    (UB, "22", "bar", "Coellner Bar", "Bar Eiswürfel", "gut", "ov", ""),
    (UB, "24", "eis", "Eiscafé", "Eiscafé Spaghettieis", "gut", "ov", ""),
    # Karolingerring
    (KA, "3", "handy", "Reparatur.land", "Handyreparatur Displaybruch", "gut", "ov", ""),
    (KA, "4", "kaufhaus", "Woolworth (4–8, seit Dez. 2024)", "Kaufhaus Allesda", "gesichert", "ov wool", "#a3221f #f7f3ec"),
    (KA, "4", "mode", "KiK", "Billigmode Kleiderständer", "gut", "ov", "#a3221f #f2f2f2"),
    (KA, "5", "mode", "Kindermode", "Kindermode Strampelhose", "gut", "ov", ""),
    (KA, "7", "pfandhaus", "Leihhaus", "Pfandhaus Taschenuhr", "gut", "ov", "#1f2f4a #e0c25a"),
    (KA, "9", "feinkost", "Feinkost", "Feinkost Marmeladenglas", "gut", "ov", ""),
    (KA, "11", "bank", "Commerzbank", "Kreditbank Goldwaage", "gut", "ov", "#d9b52f #1f2a30"),
    (KA, "14", "friseur", "Friseur", "Friseur Lockenwickler", "gut", "ov", ""),
    (KA, "19", "friseur", "Barbier", "Barbier Rasierpinsel", "gut", "ov", ""),
    (KA, "21", "cafe", "Kaffeebar", "Kaffeebar Stehlampe", "gut", "ov", ""),
    (KA, "23", "nudel", "Sushi", "Sushi Bambusmatte", "gut", "ov", ""),
    (ME, "7", "mode", "Kleiderladen (Foto 2022)", "Kleiderladen Zwirnrolle", "mittel", "foto", ""),
    (KW, "3", "friseur", "Headlounge", "Friseur Wirbelwind", "gesichert", "ov foto", ""),
    (KW, "7", "restaurant", "Ecco (7–11)", "Gasthaus Tellerrand", "gesichert", "ov foto", ""),
]

# Häuser: Stil, Geschosse, Material/Farbe (Vorschlag fürs Spiel), Sicherheit, Quellen
BRICK, YELLOW, STUCCO, PLASTER, STONE = "#8c4a3a", "#c7a765", "#e4d9c1", "#d2cec4", "#c9bda6"
HOUSES = {
    (CH, "28"): ("Backstein, neugotisch, 1885/86, Denkmal 2802", 3, BRICK, "gesichert", "frueh frueh_w"),
    (SE, "1"): ("Backstein mit Stuck, Deutsche Neorenaissance, 1895, Eckhaus mit Dachgiebel, Gegenstück zu Platz 28", 4, BRICK, "gesichert", "bk2400"),
    (CH, "1"): ("Gründerzeit (Historismus), Denkmal 1081, Material unbekannt", 0, STUCCO, "gut", "bk2367"),
    (CH, "3"): ("Gründerzeit (Historismus), Denkmal 1082, Material unbekannt", 0, STUCCO, "gut", "bk2367"),
    (CH, "4"): ("Gründerzeit (Historismus), Denkmal, Material unbekannt", 0, STUCCO, "gut", "bk2367"),
    (CH, "6"): ("Gründerzeit (Historismus), Denkmal-Ensemble, Material unbekannt", 0, STUCCO, "gut", "bk2367"),
    (CH, "2"): ("Putz, vermutlich Nachkrieg", 5, PLASTER, "mittel", "geb"),
    (BO, "1"): ("Beton/Putz, vermutlich Nachkrieg", 5, PLASTER, "mittel", "geb"),
    (BO, "3"): ("Beton/Putz, vermutlich Nachkrieg", 6, PLASTER, "mittel", "geb"),
    (UB, "2"): ("Gründerzeit (Historismus), Denkmal-Ensemble", 0, STUCCO, "gut", "bk2367"),
    (UB, "5"): ("Gründerzeit um 1890, vier Achsen", 5, STUCCO, "gesichert", "bk2367"),
    (UB, "7"): ("Werkstein, Neoklassizismus, 1913, drei Achsen, Mittelerker", 4, STONE, "gesichert", "bk874"),
    (UB, "37"): ("Werkstein und Backstein, Jugendstil, drei Achsen, Erker", 0, STONE, "gesichert", "bk762"),
    (UB, "13"): ("Putz, hellgelb, Dach schwarz", 6, "#f4f2d2", "mittel", "geb"),
    (SE, "23"): ("Backstein mit Stuck, französische Neorenaissance, um 1890, drei Achsen", 4, BRICK, "gesichert", "bk2406"),
    (SE, "47"): ("Backstein, Historismus mit Barockformen, 1880er, vier Achsen", 3, BRICK, "gesichert", "bk2531"),
    (ME, "8"): ("Backstein mit Stuck, französische Neorenaissance, 1890–95", 4, BRICK, "gesichert", "bk2272"),
    (ME, "41"): ("Stuck, 1890–95, vier Achsen, Dachgauben", 4, STUCCO, "gesichert", "bk2575"),
    (ME, "48"): ("Putz mit Stuck, Jugendstil, um 1902", 0, STUCCO, "gesichert", "bk7257"),
    (BO, "42"): ("gelber Backstein mit Stuck, Neorenaissance, um 1890", 4, YELLOW, "gesichert", "bk2849"),
    (BO, "60"): ("Gründerzeit nach 1883", 4, STUCCO, "gut", "bk3549"),
    ("Alteburger Str.", "40"): ("um 1908, vier Achsen, Erker, Giebel", 4, STUCCO, "gesichert", "bk1540"),
    ("Alteburger Str.", "35"): ("um 1905, drei Achsen", 5, STUCCO, "gesichert", "bk1656"),
    ("Severinswall", "22"): ("Stuck, um 1905, vier Achsen", 0, STUCCO, "gesichert", "bk2326"),
}
for _n in ("3", "5", "13", "25", "27", "31", "43", "45", "55"):
    HOUSES[(SE, _n)] = ("schmales Drei-Fenster-Haus der Gründerzeit (Ensemble)", 0, BRICK if _n == "25" else STUCCO, "gut", "bk2406")
for _n in ("16", "18", "20", "22", "24", "26"):
    HOUSES[(ME, _n)] = ("Gründerzeit (Ensemble)", 0, STUCCO, "gut", "bk2272")
for _n in ("23", "34", "38", "40"):
    HOUSES[(BO, _n)] = ("Gründerzeit (Ensemble)", 0, STUCCO, "gut", "bk2849")

# Belegte Öffnungszeiten [Mo–Fr, Sa, So] und Außentische (Zahl = Vorschlag fürs Spiel)
EXTRA = {
    (CH, "28", "kneipe"): {"zeiten": [[16, 24], [11, 25], None], "zq": "frueh_z"},
    (CH, "4", "cafe"): {"zeiten": [[9, 25], [9, 27], [10, 24]], "zq": "kult", "tische": 12, "tq": "kult_t"},
    (CH, "12", "baeckerei"): {"zeiten": [[6, 19], [6, 19], [6, 18]], "zq": "merz_z", "tische": 5, "tq": "merz"},
    (CH, "14", "baeckerei"): {"zeiten": [[5, 19], [8, 14], [8, 13]], "zq": "bw14"},
    (CH, "6", "nudel"): {"zeiten": [[11.75, 22.5], [11.75, 23.5], [11.75, 22.5]], "zq": "eppus_z"},
    (CH, "5", "doener"): {"zeiten": [[11.5, 24], [11.5, 25], [11.5, 24]], "zq": "sha"},
    (CH, "5", "imbiss"): {"zeiten": [[11, 23], [11, 23], [11.5, 23]], "zq": "haehn"},
    (CH, "5", "pizzeria"): {"zeiten": [[11, 23], [11, 23], [11, 23]], "zq": "pep"},
    (CH, "1", "handy"): {"zeiten": [[10, 19], [10, 16], None], "zq": "o2"},
    (CH, "9", "kiosk"): {"zeiten": [[7, 25], [7, 27], [8, 25]], "zq": "zk"},
    (BO, "3", "supermarkt"): {"zeiten": [[7, 24], [7, 22], None], "zq": "rewe"},
    (UB, "6", "buch"): {"zeiten": [[10, 19], [10, 18], None], "zq": "thal"},
    (KA, "4", "kaufhaus"): {"zeiten": [[9, 19], [9, 19], None], "zq": "wool"},
    (KA, "1", "baeckerei"): {"zeiten": [[7, 22], [8.5, 21], [8.5, 21]], "zq": "bw1"},
    (SE, "5", "baeckerei"): {"zeiten": [[7, 18.5], [7, 15], None], "zq": "broch"},
    (SE, "40", "cafe"): {"zeiten": [[11, 18], [10, 19], None], "zq": "mvsev"},
    (ME, "5", "feinkost"): {"zeiten": [[10, 18.5], [9, 15], None], "zq": "mvmero"},
    (BO, "38", "cafe"): {"zeiten": [[8, 19], [9, 19], [9, 19]], "zq": "mvcafe"},
    (BO, "21", "kneipe"): {"tische": 6, "tq": "kurf"},
    (ME, "65", "kneipe"): {"tische": 4, "tq": "mvbar"},
}
# Eckhäuser am Platz: beide Straßenseiten zählen als Front (Meter aus den Grundrissen im Weltbau)
CORNER = {(CH, "5"): 21.2, (CH, "12"): 17.4, (CH, "17"): 14.9}
# Häuser von den Fotos: Aussehen und Farbe gelten vom Foto, Denkmalangaben stehen im Text
for _k, (_style, _floors, _col, _n) in PHOTO_HOUSES.items():
    _old = HOUSES.get(_k)
    HOUSES[_k] = (_style, _floors, _col, f"{certainty(_n)}, Bild {_n}", "foto" + (" " + _old[4] if _old else ""))
AWNING = {"cafe", "eis", "restaurant", "pizzeria", "doener", "imbiss", "baeckerei", "metzger", "feinkost", "blumen", "nudel", "kiosk"}
TABLES = {"cafe": 3, "eis": 3, "restaurant": 3, "pizzeria": 3, "kneipe": 3, "bar": 2, "nudel": 2, "doener": 2, "imbiss": 1, "baeckerei": 1, "shisha": 2}
RANK = {"gesichert": 0, "gut": 1, "mittel": 2, "geraten": 3}


def norm_street(text: str) -> str:
    s = re.sub(r"strasse|str\b\.?|str\.", "str", fold(text))
    s = re.sub(r"pl\b\.?$", "platz", s.strip())
    return re.sub(r"[^a-z]", "", s)


class Addresses:
    """Hausnummern mit Lage; findet die Adresse eines Ortes und die Straßenfront des Hauses dazu."""

    def __init__(self, items):
        self.items = items
        self.index = {(norm_street(a["s"]), a["n"].replace(" ", "").lower()): a for a in items}

    def of(self, text: str):
        head = text.split(", 50")[0]
        m = re.match(r"\s*(\D+?)[\s,]*(\d+)\s*([a-z]?)\b", head, re.I)
        if m:
            street, num, tail = m.groups()
        else:
            m = re.match(r"\s*(\d+)\s*([a-z]?)[\s,\-–\d]*\s+(\D+)", head, re.I)     # „3-5 Bonner Straße“
            if not m:
                return None
            num, tail, street = m.groups()
        s = norm_street(street)
        return self.index.get((s, num + tail.lower())) or self.index.get((s, num))


def fronts(items):
    """Straßenfront je Adresse aus den Kiezdaten: Hauskante, die der Hausnummer am nächsten liegt."""
    from shapely.geometry import LineString, Point, Polygon
    from shapely.strtree import STRtree
    houses = []
    for b in load_kiez()["buildings"]:
        ring = b["ring"]
        pts = list(zip(ring[::2], ring[1::2]))
        houses.append((Polygon(pts).buffer(0), pts, b))
    tree, out = STRtree([h[0] for h in houses]), {}
    for a in items:
        pt = Point(a["x"], a["y"])
        i = int(tree.nearest(pt))
        poly, pts, b = houses[i]
        if poly.distance(pt) > 6 or (b.get("name") or "") == "Severinstorburg":
            continue
        edges = [e for e in zip(pts, pts[1:] + pts[:1]) if math.dist(*e) >= 2.0]
        p, q = min(edges, key=lambda e: LineString(e).distance(pt))
        out[(a["s"], a["n"])] = {"kante": (round(p[0], 1), round(p[1], 1), round(q[0], 1), round(q[1], 1)),
                                 "breite": math.dist(p, q), "geschosse": b.get("floors") or 0}
    share = Counter(v["kante"] for v in out.values())
    for v in out.values():
        v["breite"] = round(v["breite"] / share[v["kante"]], 1)
    return out


def pick(cands):
    """Welche Orte einer Hausnummer im Erdgeschoss sichtbar sind: beste Belege zuerst, höchstens zwei."""
    def score(p):
        s = p["vertrauen"] + (0.1 if "meta" in p["quellen"] else 0) + (0.05 if p["status"] == "open" else 0)
        return s - (0.25 if set(p["quellen"]) <= {"Foursquare", "Overture"} else 0)
    good, seen = [], set()
    for p in sorted(cands, key=lambda p: (-score(p), p["id"])):
        if score(p) < 0.8 or p["kind"] in seen:
            continue
        seen.add(p["kind"])
        good.append(p)
    return good[:2] if len(good) > 1 and good[1]["vertrauen"] >= 0.95 else good[:1]


def main():
    known = {(c[0], c[1], c[2]) for c in CURATED}
    stray = [k for k in EXTRA if k not in known] + [q for c in CURATED for q in c[6].split() if q not in SOURCES]
    if stray:
        raise SystemExit(f"EXTRA oder Quelle ohne Eintrag: {stray}")
    kinds, words = load_kinds()
    by_id = {k["id"]: k for k in kinds}
    raw = json.loads((REF / "laeden-chlodwigplatz.json").read_text(encoding="utf-8"))
    adr_doc = json.loads((REF / "adressen-suedstadt.json").read_text(encoding="utf-8"))
    adr = Addresses(adr_doc["adressen"])
    front = fronts(adr_doc["adressen"])
    pos = {(a["s"], a["n"]): a for a in adr_doc["adressen"]}
    namer = Namer(words, by_id, [p["name"] for p in raw["orte"] if p["name"]])

    at = defaultdict(list)
    unplaced = 0
    for p in raw["orte"]:
        a = adr.of(p["adresse"])
        kind = classify(p, kinds)
        if a is None:
            unplaced += 1
        elif kind and by_id[kind]["has_sign"] and kind not in ("arzt", "studio") and p["status"] != "permanently_closed":
            at[(a["s"], a["n"])].append({**p, "kind": kind})

    rows, problems = [], []
    done = {(c[0], c[1]) for c in CURATED}
    for s, n, art, real, name, sure, src, sign in CURATED:
        if name:
            why = namer.problem(name)
            if why:
                problems.append(f"{s} {n} „{name}“: {why}")
            namer.used.add(fold(name))
        rows.append(dict(s=s, n=n, art=None if art == "-" else art, echt=real, name=name, sure=sure, src=src.split(), sign=sign.split(), hand=True))
    if problems:
        raise SystemExit("Namen gehen nicht:\n  " + "\n  ".join(problems))
    for key in sorted(at):
        if key in done:
            continue
        for p in pick(at[key]):
            rows.append(dict(s=key[0], n=key[1], art=p["kind"], echt="", ref=p["id"], name=namer.make(p["kind"], f"soll|{key[0]}|{key[1]}|{p['kind']}"),
                             sure="gut" if p["vertrauen"] >= 0.85 and len(p["quellen"]) > 1 else "mittel", src=["ov"], sign=[], hand=False))

    def street_key(r):
        a = pos[(r["s"], r["n"])]
        return math.dist((a["x"], a["y"]), PLAZA)
    order, out = {c[:3]: i for i, c in enumerate(CURATED)}, []
    streets = defaultdict(lambda: 1e9)
    for r in rows:
        streets[r["s"]] = min(streets[r["s"]], street_key(r))
    square_end = next(i for i, c in enumerate(CURATED) if c[0] == SE)

    def sort_key(r):
        i = order.get((r["s"], r["n"], r["art"] or "-"), 1e9) if r["hand"] else 1e9
        if i < square_end:
            return (0, i, 0, "")
        num = int(re.match(r"\d+", r["n"])[0])
        return (1, streets[r["s"]], num % 2 * 10000 + num, r["s"] + r["n"])
    rows.sort(key=sort_key)
    per_house = Counter((r["s"], r["n"]) for r in rows if r["art"])
    counters = Counter()
    fronts_out = []
    for r in rows:
        key = (r["s"], r["n"])
        a, f, h = pos[key], front.get(key), HOUSES.get(key)
        square = sort_key(r)[0] == 0
        side = "Platz" if square else ("ungerade" if int(re.match(r"\d+", r["n"])[0]) % 2 else "gerade")
        group = "Platz im Uhrzeigersinn" if square else f"{r['s']} {side}"
        counters[group] += 1
        extra = EXTRA.get((r["s"], r["n"], r["art"]), {})
        floors = (h[1] if h and h[1] else 0) or (f["geschosse"] if f else 0)
        width = CORNER.get(key) or (f["breite"] if f else None)
        e = {
            "strasse": r["s"], "nr": r["n"], "lage": [a["x"], a["y"]], "reihe": group, "folge": counters[group],
            "art": r["art"], "echt": r["echt"], "spielname": r["name"],
            "sicherheit": r["sure"], "quellen": r["src"], "von_hand": r["hand"],
            "front_m": round(width / max(1, per_house[key]), 1) if width else None, "eckhaus": key in CORNER or key in {(CH, "28"), (SE, "1"), (UB, "2"), (KA, "2")},
            "fassade": {"stil": h[0] if h else "unbekannt", "geschosse": floors or None, "farbe": h[2] if h else None,
                        "geschosse_quelle": ("haus" if h and h[1] else "geb") if floors else None,
                        "sicherheit": h[3] if h else "unbekannt", "quellen": h[4].split() if h else []},
        }
        if r.get("ref"):
            e["ort_id"] = r["ref"]
        if r["art"]:
            base = by_id[r["art"]]
            sg = r["sign"] or [base["sign"]["bg"], base["sign"]["text"]]
            hours = extra.get("zeiten") or [base["hours"]["mon_fri"], base["hours"]["sat"], base["hours"]["sun"]]
            f = spec(r["s"], r["n"], r["art"], sg[0], sg[1], extra.get("tische", TABLES.get(r["art"], 0)))
            how = lambda *keys, f=f: certainty(f["foto"]) if f["foto"] and set(keys) & set(f["gesehen"]) else "geraten"  # noqa: E731
            sg = f["sign"]
            e["schild"] = {"bauart": sg[0], "grund": sg[1], "schrift": sg[2], "schriftart": sg[3], "sicherheit": how("sign")} if sg else None
            e["ausleger"] = {**dict(zip(("bauart", "grund", "schrift", "text"), f["blade"])), "sicherheit": how("blade")} if f["blade"] else None
            aw = f["awning"]
            e["markise"] = {"ja": aw is not None, "bauart": aw[0] if aw else None, "farben": aw[1] if aw else [], "sicherheit": how("awning")}
            tb, um = f["tables"], f["umbrella"]
            e["aussentische"] = {"zahl": tb[1] if tb else 0, "stuhlfarbe": tb[0] if tb else None,
                                 "schirme": {"farbe": um[0], "zahl": um[1], "offen": um[2]} if um else None,
                                 "sicherheit": how("tables", "umbrella") if f["foto"] and set(f["gesehen"]) & {"tables", "umbrella"}
                                 else "gut" if "tische" in extra else "geraten", "quelle": extra.get("tq")}
            e["sockel"] = {"bauart": f["base"][0], "farbe": f["base"][1], "rahmen": f["frame"], "sicherheit": how("base", "frame")}
            e["auslage"] = {"teile": f["goods"], "sicherheit": how("goods")}
            e["rollgitter"] = {"bauart": f["shutter"][0], "farbe": f["shutter"][1], "wann": f["shutter"][2], "graffiti": f["tags"], "sicherheit": how("shutter", "tags")}
            e["foto"] = f["foto"]
            e["schluessel"] = f"{fold(r['s']).replace(' ', '').replace('.', '')}-{r['n']}-{r['art']}"
            fronts_out.append({"key": e["schluessel"], "name": r["name"], "kind": r["art"],
                               "w": e["front_m"] or 6.0, "square": square, **{k: f[k] for k in FRONT_FIELDS}})
            e["zeiten"] = {"mo_fr": hours[0], "sa": hours[1], "so": hours[2], "sicherheit": "mittel" if "zeiten" in extra else "geraten",
                           "quelle": extra.get("zq")}
        out.append(e)
    used = {q for e in out for q in e["quellen"] + e["fassade"]["quellen"] + [(e.get("zeiten") or {}).get("quelle"),
                                                                           (e.get("aussentische") or {}).get("quelle")]}
    doc = {
        "hinweis": "RECHERCHE mit echten Namen (nur in `echt`). Wird vom Spiel nicht geladen. Erzeugt von godot/tools/build_shop_targets.py.",
        "stand": "2026-12-21", "koordinaten": "Meter um den Mittelpunkt, x Ost, y Nord (wie placement.json)",
        "sicherheit": "gesichert = zwei unabhängige Quellen; gut = eine gute Quelle mit Hausnummer; mittel = Quellen alt, dünn oder im "
                      "Widerspruch; geraten = Vorschlag fürs Spiel ohne Beleg",
        "quellen": {k: v for k, v in SOURCES.items() if k in used | {"adr", "geb", "satzung", "markt"}},
        "anzahl": len(out),
    }
    lines = ",\n".join("  " + json.dumps(e, ensure_ascii=False) for e in out)
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=1)[:-2] + ',\n "laeden": [\n' + lines + "\n ]\n}\n", encoding="utf-8")
    print(f"{len(out)} Einträge ({sum(e['von_hand'] for e in out)} von Hand), {unplaced} Orte ohne auffindbare Hausnummer")
    print(Counter(e["sicherheit"] for e in out), Counter(e["strasse"] for e in out).most_common(12))
    print("ohne Hausfront am Platz:", [e["nr"] for e in out if e["folge"] and e["reihe"].startswith("Platz") and not e["front_m"]])
    write_sheet(out)
    lines = ",\n".join("  " + json.dumps(f, ensure_ascii=False) for f in fronts_out)
    FRONTS.write_text('{\n "hinweis": "Aussehen der Ladenfronten mit erfundenen Namen. Erzeugt von tools/build_shop_targets.py, Felder siehe '
                      'tools/front_specs.py.",\n "fronts": [\n' + lines + "\n ]\n}\n", encoding="utf-8")


def write_sheet(out):
    if not SHEET.exists():
        return
    rows = ["| Nr. | Adresse | echt | Art | Name im Spiel | Laden | Haus | Haus belegt |", "| --- | --- | --- | --- | --- | --- | --- | --- |"]
    for e in (e for e in out if e["reihe"].startswith("Platz")):
        h = e["fassade"]
        house = h["stil"] + (f", {h['geschosse']} Geschosse" if h["geschosse"] else "")
        rows.append(f"| {e['folge']} | {e['strasse']} {e['nr']} | {e['echt'] or 'Erdgeschoss unbekannt'} | {e['art'] or 'kein Laden'} | "
                    f"{e['spielname']} | {e['sicherheit']} | {house} | {h['sicherheit']} |")
    more = ["", "Von Hand geprüfte Läden der Straßen (Reihenfolge = Lauf der Hausnummern je Seite):", ""]
    groups = defaultdict(list)
    for e in out:
        if e["von_hand"] and not e["reihe"].startswith("Platz") and e["art"]:
            groups[e["reihe"]].append(f"{e['nr']} {e['echt']} → {e['spielname']} ({e['sicherheit']})")
    more += [f"- **{g}:** " + "; ".join(v) + "." for g, v in groups.items()]
    text = SHEET.read_text(encoding="utf-8")
    block = "<!-- TABELLE -->\n" + "\n".join(rows + more) + "\n<!-- /TABELLE -->"
    SHEET.write_text(re.sub(r"<!-- TABELLE -->.*?<!-- /TABELLE -->", lambda m: block, text, flags=re.S), encoding="utf-8")


if __name__ == "__main__":
    main()
