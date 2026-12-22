class_name RoomHaushalt
extends RefCounted
## Haushaltswaren (Auftrag 56): bunter Laden voller Tische mit Geschirr, Vasen, Kerzen und Kissen, Lampen in vielen Farben an der Decke,
## offene Holzregale. Auch für Sonderposten. Warenfächer: 0 Becher, 1 Kerzen, 2 Taschen, 3 Süßes.

const POP := [Color(0.9, 0.33, 0.28), Color(0.96, 0.72, 0.24), Color(0.36, 0.66, 0.5), Color(0.28, 0.5, 0.74), Color(0.93, 0.6, 0.68), Color(0.94, 0.92, 0.86), Color(0.5, 0.36, 0.6)]


static func _mug(b: RoomBatch, p: Vector3, c: Color) -> void:
	b.cyl(0.042, 0.045, 0.1, p, c, 0.0, 7)
	b.box(Vector3(0.012, 0.05, 0.03), p + Vector3(0.0, 0.05, 0.055), c, 0.0, false)


static func _plates(b: RoomBatch, p: Vector3, c: Color, n: int) -> void:
	for i in n:
		b.cyl(0.08, 0.13, 0.018, p + Vector3(0, i * 0.02, 0), c if i % 2 == 0 else c.lightened(0.25), 0.0, 9)


static func _vase(b: RoomBatch, p: Vector3, c: Color, s: float) -> void:
	b.cyl(0.05 * s, 0.09 * s, 0.12 * s, p, c, 0.0, 8, false)
	b.cyl(0.09 * s, 0.035 * s, 0.14 * s, p + Vector3(0, 0.12 * s, 0), c, 0.0, 8, false)
	b.cyl(0.035 * s, 0.05 * s, 0.05 * s, p + Vector3(0, 0.26 * s, 0), c.lightened(0.15), 0.0, 8, false)


static func _candle(b: RoomBatch, p: Vector3, c: Color, lit: bool) -> void:
	b.cyl(0.035, 0.035, 0.11, p, c, 0.0, 7)
	if lit:
		b.sphere(0.014, p + Vector3(0, 0.135, 0), Color(1.0, 0.75, 0.35), Vector3(1, 1.8, 1), 2.2, 5, 3)


## Tisch mit zwei Stufen, darauf Waren nach Thema.
static func _theme_table(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, theme: String, wood: Color, ware: int, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(1.3, 0.05, 0.85), Vector3(0, 0.72, 0), wood)
	for x in [-0.58, 0.58]:
		for z in [-0.36, 0.36]:
			b.box(Vector3(0.06, 0.7, 0.06), Vector3(x, 0.35, z), wood.darkened(0.3), 0.0, false)
	b.box(Vector3(1.2, 0.04, 0.75), Vector3(0, 0.22, 0), wood.darkened(0.15), 0.0, false)
	b.box(Vector3(1.0, 0.16, 0.36), Vector3(0, 0.825, -0.18), wood.lightened(0.12), 0.0, false)
	b.solid(Vector3(1.3, 0.95, 0.85), Vector3(0, 0.475, 0))
	var c0: Color = POP[rng.randi() % POP.size()]
	var c1: Color = POP[rng.randi() % POP.size()]
	for i in 6:
		var x := -0.5 + i * 0.2
		var c := c0 if i % 2 == 0 else c1
		match theme:
			"tisch":
				_mug(b, Vector3(x, 0.745, 0.28), c)
				_mug(b, Vector3(x, 0.745, 0.1), c.lightened(0.2))
				if i % 2 == 0:
					_plates(b, Vector3(x + 0.1, 0.905, -0.18), c, 5)
			"kerzen":
				_candle(b, Vector3(x, 0.745, 0.26), c, false)
				_candle(b, Vector3(x + 0.07, 0.745, 0.1), c1.lightened(0.2), false)
				_candle(b, Vector3(x, 0.905, -0.18), Color(0.95, 0.92, 0.84), i % 3 == 0)
			_:
				b.box(Vector3(0.17, 0.05 + 0.03 * (i % 3), 0.24), Vector3(x, 0.79, 0.2), c, 0.0, false)
				if i % 2 == 1:
					_vase(b, Vector3(x, 0.905, -0.18), c1, 1.0 + 0.3 * float(i % 3))
	for i in 3:                           # Kartons und Körbe unter dem Tisch
		b.box(Vector3(0.34, 0.26, 0.5), Vector3(-0.4 + i * 0.4, 0.37, 0), [Color(0.7, 0.55, 0.36), Color(0.82, 0.78, 0.7), c1.darkened(0.2)][i], 0.0, false)
	b.pop()
	RoomProps2.station(st, pos, yaw, 0.43, 1.3, 0.5, ware, 0.9)
	RoomProps2.spot(sp, pos, yaw, 0.43, 0.6)


## Offenes Holzregal mit Geschirr, Vasen, Kissen, Dosen.
static func _wall_shelf(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, width: float, wood: Color, ware: int, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	for x in [-width / 2.0 + 0.03, 0.0, width / 2.0 - 0.03]:
		b.box(Vector3(0.05, 2.2, 0.36), Vector3(x, 1.1, 0), wood, 0.0, false)
	b.box(Vector3(width, 2.2, 0.02), Vector3(0, 1.1, -0.17), wood.lightened(0.35), 0.0, false)
	b.solid(Vector3(width, 2.2, 0.36), Vector3(0, 1.1, 0))
	for r in 5:
		var y := 0.1 + r * 0.44
		b.box(Vector3(width, 0.035, 0.36), Vector3(0, y, 0), wood)
		var x := -width / 2.0 + 0.16
		while x < width / 2.0 - 0.12:
			var c: Color = POP[rng.randi() % POP.size()]
			match (r + rng.randi() % 2) % 5:
				0:
					b.box(Vector3(0.3, 0.26, 0.28), Vector3(x + 0.08, y + 0.15, 0), Color(0.72, 0.58, 0.4) if rng.randf() < 0.6 else c, 0.0, false)
					x += 0.36
				1:
					b.box(Vector3(0.3, 0.28, 0.14), Vector3(x + 0.07, y + 0.16, 0.02), c)      # Kissen
					b.box(Vector3(0.1, 0.1, 0.02), Vector3(x + 0.07, y + 0.16, 0.095), c.lightened(0.4), 0.0, false)
					x += 0.34
				2:
					_plates(b, Vector3(x + 0.03, y + 0.02, 0.02), c, 6)
					x += 0.29
				3:
					_mug(b, Vector3(x, y + 0.02, 0.04), c)
					_mug(b, Vector3(x, y + 0.12, 0.04), c.lightened(0.25))
					x += 0.13
				_:
					_vase(b, Vector3(x + 0.02, y + 0.02, 0.0), c, 1.0 + rng.randf() * 0.25)
					x += 0.24
	b.pop()
	RoomProps2.station(st, pos, yaw, 0.18, width, 1.6, ware, 1.1)
	RoomProps2.spot(sp, pos, yaw, 0.18, 0.75)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 7.4
	var d := 7.4
	var h := 3.2
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wood: Color = [Color(0.72, 0.54, 0.34), Color(0.52, 0.4, 0.3), Color(0.84, 0.76, 0.62)][v]
	var wall_c: Color = [Color(0.95, 0.92, 0.85), Color(0.82, 0.88, 0.88), Color(0.95, 0.86, 0.8)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.62, 0.48, 0.34), Color(0.54, 0.41, 0.28), Color(0.3, 0.22, 0.15), 0.18],
		"wall": [11, wall_c, wall_c.darkened(0.06), wall_c.darkened(0.25), 0.14, 0.2],
		"ceil": [7, Color(0.95, 0.94, 0.91), Color.WHITE, Color(0.7, 0.68, 0.64), 0.6]}, rng)
	var st := []
	var sp := []
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var themes := ["tisch", "kerzen", "deko"]
	var off := rng.randi() % 3
	for i in 4:                           # vier Thementische, der Mittelgang bleibt frei
		var s := -1.0 if i % 2 == 0 else 1.0
		_theme_table(b, st, sp, Vector3(s * 1.62, 0, 1.55 - floorf(i / 2.0) * 1.75), -s * PI / 2.0, themes[(i + off) % 3], wood, [0, 1, 2][(i + off) % 3], rng)
	for s in [-1.0, 1.0]:
		_wall_shelf(b, st, sp, Vector3(s * (w / 2.0 - 0.2), 0, 1.0), -s * PI / 2.0, 2.4, wood, 0 if s < 0.0 else 1, rng)
		_wall_shelf(b, st, sp, Vector3(s * (w / 2.0 - 0.2), 0, -1.5), -s * PI / 2.0, 2.2, wood, 2 if s < 0.0 else 0, rng)

	var cz := -1.9
	var reg := RoomProps.counter(b, Vector3(0, 0, cz), 2.4, wood.darkened(0.2), Color(0.94, 0.92, 0.86))
	b.cyl(0.07, 0.07, 0.5, Vector3(-0.85, 1.09, cz - 0.1), Color(0.76, 0.62, 0.44), 0.0, 8)               # Rolle Packpapier
	for i in 5:                           # Schokoladentafeln
		b.box(Vector3(0.09, 0.17, 0.02), Vector3(-0.55 + i * 0.1, 1.16, cz + 0.28), POP[i], 0.0, false)
	st.append({"pos": Vector3(-0.35, 1.2, cz + 0.44), "yaw": 0.0, "size": Vector2(0.6, 0.35), "ware": 3})
	_wall_shelf(b, [], [], Vector3(0.0, 0, -d / 2.0 + 0.2), 0.0, 3.0, wood, 0, rng)
	RoomProps.title_sign(root, b, title, Vector3(0, 2.72, -d / 2.0 + 0.08), accent.lerp(Color(0.15, 0.15, 0.17), 0.5), 3.4)

	# Große Vasen in der Ecke, Taschen an Haken, Teppichrollen
	for i in 3:
		_vase(b, Vector3(side * (w / 2.0 - 0.45), 0, -d / 2.0 + 0.4 + i * 0.42), POP[(i * 2 + v) % POP.size()], 2.2 + 0.5 * float(i % 2))
	b.solid(Vector3(0.6, 0.9, 1.3), Vector3(side * (w / 2.0 - 0.4), 0.45, -d / 2.0 + 0.8))
	for i in 5:
		b.box(Vector3(0.13, 1.7 - 0.1 * (i % 3), 0.13), Vector3(-side * (w / 2.0 - 0.3), 0.85, -d / 2.0 + 0.25 + i * 0.19), POP[(i + 1) % POP.size()].darkened(0.1), 0.0, false)
	b.solid(Vector3(0.4, 1.7, 1.1), Vector3(-side * (w / 2.0 - 0.3), 0.85, -d / 2.0 + 0.6))
	# Aktionskorb am Eingang
	RoomProps2.display_table(b, st, sp, Vector3(side * 2.6, 0, d / 2.0 - 0.75), PI, Vector2(1.0, 0.6), Color(0.9, 0.86, 0.76), POP, 0, rng, 0.1)
	RoomProps.plant(b, Vector3(-side * (w / 2.0 - 0.5), 0, d / 2.0 - 0.6), rng, true)

	# Lampen in vielen Farben und Größen
	for i in 9:
		var gx := -2.4 + float(i % 3) * 2.4 + rng.randf_range(-0.35, 0.35)
		var gz := -1.2 + floorf(i / 3.0) * 1.5 + rng.randf_range(-0.3, 0.3)
		RoomProps.pendant(b, Vector3(gx, h - rng.randf_range(0.45, 0.8), gz), h, POP[(i + v) % POP.size()], rng.randf_range(0.14, 0.26))
	RoomKit.lamp(root, Vector3(-1.6, h - 0.75, 0.9), Rooms.WARM, 1.2, 6.5)
	RoomKit.lamp(root, Vector3(1.6, h - 0.75, -0.9), Rooms.WARM, 1.2, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
