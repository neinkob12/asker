class_name RoomNudel
extends RefCounted
## Nudelbar: rote Streifentapete über dunkler Holzverkleidung, offene Küche mit Wok und Flamme, Abzugshaube, Papierlaternen,
## Schalen mit Stäbchen, Glückskatze, Schriftrollen mit Mustern (ohne Zeichen), Bambus.


static func _bowl(b: RoomBatch, pos: Vector3, rng: RandomNumberGenerator, full := true) -> void:
	b.cyl(0.05, 0.09, 0.08, pos, Color(0.95, 0.94, 0.9), 0.0, 8)
	b.cyl(0.092, 0.092, 0.012, pos + Vector3(0, 0.068, 0), Color(0.75, 0.15, 0.12), 0.0, 8, false)
	if full:
		b.cyl(0.085, 0.085, 0.01, pos + Vector3(0, 0.072, 0), Color(0.9, 0.78, 0.5).lerp(Color(0.8, 0.55, 0.3), rng.randf()), 0.0, 8)
		b.sphere(0.025, pos + Vector3(0.03, 0.09, 0.0), Color(0.45, 0.7, 0.3), Vector3(1, 0.6, 1), 0.0, 5, 3)


static func _sticks(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.012, 0.01, 0.22), Vector3(-0.01, 0.006, 0), Color(0.15, 0.1, 0.08), 0.0, false)
	b.box(Vector3(0.012, 0.01, 0.22), Vector3(0.012, 0.006, 0), Color(0.15, 0.1, 0.08), 0.0, false)
	b.pop()


static func _lantern(b: RoomBatch, pos: Vector3, ceil_y: float, col: Color) -> void:
	b.box(Vector3(0.008, ceil_y - pos.y - 0.25, 0.008), Vector3(pos.x, (ceil_y + pos.y + 0.25) / 2.0, pos.z), Color(0.1, 0.1, 0.1), 0.0, false)
	b.sphere(0.22, pos, col, Vector3(1.0, 1.15, 1.0), 1.5, 8, 5)
	b.cyl(0.1, 0.1, 0.04, pos + Vector3(0, 0.23, 0), Color(0.85, 0.7, 0.25), 0.0, 8)
	b.cyl(0.08, 0.08, 0.04, pos + Vector3(0, -0.28, 0), Color(0.85, 0.7, 0.25), 0.0, 8)
	b.box(Vector3(0.015, 0.14, 0.015), pos + Vector3(0, -0.4, 0), Color(0.85, 0.2, 0.15), 0.0, false)


static func _scroll(b: RoomBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.36, 1.1, 0.015), Vector3.ZERO, Color(0.93, 0.88, 0.74), 0.0, false)
	b.box(Vector3(0.42, 0.04, 0.03), Vector3(0, 0.57, 0.01), Color(0.25, 0.12, 0.08), 0.0, false)
	b.box(Vector3(0.42, 0.04, 0.03), Vector3(0, -0.57, 0.01), Color(0.25, 0.12, 0.08), 0.0, false)
	var cols := [Color(0.1, 0.1, 0.12), Color(0.72, 0.15, 0.12), Color(0.15, 0.3, 0.2)]
	b.sphere(0.07, Vector3(0, 0.3, 0.012), cols[rng.randi() % 3], Vector3(1, 1, 0.1), 0.0, 8, 3)
	for i in 3:
		b.box(Vector3(rng.randf_range(0.08, 0.2), 0.02, 0.01), Vector3(rng.randf_range(-0.05, 0.05), 0.0 - i * 0.14, 0.012), Color(0.1, 0.1, 0.12), 0.0, false)
	b.box(Vector3(0.05, 0.05, 0.01), Vector3(0.1, -0.4, 0.012), Color(0.75, 0.15, 0.12), 0.0, false)
	b.pop()


static func _cat(b: RoomBatch, pos: Vector3) -> void:
	b.sphere(0.09, pos + Vector3(0, 0.09, 0), Color(0.95, 0.94, 0.9), Vector3(1.0, 1.1, 0.9), 0.0, 8, 4)
	b.sphere(0.07, pos + Vector3(0, 0.22, 0.01), Color(0.95, 0.94, 0.9), Vector3.ONE, 0.0, 8, 4)
	b.box(Vector3(0.03, 0.04, 0.02), pos + Vector3(-0.045, 0.29, 0.0), Color(0.95, 0.94, 0.9))
	b.box(Vector3(0.03, 0.04, 0.02), pos + Vector3(0.045, 0.29, 0.0), Color(0.95, 0.94, 0.9))
	b.box(Vector3(0.025, 0.1, 0.025), pos + Vector3(0.075, 0.2, 0.03), Color(0.95, 0.94, 0.9))    # erhobene Pfote
	b.box(Vector3(0.12, 0.02, 0.03), pos + Vector3(0, 0.16, 0.06), Color(0.8, 0.15, 0.12))       # Halsband
	b.box(Vector3(0.05, 0.06, 0.015), pos + Vector3(0, 0.07, 0.085), Color(0.95, 0.8, 0.25), 0.3)  # Münze
	b.box(Vector3(0.014, 0.014, 0.01), pos + Vector3(-0.025, 0.23, 0.065), Color(0.1, 0.1, 0.1))
	b.box(Vector3(0.014, 0.014, 0.01), pos + Vector3(0.025, 0.23, 0.065), Color(0.1, 0.1, 0.1))


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.5
	var d := 7.5
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var red: Color = [Color(0.55, 0.13, 0.12), Color(0.2, 0.36, 0.3), Color(0.5, 0.3, 0.1)][v]
	var red2 := red.darkened(0.16)
	var wood: Color = [Color(0.2, 0.12, 0.08), Color(0.16, 0.12, 0.1), Color(0.24, 0.15, 0.09)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.3, 0.2, 0.14), Color(0.22, 0.15, 0.1), Color(0.08, 0.06, 0.05), 0.16],
		"wall": [12, red, red2, wood, 0.12, 1.05],
		"ceil": Color(0.14, 0.1, 0.1), "trim": wood.lightened(0.05)}, rng)
	var cz := -2.0
	var cat_x := -1.1 if rng.randf() < 0.5 else 2.4
	var bamboo_x := -2.85 if rng.randf() < 0.5 else 2.85
	var n_tables := 2 + (rng.randi() % 2)
	var reg := RoomProps.counter(b, Vector3(0.6, 0.0, cz), 4.2, Color(0.2, 0.13, 0.09), Color(0.5, 0.34, 0.2))
	# Küche hinter der Theke
	var steel := RoomProps.STEEL
	b.box(Vector3(4.6, 0.9, 0.55), Vector3(0.6, 0.45, -3.45), steel.darkened(0.08), 0.0, false)
	b.solid(Vector3(4.6, 0.9, 0.55), Vector3(0.6, 0.45, -3.45))
	b.box(Vector3(4.6, 0.04, 0.6), Vector3(0.6, 0.92, -3.43), steel)
	b.cyl(0.24, 0.12, 0.12, Vector3(-0.6, 0.96, -3.4), Color(0.1, 0.1, 0.11), 0.0, 10)                 # Wok
	b.cyl(0.2, 0.2, 0.012, Vector3(-0.6, 0.955, -3.4), Color(0.3, 0.6, 1.0), 2.4, 10)                  # blaue Flamme
	b.box(Vector3(0.035, 0.03, 0.32), Vector3(-0.6, 1.1, -3.12), Color(0.12, 0.1, 0.09))              # Griff
	b.cyl(0.13, 0.13, 0.26, Vector3(0.6, 0.96, -3.4), Color(0.93, 0.93, 0.92), 0.0, 8)                # Reiskocher
	b.sphere(0.012, Vector3(0.6, 1.14, -3.27), Color(1.0, 0.2, 0.15), Vector3.ONE, 2.5, 5, 3)
	b.cyl(0.1, 0.1, 0.16, Vector3(1.4, 0.96, -3.4), Color(0.15, 0.18, 0.15), 0.0, 8)                  # Teekessel
	b.box(Vector3(0.06, 0.02, 0.02), Vector3(1.52, 1.1, -3.4), Color(0.15, 0.18, 0.15))
	b.box(Vector3(0.14, 0.08, 0.14), Vector3(2.1, 0.96, -3.4), Color(0.8, 0.3, 0.2))                   # Gewürzdosen
	b.box(Vector3(0.12, 0.1, 0.12), Vector3(2.3, 0.96, -3.4), Color(0.3, 0.55, 0.25))
	# Abzugshaube mit Rohr und Lichtern
	b.box(Vector3(1.6, 0.3, 0.8), Vector3(-0.4, 2.35, -3.35), steel.darkened(0.1), 0.0, false)
	b.wedge(Vector3(1.6, 0.25, 0.8), Vector3(-0.4, 2.12, -3.35), steel.darkened(0.2))
	b.box(Vector3(0.35, 0.8, 0.35), Vector3(-0.4, 2.8, -3.5), steel.darkened(0.15), 0.0, false)
	for i in 3:
		b.box(Vector3(0.1, 0.02, 0.1), Vector3(-0.9 + i * 0.5, 2.0, -3.35), Color(1.0, 0.8, 0.5), 1.8, false)
	RoomKit.lamp(root, Vector3(-0.4, 1.7, -3.1), Color(1.0, 0.65, 0.35), 0.9, 3.0)
	# Schalen im Wandregal
	RoomProps.shelf_unit(b, Vector3(1.9, 1.55, -3.62), 0.0, Vector3(1.8, 0.5, 0.25), 2, rng, [Color(0.95, 0.94, 0.9)], "packs", false, false)
	for i in 4:
		for j in 3:
			b.cyl(0.07, 0.07, 0.01, Vector3(1.2 + i * 0.4, 1.57 + j * 0.0, -3.62), Color(0.95, 0.94, 0.9), 0.0, 6, false)
	for i in 3:
		for j in 4:
			_bowl(b, Vector3(1.3 + i * 0.5, 1.66 + 0.0, -3.62 + (j % 2) * 0.0), rng, false)
			break
	# Theke: Glasaufsatz (Rahmen), Stäbchenhalter, Teekanne, Glückskatze, Speisekarte
	b.box(Vector3(0.03, 0.4, 0.03), Vector3(-1.45, 1.27, cz + 0.2), Color(0.15, 0.1, 0.08), 0.0, false)
	b.box(Vector3(0.03, 0.4, 0.03), Vector3(2.65, 1.27, cz + 0.2), Color(0.15, 0.1, 0.08), 0.0, false)
	b.box(Vector3(4.1, 0.03, 0.04), Vector3(0.6, 1.47, cz + 0.2), Color(0.7, 0.85, 0.92), 0.4, false)
	b.cyl(0.04, 0.04, 0.12, Vector3(-0.9, 1.07, cz + 0.1), Color(0.8, 0.2, 0.15), 0.0, 7)
	for i in 6:
		b.box(Vector3(0.008, 0.12, 0.008), Vector3(-0.92 + i * 0.012, 1.2, cz + 0.1), Color(0.15, 0.1, 0.08), 0.0, false)
	b.cyl(0.07, 0.06, 0.1, Vector3(-0.3, 1.07, cz + 0.12), Color(0.2, 0.25, 0.3), 0.0, 8)
	b.box(Vector3(0.1, 0.03, 0.03), Vector3(-0.2, 1.14, cz + 0.12), Color(0.2, 0.25, 0.3))
	_cat(b, Vector3(cat_x, 1.07, cz + 0.1))
	# Hocker an der Theke, Tische mit Schalen
	for i in 3:
		RoomProps.stool(b, Vector3(1.1 + i * 0.8, 0.0, cz + 0.9), Color(0.16, 0.1, 0.08))
		_bowl(b, Vector3(1.1 + i * 0.8, 1.075, cz + 0.12), rng)
	var tables := [Vector2(-2.1, 1.6), Vector2(2.2, 1.6), Vector2(-2.1, -0.3)]
	for t in tables.slice(0, n_tables):
		RoomProps.table_set(b, Vector3(t.x, 0.0, t.y), Vector2(1.2, 0.8), Color(0.45, 0.3, 0.18), Color(0.16, 0.1, 0.08))
		_bowl(b, Vector3(t.x - 0.25, 0.77, t.y + 0.05), rng)
		_bowl(b, Vector3(t.x + 0.25, 0.77, t.y - 0.05), rng, rng.randf() < 0.6)
		_sticks(b, Vector3(t.x - 0.25, 0.77, t.y + 0.28), 0.05)
		_sticks(b, Vector3(t.x + 0.25, 0.77, t.y + 0.3), -0.1)
		b.cyl(0.03, 0.03, 0.12, Vector3(t.x + 0.03, 0.77, t.y), Color(0.2, 0.2, 0.2), 0.0, 6)      # Sojasoße
	# Laternen, Schriftrollen, Fächer, Bambus
	for i in 5:
		_lantern(b, Vector3(-2.4 + i * 1.2, h - 0.6 - (i % 2) * 0.15, 0.0 + (i % 2) * 1.8), h, Color(0.9, 0.2, 0.14))
	RoomKit.lamp(root, Vector3(-1.2, h - 0.8, 0.9), Color(1.0, 0.45, 0.3), 1.2, 4.5)
	RoomKit.lamp(root, Vector3(1.2, h - 0.8, 0.9), Color(1.0, 0.45, 0.3), 1.2, 4.5)
	for i in 3:
		_scroll(b, Vector3(-w / 2.0 + 0.03, 1.75, -2.2 + i * 1.5), PI / 2.0, rng)
	for i in 2:
		_scroll(b, Vector3(w / 2.0 - 0.03, 1.75, -1.6 + i * 2.2), -PI / 2.0, rng)
	for i in 2:
		b.push(Vector3(-w / 2.0 + 0.04, 2.45, -1.4 + i * 2.8), PI / 2.0, PI / 2.0)
		b.cyl(0.28, 0.28, 0.02, Vector3.ZERO, Color(0.85, 0.7, 0.25), 0.0, 10)
		b.cyl(0.2, 0.2, 0.02, Vector3(0, 0.01, 0), Color(0.75, 0.15, 0.12), 0.0, 10)
		b.cyl(0.08, 0.08, 0.02, Vector3(0, 0.02, 0), Color(0.95, 0.9, 0.7), 0.0, 8)
		b.pop()
	for i in 5:
		b.cyl(0.018, 0.018, 1.5 + i * 0.12, Vector3(bamboo_x + i * 0.07, 0.25, -3.2 + (i % 2) * 0.08), Color(0.35, 0.55, 0.25), 0.0, 5, false)
		b.box(Vector3(0.04, 0.012, 0.04), Vector3(bamboo_x + i * 0.07, 0.8 + i * 0.1, -3.2 + (i % 2) * 0.08), Color(0.25, 0.4, 0.18))
		b.sphere(0.09, Vector3(bamboo_x + i * 0.07, 1.8 + i * 0.1, -3.2), Color(0.3, 0.55, 0.25), Vector3(0.6, 1.3, 0.6), 0.0, 5, 3)
	b.cyl(0.18, 0.14, 0.25, Vector3(bamboo_x, 0.0, -3.2), Color(0.18, 0.18, 0.2), 0.0, 8)
	# Schilder
	RoomProps.title_sign(root, b, title, Vector3(2.0, 2.6, -d / 2.0 + 0.05), accent, 2.6)
	RoomProps.menu_board(root, b, Vector3(-2.05, 1.9, -d / 2.0 + 0.05), ["Nudelsuppe  9,00", "Gebr. Nudeln  10,00", "Frühlingsrollen  4,50", "Grüner Tee  3,00"], 0.0, Vector2(2.3, 0.9), Color(0.08, 0.06, 0.06), Color(0.55, 0.2, 0.12))
	RoomProps.picture(b, Vector3(w / 2.0 - 0.04, 2.2, 1.0), -PI / 2.0, Vector2(0.8, 0.55), rng)
	for ix in 2:
		for iz in 2:
			var p := Vector3(-w / 4.0 + ix * w / 2.0, h - 0.04, -d / 4.0 + iz * d / 2.0)
			RoomProps.ceiling_light(b, p, Color(1.0, 0.8, 0.6), 0.6)
			RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Color(1.0, 0.7, 0.5), 1.0, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(1.4, 0.0, cz - 0.95), "clerk_yaw": PI}
