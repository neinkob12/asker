# Auftrag 57: Godot, Grafikprobe am Chlodwigplatz (Wunsch vom 22.12.2026)

Start, sobald `leistung2` und die Straßenübergänge aus Auftrag 56 im Sammelstand sind. Ausschnitt der Probe: Chlodwigplatz und Anfang der
Severinstraße. Danach entscheidet der Spieler anhand von Vorher-Nachher-Bildern (Tag, Nacht, Regen) über den Rest der Karte. **Low Poly bleibt**:
einfache Formen, aber echte Materialien und gutes Licht. Texturen kommen von Poly Haven (CC0), Ladenfotos des Spielers nie.

| Schritt | Inhalt | Bedingung |
| --- | --- | --- |
| 1 Material | Putz, Klinker, Pflaster, Gehwegplatten, Asphalt, Holz, Metall: Farbe, Normale, Rauheit; dezent über unsere Farben gelegt, je Haus leicht anders | Maßstab in Metern, keine sichtbare Wiederholung, Herkunft in einer Lizenzdatei, höchstens 1K je Karte |
| 2 Spiegelung | nasse Straße und Pfützen, Scheiben, Autolack | je Grafikstufe abschaltbar |
| 3 Licht | indirektes Licht, Himmelslicht, Schatten in Ecken | nur Stufe hoch, wenn es teuer ist |
| 4 Schmutz | Streifen unter Fenstern, Risse, Flicken, Ölflecken, Plakatreste, Graffiti | keine echten Marken, Namen, Clubs |
| 5 Stimmung | Dunst, Lichtkegel an Laternen, Farbstimmung je Tageszeit | lesbar bleiben, nachts nicht zu dunkel |

Abnahme: gleiche Kamerapunkte vorher und nachher, Bilder angesehen, `perf_stress` und `census` vorher und nachher je Grafikstufe, Speicherbedarf der
Texturen, alle Prüfungen der Welt grün.

## Vorauswahl der Materialien (Poly Haven, CC0, 22.12.2026 angesehen)

| Fläche | Material |
| --- | --- |
| Putz (über die Hausfarbe gelegt) | `painted_plaster_wall`, `white_plaster_02`; verwittert `plaster_grey_04` |
| Klinker | `red_brick_03`, `factory_brick`; alt `castle_brick_07` |
| Severinstorburg | `medieval_blocks_03` |
| Asphalt | `asphalt_04`, mit Rissen `asphalt_02` |
| Kleinpflaster, Gehwegplatten, Platz | `cobblestone_floor_04` (Moos entfärben), `concrete_pavement`, `rock_tile_floor` |
| Dach | Schiefer `grey_roof_tiles_02`, Ziegel `clay_roof_tiles_02` |
| Holz (Bänke, Tresen) | `weathered_brown_planks` |

Laden: `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/<name>/<name>_<diff|nor_gl|arm>_1k.jpg` (die Hosts sind in der Umgebung frei),
Größe in Metern aus `https://api.polyhaven.com/info/<name>` (`dimensions` in Millimetern).

## Stand der Probe (22.12.2026)

Alle fünf Schritte sind im Ausschnitt umgesetzt (`godot/docs/grafik.md`), noch nicht auf der ganzen Karte: Das entscheidet der Spieler anhand der
Bilder. Werkzeug für die festen Kamerapunkte: `godot/tools/shot_grafik.gd`. Materialien gepackt aus Poly Haven (CC0, `assets/materials/LIZENZ.md`).
SDFGI ist nicht an (SSIL auf hoch reicht), auf der Stufe niedrig bleiben die alten Oberflächen. Plakate und Graffiti kommen weiter aus `finds`.

Offen und ehrlich: Beurteilt wurden nur Standbilder von fünf Blickpunkten, keine Bewegung und keine Bildrate auf einer echten Grafikkarte.

## Ganze Karte (22.12.2026)

Der Spieler hat zugestimmt, die Begrenzung auf den Ausschnitt ist weg. Neu dabei: Risse und Flicken sind je Gegend verschieden dicht. Angesehen an
neuen Blickpunkten (Sachsenring, Bonner Straße, Elsaßstraße, Kartäuserwall, Alteburger Straße, Bayenstraße, Rheinufer, zwei Blicke von oben).
