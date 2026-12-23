# Hindernisse (Auftrag 63, System `obstacles`)

Nichts am Straßenrand ist Luft: Abgestellte Räder, E-Roller und Mopeds lassen sich klauen und fahren, vor dem Auto fallen sie um und fliegen weg,
Laternen halten ein langsames Auto auf und brechen bei hohem Tempo ab, und Leute gehen um alles herum.

`-- --obstacles=0` schaltet das System ab.

## Was steht wo und wer stößt daran?

Ebenen: 1 = feste Welt, 32 = bewegliche Gegenstände, 128 = Festes aus dem Kleinleben (`FindsChunks.STREET_LAYER`, damit auch das Rad des Spielers daran hält).

| Ding | Ebene | Auto des Spielers | Spieler, Rad | Leute |
|---|---|---|---|---|
| Laterne | 1 | hält bis 32 km/h auf, darüber bricht sie ab | fest | gehen herum |
| Abfalleimer | 1 | bricht ab 20 km/h | fest | gehen herum |
| Briefkasten | 1 | bricht ab 29 km/h | fest | gehen herum |
| Straßenschild | 1 (vorher ohne Körper) | knickt ab 18 km/h | fest | gehen herum |
| Poller, Bank, Fahrradbügel, Hydrant, Schaltkasten, Glascontainer, Baum | 1 | immer fest | fest | gehen herum |
| Mülltonne, Blumenkübel | 32 | werden weggestoßen | verschiebbar | gehen herum |
| Fahrrad, E-Roller, Moped am Rand | 32 + 128 | fallen um und fliegen weg | fest, mit **E** zu klauen | gehen herum |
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
* Masten: `BREAK` in `obstacles_balance.gd` nennt Tempo, Gewicht und wie viel Tempo bleibt. Kurz vor der Berührung verschwindet der feste Mast, ein Körper kippt weg, das Licht geht aus
  und der Wagen bekommt Schaden (Ereignis `pole_broken`). Weit weg (150 m) und nach zweieinhalb Minuten steht er wieder. Abgebrochene Masten stehen nicht im Spielstand.

## Leute gehen außen herum

`WalkBlocks` ist ein Raster aus runden Hüllen, `Pedestrian` fragt vor jedem Schritt `steer`. Das Wegenetz bleibt unverändert. Kommt jemand 0,5 s nicht voran
(Hauswand auf dieser Seite), geht er 3 s lang andersherum. Dinge direkt am Ziel zählen nicht (sich auf die Bank setzen, die Tonne durchsuchen). Im Kampf gilt es nicht.

## Poller vor dem Severinstor

In den Weltdaten fehlte die Reihe. `WorldBuilder.GATE_ROW` stellt sie beim Laden auf (25 Poller, alle 1,5 m bei z = 15). Die Durchfahrt des Tors dahinter bleibt frei.

## Prüfen

```
godot --headless --path godot --fixed-fps 60 --script tools/check_obstacles.gd -- --teil=auto --von=1/3      # Auto gegen jede Art, 18 und 61 km/h
… --teil=leute        ein Passant geht geradewegs auf jede Art zu
… --teil=klauen       jede Art klauen, fahren, absteigen; drei Fahrer im Verkehr herunterholen
… --art=lantern,moped --spur=1     einzelne Arten mit Verlauf
xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 640x360 --script tools/shot_obstacles.gd -- --out=<Ordner> --was=laterne
```

## Durch Laternen fahren (Nacharbeit, 23.12.2026)

Der Spieler war sich sicher, durch Laternen fahren zu können, und hatte recht. Jede der 520 Laternen und jeder der 90 Masten der Oberleitung hatte einen Körper am richtigen Ort,
und mittig hielten sie jedes Auto auf. Mit der **Ecke** nicht: Bei 100 km/h springt ein Auto 46 cm je Physikschritt. Der Pfosten steckte dann schon halb in der Ecke, wurde zur Seite
hinausgeschoben, und der Wagen fuhr mit 87 bis 93 km/h weiter.

- `Vehicle.continuous_cd = true`: Jolt sucht die Berührung auf dem ganzen Weg eines Schritts, nicht nur an seinem Ende.
- Masten der Oberleitung waren nur eine dünne Haut aus Dreiecken. Sie haben jetzt einen festen Kern (`MastKerne` in `world_builder.gd`). Sie tragen den Fahrdraht und brechen nie.
- Verkehr und Streifen haben keine eigene Physik. Gemessen über zwei Minuten an drei Orten: Kein Fahrzeug fährt durch einen Pfosten, ein Rad oder einen Container; Streifen im Einsatz
  streifen selten einen Pfosten (12 bis 22 cm). Deshalb wirft der Verkehr auf dem Gehweg nichts um: Er kommt dort nicht hin.

Prüfung `tools/check_poles.gd`: `--teil=1/2`, `--teil=2/2` (sechs Modelle, 30/60/100/140 km/h, mittig und Ecke), `--teil=verkehr`.
