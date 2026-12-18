class_name RoomBlumen
extends RefCounted
## Blumenladen: Eimer mit Schnittblumen auf Stufenregalen, Topfpflanzen, Bindetisch mit Band und Schere, Kühlzelle mit Sträußen,
## Kreidetafel, viel Grün. Warenfächer: Rosen, Sträuße, Topfpflanzen.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 4.2
	var d := 4.8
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
	var cz := -1.5
	var cols := [Color(0.9, 0.2, 0.3), Color(0.95, 0.85, 0.3), Color(0.95, 0.6, 0.75), Color(0.95, 0.95, 0.95), Color(0.65, 0.4, 0.85), Color(0.95, 0.55, 0.25)]
	var reg := RoomProps.counter(b, Vector3(0.3, 0.0, cz), 2.0, Color(0.35, 0.3, 0.22), Color(0.82, 0.76, 0.66))
	# Auf der Theke: Band, Schere, Papierrolle, Vase
	b.cyl(0.08, 0.08, 0.07, Vector3(-0.2, 1.07, cz + 0.1), Color(0.9, 0.3, 0.4), 0.0, 8)
	b.cyl(0.05, 0.05, 0.3, Vector3(-0.5, 1.07, cz - 0.1), Color(0.85, 0.8, 0.7), 0.0, 8)
	# Stufenregale links und rechts: je zwei Reihen Eimer (Fach Rosen / Sträuße)
	for side in [-1.0, 1.0]:
		var x: float = side * (w / 2.0 - 0.45)
		b.box(Vector3(0.7, 0.35, 2.2), Vector3(x, 0.175, 0.2), Color(0.5, 0.36, 0.22), 0.0, false)
		b.box(Vector3(0.5, 0.35, 2.2), Vector3(x - side * 0.08, 0.52, 0.2), Color(0.55, 0.4, 0.25), 0.0, false)
		b.solid(Vector3(0.7, 0.9, 2.2), Vector3(x, 0.45, 0.2))
		for i in 5:
			RoomProps2.flower_bucket(b, Vector3(x + side * 0.1, 0.0 + 0.35, -0.7 + i * 0.45), cols[(i + (0 if side < 0.0 else 2)) % cols.size()], rng)
			RoomProps2.flower_bucket(b, Vector3(x - side * 0.1, 0.7, -0.7 + i * 0.45), cols[(i + 3) % cols.size()], rng)
		RoomProps2.station(st, Vector3(x, 0.0, 0.2), -side * PI / 2.0, 0.35, 2.0, 0.8, 0 if side < 0.0 else 1, 0.9)
		RoomProps2.spot(sp, Vector3(x, 0.0, 0.2), -side * PI / 2.0, 0.35, 0.7)
	# Topfpflanzen auf einem Tisch an der Rückwand (Fach 2) und in der Ecke
	RoomProps2.display_table(b, st, sp, Vector3(-1.2, 0.0, -d / 2.0 + 0.5), 0.0, Vector2(1.2, 0.6), Color(0.55, 0.45, 0.32), [Color(0.3, 0.55, 0.3), Color(0.55, 0.3, 0.2)], 2, rng, 0.2)
	for i in 3:
		RoomProps.plant(b, Vector3(-1.5 + i * 0.4, 0.92, -d / 2.0 + 0.5), rng)
	RoomProps.plant(b, Vector3(w / 2.0 - 0.4, 0.0, -d / 2.0 + 0.4), rng, true)
	RoomProps.board(b, Vector3(0.3, 2.0, -d / 2.0 + 0.04), 0.0, Vector2(1.8, 0.8), Color(0.1, 0.13, 0.12), Color(0.55, 0.42, 0.28))
	RoomKit.text(root, "Rose  3\nStrauß  12", Vector3(0.3, 2.0, -d / 2.0 + 0.08), 0.0, 0.0045, Color(0.95, 0.9, 0.9), 44)
	RoomProps.title_sign(root, b, title, Vector3(0.3, 2.6, -d / 2.0 + 0.05), accent, 2.2)
	var p := Vector3(0.0, h - 0.04, 0.3)
	RoomProps.ceiling_light(b, p, Color(1.0, 0.96, 0.9), 0.8)
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.WARM, 1.2, 6.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.1, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
