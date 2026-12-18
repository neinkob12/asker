# Leistung: Laden nach Bedarf (Auftrag 55, Strang `stream`)

Das Spiel zeichnet und rechnet nur, was in der Nähe des Spielers liegt. Die Karte (440 × 440 m um den Chlodwigplatz) ist in
Zellen zu 64 m geteilt; jede Zelle schaltet ihre **Anzeige** und ihre **Kollision** nach Abstand zum Betrachter an und aus,
gleichmäßig verteilt über mehrere Bilder. Dazu kommen ein Budget für Laternenlichter, Sichtweiten mit Überblenden, abgeschaltete
Knochenformen ferner Passanten und ein Aufwärmen der Schatten und Materialien beim Start. Alles hängt am Schalter
`StreamBalance.ENABLED` (Startargument `-- --stream=0` schaltet es zur Laufzeit ab, F3 zeigt dann „(Streaming aus)“).

Die Stellwerte stehen alle in `scripts/stream/stream_balance.gd`, jedes mit Erklärung.

## Aufbau

```
scripts/stream/
  stream_balance.gd   alle Stellwerte (Zellgröße, Radien, Sichtweiten, Lichtbudget, Akteure)
  stream_cells.gd     StreamCells: Zellenregister, Planung alle 0,2 s, Warteschlangen mit Budget je Bild, Versetzen (flush), Testmenü
  stream_lights.gd    StreamLights: höchstens 12 Laternenlichter echt (die nächsten), Blenden, Scheinwerfer-Abstandsfaden
  stream_warmup.gd    StreamWarmup: vor dem Spielbeginn jedes versteckte Netz einmal zeichnen
  actor_stream.gd     ActorStream: Passanten: Knochenformen weit weg aus, Figuren ab PED_RANGE ausgeblendet
tools/census.gd       Zählwerk (Knoten, Formen, Lichter, geschätzte Dreiecke und Zeichenaufrufe, Physik, Ladezeit)
tools/check_stream.gd Prüfung (nur Zahlen)
tools/check_stream_edge.gd Randfälle der Härtung (Fremdes bleibt aus, Sichtweiten unter dem Zellradius, Listen, ferne Schüsse; auch `-- --systems=none` und `-- --stream=0`)
scripts/perf_monitor.gd  F3: vierte Zeile „Zellen · Formen · Lichter“ und Physik
```

Die Teile melden sich selbst an: `world_builder.gd`, `greenery.gd` und der Rest legen beim Bauen jedes Anzeigeteil mit
`stream.add_visual(node, pos)` und jede feste Kollisionsform mit `stream.add_shape(shape, pos)` in die Zelle ihrer Lage.
Andere Systeme wissen nichts davon; der Streamer liest nur die Kamera (oder die Gruppe `player`).

### Was wann an ist

| Teil | Regel |
| --- | --- |
| Anzeige einer Zelle | an, wenn der Zellenrand näher als `VIS_RADIUS` (175 m, nachts ×0,85) am Betrachter liegt, plus `VIS_HYSTERESIS` 18 m, damit nichts an der Grenze flackert; die Zelle des Betrachters und ein Ring Nachbarn sind immer an (`FORCE_RING`) |
| Kollision von Häusern, Möbeln, Baumstämmen, geparkten Autos, Ladenfronten | an näher als `COL_RADIUS` 105 m (plus Zuschlag `COL_MARGIN` für breite Formen); Schüsse und Spieler treffen dahinter nichts, was man nicht sehen kann |
| Boden, Fahrbahn, Gebäudekacheln (Trimesh), Kartenrand | **immer an**: Verkehr, Passanten und Ragdolls laufen überall darauf, der Spieler fällt nie durch |
| Laternenlichter | 120 Lichter in der Welt, die 12 nächsten brennen (`LAMP_BUDGET`), Wechsel überblenden 0,7 s mit Trägheit (`LAMP_SWAP_BONUS`), am Tag sofort alle aus; der Lichtschein (Sprite) bleibt überall |
| Scheinwerfer der Fahrzeuge | Engine-Abstandsfaden ab 38 m, aus bei 52 m (`HEADLIGHT_FADE_*`) |
| Knochenformen der Passanten | an näher als `BONE_RADIUS` 55 m und bei jedem Sturz, Treffer und K. o. sofort; weit weg bleibt der Körper (Kapsel) für Schüsse |
| Figuren der Passanten | ab `PED_RANGE` 150 m ausgeblendet (Überblenden am Rand), das spart Skinning |
| Sichtweiten (`visibility_range_end` mit Dither-Überblenden) | Straßenmöbel 120 m, Kleinteile 70 m, Laternen 135 m, Balkone und Schornsteine 130 m, Fallrohre 70 m, Bäume 135 m, Gras 55 m, Büsche 95 m, Baumscheiben 85 m, geparkte Autos nah bis 38 m und fern bis 125 m (Überblenden 10 bis 20 m dazu; Gauben 130 m) |

Teile mit Zellen: Fassadenkit, Ladenfronten (Schilder, Bauteile), Straßenmöbel (je Modell und Zelle ein MultiMesh, bewegliche Modelle
aus `PhysProps` bleiben ein MultiMesh), Fassadenteile, Bäume (je Variante und Zelle), Gras, Büsche, Baumscheiben, geparkte Autos
(24-m-Zellen, damit die feine Stufe nur Autos zeichnet, die selbst nahe sind).

**Warum so grob:** Eine MultiMesh-Instanz, die über die ganze Karte reicht, wird von der Engine immer ganz gezeichnet; erst
kleine Teile mit eigener Box lassen sich per Blickkegel und Sichtweite aussortieren. Die Zellen machen genau das möglich.

### Gleichmäßig statt ruckelnd

* Planen nur alle `TICK` (0,2 s); dazwischen arbeitet eine nach Dringlichkeit sortierte Warteschlange: höchstens `VIS_PER_FRAME` 6
  Anzeigen und `COL_PER_FRAME` 2 Kollisionen je Bild. Kollision wird nur in `_process` umgeschaltet (nie im Physikschritt).
* **Versetzen** (Testmenü, Tod, Laden, Tür): springt der Betrachter zwischen zwei Bildern mehr als `TELEPORT_DIST` 30 m, gilt die
  Planung sofort und die Warteschlange wird geleert (`flush`), sodass man nie über einem Loch landet.
* **Schutz am Boden:** `check_stream` setzt den Spieler an 14 Orte (auch alle Ecken) und prüft, dass unter ihm sofort Boden ist.

## Messen

```
export XDG_DATA_HOME=/tmp/godot-xdg-stream
godot --headless --path godot --script tools/census.gd -- --detail=1          # Zählwerk an drei Orten
godot --headless --path godot --script tools/census.gd -- --stream=0           # ohne Streaming
godot --headless --path godot --script tools/census.gd -- --stream=0 --ohne_reichweite=1   # obere Grenze: nur der Blickkegel
godot --headless --path godot --script tools/check_stream.gd                   # Prüfung (53 Prüfungen)
```

`census.gd` baut das Spiel, stellt die Kamera an drei Orte (Platz am Tor, Strasse mit Laeden, Haltestelle) und zählt: Knoten nach
Typ und Besitzer, MultiMesh-Instanzen, Lichter (an/aus), Kollisionsformen (an/aus), Körper (aktiv), geschätzte Dreiecke und
Zeichenaufrufe im Bild (Sichtweite und Blickkegel wie die Engine, **ohne Verdeckung**), CPU je Bild, Physikschritt, aktive Körper
und Paare, Ladezeit bis `game_ready`. Im Spiel zeigt **F3** vierte und fünfte Zeile: „Zellen a/b · Formen a/b · Lichter a/b“ und
„Physik … ms · n aktiv · n Paare“.

**Grenzen der Zahlen:** Ohne Bildschirm kennt die Engine die Box eines MultiMesh nicht; das Zählwerk nimmt dafür die Zellbox, die
der Streamer jedem Teil als Merkzettel mitgibt (`stream_box`). Die Dreiecks- und Aufrufzahlen sind Schätzungen (ohne Verdeckung,
Aufrufe = Oberflächen; die Engine zählt Schattendurchgänge zusätzlich). Zeiten in Millisekunden schwanken stark, wenn die
Maschine andere Arbeit hat (während der Messungen lag die Last bei 10 bis 30 bei vier Kernen); Zahlen von Formen, Paaren,
Körpern und Lichtern sind davon unabhängig und gelten.

## Messwerte

Gemessen mit `tools/census.gd` an drei Orten, Abend 18:42 Uhr, alle Systeme an. „Vorher“ ist derselbe Stand mit `--stream=0
--ohne_reichweite=1`: keine Zellen, keine Sichtweiten, alle Lichter und Kollisionen an, nur der Blickkegel zählt (obere Grenze;
die Ladenfronten und Fassadenteile hatten schon vor dem Umbau eigene Zellen und Sichtweiten, ihr Altwert liegt also darunter).

| | Platz am Tor | | Strasse mit Laeden | | Haltestelle | |
| --- | --- | --- | --- | --- | --- | --- |
| | Vorher | Nachher | Vorher | Nachher | Vorher | Nachher |
| Dreiecke im Bild (geschätzt) | 1,20 Mio | 0,71 Mio | 1,63 Mio | 0,39 Mio | 0,60 Mio | 0,26 Mio |
| Zeichenaufrufe (geschätzt) | 3218 | 2180 | 4093 | 1084 | 1274 | 675 |
| Paare im Physikschritt | 3590 | 1495 | 3594 | 943 | 3633 | nicht gemessen |
| Kollisionsformen an | 3657 von 3657 | 2394 | 3646 von 3646 | 2069 | 3646 von 3646 | 2173 |
| Laternenlichter, die echt brennen | 124 von 128 | 16 von 128 | 124 von 129 | 16 von 129 | 124 von 129 | 16 von 129 |

* Die „16“ sind die 12 Laternen im Budget und die übrigen Lichter (Sonne, Mond, Spieler, Büdchen, Streifenwagen, Bahn).
* Die Ladenfronten (1151 MultiMeshes, 391 k Dreiecke am Platz) zählt die Schätzung ohne Bildschirm an jedem Ort voll (die Engine
  kennt die Box eines MultiMesh im Dummy-Renderer nicht); im Spiel mit Bild werden sie nach Zelle und Sichtweite ausgeschaltet. Die
  Differenz zwischen Vorher und Nachher stimmt trotzdem, weil der Posten in beiden Spalten gleich groß ist.
* Die erste Messung vor dem Umbau (Spielstand 531dc53: 2,87 Mio Dreiecke, 4674 Aufrufe am Platz, 3554 Paare) rechnete mit
  falschen MultiMesh-Boxen und ist nicht mit diesen Werten vergleichbar; die Paare sind dagegen vergleichbar (3554 gegen 1495).
* Physikschritt in Millisekunden: Vorher 28,8 ms (ruhige Maschine, erste Messung), Nachher 56 bis 76 ms bei Last 20 bis 30 auf vier
  Kernen. Diese Zahlen lassen sich nicht vergleichen. Verlässlich sind die Paare (Breitphase und Kontaktlöser rechnen mit jedem
  Paar): Der Schnitt von 3590 auf 943 bis 1495 kommt von den abgeschalteten Knochenformen ferner Passanten (in einem Versuch
  allein senkte das Abschalten aller Knochenformen die Paare von 3117 auf 383) und den abgeschalteten Häuser- und Möbelformen.
* Ladezeit bis `game_ready`: 1,8 s (ruhige Maschine, vor dem Umbau), 4,8 bis 6 s bei Last 20 bis 30. Das Aufwärmen am Ende
  (3 Bilder) ist dabei, ein Ladebalken lohnt nicht.

## Befunde ohne Änderung

* **Schatten:** Die Sonne wirft Schatten mit vier Teilen bis 140 m (`main.gd`, `directional_shadow_*`); der Mond und die Lichter
  der Welt werfen keine. Das Budget der Laternen entlastet deshalb nur die Lichtberechnung (Clustering), nicht die
  Schattenkarte. Die Schattenkarte kleiner zu machen ändert das Bild sichtbar; das habe ich ohne Bildvergleich nicht getan.
* **Ladezeit:** etwa 1,8 s bis `game_ready` auf der ruhigen Maschine (6 s bei Last 20); ein Ladebalken lohnt nicht. Das Aufwärmen
  (`StreamWarmup`, `WARMUP_FRAMES` 3) zeichnet jedes versteckte Netz einmal winzig vor der Kamera, damit der erste Schuss, das
  erste Blut und das erste Auto nicht ruckeln.
* **Zeichenaufrufe der Fassade:** Das Fassadenkit (17 165 Instanzen in 807 MultiMeshes, ein Aufruf je Teil und Material) bleibt
  der größte Posten am Platz. Weniger Aufrufe gingen nur mit gröberen Zellen oder weniger Materialien (Atlas); das ist ein
  Eingriff in den Weltbau und kommt nicht in diese Runde.
* **Geparkte Autos:** Die feine Stufe hat 8,5 k Dreiecke und 10 Oberflächen, die grobe nur 740 Dreiecke, aber ebenfalls 10
  Oberflächen. Die groben Autos kosten am Platz so mehr Aufrufe als Dreiecke; ein gemeinsames Material für die ferne Stufe
  (Atlas, ein Aufruf je Auto) spart rund 700 Aufrufe und gehört in den Weltbau.

## Prüfungen

`tools/check_stream.gd` (53 Prüfungen, nur Zahlen): Aufbau, Zellen nach Abstand (nah an, fern aus), Versetzen an 14 Orte (Ecken,
Mitte; danach sofort Boden), gleichmäßiges Umschalten (höchstens 8 Umschaltungen je Bild, kein `flush` beim Gehen,
Hysterese), Boden und Rand bleiben an (40 Zufallspunkte), Laternenlichter (Tag 0, Nacht genau Budget, die nächsten, kein
Aufblitzen), Schalter an und aus, Passanten (ferne ohne Knochenformen, Treffer schaltet sie binnen 3 Physikschritten an, nahe
behalten sie), geparkte Autos (`take_parked`), F3-Text.

Die gemeinsamen Prüfungen bleiben grün: `check_game`, `check_systems`, `check_together`, `check_bounds` (320 Läufe, 0 Fallen),
`load_all.gd -d`.

## Testmenü

Gruppe „Leistung“ (über das Ereignis `cheats_collect`): „Streaming an/aus“ und die Orte „Weit weg: Ecke Nordost“ und „Weit weg:
Ecke Südwest“ (Versetzen an die Karten-Ecken, um die Zellen zu sehen).

## Wünsche an den Kern und andere Stränge

* Weltbau: gemeinsames Material oder Atlas für die ferne Stufe der geparkten Autos und für Fassadenteile (viele Aufrufe).
* `project.godot`: Größe des Atlas für Positionslichter ist nicht gesetzt (Standard); ohne Schattenlichter kein Gewinn.
* Mesh-LOD der Fahrzeuge und Passanten (Godot erzeugt LOD beim Import, `lod_bias` ist Standard) lohnt einen Bildvergleich.
* Wer `cityId`-ähnlich Nodes mit `visibility_range_*` setzt: die Engine misst vom Mittelpunkt der Box; ein Teil, das über die
  ganze Karte reicht, wird nie ausgeblendet.


## Härtung (unabhängige Prüfung, Auftrag 55)

* **Fremdes bleibt abgeschaltet:** Der Streamer schaltet nur zurück, was er selbst abgeschaltet hat (`muted`, `vis_muted` je Zelle). Eine
  Form, die ein anderes System bewusst abschaltet (genommenes Rad, entferntes Möbel), kam sonst nach dem ersten Wechsel der Zelle als
  unsichtbare Wand zurück; ein von einem anderen System verstecktes Teil tauchte wieder auf.
* **Nichts poppt:** Regel `Sichtweite + Überblenden + Überstand < StreamBalance.night_radius()` (149 m). Die Sichtweite macht den sichtbaren
  Schnitt (mit Dither), die Zelle geht erst aus, wenn alle ihre Teile schon weg sind. Dafür sind Bäume, Laternen und ferne Autos kürzer
  (135, 135, 125 m statt 190, 170, 200 m) und die Autozellen (`CAR_CELL` 32 m) wie die Zellen der Fassadenteile (`KIT_CELL` = `CELL`) teilen
  die Zellen des Streamers ohne Rest, damit kein MultiMesh in zwei Zellen reicht. `check_stream_edge` prüft das für jedes Teil.
* Scheinwerfer-Liste (`_spots`) wird alle 0,25 s bereinigt (Fahrzeuge kommen und gehen); das Aufwärmen übersteht eine freigegebene Kamera;
  F3 zeigt bei ausgeschaltetem Streaming „Streaming aus“ und alle Zellen an.
* **Zu beachten beim Zusammenführen:** Knochenformen der Passanten sind jenseits von 67 m vom Betrachter aus (außer Sturz, K. o., Tod).
  Wer Passanten über `PhysicalBone3D` trifft (Überfahren, Fahrer-Treffer), muss auch die Kapsel (Ebene 8) als Treffer gelten lassen
  oder `ActorStream` nutzen; der Schuss selbst trifft die Kapsel (Trefferzone aus der Höhe, `zone_of`).
