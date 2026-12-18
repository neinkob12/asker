class_name RoomFriseur
extends RefCounted
## Friseur: zwei bis drei Stühle vor Spiegeln (auf den Stühlen sitzen Kunden), Rollwagen mit Scheren, Waschbecken, Empfangstresen,
## Regal mit Pflegeprodukten (Warenfach), Wartebank, Zeitschriften.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.0
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.85, 0.8, 0.88), Color(0.8, 0.86, 0.86), Color(0.9, 0.82, 0.78)][v]
	var chair_c: Color = [Color(0.15, 0.15, 0.17), Color(0.55, 0.15, 0.2), Color(0.2, 0.3, 0.45)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.2, 0.2, 0.22), Color(0.82, 0.82, 0.8), Color(0.12, 0.12, 0.14), 0.4],
		"wall": [13, wall_c, wall_c.darkened(0.2), wall_c.darkened(0.4), 0.3, 1.0],
		"ceil": [7, Color(0.92, 0.9, 0.9), Color.WHITE, Color(0.6, 0.58, 0.58), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -2.0
	var chairs := 3 if rng.randf() < 0.5 else 2
	# Stühle an der linken Wand vor Spiegeln, schauen nach -x
	for i in chairs:
		var z := -1.6 + i * 1.3
		RoomProps2.barber_chair(b, Vector3(-w / 2.0 + 1.0, 0.0, z), -PI / 2.0, chair_c)
		RoomProps2.mirror(b, Vector3(-w / 2.0 + 0.05, 1.5, z), PI / 2.0, 0.9, 1.1)
		b.box(Vector3(0.3, 0.04, 0.5), Vector3(-w / 2.0 + 0.22, 0.95, z), Color(0.82, 0.84, 0.86))       # Ablage mit Kamm und Flasche
		b.cyl(0.03, 0.03, 0.15, Vector3(-w / 2.0 + 0.22, 0.97, z + 0.12), Color(0.3, 0.5, 0.7), 0.0, 6)
		sp.append({"pos": Vector3(-w / 2.0 + 1.0, 0.0, z), "yaw": -PI / 2.0, "act": "chair"})
	# Waschbecken hinten links, Rollwagen
	RoomProps2.basin(b, Vector3(-w / 2.0 + 0.5, 0.0, -d / 2.0 + 0.5), PI / 2.0)
	b.box(Vector3(0.4, 0.7, 0.3), Vector3(-w / 2.0 + 2.0, 0.35, -1.0), Color(0.82, 0.84, 0.86), 0.0, false)
	for i in 3:
		b.box(Vector3(0.02, 0.01, 0.2), Vector3(-w / 2.0 + 1.93 + i * 0.07, 0.74, -1.0), Color(0.75, 0.77, 0.8), 0.0, false)
	# Empfang rechts hinten, Kasse
	var reg := RoomProps.counter(b, Vector3(1.0, 0.0, cz), 2.2, Color(0.25, 0.22, 0.26), Color(0.9, 0.88, 0.85))
	# Regal mit Pflegeprodukten (Warenfach) an der rechten Wand
	var pal := [Color(0.9, 0.5, 0.6), Color(0.4, 0.7, 0.85), Color(0.95, 0.85, 0.4), Color(0.6, 0.45, 0.8), Color(0.95, 0.95, 0.95)]
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 0.2), -PI / 2.0, Vector3(1.3, 1.8, 0.35), 5, rng, pal, "bottles", 2, true, Color(0.3, 0.25, 0.3))
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 1.9), -PI / 2.0, Vector3(1.0, 1.4, 0.35), 4, rng, pal, "bottles", 3, true, Color(0.3, 0.25, 0.3))
	# Preistafel und Wartebank
	RoomProps.menu_board(root, b, Vector3(1.0, 2.0, -d / 2.0 + 0.05), ["Haarschnitt  15", "Rasur  9", "Waschen  6"], 0.0, Vector2(1.4, 0.8), Color(0.12, 0.12, 0.14), Color(0.7, 0.6, 0.4))
	RoomProps.chair(b, Vector3(0.7, 0.0, 2.2), PI, Color(0.5, 0.35, 0.5))
	RoomProps.chair(b, Vector3(1.3, 0.0, 2.2), PI, Color(0.5, 0.35, 0.5))
	RoomProps.table(b, Vector3(1.0, 0.0, 1.5), Vector2(0.7, 0.5), Color(0.5, 0.4, 0.3))
	b.box(Vector3(0.28, 0.01, 0.2), Vector3(1.0, 0.78, 1.5), Color(0.85, 0.3, 0.4), 0.0, false)
	RoomProps.plant(b, Vector3(2.0, 0.0, -d / 2.0 + 0.5), rng, true)
	RoomProps.title_sign(root, b, title, Vector3(1.0, 2.7, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(w / 2.0 - 0.03, 2.4, -1.4), -PI / 2.0, 0.18)
	for i in 2:
		var p := Vector3(-0.8, h - 0.7, -1.0 + i * 2.2)
		RoomProps.pendant(b, p, h, Color(0.2, 0.2, 0.22), 0.18, 1.5, Color(1.0, 0.9, 0.7))
		RoomKit.lamp(root, p - Vector3(0, 0.25, 0), Rooms.WARM, 1.0, 5.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.8, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
