class_name HandStyle
extends RefCounted
## Stil der Ego-Hände (20.12.2026). Ein Stil ist reine Daten: Maße, Schattierung und die Größe im Bild. `modell` ist der von Hand
## modellierte Low-Poly-Arm und seit der Zustimmung des Spielers der Standard; `klassik` ist der alte Stand (errechnete Röhren).
## Umschalten: `HandStyle.use("klassik")` vor dem Bauen der Hände, im Spiel `-- --haende=klassik`,
## im Bildskript `tools/shot_hands.gd -- <Ordner> --stil=klassik`.

const STYLES := {
	# Stand vor den Vorschlägen: echte Maße, glatte Haut mit Glanz, weit weg im Bild
	"klassik": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 14,
		"flat": false, "toon": 0.0, "gloss": 1.0, "nails": 1.0, "crease": 1.0, "view": 1.0, "lift": 0.0, "tip": 0.78},
	# Modell: von Hand modellierter Low-Poly-Arm (CC0, `tools/build_hands.py`) statt errechneter Röhren. `asset` schaltet in
	# `HandMesh` auf die Daten aus `data/hand_arm.json` um; die Maßfaktoren davor gelten dann nicht.
	"modell": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 10,
		"flat": true, "toon": 0.0, "gloss": 0.0, "nails": 0.0, "crease": 0.0, "view": 1.18, "lift": 0.03, "tip": 0.78, "asset": true,
		"thumb_fist": [8.0, 10.0, 10.0, -20.0, -25.0, -20.0]},
	# Vorschläge aus Auftrag 66 (`tools/build_hands_fine.py`), der Spieler wählt: gleiche Gelenke, also passen alle Griffe.
	# `file` sind die Daten in `data/`, `tailored` der Ärmel mit Falten und Bündchen statt des glatten Rohrs, ohne rotes Armband.
	"glatt": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 20,
		"flat": false, "toon": 0.0, "gloss": 0.45, "nails": 1.0, "crease": 1.0, "view": 1.18, "lift": 0.03, "tip": 0.78, "asset": true, "file": "hand_glatt", "tailored": true, "dist_max": 38.0,
		"thumb_fist": [55.5, -5.0, -5.0, -8.5, -22.0, -12.0, 44.5]},
	"natur": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 20,
		"flat": false, "toon": 0.0, "gloss": 0.45, "nails": 1.0, "crease": 1.0, "view": 1.18, "lift": 0.03, "tip": 0.78, "asset": true, "file": "hand_natur", "tailored": true, "dist_max": 38.0,
		"thumb_fist": [35.0, -5.0, -5.0, -23.0, -7.0, -1.5, 45.0]},
	"kante": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 14,
		"flat": true, "toon": 0.0, "gloss": 0.0, "nails": 1.0, "crease": 1.0, "view": 1.18, "lift": 0.03, "tip": 0.78, "asset": true, "file": "hand_kante", "tailored": true, "dist_max": 38.0,
		"thumb_fist": [35.0, -5.0, -5.0, -23.0, -7.0, -1.5, 45.0]},
	# Echte Hand (zweiter Anlauf, 23.12.2026: „sehen nicht aus wie Hände“): Form aus einer von Hand geformten Hand (Blender Studio, CC0), eigene Gelenke in
	# echten Maßen, Haut mit Falten, Adern und Nägeln als Textur (`tools/build_hands_real.py`). Die Griffe sind für die alte, breitere Hand abgestimmt;
	# `HandsBalance.real_palm` rechnet ihre Punkte um.
	"echt": {"thick": 1.0, "flen": 1.0, "palm_w": 1.0, "palm_t": 1.0, "arm": 1.0, "n": 2.3, "fsegs": 8, "psegs": 16, "asegs": 28,
		"flat": false, "toon": 0.0, "gloss": 1.0, "nails": 0.0, "crease": 0.0, "view": 1.18, "lift": 0.03, "tip": 0.78, "asset": true, "file": "hand_echt", "tailored": true, "real": true, "dist_max": 62.0,
		"thumb_fist": [30.0, 20.0, 35.0, -10.0, -10.0, 0.0, 30.0]},
}

static var id := "modell"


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


static func num(key: String, fallback: float) -> float:
	return float((STYLES[id] as Dictionary).get(key, fallback))


static func text(key: String, fallback: String) -> String:
	return String((STYLES[id] as Dictionary).get(key, fallback))


static func i(key: String) -> int:
	return int((STYLES[id] as Dictionary)[key])
