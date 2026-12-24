# Wiesen (Auftrag 67)

Alle Grasflächen der Karte: Parks, Grünstreifen, Kreisel, Beete, Rasengleis, Rheinufer, dazu Baumscheiben, Büsche, Hecken und Efeu.
Stil bleibt Low Poly mit echten Oberflächen.

## Was man sieht

- **Boden** aus Fotos (CC0, `assets/wiese/LIZENZ.md`): Gras, Klee, magerer Rasen, Erde, Parkweg, Laub. Zwei verdrehte Lagen brechen die
  Wiederholung, im Großen wechseln Ton und Trockenheit. An Rändern wird das Gras mager, an Bänken und Wegen ist es zertreten.
- **Parkwege**: 2,7 km echte Fußwege aus den Straßendaten liefen bisher unsichtbar durch die Wiesen und sind jetzt zu sehen.
- **Halme** rund um den Spieler, dazu Gänseblümchen in Flecken. Sie wiegen sich im Wind (Böen ziehen als Wellen über die Wiese, im Sturm
  stärker; auch Laub und Büsche hängen am selben Wind) und legen sich unter Füßen, Reifen und Liegenden. Ein Schritt richtet sich in Sekunden
  wieder auf, eine Reifenspur in etwa zwei Minuten; der Boden zeigt die Spur mit.
- **Bäume in der Wiese** stehen im Gras (kein Steinring mehr), Straßenbäume behalten die Einfassung und haben Erde.
- **Hecken** sind geschnittene Kästen statt Kugelreihen, Büsche haben kleine Blätter mit Adern, Efeu liegt flach an der Wand.
- **Regen**: Gras wird dunkler und satter, Erde und Wege glänzen, in Trittstellen steht Wasser.
- **Jahreszeit**: Das Spiel kennt keine, die Bäume sind grün. `WieseBalance.HERBST = 0.45` ist ein milder Herbst (0 Sommer, 1 Winter):
  Laub unter Bäumen, etwas Stroh im Gras.

## Wie es gebaut ist

| Datei | Aufgabe |
|---|---|
| `tools/build_wiese.py` | Bilder, Karte der Welt (`karte.png`) und Lage der Halme (`data/wiese.bin`) |
| `scripts/wiese/wiese.gd` | Materialien, Schalter, Wind (`Wiese.set_wind`) |
| `scripts/wiese/halme.gd` | Halme in Kacheln zu 8 m, Tritte (`press`) |
| `scripts/wiese/wiese_balance.gd` | alle Stellwerte |
| `shaders/wiese.gdshader`, `halm.gdshader`, `wiese.gdshaderinc` | Boden, Halme, gemeinsame Farbe und Wind |

**Nach jedem Neubau der Welt läuft `python3 tools/build_wiese.py`** (nach `build_world.py` und der Lage der Bäume, vor `--import`, rund 50 s;
`--nur=daten` ohne die Bilder). `wiese.bin` und `karte.png` gehören zu genau einem Boden, `check_wiesen` merkt es, wenn sie nicht passen.

**Nichts ploppt auf:** Jedes Büschel hat einen Rang. Je weiter weg, desto weniger Ränge stehen, und jedes wächst stufenlos aus dem Boden. Die
Rechnung steht zweimal, in `Halme.share` und in `halm.gdshader` (`menge`): **beide zusammen ändern.** Die Kacheln rechnet ein
Hintergrundauftrag (rund 2 ms), am Rand der Reichweite stehen dort noch keine Halme.

**Tritte:** eine Karte von 32 m um den Betrachter in Feldern zu 20 cm, Richtung, Stärke und Zeit je Feld. Neues, das Gras drücken soll, ruft
`Halme.press(ort, halbmesser, richtung, stärke)`; Knoten `world/Halme`.

**Schalter:** Pausenmenü „Neue Grafik“, `-- --wiese=0` (alter Rasen mit alten Büscheln), `-- --halme=0` (nur der Boden).

## Kosten

| Stufe | Reichweite | Büschel je m² |
|---|---|---|
| hoch | 27 m | 32 |
| mittel | 17 m | 24 |
| niedrig | keine Halme, Boden ohne zweite Lage und Relief | |

Ab 5 m hat ein Halm ein Dreieck statt drei. Gemessen auf „hoch“ (`shot_wiesen.gd`, vorher → nachher):

| Blick | Zeichenaufrufe | Dreiecke |
|---|---|---|
| Park | 329 → 344 | 263.000 → 381.000 |
| Kreisel | 959 → 968 | 584.000 → 606.000 |
| Grünstreifen Sachsenring | 541 → 559 | 303.000 → 441.000 |
| Rheinufer | 1029 → 972 | 517.000 → 512.000 |
| Park, niedrig | 311 | 197.000 |

Dazu 28 MB Texturen und je Bild rund 0,1 ms Verwaltung. **Keine Bildrate gemessen**, hier läuft alles ohne Grafikkarte.

## Prüfen und ansehen

- `tools/check_wiesen.gd` (7 s): kein Halm auf Weg, Gleis, Fahrbahn oder im Haus, Sitz auf dem Boden, Aufwand, Aufploppen, Tritte, Schalter.
- `tools/shot_wiesen.gd`: feste Blicke bei Tag, Abend, Nacht und Regen; `--folge=6 --schritt=1` geht vorwärts, `--spur=1` legt eine Reifenspur.

Offen: nur Standbilder und Bildfolgen gesehen. Wie der Wind in Bewegung wirkt, hat noch niemand live beurteilt.
