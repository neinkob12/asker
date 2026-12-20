class_name HandStyle
extends RefCounted
## Stil der Ego-Hände (drei Vorschläge zur Auswahl, 20.12.2026). Ein Stil ist reine Daten: Maße (Faktoren auf die Grundmaße in
## `hand_mesh.gd`), Unterteilung, Schattierung und die Größe im Bild. `klassik` ist der Stand vor den Vorschlägen und bleibt Standard,
## bis der Spieler gewählt hat. Umschalten: `HandStyle.use("kantig")` vor dem Bauen der Hände, im Spiel `-- --haende=kantig`,
## im Bildskript `tools/shot_hands.gd -- <Ordner> --stil=kantig`.

const STYLES := {
	# Stand vor den Vorschlägen: echte Maße, glatte Haut mit Glanz, weit weg im Bild
	"klassik": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 14,
		"flat": false, "toon": 0.0, "gloss": 1.0, "nails": 1.0, "crease": 1.0, "mitt": false, "view": 1.0, "lift": 0.0, "tip": 0.78},
	# A: kantiges Low Poly. Wenige Flächen, flach schattiert, kurze dicke Finger mit eckigem Querschnitt, ganz matt.
	"kantig": {"thick": 1.45, "flen": 0.95, "palm_w": 1.25, "palm_t": 1.35, "arm": 1.22, "n": 3.0, "fsegs": 6, "psegs": 8, "asegs": 8,
		"flat": true, "toon": 0.0, "gloss": 0.0, "nails": 0.0, "crease": 0.0, "mitt": false, "view": 1.7, "lift": 0.13, "tip": 0.93},
	# B: weich und kräftig. Runde, dicke Finger, breite Hand, Licht in zwei Stufen wie im Comic, matt.
	"weich": {"thick": 1.55, "flen": 0.92, "palm_w": 1.28, "palm_t": 1.4, "arm": 1.25, "n": 2.2, "fsegs": 8, "psegs": 16, "asegs": 14,
		"flat": false, "toon": 1.0, "gloss": 0.0, "nails": 0.6, "crease": 0.4, "mitt": false, "view": 1.7, "lift": 0.13, "tip": 0.93},
	# C: Blockhand. Zeigefinger und Daumen einzeln, die drei anderen Finger sind ein Block (wie in vielen Low-Poly-Shootern).
	"block": {"thick": 1.5, "flen": 0.92, "palm_w": 1.25, "palm_t": 1.45, "arm": 1.25, "n": 6.0, "fsegs": 8, "psegs": 8, "asegs": 6,
		"flat": true, "toon": 0.0, "gloss": 0.0, "nails": 0.0, "crease": 0.0, "mitt": true, "view": 1.7, "lift": 0.13, "tip": 0.93},
}

static var id := "klassik"


static func use(style_id: String) -> void:
	id = style_id if STYLES.has(style_id) else "klassik"


## Stil aus den Startangaben lesen (`-- --haende=kantig`), damit man ihn im laufenden Spiel ansehen kann.
static func from_args() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--haende="):
			use(String(a).substr(9))


static func f(key: String) -> float:
	return float((STYLES[id] as Dictionary)[key])


static func flag(key: String) -> bool:
	return bool((STYLES[id] as Dictionary)[key])


static func i(key: String) -> int:
	return int((STYLES[id] as Dictionary)[key])
