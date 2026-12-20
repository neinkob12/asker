class_name HandStyle
extends RefCounted
## Stil der Ego-Hände (20.12.2026). Ein Stil ist reine Daten: Maße, Schattierung und die Größe im Bild. `klassik` ist der alte
## Stand (errechnete Röhren) und bleibt Standard, bis der Spieler zugestimmt hat; `modell` ist der Vorschlag mit dem von Hand
## modellierten Low-Poly-Arm. Umschalten: `HandStyle.use("modell")` vor dem Bauen der Hände, im Spiel `-- --haende=modell`,
## im Bildskript `tools/shot_hands.gd -- <Ordner> --stil=modell`.

const STYLES := {
	# Stand vor den Vorschlägen: echte Maße, glatte Haut mit Glanz, weit weg im Bild
	"klassik": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 14,
		"flat": false, "toon": 0.0, "gloss": 1.0, "nails": 1.0, "crease": 1.0, "view": 1.0, "lift": 0.0, "tip": 0.78},
	# Modell: von Hand modellierter Low-Poly-Arm (CC0, `tools/build_hands.py`) statt errechneter Röhren. `asset` schaltet in
	# `HandMesh` auf die Daten aus `data/hand_arm.json` um; die Maßfaktoren davor gelten dann nicht.
	"modell": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 10,
		"flat": true, "toon": 0.0, "gloss": 0.0, "nails": 0.0, "crease": 0.0, "view": 1.6, "lift": 0.11, "tip": 0.78, "asset": true,
		"thumb_fist": [8.0, 10.0, 10.0, -20.0, -25.0, -20.0],
		"punch": {"p": Vector3(0.07, -0.05, -0.6), "r": Vector3(30, 14, -62), "c": 1.0}},
}

static var id := "klassik"


static func use(style_id: String) -> void:
	id = style_id if STYLES.has(style_id) else "klassik"


## Stil aus den Startangaben lesen (`-- --haende=modell`), damit man ihn im laufenden Spiel ansehen kann.
static func from_args() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--haende="):
			use(String(a).substr(9))


static func f(key: String) -> float:
	return float((STYLES[id] as Dictionary)[key])


static func flag(key: String) -> bool:
	return bool((STYLES[id] as Dictionary).get(key, false))


static func i(key: String) -> int:
	return int((STYLES[id] as Dictionary)[key])
