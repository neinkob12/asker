class_name ObstaclesBalance
extends RefCounted
## Stellwerte für „nichts ist mehr Luft“ (Auftrag 63, docs/hindernisse.md). Meter, Sekunden, m/s, kg.

const ENABLED := true

# --- Räder, Container und Gitter vor dem Auto ---
const LOOSE_LEAD := 0.45                 # s: so früh vor dem Aufprall wird aus dem Bild ein Körper
const LOOSE_NEAR := 1.2                  # m rundum, auch wenn das Auto fast steht (Einparken)
const LOOSE_SIDE := 0.7                  # m neben dem Wagen
const LOOSE_BACK := 9.0                  # m: blieb es unberührt und ist das Auto so weit weg, wird es wieder Bild
const LOOSE_MAX := 24                    # so viele wartende Körper zugleich

# --- Masten: Delle, Knick, Abriss (Auftrag 65) ---
## Je nach Tempo (m/s): ab `dent` verbeult und schief, ab `kink` knickt er am Fuß und hängt am Stumpf, ab `tear` reißt er ab. Darunter hält er.
## `soft`: hält niemanden auf; wer langsam dagegen drückt, drückt ihn um. `mass`: Gewicht des Stücks. `keep_kink`, `keep`: Anteil des Tempos, der bleibt.
## `r`: Radius des Fußes, `hurt`: gerechneter Aufprall für den Schaden als Anteil des Tempos. `cut`: Höhe der Bruchkante, `jag`: Zacken, `cables`: Kabel.
## `joint`: von bis (m) biegt sich der Pfosten beim Knicken; leer = er reißt am Rand auf und hängt an einem Streifen Blech.
## `spill`: was herausfällt: [Netz des Kleinlebens oder "letter", Anzahl].
const BREAK := {
	"lantern": {"dent": 1.5, "kink": 6.5, "tear": 14.0, "mass": 85.0, "keep_kink": 0.5, "keep": 0.72, "r": 0.12, "hurt": 0.6,
			"cut": 0.34, "jag": 0.05, "cables": 4, "joint": [], "spill": []},
	"mailbox": {"dent": 1.5, "kink": 5.0, "tear": 12.0, "mass": 45.0, "keep_kink": 0.65, "keep": 0.82, "r": 0.3, "hurt": 0.5,
			"cut": 0.2, "jag": 0.02, "cables": 0, "joint": [0.06, 0.36], "spill": [["letter", 16]]},
	"litter": {"dent": 0.8, "kink": 1.8, "tear": 11.0, "mass": 14.0, "keep_kink": 0.88, "keep": 0.93, "r": 0.24, "hurt": 0.3, "soft": true,
			"cut": 0.14, "jag": 0.018, "cables": 0, "joint": [0.05, 0.32], "spill": [["can1_lie", 2], ["bottle_brown_lie", 1], ["news_ball", 2], ["cup_lie", 2], ["flyer1", 4]]},
	"sign": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 12.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	# Verkehrsschilder (Stadt)
	"sign_round": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	"sign_square": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	"sign_triangle": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
}
## Hält immer: Poller, Hydrant, Bank, Fahrradbügel, Schaltkasten, Glascontainer, Baum.
const BREAK_FRAMES := 2.6                # so viele Physikschritte vor der Berührung bricht er (sonst stünde das Auto schon)
const BREAK_PUSH := 0.75                 # Anteil des Autotempos, den der Fuß mitbekommt
const BREAK_MAX := 10                    # so viele abgebrochene Masten zugleich; der älteste steht dann wieder, wenn er weit weg ist
const MEND_DIST := 150.0                 # erst so weit weg vom Spieler …
const MEND_AFTER := 150.0                # … und nach so vielen Sekunden steht er wieder
const LEAN_STEP := 0.07                  # rad: so viel schiefer steht er nach jedem Rempler …
const LEAN_MAX := 0.16                   # … höchstens
const PRESS_TIME := 0.35                 # s: so lange drückt ein langsames Auto gegen ein weiches Ding, dann gibt es nach
const LAMP_DIES := 0.75                  # s: so lange flackert das Licht noch
const SPARK_TIME := 3.0                  # s: so lange sprüht der Stumpf kräftig, danach nur noch ab und zu
const SPARK_LATE := 45.0

# --- Leichtes vor und unter Fahrzeugen (Auftrag 65) ---
## Ein Körper der Ebene 32 hält kein Auto auf. Was der Fahrer spürt, steht hier: Tempoverlust und Schaden aus der Masse, Ruck je Achse.
const HIT_KEEP := 0.55                   # Anteil der Masse (gegen 1400 kg), der als Tempo verloren geht
const HIT_KEEP_MIN := 0.8
const HIT_DAMAGE := 0.011                # Schaden je kg und m/s …
const HIT_DAMAGE_MAX := 9.0              # … nie mehr als so viel: Ein E-Roller macht kein Auto kaputt
const WRECK_SPEED := 3.0                 # m/s: ab hier geht ein Rad oder Roller kaputt, darunter fällt es nur um
const WRECK_MAX := 10                    # so viele Wracks zugleich
const WRECK_KEEP := 25.0                 # m: näher am Spieler wird keines weggeräumt, solange nicht zu viele da sind
## Was platt wird, wenn ein Fahrzeug darüberrollt: Anteil der Höhe, der bleibt. Alles andere wird nur geschoben.
const FLAT := {"chair": 0.3, "table": 0.3, "veh_bike": 0.4, "cone": 0.35, "aframe": 0.25, "crate": 0.45, "fruitcrate": 0.4, "bin240": 0.55, "bin": 0.55, "barrier": 0.4,
		"shelf": 0.3, "cart": 0.45, "chairs": 0.45, "board": 0.3, "parasol": 0.5, "carton": 0.25}
## Behälter kippen und verlieren ihren Inhalt: Art -> [Netz des Kleinlebens, Anzahl]. Neue Arten nur hier eintragen.
const SPILL := {"bin240": [["sack_black0", 1], ["sack_small", 2]]}
const SPILL_SPEED := 3.5                 # m/s: ab hier geht der Deckel auf
const LIE_BLOCKS := 5.0                  # s: so lange hält der Verkehr vor einem liegenden Rad, dann fährt er darüber

const SIGN_REACH := 1.0                  # m: so weit vom Pfosten gehören Ecken im Netz der Schilder noch zu ihm

# --- Leute gehen außen herum ---
const WALK_TICK := 0.2                   # so oft werden bewegte Dinge neu eingetragen
const WALK_RANGE := 90.0
const WALK_FRONT := 45.0                 # Tische und Stühle vor den Lokalen: nur in der Nähe
const WALK_MIN_HEIGHT := 0.45            # Niedrigeres (Dosen, Tüten) übersteigt jeder
