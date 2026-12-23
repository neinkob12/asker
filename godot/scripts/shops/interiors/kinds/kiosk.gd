class_name RoomKiosk
extends RefCounted
## Kiosk (Büdchen von innen): Zeitschriftenwand, Getränkekühlschrank, Süßwarengläser, Regal mit Waren, Eistruhe,
## Lottoständer ohne Marke, Postkartenständer, Chipstüten am Streifen.


static func _magazines(b: RoomBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(1.3, 1.9, 0.12), Vector3(0, 0.95, 0), Color(0.3, 0.22, 0.16), 0.0, false)
	b.solid(Vector3(1.3, 1.9, 0.12), Vector3(0, 0.95, 0))
	for r in 4:
		var y := 0.5 + r * 0.38
		b.box(Vector3(1.26, 0.025, 0.14), Vector3(0, y - 0.18, 0.07), Color(0.35, 0.28, 0.2))
		for i in 6:
			var c := Color(rng.randf_range(0.2, 0.95), rng.randf_range(0.2, 0.9), rng.randf_range(0.2, 0.9))
			var x := -0.55 + i * 0.22
			b.push(Vector3(x, y, 0.07), 0.0)
			b.box(Vector3(0.18, 0.3, 0.01), Vector3(0, 0, 0), c, 0.0, false)
			b.box(Vector3(0.14, 0.07, 0.012), Vector3(0, 0.08, 0.002), Color(0.97, 0.95, 0.9), 0.0, false)
			b.box(Vector3(0.1, 0.1, 0.012), Vector3(0, -0.06, 0.002), c.lerp(Color(0.1, 0.1, 0.1), 0.4), 0.0, false)
			b.pop()
	b.pop()


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(3.8)
	var d := 4.0
	var h := 2.8
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.82, 0.78, 0.64), Color(0.7, 0.8, 0.76), Color(0.88, 0.74, 0.62)][v]
	var wain: Color = [Color(0.32, 0.4, 0.36), Color(0.25, 0.35, 0.45), Color(0.45, 0.25, 0.2)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.42, 0.4, 0.36), Color(0.62, 0.6, 0.55), Color(0.28, 0.27, 0.25), 0.5],
		"wall": [13, wall_c, wain, wall_c.darkened(0.35), 0.3, 0.9],
		"ceil": [7, Color(0.9, 0.9, 0.86), Color.WHITE, Color(0.6, 0.6, 0.58), 0.6]}, rng)
	var cz := -0.5
	var swap := rng.randf() < 0.5        # Lottoständer und Postkartenständer tauschen den Platz
	var lx := 1.4
	var lz := 0.95 if not swap else 0.2
	var pz := 0.2 if not swap else 0.95
	var reg := RoomProps.counter(b, Vector3(-0.2, 0.0, cz), 2.4, Color(0.2, 0.34, 0.3), Color(0.8, 0.75, 0.6))
	var pal := RoomProps.PRODUCTS
	# Warenwand hinter der Theke
	RoomProps.shelf_unit(b, Vector3(-0.2, 0.0, -d / 2.0 + 0.2), 0.0, Vector3(3.0, 2.2, 0.35), 5, rng, pal, "mixed", true, false)
	b.solid(Vector3(3.0, 2.2, 0.35), Vector3(-0.2, 1.1, -d / 2.0 + 0.2))
	# Getränkekühlschrank rechts hinten, Eistruhe links vorn
	RoomProps.fridge(b, Vector3(w / 2.0 - 0.4, 0.0, -1.2), -PI / 2.0, 0.8, 1.9, rng, pal, Color(0.85, 0.87, 0.9), 4)
	var st: Array = []                       # Warenfach am Kühlschrank (Auftrag 55): Kölsch 0, Mate 1
	var sp: Array = []
	RoomProps2.station(st, Vector3(w / 2.0 - 0.4, 0.0, -1.2), -PI / 2.0, 0.32, 0.8, 1.4, 1, 1.0)
	RoomProps2.spot(sp, Vector3(w / 2.0 - 0.4, 0.0, -1.2), -PI / 2.0, 0.32, 0.7)
	if not RoomKit.plan.is_empty():
		# im echten Haus liegt die Tür links: die Eistruhe steht rechts, die Ständer am Fenster
		lx = 0.95
		lz = 1.55
		pz = 1.5
	var px := 1.45 if RoomKit.plan.is_empty() else 0.3
	RoomProps.chest_freezer(b, Vector3(-w / 2.0 + 0.5, 0.0, 0.75) if RoomKit.plan.is_empty() else Vector3(w / 2.0 - 0.5, 0.0, 0.95), PI / 2.0 if RoomKit.plan.is_empty() else -PI / 2.0, 1.2, rng, [Color(0.9, 0.4, 0.5), Color(0.95, 0.85, 0.4), Color(0.45, 0.7, 0.9), Color(0.6, 0.4, 0.25)])
	# Zeitschriftenwand links hinten
	_magazines(b, Vector3(-w / 2.0 + 0.08, 0.0, -0.9), PI / 2.0, rng)
	# Chipstüten am Streifen neben der Kühlung
	for i in 4:
		for j in 2:
			var c: Color = pal[(i * 2 + j) % pal.size()]
			b.box(Vector3(0.02, 0.28, 0.2), Vector3(w / 2.0 - 0.04, 1.0 + j * 0.34, 0.45 + i * 0.24), c, 0.0, false)
	b.box(Vector3(0.02, 0.04, 1.0), Vector3(w / 2.0 - 0.03, 0.82, 0.9), Color(0.25, 0.25, 0.27), 0.0, false)
	# Auf der Theke: Süßwarengläser, Zeitungsstapel, Kaugummibox, Radio
	for i in 3:
		RoomProps.jar(b, Vector3(0.6 + i * 0.17, 1.07, cz - 0.15), 0.07, 0.2, [Color(0.9, 0.3, 0.4), Color(0.95, 0.8, 0.25), Color(0.4, 0.75, 0.4)][i])
	for i in 4:
		b.box(Vector3(0.3, 0.012, 0.22), Vector3(-1.05, 1.08 + i * 0.012, cz + 0.1), Color(0.88, 0.86, 0.8) if i % 2 == 0 else Color(0.8, 0.8, 0.78))
	b.box(Vector3(0.3, 0.012, 0.22), Vector3(-1.05, 1.13, cz + 0.1), Color(0.8, 0.2, 0.2))
	b.box(Vector3(0.22, 0.14, 0.12), Vector3(-0.5, 1.14, cz + 0.2), Color(0.25, 0.5, 0.75))         # Kaugummibox
	for i in 5:
		b.box(Vector3(0.03, 0.01, 0.05), Vector3(-0.58 + i * 0.04, 1.215, cz + 0.2), pal[i % pal.size()])
	b.box(Vector3(0.3, 0.16, 0.12), Vector3(0.1, 1.15, cz - 0.2), Color(0.15, 0.15, 0.17))            # Radio
	b.sphere(0.04, Vector3(0.0, 1.15, cz - 0.13), Color(0.5, 0.5, 0.52), Vector3(1, 1, 0.3), 0.0, 6, 3)
	b.sphere(0.04, Vector3(0.2, 1.15, cz - 0.13), Color(0.5, 0.5, 0.52), Vector3(1, 1, 0.3), 0.0, 6, 3)
	b.box(Vector3(0.012, 0.2, 0.012), Vector3(0.25, 1.33, cz - 0.2), Color(0.6, 0.6, 0.6))          # Antenne
	# Lottoständer (ohne Marke): Ständer mit Zettelfächern und Stifte
	b.box(Vector3(0.4, 0.06, 0.3), Vector3(lx, 1.0, lz), Color(0.2, 0.3, 0.6), 0.0, false)
	b.box(Vector3(0.04, 1.0, 0.04), Vector3(lx, 0.5, lz), Color(0.3, 0.3, 0.33), 0.0, false)
	for i in 3:
		b.box(Vector3(0.1, 0.12, 0.06), Vector3(lx - 0.12 + i * 0.12, 1.1, lz), Color(0.95, 0.93, 0.8))
	RoomKit.text(root, "Tippschein", Vector3(lx, 1.2, lz + 0.05), 0.0, 0.0028, Color(0.95, 0.9, 0.5), 40)
	# Postkartenständer (Drehständer)
	b.cyl(0.015, 0.015, 1.35, Vector3(px, 0.0, pz), Color(0.3, 0.3, 0.33), 0.0, 5)
	b.cyl(0.14, 0.14, 0.03, Vector3(px, 0.0, pz), Color(0.3, 0.3, 0.33), 0.0, 8)
	for r in 3:
		for i in 4:
			var a := TAU * float(i) / 4.0 + r * 0.4
			b.push(Vector3(px + cos(a) * 0.1, 0.8 + r * 0.22, pz + sin(a) * 0.1), -a + PI / 2.0)
			b.box(Vector3(0.12, 0.17, 0.01), Vector3.ZERO, Color(rng.randf_range(0.3, 0.9), rng.randf_range(0.4, 0.9), rng.randf_range(0.4, 0.9)), 0.0, false)
			b.pop()
	RoomProps.title_sign(root, b, title, Vector3(-0.2, 2.45, -d / 2.0 + 0.05), accent, 2.6)
	RoomProps.menu_board(root, b, Vector3(w / 2.0 - 0.04, 2.3, -1.2), ["Eis 1,50", "Cola 1,80", "Brötchen 0,60"], -PI / 2.0, Vector2(0.75, 0.45), Color(0.1, 0.1, 0.1), Color(0.5, 0.35, 0.2))
	RoomProps.clock(b, Vector3(w / 2.0 - 0.03, 2.3, 0.6), -PI / 2.0, 0.18)
	var p := Vector3(0.0, h - 0.04, 0.0)
	RoomProps.ceiling_light(b, p, Color(0.9, 0.95, 1.0))
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.3, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
