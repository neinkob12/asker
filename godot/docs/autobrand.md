# Autobrand: zerschossene Autos rauchen, brennen und explodieren (Auftrag 56, System `carfire`)

Wer lange genug auf ein Auto schießt, trifft den Motor. Das gilt für geparkte und fahrende Autos, Taxis, Streifen- und Rettungswagen, das
eigene Auto und (zäher) für Busse. Auch schwere Unfälle schaden dem Motor.

## Ablauf

| Stufe | Motor noch | Was man sieht und was passiert |
| --- | --- | --- |
| 1 | unter 60 % | heller Rauch aus der Haube; das eigene Auto zieht etwas schlechter |
| 2 | unter 30 % | dunkler Rauch; Fahrer und Fahrgäste steigen aus und rennen weg |
| 3 | 0 % | Flammen am Motor, Feuerschein, Knistern. Noch 8 s |
| Vorwarnung | | 3 s vorher zischt es, die Flammen schlagen hoch |
| Knall | | Feuerball, schwarze Wolke, Funken, Blech, Lichtblitz, Druckwelle; das Wrack hebt ab |
| Wrack | | verkohlt, brennt noch 25 s, steht dem Verkehr im Weg, verschwindet nach 45 s, sobald niemand hinsieht (spätestens 150 s) |

Schüsse bis zum Brand (Limousine, gemessen in `check_carfire`): Pistole 38 in die Tür oder 21 in den Motorraum, Revolver 21 / 11,
MP 63 / 34, Schrotflinte 12 / 6 Patronen. Ein Bus hält 160 Pistolenschüsse.

Der Spieler sieht im Auto „MOTOR BRENNT · E aussteigen · n s“, zu Fuß eine Warnung, sobald er einem brennenden Auto zu nahe ist. Wer sitzen
bleibt, stirbt. Zu Fuß kostet die Druckwelle nach Abstand: 2,5 m 59, 5 m 29, ab 7 m nichts.

**Kettenreaktion:** Die Explosion schadet Motoren bis 9 m, mit 0,5 s Verzögerung und 0,15 s je Meter. Nie brennen mehr als vier Autos
gleichzeitig (`BURNING_MAX`), das nächste raucht dann nur. Höchstens zwei Brände haben echtes Licht (`FIRE_LIGHTS_MAX`).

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
| `scripts/car_fx.gd` | Rauch, Flammen, Licht, Klang, `boom` (Bild und Ton), `blast` (Druckwelle), `char_car` (verkohlen) |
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
VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
  --resolution 960x540 --fixed-fps 30 --script tools/shot_carfire.gd -- --out=<Ordner> [--nacht=1] [--bus=1]
```

## Grenzen

Die Klänge sind gerechnet und gemessen, nicht gehört. Der Rauch ist unbeleuchtet und wirkt nachts etwas heller als die Umgebung. Zweiräder,
Bahn und Häuser brennen nicht. Wracks stehen nicht im Spielstand.
