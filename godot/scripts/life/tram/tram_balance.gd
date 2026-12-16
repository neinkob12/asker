extends RefCounted
## Stellwerte der Stadtbahn (Auftrag 54, Teil Bahn). Alles, was man zum Einstellen von Takt, Fahrverhalten und Anzeige braucht,
## steht hier und nirgends sonst. Einheiten: Meter, Sekunden, m/s, m/s². Beschrieben in docs/bahn.md.

# --- Takt (Sekunden zwischen zwei Zügen je Richtung; gerafft wie im Browser-Spiel, life/transit.ts)
const HEADWAY_DAY := 105.0
const HEADWAY_NIGHT := 270.0
const HEADWAY_JITTER := 0.12          # +- Anteil der Zufallsabweichung
const HEADWAY_MIN := 80.0
const NIGHT_FROM_HOUR := 22.5         # ab dann und bis NIGHT_TO_HOUR fährt der Nachttakt
const NIGHT_TO_HOUR := 5.5
const LIGHTS_ON_NIGHT := 0.3          # Scheinwerfer an, sobald DayNight.night darüber liegt
const SEED := 54054

# --- Halt
const DWELL_MIN := 21.0               # Haltezeit zwischen DWELL_MIN und DWELL_MAX (gewürfelt aus dem Samen des Zuges)
const DWELL_MAX := 26.0
const DOOR_OPEN_DELAY := 1.4          # Türen gehen so lange nach dem Stehen auf
const DOOR_TIME := 2.0                # Dauer des Öffnens und Schließens
const DOOR_CLOSE_LEAD := 4.6          # Türen beginnen so lange vor der Abfahrt zu schließen (dazu Piepton)
const STOP_TOLERANCE := 0.5           # Soll: Zugspitze höchstens so weit vom Haltepunkt (Prüfung)

# --- Fahrverhalten
const VMAX := 12.0                    # Höchsttempo (m/s); Kurven begrenzt die Gleisdatei (tram.json: vlim)
const ACCEL := 1.0                    # größte Beschleunigung im Fahrgastbetrieb
const BRAKE := 1.0                    # größte Bremsung im Fahrgastbetrieb (auch der Planwert für Halt und Hindernis)
const JERK := 0.8                     # größter Ruck im Fahrgastbetrieb
const BRAKE_EMERGENCY := 2.8          # Notbremsung (nur, wenn es mit BRAKE nicht mehr reicht)
const JERK_EMERGENCY := 5.0
const SPEED_GAIN := 1.4               # Regler: Soll-Beschleunigung = Gain * (Soll-Tempo - Tempo)
const LOOKAHEAD := 110.0              # so weit voraus werden Tempo-Grenzen (Kurven) beachtet
const LOOKAHEAD_STEP := 6.0
const ENTRY_GAP := 14.0               # Abstand der Zugschwänze, bei dem ein neuer Zug einfahren darf
const FOLLOW_GAP := 12.0              # Mindestabstand zum Zug davor (Schwanz bis Spitze), danach bremst der Zug dahinter
const SPAWN_BEHIND := 20.0            # Zugspitze erscheint so weit hinter dem Kartenrand (Auslauf der Gleisdatei)

# --- Hindernisse im Gleis
const SCAN_EVERY := 0.1               # Sekunden zwischen zwei Abfragen je Zug
const SCAN_BOX := Vector3(2.9, 2.2, 4.0)   # Breite (halbe 1,45 m: schmaler als der Zug, Bahnsteigkante liegt bei 1,62), Höhe, Länge je Abfrage
const SCAN_MASK := 2 | 4 | 8          # Spieler, Fahrzeuge, Passanten
const SCAN_RESERVE := 14.0            # Weg über den Bremsweg hinaus
const OBSTACLE_GAP := 4.0             # so weit vor dem Hindernis bleibt der Zug stehen (Anfang der ersten belegten Abfrage minus das)
const OBSTACLE_HOLD := 0.6            # nach dem Wegräumen so lange Sekunden noch stehen bleiben (kein Flackern)
const PLAYER_CORRIDOR := 1.3          # Spieler zu Fuß: näher als das an der Gleisachse zählt als im Gleis
const BELL_EVERY := 3.0               # Klingel alle so viele Sekunden, solange ein Hindernis im Weg steht
const PUSH_SPEED_MIN := 0.8           # ab diesem Tempo stößt der Zug den Spieler weg
const PUSH_DAMAGE := 14.0             # Grundschaden plus PUSH_DAMAGE_PER_MS je m/s
const PUSH_DAMAGE_PER_MS := 3.0
const PUSH_COOLDOWN := 1.5

# --- Voraussage (für `blocked_in` und die Tafel)
const PREDICT_DT := 0.2
const PREDICT_SECONDS := 14.0
const PREDICT_EVERY := 0.5

# --- Zug
const COUPLER_GAP := 0.5              # Lücke zwischen den beiden gekuppelten Wagen
const WAGONS := 2                     # Wagen je Zug (Führerstand, Mittelteil, Führerstand)
const BOGIE_FRAC := 0.30              # Drehgestell-Abstand von der Mitte eines Teils, Anteil seiner Länge
const BODY_HEIGHT := 3.4              # Höhe des Kollisionskastens
const RIDE_DROP := 0.025              # Modell-Unterkante liegt so viel unter dem Schienenkopf (Spurkranz, wie die stehende Bahn)
const NEAR_LOD := 45.0                # weiter weg vom Spieler: grobes Modell
const LIGHT_RANGE := 160.0            # Scheinwerfer nur so nah am Spieler

# --- Linien und Ziele (erfunden, kein Logo): [Nummer, Ziel Richtung Gleis 0, Ziel Richtung Gleis 1]
const LINES := [
	["5", "Rheinufer", "Südtor-Ring"],
	["11", "Markt", "Dom-Allee"],
]
const STOP_NAME := "Südtor"
const BOARD_PREFIX := "5  Südtor"     # so beginnt der Text der Abfahrtstafel der Welt (world_builder.gd, BOARD_TEXT["screen"])
const BOARD_EVERY := 1.0
const BOARD_ROWS := 2

# --- Klänge (tools/build_tram_audio.py → assets/audio/tram/)
const AUDIO_DIR := "res://assets/audio/tram/"
const ROLL_DB := -8.0
const FX_DB := -2.0
