class_name RoomSupermarkt
extends RefCounted
## Supermarkt: Regalgänge mit Preisschienen, Kühlwand, Kasse mit Band, Einkaufskörbe und Wagen, Obst- und Gemüsekisten,
## Getränkestapel, Pfandautomat, Angebotsschild, Brotregal.


static func _basket(b: RoomBatch, pos: Vector3, yaw: float, col: Color) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.42, 0.22, 0.3), Vector3(0, 0.11, 0), col, 0.0, false)
	b.box(Vector3(0.36, 0.02, 0.24), Vector3(0, 0.225, 0), col.darkened(0.5))
	b.box(Vector3(0.4, 0.025, 0.025), Vector3(0, 0.3, 0), col.darkened(0.2))
	b.pop()


static func _cart(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	var wire := Color(0.72, 0.74, 0.77)
	b.box(Vector3(0.55, 0.04, 0.9), Vector3(0, 0.3, 0), wire, 0.0, false)
	b.box(Vector3(0.02, 0.3, 0.9), Vector3(-0.27, 0.46, 0), wire, 0.0, false)
	b.box(Vector3(0.02, 0.3, 0.9), Vector3(0.27, 0.46, 0), wire, 0.0, false)
	b.box(Vector3(0.55, 0.3, 0.02), Vector3(0, 0.46, 0.44), wire, 0.0, false)
	b.box(Vector3(0.55, 0.04, 0.04), Vector3(0, 0.95, -0.4), Color(0.85, 0.2, 0.15))
	b.box(Vector3(0.03, 0.5, 0.03), Vector3(-0.25, 0.7, -0.4), wire, 0.0, false)
	b.box(Vector3(0.03, 0.5, 0.03), Vector3(0.25, 0.7, -0.4), wire, 0.0, false)
	for sx in [-0.22, 0.22]:
		for sz in [-0.35, 0.35]:
			b.cyl(0.05, 0.05, 0.03, Vector3(sx, 0.0, sz), Color(0.1, 0.1, 0.1), 0.0, 6)
	b.pop()


static func _hanging_sign(root: Node3D, b: RoomBatch, pos: Vector3, ceil_y: float, yaw: float, txt: String, face: Color, ink: Color, size := Vector2(0.9, 0.5)) -> void:
	b.box(Vector3(0.01, ceil_y - pos.y, 0.01), Vector3(pos.x - size.x * 0.4, (ceil_y + pos.y) / 2.0, pos.z), Color(0.1, 0.1, 0.1), 0.0, false)
	b.box(Vector3(0.01, ceil_y - pos.y, 0.01), Vector3(pos.x + size.x * 0.4, (ceil_y + pos.y) / 2.0, pos.z), Color(0.1, 0.1, 0.1), 0.0, false)
	b.push(pos, yaw)
	b.box(Vector3(size.x, size.y, 0.04), Vector3.ZERO, face, 0.0, false)
	b.pop()
	for s: float in [-1.0, 1.0]:
		var off := Vector3(sin(yaw), 0, cos(yaw)) * 0.03 * s
		RoomKit.text(root, txt, pos + off, yaw + (0.0 if s > 0 else PI), 0.0045, ink, 44)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 8.0
	var d := 9.0
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.8, 0.8, 0.76), Color(0.84, 0.82, 0.7), Color(0.76, 0.82, 0.84)][v]
	var band: Color = [accent.darkened(0.2), Color(0.25, 0.45, 0.3), Color(0.25, 0.35, 0.55)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.62, 0.62, 0.6), Color(0.5, 0.5, 0.5), Color(0.38, 0.38, 0.37), 0.5],
		"wall": [13, wall_c, band, Color(0.9, 0.9, 0.88), 0.3, 1.0],
		"ceil": [7, Color(0.86, 0.86, 0.86), Color.WHITE, Color(0.55, 0.55, 0.55), 0.6]}, rng)
	var pal := RoomProps.PRODUCTS
	var st: Array = []                       # Warenfächer (Auftrag 55): Brot 0, Äpfel 1, Milch 2, Fertigsuppe 3
	var sp: Array = []                       # Standplätze für Kunden
	# Kühlwand an der Rückwand
	for i in 6:
		RoomProps.fridge(b, Vector3(-3.0 + i * 1.2, 0.0, -d / 2.0 + 0.4), 0.0, 1.18, 2.1, rng, pal, Color(0.82, 0.85, 0.88), 4)
	for i in [1, 3, 4]:
		RoomProps2.station(st, Vector3(-3.0 + i * 1.2, 0.0, -d / 2.0 + 0.4), 0.0, 0.32, 1.1, 1.6, 2, 1.0)
		RoomProps2.spot(sp, Vector3(-3.0 + i * 1.2, 0.0, -d / 2.0 + 0.4), 0.0, 0.32, 0.8)
	# Gänge: zwei Doppelregale und zwei Wandregale (Länge in z)
	var z0 := -2.1
	for gx in [-2.3, 1.7]:
		RoomProps.shelf_unit(b, Vector3(gx - 0.17, 0.0, z0), -PI / 2.0, Vector3(3.0, 1.75, 0.34), 5, rng, pal, "mixed", true, true, Color(0.66, 0.68, 0.7))
		RoomProps.shelf_unit(b, Vector3(gx + 0.17, 0.0, z0), PI / 2.0, Vector3(3.0, 1.75, 0.34), 5, rng, pal, "mixed", true, true, Color(0.66, 0.68, 0.7))
		b.box(Vector3(0.1, 0.1, 3.0), Vector3(gx, 1.8, z0), Color(0.9, 0.9, 0.88), 0.0, false)
		var side_a := 3 if gx < 0.0 else 1
		var side_b := 0 if gx < 0.0 else 3
		RoomProps2.station(st, Vector3(gx - 0.17, 0.0, z0), -PI / 2.0, 0.17, 2.6, 1.4, side_a, 0.9)
		RoomProps2.station(st, Vector3(gx + 0.17, 0.0, z0), PI / 2.0, 0.17, 2.6, 1.4, side_b, 0.9)
		RoomProps2.spot(sp, Vector3(gx - 0.17, 0.0, z0 + 0.6), -PI / 2.0, 0.17, 0.7)
		RoomProps2.spot(sp, Vector3(gx + 0.17, 0.0, z0 - 0.7), PI / 2.0, 0.17, 0.7)
	RoomProps.shelf_unit(b, Vector3(-w / 2.0 + 0.25, 0.0, z0), PI / 2.0, Vector3(3.0, 1.9, 0.4), 5, rng, pal, "packs", true, true, Color(0.66, 0.68, 0.7))
	RoomProps.shelf_unit(b, Vector3(w / 2.0 - 0.25, 0.0, -2.9), -PI / 2.0, Vector3(1.6, 1.9, 0.4), 5, rng, [Color(0.62, 0.42, 0.2), Color(0.8, 0.6, 0.3)], "bread", true, true, Color(0.55, 0.4, 0.25))
	RoomProps2.station(st, Vector3(w / 2.0 - 0.25, 0.0, -2.9), -PI / 2.0, 0.2, 1.4, 1.5, 0, 0.9)
	RoomProps2.spot(sp, Vector3(w / 2.0 - 0.25, 0.0, -2.9), -PI / 2.0, 0.2, 0.7)
	RoomProps.chest_freezer(b, Vector3(w / 2.0 - 0.6, 0.0, -1.0), -PI / 2.0, 1.4, rng, pal)
	# Gangschilder und Angebot
	for i in 3:
		_hanging_sign(root, b, Vector3([-2.3, 0.0, 1.7][i], 2.55, z0 + 1.5), h, 0.0, str(i + 1), Color(0.2, 0.3, 0.5), Color(1, 1, 1), Vector2(0.5, 0.35))
	_hanging_sign(root, b, Vector3(2.3, 2.6, 0.2), h, 0.0, "Angebot\nheute 0,99", Color(0.95, 0.8, 0.15), Color(0.7, 0.1, 0.08), Vector2(1.1, 0.7))
	# Kasse links vorn mit Band, Kassierer dahinter
	var reg := RoomProps.counter(b, Vector3(-2.4, 0.0, 1.7), 2.0, Color(0.25, 0.3, 0.35), Color(0.85, 0.85, 0.85))
	b.box(Vector3(0.6, 0.85, 1.9), Vector3(-3.68, 0.43, 2.3), Color(0.15, 0.15, 0.17), 0.0, false)
	b.box(Vector3(0.5, 0.03, 1.8), Vector3(-3.68, 0.86, 2.3), Color(0.08, 0.08, 0.09))
	b.box(Vector3(0.03, 0.1, 1.9), Vector3(-3.4, 0.9, 2.3), Color(0.7, 0.72, 0.75))
	_basket(b, Vector3(-3.68, 0.88, 2.9), 0.1, Color(0.85, 0.2, 0.15))
	for i in 3:
		RoomProps.pack(b, Vector3(-3.7 + (i % 2) * 0.1, 0.88 + 0.0, 2.2 - i * 0.2), Vector3(0.14, 0.2, 0.1), pal[i + 2])
	b.box(Vector3(0.12, 0.2, 0.12), Vector3(-3.1, 0.95, 3.3), Color(0.9, 0.78, 0.2), 0.0, false)  # Trennstab
	b.box(Vector3(0.15, 0.5, 0.15), Vector3(-1.1, 0.25, 1.7), Color(0.3, 0.3, 0.33))
	RoomKit.text(root, "Kasse 1", Vector3(-2.4, 2.1, 1.68), PI, 0.0045, Color(1, 1, 1), 48)
	RoomProps.board(b, Vector3(-2.4, 2.1, 1.7), 0.0, Vector2(0.9, 0.3), Color(0.15, 0.4, 0.2), Color(0.2, 0.2, 0.22))
	# Eingang: Körbe, Wagen, Obst und Gemüse, Getränkestapel, Pfandautomat
	for i in 4:
		_basket(b, Vector3(1.5, 0.23 * i, 3.9), 0.0, Color(0.85, 0.2, 0.15))
	_cart(b, Vector3(2.3, 0.0, 3.9), 0.2)
	_cart(b, Vector3(2.4, 0.0, 3.6), 0.2)
	var fruits := [Color(0.85, 0.15, 0.12), Color(0.95, 0.55, 0.12), Color(0.35, 0.65, 0.2), Color(0.95, 0.82, 0.2)]
	if rng.randf() < 0.5:
		fruits.reverse()
	for i in 4:
		RoomProps.produce(b, Vector3(2.0 + (i % 2) * 0.65, 0.0, 1.8 + (i >> 1) * 0.5), 0.0, fruits[i], rng, Vector3(0.6, 0.45, 0.42), i == 2)
		b.solid(Vector3(0.6, 0.45, 0.42), Vector3(2.0 + (i % 2) * 0.65, 0.225, 1.8 + (i >> 1) * 0.5))
	for lv in 3:
		for i in 3:
			var c: Color = [Color(0.3, 0.55, 0.8), Color(0.35, 0.7, 0.4), Color(0.85, 0.75, 0.3)][(i + lv) % 3]
			b.box(Vector3(0.52, 0.3, 0.36), Vector3(3.2, 0.15 + lv * 0.3, 2.8 + i * 0.4), c, 0.0, false)
			b.box(Vector3(0.54, 0.05, 0.38), Vector3(3.2, 0.3 + lv * 0.3, 2.8 + i * 0.4), c.lightened(0.5))
	b.solid(Vector3(0.55, 0.9, 1.2), Vector3(3.2, 0.45, 3.2))
	RoomProps2.station(st, Vector3(2.3, 0.0, 1.8), 0.0, 0.25, 1.2, 0.5, 1, 0.3)
	RoomProps2.spot(sp, Vector3(2.3, 0.0, 1.8), 0.0, 0.25, 0.7)
	b.box(Vector3(0.6, 1.6, 0.6), Vector3(w / 2.0 - 0.35, 0.8, 0.2), Color(0.3, 0.38, 0.35), 0.0, false)
	b.solid(Vector3(0.6, 1.6, 0.6), Vector3(w / 2.0 - 0.35, 0.8, 0.2))
	b.box(Vector3(0.02, 0.4, 0.4), Vector3(w / 2.0 - 0.67, 1.3, 0.2), Color(0.35, 0.9, 0.55), 1.4, false)
	b.box(Vector3(0.02, 0.12, 0.3), Vector3(w / 2.0 - 0.67, 0.9, 0.2), Color(0.06, 0.06, 0.07), 0.0, false)
	RoomKit.text(root, "Pfand", Vector3(w / 2.0 - 0.7, 1.62, 0.2), -PI / 2.0, 0.004, Color(0.9, 1.0, 0.9), 40)
	RoomProps.title_sign(root, b, title, Vector3(0.0, 2.65, -d / 2.0 + 0.06), accent, 3.6)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.5, 2.0), PI / 2.0)
	RoomProps.plant(b, Vector3(-3.6, 0.0, 3.9), rng)
	for ix in 3:
		for iz in 2:
			var p := Vector3(-w / 3.0 + ix * w / 3.0, h - 0.04, -d / 4.0 + iz * d / 2.0 - 0.2)
			RoomProps.ceiling_light(b, p, Color(0.95, 0.97, 1.0), 1.2)
			RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.6, 7.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-2.4, 0.0, 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
