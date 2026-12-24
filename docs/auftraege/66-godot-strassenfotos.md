# Auftrag 66 – Godot: Häuser und Straßen nach Fotos

Wunsch des Spielers (23.12.2026): „guck mal, ob es Street View gibt oder irgendeine andere Plattform, wo wir wirklich Straßendaten von ganz Köln haben können, dass jeder Bereich, der von der
Karte gebaut wird, anhand von Street View und Google Maps und so gebaut wird.“ Google fällt wegen der Bedingungen weg; die freien Quellen, die Werkzeuge und die Regeln stehen in
`godot/docs/strassenfotos.md`.

| Schritt | Stand |
| --- | --- |
| 1 Bestandsaufnahme | fertig: `photo_index.py`, Karte und Tabelle `godot/docs/fotos-suedstadt.md`, läuft für jeden Ausschnitt. Für 387 von 1381 Straßenhäusern zeigt ein freies Foto die Front; Wikimedia drosselt, die Altstadt-Süd ist dort noch unvollständig |
| 2 Steckbriefe | Häuser: 1445 von 1463 Straßenhäusern mit gemessener Höhe und Dachform; nach Fotos eingetragen 212 Adressen, dazu Denkmäler und Baujahre aus den Wikipedia-Listen. Straßen: 72 aus OpenStreetMap |
| 3 Probe | Merowingerstraße und Bonner Straße, vom Spieler abgenommen |
| 4 ganze Karte | gebaut: 1448 Straßenhäuser mit gemessener Höhe und Dachform, 212 Adressen nach Fotos, Parken, Laternen, Bügel, Bänke und Radstreifen nach OpenStreetMap (`street_known.py`) |

Für die Bonner Straße gibt es keine freien Fotos auf unserer Karte: Dort stimmen Höhen, Dächer und Geschosse, Farben kennen wir nur von den Fotos des Spielers (Nr. 1 bis 12).

## Zweiter Teil (24.12.2026)

Mit dem Mapillary-Schlüssel des Spielers kamen 904 Adressen dazu, danach auf seinen Wunsch alle übrigen Fronten: 181 aus schrägen, fernen und gewöhnlichen Fotos, 326 ohne Foto geschätzt nach den Nachbarn.
Dazu Dachfarben aus dem Luftbild der Stadt, gemessene Dachformen auch in den Höfen, Aufbauten auf den Dächern, Kelchlaternen, Noppen- und Rillenplatten an allen Haltestellen (nach seinen Bahnfotos, Maße geschätzt).
Offen: Bäume und Beläge in den Höfen, runde Erker, geschwungene Giebel, Terrassen auf Staffelgeschossen, Fliesen- und Metallfassaden.
Google Street View bleibt außen vor, auch „aus dem Gedächtnis“. Mehr dazu in `godot/docs/strassenfotos.md`.

## Ergebnis der Prüfungen, zweiter Teil (24.12.2026)

Fehlerfrei: `check_facades --alle` (jetzt auch: Dachteile liegen auf der Dachfläche), `check_fronts`, `check_world`, `check_stops`, `check_poles`, `check_crossing`, `check_systems`, `check_together`, `check_curbs`,
`check_home`, `check_finds`, `check_shop_doors` (Standard und `--nur=alle`), `check_front_things`, `check_contacts`, `check_obstacles` (Teile `klauen` und `poller`).

- `check_tram`: Der Punkt „wer zu spät kommt“ setzte voraus, dass der nächste Wartende erst zur Tür gehen muss. Stand er schon davor, stieg er im selben Bild ein und die Prüfung fiel durch. Sie nimmt dann den nächsten Zug (bis zu vier), geprüft wird dasselbe.
- `check_stream` meldete in einem von drei Läufen „nach dem Durchqueren: Zelle des Spielers und Nachbarn sind an“, danach zweimal fehlerfrei. Ursache nicht gefunden.
- `check_obstacles` meldet vier Fehler (`planter2` bei 61 km/h, Leute kommen an `mailbox`, `cabinet` und `barrier` nicht vorbei), der Stand vor diesem Teil genau dieselben.
- `check_traffic` liegt auf diesem Rechner über der Grenze von 1,5 ms je Bild, wie vorher.
- Leute klemmen am Bahnsteig manchmal kurz am Wartehäuschen und an den Automaten (nicht an den Laternen); das Spiel befreit sie selbst.

Nachtrag (nach dem Einmischen der Wiesen, Welt noch einmal neu gebaut): Durchgang von 0,9 m neben jedem Ding (acht Dinge entfernt, `check_streets.py` fehlerfrei) und zwei Läden eines Hauses
haben ihre Türen nie mehr an derselben Ecke (`_turn_doors` in `shop_walls.py`, betrifft die Pizzeria Chlodwigplatz 2). Danach fehlerfrei: `check_facades --alle`, `check_world`, `check_wiesen`, `check_systems`,
`check_together`, `check_curbs`, `check_finds`, `check_home`, `check_shop_doors` (alle), `check_front_things`, `check_contacts`, `check_stream`, `check_tram`, `check_fronts`. `check_crossing` in drei von vier Läufen:
Einmal erfasste die Bahn zwei Leute am Bahnsteigende bei (32, 80). Ursache nicht gefunden.

Leistung ohne Bild gemessen (`census.gd` je einmal, `perf_stress.gd` je dreimal alt und neu, zwei der neuen Läufe schon mit `main`): Rechenzeit je Bild gleich im Rahmen der Schwankung (Mittel Menge 19,2 zu 19,6 ms, Fahrt 13,8 zu 13,6 ms), Dreiecke im Bild gleich, geschätzte Zeichenaufrufe rund 12 % mehr
(Bonner Straße 767 zu 862) durch die Dachteile und Laternen. Keine Bildrate gemessen, nur Standbilder angesehen.

## Ergebnis der Prüfungen, ganze Karte (23.12.2026)

Fehlerfrei: `check_facades --alle`, `check_fronts`, `check_world`, `check_streets.py`, `check_finds`, `check_home`, `check_shop_models`, `check_shop_doors` (Standard und `--nur=alle`, alle 114 Läden), `check_stops`,
`check_tram`, `check_poles`, `check_driving`, `check_buses`, `check_systems`, `check_together`. `check_crossing --only=walk` mit dem Stau-Fix aus `main` zweimal fehlerfrei (vorher schwankten alter und neuer Stand gleich stark).

Nicht sauber:

- `check_obstacles --teil=auto` meldet einmal „bike_green ist umgefallen (34°)“: Das Rad lehnt nach dem Stoß an einem festen Ding daneben und kann nicht ganz kippen; einzeln geprüft (`--art=bike_green`) ist es in Ordnung.
- `check_traffic` liegt auf diesem Rechner über der Grenze von 1,5 ms je Bild (1,56 ms), der alte Stand ebenso (2,1 ms).

Nebenbei behoben: Schatten unter Fundstücken konnten über einer Bordsteinkante schweben (`finds_plan.gd`), Altbauten hatten vereinzelt Fensterbänder der Nachkriegszeit (`facade_plan.py`).

## Ergebnis der Prüfungen, Probe (23.12.2026)

Fehlerfrei: `check_facades`, `check_fronts`, `check_world`, `check_finds`, `check_home`, `check_streets.py`, `check_systems`, `check_together`, `check_shop_doors` (Standardlauf und `--nur=alle`).

Schwankend: `check_crossing` fällt beim Punkt „kein Stau“ in manchen Läufen durch, auf dem alten Stand ebenso (alt 0 / 16 / 1,5 %, neu 31 / 26 / 1,2 / 0 %, Grenze 12 %). Die Fassaden berühren weder Wege noch Kollision.
`check_shop_doors --nur=alle` meldete einmal `severinstr-2-feinkost` (kein Haus der Probe), in der Wiederholung nicht mehr.

Offen: Bildrate und Eindruck in Bewegung hat niemand geprüft, beurteilt sind Standbilder.
