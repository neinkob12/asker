# Häuser und Straßen nach Fotos und amtlichen Daten (Auftrag 66)

Wunsch des Spielers: Jeder Bereich der Karte soll nach der Wirklichkeit gebaut werden, nicht nach erfundenen Regeln. Google Street View und
Google Maps benutzen wir nicht: Ihre Bedingungen verbieten, Inhalte auszulesen und daraus nachzubauen. Stattdessen freie Quellen.

**Stand (24.12.2026): die ganze Karte.** Von 1448 Straßenfronten sind 1096 nach einem Foto gebaut, 326 haben ein geschätztes Aussehen nach den Nachbarn (kein freies Foto, **nicht echt**), bei 26 fehlt
eine Angabe. Höhe und Dachform sind bei fast allen Häusern gemessen, auch bei den 845 Häusern in den Höfen. Die Farbe von 2337 Dächern kommt aus dem Luftbild der Stadt.

## Quellen

| Quelle | Was sie liefert | Lizenz | Zugang |
| --- | --- | --- | --- |
| Geobasis NRW, LoD2 (`ogc-api.nrw.de`) | Traufe, First und Dachflächen jedes Hauses, gemessen | Datenlizenz Deutschland Zero 2.0 | offen, ohne Schlüssel |
| Geobasis NRW, Gebäudereferenzen (`ogc-api.nrw.de`) | amtliche Hausnummern mit Lage | dl-de/zero-2-0 | offen |
| OpenStreetMap (`api.openstreetmap.org`) | Geschosse, Parken, Radwege, Beläge, Bäume, Bügel, Laternen | ODbL 1.0 | offen |
| Panoramax (`api.panoramax.xyz`) | Straßenfotos mit Ort, Blickrichtung, Datum | CC BY-SA 4.0 | offen; höchstens 1000 Fotos je Abfrage, darum kleinere Kacheln |
| **Mapillary** (`graph.mapillary.com`) | 9.532 Straßenfotos auf unserer Karte, davon 2.813 als 360°-Bild (7680 × 3840, Mai bis September 2026), mit Lage und Drehung der Kamera | CC BY-SA 4.0 | kostenloser Schlüssel als Netzwerk-Geheimnis der Umgebung, nie im Chat oder Repo; Bilder kommen von `scontent-iad3-1.xx.fbcdn.net` |
| **Stadt Köln, True Orthophoto 2022** (`geoportal.stadt-koeln.de`, `luftbild_2022`) | Luftbild mit 7,5 cm je Bildpunkt, Häuser ohne Kippung: Farbe und Deckung der Dächer | Datenlizenz Deutschland Zero 2.0 | offen; bricht oft ab, dann genügt ein neuer Versuch |
| Listen der Baudenkmäler (Wikipedia) | Denkmal ja/nein, Baujahr | CC BY-SA 4.0 | offen |
| Wikimedia Commons | Hausfotos mit Straße und Hausnummer im Namen | meist CC BY-SA 4.0 | offen, stark gedrosselt |

Gesucht und nicht benutzbar (23.12.2026):

- **Kameraauto der Stadt Köln** (Cyclomedia): nur für die Verwaltung, keine freie Lizenz gefunden. **Cityscapes**: nur für Forschung. **Global Streetscapes**: besteht nur aus Mapillary und KartaView.
- **3D-Mesh NRW** (Luftbilder als texturiertes Modell, ganzes Land): von hier nicht erreichbar, Lizenz nicht geprüft. Ebenso der Laserscan (`opengeodata.nrw.de`, `wms.nrw.de`).
- **KartaView**: falsches Zertifikat, die Prüfung wird nicht umgangen. **Mapilio**: Schnittstelle meldet Fehler.

**Falle bei Panoramax:** Die Blickrichtung mancher Fahrten ist falsch (Serie vom 30.03.2025 am Ubierring und Karolingerring: überall 0 bis 20°, richtig sind etwa 74° und 122°). Welches Haus man sieht, deshalb an
lesbaren Hausnummern, an der Reihenfolge und an der Denkmalliste prüfen, nie nur aus der Richtung rechnen (Ubierring 19 bis 33 war so um ein Haus verrutscht; aufgefallen, weil 23 und 25 Denkmäler sind).

**Regeln:** Fotos nur ansehen und vermessen, nie als Textur, nie ins Repo. Keine Gesichter, Kennzeichen, Klingelnamen. Läden, Namen, Logos und Werbung bleiben
erfunden, auch wenn sie auf dem Foto stehen. Quellen stehen in `scripts/credits.gd` und `assets/LIZENZ.md`.

## Ablauf

```
python3 tools/photo_index.py         Schritt 1: Wo gibt es Fotos? → tools/kiez/<name>-fotos.json, docs/fotos-<name>.md, docs/bilder/fotos-<name>.png
                                     tools/kiez/<name>-gesehen.json: von Hand nach dem Ansehen eintragen (eine Zeile je Haus)
python3 tools/photo_fronts.py laden | lage | boegen     Hausfronten aus den 360°-Bildern gerade herausrechnen, beschriftet mit der amtlichen Adresse (zum Ablesen)
python3 tools/photo_fronts.py … --rest=1     dasselbe für Häuser, die noch fehlen: auch schräge, ferne und gewöhnliche Fotos, bis zu drei Ansichten
python3 tools/aerial.py laden | daecher --ordner=<Ordner außerhalb des Repos>     Dachfarben → tools/kiez/<name>-daecher.json
python3 tools/house_facts.py         Schritt 2: Steckbrief je Haus   → tools/kiez/<name>-haeuser.json
python3 tools/street_facts.py        Schritt 2: Steckbrief je Straße → tools/kiez/<name>-strassen.json
python3 tools/build_facades.py --alles        Schritt 3: baut die Häuser danach (tools/house_known.py), dann godot --import
```

Die Bestandsaufnahme läuft für jeden Ausschnitt von Köln: `photo_index.py --name=ehrenfeld --grad=West,Süd,Ost,Nord --stadtteile=Ehrenfeld`. Geladenes liegt in
`~/.cache/koeln-geo`, `--neu` übergeht es. Die Steckbriefe brauchen die Hausteile der Karte und laufen deshalb erst, wenn der Ausschnitt gebaut ist.

## Steckbrief eines Hauses

Jede Angabe steht als `[Wert, Sicherheit, Quelle]`:

| Sicherheit | Bedeutung |
| --- | --- |
| `gemessen` | aus LoD2 gerechnet: `traufe`, `first`, `dach` (flat, gabled, mansard, giebel), `neigung`, `staffel` |
| `gesehen` | jemand hat es auf einem Foto gesehen: `bau`, `farbe`, `material` (klinker, stuck, putz), `achsen`, `fenster`, `sturz`, `rahmung`, `schmuck`, `gurt`, `unten`, `gaube`, `dachfarbe`, `erker`, `balkon` |
| `kartiert` | aus OpenStreetMap: `geschosse` |
| `geschätzt` | `geschosse` aus der Traufhöhe und der Geschosshöhe bekannter Häuser derselben Straße |

Was fehlt, steht nicht da; dort würfelt weiter `facade_plan.py`. Sieht man ein Haus auf einem Foto (`material` ist gesetzt), gilt auch: Was nicht genannt ist (Erker,
Balkon), gibt es nicht. Widerspricht ein Foto der Messung, gewinnt das Foto (Merowingerstraße 48: LoD2 kennt dort nur einen flachen Kasten, das Foto zeigt eine Mansarde).

**Felder zum Eintragen** (`suedstadt-gesehen.json`): `farbe`, `schmuck`, `sockel`, `dachfarbe` als `#rrggbb` ohne Licht und Schatten; `fenster` oberlicht, zwei, ungleich, eine, sprossen, band (Fensterband, nur Nachkriegsbau);
`bau` altbau, schlicht, nachkrieg, klinker, naturstein (entscheidet den Haustyp; `material: klinker` gibt jedem davon eine Ziegelwand, ein Klinkerhaus mit geraden Stürzen, Gesimsen je Geschoss und `schmuck` wird
Gründerzeit mit Stuck auf Ziegel);
`sturz` gerade, bogen, rund; `rahmen` weiss, gruen, braun, grau, rot, anthrazit; `gurt` 0 bis 2; `unten` [Farbe Erdgeschoss, Zahl der so gestrichenen Geschosse, Farbe der oberen davon];
`gaube` rund, giebel, schlepp, keine; dazu immer `quelle` mit Urheber und Datum. Farben von Fotos dämpft `_calm` in `facade_plan.py`, weil Sonne und Farbstimmung sie im Spiel satter machen.

## Fronten aus 360°-Fotos (`tools/photo_fronts.py`)

Mapillary kennt Lage und Drehung jeder Aufnahme, LoD2 jede Hauswand: Damit rechnet das Werkzeug jede Front gerade heraus und beschriftet sie mit der amtlichen Adresse. Die Lage der Aufnahme ist bis etwa 5 m falsch;
sie wird verschoben, bis die Dachlinie am Himmel zu den amtlichen Dachhöhen passt (Aufnahmen einer Fahrt gemeinsam, Bäume zählen nicht). Danach sitzen viele Fronten auf unter einen Meter, einzelne liegen noch bis 5 m daneben.
Deshalb zeigen die Bögen die Nachbarhäuser mit Nummer und Traufhöhe: **Zuordnung an Hauskanten, Breite und Höhensprüngen prüfen, nicht der roten Linie glauben.**

Stand 24.12.2026: 1.002 Häuser auf 167 Bögen, davon 868 abgelesen, 134 weggelassen (verdeckt, eingerüstet, Zuordnung unklar). Insgesamt stehen 904 Adressen in `suedstadt-gesehen.json` (vorher 212). Gelesen haben zwei Helfer nach
Anleitung, stichprobenweise gegengeprüft (neun Bögen). Ein neuer Ausschnitt braucht nur eine andere Kartenfläche in `kiez_data.AREA` und die drei Schritte `laden`, `lage`, `boegen`.

## Häuser ohne Adresse und ohne Foto

- Ein Hausteil ohne eigene Hausnummer steht in der Handdatei unter `@x,y` (sein Punkt aus `suedstadt-haeuser.json`). Ist die Lage unsicher, endet die Quelle auf „, Lage unsicher“.
- Kein Foto: `guess_looks` (`house_facts.py`) übernimmt Bauzeit, Material, Farbe und Fenster **im Ganzen** von einem ähnlich hohen, gesehenen Haus bis 220 m entfernt, nie vom direkten Nachbarn (sonst
  stünde es doppelt da). Sicherheit `geschätzt`, Quelle `nachbarn`. Erker und Balkone würfelt dort weiter `facade_plan.py`. **Solche Häuser nie als „nach Foto“ ausgeben.**

## Dächer aus dem Luftbild (`tools/aerial.py`)

Das Skript misst je Haus die Farbe innerhalb des Umrisses, Schräge und flachen Anbau getrennt, und ordnet die Deckung zu (`ziegel`, `schiefer`, `metall`, `kies`, `dunkel`, `gruen`). Schatten rechnet es heraus,
Baumkronen über dem Dach lässt es weg. `house_known.roof_tone` macht daraus die Eigenfarbe. Die Kontrolle per Auge (Umrisse über dem Bild) passt; ganz verschattete Hofdächer bleiben grob.

**Geregelt statt gesehen** sind die Dinge auf dem Dach: Dachfenster, Lichtkuppeln, Ausstiege, Lüfter (nach Fläche gewürfelt) und Solarmodule auf rund 6 % der Dächer. Module erkennt die Farbe nicht sicher, Schiefer im
Schatten sieht genauso aus. `check_facades --alle` misst, ob jedes Teil auf der Dachfläche liegt.

## Einbau

`house_known.apply` ersetzt die Pläne der bekannten Häuser, bevor sie entworfen werden: Traufe, Geschosse, First, Dachform und Farben. Das Satteldach liegt so weit hinter der Straßenfront, wie
gemessen, dahinter wird ein Anbau flach gedeckt. Eckhäuser bekommen eine Mansarde, damit keine Straßenseite einen Giebel zeigt. `STREETS` in `house_known.py` kann den Umbau auf einzelne Straßen begrenzen;
`None` (Stand jetzt) heißt ganze Karte. Der alte Stand (`--fassaden=alt`, `buildings.glb`) bleibt unberührt, ebenso der Block des Startzuhauses, Kirchen und Kioske.

Zeigt ein Foto nur einen Teil eines Hauses, steht `teil: true` dabei: Dann gilt nur, was genannt ist, der Rest wird weiter gewürfelt. Ein Denkmal bis 1918 (oder ohne Jahr) wird immer als Altbau gebaut.

## Straßen

`street_known.py` liest `suedstadt-strassen.json` und sagt den Bau-Skripten, was kartiert ist. Nur wo nichts bekannt ist, gelten die Regeln aus `street_dress.py`:

- **Parken** (`build_world.py`, `build_lanes.py`): je Seite Bucht, Fahrbahn oder verboten. Eine kartierte Bucht, für die in unserem Straßenraum kein Platz ist, wird zum Parken auf der Fahrbahn (`_bay_fits`). Dadurch stehen
  975 statt 1125 Autos am Rand.
- **Dinge**: Laternen, Bügel, Bänke, Parkautomaten, Papierkörbe, Briefkästen und Litfaßsäulen stehen zuerst an ihrer kartierten Stelle (höchstens 4 m verschoben), danach füllen die Regeln Lücken.
- **Radstreifen** sind markiert, wo sie kartiert sind. Severinstraße und Chlodwigplatz (`KEEP`) bleiben, wie sie nach den Vorgaben des Spielers gebaut wurden.

Nach neuen Straßendaten muss die ganze Welt neu gebaut werden (mit `curbs.py` nach `build_world.py`), nach neuen Hausdaten genügen `house_facts.py`, `build_facades.py --alles`, `build_occluders.py` und `--import`.

## Geprüft und gemessen (23.12.2026)

Ganze Karte gegen den Stand der Probe, Rechenzeit je Bild ohne Grafikkarte (`perf_stress.gd`, Mittel aus drei abwechselnden Läufen): menge 19,1 ms vorher, 19,4 nachher; fahrt 13,2 vorher, 12,6 nachher. Kein Unterschied
außerhalb der Schwankung (einzelne Läufe 17,7 bis 21,5). `census.gd` schätzt an zehn Standorten 0,1 bis 1,3 Mio. Dreiecke im Bild (vorher 0,1 bis 1,2) und bis zu 200 Zeichenaufrufe mehr (Straße mit Läden 1691 statt 1495), am Platz 1748 statt 1623.
Eine Bildrate hat niemand gemessen.

**Probe:**

| Rechenzeit je Bild ohne Grafikkarte (ms, `perf_stress.gd`, je zwei Läufe) | vorher Mittel / 95 % | nachher Mittel / 95 % |
| --- | --- | --- |
| ruhig | 11,3 und 13,2 / 15,2 und 19,0 | 10,8 und 10,0 / 15,1 und 14,3 |
| menge | 18,5 und 20,8 / 25,3 und 26,0 | 18,7 und 20,7 / 26,9 und 27,8 |
| fahrt | 12,6 und 12,6 / 18,8 und 19,2 | 11,9 und 11,7 / 18,2 und 18,3 |

Unterschiede liegen in der Schwankung. `census.gd` schätzt am Standort Merowingerstraße 0,84 Mio. Dreiecke (vorher 0,84) bei 942 Zeichenaufrufen (vorher 919), an der Bonner Straße 0,90 Mio. (vorher 0,81)
bei 864 (vorher 818): mehr Gauben und Rahmungen. Eine Bildrate hat niemand gemessen, gesehen sind nur Standbilder aus dem Software-Renderer.

**Bekannte Abweichungen:** Farben sind nach Augenmaß von Fotos mit wechselndem Licht genommen. Der Baukasten kennt nicht: Zwillingsfenster in nur einer Achse, Lisenen, farbige Brüstungsbänder, Platten- und Fliesenfassaden,
Treppenhausachsen mit versetzten Fenstern, runde Erker, vorgestellte Stahlbalkone, Garagen und Durchfahrten, Staffelgeschosse mit Terrasse, geschweifte Giebel. Balkone, Erker und Gauben sitzen an gewürfelten Achsen.
Rund 530 Häuser an der Straße haben weiter erfundene Farben, vor allem hinter Bäumen und in Höfen. Unsicher zugeordnet: Vondelstraße 47, 47a, 49, Vorgebirgstraße 11, 12, 21, Volksgartenstraße 3, Ubierring 39, 41, 44, Zugweg 14,
Im Ferkulum 13 bis 60, Annostraße 19, 19a, 50.
