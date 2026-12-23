class_name RoomCafe
extends RefCounted
## Café: Siebträgermaschine mit Mühle, Kuchenvitrine, Kreidetafel, Hängelampen, Pflanzen, Bilder, Sofaecke mit Couchtisch,
## runde Tische mit Zuckerstreuer und Speisekartenständer, Bücherregal.


static func _cup(b: RoomBatch, pos: Vector3, col := Color(0.95, 0.94, 0.9)) -> void:
	b.cyl(0.04, 0.03, 0.065, pos, col, 0.0, 7)
	b.cyl(0.036, 0.036, 0.004, pos + Vector3(0, 0.062, 0), Color(0.3, 0.17, 0.1), 0.0, 7)
	b.box(Vector3(0.02, 0.02, 0.012), pos + Vector3(0.05, 0.035, 0), col, 0.0, false)


static func _espresso_machine(b: RoomBatch, pos: Vector3) -> void:
	var chrome := Color(0.78, 0.8, 0.83)
	b.box(Vector3(0.8, 0.42, 0.5), pos + Vector3(0, 0.25, 0), chrome, 0.0, false)
	b.box(Vector3(0.8, 0.04, 0.5), pos + Vector3(0, 0.48, 0), Color(0.2, 0.2, 0.22))
	b.box(Vector3(0.82, 0.06, 0.52), pos + Vector3(0, 0.03, 0), Color(0.15, 0.15, 0.17), 0.0, false)
	for i in 2:
		var x := -0.2 + i * 0.4
		b.box(Vector3(0.1, 0.07, 0.1), pos + Vector3(x, 0.15, 0.27), Color(0.12, 0.12, 0.13))           # Brühgruppe
		b.box(Vector3(0.04, 0.035, 0.18), pos + Vector3(x, 0.14, 0.38), Color(0.1, 0.1, 0.1))            # Siebträgergriff
		b.box(Vector3(0.05, 0.04, 0.03), pos + Vector3(x, 0.3, 0.27), Color(0.3, 0.95, 0.45), 1.5)
		b.box(Vector3(0.05, 0.05, 0.03), pos + Vector3(x - 0.1, 0.34, 0.27), chrome.darkened(0.3))
	b.cyl(0.01, 0.01, 0.2, pos + Vector3(0.35, 0.05, 0.2), chrome.darkened(0.15), 0.0, 5)               # Dampflanze
	b.cyl(0.04, 0.04, 0.02, pos + Vector3(0.0, 0.5, 0.0), chrome, 0.0, 8)
	for i in 4:
		_cup(b, pos + Vector3(-0.25 + i * 0.1, 0.5, -0.05))                                              # Tassen oben
	b.sphere(0.035, pos + Vector3(0.0, 0.34, 0.26), Color(0.95, 0.9, 0.8), Vector3(1, 1, 0.4), 0.0, 6, 3)   # Manometer


static func _sofa(b: RoomBatch, pos: Vector3, yaw: float, col: Color) -> void:
	b.push(pos, yaw)
	b.box(Vector3(1.9, 0.4, 0.85), Vector3(0, 0.2, 0), col.darkened(0.2), 0.0, false)
	b.solid(Vector3(1.9, 0.8, 0.85), Vector3(0, 0.4, 0))
	b.box(Vector3(1.7, 0.14, 0.7), Vector3(0, 0.47, 0.05), col)
	b.box(Vector3(1.9, 0.45, 0.2), Vector3(0, 0.62, -0.33), col.darkened(0.1))
	b.box(Vector3(0.2, 0.28, 0.85), Vector3(-0.85, 0.54, 0), col.darkened(0.12))
	b.box(Vector3(0.2, 0.28, 0.85), Vector3(0.85, 0.54, 0), col.darkened(0.12))
	b.box(Vector3(0.38, 0.38, 0.1), Vector3(-0.45, 0.68, -0.18), Color(0.92, 0.78, 0.35))
	b.box(Vector3(0.36, 0.36, 0.1), Vector3(0.45, 0.66, -0.17), Color(0.9, 0.9, 0.86))
	for sx in [-0.8, 0.8]:
		b.box(Vector3(0.06, 0.1, 0.06), Vector3(sx, 0.0, 0.3), Color(0.2, 0.14, 0.1), 0.0, false)
	b.pop()


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := 6.6
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.84, 0.78, 0.66), Color(0.74, 0.8, 0.72), Color(0.86, 0.76, 0.72)][v]
	var stripe: Color = [Color(0.78, 0.7, 0.57), Color(0.66, 0.74, 0.64), Color(0.78, 0.66, 0.62)][v]
	var sofa_c: Color = [Color(0.2, 0.5, 0.5), Color(0.6, 0.35, 0.25), Color(0.35, 0.4, 0.6)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.5, 0.36, 0.25), Color(0.4, 0.28, 0.2), Color(0.15, 0.1, 0.08), 0.15],
		"wall": [12, wall_c, stripe, Color(0.35, 0.26, 0.2), 0.14, 0.95],
		"ceil": Color(0.9, 0.88, 0.84), "trim": Color(0.35, 0.26, 0.2)}, rng)
	var cz := -1.8
	var m := -1.0 if rng.randf() < 0.5 else 1.0        # Sofaecke links (-1) oder rechts (+1), die Tische und das Regal auf der anderen Seite
	var reg := RoomProps.counter(b, Vector3(-0.4, 0.0, cz), 3.4, Color(0.3, 0.2, 0.14), Color(0.88, 0.85, 0.8))
	_espresso_machine(b, Vector3(-1.4, 1.07, cz - 0.05))
	# Kaffeemühle, Kuchenvitrine mit drei Etagen
	b.cyl(0.07, 0.05, 0.22, Vector3(-0.7, 1.07, cz - 0.1), Color(0.15, 0.15, 0.17), 0.0, 8)
	b.cyl(0.08, 0.1, 0.18, Vector3(-0.7, 1.3, cz - 0.1), Color(0.5, 0.3, 0.15), 0.0, 8, false)
	b.cyl(0.02, 0.02, 0.1, Vector3(-0.7, 1.07, cz + 0.1), Color(0.8, 0.8, 0.8), 0.0, 5)
	var vx := 0.55
	for sx in [-0.55, 0.55]:
		for sz in [-0.2, 0.2]:
			b.box(Vector3(0.03, 0.62, 0.03), Vector3(vx + sx, 1.38, cz + sz), Color(0.78, 0.8, 0.84))
	for k in 3:
		b.box(Vector3(1.1, 0.02, 0.42), Vector3(vx, 1.15 + k * 0.2, cz), Color(0.9, 0.95, 0.97), 0.25 if k < 2 else 0.5)
		for i in 4:
			if k < 2:
				var c: Color = [Color(0.95, 0.88, 0.7), Color(0.42, 0.24, 0.15), Color(0.95, 0.6, 0.65), Color(0.9, 0.75, 0.3)][(i + k) % 4]
				b.cyl(0.08, 0.08, 0.07, Vector3(vx - 0.4 + i * 0.27, 1.16 + k * 0.2, cz), c, 0.0, 7)
				b.sphere(0.014, Vector3(vx - 0.4 + i * 0.27, 1.25 + k * 0.2, cz), Color(0.8, 0.1, 0.12), Vector3.ONE, 0.0, 5, 3)
	b.box(Vector3(1.12, 0.03, 0.44), Vector3(vx, 1.07 + 0.03, cz), Color(0.82, 0.84, 0.86))
	b.box(Vector3(1.12, 0.03, 0.44), Vector3(vx, 1.72, cz), Color(0.82, 0.84, 0.86))
	for i in 3:
		b.box(Vector3(0.08, 0.06, 0.01), Vector3(vx - 0.35 + i * 0.35, 1.1, cz + 0.23), Color(0.97, 0.95, 0.88))
	_cup(b, Vector3(1.0, 1.07, cz + 0.3))
	b.cyl(0.06, 0.06, 0.08, Vector3(-0.1, 1.07, cz + 0.28), Color(0.85, 0.82, 0.78), 0.0, 7)         # Zuckerdose
	# Rückwand: Kreidetafel mit Schrift und Zeichnung, Regal mit Tassen und Kaffeebohnengläsern
	RoomProps.board(b, Vector3(-0.4, 1.95, -d / 2.0 + 0.04), 0.0, Vector2(2.6, 1.05), Color(0.1, 0.13, 0.12), Color(0.82, 0.72, 0.55))
	RoomKit.text(root, "Kaffee  3,20\nKuchen  4,20\nMilchkaffee  3,80", Vector3(-0.75, 1.98, -d / 2.0 + 0.08), 0.0, 0.0042, Color(0.95, 0.95, 0.9), 44)
	for i in 3:
		b.box(Vector3(0.012, 0.3 - i * 0.05, 0.01), Vector3(0.6 + i * 0.1, 1.95, -d / 2.0 + 0.075), Color(0.95, 0.95, 0.9), 0.0, false)
	b.sphere(0.12, Vector3(0.75, 2.12, -d / 2.0 + 0.075), Color(0.95, 0.95, 0.9), Vector3(1, 0.5, 0.05), 0.0, 7, 3)
	b.box(Vector3(1.6, 0.04, 0.22), Vector3(2.0, 1.6, -d / 2.0 + 0.12), Color(0.35, 0.24, 0.16), 0.0, false)
	for i in 4:
		RoomProps.jar(b, Vector3(1.4 + i * 0.22, 1.62, -d / 2.0 + 0.12), 0.07, 0.2, Color(0.35, 0.2, 0.1))
	b.box(Vector3(1.6, 0.04, 0.22), Vector3(2.0, 2.0, -d / 2.0 + 0.12), Color(0.35, 0.24, 0.16), 0.0, false)
	for i in 6:
		_cup(b, Vector3(1.3 + i * 0.12, 2.02, -d / 2.0 + 0.12), [Color(0.95, 0.94, 0.9), Color(0.3, 0.5, 0.55), Color(0.85, 0.5, 0.35)][i % 3])
	# Sofaecke links mit Couchtisch, Stehlampe, Bildern
	_sofa(b, Vector3(m * (w / 2.0 - 0.5), 0.0, 1.3), -m * PI / 2.0, sofa_c)
	RoomProps.table(b, Vector3(m * 1.45, 0.0, 1.3), Vector2(0.9, 0.55), Color(0.55, 0.38, 0.22))
	b.box(Vector3(0.3, 0.03, 0.2), Vector3(m * 1.5, 0.775, 1.25), Color(0.7, 0.3, 0.3))
	b.box(Vector3(0.28, 0.03, 0.2), Vector3(m * 1.5, 0.805, 1.25), Color(0.3, 0.45, 0.65))
	_cup(b, Vector3(m * 1.3, 0.77, 1.4))
	b.cyl(0.02, 0.02, 1.5, Vector3(m * 2.35, 0.0, 2.7), Color(0.2, 0.2, 0.22), 0.0, 5)
	b.cyl(0.12, 0.12, 0.02, Vector3(m * 2.35, 0.0, 2.7), Color(0.2, 0.2, 0.22), 0.0, 8)
	b.cyl(0.18, 0.1, 0.24, Vector3(m * 2.35, 1.4, 2.7), Color(0.95, 0.85, 0.65), 0.8, 8, false)
	RoomKit.lamp(root, Vector3(m * 2.3, 1.5, 2.6), Color(1.0, 0.8, 0.5), 0.8, 3.5)
	RoomProps.picture(b, Vector3(m * (w / 2.0 - 0.04), 1.8, 0.2), -m * PI / 2.0, Vector2(0.7, 0.9), rng)
	RoomProps.picture(b, Vector3(m * (w / 2.0 - 0.04), 1.8, 1.3), -m * PI / 2.0, Vector2(0.9, 0.6), rng)
	RoomProps.picture(b, Vector3(m * (w / 2.0 - 0.04), 1.8, 2.3), -m * PI / 2.0, Vector2(0.6, 0.6), rng)
	# Tische rechts: runde Platte, Zuckerstreuer, Kartenständer, Vase
	for i in 2:
		var p := Vector3(-m * 2.0, 0.0, 0.2 + i * 1.7)
		RoomProps.table(b, p, Vector2(0.85, 0.85), Color(0.8, 0.72, 0.58), false, true)
		RoomProps.chair(b, p + Vector3(-0.6, 0, 0), PI / 2.0, Color(0.32, 0.4, 0.3))
		RoomProps.chair(b, p + Vector3(0.6, 0, 0), -PI / 2.0, Color(0.32, 0.4, 0.3))
		RoomProps.chair(b, p + Vector3(0, 0, 0.6), PI, Color(0.32, 0.4, 0.3))
		b.cyl(0.02, 0.02, 0.09, p + Vector3(-0.1, 0.77, 0.05), Color(0.85, 0.85, 0.88), 0.0, 5)
		b.box(Vector3(0.1, 0.12, 0.04), p + Vector3(0.12, 0.835, -0.1), Color(0.55, 0.35, 0.2))
		b.cyl(0.035, 0.03, 0.1, p + Vector3(0.0, 0.77, 0.0), Color(0.35, 0.5, 0.65), 0.0, 6)
		b.sphere(0.04, p + Vector3(0.0, 0.9, 0.0), [Color(0.9, 0.4, 0.5), Color(0.95, 0.8, 0.3)][i], Vector3.ONE, 0.0, 5, 3)
		_cup(b, p + Vector3(0.2, 0.77, 0.15))
	# Bücherregal rechts
	b.push(Vector3(-m * (w / 2.0 - 0.2), 0.0, -0.9), m * PI / 2.0)
	b.box(Vector3(1.0, 1.8, 0.3), Vector3(0, 0.9, 0), Color(0.4, 0.28, 0.18), 0.0, false)
	b.solid(Vector3(1.0, 1.8, 0.3), Vector3(0, 0.9, 0))
	for r in 4:
		b.box(Vector3(0.94, 0.02, 0.28), Vector3(0, 0.15 + r * 0.42, 0.01), Color(0.3, 0.2, 0.13))
		for i in 8:
			b.box(Vector3(0.05, rng.randf_range(0.22, 0.34), 0.2), Vector3(-0.4 + i * 0.1, 0.17 + r * 0.42 + 0.14, 0.05), Color(rng.randf_range(0.2, 0.85), rng.randf_range(0.2, 0.7), rng.randf_range(0.2, 0.7)), 0.0, false)
	b.pop()
	# Pflanzen: eine große, zwei hängende
	RoomProps.plant(b, Vector3(-m * 2.4, 0.0, 3.0), rng, true)
	for i in 2:
		var p := Vector3(m * 2.45 - i * m * 4.9, 2.1, -0.6 + i * 2.8)
		b.box(Vector3(0.01, h - p.y, 0.01), Vector3(p.x, (h + p.y) / 2.0, p.z), Color(0.2, 0.15, 0.1), 0.0, false)
		b.cyl(0.13, 0.08, 0.14, p, Color(0.6, 0.4, 0.28), 0.0, 7)
		for k in 4:
			b.box(Vector3(0.025, 0.4, 0.025), p + Vector3(cos(k * 1.6) * 0.1, -0.2, sin(k * 1.6) * 0.1), Color(0.25, 0.55, 0.28), 0.0, false)
		b.sphere(0.14, p + Vector3(0, 0.12, 0), Color(0.28, 0.58, 0.3), Vector3(1, 0.7, 1), 0.0, 6, 3)
	RoomProps.title_sign(root, b, title, Vector3(-0.4, 2.72, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(-m * (w / 2.0 - 0.03), 2.4, 1.6), m * PI / 2.0, 0.2)
	# Hängelampen
	for i in 3:
		var p := Vector3(-1.4 + i * 1.5, h - 0.8, -0.3 + (i % 2) * 1.6)
		RoomProps.pendant(b, p, h, Color(0.9, 0.78, 0.5), 0.17, 1.4, Color(1.0, 0.85, 0.6))
		RoomKit.lamp(root, p - Vector3(0, 0.25, 0), Rooms.WARM, 1.0, 5.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.1, 0.0, cz - 0.95), "clerk_yaw": PI}
