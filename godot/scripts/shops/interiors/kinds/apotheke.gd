class_name RoomApotheke
extends RefCounted
## Apotheke: Schubladenschrank hinter der Theke, grünes Kreuz, Freiwahl-Regale mit Packungen (Warenfächer), Aufsteller mit
## Traubenzucker, Wartestühle, Waage, Plakat. Hell und sauber, kühles Licht.


static func _drawers(b: RoomBatch, pos: Vector3, width: float, rows: int, col: Color) -> void:
	b.box(Vector3(width, 2.1, 0.5), pos + Vector3(0, 1.05, 0), col, 0.0, false)
	b.solid(Vector3(width, 2.1, 0.5), pos + Vector3(0, 1.05, 0))
	var cols := int(width / 0.3)
	for r in rows:
		for c in cols:
			var x := -width / 2.0 + 0.15 + c * (width - 0.3) / float(maxi(cols - 1, 1))
			b.box(Vector3(0.24, 0.13, 0.02), pos + Vector3(x, 0.2 + r * 0.17, 0.26), col.lightened(0.18))
			b.box(Vector3(0.06, 0.015, 0.02), pos + Vector3(x, 0.2 + r * 0.17 + 0.03, 0.28), Color(0.8, 0.8, 0.83))
			b.box(Vector3(0.1, 0.03, 0.005), pos + Vector3(x, 0.2 + r * 0.17 - 0.02, 0.272), Color(0.95, 0.95, 0.9))


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 4.8
	var d := 5.4
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.92, 0.95, 0.93), Color(0.9, 0.93, 0.96), Color(0.96, 0.94, 0.9)][v]
	var tile: Color = [Color(0.78, 0.9, 0.82), Color(0.78, 0.86, 0.94), Color(0.9, 0.86, 0.78)][v]
	var wood: Color = [Color(0.88, 0.9, 0.9), Color(0.7, 0.55, 0.38), Color(0.82, 0.84, 0.86)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.9, 0.91, 0.9), Color(0.78, 0.82, 0.8), Color(0.55, 0.58, 0.56), 0.4],
		"wall": [10, wall_c, tile, Color(0.6, 0.65, 0.62), 0.15, 1.0],
		"ceil": [7, Color(0.96, 0.97, 0.98), Color.WHITE, Color(0.7, 0.72, 0.74), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -1.0
	var side := -1.0 if rng.randf() < 0.5 else 1.0        # Freiwahl-Regale links (-1) oder rechts (+1), Wartestühle gegenüber
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 3.0, wood, Color(0.92, 0.93, 0.94))
	_drawers(b, Vector3(0.0, 0.0, -d / 2.0 + 0.3), 3.8, 8, Color(0.78, 0.82, 0.8).lerp(wood, 0.3))
	RoomProps2.cross_sign(b, Vector3(0.0, 2.6, -d / 2.0 + 0.05), 0.0, 0.55)
	# Freiwahl: zwei Regale an der Seitenwand, ein Aufsteller vorn
	var pal := [Color(0.95, 0.95, 0.95), Color(0.3, 0.7, 0.45), Color(0.3, 0.55, 0.85), Color(0.95, 0.75, 0.25), Color(0.85, 0.3, 0.35)]
	for i in 2:
		RoomProps2.shelf(b, st, sp, Vector3(side * (w / 2.0 - 0.3), 0.0, -0.6 + i * 1.5), -side * PI / 2.0, Vector3(1.2, 1.9, 0.4), 5, rng, pal, "packs", i, true, Color(0.8, 0.82, 0.84))
	RoomProps2.shelf(b, st, sp, Vector3(-side * (w / 2.0 - 0.3), 0.0, 0.3), side * PI / 2.0, Vector3(1.0, 1.4, 0.35), 4, rng, pal, "packs", 3, true, Color(0.8, 0.82, 0.84))
	# Aufsteller mit Traubenzucker und Bonbons auf der Theke (Fach, kleine Kästchen)
	b.box(Vector3(0.4, 0.04, 0.3), Vector3(-0.9, 1.1, cz + 0.2), Color(0.95, 0.5, 0.2))
	for i in 4:
		b.box(Vector3(0.07, 0.06, 0.06), Vector3(-1.02 + i * 0.08, 1.15, cz + 0.2), pal[i % pal.size()])
	st.append({"pos": Vector3(-0.9, 1.2, cz + 0.36), "yaw": 0.0, "size": Vector2(0.5, 0.3), "ware": 4})
	# Wartestühle und Waage, Plakat
	RoomProps.chair(b, Vector3(-side * 1.3, 0.0, 2.0), side * PI / 2.0, Color(0.35, 0.55, 0.5))
	RoomProps.chair(b, Vector3(-side * 1.3, 0.0, 1.35), side * PI / 2.0, Color(0.35, 0.55, 0.5))
	b.box(Vector3(0.4, 0.06, 0.4), Vector3(side * 1.9, 0.03, 2.2), Color(0.8, 0.82, 0.85), 0.0, false)
	b.box(Vector3(0.08, 1.0, 0.08), Vector3(side * 1.9, 0.5, 2.38), Color(0.8, 0.82, 0.85), 0.0, false)
	RoomProps.picture(b, Vector3(-side * (w / 2.0 - 0.04), 1.7, 0.6), side * PI / 2.0, Vector2(0.8, 1.0), rng)
	RoomProps.plant(b, Vector3(-side * 1.9, 0.0, 2.3), rng)
	RoomProps.title_sign(root, b, title, Vector3(0.0, 2.2, -d / 2.0 + 0.4), accent, 2.4)
	RoomProps.clock(b, Vector3(-side * (w / 2.0 - 0.03), 2.4, -1.0), side * PI / 2.0, 0.18)
	var p := Vector3(0.0, h - 0.04, 0.0)
	RoomProps.ceiling_light(b, p, Color(0.95, 1.0, 0.98), 1.2)
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.4, 7.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
