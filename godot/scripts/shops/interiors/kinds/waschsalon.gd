class_name RoomWaschsalon
extends RefCounted
## Waschsalon (Auftrag 64): Frontlader mit Lochtrommel an beiden Wänden, gestapelte Trockner mit Abluftrohren hinten, Falttisch, Wäschewagen,
## Waschmittelautomat, Wechselgeld auf der Theke, Wartebank, schwarzes Brett. Modelle: tools/shopretail_dienst.py.

const LAUNDRY := [Color(0.72, 0.24, 0.2), Color(0.24, 0.38, 0.62), Color(0.84, 0.66, 0.26), Color(0.3, 0.52, 0.4), Color(0.86, 0.84, 0.8), Color(0.55, 0.34, 0.52)]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(6.0)
	var d := RoomKit.depth(8.0)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.65
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.62, 0.72, 0.76), Color(0.74, 0.76, 0.6), Color(0.76, 0.7, 0.64)][v]
	var tile: Color = [Color(0.84, 0.87, 0.87), Color(0.86, 0.87, 0.78), Color(0.87, 0.83, 0.82)][v]
	var floor2: Color = [Color(0.4, 0.54, 0.6), Color(0.5, 0.56, 0.42), Color(0.52, 0.42, 0.4)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.74, 0.75, 0.73), floor2, Color(0.4, 0.41, 0.42), 0.4],
		"wall": [10, wall_c, tile, Color(0.5, 0.53, 0.54), 0.15, 1.25],
		"ceil": [7, Color(0.84, 0.85, 0.84), Color.WHITE, Color(0.55, 0.56, 0.57), 0.6]}, rng)
	m.corners(w, d, h)
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005

	# Waschmaschinen an beiden Seitenwänden, eine ist kaputt, in den meisten steckt Wäsche; darüber laufen die Rohre
	var broken := 1 + rng.randi() % 8
	for i in 10:
		var on_left := i < 5
		var z := -2.8 + (i % 5) * 0.72
		m.push(Vector3(left if on_left else right, 0.0, z), PI / 2.0 if on_left else -PI / 2.0)
		m.put("waschmaschine", Vector3(0, 0, 0.04), 0.0, {"solid": true})
		m.put("schild_nr_%d" % i, Vector3(0.26, 0.79, 0.742))
		if i == broken:
			m.put("schild_defekt", Vector3(0.0, 0.62, 0.785), 0.0, {"scale": 0.62, "roll": 0.07, "tilt": -0.08})
		elif rng.randf() < 0.6:
			m.put("trommelwaesche_%d" % (rng.randi() % 2), Vector3(0, 0, 0.04), 0.0, {"tint": LAUNDRY[rng.randi() % LAUNDRY.size()], "shadow": false})
		match rng.randi() % 7:
			0: m.put("waschpulver", Vector3(0.18, 1.06, 0.3), 0.4)
			1: m.put("weichspueler", Vector3(-0.2, 1.06, 0.24), -0.3)
			2: m.put("waeschestapel_%d" % (rng.randi() % 4), Vector3(0.05, 1.06, 0.36), rng.randf_range(-0.2, 0.2))
		m.pop()
	for s: float in [-1.0, 1.0]:
		for i in 4:
			m.put("wasserleitung", Vector3(s * (w / 2.0 - 0.005), 1.42, -2.84 + i * 0.94), -s * PI / 2.0, {"shadow": false})

	# Trockner zu zweit übereinander, Abluft in die Decke
	for i in 4:
		var x := -1.05 + i * 0.70
		for q in 2:
			m.put("trockner", Vector3(x, q * 0.915, back + 0.12), 0.0, {"solid": true, "shadow": q == 0})
			if rng.randf() < 0.45:
				m.put("trommelwaesche_%d" % (rng.randi() % 2), Vector3(x, q * 0.915 - 0.085, back + 0.05), 0.0, {"tint": LAUNDRY[rng.randi() % LAUNDRY.size()], "shadow": false})
		m.put("abluftrohr", Vector3(x, 1.83, back + 0.28), 0.0, {"scale": Vector3(1, (h - 1.83) / 1.1, 1)})
	m.put("waeschekorb", Vector3(1.0, 1.83, back + 0.42), 0.1, {"tint": Color(0.86, 0.84, 0.78)})

	# Theke mit Wechselgeld und Waschpulver
	var cz := RoomKit.from_back(1.4, 8.0)
	var reg := m.counter(Vector3(1.2, 0.0, cz), 1.8, "lack", [Color(0.24, 0.42, 0.52), Color(0.4, 0.48, 0.32), Color(0.55, 0.3, 0.3)][v], "stein")
	m.register(reg)
	m.put("wechsler", Vector3(0.52, 1.0, cz - 0.04))
	m.put("waschpulver", Vector3(0.84, 1.0, cz - 0.13), 0.15)
	m.put("weichspueler", Vector3(0.99, 1.0, cz - 0.16), -0.2)
	m.put("schild_kasse", Vector3(1.2, 0.72, cz + 0.318))

	# Falttisch mit Wäsche, Körbe, Wagen
	var t := Vector3(-1.05, 0.0, -0.55)
	m.put("falttisch", t, PI / 2.0, {"solid": true})
	m.push(t, PI / 2.0)
	for i in 3:
		m.put("waeschestapel_%d" % ((i + v) % 4), Vector3(-0.62 + i * 0.36, 0.88, -0.1 + 0.12 * (i % 2)), rng.randf_range(-0.15, 0.15))
	m.put("waeschehaufen", Vector3(0.56, 0.88, 0.02), 0.4)
	m.put("waeschekorb_voll", Vector3(-0.35, 0.22, 0.0), 0.0, {"tint": [Color(0.3, 0.52, 0.62), Color(0.6, 0.66, 0.4), Color(0.8, 0.5, 0.44)][v]})
	m.pop()
	m.put("waeschekorb_voll", Vector3(-1.98, 0.0, 0.92), PI / 2.0 + 0.2, {"tint": Color(0.74, 0.36, 0.28), "solid": true})
	m.put("waeschewagen", Vector3(1.0, 0.0, -2.15), 0.35, {"solid": true})

	# Waschmittelautomat links vorn, Wartebank vorn, Heizung unter dem Fenster
	m.put("waschmittelautomat", Vector3(left, 0.0, 1.75), PI / 2.0, {"solid": true})
	var bench_left := rng.randf() < 0.5
	var side := -1.0 if bench_left else 1.0
	m.put("wartebank", Vector3(side * (w / 2.0 - 0.36), 0.0, 3.05), -side * PI / 2.0, {"tint": [Color(0.26, 0.42, 0.52), Color(0.42, 0.48, 0.3), Color(0.56, 0.28, 0.26)][v], "solid": true})
	m.put("heizkoerper", Vector3(-side * (w / 2.0 - 0.005), 0.0, 3.1), side * PI / 2.0, {"solid": true})
	m.put("muelleimer", Vector3(-side * (w / 2.0 - 0.25), 0.0, 2.4 if not bench_left else 2.35), 0.0, {"solid": true})
	m.put("pflanze_bogenhanf", Vector3(side * (w / 2.0 - 0.25), 0.0, 2.02 if not bench_left else 3.78 - 0.02), 0.0)
	m.put("wischeimer", Vector3(-1.62, 0.0, back + 0.32), 2.4, {"solid": true})
	m.put("nassschild", Vector3(0.12, 0.0, -1.45), 0.35)
	m.put("bodenablauf", Vector3(-0.1, 0.002, -2.35))

	# Wände: Preise, Brett mit Zetteln, Plakat, Uhr, Name
	m.put("tafel_wasch", Vector3(left, 2.12, 0.1), PI / 2.0, {"scale": 1.25})
	m.put("pinnwand", Vector3(right, 1.95, 1.35), -PI / 2.0, {"scale": 1.2})
	m.put("plakat_11", Vector3(right, 2.05, -0.55), -PI / 2.0)
	for i in 3:
		m.put("zettel_%d" % ((i * 3 + v) % 8), Vector3(right, 1.82 + 0.1 * (i % 2), 0.0 + i * 0.24), -PI / 2.0)
	m.put("uhr_2", Vector3(right, 2.45, -1.5), -PI / 2.0)
	m.put("feuerloescher", Vector3(left, 1.5, 2.45), PI / 2.0)
	m.put("kamera", Vector3(right, 2.75, 3.2), -PI / 2.0)
	RetailProps.title(root, m, title, Vector3(-2.02 if w > 5.9 else -1.8, 2.62, back + 0.02), accent.darkened(0.15), Color(0.95, 0.94, 0.88), "blech", 0.0, 1.7)
	var name_label: Label3D = root.get_child(-1)                # zwei Wörter untereinander, lange Namen bleiben auf dem Schild
	name_label.text = title.replace(" ", "\n") if title.count(" ") == 1 else title
	name_label.line_spacing = -14.0
	var name_size := ThemeDB.fallback_font.get_multiline_string_size(name_label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, name_label.font_size)
	name_label.pixel_size = minf(0.0065, minf(1.5 / name_size.x, 0.4 / name_size.y))
	for iz in 3:
		for ix in 2:
			var p := Vector3((ix - 0.5) * w * 0.5, h, -d / 3.0 + iz * d / 3.0)
			m.lamp(root, "lampe_roehre", p, Rooms.COOL, 1.5 if (ix + iz) % 2 == 0 else 0.0, 6.5, {}, PI / 2.0)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(1.2, 0.0, cz - 0.95), "clerk_yaw": PI, "stations": [], "spots": []}
