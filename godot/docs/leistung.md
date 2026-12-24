# Leistung: Laden nach Bedarf (Auftrag 55, Strang `stream`)

Das Spiel zeichnet und rechnet nur, was in der Nähe des Spielers liegt. Die Karte (1320 × 770 m, Südstadt vom Sachsenring bis zum Rhein, `karte.md`) ist in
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
| Boden, Fahrbahn, Hausprismen (je Zelle ein Körper), Kartenrand | **immer an**: Verkehr, Passanten und Ragdolls laufen überall darauf, der Spieler fällt nie durch |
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


# Teil B: Akteure nur laden und rechnen, wenn sie wichtig sind (Auftrag 55, Strang `stream2`)

Teil A schaltet die Welt nach Abstand. Teil B macht dasselbe für das, was sich bewegt: Passanten und Fahrzeuge. Alle Stellwerte stehen mit
Erklärung in `scripts/stream/actor_balance.gd` (`ActorBalance`). Hauptschalter `ActorBalance.ENABLED`; das Startargument `-- --stream=0`
schaltet Teil A und B ab, `-- --akteure=0` nur Teil B (für den Vergleich in `tools/census.gd`).

## Aufbau

```
scripts/stream/actor_balance.gd  Stellwerte (Stufen, Pool, Ragdoll-Deckel, Fahrzeugkörper)
scripts/stream/actor_lod.gd      ActorLod: Stufen nach Abstand, Pool, Ragdoll-Budget, Liegende; hängt am Passanten-Verwalter (PedManager)
scripts/ped_manager.gd           Pool der Passanten: pool_ped, wake_record, wake_all, Datensätze {i, seed, pos, yaw, name}
scripts/pedestrian.gd            set_detail(0..2): Schatten, Blick, Einfrieren und Auftauen (kleine Hunks)
scripts/life/traffic/traffic_system.gd  Körper nur nahe am Betrachter (_sync_bodies, _bodies_allowed, _drop_body)
scripts/perf_monitor.gd          F3: Zeile „Figuren n gebaut · n Pool · Stufen a/b/c · Fahrzeugkörper n“
tools/check_stream2.gd           Prüfung (93 Prüfungen), mit `-- --aus=1` die Prüfung des ausgeschalteten Zustands (10)
tools/census.gd                  Zählwerk: Zeile „Akteure“, Ladespitzen, `--akteure=0`, `--ladezeit=1` (Zeit je Ladeabschnitt)
```

### Stufenleiter der Passanten

Alle 0,25 s (`TICK`) bestimmt `ActorLod` für jede Figur der Gruppe `pedestrians` die Stufe nach dem Abstand in der Ebene zum Betrachter
(Kamera, im Innenraum eines Ladens der letzte Punkt in der Welt, siehe unten). Hinter der Kamera zählt der Abstand 25 m größer.

| Stufe | Abstand | Was läuft |
| --- | --- | --- |
| 0 nah | bis 40 m | alles wie vorher (Animation, Blick und Gesicht, Schatten, Ausweichen) |
| 1 mittel | 40 bis 90 m | kein Blick, keine Gesichtsregung, kein Schatten; die Animation rechnet nach `Pedestrian._update_lod` nur jedes 2./4./8. Bild (je Abstand), das gab es schon |
| 2 fern | 90 bis 140 m | `AnimationTree` aus, Skelett wird nicht aktualisiert (`MODIFIER_CALLBACK_MODE_PROCESS_MANUAL`), keine Ausweichrechnung (`_avoid` gibt den Wunsch zurück), keine Schrittgeräusche; die Figur gleitet in ihrer letzten Pose über den Weg |
| Pool | über 160 m | Figur freigegeben, nur der Datensatz bleibt (Position, Blickrichtung, Aussehen-Samen, Name); unter 145 m wird sie neu gebaut |

* **Hysterese:** die fernere Stufe gilt erst `HYSTERESIS` (12 m) jenseits der Grenze, die nähere erst wieder diesseits (`ActorLod.tier_for`, getestet an Zahlen).
  Pool: raus bei 160 m, rein bei 145 m (15 m), gemessen am echten Abstand ohne Zuschlag; die Figuren blenden bei 150 m ohnehin aus (`PED_RANGE`).
* **Wer handelt, bleibt mindestens mittel und kommt nie in den Pool:** Rolle nicht „civil“ (Dealer, Kunde, Beamter), Zustand Sturz, Aufstehen,
  K. o., tot, Taumeln, Kampf, Flucht, Drohen, Zielen, Befehl, `watch_player` (schaut dem Spieler nach), verletzt. Eine eingefrorene Figur, die
  plötzlich handelt (Treffer, Stoß), taut im Physikschritt davor auf; `start_ragdoll` und `_begin_stagger` tauen selbst auf.
* **Festgehalten (nie im Pool, einfrieren erlaubt):** Wer telefoniert (`phone_mode`, so stehen Zeugen der Fahndung da: `wanted` hält ihre Figur in
  einer Liste, eine freigegebene Instanz wäre dort ein Skriptfehler) und wer die Marke `keep_live` trägt (`set_meta("keep_live", true)`, für jedes
  System, das eine Figur über Bilder hinweg festhält). `ActorLod.is_pinned`. Eine eingefrorene sitzende Figur taut als Sitzende auf (`Sit`, nicht `Stand`).
* **Aufbauen ohne Hänger:** höchstens eine Figur alle `WAKE_INTERVAL` (0,12 s), nach einem Sprung des Betrachters (Testmenü, Laden, Tod) bis
  zu `WAKE_BURST` mehr je Takt, die nächsten zuerst. Ein Aufbau kostet gemessen 10 bis 11 ms. Mindestens `MIN_LIVE` (6) Figuren bleiben immer
  gebaut (Spielcode und Prüfungen greifen auf `peds.peds[0..5]` zu).
* **Start:** Der Verwalter würfelt alle 30 Orte in immer gleicher Reihenfolge, baut aber nur, was näher als `POOL_IN` am Spieler liegt (und
  die ersten sechs), je drei Figuren pro Bild.
* **Weit weg bei x=3000** (Innenraum eines Ladens): `StreamCells.find_world_view` liefert dann den letzten Punkt in der Welt. Stufen, Pool und
  Fahrzeugkörper schalten beim Betreten nichts um (kein Aufbau-Stoß, nichts verschwindet), und beim Hinaustreten ist alles schon richtig. Die
  Zellen der Welt (Teil A, `find_view`) schalten im Raum wie bisher ab. `TrafficSystem` baut im Raum Fahrzeugkörper weder auf noch ab (nur
  Einsatzfahrzeuge bekommen ihren, die Fahndung hängt eine Markierung daran).

### Ragdoll- und Physik-Budget

* Höchstens `RAGDOLL_MAX` (6) Passanten simulieren zugleich ein Ragdoll; die ältesten gehen sofort in die Liegepose (derselbe Weg wie nach
  `RAGDOLL_MAX_TIME`, also dieselbe saubere Lage oder Aufstehen). Fällt jemand weiter als `RAGDOLL_FAR_STOP` (90 m) vom Betrachter, legt er sich ohne
  Simulation hin.
* Liegende (K. o., tot) jenseits von 90 m werden nach `LIE_FAR_REMOVE` (4 s) weggeräumt (derselbe Weg wie nach 14 s bzw. `DEAD_LINGER`).
* Bewegliche Gegenstände (`PhysProps`) waren schon nur nahe am Spieler echte Körper und schlafen in der Engine ein; Blutflecken (`Gore`) haben eine
  Sichtweite je Art (`GoreBalance.VIS_RANGE`) und rechnen nichts. Beides blieb unverändert.

### Fahrzeuge

`TrafficSim` (reine Daten) rechnet alle Fahrzeuge weiter. Einen Körper mit Meshes bekommt nur, wer näher als `TRAFFIC_BODY_RADIUS` (160 m) fährt;
wer weiter als 185 m (+ `TRAFFIC_BODY_HYST`) weg ist, verliert ihn. Immer mit Körper: Fahrzeuge in der Nähe des Fangs `TRAFFIC_MIN_BODIES` (die 16
nächsten), Wracks, Fahrzeuge mit Warnblinker, Fahrzeuge mit festgehaltenem Fahrer, Einsatzfahrzeuge. Höchstens 2 neue Körper je Physikbild.

### Treffer brauchen keine Knochenformen

Teil A schaltet die Knochenformen der Passanten jenseits von 67 m ab. `impact`, `riders`, `carjack`, `crime`, `weapons`, `shops` und `wanted` lesen
nirgends `PhysicalBone3D` (geprüft in `check_stream2.gd` durch Suche im Quelltext, ohne Kommentare); Treffer von Schüssen, Fahrzeugen, Rädern und
Fäusten gehen über die Kapsel (Ebene 8) und `zone_of`.

## Messwerte (Teil B)

`tools/census.gd`, Abend 18:42 Uhr, alle Systeme, Teil A an. „Vorher“ ist `-- --akteure=0` (Teil B aus, sonst gleich), „Nachher“ Standard.
Die Maschine hatte während der Messung Last (3 bis 6 bei vier Kernen, vier Agenten liefen), darum sind die Millisekunden unzuverlässig;
Zahlen von Knoten, Skeletten, AnimationTrees, aktiven Körpern und Fahrzeugen sind davon unabhängig.

| | Platz am Tor | | Strasse mit Laeden | |
| --- | --- | --- | --- | --- |
| | Vorher | Nachher | Vorher | Nachher |
| Knoten gesamt | 11 288 | 9 838 | 11 536 | 10 152 |
| Figuren in der Welt (Gruppe `pedestrians`) | 52 | 28 (23 im Pool) | 56 | 34 (23 im Pool) |
| Skelette | 65 | 34 | 69 | 45 |
| AnimationTree gesamt / aktiv | 56 / 56 | 32 / 26 | 60 / 60 | 38 / 27 |
| Navigationsagenten | 56 | 32 | 60 | 38 |
| Stufen nah / mittel / fern | – | 10 / 12 / 6 | – | 4 / 19 / 11 |
| Fahrzeugkörper (von 34 bzw. 35) | 34 | 16 | 35 | 18 |
| Physik: aktive Körper | 754 | 449 | 743 | 472 |
| Physik: Paare | 2 089 | 1 808 | 1 362 | 1 200 |
| Physikschritt Mittel (ms, unter Last) | 62 | 44 | 33 | 34 |
| `_process` Mittel (ms, unter Last) | 10,0 | 12,6 | 8,4 | 9,7 |
| Speicher (MB) | 291 | 266 | 293 | 268 |
| Dreiecke im Bild (Schätzung, Mio) | 0,69 | 0,68 | 0,35 | 0,35 |

* Die Haltestelle (dritter Ort) lief im Vorher-Lauf in die Zeitgrenze; Nachher: 43 Skelette, 37 AnimationTrees (26 aktiv), 21 von 35 Fahrzeugkörpern, 470 aktive Körper, 1 556 Paare.
* Die Dreiecke im Bild ändern sich kaum: Figuren jenseits von 150 m waren schon unsichtbar (Teil A); gespart werden Knoten, Skinning-Daten,
  Animation, Navigation und Physik, nicht Zeichenaufrufe.
* **Ladespitzen** (Bilddauer beim Start, `check_stream2`/`census`): Die Spitzen kommen aus einzelnen großen Blöcken: Welt bauen (0,7 s), Spieler und Menüs
  (1,0 s) und die Systeme (je 15 bis 365 ms, `game` 300, `traffic` 270, `tram` 220, `shops` 365, `crime` 260, `life` 345), die vorher alle in einem
  Bild liefen (bis zu 2 s). Seit Teil B laden die Systeme je in einem eigenen Bild (`main._load_systems`); Passanten kommen drei je Bild. Das größte
  Einzelbild liegt danach bei etwa 1,0 s (Welt und Menüs, nicht geteilt: sie gehören dem Weltbau und der Oberfläche, Teilen ist dort eine
  Änderung im Aufbau, die ich ohne Bildvergleich nicht gewagt habe). Messen: `-- --ladezeit=1` druckt die Zeit je Abschnitt.

## Innenräume

Ein Laden-Innenraum wird erst beim Betreten gebaut (`ShopSystem._build_room`, bei x=3000, weit weg von der Welt) und beim Verlassen freigegeben
(`_free_room`, `queue_free`). Einen Cache für den letzten Raum gibt es nicht: der Wiedereintritt kostet nur den Aufbau (Messung in `check_stream2`:
Bauzeit samt zwei Physikschritten, Knoten und Speicher vor, in und nach dem Raum), und die Schwarzblende von 0,35 s deckt ihn zu.
Gemessen (unter Last): erster Eintritt 93 ms, Wiedereintritt 36 ms, der Raum hat +108 Knoten (9 414 -> 9 522), nach dem Verlassen stehen 9 289 (der Raum ist
weg, die Knotenzahl liegt wieder unter dem Stand davor). Der statische Speicher der Engine ändert sich kaum (263 -> 267 -> 266 MB), er gibt nicht sofort zurück.

## Prüfung und Testmenü

* `tools/check_stream2.gd` (Zahlen, kein Bild): Aufbau mit Pool, Stufen als reine Funktion mit Hysterese, Stufen an sieben Figuren in 20 bis 120 m (auch
  hinter der Kamera, Dealer, schaut nach), eingefroren und aufgetaut, Schatten, Treffer an eingefrorener Figur, Ragdoll-Deckel (zehn Stürze, höchstens
  sechs simulieren), ferner Sturz, Liegende weit weg, Pool-Rundlauf (gleicher Look-Seed, gleicher Ort, Gruppe), Handelnde nie im Pool, Fahrzeugkörper nach
  Abstand, Innenraum (Betrachter bleibt in der Welt, nichts umgeschaltet, Knotenzahl sinkt), Speichern und Laden mit Pool, Teil B zur Laufzeit aus und
  an, keine Abhängigkeit von Knochenformen. `-- --aus=1` prüft, dass mit `--stream=0` alles wie vorher ist.
* Testmenü (Gruppe „Leistung“, `ActorLod`): „Akteurstufen und Pool an/aus“, „Akteure: Stand anzeigen“, „Akteure: alle Pool-Figuren aufwecken“; „Streaming
  an/aus“ aus Teil A schaltet Teil B mit.
* `tools/check_stream2_edge.gd` (Randfälle, Prüfung der Prüfung): Zeuge am Telefon 280 m weg bleibt gebaut, Sitzende sitzen nach dem Auftauen weiter,
  Schuss und Drohung an fernen Figuren tauen sofort auf, freigegebene Netze stören die Schatten nicht, Liste und Pool ohne Doppelte und ungültige
  Zahlen, sechs Pool-Runden ohne Knoten- und Waisenzuwachs, Neues Spiel mitten im Pool, Teil B zur Laufzeit aus und an. `-- --ohne=1` läuft ohne
  alle Systeme, `-- --akteure0=1` mit `--akteure=0` (alles gebaut, kein Pool, alle Fahrzeuge mit Körper).
* F3 zeigt die Zeile „Figuren n gebaut · n Pool · Stufen a/b/c · Fahrzeugkörper n“.

## Bekannt und offen

* Ferne Figuren folgen ihrem Weg in der Geschwindigkeit wie vorher; ein Datensatz im Pool steht still, bis er wieder gebaut wird (er liegt über 145 m weit
  weg und ist unsichtbar). Ein Weiterlaufen der Datensätze auf dem Navigationsnetz („Zeitsprung“) fehlt.
* Ein Haufen aus zehn gleichzeitigen Ragdolls lässt gelegentlich eine Figur durch den Boden fallen (tiefstes y bis −6 m). Das passiert in der Probe
  mit Teil B an und aus gleich oft und liegt an der Ragdoll-Physik (`ragdoll.gd`), nicht an der Stufenleiter.
* Welt bauen und Menüs beim Start sind je ein Bild (0,7 und 1,0 s); siehe Ladespitzen.

# Teil C: Einbruch auf 15 Bilder je Sekunde (20.12.2026)

Rückmeldung des Spielers: Auf einer RTX 5070 fiel das Spiel auf etwa 15 FPS, sobald viel los war (viele Leute an einer Stelle,
Schüsse in eine Menge, nach einem Unfall, Stau). Die Grafikkarte war es nicht: Mit Lavapipe gemessen braucht das Zeichnen rund
2,5 ms CPU (etwa 640 Draw Calls plus 900 für Schatten). Es war die **Physik in einer Todesspirale**: Ein Physikschritt kostete
bei viel Betrieb 15 ms und mehr, Godot holt verpasste Schritte nach (bis zu 8 je Bild), jedes Bild wurde länger, also mussten noch
mehr Schritte nachgeholt werden. Bildzeit ≈ R / (1 − 60·P); ab P ≈ 15 ms landet man genau bei 15 FPS.

## Was geändert ist

- **Jolt statt Godot-Physik** (`project.godot`, `3d/physics_engine="Jolt Physics"`): halbiert die Physikzeit. Unterschiede, die
  aufgefangen werden mussten: Jolt legt Körper früher schlafen (`jolt_physics_3d/simulation/sleep_velocity_threshold=0.1`, sonst
  rollt eine Flasche ewig), schiebt Körper nicht über eine CharacterBody an (der Schubs in `phys_props.gd` greift deshalb beim
  Rennen auf Hüfthöhe an: `PUSH_HIT_HEIGHT`, `PUSH_HIP_Y`, `PUSH_TIP_SPEED` in `balance.gd`, sonst kippt keine Tonne) und
  übergeht bei `test_move` einen Körper ganz, den die Kapsel am Start schon berührt (das Rettungsnetz prüft deshalb zusätzlich mit
  einem Überlappungstest am Ziel, `SafetyNet._blocked`).
- **Höchstens 3 Physikschritte je Bild** (`common/max_physics_steps_per_frame=3`): Bricht die Spirale. Wird es eng, läuft die
  Welt kurz langsamer statt das Bild einzufrieren.
- **Passanten** (`pedestrian.gd`): Wer steht, ruft `move_and_slide` nur jeden 8. Schritt (`_slide`, `STILL_SLIDE_EVERY`); das
  Sichtbare (Blick, Ebenen, LOD, `figure_life`) rechnet nur einmal je Bild mit der aufgelaufenen Zeit, nicht in jedem
  Physikschritt; Animationen der Stufen rücken versetzt vor (`lod_tick` aus dem Seed), nicht alle im selben Bild.
- **Zufallspunkte im Netz** (`scripts/nav_points.gd`, `NavPoints`): Dreiecke nach Fläche gewichtet, einmal vorbereitet.
  `NavigationServer3D.map_get_random_point` kostete je Aufruf rund 0,5 ms (ped_manager, Kunden, Straßenmenschen, Tauben).
- **Figuren bauen** (`person_model.gd`): Nur die erste neue Figur je Bild baut alle drei Stufen; die anderen zeigen auf Stufe 1
  und 2 erst das volle Netz und bekommen die groben Stufen nach und nach (`FULL_BUILDS_PER_FRAME`, `LOD_BUILDS_PER_FRAME`;
  seit Auftrag 56 gilt das für jede Figur, eine Stufe je Bild).
- **Ragdolls**: Schlüsselhaltungen (`pose_lib.gd`, `key_poses`) und die Zuordnung Knochen → Körper (`ragdoll.gd`, Meta `pb_map`)
  werden einmal gerechnet statt bei jedem Sturz.
- **Beulen** (`car_damage.gd`): `rebuild` biegt nur Punkte vor und hinter den Achsen neu, `dent` überspringt Flächen, deren
  Hülle nicht im Radius liegt, und `vehicle.gd` baut nach einem Aufprall nur einmal neu: 7–9 ms → rund 2 ms je Beule.

## Messen

- `tools/perf_stress.gd`: Lagen `ruhig`, `menge` (40 Leute um den Spieler), `schuesse` (25 Treffer), `crash`, `stau`, `beule`,
  `bau`; dazu `--frames=n`, `--lagen=a,b`, `--bestand` (Physik-Inventar), `--bild` (Render-Werte, braucht Vulkan, z. B. Lavapipe
  unter xvfb). `--fixed-fps 60` misst das normale Spiel, `--fixed-fps 20` den Notbetrieb mit drei Schritten je Bild.

  ```bash
  godot --headless --path godot --fixed-fps 60 --script tools/perf_stress.gd -- --lagen=menge --frames=300
  ```
- `tools/gd_profile.py`: Skript-Profiler über das Debugger-Protokoll (Top-Funktionen, schlimmste Bilder, `--native` für
  Physik und Server).

  ```bash
  python3 tools/gd_profile.py --native --top 40 --last 290 -- godot --headless --path . --fixed-fps 60 --script tools/perf_stress.gd -- --lagen=menge --frames=300
  ```

## Messwerte (Cloud-CPU, ms je Bild, vorher → nachher)

| Lage | 60 Bilder/s | Notbetrieb (20) |
|---|---|---|
| ruhig | 14,5 → 6,3 | 36,8 → 14,6 |
| menge | 25,4 → 12,1 | 68,3 → 22,5 |
| schuesse | 20,9 → 10,5 | 57,1 → 22,2 |
| crash | 20,3 → 10,7 | |
| stau | 16,1 → 9,3 | |

Die Cloud-CPU ist deutlich langsamer als ein Spielrechner; entscheidend ist das Verhältnis und dass die Spirale weg ist.
Offen: Am echten Rechner mit Bildschirm ist nichts davon gemessen.

---

# Teil D: Polizei, Regen und Abend (Auftrag 56, Strang `tempo`, 21.12.2026)

Rückmeldung des Spielers: Es ruckelt, wenn viel Polizei kommt, und der Regen kostet Bilder.

## Ursachen und Lösungen

* **Jeder Beamte wurde beim Aussteigen gebaut** (rund 12 ms in zwei Bildern, drei auf einmal bis 60 ms). Jetzt steht ein **Vorrat** fertig im
  Baum (`scripts/wanted/figure_reserve.gd`): 12 Beamte, 4 Sanitäter, 2 Feuerwehrleute, dazu einige Straßenmenschen und Fahrgäste.
  Wer dort steht, ist unsichtbar, rechnet nicht, hat keine Kollision und zählt nirgends mit. `take` kostet unter 1 ms, `give` nimmt
  Unverletzte zurück, Lücken werden in Schritten nachgebaut (`RESERVE_STEP_FRAMES`), während einer Jagd erst unter `RESERVE_LOW`.
* **Körper aus der Grafikkarte zurückgelesen:** `SurfaceTool.append_from` und `surface_get_arrays` holen ein Mesh von der Karte, die dafür
  leerlaufen muss. Eine Figur tat das bis zu hundertmal. `PersonModel` hält die Teile jetzt im Arbeitsspeicher (unter Lavapipe 7,3 → 1,8 ms
  je Figur), `CarDamage` liest jedes Automodell nur einmal. **Regel: im laufenden Spiel nie `surface_get_arrays`/`append_from` auf Meshes
  der Karte.** Ohne Grafikkarte (`--headless`) misst man diesen Posten kaum.
* **Der erste Einsatzwagen** rechnete Sirene, Dachmaße und Lack im Spiel aus: `TrafficSystem._build_templates` baut beim Laden je Art aus
  `EM_MODEL` eine versteckte Vorlage. Eine neue Art (Mannschaftswagen) kommt damit von selbst dazu.
* **Aufträge der Verfolgung reihum** (`ORDER_PERIOD`): jeder weiter alle 0,3 s, aber nicht alle im selben Bild. Blaulichter strahlen ab 55 m
  die Umgebung nicht mehr an (`LIGHT_FADE_FROM`).
* **Straßenmenschen** flohen vor den Schüssen und wurden alle zwei Sekunden ersetzt (40 neue Figuren in 50 s, über 50 zugleich). Jetzt Pause
  (`PEOPLE_SCARED_PAUSE`), Geflohene zählen im Budget mit.
* **Himmel:** `DayNight.apply` setzte jedes Bild alle Himmelsfarben und drehte die Sonne; Godot rechnete darum in jedem Bild die Spiegelung
  des Himmels neu. Jetzt nur in Schritten, die man nicht sieht (`SKY_STEP`, `SUN_STEP`), und in einem Bild statt in acht
  (`Sky.PROCESS_MODE_REALTIME`). Allein gemessen (Lavapipe, Rechenzeit aller Fäden): 390 ms je Bild vorher; jetzt rund 270 ms, aber nur in
  jedem 20. bis 30. Bild.
* **Regen:** ein festes Netz, das der Vertex-Shader bewegt (`docs/leben.md`), statt eines Teilchensystems.
* **Boden:** `ALPHA` steckt nur noch im Shader der Farbstriche (`ground_marking.gdshader`). Vorher rechnete der Boden im Tiefen- und
  Schattendurchgang die volle Rechnung mit. Nässe und Pfützen werden nur bei Änderung gesetzt.
* **Aufwärmen:** Stellvertreter übernehmen `material_override`, Materialien je Fläche und das Skelett.

## Mehr Beamte je Wagen, neue Arten

`OFFICER_RESERVE` = `OFFICERS_MAX` minus die zwei der Streife halten. Neue Gruppe: `patrol.reserve.add_kind(art, eltern, zahl, aussehen, seed, dress)` beim
Laden, dann `take(art, ort)` und `give(figur)`. Ist der Vorrat leer, wird sofort gebaut (langsamer, aber richtig). Wer Figuren aus dem
Vorrat in Listen führt, hört auf `returned`.

## Messwerte

`tools/perf_stress.gd -- --lagen=ruhig,stern5 --frames=600 --polizei_frames=3000 --ausreisser=6`, Rechenzeit des Hauptfadens in ms (kein
Zeichnen), alter und neuer Stand nacheinander auf einem stark belasteten Rechner. „Ruhig“ zeigt, wie weit die Läufe streuen.

| Lage | Mittel | 99 % | Schlimmstes |
|---|---|---|---|
| ruhig | 8,5 → 9,7 | 20,6 → 24,4 | 32,1 → 42,5 |
| Stern 3 | 10,2 → 10,5 | 18,7 → 18,3 | 32,9 → 30,6 |
| Stern 5 | 16,9 → 11,7 | 36,8 → 19,9 | 72,9 → 41,4 |

Was an Stern 5 noch herausragte, waren drei Fahrgäste auf einmal; die kommen seither auch aus dem Vorrat. Einzelne Nachbauten bleiben
(eine Figur, 10 bis 20 ms auf diesem Rechner). Nur an einer echten Grafikkarte messbar: Bildrate, Wirkung des Zurücklesens und der Pipelines.

Prüfung: `tools/check_perf_police.gd` (zählt statt zu stoppen: Bauten, Sichtstrahlen, gesetzte Werte). Regen allein: `tools/shot_rain.gd`.

# Teil E: Große Karte (Auftrag 56)

Die Karte ist fünfmal so groß wie vorher. Damit Ladezeit und Bilder nicht mitwachsen:

- **Bauen nach Bedarf:** Möbel, Fassadenteile, Schaufenster und Bäume melden sich mit `StreamCells.add_lazy(pos, Callable)` an. Gebaut wird
  beim Laden nur, was näher als `LAZY_NOW` liegt, der Rest erst, wenn seine Zelle in Sicht kommt, höchstens `LAZY_BUDGET_MS` je Bild
  (`stream_balance.gd`). Prüfungen, die alles brauchen, rufen `flush(true)`.
- **Körper je Zelle:** Ein `StaticBody3D` mit tausenden Formen rechnet sich bei jedem Abschalten einer Form neu (das erste Bild hing
  10 s). `cell_body` und `split_body` legen je 64-m-Zelle einen eigenen Körper an. Häuser haben nur noch Prismen, kein Trimesh.
- **Boden:** `WorldBounds.MAX_EDGE` 8 statt 4 m (unter Jolt genug, `check_bounds`: 2400 Läufe ohne Falle).
- **Gehwegnetz:** Die Fläche fürs Backen lässt Höfe und Baumstämme aus. `NavPoints.closest` sucht den nächsten Netzpunkt in einem 8-m-Raster
  statt über alle Flächen (Server: über 1 ms je Aufruf). Im Spiel immer `NavPoints.closest`, nie `map_get_closest_point`.
- **Um den Spieler:** Verkehr, Passanten, Streifen und Verstärkung verteilen sich um den Spieler, ihre Zahl ist gleich geblieben.
- **Wegsuche:** Der Server geht je Suche alle Flächen des Netzes durch. Die große Karte hatte 15 300 statt 4 800 Flächen, eine Suche kostete
  1,0 statt 0,3 ms. Gröbere Kanten in `bake_navmesh.gd` (8 100 Flächen) bringen sie auf 0,5 ms.
- **Wege über die Straße:** Mit Fahrbahn und Gleisen sind es 13 400 Flächen. Eine Suche mit Ziel kostet 1,1 bis 1,2 ms, eine auf dem Gehweg 0,65 bis
  0,75 ms (der Server geht beide Male alle Flächen durch), die längste 3 ms. Dafür sucht `go_to` nicht neu, solange das Ziel am selben Platz
  steht. Die Bildzeit blieb gleich (`perf_stress.gd`, je dreimal im Wechsel: „ruhig“ 8,9 zu 8,5 ms, „menge“ 14,8 zu 14,8 ms).
- **Kulisse:** Häuser hinter dem Rand und Gegenufer je Himmelsrichtung ein Netz; Straßenschilder je Zelle ein Zeichenaufruf bis 75 m.
- **Woraus „ruhig“ besteht** (`perf_stress.gd`, ein System allein gegen keines): ohne Systeme 3,9 ms, Verkehr allein 5,7, mit Bahn und Straßenleben 7,1, alles
  zusammen 10 bis 12 ms. Der Mehrverbrauch der großen Karte war zum größten Teil Streuung des Rechners: abwechselnd gemessen lagen der Stand vor dem
  Umbau bei 11,3 ms und die große Karte bei 12,0 ms. Echt war die Wegsuche (siehe oben), sie ist halbiert.

# Teil F: Wieder so schnell wie vor der großen Karte (Auftrag 56, Strang `leistung2`, 22.12.2026)

Bezug ist der Stand 2a34c057 (kleine Karte, weniger Systeme). Gemessen wird die Rechenzeit des Hauptfadens mit `tools/perf_stress.gd`, abwechselnd
Bezug und Stand. **Eine Bildrate steht hier nirgends:** Es gibt auf dem Messrechner keine Grafikkarte.

## Was die langen Bilder waren

- **Animationen:** `loop_mode` wurde bei jeder neuen Figur neu gesetzt, auch auf denselben Wert. Godot verwirft dann die Zwischenspeicher **aller**
  AnimationTrees: 40 bis 60 ms in dem Bild, in dem jemand entsteht. Nur noch setzen, wenn sich der Wert ändert (`ped_anim.gd`, `person_model.gd`).
- **Voraussage der Bahn:** Alle Züge rechneten im selben Bild. Jetzt reihum, ferne Züge seltener (`tram_sim.gd`).
- **Verkehr:** Ein Rechenschritt (25 je Sekunde) lag ganz in einem Bild. `traffic_sim.begin_step/drive_some/finish_step` rechnen ihn über zwei Bilder
  verteilt vor; gezeichnet wird zwischen dem letzten und dem fertigen Schritt.

## Was das Mittel gesenkt hat

- **Skelette:** Aufsätze (Blick, Arme) liefen doppelt. Jetzt einmal je Bild (`Pedestrian._update_lod`), außerhalb des Blicks jedes sechste Bild.
- **Ferne Geher:** Ab 14 m prüft nur jeder dritte Physikschritt gegen Wände (`GLIDE_EVERY`), dazwischen gleitet die Figur geradeaus weiter. Eingefrorene
  ferne Figuren rechnen jeden vierten Schritt (`FAR_EVERY`). Wer getroffen wird oder handelt, rechnet sofort wieder voll.
- **Listen statt Suchen:** Marker, Wegwerf-Tüten, Ladenfronten und Leute vor einem Wagen werden vorsortiert.

## Zeichnen

- **Verdeckung:** `tools/build_occluders.py` legt in jedes Haus einen Quader (`data/occluders.bin`), dahinter wird nichts gezeichnet. Nach jeder Änderung an der
  Welt neu bauen. `-- --verdeckung=0` schaltet sie ab.
- **Schatten** zeichnen die groben Stufen der Möbel, Bäume und Autos; das Bild selbst ist gleich geblieben.
- **Grafikstufen** (`scripts/graphics_level.gd`): Hoch, Mittel, Niedrig oder Automatisch im Pausenmenü. Prüfung `tools/check_graphics.gd`. F3 zeigt die Stufe.

## Laden

- **Häuser und Baumstämme** bekommen ihre Körper erst, wenn ihre Zelle Kollision braucht (`StreamCells.add_lazy_shapes`): 5 000 Knoten und eine halbe Sekunde weniger.
- **Bodenkollision** rechnen andere Fäden (`WorldBounds.clean_ground_start`), der Hauptfaden baut derweil Spieler und Menüs.
- **Griffe der Hände** merkt sich `GripStore` in `user://griffe.bin` unter einer Prüfsumme aller Eingaben. Der erste Programmlauf rechnet sie (rund 0,5 s).
- Laden dauert trotzdem noch länger als im Bezug, weil acht Systeme dazugekommen sind (Werte unten).

## Regeln

- `loop_mode`, Sichtbarkeit und Text nur setzen, wenn sich der Wert ändert.
- Was alle paar Schritte für viele gerechnet wird, bekommt einen Versatz je Figur oder Fahrzeug, nie alle im selben Bild.
- Feste Körper abseits des Spielers über `StreamCells`, nie die ganze Karte auf einmal.

## Messwerte (Endmessung 22.12.2026, zwei Runden im Wechsel, ms Rechenzeit des Hauptfadens, Mittel / 99 % / längstes Bild)

| Lage | Bezug 2a34c057 | Stand |
|---|---|---|
| ruhig | 8,3 / 21,9 / 45,2 | 7,2 / 11,2 / 16,6 |
| Menge | 15,4 / 28,5 / 124,5 | 12,1 / 18,4 / 25,5 |
| Schüsse | 15,8 / 30,9 / 54,9 | 11,1 / 19,4 / 26,1 |
| Stau | 14,8 / 27,1 / 43,0 | 10,1 / 15,8 / 17,7 |
| Stern 5 | 13,9 / 28,9 / 53,3 | 12,2 / 22,1 / 29,9 |
| Regen | 12,5 / 24,2 / 66,8 | 12,4 / 23,2 / 40,6 |
| Nacht | 10,9 / 19,3 / 28,2 | 11,3 / 18,9 / 23,1 |
| Fahrt | 8,8 / 23,2 / 116,2 | 10,3 / 18,6 / 25,2 |

Laden: 3,8 s, 9 300 Knoten, 267 MB im Bezug; 4,9 bis 5,9 s, 15 800 Knoten, 457 MB im Stand.

## Auf Threads warten (Auftrag 66)

Der Hauptthread wartet nur über `PoolWait.done(task)` (`scripts/pool_wait.gd`), nie direkt mit `WorkerThreadPool.wait_for_task_completion`. Aufgaben mit niedriger Priorität laufen nacheinander, und der Raumbau der Läden
braucht den Hauptthread: Wartet der auf eine Aufgabe dahinter, friert das Spiel ein. So blieb vorher etwa jedes dritte Beenden in `check_front_things` stehen; danach keiner von 15 Läufen.

# Teil G: Ruckler, Einfrierer und Messfahrt (Auftrag 67, 24.12.2026)

Gemessen wird nur Rechenzeit des Hauptfadens ohne Bild (`--headless`) und die Zahl der Zeichenaufrufe. Eine echte Bildrate hat hier niemand gesehen; dafür gibt es die Messfahrt.

## Was die langen Bilder waren

- **Karosserie:** Jeder Treffer baute das Netz des Autos neu, bei einer Explosion mehrmals je Bild und für alle Autos zugleich. `CarDamage` merkt sich jetzt nur noch, dass das Netz veraltet ist,
  und `show_on(body_mi)` zeigt es im nächsten Bild (höchstens 4 ms je Bild, mindestens ein Auto). **Nie `body_mi.mesh = car_damage.mesh` im laufenden Spiel**, immer `show_on`.
- **Streifenwagen:** `CarModels` maß Dach und Seiten für Blaulicht und Schrift bei jedem Wagen neu, jetzt einmal je Modell.
- **Flucht:** Ein Fliehender suchte sieben Wege in einem Schritt, eine Gruppe alle zugleich. Jetzt sucht je Physikschritt nur einer einen Weg; bis dahin läuft er geradeaus weg.
- **Bahn:** Aussteigende entstehen nacheinander, je Schritt einer.
- **Zellen** planen auch nach 16 m Strecke neu (`REPLAN_DIST`), nicht nur alle 0,2 s.

## Einfrieren beim Wechsel der Grafikstufe

Entstand gerade ein Laden im Hintergrund und wechselte die Stufe, blieb das Bild für immer stehen: Die Engine wartete auf den Hilfsfaden (Shader), der auf den Hauptfaden (Netze).
**Ein Auftrag im Hintergrund, der Netze, Texturen oder Materialien anlegt, startet mit `PoolWait.add`**; `GraphicsLevel.apply` ruft vorher `PoolWait.quiet()`. Prüfung in `check_messfahrt`.
Die Automatik ändert außerdem die Weichheit der Schatten nicht mehr, denn das baut mitten im Spiel alle Shader neu. Wer die Stufe selbst wählt, bekommt sie weiterhin.

## Messfahrt

System `messfahrt`: Pausenmenü › Messfahrt, oder `-- --messfahrt` (`=alle` vergleicht die drei Stufen). Vier Orte (Platz am Tag, Platz nachts im Regen, Severinstraße, Fahrt mit 100 km/h), danach Bilder je Sekunde,
langsamstes Prozent, längstes Bild und Ruckler auf der Seite, in `user://messfahrt.txt` und in der Zwischenablage. Danach ist alles wie vorher. Prüfung `check_messfahrt`.

## Werkzeuge

- `perf_stress.gd`: neue Lagen `severin`, `regennacht`, `schlaegerei`, `wohnung`, `hof`, `stand` (`--stand=boss`), `strasse` (100 km/h auf echten Straßen), `dauer` (`--minuten=15`); `--ausreisser=8` nennt die längsten Bilder.
- `bench_render.gd`: Zeichenaufrufe und Dreiecke je Ort, Stunde und Stufe (braucht ein Bild; je Lauf eine Stufe). `bench_parts.gd`: einzelne Rechnungen.

## Messwerte (ms, Mittel / 99 % / längstes Bild, zwei Runden im Wechsel gegen main)

| Lage | main | mit Teil G |
|---|---|---|
| Explosion | 11,6 / 21,4 / 91,7 und 9,6 / 17,4 / 54,2 | 9,5 / 15,4 / 30,8 und 9,1 / 16,0 / 28,1 |
| Fünf Sterne | 12,2 / 23,2 / 45,0 und 10,7 / 19,3 / 34,0 | 11,3 / 17,0 / 27,8 und 10,6 / 16,4 / 19,2 |
| Severinstraße | 10,5 / 25,2 / 86,5 und 9,9 / 23,0 / 83,4 | 10,6 / 21,2 / 67,0 und 10,5 / 23,2 / 62,6 |
| Straße, 100 km/h | 7,0 / 14,0 / 49,2 und 6,9 / 13,8 / 43,8 | 6,6 / 13,1 / 50,5 und 7,1 / 13,7 / 34,2 |

Schlägerei, Wohnung, Ladezeit (rund 8 s) und Speicher (rund 940 MB) sind gleich geblieben. Dauerlauf 15 Minuten: Von Minute 1 bis 15 blieb der Speicher zwischen 1063 und 1076 MB, die Zahl der Knoten zwischen 27 800 und 28 600; nichts wächst.

Grafikstufen am Platz, 13 Uhr (Software-Zeichner, 320 × 180, nur untereinander vergleichbar): Hoch 837 ms, Mittel 653 ms (78 %), Niedrig 237 ms (28 %). Zeichenaufrufe samt Schatten 1539, 1405 und 832,
Dreiecke 1,05, 1,04 und 0,64 Millionen. Die Schatten sind bei Hoch fast zwei Drittel der Aufrufe.

## Verworfen und offen

- Feineres Raster in `finds_ground.gd`: Aufbau dreimal so lang, kaum schneller. Umkreis-Vorprüfung im Verkehr (`_obstacle_speed`, `_hits`): kein Gewinn, mit beiden Teilen 8 % langsamer.
- `check_traffic` liegt je Lauf zwischen 1,27 und 1,63 ms (Grenze 1,5), in main genauso: Der Verkehr ist nicht schneller geworden. `check_shops` hält die Bauzeit (unter 80 ms) allein ein, neben anderen Läufen nicht.
- Offen: Speicher und Ladezeit, lange Bilder in der Severinstraße und bei 100 km/h, Kompilieren von Shadern beim ersten Schuss (hier nicht messbar).
