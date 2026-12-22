class_name RoomBlumen
extends RefCounted
## Blumenladen: Eimer mit Schnittblumen auf Stufenregalen, Topfpflanzen, Bindetisch mit Band und Schere, Kühlzelle mit Sträußen,
## Kreidetafel, Töpfe an den Wänden, Hängeampeln und Kränze, viel Grün (dichter seit Auftrag 56). Warenfächer: Rosen, Sträuße, Topfpflanzen.


## Schmales Wandbrett mit kleinen Töpfen.
static func _pots(b: RoomBatch, pos: Vector3, yaw: float, width: float, cols: Array, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(width, 0.035, 0.24), Vector3(0, 0, 0.12), Color(0.5, 0.36, 0.22))
	var n := int(width / 0.24)
	for i in n:
		var x := -width / 2.0 + (float(i) + 0.5) * width / float(n)
		b.cyl(0.05, 0.075, 0.12, Vector3(x, 0.018, 0.13), [Color(0.7, 0.4, 0.27), Color(0.88, 0.86, 0.8), Color(0.4, 0.5, 0.52)][rng.randi() % 3], 0.0, 7)
		var green := Color(0.2 + rng.randf() * 0.15, 0.42 + rng.randf() * 0.2, 0.22)
		b.sphere(0.09, Vector3(x, 0.2, 0.13), green, Vector3(1, 0.9 + rng.randf() * 0.5, 1), 0.0, 6, 3)
		if rng.randf() < 0.55:
			var c: Color = cols[rng.randi() % cols.size()]
			for k in 3:
				b.sphere(0.03, Vector3(x + (k - 1) * 0.05, 0.27 + 0.02 * (k % 2), 0.17), c, Vector3.ONE, 0.0, 5, 3)
	b.pop()


## Ampel: Topf an Schnüren, Ranken hängen herunter.
static func _hanging(b: RoomBatch, pos: Vector3, ceiling_y: float, rng: RandomNumberGenerator) -> void:
	b.box(Vector3(0.01, ceiling_y - pos.y - 0.1, 0.01), Vector3(pos.x, (ceiling_y + pos.y + 0.1) / 2.0, pos.z), Color(0.6, 0.5, 0.36), 0.0, false)
	b.cyl(0.08, 0.13, 0.14, pos, Color(0.86, 0.82, 0.74), 0.0, 8)
	for i in 7:
		var a := TAU * float(i) / 7.0
		var g := Color(0.22 + rng.randf() * 0.12, 0.45 + rng.randf() * 0.16, 0.24)
		b.sphere(0.09, pos + Vector3(cos(a) * 0.1, 0.17, sin(a) * 0.1), g, Vector3.ONE, 0.0, 5, 3)
		b.box(Vector3(0.04, 0.2 + rng.randf() * 0.3, 0.04), pos + Vector3(cos(a) * 0.15, 0.0, sin(a) * 0.15), g.darkened(0.12), 0.0, true)


static func _wreath(b: RoomBatch, pos: Vector3, yaw: float, col: Color) -> void:
	b.push(pos, yaw)
	for i in 12:
		var a := TAU * float(i) / 12.0
		b.sphere(0.075, Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.03), Color(0.24, 0.42, 0.26) if i % 3 != 0 else col, Vector3(1, 1, 0.6), 0.0, 5, 3)
	b.pop()


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.0
	var d := 5.4
	var h := 2.9
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.88, 0.92, 0.84), Color(0.94, 0.88, 0.86), Color(0.84, 0.9, 0.92)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.45, 0.42, 0.38), Color(0.55, 0.52, 0.47), Color(0.3, 0.28, 0.26), 0.35],
		"wall": [11, wall_c, Color(0.45, 0.35, 0.25), wall_c.darkened(0.3), 0.14, 0.9],
		"ceil": [7, Color(0.94, 0.94, 0.9), Color.WHITE, Color(0.6, 0.6, 0.56), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -1.7
	var cols := [Color(0.9, 0.2, 0.3), Color(0.95, 0.85, 0.3), Color(0.95, 0.6, 0.75), Color(0.95, 0.95, 0.95), Color(0.65, 0.4, 0.85), Color(0.95, 0.55, 0.25)]
	var reg := RoomProps.counter(b, Vector3(0.3, 0.0, cz), 2.0, Color(0.35, 0.3, 0.22), Color(0.82, 0.76, 0.66))
	# Auf der Theke: Band, Schere, Papierrolle, Vase
	b.cyl(0.08, 0.08, 0.07, Vector3(-0.2, 1.07, cz + 0.1), Color(0.9, 0.3, 0.4), 0.0, 8)
	b.cyl(0.05, 0.05, 0.3, Vector3(-0.5, 1.07, cz - 0.1), Color(0.85, 0.8, 0.7), 0.0, 8)
	# Stufenregale links und rechts: je zwei Reihen Eimer (Fach Rosen / Sträuße)
	for side in [-1.0, 1.0]:
		var x: float = side * (w / 2.0 - 0.45)
		b.box(Vector3(0.7, 0.35, 2.2), Vector3(x, 0.175, 0.2), Color(0.5, 0.36, 0.22), 0.0, false)
		b.box(Vector3(0.5, 0.35, 2.2), Vector3(x + side * 0.1, 0.52, 0.2), Color(0.55, 0.4, 0.25), 0.0, false)
		b.solid(Vector3(0.7, 0.9, 2.2), Vector3(x, 0.45, 0.2))
		b.solid(Vector3(0.45, 0.6, 0.95), Vector3(x + side * 0.1, 0.3, 1.82))
		for i in 6:
			RoomProps2.flower_bucket(b, Vector3(x - side * 0.2, 0.35, -0.72 + i * 0.37), cols[(i + (0 if side < 0.0 else 2)) % cols.size()], rng)
			RoomProps2.flower_bucket(b, Vector3(x + side * 0.13, 0.7, -0.72 + i * 0.37), cols[(i + 3) % cols.size()], rng)
		for i in 3:                       # Eimer auf dem Boden davor, zur Tür hin
			RoomProps2.flower_bucket(b, Vector3(x + side * (0.1 - 0.12 * (i % 2)), 0.0, 1.5 + i * 0.32), cols[(i * 2 + (1 if side < 0.0 else 0)) % cols.size()], rng)
		for i in 2:
			_pots(b, Vector3(side * (w / 2.0), 1.75 + i * 0.42, 0.2), -side * PI / 2.0, 2.2 - 0.5 * i, cols, rng)
		_hanging(b, Vector3(side * 1.55, 2.15, 1.0), h, rng)
		_hanging(b, Vector3(side * 1.0, 2.25, -0.75), h, rng)
		_wreath(b, Vector3(side * (w / 2.0 - 0.02), 1.7, -1.75), -side * PI / 2.0, cols[2 if side < 0.0 else 0])
		RoomProps2.station(st, Vector3(x, 0.0, 0.2), -side * PI / 2.0, 0.35, 2.0, 0.8, 0 if side < 0.0 else 1, 0.9)
		RoomProps2.spot(sp, Vector3(x, 0.0, 0.2), -side * PI / 2.0, 0.35, 0.7)
	# Topfpflanzen auf einem Tisch an der Rückwand (Fach 2) und in der Ecke
	RoomProps2.display_table(b, st, sp, Vector3(-1.2, 0.0, -d / 2.0 + 0.5), 0.0, Vector2(1.2, 0.6), Color(0.55, 0.45, 0.32), [Color(0.3, 0.55, 0.3), Color(0.55, 0.3, 0.2)], 2, rng, 0.2)
	for i in 3:
		RoomProps.plant(b, Vector3(-1.5 + i * 0.4, 0.92, -d / 2.0 + 0.5), rng)
	# Fertige Sträuße in Papier auf der Theke
	for i in 3:
		var px := -0.35 - i * 0.02
		b.cyl(0.03, 0.12, 0.3, Vector3(px + i * 0.24, 1.07, cz + 0.22), Color(0.82, 0.72, 0.56), 0.0, 7, false)
		for k in 6:
			var a := TAU * float(k) / 6.0
			b.sphere(0.055, Vector3(px + i * 0.24 + cos(a) * 0.07, 1.41, cz + 0.22 + sin(a) * 0.07), cols[(i * 2 + k % 2) % cols.size()], Vector3.ONE, 0.0, 5, 3)
	RoomProps.plant(b, Vector3(w / 2.0 - 0.4, 0.0, -d / 2.0 + 0.4), rng, true)
	RoomProps.board(b, Vector3(0.3, 1.95, -d / 2.0 + 0.04), 0.0, Vector2(1.8, 0.8), Color(0.1, 0.13, 0.12), Color(0.55, 0.42, 0.28))
	RoomKit.text(root, "Rose  3\nStrauß  12", Vector3(0.3, 1.95, -d / 2.0 + 0.08), 0.0, 0.0045, Color(0.95, 0.9, 0.9), 44)
	RoomProps.title_sign(root, b, title, Vector3(0.3, 2.6, -d / 2.0 + 0.05), accent, 2.2)
	var p := Vector3(0.0, h - 0.04, 0.3)
	RoomProps.ceiling_light(b, p, Color(1.0, 0.96, 0.9), 0.8)
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.WARM, 1.2, 6.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.1, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
