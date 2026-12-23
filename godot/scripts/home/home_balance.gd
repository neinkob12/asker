class_name HomeBalance
extends RefCounted
## Stellwerte der eigenen Wohnung (Auftrag 56, Strang `wohnung`, Beschreibung: docs/wohnung.md). Längen in Metern, Zeiten in Sekunden,
## wenn nicht anders gesagt. Lokale Maße: x von der Straße durch die Durchfahrt in den Hof, z quer dazu nach rechts, Ursprung an der linken vorderen Hofecke.

const ENABLED := true                    # ganzes System (false: nur die Baulücke der Karte)
const START_AT_HOME := true              # ein echtes neues Spiel beginnt mit dem Aufwachen im Bett (Prüfläufe nur mit `--home=1`)
const WAKE_AT_HOME := true               # nach dem Aufgeben und nach einer Festnahme zu Hause aufwachen statt am Büdchen

# --- Adresse ---
const HOUSE_NUMBER := "108"              # ERFUNDEN: die einzige Stelle mit einer Hausnummer
const STREET := "Elsaßstraße"
const MARKER_LABEL := "Deine Wohnung"

# --- Räume (müssen zu tools/home_yard.py passen: Öffnungen, HALL, FLAT). Nach einem Video des Spielers: Eingang hinten links im Hof,
# Treppenhaus, rechts die Wohnungstür, dahinter Zimmer, Küche, Bad ---
const FLOOR_Y := 0.16                    # Fußboden (Gehweg liegt auf 0,14)
const HALL_H := 4.36                     # Decke im Treppenhaus
const FLAT_H := 3.26                     # Decke in Zimmer und Küche (Altbau)
const BATH_H := 2.74                     # abgehängte Decke im Bad
const HALL_X0 := 17.35                   # Treppenhaus
const HALL_X1 := 20.95
const HALL_Z0 := -6.0
const HALL_Z1 := -0.42
const WALL_X := 21.40                    # Wand zwischen Treppenhaus und Zimmer (Seite des Zimmers), darin die Wohnungstür (z von, bis)
const FLAT_DOOR := Vector2(-1.85, -0.90)
## Die Wohnung ist in eigenen Maßen gezeichnet und steht um 90° gedreht im Haus (`FLAT`): x von der Wand mit dem Bett zur Wand mit der
## Küchentür, z von der Schrankwand zur Wand mit der Wohnungstür. Im Uhrzeigersinn: Schrank, Küchentür, Schräge mit Fenster, Wohnungstür,
## Schreibtisch, Bett. Punkte im Haus: `HomeBalance.FLAT * punkt`.
const FLAT := Transform3D(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(23.4, 0, -24.0))
const ROOM_X0 := 20.00                   # Zimmer
const SPLIT_X := 25.10
const ROOM_Z0 := -2.60
const ROOM_Z1 := 2.00
const SLANT := Vector2(23.68, 2.00)      # Schräge zwischen Wohnungstür und Küchenwand: Anfang (x, z) und Länge, läuft unter 45° bis (SPLIT_X, 0.58)
const SLANT_LEN := 2.008
const KITCHEN_X0 := 25.25                # Küche
const KITCHEN_X1 := 28.55
const KITCHEN_Z0 := -2.57
const KITCHEN_Z1 := 0.23
const BATH_X0 := 28.70                   # Bad (gleiche Breite wie die Küche)
const END_X := 30.35
const KITCHEN_DOOR := Vector2(-1.67, -0.82)      # Küchentür, Badtür (z von, bis): sie liegen sich gegenüber
const BATH_DOOR := Vector2(-1.32, -0.57)
const CENTRE := Vector2(21.75, 0.2)      # Mitte und halbe Größe von Treppenhaus und Wohnung im Haus (x, z): Abstand fürs Laden
const HALF := Vector2(4.5, 6.2)
const WING_X := 22.84                    # Hofwand der Küche; davor springt der Hof bis hierher zurück
const YARD_END := 21.05                  # Ende des Hofs, dahinter nur die offene Garage
const GARAGE_Z := Vector2(8.5, 10.7)

# --- Wege und Griffe, die auch Prüfskripte und Missionen brauchen (x, z), vom Bett zur Straße ---
const WAY_ROOM: Array[Vector2] = [Vector2(23.5, -1.6), Vector2(22.4, -1.42)]
const WAY_HALL: Array[Vector2] = [Vector2(20.1, -1.42), Vector2(19.25, -1.4)]
const YARD_CARS: Array[Vector2] = [Vector2(9.0, 8.5), Vector2(3.0, 8.6), Vector2(3.0, 4.6), Vector2(9.0, 4.6), Vector2(15.0, 8.5), Vector2(9.0, 11.6)]      # Stellplätze im Hof (Mitte des Autos)
const WAY_YARD: Array[Vector2] = [Vector2(19.25, 1.3), Vector2(18.3, 2.8), Vector2(10.0, 6.0), Vector2(-4.0, 6.3)]
const FLAT_DOOR_AT := Vector3(21.36, 1.2, -1.42)
const HOUSE_DOOR_AT := Vector3(19.25, 1.2, -0.4)

# --- Türen ---
const DOOR_SPEED := 2.4                  # Schwenk der Zimmertüren in rad/s
const GATE_SPEED := 0.95                 # Schwenk der Torflügel in rad/s (schwer)
const CLOSE_WAIT := 6.0                  # so lange wartet eine Tür mit dem Zufallen, solange jemand im Weg steht; danach bleibt sie offen
const GATE_AUTO_DIST := 8.5              # so nah vor dem Tor öffnet es sich von selbst, wenn du im Auto davor stehst (Funköffner)
const GATE_AUTO_SPEED := 7.0             # nur unter diesem Tempo (m/s)
const GATE_AUTO_CLOSE := 5.0             # so lange nach der Durchfahrt geht es wieder zu
const PED_OPEN_DIST := 1.5               # Beamte auf deiner Spur und Leute im Hof öffnen Türen aus dieser Nähe

# --- Laden nach Bedarf (Abstand des Spielers zum Haus) ---
const OUTSIDE_REACH := 150.0             # Tor, Mauer und Hofteile werden weiter weg nicht gezeichnet
const BUILD_DIST := 46.0                 # ab hier werden die Räume gebaut (verteilt, je Bild ein Stück)
const SHOW_DIST := 38.0                  # Räume sichtbar
const LIGHT_DIST := 16.0                 # Lampen der Räume an
const YARD_LIGHT_DIST := 45.0            # Lampen im Hof an
const FREE_DIST := 90.0                  # weiter weg werden die Räume wieder abgeräumt

# --- Schlafen ---
const MORNING := 7.5                     # Uhrzeit „bis zum Morgen“
const EVENING := 19.0                    # „bis zum Abend“
const NAP_HOURS := 2.0                   # „kurz hinlegen“
const HEAL_PER_HOUR := 14.0              # Gesundheit je Stunde Schlaf
const SLEEP_BLOCK_SEEN := 12.0           # so lange nach der letzten Sichtung durch eine Streife kannst du nicht schlafen
const HEAT_COOL_PER_HOUR := 14.0         # Fahndungswert, der je Stunde Schlaf abklingt
const START_HOUR := 8.0                  # Uhrzeit, zu der ein neues Spiel beginnt (nur beim Start in der Wohnung)

# --- Dusche, Kleidung ---
const SHOWER_SECONDS := 3.0
const SHOWER_HEAT := 8.0                 # Fahndungswert, den die Dusche ohne Sichtkontakt nimmt
const SHOWER_ATTENTION := 15.0           # Aufmerksamkeit der Streife, die sie nimmt
const CHANGE_SECONDS := 1.6
const CHANGE_HEAT := 6.0                 # frische Kleidung nimmt ohne Sichtkontakt so viel Fahndungswert
## Kennung, Name, wie ihn Zeugen beschreiben, Farbe der Ärmel, Farbe des Bündchens, Art des Ärmels (hands_balance.gd). Die erste trägst du
## am Anfang (gleiche Farben wie `HandsBalance.LOOK`, ohne die Wohnung ändert sich also nichts).
const OUTFITS := [
	["bomber", "Olivgrüne Jacke", "in olivgrüner Jacke", Color(0.24, 0.29, 0.2), Color(0.36, 0.4, 0.3), "jacket"],
	["schwarz", "Schwarzer Hoodie", "in schwarzem Hoodie", Color(0.09, 0.09, 0.11), Color(0.05, 0.05, 0.06), "hoodie"],
	["trainer", "Trainingsjacke", "in blauer Trainingsjacke", Color(0.1, 0.2, 0.5), Color(0.85, 0.85, 0.88), "jacket"],
	["shirt", "Weißes T-Shirt", "im weißen T-Shirt", Color(0.85, 0.85, 0.83), Color(0.85, 0.85, 0.83), "tee"],
	["regen", "Gelbe Regenjacke", "in gelber Regenjacke", Color(0.8, 0.62, 0.08), Color(0.6, 0.45, 0.05), "jacket"],
]

# --- Lager, Kühlschrank, Kleinkram ---
const STASH_ID := "home"
const STASH_NAME := "Versteck in der Wohnung"
const STASH_CAPACITY := 1500             # Gramm
const FRIDGE_MEALS := 3                  # so viele Mahlzeiten liegen drin
const FRIDGE_HEAL := 25.0
const FRIDGE_REFILL_DAYS := 1            # so viele Tage bis zum Nachfüllen
const BOTTLES_REFILL_DAYS := 3           # leere Flaschen sammeln sich wieder an
const PFAND_CENT := [8, 25, 25, 8, 15, 25, 8, 8]

# --- Hof ---
const PARK_MAX := 2                      # so viele Autos im Hof merkt sich der Spielstand
const PARK_X := Vector2(-5.0, 26.5)     # Teil des Hofs, in dem ein Auto als abgestellt gilt
const PARK_Z := Vector2(0.4, 13.5)

# --- Licht ---
const LAMP_ROOM := 1.7                   # Stärke der Deckenlampen
const LAMP_YARD := 2.2
const AMBIENT_DAY := 0.42                # Umgebungslicht in den Räumen am Tag (Stärke), nachts AMBIENT_NIGHT
const AMBIENT_NIGHT := 0.10
