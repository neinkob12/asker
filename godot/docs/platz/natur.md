# Vorzeige-Platz: Natur und Fahrzeuge (Auftrag 68, Session C)

Bäume, geparkte Autos, abgestellte Räder und die Außenhaut von Bahn und Bus rund um den Chlodwigplatz. Alles liegt neben dem alten Bestand
und schaltet mit dem Vorzeige-Platz um (`docs/platz.md`); Kollision, Schäden, Hindernisse und Wegenetz bleiben die alten.

Bilder vorher und nachher: `docs/bilder/platz-natur/` (`…_aus.jpg`, `…_an.jpg`).

## Was wo steht

| Teil | Dateien |
| --- | --- |
| Einbau, Schalten | `scripts/platz/natur.gd` |
| Bäume | `scripts/platz/natur/baum_look.gd`, `shaders/platz/laub.gdshader`, `rinde.gdshader`, `stufe.gdshaderinc` |
| Autos | `scripts/platz/natur/auto_look.gd`, `shaders/platz/lack.gdshaderinc`, `innenraum.gdshaderinc`, `autoteil`, `autodeckel`, `reifen`, `schild` |
| Räder | `scripts/platz/natur/rad_park.gd` |
| Bahn und Bus | Zweig in `scripts/life/transit/transit_body.gdshader`, Scheiben über `AutoLook.glaze` |
| Modelle und Bilder | `assets/platz/natur/`, gebaut mit `tools/platz/` |

## Bäume

- 41 Bäume am Platz: Platane (drei Formen), Linde, Ahorn, Birke, Robinie, Pappel. Der junge Baum mit Pfählen (Variante 6) bleibt der alte.
- Ein Astgerüst wächst auf Punkte in der Krone zu, darauf sitzen einige tausend Karten mit Zweigbildern. Die Zweige sind aus echten Blattfotos
  in Blender zusammengesetzt, die Normalen zeigen rund von der Krone weg, gegen die Sonne leuchtet das Laub durch.
- Drei Stufen (hoch: bis 22, 58 und 230 m; mittel: 12, 38, 180 m) lösen sich über 5 m ineinander auf. Schatten wirft immer die nächstgröbere.
- Wind kommt aus dem globalen Shaderwert `wind`.

## Autos

- Feine Netze für `limousine`, `kombi`, `klein`, `suv`, `kompakt` (56.000 bis 64.000 Dreiecke): engere Schnitte, Fugen als echte Rillen, Leuchten
  mit Gehäuse, Linse und Abdeckung, runde Speichen mit Bremse dahinter, Grill mit Tiefe, gerechnete Verdeckung (`UV2.x`).
- Gezeigt werden sie nur bei geparkten Autos in der Nähe (rund 15 m und mehr, je nach Zelle), als eigenes Sammelbild, das in der Liste `mmis`
  des geparkten Autos steht. Deshalb nehmen Einsteigen, Wegstoßen und platte Reifen es von selbst mit. Schatten wirft weiter die grobe Stufe.
- **Lack, Kunststoff und Scheiben** sind neu für alle Autos im Spiel (Zweig `platz_an` in `paint`, `autoplastik`, `autoscheibe`): Klarlack,
  Metallflocken, blasse Spiegelung von Himmel und Häuserzeile, Straßenstaub unten. Hinter heilen Scheiben rechnet ein Strahl Sitze,
  Armaturenbrett und Lenkrad (Maße je Modell aus `CarGlass.layout_of`). Gesprungenes Glas bleibt das alte (`autoglas.gdshader`).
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

Gemessen mit `mess_natur.gd` (Software-Renderer, 960x540, Stufe hoch, Endstand; `bahn` noch mit den alten Baumschatten). Die Zahlen schwanken
zwischen zwei Läufen, weil Leute und Verkehr dazukommen. Es ist **keine Bildrate** gemessen.

| Blick | Dreiecke aus | Dreiecke an | Aufrufe aus | Aufrufe an |
| --- | --- | --- | --- | --- |
| platz | 1,07 Mio. | 2,70 Mio. | 1844 | 2092 |
| sueden | 1,15 Mio. | 1,92 Mio. | 1526 | 1791 |
| autos | 0,88 Mio. | 1,44 Mio. | 1275 | 1534 |
| raeder | 0,81 Mio. | 1,41 Mio. | 1403 | 1597 |
| bahn | 1,06 Mio. | 1,13 Mio. | 1642 | 1810 |

- Mitten unter den Platanen (`platz`) kommen 1,6 Mio. Dreiecke dazu, das ist **mehr als das Viertel** (1,25 Mio.) des Platz-Budgets.
- Texturen: rund 99 MB, aus der Größe der importierten Dateien gerechnet. Die Anzeige des Renderers bleibt mit und ohne Teil gleich, sie taugt
  hier nicht zum Vergleich. Neue Dateien im Repo: 62 MB.

## Ehrlich: was noch nach Spiel aussieht

- **Autos:** Im Stadtbild ist der Abstand zum alten Stand klein. Nah gewinnen Felgen, Leuchten und Innenraum; helle Lacke wirken flach, denn
  die Umgebung spiegelt sich nur gerechnet, nicht wirklich.
- Rinde der Stämme aus der Nähe: gutes Muster, aber glatter Umriss. Laub wirkt in der Mittagssonne eher satt grün.
- Bahn und Bus haben nur neue Oberflächen, das Netz ist das alte. Fahrende Autos haben neuen Lack, aber das alte Netz. Fahrbare Räder sind die alten.
- Bäume außerhalb des Kreises sind die alten; am Rand stehen beide Sorten nebeneinander.

## Nicht geprüft

Bildrate, Bewegung im laufenden Spiel (Wind, Übergänge der Stufen, Wechsel der Räder beim Gehen), Nacht und Regen im Stadtbild, Kosten der Stufe
„mittel“ und das Zusammenspiel mit dem neuen Licht aus Session A.
