# Autobrand: Autos rauchen, brennen ab, explodieren und zerfallen (Auftrag 56 und 66, System `carfire`)

Wer lange genug auf ein Auto schießt, trifft den Motor. Das gilt für geparkte und fahrende Autos, Taxis, Streifen- und Rettungswagen, das
eigene Auto und (zäher) für Busse. Auch schwere Unfälle schaden dem Motor.

## Ablauf

| Stufe | Motor noch | Was man sieht und was passiert |
| --- | --- | --- |
| 1 | unter 60 % | heller Rauch aus der Haube; das eigene Auto zieht etwas schlechter |
| 2 | unter 30 % | dunkler Rauch; Fahrer und Fahrgäste steigen aus und rennen weg |
| 3 | 0 % | Flammen am Motor, Feuerschein, Knistern. Noch 8 s, in denen das Auto sichtbar abbrennt (unten) |
| Vorwarnung | | 3 s vorher zischt es, die Flammen schlagen hoch |
| Knall | | vier Explosionen in rund 4 s, bei jeder reißen Teile ab; Feuerball, schwarze Wolke, Druckwelle |
| Wrack | | nur noch ein Gerippe, niemand kann einsteigen, brennt noch 25 s, steht dem Verkehr im Weg, verschwindet nach 45 s, sobald niemand hinsieht (spätestens 150 s) |

Schüsse bis zum Brand (Limousine, gemessen in `check_carfire`): Pistole 38 in die Tür oder 21 in den Motorraum, Revolver 21 / 11,
MP 63 / 34, Schrotflinte 12 / 6 Patronen. Ein Bus hält 160 Pistolenschüsse.

Der Spieler sieht im Auto „MOTOR BRENNT · E aussteigen · n s“, zu Fuß eine Warnung vor dem Knall, im Feuer und wenn er selbst brennt. Wer sitzen
bleibt, stirbt.

**Jedes brennende Auto explodiert**, ob geparkt, im Verkehr, nach einem Unfall oder im Einsatz. Ausnahme ist nur das Löschen. (Früher rauchten Unfallwagen
manchmal nur, und ab vier Bränden ging der nächste gar nicht mehr an.)

**Kettenreaktion:** Die Explosion schadet Motoren bis 9 m, mit 0,5 s Verzögerung und 0,15 s je Meter. Nie brennen mehr als vier Autos
gleichzeitig (`BURNING_MAX`), das nächste fängt an, sobald eines explodiert ist. Höchstens zwei Brände haben echtes Licht (`FIRE_LIGHTS_MAX`).

## Abbrennen und Zerfallen (Auftrag 66)

Alles steht als Daten in `scripts/carfire/wreck_balance.gd`.

**Abbrennen** (`CarBurn`): Das Feuer frisst sich in 8 s vom Motorraum nach hinten (`REACH`). Vor der Front wirft der Lack braune Blasen, an ihr glimmt eine
Kante, dahinter bleiben Ruß, dann graue Asche und Rost (`car_burn.gdshader`, zweite Haut über dem Lack). Erreicht die Front Scheinwerfer, Scheiben und Reifen, gehen sie aus
oder platzen. Nach 2,6 s springt die Haube mit einem kleinen Knall auf, danach sackt das Dach ein (`STEPS`). Wer rechtzeitig löscht, behält ein halb
verbranntes Auto: Der Schaden bleibt, bis es repariert wird.

**Zerfallen** (`CarWreck`): Das echte Modell wird nach Lage in Haube, vier Türen, Dach, Klappe und Stoßstangen zerschnitten, dazu kommen Motor, Sitz und ein
Gerippe (Boden, Schweller, Spritzwand, Sitzgestelle, Lenkrad, Achsen), das man vorher nicht sah. Geschnitten wird während der Vorwarnung in einem Thread. `BLASTS` sagt, wann es kracht,
wie groß, und was dabei abreißt:

| Knall | nach | was abreißt | Druckwelle |
| --- | --- | --- | --- |
| Motorraum | 0 s | Haube, vordere Türen, Stoßstange, Motor, ein Rad | ja |
| Tank | 0,75 s | Dach, hintere Türen, Klappe, Stoßstange, ein Rad | ja (70 %) |
| Nachknall | 2,3 s | Sitz, ein Rad | nein |
| Nachknall | 4,1 s | nichts mehr | nein |

Die Teile sind echte Körper, fliegen bis rund 25 m weit, glühen aus (16 s) und brennen am Boden weiter (höchstens sechs gleichzeitig). **Ein neues Automodell braucht nichts
Eigenes**, `check_fire` zerlegt jedes aus `CarModels.SPECS` und wird rot, wenn Teile fehlen oder ein Teil in keinem Knall vorkommt. Einen Bus zerlegt `BusWreck` in Felder von Dach und Seiten, darunter stehen Spanten.
Das erste Ereignis heißt `vehicle_exploded` (zählt, ruft Hilfe), weitere Druckwellen desselben Autos `vehicle_blast`.

## Schaden durch Feuer und Druckwelle (Auftrag 66)

Stellwerte in `scripts/carfire/fire_balance.gd`, gerechnet in `FireHarm` (Feuer) und `Blast` (Knall). Gemessen wird ab dem Blech, nicht ab der Mitte.

| Wo | Spieler (100) | Passanten (55) |
| --- | --- | --- |
| in den Flammen | 24 je Sekunde, nach 1,2 s brennt die Kleidung (9 je Sekunde, 3,2 s lang) | nach 0,35 s brennt die Kleidung |
| direkt daneben | 7 je Sekunde, fällt bis 1,9 m auf 0 | dasselbe, tötet aber nicht: Sie weichen aus |
| Knall bis 2,8 m | tödlich | tödlich |
| Knall bis 6,6 m | fällt von 78 auf 0 | fällt von 62 auf 0, bis 7,5 m wirft es um |
| hinter einer Wand | ein Zehntel | ein Zehntel; hinter einem Auto knapp die Hälfte |

**Brennende Personen** (`BurningPerson`) rennen mit schlagenden Armen los, werfen sich hin und wälzen sich (Aufnahme, `roll.res`), bis das Feuer aus ist; sie bleiben rußig. Höchstens acht
gleichzeitig. Auch `fire_douse` löscht sie. **Abstand:** Passanten laufen ab 7,5 m weg, Beamte und Kundschaft treten vor dem Knall zurück (`BackOff`), das Feuer steht als Hindernis in `WalkBlocks`.
**Daneben:** Autoscheiben bis 9 m, bis zu zwei geparkte Autos (Beulen, Schub), Räder, Eimer und Gerümpel bis 4 m.

## Flammen, Rauch, Feuerball

Die Bilder kommen aus einer eigenen Gassimulation (`tools/sim_fire.py`: Auftrieb, Wirbel, Verbrennung, Ruß), als Bogen von 8 × 8 Bildern je Datei in `assets/fire/`. Neu rechnen:
`python tools/sim_fire.py --art=flamme` (bzw. `knall`, `qualm`; numpy, scipy, numba, pillow). Die Karten stehen senkrecht (`fire.gdshader`), Rauch wird vom Tageslicht beleuchtet (`fire_smoke.gdshader`), direkt am nächsten Feuer
flimmert die Luft (`fire_haze.gdshader`), und wer selbst brennt, sieht Flammen am Bildrand (`fire_screen.gdshader`).

## Schnittstelle: Feuer finden und löschen (Auftrag 66, für Feuerwehr und Feuerlöscher)

Jedes Feuer ist ein Knoten `Blaze` (`scripts/carfire/blaze.gd`) in der Gruppe **`fires`**, egal ob Auto, Bus, Wrack oder etwas Neues. Er hängt am
brennenden Ding und wandert mit. Wer löscht, kennt nur Gruppe, Felder und Ereignisse, nie `Vehicle._extinguish`.

**Finden** (Felder und Methoden von `Blaze`, alles nur lesen):

| Feld | Was |
| --- | --- |
| `power` | Flammenstärke 0 bis 1 (1 = volle Flammen, 0 = keine sichtbaren Flammen mehr) |
| `heat` | Restwärme 0 bis 1. Ohne Flammen dampft und schwelt es noch; über `RELIGHT_HEAT` (0,35) flammt es nach `RELIGHT_AFTER` (5 s) ohne Wasser wieder auf |
| `state` | `"burning"`, `"smoldering"` (Flammen aus, noch heiß) oder `"out"` (gelöscht, der Knoten verschwindet nach dem letzten Dampf) |
| `size` | Größe: 1 = Auto, 1,8 = Bus, 0,3 = kleiner Brand (dafür reicht ein Feuerlöscher) |
| `radius` | so weit reichen die Flammen (m, waagerecht) |
| `owner_node` | das brennende Ding (`Vehicle`, `BurningBus` …), kann `null` sein |
| `aim_point() -> Vector3` | dorthin zielt der Strahl (Weltkoordinaten, Mitte der Flammen) |
| `safe_distance() -> float` | so weit weg muss man stehen, um nicht zu verbrennen (m ab `aim_point()`, waagerecht) |
| `explodes_in() -> float` | Sekunden bis zum Knall, `INF`, wenn keiner (mehr) kommt. **Vor dem Knall nicht näher als `danger_distance()`** |

**Löschen:** je Bild oder in einem festen Takt senden, solange der Strahl trifft:

```gdscript
var d := {"pos": treffpunkt, "radius": 1.2, "amount": 12.0 * delta, "kind": "water", "by": self}
Events.send("fire_douse", d)
# danach steht in d["hits"], wie viele Feuer getroffen wurden, und in d["used"], wie viel Löschkraft gewirkt hat
```

`amount` ist Löschkraft in Punkten. Ein Feuer der Größe 1 braucht **60 Punkte, bis die Flammen aus sind, und 40 weitere, bis es kalt ist**; andere Größen
entsprechend mehr oder weniger. Richtwerte: Strahlrohr 12 Punkte je Sekunde (zu zweit rund 4 s für ein Auto), Feuerlöscher 8 je Sekunde und 80 insgesamt.
`kind` ist `"water"` (viel Dampf, kühlt gut), `"foam"` oder `"powder"` (erstickt Flammen anderthalbmal so gut, kühlt nur halb: Es kann wieder aufflammen).
`radius` ist der Kreis um den Treffpunkt; getroffen ist ein Feuer, wenn sich Kreis und Flammen berühren. Brennende Personen löscht dasselbe Ereignis.
Den Dampf zeichnet das Feuer selbst, Strahl und Schaum zeichnet, wer löscht. Unter halber Stärke bleibt die Zündschnur stehen, ein gelöschtes Auto explodiert nicht mehr.
Ohne Ereignis geht auch `blaze.douse(amount, kind) -> float`.

**Hören:**

| Ereignis | Felder | Wann |
| --- | --- | --- |
| `fire_started` | `fire`, `pos`, `size`, `node` | ein Feuer beginnt oder flammt wieder auf (dann `relit: true`) |
| `fire_flames_out` | `fire`, `pos`, `node`, `by` | die Flammen sind aus, jetzt kühlen |
| `fire_out` | `fire`, `pos`, `node`, `by` | endgültig aus; `by` ist, wer gelöscht hat, `null` bei von selbst ausgebrannt |

`vehicle_burning` und `vehicle_exploded` bleiben, wie sie sind.

## Dateien

| Datei | Was |
| --- | --- |
| `scripts/carfire/carfire_system.gd` | führt über jeden Motor Buch (nur für getroffene Autos), Stufen, Kettenreaktion, Wracks, Warnung im HUD, Testmenü |
| `scripts/carfire/carfire_balance.gd` | alle Stellwerte (Haltbarkeit je Modell, Schaden je Waffe, Stufen, Kette, Wrack) |
| `scripts/carfire/burning_bus.gd` | der brennende Bus: Ein Bus ist kein `Vehicle`, er wird beim Brand durch dieses Hindernis ersetzt |
| `scripts/vehicle.gd` | `ignite(sure)`, `fire_left()`, `engine_stage`, `has_exploded`, `obstacle_info()` |
| `scripts/car_fx.gd` | Rauch, Flammen, Licht, Klang, `boom` (Bild und Ton), `explode` (startet das Zerfallen) |
| `scripts/carfire/car_burn.gd`, `car_wreck.gd`, `bus_wreck.gd`, `wreck_balance.gd` | Abbrennen und Zerfallen, Ablauf als Daten |
| `scripts/carfire/blaze.gd`, `fire_harm.gd`, `blast.gd`, `fire_balance.gd` | ein Feuer mit Ort und Stärke, Schaden durch Hitze, Druckwelle, Stellwerte |
| `scripts/carfire/burning_person.gd`, `roll_poses.gd`, `back_off.gd` | brennende Personen, Wälzen, Abstand halten |
| `tools/build_fire_audio.py` | rechnet Knall (2), Feuerschleife und Zischen nach `assets/audio/fire/` |
| `tools/check_carfire.gd`, `tools/shot_carfire.gd` | Prüfung und Bilder jeder Stufe |

Dauer von Brand und Vorwarnung, Druckwelle und Licht stehen in `physics_balance.gd` (`FIRE_*`, `EXPLODE_*`).

**Geparkte und fahrende Autos** werden erst beim Brand zu einem echten `Vehicle`: das geparkte über `world.take_parked`, das aus dem Verkehr
über `traffic.burn_out(body)`. Vorher ruft Stufe 2 `traffic.evacuate(body, count, from)`.

## Ereignisse

Gehört: `vehicle_shot` {node, pos, weapon, claimed} (aus `Shot.apply_world`; das System setzt `claimed`), `vehicle_crashed`, `vehicle_burning`,
`vehicle_exploded`, `cheats_collect`. Gesendet: `vehicle_engine` (neue Stufe), `vehicle_fire_warning` {vehicle, pos, left} (aus dem Auto),
`crime` mit `kind: "explosion"`, wenn der Spieler schuld ist (die Fahndung bewertet sie mit `CRIMES` in `wanted_balance.gd`).

Fehlt das System, bleibt alles wie zuvor: Schüsse machen Beulen, nur Unfall-Wracks brennen.

## Testen

Testmenü, Gruppe „Autobrand“: nächstes Auto rauchen lassen, dunkler Rauch, anzünden, sofort sprengen; eigenes Auto anzünden; Wracks wegräumen.

```bash
godot --headless --path godot --fixed-fps 60 --script tools/check_carfire.gd
godot --headless --path godot --fixed-fps 60 --script tools/check_fire.gd -- [--nur=regeln|hitze|deckung|brand|zerfall|personen|loeschen|bus]
# Bildbögen ohne Stadt (`film_fire.gd`: flammen, knall, wrack [--ohne=1 ohne Flammen davor], bus, person, rand, loeschen) und in der Stadt (`shot_fire_live.gd`)
VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
  --resolution 960x540 --fixed-fps 30 --script tools/shot_carfire.gd -- --out=<Ordner> [--nacht=1] [--bus=1]
```

## Grenzen

Die Klänge sind gerechnet und gemessen, nicht gehört. Bewegung und Bild sind nur als Bildfolgen gesehen, keine echte Bildrate. Zweiräder, Bahn und Häuser brennen nicht,
Schaufenster und Hausfenster halten der Druckwelle stand, Autos des fahrenden Verkehrs bekommen keine kaputten Scheiben.
Das eigene ausgebrannte Auto kommt aus dem Spielstand als kaltes Gerippe zurück, abgerissene Teile nicht.

## Wrack weg, während es noch geschnitten wird

`CarWreck` und `BusWreck` schneiden im Hilfsfaden. Wird ein Wrack vorher weggeräumt, löscht es sich dort selbst und wartete auf den eigenen Auftrag: Der Faden blieb für immer stehen, danach das Spiel. Deshalb beim
Löschen immer `PoolWait.on_delete(task)`, nie `PoolWait.done`.
