# Auftrag 56, Strang „gefuehl“: Mängelliste und was daraus wurde

Durchgespielt am 22.12.2026 mit `godot/tools/play_feel.gd` (echte Tasten- und Mauseingaben, Spiel ohne Bildschirm) und mit Bildern aus
`godot/tools/shot_feel.gd`. Drei Wege: `anfang` (Wohnung, Hof, Straße, Büdchen, Hein), `aerger` (Prügelei, Waffe, Fahndung) und
`streunen` (durch das Veedel laufen). Ein Bot spielt ungeschickter als ein Mensch: Was er misst (Leute, Klänge, Hinweise), ist verlässlich,
wie es sich anfühlt, sagt er nicht.

## Mängel

| Nr. | Weg | Befund | Schwere |
|---|---|---|---|
| 1 | anfang | Vom Aufwachen bis zum Büdchen (68 s) keine einzige Mitteilung, kein Ziel, kein Marker: Die Hinweise aus `main.gd` (`TIPS`) beginnen erst am Platz | hoch |
| 2 | anfang | 30 von 68 s niemand im Umkreis von 20 m, 35 von 68 s keine örtliche Klangquelle in 25 m. Hof und Elsaßstraße sind stumm | hoch |
| 3 | alle | Der Umgebungston ist überall derselbe (eine Schleife Tag, eine Nacht): Platz, Hof und Rheinufer klingen gleich | mittel |
| 4 | aerger | Drei Schläge auf offener Straße: niemand sagt etwas, niemand filmt | hoch |
| 5 | aerger | Eine gezogene Waffe lässt Passanten kalt, erst die Streife reagiert (nach rund 40 s) | hoch |
| 6 | aerger | Fahndung ohne Musik; Stufe 1 bis 3 fühlen sich gleich an | mittel |
| 7 | aerger | Blaulicht im geklauten Streifenwagen ging nicht: Taste L war schon an die Missionen vergeben, die Aktion entstand nie, und jeder Tastendruck im Wagen warf einen Fehler | hoch, behoben (L gilt im Einsatzwagen fürs Blaulicht) |
| 8 | streunen | Zwei bis vier Leute in 20 m, aber es passiert in 273 s nichts, in das man eingreifen kann (Ereignisse: 0, Mitteilungen: 0; an der Severinstraße nachts niemand) | hoch |
| 9 | streunen | Automaten, Klingeln, Tonnen und Bänke stehen da, aber E macht nichts | mittel |
| 10 | alle | Ein- und Aussteigen: harter Kamerasprung ohne Türgeräusch | mittel |
| 11 | alle | Das Radio spielt nur Schleifen, niemand moderiert | klein |
| 12 | alle | Gruppen, Gäste und Betrunkene bewegen den Mund, sind aber nicht zu hören | mittel |
| 13 | alle | Nur eine Beispiel-Mission; nichts führt durch Dealen, Bahn, Auto und Ärger | hoch |
| 14 | alle | Nächte sehr blau und dunkel (Umgebungslicht 0,34 in kühlem Blau) | mittel |
| 15 | anfang | Ein Fahrzeug, das dich anfährt, meldet immer Tempo 0 (`traffic_hit_player`): Es wurde erst angehalten, dann gemeldet | klein, behoben |
| 16 | streunen | Der Bot klemmt am Platz bei (6,5 / 7) auf dem kürzesten Weg des Straßennetzes: dort steht etwas im Weg; ebenso (40 / 62), (−2,5 / 59), (−28 / −88) | klein, geklärt |


## Was daraus wurde

Beschreibung, Stellwerte und Ereignisse: `godot/docs/gefuehl.md`. Prüfung: `godot/tools/check_feel.gd`.

| Nr. | Stand |
|---|---|
| 1, 13 | Mission „Erster Tag“ startet 4,5 s nach dem Aufwachen und führt in elf Schritten durch Wohnung, Büdchen, Deal, Kölsch, Bahn, Auto und ersten Ärger |
| 2, 3, 12 | Klangbett nach Ort und Uhrzeit (Stimmen, Kneipe, Vögel, Rhein, Nacht), Glocke zur vollen Stunde |
| 2 | zweite Runde: `company` holt ferne Passanten um die Ecke, im Hof steht jemand aus der Nachbarschaft; die Zahl der Figuren bleibt gleich |
| 4, 5 | Kommentare, Filmende, Flucht vor der gezogenen Waffe |
| 6 | Musik in drei Spuren ab Stern 1, 2 und 3 |
| 8 | Neun Zufallsereignisse mit Eingriff |
| 9 | Neun Arten von Dingen zum Anfassen |
| 10, 11 | Kamerafahrt mit Türgeräusch, Moderationen im Radio |
| 14 | Nacht wärmer und heller, goldene Stunde mit mehr Sonne |
| 7, 15 | behoben |
| 16 | geklärt: keine Falle. An allen vier Stellen gibt es keinen Fleck, aus dem man nicht herauskommt (Raster 0,25 m, 7 m Umkreis). Die Linie der Karte ist für Autos gedacht und schneidet dort eine Hausecke (6,5 / 7 und 40 / 62 und −28 / −88) bzw. eine Mauer auf dem Platz (−2,5 / 59); der Bot lief stur geradeaus. Er nimmt jetzt das Netz der Passanten |

## Zweite Runde: „Erster Tag“ am Stück

`play_feel.gd -- --weg=erstertag` spielt mit echten Tasten und Klicks bis ins Bett, alle sieben Läufe enden mit „geschafft“. Zeit je Schritt
im normalen Lauf: Wohnung 3 s, zum Büdchen 49 s, kaufen 2 s, Deal 3 s, Kölsch 4 s, Bahn 17 s (bis 80 s, je nach Takt), Fahrt 97 s, Auto 137 s
(davon rund 100 s, weil der Bot am Wartehäuschen hing; inzwischen 37 s), Polizei 20 s, heim 145 s, Wohnung 22 s, zusammen 505 s. Ein Bot läuft schneller zum Ziel als ein Mensch.

| Fall | Ende nach |
|---|---|
| dreimal gestorben (vor Deal, Bahn, Auto) | 447 s |
| dreimal verhaftet (vor Deal, Bahn, Flucht) | 677 s |
| sechsmal gespeichert und neu geladen | 609 s |
| ohne Geld und Ware (vor Kauf und Deal) | 434 s |
| erst verkaufen und trinken, dann kaufen | 340 s |
| kein Auto geklaut, zu Fuß heim | 423 s |

Dabei gefunden und behoben: Der erste Deal vor der Streife endete nach 1,7 s in der Zelle; Kölsch und Hein teilten sich das E; Ein- und
Aussteigen an derselben Haltestelle galt als Fahrt; ohne Ware oder Kundschaft blieb die Mission stehen; Marker zeigten auf das Gleis und ins
Wartehäuschen; Passanten versperrten das Hoftor. Niemand in 20 m: vorher 310 von 518 s, jetzt 86 von 506 s.
