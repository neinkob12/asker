# Stadtbahn (Auftrag 54, Teil „Bahn“)

Züge fahren nach Takt auf beiden Gleisen quer über die Karte (je 1750 m, vier Halte: „Schönhauser Straße“, „Ubierring“, „Chlodwigplatz“, „Ulrepforte“), halten genau am Bahnsteig, bremsen vor allem, was im Gleis
steht, und die Abfahrtstafel zeigt die echten Wartezeiten. Das System heißt `tram` (`scripts/life/tram/tram_system.gd`, wird von
`main.gd` geladen). Haltestellen und Ziele heißen wie in echt (Wunsch des Spielers, 23.12.2026), Bahnlinien 15 und 16 ebenso (unten Linie 17); Buslinien sind erfunden, kein Logo.

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `tools/build_tram.py` → `data/tram.json` | Gleisdaten: Mittellinie je Gleis, Haltepunkt, Tempo-Grenzen |
| `tools/build_tram_audio.py` → `assets/audio/tram/*.wav` | Klänge: Rollen (Schleife), Klingel, Türsignal, Tür, Bremsen |
| `scripts/life/tram/tram_balance.gd` | **alle Stellwerte** (Takt, Fahrverhalten, Hindernisse, Linien, Klänge) |
| `scripts/life/tram/tram_track.gd` | Gleis: `pos_at(s)`, `dir_at(s)`, `limit_at`, `cap_at`, `project(punkt)` (nächster Punkt, Seite) |
| `scripts/life/tram/tram_sim.gd` | Simulation: Fahrplan, Regler, Halt, Abstand der Züge, Voraussage. **Ohne Szenenbaum**, feste Schritte |
| `scripts/life/tram/tram_view.gd` | Darstellung eines Zuges: zwei Wagen (`transit_vehicle.gd`), je Teil ein Quader-Körper, Scheinwerfer, Klänge |
| `scripts/life/transit/` | begehbare Fahrzeuge und Mitfahren, auch für Busse (Abschnitte „Modell und Türen“, „Mitfahren“) |
| `tools/build_transit.py` | baut Bahn, Bus, Türblätter, Balg, Rad aus Grundformen → `assets/vehicles/*.glb` und `data/transit_layout.json` |
| `scripts/life/tram/tram_system.gd` | verbindet alles mit dem Spiel: Hindernis-Abfragen, Tafel, Ereignisse, Dienste |
| `scripts/life/tram/tram_passengers.gd` | Fahrgäste am Bahnsteig: Wartende, Aussteigen, Einsteigen, Flucht (Abschnitt „Fahrgäste“) |
| `scripts/life/tram/tram_boards.gd` | Abfahrtstafeln an den Bahnsteigen, dazu die unsichtbare Schräge über den Stufen (Abschnitt „Bahnsteige und Tafeln“) |
| `tools/stops.py` | baut die Haltestellen: Bahnsteig, Rampen, Stufen, Geländer, Wartehäuschen (läuft in `build_world.py`) |
| `tools/check_tram.gd` | Prüfung ohne Bild |
| `tools/check_stops.gd` | Prüfung der Bahnsteige und Tafeln (`--nur=masse,wege,leute,tafeln`) |
| `tools/shot_stops.gd` | Bilder von Haltestelle, Bahn und Tafel ohne die Stadt, in Sekunden (`--halte=1 --blicke=kante,tafel,… [--nacht=1]`) |
| `tools/check_transit_ride.gd` | Prüfung Einsteigen und Mitfahren, Bahn und Bus (`--nur=bahn\|bus\|rand\|faelle\|halte\|bord`) |
| `tools/shot_transit_ride.gd` | Bilder vom Mitfahren im echten Spiel |
| `tools/transit_inside.py`, `tools/transit_bilder.py` | genauer Innenraum und seine Bilder → `assets/vehicles/transit_innen.glb`, `.jpg` |
| `tools/shot_transit.gd` | Bilder von Bahn und Bus ohne die Stadt (Türen, innen, Nacht, Vollwerbung) |

Die Simulation läuft in den festen Physikschritten (1/60 s). Die Körper der Wagenteile folgen dem Stand je Schritt, die Bilder
werden zwischen zwei Schritten überblendet (`Engine.get_physics_interpolation_fraction()`).

## Gleisdaten (`build_tram.py`)

- Die Linien sind **dieselben wie beim Bau der Welt**: `straighten_stop` (darin `prepare_rails` in `tools/stops.py`) richtet die beiden
  Durchgangsgleise aus, bevor irgendein Werkzeug sie benutzt: gemeinsame Mittellinie, Knicke der Kartendaten geglättet (`SMOOTH`), an
  jedem Halt gerade, Achsabstand mindestens 2 × `TRACK_HALF` = 3,2 m und in Bögen mehr (vorher bis 2,7 m: zwei Bahnen wären
  ineinander gefahren). Kleinster Radius 45 m (vorher 34 m). Der Fahrdraht nimmt genau die Stützpunkte des Gleises (Abweichung 0).
- **Neuer Halt:** Eintrag in `STOPS` (`tools/stops.py`: echter Name, Lage, gerade Länge, Geländer), dann die Bau-Reihenfolge aus
  `karte.md`. Nötig sind rund 64 m, auf denen das Gleis fast gerade ist und auf beiden Seiten 3,5 m Platz bis Fahrbahn und Haus bleiben;
  der stehende Zug darf keine Kreuzung zustellen (Gleiszonen in `lanes.json`). `build_world.py` muss 0 Verstöße melden.
- **Bahnsteig nach den Fotos:** weiße Kante, dunkle Noppenplatten (48 cm), sandgelber Rillenstreifen (30 cm, beginnt 68 cm vor der Kante), dahinter Betonpflaster (`shaders/bahnsteig.gdshader`, wird nass), Wartehäuschen mit Glas an Rücken
  und Seiten und dem Namen des Halts, zwei rote Automaten, Geländer zur Straße (nicht am Chlodwigplatz, dort geht man vom Gehweg direkt hinauf).
- Je Gleis 75 m Auslauf hinter dem Kartenrand an beiden Enden (gerade verlängert): Hier erscheinen und verschwinden Züge. `s` zählt
  vom Anfang des Auslaufs; die Karte liegt zwischen `s = ext` und `s = länge − ext`.
- Haltepunkt `stop_s` = Strecke der **Zugspitze**, wenn der Zug am Bahnsteig steht: 1 m vor dem Ende des Bahnsteigs (wie
  `stops.py`, `stop_span`). Der Zug (zwei Wagen, 58,5 m) steht dann längs am Bahnsteig, Spalt zur Kante 7,9 cm, nichts steht über.
- Tempo-Grenze `vlim` alle 2 m aus dem Kurvenradius: `v ≤ √(1,1 · R)`, nie über 12 m/s, nie unter 3 m/s. Die Sim bremst
  rechtzeitig davor (`cap`, rückwärts gerechnet).
- **Mehrere Halte je Gleis:** `stops` ist eine Liste `{s, platform: [a, b], name, side, main}`, je Bahnsteigfläche aus
  `placement["stops"]["platforms"]` ein Halt (Flächen mit weniger als 6 m Lücke zählen als einer, unter 20 m Länge keiner; Namen aus
  `placement["stops"]["names"]`, sonst `STOP_NAMES`). `side` ist die Seite, auf der die Türen aufgehen. `stop_s` und `platform` bleiben der
  Haupthalt. Fahrplan, Tafeln, Fahrgäste und Mitfahren arbeiten mit der ganzen Liste.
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
  Beim Start läuft der Fahrplan so lange trocken, wie ein Zug über die ganze Strecke braucht: Von Beginn an sind drei bis vier Züge je
  Richtung unterwegs und alle Halte bedient.
- `LINES`: je Linie `[Nummer, Ziel Richtung Gleis 0, Ziel Richtung Gleis 1]`. Die Linien wechseln sich ab. Die Tafel liest diese
  Liste; das Gleis 0 läuft nach Westen, das Gleis 1 nach Osten.
- `VMAX`, `ACCEL`, `BRAKE`, `JERK`: Fahrverhalten. `DWELL_MIN/MAX`, `DOOR_*`: Halt und Türen.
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

Beim Start nimmt das System den Knoten `Stadtbahn` der Welt (nur die drei Wagenteile) heraus; Haltestelle, Bahnsteige und Fahrdraht bleiben.

## Bahnsteige und Tafeln (Auftrag 63)

**Kelchlaternen** (Auftrag 66, nach Fotos des Spielers, Maße geschätzt): `LAMPS` in `tools/stops.py`, fünf je Bahnsteig alle 10 bis 15 m, 4,3 m hoch, die letzte mit zwei Kelchen, an zweien ein schmaler Abfallbehälter. Der Bau
schiebt sie weg von Tafel, Schild, Fahrdrahtmasten und Treppen. Ihr kaltweißes Licht teilt sich das Budget der Straßenlaternen (`StreamLights`), kostet also nichts extra. Auf den Fotos stehen sie mitten auf dem Steig;
unsere Steige sind nur 1,8 m breit, darum stehen sie hinten.

- **Höhe:** Der Bahnsteig liegt 0,60 m über der Straße (`PLATFORM_TOP` in `tools/stops.py`), das sind gemessen 0,61 bis 0,62 m über dem Boden im
  Gleis und 0,555 m über der Schiene. Das Gleis selbst bleibt auf Straßenhöhe, damit Kreisel und Übergänge eben sind. Vorher waren es 0,28 m.
- **Hinauf:** Rampe an beiden Enden (4,6 m, wo der Gehweg kürzer ist, weniger, mindestens 2,4 m), hinten zwei Stufen, überall wo Platz ist, sonst
  Geländer. Über den Stufen liegt eine unsichtbare Schräge (`Boards.build_stair_ramps`): An den echten Kanten blieben Leute hängen. Aus dem
  Gleis kommt man mit einem Sprung (Leertaste) oder über die Rampe.
- **Bahn:** Der Wagenkasten sitzt 0,30 m höher als zuvor (`LIFT` in `build_transit.py`), Fahrgestelle und Stromabnehmer bleiben. Boden und Bahnsteig
  liegen 5 mm auseinander. **Wer `PLATFORM_TOP` ändert, ändert `LIFT` mit**, dazu `STOP_TOP` in `scripts/feel/touch.gd`.
- **Wegenetz:** Bahnsteige, Rampen und Stufen gehören zur Region `cross` (`decks()` in `build_street_net.py`): Wer ein Ziel hat, kommt hinauf,
  Spaziergänger nicht. Verbunden ist nur an Rampenfuß und Stufen, nie über die Kante.
- **Tafeln:** eine je Bahnsteig, quer darüber an einem Mast, von beiden Enden lesbar, gelb auf Schwarz: Linie, Ziel, Minuten der nächsten
  `BOARD_ROWS` (3) Bahnen. „Sofort“ steht da unter `BOARD_NOW` Sekunden oder wenn eine Bahn hält, sonst aufgerundete Minuten. Die Zeiten kommen aus
  der Voraussage für fahrende Züge und aus dem Fahrplan für die übrigen. Den Platz hält `placement["stops"]["displays"]` frei, die Höhe misst ein
  Strahl. Nachts leuchtet die Schrift heller (`BOARD_NIGHT_GAIN`). Weiter als `BOARD_RANGE` rechnet und schreibt keine Tafel, gezeichnet wird
  nur die Seite, die man sieht.

## Bild und Ton

- Zwei Wagen, Kupplung 0,5 m. Jeder Wagen hat zwei lange Endteile und ein kurzes Mittelteil mit hellgrauen Faltenbälgen. Jeder Teil
  sitzt auf zwei Punkten der Gleislinie (Drehgestelle 30 % der Länge von der Mitte); in Kurven knickt der Zug an den Gelenken.
- Weiter als `NEAR_LOD` (48 m): grobe Stufe `Far` ohne Innenraum und Glas.
- Nachts (`DayNight.night` > 0,3): Scheinwerfer (SpotLight, ohne Schatten, nur nahe am Spieler), Innenraum leuchtet über das Material
  (`transit.gdshader`), dazu eine schwache Lampe je Wagen unter `LIGHT_RANGE`. Vorn weiße, hinten rote Lampen.
- Klänge je Zug als `AudioStreamPlayer3D` auf dem Kanal `Effects`: Rollen (Schleife, Lautstärke und Tonhöhe nach Tempo), Klingel,
  Türsignal, Tür, Bremsen. Neu erzeugen: `python3 godot/tools/build_tram_audio.py`.

## Modell und Türen (`tools/build_transit.py`, `scripts/life/transit/transit_vehicle.gd`)

Gebaut nach den Fotos des Spielers (`docs/recherche/chlodwigplatz-fotos.md`): weißer Kasten, nur die Fahrerköpfe rot, dunkle
Einzelfenster, weiße Frontmaske mit rotem Mittelteil und je drei runden Lampen, Zielanzeige gelbgrün auf Schwarz (`Label3D`, vorn,
hinten und seitlich), Einholm-Stromabnehmer am Fahrdraht. Keine Logos. Jeder sechste Zug trägt Vollwerbung (weinrot und gelb,
erfundene Sprüche: `WRAP_EVERY`, `WRAP_TEXTS`).

- **Türen:** Je Endteil zwei Doppeltüren auf beiden Seiten, im Modell wirklich ausgeschnitten. Geschlossen zeichnet das Modell sie
  als `ShutL`/`ShutR`; sobald sie aufgehen, verschwindet das und zwei echte Türblätter (`transit_leaf_tram`: Rahmen, hohes Glas,
  Gummikante) schwenken `LEAF_OUT` heraus und gleiten zur Seite. Nur die Seite des Bahnsteigs öffnet. Beim Schließen blinken Leuchten,
  dazu der Piepton. Wer in der Tür steht, hält sie auf (`hold_doors`, höchstens `DOOR_HOLD_MAX`).
- **Maße** (`data/transit_layout.json`): Türen, Sitze, Haltestangen, `solids` (Kästen, an denen man anstößt), Gelenke. Das Skript misst
  sie beim Bauen; Modell und Bewegung im Wagen können also nicht auseinanderlaufen. Wer das Modell ändert, ändert nur das Skript.
- **Netz (22.12.2026 neu gebaut):** `tools/build_transit.py` setzt die Fahrzeuge zusammen, die Bausteine stehen in `tools/transit_kit.py`
  (Wand mit Fenstern in Gummi, gewölbte Front `Front`, Türöffnung, Türblatt, Sitz, Stange, Dachgerät, Rad), alles auf `car_kit.py`. Maße, Türen,
  Sitze und Layout sind unverändert. Eine Fläche `transit_body` je Knoten; das Alpha der Eckfarbe sagt dem Shader, was leuchtet. Wer die Front
  ändert, lässt hinter den Schriften (`_build_signs`) die Fläche knapp dahinter. Erst mit `--ziel=ORDNER` bauen und ansehen, dann ohne.
  Dreiecke nah: Bahnkopf rund 8800, Mittelteil 2200, Bus 7300 (dazu je Rad 420), je Türblatt rund 330. Seit dem neuen Innenraum (nächster Abschnitt)
  liegt alles Innere im eigenen Knoten `Mitte` derselben Datei.

## Innenraum (23.12.2026, `tools/transit_inside.py`, `transit_inside.gdshader`)

Rückmeldung des Spielers: Innen sah die Bahn schlechter aus als die übrigen Modelle. Jetzt gelten dort dieselben Mittel wie in den Läden
(`tools/shopkit.py`: gemeinsame Oberflächen mit Relief, gerechnete Verdeckung je Ecke, Gebrauchsspuren, aber geputzt), für Bahn und Bus aus
denselben Bausteinen: Sitzschalen mit Polster, Stangen mit Tellern und Schellen, Halteschlaufen, Haltewunschtaster, Entwerter, Fenster mit Gummi
und Kippklappe, Nothammer, Notruf, Nothahn, Heizleiste, Türkasten mit Linienplan und Türlicht, geriffelte Trittkante mit gelber Nase, dunkler
Türbereich, Decke mit Lichtband, Klappen, Lüftung, Lautsprecher und Kamera, Werbung in der Deckenrundung, Portal am Gelenk mit Aushang,
Feuerlöscher und Mülleimer, Wellenbalg mit Riffelblech, Fahrerraum mit Pult, Bildschirmen, Hebel und Sitz, im Bus Zahltisch und Lenkrad.

**Drei Stufen**, umgeschaltet in `transit_vehicle.gd`:

| Abstand | was gezeichnet wird |
| --- | --- |
| an Bord bis `INNER_RANGE` (13 m je Fahrzeugteil), draußen bis `INNER_RANGE_OUT` (8 m) | Kasten (`Body`) und der genaue Innenraum (`transit_innen.glb`, wirft keinen Schatten); der einfache (`Mitte`) wirft nur noch dessen Schatten |
| bis `NEAR_LOD` (48 m) | ein Netz aus `Body` und `Mitte` (`Models.whole`), so viele Aufrufe wie früher |
| dahinter | `Far` wie bisher |

- **Woher die Plätze kommen:** `transit_kit.py` führt beim Bauen Protokoll (`Skin.note`: Wand, Tür, Sitz, Stange, Windfang …), und
  `transit_inside.py` setzt das ausgearbeitete Stück genau dorthin. Wer einen Sitz verschiebt, ändert nur `build_transit.py`; Layout, einfacher
  und genauer Innenraum wandern zusammen. Rote Polster sind die Vorrangplätze gleich hinter einer Tür (`cush`).
- **Bauen:** `python3 tools/build_transit.py`, danach `--import`. Es schreibt auch `transit_innen.glb` und `transit_innen.jpg` (vier Felder: zwei
  kachelbare Sitzstoffe, zwei Felder mit Aushängen, Schildern und Anzeigen aus `tools/transit_bilder.py`). `transit_innen.glb.import` braucht
  `force_disable_compression`, weil UV2 eine gepackte Zahl trägt. Alle Bilder sind gezeichnet und erfunden, Halte nur Schönhauser Straße, Ubierring,
  Chlodwigplatz, Ulrepforte.
- **Shader:** wie `shop_model.gdshader`, aber die Spuren hängen am Fahrzeug (sonst schwämmen sie beim Fahren), das Licht der zwei Lichtbänder ist
  gerechnet (`baender`, nachts stärker), der Gelenkboden knickt mit (`kink`). Kennzeichen 128 in UV2.x: an Leuchtendem Türlicht (`door`), sonst Fahrerraum.
- **Kosten** (`shot_transit.gd`, ganzes Bild samt Schattenlauf). Auf mittlere Entfernung und weit weg bleibt es bei den alten Aufrufen.

| Blick | Dreiecke vorher → nachher | Zeichenaufrufe |
| --- | --- | --- |
| Bahn, im Gang nach hinten (ganzer Zug mit zwei Gelenken im Bild) | 46 600 → 161 300 | 38 → 43 |
| Bahn, im Gang nach vorn | 19 700 → 69 400 | 23 → 24 |
| Bahn, im Mittelteil | 44 900 → 106 200 | 39 → 44 |
| Bus, im Gang | 18 600 → 61 600 | 13 → 14 |
| Bahn von draußen, ganz im Bild | 32 800 → 35 100 | 30 → 30 |
| Bus von draußen, ganz im Bild | 19 500 → 20 400 | 16 → 16 |

  Der genaue Innenraum allein: Bahnkopf 52 200, Mittelteil 11 600, Bus 45 400, Balg 1 000 Dreiecke, je eine Fläche und ein Material für alles.

- **Prüfen:** `tools/check_transit_inside.gd` misst am fertigen Netz: Polster auf 0,46 m und Lehne an jedem Sitz des Layouts, Stange in Reichweite
  jedes Stehplatzes, Türen und Gang frei, jedes Hindernis sichtbar, nichts schwebt (jedes Stück berührt ein anderes), Budget, Umschalten der Stufen.
  Ansehen: `shot_transit.gd -- --reihe=<Datei> --bild=<Ordner>` rendert viele Kameras in einem Lauf.
- **Grenzen:** Stehende Fahrgäste lassen die Arme hängen, niemand greift wirklich an die Stange. Der Wechsel zwischen genauem und einfachem Innenraum
  ist an Bord im hinteren Wagenteil zu sehen, wenn man darauf achtet. Die Bildschirme im Pult sind gemalt und zeigen immer dasselbe.

## Mitfahren (`scripts/life/transit/transit_ride.gd`, System `transit`)

Man geht zu Fuß durch die offene Tür (oder E davor), läuft im fahrenden Wagen herum, setzt sich (E auf einen freien Sitz), schaut
hinaus und geht am nächsten Halt wieder hinaus. Das gilt für Bahn und Bus gleich.

- **Ohne Physikkörper:** An Bord lebt der Spieler im „Gang“ des Fahrzeugs (`lp` = x nach rechts, y Höhe, z Meter hinter der Nase).
  Das System rechnet dort Laufen, Springen und Anstoßen (`solids`) und setzt den Spieler jedes Bild auf die **gezeichnete** Lage des
  Wagens (`process_priority` 60, nach Bahn und Verkehr). Deshalb rutscht, zittert und fällt niemand. An den Gelenken wird
  zwischen den Teilen überblendet. Kollision und Sicherheitsnetz des Spielers ruhen so lange.
- **Andocken:** `player.ride` zeigt auf das System; `Player` ruft dann `move()` statt seines eigenen Laufens und fragt
  `hint()`/`use()` für E. `main.player_mode()` meldet `"ride"`. Ereignisse `transit_boarded` und `transit_left`, dazu `rain_shelter` (an Bord regnet es nicht).
- **Kartenrand:** `RIDE_EDGE` Meter davor blendet das Bild ab, das Fahrzeug wendet, `RIDE_TURN_MINUTES` Spielminuten vergehen, und die
  Fahrt geht zurück: die Bahn auf dem Gegengleis (`tram_system.turn_around`), der Bus auf der Linie, die an diesem Rand am nächsten
  beginnt (`traffic_system.turn_bus`). Der Spieler bleibt auf seinem Platz. Gelesen wird die Länge aus `tram.json`/`lanes.json`, keine feste
  Kartengröße.
- **Speichern an Bord:** Der Spielstand bekommt den Punkt der nächsten Haltestelle (`save_point()`); nach dem Laden steht man dort.
- **Tod, Festnahme, Neues Spiel, Testmenü:** Wer weiter als `RIDE_MOVED` von seinem Platz versetzt wird, ist ausgestiegen.
  Verschwindet das Fahrzeug, steht der Spieler an der Haltestelle. Steht der Wagen `RIDE_FORCE_AFTER` Sekunden auf der Strecke, geht
  an der Tür die Notöffnung (E).
- **Andere Fahrgäste** (`transit_riders.gd`): Figuren auf Sitzen und an Haltestangen, nur nah an der Kamera (`RIDER_RANGE`), höchstens
  `RIDER_MAX` je Wagen. Wer einsteigt, geht vom Bahnsteig durch die Tür an seinen Platz; wer aussteigt, geht vom Platz durch die Tür
  hinaus und wird draußen ein gewöhnlicher Passant mit demselben Aussehen (dafür frisch gebaut; alle anderen kommen aus dem Vorrat).

Aufstehen (Auftrag 63): `player.sit_drop` blieb nach dem Aufstehen stehen, die Augen waren bis zum Aussteigen 47 cm zu tief. Jetzt gehen Hinsetzen und Aufstehen
über dieselbe Kurve (`RIDE_SIT_TIME`, 0,7 s), auch auf der erhöhten Rückbank. Fahrgäste neben dir sitzen etwas weiter vorn (`SEAT_FORWARD`), damit kein Ärmel im
Bild hängt. Die Polizei holt dich mit `escort(tür)` heraus (docs/fahndung.md, „Im Bus und in der Bahn“). Prüfung `tools/check_sit.gd` (Bahn, Bus, Bank, Auto).

## Treffer an Bord und selbst fahren (Auftrag 67)

- **Treffer:** Fahrgäste und Fahrer sind `SeatedPerson` (`waffen.md`, „Alle Figuren sind treffbar“), von außen durch die Scheibe und von innen. Die Scheibe
  bekommt ein Loch (`glass_hit`, höchstens `HOLES_MAX`). Tote bleiben im Wagen liegen, auch wenn man weggeht und wiederkommt.
- **Notbremse:** Wird jemand getroffen, hält der Zug (`emergency_stop`), die Türen gehen auf, die Leute rennen hinaus und laufen draußen als Passanten weiter
  (`_ran_out`). Lebt der Fahrer, geht es nach `HALT_SCARE` Sekunden weiter.
- **Totmann:** Stirbt der Fahrer, bremst der Zug von selbst. Hinten an der Kabinentür erscheint „E  Fahrerplatz übernehmen“; der Tote liegt danach im Gang.
- **Fahren** (`TransitRide._drive`, `TramSim._update_hand`): **W** fahren, **S** bremsen, **Leertaste** Notbremse, **X** Türen (nur im Stand), **B** Klingel, **E** aufstehen.
  Der Zug bleibt derselbe `Train` der Simulation (`manual`), er bleibt im Gleis und meldet dem Verkehr seinen Weg voraus. Steht er, rechnet der Verkehr mit
  einem stehenden Zug, sonst damit, dass er weiterfährt.
- **Sicherung** (`guard`): vor Fahrzeugen im Gleis, vor dem Vordermann und in Kurven bremst der Zug von selbst. Vor Menschen nicht: Wer jemanden überfährt, ist es gewesen.
- **Danach:** Steht man auf, bleibt der Zug stehen. Ist man `RELIEF_NEAR` Meter weg und `RELIEF_AFTER` Sekunden vorbei (spätestens `RELIEF_MAX`), übernimmt eine Ablösung,
  und der Betrieb geht weiter. So lange steht das Gleis; die Züge dahinter warten mit Abstand.
- Stellwerte `HAND_*`, `HALT_SCARE`, `RELIEF_*` in `tram_balance.gd`. Prüfung `check_everyone_hit.gd -- --nur=bahn` und `--nur=steuer`.

## Prüfung

`timeout 280 godot --headless --path godot --script tools/check_tram.gd` (immer mit `export XDG_DATA_HOME=/tmp/godot-xdg-<name>`).
Prüft Gleisdaten, 15 Minuten Betrieb im Zeitraffer (54 000 Schritte in unter 10 s), Tafel gegen echte Ankünfte, dichten Verkehr,
Hindernisse (Auto, Spieler, Passant, Sprung vor den Zug), `blocked_in`, `tracks`, `--tram=0`.

`tools/check_transit_inside.gd` prüft den Innenraum (Abschnitt „Innenraum“).

`tools/check_stops.gd` (Auftrag 63) misst alle acht Bahnsteige: Höhe der Kante, Wagenboden, ebene Übergänge, Stufen und Rampen mit den echten
Tasten, Sprung aus dem Gleis, Wegenetz und eine Person mit Ziel, Tafeln gegen die Simulation. Die vier Teile (`--nur=`) laufen auch nebeneinander.

## Bekannte Grenzen

- Der Takt läuft in Echtzeit-Sekunden, unabhängig von der Spieluhr (die Uhr beeinflusst nur Tag- und Nachttakt und das Licht).
- Zwei Wagen sind immer gekuppelt; zwischen ihnen kann man nicht durchgehen (wie im Vorbild).
- Fährt der Spieler nicht mit, verschwinden Züge im Auslauf hinter dem Kartenrand.
- Fahrgäste im Wagen sind keine Körper: Man läuft durch sie hindurch. Treffbar sind sie seit Auftrag 67 (unten).
- Es gibt keine Fahrkarten und keine Kontrolle.
- Auf den Bahnsteig führt das Navigationsnetz nur Leute mit Ziel (Ebene 2, seit Auftrag 63). Die Fahrgäste gehen weiter eigene Wege längs des Bahnsteigs (`Pedestrian.walk_path`, ohne Ausweichrechnung des Netzes; Punkte alle 3 m, 2,7 bis 2,9 m von der Gleisachse); erst hinter den Rampen übernimmt die Navigation (Abgegangene laufen als Passanten weiter). Was hinter den zwei Ausgängen je Bahnsteig liegt, ist nicht nachgemessen.
- Am Alten Hafen (Gleis 0) ragt eine Hausecke rund 10 cm über den hinteren Rand des Bahnsteigs; das war schon vorher so, die Rampe ist dort kürzer.
- Aussteigende, die am Ausgang noch im Bild sind, bleiben als Passanten, bis sie außer Sicht oder weit weg sind; wer den Bahnsteig nie verlässt, weil der Spieler zusieht, bleibt also stehen oder spaziert.
- Hindernisse unter 1,45 m Abstand zur Gleisachse zählen; wer genau an der Bahnsteigkante steht (ab 1,62 m), wird nicht erkannt.
- Der Spielstand speichert keine Züge: nach dem Laden läuft der Fahrplan neu an.
- `blocked_in` sagt nur, was die Voraussage ohne Hindernisse erwartet; ein Zug, der gerade vor einem Hindernis steht, gilt als
  „fährt gleich weiter“ (vorsichtig, nie zu wenig).

## Tafeln und Schilder nach Fotos (23.12.2026)

Die Abfahrtstafeln (`tram_boards.gd`) sind blau mit weißer Schrift: Wochentag und Uhr, vier Bahnen, Laufzeile. Zahlen in `tram_balance.gd` (`BOARD_*`).
Daneben steht an jedem Bahnsteig ein rotes Stationsschild (`tram_signs.gd`, `SIGN_*`) mit Name, Linie und Weg; die Wege stammen aus dem Netzplan
(`SIGN_WAY`). Es wird beim Start gebaut, die Welt muss dafür nicht neu gebaut werden. Prüfung: `check_stops --nur=tafeln,schilder`, Bilder:
`shot_stops.gd --blicke=nah,schild`. Logos, Fahrplantexte und Werbung von den Fotos bleiben draußen.

## Stau am Platz (23.12.2026)

Wartet eine Bahn vor Leuten, klingelt sie und schickt das Ereignis `horn` (`who = "tram"`), dann gehen sie zur Seite. Wer am Übergang wartet und dabei
im Lichtraum steht (`in_clearance`, `WAIT_CLEAR`), geht einen Schritt zurück: Sonst hielt die Bahn für ihn, er wartete auf die Bahn, und dahinter
stand der ganze Platz (bis zu 33 % der Autos, jetzt unter 1 %).

## Neue Bahnen ohne Zwischenhalt am Nullpunkt (Auftrag 67)

Die Körper einer neuen Bahn werden erst an ihren Platz gestellt und dann in die Welt gehängt (`tram_view.gd`, `build`). Andersherum lagen sie
einen Physikschritt lang am Nullpunkt der Karte und erfassten dort den Spieler. Das gilt für jeden Körper mit `sync_to_physics`.
