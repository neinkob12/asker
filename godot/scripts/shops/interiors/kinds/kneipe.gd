class_name RoomKneipe
extends RefCounted
## Kneipe: Holzverkleidung, langer Tresen mit Zapfanlage, Flaschenwand mit Licht von hinten, Barhocker, Spielautomaten,
## Dartscheibe, Garderobe, gerahmte Bilder, Fässer und Stammtisch.


static func _stange(b: RoomBatch, pos: Vector3, full := true) -> void:
	b.cyl(0.028, 0.032, 0.17, pos, Color(0.95, 0.76, 0.25) if full else Color(0.85, 0.88, 0.9), 0.5 if full else 0.0, 6, false)
	if full:
		b.cyl(0.03, 0.03, 0.025, pos + Vector3(0, 0.17, 0), Color(0.97, 0.97, 0.94), 0.0, 6)


static func _coaster(b: RoomBatch, pos: Vector3) -> void:
	b.cyl(0.05, 0.05, 0.006, pos, Color(0.9, 0.86, 0.75), 0.0, 8)


static func _dartboard(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.8, 0.8, 0.06), Vector3.ZERO, Color(0.22, 0.13, 0.08), 0.0, false)
	b.pop()
	b.push(pos + Vector3(sin(yaw) * 0.035, 0, cos(yaw) * 0.035), yaw, PI / 2.0)
	b.cyl(0.28, 0.28, 0.01, Vector3.ZERO, Color(0.1, 0.1, 0.1), 0.0, 14)
	b.cyl(0.24, 0.24, 0.012, Vector3.ZERO, Color(0.85, 0.82, 0.7), 0.0, 14)
	b.cyl(0.2, 0.2, 0.014, Vector3.ZERO, Color(0.15, 0.4, 0.2), 0.0, 14)
	b.cyl(0.13, 0.13, 0.016, Vector3.ZERO, Color(0.85, 0.82, 0.7), 0.0, 14)
	b.cyl(0.09, 0.09, 0.018, Vector3.ZERO, Color(0.75, 0.15, 0.12), 0.0, 14)
	b.cyl(0.035, 0.035, 0.02, Vector3.ZERO, Color(0.15, 0.4, 0.2), 0.0, 10)
	b.cyl(0.015, 0.015, 0.022, Vector3.ZERO, Color(0.75, 0.15, 0.12), 0.0, 8)
	b.pop()


static func _jacket(b: RoomBatch, pos: Vector3, col: Color) -> void:
	b.box(Vector3(0.36, 0.55, 0.08), pos + Vector3(0, -0.3, 0.06), col, 0.0, false)
	b.box(Vector3(0.1, 0.5, 0.07), pos + Vector3(-0.2, -0.3, 0.06), col.darkened(0.1), 0.0, false)
	b.box(Vector3(0.1, 0.5, 0.07), pos + Vector3(0.2, -0.3, 0.06), col.darkened(0.1), 0.0, false)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 7.0
	var d := 9.0
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var upper: Color = [Color(0.4, 0.14, 0.12), Color(0.16, 0.3, 0.22), Color(0.42, 0.34, 0.2)][v]
	var panel: Color = [Color(0.4, 0.25, 0.14), Color(0.3, 0.2, 0.12), Color(0.46, 0.3, 0.16)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.3, 0.2, 0.13), Color(0.22, 0.15, 0.1), Color(0.07, 0.05, 0.04), 0.17],
		"wall": [11, upper, panel, Color(0.16, 0.1, 0.06), 0.14, 1.35],
		"ceil": Color(0.22, 0.16, 0.12), "trim": Color(0.16, 0.1, 0.06)}, rng)
	var cz := -2.6
	var juke_z := 1.8 if rng.randf() < 0.5 else 0.4
	var darts := rng.randf() < 0.7
	var swap_arcade := rng.randf() < 0.5
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 5.4, Color(0.22, 0.12, 0.07), Color(0.4, 0.24, 0.12))
	b.box(Vector3(5.2, 0.04, 0.04), Vector3(0.0, 0.22, cz + 0.5), Color(0.82, 0.65, 0.3), 0.0, false)      # Messingstange am Fuß
	# Zapfanlage mit Gläsern links der Mitte
	b.box(Vector3(0.5, 0.06, 0.3), Vector3(-0.9, 1.1, cz + 0.05), Color(0.12, 0.12, 0.14))
	b.cyl(0.07, 0.07, 0.4, Vector3(-0.9, 1.1, cz - 0.05), Color(0.8, 0.82, 0.85), 0.0, 8)
	for i in 3:
		b.box(Vector3(0.03, 0.03, 0.1), Vector3(-1.02 + i * 0.12, 1.4, cz + 0.03), Color(0.78, 0.8, 0.84))
		b.box(Vector3(0.02, 0.1, 0.02), Vector3(-1.02 + i * 0.12, 1.4, cz + 0.1), [Color(0.2, 0.5, 0.25), Color(0.85, 0.7, 0.2), Color(0.7, 0.2, 0.15)][i])
	for i in 7:
		_stange(b, Vector3(-1.9 + i * 0.1, 1.07, cz + 0.2), i < 5)
	b.box(Vector3(0.6, 0.015, 0.3), Vector3(-1.45, 1.07, cz + 0.2), Color(0.45, 0.42, 0.4))             # Kranz
	for i in 3:
		_stange(b, Vector3(-0.95 + i * 0.1, 1.075, cz + 0.28), true)
	for i in 5:
		_coaster(b, Vector3(0.9 + i * 0.35, 1.07, cz + 0.28))
		if i % 2 == 0:
			_stange(b, Vector3(0.9 + i * 0.35, 1.076, cz + 0.28), true)
	b.cyl(0.1, 0.08, 0.06, Vector3(1.9, 1.07, cz - 0.1), Color(0.9, 0.9, 0.88), 0.0, 8)       # Schüssel Erdnüsse
	b.cyl(0.085, 0.085, 0.02, Vector3(1.9, 1.11, cz - 0.1), Color(0.75, 0.55, 0.25), 0.0, 8)
	# Flaschenwand mit Licht von hinten
	b.box(Vector3(5.0, 1.7, 0.03), Vector3(0.0, 1.55, -d / 2.0 + 0.04), Color(1.0, 0.7, 0.28), 1.1, false)
	var bottles := [Color(0.2, 0.45, 0.25), Color(0.55, 0.3, 0.12), Color(0.75, 0.7, 0.55), Color(0.3, 0.2, 0.1), Color(0.55, 0.15, 0.15)]
	RoomProps.shelf_unit(b, Vector3(0.0, 0.0, -d / 2.0 + 0.2), 0.0, Vector3(5.2, 2.3, 0.3), 4, rng, bottles, "bottles", false, false, Color(0.3, 0.18, 0.1))
	b.solid(Vector3(5.2, 2.3, 0.3), Vector3(0.0, 1.15, -d / 2.0 + 0.2))
	RoomKit.lamp(root, Vector3(0.0, 1.8, -d / 2.0 + 0.8), Color(1.0, 0.65, 0.3), 1.0, 4.0)
	# Barhocker
	for i in 3:
		RoomProps.stool(b, Vector3(-2.3 + i * 0.7, 0.0, cz + 0.9), Color(0.5, 0.12, 0.1), 0.72)
		RoomProps.stool(b, Vector3(0.9 + i * 0.7, 0.0, cz + 0.9), Color(0.5, 0.12, 0.1), 0.72)
	# Tische: Stühle, Bierdeckel, Gläser, Kerze
	for r in 2:
		for c in 2:
			var x := -2.0 + c * 4.0
			var z := 0.8 + r * 2.4
			RoomProps.table_set(b, Vector3(x, 0.0, z), Vector2(1.2, 0.9), Color(0.45, 0.3, 0.17), Color(0.3, 0.18, 0.1))
			_coaster(b, Vector3(x - 0.3, 0.755, z + 0.1))
			_coaster(b, Vector3(x + 0.3, 0.755, z - 0.1))
			_stange(b, Vector3(x - 0.3, 0.76, z + 0.1), r == 0)
			_stange(b, Vector3(x + 0.3, 0.76, z - 0.1), c == 1)
			b.cyl(0.03, 0.03, 0.08, Vector3(x, 0.76, z), Color(0.9, 0.85, 0.7), 0.0, 6)
			b.sphere(0.012, Vector3(x, 0.86, z), Color(1.0, 0.75, 0.3), Vector3(0.7, 1.5, 0.7), 2.5, 5, 3)
	# Stammtisch links hinten mit Schild
	RoomProps.table(b, Vector3(-2.7, 0.0, -1.0), Vector2(1.1, 1.1), Color(0.5, 0.33, 0.17), false, true)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.3
		RoomProps.stool(b, Vector3(-2.7 + cos(a) * 0.8, 0.0, -1.0 + sin(a) * 0.8), Color(0.28, 0.17, 0.1), 0.48)
	b.box(Vector3(0.7, 0.18, 0.03), Vector3(-2.7, 1.9, -1.0), Color(0.3, 0.2, 0.1), 0.0, false)
	b.box(Vector3(0.012, 0.8, 0.012), Vector3(-2.95, 2.5, -1.0), Color(0.1, 0.1, 0.1), 0.0, false)
	b.box(Vector3(0.012, 0.8, 0.012), Vector3(-2.45, 2.5, -1.0), Color(0.1, 0.1, 0.1), 0.0, false)
	RoomKit.text(root, "Stammtisch", Vector3(-2.7, 1.9, -0.975), 0.0, 0.0034, Color(0.95, 0.85, 0.6), 40)
	# Fässer
	RoomProps.barrel(b, Vector3(3.0, 0.0, -3.7), 0.35, 0.85, Color(0.42, 0.26, 0.12))
	RoomProps.barrel(b, Vector3(-3.0, 0.0, -3.7), 0.35, 0.85, Color(0.42, 0.26, 0.12))
	RoomProps.barrel(b, Vector3(3.1, 0.0, 3.5), 0.33, 0.8, Color(0.38, 0.24, 0.12))
	# Spielautomaten rechts, Jukebox und Dartscheibe links
	RoomProps.arcade(b, Vector3(w / 2.0 - 0.4, 0.0, -1.3), -PI / 2.0, Color(0.15, 0.2, 0.45) if not swap_arcade else Color(0.4, 0.12, 0.12), Color(0.4, 0.95, 0.6))
	RoomProps.arcade(b, Vector3(w / 2.0 - 0.4, 0.0, -0.4), -PI / 2.0, Color(0.45, 0.12, 0.15) if not swap_arcade else Color(0.12, 0.3, 0.3), Color(0.95, 0.75, 0.3) if not swap_arcade else Color(0.9, 0.4, 0.8))
	RoomKit.lamp(root, Vector3(w / 2.0 - 1.1, 1.5, -0.8), Color(0.55, 0.95, 0.7), 0.8, 3.0)
	b.push(Vector3(-w / 2.0 + 0.35, 0.0, juke_z), PI / 2.0)
	b.box(Vector3(0.9, 1.3, 0.5), Vector3(0, 0.65, 0), Color(0.45, 0.2, 0.1), 0.0, false)
	b.solid(Vector3(0.9, 1.3, 0.5), Vector3(0, 0.65, 0))
	b.box(Vector3(0.7, 0.6, 0.03), Vector3(0, 0.95, 0.26), Color(1.0, 0.6, 0.2), 1.5, false)
	b.sphere(0.35, Vector3(0, 1.25, 0.0), Color(0.5, 0.22, 0.1), Vector3(1.0, 0.7, 0.8), 0.0, 8, 4)
	b.box(Vector3(0.5, 0.06, 0.03), Vector3(0, 0.5, 0.27), Color(0.9, 0.8, 0.5), 0.5)
	b.pop()
	if darts:
		_dartboard(b, Vector3(-w / 2.0 + 0.05, 1.7, -3.1), PI / 2.0)
	else:
		RoomProps.picture(b, Vector3(-w / 2.0 + 0.04, 1.75, -3.1), PI / 2.0, Vector2(0.9, 0.6), rng)
	# Garderobe, Bilder, Pokale
	b.box(Vector3(0.04, 0.12, 1.3), Vector3(w / 2.0 - 0.05, 1.9, 3.2), Color(0.25, 0.15, 0.08), 0.0, false)
	for i in 5:
		b.box(Vector3(0.08, 0.04, 0.04), Vector3(w / 2.0 - 0.09, 1.87, 2.7 + i * 0.25), Color(0.8, 0.65, 0.3))
	_jacket(b, Vector3(w / 2.0 - 0.12, 1.85, 2.95), Color(0.2, 0.22, 0.3))
	_jacket(b, Vector3(w / 2.0 - 0.12, 1.85, 3.45), Color(0.45, 0.3, 0.2))
	for i in 3:
		RoomProps.picture(b, Vector3(-w / 2.0 + 0.04, 1.75, 0.6 + i * 1.4) if i > 0 else Vector3(-w / 2.0 + 0.04, 1.75, 3.3), PI / 2.0, Vector2(0.7, 0.5) if i != 1 else Vector2(0.5, 0.7), rng)
	b.box(Vector3(1.4, 0.04, 0.25), Vector3(w / 2.0 - 0.14, 2.2, -2.2), Color(0.3, 0.18, 0.1), 0.0, false)
	for i in 4:
		b.cyl(0.05, 0.03, 0.12, Vector3(w / 2.0 - 0.14, 2.22, -2.7 + i * 0.3), Color(0.85, 0.7, 0.25), 0.0, 7)
		b.sphere(0.04, Vector3(w / 2.0 - 0.14, 2.38, -2.7 + i * 0.3), Color(0.85, 0.7, 0.25), Vector3.ONE, 0.0, 6, 3)
	RoomProps.title_sign(root, b, title, Vector3(0, 2.75, -d / 2.0 + 0.4), accent, 3.6)
	b.box(Vector3(1.1, 0.4, 0.04), Vector3(-w / 2.0 + 0.04, 2.5, 1.8), Color(1.0, 0.7, 0.25), 1.6, false)
	RoomKit.text(root, "Frisch gezapft", Vector3(-w / 2.0 + 0.08, 2.5, 1.8), PI / 2.0, 0.0038, Color(0.35, 0.18, 0.05), 40)
	# Licht
	for i in 4:
		var p := Vector3(-2.6 + i * 1.75, h - 0.9, -0.5 + (i % 2) * 3.0)
		RoomProps.pendant(b, p, h, Color(0.2, 0.38, 0.26), 0.22, 1.2, Color(1.0, 0.8, 0.5))
		RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Color(1.0, 0.72, 0.42), 1.8, 7.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.3, 0.0, cz - 0.95), "clerk_yaw": PI}
