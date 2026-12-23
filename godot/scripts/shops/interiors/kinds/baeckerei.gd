class_name RoomBaeckerei
extends RefCounted
## Bäckerei: Glastheke mit Kuchen und Teilchen, Brotregal mit verschiedenen Broten, Baguettekorb, Brötchenkörbe, Kaffeemaschine,
## Tütenständer, Kreidetafel, Stehtisch und Tische am Fenster.

const CRUST := Color(0.66, 0.43, 0.2)


static func _bread(b: RoomBatch, pos: Vector3, kind: int, rng: RandomNumberGenerator) -> void:
	var c := CRUST.lerp(Color(0.85, 0.65, 0.35), rng.randf() * 0.5).darkened(rng.randf() * 0.15)
	match kind:
		0:   # Laib
			b.sphere(0.1, pos + Vector3(0, 0.07, 0), c, Vector3(1.5, 0.75, 0.95), 0.0, 7, 3)
			b.box(Vector3(0.14, 0.01, 0.015), pos + Vector3(0, 0.135, 0), c.lightened(0.35), 0.0, false)
		1:   # rundes Brot
			b.sphere(0.11, pos + Vector3(0, 0.07, 0), c, Vector3(1.0, 0.7, 1.0), 0.0, 7, 3)
			b.box(Vector3(0.1, 0.01, 0.012), pos + Vector3(0, 0.12, 0), c.lightened(0.35), 0.0, false)
		2:   # Brötchen
			b.sphere(0.05, pos + Vector3(0, 0.035, 0), c, Vector3(1.2, 0.7, 1.0), 0.0, 6, 3)
		3:   # Brezel
			for i in 8:
				var a := TAU * float(i) / 8.0
				b.sphere(0.016, pos + Vector3(cos(a) * 0.05, 0.02, sin(a) * 0.04), c.darkened(0.1), Vector3.ONE, 0.0, 5, 3)
			b.box(Vector3(0.1, 0.02, 0.015), pos + Vector3(0, 0.03, 0), c.darkened(0.1), 0.0, false)
		_:   # Croissant
			for i in 3:
				var k := float(i - 1)
				b.sphere(0.03 - 0.008 * absf(k), pos + Vector3(k * 0.045, 0.03, absf(k) * -0.02), Color(0.85, 0.6, 0.28), Vector3(1, 0.9, 1.2), 0.0, 6, 3)


static func _cake(b: RoomBatch, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var c: Color = [Color(0.95, 0.88, 0.7), Color(0.4, 0.22, 0.14), Color(0.95, 0.6, 0.65), Color(0.9, 0.75, 0.3)][rng.randi() % 4]
	b.cyl(0.1, 0.1, 0.07, pos, c, 0.0, 8)
	b.cyl(0.1, 0.1, 0.012, pos + Vector3(0, 0.07, 0), c.lightened(0.3), 0.0, 8)
	b.sphere(0.018, pos + Vector3(0, 0.095, 0), Color(0.8, 0.1, 0.12), Vector3.ONE, 0.0, 5, 3)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.94, 0.88, 0.74), Color(0.9, 0.84, 0.82), Color(0.82, 0.88, 0.8)][v]
	var tile: Color = [Color(0.96, 0.93, 0.85), Color(0.7, 0.55, 0.45), Color(0.88, 0.92, 0.86)][v]
	var floor1: Color = [Color(0.6, 0.36, 0.22), Color(0.5, 0.45, 0.4), Color(0.55, 0.4, 0.3)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, floor1, floor1.lightened(0.1), Color(0.3, 0.22, 0.17), 0.33],
		"wall": [10, wall_c, tile, Color(0.62, 0.5, 0.36), 0.15, 1.1],
		"ceil": [7, Color(0.95, 0.92, 0.86), Color.WHITE, Color(0.68, 0.62, 0.55), 0.6]}, rng)
	var cz := -0.8
	var flip := -1.0 if rng.randf() < 0.5 else 1.0     # Pflanze und Zusatztisch links oder rechts
	var many_tables := rng.randf() < 0.5
	var cbody: Color = [Color(0.5, 0.32, 0.18), Color(0.35, 0.22, 0.2), Color(0.25, 0.38, 0.3)][v]
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 4.2, cbody, Color(0.86, 0.82, 0.76))
	# Glasvitrine auf der Theke (Rahmen, Glasplatte, zwei Etagen), links
	var vx := -1.15
	for sx in [-0.85, 0.85]:
		b.box(Vector3(0.03, 0.45, 0.03), Vector3(vx + sx, 1.3, cz + 0.2), Color(0.8, 0.82, 0.85))
		b.box(Vector3(0.03, 0.45, 0.03), Vector3(vx + sx, 1.3, cz - 0.2), Color(0.8, 0.82, 0.85))
	b.box(Vector3(1.75, 0.025, 0.46), Vector3(vx, 1.52, cz), Color(0.78, 0.9, 0.96), 0.35)
	b.box(Vector3(1.7, 0.02, 0.4), Vector3(vx, 1.3, cz), Color(0.95, 0.95, 0.93))
	for i in 5:
		_cake(b, Vector3(vx - 0.7 + i * 0.35, 1.075, cz + 0.02), rng)
	for i in 6:
		_bread(b, Vector3(vx - 0.7 + i * 0.28, 1.31, cz), 4 if i % 3 == 1 else 2 + (i % 2), rng)
	for i in 5:
		b.box(Vector3(0.1, 0.07, 0.01), Vector3(vx - 0.7 + i * 0.35, 1.11, cz + 0.27), Color(0.98, 0.97, 0.9))   # Preisschilder
	# Auf der Theke rechts: Brötchenkörbe, Waage, Brezeln, Kuchenständer, Weizen
	for i in 2:
		b.cyl(0.2, 0.17, 0.13, Vector3(0.45 + i * 0.5, 1.07, cz + 0.05), Color(0.72, 0.52, 0.28), 0.0, 9)
		for k in 4:
			_bread(b, Vector3(0.45 + i * 0.5 + (k % 2) * 0.12 - 0.06, 1.2, cz + 0.05 + (k >> 1) * 0.1 - 0.05), 2, rng)
	b.cyl(0.14, 0.14, 0.015, Vector3(1.55, 1.07, cz + 0.05), Color(0.9, 0.9, 0.92), 0.0, 8)
	b.cyl(0.012, 0.012, 0.12, Vector3(1.55, 1.085, cz + 0.05), Color(0.8, 0.8, 0.82), 0.0, 5)
	for k in 3:
		b.cyl(0.11 - k * 0.02, 0.11 - k * 0.02, 0.01, Vector3(1.55, 1.2 + k * 0.1, cz + 0.05), Color(0.95, 0.94, 0.9), 0.0, 8)
	b.box(Vector3(0.28, 0.06, 0.2), Vector3(0.0, 1.1, cz + 0.28), Color(0.88, 0.88, 0.9))               # Waage
	b.box(Vector3(0.18, 0.015, 0.14), Vector3(0.0, 1.14, cz + 0.28), Color(0.7, 0.72, 0.75))
	# Brotregal an der Rückwand (hinter dem Verkäufer) mit Laiben, Baguettekorb in der Ecke
	RoomProps.shelf_unit(b, Vector3(-0.6, 0.0, -d / 2.0 + 0.2), 0.0, Vector3(3.8, 2.2, 0.35), 4, rng, [CRUST], "bread", false, false, Color(0.45, 0.3, 0.17))
	b.solid(Vector3(3.8, 2.2, 0.35), Vector3(-0.6, 1.1, -d / 2.0 + 0.2))
	b.cyl(0.2, 0.17, 0.5, Vector3(-2.45, 0.0, -2.3), Color(0.7, 0.5, 0.26), 0.0, 9)
	b.solid_cyl(0.2, 0.5, Vector3(-2.45, 0.25, -2.3))
	for i in 6:
		var a := TAU * float(i) / 6.0
		b.push(Vector3(-2.45 + cos(a) * 0.06, 0.45, -2.3 + sin(a) * 0.06), 0.0, 0.0)
		b.cyl(0.03, 0.03, 0.8 + (i % 3) * 0.05, Vector3.ZERO, Color(0.78, 0.56, 0.26), 0.0, 5, true)
		b.pop()
	# Kaffeemaschine rechts hinten auf Tisch
	b.box(Vector3(1.0, 0.9, 0.5), Vector3(1.95, 0.45, -2.55), cbody.darkened(0.1), 0.0, false)
	b.solid(Vector3(1.0, 0.9, 0.5), Vector3(1.95, 0.45, -2.55))
	b.box(Vector3(0.55, 0.4, 0.45), Vector3(1.95, 1.1, -2.55), Color(0.2, 0.2, 0.22))
	b.box(Vector3(0.5, 0.1, 0.2), Vector3(1.95, 1.2, -2.4), Color(0.75, 0.77, 0.8))
	b.box(Vector3(0.1, 0.03, 0.04), Vector3(1.8, 1.14, -2.3), Color(0.3, 1.0, 0.4), 2.0)
	b.cyl(0.035, 0.03, 0.07, Vector3(1.95, 0.99, -2.38), Color(0.95, 0.94, 0.9), 0.0, 6)
	# Tütenständer und Kreidetafel an der Wand rechts
	b.box(Vector3(0.12, 0.5, 0.4), Vector3(w / 2.0 - 0.07, 1.4, 0.4), Color(0.5, 0.35, 0.2), 0.0, false)
	for i in 5:
		b.box(Vector3(0.1, 0.3, 0.1), Vector3(w / 2.0 - 0.16, 1.3 + (i % 2) * 0.05, 0.25 + i * 0.07), Color(0.75, 0.6, 0.4), 0.0, false)
	RoomProps.menu_board(root, b, Vector3(w / 2.0 - 0.04, 1.9, -1.2), ["Heute frisch", "Laugenbrezel 1,20", "Brötchen 0,50"], -PI / 2.0, Vector2(1.3, 0.8), Color(0.12, 0.15, 0.13), Color(0.85, 0.8, 0.7))
	# Weizenstrauß in der Vase auf dem Regal, Bilder
	for i in 5:
		b.push(Vector3(-2.2 + i * 0.03, 2.26, -d / 2.0 + 0.2), 0.0, 0.0)
		b.cyl(0.006, 0.006, 0.4, Vector3.ZERO, Color(0.8, 0.7, 0.3), 0.0, 4, false)
		b.sphere(0.022, Vector3(0, 0.42, 0), Color(0.9, 0.78, 0.4), Vector3(0.6, 1.8, 0.6), 0.0, 5, 3)
		b.pop()
	RoomProps.title_sign(root, b, title, Vector3(0, 2.62, -d / 2.0 + 0.05), accent, 3.2)
	RoomProps.picture(b, Vector3(-w / 2.0 + 0.04, 1.8, -0.8), PI / 2.0, Vector2(0.8, 0.6), rng)
	RoomProps.picture(b, Vector3(-w / 2.0 + 0.04, 1.8, 0.7), PI / 2.0, Vector2(0.5, 0.6), rng)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.4, 2.0), PI / 2.0)
	# Gäste: ein Stehtisch mit Bechern, zwei Tische
	RoomProps.table(b, Vector3(2.2, 0.0, 1.5), Vector2(0.7, 0.7), Color(0.85, 0.78, 0.66), true, true)
	b.cyl(0.04, 0.035, 0.09, Vector3(2.12, 1.05, 1.45), Color(0.95, 0.94, 0.9), 0.0, 6)
	b.cyl(0.04, 0.035, 0.09, Vector3(2.3, 1.05, 1.58), Color(0.95, 0.94, 0.9), 0.0, 6)
	for i in 1:
		RoomProps.table_set(b, Vector3(-1.9, 0.0, 1.7), Vector2(0.8, 0.8), Color(0.82, 0.72, 0.55), Color(0.4, 0.28, 0.18))
	b.cyl(0.04, 0.035, 0.09, Vector3(-1.9, 0.795, 1.7), Color(0.95, 0.94, 0.9), 0.0, 6)
	b.cyl(0.015, 0.015, 0.1, Vector3(-1.75, 0.795, 1.6), Color(0.85, 0.85, 0.85), 0.0, 5)
	RoomProps.plant(b, Vector3(-2.45 * flip, 0.0, 0.1), rng)
	if many_tables:
		RoomProps.table_set(b, Vector3(-1.9 * flip, 0.0, 0.2), Vector2(0.8, 0.8), Color(0.82, 0.72, 0.55), Color(0.4, 0.28, 0.18))
	# Licht
	for i in 3:
		var p := Vector3(-1.6 + i * 1.6, h - 0.9, -0.2 + (i % 2) * 1.5)
		RoomProps.pendant(b, p, h, Color(0.78, 0.6, 0.35), 0.2)
		RoomKit.lamp(root, p - Vector3(0, 0.25, 0), Rooms.WARM, 1.5, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.9, 0.0, cz - 0.95), "clerk_yaw": PI}
