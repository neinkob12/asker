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

const FOOT_HEIGHT := 0.3                 # so hoch (m) über dem Boden zählt an Kleinleben alles als Fuß, um den Leute herumgehen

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
			"cut": 0.14, "jag": 0.012, "cables": 0, "joint": [0.05, 0.27], "spill": [["can1_lie", 2], ["bottle_brown_lie", 1], ["news_ball", 2], ["cup_lie", 2], ["flyer1", 4]]},
	"litter_park": {"dent": 0.9, "kink": 2.2, "tear": 10.0, "mass": 22.0, "keep_kink": 0.82, "keep": 0.9, "r": 0.28, "hurt": 0.35, "soft": true,
			"cut": 0.075, "jag": 0.008, "cables": 0, "joint": [0.06, 0.2], "spill": [["can1_lie", 2], ["bottle_brown_lie", 2], ["news_ball", 3], ["cup_lie", 2], ["napkin", 3]]},
	"sign": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 12.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	# Auftrag 67: reißt am Flansch ab, die Fontäne macht `details` aus `pole_broken`
	"hydrant": {"dent": 3.0, "kink": 7.5, "tear": 7.5, "mass": 70.0, "keep_kink": 0.7, "keep": 0.74, "r": 0.14, "hurt": 0.55,
			"cut": 0.07, "jag": 0.012, "cables": 0, "joint": [], "spill": []},
	# Verkehrsschilder (Stadt)
	"sign_round": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	"sign_square": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	"sign_triangle": {"dent": 0.8, "kink": 1.8, "tear": 15.0, "mass": 11.0, "keep_kink": 0.93, "keep": 0.94, "r": 0.08, "hurt": 0.3, "soft": true,
			"cut": 0.22, "jag": 0.02, "cables": 0, "joint": [0.08, 0.5], "spill": []},
	# Auftrag 69: Was fest im Boden steckt, gibt bei Tempo doch nach. `posts`: mehrere Füße [x, z], `whole`: steht nur auf dem Boden und geht als
	# Ganzes mit, `lean`: so schief darf es stehen bleiben (rad), `give`: so viel leichter als ein Mast neigt es sich, `tone`: Klang beim Abriss
	"bollard": {"dent": 1.2, "kink": 7.0, "tear": 15.0, "mass": 16.0, "keep_kink": 0.55, "keep": 0.74, "r": 0.1, "hurt": 0.6, "lean": 0.42, "give": 2.0,
			"cut": 0.09, "jag": 0.012, "cables": 0, "joint": [0.03, 0.26], "spill": []},
	"bikestand": {"dent": 1.0, "kink": 4.5, "tear": 13.0, "mass": 14.0, "keep_kink": 0.72, "keep": 0.82, "r": 0.07, "hurt": 0.45, "lean": 0.5, "give": 2.4,
			"posts": [[-0.4, 0.0], [0.0, 0.0], [0.4, 0.0]], "cut": 0.06, "jag": 0.008, "cables": 0, "joint": [0.03, 0.3], "spill": []},
	"bench": {"dent": 1.5, "kink": 6.0, "tear": 6.0, "mass": 62.0, "keep_kink": 0.7, "keep": 0.72, "r": 0.28, "hurt": 0.45, "give": 0.5, "tone": "crunch",
			"posts": [[-0.62, -0.02], [-0.2, -0.02], [0.2, -0.02], [0.62, -0.02]], "cut": 0.05, "jag": 0.006, "cables": 0, "joint": [], "spill": []},
	"bench_grid": {"dent": 1.5, "kink": 6.0, "tear": 6.0, "mass": 58.0, "keep_kink": 0.7, "keep": 0.72, "r": 0.3, "hurt": 0.45, "give": 0.5, "tone": "clang",
			"posts": [[-0.68, -0.06], [-0.22, -0.06], [0.22, -0.06], [0.68, -0.06]], "cut": 0.05, "jag": 0.006, "cables": 0, "joint": [], "spill": []},
	"bench_grid_red": {"dent": 1.5, "kink": 6.0, "tear": 6.0, "mass": 58.0, "keep_kink": 0.7, "keep": 0.72, "r": 0.3, "hurt": 0.45, "give": 0.5, "tone": "clang",
			"posts": [[-0.68, -0.06], [-0.22, -0.06], [0.22, -0.06], [0.68, -0.06]], "cut": 0.05, "jag": 0.006, "cables": 0, "joint": [], "spill": []},
	"ticket": {"dent": 1.5, "kink": 5.5, "tear": 11.0, "mass": 95.0, "keep_kink": 0.55, "keep": 0.68, "r": 0.24, "hurt": 0.6, "lean": 0.3, "give": 1.2,
			"cut": 0.14, "jag": 0.012, "cables": 3, "joint": [0.05, 0.3], "spill": [["receipt", 8]]},
	"cabinet": {"dent": 1.5, "kink": 8.0, "tear": 8.0, "mass": 120.0, "keep_kink": 0.6, "keep": 0.6, "r": 0.24, "hurt": 0.65, "give": 0.8,
			"posts": [[-0.38, 0.0], [0.0, 0.0], [0.38, 0.0]], "cut": 0.13, "jag": 0.02, "cables": 4, "joint": [], "spill": []},
	"planterbox": {"dent": 1.0, "kink": 3.5, "tear": 3.5, "mass": 130.0, "keep_kink": 0.6, "keep": 0.62, "r": 0.3, "hurt": 0.5, "whole": true, "give": 0.3, "tone": "crunch",
			"posts": [[-0.4, 0.0], [0.0, 0.0], [0.4, 0.0]], "cut": 0.0, "jag": 0.0, "cables": 0, "joint": [], "spill": []},
	"glasscont": {"dent": 1.5, "kink": 6.0, "tear": 6.0, "mass": 210.0, "keep_kink": 0.5, "keep": 0.5, "r": 0.7, "hurt": 0.6, "whole": true, "give": 0.6, "tone": "glass",
			"cut": 0.0, "jag": 0.0, "cables": 0, "joint": [], "spill": [["bottle_brown_lie", 8], ["bottle_green_lie", 6]]},
}
## Hält immer: Baum mit dickem Stamm, Litfaßsäule, Mast der Oberleitung. Dünne Bäume und Spuren an Festem: `scripts/anprall/`.
const BREAK_FRAMES := 2.6                # so viele Physikschritte vor der Berührung bricht er (sonst stünde das Auto schon)
const BREAK_PUSH := 0.75                 # Anteil des Autotempos, den der Fuß mitbekommt
const BREAK_MAX := 16                    # so viele abgebrochene Masten zugleich; der älteste steht dann wieder, wenn er weit weg ist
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
		"shelf": 0.3, "cart": 0.45, "chairs": 0.45, "board": 0.3, "parasol": 0.5, "carton": 0.25,
		"clothes": 0.25, "socks": 0.4, "papers": 0.25, "flowers": 0.35, "bargain": 0.5, "stack": 0.35, "fruit": 0.4, "crates": 0.4, "trashbags": 0.45, "cartons": 0.25,
		"bake": 0.3, "fence": 0.2}

# --- Was vor den Läden steht (Auftrag 66, `FrontThings`, docs/kontakt.md) ---
## Ständer und Auslagen aus den Ladenfronten: Kasten, unter dem sie in der Datei stehen (`goods_*` in tools/shop_fronts.py), Masse in kg.
## `foot`: schon zu Fuß lose (leicht genug zum Umrennen); das andere steht, bis ein Fahrzeug oder eine Explosion kommt. `crates`: Es besteht
## aus Obstkisten, die beim Aufprall auseinanderfliegen. Neue Auslagen nur hier eintragen, `check_contacts` meldet, was fehlt.
const STANDS := {
	"board": {"box": Vector3(0.62, 0.96, 0.4), "mass": 9.0, "foot": true},
	"clothes": {"box": Vector3(1.2, 1.5, 0.5), "mass": 22.0, "foot": true},
	"socks": {"box": Vector3(0.6, 1.8, 0.6), "mass": 18.0, "foot": true},
	"papers": {"box": Vector3(0.92, 1.2, 0.16), "mass": 24.0, "foot": false},
	"flowers": {"box": Vector3(1.65, 1.0, 0.75), "mass": 35.0, "foot": false},
	"bargain": {"box": Vector3(1.7, 0.9, 0.65), "mass": 32.0, "foot": false},
	"stack": {"box": Vector3(1.6, 0.8, 0.45), "mass": 26.0, "foot": false},
	"fruit": {"box": Vector3(1.8, 0.8, 0.85), "mass": 38.0, "foot": false, "crates": true},
	"crates": {"box": Vector3(1.86, 0.8, 0.9), "mass": 38.0, "foot": false, "crates": true},
}
const STAND_REACH := 2.8                 # m: so nah wird Loses vor den Läden zum Körper …
const STAND_LOOKAHEAD := 0.6             # … im Fahren um den Weg dieser Sekunden weiter
const STAND_DROP := 58.0                 # weiter weg verschwindet, was umgefahren wurde …
const STAND_MEND := 130.0                # … und erst ab hier steht es wieder an seinem Platz
## Sonnenschirm: Masse von Fuß, Mast und Dach (kg) und ab welchem Tempo (m/s) er kippt, der Mast knickt, er vom Fuß reißt, das Dach abfliegt
const PARASOL_MASS := {"foot": 20.0, "mast": 3.5, "roof": 3.0}
const PARASOL_STAGES := [["steht", 0.0], ["gekippt", 1.4], ["geknickt", 4.5], ["abgerissen", 9.0], ["zerlegt", 15.0]]
const PARASOL_FOLD_TIME := 0.45          # s: so schnell klappt das Dach zusammen, wenn er fällt

## Behälter kippen und verlieren ihren Inhalt: Art -> [Netz des Kleinlebens, Anzahl]. Neue Arten nur hier eintragen.
const SPILL := {"bin240": [["sack_black0", 1], ["sack_small", 2]]}
const SPILL_SPEED := 3.5                 # m/s: ab hier geht der Deckel auf
const RIDER_FALLS := 14.0                # kg: ab dieser Masse stürzt der Spieler auf dem Zweirad daran, Leichteres stößt er nur weg
const LIE_BLOCKS := 5.0                  # s: so lange hält der Verkehr vor einem liegenden Rad, dann fährt er darüber

const SIGN_REACH := 1.0                  # m: so weit vom Pfosten gehören Ecken im Netz der Schilder noch zu ihm

# --- Leute gehen außen herum ---
const WALK_TICK := 0.2                   # so oft werden bewegte Dinge neu eingetragen
const WALK_RANGE := 90.0
const WALK_FRONT := 45.0                 # Tische und Stühle vor den Lokalen: nur in der Nähe
const PARASOL_FOOT := 0.36                # Schirmfuß: 62 cm im Quadrat mit runden Ecken (tools/shop_fronts.py, umbrella)
const WALK_GAP := 0.8                    # schmaler (m) geht vor den Läden niemand hindurch
const WALK_MIN_HEIGHT := 0.45            # Niedrigeres (Dosen, Tüten) übersteigt jeder
