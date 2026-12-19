class_name RoomElektro
extends RefCounted
## Handyladen und Elektro: Wand mit Handyhüllen und Kabeln, Vitrine mit Geräten, Tische mit Vorführgeräten, Beratungstheke,
## Kopfhörer-Wand, Leuchtstoffröhren, Plakat. Warenfächer: Kabelwand, Kopfhörer, Tisch.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.0
	var d := 5.4
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.88, 0.9, 0.92), Color(0.2, 0.22, 0.28), Color(0.9, 0.86, 0.8)][v]
	var acc: Color = [Color(0.2, 0.55, 0.7), Color(0.9, 0.5, 0.2), Color(0.35, 0.65, 0.4)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.5, 0.5, 0.52), Color(0.7, 0.7, 0.72), Color(0.3, 0.3, 0.33), 0.5],
		"wall": [13, wall_c, wall_c.darkened(0.12), acc, 0.3, 1.1],
		"ceil": [7, Color(0.92, 0.92, 0.92), Color.WHITE, Color(0.55, 0.55, 0.58), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -1.4
	var reg := RoomProps.counter(b, Vector3(0.6, 0.0, cz), 2.6, Color(0.18, 0.2, 0.25), Color(0.85, 0.86, 0.88))
	var pal := [Color(0.2, 0.55, 0.85), Color(0.9, 0.35, 0.3), Color(0.25, 0.8, 0.5), Color(0.95, 0.8, 0.25), Color(0.7, 0.4, 0.85), Color(0.15, 0.15, 0.17)]
	# Rückwand: Gerätewand hinter der Theke, links Kabelwand, rechts Kopfhörer
	RoomProps2.wall_board(b, st, sp, Vector3(0.6, 0.0, -d / 2.0 + 0.12), 0.0, Vector2(3.0, 2.0), rng, pal, 99, 10, 5)
	st.pop_back()      # die Gerätewand hinter der Theke ist nur Auslage
	sp.pop_back()
	RoomProps2.wall_board(b, st, sp, Vector3(-w / 2.0 + 0.1, 0.0, -0.4), PI / 2.0, Vector2(2.0, 1.7), rng, pal, 0, 8, 6)
	RoomProps2.wall_board(b, st, sp, Vector3(-w / 2.0 + 0.1, 0.0, 1.8), PI / 2.0, Vector2(1.6, 1.7), rng, pal, 1, 6, 5)
	# Vorführtische mit Geräten (Warenfach 2), Powerbanks (3)
	RoomProps2.display_table(b, st, sp, Vector3(w / 2.0 - 0.6, 0.0, 2.0), -PI / 2.0, Vector2(1.2, 0.7), Color(0.85, 0.86, 0.88), pal, 2, rng, 0.05)
	RoomProps2.display_table(b, st, sp, Vector3(w / 2.0 - 0.6, 0.0, -2.0), -PI / 2.0, Vector2(1.0, 0.7), Color(0.85, 0.86, 0.88), pal, 3, rng, 0.05)
	for i in 3:
		b.box(Vector3(0.22, 0.01, 0.3), Vector3(0.1 + i * 0.35, 1.075, cz + 0.05), Color(0.1, 0.1, 0.12), 0.0, false)
		b.box(Vector3(0.2, 0.005, 0.28), Vector3(0.1 + i * 0.35, 1.082, cz + 0.05), Color(0.35, 0.7, 0.95), 1.0, false)
	RoomProps.title_sign(root, b, title, Vector3(0.6, 2.75, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.5, -2.0), PI / 2.0, 0.17)
	for i in 2:
		var p := Vector3(-0.9 + i * 2.2, h - 0.04, 0.2)
		RoomProps.ceiling_light(b, p, Color(0.9, 0.95, 1.0), 1.2)
		RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.1, 6.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
