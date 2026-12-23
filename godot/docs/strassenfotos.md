# Häuser und Straßen nach Fotos und amtlichen Daten (Auftrag 66)

Wunsch des Spielers: Jeder Bereich der Karte soll nach der Wirklichkeit gebaut werden, nicht nach erfundenen Regeln. Google Street View und
Google Maps benutzen wir nicht: Ihre Bedingungen verbieten, Inhalte auszulesen und daraus nachzubauen. Stattdessen freie Quellen.

**Stand (23.12.2026): Probe** an der Merowingerstraße und der Bonner Straße (89 Häuser). Die ganze Karte folgt erst nach dem Ja des Spielers.

## Quellen

| Quelle | Was sie liefert | Lizenz | Zugang |
| --- | --- | --- | --- |
| Geobasis NRW, LoD2 (`ogc-api.nrw.de`) | Traufe, First und Dachflächen jedes Hauses, gemessen | Datenlizenz Deutschland Zero 2.0 | offen, ohne Schlüssel |
| Geobasis NRW, Gebäudereferenzen (`ogc-api.nrw.de`) | amtliche Hausnummern mit Lage | dl-de/zero-2-0 | offen |
| OpenStreetMap (`api.openstreetmap.org`) | Geschosse, Parken, Radwege, Beläge, Bäume, Bügel, Laternen | ODbL 1.0 | offen |
| Panoramax (`api.panoramax.xyz`) | Straßenfotos mit Ort, Blickrichtung, Datum | CC BY-SA 4.0 | offen; höchstens 1000 Fotos je Abfrage, darum kleinere Kacheln |
| Wikimedia Commons | Hausfotos mit Straße und Hausnummer im Namen | meist CC BY-SA 4.0 | offen, stark gedrosselt |

Nicht erreichbar waren am 23.12.2026: Luftbilder und Laserscan (`opengeodata.nrw.de`, `wms.nrw.de`: Verbindung bricht ab), das Geoportal der Stadt Köln
(ebenso) und KartaView (falsches Zertifikat; die Prüfung wird nicht umgangen). Mapillary braucht einen Schlüssel und ist nicht angebunden.

**Regeln:** Fotos nur ansehen und vermessen, nie als Textur, nie ins Repo. Keine Gesichter, Kennzeichen, Klingelnamen. Läden, Namen, Logos und Werbung bleiben
erfunden, auch wenn sie auf dem Foto stehen. Quellen stehen in `scripts/credits.gd` und `assets/LIZENZ.md`.

## Ablauf

```
python3 tools/photo_index.py         Schritt 1: Wo gibt es Fotos? → tools/kiez/<name>-fotos.json, docs/fotos-<name>.md, docs/bilder/fotos-<name>.png
                                     tools/kiez/<name>-gesehen.json: von Hand nach dem Ansehen eintragen (eine Zeile je Haus)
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
| `gesehen` | jemand hat es auf einem Foto gesehen: `farbe`, `material` (klinker, stuck, putz), `achsen`, `fenster`, `sturz`, `rahmung`, `schmuck`, `gurt`, `unten`, `gaube`, `dachfarbe`, `erker`, `balkon` |
| `kartiert` | aus OpenStreetMap: `geschosse` |
| `geschätzt` | `geschosse` aus der Traufhöhe und der Geschosshöhe bekannter Häuser derselben Straße |

Was fehlt, steht nicht da; dort würfelt weiter `facade_plan.py`. Sieht man ein Haus auf einem Foto (`material` ist gesetzt), gilt auch: Was nicht genannt ist (Erker,
Balkon), gibt es nicht. Widerspricht ein Foto der Messung, gewinnt das Foto (Merowingerstraße 48: LoD2 kennt dort nur einen flachen Kasten, das Foto zeigt eine Mansarde).

**Felder zum Eintragen** (`suedstadt-gesehen.json`): `farbe`, `schmuck`, `sockel`, `dachfarbe` als `#rrggbb` ohne Licht und Schatten; `fenster` oberlicht, zwei, ungleich, eine, sprossen;
`sturz` gerade, bogen, rund; `rahmen` weiss, gruen, braun, grau, rot, anthrazit; `gurt` 0 bis 2; `unten` [Farbe Erdgeschoss, Zahl der so gestrichenen Geschosse, Farbe der oberen davon];
`gaube` rund, giebel, schlepp, keine; dazu immer `quelle` mit Urheber und Datum. Farben von Fotos dämpft `_calm` in `facade_plan.py`, weil Sonne und Farbstimmung sie im Spiel satter machen.

## Einbau

`house_known.apply` ersetzt die Pläne der bekannten Häuser, bevor sie entworfen werden: Traufe, Geschosse, First, Dachform und Farben. Das Satteldach liegt so weit hinter der Straßenfront, wie
gemessen, dahinter wird ein Anbau flach gedeckt. Eckhäuser bekommen eine Mansarde, damit keine Straßenseite einen Giebel zeigt. `STREETS` in `house_known.py` begrenzt den Umbau auf die Probe;
`None` heißt ganze Karte. Der alte Stand (`--fassaden=alt`, `buildings.glb`) bleibt unberührt, ebenso der Block des Startzuhauses, Kirchen und Kioske.

**Noch nicht umgesetzt:** Die Steckbriefe der Straßen (Parken, Radstreifen, Bügel, Bäume) liegen vor, aber `street_dress.py` liest sie noch nicht: Das ändert den Boden und die Möbel und
verlangt einen vollen Weltbau. Er lohnt sich einmal, zusammen mit der ganzen Karte.

## Geprüft und gemessen (23.12.2026)

| Rechenzeit je Bild ohne Grafikkarte (ms, `perf_stress.gd`, je zwei Läufe) | vorher Mittel / 95 % | nachher Mittel / 95 % |
| --- | --- | --- |
| ruhig | 11,3 und 13,2 / 15,2 und 19,0 | 10,8 und 10,0 / 15,1 und 14,3 |
| menge | 18,5 und 20,8 / 25,3 und 26,0 | 18,7 und 20,7 / 26,9 und 27,8 |
| fahrt | 12,6 und 12,6 / 18,8 und 19,2 | 11,9 und 11,7 / 18,2 und 18,3 |

Unterschiede liegen in der Schwankung. `census.gd` schätzt am Standort Merowingerstraße 0,84 Mio. Dreiecke (vorher 0,84) bei 942 Zeichenaufrufen (vorher 919), an der Bonner Straße 0,90 Mio. (vorher 0,81)
bei 864 (vorher 818): mehr Gauben und Rahmungen. Eine Bildrate hat niemand gemessen, gesehen sind nur Standbilder aus dem Software-Renderer.

**Bekannte Abweichungen der Probe:** Rote und rosa Putzhäuser wirken im Spiel kräftiger als auf dem Foto; Zwillingsfenster in nur einer Achse (Nr. 29, 48, 50) und Lisenen kennt der Baukasten nicht;
Bäume und Parkbuchten stehen noch nach den alten Regeln.
