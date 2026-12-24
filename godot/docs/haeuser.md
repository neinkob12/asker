# Neue Häuser (Auftrag 61)

Häuser mit eigener Höhe, Fenstern mit echter Tiefe, Rahmungen, Gesimsen, Erkern, Balkonen, Gauben und Eingängen in Nischen. **Stand:
ganze Karte**, 2326 Häuser, seit dem Ja des Spielers am 22.12.2026 (vorher eine Probe mit 56 Häusern an Severin- und Elsaßstraße).

Umschalten: Pausenmenü „Neue Häuser“ oder `-- --fassaden=alt|neu` (Standard neu). Die alten Dateien (`buildings.glb`,
`facade_instances.bin`, `placement.json`) sind unverändert; an den neuen Häusern blendet das Spiel die alten Kacheln und Teile nur aus.

## Bauen

```
python3 godot/tools/build_facades.py            # die Probe; nach build_world.py (und build_shops.py), etwa 20 s
python3 godot/tools/build_facades.py --alles    # ganze Karte, etwa eine Minute
godot --headless --path godot --import
```

| Datei | Inhalt |
| --- | --- |
| `tools/facade_plan.py` | Hausplaner: Haustyp, Geschosshöhen, Fensterform, Farben, welche großen Formen. Fest aus der Lage gewürfelt; gleicht ein Haus dem Nachbarn (Form, Farbe oder Traufhöhe), wird neu gewürfelt |
| `tools/facade_kit.py` | Bauteile (rund 60 Netze, die meisten mit einfacher Fassung `_m`) |
| `tools/build_facades.py` | Setzt beides an die Häuser: Wände, Gesimse, Dächer, Erker, Zwerchhäuser; schreibt alle Dateien |
| `assets/world/houses_neu.glb`, `assets/world/fassade_kit.glb` | Haus-Kacheln (ersetzen gleichnamige aus `buildings.glb`) und Bauteile |
| `data/fassaden.bin`, `data/fassaden.json` | Wandtafel und Lage der Teile; Namen und die Nummern der alten Teile, die wegfallen |
| `data/occluders_neu.bin` | Verdeckungskörper mit den neuen Höhen |
| `scripts/fassaden.gd` | Laden, Zellen, Sichtweiten, Umschalten |
| `shaders/fassade.gdshader`, `shaders/fassade_teil.gdshader` | Wand mit Öffnungen, Bauteile |

## Fenster mit Tiefe

Die Wand bleibt eine glatte Fläche aus zwei Dreiecken. Der Shader verfolgt den Sehstrahl in die Öffnung: Er trifft die Laibung, den Rahmen
(13 bis 26 cm hinter der Wand), die Scheibe oder dahinter Gardine, Rollo, Lamellen, Pflanzen oder das Zimmer. Der Sonnenschatten in der
Öffnung und unter Bank und Verdachung ist gerechnet (`v_sonne`, `light()`), alles Vorstehende ist echte Form. Weit weg (ein Pixel über
2,5 cm) geht die Tiefe weich auf null, sonst flimmern die schmalen Laibungen.

Maße kommen aus der **Wandtafel**: 32 Zahlen je Wand als Textur (`Out.row` in Python, `t0` bis `t7` im Shader, gleiche Reihenfolge).
Rahmungen setzt `build_facades.py` mit denselben Zahlen; `tools/check_facades.gd` rechnet nach, dass beides zusammenpasst.

Die Nummer der Tafelzeile steht in UV2 als zwei kleine Zahlen (Rest und Vielfaches von 128): Godot rundet UV2 beim Import, eine Nummer
über etwa 10 000 träfe sonst die Nachbarwand.

Das Erdgeschoss behält sein altes Raster: Klingeln, Hausnummern, Kellerfenster und Ladenfronten aus `placement.json` sitzen danach.

**Zwei Wege verglichen** (`tools/bench_recess.gd`, dieselbe Wand mit 40 Fenstern bildfüllend, Software-Renderer, zweiter Durchgang):

| Weg | Zeichenzeit | Dreiecke | Speicher |
| --- | --- | --- | --- |
| Tiefe gerechnet (gewählt) | 141 ms | 2 | unter 1 KB |
| echte Öffnungen als Netz | 275 ms | 1954 | 229 KB |
| bisher, gemalte Fenster | 284 ms | 2 | unter 1 KB |

Die Zeiten sind ein Verhältnis auf dem Prozessor, keine Bildrate. Die Fassung mit echten Öffnungen benutzt für die Wand den bisherigen Shader;
ein Teil des Abstands kommt daher und nicht von den Öffnungen. Sicher ist der Unterschied bei Dreiecken und Speicher: Auf der ganzen Karte
wären echte Öffnungen mehrere Millionen Dreiecke.

## Löcher für Ladentür und Schaufenster (Vorbereitung für Auftrag 62)

Die Wände sind heute auch hinter den Ladenfronten geschlossen. Wer einen Raum wirklich hinter die Ladentür stellt, trägt das Loch in
`data/fassaden_loecher.json` ein (eine Liste, von Hand oder aus `build_shops.py` geschrieben; fehlt die Datei, bleibt alles zu) und baut neu:

```json
[{"von": [-34.1, 61.0], "bis": [-30.2, 62.3], "y0": 0.0, "y1": 3.1}]
```

`von` und `bis` sind Kartenkoordinaten in Metern (Ost, Nord; in Godot x und −z) auf der Hauswand, höchstens 40 cm davor oder dahinter; `y0`
und `y1` die Höhe. Mehrere Löcher je Wand gehen (Tür bis zum Boden, Schaufenster ab der Brüstung), das Muster der Wand läuft weiter durch.
Ein Loch darf über eine Naht in der Wand gehen (unter dem First). Gerechnet für alle 110 betretbaren Läden: Jede Tür trifft eine Wand der
neuen Häuser (mit `--alles`).
Gebaut wird das in `build_facades.py` (`HOLES`, `holes_of`, `wall_open`). Die Beispielzahlen sind ausgedacht.

Ein Loch in der Wand allein reicht nicht. Dazu gehören drei Stellen, die noch **nicht** umgebaut sind:

- **Kollision:** Häuser haben keine Wand-Kollision, sondern volle Körper aus den Grundrissen (`placement.json`, `footprints`; gebaut in
  `world_builder.gd`, `_add_building_solids`, 0 bis 14 m hoch). Der Raum muss dort aus dem Grundriss ausgespart werden (in `build_world.py`, wo
  `footprints` entsteht), darüber braucht es eine Decke.
- **Verdeckung:** Der Verdeckungskörper im Haus (`build_occluders.py`, `occluders.bin` und `occluders_neu.bin`) würde den Raum von außen
  wegblenden. Er muss hinter den Raum rücken.
- **Alter Stand:** `--fassaden=alt` und alle Häuser außerhalb der Probe stehen in `buildings.glb` aus `build_world.py`. Dort gibt es keine Löcher.

## Haustypen

Gründerzeit (Rahmungen mit gerader, Dreiecks- oder Bogenverdachung, Bossen, Konsolfries, Erker, Zwerchhaus), Nachkrieg (niedrige Geschosse,
Rollladenkästen, Loggien, Betonbalkone, Vordach), Backstein (Bögen und Stürze, Bänder), Naturstein, schlichter Altbau. Farben und Stile der
nach Fotos festgelegten Häuser (`tools/houses.py`) gelten weiter. Kirchen, das Haus der Wohnung und die Baulücke bleiben ausgenommen.

**Schräg gesehene Fenster (Auftrag 65):** In der Ferne liegt die Scheibe vorn in der Wand. An den schmalen Seiten eines Erkers spiegelte sie dann nur Himmel und sah
aus wie ein Spalt. Wo die Laibung die Scheibe ohnehin verdeckt, behält das Fenster deshalb auch fern seine Tiefe (`verdeckt` in `fassade.gdshader`, gilt für alle Wände).

Feste Regeln: Vorsprünge nur über den Ladenfronten (3,72 m); Erker und Balkone nur, wo keine Laterne, kein Baum und kein Haus im Weg ist;
auf Kopfhöhe steht nichts weiter als 36 cm vor.

## Leistung

Gemessen am 22.12.2026 ohne Grafikkarte (`tools/census.gd`, geschätzt für das, was im Blick liegt; Leute und Wagen schwanken je Lauf):

| Standort | Dreiecke im Blick alt / neu | Zeichenaufrufe alt / neu |
| --- | --- | --- |
| Severinstraße | 0,28 / 0,30 Mio. | 564 / 619 |
| Elsaßstraße | 0,36 / 0,43 Mio. | 821 / 850 |

Textur-Speicher unverändert 215 MB. Rechenzeit je Bild ohne Zeichnen (`tools/perf_stress.gd`): stehend 8,6 / 7,2 ms, Fahrt 7,6 / 7,6 ms, längstes
Bild 19,3 / 21,8 ms (Schwankung zwischen Läufen in dieser Größe). Eine echte Bildrate hat niemand gemessen.

**Ganze Karte** (2326 Häuser, 22.12.2026, mit den neuen 3D-Modellen aus Auftrag 59, `census` geschätzt ohne Verdeckung):

| Standort | Dreiecke im Blick alt / neu | Zeichenaufrufe alt / neu | Speicher alt / neu |
| --- | --- | --- | --- |
| Platz am Tor | 0,81 / 0,97 Mio. | 1390 / 1533 | 547 / 561 MB |
| Straße mit Läden | 0,94 / 1,11 Mio. | 1252 / 1368 | 565 / 579 MB |
| Haltestelle | 0,44 / 0,54 Mio. | 678 / 780 | 573 / 592 MB |
| Severinstraße | 0,38 / 0,55 Mio. | 551 / 718 | 587 / 609 MB |
| Elsaßstraße | 0,49 / 0,66 Mio. | 803 / 914 | 591 / 617 MB |

Laden 3,0 / 3,2 s; höchster Arbeitsspeicher nach einer Fahrt durch die ganze Karte 915 / 974 MB; Rechenzeit je Bild ohne Grafik (`perf_stress`, ein
Lauf je Fassung, beide gleichzeitig) im Stand 5,1 / 6,2 ms, auf der Fahrt 5,6 / 5,9 ms; frühere Läufe lagen im Stand andersherum (9,8 / 8,7 ms), der
Unterschied liegt also im Rauschen. `houses_neu.glb` ist 42 MB groß (`buildings.glb` 24 MB). Eine echte Bildrate ist nicht gemessen.

Sichtweiten (Meter): volle Teile bis 42, danach die einfache Fassung; Rohre und Kästen bis 62, Fensterrahmungen bis 85, Balkone, Gauben und
Schornsteine bis 130. Dahinter trägt der gemalte Rahmen im Shader das Bild. Kleinteile und ferne Rahmungen einer Zelle (32 m) sind zu je
einem Netz zusammengefasst. Grafikstufe niedrig: keine Zimmer hinter den Scheiben, keine Materialkarten.

## Prüfen

`tools/check_facades.gd` (Teile an der Wand, Rahmung um die Öffnung, Läden, Türen und Kopfhöhe frei, Abstand zu Laternen und Bäumen,
Umschalten). **`tools/check_placement.py` baut beim direkten Aufruf die ganze Welt neu und überschreibt die Karten-Dateien:** nie neben anderen
Prüfungen laufen lassen, am besten in einer Kopie. `check_world` prüft weiter den alten Stand: Er liegt unverändert daneben. Bilder: `tools/shot_grafik.gd` mit den Blicken `haus`,
`severinhoch`, `elsassprobe`, `elsasshaus`, `nah`, dazu `--fassaden=alt` für das Bild vorher.

## Echte Häuser statt gewürfelter (Auftrag 66)

An Merowingerstraße und Bonner Straße (Probe) ersetzt `tools/house_known.py` die gewürfelten Werte durch Steckbriefe: Traufe, First und Dachform sind gemessen,
Farben, Material, Fensterachsen und Schmuck auf freien Fotos gesehen. Quellen, Felder und Ablauf stehen in `strassenfotos.md`. Wer eine Regel in `facade_plan.py` ändert,
achtet darauf, dass `_apply_known` weiter danach läuft. Unter 20 % ihrer Höhe fallen Balkonkonsolen über Ladenschildern weg, statt hineinzuragen.
