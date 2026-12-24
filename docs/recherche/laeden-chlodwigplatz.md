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

Seit Auftrag 56 nach **Hausnummer**, nicht mehr nach der nächsten Tür: `laeden-suedstadt.md` erklärt die Soll-Liste, `godot/tools/shop_walls.py` legt jeden
Laden an die Straßenfront des Hauses, in dem sein Adresspunkt liegt. Hat das Haus dort keine Front, gilt die nächste daneben (höchstens 24 m,
in der Tabelle „Nachbarhaus“). An Hofwänden steht nichts. Praxen, Studios und Büros haben kein Schild.

## Tabelle: echter Ort → Art im Spiel → erfundener Name

<!-- TABELLE -->
Stand der Zuordnung (von `build_shops.py` geschrieben): 379 Läden an Straßenfronten, 351 davon im Haus und an der Straße ihrer Adresse, 12 an der nächsten Front daneben.

| Adresse | echter Ort | Art im Spiel | erfundener Name | betretbar | Tür zum Adresspunkt | Sicherheit |
| --- | --- | --- | --- | --- | --- | --- |
| Achterstr. 2 |  | Restaurant | Stube Hirsch | ja | 2 m | gut |
| Alteburger Str. 1 |  | Kneipe | Köbes-Stube Wippe | ja | 2 m | gut |
| Alteburger Str. 3 |  | Kosmetikstudio | Kosmetikstudio am Tor | ja | 4 m | gut |
| Alteburger Str. 3 |  | Pizzeria | Pizzeria Große | ja | 4 m | gut |
| Alteburger Str. 5 |  | Eisdiele | Eismanufaktur Eule | ja | 2 m | gut |
| Alteburger Str. 11 |  | Restaurant | Essen am Rhein | ja | 2 m | gut |
| Alteburger Str. 13 |  | Späti | Getränke unterm Torbogen | ja | 2 m | gut |
| Alteburger Str. 14 |  | Modegeschäft | Mode Blaue | ja | 2 m | gut |
| Alteburger Str. 15 |  | Pizzeria | Pizzeria Gemütliche | ja | 4 m | gut |
| Alteburger Str. 15 |  | Restaurant | Restaurant Schlüssel | ja | 3 m | gut |
| Alteburger Str. 16 |  | Bar | Weinstube Rheinblick | ja | 5 m | gut |
| Alteburger Str. 16 |  | Restaurant | Stube Schwaadlappe | ja | 2 m | gut |
| Alteburger Str. 18 |  | Restaurant | Stube Südwind | ja | 2 m | gut |
| Alteburger Str. 20 |  | Bar | Alte Bar | ja | 4 m | mittel |
| Alteburger Str. 22 |  | Kiosk | Kiosk Kastanienhof | ja | 3 m | gut |
| Alteburger Str. 28 |  | Café | Café Grüne | ja | 3 m | gut |
| Alteburger Str. 30 |  | Juwelier | Goldschmiede Sonnenseite | ja | 3 m | gut |
| Alteburger Str. 31 |  | Restaurant | Gasthaus Zum Fröhlichen Anker | ja | 2 m | gut |
| Alteburger Str. 32 |  | Modegeschäft | Boutique am Wall | ja | 3 m | gut |
| Alteburger Str. 35 |  | Restaurant | Tafelrunde Südwind | ja | 2 m | gut |
| Alteburger Str. 39 |  | Imbiss | Imbiss Veedel | ja | 3 m | gut |
| Alteburger Str. 39 |  | Juwelier | Goldschmiede Brücke | ja | 2 m | gut |
| Alteburger Str. 40 |  | Modegeschäft | Mode am Hafen | ja | 3 m | gut |
| Alteburger Str. 41 |  | Pizzeria | Pizzeria Alaaf Ulme | ja | 2 m | gut |
| Alteburger Str. 54 |  | Blumenladen | Blüte an der Ecke | ja | 3 m | gut |
| An der Eiche 5 |  | Restaurant | Restaurant Südwind | ja | 2 m | gut |
| Annostr. 1 |  | Kneipe | Em Höttche | ja | 3 m | gut |
| Annostr. 2 |  | Club | Tanzhaus Kastanie | ja | 2 m | gut |
| Annostr. 47 |  | Kino | Lichtspiele hinterm Dom | ja | 20 m (Nachbarhaus) | gut |
| Bonner Str. 1 | Mangal Döner | Döner-Imbiss | Döner Spießgeselle | ja | 1 m | gut |
| Bonner Str. 2 | Köttgen Hörakustik | Hörakustik | Hörakustik Lauschangriff | ja | 2 m | gesichert |
| Bonner Str. 2 | Nagelstudio | Nagelstudio | Nagelstudio Perlmutt | ja | 4 m | gut |
| Bonner Str. 3 | REWE City (3–5) | Supermarkt | Veedelsmarkt Korbvoll | ja | 1 m | gesichert |
| Bonner Str. 4 | Juwelier | Juwelier | Juwelier Ponte Vecchio | ja | 2 m | gut |
| Bonner Str. 6 | Café Qup / Il Barista | Café | Caffè Al Banco | ja | 2 m | gut |
| Bonner Str. 7 | S.A.L.E. | Modegeschäft | Restposten-Mode Schnäppchenjagd | ja | 1 m | gesichert |
| Bonner Str. 8 | Umibar (Sushi) | Nudelrestaurant | Sushi-Bar Wasabi | ja | 2 m | gut |
| Bonner Str. 9 | Cologne Comic House | Buchladen | Comicladen Sprechblase | ja | 1 m | gut |
| Bonner Str. 10 | Ais Eismanufaktur | Eisdiele | Eismanufaktur Nordpol | ja | 2 m | gut |
| Bonner Str. 11 | Kiosk Chlodwigplatz (Pakete) | Kiosk | Büdchen Paketschnur | ja | 1 m | gesichert |
| Bonner Str. 12 | Optiker | Optiker | Optik Scharfblick | ja | 2 m | gut |
| Bonner Str. 13 | Einspänner (13, Overture: 19) | Café | Kaffeebar Kutschbock | ja | 1 m | mittel |
| Bonner Str. 15 | Kinderwelt (15–17) | Spielwaren | Kinderladen Purzelbaum | ja | 1 m | mittel |
| Bonner Str. 16 | Optiker | Optiker | Optik Lupenrein | ja | 2 m | gut |
| Bonner Str. 18 | Türkischer Grill | Döner-Imbiss | Grillstube Fladenbrot | ja | 2 m | gut |
| Bonner Str. 19 | Akémi (Sushi) | Nudelrestaurant | Sushi Reisblüte | ja | 1 m | gut |
| Bonner Str. 21 | Kurfürstenhof | Kneipe | Gaststätte Zum Zepter | ja | 1 m | gesichert |
| Bonner Str. 26 | TapaVinho | Bar | Tapasbar Korkenzieher | ja | 2 m | gut |
| Bonner Str. 27 |  | Pizzeria | Pizza an der Mauer | ja | 2 m | gut |
| Bonner Str. 28 | Apotheke | Apotheke | Apotheke Silberwaage | ja | 2 m | gut |
| Bonner Str. 30 | Asia-Imbiss | Imbiss | Asia-Imbiss Glasnudel | ja | 3 m | gut |
| Bonner Str. 32 | einBURGERung | Imbiss | Burgerladen Doppeldecker | ja | 2 m | gut |
| Bonner Str. 33 |  | Friseur | Haarwerk am Kranen | ja | 11 m | gut |
| Bonner Str. 33 |  | Nudelrestaurant | Nudelhaus am Bayenturm | ja | 12 m | gut |
| Bonner Str. 34 | 485Grad | Pizzeria | Pizza Steinofenhitze | ja | 2 m | gut |
| Bonner Str. 35 |  | Friseur | Salon Sonnenseite | ja | 17 m (Nachbarhaus) | gut |
| Bonner Str. 38 | Einbrand Rösterei | Café | Kaffeerösterei Trommelröster | ja | 3 m | gesichert |
| Bonner Str. 40 |  | Eisdiele | Eis am Wall | ja | 6 m | gut |
| Bonner Str. 40 |  | Friseur | Friseur Stille | ja | 10 m | gut |
| Chlodwigplatz 1 | o2 Shop (1–3) | Handyladen | Mobilfunk Funkloch | ja | 4 m | gesichert |
| Chlodwigplatz 1 | Juwelier | Juwelier | Juwelier Goldtropfen | ja | 3 m | mittel |
| Chlodwigplatz 2 | LAP Coffee | Café | Kaffeeluke Kurzer Schwarzer | ja | 5 m | gesichert |
| Chlodwigplatz 2 | Tabakwaren/Kiosk | Kiosk | Tabakwaren Pfeifenkopp | ja | 4 m | mittel |
| Chlodwigplatz 2 | Montebello (Schild auf Foto 2022, Seite Bonner Straße) | Pizzeria | Trattoria Mezzaluna | ja | 6 m | mittel |
| Chlodwigplatz 3 | Schlüssel- und Schuhdienst | Schlüsseldienst | Schlüsseldienst Schlüsselbart | ja | 2 m | mittel |
| Chlodwigplatz 4 | Café Kult | Café | Café Plüschsofa | ja | 2 m | gesichert |
| Chlodwigplatz 5 | Blumenladen (Foto 2022, heute nicht mehr in den Daten) | Blumenladen | Blumen Pusteblume | ja | 6 m | mittel |
| Chlodwigplatz 5 | Mr. Sha (Schawarma) | Döner-Imbiss | Schawarma Drehmoment | ja | 8 m | gesichert |
| Chlodwigplatz 5 | Südstadt-Hähnchen | Imbiss | Hähnchenbude Knusperflügel | ja | 15 m | gesichert |
| Chlodwigplatz 5 | Peperino | Pizzeria | Ristorante Tramonto | ja | 2 m | gesichert |
| Chlodwigplatz 6 | Eppus Soup | Nudelrestaurant | Suppenküche Löffelglück | ja | 2 m | gesichert |
| Chlodwigplatz 7 | Subway | Imbiss | Sandwichtheke Langbrot | ja | 2 m | gesichert |
| Chlodwigplatz 7 | CHi.NOO's (7 oder 9) | Nudelrestaurant | Korea-Küche Gochujang | ja | 4 m | mittel |
| Chlodwigplatz 9 | Döner Burger | Döner-Imbiss | Dönerbude Nachtschwärmer | ja | 3 m | gut |
| Chlodwigplatz 9 | Zentrum Kiosk / Kiosk Nr. 1 | Kiosk | Kiosk Zum letzten Groschen | ja | 6 m | gesichert |
| Chlodwigplatz 11 | In Piazza | Pizzeria | Trattoria Campanile | ja | 2 m | gut |
| Chlodwigplatz 12 | Bäckerei Merzenich | Bäckerei | Bäckerei Ährenkranz | ja | 3 m | gesichert |
| Chlodwigplatz 13 | Shisha-Lounge | Shisha-Bar | Shisha-Bar Nebelschwaden | ja | 2 m | gesichert |
| Chlodwigplatz 14 | BackWerk | Bäckerei | Backstation Knusperkruste | ja | 2 m | mittel |
| Chlodwigplatz 15 | My Közet | Döner-Imbiss | Ocakbasi Kohlenglut | ja | 2 m | gesichert |
| Chlodwigplatz 16 | Lalem (Holzkohlegrill) | Döner-Imbiss | Grillhaus Glutnest | ja | 2 m | gesichert |
| Chlodwigplatz 17 | Telekom Partner | Handyladen | Telefonladen Klingelton | ja | 3 m | gut |
| Chlodwigplatz 17 | TUI ReiseCenter | Reisebüro | Reisebüro Fernweh | ja | 6 m | geraten |
| Chlodwigplatz 20 | dm (20–22) | Drogerie | Drogerie Seifenblase | ja | 5 m | gesichert |
| Chlodwigplatz 24 | Rieker-Store | Schuhgeschäft | Schuhhaus Sohlenglück | ja | 2 m | gut |
| Chlodwigplatz 26 | Tchibo | Café | Kaffeekontor Bohnenfass | ja | 2 m | gut |
| Chlodwigplatz 28 | Früh em Veedel | Kneipe | Brauhaus Zum Brennkessel | ja | 11 m | gesichert |
| Darmstädter Str. 1 |  | Café | Café am Tor | ja | 2 m | gut |
| Darmstädter Str. 2 |  | Restaurant | Gasthaus am Kranen | ja | 3 m | gut |
| Darmstädter Str. 2a |  | Bäckerei | Backstube Spatz | ja | 3 m | mittel |
| Darmstädter Str. 4 |  | Restaurant | Tafelrunde Anker | ja | 3 m | mittel |
| Darmstädter Str. 5 |  | Gemischtwaren | Wunderkiste am Tor | ja | 3 m | gut |
| Darmstädter Str. 6 |  | Kneipe | Zum Stillen Bär | ja | 3 m | gut |
| Darmstädter Str. 7 |  | Schlüsseldienst | Schlüsseldienst Hahn | ja | 2 m | gut |
| Darmstädter Str. 9 |  | Restaurant | Essen an der Ecke | ja | 2 m | gut |
| Darmstädter Str. 11 |  | Spielwaren | Spielwaren Bär | ja | 2 m | gut |
| Darmstädter Str. 19 |  | Café | Bohne an der Ecke | ja | 2 m | gut |
| Dreikönigenstr. 1 |  | Hotel | Herberge am Platz | ja | 2 m | gut |
| Dreikönigenstr. 2 |  | Bar | Cocktailstube Kastanienhof | ja | 2 m | gut |
| Dreikönigenstr. 23 |  | Café | Kaffeeklatsch Fischer | ja | 5 m | gut |
| Dreikönigenstr. 23 |  | Club | Club Wippe | ja | 15 m | gut |
| Dreikönigenstr. 54 |  | Restaurant | Tafelrunde Schaukel | ja | 2 m | gut |
| Elsaßstr. 3 |  | Restaurant | Essen am Eck | ja | 2 m | gut |
| Elsaßstr. 5 |  | Handyladen | Reparatur Nordlicht | ja | 2 m | gut |
| Elsaßstr. 6 |  | Restaurant | Tafelrunde Sonnenseite | ja | 1 m | gut |
| Elsaßstr. 15 |  | Friseur | Schnittstelle an der Brücke | ja | 2 m | gut |
| Elsaßstr. 30 |  | Restaurant | Gasthaus an der Linde | ja | 1 m | gut |
| Elsaßstr. 32 |  | Café | Tasse an der Bahn | ja | 3 m | gut |
| Elsaßstr. 32 |  | Restaurant | Küche am Eck | ja | 4 m | gut |
| Elsaßstr. 38 |  | Gemischtwaren | Wunderkiste am Stadtgarten | ja | 9 m (Nachbarhaus) | gut |
| Elsaßstr. 48 |  | Restaurant | Tafelrunde Kappes | ja | 4 m | gut |
| Elsaßstr. 52 |  | Feinkost | Feinkost Lustige | ja | 2 m | gut |
| Elsaßstr. 53 |  | Nudelrestaurant | Nudelküche Tonne | ja | 3 m | gut |
| Harry-Blum-Platz 2 |  | Bank | Kreditinstitut Kanne | ja | 18 m | gut |
| Harry-Blum-Platz 2 |  | Haushaltswaren | Haushaltswaren an der Bahn | ja | 14 m | gut |
| Hirschgäßchen 1 |  | Buchladen | Bücherstube an der Mauer | ja | 2 m | gut |
| Hirschgäßchen 2 |  | Modegeschäft | Mode am Eck | ja | 2 m | gut |
| Hirschgäßchen 2a |  | Juwelier | Juwelier an der Fähre | ja | 2 m | gut |
| Hirschgäßchen 4 |  | Blumenladen | Blumen Flotte | ja | 8 m | gut |
| Hirschgäßchen 4 |  | Modegeschäft | Kleiderschrank Nordlicht | ja | 2 m | gut |
| Im Ferkulum 4 |  | Bank | Kreditinstitut Klüngel | ja | 2 m | gut |
| Im Ferkulum 6 |  | Kosmetikstudio | Kosmetikstudio am Kranen | ja | 2 m | gut |
| Im Ferkulum 9 |  | Club | Bühne am Turm | ja | 1 m | gut |
| Im Ferkulum 10 |  | Bar | Weinstube Bär | ja | 3 m | gut |
| Im Ferkulum 18 |  | Restaurant | Essen am Markt | ja | 3 m | gut |
| Im Ferkulum 23 |  | Club | Bühne an der Rampe | ja | 2 m | gut |
| Im Ferkulum 26 |  | Friseur | Schnittstelle am Eck | ja | 2 m | gut |
| Im Ferkulum 30 |  | Bar | Bar Höttche | ja | 2 m | gut |
| Im Ferkulum 32 |  | Restaurant | Gasthaus Zur Dunkelen Wippe | ja | 2 m | gut |
| Im Ferkulum 37 |  | Friseur | Friseur Bunte | ja | 2 m | gut |
| Isabellenstr. 1 |  | Restaurant | Küche am Kranen | ja | 2 m | gut |
| Isabellenstr. 18a |  | Gemischtwaren | Allerlei Mauerblümchen | ja | 11 m (Nachbarhaus) | gut |
| Jakobstr. 22 |  | Pizzeria | Pizzeria Klüngel | ja | 2 m | gut |
| Jakobstr. 66 |  | Gemischtwaren | Krimskrams am Turm | ja | 2 m | gut |
| Karolingerring 1 | BackWerk | Bäckerei | Backstube Krümelmacher | ja | 2 m | gesichert |
| Karolingerring 2 | Coffee Fellows | Café | Kaffeehaus Fensterplatz | ja | 2 m | gesichert |
| Karolingerring 3 | Reparatur.land | Handyladen | Handyreparatur Displaybruch | ja | 2 m | gut |
| Karolingerring 4 | Woolworth (4–8, seit Dez. 2024) | Kaufhaus | Kaufhaus Allesda | ja | 4 m | gesichert |
| Karolingerring 4 | KiK | Modegeschäft | Billigmode Kleiderständer | ja | 10 m | gut |
| Karolingerring 5 | Kindermode | Modegeschäft | Kindermode Strampelhose | ja | 2 m | gut |
| Karolingerring 7 | Leihhaus | Pfandleihe | Pfandhaus Taschenuhr | ja | 2 m | gut |
| Karolingerring 9 | Feinkost | Feinkost | Feinkost Marmeladenglas | ja | 2 m | gut |
| Karolingerring 10 |  | Reisebüro | Reisebüro Dachs | ja | 2 m | mittel |
| Karolingerring 11 | Commerzbank | Bank | Kreditbank Goldwaage | ja | 2 m | gut |
| Karolingerring 14 | Friseur | Friseur | Friseur Lockenwickler | ja | 2 m | gut |
| Karolingerring 19 | Barbier | Friseur | Barbier Rasierpinsel | ja | 2 m | gut |
| Karolingerring 20 |  | Friseur | Kamm & Schere Eule | ja | 2 m | gut |
| Karolingerring 21 | Kaffeebar | Café | Kaffeebar Stehlampe | ja | 2 m | gut |
| Karolingerring 23 | Sushi | Nudelrestaurant | Sushi Bambusmatte | ja | 2 m | gut |
| Karolingerring 25 |  | Friseur | Friseur Lustige | ja | 2 m | gut |
| Karolingerring 29 |  | Bar | Bar an der Brücke | ja | 2 m | gut |
| Karolingerring 31 |  | Friseur | Salon Kranich | ja | 2 m | gut |
| Karolingerring 40 |  | Gemischtwaren | Allerlei Hirsch | ja | 2 m | gut |
| Karolingerring 40 |  | Restaurant | Gasthaus Zum Grünen Bär | ja | 2 m | gut |
| Kartäusergasse 30 |  | Kneipe | Stüffje an der Linde | ja | 2 m | gut |
| Kartäuserhof 2 |  | Café | Café Sonnige | ja | 2 m | gut |
| Kartäuserhof 11 |  | Gemischtwaren | Laden Südwind | ja | 2 m | gut |
| Kartäuserhof 13 |  | Friseur | Friseur Fröhliche | ja | 9 m (Nachbarhaus) | gut |
| Kartäuserhof 19 |  | Gemischtwaren | Allerlei Kastanienhof | ja | 2 m | gut |
| Kartäuserhof 27 |  | Bar | Tapas am Markt | ja | 2 m | gut |
| Kartäuserhof 29 |  | Gemischtwaren | Laden Glocke | ja | 2 m | gut |
| Kartäuserhof 50 |  | Gemischtwaren | Krimskrams an der Linde | ja | 2 m | gut |
| Kartäuserwall 1 | Torburg | Kneipe | Kneipe Zur Zugbrücke | ja | 2 m | gesichert |
| Kartäuserwall 3 | Headlounge | Friseur | Friseur Wirbelwind | ja | 3 m | gesichert |
| Kartäuserwall 7 | Ecco (7–11) | Restaurant | Gasthaus Tellerrand | ja | 6 m | gesichert |
| Kartäuserwall 12 |  | Restaurant | Küche am Markt | ja | 2 m | gut |
| Kartäuserwall 13 |  | Modegeschäft | Boutique an der Fähre | ja | 3 m | gut |
| Kartäuserwall 18 |  | Gemischtwaren | Allerlei Brücke | ja | 2 m | gut |
| Kartäuserwall 20 |  | Club | Club Blaue | ja | 7 m | gut |
| Kartäuserwall 22 |  | Foto und Druck | Foto Pfeife | ja | 7 m (Nachbarhaus) | mittel |
| Kartäuserwall 47 |  | Bar | Heiße Bar | ja | 2 m | gut |
| Kurfürstenstr. 1 |  | Restaurant | Essen am Zoll | ja | 1 m | gut |
| Kurfürstenstr. 2 |  | Gemischtwaren | Laden Rievkooche | ja | 1 m | gut |
| Kurfürstenstr. 2a |  | Café | Bohne am Kranen | ja | 2 m | gut |
| Kurfürstenstr. 3 |  | Juwelier | Schmuck Nordlicht | ja | 1 m | gut |
| Kurfürstenstr. 4 |  | Modegeschäft | Mode Treff | ja | 2 m | gut |
| Kurfürstenstr. 10 |  | Bank | Kreditinstitut Ulme | ja | 1 m | gut |
| Kurfürstenstr. 23a |  | Friseur | Haarwerk am Bayenturm | ja | 2 m | gut |
| Kurfürstenstr. 24 |  | Bar | Bar Fuhrmann | ja | 1 m | gut |
| Kurfürstenstr. 27 |  | Kneipe | Zapfhahn unterm Torbogen | ja | 2 m | gut |
| Kurfürstenstr. 29 |  | Pizzeria | Pizzeria Alaaf Tonne | ja | 1 m | gut |
| Lothringer Str. 1 |  | Restaurant | Stube Pooz | ja | 2 m | gut |
| Mainzer Str. 16 |  | Kneipe | Zapfhahn am Bayenturm | ja | 2 m | gut |
| Mainzer Str. 18 |  | Pizzeria | Steinofen am Bayenturm | ja | 2 m | gut |
| Mainzer Str. 26 |  | Haushaltswaren | Tisch & Tasse an der Linde | ja | 2 m | gut |
| Mainzer Str. 31 |  | Gemischtwaren | Allerlei Turmblick | ja | 3 m | gut |
| Maria-Hilf-Str. 4 |  | Modegeschäft | Mode Kastanienhof | ja | 2 m | gut |
| Martin-Luther-Platz 1 |  | Feinkost | Käsekeller Tonne | ja | 2 m | gut |
| Martin-Luther-Platz 7 |  | Café | Café Klüngel | ja | 2 m | gut |
| Martin-Luther-Platz 7 |  | Friseur | Schnittstelle an der Fähre | ja | 5 m | gut |
| Maternusstr. 18 |  | Restaurant | Tafelrunde Löwe | ja | 2 m | gut |
| Merowingerstr. 2 | Zum Pitter | Kneipe | Kneipe Zum Sparkästchen | ja | 2 m | gesichert |
| Merowingerstr. 3 | Mersin Tantuni | Döner-Imbiss | Tantuni Pfannenrührer | ja | 2 m | gut |
| Merowingerstr. 4 | Sonnenstudio | Sonnenstudio | Sonnenstudio Bräunungsgrad | ja | 3 m | gut |
| Merowingerstr. 5 | Eier- und Käseladen | Feinkost | Käse & Eier Lochblick | ja | 2 m | gesichert |
| Merowingerstr. 6 | green guerillas | Modegeschäft | Grüne Mode Brennnessel | ja | 2 m | gut |
| Merowingerstr. 7 | Kleiderladen (Foto 2022) | Modegeschäft | Kleiderladen Zwirnrolle | ja | 2 m | mittel |
| Merowingerstr. 9 | Schmelzpunkt | Eisdiele | Eisladen Tautropfen | ja | 7 m | gesichert |
| Merowingerstr. 9 | Friseur | Friseur | Friseur Scheitelpunkt | ja | 2 m | gut |
| Merowingerstr. 9 | Hörgeräte | Hörakustik | Hörakustik Ohrmuschel | ja | 6 m | gut |
| Merowingerstr. 10 | Alpakawelt (auch: Goldkant Interior) | Modegeschäft | Strickwaren Alpenlama | ja | 2 m | mittel |
| Merowingerstr. 12 |  | Friseur | Schnittstelle hinterm Dom | ja | 2 m | gut |
| Merowingerstr. 14 | Griechischer Grill | Imbiss | Grill Ägäis | ja | 2 m | gut |
| Merowingerstr. 16 | Augenoptiker | Optiker | Augenoptik Sehprobe | ja | 2 m | gut |
| Merowingerstr. 20 | Café mit Plattenladen | Café | Plattencafé Rillentanz | ja | 3 m | gesichert |
| Merowingerstr. 21 | Post, Lotto, Zeitschriften | Postfiliale | Post & Lotto Briefschlitz | ja | 2 m | gut |
| Merowingerstr. 23 | Kaltpresse (Säfte) | Imbiss | Saftladen Fruchtpresse | ja | 2 m | gut |
| Merowingerstr. 25 | Weinhandlung | Weinhandlung | Weinkontor Rebstock | ja | 2 m | gut |
| Merowingerstr. 26 |  | Schuhgeschäft | Sohle am Zoll | ja | 2 m | gut |
| Merowingerstr. 27 |  | Reisebüro | Reisebüro Kastanienhof | ja | 3 m | gut |
| Merowingerstr. 29 | Bánh-Mì-Imbiss, vorher Grill | Imbiss | Banh-Mi-Stube Knusperbaguette | ja | 2 m | mittel |
| Merowingerstr. 31 | Caña Tapas | Bar | Tapasbar Mantilla | ja | 2 m | gut |
| Merowingerstr. 33 | Café Armer Ritter | Café | Café Eischnee | ja | 4 m | gesichert |
| Merowingerstr. 33 | Hotel am Platz | Hotel | Hotel Reisekoffer | ja | 7 m | gut |
| Merowingerstr. 33a | PENNY | Supermarkt | Discount Kleingeld | ja | 3 m | gut |
| Merowingerstr. 34 |  | Pizzeria | Pizzeria Kappes | ja | 6 m | gut |
| Merowingerstr. 34 |  | Reisebüro | Fernweh Bär | ja | 2 m | gut |
| Merowingerstr. 35 | Kosmetik | Kosmetikstudio | Kosmetik Puderquaste | ja | 4 m | gut |
| Merowingerstr. 37 | 3 CL | Feinkost | Delikatessen Kapernstrauch | ja | 8 m | gut |
| Merowingerstr. 37 | Hampelmann | Spielwaren | Spielwaren Brummkreisel | ja | 4 m | gut |
| Merowingerstr. 39 | Künstlerbedarf Traumfarben | Gemischtwaren | Künstlerbedarf Farbtupfer | ja | 4 m | gut |
| Merowingerstr. 41 | Kinder- und Damenmode | Modegeschäft | Kindermode Ringelsocke | ja | 4 m | gut |
| Merowingerstr. 42 | Antiquariat Schatzkiste | Buchladen | Antiquariat Stockfleck | ja | 2 m | gesichert |
| Merowingerstr. 43 | Taqueria / Crêperie | Restaurant | Taqueria Maisfladen | ja | 3 m | gut |
| Merowingerstr. 48 |  | Modegeschäft | Mode Bunte | ja | 1 m | gut |
| Merowingerstr. 50 |  | Modegeschäft | Kleiderschrank Kastanienhof | ja | 2 m | gut |
| Merowingerstr. 50a |  | Haushaltswaren | Haushaltswaren Kanne | ja | 2 m | gut |
| Merowingerstr. 50a |  | Modegeschäft | Boutique am Kreisel | ja | 2 m | gut |
| Merowingerstr. 55 |  | Schuhgeschäft | Sohle am Tor | ja | 2 m | gut |
| Merowingerstr. 60 |  | Bäckerei | Bäckerei Jeckeneck | ja | 2 m | gut |
| Merowingerstr. 65 | KRAUTIs | Kneipe | Fußballkneipe Abseitsfalle | ja | 2 m | gesichert |
| Merowingerstr. 67 |  | Bar | Bar unterm Torbogen | ja | 2 m | gut |
| Merowingerstr. 71 |  | Gemischtwaren | Wunderkiste am Wall | ja | 6 m (Nachbarhaus) | gut |
| Metzer Str. 19 |  | Kosmetikstudio | Kosmetik Lindenhof | ja | 2 m | gut |
| Metzer Str. 24 |  | Reisebüro | Reisebüro Rheinblick | ja | 2 m | gut |
| Metzer Str. 25 |  | Kneipe | Kneipe Krone | ja | 2 m | gut |
| Metzer Str. 30 |  | Gemischtwaren | Geschenke Kappes | ja | 2 m | gut |
| Metzer Str. 39 |  | Café | Café Gemütliche | ja | 4 m | gut |
| Metzer Str. 39 |  | Friseur | Friseur Hirsch | ja | 4 m | gut |
| Ohmstr. 8 |  | Kneipe | Zum Dunkelen Hahn | ja | 16 m (Nachbarhaus) | gut |
| Rolandstr. 72 |  | Juwelier | Juwelier am Stadtgarten | ja | 2 m | gut |
| Rolandstr. 96 |  | Kneipe | Kneipe Glocke | ja | 2 m | gut |
| Rolandstr. 97 |  | Gemischtwaren | Geschenke Stern | ja | 2 m | gut |
| Sachsenring 1 |  | Apotheke | Apotheke Südwind | ja | 2 m | gut |
| Sachsenring 2 |  | Club | Bühne am Brunnen | ja | 2 m | gut |
| Sachsenring 3 |  | Club | Tanzhaus Lindenhof | ja | 2 m | gut |
| Sachsenring 3 |  | Nudelrestaurant | Heiße Nudel | ja | 2 m | gut |
| Sachsenring 22 |  | Handyladen | Telefon Fuhrmann | ja | 2 m | gut |
| Sachsenring 33 |  | Gemischtwaren | Geschenke Turmblick | ja | 2 m | gut |
| Sachsenring 37 |  | Foto und Druck | Foto Kanne | ja | 4 m | gut |
| Sachsenring 38 |  | Späti | Flaschenkeller am Brunnen | ja | 2 m | gut |
| Sachsenring 40 |  | Haushaltswaren | Schöne Dinge an der Bahn | ja | 2 m | gut |
| Sachsenring 45 |  | Club | Club Mauerblümchen | ja | 2 m | gut |
| Sachsenring 59 |  | Sanitätshaus | Sanitätshaus Pooz | ja | 2 m | gut |
| Severinskirchplatz 2 |  | Supermarkt | Tante-Emma an der Fähre | ja | 3 m | gut |
| Severinskirchplatz 6 |  | Feinkost | Feinkost Große | ja | 2 m | gut |
| Severinskirchplatz 10 |  | Juwelier | Goldschmiede Krone | ja | 2 m | gut |
| Severinskirchplatz 12 |  | Blumenladen | Blüte an der Brücke | ja | 2 m | gut |
| Severinskirchplatz 12 |  | Fahrradladen | Speiche Rheinblick | ja | 2 m | gut |
| Severinsmühlengasse 1 |  | Club | Club Schnelle | ja | 3 m | gut |
| Severinsmühlengasse 5 |  | Buchladen | Buchhandlung Bunte | ja | 2 m | gut |
| Severinstr. 2 | Südländische Feinkost | Feinkost | Feinkost Olivenkorb | ja | 14 m | gut |
| Severinstr. 3 | Das Wurstamt (seit Mai 2026, vorher Tapas) | Restaurant | Wirtschaft Pellkopp | ja | 2 m | mittel |
| Severinstr. 5 | Bäckerei Brochmann | Bäckerei | Bäckerei Röggelche | ja | 2 m | gesichert |
| Severinstr. 7 | EuroShop | Sonderposten | Sonderposten Pfennigfuchser | ja | 2 m | gut |
| Severinstr. 8 | Kiosk | Kiosk | Kiosk Kurzstopp | ja | 3 m | geraten |
| Severinstr. 9 | Florist | Blumenladen | Blumen Blütenstaub | ja | 2 m | geraten |
| Severinstr. 10 | Casita Mexicana | Restaurant | Cantina Kaktusfeige | ja | 2 m | gut |
| Severinstr. 11 | Wild und Geflügel | Metzgerei | Wildhandlung Fasanenfeder | ja | 2 m | gut |
| Severinstr. 13 | Metzgerei | Metzgerei | Metzgerei Rollbraten | ja | 2 m | mittel |
| Severinstr. 14 | Sanitätshaus | Sanitätshaus | Sanitätshaus Rückenwind | ja | 3 m | gut |
| Severinstr. 16 | Reformhaus Bacher | Reformhaus | Reformhaus Haferkorn | ja | 2 m | gut |
| Severinstr. 19 | Eismanufaktur und Eiscafé | Eisdiele | Eismanufaktur Cremoso | ja | 2 m | gut |
| Severinstr. 20 | Natur-Metzgerei Hennes | Metzgerei | Natur-Metzgerei Weideglück | ja | 2 m | gut |
| Severinstr. 21 | Hutgeschäft Diefenthal | Modegeschäft | Hutmacherei Krempe | ja | 2 m | gut |
| Severinstr. 22 | Helenmode | Modegeschäft | Damenmode Knopfloch | ja | 3 m | gut |
| Severinstr. 23 | Aïe Fashion | Modegeschäft | Boutique Saumpfad | ja | 2 m | gut |
| Severinstr. 28 | LIM Falafel | Döner-Imbiss | Falafel Kichererbse | ja | 4 m | gut |
| Severinstr. 28 | Brauhaus Severin | Kneipe | Brauhaus Zum Fässchenwirt | ja | 4 m | gut |
| Severinstr. 28 | Pizzeria (2022; laut Orten inzwischen zu) | Pizzeria | Pizzeria Schiefer Ofen | ja | 8 m | mittel |
| Severinstr. 29 |  | Reisebüro | Fernweh Turmblick | ja | 2 m | gut |
| Severinstr. 31 | Parfümerie | Drogerie | Parfümerie Duftwolke | ja | 2 m | gut |
| Severinstr. 33 | ALDI SÜD | Supermarkt | Discount Sparbüchse | ja | 4 m | gut |
| Severinstr. 34 | Apollo-Optik | Optiker | Optik Adlerauge | ja | 2 m | gut |
| Severinstr. 35 | Alnatura | Supermarkt | Bio-Markt Löwenzahn | ja | 2 m | gut |
| Severinstr. 36 | Juwelier | Juwelier | Juwelier Vierundzwanzig Karat | ja | 2 m | gut |
| Severinstr. 39 |  | Foto und Druck | Foto Morgenrot | ja | 3 m | gut |
| Severinstr. 40 | Van Dyck Espressobar | Café | Espressobar Siebträger | ja | 2 m | gesichert |
| Severinstr. 41 | La Esquina (Tapas) | Bar | Tapasbar Rinconcito | ja | 2 m | gut |
| Severinstr. 43 | Uhren und Schmuck | Juwelier | Uhren & Schmuck Pendelschlag | ja | 2 m | gut |
| Severinstr. 44 | Blumen Risse | Blumenladen | Blumen Tausendschön | ja | 2 m | gut |
| Severinstr. 45 | Peperoni Pizza | Pizzeria | Pizza Holzscheit | ja | 2 m | gut |
| Severinstr. 46 |  | Drogerie | Drogerie Kastanienhof | ja | 2 m | gut |
| Severinstr. 47 | Keep Loving (47, andere Quelle: 50) | Modegeschäft | Fair-Mode Baumwollfeld | ja | 3 m | mittel |
| Severinstr. 48 | Ace & Tate | Optiker | Brillen Nasenfahrrad | ja | 2 m | gut |
| Severinstr. 48a | Schuh- und Modeladen | Modegeschäft | Schuhe & Mode Absatzwechsel | ja | 6 m | mittel |
| Severinstr. 49 | Insel – Laden für Gutes (auch: Fahrradladen) | Gemischtwaren | Laden Herzensding | ja | 2 m | mittel |
| Severinstr. 50 | Italienisches Café (Hausnummer aus dem Bild geschätzt) | Café | Caffè Schiuma | ja | 8 m | mittel |
| Severinstr. 50 | Damenmode | Modegeschäft | Damenmode Faltenwurf | ja | 2 m | gut |
| Severinstr. 51 | Zum alten Brauhaus | Kneipe | Brauhaus Zum Malzsack | ja | 3 m | gut |
| Severinstr. 52c | Kiosk mit grüner Leuchtschrift (Hausnummer geschätzt) | Kiosk | Kiosk Nachtfalter | ja | 4 m | mittel |
| Severinstr. 52c | Hayati | Restaurant | Levanteküche Granatapfel | ja | 2 m | gesichert |
| Severinstr. 53 | Eisdiele | Eisdiele | Eisdiele Waffelhorn | ja | 5 m | gut |
| Severinstr. 54a | Löwen Café | Café | Café Mähnenpracht | ja | 3 m | gesichert |
| Severinstr. 57a |  | Modegeschäft | Mode Neue | ja | 2 m | gut |
| Severinstr. 57b | Ramen Kagetsu | Nudelrestaurant | Ramentheke Schlürfgenuss | ja | 2 m | gesichert |
| Severinstr. 58 |  | Friseur | Salon Höttche | ja | 2 m | gut |
| Severinstr. 59 | Katzentempel | Café | Katzencafé Schnurrhaar | ja | 2 m | gut |
| Severinstr. 61 | Eis Ecke | Eisdiele | Eisdiele Kugelrund | ja | 2 m | gut |
| Severinstr. 62 | Irish Pub | Kneipe | Irish Pub Kleeblatt | ja | 3 m | gut |
| Severinstr. 63 |  | Friseur | Schnittstelle am Hafen | ja | 2 m | gut |
| Severinstr. 63 |  | Schuhgeschäft | Schuhhaus am Brunnen | ja | 5 m | gut |
| Severinstr. 65 |  | Kosmetikstudio | Kosmetikstudio an der Fähre | ja | 2 m | gut |
| Severinstr. 66 |  | Handyladen | Reparatur Kastanienhof | ja | 5 m | gut |
| Severinstr. 66 |  | Kosmetikstudio | Kosmetik Tonne | ja | 5 m | gut |
| Severinstr. 68 |  | Imbiss | Schnellimbiss an der Bahn | ja | 2 m | gut |
| Severinstr. 74 |  | Waschsalon | Wäscherei Schaukel | ja | 2 m | gut |
| Severinstr. 76 |  | Buchladen | Bücherstube am Kranen | ja | 2 m | gut |
| Severinstr. 77 |  | Bar | Blaue Bar | ja | 2 m | gut |
| Severinstr. 78 |  | Nudelrestaurant | Schlürf-Stube Turmblick | ja | 3 m | gut |
| Severinstr. 78 |  | Restaurant | Essen am Hafen | ja | 3 m | gut |
| Severinstr. 81 | Odeon | Kino | Filmtheater Flimmerkiste | ja | 2 m | mittel |
| Severinstr. 82 |  | Friseur | Kamm & Schere Bär | ja | 2 m | gut |
| Severinstr. 83 |  | Supermarkt | Markt am Zoll | ja | 2 m | gut |
| Severinstr. 86 |  | Haushaltswaren | Haushaltswaren Stern | ja | 2 m | gut |
| Severinstr. 88 |  | Nagelstudio | Nagelstudio Brücke | ja | 17 m (Nachbarhaus) | gut |
| Severinstr. 89 |  | Café | Bohne am Zoll | ja | 2 m | gut |
| Severinstr. 93 |  | Supermarkt | Lebensmittel Kastanienhof | ja | 19 m (Nachbarhaus) | gut |
| Severinswall 3 |  | Bank | Stadtbank am Bayenturm | ja | 3 m | gut |
| Severinswall 15 |  | Modegeschäft | Mode Hahn | ja | 2 m | gut |
| Severinswall 22 |  | Pizzeria | Pizzeria Krone | ja | 2 m | gut |
| Severinswall 35 |  | Bar | Tapas am Stadtgarten | ja | 4 m | gut |
| Severinswall 39 |  | Friseur | Friseur Rote | ja | 13 m | gut |
| Severinswall 39 |  | Restaurant | Restaurant Pfeife | ja | 14 m | gut |
| Silvanstr. 1 |  | Restaurant | Tafelrunde Linde | ja | 2 m | gut |
| Silvanstr. 23 |  | Foto und Druck | Copyshop Fuhrmann | ja | 1 m | mittel |
| Teutoburger Str. 17 |  | Kneipe | Kneipe Kastanie | ja | 19 m (Nachbarhaus) | gut |
| Teutoburger Str. 19 |  | Modegeschäft | Mode Grüne | ja | 11 m | gut |
| Teutoburger Str. 27 |  | Gemischtwaren | Laden Brücke | ja | 3 m | gut |
| Teutoburger Str. 33 |  | Gemischtwaren | Wunderkiste am Markt | ja | 3 m | gut |
| Trajanstr. 15 |  | Supermarkt | Supermarkt an der Fähre | ja | 2 m | gut |
| Trajanstr. 33 |  | Café | Bohne am Rhein | ja | 2 m | gut |
| Ubierring 1 | Butlers | Haushaltswaren | Haushaltswaren Tafelfreude | ja | 2 m | gesichert |
| Ubierring 2 | Ubier Apotheke | Apotheke | Apotheke Mörserstößel | ja | 2 m | gut |
| Ubierring 2 | Strumpfhaus | Modegeschäft | Strumpfwaren Laufmasche | ja | 3 m | gut |
| Ubierring 3 | Sparkasse KölnBonn | Bank | Stadtbank am Kreisel | ja | 2 m | gesichert |
| Ubierring 4 | Photobox Digitaldruck | Foto und Druck | Druckladen Farbpatrone | ja | 2 m | gesichert |
| Ubierring 6 | Thalia Mayersche (6–8) | Buchladen | Bücherhaus Lesebändchen | ja | 2 m | gesichert |
| Ubierring 6 | Teeladen | Teeladen | Teehaus Kandiszucker | ja | 2 m | gesichert |
| Ubierring 11 |  | Handyladen | Reparatur Kanne | ja | 2 m | gut |
| Ubierring 13 | Lichtung | Club | Musikbar Halbschatten | ja | 3 m | gut |
| Ubierring 15 | Koreanischer Grill | Restaurant | Korea-Grill Tischfeuer | ja | 2 m | gut |
| Ubierring 17 | Apotheke | Apotheke | Apotheke Heilkraut | ja | 2 m | gut |
| Ubierring 18 | Veedel Vital (Salate) | Imbiss | Salatbar Knackfrisch | ja | 2 m | gut |
| Ubierring 19 | Ubier-Schänke | Kneipe | Schankwirtschaft Zum Zapfhahn | ja | 2 m | gesichert |
| Ubierring 21 | Waschsalon | Waschsalon | Waschsalon Schleudergang | ja | 2 m | mittel |
| Ubierring 22 | Coellner Bar | Bar | Bar Eiswürfel | ja | 2 m | gut |
| Ubierring 23 |  | Modegeschäft | Kleiderschrank Schwaadlappe | ja | 2 m | gut |
| Ubierring 24 | Eiscafé | Eisdiele | Eiscafé Spaghettieis | ja | 2 m | gut |
| Ubierring 27 |  | Nudelrestaurant | Nudelhaus Fünf Gewürze | ja | 2 m | gut |
| Ubierring 31 |  | Restaurant | Essen am Kranen | ja | 2 m | gut |
| Ubierring 33 |  | Café | Bohne unterm Torbogen | ja | 2 m | gut |
| Ubierring 35 |  | Restaurant | Stube Lotse | ja | 2 m | gut |
| Ubierring 37 |  | Späti | Flaschenkeller am Stadtgarten | ja | 2 m | gut |
| Ubierring 41 |  | Modegeschäft | Boutique an der Brücke | ja | 2 m | gut |
| Ubierring 42 |  | Buchladen | Bücherstube an der Bahn | ja | 7 m | gut |
| Ubierring 42 |  | Friseur | Haarwerk an der Rampe | ja | 2 m | gut |
| Ubierring 43 |  | Club | Club Turmblick | ja | 2 m | gut |
| Ubierring 53 |  | Reisebüro | Reisebüro Nordlicht | ja | 2 m | gut |
| Volksgartenstr. 6 |  | Blumenladen | Blumenstube am Kranen | ja | 2 m | gut |
| Volksgartenstr. 10 |  | Gemischtwaren | Allerlei Rievkooche | ja | 3 m | gut |
| Vondelstr. 4 |  | Club | Bühne an der Brücke | ja | 2 m | gut |
| Vondelstr. 35 |  | Modegeschäft | Mode an der Mauer | ja | 2 m | gut |
| Wormser Str. 24 |  | Bar | Tapas am Tor | ja | 2 m | gut |
| Zugasse 3 |  | Gemischtwaren | Krimskrams am Hafen | ja | 12 m (Nachbarhaus) | gut |
| Zugweg 1 |  | Bar | Tapas am Eck | ja | 2 m | gut |
| Zugweg 2 |  | Café | Café Krone | ja | 2 m | gut |
| Zugweg 3 |  | Restaurant | Gasthaus am Turm | ja | 2 m | gut |
| Zugweg 8 |  | Kiosk | Trinkhalle an der Linde | ja | 2 m | gut |
<!-- /TABELLE -->
