class_name HauslebenBalance
extends RefCounted
## Alle Werte des Systems `hausleben` (Auftrag 69, docs/hausleben.md). Ein neuer Teil ist eine Zeile in `PARTS` und eine Datei daneben.
##   `level`: bis zu dieser Grafikstufe an (1 = nur hoch, 2 = auch mittel, 3 = auch niedrig).
const PARTS := {
	"markisen": {"file": "res://scripts/hausleben/markisen.gd", "level": 3},
	"gitter": {"file": "res://scripts/hausleben/rollgitter.gd", "level": 3},
}

const JUMP_HOURS := 0.25                 # springt die Uhr in einem Bild so weit, steht danach gleich alles richtig
const SOUND_DIR := "res://assets/hausleben/audio/"

# --- Markisen -----------------------------------------------------------------------------------------------------------------------

const AWN_NEAR := 58.0                   # m: ab hier das volle Modell mit Armen, Schrift und Falten
const AWN_FREE := 70.0
const AWN_NEAR_MAX := 12                 # höchstens so viele volle Modelle
const AWN_SEEN := 130.0                  # weiter weg stellt sich die Markise ohne Fahrt um
const AWN_PER_FRAME := 3                  # so viele prüft ein Bild (alle nach rund 0,6 s)
const AWN_TICK := 0.5                    # s: so oft wird entschieden, wer nah ist und was jede Markise will
const AWN_MOTOR := 13.0                  # s für den ganzen Weg mit Motor
const AWN_CRANK := 17.0                  # … und gekurbelt
const AWN_CRANK_KINDS := ["cafe", "blumen", "kiosk", "metzger", "kneipe", "eis", "tee", "optiker"]      # hier wird noch gekurbelt (davon `AWN_CRANK_SHARE`)
const AWN_CRANK_SHARE := 0.75
const AWN_EARLY := 0.12                  # Spielstunden: so früh vor Ladenschluss holt der Erste sie ein, höchstens dreimal so früh
const AWN_LATE := 0.45                   # … und so spät nach dem Öffnen kommt die Letzte heraus
const AWN_SUN := Vector2(6.8, 19.6)      # von bis scheint genug Sonne für eine Markise
const AWN_EVENING := ["restaurant", "pizzeria", "nudel", "cafe", "kneipe", "eis"]      # bleibt bis Ladenschluss draußen, darunter sitzen Gäste
const AWN_RAIN_OUT := 0.10               # ab diesem Regen holt man sie ein …
const AWN_RAIN_KEEP := ["restaurant", "pizzeria", "cafe", "blumen", "kiosk", "imbiss", "doener"]      # … außer hier: Darunter bleiben Gäste und Ware trocken …
const AWN_KEEP_WIND := 0.55              # … bis es stürmt
const AWN_CLOUDY := 0.55                 # so bewölkt, dass sich nur noch die Hälfte die Mühe macht
const AWN_HOLD := 25.0                   # s: so lange bleibt es mindestens bei einer Entscheidung
const AWN_FORCE_HOURS := 3.0             # Spielstunden: so lange gilt, was der Spieler mit der Kurbel eingestellt hat
const AWN_HOLES := 4                     # Einschusslöcher je Markise
const AWN_PATCH_HOURS := 20.0            # danach ist das Loch geflickt
const AWN_POUR := 0.35                   # ab so viel Wasser im Stoff platscht es beim Einfahren herunter
const AWN_LOOPS := 3                     # so viele Markisen hört man zugleich fahren
const AWN_ROOF_RANGE := 26.0             # m: so nah hält eine ausgefahrene Markise den Regen ab (Ereignis `rain_roofs`)

# --- Rollgitter ----------------------------------------------------------------------------------------------------------------------

const GATE_SEEN := 60.0                  # m: weiter weg stellen sie sich ohne Fahrt um
const GATE_MOTOR := 9.0                  # s für den ganzen Weg mit Motor
const GATE_HAND_SHARE := 0.4             # dieser Teil wird von Hand hochgeschoben und heruntergezogen
const GATE_HALF := 0.72                  # so weit offen steht ein „halbes“ Gitter: Man kommt gerade noch durch
const GATE_HALF_SHARE := 0.55            # so viele lassen es kurz vor Schluss schon halb herunter
const GATE_LAST := 0.3                   # Stunden vor Ladenschluss
const GATE_EARLY := 0.35                 # Stunden vor der Öffnung ist jemand da
const GATE_WAIT := 2.5                   # s Pause, wenn jemand darunter steht
const GATE_LOOPS := 3
