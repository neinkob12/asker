class_name RoomWaschsalon
extends RefCounted
## Waschsalon: Reihen von Waschmaschinen mit runder Tür und Bedienfeld, Trockner übereinander, Falttisch, Wäschekörbe,
## Waschmittelautomat, Bank, Wanduhr, Hinweistafel mit Zetteln, Preistafel.

const LAUNDRY := [Color(0.85, 0.3, 0.3), Color(0.3, 0.5, 0.85), Color(0.95, 0.85, 0.35), Color(0.35, 0.7, 0.5), Color(0.9, 0.9, 0.92), Color(0.8, 0.5, 0.75)]


## Maschine mit runder Tür auf der Schauseite (+Z des eigenen Systems): Körper, Tür, Glas mit Wäsche, Bedienfeld.
static func _washer(b: RoomBatch, pos: Vector3, yaw: float, body: Color, rng: RandomNumberGenerator, dryer := false, level := 0) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.66, 0.9, 0.62), Vector3(0, 0.45, 0), body, 0.0, false)
	b.box(Vector3(0.66, 0.03, 0.62), Vector3(0, 0.915, 0), body.lightened(0.1))
	b.box(Vector3(0.6, 0.14, 0.02), Vector3(0, 0.82, 0.31), Color(0.25, 0.28, 0.32), 0.0, false)                # Bedienfeld
	for i in 3:
		b.box(Vector3(0.04, 0.04, 0.025), Vector3(-0.2 + i * 0.07, 0.82, 0.325), [Color(0.3, 0.9, 0.4), Color(0.95, 0.8, 0.2), Color(0.9, 0.3, 0.25)][i], 1.0 if i == 0 else 0.4)
	b.box(Vector3(0.16, 0.06, 0.03), Vector3(0.18, 0.82, 0.325), Color(0.1, 0.12, 0.1))
	b.push(Vector3(0, 0.42, 0.31), 0.0, PI / 2.0)
	b.cyl(0.24, 0.24, 0.04, Vector3.ZERO, Color(0.75, 0.77, 0.8), 0.0, 12)
	var glass := Color(0.45, 0.62, 0.82) if not dryer else Color(0.82, 0.7, 0.45)
	b.cyl(0.19, 0.19, 0.05, Vector3.ZERO, glass, 0.45, 12)
	b.pop()
	if rng.randf() < 0.5:
		b.sphere(0.1, Vector3(rng.randf_range(-0.04, 0.04), 0.38, 0.3), LAUNDRY[rng.randi() % LAUNDRY.size()], Vector3(1.2, 0.8, 0.3), 0.0, 6, 3)
	b.pop()
	if level == 0:
		b.solid(Vector3(0.66, 0.9, 0.62), Vector3.ZERO)


static func _laundry_basket(b: RoomBatch, pos: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	b.cyl(0.26, 0.2, 0.32, pos, col, 0.0, 9, false)
	b.cyl(0.27, 0.27, 0.03, pos + Vector3(0, 0.32, 0), col.darkened(0.2), 0.0, 9, false)
	for i in 4:
		var a := rng.randf() * TAU
		b.sphere(0.12, pos + Vector3(cos(a) * 0.1, 0.36 + rng.randf() * 0.05, sin(a) * 0.1), LAUNDRY[rng.randi() % LAUNDRY.size()], Vector3(1.2, 0.7, 1.0), 0.0, 6, 3)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.0
	var d := 8.0
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.7, 0.8, 0.86), Color(0.82, 0.86, 0.7), Color(0.86, 0.78, 0.84)][v]
	var tile: Color = [Color(0.93, 0.95, 0.96), Color(0.92, 0.94, 0.86), Color(0.94, 0.9, 0.93)][v]
	var floor2: Color = [Color(0.68, 0.8, 0.88), Color(0.76, 0.82, 0.62), Color(0.84, 0.68, 0.76)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.9, 0.91, 0.92), floor2, Color(0.55, 0.57, 0.6), 0.45],
		"wall": [10, wall_c, tile, Color(0.55, 0.6, 0.64), 0.2, 1.1],
		"ceil": [7, Color(0.88, 0.9, 0.92), Color.WHITE, Color(0.6, 0.62, 0.64), 0.6]}, rng)
	var body: Color = [Color(0.93, 0.94, 0.96), Color(0.9, 0.9, 0.86), Color(0.88, 0.92, 0.95)][v]
	# Waschmaschinen an beiden Seitenwänden, Trockner übereinander an der Rückwand
	for side in [-1.0, 1.0]:
		for i in 5:
			var z := -2.8 + i * 0.72
			_washer(b, Vector3(side * (w / 2.0 - 0.33), 0.0, z), PI / 2.0 if side < 0.0 else -PI / 2.0, body, rng)
	for i in 4:
		var x := -1.4 + i * 0.95
		_washer(b, Vector3(x, 0.0, -d / 2.0 + 0.33), 0.0, body.darkened(0.04), rng, true, 0)
		_washer(b, Vector3(x, 0.93, -d / 2.0 + 0.33), 0.0, body.darkened(0.04), rng, true, 1)
		b.solid(Vector3(0.66, 1.85, 0.62), Vector3(x, 0.925, -d / 2.0 + 0.33))
	# Tresen mit Wechselautomat vorn rechts
	var cz := 1.4
	var reg := RoomProps.counter(b, Vector3(1.2, 0.0, cz), 1.8, Color(0.25, 0.4, 0.55), Color(0.85, 0.88, 0.9))
	b.box(Vector3(0.3, 0.4, 0.25), Vector3(0.7, 1.27, cz), Color(0.3, 0.32, 0.36))                    # Wechselautomat
	b.box(Vector3(0.18, 0.08, 0.02), Vector3(0.7, 1.35, cz + 0.13), Color(0.4, 0.9, 0.5), 1.0)
	b.box(Vector3(0.1, 0.02, 0.02), Vector3(0.7, 1.22, cz + 0.13), Color(0.05, 0.05, 0.05))
	for i in 3:
		RoomProps.pack(b, Vector3(1.6 + i * 0.12, 1.07, cz + 0.1), Vector3(0.1, 0.2, 0.07), [Color(0.3, 0.55, 0.9), Color(0.95, 0.5, 0.2), Color(0.4, 0.75, 0.45)][i])
	# Falttisch mit Wäsche, Körbe, Wagen
	RoomProps.table(b, Vector3(-1.3, 0.0, -0.1), Vector2(1.7, 0.9), Color(0.82, 0.84, 0.86))
	for i in 3:
		b.box(Vector3(0.4, 0.05 + i * 0.01, 0.3), Vector3(-1.7 + i * 0.01, 0.775 + i * 0.045, -0.1), LAUNDRY[(i * 2) % 6], 0.0, false)
	_laundry_basket(b, Vector3(-0.8, 0.0, -0.15), Color(0.3, 0.55, 0.75), rng)
	_laundry_basket(b, Vector3(-2.1, 0.0, 1.3), Color(0.85, 0.4, 0.3), rng)
	_laundry_basket(b, Vector3(0.9, 0.0, -1.2), Color(0.35, 0.65, 0.45), rng)
	b.box(Vector3(0.6, 0.06, 0.9), Vector3(1.0, 0.35, -2.2), Color(0.65, 0.67, 0.7), 0.0, false)          # Wäschewagen
	b.box(Vector3(0.6, 0.4, 0.04), Vector3(1.0, 0.55, -1.76), Color(0.65, 0.67, 0.7), 0.0, false)
	b.box(Vector3(0.6, 0.4, 0.04), Vector3(1.0, 0.55, -2.64), Color(0.65, 0.67, 0.7), 0.0, false)
	for i in 3:
		b.sphere(0.13, Vector3(1.0, 0.52, -2.45 + i * 0.25), LAUNDRY[(i + 3) % 6], Vector3(1.2, 0.7, 1.0), 0.0, 6, 3)
	# Waschmittelautomat links vorn
	b.push(Vector3(-w / 2.0 + 0.25, 0.0, 1.6), PI / 2.0)
	b.box(Vector3(0.8, 1.6, 0.4), Vector3(0, 0.8, 0), Color(0.25, 0.42, 0.7), 0.0, false)
	b.solid(Vector3(0.8, 1.6, 0.4), Vector3(0, 0.8, 0))
	for r in 4:
		for c in 3:
			b.box(Vector3(0.18, 0.18, 0.02), Vector3(-0.25 + c * 0.25, 0.5 + r * 0.25, 0.21), [Color(0.95, 0.5, 0.2), Color(0.35, 0.75, 0.45), Color(0.9, 0.9, 0.92), Color(0.85, 0.3, 0.35)][(r + c) % 4], 0.0, false)
	b.box(Vector3(0.7, 0.14, 0.02), Vector3(0, 1.5, 0.21), Color(0.95, 0.95, 0.9), 0.8, false)
	b.pop()
	# Bank an der rechten Wand vorn
	var bench_left := rng.randf() < 0.5
	b.push(Vector3((w / 2.0 - 0.3) * (-1.0 if bench_left else 1.0), 0.0, 2.9), PI / 2.0 if bench_left else -PI / 2.0)
	b.box(Vector3(1.4, 0.06, 0.4), Vector3(0, 0.45, 0), Color(0.5, 0.35, 0.2))
	b.box(Vector3(1.4, 0.4, 0.04), Vector3(0, 0.7, -0.18), Color(0.5, 0.35, 0.2))
	b.box(Vector3(0.05, 0.43, 0.35), Vector3(-0.65, 0.215, 0), Color(0.25, 0.25, 0.27), 0.0, false)
	b.box(Vector3(0.05, 0.43, 0.35), Vector3(0.65, 0.215, 0), Color(0.25, 0.25, 0.27), 0.0, false)
	b.pop()
	# Wandschmuck: Uhr, Hinweistafel mit Zetteln, Preistafel, Titel
	RoomProps.clock(b, Vector3(0.0, 2.6, -d / 2.0 + 0.03), 0.0, 0.25)
	RoomProps.title_sign(root, b, title, Vector3(-1.6, 2.65, -d / 2.0 + 0.05), accent, 2.6)
	b.box(Vector3(0.05, 0.8, 1.3), Vector3(w / 2.0 - 0.04, 1.75, -1.0), Color(0.45, 0.3, 0.18), 0.0, false)
	b.box(Vector3(0.03, 0.72, 1.22), Vector3(w / 2.0 - 0.06, 1.75, -1.0), Color(0.72, 0.52, 0.32), 0.0, false)
	for i in 7:
		b.box(Vector3(0.01, 0.16, 0.12), Vector3(w / 2.0 - 0.08, 1.6 + (i % 3) * 0.2, -1.5 + i * 0.16), [Color(0.98, 0.95, 0.5), Color(0.9, 0.95, 0.98), Color(0.98, 0.7, 0.75), Color(0.7, 0.95, 0.75)][i % 4], 0.0, false)
	RoomProps.menu_board(root, b, Vector3(-w / 2.0 + 0.04, 1.9, -0.2), ["Waschen  4,00", "Trocknen  2,00", "Waschmittel  1,00"], PI / 2.0, Vector2(1.3, 0.7), Color(0.12, 0.2, 0.3), Color(0.9, 0.9, 0.9))
	RoomProps.plant(b, Vector3(2.6 if bench_left else -2.6, 0.0, 3.15), rng)
	b.box(Vector3(0.9, 0.012, 0.6), Vector3(-1.0, 0.006, 3.3), Color(0.25, 0.25, 0.28), 0.0, false)
	for iz in 3:
		for ix in 2:
			var p := Vector3(-w / 4.0 + ix * w / 2.0, h - 0.04, -d / 3.0 + iz * d / 3.0)
			RoomProps.ceiling_light(b, p, Color(0.95, 0.98, 1.0), 1.2)
			RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.4, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(1.2, 0.0, cz - 0.95), "clerk_yaw": PI}
