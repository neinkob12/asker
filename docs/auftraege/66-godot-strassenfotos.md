# Auftrag 66 – Godot: Häuser und Straßen nach Fotos

Wunsch des Spielers (23.12.2026): „guck mal, ob es Street View gibt oder irgendeine andere Plattform, wo wir wirklich Straßendaten von ganz Köln haben können, dass jeder Bereich, der von der
Karte gebaut wird, anhand von Street View und Google Maps und so gebaut wird.“ Google fällt wegen der Bedingungen weg; die freien Quellen, die Werkzeuge und die Regeln stehen in
`godot/docs/strassenfotos.md`.

| Schritt | Stand |
| --- | --- |
| 1 Bestandsaufnahme | fertig: `photo_index.py`, Karte und Tabelle `godot/docs/fotos-suedstadt.md`, läuft für jeden Ausschnitt. Für 387 von 1381 Straßenhäusern zeigt ein freies Foto die Front; Wikimedia drosselt, die Altstadt-Süd ist dort noch unvollständig |
| 2 Steckbriefe | Häuser: 1445 von 1463 Straßenhäusern mit gemessener Höhe und Dachform; nach Fotos eingetragen bisher 19 Häuser der Merowingerstraße. Straßen: 72 aus OpenStreetMap |
| 3 Probe | Merowingerstraße und Bonner Straße gebaut, wartet auf die Rückmeldung des Spielers |
| 4 ganze Karte | offen: übrige Fotos ansehen, `STREETS = None`, Straßenprofile in `street_dress.py`, voller Weltbau mit allen Prüfungen |

Für die Bonner Straße gibt es keine freien Fotos auf unserer Karte: Dort stimmen Höhen, Dächer und Geschosse, Farben kennen wir nur von den Fotos des Spielers (Nr. 1 bis 12).

## Ergebnis der Prüfungen (23.12.2026)

Fehlerfrei: `check_facades`, `check_fronts`, `check_world`, `check_finds`, `check_home`, `check_streets.py`, `check_systems`, `check_together`, `check_shop_doors` (Standardlauf und `--nur=alle`).

Schwankend: `check_crossing` fällt beim Punkt „kein Stau“ in manchen Läufen durch, auf dem alten Stand ebenso (alt 0 / 16 / 1,5 %, neu 31 / 26 / 1,2 / 0 %, Grenze 12 %). Die Fassaden berühren weder Wege noch Kollision.
`check_shop_doors --nur=alle` meldete einmal `severinstr-2-feinkost` (kein Haus der Probe), in der Wiederholung nicht mehr.

Offen: Bildrate und Eindruck in Bewegung hat niemand geprüft, beurteilt sind Standbilder.
