class_name HomeBalance
extends RefCounted
## Stellwerte der eigenen Wohnung (Auftrag 56, Strang `wohnung`, Beschreibung: docs/wohnung.md). Längen in Metern, Zeiten in Sekunden,
## wenn nicht anders gesagt. Lokale Maße: x am Haus entlang vom Tor weg, z in den Hof (Haus bei z < 0), Ursprung an der Hofecke.

const ENABLED := true                    # ganzes System (false: nur die Baulücke der Karte)
const START_AT_HOME := true              # ein echtes neues Spiel beginnt mit dem Aufwachen im Bett (Prüfläufe nur mit `--home=1`)
const WAKE_AT_HOME := true               # nach dem Aufgeben und nach einer Festnahme zu Hause aufwachen statt am Büdchen

# --- Adresse ---
const HOUSE_NUMBER := "108"              # ERFUNDEN: die einzige Stelle mit einer Hausnummer
const STREET := "Elsaßstraße"
const MARKER_LABEL := "Deine Wohnung"

# --- Räume (müssen zu tools/home_yard.py passen: Öffnungen, ausgehöhlter Teil) ---
const FLOOR_Y := 0.16                    # Fußboden (Gehweg liegt auf 0,14)
const HALL_H := 3.72                     # Decke im Treppenhaus
const FLAT_H := 2.72                     # Decke in der Wohnung
const OUT_W := 0.25                      # Dicke der Außenwand
const HALL_X := 2.25                     # Treppenhaus: x 0,25 bis hier
const FLAT_X0 := 2.40                    # Wohnung beginnt
const SPLIT_X := 4.40                    # Küche, Bad und Eingang bis hier, dahinter das Zimmer
const ROOM_X0 := 4.50
const END_X := 8.90                      # Ende des Zimmers
const BACK_Z := -4.85                    # Rückwand
const BATH_Z := -1.35                    # Bad: z -0,25 bis hier
const KITCHEN_Z0 := -1.45                # Küche
const KITCHEN_Z1 := -3.05
const ENTRY_Z0 := -3.15                  # Eingang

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
const BUILD_DIST := 42.0                 # ab hier werden die Räume gebaut (verteilt, je Bild ein Stück)
const SHOW_DIST := 26.0                  # Räume sichtbar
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
const PARK_X := Vector2(-15.5, 17.0)     # Teil des Hofs, in dem ein Auto als abgestellt gilt
const PARK_Z := Vector2(0.4, 8.6)

# --- Licht ---
const LAMP_ROOM := 1.7                   # Stärke der Deckenlampen
const LAMP_YARD := 2.2
const AMBIENT_DAY := 0.42                # Umgebungslicht in den Räumen am Tag (Stärke), nachts AMBIENT_NIGHT
const AMBIENT_NIGHT := 0.10
