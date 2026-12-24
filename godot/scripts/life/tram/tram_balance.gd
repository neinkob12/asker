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
const DOOR_HOLD_MAX := 20.0            # steht der Spieler in der Tür, wartet der Zug höchstens so lange (Auftrag 56)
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

# --- Notbremse und Spieler am Steuer (Auftrag 67)
const HAND_ACCEL := 1.25              # Fahrhebel ganz vorn (m/s²)
const HAND_BRAKE := 1.7               # Bremse (S)
const HAND_ROLL := 0.06               # rollt aus, wenn man nichts drückt
const HAND_JERK := 2.5
const HAND_PASS := 12.0               # so weit hinter dem Haltepunkt zählt der Halt als vorbei
const HALT_SCARE := 22.0              # Sekunden, die der Zug nach einem Schreck steht, wenn der Fahrer noch lebt
const RELIEF_AFTER := 60.0            # so lange ohne Spieler am Steuer, dann übernimmt eine Ablösung …
const RELIEF_NEAR := 25.0             # … aber nicht vor seinen Augen, solange er näher ist als das (m)
const RELIEF_MAX := 150.0             # spätestens dann doch: Der Platz soll nicht ewig stehen

# --- Hindernisse im Gleis
const SCAN_EVERY := 0.1               # Sekunden zwischen zwei Abfragen je Zug
const SCAN_BOX := Vector3(2.9, 2.2, 4.0)   # Breite (halbe 1,45 m: schmaler als der Zug, Bahnsteigkante liegt bei 1,62), Höhe, Länge je Abfrage
const SCAN_MASK := 2 | 4 | 8          # Spieler, Fahrzeuge, Passanten
const SCAN_RESERVE := 14.0            # Weg über den Bremsweg hinaus
const OBSTACLE_GAP := 4.0             # so weit vor dem Hindernis bleibt der Zug stehen (Anfang der ersten belegten Abfrage minus das)
const OBSTACLE_HOLD := 0.6            # nach dem Wegräumen so lange Sekunden noch stehen bleiben (kein Flackern)
const PLAYER_CORRIDOR := 1.3          # Spieler zu Fuß: näher als das an der Gleisachse zählt als im Gleis
const WAIT_CLEAR := 0.45              # so weit neben dem Zug muss stehen, wer am Übergang wartet (sonst hält die Bahn für ihn)
const BELL_WAY_SPEED := 3.0           # langsamer als das (m/s) heißt die Klingel „geh zur Seite“ (Ereignis `horn`)
const BELL_WAY_HALF := 1.25           # so weit neben der Gleismitte gilt jemand als im Weg (dazu HORN_SIDE), frei ist er ab HORN_CLEAR mehr
const BELL_EVERY := 3.0               # Klingel alle so viele Sekunden, solange ein Hindernis im Weg steht
const PUSH_SPEED_MIN := 0.8           # ab diesem Tempo stößt der Zug den Spieler weg
const PUSH_DAMAGE := 14.0             # Grundschaden plus PUSH_DAMAGE_PER_MS je m/s
const PUSH_DAMAGE_PER_MS := 3.0
const PUSH_COOLDOWN := 1.5

# --- Voraussage (für `blocked_in` und die Tafel)
const PREDICT_DT := 0.2
const PREDICT_SECONDS := 14.0
const FULL_RATE_DIST := 150.0         # bis hierhin (Meter von der Kamera zum Zug) wird der Zug in jedem Bild gesetzt
const FAR_STRIDE := 2                 # dahinter jedes zweite Bild
const SLOW_RATE_DIST := 260.0         # und ab hier
const SLOW_STRIDE := 6                # jedes sechste (10-mal je Sekunde: ein Zug rückt dabei höchstens gut einen Meter weiter)
const PREDICT_EVERY := 0.5

# --- Zug
const COUPLER_GAP := 0.5              # Lücke zwischen den beiden gekuppelten Wagen
const WAGONS := 2                     # Wagen je Zug (Führerstand, Mittelteil, Führerstand)
const BOGIE_FRAC := 0.30              # Drehgestell-Abstand von der Mitte eines Teils, Anteil seiner Länge
const BODY_HEIGHT := 3.7              # Höhe des Kollisionskastens
const RIDE_DROP := 0.025              # Modell-Unterkante liegt so viel unter dem Schienenkopf (Spurkranz, wie die stehende Bahn)
const NEAR_LOD := 45.0                # weiter weg vom Spieler: grobes Modell
const LIGHT_RANGE := 160.0            # Scheinwerfer nur so nah am Spieler

# --- Linien und Ziele (erfunden, kein Logo): [Nummer, Ziel Richtung Gleis 0, Ziel Richtung Gleis 1]
const LINES := [
	["15", "Chorweiler", "Ubierring"],
	["16", "Niehl", "Bad Godesberg"],
]
const STOP_NAME := "Chlodwigplatz"
const STOP_NAMES := ["Chlodwigplatz", "Ulrepforte", "Eifelstraße", "Barbarossaplatz", "Heinrich-Lübke-Ufer", "Schönhauser Straße", "Ubierring"]   # weitere Halte, falls die Welt keine Namen liefert
const BOARD_EVERY := 1.0
const STAIR_NOSE := 0.3               # so weit vor der untersten Stufe beginnt die Schräge über den Stufen (Tiefe einer Stufe)
const BOARD_ROWS := 4
# --- Abfahrtstafeln (tram_boards.gd). Maße in Metern, gemessen ab der Oberkante des Bahnsteigs
const BOARD_SIZE := Vector3(2.2, 1.04, 0.18)      # Gehäuse: quer zum Gleis, hoch, dick
const BOARD_HEIGHT := 2.95            # Mitte des Gehäuses: darunter bleiben 2,5 m frei
const BOARD_SHIFT := 0.15             # Mitte des Gehäuses vom Mast aus zum Gleis hin (Rand bleibt 40 cm neben der Bahn)
const BOARD_FONT := "res://assets/fonts/BarlowSemiCondensed-SemiBold.ttf"
const BOARD_FONT_SIZE := 72
const BOARD_LETTER := 0.165           # Schriftgröße: Großbuchstaben 11 cm hoch
const BOARD_HEAD := 0.14              # Kopfzeile (Tag, Uhr), Zeile einer Bahn und Laufzeile (m)
const BOARD_ROW := 0.168
const BOARD_FOOT := 0.14
const BOARD_BAND := [Color(0.012, 0.03, 0.30), Color(0.05, 0.13, 0.62)]      # Streifen der Zeilen im Wechsel, Kopf und Fuß dunkel
const BOARD_CHIP := 0.24              # weißes Feld der Liniennummer
const BOARD_LINE_COLOR := Color(0.02, 0.03, 0.10)
const BOARD_NEWS := "Bitte beim Einsteigen auf den Spalt achten  +++  Nachts fahren die Bahnen seltener  +++  Tickets am roten Automaten  +++  "
const BOARD_NEWS_WIDTH := 46          # so viele Zeichen der Laufzeile sind zu sehen
const BOARD_DEST_AT := 0.29           # hier beginnt das Ziel (hinter der Liniennummer)
const BOARD_COLOR := Color(0.96, 0.97, 1.0)
const BOARD_NIGHT_GAIN := 1.5         # nachts so viel heller
const BOARD_RANGE := 70.0             # weiter weg: keine Schrift, keine Rechnung
const BOARD_CASE_RANGE := 220.0
# Stationsschild am Bahnsteig (tram_signs.gd): rot mit weißem Rand, darunter die Linie und ihr Weg
const SIGN_BACK := 14.1               # so weit hinter dem Mast der Abfahrtstafel
const SIGN_SIZE := Vector2(1.6, 0.42)
const SIGN_TOP := 2.35                # Oberkante über dem Bahnsteig
const SIGN_STRIP := 0.2
const SIGN_RED := Color(0.66, 0.05, 0.06)
const SIGN_RANGE := 60.0
## Weg der ersten Linie je Richtung (Gleis 0 und 1); der Halt selbst fällt weg.
const SIGN_WAY := [["Eifelstraße", "Barbarossaplatz", "Rudolfplatz", "Friesenplatz", "Ebertplatz", "Nippes", "Chorweiler"], ["Chlodwigplatz", "Ubierring", "Schönhauser Straße", "Rodenkirchen", "Wesseling", "Bad Godesberg"]]
const BOARD_NOW := 30.0               # Sekunden: ab hier steht „Sofort“

# --- Klänge (tools/build_tram_audio.py → assets/audio/tram/)
const AUDIO_DIR := "res://assets/audio/tram/"
const ROLL_DB := -8.0
const FX_DB := -2.0

# --- Fahrgäste am Bahnsteig (tram_passengers.gd)
const PAX_MAX := 12                   # so viele Figuren höchstens gleichzeitig (Wartende, Aussteigende, Einsteigende, Abgehende)
# Wartende je Bahnsteig nach Stunde: [von, bis, wenigstens, höchstens]; die Zahl wird alle PAX_REROLL Sekunden neu gewürfelt
const PAX_WAIT_BY_HOUR := [[6.0, 9.0, 3, 5], [9.0, 17.0, 2, 6], [17.0, 20.0, 2, 5], [20.0, 23.0, 1, 3], [23.0, 24.0, 0, 2], [0.0, 6.0, 0, 2]]
const PAX_ALIGHT_RESERVE := 3         # so viele Plätze der Obergrenze bleiben für Aussteigende frei (Wartende füllen nur bis PAX_MAX minus das)
const PAX_PLACE_RANGE := 160.0          # bei mehreren Halten je Gleis: nur Bahnsteige so nah am Spieler haben Fahrgäste (Auftrag 56)
const PAX_REROLL := 90.0
const PAX_REFILL_EVERY := 6.0         # so oft kommt höchstens eine neue Person über die Rampe
const PAX_AXIS_MIN := 1.7             # niemand ist näher als das an der Gleisachse (Prüfung)
const PAX_WAIT_LAT := [2.7, 3.5]      # Querabstand der Warteplätze von der Gleisachse (Kante liegt bei 1,62 m, also mind. 1 m davon weg)
const PAX_SPOT_STEP := 1.8            # Abstand der Warteplätze entlang des Bahnsteigs
const PAX_SPOT_GAP := 1.5             # zwei Wartende stehen mindestens so weit auseinander
const PAX_DOOR_LAT := 2.1             # Aussteigende erscheinen so weit von der Gleisachse an der Tür
const PAX_DOOR_S := [5.35, 9.62, 19.38, 23.65, 34.85, 39.12, 48.88, 53.15]   # Türen: Abstand hinter der Zugspitze (transit_layout.json, zweiter Wagen + 29,5)
const PAX_ALIGHT := [2, 5]            # so viele steigen je Halt aus (und noch Platz da ist)
const PAX_BOARD := [2, 4]             # so viele Wartende gehen je Halt zur Tür
const PAX_WALK_SPEED := 1.7           # Tempo zur Tür und zum Ausgang
const PAX_BOARD_REACH := 1.1          # so nah an der Tür steigt jemand ein
const PAX_BOARD_NAV := 3.5            # endet die Navigation so nah an der Tür, gilt die Person als angekommen
const PAX_LATE := 0.3                 # nach DOOR_CLOSE_LEAD + das steigt niemand mehr ein
const PAX_FREE_DIST := 45.0           # weiter weg vom Spieler (oder außer Sicht) verschwinden Abgegangene
const PAX_STRAY_MIN := 8.0            # so lange laufen Abgegangene mindestens als Passanten herum
const PAX_PANIC_RADIUS := 45.0        # Schüsse in dieser Nähe lassen Wartende weglaufen
const PAX_PLAYER_GAP := 1.1           # näher steht ein Wartender nicht am Spieler (weicht zur Seite)
const PAX_NO_POP_DIST := 30.0         # Nachschub erscheint nicht im Blickfeld des Spielers näher als das
const PAX_PHONE_SHARE := 0.45         # so viele Wartende schauen aufs Handy
const PAX_SPOT_RADIUS := 0.42         # Warteplätze müssen für eine Person frei sein (Kapsel, Meter): sonst steht sie eine Handbreit davor
const PAX_SPOT_HEIGHT := 1.7
const PAX_STUCK_MOVE := 0.5           # weniger Weg als das in einer Sekunde (im Zustand ORDER) zählt als festgefahren
const PAX_STUCK_TIME := 6.0           # so viele solche Sekunden nacheinander, dann wird die Person umgesetzt
const PAX_LOST_MAX := 75.0            # so lange darf eine Person höchstens zu ihrem Platz oder Ausgang unterwegs sein (Sekunden)
