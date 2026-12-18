class_name RoomBank
extends RefCounted
## Bank (Foyer): zwei Schalter mit Glasscheibe, Geldautomat, Stehpult mit Stiften, Wartebänke, Ticketsäule, Zimmerpflanze, Tresortür
## im Hintergrund (nur Optik). **Nie ausraubbar** (`CrimeBalance.NOT_ROBBABLE`). Kein Warenfach; am Geldautomaten gibt es einen Hinweis
## (`atm` im Ergebnis).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.6
	var d := 6.4
	var h := ShopBalance.ROOM_HEIGHT + 0.3
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.88, 0.9, 0.93), Color(0.9, 0.88, 0.84), Color(0.84, 0.9, 0.88)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.82, 0.82, 0.8), Color(0.55, 0.57, 0.6), Color(0.35, 0.36, 0.38), 0.6],
		"wall": [13, wall_c, wall_c.darkened(0.06), Color(0.3, 0.38, 0.5), 0.3, 1.1],
		"ceil": [7, Color(0.95, 0.95, 0.96), Color.WHITE, Color(0.65, 0.65, 0.68), 0.7]}, rng)
	var sp := []
	var cz := -1.6
	# Schalterfront: Theke mit Scheibe; Verkäufer (Berater) steht hinter dem rechten Schalter
	var reg := RoomProps.counter(b, Vector3(0.0, 0.0, cz), 4.0, Color(0.22, 0.3, 0.4), Color(0.85, 0.86, 0.88))
	RoomProps2.bank_window(b, Vector3(-1.0, 0.0, cz + 0.3), 1.2)
	RoomProps2.bank_window(b, Vector3(1.3, 0.0, cz + 0.3), 1.2)
	# Tresortür hinten
	b.cyl(0.8, 0.8, 0.2, Vector3(0.0, 1.2, -d / 2.0 + 0.1), Color(0.55, 0.57, 0.6), 0.0, 14)
	b.push(Vector3(0.0, 1.2, -d / 2.0 + 0.32), 0.0, PI / 2.0)
	b.cyl(0.5, 0.5, 0.05, Vector3.ZERO, Color(0.75, 0.77, 0.8), 0.0, 12)
	b.pop()
	# Geldautomat rechts (Hinweis), Stehpult mit Stiften links
	RoomProps2.atm(b, Vector3(w / 2.0 - 0.4, 0.0, 1.0), -PI / 2.0)
	b.box(Vector3(0.9, 1.05, 0.5), Vector3(-w / 2.0 + 0.5, 0.525, 0.8), Color(0.3, 0.34, 0.4), 0.0, false)
	b.solid(Vector3(0.9, 1.05, 0.5), Vector3(-w / 2.0 + 0.5, 0.525, 0.8))
	for i in 3:
		b.box(Vector3(0.2, 0.01, 0.28), Vector3(-w / 2.0 + 0.3 + i * 0.25, 1.06, 0.8), Color(0.95, 0.95, 0.92), 0.0, false)
	# Bänke und Ticketsäule
	for i in 2:
		b.box(Vector3(1.6, 0.4, 0.5), Vector3(-w / 2.0 + 1.3 + i * 0.0, 0.2, 2.2 + i * 0.0), Color(0.3, 0.35, 0.42), 0.0, false)
		break
	b.solid(Vector3(1.6, 0.9, 0.5), Vector3(-w / 2.0 + 1.3, 0.45, 2.2))
	b.box(Vector3(1.6, 0.4, 0.1), Vector3(-w / 2.0 + 1.3, 0.65, 2.4), Color(0.3, 0.35, 0.42), 0.0, false)
	b.box(Vector3(0.3, 1.2, 0.3), Vector3(w / 2.0 - 1.5, 0.6, 2.2), Color(0.85, 0.86, 0.88), 0.0, false)
	b.box(Vector3(0.2, 0.2, 0.02), Vector3(w / 2.0 - 1.5, 1.0, 2.06), Color(0.3, 0.8, 0.5), 1.2, false)
	b.solid(Vector3(0.3, 1.2, 0.3), Vector3(w / 2.0 - 1.5, 0.6, 2.2))
	RoomProps.plant(b, Vector3(-w / 2.0 + 0.5, 0.0, -d / 2.0 + 0.5), rng, true)
	RoomProps.plant(b, Vector3(w / 2.0 - 0.5, 0.0, -d / 2.0 + 0.5), rng, true)
	RoomProps.title_sign(root, b, title, Vector3(0.0, 3.1, -d / 2.0 + 0.05), accent, 3.0)
	RoomProps.clock(b, Vector3(0.0, 2.7, -d / 2.0 + 0.04), PI / 2.0 * 0.0, 0.25)
	RoomKit.text(root, "Geldautomat", Vector3(w / 2.0 - 0.7, 2.2, 1.0), -PI / 2.0, 0.004, Color(0.4, 0.9, 1.0), 44)
	for i in 2:
		var p := Vector3(-1.4 + i * 2.8, h - 0.04, 0.4)
		RoomProps.ceiling_light(b, p, Color(0.95, 1.0, 1.0), 1.4)
		RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.2, 7.0)
	b.commit(root)
	var atm := Vector3(w / 2.0 - 0.4, 1.4, 1.0)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(1.0, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": [], "spots": sp,
		"atm": {"pos": atm, "yaw": -PI / 2.0}}
