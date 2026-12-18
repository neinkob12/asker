class_name RoomOptiker
extends RefCounted
## Optiker: Brillenwand mit beleuchteten Fächern, Spiegeltische zum Anprobieren, Sehtesttafel, Beratungstresen, Pflegeregal.
## Warenfächer: Sonnenbrillen (Wand), Putztücher, Lesebrillen (Spinner).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 4.6
	var d := 5.2
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.92, 0.93, 0.95), Color(0.88, 0.9, 0.86), Color(0.94, 0.9, 0.88)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.62, 0.62, 0.64), Color(0.5, 0.5, 0.53), Color(0.3, 0.3, 0.32), 0.4],
		"wall": [13, wall_c, wall_c.darkened(0.08), Color(0.3, 0.45, 0.55), 0.3, 1.1],
		"ceil": [7, Color(0.95, 0.95, 0.97), Color.WHITE, Color(0.65, 0.65, 0.68), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -1.2
	var pal := [Color(0.15, 0.15, 0.17), Color(0.5, 0.3, 0.15), Color(0.8, 0.7, 0.3), Color(0.3, 0.3, 0.5), Color(0.6, 0.15, 0.2)]
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 2.4, Color(0.8, 0.82, 0.85), Color(0.2, 0.22, 0.26))
	# Brillenwand hinter der Theke: Regalfelder mit Licht, in jedem eine Brille (zwei Gläser, Bügel)
	b.box(Vector3(3.6, 2.0, 0.1), Vector3(0.0, 1.5, -d / 2.0 + 0.1), Color(0.2, 0.22, 0.26), 0.0, false)
	b.solid(Vector3(3.6, 2.0, 0.2), Vector3(0.0, 1.5, -d / 2.0 + 0.1))
	for r in 4:
		for c in 6:
			var x := -1.55 + c * 0.62
			var y := 0.8 + r * 0.45
			b.box(Vector3(0.55, 0.38, 0.03), Vector3(x, y, -d / 2.0 + 0.17), Color(0.9, 0.93, 0.96), 0.5, false)
			var fc: Color = pal[(r + c) % pal.size()]
			b.box(Vector3(0.12, 0.08, 0.015), Vector3(x - 0.1, y, -d / 2.0 + 0.2), fc, 0.0, false)
			b.box(Vector3(0.12, 0.08, 0.015), Vector3(x + 0.1, y, -d / 2.0 + 0.2), fc, 0.0, false)
			b.box(Vector3(0.1, 0.012, 0.015), Vector3(x, y + 0.02, -d / 2.0 + 0.2), fc, 0.0, false)
	# Seitenwand: Sonnenbrillen-Fächer (Warenfach 0), Anprobe-Spiegel
	RoomProps2.wall_board(b, st, sp, Vector3(-w / 2.0 + 0.1, 0.0, 0.2), PI / 2.0, Vector2(1.6, 1.8), rng, pal, 0, 4, 4)
	RoomProps2.mirror(b, Vector3(-w / 2.0 + 0.09, 1.55, 0.2 + 0.0), PI / 2.0, 0.5, 0.35)
	b.push(Vector3(-w / 2.0 + 0.8, 0.0, 1.9), 0.0)
	b.box(Vector3(0.9, 0.9, 0.5), Vector3(0, 0.45, 0), Color(0.82, 0.84, 0.88), 0.0, false)
	b.solid(Vector3(0.9, 0.9, 0.5), Vector3(0, 0.45, 0))
	b.pop()
	RoomProps2.mirror(b, Vector3(-w / 2.0 + 0.8, 1.35, 1.7), 0.0, 0.6, 0.8)
	# Pflegeregal rechts (Fach Putztuch) und Spinner mit Lesebrillen (Fach 2)
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 0.3), -PI / 2.0, Vector3(1.4, 1.5, 0.3), 4, rng, pal, "packs", 1, true, Color(0.75, 0.78, 0.82))
	RoomProps2.spinner(b, st, sp, Vector3(1.5, 0.0, 1.9), rng, pal, 2)
	# Sehtesttafel
	RoomProps.board(b, Vector3(w / 2.0 - 0.04, 1.8, -1.6), -PI / 2.0, Vector2(0.5, 0.8), Color(0.96, 0.96, 0.94), Color(0.3, 0.3, 0.32))
	RoomKit.text(root, "E\nF P\nT O Z", Vector3(w / 2.0 - 0.08, 1.8, -1.6), -PI / 2.0, 0.005, Color(0.1, 0.1, 0.1), 40)
	RoomProps.title_sign(root, b, title, Vector3(0.0, 2.75, -d / 2.0 + 0.05), accent, 2.2)
	var p := Vector3(0.0, h - 0.04, 0.4)
	RoomProps.ceiling_light(b, p, Color(0.95, 1.0, 1.0), 1.2)
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.3, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
