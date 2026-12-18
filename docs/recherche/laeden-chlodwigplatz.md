# Läden rund um den Chlodwigplatz: echte Lage, erfundene Namen

Stand 16.12.2026 (Auftrag 54, Teil „Läden“). Dieses Blatt erklärt, **welche Art Laden im 3D-Spiel (Godot) wo liegt und woher das
kommt**. Es enthält echte Namen und ist Recherche; das Spiel lädt es nicht. Im Spiel stehen nur erfundene Namen
(Regel HEIKEL in `docs/recherche/README.md`: keine echten Personen, Familien, Clubs, Labels, Marken).

## Die Idee in einem Satz

Wo in Wirklichkeit ein Nudelrestaurant liegt, steht im Spiel an derselben Stelle ein Nudelrestaurant, nur mit anderem Namen
(etwa „Nudelhaus Sternanis“). Ein Dönerladen bleibt ein Dönerladen. Häuser, in denen es in Wirklichkeit keinen Laden gibt, haben
im Spiel kein Ladenschild mehr.

## Quelle, Lizenz, Stand

- **Quelle:** Overture Maps Foundation, Thema `places` (Release 2026-12-16.0), per `godot/tools/fetch_places.py` gelesen: alle Orte
  im Quadrat ±260 m um den Mittelpunkt (Länge 6.9596, Breite 50.9219). Rohdaten: `docs/recherche/laeden-chlodwigplatz.json`.
- **Lizenz:** CDLA Permissive 2.0 (Overture Places; die Daten stammen u. a. von Meta und Microsoft, je Ort steht die Quelle in
  `quellen`). Lesen und auswerten ist erlaubt; das Spiel enthält ohnehin keinen echten Namen.
- **Google Maps** ist keine Datenquelle (Lizenz, außerdem von hier nicht erreichbar).
- **Gegenprobe im Netz:** Nur eine Stichprobe. Die Suche bestätigte, dass es in Altstadt-Süd einen Waschsalon gibt (passt zu
  dem einen Ort der Rohdaten); zu Döner, Bäckerei und Kiosk fand sie nichts Brauchbares. **Alles andere stammt aus genau einer
  Quelle und ist daher ungeprüft im strengen Sinn.** Die Spalte „Sicherheit“ unten drückt aus, wie sehr die Daten selbst
  überzeugen.

## Wie ein echter Ort zu einem Laden im Spiel wird

1. `fetch_places.py` holt die Orte (Name, Kategorie, Lage, Adresse, Vertrauen von Overture).
2. `build_shops.py` ordnet jede Kategorie einer **Art im Spiel** zu (`godot/data/shop_kinds.json`, bei Mehrdeutigem helfen
   Wörter im echten Namen wie „Döner“ oder „Pizza“). Was nicht zu einem Laden passt (Agenturen, Kanzleien, Dienstleister), bekommt
   **kein Schild**; Praxen (höchstens 20) und Studios (höchstens 14) nur auf Türen, die sonst frei bleiben.
3. Jeder Ort bekommt die **nächste passende Tür** aus dem Weltbau (höchstens 40 m Abstand mit Zuschlag; Läden bevorzugen
   Schaufenster-Wände, Praxen gewöhnliche Haustüren). Jede Tür gehört höchstens einem Laden.
4. Der Name wird **erfunden**, fest aus Art und Tür gewürfelt. Das Werkzeug lehnt einen Namen ab, wenn er einem echten Namen
   gleicht oder darin vorkommt, wenn er ein **prägendes Wort** mit irgendeinem echten Namen der Rohdaten teilt (Wörter wie
   „Café“, „Bäckerei“, „Eck“ zählen nicht), wenn er auf der Sperrliste steht (Ketten, Marken, bekannte Kölner Brauereien und
   Bäckereien) oder wenn er schon vergeben ist. `check_shops.gd` prüft das im Spiel noch einmal.
5. Betretbar sind bis zu drei Läden je Art mit Innenraum, die nächsten am Platz zuerst; die sieben Pflicht-Arten (Döner,
   Kiosk, Bäckerei, Kneipe, Nudelrestaurant, kleiner Supermarkt, Waschsalon) kommen zuerst dran.

## Sicherheit

- **gut:** Overture-Vertrauen ≥ 0,85 und die Tür höchstens 15 m vom echten Punkt.
- **mittel:** Vertrauen ≥ 0,6 und Tür höchstens 25 m daneben.
- **ungeprüft:** alles andere (unsichere Daten, weite Wege zur Tür, nur eine Quelle). Wirklich nachgeprüft ist nichts außer dem
  Waschsalon-Hinweis oben.

Grenzen: Overture sagt nicht, ob ein Ort im Erdgeschoss liegt (viele Praxen und Büros sitzen oben). Die Lage der Tür ist die
nächste Tür der **nachgebauten** Häuser, nicht die echte. Einige Orte der Rohdaten sind veraltet oder doppelt.
Der Waschsalon ist der einzige echte seiner Art im Ausschnitt; er liegt am Rand des Kiezes (rund 190 m vom Platz).

## Was fehlt oder ist unsicher

- Die Kiezkarte hat nur Häuser, keine Hausnummern: Die Zuordnung zu einer Tür ist eine Annäherung.
- Das Schaufenster-Muster der Häuser ist zufällig (jedes zweite Haus hat Schaufenster) und stimmt nicht mit der Wirklichkeit
  überein. Schaufenster ohne echten Laden stehen im Spiel leer, echte Läden ohne Schaufenster-Wand bekommen ihr Schild über
  die Haustür.
- Nicht dargestellt: dauerhaft geschlossene Orte, Orte mit Vertrauen unter 0,2, Orte ohne Tür in 40 m.

## Tabelle: echter Ort → Art im Spiel → erfundener Name

<!-- TABELLE -->
Stand der Zuordnung (von `build_shops.py` geschrieben): 1135 Orte in den Rohdaten (±260 m), 529 davon als Laden mit Schild geeignet (dauerhaft geschlossen: 32, Büro oder Dienstleister (kein Schild): 341, Vertrauen zu klein: 9), 1501 Türen im Weltbau, 419 Läden im Spiel, 110 Orte ohne passende Tür. Sicherheit: gut 190, mittel 153, ungeprüft 76.

Je Art im Spiel: Restaurant 44, Friseur 40, Gemischtwaren 39, Modegeschäft 30, Café 29, Bar 20, Arztpraxis 20, Juwelier 15, Nudelrestaurant 15, Studio 14, Club 14, Handyladen 14, Feinkost 13, Kiosk 13, Pizzeria 12, Buchladen 10, Döner-Imbiss 9, Supermarkt 8, Bank 7, Fahrradladen 7, Imbiss 7, Eisdiele 7, Kneipe 6, Bäckerei 4, Optiker 4, Hotel 4, Blumenladen 4, Apotheke 4, Metzgerei 3, Späti 2, Waschsalon 1.

| echter Ort (Kategorie) | Abstand | Art im Spiel | erfundener Name | betretbar | Sicherheit |
| --- | --- | --- | --- | --- | --- |
| Colonia Apotheke (pharmacy) | 1 m | Apotheke | Apotheke Flotte | ja | gut |
| Ubier Apotheke (pharmacy) | 2 m | Apotheke | Apotheke Gemütliche | ja | gut |
| Köttgen Hörakustik (medical_supply_store) | 28 m | Apotheke | Apotheke Laterne | ja | ungeprüft |
| dm-drogerie markt (pharmacy) | 21 m | Apotheke | Apotheke hinterm Dom | ja | mittel |
| Frau Maria Knist (doctors_office) | 2 m | Arztpraxis | Gemeinschaftspraxis Abendrot |  | ungeprüft |
| Sabine Toelke (homeopathy) | 3 m | Arztpraxis | Gemeinschaftspraxis Höttche |  | ungeprüft |
| Wellbeing-physiotherapie (physical_therapy) | 4 m | Arztpraxis | Gemeinschaftspraxis Lotse |  | ungeprüft |
| Dr. Phil. Christiane Hüsemann, Praxis Für Psychotherapie Nach Heilpraktikergesetz (complementary_and_alternative_medicine) | 2 m | Arztpraxis | Gemeinschaftspraxis Pfeife |  | ungeprüft |
| Dipl.-psych. Uwe Schönrade (psychology) | 2 m | Arztpraxis | Gemeinschaftspraxis Pooz |  | gut |
| Praxis Für Integrative Atemtherapie Und Psychotherapie (hpg) Ute Schreckenberg (psychotherapy) | 2 m | Arztpraxis | Gemeinschaftspraxis Veedel |  | ungeprüft |
| Zahnarztpraxis Dr. Alexandridis Zahnkompetenz-Köln (dental_clinic) | 3 m | Arztpraxis | Praxis Bär |  | gut |
| Dr. Med. Amir Bayanzadeh / Orthomedicus Köln Südstadt - Orthopädie, Allgemein- Unfallchirurgie, Sportmedizin (doctors_office) | 3 m | Arztpraxis | Praxis Fuhrmann |  | ungeprüft |
| Dr. Mahmoud Al-hafez Zahnarztpraxis (dental_clinic) | 3 m | Arztpraxis | Praxis Pooz |  | gut |
| Dr. Med. Dent. Christian Helpap (dental_clinic) | 3 m | Arztpraxis | Praxis Schlüssel |  | gut |
| Hausärztliche Gemeinschaftspraxis Meyer & Roth (doctors_office) | 1 m | Arztpraxis | Praxis Spatz |  | gut |
| Alexandra Kozma (midwifery) | 2 m | Arztpraxis | Praxis am Markt |  | ungeprüft |
| Ulrike Rachow Heilpraktikerin (complementary_and_alternative_medicine) | 1 m | Arztpraxis | Praxis am Turm |  | ungeprüft |
| Maite Citoler Hartmann Ärztin F. Homöopathie (homeopathy) | 3 m | Arztpraxis | Praxis an der Bahn |  | ungeprüft |
| Matthias Niggehoff (psychology) | 2 m | Arztpraxis | Praxis an der Brücke |  | gut |
| Gestaltpraxis Köln (counseling) | 3 m | Arztpraxis | Praxis an der Ecke |  | gut |
| Praxis Dr. Med. Elvira Germes - Akupunktur. Homöopathie. Psychotherapie (doctors_office) | 2 m | Arztpraxis | Praxisgemeinschaft am Eck |  | gut |
| Frauenarzt in Köln (doctors_office) | 2 m | Arztpraxis | Praxisgemeinschaft am Kranen |  | gut |
| Frau Dr. Med. Charlotte Schlang (psychotherapy) | 2 m | Arztpraxis | Praxisgemeinschaft am Turm |  | gut |
| Praxis für Psychosynthese (counseling) | 2 m | Arztpraxis | Praxisgemeinschaft an der Rampe |  | mittel |
| Kornstube Süd Biobackwaren Bioback- und Handelswaren (bakery) | 7 m | Bäckerei | Backhaus am Turm |  | mittel |
| Bäckerei Konditorei Brochmann (bakery) | 15 m | Bäckerei | Backstube Wächter | ja | gut |
| Bakery Merzenich (bakery) | 4 m | Bäckerei | Backstube am Hafen | ja | gut |
| BackWerk (bakery) | 9 m | Bäckerei | Backstube an der Brücke | ja | gut |
| Commerzbank (bank_or_credit_union) | 11 m | Bank | Kreditinstitut Fischer |  | gut |
| Greshake-klöppel Klaus-martin (financial_service) | 19 m | Bank | Kreditinstitut Krone | ja | mittel |
| Filiale Köln-Chlodwigplatz (bank_or_credit_union) | 20 m | Bank | Kreditinstitut Südwind |  | mittel |
| P-finance (financial_service) | 2 m | Bank | Stadtbank am Hafen |  | gut |
| Kölner Bank (bank) | 15 m | Bank | Stadtbank am Kranen | ja | mittel |
| Sparkasse KölnBonn - Filiale (credit_union) | 14 m | Bank | Stadtbank am Kreisel | ja | gut |
| Volksbank Köln Bonn eG - SB-Standort Chlodwigplatz (bank) | 6 m | Bank | Stadtbank an der Bahn | ja | gut |
| Coellner Bar (bar) | 4 m | Bar | Bar Lotse |  | gut |
| La Esquina (tapas_bar) | 7 m | Bar | Bar Pfeife |  | gut |
| Turista Süd (tapas_bar) | 9 m | Bar | Bar Ulme | ja | gut |
| Weinkneipe Zur Alten Wettannahme (wine_bar) | 18 m | Bar | Bar am Markt |  | mittel |
| Diva (gay_bar) | 4 m | Bar | Bar am Wall |  | mittel |
| alvinha Wein- & Kaffeebar (wine_bar) | 9 m | Bar | Cocktailstube Kappes |  | mittel |
| Fips Snack-Café (bar) | 8 m | Bar | Cocktailstube Schwaadlappe |  | mittel |
| Mazakalounge (hookah_bar) | 5 m | Bar | Cocktailstube Spatz | ja | mittel |
| Wein-Konzept.de (wine_bar) | 6 m | Bar | Cocktailstube Turmblick |  | mittel |
| unsicht-Bar (bar) | 2 m | Bar | Heiße Bar |  | gut |
| Fiffi Bar (cocktail_bar) | 16 m | Bar | Lustige Bar |  | mittel |
| Pablos Tapas Bar (tapas_bar) | 4 m | Bar | Sonnige Bar |  | mittel |
| Torburg (bar) | 13 m | Bar | Stille Bar | ja | gut |
| Peppe - Cucina Italiana (bar) | 12 m | Bar | Tapas an der Brücke |  | gut |
| The Legend (hookah_bar) | 2 m | Bar | Tapas an der Fähre | ja | gut |
| Maulvoll Weinbar (wine_bar) | 2 m | Bar | Tapas an der Mauer |  | gut |
| La Guitarra (tapas_bar) | 15 m | Bar | Tapas unterm Torbogen |  | mittel |
| Punky Panda / Cocktailbar & Ramen - Izakaya Style (cocktail_bar) | 3 m | Bar | Weinstube Jeckeneck |  | gut |
| Kajtek Cologne (bar) | 5 m | Bar | Weinstube Klüngel |  | gut |
| Gaststätte La Patata (tapas_bar) | 2 m | Bar | Weinstube Spatz |  | gut |
| Der Kerzenladen (flowers_and_gifts_store) | 7 m | Blumenladen | Blumen Fründe | ja | gut |
| Flora Fantastisch (florist) | 6 m | Blumenladen | Blumen Mauerblümchen | ja | ungeprüft |
| Der Kerzenladen (flowers_and_gifts_store) | 2 m | Blumenladen | Blumen Spatz | ja | gut |
| Helga Heider (nursery_and_gardening_store) | 8 m | Blumenladen | Blumenstube am Kranen |  | mittel |
| Der Büchermann (bookstore) | 14 m | Buchladen | Buchladen Fischer | ja | mittel |
| Litty Buchhandlung (bookstore) | 1 m | Buchladen | Buchladen Schwaadlappe |  | ungeprüft |
| Bürobedarf, Jörg Zimmermann (office_supply_store) | 11 m | Buchladen | Bücherstube am Eck |  | mittel |
| Cologne Comic House (comic_books_store) | 2 m | Buchladen | Bücherstube am Markt |  | gut |
| Mayersche (bookstore) | 11 m | Buchladen | Bücherstube am Zoll | ja | gut |
| Buchhandlung am Chlodwigplatz Johann Schumandl GmbH (bookstore) | 2 m | Buchladen | Bücherstube an der Fähre | ja | gut |
| Pl678 Café Und Plattenladen (vinyl_record_store) | 4 m | Buchladen | Lesestoff Fähre |  | ungeprüft |
| Hoppmann Holzblasinstrumentenmacher (music_and_dvd_store) | 1 m | Buchladen | Lesestoff Kanne |  | gut |
| Fantastic Store GmbH Comic Haus (bookstore) | 7 m | Buchladen | Lesestoff Kastanienhof |  | mittel |
| Traumfarben (art_supply_store) | 6 m | Buchladen | Lesestoff Südwind |  | gut |
| Van Dyck Espressobar (coffee_shop) | 15 m | Café | Bohne am Bayenturm |  | mittel |
| Hubert (cafe) | 15 m | Café | Bohne am Hafen |  | mittel |
| LAP COFFEE (coffee_shop) | 7 m | Café | Bohne am Markt |  | gut |
| Happy Berry Açaí (smoothie_juice_bar) | 8 m | Café | Bohne am Platz |  | mittel |
| YOGOÛT (frozen_yogurt_shop) | 23 m | Café | Bohne an der Ecke |  | mittel |
| Leuchte Kaffeebar (cafe) | 17 m | Café | Bohne hinterm Dom |  | mittel |
| nava mezze & bar (coffee_shop) | 21 m | Café | Kaffeeklatsch Abendrot |  | mittel |
| K (cafe) | 2 m | Café | Kaffeeklatsch Dachs |  | mittel |
| Les défenseurs du bon goût (coffee_shop) | 15 m | Café | Kaffeeklatsch Hahn |  | mittel |
| Café Walter (cafe) | 3 m | Café | Kaffeeklatsch Hirsch |  | gut |
| Café Il Barista Südstadt (cafe) | 1 m | Café | Kaffeeklatsch Jeckeneck |  | mittel |
| San Francisco Coffee (coffee_shop) | 3 m | Café | Kaffeeklatsch Kranich |  | ungeprüft |
| Coffee Fellows (cafe) | 5 m | Café | Kaffeeklatsch Laterne | ja | gut |
| Café Kult (cafe) | 1 m | Café | Kaffeeklatsch Schlüssel |  | gut |
| Alentejo - Cantina Do Bairro Sul (cafe) | 15 m | Café | Kaffeeklatsch Schwaadlappe |  | mittel |
| Leuchte - Köln (cafe) | 4 m | Café | Kaffeeklatsch Spatz |  | gut |
| Haptilu (cafe) | 20 m | Café | Kaffeeklatsch Südwind |  | mittel |
| Teeladen Am Chlodwigplatz (coffee_and_tea_supplies) | 3 m | Café | Tasse am Bayenturm | ja | gut |
| Hey! Coffee (cafe) | 18 m | Café | Tasse am Eck |  | mittel |
| Geschnitten Brot (cafe) | 5 m | Café | Tasse am Hafen |  | gut |
| Cafe Kneipe Physalis (cafe) | 7 m | Café | Tasse am Kreisel |  | mittel |
| Tchibo Filiale (coffee_shop) | 7 m | Café | Tasse am Markt | ja | gut |
| Café Einspänner (cafe) | 1 m | Café | Tasse am Stadtgarten |  | gut |
| MoccaGino (cafe) | 10 m | Café | Tasse am Turm | ja | gut |
| Croogys (cafe) | 1 m | Café | Tasse an der Brücke |  | gut |
| Cafe Bar Armer Ritter (cafe) | 1 m | Café | Tasse an der Ecke |  | gut |
| Kaltpresse (smoothie_juice_bar) | 17 m | Café | Tasse an der Fähre |  | mittel |
| Café Il Barista (cafe) | 20 m | Café | Tasse an der Linde |  | mittel |
| café qup (cafe) | 20 m | Café | Tasse an der Rampe |  | mittel |
| Altes Pfandhaus (jazz_and_blues_venue) | 29 m | Club | Bühne am Stadtgarten |  | ungeprüft |
| Tunnels (nightlife_venue) | 4 m | Club | Bühne am Wall |  | mittel |
| Artfassad Fassadengestaltung (performing_arts_venue) | 4 m | Club | Bühne an der Brücke |  | mittel |
| Tenri Japanisch-deutsche Kulturwerkstatt (cultural_center) | 3 m | Club | Bühne an der Linde |  | gut |
| nullzwo (music_venue) | 21 m | Club | Bühne hinterm Dom |  | mittel |
| Coloniacon (alle 2 Jahre Im Mai/juni) (event_venue) | 10 m | Club | Bühne unterm Torbogen |  | ungeprüft |
| Tsunami Club (dance_club) | 10 m | Club | Club Fischer |  | gut |
| WestLotto (casino) | 8 m | Club | Club Kranich |  | gut |
| Lichtung (music_venue) | 17 m | Club | Club Sonnenseite |  | mittel |
| WestLotto (casino) | 15 m | Club | Club Stille |  | gut |
| Zartbitter Theaterbüro (theatre_venue) | 1 m | Club | Club Treue |  | gut |
| Deutsch-Spanischer Kulturkreis Antonio Machado (cultural_center) | 7 m | Club | Tanzhaus Anker |  | gut |
| BOING Comedy (comedy_club) | 8 m | Club | Tanzhaus Brücke |  | ungeprüft |
| IG Severinsviertel (event_venue) | 13 m | Club | Tanzhaus Kranich |  | mittel |
| Calypso Grillbar (greek_restaurant) | 1 m | Döner-Imbiss | Döner an der Bahn |  | gut |
| Mersin Tantuni (fast_food_restaurant) | 2 m | Döner-Imbiss | Döner-Eck Lotse | ja | gut |
| Nimet Grill (turkish_restaurant) | 12 m | Döner-Imbiss | Dönerhaus Anker |  | gut |
| Mangal Döner (doner_kebab_restaurant) | 19 m | Döner-Imbiss | Dürüm am Platz | ja | mittel |
| Aladdin Imbiss Köln (lebanese_restaurant) | 7 m | Döner-Imbiss | Grill am Stadtgarten |  | gut |
| LIM Falafel (middle_eastern_restaurant) | 3 m | Döner-Imbiss | Imbiss Hahn | ja | gut |
| Süd-stadt-grill (fast_food_restaurant) | 6 m | Döner-Imbiss | Imbiss Pooz |  | gut |
| Döner Burger (middle_eastern_restaurant) | 5 m | Döner-Imbiss | Kebap-Stübchen Morgenrot | ja | gut |
| Peperoni (falafel_restaurant) | 5 m | Döner-Imbiss | Kebap-Stübchen Tonne |  | mittel |
| Gelateria Caffetaria Severino D'oro (ice_cream_shop) | 18 m | Eisdiele | Eisdiele Kappes |  | ungeprüft |
| Eiscafe Forum (ice_cream_shop) | 4 m | Eisdiele | Eismanufaktur Dachs |  | gut |
| Schmelzpunkt (ice_cream_shop) | 2 m | Eisdiele | Eismanufaktur Hahn |  | gut |
| Ais Eismanufaktur (ice_cream_shop) | 10 m | Eisdiele | Eismanufaktur Nordlicht |  | gut |
| Eiscafé Settebello GmbH (ice_cream_shop) | 9 m | Eisdiele | Eismanufaktur Spatz |  | gut |
| EIZ n the hood (ice_cream_shop) | 8 m | Eisdiele | Kugel am Kranen |  | mittel |
| Eismanufaktur Marano (ice_cream_shop) | 38 m | Eisdiele | Kugel am Markt |  | ungeprüft |
| Slope Road Cycling (bike_store) | 1 m | Fahrradladen | Fahrräder Gemütliche | ja | ungeprüft |
| Weiss Rad & Service (bike_repair_maintenance) | 14 m | Fahrradladen | Rad am Bayenturm |  | gut |
| Fahrradambulanz (bike_store) | 3 m | Fahrradladen | Rad an der Brücke | ja | mittel |
| Staub & Teer (bike_store) | 6 m | Fahrradladen | Rad an der Rampe |  | gut |
| Radfieber Fahrradladen Werkstatt Südstadt (bike_store) | 32 m | Fahrradladen | Speiche Klüngel |  | ungeprüft |
| Zweiradkollektiv (bike_repair_maintenance) | 14 m | Fahrradladen | Speiche Kranich | ja | ungeprüft |
| Kölner Gebraucht-Fahrradmarkt (bike_store) | 7 m | Fahrradladen | Speiche Linde |  | mittel |
| Richrath J. (produce_store) | 1 m | Feinkost | Delikatessen an der Linde |  | mittel |
| Fuiyoh (b2b_food_products) | 6 m | Feinkost | Feinkost Laterne |  | ungeprüft |
| Ludari (delicatessen) | 13 m | Feinkost | Feinkost Neue |  | gut |
| Can südländische Feinkost (specialty_foods_store) | 3 m | Feinkost | Feinkost Rote |  | gut |
| 3 CL (delicatessen) | 18 m | Feinkost | Käsekeller Klüngel |  | mittel |
| Nouvellune GmbH (food_and_beverage_store) | 6 m | Feinkost | Käsekeller Mauerblümchen |  | mittel |
| Eier Und Käse König (cheese_shop) | 2 m | Feinkost | Käsekeller Pfeife |  | gut |
| Alain Cassagneres Handelsagentur (food_and_beverage_store) | 16 m | Feinkost | Marktstand am Kranen |  | mittel |
| Lotta Wünscht Sich Was (delicatessen) | 16 m | Feinkost | Obst & Gemüse Dachs |  | mittel |
| Ginstanbul (b2b_food_products) | 1 m | Feinkost | Obst & Gemüse Pooz |  | mittel |
| Reformhaus Bacher (health_food_store) | 18 m | Feinkost | Obst & Gemüse Schaukel |  | mittel |
| Alnatura Super Natur Markt (organic_grocery_store) | 13 m | Feinkost | Obst & Gemüse Treff |  | gut |
| Biermann Carmen Schreibbüro (food_and_beverage_store) | 6 m | Feinkost | Obst & Gemüse Ulme |  | mittel |
| Penny Lane (hair_salon) | 21 m | Friseur | Friseur Dachs |  | mittel |
| Cut Professional (beauty_salon) | 25 m | Friseur | Friseur Feine |  | mittel |
| Hair & Nails Friseur & Nagelstudio (hair_salon) | 13 m | Friseur | Friseur Fröhliche |  | mittel |
| Fußpflege Erika Eck (spa) | 5 m | Friseur | Friseur Fründe | ja | gut |
| Numidia Health & Beauty (beauty_salon) | 9 m | Friseur | Friseur Gemütliche |  | ungeprüft |
| Simple Life (hair_salon) | 3 m | Friseur | Friseur Glocke | ja | mittel |
| Headlounge (hair_salon) | 13 m | Friseur | Friseur Goldene |  | mittel |
| Beauty And Laser Bar (laser_hair_removal) | 28 m | Friseur | Friseur Große |  | ungeprüft |
| hair Box Inh. Chris Stinner Friseur (hair_salon) | 11 m | Friseur | Friseur Klüngel |  | mittel |
| Nagelstudio Inh. Gerald Fechteler Nagelstudio (spa) | 16 m | Friseur | Friseur Rievkooche |  | mittel |
| Doc4beauty (skin_care_and_makeup) | 16 m | Friseur | Friseur Stern |  | ungeprüft |
| Friends Barberclub Friseur (barber) | 8 m | Friseur | Friseur Südwind |  | gut |
| Christian Zolling (nail_salon) | 1 m | Friseur | Friseur Treue |  | mittel |
| Galanti. (hair_salon) | 25 m | Friseur | Friseur Ulme |  | mittel |
| Süd CUT - Ihr Friseur und Zweithaar Spezialist (hair_salon) | 14 m | Friseur | Haarwerk am Bayenturm |  | gut |
| friseur d2h (beauty_salon) | 2 m | Friseur | Haarwerk am Eck |  | gut |
| Ac-ayurveda Massage (spa) | 2 m | Friseur | Haarwerk am Hafen |  | gut |
| Coiffeur Nora (beauty_salon) | 4 m | Friseur | Haarwerk am Kreisel |  | gut |
| Maskenraum (beauty_salon) | 24 m | Friseur | Haarwerk am Stadtgarten |  | mittel |
| Kwartier 31 (hair_salon) | 9 m | Friseur | Haarwerk am Tor |  | gut |
| Frank Simon Personalmanagement Gmbh (spa) | 7 m | Friseur | Haarwerk am Wall | ja | gut |
| Parfümerie Mallach (beauty_supply_store) | 18 m | Friseur | Haarwerk an der Brücke |  | mittel |
| Elenza Cosmetics (esthetician) | 9 m | Friseur | Kamm & Schere Höttche |  | ungeprüft |
| Cali Dream Nails (nail_salon) | 7 m | Friseur | Kamm & Schere Kanne |  | gut |
| Hair Room (hair_salon) | 22 m | Friseur | Kamm & Schere Kastanie |  | mittel |
| Jozef John Hairdesign (hair_salon) | 10 m | Friseur | Kamm & Schere Nordlicht | ja | mittel |
| Elegant Beauty Nails (nail_salon) | 24 m | Friseur | Kamm & Schere Schwaadlappe |  | ungeprüft |
| Marina Reinhardt (nail_salon) | 13 m | Friseur | Kamm & Schere Wippe |  | mittel |
| Nipken Inh. Heinz Rudolph (cosmetics_and_fragrance_store) | 16 m | Friseur | Salon Abendrot |  | mittel |
| Kosmetikstudio Baumann (beauty_salon) | 11 m | Friseur | Salon Glocke |  | ungeprüft |
| Hair by Lars (hair_salon) | 3 m | Friseur | Salon Hahn |  | ungeprüft |
| Sonnenstudio Sonnenblume (hair_salon) | 5 m | Friseur | Salon Löwe |  | gut |
| Naturkosmetik Vedana (beauty_salon) | 12 m | Friseur | Salon Mauerblümchen |  | gut |
| Janvier Cosmetics (beauty_salon) | 3 m | Friseur | Salon Schlüssel |  | gut |
| Dirk Holstegge (hair_salon) | 2 m | Friseur | Salon Schwaadlappe |  | gut |
| Für Haarige Angelegenheiten (hair_salon) | 3 m | Friseur | Schnittstelle am Bayenturm |  | gut |
| Barber & Shop By D-Ren (barber) | 1 m | Friseur | Schnittstelle am Tor |  | gut |
| Elem (beauty_salon) | 2 m | Friseur | Schnittstelle am Zoll |  | gut |
| UNISEX Deutschland GmbH (hair_salon) | 16 m | Friseur | Schnittstelle an der Ecke |  | mittel |
| Medizinische Fußpflege & Nagelstudio Köln Dagmar Vollberg (hair_salon) | 17 m | Friseur | Schnittstelle an der Rampe |  | mittel |
| S.O.L. Kontor (liquor_store) | 4 m | Späti | Getränke an der Brücke | ja | gut |
| Der Weinladen (liquor_store) | 5 m | Späti | Getränkemarkt Wippe |  | gut |
| Reparatur.land (mobile_phone_store) | 2 m | Handyladen | Funkhaus am Platz | ja | gut |
| LAPLAND Laptops (electronics_store) | 14 m | Handyladen | Handyfix am Kranen | ja | mittel |
| Collogia Unternehmensberatung Ag (it_service_and_computer_repair) | 3 m | Handyladen | Handyfix am Platz | ja | gut |
| Internetcafe Chlodwig (telecommunications_service) | 9 m | Handyladen | Handyfix am Tor |  | mittel |
| Onlinefotobestellung Köln (camera_and_photography_store) | 17 m | Handyladen | Handyfix am Wall |  | mittel |
| Cavitec Gmbh (electronic_parts_supplier) | 19 m | Handyladen | Handyfix an der Brücke |  | ungeprüft |
| wap3 Technologies GmbH (telecommunications_service) | 5 m | Handyladen | Handyfix unterm Torbogen |  | mittel |
| TLV Ton-Lichtverleih (electronics_store) | 11 m | Handyladen | Reparatur Hahn |  | mittel |
| Studio Carl / Mietstudios In Köln (camera_and_photography_store) | 1 m | Handyladen | Reparatur Schwaadlappe |  | ungeprüft |
| E U C Online Service GmbH (telecommunications_service) | 12 m | Handyladen | Reparatur Sonnenseite |  | mittel |
| Reparatur.Land (it_service_and_computer_repair) | 9 m | Handyladen | Telefon Abendrot |  | gut |
| Photobox Digitaldruck (camera_and_photography_store) | 20 m | Handyladen | Telefon Fischer |  | mittel |
| Telekom Partner Shop Chlodwigplatz (mobile_phone_store) | 2 m | Handyladen | Telefon Krone | ja | gut |
| Phone Heaven (mobile_phone_store) | 2 m | Handyladen | Telefon Pooz |  | ungeprüft |
| Severinsviertel Köln (hotel) | 19 m | Hotel | Hotel Eule |  | mittel |
| Alanya Long Beach Resort Hotel (hotel) | 9 m | Hotel | Hotel Höttche |  | gut |
| Finca Mallorca GmbH (hostel) | 2 m | Hotel | Hotel Wächter |  | mittel |
| Hotel Am Chlodwigplatz (hotel) | 12 m | Hotel | Pension Pooz |  | gut |
| Subway (sandwich_shop) | 3 m | Imbiss | Bratwurst am Kranen | ja | gut |
| Italian Street Kitchen (diner) | 19 m | Imbiss | Bratwurst an der Brücke |  | mittel |
| Beng's Burger (burger_restaurant) | 10 m | Imbiss | Burgerbude Fischer |  | gut |
| Alteburger Straße (burger_restaurant) | 2 m | Imbiss | Frittenbude am Turm |  | mittel |
| Veedelgulasch (comfort_food_restaurant) | 10 m | Imbiss | Imbiss Heiße | ja | mittel |
| Baguettina (fast_food_restaurant) | 10 m | Imbiss | Imbiss Lotse |  | gut |
| Die Suppenbar (fast_food_restaurant) | 10 m | Imbiss | Schnellimbiss an der Brücke |  | mittel |
| 1st Cologne Candy Factory Kamellebudchen (candy_store) | 3 m | Kiosk | Büdche Jeckeneck |  | ungeprüft |
| Kiosk 46 (kiosk) | 14 m | Kiosk | Büdche Kappes | ja | ungeprüft |
| AN Zentrum Köln GmbH (tobacco_shop) | 4 m | Kiosk | Büdche Laterne |  | gut |
| Havana Kiosk (kiosk) | 14 m | Kiosk | Büdche Ulme | ja | ungeprüft |
| Zigarren Günther (smoke_and_vape_store) | 15 m | Kiosk | Büdchen am Markt |  | mittel |
| Kiosk Nr. 1 (kiosk) | 2 m | Kiosk | Büdchen an der Brücke | ja | gut |
| Kiosk K7 (kiosk) | 3 m | Kiosk | Kiosk Eule |  | ungeprüft |
| Tabakwaren Voigtländer (smoke_and_vape_store) | 3 m | Kiosk | Kiosk Gemütliche |  | mittel |
| Feinkost-Engels (candy_store) | 1 m | Kiosk | Kiosk Kastanienhof |  | ungeprüft |
| Mykiosk (convenience_store) | 21 m | Kiosk | Kiosk Stille | ja | mittel |
| Kiosk am Ubierring (convenience_store) | 6 m | Kiosk | Späti am Bayenturm |  | mittel |
| Kiosk Chlodwigplatz (newspaper_and_magazines_store) | 18 m | Kiosk | Späti an der Brücke |  | mittel |
| Kiosk 24 (convenience_store) | 3 m | Kiosk | Trinkhalle am Zoll |  | gut |
| Pitter (pub) | 0 m | Kneipe | Em Eck | ja | gut |
| Elsa (gastropub) | 8 m | Kneipe | Kneipe Turmblick | ja | gut |
| Keimaks (gastropub) | 4 m | Kneipe | Stüffje an der Mauer |  | gut |
| Der Bootsmann (dive_bar) | 3 m | Kneipe | Zapfhahn am Zoll | ja | mittel |
| Chlodwigeck (gastropub) | 22 m | Kneipe | Zum Dunkelen Bär | ja | mittel |
| Ubier-Schänke (gastropub) | 7 m | Kneipe | Zum Fidelen Bär |  | gut |
| A. Lifestyle (shopping) | 2 m | Gemischtwaren | Allerlei Brücke |  | gut |
| Bett & Decke (furniture_store) | 9 m | Gemischtwaren | Allerlei Jeckeneck |  | mittel |
| Atelier Valentin Atelier für Schmuckgestaltung (art_gallery) | 2 m | Gemischtwaren | Allerlei Kappes |  | mittel |
| Stammhaus „schmitz-backes“ (shopping) | 18 m | Gemischtwaren | Allerlei Lotse |  | ungeprüft |
| Hundesalon JeFELLt (pet_groomer) | 3 m | Gemischtwaren | Allerlei Rheinblick |  | gut |
| Hundesalon Rocky (pet_groomer) | 4 m | Gemischtwaren | Allerlei Wächter |  | gut |
| Möbel Lack Up (furniture_store) | 29 m | Gemischtwaren | Geschenke Abendrot |  | ungeprüft |
| Porzellan-Werkstatt (hardware_home_and_garden_store) | 12 m | Gemischtwaren | Geschenke Bär |  | gut |
| Kinderbuchladen Köln (toy_store) | 2 m | Gemischtwaren | Geschenke Dachs |  | ungeprüft |
| MaJourie (art_gallery) | 5 m | Gemischtwaren | Geschenke Fischer |  | mittel |
| Antike Möbel Verkauf & Restaurierung (furniture_store) | 14 m | Gemischtwaren | Geschenke Hahn |  | ungeprüft |
| Nordmut (sporting_goods_store) | 10 m | Gemischtwaren | Geschenke Höttche |  | gut |
| Mr. Cut (shopping) | 12 m | Gemischtwaren | Geschenke Kappes |  | mittel |
| Tin Tin Deo (shopping) | 2 m | Gemischtwaren | Geschenke Klüngel |  | ungeprüft |
| EuroShop (discount_store) | 3 m | Gemischtwaren | Krimskrams am Hafen |  | gut |
| Farbraumgallery (art_gallery) | 18 m | Gemischtwaren | Krimskrams am Stadtgarten |  | ungeprüft |
| Panter & Kmiotek (furniture_store) | 21 m | Gemischtwaren | Krimskrams am Turm |  | mittel |
| Annika Graf - Atelier Für Blockflötenbau (musical_instrument_store) | 24 m | Gemischtwaren | Krimskrams am Wall |  | ungeprüft |
| Froschkönig (gift_shop) | 11 m | Gemischtwaren | Krimskrams an der Bahn |  | mittel |
| Metallbau Geyer (building_supply_store) | 17 m | Gemischtwaren | Krimskrams an der Brücke |  | mittel |
| Cotopaxi Moccasins & Ponchos (gift_shop) | 8 m | Gemischtwaren | Krimskrams an der Mauer |  | gut |
| Sailing Office (sporting_goods_store) | 3 m | Gemischtwaren | Krimskrams hinterm Dom |  | mittel |
| Petra Cannata (toy_store) | 13 m | Gemischtwaren | Krimskrams unterm Torbogen |  | ungeprüft |
| Altertümchen (shopping) | 9 m | Gemischtwaren | Laden Anker |  | ungeprüft |
| Fake Art De (art_gallery) | 34 m | Gemischtwaren | Laden Bär |  | ungeprüft |
| Gemeinnützige Werkstätten Köln GmbH - Kunsthaus KAT18 (art_gallery) | 16 m | Gemischtwaren | Laden Fischer |  | mittel |
| Thomas Prangenberg (home_goods_store) | 8 m | Gemischtwaren | Laden Kastanienhof |  | gut |
| cambio CarSharing-Station Severinswall (shopping) | 25 m | Gemischtwaren | Laden Krone |  | mittel |
| Junimo (gift_shop) | 14 m | Gemischtwaren | Laden Lindenhof |  | ungeprüft |
| Leihhaus Köln-süd (pawn_shop) | 3 m | Gemischtwaren | Laden Mauerblümchen |  | gut |
| Magic Pyramid Brücher & Partner (home_improvement_store) | 10 m | Gemischtwaren | Laden Morgenrot |  | mittel |
| Galant Service (key_and_locksmith) | 2 m | Gemischtwaren | Laden Pooz |  | gut |
| Saxophonwerkstatt Ralph Buschardt Ehemals Hoppmannsax (musical_instrument_store) | 14 m | Gemischtwaren | Laden Treff |  | gut |
| cambio CarSharing-Station Chlodwig (shopping) | 10 m | Gemischtwaren | Laden Wächter |  | gut |
| art.fair International GmbH (art_gallery) | 2 m | Gemischtwaren | Wunderkiste am Markt |  | mittel |
| Hampelmann Spielwaren (toy_store) | 5 m | Gemischtwaren | Wunderkiste am Platz |  | gut |
| Matzak K. Dipl.-ing. M.arch. Architekten (building_supply_store) | 28 m | Gemischtwaren | Wunderkiste am Turm |  | ungeprüft |
| Woolworth (department_store) | 18 m | Gemischtwaren | Wunderkiste am Zoll |  | mittel |
| Butlers (home_goods_store) | 1 m | Gemischtwaren | Wunderkiste an der Ecke |  | gut |
| Wild und Geflügel (butcher_shop) | 10 m | Metzgerei | Fleischerei am Tor |  | gut |
| Natur-Metzgerei Hennes (butcher_shop) | 15 m | Metzgerei | Fleischerei an der Ecke |  | mittel |
| Werner's Metzgerei (butcher_shop) | 24 m | Metzgerei | Wurstladen Kranich |  | mittel |
| Onkel Schick (mens_clothing_store) | 2 m | Modegeschäft | Boutique am Bayenturm |  | gut |
| Keep Loving (clothing_store) | 26 m | Modegeschäft | Boutique an der Linde |  | ungeprüft |
| Strumpfhaus D. Schmuckat (clothing_store) | 6 m | Modegeschäft | Boutique an der Mauer |  | gut |
| Rieker-Store Chlodwigplatz (shoe_store) | 22 m | Modegeschäft | Kleiderschrank Abendrot | ja | mittel |
| Das Produkt (fashion_boutique) | 22 m | Modegeschäft | Kleiderschrank Hirsch |  | mittel |
| Mimapi (second_hand_clothing_store) | 1 m | Modegeschäft | Kleiderschrank Kappes | ja | gut |
| Feluci (designer_clothing) | 2 m | Modegeschäft | Kleiderschrank Kastanienhof |  | ungeprüft |
| S.A.L.E. Marc Hinterkausen (childrens_clothing_store) | 7 m | Modegeschäft | Kleiderschrank Rievkooche |  | mittel |
| Diefenthal1905 Severinstrasse (hat_store) | 8 m | Modegeschäft | Kleiderschrank Schaukel |  | gut |
| Medov Änderungsatelier (tailor) | 17 m | Modegeschäft | Kleiderschrank Schwaadlappe |  | mittel |
| GEA (shoe_store) | 14 m | Modegeschäft | Mode Alte |  | mittel |
| Kenavo Kindermoden (childrens_clothing_store) | 4 m | Modegeschäft | Mode Flotte |  | gut |
| Rica Caiser (fashion_boutique) | 20 m | Modegeschäft | Mode Hahn |  | mittel |
| Sanitätshaus Willecke (clothing_store) | 13 m | Modegeschäft | Mode Neue | ja | gut |
| Hochzeitsprofis-akademie (bridal_shop) | 4 m | Modegeschäft | Mode Rievkooche |  | gut |
| Änderungsschneiderei Jahedi (sewing_and_alterations) | 11 m | Modegeschäft | Mode Schwaadlappe |  | gut |
| E. Viehweger (clothing_store) | 5 m | Modegeschäft | Mode Sonnenseite |  | gut |
| Samura (fashion_accessories_store) | 10 m | Modegeschäft | Mode Spatz |  | mittel |
| Karnevalshaus.de (costume_store) | 8 m | Modegeschäft | Mode Südwind |  | ungeprüft |
| Ni-ki (fashion_boutique) | 4 m | Modegeschäft | Mode Treue |  | mittel |
| Zohus Rheinmanufaktur (childrens_clothing_store) | 17 m | Modegeschäft | Mode Ulme |  | mittel |
| Aïe - Fashion & Photography (fashion_boutique) | 30 m | Modegeschäft | Mode Wächter |  | ungeprüft |
| green guerillas (clothing_store) | 5 m | Modegeschäft | Schuhhaus am Eck |  | gut |
| Petite Pali (childrens_clothing_store) | 4 m | Modegeschäft | Schuhhaus am Platz |  | gut |
| Bettina Schön (fashion_accessories_store) | 1 m | Modegeschäft | Schuhhaus an der Bahn |  | ungeprüft |
| F. Handwerk (clothing_store) | 10 m | Modegeschäft | Schuhhaus an der Brücke |  | ungeprüft |
| Helenmode (clothing_store) | 12 m | Modegeschäft | Schuhhaus an der Ecke |  | gut |
| Plan B Modedesign (fashion_boutique) | 6 m | Modegeschäft | Schuhhaus an der Linde |  | gut |
| Alpakawelt (fashion_accessories_store) | 1 m | Modegeschäft | Schuhhaus an der Mauer |  | gut |
| Kik Köln (clothing_store) | 9 m | Modegeschäft | Schuhhaus unterm Torbogen | ja | gut |
| Tabioka (japanese_restaurant) | 6 m | Nudelrestaurant | Heiße Nudel |  | mittel |
| EAT HAPPY (sushi_restaurant) | 7 m | Nudelrestaurant | Nudelhaus Drachenbart |  | gut |
| CHi.NOO's (korean_restaurant) | 7 m | Nudelrestaurant | Nudelhaus Sternanis | ja | mittel |
| Umibar (sushi_restaurant) | 13 m | Nudelrestaurant | Nudelhaus an der Mauer |  | gut |
| Ming Ming Asia Express (asian_restaurant) | 11 m | Nudelrestaurant | Nudelküche Kastanienhof | ja | mittel |
| Reiseck (japanese_restaurant) | 12 m | Nudelrestaurant | Nudelküche Kranich |  | mittel |
| Rim Khong (thai_restaurant) | 4 m | Nudelrestaurant | Nudelküche Lotse |  | gut |
| Gangnam Barbecue (korean_restaurant) | 2 m | Nudelrestaurant | Nudelküche Pooz | ja | gut |
| Karma Indian Restaurant (indian_restaurant) | 6 m | Nudelrestaurant | Nudelküche Schlüssel |  | mittel |
| Limes (indian_restaurant) | 20 m | Nudelrestaurant | Nudelstube Wächter |  | mittel |
| Akémi (sushi_restaurant) | 1 m | Nudelrestaurant | Schlürf-Stube Morgenrot |  | gut |
| Sweet Sushi Köln Südstadt (sushi_restaurant) | 6 m | Nudelrestaurant | Schlürf-Stube Pooz |  | gut |
| Thai Gourmet Ubierring (thai_restaurant) | 3 m | Nudelrestaurant | Schlürf-Stube Spatz | ja | ungeprüft |
| Mj Kitchen (sushi_restaurant) | 3 m | Nudelrestaurant | Wok am Markt |  | gut |
| Xốp (vietnamese_restaurant) | 1 m | Nudelrestaurant | Wok am Platz |  | mittel |
| alfuß optik (eyewear_store) | 5 m | Optiker | Brillenwerkstatt an der Bahn |  | gut |
| Apollo-Optik (eyewear_store) | 5 m | Optiker | Durchblick an der Fähre |  | gut |
| Tobias Brandhofer Augenoptik (eyewear_store) | 2 m | Optiker | Optik Fröhliche |  | gut |
| Smile Optic (eyewear_store) | 2 m | Optiker | Optik Treue | ja | gut |
| Rosticceria Massimo (italian_restaurant) | 18 m | Pizzeria | Pizzeria Alaaf Bär |  | mittel |
| Pizzeria Romantica (pizza_restaurant) | 2 m | Pizzeria | Pizzeria Alaaf Kastanienhof |  | gut |
| Blickwinkel Südstadt (italian_restaurant) | 3 m | Pizzeria | Pizzeria Alaaf Klüngel |  | gut |
| Antica Pizzeria Nennillo (italian_restaurant) | 4 m | Pizzeria | Pizzeria Alaaf Spatz |  | gut |
| Piccola (italian_restaurant) | 8 m | Pizzeria | Pizzeria Alte | ja | mittel |
| Peperoni Pizza (pizza_restaurant) | 2 m | Pizzeria | Pizzeria Flotte |  | gut |
| Da's Lupo (italian_restaurant) | 5 m | Pizzeria | Pizzeria Große |  | gut |
| Pizzeria Totò e Peppino 2.0 (italian_restaurant) | 2 m | Pizzeria | Pizzeria Stille |  | gut |
| Pizzeria Napoli (pizza_restaurant) | 2 m | Pizzeria | Steinofen am Kranen |  | ungeprüft |
| Rosticceria Massimo (italian_restaurant) | 2 m | Pizzeria | Steinofen am Turm |  | gut |
| Peperoni Pizza (italian_restaurant) | 25 m | Pizzeria | Steinofen an der Ecke |  | mittel |
| Pizza Grande Fratello (pizza_restaurant) | 1 m | Pizzeria | Steinofen an der Rampe | ja | gut |
| Höhn's (german_restaurant) | 12 m | Restaurant | Essen am Bayenturm |  | mittel |
| Bar Bagatelle (brasserie) | 2 m | Restaurant | Essen am Kranen |  | mittel |
| Alteburger Hof (french_restaurant) | 21 m | Restaurant | Essen am Markt |  | mittel |
| Veedel Vital (salad_bar) | 1 m | Restaurant | Essen am Stadtgarten |  | gut |
| Sbarcologne (afghani_restaurant) | 31 m | Restaurant | Essen am Wall |  | ungeprüft |
| ecco Gastro GmbH (restaurant) | 7 m | Restaurant | Essen an der Fähre |  | mittel |
| Alexander Hövener (restaurant) | 23 m | Restaurant | Essen unterm Torbogen |  | mittel |
| Tapavinho (portuguese_restaurant) | 11 m | Restaurant | Gasthaus Zum Bunten Lotse |  | ungeprüft |
| Odessa (ukrainian_restaurant) | 12 m | Restaurant | Gasthaus Zum Stillen Kranich |  | gut |
| Wienerwald (restaurant) | 2 m | Restaurant | Gasthaus Zur Roten Wippe |  | gut |
| Ecco Frozen Yogurt (restaurant) | 8 m | Restaurant | Gasthaus Zur Sonnigen Kanne |  | ungeprüft |
| Früh Em Veedel (german_restaurant) | 2 m | Restaurant | Gasthaus am Brunnen |  | gut |
| In Piazza (restaurant) | 15 m | Restaurant | Gasthaus an der Bahn |  | gut |
| My Közet Restaurant (turkish_restaurant) | 17 m | Restaurant | Gasthaus an der Brücke |  | mittel |
| Lalem Restaurant (turkish_restaurant) | 21 m | Restaurant | Gasthaus an der Fähre |  | mittel |
| Café Mansito (restaurant) | 2 m | Restaurant | Küche am Bayenturm |  | gut |
| Opera (restaurant) | 5 m | Restaurant | Küche am Hafen |  | mittel |
| Der Grüne Zwerg (caterer) | 20 m | Restaurant | Küche am Markt |  | ungeprüft |
| El Barrilito (spanish_restaurant) | 19 m | Restaurant | Küche am Stadtgarten |  | mittel |
| Speisekammer (german_restaurant) | 2 m | Restaurant | Küche an der Fähre |  | gut |
| Ecco (restaurant) | 3 m | Restaurant | Küche an der Linde |  | ungeprüft |
| Flor y Canela (peruvian_restaurant) | 14 m | Restaurant | Restaurant Fischer |  | gut |
| Oxin (mediterranean_restaurant) | 5 m | Restaurant | Restaurant Lotse |  | gut |
| Weinkneipe Zur alten Wettannahme (german_restaurant) | 4 m | Restaurant | Restaurant Stern |  | gut |
| Brasserie aller Kolör (french_restaurant) | 17 m | Restaurant | Restaurant Veedel |  | mittel |
| Dinner Club Cologne (restaurant) | 21 m | Restaurant | Restaurant Wippe |  | mittel |
| Petit Pure White (restaurant) | 19 m | Restaurant | Stube Brücke |  | mittel |
| Capricorn Aries Brasserie (european_restaurant) | 5 m | Restaurant | Stube Fähre |  | gut |
| Mongogo Cologne (mexican_restaurant) | 5 m | Restaurant | Stube Höttche |  | gut |
| Restaurant Thormann (german_restaurant) | 8 m | Restaurant | Stube Kanne |  | mittel |
| La Casona De La Abuela (restaurant) | 1 m | Restaurant | Stube Kranich |  | ungeprüft |
| Rimibo GmbH Gastronomiebetrieb (food_and_drink) | 21 m | Restaurant | Stube Löwe |  | mittel |
| Eppus Soup (soup_restaurant) | 3 m | Restaurant | Stube Mauerblümchen |  | gut |
| Maison Blue (french_restaurant) | 19 m | Restaurant | Stube Morgenrot |  | mittel |
| AafRock Ernie Staub (restaurant) | 4 m | Restaurant | Stube Turmblick |  | mittel |
| Caña Tapas-Bar und Restaurant (spanish_restaurant) | 14 m | Restaurant | Stube Veedel |  | gut |
| Lotta (bar_and_grill_restaurant) | 9 m | Restaurant | Tafelrunde Fähre |  | gut |
| La Salata (restaurant) | 15 m | Restaurant | Tafelrunde Hirsch |  | ungeprüft |
| Steakhaus Em Veedel (german_restaurant) | 16 m | Restaurant | Tafelrunde Kranich |  | mittel |
| Brauhaus Severin (german_restaurant) | 17 m | Restaurant | Tafelrunde Krone |  | mittel |
| Café Rendezvous (bistro) | 10 m | Restaurant | Tafelrunde Lotse |  | mittel |
| Crêperie Bande à Part (pancake_house) | 13 m | Restaurant | Tafelrunde Löwe |  | gut |
| phaedra Restaurant (european_restaurant) | 3 m | Restaurant | Tafelrunde Spatz |  | gut |
| HITCHCOCK (food_and_drink) | 3 m | Restaurant | Tafelrunde Veedel |  | ungeprüft |
| schmuck & objekte katrin brusius (jewelry_store) | 5 m | Juwelier | Goldschmiede Wächter |  | mittel |
| Luitgard Korte (goldsmith) | 22 m | Juwelier | Juwelier am Eck |  | ungeprüft |
| Selina Juwelier Kuyumcu (jewelry_store) | 2 m | Juwelier | Juwelier am Wall |  | ungeprüft |
| Katja Pusch Klunkerwerk I Goldschmiede Köln (jewelry_store) | 3 m | Juwelier | Juwelier am Zoll |  | gut |
| Ugur Juwelier GmbH (jewelry_store) | 11 m | Juwelier | Juwelier an der Brücke |  | gut |
| Ahmed A. Dr (jewelry_store) | 8 m | Juwelier | Juwelier an der Fähre |  | mittel |
| Annette Kreutter (jewelry_store) | 2 m | Juwelier | Juwelier an der Linde |  | gut |
| Cordula Rössler (goldsmith) | 3 m | Juwelier | Juwelier an der Rampe |  | gut |
| Atelier Für Schmuck Und Objekte (goldsmith) | 15 m | Juwelier | Schmuck Krone |  | ungeprüft |
| Andreas Wieneke (jewelry_store) | 5 m | Juwelier | Schmuck Lindenhof |  | mittel |
| Juwelier Firenze (jewelry_store) | 2 m | Juwelier | Schmuck Rievkooche |  | gut |
| Alice Juwelier (jewelry_store) | 3 m | Juwelier | Schmuck Schlüssel |  | mittel |
| Betonklunker Schmuck und mehr (jewelry_store) | 6 m | Juwelier | Schmuck Treff |  | gut |
| KölnGold (goldsmith) | 11 m | Juwelier | Schmuck Turmblick |  | gut |
| LANDWEHR Uhren und Schmuck (jewelry_store) | 3 m | Juwelier | Schmuck Veedel |  | gut |
| Tanzquartier Köln (dance_studio) | 5 m | Studio | Atelier Fründe |  | gut |
| YTTP - Reformer - Südstadt (pilates_studio) | 5 m | Studio | Atelier Kanne |  | gut |
| Achtsamkeitskompass Marlene Hirschfeld (meditation_center) | 1 m | Studio | Atelier Klüngel |  | ungeprüft |
| in.form - EMS-Training (fitness_trainer) | 1 m | Studio | Atelier Stern |  | gut |
| 3xom Yoga (yoga_studio) | 6 m | Studio | Atelier Turmblick |  | ungeprüft |
| Marcel Niehues (fitness_trainer) | 2 m | Studio | Studio Glocke |  | ungeprüft |
| Ganesha Bodyart (tattoo_and_piercing) | 5 m | Studio | Studio Heiße |  | gut |
| Lothar Thomas Massage-praxis (massage_therapy) | 3 m | Studio | Studio Krone |  | ungeprüft |
| Fifty Felon Tattoo (tattoo_and_piercing) | 4 m | Studio | Studio Lustige |  | gut |
| Klavierschule Süd (music_school) | 3 m | Studio | Studio Schaukel |  | mittel |
| Body Street (gym) | 6 m | Studio | Studio Schwaadlappe |  | gut |
| A Place Like Om (yoga_studio) | 3 m | Studio | Studio am Platz |  | ungeprüft |
| Zendo Köln E.v. (meditation_center) | 5 m | Studio | Studio am Turm |  | ungeprüft |
| Anja Fedeler Faszientherapie (wellness_service) | 4 m | Studio | Studio an der Brücke |  | ungeprüft |
| Gusto Italiano D.O.C (grocery_store) | 12 m | Supermarkt | Lebensmittel Brücke | ja | mittel |
| Tamers frische Kiste (grocery_store) | 0 m | Supermarkt | Lebensmittel Wächter | ja | mittel |
| ALDI SÜD (grocery_store) | 5 m | Supermarkt | Markt am Tor |  | gut |
| Netto (discount_store) | 6 m | Supermarkt | Markt an der Bahn |  | mittel |
| Lena Breuer (convenience_store) | 4 m | Supermarkt | Tante-Emma an der Ecke |  | mittel |
| Ökomarkt Südstadt (grocery_store) | 2 m | Supermarkt | Veedelsmarkt Klüngel | ja | gut |
| REWE (grocery_store) | 3 m | Supermarkt | Veedelsmarkt Kranich | ja | gut |
| PENNY (discount_store) | 3 m | Supermarkt | Veedelsmarkt Stern |  | gut |
| Eco Express Waschsalon (laundromat) | 4 m | Waschsalon | Wäscherei Treff | ja | mittel |
<!-- /TABELLE -->
