# Stadtbahn (Auftrag 54, Teil „Bahn“)

Züge fahren nach Takt auf beiden Gleisen der Haltestelle „Südtor“, halten genau am Bahnsteig, bremsen vor allem, was im Gleis
steht, und die Abfahrtstafel zeigt die echten Wartezeiten. Das System heißt `tram` (`scripts/life/tram/tram_system.gd`, wird von
`main.gd` geladen). Linien und Ziele sind erfunden (keine Logos, keine echten Linienbezeichnungen).

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `tools/build_tram.py` → `data/tram.json` | Gleisdaten: Mittellinie je Gleis, Haltepunkt, Tempo-Grenzen |
| `tools/build_tram_audio.py` → `assets/audio/tram/*.wav` | Klänge: Rollen (Schleife), Klingel, Türsignal, Tür, Bremsen |
| `scripts/life/tram/tram_balance.gd` | **alle Stellwerte** (Takt, Fahrverhalten, Hindernisse, Linien, Klänge) |
| `scripts/life/tram/tram_track.gd` | Gleis: `pos_at(s)`, `dir_at(s)`, `limit_at`, `cap_at`, `project(punkt)` (nächster Punkt, Seite) |
| `scripts/life/tram/tram_sim.gd` | Simulation: Fahrplan, Regler, Halt, Abstand der Züge, Voraussage. **Ohne Szenenbaum**, feste Schritte |
| `scripts/life/tram/tram_view.gd` | Darstellung eines Zuges: 6 Wagenteile mit Körper, Scheinwerfer, Türlicht, Klänge |
| `scripts/life/tram/tram_system.gd` | verbindet alles mit dem Spiel: Hindernis-Abfragen, Tafel, Ereignisse, Dienste |
| `scripts/life/tram/tram_passengers.gd` | Fahrgäste am Bahnsteig: Wartende, Aussteigen, Einsteigen, Flucht (Abschnitt „Fahrgäste“) |
| `tools/check_tram.gd` | Prüfung ohne Bild (99 Prüfungen) |

Die Simulation läuft in den festen Physikschritten (1/60 s). Die Körper der Wagenteile folgen dem Stand je Schritt, die Bilder
werden zwischen zwei Schritten überblendet (`Engine.get_physics_interpolation_fraction()`).

## Gleisdaten (`build_tram.py`)

- Die Linien sind **dieselben wie beim Bau der Welt**: `straighten_stop` zieht die Gleise am Halt gerade, `long_rails` nimmt die
  beiden langen Gleise (Kartendaten `class == "rail"`). Die Schienen der Welt und der Fahrdraht liegen auf denselben Linien; das
  Skript misst die Abweichung des Fahrdrahts (Sehnen alle 6 m) und gibt sie aus (bis 23 cm in den Kurven, die Linie selbst 0).
- Je Gleis 75 m Auslauf hinter dem Kartenrand an beiden Enden (gerade verlängert): Hier erscheinen und verschwinden Züge. `s` zählt
  vom Anfang des Auslaufs; die Karte liegt zwischen `s = ext` und `s = länge − ext`.
- Haltepunkt `stop_s` = Strecke der **Zugspitze**, wenn der Zug am Bahnsteig steht: 1 m vor dem Ende des Bahnsteigs (wie
  `stops.py`, `stop_span`). Der Zug (zwei Wagen, 58,5 m) steht dann längs am Bahnsteig, Spalt zur Kante 7,9 cm, nichts steht über.
- Tempo-Grenze `vlim` alle 2 m aus dem Kurvenradius: `v ≤ √(1,1 · R)`, nie über 12 m/s, nie unter 3 m/s. Die Sim bremst
  rechtzeitig davor (`cap`, rückwärts gerechnet).
- Neu erzeugen: `python3 godot/tools/build_tram.py` (deterministisch). Ändert sich die Haltestelle (`stops.py`, neue Gleise), danach
  das Skript wieder laufen lassen.

## Fahrverhalten (`tram_sim.gd`)

- Regler je Zug: Soll-Tempo = kleinster Wert aus Höchsttempo der Strecke und **Bremskurve** zum nächsten Halt. Die Bremskurve ist das
  Anfahren aus dem Stand rückwärts (Ruck baut die Verzögerung auf, dann gleichmäßig); sie endet weich mit Verzögerung 0. Dazu
  Vorsteuerung der Verzögerung und ein Zuschlag für den Weg, den der begrenzte Ruck beim Einsetzen der Bremse kostet.
- Halte (kleinste Reststrecke gewinnt): Bahnsteig (jeder Zug einmal), Hindernis im Gleis (`Train.obs_s`, meldet das System),
  Zug davor (Schwanz plus ein Teil seines Bremswegs, `FOLLOW_GAP` 12 m Abstand).
- Grenzen im Betrieb: Beschleunigung 1,0 m/s², Bremsung 1,0 m/s² (geplant mit 0,85), Ruck 0,8 m/s³. Nur wenn die Bremskurve nicht
  mehr reicht (etwas springt dicht vor den Zug), gilt die **Notbremsung** (2,8 m/s², Ruck 5 m/s³, `Train.emergency`).
- Haltezeit 21 bis 26 s (aus dem Zug-Samen). Türen: öffnen 1,4 s nach dem Stehen, schließen 4,6 s vor der Abfahrt, dazu Piepton.
- Ein neuer Zug fährt nur ein, wenn er hinter dem letzten notfalls noch zum Stehen käme (`ENTRY_GAP`, `FOLLOW_GAP`, Bremsweg).
- Gemessen (Prüfung): Zugspitze hält ±1 cm vom Haltepunkt (Soll 0,5 m), Takt 104 und 106 s im Mittel, Beschleunigung ≤ 1,00,
  Bremsung ≤ 0,86 m/s², Ruck ≤ 0,80 m/s³ ohne Notbremsung.

## Takt und Linien ändern (`tram_balance.gd`)

- `HEADWAY_DAY` / `HEADWAY_NIGHT` (Sekunden zwischen zwei Zügen je Richtung), `HEADWAY_JITTER`, `HEADWAY_MIN`; Nachttakt zwischen
  `NIGHT_FROM_HOUR` und `NIGHT_TO_HOUR` (Stunde der Spieluhr, `GameState.hour`). Gleis 1 fährt um den halben Takt versetzt.
- `LINES`: je Linie `[Nummer, Ziel Richtung Gleis 0, Ziel Richtung Gleis 1]`. Die Linien wechseln sich ab. Die Tafel liest diese
  Liste; das Gleis 0 läuft nach Westen, das Gleis 1 nach Osten.
- `VMAX`, `ACCEL`, `BRAKE`, `JERK`: Fahrverhalten. `DWELL_MIN/MAX`, `DOOR_*`: Halt und Türen.
- `STOP_NAME` und `BOARD_PREFIX` gehören zur Welt (`world_builder.gd`, Text der Tafel „5  Südtor …“); ändert sich der Text dort, hier
  nachziehen, sonst findet das System die Tafeln nicht.
- Wagen: `WAGONS` (zwei Wagen = 58,5 m; ein Wagen hat 29 m und passt auch an den Bahnsteig, dann `train_length` in `build_tram.py`
  anpassen), `COUPLER_GAP`.

## Hindernisse

Alle 0,1 s je Zug: Kästen (2,9 × 2,2 × 4 m, schmaler als der Zug) entlang der Gleislinie vor der Spitze über den Bremsweg plus
14 m, Maske Ebene 2 (Spieler), 4 (Fahrzeuge) und 8 (Passanten); eigene Körper aller Züge sind ausgenommen. Der erste belegte Kasten
wird durch Halbieren auf 25 cm genau eingekreist. Dazu der Spieler zu Fuß über `game.player_pos()` (auch wenn er liegt oder
springt). Der Zug bleibt `OBSTACLE_GAP` (4 m) vor dem Hindernis stehen, klingelt (alle 3 s) und fährt 0,6 s nach dem Wegräumen
weiter. Springt der Spieler so knapp davor, dass es nicht mehr reicht: weggestoßen neben das Gleis, `take_damage(14 + 3 · v)`,
Ereignis `tram_hit`.

## Dienste, Ereignisse, Gruppen

- `system.blocked_in(point: Vector3, radius: float, horizon: float) -> bool`: Steht oder kommt innerhalb von `horizon` Sekunden
  (höchstens 14) ein Zug näher als `radius` Meter an `point`? Gemessen vom Zugkörper (halbe Breite 1,55 m) und in Fahrtrichtung vor
  der Spitze bzw. hinter dem Ende. Aus der Voraussage der Simulation (ohne Hindernisse, alle 0,5 s neu), billig.
- `system.tracks() -> Array`: je Gleis ein `PackedVector3Array` der Mittellinie (Godot-Koordinaten, Höhe Schienenkopf), mit Auslauf.
- Ereignisse: `tram_arrived`, `tram_departed` (`track`, `pos` = Zugspitze) und `tram_hit` (`target`, `speed`).
- Gruppe `trams`: jeder Zug (Knoten `Zug<n>`), Eigenschaft `speed` (m/s). Je Wagenteil ein `AnimatableBody3D` auf Ebene 4.
- Hilfen für Prüfskripte und Bilder: `clear_trains()`, `spawn_test_train(gleis, s, v)`, `upcoming(gleis, n)`, `stats`.
- Startargumente: `--tram=0` (aus, der stehende Zug der Welt bleibt), `--tram_now=1` (ein Zug steht sofort am Bahnsteig von Gleis 0).

## Fahrgäste (`tram_passengers.gd`)

Auf jedem Bahnsteig stehen Wartende, bei offenen Türen steigen Leute aus, und Wartende gehen zur Tür und steigen ein. Die
Figuren sind gewöhnliche `Pedestrian` (Navigation, Ausweichen, Treffer, Panik); das System liest nur die Bahn (`sim.trains`,
`rails`) und das Navigationsnetz. Es ist ein Unterknoten des Bahn-Systems (`system.passengers`), ohne Bahn (`--tram=0`) gibt es
keine Fahrgäste, `--passengers=0` schaltet nur sie ab; `system.passengers_count()` nennt die Zahl der Figuren am Bahnsteig.

- **Bahnsteig und Plätze:** Die Flächen kommen aus `placement["stops"]["platforms"]` (Kartenkoordinaten, z = −y). Je Gleis wird die
  Seite bestimmt, auf der der Bahnsteig liegt; Warteplätze alle `PAX_SPOT_STEP` (1,8 m) mit 2,7 oder 3,5 m Abstand zur Gleisachse
  (die Kante liegt bei 1,62 m), mindestens 0,35 m vom Rand der Fläche und ohne Bank, Mast oder Wand im Weg (Kugelabfrage). Die
  Wartenden schauen zum Gleis (Handy bei `PAX_PHONE_SHARE`, sonst Umsehen) und kehren an ihren Platz zurück, wenn ihr Zeitvertreib
  sie losgeschickt hat.
- **Wie viele:** je Bahnsteig nach Stunde (`PAX_WAIT_BY_HOUR`: morgens 3 bis 5, tags 2 bis 6, abends 1 bis 3, nachts 0 bis 2),
  alle `PAX_REROLL` Sekunden neu gewürfelt. Nachschub kommt alle `PAX_REFILL_EVERY` Sekunden über die Rampe (zwei Punkte hinter den
  Bahnsteigenden) und nie im Blickfeld des Spielers näher als `PAX_NO_POP_DIST`. **Höchstens `PAX_MAX` (12) Figuren** gleichzeitig;
  Wartende füllen nur bis `PAX_MAX − PAX_ALIGHT_RESERVE`, damit immer jemand aussteigen kann.
- **Halt:** Sobald die Türen eines Zuges mehr als halb offen sind, erscheinen 2 bis 5 Aussteigende an den Türen
  (`PAX_DOOR_S`, 2,1 m von der Gleisachse) und gehen zum näheren Ende des Bahnsteigs (`alight`); dort laufen sie als Passanten weiter
  (`stray`) und verschwinden, sobald sie außer Sicht oder weiter als `PAX_FREE_DIST` (45 m) weg sind. 2 bis 4 Wartende gehen zur
  nächsten Tür (`board`) und sind weg, sobald sie dort sind (wer näher als `PAX_BOARD_REACH` an der Tür ist, steigt ein; endet der Weg früher, gilt auch `PAX_BOARD_NAV`).
  Beginnen die Türen zu schließen (`DOOR_CLOSE_LEAD` plus `PAX_LATE`), bevor jemand da ist, bleibt er draußen und geht zurück an
  seinen Platz (`back`, Zähler `stats.late`).
- **Spieler:** Wer näher als `PAX_PLAYER_GAP` steht, tritt einen Schritt zur Seite (nie näher ans Gleis, `evade`); der neue Platz ist
  sein Platz.
- **Schüsse und Treffer:** `weapon_fired` in `PAX_PANIC_RADIUS` lässt Wartende weglaufen (`Pedestrian.panic`; das System der Überfälle
  erfasst sie auch selbst). Wer flieht, bedroht wird, fällt, bewusstlos oder tot ist, verlässt den Ablauf (`flee`, `down`); ein
  Gefallener, der an anderer Stelle neu erscheint, wird entfernt. Freigegebene Figuren fallen ohne Fehler aus der Liste.
- `Pedestrian.walk_path(points, speed)` (neu in `pedestrian.gd`): Gehen auf einem vorgegebenen Weg ohne Navigationsnetz; `go_to`, Flucht und Treffer brechen ihn ab.
- Prüfungen und Zahlen: `tools/check_tram.gd`, Teil 6 (`system.passengers.stats`: spawned, alighted, boarded, late, fled, freed).
- Bild: `--tram_now=1 --hour=14 --systems=tram --pos=82.83,0.9,61.15 --yaw=133.7` (auf dem Bahnsteig von Gleis 0, Blick zur Zugmitte).

## Welt

Beim Start nimmt das System den Knoten `Stadtbahn` der Welt (nur die drei Wagenteile) heraus; Haltestelle, Bahnsteige, Fahrdraht und
Tafeln bleiben. Die Abfahrtstafel (`Label3D` mit Text „5  Südtor …“) bekommt jede Sekunde den neuen Text: je Tafelseite die nächsten
zwei Halte ihres Gleises. „sofort“ unter 30 s oder wenn ein Zug am Bahnsteig steht, sonst aufgerundete Minuten. Die Zeiten kommen
aus einer Voraussage für Züge unterwegs und aus dem Fahrplan für Züge, die noch nicht eingefahren sind (Fahrzeit aus einer
Probefahrt beim Start).

## Bild und Ton

- Zwei Wagen aus `tram_nf_cab`, `tram_nf_mid`, `tram_nf_cab` (hinten umgedreht), Kupplung 0,5 m. Jeder Teil sitzt auf zwei Punkten
  der Gleislinie (Drehgestelle 30 % der Länge von der Mitte); in Kurven knickt der Zug an den Gelenken. Unterkante 2,5 cm unter dem
  Schienenkopf wie die frühere stehende Bahn.
- Weiter als 45 m vom Spieler: grobes Modell (`CarModels.far`).
- Nachts (`DayNight.night` > 0,3): Scheinwerfer (SpotLight, ohne Schatten, nur nahe am Spieler); die Fenster leuchten über die
  Materialien der Welt von selbst (`window_lit`).
- Das Modell hat keine Türflügel: Türlicht (grüne Streifen über den Türen, rot beim Schließen) und Piepton. Ob die Streifen über
  den echten Türen sitzen, ist nicht am Modell nachgemessen.
- Klänge je Zug als `AudioStreamPlayer3D` auf dem Kanal `Effects`: Rollen (Schleife, Lautstärke und Tonhöhe nach Tempo), Klingel,
  Türsignal, Tür, Bremsen. Neu erzeugen: `python3 godot/tools/build_tram_audio.py`.

## Prüfung

`timeout 280 godot --headless --path godot --script tools/check_tram.gd` (immer mit `export XDG_DATA_HOME=/tmp/godot-xdg-<name>`).
Prüft Gleisdaten, 15 Minuten Betrieb im Zeitraffer (54 000 Schritte in unter 10 s), Tafel gegen echte Ankünfte, dichten Verkehr,
Hindernisse (Auto, Spieler, Passant, Sprung vor den Zug), `blocked_in`, `tracks`, `--tram=0`.

## Bekannte Grenzen

- Der Takt läuft in Echtzeit-Sekunden, unabhängig von der Spieluhr (die Uhr beeinflusst nur Tag- und Nachttakt und das Licht).
- Zwei Wagen sind immer gekuppelt; kein Einzelwagen, kein Wenden am Kartenrand (Züge verschwinden im Auslauf).
- Der Zug ist auf jedem Gleis ein Zug einer Richtung; die Zielanzeige am Zug selbst (Rollband) gibt es nicht.
- Die Heckleuchten des hinteren Führerstands sind die Frontlichter des Modells (leuchten nachts weiß, nicht rot).
- Fahrgäste steigen nur am Bahnsteig ein und aus; im Zug sitzt oder steht niemand, Mitfahren gibt es nicht. Es gibt keine Gespräche, Gruppen oder Gepäck, und Aussteigende erscheinen an der Tür (kein Öffnen des Türflügels, das Modell hat keinen).
- Die Bahnsteige liegen **nicht im Navigationsnetz** (Gehende dort wären zur Straße abgebogen). Die Fahrgäste gehen deshalb eigene Wege längs des Bahnsteigs (`Pedestrian.walk_path`, ohne Ausweichrechnung des Netzes; Punkte alle 3 m, 2,7 bis 2,9 m von der Gleisachse); erst hinter den Rampen übernimmt die Navigation (Abgegangene laufen als Passanten weiter). Die Rampen selbst und was hinter den zwei Ausgängen je Bahnsteig liegt, sind nicht nachgemessen.
- Aussteigende, die am Ausgang noch im Bild sind, bleiben als Passanten, bis sie außer Sicht oder weit weg sind; wer den Bahnsteig nie verlässt, weil der Spieler zusieht, bleibt also stehen oder spaziert.
- Hindernisse unter 1,45 m Abstand zur Gleisachse zählen; wer genau an der Bahnsteigkante steht (ab 1,62 m), wird nicht erkannt.
- Der Spielstand speichert keine Züge: nach dem Laden läuft der Fahrplan neu an.
- `blocked_in` sagt nur, was die Voraussage ohne Hindernisse erwartet; ein Zug, der gerade vor einem Hindernis steht, gilt als
  „fährt gleich weiter“ (vorsichtig, nie zu wenig).
