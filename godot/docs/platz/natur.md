# Vorzeige-Platz: Natur und Fahrzeuge (Auftrag 68, Session C)

Bäume, geparkte Autos, abgestellte Räder und die Außenhaut von Bahn und Bus rund um den Chlodwigplatz. Alles liegt neben dem alten Bestand
und schaltet mit dem Vorzeige-Platz um (`docs/platz.md`); Kollision, Schäden, Hindernisse und Wegenetz bleiben die alten.

Bilder vorher und nachher: `docs/bilder/platz-natur/` (`…_aus.jpg`, `…_an.jpg`). Bei `p4_tag`, `p4_abend` und
`p4_nachtregen` ist der ganze Vorzeige-Platz einmal aus und einmal an, also mit Licht, Straße und Häusern der anderen Teile.

## Was wo steht

| Teil | Dateien |
| --- | --- |
| Einbau, Schalten | `scripts/platz/natur.gd` |
| Bäume | `scripts/platz/natur/baum_look.gd`, `shaders/platz/laub.gdshader`, `rinde.gdshader`, `stufe.gdshaderinc` |
| Autos | `scripts/platz/natur/auto_look.gd`, fahrende `auto_fein.gd`, `shaders/platz/lack.gdshaderinc`, `innenraum.gdshaderinc`, `autoteil`, `autodeckel`, `reifen`, `schild`, `autoschatten`, `teile.gdshaderinc`, `verborgen` |
| Räder | `scripts/platz/natur/rad_park.gd` |
| Bahn und Bus | Zweig in `scripts/life/transit/transit_body.gdshader`, Scheiben über `AutoLook.glaze` |
| Modelle und Bilder | `assets/platz/natur/`, gebaut mit `tools/platz/` |

## Bäume

- 41 Bäume am Platz: Platane (drei Formen), Linde, Ahorn, Birke, Robinie, Pappel. Der junge Baum mit Pfählen (Variante 6) bleibt der alte.
- Ein Astgerüst wächst auf Punkte in der Krone zu, darauf sitzen einige tausend Karten mit Zweigbildern. Die Zweige sind aus echten Blattfotos
  in Blender zusammengesetzt, die Normalen zeigen rund von der Krone weg, gegen die Sonne leuchtet das Laub durch.
- Drei Stufen (hoch: bis 22, 46 und 230 m; mittel: 12, 38, 180 m) lösen sich über 5 m ineinander auf. Schatten wirft bis zur halben ersten Stufe
  die mittlere, danach die ferne. Die nahe Stufe früher enden zu lassen (15 m) sieht man: Die Kronen werden körnig.
- Wind kommt aus dem globalen Shaderwert `wind`.

## Autos

- Feine Netze für `limousine`, `kombi`, `klein`, `suv`, `kompakt`, `coupe`, `minivan`, `van`, `taxi` (76.000 bis 89.000 Dreiecke): klare Schulterlinie,
  Lippe am Radlauf, Fugen als echte Rillen, Chrom- und Gummirahmen, Leuchten mit Gehäuse, Linse und Abdeckung, runde Speichen mit Bremse dahinter,
  Grill mit Tiefe, gerechnete Verdeckung (`UV2.x`).
- **Weicher Schatten am Boden** (`autoschatten`): Unter ein Auto kommt kein Himmelslicht, auch wenn die ganze Straße im Schatten liegt.
- Geparkte Autos zeigen sie in der Nähe (rund 15 m und mehr, je nach Zelle), als eigenes Sammelbild, das in der Liste `mmis`
  des geparkten Autos steht. Deshalb nehmen Einsteigen, Wegstoßen und platte Reifen es von selbst mit. Schatten wirft weiter die grobe Stufe.
- **Lack, Kunststoff und Scheiben** sind neu für alle Autos im Spiel (Zweig `platz_an` in `paint`, `autoplastik`, `autoscheibe`): Klarlack,
  Metallflocken, Spiegelung des Platzes (`auto_spiegel` in `lack.gdshaderinc`: Rundbild am Platz, sonst die gerechnete Straße; nicht über
  4,5 % von vorn drehen, sonst sieht es mit den Sonden nach Chrom aus), Straßenstaub unten. Hinter heilen Scheiben rechnet ein Strahl Sitze,
  Armaturenbrett und Lenkrad (Maße je Modell aus `CarGlass.layout_of`). Gesprungenes Glas bleibt das alte (`autoglas.gdshader`).
- **Fahrende und fahrbare Autos** (`AutoFein`): die nächsten acht bis 32 m (mittel: drei bis 14 m) tragen dasselbe feine Netz als Kind „Fein“. Das alte bleibt
  darunter und trägt Schatten, Scheiben samt Sprüngen, Leuten und Blut, Splitter und Wischer; seine übrigen Flächen sind mit `verborgen` überschrieben.
  Jede Ecke des feinen Netzes trägt die Nummer ihres Teils (`UV2.y * 32`: 1 bis 8 Türen und Hauben, 11 Räder, 12 Wischer), `teile` blendet aus, was
  gerade am Türblatt hängt oder abgefallen ist. Beulen, Knicke und fehlende Stoßstangen rechnet `teile.gdshaderinc` aus denselben Werten wie
  `CarDamage` (dafür merkt es sich seine Beulen in `dents`). **Wer in `CarDamage` anders verformt, zieht das dort nach.** Brennt ein Auto oder
  explodiert es, gilt wieder ganz das alte Netz; ein platter Reifen bleibt das alte Rad. Ansehen: `tools/platz/film_fein.gd`.
- Kennzeichen sind erfunden und beginnen mit einer Null (gibt es nicht).

Neues Modell: Name in `AutoLook.FINE`, dann `python3 tools/platz/build_autos.py <modell>` und `--import`.

## Räder

`RadPark` ersetzt die Räder und E-Roller des Kleinlebens am Platz: Es liest dessen Liste `standing`, legt die groben Ecken in der Zelle auf null und
schreibt sie beim Ausschalten wieder hin. Bis 7 m die feine Stufe (36 Speichen, Kette, geflochtener Korb), danach das Netz der fahrbaren Räder, ab 45 m
bleibt das grobe stehen.
Wird ein Rad geklaut oder umgefahren, verschwindet das feine im selben Bild; das fahrbare Rad sieht aus wie bisher.

## Bauen und ansehen

```bash
blender -b --python tools/platz/bake_twigs.py -- <Quellen> <Zweige>   # Zweigbilder aus den Blattfotos
python3 tools/platz/build_bark.py --cache=<Quellen>/ph
python3 tools/platz/build_trees.py <Zweige> [--nur=…]
python3 tools/platz/build_autos.py [modell …]      # braucht shapely, mapbox_earcut, trimesh, embreex
python3 tools/platz/build_raeder.py [art …]
python3 tools/platz/build_schilder.py
python3 tools/platz/import_settings.py             # danach --import
```

Ohne Stadt, in Sekunden: `tools/platz/shot_natur.gd` (Bäume), `shot_auto.gd` (`--modell=`, `--rad=`, `--bahn=1`). In der Stadt: `mess_natur.gd -- --ordner=…`.
Prüfung: `tools/platz/check_natur.gd`. **Mit `xvfb-run` und Vulkan laufen lassen:** ohne Renderer ändern sich keine Netze, dann sagt sie über die
groben Räder nichts.

## Zahlen

Gemessen mit `mess_natur.gd` (Software-Renderer, 960x540, Stufe hoch; `raeder` und `bahn` noch aus der ersten Runde, `sueden` und `autos` mit
etwas früheren Baumstufen als jetzt). Die Zahlen schwanken
zwischen zwei Läufen, weil Leute und Verkehr dazukommen. Es ist **keine Bildrate** gemessen.

| Blick | Dreiecke aus | Dreiecke an | Aufrufe aus | Aufrufe an |
| --- | --- | --- | --- | --- |
| platz | 1,09 Mio. | 2,19 Mio. | 1849 | 2098 |
| sueden | 1,17 Mio. | 1,80 Mio. | 1521 | 1784 |
| autos | 0,92 Mio. | 1,42 Mio. | 1288 | 1541 |
| raeder | 0,81 Mio. | 1,41 Mio. | 1403 | 1597 |
| bahn | 1,06 Mio. | 1,13 Mio. | 1642 | 1810 |

- Mitten unter den Platanen (`platz`) kommen 1,1 Mio. Dreiecke dazu, unter dem Viertel (1,25 Mio.) des Platz-Budgets. Fahrende Autos sind darin nicht
  enthalten (die Messung läuft ohne Verkehr); acht feine auf einmal wären bis zu 0,7 Mio. mehr.
- Texturen: rund 99 MB, aus der Größe der importierten Dateien gerechnet. Die Anzeige des Renderers bleibt mit und ohne Teil gleich, sie taugt
  hier nicht zum Vergleich. Ordner im Repo: 78 MB.

## Ehrlich: was noch nach Spiel aussieht

- **Autos:** Der Umriss ist der alte, weil Schäden, Türen und Kontakte an ihm hängen: große Räder, massige C-Säule. Im Lack steht
  das Rundbild des Platzes, dazu spiegeln die Reflexionssonden: die richtige Straße, aber keine Leute und keine anderen Autos. Nachts bleiben an feinen Kanten einzelne helle Punkte.
- Rinde der Stämme aus der Nähe: gutes Muster, aber glatter Umriss. Laub wirkt in der Mittagssonne eher satt grün.
- Bahn und Bus haben nur neue Oberflächen, das Netz ist das alte. Einsatzwagen haben neuen Lack, aber das alte Netz. Fahrbare Räder sind die alten.
- Bäume außerhalb des Kreises sind die alten; am Rand stehen beide Sorten nebeneinander.

## Nicht geprüft

Bildrate, Bewegung im laufenden Spiel (Wind, Übergänge der Stufen, Wechsel der Räder beim Gehen), Kosten der Stufe „mittel“ und der Wechsel zum
feinen Netz beim Vorbeifahren (nur an Standbildern gesehen).
