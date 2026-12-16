class_name RoomImbiss
extends RefCounted
## Imbiss (Döner, Pizza): Fliesenwand, Drehspieß mit Glut, Glasvitrine mit Salat, Kühlschrank, Fritteuse, Stehtische.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.0
	var d := 7.0
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.93, 0.9, 0.82), Color(0.88, 0.93, 0.9), Color(0.96, 0.88, 0.76)][v]
	var tile: Color = [Color(0.88, 0.89, 0.87), Color(0.36, 0.52, 0.56), Color(0.8, 0.46, 0.3)][v]
	var floor1: Color = [Color(0.58, 0.52, 0.47), Color(0.42, 0.44, 0.48), Color(0.62, 0.46, 0.36)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, floor1, floor1.darkened(0.22), Color(0.22, 0.21, 0.2), 0.4],
		"wall": [10, wall_c, tile, Color(0.45, 0.45, 0.43), 0.15, 1.3],
		"ceil": [7, Color(0.92, 0.92, 0.9), Color.WHITE, Color(0.6, 0.6, 0.6), 0.6]}, rng)
	var cz := -1.6
	var swap := rng.randf() < 0.5          # Soßen und Tabletts tauschen den Platz
	var third := rng.randf() < 0.5         # ein dritter Stehtisch am Fenster
	var cbody: Color = [Color(0.55, 0.2, 0.14), Color(0.2, 0.32, 0.4), Color(0.45, 0.3, 0.16)][v]
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 4.6, cbody, Color(0.82, 0.82, 0.8))
	var sauce := [Color(0.85, 0.2, 0.15), Color(0.95, 0.85, 0.3), Color(0.95, 0.95, 0.9), Color(0.4, 0.6, 0.25)]
	# --- auf der Theke: Glasvitrine mit Salat, Soßenflaschen, Serviettenspender, Tabletts, Fladenbrot
	b.box(Vector3(1.5, 0.3, 0.45), Vector3(-1.6, 1.22, cz + 0.05), Color(0.7, 0.88, 0.95), 0.2, false)
	for i in 5:
		var c: Color = [Color(0.8, 0.22, 0.18), Color(0.3, 0.6, 0.25), Color(0.93, 0.9, 0.8), Color(0.55, 0.2, 0.45), Color(0.9, 0.7, 0.2)][i]
		b.box(Vector3(0.24, 0.07, 0.34), Vector3(-2.2 + i * 0.3, 1.16, cz + 0.05), c)
	b.box(Vector3(1.5, 0.03, 0.5), Vector3(-1.6, 1.4, cz + 0.05), Color(0.8, 0.9, 0.95), 0.1)
	for i in 4:
		RoomProps.bottle(b, Vector3((0.55 if not swap else -0.75) + i * 0.12, 1.07, cz + 0.12), 0.2, sauce[i], sauce[(i + 1) % 4])
	b.box(Vector3(0.14, 0.2, 0.1), Vector3(1.9, 1.17, cz + 0.1), Color(0.85, 0.85, 0.88))      # Serviettenspender
	b.box(Vector3(0.12, 0.02, 0.08), Vector3(1.9, 1.2, cz + 0.16), Color(0.97, 0.97, 0.95))
	for i in 5:
		b.box(Vector3(0.34, 0.015, 0.24), Vector3(-0.8 if not swap else 0.75, 1.08 + i * 0.016, cz + 0.1), Color(0.35, 0.35, 0.38))   # Tabletts
	for i in 3:
		b.sphere(0.1, Vector3(0.0 + i * 0.01, 1.14 + i * 0.05, cz - 0.15), Color(0.85, 0.7, 0.4), Vector3(1.6, 0.45, 1.2), 0.0, 6, 3)   # Fladenbrot
	# --- hinter der Theke: Arbeitstisch aus Edelstahl, Fritteuse, Spieß mit Glut
	var steel := RoomProps.STEEL
	b.box(Vector3(4.3, 0.9, 0.5), Vector3(0.3, 0.45, -3.25), steel.darkened(0.08), 0.0, false)
	b.solid(Vector3(4.3, 0.9, 0.5), Vector3(0.3, 0.45, -3.25))
	b.box(Vector3(4.3, 0.04, 0.55), Vector3(0.3, 0.92, -3.23), steel)
	b.box(Vector3(0.7, 0.3, 0.45), Vector3(-1.3, 1.09, -3.22), steel.darkened(0.15))
	for i in 2:
		b.box(Vector3(0.28, 0.06, 0.34), Vector3(-1.45 + i * 0.3, 1.26, -3.22), Color(0.1, 0.1, 0.11))
		b.box(Vector3(0.03, 0.03, 0.2), Vector3(-1.45 + i * 0.3, 1.28, -3.0), Color(0.15, 0.15, 0.16))
	b.box(Vector3(0.6, 0.55, 0.06), Vector3(1.0, 1.4, -3.46), Color(1.0, 0.45, 0.12), 1.8, false)    # Glut hinter dem Spieß
	b.box(Vector3(0.5, 0.06, 0.4), Vector3(1.0, 0.96, -3.22), Color(0.2, 0.2, 0.22))
	b.cyl(0.015, 0.015, 0.95, Vector3(1.0, 0.98, -3.22), Color(0.7, 0.7, 0.72), 0.0, 5)
	for i in 6:
		var rr := 0.12 + 0.016 * i
		b.cyl(rr, rr + 0.018, 0.11, Vector3(1.0, 1.0 + i * 0.12, -3.22), [Color(0.5, 0.28, 0.15), Color(0.62, 0.4, 0.22), Color(0.55, 0.32, 0.17)][i % 3], 0.0, 9)
	b.cyl(0.1, 0.1, 0.05, Vector3(1.0, 1.72, -3.22), Color(0.85, 0.7, 0.35), 0.0, 8)
	RoomKit.lamp(root, Vector3(1.0, 1.4, -3.0), Color(1.0, 0.5, 0.2), 0.9, 2.5)
	# Wandregal mit Dosen über dem Arbeitstisch
	RoomProps.shelf_unit(b, Vector3(-0.5, 1.5, -3.38), 0.0, Vector3(1.6, 0.5, 0.2), 2, rng, RoomProps.PRODUCTS, "cans", false, false)
	# Kühlschrank mit Glastür und Getränkekisten
	RoomProps.fridge(b, Vector3(-2.65, 0.0, -2.6), PI / 2.0, 0.9, 1.9, rng, RoomProps.PRODUCTS, Color(0.88, 0.9, 0.92), 4)
	for i in 3:
		RoomProps.crate(b, Vector3(2.6, i * 0.26, -2.5), 0.0, [Color(0.2, 0.45, 0.3), Color(0.7, 0.25, 0.2), Color(0.25, 0.35, 0.6)][i])
		RoomProps.bottle(b, Vector3(2.45, i * 0.26 + 0.26, -2.5), 0.24, Color(0.35, 0.22, 0.1))
	RoomProps.crate(b, Vector3(2.6, 0.0, -1.9), 0.3, Color(0.7, 0.25, 0.2))
	# --- Schilder und Wandschmuck
	RoomProps.title_sign(root, b, title, Vector3(0, 2.55, -d / 2.0 + 0.05), accent, 3.6)
	RoomProps.menu_board(root, b, Vector3(-1.9, 1.95, -d / 2.0 + 0.05), ["Döner  6,00", "Dürüm  7,00", "Pommes  3,50", "Ayran  2,00"], 0.0, Vector2(1.6, 0.9))
	RoomProps.menu_board(root, b, Vector3(1.9, 1.95, -d / 2.0 + 0.05), ["Pizza  7,50", "Falafel  5,50", "Salat  4,00", "Cola  2,50"], 0.0, Vector2(1.6, 0.9))
	for i in 3:
		RoomProps.picture(b, Vector3(-w / 2.0 + 0.04, 1.8, -1.0 + i * 1.4), PI / 2.0, Vector2(0.6, 0.45), rng)
	RoomProps.picture(b, Vector3(w / 2.0 - 0.04, 1.8, 0.4), -PI / 2.0, Vector2(0.9, 0.6), rng)
	RoomProps.clock(b, Vector3(w / 2.0 - 0.03, 2.35, -0.9), -PI / 2.0)
	b.box(Vector3(0.7, 0.25, 0.04), Vector3(w / 2.0 - 0.04, 1.85, 1.9), accent.lightened(0.2), 1.6, false)        # Neonschild
	RoomKit.text(root, "Heiß & frisch", Vector3(w / 2.0 - 0.07, 1.85, 1.9), -PI / 2.0, 0.0034, Color(1, 1, 1), 40)
	# --- Gäste: zwei Stehtische mit Hockern, Tischkante an der Wand, Mülleimer
	for sx in [-2.1, 2.1]:
		RoomProps.table(b, Vector3(sx, 0.0, 1.5), Vector2(0.7, 0.7), Color(0.78, 0.72, 0.62), true)
		RoomProps.stool(b, Vector3(sx - 0.5, 0.0, 1.5), accent, 0.7)
		RoomProps.stool(b, Vector3(sx + 0.5, 0.0, 1.5), accent, 0.7)
		b.box(Vector3(0.1, 0.12, 0.1), Vector3(sx + 0.15, 1.11, 1.4), Color(0.85, 0.2, 0.15))               # Ketchup
		b.box(Vector3(0.1, 0.12, 0.1), Vector3(sx - 0.15, 1.11, 1.6), Color(0.9, 0.85, 0.3))
	RoomProps.table(b, Vector3(-2.85, 0.0, 0.0), Vector2(0.4, 1.6), Color(0.7, 0.66, 0.58), true)
	RoomProps.stool(b, Vector3(-2.35, 0.0, -0.3), accent, 0.7)
	RoomProps.stool(b, Vector3(-2.35, 0.0, 0.4), accent, 0.7)
	RoomProps.trash_bin(b, Vector3(2.6 if not swap else -2.6, 0.0, 3.1))
	RoomProps.plant(b, Vector3(-2.6 if not swap else 2.6, 0.0, 3.05), rng)
	if third:
		RoomProps.table(b, Vector3(-2.1, 0.0, 2.8), Vector2(0.7, 0.7), Color(0.78, 0.72, 0.62), true)
		RoomProps.stool(b, Vector3(-2.1, 0.0, 3.3), accent, 0.7)
		RoomProps.stool(b, Vector3(-2.1, 0.0, 2.3), accent, 0.7)
	# --- Licht
	for ix in 2:
		for iz in 2:
			var p := Vector3(-w / 4.0 + ix * w / 2.0, h - 0.04, -d / 4.0 + iz * d / 2.0)
			RoomProps.ceiling_light(b, p, Color(1.0, 0.92, 0.8))
			RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Color(1.0, 0.82, 0.58), 1.5, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.4, 0.0, cz - 0.95), "clerk_yaw": PI}
