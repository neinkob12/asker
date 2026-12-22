# Läden der Südstadt: Soll-Liste nach Hausnummern (Auftrag 56, Strang `laeden`, Teil 1 und 1b)

Stand 21.12.2026. Recherche mit echten Namen, das Spiel lädt nichts davon. Maschinenlesbar: `laeden-soll.json` (erzeugt von
`godot/tools/build_shop_targets.py`), Hausnummern mit Lage: `adressen-suedstadt.json`, Rohdaten: `laeden-chlodwigplatz.json` (jetzt ±460 m).
Im Spiel stehen nur die erfundenen Namen (Regel HEIKEL).

## Womit gearbeitet wurde und womit nicht

- **Fotos des Spielers** (19 Bilder, die meisten 2022, Bild 1 und 5 älter): Platz rundherum und Severinstr. 1 bis etwa 52. Sie dienen nur als
  Beschreibung, liegen nicht im Repo und werden nie Textur. Was darauf zu sehen ist, trägt „gesehen (Foto, 2022)“. Widersprechen sich Foto und
  aktuelle Daten, gilt für den Laden der neuere Eintrag, für das Haus das Foto.
- Mapillary, KartaView und Wikimedia sind vom Netz gesperrt, Google Street View ist keine erlaubte Quelle. Was kein Foto zeigt (Schild, Markise,
  Reihenfolge im Haus), bleibt geraten und ist so markiert.
- **Privatnamen:** 1611 Namen von Praxen und Einzelpersonen sind aus der Rohdatei entfernt (`godot/tools/place_privacy.py`, läuft beim Holen mit).
- **Overture Places** (Release 2026-12-16.0): 2496 Orte, 2438 davon mit Hausnummer. **Overture addresses** (Land NRW): 1600 Hausnummern mit
  genauer Lage. 2332 Orte liegen damit an einer bekannten Hausnummer.
- **Netz:** Nur die Auszüge der Suchmaschine, die Seiten selbst sind gesperrt. Adressen darin sind brauchbar, Zeiten widersprechen sich oft.
- **Overture buildings:** Geschosse für einen Teil der Häuser; Fassadenmaterial fast nie (8 von 2406), am Platz nur Nr. 2, Bonner Str. 1 und 3.

## Diagnose: warum der Platz heute nicht stimmt

Gemessen an den 419 Läden in `godot/data/shops.json`:

| Befund | Zahl |
| --- | --- |
| Tür sitzt an der Straßenfront der richtigen Hausnummer | 139 (33 %) |
| richtige Straße, falsche Hausnummer | 55 |
| falsche Straße | 4 |
| Tür **nicht an der Straßenfront** (Hof, Rückseite, Seitenwand, auch zweite Seite von Eckhäusern) | 214 (51 %) |
| Laden an einem Haus ohne Schaufenster (Schaufenster sind gewürfelt) | 239 (57 %) |
| nur aus Foursquare, meist alt | 99 |
| nur aus Handelsdaten mit Vertrauen 0,5, oft Büro oder Wohnung | 56 |

(7 Läden haben eine Adresse, die sich nicht auflösen ließ.) Von 1573 Türen im Weltbau liegen nur 407 an der Straßenfront einer Hausnummer.
Die Zuordnung „nächste Tür“ füllt deshalb Höfe.

Fehler am Platz selbst (heutiger Stand):

- **Nr. 24** (Schuhgeschäft): beide Türen leer, der Laden sitzt am Severinswall 2.
- **Nr. 20–22** (Drogerie, 16 m Front, der größte Laden der Ostseite): Tür der Hauptfront leer, dazu als „Apotheke“ eingeordnet.
- **Nr. 18**: zwei Praxisschilder wie Läden. **Nr. 16** (Holzkohlegrill): leer, er steht an Nr. 12 neben der Bäckerei.
- **Nr. 14** (Bäckerei-Kette): fehlt ganz, weil Overture sie nicht kennt.
- **Nr. 28** (Brauhaus): steht dort, aber als „Gasthaus“ in einem gewürfelten Haus; daneben ein „Friseur“, der eine Personalagentur ist.
- **Nr. 2** (Kaffee): an der Rückseite. Vorn steht ein Lokal, das es laut Daten an Nr. 4 gab (nur Foursquare, alt).
- **Nr. 5**: „Wienerwald“ ist der Vorgänger des heutigen Italieners. **Nr. 7 und 9, 9 und 11** vertauscht.
- **Nr. 11 und 15**: haben im Weltbau keine eigene Tür; der Grill von Nr. 15 steht am Karolingerring 8.
- **Bonner Str. 1** (Döner) steht an Nr. 3. Ein Friseur aus der Merowingerstraße 9 steht als Geschenkladen am Ubierring 7.
- **Ubierring 1**: neben dem Haushaltswarenladen ein Kiosk, der zu Nr. 14–16 gehört. Die Buchhandlung (Nr. 6–8) steht an Nr. 10.
- Häuser sind Zufall: Das neugotische Backsteinhaus Nr. 28 und sein Gegenstück Severinstr. 1 rahmen das Tor und sind nicht zu erkennen.

Fehler in den Werkzeugen, die nebenbei auffielen (in `build_shops.py` behoben, wirkt ab dem nächsten Lauf): Die Sperrliste war an
Leerzeichen zerlegt, so waren „Bäckerei“, „Pizza“, „King“ und „Hut“ gesperrt; „Café“ wurde zu „caf“ und galt als echter Name; Gattungswörter mit Umlaut
wurden nie erkannt. Deshalb heißt heute keine Bäckerei „Bäckerei …“ und kein Café „Café …“.

## Der Platz rundherum

Im Uhrzeigersinn ab dem Tor: Ostseite von Norden nach Süden (28 bis 12), Mündung Ubierring, Südostseite (6, 4, 2), Bonner Straße,
Südwestseite (1, 3, 5), Merowingerstraße, Karolingerring, Westseite von Süden nach Norden (7 bis 17), Kartäuserwall, Tor.
Spalte „Laden“: gesichert = zwei Quellen, gut = eine gute Quelle mit Hausnummer, mittel = alt oder widersprüchlich, geraten = ohne Beleg.

<!-- TABELLE -->
| Nr. | Adresse | echt | Art | Name im Spiel | Laden | Haus | Haus belegt |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Chlodwigplatz 28 | Früh em Veedel | kneipe | Brauhaus Zum Brennkessel | gesichert | Backstein, neugotisch, 1885/86, Denkmal 2802, 3 Geschosse | gesichert |
| 2 | Chlodwigplatz 26 | Tchibo | cafe | Kaffeekontor Bohnenfass | gut | schmales Haus, weißer Putz, 5 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 3 | Chlodwigplatz 24 | Rieker-Store | schuhe | Schuhhaus Sohlenglück | gut | Nachkrieg, brauner Putz, Einzelfenster mit hellen Rahmen, 5 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 4 | Chlodwigplatz 20 | dm (20–22) | drogerie | Drogerie Seifenblase | gesichert | zweigeschossiger Neubau, hell (2022 grau gestrichen) mit rotbraunen Klinkerpfeilern, dahinter hohe fensterlose Giebelwand, 2 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 5 | Chlodwigplatz 18 | Erdgeschoss unbekannt | kein Laden |  | geraten | Nachkrieg, blassgelber Putz mit Steingewänden, vier Achsen, rotes Ziegeldach, 4 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 6 | Chlodwigplatz 16 | Lalem (Holzkohlegrill) | doener | Grillhaus Glutnest | gesichert | ockergelber Putz, weiße Fensterrahmen, 4 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 7 | Chlodwigplatz 14 | BackWerk | baeckerei | Backstation Knusperkruste | mittel | im Foto unkenntlich gemacht, Erdgeschoss dunkel mit Vordach, 4 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 8 | Chlodwigplatz 12 | Bäckerei Merzenich | baeckerei | Bäckerei Ährenkranz | gesichert | Nachkrieg, beiger Putz, geschwungene Front mit breiten dunklen Fensterbändern, braunes Satteldach, 4 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 9 | Ubierring 1 | Butlers | haushalt | Haushaltswaren Tafelfreude | gesichert | Nachkrieg, beige Natursteinplatten, quadratische Einzelfenster mit Rollläden; zur Ringseite ein weißer Abschnitt mit Stützen, 4 Geschosse | gesehen (Foto, 2022), Bild 7 |
| 10 | Ubierring 3 | Sparkasse KölnBonn | bank | Stadtbank am Kreisel | gesichert | Nachkrieg, helle Platten mit Fensterbändern, 4 Geschosse | gesehen (Foto, 2022), Bild 8 |
| 11 | Ubierring 4 | Photobox Digitaldruck | foto | Druckladen Farbpatrone | gesichert | Nachkrieg, graugrüner Rauputz, vorgesetzte weiße Fensterrahmen, 6 Geschosse | gesehen (Foto, 2022), Bild 8 |
| 12 | Ubierring 2 | Ubier Apotheke | apotheke | Apotheke Mörserstößel | gut | Gründerzeit, Denkmal-Ensemble, sandbeiger Putz mit Fenstergiebeln, 5 Geschosse | gesehen (Foto, 2022), Bild 8 |
| 13 | Ubierring 2 | Strumpfhaus | mode | Strumpfwaren Laufmasche | gut | Gründerzeit, Denkmal-Ensemble, sandbeiger Putz mit Fenstergiebeln, 5 Geschosse | gesehen (Foto, 2022), Bild 8 |
| 14 | Chlodwigplatz 6 | Eppus Soup | nudel | Suppenküche Löffelglück | gesichert | Gründerzeit, Denkmal-Ensemble, hellgelber Putz mit gelben Klinkerstreifen, 5 Geschosse | gesehen (Foto, 2022), Bild 8 |
| 15 | Chlodwigplatz 4 | Café Kult | cafe | Café Plüschsofa | gesichert | Gründerzeit, Denkmal, sandbrauner Putz, schwarze Ladenfront, 5 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 16 | Chlodwigplatz 2 | LAP Coffee | cafe | Kaffeeluke Kurzer Schwarzer | gesichert | runde Ecke zur Bonner Straße, graugrüner Putz, Sprossenfenster, 5 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 17 | Chlodwigplatz 2 | Tabakwaren/Kiosk | kiosk | Tabakwaren Pfeifenkopp | mittel | runde Ecke zur Bonner Straße, graugrüner Putz, Sprossenfenster, 5 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 18 | Chlodwigplatz 2 | Montebello (Schild auf Foto 2022, Seite Bonner Straße) | pizzeria | Trattoria Mezzaluna | mittel | runde Ecke zur Bonner Straße, graugrüner Putz, Sprossenfenster, 5 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 19 | Bonner Str. 1 | Mangal Döner | doener | Döner Spießgeselle | gut | Nachkrieg, beige, zwei Reihen runder Erker, 5 Geschosse | gesehen (Foto, 2022), Bild 9 |
| 20 | Bonner Str. 3 | REWE City (3–5) | supermarkt | Veedelsmarkt Korbvoll | gesichert | Nachkrieg, Fensterbänder mit blaugrauen Brüstungsplatten, 6 Geschosse | gesehen (Foto, 2022), Bild 9 |
| 21 | Bonner Str. 2 | Nagelstudio | nagelstudio | Nagelstudio Perlmutt | gut | beiger Putz mit weißem, kantigem Erker, Laden mit Steinpfeilern, 5 Geschosse | gesehen (Foto, 2022), Bild 9 |
| 22 | Bonner Str. 2 | Köttgen Hörakustik | hoerakustik | Hörakustik Lauschangriff | gesichert | beiger Putz mit weißem, kantigem Erker, Laden mit Steinpfeilern, 5 Geschosse | gesehen (Foto, 2022), Bild 9 |
| 23 | Chlodwigplatz 1 | o2 Shop (1–3) | handy | Mobilfunk Funkloch | gesichert | Gründerzeit, Denkmal 1081, gelb-cremefarbener Putz mit Muschelgiebeln, Mansarddach mit Ziergiebel, 4 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 24 | Chlodwigplatz 1 | Juwelier | schmuck | Juwelier Goldtropfen | mittel | Gründerzeit, Denkmal 1081, gelb-cremefarbener Putz mit Muschelgiebeln, Mansarddach mit Ziergiebel, 4 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 25 | Chlodwigplatz 3 | Schlüssel- und Schuhdienst | schluesseldienst | Schlüsseldienst Schlüsselbart | mittel | Gründerzeit, Denkmal 1082, graubeiger Putz mit Fenstergiebeln, Mansarddach mit Gauben, 5 Geschosse | gesehen (Foto, ohne Datum), Bild 5 |
| 26 | Chlodwigplatz 5 | Blumenladen (Foto 2022, heute nicht mehr in den Daten) | blumen | Blumen Pusteblume | mittel | Nachkrieg, hellgrauer glatter Putz, einzelne Fenster, Ecke zur Merowingerstraße, 5 Geschosse | gesehen (Foto, 2022), Bild 10 |
| 27 | Chlodwigplatz 5 | Peperino | pizzeria | Ristorante Tramonto | gesichert | Nachkrieg, hellgrauer glatter Putz, einzelne Fenster, Ecke zur Merowingerstraße, 5 Geschosse | gesehen (Foto, 2022), Bild 10 |
| 28 | Chlodwigplatz 5 | Mr. Sha (Schawarma) | doener | Schawarma Drehmoment | gesichert | Nachkrieg, hellgrauer glatter Putz, einzelne Fenster, Ecke zur Merowingerstraße, 5 Geschosse | gesehen (Foto, 2022), Bild 10 |
| 29 | Chlodwigplatz 5 | Südstadt-Hähnchen | imbiss | Hähnchenbude Knusperflügel | gesichert | Nachkrieg, hellgrauer glatter Putz, einzelne Fenster, Ecke zur Merowingerstraße, 5 Geschosse | gesehen (Foto, 2022), Bild 10 |
| 30 | Merowingerstr. 3 | Mersin Tantuni | doener | Tantuni Pfannenrührer | gut | weinroter Putz, Sockel aus rotem Granit, runde Haustür, 5 Geschosse | gesehen (Foto, 2022), Bild 11 |
| 31 | Karolingerring 1 | BackWerk | baeckerei | Backstube Krümelmacher | gesichert | Nachkrieg, heller Putz mit senkrechten Lisenen, fensterlose graue Giebelwand, brauner Granit im Erdgeschoss, 6 Geschosse | gesehen (Foto, 2022), Bild 11 |
| 32 | Karolingerring 2 | Coffee Fellows | cafe | Kaffeehaus Fensterplatz | gesichert | Gründerzeit, cremeweißer Stuck, Rundbogenfenster im 1. Obergeschoss, Mansarddach mit geschweiftem Ziergiebel, abgeschrägte Ecke, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 33 | Chlodwigplatz 7 | Subway | imbiss | Sandwichtheke Langbrot | gesichert | Nachkrieg, weißes Raster mit rotbraunen Klinkerbrüstungen, vier Achsen, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 34 | Chlodwigplatz 7 | CHi.NOO's (7 oder 9) | nudel | Korea-Küche Gochujang | mittel | Nachkrieg, weißes Raster mit rotbraunen Klinkerbrüstungen, vier Achsen, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 35 | Chlodwigplatz 9 | Zentrum Kiosk / Kiosk Nr. 1 | kiosk | Kiosk Zum letzten Groschen | gesichert | Nachkrieg, heller Putz, schmale hohe Fenster mit Austritten, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 36 | Chlodwigplatz 9 | Döner Burger | doener | Dönerbude Nachtschwärmer | gut | Nachkrieg, heller Putz, schmale hohe Fenster mit Austritten, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 37 | Chlodwigplatz 11 | In Piazza | pizzeria | Trattoria Campanile | gut | Nachkrieg, brauner Klinker, 4 Geschosse | gesehen (Foto, 2022), Bild 6 |
| 38 | Chlodwigplatz 13 | Shisha-Lounge | shisha | Shisha-Bar Nebelschwaden | gesichert | Nachkrieg, beigerosa Putz, vier Achsen, gelbe Ladenzone, 4 Geschosse | gesehen (Foto, ohne Datum), Bild 3 |
| 39 | Chlodwigplatz 15 | My Közet | doener | Ocakbasi Kohlenglut | gesichert | schmales niedriges Haus, blaulila Putz, 3 Geschosse | gesehen (Foto, ohne Datum), Bild 3 |
| 40 | Chlodwigplatz 17 | Telekom Partner | handy | Telefonladen Klingelton | gut | heller, bläulicher Putz, am Tor, 4 Geschosse | gesehen (Foto, ohne Datum), Bild 3 |
| 41 | Chlodwigplatz 17 | TUI ReiseCenter | reisebuero | Reisebüro Fernweh | geraten | heller, bläulicher Putz, am Tor, 4 Geschosse | gesehen (Foto, ohne Datum), Bild 3 |
| 42 | Kartäuserwall 1 | Torburg | kneipe | Kneipe Zur Zugbrücke | gesichert | fliedergrauer Rauputz mit gelben Rahmen, Klinker im Erdgeschoss, 4 Geschosse | gesehen (Foto, 2022), Bild 14 |
| 43 | Chlodwigplatz 19 | Severinstorburg (Veranstaltungen) | kein Laden |  | gesichert | unbekannt | unbekannt |

Von Hand geprüfte Läden der Straßen (Reihenfolge = Lauf der Hausnummern je Seite):

- **Ubierring gerade:** 6 Thalia Mayersche (6–8) → Bücherhaus Lesebändchen (gesichert); 6 Teeladen → Teehaus Kandiszucker (gesichert); 18 Veedel Vital (Salate) → Salatbar Knackfrisch (gut); 22 Coellner Bar → Bar Eiswürfel (gut); 24 Eiscafé → Eiscafé Spaghettieis (gut).
- **Ubierring ungerade:** 13 Lichtung → Musikbar Halbschatten (gut); 15 Koreanischer Grill → Korea-Grill Tischfeuer (gut); 17 Apotheke → Apotheke Heilkraut (gut); 19 Ubier-Schänke → Schankwirtschaft Zum Zapfhahn (gesichert); 21 Waschsalon → Waschsalon Schleudergang (mittel).
- **Karolingerring gerade:** 4 Woolworth (4–8, seit Dez. 2024) → Kaufhaus Allesda (gesichert); 4 KiK → Billigmode Kleiderständer (gut); 14 Friseur → Friseur Lockenwickler (gut).
- **Karolingerring ungerade:** 3 Reparatur.land → Handyreparatur Displaybruch (gut); 5 Kindermode → Kindermode Strampelhose (gut); 7 Leihhaus → Pfandhaus Taschenuhr (gut); 9 Feinkost → Feinkost Marmeladenglas (gut); 11 Commerzbank → Kreditbank Goldwaage (gut); 19 Barbier → Barbier Rasierpinsel (gut); 21 Kaffeebar → Kaffeebar Stehlampe (gut); 23 Sushi → Sushi Bambusmatte (gut).
- **Kartäuserwall ungerade:** 3 Headlounge → Friseur Wirbelwind (gesichert); 7 Ecco (7–11) → Gasthaus Tellerrand (gesichert).
- **Merowingerstr. gerade:** 2 Zum Pitter → Kneipe Zum Sparkästchen (gesichert); 4 Sonnenstudio → Sonnenstudio Bräunungsgrad (gut); 6 green guerillas → Grüne Mode Brennnessel (gut); 10 Alpakawelt (auch: Goldkant Interior) → Strickwaren Alpenlama (mittel); 14 Griechischer Grill → Grill Ägäis (gut); 16 Augenoptiker → Augenoptik Sehprobe (gut); 20 Café mit Plattenladen → Plattencafé Rillentanz (gesichert); 42 Antiquariat Schatzkiste → Antiquariat Stockfleck (gesichert).
- **Merowingerstr. ungerade:** 5 Eier- und Käseladen → Käse & Eier Lochblick (gesichert); 7 Kleiderladen (Foto 2022) → Kleiderladen Zwirnrolle (mittel); 9 Schmelzpunkt → Eisladen Tautropfen (gesichert); 9 Friseur → Friseur Scheitelpunkt (gut); 9 Hörgeräte → Hörakustik Ohrmuschel (gut); 21 Post, Lotto, Zeitschriften → Post & Lotto Briefschlitz (gut); 23 Kaltpresse (Säfte) → Saftladen Fruchtpresse (gut); 25 Weinhandlung → Weinkontor Rebstock (gut); 29 Bánh-Mì-Imbiss, vorher Grill → Banh-Mi-Stube Knusperbaguette (mittel); 31 Caña Tapas → Tapasbar Mantilla (gut); 33 Café Armer Ritter → Café Eischnee (gesichert); 33 Hotel am Platz → Hotel Reisekoffer (gut); 33a PENNY → Discount Kleingeld (gut); 35 Kosmetik → Kosmetik Puderquaste (gut); 37 Hampelmann → Spielwaren Brummkreisel (gut); 37 3 CL → Delikatessen Kapernstrauch (gut); 39 Künstlerbedarf Traumfarben → Künstlerbedarf Farbtupfer (gut); 41 Kinder- und Damenmode → Kindermode Ringelsocke (gut); 43 Taqueria / Crêperie → Taqueria Maisfladen (gut); 65 KRAUTIs → Fußballkneipe Abseitsfalle (gesichert).
- **Bonner Str. gerade:** 4 Juwelier → Juwelier Ponte Vecchio (gut); 6 Café Qup / Il Barista → Caffè Al Banco (gut); 8 Umibar (Sushi) → Sushi-Bar Wasabi (gut); 10 Ais Eismanufaktur → Eismanufaktur Nordpol (gut); 12 Optiker → Optik Scharfblick (gut); 16 Optiker → Optik Lupenrein (gut); 18 Türkischer Grill → Grillstube Fladenbrot (gut); 26 TapaVinho → Tapasbar Korkenzieher (gut); 28 Apotheke → Apotheke Silberwaage (gut); 30 Asia-Imbiss → Asia-Imbiss Glasnudel (gut); 32 einBURGERung → Burgerladen Doppeldecker (gut); 34 485Grad → Pizza Steinofenhitze (gut); 38 Einbrand Rösterei → Kaffeerösterei Trommelröster (gesichert).
- **Bonner Str. ungerade:** 7 S.A.L.E. → Restposten-Mode Schnäppchenjagd (gesichert); 9 Cologne Comic House → Comicladen Sprechblase (gut); 11 Kiosk Chlodwigplatz (Pakete) → Büdchen Paketschnur (gesichert); 13 Einspänner (13, Overture: 19) → Kaffeebar Kutschbock (mittel); 15 Kinderwelt (15–17) → Kinderladen Purzelbaum (mittel); 19 Akémi (Sushi) → Sushi Reisblüte (gut); 21 Kurfürstenhof → Gaststätte Zum Zepter (gesichert).
- **Severinstr. gerade:** 2 Südländische Feinkost → Feinkost Olivenkorb (gut); 8 Kiosk → Kiosk Kurzstopp (geraten); 10 Casita Mexicana → Cantina Kaktusfeige (gut); 14 Sanitätshaus → Sanitätshaus Rückenwind (gut); 16 Reformhaus Bacher → Reformhaus Haferkorn (gut); 20 Natur-Metzgerei Hennes → Natur-Metzgerei Weideglück (gut); 22 Helenmode → Damenmode Knopfloch (gut); 28 Brauhaus Severin → Brauhaus Zum Fässchenwirt (gut); 28 LIM Falafel → Falafel Kichererbse (gut); 28 Pizzeria (2022; laut Orten inzwischen zu) → Pizzeria Schiefer Ofen (mittel); 34 Apollo-Optik → Optik Adlerauge (gut); 36 Juwelier → Juwelier Vierundzwanzig Karat (gut); 40 Van Dyck Espressobar → Espressobar Siebträger (gesichert); 44 Blumen Risse → Blumen Tausendschön (gut); 48 Ace & Tate → Brillen Nasenfahrrad (gut); 48a Schuh- und Modeladen → Schuhe & Mode Absatzwechsel (mittel); 50 Italienisches Café (Hausnummer aus dem Bild geschätzt) → Caffè Schiuma (mittel); 50 Damenmode → Damenmode Faltenwurf (gut); 52c Kiosk mit grüner Leuchtschrift (Hausnummer geschätzt) → Kiosk Nachtfalter (mittel); 52c Hayati → Levanteküche Granatapfel (gesichert); 54a Löwen Café → Café Mähnenpracht (gesichert); 62 Irish Pub → Irish Pub Kleeblatt (gut).
- **Severinstr. ungerade:** 3 Das Wurstamt (seit Mai 2026, vorher Tapas) → Wirtschaft Pellkopp (mittel); 5 Bäckerei Brochmann → Bäckerei Röggelche (gesichert); 7 EuroShop → Sonderposten Pfennigfuchser (gut); 9 Florist → Blumen Blütenstaub (geraten); 11 Wild und Geflügel → Wildhandlung Fasanenfeder (gut); 13 Metzgerei → Metzgerei Rollbraten (mittel); 19 Eismanufaktur und Eiscafé → Eismanufaktur Cremoso (gut); 21 Hutgeschäft Diefenthal → Hutmacherei Krempe (gut); 23 Aïe Fashion → Boutique Saumpfad (gut); 31 Parfümerie → Parfümerie Duftwolke (gut); 33 ALDI SÜD → Discount Sparbüchse (gut); 35 Alnatura → Bio-Markt Löwenzahn (gut); 41 La Esquina (Tapas) → Tapasbar Rinconcito (gut); 43 Uhren und Schmuck → Uhren & Schmuck Pendelschlag (gut); 45 Peperoni Pizza → Pizza Holzscheit (gut); 47 Keep Loving (47, andere Quelle: 50) → Fair-Mode Baumwollfeld (mittel); 49 Insel – Laden für Gutes (auch: Fahrradladen) → Laden Herzensding (mittel); 51 Zum alten Brauhaus → Brauhaus Zum Malzsack (gut); 53 Eisdiele → Eisdiele Waffelhorn (gut); 57b Ramen Kagetsu → Ramentheke Schlürfgenuss (gesichert); 59 Katzentempel → Katzencafé Schnurrhaar (gut); 61 Eis Ecke → Eisdiele Kugelrund (gut); 81 Odeon → Filmtheater Flimmerkiste (mittel).
<!-- /TABELLE -->

Alles Weitere in `laeden-soll.json` kommt nach fester Regel aus Overture (`pick`: beste Belege zuerst, höchstens zwei je Haus; nur alte
Foursquare-Einträge und Handelsdaten mit Vertrauen 0,5 fallen weg). Echte Namen stehen dort nicht, nur die Kennung des Ortes.

## Häuser: was belegt ist

Von den Fotos (Farben und Geschosse je Haus stehen in `laeden-soll.json`, Feld `fassade`):

- **Westseite des Platzes:** Nr. 11 braun, Nr. 13 beigerosa mit gelber Ladenzone, Nr. 15 schmal und blaulila, Nr. 17 bläulich-weiß;
  **Ostseite:** Nr. 18 blassgelb, Nr. 20–22 zweigeschossig mit Klinkerpfeilern, Nr. 24 braun, Nr. 26 weiß, Nr. 28 orangefarbener Backstein.
- **Bonner Str. 2** hat den kantigen Erker, **Merowingerstr. 3** ist weinrot, **5 und 7** cremeweiß mit ovalen Fenstern, **Karolingerring 3** hat dunkelrote Brüstungen.
- **Severinstr. 2:** Eckhaus hinter dem Tor mit langer lachsroter Markise über Eck und Obst in grünen Kisten.

Aus Verzeichnissen:

- Die Werbesatzung der Stadt (2024) beschreibt den Platz als **vier- bis sechsgeschossig**, geprägt von **Nachkriegs- und Gründerzeitbauten**.
- **Gründerzeit:** Nr. 1, 3, 4, 6 mit Ubierring 2 und 5 (Denkmal-Ensemble). Welche Farbe oder ob Backstein: unbekannt.
- **Nr. 28**: Backstein, neugotisch, 1885/86, drei Geschosse. **Severinstr. 1**: Backstein mit Stuck, 1895, vier Geschosse, Dachgiebel; zusammen
  mit Nr. 28 als Antwort auf das Tor gebaut.
- **Severinstr. 3 bis 57, ungerade Seite**: viele schmale Drei-Fenster-Häuser um 1890, Nr. 23 und 47 mit Backstein.
- **Bonner Str. 42**: gelber Backstein. **Merowingerstr. 8**: Backstein mit Stuck, 16 bis 26 Gründerzeit.

## Draußen

- Das Café an Nr. 4 wirbt mit der **größten Außenterrasse der Südstadt** (Verzeichnis). Außenplätze sind auch für die Bäckerei Nr. 12 und das Gasthaus
  Bonner Str. 21 erwähnt. Alle anderen Tischzahlen sind geraten.
- **Wochenmarkt** auf dem Platz dienstags und freitags (Stadtportal; Uhrzeiten unbekannt). Im Dezember Weihnachtsmarkt am Tor.

## Was noch unsicher ist

- Severinstr. 50 und 52: Hausnummern von Café und Kiosk auf dem letzten Foto geschätzt. Nr. 28 (Pizzeria) gilt in den Daten als dauerhaft geschlossen,
  Nr. 47 (Rollgitter) heute als offener Modeladen.
- Blumenladen am Platz Nr. 5: nur auf dem Foto, nicht mehr in den Daten („mittel“).
- Schilder und Markisen abseits des Platzes und der Severinstraße: kein Foto, geraten.

## Einbau (Teil 2, erledigt am 21.12.2026)

Die Soll-Liste steht in der Stadt: 379 Läden an Straßenfronten, 352 davon im Haus und an der Straße ihrer Adresse, die übrigen an der nächsten Front daneben. 35 Einträge
haben keine Front (fast alle außerhalb der Karte). Wie das geht (`shop_walls.py`, `build_shops.py`, `shop_city.py`), steht in `godot/docs/laeden.md`; die Tabelle mit Adresse,
echtem Ort und erfundenem Namen in `laeden-chlodwigplatz.md`. `check_shops.gd` prüft Reihenfolge am Platz, Überlappungen und Hofwände. Marktstände (dienstags und
freitags) fehlen noch.
