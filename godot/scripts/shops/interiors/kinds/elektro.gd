class_name RoomElektro
extends RefCounted
## Elektroladen (Auftrag 64): Vorführtische mit Handys am Kabel, Fernsehwand, Hüllen- und Kabelwand, Kopfhörer, Kameras, Boxen,
## Reparaturplatz mit offenem Handy auf der Theke. Modelle: tools/shopretail_technik.py.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.0)
	var d := 5.4
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.2
	var st := []
	var sp := []
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.72, 0.74, 0.75), Color(0.2, 0.22, 0.27), Color(0.74, 0.7, 0.63)][v]
	var acc: Color = [Color(0.16, 0.4, 0.5), Color(0.72, 0.38, 0.16), Color(0.26, 0.46, 0.32)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.44, 0.44, 0.45), Color(0.56, 0.56, 0.57), Color(0.28, 0.28, 0.3), 0.5],
		"wall": [13, wall_c, wall_c.darkened(0.2), acc, 0.2, 0.42],
		"ceil": [7, Color(0.84, 0.84, 0.84), Color.WHITE, Color(0.52, 0.52, 0.54), 0.6]}, rng)
	m.corners(w, d, h)
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005
	var cz := -1.4

	# Theke mit Reparaturplatz
	var reg := m.counter(Vector3(0.6, 0.0, cz), 2.6, "lack", [Color(0.2, 0.24, 0.28), Color(0.62, 0.6, 0.55), Color(0.22, 0.3, 0.26)][v], "holz")
	m.register(reg)
	m.put("reparaturplatz", Vector3(-0.2, 1.0, cz + 0.02), 0.0)
	m.put("schild_reparatur", Vector3(-0.1, 0.72, cz + 0.318))
	m.put("handy_halter_%d" % (rng.randi() % 6), Vector3(0.62, 1.0, cz + 0.12))
	m.put("laptop_1", Vector3(0.95, 1.0, cz - 0.08), PI)

	# Rückwand hinter der Theke: Regal mit Kartons, Boxen, Kameras
	for i in 3:
		var x := -0.42 + i * 1.02
		RetailProps.rack(m, "regal_hell", Vector3(x, 0.0, back), 0.0, [["elektroreihe"], ["elektroreihe"], ["elektroreihe"], [["kameras", "funkbox", "kameras"][i]], [["funkbox", "elektroreihe", "elektroreihe"][i]]], rng)
		m.put("leuchtband", Vector3(x, 2.02, back))
		m.put("lautsprecher", Vector3(x - 0.28, 1.888, back + 0.16), 0.08)
		m.put("lautsprecher", Vector3(x + 0.28, 1.888, back + 0.16), -0.08)

	# Linke Wand: Hüllen, dann Kabel und Kopfhörer
	for i in 2:
		m.put("huellenwand", Vector3(left, 0.42, -0.9 + i), PI / 2.0)
		m.put("leuchtband", Vector3(left, 1.99, -0.9 + i), PI / 2.0)
	RoomProps2.station(st, Vector3(left, 0.0, -0.4), PI / 2.0, 0.14, 2.0, 1.7, 0)
	RoomProps2.spot(sp, Vector3(left, 0.0, -0.4), PI / 2.0, 0.14, 0.65)
	m.put("kabelwand", Vector3(left, 0.42, 1.55), PI / 2.0)
	m.put("leuchtband", Vector3(left, 1.99, 1.55), PI / 2.0)
	m.put("standbox", Vector3(left + 0.22, 0.0, 2.32), PI / 2.0, {"solid": true})
	m.put("lautsprecher", Vector3(left + 0.22, 0.92, 2.32), PI / 2.0 + 0.1)
	RoomProps2.station(st, Vector3(left, 0.0, 1.6), PI / 2.0, 0.14, 1.2, 1.7, 1)
	RoomProps2.spot(sp, Vector3(left, 0.0, 1.6), PI / 2.0, 0.14, 0.65)
	m.put("plakat_07", Vector3(left, 1.55, -1.95), PI / 2.0)
	m.put("uhr_0", Vector3(left, 2.5, 0.85), PI / 2.0)

	# Vorführtische rechts, darüber die Fernsehwand
	for i in 2:
		var at := Vector3(right - 0.4, 0.0, 0.25 + i * 1.62)
		m.push(at, -PI / 2.0)
		m.put("vorfuehrtisch", Vector3.ZERO, 0.0, {"solid": true})
		if i == 0:
			for q in 5:
				m.put("handy_halter_%d" % ((q + v) % 6), Vector3(-0.52 + q * 0.26, 0.88, 0.14))
			m.put("tablet_halter", Vector3(-0.4, 0.88, -0.14))
			m.put("tablet_halter", Vector3(0.4, 0.88, -0.14))
			m.put("kopfhoerer", Vector3(0.0, 0.88, -0.14), 0.3, {"tint": Color(0.8, 0.76, 0.68)})
		else:
			m.put("laptop_0", Vector3(-0.44, 0.88, 0.02))
			m.put("konsole", Vector3(0.02, 0.88, -0.05))
			for q in 3:
				m.put("kopfhoerer", Vector3(0.36 + (q % 2) * 0.2, 0.88, 0.17 - q * 0.17), -0.3 + q * 0.25, {"tint": [Color(0.66, 0.26, 0.2), Color(0.24, 0.26, 0.29), Color(0.3, 0.48, 0.55)][q]})
		m.pop()
		RoomProps2.station(st, at, -PI / 2.0, 0.0, 1.2, 0.6, 3 - i, 1.0)
		RoomProps2.spot(sp, at, -PI / 2.0, 0.35, 0.55)
	for i in 3:
		m.put("tvwand", Vector3(right, 1.86, -0.4 + i * 1.2), -PI / 2.0, {"scale": Vector3(1, 1.1, 1)})
	for i in 3:
		m.put("bildschirm_%d" % ((i + v) % 4), Vector3(right - 0.02, 2.14, -0.4 + i * 1.2), -PI / 2.0, {"scale": 1.06})
	m.put("pflanze_bogenhanf", Vector3(-w / 2.0 + 0.32, 0.0, -2.1))
	m.put("feuerloescher", Vector3(right, 1.1, -1.05), -PI / 2.0)
	m.put("haenge_beratung", Vector3(0.9, h, 0.35), 0.0)
	RetailProps.title(root, m, title, Vector3(0.6, 2.62, back + 0.02), acc.darkened(0.25), Color(0.95, 0.95, 0.92), "blech", 0.0, 2.4)
	var name_label: Label3D = root.get_child(-1)                # lange Namen bleiben auf dem Schild
	name_label.pixel_size = minf(name_label.pixel_size, 2.15 / ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.font_size).x)

	for i in 2:
		for q in 2:
			m.lamp(root, "lampe_schiene", Vector3(-1.15 + i * 2.2, h, -0.9 + q * 2.1), Color(1.0, 0.96, 0.9), 1.15, 5.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
