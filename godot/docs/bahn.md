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
| `tools/check_tram.gd` | Prüfung ohne Bild (75 Prüfungen) |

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
- Passagiere auf dem Bahnsteig, die ein- und aussteigen (Zugabe), gibt es nicht; Mitfahren ebenso nicht (nicht in dieser Runde).
- Hindernisse unter 1,45 m Abstand zur Gleisachse zählen; wer genau an der Bahnsteigkante steht (ab 1,62 m), wird nicht erkannt.
- Der Spielstand speichert keine Züge: nach dem Laden läuft der Fahrplan neu an.
- `blocked_in` sagt nur, was die Voraussage ohne Hindernisse erwartet; ein Zug, der gerade vor einem Hindernis steht, gilt als
  „fährt gleich weiter“ (vorsichtig, nie zu wenig).
