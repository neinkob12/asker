class_name FeelBalance
extends RefCounted
## Stellwerte des Systems „Gefühl“ (Auftrag 56, Strang `gefuehl`). Beschreibung: docs/gefuehl.md. Zeiten in echten Sekunden, Längen in
## Metern, Lautstärken in Dezibel. Jeder Teil hat einen Schalter; aus = das Spiel läuft wie vorher (`-- --feel=0` schaltet alle ab).

const FIRST_DAY := true                  # die Mission „Erster Tag“ beginnt von selbst (nur neues Spiel, das zu Hause anfängt)
const REMARKS := true                    # Leute sagen etwas zu dem, was sie sehen; Umstehende filmen
const HAPPENINGS := true                 # Zufallsereignisse auf der Straße
const TOUCH := true                      # Dinge zum Anfassen
const CAMERA := true                     # weiche Kamera beim Ein- und Aussteigen, Nähe beim Verhandeln
const COMPANY := true                    # ferne Passanten kommen um die Ecke, Nachbarschaft im Hof
const SOUND := true                      # Klangbett je Ort, Glocke, Musik bei Fahndung, Herzschlag
const RADIO := true                      # Moderationen im Autoradio

# --- Sprüche ---
const REMARK_EVERY := [16.0, 30.0]       # Abstand zwischen zwei Sprüchen ohne Anlass
const REMARK_RANGE := 8.0                # so nah muss jemand sein, der etwas sagt
const REMARK_NEAR := 1.6
const REMARK_CAR_RANGE := 13.0           # im Auto weiter
const REMARK_PERSON_COOLDOWN := 75.0     # dieselbe Person sagt frühestens dann wieder etwas
const REACT_DELAY := [0.35, 1.1]         # auf einen Anlass hin (Schlag, Unfall)
const REACT_COOLDOWN := 6.0              # nicht auf jeden Schlag ein Spruch
const HORN_SCOLD := 0.4                    # so oft schimpft jemand, wenn der Spieler hupt
const GUN_SCARE_RANGE := 9.0             # wer so nah eine gezogene Waffe sieht, läuft (einer je Sekunde)
const FILM_MAX := 2                      # so viele filmen gleichzeitig
const FILM_RANGE := [5.0, 20.0]
const FILM_SECONDS := [7.0, 12.0]
const TALK_VOLUME := -7.0
const TALK_DISTANCE := 16.0              # so weit hört man eine Stimme

# --- Zufallsereignisse ---
const HAPPEN_FIRST := 35.0               # frühestens so lange nach dem Start
const HAPPEN_EVERY := [70.0, 130.0]      # Pause zwischen zwei Ereignissen
const HAPPEN_RING := [20.0, 48.0]        # so weit weg entsteht eins
const HAPPEN_HIDDEN := 30.0              # näher als das nur hinter dem Rücken
const HAPPEN_HEAR := 15.0                # ab hier hört man die Leute
const HAPPEN_LEAVE := 75.0               # weiter weg: vorbei
const HAPPEN_SECONDS := 80.0             # so lange dauert eins höchstens
const HAPPEN_CLEAR := 38.0               # erst so weit weg (oder außer Sicht) verschwinden die Leute
const HAPPEN_LINE_EVERY := [3.4, 5.2]
const CAST_RESERVE := 3                  # fertige Figuren im Vorrat

# --- Dinge zum Anfassen ---
const TOUCH_LAYER := 1 << 6              # eigene Ebene nur für den Blickstrahl: nichts davon steht im Weg
const TOUCH_TICK := 0.35
const TOUCH_REACH := 3.0
const KOELSCH_PRICE := 1.8
const KOELSCH_HEAL := 8.0
const KOELSCH_FULL := 5                  # ab dem fünften in einer Stunde dreht sich alles
const CIG_PRICE := 8.5
const CIG_PACK := 20
const CIG_CALM := 6.0                    # so viel Aufmerksamkeit der Streife nimmt eine Zigarette (nur ohne Fahndung)
const SIT_TIME := 9.0                    # auf der Bank läuft die Uhr so viel schneller
const SIT_HEAL := 1.2                    # Gesundheit je Sekunde
const RISE_TIME := 0.6                   # so lange dauert das Aufstehen (Auftrag 63)
const SIT_DROP := 0.62
const PFAND_CHANCE := 0.45               # so oft liegt eine Pfandflasche im Papierkorb
const PFAND := [0.25, 0.25, 0.5, 0.75]
const BIN_CAPACITY := 60                 # Gramm, die hinter eine Mülltonne passen
const CIG_MACHINES := 9                  # Automaten im Veedel, mindestens so weit auseinander:
const CIG_SPACING := 75.0
const BELL_ORDER_CHANCE := 0.16          # hinter der Tür wohnt jemand, der etwas will
const TAXI_BASE := 4.5
const TAXI_PER_100M := 1.1
const TAXI_KMH := 24.0

# --- Übergänge ---
const ENTER_TIME := 0.62
const EXIT_TIME := 0.5
const PHONE_FOV := 70.0                  # Handy in der Hand: der Blick geht ein Stück mit
const DEATH_FOV := 58.0                  # am Boden zieht sich das Bild langsam zusammen …
const DEATH_TIME := 5.0                  # … über so viele Sekunden
const ARREST_TIME := 1.1                 # Festnahme: Blick zum Beamten, dann auf die Hände
const WAKE_TIME := 2.6                   # Aufwachen: Lider, Decke, aufsetzen
const PUSH_TIME := 3.6                   # so lange schiebt man den Pannenwagen an …
const PUSH_REACH := 2.4                  # … höchstens so weit (Meter)
const TRADE_FOV := 60.0                  # beim Verhandeln rückt das Gegenüber näher
const DEATH_CUTOFF := 520.0              # am Boden klingt alles dumpf (Hz)

# --- Klang ---
const BED_FADE := 1.4                    # so träge blendet das Klangbett
const BED_DB := {"voices": -21.0, "pub": -20.0, "birds": -23.0, "river": -17.0, "night": -22.0}
const BED_OFF := -60.0
const BELL_DB := -15.0
const CHURCH := Vector3(-22.0, 28.0, -118.0)   # von dort kommt die Glocke (erfunden, Richtung Severinstraße)
const RIVER_X := 560.0                   # hier fängt das Wasser an
const RIVER_HEAR := 190.0
const MUSIC_DB := [-16.0, -15.0, -18.0]  # Schlagzeug, Bass, Fläche
const MUSIC_FROM := [2, 1, 3]            # ab diesem Stern spielt die Spur
const MUSIC_FADE := 2.2

# --- Radio ---
const RADIO_FIRST := 3.0
const RADIO_EVERY := [34.0, 60.0]

# --- Erster Tag ---
const HELP_BELOW := 30.0                 # so blank (Schwarzgeld in €), dass Hein ohne Ware aushilft
const HELP_GRAMS := 5

# --- Nie allein ---
const COMPANY_TICK := 0.5
const COMPANY_NEAR := 22.0               # so nah muss jemand sein, damit eine Straße nicht leer wirkt (m)
const COMPANY_ALONE := 2.5               # so lange darf niemand da sein
const COMPANY_FROM := 34.0               # so weit weg biegt höchstens jemand um die Ecke
const COMPANY_GREET := 90.0
