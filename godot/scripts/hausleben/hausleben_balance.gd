class_name HauslebenBalance
extends RefCounted
## Alle Werte des Systems `hausleben` (Auftrag 69, docs/hausleben.md). Ein neuer Teil ist eine Zeile in `PARTS` und eine Datei daneben.
##   `level`: bis zu dieser Grafikstufe an (1 = nur hoch, 2 = auch mittel, 3 = auch niedrig).
const PARTS := {
	"markisen": {"file": "res://scripts/hausleben/markisen.gd", "level": 3},
	"gitter": {"file": "res://scripts/hausleben/rollgitter.gd", "level": 3},
	"helfer": {"file": "res://scripts/hausleben/helfer.gd", "level": 3},
	"auslagen": {"file": "res://scripts/hausleben/auslagen.gd", "level": 3},
	"tische": {"file": "res://scripts/hausleben/tische.gd", "level": 3},
	"schilder": {"file": "res://scripts/hausleben/schilder.gd", "level": 2},
	"teile": {"file": "res://scripts/hausleben/hausteile.gd", "level": 3},
	"fenster": {"file": "res://scripts/hausleben/fenster.gd", "level": 3},
	"bewohner": {"file": "res://scripts/hausleben/bewohner.gd", "level": 2},
	"tueren": {"file": "res://scripts/hausleben/tueren.gd", "level": 2},
	"technik": {"file": "res://scripts/hausleben/technik.gd", "level": 2},
}

const JUMP_HOURS := 0.25                 # springt die Uhr in einem Bild so weit, steht danach gleich alles richtig
const SOUND_DIR := "res://assets/hausleben/audio/"

# --- Markisen -----------------------------------------------------------------------------------------------------------------------

const AWN_NEAR := 58.0                   # m: ab hier das volle Modell mit Armen, Schrift und Falten
const AWN_FREE := 70.0
const AWN_NEAR_MAX := 12                 # höchstens so viele volle Modelle
const AWN_SEEN := 130.0                  # weiter weg stellt sich die Markise ohne Fahrt um
const AWN_PER_FRAME := 8                  # so viele prüft ein Aufruf, in Ruhe jedes achte Bild (alle nach rund 1,7 s)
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

# --- Leute vor den Läden ----------------------------------------------------------------------------------------------------------------

const HELP_MAX := 3                      # höchstens so viele zugleich draußen
const CROWD_MAX := 44                     # sind schon so viele Leute unterwegs, kommt niemand zusätzlich aus Laden oder Haus (Rechenzeit)
const HELP_RESERVE := 2                  # so viele stehen fertig im Vorrat
const HELP_RANGE := 55.0                 # m: weiter weg kommt niemand heraus
const HELP_DOOR_FROM := 24.0             # m: ab hier darf jemand gleich an der Tür erscheinen, wenn der Raum dahinter nicht steht
const HELP_CHORE_RANGE := 30.0
const HELP_EVERY := Vector2(10.0, 26.0)   # s: so oft fällt jemandem etwas ein
const HELP_AGAIN := Vector2(1.5, 4.0)    # Spielstunden Ruhe je Laden
## Was sie von selbst tun: Gewicht, dazu bei welchem Regen und bis zu welcher Dunkelheit; `kinds`: nur diese Läden
const CHORES := {
	"sweep": {"w": 3.0, "rain_to": 0.05},
	"wipe": {"w": 3.0, "rain_to": 0.05, "night_to": 0.5},
	"water": {"w": 9.0, "rain_to": 0.1, "kinds": ["blumen"]},
	"smoke": {"w": 1.6, "rain_to": 0.1},
	"rain": {"w": 3.0, "rain_from": 0.15},
}

# --- Auslagen ---------------------------------------------------------------------------------------------------------------------------------

const GOODS_SEEN := 50.0                 # m: weiter weg steht alles gleich da
const GOODS_EARLY := 0.55                # Spielstunden vor Ladenschluss fängt der Erste an einzuräumen (45 Sekunden)
const TABLE_KINDS := ["restaurant", "cafe", "kneipe", "bar", "pizzeria", "nudel", "imbiss", "doener", "baeckerei", "shisha", "eis", "club", "kiosk"]
const TABLE_EARLY := Vector3(0.15, 0.11, 1.3)      # Spielstunden vor Ladenschluss fangen sie an: fest, je Stück, höchstens (80 s sind eine Stunde)
const TABLE_GATE_WAIT := 2.0             # Spielstunden ab Beginn: so lange wartet das Rollgitter höchstens auf sie
const TABLE_ROUND := 4                   # Stücke, bis neu geschaut wird
const TABLE_ROUND_TIME := 100.0          # s: länger dauert keine Runde
const PARASOL_SEEN := 60.0               # m: So nah steht nachts ein zugeklappter Schirm
const PARASOL_FOLD := 2.4                # s
const GOODS_WAIT := 25.0                 # s: so lange wartet die Ware auf jemanden, der sie trägt
const GOODS_TURN := 0.9                  # s fürs Aufnehmen und Absetzen

# --- Türschilder --------------------------------------------------------------------------------------------------------------------------

const SIGN_RANGE := 16.0                 # m: so nah hängt eines an der Tür
const SIGN_MAX := 8
const SIGN_EARLY := 0.1                  # Spielstunden vor Ladenschluss dreht es schon jemand um

# --- Fenster --------------------------------------------------------------------------------------------------------------------------------

const WIN_RANGE := 65.0                  # m: bis hierher zeigt ein Fenster, was darin geschieht
const WIN_MAX := {1: 160, 2: 110, 3: 60} # Obergrenze je Grafikstufe
const WIN_STEP := 9.0                    # m: so weit läuft man, bis neu gesucht wird
const WIN_FROM := 2.4                    # m über dem Boden: darunter sind Läden und Erdgeschoss
const WIN_SHUTTER := 0.30                # Anteil der schlichten Fenster mit Rollladen, der abends herunterkommt
const WIN_CURTAIN := 0.24                # Anteil, an dem abends der Vorhang zugeht
## Anteil gelüfteter Fenster nach Stunde (dazwischen gerade Linie)
const WIN_AIR := [[0.0, 0.015], [6.0, 0.02], [7.5, 0.09], [10.0, 0.10], [12.0, 0.045], [17.0, 0.04], [19.0, 0.06], [22.0, 0.03], [24.0, 0.015]]
const WIN_SPEED := {"open": 0.9, "shut": 0.13, "curt": 0.55, "light": 60.0}      # Anteil je Sekunde
const WIN_HEAR := 26.0                   # m

# --- Bewohner an Fenster und Balkon ----------------------------------------------------------------------------------------------------------

const BEW_POOL := {1: 5, 2: 3}           # Figuren je Grafikstufe
const BEW_EVERY := Vector2(3.0, 9.0)     # s, bis der Nächste erscheint
const BEW_RANGE := Vector2(7.0, 38.0)    # m vom Spieler
const BEW_LEAVE := 62.0
const BEW_BY_HOUR := [[0.0, 1.0], [5.0, 0.4], [7.0, 2.0], [9.0, 4.0], [13.0, 3.0], [17.0, 4.5], [22.0, 3.0], [24.0, 1.4]]
## Was sie tun: wo, Gewicht, Stunden, Dauer (s). Eine neue Beschäftigung ist eine Zeile hier und eine Haltung in `HelferHand.ACTS`.
const BEW_ACTS := {
	"sill": {"at": ["win", "balkon"], "w": 3.0, "hours": [7.0, 23.0], "sec": Vector2(18, 45)},
	"sill_smoke": {"at": ["win", "balkon"], "w": 2.6, "hours": [6.0, 26.0], "sec": Vector2(24, 40)},
	"sill_phone": {"at": ["win", "balkon"], "w": 1.4, "hours": [8.0, 23.0], "sec": Vector2(18, 35)},
	"sill_drink": {"at": ["win", "balkon"], "w": 1.6, "hours": [6.0, 12.0], "sec": Vector2(20, 36)},
	"shake": {"at": ["win"], "w": 1.8, "hours": [7.5, 13.0], "sec": Vector2(6, 9)},
	"sill_water": {"at": ["balkon"], "w": 3.0, "hours": [7.0, 21.0], "sec": Vector2(6, 9), "near": "kasten"},
}
const BEW_NOISE := 45.0                  # m: So weit hört man oben einen Schuss
const BEW_CALM := Vector2(18.0, 40.0)    # s: so lange traut sich danach keiner ans Fenster
const BEW_HORN := {"window": 14.0, "day": 4, "night": 2, "pour": 6}      # Hupen in so vielen Sekunden, bis jemand schimpft; nachts gibt es zuletzt einen Eimer Wasser
const BEW_LOOK_UP := 1.1                 # s: So lange muss man jemanden ansehen, bis er grüßt
const BEW_LINES := {
	"horn": ["Schluss mit der Huperei da unten!", "Sag mal, geht's noch?", "Hier wohnen Leute!", "Hup zu Hause, du Pappnase!"],
	"horn_night": ["Es ist mitten in der Nacht!", "Ich muss um fünf raus, verdammt!", "Ruhe da unten, sonst komm ich runter!"],
	"pour": ["So. Abgekühlt?", "Selbst schuld, Jung!"],
	"glass": ["Meine Scheibe! Bist du bekloppt?", "Das zahlst du mir!", "Ich hab dich gesehen!"],
	"bell": ["Wer ist denn da?", "Ja? Ich kauf nix!", "Das Paket? Stell es in den Flur!", "Falsch geklingelt, zweiter Stock."],
	"bell_night": ["Weißt du, wie spät es ist?", "Verschwinde, oder ich ruf wen!"],
	"knock": ["Die Klingel geht, weißt du?", "Moment, ich guck erst mal … nee, dich kenn ich nicht."],
	"shot": ["Da wird geschossen!", "Weg vom Fenster!"],
	"after": ["Ist es vorbei?", "Hat jemand gesehen, wer das war?"],
	"greet": ["Moin!", "Na, alles klar?", "Schönes Wetter, wat?", "Suchst du wen?", "Tach auch!"],
	"greet_night": ["Kannst du auch nicht schlafen?", "'n Abend."],
}

# --- Haustüren --------------------------------------------------------------------------------------------------------------------------------

const DOOR_EVERY := Vector2(14.0, 34.0)   # s zwischen zwei Haustüren, die aufgehen (nachts seltener)
const DOOR_RANGE := Vector2(9.0, 38.0)   # m vom Spieler
const DOOR_MAX := 1                      # Leute zugleich unterwegs
const DOOR_HOME := 0.45                  # Anteil, der nach Hause kommt statt loszugehen

# --- Technik ----------------------------------------------------------------------------------------------------------------------------------

const FAN_MAX := 24
const FAN_RANGE := 32.0
const BLACKOUT := 90.0                   # s: so lange bleiben Fenster und Leuchtreklame nach einem Stromausfall dunkel
const NEON_MAX := 4
const NEON_RANGE := 42.0
const NEON_SHARE := 0.45
## Was auf dem Ausleger steht: nur Gattungen, nie Namen
const NEON_WORDS := {"kneipe": "BAR", "imbiss": "GRILL", "doener": "GRILL", "kiosk": "KIOSK", "pizzeria": "PIZZA", "restaurant": "KÜCHE", "nudel": "NUDELN", "bar": "BAR", "club": "CLUB", "shisha": "SHISHA"}
const NEON_COLORS := [Color(1.0, 0.28, 0.20), Color(0.25, 0.85, 0.80), Color(1.0, 0.72, 0.25), Color(0.45, 0.95, 0.45)]
