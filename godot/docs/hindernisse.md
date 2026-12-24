# Hindernisse (Auftrag 63, System `obstacles`)

Nichts am Straßenrand ist Luft: Abgestellte Räder, E-Roller und Mopeds lassen sich klauen und fahren, vor dem Auto fallen sie um und fliegen weg,
Leichtes geht unter dem Auto kaputt und hält es nie auf, Laternen und Schilder verbiegen, knicken oder reißen je nach Tempo, und Leute gehen um alles herum.

`-- --obstacles=0` schaltet das System ab.

## Was steht wo und wer stößt daran?

Ebenen: 1 = feste Welt, 32 = bewegliche Gegenstände, 128 = Festes aus dem Kleinleben (`FindsChunks.STREET_LAYER`, damit auch das Rad des Spielers daran hält).

| Ding | Ebene | Auto des Spielers | Spieler, Rad | Leute |
|---|---|---|---|---|
| Laterne | 1 | unter 32 km/h Delle und schief, darüber Knick, schnell reißt sie ab | fest | gehen herum |
| Abfalleimer | 1 | knickt, schnell reißt er ab, Müll fällt heraus | fest | gehen herum |
| Briefkasten | 1 | Delle, Knick oder Abriss, Briefe fallen heraus | fest | gehen herum |
| Straßenschild | 1 (vorher ohne Körper) | knickt immer, schnell reißt es ab; die Tafel gehört zum Stoßkörper (`Poles._plate`), sonst kreiselt die Stange sekundenlang auf der Spitze | fest | gehen herum |
| Baum mit dickem Stamm, Litfaßsäule | 1 | immer fest, mit Spuren (`anprall.md`) | fest | gehen herum |
| Poller, Bank, Fahrradbügel, Parkautomat, Schaltkasten, Pflanzkasten, Glascontainer (seit Auftrag 69) | 1 | neigen, knicken oder reißen je nach Tempo (`BREAK`) | fest | gehen herum |
| Mülltonne, Blumenkübel | 32 | werden weggestoßen | verschiebbar | gehen herum |
| Fahrrad, E-Roller, Moped am Rand | 32 + 128 | gehen kaputt und werden überrollt | fest, mit **E** zu klauen | gehen herum |
| Container, Absperrgitter, Sofa, Regal, Einkaufswagen und ähnliches | 32 + 128 | werden weggestoßen | fest | gehen herum |

Verkehrsautos fahren auf ihren Spuren und weichen nur dem aus, was auf der Fahrbahn liegt (`road_obstacles`); an Dingen auf dem Gehweg kommen sie nicht vorbei.

## Klauen

Hinweis zu Fuß bis 2,3 m vor dem Rad: „E  Fahrrad klauen“, „E  E-Roller klauen“, „E  Moped klauen“, „E  Motorrad klauen“. Danach gehört es dir („E  Aufsteigen“,
Marke `own`, steht im Spielstand). Beim ersten Aufsteigen gehen die Ereignisse `bike_stolen` und `crime` mit der Art `bike_theft` hinaus: Zeugen melden es
wie einen kleinen Autodiebstahl. Fahrer im Verkehr: „E  Runterziehen“ kommt jetzt schon, wenn man in ihre Richtung steht, genau zielen muss man nicht mehr. Aufs Rad kann man, sobald
es nur noch langsam rutscht.

Moped: Art `moped` in `TwoWheeler.SPECS`, 45 km/h. Das Modell baut `tools/build_moped.py` (`assets/vehicles/moped.glb`): Teile zum
Fahren und dasselbe noch einmal als ein Netz (`parked`) für den Straßenrand. Abgestellte Roller stehen als eigene Netze neben dem Netz der Zelle
(`FindsModels.moped_node`), der Lack (sechs Farben) kommt fest aus dem Ort und bleibt beim Aufsteigen. **Achsen, Griffe, Trittbrett und Sitz stehen in
`build_moped.py` und in `TwoWheeler.SPECS`: immer beide ändern**, danach `--import`. Bilder in Sekunden: `tools/shot_moped.gd` (`--fahrer=1`).

## Umfahren

* Räder am Rand sind feste Bilder. Kommt das Auto des Spielers nah (`LOOSE_LEAD`), wird ein schlafender Körper daraus (`FallenBike.stand`). Blieb er unberührt,
  wird er 9 m hinter dem Auto wieder zum Bild. Umgefallene Räder kann man aufheben.
* Alles Weitere steht im nächsten Abschnitt.

## Kaputt (Auftrag 65)

Regel: **Leichtes hält kein Auto auf.** Räder, Roller, Möbel, Tonnen liegen auf Ebene 32, die ein Auto nicht sieht. Es kann daran weder springen noch sich verdrehen noch hängen.
Was der Fahrer merkt, rechnet das Spiel aus Gewicht und Tempo: etwas Tempo weg, kleine Delle, Ton, Funken und ein Ruck je Achse (`Vehicle.jolt`, bewegt nur das Bild).

| Datei (`scripts/obstacles/`) | Aufgabe |
|---|---|
| `run_over.gd` | Leichtes vor und unter Fahrzeugen: treffen, Wrack, platt, Behälter öffnen, Ruck je Achse; dasselbe für Verkehr, Bus und Polizei |
| `poles.gd` | Masten: Delle (`bump`), Knick (`kink`), Abriss (`break_pole`), langsam umdrücken (`press`), wieder aufstellen (`mend`) |
| `wreck_mesh.gd` | Netze schneiden: gezackter Bruchrand, Kabel, Knick, Delle, verbogene Rahmen. Entsteht aus dem heilen Modell, es gibt keine zweiten Modelle |
| `wreck_fx.gd` | Funken, Kurzschluss, Scherben, Müll und Briefe, Töne (`assets/audio/wreck/`, gebaut mit `tools/build_wreck_audio.py`) |

* **Räder und Roller** (seit Auftrag 66): Treffer nur, wenn das gezeichnete Blech das Rad berührt, danach je nach Tempo, Stelle und Richtung ein anderer Schaden: `docs/kontakt.md`. Ab `WRECK_SPEED`
  (3 m/s) ist es ein Wrack, das niemand mehr aufheben kann. Räder mit Fahrer im Verkehr wirft `_check_rams` ab, ebenfalls erst bei Berührung.
* **Masten:** `BREAK` nennt je Art die Tempi `dent`, `kink` und `tear`. Es bleibt immer ein Stumpf, bei Laternen mit Kabeln. Beim Knick hängt der Mast am Stumpf und liegt als Hindernis da,
  Autos rumpeln darüber (`ridges`). Das Licht flackert und geht aus, das Lampenglas splittert. Ereignis `pole_broken` mit `stage`. Nach zweieinhalb Minuten oder 150 m weit weg steht er wieder.
* **Verkehr** wartet `LIE_BLOCKS` (5 s) vor einem liegenden Rad, dann fährt er darüber.

**Neue Dinge anmelden** (nur Daten in `obstacles_balance.gd`): `FLAT` = Art und Resthöhe, wenn ein Auto darüber rollt; `SPILL` = Behälter und was herausfällt (Teile aus
`finds.glb`); `BREAK` = etwas Festes mit Fuß im Boden. Der Name ist die `kind` des Körpers (`PhysProps.PropBody`).

Prüfung `tools/check_run_over.gd` (18 Arten, 10 bis 120 km/h, mittig und in der Radspur, `--was=`, `--tempo=`, `--wagen=`; `--was=verkehr` für Autos des Verkehrs). Bilder in Sekunden ohne die Stadt:
`tools/shot_wreck.gd -- --out=<Ordner> --was=lantern,scooter --kmh=15,40,80`.

## Leute gehen außen herum

`WalkBlocks` ist ein Raster aus runden Hüllen, `Pedestrian` fragt vor jedem Schritt `steer`. Das Wegenetz bleibt unverändert. Kommt jemand 0,5 s nicht voran
(Hauswand auf dieser Seite), geht er 3 s lang andersherum. Hauswände und parkende Autos stehen nicht im Raster: Wählt jemand die Seite, rechnet `_walled` den Bogen um
das Hindernis aus und fragt mit höchstens vier Strahlen, ob dort Platz für Körper und Schulter ist. Ist nur eine Seite offen, nimmt er die (vorher lief er zwischen Rad und Wand in die Ecke). Dinge direkt am Ziel zählen nicht (sich auf die Bank setzen, die Tonne durchsuchen). Im Kampf gilt es nicht.

### Vor den Läden (Auftrag 69)

Leute mit Ziel liefen gegen Tische, Auslagen und Schirme: Das Wegenetz kennt sie nicht, und sein Weg führt oft mitten hindurch. Vier Dinge greifen jetzt ineinander:

| Was | Wo |
|---|---|
| **Anmelden:** Alle 0,2 s wird gefragt, was in 45 m gerade wirklich dasteht (Auslagen, Schirmfüße, Säcke, Kartons, dazu wie bisher Tische und Stühle). Umriss am Boden aus dem Netz gemessen, je Art einmal beim Laden. **Niemand muss sich abmelden:** Ist etwas ausgeblendet, umgestoßen, weggetragen oder hereingeräumt (`hausleben`), fehlt es beim nächsten Mal von selbst | `front_blocks.gd` |
| **Riegel:** Lücken unter 0,8 m zwischen zwei Dingen oder zur Hauswand gelten als zu (`WALK_GAP`). Eine Terrasse wirkt so wie ein einziges Hindernis | `FrontBlocks._close_gaps` |
| **Nur das wirkliche Ziel ist ausgenommen.** Vorher zählte nichts, was den nächsten Wegpunkt umgab, und solche Punkte liegen auch mitten in einem Aufsteller | `WalkBlocks.steer`, `WalkDetour.target_of` |
| **Umweg:** Wer 1,8 s kaum vom Fleck kommt, seinem Ziel 4 s nicht näher kommt oder auf einen verstellten Wegpunkt zuläuft, bekommt einen Weg auf einem kleinen Raster (17,6 m, Zellen 0,4 m, sonst 11 m mit 0,25 m). Gefragt wird die Physik; Straße ist teuer, das Gleis zu. Immer nur einer zugleich, höchstens 0,5 ms je Schritt | `walk_detour.gd` |

Dazu ein Fehler in `pedestrian.gd`: Zwei Gäste, die eng am Tisch sitzen, bekamen von der Ausweichrechnung eine Fluchtgeschwindigkeit von 7 m/s, und draußen blieben alle vor diesem Phantom
stehen. Wer steht, sitzt oder einem eigenen Weg folgt, meldet jetzt sein wirkliches Tempo.

Prüfen: `check_obstacles -- --teil=laeden --von=1/3` (bis `3/3`). Leute gehen auf jede sechste Auslage, jeden Tisch und Schirm dieser Reihe zu, von beiden Seiten. `--nummer=36,216` nimmt einzelne Orte, `--spur=1` zeigt Verlauf und Lageplan,
`--ohne=1` lässt Anmeldung und Umweg weg. Offen: Lange Terrassen kosten bis zu 20 s Umweg, weil jemand erst hineinläuft, bevor er umplant.

## Poller vor dem Severinstor

In den Weltdaten fehlte die Reihe. `WorldBuilder.GATE_ROW` stellt sie beim Laden auf (25 Poller, alle 1,5 m bei z = 15). Die Durchfahrt des Tors dahinter bleibt frei.

## Prüfen

```
godot --headless --path godot --fixed-fps 60 --script tools/check_obstacles.gd -- --teil=auto --von=1/3      # Auto gegen jede Art, 18 und 61 km/h
… --teil=leute        ein Passant geht geradewegs auf jede Art zu
… --teil=klauen       jede Art klauen, fahren, absteigen; drei Fahrer im Verkehr herunterholen
… --art=lantern,moped --spur=1     einzelne Arten mit Verlauf, bei Leuten dazu ein Lageplan (H = Wand, o = `WalkBlocks`, X = beides, * = Ziel)
… --orte=8            acht Standorte je Art statt einem, findet enge Stellen
xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 640x360 --script tools/shot_obstacles.gd -- --out=<Ordner> --was=laterne
```

Die Prüfung sucht sich ihre Orte selbst. Ein Ort zählt nur, wenn das Ding dort noch steht (ein früherer Lauf kann den Kübel daneben mitgenommen haben), beim Klauen kein anderes Zweirad näher ist
und beim Vorbeigehen überhaupt eine Figur durchpasst (`way_past` fragt nur die Physik). Zu enge Orte meldet sie mit `?`. Der angehaltene Verkehr hat Tempo 0, sonst überfährt er Leute als Geist.

## Durch Laternen fahren (Nacharbeit, 23.12.2026)

Der Spieler war sich sicher, durch Laternen fahren zu können, und hatte recht. Jede der 520 Laternen und jeder der 90 Masten der Oberleitung hatte einen Körper am richtigen Ort,
und mittig hielten sie jedes Auto auf. Mit der **Ecke** nicht: Bei 100 km/h springt ein Auto 46 cm je Physikschritt. Der Pfosten steckte dann schon halb in der Ecke, wurde zur Seite
hinausgeschoben, und der Wagen fuhr mit 87 bis 93 km/h weiter.

- `Vehicle.continuous_cd = true`: Jolt sucht die Berührung auf dem ganzen Weg eines Schritts, nicht nur an seinem Ende.
- Masten der Oberleitung waren nur eine dünne Haut aus Dreiecken. Sie haben jetzt einen festen Kern (`MastKerne` in `world_builder.gd`). Sie tragen den Fahrdraht und brechen nie.
- Verkehr und Streifen haben keine eigene Physik. Gemessen über zwei Minuten an drei Orten: Kein Fahrzeug fährt durch einen Pfosten, ein Rad oder einen Container; Streifen im Einsatz
  streifen selten einen Pfosten (12 bis 22 cm). Deshalb wirft der Verkehr auf dem Gehweg nichts um: Er kommt dort nicht hin.

Prüfung `tools/check_poles.gd`: `--teil=1/2`, `--teil=2/2` (sechs Modelle, 30/60/100/140 km/h, mittig und Ecke), `--teil=verkehr`.
Vor jedem Lauf räumt sie Wrackteile weg und verlangt freie Anfahrt: Ein Auto, das in etwas hinein gestellt wird, drückt die Physik durch den Boden, und dann fährt es
unter dem Mast hindurch (so entstand „Tiefe 0.00“).

## Der Umriss für Leute (24.12.2026)

`check_obstacles` war ab und zu rot, weil jemand eine Absperrung oder einen Container streifte. Eine Probe an 21 Absperrungen aus allen freien Richtungen fand drei Ursachen:

- **Füße und Ecken fehlten.** Leute gingen um den Stoßkasten herum (`FindsChunks.SOLID`, bei der Absperrung 40 % der Tiefe), ihre Füße stehen aber 17 cm weiter heraus; die Ecken eines Containers ragten 12 cm über den runden
  Umriss. `_walk_box` misst jetzt aus dem Netz alles, was bis `FOOT_HEIGHT` über dem Boden steht, und `WalkBlocks.from_box` deckt die Ecken bis auf `CORNER`. Das gilt für jede Art, neue brauchen nichts. Der Stoßkasten für
  Autos ist unverändert.
- **Er durfte sich heranschieben**, 1 cm je Schritt, bis die Luft weg war. Jetzt 2 mm.
- **Der Fühler nach Wänden hörte zu früh auf.** `_walled` fragte nur bis zum Ende des Dings, nicht bis man daran vorbei ist. Wer zwischen Absperrung und Hauswand geriet, blieb dort stehen.

Dazu eine Regel: **Der Bogen bleibt auf dem Gehweg und aus dem Gleis** (`_allowed`), solange dort Platz ist. Über die Bordsteinkante geht er nur, wenn sonst nichts frei ist, ins Gleis nur, wer ohnehin hinüber will.

`check_obstacles --teil=leute` misst bei jeder Art mit, ob am Boden etwas über den Umriss ragt.

Offen: Bei drei im Winkel stehenden Absperrungen (331, 128) laufen Leute aus manchen Richtungen länger als 15 s hin und her, bis sie außen herum finden. Das war vorher auch so.
