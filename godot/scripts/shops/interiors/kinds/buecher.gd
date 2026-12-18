class_name RoomBuecher
extends RefCounted
## Buchladen: hohe Regale mit Buchrücken in allen Farben, Tisch mit Neuerscheinungen, Zeitschriftenständer, Lesesessel, Leiter,
## Kasse mit Lesezeichen. Warenfächer: Zeitung, Krimi, Stadtplan.


static func _books(b: RoomBatch, pos: Vector3, yaw: float, size: Vector3, rows: int, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size.x, size.y, size.z), Vector3(0, size.y / 2.0, 0), Color(0.35, 0.25, 0.17), 0.0, false)
	b.solid(Vector3(size.x, size.y, size.z), Vector3(0, size.y / 2.0, 0))
	var gap := (size.y - 0.1) / float(rows)
	for r in rows:
		b.box(Vector3(size.x - 0.06, 0.025, size.z - 0.04), Vector3(0, 0.1 + r * gap, 0.02), Color(0.28, 0.2, 0.14))
		var x := -size.x / 2.0 + 0.08
		while x < size.x / 2.0 - 0.1:
			var bw := rng.randf_range(0.03, 0.07)
			var bh := minf(rng.randf_range(0.2, 0.32), gap - 0.05)
			b.box(Vector3(bw, bh, size.z * 0.7), Vector3(x + bw / 2.0, 0.11 + r * gap + bh / 2.0, size.z * 0.12),
				Color(rng.randf_range(0.2, 0.9), rng.randf_range(0.15, 0.7), rng.randf_range(0.15, 0.7)), 0.0, false)
			x += bw + 0.005
	b.pop()


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.0
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.8, 0.72, 0.6), Color(0.66, 0.72, 0.66), Color(0.74, 0.66, 0.64)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.45, 0.32, 0.22), Color(0.38, 0.27, 0.19), Color(0.12, 0.09, 0.07), 0.14],
		"wall": [11, wall_c, Color(0.35, 0.24, 0.16), wall_c.darkened(0.35), 0.14, 0.9],
		"ceil": [7, Color(0.9, 0.86, 0.8), Color.WHITE, Color(0.55, 0.5, 0.45), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -2.0
	var reg := RoomProps.counter(b, Vector3(0.2, 0.0, cz), 2.0, Color(0.32, 0.22, 0.15), Color(0.7, 0.58, 0.42))
	# Lesezeichen-Ständer und Lampe auf der Theke
	b.box(Vector3(0.18, 0.2, 0.05), Vector3(-0.4, 1.17, cz + 0.2), Color(0.85, 0.75, 0.4))
	# Regale: Rückwand links, beide Seitenwände (Reihen)
	_books(b, Vector3(-1.7, 0.0, -d / 2.0 + 0.25), 0.0, Vector3(2.2, 2.2, 0.4), 6, rng)
	for i in 3:
		_books(b, Vector3(-w / 2.0 + 0.25, 0.0, -1.2 + i * 1.6), PI / 2.0, Vector3(1.4, 2.2, 0.4), 6, rng)
	RoomProps2.station(st, Vector3(-w / 2.0 + 0.25, 0.0, 0.4), PI / 2.0, 0.2, 1.4, 1.3, 1, 1.2)
	RoomProps2.spot(sp, Vector3(-w / 2.0 + 0.25, 0.0, 0.4), PI / 2.0, 0.2, 0.75)
	for i in 2:
		_books(b, Vector3(w / 2.0 - 0.25, 0.0, 0.5 + i * 1.7), -PI / 2.0, Vector3(1.4, 1.6, 0.4), 5, rng)
	RoomProps2.station(st, Vector3(w / 2.0 - 0.25, 0.0, 0.5), -PI / 2.0, 0.2, 1.4, 1.1, 2, 1.0)
	RoomProps2.spot(sp, Vector3(w / 2.0 - 0.25, 0.0, 0.5), -PI / 2.0, 0.2, 0.75)
	# Tisch mit Neuerscheinungen (Fach Zeitung/Krimi), Zeitungsständer
	var pal := [Color(0.7, 0.2, 0.2), Color(0.2, 0.35, 0.6), Color(0.9, 0.85, 0.7), Color(0.2, 0.5, 0.35), Color(0.15, 0.15, 0.18)]
	RoomProps2.display_table(b, st, sp, Vector3(-1.3, 0.0, 0.9), 0.0, Vector2(1.3, 0.9), Color(0.5, 0.36, 0.24), pal, 0, rng, 0.05)
	b.box(Vector3(0.7, 1.1, 0.3), Vector3(1.9, 0.55, 1.9), Color(0.3, 0.3, 0.33), 0.0, false)
	b.solid(Vector3(0.7, 1.1, 0.3), Vector3(1.9, 0.55, 1.9))
	for i in 4:
		b.box(Vector3(0.14, 0.22, 0.02), Vector3(1.65 + i * 0.16, 0.9, 2.06), pal[i % pal.size()], 0.0, false)
	RoomProps2.station(st, Vector3(1.9, 0.0, 1.9), 0.0, 0.2, 0.7, 0.9, 0, 0.7)
	RoomProps2.spot(sp, Vector3(1.9, 0.0, 1.9), 0.0, 0.2, 0.7)
	# Lesesessel in der Ecke
	b.box(Vector3(0.9, 0.45, 0.8), Vector3(w / 2.0 - 0.7, 0.225, -d / 2.0 + 0.8), Color(0.45, 0.2, 0.2), 0.0, false)
	b.box(Vector3(0.9, 0.5, 0.2), Vector3(w / 2.0 - 0.7, 0.7, -d / 2.0 + 0.4), Color(0.4, 0.18, 0.18), 0.0, false)
	b.solid(Vector3(0.9, 0.9, 0.8), Vector3(w / 2.0 - 0.7, 0.45, -d / 2.0 + 0.8))
	RoomProps.plant(b, Vector3(2.0, 0.0, 0.3), rng, true)
	RoomProps.title_sign(root, b, title, Vector3(0.2, 2.65, -d / 2.0 + 0.05), accent, 2.2)
	for i in 2:
		var p := Vector3(-1.0 + i * 2.0, h - 0.8, 0.3 + i * 0.8)
		RoomProps.pendant(b, p, h, Color(0.2, 0.4, 0.3), 0.18, 1.4, Color(1.0, 0.85, 0.6))
		RoomKit.lamp(root, p - Vector3(0, 0.25, 0), Rooms.WARM, 1.0, 5.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
