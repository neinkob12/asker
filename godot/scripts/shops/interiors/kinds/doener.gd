class_name RoomDoener
extends RefCounted
## Döner-Imbiss: Drehspieß hinter der Theke, Salat- und Soßen-Auslage, Fladenbrot, Getränkekühlschrank, Menütafel mit Bildern,
## Stehtische, Sitzecke am Fenster. Warenfächer: Kühlschrank (Ayran), Chips-Ständer.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 4.6
	var d := 5.4
	var h := 2.9
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var tile: Color = [Color(0.9, 0.82, 0.62), Color(0.35, 0.55, 0.6), Color(0.85, 0.45, 0.3)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.5, 0.35, 0.28), Color(0.62, 0.45, 0.35), Color(0.3, 0.2, 0.15), 0.3],
		"wall": [10, Color(0.92, 0.88, 0.8), tile, Color(0.55, 0.5, 0.42), 0.15, 1.1],
		"ceil": [7, Color(0.92, 0.9, 0.84), Color.WHITE, Color(0.6, 0.55, 0.5), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -0.9
	var pal := RoomProps.PRODUCTS
	var reg := RoomProps.counter(b, Vector3(0.2, 0.0, cz), 3.0, Color(0.55, 0.3, 0.2), Color(0.82, 0.78, 0.72))
	# Spieß und Grill hinter der Theke, Salatauslage (Wannen) obenauf
	RoomProps2.doner_spit(b, Vector3(-0.9, 0.9, cz - 0.85))
	for i in 5:
		var c: Color = [Color(0.55, 0.8, 0.35), Color(0.9, 0.3, 0.25), Color(0.95, 0.9, 0.7), Color(0.6, 0.35, 0.6), Color(0.9, 0.6, 0.2)][i]
		b.box(Vector3(0.2, 0.08, 0.3), Vector3(0.25 + i * 0.22, 1.1, cz + 0.05), Color(0.78, 0.8, 0.83), 0.0, false)
		b.box(Vector3(0.17, 0.02, 0.26), Vector3(0.25 + i * 0.22, 1.15, cz + 0.05), c, 0.0, false)
	b.box(Vector3(1.4, 0.03, 0.4), Vector3(0.7, 1.3, cz + 0.05), Color(0.8, 0.9, 0.95), 0.3, false)    # Sneeze-Guard
	# Kühlschrank links (Fach Ayran/Getränke), Chips-Ständer
	RoomProps.fridge(b, Vector3(-w / 2.0 + 0.4, 0.0, 1.0), PI / 2.0, 0.9, 1.9, rng, pal, Color(0.85, 0.87, 0.9), 4)
	RoomProps2.station(st, Vector3(-w / 2.0 + 0.4, 0.0, 1.0), PI / 2.0, 0.32, 0.9, 1.4, 3, 1.0)
	RoomProps2.spot(sp, Vector3(-w / 2.0 + 0.4, 0.0, 1.0), PI / 2.0, 0.32, 0.8)
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 1.9), -PI / 2.0, Vector3(1.0, 1.4, 0.3), 4, rng, pal, "packs", 2, true)
	# Menütafel mit Bildern
	RoomProps.menu_board(root, b, Vector3(0.2, 2.2, -d / 2.0 + 0.05), ["Döner  6,00", "Dürüm  7,00", "Pommes  3,50", "Ayran  2,00"], 0.0, Vector2(2.2, 0.9), Color(0.14, 0.1, 0.08), Color(0.8, 0.6, 0.2), Color(1.0, 0.9, 0.6))
	# Stehtische mit Hockern
	for i in 2:
		var tp := Vector3(-1.0, 0.0, 0.6 + i * 1.4)
		RoomProps.table(b, tp, Vector2(0.6, 0.6), Color(0.65, 0.55, 0.4), true, true)
		RoomProps.stool(b, tp + Vector3(0.0, 0, 0.5), Color(0.7, 0.2, 0.15))
		sp.append({"pos": tp + Vector3(0.5, 0, 0), "yaw": -PI / 2.0, "act": "browse"})
	RoomProps.title_sign(root, b, title, Vector3(0.2, 2.7, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(w / 2.0 - 0.03, 2.4, 2.2), -PI / 2.0, 0.17)
	var p := Vector3(0.0, h - 0.04, 0.3)
	RoomProps.ceiling_light(b, p, Color(1.0, 0.95, 0.85))
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.WARM, 1.3, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.2, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}
